import XCTest
@testable import ClipboardPrintr

final class URLCommandHandlerTests: XCTestCase {
    func testParseDefaultPrintCommand() {
        let url = URL(string: "clipboardprintr://print")!
        let cmd = URLCommandHandler.parse(url: url)
        XCTAssertEqual(cmd, .printClipboard(direct: false, overrides: URLFormattingOverrides()))
    }

    func testParsePrintWithOverrides() {
        let url = URL(string: "clipboardprintr://print?direct=true&style=code&margins=narrow&linenumbers=true&header=false")!
        let cmd = URLCommandHandler.parse(url: url)
        let expectedOverrides = URLFormattingOverrides(
            textStyle: .code,
            margins: .narrow,
            showHeader: false,
            showCodeLineNumbers: true
        )
        XCTAssertEqual(cmd, .printClipboard(direct: true, overrides: expectedOverrides))

        let applied = expectedOverrides.applying(to: .default)
        XCTAssertEqual(applied.textStyle, .code)
        XCTAssertEqual(applied.margins, .narrow)
        XCTAssertFalse(applied.showHeader)
        XCTAssertTrue(applied.showCodeLineNumbers)
    }

    func testParsePrintTextCommand() {
        let url = URL(string: "clipboardprintr://print?text=Hello%20World&title=Note.txt")!
        let cmd = URLCommandHandler.parse(url: url)
        XCTAssertEqual(cmd, .printText(text: "Hello World", title: "Note.txt", direct: false, overrides: URLFormattingOverrides()))
    }

    func testParseSettingsCommand() {
        let url = URL(string: "clipboardprintr://settings")!
        XCTAssertEqual(URLCommandHandler.parse(url: url), .openSettings)
    }

    func testRejectsUnknownScheme() {
        let url = URL(string: "https://example.com/print")!
        XCTAssertNil(URLCommandHandler.parse(url: url))
    }
}
