# Furniture models

- `dungeon/`: KayKit Dungeon Remastered 1.0 by Kay Lousberg, CC0,
  https://kaykit.itch.io. One shared texture, `atlas.png`.
- `tavern/`, `cave/`: generated for this project in Greiye/BuildingModule
  (`tools/gen-tavern-assets.mjs`, `tools/gen-cave-assets.mjs`).
- `furniture/`: generated here by `tools/gen-furniture.mjs`.
- `plants/`, `stations/`, `props/`: generated here by `tools/gen-kits.mjs`.

After adding or changing a model run `node tools/gen-prop-table.mjs`; the
tests fail while `core/prop_models.gd` does not match the files.
