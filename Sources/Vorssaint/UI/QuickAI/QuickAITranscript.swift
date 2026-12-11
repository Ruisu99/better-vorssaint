// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI
import AppKit

/// Shared chat chrome for Quick AI: markdown laid out in blocks, a three-dot
/// wait animation, and a blinking caret while tokens arrive.
enum QuickAITranscript {
    static func isUser(_ message: QuickAISupport.Message) -> Bool {
        message.role == .user
    }
}

struct QuickAIMessageBubble: View {
    let message: QuickAISupport.Message
    var compact: Bool = false
    var isStreaming: Bool = false
    @State private var expanded = false
    @State private var copied = false

    private var strings: QuickAIProviderStrings { .forLanguage(L10n.shared.language) }
    private var featureStrings: QuickAIFeatureStrings { FeatureStrings.quickAI(L10n.shared.language) }
    private var shownText: String { message.displayText }
    private var collapsed: Bool {
        QuickAITranscript.isUser(message) && QuickAISupport.shouldCollapseMessage(shownText)
    }
    private var bodySize: CGFloat { compact ? 13 : 14 }

    var body: some View {
        if QuickAITranscript.isUser(message) {
            userRow
        } else {
            assistantRow
        }
    }

    // MARK: - Person

    private var userRow: some View {
        HStack(alignment: .top, spacing: 0) {
            Spacer(minLength: compact ? 48 : 72)
            VStack(alignment: .trailing, spacing: 6) {
                if message.hasPhotos {
                    HStack(spacing: 6) {
                        ForEach(message.images) { photo in
                            QuickAIPhotoThumb(fileName: photo.fileName,
                                              title: photo.title,
                                              size: compact ? 52 : 72)
                        }
                    }
                }
                if !shownText.isEmpty {
                    HStack(spacing: 6) {
                        if message.label != nil {
                            Image(systemName: "wand.and.stars")
                                .font(.system(size: bodySize - 2, weight: .semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                        Text(QuickAISupport.formattedReply(visibleUserText))
                            .font(.system(size: bodySize))
                            .multilineTextAlignment(.leading)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, compact ? 11 : 13)
                    .padding(.vertical, compact ? 7 : 9)
                    .background(
                        RoundedRectangle(cornerRadius: compact ? 14 : 16, style: .continuous)
                            .fill(Color.accentColor.opacity(0.20))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: compact ? 14 : 16, style: .continuous)
                            .strokeBorder(Color.accentColor.opacity(0.18), lineWidth: 0.5)
                    )
                }
                if collapsed {
                    Button(expanded ? featureStrings.collapseMessage : featureStrings.showMore) {
                        withAnimation(.easeOut(duration: 0.15)) { expanded.toggle() }
                    }
                    .font(.system(size: compact ? 10 : 11, weight: .medium))
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var visibleUserText: String {
        guard collapsed, !expanded else { return shownText }
        return String(shownText.prefix(220)) + (shownText.count > 220 ? "…" : "")
    }

    // MARK: - Assistant

    private var assistantRow: some View {
        HStack(alignment: .top, spacing: compact ? 9 : 11) {
            QuickAIAvatar(size: compact ? 20 : 24)
            VStack(alignment: .leading, spacing: compact ? 6 : 8) {
                if message.content.isEmpty && isStreaming {
                    QuickAITypingDots()
                        .padding(.top, compact ? 6 : 8)
                } else if !message.content.isEmpty {
                    QuickAIReplyBlocks(text: message.content, compact: compact)
                        .padding(.top, compact ? 1 : 2)
                }
                if !isStreaming, !message.content.isEmpty {
                    HStack(spacing: 2) {
                        iconButton(copied ? "checkmark" : "doc.on.doc", help: strings.copy) {
                            QuickAIService.shared.copyText(message.content)
                            copied = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                        }
                        iconButton("text.insert", help: strings.insert) {
                            QuickAIService.shared.insertText(message.content)
                        }
                    }
                    .padding(.leading, -5)
                }
            }
            Spacer(minLength: compact ? 12 : 24)
        }
    }

    private func iconButton(_ symbol: String, help: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: compact ? 10.5 : 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: compact ? 22 : 24, height: compact ? 20 : 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(QuickAIHoverButtonStyle())
        .help(help)
    }
}

/// The assistant's mark: the sparkle on a soft tinted disc.
struct QuickAIAvatar: View {
    var size: CGFloat = 24

    var body: some View {
        Image(systemName: "sparkle")
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(Color.accentColor)
            .frame(width: size, height: size)
            .background(Circle().fill(Color.accentColor.opacity(0.14)))
    }
}

/// Plain icon button that shows a quiet pill while hovered or pressed.
struct QuickAIHoverButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        QuickAIHoverBody(configuration: configuration)
    }

    private struct QuickAIHoverBody: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.primary.opacity(configuration.isPressed ? 0.14 : (hovering ? 0.08 : 0)))
                )
                .opacity(isEnabled ? 1 : 0.4)
                .onHover { hovering = $0 && isEnabled }
        }
    }
}

/// Assistant reply laid out as heading / paragraph / list / code chunks with
/// real gaps between them. A single Text(AttributedString) collapses those.
struct QuickAIReplyBlocks: View {
    let text: String
    var compact: Bool = false

    var body: some View {
        let blocks = QuickAISupport.replyBlocks(text)
        VStack(alignment: .leading, spacing: compact ? 8 : 11) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func blockView(_ block: QuickAISupport.ReplyBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            Text(QuickAISupport.formattedReply(text))
                .font(.system(size: headingSize(level), weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
        case .paragraph(let text):
            Text(QuickAISupport.formattedReply(text))
                .font(.system(size: compact ? 13 : 14))
                .fixedSize(horizontal: false, vertical: true)
        case .bullets(let items):
            VStack(alignment: .leading, spacing: compact ? 5 : 7) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top, spacing: 8) {
                        Text("•")
                            .font(.system(size: compact ? 13 : 14, weight: .semibold))
                        Text(QuickAISupport.formattedReply(item))
                            .font(.system(size: compact ? 13 : 14))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case .numbered(let items):
            VStack(alignment: .leading, spacing: compact ? 5 : 7) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(index + 1).")
                            .font(.system(size: compact ? 13 : 14, weight: .semibold))
                            .frame(minWidth: 16, alignment: .trailing)
                        Text(QuickAISupport.formattedReply(item))
                            .font(.system(size: compact ? 13 : 14))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        case .code(let text):
            Text(text.isEmpty ? " " : text)
                .font(.system(size: compact ? 12 : 13, design: .monospaced))
                .padding(compact ? 8 : 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.06))
                )
        case .quote(let text):
            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(Color.accentColor.opacity(0.7))
                    .frame(width: 2)
                Text(QuickAISupport.formattedReply(text))
                    .font(.system(size: compact ? 13 : 14))
                    .italic()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func headingSize(_ level: Int) -> CGFloat {
        switch level {
        case 1: return compact ? 16 : 18
        case 2: return compact ? 15 : 16
        default: return compact ? 14 : 15
        }
    }
}

struct QuickAITypingDots: View {
    @State private var phase = 0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.32)) { timeline in
            let step = Int(timeline.date.timeIntervalSinceReferenceDate / 0.32) % 3
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { index in
                    Circle()
                        .fill(Color.secondary.opacity(step == index ? 0.95 : 0.28))
                        .frame(width: 6, height: 6)
                }
            }
            .accessibilityLabel(FeatureStrings.quickAI(L10n.shared.language).generating)
        }
    }
}

struct QuickAIStreamingCaret: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
            let on = Int(timeline.date.timeIntervalSinceReferenceDate / 0.5) % 2 == 0
            RoundedRectangle(cornerRadius: 0.5, style: .continuous)
                .fill(Color.accentColor)
                .frame(width: 1.6, height: 14)
                .opacity(on ? 1 : 0)
        }
        .accessibilityHidden(true)
    }
}
