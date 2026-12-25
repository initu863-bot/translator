import AppKit
import TranslatorCore

@MainActor
final class Clipboard {
    enum PasteResult: Equatable {
        case text(String)
        case empty
        case concealed
        case blocked
    }

    private let pasteboard: NSPasteboard
    private var lastSeen: Int?

    init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    private var contents: ClipboardContents {
        // Types only. The text itself is read after the rules allow it.
        var types = Set((pasteboard.types ?? []).map(\.rawValue))
        for item in pasteboard.pasteboardItems ?? [] { types.formUnion(item.types.map(\.rawValue)) }
        return ClipboardContents(changeCount: pasteboard.changeCount, types: types)
    }

    func autoPasteText() -> String? {
        let contents = contents
        guard ClipboardRules.shouldAutoPaste(contents, lastSeen: lastSeen) else { return nil }
        lastSeen = contents.changeCount
        return readText()
    }

    func paste() -> PasteResult {
        if ClipboardRules.isConcealed(contents) { return .concealed }
        if let text = readText() {
            lastSeen = pasteboard.changeCount
            return .text(text)
        }
        return pasteboard.accessBehavior == .alwaysDeny ? .blocked : .empty
    }

    func copy(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        pasteboard.setData(Data([1]), forType: NSPasteboard.PasteboardType(ClipboardRules.ownType))
        markSeen()
    }

    /// Whatever was copied while the window was open came from the window.
    func markSeen() {
        lastSeen = pasteboard.changeCount
    }

    var changeCount: Int { pasteboard.changeCount }

    private func readText() -> String? {
        guard let text = pasteboard.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
            !text.isEmpty else { return nil }
        return text
    }
}
