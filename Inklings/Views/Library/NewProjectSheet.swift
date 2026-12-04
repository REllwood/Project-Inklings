import SwiftUI

struct NewProjectSheet: View {
    let create: (Project, [UUID: String]) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var kind: ProjectKind
    @State private var title = ""
    @State private var author = UserDefaults.standard.string(forKey: "library.lastAuthor") ?? ""
    @State private var genre = ""
    @State private var premise = ""
    @State private var audience = ""
    @State private var occasion = ""
    @State private var minutes = 8
    @State private var cover: CoverStyle = CoverStyle.allCases.randomElement() ?? .ember
    @FocusState private var titleFocused: Bool

    init(initialKind: ProjectKind = .novel, create: @escaping (Project, [UUID: String]) -> Void) {
        self.create = create
        _kind = State(initialValue: initialKind)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text("A new project")
                        .font(.system(size: 28, design: .serif))
                    kindPicker
                    HStack(alignment: .top, spacing: 24) {
                        CoverView(title: title, author: author, kind: kind, style: cover)
                            .frame(width: 128, height: 188)
                            .shadow(color: .black.opacity(0.2), radius: 10, y: 6)
                        fields
                    }
                }
                .padding(28)
            }
            // The fields fade out above the buttons instead of ending at a hard edge. The buttons
            // sit below the scroll view rather than in a bar over it, because buttons in that bar
            // could not be pressed through accessibility.
            .mask {
                VStack(spacing: 0) {
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                        .frame(height: 24)
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Create") { finish() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.large)
            .padding(.horizontal, 28)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .frame(width: 680, height: 640)
        .onAppear { titleFocused = true }
    }

    private var kindPicker: some View {
        HStack(spacing: 10) {
            ForEach(ProjectKind.allCases) { option in
                Button {
                    withAnimation(.spring(duration: 0.25)) { kind = option }
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: option.icon).font(.system(size: 20))
                        Text(option.title).font(.caption.weight(.medium)).multilineTextAlignment(.center).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, minHeight: 74)
                    .padding(.horizontal, 6)
                    .foregroundStyle(kind == option ? Color.accentColor : .primary)
                    .background(kind == option ? Color.accentColor.opacity(0.13) : Color.primary.opacity(0.04),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(kind == option ? Color.accentColor.opacity(0.55) : Color.primary.opacity(0.06)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(kind == option ? .isSelected : [])
            }
        }
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(kind.blurb).font(.callout).foregroundStyle(.secondary)
            LabeledField("Title") {
                TextField(kind.isSpoken ? "The toast, the keynote, the eulogy" : "Working title", text: $title)
                    .focused($titleFocused)
            }
            LabeledField("Author") { TextField("Your name, or a pen name", text: $author) }
            if !kind.isSpoken {
                LabeledField("Genre") { TextField(kind.isFiction ? "Cosy mystery, epic fantasy, literary..." : "Memoir, popular science, how-to...", text: $genre) }
            }
            LabeledField(kind.isFiction ? "Premise" : kind.isSpoken ? "Key message" : "Thesis") {
                TextField(kind.isFiction ? "A lighthouse keeper finds a door in the sea." : "The one thing you want people to remember.",
                          text: $premise, axis: .vertical)
                    .lineLimit(2...4)
            }
            if kind.isSpoken {
                LabeledField("Audience") { TextField("Who will be listening?", text: $audience) }
                LabeledField("Occasion") { TextField("A wedding, a keynote, a farewell...", text: $occasion) }
                Stepper("Around \(minutes) minutes", value: $minutes, in: 1...90)
            }
            HStack(spacing: 8) {
                Text("Cover").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                ForEach(CoverStyle.allCases) { style in
                    Button { cover = style } label: {
                        Circle()
                            .fill(LinearGradient(colors: [Color(hex: style.colors.0), Color(hex: style.colors.1)], startPoint: .top, endPoint: .bottom))
                            .frame(width: 18, height: 18)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(cover == style ? 0.85 : 0.1), lineWidth: cover == style ? 2 : 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(style.rawValue.capitalized) cover")
                }
            }
        }
        .textFieldStyle(.roundedBorder)
    }

    private func finish() {
        var project = Project(title: title.trimmingCharacters(in: .whitespaces), kind: kind)
        project.author = author.trimmingCharacters(in: .whitespaces)
        project.genre = genre.trimmingCharacters(in: .whitespaces)
        project.premise = premise.trimmingCharacters(in: .whitespacesAndNewlines)
        project.cover = cover
        if kind.isSpoken {
            project.audience = audience
            project.occasion = occasion
            project.targetMinutes = minutes
            project.wordGoal = minutes * 130
        }
        UserDefaults.standard.set(project.author, forKey: "library.lastAuthor")
        create(project, [:])
        dismiss()
    }
}

private struct LabeledField<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content

    init(_ label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            content
        }
    }
}
