// Builder catalog data for slice 2: decor, stamps, Delta atlas tiles.
// Ported from the JS core (core/catalog.js + adapters/three/deltaAtlas.js at
// repo root, hiatus). Pure C#, no Godot types.
using System;
using System.Collections.Generic;

namespace ArtheriaCreate.Core;

// Station/OpenSegments/Approach: furniture-station data (see Stations.cs).
// OpenSegments are Dawnwalker segments (day 0-7, night 8-15); Approach is
// the stand-here offset in metres in front (0 = footprint depth/2 + 0.5).
// Model is a key of PropModels (a GLB under assets/props); Color tints the
// stand-in box if the file is missing. Flat pieces can be walked over.
// Solids replaces the model's bounding box where a body fits inside it.
public sealed record DecorDef(string Name, string Rule, int FpW, int FpD,
    double H, int Price, string Color,
    string? Station = null, int[]? OpenSegments = null, double Approach = 0,
    bool Pickupable = false,
    string? Model = null, double Scale = 1, string Group = "House",
    bool Flat = false, LocalBox[]? Solids = null);

public sealed record StampDef(string Name, int Sx, int Sy, int Sz,
    Func<int, int, int, bool>? Filter = null, string Group = "blocks");

public static class BuilderCatalog
{
    // Floor/wall/ceiling/surface decor from JS DECOR (electrical omitted:
    // Power tab is slice 3).
    public static readonly IReadOnlyDictionary<string, DecorDef> Decor =
        new Dictionary<string, DecorDef>
    {
        ["table"]     = new("Dining table", "floor", 2, 2, 0.78, 40, "#8a6238",
            Station: "eat", OpenSegments: new[] { 1, 7 }, Model: "furniture/table"),
        ["chair"]     = new("Chair", "floor", 1, 1, 0.95, 20, "#7a5630", Model: "furniture/chair"),
        ["bed"]       = new("Bed", "floor", 2, 4, 0.6, 90, "#7a4a5a",
            Station: "sleep", OpenSegments: new[] { 8, 9, 10, 11, 12, 13, 14, 15 }, Model: "furniture/bed"),
        ["chest"]     = new("Chest", "floor", 2, 1, 0.5, 35, "#6f4a2c", Model: "furniture/chest"),
        ["barrel"]    = new("Barrel", "floor", 1, 1, 0.9, 15, "#8a6a4a", Model: "furniture/barrel"),
        ["bookshelf"] = new("Bookshelf", "floor", 2, 1, 1.9, 60, "#5d4028", Model: "furniture/bookshelf"),
        ["rug"]       = new("Rug", "floor", 4, 3, 0.02, 30, "#8a3a3a", Model: "furniture/rug", Flat: true),
        ["hearth"]    = new("Hearth", "floor", 2, 2, 1.0, 80, "#6a6a6a", Model: "furniture/hearth"),
        ["stove"]     = new("Stove", "floor", 2, 2, 1.0, 85, "#4a4a52",
            Station: "cook", OpenSegments: new[] { 0, 1, 6, 7 }, Model: "furniture/stove"),
        ["storageShelf"] = new("Storage shelf", "floor", 2, 1, 1.9, 55, "#6b4e2e",
            Station: "storage", OpenSegments: new[] { 0, 1, 2, 3, 4, 5, 6, 7 }, Model: "furniture/storageShelf"),
        ["workbench"] = new("Workbench", "floor", 3, 2, 0.9, 50, "#7d5c36", Model: "furniture/workbench"),
        ["fern"]      = new("Potted fern", "floor", 1, 1, 0.9, 15, "#3f7a3a", Model: "furniture/fern"),
        ["torch"]     = new("Torch", "wall", 1, 1, 0.5, 5, "#c98a3a", Model: "furniture/torch"),
        ["banner"]    = new("Banner", "wall", 1, 1, 1.4, 25, "#8a2f3a", Model: "furniture/banner"),
        ["painting"]  = new("Painting", "wall", 1, 1, 0.6, 45, "#4a5a7a", Model: "furniture/painting"),
        ["lantern"]   = new("Lantern", "ceiling", 1, 1, 0.55, 20, "#c9a44a", Model: "furniture/lantern"),
        ["candle"]    = new("Candle", "surface", 1, 1, 0.2, 3, "#e8dcc0", Pickupable: true, Model: "furniture/candle"),
        ["mug"]       = new("Mug", "surface", 1, 1, 0.12, 2, "#9a5a3a", Pickupable: true, Model: "furniture/mug"),
        ["books"]     = new("Books", "surface", 1, 1, 0.15, 6, "#5a4a7a", Pickupable: true, Model: "furniture/books"),
        ["pot"]       = new("Small plant", "surface", 1, 1, 0.3, 5, "#4a7a44", Pickupable: true, Model: "furniture/pot"),
        ["wallshelf"]  = new("Wall shelf", "wall", 1, 1, 0.1, 20, "#7a5232", Model: "furniture/wallshelf"),
        ["chandelier"] = new("Chandelier", "ceiling", 2, 2, 0.7, 70, "#3d4047", Model: "furniture/chandelier"),
        // Work stations: open through the working day (segments 2-5).
        ["forge"]       = new("Forge and anvil", "floor", 4, 3, 2.2, 160, "#6a6a6a",
            Station: "blacksmith", OpenSegments: new[] { 2, 3, 4, 5 },
            Model: "furniture/forge", Group: "Work"),
        ["doctorTable"] = new("Doctor's cot", "floor", 2, 4, 1.75, 120, "#e3dac6",
            Station: "doctor", OpenSegments: new[] { 2, 3, 4, 5 },
            Model: "furniture/doctorTable", Group: "Work"),
        // Kits from the web version, same ids and sizes, so its saves load here.
        // Dungeon: KayKit Dungeon Remastered 1.0 (CC0), drawn at half size.
        ["propChest"] = new("Dungeon chest", "floor", 2, 2, 0.65, 60, "#7a5232",
            Model: "dungeon/kaykit-chest", Group: "Dungeon", Scale: 0.5),
        ["propBarrel"] = new("Dungeon barrel", "floor", 1, 1, 0.51, 15, "#7a5232",
            Model: "dungeon/kaykit-barrel_small", Group: "Dungeon", Scale: 0.5),
        ["propCrate"] = new("Dungeon crate", "floor", 2, 2, 0.75, 20, "#7a5232",
            Model: "dungeon/kaykit-box_large", Group: "Dungeon", Scale: 0.5),
        ["propTrunk"] = new("Dungeon trunk", "floor", 1, 1, 0.36, 25, "#7a5232",
            Model: "dungeon/kaykit-trunk_medium_B", Group: "Dungeon", Scale: 0.5),
        ["propTableLong"] = new("Long table", "floor", 2, 4, 0.5, 50, "#7a5232",
            Station: "eat", OpenSegments: new[] { 1, 7 },
            Model: "dungeon/kaykit-table_long", Group: "Dungeon", Scale: 0.5),
        ["propChair"] = new("Dungeon chair", "floor", 1, 1, 0.61, 20, "#7a5232",
            Model: "dungeon/kaykit-chair", Group: "Dungeon", Scale: 0.5),
        ["propShelf"] = new("Dungeon shelf", "wall", 2, 1, 0.23, 30, "#7a5232",
            Model: "dungeon/kaykit-shelf_large", Group: "Dungeon", Scale: 0.5),
        ["propBed"] = new("Dungeon bed", "floor", 3, 4, 0.85, 90, "#7a5232",
            Station: "sleep", OpenSegments: new[] { 8, 9, 10, 11, 12, 13, 14, 15 },
            Model: "dungeon/kaykit-bed_decorated", Group: "Dungeon", Scale: 0.5),
        ["propKeg"] = new("Dungeon keg", "floor", 2, 2, 1.03, 35, "#7a5232",
            Model: "dungeon/kaykit-keg", Group: "Dungeon", Scale: 0.5),
        ["propCoinStack"] = new("Coin stack", "floor", 2, 2, 0.58, 200, "#7a5232",
            Model: "dungeon/kaykit-coin_stack_large", Group: "Dungeon", Scale: 0.5),
        ["propStool"] = new("Dungeon stool", "floor", 1, 1, 0.25, 10, "#7a5232",
            Model: "dungeon/kaykit-stool", Group: "Dungeon", Scale: 0.5),
        ["propCandles"] = new("Triple candles", "floor", 1, 1, 0.44, 8, "#7a5232",
            Model: "dungeon/kaykit-candle_triple", Group: "Dungeon", Scale: 0.5),
        // Tavern and cave: this project's own generated kits.
        ["tavernRoundTable"] = new("Round table", "floor", 3, 3, 0.92, 40, "#7d5a34",
            Station: "eat", OpenSegments: new[] { 1, 7 },
            Model: "tavern/tavern-round-table", Group: "Tavern"),
        ["tavernLongTable"] = new("Long table", "floor", 5, 2, 0.93, 55, "#7d5a34",
            Station: "eat", OpenSegments: new[] { 1, 7 },
            Model: "tavern/tavern-long-table", Group: "Tavern"),
        ["tavernBench"] = new("Bench", "floor", 4, 1, 0.51, 25, "#7d5a34",
            Model: "tavern/tavern-bench", Group: "Tavern"),
        ["tavernStool"] = new("Stool", "floor", 1, 1, 0.53, 12, "#7d5a34",
            Model: "tavern/tavern-stool", Group: "Tavern"),
        ["tavernBarCounter"] = new("Curved bar counter", "floor", 9, 4, 1.42, 220, "#7d5a34",
            Model: "tavern/tavern-bar-counter", Group: "Tavern"),
        ["tavernBarrelShelf"] = new("Barrel shelf", "floor", 6, 2, 2.21, 180, "#7d5a34",
            Model: "tavern/tavern-barrel-shelf", Group: "Tavern"),
        ["tavernBarrel"] = new("Barrel", "floor", 2, 2, 0.87, 30, "#7d5a34",
            Model: "tavern/tavern-barrel", Group: "Tavern"),
        ["tavernBarrelStack"] = new("Barrel stack", "floor", 4, 3, 1.67, 90, "#7d5a34",
            Model: "tavern/tavern-barrel-stack", Group: "Tavern"),
        ["tavernCauldron"] = new("Cauldron", "floor", 3, 3, 1.53, 140, "#7d5a34",
            Station: "cook", OpenSegments: new[] { 0, 1, 6, 7 },
            Model: "tavern/tavern-cauldron", Group: "Tavern"),
        ["tavernFireplace"] = new("Fireplace", "floor", 5, 3, 2.79, 260, "#7d5a34",
            Model: "tavern/tavern-fireplace", Group: "Tavern"),
        ["tavernDragonHead"] = new("Dragon-head fireplace", "floor", 6, 5, 3.43, 600, "#7d5a34",
            Model: "tavern/tavern-dragon-head", Group: "Tavern"),
        ["tavernRailing"] = new("Balcony railing", "floor", 6, 1, 1.26, 70, "#7d5a34",
            Model: "tavern/tavern-railing", Group: "Tavern"),
        ["tavernStairs"] = new("Tavern stairs", "floor", 4, 6, 2.68, 160, "#7d5a34",
            Model: "tavern/tavern-stairs", Group: "Tavern",
            Solids: StairBoxes()),
        ["tavernNoticeBoard"] = new("Notice board", "floor", 4, 1, 2.09, 45, "#7d5a34",
            Model: "tavern/tavern-notice-board", Group: "Tavern"),
        ["tavernLantern"] = new("Lantern post", "floor", 2, 2, 2.24, 35, "#7d5a34",
            Model: "tavern/tavern-lantern", Group: "Tavern"),
        ["tavernTabletopSet"] = new("Mugs + plates", "floor", 2, 2, 0.35, 10, "#7d5a34",
            Model: "tavern/tavern-tabletop-set", Group: "Tavern", Flat: true),
        ["tavernPlankFloor"] = new("Wood plank floor", "floor", 8, 8, 0.1, 30, "#7d5a34",
            Model: "tavern/tavern-plank-floor", Group: "Tavern", Flat: true),
        ["tavernStoneFloor"] = new("Stone tile floor", "floor", 8, 8, 0.1, 35, "#7d5a34",
            Model: "tavern/tavern-stone-floor", Group: "Tavern", Flat: true),
        ["caveFacade"] = new("Cave facade", "floor", 19, 5, 5.0, 300, "#527a3e",
            Model: "cave/cave-facade", Group: "Cave",
            Solids: new LocalBox[] { new(new(-4.75, 0, -1.1), new(-2.2, 5.6, 1.1)), new(new(2.2, 0, -1.1), new(4.75, 5.6, 1.1)), new(new(-2.2, 4, -1.1), new(2.2, 5.6, 1.1)) }),
        ["caveTunnel"] = new("Cave tunnel", "floor", 9, 14, 4.6, 200, "#527a3e",
            Model: "cave/cave-tunnel", Group: "Cave",
            Solids: new LocalBox[] { new(new(-2.3, 0, -3.5), new(-2, 4.8, 3.5)), new(new(2, 0, -3.5), new(2.3, 4.8, 3.5)), new(new(-2, 0, -3.5), new(2, 4.8, -3.3)), new(new(-2, 4, -3.5), new(2, 4.8, 3.5)) }),
        ["caveVines"] = new("Vine curtain", "floor", 17, 1, 5.5, 60, "#527a3e",
            Model: "cave/vine-curtain", Group: "Cave", Flat: true),
        ["fernCluster"] = new("Fern cluster", "floor", 4, 4, 0.95, 20, "#527a3e",
            Model: "cave/fern-cluster", Group: "Cave"),
        ["mossBoulder"] = new("Moss boulder", "floor", 3, 2, 0.85, 30, "#527a3e",
            Model: "cave/moss-boulder", Group: "Cave"),
    };

    // The six treads of the tavern stairs model, so they can be climbed.
    private static LocalBox[] StairBoxes()
    {
        var steps = new LocalBox[6];
        for (int i = 0; i < 6; i++)
            steps[i] = new(new(-0.75, 0, 0.83 - i * 0.42), new(0.75, 0.25 + i * 0.25, 1.27 - i * 0.42));
        return steps;
    }

    // Cell stamps from JS STAMPS + PARKOUR_STAMPS (sizes in 0.5 m cells).
    public static readonly IReadOnlyDictionary<string, StampDef> Stamps =
        new Dictionary<string, StampDef>
    {
        ["b05"]    = new("Block 0.5", 1, 1, 1),
        ["b1"]     = new("Block 1", 2, 2, 2),
        ["b2"]     = new("Block 2", 4, 4, 4),
        ["slab"]   = new("Floor 2x2", 4, 1, 4),
        ["wallStamp"] = new("Wall 2x3", 4, 6, 1),
        ["pillar"] = new("Pillar 3m", 1, 6, 1),
        ["beamStamp"] = new("Beam 2m", 4, 1, 1),
        ["stairsStamp"] = new("Stairs", 4, 4, 4, (x, y, z) => y <= z),
        ["roofStamp"] = new("Roof slope", 4, 4, 4, (x, y, z) => y == z || y == z - 1),
        ["lowWall"]     = new("Low wall 1m", 4, 2, 1, Group: "parkour"),
        ["vaultBox"]    = new("Vault box", 4, 2, 2, Group: "parkour"),
        ["midWall"]     = new("Wall 2m", 4, 4, 1, Group: "parkour"),
        ["highWall"]    = new("High wall 4m", 4, 8, 1, Group: "parkour"),
        ["ledgeWall"]   = new("Ledge wall 6m", 6, 12, 2,
            (x, y, z) => z == 0 || (y != 6 && y != 9), "parkour"),
        ["runWall"]     = new("Run wall 6m", 12, 6, 1, Group: "parkour"),
        ["slideGate"]   = new("Slide gate", 6, 4, 1,
            (x, y, z) => y >= 2 || x == 0 || x == 5, "parkour"),
        ["vaultWindow"] = new("Vault window", 6, 7, 1,
            (x, y, z) => y < 2 || y > 4 || x < 2 || x > 3, "parkour"),
        ["post"]        = new("Post 1m", 1, 2, 1, Group: "parkour"),
        // Square 0.5 m-cell modules share edges exactly. MeshBuilder culls
        // buried faces and greedily merges coplanar faces across modules.
        ["moduleTile"] = new("Module tile 1x1", 2, 1, 2, Group: "parkour"),
        ["moduleLanding"] = new("Module landing 2x2", 4, 1, 4, Group: "parkour"),
        ["moduleDeck"] = new("Module deck 4x4", 8, 1, 8, Group: "parkour"),
        ["moduleWall"] = new("Module wall 2x2", 4, 4, 1, Group: "parkour"),
        ["moduleCorner"] = new("Module corner 2x2", 4, 1, 4,
            (x, y, z) => x < 2 || z < 2, "parkour"),
    };

    // Delta atlas: 8x8 tiles of 64px, same order/luminance as deltaAtlas.js.
    public static readonly string[] Tiles =
    {
        "stone_block", "cracked_stone", "cave_rock", "cobble_floor", "wood_planks", "wood_dark", "bark", "dirt",
        "moss_ground", "grass", "plaster", "roof_tile", "brick", "metal_grate", "rust_metal", "iron_plate",
        "gold", "rune_stone", "emissive_cyan", "emissive_amber", "emissive_red", "cloth_red", "canvas", "sand",
        "snow", "water_teal", "lava", "bone", "leather", "thatch", "stone_dark", "marble",
    };

    public static readonly double[] TileLum =
    {
        0.401, 0.352, 0.259, 0.321, 0.337, 0.229, 0.249, 0.288,
        0.338, 0.428, 0.614, 0.352, 0.332, 0.319, 0.318, 0.414,
        0.530, 0.323, 0.270, 0.264, 0.174, 0.244, 0.580, 0.673,
        0.863, 0.369, 0.301, 0.744, 0.295, 0.483, 0.239, 0.779,
    };

    private static readonly Dictionary<string, string> LookTile = new()
    {
        ["planks"] = "wood_planks", ["blocks"] = "stone_block", ["brick"] = "brick",
        ["plain"] = "plaster", ["straw"] = "thatch", ["marble"] = "marble",
        ["metal"] = "iron_plate",
    };

    public static int TileIndex(string name)
    {
        int i = Array.IndexOf(Tiles, name);
        return i < 0 ? 0 : i;
    }

    public static int TileForMaterial(string mat) =>
        Catalog.Materials.TryGetValue(mat, out var d) && LookTile.TryGetValue(d.Look, out var t)
            ? TileIndex(t) : 0;

    /// <summary>Tile for a flat hex colour, by hue family (port of tileForColor).</summary>
    public static int TileForColor(string css)
    {
        if (!TryParseHex(css, out double r, out double g, out double b))
            return TileIndex("stone_block");
        double lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
        double sat = Math.Max(r, Math.Max(g, b)) - Math.Min(r, Math.Min(g, b));
        string tile;
        if (sat > 0.35 && (lum > 0.62 || (r > 0.93 && g < 0.5)))
            tile = g > r ? "emissive_cyan" : "emissive_amber";
        else if (g > r * 1.25 && g > b * 1.25) tile = lum > 0.3 ? "grass" : "moss_ground";
        else if (b > r * 1.3 && b > g * 1.15) tile = "water_teal";
        else if (r > b * 1.6 && g > r * 0.72 && lum > 0.45) tile = "gold";
        else if (r > g * 2.2 && r > b * 1.7) tile = "cloth_red";
        else if (r > b * 1.45 && r >= g) tile = lum < 0.22 ? "wood_dark" : "wood_planks";
        else if (lum < 0.14) tile = "cave_rock";
        else if (lum < 0.24) tile = "stone_dark";
        else if (lum > 0.72) tile = "marble";
        else tile = "stone_block";
        return TileIndex(tile);
    }

    public static bool TryParseHex(string? css, out double r, out double g, out double b)
    {
        r = g = b = 0;
        if (css is null) return false;
        css = css.TrimStart('#');
        if (css.Length != 6 || !int.TryParse(css,
                System.Globalization.NumberStyles.HexNumber, null, out int n))
            return false;
        r = ((n >> 16) & 255) / 255.0;
        g = ((n >> 8) & 255) / 255.0;
        b = (n & 255) / 255.0;
        return true;
    }
}
