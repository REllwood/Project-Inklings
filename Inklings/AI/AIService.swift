import Foundation
import FoundationModels
import Observation

nonisolated enum FeedbackStyle: String, CaseIterable, Identifiable, Sendable {
    case gentle, balanced, candid
    var id: String { rawValue }
    var title: String {
        switch self {
        case .gentle: "Gentle"
        case .balanced: "Balanced"
        case .candid: "Candid"
        }
    }
    var instruction: String {
        switch self {
        case .gentle: "Be warm and encouraging. Lead with what works, then offer suggestions gently."
        case .balanced: "Be honest and kind. Say plainly what works and what does not."
        case .candid: "Be direct and rigorous, like a demanding editor. Do not soften real problems, but stay respectful."
        }
    }
}

nonisolated enum ProviderStatus: Equatable, Sendable {
    case unknown, checking
    case ready(String)
    case problem(String)

    var isReady: Bool { if case .ready = self { true } else { false } }

    var message: String {
        switch self {
        case .unknown: "Not checked yet"
        case .checking: "Checking..."
        case .ready(let m), .problem(let m): m
        }
    }
}

/// Companion settings, kept in UserDefaults.
@Observable
final class AISettings {
    static let shared = AISettings()
    @ObservationIgnored private let defaults = UserDefaults.standard

    var provider: ProviderKind { didSet { defaults.set(provider.rawValue, forKey: "ai.provider") } }
    var lmStudioURL: String { didSet { defaults.set(lmStudioURL, forKey: "ai.lmstudio.url") } }
    var lmStudioModel: String { didSet { defaults.set(lmStudioModel, forKey: "ai.lmstudio.model") } }
    var ollamaURL: String { didSet { defaults.set(ollamaURL, forKey: "ai.ollama.url") } }
    var ollamaModel: String { didSet { defaults.set(ollamaModel, forKey: "ai.ollama.model") } }
    /// How many tokens of context the local server model is loaded with.
    var localContextTokens: Int { didSet { defaults.set(localContextTokens, forKey: "ai.local.context") } }
    var claudePath: String { didSet { defaults.set(claudePath, forKey: "ai.claude.path") } }
    var claudeModel: String { didSet { defaults.set(claudeModel, forKey: "ai.claude.model") } }
    var codexPath: String { didSet { defaults.set(codexPath, forKey: "ai.codex.path") } }
    var codexModel: String { didSet { defaults.set(codexModel, forKey: "ai.codex.model") } }
    var codexEffort: String { didSet { defaults.set(codexEffort, forKey: "ai.codex.effort") } }
    var feedbackStyle: FeedbackStyle { didSet { defaults.set(feedbackStyle.rawValue, forKey: "ai.feedback") } }
    /// When on, the companion coaches and asks questions but never drafts prose.
    var coachOnly: Bool { didSet { defaults.set(coachOnly, forKey: "ai.coachOnly") } }
    /// 0 is careful and literal, 1 is loose and surprising.
    var creativity: Double { didSet { defaults.set(creativity, forKey: "ai.creativity") } }

    init() {
        let d = UserDefaults.standard
        provider = ProviderKind(rawValue: d.string(forKey: "ai.provider") ?? "") ?? .apple
        lmStudioURL = d.string(forKey: "ai.lmstudio.url") ?? "http://localhost:1234/v1"
        lmStudioModel = d.string(forKey: "ai.lmstudio.model") ?? ""
        ollamaURL = d.string(forKey: "ai.ollama.url") ?? "http://localhost:11434"
        ollamaModel = d.string(forKey: "ai.ollama.model") ?? ""
        localContextTokens = d.object(forKey: "ai.local.context") as? Int ?? 8192
        claudePath = d.string(forKey: "ai.claude.path") ?? ""
        claudeModel = d.string(forKey: "ai.claude.model") ?? "sonnet"
        codexPath = d.string(forKey: "ai.codex.path") ?? ""
        codexModel = d.string(forKey: "ai.codex.model") ?? ""
        codexEffort = d.string(forKey: "ai.codex.effort") ?? "low"
        feedbackStyle = FeedbackStyle(rawValue: d.string(forKey: "ai.feedback") ?? "") ?? .balanced
        coachOnly = d.bool(forKey: "ai.coachOnly")
        creativity = d.object(forKey: "ai.creativity") as? Double ?? 0.6
    }

    /// Sampling temperature for a task, shifted by the creativity setting.
    func temperature(_ base: Double) -> Double {
        min(1.3, max(0.1, base + (creativity - 0.5) * 0.6))
    }
}

/// Builds providers from the current settings and keeps track of which ones are ready.
@Observable
final class AIService {
    static let shared = AIService()

    let settings = AISettings.shared
    private(set) var statuses: [ProviderKind: ProviderStatus] = [:]
    private(set) var lmStudioModels: [String] = []
    private(set) var ollamaModels: [String] = []
    private(set) var claudeLocation: String?
    private(set) var codexLocation: String?

    func status(_ kind: ProviderKind) -> ProviderStatus { statuses[kind] ?? .unknown }

    var current: ProviderKind { settings.provider }

    func makeProvider(_ kind: ProviderKind? = nil) -> any AIProvider {
        switch kind ?? settings.provider {
        case .apple:
            return AppleProvider()
        case .lmStudio:
            return OpenAICompatibleProvider(baseURL: settings.lmStudioURL, model: settings.lmStudioModel)
        case .ollama:
            return OllamaProvider(baseURL: settings.ollamaURL, model: settings.ollamaModel, contextTokens: settings.localContextTokens)
        case .claudeCode:
            return ClaudeCodeProvider(executable: claudeLocation ?? ShellEnvironment.locate("claude", override: settings.claudePath), model: settings.claudeModel)
        case .codex:
            return CodexProvider(executable: codexLocation ?? ShellEnvironment.locate("codex", override: settings.codexPath), model: settings.codexModel, effort: settings.codexEffort)
        }
    }

    /// Roughly how many characters of manuscript context fit the current companion.
    func contextBudget(_ kind: ProviderKind? = nil) -> Int {
        switch kind ?? settings.provider {
        case .apple: 6_000
        case .lmStudio, .ollama: max(4_000, Int(Double(settings.localContextTokens) * 2.4))
        case .claudeCode: 520_000
        case .codex: 360_000
        }
    }

    func refreshAll() async {
        await withTaskGroup(of: Void.self) { group in
            for kind in ProviderKind.allCases {
                group.addTask { await self.refresh(kind) }
            }
        }
    }

    func refresh(_ kind: ProviderKind) async {
        statuses[kind] = .checking
        switch kind {
        case .apple:
            let availability = SystemLanguageModel.default.availability
            if case .available = availability {
                statuses[kind] = .ready("Ready on this Mac")
            } else {
                statuses[kind] = .problem(AppleProvider.availabilityMessage(availability))
            }

        case .lmStudio:
            do {
                let models = try await OpenAICompatibleProvider.listModels(baseURL: settings.lmStudioURL)
                lmStudioModels = models
                if models.isEmpty {
                    statuses[kind] = .problem("LM Studio is running but has no chat model. Download one in LM Studio.")
                } else {
                    if !models.contains(settings.lmStudioModel) { settings.lmStudioModel = models[0] }
                    statuses[kind] = .ready(models.count == 1 ? "1 model available" : "\(models.count) models available")
                }
            } catch {
                lmStudioModels = []
                statuses[kind] = .problem("LM Studio's server is not running. Start it in LM Studio, or run lms server start.")
            }

        case .ollama:
            do {
                let models = try await OllamaProvider.listModels(baseURL: settings.ollamaURL)
                ollamaModels = models
                if models.isEmpty {
                    statuses[kind] = .problem("Ollama is running but has no models. Pull one with ollama pull.")
                } else {
                    if !models.contains(settings.ollamaModel) { settings.ollamaModel = models[0] }
                    statuses[kind] = .ready(models.count == 1 ? "1 model available" : "\(models.count) models available")
                }
            } catch {
                ollamaModels = []
                statuses[kind] = .problem("Ollama is not running, or is not installed.")
            }

        case .claudeCode:
            let override = settings.claudePath
            let location = await Task.detached { ShellEnvironment.locate("claude", override: override) }.value
            claudeLocation = location
            guard let location else {
                statuses[kind] = .problem("Claude Code is not installed, or could not be found.")
                return
            }
            let result = await CLIRunner(executable: location, arguments: ["auth", "status"], input: "").collect()
            if let data = result.output.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let loggedIn = obj["loggedIn"] as? Bool {
                statuses[kind] = loggedIn ? .ready("Signed in") : .problem("Not signed in. Run claude in Terminal and sign in.")
            } else {
                statuses[kind] = result.status == 0 ? .ready("Installed") : .problem("Could not check the Claude Code sign-in.")
            }

        case .codex:
            let override = settings.codexPath
            let location = await Task.detached { ShellEnvironment.locate("codex", override: override) }.value
            codexLocation = location
            guard let location else {
                statuses[kind] = .problem("Codex is not installed, or could not be found.")
                return
            }
            let result = await CLIRunner(executable: location, arguments: ["login", "status"], input: "").collect()
            let lower = result.output.lowercased()
            if result.status == 0 && !lower.contains("not logged") {
                statuses[kind] = .ready("Signed in")
            } else {
                statuses[kind] = .problem("Not signed in. Run codex login in Terminal.")
            }
        }
    }
}
