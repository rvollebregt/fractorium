# Fractorium for macOS — SwiftUI Implementation Plan

This plan implements the design at https://claude.ai/artifact/8ykobfJBADiWNqHgXKft13 (main window and final render sheet) as a native SwiftUI app for Apple Silicon. The Qt app stays the Windows and Linux front end; both use the same C++ engine.

## Platform and tooling

| Item | Choice |
|---|---|
| Minimum macOS | macOS 26 (Liquid Glass materials, `.inspector`, `NavigationSplitView`) |
| Architecture | arm64 |
| Language | Swift 6 with strict concurrency; C++20 for the engine |
| UI | SwiftUI; AppKit only where SwiftUI has no equivalent (Metal view host) |
| Project | Xcode project generated from `Apple/project.yml` with XcodeGen |
| Tests | Swift Testing for Swift code; existing example flames as fixtures |
| Rendering | Existing OpenCL renderer (GPU, single precision) and CPU renderer (double precision), displayed through Metal |
| Image output | ImageIO for PNG, 16-bit PNG and JPEG; existing OpenEXR writers for EXR |
| Dependencies | libxml2 from the macOS SDK, glm (header-only), OpenEXR + Imath (EXR only) |

## Repository layout

```
Apple/
  project.yml                 XcodeGen project definition
  EmberKit/                   C++ facade over the engine, exposed to Swift
    include/EmberKit.h
    src/*.cpp
  FractoriumCore/             Swift: document model, commands, undo, render controller, catalogs
  FractoriumMac/              Swift: SwiftUI app (scenes, views, components)
  FractoriumMCP/              Swift: fractorium-mcp executable (see MCPServerPlan.md)
  Tests/
    EmberKitTests/
    FractoriumCoreTests/
Source/Ember, Source/EmberCL  Engine sources, compiled into EmberKit unchanged
```

## Architecture

```mermaid
flowchart TB
    subgraph App["FractoriumMac (SwiftUI)"]
        Scenes["DocumentGroup · Settings · Render sheet"]
        Views["Library · Canvas · Inspector"]
    end
    subgraph Core["FractoriumCore (Swift)"]
        Doc["FlameDocument (@Observable)"]
        Cmd["FlameCommand + UndoManager"]
        RC["RenderController (actor)"]
        Cat["VariationCatalog · PaletteCatalog"]
    end
    subgraph Kit["EmberKit (C++)"]
        Facade["EKFlame · EKRenderer · EKSheep · EKCatalog"]
    end
    Engine["Ember + EmberCL"]
    Views --> Doc
    Views --> Cmd
    Cmd --> Doc
    Doc --> RC
    RC --> Facade
    Cat --> Facade
    Facade --> Engine
    MCP["fractorium-mcp"] --> Cmd
```

### EmberKit (C++ facade)

The engine is template-heavy (`Ember<T>`, `Renderer<T, bucketT>`, `RendererCL<T, bucketT>`). EmberKit exposes a small non-template API that Swift's C++ interop imports directly:

| Type | Responsibility |
|---|---|
| `EKFlameFile` | Parse and write flame XML (`XmlToEmber`, `EmberToXml`); list flames |
| `EKFlame` | Value wrapper around `Ember<double>`: get/set flame parameters, xforms, variations, affines, xaos, palette |
| `EKRenderer` | Owns a `RendererCL<float, float>` (GPU) or `Renderer<double, float>` (CPU); `setFlame(flame, action)`, `run()`, `abort()`, progress callback, output as an RGBA float buffer |
| `EKSheep` | `SheepTools`: random, mutate (7 modes), cross (3 modes), symmetry, interpolate |
| `EKCatalog` | Variation list with parameters and defaults; palette files (`flam3-palettes.xml`, `.ugr`, `.gradient`) |
| `EKDevices` | OpenCL devices with name, memory and double-precision support |

Flames are stored in double precision. `EKRenderer` converts to `Ember<float>` for the GPU renderer.

### FractoriumCore (Swift)

| Type | Responsibility |
|---|---|
| `FlameDocument` | `ReferenceFileDocument` for `.flame` files: the list of flames, the selected flame, dirty state |
| `Flame`, `Xform`, `VariationInstance`, `Affine`, `Palette` | `@Observable` Swift models mirroring `EKFlame`, edited by the UI |
| `FlameCommand` | One edit (e.g. `SetParameter`, `AddVariation`, `TransformAffine`). Applies to the model and `EKFlame`, registers its inverse with `UndoManager`, and declares its `RenderImpact` |
| `RenderImpact` | Maps to the engine's `eProcessAction`: `accumOnly` (gamma, brightness, vibrancy, background), `filterAndAccum` (spatial and density filters), `fullRender` (camera, xforms, variations, palette) |
| `RenderController` | Actor per window. Debounces edits (16 ms), aborts and restarts the renderer with the command's `RenderImpact`, publishes progressive frames and progress as an `AsyncStream` |
| `ThumbnailService` | Renders library thumbnails at low quality on a background queue; caches by flame XML hash |
| `VariationCatalog`, `PaletteCatalog` | Searchable catalogs loaded once from `EKCatalog` |

### Preview pipeline

1. `RenderController` runs `EKRenderer` on a background thread in non-shared mode (no OpenGL).
2. Each finished pass delivers an RGBA float buffer. On Apple Silicon this buffer is in unified memory.
3. `PreviewTexture` copies the buffer into an `MTLTexture` (`rgba32Float`).
4. `FlameCanvasView` (`NSViewRepresentable` over `MTKView`) draws the texture with aspect-fit, zoom and pan.
5. SwiftUI overlays draw on top: transform guides, grid, status capsule, zoom capsule.

## Design to SwiftUI mapping

| Design element | SwiftUI implementation |
|---|---|
| Window layout | `NavigationSplitView` (library sidebar) + detail canvas + `.inspector(isPresented:)` |
| Library show/hide | `NavigationSplitView` column visibility; toolbar sidebar toggle and View › Hide Library (⌃⌘S) |
| Inspector show/hide | `.inspector` binding; toolbar toggle and View › Hide Inspector (⌥⌘I) |
| Glass panels and toolbar | System Liquid Glass materials of `NavigationSplitView`, `.inspector` and `.toolbar` |
| Blurred render behind panels | `.backgroundExtensionEffect()` on the canvas |
| Toolbar | `.toolbar` with `ToolbarItemGroup`s: undo/redo, Guides/Grid toggles, Random, Render… (`.borderedProminent`), inspector toggle |
| Window title and subtitle | `.navigationTitle(flame.name)`, `.navigationSubtitle(fileName)`; dirty state from the document |
| Library list | `List(selection:)` with `FlameRow` (thumbnail, name, transform count, "best on CPU (double)" badge); `.searchable` |
| New Flame / Open… | Buttons at the bottom of the sidebar, plus File menu commands |
| Canvas | `FlameCanvasView` (Metal) + `GuidesOverlay` (SwiftUI `Canvas`) + `GridOverlay` |
| Transform guides | `GuidesOverlay` draws all xform triangles (selected solid, others dashed) with O/X/Y handles; `DragGesture` on handles edits the affine via `TransformAffine` commands |
| Canvas gestures | Pinch → zoom, two-finger drag → center, rotate gesture → rotate, double-click → fit |
| Zoom capsule | Glass capsule with −, Fit, + |
| Renderer chip | Glass capsule: device name and precision from `EKDevices` |
| Progress capsule | Pass progress and size/quality from `RenderController`; "Claude connected" when an MCP client is attached |
| Inspector tabs | `Picker(.segmented)` over `InspectorTab` (Flame, Transforms, Palette) |
| Slider rows | `ParameterSlider`: label, `Slider`, editable numeric field with drag-to-scrub, double-click resets to default, arrow keys step |
| Collapsed groups | `DisclosureGroup` (3D camera, Animation); expansion state stored per window |
| Transform chips | `XformChipBar`: colored chips 1…n and Final, + button, context menu (duplicate, add linked, solo, delete) |
| Color index slider | `ParameterSlider` with the palette gradient as track background |
| Affine editor | Pre/Post `Picker(.segmented)`, 3×2 grid of numeric fields, quick-action buttons (rotate, scale, flip, reset), pivot Local/World |
| Variations list | Rows with name, pre/post tag, weight field; `DisclosureGroup` per variation for its parameters; "Add variation…" field opens a searchable popover from `VariationCatalog` |
| Xaos matrix | `Grid` of numeric cells with heat-colored backgrounds; click to edit, scroll to adjust |
| Palette tab | Gradient preview, Edit Gradient… (sheet), Randomize, Adjust sliders, collection `Picker`, `LazyVGrid` of palette swatches |
| Final render | `.sheet` with the design's fields; progress view with three stages; Dock tile progress |

## Feature coverage

All functions of the Qt UI are covered; this table maps each Qt area to its home in the new UI.

| Qt area | SwiftUI home |
|---|---|
| Flame tab (color, geometry, filter, iteration, animation tables) | Inspector › Flame |
| Xforms tab (color, affine, variations, select) | Inspector › Transforms; selection via chips and canvas |
| Xaos dock | Inspector › Transforms › Xaos |
| Palette dock (palettes, adjustments, editor, curves) | Inspector › Palette; Edit Gradient… sheet; Curves in a disclosure group |
| Info dock (summary, bounds, log) | Window › Flame Info panel |
| Library dock (file tree, sequence generation) | Sidebar; Flame › Generate Sequence… sheet |
| Final render dialog | Render sheet |
| Options dialog | Settings scene (Rendering, Interface, Paths) |
| Variations dialog (enable/disable for random) | Settings › Random Flames |
| Menus (File, Edit, View, Tools, Help) | Menu bar commands with standard macOS shortcuts |
| Themes (QSS) | System appearance and Liquid Glass |

## Phases

| Phase | Scope | Effort | Done when |
|---|---|---|---|
| 0. Foundations | `Apple/` layout, XcodeGen project, EmberKit compiling the engine, `EKFlameFile`, `EKFlame`, `EKRenderer` on GPU and CPU | 1–2 weeks | A Swift test opens `Data/examples/b33rheart_examples.flame`, renders flame 4 on the GPU and writes a PNG matching the CLI renderer's size |
| 1. Shell and preview | `DocumentGroup`, `NavigationSplitView` + `.inspector`, toolbar, Metal canvas with progressive rendering, library list with thumbnails, open/save | 2 weeks | Opening an example file shows all flames in the library; selecting one renders it progressively; both panels hide and show |
| 2. Flame inspector | `ParameterSlider`, Flame tab sections, `FlameCommand` + undo, `RenderImpact`, canvas gestures | 1–2 weeks | Dragging gamma updates the preview without restarting iteration; Cmd-Z restores the previous value |
| 3. Transforms | Chip bar, xform settings, affine editor and quick actions, guides overlay with draggable handles, variations list and catalog popover, xaos matrix, final xform | 3 weeks | Every transform field of the Qt UI can be edited; dragging a handle on the canvas updates the affine fields live |
| 4. Palette | Gradient view, adjustments, collections and swatches, Edit Gradient… sheet, curves | 1–2 weeks | Picking a swatch recolors the render; adjustments are undoable |
| 5. Final render | Render sheet, presets, strips for large sizes, PNG/PNG16/JPEG via ImageIO, EXR, batch of all flames, cancel, Dock progress | 1–2 weeks | A 4K render of every example flame completes and opens in Preview |
| 6. Commands and settings | Full menu bar, keyboard shortcuts, copy/paste of flame XML and xforms, symmetry, flatten/unflatten, random flames, sequences, Settings scene, Flame Info panel, drag and drop of `.flame` files | 1–2 weeks | Every Qt menu action has a working equivalent |
| 7. Packaging | App bundle with `fractorium-mcp` and the CLI tools, app icon, ad-hoc signing for local use, Developer ID signing and notarization for distribution, DMG script | 0.5–1 week | A DMG installs an app that launches on a clean Mac |

Total: 11–16 weeks for one developer. Phase 0 is shared with phase 1 of `MCPServerPlan.md`.

## Testing

- **EmberKitTests:** parse and write round-trips of every example flame; parameter get/set; CPU renders with fixed seeds compared against reference images.
- **FractoriumCoreTests:** every `FlameCommand` applied and undone restores the exact flame XML; `RenderImpact` per parameter; catalog search.
- **UI tests:** a smoke test per phase that opens an example file, edits one value per inspector tab and renders.
- **Performance:** preview frame time and edit-to-pixels latency measured on the example flames; thumbnails for a 50-flame file within 5 seconds.

## Risks and mitigations

| Risk | Mitigation |
|---|---|
| Swift C++ interop does not import engine templates | EmberKit exposes only non-template types; templates stay inside `.cpp` files |
| OpenCL is deprecated on macOS | All rendering goes through `EKRenderer`, so a Metal renderer can replace the OpenCL one behind the same interface |
| Apple GPUs have no double precision | Flames are stored in double; GPU preview renders in single precision; Render sheet offers the CPU for double |
| Large final renders exceed GPU memory | Existing strip rendering (`StripsRender`) splits the image by available device memory |
| Long engine calls block the UI | All engine work runs off the main actor; `RenderController` aborts stale renders before starting new ones |
