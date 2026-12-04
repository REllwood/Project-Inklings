import SwiftUI

struct EditorScreen: View {
    @Bindable var workspace: Workspace
    let sectionID: UUID
    @Environment(EditorSettings.self) private var settings

    private var document: ProjectDocument { workspace.document }

    var body: some View {
        let appearance = settings.appearance(indent: document.project.indentParagraphs && !document.kind.isSpoken)
        let background = Color(nsColor: appearance.palette.background)
        ZStack(alignment: .bottom) {
            ManuscriptEditor(document: document, sectionID: sectionID, controller: workspace.editor,
                             appearance: appearance, focusMode: workspace.focusMode,
                             typewriter: settings.typewriter || workspace.focusMode,
                             placeholder: placeholder)
                .id(sectionID)
                .ignoresSafeArea(.container, edges: .top)

            VStack(spacing: 8) {
                if let error = workspace.companion.ghostError {
                    InlineError(message: error) { workspace.companion.dismissGhostError() }
                        .frame(maxWidth: 520)
                        .padding(.horizontal, 20)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if workspace.editor.ghostVisible {
                    GhostHint(isWriting: workspace.companion.isBusy)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                StatusStrip(workspace: workspace, sectionID: sectionID, background: background)
            }
            .animation(.spring(duration: 0.3), value: workspace.editor.ghostVisible)
            .animation(.spring(duration: 0.3), value: workspace.companion.ghostError)
        }
        .pageTopFade(background)
    }

    private var placeholder: String {
        switch document.kind {
        case .speech: "Start with the moment you want the room to remember."
        case .novel, .shortStory: "Begin anywhere. The first line does not have to be perfect."
        case .nonfiction, .essay: "Start with what you most want the reader to understand."
        }
    }
}

/// Tells the author how to keep or dismiss a suggestion while it sits in the page.
private struct GhostHint: View {
    let isWriting: Bool

    var body: some View {
        HStack(spacing: 10) {
            if isWriting { ThinkingDots() } else { Image(systemName: "sparkles").foregroundStyle(Color.accentColor) }
            Text(isWriting ? "Writing a suggestion" : "Suggestion ready")
                .font(.callout.weight(.medium))
            Divider().frame(height: 14)
            KeyCap("tab")
            Text("Keep").font(.callout).foregroundStyle(.secondary)
            KeyCap("esc")
            Text("Dismiss").font(.callout).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isWriting ? "Writing a suggestion. Press Tab to keep it, or Escape to dismiss it." : "Suggestion ready. Press Tab to keep it, or Escape to dismiss it.")
    }
}

private struct KeyCap: View {
    let key: String
    init(_ key: String) { self.key = key }
    var body: some View {
        Text(key)
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Color.primary.opacity(0.12)))
    }
}

/// The pinned strip under the page. It sits on a solid background that fades softly into the
/// text, so lines scrolling beneath it never end at a hard edge.
private struct StatusStrip: View {
    let workspace: Workspace
    let sectionID: UUID
    let background: Color

    var body: some View {
        let document = workspace.document
        let words = document.words(in: sectionID)
        let total = document.totalWords
        HStack(spacing: 16) {
            Label("\(words.formatted()) words", systemImage: "text.alignleft")
            if workspace.editor.hasSelection {
                Text("\(workspace.editor.selectedWords.formatted()) selected")
            }
            Spacer()
            if document.kind.isSpoken {
                let target = document.project.targetMinutes
                Label(WordCounter.speakingTime(words: total) + " spoken" + (target > 0 ? " of \(target) min" : ""), systemImage: "waveform")
            } else {
                Text("\(WordCounter.readingTime(words: words)) read")
            }
            saveIndicator(document.saveState)
        }
        .font(.system(size: 11.5))
        .monospacedDigit()
        .foregroundStyle(.secondary)
        // Only the labels dim in focus mode. The band behind them stays solid.
        .opacity(workspace.focusMode ? 0.45 : 1)
        .padding(.horizontal, 22)
        .padding(.top, 6)
        .padding(.bottom, 9)
        .frame(maxWidth: .infinity)
        .background {
            // A solid colour under the whole strip, with the fade sitting above it.
            background
                .overlay(alignment: .top) {
                    LinearGradient(colors: [background.opacity(0), background], startPoint: .top, endPoint: .bottom)
                        .frame(height: 36)
                        .offset(y: -36)
                }
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder private func saveIndicator(_ state: ProjectDocument.SaveState) -> some View {
        switch state {
        case .saved: Label("Saved", systemImage: "checkmark.circle").labelStyle(.titleAndIcon)
        case .pending: Label("Saving", systemImage: "circle.dotted")
        case .failed(let message): Label("Not saved", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange).help(message)
        }
    }
}
