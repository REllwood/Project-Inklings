import Foundation
import Observation

enum CompanionTab: String, CaseIterable, Identifiable {
    case chat, write, ideas, review, unstick
    var id: String { rawValue }

    var title: String {
        switch self {
        case .chat: "Chat"
        case .write: "Write"
        case .ideas: "Ideas"
        case .review: "Review"
        case .unstick: "Unstick"
        }
    }

    var icon: String {
        switch self {
        case .chat: "bubble.left.and.text.bubble.right"
        case .write: "pencil.and.scribble"
        case .ideas: "lightbulb"
        case .review: "checklist"
        case .unstick: "lifepreserver"
        }
    }
}

/// One card parsed from a reply: an idea, an issue found in review, or an option.
struct CompanionCard: Identifiable, Hashable {
    var id: String
    var title: String
    var body: String
    var severity: String?
    var location: String?
    var quote: String?
    var fix: String?
    var type: String?
}

enum CardParser {
    /// Splits a reply on "###" headings, reading labelled lines such as Severity and Quote.
    /// Falls back to numbered items, and then to the whole reply as one card.
    static func parse(_ text: String, prefix: String) -> [CompanionCard] {
        var cards: [CompanionCard] = []
        var current: CompanionCard?
        var bodyLines: [String] = []

        func flush() {
            guard var card = current else { return }
            card.body = bodyLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            cards.append(card)
            current = nil
            bodyLines = []
        }

        for rawLine in text.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#") {
                let title = line.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
                if !title.isEmpty {
                    flush()
                    current = CompanionCard(id: "\(prefix)-\(cards.count)", title: clean(title), body: "")
                    continue
                }
            }
            guard current != nil else { continue }
            if let (key, value) = labelled(line) {
                switch key {
                case "severity", "priority": current?.severity = value.lowercased(); continue
                case "where", "location", "section", "chapter": current?.location = value; continue
                case "quote": current?.quote = value.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”")); continue
                case "fix", "suggestion": current?.fix = value; continue
                case "type", "kind": current?.type = value; continue
                default: break
                }
            }
            bodyLines.append(rawLine)
        }
        flush()

        if cards.isEmpty {
            cards = numberedItems(text, prefix: prefix)
        }
        return cards
    }

    private static func labelled(_ line: String) -> (String, String)? {
        let stripped = line.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "*", with: "")
        guard let colon = stripped.firstIndex(of: ":") else { return nil }
        let key = stripped[..<colon].trimmingCharacters(in: CharacterSet(charactersIn: " -•")).lowercased()
        guard ["severity", "priority", "where", "location", "section", "chapter", "quote", "fix", "suggestion", "type", "kind"].contains(key) else { return nil }
        let value = stripped[stripped.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return value.isEmpty ? nil : (key, value)
    }

    private static func numberedItems(_ text: String, prefix: String) -> [CompanionCard] {
        var cards: [CompanionCard] = []
        let pattern = try! NSRegularExpression(pattern: #"^\s*\d+[\.\)]\s+(.+)$"#, options: [.anchorsMatchLines])
        let ns = text as NSString
        let matches = pattern.matches(in: text, range: NSRange(location: 0, length: ns.length))
        for (index, match) in matches.enumerated() {
            let line = ns.substring(with: match.range(at: 1))
            let end = index + 1 < matches.count ? matches[index + 1].range.location : ns.length
            let restStart = NSMaxRange(match.range)
            let rest = restStart < end ? ns.substring(with: NSRange(location: restStart, length: end - restStart)) : ""
            var title = line
            var body = rest
            if let boldEnd = line.range(of: "**", range: line.index(line.startIndex, offsetBy: min(2, line.count))..<line.endIndex), line.hasPrefix("**") {
                title = String(line[line.index(line.startIndex, offsetBy: 2)..<boldEnd.lowerBound])
                body = String(line[boldEnd.upperBound...]) + rest
            }
            cards.append(CompanionCard(id: "\(prefix)-\(index)", title: clean(title),
                                       body: body.trimmingCharacters(in: CharacterSet(charactersIn: " :-–—\n"))))
        }
        return cards
    }

    static func clean(_ title: String) -> String {
        var title = title.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: CharacterSet(charactersIn: " :*"))
        // Some models number their headings ("1. The Knock") or wrap them in quotation marks.
        if let number = title.range(of: #"^\d+[\.\)]\s+"#, options: .regularExpression) {
            title.removeSubrange(number)
        }
        let quotes = CharacterSet(charactersIn: "\"“”‘’")
        if title.count > 2, let first = title.unicodeScalars.first, let last = title.unicodeScalars.last,
           quotes.contains(first), quotes.contains(last) {
            title = String(title.dropFirst().dropLast())
        }
        return title.trimmingCharacters(in: CharacterSet(charactersIn: " :*"))
    }
}

/// A finished or running reply in one of the panel's feeds.
struct CompanionRun: Identifiable {
    enum Style { case cards, text, proposal }

    let id = UUID()
    var title: String
    var icon: String
    var style: Style
    var text = ""
    var isRunning = true
    var error: String?
    var coverage: String?
    var findsEntries = false
    // For proposals: the passage the reply should replace.
    var sectionID: UUID?
    var range = NSRange(location: 0, length: 0)
    var original = ""
    var applied = false

    var cards: [CompanionCard] { CardParser.parse(text, prefix: id.uuidString) }
}

/// The companion for one project window: chat, page actions, brainstorms, reviews and help
/// with writer's block, all running through whichever provider is chosen in Settings.
@Observable
final class Companion {
    let document: ProjectDocument
    let editor: EditorController
    weak var workspace: Workspace?

    var tab: CompanionTab = .chat

    // Chat
    var draft = ""
    var includePage = true
    var includeNotes = true
    var persona: UUID?
    private(set) var streamingReply: String?
    private(set) var chatError: String?

    // Feeds for the other tabs
    var writeRuns: [CompanionRun] = []
    var ideaRuns: [CompanionRun] = []
    var reviewRuns: [CompanionRun] = []
    var unstickRuns: [CompanionRun] = []
    var ideaFocus = ""
    var reviewScope: ReviewScope = .section
    var customRewrite = ""

    // Continue writing
    private(set) var ghostError: String?
    private(set) var isGhostWriting = false

    // Summaries
    private(set) var summarizing: Set<UUID> = []
    private(set) var summaryError: String?

    private(set) var busyLabel: String?
    private(set) var startedAt: Date?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var finishHandler: ((Result<String, Error>) -> Void)?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var summaryTask: Task<Void, Never>?

    var isBusy: Bool { busyLabel != nil }

    init(document: ProjectDocument, editor: EditorController) {
        self.document = document
        self.editor = editor
        editor.onGhostInterrupted = { [weak self] in
            guard let self, self.isGhostWriting else { return }
            self.stop()
        }
    }

    private var ai: AIService { AIService.shared }
    private var kit: PromptKit { PromptKit(document: document, budget: ai.contextBudget(), settings: ai.settings) }
    var providerName: String { ai.current.title }

    // MARK: Running

    /// Stops whatever is running. Its finish handler still runs, synchronously, as a cancellation,
    /// so partial replies are kept and nothing from the old run can arrive after a new one starts.
    func stop() {
        generation += 1
        task?.cancel()
        task = nil
        busyLabel = nil
        startedAt = nil
        let finish = finishHandler
        finishHandler = nil
        finish?(.failure(CancellationError()))
    }

    private func run(_ request: AIRequest, label: String,
                     onUpdate: @escaping (String) -> Void,
                     onFinish: @escaping (Result<String, Error>) -> Void) {
        stop()
        let provider = ai.makeProvider()
        let current = generation
        finishHandler = onFinish
        busyLabel = label
        startedAt = Date()
        task = Task { [weak self] in
            var latest = ""
            var outcome: Result<String, Error>
            do {
                for try await snapshot in provider.stream(request) {
                    guard let self, self.generation == current else { return }
                    latest = snapshot
                    onUpdate(snapshot)
                }
                outcome = .success(latest)
            } catch {
                outcome = .failure(error)
            }
            guard let self, self.generation == current else { return }
            let finish = self.finishHandler
            self.finishHandler = nil
            self.busyLabel = nil
            self.startedAt = nil
            self.task = nil
            finish?(outcome)
        }
    }

    private static func isCancellation(_ error: Error) -> Bool {
        error is CancellationError || (error as? URLError)?.code == .cancelled
    }

    private static func describe(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }

    // MARK: Editor actions

    func handle(_ action: EditorAction) {
        workspace?.showCompanion = true
        switch action {
        case .continueWriting: continueWriting()
        case .write(let write): perform(write)
        case .ask:
            tab = .chat
            includePage = true
        case .ideas: tab = .ideas
        case .review: tab = .review
        }
    }

    func continueWriting() {
        guard !ai.settings.coachOnly else {
            ghostError = "Coach mode is on, so the companion will not write prose. You can turn it off in Settings."
            return
        }
        guard let snap = editor.snapshot() else { return }
        stop()
        ghostError = nil
        let request = kit.continueRequest(snap)
        let before = snap.textBeforeCursor
        editor.beginGhost()
        isGhostWriting = true
        run(request, label: "Writing on...", onUpdate: { [weak self] text in
            self?.editor.updateGhost(Self.withoutEcho(text, of: before))
        }, onFinish: { [weak self] result in
            guard let self else { return }
            self.isGhostWriting = false
            switch result {
            case .success(let text):
                if Self.withoutEcho(text, of: before).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.editor.rejectGhost()
                    self.ghostError = "The companion did not suggest anything. Try again."
                }
            case .failure(let error):
                if !Self.isCancellation(error) {
                    self.editor.rejectGhost()
                    self.ghostError = Self.describe(error)
                }
            }
        })
    }

    func dismissGhostError() { ghostError = nil }

    /// Some models begin a continuation by repeating the line the page ends on. This holds the
    /// repeat back, including while it is still streaming in, and keeps everything after it.
    static func withoutEcho(_ suggestion: String, of before: String) -> String {
        let lastLine = before.split(whereSeparator: \.isNewline).last
            .map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        guard lastLine.count >= 12 else { return suggestion }
        let body = suggestion.drop { $0.isWhitespace || $0.isNewline }
        if body.isEmpty || lastLine.hasPrefix(body) { return "" }
        if body.hasPrefix(lastLine) { return String(body.dropFirst(lastLine.count)) }
        return suggestion
    }

    func perform(_ action: WriteAction, custom: String? = nil) {
        guard let snap = editor.snapshot(), snap.target.length > 0 else {
            tab = .write
            writeRuns.insert(CompanionRun(title: action.title, icon: action.icon, style: .text, isRunning: false,
                                          error: "Select a passage, or put the cursor in a paragraph, first."), at: 0)
            return
        }
        tab = .write
        let isProse = (action.isProse || custom != nil) && !ai.settings.coachOnly
        var run = CompanionRun(title: custom.map { "Rewrite: \($0)" } ?? action.title, icon: action.icon,
                               style: isProse ? .proposal : .text)
        run.sectionID = snap.sectionID
        run.range = snap.target
        run.original = snap.targetText
        let request = ai.settings.coachOnly && action.isProse
            ? kit.writeRequest(.critique, snap: snap)
            : kit.writeRequest(action, snap: snap, custom: custom)
        start(run, in: \.writeRuns, request: request)
    }

    func applyProposal(_ id: UUID, insertBelow: Bool = false) -> Bool {
        guard let index = writeRuns.firstIndex(where: { $0.id == id }), let section = writeRuns[index].sectionID else { return false }
        let run = writeRuns[index]
        let text = run.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        let apply: () -> Bool = { [editor] in
            insertBelow
                ? editor.insertAfter(run.range, text: text, in: section)
                : editor.replace(run.range, expected: run.original, with: text, in: section)
        }
        if editor.sectionID == section {
            let ok = apply()
            if ok { writeRuns[index].applied = true }
            return ok
        }
        // The passage is in another section: open it, then apply once its page is showing.
        editor.whenShowing(section) { [weak self] in
            if apply() { self?.markApplied(id) }
        }
        workspace?.open(section: section)
        return true
    }

    private func markApplied(_ id: UUID) {
        if let index = writeRuns.firstIndex(where: { $0.id == id }) { writeRuns[index].applied = true }
        if let index = unstickRuns.firstIndex(where: { $0.id == id }) { unstickRuns[index].applied = true }
    }

    // MARK: Ideas, reviews and writer's block

    func brainstorm(_ idea: IdeaKind) {
        tab = .ideas
        let run = CompanionRun(title: idea.title, icon: idea.icon, style: .cards)
        start(run, in: \.ideaRuns, request: kit.ideasRequest(idea, focus: ideaFocus.trimmingCharacters(in: .whitespaces), snap: editor.snapshot()))
    }

    func review(_ check: ReviewCheck) {
        tab = .review
        let snap = editor.snapshot()
        let scope: ReviewScope = snap == nil ? .manuscript : reviewScope
        let (request, coverage) = kit.reviewRequest(check, scope: scope, snap: snap)
        var run = CompanionRun(title: check.title, icon: check.icon, style: .cards)
        run.coverage = coverage
        run.findsEntries = check.findsEntries
        start(run, in: \.reviewRuns, request: request)
    }

    func unstick(_ move: UnstickMove) {
        tab = .unstick
        let snap = editor.snapshot()
        let style: CompanionRun.Style = move.output == .cards ? .cards : .text
        var run = CompanionRun(title: move.title, icon: move.icon, style: style)
        if move.output == .draft, let snap {
            run.style = .proposal
            run.sectionID = snap.sectionID
            run.range = NSRange(location: NSMaxRange(snap.selection), length: 0)
        }
        start(run, in: \.unstickRuns, request: kit.unstickRequest(move, snap: snap))
    }

    func insertDraft(_ id: UUID) {
        guard let index = unstickRuns.firstIndex(where: { $0.id == id }) else { return }
        let run = unstickRuns[index]
        guard let section = run.sectionID else {
            editor.insertAtCursor(run.text.trimmingCharacters(in: .whitespacesAndNewlines))
            unstickRuns[index].applied = true
            return
        }
        editor.whenShowing(section) { [weak self, editor] in
            if !editor.insertAfter(run.range, text: run.text, in: section) {
                editor.insertAtCursor("\n\n" + run.text.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            self?.markApplied(id)
        }
        if editor.sectionID != section { workspace?.open(section: section) }
    }

    private func start(_ newRun: CompanionRun, in feed: ReferenceWritableKeyPath<Companion, [CompanionRun]>, request: AIRequest) {
        self[keyPath: feed].insert(newRun, at: 0)
        let id = newRun.id
        run(request, label: newRun.title, onUpdate: { [weak self] text in
            self?.updateRun(id, in: feed) { $0.text = text }
        }, onFinish: { [weak self] result in
            self?.updateRun(id, in: feed) { run in
                run.isRunning = false
                if case .failure(let error) = result {
                    run.error = Self.isCancellation(error) ? (run.text.isEmpty ? "Stopped." : nil) : Self.describe(error)
                } else if run.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    run.error = "The companion returned an empty reply. Try again."
                }
            }
        })
    }

    private func updateRun(_ id: UUID, in feed: ReferenceWritableKeyPath<Companion, [CompanionRun]>, _ change: (inout CompanionRun) -> Void) {
        guard let index = self[keyPath: feed].firstIndex(where: { $0.id == id }) else { return }
        change(&self[keyPath: feed][index])
    }

    func remove(_ id: UUID) {
        writeRuns.removeAll { $0.id == id }
        ideaRuns.removeAll { $0.id == id }
        reviewRuns.removeAll { $0.id == id }
        unstickRuns.removeAll { $0.id == id }
    }

    func saveCardToNotes(_ card: CompanionCard, asEntry: Bool) {
        let kind: BibleKind = asEntry ? BibleKind.guess(card.type ?? "") : .note
        let details = [card.body, card.fix.map { "Idea: \($0)" }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n\n")
        document.addEntry(kind: kind, name: card.title, details: details)
    }

    func discuss(_ card: CompanionCard) {
        tab = .chat
        var text = "Let us talk about this: \(card.title)."
        if !card.body.isEmpty { text += " \(card.body)" }
        draft = text
    }

    /// Opens the section a review card points to and highlights the quote.
    func show(_ card: CompanionCard) {
        guard let workspace else { return }
        let section = resolveSection(card.location) ?? editor.sectionID
        guard let section else { return }
        if editor.sectionID == section {
            if let quote = card.quote { _ = editor.reveal(quote: quote) }
        } else {
            editor.pendingReveal = card.quote.map { (section, $0) }
            workspace.open(section: section)
        }
    }

    func resolveSection(_ location: String?) -> UUID? {
        guard let location = location?.lowercased(), !location.isEmpty else { return nil }
        let sections = document.project.sections
        if let match = sections.first(where: { !$0.title.isEmpty && location.contains($0.title.lowercased()) }) {
            return match.id
        }
        let digits = location.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
        if let number = digits.first, number >= 1, number <= sections.count { return sections[number - 1].id }
        return nil
    }

    // MARK: Chat

    func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draft = ""
        chatError = nil
        let personaEntry = persona.flatMap { document.entry($0) }
        document.chat.append(ChatMessage(role: .user, text: text))
        let history = Array(document.chat.suffix(24))
        let request = kit.chatRequest(history: history, snap: editor.snapshot(), includePage: includePage,
                                      includeNotes: includeNotes, persona: personaEntry)
        streamingReply = ""
        run(request, label: "Thinking...", onUpdate: { [weak self] text in
            self?.streamingReply = text
        }, onFinish: { [weak self] result in
            guard let self else { return }
            let partial = self.streamingReply ?? ""
            self.streamingReply = nil
            switch result {
            case .success(let reply):
                let final = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                if final.isEmpty { self.chatError = "The companion returned an empty reply. Try again." }
                else { self.document.chat.append(ChatMessage(role: .assistant, text: final, persona: personaEntry?.name)) }
            case .failure(let error):
                // Keep whatever arrived before a stop or an error, so nothing the author saw vanishes.
                let kept = partial.trimmingCharacters(in: .whitespacesAndNewlines)
                if !kept.isEmpty { self.document.chat.append(ChatMessage(role: .assistant, text: kept, persona: personaEntry?.name)) }
                if !Self.isCancellation(error) { self.chatError = Self.describe(error) }
            }
        })
    }

    func ask(_ prompt: String) {
        tab = .chat
        draft = prompt
        send()
    }

    func startInterview(_ entryID: UUID) {
        persona = entryID
        tab = .chat
        if let name = document.entry(entryID)?.name {
            draft = "Hello, \(name). Tell me about yourself, in your own words."
        }
    }

    func endInterview() { persona = nil }

    func clearChat() {
        stop()
        document.chat.removeAll()
        chatError = nil
        persona = nil
    }

    func dismissChatError() { chatError = nil }

    // MARK: Summaries

    func summarize(_ ids: [UUID]) {
        guard summaryTask == nil else { return }
        summaryError = nil
        let queue = ids.filter { document.words(in: $0) > 30 }
        guard !queue.isEmpty else { return }
        summarizing = Set(queue)
        let provider = ai.makeProvider()
        let kit = self.kit
        summaryTask = Task { [weak self] in
            for id in queue {
                guard let self, !Task.isCancelled else { break }
                var text = ""
                do {
                    for try await snapshot in provider.stream(kit.summaryRequest(for: id)) { text = snapshot }
                    let summary = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !summary.isEmpty {
                        let words = self.document.words(in: id)
                        self.document.updateSection(id) { $0.summary = summary; $0.summaryWords = words }
                    }
                } catch {
                    if !Self.isCancellation(error) { self.summaryError = Self.describe(error) }
                    self.summarizing.removeAll()
                    break
                }
                self.summarizing.remove(id)
            }
            self?.summarizing.removeAll()
            self?.summaryTask = nil
        }
    }

    func stopSummaries() {
        summaryTask?.cancel()
        summaryTask = nil
        summarizing.removeAll()
    }
}
