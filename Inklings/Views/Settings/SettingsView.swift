import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("Companion", systemImage: "sparkles") { CompanionSettings() }
            Tab("Writing", systemImage: "textformat") { WritingSettings() }
        }
        .frame(width: 680, height: 600)
        .scrollEdgeEffectStyle(.soft, for: .all)
    }
}

// MARK: - Companion

private struct CompanionSettings: View {
    @Environment(AIService.self) private var ai

    var body: some View {
        @Bindable var settings = ai.settings
        Form {
            Section {
                ForEach(ProviderKind.allCases) { kind in
                    ProviderRow(kind: kind, isSelected: settings.provider == kind) {
                        settings.provider = kind
                        Task { await ai.refresh(kind) }
                    }
                }
            } header: {
                Text("Who is your companion?")
            } footer: {
                Text("Apple Intelligence, LM Studio and Ollama run on this Mac, so your words never leave it. Claude Code and Codex send the text you ask about to Anthropic or OpenAI, using your own subscription.")
                    .foregroundStyle(.secondary)
            }

            Section(settings.provider.title) {
                providerOptions(settings: settings)
            }

            Section("How it works with you") {
                Picker("Feedback style", selection: $settings.feedbackStyle) {
                    ForEach(FeedbackStyle.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                VStack(alignment: .leading) {
                    Slider(value: $settings.creativity, in: 0...1) {
                        Text("Creativity")
                    } minimumValueLabel: {
                        Text("Careful").font(.caption)
                    } maximumValueLabel: {
                        Text("Daring").font(.caption)
                    }
                }
                Toggle(isOn: $settings.coachOnly) {
                    Text("Coach only")
                    Text("The companion gives feedback, questions and ideas, but never writes prose for you.")
                }
            }
        }
        .formStyle(.grouped)
        .contentMargins(.top, 34, for: .scrollContent)
        .pageTopMask()
        .task { await ai.refreshAll() }
    }

    @ViewBuilder private func providerOptions(settings: AISettings) -> some View {
        @Bindable var settings = settings
        switch settings.provider {
        case .apple:
            LabeledContent("Status", value: ai.status(.apple).message)
            Text("The on-device model has a small memory, so it sees about a chapter at a time. It is ideal for rewriting, brainstorming and quick questions. For whole-book reviews, a larger model works better.")
                .font(.callout).foregroundStyle(.secondary)

        case .lmStudio:
            TextField("Server address", text: $settings.lmStudioURL)
            modelPicker(models: ai.lmStudioModels, selection: $settings.lmStudioModel, kind: .lmStudio)
            contextStepper(settings: settings)
            Text("In LM Studio, download a chat model, load it, and start the local server from the Developer tab. Any other OpenAI-compatible server works too.")
                .font(.callout).foregroundStyle(.secondary)

        case .ollama:
            TextField("Server address", text: $settings.ollamaURL)
            modelPicker(models: ai.ollamaModels, selection: $settings.ollamaModel, kind: .ollama)
            contextStepper(settings: settings)
            Text("Install Ollama from ollama.com, then pull a model, for example ollama pull llama3.1.")
                .font(.callout).foregroundStyle(.secondary)

        case .claudeCode:
            LabeledContent("Status", value: ai.status(.claudeCode).message)
            LabeledContent("Found at", value: ai.claudeLocation ?? "Not found")
            TextField("Custom location", text: $settings.claudePath, prompt: Text("Leave empty to find it automatically"))
            Picker("Model", selection: $settings.claudeModel) {
                Text("Default").tag("default")
                Text("Sonnet").tag("sonnet")
                Text("Opus").tag("opus")
                Text("Haiku").tag("haiku")
            }
            Text("Inklings runs Claude Code with no tools, files or plugins, in an empty folder of its own, so it can only read what you send it. If it is not signed in, open Terminal, run claude, and sign in.")
                .font(.callout).foregroundStyle(.secondary)

        case .codex:
            LabeledContent("Status", value: ai.status(.codex).message)
            LabeledContent("Found at", value: ai.codexLocation ?? "Not found")
            TextField("Custom location", text: $settings.codexPath, prompt: Text("Leave empty to find it automatically"))
            TextField("Model", text: $settings.codexModel, prompt: Text("Leave empty for the default"))
            Picker("Reasoning", selection: $settings.codexEffort) {
                Text("Low, fastest").tag("low")
                Text("Medium").tag("medium")
                Text("High, slowest").tag("high")
            }
            Text("Codex runs read-only in an empty folder and replies all at once rather than word by word, so it suits reviews and brainstorms more than writing on the page. If it is not signed in, run codex login in Terminal.")
                .font(.callout).foregroundStyle(.secondary)
        }
        HStack {
            Spacer()
            Button("Check again") { Task { await ai.refresh(settings.provider) } }
        }
    }

    private func modelPicker(models: [String], selection: Binding<String>, kind: ProviderKind) -> some View {
        HStack {
            if models.isEmpty {
                LabeledContent("Model", value: ai.status(kind).message)
            } else {
                Picker("Model", selection: selection) {
                    ForEach(models, id: \.self) { Text($0).tag($0) }
                }
            }
        }
    }

    private func contextStepper(settings: AISettings) -> some View {
        @Bindable var settings = settings
        return Stepper(value: $settings.localContextTokens, in: 2048...131_072, step: 2048) {
            Text("Context: \(settings.localContextTokens.formatted()) tokens")
            Text("Match the context length the model is loaded with.")
        }
    }
}

private struct ProviderRow: View {
    let kind: ProviderKind
    let isSelected: Bool
    let select: () -> Void
    @Environment(AIService.self) private var ai

    var body: some View {
        let status = ai.status(kind)
        Button(action: select) {
            HStack(spacing: 12) {
                Image(systemName: kind.icon)
                    .font(.system(size: 16))
                    .frame(width: 32, height: 32)
                    .background(Color.accentColor.opacity(isSelected ? 0.18 : 0.07), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .foregroundStyle(isSelected ? Color.accentColor : .primary)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(kind.title).font(.headline)
                        Label(kind.privacyNote, systemImage: kind.isLocal ? "lock.fill" : "cloud")
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.primary.opacity(0.06), in: Capsule())
                            .foregroundStyle(.secondary)
                    }
                    Text(kind.subtitle).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 5) {
                        Circle().fill(color(status)).frame(width: 6, height: 6)
                        Text(status.message).font(.caption).foregroundStyle(status.isReady ? .secondary : .primary)
                    }
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func color(_ status: ProviderStatus) -> Color {
        switch status {
        case .ready: .green
        case .problem: .orange
        default: .gray
        }
    }
}

// MARK: - Writing

private struct WritingSettings: View {
    @Environment(EditorSettings.self) private var settings

    var body: some View {
        @Bindable var settings = settings
        Form {
            Section("Page") {
                Picker("Theme", selection: $settings.theme) {
                    ForEach(PaperTheme.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Picker("Typeface", selection: $settings.font) {
                    ForEach(ManuscriptFont.allCases) { font in
                        Text(font.title).font(Font(font.nsFont(size: 13) as CTFont)).tag(font)
                    }
                }
                Slider(value: $settings.fontSize, in: 13...28, step: 1) { Text("Size \(Int(settings.fontSize)) pt") }
                Slider(value: $settings.lineHeight, in: 1.2...2.2) { Text("Line spacing") }
                Slider(value: $settings.columnWidth, in: 480...980, step: 10) { Text("Column width") }
            }
            Section("Typing") {
                Toggle(isOn: $settings.typewriter) {
                    Text("Typewriter scrolling")
                    Text("Keeps the line you are writing in the middle of the window.")
                }
                Toggle("Smart quotes and dashes", isOn: $settings.smartQuotes)
            }
            Section("Preview") {
                PagePreview(appearance: settings.appearance(indent: true))
                    .frame(height: 170)
                    .listRowInsets(EdgeInsets())
            }
        }
        .formStyle(.grouped)
        .contentMargins(.top, 34, for: .scrollContent)
        .pageTopMask()
    }
}

private struct PagePreview: View {
    let appearance: EditorAppearance
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = appearance.palette
        VStack(alignment: .leading, spacing: 10) {
            Text("The lamp was still burning when she came back down the stairs, though she was sure she had put it out.")
                .font(appearance.swiftUIBody)
                .lineSpacing((appearance.lineHeight - 1) * appearance.fontSize)
            Text("*Someone else is here*, she thought, and the thought was almost a relief.")
                .font(appearance.swiftUIBody)
                .lineSpacing((appearance.lineHeight - 1) * appearance.fontSize)
        }
        .foregroundStyle(Color(nsColor: palette.text))
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(nsColor: palette.background))
        .environment(\.colorScheme, appearance.theme.colorScheme ?? scheme)
    }
}
