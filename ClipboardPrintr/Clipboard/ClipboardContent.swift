import AppKit
import Foundation
import PDFKit

public struct PrintableImageItem {
    public let image: NSImage
    public let caption: String?
    public let pixelSize: CGSize

    public init(image: NSImage, caption: String? = nil) {
        self.image = image
        self.caption = caption
        if let rep = image.representations.max(by: { ($0.pixelsWide * $0.pixelsHigh) < ($1.pixelsWide * $1.pixelsHigh) }),
           rep.pixelsWide > 0, rep.pixelsHigh > 0 {
            self.pixelSize = CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)
        } else {
            self.pixelSize = image.size
        }
    }

    public var isLandscape: Bool {
        pixelSize.width > pixelSize.height * 1.1
    }
}

public enum ClipboardContentKind: Equatable, Sendable {
    case empty
    case plainText
    case markdown
    case code(language: String?)
    case json
    case tabular
    case url
    case richText
    case html
    case image(count: Int)
    case pdf(pageCount: Int)
    case fileList(count: Int)
    case sandboxedFile(count: Int)

    public var displayBadge: String {
        switch self {
        case .empty: return "Empty"
        case .plainText: return "Plain Text"
        case .markdown: return "Markdown"
        case .code(let lang):
            if let lang, !lang.isEmpty {
                return "Code (\(lang))"
            }
            return "Source Code"
        case .json: return "JSON"
        case .tabular: return "Table"
        case .url: return "Web Link"
        case .richText: return "Rich Text"
        case .html: return "Web / HTML"
        case .image(let count): return count > 1 ? "\(count) Images" : "Image"
        case .pdf(let count): return count == 1 ? "PDF (1 page)" : "PDF (\(count) pages)"
        case .fileList(let count): return count == 1 ? "1 File" : "\(count) Files"
        case .sandboxedFile(let count): return count == 1 ? "File (Access Needed)" : "\(count) Files (Access Needed)"
        }
    }

    public var systemSymbolName: String {
        switch self {
        case .empty: return "clipboard"
        case .plainText: return "doc.plaintext"
        case .markdown: return "doc.richtext"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .json: return "curlybraces"
        case .tabular: return "tablecells"
        case .url: return "link"
        case .richText: return "text.alignleft"
        case .html: return "globe"
        case .image: return "photo"
        case .pdf: return "doc.text.fill"
        case .fileList: return "folder"
        case .sandboxedFile: return "lock.doc"
        }
    }

    public var isVisualMedia: Bool {
        switch self {
        case .image, .pdf: return true
        default: return false
        }
    }
}

public enum ClipboardPayload {
    case empty
    case text(String, detectedKind: ClipboardContentKind, sourceFilename: String?)
    case attributedText(NSAttributedString, isHTML: Bool, rawHTML: String?, fallbackPlainText: String?)
    case images([PrintableImageItem])
    case pdf(PDFDocument, title: String?)
    case url(URL, title: String?)
    case fileSummary([URL])
    case sandboxedFiles([URL])
}

public struct ClipboardContent {
    public let payload: ClipboardPayload
    public let kind: ClipboardContentKind
    public let title: String
    public let subtitle: String
    public let capturedAt: Date
    public let thumbnail: NSImage?
    public let previewText: String?

    public var isEmpty: Bool {
        kind == .empty
    }

    public init(
        payload: ClipboardPayload,
        kind: ClipboardContentKind,
        title: String,
        subtitle: String,
        capturedAt: Date = Date(),
        thumbnail: NSImage? = nil,
        previewText: String? = nil
    ) {
        self.payload = payload
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.capturedAt = capturedAt
        self.thumbnail = thumbnail
        self.previewText = previewText
    }

    public static var empty: ClipboardContent {
        ClipboardContent(
            payload: .empty,
            kind: .empty,
            title: "Clipboard is Empty",
            subtitle: "Copy text, photos, PDFs, or files to print"
        )
    }
}
