import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// A dictionary record, read from the markup DictionaryServices returns.
public struct DictionaryEntry: Equatable, Sendable {
    public struct Example: Equatable, Sendable {
        public var text: String
        public var translation: String

        public init(text: String, translation: String) {
            self.text = text
            self.translation = translation
        }
    }

    public struct Sense: Equatable, Sendable {
        public var number: String?
        /// Labels and usage notes, such as "informal".
        public var note: String?
        public var meaning: String?
        public var examples: [Example]
        /// Antonyms, in the thesaurus.
        public var opposites: String?

        public init(
            number: String? = nil, note: String? = nil, meaning: String? = nil, examples: [Example] = [],
            opposites: String? = nil
        ) {
            self.number = number
            self.note = note
            self.meaning = meaning
            self.examples = examples
            self.opposites = opposites
        }
    }

    public struct Group: Equatable, Sendable {
        public var partOfSpeech: String?
        public var senses: [Sense]

        public init(partOfSpeech: String? = nil, senses: [Sense] = []) {
            self.partOfSpeech = partOfSpeech
            self.senses = senses
        }
    }

    /// The main headword, a derived word or a phrase.
    public struct Section: Equatable, Sendable {
        /// The part of the entry this belongs to, such as "Phrases". Nil for the main part.
        public var label: String?
        /// Empty for running text, such as a word's origin.
        public var headword: String
        public var groups: [Group]
        /// Text in a layout this parser doesn't know. Shown as it is, so nothing gets lost.
        public var other: [String]

        public init(label: String? = nil, headword: String, groups: [Group] = [], other: [String] = []) {
            self.label = label
            self.headword = headword
            self.groups = groups
            self.other = other
        }

        public var senseCount: Int { groups.reduce(0) { $0 + $1.senses.count } }
        public var exampleCount: Int { groups.reduce(0) { $0 + $1.senses.reduce(0) { $0 + $1.examples.count } } }
    }

    /// The language of the headword, when the record's id names it.
    public var source: Language?
    public var sections: [Section]

    public init(source: Language?, sections: [Section]) {
        self.source = source
        self.sections = sections
    }

    /// Puts the section for the word that was looked up first. "sesuatu", for example,
    /// is listed inside "suatu".
    public func leading(with term: String) -> DictionaryEntry {
        func same(_ section: Section) -> Bool {
            section.headword.compare(term, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        guard let index = sections.firstIndex(where: same), index > 0 else { return self }
        var copy = self
        copy.sections.insert(copy.sections.remove(at: index), at: 0)
        return copy
    }

    /// A short version for the main window: the first section, two senses, one example each.
    public func preview() -> (section: Section, isShortened: Bool)? {
        guard var section = sections.first else { return nil }
        var remaining = 2
        section.groups = section.groups.compactMap { group in
            guard remaining > 0 else { return nil }
            var group = group
            group.senses = group.senses.prefix(remaining).map { sense in
                var sense = sense
                sense.examples = Array(sense.examples.prefix(1))
                return sense
            }
            remaining -= group.senses.count
            return group.senses.isEmpty ? nil : group
        }
        if section.senseCount > 0 { section.other = [] }
        return (section, sections.count > 1 || section != sections[0])
    }

    public init?(markup: String) {
        guard let root = Node.parse(markup), let entry = root.first(named: "d:entry") else { return nil }
        if entry.children.contains(where: { $0.kind == "sg" }) {
            source = .english
            sections = Self.englishSections(entry)
            if sections.isEmpty { return nil }
            return
        }
        let id = entry.attributes["id"] ?? ""
        source = id.contains("ind-en") ? .indonesian : id.contains("en-ind") ? .english : nil
        sections = []

        var main = Section(headword: entry.attributes["d:title"] ?? "")
        for child in entry.children {
            switch child.kind {
            case "hwg":
                if let word = child.first(class: "hw")?.text, !word.isEmpty { main.headword = word }
            case "gramb":
                main.groups.append(Self.group(child))
            case "drvb":
                break
            default:
                Self.appendOther(child.text, to: &main)
            }
        }
        if !main.groups.isEmpty || !main.other.isEmpty { sections.append(main) }

        for block in entry.children where block.kind == "drvb" {
            for part in block.all(class: "drvsec") {
                var section = Section(headword: part.first(class: "drv")?.text ?? main.headword)
                for child in part.children {
                    switch child.kind {
                    case "drvg": break
                    case "gramb": section.groups.append(Self.group(child))
                    default: Self.appendOther(child.text, to: &section)
                    }
                }
                sections.append(section)
            }
        }
        if sections.isEmpty { return nil }
    }

    private static func group(_ node: Node) -> Group {
        var group = Group()
        var notes: [String] = []
        for child in node.children {
            switch child.kind {
            case "ps":
                group.partOfSpeech = child.text
            case "semb":
                group.senses += senses(child)
            default:
                // Parts of speech can be lettered "A", "B".
                if child.text.count > 1 { notes.append(child.text) }
            }
        }
        if !notes.isEmpty {
            let note = notes.joined(separator: " ")
            if group.senses.isEmpty {
                group.senses = [Sense(note: note)]
            } else {
                group.senses[0].note = [note, group.senses[0].note].compactMap { $0 }.joined(separator: " ")
            }
        }
        return group
    }

    private static func senses(_ node: Node) -> [Sense] {
        var sense = Sense()
        var nested: [Sense] = []
        var notes: [String] = []
        var meanings: [String] = []
        for child in node.children {
            switch child.kind {
            case "sn":
                sense.number = child.text
            case "trg":
                if !child.text.isEmpty { meanings.append(child.text) }
            case "exg":
                sense.examples += examples(child)
            case "semb":
                nested += senses(child)
            default:
                if !child.text.isEmpty { notes.append(child.text) }
            }
        }
        sense.note = notes.isEmpty ? nil : notes.joined(separator: " ")
        sense.meaning = meanings.isEmpty ? nil : meanings.joined(separator: "; ")
        let isEmpty = sense.meaning == nil && sense.note == nil && sense.examples.isEmpty
        if isEmpty, !nested.isEmpty {
            if nested[0].number == nil { nested[0].number = sense.number }
            return nested
        }
        return isEmpty ? [] : [sense] + nested
    }

    private static func examples(_ node: Node) -> [Example] {
        let texts = node.all(class: "ex")
        guard !texts.isEmpty else {
            let text = node.text.trimmingCharacters(in: CharacterSet(charactersIn: "▸ "))
            return text.isEmpty ? [] : [Example(text: text, translation: "")]
        }
        let translation = node.all(class: "trg").map(\.text).filter { !$0.isEmpty }.joined(separator: "; ")
        return texts.enumerated().map { index, text in
            Example(text: text.text, translation: index == texts.count - 1 ? translation : "")
        }
    }

    private static func appendOther(_ text: String, to section: inout Section) {
        if !text.isEmpty { section.other.append(text) }
    }
}

// MARK: The English dictionary and thesaurus

extension DictionaryEntry {
    private static func englishSections(_ entry: Node) -> [Section] {
        // The speaker button replaces phonetic text.
        let phonetic: Set = ["prx", "pr", "ph", "syl_txt", "ty_hom"]
        entry.remove { !phonetic.isDisjoint(with: $0.classes) }

        var main = Section(headword: entry.first(class: "hw")?.text ?? entry.attributes["d:title"] ?? "")
        var rest: [Section] = []
        for child in entry.children {
            switch child.kind {
            case "hg":
                break
            case "sg":
                let parts = child.all(class: "se1")
                main.groups += (parts.isEmpty ? [child] : parts).map(englishGroup)
            case "subEntryBlock":
                let label = title(child.first(class: "tg_subEntryBlock"))
                rest += child.all(class: "subEntry").map { part in
                    Section(
                        label: label, headword: (part.first(class: "x_xoh") ?? part.first(class: "l"))?.text ?? "",
                        groups: [Group(senses: englishSenses(part))].filter { !$0.senses.isEmpty })
                }
            case "etym", "note", "feature":
                let heading = child.first(where: { $0.classes.contains("ty_label") })
                let label = title(heading)
                child.remove { $0 === heading || $0.classes.contains("feature-caption") }
                if !child.text.isEmpty { rest.append(Section(label: label, headword: "", other: [child.text])) }
            default:
                appendOther(child.text, to: &main)
            }
        }
        main.groups.removeAll { $0.senses.isEmpty }
        return (main.groups.isEmpty && main.other.isEmpty ? [] : [main]) + rest
    }

    private static func title(_ node: Node?) -> String? {
        guard let text = node?.text.lowercased(), let first = text.first else { return nil }
        return first.uppercased() + text.dropFirst()
    }

    private static func englishGroup(_ node: Node) -> Group {
        var parts = [node.first(class: "pos")?.text ?? ""]
        let inflections = node.children.prefix { !["se2", "msDict", "msThes"].contains($0.kind) }
            .flatMap { $0.all(class: "infg") }
            .map { group in ["sy", "inf"].flatMap { group.all(class: $0) }.map(\.text).joined(separator: " ") }
            .filter { !$0.isEmpty }
        if !inflections.isEmpty { parts.append("(" + inflections.joined(separator: ", ") + ")") }
        if let head = node.children.first(where: { $0.classes.contains("x_xdh") }), head.kind != "gp" {
            parts += head.all(class: "gg").map(\.text)
        }
        let partOfSpeech = parts.filter { !$0.isEmpty }.joined(separator: " ")
        return Group(partOfSpeech: partOfSpeech.isEmpty ? nil : partOfSpeech, senses: englishSenses(node))
    }

    private static func englishSenses(_ node: Node) -> [Sense] {
        node.children.flatMap { child -> [Sense] in
            switch child.kind {
            case "se2":
                var senses = englishSenses(child)
                let number = child.children.first { $0.classes.contains("sn") }?.text
                if !senses.isEmpty, senses[0].number == nil { senses[0].number = number }
                let notes = child.children.filter { ["gg", "lg", "fg", "vg"].contains($0.kind) }.map(\.text)
                if !senses.isEmpty, !notes.isEmpty {
                    senses[0].note = (notes + [senses[0].note].compactMap { $0 }).joined(separator: " ")
                }
                return senses
            case "msDict", "msThes":
                return [englishSense(child)]
            default:
                return []
            }
        }
    }

    private static func englishSense(_ node: Node) -> Sense {
        var sense = Sense()
        var notes: [String] = []
        var meanings: [String] = []
        for child in node.children {
            if child.classes.contains("sn") {
                sense.number = child.text
                continue
            }
            switch child.kind {
            case "gp", "#text":
                break
            case "df", "xrg":
                child.remove { $0.classes.contains("tg_df") || $0.classes.contains("tg_xrg") }
                if !child.text.isEmpty { meanings.append(child.text) }
            case "eg":
                child.remove { $0.classes.contains("tg_eg") }
                if !child.text.isEmpty { sense.examples.append(Example(text: child.text, translation: "")) }
            case "synList":
                meanings.append(words(child, "syn"))
            case "antList":
                sense.opposites = words(child, "ant")
            default:
                if !child.text.isEmpty { notes.append(child.text) }
            }
        }
        sense.note = notes.isEmpty ? nil : notes.joined(separator: " ")
        sense.meaning = meanings.isEmpty ? nil : meanings.joined(separator: ". ")
        return sense
    }

    /// Synonyms or antonyms, with labels such as "informal" kept before the words they belong to.
    private static func words(_ list: Node, _ kind: String) -> String {
        list.all(class: kind + "Group").map { group in
            group.remove { $0.classes.contains("tg_" + kind) || $0.classes.contains("tg_\(kind)Group") }
            let label = group.children.filter { $0.kind != kind && $0.kind != "#text" }.map(\.text)
            let words = group.all(class: kind).map(\.text).joined(separator: ", ")
            return (label + [words]).filter { !$0.isEmpty }.joined(separator: " ")
        }
        .joined(separator: "; ")
    }
}

/// A minimal element tree over XMLParser.
private final class Node {
    let name: String
    let attributes: [String: String]
    let classes: [String]
    var children: [Node] = []
    private var characters = ""

    init(name: String, attributes: [String: String]) {
        self.name = name
        self.attributes = attributes
        classes = (attributes["class"] ?? "").split(separator: " ").map(String.init)
    }

    /// The class that says what the element is. The others only style it.
    var kind: String { classes.first ?? (name == "#text" ? "#text" : name) }

    var text: String {
        rawText.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private var rawText: String {
        characters + children.map(\.rawText).joined()
    }

    func first(named name: String) -> Node? {
        if self.name == name { return self }
        for child in children { if let match = child.first(named: name) { return match } }
        return nil
    }

    func first(class name: String) -> Node? {
        for child in children {
            if child.classes.contains(name) { return child }
            if let match = child.first(class: name) { return match }
        }
        return nil
    }

    /// The first descendant that matches.
    func first(where matches: (Node) -> Bool) -> Node? {
        for child in children {
            if matches(child) { return child }
            if let match = child.first(where: matches) { return match }
        }
        return nil
    }

    func remove(where matches: (Node) -> Bool) {
        children.removeAll(where: matches)
        for child in children { child.remove(where: matches) }
    }

    /// The outermost descendants with this class, in order.
    func all(class name: String) -> [Node] {
        children.flatMap { $0.classes.contains(name) ? [$0] : $0.all(class: name) }
    }

    static func parse(_ markup: String) -> Node? {
        let builder = Builder()
        let parser = XMLParser(data: Data(markup.utf8))
        parser.shouldResolveExternalEntities = false
        parser.delegate = builder
        return parser.parse() ? builder.root.children.first : nil
    }

    private final class Builder: NSObject, XMLParserDelegate {
        let root = Node(name: "#root", attributes: [:])
        lazy var stack = [root]

        func parser(
            _ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
            qualifiedName: String?, attributes: [String: String] = [:]
        ) {
            let node = Node(name: name, attributes: attributes)
            stack[stack.count - 1].children.append(node)
            stack.append(node)
        }

        func parser(
            _ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?
        ) {
            stack.removeLast()
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            let last = stack[stack.count - 1]
            if let text = last.children.last, text.name == "#text" {
                text.characters += string
            } else {
                let text = Node(name: "#text", attributes: [:])
                text.characters = string
                last.children.append(text)
            }
        }
    }
}
