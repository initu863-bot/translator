import SwiftUI

@main
struct TranslatorTestApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("Translator Test", id: "main") {
            ContentView(model: delegate.model)
        }
        .defaultSize(width: 700, height: 780)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = TestModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let index = CommandLine.arguments.firstIndex(of: "--build-check"),
            CommandLine.arguments.count > index + 1 {
            let folder = URL(fileURLWithPath: CommandLine.arguments[index + 1])
            Task { await BuildCheck.run(model: model, folder: folder) }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
