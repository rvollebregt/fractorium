import AppKit
import SwiftUI

final class DoubleClickSlider: NSSlider {
    var onBegan: () -> Void = {}
    var onEnded: () -> Void = {}
    var onDoubleClick: () -> Void = {}

    override func mouseDown(with event: NSEvent) {
        guard event.clickCount < 2 else {
            onDoubleClick()
            return
        }
        onBegan()
        super.mouseDown(with: event)
        onEnded()
    }
}

struct ResettableSlider: NSViewRepresentable {
    let value: Double
    let range: ClosedRange<Double>
    let label: String
    let onChange: (Double) -> Void
    let onEditingChanged: (Bool) -> Void
    let onDoubleClick: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> DoubleClickSlider {
        let slider = DoubleClickSlider(value: value, minValue: range.lowerBound, maxValue: range.upperBound, target: context.coordinator, action: #selector(Coordinator.changed(_:)))
        slider.isContinuous = true
        slider.controlSize = .small
        slider.setAccessibilityLabel(label)
        context.coordinator.attach(to: slider)
        return slider
    }

    func updateNSView(_ slider: DoubleClickSlider, context: Context) {
        context.coordinator.parent = self
        slider.minValue = range.lowerBound
        slider.maxValue = range.upperBound
        if !context.coordinator.isTracking, slider.doubleValue != value {
            slider.doubleValue = value
        }
    }

    @MainActor
    final class Coordinator: NSObject {
        var parent: ResettableSlider
        private(set) var isTracking = false

        init(_ parent: ResettableSlider) {
            self.parent = parent
        }

        func attach(to slider: DoubleClickSlider) {
            slider.onBegan = { [weak self] in self?.began() }
            slider.onEnded = { [weak self] in self?.ended() }
            slider.onDoubleClick = { [weak self] in self?.parent.onDoubleClick() }
        }

        private func began() {
            isTracking = true
            parent.onEditingChanged(true)
        }

        private func ended() {
            isTracking = false
            parent.onEditingChanged(false)
        }

        @objc func changed(_ sender: NSSlider) {
            parent.onChange(sender.doubleValue)
        }
    }
}
