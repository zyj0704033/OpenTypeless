import CryptoKit
import Foundation
import Observation
import OpenTypelessCore

/// Downloads, verifies and unpacks speech models.
@MainActor @Observable
final class ModelStore {
    enum Status: Equatable { case idle, downloading(Double), installing, failed(String) }

    private(set) var status: [ModelID: Status] = [:]
    private(set) var installed: Set<ModelID> = []
    @ObservationIgnored var onInstalled: ((ModelID) -> Void)?
    @ObservationIgnored private var tasks: [ModelID: Task<Void, Never>] = [:]
    @ObservationIgnored private var resumeData: [String: Data] = [:]
    @ObservationIgnored private let root: URL

    init(folder: URL) {
        root = folder
        installed = Set(ModelID.allCases.filter(checkFiles))
    }

    func folder(_ id: ModelID) -> URL { root.appendingPathComponent(id.rawValue) }
    func isInstalled(_ id: ModelID) -> Bool { installed.contains(id) }

    private func checkFiles(_ id: ModelID) -> Bool {
        ModelCatalog.info(id).requiredFiles.allSatisfy {
            FileManager.default.fileExists(atPath: folder(id).appendingPathComponent($0).path)
        }
    }

    func download(_ id: ModelID) {
        guard tasks[id] == nil else { return }
        status[id] = .downloading(0)
        tasks[id] = Task {
            defer { tasks[id] = nil }
            do {
                let info = ModelCatalog.info(id), target = folder(id)
                // Files are collected here and moved into place together. Finished ones survive a retry.
                let staging = root.appendingPathComponent(".download-" + id.rawValue)
                try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
                var before: Int64 = 0
                for (i, file) in info.files.enumerated() {
                    let kept = staging.appendingPathComponent("\(i).done")
                    if !FileManager.default.fileExists(atPath: kept.path) {
                        let start = before
                        let got = try await fetch(file, key: "\(id.rawValue)-\(i)") { done in
                            Task { @MainActor in
                                if case .downloading = self.status[id] {
                                    self.status[id] = .downloading(min(1, Double(start + done) / Double(info.bytes)))
                                }
                            }
                        }
                        defer { try? FileManager.default.removeItem(at: got) }
                        status[id] = .installing
                        try await Task.detached { try Self.unpack(got, file, into: staging, marker: kept) }.value
                        status[id] = .downloading(Double(before + file.bytes) / Double(info.bytes))
                    }
                    before += file.bytes
                }
                for i in info.files.indices {
                    try FileManager.default.removeItem(at: staging.appendingPathComponent("\(i).done"))
                }
                try? FileManager.default.removeItem(at: target)
                try FileManager.default.moveItem(at: staging, to: target)
                installed.insert(id)
                status[id] = .idle
                onInstalled?(id)
            } catch {
                let ns = error as NSError
                status[id] = Task.isCancelled || error is CancellationError || ns.code == NSURLErrorCancelled
                    ? .idle : .failed(error.localizedDescription)
            }
        }
    }

    func cancel(_ id: ModelID) { tasks[id]?.cancel() }

    func remove(_ id: ModelID) {
        guard tasks[id] == nil else { return }
        do {
            try FileManager.default.removeItem(at: folder(id))
            installed.remove(id)
        } catch { status[id] = .failed("删除失败：\(error.localizedDescription)") }
    }

    /// Tries each source in turn, continuing an interrupted download where possible.
    private func fetch(_ file: ModelFile, key: String, progress: @escaping @Sendable (Int64) -> Void) async throws -> URL {
        var failure: Error = URLError(.unknown)
        for source in file.sources {
            let id = key + (source.host ?? "")
            do {
                let url = try await Downloader.fetch(source, resume: resumeData[id], progress: progress)
                resumeData[id] = nil
                return url
            } catch {
                resumeData[id] = (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data
                try Task.checkCancellation()
                failure = error
            }
        }
        throw failure
    }

    /// Verifies the checksum, then unpacks or moves the file into `folder`.
    nonisolated private static func unpack(_ url: URL, _ file: ModelFile, into folder: URL, marker: URL) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while let chunk = try autoreleasepool(invoking: { try handle.read(upToCount: 4 << 20) }), !chunk.isEmpty {
            hash.update(data: chunk)
        }
        guard hash.finalize().map({ String(format: "%02x", $0) }).joined() == file.sha256 else {
            throw AppError(errorDescription: "下载的文件校验不通过，请重新下载")
        }
        let fm = FileManager.default
        if let name = file.name {
            let place = folder.appendingPathComponent(name)
            try? fm.removeItem(at: place)
            try fm.moveItem(at: url, to: place)
        } else {
            let tar = Process()
            tar.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
            tar.arguments = ["-xjf", url.path, "-C", folder.path, "--strip-components", "1"]
            try tar.run()
            tar.waitUntilExit()
            guard tar.terminationStatus == 0 else { throw AppError(errorDescription: "模型解压失败，请检查磁盘空间") }
        }
        try Data().write(to: marker)
    }
}

/// A download that reports progress and keeps resume data on failure.
private final class Downloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let progress: @Sendable (Int64) -> Void
    private var continuation: CheckedContinuation<URL, Error>?
    private var result: Result<URL, Error>?

    private init(progress: @escaping @Sendable (Int64) -> Void) { self.progress = progress }

    static func fetch(_ url: URL, resume: Data?, progress: @escaping @Sendable (Int64) -> Void) async throws -> URL {
        let delegate = Downloader(progress: progress)
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = resume.map(session.downloadTask(withResumeData:)) ?? session.downloadTask(with: url)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation {
                delegate.continuation = $0
                task.resume()
            }
        } onCancel: { task.cancel() }
    }

    func urlSession(_ s: URLSession, downloadTask: URLSessionDownloadTask, didWriteData: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) { progress(totalBytesWritten) }

    func urlSession(_ s: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // The file disappears when this method returns, so move it now.
        result = Result {
            if let code = (downloadTask.response as? HTTPURLResponse)?.statusCode, !(200..<300).contains(code) {
                throw AppError(errorDescription: "下载失败（HTTP \(code)）")
            }
            let kept = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".download")
            try FileManager.default.moveItem(at: location, to: kept)
            return kept
        }
    }

    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        continuation?.resume(with: error.map { .failure($0) } ?? result ?? .failure(URLError(.unknown)))
        continuation = nil
    }
}
