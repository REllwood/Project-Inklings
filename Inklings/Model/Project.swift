import Foundation

// MARK: - Project kind

nonisolated enum ProjectKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case novel
    case shortStory
    case nonfiction
    case speech
    case essay

    var id: String { rawValue }

    var title: String {
        switch self {
        case .novel: "Novel"
        case .shortStory: "Short story"
        case .nonfiction: "Non-fiction book"
        case .speech: "Speech"
        case .essay: "Essay or article"
        }
    }

    var icon: String {
        switch self {
        case .novel: "book.closed"
        case .shortStory: "text.book.closed"
        case .nonfiction: "books.vertical"
        case .speech: "music.microphone"
        case .essay: "doc.richtext"
        }
    }

    var blurb: String {
        switch self {
        case .novel: "Chapters, characters and a story bible that keeps it all straight."
        case .shortStory: "A tight draft with room for scenes and notes."
        case .nonfiction: "Chapters built around a clear argument, with research notes."
        case .speech: "Written to be heard, with speaking time and delivery help."
        case .essay: "A focused piece with a strong through-line."
        }
    }

    /// What one manuscript section is called.
    var sectionNoun: String {
        switch self {
        case .novel, .nonfiction: "Chapter"
        case .shortStory: "Scene"
        case .speech, .essay: "Section"
        }
    }

    var manuscriptTitle: String {
        switch self {
        case .speech: "Speech"
        case .essay: "Draft"
        default: "Manuscript"
        }
    }

    var bibleTitle: String {
        switch self {
        case .novel, .shortStory: "Story Bible"
        case .nonfiction, .essay: "Research"
        case .speech: "Notes"
        }
    }

    var isFiction: Bool { self == .novel || self == .shortStory }
    var isSpoken: Bool { self == .speech }

    var defaultWordGoal: Int {
        switch self {
        case .novel: 80_000
        case .shortStory: 6_000
        case .nonfiction: 60_000
        case .speech: 1_200
        case .essay: 2_500
        }
    }

    var defaultDailyGoal: Int {
        switch self {
        case .novel, .nonfiction: 1_000
        case .shortStory: 500
        case .speech, .essay: 300
        }
    }

    var defaultSections: [String] {
        switch self {
        case .novel: ["Chapter One"]
        case .shortStory: ["Opening"]
        case .nonfiction: ["Introduction", "Chapter One"]
        case .speech: ["Opening", "Main message", "Close"]
        case .essay: ["Introduction", "Argument", "Conclusion"]
        }
    }

    var defaultIndent: Bool { isFiction }

    var bibleKinds: [BibleKind] {
        switch self {
        case .novel, .shortStory: [.person, .place, .thing, .lore, .event, .note]
        case .nonfiction, .essay: [.person, .place, .source, .event, .note]
        case .speech: [.person, .source, .event, .note]
        }
    }
}

// MARK: - Sections

nonisolated enum SectionStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case idea, drafting, revising, done

    var id: String { rawValue }

    var title: String {
        switch self {
        case .idea: "Idea"
        case .drafting: "Drafting"
        case .revising: "Revising"
        case .done: "Done"
        }
    }
}

nonisolated struct ManuscriptSection: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var title: String
    var summary: String = ""
    /// Word count of the section when its summary was last written, to spot stale summaries.
    var summaryWords: Int = 0
    var status: SectionStatus = .drafting

    init(title: String) { self.title = title }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        summaryWords = try c.decodeIfPresent(Int.self, forKey: .summaryWords) ?? 0
        status = try c.decodeIfPresent(SectionStatus.self, forKey: .status) ?? .drafting
    }
}

// MARK: - Story bible

nonisolated enum BibleKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case person, place, thing, lore, event, source, note

    var id: String { rawValue }

    func title(fiction: Bool) -> String {
        switch self {
        case .person: fiction ? "Character" : "Person"
        case .place: "Place"
        case .thing: "Object"
        case .lore: "Lore"
        case .event: fiction ? "Event" : "Story"
        case .source: "Source"
        case .note: "Note"
        }
    }

    func pluralTitle(fiction: Bool) -> String {
        switch self {
        case .person: fiction ? "Characters" : "People"
        case .place: "Places"
        case .thing: "Objects"
        case .lore: "Lore"
        case .event: fiction ? "Events" : "Stories"
        case .source: "Sources"
        case .note: "Notes"
        }
    }

    var icon: String {
        switch self {
        case .person: "person.fill"
        case .place: "mappin.and.ellipse"
        case .thing: "key.fill"
        case .lore: "scroll.fill"
        case .event: "calendar"
        case .source: "quote.opening"
        case .note: "note.text"
        }
    }

    /// Maps a loose label from a model reply onto a kind.
    static func guess(_ label: String) -> BibleKind {
        let l = label.lowercased()
        if l.contains("character") || l.contains("person") || l.contains("people") { return .person }
        if l.contains("place") || l.contains("location") || l.contains("setting") { return .place }
        if l.contains("object") || l.contains("item") || l.contains("thing") { return .thing }
        if l.contains("lore") || l.contains("world") || l.contains("rule") { return .lore }
        if l.contains("event") || l.contains("story") || l.contains("anecdote") { return .event }
        if l.contains("source") || l.contains("fact") || l.contains("reference") { return .source }
        return .note
    }
}

nonisolated struct BibleEntry: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var kind: BibleKind
    var name: String
    var details: String = ""

    init(kind: BibleKind, name: String, details: String = "") {
        self.kind = kind
        self.name = name
        self.details = details
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        kind = try c.decodeIfPresent(BibleKind.self, forKey: .kind) ?? .note
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        details = try c.decodeIfPresent(String.self, forKey: .details) ?? ""
    }
}

// MARK: - Covers

nonisolated enum CoverStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case ember, midnight, forest, ocean, plum, sand, rose, slate

    var id: String { rawValue }

    /// Top and bottom gradient colours, as hex.
    var colors: (UInt32, UInt32) {
        switch self {
        case .ember: (0xC8693F, 0x7A2E22)
        case .midnight: (0x2B3157, 0x0F1226)
        case .forest: (0x3F6B4F, 0x15301F)
        case .ocean: (0x2F7A8C, 0x123A52)
        case .plum: (0x7B4A7E, 0x2D1636)
        case .sand: (0xE3CFA6, 0xB48A5A)
        case .rose: (0xD98A8F, 0x8E3F55)
        case .slate: (0x6F7882, 0x2E343B)
        }
    }

    var isLight: Bool { self == .sand }
}

// MARK: - Project

nonisolated struct Project: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var title: String
    var subtitle: String = ""
    var author: String = ""
    var kind: ProjectKind
    var genre: String = ""
    /// Logline, thesis or key message, depending on the kind.
    var premise: String = ""
    var audience: String = ""
    var occasion: String = ""
    var targetMinutes: Int = 0
    var wordGoal: Int
    var dailyGoal: Int
    var indentParagraphs: Bool
    var cover: CoverStyle = .ember
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    var sections: [ManuscriptSection]
    var bible: [BibleEntry] = []
    /// Total words at the start of each day, keyed by yyyy-MM-dd.
    var dayStarts: [String: Int] = [:]
    /// Words written on each day, keyed by yyyy-MM-dd.
    var dayWritten: [String: Int] = [:]
    var cachedWordCount: Int = 0
    var lastSection: UUID?

    init(title: String, kind: ProjectKind) {
        self.title = title
        self.kind = kind
        self.wordGoal = kind.defaultWordGoal
        self.dailyGoal = kind.defaultDailyGoal
        self.indentParagraphs = kind.defaultIndent
        self.sections = kind.defaultSections.map { ManuscriptSection(title: $0) }
        if kind == .speech { targetMinutes = 8 }
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Untitled"
        subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        author = try c.decodeIfPresent(String.self, forKey: .author) ?? ""
        kind = try c.decodeIfPresent(ProjectKind.self, forKey: .kind) ?? .novel
        genre = try c.decodeIfPresent(String.self, forKey: .genre) ?? ""
        premise = try c.decodeIfPresent(String.self, forKey: .premise) ?? ""
        audience = try c.decodeIfPresent(String.self, forKey: .audience) ?? ""
        occasion = try c.decodeIfPresent(String.self, forKey: .occasion) ?? ""
        targetMinutes = try c.decodeIfPresent(Int.self, forKey: .targetMinutes) ?? 0
        wordGoal = try c.decodeIfPresent(Int.self, forKey: .wordGoal) ?? kind.defaultWordGoal
        dailyGoal = try c.decodeIfPresent(Int.self, forKey: .dailyGoal) ?? kind.defaultDailyGoal
        indentParagraphs = try c.decodeIfPresent(Bool.self, forKey: .indentParagraphs) ?? kind.defaultIndent
        cover = try c.decodeIfPresent(CoverStyle.self, forKey: .cover) ?? .ember
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        sections = try c.decodeIfPresent([ManuscriptSection].self, forKey: .sections) ?? []
        bible = try c.decodeIfPresent([BibleEntry].self, forKey: .bible) ?? []
        dayStarts = try c.decodeIfPresent([String: Int].self, forKey: .dayStarts) ?? [:]
        dayWritten = try c.decodeIfPresent([String: Int].self, forKey: .dayWritten) ?? [:]
        cachedWordCount = try c.decodeIfPresent(Int.self, forKey: .cachedWordCount) ?? 0
        lastSection = try c.decodeIfPresent(UUID.self, forKey: .lastSection)
    }

    var displayTitle: String { title.trimmingCharacters(in: .whitespaces).isEmpty ? "Untitled" : title }

    var wordsToday: Int { dayWritten[DayKey.today] ?? 0 }

    /// Consecutive days, ending today or yesterday, with at least one word written.
    var streak: Int {
        var count = 0
        var day = Date()
        if (dayWritten[DayKey.key(for: day)] ?? 0) == 0 {
            day = Calendar.current.date(byAdding: .day, value: -1, to: day) ?? day
        }
        while (dayWritten[DayKey.key(for: day)] ?? 0) > 0 {
            count += 1
            guard let previous = Calendar.current.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }
}

// MARK: - Chat history

nonisolated enum ChatRole: String, Codable, Sendable { case user, assistant }

nonisolated struct ChatMessage: Codable, Identifiable, Hashable, Sendable {
    var id: UUID = UUID()
    var role: ChatRole
    var text: String
    var date: Date = Date()
    /// Name of the character speaking, when the author is interviewing one.
    var persona: String?

    init(role: ChatRole, text: String, persona: String? = nil) {
        self.role = role
        self.text = text
        self.persona = persona
    }
}

// MARK: - Helpers

nonisolated enum DayKey {
    static func key(for date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static var today: String { key(for: Date()) }
}

nonisolated enum WordCounter {
    /// Counts words quickly: a word is a run of letters or digits, with apostrophes allowed inside it.
    static func count(_ text: String) -> Int {
        var count = 0
        var inWord = false
        for scalar in text.unicodeScalars {
            let isWordCharacter = CharacterSet.alphanumerics.contains(scalar)
                || (inWord && (scalar == "'" || scalar == "\u{2019}" || scalar == "-"))
            if isWordCharacter {
                if !inWord { count += 1 }
                inWord = true
            } else {
                inWord = false
            }
        }
        return count
    }

    static func speakingTime(words: Int) -> String {
        formatMinutes(Double(words) / 130.0)
    }

    static func readingTime(words: Int) -> String {
        formatMinutes(Double(words) / 250.0)
    }

    static func formatMinutes(_ minutes: Double) -> String {
        if minutes < 1 { return "under a minute" }
        let total = Int(minutes.rounded())
        if total < 60 { return "\(total) min" }
        let hours = total / 60
        let rest = total % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}
