from cast_a import *
def cloche(c, x, y, z, R, h, col, tray, trayc, bone, knob="#e2a63a"):
    c.add(slab(x, z, tray, tray, y - 4, y + 2), trayc, bone, "metal"); c.add(ell(x, y, z, R, h, R).on(half(1, y + 1), 2), col, bone, "metal"); c.add(tor((x, y + 4, z), R, 2.8), trayc, bone, "metal")
    c.add(ell(x, y + h + 3, z, 7), knob, bone, "metal")
def gear(x, y, z, R, n, h):
    f = lambda p: np.maximum(np.hypot(p[:, 0] - x, p[:, 1] - y) - R - R*.13*np.tanh(4*np.sin(np.arctan2(p[:, 1] - y, p[:, 0] - x)*n)), np.abs(p[:, 2] - z) - h)
    return S(f, (x - R*1.2, y - R*1.2, z - h), (x + R*1.2, y + R*1.2, z + h)).cut(disc((x, y, z), (0, 0, 1), R*.36, h*3))

@who(343, 1.15)
def bosso(c):
    BU, BD, GO, OR, DK = "#7c1c34", "#5b1225", "#dfa02c", "#f08c36", "#3a0d18"
    c.bone("hips", "root", (0, 65, 0)); c.bone("spine", "hips", (0, 110, 0)); c.bone("head", "spine", (0, 170, 0)); B = ("y", "spine", "head", 105, 215)
    back = lambda p: np.abs(p[:, 0]) - (80 + (p[:, 1] - 160)*.10)
    bk = sup(0, 205, -14, 98, 137, 44, 5); bk = S(lambda p, b=bk: b.f(p + np.c_[np.zeros(len(p)), np.zeros(len(p)), np.clip(p[:, 1] - 170, 0, 200)*.16]), bk.lo - F(0, 0, 32), bk.hi)
    c.add(bk, BU, B, "cloth")
    for sg in (1, -1): c.add(edge(bk, lambda p, sg=sg: (p[:, 2] + np.clip(p[:, 1] - 170, 0, 200)*.16 + 14)*sg - 25, 3.4), GO, B, "metal", e=8)
    for x, y in ((-46, 302), (46, 302), (-62, 262), (62, 262)): c.add(ell(x, y, c.zon(bk, x, y), 6, 6, 4), GO, B, "metal")
    for P in ([(-46, 302), (0, 284), (46, 302)], [(-46, 302), (-62, 262)], [(46, 302), (62, 262)], [(-46, 302), (-40, 334)], [(46, 302), (40, 334)]): c.line(bk, P, 1.7, DK, B, "cloth", lift=-.4)
    c.eyes(bk, 34, 240, 25, "#4d2410", BU, rest=.32, sink=.3, bone="head"); c.brows(bk, 34, 263, 26, 8, DK, 11, 1, lift=6)
    mz = ell(0, 196, 18, 66, 54, 34).on(half(1, 150), 4); c.add(mz, OR, "head"); c.grin(mz, 0, 184, 23, 13, 3, "#6b3010", flip=-1)
    seat = sup(0, 108, 8, 92, 58, 56, 5); c.add(seat, BU, "spine", "cloth"); suit = ell(0, 118, 26, 76, 48, 42).on(half(1, 78), 4); c.add(suit, "#661529", "spine", "cloth")
    c.add(tube([(-90, 60, 52), (0, 57, 68), (90, 60, 52)], 4), GO, "spine", "metal"); sz = lambda x, y: c.zon(suit, x, y)
    for s in (-1, 1):
        c.add(poly([(s*2, 154), (s*46, 160), (s*30, 138)], sz(s*20, 146) + 2, 5, r=2), "#f7f3ee", "spine", "cloth")
        c.add(tube([(s*44, 150, sz(s*40, 142)), (s*26, 120, sz(s*26, 120) + 1), (s*4, 96, sz(s*4, 98) + 1)], (10, 9, 3), flat=(2, .5)), BD, "spine", "cloth")
    c.add(poly([(-6, 148), (6, 148), (9, 112), (0, 102), (-9, 112)], sz(0, 125) + 2, 3, r=2), "#cf2135", "spine", "cloth"); c.add(box(48, 120, sz(46, 120) + 1, 15, 8, 3), GO, "spine", "metal"); c.add(ell(0, 88, sz(0, 90) + 1, 6, 6, 4), GO, "spine", "metal")
    for n, s in (("R", -1), ("L", 1)):
        a = box(s*106, 98, 12, 21, 50, 54, 16).u(cap((s*108, 142, -36), (s*108, 142, 58), 29), 10); c.add(a, BU, "spine", "cloth"); c.add(edge(a, lambda p: 57 - p[:, 2], 3.2), GO, "spine", "metal", e=7); c.add(tor((s*108, 142, 84), 12, 2, 2), BD, "spine", "cloth")
        c.leg(n, s*48, 70, 26, 21, BD, "cloth"); c.foot(n, s*50, 33, 46, 38, BD, 12, mat="gloss"); c.add(slab(s*50, 12, 34, 48, 0, 8), GO, "foot_" + n, "metal")
    c.arm("R", (-104, 142, 10), (-132, 160, 14), (-130, 186, 20), (17, 17, 16), OR, OR, 31, dirn=(-.05, 1, .05), thumb=(1, .3, .2), fingers=4)
    c.arm("L", (104, 142, 10), (124, 158, 30), (112, 174, 52), (17, 17, 16), OR, OR, 25, dirn=(-.1, .5, .6), thumb=(-1, .3, .2))
    c.bone("prop", "hand_L", (108, 196, 66)); cloche(c, 108, 202, 66, 34, 32, GO, 39, GO, "prop")

@who(368, 1.02)
def bugzi(c):
    G1, G2, DG, YE, CR, BK = "#8fd821", "#79c517", "#14552b", "#f0b820", "#f6efd6", "#24302b"
    B = torso(c, 75, 110, (0, 180, 0)); head = ell(0, 236, 2, 88, 66, 70).u(ell(0, 208, 12, 94, 40, 66), 26); c.add(head, G1, "head")
    c.eye(head, -34, 234, 31, "#d99718", "R", G2, sink=.38); c.eye(head, 38, 234, 24, "#a3322a", "L", G2, sink=.35); c.brows(head, 36, 274, 18, 5.5, DG, -3, 6)
    c.smile(head, 2, 201, 30, 25, teeth=(9, 9), top=.35)
    for x, y, r in ((-68, 206, 5), (-60, 198, 3.5), (-72, 218, 3), (70, 206, 5), (62, 197, 3.5), (74, 216, 3)): c.patch(head, x, y, r, r*.8, "#5fae10", "head")
    c.add(leaf((0, 296, 0), (-10, 322, 4), 9), DG, "head"); c.add(leaf((2, 296, 0), (14, 318, 0), 9), G2, "head")
    c.add(edge(head, lambda p: p[:, 1] - 282 - p[:, 2]*.05, 6.5), BK, "head", "cloth", e=9)
    for s in (-1, 1):
        z = c.zon(head, s*34, 282) + 4; c.add(disc((s*32, 290, z), (s*.25, .35, 1), 24, 8, 4).rot(0, (0, 0, 0)), YE, "head"); c.add(disc((s*33, 292, z + 5), (s*.25, .35, 1), 17, 6, 3), "#4cc3ea", "head", "gloss"); c.add(box(s*76, 284, 36, 8, 10, 9, 3), YE, "head")
    for n, s, col in (("R", -1, "#ffd21e"), ("L", 1, "#ff5a47")):
        c.bone("ant_" + n, "head", (s*28, 300, -4)); c.bone("ant2_" + n, "ant_" + n, (s*50, 346, -2)); w = ("near", ["ant_" + n, "ant2_" + n], 12); c.add(tube([(s*28, 296, -4), (s*32, 326, -4), (s*46, 348, -2), (s*68, 352, 2)], 5), DG, w); c.add(ell(s*78, 353, 2, 17), col, "ant2_" + n, "glow"); c.add(tor((s*28, 306, -4), 8, 4), YE, "ant_" + n)
    body = ell(0, 112, 0, 72, 72, 58).u(ell(0, 84, 0, 70, 46, 60), 20); c.add(body, G1, B)
    c.add(ell(0, 108, 36, 58, 50, 30), DG, B); c.add(ell(0, 108, 38, 53, 45, 29), "#5fc9ad", B, "gloss"); c.add(ell(0, 108, 42, 53, 45, 33), "#bdf5ea", B, "glass")
    for i, (x, y, z, r, n, col) in enumerate(((-15, 106, 66, 25, 8, "#f6cf2f"), (24, 122, 65, 14, 7, "#2fb7a0"), (24, 91, 65, 14, 7, "#ee5c4e"))): c.bone("gear%d" % i, "spine", (x, y, z)); c.add(gear(x, y, z, r, n, 3.4), col, "gear%d" % i, keep=True, e=4)
    sh = ell(0, 118, -34, 76, 82, 46).on(half(2, -24, -1), 5); c.add(sh, DG, B, "gloss"); c.add(edge(ell(0, 118, -34, 76, 82, 46), half(2, -25, -1), 6), YE, B, e=8); c.line(sh, [(0, 198), (0, 118), (0, 40)], 2.6, YE, B, side=-1)
    for x, y, r in ((-26, 168, 9), (26, 168, 9), (-48, 128, 9), (48, 128, 9), (-22, 116, 12), (22, 116, 12), (-40, 82, 10), (40, 82, 10), (-14, 66, 7), (14, 66, 7)): c.patch(sh, x, y, r, r, YE, B, side=-1)
    c.add(tube([(-60, 168, 30), (-52, 184, -30), (0, 188, -58), (52, 184, -30), (60, 168, 30)], 7), BK, B)
    for s in (-1, 1):
        o = F(s*58, 160, 48); d = F(s*.45, 0, .9); c.add(disc(o, d, 25, 11, 5), BK, B); c.add(disc(o + d*9, d, 20, 5, 3), "#e8622a", B); c.add(disc(o + d*13, d, 14, 3, 2), "#33302f", B); q = o + d*16.5
        for P in ([(-4, 6), (-9, 0), (-4, -6)], [(4, 6), (9, 0), (4, -6)], [(2, 7), (-2, -7)]): c.add(tube([(q[0] + a*.9, q[1] + b, q[2] - s*a*.45) for a, b in P], 1.3, 2), "#f4f1ea", B, "glow", e=2.4)
    for n, s in (("R", -1), ("L", 1)): c.leg(n, s*45, 76, 26, (32, 30, 28), G1); c.add(tor((s*46, 46, 0), 29, 4), YE, "shin_" + n); c.foot(n, s*54, 44, 56, 44, G2, 14, 3, CR, out=8)
    c.arm("R", (-64, 146, 4), (-108, 122, 10), (-104, 124, 46), (24, 23, 19), G1, G1, 24, dirn=(.3, .3, .8), thumb=(.8, .6, .2)); c.arm("L", (64, 146, 4), (100, 116, 0), (112, 92, 14), (24, 23, 19), G1, G1, 25)
    c.add(tor((108, 104, 8), 20, 7).rot(30, (108, 104, 8), 2), DG, "hand_L"); c.add(tor((-106, 124, 32), 19, 7, 2), DG, "fore_R")
    c.bone("prop", "hand_R", (-92, 134, 74)); c.add(box(-92, 138, 78, 24, 42, 1.6, 1).rot(6, (-92, 138, 78)), "#f1e3b8", "prop", "cloth")
    for y in (181, 95): c.add(cap((-116, y, 80), (-68, y + 5, 80), 6), "#e3cf98", "prop", "cloth")
    for i in range(4): c.add(box(-102, 164 - i*17, 80, 5, 5, 1.4, 1), "#d2483c", "prop"); c.add(box(-83, 165 - i*17, 80, 9, 1.4, 1.2, 1), "#8c7a55", "prop")

@who(310, .98)
def bwalli(c):
    WH, TA, GR, GD = "#f7f0e6", "#cdbf9f", "#27a043", "#1b8035"; c.bone("hips", "root", (0, 40, 0)); c.bone("spine", "hips", (0, 90, 0)); c.bone("head", "spine", (0, 135, 0)); B = ("y", "hips", "head", 50, 175)
    body = lathe([(0, 20), (70, 22), (112, 38), (128, 72), (120, 118), (100, 165), (70, 212), (38, 236), (0, 241)], sz=.92); bd = body.cut(ell(112, 212, 26, 41), 5); c.add(bd, WH, B, e=10)
    c.eyes(body, 42, 166, 21, "#17100e", WH, white="#8a4a1c", big=.8, pupil=.86, sink=.55, bone="head"); c.smile(body, 0, 137, 25, 22, bone="head", top=.3)
    for x in (-72, 72): c.patch(body, x, 131, 17, 13, "#f7aeab", B)
    for i, (x, h, r) in enumerate(((0, 312, 25), (-33, 300, 23), (33, 300, 23), (-60, 280, 20), (60, 280, 20))): b = c.bone("hair%d" % i, "head", (x*.35, 232, -4)); c.add(tube([(x*.4, 224, -4), (x*.82, (224 + h)/2 + 6, -6), (x, h - r, -6 - (i > 2)*6)], (r*.8, r, r), flat=(2, .7)), GR if i % 2 else "#2fae4c", b)
    for n, s in (("R", -1), ("L", 1)):
        c.leg(n, s*34, 45, 20, 20, "#8e4a1f"); c.foot(n, s*35, 29, 36, 30, "#9a5224", 8)
        c.arm(n, (s*112, 100, 0), (s*116, 82, 52), (s*66, 84, 100), (26, 24, 21), WH, WH, 22, dirn=(-s, .02, .25), thumb=(0, 1, .2), fingers=1); c.add(tube([(s*133, 100, 6), (s*134, 84, 54), (s*92, 86, 104)], (6, 7, 6), flat=(1, 2.0)), TA, ("near", ["arm_" + n, "fore_" + n, "hand_" + n], 8))
    c.bone("prop", "spine", (0, 85, 118)); bo = lathe([(0, 32), (24, 34), (43, 52), (52, 82), (54, 95), (50, 97), (0, 90)], 0, 116); c.add(bo, "#b8501d", "prop"); c.add(tor((0, 95, 116), 51, 4), "#a24316", "prop")
    r = np.random.RandomState(4); c.add(ell(0, 93, 116, 48, 15, 48), "#3b7a2a", "prop")
    for i in range(20): a, q = r.rand()*6.28, r.rand()**.5*40; c.add(ell(q*np.cos(a), 94 + 13*(1 - (q/48)**2)**.5, 116 + q*np.sin(a), 7, 4.5, 6), ["#4f9a34", "#2c6420", "#c98a3a", "#69ad3f"][i % 4], "prop", e=4, ao=False)

@who(375, 1.2)
def chikando(c):
    NV, WH, BU, GO, OR = "#2b3046", "#f3ebe4", "#741a30", "#d99a33", "#f28a1c"; B = torso(c, 80, 125, (0, 195, 2))
    head = ell(0, 246, 0, 80, 58, 70); c.add(head, NV, "head", "cloth"); mask = uni(ell(-32, 250, 30, 38, 34, 42), ell(32, 250, 30, 38, 34, 42), ell(0, 222, 30, 56, 32, 40), k=8)
    c.add(head.grow(2).on(lambda p: np.maximum(mask.f(p*F(1, 1, 0) + F(0, 0, 30)), 5 - p[:, 2]), 2), WH, "head", "cloth"); face = head.grow(2)
    c.eyes(face, 28, 250, 20, "#4d2814", WH, sink=.35, big=.74); c.brows(face, 32, 280, 12, 3.6, "#15182a", -2, 4)
    c.add(ell(0, 236, 78, 31, 9, 34).u(ell(0, 245, 74, 15, 12, 20), 8), OR, "head", "gloss"); c.bone("mouth", "head", (0, 224, 66)); c.add(ell(0, 219, 68, 21, 9, 24), "#e0741a", "mouth"); c.add(ell(0, 226, 72, 23, 7, 26), "#a8302c", "mouth")
    hb = lathe([(0, 280), (62, 280), (64, 285), (63, 304), (0, 304)], smooth=False, sz=.92); c.add(hb, BU, "head", "cloth")
    for y in (282, 303): c.add(tor((0, y, 0), 63, 3, 1, (1, .92)), GO, "head", "metal")
    c.add(uni(ell(0, 344, 0, 48, 32, 46), ell(-46, 334, 6, 32, 28, 34), ell(46, 334, 6, 32, 28, 34), ell(-20, 340, 34, 32, 27, 28), ell(24, 340, 32, 32, 27, 28), ell(-20, 338, -34, 34, 28, 26), ell(24, 338, -34, 34, 28, 26), ell(0, 316, 0, 56, 22, 50), k=9), WH, "head", "cloth", e=9)
    body = lathe([(0, 24), (52, 28), (84, 50), (92, 85), (88, 125), (76, 160), (58, 190), (0, 200)], sz=.88); c.add(body, NV, B, "cloth"); coat = body.grow(7); reg = lambda p: np.maximum(108 - p[:, 1], p[:, 1] - 205); c.add(coat.on(reg, 4), WH, B, "cloth")
    c.line(coat, [(18, 186), (10, 150), (8, 112)], 1.6, "#cfc3bb", B, "cloth"); c.buttons(coat, [(x, y) for x in (-24, 30) for y in (163, 139)], 8, GO, B)
    c.add(edge(coat, half(1, 112), 5), BU, B, "cloth", e=7); ap = body.grow(12).on(lambda p: np.maximum.reduce([np.abs(p[:, 0]) - 66, 46 - p[:, 1], p[:, 1] - 112, 20 - p[:, 2]]), 4); c.add(ap, BU, B, "cloth")
    c.line(ap, [(-60, 106), (-61, 80), (-58, 53), (-30, 51), (0, 51), (30, 51), (58, 53), (61, 80), (60, 106)], 2.6, GO, B, "metal")
    c.line(ap, [(-14, 90), (-14, 62)], 2.4, GO, B, "metal"); c.line(ap, [(12, 80), (12, 62)], 2.4, GO, B, "metal"); c.patch(ap, 12, 87, 6.5, 9, GO, B, "metal", lift=2.4)
    for x in (-19, -14, -9): c.line(ap, [(x, 94), (x, 84)], 1.5, GO, B, "metal")
    c.line(ap, [(-19, 84), (-14, 81), (-9, 84)], 1.5, GO, B, "metal")
    c.add(box(78, 82, 66, 15, 34, 5, 4).rot(28, (78, 82, 66), 1), "#f8f4ee", B, "cloth"); c.add(box(78, 56, 66, 15.6, 2, 5.6, 2).rot(28, (78, 82, 66), 1), BU, B, "cloth")
    c.add(tube([(-62, 192, -14), (-60, 190, 34), (0, 176, 66), (60, 190, 34), (62, 192, -14)], (16, 17, 14, 17, 16)), BU, B, "cloth"); c.add(tube([(-60, 194, -20), (0, 192, -62), (60, 194, -20)], (17, 22, 17)), BU, B, "cloth")
    c.add(ell(0, 172, 76, 12), "#8a2440", B, "cloth")
    for s in (-1, 1): c.add(leaf((0, 172, 76), (s*30, 146, 74), 13, 4), BU, B, "cloth"); c.add(leaf((0, 172, 78), (s*34, 182, 76), 12, 5), "#8a2440", B, "cloth")
    for s in (-1, 1): c.add(tube([(0, 112, -88), (s*22, 126, -94), (s*30, 108, -90), (0, 110, -88)], 6), BU, B, "cloth"); c.add(leaf((0, 108, -88), (s*16, 60, -84), 10, 3, up=(0, 0, -1)), BU, B, "cloth")
    for n, s in (("R", -1), ("L", 1)): c.leg(n, s*44, 62, 20, 26, NV, "cloth"); c.foot(n, s*48, 38, 50, 26, OR, 16, 3, out=9)
    c.arm("R", (-68, 172, 0), (-108, 142, 16), (-108, 162, 50), (27, 25, 18), NV, NV, 22, dirn=(0, .8, .4), thumb=(-.8, .3, .3), sleeve=(WH, 1.2, 5, "cloth", BU), mat="cloth"); c.arm("L", (68, 172, 0), (104, 130, 0), (110, 100, 8), (27, 25, 18), NV, NV, 22, sleeve=(WH, 1.2, 5, "cloth", BU), mat="cloth")
    c.bone("prop", "hand_R", (-112, 190, 62)); cloche(c, -112, 192, 62, 42, 44, "#b9bbc4", 53, GO, "prop")

@who(308, .92)
def chungu(c):
    PU, OR, YE = "#3f3384", "#f5821f", "#ffd93a"; c.bone("hips", "root", (0, 100, 0)); c.bone("spine", "hips", (0, 130, 0)); c.bone("head", "spine", (0, 165, 0)); B = ("y", "hips", "head", 90, 190)
    body = ell(0, 155, 0, 82, 93, 74); c.add(body, PU, B, e=9); c.eyes(body, 32, 186, 30, "#f07a10", PU, sink=.45, bone="head", white="#fff6ea"); c.grin(body, 0, 148, 16, 9, 2.4, "#f3e3d0"); 
    for x, y in ((-54, 132), (-30, 105), (0, 115), (34, 102), (55, 132), (18, 82), (-20, 80), (60, 165), (-62, 168)): c.add(ell(x, y, c.zon(body, x, y), 4, 4, 2.6), "#ffe7bf", B, "glow")
    for x, y in ((-40, 190), (0, 194), (30, 176), (-10, 140), (36, 128), (-34, 110)): c.add(ell(x, y, c.zon(body, x, y, sg=-1), 4, 4, 2.6), "#ffe7bf", B, "glow")
    for n, s in (("R", -1), ("L", 1)):
        c.bone("ear1_" + n, "head", (s*38, 226, 0)); c.bone("ear2_" + n, "ear1_" + n, (s*46, 270, 0)); w = ("near", ["ear1_" + n, "ear2_" + n], 16); e = ell(s*44, 262, 0, 27, 47, 17).rot(-s*10, (s*44, 262, 0)); c.add(e, PU, w); c.add(ell(s*44, 258, 11, 16, 35, 10).rot(-s*10, (s*44, 262, 0)), OR, w)
        c.bone("wing1_" + n, "spine", (s*74, 172, -6)); c.bone("wing2_" + n, "wing1_" + n, (s*118, 184, -10)); w = ("near", ["wing1_" + n, "wing2_" + n], 16)
        pts = [(74, 172), (108, 188), (160, 172), (146, 154), (136, 142), (127, 116), (116, 126), (104, 108), (92, 122), (76, 118)]; c.add(poly([(s*x, y) for x, y in pts], -8, 3.2, r=2), OR, w); c.add(tube([(s*72, 168, -6), (s*106, 188, -8), (s*134, 186, -8), (s*162, 172, -8)], (8, 7, 6, 4)), PU, w)
        c.add(tube([(s*80, 170, -4), (s*98, 140, -4), (s*104, 112, -6)], 2.4), "#c95d10", w)
        c.add(tube([(s*110, 184, -4), (s*122, 150, -4), (s*127, 120, -6)], 2.2), "#c95d10", w)
    P = [(6, 70, -8), (10, 34, -6), (38, 12, 0), (72, 24, 6), (82, 50, 8)]; par = "hips"
    for i in range(3): par = c.bone("tail%d" % i, par, P[i + (i > 1)*1 if i < 2 else 3])
    c.add(tube(P, (13, 11, 10, 9, 8)), PU, ("near", ["tail0", "tail1", "tail2"], 14)); c.add(ell(83, 72, 8, 23), YE, "tail2", "glow")
    c.add(leaf((56, 292, 10), (114, 272, 14), 13, 3, 14, up=(0, 1, .2)), "#ff4d94", "ear2_L")

@who(308, .95)
def dubbu(c):
    R1, R2, YE = "#ee3f60", "#b31c3d", "#ffb92a"; B = torso(c, 55, 90, (0, 130, 0)); head = sup(0, 214, 0, 88, 84, 76, 4.2); c.add(head, R1, "head")
    c.eyes(head, 37, 212, 28, "#7d1238", R1, sink=.4); c.smile(head, 0, 176, 39, 30, teeth=(8, 13), top=.16)
    for n, s in (("R", -1), ("L", 1)): c.bone("ear1_" + n, "head", (s*52, 276, 0)); c.add(ell(s*58, 282, 0, 27, 27, 18), R2, "ear1_" + n); c.add(ell(s*58, 282, 11, 16, 16, 10), "#d62f50", "ear1_" + n)
    for x, y in ((0, 262), (-60, 256), (60, 256), (-62, 152), (62, 152)): c.patch(head, x, y, 9, 7, "#fff5f2", "head")
    for x, y in ((0, 258), (-46, 216), (46, 216), (0, 194), (-68, 166), (68, 166), (-68, 252), (68, 252)): c.patch(head, x, y, 10, 10, "#fff5f2", "head", side=-1)
    body = ell(0, 78, 0, 68, 60, 56).u(ell(0, 60, 0, 70, 40, 58), 16); c.add(body, R1, B); c.add(body.grow(2).on(half(1, 48, -1), 2), R2, B); c.add(body.grow(4).on(lambda p: np.abs(p[:, 1] - 62) - 11, 3), YE, B); c.add(disc((0, 62, 62), (0, 0, 1), 21, 6, 4), "#ffcf4d", B, "metal"); c.add(poly([(5.2*(1 + (i % 2)*1.1)*np.sin(i*np.pi/5 + np.pi), 62 + 5.2*(1 + (i % 2)*1.1)*np.cos(i*np.pi/5 + np.pi)) for i in range(10)], 69, 2), "#e08a12", B)
    for n, s in (("R", -1), ("L", 1)): c.leg(n, s*32, 50, 20, 24, R2); c.foot(n, s*33, 30, 38, 34, R2, 8)
    c.arm("R", (-58, 112, 4), (-98, 82, 22), (-62, 84, 74), (21, 21, 19), R1, R1, 21, dirn=(.8, .1, .4), thumb=(.3, 1, .2)); c.arm("L", (58, 112, 4), (104, 108, 8), (120, 144, 18), (21, 21, 18), R1, R1, 21, dirn=(0, 1, .1))
    P = [(20, 50, -52), (56, 46, -66), (76, 70, -66), (62, 90, -64), (48, 76, -62)]; c.bone("tail0", "hips", P[0]); c.bone("tail1", "tail0", P[2]); c.add(tube(P, (9, 9, 8, 7, 6)), R2, ("near", ["tail0", "tail1"], 14))
    c.bone("prop", "hand_R", (-24, 92, 92)); g = uni(box(-14, 98, 92, 34, 16, 9, 8), cap((-46, 92, 92), (-54, 72, 98), 13), cap((18, 92, 92), (26, 72, 98), 13), k=8); c.add(g, "#2a2a2e", "prop", "gloss")
    for x, y in ((-30, 92), (2, 92)): c.add(disc((x, y, 102), (0, 0, 1), 7, 4), "#47474d", "prop")
    for x, y, col in ((14, 110, "#ffd23d"), (22, 103, "#ee4040"), (14, 97, "#39c46a"), (7, 103, "#3f8fe0")): c.add(ell(x, y, 101, 3.6), col, "prop", "gloss", e=3)
    c.add(box(-42, 104, 101, 7, 2.4, 2, 1), "#d8d8d8", "prop"); c.add(box(-42, 104, 101, 2.4, 7, 2, 1), "#d8d8d8", "prop")

@who(345, 1.12)
def fundi(c):
    SK, CR, BL, BD, BR, GI, GO = "#dcc09a", "#f3e6d2", "#27489a", "#1d3576", "#8a6040", "#b98f62", "#e0a32e"; B = torso(c, 75, 120, (0, 185, 4))
    head = lathe([(0, 172), (60, 176), (74, 198), (74, 230), (64, 262), (50, 285), (0, 290)], sz=.92); c.add(head, SK, "head")
    c.bone("cap", "head", (0, 275, 0)); cone = S(lambda p: np.maximum(np.maximum(np.abs(p[:, 0])*.92, np.abs(p[:, 2])*1.05) - 58 - np.clip(p[:, 1] - 268, 0, 60)*1.35 - 2.6*np.cos(np.arctan2(p[:, 0], p[:, 2])*34), np.maximum(266 - p[:, 1], p[:, 1] - 322))*.6, (-140, 264, -124), (140, 323, 124)); c.add(cone, GI, "cap", "cloth", e=6)
    top = box(0, 328, 0, 134, 11, 116, 9); c.add(top, BL, "cap", "cloth"); c.add(S(lambda p: np.hypot(np.maximum(np.abs(p[:, 0]) - 126, np.abs(p[:, 2]) - 108) - 8, p[:, 1] - 325) - 3.2, (-140, 318, -122), (140, 332, 122)), "#dfe6f4", "cap", "cloth", e=9); c.add(S(lambda p: np.maximum(np.abs(np.maximum(np.abs(p[:, 0]) - 104, np.abs(p[:, 2]) - 86)) - 2.6, np.abs(p[:, 1] - 338.5) - 1.6), (-108, 336, -90), (108, 341, 90)), "#dfe6f4", "cap", "cloth", e=8)
    c.bone("moss0", "cap", (126, 326, 100)); c.bone("moss1", "moss0", (132, 290, 108)); r = np.random.RandomState(2)
    c.add(ell(124, 338, 98, 14, 10, 14), "#5d8a1f", "moss0")
    for i in range(16): t = i/15; c.add(ell(130 + r.randn()*7*(1 - t*.5), 328 - t*88, 110 + r.randn()*7*(1 - t*.5), 9 - 3*t, 11 - 3*t, 9 - 3*t), ["#6f9a24", "#5d8a1f", "#86ad38"][i % 3], ("near", ["moss0", "moss1"], 16), e=5)
    c.eyes(head, 30, 232, 19, "#3a2415", SK, rest=.75, sink=.35, big=.66); c.brows(head, 32, 264, 14, 5.5, "#5a3a24", 0, 4, lift=4)
    for s in (-1, 1): c.add(tor((s*31, 230, c.zon(head, s*31, 230) + 7), 27, 3.4, 2).rot(s*12, (s*31, 230, 70), 1), "#2a55ad", "head", "gloss"); c.add(tube([(s*58, 232, 62), (s*76, 234, 20), (s*70, 236, -10)], 2.6), "#2a55ad", "head", "gloss")
    c.add(cap((-6, 234, 80), (6, 234, 80), 3), "#2a55ad", "head", "gloss"); c.smile(head, 2, 200, 20, 19)
    body = lathe([(0, 32), (56, 36), (84, 60), (92, 95), (84, 135), (66, 168), (44, 188), (0, 192)], sz=.88); c.add(body, SK, B); sh = body.grow(3); c.add(sh.on(half(1, 88), 3), CR, B, "cloth"); vest = body.grow(9)
    op = lambda p: np.maximum(np.abs(p[:, 0]) - 11 - np.clip(p[:, 1] - 120, 0, 90)*.32, 5 - p[:, 2]); slit = lambda p: np.maximum(np.abs(p[:, 0]) - (112 - p[:, 1])*.35, p[:, 2]); reg = lambda p: np.maximum.reduce([66 - p[:, 1], p[:, 1] - 178, -op(p), -slit(p)])
    c.add(vest.on(reg, 4), BL, B, "cloth"); c.add(edge(vest, reg, 3), CR, B, "cloth", e=6); c.add(vest.grow(.6).on(lambda p: np.abs(reg(p) + 11) - .9 - 90*(np.sin(p[:, 1]*.5 + p[:, 0]*.5 + p[:, 2]*.3) < -.35), .1), "#8fa8dd", B, "cloth", e=3) if False else None
    c.buttons(sh, [(0, 146), (0, 126), (0, 106)], 7.5, GO, B); c.buttons(vest, [(-24, 142), (-24, 110)], 5, GO, B); c.add(ell(0, 176, 60, 7, 8, 6), BD, B, "cloth")
    for s in (-1, 1): c.add(leaf((0, 176, 60), (s*32, 178, 56), 14, 6), "#2d55b3", B, "cloth"); c.add(tube([(s*40, 186, 14), (s*28, 184, 44), (s*8, 174, 58)], (9, 10, 5)), CR, B, "cloth")
    z = c.zon(vest, 52, 110); c.add(box(52, 106, z, 16, 16, 5, 4).rot(32, (52, 106, z), 1), BL, B, "cloth"); [c.add(cap((44 + i*8, 118, z + 3 - i*4), (44 + i*8, 136 - i*3, z + 1 - i*4), 3.4), q, B) for i, q in enumerate(("#f8f5ee", GO, "#f8f5ee"))]
    for n, s in (("R", -1), ("L", 1)): c.leg(n, s*40, 62, 22, 32, SK); c.foot(n, s*46, 38, 48, 36, BR, 12)
    c.arm("R", (-66, 158, 2), (-110, 124, 10), (-100, 150, 50), (26, 26, 19), CR, BR, 23, dirn=(.1, .8, .4), thumb=(1, .3, .2), sleeve=(CR, 1.2, 4, "cloth", BL), mat="cloth"); c.arm("L", (66, 158, 2), (100, 122, 0), (112, 88, 10), (26, 26, 19), CR, BR, 24, sleeve=(CR, 1.2, 4, "cloth", BL), mat="cloth")
    c.bone("prop", "hand_R", (-96, 172, 62)); c.add(cap((-92, 162, 64), (-104, 214, 70), 7), "#fbfaf6", "prop")
