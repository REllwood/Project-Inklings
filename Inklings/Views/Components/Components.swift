import SwiftUI

// MARK: - Book covers

struct CoverView: View {
    let title: String
    let author: String
    let kind: ProjectKind
    let style: CoverStyle
    var compact = false

    var body: some View {
        let (top, bottom) = style.colors
        let ink: Color = style.isLight ? Color(hex: 0x3A2A1C) : Color(hex: 0xFFF6EA)
        ZStack {
            LinearGradient(colors: [Color(hex: top), Color(hex: bottom)], startPoint: .topLeading, endPoint: .bottomTrailing)
            // Soft light across the cover.
            RadialGradient(colors: [.white.opacity(0.22), .clear], center: UnitPoint(x: 0.25, y: 0.1), startRadius: 4, endRadius: compact ? 120 : 260)
            // The spine.
            HStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.28), .black.opacity(0.05), .white.opacity(0.12), .clear],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: compact ? 8 : 14)
                Spacer()
            }
            VStack(spacing: compact ? 6 : 12) {
                Image(systemName: kind.icon)
                    .font(.system(size: compact ? 11 : 15, weight: .medium))
                    .opacity(0.6)
                Spacer(minLength: 0)
                Text(title.isEmpty ? "Untitled" : title)
                    .font(.system(size: compact ? 15 : 22, weight: .regular, design: .serif))
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .minimumScaleFactor(0.6)
                Rectangle().fill(ink.opacity(0.5)).frame(width: compact ? 18 : 28, height: 1)
                Spacer(minLength: 0)
                if !author.isEmpty {
                    Text(author.uppercased())
                        .font(.system(size: compact ? 7.5 : 9.5, weight: .semibold))
                        .tracking(compact ? 1.2 : 2)
                        .lineLimit(1)
                        .opacity(0.8)
                }
            }
            .foregroundStyle(ink)
            .padding(.horizontal, compact ? 14 : 22)
            .padding(.vertical, compact ? 14 : 24)
        }
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3, bottomTrailingRadius: compact ? 6 : 9, topTrailingRadius: compact ? 6 : 9, style: .continuous))
        .overlay(UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 3, bottomTrailingRadius: compact ? 6 : 9, topTrailingRadius: compact ? 6 : 9, style: .continuous)
            .strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cover of \(title.isEmpty ? "Untitled" : title)")
    }
}

// MARK: - Progress

struct GoalRing: View {
    let progress: Double
    var lineWidth: CGFloat = 3

    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0.001, progress)))
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if progress >= 1 {
                Image(systemName: "checkmark")
                    .font(.system(size: lineWidth * 2.6, weight: .bold))
                    .foregroundStyle(Color.accentColor)
            }
        }
        .animation(.easeOut(duration: 0.4), value: progress)
    }
}

struct StatTile: View {
    let value: String
    let label: String
    var icon: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).foregroundStyle(Color.accentColor) }
                Text(value).font(.system(.title2, design: .serif)).monospacedDigit()
            }
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Layout

/// Lays out chips left to right, wrapping onto new rows.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                y += row + spacing
                x = 0
                row = 0
            }
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                y += row + spacing
                x = bounds.minX
                row = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}

// MARK: - Chips and small controls

struct Chip: View {
    let title: String
    var icon: String?
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon).imageScale(.small) }
                Text(title)
            }
            .font(.callout)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(isOn ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.06), in: Capsule())
            .overlay(Capsule().strokeBorder(isOn ? Color.accentColor.opacity(0.5) : Color.primary.opacity(0.08)))
            .foregroundStyle(isOn ? Color.accentColor : Color.primary)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct ThinkingDots: View {
    @State private var phase = 0.0

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3) { index in
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 5, height: 5)
                    .opacity(0.3 + 0.7 * abs(sin(phase + Double(index) * 0.7)))
            }
        }
        .onAppear {
            withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) { phase = .pi }
        }
        .accessibilityLabel("Working")
    }
}

/// A gentle error message that sits in the flow, never a system alert.
struct InlineError: View {
    let message: String
    var onDismiss: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 8) {
                Text(message).font(.callout).fixedSize(horizontal: false, vertical: true)
                SettingsLink { Text("Companion settings") }
                    .buttonStyle(.link)
                    .font(.callout)
            }
            Spacer(minLength: 0)
            if let onDismiss {
                Button { onDismiss() } label: { Image(systemName: "xmark").imageScale(.small) }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Dismiss")
            }
        }
        .padding(12)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.orange.opacity(0.25)))
    }
}

/// Markdown from the companion, rendered inline with paragraph breaks kept.
struct RichReply: View {
    let text: String
    var serif = false

    var body: some View {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let cleaned = text.replacingOccurrences(of: "\n### ", with: "\n").replacingOccurrences(of: "\n## ", with: "\n")
        let attributed = (try? AttributedString(markdown: cleaned, options: options)) ?? AttributedString(text)
        Text(attributed)
            .font(serif ? .system(.body, design: .serif) : .body)
            .lineSpacing(serif ? 4 : 2)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    /// The soft background card used throughout the companion panel.
    func panelCard() -> some View {
        padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary.opacity(0.9), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.06)))
    }
}

// MARK: - Fading under the toolbar

/// For pages that scroll up under the window toolbar. On the Mac the system's own scroll edge ends
/// in a hard line, so the toolbar shows no background of its own on these pages, and the page
/// fades out beneath it instead. Content at rest must start at least 44 points below the toolbar.
private struct PageTopFade: ViewModifier {
    let color: Color

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) { TopFade(color: color) }
            .background(color)
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
    }
}

/// A solid band behind the toolbar and a gradient below it, so lines fade away instead of
/// meeting a hard edge.
private struct TopFade: View {
    let color: Color

    var body: some View {
        LinearGradient(stops: [.init(color: color, location: 0),
                               .init(color: color.opacity(0.85), location: 0.3),
                               .init(color: color.opacity(0), location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .frame(height: 44)
            .background(alignment: .top) {
                color.frame(height: 240).offset(y: -240)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The same fade for pages with a gradient or picture behind them, where a solid band would show:
/// the scrolling content itself fades to nothing under the toolbar, and the background stays.
private struct PageTopMask: ViewModifier {
    func body(content: Content) -> some View {
        content
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(stops: [.init(color: .clear, location: 0),
                                           .init(color: .black.opacity(0.15), location: 0.3),
                                           .init(color: .black, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 44)
                    Color.black
                }
            }
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
    }
}

extension View {
    /// Fades scrolling content out where it meets a bar placed above or below it, so it never ends
    /// at a hard line. The bars sit outside the scroll view, which also keeps their buttons
    /// pressable through accessibility.
    func fadeEdges(top: CGFloat = 0, bottom: CGFloat = 0) -> some View {
        mask {
            VStack(spacing: 0) {
                if top > 0 {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: top)
                }
                Color.black
                if bottom > 0 {
                    LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: bottom)
                }
            }
        }
    }

    /// Fades the page out under the toolbar over a solid page colour.
    func pageTopFade(_ color: Color) -> some View {
        modifier(PageTopFade(color: color))
    }

    /// Fades the scrolling content out under the toolbar, leaving the background behind it alone.
    func pageTopMask() -> some View {
        modifier(PageTopMask())
    }
}
