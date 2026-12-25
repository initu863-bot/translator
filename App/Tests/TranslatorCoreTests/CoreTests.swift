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

    // The layout of the English dictionary and thesaurus, with invented text.
    static let lamp = """
    <?xml version="1.0" encoding="UTF-8"?><!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.1//EN" "http://www.w3.org/TR/xhtml11/DTD/xhtml11.dtd"><html><head/><body><d:entry xmlns:d="http://www.apple.com/DTDs/DictionaryService-1.0.rng" id="m_1" d:title="lamp" class="entry"><span class="hg x_xh0"><span role="text" class="hw">lamp<span class="gp tg_hw ty_hom">1</span></span><span class="prx"> | <span class="ph t_respell">lamp<d:prn/></span> | </span></span><span class="sg"><span class="se1 x_xd0"><span class="x_xdh"><span class="posg"><span d:pos="1" class="pos"><span class="gp tg_pos">noun </span><d:pos/></span><span class="infg"><span class="gp tg_infg">(</span><span class="sy">plural </span><span class="inf">lamps</span><span class="pr"> | <span class="ph t_respell">lamps</span> | </span><span class="gp tg_infg">) </span></span></span><span class="gg"><span class="gp tg_gg">[</span>often as modifier<span class="gp tg_gg">] </span></span></span><span class="se2 x_xd1 hasSn"><span class="gp x_xdh sn ty_label tg_se2">1 </span><span class="msDict x_xd1sub t_first"><span class="df">a thing that gives light<d:def/></span><span class="gp tg_df">: </span><span class="eg"><span class="ex">she lit the lamp</span><span class="gp tg_eg">. </span></span></span><span class="msDict x_xd1sub hasSn t_subsense"><span class="gp sn tg_msDict">• </span><span class="fg"><span class="gp tg_fg">(</span><span class="f">lamps</span><span class="gp tg_fg">) </span></span><span class="lg"><span class="sj">Theater </span></span><span class="df">all the lights of a stage<span class="gp tg_df">. </span></span><span class="xrg">Compare with <span class="xr"><a>footlight</a></span><span class="gp tg_xrg">: </span></span></span></span></span></span><span class="subEntryBlock x_xo0 t_phrases"><span class="gp x_xoLblBlk ty_label tg_subEntryBlock">PHRASES</span><span class="subEntry x_xo1"><span class="x_xoh"><span class="l">by lamp</span></span><span class="msDict x_xo2 t_core"><span class="df">at night</span></span></span></span><span class="etym x_xo0"><span class="gp x_xoLblBlk ty_label tg_etym">ORIGIN</span><span class="x_xo1">from an <span class="la">old</span> word<span class="gp tg_etym">.</span></span></span></d:entry></body></html>
    """
    static let bright = """
    <html><body><d:entry xmlns:d="http://www.apple.com/DTDs/DictionaryService-1.0.rng" id="t_1" d:title="bright" class="entry"><span class="hg x_xh0"><span class="hw">bright</span></span><span class="sg"><span class="se1 x_xd0"><span class="posg x_xdh"><span d:pos="1" class="pos"><span class="gp tg_pos">adjective</span></span></span><span class="msThes x_xd1 t_core"><span class="eg"><span class="ex">a bright room</span><span class="gp tg_eg">. </span></span><span class="synList"><span class="synGroup"><span class="syn t_core">SUNNY<d:def></d:def><span class="gp tg_syn">, </span></span><span class="syn">light</span><span class="gp tg_synGroup">; </span></span><span class="synGroup"><span class="lg"><span class="reg">informal </span></span><span class="syn">blazing</span></span><span class="gp tg_synList">. </span></span><span class="antList"><span class="gp ty_label tg_antList">ANTONYMS </span><span class="antGroup"><span class="ant">dark<span class="gp tg_ant">, </span></span><span class="ant">dim</span></span><span class="gp tg_antList">.</span></span></span></span></span><span class="feature t_rightWord"><span class="feature-title"><span class="gp ty_label tg_feature">CHOOSE THE RIGHT WORD</span></span><span class="feature-body">bright, sunny</span><span class="feature-caption">These notes</span></span></d:entry></body></html>
    """

    func testReadsTheEnglishDictionary() throws {
        let entry = try XCTUnwrap(DictionaryEntry(markup: Self.lamp))
        XCTAssertEqual(entry.sections, [
            .init(headword: "lamp", groups: [.init(partOfSpeech: "noun (plural lamps) [often as modifier]", senses: [
                .init(number: "1", meaning: "a thing that gives light", examples: [.init(text: "she lit the lamp", translation: "")]),
                .init(number: "•", note: "(lamps) Theater", meaning: "all the lights of a stage. Compare with footlight"),
            ])]),
            .init(label: "Phrases", headword: "by lamp", groups: [.init(senses: [.init(meaning: "at night")])]),
            .init(label: "Origin", headword: "", other: ["from an old word."]),
        ])
        XCTAssertEqual(entry.preview()?.isShortened, true)
        XCTAssertEqual(entry.leading(with: "by lamp").sections.first?.headword, "by lamp")
    }

    func testReadsTheThesaurus() throws {
        let entry = try XCTUnwrap(DictionaryEntry(markup: Self.bright))
        XCTAssertEqual(entry.sections, [
            .init(headword: "bright", groups: [.init(partOfSpeech: "adjective", senses: [
                .init(meaning: "SUNNY, light; informal blazing", examples: [.init(text: "a bright room", translation: "")], opposites: "dark, dim"),
            ])]),
            .init(label: "Choose the right word", headword: "", other: ["bright, sunny"]),
        ])
    }

    func testBooks() {
        XCTAssertEqual(Book.books(for: .english).map(\.name), ["English", "Thesaurus", "Indonesian–English", "Arabic–English"])
        XCTAssertEqual(Book.books(for: .indonesian), [.indonesian])
    }

    func testBadMarkupIsRejected() {
        XCTAssertNil(DictionaryEntry(markup: ""))
        XCTAssertNil(DictionaryEntry(markup: "<html><body>"))
        XCTAssertNil(DictionaryEntry(markup: "<html><body>hello</body></html>"))
    }
}
