import SwiftUI

struct ChatTab: View {
    @Bindable var companion: Companion
    @FocusState private var composerFocused: Bool

    private var document: ProjectDocument { companion.document }

    var body: some View {
        VStack(spacing: 0) {
            messages
                .fadeEdges(bottom: 20)
            composer
        }
        .onChange(of: companion.tab) { if companion.tab == .chat { composerFocused = true } }
    }

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if document.chat.isEmpty && companion.streamingReply == nil {
                        ChatWelcome(companion: companion)
                    }
                    ForEach(document.chat) { message in
                        MessageView(message: message, companion: companion)
                            .id(message.id)
                    }
                    if let reply = companion.streamingReply {
                        MessageView(message: ChatMessage(role: .assistant, text: reply), companion: companion, isStreaming: true)
                            .id("streaming")
                    }
                    if let error = companion.chatError {
                        InlineError(message: error) { companion.dismissChatError() }
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                // Room for the fade above the composer, so the last line is never faded at rest.
                .padding(.bottom, 22)
            }
            .defaultScrollAnchor(.bottom)
            .onChange(of: document.chat.count) { proxy.scrollTo("bottom", anchor: .bottom) }
            .onChange(of: companion.streamingReply) { proxy.scrollTo("bottom", anchor: .bottom) }
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let id = companion.persona, let entry = document.entry(id) {
                HStack {
                    Label("Talking to \(entry.name)", systemImage: "person.wave.2")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Color.accentColor)
                    Spacer()
                    Button("End interview") { companion.endInterview() }
                        .buttonStyle(.link)
                        .font(.callout)
                }
            }
            HStack(spacing: 6) {
                Chip(title: companion.editor.hasSelection ? "Selection and page" : "Page", icon: "text.page", isOn: companion.includePage) {
                    companion.includePage.toggle()
                }
                .help("Let the companion read the page you are on, and your selection")
                Chip(title: document.kind.bibleTitle, icon: "books.vertical", isOn: companion.includeNotes) {
                    companion.includeNotes.toggle()
                }
                .help("Let the companion read your outline and \(document.kind.bibleTitle.lowercased())")
                Spacer()
                if !document.chat.isEmpty {
                    Button { companion.clearChat() } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                        .help("Clear this conversation")
                        .accessibilityLabel("Clear conversation")
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField(placeholder, text: $companion.draft, axis: .vertical)
                    .textFieldStyle(.plain)
                    .lineLimit(1...8)
                    .focused($composerFocused)
                    .onSubmit { if !companion.isBusy { companion.send() } }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(composerFocused ? 0.18 : 0.08)))
                if companion.isBusy && companion.streamingReply != nil {
                    Button { companion.stop() } label: {
                        Image(systemName: "stop.circle.fill").font(.system(size: 26))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                    .accessibilityLabel("Stop")
                } else {
                    Button { companion.send() } label: {
                        Image(systemName: "arrow.up.circle.fill").font(.system(size: 26))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(companion.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? Color.secondary : Color.accentColor)
                    .disabled(companion.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("Send")
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var placeholder: String {
        if let id = companion.persona, let name = document.entry(id)?.name { return "Ask \(name) anything..." }
        return companion.editor.hasSelection ? "Ask about the selected passage..." : "Ask about your \(document.kind.title.lowercased())..."
    }
}

private struct ChatWelcome: View {
    let companion: Companion

    var body: some View {
        let kind = companion.document.kind
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 26))
                .foregroundStyle(Color.accentColor)
            Text(kind.isSpoken ? "Let us make this speech land." : "Let us talk about your \(kind.title.lowercased()).")
                .font(.system(.title2, design: .serif))
                .fixedSize(horizontal: false, vertical: true)
            Text("Ask anything. The companion reads the page you are on and your notes, so you can ask about "
                 + (kind.isFiction ? "a character, a scene or a single line." : "a point, a passage or a single line."))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(starters(for: kind), id: \.self) { starter in
                    Button {
                        companion.ask(starter)
                    } label: {
                        HStack {
                            Text(starter).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.right").imageScale(.small).foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.top, 20)
    }

    private func starters(for kind: ProjectKind) -> [String] {
        switch kind {
        case .novel, .shortStory:
            ["What is the weakest part of this \(kind.sectionNoun.lowercased())?", "What does my main character want, and what is stopping them?", "Where could this scene be more surprising?", "Summarise the story so far in five sentences."]
        case .nonfiction, .essay:
            ["What is my argument, in one sentence?", "Where would a sceptical reader push back?", "Which part is the least clear?", "What example would make this \(kind.sectionNoun.lowercased()) come alive?"]
        case .speech:
            ["Will this opening grab the room?", "What is the one line people will remember?", "Where will I lose the audience?", "How can I make the close more moving?"]
        }
    }
}

private struct MessageView: View {
    let message: ChatMessage
    let companion: Companion
    var isStreaming = false
    @State private var hovering = false

    var body: some View {
        if message.role == .user {
            HStack {
                Spacer(minLength: 40)
                Text(message.text)
                    .textSelection(.enabled)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 9)
                    .background(Color.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if let persona = message.persona {
                    Text(persona.uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.5)
                        .foregroundStyle(Color.accentColor)
                }
                if message.text.isEmpty && isStreaming {
                    ThinkingDots().padding(.vertical, 6)
                } else {
                    RichReply(text: message.text, serif: message.persona != nil)
                }
                if !isStreaming {
                    HStack(spacing: 12) {
                        Button { copy(message.text) } label: { Label("Copy", systemImage: "doc.on.doc") }
                        if !AISettings.shared.coachOnly {
                            Button { companion.editor.insertAtCursor(message.text) } label: { Label("Insert in page", systemImage: "text.insert") }
                                .disabled(companion.editor.sectionID == nil)
                        }
                    }
                    .labelStyle(.titleAndIcon)
                    .buttonStyle(.borderless)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .opacity(hovering ? 1 : 0.45)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onHover { hovering = $0 }
            .accessibilityElement(children: .contain)
        }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}
