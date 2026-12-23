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
    @ObservationIgnored private var resumeData: [ModelID: Data] = [:]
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
                let info = ModelCatalog.info(id)
                let file = try await Downloader.fetch(info.archive, resume: resumeData[id]) { done in
                    Task { @MainActor in
                        if case .downloading = self.status[id] {
                            self.status[id] = .downloading(min(1, Double(done) / Double(info.bytes)))
                        }
                    }
                }
                resumeData[id] = nil
                defer { try? FileManager.default.removeItem(at: file) }
                status[id] = .installing
                let target = folder(id)
                try await Task.detached { try Self.install(file, info: info, to: target) }.value
                installed.insert(id)
                status[id] = .idle
                onInstalled?(id)
            } catch {
                let ns = error as NSError
                if let data = ns.userInfo[NSURLSessionDownloadTaskResumeData] as? Data { resumeData[id] = data }
                status[id] = Task.isCancelled || ns.code == NSURLErrorCancelled
                    ? .idle : .failed(error.localizedDescription)
            }
        }
    }

    func cancel(_ id: ModelID) { tasks[id]?.cancel() }

    nonisolated private static func install(_ archive: URL, info: ModelInfo, to target: URL) throws {
        let handle = try FileHandle(forReadingFrom: archive)
        defer { try? handle.close() }
        var hash = SHA256()
        while let chunk = try handle.read(upToCount: 4 << 20), !chunk.isEmpty { hash.update(data: chunk) }
        guard hash.finalize().map({ String(format: "%02x", $0) }).joined() == info.sha256 else {
            throw AppError(errorDescription: "下载的文件校验不通过，请重新下载")
        }
        let fm = FileManager.default
        let temp = target.deletingLastPathComponent().appendingPathComponent(".unpack-" + UUID().uuidString)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }
        let tar = Process()
        tar.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        tar.arguments = ["-xjf", archive.path, "-C", temp.path, "--strip-components", "1"]
        try tar.run()
        tar.waitUntilExit()
        guard tar.terminationStatus == 0 else { throw AppError(errorDescription: "模型解压失败，请检查磁盘空间") }
        try? fm.removeItem(at: target)
        try fm.moveItem(at: temp, to: target)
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
            let kept = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".tar.bz2")
            try FileManager.default.moveItem(at: location, to: kept)
            return kept
        }
    }

    func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        continuation?.resume(with: error.map { .failure($0) } ?? result ?? .failure(URLError(.unknown)))
        continuation = nil
    }
}
