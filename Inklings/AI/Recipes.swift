import Foundation

// MARK: - Actions on the page

enum WriteAction: String, CaseIterable, Identifiable {
    case rewrite, expand, tighten, showNotTell, senses, dialogue, grammar
    case punchier, spoken, story, rhythm, shorten
    case critique

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rewrite: "Rewrite"
        case .expand: "Expand"
        case .tighten: "Tighten"
        case .showNotTell: "Show, not tell"
        case .senses: "Add the senses"
        case .dialogue: "Sharpen dialogue"
        case .grammar: "Fix grammar"
        case .punchier: "Make it punchier"
        case .spoken: "Make it sound spoken"
        case .story: "Add a story"
        case .rhythm: "Add rhythm"
        case .shorten: "Shorten"
        case .critique: "How could this be stronger?"
        }
    }

    var icon: String {
        switch self {
        case .rewrite: "arrow.triangle.2.circlepath"
        case .expand: "arrow.up.left.and.arrow.down.right"
        case .tighten: "scissors"
        case .showNotTell: "eye"
        case .senses: "nose"
        case .dialogue: "quote.bubble"
        case .grammar: "checkmark.seal"
        case .punchier: "bolt"
        case .spoken: "waveform"
        case .story: "book"
        case .rhythm: "metronome"
        case .shorten: "minus.circle"
        case .critique: "magnifyingglass"
        }
    }

    var isProse: Bool { self != .critique }

    var instruction: String {
        switch self {
        case .rewrite: "Rewrite the passage so it reads better, keeping its meaning, events, voice and point of view."
        case .expand: "Expand the passage to roughly twice its length with richer detail, texture and interiority. Keep every event and the author's voice."
        case .tighten: "Tighten the passage by about a third. Cut repetition, filler and weak words, but keep the meaning, the voice and the best lines."
        case .showNotTell: "Rewrite the passage to show rather than tell: turn stated emotions and summaries into action, gesture, dialogue and concrete detail."
        case .senses: "Rewrite the passage to weave in sensory detail, such as sound, smell, texture, temperature and light, without slowing it down."
        case .dialogue: "Sharpen the dialogue in the passage. Make each voice distinct, cut on-the-nose lines, add subtext, and keep the beats that matter."
        case .grammar: "Correct spelling, grammar and punctuation only. Change nothing else, and keep the author's style, dialect and dialogue exactly."
        case .punchier: "Make the passage punchier: shorter sentences, stronger verbs and a line that lands at the end."
        case .spoken: "Rewrite the passage so it sounds natural spoken aloud: plain words, sentences that are easy to say in one breath, and a conversational tone."
        case .story: "Rework the passage around a short, vivid story or example that makes the point land. Mark anything you invent in square brackets so the author can swap in a real story."
        case .rhythm: "Rewrite the passage with stronger rhetorical rhythm, using devices such as the rule of three, contrast and repetition, without sounding forced."
        case .shorten: "Shorten the passage by about half while keeping its message and its best line."
        case .critique: "Give focused feedback on the passage: what works, what does not, and two or three specific ways to make it stronger. Quote the words you mean. Do not rewrite the whole passage."
        }
    }

    var temperature: Double {
        switch self {
        case .grammar: 0.15
        case .tighten, .shorten, .critique: 0.45
        default: 0.75
        }
    }

    static func panelActions(for kind: ProjectKind) -> [WriteAction] {
        switch kind {
        case .speech: [.rewrite, .punchier, .spoken, .story, .rhythm, .shorten, .expand, .grammar]
        case .nonfiction, .essay: [.rewrite, .tighten, .expand, .story, .punchier, .grammar]
        case .novel, .shortStory: [.rewrite, .expand, .tighten, .showNotTell, .senses, .dialogue, .grammar]
        }
    }

    static func menuActions(for kind: ProjectKind, coachOnly: Bool) -> [WriteAction] {
        if coachOnly { return [.critique] }
        return Array(panelActions(for: kind).prefix(5)) + [.critique]
    }

    static let tones = ["darker", "lighter", "more tense", "warmer", "funnier", "more formal", "simpler", "more lyrical"]
}

// MARK: - Brainstorming

struct IdeaKind: Identifiable, Hashable {
    let id: String
    let title: String
    let icon: String
    let ask: String

    static func kinds(for kind: ProjectKind) -> [IdeaKind] {
        switch kind {
        case .novel, .shortStory:
            [
                IdeaKind(id: "next", title: "What happens next", icon: "arrow.forward.circle", ask: "possible next developments, picking up from exactly where the story currently stops"),
                IdeaKind(id: "twists", title: "Plot twists", icon: "tornado", ask: "plot twists or reversals that fit what has been set up so far and would surprise a reader"),
                IdeaKind(id: "stakes", title: "Raise the stakes", icon: "flame", ask: "ways to raise the stakes, deepen the conflict or add pressure on the main character"),
                IdeaKind(id: "characters", title: "Characters", icon: "person.2", ask: "new characters, or new sides of existing characters, with a clear want, a flaw and a secret"),
                IdeaKind(id: "names", title: "Names", icon: "textformat", ask: "names for characters or places that suit the genre, setting and tone, each with a note on why it fits"),
                IdeaKind(id: "settings", title: "Settings", icon: "map", ask: "vivid settings or locations for upcoming scenes, each with a detail that makes it memorable"),
                IdeaKind(id: "subplots", title: "Subplots", icon: "point.3.connected.trianglepath.dotted", ask: "subplots that would echo or complicate the main story"),
                IdeaKind(id: "endings", title: "Endings", icon: "flag.checkered", ask: "possible endings, from satisfying to daring, that pay off what has been set up"),
                IdeaKind(id: "titles", title: "Titles", icon: "character.book.closed", ask: "titles for the book, each with a one-line reason"),
            ]
        case .nonfiction, .essay:
            [
                IdeaKind(id: "angles", title: "Fresh angles", icon: "rotate.3d", ask: "fresh angles or framings for the central argument"),
                IdeaKind(id: "examples", title: "Examples and stories", icon: "book", ask: "concrete examples, case studies or anecdotes that would make the argument vivid. Mark any that need fact-checking"),
                IdeaKind(id: "counter", title: "Counterarguments", icon: "arrow.left.arrow.right", ask: "the strongest counterarguments a sceptical reader might raise, each with a way to answer it"),
                IdeaKind(id: "hooks", title: "Opening hooks", icon: "fishhook", ask: "opening hooks that would make a reader keep going"),
                IdeaKind(id: "structure", title: "Structure", icon: "list.number", ask: "ways to structure the piece, each as a short sequence of sections"),
                IdeaKind(id: "titles", title: "Titles", icon: "character.book.closed", ask: "titles, each with a one-line reason"),
            ]
        case .speech:
            [
                IdeaKind(id: "openings", title: "Opening hooks", icon: "fishhook", ask: "opening lines or hooks that would grab this audience in the first fifteen seconds"),
                IdeaKind(id: "stories", title: "Stories to tell", icon: "book", ask: "short stories, anecdotes or images that would make the key message land with this audience. Mark anything invented in square brackets"),
                IdeaKind(id: "lines", title: "Memorable lines", icon: "quote.opening", ask: "memorable, quotable lines that capture the key message"),
                IdeaKind(id: "light", title: "Light moments", icon: "face.smiling", ask: "warm, inclusive moments of humour that suit the occasion and would not alienate anyone in the room"),
                IdeaKind(id: "closings", title: "Closing lines", icon: "flag.checkered", ask: "strong closing lines or calls to action that leave the audience with one clear thought"),
                IdeaKind(id: "titles", title: "Titles", icon: "character.book.closed", ask: "titles for the speech, each with a one-line reason"),
            ]
        }
    }
}

// MARK: - Reviews

enum ReviewScope: String, CaseIterable, Identifiable {
    case section, manuscript
    var id: String { rawValue }
}

struct ReviewCheck: Identifiable, Hashable {
    let id: String
    let title: String
    let icon: String
    let blurb: String
    let ask: String
    /// Cards from this check offer to add entries to the story bible.
    var findsEntries = false

    static func checks(for kind: ProjectKind) -> [ReviewCheck] {
        let bible = ReviewCheck(id: "bible", title: "Track people and places", icon: "person.text.rectangle",
                                blurb: "Find names, places and things not yet in your notes.",
                                ask: "every character, place, object or important fact that appears in the text but is missing from the story bible. For each one use the Type field (character, place, object, lore or event) and summarise what the text establishes about it, so it can be added to the story bible",
                                findsEntries: true)
        switch kind {
        case .novel, .shortStory:
            return [
                ReviewCheck(id: "holes", title: "Plot holes and continuity", icon: "exclamationmark.triangle",
                            blurb: "Contradictions, timeline slips and unexplained jumps.",
                            ask: "plot holes and continuity errors: contradictions with earlier events or the story bible, timeline problems, characters knowing things they could not know, objects or people in the wrong place, motivations that do not add up, and set-ups that are never paid off"),
                ReviewCheck(id: "reader", title: "Beta reader", icon: "person.crop.circle.badge.questionmark",
                            blurb: "How a reader would feel, page by page.",
                            ask: "a beta reader's honest reactions: where they were hooked, where they were confused, where their attention drifted, and what they wanted more of"),
                ReviewCheck(id: "pacing", title: "Pacing", icon: "speedometer",
                            blurb: "Where it drags and where it rushes.",
                            ask: "pacing problems: scenes that drag, moments that are rushed, and places where tension drops"),
                ReviewCheck(id: "characters", title: "Characters", icon: "person.2",
                            blurb: "Consistent voices and believable choices.",
                            ask: "character problems: inconsistent behaviour or voice, unclear motivation, and characters who blur together"),
                ReviewCheck(id: "prose", title: "Line by line", icon: "text.magnifyingglass",
                            blurb: "Repetition, clichés and weak phrasing.",
                            ask: "line-level prose issues: repeated words, clichés, filter words, overused phrases and clumsy sentences"),
                bible,
            ]
        case .nonfiction, .essay:
            return [
                ReviewCheck(id: "gaps", title: "Gaps in the argument", icon: "exclamationmark.triangle",
                            blurb: "Leaps, assumptions and missing evidence.",
                            ask: "gaps in the argument: logical leaps, unsupported claims, unstated assumptions, and contradictions"),
                ReviewCheck(id: "clarity", title: "Clarity", icon: "lightbulb",
                            blurb: "Where a reader would get lost.",
                            ask: "places where a reader would get lost: jargon, unclear sentences, and ideas introduced without enough context"),
                ReviewCheck(id: "structure", title: "Structure", icon: "list.number",
                            blurb: "Does each part earn its place?",
                            ask: "structural problems: sections in the wrong order, repetition, and weak transitions"),
                ReviewCheck(id: "facts", title: "Claims to check", icon: "checkmark.shield",
                            blurb: "Statements that need a source.",
                            ask: "factual claims, figures and quotations that should be checked or sourced before publishing"),
                ReviewCheck(id: "reader", title: "Beta reader", icon: "person.crop.circle.badge.questionmark",
                            blurb: "How a reader would feel.",
                            ask: "a reader's honest reactions: what persuaded them, what bored them, and what they wanted more of"),
                bible,
            ]
        case .speech:
            return [
                ReviewCheck(id: "clarity", title: "Clarity", icon: "lightbulb",
                            blurb: "Could someone repeat your point afterwards?",
                            ask: "clarity problems: whether the key message is clear and repeated enough, and sentences that would be hard to follow by ear"),
                ReviewCheck(id: "structure", title: "Structure", icon: "list.number",
                            blurb: "Opening, journey and close.",
                            ask: "structural problems: a weak opening or close, a missing through-line, or points in the wrong order"),
                ReviewCheck(id: "audience", title: "Audience fit", icon: "person.3",
                            blurb: "Will it land with this room?",
                            ask: "anything that might not land with this audience on this occasion: tone, references, length or assumptions"),
                ReviewCheck(id: "delivery", title: "Delivery", icon: "waveform",
                            blurb: "Lines that are hard to say aloud.",
                            ask: "delivery problems: tongue-twisters, sentences too long to say in one breath, and places to pause for effect"),
                ReviewCheck(id: "lines", title: "Memorable moments", icon: "quote.opening",
                            blurb: "What people will remember.",
                            ask: "whether the speech has moments people will remember and repeat, and where a stronger line is needed"),
            ]
        }
    }
}

// MARK: - Writer's block

struct UnstickMove: Identifiable, Hashable {
    enum Output { case text, cards, draft, interview }

    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let ask: String
    let output: Output

    static func moves(for kind: ProjectKind, coachOnly: Bool) -> [UnstickMove] {
        var moves: [UnstickMove]
        switch kind {
        case .novel, .shortStory:
            moves = [
                UnstickMove(id: "questions", title: "Ask me questions", subtitle: "Five sharp questions to get you moving.", icon: "questionmark.bubble",
                            ask: "Ask the author five sharp, specific questions about this story that could unlock what comes next. Number them, and keep each to one or two sentences.", output: .text),
                UnstickMove(id: "directions", title: "Three directions", subtitle: "Three very different ways forward.", icon: "arrow.triangle.branch",
                            ask: "Offer three very different directions the story could take from exactly where it stops: one expected, one surprising, one bold.", output: .cards),
                UnstickMove(id: "beats", title: "Next beats", subtitle: "A quick outline of what could happen next.", icon: "list.bullet.indent",
                            ask: "Outline the next five beats of this \(kind.sectionNoun.lowercased()) as a short numbered list, one line each, picking up exactly where the text stops.", output: .text),
                UnstickMove(id: "bridge", title: "Write a rough bridge", subtitle: "A messy draft to push against.", icon: "road.lanes",
                            ask: "Write a deliberately rough, quick bridge passage of about 150 words that gets from where the text stops to the next interesting moment, so the author has something to push against and rewrite.", output: .draft),
                UnstickMove(id: "lens", title: "Change the lens", subtitle: "A new point of view, time or place.", icon: "camera.aperture",
                            ask: "Suggest four ways to come at the current scene differently, such as another point of view, a time jump, a different location, or starting later in the action.", output: .cards),
                UnstickMove(id: "interview", title: "Interview a character", subtitle: "Talk to someone from your story.", icon: "person.wave.2",
                            ask: "", output: .interview),
                UnstickMove(id: "prompt", title: "Freewriting prompt", subtitle: "Ten minutes, no stopping.", icon: "timer",
                            ask: "Give the author one vivid freewriting prompt tied closely to this story, to write about for ten minutes without stopping. Keep it to three sentences.", output: .text),
            ]
        case .nonfiction, .essay:
            moves = [
                UnstickMove(id: "questions", title: "Ask me questions", subtitle: "Five questions to sharpen your thinking.", icon: "questionmark.bubble",
                            ask: "Ask the author five sharp questions that would help them work out what they really want to say next. Number them.", output: .text),
                UnstickMove(id: "point", title: "Find my point", subtitle: "Your argument in one sentence.", icon: "scope",
                            ask: "Offer four different one-sentence versions of the central point this piece seems to be making, from cautious to bold.", output: .cards),
                UnstickMove(id: "outline", title: "Outline what is next", subtitle: "A short plan for the next part.", icon: "list.bullet.indent",
                            ask: "Outline the next section as a short numbered list of points, picking up from where the text stops.", output: .text),
                UnstickMove(id: "bridge", title: "Write a rough bridge", subtitle: "A messy draft to push against.", icon: "road.lanes",
                            ask: "Write a deliberately rough draft of about 150 words for what comes next, so the author has something to push against and rewrite.", output: .draft),
                UnstickMove(id: "prompt", title: "Freewriting prompt", subtitle: "Ten minutes, no stopping.", icon: "timer",
                            ask: "Give the author one freewriting prompt to explore their topic for ten minutes without stopping. Keep it to three sentences.", output: .text),
            ]
        case .speech:
            moves = [
                UnstickMove(id: "questions", title: "Ask me questions", subtitle: "Five questions about you and the room.", icon: "questionmark.bubble",
                            ask: "Ask the author five sharp questions about their audience, their message and their own experience that would help them write this speech. Number them.", output: .text),
                UnstickMove(id: "point", title: "Find my message", subtitle: "Your speech in one sentence.", icon: "scope",
                            ask: "Offer four different one-sentence versions of the single message this speech could leave the audience with.", output: .cards),
                UnstickMove(id: "outline", title: "Outline the speech", subtitle: "Opening, three points, close.", icon: "list.bullet.indent",
                            ask: "Outline a structure for this speech: an opening, up to three main points, and a close. One line each, with the approximate minutes for each part.", output: .text),
                UnstickMove(id: "bridge", title: "Draft an opening", subtitle: "A rough first minute to react to.", icon: "road.lanes",
                            ask: "Draft a rough first minute of this speech, about 130 words, written to be spoken aloud, so the author has something to react to.", output: .draft),
                UnstickMove(id: "room", title: "Picture the room", subtitle: "Who is listening, and what they need.", icon: "person.3",
                            ask: "Describe, in a few short paragraphs, who is likely to be in the room, what they care about, what they are worried about, and what they would love to hear.", output: .text),
            ]
        }
        if coachOnly { moves.removeAll { $0.output == .draft } }
        return moves
    }
}

// MARK: - Building prompts

/// Turns the project into context a model can read, within a character budget.
struct PromptKit {
    let document: ProjectDocument
    let budget: Int
    let settings: AISettings

    private var project: Project { document.project }
    private var kind: ProjectKind { project.kind }

    // MARK: System prompt

    func system(persona: BibleEntry? = nil) -> String {
        let author = project.author.trimmingCharacters(in: .whitespaces)
        var lines: [String] = []
        lines.append("You are the writing companion inside Inklings, a writing app. You work beside \(author.isEmpty ? "the author" : author) on their \(kind.title.lowercased()), \"\(project.displayTitle)\".")
        switch kind {
        case .novel, .shortStory:
            lines.append("Think like a seasoned fiction editor and a generous fellow novelist. You care about story, character, tension, pacing and prose.")
        case .nonfiction:
            lines.append("Think like an experienced non-fiction editor. You care about clarity, structure, evidence and a strong through-line.")
        case .essay:
            lines.append("Think like a sharp essay editor. You care about a clear argument, strong examples and an engaging voice.")
        case .speech:
            lines.append("Think like a speechwriter and speaking coach. This is written to be heard, not read, so rhythm, clarity, memorable lines and how it lands with the audience matter most.")
        }
        lines.append("""
        How you work:
        - Serve the author's vision. Their voice, style and choices come first.
        - Be specific. Refer to their actual characters, places, lines and events.
        - Rely only on the text included in this conversation. If something you need is not included, say so instead of guessing.
        - Keep replies focused and easy to read, with short paragraphs and lists only where they help.
        """)
        lines.append(settings.feedbackStyle.instruction)
        if settings.coachOnly {
            lines.append("The author has asked you never to write their prose for them. Coach instead: give feedback, ask questions, explain techniques and point to examples, but do not draft passages for the manuscript.")
        }
        if let persona {
            lines.append("""
            For this conversation you are playing \(persona.name), from the author's \(kind.title.lowercased()). Answer in the first person, in their voice, as they are in the story. Stay in character. Use what the manuscript and story bible establish, and improvise where they are silent, marking any big invention in square brackets.
            """)
        }
        return lines.joined(separator: "\n\n")
    }

    static let proseRules = "Write in the author's voice. Match their tense, point of view, tone, dialect and formatting, including Markdown italics with asterisks. Return only the new text, with no title, preamble, quotation marks or commentary."

    // MARK: Context blocks

    func brief() -> String {
        var lines = ["PROJECT", "Title: \(project.displayTitle)", "Type: \(kind.title)"]
        if !project.subtitle.isEmpty { lines.append("Subtitle: \(project.subtitle)") }
        if !project.genre.isEmpty { lines.append("Genre: \(project.genre)") }
        if !project.premise.isEmpty {
            lines.append("\(kind.isFiction ? "Premise" : kind.isSpoken ? "Key message" : "Thesis"): \(project.premise.clippedHead(700))")
        }
        if kind.isSpoken {
            if !project.audience.isEmpty { lines.append("Audience: \(project.audience)") }
            if !project.occasion.isEmpty { lines.append("Occasion: \(project.occasion)") }
            if project.targetMinutes > 0 { lines.append("Target length: \(project.targetMinutes) minutes spoken, about \(project.targetMinutes * 130) words") }
        }
        lines.append("Length so far: \(document.totalWords) words")
        return lines.joined(separator: "\n")
    }

    func bible(limit: Int) -> String {
        guard !project.bible.isEmpty, limit > 200 else { return "" }
        var out = "\(kind.bibleTitle.uppercased())\n"
        for entry in project.bible where !entry.name.isEmpty {
            let line = "- \(entry.kind.title(fiction: kind.isFiction)): \(entry.name)" + (entry.details.isEmpty ? "" : ". \(entry.details.replacingOccurrences(of: "\n", with: " "))") + "\n"
            if out.count + line.count > limit {
                out += "- (more entries not shown)\n"
                break
            }
            out += line
        }
        return out
    }

    func outline(current: UUID?, limit: Int) -> String {
        guard limit > 200 else { return "" }
        var out = "OUTLINE\n"
        for (index, section) in project.sections.enumerated() {
            var line = "\(index + 1). \(section.title.isEmpty ? "Untitled" : section.title) (\(document.words(in: section.id)) words)"
            if section.id == current { line += " [the author is working here]" }
            if !section.summary.isEmpty { line += ": " + section.summary.replacingOccurrences(of: "\n", with: " ") }
            line += "\n"
            if out.count + line.count > limit {
                out += "(the outline continues)\n"
                break
            }
            out += line
        }
        return out
    }

    func sectionTitle(_ id: UUID) -> String {
        let index = (document.sectionIndex(id) ?? 0) + 1
        let title = document.section(id)?.title ?? ""
        return "\(kind.sectionNoun) \(index)" + (title.isEmpty ? "" : ": \(title)")
    }

    /// The whole manuscript if it fits, otherwise as many sections in full as fit, with summaries
    /// or openings for the rest. Also says how much the model really saw.
    func manuscript(limit: Int) -> (text: String, coverage: String) {
        let sections = project.sections
        let full = sections.map { section in
            "=== \(sectionTitle(section.id)) ===\n\(document.text(for: section.id))\n"
        }
        let total = full.reduce(0) { $0 + $1.count }
        if total <= limit {
            return (full.joined(separator: "\n"), "Read the whole \(kind.manuscriptTitle.lowercased()).")
        }
        var out = ""
        var inFull = 0
        var condensed = 0
        let perSection = max(400, limit / max(1, sections.count))
        for (index, section) in sections.enumerated() {
            let remaining = limit - out.count
            let remainingSections = sections.count - index
            if full[index].count <= remaining - (remainingSections - 1) * 300 && full[index].count <= perSection * 2 {
                out += full[index] + "\n"
                inFull += 1
            } else {
                let summary = section.summary.isEmpty
                    ? document.text(for: section.id).clippedHead(min(perSection, max(300, remaining / max(1, remainingSections))))
                    : section.summary
                out += "=== \(sectionTitle(section.id)) (condensed) ===\n\(summary)\n\n"
                condensed += 1
            }
        }
        let coverage = "Read \(inFull) of \(sections.count) \(kind.sectionNoun.lowercased())s in full and \(condensed) condensed. Add summaries in the Overview for a fuller review."
        return (out.clippedHead(limit), coverage)
    }

    // MARK: Requests

    func continueRequest(_ snap: EditorSnapshot) -> AIRequest {
        let before = snap.textBeforeCursor.clippedTail(Int(Double(budget) * 0.55))
        let after = snap.textAfterCursor.clippedHead(Int(Double(budget) * 0.1))
        let words = kind.isSpoken ? 80 : 120
        let prompt = """
        \(brief())

        \(bible(limit: budget / 7))
        \(outline(current: snap.sectionID, limit: budget / 10))
        CURRENT \(kind.sectionNoun.uppercased()): \(sectionTitle(snap.sectionID))
        Text before the cursor:
        <<<
        \(before)
        >>>
        \(after.isEmpty ? "" : "Text after the cursor, for context only. Do not repeat it:\n<<<\n\(after)\n>>>\n")
        Continue writing from exactly where the text before the cursor ends. Start with new words: do not repeat the last line, or any other text that is already there. Write about \(words) words, one or two paragraphs, moving the \(kind.isFiction ? "scene" : "piece") forward naturally. If the text ends mid-sentence, finish that sentence first. \(Self.proseRules)
        """
        return AIRequest(system: system(), prompt: prompt, temperature: settings.temperature(0.85), maxTokens: 450)
    }

    func writeRequest(_ action: WriteAction, snap: EditorSnapshot, custom: String? = nil) -> AIRequest {
        let passage = snap.targetText.clippedHead(Int(Double(budget) * 0.4))
        let before = snap.textBeforeTarget.clippedTail(Int(Double(budget) * 0.25))
        let after = snap.textAfterTarget.clippedHead(Int(Double(budget) * 0.08))
        let instruction = custom.map { "Rewrite the passage so that \($0)." } ?? action.instruction
        let prompt = """
        \(brief())

        \(bible(limit: budget / 10))
        CURRENT \(kind.sectionNoun.uppercased()): \(sectionTitle(snap.sectionID))
        \(before.isEmpty ? "" : "Text just before the passage, for context:\n<<<\n\(before)\n>>>\n")
        THE PASSAGE:
        <<<
        \(passage)
        >>>
        \(after.isEmpty ? "" : "Text just after the passage, for context:\n<<<\n\(after)\n>>>\n")
        \(instruction) \(action.isProse || custom != nil ? Self.proseRules : "")
        """
        return AIRequest(system: system(), prompt: prompt, temperature: settings.temperature(action.temperature),
                         maxTokens: action.isProse ? max(300, passage.count / 2) : 700)
    }

    func ideasRequest(_ idea: IdeaKind, focus: String, snap: EditorSnapshot?) -> AIRequest {
        var context = "\(brief())\n\n\(bible(limit: budget / 5))\n\(outline(current: snap?.sectionID, limit: budget / 5))"
        if let snap {
            context += "\nWHERE THE AUTHOR IS NOW (\(sectionTitle(snap.sectionID))):\n<<<\n\(snap.textBeforeCursor.clippedTail(budget / 3))\n>>>\n"
        }
        let count = budget < 10_000 ? 4 : 6
        let prompt = """
        \(context)
        Brainstorm \(count) distinct ideas: \(idea.ask).\(focus.isEmpty ? "" : " Focus on this: \(focus).")
        Make every idea specific to this project, using its people, places and premise. Vary them, from safe to surprising.
        Format each idea exactly like this, with no introduction or closing remarks:
        ### A short title
        Two to four sentences explaining the idea.
        """
        return AIRequest(system: system(), prompt: prompt, temperature: settings.temperature(0.95), maxTokens: 900)
    }

    func reviewRequest(_ check: ReviewCheck, scope: ReviewScope, snap: EditorSnapshot?) -> (AIRequest, String) {
        var material: String
        var coverage: String
        if scope == .section, let snap {
            let text = snap.text
            let limit = Int(Double(budget) * 0.65)
            material = "=== \(sectionTitle(snap.sectionID)) ===\n" + text.clippedHead(limit)
            coverage = text.count > limit ? "Read the first part of this \(kind.sectionNoun.lowercased()). Use a companion with more memory to review it all." : "Read this \(kind.sectionNoun.lowercased()) in full."
            material = "\(outline(current: snap.sectionID, limit: budget / 8))\nTHE TEXT TO REVIEW:\n\(material)"
        } else {
            let result = manuscript(limit: Int(Double(budget) * 0.72))
            material = "THE FULL \(kind.manuscriptTitle.uppercased()):\n\(result.text)"
            coverage = result.coverage
        }
        let bibleLimit = check.findsEntries ? budget / 4 : budget / 8
        let fields = check.findsEntries
            ? "### The name\nType: character, place, object, lore or event\nWhere: the section where it appears\nWhat the text establishes about it, in one to three sentences."
            : "### A short title for the issue\nSeverity: high, medium or low\nWhere: the section title\nQuote: a short exact quote from the text, under fifteen words\nWhat the problem is, in one to three sentences.\nFix: one concrete suggestion."
        let prompt = """
        \(brief())

        \(bible(limit: bibleLimit))
        \(material)

        Review the text above for \(check.ask). List up to \(budget < 10_000 ? 5 : 8) findings, most important first. Only report real findings you can point to in the text.\(check.findsEntries ? "" : " If you find nothing significant, give a single card titled No major issues and say what is working.")
        Format each finding exactly like this, with no introduction or closing remarks:
        \(fields)
        """
        return (AIRequest(system: system(), prompt: prompt, temperature: settings.temperature(0.35), maxTokens: 1400), coverage)
    }

    func unstickRequest(_ move: UnstickMove, snap: EditorSnapshot?) -> AIRequest {
        var context = "\(brief())\n\n\(bible(limit: budget / 6))\n\(outline(current: snap?.sectionID, limit: budget / 6))"
        if let snap {
            context += "\nWHERE THE AUTHOR IS STUCK (\(sectionTitle(snap.sectionID))):\n<<<\n\(snap.textBeforeCursor.clippedTail(budget / 2))\n>>>\n"
        }
        var ask = move.ask
        if move.output == .cards {
            ask += "\nFormat each option exactly like this, with no introduction:\n### A short title\nTwo to four sentences."
        }
        if move.output == .draft { ask += " " + Self.proseRules }
        let prompt = "\(context)\nThe author is stuck and has asked for help. \(ask)"
        return AIRequest(system: system(), prompt: prompt, temperature: settings.temperature(0.9), maxTokens: 700)
    }

    func chatRequest(history: [ChatMessage], snap: EditorSnapshot?, includePage: Bool, includeNotes: Bool, persona: BibleEntry?) -> AIRequest {
        var context = brief()
        if includeNotes {
            context += "\n\n" + bible(limit: budget / 6)
            context += "\n" + outline(current: snap?.sectionID, limit: budget / 8)
        }
        if includePage, let snap {
            if snap.hasSelection {
                context += "\nTHE AUTHOR HAS SELECTED THIS PASSAGE in \(sectionTitle(snap.sectionID)):\n<<<\n\(snap.selectedText.clippedHead(budget / 4))\n>>>\n"
            }
            context += "\nTHE CURRENT \(kind.sectionNoun.uppercased()), \(sectionTitle(snap.sectionID)), up to the cursor:\n<<<\n\(snap.textBeforeCursor.clippedTail(budget / 3))\n>>>\n"
        }
        // Keep the conversation within what is left of the budget, newest first.
        var remaining = max(1_500, budget - context.count - 1_500)
        var messages: [AIMessage] = []
        for message in history.reversed() {
            let content = message.text.clippedHead(max(600, remaining))
            remaining -= content.count
            messages.insert(AIMessage(role: message.role == .user ? .user : .assistant, content: content), at: 0)
            if remaining <= 0 { break }
        }
        if messages.first?.role == .assistant { messages.removeFirst() }
        // The latest view of the work travels with the newest message, so it is always current.
        if let last = messages.indices.last, messages[last].role == .user {
            messages[last].content = "Here is my work as it stands, for reference.\n\n\(context)\n\nMY MESSAGE:\n\(messages[last].content)"
        }
        return AIRequest(system: system(persona: persona), messages: messages, temperature: settings.temperature(persona == nil ? 0.7 : 0.9), maxTokens: 1200)
    }

    func summaryRequest(for sectionID: UUID) -> AIRequest {
        let text = document.text(for: sectionID).clippedHead(Int(Double(budget) * 0.8))
        let prompt = """
        \(brief())

        Summarise this \(kind.sectionNoun.lowercased()) in three to five plain sentences for the author's outline. Cover what happens, who is involved, and anything a later \(kind.sectionNoun.lowercased()) must stay consistent with, such as facts, injuries, promises, secrets or objects. Return only the summary.

        === \(sectionTitle(sectionID)) ===
        \(text)
        """
        return AIRequest(system: system(), prompt: prompt, temperature: 0.2, maxTokens: 300)
    }
}

// MARK: - Trimming text to fit

extension String {
    /// The last `limit` characters, starting at a paragraph or sentence where possible.
    func clippedTail(_ limit: Int) -> String {
        guard count > limit, limit > 0 else { return self }
        let tail = String(suffix(limit))
        if let paragraph = tail.firstIndex(of: "\n"), tail.distance(from: tail.startIndex, to: paragraph) < limit / 4 {
            return "...\n" + tail[tail.index(after: paragraph)...]
        }
        if let sentence = tail.firstIndex(where: { ".!?".contains($0) }), tail.distance(from: tail.startIndex, to: sentence) < limit / 4 {
            return "..." + tail[tail.index(after: sentence)...]
        }
        return "..." + tail
    }

    /// The first `limit` characters, ending at a paragraph or sentence where possible.
    func clippedHead(_ limit: Int) -> String {
        guard count > limit, limit > 0 else { return self }
        let head = String(prefix(limit))
        if let paragraph = head.lastIndex(of: "\n"), head.distance(from: paragraph, to: head.endIndex) < limit / 4 {
            return head[..<paragraph] + "\n..."
        }
        if let sentence = head.lastIndex(where: { ".!?".contains($0) }), head.distance(from: sentence, to: head.endIndex) < limit / 4 {
            return head[...sentence] + " ..."
        }
        return head + "..."
    }
}
