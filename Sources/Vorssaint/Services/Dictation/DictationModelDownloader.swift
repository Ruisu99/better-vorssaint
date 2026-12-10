// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import CryptoKit
import Foundation

/// Downloads a local Whisper model into the app's own folder, only when the
/// person presses Download in Dictation's settings. The file lands as a
/// partial download, is checked against the pinned SHA-256 and only then
/// takes its final name, so a cut connection or a tampered file is never run.
final class DictationModelDownloader: NSObject, ObservableObject, URLSessionDownloadDelegate {
    static let shared = DictationModelDownloader()

    enum State: Equatable {
        case idle
        case downloading(DictationSupport.LocalWhisperModel, fraction: Double)
        case verifying(DictationSupport.LocalWhisperModel)
        case failed(DictationSupport.LocalWhisperModel, Failure)
    }

    enum Failure: Equatable {
        case network
        case checksum
        case disk
    }

    /// Bumped whenever a model is installed or removed, so Settings re-reads
    /// what is on disk.
    @Published private(set) var installedRevision = 0
    @Published private(set) var state: State = .idle

    private lazy var session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
    private var task: URLSessionDownloadTask?
    private var model: DictationSupport.LocalWhisperModel?
    private var cancelled = false

    var isBusy: Bool {
        switch state {
        case .downloading, .verifying: return true
        case .idle, .failed: return false
        }
    }

    func download(_ model: DictationSupport.LocalWhisperModel) {
        guard !isBusy, let directory = DictationWhisperRunner.modelsDirectory,
              PrivateFileStore.createDirectory(at: directory) else {
            if !isBusy { state = .failed(model, .disk) }
            return
        }
        self.model = model
        cancelled = false
        state = .downloading(model, fraction: 0)
        let task = session.downloadTask(with: URLRequest(url: model.downloadURL, timeoutInterval: 60))
        self.task = task
        task.resume()
    }

    func cancel() {
        cancelled = true
        task?.cancel()
        task = nil
        model = nil
        state = .idle
    }

    func delete(_ model: DictationSupport.LocalWhisperModel) {
        guard let url = DictationWhisperRunner.modelURL(model) else { return }
        try? FileManager.default.removeItem(at: url)
        if case .failed(model, _) = state { state = .idle }
        installedRevision += 1
    }

    // MARK: - URLSessionDownloadDelegate

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        DispatchQueue.main.async { [weak self] in
            guard let self, downloadTask === self.task, let model = self.model else { return }
            let expected = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : model.byteCount
            self.state = .downloading(model, fraction: min(1, Double(totalBytesWritten) / Double(expected)))
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        // The temporary file is gone once this returns, so it moves now, on
        // the delegate queue, before anything else looks at it.
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        let model = DispatchQueue.main.sync { downloadTask === self.task ? self.model : nil }
        guard let model, let final = DictationWhisperRunner.modelURL(model) else { return }
        guard status == 200 else {
            finish(model, failure: .network)
            return
        }
        let partial = final.appendingPathExtension("partial")
        let manager = FileManager.default
        try? manager.removeItem(at: partial)
        do {
            try manager.moveItem(at: location, to: partial)
        } catch {
            finish(model, failure: .disk)
            return
        }
        DispatchQueue.main.async { [weak self] in self?.state = .verifying(model) }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard Self.sha256Hex(of: partial) == model.sha256 else {
                try? manager.removeItem(at: partial)
                self?.finish(model, failure: .checksum)
                return
            }
            try? manager.removeItem(at: final)
            do {
                try manager.moveItem(at: partial, to: final)
                try? manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: final.path)
                self?.finish(model, failure: nil)
            } catch {
                try? manager.removeItem(at: partial)
                self?.finish(model, failure: .disk)
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard error != nil else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, task === self.task, !self.cancelled, let model = self.model else { return }
            self.task = nil
            self.model = nil
            self.state = .failed(model, .network)
        }
    }

    // MARK: - Helpers

    private func finish(_ model: DictationSupport.LocalWhisperModel, failure: Failure?) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.task = nil
            self.model = nil
            if let failure {
                self.state = .failed(model, failure)
            } else {
                self.state = .idle
                self.installedRevision += 1
            }
        }
    }

    /// Streams the file through SHA-256 in 8 MB pieces: the model is far too
    /// large to read into memory at once.
    static func sha256Hex(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk: Data
            do {
                chunk = try handle.read(upToCount: 8 * 1024 * 1024) ?? Data()
            } catch {
                return nil
            }
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
