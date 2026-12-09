import Foundation
import FractoriumCore
import SwiftUI

enum AppSettings {
    static let rendererKey = "preferredRenderer"
    static let previewSizeKey = "previewMaxDimension"
    static let randomWidthKey = "randomFlameWidth"
    static let randomHeightKey = "randomFlameHeight"
    static let previewSizes = [640, 960, 1280, 1920]

    static var preferredRenderer: FlameRenderer.Kind {
        let wantsCPU = UserDefaults.standard.string(forKey: rendererKey) == "cpu"
        return wantsCPU || !FractoriumEngine.gpuAvailable ? .cpu : .gpu
    }

    static var previewMaxDimension: Int {
        let stored = UserDefaults.standard.integer(forKey: previewSizeKey)
        return previewSizes.contains(stored) ? stored : 1280
    }

    static var randomFlameSize: (width: Int, height: Int) {
        let width = UserDefaults.standard.integer(forKey: randomWidthKey)
        let height = UserDefaults.standard.integer(forKey: randomHeightKey)
        return (width > 0 ? width : 1280, height > 0 ? height : 720)
    }

    static func newRandomFlame() -> Flame {
        let size = randomFlameSize
        return FlameTools.random(width: size.width, height: size.height)
    }
}

struct SettingsView: View {
    @AppStorage(AppSettings.rendererKey) private var renderer = "gpu"
    @AppStorage(AppSettings.previewSizeKey) private var previewSize = 1280
    @AppStorage(AppSettings.randomWidthKey) private var randomWidth = 1280
    @AppStorage(AppSettings.randomHeightKey) private var randomHeight = 720
    @AppStorage(LiveBridge.enabledKey) private var liveMode = true

    var body: some View {
        Form {
            Section("Rendering") {
                Picker("Preview renderer", selection: $renderer) {
                    Text("GPU · single precision").tag("gpu").disabled(!FractoriumEngine.gpuAvailable)
                    Text("CPU · double precision").tag("cpu")
                }
                Picker("Preview resolution", selection: $previewSize) {
                    ForEach(AppSettings.previewSizes, id: \.self) { Text("\($0) pixels").tag($0) }
                }
                Text("Applies to windows opened after the change.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Claude") {
                Toggle("Let Claude edit open documents (live mode)", isOn: $liveMode)
                    .onChange(of: liveMode) { LiveBridge.shared.applySetting() }
                Text("When on, fractorium-mcp edits the documents open in this app. Each change appears in the window and can be undone.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("New random flames") {
                TextField("Width", value: $randomWidth, format: .number)
                TextField("Height", value: $randomHeight, format: .number)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .padding()
    }
}
