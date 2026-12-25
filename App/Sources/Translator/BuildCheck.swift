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
        var forced: Lookup.Result?

        func lookUp(_ term: String, in book: Book, source: Language) -> Lookup.Result {
            if let forced, book == .indonesian || book == .arabic { return forced }
            typealias Entry = DictionaryEntry
            func sense(_ number: String, _ meaning: String?, _ examples: [(String, String)], note: String? = nil) -> Entry.Sense {
                Entry.Sense(
                    number: number, note: note, meaning: meaning,
                    examples: examples.map { Entry.Example(text: $0.0, translation: $0.1) })
            }
            guard term == "house" else { return .notFound }
            func only(_ part: String, _ senses: [Entry.Sense]) -> Lookup.Result {
                .entry(Entry(source: .english, sections: [
                    Entry.Section(headword: "house", groups: [Entry.Group(partOfSpeech: part, senses: senses)]),
                ]))
            }
            switch book {
            case .english:
                return .entry(Entry(source: .english, sections: [
                    Entry.Section(headword: "house", groups: [Entry.Group(partOfSpeech: "noun (plural houses)", senses: [
                        sense("1", "a building where a family or a small group of people live", [("a quiet house near the park", "")]),
                        sense("•", "the people who live in such a building", [], note: "(the house)"),
                        sense("2", "a company, especially one that makes books or clothes", [("a small publishing house", "")]),
                    ])]),
                    Entry.Section(label: "Phrases", headword: "keep house (also run a house)", groups: [
                        Entry.Group(senses: [Entry.Sense(meaning: "do the daily work of a home")]),
                    ]),
                    Entry.Section(label: "Phrases", headword: "on the house", groups: [
                        Entry.Group(senses: [Entry.Sense(meaning: "free, paid for by the owner")]),
                    ]),
                    Entry.Section(label: "Origin", headword: "", other: ["An old word, with relatives in several northern languages."]),
                ]))
            case .thesaurus:
                return only("noun", [Entry.Sense(
                    number: "1", meaning: "HOME, dwelling, residence, place; informal pad, digs",
                    examples: [.init(text: "a quiet house near the park", translation: "")], opposites: "workplace")])
            case .arabic:
                return only("noun", [Entry.Sense(
                    meaning: "بَيْت، مَنْزِل", examples: [.init(text: "a big house", translation: "بَيْتٌ كَبيرٌ")])])
            case .indonesian:
                break
            }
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
        controller = PanelController(model: model, defaults: defaults) { [weak self] in AppDelegate.frame(of: self?.item) }

        await AppDelegate.waitForMenuBar(item)
        pasteboard.clearContents()
        checkParts()
        await checkWindow()
        await checkTyping()
        await checkClipboard()
        await checkShortcut()
        await checkMovingAndPinning()
        await checkSelection()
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
        checkRealDictionaries()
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
        let pinChanged = model.pinChanged
        let lost = PanelController(model: model, defaults: UserDefaults(suiteName: "local.translator.lost")!) { NSRect(x: 0, y: -11, width: 22, height: 22) }
        lost.open()
        check("window is on screen before the icon is placed", screen.contains(lost.panel.frame))
        lost.close()
        model.pinChanged = pinChanged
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
        check("four dictionaries show, in order", model.lookups.map(\.book) == Book.allCases)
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

    /// This machine has the English dictionary and thesaurus. Only counts are logged, never their text.
    private func checkRealDictionaries() {
        let service = DictionaryService()
        for (book, senses) in [(Book.english, [5, 1]), (.thesaurus, [2, 1])] {
            guard case .entry(let entry) = service.lookUp("merit", in: book, source: .english) else {
                check("\(book.name) is read", false)
                continue
            }
            let main = entry.sections[0]
            let all = main.groups.flatMap(\.senses)
            check("\(book.name) is read", main.headword == "merit" && main.groups.map(\.senses.count) == senses
                && main.groups.map { $0.partOfSpeech?.prefix(4) } == ["noun", "verb"])
            check("\(book.name) has every meaning", all.allSatisfy { ($0.meaning?.count ?? 0) > 10 })
            check("\(book.name) has no phonetics", !"\(entry)".contains("ə") && !"\(entry)".contains("|"))
            log("\(book.name): sections \(entry.sections.map { "\($0.label ?? "main") \($0.groups.count) \($0.other.map(\.count))" }), examples \(main.exampleCount), leftover \(main.other.count)")
            if case .entry(let house) = service.lookUp("House", in: book, source: .english) {
                log("\(book.name), house: \(house.sections.count) sections, \(house.sections[0].senseCount) senses, leftover \(house.sections[0].other.count)")
            } else {
                check("\(book.name) finds capitalized words", false)
            }
        }
        for book in [Book.indonesian, .arabic] {
            log("\(book.name) on this machine: \(service.lookUp("house", in: book, source: .english))")
        }
    }

    // MARK: Moving, pinning and the right-click command

    private func checkMovingAndPinning() async {
        controller.open()
        await wait(0.4)
        let panel = controller.panel
        let home = panel.frame

        // A click on the direction switch still switches, though the same place drags the window.
        let before = model.source
        let place = NSPoint(x: panel.frame.width / 2, y: panel.frame.height - 32)
        NSApp.postEvent(mouse(.leftMouseUp, place), atStart: false)
        panel.sendEvent(mouse(.leftMouseDown, place))
        await wait(0.3)
        check("clicking the switch still works", model.source != before)
        model.switchDirection()

        log("may move the mouse: \(CGPreflightPostEventAccess())")
        var expected = home.origin
        var steps: [Bool] = []
        for (byTop, distance) in [
            (true, NSPoint(x: -300, y: -200)), (false, NSPoint(x: -100, y: 0)), (true, NSPoint(x: 150, y: 60)),
            (false, NSPoint(x: 0, y: -90)), (true, NSPoint(x: -200, y: 40)),
        ] {
            let frame = panel.frame
            // By the direction switch, or by the empty space in the footer.
            await drag(from: byTop ? NSPoint(x: frame.midX, y: frame.maxY - 32) : NSPoint(x: frame.midX + 60, y: frame.minY + 22), by: distance)
            expected.x += distance.x
            expected.y += distance.y
            let isClose = hypot(panel.frame.minX - expected.x, panel.frame.minY - expected.y) < 30
            steps.append(isClose && controller.isOpen)
            log("dragged by \(byTop ? "top" : "empty space"): \(panel.frame.origin), expected \(expected), open \(controller.isOpen)")
        }
        check("dragging moves the window and keeps it open, five times", steps == Array(repeating: true, count: 5))

        controller.close()
        controller.open()
        check("unpinned, it opens under the icon", panel.frame.maxY == home.maxY && panel.frame.minX == home.minX)

        model.isPinned = true
        // High enough that a full entry fits above the Dock.
        panel.setFrameOrigin(NSPoint(x: 300, y: 780))
        let top = panel.frame.maxY
        NSWorkspace.shared.notificationCenter.post(
            name: NSWorkspace.didActivateApplicationNotification, object: nil,
            userInfo: [NSWorkspace.applicationUserInfoKey: NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first as Any])
        await wait(0.2)
        check("pinned, it stays when another app is used", controller.isOpen && panel.level == .floating)
        await set("house", .english, settle: 1.5)
        check("pinned, its top edge stays put", panel.frame.maxY == top && panel.frame.height > 600)
        await picture("18-pinned")
        press(53, "\u{1b}")
        check("pinned, Esc closes", !controller.isOpen)
        controller.open()
        await wait(0.5)
        check("pinned, it reopens where it was", panel.frame.minX == 300 && panel.frame.maxY == top)
        // Too low for a full entry: it lifts, and goes back down once there's room.
        await set("", .english)
        let floor = NSScreen.screens[0].visibleFrame.minY
        panel.setFrameOrigin(NSPoint(x: 300, y: floor + 50))
        let low = panel.frame.maxY
        await set("house", .english, settle: 1.5)
        check("a low window lifts to fit", panel.frame.minY == floor && panel.frame.height > 600)
        await set("", .english, settle: 1)
        check("a lifted window goes back down", panel.frame.maxY == low)

        // Copied elsewhere while pinned, so not the app's own copy.
        model.autoPaste = true
        panel.resignKey()
        pasteboard.clearContents()
        pasteboard.setString("rumah", forType: .string)
        await reopen()
        check("text copied elsewhere while pinned is auto pasted", model.text == "rumah")
        model.autoPaste = false
        model.isPinned = false
        NSWorkspace.shared.notificationCenter.post(
            name: NSWorkspace.didActivateApplicationNotification, object: nil,
            userInfo: [NSWorkspace.applicationUserInfoKey: NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first as Any])
        await wait(0.2)
        check("unpinned, it closes when another app is used", !controller.isOpen)
    }

    private func checkSelection() async {
        let count = pasteboard.changeCount
        let sent = NSPasteboard(name: NSPasteboard.Name("local.translator.sent"))
        sent.clearContents()
        sent.setString(" on the other hand\n", forType: .string)
        model.autoPaste = true
        model.autoCopy = true
        controller.open(with: AppDelegate.selection(from: sent))
        await wait(1.6)
        check("selected text is translated", model.text == "on the other hand" && model.output == .done)
        check("selected text leaves the clipboard alone", pasteboard.changeCount == count)
        model.autoPaste = false
        model.autoCopy = false
        check("right-click command has a receiver",
              AppDelegate.instancesRespond(to: NSSelectorFromString("translateSelection:userData:error:")))
        controller.close()
    }

    private func mouse(_ type: NSEvent.EventType, _ point: NSPoint) -> NSEvent {
        NSEvent.mouseEvent(
            with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: controller.panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    /// Real mouse events, sent from another thread as a person's would be.
    private func drag(from start: NSPoint, by distance: NSPoint) async {
        let flip = NSScreen.screens[0].frame.height
        let from = CGPoint(x: start.x, y: flip - start.y)
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
          DispatchQueue.global().async {
            func post(_ type: CGEventType, _ part: CGFloat) {
                let point = CGPoint(x: from.x + distance.x * part, y: from.y - distance.y * part)
                CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?
                    .post(tap: .cghidEventTap)
                usleep(30_000)
            }
            post(.mouseMoved, 0)
            post(.leftMouseDown, 0)
            for step in 1...10 { post(.leftMouseDragged, CGFloat(step) / 10) }
            post(.leftMouseUp, 1)
            done.resume()
          }
        }
        // Wait until the window has stopped.
        var last = NSRect.zero
        repeat {
            last = controller.panel.frame
            await wait(0.6)
        } while controller.panel.frame != last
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
        model.openEntry(.english)
        await picture("03-full-entry")
        model.screen = .translation

        await set("Saya ingin membeli sesuatu untuk ibu saya.", .indonesian)
        model.autoPaste = true
        await picture("04-sentence")
        model.autoPaste = false

        await set("zzyzx", .english)
        await picture("05-no-entry")
        dictionary.forced = .unreadable
        await set("house", .english)
        await picture("06-dictionary-unreadable")
        model.toggleFold(.english)
        model.toggleFold(.thesaurus)
        dictionary.forced = .notInstalled
        await set("house", .english, again: true)
        await picture("07-dictionary-missing")
        dictionary.forced = nil
        await set("house", .english, again: true)
        await picture("07-indonesian")
        model.toggleFold(.indonesian)
        await picture("07-arabic")
        model.toggleFold(.indonesian)
        model.toggleFold(.english)
        model.toggleFold(.thesaurus)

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
