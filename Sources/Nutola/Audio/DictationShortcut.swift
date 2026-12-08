import AppKit
import Carbon
import Combine
import Foundation

struct DictationShortcut: Equatable, Sendable {
    let keyCode: UInt32
    let modifiers: UInt32

    static let defaultShortcut = DictationShortcut(
        keyCode: UInt32(kVK_ANSI_D),
        modifiers: UInt32(controlKey | optionKey))!

    private static let supportedModifierMask = UInt32(controlKey | optionKey | shiftKey | cmdKey)
    private static let meetingRecordingModifiers = UInt32(controlKey | optionKey)

    init?(keyCode: UInt32, modifiers: UInt32) {
        guard keyCode <= UInt32(UInt16.max),
              modifiers != 0,
              modifiers & Self.supportedModifierMask == modifiers
        else { return nil }
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    init?(storageValue: String) {
        let parts = storageValue.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2,
              let keyCode = UInt32(parts[0]),
              let modifiers = UInt32(parts[1])
        else { return nil }
        self.init(keyCode: keyCode, modifiers: modifiers)
    }

    var storageValue: String { "\(keyCode):\(modifiers)" }

    var displayName: String {
        var result = ""
        if modifiers & UInt32(controlKey) != 0 { result += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { result += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { result += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { result += "⌘" }
        return result + keyName
    }

    var conflictsWithMeetingRecording: Bool {
        keyCode == UInt32(kVK_ANSI_R)
            && modifiers & Self.meetingRecordingModifiers == Self.meetingRecordingModifiers
    }

    static func carbonModifiers(for flags: NSEvent.ModifierFlags) -> UInt32 {
        var result: UInt32 = 0
        if flags.contains(.control) { result |= UInt32(controlKey) }
        if flags.contains(.option) { result |= UInt32(optionKey) }
        if flags.contains(.shift) { result |= UInt32(shiftKey) }
        if flags.contains(.command) { result |= UInt32(cmdKey) }
        return result
    }

    private var keyName: String {
        return switch UInt16(keyCode) {
        case UInt16(kVK_ANSI_A): "A"
        case UInt16(kVK_ANSI_B): "B"
        case UInt16(kVK_ANSI_C): "C"
        case UInt16(kVK_ANSI_D): "D"
        case UInt16(kVK_ANSI_E): "E"
        case UInt16(kVK_ANSI_F): "F"
        case UInt16(kVK_ANSI_G): "G"
        case UInt16(kVK_ANSI_H): "H"
        case UInt16(kVK_ANSI_I): "I"
        case UInt16(kVK_ANSI_J): "J"
        case UInt16(kVK_ANSI_K): "K"
        case UInt16(kVK_ANSI_L): "L"
        case UInt16(kVK_ANSI_M): "M"
        case UInt16(kVK_ANSI_N): "N"
        case UInt16(kVK_ANSI_O): "O"
        case UInt16(kVK_ANSI_P): "P"
        case UInt16(kVK_ANSI_Q): "Q"
        case UInt16(kVK_ANSI_R): "R"
        case UInt16(kVK_ANSI_S): "S"
        case UInt16(kVK_ANSI_T): "T"
        case UInt16(kVK_ANSI_U): "U"
        case UInt16(kVK_ANSI_V): "V"
        case UInt16(kVK_ANSI_W): "W"
        case UInt16(kVK_ANSI_X): "X"
        case UInt16(kVK_ANSI_Y): "Y"
        case UInt16(kVK_ANSI_Z): "Z"
        case UInt16(kVK_ANSI_0): "0"
        case UInt16(kVK_ANSI_1): "1"
        case UInt16(kVK_ANSI_2): "2"
        case UInt16(kVK_ANSI_3): "3"
        case UInt16(kVK_ANSI_4): "4"
        case UInt16(kVK_ANSI_5): "5"
        case UInt16(kVK_ANSI_6): "6"
        case UInt16(kVK_ANSI_7): "7"
        case UInt16(kVK_ANSI_8): "8"
        case UInt16(kVK_ANSI_9): "9"
        case UInt16(kVK_Space): "Space"
        case UInt16(kVK_Return), UInt16(kVK_ANSI_KeypadEnter): "Return"
        case UInt16(kVK_Tab): "Tab"
        case UInt16(kVK_Delete): "Delete"
        case UInt16(kVK_ForwardDelete): "⌦"
        case UInt16(kVK_LeftArrow): "←"
        case UInt16(kVK_RightArrow): "→"
        case UInt16(kVK_UpArrow): "↑"
        case UInt16(kVK_DownArrow): "↓"
        default: "Key \(keyCode)"
        }
    }
}

extension Notification.Name {
    static let nutolaDictationShortcutDidChange = Notification.Name("NutolaDictationShortcutDidChange")
    static let nutolaDictationShortcutRegistrationFailed = Notification.Name("NutolaDictationShortcutRegistrationFailed")
}

@MainActor
final class DictationShortcutCapture: ObservableObject {
    @Published private(set) var isCapturing = false
    @Published private(set) var errorMessage: String?

    private var localMonitor: Any?
    private var capturedKeyCode: UInt16?

    func begin(onCapture: @escaping (DictationShortcut) -> Void) {
        cancel()
        errorMessage = nil
        isCapturing = true

        guard let monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp], handler: { [weak self] event in
            guard let self else { return event }

            if let capturedKeyCode = self.capturedKeyCode {
                if event.type == .keyUp, event.keyCode == capturedKeyCode {
                    self.removeMonitor()
                }
                return nil
            }

            guard self.isCapturing, event.type == .keyDown else { return event }
            let modifiers = DictationShortcut.carbonModifiers(for: event.modifierFlags)
            if event.keyCode == UInt16(kVK_Escape), modifiers == 0 {
                self.cancel()
                return nil
            }
            guard modifiers != 0 else {
                self.errorMessage = "Include a modifier key, such as Control, Option, Shift, or Command."
                NSSound.beep()
                return nil
            }
            guard let shortcut = DictationShortcut(
                keyCode: UInt32(event.keyCode),
                modifiers: modifiers)
            else {
                self.errorMessage = "That key combination is not supported. Try another."
                NSSound.beep()
                return nil
            }
            guard !shortcut.conflictsWithMeetingRecording else {
                self.errorMessage = "⌃⌥R is reserved for meeting recording. Choose another shortcut."
                NSSound.beep()
                return nil
            }

            self.isCapturing = false
            self.errorMessage = nil
            self.capturedKeyCode = event.keyCode
            onCapture(shortcut)
            return nil
        }) else {
            isCapturing = false
            errorMessage = "Nutola could not start shortcut capture. Try again."
            return
        }
        localMonitor = monitor
    }

    func cancel() {
        isCapturing = false
        errorMessage = nil
        removeMonitor()
    }

    private func removeMonitor() {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
        capturedKeyCode = nil
    }

    deinit {
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
    }
}
