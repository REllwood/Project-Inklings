import Foundation
import FoundationModels

// MARK: - Apple Intelligence

nonisolated struct AppleProvider: AIProvider {
    var kind: ProviderKind { .apple }

    func stream(_ request: AIRequest) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let model = SystemLanguageModel.default
                    guard case .available = model.availability else {
                        throw AIError.unavailable(Self.availabilityMessage(model.availability))
                    }
                    let session = LanguageModelSession(model: model, instructions: request.system)
                    let options = GenerationOptions(temperature: request.temperature, maximumResponseTokens: request.maxTokens)
                    for try await snapshot in session.streamResponse(to: request.flattenedPrompt, options: options) {
                        continuation.yield(snapshot.content)
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish(throwing: CancellationError())
                } catch let error as AIError {
                    continuation.finish(throwing: error)
                } catch {
                    continuation.finish(throwing: AIError.provider(Self.friendly(error)))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func availabilityMessage(_ availability: SystemLanguageModel.Availability) -> String {
        switch availability {
        case .available:
            return "Ready on this Mac."
        case .unavailable(let reason):
            switch reason {
            case .deviceNotEligible: return "This Mac does not support Apple Intelligence."
            case .appleIntelligenceNotEnabled: return "Turn on Apple Intelligence in System Settings to use it here."
            case .modelNotReady: return "The on-device model is still downloading. Try again in a little while."
            @unknown default: return "The on-device model is not available right now."
            }
        @unknown default:
            return "The on-device model is not available right now."
        }
    }

    private static let tooLong = "That was too much text for the on-device model. Select a shorter passage, or switch to a larger model in Settings."
    private static let declined = "Apple's on-device model stopped because its safety filter was triggered. It can be strict with fiction, so try another companion for darker scenes."
    private static let busy = "The on-device model is busy. Try again in a moment."

    /// Plain words for the on-device model's errors, from both the macOS 26 and macOS 27 error types.
    static func friendly(_ error: Error) -> String {
        if let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .exceededContextWindowSize: return tooLong
            case .guardrailViolation: return declined
            case .unsupportedLanguageOrLocale: return "The on-device model does not support this language yet."
            case .assetsUnavailable: return "The on-device model is not ready yet. Try again in a little while."
            case .rateLimited, .concurrentRequests: return busy
            default: return error.localizedDescription
            }
        }
        if #available(macOS 27.0, *), let error = error as? LanguageModelError {
            switch error {
            case .contextSizeExceeded: return tooLong
            case .guardrailViolation, .refusal: return declined
            case .rateLimited: return busy
            case .timeout: return "The on-device model took too long. Try a shorter passage."
            case .unsupportedLanguageOrLocale: return "The on-device model does not support this language yet."
            default: return error.localizedDescription
            }
        }
        let text = error.localizedDescription
        if text.lowercased().contains("guardrail") { return declined }
        if text.lowercased().contains("context") { return tooLong }
        return text
    }
}

// MARK: - OpenAI-compatible servers (LM Studio, llama.cpp, Jan and others)

nonisolated struct OpenAICompatibleProvider: AIProvider {
    let baseURL: String
    let model: String
    var kind: ProviderKind { .lmStudio }

    func stream(_ request: AIRequest) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard !model.isEmpty else {
                        throw AIError.notConfigured("Choose an LM Studio model in Settings first.")
                    }
                    guard let url = URL(string: Self.trim(baseURL) + "/chat/completions") else {
                        throw AIError.notConfigured("The LM Studio address in Settings is not a valid web address.")
                    }
                    var urlRequest = URLRequest(url: url)
                    urlRequest.httpMethod = "POST"
                    urlRequest.timeoutInterval = 900
                    urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    var messages: [[String: String]] = [["role": "system", "content": request.system]]
                    messages += request.messages.map { ["role": $0.role.rawValue, "content": $0.content] }
                    var body: [String: Any] = ["model": model, "messages": messages, "stream": true, "temperature": request.temperature]
                    if let maxTokens = request.maxTokens { body["max_tokens"] = maxTokens }
                    urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)

                    let (bytes, response) = try await URLSession.shared.bytes(for: urlRequest)
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    guard status == 200 else {
                        var text = ""
                        for try await line in bytes.lines { text += line; if text.count > 4000 { break } }
                        throw AIError.provider("LM Studio said: " + JSONLine.message(from: text))
                    }
                    var raw = ""
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" { break }
                        guard let obj = JSONLine.object(payload) else { continue }
                        if let error = obj["error"] {
                            throw AIError.provider("LM Studio said: " + ((error as? [String: Any])?["message"] as? String ?? "\(error)"))
                        }
                        if let choices = obj["choices"] as? [[String: Any]],
                           let delta = choices.first?["delta"] as? [String: Any],
                           let piece = delta["content"] as? String, !piece.isEmpty {
                            raw += piece
                            continuation.yield(ThinkingFilter.visible(raw))
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: Self.friendly(error, service: "LM Studio"))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func listModels(baseURL: String) async throws -> [String] {
        guard let url = URL(string: trim(baseURL) + "/models") else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = 4
        let (data, _) = try await URLSession.shared.data(for: request)
        let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let ids = (obj?["data"] as? [[String: Any]])?.compactMap { $0["id"] as? String } ?? []
        return ids.filter { !$0.lowercased().contains("embed") }.sorted()
    }

    static func trim(_ url: String) -> String {
        var u = url.trimmingCharacters(in: .whitespacesAndNewlines)
        while u.hasSuffix("/") { u.removeLast() }
        return u
    }

    static func friendly(_ error: Error, service: String) -> Error {
        if error is CancellationError { return error }
        if let urlError = error as? URLError {
            switch urlError.code {
            case .cancelled: return CancellationError()
            case .cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .notConnectedToInternet, .timedOut:
                return AIError.unavailable(service == "Ollama"
                    ? "Ollama is not running. Open Ollama, or run ollama serve, then try again."
                    : "LM Studio's server is not running. Open LM Studio and start the local server, or run lms server start.")
            default: break
            }
        }
        return error
    }
}

// MARK: - Ollama

nonisolated struct OllamaProvider: AIProvider {
    let baseURL: String
    let model: String
    let contextTokens: Int
    var kind: ProviderKind { .ollama }

    func stream(_ request: AIRequest) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard !model.isEmpty else {
                        throw AIError.notConfigured("Choose an Ollama model in Settings first.")
                    }
                    guard let url = URL(string: OpenAICompatibleProvider.trim(baseURL) + "/api/chat") else {
                        throw AIError.notConfigured("The Ollama address in Settings is not a valid web address.")
                    }
                    var urlRequest = URLRequest(url: url)
                    urlRequest.httpMethod = "POST"
                    urlRequest.timeoutInterval = 900
                    urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    var messages: [[String: String]] = [["role": "system", "content": request.system]]
                    messages += request.messages.map { ["role": $0.role.rawValue, "content": $0.content] }
                    var options: [String: Any] = ["temperature": request.temperature, "num_ctx": contextTokens]
                    if let maxTokens = request.maxTokens { options["num_predict"] = maxTokens }
                    let body: [String: Any] = ["model": model, "messages": messages, "stream": true, "options": options]
                    urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)

                    let (bytes, response) = try await URLSession.shared.bytes(for: urlRequest)
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    guard status == 200 else {
                        var text = ""
                        for try await line in bytes.lines { text += line; if text.count > 4000 { break } }
                        throw AIError.provider("Ollama said: " + JSONLine.message(from: text))
                    }
                    var raw = ""
                    for try await line in bytes.lines {
                        guard let obj = JSONLine.object(line) else { continue }
                        if let error = obj["error"] as? String { throw AIError.provider("Ollama said: " + error) }
                        if let message = obj["message"] as? [String: Any], let piece = message["content"] as? String, !piece.isEmpty {
                            raw += piece
                            continuation.yield(ThinkingFilter.visible(raw))
                        }
                        if obj["done"] as? Bool == true { break }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: OpenAICompatibleProvider.friendly(error, service: "Ollama"))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func listModels(baseURL: String) async throws -> [String] {
        guard let url = URL(string: OpenAICompatibleProvider.trim(baseURL) + "/api/tags") else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = 4
        let (data, _) = try await URLSession.shared.data(for: request)
        let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let names = (obj?["models"] as? [[String: Any]])?.compactMap { $0["name"] as? String } ?? []
        return names.filter { !$0.lowercased().contains("embed") }.sorted()
    }
}
