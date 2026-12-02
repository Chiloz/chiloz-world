"""JOKACHI TOWER - interior environments (ground lobby, FLOOR_01..FLOOR_24, rooftop).
Every level is authored in its own local space: origin = plan centre (0,0) of the TOWER, Y=0 = top of that level's walking slab.
Place at (0, level_elevation, 0) to sit exactly inside the exterior tower, or anywhere else for a stand-alone/teleport environment."""
from common import *

STYLES = ['open_classic', 'hex_coffer', 'colonnade', 'executive']
ACCENT = {'open_classic': 'JT_Light_Blue', 'hex_coffer': 'JT_Light_Warm', 'colonnade': 'JT_Light_Cyan', 'executive': 'JT_Light_Warm',
          'sky_lounge': 'JT_Light_Blue', 'reception': 'JT_Light_Warm', 'roof': 'JT_Light_Blue'}

def style_of(n):
    if n == 0: return 'reception'
    if n == 25: return 'roof'
    if n == 24: return 'sky_lounge'
    if n in (16, 17, 18): return 'colonnade'
    return STYLES[(n - 1) % 4]

def level_id(n):  return 'JT-G' if n == 0 else ('JT-ROOF' if n == 25 else 'JT-F%02d' % n)
def level_file(n): return 'GROUND_FLOOR' if n == 0 else ('ROOFTOP' if n == 25 else 'FLOOR_%02d' % n)
def level_label(n): return 'GROUND' if n == 0 else ('ROOF' if n == 25 else 'FLOOR %02d' % n)

def rect(x0, x1, z0, z1): return [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]
ELEV_HOLE = rect(ELEV_IN['x0'], ELEV_IN['x1'], ELEV_IN['z0'], ELEV_IN['z1'])
STAIR_HOLE = rect(STAIR_IN['x0'], STAIR_IN['x1'], STAIR_IN['z0'], STAIR_ARRIVE_Z)

def core_boxes(top):
    """Solid core pieces as (name, x0,x1,z0,z1,y0,y1, mat). Front wall has the elevator + stair openings."""
    e, s = ELEV_DOOR, STAIR_DOOR
    ex0, ex1 = e['cx'] - e['w'] / 2, e['cx'] + e['w'] / 2
    sx0, sx1 = s['cx'] - s['w'] / 2, s['cx'] + s['w'] / 2
    y0 = -SLAB; zf0, zf1 = -1.4, -1.0
    M = 'JT_Core_Wall'
    return [('front_L', -4.0, ex0, zf0, zf1, y0, top, M), ('front_M', ex1, sx0, zf0, zf1, y0, top, M), ('front_R', sx1, 4.0, zf0, zf1, y0, top, M),
            ('elev_lintel', ex0, ex1, zf0, zf1, e['h'], top, M), ('elev_sill', ex0, ex1, zf0, zf1, y0, 0.0, 'JT_Titanium'),
            ('stair_lintel', sx0, sx1, zf0, zf1, s['h'], top, M), ('stair_sill', sx0, sx1, zf0, zf1, y0, 0.0, 'JT_Titanium'),
            ('left', -4.0, -3.6, -8.0, -1.4, y0, top, M), ('right', 3.6, 4.0, -8.0, -1.4, y0, top, M),
            ('back', -3.6, 3.6, -8.0, -7.6, y0, top, M), ('mass', -3.6, -0.2, -7.6, -4.8, y0, top, M), ('partition', -0.2, 0.2, -7.6, -1.4, y0, top, M)]

def stair_params(H):
    nfl = 2 if H <= 4.01 else 4
    risers = 12 if nfl == 2 else 10
    return nfl, risers, H / (nfl * risers), 0.31

def stair_flights(H):
    """List of flights: dict(x0,x1,z_start,z_end,y_b,y_t,dir,landing=(z0,z1,y)). Shared by visual + collision builders."""
    nfl, risers, r, tread = stair_params(H)
    run = (risers - 1) * tread; zs = STAIR_ARRIVE_Z; zn = zs - run
    out = []; y = 0.0
    for i in range(nfl):
        yt = y + risers * r
        if i % 2 == 0:
            f = dict(x0=STAIR_FLIGHT_A[0], x1=STAIR_FLIGHT_A[1], z_start=zs, z_end=zn, dir=-1, y_b=y, y_t=yt)
            f['landing'] = (STAIR_IN['z0'], zn, yt) if i < nfl - 1 or True else None
        else:
            f = dict(x0=STAIR_FLIGHT_B[0], x1=STAIR_FLIGHT_B[1], z_start=zn, z_end=zs, dir=1, y_b=y, y_t=yt)
            f['landing'] = (zs, STAIR_IN['z1'], yt) if i < nfl - 1 else None     # final south landing == next level's slab
        out.append(f); y = yt
    return out, r, tread, risers

def build_stairs(mb, H):
    flights, r, tread, risers = stair_flights(H)
    for f in flights:
        d = f['dir']; zst = f['z_start']; yb = f['y_b']
        top = [(zst, yb)]
        for k in range(1, risers + 1):
            zk = zst + d * (k - 1) * tread
            top.append((zk, yb + (k - 1) * r)); top.append((zk, yb + k * r))
            if k < risers: top.append((zk + d * tread, yb + k * r))
        zend = zst + d * (risers - 1) * tread
        T = 0.28
        prof = top + [(zend, yb + risers * r - T), (zst, yb - T)]
        # dedupe consecutive duplicates
        clean = [prof[0]]
        for p in prof[1:]:
            if abs(p[0] - clean[-1][0]) > 1e-6 or abs(p[1] - clean[-1][1]) > 1e-6: clean.append(p)
        mb.extrude_profile_x(clean, f['x0'], f['x1'], 'JT_Stone_Graphite', 'JT_Concrete')
        # handrail on the gap side
        xr = f['x1'] - 0.08 if d == -1 else f['x0'] + 0.08
        mb.bar((xr, yb + 0.95, zst), (xr, yb + risers * r + 0.95, zend), 0.05, 0.05, 'JT_Gold_Champagne')
        if f['landing']:
            z0, z1, yl = f['landing']
            zlo, zhi = min(z0, z1), max(z0, z1)
            mb.box(((STAIR_IN['x0'] + STAIR_IN['x1']) / 2, yl - 0.125, (zlo + zhi) / 2), (STAIR_IN['x1'] - STAIR_IN['x0'], 0.25, zhi - zlo), 'JT_Concrete',
                   mats={'py': 'JT_Stone_Graphite'})
    return flights

def ring_strip(mb, circ, r, width, y, mat, up=False):
    cx, cz, _ = circ
    o = poly((cx, cz, r + width / 2)); i = poly((cx, cz, r - width / 2))
    for k in range(SEG):
        k2 = (k + 1) % SEG
        mb.add([(o[k][0], y, o[k][1]), (o[k2][0], y, o[k2][1]), (i[k2][0], y, i[k2][1]), (i[k][0], y, i[k][1])], mat, want=(0, 1 if up else -1, 0))

def core_clear(circ):
    cx, cz, _ = circ
    return max(math.hypot(x - cx, z - cz) for x in (CORE['x0'], CORE['x1']) for z in (CORE['z0'], CORE['z1'])) + 1.8

def hex_uv(p): return (p[0] / 1.35, p[2] / 0.78)
def stone_uv(p): return (p[0] / 2.4, p[2] / 2.4)

def instance(obj, name, loc, coll, rot=0.0):
    o = bpy.data.objects.new(name, obj.data); coll.objects.link(o)
    o.location = conv(loc); o.rotation_euler = (0, 0, rot)
    return o

def build_level(n, coll):
    """Builds level n into collection `coll`. Returns (objects, meta)."""
    objs = []
    circ = plate(n)
    cx, cz, R = circ
    style = style_of(n)
    accent = ACCENT[style]
    H = clear_height(n) if n < 25 else CLEAR
    floor_mat = 'JT_Stone_Graphite' if (style in ('reception', 'colonnade', 'roof', 'sky_lounge')) else 'JT_Stone_Ivory'
    gR = R - 0.05
    nm = level_file(n)

    # ------------------------------------------------ structure (slab, ceiling, core, stairs, mullions, trims)
    S = MB(nm + '_Structure')
    outline = poly((cx, cz, R))
    holes = [ELEV_HOLE, STAIR_HOLE]
    S.prism(outline, -SLAB, 0.0, 'JT_Concrete', floor_mat, 'JT_Concrete', holes=holes, mat_hole='JT_Concrete', top_uvfn=stone_uv)
    ceil_mat = 'JT_Ceiling_Hex' if style in ('hex_coffer', 'reception') else 'JT_Ceiling_White'
    if n <= 24:
        S.poly_face(poly((cx, cz, gR)), H, False, ceil_mat, holes=holes, uvfn=hex_uv if ceil_mat == 'JT_Ceiling_Hex' else None)
    # perimeter plinth + soffit (finished boundary walls) and mullions
    gp = poly((cx, cz, gR))
    if n <= 24:
        S.wall_ring(gp, 0.0, 0.35, 'JT_Titanium_Dark', out=False, seg_skip=(31,) if n == 0 else ())
        S.wall_ring(gp, H - 0.40, H, 'JT_Wall_Pearl', out=False)
        S.wall_ring(gp, H - 0.42, H - 0.40, 'JT_Gold_Champagne', out=False)
    for k in range(SEG):
        th = PHASE + 2 * math.pi * k / SEG
        c = polar(th, gR - 0.17, H / 2, cx, cz)
        if n <= 24: S.box(c, (0.18, H, 0.30), 'JT_Titanium', rot=th)

    # core walls
    top = H if n <= 24 else CLEAR
    for (nme, x0, x1, z0, z1, y0, y1, m) in core_boxes(top):
        S.box(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), m)
    # door frames (gold) on core front face
    e, s = ELEV_DOOR, STAIR_DOOR
    zf = -1.0 + 0.04
    for (door, nmx) in ((e, 'e'), (s, 's')):
        x0, x1 = door['cx'] - door['w'] / 2, door['cx'] + door['w'] / 2
        S.box((x0 - 0.06, door['h'] / 2, zf), (0.12, door['h'], 0.1), 'JT_Gold_Champagne')
        S.box((x1 + 0.06, door['h'] / 2, zf), (0.12, door['h'], 0.1), 'JT_Gold_Champagne')
        S.box((door['cx'], door['h'] + 0.06, zf), (door['w'] + 0.24, 0.12, 0.1), 'JT_Gold_Champagne')
    # stairs (flights + landings + shaft)
    if n <= 24:
        build_stairs(S, GROUND_H if n == 0 else FLOOR_H)

    # elevator-lobby inlay (graphite stone + gold border) in front of the core
    lob = rect(-4.6, 4.6, -1.0, 3.2)
    S.poly_face(lob, 0.006, True, 'JT_Stone_Graphite', uvfn=stone_uv)
    for (a, b, c, d) in ((-4.7, -4.6, -1.0, 3.3), (4.6, 4.7, -1.0, 3.3), (-4.7, 4.7, 3.2, 3.3)):
        S.poly_face(rect(a, b, c, d), 0.009, True, 'JT_Gold_Champagne')

    # ------------------------------------------------ lighting-ready ceiling strips (emissive)
    L = MB(nm + '_Lighting')
    rmin = core_clear(circ)
    if n <= 24:
        yl = H - 0.012
        ring_r = []
        if style in ('open_classic', 'sky_lounge', 'colonnade', 'reception'):
            r = gR - 2.2
            while r > rmin + 0.5 and len(ring_r) < 3:
                ring_r.append(r); r -= 4.0
        if style == 'executive': ring_r = [gR - 1.2, gR - 3.6]
        for r in ring_r:
            if r > rmin: ring_strip(L, circ, r, 0.16, yl, accent)
        if style in ('hex_coffer', 'colonnade'):
            for k in range(8):
                th = k * math.pi / 4 + math.pi / 8
                r0, r1 = rmin, gR - 2.0
                if r1 - r0 < 2: continue
                p0, p1 = polar(th, r0, yl, cx, cz), polar(th, r1, yl, cx, cz)
                w = 0.07; nx, nz = math.cos(th), -math.sin(th)
                L.add([(p0[0] - nx * w, yl, p0[2] - nz * w), (p1[0] - nx * w, yl, p1[2] - nz * w), (p1[0] + nx * w, yl, p1[2] + nz * w), (p0[0] + nx * w, yl, p0[2] + nz * w)], accent, want=(0, -1, 0))
        # perimeter cove glow just under the soffit
        ring_strip(L, circ, gR - 0.5, 0.10, H - 0.43, accent)

    # ------------------------------------------------ floor inlays (architectural identity - NOT furniture)
    if n <= 24 and n != 0:
        r_in = 0.70 * gR
        if r_in > rmin + 0.5: ring_strip(S, circ, r_in, 0.14, 0.008, 'JT_Gold_Champagne', up=True)
        if style == 'executive':
            c0 = (0.0, 0.008, 8.0)
            d = 3.2
            S.add([(c0[0], c0[1], c0[2] - d), (c0[0] + d, c0[1], c0[2]), (c0[0], c0[1], c0[2] + d), (c0[0] - d, c0[1], c0[2])], 'JT_Stone_Graphite', want=(0, 1, 0), uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
            d2 = 3.2
            for i in range(4):
                a = (c0[0] + [0, d2, 0, -d2][i], c0[1] + 0.002, c0[2] + [-d2, 0, d2, 0][i]); b = (c0[0] + [d2, 0, -d2, 0][i], c0[1] + 0.002, c0[2] + [0, d2, 0, -d2][i])
                mx, mz = (a[0] + b[0]) / 2, (a[2] + b[2]) / 2
                S.bar((a[0], 0.012, a[2]), (b[0], 0.012, b[2]), 0.12, 0.012, 'JT_Gold_Champagne', up=(0, 1, 0))
        if style == 'hex_coffer':
            # hex accent panels on the core's front face (textured screens)
            for (x0, x1) in ((-3.9, -2.95), (-0.80, 1.15), (2.7, 3.9)):
                if x1 - x0 < 0.5: continue
                S.add([(x0, 0.4, -0.995), (x1, 0.4, -0.995), (x1, 2.3, -0.995), (x0, 2.3, -0.995)], 'JT_Hex_Screen', want=(0, 0, 1),
                      uvs=[(x0 / 1.35, 0.4 / 0.78), (x1 / 1.35, 0.4 / 0.78), (x1 / 1.35, 2.3 / 0.78), (x0 / 1.35, 2.3 / 0.78)])

    # ------------------------------------------------ glazing
    G = MB(nm + '_Glazing')
    if n == 0:
        # front flat face = segment index 31 : entrance bay with doors
        G.wall_ring(gp, 0.0, GROUND_H - SLAB, 'JT_Glass_Interior', out=False, seg_skip=(31,))
        ap = gR * math.cos(math.pi / SEG); hw = gR * math.sin(math.pi / SEG)
        top = GROUND_H - SLAB
        for (x0, x1) in ((-hw, -2.2), (2.2, hw)):
            G.add([(x0, 0, ap), (x1, 0, ap), (x1, top, ap), (x0, top, ap)], 'JT_Glass_Interior', want=(0, 0, -1))
        G.add([(-2.2, 3.4, ap), (2.2, 3.4, ap), (2.2, top, ap), (-2.2, top, ap)], 'JT_Glass_Interior', want=(0, 0, -1))
        S.box((0, 3.45, ap - 0.1), (4.5, 0.1, 0.3), 'JT_Gold_Champagne')           # transom
        S.box((-2.25, 1.7, ap - 0.1), (0.12, 3.4, 0.3), 'JT_Gold_Champagne'); S.box((2.25, 1.7, ap - 0.1), (0.12, 3.4, 0.3), 'JT_Gold_Champagne')
    elif n <= 24:
        G.wall_ring(gp, 0.35, H - 0.42, 'JT_Glass_Interior', out=False)
    else:
        # roof: glass balustrade ring + titanium rail
        G.wall_ring(poly((cx, cz, R - 0.35)), 0.0, 1.1, 'JT_Glass_Interior', out=False)
        S.wall_ring(poly((cx, cz, R - 0.35)), 1.05, 1.15, 'JT_Gold_Champagne', out=False)
        S.wall_ring(poly((cx, cz, R - 0.30)), 0.0, 0.25, 'JT_Titanium', out=False)

    # ------------------------------------------------ columns (colonnade style, floor 0 grand columns)
    inst_objs = []
    col_positions = []
    if style == 'colonnade' or n == 0:
        cnt = 12
        rc = gR - 2.4 if n else 21.0
        colmesh = MB(nm + '_ColumnMesh')
        colmesh.frustum((0, 0, 0), 0.34, 0.30, H, 8, 'JT_Titanium', rot=math.pi / 8)
        colmesh.frustum((0, 0, 0), 0.42, 0.42, 0.25, 8, 'JT_Gold_Champagne', rot=math.pi / 8)
        colmesh.frustum((0, H - 0.25, 0), 0.40, 0.40, 0.25, 8, 'JT_Gold_Champagne', rot=math.pi / 8)
        proto = colmesh.build(coll, name=nm + '_Column'); objs.append(proto)
        th0 = math.pi / cnt
        for k in range(cnt):
            th = th0 + k * 2 * math.pi / cnt
            p = polar(th, rc, 0.0, cx, cz)
            if k == 0: proto.location = conv(p)
            else: objs.append(instance(proto, nm + '_Column.%02d' % k, p, coll))
            col_positions.append((p[0], p[2]))

    # ------------------------------------------------ ground-floor reception (the only furnished level)
    if n == 0:
        # reception desk (three-piece, gold-capped) + hex logo wall
        zc = 11.0
        S.box((0, 0.55, zc), (5.6, 1.1, 1.1), 'JT_Titanium_Dark', mats={'py': 'JT_Stone_Ivory'})
        S.box((0, 1.12, zc), (5.8, 0.06, 1.2), 'JT_Gold_Champagne')
        for sgn in (-1, 1):
            S.box((sgn * 3.9, 0.55, zc - 1.0), (3.2, 1.1, 1.1), 'JT_Titanium_Dark', rot=sgn * 0.5, mats={'py': 'JT_Stone_Ivory'})
            S.box((sgn * 3.9, 1.12, zc - 1.0), (3.4, 0.06, 1.2), 'JT_Gold_Champagne', rot=sgn * 0.5)
        zw = 6.0
        S.box((0, 2.9, zw), (11.0, 5.8, 0.4), 'JT_Titanium_Dark')
        S.add([(-5.2, 0.4, zw + 0.21), (5.2, 0.4, zw + 0.21), (5.2, 5.4, zw + 0.21), (-5.2, 5.4, zw + 0.21)], 'JT_Hex_Screen', want=(0, 0, 1),
              uvs=[(-5.2 / 1.35, 0.4 / 0.78), (5.2 / 1.35, 0.4 / 0.78), (5.2 / 1.35, 5.4 / 0.78), (-5.2 / 1.35, 5.4 / 0.78)])
        S.box((0, 0.2, zw + 0.1), (11.4, 0.4, 0.7), 'JT_Gold_Champagne'); S.box((0, 5.9, zw), (11.4, 0.2, 0.6), 'JT_Gold_Champagne')
        # ground floor gold inlay rings
        for r in (9.0, 14.0, 19.5):
            if r > rmin: ring_strip(S, circ, r, 0.16, 0.008, 'JT_Gold_Champagne', up=True)
        for r in (12.0, 17.0, 22.5):
            ring_strip(L, circ, r, 0.18, GROUND_H - SLAB - 0.012, accent)
    # ------------------------------------------------ rooftop deck details
    if n == 25:
        for r in (4.5, 9.0):
            ring_strip(S, circ, r, 0.16, 0.008, 'JT_Gold_Champagne', up=True)
        # mast pedestal (the spire itself belongs to the exterior asset)
        S.frustum((0, 0, 0), 1.6, 1.3, 1.0, 16, 'JT_Titanium_Dark', 'JT_Gold_Champagne')
        # penthouse roof slab above the core
        S.box((0, CLEAR + 0.2, -4.5), (8.4, 0.4, 7.4), 'JT_Concrete')
        # lamp bollards
        bol = MB(nm + '_Bollard'); bol.box((0, 0.5, 0), (0.22, 1.0, 0.22), 'JT_Titanium_Dark'); bol.box((0, 1.05, 0), (0.26, 0.1, 0.26), 'JT_Light_Blue')
        bp = bol.build(coll, name=nm + '_Bollard'); objs.append(bp)
        for k in range(8):
            th = k * math.pi / 4 + math.pi / 8
            p = polar(th, R - 1.4, 0.0, cx, cz)
            if k == 0: bp.location = conv(p)
            else: objs.append(instance(bp, nm + '_Bollard.%02d' % k, p, coll))

    # ------------------------------------------------ doors as separate animatable nodes
    door_objs = []
    # elevator landing doors (two sliding leaves, origin at leaf centre)
    for sgn, nme in ((-1, 'L'), (1, 'R')):
        D = MB('ELEV_LANDING_DOOR_' + nme)
        D.box((0, 0, 0), (e['w'] / 2 - 0.01, e['h'], 0.07), 'JT_Titanium', mats={'pz': 'JT_Titanium', 'nz': 'JT_Titanium_Dark'})
        D.box((0, 0, 0.04), (0.04, e['h'] - 0.2, 0.01), 'JT_Gold_Champagne')
        o = D.build(coll, loc=(e['cx'] + sgn * e['w'] / 4, e['h'] / 2, -1.2), name=nm + '_ELEV_LANDING_DOOR_' + nme); door_objs.append(o)
    # stair door (hinged leaf: origin on the hinge edge)
    D = MB('STAIR_DOOR')
    D.box((s['w'] / 2, 0, 0), (s['w'] - 0.02, s['h'], 0.06), 'JT_Titanium_Dark')
    D.box((s['w'] - 0.2, 0, 0.035), (0.04, 0.3, 0.02), 'JT_Gold_Champagne')
    D.box((s['w'] / 2, s['h'] / 2 - 0.4, 0.035), (0.5, 0.18, 0.01), 'JT_Light_Cyan')            # EXIT plate
    door_objs.append(D.build(coll, loc=(s['cx'] - s['w'] / 2, s['h'] / 2, -1.2), name=nm + '_STAIR_DOOR'))
    if n == 0:
        for sgn, nme in ((-1, 'L'), (1, 'R')):                      # main entrance (hinged at jambs, origin at hinge edge)
            D = MB('ENTRANCE_DOOR_' + nme)
            D.box((-sgn * 1.05, 0, 0), (2.1, 3.3, 0.06), 'JT_Glass_Interior')
            D.box((-sgn * 1.05, 1.62, 0), (2.1, 0.08, 0.1), 'JT_Gold_Champagne'); D.box((-sgn * 1.05, -1.62, 0), (2.1, 0.08, 0.1), 'JT_Gold_Champagne')
            D.box((-sgn * 2.02, 0, 0), (0.08, 3.3, 0.1), 'JT_Gold_Champagne'); D.box((-sgn * 0.08, 0, 0), (0.08, 3.3, 0.1), 'JT_Gold_Champagne')
            D.box((-sgn * 0.3, 0, 0.09), (0.05, 1.2, 0.05), 'JT_Gold_Champagne')
            ap = gR * math.cos(math.pi / SEG)
            door_objs.append(D.build(coll, loc=(sgn * 2.2, 1.65, ap - 0.1), name=nm + '_ENTRANCE_DOOR_' + nme))
    # call button plate (interaction point)
    P = MB('ELEV_CALL_PANEL'); P.box((0, 0, 0), (0.18, 0.36, 0.03), 'JT_Titanium_Dark'); P.box((0, 0.08, 0.02), (0.07, 0.07, 0.015), accent); P.box((0, -0.08, 0.02), (0.07, 0.07, 0.015), 'JT_Light_White')
    door_objs.append(P.build(coll, loc=(-0.65, 1.1, -0.985), name=nm + '_ELEV_CALL_PANEL'))

    # ------------------------------------------------ signage (3-D extruded text, gold)
    sg = []
    if n <= 24 or n == 25:
        lbl = {0: 'GROUND', 25: 'ROOF'}.get(n, 'FLOOR %02d' % n)
        ytxt = (H - 0.55) if n else 5.4
        sg.append(text_mesh(coll, lbl, 0.46 if n else 0.8, 0.05, 'JT_Gold_Champagne', (0.0, min(ytxt, 3.1) if n else 4.4, -0.985), 0.0, name=nm + '_Sign_Level'))
        sg.append(text_mesh(coll, 'ELEVATOR', 0.14, 0.03, 'JT_Gold_Champagne', (e['cx'], e['h'] + 0.2, -0.985), 0.0, name=nm + '_Sign_Elevator'))
        sg.append(text_mesh(coll, 'STAIRS', 0.14, 0.03, 'JT_Gold_Champagne', (s['cx'], s['h'] + 0.18, -0.985), 0.0, name=nm + '_Sign_Stairs'))
        if n == 0:
            sg.append(text_mesh(coll, 'JOKACHI', 0.95, 0.06, 'JT_Gold_Champagne', (0.0, 4.4, zw + 0.27), 0.0, name=nm + '_Sign_Logo'))
            sg.append(text_mesh(coll, 'TOWER', 0.45, 0.05, 'JT_Gold_Champagne', (0.0, 3.35, zw + 0.27), 0.0, name=nm + '_Sign_Logo2'))

    for mb_, tag in ((S, 'Structure'), (G, 'Glazing'), (L, 'Lighting')):
        o = mb_.build(coll, name=nm + '_' + tag)
        if o: objs.append(o)
    objs += door_objs + sg
    A = 0.5 * SEG * R * R * math.sin(2 * math.pi / SEG)
    core_a = (CORE['x1'] - CORE['x0']) * (CORE['z1'] - CORE['z0'])
    ap = gR * math.cos(math.pi / SEG)
    meta = dict(id=level_id(n), number=n, label=level_label(n), glb='interiors/%s.glb' % nm, style=style,
                elevation_y=level(n), clear_height=round(H, 3), slab_thickness=SLAB,
                plate=dict(shape='regular_32_gon', centre_xz=[cx, cz], circumradius=R, apothem=round(R * math.cos(math.pi / SEG), 3), glass_line_circumradius=round(gR, 3),
                           x_range=[round(cx - R, 2), round(cx + R, 2)], z_range=[round(cz - R, 2), round(cz + R, 2)]),
                gross_area_m2=round(A, 1), open_area_m2=round(A - core_a, 1),
                column_count=len(col_positions), column_positions_xz=[[round(a, 3), round(b, 3)] for a, b in col_positions])
    return objs, meta
