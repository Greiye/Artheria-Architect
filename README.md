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
  `0` seed, `1` parkour yard, `2` tavern, `3` gatehouse, `8` pools, `-- --building=<path>` loads
  another `.building.json`.
- Bottom dock: **Select** and **Delete** are always there, left of the tabs Build
  (Structure/Roofs/Castle/Ruins/Blocks/Liquids/Parkour), Edit (paint/replace/weather), Furnish, Machines, Blueprints,
  Terrain, Power and Generate. Wall/room drag between grid points; Floor lays
  one slab per drag (flush on the ground, on top of walls, or extending the floor
  it starts on; red when part of it would fall); stamps,
  pieces and decor click-place with a valid/invalid ghost. Material
  swatches, wall height 1-4 m, thin/block thickness. Top bar: **File** (New, Save and
  Load as build-world v3 JSON, Export building for Delver / Iron Sparrow), **View**, undo/redo, cost.
- Tests, headless. Import once after a fresh clone and after adding a class:
  - `godot --headless --path . --import`
  - `godot --headless --path . -s tests/run.gd` tests `core/` (add `-- nav logic`
    to run only some suites)
  - `godot --headless --fixed-fps 60 --path . -s tests/play.gd` plays the real
    builder with simulated clicks and keys (add `-- towers stretches` to play only some parts)

## Panels and palette

- **Pictures:** every button of the palette shows what it places, drawn once from the real
  model (`demo/thumbs.gd`). Tools that place nothing have a line icon (`demo/tool_icons.gd`).
  A test fails when a new tool has neither.
- **Search** (the box, or `/`) looks through every tab, best match first. A tool picked from
  the results works as if its own tab were open.
- **Favorites:** right-click any button to pin it, and again to take the pin off. Behind the
  pins are the twelve tools used last.
- **Folding:** a click on the day line opens or shuts the pawn's panel, the arrow at the right of the
  dock folds it down to its tabs, and Tab hides every panel until Tab is pressed again,
  also in Play.
- **View** has Walls down, Cutaway, Textures, React, Rooms and Performance numbers (chunks,
  triangles, rebuild time). Its button is marked while the building isn't drawn as usual.
- The pins, the numbers and which panels are open are kept in `user://ui.cfg` (`demo/ui_prefs.gd`),
  not in the building. Captures (`--capture`) don't read it.

## Layout

- `core/`: the building data and its rules, with no nodes or scenes. `BuildWorld`
  (edits, undo, saves) extends `SupportGraph`; meshes, export, pathfinding and
  logic each have their own file.
- `machines/`: machine parts, their sims, and the nodes that show and run them
  (`MachineWorks`). It uses nothing from `core/` or `demo/`, so a Godot game can take
  the folder as it is; Artheria: Delver has it as `addons/machines`. Change it here,
  then copy it over.
- `demo/`: the builder. `main.gd` holds the open building; tools (`build_tools.gd`,
  `site_tools.gd`), renderers, `machines.gd`, `pawn.gd`, `player.gd` and `ui.gd` are
  nodes under it. After an edit `Main.changed()` redraws what the edit touched.
- `tests/`, and `tools/` (model generators, Node).
- Placed nodes and decor entries are never changed in place, only replaced: undo
  shares them. A lever's or latch's `on` is the one exception.

## Select and delete

- **Select:** click something, or drag a rectangle. Shift adds, double-click takes the
  whole wall or floor, **Whole building** everything it belongs to. Drag what is selected,
  or use the arrows and PgUp/PgDn, to move it by 0.5 m. A move that would hit something
  or drop part of the building is refused. **Copy** takes a blueprint of it in hand.
- **Delete key** (or Backspace): removes the selection, or with any other tool what is
  under the cursor. The **Delete** button is the same as a tool. What nothing holds up
  any more falls. Every delete or move is one undo step. Esc goes back to Select.
- `demo/select_tool.gd`; the edits are `remove_things` and `move_things` in `core/build_world.gd`.

## Settings of a part

Select a machine part and its settings show at the top right. With several of one kind
selected a change goes to all of them, as one undo step.

| Part | Settings, with the field in the save |
|---|---|
| Crank, treadwheel, windmill | Speed (`rpm`), strength (`power`), direction (`inv`) |
| Traps, shock floor, turret | Strength: health a hit or a second (`hurt`) |
| Spikes, darts, flame | When it is ready again (`time`) |
| Doors, portcullis, trapdoor | Seconds to open (`travel`), what the signal does (`inv`) |
| Gates and timers | Time (`time`), output (`inv`) |
| Lift, speed sensor | Height (`rise`), lowest speed (`rpm`) |
| Lever, button, chest, crank, door by hand | A key that works it in Play from anywhere (`key`) |

- `demo/part_settings.gd` says what each part offers, `demo/part_panel.gd` shows it. A
  setting at its standard is not saved. Exports carry the fields; the `key` is for the game to use or not.

## What is this? The card at the mouse

Rest the mouse on any placed prop or machine part for half a second: a card says what it is and does,
what it is doing now, its settings, links, size, price and build budget. It stays away in Play and while
a button is held. The buttons of the palette show the same in their tooltips. `demo/part_info.gd` writes
the text from the catalogs, `demo/hover_card.gd` shows it.

## Generate: whole buildings

**Generate** makes a furnished building from a seed: three styles, 6 x 5 to 10 x 8 m, one
or two floors. Click to place it, R turns it. Placing one, or **Another one**, brings up the
next; **Keep as blueprint** saves the one in hand. It is ordinary blocks, walls, pieces and
furniture, so it can be changed like anything else.

- `core/house_gen.gd` is the web version's generator, rewritten. Every room can be
  reached and the front of every piece of furniture walked up to. Styles and what goes in
  which room are tables at the top. Unlike the web version it sets no enemy or loot markers.

## Furniture models

Furnish sorts everything by what it is, in twelve groups (`group` in
`core/builder_catalog.gd`), and its search box looks through all of them by name, kind,
station and set. The sets (`theme`) say where the models come from: House and Stations
(24 models made here by `tools/gen-furniture.mjs`), Dungeon, Tavern and Cave (35 models
from the web version, same ids and sizes, so web saves load with their props), Armory,
Smithy and Market (29 models made in Marmor: `tools/marmor/*.marmor`, put together by
`tools/gen-marmor-props.mjs`; new ones are plain boxes only, at most 20 of them or 240
triangles, and the script refuses more), and Plants, Props, Loot and Yard (see "Plants,
props and stations"). A button's picture is drawn once from the model itself
(`demo/thumbs.gd`), so a new piece needs only its row and a group. Floor pieces
snap to the half-metre grid, wall pieces hang flat on the wall you click and face
the room, ceiling pieces hang from whatever is overhead. The ghost is the model;
red means it can't go there.

- `core/prop_models.gd` lists every model's size and is generated: after adding or
  changing a GLB run `node tools/texture-props.mjs && python3 tools/cull-hidden.py assets/props && node tools/gen-prop-table.mjs`. A test compares the two.
  `cull-hidden.py` takes out the triangles nobody can see and marks the file, so the other tools leave it alone.
- `core/decor_shape.gd` turns a def and its yaw into bounds and solid boxes; picking,
  collision and flames all use it.
- `demo/prop_renderer.gd` draws each model part as one MultiMesh, so 23 barrels are
  one draw call. A missing file is drawn as a plain box.
- **The piece rule** (`core/piece_rule.gd`): a piece is made of boxes (12 triangles) and 8-sided cylinders (16, or 28 with
  both ends) and nothing else, like Valheim's build pieces. Its triangles go by its size, so small things don't pack
  detail into a few pixels: under 0.5 m 40, up to 2 m 120, above 240. No part is thinner than 5 cm; finer detail
  belongs in the texture. `tools/gen-primitive-kits.mjs` builds `ruin/`, `town/` and `training/` this way and refuses
  a piece that breaks it; a test holds every model to the numbers. The 137 models made before the rule are listed in
  `PieceRule.OLDER` until they are rebuilt; none may be added. `--scene=town` shows the pieces and the house templates.
- Whole houses are not pieces: they are templates in the Blueprints tab (see "Stairs, ladders and templates").
- After any change to a furnishing run `python3 tools/building_props.py <this folder>` in Delver: it takes the table
  from `tools/export-props.gd` and the models it lacks.
- Licences: `assets/props/CREDITS.md`.

## Textures

Painted, from Poly Haven scans (CC0) smoothed into brush strokes. Both sheets only vary the
color under them, so a material or paint can have any color:

- `assets/textures/painted.webp` (9 layers of 512 px): blocks, pieces, roofs, grass and
  weathering, laid along each face by `demo/shaders/painted.gdshaderinc`.
- `machines/surfaces.webp` (20 grey tiles of 256 px): machine parts and furniture; wood,
  metal, stone, cloth, the gates' symbols and so on.
- A mesh names its tile in its vertex colour's alpha, so all still machine blocks share
  one material, and equal blocks share a mesh. `MachineWorks._block` picks the tile from the
  colour (`Surfaces._made_of`) unless told otherwise: a new part gets its texture by itself.
- `python3 tools/gen-painted.py <folder>` makes both sheets and fetches the scans; the tiles
  without a scan are drawn by `tools/gen-surfaces.mjs`. `node tools/texture-props.mjs` gives furniture
  models their tiles; run it after making or changing one.
- **Textures** in the View menu turns all of it off.

### Materials

Twelve, in `core/catalog.gd`: wood, core wood, stone, brick, plaster, thatch, marble and iron, which the web
version and the games have too, and four of our own:

| Material | For | Strength |
|---|---|---|
| Slate | roofs, dark walls and floors | between brick and stone |
| Clay tile | roofs | a little under brick: too heavy for plaster walls |
| Copper | ridges, frames, domes; Decay turns it green | reaches 8 m out from a stone wall |
| Glass | windows, glasshouses, skylights | stands 8 m tall, reaches 1 m sideways, 20 hit points |

- Slate, clay tile and copper are a row in the catalog and a layer of `painted.webp` each (copper wears
  iron's plates): no draw calls of their own. Stone and brick roofs now wear the slate and tile layers.
- Glass is see-through: leaded panes a quarter metre across, tinted by Paint. Its faces are a second surface
  of the chunk's mesh (`MeshData.glass`, `demo/shaders/glass.gdshader`), so a chunk with glass in it is
  two draw calls and one without is one, as before. No refraction, no screen reads, no shadow. What is
  behind glass is drawn; glass against glass or against a wall is not. Glass stairs, smooth roofs and
  furniture stay opaque.
- A node that shows `MeshData.to_mesh()` takes its materials from `ChunkRenderer.dress`.
- Saves name the first eight materials and of the later ones as many as are in use, so a building without
  them is the same file as before. The games draw a material they don't know as grey stone.
- Measured on the software renderer: the tavern is 223 draw calls and the same frame time with and without
  this; in the Glasshouse example the glass is 4 draw calls (one per chunk) and 4% of the frame.

### Paint

**Edit > Paint** gives a block, wall, piece, roof, furniture or machine part a colour of its own;
its material, texture, strength and cost stay. *No paint* takes it off, and Replace changes the
material under it.

- It is a `paint: "#rrggbb"` field on the part (blocks and walls: as before), so undo,
  saves, blueprints and exports carry it. `BuildTools.paint_at` is the one way in.
- In the building mesh a negative brightness in `uv.y` marks painted faces: the shader then
  takes only light and dark from the tile (`BuilderCatalog.look`). Paint in exactly a material's colour
  still looks like that material, as saves from before expect.
- `Surfaces.repaint` recolours a copy of a machine or furniture mesh, shared by all parts of the same
  type and colour. Metal fittings, leaves, fire and symbols keep theirs, unless the part is mostly metal.
  Unpainted parts cost nothing extra.
- A slab that copies its floor (hidden plate, trapdoor) takes the floor's paint instead.

## Furniture stations + segment pawn

### Plants, props and stations

`tools/gen-kits.mjs` makes 100 more models in three kits, in the furniture recipe:

- `plants/` (27): bushes, hedge pieces that line up (1 m, 2 m, corner, arch to
  walk through), flowers, grass, reeds, mushrooms, ivy for walls, wheat, cabbages,
  pumpkins, stump, log, sapling, oak, birch, pine, willow, dead tree, planter box.
  Each is one mesh of 20 to 500 triangles and all copies of a kind are one draw
  call: 900 bushes, grass tufts, flowers and hedges added 4 draw calls to a scene.
  Grass, flowers and crops are `flat` (walked through); of a tree only the trunk is solid.
- `stations/` (10): loom (`weave`), alchemy table (`alchemy`), tanning rack (`tan`),
  bread oven (`bake`), altar (`pray`, all day), grindstone (`grind`), carpenter's
  bench (`carpentry`), potter's wheel (`pottery`), scribe's desk (`scribe`) and
  butcher's block (`butcher`). They name rooms too: Bakery, Chapel, Laboratory,
  Weaving room, Tannery, Pottery, Scriptorium, Butchery.
- `props/` (63): kitchen, hall, study, smithy and temple pieces in Props, treasure to
  pick up in Loot, yard and street pieces in Yard, and ten more in Dungeon.

A new one is one entry in that file; `node tools/gen-kits.mjs --rows` prints its
row for `core/builder_catalog.gd` with the footprint read from the model.
`--scene=garden` shows them in use, `--scene=gallery` all of them in rows.
Delver and Iron Sparrow skip decor ids they have no model for, so these show in
Architect only until those games get the models.

Bed (`sleep`, night), stove (`cook`, day 0/1/6/7), dining table (`eat`,
day 1/7) and storage shelf (`storage`, all day) are stations on the
16-segment Dawnwalker clock (day 0-7, night 8-15). Placing one exports a
station (tag, pos, facing, approach point, open segments) in the save and
building file; a new station type is one decor def row. Work stations: forge
(`blacksmith`) and doctor's cot (`doctor`), open segments 2-5; the pawn works the
forge at segment 3 and the cot at 4 when the building has them; a mid-day segment
left free goes to the craft stations (`Stations.CRAFT_TAGS`), one after the other. The demo pawn lives in the seed house on a segment table
(cook/eat/storage/cook/eat, sleep at night): Advance segment walks it to
the open station in the best-rated room (the nearest among equals), and idle auto-maintain (toggle, default on)
seeks after 8 s without input. The pawn takes the shortest walk
(`core/nav_grid.gd`): through doorways, up stairs, ramps and single blocks, and
around furniture. A blue line shows the way, edits re-route it, and the segment
panel lists stations it can't walk to ("No way to: ..."), which is a quick check
that a building works. A body is 0.56 m wide and 1.7 m tall and steps up one
block. Machine doors and portcullises block while shut
(the pawn waits or goes round, it doesn't work levers); plain door slabs count as
open. It climbs ladders, but does not jump.
Capture args: `--segment=N --walls-down --cutaway --zoom=N
--capture-frames=N`.

## Rooms

A closed, roofed space is a room, named and rated by its furniture. **Rooms** in the
View menu tints the floors and lists them, best first; click one to see its bonus and
what the next star takes. Below the list: why a station is not in a room.

- Closed: openings up to 2 m wide with wall above them count as doorways, a sill with
  wall above as a window, and a machine door or portcullis always closes its gap.
  Wider or full-height gaps join two spaces. At least 2 m2 of floor, half of it built
  floor, 90% under a roof. Every storey and cellar is looked at.
- Stars: the right furniture, enough extras, then space and light. 2 stars give +10%,
  3 stars +25%. The numbers and room types are the tables in `core/room_types.gd`.
- The pawn walks to the best-rated room it can reach. Exports carry a `rooms` field
  (see below); no game reads it yet.
- `core/rooms.gd` copies what it needs (about 4 ms for the tavern) and searches on a
  worker thread (about 0.1 s), 0.3 s after the last edit.
- Other per-room tools add their controls to `RoomPanel.rows`. Capture arg: `--rooms`.

### Trades: what a building makes, needs and lacks

**Trades**, in the pawn's panel, lists the work stations and what a day of them makes, uses and leaves,
with one worker at each, and which stations would make what is lacking.

- `data/trades.json` has the goods, prices and recipes: what a batch `takes`, `burns` (fuel) and `makes`,
  and what a `person` with a bed uses a day. A new trade is new rows. It is meant for Artheria: Delver too.
  A station goes by its tag, a machine by its decor type. All numbers are first guesses.
- `"power": true` (millstone, saw bench): it makes nothing until its shaft leads to a source.
- Field, woodcutter, mine, chopping block, kiln and smelter have recipes but no furniture yet, so the
  list says to bring their goods in.
- `core/trades.gd` does the sums, `demo/trade_panel.gd` shows them. Capture arg: `--trades`.

### Hidden rooms

Select a room and switch on **Hidden until a door opens**. While you build it looks
as usual; in Play it is a dark block until a swing door or portcullis in its walls
starts to open, or the player gets in some other way. It then stays visible until
the next Play.

- Doors are found by where they stand (`core/hidden_rooms.gd`): nothing to link.
- Per-room choices are saved in the world field `roomSettings`,
  `[{"at": [x, y, z], "hidden": true}]`, on a half-metre floor cell of the room
  (`core/room_settings.gd`). Undo and blueprints include them.
- In an export, a hidden room's item in `rooms` has `"hidden": true` and `"doors"`,
  the decor ids of the doors that reveal it. The games don't read these yet.

### Room mood: light, fog and sound

Select a room and pick a mood (Cosy, Smoky tavern, Cold crypt, Damp cave, Eerie, Holy)
or set light, fog and sound yourself. A room without a mood looks as before.

- Light is a `ReflectionProbe` box that only replaces the ambient light, so it stays
  behind walls and casts no shadows. Fog is one box with an analytic shader. Rooms are
  split into few boxes, up to 64 light boxes in view (`core/room_mood.gd`,
  `demo/room_mood_view.gd`). Godot prepares the light boxes one by one: a big building
  takes a second or two to light up after loading.
- Sound fades between rooms. It follows the player in Play and the selected room while
  its panel is open. The loops are CC0, 1.6 MB in all (`assets/sounds/CREDITS.md`).
- Saved in `roomSettings` as `"mood": {...}`, with undo and blueprints. The games don't
  read it yet.

The sun, moon, sky and distance haze follow the segment clock (`core/day_cycle.gd`,
`demo/day_rig.gd`). **Keep daylight** beside the clock holds the sun at 10:00 for building.

## Automatic cutaway

**Cutaway** in the View menu (or C) opens the room the camera looks at: everything above
its ceiling goes, and whatever stands between you and the room, down to a 35 cm stub.
Turn the camera and the walls come and go; pan to another room and that one opens; look
away from the building and it closes. In Play it follows the player. Off by default, and
it rests while **Walls down** is on.

- Shift+PgUp / PgDn goes a storey up or down. Picking a room in the **Rooms** list goes
  to that room. Cellars open too, through the ground in front.
- What is hidden can't be clicked: a click lands on what you see. Furniture goes or stays
  whole, and what hangs on a wall goes with the wall. Roofs over the room stop casting
  shadows into it; walls still do.
- Needs a closed, roofed room (see Rooms). Trees, rotating parts and cables are not cut.
- `core/cutaway.gd` has the rules, `demo/shaders/cutaway.gdshaderinc` the same ones per
  pixel: change both. `demo/cut_view.gd` follows the camera. No mesh is rebuilt, and the
  materials only get the longer shaders (`#ifdef CUTAWAY`) while it is on. On the tavern
  turning the camera takes about 0.3 ms of script, opening another room about 10 ms once.
- Capture arg: `--cutaway`.

## Machines: logic gates and moving doors

The **Machines** tab places parts and links their on/off signals. Nothing
needs electricity. Open **Examples > Gatehouse** (key 3) for a working example.

| Group | Parts |
|---|---|
| Inputs | Lever, button, pressure plate (player or pawn), night sensor (segment clock) |
| Gates | AND, OR, XOR (odd number on), NOT. Any number of inputs each |
| Memory, time | Latch (set/reset, reset wins), toggle, delay, pulse |
| Outputs | Swing door (1 m gap), portcullis (2 m gap), torch, lantern |

- **Ready-made** holds eleven small working machines, from a night lamp to a windmill lift.
  Click to place one in your building, work it, then carve, adjust or relink its parts.
  They are built from the real parts in `demo/example_machines.gd`; a new one is a
  function there, a line in `ABOUT` and a check in `tests/example_tests.gd`.
- **Link:** drag from a sender to the part it drives. Repeat to remove the
  link; on a latch, repeat steps through set, reset, none. Several links into
  one door, light, timer or latch count as OR. An unlinked torch stays lit.
- **Adjust:** click a gate to invert it (AND becomes NAND), or a timed part to
  change its time; Shift+click inverts a timed part.
- **Use:** click a lever or button. In Play, E works the nearest one. A swing door with no
  link opens by hand; a linked one only follows its signal.
- **Floor, wall, ceiling:** a part turns to suit the surface you click. Levers, buttons,
  gates and jets lie flat facing up or down; spikes and shock plates cover a wall or
  ceiling; a turret hangs or sits on an arm. Torches, lanterns and banners get a post or
  bracket. **F** hangs the part from the ceiling above the cursor, so you need not look
  from below. Doors, plates, chests and trapdoors only work on a floor. The choice is
  the decor field `face` (`floor`, `wall`, `ceiling`); entries without it look as before.
  `MachineCatalog.frame` and `BuilderCatalog.HOLDERS` hold the variants.
- Parts need a wall, floor or piece to hold on to and go when it goes. Doors
  never shut on the player or the pawn.
- `machines/logic_sim.gd` runs 20 steps a second with one step of delay
  per gate, so feedback loops become clocks. Only parts whose inputs changed
  are evaluated: 1,000 idle gates cost under 1 us a frame in the tests.
- Saves: parts are decor entries (`logic_*`, `mech_*`; optional `on`, `inv`,
  `time`), links are the optional world field `links`: `[from, to]` or
  `[from, to, "reset"]`, by decor id. 

## Liquids: water, lava, acid

**Build > Liquids** (key 8 opens an example).

- **Fill basin:** click inside a basin and it fills to that level; each click on
  the surface adds half a metre. Blocks, walls, wall pieces and ground hold it. If
  it would run out, nothing is placed. **Liquid block** places single blocks or a
  dragged rectangle. **Change liquid** turns a whole pool into another one.
  **Drain** empties it, Delete takes one block. Every click is one undo step.
- Liquid is still: it never flows, carries nothing and needs no support. A block
  placed in it pushes it out. Blueprints take it along.
- The pawn wades through 1 m of water, and keeps out of deeper water, lava and
  acid. In Play, lava costs 40 health a second and acid 15, out of 100; Space swims.
- Skins are rows in `Liquids.SKINS` (`core/liquids.gd`): colours, damage, speed.
- Cost: one mesh per 32 m chunk with merged faces, rebuilt only after an edit; the
  shaders move it. At most 8 shadowless lamps for lava and acid together.
- Saves: the optional world field `liquids`, rows `[id, x, y, z, sx, sy, sz]` in
  cells. Building files also get `hazards`: boxes in metres with `kind`, `harm`,
  `damage` (health a second), `min`, `max`. The games don't read either yet.

## Decay and overgrowth brushes

**Edit > Decay, Overgrowth, Clean.** Hold and drag over built surfaces; Shift
cleans. Size is small, medium or large (0.6, 1.25, 2.5 m). One drag is one undo
step. Blueprints, saves and exports carry it.

- Only the look changes: no mesh, collider or support. Decay adds grime, cracks
  and worn patches (plaster to brick, iron to rust, planks to dark wood);
  overgrowth adds a green stain, then moss, thickest on top faces.
- `core/weathering.gd` keeps two levels per 0.5 m cell of air beside a surface,
  so the two sides of a thin wall age apart. `demo/weather_view.gd` uploads them
  as a small texture array and `demo/shaders/weather.gdshaderinc` draws them.
- Saved as the optional world field `weather`: rows of `[x, y, z, "dgdg..."]`
  along x, one hex digit each of decay and growth per cell. Neither game draws it
  yet. Furniture models and terrain don't age.

## Traps

Also in the **Machines** tab. Open **Examples > Trap hall** (key 5), press Play and walk
to the chest at the far end.

| Group | Parts |
|---|---|
| Hidden triggers | Tripwire (its wire runs to the wall opposite, up to 6 m), hidden plate (looks like the floor it lies on), rigged chest (on while open) |
| Signal traps | Spikes, dart launcher (12 m), flame jet (3 m), trapdoor (cuts its own hole in a block floor) |
| Doors | **Adjust** a door or portcullis to hold it open until its signal comes, so it shuts behind you |

- A trap warns, strikes, and is ready again after its time. **Adjust** steps that time;
  the last step is once only. A second link from the same sender is its reset, and a
  reset that stays on keeps the trap safe.
- **Driven by a shaft:** saw, swinging blade, crusher, closing wall and boulder. Open
  **Examples > Machine hall** (key 6). Start or stop them with a clutch. The boulder is the
  other way round: a turning shaft holds it back, and it rolls when the shaft stops.
- Red boxes show the danger zones while building. In Play they and the lamps are
  hidden, and hits on the player are counted. Nothing is ever hurt.
- `machines/traps.gd` holds harm, strength, warning and reach as plain numbers.
  `machines/mech_traps.gd` works out where the driven ones are.
  `Traps.hazards(world)` lists them in the format liquids use, plus timing. Exports carry the
  traps in `machines` instead: a reader that can't run triggers would take a listed trap
  for one that is always on.

## Rotating machines: shafts, cogs and belts

Also in the **Machines** tab, with rules close to Create's. Open **Examples > Mill** (key 4) for
a windmill and a treadwheel that grind grain.

| Group | Parts |
|---|---|
| Sources | Hand crank (Use or E, turns 4 s), treadwheel (while the pawn or player walks in it), windmill (always, needs 2.5 m free around its hub), windmill hub and sails, small and large water wheel, steam engine (see Steam) |
| Carry | Shaft, small cog, large cog, gearbox, pulleys with a belt between them |
| Control | Clutch and gearshift (take a signal), speed sensor (sends one) |
| Clockwork | Thirteen parts, see Clockwork |
| Use power | Millstone, saw bench, press, mixer |
| Show | Speed gauge, load gauge |

- **Place:** parts sit on a 0.5 m grid and hold on to each other, so click the end
  of a shaft to extend it in mid-air. R turns a part.
- **Hold H** over a part, or with one in hand, for a moving demo of how it works.
- **Speed and power:** a small cog driven by a large one turns twice as fast. What
  a part costs rises with its speed; a network that asks for more than its sources
  give stops and shows amber. Sources that fight, impossible loops and anything over
  256 rpm jam and show red. Point at a part with **Use** to read its numbers.
- **Workshop:** a saw bench cuts a timber in two every 2 turns, a press flattens hot metal with 3
  blows of one turn each, a mixer finishes a batch in 4 turns. Open **Examples > Workshop**: one
  windmill runs all three, and a lever stops each.
- **Goods:** in Play, a machine that a belt, pipe or pump joins takes what it needs and hands on
  what it makes: grain to flour (millstone), timber to planks, ore to plates, flour and water to
  dough. It waits when something is missing or its output is full; **Use** says which. One with
  nothing joined works for show. Open **Examples > Bakery**. Recipes are in
  `machines/workshop.gd`, stores in `FlowParts.STORES`, and `MachineWorks.worked(id, done)`
  tells when a job is finished.
- **Link** drags a belt between two pulleys in line, up to 10 m. **Adjust** reverses a source and
  steps a sensor through its speeds.
- Saves: decor entries `mech_*` (optional `up`, `inv`, `rpm`); a belt is a link
  `[from, to, "belt"]`. 
- `machines/rotation_parts.gd` has the part table and placement, `machines/rotation_sim.gd`
  solves a network only when something in it changes, and `machines/rotation_view.gd`
  spins everything on the GPU.

### Wind, water and gauges

**Machines > Sources**. Open **Examples > Water mill**.

- **Your own windmill:** put a hub on a wall, then pick **Sail**. Click the hub for another arm
  (up to 8), or a sail to make the arms longer (up to 4 m). Shift+click takes one off. Each
  sail adds 12 power, so 8 match the ready-made windmill.
- **Wind:** normal 5 m above the ground, up to half as strong again at 10 m, and down to a
  quarter behind a wall. It changes speed and power together, in steps of 25%.
- **Water wheels:** liquids stand still, so what counts is where they touch the paddles.

| Liquid at | Small wheel | Large wheel |
|---|---|---|
| The lowest paddles, axle dry (a stream) | 6 rpm, 24 power | 4 rpm, 64 power |
| One side, at axle height or above (a fall) | 12 rpm, 48 power | 8 rpm, 128 power |
| As high on both sides, or none | Still | Still |

  A fall decides which way the wheel turns; **Adjust** reverses one in a stream. Acid works like
  water, lava pushes three quarters as hard.
- **Gauges** sit in a drive train like a shaft. The red on a load gauge means overloaded.
- Saves: `mech_hub` (`sails`: how many on each arm), `mech_water_wheel`, `mech_large_water_wheel`,
  `mech_speed_gauge`, `mech_load_gauge`. Exports add `drive`, the wind or water worked out.
- `machines/natural_power.gd` holds the rules.

### Clockwork

**Machines > Clockwork**. Open **Examples > Clock tower**, which has one of each. Shafts and ropes do
the work here, so most of it needs no signal.

| Part | What it does |
|---|---|
| Treadle plate | Pawn, player or a crate on it turns its shaft 3 times; it turns back when they step off |
| Drop weight | A signal (a tripwire) or Use lets it fall up to 8 m, one turn a metre, at 16 rpm with 64 power. Use stops it. Turn its shaft, either way, to wind it up |
| Tower bell | Rings once a turn |
| Hourglass | Half a turn of its shaft, or Use, turns it over. Sends a signal when the sand has run out |
| Water clock | A float turns its shaft at 4 rpm until the water is out. Pipe water in, or Use |
| Ratchet | Passes rotation one way only |
| Counterweight lever | Takes up to three quarters of the load off a winch, bridge or lift |
| Cam and follower | Sends a signal 1 to 4 times a turn |
| Crank and connecting rod | Pushes blocks you **Attach** out and back, once a turn |
| Pendulum and escapement | Lets one side turn an eighth a beat, however fast the other is driven |
| Flyball governor | Holds its shaft at a set speed or below |
| Pulley block | Leads a winch's rope round a corner. Each halves the load and the speed |
| Sluice gate | Goes on a wall one block thick. Two turns open it and water runs through |

- Where something else turns a drop weight's shaft, it goes along, and adds its power if it falls that way. Old saves
  with a hanging counterweight (`mech_hanging_weight`) load as drop weights that fall 8 m.
- **Adjust** or the settings change times, speeds and distances. Leaving Play puts weights, glasses and
  sluices back as they were.
- Saves: decor `mech_*` with optional `time`, `rise`, `rpm`, `lobes`, `push`, `inv`; ropes over a pulley block
  are links `[winch, block, "rope"]` and `[block, portcullis, "rope"]`. Exports add `reach` to a weight.
- `machines/clockwork.gd` holds the rules, `machines/clock_view.gd` draws what moves. The models are boxes,
  240 triangles at most. `demo/clock_sound.gd` makes the bell, tick and thud.

## Electricity: dynamo, cables, shock floors and turrets

The **Power** tab: Wiring, Supply, Switches and Devices. Open **Examples > Vault** (key 7): a windmill's
dynamo and a battery run shock floors and two turrets, and a lever cuts the power.

| Part | What it does |
|---|---|
| Dynamo | Makes 2 power per rpm of the shaft that turns it, so 24 on a windmill |
| Wire | Half-metre tiles along floors, walls and ceilings. Carries power, or a signal, to what it touches |
| Rune line | The same as wire, drawn as a thin line with rune strokes that glows while it carries something. Joins wire |
| Battery | Stores 300. Fills from spare power, covers a shortage, starts full |
| Mana crystal | Stores 300. Fills from what is left once the batteries are full, starts empty. Gives power only while its signal is on, or always without a link |
| Relay | Passes power. A signal switches it; **Adjust** picks on or off |
| Insulator | Holds a cable up |
| Shock plate | Uses 4. While live, 25 shock damage a second |
| Turret | Uses 4. While live, turns to the player it can see within 9 m and shoots, 10 a hit |

- **Wire:** drag along a surface; it turns one corner and stops at an obstacle. Shift takes
  it up. Tiles that touch are one run, also from a floor up a wall. A lever, button, plate
  or sensor touching a run drives every door, trap, clutch and lamp that touches it. Gates
  and timers join a run only by **Link**, so their inputs and outputs stay clear.
- **Glyph plate** (Switches): a pressure plate whose rune glows while it is on. **Examples > Mana vault**:
  a crank fills a crystal, and the plate looses it on two shock floors. A crystal that keeps its power
  still passes on what a dynamo makes; link the plate to the floors as well to keep them off meanwhile.
- **Link** runs a cable between two parts, up to 10 m. Link the same two again to take it off.
- A network short of power with empty batteries goes dark until it has enough again.
- Point at a part with **Use** to read what its network makes, uses and stores.
- Saves: decor `elec_*` (a tile of wire or rune line, `elec_rune`, has `face`: floor, wall or ceiling), `mech_dynamo`, `trap_shock`, `trap_turret`; a cable is a link
  `[from, to, "cable"]`. The games do not run electricity yet.
- `machines/electric_sim.gd` solves networks only when parts, links or switches change,
  `machines/turret.gd` aims, `machines/electric_view.gd` draws. `machines/wires.gd` turns runs
  of wire into plain links for both sims, `machines/wire_view.gd` draws them.

## Moving structures: winch, drawbridge and lift

**Machines > Moving**. Open **Examples > Castle** (key 9): the bridge and gate shut at night, and two
levers call a lift up the tower.

| Part | What it does |
|---|---|
| Winch | **Link** its rope to a portcullis, up to 10 m. Raises it 1 m a turn; signals no longer move that gate |
| Drawbridge | A 2.5 x 4 m deck, flush with the part's top. Up or down in 3 turns |
| Lift | A 2.5 x 2 m platform, 1.5 m a turn. **Adjust** sets 2 to 10 m; it stops with headroom under a ceiling |

- A **drop weight** (see Clockwork) on their shafts is a counterweight: winches, bridges, lifts, bearings, pistons and
  rods then need half the power, so one hand crank moves a drawbridge. **Ready-made > Counterweight bridge** shows it.
- A shaft turning one way moves them out, the other way back, and they stay where it stops. Put a
  gearshift before them to steer with a signal. **Adjust** (Shift for a lift) swaps the direction.
- Nothing closes on the player or the pawn: a gate, bridge, lift or drop weight waits until they have moved. A lift
  carries the player in Play. The pawn does not plan its way over these bridges or lifts yet.
- Saves: decor `mech_winch`, `mech_bridge`, `mech_lift` (optional `inv`, `rise`); a rope is a link
  `[from, to, "rope"]`. The games do not run them yet.
- `machines/movers.gd` moves them, `machines/mover_view.gd` draws.

### Your own blocks: bearing and piston

A bearing turns whatever blocks you attach to it, a piston slides them. **Examples > Hideout** has all
three uses on one windmill: a floor that turns, a bookcase wall that hides a room, and a drawbridge.

| Part | What it does |
|---|---|
| Bearing | A quarter turn per turn of its shaft. **Adjust** sets 90 or 180 degrees, to either side, or on and on |
| Piston | 1 m per turn. **Adjust** sets 0.5 to 10 m |

- **Attach**: click the bearing or piston, then drag a box over the blocks. Everything in it that joins on
  to the part's face goes along: blocks, walls, pieces and furniture, up to 2,000. Drag again to add more.
  **Shift+click** lets go, and the blocks are part of the building again.
- Attached blocks hold up nothing else, so Attach refuses when part of the building would fall without
  them. Machine parts, torches and lanterns can't ride. To paint, carve or replace a carried block, let go first.
- Moving, copying or deleting the bearing or piston with **Select** takes along what it carries; deleted, it lets go.
- They wait for whoever is in the way, and carry whoever stands on them. Through the building itself they
  pass: leave them room. Doors on them stay shut, and stations on them don't work.
- The pawn and the rooms see them where they last came to rest. A wall that slides shut closes its room.
- Gables and other sloped pieces are solid as boxes here. Blueprint ghosts leave carried blocks out.
- Saves: carried blocks stay in `cells`, `walls`, `pieces` and `decor` at their rest place, and `structures`
  lists which part carries which. A reader that doesn't know it shows a whole building that stands still.
  A bearing keeps `arc` (below 0: the other side), a piston `rise`.
- `core/structure.gd` is what is carried, `machines/moving_load.gd` the same as solid boxes, and
  `demo/attach_tool.gd` the tool. Each moves as one mesh: 1,282 blocks take about 0.02 ms a frame, and nothing at rest.

## Pipes and pumps

**Machines > Pipes**. Open **Examples > Cistern** and press Play: a windmill pumps a well into a
cistern, a lever floods a pit from it, and a hand crank moves grain between two casks.

| Part | What it does |
|---|---|
| Pipe | Joins every pipe, valve, cask or pump beside it, also through one solid block. An open end takes from the pool it is in, or pours out |
| Valve | Open, until a link makes it wait for a signal. Caps a pipe |
| Bucket pump | Turned by a shaft, lifts from what is under it to what is on top. 20 litres a second per rpm. **Adjust** turns it upside down |
| Hose pulley | Hangs a hose in the basin below. Turned one way it drains it into what is on top, the other way it fills it. A gearshift before it floods a room on a signal |
| Carrying belt | Cells in a row turn as one and carry goods, two metres a turn, from a cask behind to one in front, or on to the next belt at a corner. Loads queue when the end is full |
| Cask | Holds 1,000 litres of water, lava, acid, grain or ore. **Adjust** picks what it starts with. Sends a signal while full |

- Everything runs downhill by itself, but never over a bend above its own surface: that
  takes a pump. A pipe holds one kind at a time, and kinds never mix.
- Pools with a pipe in them rise and drain. This happens in Play only: leaving it puts every
  pool and cask back as built. What runs over a rim or onto open ground is lost. The pawn
  still walks by the levels as built.
- Goods only go into casks, not onto the ground.
- `machines/flow_sim.gd` looks at the ends of each line ten times a second, not at its
  pipes, and sleeps when nothing moves. `core/basins.gd` measures the pools once, when Play
  starts. `demo/live_pools.gd` draws them: a new mesh only every half metre of level, a
  shader moves the surface between.
- Anything that holds goods is a row in `FlowParts.STORES`. A belt load is 50 litres of one kind
  (`Conveyors.PARCEL`); 450 moving loads take about 0.1 ms a frame.
- Saves: decor `flow_*` (cask `holds`, valve `inv`) `mech_pump`, `mech_hose` (`inv`) and `mech_conveyor`. The games do not run
  pipes yet: they need the basins in the export.

## Steam

**Machines > Sources**. Open **Examples > Engine house** and press Play: two boilers run a saw bench, the
pump that brings their water and the belt that brings their timber. A third has no pump, and bursts.

| Part | What it does |
|---|---|
| Boiler | Holds 600 litres of water, from a pipe or pump. Stack up to 3: they share their water, and each makes steam for one engine |
| Firebox | Heats the boiler on top of it. Holds 200 litres of timber, from a belt or pipe. Lava under a boiler does the same for nothing |
| Steam engine | Click the side of a boiler. 16 rpm, 256 power. More engines than boilers share the steam: slower and weaker. With a link it runs only while that is on |

- In the editor a boiler runs on what it starts with. In Play an engine uses 5 litres of water and 2.5 litres
  of timber a second, so a boiler lasts two minutes and a firebox 80 seconds. **Adjust** makes either start empty.
- A boiler that runs dry over a fire whistles for 10 seconds, then bursts: 60 fire damage within 2.5 m, unless
  something solid is between. Water in time saves it, and so does a fire that goes out. Leaving Play mends it.
- `machines/steam.gd` has the rules and the numbers. It looks at each stack four times a second.
  `steam_view.gd` and `engine_view.gd` draw it.
- Saves: decor `steam_boiler` and `steam_firebox` (`holds`) and `mech_engine` (`inv`, `rpm`, `power`). The export adds
  `hot` to a boiler over lava. The games do not run pools yet, so there a boiler never runs dry.

## Workers, cranes and crates

Machines driven by people. Open **Examples > Crane yard**: four levers set four workers on a crane going,
and a worker in a treadwheel grinds grain.

| Part | What it does |
|---|---|
| Worker (**Rotation**) | Turns a crank without a break: 16 rpm, 24 power. Click the end of a shaft at crank height (1.25 m) or the floor. Click a treadwheel and they walk in it |
| Crane (**Moving**) | One axle winds the rope, 1 m a turn; the axle across it swings the boom, 30 degrees a turn. **Adjust** sets the boom to 2 to 5 m |
| Crate (**Moving**) | What a crane lifts, carries and stacks |

- **Link** a lever or sensor to a worker and they work only while it is on. Two workers with a lever each, at
  opposite ends of an axle, turn it both ways without a gearshift. **Adjust** reverses a worker, so two can
  add up on a heavy load such as a lift.
- The tongs grab a crate they come down on and let go where it lands. With a link they hold while the signal
  is on; let go in the air, a crate falls.
- A crane waits rather than touch the player or the pawn, or push a crate into a wall. It never lifts anyone.
- Crates go back where you put them when Play starts and ends.
- Saves: decor `mech_worker` (optional `inv`, `left`), `mech_walker`, `mech_crane` (optional `boom`), `mech_crate`.
  They are in the exported `machines` table; a game needs this version of `machines/` to run them.
- `machines/cranes.gd` moves cranes and crates, `machines/crane_view.gd` and `machines/worker_view.gd` draw.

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
- One shared shader material: vertex color times a texture layer picked by the tile in UV
  (the web version's Delta atlas numbers), sampled in world space. Textures toggle =
  flat-color fallback.
- Parkour kit includes square half-metre-grid tiles, landings, decks, walls,
  and corner modules. Adjacent same-material blocks cull internal faces and
  greedily merge coplanar faces; in Play each chunk has a static trimesh collider.
- Small surface props (candle, mug, books, plant) export `pickupable` metadata
  and retain it through saves. Click **Play** to enter the seed-house demo:
  WASD moves, Shift sprints, Space jumps, and E does what the button on screen says:
  open or close a door, work a lever, pick up or drop a nearby prop.
  Every door and open door of the Build tab swings (`demo/play_doors.gd`), away from
  the player and never shut on them; the pawn still walks through shut ones.
  The player is KORI (`demo/kori.gd`), the model Artheria: Delver uses.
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

**Next:** pawn builder; slice 4 walk mode.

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
fields (`wires`, `wired`) pass through unchanged. `rooms` is worked
out on export (type, name, stars, bonus, floor, area, cells, stations). `roofs` is written from the
world's smooth roofs; `terrain` stays in saves and is left out of exports. Readers centre the footprint, ground the lowest point, and turn
`front` toward the street.

`machines` is there when the building has machine parts:

```json
"machines": { "version": 1,
  "parts": [{ "id": 4, "type": "trap_darts", "pos": {}, "yaw": 0, "bounds": {},
              "time": 2, "reach": 6.5 }],
  "links": [[1, 4], [2, 4, "reset"], [7, 8, "belt"]] }
```

- A part is its decor entry plus what the blocks around it decide: `reach` (metres a
  dart, flame, wire, trap head or lift can go), `swing` (radians, blades) and `floor`
  (the colour a hidden part blends into). Coordinates are those of `world`.
- A bearing or piston with blocks has `carry`: `[x, y, z, width, height, depth, "#colour"]` per solid box at
  rest, with a quaternion after it for turned ones. The blocks are in `world` as well, under
  `structures`: a game that moves them leaves those out of the building that stands still.
- Link ports: none = signal, `reset`, `belt`, `cable`, `rope`.
- In Godot, `MachineWorks.load_table(table)` builds and `step` runs it; `harmed` says who
  a trap hurt and how much. What that does to them is up to the game.
- `MachineWorks` says what can be heard: `heard` for single noises, `droned` for those
  that run on. It plays nothing itself.
- Files without `machines` load as before, and readers that don't know it can skip it.
- Torches switched by a link keep that link only in `world.links`.

## Stretching parts

**Edit > Stretch.** Point at a beam, pole, pipe, ladder, floor, wall panel, roof tile or shaft
and drag the lit side; the other side stays. 0.5 to 10 m in steps of 0.25 m, shafts 0.5 m. A
drag is one undo step.

- Refused, with the reason, when it would fall, run into the ground or hit another machine part.
  Long spans lose support as blocks do: wood and iron reach furthest. Shorten one and what
  hung on that end falls. The price goes by length.
- Middle-click copies the length too. Slopes and stairs only get wider.
- `core/stretch.gd` says what stretches and how far; `BuildWorld.stretch(target)` does it and
  returns why not. A selection panel can use the same two.
- Saves: a stretched piece has `"size": [x, y, z]` in its row's extras (item 9). Both games read
  it. A stretched shaft is one part with longer `bounds`, so machine files need nothing new.

## Floors

**Build > Floors**: drag a floor of any size, or click **floor blocks** of 0.5, 1, 2 or 4 m.
Both lie flush with the ground or on a wall top. Blocks snap to a grid of their own size,
fill only what is empty, and carry a floor on when you click its side. Red means part of
it would fall. The thin floor pieces (0.2 m) are there too. `core/floor_drag.gd`.

## Castle: round towers and curved walls

**Build > Castle.** `--scene=towers` shows them.
The example **Fortress** (`--scene=fortress`) has every castle piece in one building: the counterweight on the wall
walk raises the drawbridge, the crank beside it lowers it, and two cranks at the back open and shut the grate.

- **Round tower** 4, 6 or 8 m across: click the ground for a ring with its floor, then the tower
  itself for the next storey. Height sets the storey. Each click is one undo step.
- **Round corner** 2, 3 or 4 m: a quarter round whose two ends meet straight walls flush. R turns it.
- **Round wall door** and **Arrow slit**: click a 3 m round wall to put one in, again to close it.
- A circle is flat panels, 12 or (4 m) 8, each an ordinary piece turned by 30 or 45 degrees, so it can be
  painted, replaced, deleted or stretched one by one. Four of them lie along the grid.
- Floors stay blocks. The panels are 0.66 m thick, the least that hides the floor's stepped edge.
  Upper floors are wood, since stone can't reach the middle of a wide tower.
- Saves: pieces `round4`, `round6`, `round8`, and the same with `Door` or `Slit`. They carry their boxes as ruins do,
  so Artheria: Delver's reader has all it needs (not tried in the game yet); Iron Sparrow leaves them out. The old "Round tower 4m" (`roundTower`, a square box) still loads but has no button.
- `core/round_tower.gd` has the rules, `demo/tower_tool.gd` the tool.

**Grate** (same group) is a lattice of bars, 2 x 2 m at first. **Edit > Stretch** makes it 0.5 to 10 m wide and high, with
more bars rather than wider gaps. For a gate wider than the 2 m portcullis, **Attach** it to a piston: that slides
it sideways, or up and down. It closes a room and stops bodies as a whole. Saves: piece `grate`, with its bars
as `parts` and one solid box as `solids`, as round walls have.

### Buttresses and flying arches

Support is a reach, not a weight: it starts at the ground and every block passes on a little less, so a stone wall
ends at 14.5 m and flat stone 1.5 m out. These two pass on more.

- **Buttress**: click a wall, and it rises from the floor to the height of the click, up to 10 m. It loses nothing on the way up, so
  the wall counts from its top: a 4 m buttress lets a stone wall go on to about 18 m. It works from under its
  foot only, on the ground or on something solid. One that hangs on the wall is no help.
- **Flying arch** 2, 4 or 6 m: click the wall where its top should meet it, or a pier for its foot (R turns it). It loses a
  fifth of what flat building would, and holds what is at its far end and what lies on top. Two that meet make a full arch.
  After about two in a row it needs a pier again.
- Saves: pieces `buttress`, `arch2`, `arch4` and `arch6`, with their boxes as round walls have.
- `core/braces.gd` has the shapes and the numbers, `SupportGraph._across` asks it.

### Dormers, chimneys and spires

In **Build > Castle**, the first two in **Roofs** as well. Material sets the covering.

- **Dormer**: click a slope of 30, 45 or 60 degrees, of a smooth roof or of roof tiles. It takes the slope's pitch and looks down it.
  Its walls are plaster. It needs about 1.6 m of roof above its foot, or it would stick out at the top.
- **Chimney**: click a roof, or anything flat. **Spire**: click a round tower, and it lands on the highest ring, as wide as the tower. Both stretch upwards.
- They are the only pieces a smooth roof carries, and they fall when it goes. A new roof in the same place takes the
  dormers with it and leaves the chimneys that still fit.
- Saves: pieces `dormer30`, `dormer45`, `dormer60`, `chimney`, `spire4`, `spire6` and `spire8`. Their `parts` are boxes, so in
  the games a spire is stepped. `core/rooftops.gd` has the shapes and rules.

## Stairs, ladders and templates

- **Stairs** (Build, Structure) rise 2, 1 or 0.5 m, to add up to any floor height.
  They are drawn as steps and walked as a ramp (`MeshData.ramps`), because a body
  can't step up a riser.
- **Ladders** are 2 or 3 m and stack. Click a wall, or the floor beside one, and the
  ladder leans on it. A floor above needs a 1 x 1 m hole. In Play, walk into a ladder
  to climb; let go and you slide down slowly.
- The pawn takes both. `core/nav_grid.gd` links the floors an upright ladder passes
  where a body fits (`core/ladders.gd`).
- **Templates** are ready-made buildings in the Blueprints tab. They are ordinary
  blueprint files in `assets/templates/`, written by `node tools/gen-templates.mjs`; any
  blueprint file put there shows up in the list. Four-story house: 10 x 8 m, stairs to
  every floor, a ladder to the roof. `--scene=fourstory` opens it. Town house, Tall town house, Blacksmith and
  Watch tower come from `tools/gen-house-templates.gd`: 8 x 8 m (the tower 6 x 6 m), ordinary walls, floors and a smooth roof.

## Blueprints, terrain, smooth roofs

`-- --scene=features` shows all three.
- **Ruins** (Build > Ruins): steps, paving, whole and broken columns, lintel, cornice,
  pilasters, window and door, each made of several plain boxes (`core/ruin_pieces.gd`).
  A saved ruin piece carries its boxes and its solid shape, so a game's reader needs no
  table of its own. `--scene=temple` opens Artheria: Delver's first room, built from them;
  `tools/export_scene.gd` writes it as the game's file.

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
  Paint recolours, Delete removes. A new roof replaces the roof or roof tiles
  under it in one undo step.
- **Exports.** Neither game reads smooth roofs yet, so an export also holds
  each roof as a shell of thatch blocks in its colour. Those cell rows end in
  the shape `"roof"`: opening the file here drops them again, and a game that
  learns to draw `roofs` should skip them. The games stand a building on its
  lowest point, so one with a cellar ends up raised by the cellar's depth.
- New meshes (`core/roof_def.gd`, `core/terrain_mesh.gd`) wind clockwise seen from
  outside, Godot's front face.

## Build budget

The bar at the top right shows how heavy the building is for the games: points against
a cap of 1,000. It turns amber at 80% and red over the cap. It only warns; you can still
build and export. Point at the bar to see what the points went to, or at a tool for what
one of those costs.

| Part | Points |
|---|---|
| Blocks and walls | 1 per box after joining: a plain wall of any size is 1 |
| Each different colour or material | 10 |
| Wall, beam, roof tile and other pieces | 1; stairs, ladders, doors and windows 3 |
| Furniture | 3, plus 1 per 100 triangles of its model |
| Machine parts | 3 per moving or lit mesh: shaft 3, lever 12, drawbridge 39 |
| Smooth roof | 1 per box of the block shell in the export |

- Liquids, weathering and terrain are free, because no game draws them from the file.
- The tavern has about 700 points. The cap and weights are constants in `core/budget.gd`.
- Only changed chunks are counted again after an edit.

## Reacting doorways

Paint a path (Terrain tab) up to a building and a doorway opens where it meets the
wall; paint it through a wall and you get an open way, 2 m wide for a wide path. An
outline shows it while you paint. Erase the path and the wall comes back.

- **X** on an automatic doorway puts the wall back, paint included, and that spot then
  stays plain; X again lets it react. **React** in the View menu turns new ones off.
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
- **Textures** in the View menu turns them off together with the textures.

## Gables, roof kit, openings, flames

- Gable walls complement roof30/roof45 (span 2/4/8 m, thin 0.15 / block
  0.5 m; rise = span/2 * tan(pitch)), plus ridge/hip/valley/eave roof kit
  and door/window frame pieces for carved holes. All are pieces: 15-degree
  rotation, nudge, copy, material swatches; export carries shape/size/tags
  meta, old readers skip unknown def ids.
- Animated 2D flames on hearth/stove (cook segments)/torch/lantern/candle:
  CC0 flipbook by para (OpenGameArt), billboard quads, one shared material,
  64 frames at 24 fps. Credits/license: `assets/flames/CREDITS.md`.
