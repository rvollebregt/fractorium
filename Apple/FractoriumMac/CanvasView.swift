import AppKit
import FractoriumCore
import SwiftUI

struct GuidesState {
    let xforms: [Xform]
    let selected: Int
    let kind: AffineKind
    let editing: TransformEditing?
}

struct CanvasView: View {
    static let coordinateSpace = "canvas"

    let preview: PreviewModel
    let flame: Flame?
    let originalCamera: CameraState?
    let guides: GuidesState?
    let onCameraLive: (CameraState) -> Void
    let onCameraCommit: (_ from: CameraState, _ to: CameraState) -> Void

    @State private var interaction = CameraInteraction()
    @State private var scrollCommit: Task<Void, Never>?

    var body: some View {
        GeometryReader { geometry in
            canvasContent
                .contentShape(Rectangle())
                .gesture(dragGesture(in: geometry.size))
                .simultaneousGesture(zoomGesture)
                .simultaneousGesture(rotateGesture)
                .overlay {
                    CanvasEventMonitor(
                        onScroll: { delta, precise in scrolled(by: delta, precise: precise, in: geometry.size) },
                        onSecondaryDrag: { phase, location in secondaryDrag(phase, at: location, in: geometry.size) }
                    )
                }
                .overlay { guidesOverlay(in: geometry.size) }
                .coordinateSpace(name: Self.coordinateSpace)
        }
        .overlay(alignment: .topLeading) { deviceChip }
        .overlay(alignment: .topTrailing) { zoomControl }
        .overlay(alignment: .bottom) { RenderStatusView(preview: preview, quality: flame?[.quality]) }
        .clipShape(.rect(cornerRadius: DesignStyle.panelRadius))
        .overlay(RoundedRectangle(cornerRadius: DesignStyle.panelRadius).strokeBorder(Color.white.opacity(0.06)))
    }

    private var canvasContent: some View {
        ZStack {
            canvasBackground
            if let image = preview.image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .accessibilityLabel("Flame preview")
            }
        }
    }

    private var canvasBackground: Color {
        guard let ink = flame?.ink, ink.enabled else { return .black }
        return ink.paper.swiftUIColor
    }

    @ViewBuilder private func guidesOverlay(in size: CGSize) -> some View {
        if let guides, flame != nil {
            GuidesOverlay(
                xforms: guides.xforms,
                selected: guides.selected,
                kind: guides.kind,
                mapping: .affineSpace(canvasSize: size),
                editing: guides.editing)
        }
    }

    private var currentCamera: CameraState? {
        flame.map(CameraState.init(flame:))
    }

    private func dragGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { drag in
                guard let camera = currentCamera else { return }
                let mode: CameraInteraction.Mode = NSEvent.modifierFlags.contains(.option) ? .rotateScale : .pan
                let start = interaction.begin(from: camera, mode: mode, anchor: drag.startLocation)
                let updated = interaction.mode == .rotateScale
                    ? CameraGesture.rotatedAndScaled(start, from: drag.startLocation, to: drag.location, around: center(of: size))
                    : CameraGesture.panned(start, byScreenDelta: drag.translation, displayScale: displayScale(in: size))
                apply(updated)
            }
            .onEnded { _ in finish() }
    }

    private var zoomGesture: some Gesture {
        MagnifyGesture()
            .onChanged { pinch in update { CameraGesture.zoomed($0, by: pinch.magnification) } }
            .onEnded { _ in finish() }
    }

    private var rotateGesture: some Gesture {
        RotateGesture()
            .onChanged { turn in update { CameraGesture.rotated($0, byDegrees: turn.rotation.degrees) } }
            .onEnded { _ in finish() }
    }

    private func scrolled(by delta: CGSize, precise: Bool, in size: CGSize) {
        guard let camera = currentCamera else { return }
        let start = interaction.begin(from: camera)
        if precise {
            interaction.scrollTranslation.width += delta.width
            interaction.scrollTranslation.height += delta.height
            apply(CameraGesture.panned(start, byScreenDelta: interaction.scrollTranslation, displayScale: displayScale(in: size)))
        } else {
            interaction.scrollMagnification *= CameraGesture.wheelMagnification(forDelta: Double(delta.height))
            apply(CameraGesture.zoomed(start, by: interaction.scrollMagnification))
        }
        scheduleScrollCommit()
    }

    private func scheduleScrollCommit() {
        scrollCommit?.cancel()
        scrollCommit = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            if !Task.isCancelled { finish() }
        }
    }

    private func secondaryDrag(_ phase: SecondaryDragPhase, at location: CGPoint, in size: CGSize) {
        guard let camera = currentCamera else { return }
        switch phase {
        case .began:
            _ = interaction.begin(from: camera, mode: .rotateScale, anchor: location)
        case .changed:
            guard let start = interaction.start else { return }
            apply(CameraGesture.rotatedAndScaled(start, from: interaction.anchor, to: location, around: center(of: size)))
        case .ended:
            finish()
        }
    }

    private func update(_ transform: (CameraState) -> CameraState) {
        guard let camera = currentCamera else { return }
        apply(transform(interaction.begin(from: camera)))
    }

    private func apply(_ camera: CameraState) {
        interaction.record(camera)
        onCameraLive(camera)
    }

    private func finish() {
        if let change = interaction.finish() {
            onCameraCommit(change.from, change.to)
        }
    }

    private func center(of size: CGSize) -> CGPoint {
        CGPoint(x: size.width / 2, y: size.height / 2)
    }

    private func displayScale(in size: CGSize) -> Double {
        guard let flame else { return 0 }
        let imageSize = CGSize(width: preview.imageSize.width, height: preview.imageSize.height)
        return CameraGesture.displayScale(imageSize: imageSize, flameWidth: flame.width, in: size)
    }

    @ViewBuilder private var zoomControl: some View {
        if let camera = currentCamera, let original = originalCamera {
            ZoomControl(
                percentage: CameraGesture.zoomPercentage(of: camera, relativeTo: original),
                onZoom: { factor in onCameraCommit(camera, CameraGesture.zoomed(camera, by: factor)) },
                onReset: { onCameraCommit(camera, original) }
            )
            .padding(12)
        }
    }

    @ViewBuilder private var deviceChip: some View {
        if !preview.deviceDescription.isEmpty {
            Text(preview.deviceDescription)
                .font(.caption)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .glassEffect(.regular.tint(.black.opacity(0.3)), in: .capsule)
                .padding(12)
        }
    }
}

struct ZoomControl: View {
    let percentage: Int
    let onZoom: (Double) -> Void
    let onReset: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button { onZoom(1 / CameraGesture.buttonZoomFactor) } label: { Image(systemName: "minus").frame(width: 26, height: 22) }
                .accessibilityLabel("Zoom out")
                .help("Zoom out")
            Button(action: onReset) { Text("\(percentage)%").monospacedDigit().frame(minWidth: 44) }
                .help("Reset to the flame's saved view")
            Button { onZoom(CameraGesture.buttonZoomFactor) } label: { Image(systemName: "plus").frame(width: 26, height: 22) }
                .accessibilityLabel("Zoom in")
                .help("Zoom in")
        }
        .buttonStyle(.plain)
        .font(.caption)
        .padding(.horizontal, 4)
        .padding(.vertical, 3)
        .glassEffect(.regular.tint(.black.opacity(0.3)), in: .capsule)
    }
}

struct ClaudeConnectedPill: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { context in
            if LiveActivity.shared.isConnected(at: context.date) {
                HStack(spacing: 5) {
                    Circle().fill(Color.green).frame(width: 7, height: 7)
                    Text("Claude connected")
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.white.opacity(0.08), in: .capsule)
                .accessibilityIdentifier("claudeConnected")
            }
        }
    }
}

struct RenderStatusView: View {
    let preview: PreviewModel
    let quality: Double?

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(stateText)
                Spacer()
                Text(detailText).monospacedDigit()
                ClaudeConnectedPill()
            }
            .font(.caption)
            .foregroundStyle(DesignStyle.secondaryText)
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier("renderStatus")
            .accessibilityValue(stateText)
            progressBar
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .glassEffect(.regular.tint(.black.opacity(0.3)), in: .rect(cornerRadius: 14))
        .padding(.horizontal, 12)
        .padding(.bottom, 14)
        .allowsHitTesting(false)
    }

    private var progressBar: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.14))
                Capsule().fill(Color.accentColor).frame(width: geometry.size.width * preview.progress)
            }
        }
        .frame(height: 4)
        .accessibilityElement()
        .accessibilityLabel("Render progress")
        .accessibilityValue("\(Int(preview.progress * 100)) percent")
    }

    private var stateText: String {
        if let error = preview.errorMessage { return error }
        return preview.finished ? "Done" : "Rendering \(Int(preview.progress * 100))%"
    }

    private var detailText: String {
        let size = "\(preview.imageSize.width) × \(preview.imageSize.height)"
        guard let quality else { return size }
        return "\(size) · Quality \(Int(quality))"
    }
}
