import AppKit
import Observation
import SwiftUI

enum SidebarItem: Hashable {
    case overview
    case section(UUID)
    case entry(UUID)
}

/// Everything one project window needs: the document, the page, the companion and the window's
/// own dialog presenter.
@Observable
final class Workspace {
    let document: ProjectDocument
    let editor = EditorController()
    let readAloud = ReadAloud()
    let dialogs = DialogPresenter()
    @ObservationIgnored private(set) var companion: Companion!

    var selection: SidebarItem? {
        didSet {
            if case .section(let id) = selection { document.project.lastSection = id }
        }
    }
    var showCompanion = true
    var focusMode = false
    var columnVisibility: NavigationSplitViewVisibility = .all
    @ObservationIgnored private var stateBeforeFocus: (NavigationSplitViewVisibility, Bool)?

    init(document: ProjectDocument) {
        self.document = document
        let first = document.project.lastSection.flatMap { id in document.section(id) != nil ? id : nil }
            ?? document.project.sections.first?.id
        selection = first.map { .section($0) } ?? .overview
        companion = Companion(document: document, editor: editor)
        companion.workspace = self
        editor.onAction = { [weak self] action in self?.companion.handle(action) }
    }

    var currentSectionID: UUID? {
        if case .section(let id) = selection { return id }
        return nil
    }

    // MARK: Navigation

    func open(section id: UUID) {
        selection = .section(id)
    }

    func show(_ tab: CompanionTab) {
        showCompanion = true
        companion.tab = tab
    }

    func askCompanion() {
        show(.chat)
        companion.includePage = true
    }

    // MARK: Structure

    func addSection() {
        let id = document.addSection(after: currentSectionID)
        selection = .section(id)
    }

    func confirmDeleteSection(_ id: UUID) {
        guard let section = document.section(id) else { return }
        let words = document.words(in: id)
        let noun = document.kind.sectionNoun.lowercased()
        dialogs.confirm("Delete \"\(section.title.isEmpty ? "Untitled" : section.title)\"?",
                        message: words > 0
                            ? "This \(noun) has \(words.formatted()) words. Its text is kept in the project's deleted folder, so it can be recovered from Finder."
                            : "This \(noun) is empty.",
                        confirmTitle: "Delete", icon: "trash", destructive: true) { [weak self] in
            guard let self else { return }
            let index = self.document.sectionIndex(id) ?? 0
            self.document.deleteSection(id)
            let sections = self.document.project.sections
            if sections.isEmpty {
                self.selection = .overview
            } else if self.currentSectionID == id || self.currentSectionID == nil {
                self.selection = .section(sections[min(index, sections.count - 1)].id)
            }
        }
    }

    func addEntry(_ kind: BibleKind) {
        let id = document.addEntry(kind: kind)
        selection = .entry(id)
    }

    func confirmDeleteEntry(_ id: UUID) {
        guard let entry = document.entry(id) else { return }
        dialogs.confirm("Delete \"\(entry.name.isEmpty ? "this entry" : entry.name)\"?",
                        message: "It will be removed from your \(document.kind.bibleTitle.lowercased()). The manuscript is not changed.",
                        confirmTitle: "Delete", icon: "trash", destructive: true) { [weak self] in
            guard let self else { return }
            if self.selection == .entry(id) { self.selection = self.document.project.sections.first.map { .section($0.id) } ?? .overview }
            if self.companion.persona == id { self.companion.endInterview() }
            self.document.deleteEntry(id)
        }
    }

    // MARK: Modes

    func toggleFocus() {
        withAnimation(.easeInOut(duration: 0.25)) {
            if focusMode {
                focusMode = false
                if let (visibility, companion) = stateBeforeFocus {
                    columnVisibility = visibility
                    showCompanion = companion
                }
                stateBeforeFocus = nil
            } else {
                stateBeforeFocus = (columnVisibility, showCompanion)
                focusMode = true
                columnVisibility = .detailOnly
                showCompanion = false
            }
        }
    }

    func toggleReadAloud() {
        readAloud.toggle(editor: editor)
    }

    func export(_ format: ExportFormat) {
        Exporter.export(document, as: format, from: NSApp.keyWindow)
    }
}
