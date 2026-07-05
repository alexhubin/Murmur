import AVFoundation
import Observation

enum RecorderError: LocalizedError {
    case noInputDevice
    case converterUnavailable

    var errorDescription: String? {
        switch self {
        case .noInputDevice: "No audio input device available."
        case .converterUnavailable: "Could not create audio converter for the input format."
        }
    }
}

@Observable
final class AudioRecorder {
    struct Recording: Equatable {
        let url: URL
        let duration: TimeInterval
    }

    private(set) var isRecording = false
    private(set) var startedAt: Date?
    private(set) var errorMessage: String?
    private(set) var permissionDenied = false
    /// Smoothed microphone level (0…1) while recording, for the overlay waveform.
    private(set) var audioLevel: Float = 0

    /// Mirror of the system microphone authorization, kept observable so the
    /// menu updates the moment it changes.
    private(set) var microphoneStatus = AVCaptureDevice.authorizationStatus(for: .audio)

    /// Until the app makes its first request, it doesn't appear in System
    /// Settings → Privacy → Microphone at all — the list can't be edited by
    /// hand, so we must surface an in-app button to trigger the request.
    var microphoneUndetermined: Bool { microphoneStatus == .notDetermined }
    var microphoneAuthorized: Bool { microphoneStatus == .authorized }

    /// Triggers the system microphone prompt directly, independent of the
    /// hotkey/recording path. This is what registers the app in the
    /// Microphone privacy list.
    func requestMicrophonePermission() async {
        dictationLog.info("mic request: status before = \(self.microphoneStatus.rawValue)")
        let granted = await requestMicrophoneAccess()
        permissionDenied = !granted
        microphoneStatus = AVCaptureDevice.authorizationStatus(for: .audio)
        dictationLog.info("mic request: granted=\(granted) status after = \(self.microphoneStatus.rawValue)")
    }

    private var engine: AVAudioEngine?
    private var sink: RecordingSink?
    @ObservationIgnored private var levelTask: Task<Void, Never>?

    func start() async {
        guard !isRecording else { return }
        errorMessage = nil

        guard await requestMicrophoneAccess() else {
            permissionDenied = true
            microphoneStatus = AVCaptureDevice.authorizationStatus(for: .audio)
            return
        }
        permissionDenied = false
        microphoneStatus = AVCaptureDevice.authorizationStatus(for: .audio)

        do {
            // Recordings are transient: they live in the temp directory and
            // are deleted by the caller once transcription finishes.
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(Self.makeFileName())

            let engine = AVAudioEngine()
            let input = engine.inputNode
            let hardwareFormat = input.outputFormat(forBus: 0)
            guard hardwareFormat.sampleRate > 0 else {
                throw RecorderError.noInputDevice
            }

            let sink = try RecordingSink(fileURL: url, inputFormat: hardwareFormat)
            sink.installTap(on: input, format: hardwareFormat)
            engine.prepare()
            try engine.start()

            self.engine = engine
            self.sink = sink
            startedAt = Date()
            isRecording = true
            startLevelUpdates()
        } catch {
            errorMessage = error.localizedDescription
            teardown()
        }
    }

    @discardableResult
    func stop() -> Recording? {
        guard isRecording, let engine, let sink else { return nil }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()

        let result = sink.finish()
        teardown()
        return Recording(url: result.url, duration: result.duration)
    }

    private func startLevelUpdates() {
        levelTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(50))
                guard let self, let sink = self.sink else { break }
                audioLevel = audioLevel * 0.5 + sink.currentLevel() * 0.5
            }
        }
    }

    private func teardown() {
        levelTask?.cancel()
        levelTask = nil
        engine = nil
        sink = nil
        startedAt = nil
        isRecording = false
        audioLevel = 0
    }

    private func requestMicrophoneAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            true
        case .notDetermined:
            await AVCaptureDevice.requestAccess(for: .audio)
        default:
            false
        }
    }

    private static func makeFileName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return "murmur-\(formatter.string(from: Date())).wav"
    }
}
