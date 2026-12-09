# Fractorium MCP Server — Implementation Plan

## Goal

Claude can open, inspect, edit, explore and render fractal flames through the Model Context Protocol (MCP):

- **Headless mode:** works from Claude Code or Claude Desktop without the app running.
- **Live mode:** edits the flame that is open in the Fractorium macOS app, with every change visible on the canvas and undoable.

Every edit can return a small preview render as an image, so Claude sees the result of each change.

## Architecture

```mermaid
flowchart LR
    Claude["Claude Code / Claude Desktop"] -- "stdio (MCP)" --> CLI["fractorium-mcp"]
    CLI -- "app running: local socket" --> App["Fractorium.app (SwiftUI)"]
    CLI -- "app not running" --> Core
    App --> Core["FractoriumCore (Swift)"]
    Core --> Kit["EmberKit (C++ facade)"]
    Kit --> Ember["Ember + EmberCL (existing engine)"]
```

| Component | Language | Responsibility |
|---|---|---|
| `EmberKit` | C++ | Thin facade over Ember/EmberCL with Swift-friendly types: parse and write flame XML, read and write parameters, variation catalog, palette catalog, `SheepTools` (random, mutate, cross, symmetry, interpolate), preview and final rendering into a pixel buffer. |
| `FractoriumCore` | Swift | Document model (`FlameDocument`, `Flame`, `Xform`, `Variation`, `Palette`), a command layer where every edit is a `FlameCommand` with undo, render scheduling, and the MCP tool handlers. Shared by the app and the CLI. |
| `fractorium-mcp` | Swift | Executable inside the app bundle (`Fractorium.app/Contents/MacOS/fractorium-mcp`). Speaks MCP over stdio using the official Swift MCP SDK. Forwards to the running app (live mode) or runs `FractoriumCore` in-process (headless mode). |
| In-app bridge | Swift | `Fractorium.app` listens on the Unix domain socket `~/Library/Application Support/Fractorium/live.sock`. It runs tool calls on the open documents through the same document and undo layer as the UI. |

`EmberKit` and `FractoriumCore` are the same layers the SwiftUI app uses, so the MCP server and the UI never diverge.

## Connection and modes

- `fractorium-mcp` checks for the app's socket at startup and on every call.
  - **Socket present:** live mode. Tools act on the app's documents. The toolbar shows "Claude connected".
  - **Socket absent:** headless mode. Tools act on documents held by the CLI process.
- `get_status` reports the mode, the renderer (GPU name or CPU), the precision and the open documents.
- The socket file has permissions 0600, so only processes of the same user can connect.
- Settings › Claude › "Let Claude edit open documents (live mode)" turns the bridge off; `FRACTORIUM_LIVE=0` makes `fractorium-mcp` ignore it.

## Data model exposed to Claude

Flames are exchanged as JSON, with names matching the flame XML attributes. Example (abridged):

```json
{
  "id": "6F1C…",
  "name": "Ethereal passage",
  "size": { "width": 1280, "height": 720 },
  "camera": { "center": [0.0422, 0.4924], "scale": 1578.63, "zoom": 0, "rotate": -2.37 },
  "color": { "brightness": 9.6, "gamma": 1.85, "gammaThreshold": 0, "vibrancy": 1.08, "highlightPower": -0.9, "background": "#000000" },
  "quality": { "quality": 1000, "supersample": 2, "filterWidth": 1.1, "filterShape": "gaussian" },
  "palette": { "name": "embedded", "mode": "step", "colors": 256 },
  "xforms": [
    {
      "index": 0, "weight": 0.25, "colorIndex": 0.337, "colorSpeed": -0.1, "opacity": 1,
      "affine": { "pre": [-2.69086, -0.576013, 0.576013, -2.69086, 0.362436, -0.304763], "post": null },
      "variations": [ { "name": "bcircle", "kind": "pre", "weight": 0.75, "params": { "scale": 1, "borderwidth": 0 } } ],
      "xaos": [0, 1, 2.14114]
    }
  ],
  "finalXform": { "variations": [ { "name": "juliascope", "kind": "normal", "weight": 1.05, "params": { "power": 2, "dist": 1.1 } } ] }
}
```

- `get_flame` returns `summary` (name, transform count, variation names, palette) or `full` (everything above).
- Edits are partial: only the fields sent change.
- Out-of-range values are rejected with an error naming the field, its allowed range and the value sent.

## Tools

Each tool declares MCP annotations: `readOnlyHint` for queries, `destructiveHint` for deletes and overwrites. Every editing tool accepts `preview` (default `true`): the result then includes a JPEG preview of up to 768 px on the long edge.

### Documents

| Tool | Inputs | Result |
|---|---|---|
| `get_status` | — | Mode, renderer, precision, open documents |
| `list_flames` | `document?` | Flames with id, name, transform count, thumbnail on request |
| `open_file` | `path` | Document id and its flames |
| `save_file` | `document`, `path?` | Saved path (`destructiveHint` when overwriting) |
| `new_flame` | `document`, `template` (`random` \| `empty`), `seed?` | New flame summary |
| `duplicate_flame` | `flame` | New flame summary |
| `delete_flame` | `flame` | — (`destructiveHint`) |
| `get_flame` | `flame`, `detail` (`summary` \| `full`) | Flame JSON |
| `get_flame_xml` / `set_flame_xml` | `flame`, `xml` | Flame XML / updated summary |

### Flame parameters

| Tool | Inputs | Result |
|---|---|---|
| `set_flame_params` | `flame`, partial `camera`, `color`, `quality`, `size` | Updated summary + preview |
| `set_background` | `flame`, `color` | Updated summary + preview |

### Transforms

| Tool | Inputs | Result |
|---|---|---|
| `add_xform` | `flame`, `weight?`, `variations?`, `affine?`, `linked?` | New xform + preview |
| `update_xform` | `flame`, `xform`, partial `weight`, `colorIndex`, `colorSpeed`, `opacity`, `directColor` | Updated xform + preview |
| `delete_xform` | `flame`, `xform` | Preview (`destructiveHint`) |
| `set_final_xform` | `flame`, `variations`, `affine?` \| `null` | Updated summary + preview |
| `set_affine` | `flame`, `xform`, `which` (`pre` \| `post`), `coefs` or `ops` (`rotate` degrees, `scale`, `translate`, `flipH`, `flipV`, `reset`), `pivot` (`local` \| `world`) | Updated affine + preview |
| `set_xaos` | `flame`, `from`, `to`, `value` or `matrix` | Updated matrix + preview |

### Variations

| Tool | Inputs | Result |
|---|---|---|
| `list_variations` | `search?`, `kind?` | Names with parameter count |
| `describe_variation` | `name` | Parameters with defaults and ranges |
| `set_variation` | `flame`, `xform`, `name`, `kind` (`pre` \| `normal` \| `post`), `weight`, `params?` | Updated xform + preview |
| `remove_variation` | `flame`, `xform`, `name`, `kind` | Updated xform + preview |

### Palettes

| Tool | Inputs | Result |
|---|---|---|
| `list_palettes` | `collection?`, `search?` | Palettes with a gradient preview |
| `set_palette` | `flame`, `palette` id, `colors[]` or `stops[]` | Preview |
| `adjust_palette` | `flame`, `hue`, `saturation`, `brightness`, `contrast`, `blur`, `frequency` | Preview |

### Exploration

These tools wrap the existing `SheepTools` functions.

| Tool | Inputs | Result |
|---|---|---|
| `random_flame` | `seed?`, `variations?`, `xforms?`, `symmetry?` | New flame + preview |
| `mutate_flame` | `flame`, `mode` (`all_variations` \| `one_xform_coefs` \| `add_symmetry` \| `post_xforms` \| `color_palette` \| `delete_xform` \| `all_coefs`), `amount?`, `seed?`, `count` (1–9) | Candidate flames + a contact-sheet image |
| `cross_flames` | `a`, `b`, `mode` (`union` \| `interpolate` \| `alternate`), `seed?` | New flame + preview |
| `add_symmetry` | `flame`, `type` (`rotational` \| `reflective` \| `both`), `order?` | Preview |
| `interpolate_flames` | `a`, `b`, `t` | New flame + preview |

### Rendering

| Tool | Inputs | Result |
|---|---|---|
| `render_preview` | `flame`, `maxSize` (≤ 1024, default 768), `quality?` | JPEG image + render time |
| `render_contact_sheet` | `flames[]`, `cellSize` (default 256) | One labelled grid image |
| `render_final` | `flame`, `width`, `height`, `quality`, `supersample`, `format` (`png` \| `png16` \| `jpg` \| `exr`), `path`, `device` (`gpu` \| `cpu`) | Output path, size, render time, 512 px thumbnail |
| `cancel_render` | `renderId` | — |

`render_final` sends MCP progress notifications per stage (iterating, density filtering, final accumulation) and supports MCP cancellation. `device: cpu` renders in double precision; `gpu` renders in single precision on Apple GPUs.

### History (live mode)

| Tool | Inputs | Result |
|---|---|---|
| `undo` / `redo` | `document` | Preview |
| `get_history` | `document` | Command names, newest first |

Each tool call is one undo step, labelled "Claude: <tool name>".

## Resources

| URI | Content |
|---|---|
| `flame://{document}/{flame}` | Flame XML |
| `catalog://variations` | All variations with parameters and defaults |
| `catalog://palettes` | Palette collections and names |

## Prompts

| Prompt | Arguments | Behavior |
|---|---|---|
| `explore` | `flame`, `direction` | Mutates the flame in several modes, shows a contact sheet, continues from the chosen candidate |
| `match_mood` | `description` | Builds a flame toward a described look: palette, variations, symmetry |
| `prepare_final` | `flame`, `purpose` (`wallpaper` \| `print` \| `social`) | Picks size, quality and format, then renders |

## Safety

- File tools read and write only inside the MCP roots the client provides, plus `~/Pictures/Fractorium`.
- Overwrites and deletes carry `destructiveHint` so clients ask for confirmation.
- Preview images stay under 1 MB. `render_final` writes files and returns a path and a thumbnail, never the full image.
- Seeds are explicit in every random tool and echoed in results, so results are reproducible.

## Phases

| Phase | Deliverable | Depends on | Effort |
|---|---|---|---|
| 1. EmberKit | C++ facade with Swift interop: load/save, parameters, catalogs, `SheepTools`, buffer rendering on GPU and CPU | — (shared with the SwiftUI app) | 1–2 weeks |
| 2. Headless server | `FractoriumCore` command layer + `fractorium-mcp` over stdio: documents, parameters, transforms, variations, palettes, `render_preview`, `render_final` | Phase 1 | 2–3 weeks |
| 3. Exploration | `random_flame`, `mutate_flame`, `cross_flames`, `add_symmetry`, `interpolate_flames`, contact sheets, prompts | Phase 2 | 1–2 weeks |
| 4. Live mode | In-app bridge, socket forwarding, undo integration, "Claude connected" status | Phase 2 + SwiftUI app shell | 1–2 weeks |

Acceptance criteria per phase:

1. **EmberKit:** a Swift test opens `Data/examples/b33rheart_examples.flame`, changes brightness, renders flame 4 on the GPU and writes a PNG equal in size to the CLI renderer's output.
2. **Headless server:** from Claude Code, Claude opens an example file, changes a variation weight and receives a preview image in the same tool result.
3. **Exploration:** `mutate_flame` with `count: 6` returns six valid flames and one contact sheet within 10 seconds on an M-series GPU.
4. **Live mode:** a tool call changes the canvas in the running app within one preview pass, and Cmd-Z reverts it.

## Testing

- Unit tests per tool handler in `FractoriumCoreTests`, using the example flames in `Data/examples` as fixtures.
- Render tests on the CPU with fixed seeds, compared against reference images with a tolerance.
- Protocol tests with the MCP Inspector for every tool's schema, annotations, progress and cancellation.
- An end-to-end script that drives `fractorium-mcp` over stdio and checks every tool's result shape.

## Setup

Claude Code:

```
claude mcp add fractorium -- /Applications/Fractorium.app/Contents/MacOS/fractorium-mcp
```

Claude Desktop (`claude_desktop_config.json`):

```json
{
  "mcpServers": {
    "fractorium": {
      "command": "/Applications/Fractorium.app/Contents/MacOS/fractorium-mcp"
    }
  }
}
```
