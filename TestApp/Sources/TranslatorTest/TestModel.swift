import AppKit
import AVFoundation
import Network
import SwiftUI
import Translation

enum CheckStatus: String {
    case notRun = "NOT RUN"
    case running = "RUNNING"
    case waiting = "NEEDS YOU"
    case pass = "PASS"
    case fail = "FAIL"
}

struct Check {
    var status: CheckStatus = .notRun
    /// Shown in the window.
    var output = ""
    /// Longer version for "Copy results". Falls back to `output`.
    var report: String?
}

@MainActor
final class TestModel: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published var isOnline = true
    @Published var translationOnline = Check()
    @Published var translationOffline = Check()
    @Published var dictionary = Check()
    @Published var lookUp = Check()
    @Published var voiceIndonesian = Check()
    @Published var voiceEnglish = Check()
    @Published var downloadRequest: TranslationSession.Configuration?
    @Published var copied = false

    let lookUpAnchor = NSView()
    private let indonesian = Locale.Language(identifier: "id")
    private let english = Locale.Language(identifier: "en")
    private let monitor = NWPathMonitor()
    private let synthesizer = AVSpeechSynthesizer()
    private var speaking: ReferenceWritableKeyPath<TestModel, Check>?
    private var translationRun = 0

    override init() {
        super.init()
        synthesizer.delegate = self
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in self?.isOnline = online }
        }
        monitor.start(queue: .main)
    }

    // MARK: 1. Translation

    func runTranslation(afterDownload: Bool = false) async {
        let slot: ReferenceWritableKeyPath<TestModel, Check> = isOnline ? \.translationOnline : \.translationOffline
        let startedOnline = isOnline
        translationRun += 1
        let run = translationRun
        self[keyPath: slot] = Check(status: .running, output: "Translating…")

        let availability = LanguageAvailability()
        let statuses = [
            await availability.status(from: indonesian, to: english),
            await availability.status(from: english, to: indonesian),
        ]
        if statuses.contains(.unsupported) {
            self[keyPath: slot] = Check(status: .fail, output: "macOS says this language pair is not supported.")
            return
        }
        if statuses.contains(.supported) {
            if !startedOnline {
                self[keyPath: slot] = Check(
                    status: .fail, output: "The languages are not downloaded. Turn Wi-Fi on and run this again.")
            } else if afterDownload {
                self[keyPath: slot] = Check(
                    status: .waiting, output: "The languages are not ready yet. Wait a minute, then run this again.")
            } else {
                self[keyPath: slot] = Check(
                    status: .waiting, output: "macOS will ask to download the languages. Click Download.")
                if downloadRequest == nil {
                    downloadRequest = .init(source: indonesian, target: english)
                } else {
                    downloadRequest?.invalidate()
                }
            }
            return
        }

        Task {
            try? await Task.sleep(for: .seconds(45))
            if run == translationRun, self[keyPath: slot].status == .running {
                self[keyPath: slot] = Check(status: .fail, output: "No answer after 45 seconds.")
            }
        }

        let samples: [(String, Locale.Language, Locale.Language, String)] = [
            ("ID→EN", indonesian, english, "Saya ingin membeli sesuatu untuk ibu saya."),
            ("ID→EN", indonesian, english, "sesuatu"),
            ("EN→ID", english, indonesian, "I would like to buy something for my mother."),
            ("EN→ID", english, indonesian, "something"),
        ]
        var lines: [String] = []
        var passed = true
        for (label, source, target, text) in samples {
            do {
                let session = TranslationSession(installedSource: source, target: target)
                let start = Date()
                let result = try await session.translate(text).targetText
                let time = String(format: "%.1f s", Date().timeIntervalSince(start))
                lines.append("\(label)  \(text)  →  \(result)  (\(time))")
                if result.isEmpty { passed = false }
            } catch {
                lines.append("\(label)  \(text)  →  ERROR: \(error)")
                passed = false
            }
        }
        guard run == translationRun else { return }
        if startedOnline != isOnline {
            self[keyPath: slot] = Check(
                status: .waiting, output: "Wi-Fi changed during the test. Please run it again.")
            return
        }
        self[keyPath: slot] = Check(status: passed ? .pass : .fail, output: lines.joined(separator: "\n"))
    }

    func finishDownload(error: Error?) async {
        if let error {
            translationOnline = Check(status: .fail, output: "The language download did not finish: \(error)")
        } else {
            await runTranslation(afterDownload: true)
        }
    }

    // MARK: 2. Dictionary

    func runDictionary() {
        let reader = DictionaryReader()
        let all = reader.available()
        let activeNames = Set(reader.active().map { reader.name(of: $0) })
        let matches = all.filter { reader.name(of: $0).localizedCaseInsensitiveContains("indones") }
        var shown: [String] = []
        var report: [String] = []

        if !reader.missingFunctions.isEmpty {
            report.append("Missing functions: " + reader.missingFunctions.joined(separator: ", "))
        }
        guard let book = matches.first else {
            let output = all.isEmpty
                ? "macOS returned no list of dictionaries."
                : "The Indonesian–English dictionary was not found. In the Dictionary app, open Settings, tick it, wait for the download, then run this again."
            report.append(output)
            report.append("Dictionaries found: " + all.map { reader.name(of: $0) }.sorted().joined(separator: " | "))
            report.append(publicReport())
            dictionary = Check(status: .fail, output: output, report: report.joined(separator: "\n"))
            return
        }

        let name = reader.name(of: book)
        shown.append(name)
        report.append("Dictionary: \(name) (switched on: \(activeNames.contains(name) ? "yes" : "no"), matches: \(matches.count))")
        var passed = true
        for word in ["something", "sesuatu"] {
            let entries = reader.entries(for: word, in: book)
            let readable = entries.contains { !$0.text.isEmpty || !$0.html.isEmpty }
            if !readable { passed = false }
            let preview = entries.first.map { $0.text.isEmpty ? $0.html : $0.text } ?? "no entry"
            shown.append("\(word):  \(Self.shorten(Self.oneLine(preview), to: 260))")
            report.append("\n[\(word)] entries: \(entries.count)")
            for (index, entry) in entries.prefix(3).enumerated() {
                report.append("#\(index + 1) headword: \(entry.headword)")
                report.append("TEXT: \(Self.shorten(entry.text, to: 2500))")
                report.append("HTML: \(Self.shorten(entry.html, to: 9000))")
            }
        }
        report.append(publicReport())
        dictionary = Check(
            status: passed ? .pass : .fail,
            output: shown.joined(separator: "\n"),
            report: report.joined(separator: "\n"))
    }

    private func publicReport() -> String {
        ["something", "sesuatu"].map { word in
            let text = DictionaryReader.publicDefinition(of: word) ?? "nothing"
            return "Apple's documented call, \(word): \(Self.shorten(Self.oneLine(text), to: 300))"
        }.joined(separator: "\n")
    }

    // MARK: 3. Look Up popup

    func showLookUp(_ word: String) {
        let text = NSAttributedString(string: word, attributes: [.font: NSFont.systemFont(ofSize: 15)])
        lookUpAnchor.showDefinition(for: text, at: .zero)
        lookUp = Check(status: .waiting, output: "Did a popup show “\(word)” from the Indonesian–English dictionary?")
    }

    // MARK: 4. Voices

    func speakIndonesian() {
        speak("Halo, saya ingin membeli sesuatu.", language: "id-ID", slot: \.voiceIndonesian)
    }

    func speakEnglish() {
        speak("Hello, I would like to buy something.", language: "en-US", slot: \.voiceEnglish)
    }

    private func speak(_ text: String, language: String, slot: ReferenceWritableKeyPath<TestModel, Check>) {
        synthesizer.stopSpeaking(at: .immediate)
        guard let voice = AVSpeechSynthesisVoice(language: language) else {
            self[keyPath: slot] = Check(status: .fail, output: "No \(language) voice is installed.")
            return
        }
        let count = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == language }.count
        self[keyPath: slot] = Check(
            status: .running, output: "Voice: \(voice.name) (\(voice.language)), \(count) installed for this language")
        speaking = slot
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        synthesizer.speak(utterance)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            guard let slot = self.speaking, self[keyPath: slot].status == .running else { return }
            self[keyPath: slot].status = .waiting
        }
    }

    // MARK: Answers and report

    func answer(_ slot: ReferenceWritableKeyPath<TestModel, Check>, yes: Bool) {
        self[keyPath: slot].status = yes ? .pass : .fail
        self[keyPath: slot].output += yes ? "\nYou answered: yes" : "\nYou answered: no"
    }

    var report: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        func section(_ title: String, _ check: Check) -> String {
            "## \(title): \(check.status.rawValue)\n\(check.report ?? check.output)"
        }
        return [
            "Translator Test \(version), macOS \(ProcessInfo.processInfo.operatingSystemVersionString)",
            section("1a. Translation, online", translationOnline),
            section("1b. Translation, offline", translationOffline),
            section("2. Dictionary", dictionary),
            section("3. Look Up popup", lookUp),
            section("4a. Indonesian voice", voiceIndonesian),
            section("4b. English voice", voiceEnglish),
        ].joined(separator: "\n\n")
    }

    func copyReport() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }

    static func shorten(_ text: String, to limit: Int) -> String {
        text.count <= limit ? text : "\(text.prefix(limit))… [\(text.count) characters in total]"
    }

    static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
