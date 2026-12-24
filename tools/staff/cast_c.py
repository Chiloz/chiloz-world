from cast_b import *
def zigzag(c, body, y, h, cols, bone, x0, x1, n, side=1, mat="cloth"):
    """a band of triangles round the front of a solid"""
    for i in range(n):
        a = x0 + (x1 - x0)*(i + .5)/n; w = (x1 - x0)/n*.42; z = c.zon(body, a, y, sg=side); up = 1 if i % 2 else -1
        c.add(body.grow(1.6).on(both(poly([(a - w, y - h*up), (a + w, y - h*up), (a, y + h*up)], z, 14, r=.6), half(2, 0 if side > 0 else 0, side)), .5).box((a - w - 1, y - h - 1, min(z, z - 14*side) - 2), (a + w + 1, y + h + 1, max(z, z - 14*side) + 4)), cols[i % len(cols)], bone, mat, e=4, ao=False)

@who(318, .98)
def kwachi(c):
    G, D, YE = "#12805c", "#0b5f43", "#f2c41f"; c.bone("hips", "root", (0, 50, 0)); c.bone("spine", "hips", (0, 100, 0)); c.bone("head", "spine", (0, 150, 0)); B = ("y", "hips", "head", 45, 175)
    b = sup(0, 157, 0, 105, 120, 78, 5.2); c.add(b, G, B); c.add(tube([(-42, 268, 0), (-42, 296, 0), (-30, 310, 0), (30, 310, 0), (42, 296, 0), (42, 268, 0)], 8.5, 4), D, "head")
    c.add(edge(b, lambda p: np.maximum(np.abs(p[:, 1] - 126), -p[:, 2] - 20), 4.5), D, B, e=8)
    c.eyes(b, 36, 201, 26, "#6a3a18", G, sink=.42, bone="head"); c.brows(b, 38, 231, 31, 9.5, "#fbfaf5", -4, 11, lift=6, taper=.7)
    c.bone("mouth", "head", (0, 162, 78))
    for s in (-1, 1): c.add(tube([(s*2, 170, 82), (s*20, 166, 85), (s*40, 152, 82), (s*62, 146, 76)], (10, 11, 9, 2.5)), "#fbfaf5", "mouth", keep=True)
    for x in (-51, 50): c.add(box(x, 121, 80, 12, 19, 7, 5), YE, B, "metal")
    p = box(0, 178, -76, 72, 58, 7, 8); c.add(p, G, B); c.add(box(0, 216, -82, 76, 18, 7, 7), D, B)
    for n, s in (("R", -1), ("L", 1)): c.leg(n, s*36, 50, 18, 24, D); c.foot(n, s*38, 32, 40, 32, G, 8); c.arm(n, (s*106, 138, 0), (s*124, 108, 4), (s*118, 74, 10), (17, 19, 17), G, G, 18, fingers=1)
    c.bone("prop", "hand_L", (118, 60, 14)); c.bone("prop2", "prop", (128, 34, 14)); c.add(tube([(114, 78, 18), (120, 52, 18), (134, 30, 18), (148, 32, 18)], (9, 13, 13, 12), flat=(2, .22)), "#fbfaf5", ("near", ["prop", "prop2"], 12), "cloth")

@who(370, 1.12)
def mutiko(c):
    SK, SD, L1, L2, L3, PK = "#a96b3b", "#7c4a26", "#6fb92c", "#4f9a22", "#8fd03c", "#f0649a"; B = torso(c, 60, 105, (0, 150, 0))
    head = ell(0, 208, 4, 78, 62, 66).u(ell(0, 192, 12, 82, 44, 62), 18); c.add(head, SK, "head")
    c.eyes(head, 29, 210, 23, "#5b3212", SK, sink=.42); c.brows(head, 32, 240, 18, 5.5, "#4a2a16", -3, 5); c.add(ell(0, 194, c.zon(head, 0, 194), 10, 7, 8), "#8f5529", "head")
    c.grin(head, 0, 172, 24, 9, 2.4, "#4a2414"); [c.add(box(x, 169, c.zon(head, x, 172) + 1.5, 4, 5, 2, 1.4), "#fffbe8", "mouth", keep=True) for x in (-5, 4)]
    for x, y in ((-60, 192), (-54, 183), (-66, 182), (60, 192), (54, 183), (66, 182)): c.patch(head, x, y, 3.4, 3, "#70401f", "head")
    # hair: rings of leaves over the head
    for ring, (y0, y1, r0, r1, n, w, off) in enumerate(((272, 196, 34, 92, 13, 27, 0), (280, 226, 18, 84, 11, 28, .28), (286, 250, 6, 62, 8, 26, .1))):
        for i in range(n):
            a = off + i*2*np.pi/n; fr = np.cos(a); y = y1 + (46 if ring == 0 else 22 if ring == 1 else 6)*max(fr, 0)**1.5
            if ring == 0 and fr > .72: continue
            d = F(np.sin(a), 0, np.cos(a)); q = F(0, y0, 0) + d*r0; t = F(0, y, 0) + d*r1; c.add(leaf(q, t, w, 3, 16, up=d*.7 + F(0, .7, 0)), (L1, L2, L3)[(i + ring) % 3], "head", e=8)
    c.bone("stalk", "head", (0, 284, 0)); c.bone("flower", "stalk", (0, 312, 0)); c.add(tube([(0, 280, 0), (0, 300, 0), (0, 318, 0)], (10, 9, 16)), L2, "stalk")
    for i, a in enumerate((-1.9, -1.0, 1.0, 1.9, 2.8, -2.8)): d = F(np.sin(a), 0, np.cos(a)); c.add(leaf(F(0, 290, 0), F(0, 286, 0) + d*82, 11, 3, 24, up=(0, 1, 0)), (L1, L2)[i % 2], "stalk", e=8)
    for k, (n, r, y, w, col) in enumerate(((6, 72, 330, 25, "#f7a3c0"), (6, 56, 346, 22, PK), (5, 34, 358, 17, "#f7b9cf"))):
        for i in range(n):
            a = (i + k*.5)*2*np.pi/n; d = F(np.sin(a), 0, np.cos(a)); b = c.bone("petal%d_%d" % (k, i), "flower", F(0, 318, 0) + d*8); c.add(leaf(F(0, 318, 0) + d*8, F(0, y, 0) + d*r, w, 3.4, -12, up=d*-.5 + F(0, .8, 0)), col, b, keep=True, e=7)
    c.add(ell(0, 330, 0, 19, 12, 19), "#f4b41a", "flower"); [c.add(cap((14*np.sin(i*2.4)*((i + 1)/15)**.5, 330, 14*np.cos(i*2.4)*((i + 1)/15)**.5), (20*np.sin(i*2.4)*((i + 1)/15)**.5, 349, 20*np.cos(i*2.4)*((i + 1)/15)**.5), 3), "#ffcf38", "flower", e=3.5) for i in range(15)]
    b0 = ell(0, 76, 0, 78, 62, 64); body = S(lambda p, b=b0: b.f(p) + 1.8*np.exp(-(((np.arctan2(p[:, 0], p[:, 2])*3.2/np.pi*2 + .5) % 1 - .5)*9)**2), b0.lo, b0.hi); c.add(body, SK, B, e=9)
    for ring, (y0, y1, r0, r1, n, w) in enumerate(((104, 30, 58, 96, 15, 25), (128, 66, 46, 100, 14, 27), (150, 104, 30, 96, 13, 28))):
        for i in range(n):
            a = (i + ring*.5)*2*np.pi/n; fr = np.cos(a)
            if fr > (.12, .3, .62)[ring]: continue
            d = F(np.sin(a), 0, np.cos(a)*.9); c.add(leaf(F(0, y0, 0) + d*r0, F(0, y1, 0) + d*r1, w, 3, 14, up=d*.8 + F(0, .5, 0)), (L2, L1, L3)[(i + ring) % 3], B, e=8)
    for s in (-1, 1):
        for i, (x, y) in enumerate(((66, 116), (52, 104), (30, 118))): c.add(leaf((s*8, 142, 58), (s*x, y, 66 - i*3), 17, 3.5, 6), (L1, L3, L2)[i], B, e=8)
    c.add(ell(0, 142, 62, 9, 8, 8), L2, B)
    for n, s in (("R", -1), ("L", 1)): c.leg(n, s*38, 48, 18, 28, SD); c.foot(n, s*42, 36, 46, 30, "#8a5630", 10, 3, out=6)
    c.arm("R", (-70, 124, 6), (-100, 104, 22), (-96, 114, 50), (22, 21, 20), L2, "#7ea82e", 24, dirn=(.1, .1, 1), thumb=(1, .2, .2)); c.arm("L", (70, 124, 6), (96, 100, 8), (102, 76, 18), (22, 21, 20), L2, "#7ea82e", 24)
    c.bone("prop", "hand_R", (-94, 114, 74)); CN = "#4b7355"; can = lathe([(0, 40), (33, 40), (35, 44), (30, 92), (32, 96), (0, 96)], -84, 74, smooth=False); c.add(can, CN, "prop", "metal"); c.add(tube([(-60, 90, 74), (-66, 112, 74), (-94, 118, 74), (-112, 100, 74), (-112, 88, 74)], 5), "#3c5f46", "prop", "metal"); c.add(tube([(-112, 56, 74), (-134, 66, 74), (-150, 92, 74)], (9, 6, 5)), CN, "prop", "metal"); c.add(cap((-150, 90, 74), (-158, 100, 74), 8, 14).on(half(1, 60), 1), "#8a5a34", "prop", "metal")
    c.patch(can, -84, 68, 11, 15, "#d8c22e", "prop"); c.line(can, [(-84, 56), (-84, 80)], 1.6, "#6d7d1c", "prop", lift=2)
    c.bone("drop", "prop", (-160, 76, 74)); c.add(ell(-160, 72, 74, 5, 7, 5).u(cap((-160, 74, 74), (-160, 86, 74), 3, .6), 4), "#8fd8f0", "drop", "gloss", e=3)

@who(332, 1.08)
def mwela(c):
    WH, RE, BL, YE, SK = "#f6f4f2", "#e5371f", "#1463c0", "#f4b41c", "#e9e6f0"; c.bone("hips", "root", (0, 112, 0)); c.bone("spine", "hips", (0, 160, 0)); c.bone("head", "spine", (0, 200, 0)); B = ("y", "hips", "head", 105, 230)
    dia = lambda p: np.where(p[:, 1] > 228, (np.abs(p[:, 0])/137 + np.abs(p[:, 1] - 228)/104 - 1)*82, (np.abs(p[:, 0])/137 + np.abs(p[:, 1] - 228)/140 - 1)*97)
    k = lambda p: np.clip(1 + dia(p)/-60, .2, 9)
    pf = S(lambda p: -smin(-dia(p), -(np.abs(p[:, 2] - 4) - 9 - 40*(1 - np.exp(np.minimum(dia(p), 0)/34)))*.8, 6), (-140, 86, -48), (140, 334, 58)); up = lambda p: p[:, 1] - 262 - np.abs(p[:, 0])*-.02 - (np.abs(p[:, 0])/137)**2*-34
    c.add(pf, WH, B, "cloth", e=9); fr = half(2, 6); c.add(pf.grow(2).on(both(fr, lambda p: -up(p)), 2), RE, B, "cloth", e=9); bk = half(2, -2, -1)
    c.add(pf.grow(2).on(both(bk, half(1, 229)), 2), RE, B, "cloth", e=9); c.add(pf.grow(2).on(both(bk, half(1, 229, -1)), 2), BL, B, "cloth", e=9)
    c.add(S(lambda p: np.hypot(dia(p) + 1, p[:, 2] - 4) - 5.5, (-146, 80, -4), (146, 340, 12)).on(half(1, 236, -1), 1), "#1c4fa8", B, "cloth", e=8); c.add(S(lambda p: np.hypot(dia(p) + 1, p[:, 2] - 4) - 5.5, (-146, 80, -4), (146, 340, 12)).on(half(1, 235), 1), "#c42a17", B, "cloth", e=8)
    c.line(pf, [(0, 326), (0, 228), (0, 98)], 5, YE, B, "cloth", side=-1, lift=2); c.line(pf, [(-128, 228), (0, 229), (128, 228)], 5, YE, B, "cloth", side=-1, lift=2)
    z = c.zon(pf, 0, 228, sg=-1) - 6; [c.add(cap((-s*13, 241, z), (s*13, 215, z), 5), BL, B, "cloth") for s in (-1, 1)]
    for s in (-1, 1): c.add(cap((s*50, 276, -14), (s*120, 316, -16), 7, 9), YE, B, "cloth")
    c.eyes(pf, 31, 222, 24, "#1d7fe0", WH, sink=.45, bone="head"); c.brows(pf, 34, 253, 13, 4.5, "#1c3f78", -3, 5); c.smile(pf, 2, 193, 26, 22, bone="head", dark="#5a141c", top=.3)
    for s in (-1, 1):
        z = c.zon(pf, s*31, 289) + 7; d = (s*.28, .22, 1); c.add(disc((s*31, 288, z), d, 30, 9, 5), "#7a4a24", "head"); c.add(disc((s*31, 288, z + 4), d, 27, 8, 4), "#c9862e", "head", "metal"); c.add(disc((s*32, 288.5, z + 7), d, 21, 7, 4), "#7fd2f5", "head", "gloss"); c.add(tube([(s*58, 288, z - 6), (s*72, 284, 14), (s*68, 280, -14)], 5.5, flat=(1, 1.5)), "#6b3c1e", "head", "cloth")
    c.add(box(0, 290, c.zon(pf, 0, 290) + 7, 8, 5, 5), "#7a4a24", "head"); c.add(tube([(-68, 280, -14), (0, 278, -52), (68, 280, -14)], 5.5, flat=(1, 1.5)), "#6b3c1e", "head", "cloth")
    for n, s in (("R", -1), ("L", 1)):
        c.leg(n, s*25, 118, 28, (7.5, 7.5, 7.5), SK); c.add(ell(s*25, 74, 2, 10, 9, 10), SK, "shin_" + n); c.shoe(n, s*30, 23, 37, 36, "#1c50ad", "#f7f4ef", "#f7f4ef", YE, 10); c.add(tor((s*25, 41, -4), 13, 5.5), YE, "foot_" + n, "cloth"); c.add(ell(s*46, 20, 2, 5, 5, 5), YE, "foot_" + n)
        c.arm(n, (s*76, 166, 0), (s*104, 140, 2), (s*78, 116, 18), (8.5, 8.5, 8.5), "#2f6fc4", "#f6f4f2", 19, dirn=(-s*.7, -.4, .5), thumb=(0, .9, .4)); c.add(tor((s*80, 119, 17), 10, 5, 0), BL, "hand_" + n, "cloth")
    c.bone("tail0", "hips", (6, 88, -6)); c.bone("tail1", "tail0", (50, 80, -14)); c.bone("tail2", "tail1", (92, 66, -14)); w = ("near", ["tail0", "tail1", "tail2"], 16)
    c.add(tube([(2, 92, -6), (24, 82, -10), (46, 82, -14)], 6, flat=(2, .3)), BL, w, "cloth"); c.add(ell(48, 82, -14, 8), "#b52413", w, "cloth"); [c.add(leaf((48, 82, -14), (48 + s*24, 86 + s*2, -12), 12, 5), RE, w, "cloth") for s in (-1, 1)]
    for col, P in ((YE, [(50, 80, -14), (74, 68, -8), (96, 84, -14), (126, 88, -10)]), ("#f28a1c", [(50, 78, -18), (78, 62, -20), (104, 66, -16), (130, 76, -20)]), ("#1f86e8", [(50, 76, -14), (76, 48, -12), (102, 44, -16), (132, 36, -12)])): c.add(tube(P, (6, 9, 9, 7), flat=(2, .28)), col, w, "cloth")

@who(370, 1.0)
def nonos(c):
    BL, RE, YE, TA = "#1f86dc", "#e8553f", "#f7b01c", "#ffe11f"; c.bone("hips", "root", (0, 30, 0)); c.bone("spine", "hips", (0, 122, 0)); c.bone("head", "spine", (0, 222, 0))
    b3 = ell(0, 68, 0, 80, 54, 70).u(ell(0, 48, 0, 76, 34, 66), 16); b2 = ell(0, 170, 0, 79, 55, 70); b1 = ell(0, 276, 0, 80, 62, 72)
    for b, col, bn in ((b3, YE, "hips"), (b2, RE, "spine"), (b1, BL, "head")): c.add(b, col, bn, e=9)
    c.eyes(b1, 23, 290, 19, "#24262e", BL, sink=.42, pupil=.9, big=.68); c.brows(b1, 26, 309, 19, 6, "#14202f", 9, 1, lift=3); c.smile(b1, 0, 268, 20, 19, top=.35)
    for x in (-46, 46): c.patch(b1, x, 268, 9, 5.5, "#7ec4f7", "head")
    def face(b, bone, tag, y, dx, R, tilt, gz):
        for s, n in ((-1, "R"), (1, "L")): c.eye(b, s*dx, y, R, "#24262e", n + tag, None, sink=.42, pupil=.9, big=.62, bone=bone, gaze=gz)
        for s in (-1, 1): q = [(s*(dx + t*16), y + 19 + tilt*t) for t in (-1, 0, 1)]; c.add(tube([(a, h, c.zon(b, a, h) + 3) for a, h in q], (5, 5.5, 3.5)), "#1f1a20", bone, keep=True, e=5)
    face(b2, "spine", "2", 180, 22, 18, 7, (0, 0)); c.line(b2, [(-12, 158), (0, 154), (12, 158)], 2, "#7c1c14", "spine"); [c.patch(b2, x, 160, 9, 5, "#f9917f", "spine") for x in (-44, 44)]
    face(b3, "hips", "3", 88, 24, 17, -6, (.05, .3)); z = c.zon(b3, 0, 60); c.add(b3.grow(1.6).box((-26, 46, z - 14), (26, 74, z + 8)).on(poly([(-23, 52), (-15, 66), (0, 69), (15, 66), (23, 52), (0, 56)], z, 20), 1), "#5a1a14", "hips", keep=True, e=4); c.line(b3, [(-13, 65), (0, 67), (13, 65)], 2.2, "#fffdf5", "hips", lift=2)
    for x, y in ((-54, 80), (-58, 62), (56, 76), (52, 58)): c.add(ell(x, y, c.zon(b3, x, y) + 1, 3.6, 5.5, 3), "#eaf8ff", "hips", "gloss", e=3)
    for i, (x, z) in enumerate(((0, 0), (-13, 4), (13, -2))): c.add(cap((x*.5, 330, z), (x*1.3, 354 - abs(x)*.5, z), 8, 11), BL, c.bone("hair%d" % i, "head", (x*.5, 330, z)))
    def tape(b, y, tl, bone):          # a tilted band round one of them, with ticks
        r = lambda p: p[:, 1] - y - p[:, 0]*tl - p[:, 2]*.12; c.add(b.grow(3).on(lambda p: np.abs(r(p)) - 8, 1.5), TA, bone, "cloth", e=8)
        for i in range(44):
            a = i*2*np.pi/44; d = F(np.sin(a), 0, np.cos(a)); o = F(0, y, 0); t = np.linspace(100, 20, 161); P = o + t[:, None]*d; P[:, 1] = y + P[:, 0]*tl + P[:, 2]*.12 + 4; g = b(P); j = np.argmax(g < 0)
            if g[j] < 0: q = P[j] + d*3.0; h = 3.4 if i % 4 else 5.5; c.add(cap(q + F(0, 3 - h, 0), q + F(0, 3, 0), .9), "#4d4312", bone, "cloth", e=2.4, ao=False)
    tape(b1, 316, -.16, "head"); tape(b1, 236, .1, "head"); tape(b2, 208, -.12, "spine"); tape(b3, 104, .1, "hips")
    for n, s in (("R", -1), ("L", 1)):
        c.leg(n, s*32, 28, 12, 17, YE); c.foot(n, s*34, 22, 30, 24, "#e59c10", 6)
        if n == "R": c.arm(n, (-74, 282, 4), (-100, 288, 8), (-102, 314, 16), (13, 12, 11), BL, BL, 17, parent="head", dirn=(0, 1, .1))
        else: c.arm(n, (74, 278, 4), (96, 262, 8), (72, 256, 42), (13, 12, 11), BL, BL, 16, parent="head", dirn=(-.8, 0, .5))
        for bn, y, col, tag in (("spine", 170, RE, "2"), ("hips", 64, YE, "3")): b = c.bone("arm%s_%s" % (tag, n), bn, (s*74, y + 10, 4)); c.add(tube([(s*72, y + 12, 4), (s*94, y - 8, 10), (s*82, y - 24, 34)], (13, 13, 12)).u(ell(s*78, y - 27, 42, 15, 15, 14), 6), col, b)

@who(368, 1.18)
def ngomo(c):
    SK, SD, HA, DR, RO, TN, BA = "#b1502c", "#8c3a1c", "#3a2620", "#4d2618", "#c08a48", "#e6bd80", "#5a2a16"; B = torso(c, 75, 125, (0, 218, 4))
    head = ell(0, 288, 2, 62, 54, 54).u(ell(0, 262, 12, 64, 34, 50), 22); c.add(head, SK, "head")
    c.eyes(head, 24, 292, 17, "#5a2c12", SK, sink=.4); c.brows(head, 27, 312, 14, 5, "#2c1a12", -3, 5); c.add(ell(0, 276, c.zon(head, 0, 276) + 2, 15, 10, 13).u(ell(-13, 273, 58, 8, 7, 8), 5).u(ell(13, 273, 58, 8, 7, 8), 5), SK, "head")
    c.smile(head, 0, 258, 33, 32, teeth=(24, 8), top=.3); c.add(ell(0, 222, c.zon(head, 0, 234) - 2, 8, 14, 8), HA, "head", "cloth")
    for s in (-1, 1):
        for i in range(2): c.line(head, [(s*(38 + i*2), 266 - i*11), (s*(50 + i), 268 - i*11), (s*(58 - i), 276 - i*12)], 3.4, "#f0cf9f", "head", lift=.4)
    band = lambda p: np.abs(p[:, 1] - 324 + p[:, 2]*.10) - 9; c.add(head.grow(4).on(band, 2), BA, "head", "cloth"); hb = head.grow(4); [zigzag(c, hb, 321 if sd > 0 else 327, 6, ("#e09a35", "#c4531f"), "head", -36, 36, 9, sd) for sd in (1, -1)]
    r = np.random.RandomState(3)
    for i in range(30):
        a = i*2.399; q = ((i + .5)/30)**.5; d = F(np.sin(a)*q, 0, np.cos(a)*q); o = F(0, 334 - 26*max(-d[2], 0)*q, -8) + F(46, 0, 40)*d + F(0, 12*(1 - q*q), 0); t = o + F(np.sin(a)*(16 + 20*q), 26 - 34*q*q, np.cos(a)*(14 + 20*q)); b = c.bone("hair%d" % (i % 6), "head", (0, 336, 0)) if i < 6 else "hair%d" % (i % 6); c.add(tube([o, (o + t)/2 + F(0, 9, 0), t], (6.5, 7, 4)), HA, b, "cloth", e=5)
    for n, s in (("R", -1), ("L", 1)):
        c.bone("ear1_" + n, "head", (s*58, 284, -4)); c.bone("ear2_" + n, "ear1_" + n, (s*88, 290, -8)); w = ("near", ["ear1_" + n, "ear2_" + n], 14); e = ell(s*70, 284, -5, 24, 30, 11)
        for i, a in enumerate((72, 45, 19, -8, -36)): A_ = np.radians(a); L_ = (62, 72, 74, 66, 50)[i]; e = e.u(cap((s*70, 284, -6), (s*(70 + L_*np.cos(A_)), 284 + L_*np.sin(A_), -12), 14, 10), 15)
        c.add(e, SK, w); 
        for i, a in enumerate((60, 33, 6, -20)): A_ = np.radians(a); c.add(cap((s*(76), 284, 5), (s*(70 + 48*np.cos(A_)), 284 + 48*np.sin(A_), 0), 5, 3), "#cf7046", w)
    ch = ell(0, 168, 0, 72, 58, 52); c.add(ch, SK, B); dr = ell(0, 112, 0, 90, 66, 72); c.add(dr, DR, B, "cloth"); c.add(tor((0, 158, 0), 72, 5, 1, (1, .8)), RO, B, "cloth"); c.add(tor((0, 72, 0), 74, 5, 1, (1, .8)), RO, B, "cloth")
    for i in range(18):
        a = i*2*np.pi/18
        if np.cos(a) > .55: continue
        d = F(np.sin(a), 0, np.cos(a)*.8); c.add(tube([F(0, 158, 0) + d*74, F(0, 112, 0) + d*94, F(0, 72, 0) + d*76], 3.2), RO, B, "cloth", e=6)
    c.add(disc((0, 112, 56), (0, 0, 1), 72, 16, 8), DR, B, "cloth"); c.add(ell(0, 112, 64, 64, 64, 16), TN, B, "cloth"); c.add(tor((0, 112, 66), 66, 5.5, 2), RO, B, "cloth"); [c.add(ell(69*np.sin(i*np.pi/6), 112 + 69*np.cos(i*np.pi/6), 68, 7), "#6b3d20", B, "cloth") for i in range(12)]
    for n, s in (("R", -1), ("L", 1)):
        w = c.leg(n, s*44, 82, 24, (36, 32, 26), SK); c.foot(n, s*50, 42, 52, 32, SK, 14, 4, out=8); c.add(tube([(s*46, 46, 1), (s*47, 28, 1)], (33, 31)).on(both(half(1, 28), half(1, 46, -1)), 2), BA, w, "cloth")
        c.add(tor((s*46, 47, 1), 32, 3), RO, w, "cloth"); c.add(tor((s*47, 28, 1), 30, 3), RO, w, "cloth"); lg = cap((s*46, 60, 1), (s*47, 10, 1), 32); zigzag(c, lg, 38, 6, ("#e09a35", "#c4531f"), "shin_" + n, s*46 - 24, s*46 + 24, 7)
        c.arm(n, (s*70, 190, 4), (s*116, 140, 22), (s*66, 126, 78), (28, 26, 20), SK, SK, 24, dirn=(-s*.7, .3, .4), thumb=(0, 1, .2), fingers=4)
        c.add(tube([(s*88, 176, 10), (s*99, 163, 14)], (30, 29.5)).on(lambda p, s=s: np.abs((p[:, 0]*s - 94)*.62 - (p[:, 1] - 169)*.78) - 9, 2), BA, "arm_" + n, "cloth"); [c.add(S(lambda p, s=s, o=o: np.hypot(np.linalg.norm(np.cross(p - F(s*o[0], o[1], 12), F(s*.62, -.78, .05)), axis=1) - 30, (p - F(s*o[0], o[1], 12)) @ F(s*.62, -.78, .05)) - 3, F(s*o[0], o[1], 12) - 36, F(s*o[0], o[1], 12) + 36), RO, "arm_" + n, "cloth", e=6) for o in ((88, 176), (99, 162))]
        c.bone("prop_" + n, "hand_" + n, (s*54, 134, 88)); c.add(cap((s*62, 118, 88), (-s*14, 190, 104) if s > 0 else (22, 186, 112), 5), "#d6a868", "prop_" + n); c.add(ell(-s*18, 194, 105, 15) if s > 0 else ell(26, 190, 113, 15), "#f0d9ae", "prop_" + n)

@who(316, 1.12)
def nodi(c):
    B1, B2, RE = "#4aa0e6", "#1c5fae", "#b01c3c"; B = torso(c, 55, 90, (0, 228, 0)); c.bone("neck", "spine", (0, 128, 0)); c.bone("neck2", "neck", (0, 180, 0)); c.bones["head"] = ("neck2", F(0, 228, 0)); hb = c.bones.pop("head"); c.bones["head"] = hb
    head = ell(0, 262, 0, 112, 53, 74); c.add(head, B1, "head", e=9); w = ("near", ["spine", "neck", "neck2", "head"], 20); c.bones["spine"][1][:] = (0, 90, 0)
    for n, x, y, R in (("R", -62, 270, 25), ("M", 0, 274, 28), ("L", 62, 270, 25)): c.eye(head, x, y, R, "#1f66ad", n, B1, sink=.5, pupil=.7)
    c.smile(head, 0, 232, 27, 20, top=.2, dark="#1c1226"); body = ell(0, 74, 0, 62, 58, 56); c.add(body, B2, B)
    c.add(tube([(0, 120, 0), (0, 150, 0), (0, 190, 0), (0, 236, 0)], (44, 28, 22, 32)), B1, w, e=8); c.add(body.grow(1.6).on(half(1, 98), 3), B1, B)
    bib = body.grow(4); c.add(bib.on(lambda p: np.maximum.reduce([np.abs(p[:, 0]) - 30, p[:, 1] - 112, 40 - p[:, 1], 10 - p[:, 2]]), 5), B2, B, "cloth"); [c.add(tube([(s*27, 108, c.zon(bib, s*27, 106)), (s*34, 128, 24), (s*34, 126, -20), (s*28, 100, -52)], 7, flat=(2, .6)), B2, B, "cloth") for s in (-1, 1)]
    c.add(tube([(-34, 130, 0), (-22, 118, 40), (0, 98, 58), (22, 118, 40), (34, 130, 0), (0, 138, -34), (-34, 130, 0)], 3.4), RE, B, "cloth"); c.bone("prop", "spine", (0, 98, 62)); c.add(box(0, 74, 66, 23, 18, 3, 3), "#f6f5f2", "prop"); c.add(cap((0, 100, 60), (0, 92, 64), 4), "#9aa0a8", "prop", "metal"); c.add(box(-51, 82, 34, 13, 17, 4, 4).rot(-46, (-51, 82, 34), 1).rot(-8, (-51, 82, 34)), "#f1c84a", B, "cloth")
    for n, s in (("R", -1), ("L", 1)): c.leg(n, s*30, 44, 16, 20, "#174f94"); c.foot(n, s*33, 31, 38, 30, "#1a559f", 8); c.arm(n, (s*48, 98, 2), (s*76, 76, 6), (s*82, 52, 14), (17, 17, 15), B1, B1, 18, fingers=1); c.add(tor((s*80, 66, 9), 15, 5.5).rot(-s*8, (s*80, 66, 9), 2), "#f59ac6", "fore_" + n, "cloth")

@who(370, 1.25)
def nshimi(c):
    BK, GY, WH, YE, CR, RE = "#24242a", "#8d8f9c", "#f3efe6", "#efb52c", "#efdfbe", "#d11f1f"; B = torso(c, 105, 145, (0, 232, 6)); c.bone("neck", "spine", (0, 178, 0)); hb = c.bones.pop("head"); c.bones["head"] = ("neck", hb[1])
    head = ell(0, 272, 6, 42, 44, 44); c.add(head, BK, "head", "cloth")
    for s in (-1, 1): c.add(ell(s*30, 262, 20, 19, 26, 26), WH, "head", "cloth")
    fc = head.u(ell(-30, 262, 20, 19, 26, 26)).u(ell(30, 262, 20, 19, 26, 26)); c.eyes(fc, 20, 280, 16, "#8a4a16", BK, sink=.35); c.brows(fc, 22, 299, 9, 3.2, "#0f0f12", -2, 3)
    bk = tube([(0, 268, 34), (0, 266, 62), (0, 252, 96)], (17, 12, 4), 6); c.add(bk, "#3a3a42", "head", "gloss"); c.bone("mouth", "head", (0, 256, 40)); c.add(tube([(0, 256, 34), (0, 246, 58), (0, 238, 78)], (12, 8, 3), 6), "#2c2c33", "mouth", "gloss"); c.add(tube([(0, 259, 40), (0, 251, 58), (0, 246, 72)], (8, 6, 3), 5), "#c8403c", "mouth")
    c.bone("wattle", "head", (0, 242, 36)); c.add(tube([(0, 240, 34), (0, 214, 40), (0, 192, 40)], (7, 11, 9)), RE, "wattle")
    r = np.random.RandomState(1)
    for i in range(64):
        a = r.rand()*2*np.pi; e = -.35 + r.rand()*1.05; d = F(np.sin(a)*np.cos(e), np.sin(e), np.cos(a)*np.cos(e)*.75 - .25); 
        if d[2] > .32: continue
        d /= np.linalg.norm(d); o = F(0, 268, -10); b = "crown%d" % (i % 4)
        if b not in c.bones: c.bone(b, "head", (0, 270, -10))
        c.add(cap(o + d*34, o + d*(84 + r.rand()*18), 2.3, .7), (YE, "#d99a1c", "#f6cc55")[i % 3], b, "cloth", e=3.4, ao=False)
    hb = lathe([(0, 304), (42, 304), (44, 308), (45, 324), (0, 326)], z=4, smooth=False); c.add(hb, "#7a3f1a", "head", "cloth"); [zigzag(c, hb, 314, 7, ("#3f8a3a", "#f0a51e", "#d8431f"), "head", -40, 40, 10, sd) for sd in (1, -1)]
    c.add(uni(ell(0, 350, 4, 40, 19, 38), ell(-34, 346, 8, 24, 19, 26), ell(34, 346, 8, 24, 19, 26), ell(-14, 348, 32, 25, 19, 20), ell(18, 348, 30, 25, 19, 20), ell(0, 346, -28, 34, 19, 20), ell(0, 330, 4, 44, 12, 40), k=8), WH, "head", "cloth", e=8)
    nk = ("near", ["spine", "neck", "head"], 20); c.add(tube([(0, 170, -4), (0, 205, 0), (0, 246, 4)], (48, 28, 24)), GY, nk, "cloth")
    body = ell(0, 122, -4, 66, 62, 58); c.add(body, BK, B, "cloth"); c.add(ell(0, 160, -6, 62, 36, 48), GY, B, "cloth"); c.bone("tail", "hips", (0, 110, -50)); [c.add(leaf((s*8, 122, -44), (s*16, 70, -86), 12, 3, up=(0, .6, -1)), BK, "tail", "cloth") for s in (-1, 0, 1)]
    ap = body.grow(6).u(ell(0, 158, 4, 40, 40, 50), 14); rg = lambda p: np.maximum.reduce([np.abs(p[:, 0]) - 34 - np.clip(176 - p[:, 1], 0, 60)*.42, 58 - p[:, 1], p[:, 1] - 186, 4 - p[:, 2]]); skirt = sup(0, 92, 8, 62, 44, 56, 3.2); ap = ap.u(skirt, 10)
    c.add(ap.on(rg, 4), CR, B, "cloth", e=8); c.add(ap.grow(1.8).on(lambda p: np.maximum(rg(p), np.abs(p[:, 1] - 72) - 10), 2), "#7a3f1a", B, "cloth", e=7); zigzag(c, ap.grow(1.8), 72, 8, ("#3f8a3a", "#f0a51e", "#d8431f"), B, -54, 54, 13)
    c.decal(crop("Nshimi", 153, 224, 209, 294, 192, "#efdfc0"), ap, (-27, 78, 27, 145), B, lift=1.6)
    for s in (-1, 1): c.add(tube([(s*32, 184, 44), (s*36, 200, 14), (s*20, 206, -20)], 5, flat=(2, .5)), CR, B, "cloth"); c.add(ell(s*32, 182, 46, 6), YE, B, "metal"); c.add(leaf((0, 108, -62), (s*24, 124, -64), 10, 3, up=(0, 0, -1)), CR, B, "cloth"); c.add(leaf((0, 108, -62), (s*14, 62, -66), 8, 3, up=(0, 0, -1)), CR, B, "cloth")
    for n, s in (("R", -1), ("L", 1)):
        c.leg(n, s*32, 84, 14, (17, 8, 7.5), BK, knee=6); 
        for a in (-32, 0, 32): d = F(np.sin(np.radians(a)), 0, np.cos(np.radians(a))); c.add(tube([F(s*34, 13, 0), F(s*34, 9, 0) + d*22, F(s*34, 6, 0) + d*40], (8, 7, 5)), BK, "foot_" + n); c.add(cap(F(s*34, 6, 0) + d*40, F(s*34, 2.5, 0) + d*52, 4, 1.4), "#55545c", "foot_" + n, "gloss")
        c.add(cap((s*34, 9, 0), (s*34, 6, -18), 6, 3), BK, "foot_" + n)
        c.arm(n, (s*52, 172, 0), (s*88, 136, 8), (s*(94 if s < 0 else 84), 158, 46), (19, 14, 10), BK, BK, 19 if s < 0 else 18, dirn=(0, .7, .6) if s < 0 else (-.2, .8, .4), thumb=(-.6, .4, .3) if s < 0 else (0, 1, .1), mat="cloth", fingers=3)
        aw = "arm_" + n
        for ring, (n_, L_, y0, col) in enumerate(((7, 82, 176, YE), (7, 72, 178, WH), (7, 56, 180, "#a9abb6"), (6, 40, 182, GY))):
            for i in range(n_): t = i/(n_ - 1); o = F(s*(56 + 30*t), y0 - 26*t, -14 + 6*t); c.add(leaf(o, o + F(s*(14 + 10*t), -L_ + 26*t, -26 + 16*t*2), 9, 2.4, 5, up=(s, .3, -.3)), col, aw, "cloth", e=5)
    c.add(box(98, 118, 44, 4, 34, 15, 3), "#f7f3ec", "fore_L", "cloth"); c.add(box(98, 92, 44, 4.6, 2, 15.6, 1), "#c9302c", "fore_L", "cloth")
    c.bone("prop", "hand_R", (-96, 184, 64)); bo = lathe([(0, 168), (26, 170), (50, 184), (56, 194), (52, 196), (0, 190)], -98, 66); c.add(bo, "#7d3f1d", "prop"); c.add(ell(-108, 194, 70, 27, 19, 25), "#fdfbf4", "prop"); 
    for i in range(16): a, q = r.rand()*3.4 - .6, 14 + r.rand()*24; c.add(ell(-94 + q*np.cos(a), 196 + r.rand()*8, 62 + q*np.sin(a)*.9, 7, 6, 7), ("#2f6b22", "#47892f", "#8a3b1a", "#a9522a")[i % 4], "prop", e=4)
