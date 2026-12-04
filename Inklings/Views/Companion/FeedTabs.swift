import SwiftUI

// MARK: - Write

struct WriteTab: View {
    @Bindable var companion: Companion
    @Environment(AIService.self) private var ai

    var body: some View {
        let kind = companion.document.kind
        let coach = ai.settings.coachOnly
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                TargetCard(editor: companion.editor)
                if coach {
                    Label("Coach mode is on, so the companion gives feedback instead of rewriting.", systemImage: "graduationcap")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    BigAction(title: WriteAction.critique.title, subtitle: "Feedback on the selected passage", icon: WriteAction.critique.icon) {
                        companion.perform(.critique)
                    }
                } else {
                    BigAction(title: "Continue writing", subtitle: "A suggestion appears in the page. Tab keeps it.", icon: "text.append") {
                        companion.continueWriting()
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(WriteAction.panelActions(for: kind)) { action in
                            SmallAction(title: action.title, icon: action.icon) { companion.perform(action) }
                        }
                        SmallAction(title: "Critique", icon: WriteAction.critique.icon) { companion.perform(.critique) }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Change the tone").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        FlowLayout(spacing: 6) {
                            ForEach(WriteAction.tones, id: \.self) { tone in
                                Chip(title: tone.capitalized(with: nil)) { companion.perform(.rewrite, custom: "it feels \(tone)") }
                            }
                        }
                    }
                    HStack(spacing: 8) {
                        TextField("Rewrite it so that...", text: $companion.customRewrite)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit(runCustom)
                        Button("Go", action: runCustom)
                            .disabled(companion.customRewrite.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                BusyBar(companion: companion)
                RunFeed(companion: companion, runs: companion.writeRuns)
            }
            .padding(16)
        }
    }

    private func runCustom() {
        let text = companion.customRewrite.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        companion.customRewrite = ""
        companion.perform(.rewrite, custom: text)
    }
}

private struct TargetCard: View {
    let editor: EditorController

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: editor.hasSelection ? "text.cursor" : "paragraphsign")
                .foregroundStyle(Color.accentColor)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 3) {
                if editor.sectionID == nil {
                    Text("Open a page from the sidebar to work on it.").font(.callout)
                } else if editor.hasSelection {
                    Text("Working on \(editor.selectedWords.formatted()) selected words").font(.callout.weight(.medium))
                    Text("\u{201C}\(editor.selectionPreview)\u{201D}")
                        .font(.system(.caption, design: .serif))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                } else {
                    Text("Working on the paragraph at your cursor").font(.callout.weight(.medium))
                    Text("Select text to work on a specific passage.").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .panelCard()
    }
}

// MARK: - Ideas

struct IdeasTab: View {
    @Bindable var companion: Companion

    var body: some View {
        let kinds = IdeaKind.kinds(for: companion.document.kind)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Brainstorm").font(.system(.title3, design: .serif))
                    Text("Ideas are built from your premise, notes and the page you are on.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                TextField("Optional focus, such as the heist, or Mara's sister", text: $companion.ideaFocus)
                    .textFieldStyle(.roundedBorder)
                FlowLayout(spacing: 7) {
                    ForEach(kinds) { idea in
                        Chip(title: idea.title, icon: idea.icon) { companion.brainstorm(idea) }
                    }
                }
                BusyBar(companion: companion)
                RunFeed(companion: companion, runs: companion.ideaRuns)
            }
            .padding(16)
        }
    }
}

// MARK: - Review

struct ReviewTab: View {
    @Bindable var companion: Companion
    @Environment(AIService.self) private var ai

    var body: some View {
        let kind = companion.document.kind
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Review").font(.system(.title3, design: .serif))
                    Text(kind.isFiction ? "A second pair of eyes for plot holes, pacing and continuity." : "A second pair of eyes before anyone else sees it.")
                        .font(.callout).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Picker("Scope", selection: $companion.reviewScope) {
                    Text("This \(kind.sectionNoun.lowercased())").tag(ReviewScope.section)
                    Text("The whole \(kind.manuscriptTitle.lowercased())").tag(ReviewScope.manuscript)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if companion.reviewScope == .manuscript && ai.current.isLocal && companion.document.totalWords > 3_000 {
                    Label("Long manuscripts may not fit a local model. Chapter summaries in the Overview help it keep track.", systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(spacing: 6) {
                    ForEach(ReviewCheck.checks(for: kind)) { check in
                        Button { companion.review(check) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: check.icon)
                                    .font(.system(size: 15))
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(check.title).font(.callout.weight(.medium))
                                    Text(check.blurb).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "play.fill").font(.caption).foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                BusyBar(companion: companion)
                RunFeed(companion: companion, runs: companion.reviewRuns)
            }
            .padding(16)
        }
    }
}

// MARK: - Unstick

struct UnstickTab: View {
    @Bindable var companion: Companion
    @Environment(AIService.self) private var ai
    @State private var choosingCharacter = false

    var body: some View {
        let document = companion.document
        let moves = UnstickMove.moves(for: document.kind, coachOnly: ai.settings.coachOnly)
        let characters = document.project.bible.filter { $0.kind == .person && !$0.name.isEmpty }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Stuck?").font(.system(.title3, design: .serif))
                    Text("Every writer gets here. Pick a way out.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                SprintCard(document: document)
                VStack(spacing: 6) {
                    ForEach(moves) { move in
                        if move.output == .interview {
                            Menu {
                                if characters.isEmpty {
                                    Text("Add characters to your Story Bible first")
                                } else {
                                    ForEach(characters) { character in
                                        Button(character.name) { companion.startInterview(character.id) }
                                    }
                                }
                            } label: {
                                MoveRow(move: move)
                            }
                            .menuStyle(.button)
                            .buttonStyle(.plain)
                            .menuIndicator(.hidden)
                        } else {
                            Button { companion.unstick(move) } label: { MoveRow(move: move) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                BusyBar(companion: companion)
                RunFeed(companion: companion, runs: companion.unstickRuns)
            }
            .padding(16)
        }
    }
}

private struct MoveRow: View {
    let move: UnstickMove

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: move.icon)
                .font(.system(size: 15))
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(move.title).font(.callout.weight(.medium))
                Text(move.subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .contentShape(Rectangle())
    }
}

/// A timed writing sprint that counts the words added while it runs.
private struct SprintCard: View {
    let document: ProjectDocument
    @State private var endsAt: Date?
    @State private var startWords = 0
    @State private var minutes = 15

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "timer").font(.system(size: 18)).foregroundStyle(Color.accentColor)
            if let end = endsAt {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let remaining = max(0, Int(end.timeIntervalSince(context.date)))
                    let written = max(0, document.totalWords - startWords)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(remaining > 0 ? String(format: "%d:%02d left", remaining / 60, remaining % 60) : "Sprint finished")
                            .font(.callout.weight(.semibold)).monospacedDigit()
                        Text("\(written.formatted()) words so far. Do not edit, just write.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button("End") { self.endsAt = nil }.controlSize(.small)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Writing sprint").font(.callout.weight(.semibold))
                    Text("Write without stopping. Fix it later.").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Picker("Minutes", selection: $minutes) {
                    ForEach([5, 10, 15, 25, 45], id: \.self) { Text("\($0) min").tag($0) }
                }
                .labelsHidden()
                .fixedSize()
                Button("Start") {
                    startWords = document.totalWords
                    endsAt = Date().addingTimeInterval(TimeInterval(minutes * 60))
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
            }
        }
        .panelCard()
    }
}

// MARK: - Shared pieces

private struct BigAction: View {
    let title: String
    let subtitle: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.accentColor.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.callout.weight(.semibold))
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct SmallAction: View {
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon).foregroundStyle(Color.accentColor).frame(width: 18)
                Text(title).font(.callout).lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The list of replies in a tab, newest first.
struct RunFeed: View {
    let companion: Companion
    let runs: [CompanionRun]

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 14) {
            ForEach(runs) { run in
                RunView(companion: companion, run: run)
            }
        }
    }
}

private struct RunView: View {
    let companion: Companion
    let run: CompanionRun
    @State private var appliedMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: run.icon).foregroundStyle(Color.accentColor)
                Text(run.title).font(.callout.weight(.semibold)).lineLimit(1)
                Spacer()
                if run.isRunning { ThinkingDots() }
                Button { companion.remove(run.id) } label: { Image(systemName: "xmark").imageScale(.small) }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Remove")
            }
            if let coverage = run.coverage {
                Text(coverage).font(.caption).foregroundStyle(.tertiary).fixedSize(horizontal: false, vertical: true)
            }
            if let error = run.error {
                InlineError(message: error)
            }
            switch run.style {
            case .cards: cards
            case .text: if !run.text.isEmpty { RichReply(text: run.text).panelCard() }
            case .proposal: proposal
            }
        }
    }

    @ViewBuilder private var cards: some View {
        let cards = run.cards
        if cards.isEmpty, !run.text.isEmpty {
            RichReply(text: run.text).panelCard()
        }
        ForEach(cards) { card in
            CardView(companion: companion, card: card, findsEntries: run.findsEntries)
        }
    }

    @ViewBuilder private var proposal: some View {
        if !run.text.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if !run.original.isEmpty {
                    Text("\u{201C}\(run.original.prefix(160))\(run.original.count > 160 ? "..." : "")\u{201D}")
                        .font(.system(.caption, design: .serif))
                        .foregroundStyle(.tertiary)
                        .lineLimit(3)
                }
                Text(run.text)
                    .font(.system(.body, design: .serif))
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                if !run.isRunning {
                    HStack(spacing: 8) {
                        if run.applied {
                            Label("Added to the page", systemImage: "checkmark").font(.callout).foregroundStyle(.green)
                        } else if companion.unstickRuns.contains(where: { $0.id == run.id }) {
                            Button("Insert in page") { companion.insertDraft(run.id) }
                                .buttonStyle(.borderedProminent)
                        } else {
                            Button("Replace") { apply(insertBelow: false) }
                                .buttonStyle(.borderedProminent)
                            Button("Insert below") { apply(insertBelow: true) }
                        }
                        Spacer()
                        Button { copy(run.text) } label: { Image(systemName: "doc.on.doc") }
                            .buttonStyle(.borderless)
                            .help("Copy")
                            .accessibilityLabel("Copy")
                    }
                    .controlSize(.small)
                    if let appliedMessage {
                        Text(appliedMessage).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .panelCard()
        }
    }

    private func apply(insertBelow: Bool) {
        if companion.applyProposal(run.id, insertBelow: insertBelow) {
            appliedMessage = nil
        } else {
            appliedMessage = "The original passage has changed since this was written. Copy the text instead, or run it again."
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

private struct CardView: View {
    let companion: Companion
    let card: CompanionCard
    let findsEntries: Bool
    @State private var saved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let severity = card.severity {
                    Text(severity.capitalized)
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(color(for: severity).opacity(0.16), in: Capsule())
                        .foregroundStyle(color(for: severity))
                }
                if let type = card.type, findsEntries {
                    Text(type.capitalized)
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.14), in: Capsule())
                        .foregroundStyle(Color.accentColor)
                }
                Text(card.title)
                    .font(.system(.headline, design: .serif))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let quote = card.quote, !quote.isEmpty {
                Text("\u{201C}\(quote)\u{201D}")
                    .font(.system(.callout, design: .serif).italic())
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !card.body.isEmpty { RichReply(text: card.body) }
            if let fix = card.fix {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "wand.and.stars").foregroundStyle(Color.accentColor).imageScale(.small)
                    Text(fix).font(.callout).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 12) {
                if card.location != nil || card.quote != nil {
                    Button { companion.show(card) } label: { Label(card.location ?? "Show me", systemImage: "arrow.right.circle") }
                        .lineLimit(1)
                }
                Button { companion.discuss(card) } label: { Label("Discuss", systemImage: "bubble.left") }
                Button {
                    companion.saveCardToNotes(card, asEntry: findsEntries)
                    saved = true
                } label: {
                    Label(saved ? "Saved" : (findsEntries ? "Add to bible" : "Save to notes"), systemImage: saved ? "checkmark" : "plus.circle")
                }
                .disabled(saved)
            }
            .buttonStyle(.borderless)
            .font(.caption)
            .padding(.top, 2)
        }
        .panelCard()
    }

    private func color(for severity: String) -> Color {
        if severity.contains("high") { return .red }
        if severity.contains("medium") { return .orange }
        return .blue
    }
}
