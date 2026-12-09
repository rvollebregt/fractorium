import AppKit
import Foundation
import Testing
@testable import Fractorium

@MainActor
struct AppLaunchTests {
    @Test func launchOpensAnUntitledFlameInsteadOfTheOpenPanel() {
        AppDelegate().applicationWillFinishLaunching(Notification(name: NSApplication.willFinishLaunchingNotification))
        #expect(UserDefaults.standard.object(forKey: "NSShowAppCentricOpenPanelInsteadOfUntitledFile") as? Bool == false)
    }

    @Test func untitledDocumentsStartWithAFlame() {
        #expect(FlameDocument().library.items.isEmpty == false)
    }
}
