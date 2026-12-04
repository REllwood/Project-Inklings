import SwiftUI

struct BibleEntryView: View {
    @Bindable var workspace: Workspace
    let entryID: UUID
    private var document: ProjectDocument { workspace.document }

    var body: some View {
        let kind = document.kind
        let entry = document.entry(entryID)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 10) {
                    Image(systemName: entry?.kind.icon ?? "note.text")
                        .foregroundStyle(Color.accentColor)
                    Picker("Kind", selection: binding(\.kind, default: .note)) {
                        ForEach(kind.bibleKinds) { Text($0.title(fiction: kind.isFiction)).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    Spacer()
                    Button(role: .destructive) { workspace.confirmDeleteEntry(entryID) } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
                TextField("Name", text: binding(\.name, default: ""))
                    .textFieldStyle(.plain)
                    .font(.system(size: 32, design: .serif))
                VStack(alignment: .leading, spacing: 6) {
                    Text("What is true about \(entry?.name.isEmpty == false ? entry!.name : "this")")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    TextEditor(text: binding(\.details, default: ""))
                        .font(.system(.body, design: .serif))
                        .lineSpacing(4)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 220)
                        .padding(10)
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Text("The companion reads this when it checks continuity, so include facts that must stay consistent: ages, appearance, relationships, rules and dates.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let entry, !entry.name.isEmpty {
                    actions(for: entry)
                    mentions(of: entry)
                }
            }
            .frame(maxWidth: 680, alignment: .leading)
            .padding(.horizontal, 40)
            .padding(.top, 52)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity)
        }
        .pageTopFade(Color(nsColor: .windowBackgroundColor))
    }

    private func actions(for entry: BibleEntry) -> some View {
        HStack(spacing: 10) {
            Button {
                workspace.showCompanion = true
                workspace.companion.ask("What does the manuscript establish about \(entry.name)? Point out anything that contradicts my notes, and anything I have not decided yet.")
            } label: {
                Label("Check against the manuscript", systemImage: "checklist")
            }
            if entry.kind == .person && document.kind.isFiction {
                Button {
                    workspace.showCompanion = true
                    workspace.companion.startInterview(entry.id)
                } label: {
                    Label("Interview \(entry.name)", systemImage: "person.wave.2")
                }
            }
        }
        .buttonStyle(.bordered)
    }

    private func mentions(of entry: BibleEntry) -> some View {
        let found: [(ManuscriptSection, Int)] = document.project.sections.compactMap { section in
            let text = document.text(for: section.id)
            let count = text.components(separatedBy: entry.name).count - 1
            return count > 0 ? (section, count) : nil
        }
        return VStack(alignment: .leading, spacing: 8) {
            Text("Appears in")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if found.isEmpty {
                Text("Not mentioned by name yet.").foregroundStyle(.tertiary)
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(found, id: \.0.id) { section, count in
                        Chip(title: "\(section.title) · \(count)", icon: "text.page") {
                            workspace.editor.pendingReveal = (section.id, entry.name)
                            workspace.open(section: section.id)
                        }
                    }
                }
            }
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<BibleEntry, Value>, default value: Value) -> Binding<Value> {
        Binding(
            get: { document.entry(entryID)?[keyPath: keyPath] ?? value },
            set: { newValue in document.updateEntry(entryID) { $0[keyPath: keyPath] = newValue } }
        )
    }
}
