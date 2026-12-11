// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI
import UniformTypeIdentifiers

/// Compact floating chat, in the same family as the Command Bar: one glass
/// plate, the transcript, and a composer that takes photos as well as text.
struct QuickAIChatView: View {
    @ObservedObject private var l10n = L10n.shared
    @ObservedObject private var service = QuickAIService.shared
    @State private var draftText = ""
    @State private var isDropTargeted = false

    private var strings: QuickAIFeatureStrings { FeatureStrings.quickAI(l10n.language) }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.25)
            transcript
            composer
        }
        .frame(minWidth: 440, minHeight: 420)
        .background(HUDBackdrop(cornerRadius: CommandBarChrome.cornerRadius, contrast: .spotlight))
        .clipShape(RoundedRectangle(cornerRadius: CommandBarChrome.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: CommandBarChrome.cornerRadius, style: .continuous)
                .strokeBorder(isDropTargeted ? Color.accentColor.opacity(0.7) : Color.clear, lineWidth: 2)
        )
        .onDrop(of: QuickAIImageCodec.dropTypes, isTargeted: $isDropTargeted) { providers in
            service.attachDropProviders(providers)
        }
    }

    private var providerStrings: QuickAIProviderStrings { .forLanguage(l10n.language) }

    private var header: some View {
        HStack(spacing: 8) {
            QuickAIAvatar(size: 22)
            Text(headerTitle)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 8)
            QuickAIModelMenu()
            QuickAIWebSearchToggle()
            Menu {
                Button(providerStrings.newChat) {
                    service.resetDraft(keepingContext: false)
                    draftText = ""
                }
                if !service.savedChats.isEmpty {
                    Divider()
                    Section(strings.savedChats) {
                        ForEach(service.savedChats) { chat in
                            Button {
                                service.loadChat(chat.id)
                            } label: {
                                if chat.id == service.selectedChatID {
                                    Label(chat.title.isEmpty ? strings.pageTitle : chat.title,
                                          systemImage: "checkmark")
                                } else {
                                    Text(chat.title.isEmpty ? strings.pageTitle : chat.title)
                                }
                            }
                        }
                    }
                }
                if service.selectedChatID != nil || !service.draft.messages.isEmpty {
                    Divider()
                    Button(strings.deleteChat, role: .destructive) {
                        service.deleteChat(service.draft.id)
                    }
                }
            } label: {
                headerIcon("clock.arrow.circlepath")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(strings.savedChats)
            Button {
                service.resetDraft(keepingContext: false)
                draftText = ""
            } label: {
                headerIcon("square.and.pencil")
            }
            .buttonStyle(QuickAIHoverButtonStyle())
            .help(providerStrings.newChat)
            Button {
                service.hideWindow()
            } label: {
                headerIcon("xmark")
            }
            .buttonStyle(QuickAIHoverButtonStyle())
        }
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
    }

    private var headerTitle: String {
        let title = service.draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? strings.pageTitle : title
    }

    private func headerIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 26, height: 24)
            .contentShape(Rectangle())
    }

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    if !service.draft.contextNote.isEmpty {
                        QuickAIContextChip(text: service.draft.contextNote)
                    }
                    ForEach(service.draft.messages) { message in
                        QuickAIMessageBubble(
                            message: message,
                            isStreaming: isStreaming(message)
                        )
                        .id(message.id)
                    }
                    if let error = service.lastError {
                        QuickAIErrorRow(text: error)
                    }
                    if service.draft.messages.isEmpty, service.lastError == nil, !service.isSending {
                        emptyState
                    }
                    Color.clear.frame(height: 1).id("quick-ai-end")
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .scrollIndicators(.automatic)
            .onChange(of: service.draft.messages.count) { _, _ in
                proxy.scrollTo("quick-ai-end", anchor: .bottom)
            }
            .onChange(of: service.draft.messages.last?.content) { _, _ in
                proxy.scrollTo("quick-ai-end", anchor: .bottom)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            QuickAIAvatar(size: 40)
            Text(strings.emptyChatHint)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            QuickAIActionChips(showSelectionActions: !service.draft.contextNote.isEmpty,
                               showThinkHarder: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 70)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if isDropTargeted {
                Text(strings.dropPhotoHint)
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 4)
            }
            QuickAIPendingPhotos()
            HStack(alignment: .bottom, spacing: 8) {
                QuickAIAttachMenu()
                TextField(strings.askPlaceholder, text: $draftText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 14))
                    .lineLimit(1...8)
                    .padding(.vertical, 5)
                    .disabled(service.isSending)
                QuickAISendButton(canSend: service.canSendComposer(draftText),
                                  isSending: service.isSending,
                                  send: send,
                                  stop: { service.cancel() })
            }
            .padding(.leading, 6)
            .padding(.trailing, 6)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.5)
            )
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .padding(.top, 6)
    }

    private func isStreaming(_ message: QuickAISupport.Message) -> Bool {
        service.isSending
            && message.role == .assistant
            && message.id == service.draft.messages.last(where: { $0.role == .assistant })?.id
    }

    private func send() {
        let text = draftText
        draftText = ""
        service.send(text, fromCommandBar: false)
    }
}
