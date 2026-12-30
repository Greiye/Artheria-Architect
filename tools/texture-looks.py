"""Two candidate texture sets from Poly Haven scans (CC0, polyhaven.com): `realistic` as
scanned, `painted` smoothed into flat strokes. python3 texture-looks.py <folder of scans>
writes demo/looks. A scan is <name>_diff.jpg and <name>_nor.jpg, 1k."""
import sys
import numpy as np
from PIL import Image

SRC, OUT = sys.argv[1], 'demo/looks'
# Scan and how strong its marks stay.
LAYERS = [('weathered_brown_planks', 0.65), ('dark_wooden_planks', 1), ('stone_wall_04', 0.8), ('brick_4', 1),
          ('medieval_wall_01', 0.4), ('thatch_roof_angled', 1), ('marble_01', 1), ('metal_plate_02', 1), ('leafy_grass', 0.8)]
PROPS = {1: 'rough_wood', 2: 'metal_plate_02', 3: 'medieval_wall_01', 4: 'rough_linen', 8: 'brown_leather'}


def load(name, kind, size):
    return np.asarray(Image.open(f'{SRC}/{name}_{kind}.jpg').convert('RGB').resize((size, size), Image.LANCZOS), np.float32) / 255


def box(a, r):
    """Mean over a (r+1)-wide square whose first corner is the pixel; wraps, so tiles still tile."""
    for axis in (0, 1):
        c = np.concatenate([a, np.take(a, range(r + 1), axis)], axis).cumsum(axis, dtype=np.float64)
        n = a.shape[axis]
        a = ((np.take(c, range(r + 1, n + r + 1), axis) - np.take(c, range(0, n), axis)) / (r + 1)).astype(np.float32)
    return a


def paint(a, r):
    """Kuwahara: each pixel takes the calmest of the four squares it is a corner of."""
    mean = box(a, r)
    var = (box(a * a, r) - mean ** 2).sum(-1)
    m, v = [], []
    for dy in (0, r):
        for dx in (0, r):
            m.append(np.roll(mean, (dy, dx), (0, 1)))
            v.append(np.roll(var, (dy, dx), (0, 1)))
    best = np.argmin(v, 0)
    return np.take_along_axis(np.array(m), best[None, ..., None], 0)[0]


def level(a, contrast):
    """Even out patches wider than a quarter tile, so the repeat shows less."""
    n = a.shape[0] // 4
    wide = np.roll(box(box(a, n), n), (n, n), (0, 1))
    return np.clip((a - wide * 0.7 + a.mean((0, 1)) * 0.7 - a.mean((0, 1))) * contrast + a.mean((0, 1)), 0, 1)


def save(tiles, name, quality):
    Image.fromarray((np.concatenate(tiles) * 255 + 0.5).astype(np.uint8)).save(f'{OUT}/{name}.webp', quality=quality, method=6)


for look, size, fine in (('realistic', 1024, 512), ('painted', 512, 256)):
    colors, normals, grey = [], [], []
    for name, strength in LAYERS:
        a = level(load(name, 'diff', size), strength)
        if look == 'painted':
            # The strokes swallow thin seams between stones and planks: draw them in again.
            light = a.mean(-1, keepdims=True)
            seam = np.clip(np.roll(box(light, 24), (12, 12), (0, 1)) - box(light, 1) - 0.05, 0, 0.3)
            for r in (7, 4):
                a = paint(a, r)
            a = a * (1 - np.clip(seam * 3, 0, 0.35))
            a = np.clip((a - a.mean((0, 1))) * 1.25 + a.mean((0, 1)), 0, 1)
        else:
            normals.append(0.5 + (load(name, 'nor', size) - 0.5) * [strength, strength, 1])
        colors.append(a)
    save(colors, look, 88)
    print(look, [[round(float(x), 3) for x in c.mean((0, 1))] for c in colors])
    if normals:
        save(normals, look + '_normal', 88)
    old = Image.open('machines/surfaces.png').convert('L')
    for i in range(20):
        if i in PROPS:
            g = load(PROPS[i], 'diff', fine)
            if look == 'painted':
                g = paint(paint(g, 4), 2)
            g = level(g, 1).mean(-1, keepdims=True)
            g = 0.5 + (g - g.mean()) * min(0.11 / g.std(), 3)
        else:
            x, y = i % 5 * 64, i // 5 * 64
            g = np.asarray(old.crop((x, y, x + 64, y + 64)).resize((fine, fine), Image.NEAREST), np.float32)[..., None] / 255
        grey.append(np.repeat(np.clip(g, 0, 1), 3, -1))
    save(grey, look + '_props', 88)
