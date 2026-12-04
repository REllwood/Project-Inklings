import AppKit
import SwiftUI

struct ManuscriptEditor: NSViewRepresentable {
    let document: ProjectDocument
    let sectionID: UUID
    let controller: EditorController
    let appearance: EditorAppearance
    let focusMode: Bool
    let typewriter: Bool
    let placeholder: String

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.scrollerStyle = .overlay
        scrollView.automaticallyAdjustsContentInsets = true

        let textView = ManuscriptTextView(usingTextLayoutManager: false)
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.lineFragmentPadding = 6
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.isContinuousSpellCheckingEnabled = true
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticTextReplacementEnabled = true
        textView.smartInsertDeleteEnabled = true
        textView.usesFontPanel = false
        textView.allowsDocumentBackgroundColorChange = false
        textView.placeholder = placeholder
        scrollView.documentView = textView

        let coordinator = context.coordinator
        coordinator.textView = textView
        apply(appearance, to: textView, coordinator: coordinator, restyle: false)

        textView.string = document.text(for: sectionID)
        coordinator.styler.styleAll(textView.textStorage!)
        textView.textStorage?.delegate = coordinator
        textView.delegate = coordinator

        let header = NSHostingView(rootView: SectionHeader(document: document, sectionID: sectionID, appearance: appearance))
        header.sizingOptions = []
        textView.headerView = header
        textView.headerHeight = 210
        textView.focusMode = focusMode
        textView.typewriter = typewriter

        controller.attach(textView, sectionID: sectionID)

        let length = (textView.string as NSString).length
        let saved = document.selections[sectionID]
        let selection = saved.flatMap { NSMaxRange($0) <= length ? $0 : nil } ?? NSRange(location: length, length: 0)
        textView.setSelectedRange(selection)
        DispatchQueue.main.async {
            if saved != nil || length > 1200 { textView.scrollRangeToVisible(selection) }
            textView.window?.makeFirstResponder(textView)
            textView.refreshTemporaryAttributes()
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        guard let textView = coordinator.textView else { return }
        if textView.appearanceConfig != appearance {
            apply(appearance, to: textView, coordinator: coordinator, restyle: true)
            (textView.headerView as? NSHostingView<SectionHeader>)?.rootView =
                SectionHeader(document: document, sectionID: sectionID, appearance: appearance)
        }
        textView.placeholder = placeholder
        textView.focusMode = focusMode
        textView.typewriter = typewriter
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        guard let textView = coordinator.textView else { return }
        textView.rejectGhost()
        coordinator.parent.document.selections[coordinator.parent.sectionID] = textView.selectedRange()
        coordinator.parent.controller.detach(textView)
    }

    private func apply(_ appearance: EditorAppearance, to textView: ManuscriptTextView, coordinator: Coordinator, restyle: Bool) {
        let palette = appearance.palette
        let styler = MarkdownStyler(appearance: appearance)
        coordinator.styler = styler
        textView.appearanceConfig = appearance
        textView.typingAttributes = styler.typingAttributes
        textView.insertionPointColor = palette.accent
        textView.selectedTextAttributes = [.backgroundColor: palette.selection]
        textView.isAutomaticQuoteSubstitutionEnabled = appearance.smartQuotes
        textView.isAutomaticDashSubstitutionEnabled = appearance.smartQuotes
        if restyle, let storage = textView.textStorage { styler.styleAll(storage) }
        textView.updateInsets()
        textView.refreshTemporaryAttributes()
        textView.needsDisplay = true
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, NSTextViewDelegate, NSTextStorageDelegate {
        var parent: ManuscriptEditor
        weak var textView: ManuscriptTextView?
        var styler: MarkdownStyler
        /// The page's own undo history, so undo never reaches into another chapter or the chat box.
        let undoManager = UndoManager()

        init(_ parent: ManuscriptEditor) {
            self.parent = parent
            self.styler = MarkdownStyler(appearance: parent.appearance)
        }

        func undoManager(for view: NSTextView) -> UndoManager? { undoManager }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            var text = textView.string
            if let ghost = textView.ghostRange { text = (text as NSString).replacingCharacters(in: ghost, with: "") }
            parent.document.setText(text, for: parent.sectionID)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let textView else { return }
            if textView.focusMode || textView.hasGhost { textView.refreshTemporaryAttributes() }
            parent.controller.selectionChanged()
            parent.document.selections[parent.sectionID] = textView.selectedRange()
            if textView.typewriter { textView.centerCaret() }
        }

        nonisolated func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions,
                                     range editedRange: NSRange, changeInLength delta: Int) {
            guard editedMask.contains(.editedCharacters) else { return }
            // Text views edit their storage on the main thread only.
            nonisolated(unsafe) let storage = textStorage
            MainActor.assumeIsolated {
                styler.style(storage, around: editedRange)
            }
        }

        func textView(_ view: NSTextView, menu: NSMenu, for event: NSEvent, at charIndex: Int) -> NSMenu? {
            let kind = parent.document.kind
            let controller = parent.controller
            let submenu = NSMenu()
            let coach = AISettings.shared.coachOnly
            if !coach {
                submenu.addItem(MenuAction.item("Continue writing", symbol: "text.append") { controller.onAction?(.continueWriting) })
            }
            for action in WriteAction.menuActions(for: kind, coachOnly: coach) {
                submenu.addItem(MenuAction.item(action.title, symbol: action.icon) { controller.onAction?(.write(action)) })
            }
            submenu.addItem(.separator())
            submenu.addItem(MenuAction.item("Ask about this...", symbol: "bubble.left.and.text.bubble.right") { controller.onAction?(.ask) })
            submenu.addItem(MenuAction.item("Brainstorm from here", symbol: "lightbulb") { controller.onAction?(.ideas) })
            submenu.addItem(MenuAction.item("Review this chapter", symbol: "checklist") { controller.onAction?(.review) })

            let root = NSMenuItem(title: "Companion", action: nil, keyEquivalent: "")
            root.image = NSImage(systemSymbolName: "sparkles", accessibilityDescription: nil)
            root.submenu = submenu
            menu.insertItem(root, at: 0)
            menu.insertItem(.separator(), at: 1)
            return menu
        }
    }
}

/// Lets a menu item run a closure.
final class MenuAction: NSObject {
    private let handler: () -> Void
    init(_ handler: @escaping () -> Void) { self.handler = handler }
    @objc func run() { handler() }

    static func item(_ title: String, symbol: String, handler: @escaping () -> Void) -> NSMenuItem {
        let action = MenuAction(handler)
        let item = NSMenuItem(title: title, action: #selector(run), keyEquivalent: "")
        item.target = action
        item.representedObject = action
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        return item
    }
}

/// The chapter number and title at the top of the page.
struct SectionHeader: View {
    @Bindable var document: ProjectDocument
    let sectionID: UUID
    let appearance: EditorAppearance

    var body: some View {
        let palette = appearance.palette
        VStack(spacing: 14) {
            Text(label.uppercased())
                .font(.system(size: 11, weight: .semibold))
                .tracking(2.6)
                .foregroundStyle(Color(nsColor: palette.accent))
            TextField("Untitled", text: titleBinding, axis: .vertical)
                .textFieldStyle(.plain)
                .font(appearance.swiftUIFont(scale: 1.9))
                .multilineTextAlignment(.center)
                .foregroundStyle(Color(nsColor: palette.text))
                .lineLimit(1...3)
                .accessibilityLabel("\(document.kind.sectionNoun) title")
            Capsule()
                .fill(Color(nsColor: palette.marker))
                .frame(width: 36, height: 2)
        }
        .frame(maxWidth: max(320, appearance.columnWidth - 40))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 26)
    }

    private var label: String {
        let number = (document.sectionIndex(sectionID) ?? 0) + 1
        return "\(document.kind.sectionNoun) \(number)"
    }

    private var titleBinding: Binding<String> {
        Binding(
            get: { document.section(sectionID)?.title ?? "" },
            set: { newValue in document.updateSection(sectionID) { $0.title = newValue.replacingOccurrences(of: "\n", with: " ") } }
        )
    }
}
