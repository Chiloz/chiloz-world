#!/usr/bin/env python3
"""KOPALA ROAD KIT (2026-12-22), from Josaphat's / Airie's road pictures. Writes into godot/world/roadkit/:

  road_kit.glb       street furniture: lamp, bus shelter, bench, bin, bollard, signs, drain, manhole, speed hump, tree pit,
                     guard rail, marker post, roundabout island (PARTS.md lists them)
  asphalt / paving / kerb / soil  *_a.jpg (colour) and *_n.png (normal): seamless, drawn here, no downloads

The roads themselves are not parts: they bend and climb, so scripts/world/roadnet.gd sweeps the cross-section along the plan.

    python3 tools/roadkit/build_road_kit.py            (needs numpy, scipy, pillow)

Metres, Y up. Street furniture: pivot at the bottom middle, the road is at -Z.
"""
import math, sys
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.spatial import cKDTree
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent/"villakit"))
import build_villa_kit as B
OUT = HERE.parent.parent/"godot/world/roadkit"

B.MATS = {   # sRGB, metallic, roughness, metres per texture tile
    "metal_dark":  [(44, 47, 51), .6, .45, 1.0],
    "steel":       [(150, 154, 158), .75, .4, 1.0],
    "wood_slat":   [(166, 104, 58), 0.0, .7, 1.0],
    "concrete":    [(168, 160, 148), 0.0, .92, 1.0],
    "stone_wall":  [(152, 128, 104), 0.0, .95, 2.0],
    "glass":       [(176, 205, 212), 0.0, .06, 1.0],
    "paint_white": [(236, 234, 226), 0.0, .55, 1.0],
    "paint_yellow":[(240, 178, 34), 0.0, .6, 1.0],
    "paint_red":   [(190, 34, 30), 0.0, .5, 1.0],
    "paint_green": [(24, 92, 62), 0.0, .5, 1.0],
    "rubber":      [(34, 35, 37), 0.0, .9, 1.0],
    "soil":        [(98, 66, 44), 0.0, 1.0, 1.0],
    "grass":       [(86, 118, 50), 0.0, 1.0, 1.0],
    "led_warm":    [(255, 214, 150), 0.0, .4, 1.0],
}
B.MAT_NAMES = list(B.MATS)
part = B.part

# ------------------------------------------------------------------------------------------------ textures
N = 1024
def noise(scale, seed): return B.noise(N, scale, seed)
def cells(count, seed):
    """seamless cells: distance to the nearest and second nearest point, and which one"""
    r = np.random.default_rng(seed); p = r.random((count, 2))*N
    y, x = np.mgrid[0:N, 0:N]
    d, i = cKDTree(p, boxsize=N).query(np.c_[x.ravel()+.5, y.ravel()+.5], k=2)
    return d[:, 0].reshape(N, N), d[:, 1].reshape(N, N), i[:, 0].reshape(N, N)
def normal(h, strength):
    dx = (np.roll(h, -1, 1)-np.roll(h, 1, 1))*strength; dy = (np.roll(h, -1, 0)-np.roll(h, 1, 0))*strength
    n = np.dstack([-dx, dy, np.ones_like(h)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
    return ((n*.5+.5)*255).round().astype(np.uint8)
def save(name, col, h, strength):
    Image.fromarray(np.clip(col, 0, 255).astype(np.uint8)).save(OUT/f"{name}_a.jpg", quality=90)
    Image.fromarray(normal(h, strength)).save(OUT/f"{name}_n.png")
def tone(rgb, k): return np.array(rgb, float)[None, None]*k[..., None]

def asphalt():                                          # 3 m a tile: bitumen with small stones worn bare, some light, some brown
    d1, d2, i = cells(52000, 1); r = np.random.default_rng(2)
    size = r.uniform(.7, 2.6, 52000)[i]; stone = np.clip((size-d1)/.9, 0, 1)
    shade = r.uniform(.75, 1.75, 52000)[i]; warm = (r.random(52000) < .22)[i]
    k = 1+.05*noise(5, 3)+.04*noise(60, 4)
    col = tone((58, 58, 60), k*(1-stone)+k*shade*stone)
    col[..., 0] *= 1+.10*warm*stone; col[..., 2] *= 1-.12*warm*stone
    save("asphalt", col, stone*.8+.15*noise(120, 5), 1.1)

def paving():                                           # 2 m a tile: 8 courses of worn stone blocks, warm grey to taupe
    r = np.random.default_rng(7); k = np.zeros((N, N, 3)); h = np.zeros((N, N)); y, x = np.mgrid[0:N, 0:N]
    rows = 8; rh = N//rows; g = 5
    pal = np.array([(151, 136, 122), (166, 150, 134), (139, 127, 117), (174, 158, 141), (128, 116, 107), (158, 139, 121)], float)
    for row in range(rows):
        cuts = [0]
        while cuts[-1] < N:
            w = int(r.integers(95, 215)); w = N-cuts[-1] if N-cuts[-1]-w < 95 else w; cuts.append(cuts[-1]+w)
        off = int(r.integers(N))
        for a, b in zip(cuts, cuts[1:]):
            c = pal[r.integers(len(pal))]*r.uniform(.93, 1.07); up = r.uniform(.85, 1)
            yy, xx = np.mgrid[0:rh, 0:b-a]
            e = np.minimum(np.minimum(xx, b-a-1-xx), np.minimum(yy, rh-1-yy)).astype(float)
            t = np.clip((e-g*.5)/6, 0, 1); cols = (np.arange(a, b)+off) % N; ix = np.ix_(np.arange(row*rh, row*rh+rh), cols)
            k[ix] = np.array((92, 84, 76))*(1-t[..., None])+c*t[..., None]; h[ix] = t*up
    m = 1+.055*noise(22, 8)+.045*noise(110, 9)+.05*noise(3, 10)
    pits = np.clip(noise(150, 11)-1.7, 0, 1)
    save("paving", k*m[..., None]*(1-.35*pits[..., None]), h+.06*noise(90, 12)-.3*pits, 3.0)

def kerb():                                             # 1 m a tile along the road (image rows), a joint at the end of each stone
    y = np.mgrid[0:N, 0:N][0]; e = np.minimum(y, N-1-y); t = np.clip((e-3)/9, 0, 1)
    pits = np.clip(noise(130, 21)-1.5, 0, 1)
    k = (1+.05*noise(6, 22)+.05*noise(90, 23))*(1-.3*pits)*(.55+.45*t)
    save("kerb", tone((186, 172, 154), k), t+.08*noise(110, 24)-.4*pits, 2.2)

def soil():                                             # 3 m a tile: Copperbelt red, gravel in it
    d1, d2, i = cells(9000, 31); r = np.random.default_rng(32)
    size = np.where(r.random(9000) < .45, r.uniform(1.5, 7.5, 9000), 0)[i]; stone = np.clip((size-d1)/2.0, 0, 1)
    shade = r.uniform(.75, 1.35, 9000)[i]; k = 1+.05*noise(5, 33)+.06*noise(45, 34)+.05*noise(200, 35)
    col = tone((158, 88, 54), k)*(1-stone[..., None])+tone((168, 118, 88), k*shade)*stone[..., None]
    save("soil", col, stone+.22*noise(70, 36), 2.0)

# ------------------------------------------------------------------------------------------------ the parts
def tube(p, pts, r, mat, n=8):
    """a round bar along a line of points (r: one radius or one for each point)"""
    P = [np.array(q, float) for q in pts]; r = [r]*len(P) if np.isscalar(r) else r; rings = []
    for i, q in enumerate(P):
        t = P[min(i+1, len(P)-1)]-P[max(i-1, 0)]; t /= np.linalg.norm(t)
        u = np.cross(t, [1, 0, 0]) if abs(t[0]) < .9 else np.cross(t, [0, 1, 0]); u /= np.linalg.norm(u); v = np.cross(t, u)
        rings.append([q+(u*math.cos(a)+v*math.sin(a))*r[i] for a in np.arange(n)*2*math.pi/n])
    for i in range(len(P)-1):
        c = (P[i]+P[i+1])/2
        for k in range(n): p.face([rings[i][k], rings[i][(k+1) % n], rings[i+1][(k+1) % n], rings[i+1][k]], mat, c)
    p.face(rings[0], mat, P[1]); p.face(rings[-1], mat, P[-2])

def ring(p, r0, r1, y0, y1, mat, n=32, inner=True):
    """a flat-topped ring (kerb, low wall)"""
    A = np.arange(n+1)*2*math.pi/n; pt = lambda r, y, a: np.array([r*math.cos(a), y, r*math.sin(a)])
    for a, b in zip(A, A[1:]):
        m = (a+b)/2; c = pt((r0+r1)/2, (y0+y1)/2, m)
        p.face([pt(r1, y0, a), pt(r1, y0, b), pt(r1, y1, b), pt(r1, y1, a)], mat, c)
        p.face([pt(r0, y1, a), pt(r0, y1, b), pt(r1, y1, b), pt(r1, y1, a)], mat, c)
        if inner: p.face([pt(r0, y0, a), pt(r0, y0, b), pt(r0, y1, b), pt(r0, y1, a)], mat, c)

def dome(p, r, y0, y1, mat, n=28, m=5):
    f = lambda t: (r*t, y0+(y1-y0)*(1-t*t)); A = np.arange(n+1)*2*math.pi/n; low = np.array([0, y0-5, 0])
    for a, b in zip(A, A[1:]):
        for i in range(m):
            (r0, h0), (r1, h1) = f(i/m), f((i+1)/m)
            q = [np.array([R*math.cos(w), h, R*math.sin(w)]) for R, h, w in ((r0, h0, a), (r1, h1, a), (r1, h1, b), (r0, h0, b))]
            p.face(q if i else [q[0], q[1], q[2]], mat, low)

def plate(p, pts, z0, z1, mat, edge="metal_dark"):
    """a sign plate: outline in x, y; the face looks at -Z"""
    A = [(x, y, z0) for x, y in pts]; C = [(x, y, z1) for x, y in pts]; n = len(pts)
    c = np.mean(A+C, axis=0); p.face(A, mat, c); p.face(C, edge, c)
    for i in range(n): p.face([A[i], A[(i+1) % n], C[(i+1) % n], C[i]], edge, c)
def poly(cx, cy, r, n, turn=0.0): return [(cx+r*math.cos(turn+i*2*math.pi/n), cy+r*math.sin(turn+i*2*math.pi/n)) for i in range(n)]

def furniture():
    p = part("street_lamp", "Street", "arm towards the road (-Z), light at y 6.02, z -1.5")
    p.cyl(0, 0, 0, .21, .1, .21, "concrete", 12); p.cyl(0, .1, 0, .15, .95, .12, "metal_dark", 12); p.cyl(0, .95, 0, .135, 1.03, .135, "metal_dark", 12)
    arm = [(0, 1.03, 0), (0, 5.2, 0)]+[(0, 5.2+.92*math.sin(a), -.92*(1-math.cos(a))) for a in np.linspace(.3, math.pi/2, 5)]+[(0, 6.13, -1.2)]
    tube(p, arm, [.085, .06]+[.05]*5+[.045], "metal_dark")
    p.prism_x(-.15, .15, [(-1.12, 6.06), (-1.12, 6.19), (-1.45, 6.22), (-1.86, 6.12), (-1.86, 6.07)], "metal_dark")
    p.box(-.115, 6.035, -1.8, .115, 6.06, -1.2, "led_warm")
    p.cbox(-.13, 0, -.13, .13, 6, .13); p.empty("LIGHT", (0, 6.0, -1.5), (.2, .1, .5))

    p = part("guard_rail_4m", "Street", "along X, 4 m; the rail looks at -Z")
    for x in (.5, 2.5):
        p.box(x-.09, -.5, .06, x+.09, .82, .24, "wood_slat"); p.box(x-.07, .5, -.02, x+.07, .74, .06, "steel")
    prof = [(-.02, .46), (-.07, .50), (-.07, .56), (-.03, .60), (-.07, .64), (-.07, .70), (-.02, .74)]
    for a, b in zip(prof, prof[1:]):
        for dz, away in ((0, 1), (.012, -1)):
            q = [(0, a[1], a[0]+dz), (4, a[1], a[0]+dz), (4, b[1], b[0]+dz), (0, b[1], b[0]+dz)]
            p.face(q, "steel", np.mean(q, axis=0)+[0, 0, .1*away])
    p.cbox(0, 0, -.07, 4, .82, .2)

    p = part("marker_post", "Street", "white post with a reflector for country bends")
    p.prism_x(-.06, .06, [(-.05, -.3), (.05, -.3), (.05, 1.0), (-.05, .93)], "paint_white")
    p.box(-.062, .68, -.052, .062, .84, -.05, "paint_red"); p.box(-.064, .56, -.056, .064, .62, .056, "metal_dark")

    p = part("bus_shelter", "Street", "4.0 x 1.7 m, open to the road (-Z)")
    for x in (-1.95, 1.95):
        for z in (-.6, .75):
            p.box(x-.05, 0, z-.05, x+.05, 2.35, z+.05, "metal_dark"); p.box(x-.1, 0, z-.1, x+.1, .04, z+.1, "metal_dark")
        p.box(x-.01, .25, -.55, x+.01, 2.15, .7, "glass"); p.box(x-.03, .18, -.55, x+.03, .25, .7, "metal_dark"); p.box(x-.03, 2.15, -.55, x+.03, 2.22, .7, "metal_dark")
    for a, b in ((-1.9, -.65), (-.61, .61), (.65, 1.9)):
        p.box(a, .25, .74, b, 2.15, .76, "glass"); p.box(a, .18, .72, b, .25, .78, "metal_dark"); p.box(a, 2.15, .72, b, 2.22, .78, "metal_dark")
    for x in (-.63, .63): p.box(x-.02, .18, .72, x+.02, 2.22, .78, "metal_dark")
    arc = [(z, 2.35+.34*math.cos((z+.02)/1.05*1.25)) for z in np.linspace(-1.05, 1.0, 9)]
    for (z0, y0), (z1, y1) in zip(arc, arc[1:]): p.prism_x(-2.2, 2.2, [(z0, y0), (z1, y1), (z1, y1+.06), (z0, y0+.06)], "metal_dark")
    for x in (-1.95, 0, 1.95): p.box(x-.04, 2.35, -.6, x+.04, 2.42, .8, "metal_dark")
    p.box(-1.2, 2.37, -.1, 1.2, 2.41, .1, "led_warm")
    for z in (.28, .42, .56): p.box(-1.3, .46, z-.055, 1.3, .5, z+.055, "wood_slat")
    for x in (-1.1, 0, 1.1): p.box(x-.03, 0, .3, x+.03, .46, .54, "metal_dark")
    p.cbox(-2, 0, .7, 2, 2.4, .8); p.cbox(-2, 0, -.6, -1.9, 2.4, .7); p.cbox(1.9, 0, -.6, 2, 2.4, .7); p.cbox(-1.3, 0, .22, 1.3, .5, .62); p.cbox(-2.2, 2.4, -1.05, 2.2, 2.75, 1.0)

    p = part("bench", "Street", "1.8 m, you sit looking at -Z")
    for x in (-.75, .75):
        p.prism_x(x-.03, x+.03, [(-.26, 0), (-.18, 0), (-.16, .4), (-.24, .4)], "metal_dark"); p.prism_x(x-.03, x+.03, [(.2, 0), (.28, 0), (.24, .4), (.16, .4)], "metal_dark")
        p.box(x-.03, .4, -.26, x+.03, .44, .24, "metal_dark"); p.prism_x(x-.03, x+.03, [(.18, .44), (.24, .44), (.36, .92), (.31, .92)], "metal_dark")
        p.box(x-.035, .62, -.24, x+.035, .66, .2, "metal_dark"); p.box(x-.025, .44, -.24, x+.025, .62, -.19, "metal_dark")
    for z in (-.2, -.09, .02, .13): p.box(-.9, .44, z-.047, .9, .48, z+.047, "wood_slat")
    for y in (.56, .69, .82): s = .2+(y-.44)*.25; p.box(-.9, y-.047, s-.035, .9, y+.047, s-.0, "wood_slat")
    p.cbox(-.9, 0, -.26, .9, .48, .24); p.cbox(-.9, .48, .18, .9, .92, .34)

    p = part("bin", "Street")
    p.cyl(0, 0, 0, .27, .07, .27, "metal_dark", 16); p.cyl(0, .07, 0, .24, .8, .24, "metal_dark", 16)
    for i in range(16):
        a = i*2*math.pi/16; c, s = math.cos(a), math.sin(a); t = np.array([-s, 0, c])*.037; o = np.array([c, 0, s])
        q = [o*.243-t, o*.243+t, o*.275+t, o*.275-t]; lo = [v+[0, .1, 0] for v in q]; hi = [v+[0, .76, 0] for v in q]; m = np.mean(lo+hi, axis=0)
        p.face(hi, "wood_slat", m)
        for k in range(4): p.face([lo[k], lo[(k+1) % 4], hi[(k+1) % 4], hi[k]], "wood_slat", m)
    for i in range(4): a = i*math.pi/2+.785; x, z = .23*math.cos(a), .23*math.sin(a); p.box(x-.02, .8, z-.02, x+.02, .98, z+.02, "metal_dark")
    p.cyl(0, .98, 0, .28, 1.02, .28, "metal_dark", 16); p.cyl(0, 1.02, 0, .28, 1.07, .16, "metal_dark", 16); p.cbox(-.25, 0, -.25, .25, 1.05, .25)

    p = part("bollard", "Street")
    p.cyl(0, 0, 0, .11, .06, .11, "metal_dark", 12); p.cyl(0, .06, 0, .08, .62, .08, "metal_dark", 12); p.cyl(0, .62, 0, .083, .74, .083, "paint_yellow", 12)
    p.cyl(0, .74, 0, .08, .88, .08, "metal_dark", 12); p.cyl(0, .88, 0, .08, .94, .04, "metal_dark", 12); p.cbox(-.09, 0, -.09, .09, .92, .09)

    def pole(p, h): p.cyl(0, 0, .03, .032, h, .032, "metal_dark", 8); p.cbox(-.04, 0, -.01, .04, h, .07)
    p = part("sign_stop", "Street"); pole(p, 2.75)
    plate(p, poly(0, 2.4, .36, 8, math.pi/8), -.03, -.005, "paint_white"); plate(p, poly(0, 2.4, .325, 8, math.pi/8), -.036, -.03, "paint_red")
    p = part("sign_yield", "Street"); pole(p, 2.65)
    plate(p, poly(0, 2.3, .44, 3, -math.pi/2), -.03, -.005, "paint_red"); plate(p, poly(0, 2.3, .28, 3, -math.pi/2), -.036, -.03, "paint_white")
    p = part("sign_round", "Street", "speed limit: the game writes the number"); pole(p, 2.7)
    plate(p, poly(0, 2.35, .33, 24), -.03, -.005, "paint_red"); plate(p, poly(0, 2.35, .25, 24), -.036, -.03, "paint_white")
    p = part("sign_name", "Street", "street name plate, 1.7 x 0.36 m: the game writes the name")
    for x in (-.7, .7): p.cyl(x, 0, .03, .03, 1.99, .03, "metal_dark", 8)
    p.box(-.87, 2.0, -.03, .87, 2.4, .09, "paint_white"); p.box(-.84, 2.03, -.036, .84, 2.37, -.03, "paint_green"); p.box(-.84, 2.03, .09, .84, 2.37, .096, "paint_green"); p.cbox(-.75, 0, -.02, -.65, 2.4, .06); p.cbox(.65, 0, -.02, .75, 2.4, .06)

    p = part("storm_drain", "Street", "lies in the gutter, long side along X")
    p.box(-.34, 0, -.13, .34, .012, .13, "rubber")
    for z in (-.12, .12): p.box(-.36, .0, z-.022, .36, .024, z+.022, "metal_dark")
    for x in np.linspace(-.34, .34, 10): p.box(x-.014, .012, -.098, x+.014, .024, .098, "metal_dark")
    p = part("manhole", "Street")
    p.cyl(0, 0, 0, .39, .012, .385, "metal_dark", 24); p.cyl(0, .012, 0, .33, .018, .325, "steel", 24, (.42, .42, .43))
    for i in range(-3, 4):
        w = math.sqrt(max(.0, .3**2-(i*.085)**2)); p.box(-w, .018, i*.085-.014, w, .024, i*.085+.014, "metal_dark")
    p = part("speed_hump_1m", "Street", "1 m across the road (X), 0.9 m along it; 6 make a lane pair, every second one yellow")
    prof = [(-.45, 0), (.45, 0), (.3, .05), (.12, .07), (-.12, .07), (-.3, .05)]
    p.prism_x(0, .5, prof, "rubber"); p.prism_x(.5, 1, prof, "paint_yellow"); p.cprism_x(0, 1, prof)
    p = part("tree_pit", "Street", "1.1 m square stone frame with soil; a tree stands in the middle")
    for a, b, c, d in ((-.55, -.55, .55, -.44), (-.55, .44, .55, .55), (-.55, -.44, -.44, .44), (.44, -.44, .55, .44)): p.box(a, -.1, b, c, .045, d, "concrete")
    p.box(-.44, -.1, -.44, .44, .015, .44, "soil")

    p = part("roundabout_island", "Street", "4 m radius: kerb, grass, a low stone ring and a bed for a tree")
    ring(p, 3.78, 4.0, -.2, .15, "concrete", 48); ring(p, 2.4, 2.72, .1, .62, "stone_wall", 40); ring(p, 2.36, 2.76, .62, .69, "concrete", 40)
    A = np.arange(49)*2*math.pi/48; pt = lambda r, y, a: np.array([r*math.cos(a), y, r*math.sin(a)])
    for a, b in zip(A, A[1:]): p.face([pt(2.7, .3, a), pt(3.8, .13, a), pt(3.8, .13, b), pt(2.7, .3, b)], "grass", np.array([0, -5, 0]))
    dome(p, 2.42, .52, .95, "soil")
    for i in range(16):                                                 # collision: a ring you cannot drive or walk through by accident
        a, b = i*math.pi/8, (i+1)*math.pi/8; t = B.Part("_", "_"); base = [pt(4.0, -.2, a), pt(4.0, -.2, b), pt(3.8, .15, b), pt(3.8, .15, a)]
        t.face(base, "glass", np.zeros(3)); t.face([pt(3.8, .15, a), pt(3.8, .15, b), pt(2.72, .3, b), pt(2.72, .3, a)], "glass", np.array([0, -5, 0]))
        t.face([pt(2.72, .3, a), pt(2.72, .3, b), pt(2.72, .69, b), pt(2.72, .69, a)], "glass", np.zeros(3)); t.face([pt(2.72, .69, a), pt(2.72, .69, b), np.array([0, .95, 0])], "glass", np.array([0, -5, 0]))
        p.col += [q[0] for q in t.tris["glass"]]

def main():
    OUT.mkdir(parents=True, exist_ok=True)
    asphalt(); paving(); kerb(); soil()
    furniture(); g = B.GLB(); g.j["asset"]["generator"] = "JOKACHI Labs road kit"; g.j["scenes"][0]["name"] = "road_kit"; g.materials()
    x, rows, tot = 0.0, [], 0
    for p in B.PARTS:
        lo, hi, t, c = B.stats(p); g.add_part(p, [float(round(x-lo[0], 3)), 0.0, 0.0]); x += float(hi[0]-lo[0])+1.5; d = hi-lo; tot += t
        rows.append(f"| `{p.name}` | {d[0]:.2f} x {d[1]:.2f} x {d[2]:.2f} | {t} | {c} | {p.note} |")
    g.save(OUT/"road_kit.glb")
    (OUT/"PARTS.md").write_text("\n".join(["# Road kit parts list", "", f"{len(B.PARTS)} parts, {tot} triangles, {len(B.MATS)} materials. Made by tools/roadkit/build_road_kit.py. Pivot bottom middle, the road is at -Z.", "",
        "| Part | Size (m) | Tris | Col tris | Notes |", "|---|---|---|---|---|", *rows])+"\n")
    print(len(B.PARTS), "parts", tot, "triangles")
if __name__ == "__main__": main()
