import Carbon.HIToolbox
import XCTest
@testable import ClipboardPrintr

final class HotkeyShortcutTests: XCTestCase {
    func testDefaultShortcutIsShiftCommandP() {
        let shortcut = HotkeyShortcut.defaultPrintShortcut
        XCTAssertEqual(shortcut.keyCode, UInt32(kVK_ANSI_P))
        XCTAssertEqual(shortcut.carbonModifiers, UInt32(cmdKey | shiftKey))
        XCTAssertEqual(shortcut.displayString, "⇧⌘P")
    }

    func testCodableRoundTrip() throws {
        let original = HotkeyShortcut(keyCode: UInt32(kVK_ANSI_K), carbonModifiers: UInt32(controlKey | optionKey | cmdKey))
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(HotkeyShortcut.self, from: data)
        XCTAssertEqual(decoded, original)
        XCTAssertEqual(decoded.displayString, "⌃⌥⌘K")
    }
}
