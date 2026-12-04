import SwiftUI

struct CompanionPanel: View {
    @Bindable var companion: Companion
    @Environment(AIService.self) private var ai

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                HStack {
                    Text("Companion")
                        .font(.system(.title3, design: .serif))
                    Spacer()
                    ProviderMenu()
                }
                TabStrip(selection: $companion.tab)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 10)

            // The tabs scroll below the header and fade out as they reach it.
            Group {
                switch companion.tab {
                case .chat: ChatTab(companion: companion)
                case .write: WriteTab(companion: companion)
                case .ideas: IdeasTab(companion: companion)
                case .review: ReviewTab(companion: companion)
                case .unstick: UnstickTab(companion: companion)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .fadeEdges(top: 16)
        }
    }
}

private struct TabStrip: View {
    @Binding var selection: CompanionTab
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 2) {
            ForEach(CompanionTab.allCases) { tab in
                Button {
                    withAnimation(.spring(duration: 0.28, bounce: 0.18)) { selection = tab }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon).font(.system(size: 13, weight: .medium))
                        Text(tab.title).font(.system(size: 10.5, weight: .medium))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .foregroundStyle(selection == tab ? Color.accentColor : .secondary)
                    .background {
                        if selection == tab {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(Color.accentColor.opacity(0.14))
                                .matchedGeometryEffect(id: "tab", in: highlight)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selection == tab ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Shows and switches the companion's model, with a plain note about where text goes.
struct ProviderMenu: View {
    @Environment(AIService.self) private var ai

    var body: some View {
        let current = ai.current
        Menu {
            ForEach(ProviderKind.allCases) { kind in
                Button {
                    ai.settings.provider = kind
                    Task { await ai.refresh(kind) }
                } label: {
                    Label {
                        Text(kind.title)
                        Text(ai.status(kind).message)
                    } icon: {
                        Image(systemName: current == kind ? "checkmark" : kind.icon)
                    }
                }
            }
            Divider()
            SettingsLink { Text("Companion Settings...") }
        } label: {
            HStack(spacing: 6) {
                Circle()
                    .fill(ai.status(current).isReady ? Color.green : (ai.status(current) == .checking || ai.status(current) == .unknown ? Color.gray : Color.orange))
                    .frame(width: 7, height: 7)
                Text(current.title)
                    .font(.callout.weight(.medium))
                Image(systemName: current.isLocal ? "lock.fill" : "cloud")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.06), in: Capsule())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("\(current.title): \(current.privacyNote). \(ai.status(current).message)")
        .accessibilityLabel("Companion model: \(current.title), \(current.privacyNote)")
    }
}

/// The working indicator with a stop button, shared by every tab.
struct BusyBar: View {
    @Bindable var companion: Companion
    @Environment(AIService.self) private var ai

    var body: some View {
        if let label = companion.busyLabel {
            HStack(spacing: 10) {
                ThinkingDots()
                VStack(alignment: .leading, spacing: 1) {
                    Text(label).font(.callout.weight(.medium)).lineLimit(1)
                    if let started = companion.startedAt {
                        TimelineView(.periodic(from: started, by: 1)) { context in
                            let seconds = Int(context.date.timeIntervalSince(started))
                            Text(ai.current.streamsLive ? "\(ai.current.title) is writing" : "\(ai.current.title) replies all at once, \(seconds) s")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Spacer()
                Button("Stop") { companion.stop() }
                    .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}
