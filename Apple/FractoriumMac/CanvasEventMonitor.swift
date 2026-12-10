import AppKit
import SwiftUI

enum SecondaryDragPhase {
    case began
    case changed
    case ended
}

struct CanvasEventMonitor: NSViewRepresentable {
    let onScroll: (_ delta: CGSize, _ precise: Bool) -> Void
    let onSecondaryDrag: (_ phase: SecondaryDragPhase, _ location: CGPoint) -> Void

    func makeNSView(context: Context) -> EventMonitorView {
        let view = EventMonitorView()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: EventMonitorView, context: Context) {
        view.onScroll = onScroll
        view.onSecondaryDrag = onSecondaryDrag
    }
}

final class EventMonitorView: NSView {
    var onScroll: (CGSize, Bool) -> Void = { _, _ in }
    var onSecondaryDrag: (SecondaryDragPhase, CGPoint) -> Void = { _, _ in }

    private var monitor: Any?
    private var isDragging = false

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        removeMonitor()
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .rightMouseDown, .rightMouseDragged, .rightMouseUp]) { [weak self] event in
            nonisolated(unsafe) let unsafeEvent = event
            let consumed = MainActor.assumeIsolated { self?.handle(unsafeEvent) ?? false }
            return consumed ? nil : event
        }
    }

    override func removeFromSuperview() {
        removeMonitor()
        super.removeFromSuperview()
    }

    private func removeMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard event.window === window else { return false }
        let location = convert(event.locationInWindow, from: nil)
        guard isDragging || bounds.contains(location) else { return false }
        switch event.type {
        case .scrollWheel:
            onScroll(CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY), event.hasPreciseScrollingDeltas)
        case .rightMouseDown:
            isDragging = true
            onSecondaryDrag(.began, location)
        case .rightMouseDragged:
            onSecondaryDrag(.changed, location)
        case .rightMouseUp:
            isDragging = false
            onSecondaryDrag(.ended, location)
        default:
            return false
        }
        return true
    }
}
