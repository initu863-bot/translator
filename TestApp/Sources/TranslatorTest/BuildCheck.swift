import AppKit
import AVFoundation
import Translation

/// Runs only on the build machine: exercises what it can there and saves screenshots.
@MainActor
enum BuildCheck {
    static func run(model: TestModel, folder: URL) async {
        try? await Task.sleep(for: .seconds(2))
        guard let window = NSApp.windows.first(where: { $0.isVisible }), let view = window.contentView else {
            log("FAILED: no window opened")
            exit(1)
        }
        log("window opened: \(Int(view.bounds.width))x\(Int(view.bounds.height))")

        let reader = DictionaryReader()
        log("missing dictionary functions: \(reader.missingFunctions)")
        let books = reader.available()
        log("dictionaries: \(books.map { reader.name(of: $0) })")
        for book in books.prefix(8) {
            let entries = reader.entries(for: "something", in: book)
            guard let entry = entries.first else { continue }
            log("sample read from \(reader.name(of: book)): \(entries.count) entries, headword \(entry.headword), text \(entry.text.count), html \(entry.html.count)")
        }

        for language in ["id-ID", "en-US"] {
            log("voice \(language): \(AVSpeechSynthesisVoice(language: language)?.name ?? "none")")
        }
        let availability = LanguageAvailability()
        let id = Locale.Language(identifier: "id")
        let en = Locale.Language(identifier: "en")
        log("translation id>en: \(await availability.status(from: id, to: en)), en>id: \(await availability.status(from: en, to: id))")

        model.runDictionary()
        try? await Task.sleep(for: .seconds(1))
        for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            try? await Task.sleep(for: .seconds(1))
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
            view.cacheDisplay(in: view.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?
                .write(to: folder.appendingPathComponent("\(name).png"))
        }
        log("report length: \(model.report.count)")
        log("DONE")
        exit(0)
    }

    private static func log(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }
}
