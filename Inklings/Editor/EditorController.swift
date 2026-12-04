import AppKit
import Observation

/// What the companion can see of the page at one moment.
struct EditorSnapshot {
    let sectionID: UUID
    let text: String
    let selection: NSRange
    /// The selection, or the paragraph around the cursor when nothing is selected.
    let target: NSRange
    var hasSelection: Bool { selection.length > 0 }

    private var ns: NSString { text as NSString }
    var selectedText: String { hasSelection ? ns.substring(with: selection) : "" }
    var targetText: String { ns.substring(with: target) }
    var textBeforeCursor: String { ns.substring(to: NSMaxRange(selection)) }
    var textAfterCursor: String { ns.substring(from: NSMaxRange(selection)) }
    var textBeforeTarget: String { ns.substring(to: target.location) }
    var textAfterTarget: String { ns.substring(from: NSMaxRange(target)) }
}

enum EditorAction {
    case continueWriting
    case write(WriteAction)
    case ask
    case ideas
    case review
}

/// Connects the companion to the text view without either knowing much about the other.
@Observable
final class EditorController {
    @ObservationIgnored private(set) weak var textView: ManuscriptTextView?
    private(set) var sectionID: UUID?
    private(set) var selectedWords = 0
    private(set) var selectionPreview = ""
    private(set) var ghostVisible = false

    @ObservationIgnored var onAction: ((EditorAction) -> Void)?
    @ObservationIgnored var onGhostInterrupted: (() -> Void)?
    @ObservationIgnored var pendingReveal: (section: UUID, quote: String)?
    @ObservationIgnored private var pendingWork: [(section: UUID, work: () -> Void)] = []

    /// Runs `work` now if `section` is on the page, or as soon as it is opened.
    func whenShowing(_ section: UUID, _ work: @escaping () -> Void) {
        if sectionID == section, textView != nil { work() } else { pendingWork.append((section, work)) }
    }

    var hasSelection: Bool { selectedWords > 0 }

    func attach(_ textView: ManuscriptTextView, sectionID: UUID) {
        self.textView = textView
        self.sectionID = sectionID
        textView.onGhostInterrupted = { [weak self] in self?.onGhostInterrupted?() }
        textView.onGhostStateChanged = { [weak self] visible in self?.ghostVisible = visible }
        selectionChanged()
        if let pending = pendingReveal, pending.section == sectionID {
            pendingReveal = nil
            DispatchQueue.main.async { [weak self] in _ = self?.reveal(quote: pending.quote) }
        }
        let ready = pendingWork.filter { $0.section == sectionID }
        pendingWork.removeAll { $0.section == sectionID }
        if !ready.isEmpty {
            DispatchQueue.main.async { ready.forEach { $0.work() } }
        }
    }

    func detach(_ textView: ManuscriptTextView) {
        guard self.textView === textView else { return }
        self.textView = nil
        sectionID = nil
        ghostVisible = false
        selectedWords = 0
        selectionPreview = ""
    }

    func selectionChanged() {
        guard let textView else { return }
        let range = textView.selectedRange()
        if range.length > 0 {
            let text = (textView.string as NSString).substring(with: range)
            selectedWords = WordCounter.count(text)
            selectionPreview = String(text.prefix(140)).replacingOccurrences(of: "\n", with: " ")
        } else {
            selectedWords = 0
            selectionPreview = ""
        }
    }

    func snapshot() -> EditorSnapshot? {
        guard let textView, let sectionID else { return nil }
        var text = textView.string
        var selection = textView.selectedRange()
        if let ghost = textView.ghostRange {
            text = (text as NSString).replacingCharacters(in: ghost, with: "")
            selection = NSRange(location: min(selection.location, ghost.location), length: 0)
        }
        let ns = text as NSString
        selection.location = min(selection.location, ns.length)
        selection.length = min(selection.length, ns.length - selection.location)
        var target = selection
        if selection.length == 0, ns.length > 0 {
            target = ns.paragraphRange(for: NSRange(location: min(selection.location, ns.length - 1), length: 0))
            // Leave the line break out of the target.
            while target.length > 0, let scalar = Unicode.Scalar(ns.character(at: NSMaxRange(target) - 1)),
                  CharacterSet.newlines.contains(scalar) {
                target.length -= 1
            }
        }
        return EditorSnapshot(sectionID: sectionID, text: text, selection: selection, target: target)
    }

    // MARK: Changing the page

    /// Replaces a passage, if it is still there. Returns false when the author has changed it since.
    @discardableResult
    func replace(_ range: NSRange, expected: String, with text: String, in section: UUID) -> Bool {
        guard let textView, sectionID == section else { return false }
        textView.rejectGhost()
        let ns = textView.string as NSString
        var target = range
        if NSMaxRange(range) > ns.length || ns.substring(with: range) != expected {
            let found = ns.range(of: expected)
            guard found.location != NSNotFound, !expected.isEmpty else { return false }
            target = found
        }
        textView.replaceUndoably(target, with: text)
        let inserted = NSRange(location: target.location, length: (text as NSString).length)
        textView.setSelectedRange(inserted)
        textView.scrollRangeToVisible(inserted)
        textView.showFindIndicator(for: inserted)
        return true
    }

    func insertAfter(_ range: NSRange, text: String, in section: UUID) -> Bool {
        guard let textView, sectionID == section else { return false }
        textView.rejectGhost()
        let ns = textView.string as NSString
        let location = min(NSMaxRange(range), ns.length)
        let insertion = "\n\n" + text.trimmingCharacters(in: .whitespacesAndNewlines)
        textView.replaceUndoably(NSRange(location: location, length: 0), with: insertion)
        let inserted = NSRange(location: location + 2, length: (insertion as NSString).length - 2)
        textView.setSelectedRange(inserted)
        textView.scrollRangeToVisible(inserted)
        return true
    }

    func insertAtCursor(_ text: String) {
        guard let textView else { return }
        textView.rejectGhost()
        let range = textView.selectedRange()
        textView.replaceUndoably(range, with: text)
        textView.window?.makeFirstResponder(textView)
    }

    @discardableResult
    func reveal(quote: String) -> Bool {
        guard let textView, !quote.isEmpty else { return false }
        let ns = textView.string as NSString
        let cleaned = quote.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”'‘’ .…"))
        var found = ns.range(of: cleaned, options: [.caseInsensitive, .diacriticInsensitive])
        if found.location == NSNotFound, cleaned.count > 24 {
            found = ns.range(of: String(cleaned.prefix(24)), options: [.caseInsensitive, .diacriticInsensitive])
        }
        guard found.location != NSNotFound else { return false }
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(found)
        textView.scrollRangeToVisible(found)
        textView.showFindIndicator(for: found)
        return true
    }

    func focusPage() {
        guard let textView else { return }
        textView.window?.makeFirstResponder(textView)
    }

    // MARK: Ghost text

    func beginGhost() { textView?.beginGhost() }
    func updateGhost(_ text: String) { textView?.updateGhost(text) }
    func acceptGhost() { textView?.acceptGhost() }
    func rejectGhost() { textView?.rejectGhost() }

    // MARK: Reading aloud

    func setSpokenRange(_ range: NSRange?) { textView?.setSpokenRange(range) }
}
