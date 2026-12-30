import AVFoundation
import Foundation

/// Captures live microphone audio via `AVAudioEngine` and streams 16 kHz mono Float32 PCM chunks
/// (exact format required by TinyASR) along with a normalized RMS input level (`0...1`).
public final class TinyASRMicrophone: @unchecked Sendable {
    public enum MicError: LocalizedError {
        case permissionDenied
        case invalidInputFormat
        case converterFailed

        public var errorDescription: String? {
            switch self {
            case .permissionDenied:
                "Microphone access is required for Speak-to-Terminal. Enable it in System Settings → Privacy & Security → Microphone."
            case .invalidInputFormat:
                "No active microphone input device was found."
            case .converterFailed:
                "Could not initialize 16 kHz audio converter."
            }
        }
    }

    private let engine = AVAudioEngine()
    private var isRunning = false

    public init() {}

    public static func requestPermission() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            return true
        case .notDetermined:
            return await withCheckedContinuation { cont in
                AVCaptureDevice.requestAccess(for: .audio) { granted in
                    cont.resume(returning: granted)
                }
            }
        case .denied, .restricted:
            return false
        @unknown default:
            return false
        }
    }

    public func start(
        onSamples: @escaping @Sendable ([Float]) -> Void,
        onLevel: @escaping @Sendable (Float) -> Void
    ) throws {
        stop()
        let inputNode = engine.inputNode
        let hwFormat = inputNode.outputFormat(forBus: 0)
        guard hwFormat.sampleRate > 0, hwFormat.channelCount > 0 else {
            throw MicError.invalidInputFormat
        }
        guard let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: 16_000,
            channels: 1,
            interleaved: false
        ) else {
            throw MicError.converterFailed
        }
        guard let converter = AVAudioConverter(from: hwFormat, to: targetFormat) else {
            throw MicError.converterFailed
        }

        let ratio = 16_000.0 / hwFormat.sampleRate
        inputNode.installTap(onBus: 0, bufferSize: 2048, format: hwFormat) { buffer, _ in
            let outCapacity = AVAudioFrameCount(max(256, ceil(Double(buffer.frameLength) * ratio) + 32))
            guard let outBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: outCapacity) else {
                return
            }

            var provided = false
            var convError: NSError?
            let status = converter.convert(to: outBuffer, error: &convError) { _, outStatus in
                if provided {
                    outStatus.pointee = .noDataNow
                    return nil
                }
                provided = true
                outStatus.pointee = .haveData
                return buffer
            }

            guard status != .error, convError == nil,
                  outBuffer.frameLength > 0,
                  let chData = outBuffer.floatChannelData?[0] else { return }

            let count = Int(outBuffer.frameLength)
            let samples = Array(UnsafeBufferPointer(start: chData, count: count))

            // Compute fast RMS level normalized cleanly for UI meter
            var sumSq: Float = 0
            for s in samples { sumSq += s * s }
            let rms = sqrt(sumSq / Float(max(1, count)))
            let level = min(1.0, max(0.0, rms * 6.5))
            onLevel(level)
            onSamples(samples)
        }

        engine.prepare()
        try engine.start()
        isRunning = true
    }

    public func stop() {
        guard isRunning else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        isRunning = false
    }

    deinit {
        stop()
    }
}
