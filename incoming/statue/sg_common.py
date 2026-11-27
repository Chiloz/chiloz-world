"""
sg_common.py  -  config + low-level helpers for the SILENT GOLDY statue.
Targets Blender 4.2 LTS -> 5.x.  Units: 1 BU = 1 m.  Z-up in Blender, exported Y-up.
The tortoise faces -Y in Blender (= +Z in glTF / Three.js, i.e. "front" for a default camera).
"""
import bpy, bmesh, math, time
from mathutils import Vector, Matrix

# ═══════════════════════════ CONFIG ═══════════════════════════
PLATE_TEXT        = "SILENT GOLDY"
BRAND_TEXT        = "JOKACHI LABS"      # small engraved plaque on the rear of the pedestal
BRAND_PLAQUE      = True
OBSIDIAN_PEDESTAL = True                # False -> all-gold pedestal
RIM_BEADS         = True                # beaded gold chain around the carapace rim
STATUE_SCALE      = 1.0                 # baked into the meshes at export (not left on the objects)
OUT_FILE          = "silent_goldy.glb"

PED_TOP      = 0.40     # height of pedestal top = ground level for the feet
BODY_Y_SHIFT = 0.10     # nudges the tortoise back so the outstretched head stays centred on the plinth

SHELL_A, SHELL_B = 0.62, 0.50   # carapace half-length (Y) / half-width (X)
SHELL_Z0   = 0.22               # rim height above the feet plane
SHELL_DOME = 0.38               # dome height above the rim
SHELL_P    = 2.4                # dome fullness (higher = boxier, tortoise-like)
RIM_H      = 0.03
GROOVE     = 0.0055             # half-width of the seam between two scutes

_T0 = time.time()
def log(*a):
    print("[SILENT GOLDY %6.1fs]" % (time.time() - _T0), *a, flush=True)

# ═══════════════════════════ MATH ═══════════════════════════
def clamp(x, a=0.0, b=1.0): return a if x < a else b if x > b else x
def lerp(a, b, t): return a + (b - a) * t
def smoothstep(a, b, x):
    if a == b: return 0.0 if x < a else 1.0
    t = clamp((x - a) / (b - a))
    return t * t * (3.0 - 2.0 * t)

def _hash(ix, iy, iz, seed):
    n = (ix * 374761393 + iy * 668265263 + iz * 1274126177 + seed * 2246822519) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return n ^ (n >> 16)

def worley(x, y, z, seed=1):
    """3D cellular noise -> (F1, F2).  F2-F1 ~ 0 on the cell borders: perfect for scales."""
    ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
    d1 = d2 = 1e9
    for dz in (-1, 0, 1):
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                h = _hash(ix + dx, iy + dy, iz + dz, seed)
                px = ix + dx + (h & 1023) / 1023.0 - x
                py = iy + dy + ((h >> 10) & 1023) / 1023.0 - y
                pz = iz + dz + ((h >> 20) & 1023) / 1023.0 - z
                d = px * px + py * py + pz * pz
                if d < d1: d2, d1 = d1, d
                elif d < d2: d2 = d
    return math.sqrt(d1), math.sqrt(d2)

def catmull(p0, p1, p2, p3, t):
    return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                  + (-p0 + 3 * p1 - 3 * p2 + p3) * t * t * t)

def sample_path(ctrl, count):
    """Catmull-Rom through control rows (cx,cy,cz,rx,ru,rd,n) -> `count` interpolated rows."""
    n = len(ctrl); out = []
    for k in range(count):
        u = k / (count - 1) * (n - 1)
        i = min(int(u), n - 2); t = u - i
        a, b, c, d = ctrl[max(i - 1, 0)], ctrl[i], ctrl[i + 1], ctrl[min(i + 2, n - 1)]
        out.append(tuple(catmull(w, x, y, z, t) for w, x, y, z in zip(a, b, c, d)))
    return out

# ═══════════════════════════ SCENE ═══════════════════════════
def clear_scene():
    for ob in list(bpy.data.objects): bpy.data.objects.remove(ob, do_unlink=True)
    for c in list(bpy.data.collections): bpy.data.collections.remove(c)
    for blk in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.images):
        for d in list(blk): blk.remove(d)

def collection(name, parent=None):
    col = bpy.data.collections.get(name) or bpy.data.collections.new(name)
    par = parent or bpy.context.scene.collection
    if name not in par.children: par.children.link(col)
    return col

def to_object(bm, name, col, materials=(), smooth=True, split_deg=50.0):
    """bmesh -> object in `col`, shaded smooth with an Edge Split so hard edges stay crisp in glTF."""
    bm.normal_update()
    if smooth:
        for f in bm.faces: f.smooth = True
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me); bm.free()
    for m in materials: me.materials.append(m)
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    if split_deg:
        md = ob.modifiers.new("EdgeSplit", 'EDGE_SPLIT')
        md.use_edge_angle = True; md.use_edge_sharp = False
        md.split_angle = math.radians(split_deg)
    return ob

def translate_mesh(ob, v):
    ob.data.transform(Matrix.Translation(Vector(v)))

# ═══════════════════════════ PRIMITIVES ═══════════════════════════
def add_box(bm, cx, cy, cz, sx, sy, sz, mat=0):
    h = (sx / 2, sy / 2, sz / 2)
    v = {(a, b, c): bm.verts.new((cx + (2 * a - 1) * h[0], cy + (2 * b - 1) * h[1], cz + (2 * c - 1) * h[2]))
         for a in (0, 1) for b in (0, 1) for c in (0, 1)}
    quads = [((0,0,0),(0,0,1),(0,1,1),(0,1,0)), ((1,0,0),(1,1,0),(1,1,1),(1,0,1)),
             ((0,0,0),(1,0,0),(1,0,1),(0,0,1)), ((0,1,0),(0,1,1),(1,1,1),(1,1,0)),
             ((0,0,0),(0,1,0),(1,1,0),(1,0,0)), ((0,0,1),(1,0,1),(1,1,1),(0,1,1))]
    fs = [bm.faces.new([v[k] for k in q]) for q in quads]
    bmesh.ops.recalc_face_normals(bm, faces=fs)
    for f in fs: f.material_index = mat
    return fs

def _param_surface(bm, grid, wrap_u, mat):
    rows = len(grid); cols = len(grid[0]); fs = []
    for i in range(rows - 1):
        for j in range(cols if wrap_u else cols - 1):
            j2 = (j + 1) % cols
            fs.append(bm.faces.new((grid[i][j], grid[i][j2], grid[i + 1][j2], grid[i + 1][j])))
    return fs

def uv_sphere(bm, center, radius, scale=(1, 1, 1), rot=None, u=24, v=14, mat=0):
    M = Matrix.Translation(Vector(center))
    if rot is not None: M = M @ rot
    M = M @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    top = bm.verts.new(M @ Vector((0, 0, radius))); bot = bm.verts.new(M @ Vector((0, 0, -radius)))
    grid = []
    for i in range(1, v):
        th = math.pi * i / v
        grid.append([bm.verts.new(M @ Vector((radius * math.sin(th) * math.cos(2 * math.pi * j / u),
                                             radius * math.sin(th) * math.sin(2 * math.pi * j / u),
                                             radius * math.cos(th)))) for j in range(u)])
    fs = _param_surface(bm, grid, True, mat)
    for j in range(u):
        j2 = (j + 1) % u
        fs.append(bm.faces.new((top, grid[0][j2], grid[0][j])))
        fs.append(bm.faces.new((bot, grid[-1][j], grid[-1][j2])))
    bmesh.ops.recalc_face_normals(bm, faces=fs)
    for f in fs: f.material_index = mat
    return fs

def torus(bm, center, R, r, rot=None, u=32, v=10, mat=0):
    M = Matrix.Translation(Vector(center))
    if rot is not None: M = M @ rot
    grid = []
    for i in range(v):
        b = 2 * math.pi * i / v
        grid.append([bm.verts.new(M @ Vector(((R + r * math.cos(b)) * math.cos(2 * math.pi * j / u),
                                             (R + r * math.cos(b)) * math.sin(2 * math.pi * j / u),
                                             r * math.sin(b)))) for j in range(u)])
    grid.append(grid[0])
    fs = _param_surface(bm, grid, True, mat)
    bmesh.ops.recalc_face_normals(bm, faces=fs)
    for f in fs: f.material_index = mat
    return fs

def superellipse(a, n):
    c, s = math.cos(a), math.sin(a); e = 2.0 / n
    return math.copysign(abs(c) ** e, c), math.copysign(abs(s) ** e, s)

def loft(bm, rows, segs=64, up=(0, 0, 1), cap_start=True, cap_end=True, mat=0):
    """Skin through cross-sections.  rows: (cx,cy,cz, rx, r_up, r_down, superellipse_n)."""
    up = Vector(up); cs = [Vector(r[:3]) for r in rows]; n = len(rows); grid = []
    for i, r in enumerate(rows):
        T = (cs[min(i + 1, n - 1)] - cs[max(i - 1, 0)]).normalized()
        S = T.cross(up)
        if S.length < 1e-5: S = T.cross(Vector((1, 0, 0)))
        S.normalize(); U = S.cross(T).normalized()
        _, _, _, rx, ru, rd, nn = r; row = []
        for j in range(segs):
            ca, sa = superellipse(2 * math.pi * j / segs, nn)
            row.append(bm.verts.new(cs[i] + S * (rx * ca) + U * ((ru if sa >= 0 else rd) * sa)))
        grid.append(row)
    fs = _param_surface(bm, grid, True, mat)
    for cap, row, c in ((cap_start, grid[0], cs[0]), (cap_end, grid[-1], cs[-1])):
        if cap:
            cv = bm.verts.new(c)
            fs += [bm.faces.new((cv, row[(j + 1) % segs], row[j])) for j in range(segs)]
    bmesh.ops.recalc_face_normals(bm, faces=fs)
    for f in fs: f.material_index = mat
    return fs

def displace(bm, fn, dark_mat=None, dark_from=None):
    """fn(co, normal) -> (distance_along_normal, dark_flag). Optionally paints dark faces."""
    bm.normal_update(); bm.verts.index_update(); res = []
    for v in bm.verts: res.append(fn(v.co.copy(), v.normal.copy()))
    for v, (d, _) in zip(bm.verts, res): v.co += v.normal * d
    bm.normal_update()
    if dark_mat is not None:
        for f in bm.faces:
            if sum(res[v.index][1] for v in f.verts) / len(f.verts) >= 0.5 and \
               (dark_from is None or f.material_index == dark_from):
                f.material_index = dark_mat
    return res
