// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Runs a Parakeet transcription through a short-lived `python3` process.
/// Nothing is bundled: the roughly 2 GB model lives wherever `parakeet-mlx`
/// itself caches it (its own Hugging Face cache, populated on first use),
/// and this app only shells out to a script generated fresh for the one WAV
/// file that needs transcribing. Everything stays on this Mac.
///
/// Limitation: every call pays for the Python interpreter starting up AND
/// the model loading from disk again, because nothing here keeps a process
/// warm between key presses. That cost (commonly several seconds, more on
/// the very first run while the model downloads) is the trade for staying a
/// short `Process` call instead of a standing helper daemon; someone who
/// dictates back-to-back phrases will feel it far more than with Apple's
/// on-device engine.
enum DictationParakeetRunner {
    /// A GUI app gets no shell PATH, so `python3` alone only ever found the
    /// system one, never the Homebrew Python a `pip install` usually lands
    /// in. The interpreters are named instead, Homebrew first. The bare
    /// `/usr/bin/python3` stub is left out: without the Command Line Tools it
    /// opens an install prompt instead of answering.
    private static let pythonCandidates = [
        "/opt/homebrew/bin/python3",
        "/usr/local/bin/python3",
        "/Library/Developer/CommandLineTools/usr/bin/python3",
        "/Applications/Xcode.app/Contents/Developer/usr/bin/python3",
    ]
    private static let availabilityQueue = DispatchQueue(
        label: "com.vorssaint.utils.dictation-parakeet-probe")
    private static var cachedPython: String??

    /// Cached after the first check: importing a package is cheap but not
    /// free, and Settings may re-read this every time the page appears.
    static func isAvailable() -> Bool {
        pythonPath() != nil
    }

    /// The first interpreter that can import `parakeet_mlx`, or nil.
    static func pythonPath() -> String? {
        availabilityQueue.sync {
            if let cachedPython { return cachedPython }
            let found = pythonCandidates.first { path in
                FileManager.default.isExecutableFile(atPath: path)
                    && Shell.run(path, ["-c", DictationSupport.parakeetAvailabilityProbe]).status == 0
            }
            cachedPython = .some(found)
            return found
        }
    }

    /// Forces the next `isAvailable()` to probe again, for Settings' "check
    /// again" action after the person runs the pip install.
    static func invalidateAvailabilityCache() {
        availabilityQueue.sync { cachedPython = nil }
    }

    static func transcribe(wavURL: URL) async -> Result<String, DictationSupport.TranscriptionError> {
        guard let python = pythonPath() else { return .failure(.unavailable) }
        return await Task.detached(priority: .userInitiated) {
            let scriptURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("vorssaint-dictation-\(UUID().uuidString).py")
            let script = DictationSupport.parakeetScript(modelName: DictationSupport.parakeetModel)
            guard (try? script.write(to: scriptURL, atomically: true, encoding: .utf8)) != nil else {
                return .failure(.parse)
            }
            defer { try? FileManager.default.removeItem(at: scriptURL) }

            let result = Shell.run(python,
                                   [scriptURL.path, wavURL.path],
                                   timeout: DictationSupport.parakeetProcessTimeout)
            guard result.status == 0 else { return .failure(.server(result.output)) }
            let text = DictationSupport.cleanedParakeetOutput(result.output)
            return text.isEmpty ? .failure(.empty) : .success(text)
        }.value
    }
}
