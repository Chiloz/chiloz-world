from sculpt import *
import os
SHEETS = os.environ.get("STAFF_SHEETS", "/home/claude/sheets/JOKACHI BUILDING STAFF")
def crop(name, x0, y0, x1, y1, w=256, key=None):
    """a piece of a sheet; coordinates as on the 1500 px wide sheet"""
    from PIL import Image
    f = [f for f in sorted(os.listdir(SHEETS)) if f.startswith(name)][0]; im = Image.open(os.path.join(SHEETS, f)).convert("RGB"); k = im.width/1500
    im = im.crop([int(v*k) for v in (x0, y0, x1, y1)]); im = im.resize((w, max(8, int(w*(y1 - y0)/(x1 - x0)))), Image.LANCZOS)
    if key:                                        # keep only what differs from the key colour
        a = np.asarray(im).astype(float); d = np.abs(a - A([int(key[i:i+2], 16) for i in (1, 3, 5)])).max(2); im = Image.fromarray(np.dstack([a.astype(np.uint8), (np.clip((d - 26)/26, 0, 1)*255).astype(np.uint8)]), "RGBA")
    return im
CAST = {}
def who(px, m, tri=1.0):
    def d(fn):
        def go():
            c = Char(fn.__name__, px, m); c.meta["tri"] = tri; fn(c); return c
        CAST[fn.__name__] = go; return go
    return d
def torso(c, hip, spine, head=None):
    c.bone("hips", "root", (0, hip, 0)); c.bone("spine", "hips", (0, spine, 0))
    if head: c.bone("head", "spine", head if isinstance(head, tuple) else (0, head, 0))
    return ("y", "hips", "spine", hip - 5, spine + 15)

@who(475, 1.12)
def mwaisi(c):
    CU, CD, OR, CR, VE, GO = "#c8703a", "#a85426", "#d9692f", "#f2dcc4", "#6d1f35", "#d9992b"
    B = torso(c, 80, 130, (0, 232, 0))
    bell = lathe([(0, 424), (34, 421), (58, 408), (72, 382), (78, 345), (86, 308), (102, 276), (124, 254), (137, 244), (136, 234), (122, 234), (60, 262), (0, 268)])
    c.add(bell, CU, "head", "metal", e=10); c.add(tor((0, 268, 0), 107, 4.5), CD, "head", "metal"); c.add(tor((0, 240, 0), 131, 6), CU, "head", "metal")
    c.add(lathe([(0, 432), (20, 430), (24, 424), (22, 418), (0, 416)]), CD, "head", "metal"); c.add(tor((0, 450, 0), 22, 7.5, 2), CU, "head", "metal")
    c.eyes(bell, 34, 346, 27, "#5a2f16", CU, sink=.45); c.brows(bell, 34, 386, 15, 4.5, "#3b1d12", -3, 6); c.smile(bell, 0, 315, 33, 25, top=.35)
    c.bone("clapper", "head", (0, 268, 40)); c.add(cap((0, 275, 40), (0, 234, 84), 6), CD, "clapper", "metal"); c.add(ell(0, 224, 88, 25), GO, "clapper", "metal")
    body = lathe([(0, 236), (34, 234), (50, 218), (66, 190), (82, 150), (95, 112), (90, 80), (66, 58), (0, 50)][::-1], sz=.9)
    c.add(body.on(half(1, 128)), OR, B); belly = body.grow(2); c.add(belly.on(lambda p: np.minimum(p[:, 1] - 128, np.maximum(np.abs(p[:, 0]) - 34, 10 - p[:, 2])), 3), CR, B)
    open_ = lambda p: np.maximum(np.abs(p[:, 0]) - (16 + (222 - p[:, 1])*.16), -p[:, 2])
    slit = lambda p: np.maximum(np.abs(p[:, 0]) - (150 - p[:, 1])*.3, p[:, 2])
    reg = lambda p: np.maximum.reduce([112 - p[:, 1], p[:, 1] - 226, -open_(p), -slit(p)])
    c.add(body.grow(6).on(reg, 3), VE, B, "cloth"); c.add(edge(body.grow(5), reg, 3.0), GO, B, "metal", e=5)
    for x in (-1, 1):
        for y in (184, 154): c.add(ell(x*(34 + (184 - y)*.2), y, c.zon(body.grow(6), x*40, y), 8, 8, 5), GO, B, "metal")
    for s, x in (("R", -1), ("L", 1)):
        c.leg(s, x*48, 92, 34, (36, 31, 26), OR); c.foot(s, x*52, 41, 56, 44, OR, 12); c.add(slab(x*52, 12, 42, 57, 0, 8), "#5d2a1a", "foot_" + s)
        c.arm(s, (x*62, 200, 0), (x*102, 168, 0), (x*124, 132, 6), (25, 23, 20), OR, CR, 27, sleeve=None); c.add(tor((x*120, 140, 5), 17, 9).rot(-x*30, (x*120, 140, 5), 2), CR, "hand_" + s)

@who(350, .95)
def glitchi(c):
    B1, B2, PK, YE, DK = "#38b8ff", "#1f8fe8", "#ff2fae", "#ffe52e", "#41508f"
    c.bone("hips", "root", (0, 150, 0)); c.bone("spine", "hips", (0, 170, 0)); c.bone("head", "spine", (0, 190, 0))
    dome = lathe([(0, 330), (46, 326), (78, 306), (98, 272), (103, 232), (106, 200), (112, 176), (104, 158), (70, 156), (0, 164)][::-1])
    fr = lambda p, d0=dome: d0.f(p) - 4.5*np.cos(np.arctan2(p[:, 0], p[:, 2])*11)*np.clip((205 - p[:, 1])/35, 0, 1)
    dome = S(fr, dome.lo - 6, dome.hi + 6); W = "head"
    c.add(dome, B1, W, "gloss", e=9); c.add(dome.grow(2.2).on(lambda p: p[:, 1] - 186 - 6*np.cos(np.arctan2(p[:, 0], p[:, 2])*11), 4), "#79c9ff", W, "gloss", e=9)
    c.eye(dome, -42, 248, 27, "#8a1fb8", "R", B1, sink=.55); c.eye(dome, 40, 248, 27, "#5a55d8", "L", B1, sink=.55)
    c.brows(dome, 42, 288, 13, 4, "#2a4f9e", -3, 5); c.smile(dome, 0, 218, 22, 20, dark="#1f1748", top=.4)
    v = sup(56, 247, 84, 36, 28, 16, 5).rot(24, (56, 247, 84), 1); c.add(v, "#5fe8ff", W, "glass")
    c.add(box(78, 288, 72, 26, 5, 4, 4).rot(30, (78, 288, 72), 1), PK, W, "glow"); c.add(box(86, 274, 74, 20, 4, 4, 4).rot(34, (86, 274, 74), 1), PK, W, "glow")
    for i, h in enumerate((8, 13, 19, 26)): c.add(box(62 + i*6 - 8, 236 + h/2, 101 - i*3, 1.8, h/2, 1, 1), "#c9fbff", W, "glow", e=2.5)
    for x in (-1, 1):
        c.add(ell(x*103, 238, 0, 13, 31, 31), DK, W, "gloss"); c.add(tor((x*114, 238, 0), 17, 4, 0), "#b06bff", W, "glow"); c.add(ell(x*112, 238, 0, 5, 12, 12), "#2a1c5e", W, "gloss")
        c.add(box(x*106, 234 + 5*x, 44, 3, 3, 26, 3).rot(-x*0, (0, 0, 0)), YE, W, "glow")
    P = [(math_c(a)*r, y, math_s(a)*r) for a, r, y in ((0, 58, 318), (1.2, 40, 325), (2.4, 52, 320), (3.6, 60, 316), (4.9, 50, 321))]
    for a, b in zip(P, P[1:]): c.add(tube([a, ((a[0]+b[0])*.54, (a[1]+b[1])/2 + 6, (a[2]+b[2])*.54), b], 3.2), "#ff7fe0", W, "glow")
    for a in P: c.add(ell(a[0], a[1] + 2, a[2], 12, 9, 12), "#eef4ff", W, "gloss"); c.add(ell(a[0], a[1] + 7, a[2], 7, 5, 7), "#5a6bd8", W)
    bz = lambda x, y: c.zon(dome, x, y, sg=-1) - .5
    for path in ([(0, 172), (0, 215), (0, 262), (0, 300)], [(0, 215), (-22, 236), (-24, 274)], [(0, 200), (26, 224), (28, 262)], [(-23, 246), (-46, 256), (-48, 272)], [(27, 238), (50, 246), (56, 260)], [(-12, 176), (-14, 200), (-44, 214), (-58, 226)], [(12, 176), (16, 192), (50, 206)]):
        c.add(tube([(x, y, bz(x, y)) for x, y in path], 1.9), "#d8fbff", W, "glow", e=4); x, y = path[-1]; c.add(ell(x, y, bz(x, y), 5, 5, 2.4), "#d8fbff", W, "glow", e=3)
    for i, (x, z, col) in enumerate(((-52, 6, B2), (-20, 26, B2), (22, 24, B2), (54, 4, PK), (4, -34, B2))):
        T = [(x*.8, 168, z*.8), (x*1.25, 122, z*1.1), (x*1.3, 78, z*1.2), (x*1.12, 38, z*1.1)]; par = "hips"
        for j in range(3): par = c.bone("ten%d_%d" % (i, j), par, T[j])
        w = ("near", ["ten%d_%d" % (i, j) for j in range(3)], 14); c.add(tube(T, (12, 10.5, 9.5, 9)), col, w, "gloss", e=6.5); c.add(ell(T[3][0], 24, T[3][2], 13, 15, 13), PK if col == PK else B1, "ten%d_2" % i, "glow" if col == PK else "gloss")
        for y in (74, 66):
            t = curve(T); q = t[np.argmin([abs(k[1] - y) for k in t])]; c.add(tor((q[0], y, q[2]), 9.4, 1.6), "#e2fbff", w, "glow", e=3)
import math
math_c, math_s = math.cos, math.sin

@who(368, 1.18, .9)
def makamo(c):
    P1, P2, OR, RD, W = "#9355d8", "#3d1a78", "#f59a18", "#ee4e1c", "#f4efe8"
    B = torso(c, 95, 130, (0, 205, 6))
    head = ell(0, 240, 4, 66, 60, 58).u(ell(0, 215, 14, 64, 34, 54), 20); c.add(head, P1, "head")
    c.add(head.grow(5).on(lambda p: np.minimum(268 - p[:, 1], np.maximum(np.maximum(48 - np.abs(p[:, 0]), p[:, 2] - 34), 205 - p[:, 1])), 3), P2, "head", "gloss")
    c.add(head.grow(8).on(lambda p: np.abs(p[:, 1] - 279 - p[:, 2]*.06) - 11, 4), RD, "head", "cloth")
    for d in (-11, 11): c.add(edge(head.grow(7), lambda p, d=d: p[:, 1] - 279 - d - p[:, 2]*.06, 3), OR, "head", "cloth", e=6)
    c.add(tube([(0, 276, 52), (0, 306, 78), (0, 336, 80), (0, 364, 62)], (24, 19, 11, 2.5)), "#5a27a8", "head", "gloss")
    for n, x in (("R", -1), ("L", 1)):
        c.bone("ant_" + n, "head", (x*28, 290, 10)); c.add(tube([(x*28, 288, 10), (x*34, 318, 10), (x*52, 336, 10)], 3.4), P2, "ant_" + n); c.add(ell(x*56, 338, 10, 9), OR, "ant_" + n, "gloss")
    c.eyes(head, 27, 247, 17.5, "#5a2f16", P1, rest=.25, sink=.35, white="#fff8f0"); c.brows(head, 29, 266, 21, 6, "#1d0f33", 9, 2, lift=3)
    c.smile(head, 0, 226, 44, 24, top=.42, tongue=None, dark="#2c0d3a")
    for x in (-24, 24): c.add(box(x, 219, c.zon(head, x, 219) + 1, 8, 8, 4, 3), "#fffdf2", "mouth", keep=True)
    body = ell(0, 150, 0, 72, 62, 56).u(ell(0, 110, 0, 62, 34, 52), 24)
    c.add(body.on(half(1, 104, -1), 2).grow(2), P2, B, "cloth")
    vest = body.grow(5).on(half(1, 100), 3); c.add(vest, "#4a2192", B, "cloth"); c.add(edge(body.grow(5), half(1, 101), 3.6), OR, B, "cloth", e=7)
    c.add(tube([(0, y, c.zon(vest, 0, y)) for y in (190, 165, 140, 104)], 3.0), OR, B, "cloth"); c.add(box(0, 178, c.zon(vest, 0, 178) + 3, 4, 7, 3), "#ffc45a", B, "metal")
    for x in (-1, 1):
        c.add(tube([(x*(18 + i*1.5), y, c.zon(vest, x*18, y) + 1) for i, y in enumerate((186, 165, 142))], 2.6), OR, B, "cloth"); c.add(tube([(x*(34 + i*8), y, c.zon(vest, x*(34 + i*8), y)) for i, y in enumerate((126, 112))], 2.4), OR, B, "cloth")
        c.add(tube([(x*62, 210, -34), (x*68, 206, 4), (x*40, 188, 44), (x*6, 172, 58)], (15, 17, 14, 6)), P2, B, "cloth"); c.add(tube([(x*74, 214, -34), (x*82, 210, 4), (x*52, 188, 50), (x*8, 168, 63)], 4.2), OR, B, "cloth")
    lz = lambda x, y: c.zon(vest, x, y) + .5
    c.add(cap((28, 157, lz(28, 157)), (52, 157, lz(52, 157)), 2.6), W, B, "cloth")
    for x, h in ((28, 9), (33, 6), (47, 6), (52, 9)): c.add(cap((x, 157 - h, lz(x, 157)), (x, 157 + h, lz(x, 157)), 2.8), W, B, "cloth")
    shell = ell(0, 160, -40, 78, 88, 56).on(half(2, -26, -1), 6); c.add(shell, P2, B, "gloss"); c.add(edge(ell(0, 160, -40, 78, 88, 56), half(2, -26, -1), 5), OR, B, "cloth", e=8)
    bk = lambda x, y: c.zon(shell, x, y, sg=-1)
    c.add(tube([(0, y, bk(0, y) - .5) for y in (240, 215, 190, 160, 130, 95)], 2.2), "#1f0b45", B, "gloss")
    for x in (-1, 1): c.add(tube([(x*k, 208 - k*.12 + (k > 40)*3, bk(x*k, 208)) for k in (2, 24, 48, 66)], 2), "#1f0b45", B, "gloss")
    for n, x in (("R", -1), ("L", 1)):
        w = c.leg(n, x*33, 90, 30, (31, 27, 18), P1); c.add(tube([(x*33, 98, 0), (x*36, 62, 2)], (33, 34)), P2, w, "cloth"); c.add(tor((x*36, 60, 2), 32, 3.4), OR, w, "cloth"); c.add(tube([(x*62, 100, 0), (x*69, 62, 0)], 3.4), OR, w, "cloth")
        c.add(tor((x*34, 37, 0), 18, 8), OR, "foot_" + n, "cloth"); c.shoe(n, x*40, 31, 46, 34, P2, W, W, OR, 12, RD)
    c.arm("R", (-62, 178, 4), (-116, 128, 8), (-100, 152, 48), (31, 37, 25), P1, P1, 28, dirn=(.05, .8, .5), thumb=(1, .2, .4))
    c.arm("L", (62, 178, 4), (110, 128, -4), (124, 92, 14), (31, 37, 25), P1, P1, 29)
    c.bone("prop", "hand_R", (-98, 170, 66)); G = "#3a3538"
    c.add(cap((-108, 138, 70), (-88, 212, 70), 7), "#1f1c1f", "prop")
    for y0, x0 in ((134, -109), (216, -87)):
        c.add(disc((x0, y0, 70), (.26, .966, 0), 27, 11, 5), G, "prop", "gloss"); c.add(disc((x0, y0, 70), (.26, .966, 0), 28.5, 2.6), RD, "prop")

@who(428, 1.15, .9)
def tabbo(c):
    B1, B2, PU, MI, WH = "#5c62d8", "#7f86ff", "#35206e", "#5df2bd", "#f6f2ff"
    B = torso(c, 80, 130, (0, 212, 6))
    head = ell(0, 268, 4, 84, 56, 66).u(ell(0, 240, 14, 96, 38, 64), 26); c.add(head, B1, "head", "cloth")
    c.eyes(head, 34, 262, 23, "#5a22a8", "#4a3fa8", rest=.72, sink=.4, big=.66); c.brows(head, 36, 300, 22, 6.5, "#241a4a", -1, 5, lift=2)
    c.add(ell(0, 247, c.zon(head, 0, 247), 8, 5, 5), "#4a2f9a", "head", "gloss"); c.grin(head, -11, 236, 11, 6, 2.2, "#2a1f5e"); c.grin(head, 11, 236, 11, 6, 2.2, "#2a1f5e")
    for x in (-5, 5): c.add(box(x, 226, c.zon(head, x, 230) + 2, 4.6, 8, 2.6, 2), "#ffffff", "mouth", "gloss", keep=True)
    for s in (-1, 1):
        for i in range(3): c.add(tube([(s*(62 + k*24), 238 - i*8 + k*(8 - 5*i), c.zon(head, s*(62 + k*24), 238 - i*8 + k*(8 - 5*i)) + .5) for k in (0, .5, 1)], 2.6), MI, "head", "glow", e=5)
    for n, s in (("R", -1), ("L", 1)):
        c.bone("ear1_" + n, "head", (s*42, 306, 0)); c.bone("ear2_" + n, "ear1_" + n, (s*82, 392, 4)); w = ("near", ["ear1_" + n, "ear2_" + n], 16)
        P = [(s*40, 300, 0), (s*58, 346, 0), (s*82, 396, 4), (s*108, 392, 8), (s*128, 342, 10)]
        c.add(tube(P, (17, 23, 23, 24, 15), 6, flat=(2, .5)), "#4a35a0", w, "cloth"); c.add(tube([(s*106, 398, 9), (s*118, 372, 11), (s*128, 344, 12)], (26, 27, 18), flat=(2, .56)), "#8a4fe0", w, "cloth")
        c.add(tube([(s*46, 316, 12), (s*62, 350, 12), (s*78, 380, 13)], (7, 13, 9), flat=(2, .3)), MI, w, "cloth")
    for i, (x, h, col) in enumerate(((6, 46, "#0f9a58"), (2, 40, "#25c06e"), (-3, 32, MI))):
        z = -14 + i*11; c.add(box(x, 318 + h/2, z, 28, h/2 + 4, 4, 5), col, "head"); c.add(box(x + 12, 318 + h + 2, z, 14, 7, 4, 4), col, "head")
    body = ell(0, 145, 0, 78, 74, 62).u(ell(0, 106, 0, 78, 48, 66), 24); c.add(body, "#4a4fbe", B, "cloth"); c.add(body.grow(1.5).on(ell(0, 122, 70, 42, 66, 40), 3), MI, B, "cloth")
    op = lambda p: np.maximum(np.abs(p[:, 0]) - 10 - np.clip(192 - p[:, 1], 0, 200)*.44, 10 - p[:, 2]); reg = lambda p: np.maximum.reduce([82 - p[:, 1], p[:, 1] - 215, -op(p)])
    j = body.grow(7); c.add(j.on(reg, 4), PU, B, "cloth"); c.add(j.grow(.8).on(both(reg, lambda p: np.abs(p[:, 1] - 92) - 3.6), 1), MI, B, "glow", e=8)
    for s in (-1, 1):
        c.add(tube([(s*78, 220, -30), (s*88, 208, 14), (s*58, 194, 52), (s*12, 180, 66)], (20, 22, 17, 6)), PU, B, "cloth"); c.add(tube([(s*92, 226, -30), (s*104, 212, 14), (s*70, 198, 62), (s*14, 180, 72)], 3.2), MI, B, "glow", e=7)
        c.add(tube([(s*26, 176, c.zon(j, s*28, 176) + 2), (s*36, 150, c.zon(j, s*38, 150) + 3), (s*38, 128, c.zon(j, s*42, 128) + 4)], 2.4), "#8a93e8", B); c.add(cap((s*66, 124, c.zon(j, s*66, 124)), (s*58, 98, c.zon(j, s*58, 98)), 4), MI, B, "glow", e=5)
    c.add(tube([(-70, 222, -30), (-36, 226, -62), (0, 206, -78), (36, 226, -62), (70, 222, -30)], (18, 21, 26, 21, 18)), PU, B, "cloth")
    c.add(tube([(-84, 226, -36), (-40, 212, -84), (0, 184, -98), (40, 212, -84), (84, 226, -36)], 3.2), MI, B, "glow", e=7)
    c.add(box(0, 172, c.zon(j, 0, 176) + 5, 7, 9, 4), "#9aa2c8", B, "metal"); c.bone("tail", "hips", (0, 86, -62)); c.add(ell(0, 84, -80, 29), "#cfc4f2", "tail", "cloth")
    for n, s in (("R", -1), ("L", 1)): c.leg(n, s*48, 84, 26, (40, 36, 30), "#4a4fbe", "cloth"); c.foot(n, s*54, 48, 64, 58, B2, 22, 3, out=8, mat="cloth")
    c.arm("R", (-66, 178, 0), (-112, 132, 6), (-108, 146, 58), (30, 28, 21), B1, B2, 27, dirn=(.4, .3, .8), thumb=(.3, 1, .2), sleeve=(PU, 1.35, 6, "cloth", MI), mat="cloth")
    c.arm("L", (66, 178, 0), (106, 136, 0), (120, 100, 12), (30, 28, 21), B1, B2, 28, sleeve=(PU, 1.35, 6, "cloth", MI), mat="cloth")
    c.bone("prop", "hand_R", (-74, 154, 84)); mug = lathe([(0, 124), (30, 124), (33, 130), (33, 186), (28, 187), (26, 180), (26, 172), (0, 172)], -70, 92, smooth=False); c.add(mug, "#3a2475", "prop", "gloss"); c.add(tor((-104, 156, 92), 17, 6, 2, (1, 1.15)), "#3a2475", "prop", "gloss"); c.add(ell(-70, 171, 92, 26, 3, 26), "#3b2114", "prop", "gloss")
    g = lambda x, y: (x, y, c.zon(mug, x, y))
    for P in ([(-80, 166), (-88, 156), (-80, 146)], [(-60, 166), (-52, 156), (-60, 146)], [(-66, 168), (-74, 144)]): c.add(tube([g(*q) for q in P], 2.2, 3), MI, "prop", "glow", e=4)
