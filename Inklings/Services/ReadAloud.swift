import AVFoundation
import Observation

/// Reads the page aloud with the best installed voice, highlighting each word as it is spoken.
/// Hearing a draft is the quickest way to catch clumsy rhythm, and essential for speeches.
@MainActor
@Observable
final class ReadAloud {
    private(set) var isSpeaking = false
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private let delegate = SpeechDelegate()
    @ObservationIgnored private weak var editor: EditorController?
    @ObservationIgnored private var offset = 0

    init() {
        synthesizer.delegate = delegate
        delegate.onWord = { [weak self] range in
            guard let self, self.isSpeaking else { return }
            self.editor?.setSpokenRange(NSRange(location: self.offset + range.location, length: range.length))
        }
        delegate.onEnd = { [weak self] in self?.finish() }
    }

    /// Reads the selection, or everything from the cursor to the end of the section.
    func toggle(editor: EditorController) {
        if isSpeaking { stop(); return }
        guard let snap = editor.snapshot() else { return }
        let ns = snap.text as NSString
        let range: NSRange
        if snap.hasSelection {
            range = snap.selection
        } else {
            let start = snap.selection.location >= ns.length ? 0 : ns.paragraphRange(for: snap.selection).location
            range = NSRange(location: start, length: ns.length - start)
        }
        guard range.length > 0 else { return }
        self.editor = editor
        offset = range.location
        let text = MarkdownText.maskedForSpeech(ns.substring(with: range))
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.bestVoice()
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.98
        utterance.postUtteranceDelay = 0.1
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    func stop() {
        synthesizer.stopSpeaking(at: .word)
        finish()
    }

    private func finish() {
        isSpeaking = false
        editor?.setSpokenRange(nil)
    }

    private static func bestVoice() -> AVSpeechSynthesisVoice? {
        let language = Locale.current.language.languageCode?.identifier ?? "en"
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix(language) }
        let regional = voices.filter { $0.language == AVSpeechSynthesisVoice.currentLanguageCode() }
        let pool = regional.isEmpty ? voices : regional
        return pool.first { $0.quality == .premium }
            ?? pool.first { $0.quality == .enhanced }
            ?? AVSpeechSynthesisVoice(language: AVSpeechSynthesisVoice.currentLanguageCode())
    }
}

/// Receives speech callbacks off the main thread and hands them to the main actor.
private nonisolated final class SpeechDelegate: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    @MainActor var onWord: ((NSRange) -> Void)?
    @MainActor var onEnd: (() -> Void)?

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange, utterance: AVSpeechUtterance) {
        let range = characterRange
        Task { @MainActor in self.onWord?(range) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.onEnd?() }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.onEnd?() }
    }
}
