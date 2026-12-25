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

        // The first time, show where the app lives.
        if !UserDefaults.standard.bool(forKey: "hasOpened") {
            UserDefaults.standard.set(true, forKey: "hasOpened")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.controller.open() }
        }
    }

    /// Opening the app again from Finder or Spotlight shows its window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        controller?.open()
        return false
    }

    @objc private func iconPressed() { controller.toggle() }

    static func makeStatusItem(target: AnyObject, action: Selector) -> NSStatusItem {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = Icon.menuBarImage()
        item.button?.toolTip = "Translator"
        item.button?.target = target
        item.button?.action = action
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        return item
    }

    static func frame(of item: NSStatusItem?) -> NSRect? {
        guard let button = item?.button, let window = button.window else { return nil }
        return window.convertToScreen(button.convert(button.bounds, to: nil))
    }
}
