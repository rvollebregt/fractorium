import AppKit
import Testing
@testable import Fractorium

struct ColorPanelPlacementTests {
    private let screen = NSRect(x: 0, y: 0, width: 1728, height: 1080)
    private let secondScreen = NSRect(x: 1728, y: 0, width: 2560, height: 1440)
    private let panel = NSSize(width: 240, height: 360)

    @Test func panelOpensLeftOfTheControlOnItsScreen() {
        let anchor = NSRect(x: 1500, y: 600, width: 38, height: 22)
        let origin = ColorPanelPlacement.origin(anchor: anchor, panelSize: panel, visibleFrame: screen)
        #expect(origin.x == 1500 - 240 - ColorPanelPlacement.gap)
        #expect(origin.y == 431, "y was \(origin.y)")
    }

    @Test func panelFlipsRightWhenThereIsNoRoomOnTheLeft() {
        let anchor = NSRect(x: 1800, y: 600, width: 38, height: 22)
        let origin = ColorPanelPlacement.origin(anchor: anchor, panelSize: panel, visibleFrame: secondScreen)
        #expect(origin.x == 1838 + ColorPanelPlacement.gap)
        #expect(secondScreen.contains(NSRect(origin: origin, size: panel)))
    }

    @Test func panelStaysInsideTheVisibleFrameNearEdges() {
        let anchor = NSRect(x: 1500, y: 1060, width: 38, height: 22)
        let origin = ColorPanelPlacement.origin(anchor: anchor, panelSize: panel, visibleFrame: screen)
        #expect(screen.contains(NSRect(origin: origin, size: panel)))
    }
}
