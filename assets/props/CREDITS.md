# Furniture models

- `dungeon/`: KayKit Dungeon Remastered 1.0 by Kay Lousberg, CC0,
  https://kaykit.itch.io. One shared texture, `atlas.png`.
- `ruin/`, `town/`, `training/`: our own, made by `tools/gen-primitive-kits.mjs`.
- `furniture/smallCabinet`: KayKit Furniture Bits by Kay Lousberg, CC0.
- `tavern/`, `cave/`: generated for this project in Greiye/BuildingModule
  (`tools/gen-tavern-assets.mjs`, `tools/gen-cave-assets.mjs`).
- `furniture/`: generated here by `tools/gen-furniture.mjs`.
- `armory/`, `market/`, `smithy/`, `temple/`, `water/`, `salt/`: our own models in `tools/marmor/`, put together by
  `tools/gen-marmor-props.mjs`. That runs Marmor (https://github.com/AndreaDev3D/Marmor,
  GPL-3.0) as a tool; only its output is here, none of its code.
- `plants/`, `stations/`, `props/`: generated here by `tools/gen-kits.mjs`.

After adding or changing a model run `node tools/gen-prop-table.mjs`; the
tests fail while `core/prop_models.gd` does not match the files.
