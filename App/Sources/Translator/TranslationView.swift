import SwiftUI
import TranslatorCore

struct TranslationView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DirectionSwitch(source: model.source) { model.switchDirection() }
                .padding(.horizontal, Theme.margin)
                .padding(.top, 12)
            input
            band
            dictionary
            if let notice = model.notice {
                Text(notice)
                    .font(Typeface.sans(14))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Theme.margin)
                    .padding(.vertical, 10)
            }
            footer
        }
    }

    private var input: some View {
        HStack(alignment: .top, spacing: 10) {
            InputView(
                text: model.text, placeholder: "Type or paste \(model.source.name)",
                caret: Theme.accent(model.source), focusRequest: model.focusRequest
            ) { model.edited($0) }
            .padding(.top, 4)
            HStack(spacing: 2) {
                SpeakerButton(model: model, language: model.source).disabled(model.text.isEmpty)
                IconButton(icon: .paste, label: "Paste (⇧⌘V)") { model.paste() }
                    .keyboardShortcut("v", modifiers: [.command, .shift])
            }
        }
        .padding(.leading, Theme.margin)
        .padding(.trailing, 18)
        .padding(.top, 10)
        .padding(.bottom, 14)
    }

    // MARK: Translation

    private var band: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch model.output {
            case .empty,
                .loading where model.translation.isEmpty && !model.isSlow:
                Text("\(model.target.name) translation")
                    .font(Typeface.serif(22))
                    .foregroundStyle(Theme.secondary)
                    .padding(.bottom, 8)
            case .loading where model.translation.isEmpty:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Translating").font(Typeface.sans(16)).foregroundStyle(Theme.secondary)
                }
                .padding(.bottom, 8)
            case .loading, .done:
                CappedScroll(maxHeight: 250) {
                    Text(model.translation)
                        .font(Typeface.serifMedium(size))
                        .foregroundStyle(Theme.ink)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.trailing, 6)
                }
                .opacity(model.isSlow && model.output == .loading ? 0.45 : 1)
                HStack(spacing: 2) {
                    SpeakerButton(model: model, language: model.target)
                    CopyButton(model: model)
                }
                .padding(.leading, -6)
            case .failed(let problem):
                failure(problem)
            }
        }
        .padding(.leading, Theme.margin)
        .padding(.trailing, 18)
        .padding(.top, 18)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.band(model.target))
    }

    /// Short results are large. Long ones step down so they stay readable.
    private var size: CGFloat {
        let count = model.translation.count
        let longestWord = model.translation.split(whereSeparator: \.isWhitespace).map(\.count).max() ?? 0
        switch count {
        case ...28 where longestWord <= 14: return 42
        case ...140 where longestWord <= 22: return 29
        case ...320: return 22
        default: return 18
        }
    }

    @ViewBuilder
    private func failure(_ problem: TranslationProblem) -> some View {
        switch problem {
        case .languagesMissing:
            message("Indonesian and English need to be downloaded once. After that, translation works offline.")
            LinkButton(title: model.isDownloading ? "Waiting for macOS" : "Download languages") {
                model.downloadLanguages()
            }
            .disabled(model.isDownloading)
        case .unsupported:
            message("macOS says it can’t translate between Indonesian and English on this Mac.")
        case .tooLong:
            message("This text is too long. Translator takes up to \(AppModel.characterLimit.formatted()) characters at a time.")
        case .noAnswer:
            message("macOS didn’t answer in time.")
            LinkButton(title: "Try again") { model.retry() }
        case .failed:
            message("The translation didn’t work.")
            LinkButton(title: "Try again") { model.retry() }
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(Typeface.sans(16))
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Dictionary

    @ViewBuilder
    private var dictionary: some View {
        if model.lookups.contains(where: { $0.result != .notFound }) {
            CappedScroll(maxHeight: 400) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(model.lookups) { lookup in
                        if lookup.book != model.lookups.first?.book { Rule() }
                        BookView(
                            model: model, lookup: lookup,
                            holdsLookUp: lookup.book == model.lookups.first { !$0.isRead }?.book)
                    }
                }
            }
        } else if let term = model.lookups.first?.term {
            Text(model.source == .english
                ? "The dictionaries have no entry for “\(term)”."
                : "The dictionary has no Indonesian entry for “\(term)”.")
                .font(Typeface.sans(15))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, 14)
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 0) {
            Rule()
            HStack(spacing: 6) {
                AutoButton(name: "Auto paste", isOn: $model.autoPaste)
                AutoButton(name: "Auto copy", isOn: $model.autoCopy)
                Spacer()
                HStack(spacing: 2) {
                    PinButton(model: model)
                    IconButton(icon: .history, label: "History (⌘Y)") { model.screen = .history }
                        .keyboardShortcut("y", modifiers: .command)
                    IconButton(icon: .settings, label: "Settings (⌘,)") { model.screen = .settings }
                        .keyboardShortcut(",", modifiers: .command)
                }
            }
            .padding(.leading, 18)
            .padding(.trailing, 18)
            .padding(.vertical, 7)
        }
    }
}

private extension Lookup {
    var isRead: Bool { if case .entry = result { true } else { false } }
}

/// One dictionary: its name, which folds it, and a short version of the entry.
private struct BookView: View {
    @ObservedObject var model: AppModel
    let lookup: Lookup
    /// Apple's popup covers every dictionary, so it is offered once.
    let holdsLookUp: Bool

    var body: some View {
        let isFolded = model.foldedBooks.contains(lookup.book)
        VStack(alignment: .leading, spacing: 0) {
            Button { model.toggleFold(lookup.book) } label: {
                HStack(spacing: 8) {
                    IconView(icon: .fold, size: 14)
                        .rotationEffect(.degrees(isFolded ? 0 : 90))
                        .foregroundStyle(Theme.secondary)
                    Text(lookup.book.name).font(Typeface.sansBold(15)).foregroundStyle(Theme.ink)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, Theme.margin)
                .frame(height: 38)
            }
            .buttonStyle(FlatButtonStyle(radius: 0))
            .accessibilityValue(isFolded ? "Closed" : "Open")
            .accessibilityAddTraits(.isHeader)
            .help(isFolded ? "Show \(lookup.book.name)" : "Hide \(lookup.book.name)")

            if !isFolded {
                content
                    .padding(.leading, Theme.margin + 22)
                    .padding(.trailing, Theme.margin)
                    .padding(.bottom, 14)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch lookup.result {
        case .entry(let entry):
            if let preview = entry.preview() {
                VStack(alignment: .leading, spacing: 6) {
                    SectionView(section: preview.section)
                    if preview.isShortened {
                        LinkButton(title: "More") { model.openEntry(lookup.book) }
                            .accessibilityLabel("More from \(lookup.book.name)")
                    }
                }
            }
        case .notInstalled:
            problem("Not downloaded. Tick it in the Dictionary app’s settings.")
        case .unreadable:
            problem("This dictionary can’t be read here.")
        case .notFound:
            EmptyView()
        }
    }

    private func problem(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text)
                .font(Typeface.sans(15))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if holdsLookUp {
                LinkButton(title: "Open Apple’s Look Up") { model.showLookUpPopup(lookup.term) }
                    .background(alignment: .bottomLeading) {
                        AnchorView(view: model.lookUpAnchor).frame(width: 1, height: 1)
                    }
            }
        }
    }
}

private struct AnchorView: NSViewRepresentable {
    let view: NSView
    func makeNSView(context: Context) -> NSView { view }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
