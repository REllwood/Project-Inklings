import SwiftUI

struct ProjectSidebar: View {
    @Bindable var workspace: Workspace
    private var document: ProjectDocument { workspace.document }
    private var kind: ProjectKind { document.kind }

    // The add buttons are rows at the end of their sections rather than a bar under the list.
    // On the Mac the system always draws a hard line above a bar at the foot of the sidebar, and a
    // fade mask stops the sidebar from drawing its icons, so there is no bar for rows to slide under.
    var body: some View {
        List(selection: $workspace.selection) {
            Section {
                Label("Overview", systemImage: kind.icon)
                    .tag(SidebarItem.overview)
            }

            Section(kind.manuscriptTitle) {
                ForEach(Array(document.project.sections.enumerated()), id: \.element.id) { index, section in
                    SectionRow(number: index + 1, section: section, words: document.words(in: section.id))
                        .tag(SidebarItem.section(section.id))
                        .contextMenu { sectionMenu(section) }
                }
                .onMove { document.moveSections(from: $0, to: $1) }

                Button {
                    workspace.addSection()
                } label: {
                    Label("New \(kind.sectionNoun)", systemImage: "plus")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .selectionDisabled()
                .help("Add a new \(kind.sectionNoun.lowercased()) after this one")
            }

            Section(kind.bibleTitle) {
                ForEach(kind.bibleKinds) { bibleKind in
                    let entries = document.project.bible.filter { $0.kind == bibleKind }
                    if !entries.isEmpty {
                        DisclosureGroup {
                            ForEach(entries) { entry in
                                Label(entry.name.isEmpty ? "Unnamed" : entry.name, systemImage: bibleKind.icon)
                                    .foregroundStyle(entry.name.isEmpty ? .secondary : .primary)
                                    .tag(SidebarItem.entry(entry.id))
                                    .contextMenu {
                                        if bibleKind == .person && kind.isFiction {
                                            Button("Interview \(entry.name.isEmpty ? "them" : entry.name)") {
                                                workspace.showCompanion = true
                                                workspace.companion.startInterview(entry.id)
                                            }
                                        }
                                        Button("Delete...", role: .destructive) { workspace.confirmDeleteEntry(entry.id) }
                                    }
                            }
                        } label: {
                            Text(bibleKind.pluralTitle(fiction: kind.isFiction))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                if document.project.bible.isEmpty {
                    Text(kind.isFiction ? "No characters or places yet." : "No people or sources yet.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .selectionDisabled()
                }

                Menu {
                    ForEach(kind.bibleKinds) { bibleKind in
                        Button {
                            workspace.addEntry(bibleKind)
                        } label: {
                            Label("New \(bibleKind.title(fiction: kind.isFiction))", systemImage: bibleKind.icon)
                        }
                    }
                } label: {
                    Label("Add to \(kind.bibleTitle)", systemImage: "plus")
                        .foregroundStyle(.secondary)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .selectionDisabled()
                .help("Add to your \(kind.bibleTitle.lowercased())")
            }
        }
        .listStyle(.sidebar)
    }

    @ViewBuilder private func sectionMenu(_ section: ManuscriptSection) -> some View {
        Menu("Status") {
            ForEach(SectionStatus.allCases) { status in
                Button {
                    document.updateSection(section.id) { $0.status = status }
                } label: {
                    if section.status == status { Label(status.title, systemImage: "checkmark") } else { Text(status.title) }
                }
            }
        }
        Button("New \(kind.sectionNoun) After") {
            let id = document.addSection(after: section.id)
            workspace.selection = .section(id)
        }
        Button("Summarise with the Companion") {
            if section.summary.isEmpty {
                workspace.companion.summarize([section.id])
            } else {
                workspace.dialogs.confirm("Replace this summary?",
                                          message: "\"\(section.title)\" already has a summary. The companion will write a new one in its place.",
                                          confirmTitle: "Replace", icon: "arrow.triangle.2.circlepath") {
                    workspace.companion.summarize([section.id])
                }
            }
        }
        Divider()
        Button("Delete...", role: .destructive) { workspace.confirmDeleteSection(section.id) }
    }
}

private struct SectionRow: View {
    let number: Int
    let section: ManuscriptSection
    let words: Int

    var body: some View {
        HStack(spacing: 8) {
            Text("\(number)")
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(minWidth: 16, alignment: .trailing)
            Text(section.title.isEmpty ? "Untitled" : section.title)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(words > 0 ? words.formatted(.number.notation(.compactName)) : "")
                .font(.system(size: 11))
                .monospacedDigit()
                .foregroundStyle(.tertiary)
            Circle()
                .fill(statusColor)
                .frame(width: 6, height: 6)
                .help(section.status.title)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(number). \(section.title), \(words) words, \(section.status.title)")
    }

    private var statusColor: Color {
        switch section.status {
        case .idea: .gray.opacity(0.5)
        case .drafting: .orange.opacity(0.8)
        case .revising: .blue.opacity(0.7)
        case .done: .green.opacity(0.75)
        }
    }
}
