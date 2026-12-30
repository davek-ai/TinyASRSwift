import Foundation

/// On-demand downloader & local cache manager for TinyASR language packs and Silero VAD.
public final class TinyASRModelManager: @unchecked Sendable {
    public struct DownloadProgress: Equatable, Sendable {
        public enum Stage: String, Equatable, Sendable {
            case downloadingVAD = "Downloading voice detector…"
            case downloadingModel = "Downloading speech model…"
            case extracting = "Extracting model…"
        }

        public let packID: String
        public let stage: Stage
        public let bytesWritten: Int64
        public let totalBytes: Int64
        public let fraction: Double

        public init(packID: String, stage: Stage, bytesWritten: Int64, totalBytes: Int64, fraction: Double) {
            self.packID = packID
            self.stage = stage
            self.bytesWritten = bytesWritten
            self.totalBytes = totalBytes
            self.fraction = min(max(fraction, 0), 1)
        }

        public var formattedProgress: String {
            if stage == .extracting {
                return "Extracting model…"
            }
            let written = ByteCountFormatter.string(fromByteCount: bytesWritten, countStyle: .file)
            if totalBytes > 0 {
                let total = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
                let pct = Int((fraction * 100).rounded())
                return "\(written) / \(total) (\(pct)%)"
            }
            return written
        }
    }

    public enum ManagerError: LocalizedError {
        case httpError(Int)
        case cancelled
        case missingFile

        public var errorDescription: String? {
            switch self {
            case .httpError(let code): "Download failed (HTTP \(code))."
            case .cancelled: "Download cancelled."
            case .missingFile: "Model file is missing after download."
            }
        }
    }

    public let directory: URL
    private let lock = NSLock()
    private var activeTasks: [String: URLSessionDownloadTask] = [:]

    public init(directory: URL? = nil) {
        if let directory {
            self.directory = directory
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
            self.directory = appSupport.appendingPathComponent("TinyASR/models", isDirectory: true)
        }
    }

    public var vadURL: URL {
        directory.appendingPathComponent(TinyASRCatalog.vadUncompressedFilename)
    }

    public var isVADDownloaded: Bool {
        fileExistsAndNonEmpty(vadURL)
    }

    public func modelURL(for pack: TinyASRLanguagePack) -> URL {
        directory.appendingPathComponent(pack.uncompressedFilename)
    }

    public func isDownloaded(_ pack: TinyASRLanguagePack) -> Bool {
        isVADDownloaded && fileExistsAndNonEmpty(modelURL(for: pack))
    }

    public func diskSizeBytes(for pack: TinyASRLanguagePack) -> Int64? {
        let url = modelURL(for: pack)
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber else { return nil }
        return size.int64Value
    }

    public func downloadedPacks() -> [TinyASRLanguagePack] {
        TinyASRCatalog.packs.filter { isDownloaded($0) }
    }

    public func delete(_ pack: TinyASRLanguagePack) throws {
        let url = modelURL(for: pack)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    public func cancelDownload(packID: String) {
        let task = lock.withLock { activeTasks.removeValue(forKey: packID) }
        task?.cancel()
    }

    /// Downloads Silero VAD (if needed) and the requested language pack, reporting smooth live progress.
    public func download(
        _ pack: TinyASRLanguagePack,
        onProgress: @escaping @Sendable (DownloadProgress) -> Void
    ) async throws -> (modelURL: URL, vadURL: URL) {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        if !isVADDownloaded {
            let vadDest = vadURL
            let gzTmp = directory.appendingPathComponent("\(TinyASRCatalog.vadFilename).download.\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: gzTmp) }

            try await downloadFile(
                from: TinyASRCatalog.vadDownloadURL,
                to: gzTmp,
                packID: pack.id,
                expectedBytes: Int64(TinyASRCatalog.vadApproximateMB * 1024 * 1024)
            ) { written, total in
                let rawFrac = total > 0 ? Double(written) / Double(total) : 0
                onProgress(DownloadProgress(
                    packID: pack.id,
                    stage: .downloadingVAD,
                    bytesWritten: written,
                    totalBytes: total,
                    fraction: rawFrac * 0.08
                ))
            }

            onProgress(DownloadProgress(
                packID: pack.id,
                stage: .extracting,
                bytesWritten: 0,
                totalBytes: 0,
                fraction: 0.09
            ))
            try TinyASRGzip.decompress(source: gzTmp, destination: vadDest)
        }

        let dest = modelURL(for: pack)
        if !fileExistsAndNonEmpty(dest) {
            let gzTmp = directory.appendingPathComponent("\(pack.filename).download.\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: gzTmp) }

            let baseOffset = 0.10
            let downloadSpan = 0.84
            try await downloadFile(
                from: pack.downloadURL,
                to: gzTmp,
                packID: pack.id,
                expectedBytes: Int64(pack.approximateDownloadMB * 1024 * 1024)
            ) { written, total in
                let rawFrac = total > 0 ? min(1.0, Double(written) / Double(total)) : 0
                onProgress(DownloadProgress(
                    packID: pack.id,
                    stage: .downloadingModel,
                    bytesWritten: written,
                    totalBytes: total,
                    fraction: baseOffset + rawFrac * downloadSpan
                ))
            }

            onProgress(DownloadProgress(
                packID: pack.id,
                stage: .extracting,
                bytesWritten: 0,
                totalBytes: 0,
                fraction: 0.96
            ))
            try TinyASRGzip.decompress(source: gzTmp, destination: dest)
        }

        guard isDownloaded(pack) else {
            throw ManagerError.missingFile
        }
        onProgress(DownloadProgress(
            packID: pack.id,
            stage: .extracting,
            bytesWritten: 1,
            totalBytes: 1,
            fraction: 1.0
        ))
        return (dest, vadURL)
    }

    private func fileExistsAndNonEmpty(_ url: URL) -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber else { return false }
        return size.int64Value > 1024
    }

    private func downloadFile(
        from remoteURL: URL,
        to localURL: URL,
        packID: String,
        expectedBytes: Int64,
        onProgress: @escaping @Sendable (Int64, Int64) -> Void
    ) async throws {
        let delegate = DownloadDelegate(
            destinationURL: localURL,
            expectedFallbackBytes: expectedBytes,
            onProgress: onProgress
        )
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                delegate.continuation = continuation
                let task = session.downloadTask(with: remoteURL)
                self.storeActiveTask(task, for: packID)
                task.resume()
            }
        } onCancel: {
            self.cancelDownload(packID: packID)
        }

        clearActiveTask(for: packID)
    }

    private func storeActiveTask(_ task: URLSessionDownloadTask, for packID: String) {
        lock.withLock { activeTasks[packID] = task }
    }

    private func clearActiveTask(for packID: String) {
        _ = lock.withLock { activeTasks.removeValue(forKey: packID) }
    }
}

private final class DownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    let destinationURL: URL
    let expectedFallbackBytes: Int64
    let onProgress: @Sendable (Int64, Int64) -> Void
    var continuation: CheckedContinuation<Void, Error>?
    private var resumed = false
    private let lock = NSLock()

    init(
        destinationURL: URL,
        expectedFallbackBytes: Int64,
        onProgress: @escaping @Sendable (Int64, Int64) -> Void
    ) {
        self.destinationURL = destinationURL
        self.expectedFallbackBytes = expectedFallbackBytes
        self.onProgress = onProgress
    }

    private func finish(_ result: Result<Void, Error>) {
        lock.lock()
        guard !resumed else { lock.unlock(); return }
        resumed = true
        let cont = continuation
        continuation = nil
        lock.unlock()
        cont?.resume(with: result)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : expectedFallbackBytes
        onProgress(totalBytesWritten, total)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            finish(.failure(TinyASRModelManager.ManagerError.httpError(http.statusCode)))
            return
        }
        do {
            let fm = FileManager.default
            if fm.fileExists(atPath: destinationURL.path) {
                try fm.removeItem(at: destinationURL)
            }
            try fm.moveItem(at: location, to: destinationURL)
            finish(.success(()))
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        if (error as NSError).code == NSURLErrorCancelled {
            finish(.failure(TinyASRModelManager.ManagerError.cancelled))
        } else {
            finish(.failure(error))
        }
    }
}
