import Foundation
import XCTest
import zlib
@testable import TinyASRSwift

final class TinyASRSwiftTests: XCTestCase {
    func testLibraryLinksAndReportsVersion() {
        XCTAssertGreaterThanOrEqual(TinyASRModel.libraryVersion, 10)
    }

    func testCatalogHasDefaultEnglishPack() {
        let en = TinyASRCatalog.defaultEnglishPack
        XCTAssertEqual(en.id, "en-es-it-pt")
        XCTAssertEqual(en.defaultLanguageCode, "en")
        XCTAssertEqual(en.uncompressedFilename, "en-es-it-pt.tzf")
        XCTAssertTrue(en.downloadURL.absoluteString.hasPrefix("https://raw.githubusercontent.com/dkaraush/tinyasr/main/models/"))
    }

    func testStreamingEventParsingAndAccumulator() {
        let json1 = """
        [
          {"type":"partial","open":[{"text":"Hello","start":0.1,"end":0.3}],"tail":[{"text":"world..."}]},
          {"type":"eou","at":1.2,"p":0.35}
        ]
        """
        var acc = TinyASRTranscriptAccumulator()
        acc.apply(TinyASRSession.parseEvents(json: json1))
        XCTAssertEqual(acc.committedText, "")
        XCTAssertEqual(acc.partialText, "Hello world...")
        XCTAssertEqual(acc.fullText, "Hello world...")

        let json2 = """
        [
          {"type":"commit","words":[{"text":"Hello,"},{"text":"world."}]},
          {"type":"partial","open":[{"text":"How"}],"tail":[{"text":"are"},{"text":"you?"}]}
        ]
        """
        acc.apply(TinyASRSession.parseEvents(json: json2))
        XCTAssertEqual(acc.committedText, "Hello, world.")
        XCTAssertEqual(acc.partialText, "How are you?")
        XCTAssertEqual(acc.fullText, "Hello, world. How are you?")
    }

    func testGzipDecompressionRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tinyasr-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let gzURL = dir.appendingPathComponent("sample.txt.gz")
        let outURL = dir.appendingPathComponent("sample.txt")
        let payload = "TinyASR streaming speech-to-text test payload 🚀\n"

        guard let gz = gzopen(gzURL.path, "wb") else {
            XCTFail("gzopen failed")
            return
        }
        _ = payload.withCString { cStr in
            gzwrite(gz, cStr, UInt32(strlen(cStr)))
        }
        gzclose(gz)

        try TinyASRGzip.decompress(source: gzURL, destination: outURL)
        let decoded = try String(contentsOf: outURL, encoding: .utf8)
        XCTAssertEqual(decoded, payload)
    }
}
