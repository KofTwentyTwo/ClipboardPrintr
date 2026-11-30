import XCTest
@testable import ClipboardPrintr

final class ContentClassifierTests: XCTestCase {
    func testClassifiesEmptyAndWhitespace() {
        XCTAssertEqual(ContentClassifier.classify(text: ""), .empty)
        XCTAssertEqual(ContentClassifier.classify(text: "   \n\t  "), .empty)
    }

    func testClassifiesURL() {
        XCTAssertEqual(
            ContentClassifier.classify(text: "https://developer.apple.com/documentation/appkit"),
            .url
        )
    }

    func testClassifiesJSON() {
        let json = #"{"name":"ClipboardPrintr","shortcut":"Shift-Cmd-P","count":3}"#
        XCTAssertEqual(ContentClassifier.classify(text: json), .json)
    }

    func testClassifiesMarkdown() {
        let md = """
        # Release Notes

        Here is a **bold summary** of changes:

        - Added `Shift-Command-P` global shortcut
        - Added Apple Shortcuts integration
        """
        XCTAssertEqual(ContentClassifier.classify(text: md), .markdown)
    }

    func testClassifiesSwiftCode() {
        let swift = """
        import Foundation

        struct Greeter {
            func greet(name: String) -> String {
                guard let first = name.first else { return "Hello" }
                return "Hello, \\(first)"
            }
        }
        """
        XCTAssertEqual(ContentClassifier.classify(text: swift), .code(language: "Swift"))
    }

    func testClassifiesSQL() {
        let sql = "SELECT id, name FROM users WHERE active = true ORDER BY created_at DESC;"
        XCTAssertEqual(ContentClassifier.classify(text: sql), .code(language: "SQL"))
    }

    func testClassifiesTabSeparatedTable() {
        let tsv = """
        Name\tRole\tCity
        Alice\tEngineer\tAustin
        Bob\tDesigner\tSeattle
        """
        XCTAssertEqual(ContentClassifier.classify(text: tsv), .tabular)
    }

    func testFilenameExtensionHintOverrides() {
        XCTAssertEqual(
            ContentClassifier.classify(text: "hello = 1", filename: "config.py"),
            .code(language: "Python")
        )
        XCTAssertEqual(
            ContentClassifier.classify(text: "Just a short note", filename: "README.md"),
            .markdown
        )
    }

    func testClassifiesRegularProse() {
        let prose = "Please pick up milk, eggs, and sourdough bread on the way home tonight."
        XCTAssertEqual(ContentClassifier.classify(text: prose), .plainText)
    }
}
