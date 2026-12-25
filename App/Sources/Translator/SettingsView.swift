import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewHeader(title: "Settings", back: { model.screen = .translation }) { EmptyView() }
            VStack(alignment: .leading, spacing: 0) {
                row("Shortcut", model.shortcutProblem ?? "Opens and closes Translator from any app.") {
                    HStack(spacing: 6) {
                        if model.shortcut != .standard, !model.isRecordingShortcut {
                            Button { model.setShortcut(.standard) } label: {
                                Text("Reset").font(Typeface.sansMedium(15)).padding(.horizontal, 6).frame(height: 30)
                            }
                            .buttonStyle(FlatButtonStyle())
                            .foregroundStyle(Theme.secondary)
                            .help("Use \(Shortcut.standard.label) again")
                        }
                        ShortcutRecorder(model: model)
                    }
                }
                Rule()
                row("Auto paste", "When Translator opens, it loads your clipboard and translates it. Items marked as private are skipped.") {
                    toggle("Auto paste", $model.autoPaste)
                }
                Rule()
                row("Auto copy", "Copies the translation once you stop typing.") {
                    toggle("Auto copy", $model.autoCopy)
                }
                Rule()
                LinkButton(title: "Quit Translator") { NSApp.terminate(nil) }
                    .padding(.vertical, 12)
            }
            .padding(.horizontal, Theme.margin)
        }
    }

    private func row<Control: View>(
        _ title: String, _ detail: String, @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(Typeface.sansBold(16)).foregroundStyle(Theme.ink)
                Text(detail).font(Typeface.sans(15)).foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            control()
        }
        .padding(.vertical, 14)
    }

    private func toggle(_ label: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(label, isOn: isOn).labelsHidden().toggleStyle(.switch).controlSize(.small).tint(Theme.switchOn)
    }
}

private struct ShortcutRecorder: View {
    @ObservedObject var model: AppModel
    @State private var monitor: Any?

    var body: some View {
        Button { model.isRecordingShortcut.toggle() } label: {
            Text(model.isRecordingShortcut ? "Press keys" : model.shortcut.label)
                .font(model.isRecordingShortcut ? Typeface.sansMedium(15) : .system(size: 14, weight: .medium))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 10)
                .frame(minWidth: 84, minHeight: 28)
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(model.isRecordingShortcut ? Theme.ink : Theme.edge, lineWidth: 1))
        }
        .buttonStyle(FlatButtonStyle())
        .fixedSize()
        .accessibilityLabel(model.isRecordingShortcut ? "Press the new shortcut, or Escape to cancel" : "Change shortcut, now \(model.shortcut.label)")
        .help("Click, then press the new shortcut")
        .onChange(of: model.isRecordingShortcut) { _, isRecording in
            isRecording ? start() : stop()
        }
        .onDisappear { model.isRecordingShortcut = false; stop() }
    }

    private func start() {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated {
                if event.keyCode == 53 {
                    model.isRecordingShortcut = false
                } else if let shortcut = Shortcut(event: event) {
                    model.setShortcut(shortcut)
                }
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
