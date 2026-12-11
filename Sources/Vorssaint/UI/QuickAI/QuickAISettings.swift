// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Settings for Quick AI: the provider and its key, a free model id with
/// suggestions, web search and the Command Bar key. Keys are SecureFields
/// that write the private store, never a registered default.
struct QuickAISettings: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = QuickAIService.shared
    @State private var apiKey = ""
    @State private var loadedKeyFor: QuickAISupport.Provider?
    @State private var baseURL = ""
    @State private var modelText = ""
    @State private var testMessage: String?
    @State private var awaitingTest = false
    @FocusState private var modelFieldFocused: Bool

    private var strings: QuickAIFeatureStrings { FeatureStrings.quickAI(l10n.language) }
    private var providerStrings: QuickAIProviderStrings { .forLanguage(l10n.language) }

    var body: some View {
        Form {
            Section {
                Picker(providerStrings.providerLabel, selection: $service.provider) {
                    ForEach(QuickAISupport.Provider.allCases) { provider in
                        Text(provider.displayName).tag(provider)
                    }
                }
                .pickerStyle(.segmented)
                Text(providerCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if service.provider == .custom {
                    TextField(providerStrings.baseURLLabel, text: $baseURL,
                              prompt: Text("https://api.example.com/v1"))
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { service.setCustomBaseURL(baseURL) }
                        .onChange(of: baseURL) { _, value in
                            service.setCustomBaseURL(value)
                            testMessage = nil
                        }
                    Text(baseURLIsInvalid ? providerStrings.baseURLInvalid : providerStrings.baseURLCaption)
                        .font(.caption)
                        .foregroundStyle(baseURLIsInvalid ? Color.orange : Color.secondary)
                }

                SecureField(service.provider.requiresKey
                            ? providerStrings.apiKeyLabel
                            : providerStrings.apiKeyOptionalLabel,
                            text: $apiKey,
                            prompt: Text(service.provider.keyPlaceholder))
                    .textFieldStyle(.roundedBorder)
                    .onChange(of: apiKey) { _, value in
                        guard loadedKeyFor == service.provider else { return }
                        service.setAPIKey(value)
                        testMessage = nil
                    }
                Text(providerStrings.apiKeyCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } header: {
                Text(strings.pageTitle)
            }

            Section {
                modelField
                if !QuickAISupport.ReasoningEffort.options(for: service.model,
                                                           provider: service.provider).isEmpty {
                    Picker(strings.intensityLabel, selection: $service.reasoningEffort) {
                        ForEach(QuickAISupport.ReasoningEffort.allCases) { effort in
                            Text(effort.displayName).tag(effort.rawValue)
                        }
                    }
                    Text(strings.intensityCaption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if service.provider.supportsWebSearch {
                    Toggle(strings.webSearchLabel, isOn: $service.webSearch)
                    Text(service.branded(strings.webSearchCaption))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(providerStrings.webSearchUnsupported)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text(strings.modelLabel)
            } footer: {
                Text(strings.privacyCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker(strings.commandBarKeyLabel, selection: commandBarKeyBinding) {
                    Text(strings.commandBarKeyTab).tag(QuickAISupport.CommandBarKey.tab)
                    Text(strings.commandBarKeyGrave).tag(QuickAISupport.CommandBarKey.grave)
                    Text(strings.commandBarKeySlash).tag(QuickAISupport.CommandBarKey.slash)
                }
                Text(strings.commandBarKeyCaption)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button(strings.openChats) {
                    service.showWindow()
                }
                Button(service.branded(strings.testConnection)) {
                    test()
                }
                .disabled(!service.hasAPIKey || service.isSending || service.model.isEmpty)
                if let testMessage {
                    Text(testMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            reloadProviderFields()
            if service.provider == .openRouter { service.loadAvailableModels() }
        }
        .onChange(of: service.provider) { _, provider in
            reloadProviderFields()
            testMessage = nil
            if provider == .openRouter { service.loadAvailableModels() }
        }
        .onChange(of: service.model) { _, value in
            if !modelFieldFocused { modelText = value }
        }
        .onChange(of: service.isSending) { _, sending in
            guard awaitingTest, !sending else { return }
            awaitingTest = false
            testMessage = service.branded(service.lastError == nil ? strings.testSuccess : strings.testFailed)
        }
    }

    // MARK: - Model

    @ViewBuilder
    private var modelField: some View {
        HStack(spacing: 8) {
            TextField(strings.modelLabel, text: $modelText,
                      prompt: Text(service.provider.defaultModel.isEmpty
                                   ? providerStrings.modelPlaceholder
                                   : service.provider.defaultModel))
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
                .autocorrectionDisabled()
                .focused($modelFieldFocused)
                .onSubmit { commitModel() }
                .onChange(of: modelFieldFocused) { _, focused in
                    if !focused { commitModel() }
                }
            Menu {
                if !service.recentModels.isEmpty {
                    Section(providerStrings.recent) {
                        ForEach(service.recentModels, id: \.self) { id in
                            Button(id) { choose(id) }
                        }
                    }
                }
                let suggestions = QuickAISupport.Model.suggestions(for: service.provider)
                if !suggestions.isEmpty {
                    Section(providerStrings.suggestions) {
                        ForEach(suggestions, id: \.self) { id in
                            Button(id) { choose(id) }
                        }
                    }
                }
                Divider()
                Button(providerStrings.loadModels) {
                    service.loadAvailableModels(force: true)
                }
            } label: {
                Image(systemName: "list.bullet")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }

        let matches = modelFieldFocused
            ? QuickAISupport.Model.matches(modelText, in: service.availableModels, limit: 8)
            : []
        if !matches.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(matches, id: \.self) { id in
                    Button {
                        choose(id)
                    } label: {
                        Text(id)
                            .font(.system(size: 12, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4)
                            .padding(.horizontal, 6)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(0.05))
            )
        }

        Text(modelStatus)
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private var modelStatus: String {
        if service.isLoadingModels { return providerStrings.loadingModels }
        if !service.availableModels.isEmpty {
            return providerStrings.modelCaption + " "
                + providerStrings.modelsAvailable(service.availableModels.count)
        }
        return providerStrings.modelCaption
    }

    private func choose(_ id: String) {
        modelText = id
        service.model = id
        modelFieldFocused = false
    }

    private func commitModel() {
        let trimmed = modelText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty, service.provider != .custom {
            modelText = service.model
            return
        }
        service.model = trimmed
        modelText = service.model
    }

    // MARK: - Provider

    private var providerCaption: String {
        switch service.provider {
        case .openAI: return providerStrings.providerCaptionOpenAI
        case .openRouter: return providerStrings.providerCaptionOpenRouter
        case .custom: return providerStrings.providerCaptionCustom
        }
    }

    private var baseURLIsInvalid: Bool {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && QuickAISupport.sanitizedBaseURL(trimmed) == nil
    }

    private func reloadProviderFields() {
        loadedKeyFor = nil
        apiKey = service.apiKey()
        baseURL = service.customBaseURL
        modelText = service.model
        // The key field's onChange for this load must not write it back.
        DispatchQueue.main.async { loadedKeyFor = service.provider }
    }

    private var commandBarKeyBinding: Binding<QuickAISupport.CommandBarKey> {
        Binding(
            get: { service.commandBarKey() },
            set: { service.setCommandBarKey($0) }
        )
    }

    private func test() {
        testMessage = nil
        awaitingTest = true
        service.resetDraft(keepingContext: false)
        service.send("Reply with the single word ok.", fromCommandBar: true)
        if !service.isSending {
            awaitingTest = false
            testMessage = service.branded(strings.testFailed)
        }
    }
}
