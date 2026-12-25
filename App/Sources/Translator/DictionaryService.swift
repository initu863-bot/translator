import CoreServices
import Foundation
import TranslatorCore

enum Lookup: Equatable {
    case none
    case entry(DictionaryEntry)
    case notFound(String)
    /// The dictionary isn't downloaded.
    case notInstalled(String)
    /// macOS no longer lets the app read it.
    case unreadable(String)
}

@MainActor
protocol DictionaryLooking {
    func lookUp(_ term: String, source: Language) -> Lookup
}

/// Reads the installed Indonesian–English dictionary, and only that one, through undocumented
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
        let getName: GetString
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
            let getName = load("DCSDictionaryGetName", GetString.self),
            let copyRecords = load("DCSCopyRecordsForSearchString", CopyRecords.self),
            let copyData = load("DCSRecordCopyData", CopyData.self) {
            functions = Functions(
                copyAvailable: copyAvailable, getActive: getActive, getName: getName,
                copyRecords: copyRecords, copyData: copyData)
        } else {
            functions = nil
        }
    }

    func lookUp(_ term: String, source: Language) -> Lookup {
        guard let functions else { return .unreadable(term) }
        let available = Self.items(functions.copyAvailable()?.takeRetainedValue())
        guard !available.isEmpty else { return .unreadable(term) }
        guard let book = available.first(where: isIndonesianEnglish) else { return .notInstalled(term) }

        var markup = records(for: term, in: book, functions)
        if markup.isEmpty, term != term.lowercased() {
            markup = records(for: term.lowercased(), in: book, functions)
        }
        if markup.isEmpty {
            // The list also names dictionaries that aren't downloaded, so check it is switched on.
            let active = Self.items(functions.getActive()?.takeUnretainedValue())
            return active.contains(where: isIndonesianEnglish) ? .notFound(term) : .notInstalled(term)
        }

        let entries = markup.compactMap(DictionaryEntry.init(markup:))
        guard !entries.isEmpty else { return .unreadable(term) }
        // Some words exist in both languages, such as "air". Keep to the chosen direction.
        let matching = entries.filter { $0.source == nil || $0.source == source }
        guard !matching.isEmpty else { return .notFound(term) }
        return .entry(
            DictionaryEntry(source: source, sections: matching.flatMap(\.sections)).leading(with: term))
    }

    private func isIndonesianEnglish(_ dictionary: AnyObject) -> Bool {
        let name = functions?.getName(dictionary)?.takeUnretainedValue() as? String
        return name?.localizedCaseInsensitiveContains("indones") ?? false
    }

    private func records(for term: String, in book: AnyObject, _ functions: Functions) -> [String] {
        Self.items(functions.copyRecords(book, term as CFString, 0, 0)?.takeRetainedValue()).compactMap {
            let data = functions.copyData($0, 0)?.takeRetainedValue()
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
