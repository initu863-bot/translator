import SwiftUI
import TranslatorCore

/// One headword with its meanings and examples.
struct SectionView: View {
    let section: DictionaryEntry.Section

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !section.headword.isEmpty { heading }
            ForEach(Array(section.groups.enumerated()), id: \.offset) { _, group in
                if section.groups.count > 1, let part = group.partOfSpeech { partOfSpeech(part) }
                ForEach(Array(group.senses.enumerated()), id: \.offset) { _, sense in
                    SenseView(sense: sense, isNumbered: isNumbered)
                }
            }
            ForEach(Array(section.other.enumerated()), id: \.offset) { _, text in
                Text(text).font(Typeface.serif(17)).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .textSelection(.enabled)
    }

    private var isNumbered: Bool {
        section.groups.contains { $0.senses.contains { $0.number != nil } }
    }

    private var heading: some View {
        // With one part of speech, it sits beside the headword when there's room.
        let single = section.groups.count == 1 ? section.groups[0].partOfSpeech : nil
        let word = Text(section.headword)
            .font(Typeface.serifBold(section.label == nil ? 24 : 19))
            .foregroundStyle(Theme.ink)
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                word
                if let single { partOfSpeech(single) }
            }
            VStack(alignment: .leading, spacing: 2) {
                word.fixedSize(horizontal: false, vertical: true)
                if let single { partOfSpeech(single).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .accessibilityAddTraits(.isHeader)
    }

    private func partOfSpeech(_ text: String) -> some View {
        Text(text).font(Typeface.serifItalic(17)).foregroundStyle(Theme.secondary)
    }
}

private struct SenseView: View {
    let sense: DictionaryEntry.Sense
    let isNumbered: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if isNumbered {
                Text(sense.number ?? "")
                    .font(Typeface.serif(16))
                    .foregroundStyle(Theme.secondary)
                    .frame(width: 20, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 5) {
                if let note = sense.note {
                    Text(note).font(Typeface.serifItalic(16)).foregroundStyle(Theme.secondary)
                }
                if let meaning = sense.meaning {
                    Text(meaning).font(Typeface.serifMedium(19)).foregroundStyle(Theme.ink)
                }
                ForEach(Array(sense.examples.enumerated()), id: \.offset) { _, example in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(example.text).font(Typeface.serifItalic(16)).foregroundStyle(Theme.ink)
                        if !example.translation.isEmpty {
                            Text(example.translation).font(Typeface.serif(16)).foregroundStyle(Theme.secondary)
                        }
                    }
                }
                if let opposites = sense.opposites {
                    Text("Opposite: \(opposites)").font(Typeface.sans(15)).foregroundStyle(Theme.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The whole entry, behind "More".
struct EntryView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewHeader(title: model.openBook.name, back: { model.screen = .translation }) { EmptyView() }
            if case .entry(let entry)? = model.lookups.first(where: { $0.book == model.openBook })?.result {
                CappedScroll(maxHeight: 540) {
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(Array(entry.sections.enumerated()), id: \.offset) { index, section in
                            if index > 0 { Rule() }
                            if let label = section.label, index == 0 || entry.sections[index - 1].label != label {
                                Text(label)
                                    .font(Typeface.sansBold(15))
                                    .foregroundStyle(Theme.secondary)
                                    .accessibilityAddTraits(.isHeader)
                            }
                            SectionView(section: section)
                        }
                    }
                    .padding(.horizontal, Theme.margin)
                    .padding(.vertical, 18)
                }
            }
        }
    }
}
