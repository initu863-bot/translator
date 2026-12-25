import Foundation

public struct HistoryItem: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let source: Language
    public let text: String
    public let translation: String
    public let date: Date

    public init(id: UUID = UUID(), source: Language, text: String, translation: String, date: Date = Date()) {
        self.id = id
        self.source = source
        self.text = text
        self.translation = translation
        self.date = date
    }
}

/// The last 100 translations, newest first, in one file on this Mac.
public final class History {
    public static let limit = 100
    public private(set) var items: [HistoryItem] = []
    private let file: URL
    /// The item still being typed. Its longer or shorter versions replace it.
    private var draft: UUID?

    public init(file: URL) {
        self.file = file
        guard let data = try? Data(contentsOf: file) else { return }
        if let saved = try? JSONDecoder().decode([HistoryItem].self, from: data) {
            items = Array(saved.prefix(Self.limit))
        } else {
            // Unreadable. Keep it aside instead of overwriting it.
            let backup = file.appendingPathExtension("unreadable")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.moveItem(at: file, to: backup)
        }
    }

    public func add(_ item: HistoryItem) {
        if let draft, let index = items.firstIndex(where: { $0.id == draft }) {
            let old = items[index]
            if old.source == item.source, old.text.hasPrefix(item.text) || item.text.hasPrefix(old.text) {
                items.remove(at: index)
            }
        }
        items.removeAll { $0.source == item.source && $0.text == item.text }
        items.insert(item, at: 0)
        items = Array(items.prefix(Self.limit))
        draft = item.id
        save()
    }

    /// Later text is a new entry, even if it starts the same way.
    public func endDraft() { draft = nil }

    public func delete(_ id: UUID) {
        items.removeAll { $0.id == id }
        save()
    }

    public func clear() {
        items = []
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(items).write(to: file, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        } catch {
            NSLog("Translator could not save its history: \(error.localizedDescription)")
        }
    }
}
