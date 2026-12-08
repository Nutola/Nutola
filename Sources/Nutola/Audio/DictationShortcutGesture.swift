import Foundation

struct DictationShortcutGesture {
    enum Mode: Equatable {
        case startToggle
        case stopToggle
        case ignore
    }

    enum Action: Equatable {
        case start
        case stop
    }

    static let holdThreshold: TimeInterval = 2

    private(set) var isPressed = false
    private var mode: Mode = .ignore
    private var pressedAt: TimeInterval?

    mutating func press(
        mode: Mode,
        at time: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) -> Action? {
        guard !isPressed else { return nil }
        isPressed = true
        self.mode = mode
        pressedAt = time
        switch mode {
        case .startToggle:
            return .start
        case .stopToggle:
            return .stop
        case .ignore:
            return nil
        }
    }

    mutating func release(at time: TimeInterval = ProcessInfo.processInfo.systemUptime) -> Action? {
        guard isPressed, let pressedAt else { return nil }
        defer { reset() }

        let wasHeldLongEnough = time - pressedAt >= Self.holdThreshold
        if mode == .startToggle && wasHeldLongEnough {
            return .stop
        }
        return nil
    }

    mutating func cancel() {
        reset()
    }

    private mutating func reset() {
        isPressed = false
        mode = .ignore
        pressedAt = nil
    }
}
