import AppKit

/// Styles Markdown as you type, in the manner of a typeset page: the markers stay in the text
/// but fade back, headings grow, and emphasis turns italic or bold.
final class MarkdownStyler {
    enum LineKind: Equatable {
        case blank
        case body
        case heading(level: Int, marker: Int)
        case quote(marker: Int)
        case list(marker: Int)
        case sceneBreak
    }

    let appearance: EditorAppearance
    private let palette: EditorPalette
    private let body: NSFont
    private let headingFonts: [NSFont]
    private let bodyStyle: NSParagraphStyle
    private let indentedStyle: NSParagraphStyle
    private let headingStyle: NSParagraphStyle
    private let quoteStyle: NSParagraphStyle
    private let listStyle: NSParagraphStyle
    private let breakStyle: NSParagraphStyle

    private static let bold = try! NSRegularExpression(pattern: #"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#)
    private static let italicStar = try! NSRegularExpression(pattern: #"(?<![\*\w])\*(?=[^\s\*])(.+?)(?<=[^\s\*])\*(?![\*\w])"#)
    private static let italicUnderscore = try! NSRegularExpression(pattern: #"(?<![_\w])_(?=[^\s_])(.+?)(?<=[^\s_])_(?![_\w])"#)
    private static let note = try! NSRegularExpression(pattern: #"\[[^\]\n]{1,200}\]"#)

    init(appearance: EditorAppearance) {
        self.appearance = appearance
        palette = appearance.palette
        body = appearance.bodyFont
        let size = appearance.fontSize
        headingFonts = [
            appearance.font.nsFont(size: size * 1.6).weighted(.semibold),
            appearance.font.nsFont(size: size * 1.3).weighted(.semibold),
            appearance.font.nsFont(size: size * 1.12).weighted(.semibold),
        ]
        let lineHeight = appearance.lineHeight

        let blockSpacing = size * 0.8
        let base = NSMutableParagraphStyle()
        base.lineHeightMultiple = lineHeight
        base.paragraphSpacing = appearance.indent ? size * 0.1 : blockSpacing
        bodyStyle = base.copy() as! NSParagraphStyle

        let indented = base.mutableCopy() as! NSMutableParagraphStyle
        indented.firstLineHeadIndent = size * 1.6
        indentedStyle = indented

        let heading = NSMutableParagraphStyle()
        heading.lineHeightMultiple = 1.15
        heading.paragraphSpacingBefore = size * 1.2
        heading.paragraphSpacing = size * 0.7
        headingStyle = heading

        let quote = base.mutableCopy() as! NSMutableParagraphStyle
        quote.headIndent = size * 1.4
        quote.firstLineHeadIndent = size * 1.4
        quote.paragraphSpacing = blockSpacing
        quoteStyle = quote

        let list = base.mutableCopy() as! NSMutableParagraphStyle
        list.headIndent = size * 1.4
        list.firstLineHeadIndent = size * 0.2
        list.paragraphSpacing = size * 0.25
        listStyle = list

        let sceneBreak = NSMutableParagraphStyle()
        sceneBreak.alignment = .center
        sceneBreak.lineHeightMultiple = lineHeight
        sceneBreak.paragraphSpacingBefore = size * 0.6
        sceneBreak.paragraphSpacing = size * 1.0
        breakStyle = sceneBreak
    }

    var typingAttributes: [NSAttributedString.Key: Any] {
        [.font: body, .foregroundColor: palette.text, .paragraphStyle: appearance.indent ? indentedStyle : bodyStyle]
    }

    // MARK: Classifying lines

    static func classify(_ line: String) -> LineKind {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return .blank }
        if ["***", "* * *", "---", "- - -", "#", "~", "⁂", "§"].contains(trimmed) { return .sceneBreak }
        if line.hasPrefix("#") {
            var level = 0
            for ch in line { if ch == "#" { level += 1 } else { break } }
            if level <= 3, line.count > level, line[line.index(line.startIndex, offsetBy: level)] == " " {
                return .heading(level: level, marker: level + 1)
            }
        }
        if line.hasPrefix(">") { return .quote(marker: line.hasPrefix("> ") ? 2 : 1) }
        if line.hasPrefix("- ") || line.hasPrefix("* ") || line.hasPrefix("+ ") { return .list(marker: 2) }
        if let dot = line.firstIndex(of: "."), dot != line.startIndex,
           line[line.startIndex..<dot].allSatisfy(\.isNumber),
           line.index(after: dot) < line.endIndex, line[line.index(after: dot)] == " " {
            return .list(marker: line.distance(from: line.startIndex, to: dot) + 2)
        }
        return .body
    }

    // MARK: Styling

    func styleAll(_ storage: NSTextStorage) {
        let full = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        style(storage, paragraphsIn: full)
        storage.endEditing()
    }

    /// Restyles the paragraphs touched by an edit, plus the next one, whose indent can depend on it.
    func style(_ storage: NSTextStorage, around edited: NSRange) {
        let string = storage.string as NSString
        guard string.length > 0 else { return }
        let start = min(edited.location, max(0, string.length - 1))
        var range = string.paragraphRange(for: NSRange(location: start, length: min(edited.length, string.length - start)))
        if NSMaxRange(range) < string.length {
            range = NSUnionRange(range, string.paragraphRange(for: NSRange(location: NSMaxRange(range), length: 0)))
        }
        style(storage, paragraphsIn: range)
    }

    private func style(_ storage: NSTextStorage, paragraphsIn range: NSRange) {
        let string = storage.string as NSString
        guard string.length > 0 else { return }
        var previous = previousKind(in: string, before: range.location)
        string.enumerateSubstrings(in: range, options: [.byParagraphs]) { substring, lineRange, enclosingRange, _ in
            let line = substring ?? ""
            let kind = Self.classify(line)
            self.apply(kind, previous: previous, line: line, lineRange: lineRange, enclosing: enclosingRange, in: storage)
            previous = kind
        }
    }

    /// The kind of the line just before `location`. A blank line counts, so a paragraph after a
    /// blank line starts flush, while one that follows straight on is indented like a printed book.
    private func previousKind(in string: NSString, before location: Int) -> LineKind {
        guard location > 0 else { return .heading(level: 1, marker: 0) }
        let range = string.paragraphRange(for: NSRange(location: location - 1, length: 0))
        return Self.classify(string.substring(with: range).trimmingCharacters(in: .newlines))
    }

    private func apply(_ kind: LineKind, previous: LineKind, line: String, lineRange: NSRange, enclosing: NSRange, in storage: NSTextStorage) {
        var attributes: [NSAttributedString.Key: Any] = [.font: body, .foregroundColor: palette.text]
        var markerLength = 0
        switch kind {
        case .blank, .body:
            let indent = appearance.indent && previous == .body
            attributes[.paragraphStyle] = indent ? indentedStyle : bodyStyle
        case .heading(let level, let marker):
            attributes[.font] = headingFonts[min(level, 3) - 1]
            attributes[.paragraphStyle] = headingStyle
            markerLength = marker
        case .quote(let marker):
            attributes[.font] = body.adding(.italic)
            attributes[.foregroundColor] = palette.secondary
            attributes[.paragraphStyle] = quoteStyle
            markerLength = marker
        case .list(let marker):
            attributes[.paragraphStyle] = listStyle
            markerLength = marker
        case .sceneBreak:
            attributes[.foregroundColor] = palette.marker
            attributes[.paragraphStyle] = breakStyle
            attributes[.kern] = appearance.fontSize * 0.4
        }
        storage.setAttributes(attributes, range: enclosing)
        if markerLength > 0, lineRange.length >= markerLength {
            storage.addAttribute(.foregroundColor, value: palette.marker, range: NSRange(location: lineRange.location, length: markerLength))
        }
        guard lineRange.length > 1, kind != .sceneBreak else { return }
        applyInline(in: lineRange, of: storage)
    }

    private func applyInline(in range: NSRange, of storage: NSTextStorage) {
        let string = storage.string
        Self.bold.enumerateMatches(in: string, range: range) { match, _, _ in
            guard let match else { return }
            emphasise(match.range, marker: 2, trait: .bold, in: storage)
        }
        for regex in [Self.italicStar, Self.italicUnderscore] {
            regex.enumerateMatches(in: string, range: range) { match, _, _ in
                guard let match else { return }
                emphasise(match.range, marker: 1, trait: .italic, in: storage)
            }
        }
        Self.note.enumerateMatches(in: string, range: range) { match, _, _ in
            guard let match else { return }
            storage.addAttribute(.foregroundColor, value: palette.accent, range: match.range)
        }
    }

    private func emphasise(_ range: NSRange, marker: Int, trait: NSFontDescriptor.SymbolicTraits, in storage: NSTextStorage) {
        guard range.length > marker * 2 else { return }
        let inner = NSRange(location: range.location + marker, length: range.length - marker * 2)
        storage.enumerateAttribute(.font, in: inner) { value, subrange, _ in
            let font = (value as? NSFont) ?? body
            storage.addAttribute(.font, value: font.adding(trait), range: subrange)
        }
        let markerColor = palette.marker
        storage.addAttribute(.foregroundColor, value: markerColor, range: NSRange(location: range.location, length: marker))
        storage.addAttribute(.foregroundColor, value: markerColor, range: NSRange(location: NSMaxRange(range) - marker, length: marker))
    }
}

/// Turns the app's light Markdown into plain prose for reading aloud or exporting.
enum MarkdownText {
    /// Replaces formatting markers with spaces, so character positions still line up with the original.
    static func maskedForSpeech(_ text: String) -> String {
        var masked = ""
        masked.reserveCapacity(text.utf16.count)
        var atLineStart = true
        for ch in text {
            if ch == "\n" { atLineStart = true; masked.append(ch); continue }
            if ch == "*" || ch == "_" || (atLineStart && (ch == "#" || ch == ">")) {
                masked.append(String(repeating: " ", count: ch.utf16.count))
            } else {
                masked.append(ch)
                if ch != " " { atLineStart = false }
            }
        }
        return masked
    }

    static func plain(_ text: String) -> String {
        text.components(separatedBy: "\n").map { line -> String in
            var l = line
            switch MarkdownStyler.classify(line) {
            case .heading(_, let marker), .quote(let marker): l = String(line.dropFirst(min(marker, line.count)))
            case .sceneBreak: return "* * *"
            default: break
            }
            return l.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "")
                .replacingOccurrences(of: #"(?<![\w*])\*(?=\S)(.+?)(?<=\S)\*(?![\w*])"#, with: "$1", options: .regularExpression)
                .replacingOccurrences(of: #"(?<![\w_])_(?=\S)(.+?)(?<=\S)_(?![\w_])"#, with: "$1", options: .regularExpression)
        }.joined(separator: "\n")
    }
}
