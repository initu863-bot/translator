import AVFoundation
import TranslatorCore

@MainActor
final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    /// The language being spoken, or nil.
    var onChange: (Language?) -> Void = { _ in }
    private let synthesizer = AVSpeechSynthesizer()
    private var current: AVSpeechUtterance?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// Returns false when the language has no voice.
    func speak(_ text: String, in language: Language) -> Bool {
        stop()
        guard let voice = AVSpeechSynthesisVoice(language: language == .indonesian ? "id-ID" : "en-US") else {
            return false
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        current = utterance
        onChange(language)
        synthesizer.speak(utterance)
        return true
    }

    func stop() {
        guard current != nil else { return }
        current = nil
        onChange(nil)
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func finished(_ id: ObjectIdentifier) {
        guard let current, ObjectIdentifier(current) == id else { return }
        self.current = nil
        onChange(nil)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.finished(id) }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor in self.finished(id) }
    }
}
