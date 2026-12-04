import SwiftUI

struct ProjectWindow: View {
    let projectID: UUID?
    @Environment(LibraryStore.self) private var library
    @State private var workspace: Workspace?
    @State private var missing = false

    var body: some View {
        Group {
            if let workspace {
                ProjectWorkspaceView(workspace: workspace)
            } else if missing {
                ContentUnavailableView("This project could not be found",
                                       systemImage: "book.closed",
                                       description: Text("It may have been moved to the Trash. Open the library to pick another."))
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .task(id: projectID) {
            guard let projectID, let document = library.document(for: projectID) else {
                missing = true
                return
            }
            workspace = Workspace(document: document)
        }
    }
}

struct ProjectWorkspaceView: View {
    @Bindable var workspace: Workspace
    @Environment(EditorSettings.self) private var editorSettings
    @Environment(AIService.self) private var ai
    @Environment(\.openWindow) private var openWindow

    private var document: ProjectDocument { workspace.document }

    var body: some View {
        NavigationSplitView(columnVisibility: $workspace.columnVisibility) {
            ProjectSidebar(workspace: workspace)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 360)
        } detail: {
            detail
        }
        .inspector(isPresented: $workspace.showCompanion) {
            CompanionPanel(companion: workspace.companion)
                .inspectorColumnWidth(min: 330, ideal: 390, max: 580)
        }
        .navigationTitle(document.project.displayTitle)
        .navigationSubtitle(subtitle)
        .toolbar { toolbar }
        .focusedSceneValue(\.workspace, workspace)
        .preferredColorScheme(editorSettings.theme.colorScheme)
        .scrollEdgeEffectStyle(.soft, for: .all)
        .appDialogs(workspace.dialogs)
        .onDisappear {
            workspace.companion.stop()
            workspace.readAloud.stop()
            document.saveNow()
        }
    }

    private var subtitle: String {
        switch workspace.selection {
        case .section(let id): document.section(id).map { $0.title.isEmpty ? "Untitled" : $0.title } ?? ""
        case .entry(let id): document.entry(id)?.name ?? ""
        case .overview: "Overview"
        case nil: ""
        }
    }

    @ViewBuilder private var detail: some View {
        switch workspace.selection {
        case .section(let id) where document.section(id) != nil:
            EditorScreen(workspace: workspace, sectionID: id)
        case .entry(let id) where document.entry(id) != nil:
            BibleEntryView(workspace: workspace, entryID: id)
        case .overview:
            OverviewView(workspace: workspace)
        default:
            ContentUnavailableView {
                Label("Nothing selected", systemImage: "text.page")
            } description: {
                Text("Pick a \(document.kind.sectionNoun.lowercased()) from the sidebar, or add a new one.")
            } actions: {
                Button("New \(document.kind.sectionNoun)") { workspace.addSection() }
            }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button { openWindow(id: WindowID.library) } label: {
                Label("Library", systemImage: "books.vertical")
            }
            .help("Show the library")
        }
        ToolbarItem(placement: .primaryAction) {
            ProgressPill(document: document)
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { workspace.toggleReadAloud() } label: {
                Label(workspace.readAloud.isSpeaking ? "Stop reading" : "Read aloud",
                      systemImage: workspace.readAloud.isSpeaking ? "stop.fill" : "speaker.wave.2")
            }
            .help(workspace.readAloud.isSpeaking ? "Stop reading aloud" : "Read the page aloud from the cursor")
            .disabled(workspace.currentSectionID == nil)

            Button { workspace.toggleFocus() } label: {
                Label("Focus", systemImage: workspace.focusMode ? "scope" : "circle.dashed")
            }
            .help(workspace.focusMode ? "Leave focus mode" : "Focus mode: just you and the page")

            Button { workspace.showCompanion.toggle() } label: {
                Label("Companion", systemImage: "sparkles")
            }
            .help(workspace.showCompanion ? "Hide the companion" : "Show the companion")
        }
    }
}

/// Words written against the goal, in the toolbar.
struct ProgressPill: View {
    let document: ProjectDocument

    var body: some View {
        let total = document.totalWords
        let goal = max(1, document.project.wordGoal)
        let today = document.project.wordsToday
        let daily = max(1, document.project.dailyGoal)
        HStack(spacing: 8) {
            GoalRing(progress: Double(today) / Double(daily), lineWidth: 2.5)
                .frame(width: 15, height: 15)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(total.formatted()) words")
                    .font(.system(size: 11.5, weight: .medium))
                    .monospacedDigit()
                Text("\(today.formatted()) of \(daily.formatted()) today")
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 6)
        .help("\(Int(Double(total) / Double(goal) * 100)) percent of your \(goal.formatted())-word goal")
        .accessibilityElement(children: .combine)
    }
}
