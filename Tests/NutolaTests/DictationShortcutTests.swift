import Carbon
import XCTest
@testable import Nutola

final class DictationShortcutTests: XCTestCase {
    func testDefaultShortcutKeepsCurrentBindingAndDisplay() {
        XCTAssertEqual(DictationShortcut.defaultShortcut.displayName, "⌃⌥D")
        XCTAssertEqual(
            DictationShortcut(storageValue: DictationShortcut.defaultShortcut.storageValue),
            .defaultShortcut)
    }

    func testShortcutRoundTripsItsKeyAndModifiers() {
        let shortcut = DictationShortcut(
            keyCode: UInt32(kVK_ANSI_K),
            modifiers: UInt32(cmdKey | shiftKey))!

        XCTAssertEqual(DictationShortcut(storageValue: shortcut.storageValue), shortcut)
        XCTAssertEqual(shortcut.displayName, "⇧⌘K")
    }

    func testRejectsShortcutsWithoutModifiersOrUnknownFlags() {
        XCTAssertNil(DictationShortcut(keyCode: UInt32(kVK_ANSI_A), modifiers: 0))
        XCTAssertNil(DictationShortcut(keyCode: UInt32(kVK_ANSI_A), modifiers: 0x8000_0000))
        XCTAssertNil(DictationShortcut(storageValue: "not-a-shortcut"))
    }

    func testMeetingRecordingShortcutIsReserved() {
        let shortcut = DictationShortcut(
            keyCode: UInt32(kVK_ANSI_R),
            modifiers: UInt32(controlKey | optionKey))!

        XCTAssertTrue(shortcut.conflictsWithMeetingRecording)
    }

    func testOtherKeyRemainsAvailableWithMeetingModifiers() {
        let shortcut = DictationShortcut(
            keyCode: UInt32(kVK_ANSI_D),
            modifiers: UInt32(controlKey | optionKey))!

        XCTAssertFalse(shortcut.conflictsWithMeetingRecording)
    }
}
