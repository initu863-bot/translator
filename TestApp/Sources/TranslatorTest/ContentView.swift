import SwiftUI
import Translation

struct ContentView: View {
    @ObservedObject var model: TestModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    translation
                    dictionary
                    lookUp
                    voices
                }
                .padding(16)
            }
            Divider()
            HStack {
                Text("When you are done, copy the results and paste them into the chat.")
                    .foregroundStyle(.secondary)
                Spacer()
                Button(model.copied ? "Copied" : "Copy results") { model.copyReport() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(12)
        }
        .frame(minWidth: 620, minHeight: 700)
        .translationTask(model.downloadRequest) { session in
            do {
                try await session.prepareTranslation()
                await model.finishDownload(error: nil)
            } catch {
                await model.finishDownload(error: error)
            }
        }
    }

    private var translation: some View {
        card("1. Translation") {
            HStack {
                Button("Run translation test") { Task { await model.runTranslation() } }
                Label(
                    model.isOnline ? "This Mac is online" : "This Mac is offline",
                    systemImage: model.isOnline ? "wifi" : "wifi.slash"
                )
                .foregroundStyle(.secondary)
            }
            row("Online", model.translationOnline)
            row("Offline", model.translationOffline, hint: "Turn Wi-Fi off, then run the test again.")
        }
    }

    private var dictionary: some View {
        card("2. Indonesian–English dictionary") {
            Button("Read “something” and “sesuatu”") { model.runDictionary() }
            row("Read", model.dictionary)
        }
    }

    private var lookUp: some View {
        card("3. Apple’s Look Up popup") {
            HStack {
                Button("Look up “something”") { model.showLookUp("something") }
                Button("Look up “sesuatu”") { model.showLookUp("sesuatu") }
                LookUpAnchor(view: model.lookUpAnchor).frame(width: 1, height: 1)
            }
            row("Popup", model.lookUp)
            if model.lookUp.status == .waiting { answers(\.lookUp, yes: "Yes, I saw it", no: "No") }
        }
    }

    private var voices: some View {
        card("4. Voices") {
            HStack {
                Button("Play Indonesian") { model.speakIndonesian() }
                Button("Play English") { model.speakEnglish() }
            }
            row("Indonesian", model.voiceIndonesian)
            if model.voiceIndonesian.status == .waiting {
                answers(\.voiceIndonesian, yes: "I heard Indonesian", no: "No, or it was wrong")
            }
            row("English", model.voiceEnglish)
            if model.voiceEnglish.status == .waiting {
                answers(\.voiceEnglish, yes: "I heard English", no: "No, or it was wrong")
            }
        }
    }

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8, content: content)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
        } label: {
            Text(title).font(.headline)
        }
    }

    private func row(_ name: String, _ check: Check, hint: String = "") -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(check.status.rawValue)
                .font(.caption.bold())
                .foregroundStyle(color(check.status))
                .frame(width: 76, alignment: .leading)
            Text(name).frame(width: 74, alignment: .leading)
            Text(check.output.isEmpty ? hint : check.output)
                .foregroundStyle(check.output.isEmpty ? .secondary : .primary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func answers(
        _ slot: ReferenceWritableKeyPath<TestModel, Check>, yes: String, no: String
    ) -> some View {
        HStack {
            Button(yes) { model.answer(slot, yes: true) }
            Button(no) { model.answer(slot, yes: false) }
        }
        .padding(.leading, 84)
    }

    private func color(_ status: CheckStatus) -> Color {
        switch status {
        case .pass: .green
        case .fail: .red
        case .waiting: .orange
        case .notRun, .running: .secondary
        }
    }
}

private struct LookUpAnchor: NSViewRepresentable {
    let view: NSView
    func makeNSView(context: Context) -> NSView { view }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
