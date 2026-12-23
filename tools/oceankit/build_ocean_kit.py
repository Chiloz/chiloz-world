#!/usr/bin/env python3
"""KOPALA OCEANARIUM KIT (2026-12-24), from Josaphat's / Airie's 19 pictures (~/Documents/ideas/Oceanerium). Writes godot/world/oceankit/:
  ocean_kit.glb          building modules, furniture, corals, jellyfish (PARTS.md lists them)
  ocean_exterior.glb     the whole building on its platform, the pier and the ferry
    python3 tools/oceankit/build_ocean_kit.py            (needs numpy, pillow; nothing is downloaded)
Metres, Y up, front = -Z, pivot at the bottom middle unless PARTS.md says otherwise.
"""
import io, math, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent/"villakit"))
import build_villa_kit as B
OUT = HERE.parent.parent/"godot/world/oceankit"
# colours: the palette on Airie's materials sheet (#0B2E5B #0E6BA8 #0FA6C6 #79E8FF #F7B23E #F5F5F5 #3A3F4A #0E7C7B)
B.MATS = {   # sRGB, metallic, roughness, metres per texture tile
    "stone_white": [(182, 174, 162), 0.0, .55, 4.0], "stone_dark": [(66, 70, 80), 0.0, .45, 4.0],
    "tile_dark": [(44, 52, 70), 0.0, .18, 4.0],      "pattern": [(192, 128, 66), .35, .4, 1.6],
    "copper": [(196, 128, 64), .8, .32, 1.0],        "frame": [(36, 62, 74), .6, .4, 1.0],
    "shell": [(228, 226, 220), 0.0, .5, 5.0],        "shell_in": [(255, 222, 168), 0.0, .7, 1.0],
    "glass": [(64, 170, 214), 0.0, .06, 1.0],        "clear": [(150, 214, 232), 0.0, .05, 1.0],
    "ocean": [(20, 120, 180), 0.0, .1, 1.0],         "sand": [(214, 190, 140), 0.0, 1.0, 1.0],
    "led_warm": [(255, 196, 110), 0.0, .5, 1.0],     "screen": [(80, 200, 255), 0.0, .4, 1.0],
    "sign": [(16, 40, 52), 0.0, .5, 1.0],            "cushion": [(28, 52, 104), 0.0, .9, 1.0],
    "wood": [(122, 80, 48), 0.0, .6, 1.0],           "bone": [(232, 222, 198), 0.0, .8, 1.0],
    "leaf": [(52, 128, 58), 0.0, .8, 1.0],           "rock": [(96, 96, 104), 0.0, .95, 1.0],
    "coral_pink": [(232, 92, 140), 0.0, .8, 1.0],    "coral_orange": [(246, 138, 52), 0.0, .8, 1.0],
    "coral_purple": [(150, 84, 208), 0.0, .8, 1.0],  "jelly": [(214, 130, 255), 0.0, .3, 1.0],
    "hull": [(240, 243, 246), 0.0, .3, 1.0],         "hull_blue": [(24, 74, 150), 0.0, .35, 1.0],
}
B.MAT_NAMES = list(B.MATS)
ALPHA = {"glass": .42, "clear": .2, "ocean": .38, "jelly": .55}
GLOW = {"led_warm": 2.6, "screen": 1.2, "shell_in": .55, "jelly": 1.1, "ocean": .35, "glass": .12}
V = lambda *a: np.array(a, float)
TAU = 2*math.pi
def at(r, a, y=0.0): return V(r*math.sin(a), y, -r*math.cos(a))        # a = 0 is the front, + towards +X

# ------------------------------------------------------------------------------------------------ textures
def texture(name):
    n = 512; y, x = np.mgrid[0:n, 0:n]; c = np.array(B.MATS[name][0], float)
    if name in ("stone_white", "stone_dark", "tile_dark"):
        s = 4 if name != "tile_dark" else 5
        k = 1+.03*B.noise(n, 9, 1)+.03*B.noise(n, 60, 2)
        r = np.random.default_rng(3).uniform(.93, 1.07, (s, s)); k *= r[(y*s//n), (x*s//n)]
        k[(x % (n/s) < 2.5) | (y % (n/s) < 2.5)] *= .72
        im = c[None, None]*k[..., None]
    elif name == "shell":
        k = 1+.012*B.noise(n, 30, 4); k[(x % 128 < 2) | (y % 128 < 2)] *= .88; im = c[None, None]*k[..., None]
    elif name == "pattern":                                              # Zambian zigzags and diamonds, copper on dark wood
        S = 4; p = Image.new("RGB", (n*S//2, n*S//2), (74, 46, 30)); d = ImageDraw.Draw(p); m = n*S//2; g = (214, 150, 84); w = m//22
        for q in range(-1, 3):
            for k in (0, .19):
                Y = (q*.5+k)*m; d.line([(-m*.25, Y), (0, Y+m*.25), (m*.25, Y), (m*.5, Y+m*.25), (m*.75, Y), (m, Y+m*.25), (m*1.25, Y)], g, w)
        for cx in (0, .5, 1):
            for cy in (.095, .595):
                X, Y, h = cx*m, cy*m-m*.0, m*.075; d.polygon([(X, Y-h), (X+h, Y), (X, Y+h), (X-h, Y)], g)
        im = np.array(p.resize((n, n), Image.LANCZOS), float)
    else: return None
    b = io.BytesIO(); Image.fromarray(np.clip(im, 0, 255).astype(np.uint8)).save(b, "PNG"); return b.getvalue()
B.texture = texture

class Kit(B.GLB):
    def materials(self):
        super().materials()
        for m in self.j["materials"]:
            q = m["name"]
            if q in ALPHA: m["pbrMetallicRoughness"]["baseColorFactor"][3] = ALPHA[q]; m["alphaMode"] = "BLEND"; m["doubleSided"] = True
            if q in GLOW:
                m["emissiveFactor"] = [float(v) for v in B.lin(B.MATS[q][0])]
                m["extensions"] = {"KHR_materials_emissive_strength": {"emissiveStrength": GLOW[q]}}
    def add_part(self, p, offset):                                         # as the villa kit's, but a triangle may carry 3 normals (smooth)
        for mat in p.tris:
            p.tris[mat] = [(t, np.asarray(n, float), c) for t, n, c in p.tris[mat]]
        prims = []
        for mat, trs in p.tris.items():
            pos = np.concatenate([t[0] for t in trs]); flat = [t[1] if t[1].ndim == 1 else t[1].mean(0) for t in trs]
            nor = np.concatenate([np.repeat(t[1][None], 3, 0) if t[1].ndim == 1 else t[1] for t in trs])
            uv = np.concatenate([B.uvs(t[0], f/np.linalg.norm(f), B.MATS[mat][3]) for t, f in zip(trs, flat)])
            rows = np.concatenate([pos, nor, uv], axis=1).astype(np.float32).round(5); uq, idx = np.unique(rows, axis=0, return_inverse=True)
            nn = uq[:, 3:6]/np.linalg.norm(uq[:, 3:6], axis=1, keepdims=True)
            prims.append({"material": B.MAT_NAMES.index(mat), "mode": 4, "indices": self.index(idx), "attributes": {
                "POSITION": self.acc(uq[:, :3], "VEC3"), "NORMAL": self.acc(nn, "VEC3"), "TEXCOORD_0": self.acc(uq[:, 6:8], "VEC2")}})
        self.j["meshes"].append({"name": p.name, "primitives": prims}); mesh = len(self.j["meshes"])-1; kids = []
        if p.col:
            self.j["meshes"].append({"name": p.name+"_col", "primitives": [{"attributes": {"POSITION": self.acc(np.concatenate(p.col), "VEC3")}, "mode": 4}]})
            kids.append(self.node(name=f"{p.name}_col-colonly", mesh=len(self.j["meshes"])-1))
        kw = dict(name=p.name, mesh=mesh, translation=offset, extras={"category": p.cat})
        if kids: kw["children"] = kids
        self.j["scenes"][0]["nodes"].append(self.node(**kw))

# ------------------------------------------------------------------------------------------------ shapes
def grid(p, f, us, vs, mat, out, smooth=True, solid=False):
    """a surface f(u, v); out(point) = roughly which way is outside"""
    P = np.array([[f(u, v) for v in vs] for u in us]); U, W = len(us), len(vs)
    du = np.gradient(P, axis=0); dv = np.gradient(P, axis=1); N = np.cross(du, dv); L = np.linalg.norm(N, axis=2, keepdims=True); N = N/np.where(L < 1e-9, 1, L)
    for i in range(U):
        for j in range(W):
            if np.dot(N[i, j], out(P[i, j])) < 0: N[i, j] = -N[i, j]
            if np.linalg.norm(N[i, j]) < .5: N[i, j] = out(P[i, j])/np.linalg.norm(out(P[i, j]))
    for i in range(U-1):
        for j in range(W-1):
            for t in (((i, j), (i+1, j), (i+1, j+1)), ((i, j), (i+1, j+1), (i, j+1))):
                q = np.array([P[k] for k in t]); n = np.cross(q[1]-q[0], q[2]-q[0]); l = np.linalg.norm(n)
                if l < 1e-7: continue
                nn = np.array([N[k] for k in t]); o = list(range(3)) if np.dot(n, nn.mean(0)) > 0 else [0, 2, 1]
                p.tris.setdefault(mat, []).append((q[o], nn[o] if smooth else (n/l if o[1] == 1 else -n/l), B.WHITE))
                if solid: p.col.append(q[o])
def bar(p, pts, r, mat, n=6, closed=False):
    P = [np.asarray(q, float) for q in pts]; m = len(P); rings = []
    for i, q in enumerate(P):
        t = (P[(i+1) % m]-P[i-1]) if closed else P[min(i+1, m-1)]-P[max(i-1, 0)]; t = t/np.linalg.norm(t)
        u = np.cross(t, V(0, 1, 0) if abs(t[1]) < .9 else V(1, 0, 0)); u /= np.linalg.norm(u); w = np.cross(t, u)
        R = r if np.isscalar(r) else r[i]; rings.append([q+(u*math.cos(a)+w*math.sin(a))*R for a in np.arange(n)*TAU/n])
    for i in range(m if closed else m-1):
        A, C, c = rings[i], rings[(i+1) % m], (P[i]+P[(i+1) % m])/2
        for k in range(n): p.face([A[k], A[(k+1) % n], C[(k+1) % n], C[k]], mat, c)
def wall(p, r0, r1, y0, y1, a0, a1, mat, n=24, solid=False, top=None, cy=lambda a: 0.0):
    """a piece of a round wall / slab from angle a0 to a1; cy(a) lifts it (ramps)"""
    A = np.linspace(a0, a1, n+1)
    for a, b in zip(A, A[1:]):
        m = (a+b)/2; c = at((r0+r1)/2, m, (y0+y1)/2+cy(m)); ya, yb = cy(a), cy(b)
        F = [([at(r1, a, y0+ya), at(r1, b, y0+yb), at(r1, b, y1+yb), at(r1, a, y1+ya)], mat), ([at(r0, a, y1+ya), at(r0, b, y1+yb), at(r1, b, y1+yb), at(r1, a, y1+ya)], top or mat),
             ([at(r0, a, y0+ya), at(r0, b, y0+yb), at(r1, b, y0+yb), at(r1, a, y0+ya)], mat)]
        if r0 > .01: F.append(([at(r0, a, y0+ya), at(r0, b, y0+yb), at(r0, b, y1+yb), at(r0, a, y1+ya)], mat))
        if a1-a0 < TAU-.01:
            if a == A[0]: F.append(([at(r0, a, y0+ya), at(r1, a, y0+ya), at(r1, a, y1+ya), at(r0, a, y1+ya)], mat))
            if b == A[-1]: F.append(([at(r0, b, y0+yb), at(r1, b, y0+yb), at(r1, b, y1+yb), at(r0, b, y1+yb)], mat))
        for f, mt in F:
            p.face(f, mt, c)
            if solid:
                k = len(f); p.col += [np.array([f[0], f[i], f[i+1]]) for i in range(1, k-1)]
def move(p, fn, start):
    """moves everything added after `start` (a dict of counts) by fn"""
    for m, tr in p.tris.items():
        for i in range(start.get(m, 0), len(tr)):
            t, n, c = tr[i]; q = np.array([fn(v) for v in t]); o = np.array(fn(V(0, 0, 0))); n = np.asarray(n, float)
            nn = np.array([fn(v)-o for v in np.atleast_2d(n)]); nn /= np.linalg.norm(nn, axis=1, keepdims=True)
            if np.dot(np.cross(q[1]-q[0], q[2]-q[0]), nn.mean(0)) < 0: q = q[[0, 2, 1]]; nn = nn[[0, 2, 1]] if len(nn) == 3 else nn
            tr[i] = (q, nn if n.ndim == 2 else nn[0], c)
    for i in range(start.get("_col", 0), len(p.col)): p.col[i] = np.array([fn(v) for v in p.col[i]])
def mark(p): return {**{m: len(t) for m, t in p.tris.items()}, "_col": len(p.col)}
def shift(x, y, z, yaw=0.0, k=1.0):
    c, s = math.cos(yaw), math.sin(yaw); return lambda v: V((v[0]*c+v[2]*s)*k+x, v[1]*k+y, (-v[0]*s+v[2]*c)*k+z)

def dome(p, r, h, y, ribs, rings, glass="glass", tube=.12, gap=None, cap=True):
    """glass dome on a circle at height y: panes, meridians, parallels, a copper crown. gap = (angle, half width m, height m): a door"""
    e = lambda t: (r*math.cos(t), y+h*math.sin(t)); top = math.radians(80) if cap else math.radians(89)
    T = np.linspace(0, top, rings+1)
    grid(p, lambda a, t: at(e(t)[0], a, e(t)[1]), np.linspace(0, TAU, ribs*2+1), np.linspace(0, top, rings*2+1), glass, lambda q: q-V(0, y-h*.2, 0))
    for i in range(ribs): bar(p, [at(e(t)[0]+.02, i*TAU/ribs, e(t)[1]) for t in np.linspace(0, top, rings*2+1)], tube, "frame", 5)
    for t in T[1:-1]: bar(p, [at(e(t)[0]+.02, a, e(t)[1]) for a in np.arange(ribs*2)*TAU/(ribs*2)], tube*.75, "frame", 5, True)
    if cap:
        R, Y = e(top); k = r/12
        p.cyl(0, Y-.25*k, 0, R+.5*k, Y+.1*k, R+.55*k, "copper", 28); p.cyl(0, Y+.1*k, 0, R*.85, Y+.45*k, R*.8, "led_warm", 28)
        p.cyl(0, Y+.45*k, 0, R*1.05, Y+.6*k, R*.95, "copper", 28); p.cyl(0, Y+.6*k, 0, R*.6, Y+.95*k, R*.25, "copper", 20); p.cyl(0, Y+.95*k, 0, R*.2, Y+2.2*k, 0, "copper", 10)
def dome_col(p, r, h, y, n=20, m=5):
    q = B.Part("_", "_"); grid(q, lambda a, t: at(r*math.cos(t), a, y+h*math.sin(t)), np.linspace(0, TAU, n+1), np.linspace(0, math.pi/2-.02, m+1), "glass", lambda v: v)
    p.col += [t[0] for t in q.tris["glass"]]
def blocks(p, r, y0, y1, count, w, d, off=0.0):
    """stone blocks with a lit window round a base ring"""
    for i in range(count):
        s = mark(p); p.box(-w/2, y0, -d/2, w/2, y1, d/2, "stone_dark"); p.box(-w*.3, y0+(y1-y0)*.25, -d/2-.03, w*.3, y0+(y1-y0)*.8, -d/2, "led_warm")
        a = off+i*TAU/count; q = at(r, a); move(p, shift(q[0], 0, q[2], -a), s)
def rail(p, pts, h=1.05, posts=True, glass=True):
    P = [np.asarray(q, float) for q in pts]; up = V(0, h, 0)
    bar(p, [q+up for q in P], .035, "copper", 6)
    for a, b in zip(P, P[1:]):
        if posts: bar(p, [a, a+up], .028, "copper", 5)
        if glass: p.face([a+V(0, .1, 0), b+V(0, .1, 0), b+up*.93, a+up*.93], "clear", (a+b)/2+V(0, 0, 9.))
        p.col += [np.array([a, b, b+up]), np.array([a, b+up, a+up])]
    if posts: bar(p, [P[-1], P[-1]+up], .028, "copper", 5)
def panel(p, x0, x1, y0, y1, z, face=-1):
    """a lit copper-pattern panel on a wall looking to -Z"""
    p.box(x0, y0, z-.03, x1, y1, z, "pattern")
    for a, b in ((x0-.05, x0), (x1, x1+.05)): p.box(a, y0-.05, z-.06, b, y1+.05, z, "copper")
    for a, b in ((y0-.05, y0), (y1, y1+.05)): p.box(x0, a, z-.06, x1, b, z, "copper")

# ------------------------------------------------------------------------------------------------ corals, plants, animals
def branch(p, q, d, l, r, mat, rng, depth):
    e = q+d*l; bar(p, [q, (q+e)/2+rng.normal(0, l*.06, 3), e], [r, r*.85, r*.62], mat, 5)
    if depth == 0: p.cyl(e[0], e[1]-r*.4, e[2], r*.75, e[1]+r*.7, r*.3, mat, 5); return
    for _ in range(3 if depth > 1 else 2):
        n = d+rng.normal(0, .55, 3); n[1] = abs(n[1])+.25; branch(p, e, n/np.linalg.norm(n), l*rng.uniform(.62, .85), r*.66, mat, rng, depth-1)
def rock(p, x, z, r, h, seed, mat="rock"):
    g = np.random.default_rng(seed); k = g.uniform(.75, 1.15, (9, 5)); k[-1] = k[0]
    grid(p, lambda i, j: V(x+r*k[int(i), int(j)]*math.cos(j*math.pi/8)*math.cos(i*TAU/8), h*k[int(i), int(j)]*math.sin(j*math.pi/8), z+r*k[int(i), int(j)]*math.cos(j*math.pi/8)*math.sin(i*TAU/8)),
         range(9), range(5), mat, lambda q: q-V(x, -.1, z), False)
def coral(p, x, y, z, k, kind, seed):
    g = np.random.default_rng(seed); s = mark(p); mat = ["coral_pink", "coral_orange", "coral_purple"][kind % 3]
    if kind < 3: branch(p, V(0, 0, 0), V(0, 1, 0), .3, .07, mat, g, 3)
    elif kind == 3:                                                        # tubes
        for i in range(8):
            a, r = g.uniform(0, TAU), g.uniform(0, .28); h = g.uniform(.35, .95); b = V(r*math.cos(a), 0, r*math.sin(a))
            bar(p, [b, b*1.35+V(0, h, 0)], [.05, .085], "coral_purple", 7); q = b*1.35; p.cyl(q[0], h-.01, q[2], .06, h+.005, .06, "stone_dark", 7)
    else:                                                                  # a fan
        for i in range(9):
            a = math.radians(-62+i*15.5); h = .95-.25*abs(i-4)/4; bar(p, [V(0, 0, 0), V(math.sin(a)*h*.55, math.cos(a)*h*.6, .03), V(math.sin(a)*h, math.cos(a)*h, .0)], [.035, .024, .012], "coral_pink", 4)
        for r in (.35, .58, .8): bar(p, [V(math.sin(a)*r, math.cos(a)*r, .015) for a in np.radians(np.linspace(-56, 56, 12))], .011, "coral_pink", 4)
    move(p, shift(x, y, z, g.uniform(0, 6), k), s)
def reef(p, r, y, seed, n=7, k=1.0):
    g = np.random.default_rng(seed); s = mark(p)
    for i in range(n):
        a, d = i*TAU/n+g.uniform(-.3, .3), r*g.uniform(.25, .75); x, z = d*math.cos(a), d*math.sin(a); rock(p, x, z, r*g.uniform(.2, .34), .28*k, seed+i)
        coral(p, x, .18*k, z, k*g.uniform(.7, 1.15), int(g.integers(5)), seed*9+i)
    move(p, shift(0, y, 0), s)
def plant(p, x, y, z, k=1.0, n=11, seed=0):
    g = np.random.default_rng(seed)
    for i in range(n):
        a = i*2.4; l = k*g.uniform(.6, 1.0); d = V(math.cos(a), 0, math.sin(a)); s = V(-d[2], 0, d[0])*.07*k; b = V(x, y, z); h = k*g.uniform(.5, 1.0)*(1.1-i/n*.6)
        P = [b, b+d*l*.35+V(0, h*.8, 0), b+d*l*.75+V(0, h, 0), b+d*l*1.05+V(0, h*.62, 0)]; W = [.4, 1, .8, .02]
        for i0 in range(3):
            for u in (1, -1): p.face([P[i0]-s*W[i0], P[i0]+s*W[i0], P[i0+1]+s*W[i0+1], P[i0+1]-s*W[i0+1]], "leaf", (P[i0]+P[i0+1])/2-V(0, u*5., 0))
def jelly(p, x, y, z, k, seed=0):
    g = np.random.default_rng(seed); s = mark(p)
    grid(p, lambda a, t: V(.5*math.cos(a)*math.sin(t)*(1+.05*math.cos(8*a)*(t/1.75)**4), .42*math.cos(t), .5*math.sin(a)*math.sin(t)), np.linspace(0, TAU, 17), np.linspace(.02, 1.75, 7), "jelly", lambda q: q+V(0, .1, 0))
    for i in range(8):
        a = i*TAU/8; l = g.uniform(.7, 1.3); bar(p, [V(.4*math.cos(a)+.04*math.sin(j*1.9+i), -.05-l*j/5, .4*math.sin(a)+.04*math.cos(j*1.7+i)) for j in range(6)], .011, "jelly", 3)
    for i in range(3):
        a = i*TAU/3; bar(p, [V(.12*math.cos(a+j*.7), -.05-.16*j, .12*math.sin(a+j*.7)) for j in range(6)], [.05, .06, .055, .045, .03, .01], "jelly", 5)
    move(p, shift(x, y, z, 0, k), s)

# ------------------------------------------------------------------------------------------------ the modules (Airie's sheet 1-10)
def modules():
    P = B.part
    for nm, r, h, base, ribs in (("dome_main_12m", 12, 9.5, 1.2, 20), ("dome_small_7m", 7, 5.6, 1.9, 14)):
        p = P(nm, "Module", f"radius {r} m, open floor; a tunnel or an arch goes through the base: scale or cut with cutter.gd")
        wall(p, r-.35, r+.35, 0, base, 0, TAU, "stone_dark", ribs*2, True); wall(p, r-.45, r+.45, base, base+.18, 0, TAU, "stone_white", ribs*2)
        wall(p, r-.37, r-.35, .1, .16, 0, TAU, "led_warm", ribs*2); blocks(p, r+.2, 0, base+.1, ribs//2, 1.3, .8, math.pi/ribs); dome(p, r, h, base+.18, ribs, 6); dome_col(p, r, h, base+.18)
    p = P("tunnel_6m", "Module", "glass tunnel along Z (0..6), 5 m wide inside; floor included. Copy after copy joins up")
    hs = 2.7; arc = lambda t, r=hs: V(r*math.cos(t), .9+r*.98*math.sin(t), 0); A = np.linspace(0, math.pi, 17)
    grid(p, lambda t, z: arc(t)+V(0, 0, z), A, [0, 2, 4, 6], "glass", lambda q: q-V(0, 1, q[2])); p.col += [t[0] for t in p.tris["glass"]]
    for s in (-1, 1):
        x = s*hs; p.box(min(x-.25, x+.25), 0, 0, max(x-.25, x+.25), .9, 6, "stone_dark"); p.box(min(x-.32, x+.32), .9, 0, max(x-.32, x+.32), 1.0, 6, "stone_white"); p.cbox(min(x-.25, x+.25), 0, 0, max(x-.25, x+.25), 1, 6)
        p.box(min(s*2.44, s*2.46), .1, 0, max(s*2.44, s*2.46), .16, 6, "led_warm")
    p.box(-2.5, -.15, 0, 2.5, 0, 6, "tile_dark"); p.cbox(-2.5, -.15, 0, 2.5, 0, 6)
    for x in (-1.75, 1.45): p.box(x, 0, 0, x+.3, .004, 6, "pattern")
    for z in (0, 3): bar(p, [arc(t, hs+.05)+V(0, 0, z+.12) for t in A], .13 if z == 0 else .07, "frame", 6)
    bar(p, [arc(t, hs-.12)+V(0, 0, .12) for t in A], .04, "copper", 5)
    for s in (-1, 1): p.box(s*hs-.4, 0, -.12, s*hs+.4, 1.15, .4, "stone_dark"); p.box(s*hs-.22, .3, -.15, s*hs+.22, .85, -.12, "led_warm")
    p = P("aquarium_wall_6m", "Module", "tank 4.2 x 2.8 m seen from -Z, 1.6 m deep; put fishkit.gd schools in it")
    for s in (-1, 1):
        x = s*2.55; p.box(x-.45, 0, -.35, x+.45, 4.2, .35, "stone_dark"); p.box(x-.55, 0, -.45, x+.55, .9, .4, "stone_dark"); p.box(x-.55, 3.75, -.45, x+.55, 4.3, .4, "stone_dark"); p.box(x-.35, 3.85, -.48, x+.35, 4.15, -.45, "led_warm"); panel(p, x-.24, x+.24, 1.1, 3.55, -.35)
    p.box(-2.1, 0, -.25, 2.1, .7, .3, "stone_dark"); p.box(-2.1, 3.5, -.25, 2.1, 4.1, .3, "stone_dark"); p.box(-2.1, .7, -.28, 2.1, .76, -.2, "copper"); p.box(-2.1, 3.44, -.28, 2.1, 3.5, -.2, "copper")
    p.box(-2.1, .76, -.12, 2.1, 3.44, 1.45, "ocean", skip=("+y", "-y", "+z", "-x", "+x")); p.box(-2.1, .7, 1.45, 2.1, 3.5, 1.5, "hull_blue"); p.box(-2.1, .5, -.1, 2.1, .76, 1.45, "sand")
    for i, (x, z, k) in enumerate(((-1.5, .7, 1.1), (-.7, 1.0, .9), (.5, .8, .8), (1.3, .6, 1.2), (1.75, 1.1, .9))): rock(p, x, z, .38, .3, 40+i); coral(p, x, .95, z, k, i, 60+i); 
    p.cbox(-3.1, 0, -.45, 3.1, 4.3, 1.5)
    p = P("entrance_arch", "Module", "opening 4 m wide, 4.6 m high; glass doors are separate (tower.gd has sliding ones)")
    R0, R1 = 2.2, 3.15; Q = np.linspace(0, math.pi, 21); c = lambda r, t, z: V(r*math.cos(t), 2.4+r*math.sin(t), z)
    for a, b in zip(Q, Q[1:]):
        m = c(2.6, (a+b)/2, 0); p.face([c(R0, a, -.5), c(R0, b, -.5), c(R0, b, .5), c(R0, a, .5)], "stone_dark", m); p.face([c(R1, a, -.5), c(R1, b, -.5), c(R1, b, .5), c(R1, a, .5)], "stone_dark", m)
        for z in (-.5, .5): p.face([c(R0, a, z), c(R0, b, z), c(R1, b, z), c(R1, a, z)], "stone_dark", m)
        p.face([c(R0+.22, a, -.53), c(R0+.22, b, -.53), c(R1-.2, b, -.53), c(R1-.2, a, -.53)], "pattern", m)
    for r in (R0+.2, R1-.18): bar(p, [c(r, t, -.53) for t in Q], .04, "copper", 5)
    bar(p, [c(R0-.05, t, -.2) for t in Q], .03, "led_warm", 4)
    for s in (-1, 1):
        x = s*2.67; p.box(x-.47, 0, -.5, x+.47, 2.4, .5, "stone_dark"); p.box(x-.62, 0, -.62, x+.62, .5, .6, "stone_dark"); p.box(x-.6, 2.2, -.6, x+.6, 2.5, .58, "stone_white"); p.box(x-.24, .8, -.54, x+.24, 1.9, -.5, "led_warm"); p.cbox(x-.55, 0, -.6, x+.55, 5, .6)
    p = P("spiral_ramp_180", "Module", "half a turn, rises 3 m, walkway 5.5..8.5 m from the axis; next one: up 3 m, turned 180 degrees")
    rise = lambda a: 3*a/math.pi; wall(p, 5.5, 8.5, -.35, 0, 0, math.pi, "stone_white", 24, True, "tile_dark", rise)
    for r in (5.45, 8.55): bar(p, [at(r, a, rise(a)-.1) for a in np.linspace(0, math.pi, 25)], .09, "copper", 5); rail(p, [at(r+(.12 if r < 7 else -.12), a, rise(a)) for a in np.linspace(0, math.pi, 17 if r > 7 else 13)])
    wall(p, 5.5, 5.54, -.32, -.26, 0, math.pi, "led_warm", 24, cy=rise); wall(p, 6.9, 7.1, -.37, -.35, 0, math.pi, "led_warm", 24, cy=rise)
    p = P("balcony_8m", "Module", "sticks out to -Z from a wall at z 0")
    s = mark(p); H = math.radians(62); wall(p, 0.01, 4.6, -.3, 0, -H, H, "stone_dark", 14, True, "tile_dark"); wall(p, 4.6, 4.75, -.75, .1, -H, H, "pattern", 14); wall(p, 4.6, 4.85, .1, .2, -H, H, "stone_white", 14); wall(p, 4.6, 4.85, -.85, -.75, -H, H, "copper", 14); rail(p, [at(4.72, a, .2) for a in np.linspace(-H, H, 9)], .95)
    for k in (-1, 1): p.box(k*2.2-.3, -1.8, -2.0, k*2.2+.3, -.3, -1.2, "stone_dark"); p.cyl(k*3.3, 0, -2.6, .3, .55, .38, "stone_white", 10); plant(p, k*3.3, .5, -2.6, .8, 11, 3)
    move(p, shift(0, 0, 0), s)
    p = P("pillar_5m", "Module", "")
    for a, b, w, m in ((0, 1.0, .72, "stone_dark"), (1.0, 1.12, .78, "stone_white"), (1.12, 4.2, .5, "stone_dark"), (4.2, 4.3, .62, "copper"), (4.3, 4.75, .6, "led_warm"), (4.75, 5.0, .74, "stone_dark")): p.box(-w, a, -w, w, b, w, m)
    for i in range(4):
        s = mark(p); panel(p, -.25, .25, 1.3, 4.0, -.5); move(p, shift(0, 0, 0, i*math.pi/2), s)
    p.cbox(-.72, 0, -.72, .72, 5, .72)
    p = P("floor_4m", "Module", "4 x 4 m dark tile"); p.box(-2, -.15, -2, 2, 0, 2, "tile_dark", skip=("-y",)); p.cbox(-2, -.15, -2, 2, 0, 2)
    p = P("floor_band_90", "Module", "a quarter ring of inlay (radius 5.2..6.4) lying on the floor; 4 make a circle")
    wall(p, 5.35, 6.25, 0, .006, 0, math.pi/2, "pattern", 16)
    for r in (5.2, 6.25): wall(p, r, r+.15, 0, .009, 0, math.pi/2, "copper", 16)
    p = P("railing_4m", "Module", ""); p.box(-2, 0, -.14, 2, .22, .14, "stone_dark"); p.cbox(-2, 0, -.14, 2, .22, .14); rail(p, [V(x, .22, 0) for x in np.linspace(-1.95, 1.95, 4)], .9)

# ------------------------------------------------------------------------------------------------ furniture (sheet 2), animals
def furniture():
    P = B.part
    p = P("ticket_desk", "Interior", "TICKET sign goes on the band (Label3D at y 3.2, z -1.75)")
    H = 1.25; wall(p, 2.0, 2.6, 0, 1.05, -H, H, "stone_dark", 18, True); wall(p, 1.95, 2.72, 1.05, 1.13, -H, H, "stone_white", 18); wall(p, 2.6, 2.64, .25, .85, -H*.96, H*.96, "pattern", 18); wall(p, 2.6, 2.65, .06, .1, -H, H, "led_warm", 18)
    wall(p, 1.6, 2.75, 2.85, 3.55, -H, H, "stone_dark", 18); wall(p, 2.75, 2.8, 2.88, 2.93, -H, H, "led_warm", 18); wall(p, 2.75, 2.8, 3.47, 3.52, -H, H, "copper", 18)
    for a in (-1.15, 1.15): q = at(2.2, a); p.cyl(q[0], 1.13, q[2], .12, 2.85, .12, "copper", 10)
    for a in (-.55, .55):
        q = at(2.2, a); s = mark(p); p.box(-.3, .2, 0, .3, .55, .03, "sign"); p.box(-.27, .23, .03, .27, .52, .04, "screen"); p.box(-.04, 0, 0, .04, .22, .04, "sign"); move(p, shift(q[0], 1.13, q[2], -a), s)
    p = P("bench_lit", "Interior", ""); p.box(-1.3, .06, -.42, 1.3, .1, .42, "led_warm"); p.box(-1.35, .1, -.45, 1.35, .3, .45, "stone_dark")
    for i in range(3): p.soft(-1.26+i*.84, .3, -.44, -.44+i*.84, .5, .22, "cushion"); p.soft(-1.26+i*.84, .5, .2, -.44+i*.84, .98, .4, "cushion")
    for s in (-1, 1): p.box(s*1.42-.1, .06, -.48, s*1.42+.1, .72, .46, "stone_dark"); p.box(s*1.42-.12, .72, -.5, s*1.42+.12, .77, .48, "copper")
    p.cbox(-1.52, 0, -.5, 1.52, .5, .48); p.cbox(-1.52, .5, .2, 1.52, .98, .48)
    p = P("lamp_post", "Interior", "light at y 3.25"); p.box(-.28, 0, -.28, .28, .5, .28, "stone_dark"); p.box(-.16, .5, -.16, .16, 2.7, .16, "stone_dark")
    for i in range(4): s = mark(p); panel(p, -.08, .08, .7, 2.5, -.16); move(p, shift(0, 0, 0, i*math.pi/2), s)
    p.box(-.24, 2.7, -.24, .24, 2.78, .24, "copper"); p.box(-.19, 2.78, -.19, .19, 3.45, .19, "led_warm")
    for x in (-.2, .2):
        for z in (-.2, .2): p.box(x-.025, 2.78, z-.025, x+.025, 3.45, z+.025, "copper")
    p.cyl(0, 3.45, 0, .36, 3.62, .12, "copper", 4); p.cbox(-.28, 0, -.28, .28, 3.4, .28)
    for nm, r, h, what in (("tank_round", 1.5, 2.6, 0), ("jelly_column", 1.1, 3.0, 1)):
        p = P(nm, "Interior", "swim fish in it with fishkit.gd" if what == 0 else "5 jellyfish; the light belongs to purple"); p.cyl(0, 0, 0, r+.25, .7, r+.25, "stone_dark", 32); p.cyl(0, .7, 0, r+.3, .78, r+.3, "copper", 32); wall(p, r+.24, r+.27, .1, .16, 0, TAU, "led_warm", 32)
        wall(p, r-.03, r, .78, .78+h, 0, TAU, "clear", 32); wall(p, 0.01, r-.05, .8, .76+h, 0, TAU, "ocean", 32); p.cyl(0, .78+h, 0, r+.3, .86+h, r+.3, "copper", 32); p.cyl(0, .86+h, 0, r+.25, 1.3+h, r+.2, "stone_dark", 32); q = B.Part("_", "_"); q.cyl(0, 0, 0, r+.25, 1.3+h, r+.25, "glass", 14); p.col += [t[0] for t in q.tris["glass"]]
        if what == 0: p.cyl(0, .78, 0, r-.08, .86, r-.08, "sand", 24); reef(p, r, .84, 5, 7, .85)
        else:
            for i, (x, y, z, k) in enumerate(((0, 3.1, 0, 1.0), (.5, 2.3, .3, .55), (-.5, 2.6, -.2, .6), (.1, 1.75, -.5, .45), (-.35, 1.6, .45, .4))): jelly(p, x, y, z, k, i)
    p = P("touch_pool", "Interior", "water at y 0.72 (use the game's own water)"); wall(p, 1.75, 2.15, 0, .85, 0, TAU, "stone_dark", 32, True); wall(p, 1.7, 2.22, .85, .93, 0, TAU, "stone_white", 32); wall(p, 2.15, 2.17, .08, .14, 0, TAU, "led_warm", 32); p.cyl(0, 0, 0, 1.75, .3, 1.75, "sand", 32); p.cyl(0, .7, 0, 1.75, .72, 1.75, "ocean", 32)
    for i, (x, z) in enumerate(((-.7, .3), (.6, .7), (.2, -.8), (1.1, -.2), (-1.0, -.6))):                                                   # starfish
        for j in range(5): a = j*TAU/5+i; q = V(x+.24*math.cos(a), .33, z+.24*math.sin(a)); bar(p, [V(x, .38, z), q], [.075, .02], ["coral_orange", "coral_pink", "coral_purple"][i % 3], 5)
    for i in range(4): a = i*1.7+.5; rock(p, 1.35*math.cos(a), 1.35*math.sin(a), .3, .5, 80+i)
    p = P("gift_stand", "Interior", ""); p.box(-1.7, 0, -.7, 1.7, .95, -.2, "stone_dark"); p.box(-1.8, .95, -.8, 1.8, 1.03, -.1, "stone_white"); p.box(-1.7, 0, .4, 1.7, 2.7, .6, "stone_dark"); p.box(-1.6, .08, -.73, 1.6, .13, -.7, "led_warm"); p.prism_z(-.6, .6, [(-1.9, 2.7), (1.9, 2.7), (1.9, 2.95), (.9, 3.35), (-.9, 3.35), (-1.9, 2.95)], "stone_dark"); p.box(-1.6, 2.75, -.63, 1.6, 2.8, -.6, "led_warm"); panel(p, -1.5, 1.5, .25, .8, -.7)
    for s in (-1, 1): p.box(s*1.75-.09, .95, -.5, s*1.75+.09, 2.7, -.32, "copper")
    g = np.random.default_rng(8)
    for y in (1.15, 1.65, 2.15):
        p.box(-1.6, y, .05, 1.6, y+.04, .4, "wood"); p.box(-1.6, y-.02, .03, 1.6, y, .05, "led_warm")
        for i in range(9): x = -1.42+i*.355; m = ["cushion", "coral_orange", "coral_pink", "hull", "screen"][int(g.integers(5))]; h = g.uniform(.14, .3); p.soft(x-.09, y+.04, .12, x+.09, y+.04+h, .32, m)
    p.cbox(-1.8, 0, -.8, 1.8, 1.03, -.1); p.cbox(-1.8, 0, .1, 1.8, 3, .6)
    p = P("info_stand", "Interior", "screen: Label3D at y 1.25, tilted 35 degrees"); p.prism_x(-.42, .42, [(-.18, 0), (.3, 0), (.22, 1.0), (-.12, 1.0)], "stone_dark"); p.prism_x(-.5, .5, [(-.38, .98), (.34, 1.42), (.3, 1.5), (-.42, 1.06)], "copper"); p.prism_x(-.43, .43, [(-.37, 1.1), (.27, 1.49), (.265, 1.5), (-.375, 1.11)], "screen"); p.box(-.12, .2, -.17, .12, .85, -.145, "pattern"); p.cbox(-.5, 0, -.4, .5, 1.45, .34)
    p = P("restaurant_table", "Interior", "4 chairs"); p.cyl(0, 0, 0, .38, .06, .34, "sign", 16); p.cyl(0, .06, 0, .08, .72, .12, "copper", 10); p.cyl(0, .72, 0, .8, .78, .8, "wood", 24); p.cyl(0, .78, 0, .07, .92, .06, "led_warm", 10)
    for i in range(4):
        s = mark(p); p.cyl(0, .78, -.5, .15, .795, .15, "hull", 12); p.cyl(.22, .78, -.5, .035, .95, .045, "clear", 8); p.soft(-.27, .36, -1.4, .27, .5, -.88, "cushion"); p.soft(-.28, .48, -1.46, .28, .98, -1.32, "cushion")
        for x in (-.22, .22):
            for z in (-1.36, -.93): p.box(x-.02, 0, z-.02, x+.02, .38, z+.02, "wood")
        p.cbox(-.27, 0, -1.42, .27, .9, -.9); move(p, shift(0, 0, 0, i*math.pi/2+.4), s)
    p.cbox(-.6, 0, -.6, .6, .8, .6)
    p = P("coral_planter", "Interior", ""); p.cyl(0, 0, 0, 1.1, .6, 1.25, "stone_white", 28); wall(p, 1.13, 1.16, .05, .1, 0, TAU, "led_warm", 28); p.cyl(0, .6, 0, 1.12, .62, 1.12, "rock", 24); reef(p, 1.1, .58, 21, 6, .95); plant(p, .1, .6, .3, 1.5, 14, 5); q = B.Part("_", "_"); q.cyl(0, 0, 0, 1.2, .7, 1.2, "glass", 12); p.col += [t[0] for t in q.tris["glass"]]
    p = P("fountain", "Outside", "spray: particles from y 1.5"); wall(p, 2.5, 2.9, 0, .7, 0, TAU, "stone_white", 32, True); wall(p, 2.9, 2.93, .1, .18, 0, TAU, "led_warm", 32); p.cyl(0, 0, 0, 2.5, .5, 2.5, "ocean", 32); p.cyl(0, 0, 0, .5, 1.0, .3, "stone_white", 16); p.cyl(0, 1.0, 0, .4, 1.2, 1.0, "stone_white", 24); p.cyl(0, 1.2, 0, .12, 1.6, .06, "copper", 10)
    for i in range(12): a = i*TAU/12; bar(p, [V(.05*math.cos(a), 1.6, .05*math.sin(a))]+[V(r*math.cos(a), 1.6+1.5*r*(1.9-r), r*math.sin(a)) for r in (.4, .8, 1.2, 1.6, 1.9)], [.03, .035, .035, .03, .03, .02], "clear", 4)
    p = P("planter_box", "Outside", ""); p.box(-1.8, 0, -1.2, 1.8, .55, 1.2, "stone_white"); p.box(-1.65, .55, -1.05, 1.65, .58, 1.05, "rock"); p.cbox(-1.8, 0, -1.2, 1.8, .55, 1.2)
    for i in range(9): plant(p, -1.3+(i % 3)*1.3, .56, -.75+(i//3)*.75, .75, 8, i)
    for i, k in enumerate(("branch_pink", "branch_orange", "branch_purple", "tubes", "fan")): p = P("coral_"+k, "Sea", "1 m high; scale freely"); rock(p, 0, 0, .3, .16, i); coral(p, 0, .08, 0, 1.0, i, 30+i)
    p = P("jellyfish", "Sea", "pivot in the bell; pulse it by scaling"); jelly(p, 0, 0, 0, 1.0)
    p = P("whale_skeleton", "Interior", "12 m, hangs from cables; pivot at the spine, head at -X")
    spine = lambda t: V(-3.4+t*9.2, .35*math.sin(t*3.0)-.1, 0); bar(p, [spine(t) for t in np.linspace(0, 1, 30)], [.16-.12*t for t in np.linspace(0, 1, 30)], "bone", 7)
    for i in range(30): q = spine(i/29); w = .3-.2*i/29; p.box(q[0]-.05, q[1], -.04, q[0]+.05, q[1]+w*1.5, .04, "bone"); p.box(q[0]-.05, q[1]-.05, -w, q[0]+.05, q[1]+.05, w, "bone")
    for i in range(13):
        t = i/13*.48+.02; q = spine(t); R = 1.15*math.sin(math.pi*(.22+i/13*.7))
        for s in (-1, 1): bar(p, [q+V(.05*j, -R*(1-math.cos(j*.42))*1.05, s*R*math.sin(j*.42)) for j in range(6)], [.05, .05, .045, .04, .03, .015], "bone", 5)
    for s in (-1, 1):
        bar(p, [V(-3.3, .1, s*.55), V(-4.6, .28, s*.62), V(-5.8, .1, s*.35), V(-6.7, -.25, 0)], [.2, .17, .12, .06], "bone", 7); bar(p, [V(-3.2, -.5, s*.75), V(-4.4, -.95, s*1.05), V(-5.6, -.85, s*.75), V(-6.6, -.45, .03*s)], [.13, .15, .11, .05], "bone", 7)
        for i in range(9): x = -4.0-i*.27; p.box(x-.02, -.6+.04*i, s*(.6-.03*i)-.05, x+.02, .1, s*(.6-.03*i)+.05, "bone")
        bar(p, [V(-2.4, -.7, s*1.0), V(-2.0, -1.3, s*1.6)], [.12, .1], "bone", 6)
        for i in range(4): bar(p, [V(-2.0, -1.3, s*1.6), V(-1.6+i*.14, -1.75-i*.03, s*(2.2-i*.1)), V(-1.1+i*.2, -2.1-i*.02, s*(2.7-i*.22))], [.05, .04, .02], "bone", 4)
    s = mark(p); p.soft(-.9, -.32, -.62, .55, .42, .62, "bone", r=.3); move(p, shift(-3.4, .15, 0), s)
    for s in (-1, 1): p.prism_x(5.6, 6.5, [(0, .16), (s*1.5, .2), (s*1.3, .26), (0, .3)], "bone")

# ------------------------------------------------------------------------------------------------ the building (Airie's blueprint)
RP, RD, ZD = 48.0, 21.0, 9.0          # platform, main dome, how far back the dome stands
def exterior():
    P = B.part
    p = P("oceanarium", "Exterior", "y 0 = the plaza deck; the sea is about 3.5 m under it. Main hall radius 20.4 m, middle at z +9; doorway 6 m wide at z -11.6")
    p.cyl(0, -1.2, 0, RP, -.02, RP, "stone_white", 96); wall(p, 0.01, RP, -.02, 0, 0, TAU, "stone_white", 96)
    q = B.Part("_", "_"); q.cyl(0, -1.2, 0, RP, 0, RP, "glass", 48); p.col += [t[0] for t in q.tris["glass"]]
    wall(p, RP, RP+.5, -2.6, -.5, 0, TAU, "pattern", 96); wall(p, RP, RP+.8, -.5, .12, 0, TAU, "stone_white", 96); wall(p, RP-1, RP+.8, -3.0, -2.6, 0, TAU, "stone_dark", 96)
    G = .1; rail(p, [at(RP+.4, a, .12) for a in np.linspace(G, TAU-G, 97)], 1.1)
    for i in range(32):
        a = (i+.5)*TAU/32
        if a > .16 and a < TAU-.16: q = at(RP+.35, a); p.box(q[0]-.24, .1, q[2]-.24, q[0]+.24, 1.35, q[2]+.24, "stone_dark"); p.box(q[0]-.17, 1.35, q[2]-.17, q[0]+.17, 1.8, q[2]+.17, "led_warm"); p.cyl(q[0], 1.8, q[2], .34, 1.95, .1, "copper", 4)
    for n, r in ((24, RP-2.2), (10, 26)):
        for i in range(n): q = at(r, (i+.5)*TAU/n); p.cyl(q[0], -16, q[2], 1.3, -3.6, 1.3, "stone_dark", 14); p.cyl(q[0], -3.6, q[2], 1.3, -2.8, 1.9, "stone_white", 14)
    # the inlay on the plaza: diamonds inside each other
    for k, m in ((8.5, "pattern"), (7.6, "stone_white"), (6.6, "copper"), (6.2, "stone_white"), (4.6, "pattern"), (3.4, "stone_white"), (2.0, "copper")):
        y = .012+.004*(8.5-k); p.face([V(-k, y, -31), V(0, y, -31-k*.72), V(k, y, -31), V(0, y, -31+k*.72)], m, V(0, -9, -31))
    # stairs up to the podium of the main hall
    Y = 1.6
    for i in range(8): z = -21.0+i*.42; p.box(-6.5, 0, z, 6.5, (i+1)*Y/8, z+.42 if i < 7 else -11, "stone_white")
    p.cprism_x(-6.5, 6.5, [(-21.2, 0), (-17.9, Y), (-11, Y), (-11, 0)])
    for s in (-1, 1): p.box(s*6.9-.4, 0, -21.4, s*6.9+.4, 1.0, -17.5, "stone_dark"); p.box(s*6.9-.4, 0, -17.5, s*6.9+.4, 2.4, -11, "stone_dark"); p.box(s*6.9-.45, 1.0, -21.45, s*6.9+.45, 1.1, -17.5, "copper"); p.cbox(s*6.9-.4, 0, -21.4, s*6.9+.4, 2.4, -11)
    hall = mark(p); door = math.asin(3.0/RD)
    wall(p, 0.01, RD+1.2, 0, Y, 0, TAU, "stone_white", 64, True, "tile_dark")
    n = 28; HW = 11.0                                                       # the drum: glass bays between copper-pattern piers
    for i in range(n):
        a0, a1 = (i-.5)*TAU/n, (i+.5)*TAU/n; m = i*TAU/n; front = i in (0, 1, n-1)
        s = mark(p); p.box(-.55, Y, -.5, .55, HW, .5, "stone_dark"); 
        if i % 2 == 0: panel(p, -.35, .35, Y+.8, HW-1, -.5)
        b = at(RD, a1); move(p, shift(b[0], 0, b[2], -a1), s)
        if i != 0: wall(p, RD-.04, RD+.04, Y, HW, a0, a1, "glass", 2, True)
        else: wall(p, RD-.04, RD+.04, 7.4, HW, a0, a1, "glass", 2, True)
        for y in (Y+3.2, Y+6.4):
            if i != 0 or y > 7: wall(p, RD-.08, RD+.1, y, y+.14, a0, a1, "frame", 2)
        for f in (-.17, .17):
            if i != 0: b = at(RD, m+f*TAU/n); p.box(b[0]-.05, Y, b[2]-.05, b[0]+.05, HW, b[2]+.05, "frame")
    wall(p, RD-.6, RD+1.3, HW, HW+.9, 0, TAU, "stone_white", 64); wall(p, RD+1.3, RD+1.36, HW+.1, HW+.3, 0, TAU, "led_warm", 64); wall(p, RD-.3, RD+.6, HW+.9, HW+1.3, 0, TAU, "copper", 64)
    dome(p, RD, 18.5, HW+1.2, 28, 8, tube=.17); dome_col(p, RD, 18.5, HW+1.2, 24, 6)
    move(p, shift(0, 0, ZD), hall)
    # the great arch in front, with the name on it (Label3D "KOPALA OCEANARIUM" at y 13.1, z -15.3)
    zf, zb = -15.0, -11.4; c = lambda r, t, z, ky=1.0: V(r*math.cos(t), Y+2.6+r*ky*math.sin(t), z); Q = np.linspace(0, math.pi, 25)
    for a, b in zip(Q, Q[1:]):
        m = c(5.3, (a+b)/2, (zf+zb)/2)
        for r, mt in ((4.7, "stone_white"), (6.0, "copper")): p.face([c(r, a, zf), c(r, b, zf), c(r, b, zb), c(r, a, zb)], mt, m)
        p.face([c(4.7, a, zf), c(4.7, b, zf), c(6, b, zf), c(6, a, zf)], "pattern", m); p.face([c(4.7, a, zb), c(4.7, b, zb), c(6, b, zb), c(6, a, zb)], "stone_dark", m)
    for r in (4.72, 5.98): bar(p, [c(r, t, zf-.03) for t in Q], .09, "copper", 5)
    bar(p, [c(4.6, t, zf+.3) for t in Q], .06, "led_warm", 4)
    for s in (-1, 1):
        x = s*5.35; p.box(x-.65, Y, zf, x+.65, Y+2.6, zb, "stone_dark"); p.box(x-.66, Y+.7, zf-.04, x+.66, Y+2.2, zf, "pattern"); p.cbox(x-.65, 0, zf, x+.65, 9, zb)
        X = [s*6.3, s*10.2]; x0, x1 = min(X), max(X); p.box(x0, 0, zf+.6, x1, 13.2, zb+1.5, "stone_dark"); panel(p, x0+.5, x1-.5, Y+.6, 11.0, zf+.6); p.box(x0-.2, 13.2, zf+.3, x1+.2, 13.8, zb+1.6, "copper"); p.cbox(x0, 0, zf+.6, x1, 13.2, zb+1.5)
    top = lambda x: 14.6-(x/11.5)**2*2.6                                     # the curved name band
    xs = np.linspace(-10.6, 10.6, 23)
    for a, b in zip(xs, xs[1:]):
        m = V((a+b)/2, 13, -13.5)
        for d0, d1, z, mt in ((-3.0, 0, -15.2, "sign"), (0, .35, -15.35, "copper"), (-3.35, -3.0, -15.35, "copper")):
            A = [V(a, top(a)+d0, z), V(b, top(b)+d0, z), V(b, top(b)+d1, z), V(a, top(a)+d1, z)]; C = [q+V(0, 0, 3.0) for q in A]
            p.face(A, mt, m); p.face([A[2], A[3], C[3], C[2]], mt, m if mt != "copper" or d0 == 0 else m+V(0, 5, 0)); p.face([A[0], A[1], C[1], C[0]], mt, m)
    for a, b in zip(Q[5:20], Q[6:21]):                                        # the spandrel between arch and name band
        A = [c(5.9, a, zf+.1), c(5.9, b, zf+.1)]; p.face([A[0], A[1], V(A[1][0], top(A[1][0])-3.2, zf+.1), V(A[0][0], top(A[0][0])-3.2, zf+.1)], "stone_white", V(0, 9, -10))
    # the two small halls
    for s in (-1, 1):
        k = mark(p); r = 8.6; wall(p, 0.01, r+.8, 0, .5, 0, TAU, "stone_white", 40, True); wall(p, r-1.7, r-1.6, .5, 5.2, 0, TAU, "glass", 28, True)
        for i in range(14): a = i*TAU/14; b0, b1, b2 = at(r-1.6, a, .5), at(r-1.4, a, 3.4), at(r+.5, a, 5.4); bar(p, [b0, b1, b2], [.28, .24, .2], "copper", 6)
        wall(p, r-1.7, r+1.0, 5.2, 5.9, 0, TAU, "stone_white", 40, True); wall(p, r+1.0, r+1.04, 5.3, 5.42, 0, TAU, "led_warm", 40); wall(p, r-.4, r+.3, 5.9, 6.25, 0, TAU, "copper", 40); dome(p, r, 6.8, 6.2, 18, 5, tube=.11); dome_col(p, r, 6.8, 6.2, 16, 4); move(p, shift(s*36.0, 0, -1.0), k)
    # the shells: long white petals that rise beside the entrance and sweep back round the dome
    for s in (-1, 1):
        for (E0, C1, C2, E1, w, tilt) in ((V(12.2, 1.0, -14.5), V(17, 23, -17), V(28, 35, -4), V(30, 25, 20), 7.4, -.50), (V(13.4, .7, -13.8), V(23, 15, -17), V(39, 26, -5), V(38, 16, 17), 7.2, -.34), (V(14.6, .4, -13.0), V(28, 7, -15), V(46, 16, -4), V(41, 8.5, 13), 5.8, -.18)):
            C = lambda u: (1-u)**3*E0+3*u*(1-u)**2*C1+3*u*u*(1-u)*C2+u**3*E1
            def pt(u, v, off=0.0):
                t = C(min(u+.01, 1))-C(max(u-.01, 0)); t /= np.linalg.norm(t); o = V(tilt, .42, .8); o = o-t*np.dot(o, t); o /= np.linalg.norm(o); side = np.cross(t, o); W = w*(math.sin(math.pi*min(u, .999)**.62)**.62*.96+.06*(1-u))
                q = C(u)+side*W*v+o*((1-v*v)*W*.42+off-W*.1); return V(q[0]*s, max(q[1], .1), q[2])
            U = np.linspace(0, 1, 23); Z = np.linspace(-1, 1, 9); mid = lambda q: V(s*tilt, .42, .8)
            grid(p, lambda u, v: pt(u, v, .28*(1-v*v)+.05), U, Z, "shell", mid); grid(p, lambda u, v: pt(u, v), U, Z, "shell_in", lambda q: -mid(q))
            for v in (-1, 1): bar(p, [pt(u, v) for u in U], .2, "shell", 6)
            for v in (-.6, -.2, .2, .6): bar(p, [pt(u, v, -.06) for u in U[2:-1]], .07, "copper", 4)
    # the pier
    p = P("pier_20m", "Exterior", "along -Z from 0 to -20; joins the platform's front at z -47.6, deck at y 0"); p.box(-4, -.5, -20, 4, 0, 0, "wood"); p.cbox(-4, -.5, -20, 4, 0, 0); p.box(-1.2, 0, -20, 1.2, .01, 0, "pattern")
    for x in (-1.35, 1.2): p.box(x, 0, -20, x+.15, .014, 0, "copper")
    for i in range(40): p.box(-4, .0, -.5*i-.02, -1.35, .004, -.5*i, "sign"); p.box(1.35, .0, -.5*i-.02, 4, .004, -.5*i, "sign")
    for s in (-1, 1):
        rail(p, [V(s*3.8, 0, z) for z in np.linspace(0, -20, 9)], 1.1)
        for z in (-.6, -10, -19.4): p.box(s*3.85-.3, 0, z-.3, s*3.85+.3, 1.4, z+.3, "stone_dark"); p.box(s*3.85-.22, 1.4, z-.22, s*3.85+.22, 1.95, z+.22, "led_warm"); p.cyl(s*3.85, 1.95, z, .42, 2.15, .1, "copper", 4)
        for z in (-4, -16): p.cyl(s*3.2, -14, z, .4, -.5, .4, "stone_dark", 10)
    p = P("ferry", "Exterior", "24 m catamaran, waterline at y 0, bow at -Z")
    for s in (-1, 1):
        x = s*2.7; prof = lambda z: 1.05*min(1.0, max(.03, (z+12.5)/7))**.6; Zs = np.linspace(-12.5, 11, 14)
        for sd in (-1, 1): grid(p, lambda z, k: V(x+sd*prof(z)*[.35, .8, 1.0][int(k)], [-.9, .1, 1.7+.5*max(0, -z-5)/7][int(k)], z), Zs, [0, 1, 2], "hull", lambda q, x=x: V(q[0]-x, 0, 0)); grid(p, lambda z, k: V(x+sd*(prof(z)+.02), .75+.35*k+.3*max(0, -z-5)/7, z), Zs, [0, 1], "hull_blue", lambda q, x=x: V(q[0]-x, 0, 0))
        p.box(x-1.05, -.9, 10.9, x+1.05, 1.7, 11, "hull")
    p.box(-3.7, 1.4, -8, 3.7, 1.75, 11, "hull"); p.cbox(-3.7, 1.4, -8, 3.7, 1.75, 11); p.prism_x(-3.3, 3.3, [(-7, 1.75), (8.5, 1.75), (8.2, 4.2), (-4.4, 4.2)], "hull"); p.prism_x(-3.34, 3.34, [(-6.0, 2.5), (8.0, 2.5), (7.9, 3.6), (-4.85, 3.6)], "sign"); p.box(-3.5, 4.2, -4.6, 3.5, 4.35, 9.5, "hull_blue"); p.prism_x(-2.3, 2.3, [(-3.4, 4.35), (3, 4.35), (2.8, 6.4), (-2.0, 6.4)], "hull"); p.prism_x(-2.34, 2.34, [(-2.95, 5.0), (2.6, 5.0), (2.5, 5.9), (-2.35, 5.9)], "sign"); p.box(-2.5, 6.4, -2.6, 2.5, 6.52, 3.4, "hull_blue"); bar(p, [V(0, 6.5, 1), V(0, 9.4, 1.6)], [.1, .04], "hull", 6); bar(p, [V(-1, 8.2, 1.35), V(1, 8.2, 1.35)], .04, "hull", 5); p.cbox(-3.3, 1.75, -6, 3.3, 4.35, 8.5)
    for s in (-1, 1):
        rail(p, [V(s*3.6, 4.35, z) for z in np.linspace(3.4, 9.3, 4)], 1.0, glass=False)
        for z in (-1, 5): m0 = mark(p); p.torus(0, 0, 0, .34, .09, "coral_orange", 14, 5); move(p, lambda v, s=s, z=z: V(s*3.42+v[1], 3.05+v[0], z+v[2]), m0)

def write(name, build, title):
    B.PARTS.clear(); build(); g = Kit(); g.j["asset"]["generator"] = "JOKACHI Labs ocean kit"; g.j["scenes"][0]["name"] = name; g.materials(); x, rows, tot = 0.0, [], 0
    for p in B.PARTS:
        for m in list(p.tris):                                              # slivers with no area carry no light
            p.tris[m] = [t for t in p.tris[m] if np.isfinite(np.asarray(t[1], float)).all() and np.linalg.norm(np.cross(t[0][1]-t[0][0], t[0][2]-t[0][0])) > 1e-6]
        pts = np.concatenate([t[0] for tr in p.tris.values() for t in tr]); lo, hi = pts.min(0), pts.max(0); t = sum(len(v) for v in p.tris.values()); d = hi-lo; tot += t
        g.add_part(p, [float(round(x-lo[0], 3)), 0.0, 0.0]); x += float(d[0])+2.0; rows.append(f"| `{p.name}` | {p.cat} | {d[0]:.1f} x {d[1]:.1f} x {d[2]:.1f} | {t} | {len(p.col)} | {p.note} |")
    g.save(OUT/f"{name}.glb"); print(name, len(rows), "parts", tot, "triangles", (OUT/f"{name}.glb").stat().st_size//1024, "KB")
    return ["", f"## {title}: `{name}.glb`", "", "| Part | Group | Size (m) | Tris | Col tris | Notes |", "|---|---|---|---|---|---|", *rows]
def main():
    OUT.mkdir(parents=True, exist_ok=True)
    L = ["# Kopala Oceanarium kit", "", "Made by tools/oceankit/build_ocean_kit.py from Airie's pictures. Front = -Z, pivot bottom middle. `ocean` = tank water (swap for FishKit.water())."]
    L += write("ocean_kit", lambda: (modules(), furniture()), "Modules and furniture"); L += write("ocean_exterior", exterior, "The building")
    (OUT/"PARTS.md").write_text("\n".join(L)+"\n")
if __name__ == "__main__": main()
