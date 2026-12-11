// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Quick AI providers, free model ids and the migration from the fixed
/// OpenAI model list.
enum QuickAIProviderTests {
    static func run(_ suite: TestSuite) {
        typealias Support = QuickAISupport

        suite.expect(Support.Provider.sanitized(nil) == .openAI
                        && Support.Provider.sanitized("openrouter") == .openRouter
                        && Support.Provider.sanitized("custom") == .custom
                        && Support.Provider.sanitized("nonsense") == .openAI,
                     "a missing or unknown provider is OpenAI, as before providers existed")

        // Free model ids
        suite.expect(Support.Model.sanitized("anthropic/claude-fable-5.2", provider: .openRouter)
                        == "anthropic/claude-fable-5.2",
                     "an OpenRouter model id is kept as typed")
        suite.expect(Support.Model.sanitized("  ", provider: .openRouter) == Support.Model.defaultOpenRouterModel,
                     "an empty OpenRouter model falls back to the router")
        suite.expect(Support.Model.sanitized(String(repeating: "a", count: 400)) == Support.defaultModel,
                     "an absurdly long id is refused")
        suite.expect(Support.Model.sanitized("my-own-finetune") == "my-own-finetune",
                     "an unknown OpenAI id stays as typed")

        // Migration from the old fixed list
        for (old, new) in Support.Model.legacyReplacements {
            suite.expect(Support.Model.sanitized(old, provider: .openAI) == new,
                         "the retired built-in model \(old) moves to \(new)")
            suite.expect(Support.Model.sanitized(old, provider: .custom) == old,
                         "a custom server keeps \(old) as typed")
        }
        let legacyChat = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","title":"Old","messages":[],"model":"gpt-5.6-luna","webSearch":false,"contextNote":"","createdAt":0,"updatedAt":0}"#
        let decoded = try? JSONDecoder().decode(Support.Chat.self, from: Data(legacyChat.utf8))
        suite.expect(decoded?.provider == .openAI && decoded?.model == "gpt-6-luna",
                     "a chat saved before providers decodes as an OpenAI chat on the current model")
        if let decoded,
           let data = try? JSONEncoder().encode(decoded),
           let again = try? JSONDecoder().decode(Support.Chat.self, from: data) {
            suite.expect(again == decoded, "a chat survives a round trip with its provider")
        } else {
            suite.expect(false, "the legacy chat decodes and encodes")
        }

        // Reasoning detection
        suite.expect(Support.Model.supportsReasoning("gpt-6.2-sol", provider: .openAI)
                        && Support.Model.supportsReasoning("gpt-5.4-mini", provider: .openAI)
                        && Support.Model.supportsReasoning("o4-mini", provider: .openAI),
                     "GPT-5 and later and the o-series think")
        suite.expect(!Support.Model.supportsReasoning("gpt-4.1", provider: .openAI)
                        && !Support.Model.supportsReasoning("gpt-4o-mini", provider: .openAI),
                     "GPT-4 models do not")
        suite.expect(Support.Model.supportsReasoning("anything/at-all", provider: .openRouter),
                     "OpenRouter takes a thinking level for every model")
        suite.expect(!Support.Model.supportsReasoning("gpt-6.2-sol", provider: .custom),
                     "a custom server gets no reasoning field")
        suite.expect(!Support.usesResponsesAPI(model: "openai/gpt-6.2-sol", webSearch: true, provider: .openRouter)
                        && Support.usesResponsesAPI(model: "gpt-6.2-sol", webSearch: false, provider: .openAI),
                     "only OpenAI itself uses the Responses API")

        // Base URLs
        suite.expect(Support.sanitizedBaseURL("https://api.groq.com/openai/v1/") == "https://api.groq.com/openai/v1",
                     "a trailing slash is dropped")
        suite.expect(Support.sanitizedBaseURL("https://api.example.com/v1/chat/completions")
                        == "https://api.example.com/v1",
                     "a pasted chat completions URL becomes its base")
        suite.expect(Support.sanitizedBaseURL("api.example.com/v1") == "https://api.example.com/v1",
                     "a bare host gets HTTPS")
        suite.expect(Support.sanitizedBaseURL("http://localhost:11434/v1") == "http://localhost:11434/v1"
                        && Support.sanitizedBaseURL("http://127.0.0.1:1234/v1") == "http://127.0.0.1:1234/v1",
                     "plain HTTP works for a server on this Mac")
        suite.expect(Support.sanitizedBaseURL("http://example.com/v1") == nil
                        && Support.sanitizedBaseURL("https://user:pw@example.com/v1") == nil
                        && Support.sanitizedBaseURL("ftp://example.com") == nil
                        && Support.sanitizedBaseURL("") == nil,
                     "plain HTTP to another host, credentials in the URL and other schemes are refused")
        suite.expect(Support.baseURL(provider: .openRouter, custom: "https://evil.example") == "https://openrouter.ai/api/v1",
                     "OpenRouter always uses its own host")

        // Request bodies
        var chat = Support.Chat(model: "anthropic/claude-fable-5.2", provider: .openRouter, webSearch: true)
        chat.messages = [Support.Message(role: .user, content: "Hi")]
        let body = Support.chatCompletionsBody(chat: chat, languageCode: "de", reasoningEffort: "high")
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        suite.expect(body?["model"] as? String == "anthropic/claude-fable-5.2",
                     "OpenRouter gets the model id as typed")
        suite.expect((body?["reasoning"] as? [String: Any])?["effort"] as? String == "high",
                     "OpenRouter gets the thinking level")
        suite.expect(((body?["tools"] as? [[String: Any]])?.first?["type"] as? String) == "openrouter:web_search",
                     "OpenRouter web search uses its server tool")
        suite.expect(body?["temperature"] == nil, "OpenRouter keeps the model's own temperature")

        chat.provider = .custom
        chat.model = "llama3.3"
        let customBody = Support.chatCompletionsBody(chat: chat, languageCode: "de")
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        suite.expect(customBody?["tools"] == nil && customBody?["reasoning"] == nil,
                     "a custom server gets a plain Chat Completions body")

        // Selection labels
        let labeled = Support.appending(userText: "Improve the writing…", label: "Improve writing",
                                        to: Support.Chat())
        suite.expect(labeled?.messages.last?.displayText == "Improve writing"
                        && labeled?.messages.last?.content == "Improve the writing…"
                        && labeled?.title == "Improve writing",
                     "a selection action shows its label while the model gets the full prompt")

        // Model list and autocomplete
        let list = #"{"data":[{"id":"openai/gpt-6.2-sol"},{"id":"anthropic/claude-fable-5.2"},{"id":"anthropic/claude-fable-5.2:batch"},{"id":"openai/gpt-6.2-sol"}]}"#
        let parsed = Support.Model.parseModelList(Data(list.utf8))
        suite.expect(parsed == ["anthropic/claude-fable-5.2", "openai/gpt-6.2-sol"],
                     "the model list is unique, sorted and skips batch variants")
        suite.expect(Support.Model.matches("claude", in: parsed) == ["anthropic/claude-fable-5.2"],
                     "typing part of a name finds the model")
        suite.expect(Support.Model.shortName("anthropic/claude-fable-5.2") == "claude-fable-5.2",
                     "menus show the model without its vendor prefix")
        suite.expect(Support.Model.recents(adding: "b", to: ["a", "b", "c"]) == ["b", "a", "c"],
                     "a used model moves to the front of the recent list")

        let key = Support.modelListRequest(base: "https://openrouter.ai/api/v1", apiKey: "",
                                           provider: .openRouter)
        suite.expect(key?.url?.absoluteString == "https://openrouter.ai/api/v1/models"
                        && key?.value(forHTTPHeaderField: "Authorization") == nil,
                     "the model list is fetched without an Authorization header when there is no key")

        for language in AppLanguage.allCases {
            let strings = QuickAIProviderStrings.forLanguage(language)
            let values = Mirror(reflecting: strings).children.compactMap { $0.value as? String }
            suite.expect(values.allSatisfy { !$0.isEmpty && !$0.contains("\u{2014}") },
                         "Quick AI provider strings are filled in without em-dashes (\(language.rawValue))")
        }
    }
}
