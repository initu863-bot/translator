import AppKit
import SwiftUI

/// The window under the menu bar icon. It takes typing without making Translator the active
/// app, so closing it returns to whatever was in use.
final class Panel: NSPanel {
    var onEscape: () -> Void = {}
    var onKeyboard: (Bool) -> Void = { _ in }
    /// Dragging this much of the top moves the window, even from a button.
    static let handleHeight: CGFloat = 52

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func becomeKey() {
        super.becomeKey()
        onKeyboard(true)
    }

    override func resignKey() {
        super.resignKey()
        onKeyboard(false)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown, event.locationInWindow.y > frame.height - Self.handleHeight {
            return pressHandle(event)
        }
        if event.type == .keyDown, event.keyCode == 53 {
            let isComposing = (firstResponder as? NSTextView)?.hasMarkedText() ?? false
            if !isComposing { return onEscape() }
        }
        super.sendEvent(event)
    }

    /// Tells a drag from a click: a drag moves the window, a click goes on to the button.
    private func pressHandle(_ press: NSEvent) {
        while let next = nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            if next.type == .leftMouseUp {
                NSApp.postEvent(next, atStart: true)
                return super.sendEvent(press)
            }
            let start = press.locationInWindow
            if hypot(next.locationInWindow.x - start.x, next.locationInWindow.y - start.y) > 3 {
                return performDrag(with: press)
            }
        }
    }

    /// The app has no menu bar menus, so the usual editing keys are handled here.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: event) { return true }
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let key = event.charactersIgnoringModifiers?.lowercased()
        switch (flags, key) {
        case (.command, "x"): return NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: self)
        case (.command, "c"): return NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: self)
        case (.command, "v"): return NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: self)
        case (.command, "a"): return NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: self)
        case (.command, "z"):
            firstResponder?.undoManager?.undo()
            return true
        case ([.command, .shift], "z"):
            firstResponder?.undoManager?.redo()
            return true
        case (.command, "w"):
            onEscape()
            return true
        case (.command, "q"):
            NSApp.terminate(nil)
            return true
        default: return false
        }
    }
}

/// Reacts to the first click, also while another app is in use and the window is pinned.
private final class HostingView: NSHostingView<RootView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class PanelController {
    let panel: Panel
    private let model: AppModel
    private let anchor: () -> NSRect?
    private var top: CGFloat = 0
    private var height: CGFloat = 300
    private var isPlacing = false
    private var moveObserver: NSObjectProtocol?
    private let defaults: UserDefaults
    private var clickMonitor: Any?
    private var appObserver: NSObjectProtocol?

    var isOpen: Bool { panel.isVisible }

    /// `anchor` gives the menu bar icon's frame on screen.
    init(model: AppModel, defaults: UserDefaults = .standard, anchor: @escaping () -> NSRect?) {
        self.model = model
        self.defaults = defaults
        self.anchor = anchor
        panel = Panel(
            contentRect: NSRect(x: 0, y: 0, width: Theme.width, height: 300),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        panel.setAccessibilityLabel("Translator")
        panel.onEscape = { [weak self] in self?.close() }
        panel.onKeyboard = { [weak model] in $0 ? model?.gotKeyboard() : model?.lostKeyboard() }
        model.pinChanged = { [weak self] in self?.pinChanged() }
        moveObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: panel, queue: nil
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.moved() }
        }

        let host = HostingView(rootView: RootView(model: model) { [weak self] in self?.resize($0) })
        host.sizingOptions = []
        host.safeAreaRegions = []
        panel.contentView = host
    }

    func toggle() {
        isOpen ? close() : open()
    }

    /// `selection` is text to translate straight away.
    func open(with selection: String? = nil) {
        if isOpen {
            if selection != nil { model.opened(with: selection) }
            return panel.makeKeyAndOrderFront(nil)
        }
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        place()
        model.opened(with: selection)
        panel.makeKeyAndOrderFront(nil)
        watchForClicksElsewhere()
    }

    func close() {
        guard isOpen else { return }
        stopWatching()
        panel.orderOut(nil)
        model.closed()
        // Only active after a Look Up popup or a language download.
        if NSApp.isActive { NSApp.hide(nil) }
    }

    private func place() {
        panel.level = model.isPinned ? .floating : .statusBar
        if model.isPinned, let corner = savedCorner {
            top = corner.y
            return setFrame(left: corner.x)
        }
        let icon = anchor()
        let iconScreen = icon.flatMap(Self.menuBarScreen)
        guard let visible = (iconScreen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        // Without an icon in the menu bar, use the top right corner.
        let middle = iconScreen == nil ? visible.maxX : icon!.midX
        let left = min(max(middle - Theme.width / 2, visible.minX + 8), visible.maxX - Theme.width - 8)
        top = min(iconScreen == nil ? visible.maxY : icon!.minY, visible.maxY) - 6
        setFrame(left: left)
    }

    /// Hangs the window from its top edge, but lifts it when it would run off the screen.
    private func setFrame(left: CGFloat) {
        var frame = NSRect(x: left, y: top - height, width: Theme.width, height: height)
        let corner = NSPoint(x: frame.midX, y: top - 1)
        if let visible = NSScreen.screens.first(where: { $0.frame.contains(corner) })?.visibleFrame,
            frame.minY < visible.minY {
            frame.origin.y = min(visible.minY, visible.maxY - height)
        }
        isPlacing = true
        panel.setFrame(frame, display: true)
        isPlacing = false
    }

    // MARK: Moving and pinning

    private func moved() {
        guard !isPlacing, isOpen else { return }
        top = panel.frame.maxY
        if model.isPinned { saveCorner() }
    }

    private func pinChanged() {
        guard isOpen else { return }
        panel.level = model.isPinned ? .floating : .statusBar
        if model.isPinned { saveCorner() }
    }

    private func saveCorner() {
        defaults.set([Double(panel.frame.minX), Double(top)], forKey: "pinnedCorner")
    }

    var savedPlace: String { "\(defaults.array(forKey: "pinnedCorner") ?? []) top \(top)" }

    /// Nil when that place is no longer on a screen, such as after unplugging a display.
    private var savedCorner: NSPoint? {
        guard let saved = defaults.array(forKey: "pinnedCorner") as? [Double], saved.count == 2 else { return nil }
        let corner = NSPoint(x: saved[0], y: saved[1])
        let middle = NSPoint(x: corner.x + Theme.width / 2, y: corner.y - 20)
        return NSScreen.screens.contains { $0.frame.contains(middle) } ? corner : nil
    }

    /// The screen whose menu bar holds the icon. A new icon sits in a corner until macOS places it.
    static func menuBarScreen(for icon: NSRect) -> NSScreen? {
        NSScreen.screens.first { screen in
            let point = NSPoint(x: icon.midX, y: icon.midY)
            return icon.width > 0 && screen.frame.contains(point) && point.y > screen.frame.maxY - 60
        }
    }

    /// Follows the content's height, keeping the top edge still.
    private func resize(_ newHeight: CGFloat) {
        let newHeight = ceil(newHeight)
        guard newHeight > 1, newHeight != height || panel.frame.height != newHeight else { return }
        if !isOpen { top = panel.frame.maxY }
        height = newHeight
        setFrame(left: panel.frame.minX)
        panel.invalidateShadow()
    }

    private func watchForClicksElsewhere() {
        stopWatching()
        clickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            let point = NSEvent.mouseLocation
            MainActor.assumeIsolated {
                guard let self else { return }
                // The icon's own click already closes the window. Closing here too would reopen it.
                if let icon = self.anchor(), icon.insetBy(dx: -2, dy: -6).contains(point) { return }
                self.closeForOtherApp()
            }
        }
        appObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let isSelf = app?.processIdentifier == ProcessInfo.processInfo.processIdentifier
            MainActor.assumeIsolated { if !isSelf { self?.closeForOtherApp() } }
        }
    }

    /// Stays when pinned, and while macOS shows its own language download window.
    private func closeForOtherApp() {
        if !model.isPinned, !model.isDownloading { close() }
    }

    private func stopWatching() {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        if let appObserver { NSWorkspace.shared.notificationCenter.removeObserver(appObserver) }
        clickMonitor = nil
        appObserver = nil
    }
}
