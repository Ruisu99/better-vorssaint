// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Settings for Dictation: the hold key, the engine picker and each engine's
/// own small setup (an OpenAI key, a local Whisper model download, or a
/// Parakeet install check), plus whether transcripts join the clipboard
/// history. No secret
/// ever becomes a registered default; the OpenAI key is a SecureField backed
/// by `DictationStore`, exactly like Quick AI's own key.
struct DictationSettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var permissions = Permissions.shared
    @ObservedObject private var service = DictationService.shared
    @ObservedObject private var downloader = DictationModelDownloader.shared
    @AppStorage(DefaultsKey.dictationEnabled) private var enabled = false
    @AppStorage(DefaultsKey.dictationHoldKey) private var holdKeyRaw = DictationSupport.HoldKey.defaultKey.rawValue
    @AppStorage(DefaultsKey.dictationEngine) private var engineRaw = DictationSupport.Engine.defaultEngine.rawValue
    @AppStorage(DefaultsKey.dictationOpenAIModel) private var openAIModelRaw = DictationSupport.defaultOpenAIModel
    @AppStorage(DefaultsKey.dictationLocalModel)
    private var localModelRaw = DictationSupport.LocalWhisperModel.defaultModel.rawValue
    @AppStorage(DefaultsKey.dictationLocalLanguage)
    private var localLanguageRaw = DictationSupport.LocalLanguage.defaultLanguage.rawValue
    @AppStorage(DefaultsKey.dictationAddToClipboardHistory) private var addToHistory = true

    @State private var apiKey = ""
    @State private var didLoadKey = false
    @State private var parakeetAvailable = false
    @State private var didCheckParakeet = false
    @State private var whisperCLIPath: String?

    private var strings: DictationFeatureStrings { FeatureStrings.dictation(l10n.language) }
    private var local: DictationLocalStrings { FeatureStrings.dictationLocal(l10n.language) }
    private var localModel: DictationSupport.LocalWhisperModel {
        DictationSupport.LocalWhisperModel.sanitized(localModelRaw)
    }
    private var localLanguage: DictationSupport.LocalLanguage {
        DictationSupport.LocalLanguage.sanitized(localLanguageRaw)
    }

    private var holdKey: DictationSupport.HoldKey { DictationSupport.HoldKey.sanitized(holdKeyRaw) }
    private var engine: DictationSupport.Engine { DictationSupport.Engine.sanitized(engineRaw) }
    private var hasQuickAIKey: Bool { QuickAISupport.hasAPIKey(QuickAIStore.loadAPIKey()) }

    var body: some View {
        Form {
            Section {
                Toggle(strings.enableToggle, isOn: $enabled)
                    .onChange(of: enabled) { _, value in
                        DictationService.shared.syncWithPreferences()
                        guard value else { return }
                        if !permissions.accessibility {
                            permissions.requestAccessibility()
                            permissions.openAccessibilitySettings()
                        }
                        if permissions.microphone != .granted {
                            permissions.requestMicrophone()
                        }
                    }
                Text(strings.enableCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Picker(strings.holdKeyLabel, selection: holdKeyBinding) {
                    ForEach(DictationSupport.HoldKey.allCases) { key in
                        Text(holdKeyName(key)).tag(key)
                    }
                }
                Text(strings.holdKeyCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle(local.historyToggle, isOn: $addToHistory)
                Text(local.historyCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if enabled, service.isRecording {
                    Label(strings.recording, systemImage: "waveform")
                        .font(.caption)
                        .foregroundStyle(.green)
                } else if enabled, service.isTranscribing {
                    Label(strings.transcribing, systemImage: "ellipsis.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if enabled, let error = service.lastError, !error.isEmpty {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            } header: {
                Text(strings.pageTitle)
            } footer: {
                Text(strings.privacyCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if enabled, !permissions.accessibility || permissions.microphone != .granted {
                Section(l10n.s.permissionRequired) {
                    if !permissions.accessibility {
                        PermissionRow(kind: .accessibility)
                    }
                    if permissions.microphone != .granted {
                        PermissionRow(kind: .microphone)
                    }
                }
            }

            Section(strings.engineLabel) {
                ForEach(DictationSupport.Engine.allCases) { candidate in
                    engineRow(candidate)
                }
                Text(strings.engineCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(local.engineCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if engine == .whisperLocal {
                localWhisperSection
            }

            if engine == .openAI {
                Section {
                    SecureField(strings.apiKeyLabel, text: $apiKey)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: apiKey) { _, value in
                            DictationStore.saveAPIKey(value)
                        }
                    Text(strings.apiKeyCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if apiKey.isEmpty, hasQuickAIKey {
                        Text(strings.apiKeyUsingQuickAI)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Picker(strings.openAIModelLabel, selection: openAIModelBinding) {
                        ForEach(DictationSupport.allowedOpenAIModels, id: \.self) { model in
                            Text(DictationSupport.openAIModelDisplayName(model)).tag(model)
                        }
                    }
                }
            }

            if engine == .parakeet {
                Section {
                    Text(strings.parakeetModelLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Label(parakeetAvailable ? strings.parakeetInstalled : strings.parakeetNotInstalled,
                          systemImage: parakeetAvailable ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(parakeetAvailable ? .green : .orange)
                    if !parakeetAvailable {
                        Text(strings.parakeetInstallHint)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button(strings.parakeetCheckAgain) {
                        checkParakeet(forceRefresh: true)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            if !didLoadKey {
                apiKey = DictationStore.loadAPIKey()
                didLoadKey = true
            }
            if !didCheckParakeet {
                checkParakeet(forceRefresh: false)
                didCheckParakeet = true
            }
            whisperCLIPath = DictationWhisperRunner.cliPath()
        }
    }

    // MARK: - Local Whisper

    @ViewBuilder
    private var localWhisperSection: some View {
        let modelInstalled = downloader.installedRevision >= 0
            && DictationWhisperRunner.isModelInstalled(localModel)
        Section(local.sectionTitle) {
            Label(whisperCLIPath != nil ? local.cliInstalled : local.cliMissing,
                  systemImage: whisperCLIPath != nil ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(whisperCLIPath != nil ? .green : .orange)
            if whisperCLIPath == nil {
                Text(local.cliInstallHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                Button(local.checkAgain) {
                    whisperCLIPath = DictationWhisperRunner.cliPath()
                }
            }

            Picker(local.modelLabel, selection: localModelBinding) {
                ForEach(DictationSupport.LocalWhisperModel.allCases) { model in
                    Text(localModelName(model)).tag(model)
                }
            }
            .disabled(downloader.isBusy)
            Text(local.modelCaption)
                .font(.caption)
                .foregroundStyle(.secondary)

            downloadRow(modelInstalled: modelInstalled)

            Picker(local.languageLabel, selection: localLanguageBinding) {
                ForEach(DictationSupport.LocalLanguage.allCases) { language in
                    Text(localLanguageName(language)).tag(language)
                }
            }

            if whisperCLIPath == nil || !modelInstalled {
                Text(local.notReady)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
    }

    @ViewBuilder
    private func downloadRow(modelInstalled: Bool) -> some View {
        switch downloader.state {
        case .downloading(let model, let fraction) where model == localModel:
            HStack {
                ProgressView(value: fraction)
                Text("\(local.downloading) \(Int((fraction * 100).rounded())) %")
                    .font(.caption)
                    .monospacedDigit()
                Button(local.cancel) { downloader.cancel() }
            }
        case .verifying(let model) where model == localModel:
            HStack {
                ProgressView().controlSize(.small)
                Text(local.verifying).font(.caption)
            }
        default:
            if modelInstalled {
                HStack {
                    Label(local.installed, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Spacer()
                    Button(local.delete, role: .destructive) { downloader.delete(localModel) }
                }
            } else {
                if case .failed(let model, let failure) = downloader.state, model == localModel {
                    Label(failureText(failure), systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Button(local.download) { downloader.download(localModel) }
                    .disabled(downloader.isBusy)
            }
        }
    }

    private func failureText(_ failure: DictationModelDownloader.Failure) -> String {
        switch failure {
        case .network: return local.failedNetwork
        case .checksum: return local.failedChecksum
        case .disk: return local.failedDisk
        }
    }

    private func localModelName(_ model: DictationSupport.LocalWhisperModel) -> String {
        switch model {
        case .germanTurbo: return local.modelGerman
        case .multilingualTurbo: return local.modelMultilingual
        }
    }

    private func localLanguageName(_ language: DictationSupport.LocalLanguage) -> String {
        switch language {
        case .automatic: return local.languageAutomatic
        case .german: return local.languageGerman
        case .english: return local.languageEnglish
        }
    }

    private var localModelBinding: Binding<DictationSupport.LocalWhisperModel> {
        Binding {
            localModel
        } set: { model in
            localModelRaw = model.rawValue
        }
    }

    private var localLanguageBinding: Binding<DictationSupport.LocalLanguage> {
        Binding {
            localLanguage
        } set: { language in
            localLanguageRaw = language.rawValue
        }
    }

    private func engineRow(_ candidate: DictationSupport.Engine) -> some View {
        let isDisabled = candidate == .parakeet && !parakeetAvailable
        let isSelected = engine == candidate
        return Button {
            guard !isDisabled else { return }
            engineRaw = candidate.rawValue
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(engineName(candidate))
                        .foregroundStyle(isDisabled ? Color.secondary : Color.primary)
                    if isDisabled {
                        Text(strings.parakeetNotInstalled + " " + strings.parakeetInstallHint)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
    }

    private func engineName(_ candidate: DictationSupport.Engine) -> String {
        switch candidate {
        case .apple: return strings.engineApple
        case .whisperLocal: return local.engineWhisperLocal
        case .openAI: return strings.engineOpenAI
        case .parakeet: return strings.engineParakeet
        }
    }

    private func holdKeyName(_ key: DictationSupport.HoldKey) -> String {
        switch key {
        case .rightOption: return strings.holdKeyRightOption
        case .leftOption: return strings.holdKeyLeftOption
        case .rightCommand: return strings.holdKeyRightCommand
        case .rightControl: return strings.holdKeyRightControl
        case .rightShift: return strings.holdKeyRightShift
        }
    }

    private var holdKeyBinding: Binding<DictationSupport.HoldKey> {
        Binding {
            holdKey
        } set: { key in
            holdKeyRaw = key.rawValue
            DictationService.shared.syncWithPreferences()
        }
    }

    private var openAIModelBinding: Binding<String> {
        Binding {
            DictationSupport.sanitizedOpenAIModel(openAIModelRaw)
        } set: { model in
            openAIModelRaw = model
        }
    }

    private func checkParakeet(forceRefresh: Bool) {
        if forceRefresh { DictationParakeetRunner.invalidateAvailabilityCache() }
        Task { @MainActor in
            let available = await Task.detached(priority: .utility) {
                DictationParakeetRunner.isAvailable()
            }.value
            parakeetAvailable = available
            if !available, engine == .parakeet {
                engineRaw = DictationSupport.Engine.defaultEngine.rawValue
            }
        }
    }
}
