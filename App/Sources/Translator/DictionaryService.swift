import CoreServices
import Foundation
import TranslatorCore

/// What one dictionary has for the looked-up words.
struct Lookup: Equatable, Identifiable {
    enum Result: Equatable {
        case entry(DictionaryEntry)
        case notFound
        /// The dictionary isn't downloaded.
        case notInstalled
        /// macOS no longer lets the app read it.
        case unreadable
    }

    let book: Book
    let term: String
    let result: Result
    var id: Book { book }
}

@MainActor
protocol DictionaryLooking {
    func lookUp(_ term: String, in book: Book, source: Language) -> Lookup.Result
}

/// Reads the four installed dictionaries, and only those, through undocumented
/// DictionaryServices calls. Each is found at run time, so a macOS update that removes one
/// leads to the Look Up popup instead of a crash.
@MainActor
final class DictionaryService: DictionaryLooking {
    private typealias CopyAll = @convention(c) () -> Unmanaged<CFTypeRef>?
    private typealias GetString = @convention(c) (CFTypeRef) -> Unmanaged<CFTypeRef>?
    private typealias CopyRecords = @convention(c) (CFTypeRef, CFString, Int, Int) -> Unmanaged<CFTypeRef>?
    private typealias CopyData = @convention(c) (CFTypeRef, Int) -> Unmanaged<CFTypeRef>?

    private struct Functions {
        let copyAvailable: CopyAll
        let getActive: CopyAll
        let getIdentifier: GetString
        let copyRecords: CopyRecords
        let copyData: CopyData
    }

    private let functions: Functions?

    init() {
        let handle = dlopen(
            "/System/Library/Frameworks/CoreServices.framework/Frameworks/DictionaryServices.framework/DictionaryServices",
            RTLD_NOW)
        func load<T>(_ name: String, _ type: T.Type) -> T? {
            guard let handle, let symbol = dlsym(handle, name) else { return nil }
            return unsafeBitCast(symbol, to: type)
        }
        if let copyAvailable = load("DCSCopyAvailableDictionaries", CopyAll.self),
            let getActive = load("DCSGetActiveDictionaries", CopyAll.self),
            let getIdentifier = load("DCSDictionaryGetIdentifier", GetString.self),
            let copyRecords = load("DCSCopyRecordsForSearchString", CopyRecords.self),
            let copyData = load("DCSRecordCopyData", CopyData.self) {
            functions = Functions(
                copyAvailable: copyAvailable, getActive: getActive, getIdentifier: getIdentifier,
                copyRecords: copyRecords, copyData: copyData)
        } else {
            functions = nil
        }
    }

    func lookUp(_ term: String, in book: Book, source: Language) -> Lookup.Result {
        guard let functions else { return .unreadable }
        // The first list also names dictionaries that aren't downloaded, so prefer active ones.
        let available = Self.items(functions.copyAvailable()?.takeRetainedValue())
        let active = Self.items(functions.getActive()?.takeUnretainedValue())
        guard !available.isEmpty else { return .unreadable }
        let activeMatch = find(book, in: active)
        guard let dictionary = activeMatch ?? find(book, in: available) else { return .notInstalled }

        var markup = records(for: term, in: dictionary, functions)
        if markup.isEmpty, term != term.lowercased() {
            markup = records(for: term.lowercased(), in: dictionary, functions)
        }
        if markup.isEmpty { return activeMatch == nil ? .notInstalled : .notFound }

        var entries = markup.compactMap(DictionaryEntry.init(markup:))
        if entries.isEmpty {
            // A layout the app doesn't know. The plain text is still worth showing.
            let text = records(for: term, in: dictionary, functions, asText: true)
            guard !text.isEmpty else { return .unreadable }
            entries = [DictionaryEntry(source: nil, sections: [.init(headword: "", other: text)])]
        }
        if book == .indonesian {
            // Some words exist in both languages, such as "air". Keep to the chosen direction.
            entries.removeAll { $0.source != nil && $0.source != source }
        }
        guard !entries.isEmpty else { return .notFound }
        return .entry(DictionaryEntry(source: source, sections: entries.flatMap(\.sections)).leading(with: term))
    }

    private func find(_ book: Book, in dictionaries: [AnyObject]) -> AnyObject? {
        let identifiers = dictionaries.map { functions?.getIdentifier($0)?.takeUnretainedValue() as? String }
        for wanted in book.identifiers {
            if let index = identifiers.firstIndex(of: wanted) { return dictionaries[index] }
        }
        return nil
    }

    private func records(
        for term: String, in book: AnyObject, _ functions: Functions, asText: Bool = false
    ) -> [String] {
        Self.items(functions.copyRecords(book, term as CFString, 0, 0)?.takeRetainedValue()).compactMap {
            let data = functions.copyData($0, asText ? 3 : 0)?.takeRetainedValue()
            guard let text = data as? String, !text.isEmpty else { return nil }
            return text
        }
    }

    private static func items(_ value: CFTypeRef?) -> [AnyObject] {
        if let array = value as? NSArray { return array.map { $0 as AnyObject } }
        if let set = value as? NSSet { return set.allObjects.map { $0 as AnyObject } }
        return []
    }
}
