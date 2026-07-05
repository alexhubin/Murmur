import AppKit
import Observation
import os

nonisolated let dictationLog = Logger(subsystem: loggingSubsystem, category: "dictation")

/// Owns the whole dictation flow: hotkey → record → transcribe → clean → paste.
@Observable
final class DictationController {
    enum Phase: Equatable {
        case idle, recording, transcribing, cleaning, pasting

        var label: String {
            switch self {
            case .idle: "Ready"
            case .recording: "Recording…"
            case .transcribing: "Transcribing…"
            case .cleaning: "Cleaning up…"
            case .pasting: "Pasting…"
            }
        }
    }

    private(set) var phase: Phase = .idle {
        didSet {
            dictationLog.info("phase → \(self.phase.label)")
            overlay.setVisible(phase != .idle)
        }
    }
    private(set) var hotkeyActive = false
    private(set) var accessibilityGranted = HotkeyMonitor.isTrusted
    private(set) var lastTranscript: String?
    private(set) var lastError: String?

    let recorder = AudioRecorder()
    private let monitor = HotkeyMonitor()
    private let overlay = DictationOverlay()
    @ObservationIgnored private var accessibilityPoll: Task<Void, Never>?

    /// Ignore accidental taps shorter than this.
    private static let minimumDuration: TimeInterval = 0.3

    /// Mascot mood for the current phase, shared by the menu bar icon and
    /// the popover badge.
    var mood: CatMood {
        switch phase {
        case .idle: .idle
        case .recording: .listening
        case .transcribing, .cleaning, .pasting: .speaking
        }
    }

    var menuBarIcon: NSImage {
        switch mood {
        case .idle: MenuBarIcon.idle
        case .listening: MenuBarIcon.listening
        case .speaking: MenuBarIcon.speaking
        }
    }

    init() {
        monitor.onPress = { [weak self] in self?.hotkeyPressed() }
        monitor.onRelease = { [weak self] in self?.hotkeyReleased() }
        overlay.attach(to: self)
        dictationLog.info("launch: mic status=\(self.recorder.microphoneStatus.rawValue) trusted=\(HotkeyMonitor.isTrusted)")
        // Ask for the microphone up front on first launch so the app registers
        // in System Settings → Privacy → Microphone and the permission is ready
        // before the first dictation. (Must run outside Xcode's debugger, or
        // TCC attributes the request to Xcode and no prompt appears.)
        if recorder.microphoneUndetermined {
            Task { await recorder.requestMicrophonePermission() }
        }
        refreshAccessibility()
        // AXIsProcessTrusted() caches its result for the life of the process,
        // so a granted permission often isn't seen until relaunch. Creating
        // the event tap, on the other hand, reflects the live TCC state — so
        // we keep retrying it in the background until it succeeds.
        startAccessibilityPolling()
    }

    /// Tries to (re)activate the event tap. Successful tap creation is the
    /// real signal that Accessibility is granted — more reliable than
    /// `AXIsProcessTrusted()`, which goes stale within a running process.
    func refreshAccessibility() {
        if !hotkeyActive {
            hotkeyActive = monitor.start()
        }
        accessibilityGranted = hotkeyActive || HotkeyMonitor.isTrusted
    }

    private func startAccessibilityPolling() {
        guard !hotkeyActive else { return }
        accessibilityPoll?.cancel()
        accessibilityPoll = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                refreshAccessibility()
                if hotkeyActive { return }
            }
        }
    }

    func requestAccessibility() {
        HotkeyMonitor.promptForAccess()
    }

    private func hotkeyPressed() {
        guard phase == .idle, !recorder.isRecording else { return }
        lastError = nil
        phase = .recording
        Task {
            await recorder.start()
            if phase != .recording {
                // Hotkey was released before the engine finished starting —
                // discard whatever it managed to capture.
                if let leftover = recorder.stop() {
                    Self.discard(leftover)
                }
            } else if !recorder.isRecording {
                // Engine failed to start (no permission, no device, …).
                lastError = recorder.errorMessage ?? "Could not start recording."
                phase = .idle
            }
        }
    }

    private func hotkeyReleased() {
        guard phase == .recording else { return }
        guard let recording = recorder.stop() else {
            phase = .idle
            return
        }
        guard recording.duration >= Self.minimumDuration else {
            Self.discard(recording)
            phase = .idle
            return
        }
        Task { await process(recording) }
    }

    private func process(_ recording: AudioRecorder.Recording) async {
        defer { Self.discard(recording) }
        do {
            guard let apiKey = Self.resolveAPIKey() else {
                throw GroqClient.GroqError.missingAPIKey
            }
            let client = GroqClient(apiKey: apiKey)

            phase = .transcribing
            let raw = try await client.transcribe(fileURL: recording.url)
            guard !raw.isEmpty else {
                phase = .idle
                return
            }

            phase = .cleaning
            let model = UserDefaults.standard.string(forKey: SettingsKeys.cleanupModel) ?? CleanupModels.default
            let cleaned = try await client.cleanup(transcript: raw, model: model)

            phase = .pasting
            try await Paster.paste(cleaned)
            lastTranscript = cleaned
        } catch {
            dictationLog.error("pipeline failed: \(error.localizedDescription)")
            lastError = error.localizedDescription
        }
        phase = .idle
    }

    private static func discard(_ recording: AudioRecorder.Recording) {
        try? FileManager.default.removeItem(at: recording.url)
    }

    private static func resolveAPIKey() -> String? {
        if let stored = UserDefaults.standard.string(forKey: SettingsKeys.apiKey)?
            .trimmingCharacters(in: .whitespaces),
            !stored.isEmpty {
            return stored
        }
        return EnvFile.value(for: "GROQ_API_KEY")
    }
}
