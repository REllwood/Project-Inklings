import Foundation

nonisolated enum AIRole: String, Codable, Sendable { case user, assistant }

nonisolated struct AIMessage: Codable, Hashable, Sendable {
    var role: AIRole
    var content: String
}

nonisolated struct AIRequest: Sendable {
    var system: String
    var messages: [AIMessage]
    var temperature: Double = 0.8
    var maxTokens: Int?

    init(system: String, prompt: String, temperature: Double = 0.8, maxTokens: Int? = nil) {
        self.system = system
        self.messages = [AIMessage(role: .user, content: prompt)]
        self.temperature = temperature
        self.maxTokens = maxTokens
    }

    init(system: String, messages: [AIMessage], temperature: Double = 0.8, maxTokens: Int? = nil) {
        self.system = system
        self.messages = messages
        self.temperature = temperature
        self.maxTokens = maxTokens
    }

    /// One prompt holding the whole conversation, for companions that only take a single prompt.
    var flattenedPrompt: String {
        guard messages.count > 1, let last = messages.last else { return messages.last?.content ?? "" }
        var out = "Here is our conversation so far.\n\n"
        for message in messages.dropLast() {
            out += (message.role == .user ? "AUTHOR: " : "COMPANION: ") + message.content + "\n\n"
        }
        out += "AUTHOR: " + last.content + "\n\nReply as the companion."
        return out
    }
}

nonisolated enum AIError: LocalizedError, Sendable {
    case notConfigured(String)
    case unavailable(String)
    case provider(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured(let m), .unavailable(let m), .provider(let m): m
        }
    }
}

/// A companion back end. Every provider streams the reply as a growing snapshot of the whole
/// text so far, which keeps the views simple and copes with models that revise as they go.
nonisolated protocol AIProvider: Sendable {
    var kind: ProviderKind { get }
    func stream(_ request: AIRequest) -> AsyncThrowingStream<String, Error>
}

nonisolated enum ProviderKind: String, CaseIterable, Codable, Identifiable, Sendable {
    case apple, lmStudio, ollama, claudeCode, codex

    var id: String { rawValue }

    var title: String {
        switch self {
        case .apple: "Apple Intelligence"
        case .lmStudio: "LM Studio"
        case .ollama: "Ollama"
        case .claudeCode: "Claude Code"
        case .codex: "Codex"
        }
    }

    var subtitle: String {
        switch self {
        case .apple: "The on-device model built into macOS. Private and free, with a small memory."
        case .lmStudio: "Any model loaded in LM Studio, or another OpenAI-compatible local server."
        case .ollama: "Any model you have pulled in Ollama."
        case .claudeCode: "Uses your Claude subscription through the Claude Code command-line tool."
        case .codex: "Uses your ChatGPT subscription through the Codex command-line tool."
        }
    }

    var icon: String {
        switch self {
        case .apple: "apple.intelligence"
        case .lmStudio: "cpu"
        case .ollama: "shippingbox"
        case .claudeCode: "sparkle"
        case .codex: "terminal"
        }
    }

    var isLocal: Bool {
        switch self {
        case .apple, .lmStudio, .ollama: true
        case .claudeCode, .codex: false
        }
    }

    var privacyNote: String {
        switch self {
        case .apple, .lmStudio, .ollama: "Runs on this Mac"
        case .claudeCode: "Sends text to Anthropic"
        case .codex: "Sends text to OpenAI"
        }
    }

    /// Whether replies arrive word by word, or all at once at the end.
    var streamsLive: Bool { self != .codex }
}

/// Strips reasoning that some local models print inside think tags before their answer.
nonisolated enum ThinkingFilter {
    static func visible(_ raw: String) -> String {
        var text = raw
        while let open = text.range(of: "<think>") {
            if let close = text.range(of: "</think>", range: open.upperBound..<text.endIndex) {
                text.removeSubrange(open.lowerBound..<close.upperBound)
            } else {
                text.removeSubrange(open.lowerBound..<text.endIndex)
            }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "" : text.replacingOccurrences(of: "^\\s+", with: "", options: .regularExpression)
    }
}

nonisolated enum JSONLine {
    static func object(_ line: some StringProtocol) -> [String: Any]? {
        guard let data = String(line).data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return object
    }

    /// Pulls a readable message out of an error body that may itself be JSON.
    static func message(from text: String) -> String {
        if let obj = object(text) {
            if let error = obj["error"] as? [String: Any], let message = error["message"] as? String { return message }
            if let error = obj["error"] as? String { return error }
            if let inner = obj["message"] as? String { return Self.message(from: inner) }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
