from cast_c import *

@who(300, 1.0)
def polyko(c):
    OR, BL, BR = "#f8921c", "#24b4f4", "#7a3f1a"; B = torso(c, 45, 90, (0, 142, 0)); r = np.random.RandomState(5)
    N = []
    for a in np.arange(6)*60 + 0: N.append((np.sin(np.radians(a))*.97, .02, np.cos(np.radians(a))*.97, 78))
    for a in np.arange(6)*60 + 30: N.append((np.sin(np.radians(a))*.60, .78, np.cos(np.radians(a))*.60, 68)); N.append((np.sin(np.radians(a))*.62, -.76, np.cos(np.radians(a))*.62, 66))
    NN = A([n[:3] for n in N]); NN /= np.linalg.norm(NN, axis=1, keepdims=True); DD = A([n[3] for n in N]); o = F(0, 218, 0); q = F(1, .97, 1)
    def hd(p): d = ((p - o)*q) @ NN.T - DD; k = 1.2; m = d.max(1); return m + k*np.log(np.exp((d - m[:, None])/k).sum(1)) - 1
    head = S(hd, (-92, 130, -92), (92, 306, 92)); c.add(head, OR, "head", e=9, flat=True)
    c.eyes(head, 37, 214, 27, "#1d8fe8", OR, sink=.42); c.grin(head, 0, 177, 18, 9, 3, "#4a230e")
    body = lathe([(0, 30), (48, 30), (52, 34), (50, 90), (46, 138), (42, 143), (0, 143)], smooth=False, sz=.9).grow(3); c.add(body, OR, B)
    c.bone("rib0", "head", (76, 194, -4)); c.bone("rib1", "rib0", (112, 194, -6)); c.add(S(lambda p: np.maximum(np.maximum(np.abs(p[:, 1] - 196 + 4*np.sin(p[:, 0]*.06)) - 11 - np.clip(p[:, 0] - 84, 0, 60)*.12, np.maximum(74 - p[:, 0], p[:, 0] - 134 + np.abs(12 - np.abs(p[:, 1] - 196))*.0 - np.abs(p[:, 1] - 196)*.6 + 6)), np.abs(p[:, 2] + 4) - 4)*.8, (72, 172, -10), (140, 218, 2)), BL, ("near", ["rib0", "rib1"], 16), "gloss")
    for n, s in (("R", -1), ("L", 1)): c.leg(n, s*26, 40, 16, 20, BR); c.foot(n, s*27, 27, 36, 30, BR, 8)
    c.arm("R", (-46, 122, 2), (-76, 92, 18), (-56, 74, 60), (16, 16, 15), OR, OR, 17, dirn=(.2, 0, 1), thumb=(.3, 1, 0), fingers=1); c.arm("L", (46, 122, 2), (84, 98, 6), (96, 132, 16), (16, 16, 15), OR, OR, 17, dirn=(0, 1, .1), fingers=1)
    c.bone("prop", "hand_R", (-70, 96, 88)); O = F(-72, 98, 92); V = [O + F(*v) for v in ((0, 40, 0), (0, -40, 0), (36, 0, 0), (-36, 0, 0), (0, 0, 32), (0, 0, -32))]
    c.add(S(lambda p: (np.abs(p[:, 0] - O[0])/36 + np.abs(p[:, 1] - O[1])/40 + np.abs(p[:, 2] - O[2])/32 - 1)*19, O - F(36, 40, 32), O + F(36, 40, 32)), "#8fe6ff", "prop", "glass", e=8)
    for i in range(6):
        for j in range(i + 1, 6):
            if j != i + 1 or i % 2: c.add(cap(V[i], V[j], 3.1), BL, "prop", "glow", e=4.5)

@who(372, 1.15)
def popoko(c):
    FU, CR, BR, GR, GO = "#c98d42", "#f2dfbd", "#5a3420", "#0f4a44", "#d9a02c"; B = torso(c, 75, 125, (0, 192, 4)); head = ell(0, 248, 0, 82, 62, 68).u(ell(0, 226, 12, 90, 40, 62), 24); c.add(head, FU, "head", "cloth"); f2 = head.grow(1.8)
    msk = uni(ell(0, 216, 0, 66, 30, 400), ell(-34, 256, 0, 26, 26, 400), ell(34, 256, 0, 26, 26, 400), k=16); c.add(f2.on(both(msk, half(2, 8)), 2), CR, "head", "cloth"); f3 = head.grow(1.8)
    for s in (-1, 1): c.patch(f3, s*36, 246, 29, 24, BR, "head", "cloth", rot=-s*28)
    f4 = head.grow(2.6); c.eyes(f4, 31, 247, 21, "#8a4a16", BR, sink=.4); c.brows(f4, 34, 276, 13, 4.5, "#3a2012", -2, 5)
    mz = ell(0, 219, 54, 34, 22, 34); c.add(mz, CR, "head", "cloth"); c.add(ell(0, 232, 86, 14, 10, 9), "#3a2018", "head", "gloss"); c.smile(mz, 0, 211, 21, 18, top=.45); c.line(mz, [(0, 224), (0, 214)], 1.4, BR, "head")
    for n, s in (("R", -1), ("L", 1)): c.bone("ear1_" + n, "head", (s*78, 250, -8)); c.add(ell(s*88, 250, -10, 20, 28, 13), FU, "ear1_" + n, "cloth"); c.add(ell(s*90, 249, -2, 13, 20, 9), BR, "ear1_" + n, "cloth")
    c.bone("cap", "head", (0, 292, 0)); band = lathe([(0, 284), (70, 284), (72, 288), (74, 312), (0, 314)], smooth=False, sz=.92); c.add(band, GR, "cap", "cloth"); c.add(lathe([(0, 308), (74, 310), (92, 326), (92, 340), (72, 354), (30, 360), (0, 361)], z=4, sz=.95), GR, "cap", "cloth"); c.add(tor((0, 296, 0), 72.5, 4.5, 1, (1, .92)), GO, "cap", "metal")
    c.add(ell(0, 287, 60, 62, 5, 36).on(half(2, 40), 3).rot(12, (0, 287, 50), 0), "#0a332f", "cap", "gloss"); 
    for i, h in enumerate((10, 16, 22, 16, 10)): c.add(box(-12 + i*6, 316 + h/2, 76, 2.2, h/2, 7, 1), GO, "cap", "metal")
    body = lathe([(0, 26), (54, 30), (84, 52), (92, 86), (84, 128), (66, 164), (46, 190), (0, 196)], sz=.86); c.add(body, FU, B, "cloth"); c.add(body.grow(1.8).on(both(ell(0, 60, 60, 56, 40, 60)), 3), CR, B, "cloth"); j = body.grow(8)
    slit = lambda p: np.maximum(np.abs(p[:, 0]) - (100 - p[:, 1])*.6, 10 - p[:, 2]); vee = lambda p: np.maximum(np.abs(p[:, 0]) - (p[:, 1] - 146)*.62, 10 - p[:, 2]); reg = lambda p: np.maximum.reduce([72 - p[:, 1], p[:, 1] - 200, -slit(p), -vee(p)])
    c.add(j.on(reg, 4), GR, B, "cloth"); c.add(edge(j, reg, 3), GO, B, "metal", e=6); c.add(body.grow(4).on(both(vee, half(1, 200, -1)), 2), "#f8f4ec", B, "cloth"); vz = lambda x, y: c.zon(body, x, y) + 5
    c.add(poly([(-6, 184), (6, 184), (9, 158), (0, 148), (-9, 158)], vz(0, 168) + 2, 3, r=1.5), "#0c3b36", B, "cloth"); c.line(j, [(4, 144), (4, 104)], 2, GO, B, "metal"); c.buttons(j, [(-7, y) for y in (138, 118, 100)], 6, GO, B)
    for s in (-1, 1): c.add(tube([(s*42, 194, 10), (s*32, 184, 44), (s*6, 150, 66)], (11, 12, 4)), GR, B, "cloth"); c.add(tube([(s*50, 190, 14), (s*42, 172, 50), (s*8, 146, 71)], 2.6), GO, B, "metal"); c.add(box(s*62, 182, 0, 19, 4.5, 15, 4).rot(-s*22, (s*62, 182, 0)), GO, B, "metal")
    z = c.zon(j, 50, 142); c.add(poly([(38, 156), (62, 156), (61, 138), (50, 128), (39, 138)], z - 1, 6, r=1.5).rot(24, (50, 142, z), 1), GO, B, "metal"); [c.add(box(44 + i*6, 142 + (i % 2)*2, z + 4 - i*2.2, 1.7, 6 + (i % 2)*2, 3, 1), GR, B) for i in range(3)]
    P = [(0, 56, -62), (0, 44, -104), (0, 80, -132), (0, 124, -128), (0, 150, -108)]; w = ("near", [c.bone("tail0", "hips", P[0]), c.bone("tail1", "tail0", P[1]), c.bone("tail2", "tail1", P[2]), c.bone("tail3", "tail2", P[3])], 16); c.add(tube(P, (20, 21, 20, 18, 11)), FU, w, "cloth"); c.add(tube([(0, 116, -130), (0, 134, -122), (0, 151, -107)], (20.5, 18, 12.5)), BR, w, "cloth")
    for n, s in (("R", -1), ("L", 1)): c.leg(n, s*42, 58, 20, 30, FU, "cloth"); c.foot(n, s*46, 36, 48, 30, "#7a4a28", 12, 3, out=8, mat="cloth")
    c.arm("R", (-68, 176, 2), (-106, 136, 10), (-92, 130, 58), (25, 24, 20), FU, FU, 24, dirn=(.4, .1, .9), thumb=(.2, 1, .3), sleeve=(GR, .95, 5, "cloth", GO), mat="cloth"); c.arm("L", (68, 176, 2), (100, 134, 2), (108, 100, 14), (25, 24, 20), FU, FU, 24, sleeve=(GR, .95, 5, "cloth", GO), mat="cloth")
    c.add(tor((107, 112, 10), 21, 5).rot(12, (107, 112, 10), 2), "#241d1a", "hand_L", "cloth"); c.add(disc((122, 114, 24), (.7, .1, .7), 10, 4), GO, "hand_L", "metal")
    c.bone("prop", "hand_R", (-70, 146, 82)); bk = box(-62, 150, 88, 35, 46, 5, 2).rot(8, (-62, 150, 88)); c.add(bk, "#0e4640", "prop"); c.add(box(-62, 150, 86, 34, 44, 3.4, 1).mv(3, 0, -1).rot(8, (-62, 150, 88)), "#f4efe2", "prop"); [c.add(box(-78 + k*8, 154 + h/2, 93, 2.6, h/2, 1.4, 1).rot(8, (-62, 150, 88)), GO, "prop", "metal") for k, h in enumerate((12, 20, 28, 20, 12))]; c.add(box(-62, 134, 93, 24, 1.8, 1.2, 1).rot(8, (-62, 150, 88)), GO, "prop", "metal"); c.add(box(-62, 126, 93, 15, 1.3, 1.2, 1).rot(8, (-62, 150, 88)), GO, "prop", "metal")

@who(368, 1.18)
def sabu(c):
    OR, YE, BL, GO, NA, SK = "#f0611c", "#f9b233", "#1f56c0", "#efb02a", "#25304f", "#f2701e"; B = torso(c, 85, 130, (0, 198, 2)); head = ell(0, 268, -4, 74, 56, 60).u(ell(0, 246, 14, 62, 32, 50), 22); c.add(head, OR, "head")
    c.add(head.grow(2).on(lambda p: np.maximum(p[:, 1] - 262 - 5*np.cos(p[:, 0]*.09), 6 - p[:, 2]), 3), YE, "head"); fc = head.grow(2)
    c.eyes(fc, 33, 284, 24, "#1d86d8", OR, sink=.3); c.brows(fc, 35, 312, 14, 4, "#b83d0c", -2, 4); lp = ell(0, 250, 52, 48, 15, 18); c.add(lp, "#fbbf3f", "head", "gloss"); c.smile(ell(0, 244, 22, 50, 30, 46), 0, 247, 34, 24, teeth=(8, 7), top=.28, lift=3)
    c.bone("fin", "head", (0, 318, -16)); c.add(leaf((0, 306, 6), (0, 322, -62), 20, 3, up=(1, 0, 0)), "#e0480f", "fin")
    for i in range(26): a = 2.2 + (i % 7)*.32; y = 300 - (i//7)*16; d = F(np.sin(a + (i//7 % 2)*.16)*66, y, np.cos(a + (i//7 % 2)*.16)*54 - 4); c.add(ell(*(d*F(.98, 1, .98)), 9, 9, 7), "#d94f14", "head", e=6)
    bowl = lathe([(0, 206), (52, 208), (80, 228), (95, 268), (86, 312), (66, 336), (58, 350), (64, 362), (62, 366), (0, 366)], sz=.98); c.bone("bowl", "head", (0, 210, 0)); c.add(bowl, "#cfeeff", "bowl", "glass", e=9); c.add(tor((0, 363, 0), 62, 4.5, 1, (1, .98)), "#9fd8f2", "bowl", "gloss"); c.bone("water", "bowl", (0, 322, 0)); c.add(slab(0, 0, 76, 74, 318, 322, 2), "#4cc0f0", "water", "glass")
    for x, y, z, q in ((-58, 292, 40, 5), (-64, 276, 36, 3.5), (60, 300, 38, 4.5), (66, 282, 30, 3)): c.add(ell(x, y, z, q), "#eafaff", "water", "gloss", e=3)
    for n, s in (("R", -1), ("L", 1)):
        c.bone("ear1_" + n, "head", (s*84, 270, 6)); c.bone("ear2_" + n, "ear1_" + n, (s*106, 272, 2)); fn = [(84, 268), (108, 300), (128, 306), (124, 288), (132, 278), (122, 268), (126, 252), (112, 248), (100, 238), (88, 254)]
        c.add(poly([(s*x, y) for x, y in fn], 4, 4.5, smooth=True, r=3), "#f9a01f", ("near", ["ear1_" + n, "ear2_" + n], 12)); [c.add(cap((s*88, 268, 9), (s*x, y, 8), 2.4, 1.6), "#e57a10", ("near", ["ear1_" + n, "ear2_" + n], 12)) for x, y in ((120, 298), (124, 279), (118, 256))]
    c.add(tor((0, 204, 0), 62, 9, 1, (1, .95)), GO, B, "gloss"); body = lathe([(0, 70), (60, 72), (74, 88), (76, 120), (68, 165), (54, 196), (0, 206)], sz=.84); c.add(body, "#f4f4f4", B, "cloth"); v = body.grow(8); reg = lambda p: np.maximum.reduce([98 - p[:, 1], p[:, 1] - 202, -np.maximum(np.abs(p[:, 0]) - 6 - np.clip(p[:, 1] - 140, 0, 99)*.3, -p[:, 2])])
    c.add(v.on(reg, 4), BL, B, "cloth"); c.add(edge(v, reg, 3.4), GO, B, "cloth", e=6)
    for s in (-1, 1): z = c.zon(v, s*40, 122); c.add(box(s*42, 122, z, 18, 14, 5, 4).rot(s*24, (s*42, 122, z), 1), "#2f6bd6", B, "cloth"); c.add(box(s*42, 133, z + 2, 19, 5, 5, 3).rot(s*24, (s*42, 122, z), 1), "#1a4aa8", B, "cloth")
    c.add(ell(36, 170, c.zon(v, 36, 170), 12, 7, 3), "#f4fbff", B); c.add(poly([(46, 170), (56, 178), (56, 162)], c.zon(v, 48, 170) - 1, 3), "#f4fbff", B)
    bz = c.zon(v, 0, 158, sg=-1); c.add(ell(6, 158, bz, 24, 13, 4), "#dff1ff", B); c.add(poly([(-14, 158), (-32, 170), (-32, 146)], bz, 4), "#dff1ff", B); [c.line(v, [(-52, y), (52, y)], 2, "#58c6f2", B, "cloth", side=-1) for y in (120, 113)]
    c.add(tube([(-24, 200, 50), (-10, 180, 62), (0, 170, 66)], 2.2), "#e9c22d", B); c.add(tube([(24, 200, 50), (10, 180, 62), (0, 170, 66)], 2.2), "#e9c22d", B); c.bone("whistle", "spine", (0, 170, 66)); c.add(box(0, 160, 69, 8, 13, 5, 3), "#f6cf27", "whistle", "gloss")
    c.add(ell(0, 82, 0, 74, 26, 60), NA, "hips", "cloth")
    for n, s in (("R", -1), ("L", 1)): w = c.leg(n, s*36, 84, 26, (22, 19, 17), SK); c.add(tube([(s*36, 90, 0), (s*38, 54, 1)], (33, 32)), NA, w, "cloth"); c.shoe(n, s*42, 33, 48, 40, "#1f59c4", "#f6f6f6", "#f6f6f6", "#f6f6f6", 12); c.add(tor((s*39, 40, 0), 19, 6), "#f6f6f6", "foot_" + n, "cloth")
    c.arm("R", (-60, 176, 0), (-98, 138, 10), (-104, 126, 50), (22, 20, 16), SK, SK, 22, dirn=(0, .1, 1), thumb=(.6, 1, .2), sleeve=("#f6f6f6", .95, 5, "cloth", "#46b9ee")); c.arm("L", (60, 176, 0), (92, 132, 0), (100, 96, 12), (22, 20, 16), SK, SK, 22, sleeve=("#f6f6f6", .95, 5, "cloth", "#46b9ee"))
    c.add(tor((98, 108, 8), 17, 5).rot(12, (98, 108, 8), 2), "#1b1d24", "hand_L", "cloth"); c.add(disc((112, 110, 18), (.75, .1, .6), 13, 5), "#1b1d24", "hand_L", "gloss"); c.add(disc((115, 110, 21), (.75, .1, .6), 9, 4), "#38cdf4", "hand_L", "glow")
    c.bone("prop", "hand_R", (-110, 140, 66)); bd = box(-114, 152, 80, 38, 54, 3.5, 3).rot(12, (-114, 152, 80)); c.add(bd, "#9a5222", "prop"); c.add(box(-114, 149, 84, 31, 44, 1.6, 1).rot(12, (-114, 152, 80)), "#fdfdfb", "prop", "cloth"); c.add(box(-114, 204, 84, 16, 7, 6, 3).rot(12, (-114, 152, 80)), "#9ea6b0", "prop", "metal")
    c.add(box(-114, 175, 86, 14, 7, 1.2, 1).rot(12, (-114, 152, 80)), "#3f9be6", "prop"); [(c.add(box(-134, 157 - i*17, 86, 5.5, 5.5, 1.4, 1).rot(12, (-114, 152, 80)), "#33b04a", "prop"), c.add(box(-108, 157 - i*17, 86, 15, 1.6, 1.2, 1).rot(12, (-114, 152, 80)), "#a7adb8", "prop")) for i in range(3)]

@who(380, 1.2)
def smoovi(c):
    LI, DP, CR, MI, GO = "#a478dc", "#43206e", "#f0cf8c", "#d8f0d8", "#dfa42c"; c.bone("hips", "root", (0, 60, 0)); c.bone("spine", "hips", (0, 130, 0)); c.bone("head", "spine", (0, 200, 0)); B = ("y", "hips", "spine", 60, 150); H = ("y", "spine", "head", 175, 225)
    egg = lathe([(0, 18), (62, 20), (96, 44), (108, 86), (102, 136), (88, 190), (80, 236), (68, 286), (42, 320), (0, 334)], sz=.9); c.add(egg.on(half(1, 196), .1).box((-120, 190, -120), (120, 340, 120)), LI, H, e=9); c.add(egg.on(half(1, 206, -1), .1).box((-120, 10, -120), (120, 212, 120)), LI, B, e=9); c.add(egg.grow(2).on(ell(0, 40, 90, 74, 44, 60), 3), "#ead9d6", B)
    c.eyes(egg, 34, 268, 22, "#5a22a0", LI, sink=.42); c.brows(egg, 37, 300, 16, 4.6, DP, -2, 7)
    for s in (-1, 1):
        for i, a in enumerate((20, 40, 62)): x, y = s*(34 + 20*np.cos(np.radians(a))), 268 + 20*np.sin(np.radians(a)); z = c.zon(egg, x, y) + 7; c.add(tube([(x, y, z), (x + s*8, y + 4, z + 2), (x + s*13, y + 11, z)], (2.8, 2.2, .8)), "#241036", "head", e=3)
        for i in range(3): c.add(tube([(s*(44 + k*30), 240 - i*9 + k*(9 - i*8), c.zon(egg, s*(44 + k*30), 240 - i*9 + k*(9 - i*8)) + 1) for k in (0, .5, 1)], (2, 2.4, 1)), "#f3e6d8", "head", e=3.6)
    mz = ell(0, 242, c.zon(egg, 0, 242) - 12, 34, 20, 20); c.add(mz, LI, "head"); c.add(ell(0, 252, c.zon(mz, 0, 250) + 2, 11, 8, 7), "#3a1f5a", "head", "gloss"); face = egg.u(mz, 10); c.smile(face, 0, 233, 40, 25, teeth=(34, 10), top=.42, tongue="#d9607a", dark="#40122e", lift=2)
    c.bone("hair0", "head", (0, 316, 0)); c.bone("hair1", "hair0", (44, 350, 10)); w = ("near", ["hair0", "hair1"], 18); hr = uni(tube([(-44, 296, 6), (-34, 338, 14), (10, 362, 20), (56, 346, 26), (86, 326, 26), (98, 342, 20)], (14, 25, 28, 24, 14, 4)), tube([(-20, 310, -30), (10, 344, -20), (60, 340, 4), (84, 324, 14)], (22, 26, 20, 7)), k=12); c.add(hr, "#4f2694", w, "gloss", e=6)
    c.add(tube([(-34, 338, 38), (6, 366, 44), (50, 354, 48), (80, 334, 40)], (3, 5, 5, 2)), MI, w, "gloss", e=4)
    v = egg.grow(7); op = lambda p: np.maximum(np.abs(p[:, 0]) - np.clip(p[:, 1] - 150, 0, 99)*.5, 5 - p[:, 2]); hem = lambda p: 62 + np.clip(24 - np.abs(np.abs(p[:, 0]) - 30), 0, 24)*-.5 + (p[:, 2] < 0)*8 - np.abs(p[:, 1]*0); arm_ = lambda p: 26 - np.hypot(p[:, 1] - 150, p[:, 2]*.7)
    slit = lambda p: np.abs(p[:, 0]) - (100 - p[:, 1])*.45; reg = lambda p: np.maximum.reduce([hem(p) - p[:, 1], p[:, 1] - 184, -op(p), -slit(p)]); c.add(v.on(reg, 4), DP, B, "cloth"); c.add(edge(v, reg, 3.2), MI, B, "cloth", e=6); c.buttons(v, [(0, 140), (0, 114)], 8, GO, B); c.buttons(v, [(-32, 132), (32, 132)], 8, GO, B, side=-1); c.line(v, [(-28, 132), (28, 132)], 5, "#331656", B, "cloth", side=-1)
    c.line(v, [(-66, 112), (-40, 108)], 3, MI, B, "cloth"); c.line(v, [(34, 108), (64, 114)], 3, MI, B, "cloth"); z = c.zon(v, 50, 118); c.add(poly([(40, 108), (60, 110), (56, 128), (48, 122), (44, 130)], z - 1, 4, r=1).rot(20, (50, 118, z), 1), "#f0dfa8", B, "cloth")
    for x, y, a in ((92, 78, 9), (98, 98, 7), (90, 58, 7), (-92, 78, 9), (-98, 98, 7)): c.add(ell(x*.98, y, 26, 8, a, 9), "#7b4fc0", B)
    for y, r, o in ((192, 14, 0), (178, 12, 5)): c.add(S(lambda p, y=y, r=r: np.hypot((np.hypot(p[:, 0]/90, p[:, 2]/81) - 1)*84, (p[:, 1] - y - p[:, 0]*.05)*.9) - r - 1.6*np.sin(np.arctan2(p[:, 0], p[:, 2])*9 + y), (-112, y - 24, -102), (112, y + 24, 102)), CR, B, "cloth", e=8)
    c.add(ell(-66, 176, 60, 19, 17, 15), CR, B, "cloth"); c.bone("scarf0", "spine", (-70, 172, 62)); c.bone("scarf1", "scarf0", (-88, 120, 66)); sw = ("near", ["scarf0", "scarf1"], 16); c.add(tube([(-68, 170, 62), (-84, 130, 70), (-104, 84, 62)], (12, 17, 21), flat=(2, .3)), CR, sw, "cloth"); c.add(tube([(-60, 168, 66), (-66, 130, 80), (-76, 96, 80)], (11, 14, 16), flat=(2, .3)), "#e3bd74", sw, "cloth"); c.add(tube([(-122, 100, 63), (-86, 90, 68)], 2.2), "#7b4fc0", "scarf1", "cloth")
    for n, s in (("R", -1), ("L", 1)): c.leg(n, s*48, 40, 14, 26, LI); c.foot(n, s*56, 42, 52, 26, "#9a6cd6", 22, 3, out=16); c.arm(n, (s*88, 162, 6), (s*92, 138, 48), (s*36, 152, 96), (24, 23, 19), LI, LI, 21, dirn=(-s*.8, .2, .3), thumb=(0, 1, .3), k=6)
    c.bone("prop", "hand_R", (0, 172, 108)); c.add(slab(0, 112, 55, 40, 178, 183), "#a9adb5", "prop", "metal"); c.add(S(lambda p: np.hypot((np.hypot(p[:, 0]/54, (p[:, 2] - 112)/39) - 1)*44, p[:, 1] - 184) - 3, (-60, 180, 66), (60, 188, 158)), "#c3c7ce", "prop", "metal"); c.add(slab(0, 112, 24, 21, 183, 192, 4), "#e2b05a", "prop", "cloth"); [c.add(ell(12*np.cos(i*1.26), 192, 112 + 10*np.sin(i*1.26), 2.4), "#a4702c", "prop", e=2.4) for i in range(5)]

@who(317, 1.0)
def smudja(c):
    WH, PK, YE, TE, BR = "#f3ece0", "#f02d6e", "#f8b024", "#14a893", "#c9a06c"; B = torso(c, 50, 90, (0, 128, 0)); head = ell(0, 196, 0, 95, 78, 82); c.add(head, WH, "head"); 
    drip = lambda p: (212 + 11*np.cos(np.arctan2(p[:, 0], p[:, 2])*7 + .6) + 7*np.cos(np.arctan2(p[:, 0], p[:, 2])*4 + 1)) - p[:, 1] + np.where(p[:, 2] > 0, 10, -12); c.add(head.grow(4.5).on(drip, 6), PK, "head", "gloss", e=6); ph = head.grow(4.5)
    c.add(head.grow(7).on(lambda p: np.hypot(p[:, 0], np.minimum(p[:, 2]*.62, 40)*1.0) - 24 - 4*np.cos(np.arctan2(p[:, 0], p[:, 2])*5) + (p[:, 1] < 236)*30, 4), YE, "head", "gloss", e=5)
    for n, s in (("R", -1), ("L", 1)): c.bone("ear1_" + n, "head", (s*48, 252, 0)); c.add(lathe([(0, 240), (28, 244), (29, 268), (20, 296), (0, 314)], sz=.72).rot(-s*8, (0, 250, 0)).mv(s*54), WH, "ear1_" + n)
    c.eyes(head, 38, 193, 25, "#0f8f8d", WH, sink=.42, rim=None); c.smile(head, 0, 160, 20, 18, top=.3); c.brows(head, 40, 226, 1, .4, WH) if False else None
    body = ell(0, 72, 0, 73, 58, 62); c.add(body, WH, B, e=9)
    for n, s in (("R", -1), ("L", 1)): c.leg(n, s*32, 36, 12, 20, WH); c.foot(n, s*36, 28, 36, 22, BR, 10)
    c.arm("R", (-58, 98, 4), (-86, 88, 22), (-82, 92, 54), (19, 18, 16), WH, WH, 19, dirn=(0, .3, 1), thumb=(.8, .5, .2), fingers=1); c.arm("L", (58, 98, 4), (84, 78, 26), (62, 80, 66), (19, 18, 16), WH, WH, 18, dirn=(-.7, 0, .6), thumb=(0, 1, .2), fingers=1)
    c.bone("prop", "hand_R", (-80, 96, 74)); c.add(cap((-70, 66, 76), (-92, 138, 80), 5.5), "#5a2c1a", "prop", "gloss"); c.add(cap((-92, 138, 80), (-97, 152, 81), 8), "#b8bcc4", "prop", "metal"); c.add(tube([(-97, 152, 81), (-101, 168, 82), (-107, 186, 83)], (9, 13, 1.5)), TE, "prop", "gloss")
    c.bone("prop2", "hand_L", (44, 80, 82)); pl = ell(44, 78, 86, 39, 27, 5).rot(8, (44, 78, 86)); c.add(pl, "#fbf7ee", "prop2", "gloss"); [c.add(ell(x, y, 91, 8.5, 7, 3.4), q, "prop2", "gloss", e=4) for x, y, q in ((20, 78, "#f2552c"), (32, 92, "#f8b324"), (52, 95, "#c9d92e"), (68, 84, "#5a4fd0"), (54, 66, "#2f9ee0"), (34, 64, "#5fc8e0"))]
    P = [(20, 34, -48), (60, 24, -72), (100, 34, -66), (112, 66, -56), (110, 84, -54)]; w = ("near", [c.bone("tail0", "hips", P[0]), c.bone("tail1", "tail0", P[1]), c.bone("tail2", "tail1", P[2]), c.bone("tail3", "tail2", P[3])], 14); c.add(tube(P, (17, 17, 16, 15, 14)), WH, w); c.add(lathe([(0, 82), (17, 82), (21, 90), (14, 110), (0, 132)], 0, 0).mv(110, 0, -54), TE, "tail3", "gloss")

@who(355, 1.15)
def steemo(c):
    SK, TU, WH, BK, TE = "#d99a86", "#4fb8a0", "#f4f1ec", "#33343a", "#3aa893"; B = torso(c, 95, 140, (0, 205, 2)); head = ell(0, 240, 2, 82, 48, 66).u(ell(0, 218, 8, 86, 34, 62), 18); c.add(head, SK, "head", "cloth")
    c.eyes(head, 32, 236, 21, "#3a2216", "#c98873", rest=.8, sink=.4, big=.68); c.brows(head, 34, 262, 15, 2.6, "#c07f6b", 0, 6); [c.line(head, [(s*12, 236), (s*32, 237), (s*52, 236)], 2.6, "#2a1a18", "lid_" + n, lift=6) for s, n in ()]
    c.grin(head, 0, 207, 17, 8, 2.6, "#4a221c"); c.bone("turban", "head", (0, 270, 0)); c.add(lathe([(0, 252), (80, 256), (86, 274), (76, 304), (48, 330), (0, 338)], z=-6, sz=.9), TU, "turban", "cloth", e=9)
    for P, q in (([(-84, 262, 20), (-40, 292, 62), (20, 318, 50), (56, 326, 6)], "#5cc6ae"), ([(84, 262, 20), (44, 284, 60), (-6, 306, 58), (-50, 322, 20)], TU), ([(-86, 258, -20), (-60, 300, -46), (0, 326, -44), (52, 320, -20)], "#5cc6ae"), ([(86, 260, -20), (56, 288, -56), (-10, 302, -66), (-66, 296, -40)], "#46ab94")): c.add(tube(P, (14, 21, 20, 12)), q, "turban", "cloth", e=8)
    c.add(tube([(-24, 330, 14), (10, 348, 16), (36, 336, 0), (14, 330, -24), (-20, 338, -14)], (12, 14, 14, 13, 9)), "#5cc6ae", "turban", "cloth", e=7)
    c.add(uni(ell(0, 186, 0, 84, 32, 66), ell(0, 152, 0, 97, 34, 76), ell(0, 122, 0, 103, 30, 80), k=9), SK, B, "cloth", e=8)
    tw = lathe([(0, 36), (92, 38), (100, 48), (106, 80), (106, 112), (100, 122), (0, 122)], sz=.8); c.add(tw, WH, B, "cloth", e=9); c.add(tor((0, 118, 0), 101, 7, 1, (1, .8)), "#fbf9f5", B, "cloth")
    for y, r in ((62, 3), (54, 1.8)): c.add(tw.grow(1.6).on(lambda p, y=y, r=r: np.abs(p[:, 1] - y) - r, .6), TE, B, "cloth", e=8)
    z = c.zon(tw, 62, 90); fl = box(60, 82, z, 26, 28, 4, 3).rot(26, (60, 82, z), 1); c.add(fl, "#fbf9f5", B, "cloth"); [c.add(leaf((58, 74, c.zon(fl, 58, 76)), (58 + 15*np.sin(a), 74 + 17*np.cos(a), c.zon(fl, 58, 80) - 7*np.sin(a)), 5, 1.8), TE, B, "cloth", e=4) for a in (-1.2, -.6, 0, .6, 1.2)]
    c.add(ell(88, 108, 46, 11), WH, B, "cloth"); [c.add(leaf((88, 106, 48), (88 + q, 74, 54), 9, 3), WH, B, "cloth") for q in (-6, 12)]
    for n, s in (("R", -1), ("L", 1)): c.leg(n, s*42, 60, 20, 24, SK, "cloth"); c.foot(n, s*46, 30, 40, 26, SK, 14, 4, out=6, mat="cloth"); c.add(slab(s*46, 14, 35, 50, 0, 7), "#26262b", "foot_" + n); c.add(S(lambda p, f=ell(s*46, 11, 14, 31, 21, 41): np.maximum(f.f(p) - 3, np.abs(p[:, 2] - 26) - 10), (s*46 - 36, 4, 14), (s*46 + 36, 38, 38)), "#fbf9f5", "foot_" + n, "cloth"); c.arm(n, (s*82, 184, 4), (s*112, 146, 28), (s*84, 126, 82), (28, 27, 20), SK, BK, 24, dirn=(-s*.6, .1, .5), thumb=(0, 1, .3), mat="cloth")
    c.bone("prop", "hand_R", (0, 128, 104)); c.add(slab(0, 106, 75, 40, 118, 127, 4), "#8a5226", "prop"); [c.add(cap((-50, 134 + (i == 2)*15 + 1, 96 + (i % 2)*20 + (i == 2)*10), (-22, 134 + (i == 2)*15 + 1, 96 + (i % 2)*20 + (i == 2)*10), 9), "#faf8f4", "prop", "cloth") for i in range(3)]
    c.add(lathe([(0, 127), (14, 127), (15, 131), (15, 158), (9, 166), (0, 166)], 0, 98, smooth=False), "#b7c044", "prop", "gloss"); c.add(cap((0, 164, 98), (0, 178, 98), 4), "#2a2a2c", "prop"); c.add(cap((0, 179, 98), (-12, 178, 104), 3.4), "#2a2a2c", "prop"); [c.add(ell(35, y, 98, r, 7, r*.8), q, "prop", "gloss") for y, r, q in ((132, 18, "#2f3033"), (144, 14, "#3c3d42"), (155, 10, "#2f3033"))]
    [c.add(ell(20 + 9*np.sin(i*1.257), 136 + 9*np.cos(i*1.257), 124, 6.5, 6.5, 3), "#fffdf6", "prop", e=3) for i in range(5)]; c.add(ell(20, 136, 126, 5, 5, 4), "#f6c62f", "prop", e=3)

@who(318, 1.0)
def swatcha(c):
    G, GD, CR = "#a3cf14", "#86b010", "#eef0b0"; B = torso(c, 40, 75, (0, 118, 0)); head = ell(0, 168, 4, 62, 50, 54).u(ell(0, 148, 14, 60, 30, 50), 14); c.add(head, G, "head"); c.bone("frill", "head", (0, 176, -20))
    COL = ("#2193e6", "#4a4fe0", "#8a3fd8", "#f0308f", "#f5682a", "#f78f1e", "#f6c51f", "#1da85a"); ORD = (0, 1, 2, 3, 4, None, 5, 3, 4, 6, 7)
    for i in range(11):
        if ORD[i] is None: continue
        a = i*2*np.pi/11; d = F(np.sin(a), np.cos(a), 0); s_ = F(np.cos(a), -np.sin(a), 0); o = F(0, 178, -22); b = c.bone("pet%d" % i, "frill", o + d*30)
        def f(p, d=d, s_=s_, o=o): q = p - o; u = q @ d; v = q @ s_; w = .5 + u*.272; g = np.stack([np.maximum(np.abs(v) - w + 8, 0), np.maximum(u - 122, 0)], 1); return np.maximum(np.linalg.norm(g, axis=1) - 8, np.maximum(20 - u, np.abs(q[:, 2]) - 10))*.95
        c.add(S(f, o - F(136, 136, 16), o + F(136, 136, 16)).box(np.minimum(o + d*18, o + d*134) - 44, np.maximum(o + d*18, o + d*134) + 44), COL[ORD[i]], b, "gloss", e=8)
    for n, s in (("R", -1), ("L", 1)): c.add(ell(s*46, 218, 26, 36, 36, 34), G, "head"); c.eye(ell(s*46, 218, 26, 36, 36, 34), s*47, 219, 29, "#7a1f9a", n, G, sink=.5, big=.6)
    c.grin(head, 0, 152, 32, 13, 3.4, "#2f3f08"); body = ell(0, 66, 0, 52, 54, 46); c.add(body, G, B); c.add(tube([(0, 100, 0), (0, 124, 2)], (36, 38)), G, B); c.add(body.grow(1.8).on(ell(0, 62, 46, 34, 46, 34), 3), CR, B)
    P = [(10, 34, -36), (46, 26, -58), (88, 34, -62), (106, 64, -58), (88, 90, -54), (64, 78, -52), (72, 60, -50)]; w = ("near", [c.bone("tail0", "hips", P[0]), c.bone("tail1", "tail0", P[2]), c.bone("tail2", "tail1", P[4])], 16); c.add(tube(P, (16, 16, 15, 13, 11, 9, 7), 6), G, w)
    for n, s in (("R", -1), ("L", 1)): c.leg(n, s*28, 38, 12, 19, G); c.foot(n, s*32, 27, 36, 24, G, 10, 3)
    c.arm("R", (-42, 94, 2), (-70, 74, 16), (-72, 84, 46), (14, 13, 12), G, G, 15, dirn=(0, .4, 1), thumb=(1, .3, .2)); c.arm("L", (42, 94, 2), (78, 70, 18), (76, 72, 48), (14, 13, 12), G, G, 15, dirn=(0, .2, 1), thumb=(-1, .3, .2))
    c.bone("prop", "hand_R", (-72, 90, 62)); c.add(cap((-60, 66, 66), (-92, 138, 72), 6.5, 5), "#23232a", "prop", "gloss"); c.add(cap((-60, 66, 66), (-56, 57, 65), 4, 1), "#e6e6ea", "prop"); c.add(cap((-85, 122, 70.6), (-86, 125, 71), 6.6), "#2fa8f0", "prop", "glow")
    c.bone("prop2", "hand_L", (72, 74, 64)); t = box(58, 82, 70, 39, 44, 6, 6).rot(-8, (58, 82, 70)); c.add(t, "#26262c", "prop2", "gloss"); c.decal(crop("Swatcha", 206, 212, 268, 274, 192), t, (28, 52, 88, 112), "prop2", lift=1.0, n=5)

@who(320, .95)
def tabomo(c):
    SK, BR, RE, WG, PU, GO = "#edc387", "#6b3f1f", "#dc1f4e", "#f8eccb", "#4b1f6e", "#dba53a"; c.bone("hips", "root", (0, 60, 0)); c.bone("spine", "hips", (0, 90, 0)); c.bone("head", "spine", (0, 128, 0)); B = ("y", "hips", "spine", 45, 95)
    head = ell(0, 188, 0, 80, 74, 74); c.add(head, SK, "head", e=9); c.eyes(head, 37, 196, 27, "#5a2494", SK, sink=.38); c.brows(head, 34, 240, 8, 3, "#8a5a2c", -2, 3); c.smile(head, 0, 158, 21, 18, top=.3)
    for s in (-1, 1): z = c.zon(head, s*37, 196) + 12; c.add(tor((s*37, 196, z), 35, 4.4, 2).rot(s*12, (s*37, 196, z), 1), "#33231c", "head", "gloss"); c.add(tube([(s*70, 198, z - 8), (s*80, 200, 20), (s*74, 200, -16)], 3), "#33231c", "head", "gloss")
    c.add(cap((-5, 200, 86), (5, 200, 86), 3.6), "#33231c", "head", "gloss")
    for n, s in (("R", -1), ("L", 1)):
        c.bone("ant_" + n, "head", (s*32, 254, 0)); c.bone("ant2_" + n, "ant_" + n, (s*48, 288, 0)); c.add(tube([(s*32, 250, 0), (s*38, 274, 0), (s*54, 296, 0), (s*74, 306, 2)], 4.4), BR, ("near", ["ant_" + n, "ant2_" + n], 12)); c.add(ell(s*80, 308, 2, 16, 13, 13), RE, "ant2_" + n, "gloss")
        for k, (ax, ay, tx, ty, wd) in enumerate(((24, 100, 158, 172, 42), (22, 82, 118, 46, 30))):
            b1 = c.bone("wing%d_%s" % (k + 1, n), "spine", (s*ax, ay, -26)); b2 = c.bone("wing%db_%s" % (k + 1, n), b1, (s*(ax*.5 + tx*.5), (ay + ty)/2, -30)); w = ("near", [b1, b2], 24); a = F(s*ax, ay, -26); t = F(s*tx, ty, -40 - k*0); d = (t - a); L_ = np.linalg.norm(d); d /= L_; u = np.cross(d, F(0, 0, 1)); u /= np.linalg.norm(u); nn = np.cross(d, u)
            def sh(p, g=0, a=a, d=d, u=u, nn=nn, L_=L_, wd=wd): q = p - a; x = q @ d/L_; y = q @ u; hw = wd*np.sqrt(np.clip(x*1.02 + .03, 0, 1)**.9*np.clip(1.02 - np.clip(x, 0, 1)**4.5, 0, 1)); return np.maximum((np.abs(y) - hw)*.8, np.abs(x - .5)*L_ - L_*.5) - g
            lo, hi = np.minimum(a, t) - wd - 6, np.maximum(a, t) + wd + 6; lo[2], hi[2] = min(a[2], t[2]) - 8, max(a[2], t[2]) + 8
            c.add(S(lambda p, sh=sh, nn=nn, a=a: np.maximum(sh(p), np.abs((p - a) @ nn) - 2.0), lo, hi), WG, w, "cloth", e=6); c.add(S(lambda p, sh=sh, nn=nn, a=a: np.hypot(sh(p), (p - a) @ nn) - 2.8, lo, hi), "#c98f45", w, e=6)
            for q in (-.42, 0, .42): c.add(tube([a + d*14, a + d*L_*.5 + u*wd*q*.8, a + d*L_*.84 + u*wd*q], (2.4, 2.2, 1)), "#dcb87c", w, e=4)
    body = lathe([(0, 36), (28, 40), (43, 62), (42, 90), (34, 112), (26, 126), (0, 130)], sz=.92); c.add(body, SK, B)
    c.bone("tail0", "hips", (0, 44, -8)); c.bone("tail1", "tail0", (0, 22, -10)); [c.add(poly([(s*2 - 9, 46), (s*2 + 9, 46), (s*8 + 10, 2), (s*8 + 0, 12), (s*8 - 10, 0)], -6 - s*4, 2.2, r=1), RE, ("near", ["tail0", "tail1"], 10), "cloth") for s in (-1, 1)]
    for n, s in (("R", -1), ("L", 1)): c.arm(n, (s*32, 108, 2), (s*52, 88, 24), (s*42, 86, 52), (14, 14, 13), SK, SK, 16, dirn=(-s*.5, 0, 1), thumb=(0, 1, .3), fingers=1)
    c.bone("prop", "hand_R", (0, 74, 62)); bk = box(0, 72, 66, 39, 43, 11, 4); c.add(box(0, 74, 66, 36, 43, 8, 2), "#f7f0dc", "prop", "cloth"); c.add(box(0, 72, 76, 39, 43, 3, 2), PU, "prop"); c.add(box(0, 72, 56, 39, 43, 3, 2), PU, "prop"); c.add(box(-37, 72, 66, 4, 43, 12, 3), PU, "prop"); [c.add(box(x, y, 77, 7, 7, 4, 2), GO, "prop", "metal") for x in (-33, 33) for y in (34, 110)]
    c.decal(crop("Tabomo", 164, 252, 216, 288, 128), box(0, 72, 76, 39, 43, 3, 2), (-24, 54, 24, 90), "prop", lift=.8, n=4)
