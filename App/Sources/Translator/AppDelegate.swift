import AppKit
import TranslatorCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var model: AppModel!
    private var controller: PanelController!
    private var hotKey: HotKey!

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let index = CommandLine.arguments.firstIndex(of: "--build-check"), CommandLine.arguments.count > index + 1 {
            let folder = URL(fileURLWithPath: CommandLine.arguments[index + 1])
            Task { await BuildCheck(folder: folder).run() }
            return
        }

        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        model = AppModel(
            translator: AppleTranslator(), dictionary: DictionaryService(), clipboard: Clipboard(),
            history: History(file: support.appendingPathComponent("Translator/history.json")),
            defaults: .standard)

        statusItem = Self.makeStatusItem(target: self, action: #selector(iconPressed))
        controller = PanelController(model: model) { [weak self] in Self.frame(of: self?.statusItem) }

        hotKey = HotKey { [weak self] in self?.controller.toggle() }
        model.registerShortcut = { [weak self] shortcut in
            guard let shortcut else {
                self?.hotKey.unregister()
                return true
            }
            return self?.hotKey.register(shortcut) ?? false
        }
        if !hotKey.register(model.shortcut) { model.shortcutUnavailable() }

        // The right-click command, listed in Info.plist.
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()

        // The first time, show where the app lives.
        if !UserDefaults.standard.bool(forKey: "hasOpened") {
            UserDefaults.standard.set(true, forKey: "hasOpened")
            Task {
                await Self.waitForMenuBar(statusItem)
                controller.open()
            }
        }
    }

    /// Opening the app again from Finder or Spotlight shows its window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        controller?.open()
        return false
    }

    @objc private func iconPressed() { controller.toggle() }

    /// "Translate with Translator" in other apps. The text arrives directly, not through the clipboard.
    @objc func translateSelection(
        _ pasteboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>
    ) {
        guard let text = Self.selection(from: pasteboard) else {
            error.pointee = "There is no text to translate."
            return
        }
        controller?.open(with: text)
    }

    static func selection(from pasteboard: NSPasteboard) -> String? {
        let text = pasteboard.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return text?.isEmpty == false ? text : nil
    }

    static func makeStatusItem(target: AnyObject, action: Selector) -> NSStatusItem {
        // macOS adds new icons on the left, where a notch can hide them. Start on the right instead.
        let position = "NSStatusItem Preferred Position Translator"
        if UserDefaults.standard.object(forKey: position) == nil { UserDefaults.standard.set(1, forKey: position) }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = "Translator"
        item.button?.image = Icon.menuBarImage()
        item.button?.toolTip = "Translator"
        item.button?.target = target
        item.button?.action = action
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        return item
    }

    /// macOS takes a moment to place a new icon. Gives up after three seconds.
    static func waitForMenuBar(_ item: NSStatusItem) async {
        for _ in 0..<30 {
            try? await Task.sleep(for: .seconds(0.1))
            if let icon = frame(of: item), PanelController.menuBarScreen(for: icon) != nil { return }
        }
    }

    static func frame(of item: NSStatusItem?) -> NSRect? {
        guard let button = item?.button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }
}
