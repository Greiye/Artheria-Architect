# Artheria : Architect

Standalone Godot building module (formerly Artheria Create, split from
Greiye/BuildingModule with history; the JS sandbox stays on GitHub Pages
on hiatus). This is the developed version. It exports to **Artheria: Delver** and **Iron Sparrow**
through the shared building-file contract.

## Run

- All GDScript: open this folder in the standard Godot 4.8 (no .NET needed) and run, or:
  `godot --path .`
- Opens on a seed house plot. Right/middle drag = orbit, wheel = zoom,
  WASD = pan, Q/E = rotate camera, Ctrl+Z/Y = undo/redo.
  Pieces rotate in 15-degree steps: R yaw (Shift+R reverse), T/G pitch,
  V roll (Shift+V reverse), F flip 180. Arrows/PgUp/PgDn nudge the ghost
  0.25 m; middle-click copies a placed piece (def/material/rotation);
  ghost corners snap to placed-piece corners within 0.25 m.
  `0` seed, `1` parkour yard, `2` tavern, `3` gatehouse, `-- --building=<path>` loads
  another `.building.json`.
- Bottom dock mirrors the online sandbox: Build (Structure/Blocks/Parkour),
  Edit (paint/replace/carve), Furnish, Machines, Blueprints, Terrain; Power/Generate are
  present but disabled. Wall/room drag between grid points; stamps,
  pieces and decor click-place with a valid/invalid ghost. Material
  swatches, wall height 1-4 m, thin/block thickness. Top bar: undo/redo,
  walls-down, textures toggle, cost, Save/Load (build-world v3 JSON),
  Export building (Delver / Iron Sparrow, name/front/district fields).
- Tests, headless. Import once after a fresh clone and after adding a class:
  - `godot --headless --path . --import`
  - `godot --headless --path . -s tests/run.gd` tests `core/` (add `-- nav logic`
    to run only some suites)
  - `godot --headless --fixed-fps 60 --path . -s tests/play.gd` plays the real
    builder with simulated clicks and keys

## Layout

- `core/`: the building data and its rules, with no nodes or scenes. `BuildWorld`
  (edits, undo, saves) extends `SupportGraph`; meshes, export, pathfinding and
  logic each have their own file.
- `demo/`: the builder. `main.gd` holds the open building; tools (`build_tools.gd`,
  `site_tools.gd`), renderers, `machines.gd`, `pawn.gd`, `player.gd` and `ui.gd` are
  nodes under it. After an edit `Main.changed()` redraws what the edit touched.
- `tests/`, and `tools/` (model generators, Node).
- Placed nodes and decor entries are never changed in place, only replaced: undo
  shares them. A lever's or latch's `on` is the one exception.

## Furniture models

Furnish has five groups: House and Work (24 models made here by
`tools/gen-furniture.mjs`), and Dungeon, Tavern and Cave (35 models from the web
version, same ids and sizes, so web saves load with their props). Floor pieces
snap to the half-metre grid, wall pieces hang flat on the wall you click and face
the room, ceiling pieces hang from whatever is overhead. The ghost is the model;
red means it can't go there.

- `core/prop_models.gd` lists every model's size and is generated: after adding or
  changing a GLB run `node tools/gen-prop-table.mjs`. A test compares the two.
- `core/decor_shape.gd` turns a def and its yaw into bounds and solid boxes; picking,
  collision and flames all use it.
- `demo/prop_renderer.gd` draws each model part as one MultiMesh, so 23 barrels are
  one draw call. A missing file is drawn as a plain box.
- Licences: `assets/props/CREDITS.md`.

## Furniture stations + segment pawn

Bed (`sleep`, night), stove (`cook`, day 0/1/6/7), dining table (`eat`,
day 1/7) and storage shelf (`storage`, all day) are stations on the
16-segment Dawnwalker clock (day 0-7, night 8-15). Placing one exports a
station (tag, pos, facing, approach point, open segments) in the save and
building file; a new station type is one decor def row. Work stations: forge
(`blacksmith`) and doctor's cot (`doctor`), open segments 2-5; the pawn works the
forge at segment 3 and the cot at 4 when the building has them. The demo pawn lives in the seed house on a segment table
(cook/eat/storage/cook/eat, sleep at night): Advance segment walks it to
the nearest open station, and idle auto-maintain (toggle, default on)
seeks after 8 s without input. The pawn takes the shortest walk
(`core/nav_grid.gd`): through doorways, up stairs, ramps and single blocks, and
around furniture. A blue line shows the way, edits re-route it, and the segment
panel lists stations it can't walk to ("No way to: ..."), which is a quick check
that a building works. A body is 0.56 m wide and 1.7 m tall and steps up one
block. Machine doors and portcullises block while shut
(the pawn waits or goes round, it doesn't work levers); plain door slabs count as
open. It does not jump, climb or use ladders.
Capture args: `--segment=N --walls-down --zoom=N
--capture-frames=N`.

## Machines: logic gates and moving doors

The **Machines** tab places parts and links their on/off signals. Nothing
needs electricity. Press **Gatehouse** (key 3) for a working example.

| Group | Parts |
|---|---|
| Inputs | Lever, button, pressure plate (player or pawn), night sensor (segment clock) |
| Gates | AND, OR, XOR (odd number on), NOT. Any number of inputs each |
| Memory, time | Latch (set/reset, reset wins), toggle, delay, pulse |
| Outputs | Swing door (1 m gap), portcullis (2 m gap), torch, lantern |

- **Link:** drag from a sender to the part it drives. Repeat to remove the
  link; on a latch, repeat steps through set, reset, none. Several links into
  one door, light, timer or latch count as OR. An unlinked torch stays lit.
- **Adjust:** click a gate to invert it (AND becomes NAND), or a timed part to
  change its time; Shift+click inverts a timed part.
- **Use:** click a lever or button. In Play, E works the nearest one.
- Parts need a wall, floor or piece to hold on to and go when it goes. Doors
  never shut on the player or the pawn.
- `core/logic_sim.gd` runs 20 steps a second with one step of delay
  per gate, so feedback loops become clocks. Only parts whose inputs changed
  are evaluated: 1,000 idle gates cost under 1 us a frame in the tests.
- Saves: parts are decor entries (`logic_*`, `mech_*`; optional `on`, `inv`,
  `time`), links are the optional world field `links`: `[from, to]` or
  `[from, to, "reset"]`, by decor id. The games do not run machines yet.

## Slice status

**Slice 1 — core + export proof.**
- `core/`: cells, edge walls, pieces, one support
  graph with collapse, undo/redo, `build-world` v3 load/serialize with the
  same field names as the JS core. Decor/markers/roofs and unmodelled fields
  (terrain, wires, power, fittings, decorDefs) are preserved verbatim.
- `core/building_export.gd`: `iron-sparrow-building` v1 wrapper for both
  targets. Delver reads markers/props/fittings; Iron Sparrow reads
  name/front/districts/weight/vines. One file stays valid for either game.
- Round-trip tests load both Delver fixtures
  (`tests/fixtures/`, copied from Artheria-Delver `demo/buildings/`),
  re-export for both targets, and check semantic JSON equality (key order
  ignored, numbers by value; byte equality not claimed — dictionary
  iteration order differs from the JS writer).
- `demo/` started as a minimal viewer: merged box mesh per material, pieces as boxes,
  decor as bounds boxes, orbit camera. Flat material colours; Delta atlas
  and GLB props come with the builder UI.

Known slice-1 simplifications vs the JS core:
- Piece contact via fattened AABBs, not OBB separating-axis tests.
- Load does not settle/collapse (files load as authored); edits do settle.
- No decor host-fall, wiring or piece snapping yet.

**Rotation slice — 15-degree pieces, Roof 30, climbable tags.**
- Pieces carry pitch/roll as exact 15-degree step counts (Euler YXZ);
  save appends optional `[7]=pitchSteps [8]=rollSteps [9]=tags/grip`
  per piece — old saves load 0/0, old readers ignore trailing fields.
- `roof26` renamed `roof30` (pitch -30 deg, 2 m run kept, slope 2.309 m);
  old saves alias on load. Flip/rotate reuses roofs as slanted walls/floors.
- `pipe` and `climbPole` stay separate defs (diameter/length/filtering)
  on one shared mesh/collider path, both tagged `climbable` in the export;
  climbPole grip radius 0.04 m, snaps to vertical on placement. A pipe
  rolled 90 degrees stands vertical and is climbable by the same tag.
- Nudge keys, middle-click copy, corner snap (above). CI runs the tests.

**Slice 2 — builder.**
- Full builder UI above; seed house plot; decor placement; paint/replace/carve; walls-down; save/load/export.
- Delta atlas texturing: one shared shader material, vertex colour +
  atlas tile in UV, triplanar world-space sampling at 32 texels/m (same
  method as JS `deltaAtlas.js`). The atlas PNG ships in-project at
  `assets/textures/delta_atlas.png`. Textures toggle = flat-colour fallback.
- Parkour kit includes square half-metre-grid tiles, landings, decks, walls,
  and corner modules. Adjacent same-material blocks cull internal faces and
  greedily merge coplanar faces; in Play each chunk has a static trimesh collider.
- Small surface props (candle, mug, books, plant) export `pickupable` metadata
  and retain it through saves. Click **Play** to enter the seed-house demo:
  WASD moves, Shift sprints, Space jumps, and E picks up/drops a nearby prop.
  Pickups work within 2 m; drop while standing. Esc returns to the builder
  and restores the pre-play layout.
- Performance design: one merged mesh per 32 m chunk, cell faces culled
  and greedy-merged, edge walls merged into runs, pieces baked in.
  Edits rebuild only dirty chunks; ghost is one pooled mesh; camera/ghost
  update allocates nothing per frame.

### Benchmarks

`tests/run.gd` prints the PERF lines (cloud machine; timings vary with its load):

| Scene | Cells+walls | Chunk meshes (draw calls) | Triangles | Full mesh build | Worst dirty-chunk rebuild |
|---|---|---|---|---|---|
| Tavern fixture | 10,164 + 3,706 | 6 | 1,536 | ~19 ms | ~4.6 ms |
| Parkour yard | 1,470 + 1,662 | 3 | 1,740 | ~5.4 ms | ~3.2 ms |

Support is updated only around an edit: on the tavern, placing and undoing an
880-block room takes ~14 ms, ending a brush stroke ~6 ms. The pawn's search runs
on a worker thread. Colliders are made when Play starts, not on every edit.

**Next:** electrical, pawn builder; slice 4 walk mode.

## Export contract

```json
{
  "format": "iron-sparrow-building", "version": 1,
  "name": "Tavern", "front": "-z", "weight": 1, "vines": 0,
  "districts": ["residential"],
  "world": { "format": "build-world", "version": 3, "cell": 0.5, "thin": 0.15,
             "mats": ["wood", "..."], "cells": [[x,y,z,matIdx]],
             "walls": [[x,y,z,axis,matIdx]],
             "pieces": [[id,"beam",matIdx,x,y,z,yaw]],
             "decor": [], "markers": [] }
}
```

Optional wrapper fields (`power`, `fittings`, `decorDefs`) and optional world
fields (`wires`, `wired`) pass through unchanged. `roofs` is written from the
world's smooth roofs; `terrain` stays in saves and is left out of exports. Readers centre the footprint, ground the lowest point, and turn
`front` toward the street.

## Blueprints, terrain, smooth roofs

`-- --scene=features` shows all three.

- **Blueprints tab.** Copy: click a building for all of it, or drag a
  rectangle for one room. Furniture, markers, smooth roofs and cellars come
  along. Click to place, R turns by 90 degrees; the ghost is red where it
  overlaps something or has nothing to stand on. Rooms may share a wall.
  Blueprints are kept as files in `user://blueprints` (Open folder), in the web
  version's `building-blueprint` v1 format plus optional `ground`, `dug` and `links` (signals between machine parts inside it).
- **Terrain tab.** Raise, lower, flatten, smooth and six ground paints over an
  80 x 80 m area (0.5 m lattice, the web version's `terrain` field). One stroke
  is one undo step; buildings that lose their footing collapse, loose furniture
  follows the ground. Foundation fills blocks up to a level top. Cellar digs a
  room and lines it with blocks; Height sets the depth, and it refuses if the
  building above would fall.
- **Build > Roofs.** Gable and hip roofs at 30/45/60 degrees. Click a building
  or drag over part of it; R turns the ridge, material picks the covering,
  Paint recolours, Carve removes. A new roof replaces the roof or roof tiles
  under it in one undo step.
- **Exports.** Neither game reads smooth roofs yet, so an export also holds
  each roof as a shell of thatch blocks in its colour. Those cell rows end in
  the shape `"roof"`: opening the file here drops them again, and a game that
  learns to draw `roofs` should skip them. The games stand a building on its
  lowest point, so one with a cellar ends up raised by the cellar's depth.
- New meshes (`core/roof_def.gd`, `core/terrain_mesh.gd`) wind clockwise seen from
  outside, Godot's front face.

## Reacting doorways

Paint a path (Terrain tab) up to a building and a doorway opens where it meets the
wall; paint it through a wall and you get an open way, 2 m wide for a wide path. An
outline shows it while you paint. Erase the path and the wall comes back.

- **X** on an automatic doorway puts the wall back, paint included, and that spot then
  stays plain; X again lets it react. **React** in the top bar turns new ones off.
  Undo takes back the path and its doorway in one step.
- Nothing opens where part of the building would fall, where something hangs or stands
  in the way, or onto a floor more than one step up; the hint line says why. A doorway
  you change by hand is yours from then on. Blueprints and loading never open anything.
- `core/doorway_finder.gd` decides where, `core/reactions.gd` remembers what stood there,
  `BuildWorld._react` changes the blocks inside the edit's own undo step. Only blocks
  near the edit are looked at: 0.6 ms for a 5 m path in the tests.
- Saves carry an optional world field `reactions`; exports leave it out and keep the
  doorways as ordinary openings with a `doorOpen` or `doorOpenWide` piece.

## Reacting windows

With a window or door in hand, point at the side of a wall: it snaps in, and a click cuts
the hole and hangs it. Taking it out closes the wall again.

- Windows edge to edge are drawn as one, up to 3 m wide and 2 m tall. They stay separate
  pieces in the save and in exports.
- A window at floor level becomes an open door when there is floor or ground on both
  sides and wall above.
- **X** undoes the last of these that happened: a door goes back to a window, a joined
  window to separate ones, any other to plain wall. X again brings it back.
- Nothing is cut where part of the building would fall: in a small house, stone and marble carry 2 m of
  windows, the other materials 3 m. Tilted, nudged or away from a wall, and with
  **React** off, frames are placed freely as before.
- `core/frame_fitter.gd` finds the holes and the joined windows. Cutting a window's hole
  takes about 3 ms on the tavern.

## Trims

Openings the building made get a frame, ways through a curved top, masonry gets corner
stones on every other row, and walls get a stone footing where they meet the ground.

- `core/trims.gd` works them out from the blocks when a chunk is drawn. They go into the
  chunk's own mesh, so there are no extra draw calls, and are never saved or exported.
- Frames are stone on masonry and timber on everything else. Openings turned plain,
  carved by hand or stamped from a blueprint have none.
- **Textures** in the top bar turns them off together with the textures.

## Gables, roof kit, openings, flames

- Gable walls complement roof30/roof45 (span 2/4/8 m, thin 0.15 / block
  0.5 m; rise = span/2 * tan(pitch)), plus ridge/hip/valley/eave roof kit
  and door/window frame pieces for carved holes. All are pieces: 15-degree
  rotation, nudge, copy, material swatches; export carries shape/size/tags
  meta, old readers skip unknown def ids.
- Animated 2D flames on hearth/stove (cook segments)/torch/lantern/candle:
  CC0 flipbook by para (OpenGameArt), billboard quads, one shared material,
  64 frames at 24 fps. Credits/license: `assets/flames/CREDITS.md`.
