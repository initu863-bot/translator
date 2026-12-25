import AppKit
import SwiftUI
import Translation
import TranslatorCore

@MainActor
final class AppModel: ObservableObject {
    enum Screen { case translation, entry, history, settings }

    enum Output: Equatable {
        case empty
        case loading
        case done
        case failed(TranslationProblem)
    }

    static let characterLimit = 10_000

    @Published var screen = Screen.translation
    @Published private(set) var source: Language
    @Published private(set) var text = ""
    @Published private(set) var translation = ""
    @Published private(set) var output = Output.empty
    /// The translation is taking long enough to say so.
    @Published private(set) var isSlow = false
    @Published private(set) var lookups: [Lookup] = []
    /// The dictionary shown behind "More".
    @Published private(set) var openBook = Book.english
    @Published private(set) var foldedBooks: Set<Book> {
        didSet { defaults.set(foldedBooks.map(\.rawValue), forKey: "foldedBooks") }
    }
    /// Pinned, the window stays on screen, and reopens where it was left.
    @Published var isPinned: Bool {
        didSet {
            defaults.set(isPinned, forKey: "isPinned")
            pinChanged()
        }
    }
    @Published private(set) var historyItems: [HistoryItem]
    @Published private(set) var speaking: Language?
    @Published private(set) var showsCopied = false
    @Published private(set) var notice: String?
    @Published private(set) var focusRequest = 0
    @Published private(set) var shortcut: Shortcut
    @Published private(set) var shortcutProblem: String?
    @Published var isRecordingShortcut = false {
        didSet { if isRecordingShortcut != oldValue { recordingChanged() } }
    }
    @Published var downloadRequest: TranslationSession.Configuration?
    @Published private(set) var isDownloading = false
    @Published var autoPaste: Bool { didSet { defaults.set(autoPaste, forKey: "autoPaste") } }
    @Published var autoCopy: Bool { didSet { defaults.set(autoCopy, forKey: "autoCopy") } }

    var target: Language { source.other }
    /// Registers a shortcut, or turns it off with nil. Returns false when it is taken.
    var registerShortcut: (Shortcut?) -> Bool = { _ in true }
    var pinChanged: () -> Void = {}
    /// Apple's Look Up popup appears here.
    let lookUpAnchor = NSView()

    private let translator: Translating
    private let dictionary: DictionaryLooking
    private let clipboard: Clipboard
    private let history: History
    private let defaults: UserDefaults
    private let speaker = Speaker()

    private var work: Task<Void, Never>?
    private var settling: Task<Void, Never>?
    private var copiedReset: Task<Void, Never>?
    private var noticeReset: Task<Void, Never>?
    private var requestID = 0
    private var lastChange = Date.distantPast
    private var isSettled = true
    /// Auto copy only follows text the person typed or pasted, never auto-pasted text.
    private var isUserText = false
    private(set) var isOpen = false
    /// The clipboard when the window got the keyboard. Nil while another window has it.
    private var clipboardCount: Int?

    init(
        translator: Translating, dictionary: DictionaryLooking, clipboard: Clipboard,
        history: History, defaults: UserDefaults
    ) {
        self.translator = translator
        self.dictionary = dictionary
        self.clipboard = clipboard
        self.history = history
        self.defaults = defaults
        source = defaults.string(forKey: "source").flatMap(Language.init(rawValue:)) ?? .indonesian
        autoPaste = defaults.bool(forKey: "autoPaste")
        autoCopy = defaults.bool(forKey: "autoCopy")
        isPinned = defaults.bool(forKey: "isPinned")
        foldedBooks = Set((defaults.stringArray(forKey: "foldedBooks") ?? []).compactMap(Book.init(rawValue:)))
        shortcut = defaults.data(forKey: "shortcut")
            .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .standard
        historyItems = history.items
        speaker.onChange = { [weak self] in self?.speaking = $0 }
    }

    // MARK: Opening and closing

    /// `selection` is text sent from another app's right-click menu.
    func opened(with selection: String? = nil) {
        isOpen = true
        screen = .translation
        notice = nil
        if let selection {
            history.endDraft()
            replaceText(selection, isUserText: false)
        } else if autoPaste, let pasted = clipboard.autoPasteText() {
            history.endDraft()
            replaceText(pasted, isUserText: false)
        }
        focusRequest += 1
    }

    func closed() {
        if output == .done { settle() }
        isOpen = false
        isRecordingShortcut = false
        speaker.stop()
        history.endDraft()
        lostKeyboard()
    }

    func gotKeyboard() {
        clipboardCount = clipboard.changeCount
    }

    /// Whatever was copied while the window had the keyboard came from the window.
    func lostKeyboard() {
        if let clipboardCount, clipboardCount != clipboard.changeCount { clipboard.markSeen() }
        clipboardCount = nil
    }

    // MARK: Text

    func edited(_ newText: String) {
        guard newText != text else { return }
        text = newText
        isUserText = true
        translate(after: 0.35)
    }

    func paste() {
        switch clipboard.paste() {
        case .text(let pasted):
            replaceText(pasted, isUserText: true)
            focusRequest += 1
        case .empty:
            show("There is no text to paste.")
        case .concealed:
            show("That item is marked as private, so it wasn’t pasted.")
        case .blocked:
            show("macOS is blocking this. Allow Translator in System Settings, Privacy & Security, Paste from Other Apps.")
        }
    }

    func switchDirection() {
        setSource(target)
        translate(after: 0)
    }

    func reopen(_ item: HistoryItem) {
        setSource(item.source)
        text = item.text
        isUserText = false
        beginRequest()
        translation = item.translation
        output = .done
        isSettled = true
        history.endDraft()
        updateLookup(item.text)
        screen = .translation
        focusRequest += 1
    }

    func retry() { translate(after: 0) }

    private func replaceText(_ newText: String, isUserText: Bool) {
        text = newText
        self.isUserText = isUserText
        translate(after: 0)
    }

    private func setSource(_ language: Language) {
        source = language
        defaults.set(language.rawValue, forKey: "source")
    }

    // MARK: Translating

    private func beginRequest() {
        work?.cancel()
        settling?.cancel()
        speaker.stop()
        requestID += 1
        lastChange = Date()
        isSettled = false
        notice = nil
        showsCopied = false
        isSlow = false
    }

    private func translate(after delay: Double) {
        beginRequest()
        let id = requestID
        let wanted = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if wanted.isEmpty {
            translation = ""
            output = .empty
            lookups = []
            return
        }
        if wanted.count > Self.characterLimit {
            translation = ""
            output = .failed(.tooLong)
            lookups = []
            return
        }

        output = .loading
        let from = source
        work = Task {
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            guard id == requestID else { return }
            updateLookup(wanted)
            watch(id)
            do {
                let result = try await translator.translate(wanted, from: from)
                guard id == requestID else { return }
                translation = result
                output = .done
                settleLater(id)
            } catch {
                guard id == requestID, !(error is CancellationError) else { return }
                translation = ""
                output = .failed(error as? TranslationProblem ?? .failed)
            }
        }
    }

    private func watch(_ id: Int) {
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            if id == requestID, output == .loading { isSlow = true }
            try? await Task.sleep(for: .seconds(30))
            guard id == requestID, output == .loading else { return }
            beginRequest()
            translation = ""
            output = .failed(.noAnswer)
        }
    }

    private func updateLookup(_ text: String) {
        guard let term = Query.lookupTerm(in: text) else {
            lookups = []
            return
        }
        lookups = Book.books(for: source).map {
            Lookup(book: $0, term: term, result: dictionary.lookUp(term, in: $0, source: source))
        }
        // A phrase that has no entry is normal, and so is a word that only some dictionaries have.
        if !Query.isSingleWord(term) || lookups.contains(where: { $0.result != .notFound }) {
            lookups.removeAll { $0.result == .notFound }
        }
    }

    func toggleFold(_ book: Book) {
        foldedBooks.formSymmetricDifference([book])
    }

    func openEntry(_ book: Book) {
        openBook = book
        screen = .entry
    }

    /// Typing counts as stopped after a second without changes.
    private func settleLater(_ id: Int) {
        settling = Task {
            let rest = 1 - Date().timeIntervalSince(lastChange)
            if rest > 0 { try? await Task.sleep(for: .seconds(rest)) }
            guard !Task.isCancelled, id == requestID else { return }
            settle()
        }
    }

    private func settle() {
        guard !isSettled else { return }
        isSettled = true
        history.add(HistoryItem(
            source: source, text: text.trimmingCharacters(in: .whitespacesAndNewlines), translation: translation))
        historyItems = history.items
        if autoCopy, isUserText, isOpen { copy() }
    }

    // MARK: Copy, speak, look up

    func copy() {
        guard output == .done else { return }
        clipboard.copy(translation)
        showsCopied = true
        copiedReset?.cancel()
        copiedReset = Task {
            try? await Task.sleep(for: .seconds(1.4))
            if !Task.isCancelled { showsCopied = false }
        }
    }

    func toggleSpeech(_ language: Language) {
        if speaking == language { return speaker.stop() }
        let spoken = language == source ? text : translation
        guard !spoken.isEmpty else { return }
        if !speaker.speak(spoken, in: language) {
            show("No \(language.name) voice is installed on this Mac.")
        }
    }

    func showLookUpPopup(_ term: String) {
        NSApp.activate()
        let word = NSAttributedString(string: term, attributes: [.font: NSFont.systemFont(ofSize: 15)])
        lookUpAnchor.showDefinition(for: word, at: .zero)
    }

    private func show(_ message: String) {
        notice = message
        noticeReset?.cancel()
        noticeReset = Task {
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { notice = nil }
        }
    }

    // MARK: Language download

    func downloadLanguages() {
        isDownloading = true
        NSApp.activate()
        if downloadRequest == nil {
            downloadRequest = .init(source: source.locale, target: target.locale)
        } else {
            downloadRequest?.invalidate()
        }
    }

    func downloadEnded(_ error: Error?) {
        isDownloading = false
        if let error {
            NSLog("Language download: \(error)")
            show("The languages didn’t download. Check your connection and try again.")
        } else {
            retry()
        }
    }

    // MARK: History

    func delete(_ item: HistoryItem) {
        history.delete(item.id)
        historyItems = history.items
    }

    func clearHistory() {
        history.clear()
        historyItems = []
    }

    // MARK: Shortcut

    private func recordingChanged() {
        if isRecordingShortcut {
            shortcutProblem = nil
            _ = registerShortcut(nil)
        } else {
            _ = registerShortcut(shortcut)
        }
    }

    func setShortcut(_ new: Shortcut) {
        let old = shortcut
        shortcut = new
        isRecordingShortcut = false
        if registerShortcut(new) {
            shortcutProblem = nil
            defaults.set(try? JSONEncoder().encode(new), forKey: "shortcut")
        } else {
            shortcut = old
            _ = registerShortcut(old)
            shortcutProblem = "\(new.label) is already in use. Choose another."
        }
    }

    func shortcutUnavailable() {
        shortcutProblem = "\(shortcut.label) is already in use. Choose another."
    }
}
