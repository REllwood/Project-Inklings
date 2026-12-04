import SwiftUI

struct OverviewView: View {
    @Bindable var workspace: Workspace
    private var document: ProjectDocument { workspace.document }
    private var kind: ProjectKind { document.kind }

    var body: some View {
        @Bindable var document = workspace.document
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                header
                stats
                details(project: $document.project)
                summaries
            }
            .frame(maxWidth: 760, alignment: .leading)
            .padding(.horizontal, 40)
            .padding(.top, 52)
            .padding(.bottom, 36)
            .frame(maxWidth: .infinity)
        }
        .pageTopFade(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: Header

    private var header: some View {
        @Bindable var document = workspace.document
        return HStack(alignment: .top, spacing: 26) {
            CoverView(title: document.project.title, author: document.project.author, kind: kind, style: document.project.cover)
                .frame(width: 150, height: 220)
                .shadow(color: .black.opacity(0.22), radius: 14, y: 8)
            VStack(alignment: .leading, spacing: 10) {
                Text(kind.title.uppercased())
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(2)
                    .foregroundStyle(Color.accentColor)
                TextField("Title", text: $document.project.title, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.system(size: 34, design: .serif))
                TextField("Subtitle", text: $document.project.subtitle)
                    .textFieldStyle(.plain)
                    .font(.system(.title3, design: .serif).italic())
                    .foregroundStyle(.secondary)
                TextField("Author", text: $document.project.author)
                    .textFieldStyle(.plain)
                    .font(.headline)
                HStack(spacing: 8) {
                    ForEach(CoverStyle.allCases) { style in
                        Button {
                            document.project.cover = style
                        } label: {
                            Circle()
                                .fill(LinearGradient(colors: [Color(hex: style.colors.0), Color(hex: style.colors.1)], startPoint: .top, endPoint: .bottom))
                                .frame(width: 18, height: 18)
                                .overlay(Circle().strokeBorder(Color.primary.opacity(document.project.cover == style ? 0.8 : 0.1), lineWidth: document.project.cover == style ? 2 : 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(style.rawValue.capitalized) cover")
                        .accessibilityAddTraits(document.project.cover == style ? .isSelected : [])
                    }
                }
                .padding(.top, 6)
            }
        }
    }

    // MARK: Stats

    private var stats: some View {
        let project = document.project
        let total = document.totalWords
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                StatTile(value: total.formatted(), label: "words so far", icon: "text.alignleft")
                StatTile(value: "\(Int(min(100, Double(total) / Double(max(1, project.wordGoal)) * 100)))%", label: "of \(project.wordGoal.formatted()) goal", icon: "flag")
                StatTile(value: project.wordsToday.formatted(), label: "written today", icon: "sun.max")
                StatTile(value: "\(project.streak)", label: "day streak", icon: "flame")
            }
            if kind.isSpoken {
                HStack(spacing: 12) {
                    StatTile(value: WordCounter.speakingTime(words: total), label: "speaking time at 130 words a minute", icon: "waveform")
                    StatTile(value: project.targetMinutes > 0 ? "\(project.targetMinutes) min" : "None", label: "target length", icon: "timer")
                }
            }
            ProgressView(value: min(1, Double(total) / Double(max(1, project.wordGoal))))
                .tint(.accentColor)
        }
    }

    // MARK: Details

    private func details(project: Binding<Project>) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("About this \(kind.title.lowercased())")
                .font(.system(.title3, design: .serif))
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                GridRow {
                    Text("Type").foregroundStyle(.secondary)
                    Picker("Type", selection: project.kind) {
                        ForEach(ProjectKind.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: 240, alignment: .leading)
                }
                if kind != .speech {
                    GridRow {
                        Text("Genre").foregroundStyle(.secondary)
                        TextField(kind.isFiction ? "Literary fantasy, cosy mystery..." : "Memoir, popular science...", text: project.genre)
                            .textFieldStyle(.roundedBorder)
                    }
                }
                GridRow(alignment: .top) {
                    Text(kind.isFiction ? "Premise" : kind.isSpoken ? "Key message" : "Thesis").foregroundStyle(.secondary)
                    TextField(kind.isFiction ? "One or two sentences on what the story is about." : "The one thing you want people to take away.",
                              text: project.premise, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(2...6)
                }
                if kind.isSpoken {
                    GridRow {
                        Text("Audience").foregroundStyle(.secondary)
                        TextField("Who will be listening?", text: project.audience).textFieldStyle(.roundedBorder)
                    }
                    GridRow {
                        Text("Occasion").foregroundStyle(.secondary)
                        TextField("A wedding, a conference keynote, a eulogy...", text: project.occasion).textFieldStyle(.roundedBorder)
                    }
                    GridRow {
                        Text("Length").foregroundStyle(.secondary)
                        Stepper("\(project.wrappedValue.targetMinutes) minutes", value: project.targetMinutes, in: 1...90)
                    }
                }
                GridRow {
                    Text("Word goal").foregroundStyle(.secondary)
                    TextField("Word goal", value: project.wordGoal, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 140)
                }
                GridRow {
                    Text("Daily goal").foregroundStyle(.secondary)
                    TextField("Daily goal", value: project.dailyGoal, format: .number)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 140)
                }
                if !kind.isSpoken {
                    GridRow {
                        Text("Paragraphs").foregroundStyle(.secondary)
                        Toggle("Indent like a printed book", isOn: project.indentParagraphs)
                    }
                }
            }
        }
    }

    // MARK: Summaries

    private var summaries: some View {
        let companion: Companion = workspace.companion
        let candidates = document.project.sections.filter { document.words(in: $0.id) > 30 }
        let missing = candidates.filter { $0.summary.isEmpty }.map(\.id)
        let stale = candidates.filter { !$0.summary.isEmpty && Self.isStale($0, words: document.words(in: $0.id)) }.map(\.id)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(kind.sectionNoun) summaries")
                        .font(.system(.title3, design: .serif))
                    Text("Short summaries help the companion keep track of a long \(kind.title.lowercased()), even when the whole text will not fit in its memory.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                if !companion.summarizing.isEmpty {
                    Button("Stop") { companion.stopSummaries() }
                } else {
                    HStack(spacing: 8) {
                        if !stale.isEmpty {
                            Button("Update \(stale.count) changed") {
                                workspace.dialogs.confirm("Replace \(stale.count) summaries?",
                                                          message: "These \(kind.sectionNoun.lowercased())s have changed since their summaries were written. The companion will write new summaries in place of the old ones, including any you wrote yourself.",
                                                          confirmTitle: "Replace", icon: "arrow.triangle.2.circlepath") {
                                    companion.summarize(stale)
                                }
                            }
                        }
                        Button(missing.isEmpty ? "All summarised" : "Summarise \(missing.count) missing") {
                            companion.summarize(missing)
                        }
                        .disabled(missing.isEmpty)
                    }
                }
            }
            if let error = companion.summaryError { InlineError(message: error) }
            ForEach(Array(document.project.sections.enumerated()), id: \.element.id) { index, section in
                SummaryRow(document: document, sectionID: section.id, number: index + 1,
                           isWorking: companion.summarizing.contains(section.id)) {
                    workspace.open(section: section.id)
                }
            }
        }
    }
}

extension OverviewView {
    static func isStale(_ section: ManuscriptSection, words: Int) -> Bool {
        section.summaryWords > 0 && abs(words - section.summaryWords) > max(150, words / 5)
    }
}

private struct SummaryRow: View {
    @Bindable var document: ProjectDocument
    let sectionID: UUID
    let number: Int
    let isWorking: Bool
    let open: () -> Void

    var body: some View {
        let section = document.section(sectionID)
        let words = document.words(in: sectionID)
        let stale = section.map { OverviewView.isStale($0, words: words) } ?? false
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button(action: open) {
                    Text("\(number). \(section?.title.isEmpty == false ? section!.title : "Untitled")")
                        .font(.headline)
                }
                .buttonStyle(.plain)
                Text("\(words.formatted()) words").font(.caption).foregroundStyle(.secondary)
                if stale {
                    Label("Changed since summary", systemImage: "clock.arrow.circlepath")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Spacer()
                if isWorking { ThinkingDots() }
            }
            TextField("No summary yet", text: Binding(
                get: { document.section(sectionID)?.summary ?? "" },
                set: { value in document.updateSection(sectionID) { $0.summary = value; $0.summaryWords = document.words(in: sectionID) } }
            ), axis: .vertical)
            .textFieldStyle(.plain)
            .font(.system(.body, design: .serif))
            .foregroundStyle(.secondary)
            .lineLimit(1...8)
        }
        .panelCard()
    }
}
