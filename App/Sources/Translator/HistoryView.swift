import SwiftUI
import TranslatorCore

struct HistoryView: View {
    @ObservedObject var model: AppModel
    @State private var isConfirming = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewHeader(title: "History", back: { model.screen = .translation }) {
                if isConfirming {
                    textButton("Cancel", Theme.secondary) { isConfirming = false }
                    textButton("Delete all \(model.historyItems.count)", Theme.ink) {
                        model.clearHistory()
                        isConfirming = false
                    }
                } else if !model.historyItems.isEmpty {
                    textButton("Clear all", Theme.secondary) { isConfirming = true }
                }
            }
            if model.historyItems.isEmpty {
                Text("Nothing here yet")
                    .font(Typeface.serif(22))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, Theme.margin)
                    .padding(.top, 20)
            } else {
                CappedScroll(maxHeight: 500) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(days, id: \.title) { day in
                            Text(day.title)
                                .font(Typeface.sansMedium(14))
                                .foregroundStyle(Theme.secondary)
                                .padding(.top, 13)
                                .padding(.bottom, 2)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(day.items) { item in
                                HistoryRow(item: item) { model.reopen(item) } delete: { model.delete(item) }
                            }
                        }
                    }
                    .padding(.horizontal, Theme.margin)
                }
            }
            Text("Keeps your last \(History.limit) translations, only on this Mac.")
                .font(Typeface.sans(14))
                .foregroundStyle(Theme.secondary)
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, 13)
        }
    }

    private func textButton(_ title: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(Typeface.sansMedium(15)).padding(.horizontal, 6).frame(height: 30)
        }
        .buttonStyle(FlatButtonStyle())
        .foregroundStyle(color)
    }

    private struct Day {
        let title: String
        var items: [HistoryItem]
    }

    private var days: [Day] {
        let calendar = Calendar.current
        var days: [Day] = []
        for item in model.historyItems {
            let title: String
            if calendar.isDateInToday(item.date) {
                title = "Today"
            } else if calendar.isDateInYesterday(item.date) {
                title = "Yesterday"
            } else {
                title = item.date.formatted(
                    .dateTime.day().month(.wide).year().locale(Locale(identifier: "en_GB")))
            }
            if days.last?.title == title {
                days[days.count - 1].items.append(item)
            } else {
                days.append(Day(title: title, items: [item]))
            }
        }
        return days
    }
}

private struct HistoryRow: View {
    let item: HistoryItem
    let open: () -> Void
    let delete: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 4) {
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.translation)
                            .font(Typeface.serifMedium(18))
                            .foregroundStyle(Theme.ink)
                            .lineLimit(2)
                        Text(item.text)
                            .font(Typeface.sans(15))
                            .foregroundStyle(Theme.secondary)
                            .lineLimit(2)
                        direction
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                }
                .buttonStyle(FlatButtonStyle())
                .accessibilityLabel("\(item.text), \(item.source.name) to \(item.source.other.name): \(item.translation)")
                .help("Open this translation")
                IconButton(icon: .close, label: "Delete this translation", action: delete)
                    .padding(.top, 4)
            }
            .padding(.leading, -8)
            .padding(.trailing, -8)
            .padding(.vertical, 2)
            Rule()
        }
    }

    private var direction: some View {
        HStack(spacing: 7) {
            Text(Language.indonesian.name).foregroundStyle(Theme.accent(.indonesian))
            Path { path in
                let isRight = item.source == .indonesian
                let tip: CGFloat = isRight ? 18 : 1
                let tail: CGFloat = isRight ? 1 : 18
                let back: CGFloat = isRight ? 14 : 5
                path.move(to: CGPoint(x: tail, y: 6))
                path.addLine(to: CGPoint(x: tip, y: 6))
                path.move(to: CGPoint(x: back, y: 2))
                path.addLine(to: CGPoint(x: tip, y: 6))
                path.addLine(to: CGPoint(x: back, y: 10))
            }
            .stroke(
                Theme.accent(item.source.other),
                style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))
            .frame(width: 19, height: 12)
            Text(Language.english.name).foregroundStyle(Theme.accent(.english))
        }
        .font(Typeface.sansMedium(14))
    }
}
