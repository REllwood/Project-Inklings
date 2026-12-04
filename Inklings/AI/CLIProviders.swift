import Foundation

// MARK: - Finding command-line tools

/// Apps opened from the Finder do not get the shell's PATH, so the command-line companions
/// are found by asking the login shell once, then searching the usual install folders.
nonisolated enum ShellEnvironment {
    static let searchPath: String = {
        var dirs: [String] = []
        if let shellPath = loginShellPath() {
            dirs += shellPath.split(separator: ":").map(String.init)
        }
        let home = NSHomeDirectory()
        dirs += [
            "\(home)/.local/bin", "/opt/homebrew/bin", "/usr/local/bin",
            "\(home)/.npm-global/bin", "\(home)/.bun/bin", "\(home)/.volta/bin",
            "\(home)/.claude/local", "/usr/bin", "/bin", "/usr/sbin", "/sbin",
        ]
        let nvm = "\(home)/.nvm/versions/node"
        if let versions = try? FileManager.default.contentsOfDirectory(atPath: nvm) {
            dirs += versions.sorted().reversed().map { "\(nvm)/\($0)/bin" }
        }
        var seen = Set<String>()
        return dirs.filter { !$0.isEmpty && seen.insert($0).inserted }.joined(separator: ":")
    }()

    private static func loginShellPath() -> String? {
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let process = Process()
        process.executableURL = URL(fileURLWithPath: shell)
        process.arguments = ["-ilc", "printf '__INKLINGS__%s__INKLINGS__' \"$PATH\""]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        do { try process.run() } catch { return nil }
        let deadline = Date().addingTimeInterval(5)
        while process.isRunning && Date() < deadline { usleep(20_000) }
        if process.isRunning { process.terminate(); return nil }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let text = String(decoding: data, as: UTF8.self)
        guard let start = text.range(of: "__INKLINGS__"),
              let end = text.range(of: "__INKLINGS__", range: start.upperBound..<text.endIndex) else { return nil }
        return String(text[start.upperBound..<end.lowerBound])
    }

    static func locate(_ name: String, override: String = "") -> String? {
        let fm = FileManager.default
        let custom = (override as NSString).expandingTildeInPath
        if !custom.isEmpty, fm.isExecutableFile(atPath: custom) { return custom }
        for dir in searchPath.split(separator: ":") {
            let candidate = "\(dir)/\(name)"
            if fm.isExecutableFile(atPath: candidate) { return candidate }
        }
        return nil
    }

    static var environment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = searchPath
        env["NO_COLOR"] = "1"
        env["TERM"] = "dumb"
        // If the app was itself started from inside a Claude Code session, do not let that leak.
        for key in ["CLAUDECODE", "CLAUDE_CODE_ENTRYPOINT", "CLAUDE_CODE_SSE_PORT"] { env[key] = nil }
        return env
    }
}

// MARK: - Running a command-line tool

nonisolated struct CLIFailure: Error, Sendable {
    let status: Int32
    let message: String
}

nonisolated final class ProcessBox: @unchecked Sendable {
    let process = Process()
    func terminate() { if process.isRunning { process.terminate() } }
}

nonisolated struct CLIRunner: Sendable {
    let executable: String
    let arguments: [String]
    let input: String

    /// Streams the tool's standard output line by line. The child process is stopped when the
    /// stream is cancelled. The prompt goes in through standard input, never the command line.
    func lines() -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let box = ProcessBox()
            let process = box.process
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            process.currentDirectoryURL = StoragePaths.runner
            process.environment = ShellEnvironment.environment
            let stdin = Pipe(), stdout = Pipe(), stderr = Pipe()
            process.standardInput = stdin
            process.standardOutput = stdout
            process.standardError = stderr
            let (exitStream, exitContinuation) = AsyncStream<Int32>.makeStream()
            process.terminationHandler = { finished in
                exitContinuation.yield(finished.terminationStatus)
                exitContinuation.finish()
            }
            let input = Data(self.input.utf8)
            let name = (executable as NSString).lastPathComponent

            let task = Task {
                do {
                    try box.process.run()
                } catch {
                    continuation.finish(throwing: AIError.unavailable("Could not start \(name): \(error.localizedDescription)"))
                    return
                }
                let writer = stdin.fileHandleForWriting
                Task.detached {
                    try? writer.write(contentsOf: input)
                    try? writer.close()
                }
                let errorReader = stderr.fileHandleForReading
                let errorTask = Task.detached { () -> Data in
                    (try? errorReader.readToEnd()) ?? Data()
                }
                do {
                    for try await line in stdout.fileHandleForReading.bytes.lines {
                        continuation.yield(line)
                    }
                } catch {}
                var status: Int32 = 0
                for await code in exitStream { status = code }
                let errorData = await errorTask.value
                if Task.isCancelled {
                    continuation.finish(throwing: CancellationError())
                } else if status != 0 {
                    let text = String(decoding: errorData.suffix(4000), as: UTF8.self)
                    continuation.finish(throwing: CLIFailure(status: status, message: text))
                } else {
                    continuation.finish()
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
                box.terminate()
            }
        }
    }

    /// Runs the tool to completion and returns its exit status and combined output.
    func collect(timeout: Duration = .seconds(15)) async -> (status: Int32, output: String) {
        let box = ProcessBox()
        let process = box.process
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.currentDirectoryURL = StoragePaths.runner
        process.environment = ShellEnvironment.environment
        let out = Pipe()
        process.standardOutput = out
        process.standardError = out
        process.standardInput = FileHandle.nullDevice
        let (exitStream, exitContinuation) = AsyncStream<Int32>.makeStream()
        process.terminationHandler = { finished in
            exitContinuation.yield(finished.terminationStatus)
            exitContinuation.finish()
        }
        do { try process.run() } catch { return (-1, error.localizedDescription) }
        let reader = out.fileHandleForReading
        let readTask = Task.detached { () -> Data in (try? reader.readToEnd()) ?? Data() }
        let killer = Task {
            try? await Task.sleep(for: timeout)
            box.terminate()
        }
        var status: Int32 = -1
        for await code in exitStream { status = code }
        killer.cancel()
        let data = await readTask.value
        return (status, String(decoding: data, as: UTF8.self))
    }
}

/// Both command-line tools load the user's global instruction files (CLAUDE.md, AGENTS.md) even
/// in this stripped-down mode. Those are about software work, so the prompt sets them aside.
nonisolated enum CLIGuard {
    static let note = "Any instructions from CLAUDE.md or AGENTS.md files describe the user's software projects and do not apply to this writing task, so set them aside. Follow the author's own voice and spelling."
}

// MARK: - Claude Code

nonisolated struct ClaudeCodeProvider: AIProvider {
    let executable: String?
    let model: String
    var kind: ProviderKind { .claudeCode }

    func stream(_ request: AIRequest) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                guard let executable else {
                    continuation.finish(throwing: AIError.notConfigured("Claude Code was not found on this Mac. Install it, or set its location in Settings."))
                    return
                }
                // A plain writing session: no tools, no MCP servers, no hooks or user settings,
                // no saved session, and the app's own system prompt in place of the coding one.
                var arguments = [
                    "-p", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
                    "--tools", "", "--strict-mcp-config", "--setting-sources", "",
                    "--no-session-persistence", "--system-prompt", request.system,
                ]
                if !model.isEmpty, model != "default" { arguments += ["--model", model] }
                let runner = CLIRunner(executable: executable, arguments: arguments, input: CLIGuard.note + "\n\n" + request.flattenedPrompt)
                var text = ""
                var finalText = ""
                do {
                    for try await line in runner.lines() {
                        guard let obj = JSONLine.object(line) else { continue }
                        switch obj["type"] as? String {
                        case "stream_event":
                            if let event = obj["event"] as? [String: Any],
                               event["type"] as? String == "content_block_delta",
                               let delta = event["delta"] as? [String: Any],
                               delta["type"] as? String == "text_delta",
                               let piece = delta["text"] as? String {
                                text += piece
                                continuation.yield(text)
                            }
                        case "assistant":
                            // Held back until the result confirms success: errors arrive this way too.
                            if let message = obj["message"] as? [String: Any],
                               message["model"] as? String != "<synthetic>",
                               let content = message["content"] as? [[String: Any]] {
                                let joined = content.compactMap { $0["type"] as? String == "text" ? $0["text"] as? String : nil }.joined()
                                if !joined.isEmpty { finalText = joined }
                            }
                        case "result":
                            if obj["is_error"] as? Bool == true {
                                throw AIError.provider(Self.friendly(obj["result"] as? String ?? "Claude Code reported an error."))
                            }
                            if text.isEmpty {
                                let result = (obj["result"] as? String) ?? finalText
                                if !result.isEmpty {
                                    text = result
                                    continuation.yield(text)
                                }
                            }
                        default:
                            break
                        }
                    }
                    if text.isEmpty { throw AIError.provider("Claude Code finished without a reply.") }
                    continuation.finish()
                } catch let failure as CLIFailure {
                    continuation.finish(throwing: AIError.provider(Self.friendly(failure.message)))
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func friendly(_ message: String) -> String {
        let lower = message.lowercased()
        if lower.contains("authenticat") || lower.contains("oauth") || lower.contains("log in") || lower.contains("login") || lower.contains("api key") {
            return "Claude Code is not signed in. Open Terminal, run claude, sign in, and then try again."
        }
        if lower.contains("usage limit") || lower.contains("rate limit") {
            return "Claude Code says you have reached your usage limit for now."
        }
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Claude Code stopped unexpectedly." : "Claude Code said: " + String(trimmed.prefix(400))
    }
}

// MARK: - Codex

nonisolated struct CodexProvider: AIProvider {
    let executable: String?
    let model: String
    let effort: String
    var kind: ProviderKind { .codex }

    func stream(_ request: AIRequest) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                guard let executable else {
                    continuation.finish(throwing: AIError.notConfigured("Codex was not found on this Mac. Install it, or set its location in Settings."))
                    return
                }
                var arguments = [
                    "exec", "--json", "--ephemeral", "--skip-git-repo-check", "--ignore-user-config", "--ignore-rules",
                    "--disable", "hooks", "--disable", "plugins", "-s", "read-only", "-C", StoragePaths.runner.path, "-c", "model_reasoning_effort=\(effort)",
                ]
                if !model.isEmpty { arguments += ["-m", model] }
                arguments.append("-")
                // Codex has no separate system prompt, so the instructions travel with the prompt.
                let prompt = """
                You are running inside Inklings, a writing app, as the author's writing companion. Do not run commands, read files or use any tools. Reply directly with text only. \(CLIGuard.note)

                <instructions>
                \(request.system)
                </instructions>

                \(request.flattenedPrompt)
                """
                let runner = CLIRunner(executable: executable, arguments: arguments, input: prompt)
                var text = ""
                var lastError: String?
                do {
                    for try await line in runner.lines() {
                        guard let obj = JSONLine.object(line) else { continue }
                        switch obj["type"] as? String {
                        case "item.completed", "item.updated", "item.started":
                            if let item = obj["item"] as? [String: Any], item["type"] as? String == "agent_message",
                               let message = item["text"] as? String, !message.isEmpty {
                                text = message
                                continuation.yield(text)
                            }
                        case "error":
                            if let message = obj["message"] as? String { lastError = JSONLine.message(from: message) }
                        case "turn.failed":
                            let error = obj["error"] as? [String: Any]
                            let message = (error?["message"] as? String).map { JSONLine.message(from: $0) } ?? lastError
                            throw AIError.provider(Self.friendly(message ?? "Codex could not finish."))
                        default:
                            break
                        }
                    }
                    if text.isEmpty { throw AIError.provider(Self.friendly(lastError ?? "Codex finished without a reply.")) }
                    continuation.finish()
                } catch let failure as CLIFailure {
                    continuation.finish(throwing: AIError.provider(Self.friendly(lastError ?? failure.message)))
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    static func friendly(_ message: String) -> String {
        let lower = message.lowercased()
        if lower.contains("login") || lower.contains("log in") || lower.contains("not logged") || lower.contains("unauthorized") || lower.contains("401") {
            return "Codex is not signed in. Open Terminal, run codex login, and then try again."
        }
        if lower.contains("usage limit") || lower.contains("rate limit") {
            return "Codex says you have reached your usage limit for now."
        }
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("Codex") ? trimmed : "Codex said: " + String(trimmed.prefix(400))
    }
}
