import AppKit
import AVFoundation
import Carbon.HIToolbox
import SwiftUI
import TranslatorCore

/// Runs only on the build machine. It drives the real window with stand-in translations,
/// checks how it behaves, and saves a picture of every state in light and dark mode.
@MainActor
final class BuildCheck {
    private final class SampleTranslator: Translating {
        var problem: TranslationProblem?
        var delay = 0.05
        var results: [String: String] = [
            "house": "rumah", "rumah": "house", "zzyzx": "zzyzx", "on the other hand": "di sisi lain",
            "Saya ingin membeli sesuatu untuk ibu saya.": "I want to buy something for my mother.",
            "I want to buy something for my mother.": "Saya ingin membeli sesuatu untuk ibu saya.",
        ]

        func translate(_ text: String, from source: Language) async throws -> String {
            try await Task.sleep(for: .seconds(delay))
            if let problem { throw problem }
            return results[text] ?? "[\(source.other.name)] \(text)"
        }
    }

    /// Invented entries, so no dictionary text is in the repository.
    private final class SampleDictionary: DictionaryLooking {
        var forced: Lookup?

        func lookUp(_ term: String, source: Language) -> Lookup {
            if let forced { return forced }
            typealias Entry = DictionaryEntry
            func sense(_ number: String, _ meaning: String?, _ examples: [(String, String)], note: String? = nil) -> Entry.Sense {
                Entry.Sense(
                    number: number, note: note, meaning: meaning,
                    examples: examples.map { Entry.Example(text: $0.0, translation: $0.1) })
            }
            guard term == "house" else { return .notFound(term) }
            let noun = Entry.Group(partOfSpeech: "noun", senses: [
                sense("1", "rumah", [
                    ("we live in a small house by the river", "kami tinggal di rumah kecil di tepi sungai"),
                    ("come to my house tomorrow", "datanglah ke rumah saya besok"),
                ]),
                sense("2", "penonton", [("the house was full every night", "gedung itu penuh penonton setiap malam")], note: "in a theater"),
                sense("3", "wangsa", [("the ruling house", "wangsa yang berkuasa")]),
            ])
            let verb = Entry.Group(partOfSpeech: "verb", senses: [
                sense("1", "menampung", [("the building houses forty families", "gedung itu menampung empat puluh keluarga")]),
            ])
            return .entry(Entry(source: .english, sections: [
                Entry.Section(headword: "house", groups: [noun, verb]),
                Entry.Section(headword: "housing", groups: [Entry.Group(partOfSpeech: "noun", senses: [sense("1", "perumahan", [])])]),
            ]))
        }
    }

    private let folder: URL
    private let translator = SampleTranslator()
    private let dictionary = SampleDictionary()
    private let pasteboard = NSPasteboard(name: NSPasteboard.Name("local.translator.check"))
    private var failures = 0
    private var model: AppModel!
    private var controller: PanelController!
    private var item: NSStatusItem!

    init(folder: URL) { self.folder = folder }

    func run() async {
        let suite = "local.translator.check"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let historyFile = folder.appendingPathComponent("history.json")
        try? FileManager.default.removeItem(at: historyFile)
        model = AppModel(
            translator: translator, dictionary: dictionary, clipboard: Clipboard(pasteboard: pasteboard),
            history: History(file: historyFile), defaults: defaults)
        item = AppDelegate.makeStatusItem(target: self, action: #selector(pressed))
        controller = PanelController(model: model) { [weak self] in AppDelegate.frame(of: self?.item) }

        await AppDelegate.waitForMenuBar(item)
        pasteboard.clearContents()
        checkParts()
        await checkWindow()
        await checkTyping()
        await checkClipboard()
        await checkShortcut()
        await pictures()

        log(failures == 0 ? "DONE" : "FAILED: \(failures)")
        exit(failures == 0 ? 0 : 1)
    }

    @objc private func pressed() { controller.toggle() }

    // MARK: Checks

    private func checkParts() {
        for face in Typeface.allCases {
            check("font \(face.rawValue)", NSFont(name: face.rawValue, size: 16)?.fontName == face.rawValue)
        }
        let real = DictionaryService().lookUp("house", source: .english)
        log("real dictionary on this machine: \(real)")
        log("voices: \(["id-ID", "en-US"].map { AVSpeechSynthesisVoice(language: $0)?.name ?? "none" })")
    }

    private func checkWindow() async {
        item.button?.performClick(nil)
        controller.open()
        await wait(0.5)
        let screen = NSScreen.screens[0].frame
        check("window opens", controller.isOpen)
        check("window has the keyboard", controller.panel.isKeyWindow)
        check("window is on screen", screen.contains(controller.panel.frame))
        log("icon \(AppDelegate.frame(of: item) ?? .zero), window \(controller.panel.frame), screen \(screen)")
        await screenshot("00-screen")
        let lost = PanelController(model: model) { NSRect(x: 0, y: -11, width: 22, height: 22) }
        lost.open()
        check("window is on screen before the icon is placed", screen.contains(lost.panel.frame))
        lost.close()
        controller.open()
        await wait(0.3)
        check("typing goes to the input", controller.panel.firstResponder is InputTextView)
        press(53, "\u{1b}")
        await wait(0.2)
        check("Esc closes", !controller.isOpen)
        controller.toggle()
        await wait(0.2)
        controller.toggle()
        check("toggling twice leaves it closed", !controller.isOpen)
    }

    private func checkTyping() async {
        controller.open()
        await wait(0.3)
        model.switchDirection()
        check("direction switches", model.source == .english)
        input?.insertText("house", replacementRange: NSRange(location: NSNotFound, length: 0))
        await wait(0.8)
        check("typing translates", model.translation == "rumah" && model.output == .done)
        check("dictionary entry shows", { if case .entry = model.lookup { true } else { false } }())
        check("not in history while typing", model.historyItems.isEmpty)
        await wait(0.8)
        check("history keeps it", model.historyItems.map(\.text) == ["house"])
        check("auto copy off copies nothing", pasteboard.string(forType: .string) == nil)

        model.screen = .history
        await wait(0.2)
        model.screen = .translation
        await wait(0.2)
        check("going back keeps the text", input?.string == "house" && model.translation == "rumah")

        model.switchDirection()
        check("switching keeps the text", model.text == "house" && model.source == .indonesian)
        model.switchDirection()
        await wait(0.3)

        press(8, "c", [.command, .shift])
        check("⇧⌘C copies", pasteboard.string(forType: .string) == "rumah" && model.showsCopied)
        controller.close()
    }

    private func checkClipboard() async {
        // Closed first, because anything copied while the window is open counts as its own.
        func put(_ text: String, concealed: Bool = false) {
            controller.close()
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            if concealed { pasteboard.setString("", forType: .init("org.nspasteboard.ConcealedType")) }
        }
        model.autoPaste = true
        await reopen()
        check("its own copy is not auto pasted", model.text == "house")

        put("secret", concealed: true)
        await reopen()
        check("concealed text is not auto pasted", model.text == "house")
        model.paste()
        check("concealed text is not pasted", model.text == "house" && model.notice != nil)

        model.autoCopy = true
        put("on the other hand")
        await reopen()
        await wait(1.5)
        check("auto paste loads and translates", model.translation == "di sisi lain")
        check("auto copy leaves auto-pasted text alone", pasteboard.string(forType: .string) == "on the other hand")

        input?.selectAll(nil)
        input?.insertText("house", replacementRange: input!.selectedRange())
        await wait(0.8)
        check("auto copy waits", pasteboard.string(forType: .string) == "on the other hand")
        await wait(1)
        check("auto copy copies", pasteboard.string(forType: .string) == "rumah")
        await reopen()
        check("the auto copy is not pasted back", model.text == "house")

        // Copying from the window by hand counts as its own text too.
        pasteboard.clearContents()
        pasteboard.setString("rum", forType: .string)
        await reopen()
        check("text copied inside the window is not pasted back", model.text == "house")

        model.autoPaste = false
        model.autoCopy = false
        put("rumah")
        await reopen()
        check("auto paste off pastes nothing", model.text == "house")
        model.paste()
        await wait(0.4)
        check("Paste button works", model.text == "rumah")
        input?.selectAll(nil)
        press(7, "x", .command)
        check("⌘X reaches the input", model.text.isEmpty)
        input?.doCommand(by: #selector(NSResponder.insertTab(_:)))
        check("Tab types nothing", model.text.isEmpty)
        controller.close()
    }

    private func checkShortcut() async {
        var opened = 0
        let hotKey = HotKey { opened += 1 }
        check("⌃⌥T registers", hotKey.register(.standard))
        check("shortcut label", Shortcut.standard.label == "⌃⌥T")
        var event: EventRef?
        var id = EventHotKeyID(signature: 0x5452_4E53, id: 1)
        CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, 0, &event)
        SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                          MemoryLayout<EventHotKeyID>.size, &id)
        SendEventToEventTarget(event, GetApplicationEventTarget())
        await wait(0.2)
        check("shortcut runs its action", opened == 1)
        hotKey.unregister()
        let typed = keyEvent(40, "k", [.command, .option])
        check("new shortcut is read", Shortcut(event: typed)?.label == "⌥⌘K")
        check("a plain letter is refused", Shortcut(event: keyEvent(40, "k", [])) == nil)
    }

    // MARK: Pictures

    private func pictures() async {
        controller.open()
        model.clearHistory()
        await set("")
        await picture("01-empty")

        await set("house", .english)
        await picture("02-word")
        await screenshot("02-screen")
        model.toggleSpeech(.english)
        check("speaker starts", model.speaking == .english)
        model.toggleSpeech(.english)
        check("speaker stops", model.speaking == nil)
        model.screen = .entry
        await picture("03-full-entry")
        model.screen = .translation

        await set("Saya ingin membeli sesuatu untuk ibu saya.", .indonesian)
        model.autoPaste = true
        await picture("04-sentence")
        model.autoPaste = false

        await set("zzyzx", .english)
        await picture("05-no-entry")
        dictionary.forced = .unreadable("house")
        await set("house", .english)
        await picture("06-dictionary-unreadable")
        dictionary.forced = .notInstalled("house")
        await set("house", .english, again: true)
        await picture("07-dictionary-missing")
        dictionary.forced = nil

        let long = Array(repeating: "Saya ingin membeli sesuatu untuk ibu saya, tetapi toko itu sudah tutup.", count: 14)
            .joined(separator: " ")
        await set(long, .indonesian)
        await picture("08-long")
        check("long text stays compact", controller.panel.frame.height < 620)
        await set("Donaudampfschifffahrtsgesellschaftskapitänsmütze", .english)
        await picture("09-long-word")
        await set(String(repeating: "terlalu panjang ", count: 700), .indonesian)
        await picture("10-too-long")

        translator.delay = 3
        await set("menunggu", .indonesian, settle: 0.9)
        await picture("11-loading")
        translator.delay = 0.05
        for (name, problem) in [("12-languages-missing", TranslationProblem.languagesMissing), ("13-failed", .failed)] {
            translator.problem = problem
            await set("Selamat pagi, \(name)", .indonesian)
            await picture(name)
        }
        translator.problem = nil

        model.clearHistory()
        model.screen = .history
        await picture("14-history-empty")
        model.screen = .translation
        for (text, source) in [
            ("I want to buy something for my mother.", Language.english), ("house", .english),
            ("Saya ingin membeli sesuatu untuk ibu saya.", .indonesian), ("rumah", .indonesian),
        ] {
            await set(text, source, settle: 1.4)
        }
        check("history has four", model.historyItems.count == 4)
        model.screen = .history
        await picture("15-history")
        let first = model.historyItems[1]
        model.reopen(first)
        check("history reopens", model.text == first.text && model.source == first.source && model.output == .done)
        model.delete(first)
        check("history deletes one", model.historyItems.count == 3)
        model.screen = .settings
        model.autoCopy = true
        await picture("16-settings")
        model.isRecordingShortcut = true
        await picture("17-settings-recording")
        press(53, "\u{1b}")
        controller.close()
    }

    private func set(_ text: String, _ source: Language? = nil, again: Bool = false, settle: Double = 0.7) async {
        if let source, model.source != source { model.switchDirection() }
        if again { model.edited("") }
        model.edited(text)
        await wait(settle)
    }

    private func picture(_ name: String) async {
        await wait(0.3)
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            controller.panel.appearance = NSAppearance(named: appearance)
            await wait(0.15)
            guard let view = controller.panel.contentView,
                let bitmap = NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width) * 2, pixelsHigh: Int(view.bounds.height) * 2,
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
            else { continue }
            bitmap.size = view.bounds.size
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?
                .write(to: folder.appendingPathComponent("\(name)-\(suffix).png"))
        }
        controller.panel.appearance = nil
    }

    /// The real screen, with the menu bar and the window's shadow.
    private func screenshot(_ name: String) async {
        let capture = Process()
        capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        capture.arguments = ["-x", folder.appendingPathComponent("\(name).png").path]
        try? capture.run()
        await wait(1.5)
        if capture.isRunning { capture.terminate() }
    }

    // MARK: Helpers

    private var input: InputTextView? { find(controller.panel.contentView) }

    private func find(_ view: NSView?) -> InputTextView? {
        guard let view else { return nil }
        if let match = view as? InputTextView { return match }
        for child in view.subviews { if let match = find(child) { return match } }
        return nil
    }

    private func reopen() async {
        controller.close()
        controller.open()
        await wait(0.4)
    }

    private func keyEvent(_ code: UInt16, _ text: String, _ flags: NSEvent.ModifierFlags) -> NSEvent {
        NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: controller.panel.windowNumber, context: nil, characters: text,
            charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)!
    }

    private func press(_ code: UInt16, _ text: String, _ flags: NSEvent.ModifierFlags = []) {
        let event = keyEvent(code, text, flags)
        if flags.contains(.command) {
            _ = controller.panel.performKeyEquivalent(with: event)
        } else {
            controller.panel.sendEvent(event)
        }
    }

    private func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }

    private func check(_ name: String, _ passed: Bool) {
        if !passed { failures += 1 }
        log("\(passed ? "PASS" : "FAIL")  \(name)")
    }

    private func log(_ line: String) { FileHandle.standardOutput.write(Data((line + "\n").utf8)) }
}
