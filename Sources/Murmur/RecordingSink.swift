import AVFoundation

/// Receives buffers from the audio render thread, converts them to
/// 16 kHz mono Int16, and streams them into a WAV file.
///
/// `write(_:)` is called on the realtime audio thread while `finish()` is
/// called from the main actor, so access to the file is guarded by a lock.
nonisolated final class RecordingSink: @unchecked Sendable {
    static let targetFormat = AVAudioFormat(
        commonFormat: .pcmFormatInt16,
        sampleRate: 16000,
        channels: 1,
        interleaved: true
    )!

    private let url: URL
    private let converter: AVAudioConverter
    private let sampleRateRatio: Double
    private let lock = NSLock()
    private var file: AVAudioFile?
    private var framesWritten: AVAudioFramePosition = 0
    private var latestPeak: Float = 0

    init(fileURL: URL, inputFormat: AVAudioFormat) throws {
        guard let converter = AVAudioConverter(from: inputFormat, to: Self.targetFormat) else {
            throw RecorderError.converterUnavailable
        }
        url = fileURL
        self.converter = converter
        sampleRateRatio = Self.targetFormat.sampleRate / inputFormat.sampleRate
        file = try AVAudioFile(
            forWriting: fileURL,
            settings: Self.targetFormat.settings,
            commonFormat: .pcmFormatInt16,
            interleaved: true
        )
    }

    /// Installs the render-thread tap. Lives here (not in AudioRecorder)
    /// so the closure is formed in a nonisolated context — with
    /// MainActor-by-default, a closure created inside AudioRecorder would
    /// be MainActor-isolated and trap when AVFoundation invokes it on the
    /// audio queue.
    func installTap(on input: AVAudioInputNode, format: AVAudioFormat) {
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [self] buffer, _ in
            write(buffer)
        }
    }

    func write(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        guard let file else { return }

        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * sampleRateRatio) + 64
        guard let converted = AVAudioPCMBuffer(pcmFormat: Self.targetFormat, frameCapacity: capacity) else {
            return
        }

        // The input block is @Sendable in the SDK but convert() calls it
        // synchronously on this thread, so these captures are safe.
        nonisolated(unsafe) var bufferVended = false
        nonisolated(unsafe) let input = buffer
        var conversionError: NSError?
        converter.convert(to: converted, error: &conversionError) { _, status in
            if bufferVended {
                status.pointee = .noDataNow
                return nil
            }
            bufferVended = true
            status.pointee = .haveData
            return input
        }
        guard conversionError == nil, converted.frameLength > 0 else { return }

        if let channel = converted.int16ChannelData {
            var peak: Int32 = 0
            for i in 0..<Int(converted.frameLength) {
                peak = max(peak, abs(Int32(channel[0][i])))
            }
            latestPeak = Float(peak) / Float(Int16.max)
        }

        do {
            try file.write(from: converted)
            framesWritten += AVAudioFramePosition(converted.frameLength)
        } catch {
            // Dropping a buffer is preferable to crashing the render thread.
        }
    }

    /// Peak amplitude (0…1) of the most recent buffer, for the level meter.
    func currentLevel() -> Float {
        lock.lock()
        defer { lock.unlock() }
        return latestPeak
    }

    /// Flushes the converter tail, closes the file (finalizing the WAV
    /// header), and returns where the recording landed.
    func finish() -> (url: URL, duration: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }

        if let file,
           let tail = AVAudioPCMBuffer(pcmFormat: Self.targetFormat, frameCapacity: 4096) {
            converter.convert(to: tail, error: nil) { _, status in
                status.pointee = .endOfStream
                return nil
            }
            if tail.frameLength > 0, (try? file.write(from: tail)) != nil {
                framesWritten += AVAudioFramePosition(tail.frameLength)
            }
        }
        file = nil

        return (url, Double(framesWritten) / Self.targetFormat.sampleRate)
    }
}
