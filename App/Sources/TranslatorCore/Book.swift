/// The dictionaries Translator reads, in the order it shows them.
public enum Book: String, CaseIterable, Sendable {
    case english, thesaurus, indonesian, arabic

    public var name: String {
        switch self {
        case .english: return "English"
        case .thesaurus: return "Thesaurus"
        case .indonesian: return "Indonesian–English"
        case .arabic: return "Arabic–English"
        }
    }

    /// macOS identifiers, the preferred one first.
    public var identifiers: [String] {
        switch self {
        case .english: return ["com.apple.dictionary.NOAD", "com.apple.dictionary.ODE"]
        case .thesaurus: return ["com.apple.dictionary.OAWT", "com.apple.dictionary.OTE"]
        case .indonesian: return ["com.apple.dictionary.id-en.oup"]
        case .arabic: return ["com.apple.dictionary.ar-en.oup"]
        }
    }

    public static func books(for source: Language) -> [Book] {
        source == .english ? allCases : [.indonesian]
    }
}
