import AppKit
import FractoriumCore
import SwiftUI

struct FinalRenderSheet: View {
    @State var model: FinalRenderModel
    let onClose: () -> Void

    @State private var namingPreset = false
    @State private var presetName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            switch model.phase {
            case .setup: setupForm
            case .rendering(let progress): RenderProgressView(progress: progress, flameName: model.currentFlameName)
            case .finished(let urls): FinishedView(urls: urls, summary: model.renderSummary)
            case .failed(let message): Text(message).foregroundStyle(.red)
            }
            footer
        }
        .padding(24)
        .frame(width: 600)
        .alert("Save Render Settings", isPresented: $namingPreset) {
            TextField("Name", text: $presetName)
            Button("Save") { model.savePreset(named: presetName) }
                .disabled(presetName.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Saves size, quality, supersample, format, options and renderer under this name.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Render “\(model.selectedFlame.displayName)”").font(.title3.weight(.semibold)).lineLimit(1)
            Text(model.renderAllFlames ? "All \(model.flameCount) flames in this file" : model.selectedFlame.structureSummary)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    private var setupForm: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
            GridRow { label("Size"); sizeControls }
            GridRow { label("Quality"); qualityControls }
            GridRow { label("Format"); formatPicker }
            GridRow(alignment: .top) { label("Options"); optionToggles }
            GridRow(alignment: .top) { label("Renderer"); devicePicker }
            GridRow { label("Settings"); presetMenu }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
    }

    private var sizeControls: some View {
        HStack(spacing: 8) {
            NumberField(label: "Width", value: Double(model.settings.width), fractionDigits: 0, width: 70, commitsWhileTyping: true) { model.setWidth(Int($0)) }
            Text("×")
            NumberField(label: "Height", value: Double(model.settings.height), fractionDigits: 0, width: 70, commitsWhileTyping: true) { model.setHeight(Int($0)) }
            Menu("Presets") {
                Button("Original (\(model.selectedFlame.width) × \(model.selectedFlame.height))") { model.apply(nil) }
                ForEach(SizePreset.all) { preset in
                    Button("\(preset.name) · \(preset.width) × \(preset.height)") { model.apply(preset) }
                }
            }
            .fixedSize()
            Toggle("Keep aspect", isOn: $model.keepAspect)
        }
    }

    private var qualityControls: some View {
        HStack(spacing: 8) {
            NumberField(label: "Quality", value: model.settings.quality, fractionDigits: 0, width: 70, commitsWhileTyping: true) { model.settings.quality = max(1, $0) }
            Text("Supersample").foregroundStyle(.secondary).padding(.leading, 8)
            Picker("Supersample", selection: $model.settings.supersample) {
                ForEach(1...4, id: \.self) { Text("\($0)").tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 140)
        }
    }

    private var formatPicker: some View {
        Picker("Format", selection: $model.settings.format) {
            ForEach(ImageFormat.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
    }

    private var optionToggles: some View {
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
            GridRow {
                Toggle("Transparent background", isOn: $model.settings.transparent).disabled(!model.settings.format.supportsTransparency)
                Toggle("Early clip", isOn: $model.settings.earlyClip)
            }
            GridRow {
                Toggle("Save flame next to image", isOn: $model.settings.saveFlameXML)
                Toggle("All \(model.flameCount) flames in file", isOn: $model.renderAllFlames)
            }
        }
    }

    private var presetMenu: some View {
        Menu("Saved Settings") {
            Button("Save Current Settings…") {
                presetName = ""
                namingPreset = true
            }
            if !model.presets.isEmpty {
                Divider()
                ForEach(model.presets) { preset in
                    Button("\(preset.name) · \(preset.settings.summary)") { model.apply(preset) }
                }
                Divider()
                Menu("Delete") {
                    ForEach(model.presets) { preset in
                        Button(preset.name, role: .destructive) { model.deletePreset(preset) }
                    }
                }
            }
        }
        .fixedSize()
        .accessibilityIdentifier("saved-render-settings")
    }

    private var devicePicker: some View {
        Picker("Renderer", selection: $model.settings.device) {
            if FractoriumEngine.gpuAvailable {
                Text("GPU · \(FractoriumEngine.gpuBackend.displayName) · single precision").tag(FlameRenderer.Kind.gpu)
            }
            Text("CPU · double precision").tag(FlameRenderer.Kind.cpu)
        }
        .pickerStyle(.radioGroup)
        .labelsHidden()
    }

    private var footer: some View {
        HStack {
            if case .setup = model.phase {
                Text(memoryText).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            footerButtons
        }
    }

    @ViewBuilder private var footerButtons: some View {
        switch model.phase {
        case .setup:
            Button("Cancel", role: .cancel, action: onClose).keyboardShortcut(.cancelAction)
            Button("Render…", action: chooseDestinationAndStart).keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
        case .rendering:
            Button("Stop") { model.cancel() }.keyboardShortcut(.cancelAction)
        case .finished, .failed:
            Button("Done", action: onClose).keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
        }
    }

    private var memoryText: String {
        let size = ByteCountFormatter.string(fromByteCount: Int64(model.settings.estimatedMemoryBytes), countStyle: .memory)
        return "≈ \(size) · \(model.settings.width * model.settings.supersample) × \(model.settings.height * model.settings.supersample) internal"
    }

    private func chooseDestinationAndStart() {
        guard let destination = model.renderAllFlames ? chooseFolder() : chooseFile() else { return }
        model.start(destination: destination)
    }

    static let outputOverrideKey = "FractoriumRenderOutput"

    private func chooseFile() -> URL? {
        if let path = UserDefaults.standard.string(forKey: Self.outputOverrideKey) {
            return URL(fileURLWithPath: path)
        }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = FinalRenderSettings.fileName(for: model.selectedFlame, format: model.settings.format)
        panel.allowedContentTypes = [.init(filenameExtension: model.settings.format.fileExtension)].compactMap { $0 }
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func chooseFolder() -> URL? {
        if let path = UserDefaults.standard.string(forKey: Self.outputOverrideKey) {
            return URL(fileURLWithPath: path).deletingLastPathComponent()
        }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Render Here"
        return panel.runModal() == .OK ? panel.url : nil
    }
}

struct RenderProgressView: View {
    let progress: FinalRenderProgress
    let flameName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ProgressView(value: progress.overall) {
                Text(progress.flameCount > 1 ? "Flame \(progress.flameIndex + 1) of \(progress.flameCount) · \(flameName)" : flameName)
            } currentValueLabel: {
                Text("\(Int(progress.overall * 100))%").monospacedDigit()
            }
            if progress.flameCount > 1 {
                ProgressView(value: progress.flameFraction).controlSize(.small)
            }
        }
    }
}

struct FinishedView: View {
    let urls: [URL]
    let summary: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text(urls.count == 1 ? "Saved \(urls[0].lastPathComponent)" : "Saved \(urls.count) images")
                Spacer()
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting(urls) }
            }
            Text(summary)
                .font(.callout)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .accessibilityIdentifier("renderSummary")
        }
    }
}
