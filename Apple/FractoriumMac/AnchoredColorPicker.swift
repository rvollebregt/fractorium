import AppKit
import SwiftUI

enum ColorPanelPlacement {
    static let gap: CGFloat = 12

    static func origin(anchor: NSRect, panelSize: NSSize, visibleFrame: NSRect) -> NSPoint {
        var origin = NSPoint(x: anchor.minX - panelSize.width - gap, y: anchor.midY - panelSize.height / 2)
        if origin.x < visibleFrame.minX {
            origin.x = anchor.maxX + gap
        }
        origin.x = min(max(origin.x, visibleFrame.minX), visibleFrame.maxX - panelSize.width)
        origin.y = min(max(origin.y, visibleFrame.minY), visibleFrame.maxY - panelSize.height)
        return origin
    }
}

final class AnchoredColorWell: NSColorWell {
    override func activate(_ exclusive: Bool) {
        super.activate(exclusive)
        placeColorPanel()
    }

    private func placeColorPanel() {
        guard let window, let screen = window.screen ?? NSScreen.main else { return }
        let panel = NSColorPanel.shared
        let anchor = window.convertToScreen(convert(bounds, to: nil))
        panel.setFrameOrigin(ColorPanelPlacement.origin(anchor: anchor, panelSize: panel.frame.size, visibleFrame: screen.visibleFrame))
        panel.showsAlpha = false
        panel.makeKeyAndOrderFront(nil)
    }
}

struct AnchoredColorPicker: NSViewRepresentable {
    let label: String
    @Binding var color: Color

    func makeCoordinator() -> Coordinator {
        Coordinator(color: $color)
    }

    func makeNSView(context: Context) -> AnchoredColorWell {
        let well = AnchoredColorWell(frame: NSRect(x: 0, y: 0, width: 38, height: 22))
        well.colorWellStyle = .default
        well.target = context.coordinator
        well.action = #selector(Coordinator.colorChanged(_:))
        well.setAccessibilityLabel(label)
        well.toolTip = label
        return well
    }

    func updateNSView(_ well: AnchoredColorWell, context: Context) {
        context.coordinator.color = $color
        let target = NSColor(color).usingColorSpace(.sRGB) ?? .black
        if well.color.usingColorSpace(.sRGB) != target {
            well.color = target
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: AnchoredColorWell, context: Context) -> CGSize? {
        CGSize(width: 38, height: 22)
    }

    @MainActor
    final class Coordinator: NSObject {
        var color: Binding<Color>

        init(color: Binding<Color>) {
            self.color = color
        }

        @objc func colorChanged(_ sender: NSColorWell) {
            color.wrappedValue = Color(nsColor: sender.color)
        }
    }
}
