import Foundation

public enum Language: String, Codable, CaseIterable, Sendable {
    case indonesian = "id"
    case english = "en"

    public var name: String { self == .indonesian ? "Indonesian" : "English" }
    public var other: Language { self == .indonesian ? .english : .indonesian }
}

public enum Query {
    /// The words to look up in the dictionary, or nil when the text reads as a sentence.
    public static func lookupTerm(in text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 60, !trimmed.contains(where: \.isNewline) else { return nil }
        let words = trimmed.split(whereSeparator: \.isWhitespace)
        guard words.count <= 4 else { return nil }
        if words.count > 1, let last = trimmed.last, ".!?…".contains(last) { return nil }
        let term = words.joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?…\"“”‘()[]«»"))
        return term.contains(where: \.isLetter) ? term : nil
    }

    public static func isSingleWord(_ term: String) -> Bool {
        !term.contains(where: \.isWhitespace)
    }
}
