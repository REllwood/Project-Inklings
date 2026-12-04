import Foundation
import Observation

/// An open project: its structure, the text of every section, and autosave.
@Observable
final class ProjectDocument {
    enum SaveState: Equatable { case saved, pending, failed(String) }

    var project: Project {
        didSet { if !isApplyingSilently { scheduleSave() } }
    }
    var chat: [ChatMessage] {
        didSet { chatDirty = true; scheduleSave() }
    }
    private(set) var wordCounts: [UUID: Int] = [:]
    private(set) var saveState: SaveState = .saved

    /// Live text lives here so the companion always sees the latest words. It is not observed,
    /// so typing does not redraw every view that reads the document.
    @ObservationIgnored private var texts: [UUID: String]
    @ObservationIgnored private var dirtyTexts: Set<UUID> = []
    @ObservationIgnored private var chatDirty = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var countTask: Task<Void, Never>?
    @ObservationIgnored private var isApplyingSilently = false
    @ObservationIgnored private weak var store: LibraryStore?
    @ObservationIgnored let folder: URL
    /// Remembered caret positions per section for this session.
    @ObservationIgnored var selections: [UUID: NSRange] = [:]

    init(project: Project, texts: [UUID: String], chat: [ChatMessage], folder: URL, store: LibraryStore) {
        self.project = project
        self.texts = texts
        self.chat = chat
        self.folder = folder
        self.store = store
        for (id, text) in texts { wordCounts[id] = WordCounter.count(text) }
        startDayIfNeeded()
    }

    var id: UUID { project.id }
    var kind: ProjectKind { project.kind }
    var totalWords: Int { project.sections.reduce(0) { $0 + (wordCounts[$1.id] ?? 0) } }

    func section(_ id: UUID) -> ManuscriptSection? { project.sections.first { $0.id == id } }
    func sectionIndex(_ id: UUID) -> Int? { project.sections.firstIndex { $0.id == id } }
    func entry(_ id: UUID) -> BibleEntry? { project.bible.first { $0.id == id } }
    func text(for id: UUID) -> String { texts[id] ?? "" }
    func words(in id: UUID) -> Int { wordCounts[id] ?? 0 }

    // MARK: Editing text

    func setText(_ text: String, for id: UUID) {
        guard texts[id] != text else { return }
        texts[id] = text
        dirtyTexts.insert(id)
        saveState = .pending
        scheduleCount(for: id)
        scheduleSave()
    }

    private func scheduleCount(for id: UUID) {
        countTask?.cancel()
        countTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            guard let self, !Task.isCancelled else { return }
            self.wordCounts[id] = WordCounter.count(self.texts[id] ?? "")
            self.recordProgress()
        }
    }

    private func startDayIfNeeded() {
        let key = DayKey.today
        if project.dayStarts[key] == nil {
            isApplyingSilently = true
            project.dayStarts[key] = totalWords
            isApplyingSilently = false
        }
    }

    private func recordProgress() {
        startDayIfNeeded()
        let key = DayKey.today
        let start = project.dayStarts[key] ?? totalWords
        let written = max(0, totalWords - start)
        if project.dayWritten[key] != written || project.cachedWordCount != totalWords {
            project.dayWritten[key] = written
            project.cachedWordCount = totalWords
        }
    }

    // MARK: Structure

    @discardableResult
    func addSection(after id: UUID? = nil, title: String? = nil) -> UUID {
        let number = project.sections.count + 1
        let section = ManuscriptSection(title: title ?? "\(project.kind.sectionNoun) \(number)")
        if let id, let index = sectionIndex(id) {
            project.sections.insert(section, at: index + 1)
        } else {
            project.sections.append(section)
        }
        texts[section.id] = ""
        wordCounts[section.id] = 0
        dirtyTexts.insert(section.id)
        return section.id
    }

    func deleteSection(_ id: UUID) {
        guard let index = sectionIndex(id) else { return }
        project.sections.remove(at: index)
        // Keep the words: move the file into the project's own trash folder.
        let fm = FileManager.default
        let source = folder.appendingPathComponent("sections/\(id.uuidString).md")
        let trash = folder.appendingPathComponent("deleted", isDirectory: true)
        try? fm.createDirectory(at: trash, withIntermediateDirectories: true)
        saveText(id)
        try? fm.moveItem(at: source, to: trash.appendingPathComponent("\(id.uuidString).md"))
        texts[id] = nil
        wordCounts[id] = nil
        dirtyTexts.remove(id)
        recordProgress()
    }

    func moveSections(from offsets: IndexSet, to destination: Int) {
        project.sections.move(fromOffsets: offsets, toOffset: destination)
    }

    func updateSection(_ id: UUID, _ change: (inout ManuscriptSection) -> Void) {
        guard let index = sectionIndex(id) else { return }
        change(&project.sections[index])
    }

    @discardableResult
    func addEntry(kind: BibleKind, name: String = "", details: String = "") -> UUID {
        let entry = BibleEntry(kind: kind, name: name, details: details)
        project.bible.append(entry)
        return entry.id
    }

    func updateEntry(_ id: UUID, _ change: (inout BibleEntry) -> Void) {
        guard let index = project.bible.firstIndex(where: { $0.id == id }) else { return }
        change(&project.bible[index])
    }

    func deleteEntry(_ id: UUID) {
        project.bible.removeAll { $0.id == id }
    }

    // MARK: Saving

    private func scheduleSave() {
        saveState = .pending
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard let self, !Task.isCancelled else { return }
            self.saveNow()
        }
    }

    func cancelPendingSave() {
        saveTask?.cancel()
        saveTask = nil
    }

    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        for id in project.sections.map(\.id) {
            wordCounts[id] = WordCounter.count(texts[id] ?? "")
        }
        isApplyingSilently = true
        recordProgress()
        isApplyingSilently = false
        var failure: String?
        for id in dirtyTexts {
            if let error = saveText(id) { failure = error }
        }
        dirtyTexts.removeAll()
        isApplyingSilently = true
        project.updatedAt = Date()
        isApplyingSilently = false
        store?.write(project)
        if chatDirty {
            store?.writeChat(chat, for: project.id)
            chatDirty = false
        }
        saveState = failure.map { .failed($0) } ?? .saved
    }

    @discardableResult
    private func saveText(_ id: UUID) -> String? {
        guard let text = texts[id] else { return nil }
        let sections = folder.appendingPathComponent("sections", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: sections, withIntermediateDirectories: true)
            try Data(text.utf8).write(to: sections.appendingPathComponent("\(id.uuidString).md"), options: .atomic)
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
