import SwiftUI
import Translation

struct RootView: View {
    @ObservedObject var model: AppModel
    let onHeight: (CGFloat) -> Void

    var body: some View {
        content
            .frame(width: Theme.width)
            .fixedSize(horizontal: false, vertical: true)
            .background(Theme.window)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.edge, lineWidth: 1))
            // Empty space moves the window.
            .gesture(WindowDragGesture())
            .allowsWindowActivationEvents(true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeight($0) }
            .frame(maxHeight: .infinity, alignment: .top)
            .translationTask(model.downloadRequest) { session in
                do {
                    try await session.prepareTranslation()
                    model.downloadEnded(nil)
                } catch {
                    model.downloadEnded(error)
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch model.screen {
        case .translation: TranslationView(model: model)
        case .entry: EntryView(model: model)
        case .history: HistoryView(model: model)
        case .settings: SettingsView(model: model)
        }
    }
}
