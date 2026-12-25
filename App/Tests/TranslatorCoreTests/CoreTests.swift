import XCTest
@testable import TranslatorCore

final class QueryTests: XCTestCase {
    func testWordsAndShortPhrasesAreLookedUp() {
        XCTAssertEqual(Query.lookupTerm(in: "  something \n"), "something")
        XCTAssertEqual(Query.lookupTerm(in: "rumah?"), "rumah")
        XCTAssertEqual(Query.lookupTerm(in: "on  the other hand"), "on the other hand")
        XCTAssertEqual(Query.lookupTerm(in: "kupu-kupu"), "kupu-kupu")
        XCTAssertEqual(Query.lookupTerm(in: "don't"), "don't")
    }

    func testSentencesAreNot() {
        XCTAssertNil(Query.lookupTerm(in: "Saya ingin membeli rumah baru."))
        XCTAssertNil(Query.lookupTerm(in: "Saya lapar."))
        XCTAssertNil(Query.lookupTerm(in: "one\ntwo"))
        XCTAssertNil(Query.lookupTerm(in: "   "))
        XCTAssertNil(Query.lookupTerm(in: "123"))
        XCTAssertNil(Query.lookupTerm(in: String(repeating: "a", count: 61)))
    }
}

final class ClipboardTests: XCTestCase {
    private func contents(_ count: Int, _ types: String...) -> ClipboardContents {
        ClipboardContents(changeCount: count, types: Set(types))
    }

    func testAutoPaste() {
        let text = "public.utf8-plain-text"
        XCTAssertTrue(ClipboardRules.shouldAutoPaste(contents(5, text), lastSeen: nil))
        XCTAssertTrue(ClipboardRules.shouldAutoPaste(contents(5, text), lastSeen: 4))
        XCTAssertFalse(ClipboardRules.shouldAutoPaste(contents(5, text), lastSeen: 5))
        XCTAssertFalse(ClipboardRules.shouldAutoPaste(contents(5, text, ClipboardRules.ownType), lastSeen: 4))
        XCTAssertFalse(ClipboardRules.shouldAutoPaste(contents(5, text, "org.nspasteboard.ConcealedType"), lastSeen: 4))
    }
}

final class HistoryTests: XCTestCase {
    private var file: URL!

    override func setUp() {
        file = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString).appendingPathComponent("history.json")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }

    private func item(_ text: String, _ source: Language = .english) -> HistoryItem {
        HistoryItem(source: source, text: text, translation: "t:" + text)
    }

    func testKeepsTheLast100NewestFirstAndReloads() {
        let history = History(file: file)
        for number in 1...105 {
            history.add(item("text \(number)."))
            history.endDraft()
        }
        XCTAssertEqual(history.items.count, 100)
        XCTAssertEqual(history.items.first?.text, "text 105.")
        XCTAssertEqual(history.items.last?.text, "text 6.")
        XCTAssertEqual(History(file: file).items, history.items)
    }

    func testTypingOnReplacesTheDraft() {
        let history = History(file: file)
        history.add(item("I would"))
        history.add(item("I would like"))
        XCTAssertEqual(history.items.map(\.text), ["I would like"])
        history.add(item("Other"))
        XCTAssertEqual(history.items.map(\.text), ["Other", "I would like"])
        history.endDraft()
        history.add(item("Other things"))
        XCTAssertEqual(history.items.count, 3)
    }

    func testRepeatsMoveToTheTopPerDirection() {
        let history = History(file: file)
        for (text, source) in [("air", Language.english), ("air", .indonesian), ("house", .english), ("air", .english)] {
            history.add(item(text, source))
            history.endDraft()
        }
        XCTAssertEqual(history.items.map(\.text), ["air", "house", "air"])
        XCTAssertEqual(history.items.map(\.source), [.english, .english, .indonesian])
    }

    func testDeleteAndClear() {
        let history = History(file: file)
        history.add(item("a"))
        history.endDraft()
        history.add(item("b"))
        history.delete(history.items[0].id)
        XCTAssertEqual(History(file: file).items.map(\.text), ["a"])
        history.clear()
        XCTAssertTrue(History(file: file).items.isEmpty)
    }

    func testUnreadableFileIsKeptAside() throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("nonsense".utf8).write(to: file)
        let history = History(file: file)
        XCTAssertTrue(history.items.isEmpty)
        history.add(item("a"))
        XCTAssertEqual(History(file: file).items.count, 1)
        XCTAssertEqual(try Data(contentsOf: file.appendingPathExtension("unreadable")), Data("nonsense".utf8))
    }
}

final class DictionaryEntryTests: XCTestCase {
    // Invented entries in the dictionary's markup.
    static func page(_ id: String, _ title: String, _ body: String) -> String {
        """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Transitional//EN" "http://www.w3.org/TR/xhtml1/DTD/xhtml1-transitional.dtd">
        <html xmlns:d="http://www.apple.com/DTDs/DictionaryService-1.0.rng"><head><meta http-equiv="Content-Type" content="text/html; charset=UTF-8" /></head><body><d:entry id="\(id)" d:title="\(title)" class="entry"><span class="hwg x_xh0"><span d:dhw="1" role="text" class="hw">\(title) </span></span>\(body)</d:entry></body></html>
        """
    }

    static let house = page("e_en-ind-1", "house", """
        <span class="gramb x_xd0"><span d:pos="1" class="ps x_xdh">noun<d:pos></d:pos></span><span ord="1" class="semb x_xd1 hasSn"><span class="sn x_xdh">1 </span><span class="trg x_xd2"><span d:def="1" class="trans">rumah <d:def></d:def></span></span><span class="exg x_xd2 hasSn"><span class="x_xdh"><span class="sn">▸ </span><span class="ex">a small house </span></span><span class="trg x_xd3"><span class="trans">rumah kecil </span></span></span><span class="exg x_xd2 hasSn"><span class="x_xdh"><span class="sn">▸ </span><span class="ex">at my house </span></span><span class="trg x_xd3"><span class="trans">di rumah saya </span></span></span></span><span ord="2" class="semb x_xd1 hasSn"><span class="sn x_xdh">2 </span><span class="lg">informal </span><span class="trg x_xd2"><span class="trans">penonton </span></span></span><span ord="3" class="semb x_xd1 hasSn"><span class="sn x_xdh">3 </span><span class="trg x_xd2"><span class="trans">wangsa </span></span></span></span><span class="unknown">an unknown block </span>
        """)

    static let derived = page("i_ind-en-2", "rumah", """
        <span class="gramb x_xd0"><span class="ps x_xdh">noun</span><span class="semb x_xd1"><span class="trg x_xd2"><span class="trans">house </span></span></span></span><span class="drvb x_xo0"><span class="drvsec x_xo1"><span class="drvg x_xoh"><span class="drv">perumahan</span></span><span class="gramb x_xd0"><span class="ps x_xdh">noun</span><span class="semb x_xd1"><span class="trg x_xd2"><span class="trans">housing </span></span></span></span></span></span>
        """)

    func testReadsSenses() throws {
        let entry = try XCTUnwrap(DictionaryEntry(markup: Self.house))
        XCTAssertEqual(entry.source, .english)
        XCTAssertEqual(entry.sections.count, 1)
        let section = entry.sections[0]
        XCTAssertEqual(section.headword, "house")
        XCTAssertEqual(section.other, ["an unknown block"])
        XCTAssertEqual(section.groups.map(\.partOfSpeech), ["noun"])
        let senses = section.groups[0].senses
        XCTAssertEqual(senses.map(\.number), ["1", "2", "3"])
        XCTAssertEqual(senses.map(\.meaning), ["rumah", "penonton", "wangsa"])
        XCTAssertEqual(senses[0].examples, [
            .init(text: "a small house", translation: "rumah kecil"),
            .init(text: "at my house", translation: "di rumah saya"),
        ])
        XCTAssertEqual(senses[1].note, "informal")
    }

    func testPreviewIsShortened() throws {
        let entry = try XCTUnwrap(DictionaryEntry(markup: Self.house))
        let preview = try XCTUnwrap(entry.preview())
        XCTAssertEqual(preview.section.senseCount, 2)
        XCTAssertEqual(preview.section.exampleCount, 1)
        XCTAssertTrue(preview.isShortened)
    }

    func testDerivedWordLeads() throws {
        let entry = try XCTUnwrap(DictionaryEntry(markup: Self.derived))
        XCTAssertEqual(entry.source, .indonesian)
        XCTAssertEqual(entry.sections.map(\.headword), ["rumah", "perumahan"])
        XCTAssertEqual(entry.leading(with: "Perumahan").sections.map(\.headword), ["perumahan", "rumah"])
        XCTAssertEqual(entry.leading(with: "rumah"), entry)
        XCTAssertEqual(entry.leading(with: "perumahan").preview()?.isShortened, true)
    }

    func testBadMarkupIsRejected() {
        XCTAssertNil(DictionaryEntry(markup: ""))
        XCTAssertNil(DictionaryEntry(markup: "<html><body>"))
        XCTAssertNil(DictionaryEntry(markup: "<html><body>hello</body></html>"))
    }
}
