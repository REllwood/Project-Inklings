import SwiftUI

enum WindowID {
    static let library = "library"
    static let project = "project"
}

@main
struct InklingsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var library = LibraryStore.shared
    @State private var ai = AIService.shared
    @State private var editorSettings = EditorSettings.shared
    @State private var appState = AppState.shared

    var body: some Scene {
        Window("Library", id: WindowID.library) {
            LibraryView()
                .environment(library)
                .environment(ai)
                .environment(editorSettings)
                .environment(appState)
                .frame(minWidth: 760, minHeight: 540)
        }
        .defaultSize(width: 1140, height: 780)
        .windowToolbarStyle(.unified)
        .commands { InklingsCommands() }

        WindowGroup("Project", id: WindowID.project, for: UUID.self) { $projectID in
            ProjectWindow(projectID: projectID)
                .environment(library)
                .environment(ai)
                .environment(editorSettings)
                .environment(appState)
                .frame(minWidth: 940, minHeight: 600)
        }
        .defaultSize(width: 1460, height: 940)
        .windowToolbarStyle(.unified)

        Settings {
            SettingsView()
                .environment(ai)
                .environment(editorSettings)
        }
    }
}

@Observable
final class AppState {
    static let shared = AppState()
    /// Set by the New Project command so the library window opens its sheet.
    var wantsNewProject = false
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Look up the shell's PATH early, off the main thread, so the command-line companions are ready.
        Task.detached(priority: .utility) { _ = ShellEnvironment.searchPath }
        Task { await AIService.shared.refreshAll() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        LibraryStore.shared.saveAll()
    }

    func applicationWillResignActive(_ notification: Notification) {
        LibraryStore.shared.saveAll()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

// MARK: - Menus

extension FocusedValues {
    @Entry var workspace: Workspace?
}

struct InklingsCommands: Commands {
    @FocusedValue(\.workspace) private var workspace
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Project...") {
                AppState.shared.wantsNewProject = true
                openWindow(id: WindowID.library)
            }
            .keyboardShortcut("n")
            Button("Show Library") { openWindow(id: WindowID.library) }
                .keyboardShortcut("l", modifiers: [.command, .shift])
        }

        CommandGroup(after: .saveItem) {
            Button("Save") { workspace?.document.saveNow() }
                .keyboardShortcut("s")
                .disabled(workspace == nil)
            Menu("Export") {
                ForEach(ExportFormat.allCases) { format in
                    Button(format.title + "...") { workspace?.export(format) }
                }
            }
            .disabled(workspace == nil)
        }

        CommandGroup(after: .sidebar) {
            Button(workspace?.focusMode == true ? "Leave Focus Mode" : "Focus Mode") { workspace?.toggleFocus() }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(workspace == nil)
            Button(workspace?.showCompanion == true ? "Hide Companion" : "Show Companion") { workspace?.showCompanion.toggle() }
                .keyboardShortcut("0", modifiers: [.command, .option])
                .disabled(workspace == nil)
            Divider()
        }

        CommandMenu("Companion") {
            Button("Continue Writing") { workspace?.companion.continueWriting() }
                .keyboardShortcut(.return, modifiers: [.command])
                .disabled(workspace == nil || AISettings.shared.coachOnly)
            Button("Rewrite Selection") { workspace?.companion.perform(.rewrite) }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(workspace == nil || AISettings.shared.coachOnly)
            Button("Ask the Companion") { workspace?.askCompanion() }
                .keyboardShortcut("k")
                .disabled(workspace == nil)
            Divider()
            Button("Brainstorm") { workspace?.show(.ideas) }
                .keyboardShortcut("i", modifiers: [.command, .shift])
                .disabled(workspace == nil)
            Button("Review") { workspace?.show(.review) }
                .disabled(workspace == nil)
            Button("I Am Stuck") { workspace?.show(.unstick) }
                .disabled(workspace == nil)
            Divider()
            Button(workspace?.readAloud.isSpeaking == true ? "Stop Reading" : "Read Aloud") { workspace?.toggleReadAloud() }
                .keyboardShortcut("r", modifiers: [.command, .option])
                .disabled(workspace == nil)
            Button("Stop the Companion") { workspace?.companion.stop() }
                .keyboardShortcut(".", modifiers: [.command])
                .disabled(workspace?.companion.isBusy != true)
        }
    }
}
