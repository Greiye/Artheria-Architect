"""Makes the painted textures from Poly Haven scans (polyhaven.com, CC0): smooths them into
brush strokes and draws the seams in again.
- assets/textures/painted.webp: what is built, and grass; a layer per 512 px, in the order
  of `LAYER` in demo/shaders/painted.gdshaderinc
- machines/surfaces.webp: Surfaces.Tile at 256 px, grey; the tiles without a scan come from
  gen-surfaces.mjs
A layer only changes the colour under it: half of each channel leaves it as it is.
Run: python3 tools/gen-painted.py <folder to keep the scans in>, then import the project.
Needs numpy, Pillow and node."""
import json
import os
import subprocess
import sys
import tempfile
import urllib.request
import numpy as np
from PIL import Image

SCANS = sys.argv[1]
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
# Scan and how strong its marks stay.
BUILT = [('weathered_brown_planks', 0.65), ('dark_wooden_planks', 1), ('stone_wall_04', 0.8), ('brick_4', 1),
         ('medieval_wall_01', 0.4), ('thatch_roof_angled', 1), ('marble_01', 1), ('metal_plate_02', 1), ('leafy_grass', 0.8),
         ('roof_slates_02', 1), ('clay_roof_tiles_02', 1)]
PARTS = {1: 'rough_wood', 2: 'metal_plate_02', 3: 'medieval_wall_01', 4: 'rough_linen', 8: 'brown_leather'}


def get(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={'User-Agent': 'texture-fetch/1.0'}), timeout=60).read()


def load(name, size):
    path = f'{SCANS}/{name}_diff.jpg'
    if not os.path.exists(path):
        files = json.loads(get('https://api.polyhaven.com/files/' + name))
        with open(path, 'wb') as f:
            f.write(get(files['Diffuse']['1k']['jpg']['url']))
    return np.asarray(Image.open(path).convert('RGB').resize((size, size), Image.LANCZOS), np.float32) / 255


def box(a, r):
    """Mean over a square r + 1 wide whose first corner is the pixel; wraps, so tiles still tile."""
    for axis in (0, 1):
        c = np.concatenate([a, np.take(a, range(r + 1), axis)], axis).cumsum(axis, dtype=np.float64)
        n = a.shape[axis]
        a = ((np.take(c, range(r + 1, n + r + 1), axis) - np.concatenate(
            [np.zeros_like(np.take(c, [0], axis)), np.take(c, range(n - 1), axis)], axis)) / (r + 2)).astype(np.float32)
    return a


def strokes(a, r):
    """Kuwahara: each pixel takes the calmest of the four squares it is a corner of."""
    mean = box(a, r)
    var = (box(a * a, r) - mean ** 2).sum(-1)
    corners = [(dy, dx) for dy in (0, r) for dx in (0, r)]
    best = np.argmin([np.roll(var, c, (0, 1)) for c in corners], 0)
    return np.take_along_axis(np.array([np.roll(mean, c, (0, 1)) for c in corners]), best[None, ..., None], 0)[0]


def level(a, strength):
    """Even out patches wider than a quarter tile, so the repeat shows less."""
    n = a.shape[0] // 4
    wide = np.roll(box(box(a, n), n), (n, n), (0, 1))
    mean = a.mean((0, 1))
    return np.clip((a - wide * 0.7 - mean * 0.3) * strength + mean, 0, 1)


def built(name, strength):
    a = level(load(name, 512), strength)
    light = a.mean(-1, keepdims=True)
    seam = np.clip(np.roll(box(light, 24), (12, 12), (0, 1)) - box(light, 1) - 0.05, 0, 0.3)
    a = strokes(strokes(a, 7), 4) * (1 - np.clip(seam * 3, 0, 0.35))
    mean = a.mean((0, 1))
    return (1 + (a - mean) * 1.25 / mean) / 2


def part(name):
    a = level(strokes(strokes(load(name, 256), 4), 2), 1).mean(-1, keepdims=True)
    return np.repeat(0.5 + (a - a.mean()) * min(0.11 / a.std(), 3), 3, -1)


def save(tiles, columns, path):
    rows = [np.concatenate(tiles[i:i + columns], 1) for i in range(0, len(tiles), columns)]
    sheet = (np.clip(np.concatenate(rows), 0, 1) * 255 + 0.5).astype(np.uint8)
    Image.fromarray(sheet).save(os.path.join(ROOT, path), quality=88, method=6)
    print(path, os.path.getsize(os.path.join(ROOT, path)), 'bytes')


save([built(*b) for b in BUILT], 1, 'assets/textures/painted.webp')

with tempfile.TemporaryDirectory() as tmp:
    subprocess.run(['node', os.path.join(ROOT, 'tools/gen-surfaces.mjs'), tmp + '/s.png'], check=True, stdout=subprocess.DEVNULL)
    drawn = Image.open(tmp + '/s.png').convert('RGB')
n = drawn.width // 5
tiles = []
for i in range(drawn.height // n * 5):
    x, y = i % 5 * n, i // 5 * n
    tiles.append(part(PARTS[i]) if i in PARTS else np.asarray(
        drawn.crop((x, y, x + n, y + n)).resize((256, 256), Image.NEAREST), np.float32) / 255)
save(tiles, 5, 'machines/surfaces.webp')
