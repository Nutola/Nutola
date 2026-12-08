import XCTest
@testable import Nutola

final class DictationShortcutGestureTests: XCTestCase {
    func testShortPressStartsToggleRecordingAndDoesNotStopOnRelease() {
        var gesture = DictationShortcutGesture()

        XCTAssertEqual(gesture.press(mode: .startToggle, at: 10), .start)
        XCTAssertNil(gesture.release(at: 11.9))
    }

    func testLongPressStopsRecordingWhenReleased() {
        var gesture = DictationShortcutGesture()

        XCTAssertEqual(gesture.press(mode: .startToggle, at: 10), .start)
        XCTAssertEqual(gesture.release(at: 12), .stop)
    }

    func testShortPressStopsAnExistingToggleRecordingOnPress() {
        var gesture = DictationShortcutGesture()

        XCTAssertEqual(gesture.press(mode: .stopToggle, at: 10), .stop)
        XCTAssertNil(gesture.release(at: 10.1))
    }

    func testReleaseBeforeThresholdKeepsToggleMode() {
        var gesture = DictationShortcutGesture()

        XCTAssertEqual(gesture.press(mode: .startToggle, at: 10), .start)
        XCTAssertNil(gesture.release(at: 11.99))
    }

    func testRepeatedPressWhileHeldDoesNotTriggerAnotherAction() {
        var gesture = DictationShortcutGesture()

        XCTAssertEqual(gesture.press(mode: .startToggle, at: 10), .start)
        XCTAssertNil(gesture.press(mode: .startToggle, at: 11))
        XCTAssertNil(gesture.release(at: 11.5))
    }

    func testIgnoredPressDoesNotStartOrStopRecording() {
        var gesture = DictationShortcutGesture()

        XCTAssertNil(gesture.press(mode: .ignore, at: 10))
        XCTAssertNil(gesture.release(at: 12))
    }
}
