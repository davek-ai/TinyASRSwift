import Foundation
import zlib

/// Metadata for a downloadable TinyASR quantized INT4 language pack (Apache-2.0).
public struct TinyASRLanguagePack: Identifiable, Hashable, Codable, Sendable {
    public struct LanguageOption: Identifiable, Hashable, Codable, Sendable {
        public let code: String
        public let name: String
        public var id: String { code }

        public init(code: String, name: String) {
            self.code = code
            self.name = name
        }
    }

    public let id: String
    public let displayName: String
    public let subtitle: String
    public let filename: String
    public let languages: [LanguageOption]
    public let approximateDownloadMB: Double

    public var uncompressedFilename: String {
        filename.hasSuffix(".gz") ? String(filename.dropLast(3)) : filename
    }

    public var defaultLanguageCode: String {
        languages.first?.code ?? "en"
    }

    public var downloadURL: URL {
        URL(string: "https://raw.githubusercontent.com/dkaraush/tinyasr/main/models/\(filename)")!
    }

    public init(
        id: String,
        displayName: String,
        subtitle: String,
        filename: String,
        languages: [LanguageOption],
        approximateDownloadMB: Double
    ) {
        self.id = id
        self.displayName = displayName
        self.subtitle = subtitle
        self.filename = filename
        self.languages = languages
        self.approximateDownloadMB = approximateDownloadMB
    }
}

/// Curated catalog of official Apache-2.0 TinyASR model packs + shared Silero VAD.
public enum TinyASRCatalog {
    public static let vadFilename = "silero_vad.onnx.gz"
    public static let vadUncompressedFilename = "silero_vad.onnx"
    public static let vadDownloadURL = URL(string: "https://raw.githubusercontent.com/dkaraush/tinyasr/main/models/silero_vad.onnx.gz")!
    public static let vadApproximateMB: Double = 1.9

    /// Default pack recommended on first launch (English + Spanish, Italian, Portuguese in ~31 MB).
    public static let defaultEnglishPack = TinyASRLanguagePack(
        id: "en-es-it-pt",
        displayName: "English",
        subtitle: "Also includes Spanish, Italian & Portuguese",
        filename: "en-es-it-pt.tzf.gz",
        languages: [
            .init(code: "en", name: "English"),
            .init(code: "es", name: "Spanish"),
            .init(code: "it", name: "Italian"),
            .init(code: "pt", name: "Portuguese"),
        ],
        approximateDownloadMB: 30.7
    )

    public static let packs: [TinyASRLanguagePack] = [
        defaultEnglishPack,
        TinyASRLanguagePack(
            id: "fr-de",
            displayName: "French & German",
            subtitle: "French, German",
            filename: "fr-de.tzf.gz",
            languages: [
                .init(code: "fr", name: "French"),
                .init(code: "de", name: "German"),
            ],
            approximateDownloadMB: 30.8
        ),
        TinyASRLanguagePack(
            id: "ja",
            displayName: "Japanese",
            subtitle: "Kanji + Kana",
            filename: "ja.tzf.gz",
            languages: [.init(code: "ja", name: "Japanese")],
            approximateDownloadMB: 37.0
        ),
        TinyASRLanguagePack(
            id: "ko",
            displayName: "Korean",
            subtitle: "Korean",
            filename: "ko.tzf.gz",
            languages: [.init(code: "ko", name: "Korean")],
            approximateDownloadMB: 36.0
        ),
        TinyASRLanguagePack(
            id: "zh",
            displayName: "Chinese (Mandarin)",
            subtitle: "Simplified & Traditional",
            filename: "zh.tzf.gz",
            languages: [.init(code: "zh", name: "Chinese")],
            approximateDownloadMB: 35.5
        ),
        TinyASRLanguagePack(
            id: "hi-mr-ur",
            displayName: "Hindi, Urdu & Marathi",
            subtitle: "Hindi, Urdu, Marathi",
            filename: "hi-mr-ur.tzf.gz",
            languages: [
                .init(code: "hi", name: "Hindi"),
                .init(code: "ur", name: "Urdu"),
                .init(code: "mr", name: "Marathi"),
            ],
            approximateDownloadMB: 30.4
        ),
        TinyASRLanguagePack(
            id: "ar",
            displayName: "Arabic",
            subtitle: "Modern Standard & dialects",
            filename: "ar.tzf.gz",
            languages: [.init(code: "ar", name: "Arabic")],
            approximateDownloadMB: 29.8
        ),
        TinyASRLanguagePack(
            id: "en-ru-uk",
            displayName: "Russian & Ukrainian",
            subtitle: "English, Russian, Ukrainian",
            filename: "en-ru-uk.tzf.gz",
            languages: [
                .init(code: "ru", name: "Russian"),
                .init(code: "uk", name: "Ukrainian"),
                .init(code: "en", name: "English"),
            ],
            approximateDownloadMB: 31.9
        ),
        TinyASRLanguagePack(
            id: "nl-sv-no-da-is-af",
            displayName: "Dutch & Nordic",
            subtitle: "Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans",
            filename: "nl-sv-no-da-is-af.tzf.gz",
            languages: [
                .init(code: "nl", name: "Dutch"),
                .init(code: "sv", name: "Swedish"),
                .init(code: "no", name: "Norwegian"),
                .init(code: "da", name: "Danish"),
                .init(code: "is", name: "Icelandic"),
                .init(code: "af", name: "Afrikaans"),
            ],
            approximateDownloadMB: 36.5
        ),
        TinyASRLanguagePack(
            id: "pl-cs-sk",
            displayName: "Polish, Czech & Slovak",
            subtitle: "Polish, Czech, Slovak",
            filename: "pl-cs-sk.tzf.gz",
            languages: [
                .init(code: "pl", name: "Polish"),
                .init(code: "cs", name: "Czech"),
                .init(code: "sk", name: "Slovak"),
            ],
            approximateDownloadMB: 30.3
        ),
        TinyASRLanguagePack(
            id: "tr-az",
            displayName: "Turkish & Azerbaijani",
            subtitle: "Turkish, Azerbaijani",
            filename: "tr-az.tzf.gz",
            languages: [
                .init(code: "tr", name: "Turkish"),
                .init(code: "az", name: "Azerbaijani"),
            ],
            approximateDownloadMB: 29.9
        ),
        TinyASRLanguagePack(
            id: "vi",
            displayName: "Vietnamese",
            subtitle: "Vietnamese",
            filename: "vi.tzf.gz",
            languages: [.init(code: "vi", name: "Vietnamese")],
            approximateDownloadMB: 35.1
        ),
        TinyASRLanguagePack(
            id: "id-ms",
            displayName: "Indonesian & Malay",
            subtitle: "Indonesian, Malay",
            filename: "id-ms.tzf.gz",
            languages: [
                .init(code: "id", name: "Indonesian"),
                .init(code: "ms", name: "Malay"),
            ],
            approximateDownloadMB: 29.9
        ),
    ]

    public static func pack(id: String) -> TinyASRLanguagePack? {
        packs.first { $0.id == id }
    }
}

/// Streaming `.gz` file decompressor backed by system `zlib` (constant 64 KB RAM buffer).
public enum TinyASRGzip {
    public enum GzipError: LocalizedError {
        case openFailed(String)
        case createFailed(String)
        case readFailed(String)

        public var errorDescription: String? {
            switch self {
            case .openFailed(let path): "Could not open gzip file at \(path)."
            case .createFailed(let path): "Could not create output file at \(path)."
            case .readFailed(let msg): "Failed while extracting model: \(msg)"
            }
        }
    }

    public static func decompress(source: URL, destination: URL) throws {
        guard let gz = gzopen(source.path, "rb") else {
            throw GzipError.openFailed(source.path)
        }
        defer { gzclose(gz) }

        let fm = FileManager.default
        let tempDest = destination.appendingPathExtension("tmp.\(UUID().uuidString)")
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard fm.createFile(atPath: tempDest.path, contents: nil),
              let outHandle = try? FileHandle(forWritingTo: tempDest) else {
            throw GzipError.createFailed(destination.path)
        }

        let chunkSize = 64 * 1024
        var buffer = [UInt8](repeating: 0, count: chunkSize)
        var success = false
        defer {
            try? outHandle.close()
            if !success {
                try? fm.removeItem(at: tempDest)
            }
        }

        while true {
            let bytesRead = buffer.withUnsafeMutableBytes { rawBuf -> Int32 in
                guard let base = rawBuf.baseAddress else { return -1 }
                return gzread(gz, base, UInt32(chunkSize))
            }
            if bytesRead > 0 {
                try outHandle.write(contentsOf: buffer[0..<Int(bytesRead)])
            } else if bytesRead == 0 {
                break
            } else {
                var errNum: Int32 = 0
                let errMsg = gzerror(gz, &errNum).map { String(cString: $0) } ?? "zlib error \(errNum)"
                throw GzipError.readFailed(errMsg)
            }
        }

        try outHandle.close()
        if fm.fileExists(atPath: destination.path) {
            try fm.removeItem(at: destination)
        }
        try fm.moveItem(at: tempDest, to: destination)
        success = true
    }
}
