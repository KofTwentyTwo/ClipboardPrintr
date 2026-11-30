import AppKit
import XCTest
@testable import ClipboardPrintr

@MainActor
final class TextFormattingEngineTests: XCTestCase {
    func testPrettyPrintsMinifiedJSON() {
        let raw = #"{"b":2,"a":1}"#
        let options = PrintFormattingOptions(textStyle: .auto, prettyPrintJSON: true)
        let formatted = TextFormattingEngine.formatText(raw, detectedKind: .json, options: options)

        XCTAssertTrue(formatted.string.contains("\n"))
        XCTAssertTrue(formatted.string.contains("\"a\" : 1"))
        XCTAssertTrue(formatted.string.contains("\"b\" : 2"))
    }

    func testMarkdownRendersHeadingsAndStripsRawSyntax() {
        let md = """
        # Main Title

        This has **important** text and `inlineCode`.

        - Item one
        - Item two
        """
        let formatted = TextFormattingEngine.formatText(md, detectedKind: .markdown, options: .default)
        let plain = formatted.string

        XCTAssertTrue(plain.contains("Main Title"))
        XCTAssertFalse(plain.contains("# Main Title"))
        XCTAssertTrue(plain.contains("important"))
        XCTAssertFalse(plain.contains("**important**"))
        XCTAssertTrue(plain.contains("•  Item one"))
    }

    func testDarkModeInkNormalizationFixesWhiteTextOnDarkBackground() {
        let darkAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor.white,
            .backgroundColor: NSColor(calibratedWhite: 0.1, alpha: 1.0)
        ]
        let input = NSAttributedString(string: "Copied from Dark Mode", attributes: darkAttrs)
        let normalized = TextFormattingEngine.normalizeColorsForPrint(input)

        let fg = normalized.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        let bg = normalized.attribute(.backgroundColor, at: 0, effectiveRange: nil) as? NSColor

        XCTAssertNil(bg, "Dark background should be stripped for clean printing")
        let rgb = fg?.usingColorSpace(.deviceRGB)
        XCTAssertNotNil(rgb)
        if let rgb {
            let luminance = 0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.722 * rgb.blueComponent
            XCTAssertLessThan(luminance, 0.3, "White text should be darkened to readable ink")
        }
    }

    func testCodeLineNumbersPrefixEachLine() {
        let code = "let a = 1\nlet b = 2\nlet c = 3"
        var options = PrintFormattingOptions.default
        options.textStyle = .code
        options.showCodeLineNumbers = true

        let formatted = TextFormattingEngine.formatText(code, detectedKind: .code(language: "Swift"), options: options)
        let lines = formatted.string.components(separatedBy: "\n")
        XCTAssertEqual(lines.count, 3)
        XCTAssertTrue(lines[0].contains("1  let a = 1"))
        XCTAssertTrue(lines[2].contains("3  let c = 3"))
    }

    func testTabularBuildsNSTextTableBlocks() {
        let tsv = "ColA\tColB\nVal1\tVal2"
        let formatted = TextFormattingEngine.formatText(tsv, detectedKind: .tabular, options: .default)
        let para = formatted.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        XCTAssertNotNil(para?.textBlocks.first as? NSTextTableBlock)
    }
}
