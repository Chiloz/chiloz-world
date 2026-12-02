"""JOKACHI TOWER - procedural texture generation (numpy + Pillow + scipy).
Outputs tileable / atlas textures into <package>/textures. All sizes are powers of two (WebGL1-safe).
"""
import os, sys, math
import numpy as np
from PIL import Image
from scipy import ndimage

OUT = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/JOKACHI_TOWER_ASSET/textures'
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(2026)

def noise(size, cells, seed=0, octaves=3):
    r = np.random.default_rng(seed)
    acc = np.zeros((size, size)); amp = 1.0; tot = 0
    for o in range(octaves):
        c = cells * (2 ** o)
        g = r.random((c, c))
        g = np.tile(g, (3, 3))                      # wrap for tileability
        z = ndimage.zoom(g, size / c, order=3)
        z = z[size:2 * size, size:2 * size]
        acc += z * amp; tot += amp; amp *= 0.5
    return acc / tot

def save_jpg(arr, name, q=88):
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).save(os.path.join(OUT, name), quality=q, optimize=True)

def save_png(arr, name):
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).save(os.path.join(OUT, name), optimize=True)

def hex_field(S):
    """Flat-top hex lattice over a (3r x sqrt3 r) rectangle mapped to SxS px, r=1.
    Returns (edge_dist, cell_id) where edge_dist is distance to nearest hex edge (world units, r=1)."""
    xs = (np.arange(S) + 0.5) / S * 3.0
    ys = (np.arange(S) + 0.5) / S * math.sqrt(3)
    X, Y = np.meshgrid(xs, ys)
    cs = []
    for i in range(-2, 5):
        for j in range(-2, 4):
            cx = 1.5 * i; cy = math.sqrt(3) * (j + 0.5 * (i % 2))
            cs.append((cx, cy, (i % 3) * 7 + (j % 2) * 3 + (i % 2)))
    d = np.stack([np.hypot(X - c[0], Y - c[1]) for c in cs])
    idx = np.argsort(d, axis=0)
    d1 = np.take_along_axis(d, idx[:1], 0)[0]; d2 = np.take_along_axis(d, idx[1:2], 0)[0]
    ids = np.array([c[2] for c in cs])[idx[0]]
    return (d2 - d1) / 2.0, ids

def hex_textures(S=512):
    e, ids = hex_field(S)
    w = 0.06
    line = np.clip(1 - e / w, 0, 1) ** 1.5                      # gold line mask
    inner = np.clip(e / 0.30, 0, 1)                             # cell recess gradient
    tone = 0.85 + 0.15 * (ids % 4) / 3.0
    # dark titanium cells + champagne-gold lattice
    base = np.zeros((S, S, 3))
    cell = np.array([20, 32, 52])[None, None, :] * (tone[..., None] * (0.6 + 0.4 * inner[..., None]))
    gold = np.array([226, 184, 112])[None, None, :]
    base = cell * (1 - line[..., None]) + gold * line[..., None]
    n = noise(S, 8, 5)[..., None]
    base *= (0.94 + 0.12 * n)
    save_jpg(base, 'JT_Hex_Screen_BaseColor.jpg')
    # normal map from height (lattice raised, cells recessed)
    h = np.clip(e / 0.12, 0, 1)
    gx = ndimage.sobel(h, axis=1, mode='wrap'); gy = ndimage.sobel(h, axis=0, mode='wrap')
    s = 2.2
    nx, ny, nz = -gx * s, gy * s, np.ones_like(h)
    L = np.sqrt(nx ** 2 + ny ** 2 + nz ** 2)
    nm = np.stack([nx / L, ny / L, nz / L], -1) * 0.5 + 0.5
    save_png(nm * 255, 'JT_Hex_Screen_Normal.png')
    # emissive (subtle gold glow on the lattice)
    em = gold * line[..., None] * 0.55
    save_jpg(em, 'JT_Hex_Screen_Emissive.jpg')
    # light ceiling variant
    cell2 = np.array([236, 240, 246])[None, None, :] * (0.92 + 0.08 * inner[..., None]) * (0.97 + 0.03 * (ids % 3)[..., None] / 2)
    line2 = np.clip(1 - e / 0.035, 0, 1)[..., None]
    base2 = cell2 * (1 - line2) + np.array([205, 170, 110])[None, None, :] * line2
    save_jpg(base2, 'JT_Ceiling_Hex_BaseColor.jpg')

def stone(S, base_rgb, vein_rgb, grout_rgb, name, tiles=2, seed=1, vein_amt=0.35):
    n1 = noise(S, 4, seed, 4)
    n2 = noise(S, 3, seed + 10, 3)
    X, Y = np.meshgrid(np.linspace(0, 2 * np.pi, S), np.linspace(0, 2 * np.pi, S))
    v = np.abs(np.sin(3 * X + 6 * n2 + 2 * np.sin(2 * Y + 4 * n1)))
    vein = np.clip(1 - v / 0.12, 0, 1) ** 2 * vein_amt
    img = np.array(base_rgb)[None, None, :] * (0.93 + 0.14 * n1[..., None])
    img = img * (1 - vein[..., None]) + np.array(vein_rgb)[None, None, :] * vein[..., None]
    t = S // tiles
    # per-tile tone variation
    for i in range(tiles):
        for j in range(tiles):
            img[i * t:(i + 1) * t, j * t:(j + 1) * t] *= 0.96 + 0.08 * rng.random()
    g = 3
    for k in range(tiles):
        img[k * t - g // 2: k * t + g // 2 + 1, :] = grout_rgb
        img[:, k * t - g // 2: k * t + g // 2 + 1] = grout_rgb
    img[:g // 2 + 1, :] = grout_rgb; img[:, :g // 2 + 1] = grout_rgb
    img[-g // 2:, :] = grout_rgb; img[:, -g // 2:] = grout_rgb
    save_jpg(img, name)

def glass_atlas(W=512, H=256):
    """4 pane variants across U: dark / dim blue / warm lit / bright lit. Base colour + emissive."""
    base = np.zeros((H, W, 3)); em = np.zeros((H, W, 3))
    pw = W // 4
    yy = np.linspace(0, 1, H)[:, None]
    for k in range(4):
        sky = np.array([40, 110, 230]) * (1 - yy) + np.array([4, 24, 110]) * yy       # reflection gradient
        sky = np.broadcast_to(sky[:, None, :] if sky.ndim == 2 else sky, (H, pw, 3)).copy() if False else None
        top = np.array([46, 120, 235], float); bot = np.array([4, 22, 105], float)
        col = top[None, None, :] * (1 - yy[..., None]) + bot[None, None, :] * yy[..., None]
        col = np.broadcast_to(col, (H, pw, 3)).copy()
        # mullion shadow edges
        col[:, :3] *= 0.55; col[:, -3:] *= 0.55; col[:3] *= 0.7
        e = np.zeros((H, pw, 3))
        if k == 2:   e[:] = np.array([255, 190, 90]) * 0.55 * (0.7 + 0.3 * yy[..., None])
        if k == 3:   e[:] = np.array([255, 235, 190]) * 0.50
        if k == 1:   e[:] = np.array([30, 70, 160]) * 0.25
        e[:, :3] = 0; e[:, -3:] = 0
        base[:, k * pw:(k + 1) * pw] = col; em[:, k * pw:(k + 1) * pw] = e
    save_jpg(base, 'JT_Glass_Atlas_BaseColor.jpg'); save_jpg(em, 'JT_Glass_Atlas_Emissive.jpg')

if __name__ == '__main__':
    hex_textures(512)
    stone(512, (222, 216, 202), (150, 150, 160), (184, 160, 112), 'JT_Stone_Ivory_BaseColor.jpg', seed=3)
    stone(512, (38, 50, 70), (90, 110, 140), (176, 148, 92), 'JT_Stone_Graphite_BaseColor.jpg', seed=7, vein_amt=0.25)
    glass_atlas()
    for f in sorted(os.listdir(OUT)):
        print(f, os.path.getsize(os.path.join(OUT, f)) // 1024, 'KB')
