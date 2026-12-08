import AppKit
import Foundation
import PDFKit
import UniformTypeIdentifiers

@MainActor
public struct ClipboardInspector {
    public static func inspect(pasteboard: NSPasteboard = .general) -> ClipboardContent {
        let types = Set(pasteboard.types ?? [])
        guard !types.isEmpty else { return .empty }

        // 1. Local file URLs copied from Finder or other apps (must check before image/string
        //    because Finder also puts file icons & filenames on the pasteboard!)
        if let fileURLs = readFileURLs(from: pasteboard), !fileURLs.isEmpty {
            if let fileContent = contentFromFileURLs(fileURLs) {
                return fileContent
            }
        }

        // 2. Direct PDF data on pasteboard (unless paired with richer editable text)
        let hasRichText = types.contains(.rtf) || types.contains(.rtfd)
        let hasHTML = types.contains(.html)
        let hasImageType = hasImageRepresentation(types: types)

        if types.contains(.pdf),
           !hasRichText,
           !hasHTML,
           let pdfData = pasteboard.data(forType: .pdf),
           let pdfDoc = PDFDocument(data: pdfData),
           pdfDoc.pageCount > 0 {
            return makePDFContent(pdfDoc, title: "Clipboard PDF")
        }

        // 3. Images (screenshots, Copy Image from Safari/Preview/Photos)
        //    Prefer image when there's no rich text, OR when HTML is just a bare <img> wrapper
        if hasImageType && shouldPreferImageOverText(pasteboard: pasteboard, types: types) {
            if let image = readBestImage(from: pasteboard) {
                let item = PrintableImageItem(image: image, caption: nil)
                let dims = "\(Int(item.pixelSize.width)) × \(Int(item.pixelSize.height)) px"
                return ClipboardContent(
                    payload: .images([item]),
                    kind: .image(count: 1),
                    title: "Clipboard Image",
                    subtitle: dims,
                    thumbnail: makeThumbnail(from: image)
                )
            }
        }

        // 4. RTFD / RTF rich text
        if types.contains(.rtfd),
           let data = pasteboard.data(forType: .rtfd),
           let attr = NSAttributedString(rtfd: data, documentAttributes: nil),
           !attr.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let plain = pasteboard.string(forType: .string) ?? attr.string
            return makeAttributedContent(attr, isHTML: false, rawHTML: nil, plainText: plain)
        }

        if types.contains(.rtf),
           let data = pasteboard.data(forType: .rtf),
           let attr = NSAttributedString(rtf: data, documentAttributes: nil),
           !attr.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let plain = pasteboard.string(forType: .string) ?? attr.string
            return makeAttributedContent(attr, isHTML: false, rawHTML: nil, plainText: plain)
        }

        // 5. HTML content (web clips, Slack, Notion, tables)
        if hasHTML,
           let htmlData = pasteboard.data(forType: .html),
           let rawHTML = String(data: htmlData, encoding: .utf8),
           let attr = try? NSAttributedString(
                data: htmlData,
                options: [
                    .documentType: NSAttributedString.DocumentType.html,
                    .characterEncoding: String.Encoding.utf8.rawValue
                ],
                documentAttributes: nil
           ),
           !attr.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let plain = pasteboard.string(forType: .string) ?? attr.string
            return makeAttributedContent(attr, isHTML: true, rawHTML: rawHTML, plainText: plain)
        }

        // 6. Fallback image check (in case HTML/RTF failed to decode)
        if hasImageType, let image = readBestImage(from: pasteboard) {
            let item = PrintableImageItem(image: image, caption: nil)
            let dims = "\(Int(item.pixelSize.width)) × \(Int(item.pixelSize.height)) px"
            return ClipboardContent(
                payload: .images([item]),
                kind: .image(count: 1),
                title: "Clipboard Image",
                subtitle: dims,
                thumbnail: makeThumbnail(from: image)
            )
        }

        // 7. Plain text (smart-classified into Markdown, JSON, Code, Table, URL, or Plain Text)
        if let string = pasteboard.string(forType: .string),
           !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return contentFromPlainText(string, sourceFilename: nil)
        }

        // 8. Standalone URL pasteboard type
        if types.contains(.URL),
           let urlString = pasteboard.string(forType: .URL),
           let url = URL(string: urlString) {
            return ClipboardContent(
                payload: .url(url, title: url.host),
                kind: .url,
                title: url.host ?? "Web Link",
                subtitle: url.absoluteString,
                previewText: url.absoluteString
            )
        }

        return .empty
    }

    public static func contentFromPlainText(_ text: String, sourceFilename: String? = nil) -> ClipboardContent {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .empty }

        let kind = ContentClassifier.classify(text: text, filename: sourceFilename)
        if kind == .url, let url = URL(string: trimmed) {
            return ClipboardContent(
                payload: .url(url, title: url.host),
                kind: .url,
                title: url.host ?? "Web Link",
                subtitle: url.absoluteString,
                previewText: url.absoluteString
            )
        }

        let lines = text.components(separatedBy: .newlines).count
        let words = text.split { $0.isWhitespace || $0.isNewline }.count
        let firstLine = trimmed.components(separatedBy: .newlines).first ?? ""
        let title = sourceFilename ?? (firstLine.count > 44 ? String(firstLine.prefix(44)) + "…" : firstLine)
        let subtitle = "\(words) words · \(lines) \(lines == 1 ? "line" : "lines") · \(text.count) chars"

        return ClipboardContent(
            payload: .text(text, detectedKind: kind, sourceFilename: sourceFilename),
            kind: kind,
            title: title.isEmpty ? kind.displayBadge : title,
            subtitle: subtitle,
            previewText: String(trimmed.prefix(400))
        )
    }

    public static func contentFromFileURLs(_ urls: [URL]) -> ClipboardContent? {
        guard !urls.isEmpty else { return nil }
        let readable = urls.filter { FileManager.default.isReadableFile(atPath: $0.path) }
        guard !readable.isEmpty else {
            // Inside the Mac App Store Sandbox, copying a file in Finder puts its file:// URL
            // on the pasteboard without granting read access. Surface it cleanly so the user
            // can grant one-click access via NSOpenPanel (or drag-and-drop).
            let names = urls.map(\.lastPathComponent)
            let title = urls.count == 1 ? names[0] : "\(urls.count) Copied Files"
            let subtitle = "Click Grant Access & Print to read \(urls.count == 1 ? "this file" : "these files")"
            return ClipboardContent(
                payload: .sandboxedFiles(urls),
                kind: .sandboxedFile(count: urls.count),
                title: title,
                subtitle: subtitle,
                previewText: names.joined(separator: "\n")
            )
        }
        let existing = readable

        // Check if all files are images
        let imageURLs = existing.filter { isImageFile($0) }
        if !imageURLs.isEmpty && imageURLs.count == existing.count {
            let items: [PrintableImageItem] = imageURLs.compactMap { url in
                guard let image = NSImage(contentsOf: url) else { return nil }
                return PrintableImageItem(image: image, caption: url.lastPathComponent)
            }
            if !items.isEmpty {
                let first = items[0]
                let title = items.count == 1 ? (first.caption ?? "Image") : "\(items.count) Images"
                let subtitle = items.count == 1
                    ? "\(Int(first.pixelSize.width)) × \(Int(first.pixelSize.height)) px"
                    : items.compactMap(\.caption).prefix(3).joined(separator: ", ")
                return ClipboardContent(
                    payload: .images(items),
                    kind: .image(count: items.count),
                    title: title,
                    subtitle: subtitle,
                    thumbnail: makeThumbnail(from: first.image)
                )
            }
        }

        // Single file handling for PDF, RTF, HTML, Text/Code
        if existing.count == 1, let url = existing.first {
            let ext = url.pathExtension.lowercased()
            let type = UTType(filenameExtension: ext)

            if type?.conforms(to: .pdf) == true || ext == "pdf",
               let pdf = PDFDocument(url: url),
               pdf.pageCount > 0 {
                return makePDFContent(pdf, title: url.lastPathComponent)
            }

            if type?.conforms(to: .rtfd) == true || ext == "rtfd",
               let attr = try? NSAttributedString(url: url, options: [.documentType: NSAttributedString.DocumentType.rtfd], documentAttributes: nil) {
                return makeAttributedContent(attr, isHTML: false, rawHTML: nil, plainText: attr.string, titleOverride: url.lastPathComponent)
            }

            if type?.conforms(to: .rtf) == true || ext == "rtf",
               let attr = try? NSAttributedString(url: url, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil) {
                return makeAttributedContent(attr, isHTML: false, rawHTML: nil, plainText: attr.string, titleOverride: url.lastPathComponent)
            }

            if type?.conforms(to: .html) == true || ext == "html" || ext == "htm",
               let htmlStr = try? String(contentsOf: url, encoding: .utf8),
               let data = htmlStr.data(using: .utf8),
               let attr = try? NSAttributedString(
                    data: data,
                    options: [
                        .documentType: NSAttributedString.DocumentType.html,
                        .characterEncoding: String.Encoding.utf8.rawValue
                    ],
                    documentAttributes: nil
               ) {
                return makeAttributedContent(attr, isHTML: true, rawHTML: htmlStr, plainText: attr.string, titleOverride: url.lastPathComponent)
            }

            if isTextLikeFile(url, type: type),
               let text = try? String(contentsOf: url, encoding: .utf8),
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return contentFromPlainText(text, sourceFilename: url.lastPathComponent)
            }
        }

        // Multiple mixed files or non-directly-printable files -> formatted file table
        let title = existing.count == 1 ? existing[0].lastPathComponent : "\(existing.count) Files"
        let subtitle = existing.map(\.lastPathComponent).prefix(3).joined(separator: ", ")
        return ClipboardContent(
            payload: .fileSummary(existing),
            kind: .fileList(count: existing.count),
            title: title,
            subtitle: subtitle,
            previewText: existing.map(\.path).joined(separator: "\n")
        )
    }

    // MARK: - Helpers

    private static func readFileURLs(from pasteboard: NSPasteboard) -> [URL]? {
        guard let objects = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL], !objects.isEmpty else {
            return nil
        }
        return objects
    }

    private static func hasImageRepresentation(types: Set<NSPasteboard.PasteboardType>) -> Bool {
        let imageTypes: Set<NSPasteboard.PasteboardType> = [
            .png,
            .tiff,
            NSPasteboard.PasteboardType("public.jpeg"),
            NSPasteboard.PasteboardType("public.heic"),
            NSPasteboard.PasteboardType("com.compuserve.gif"),
            NSPasteboard.PasteboardType("org.webmproject.webp")
        ]
        return !types.isDisjoint(with: imageTypes)
    }

    private static func shouldPreferImageOverText(
        pasteboard: NSPasteboard,
        types: Set<NSPasteboard.PasteboardType>
    ) -> Bool {
        // If there is RTF/RTFD with substantial text, prefer rich text (e.g. Pages/Word/Notes)
        if types.contains(.rtf) || types.contains(.rtfd) {
            return false
        }

        // If HTML is present (e.g. Safari/Chrome "Copy Image" puts <img src="..."> + TIFF/PNG),
        // check whether the HTML actually has meaningful text beyond an image tag.
        if types.contains(.html),
           let htmlData = pasteboard.data(forType: .html),
           let htmlString = String(data: htmlData, encoding: .utf8) {
            let stripped = htmlString
                .replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if stripped.count > 24 {
                return false
            }
        }

        return true
    }

    private static func readBestImage(from pasteboard: NSPasteboard) -> NSImage? {
        // Prefer PNG or JPEG over TIFF when available for clean alpha/resolution
        let preferredTypes: [NSPasteboard.PasteboardType] = [
            .png,
            NSPasteboard.PasteboardType("public.jpeg"),
            NSPasteboard.PasteboardType("public.heic"),
            .tiff
        ]
        for type in preferredTypes {
            if let data = pasteboard.data(forType: type), let image = NSImage(data: data) {
                return image
            }
        }
        return NSImage(pasteboard: pasteboard)
    }

    private static func makePDFContent(_ pdf: PDFDocument, title: String) -> ClipboardContent {
        let thumb: NSImage?
        if let firstPage = pdf.page(at: 0) {
            thumb = firstPage.thumbnail(of: NSSize(width: 240, height: 240), for: .cropBox)
        } else {
            thumb = nil
        }
        return ClipboardContent(
            payload: .pdf(pdf, title: title),
            kind: .pdf(pageCount: pdf.pageCount),
            title: title,
            subtitle: pdf.pageCount == 1 ? "1 page PDF document" : "\(pdf.pageCount) pages PDF document",
            thumbnail: thumb
        )
    }

    private static func makeAttributedContent(
        _ attr: NSAttributedString,
        isHTML: Bool,
        rawHTML: String?,
        plainText: String,
        titleOverride: String? = nil
    ) -> ClipboardContent {
        let trimmed = plainText.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstLine = trimmed.components(separatedBy: .newlines).first ?? ""
        let words = trimmed.split { $0.isWhitespace || $0.isNewline }.count
        let title = titleOverride ?? (firstLine.count > 44 ? String(firstLine.prefix(44)) + "…" : firstLine)
        return ClipboardContent(
            payload: .attributedText(attr, isHTML: isHTML, rawHTML: rawHTML, fallbackPlainText: plainText),
            kind: isHTML ? .html : .richText,
            title: title.isEmpty ? (isHTML ? "Web Content" : "Rich Text") : title,
            subtitle: "\(words) words · formatted document",
            previewText: String(trimmed.prefix(400))
        )
    }

    private static func makeThumbnail(from image: NSImage, maxDimension: CGFloat = 240) -> NSImage {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return image }
        let ratio = min(maxDimension / size.width, maxDimension / size.height, 1.0)
        let targetSize = NSSize(width: max(1, size.width * ratio), height: max(1, size.height * ratio))
        let thumb = NSImage(size: targetSize)
        thumb.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(origin: .zero, size: targetSize), from: .zero, operation: .copy, fraction: 1.0)
        thumb.unlockFocus()
        return thumb
    }

    private static func isImageFile(_ url: URL) -> Bool {
        if let type = UTType(filenameExtension: url.pathExtension.lowercased()) {
            return type.conforms(to: .image)
        }
        return ["png", "jpg", "jpeg", "heic", "tiff", "tif", "gif", "bmp", "webp"].contains(url.pathExtension.lowercased())
    }

    private static func isTextLikeFile(_ url: URL, type: UTType?) -> Bool {
        let ext = url.pathExtension.lowercased()
        if ContentClassifier.languageFromExtension(ext) != nil { return true }
        if ["txt", "md", "markdown", "log", "csv", "tsv", "env", "ini", "conf", "cfg"].contains(ext) {
            return true
        }
        if let type, type.conforms(to: .text) || type.conforms(to: .sourceCode) || type.conforms(to: .json) || type.conforms(to: .xml) {
            return true
        }
        return false
    }
}
