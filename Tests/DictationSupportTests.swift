// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// The pure parts of Dictation's local Whisper engine and its clipboard
/// history hand-off.
enum DictationSupportTests {
    static func run(_ suite: TestSuite) {
        typealias Support = DictationSupport

        suite.expect(Support.Engine.sanitized("whisperLocal") == .whisperLocal,
                     "the local Whisper engine survives a round trip through defaults")
        suite.expect(Support.Engine.sanitized("nonsense") == Support.Engine.defaultEngine,
                     "an unknown engine falls back to the default")
        suite.expect(Support.Engine.allCases.filter { !$0.isLocal } == [.openAI],
                     "only OpenAI sends the recording off the Mac")

        suite.expect(Support.LocalWhisperModel.defaultModel == .germanTurbo,
                     "the German large-v3-turbo fine-tune is the default local model")
        suite.expect(Support.LocalWhisperModel.sanitized(nil) == .germanTurbo
                        && Support.LocalWhisperModel.sanitized("multilingualTurbo") == .multilingualTurbo,
                     "local model choices sanitize")
        for model in Support.LocalWhisperModel.allCases {
            suite.expect(model.downloadURL.scheme == "https" && model.downloadURL.host == "huggingface.co",
                         "\(model.rawValue) downloads over HTTPS from Hugging Face only")
            suite.expect(model.sha256.count == 64 && model.sha256.allSatisfy(\.isHexDigit),
                         "\(model.rawValue) pins a SHA-256")
        }
        suite.expect(Set(Support.LocalWhisperModel.allCases.map(\.fileName)).count
                        == Support.LocalWhisperModel.allCases.count,
                     "each local model keeps a file of its own")

        suite.expect(Support.whisperLanguageCode(.automatic, model: .germanTurbo) == "de",
                     "Automatic tells the German model to expect German")
        suite.expect(Support.whisperLanguageCode(.automatic, model: .multilingualTurbo) == "auto",
                     "Automatic lets the multilingual model detect the language")
        suite.expect(Support.whisperLanguageCode(.english, model: .germanTurbo) == "en",
                     "an explicit language wins over the model's own")

        let arguments = Support.whisperArguments(modelPath: "/m.bin", wavPath: "/a.wav",
                                                 outputBase: "/tmp/out", languageCode: "de", threads: 64)
        suite.expect(arguments == ["-m", "/m.bin", "-f", "/a.wav", "-l", "de", "-t", "8",
                                   "-nt", "-np", "-otxt", "-of", "/tmp/out"],
                     "whisper-cli writes plain text to a file, with a bounded thread count")
        suite.expect(Support.whisperCLICandidates.allSatisfy { $0.hasPrefix("/") && $0.hasSuffix("/whisper-cli") },
                     "whisper-cli is looked up only at absolute install paths")

        suite.expect(Support.cleanedWhisperOutput(" Hallo Welt.\n  Wie geht's?\n") == "Hallo Welt. Wie geht's?",
                     "transcript lines join into one phrase")
        suite.expect(Support.cleanedWhisperOutput("[BLANK_AUDIO]\n") == "",
                     "silence markers are not text")
        suite.expect(Support.cleanedWhisperOutput("Ja [Musik] genau (so).") == "Ja genau (so).",
                     "bracketed noise markers go, spoken parentheses stay")

        suite.expect(Support.recordsInHistory(enabled: true, historyRunning: true, frontAppIgnored: false,
                                              transcript: "Termin morgen"),
                     "a transcript joins a running history")
        suite.expect(!Support.recordsInHistory(enabled: false, historyRunning: true, frontAppIgnored: false,
                                               transcript: "Termin morgen"),
                     "the switch keeps transcripts out of the history")
        suite.expect(!Support.recordsInHistory(enabled: true, historyRunning: false, frontAppIgnored: false,
                                               transcript: "Termin morgen"),
                     "a stopped history records nothing")
        suite.expect(!Support.recordsInHistory(enabled: true, historyRunning: true, frontAppIgnored: true,
                                               transcript: "Termin morgen"),
                     "an app the history ignores stays ignored for dictation")
        suite.expect(!Support.recordsInHistory(enabled: true, historyRunning: true, frontAppIgnored: false,
                                               transcript: "  \n"),
                     "whitespace is never recorded")
    }
}
