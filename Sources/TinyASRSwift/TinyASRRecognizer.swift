import CTinyASR
import Dispatch
import Foundation

/// A timed word emitted by TinyASR.
public struct TinyASRWord: Equatable, Codable, Sendable {
    public let text: String
    public let start: Double?
    public let end: Double?
    public let join: Bool?

    public init(text: String, start: Double? = nil, end: Double? = nil, join: Bool? = nil) {
        self.text = text
        self.start = start
        self.end = end
        self.join = join
    }
}

/// Streaming recognition event parsed from TinyASR's JSON output.
public enum TinyASREvent: Equatable, Sendable {
    case commit([TinyASRWord])
    case replace([TinyASRWord])
    case partial(open: [TinyASRWord], tail: [TinyASRWord])
    case endOfUtterance(at: Double, probability: Double)
}

/// Maintains the live accumulated transcript from streaming `TinyASREvent` updates.
public struct TinyASRTranscriptAccumulator: Equatable, Sendable {
    public private(set) var committedWords: [TinyASRWord] = []
    public private(set) var partialWords: [TinyASRWord] = []

    public init() {}

    public mutating func apply(_ events: [TinyASREvent]) {
        for event in events {
            switch event {
            case .commit(let words):
                committedWords.append(contentsOf: words)
                partialWords = []
            case .replace(let words):
                committedWords = words
                partialWords = []
            case .partial(let open, let tail):
                partialWords = open + tail
            case .endOfUtterance:
                break
            }
        }
    }

    public mutating func reset() {
        committedWords = []
        partialWords = []
    }

    public var committedText: String {
        Self.join(committedWords)
    }

    public var partialText: String {
        Self.join(partialWords)
    }

    public var fullText: String {
        Self.join(committedWords + partialWords)
    }

    public static func join(_ words: [TinyASRWord]) -> String {
        var out = ""
        for word in words {
            let t = word.text
            if t.isEmpty { continue }
            if t == "\n" || t == "\n\n" || word.join == true {
                out += t
            } else if out.isEmpty || out.hasSuffix("\n") || out.hasSuffix(" ") {
                out += t
            } else {
                out += " " + t
            }
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Errors thrown by `TinyASRModel` and `TinyASRSession`.
public enum TinyASRError: LocalizedError {
    case loadFailed(String)
    case sessionFailed(String)

    public var errorDescription: String? {
        switch self {
        case .loadFailed(let msg): "Failed to load TinyASR model: \(msg)"
        case .sessionFailed(let msg): "Failed to start TinyASR session: \(msg)"
        }
    }
}

/// Loaded TinyASR recognizer + Silero VAD pair. Immutable once configured and safe to reuse across sessions.
public final class TinyASRModel: @unchecked Sendable {
    public static var libraryVersion: UInt32 {
        tinyasr_version()
    }

    fileprivate let raw: OpaquePointer
    public let languages: [String]
    public let chunkDurationMs: UInt32

    public init(asrModelURL: URL, vadModelURL: URL, useGCDParallelism: Bool = true) throws {
        var errBuf = [CChar](repeating: 0, count: 512)
        guard let ptr = asrModelURL.path.withCString({ asrPath in
            vadModelURL.path.withCString { vadPath in
                tinyasr_load_file(asrPath, vadPath, &errBuf, errBuf.count)
            }
        }) else {
            let reason = String(cString: errBuf)
            throw TinyASRError.loadFailed(reason.isEmpty ? "Unknown error" : reason)
        }
        self.raw = ptr

        let count = tinyasr_lang_count(ptr)
        var langs: [String] = []
        langs.reserveCapacity(Int(count))
        for i in 0..<count {
            if let cStr = tinyasr_lang(ptr, i) {
                langs.append(String(cString: cStr))
            }
        }
        self.languages = langs
        self.chunkDurationMs = tinyasr_chunk_ms(ptr)

        if useGCDParallelism {
            let perfCores = Self.performanceCoreCount()
            if perfCores > 1 {
                tinyasr_set_parallel_for(ptr, tinyASRGCDParallelFor, nil, UInt32(perfCores))
            }
        }
    }

    deinit {
        tinyasr_free(raw)
    }

    public func startSession(language: String, beam: UInt32 = 4, lowCPU: Bool = false) throws -> TinyASRSession {
        try TinyASRSession(model: self, language: language, beam: beam, lowCPU: lowCPU)
    }

    private static func performanceCoreCount() -> Int {
        var count: Int32 = 0
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("hw.perflevel0.physicalcpu", &count, &size, nil, 0) == 0, count > 0 {
            return Int(count)
        }
        return max(1, min(4, ProcessInfo.processInfo.activeProcessorCount))
    }
}

private func tinyASRGCDParallelFor(
    _ user: UnsafeMutableRawPointer?,
    _ count: Int,
    _ task: tinyasr_task?,
    _ ctx: UnsafeMutableRawPointer?
) {
    guard let task, count > 0 else { return }
    DispatchQueue.concurrentPerform(iterations: count) { i in
        task(ctx, i)
    }
}

/// Live streaming speech recognition session. Call from one serial queue at a time.
public final class TinyASRSession {
    private let model: TinyASRModel
    private let raw: OpaquePointer
    public let resolvedLanguage: String

    fileprivate init(model: TinyASRModel, language: String, beam: UInt32, lowCPU: Bool) throws {
        self.model = model
        var errBuf = [CChar](repeating: 0, count: 512)
        guard let ptr = language.withCString({ langPtr in
            tinyasr_session_new(model.raw, langPtr, nil, beam, lowCPU ? 1 : 0, &errBuf, errBuf.count)
        }) else {
            let reason = String(cString: errBuf)
            throw TinyASRError.sessionFailed(reason.isEmpty ? "Unknown error" : reason)
        }
        self.raw = ptr
        self.resolvedLanguage = tinyasr_session_lang(ptr).map { String(cString: $0) } ?? language
    }

    deinit {
        tinyasr_session_free(raw)
    }

    /// Context biasing: pass project names, provider names, or domain vocabulary so TinyASR prefers them.
    public func setContext(title: String? = nil, description: String? = nil, caption: String? = nil, score: Float = 0) {
        withOptionalCString(title) { t in
            withOptionalCString(description) { d in
                withOptionalCString(caption) { c in
                    tinyasr_session_set_context(raw, t, d, c, score)
                }
            }
        }
    }

    /// Pushes mono 16 kHz Float32 PCM audio in `[-1, 1]` and returns parsed streaming events.
    public func push(samples: [Float]) -> [TinyASREvent] {
        guard !samples.isEmpty else { return [] }
        let json: String? = samples.withUnsafeBufferPointer { buf in
            guard let base = buf.baseAddress else { return nil }
            guard let cStr = tinyasr_session_push(raw, base, buf.count) else { return nil }
            return String(cString: cStr)
        }
        guard let json else { return [] }
        return Self.parseEvents(json: json)
    }

    /// Finalizes the session, triggering the full-context second pass over remaining audio.
    public func finish() -> [TinyASREvent] {
        guard let cStr = tinyasr_session_finish(raw) else { return [] }
        return Self.parseEvents(json: String(cString: cStr))
    }

    public static func parseEvents(json: String) -> [TinyASREvent] {
        guard let data = json.data(using: .utf8),
              let rawItems = try? JSONDecoder().decode([RawEvent].self, from: data) else {
            return []
        }
        var out: [TinyASREvent] = []
        for item in rawItems {
            switch item.type {
            case "commit":
                out.append(.commit(item.words ?? []))
            case "replace":
                out.append(.replace(item.words ?? []))
            case "partial":
                out.append(.partial(open: item.open ?? [], tail: item.tail ?? []))
            case "eou":
                out.append(.endOfUtterance(at: item.at ?? 0, probability: item.p ?? 0))
            default:
                break
            }
        }
        return out
    }

    private struct RawEvent: Decodable {
        let type: String
        let words: [TinyASRWord]?
        let open: [TinyASRWord]?
        let tail: [TinyASRWord]?
        let at: Double?
        let p: Double?
    }
}

private func withOptionalCString<R>(_ string: String?, _ body: (UnsafePointer<CChar>?) -> R) -> R {
    guard let string, !string.isEmpty else { return body(nil) }
    return string.withCString(body)
}
