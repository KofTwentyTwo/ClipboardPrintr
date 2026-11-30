import AppKit
import PDFKit
import XCTest
@testable import ClipboardPrintr

@MainActor
final class PrintableViewTests: XCTestCase {
    func testLongTextPaginatesAcrossMultiplePages() {
        let paragraph = "ClipboardPrintr formats copied text cleanly with balanced margins, headers, and page numbers. "
        let longText = Array(repeating: paragraph, count: 120).joined(separator: "\n\n")
        let content = ClipboardInspector.contentFromPlainText(longText)
        let printInfo = PrintCoordinator.shared.makePrintInfo(for: content, options: .default)

        let view = PrintableDocumentView(content: content, options: .default, printInfo: printInfo)

        var range = NSRange(location: 0, length: 0)
        XCTAssertTrue(view.knowsPageRange(&range))
        XCTAssertEqual(range.location, 1)
        XCTAssertGreaterThan(range.length, 1, "Long text should flow across multiple pages")

        // Verify actual PDF drawing succeeds without errors
        let page1Rect = view.rectForPage(1)
        let pdfData = view.dataWithPDF(inside: page1Rect)
        let pdfDoc = PDFDocument(data: pdfData)
        XCTAssertEqual(pdfDoc?.pageCount, 1)
    }

    func testLandscapeImageAutoSelectsLandscapeOrientation() {
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 800,
            pixelsHigh: 400,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        let image = NSImage(size: NSSize(width: 800, height: 400))
        image.addRepresentation(rep)

        let item = PrintableImageItem(image: image, caption: "Panorama.png")
        let content = ClipboardContent(
            payload: .images([item]),
            kind: .image(count: 1),
            title: "Panorama.png",
            subtitle: "800 × 400 px"
        )

        let printInfo = PrintCoordinator.shared.makePrintInfo(for: content, options: .default)
        XCTAssertEqual(printInfo.orientation, .landscape)

        let view = PrintableDocumentView(content: content, options: .default, printInfo: printInfo)
        var range = NSRange(location: 0, length: 0)
        XCTAssertTrue(view.knowsPageRange(&range))
        XCTAssertEqual(range.length, 1)

        let pdfData = view.dataWithPDF(inside: view.rectForPage(1))
        XCTAssertNotNil(PDFDocument(data: pdfData))
    }

    func testUpdatingOptionsRecomputesPageCount() {
        let text = Array(repeating: "Line of text for pagination check.", count: 55).joined(separator: "\n")
        let content = ClipboardInspector.contentFromPlainText(text)
        var smallOptions = PrintFormattingOptions.default
        smallOptions.fontSize = .small
        smallOptions.margins = .narrow

        let printInfo = PrintCoordinator.shared.makePrintInfo(for: content, options: smallOptions)
        let view = PrintableDocumentView(content: content, options: smallOptions, printInfo: printInfo)
        let smallPages = view.computedPageCount

        var largeOptions = smallOptions
        largeOptions.fontSize = .extraLarge
        largeOptions.margins = .wide
        view.options = largeOptions

        XCTAssertGreaterThan(view.computedPageCount, smallPages)
    }
}
