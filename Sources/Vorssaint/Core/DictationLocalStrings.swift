// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Strings for Dictation's local Whisper engine and its clipboard history
/// switch. Written in English and German; every other language shows the
/// English text until it is translated.
struct DictationLocalStrings {
    let engineWhisperLocal: String
    let engineCaption: String
    let historyToggle: String
    let historyCaption: String
    let sectionTitle: String
    let cliInstalled: String
    let cliMissing: String
    let cliInstallHint: String
    let checkAgain: String
    let modelLabel: String
    let modelGerman: String
    let modelMultilingual: String
    let modelCaption: String
    let download: String
    let downloading: String
    let verifying: String
    let cancel: String
    let delete: String
    let installed: String
    let failedNetwork: String
    let failedChecksum: String
    let failedDisk: String
    let languageLabel: String
    let languageAutomatic: String
    let languageGerman: String
    let languageEnglish: String
    let notReady: String
}

extension FeatureStrings {
    static func dictationLocal(_ language: AppLanguage) -> DictationLocalStrings {
        language == .de ? .de : .enUS
    }
}

extension DictationLocalStrings {
    static let enUS = DictationLocalStrings(
        engineWhisperLocal: "Whisper large-v3-turbo (local)",
        engineCaption: "Local Whisper runs whisper.cpp on this Mac’s GPU and is the most accurate offline choice for German.",
        historyToggle: "Add dictated text to clipboard history",
        historyCaption: "Each transcript also lands in the clipboard history, so it can be pasted again. Needs the clipboard history to be on; apps it ignores stay ignored.",
        sectionTitle: "Local Whisper",
        cliInstalled: "whisper.cpp is installed.",
        cliMissing: "whisper.cpp is not installed.",
        cliInstallHint: "Install it in Terminal, then check again: brew install whisper-cpp",
        checkAgain: "Check again",
        modelLabel: "Model",
        modelGerman: "German (large-v3-turbo, German fine-tune)",
        modelMultilingual: "Multilingual (large-v3-turbo)",
        modelCaption: "About 550 MB, downloaded once from Hugging Face and checked before use. The German model makes clearly fewer mistakes in German; the multilingual one covers about 100 languages.",
        download: "Download model",
        downloading: "Downloading",
        verifying: "Checking the download…",
        cancel: "Cancel",
        delete: "Delete model",
        installed: "Model is downloaded.",
        failedNetwork: "The download failed. Check the connection and try again.",
        failedChecksum: "The downloaded file did not match and was deleted. Try again.",
        failedDisk: "The model could not be saved.",
        languageLabel: "Language",
        languageAutomatic: "Automatic",
        languageGerman: "German",
        languageEnglish: "English",
        notReady: "Install whisper.cpp and download a model to use local Whisper."
    )

    static let de = DictationLocalStrings(
        engineWhisperLocal: "Whisper large-v3-turbo (lokal)",
        engineCaption: "Lokales Whisper läuft mit whisper.cpp auf der GPU dieses Macs und ist offline die genaueste Wahl für Deutsch.",
        historyToggle: "Diktierten Text in den Zwischenablage-Verlauf übernehmen",
        historyCaption: "Jede Transkription landet zusätzlich im Verlauf und lässt sich erneut einsetzen. Dafür muss der Zwischenablage-Verlauf aktiv sein; ignorierte Apps bleiben ignoriert.",
        sectionTitle: "Lokales Whisper",
        cliInstalled: "whisper.cpp ist installiert.",
        cliMissing: "whisper.cpp ist nicht installiert.",
        cliInstallHint: "Installiere es im Terminal und prüfe dann erneut: brew install whisper-cpp",
        checkAgain: "Erneut prüfen",
        modelLabel: "Modell",
        modelGerman: "Deutsch (large-v3-turbo, auf Deutsch trainiert)",
        modelMultilingual: "Mehrsprachig (large-v3-turbo)",
        modelCaption: "Etwa 550 MB, einmalig von Hugging Face geladen und vor der Nutzung geprüft. Das deutsche Modell macht auf Deutsch deutlich weniger Fehler, das mehrsprachige deckt rund 100 Sprachen ab.",
        download: "Modell laden",
        downloading: "Wird geladen",
        verifying: "Download wird geprüft…",
        cancel: "Abbrechen",
        delete: "Modell löschen",
        installed: "Modell ist geladen.",
        failedNetwork: "Der Download ist fehlgeschlagen. Prüfe die Verbindung und versuche es erneut.",
        failedChecksum: "Die geladene Datei stimmte nicht und wurde gelöscht. Versuche es erneut.",
        failedDisk: "Das Modell konnte nicht gespeichert werden.",
        languageLabel: "Sprache",
        languageAutomatic: "Automatisch",
        languageGerman: "Deutsch",
        languageEnglish: "Englisch",
        notReady: "Installiere whisper.cpp und lade ein Modell, um lokales Whisper zu nutzen."
    )
}
