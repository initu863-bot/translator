import SwiftUI
import TranslatorCore

/// One headword with its meanings and examples.
struct SectionView: View {
    let section: DictionaryEntry.Section
    static let indent: CGFloat = 22

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // With one part of speech, it sits beside the headword.
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Text(section.headword)
                    .font(Typeface.serifBold(25))
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                if section.groups.count == 1, let part = section.groups[0].partOfSpeech {
                    partOfSpeech(part)
                }
            }
            ForEach(Array(section.groups.enumerated()), id: \.offset) { _, group in
                if section.groups.count > 1, let part = group.partOfSpeech { partOfSpeech(part) }
                ForEach(Array(group.senses.enumerated()), id: \.offset) { _, sense in
                    SenseView(sense: sense)
                }
            }
            ForEach(Array(section.other.enumerated()), id: \.offset) { _, text in
                Text(text).font(Typeface.serif(16)).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .textSelection(.enabled)
    }

    private func partOfSpeech(_ text: String) -> some View {
        Text(text).font(Typeface.serifItalic(17)).foregroundStyle(Theme.secondary)
    }
}

private struct SenseView: View {
    let sense: DictionaryEntry.Sense

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(sense.number ?? "")
                .font(Typeface.serif(16))
                .foregroundStyle(Theme.secondary)
                .frame(width: SectionView.indent, alignment: .leading)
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
            ViewHeader(title: "Dictionary", back: { model.screen = .translation }) { EmptyView() }
            if case .entry(let entry) = model.lookup {
                CappedScroll(maxHeight: 540) {
                    VStack(alignment: .leading, spacing: 18) {
                        ForEach(Array(entry.sections.enumerated()), id: \.offset) { index, section in
                            if index > 0 { Rule() }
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
