// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Runs a local Whisper transcription through whisper.cpp's `whisper-cli`
/// (`brew install whisper-cpp`). Nothing leaves this Mac: the model is a file
/// in the app's own Application Support folder, downloaded once by
/// `DictationModelDownloader`, and the CLI reads the WAV the service just
/// recorded. whisper.cpp runs the model on the GPU through Metal, so a phrase
/// of a few seconds comes back in about a second on Apple Silicon, model
/// loading included.
enum DictationWhisperRunner {
    static var modelsDirectory: URL? {
        DictationStore.directoryURL?.appendingPathComponent("Models", isDirectory: true)
    }

    static func modelURL(_ model: DictationSupport.LocalWhisperModel) -> URL? {
        modelsDirectory?.appendingPathComponent(model.fileName)
    }

    /// The first `whisper-cli` Homebrew or MacPorts installed, or nil.
    static func cliPath(fileManager: FileManager = .default) -> String? {
        DictationSupport.whisperCLICandidates.first { fileManager.isExecutableFile(atPath: $0) }
    }

    /// A model counts as installed once its verified file has the expected
    /// size. The hash is checked when the download lands, not on every press.
    static func isModelInstalled(_ model: DictationSupport.LocalWhisperModel,
                                 fileManager: FileManager = .default) -> Bool {
        guard let url = modelURL(model),
              let attributes = try? fileManager.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber
        else { return false }
        return size.int64Value == model.byteCount
    }

    static func isReady(_ model: DictationSupport.LocalWhisperModel) -> Bool {
        cliPath() != nil && isModelInstalled(model)
    }

    static func transcribe(wavURL: URL,
                           model: DictationSupport.LocalWhisperModel,
                           language: DictationSupport.LocalLanguage)
        async -> Result<String, DictationSupport.TranscriptionError> {
        guard let cli = cliPath(), isModelInstalled(model), let modelURL = modelURL(model) else {
            return .failure(.unavailable)
        }
        return await Task.detached(priority: .userInitiated) {
            let outputBase = FileManager.default.temporaryDirectory
                .appendingPathComponent("vorssaint-dictation-\(UUID().uuidString)")
            let textURL = outputBase.appendingPathExtension("txt")
            defer { try? FileManager.default.removeItem(at: textURL) }
            let threads = max(4, min(8, ProcessInfo.processInfo.activeProcessorCount / 2))
            let arguments = DictationSupport.whisperArguments(
                modelPath: modelURL.path,
                wavPath: wavURL.path,
                outputBase: outputBase.path,
                languageCode: DictationSupport.whisperLanguageCode(language, model: model),
                threads: threads)
            let result = Shell.run(cli, arguments, timeout: DictationSupport.whisperProcessTimeout)
            guard result.status == 0 else {
                return .failure(.server(String(result.output.suffix(300))))
            }
            guard let raw = try? String(contentsOf: textURL, encoding: .utf8) else {
                return .failure(.parse)
            }
            let text = DictationSupport.cleanedWhisperOutput(raw)
            return text.isEmpty ? .failure(.empty) : .success(text)
        }.value
    }
}
