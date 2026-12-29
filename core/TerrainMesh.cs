// Ground mesh, one tile per 16 m. Triangles wind clockwise seen from above,
// which is Godot's front side. A tile that is level and one colour is two
// triangles, so untouched ground costs next to nothing.
using System;

namespace ArtheriaCreate.Core;

public static class TerrainMesh
{
    public const int TileQuads = 32;

    public static int TilesPerSide(Terrain t) => (t.N - 1 + TileQuads - 1) / TileQuads;

    public static MeshData BuildTile(Terrain t, int ti, int tj)
    {
        int i0 = ti * TileQuads, j0 = tj * TileQuads;
        int i1 = Math.Min(t.N - 1, i0 + TileQuads), j1 = Math.Min(t.N - 1, j0 + TileQuads);
        bool plain = true;
        int first = t.Index(i0, j0);
        for (int j = j0; j <= j1 && plain; j++)
            for (int i = i0; i <= i1 && plain; i++)
                plain = t.H[t.Index(i, j)] == t.H[first] && t.Layer[t.Index(i, j)] == t.Layer[first];

        int stepI = plain ? i1 - i0 : 1, stepJ = plain ? j1 - j0 : 1;
        int ni = (i1 - i0) / stepI + 1, nj = (j1 - j0) / stepJ + 1;
        var m = new MeshData
        {
            Vertices = new float[ni * nj * 3],
            Normals = new float[ni * nj * 3],
            Colors = new float[ni * nj * 3],
            Uvs = new float[ni * nj * 2],
            Indices = new int[(ni - 1) * (nj - 1) * 6],
        };
        float HAt(int i, int j) => t.H[t.Index(Math.Clamp(i, 0, t.N - 1), Math.Clamp(j, 0, t.N - 1))];
        for (int b = 0; b < nj; b++)
            for (int a = 0; a < ni; a++)
            {
                int i = i0 + a * stepI, j = j0 + b * stepJ, v = (b * ni + a) * 3;
                m.Vertices[v] = (float)(t.Ox + i * t.Res);
                m.Vertices[v + 1] = HAt(i, j);
                m.Vertices[v + 2] = (float)(t.Oz + j * t.Res);
                // A plain tile is two big triangles: a slope next door must not tilt its corners.
                double nx = plain ? 0 : HAt(i - 1, j) - HAt(i + 1, j), nz = plain ? 0 : HAt(i, j - 1) - HAt(i, j + 1);
                double ny = 2 * t.Res, len = Math.Sqrt(nx * nx + ny * ny + nz * nz);
                m.Normals[v] = (float)(nx / len);
                m.Normals[v + 1] = (float)(ny / len);
                m.Normals[v + 2] = (float)(nz / len);
                BuilderCatalog.TryParseHex(Terrain.Layers[t.Layer[t.Index(i, j)]].Color,
                    out double r, out double g, out double bl);
                m.Colors[v] = (float)r; m.Colors[v + 1] = (float)g; m.Colors[v + 2] = (float)bl;
            }
        int k = 0;
        for (int b = 0; b + 1 < nj; b++)
            for (int a = 0; a + 1 < ni; a++)
            {
                int p = b * ni + a, q = p + 1, r = p + ni, s = r + 1;
                foreach (int id in new[] { p, q, r, q, s, r }) m.Indices[k++] = id;
            }
        return m;
    }
}
