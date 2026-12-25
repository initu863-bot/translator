import AppKit
import SwiftUI

/// The window under the menu bar icon. It takes typing without making Translator the active
/// app, so closing it returns to whatever was in use.
final class Panel: NSPanel {
    var onEscape: () -> Void = {}

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.keyCode == 53 {
            let isComposing = (firstResponder as? NSTextView)?.hasMarkedText() ?? false
            if !isComposing { return onEscape() }
        }
        super.sendEvent(event)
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

@MainActor
final class PanelController {
    let panel: Panel
    private let model: AppModel
    private let anchor: () -> NSRect?
    private var top: CGFloat = 0
    private var height: CGFloat = 300
    private var clickMonitor: Any?
    private var appObserver: NSObjectProtocol?

    var isOpen: Bool { panel.isVisible }

    /// `anchor` gives the menu bar icon's frame on screen.
    init(model: AppModel, anchor: @escaping () -> NSRect?) {
        self.model = model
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

        let host = NSHostingView(rootView: RootView(model: model) { [weak self] in self?.resize($0) })
        host.sizingOptions = []
        host.safeAreaRegions = []
        panel.contentView = host
    }

    func toggle() {
        isOpen ? close() : open()
    }

    func open() {
        guard !isOpen else { return panel.makeKeyAndOrderFront(nil) }
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        place()
        model.opened()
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
        let icon = anchor()
        let iconScreen = icon.flatMap(Self.menuBarScreen)
        guard let visible = (iconScreen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        // Without an icon in the menu bar, use the top right corner.
        let middle = iconScreen == nil ? visible.maxX : icon!.midX
        let left = min(max(middle - Theme.width / 2, visible.minX + 8), visible.maxX - Theme.width - 8)
        top = min(iconScreen == nil ? visible.maxY : icon!.minY, visible.maxY) - 6
        panel.setFrame(NSRect(x: left, y: top - height, width: Theme.width, height: height), display: true)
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
        height = newHeight
        var frame = panel.frame
        let edge = isOpen ? top : frame.maxY
        frame.origin.y = edge - newHeight
        frame.size.height = newHeight
        panel.setFrame(frame, display: true)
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
                self.closeUnlessDownloading()
            }
        }
        appObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let isSelf = app?.processIdentifier == ProcessInfo.processInfo.processIdentifier
            MainActor.assumeIsolated { if !isSelf { self?.closeUnlessDownloading() } }
        }
    }

    /// macOS shows its own language download window over this one.
    private func closeUnlessDownloading() {
        if !model.isDownloading { close() }
    }

    private func stopWatching() {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        if let appObserver { NSWorkspace.shared.notificationCenter.removeObserver(appObserver) }
        clickMonitor = nil
        appObserver = nil
    }
}
