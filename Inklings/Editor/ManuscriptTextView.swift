import AppKit

/// The page. A plain-text view laid out as a centred column, with a chapter header above the
/// text, a focus mode that dims everything but the current paragraph, and ghost text: a
/// suggestion from the companion that sits in the page until you accept it with Tab or dismiss
/// it with Escape. Ghost text never enters the saved manuscript or the undo history until accepted.
final class ManuscriptTextView: NSTextView {
    var appearanceConfig: EditorAppearance?
    var headerView: NSView? {
        didSet {
            oldValue?.removeFromSuperview()
            if let headerView { addSubview(headerView) }
            updateInsets()
        }
    }
    var headerHeight: CGFloat = 0 { didSet { updateInsets() } }
    var placeholder = ""
    var typewriter = false { didSet { if typewriter != oldValue { updateInsets(); centerCaret(animated: false) } } }
    var focusMode = false { didSet { if focusMode != oldValue { refreshTemporaryAttributes() } } }

    /// Called when the author interrupts a suggestion by typing, clicking or undoing.
    var onGhostInterrupted: (() -> Void)?
    /// Called whenever ghost text appears, is accepted or is dismissed.
    var onGhostStateChanged: ((Bool) -> Void)?

    private(set) var ghostRange: NSRange?
    private var ghostNeedsLeadingSpace = false
    private var spokenRange: NSRange?
    private var topPadding: CGFloat = 0

    // MARK: Layout

    override var textContainerOrigin: NSPoint {
        NSPoint(x: textContainerInset.width, y: topPadding)
    }

    override func setFrameSize(_ newSize: NSSize) {
        let widthChanged = abs(newSize.width - frame.width) > 0.5
        super.setFrameSize(newSize)
        if widthChanged { updateInsets() }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        updateInsets()
    }

    func updateInsets() {
        let column = appearanceConfig?.columnWidth ?? 680
        let horizontal = max(44, (bounds.width - column) / 2)
        let visibleHeight = enclosingScrollView?.contentView.bounds.height ?? 800
        topPadding = headerHeight + 18
        let bottom = typewriter ? max(240, visibleHeight * 0.5) : 220
        let inset = NSSize(width: horizontal, height: (topPadding + bottom) / 2)
        if textContainerInset != inset {
            textContainerInset = inset
            invalidateTextContainerOrigin()
        }
        headerView?.frame = NSRect(x: 0, y: 0, width: bounds.width, height: headerHeight)
    }

    // MARK: Placeholder

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !placeholder.isEmpty, let config = appearanceConfig else { return }
        let padding = textContainer?.lineFragmentPadding ?? 5
        let attributes: [NSAttributedString.Key: Any] = [
            .font: config.bodyFont.adding(.italic),
            .foregroundColor: config.palette.marker,
        ]
        let rect = NSRect(x: textContainerOrigin.x + padding, y: textContainerOrigin.y,
                          width: (textContainer?.size.width ?? 600) - padding * 2, height: config.fontSize * 4)
        (placeholder as NSString).draw(in: rect, withAttributes: attributes)
    }

    override func didChangeText() {
        super.didChangeText()
        if string.isEmpty || string.count < 3 { needsDisplay = true }
    }

    // MARK: Keyboard and mouse

    override func keyDown(with event: NSEvent) {
        if ghostRange != nil {
            let key = event.charactersIgnoringModifiers ?? ""
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if event.keyCode == 48, flags.isEmpty { // Tab
                onGhostInterrupted?()
                acceptGhost()
                return
            }
            if event.keyCode == 53 { // Escape
                onGhostInterrupted?()
                rejectGhost()
                return
            }
            if !(flags.contains(.command) && ["c", "a"].contains(key)) {
                onGhostInterrupted?()
                rejectGhost()
            }
        }
        super.keyDown(with: event)
    }

    /// The one gate every edit passes through, whether typed, pasted, dropped, dictated or chosen
    /// from a menu. A live suggestion is removed before the edit lands, so it can never end up in
    /// the saved text. Edits after the suggestion's start are refused, because removing it moves them.
    override func shouldChangeText(in affectedCharRange: NSRange, replacementString: String?) -> Bool {
        if let ghost = ghostRange {
            onGhostInterrupted?()
            let safe = NSMaxRange(affectedCharRange) <= ghost.location
            removeGhostSilently(moveCaret: false)
            onGhostStateChanged?(false)
            if !safe { return false }
        }
        return super.shouldChangeText(in: affectedCharRange, replacementString: replacementString)
    }

    override func mouseDown(with event: NSEvent) {
        if ghostRange != nil {
            onGhostInterrupted?()
            rejectGhost()
        }
        super.mouseDown(with: event)
    }

    @objc func undo(_ sender: Any?) {
        if ghostRange != nil { onGhostInterrupted?(); rejectGhost(); return }
        undoManager?.undo()
    }

    @objc func redo(_ sender: Any?) {
        if ghostRange != nil { onGhostInterrupted?(); rejectGhost() }
        undoManager?.redo()
    }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(undo(_:)) { return ghostRange != nil || (undoManager?.canUndo ?? false) }
        if item.action == #selector(redo(_:)) { return undoManager?.canRedo ?? false }
        return super.validateUserInterfaceItem(item)
    }

    // MARK: Ghost text

    var hasGhost: Bool { ghostRange != nil }

    func beginGhost() {
        rejectGhost()
        let selection = selectedRange()
        let location = NSMaxRange(selection)
        setSelectedRange(NSRange(location: location, length: 0))
        ghostRange = NSRange(location: location, length: 0)
        let ns = string as NSString
        if location > 0 {
            let previous = ns.character(at: location - 1)
            ghostNeedsLeadingSpace = !(CharacterSet.whitespacesAndNewlines.contains(Unicode.Scalar(previous) ?? " "))
        } else {
            ghostNeedsLeadingSpace = false
        }
        onGhostStateChanged?(true)
    }

    func updateGhost(_ suggestion: String) {
        guard var range = ghostRange, let storage = textStorage else { return }
        var text = Self.cleanSuggestion(suggestion)
        if text.isEmpty { return }
        if ghostNeedsLeadingSpace, let first = text.unicodeScalars.first,
           !CharacterSet.whitespacesAndNewlines.contains(first),
           !CharacterSet.punctuationCharacters.contains(first) {
            text = " " + text
        }
        undoManager?.disableUndoRegistration()
        storage.replaceCharacters(in: range, with: NSAttributedString(string: text, attributes: typingAttributes))
        undoManager?.enableUndoRegistration()
        range.length = (text as NSString).length
        ghostRange = range
        setSelectedRange(NSRange(location: range.location, length: 0))
        refreshTemporaryAttributes()
        scrollRangeToVisible(NSRange(location: NSMaxRange(range), length: 0))
    }

    /// Makes the suggestion part of the manuscript, as one step the author can undo.
    func acceptGhost() {
        guard let range = ghostRange, let storage = textStorage else { return }
        let text = (storage.string as NSString).substring(with: range)
        removeGhostSilently()
        if !text.isEmpty {
            replaceUndoably(NSRange(location: range.location, length: 0), with: text)
            setSelectedRange(NSRange(location: range.location + (text as NSString).length, length: 0))
        }
        onGhostStateChanged?(false)
    }

    func rejectGhost() {
        guard ghostRange != nil else { return }
        removeGhostSilently()
        onGhostStateChanged?(false)
    }

    private func removeGhostSilently(moveCaret: Bool = true) {
        guard let range = ghostRange, let storage = textStorage else { return }
        ghostRange = nil
        undoManager?.disableUndoRegistration()
        if NSMaxRange(range) <= storage.length {
            storage.replaceCharacters(in: range, with: "")
        }
        undoManager?.enableUndoRegistration()
        if moveCaret { setSelectedRange(NSRange(location: min(range.location, storage.length), length: 0)) }
        refreshTemporaryAttributes()
    }

    static func cleanSuggestion(_ raw: String) -> String {
        var text = raw
        if text.hasPrefix("```") {
            text = text.components(separatedBy: "\n").dropFirst().joined(separator: "\n")
        }
        if let fence = text.range(of: "```") { text = String(text[..<fence.lowerBound]) }
        return text.replacingOccurrences(of: "\r", with: "")
    }

    // MARK: Undoable edits from the companion

    func replaceUndoably(_ range: NSRange, with text: String) {
        guard let storage = textStorage, NSMaxRange(range) <= storage.length else { return }
        if shouldChangeText(in: range, replacementString: text) {
            storage.replaceCharacters(in: range, with: NSAttributedString(string: text, attributes: typingAttributes))
            didChangeText()
            breakUndoCoalescing()
        }
    }

    // MARK: Focus, reading aloud and typewriter scrolling

    func setSpokenRange(_ range: NSRange?) {
        spokenRange = range
        refreshTemporaryAttributes()
        if let range { scrollRangeToVisible(range) }
    }

    func refreshTemporaryAttributes() {
        guard let layoutManager, let storage = textStorage, let config = appearanceConfig else { return }
        let full = NSRange(location: 0, length: storage.length)
        layoutManager.removeTemporaryAttribute(.foregroundColor, forCharacterRange: full)
        layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: full)
        guard storage.length > 0 else { return }
        let palette = config.palette
        if focusMode {
            let current = (storage.string as NSString).paragraphRange(for: selectedRange())
            if current.location > 0 {
                layoutManager.addTemporaryAttribute(.foregroundColor, value: palette.dimmed,
                                                    forCharacterRange: NSRange(location: 0, length: current.location))
            }
            let end = NSMaxRange(current)
            if end < storage.length {
                layoutManager.addTemporaryAttribute(.foregroundColor, value: palette.dimmed,
                                                    forCharacterRange: NSRange(location: end, length: storage.length - end))
            }
        }
        if let ghost = ghostRange, NSMaxRange(ghost) <= storage.length {
            layoutManager.addTemporaryAttribute(.foregroundColor, value: palette.ghost, forCharacterRange: ghost)
        }
        if let spoken = spokenRange, NSMaxRange(spoken) <= storage.length {
            layoutManager.addTemporaryAttribute(.backgroundColor, value: palette.spoken, forCharacterRange: spoken)
        }
    }

    func centerCaret(animated: Bool = true) {
        guard typewriter, let layoutManager, let textContainer, let scrollView = enclosingScrollView else { return }
        let location = min(selectedRange().location, (string as NSString).length)
        var lineRect: NSRect
        if location >= (string as NSString).length, layoutManager.extraLineFragmentTextContainer != nil {
            lineRect = layoutManager.extraLineFragmentRect
        } else {
            let glyph = layoutManager.glyphIndexForCharacter(at: max(0, min(location, (string as NSString).length - 1)))
            lineRect = layoutManager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        }
        _ = textContainer
        let caretY = lineRect.midY + textContainerOrigin.y
        let clip = scrollView.contentView
        let targetY = max(-clip.contentInsets.top, caretY - clip.bounds.height / 2)
        let target = NSPoint(x: clip.bounds.origin.x, y: targetY)
        if abs(clip.bounds.origin.y - targetY) < 1 { return }
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.14
                clip.animator().setBoundsOrigin(target)
            }
        } else {
            clip.setBoundsOrigin(target)
        }
        scrollView.reflectScrolledClipView(clip)
    }
}
