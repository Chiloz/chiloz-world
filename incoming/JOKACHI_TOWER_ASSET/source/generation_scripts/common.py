"""JOKACHI TOWER - shared generation library (runs inside Blender via the `bpy` module).

COORDINATE CONVENTION (all authoring is in glTF space, Y-up):
  +Y up, +Z = FRONT of the tower (main entrance), +X = right when looking at the front, units = metres.
  Angles theta are measured from +Z toward +X:  point = (sin(theta), cos(theta)) * radius.
  Blender is Z-up; `conv()` maps glTF (x,y,z) -> Blender (x,-z,y) which the glTF exporter maps back to identity.
"""
import bpy, bmesh, math, os, json, random
from mathutils import Vector, Matrix, geometry as mgeo

PKG = '/home/claude/JOKACHI_TOWER_ASSET'
TEX = PKG + '/textures'
FONT = '/usr/local/lib/python3.12/dist-packages/matplotlib/mpl-data/fonts/ttf/DejaVuSans-Bold.ttf'

# ------------------------------------------------------------------ building constants
GROUND_H = 7.0          # ground lobby floor-to-floor (double height)
FLOOR_H = 4.5           # typical floor-to-floor
SLAB = 0.4              # structural slab thickness
CLEAR = FLOOR_H - SLAB  # clear interior height of floors 1..24 (3.6 m)
N_FLOORS = 24
SEG = 32                # polygon sides of every floor plate
PHASE = math.pi / SEG   # puts a flat face dead-centre on the +Z (front) axis

def level(n):
    """World Y of the walking surface of level n. 0 = ground lobby, 1..24 = occupied floors, 25 = roof deck."""
    return 0.0 if n <= 0 else GROUND_H + (n - 1) * FLOOR_H

def clear_height(n):
    return GROUND_H - SLAB if n == 0 else CLEAR

def plate(n):
    """Floor-plate circle (cx, cz, R) for level n (polygon circumradius, 32 sides)."""
    if n <= 0: return (0.0, 0.0, 27.0)
    if n <= 4: return (0.0, 0.0, 22.0 - 0.7 * (n - 1))
    if n <= 6: return (0.0, 0.0, 17.0 - 0.2 * (n - 5))
    if n <= 8: return (-2.5, 1.5, 19.9)          # lower cantilever (overhangs to -X / front)
    if n <= 15: return (0.0, 0.0, 17.0 - 0.2 * (n - 5))
    if n <= 18: return (-5.0, 1.0, 20.2)         # upper cantilever
    if n <= 24: return (0.0, 0.0, 13.2 - 0.26 * (n - 19))
    return (0.0, 0.0, 11.9)                      # 25 = roof deck

def slab_circle(n):
    """Footprint of the structural slab UNDER level n (= bigger of plate(n), plate(n-1)) -> terraces & overhangs."""
    a, b = plate(n), plate(max(n - 1, 0))
    return a if a[2] >= b[2] else b

def poly(circ, segs=SEG, phase=PHASE, grow=0.0):
    cx, cz, R = circ
    R = R + grow
    return [(cx + R * math.sin(phase + 2 * math.pi * k / segs), cz + R * math.cos(phase + 2 * math.pi * k / segs)) for k in range(segs)]

# Core (elevator + stair) - identical X/Z on EVERY level so stacked floors line up.
CORE = dict(x0=-4.0, x1=4.0, z0=-8.0, z1=-1.0, t=0.4)
ELEV_IN = dict(x0=-3.6, x1=-0.2, z0=-4.8, z1=-1.4)           # elevator shaft interior
ELEV_DOOR = dict(cx=-1.9, w=1.8, h=2.4)                      # landing door opening in core front wall
STAIR_IN = dict(x0=0.2, x1=3.6, z0=-7.6, z1=-1.4)            # stair shaft interior
STAIR_DOOR = dict(cx=1.9, w=1.2, h=2.2)
STAIR_FLIGHT_A = (0.3, 1.75)                                 # x-range, flight A (climbs toward -Z)
STAIR_FLIGHT_B = (2.05, 3.5)                                 # x-range, flight B (returns toward +Z)
STAIR_ARRIVE_Z = -2.8                                        # z where flights meet the floor-level landing
ELEV_CAR_CENTER = (-1.9, -3.1)                               # car centre (x,z)

# ------------------------------------------------------------------ vector helpers
def conv(p): return (p[0], -p[2], p[1])
def v3(p): return Vector(p)
def newell(pts):
    n = Vector((0, 0, 0))
    for i in range(len(pts)):
        a, b = pts[i], pts[(i + 1) % len(pts)]
        n.x += (a[1] - b[1]) * (a[2] + b[2]); n.y += (a[2] - b[2]) * (a[0] + b[0]); n.z += (a[0] - b[0]) * (a[1] + b[1])
    return n
def rot_y(p, a):
    c, s = math.cos(a), math.sin(a)
    return (p[0] * c + p[2] * s, p[1], -p[0] * s + p[2] * c)
def polar(theta, r, y=0.0, cx=0.0, cz=0.0):
    return (cx + r * math.sin(theta), y, cz + r * math.cos(theta))
def smooth(t): return t * t * (3 - 2 * t)
def lerp(a, b, t): return a + (b - a) * t
def ray_reach(circ, theta):
    cx, cz, R = circ
    dx, dz = math.sin(theta), math.cos(theta)
    b = dx * cx + dz * cz
    return b + math.sqrt(max(b * b - (cx * cx + cz * cz) + R * R, 0.0))

# ------------------------------------------------------------------ materials
TEXMAP = {}
def _img(name, fn, srgb=True):
    key = fn
    if key in TEXMAP: return TEXMAP[key]
    img = bpy.data.images.load(os.path.join(TEX, fn)); img.name = name
    img.colorspace_settings.name = 'sRGB' if srgb else 'Non-Color'
    TEXMAP[key] = img
    return img

# name: (base rgba, metallic, roughness, emissive rgb or None, extras)
MATS = {
    'JT_Glass_Sapphire':   dict(base=(0.02, 0.12, 0.50, 0.62), met=0.0, rough=0.06, blend=True, tex='JT_Glass_Atlas_BaseColor.jpg', emit_tex='JT_Glass_Atlas_Emissive.jpg'),
    'JT_Glass_Interior':   dict(base=(0.05, 0.22, 0.55, 0.30), met=0.0, rough=0.05, blend=True),
    'JT_Titanium':         dict(base=(0.50, 0.53, 0.58, 1), met=0.70, rough=0.38),
    'JT_Titanium_Dark':    dict(base=(0.10, 0.12, 0.17, 1), met=0.60, rough=0.42),
    'JT_Gold_Champagne':   dict(base=(0.90, 0.72, 0.42, 1), met=0.80, rough=0.30),
    'JT_Neon_Blue':        dict(base=(0.0, 0.0, 0.0, 1), met=0.0, rough=0.5, emit=(0.12, 0.50, 1.0), strength=1.0),
    'JT_Neon_Warm':        dict(base=(0.0, 0.0, 0.0, 1), met=0.0, rough=0.5, emit=(1.0, 0.64, 0.20), strength=1.0),
    'JT_Light_Blue':       dict(base=(0.6, 0.75, 1.0, 1), met=0.0, rough=0.4, emit=(0.30, 0.55, 1.0), strength=1.0),
    'JT_Light_Warm':       dict(base=(1.0, 0.85, 0.6, 1), met=0.0, rough=0.4, emit=(1.0, 0.78, 0.45), strength=1.0),
    'JT_Light_Cyan':       dict(base=(0.6, 0.95, 1.0, 1), met=0.0, rough=0.4, emit=(0.30, 0.90, 1.0), strength=1.0),
    'JT_Light_White':      dict(base=(1.0, 1.0, 1.0, 1), met=0.0, rough=0.4, emit=(1.0, 1.0, 1.0), strength=1.0),
    'JT_Hex_Screen':       dict(base=(1, 1, 1, 1), met=0.45, rough=0.45, tex='JT_Hex_Screen_BaseColor.jpg', norm_tex='JT_Hex_Screen_Normal.png', emit_tex='JT_Hex_Screen_Emissive.jpg', uvs=1),
    'JT_Black_Panel':      dict(base=(0.012, 0.014, 0.022, 1), met=0.35, rough=0.30),
    'JT_Foliage':          dict(base=(0.10, 0.36, 0.13, 1), met=0.0, rough=0.9, double=True),
    'JT_Foliage_Dark':     dict(base=(0.06, 0.24, 0.09, 1), met=0.0, rough=0.9, double=True),
    'JT_Trunk':            dict(base=(0.30, 0.21, 0.12, 1), met=0.0, rough=0.9),
    'JT_Stone_Ivory':      dict(base=(1, 1, 1, 1), met=0.0, rough=0.28, tex='JT_Stone_Ivory_BaseColor.jpg'),
    'JT_Stone_Graphite':   dict(base=(1, 1, 1, 1), met=0.05, rough=0.25, tex='JT_Stone_Graphite_BaseColor.jpg'),
    'JT_Wall_Pearl':       dict(base=(0.86, 0.87, 0.90, 1), met=0.0, rough=0.55),
    'JT_Ceiling_White':    dict(base=(0.93, 0.94, 0.96, 1), met=0.0, rough=0.80),
    'JT_Ceiling_Hex':      dict(base=(1, 1, 1, 1), met=0.0, rough=0.7, tex='JT_Ceiling_Hex_BaseColor.jpg'),
    'JT_Concrete':         dict(base=(0.42, 0.43, 0.46, 1), met=0.0, rough=0.85),
    'JT_Core_Wall':        dict(base=(0.07, 0.12, 0.24, 1), met=0.25, rough=0.45),
    'JT_Collision':        dict(base=(0.2, 0.9, 0.4, 1), met=0.0, rough=1.0),
    'JT_Rubber_Dark':      dict(base=(0.02, 0.02, 0.025, 1), met=0.0, rough=0.7),
}

def get_mat(name):
    if name in bpy.data.materials: return bpy.data.materials[name]
    d = MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree; nodes = nt.nodes; links = nt.links
    bsdf = nodes.get('Principled BSDF')
    bsdf.inputs['Base Color'].default_value = d['base']
    bsdf.inputs['Metallic'].default_value = d['met']
    bsdf.inputs['Roughness'].default_value = d['rough']
    bsdf.inputs['Alpha'].default_value = d['base'][3]
    if 'emit' in d:
        bsdf.inputs['Emission Color'].default_value = (*d['emit'], 1)
        bsdf.inputs['Emission Strength'].default_value = d.get('strength', 1.0)
    if 'tex' in d:
        t = nodes.new('ShaderNodeTexImage'); t.image = _img(name + '_bc', d['tex'], True); t.location = (-500, 200)
        mix = None
        if d['base'][:3] != (1, 1, 1):      # tint
            mix = nodes.new('ShaderNodeMix'); mix.data_type = 'RGBA'; mix.blend_type = 'MULTIPLY'; mix.location = (-250, 200)
            mix.inputs['Factor'].default_value = 1.0
            mix.inputs['A'].default_value = (*d['base'][:3], 1)
            links.new(t.outputs['Color'], mix.inputs['B']); links.new(mix.outputs['Result'], bsdf.inputs['Base Color'])
        else:
            links.new(t.outputs['Color'], bsdf.inputs['Base Color'])
    if 'norm_tex' in d:
        t = nodes.new('ShaderNodeTexImage'); t.image = _img(name + '_n', d['norm_tex'], False); t.location = (-500, -100)
        nm = nodes.new('ShaderNodeNormalMap'); nm.inputs['Strength'].default_value = 1.0; nm.location = (-250, -100)
        links.new(t.outputs['Color'], nm.inputs['Color']); links.new(nm.outputs['Normal'], bsdf.inputs['Normal'])
    if 'emit_tex' in d:
        t = nodes.new('ShaderNodeTexImage'); t.image = _img(name + '_e', d['emit_tex'], True); t.location = (-500, -400)
        links.new(t.outputs['Color'], bsdf.inputs['Emission Color']); bsdf.inputs['Emission Strength'].default_value = 1.0
    if d.get('blend'):
        m.surface_render_method = 'BLENDED'
        try: m.blend_method = 'BLEND'
        except Exception: pass
        m.use_backface_culling = False
    if d.get('double'): m.use_backface_culling = False
    elif not d.get('blend'): m.use_backface_culling = True
    return m

# ------------------------------------------------------------------ mesh builder
class MB:
    """Collects faces (glTF space, CCW from the visible side) and builds one Blender mesh with per-face materials.
    Faces are never welded; orientation is enforced with `want` (desired normal) so no winding guesswork."""
    def __init__(self, name):
        self.name = name; self.faces = []

    # --- core
    def add(self, pts, mat, uvs=None, want=None, uvscale=2.0):
        pts = [tuple(float(c) for c in p) for p in pts]
        if len(pts) < 3: return
        n = newell(pts)
        if n.length < 1e-9: return
        if want is not None and n.dot(Vector(want)) < 0:
            pts = pts[::-1]; uvs = uvs[::-1] if uvs else None; n = -n
        if uvs is None: uvs = self.auto_uv(pts, n, uvscale)
        self.faces.append((pts, mat, uvs))

    @staticmethod
    def auto_uv(pts, n, s):
        n = n.normalized()
        if abs(n.y) >= 0.7:
            return [(p[0] / s, p[2] / s) for p in pts]
        t = Vector((-n.z, 0, n.x))
        if t.length < 1e-6: t = Vector((1, 0, 0))
        t.normalize()
        return [(Vector(p).dot(t) / s, p[1] / s) for p in pts]

    def tri_list(self, pts, tris, mat, want, uvscale=2.0):
        for a, b, c in tris: self.add([pts[a], pts[b], pts[c]], mat, want=want, uvscale=uvscale)

    # --- primitives
    def obox(self, c, ex, ey, ez, sx, sy, sz, mat, uvscale=2.0, mats=None):
        """Oriented box: centre c, orthonormal axes ex,ey,ez (tuples), full sizes. mats: dict face->mat (px,nx,py,ny,pz,nz)."""
        ex, ey, ez = Vector(ex), Vector(ey), Vector(ez); c = Vector(c)
        def P(a, b, d): return tuple(c + ex * (a * sx / 2) + ey * (b * sy / 2) + ez * (d * sz / 2))
        faces = {'px': ([(1, -1, -1), (1, 1, -1), (1, 1, 1), (1, -1, 1)], ex), 'nx': ([(-1, -1, 1), (-1, 1, 1), (-1, 1, -1), (-1, -1, -1)], -ex),
                 'py': ([(-1, 1, -1), (-1, 1, 1), (1, 1, 1), (1, 1, -1)], ey), 'ny': ([(-1, -1, 1), (-1, -1, -1), (1, -1, -1), (1, -1, 1)], -ey),
                 'pz': ([(-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)], ez), 'nz': ([(1, -1, -1), (-1, -1, -1), (-1, 1, -1), (1, 1, -1)], -ez)}
        for k, (corn, nrm) in faces.items():
            m = mats.get(k, mat) if mats else mat
            if m is None: continue
            self.add([P(*q) for q in corn], m, want=tuple(nrm), uvscale=uvscale)

    def box(self, c, s, mat, rot=0.0, uvscale=2.0, mats=None):
        ex = rot_y((1, 0, 0), rot); ez = rot_y((0, 0, 1), rot)
        self.obox(c, ex, (0, 1, 0), ez, s[0], s[1], s[2], mat, uvscale, mats)

    def bar(self, p0, p1, w, h, mat, up=(0, 1, 0), uvscale=2.0, mats=None):
        """Box spanning p0->p1 (length axis = local Z), cross-section w (side) x h (up)."""
        a, b = Vector(p0), Vector(p1); d = b - a; L = d.length
        ez = d.normalized(); upv = Vector(up)
        ex = upv.cross(ez)
        if ex.length < 1e-6: ex = Vector((1, 0, 0)).cross(ez)
        ex.normalize(); ey = ez.cross(ex).normalized()
        self.obox(tuple((a + b) / 2), tuple(ex), tuple(ey), tuple(ez), w, h, L, mat, uvscale, mats)

    def poly_face(self, pts2, y, up, mat, holes=None, uvscale=2.0, uvfn=None):
        """Flat horizontal polygon (optionally with holes) at height y, facing +Y (up) or -Y."""
        rings = [pts2] + (holes or [])
        flat = [Vector((p[0], p[1], 0)) for r in rings for p in r]
        tris = mgeo.tessellate_polygon([[Vector((p[0], p[1], 0)) for p in r] for r in rings])
        allp = [(p[0], y, p[1]) for r in rings for p in r]
        for a, b, c in tris:
            pa, pb, pc = allp[a], allp[b], allp[c]
            uv = None
            if uvfn: uv = [uvfn(pa), uvfn(pb), uvfn(pc)]
            self.add([pa, pb, pc], mat, uvs=uv, want=(0, 1 if up else -1, 0), uvscale=uvscale)

    def prism(self, pts2, y0, y1, mat_side, mat_top=None, mat_bot=None, holes=None, mat_hole=None, uvscale=2.0, top_uvfn=None):
        """Extruded polygon (convex outer), optional holes. Sides face outward (holes: inward)."""
        cx = sum(p[0] for p in pts2) / len(pts2); cz = sum(p[1] for p in pts2) / len(pts2)
        n = len(pts2)
        for i in range(n):
            a, b = pts2[i], pts2[(i + 1) % n]
            mx, mz = (a[0] + b[0]) / 2 - cx, (a[1] + b[1]) / 2 - cz
            self.add([(a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1])], mat_side, want=(mx, 0, mz), uvscale=uvscale)
        for h in (holes or []):
            hx = sum(p[0] for p in h) / len(h); hz = sum(p[1] for p in h) / len(h)
            m = mat_hole or mat_side
            for i in range(len(h)):
                a, b = h[i], h[(i + 1) % len(h)]
                mx, mz = (a[0] + b[0]) / 2 - hx, (a[1] + b[1]) / 2 - hz
                self.add([(a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1])], m, want=(-mx, 0, -mz), uvscale=uvscale)
        if mat_top: self.poly_face(pts2, y1, True, mat_top, holes, uvscale, top_uvfn)
        if mat_bot: self.poly_face(pts2, y0, False, mat_bot, holes, uvscale, top_uvfn)

    def wall_ring(self, pts2, y0, y1, mat, out=True, atlas=None, uvscale=2.0, seg_skip=()):
        """Vertical wall following polygon edges; faces outward (out=True) or inward. atlas=(rng,cols): pick U-cell per quad."""
        cx = sum(p[0] for p in pts2) / len(pts2); cz = sum(p[1] for p in pts2) / len(pts2)
        n = len(pts2)
        for i in range(n):
            if i in seg_skip: continue
            a, b = pts2[i], pts2[(i + 1) % n]
            mx, mz = (a[0] + b[0]) / 2 - cx, (a[1] + b[1]) / 2 - cz
            uvs = None
            if atlas:
                r, cols, weights = atlas
                k = r.choices(range(cols), weights=weights)[0]
                uvs = [(k / cols, 0), ((k + 1) / cols, 0), ((k + 1) / cols, 1), (k / cols, 1)]
            self.add([(a[0], y0, a[1]), (b[0], y0, b[1]), (b[0], y1, b[1]), (a[0], y1, a[1])], mat, uvs=uvs, want=(mx if out else -mx, 0, mz if out else -mz), uvscale=uvscale)

    def sweep(self, centers, frames, section, mat, caps=True, scales=None, mats_side=None, uvscale=2.0):
        """Sweep a closed 2D `section` [(n_off, b_off)...] along `centers`; frames[i]=(N,B) unit vectors."""
        rings = []
        for i, (c, (N, B)) in enumerate(zip(centers, frames)):
            s = scales[i] if scales else (1, 1)
            rings.append([tuple(Vector(c) + Vector(N) * (p[0] * s[0]) + Vector(B) * (p[1] * s[1])) for p in section])
        m = len(section)
        for i in range(len(centers) - 1):
            mid = (Vector(centers[i]) + Vector(centers[i + 1])) / 2
            for j in range(m):
                k = (j + 1) % m
                quad = [rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]]
                qc = sum((Vector(q) for q in quad), Vector()) / 4
                mt = mats_side[j] if mats_side else mat
                self.add(quad, mt, want=tuple(qc - mid), uvscale=uvscale)
        if caps:
            self.add(rings[0], mat, want=tuple(Vector(centers[0]) - Vector(centers[1])), uvscale=uvscale)
            self.add(rings[-1], mat, want=tuple(Vector(centers[-1]) - Vector(centers[-2])), uvscale=uvscale)

    def extrude_profile_x(self, prof_zy, x0, x1, mat_top, mat_side=None, uvscale=2.0):
        """Extrude a simple (z,y) profile polygon along X (works for concave stair profiles)."""
        mat_side = mat_side or mat_top
        prof = list(prof_zy)
        area = sum(prof[i][0] * prof[(i + 1) % len(prof)][1] - prof[(i + 1) % len(prof)][0] * prof[i][1] for i in range(len(prof)))
        if area < 0: prof.reverse()              # make CCW in (z right, y up)
        n = len(prof)
        for i in range(n):
            a, b = prof[i], prof[(i + 1) % n]
            dz, dy = b[0] - a[0], b[1] - a[1]
            nz, ny = dy, -dz                     # outward normal of a CCW polygon edge
            m = mat_top if ny > 0 and abs(ny) > abs(nz) else mat_side
            self.add([(x0, a[1], a[0]), (x1, a[1], a[0]), (x1, b[1], b[0]), (x0, b[1], b[0])], m, want=(0, ny, nz), uvscale=uvscale)
        tris = mgeo.tessellate_polygon([[Vector((p[0], p[1], 0)) for p in prof]])
        for (a, b, c) in tris:
            for x, w in ((x0, (-1, 0, 0)), (x1, (1, 0, 0))):
                self.add([(x, prof[a][1], prof[a][0]), (x, prof[b][1], prof[b][0]), (x, prof[c][1], prof[c][0])], mat_side, want=w, uvscale=uvscale)

    def icosphere(self, c, r, mat, squash=1.0, rot=0.0):
        t = (1 + 5 ** 0.5) / 2
        vs = [(-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1)]
        fs = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
        L = (1 + t * t) ** 0.5
        pts = []
        for v in vs:
            p = (v[0] / L * r, v[1] / L * r * squash, v[2] / L * r)
            p = rot_y(p, rot); pts.append((c[0] + p[0], c[1] + p[1], c[2] + p[2]))
        for a, b, d in fs:
            fc = (Vector(pts[a]) + Vector(pts[b]) + Vector(pts[d])) / 3
            self.add([pts[a], pts[b], pts[d]], mat, want=tuple(fc - Vector(c)))

    def frustum(self, c, r0, r1, h, segs, mat, mat_top=None, rot=0.0, caps=True, uvscale=2.0):
        """Vertical (tapered) cylinder, bottom centre c."""
        a = [rot + 2 * math.pi * k / segs for k in range(segs)]
        for k in range(segs):
            k2 = (k + 1) % segs
            p = [(c[0] + r0 * math.sin(a[k]), c[1], c[2] + r0 * math.cos(a[k])), (c[0] + r0 * math.sin(a[k2]), c[1], c[2] + r0 * math.cos(a[k2])),
                 (c[0] + r1 * math.sin(a[k2]), c[1] + h, c[2] + r1 * math.cos(a[k2])), (c[0] + r1 * math.sin(a[k]), c[1] + h, c[2] + r1 * math.cos(a[k]))]
            am = (a[k] + a[k2]) / 2
            self.add(p, mat, want=(math.sin(am), 0.0, math.cos(am)), uvscale=uvscale)
        if caps:
            if r1 > 1e-6: self.add([(c[0] + r1 * math.sin(x), c[1] + h, c[2] + r1 * math.cos(x)) for x in a], mat_top or mat, want=(0, 1, 0))
            if r0 > 1e-6: self.add([(c[0] + r0 * math.sin(x), c[1], c[2] + r0 * math.cos(x)) for x in a], mat_top or mat, want=(0, -1, 0))

    # --- build
    def build(self, coll, loc=(0, 0, 0), rot=None, name=None):
        if not self.faces: return None
        mesh = bpy.data.meshes.new(name or self.name)
        bm = bmesh.new(); uvl = bm.loops.layers.uv.new('UVMap')
        order = []
        for _, m, _ in self.faces:
            if m not in order: order.append(m)
        for m in order: mesh.materials.append(get_mat(m))
        for pts, m, uvs in self.faces:
            vs = [bm.verts.new(conv(p)) for p in pts]
            try: f = bm.faces.new(vs)
            except ValueError: continue
            f.material_index = order.index(m)
            for l, uv in zip(f.loops, uvs): l[uvl].uv = (uv[0], uv[1])
        bm.normal_update(); bm.to_mesh(mesh); bm.free()
        obj = bpy.data.objects.new(name or self.name, mesh)
        coll.objects.link(obj)
        obj.location = conv(loc)
        if rot is not None: obj.rotation_euler = (0, 0, rot)   # rot about glTF Y == Blender Z (same sense)
        return obj

# ------------------------------------------------------------------ text
_font = None
def text_mesh(coll, body, size, extrude, mat, pos, face_angle=0.0, align='CENTER', name='TEXT', spacing=1.0):
    """Upright extruded text. pos in glTF space; text faces direction theta=face_angle (0 = +Z)."""
    global _font
    if _font is None: _font = bpy.data.fonts.load(FONT)
    cu = bpy.data.curves.new(name, 'FONT'); cu.body = body; cu.size = size; cu.extrude = extrude / 2
    cu.align_x = align; cu.align_y = 'CENTER'; cu.font = _font; cu.resolution_u = 2; cu.space_character = spacing
    ob = bpy.data.objects.new(name, cu); coll.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.view_layer.objects: o.select_set(False)
    ob.select_set(True)
    bpy.ops.object.convert(target='MESH')
    ob = bpy.context.view_layer.objects.active
    M = Matrix.Translation(conv(pos)) @ Matrix.Rotation(face_angle, 4, 'Z') @ Matrix.Rotation(math.pi / 2, 4, 'X')
    ob.data.transform(M); ob.matrix_world = Matrix.Identity(4)
    ob.data.materials.clear(); ob.data.materials.append(get_mat(mat))
    # flat uv so the exporter always has a UV layer
    ob.name = name
    return ob

# ------------------------------------------------------------------ scene utils
def new_coll(name, parent=None):
    c = bpy.data.collections.new(name)
    (parent or bpy.context.scene.collection).children.link(c)
    return c

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    TEXMAP.clear()

def tri_count(objs):
    t = 0
    for o in objs:
        me = o.data
        if hasattr(me, 'polygons'):
            t += sum(len(p.vertices) - 2 for p in me.polygons)
    return t
