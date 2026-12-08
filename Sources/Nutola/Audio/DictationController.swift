import AppKit
import ApplicationServices
import Combine
import CoreGraphics
import Foundation

/// System-wide voice typing. Audio is written to a temporary file so Nutola can
/// reuse its on-device SpeechAnalyzer pipeline, then deleted after transcription.
enum VoiceTypingLanguage: String, CaseIterable, Identifiable {
    case automatic = "auto"
    case englishUS = "en-US"
    case brazilianPortuguese = "pt-BR"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .automatic: "Automatic (macOS language)"
        case .englishUS: "English (US)"
        case .brazilianPortuguese: "Português (Brasil)"
        }
    }

    var localeOverride: Locale? {
        switch self {
        case .automatic: nil
        case .englishUS, .brazilianPortuguese: Locale(identifier: rawValue)
        }
    }
}

@MainActor
final class DictationController: ObservableObject {
    static let shared = DictationController()

    enum Status: Equatable {
        case idle
        case starting
        case recording
        case transcribing
    }

    static var shortcutDescription: String { AppSettings.voiceTypingShortcut.displayName }

    @Published private(set) var status: Status = .idle
    @Published private(set) var message: String?

    var isRecording: Bool { status == .recording }
    var isTranscribing: Bool { status == .starting || status == .transcribing }

    private var recorder: MicRecorder?
    private var audioURL: URL?
    private var messageTask: Task<Void, Never>?
    private var isTerminating = false
    private var stopWhenRecordingReady = false

    func toggle() {
        switch status {
        case .idle:
            Task { await start() }
        case .recording:
            stop()
        case .starting, .transcribing:
            break
        }
    }

    func start() async {
        guard status == .idle, !isTerminating else { return }
        stopWhenRecordingReady = false
        status = .starting
        guard !AppState.shared.isRecording else {
            status = .idle
            stopWhenRecordingReady = false
            showMessage("Stop meeting recording before dictating.")
            return
        }

        message = nil
        if !MicRecorder.permissionGranted {
            guard await MicRecorder.requestPermission() else {
                status = .idle
                stopWhenRecordingReady = false
                showMessage("Microphone access is required for dictation.")
                return
            }
        }
        guard !isTerminating else { return }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("nutola-dictation-\(UUID().uuidString).m4a")
        let recorder = MicRecorder()
        self.audioURL = url
        self.recorder = recorder
        do {
            try await Task.detached(priority: .userInitiated) {
                try recorder.start(
                    writingTo: url,
                    sourceApp: "Nutola Dictation",
                    inputDeviceUID: AppSettings.voiceTypingInputDeviceUID)
            }.value
            guard !isTerminating else { return }
            status = .recording
            NutolaConsoleLog.recording("dictation started")
            if stopWhenRecordingReady {
                stopWhenRecordingReady = false
                stop()
            }
        } catch {
            try? FileManager.default.removeItem(at: url)
            self.audioURL = nil
            self.recorder = nil
            stopWhenRecordingReady = false
            showMessage("Could not start dictation: \(error.localizedDescription)")
            status = .idle
        }
    }

    func stop() {
        if status == .starting {
            stopWhenRecordingReady = true
            NutolaConsoleLog.recording("dictation stop queued until microphone is ready")
            return
        }
        guard status == .recording, let recorder, let audioURL else { return }
        self.recorder = nil
        status = .transcribing
        NutolaConsoleLog.recording("dictation stopped; transcribing")

        Task {
            defer {
                try? FileManager.default.removeItem(at: audioURL)
                self.audioURL = nil
                status = .idle
            }
            do {
                await Task.detached(priority: .userInitiated) { recorder.stop() }.value
                try await Transcriber.ensureModel(progress: nil)
                let output = try await Transcriber.transcribeFile(
                    at: audioURL,
                    localeOverride: AppSettings.voiceTypingLanguage.localeOverride)
                let transcript = output.segments
                    .sorted { $0.start < $1.start }
                    .map(\.text)
                    .joined(separator: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !transcript.isEmpty else { throw TranscriberError.emptyAudio }

                let cleaned = FillerWordRemover.clean(transcript)
                let text = PersonalDictionaryStore().apply(to: cleaned)
                guard !text.isEmpty else { throw TranscriberError.emptyAudio }
                insertOrCopy(text)
                NutolaConsoleLog.recording("dictation transcribed and delivered")
            } catch {
                if recorder.captureStats.peakLevel == 0 {
                    showMessage("No microphone audio detected. Choose another input in Nutola Settings → General → Voice typing.")
                } else {
                    showMessage("Dictation failed: \(error.localizedDescription)")
                }
                NutolaConsoleLog.recording("dictation failed — \(error.localizedDescription)")
            }
        }
    }

    func prepareForTermination() {
        isTerminating = true
        messageTask?.cancel()
        recorder?.stop()
        recorder = nil
        stopWhenRecordingReady = false
        if let audioURL { try? FileManager.default.removeItem(at: audioURL) }
        audioURL = nil
        status = .idle
    }

    private func insertOrCopy(_ text: String) {
        guard AccessibilityPermission.isTrusted else {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            showMessage("Dictation copied. Enable Accessibility to paste into chats automatically.")
            return
        }

        guard !focusedFieldIsSecure() else {
            showMessage("Nutola won't insert dictated text into a secure field.")
            return
        }

        guard typeIntoFocusedField(text) else {
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            showMessage("Dictation copied, but Nutola could not type it automatically.")
            return
        }
        showMessage("Dictation inserted.")
    }

    private func focusedFieldIsSecure() -> Bool {
        let systemWide = AXUIElementCreateSystemWide()
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &focused) == .success,
              let focused,
              CFGetTypeID(focused) == AXUIElementGetTypeID()
        else { return false }
        let element = focused as! AXUIElement

        var subrole: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole) == .success
        else { return false }
        return (subrole as? String) == (kAXSecureTextFieldSubrole as String)
    }

    /// Sends Unicode text to the currently focused field without replacing the
    /// user's clipboard. CGEvent accepts at most 20 UTF-16 code units per event.
    private func typeIntoFocusedField(_ text: String) -> Bool {
        guard let source = CGEventSource(stateID: .combinedSessionState) else { return false }
        var chunk = ""
        for character in text {
            let candidate = chunk + String(character)
            if candidate.utf16.count > 20 {
                guard postUnicode(chunk, source: source) else { return false }
                chunk = String(character)
            } else {
                chunk = candidate
            }
        }
        return chunk.isEmpty || postUnicode(chunk, source: source)
    }

    private func postUnicode(_ text: String, source: CGEventSource) -> Bool {
        let codeUnits = Array(text.utf16)
        guard let event = CGEvent(
            keyboardEventSource: source,
            virtualKey: 0,
            keyDown: true)
        else { return false }
        codeUnits.withUnsafeBufferPointer { buffer in
            event.keyboardSetUnicodeString(
                stringLength: buffer.count,
                unicodeString: buffer.baseAddress)
        }
        event.post(tap: .cghidEventTap)
        return true
    }

    private func showMessage(_ value: String) {
        messageTask?.cancel()
        message = value
        messageTask = Task {
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            message = nil
        }
    }
}
