import numpy as np, trimesh, json, pygltflib
from scipy.ndimage import zoom, gaussian_filter, map_coordinates
from scipy.spatial import cKDTree

SEED = 7
rng = np.random.default_rng(SEED)
N = 300
EXT = 11.0
xs = np.linspace(-EXT, EXT, N)
X, Z = np.meshgrid(xs, xs)
CELL = xs[1] - xs[0]


def sstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def vnoise(cell, seed):
    k = int(2 * EXT / cell) + 3
    g = np.random.default_rng(seed).random((k, k))
    z = zoom(g, cell / CELL, order=3)[:N, :N]
    return (z - z.min()) / (z.max() - z.min())


def ridged(cell, seed):
    return 1 - np.abs(2 * vnoise(cell, seed) - 1)


# ---------- island silhouette ----------
theta = np.arctan2(Z, X)
R = 9.3 + 0.7 * np.sin(3 * theta + 1) + 0.5 * np.sin(5 * theta + 2) + 0.3 * np.sin(9 * theta)
r = np.hypot(X, Z)
M = sstep(R, R - 1.4, r)

# ---------- peaks (domain-warped, cusped) ----------
WX = X + 2.0 * (vnoise(3.0, 11) - .5)
WZ = Z + 2.0 * (vnoise(3.0, 12) - .5)


def g(cx, cz, h, sx, sz, p=1.9):
    d = np.sqrt(((WX - cx) / sx) ** 2 + ((WZ - cz) / sz) ** 2)
    return h * np.exp(-p * d)


mountain = (g(0, -1.4, 10.0, 3.0, 3.2) + g(-4.4, -0.4, 6.8, 2.4, 2.6) + g(4.7, -0.8, 6.2, 2.4, 2.6)
            + g(-1.8, -3.4, 5.5, 2.2, 2.0) + g(2.2, -3.0, 4.5, 2.0, 2.0) + g(0, 0.4, 2.6, 6.5, 5.0, 1.0))
crag = (1.0 * ridged(2.4, 1) + 0.6 * ridged(1.2, 2) + 0.3 * ridged(0.6, 3)) * (mountain / 10) ** 0.8 * 3.0
h = 0.8 + mountain + crag

# ---------- angular rock facets (worley planes) ----------
K = 1100
pts = rng.uniform(-EXT, EXT, (K, 2))
_, ci = cKDTree(pts).query(np.c_[X.ravel(), Z.ravel()])
ci = ci.reshape(N, N)
sl = rng.normal(0, 0.35, (K, 2)); off = rng.normal(0, 0.12, K)
fac = sl[ci, 0] * (X - pts[ci, 0]) + sl[ci, 1] * (Z - pts[ci, 1]) + off[ci]
h = h + fac * sstep(2.0, 4.5, h) * 0.9

# ---------- sandstone strata on steep mid slopes ----------
gz0, gx0 = np.gradient(h, CELL)
slope0 = np.hypot(gx0, gz0)
step = 0.85
lvl = h + (vnoise(2.0, 21) - .5) * 0.5
s_ = lvl / step
F = np.floor(s_)
terr = (F + sstep(0.8, 1.0, s_ - F)) * step
w = sstep(1.0, 2.0, h) * sstep(8.0, 6.2, h) * 0.65 * sstep(0.2, 0.6, slope0)
h = h * (1 - w) + terr * w

# ---------- river / waterfall channel (carved, empty) ----------
ctrl = np.array([[1.4, 0.4], [1.5, 1.4], [1.9, 2.4], [1.7, 3.4], [2.3, 4.3], [2.6, 4.9]])
seg = np.r_[0, np.cumsum(np.hypot(*np.diff(ctrl, axis=0).T))]
T = np.linspace(0, 1, 400)
px = gaussian_filter(np.interp(T * seg[-1], seg, ctrl[:, 0]), 6, mode='nearest')
pz = gaussian_filter(np.interp(T * seg[-1], seg, ctrl[:, 1]), 6, mode='nearest')
tk = [0, .16, .24, .40, .46, .62, .68, .84, .90, 1.0]
hk = [5.2, 5.0, 3.4, 3.2, 2.5, 2.35, 1.6, 1.45, 0.75, 0.4]
bed = np.interp(T, tk, hk)
pool = sum(np.exp(-((T - c) / 0.04) ** 2) for c in (.33, .55, .76, .93))
wd = 0.30 + 0.30 * pool

dist, idx = cKDTree(np.c_[px, pz]).query(np.c_[X.ravel(), Z.ravel()])
dist = dist.reshape(N, N); idx = idx.reshape(N, N)
bedg = bed[idx]; wdg = wd[idx]
cap = bedg + 0.35 + 0.9 * np.maximum(dist - wdg - 0.1, 0)
h = h + (np.minimum(h, cap) - h) * sstep(3.4, 2.0, dist)
hb = gaussian_filter(h, 2)
bw = sstep(2.5, 1.0, dist)
h = h * (1 - bw) + hb * bw
ch = sstep(wdg + 0.27, wdg, dist)
FLOOR = 0.15
h = h * (1 - ch) + (bedg - FLOOR) * ch

# ---------- lake basin (empty) ----------
Lx, Lz, LSX, LSZ, WATER = 2.6, 5.0, 2.8, 1.9, 0.35
dl = np.sqrt(((X - Lx) / LSX) ** 2 + ((Z - Lz) / LSZ) ** 2)
basin = sstep(1.25, 0.65, dl)
h = h * (1 - basin) + 0.05 * basin

H = h * M

# ---------- vertex colors ----------
gz_, gx_ = np.gradient(H, CELL)
slope = np.hypot(gx_, gz_)
nz = vnoise(1.0, 5); nz2 = vnoise(0.25, 6)
blur = gaussian_filter(H, 8)
ao = np.clip(1 + (H - blur) * 1.6, 0.45, 1.15)[..., None]
rock = np.array([0.44, 0.48, 0.54])[None, None] * (0.85 + 0.3 * nz[..., None])
sA, sB = np.array([0.62, 0.42, 0.26]), np.array([0.50, 0.33, 0.20])
band = (F % 2)[..., None]
sand = (sA * band + sB * (1 - band)) * (0.9 + 0.2 * nz2[..., None])
rw = sstep(4.6, 6.2, H + (nz - .5) * 1.4)[..., None]
col = sand * (1 - rw) + rock * rw
moss = np.array([0.27, 0.43, 0.16])[None, None] * (0.8 + 0.4 * nz[..., None])
gw = ((1 - sstep(.15, .6, slope)) * sstep(7.0, 5.0, H) * sstep(.5, .9, H))[..., None]
col = col * (1 - gw) + moss * gw
wet = np.maximum(sstep(wdg + .35, wdg, dist) * (H < 5.3), sstep(1.15, 0.7, dl))[..., None]
col = col * (1 - 0.7 * wet) + np.array([0.30, 0.27, 0.22])[None, None] * 0.7 * wet
col = np.clip(col * ao, 0, 1)


# ---------- mesh builder ----------
def build(Hh, Cc, Mm):
    n = Hh.shape[0]
    x_ = np.linspace(-EXT, EXT, n); Xg, Zg = np.meshgrid(x_, x_)
    v = np.c_[Xg.ravel(), Hh.ravel(), Zg.ravel()]
    c = np.c_[Cc.reshape(-1, 3), np.ones(n * n)]
    ii = np.arange(n * n).reshape(n, n)
    a = ii[:-1, :-1].ravel(); b = ii[:-1, 1:].ravel(); cc = ii[1:, :-1].ravel(); d = ii[1:, 1:].ravel()
    hf = Hh.ravel()
    ad = np.abs(hf[a] - hf[d]) < np.abs(hf[b] - hf[cc])
    f1 = np.where(ad[:, None], np.c_[a, cc, d], np.c_[a, cc, b])
    f2 = np.where(ad[:, None], np.c_[a, d, b], np.c_[b, cc, d])
    f = np.r_[f1, f2]
    keep = (Mm.ravel()[f] > 0.02).any(axis=1)
    f = f[keep]
    used = np.unique(f)
    rm = -np.ones(n * n, int); rm[used] = np.arange(len(used))
    tv, tc, tf = v[used], c[used], rm[f]
    bv = tv.copy(); bv[:, 1] = 0
    bc = np.tile([0.25, 0.17, 0.11, 1.0], (len(bv), 1))
    m = trimesh.Trimesh(np.r_[tv, bv], np.r_[tf, tf[:, ::-1] + len(tv)], process=False)
    m.visual.vertex_colors = (np.r_[tc, bc] * 255).astype(np.uint8)
    return m


def sample(arr, x, z):
    return float(map_coordinates(arr, [[(z + EXT) / CELL], [(x + EXT) / CELL]], order=1)[0])


# ---------- water anchors ----------
shore = []
for ang in np.linspace(0, 2 * np.pi, 64, endpoint=False):
    last = None
    for rr in np.linspace(0, 1.6, 200):
        x, z = Lx + LSX * rr * np.cos(ang), Lz + LSZ * rr * np.sin(ang)
        if sample(H, x, z) >= WATER:
            last = (x, z); break
    shore.append(list(np.round(last if last else (x, z), 3)))
sy = bed - 0.03
river = [[round(float(px[i]), 3), round(float(sy[i]), 3), round(float(pz[i]), 3), round(float(wd[i]), 3)] for i in range(0, 400, 8)]
falls = []
for i in range(len(tk) - 1):
    if hk[i] - hk[i + 1] >= 0.6:
        pa = [float(np.interp(tk[i], T, px)), hk[i] - 0.03, float(np.interp(tk[i], T, pz))]
        pb = [float(np.interp(tk[i + 1], T, px)), hk[i + 1] - 0.03, float(np.interp(tk[i + 1], T, pz))]
        falls.append({'top': np.round(pa, 3).tolist(), 'bottom': np.round(pb, 3).tolist(), 'width': 0.6, 'drop': round(hk[i] - hk[i + 1], 2)})
anchors = {'units': 'meters-ish, Y up, origin at island center, base at y=0',
           'lake': {'center': [Lx, WATER, Lz], 'level': WATER, 'shoreline_xz': shore},
           'river': {'note': '[x, waterSurfaceY, z, halfWidth] from source (top) to lake', 'points': river},
           'waterfalls': falls}
json.dump(anchors, open('/home/claude/water_anchors.json', 'w'))


# ---------- export ----------
def export(mesh, path):
    sc = trimesh.Scene(); sc.add_geometry(mesh, node_name='mountain', geom_name='mountain')
    sc.export(path)
    gl = pygltflib.GLTF2().load(path)
    gl.materials = [pygltflib.Material(name='rock_vertexcolor', doubleSided=False,
                    pbrMetallicRoughness=pygltflib.PbrMetallicRoughness(baseColorFactor=[1, 1, 1, 1], metallicFactor=0.0, roughnessFactor=0.95))]
    gl.meshes[0].primitives[0].material = 0
    def add(name, pos, extras):
        gl.nodes.append(pygltflib.Node(name=name, translation=[float(p) for p in pos], extras=extras))
        gl.scenes[0].nodes.append(len(gl.nodes) - 1)
    add('water_lake_anchor', [Lx, WATER, Lz], {'level': WATER, 'shoreline_xz': shore})
    for k, f_ in enumerate(falls):
        add(f'water_fall_{k}_top', f_['top'], {'bottom': f_['bottom'], 'width': f_['width']})
    add('water_river_source', river[0][:3], {'points': river})
    gl.save(path)


hi = build(H, col, M)
export(hi, '/home/claude/mountain_hi.glb')
f = 150 / N
lo = build(zoom(H, f, order=1), zoom(col, (f, f, 1), order=1), zoom(M, f, order=1))
export(lo, '/home/claude/mountain_lod.glb')
print('hi tris', len(hi.faces), 'lo tris', len(lo.faces), 'falls', [(x['drop']) for x in falls], 'bounds', hi.bounds.round(2).tolist())

# ---------- preview ----------
import matplotlib; matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.collections import PolyCollection
light = np.array([-0.4, 0.8, 0.5]); light /= np.linalg.norm(light)
def render(ax, yaw, pitch):
    cy, sy_, cp, sp = np.cos(yaw), np.sin(yaw), np.cos(pitch), np.sin(pitch)
    v = hi.vertices
    x1 = v[:, 0] * cy + v[:, 2] * sy_; z1 = -v[:, 0] * sy_ + v[:, 2] * cy
    P = np.c_[x1, v[:, 1] * cp - z1 * sp]; D = v[:, 1] * sp + z1 * cp
    fc = hi.faces
    sh = 0.5 + 0.6 * np.clip(hi.face_normals @ light, 0, 1)
    c = hi.visual.vertex_colors[fc].mean(axis=1)[:, :3] / 255.0
    c = np.clip(c * sh[:, None], 0, 1)
    o = np.argsort(D[fc].mean(1))
    ax.add_collection(PolyCollection(P[fc][o], facecolors=c[o], edgecolors='none'))
    ax.set_xlim(-12, 12); ax.set_ylim(-8, 13); ax.set_aspect('equal'); ax.axis('off')
fig, axs = plt.subplots(1, 3, figsize=(24, 7), dpi=100)
for ax, (t, y, p) in zip(axs, [('front', 0, 0.35), ('back', np.pi, 0.35), ('top', 0, 1.45)]):
    render(ax, y, p); ax.set_title(t)
fig.savefig('/home/claude/prev_v2.png', bbox_inches='tight', facecolor='#eeeeee')
