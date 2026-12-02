"""JOKACHI TOWER - exterior shell builder (detail 2 = full, 1 = LOD1, 0 = LOD2)."""
from common import *
from interior import level_file, ELEV_HOLE, STAIR_HOLE
import random

def env_reach(theta, y):
    n = 0
    for k in range(0, 26):
        if level(k) <= y: n = k
    circ = slab_circle(n + 1) if n < 25 else plate(25)
    return ray_reach(circ, theta)

def make_rib(mb_body, mb_gold, mb_neon, th0, dth, y0, y1, w, d, steps, detail):
    ys = [lerp(y0, y1, i / steps) for i in range(steps + 1)]
    ths = []
    for i in range(steps + 1):
        t = i / steps; ths.append(th0 + dth * (0.6 * smooth(t) + 0.4 * t))
    raw = [env_reach(ths[i], ys[i]) for i in range(steps + 1)]
    K = max(2, steps // 16)
    mx = [max(raw[max(0, i - K):i + K + 1]) for i in range(steps + 1)]
    bl = [sum(mx[max(0, i - K):i + K + 1]) / len(mx[max(0, i - K):i + K + 1]) for i in range(steps + 1)]
    rad = [max(bl[i], mx[i] - 0.0) + 0.5 + d / 2 for i in range(steps + 1)]
    cen = [polar(ths[i], rad[i], ys[i]) for i in range(steps + 1)]
    frames = []
    for i in range(steps + 1):
        a, b = cen[max(0, i - 1)], cen[min(steps, i + 1)]
        T = (Vector(b) - Vector(a)).normalized()
        Nr = Vector((math.sin(ths[i]), 0, math.cos(ths[i])))
        N = (Nr - T * Nr.dot(T)).normalized(); B = T.cross(N).normalized()
        frames.append((tuple(N), tuple(B)))
    sc = []
    for i in range(steps + 1):
        t = i / steps; k = 1.0 if t < 0.7 else lerp(1.0, 0.3, (t - 0.7) / 0.3)
        sc.append((d, w * k))
    sec = [(-0.5, -0.5), (-0.5, 0.5), (0.5, 0.3), (0.5, -0.3)]
    mb_body.sweep(cen, frames, sec, 'JT_Titanium_Dark', scales=sc)
    cen2 = [tuple(Vector(c) + Vector(f[0]) * (d / 2 + 0.03)) for c, f in zip(cen, frames)]
    sc2 = [(0.06, s[1] * 0.5) for s in sc]
    mb_gold.sweep(cen2, frames, sec, 'JT_Gold_Champagne', scales=sc2)
    if mb_neon is not None:
        for sg in (-1, 1):
            c3 = [tuple(Vector(c) + Vector(f[0]) * (d / 2 + 0.02) + Vector(f[1]) * (sg * s[1] * 0.42)) for c, f, s in zip(cen, frames, sc)]
            mb_neon.sweep(c3, frames, sec, 'JT_Neon_Blue', scales=[(0.05, 0.07)] * len(c3))
    return cen

def tube_ring(mb, y, r, size, mat, segs=32):
    cen = [polar(2 * math.pi * k / segs, r, y) for k in range(segs + 1)]
    fr = [((math.sin(2 * math.pi * k / segs), 0, math.cos(2 * math.pi * k / segs)), (0, 1, 0)) for k in range(segs + 1)]
    mb.sweep(cen, fr, [(-0.5, -0.5), (-0.5, 0.5), (0.5, 0.5), (0.5, -0.5)], mat, caps=False, scales=[(size, size)] * len(cen))

def tree(mb, p, rnd, kind):
    x, y, z = p
    if kind == 0:   # palm
        h = rnd.uniform(2.6, 4.0)
        mb.frustum((x, y, z), 0.16, 0.09, h, 6, 'JT_Trunk')
        for k in range(7):
            a = k * 2 * math.pi / 7 + rnd.uniform(-0.2, 0.2); L = rnd.uniform(1.6, 2.2)
            tx, tz = math.sin(a), math.cos(a); nx, nz = math.cos(a), -math.sin(a)
            base = (x, y + h, z)
            mid = (x + tx * L * 0.55, y + h + 0.45, z + tz * L * 0.55); tip = (x + tx * L, y + h - 0.5, z + tz * L)
            mb.add([base, (mid[0] + nx * 0.3, mid[1], mid[2] + nz * 0.3), tip, (mid[0] - nx * 0.3, mid[1], mid[2] - nz * 0.3)], 'JT_Foliage', want=(0, 1, 0))
    else:           # shrub
        mb.icosphere((x, y + 0.7, z), rnd.uniform(0.8, 1.2), 'JT_Foliage' if kind == 1 else 'JT_Foliage_Dark', squash=0.8, rot=rnd.uniform(0, 3))

def build_exterior(coll, detail=2, suffix=''):
    rnd = random.Random(7)
    ap = plate(0)[2] * math.cos(math.pi / SEG)
    segs = SEG if detail >= 1 else 16
    ph = math.pi / segs
    P = lambda c, grow=0.0: poly(c, segs, ph, grow)
    objs = []
    # ---------- shell: glass, mullions, slab bands, parapets
    SH = MB('EXT_Shell')
    GLASS_W = [0.25, 0.45, 0.2, 0.1]
    gold_floors = {1, 5, 7, 9, 16, 19, 22, 25}
    for n in range(0, 25):
        c = plate(n); L0 = level(n); H = clear_height(n)
        pts = P(c)
        if detail >= 1:
            skip = (segs - 1,) if n == 0 else ()
            SH.wall_ring(pts, L0, L0 + H, 'JT_Glass_Sapphire', out=True, atlas=(rnd, 4, GLASS_W), seg_skip=skip)
        else:
            SH.prism(pts, L0, L0 + H, 'JT_Glass_Sapphire', None, None)
        if detail == 2:
            for k in range(0, segs, 2):
                th = PHASE + 2 * math.pi * k / segs
                cc = polar(th, c[2] + 0.02, L0 + H / 2, c[0], c[1])
                SH.box(cc, (0.22, H, 0.36), 'JT_Titanium_Dark', rot=th)
    for n in range(1, 26):
        c = slab_circle(n); L0 = level(n)
        pts = P(c, 0.18)
        terrace = plate(n)[2] < c[2] - 0.5 or plate(n)[0] != c[0]
        m = 'JT_Gold_Champagne' if n in gold_floors else 'JT_Titanium'
        SH.prism(pts, L0 - SLAB, L0, m, 'JT_Stone_Graphite' if (terrace or n == 25) else None, 'JT_Titanium_Dark' if detail >= 1 else None, holes=[ELEV_HOLE, STAIR_HOLE] if detail == 2 else None, mat_hole='JT_Concrete', top_uvfn=lambda p: (p[0] / 2.4, p[2] / 2.4))
        if detail >= 1 and n in (1, 5, 7, 9, 16, 19, 22, 25):
            ring = P(c, 0.2); y = L0 - SLAB * 0.5
            SH.wall_ring(ring, y - 0.05, y + 0.05, 'JT_Neon_Warm' if n in (7, 16) else 'JT_Neon_Blue', out=True) if False else None
            lo = P(c, 0.19)
            SH.wall_ring(lo, L0 - 0.14, L0 - 0.08, 'JT_Neon_Warm' if n in (7, 16) else 'JT_Neon_Blue', out=True)
    # terrace parapets + greenery
    TR = MB('EXT_Terraces_Greenery')
    for n in (1, 5, 9, 19):
        c = slab_circle(n); L0 = level(n); pl = plate(n)
        if detail >= 1:
            TR.wall_ring(P(c, 0.1), L0, L0 + 1.0, 'JT_Glass_Interior', out=True)
            TR.wall_ring(P(c, 0.12), L0 + 1.0, L0 + 1.08, 'JT_Gold_Champagne', out=True)
        if detail == 2:
            cnt = 0; tries = 0
            while cnt < 16 and tries < 400:
                tries += 1
                a = rnd.uniform(0, 2 * math.pi); r = math.sqrt(rnd.random()) * (c[2] - 1.2)
                x, z = c[0] + r * math.sin(a), c[1] + r * math.cos(a)
                if math.hypot(x - pl[0], z - pl[1]) < pl[2] + 1.3: continue
                if n == 1 and abs(x) < 9 and z > ap - 5: continue     # keep the entrance approach clear
                tree(TR, (x, L0, z), rnd, rnd.choice([0, 0, 1, 2])); cnt += 1
    # ---------- hex screens
    HX = MB('EXT_HexScreens')
    def hexpanel(th_a, th_b, n0, n1):
        for n in range(n0, n1 + 1):
            c = plate(n); y0 = level(n); y1 = level(n) + clear_height(n) + SLAB
            R = c[2] + 0.42; spans = max(1, int(abs(th_b - th_a) / math.radians(9)))
            for i in range(spans):
                a0 = th_a + (th_b - th_a) * i / spans; a1 = th_a + (th_b - th_a) * (i + 1) / spans
                p0, p1 = polar(a0, R, y0, c[0], c[1]), polar(a1, R, y0, c[0], c[1])
                p2, p3 = polar(a1, R, y1, c[0], c[1]), polar(a0, R, y1, c[0], c[1])
                s0, s1 = R * a0, R * a1
                am = (a0 + a1) / 2
                HX.add([p0, p1, p2, p3], 'JT_Hex_Screen', want=(math.sin(am), 0, math.cos(am)), uvs=[(s0 / 1.35, y0 / 0.78), (s1 / 1.35, y0 / 0.78), (s1 / 1.35, y1 / 0.78), (s0 / 1.35, y1 / 0.78)])
                if i == 0 or i == spans - 1:
                    pass
    D = math.radians
    if detail >= 1:
        hexpanel(D(35), D(92), 9, 15); hexpanel(D(150), D(215), 5, 14); hexpanel(D(-78), D(-36), 1, 4); hexpanel(D(40), D(82), 19, 22)
        hexpanel(D(-52), D(-22), 0, 0); hexpanel(D(22), D(52), 0, 0)
        for (a, b, n0, n1) in ((D(35), D(92), 9, 15), (D(150), D(215), 5, 14), (D(-78), D(-36), 1, 4), (D(40), D(82), 19, 22)):
            for n in (n0, n1 + 1):                                      # gold frame lines top/bottom
                c = plate(min(n, 24)); y = level(n) - 0.05 if n > n1 else level(n) + 0.05
                tube = [polar(a + (b - a) * i / 8, c[2] + 0.45, y, c[0], c[1]) for i in range(9)]
                HX.sweep(tube, [((math.sin(a + (b - a) * i / 8), 0, math.cos(a + (b - a) * i / 8)), (0, 1, 0)) for i in range(9)], [(-.5, -.5), (-.5, .5), (.5, .5), (.5, -.5)], 'JT_Gold_Champagne', scales=[(0.12, 0.12)] * 9)
    # ---------- exoskeleton
    EX = MB('EXT_Exoskeleton_Titanium'); EG = MB('EXT_Exoskeleton_Gold'); EN = MB('EXT_Exoskeleton_Neon') if detail == 2 else None
    steps = {2: 64, 1: 28, 0: 12}[detail]
    ribs = [(D(-45), D(175), level(1), level(19) - 1, 3.4, 1.5), (D(55), D(-190), level(1), level(16) - 4, 3.4, 1.5), (D(135), D(175), level(1), level(19) + 1, 3.0, 1.4), (D(-125), D(-190), level(1), level(16) - 1, 3.0, 1.4)]
    for (a, d_, y0, y1, w, dp) in ribs: make_rib(EX, EG, EN, a, d_, y0, y1, w, dp, steps, detail)
    # cantilever buttresses
    for (n, ths, ybase) in ((16, (D(-78), D(-122)), level(12)), (7, (D(-84), D(-118)), level(3))):
        c = slab_circle(n)
        for th in ths:
            p0 = polar(th, plate(n - 1)[2] + 0.6, ybase)
            p1 = polar(th, ray_reach(c, th) - 3.0, level(n) - SLAB - 0.15)
            EX.bar(p0, p1, 1.5, 1.8, 'JT_Titanium_Dark')
            EG.bar(tuple(Vector(p0) + Vector((0, 0.9, 0))), tuple(Vector(p1) + Vector((0, 0.9, 0))), 0.25, 0.12, 'JT_Gold_Champagne') if detail >= 1 else None
    # ---------- podium entrance + branding
    PD = MB('EXT_Podium_Entrance')
    ap = (plate(0)[2]) * math.cos(math.pi / SEG)
    zc0 = ap - 0.3
    if detail >= 1:
        PD.add([(-2.2, 0, ap - 0.04), (2.2, 0, ap - 0.04), (2.2, 3.4, ap - 0.04), (-2.2, 3.4, ap - 0.04)], 'JT_Light_Warm', want=(0, 0, 1))
        PD.add([(-2.2, 3.4, ap - 0.04), (2.2, 3.4, ap - 0.04), (2.2, 6.6, ap - 0.04), (-2.2, 6.6, ap - 0.04)], 'JT_Glass_Sapphire', want=(0, 0, 1), uvs=[(0, 0), (.25, 0), (.25, 1), (0, 1)])
        for x in (-2.3, 2.3): PD.box((x, 1.7, ap + 0.08), (0.2, 3.4, 0.25), 'JT_Gold_Champagne')
        PD.box((0, 3.5, ap + 0.08), (4.8, 0.2, 0.25), 'JT_Gold_Champagne')
    ZF = ap + 7.0
    PD.box((0, 6.8, (zc0 + ZF) / 2), (16, 0.4, ZF - zc0), 'JT_Titanium_Dark', mats={'py': 'JT_Stone_Graphite'})
    PD.box((0, 6.8, ZF + 0.05), (16.2, 0.5, 0.12), 'JT_Gold_Champagne')
    if detail >= 1:
        PD.box((0, 6.52, ZF - 0.05), (15.6, 0.06, 0.06), 'JT_Neon_Blue')
    for sg in (-1, 1):
        for x in (5.0, 8.0, 11.0):
            xt = sg * x * 0.78 if x == 11 else sg * x * 0.9
            PD.bar((sg * x, 6.6, ZF - 1.5), (sg * x * 1.16, 0.0, ZF - 1.5), 0.7, 1.0, 'JT_Gold_Champagne', up=(0, 0, 1))
    PD.box((0, 8.9, (ZF - 2.0)), (12.4, 3.5, 0.5), 'JT_Black_Panel')
    for (cx_, cy_, sx_, sy_) in ((0, 10.7, 12.8, 0.14), (0, 7.1, 12.8, 0.14), (-6.3, 8.9, 0.14, 3.6), (6.3, 8.9, 0.14, 3.6)):
        PD.box((cx_, cy_, (ZF - 1.95)), (sx_, sy_, 0.6), 'JT_Gold_Champagne')
    for i, h in enumerate((1.3, 1.9, 1.5)):
        PD.box((-5.0 + i * 0.42, 8.2 + h / 2 + 0.2 - 0.0, (ZF - 1.72)), (0.3, h, 0.06), 'JT_Gold_Champagne')
    if detail == 2:
        objs.append(text_mesh(coll, 'JOKACHI', 1.25, 0.08, 'JT_Gold_Champagne', (0.9, 9.45, (ZF - 1.7)), 0.0, name='EXT_Sign_JOKACHI'))
        objs.append(text_mesh(coll, 'TOWER', 0.6, 0.08, 'JT_Gold_Champagne', (0.9, 8.15, (ZF - 1.7)), 0.0, name='EXT_Sign_TOWER'))
        objs.append(text_mesh(coll, '24-STOREY  AFRICAN FUTURISTIC TECHNOLOGY HEADQUARTERS', 0.2, 0.03, 'JT_Gold_Champagne', (0, 7.5, (ZF - 1.7)), 0.0, name='EXT_Sign_Tagline'))
    # ---------- crown
    CR = MB('EXT_Crown')
    yr = level(25); Rr = plate(25)[2]
    if detail >= 1:
        CR.wall_ring(P((0, 0, Rr - 0.35)), yr, yr + 1.1, 'JT_Glass_Interior', out=True)
        CR.wall_ring(P((0, 0, Rr - 0.33)), yr + 1.05, yr + 1.15, 'JT_Gold_Champagne', out=True)
    CR.box((0, yr + 2.0, -4.5), (8.4, 4.0, 7.4), 'JT_Titanium_Dark')
    rho = lambda t: (Rr + 0.3) - 3.2 * t ** 1.5
    for k in range(8):
        th = k * math.pi / 4 + math.pi / 8
        ts = [i / (10 if detail else 5) for i in range(11 if detail else 6)]
        cen = [polar(th, rho(t), yr + 17.5 * t) for t in ts]
        fr = []
        for i, t in enumerate(ts):
            a, b = cen[max(0, i - 1)], cen[min(len(ts) - 1, i + 1)]
            T = (Vector(b) - Vector(a)).normalized(); Nr = Vector((math.sin(th), 0, math.cos(th)))
            N = (Nr - T * Nr.dot(T)).normalized(); fr.append((tuple(N), tuple(T.cross(N).normalized())))
        CR.sweep(cen, fr, [(-0.5, -0.5), (-0.5, 0.5), (0.5, 0.3), (0.5, -0.3)], 'JT_Gold_Champagne', scales=[(0.7 * (1 - 0.5 * t), 3.4 * (1 - t) + 0.35) for t in ts])
    if detail >= 1:
        for yy in (yr + 5.5, yr + 10.5):
            t = (yy - yr) / 17.5
            tube_ring(CR, yy, rho(t) + 0.0, 0.5, 'JT_Titanium', 32)
            tube_ring(CR, yy, rho(t) - 0.3, 0.12, 'JT_Neon_Blue', 32)
        # diamond emblem (front)
        zf = rho(0.46) + 0.7; cy = yr + 8.0; d = 3.0
        pts = [(0, cy + d, zf), (d, cy, zf), (0, cy - d, zf), (-d, cy, zf)]
        for i in range(4): CR.bar(pts[i], pts[(i + 1) % 4], 0.38, 0.38, 'JT_Gold_Champagne')
        s = 2.4
        CR.add([(0, cy + s, zf - 0.05), (s, cy, zf - 0.05), (0, cy - s, zf - 0.05), (-s, cy, zf - 0.05)], 'JT_Neon_Blue', want=(0, 0, 1))
    CR.frustum((0, yr, 0), 1.6, 1.3, 1.0, 12 if detail else 6, 'JT_Titanium_Dark', 'JT_Gold_Champagne')
    CR.frustum((0, yr + 1.0, 0), 1.2, 0.35, 19.0, 8 if detail else 4, 'JT_Gold_Champagne')
    CR.frustum((0, yr + 20.0, 0), 0.35, 0.08, 5.0, 8 if detail else 4, 'JT_Neon_Blue')
    if detail == 2:
        for yy in (6.0, 11.0, 16.0): tube_ring(CR, yr + yy, 1.2 * (1 - (yy - 1) / 22), 0.3, 'JT_Gold_Champagne', 12) if False else None
    for mb_ in (SH, TR, HX, EX, EG, EN, PD, CR):
        if mb_ is None: continue
        o = mb_.build(coll, name=mb_.name + suffix)
        if o: objs.append(o)
    return objs
