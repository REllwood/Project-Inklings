import SwiftUI

struct LibraryView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppState.self) private var appState
    @Environment(\.openWindow) private var openWindow
    @State private var showingNew = false
    @State private var newKind: ProjectKind = .novel
    @State private var search = ""
    @State private var dialogs = DialogPresenter()

    private var filtered: [Project] {
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return library.projects }
        return library.projects.filter {
            $0.title.lowercased().contains(query) || $0.genre.lowercased().contains(query) || $0.author.lowercased().contains(query)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 34) {
                header
                if library.projects.isEmpty {
                    EmptyLibrary { kind in
                        newKind = kind
                        showingNew = true
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 168, maximum: 210), spacing: 30, alignment: .top)], alignment: .leading, spacing: 34) {
                        NewProjectTile { showingNew = true }
                        ForEach(filtered) { project in
                            ProjectCard(project: project) { open(project.id) }
                                .contextMenu {
                                    Button("Open") { open(project.id) }
                                    Button("Duplicate") { library.duplicate(project.id) }
                                    Button("Show in Finder") { library.revealInFinder(project.id) }
                                    Divider()
                                    Button("Move to Trash...", role: .destructive) { confirmTrash(project) }
                                }
                        }
                    }
                }
            }
            .padding(.horizontal, 44)
            .padding(.top, 50)
            .padding(.bottom, 34)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .pageTopMask()
        .background(LibraryBackground())
        .navigationTitle("Library")
        .searchable(text: $search, placement: .toolbar, prompt: "Search your projects")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showingNew = true } label: { Label("New Project", systemImage: "plus") }
                    .help("Start a new project")
            }
        }
        .sheet(isPresented: $showingNew) {
            NewProjectSheet(initialKind: newKind) { project, texts in
                let created = library.create(project, starterTexts: texts)
                open(created.id)
            }
        }
        .onChange(of: appState.wantsNewProject, initial: true) {
            if appState.wantsNewProject {
                appState.wantsNewProject = false
                showingNew = true
            }
        }
        .scrollEdgeEffectStyle(.soft, for: .all)
        .appDialogs(dialogs)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(greeting)
                .font(.system(size: 36, weight: .regular, design: .serif))
            Text(subtitle)
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<22: return "Good evening"
        default: return "Writing late"
        }
    }

    private var subtitle: String {
        let today = library.wordsToday
        let streak = library.bestStreak
        if library.projects.isEmpty { return "Every book starts with a blank page." }
        var text = today > 0 ? "You have written \(today.formatted()) words today." : "Ready when you are."
        if streak > 1 { text += " That is a \(streak)-day streak." }
        return text
    }

    private func open(_ id: UUID) {
        openWindow(id: WindowID.project, value: id)
    }

    private func confirmTrash(_ project: Project) {
        dialogs.confirm("Move \"\(project.displayTitle)\" to the Trash?",
                        message: "The project and all of its \(project.cachedWordCount.formatted()) words will be moved to the Trash. You can put it back from the Finder until the Trash is emptied.",
                        confirmTitle: "Move to Trash", icon: "trash", destructive: true) {
            library.moveToTrash(project.id)
        }
    }
}

private struct LibraryBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            (scheme == .dark ? Color(hex: 0x141318) : Color(hex: 0xF7F2E9))
            RadialGradient(colors: [Color.accentColor.opacity(scheme == .dark ? 0.12 : 0.10), .clear],
                           center: .topLeading, startRadius: 20, endRadius: 720)
        }
        .ignoresSafeArea()
    }
}

private struct ProjectCard: View {
    let project: Project
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 10) {
                CoverView(title: project.displayTitle, author: project.author, kind: project.kind, style: project.cover)
                    .aspectRatio(0.68, contentMode: .fit)
                    .shadow(color: .black.opacity(hovering ? 0.32 : 0.2), radius: hovering ? 18 : 10, y: hovering ? 12 : 6)
                    .scaleEffect(hovering ? 1.025 : 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text(project.displayTitle)
                        .font(.system(.headline, design: .serif))
                        .lineLimit(1)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    ProgressView(value: min(1, Double(project.cachedWordCount) / Double(max(1, project.wordGoal))))
                        .tint(.accentColor)
                        .controlSize(.mini)
                        .padding(.top, 3)
                        // Without this the whole card is read out as a progress bar instead of a button.
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.spring(duration: 0.3, bounce: 0.2), value: hovering)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("\(project.displayTitle), \(project.kind.title), \(project.cachedWordCount) words")
        .accessibilityHint("Opens the project")
        .accessibilityAction { open() }
    }

    private var detail: String {
        var parts = [project.kind.title, "\(project.cachedWordCount.formatted()) words"]
        if project.updatedAt.timeIntervalSinceNow > -86_400 * 6 {
            parts.append(project.updatedAt.formatted(.relative(presentation: .named)))
        }
        return parts.joined(separator: " · ")
    }
}

private struct NewProjectTile: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(Color.secondary.opacity(hovering ? 0.6 : 0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    .background(Color.primary.opacity(hovering ? 0.05 : 0.025), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .aspectRatio(0.68, contentMode: .fit)
                    .overlay {
                        VStack(spacing: 10) {
                            Image(systemName: "plus")
                                .font(.system(size: 26, weight: .light))
                            Text("New project")
                                .font(.system(.callout, design: .serif))
                        }
                        .foregroundStyle(.secondary)
                    }
                Text(" ").font(.headline)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel("New project")
    }
}

private struct EmptyLibrary: View {
    let start: (ProjectKind) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("What are you writing?")
                .font(.system(.title2, design: .serif))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 14)], spacing: 14) {
                ForEach(ProjectKind.allCases) { kind in
                    Button { start(kind) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: kind.icon)
                                .font(.system(size: 20))
                                .foregroundStyle(Color.accentColor)
                            Text(kind.title).font(.headline)
                            Text(kind.blurb).font(.callout).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            Button("Start writing") { start(.novel) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .frame(maxWidth: 820, alignment: .leading)
    }
}
