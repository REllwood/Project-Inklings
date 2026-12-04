import AppKit
import Observation
import SwiftUI

// MARK: - Colours

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }

    static func dynamic(light: NSColor, dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(nsColor: NSColor(hex: hex, alpha: opacity))
    }
}

struct EditorPalette {
    var background: NSColor
    var text: NSColor
    var secondary: NSColor
    var marker: NSColor
    var accent: NSColor
    var dimmed: NSColor
    var ghost: NSColor
    var spoken: NSColor
    var selection: NSColor

    static let paper = EditorPalette(
        background: NSColor(hex: 0xFBF8F1), text: NSColor(hex: 0x2A2622), secondary: NSColor(hex: 0x6F675D),
        marker: NSColor(hex: 0xBDB3A6), accent: NSColor(hex: 0xB5592F), dimmed: NSColor(hex: 0x2A2622, alpha: 0.26),
        ghost: NSColor(hex: 0x9C6B4E, alpha: 0.78), spoken: NSColor(hex: 0xF2D9B8), selection: NSColor(hex: 0xEED9C4))

    static let sepia = EditorPalette(
        background: NSColor(hex: 0xF3EAD7), text: NSColor(hex: 0x3F3427), secondary: NSColor(hex: 0x76685A),
        marker: NSColor(hex: 0xB9A88F), accent: NSColor(hex: 0xA4532D), dimmed: NSColor(hex: 0x3F3427, alpha: 0.26),
        ghost: NSColor(hex: 0x8E6446, alpha: 0.8), spoken: NSColor(hex: 0xE8CFA6), selection: NSColor(hex: 0xE4CCAE))

    static let night = EditorPalette(
        background: NSColor(hex: 0x17161B), text: NSColor(hex: 0xE5DFD4), secondary: NSColor(hex: 0x9D968B),
        marker: NSColor(hex: 0x5B5650), accent: NSColor(hex: 0xE58A5C), dimmed: NSColor(hex: 0xE5DFD4, alpha: 0.24),
        ghost: NSColor(hex: 0xD49A78, alpha: 0.72), spoken: NSColor(hex: 0x4A3A2C), selection: NSColor(hex: 0x4B3A30))

    static func dynamic(light: EditorPalette, dark: EditorPalette) -> EditorPalette {
        EditorPalette(
            background: .dynamic(light: light.background, dark: dark.background),
            text: .dynamic(light: light.text, dark: dark.text),
            secondary: .dynamic(light: light.secondary, dark: dark.secondary),
            marker: .dynamic(light: light.marker, dark: dark.marker),
            accent: .dynamic(light: light.accent, dark: dark.accent),
            dimmed: .dynamic(light: light.dimmed, dark: dark.dimmed),
            ghost: .dynamic(light: light.ghost, dark: dark.ghost),
            spoken: .dynamic(light: light.spoken, dark: dark.spoken),
            selection: .dynamic(light: light.selection, dark: dark.selection))
    }
}

enum PaperTheme: String, CaseIterable, Identifiable {
    case automatic, paper, sepia, night
    var id: String { rawValue }

    var title: String {
        switch self {
        case .automatic: "Automatic"
        case .paper: "Paper"
        case .sepia: "Sepia"
        case .night: "Night"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .automatic: nil
        case .paper, .sepia: .light
        case .night: .dark
        }
    }

    var palette: EditorPalette {
        switch self {
        case .automatic: .dynamic(light: .paper, dark: .night)
        case .paper: .paper
        case .sepia: .sepia
        case .night: .night
        }
    }
}

// MARK: - Fonts

enum ManuscriptFont: String, CaseIterable, Identifiable {
    case newYork, iowan, charter, georgia, palatino, sans, mono
    var id: String { rawValue }

    var title: String {
        switch self {
        case .newYork: "New York"
        case .iowan: "Iowan Old Style"
        case .charter: "Charter"
        case .georgia: "Georgia"
        case .palatino: "Palatino"
        case .sans: "SF Pro"
        case .mono: "SF Mono"
        }
    }

    func nsFont(size: CGFloat) -> NSFont {
        let serif = NSFont.systemFont(ofSize: size).withDesign(.serif)
        switch self {
        case .newYork: return serif
        case .iowan: return NSFontManager.shared.font(withFamily: "Iowan Old Style", traits: [], weight: 5, size: size) ?? serif
        case .charter: return NSFontManager.shared.font(withFamily: "Charter", traits: [], weight: 5, size: size) ?? serif
        case .georgia: return NSFontManager.shared.font(withFamily: "Georgia", traits: [], weight: 5, size: size) ?? serif
        case .palatino: return NSFontManager.shared.font(withFamily: "Palatino", traits: [], weight: 5, size: size) ?? serif
        case .sans: return NSFont.systemFont(ofSize: size)
        case .mono: return NSFont.monospacedSystemFont(ofSize: size * 0.92, weight: .regular)
        }
    }
}

extension NSFont {
    func withDesign(_ design: NSFontDescriptor.SystemDesign) -> NSFont {
        guard let descriptor = fontDescriptor.withDesign(design) else { return self }
        return NSFont(descriptor: descriptor, size: pointSize) ?? self
    }

    func adding(_ traits: NSFontDescriptor.SymbolicTraits) -> NSFont {
        let descriptor = fontDescriptor.withSymbolicTraits(fontDescriptor.symbolicTraits.union(traits))
        if let font = NSFont(descriptor: descriptor, size: pointSize), font.fontDescriptor.symbolicTraits.contains(traits) {
            return font
        }
        var converted = self
        if traits.contains(.bold) { converted = NSFontManager.shared.convert(converted, toHaveTrait: .boldFontMask) }
        if traits.contains(.italic) { converted = NSFontManager.shared.convert(converted, toHaveTrait: .italicFontMask) }
        return converted
    }

    func sized(_ size: CGFloat) -> NSFont {
        NSFont(descriptor: fontDescriptor, size: size) ?? self
    }

    func weighted(_ weight: NSFont.Weight) -> NSFont {
        let descriptor = fontDescriptor.addingAttributes([.traits: [NSFontDescriptor.TraitKey.weight: weight]])
        return NSFont(descriptor: descriptor, size: pointSize) ?? self
    }
}

// MARK: - Settings

@Observable
final class EditorSettings {
    static let shared = EditorSettings()
    @ObservationIgnored private let defaults = UserDefaults.standard

    var theme: PaperTheme { didSet { defaults.set(theme.rawValue, forKey: "editor.theme") } }
    var font: ManuscriptFont { didSet { defaults.set(font.rawValue, forKey: "editor.font") } }
    var fontSize: Double { didSet { defaults.set(fontSize, forKey: "editor.fontSize") } }
    var lineHeight: Double { didSet { defaults.set(lineHeight, forKey: "editor.lineHeight") } }
    var columnWidth: Double { didSet { defaults.set(columnWidth, forKey: "editor.columnWidth") } }
    var typewriter: Bool { didSet { defaults.set(typewriter, forKey: "editor.typewriter") } }
    var smartQuotes: Bool { didSet { defaults.set(smartQuotes, forKey: "editor.smartQuotes") } }

    init() {
        let d = UserDefaults.standard
        theme = PaperTheme(rawValue: d.string(forKey: "editor.theme") ?? "") ?? .automatic
        font = ManuscriptFont(rawValue: d.string(forKey: "editor.font") ?? "") ?? .newYork
        fontSize = d.object(forKey: "editor.fontSize") as? Double ?? 18
        lineHeight = d.object(forKey: "editor.lineHeight") as? Double ?? 1.55
        columnWidth = d.object(forKey: "editor.columnWidth") as? Double ?? 680
        typewriter = d.bool(forKey: "editor.typewriter")
        smartQuotes = d.object(forKey: "editor.smartQuotes") as? Bool ?? true
    }

    func appearance(indent: Bool) -> EditorAppearance {
        EditorAppearance(theme: theme, font: font, fontSize: CGFloat(fontSize), lineHeight: CGFloat(lineHeight),
                         columnWidth: CGFloat(columnWidth), indent: indent, smartQuotes: smartQuotes)
    }
}

/// Everything the manuscript view needs to draw text. Equatable so the view only restyles on change.
struct EditorAppearance: Equatable {
    var theme: PaperTheme
    var font: ManuscriptFont
    var fontSize: CGFloat
    var lineHeight: CGFloat
    var columnWidth: CGFloat
    var indent: Bool
    var smartQuotes: Bool

    var palette: EditorPalette { theme.palette }
    var bodyFont: NSFont { font.nsFont(size: fontSize) }
    var swiftUIBody: Font { Font(bodyFont as CTFont) }
    func swiftUIFont(scale: CGFloat) -> Font { Font(font.nsFont(size: fontSize * scale) as CTFont) }
}
