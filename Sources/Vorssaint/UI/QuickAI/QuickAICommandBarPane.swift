// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI
import UniformTypeIdentifiers

/// The Command Bar's Quick AI face: the same field, a short transcript, and
/// keys for follow-ups, keep, and the longer window.
struct QuickAICommandBarPane: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = QuickAIService.shared

    private var strings: QuickAIFeatureStrings { FeatureStrings.quickAI(l10n.language) }

    private var providerStrings: QuickAIProviderStrings { .forLanguage(l10n.language) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                QuickAIAvatar(size: 20)
                Text(strings.pageTitle)
                    .font(.system(size: 12, weight: .semibold))
                if !service.draft.contextNote.isEmpty {
                    QuickAIContextChip(text: service.draft.contextNote, compact: true)
                        .frame(maxWidth: 220, alignment: .leading)
                }
                Spacer(minLength: 6)
                QuickAIModelMenu(compact: true)
                QuickAIWebSearchToggle(compact: true)
                if !QuickAISupport.ReasoningEffort.options(for: service.model,
                                                           provider: service.provider).isEmpty {
                    Button {
                        service.enableThinkHarder()
                    } label: {
                        Image(systemName: service.isThinkHarderOn ? "lightbulb.fill" : "lightbulb")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(service.isThinkHarderOn ? Color.accentColor : Color.secondary)
                            .frame(width: 24, height: 22)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(service.isThinkHarderOn ? Color.accentColor.opacity(0.16) : Color.clear)
                            )
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(QuickAIHoverButtonStyle())
                    .help(strings.thinkHarder)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)

            if !service.pendingImages.isEmpty {
                QuickAIPendingPhotos(compact: true)
                    .padding(.horizontal, 16)
            }

            if service.draft.messages.isEmpty, !service.isSending {
                VStack(alignment: .leading, spacing: 10) {
                    if let error = service.lastError {
                        QuickAIErrorRow(text: error, compact: true)
                    } else {
                        Text(strings.emptyChatHint)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    QuickAIActionChips(showSelectionActions: !service.draft.contextNote.isEmpty,
                                       compact: true,
                                       centered: false)
                }
                .padding(.horizontal, 16)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            ForEach(service.draft.messages) { message in
                                QuickAIMessageBubble(
                                    message: message,
                                    compact: true,
                                    isStreaming: isStreaming(message)
                                )
                                .id(message.id)
                            }
                            if let error = service.lastError {
                                QuickAIErrorRow(text: error, compact: true)
                            }
                            Color.clear.frame(height: 1).id("quick-ai-bar-end")
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 2)
                    }
                    .frame(maxHeight: 320)
                    .onChange(of: service.draft.messages.count) { _, _ in
                        proxy.scrollTo("quick-ai-bar-end", anchor: .bottom)
                        CommandBarService.shared.refreshPanelLayout()
                    }
                    .onChange(of: service.draft.messages.last?.content) { _, _ in
                        proxy.scrollTo("quick-ai-bar-end", anchor: .bottom)
                        CommandBarService.shared.refreshPanelLayout()
                    }
                    .onChange(of: service.pendingImages.count) { _, _ in
                        CommandBarService.shared.refreshPanelLayout()
                    }
                }
            }

            HStack(spacing: 4) {
                QuickAIAttachMenu(compact: true)
                    .padding(.trailing, 4)
                if !service.draft.messages.isEmpty {
                    footerButton(providerStrings.keepChat, symbol: "bookmark") {
                        service.persistDraft()
                    }
                }
                footerButton(providerStrings.openChats, symbol: "macwindow") {
                    service.keepAndOpenWindow()
                }
                Spacer(minLength: 8)
                if !service.draft.messages.isEmpty {
                    footerButton(providerStrings.newChat, symbol: "square.and.pencil") {
                        service.resetDraft(keepingContext: true)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .onChange(of: service.pendingImages.count) { _, _ in
            CommandBarService.shared.refreshPanelLayout()
        }
        .onChange(of: service.draft.messages.isEmpty) { _, _ in
            CommandBarService.shared.refreshPanelLayout()
        }
        .onDrop(of: QuickAIImageCodec.dropTypes, isTargeted: .constant(false)) { providers in
            service.attachDropProviders(providers)
        }
    }

    private func footerButton(_ title: String, symbol: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
        }
        .buttonStyle(QuickAIHoverButtonStyle())
    }

    private func isStreaming(_ message: QuickAISupport.Message) -> Bool {
        service.isSending
            && message.role == .assistant
            && message.id == service.draft.messages.last(where: { $0.role == .assistant })?.id
    }
}
