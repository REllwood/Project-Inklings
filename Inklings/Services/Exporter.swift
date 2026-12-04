import AppKit
import UniformTypeIdentifiers

enum ExportFormat: String, CaseIterable, Identifiable {
    case docx, pdf, rtf, markdown, text
    var id: String { rawValue }

    var title: String {
        switch self {
        case .docx: "Word Document"
        case .pdf: "PDF"
        case .rtf: "Rich Text"
        case .markdown: "Markdown"
        case .text: "Plain Text"
        }
    }

    var fileExtension: String {
        switch self {
        case .docx: "docx"
        case .pdf: "pdf"
        case .rtf: "rtf"
        case .markdown: "md"
        case .text: "txt"
        }
    }

    var type: UTType {
        switch self {
        case .docx: UTType(filenameExtension: "docx") ?? .data
        case .pdf: .pdf
        case .rtf: .rtf
        case .markdown: UTType(filenameExtension: "md") ?? .plainText
        case .text: .plainText
        }
    }
}

/// Writes the manuscript out: Word and Rich Text in standard manuscript format, a book-style PDF,
/// or the raw Markdown.
enum Exporter {
    static func export(_ document: ProjectDocument, as format: ExportFormat, from window: NSWindow?) {
        document.saveNow()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format.type]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "\(document.project.displayTitle).\(format.fileExtension)"
        let handler: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            write(document, as: format, to: url)
        }
        if let window { panel.beginSheetModal(for: window, completionHandler: handler) } else { panel.begin(completionHandler: handler) }
    }

    static func write(_ document: ProjectDocument, as format: ExportFormat, to url: URL) {
        switch format {
        case .markdown:
            try? Data(markdown(document).utf8).write(to: url, options: .atomic)
        case .text:
            try? Data(MarkdownText.plain(markdown(document)).utf8).write(to: url, options: .atomic)
        case .docx, .rtf:
            let text = attributed(document, book: false)
            let type: NSAttributedString.DocumentType = format == .docx ? .officeOpenXML : .rtf
            if let data = try? text.data(from: NSRange(location: 0, length: text.length), documentAttributes: [.documentType: type]) {
                try? data.write(to: url, options: .atomic)
            }
        case .pdf:
            writePDF(document, to: url)
        }
    }

    static func markdown(_ document: ProjectDocument) -> String {
        let project = document.project
        var out = "# \(project.displayTitle)\n\n"
        if !project.subtitle.isEmpty { out += "*\(project.subtitle)*\n\n" }
        if !project.author.isEmpty { out += "by \(project.author)\n\n" }
        for section in project.sections {
            out += "## \(section.title)\n\n\(document.text(for: section.id).trimmingCharacters(in: .whitespacesAndNewlines))\n\n"
        }
        return out
    }

    /// Book style for PDF, or double-spaced manuscript format for Word and Rich Text.
    static func attributed(_ document: ProjectDocument, book: Bool) -> NSAttributedString {
        let project = document.project
        let size: CGFloat = book ? 11.5 : 12
        let body: NSFont = book
            ? NSFont.systemFont(ofSize: size).withDesign(.serif)
            : (NSFont(name: "Times New Roman", size: size) ?? NSFont.systemFont(ofSize: size).withDesign(.serif))
        let out = NSMutableAttributedString()

        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        centered.paragraphSpacing = size
        // The first paragraph's spacing-before is ignored, so a tall empty line pushes the title down.
        let spacer = NSMutableParagraphStyle()
        spacer.minimumLineHeight = book ? 170 : 200
        spacer.maximumLineHeight = book ? 170 : 200
        out.append(NSAttributedString(string: "\n", attributes: [.font: body, .paragraphStyle: spacer]))
        out.append(NSAttributedString(string: project.displayTitle + "\n", attributes: [.font: body.sized(size * 2.4), .paragraphStyle: centered]))
        if !project.subtitle.isEmpty {
            out.append(NSAttributedString(string: project.subtitle + "\n", attributes: [.font: body.sized(size * 1.3).adding(.italic), .paragraphStyle: centered]))
        }
        if !project.author.isEmpty {
            out.append(NSAttributedString(string: project.author + "\n", attributes: [.font: body.sized(size * 1.2), .paragraphStyle: centered]))
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = book ? 1.3 : 2.0
        paragraph.firstLineHeadIndent = project.indentParagraphs || !book ? size * 2 : 0
        paragraph.paragraphSpacing = project.indentParagraphs || !book ? 0 : size * 0.7
        paragraph.alignment = book ? .justified : .natural
        paragraph.hyphenationFactor = book ? 0.6 : 0
        let firstParagraph = paragraph.mutableCopy() as! NSMutableParagraphStyle
        firstParagraph.firstLineHeadIndent = 0

        let labelStyle = centered.mutableCopy() as! NSMutableParagraphStyle
        labelStyle.paragraphSpacingBefore = book ? 110 : 72
        labelStyle.paragraphSpacing = size * 0.5
        let chapterStyle = centered.mutableCopy() as! NSMutableParagraphStyle
        chapterStyle.paragraphSpacing = size * 2.2

        for (index, section) in project.sections.enumerated() {
            let label = "\(project.kind.sectionNoun) \(index + 1)".uppercased()
            out.append(NSAttributedString(string: label + "\n", attributes: [.font: body.sized(size * 0.8), .kern: 2.0, .paragraphStyle: labelStyle]))
            out.append(NSAttributedString(string: section.title + "\n", attributes: [.font: body.sized(size * 1.7), .paragraphStyle: chapterStyle]))
            var first = true
            for line in document.text(for: section.id).components(separatedBy: "\n") {
                let kind = MarkdownStyler.classify(line)
                switch kind {
                case .blank:
                    continue
                case .sceneBreak:
                    out.append(NSAttributedString(string: "*   *   *\n", attributes: [.font: body, .paragraphStyle: centered]))
                    first = true
                case .heading(_, let marker):
                    out.append(inline(String(line.dropFirst(marker)), font: body.sized(size * 1.25), style: centered))
                    first = true
                case .quote(let marker):
                    out.append(inline(String(line.dropFirst(marker)), font: body.adding(.italic), style: firstParagraph))
                default:
                    out.append(inline(line, font: body, style: first ? firstParagraph : paragraph))
                    first = false
                }
            }
        }
        return out
    }

    /// Converts a line's Markdown emphasis into fonts, dropping the markers.
    private static func inline(_ line: String, font: NSFont, style: NSParagraphStyle) -> NSAttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let parsed = (try? AttributedString(markdown: line, options: options)) ?? AttributedString(line)
        let out = NSMutableAttributedString()
        for run in parsed.runs {
            var runFont = font
            if let intent = run.inlinePresentationIntent {
                if intent.contains(.stronglyEmphasized) { runFont = runFont.adding(.bold) }
                if intent.contains(.emphasized) { runFont = runFont.adding(.italic) }
            }
            out.append(NSAttributedString(string: String(parsed[run.range].characters), attributes: [.font: runFont, .paragraphStyle: style]))
        }
        out.append(NSAttributedString(string: "\n", attributes: [.font: font, .paragraphStyle: style]))
        return out
    }

    private static func writePDF(_ document: ProjectDocument, to url: URL) {
        let info = NSPrintInfo(dictionary: [.jobSavingURL: url])
        info.jobDisposition = .save
        info.paperSize = NSPrintInfo.shared.paperSize
        info.topMargin = 72
        info.bottomMargin = 72
        info.leftMargin = 72
        info.rightMargin = 72
        info.horizontalPagination = .fit
        info.verticalPagination = .automatic
        info.isVerticallyCentered = false
        let width = info.paperSize.width - info.leftMargin - info.rightMargin
        let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: width, height: 100))
        textView.textStorage?.setAttributedString(attributed(document, book: true))
        textView.isVerticallyResizable = true
        textView.textContainer?.widthTracksTextView = true
        if let container = textView.textContainer { textView.layoutManager?.ensureLayout(for: container) }
        textView.sizeToFit()
        let operation = NSPrintOperation(view: textView, printInfo: info)
        operation.showsPrintPanel = false
        operation.showsProgressPanel = false
        operation.run()
    }
}
