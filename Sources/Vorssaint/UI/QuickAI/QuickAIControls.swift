// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// Small controls shared by the Quick AI window and its Command Bar face, so
/// both read as one design: a model chip, a search toggle, action chips, the
/// context chip, the error row and the round send button.

/// Compact chip with the current model. The menu holds recent models, the
/// provider's suggestions, the thinking level, and a way into Settings for
/// any other model id.
struct QuickAIModelMenu: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = QuickAIService.shared
    var compact: Bool = false

    private var strings: QuickAIFeatureStrings { FeatureStrings.quickAI(l10n.language) }
    private var providerStrings: QuickAIProviderStrings { .forLanguage(l10n.language) }

    var body: some View {
        Menu {
            let recents = service.recentModels
            if !recents.isEmpty {
                Section(providerStrings.recent) {
                    ForEach(recents, id: \.self) { id in modelButton(id) }
                }
            }
            let suggestions = QuickAISupport.Model.suggestions(for: service.provider)
                .filter { !recents.contains($0) }
            if !suggestions.isEmpty {
                Section(providerStrings.suggestions) {
                    ForEach(suggestions, id: \.self) { id in modelButton(id) }
                }
            }
            if !QuickAISupport.ReasoningEffort.options(for: service.model,
                                                       provider: service.provider).isEmpty {
                Divider()
                Picker(strings.intensityLabel, selection: $service.reasoningEffort) {
                    ForEach(QuickAISupport.ReasoningEffort.allCases) { effort in
                        Text(effort.displayName).tag(effort.rawValue)
                    }
                }
                .pickerStyle(.menu)
            }
            Divider()
            Button(providerStrings.otherModelHint) {
                service.openSettings()
            }
        } label: {
            HStack(spacing: 4) {
                Text(label)
                    .font(.system(size: compact ? 11 : 12, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Image(systemName: "chevron.down")
                    .font(.system(size: compact ? 8 : 9, weight: .semibold))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, compact ? 8 : 10)
            .padding(.vertical, compact ? 3 : 4)
            .background(Capsule(style: .continuous).fill(Color.primary.opacity(0.07)))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("\(service.provider.displayName): \(service.model)")
    }

    private var label: String {
        let short = QuickAISupport.Model.shortName(service.model)
        let name = short.isEmpty ? providerStrings.modelPlaceholder : short
        guard let effort = effortSuffix else { return name }
        return name + " · " + effort
    }

    private var effortSuffix: String? {
        guard !QuickAISupport.ReasoningEffort.options(for: service.model,
                                                      provider: service.provider).isEmpty
        else { return nil }
        return QuickAISupport.ReasoningEffort.sanitized(service.reasoningEffort).displayName
    }

    @ViewBuilder
    private func modelButton(_ id: String) -> some View {
        Button {
            service.model = id
        } label: {
            if id == service.model {
                Label(id, systemImage: "checkmark")
            } else {
                Text(id)
            }
        }
    }
}

/// Globe that turns web search on or off for this chat.
struct QuickAIWebSearchToggle: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = QuickAIService.shared
    var compact: Bool = false

    private var strings: QuickAIFeatureStrings { FeatureStrings.quickAI(l10n.language) }

    var body: some View {
        if service.provider.supportsWebSearch {
            Button {
                service.webSearch.toggle()
            } label: {
                Image(systemName: "globe")
                    .font(.system(size: compact ? 11 : 12, weight: .medium))
                    .foregroundStyle(service.webSearch ? Color.accentColor : Color.secondary)
                    .frame(width: compact ? 24 : 26, height: compact ? 22 : 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(service.webSearch ? Color.accentColor.opacity(0.16) : Color.clear)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(QuickAIHoverButtonStyle())
            .help(service.webSearch ? strings.webSearchOn : strings.webSearchOff)
        }
    }
}

/// Quick starts: actions on the selected text, research, think harder.
struct QuickAIActionChips: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = QuickAIService.shared
    var showSelectionActions: Bool
    var showThinkHarder: Bool = false
    var compact: Bool = false
    var centered: Bool = true

    private var strings: QuickAIFeatureStrings { FeatureStrings.quickAI(l10n.language) }

    var body: some View {
        HStack(spacing: 6) {
            if showSelectionActions {
                chip(strings.selectionImprove, symbol: "wand.and.stars") {
                    service.runSelectionAction(.improve)
                }
                chip(strings.selectionSummarize, symbol: "doc.text") {
                    service.runSelectionAction(.summarize)
                }
                chip(strings.selectionTranslate, symbol: "character.book.closed") {
                    service.runSelectionAction(.translate)
                }
            }
            if service.provider.supportsWebSearch {
                chip(strings.researchThisQuestion, symbol: "globe",
                     selected: service.webSearch) {
                    service.enableResearchMode()
                }
            }
            if showThinkHarder,
               !QuickAISupport.ReasoningEffort.options(for: service.model,
                                                       provider: service.provider).isEmpty {
                chip(strings.thinkHarder, symbol: "lightbulb", selected: service.isThinkHarderOn) {
                    service.enableThinkHarder()
                }
            }
        }
        .frame(maxWidth: centered ? .infinity : nil, alignment: centered ? .center : .leading)
    }

    private func chip(_ title: String, symbol: String, selected: Bool = false,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: compact ? 11 : 12, weight: .medium))
                .lineLimit(1)
                .padding(.horizontal, compact ? 9 : 11)
                .padding(.vertical, compact ? 4 : 6)
                .foregroundStyle(selected ? Color.accentColor : Color.primary.opacity(0.85))
                .background(
                    Capsule(style: .continuous)
                        .fill(selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.06))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Color.primary.opacity(selected ? 0 : 0.08), lineWidth: 0.5)
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(service.isSending)
    }
}

/// The selected text Quick AI is working on, as a one-line quote.
struct QuickAIContextChip: View {
    @ObservedObject private var l10n = L10n.shared
    let text: String
    var compact: Bool = false

    private var strings: QuickAIFeatureStrings { FeatureStrings.quickAI(l10n.language) }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "text.quote")
                .font(.system(size: compact ? 9 : 10, weight: .semibold))
            Text(preview)
                .font(.system(size: compact ? 11 : 12))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, compact ? 8 : 10)
        .padding(.vertical, compact ? 3 : 5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(0.05))
        )
        .help(strings.attachedContext)
    }

    private var preview: String {
        text.replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

struct QuickAIErrorRow: View {
    let text: String
    var compact: Bool = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: compact ? 10 : 11))
            Text(text)
                .font(.system(size: compact ? 11 : 12))
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .foregroundStyle(.orange)
        .padding(.horizontal, compact ? 9 : 11)
        .padding(.vertical, compact ? 6 : 8)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.orange.opacity(0.10))
        )
    }
}

/// Round arrow that sends, or a square that stops a reply in progress.
struct QuickAISendButton: View {
    @ObservedObject private var l10n = L10n.shared
    let canSend: Bool
    let isSending: Bool
    let send: () -> Void
    let stop: () -> Void

    private var strings: QuickAIProviderStrings { .forLanguage(l10n.language) }

    var body: some View {
        if isSending {
            Button(action: stop) {
                Image(systemName: "stop.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.primary.opacity(0.55)))
            }
            .buttonStyle(.plain)
            .help(strings.stop)
        } else {
            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(canSend ? Color.accentColor : Color.primary.opacity(0.18)))
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .keyboardShortcut(.return, modifiers: [])
            .help(strings.send)
        }
    }
}
