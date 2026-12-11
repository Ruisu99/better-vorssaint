// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import Foundation

/// Talks to the provider the person picked (OpenAI, OpenRouter, or their own
/// OpenAI-compatible server) with their own key. One request at a time; the
/// service owns cancellation. Replies arrive as SSE so the bubble can type
/// instead of waiting for the whole answer.
enum QuickAIClient {
    static func send(chat: QuickAISupport.Chat,
                      apiKey: String,
                      baseURL: String? = QuickAISupport.Provider.openAI.defaultBaseURL,
                      languageCode: String,
                      reasoningEffort: String = QuickAISupport.defaultReasoningEffort,
                      session: URLSession = .shared,
                      onDelta: (@Sendable (String) async -> Void)? = nil)
    async -> Result<String, QuickAISupport.SendError> {
        let provider = chat.provider
        let key = QuickAISupport.sanitizedAPIKey(apiKey)
        if provider.requiresKey, !QuickAISupport.hasAPIKey(key) { return .failure(.noKey) }
        guard chat.messages.contains(where: { $0.role == .user }) else { return .failure(.noText) }
        guard let baseURL else { return .failure(.network) }

        let useResponses = QuickAISupport.usesResponsesAPI(model: chat.model,
                                                           webSearch: chat.webSearch,
                                                           provider: provider)
        guard let url = QuickAISupport.endpointURL(
            base: baseURL,
            path: useResponses ? "/responses" : "/chat/completions")
        else { return .failure(.network) }
        let imagesByMessage = QuickAIStore.resolvedImages(for: chat)
        let body = useResponses
            ? QuickAISupport.responsesBody(chat: chat,
                                           languageCode: languageCode,
                                           reasoningEffort: reasoningEffort,
                                           stream: true,
                                           imagesByMessage: imagesByMessage)
            : QuickAISupport.chatCompletionsBody(chat: chat,
                                                 languageCode: languageCode,
                                                 reasoningEffort: reasoningEffort,
                                                 stream: true,
                                                 imagesByMessage: imagesByMessage)
        guard let body else { return .failure(.parse) }

        let request = QuickAISupport.request(url: url, apiKey: key, body: body, stream: true,
                                             provider: provider)
        do {
            let (bytes, response) = try await session.bytes(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            if status == 401 { return .failure(.noKey) }
            if !(200...299).contains(status) {
                let data = try await collectPrefix(from: bytes, limit: 8_192)
                return .failure(QuickAISupport.httpError(status: status, data: data))
            }
            return try await readStream(bytes, responses: useResponses, onDelta: onDelta)
        } catch is CancellationError {
            return .failure(.cancelled)
        } catch {
            return .failure(.network)
        }
    }

    /// Model ids the endpoint offers. OpenRouter answers without a key.
    static func listModels(provider: QuickAISupport.Provider,
                           baseURL: String?,
                           apiKey: String,
                           session: URLSession = .shared) async -> [String]? {
        guard let baseURL,
              let request = QuickAISupport.modelListRequest(base: baseURL, apiKey: apiKey,
                                                            provider: provider)
        else { return nil }
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200...299).contains(status) else { return nil }
            let models = QuickAISupport.Model.parseModelList(data)
            return models.isEmpty ? nil : models
        } catch {
            return nil
        }
    }

    private static func readStream(_ bytes: URLSession.AsyncBytes,
                                   responses: Bool,
                                   onDelta: (@Sendable (String) async -> Void)?)
    async throws -> Result<String, QuickAISupport.SendError> {
        var assembled = ""
        var lastFlush = ContinuousClock.now
        var sawDone = false
        for try await line in bytes.lines {
            if Task.isCancelled { return .failure(.cancelled) }
            // OpenRouter sends ": OPENROUTER PROCESSING" keep-alive comments.
            if line.hasPrefix(":") { continue }
            switch QuickAISupport.parseSSELine(line, responses: responses) {
            case .ignore:
                continue
            case .delta(let piece):
                assembled += piece
                let now = ContinuousClock.now
                if now - lastFlush >= .milliseconds(32) {
                    lastFlush = now
                    await onDelta?(assembled)
                }
            case .done:
                sawDone = true
            case .error(let error):
                return .failure(error)
            }
            if sawDone { break }
        }
        await onDelta?(assembled)
        guard let cleaned = QuickAISupport.cleanedOutput(assembled) else { return .failure(.empty) }
        return .success(cleaned)
    }

    private static func collectPrefix(from bytes: URLSession.AsyncBytes, limit: Int) async throws -> Data {
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count >= limit { break }
        }
        return data
    }
}
