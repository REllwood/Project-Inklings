import AppKit
import Foundation
import Observation

/// Where everything lives on disk.
///
/// ~/Library/Application Support/Inklings/
///   Projects/<uuid>/project.json      structure, story bible, goals
///   Projects/<uuid>/sections/<uuid>.md one Markdown file per section
///   Projects/<uuid>/companion.json    chat history
///   Runner/                           an empty folder the command-line companions run in
nonisolated enum StoragePaths {
    static var appSupport: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Inklings", isDirectory: true)
    }

    static var projects: URL { appSupport.appendingPathComponent("Projects", isDirectory: true) }

    /// An empty working folder for Claude Code and Codex, so they never pick up a project's
    /// instructions or files from wherever the app happened to be launched.
    static var runner: URL {
        let url = appSupport.appendingPathComponent("Runner", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

@Observable
final class LibraryStore {
    static let shared = LibraryStore()

    private(set) var projects: [Project] = []
    private(set) var loadError: String?

    @ObservationIgnored private var documents: [UUID: ProjectDocument] = [:]
    @ObservationIgnored let root: URL
    @ObservationIgnored private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    @ObservationIgnored private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    init(root: URL = StoragePaths.projects) {
        self.root = root
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        reload()
    }

    func folder(for id: UUID) -> URL {
        root.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    func reload() {
        let fm = FileManager.default
        let folders = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        var loaded: [Project] = []
        for folder in folders where folder.hasDirectoryPath || (try? folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            let file = folder.appendingPathComponent("project.json")
            guard let data = try? Data(contentsOf: file) else { continue }
            if let project = try? decoder.decode(Project.self, from: data) {
                loaded.append(project)
            }
        }
        // Prefer live documents, which may hold unsaved changes.
        projects = loaded.map { documents[$0.id]?.project ?? $0 }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    // MARK: Creating and removing

    @discardableResult
    func create(_ project: Project, starterTexts: [UUID: String] = [:]) -> Project {
        let folder = folder(for: project.id)
        let sectionsFolder = folder.appendingPathComponent("sections", isDirectory: true)
        try? FileManager.default.createDirectory(at: sectionsFolder, withIntermediateDirectories: true)
        for section in project.sections {
            let text = starterTexts[section.id] ?? ""
            try? Data(text.utf8).write(to: sectionsFolder.appendingPathComponent("\(section.id.uuidString).md"), options: .atomic)
        }
        write(project)
        projects.insert(project, at: 0)
        return project
    }

    func duplicate(_ id: UUID) {
        guard var copy = document(for: id)?.project else { return }
        let source = document(for: id)
        copy.id = UUID()
        copy.title = copy.displayTitle + " copy"
        copy.createdAt = Date()
        copy.updatedAt = Date()
        var texts: [UUID: String] = [:]
        var newSections: [ManuscriptSection] = []
        for section in copy.sections {
            var s = section
            s.id = UUID()
            texts[s.id] = source?.text(for: section.id) ?? ""
            newSections.append(s)
        }
        copy.sections = newSections
        copy.lastSection = nil
        create(copy, starterTexts: texts)
    }

    /// Moves a project to the Trash, so it can still be recovered from Finder.
    func moveToTrash(_ id: UUID) {
        documents[id]?.cancelPendingSave()
        documents[id] = nil
        let folder = folder(for: id)
        try? FileManager.default.trashItem(at: folder, resultingItemURL: nil)
        projects.removeAll { $0.id == id }
    }

    func revealInFinder(_ id: UUID) {
        NSWorkspace.shared.activateFileViewerSelecting([folder(for: id)])
    }

    // MARK: Documents

    func document(for id: UUID) -> ProjectDocument? {
        if let open = documents[id] { return open }
        let folder = folder(for: id)
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("project.json")),
              let project = try? decoder.decode(Project.self, from: data) else { return nil }
        var texts: [UUID: String] = [:]
        for section in project.sections {
            let url = folder.appendingPathComponent("sections/\(section.id.uuidString).md")
            texts[section.id] = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        }
        var chat: [ChatMessage] = []
        if let chatData = try? Data(contentsOf: folder.appendingPathComponent("companion.json")) {
            chat = (try? decoder.decode([ChatMessage].self, from: chatData)) ?? []
        }
        let document = ProjectDocument(project: project, texts: texts, chat: chat, folder: folder, store: self)
        documents[id] = document
        return document
    }

    func saveAll() {
        for document in documents.values { document.saveNow() }
    }

    // MARK: Writing

    func write(_ project: Project) {
        let folder = folder(for: project.id)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? encoder.encode(project) {
            try? data.write(to: folder.appendingPathComponent("project.json"), options: .atomic)
        }
        if let index = projects.firstIndex(where: { $0.id == project.id }) {
            projects[index] = project
        }
    }

    func writeChat(_ chat: [ChatMessage], for id: UUID) {
        let trimmed = Array(chat.suffix(200))
        if let data = try? encoder.encode(trimmed) {
            try? data.write(to: folder(for: id).appendingPathComponent("companion.json"), options: .atomic)
        }
    }

    var wordsToday: Int { projects.reduce(0) { $0 + $1.wordsToday } }
    var bestStreak: Int { projects.map(\.streak).max() ?? 0 }
}
