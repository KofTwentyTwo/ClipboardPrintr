import AppKit
import PDFKit
import XCTest
@testable import ClipboardPrintr

@MainActor
final class ClipboardInspectorTests: XCTestCase {
    func testEmptyPasteboardReturnsEmpty() {
        let pb = NSPasteboard.withUniqueName()
        pb.clearContents()
        let content = ClipboardInspector.inspect(pasteboard: pb)
        XCTAssertTrue(content.isEmpty)
        XCTAssertEqual(content.kind, .empty)
    }

    private func makeWritablePasteboard() throws -> NSPasteboard {
        let pb = NSPasteboard.withUniqueName()
        pb.clearContents()
        guard pb.setString("probe", forType: .string), pb.string(forType: .string) == "probe" else {
            throw XCTSkip("macOS pasteboard daemon (pboard) is unavailable in headless LaunchDaemon sessions")
        }
        pb.clearContents()
        return pb
    }

    func testPlainTextPasteboard() throws {
        let pb = try makeWritablePasteboard()
        pb.setString("Hello ClipboardPrintr!", forType: .string)

        let content = ClipboardInspector.inspect(pasteboard: pb)
        XCTAssertEqual(content.kind, .plainText)
        XCTAssertFalse(content.isEmpty)
        XCTAssertEqual(content.title, "Hello ClipboardPrintr!")
    }

    func testPNGImagePasteboard() throws {
        let pb = try makeWritablePasteboard()

        let pngData = makeSamplePNGData(width: 200, height: 100)
        pb.setData(pngData, forType: .png)

        let content = ClipboardInspector.inspect(pasteboard: pb)
        XCTAssertEqual(content.kind, .image(count: 1))
        XCTAssertNotNil(content.thumbnail)
        if case .images(let items) = content.payload {
            XCTAssertEqual(items.count, 1)
            XCTAssertTrue(items[0].isLandscape)
        } else {
            XCTFail("Expected .images payload")
        }
    }

    func testBrowserCopyImagePrefersImageOverImgTagHTML() throws {
        let pb = try makeWritablePasteboard()

        let pngData = makeSamplePNGData(width: 120, height: 120)
        let html = #"<img src="https://example.com/photo.png" alt="Photo">"#
        pb.declareTypes([.png, .html, .string], owner: nil)
        pb.setData(pngData, forType: .png)
        pb.setData(html.data(using: .utf8), forType: .html)
        pb.setString("https://example.com/photo.png", forType: .string)

        let content = ClipboardInspector.inspect(pasteboard: pb)
        XCTAssertEqual(content.kind, .image(count: 1))
    }

    func testLocalFileURLReadsActualImageFile() throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClipboardPrintrTest_\(UUID().uuidString).png")
        try makeSamplePNGData(width: 300, height: 150).write(to: tempURL)
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let pb = try makeWritablePasteboard()
        pb.writeObjects([tempURL as NSURL])

        let content = ClipboardInspector.inspect(pasteboard: pb)
        XCTAssertEqual(content.kind, .image(count: 1))
        XCTAssertEqual(content.title, tempURL.lastPathComponent)
    }

    func testPDFDataPasteboard() throws {
        let pdfData = makeSamplePDFData()
        let pb = try makeWritablePasteboard()
        pb.setData(pdfData, forType: .pdf)

        let content = ClipboardInspector.inspect(pasteboard: pb)
        XCTAssertEqual(content.kind, .pdf(pageCount: 1))
    }

    func testUnreadableFileURLReturnsSandboxedFileContent() {
        let missingURL = URL(fileURLWithPath: "/nonexistent/sandbox-restricted/report.pdf")
        let content = ClipboardInspector.contentFromFileURLs([missingURL])
        XCTAssertNotNil(content)
        XCTAssertEqual(content?.kind, .sandboxedFile(count: 1))
        XCTAssertEqual(content?.title, "report.pdf")
        if case .sandboxedFiles(let urls) = content?.payload {
            XCTAssertEqual(urls, [missingURL])
        } else {
            XCTFail("Expected .sandboxedFiles payload for unreadable URL")
        }
    }

    private func makeSamplePNGData(width: Int, height: Int) -> Data {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.systemBlue.setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])!
    }

    private func makeSamplePDFData() -> Data {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 200))
        return view.dataWithPDF(inside: view.bounds)
    }
}
