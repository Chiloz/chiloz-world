#!/usr/bin/env python3
"""JOKACHI Labs modular villa kit -> villa_kit.glb + PARTS.md

Run:  pip install numpy pillow && python build_villa_kit.py   (writes next to itself; move both files to godot/world/villakit/)
Built by Sonnet 5.6; stairs, pool depth, ramps, colours and vertex sharing fixed by cloud Claude, 2026-12-22. Checks: check_kit.py

Conventions (metres, Y up, grid 2 m, floor-to-floor 3.6 m)
  * y = 0 is the walking surface of a level. Floor slabs hang BELOW it (-0.2..0),
    walls sit ABOVE it (0..3.4), so walls and slabs never overlap.
  * Walls / glass / railings: pivot at the bottom corner, run along +X,
    thickness goes into +Z (the inside of the building).
  * Pool modules: pivot at the deck-level corner, pool edge on z = 0, water toward +Z.
  * Props: pivot bottom centre, front faces -Z.
  * Empties (WATER_, FISH_, FIRE_, LIGHT_, DOOR_): position = centre, scale = extents.
"""
import io, json, math, struct
from pathlib import Path
import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parent
H, T, SL = 3.4, 0.2, 0.2          # wall height, wall thickness, slab thickness

# ------------------------------------------------------------------ materials
# name: (sRGB base, metallic, roughness, metres covered by one texture tile)
MATS = {
    "white_plaster": ((236, 232, 224), 0.0, 0.90, 1.0),
    "dark_concrete": ((74, 72, 70), 0.0, 0.85, 2.0),
    "stone_wall":    ((150, 132, 110), 0.0, 0.95, 2.0),
    "wood_slat":     ((138, 84, 46), 0.0, 0.60, 1.0),
    "wood_ceiling":  ((172, 112, 62), 0.0, 0.55, 2.0),
    "black_metal":   ((30, 31, 34), 0.7, 0.40, 1.0),
    "glass":         ((170, 205, 215), 0.0, 0.05, 1.0),
    "marble":        ((228, 224, 218), 0.0, 0.15, 2.0),
    "floor_tile":    ((188, 176, 160), 0.0, 0.35, 2.0),
    "roof_metal":    ((78, 82, 88), 0.8, 0.45, 2.0),
    "fabric_cream":  ((222, 210, 190), 0.0, 0.95, 1.0),
    "led_warm":      ((255, 164, 72), 0.0, 0.50, 1.0),
}
MAT_NAMES = list(MATS)
WHITE = (1.0, 1.0, 1.0)

def lin(c):
    return tuple(((v / 255) / 12.92 if v <= 10 else (((v / 255) + .055) / 1.055) ** 2.4) for v in c)

def tint(target):
    """Vertex colour that turns fabric_cream into `target` (sRGB)."""
    return tuple(min(1.0, t / b) for t, b in zip(lin(target), lin(MATS["fabric_cream"][0])))

OLIVE, LEAF, CHARCOAL = tint((146, 154, 100)), tint((112, 170, 82)), tint((94, 98, 110))
SOIL, CORAL_R, CORAL_P, CORAL_Y = tint((70, 50, 36)), tint((214, 84, 92)), tint((140, 90, 180)), tint((220, 176, 70))

# ------------------------------------------------------------------ geometry
def newell(p):
    n = np.zeros(3)
    for i in range(len(p)):
        a, b = p[i], p[(i + 1) % len(p)]
        n += [(a[1]-b[1])*(a[2]+b[2]), (a[2]-b[2])*(a[0]+b[0]), (a[0]-b[0])*(a[1]+b[1])]
    return n / np.linalg.norm(n)

class Part:
    def __init__(self, name, cat, note=""):
        self.name, self.cat, self.note = name, cat, note
        self.tris = {}            # material -> [(3x3 positions, normal, colour)]
        self.col, self.empties = [], []

    def face(self, pts, mat, centre, color=WHITE):
        p = [np.asarray(v, float) for v in pts]
        n = newell(p)
        if np.dot(n, np.mean(p, axis=0) - centre) < 0:
            p, n = p[::-1], -n
        for i in range(1, len(p) - 1):
            self.tris.setdefault(mat, []).append((np.array([p[0], p[i], p[i+1]]), n, color))

    def solid(self, faces, mat, color=WHITE):
        """Convex solid. faces = [(points, material_override_or_None)]"""
        centre = np.mean([v for f, _ in faces for v in f], axis=0)
        for pts, m in faces:
            self.face(pts, m or mat, centre, color)

    def box(self, x0, y0, z0, x1, y1, z1, mat, color=WHITE, top=None, bottom=None, skip=()):
        a, b, c, d = (x0,y0,z0), (x1,y0,z0), (x1,y0,z1), (x0,y0,z1)
        e, f, g, h = (x0,y1,z0), (x1,y1,z0), (x1,y1,z1), (x0,y1,z1)
        faces = {"-y": ([a,b,c,d], bottom), "+y": ([e,f,g,h], top), "-z": ([a,b,f,e], None),
                 "+z": ([d,c,g,h], None), "-x": ([a,d,h,e], None), "+x": ([b,c,g,f], None)}
        centre = np.array([(x0+x1)/2, (y0+y1)/2, (z0+z1)/2])
        for k, (pts, m) in faces.items():
            if k not in skip:
                self.face(pts, m or mat, centre, color)

    def soft(self, x0, y0, z0, x1, y1, z1, mat="fabric_cream", color=WHITE, r=0.05):
        """Chamfered box (44 tris): cushions, mattresses, table tops."""
        lo, hi = (x0, y0, z0), (x1, y1, z1)
        r = min(r, *[(hi[i]-lo[i]) * .45 for i in range(3)])
        def v(s, axis):   # vertex of corner s lying on the face perpendicular to `axis`
            return tuple((hi[i] if s[i] else lo[i]) + (0 if i == axis else (-r if s[i] else r)) for i in range(3))
        faces = []
        for ax in range(3):
            u, w = [i for i in range(3) if i != ax]
            for side in (0, 1):
                q = []
                for su, sw in ((0,0), (1,0), (1,1), (0,1)):
                    s = [0,0,0]; s[ax], s[u], s[w] = side, su, sw
                    q.append(v(s, ax))
                faces.append((q, None))
        for along in range(3):
            u, w = [i for i in range(3) if i != along]
            for su in (0, 1):
                for sw in (0, 1):
                    s0, s1 = [0,0,0], [0,0,0]
                    s0[u] = s1[u] = su; s0[w] = s1[w] = sw; s1[along] = 1
                    faces.append(([v(s0,u), v(s1,u), v(s1,w), v(s0,w)], None))
        for sx in (0,1):
            for sy in (0,1):
                for sz in (0,1):
                    faces.append(([v((sx,sy,sz), 0), v((sx,sy,sz), 1), v((sx,sy,sz), 2)], None))
        self.solid(faces, mat, color)

    def prism_x(self, x0, x1, zy, mat, color=WHITE, mats=None):
        """Extrude a convex (z, y) profile along X. mats = {edge_index: material}"""
        mats = mats or {}
        L = [(x0, y, z) for z, y in zy]; R = [(x1, y, z) for z, y in zy]
        n = len(zy)
        self.solid([(L, None), (R, None)] + [([L[i], L[(i+1)%n], R[(i+1)%n], R[i]], mats.get(i)) for i in range(n)], mat, color)

    def prism_z(self, z0, z1, xy, mat, color=WHITE):
        A = [(x, y, z0) for x, y in xy]; B = [(x, y, z1) for x, y in xy]
        n = len(xy)
        self.solid([(A, None), (B, None)] + [([A[i], A[(i+1)%n], B[(i+1)%n], B[i]], None) for i in range(n)], mat, color)

    def cyl(self, x, y0, z, r0, y1, r1, mat, n=10, color=WHITE):
        ang = [2*math.pi*i/n for i in range(n)]
        lo = [(x+r0*math.cos(a), y0, z+r0*math.sin(a)) for a in ang]
        if r1 <= 0:
            apex = (x, y1, z)
            self.solid([(lo, None)] + [([lo[i], lo[(i+1)%n], apex], None) for i in range(n)], mat, color)
            return
        hi = [(x+r1*math.cos(a), y1, z+r1*math.sin(a)) for a in ang]
        self.solid([(lo, None), (hi, None)] + [([lo[i], lo[(i+1)%n], hi[(i+1)%n], hi[i]], None) for i in range(n)], mat, color)

    def torus(self, cx, cy, cz, R, r, mat, n=32, m=6):
        def pt(i, j):
            a, b = 2*math.pi*i/n, 2*math.pi*j/m
            return np.array([cx+(R+r*math.cos(b))*math.cos(a), cy+r*math.sin(b), cz+(R+r*math.cos(b))*math.sin(a)])
        for i in range(n):
            a = 2*math.pi*(i+.5)/n
            core = np.array([cx+R*math.cos(a), cy, cz+R*math.sin(a)])
            for j in range(m):
                self.face([pt(i,j), pt(i+1,j), pt(i+1,j+1), pt(i,j+1)], mat, core)

    def leaf(self, x, y, z, ang, length, rise, width=.14):
        """Thin, closed palm leaf."""
        dx, dz = math.cos(ang), math.sin(ang)
        base = np.array([x, y, z])
        tip = base + [dx*length, rise*.45, dz*length]
        mid = base + [dx*length*.55, rise, dz*length*.55]
        side = np.array([-dz, 0, dx]) * width
        up = np.array([0, .025, 0])
        a, b, c, d = base, mid+side, tip, mid-side
        e = mid + up
        self.solid([([a,b,e], None), ([b,c,e], None), ([c,d,e], None), ([d,a,e], None), ([a,b,d], None), ([b,c,d], None)],
                   "fabric_cream", LEAF)

    # collision: list of convex point clouds as triangle lists
    def cbox(self, x0, y0, z0, x1, y1, z1):
        t = Part("_", "_"); t.box(x0, y0, z0, x1, y1, z1, "glass")
        self.col += [tr[0] for tr in t.tris["glass"]]

    def cprism_x(self, x0, x1, zy):
        t = Part("_", "_"); t.prism_x(x0, x1, zy, "glass")
        self.col += [tr[0] for tr in t.tris["glass"]]

    def empty(self, kind, pos, size=(1,1,1), tag=""):
        self.empties.append((f"{kind}_{self.name}{('_'+tag) if tag else ''}", pos, size))

PARTS = []
def part(name, cat, note=""):
    p = Part(name, cat, note); PARTS.append(p); return p

# ------------------------------------------------------------------ 1. structure
def structure():
    for key, mat in (("plaster","white_plaster"), ("concrete","dark_concrete"), ("stone","stone_wall")):
        for L in (2, 4):
            p = part(f"wall_{key}_{L}m", "Structure")
            p.box(0,0,0, L,H,T, mat); p.cbox(0,0,0, L,H,T)
        p = part(f"wall_{key}_corner", "Structure", "one-piece L, 2 m legs along +X and +Z")
        p.box(0,0,0, 2,H,T, mat); p.box(0,0,T, T,H,2, mat)
        p.cbox(0,0,0, 2,H,T); p.cbox(0,0,T, T,H,2)
    p = part("wall_inner_corner", "Structure", "0.2 m post that fills the notch on concave corners")
    p.box(0,0,0, T,H,T, "white_plaster"); p.cbox(0,0,0, T,H,T)
    p = part("wall_doorway_2m", "Structure", "clear opening 1.5 x 2.6 m")
    for x0, x1 in ((0, .25), (1.75, 2)):
        p.box(x0,0,0, x1,H,T, "white_plaster"); p.cbox(x0,0,0, x1,H,T)
    p.box(.25,2.6,0, 1.75,H,T, "white_plaster"); p.cbox(.25,2.6,0, 1.75,H,T)
    p.empty("DOOR", (1, 1.3, .1), (1.5, 2.6, .1))

    p = part("column", "Structure", "bottom-centre pivot")
    p.box(-.15,0,-.15, .15,H,.15, "black_metal"); p.cbox(-.15,0,-.15, .15,H,.15)
    p = part("column_stone", "Structure", "bottom-centre pivot, full 3.6 m so it stacks")
    p.box(-.5,0,-.25, .5,3.6,.25, "stone_wall"); p.cbox(-.5,0,-.25, .5,3.6,.25)

    for L in (2, 4):
        p = part(f"floor_slab_{L}m", "Structure", f"{L} x {L} m, top at y=0")
        p.box(0,-SL,0, L,0,L, "dark_concrete", top="floor_tile", bottom="white_plaster")
        p.cbox(0,-SL,0, L,0,L)

    p = part("roof_edge_2m", "Structure", "0.6 m overhang toward -Z; meets slab at z=0")
    p.box(0,-SL,-.6, 2,.15,0, "white_plaster")
    p.box(0,-.15,-.62, 2,-.02,-.6, "led_warm")
    p.cbox(0,-SL,-.6, 2,.15,0)
    p.empty("LIGHT", (1,-.25,-.55), (2,.1,.1))
    p = part("roof_edge_corner", "Structure", "0.6 x 0.6 outer corner, fills toward -X/-Z")
    p.box(-.6,-SL,-.6, 0,.15,0, "white_plaster")
    p.box(-.6,-.15,-.62, 0,-.02,-.6, "led_warm"); p.box(-.62,-.15,-.6, -.6,-.02,0, "led_warm")
    p.cbox(-.6,-SL,-.6, 0,.15,0)

    rise = 4 * math.tan(math.radians(15))
    p = part("roof_slope_2x4m", "Structure", f"15 deg; next one up-slope at z+4, y+{rise:.4f}")
    p.prism_x(0,2, [(0,0), (4,rise), (4,rise+.18), (0,.18)], "black_metal",
              mats={0:"wood_ceiling", 2:"roof_metal"})
    for x in (.25, .75, 1.25, 1.75):
        p.prism_x(x-.015, x+.015, [(0,.18), (4,rise+.18), (4,rise+.22), (0,.22)], "roof_metal")
    p.cprism_x(0,2, [(0,0), (4,rise), (4,rise+.18), (0,.18)])
    p.empty("LIGHT", (1, rise/2-.08, 2), (.1,.1,.1))

    p = part("roof_gable_glass_4m", "Structure", "triangle glazing under the 15 deg roof (on top of walls)")
    bw = .08
    s = rise / 4
    p.box(0,0,.06, 4,bw,.14, "black_metal")
    p.box(3.92,bw,.06, 4,rise-.0001,.14, "black_metal")
    start = (bw + .08) / s
    p.prism_z(.06,.14, [(0,bw), (start,bw), (3.92,3.92*s-.08), (3.92,3.92*s)], "black_metal")
    p.prism_z(.09,.11, [(start,bw), (3.92,bw), (3.92,3.92*s-.08)], "glass")

    p = part("chimney", "Structure", "bottom-centre pivot; sink into the roof")
    p.box(-.5,0,-.4, .5,2.6,.4, "stone_wall")
    p.box(-.6,2.6,-.5, .6,2.75,.5, "dark_concrete")
    p.box(-.25,2.75,-.2, .25,3.0,.2, "black_metal")
    p.cbox(-.5,0,-.4, .5,2.75,.4)

# ------------------------------------------------------------------ 2. glass
def glazing(p, x0, x1, y0, y1, mullions=(), transoms=(), f=.06):
    """Framed glass along X. Frame members butt together, never overlap."""
    z0, z1 = .06, .14
    p.box(x0,y0,z0, x0+f,y1,z1, "black_metal"); p.box(x1-f,y0,z0, x1,y1,z1, "black_metal")
    xs = [x0+f] + [v for m in mullions for v in (m-f/2, m+f/2)] + [x1-f]
    ys = [y0+f] + [v for t in transoms for v in (t-f/2, t+f/2)] + [y1-f]
    for m in mullions:
        p.box(m-f/2,y0,z0, m+f/2,y1,z1, "black_metal")
    for i in range(0, len(xs), 2):
        a, b = xs[i], xs[i+1]
        p.box(a,y0,z0, b,y0+f,z1, "black_metal"); p.box(a,y1-f,z0, b,y1,z1, "black_metal")
        for t in transoms:
            p.box(a,t-f/2,z0, b,t+f/2,z1, "black_metal")
        for j in range(0, len(ys), 2):
            p.box(a,ys[j],.09, b,ys[j+1],.11, "glass")

def glass():
    for L in (2, 4):
        p = part(f"glass_panel_{L}m", "Glass")
        glazing(p, 0, L, 0, H, mullions=[1,2,3][:L-1] if L == 4 else (), transoms=(2.6,))
        p.cbox(0,0,.06, L,H,.14)
    p = part("glass_double_height_4m", "Glass", "7.0 m tall = two storeys")
    glazing(p, 0, 4, 0, 3.6+H, mullions=(1,2,3), transoms=(2.6, 3.5, 5.2))
    p.cbox(0,0,.06, 4,7.0,.14)
    p = part("glass_corner", "Glass", "L-shaped glazed corner, 2 m legs")
    for a, b in ((0, .14), (.14, 2)):   # corner post, then glazed leg
        if a == 0:
            p.box(0,0,0, .14,H,.14, "black_metal")
        else:
            glazing(p, a, b, 0, H, transoms=(2.6,))
    q = Part("_", "_"); glazing(q, .14, 2, 0, H, transoms=(2.6,))
    for mat, trs in q.tris.items():     # mirror X<->Z for the second leg
        for v, n, c in trs:
            p.tris.setdefault(mat, []).append((v[::-1][:, [2,1,0]], n[[2,1,0]], c))
    p.cbox(0,0,.06, 2,H,.14); p.cbox(.06,0,.14, .14,H,2)
    p = part("glass_door_frame_4m", "Glass", "clear opening 1.88 x 2.57 m; pair with glass_sliding_door")
    glazing(p, 0, 1.06, 0, H, transoms=(2.6,)); glazing(p, 2.94, 4, 0, H, transoms=(2.6,))
    p.box(1.06,2.57,.06, 2.94,2.63,.14, "black_metal")
    p.box(1.06,H-.06,.06, 2.94,H,.14, "black_metal")
    p.box(1.06,2.63,.09, 2.94,H-.06,.11, "glass")
    p.cbox(0,0,.06, 1.06,H,.14); p.cbox(2.94,0,.06, 4,H,.14); p.cbox(1.06,2.57,.06, 2.94,H,.14)
    p.empty("DOOR", (2,1.3,.03), (1.88,2.57,.05))
    p = part("glass_sliding_door", "Glass", "closed: offset (1.03, 0, 0) from the frame; slide +X or -X")
    f = .06
    for a, b in ((0, f), (1.94-f, 1.94)):
        p.box(a,0,.005, b,2.6,.055, "black_metal")
    p.box(f,0,.005, 1.94-f,f,.055, "black_metal"); p.box(f,2.6-f,.005, 1.94-f,2.6,.055, "black_metal")
    p.box(f,f,.02, 1.94-f,2.6-f,.04, "glass")
    p.box(1.76,.95,-.03, 1.8,1.35,.005, "black_metal")
    p.cbox(0,0,.005, 1.94,2.6,.055)
    p.empty("DOOR", (.97,1.3,.03), (1.94,2.6,.05))

    def rail_x(p, x0, x1):
        p.box(x0,0,0, x1,.1,.08, "black_metal")
        p.box(x0,.1,.03, x1,1.05,.05, "glass")
        p.box(x0,1.05,.01, x1,1.1,.07, "black_metal")
    p = part("railing_glass_2m", "Glass", "1.1 m high")
    rail_x(p, 0, 2); p.cbox(0,0,0, 2,1.1,.08)
    p = part("railing_glass_corner", "Glass", "2 m legs")
    p.box(0,0,0, .08,1.1,.08, "black_metal")
    q = Part("_", "_"); rail_x(q, .08, 2)
    for mat, trs in q.tris.items():
        for v, n, c in trs:
            p.tris.setdefault(mat, []).append((v, n, c))
            p.tris[mat].append((v[::-1][:, [2,1,0]], n[[2,1,0]], c))
    p.cbox(0,0,0, 2,1.1,.08); p.cbox(0,0,.08, .08,1.1,2)

# ------------------------------------------------------------------ 3. details
def details():
    p = part("wood_slat_panel_2m", "Details", "cladding; sits in front of a wall (z -0.09..0)")
    p.box(0,0,-.03, 2,H,0, "black_metal")
    for i in range(12):
        x = 2/12 * (i + .5)
        p.box(x-.045,0,-.09, x+.045,H,-.03, "wood_slat", skip=("+z",))

    # floating stair: 18 risers of 0.2, run 6 m along +X, 1.6 m wide
    w = 6/18
    p = part("stair_floating", "Details", "climbs +X: 6 m run, 3.6 m rise, 1.6 m wide, ramp collision")
    for i in range(18):
        y, x = .2*(i+1), w*i
        p.box(x,y-.08,0, x+w,y,1.6, "wood_ceiling")
        p.box(x+.01,y-.095,.05, x+.05,y-.08,1.55, "led_warm")
    p.prism_z(.65,.95, [(.1333,0), (.3,0), (6,3.42), (6,3.52)], "black_metal")
    p.prism_z(1.62,1.64, [(0,.25), (6,3.85), (6,4.6), (0,1.0)], "glass")
    p.prism_z(1.605,1.655, [(0,1.0), (6,4.6), (6,4.65), (0,1.05)], "black_metal")
    t = Part("_", "_")
    # the ramp runs over the step noses (feet never sink into a tread) and starts one tread before the first riser
    t.prism_z(0,1.6, [(-w,0), (6-w,3.6), (6,3.6), (6,3.4), (w,0)], "glass")
    t.prism_z(1.6,1.66, [(0,0), (6,3.6), (6,4.65), (0,1.05)], "glass")
    p.col = [tr[0] for tr in t.tris["glass"]]
    p.empty("LIGHT", (3,1.6,.8), (.1,.1,.1))

    p = part("pergola_4x4m", "Details", "bottom-centre pivot, 2.8 m high")
    for x in (-1.9, 1.9):
        for z in (-1.9, 1.9):
            p.box(x-.08,0,z-.08, x+.08,2.6,z+.08, "black_metal"); p.cbox(x-.08,0,z-.08, x+.08,2.6,z+.08)
    for z in (-1.9, 1.9):
        p.box(-2,2.6,z-.1, 2,2.8,z+.1, "black_metal")
    for x in (-1.9, 1.9):
        p.box(x-.1,2.6,-1.8, x+.1,2.8,1.8, "black_metal")
    for i in range(14):
        x = -1.68 + i*.258
        p.box(x-.05,2.66,-1.8, x+.05,2.76,1.8, "wood_ceiling")
        if i % 3 == 1:
            p.box(x-.015,2.645,-1.7, x+.015,2.66,1.7, "led_warm")
    p.empty("LIGHT", (0,2.5,0), (3.6,.1,3.6))

    p = part("garage_opening_6m", "Details", "clear opening 5.2 x 2.8 m")
    for x0, x1 in ((0,.4), (5.6,6)):
        p.box(x0,0,0, x1,H,T, "white_plaster"); p.cbox(x0,0,0, x1,H,T)
    p.box(.4,2.8,0, 5.6,H,T, "white_plaster"); p.cbox(.4,2.8,0, 5.6,H,T)
    p.box(.6,2.775,.06, 5.4,2.8,.1, "led_warm")
    for x in (.14, 5.8):
        p.box(x,1.9,-.06, x+.06,2.3,0, "led_warm")
    p.empty("DOOR", (3,1.4,.15), (5.2,2.8,.05)); p.empty("LIGHT", (3,2.6,.5), (5,.1,.1))

    p = part("gate_driveway_4m", "Details", "single sliding leaf, 2.0 m high")
    for x0, x1 in ((0,.1), (3.9,4)):
        p.box(x0,.05,0, x1,2,.08, "black_metal")
    p.box(.1,.05,0, 3.9,.15,.08, "black_metal"); p.box(.1,1.9,0, 3.9,2,.08, "black_metal")
    for i in range(12):
        y = .2 + i*.14
        p.box(.1,y,.02, 3.9,y+.1,.06, "black_metal")
    for x in (.55, .75, 3.25, 3.45):
        p.box(x,.3,-.01, x+.03,1.75,.02, "led_warm")
    p.cbox(0,0,0, 4,2,.08)
    p.empty("DOOR", (2,1,.04), (4,2,.08))

    p = part("gate_pillar", "Details", "bottom-centre pivot")
    p.box(-.3,0,-.3, .3,2.4,.3, "white_plaster")
    p.box(-.34,2.4,-.34, .34,2.52,.34, "dark_concrete")
    p.box(-.05,1.3,-.33, .05,1.8,-.3, "led_warm")
    p.cbox(-.3,0,-.3, .3,2.52,.3)
    p.empty("LIGHT", (0,1.55,-.45), (.1,.1,.1))

# ------------------------------------------------------------------ 4. pool  (all 2 x 2 m)
D = 1.7   # pool depth below deck (1.38 m of water: deep enough to swim in the game)

def pool_floor(p, x0=0, z0=0):
    p.box(x0,-D,z0, 2,-D+.2,2, "floor_tile", bottom="dark_concrete")
    p.cbox(x0,-D,z0, 2,-D+.2,2)

def pool():
    p = part("pool_floor_2m", "Pool", "fills the middle of pools wider than 4 m")
    pool_floor(p); p.empty("WATER", (1,-.12,1), (2,D-.32,2))
    f = -D + .2
    p = part("pool_edge_2m", "Pool", "edge on z=0, water toward +Z")
    pool_floor(p, 0, .3)
    p.box(0,-D,0, 2,-.1,.3, "stone_wall"); p.box(0,-.1,0, 2,0,.35, "marble")
    p.cbox(0,-D,0, 2,0,.3)
    p.empty("WATER", (1,-.12,1.15), (2,D-.32,1.7)); p.empty("LIGHT", (1,-.8,.35), (.1,.1,.1))
    p = part("pool_corner", "Pool", "edges on z=0 and x=0")
    pool_floor(p, .3, .3)
    p.box(0,-D,0, 2,-.1,.3, "stone_wall"); p.box(0,-D,.3, .3,-.1,2, "stone_wall")
    p.box(0,-.1,0, 2,0,.35, "marble"); p.box(0,-.1,.35, .35,0,2, "marble")
    p.cbox(0,-D,0, 2,0,.3); p.cbox(0,-D,.3, .3,0,2)
    p.empty("WATER", (1.15,-.12,1.15), (1.7,D-.32,1.7))
    p = part("pool_steps", "Pool", "entry from z=0 down toward +Z; 2 m wide")
    pool_floor(p, 0, 1.75)
    for i in range(5):
        top = f/5*(i+1)
        p.box(0,-D,.35*i, 2,top,.35*(i+1), "floor_tile")
    p.cprism_x(0,2, [(0,-D), (1.75,-D), (1.75,f), (0,0)])
    p.empty("WATER", (1,-.12,1), (2,D-.32,2))
    p = part("pool_infinity_edge_2m", "Pool", "water spills over z=0 into a 0.6 m trough (z<0)")
    pool_floor(p, 0, .3)
    p.box(0,-D,0, 2,-.14,.3, "dark_concrete"); p.box(0,-.14,.05, 2,-.12,.25, "marble")
    p.box(0,-D-.2,-.6, 2,-D,0, "dark_concrete"); p.box(0,-D,-.6, 2,-D+.3,-.48, "stone_wall")
    p.box(.95,-D,-.1, 1.05,-D+.05,0, "led_warm")
    p.cbox(0,-D,0, 2,-.12,.3); p.cbox(0,-D-.2,-.6, 2,-D,0); p.cbox(0,-D,-.6, 2,-D+.3,-.48)
    p.empty("WATER", (1,-.11,1.0), (2,D-.31,2.0), "surface")
    p.empty("WATER", (1,-(D+.12-.2)/2,-.03), (2,D-.32,.04), "fall")
    p.empty("WATER", (1,-D+.2,-.24), (2,.2,.48), "trough")
    p.empty("LIGHT", (1,-D+.15,-.15), (2,.1,.1))
    p = part("spa_2m", "Pool", "raised 0.5 m above deck")
    p.box(0,0,0, 2,.08,2, "floor_tile")
    for b in ((0,.08,0, 2,.42,.25), (0,.08,1.75, 2,.42,2), (0,.08,.25, .25,.42,1.75), (1.75,.08,.25, 2,.42,1.75)):
        p.box(*b[:3], *b[3:], "stone_wall"); p.cbox(*b)
    for b in ((0,.42,0, 2,.5,.3), (0,.42,1.7, 2,.5,2), (0,.42,.3, .3,.5,1.7), (1.7,.42,.3, 2,.5,1.7)):
        p.box(*b[:3], *b[3:], "marble")
    p.cbox(0,0,0, 2,.08,2)
    p.empty("WATER", (1,.38,1), (1.5,.3,1.5)); p.empty("LIGHT", (1,.15,1), (.1,.1,.1))

# ------------------------------------------------------------------ 5. interior
def legs(p, x, z, h, s=.05, mat="black_metal"):
    for sx in (-x, x):
        for sz in (-z, z):
            p.box(sx-s/2,0,sz-s/2, sx+s/2,h,sz+s/2, mat)

def interior():
    p = part("sofa_l", "Interior", "long back on +Z, chaise on -X side")
    p.soft(-1.8,.12,-.1, 1.8,.42,.9); p.soft(-1.8,.12,-1.7, -.8,.42,-.1)
    p.soft(-1.8,.42,.65, 1.8,.95,.9, r=.09); p.soft(-1.8,.42,-1.7, -1.55,.8,.65, r=.09)
    p.soft(1.55,.42,-.1, 1.8,.66,.65)
    for i in range(3):
        x = -1.53 + i*1.02
        p.soft(x,.42,-.1, x+1.0,.56,.65, r=.06)
    p.soft(-1.53,.42,-1.7, -.8,.56,-.12, r=.06)
    for x, c in ((-1.3,CHARCOAL), (-.55,WHITE), (.5,OLIVE), (1.1,CHARCOAL)):
        p.soft(x,.561,.45, x+.45,.93,.64, color=c, r=.08)
    for x in (-1.7,-.9,1.7):
        p.box(x-.04,0,.7, x+.04,.12,.78, "black_metal")
    p.box(-1.74,0,-1.64, -1.66,.12,-1.56, "black_metal")
    p.cbox(-1.8,0,-.1, 1.8,.56,.9); p.cbox(-1.8,0,-1.7, -.8,.56,-.1); p.cbox(-1.8,.56,.65, 1.8,.95,.9)

    p = part("ottoman", "Interior")
    p.soft(-.45,.1,-.45, .45,.45,.45, r=.08); legs(p, .35, .35, .1); p.cbox(-.45,0,-.45, .45,.45,.45)

    p = part("coffee_table_marble", "Interior")
    p.soft(-.75,.3,-.45, .75,.42,.45, "marble", r=.02)
    p.box(-.65,.1,-.35, .65,.3,.35, "black_metal"); p.box(-.6,.06,-.3, .6,.1,.3, "led_warm")
    p.box(-.55,0,-.25, .55,.06,.25, "black_metal"); p.cbox(-.75,0,-.45, .75,.42,.45)

    p = part("kitchen_island", "Interior", "stools go on the -Z overhang")
    p.box(-1.5,.08,-.2, 1.42,.86,.5, "wood_slat")
    p.box(-1.45,0,-.15, 1.37,.08,.45, "black_metal")
    p.box(-1.6,.86,-.55, 1.6,.95,.55, "marble")
    p.box(1.42,0,-.55, 1.52,.86,.5, "marble")
    p.box(-1.45,.055,-.19, 1.37,.08,-.17, "led_warm")
    p.box(-.9,.95,.05, -.3,.96,.42, "black_metal")
    p.cyl(-.6,.96,.48, .02,1.3,.02, "black_metal", 6); p.box(-.62,1.3,.25, -.58,1.34,.5, "black_metal")
    p.cbox(-1.6,0,-.55, 1.6,.95,.55)

    p = part("bar_stool", "Interior", "seat 0.75 m")
    p.cyl(0,0,0, .22,.03,.22, "black_metal", 12); p.cyl(0,.03,0, .03,.68,.03, "black_metal", 8)
    p.torus(0,.3,0, .16,.012, "black_metal", 16, 5)
    p.box(-.16,.29,-.008, .16,.305,.008, "black_metal")
    p.soft(-.2,.68,-.19, .2,.76,.19, color=tint((208,164,118)), r=.035)
    p.soft(-.2,.76,.13, .2,1.05,.19, color=tint((208,164,118)), r=.025)
    p.cbox(-.2,0,-.2, .2,.76,.2)

    p = part("pendant_light", "Interior", "1.4 m total incl. cord; place at ceiling_y - 1.4")
    for y0,r0,y1,r1 in ((0,.09,.08,.17), (.08,.17,.22,.17), (.22,.17,.3,.05)):
        p.cyl(0,y0,0, r0,y1,r1, "glass", 12)
    p.cyl(0,.09,0, .045,.19,.03, "led_warm", 8)
    p.cyl(0,.3,0, .05,.36,.03, "black_metal", 8); p.box(-.006,.36,-.006, .006,1.4,.006, "black_metal")
    p.empty("LIGHT", (0,.14,0), (.1,.1,.1))

    p = part("chandelier_rings", "Interior", "2.0 m drop; place at ceiling_y - 2.0")
    for cx,cz,y,R in ((0,0,.05,.55), (.25,.1,.45,.85), (-.15,-.05,.9,.65)):
        p.torus(cx,y,cz, R,.035, "led_warm", 32, 6)
        for a in (0.3, 2.4, 4.5):
            x, z = cx+R*math.cos(a), cz+R*math.sin(a)
            p.box(x-.004,y+.03,z-.004, x+.004,1.96,z+.004, "black_metal", skip=("-y",))
    p.cyl(0,1.96,0, 1.15,2.0,1.15, "black_metal", 16)
    p.empty("LIGHT", (0,.45,0), (1.7,.9,1.7))

    p = part("dining_table", "Interior", "seats 6-8")
    p.soft(-1.3,.71,-.55, 1.3,.77,.55, "wood_ceiling", r=.012)
    for x in (-.85,.85):
        p.box(x-.06,.04,-.35, x+.06,.71,.35, "black_metal"); p.box(x-.1,0,-.42, x+.1,.04,.42, "black_metal")
    p.cbox(-1.3,0,-.55, 1.3,.77,.55)

    p = part("dining_chair", "Interior", "seat 0.47 m, back on +Z")
    tan = tint((208,164,118))
    p.soft(-.24,.41,-.24, .24,.48,.2, color=tan, r=.025)
    p.soft(-.23,.48,.2, .23,.92,.26, color=tan, r=.025)
    legs(p, .2, .18, .41, .035)
    p.box(-.04,.3,.2, .04,.5,.24, "black_metal", skip=("+y",))
    p.cbox(-.24,0,-.24, .24,.92,.26)

    p = part("bed_king", "Interior", "headboard on +Z")
    p.box(-1.1,.1,-1.15, 1.1,.35,1.05, "wood_slat"); legs(p, 1.0, .95, .1, .1)
    p.soft(-.98,.35,-1.05, .98,.62,1.05, r=.09)
    p.soft(-1.0,.62,-1.08, 1.0,.67,-.45, color=OLIVE, r=.02)
    for x in (-.85,.1):
        p.soft(x,.621,.55, x+.75,.8,.98, r=.08)
    p.box(-1.3,.1,1.05, 1.3,1.35,1.18, "wood_slat")
    p.box(-1.2,1.2,1.035, 1.2,1.23,1.05, "led_warm")
    p.cbox(-1.1,0,-1.15, 1.1,.67,1.05); p.cbox(-1.3,0,1.05, 1.3,1.35,1.18)
    p.empty("LIGHT", (0,1.25,.95), (2.4,.05,.05))

    p = part("bookshelf", "Interior", "1.6 x 2.6 m, open front -Z, back-lit shelves")
    for x0,x1 in ((-.8,-.75), (.75,.8)):
        p.box(x0,0,-.2, x1,2.6,.2, "wood_slat")
    p.box(-.75,0,.17, .75,2.6,.2, "wood_slat")
    for i,y in enumerate((0,.55,1.1,1.65,2.2,2.55)):
        p.box(-.75,y,-.2, .75,y+.05,.17, "wood_slat")
        if 0 < i < 5:
            p.box(-.73,y-.012,.14, .73,y,.16, "led_warm")
    rng = np.random.default_rng(7)
    cols = [CHARCOAL, OLIVE, WHITE, tint((150,70,56)), tint((70,100,130))]
    for y in (.6,1.15,1.7):
        x = -.7 + rng.random()*.15
        for _ in range(9):
            w, h = .05 + rng.random()*.04, .25 + rng.random()*.18
            p.box(x,y,-.14, x+w,y+h,.08, "fabric_cream", cols[rng.integers(len(cols))], skip=("-y",))
            x += w + .012
    p.cbox(-.8,0,-.2, .8,2.6,.2)

    p = part("aquarium_wall_4m", "Interior", "4 x 3.0 x 0.8 m, viewed from -Z")
    p.box(-2,0,-.4, 2,.7,.4, "wood_slat")
    p.box(-2,.7,-.4, 2,.78,.4, "black_metal"); p.box(-2,2.85,-.4, 2,3,.4, "black_metal")
    for x0,x1 in ((-2,-1.9), (1.9,2)):
        p.box(x0,.78,-.4, x1,2.85,.4, "black_metal")
    p.box(-1.9,.78,.36, 1.9,2.85,.4, "dark_concrete")
    p.box(-1.9,.78,-.39, 1.9,2.85,-.37, "glass")
    p.box(-1.9,.78,-.36, 1.9,.9,.36, "stone_wall", skip=("-y",))
    p.box(-1.9,.02,-.42, 1.9,.05,-.4, "led_warm")
    for i in range(16):
        x = -1.7 + i*.227; z = float(rng.uniform(-.2,.22)); col = (CORAL_R,CORAL_P,CORAL_Y,LEAF)[i % 4]
        for _ in range(3):
            dx = float(rng.uniform(-.1,.1)); dz = float(rng.uniform(-.08,.08))
            p.cyl(x+dx, .9, z+dz, .05, .9+float(rng.uniform(.15,.65)), 0, "fabric_cream", 5, col)
    p.cbox(-2,0,-.4, 2,3,.4)
    p.empty("WATER", (0,1.8,0), (3.8,1.9,.72)); p.empty("FISH", (0,1.85,0), (3.4,1.5,.55))
    p.empty("LIGHT", (0,2.75,0), (3.6,.05,.5))

# ------------------------------------------------------------------ 6. outdoor
def outdoor():
    p = part("sun_lounger", "Outdoor", "head on +Z")
    p.box(-.38,.24,-1.0, .38,.32,.95, "wood_slat"); legs(p, .32, .85, .24, .08, "wood_slat")
    p.soft(-.36,.32,-.98, .36,.43,.35, r=.04)
    p.prism_x(-.36,.36, [(.35,.32), (.95,.78), (.89,.86), (.35,.44)], "fabric_cream")
    p.cbox(-.38,0,-1, .38,.43,.95)

    p = part("umbrella", "Outdoor")
    p.cyl(0,0,0, .3,.07,.3, "dark_concrete", 12); p.cyl(0,.07,0, .03,2.55,.03, "black_metal", 8)
    p.cyl(0,2.15,0, 1.45,2.6,0, "fabric_cream", 8)
    p.cbox(-.3,0,-.3, .3,.07,.3); p.cbox(-.05,0,-.05, .05,2.5,.05)

    p = part("firepit_sunken_4x4m", "Outdoor", "leave a 4x4 m hole in the deck; open side -Z, floor -0.6")
    p.box(-2,-.8,-2, 2,-.6,2, "floor_tile"); p.cbox(-2,-.8,-2, 2,-.6,2)
    for b in ((-2,-.6,1.75, 2,0,2), (-2,-.6,-2, -1.75,0,1.75), (1.75,-.6,-2, 2,0,1.75)):
        p.box(*b[:3], *b[3:], "stone_wall", top="marble"); p.cbox(*b)
    for b in ((-1.75,-.6,1.0, 1.75,-.25,1.75), (-1.75,-.6,-1.0, -1.0,-.25,1.0), (1.0,-.6,-1.0, 1.75,-.25,1.0)):
        p.soft(*b); p.cbox(*b)
    p.soft(-1.75,-.25,1.5, 1.75,.2,1.75)
    for x in (-1.75, 1.5):
        p.soft(x,-.25,-1.0, x+.25,.2,1.5)
    for x,z,c in ((-1.4,1.3,OLIVE), (-.6,1.3,WHITE), (.2,1.3,OLIVE), (1.0,1.3,CHARCOAL)):
        p.soft(x,-.249,z, x+.42,.12,z+.19, color=c, r=.07)
    p.cyl(0,-.6,-.1, .45,-.22,.55, "dark_concrete", 12); p.cyl(0,-.22,-.1, .35,-.19,.35, "black_metal", 12)
    p.cbox(-.55,-.6,-.65, .55,-.2,.45)
    # entry steps on the open side (3 x 0.2 m), smooth ramp collision
    for i in range(2):
        p.box(-1.0,-.6,-2+.4*i, 1.0,-.2-.2*i,-1.6+.4*i, "floor_tile")
        p.box(-.9,-.215-.2*i,-1.6+.4*i, .9,-.2-.2*i-.0,-1.585+.4*i, "led_warm")
    p.cprism_x(-1,1, [(-2,-.6), (-2,0), (-.8,-.6)])
    p.empty("FIRE", (0,-.19,-.1), (.6,.4,.6)); p.empty("LIGHT", (0,.3,-.1), (.1,.1,.1))

    p = part("bollard_light", "Outdoor")
    p.cyl(0,0,0, .06,.55,.06, "black_metal", 10); p.cyl(0,.55,0, .05,.75,.05, "led_warm", 10)
    p.cyl(0,.75,0, .075,.8,.075, "black_metal", 10); p.cbox(-.07,0,-.07, .07,.8,.07)
    p.empty("LIGHT", (0,.65,0), (.1,.1,.1))

    p = part("planter_palm", "Outdoor")
    p.cyl(0,0,0, .22,.65,.34, "dark_concrete", 14); p.cyl(0,.65,0, .29,.67,.29, "fabric_cream", 12, SOIL)
    p.cyl(0,.67,0, .045,1.15,.03, "wood_slat", 6)
    for i in range(14):
        p.leaf(0, 1.1 - .03*(i % 4), 0, i*2.4, .55 + .05*(i % 3), .35 + .12*(i % 4))
    p.cbox(-.3,0,-.3, .3,.67,.3)

    p = part("boulder", "Outdoor")
    t = (1 + 5**.5) / 2
    V = [np.array(v,float)/np.linalg.norm(v) for v in [(-1,t,0),(1,t,0),(-1,-t,0),(1,-t,0),(0,-1,t),(0,1,t),(0,-1,-t),(0,1,-t),(t,0,-1),(t,0,1),(-t,0,-1),(-t,0,1)]]
    F = [(0,11,5),(0,5,1),(0,1,7),(0,7,10),(0,10,11),(1,5,9),(5,11,4),(11,10,2),(10,7,6),(7,1,8),(3,9,4),(3,4,2),(3,2,6),(3,6,8),(3,8,9),(4,9,5),(2,4,11),(6,2,10),(8,6,7),(9,8,1)]
    mids = {}
    def mid(a,b):
        k = (min(a,b), max(a,b))
        if k not in mids:
            v = V[a]+V[b]; V.append(v/np.linalg.norm(v)); mids[k] = len(V)-1
        return mids[k]
    F2 = []
    for a,b,c in F:
        ab,bc,ca = mid(a,b), mid(b,c), mid(c,a)
        F2 += [(a,ab,ca),(b,bc,ab),(c,ca,bc),(ab,bc,ca)]
    r = np.random.default_rng(3)
    W = [v*(1+r.uniform(-.16,.16)) * np.array([.7,.45,.55]) for v in V]
    low = min(v[1] for v in W) * .6
    W = [np.array([v[0], max(v[1],low)-low, v[2]]) for v in W]
    for a,b,c in F2:
        p.face([W[a],W[b],W[c]], "stone_wall", np.array([0,-low,0]))
    p.cbox(-.55,0,-.42, .55,.6,.42)

# ------------------------------------------------------------------ textures
def noise(n, scale, seed):
    r = np.random.default_rng(seed).standard_normal((n,n))
    fx, fy = np.meshgrid(np.fft.fftfreq(n)*n, np.fft.fftfreq(n)*n)
    a = np.fft.ifft2(np.fft.fft2(r) * np.exp(-(fx**2+fy**2)/(2*scale**2))).real
    return (a - a.mean()) / a.std()

def texture(name):
    """Seamless 256 px albedo, or None for flat materials."""
    n = 256
    base = np.array(MATS[name][0], float)
    y, x = np.mgrid[0:n, 0:n]
    k = np.ones((n,n))
    if name == "stone_wall":
        r = np.random.default_rng(11); k[:] = .55
        for row in range(10):
            off = int(r.integers(n)); cut = 0
            while cut < n:
                w = int(r.integers(36,80)); w = n-cut if n-cut-w < 36 else w
                cols = (np.arange(cut+2, cut+w) + off) % n
                k[np.ix_(np.arange(row*n//10+2, (row+1)*n//10), cols)] = r.uniform(.78,1.2)
                cut += w
        k *= 1 + .07*noise(n,40,1)
    elif name in ("wood_slat","wood_ceiling"):
        k = 1 + .08*np.sin(2*np.pi*(x*14/n + .6*noise(n,4,2))) + .04*noise(n,50,3)
        if name == "wood_ceiling":
            k[:, ::32] *= .6
    elif name == "marble":
        v = np.abs(np.sin(2*np.pi*((x+y)/n) + 2.6*noise(n,4,4)))
        k = 1 - .3*np.clip(1-v*7, 0, 1) + .025*noise(n,12,5)
    elif name == "floor_tile":
        k = 1 + .035*noise(n,10,6)
        k[(x % 128 < 2) | (y % 128 < 2)] *= .7
    elif name == "dark_concrete":
        k = 1 + .08*noise(n,14,7)
    elif name == "roof_metal":
        k = 1 + .025*noise(n,60,8)
    else:
        return None
    img = Image.fromarray(np.clip(base[None,None,:]*k[...,None], 0, 255).astype(np.uint8))
    b = io.BytesIO(); img.save(b, "PNG", optimize=True)
    return b.getvalue()

# ------------------------------------------------------------------ GLB writer
def uvs(tri, n, tile):
    u = np.array([1.,0,0]) if abs(n[1]) > .7 else np.cross([0,1,0], n)
    u = u - n*np.dot(u,n); u /= np.linalg.norm(u)
    v = np.cross(n, u)
    if abs(n[1]) <= .7:
        v = -v                       # image V points down on vertical faces
    return np.stack([tri @ u, tri @ v], axis=1) / tile

class GLB:
    def __init__(self):
        self.bin = bytearray()
        self.j = {"asset": {"version":"2.0", "generator":"JOKACHI Labs villa kit"},
                  "extensionsUsed": ["KHR_materials_emissive_strength"],
                  "scene":0, "scenes":[{"name":"villa_kit","nodes":[]}], "nodes":[], "meshes":[],
                  "materials":[], "textures":[], "images":[], "samplers":[{"wrapS":10497,"wrapT":10497}],
                  "accessors":[], "bufferViews":[]}

    def view(self, data, target=None):
        while len(self.bin) % 4: self.bin.append(0)
        v = {"buffer":0, "byteOffset":len(self.bin), "byteLength":len(data)}
        if target: v["target"] = target
        self.bin += data; self.j["bufferViews"].append(v)
        return len(self.j["bufferViews"]) - 1

    def acc(self, arr, kind):
        arr = np.asarray(arr, np.float32)
        a = {"bufferView": self.view(arr.tobytes(), 34962), "componentType":5126, "count":len(arr), "type":kind}
        if kind == "VEC3":
            a["min"], a["max"] = arr.min(0).tolist(), arr.max(0).tolist()
        self.j["accessors"].append(a)
        return len(self.j["accessors"]) - 1

    def index(self, idx):
        idx = np.asarray(idx, np.uint32).ravel()
        self.j["accessors"].append({"bufferView": self.view(idx.tobytes(), 34963), "componentType":5125, "count":len(idx), "type":"SCALAR"})
        return len(self.j["accessors"]) - 1

    def materials(self):
        for name, (col, metal, rough, _) in MATS.items():
            tex = texture(name)
            pbr = {"metallicFactor":metal, "roughnessFactor":rough, "baseColorFactor":[*lin(col), 1]}
            m = {"name":name, "pbrMetallicRoughness":pbr}
            if tex:
                self.j["images"].append({"name":name, "mimeType":"image/png", "bufferView":self.view(tex)})
                self.j["textures"].append({"source":len(self.j["images"])-1, "sampler":0})
                pbr["baseColorTexture"] = {"index":len(self.j["textures"])-1}
                pbr["baseColorFactor"] = [1,1,1,1]
            if name == "glass":
                pbr["baseColorFactor"][3] = .22; m["alphaMode"] = "BLEND"
            if name == "led_warm":
                m["emissiveFactor"] = list(lin(col))
                m["extensions"] = {"KHR_materials_emissive_strength": {"emissiveStrength": 3.0}}
            self.j["materials"].append(m)

    def node(self, **kw):
        self.j["nodes"].append(kw)
        return len(self.j["nodes"]) - 1

    def add_part(self, p, offset):
        prims = []
        for mat, trs in p.tris.items():
            pos = np.concatenate([t[0] for t in trs])
            nor = np.repeat([t[1] for t in trs], 3, axis=0)
            col = np.repeat([t[2] for t in trs], 3, axis=0)
            uv = np.concatenate([uvs(t[0], t[1], MATS[mat][3]) for t in trs])
            rows = np.concatenate([pos, nor, uv, col], axis=1).astype(np.float32).round(5)
            uq, idx = np.unique(rows, axis=0, return_inverse=True)      # shared vertices: smaller file, faster draw
            pos, nor, uv, col = uq[:, :3], uq[:, 3:6], uq[:, 6:8], uq[:, 8:]
            nor = nor / np.linalg.norm(nor, axis=1, keepdims=True)
            prims.append({"material": MAT_NAMES.index(mat), "mode":4, "indices": self.index(idx), "attributes": {
                "POSITION": self.acc(pos,"VEC3"), "NORMAL": self.acc(nor,"VEC3"),
                "TEXCOORD_0": self.acc(uv,"VEC2"), "COLOR_0": self.acc(col,"VEC3")}})
        self.j["meshes"].append({"name":p.name, "primitives":prims})
        mesh = len(self.j["meshes"]) - 1
        kids = []
        if p.col:
            pos = np.concatenate(p.col)
            self.j["meshes"].append({"name":p.name+"_col", "primitives":[{"attributes":{"POSITION":self.acc(pos,"VEC3")}, "mode":4}]})
            kids.append(self.node(name=f"{p.name}_col-colonly", mesh=len(self.j["meshes"])-1))
        for name, pos, size in p.empties:
            kids.append(self.node(name=name, translation=[float(v) for v in pos], scale=[float(v) for v in size]))
        kw = dict(name=p.name, mesh=mesh, translation=offset, extras={"category":p.cat})
        if kids: kw["children"] = kids
        self.j["scenes"][0]["nodes"].append(self.node(**kw))

    def save(self, path):
        while len(self.bin) % 4: self.bin.append(0)
        self.j["buffers"] = [{"byteLength":len(self.bin)}]
        js = json.dumps(self.j, separators=(",",":")).encode()
        js += b" " * (-len(js) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, 28+len(js)+len(self.bin)))
            f.write(struct.pack("<I4s", len(js), b"JSON") + js)
            f.write(struct.pack("<I4s", len(self.bin), b"BIN\0") + self.bin)

def build_parts():
    PARTS.clear()
    for f in (structure, glass, details, pool, interior, outdoor):
        f()
    return PARTS

def stats(p):
    pts = np.concatenate([t[0] for trs in p.tris.values() for t in trs])
    return pts.min(0), pts.max(0), sum(len(t) for t in p.tris.values()), len(p.col)

def main():
    build_parts()
    g = GLB(); g.materials()
    # display layout: one row per category, spaced so nothing overlaps in the editor
    row_z, cur_x, cat = 0.0, 0.0, None
    for p in PARTS:
        lo, hi, _, _ = stats(p)
        if p.cat != cat:
            cat, cur_x = p.cat, 0.0
            row_z += 10.0
        g.add_part(p, [float(round(cur_x - lo[0], 3)), 0.0, row_z])
        cur_x += float(hi[0]-lo[0]) + 2.0
    g.save(OUT / "villa_kit.glb")

    rows, total_v, total_c = [], 0, 0
    for p in PARTS:
        lo, hi, t, c = stats(p)
        total_v += t; total_c += c
        d = hi - lo
        rows.append(f"| `{p.name}` | {p.cat} | {d[0]:.2f} x {d[1]:.2f} x {d[2]:.2f} | {t} | {c} | {p.note} |")
    md = ["# Villa kit parts list", "", f"{len(PARTS)} parts, {total_v} visual + {total_c} collision = "
          f"**{total_v+total_c} triangles**, {len(MATS)} materials.", "",
          "Size is the visual bounding box, width (X) x height (Y) x depth (Z), in metres.", "",
          "| Part | Group | Size (m) | Tris | Col tris | Notes |", "|---|---|---|---|---|---|", *rows]
    (OUT / "PARTS.md").write_text("\n".join(md) + "\n")
    print(len(PARTS), "parts", total_v, "visual", total_c, "collision")

if __name__ == "__main__":
    main()
