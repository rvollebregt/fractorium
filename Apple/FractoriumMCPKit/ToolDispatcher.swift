import Foundation
import FractoriumCore
import MCP

public actor ToolDispatcher {
    public static let tools: [any FlameTool.Type] = [
        GetStatusTool.self, OpenFileTool.self, NewDocumentTool.self, ListFlamesTool.self, GetFlameTool.self, SaveFileTool.self,
        GetFlameXMLTool.self, SetFlameXMLTool.self, SetFlameParamsTool.self, SetInkTool.self, UpdateXformTool.self, SetAffineTool.self,
        SetVariationTool.self, RemoveVariationTool.self, SetXaosTool.self, EditXformsTool.self, ListVariationsTool.self,
        DescribeVariationTool.self, ListPalettesTool.self, SetPaletteTool.self, AdjustPaletteTool.self, NewRandomFlameTool.self,
        MutateFlameTool.self, CrossFlamesTool.self, AddSymmetryTool.self, RenderPreviewTool.self, RenderContactSheetTool.self,
        RenderFinalTool.self
    ]

    public let session: any FlameStore

    public init(session: any FlameStore) {
        self.session = session
    }

    public nonisolated var definitions: [Tool] {
        Self.tools.map { $0.definition }
    }

    public func call(_ name: String, arguments: [String: Value]?) async -> CallTool.Result {
        guard let tool = Self.tools.first(where: { $0.definition.name == name }) else {
            return CallTool.Result(content: [Output.text("Unknown tool '\(name)'.")], isError: true)
        }
        do {
            await session.willRun(tool: name)
            return try await tool.run(Arguments(arguments), session: session)
        } catch {
            return CallTool.Result(content: [Output.text(String(describing: error))], isError: true)
        }
    }
}

public enum ServerSetup {
    public static let instructions = """
        Fractorium renders and edits fractal flames. Open a .flame file with open_file or start with new_document, \
        then address flames by document id and zero-based flame index. Editing tools return a preview image by default. \
        Use get_flame with detail 'full' to see every transform, affine, variation and xaos weight before editing.
        """

    public static func startEngine(resourceDirectories: [URL]) throws {
        guard let directory = resourceDirectories.first(where: { FileManager.default.fileExists(atPath: $0.appending(path: "flam3-palettes.xml").path) }) else {
            throw FractoriumError.engineStartFailed("flam3-palettes.xml was not found in \(resourceDirectories.map(\.path)).")
        }
        try FractoriumEngine.start(paletteFile: directory.appending(path: "flam3-palettes.xml"))
        let extras = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for url in extras where ["gradient", "ugr"].contains(url.pathExtension) {
            try? PaletteLibrary.load(file: url)
        }
    }

    public static func selectGpuBackend(environment: [String: String] = ProcessInfo.processInfo.environment) {
        FractoriumEngine.gpuBackend = GpuBackendPreference.forServer(environment: environment, appDefaults: UserDefaults(suiteName: GpuBackendPreference.appDefaultsDomain))
    }

    public static func makeServer(dispatcher: ToolDispatcher, liveSocket: String? = nil) async -> Server {
        let server = Server(name: "fractorium", version: "1.0.0", title: "Fractorium", instructions: instructions,
                            capabilities: .init(tools: .init(listChanged: false)))
        await server.withMethodHandler(ListTools.self) { _ in .init(tools: dispatcher.definitions) }
        await server.withMethodHandler(CallTool.self) { params in
            if let live = await LiveClient.call(tool: params.name, arguments: params.arguments, socketPath: liveSocket) {
                return live
            }
            return await dispatcher.call(params.name, arguments: params.arguments)
        }
        return server
    }
}
