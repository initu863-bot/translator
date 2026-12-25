// Prints the structure of dictionary entries, never their text.
import Foundation
typealias Copy0 = @convention(c) () -> Unmanaged<CFTypeRef>?
typealias Get1 = @convention(c) (CFTypeRef) -> Unmanaged<CFTypeRef>?
typealias Recs = @convention(c) (CFTypeRef, CFString, Int, Int) -> Unmanaged<CFTypeRef>?
typealias DataF = @convention(c) (CFTypeRef, Int) -> Unmanaged<CFTypeRef>?
let h = dlopen("/System/Library/Frameworks/CoreServices.framework/Frameworks/DictionaryServices.framework/DictionaryServices", RTLD_NOW)
func f<T>(_ n: String, _ t: T.Type) -> T? { dlsym(h, n).map { unsafeBitCast($0, to: t) } }
func items(_ v: CFTypeRef?) -> [AnyObject] {
    if let a = v as? NSArray { return a.map { $0 as AnyObject } }
    if let s = v as? NSSet { return s.allObjects.map { $0 as AnyObject } }
    return []
}
let avail = f("DCSCopyAvailableDictionaries", Copy0.self)!, active = f("DCSGetActiveDictionaries", Copy0.self)!
let name = f("DCSDictionaryGetName", Get1.self)!, recs = f("DCSCopyRecordsForSearchString", Recs.self)!, data = f("DCSRecordCopyData", DataF.self)!
let short = f("DCSDictionaryGetShortName", Get1.self), ident = f("DCSDictionaryGetIdentifier", Get1.self)
print("short name fn:", short != nil, " identifier fn:", ident != nil)
func s(_ g: Get1?, _ d: AnyObject) -> String { (g?(d)?.takeUnretainedValue() as? String) ?? "-" }
print("ACTIVE"); for d in items(active()?.takeUnretainedValue()) { print("  ", s(name, d), "|", s(short, d), "|", s(ident, d)) }
let wanted = ["english", "thesaurus", "indones", "arab", "oxford american"]
for d in items(avail()?.takeRetainedValue()) {
    let n = s(name, d), i = s(ident, d)
    guard wanted.contains(where: { (n + s(short, d)).lowercased().contains($0) }) else { continue }
    print("BOOK", n, "|", s(short, d), "|", i)
    for w in ["merit", "house"] {
        for r in items(recs(d, w as CFString, 0, 0)?.takeRetainedValue()) {
            guard let x = data(r, 0)?.takeRetainedValue() as? String else { continue }
            let masked = x.replacingOccurrences(of: ">[^<]+<", with: ">~<", options: .regularExpression)
                .replacingOccurrences(of: #"(title|d:title|d:def|id|href|d:pr|d:prn|lexid)="[^"]*""#, with: "", options: .regularExpression)
            print("ENTRY", w, x.count); if w == "merit" { print(masked.prefix(6000)) }
        }
    }
}
