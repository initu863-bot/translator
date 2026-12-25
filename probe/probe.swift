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
setvbuf(stdout, nil, _IONBF, 0)
let start = Date()
func at() -> String { String(format: "[%.1fs]", Date().timeIntervalSince(start)) }
func s(_ g: Get1?, _ d: AnyObject) -> String { (g?(d)?.takeUnretainedValue() as? String) ?? "-" }
print(at(), "short name fn:", short != nil, " identifier fn:", ident != nil)
print(at(), "ACTIVE"); for d in items(active()?.takeUnretainedValue()) { print("  ", s(name, d), "|", s(short, d), "|", s(ident, d)) }
let all = items(avail()?.takeRetainedValue())
print(at(), "AVAILABLE", all.count)
let step = CommandLine.arguments[1]
for d in all { let n = s(name, d); if step == "list" { print("  ", n, "|", s(short, d), "|", s(ident, d)) } }
if step != "list" {
    for d in all where (s(name, d) + "|" + s(ident, d)).lowercased().contains(step) {
        print(at(), "BOOK", s(name, d), "|", s(short, d), "|", s(ident, d))
        for w in ["merit", "house"] {
            print(at(), "looking up", w)
            let found = items(recs(d, w as CFString, 0, 0)?.takeRetainedValue())
            print(at(), "found", found.count)
            for r in found {
                guard let x = data(r, 0)?.takeRetainedValue() as? String else { print("no data"); continue }
                let masked = x.replacingOccurrences(of: ">[^<]+<", with: ">~<", options: .regularExpression)
                    .replacingOccurrences(of: #" (title|d:title|d:def|href|d:pr|d:prn|lexid|xmlns[:a-z]*)="[^"]*""#, with: "", options: .regularExpression)
                    .replacingOccurrences(of: #" id="[^"]*""#, with: " id", options: .regularExpression)
                print(at(), "ENTRY", x.count)
                print(masked.prefix(w == "merit" ? 7000 : 2500))
            }
        }
    }
}
print(at(), "END")
