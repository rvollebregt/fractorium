import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    static let openFileKey = "FractoriumOpenFile"
    static let launchDefaults: [String: Bool] = ["NSShowAppCentricOpenPanelInsteadOfUntitledFile": false]

    func applicationWillFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: Self.launchDefaults)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        try? EngineSetup.start()
        MainActor.assumeIsolated { LiveBridge.shared.applySetting() }
        guard let path = UserDefaults.standard.string(forKey: Self.openFileKey) else { return }
        NSDocumentController.shared.openDocument(withContentsOf: URL(fileURLWithPath: path), display: true) { _, _, _ in }
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { LiveBridge.shared.stop() }
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        UserDefaults.standard.string(forKey: Self.openFileKey) == nil
    }
}

@main
struct FractoriumApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        DocumentGroup(newDocument: { FlameDocument() }) { file in
            ContentView(document: file.document, fileName: file.fileURL?.deletingPathExtension().lastPathComponent ?? "Untitled", fileURL: file.fileURL)
                .frame(minWidth: 960, minHeight: 600)
        }
        .defaultSize(width: 1440, height: 900)
        .commands { FractoriumCommands() }
        Settings {
            SettingsView()
        }
    }
}
