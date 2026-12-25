import CoreServices
import Foundation

/// Reads one installed dictionary through undocumented DictionaryServices calls.
/// Every symbol is looked up at run time, so a missing one is reported instead of crashing.
struct DictionaryReader {
    struct Entry {
        let headword: String
        let text: String
        let html: String
    }

    private typealias CopyAll = @convention(c) () -> Unmanaged<CFTypeRef>?
    private typealias GetString = @convention(c) (CFTypeRef) -> Unmanaged<CFTypeRef>?
    private typealias CopyRecords = @convention(c) (CFTypeRef, CFString, Int, Int) -> Unmanaged<CFTypeRef>?
    private typealias CopyData = @convention(c) (CFTypeRef, Int) -> Unmanaged<CFTypeRef>?

    private let copyAvailable: CopyAll?
    private let getActive: CopyAll?
    private let getName: GetString?
    private let getHeadword: GetString?
    private let copyRecords: CopyRecords?
    private let copyData: CopyData?
    let missingFunctions: [String]

    init() {
        let handle = dlopen(
            "/System/Library/Frameworks/CoreServices.framework/Frameworks/DictionaryServices.framework/DictionaryServices",
            RTLD_NOW)
        var missing: [String] = []
        func load<T>(_ name: String, as type: T.Type) -> T? {
            guard let handle, let symbol = dlsym(handle, name) else {
                missing.append(name)
                return nil
            }
            return unsafeBitCast(symbol, to: type)
        }
        copyAvailable = load("DCSCopyAvailableDictionaries", as: CopyAll.self)
        getActive = load("DCSGetActiveDictionaries", as: CopyAll.self)
        getName = load("DCSDictionaryGetName", as: GetString.self)
        getHeadword = load("DCSRecordGetHeadword", as: GetString.self)
        copyRecords = load("DCSCopyRecordsForSearchString", as: CopyRecords.self)
        copyData = load("DCSRecordCopyData", as: CopyData.self)
        missingFunctions = missing
    }

    func available() -> [AnyObject] {
        Self.items(copyAvailable?()?.takeRetainedValue())
    }

    func active() -> [AnyObject] {
        Self.items(getActive?()?.takeUnretainedValue())
    }

    func name(of dictionary: AnyObject) -> String {
        getName?(dictionary)?.takeUnretainedValue() as? String ?? "(no name)"
    }

    func entries(for word: String, in dictionary: AnyObject) -> [Entry] {
        guard let copyRecords, let copyData else { return [] }
        let records = Self.items(copyRecords(dictionary, word as CFString, 0, 0)?.takeRetainedValue())
        return records.map { record in
            Entry(
                headword: getHeadword?(record)?.takeUnretainedValue() as? String ?? "",
                text: Self.string(copyData(record, 3)?.takeRetainedValue()),
                html: Self.string(copyData(record, 0)?.takeRetainedValue()))
        }
    }

    /// Apple's documented call. It searches every active dictionary and returns plain text.
    static func publicDefinition(of word: String) -> String? {
        let range = CFRange(location: 0, length: (word as NSString).length)
        return DCSCopyTextDefinition(nil, word as CFString, range)?.takeRetainedValue() as String?
    }

    /// These lists have been returned as both arrays and sets.
    private static func items(_ value: CFTypeRef?) -> [AnyObject] {
        if let array = value as? NSArray { return array.map { $0 as AnyObject } }
        if let set = value as? NSSet { return set.allObjects.map { $0 as AnyObject } }
        return []
    }

    private static func string(_ value: CFTypeRef?) -> String {
        if let string = value as? String { return string }
        if let data = value as? Data { return String(decoding: data, as: UTF8.self) }
        return ""
    }
}
