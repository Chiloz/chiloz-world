"""JOKACHI TOWER - simplified collision meshes (exterior + per-level interior)."""
from common import *
from interior import *

def build_exterior_collision(coll):
    C = MB('EXTERIOR_COLLISION'); M = 'JT_Collision'
    for n in range(0, 25):
        circ = slab_circle(n + 1)
        R = circ[2] / math.cos(math.pi / 16) + 0.2
        y0 = level(n) if n else 0.0; y1 = level(n + 1) - SLAB if n < 24 else level(25)
        C.prism(poly((circ[0], circ[1], R), 16, math.pi / 16), y0, y1, M, M, M)
    ZF = plate(0)[2] * math.cos(math.pi / SEG) + 7.0
    ap = plate(0)[2] * math.cos(math.pi / SEG)
    C.box((0, 6.8, (ap - 0.3 + ZF) / 2), (16, 0.4, ZF - ap + 0.3), M)
    C.box((0, 8.9, ZF - 2.0), (12.4, 3.5, 0.6), M)
    for sg in (-1, 1):
        for x in (5.0, 8.0, 11.0): C.box((sg * x * 1.08, 3.3, ZF - 1.5), (0.8, 6.6, 1.1), M)
    yr = level(25)
    C.frustum((0, yr, 0), 1.6, 0.4, 25, 8, M)
    C.box((0, yr + 2.0, -4.5), (8.4, 4.0, 7.4), M)
    return [C.build(coll, name='EXTERIOR_COLLISION')]

def build_level_collision(n, coll):
    circ = plate(n); cx, cz, R = circ; gR = R - 0.05
    H = clear_height(n) if n < 25 else CLEAR
    nm = level_file(n) + '_COLLISION'
    M = 'JT_Collision'
    C = MB(nm)
    holes = [ELEV_HOLE, STAIR_HOLE]
    C.prism(poly((cx, cz, gR)), -SLAB, 0.0, M, M, M, holes=holes)                        # COL walkable floor
    if n <= 24: C.prism(poly((cx, cz, gR)), H, H + SLAB, M, M, M, holes=holes)               # ceiling
    gp = poly((cx, cz, gR)); top = H if n <= 24 else 1.4
    for i in range(SEG):
        if n == 0 and i == SEG - 1: continue
        th = PHASE + 2 * math.pi * (i + 0.5) / SEG
        a, b = gp[i], gp[(i + 1) % SEG]
        L = math.hypot(b[0] - a[0], b[1] - a[1]) + 0.1
        mid = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        off = 0.3
        C.box((mid[0] + math.sin(th) * off, (top - SLAB) / 2, mid[1] + math.cos(th) * off), (L, top + SLAB, 0.6), M, rot=th)
    if n == 0:
        ap = gR * math.cos(math.pi / SEG); hw = gR * math.sin(math.pi / SEG)
        for sg in (-1, 1): C.box((sg * (2.2 + hw) / 2, (H - SLAB) / 2, ap + 0.3), (hw - 2.2 + 0.1, H + SLAB, 0.6), M)
    for (nme, x0, x1, z0, z1, y0, y1, m) in core_boxes(H if n <= 24 else CLEAR):
        C.box(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), M)
    # door blockers (toggle off when a door is open)
    e, s = ELEV_DOOR, STAIR_DOOR
    C.box((e['cx'], e['h'] / 2, -1.2), (e['w'], e['h'], 0.1), M)
    C.box((s['cx'], s['h'] / 2, -1.2), (s['w'], s['h'], 0.1), M)
    if n <= 24:
        flights, r, tread, risers = stair_flights(GROUND_H if n == 0 else FLOOR_H)
        for f in flights:
            prof = [(f['z_start'], f['y_b']), (f['z_end'], f['y_t']), (f['z_end'], f['y_t'] - 0.3), (f['z_start'], f['y_b'] - 0.3)]
            C.extrude_profile_x(prof, f['x0'], f['x1'], M)
            if f['landing']:
                z0, z1, yl = f['landing']; zlo, zhi = min(z0, z1), max(z0, z1)
                C.box(((STAIR_IN['x0'] + STAIR_IN['x1']) / 2, yl - 0.125, (zlo + zhi) / 2), (STAIR_IN['x1'] - STAIR_IN['x0'], 0.25, zhi - zlo), M)
    if n == 0:
        zc = 11.0
        C.box((0, 0.6, zc), (5.8, 1.2, 1.2), M)
        for sg in (-1, 1): C.box((sg * 3.9, 0.6, zc - 1.0), (3.4, 1.2, 1.2), M, rot=sg * 0.5)
        C.box((0, 2.9, 6.0), (11.0, 5.8, 0.6), M)
    if n == 25:
        C.frustum((0, 0, 0), 1.6, 1.3, 1.0, 12, M)
        C.box((0, CLEAR + 0.2, -4.5), (8.4, 0.4, 7.4), M)
    objs = [C.build(coll, name=nm)]
    # columns
    cols = []
    if style_of(n) == 'colonnade' or n == 0:
        rc = gR - 2.4 if n else 21.0
        K = MB(nm + '_Columns')
        for k in range(12):
            th = math.pi / 12 + k * 2 * math.pi / 12
            p = polar(th, rc, 0.0, cx, cz); K.frustum(p, 0.45, 0.45, H, 8, M)
        objs.append(K.build(coll, name=nm + '_Columns'))
    return objs
