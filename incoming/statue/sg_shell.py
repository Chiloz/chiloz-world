"""sg_shell.py - carapace: scute plates (Voronoi layout), core, plastron, rim beads."""
import bpy, bmesh, math
from mathutils import Vector
from sg_common import *

WEDGE = 0.0016          # half-width of the engraved star lines at the scute border
RIM_R = 0.998

def ell(t, R=1.0):      # point on the shell outline; t=0 is the front (-Y), counter-clockwise
    return (SHELL_B * R * math.sin(t), -SHELL_A * R * math.cos(t))

def _rnorm(x, y): return math.hypot(x / SHELL_B, y / SHELL_A)

def dome_h(x, y):
    v = y / SHELL_A; r = min(_rnorm(x, y), 1.0)
    return SHELL_Z0 + RIM_H + SHELL_DOME * (1.0 + 0.07 * v) * (1.0 - r ** SHELL_P)

def belly_h(x, y):
    r = min(_rnorm(x, y), 1.0)
    return SHELL_Z0 - 0.03 + 0.045 * (1.0 - r * r)

# ───────────────────────── 2D layout helpers ─────────────────────────
def _clip(poly, a, b):
    out = []; n = len(poly)
    for i in range(n):
        p, q = poly[i], poly[(i + 1) % n]
        fp = a[0] * p[0] + a[1] * p[1] - b; fq = a[0] * q[0] + a[1] * q[1] - b
        if fp <= 0: out.append(p)
        if (fp < 0 < fq) or (fq < 0 < fp):
            t = fp / (fp - fq); out.append((p[0] + t * (q[0] - p[0]), p[1] + t * (q[1] - p[1])))
    return out

def _dedupe(poly, tol=1e-5):
    out = []
    for p in poly:
        if not out or math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) > tol: out.append(p)
    if len(out) > 1 and math.hypot(out[0][0] - out[-1][0], out[0][1] - out[-1][1]) <= tol: out.pop()
    return out

def voronoi_cells(seeds, outline, g):
    cells = []
    for i, (sx, sy) in enumerate(seeds):
        poly = outline
        for j, (tx, ty) in enumerate(seeds):
            if i == j: continue
            ax, ay = tx - sx, ty - sy; L = math.hypot(ax, ay); ax /= L; ay /= L
            poly = _clip(poly, (ax, ay), ax * (sx + tx) / 2 + ay * (sy + ty) / 2 - g)
            if len(poly) < 3: break
        cells.append(_dedupe(poly))
    return cells

def _corner_flags(poly, min_turn=22.0):
    n = len(poly); fl = []
    for i in range(n):
        a, b, c = poly[i - 1], poly[i], poly[(i + 1) % n]
        a1 = math.atan2(b[1] - a[1], b[0] - a[0]); a2 = math.atan2(c[1] - b[1], c[0] - b[0])
        d = abs((a2 - a1 + math.pi) % (2 * math.pi) - math.pi)
        fl.append(math.degrees(d) > min_turn)
    return fl

def _centroid(poly):
    A = cx = cy = 0.0
    for i in range(len(poly)):
        x0, y0 = poly[i]; x1, y1 = poly[(i + 1) % len(poly)]; k = x0 * y1 - x1 * y0
        A += k; cx += (x0 + x1) * k; cy += (y0 + y1) * k
    A *= 0.5
    return (cx / (6 * A), cy / (6 * A)) if abs(A) > 1e-12 else poly[0]

def _ellipse_poly(a, b, n=144, t0=0.0):
    return [(a * math.sin(t0 + 2 * math.pi * k / n), -b * math.cos(t0 + 2 * math.pi * k / n)) for k in range(n)]

def interior_layout():
    seeds = [(0.0, -0.34 + 0.17 * i, 'V') for i in range(5)]
    for k in range(4):
        y = -0.255 + 0.17 * k
        seeds += [(0.235, y, 'P'), (-0.235, y, 'P')]
    return seeds

def marginal_cells(n=24, r_in=0.811):
    cells = []; seg = 2 * math.pi / n
    for k in range(n):
        tc = k * seg; t0, t1 = tc - seg / 2, tc + seg / 2
        rw = lambda t, R: R * math.hypot(SHELL_B * math.sin(t), SHELL_A * math.cos(t))
        do0, do1 = GROOVE / rw(t0, 1.0), GROOVE / rw(t1, 1.0)
        di0, di1 = GROOVE / rw(t0, r_in), GROOVE / rw(t1, r_in)
        poly = []; cor = []
        steps = 7
        for s in range(steps + 1):                       # outer arc, ccw
            t = (t0 + do0) + ((t1 - do1) - (t0 + do0)) * s / steps
            poly.append(ell(t, 1.0)); cor.append(s in (0, steps))
        for s in range(steps + 1):                       # inner arc, back
            t = (t1 - di1) + ((t0 + di0) - (t1 - di1)) * s / steps
            poly.append(ell(t, r_in)); cor.append(s in (0, steps))
        cells.append((poly, cor))
    return cells

# ───────────────────────── plate mesher ─────────────────────────
def make_plate(bm, poly, corners, hfn, sg, mats, cfg, bottom_fn=None, areole=True):
    """One scute: concentric rings that follow its outline (so growth rings are exact), pillowed,
    with engraved border line + radiating star lines, closed by a side wall."""
    top_i, dark_i = mats; star = cfg['star']; n = len(poly)
    pts, isc = [], []
    for i in range(n):
        p0, p1 = poly[i], poly[(i + 1) % n]
        dx, dy = p1[0] - p0[0], p1[1] - p0[1]; L = math.hypot(dx, dy); ux, uy = dx / L, dy / L
        c0 = star and corners[i] and L > 4 * WEDGE; c1 = star and corners[(i + 1) % n] and L > 4 * WEDGE
        s0 = WEDGE if c0 else 0.0; e0 = WEDGE if c1 else 0.0
        pts.append(p0); isc.append(corners[i])
        a = (p0[0] + ux * s0, p0[1] + uy * s0); b = (p1[0] - ux * e0, p1[1] - uy * e0)
        if c0: pts.append(a); isc.append(False)
        k = max(1, math.ceil((L - s0 - e0) / 0.032))
        for j in range(1, k):
            pts.append((a[0] + (b[0] - a[0]) * j / k, a[1] + (b[1] - a[1]) * j / k)); isc.append(False)
        if c1: pts.append(b); isc.append(False)
    B = len(pts)
    line = set()
    if star:
        for j in range(B):
            if isc[j]: line.add(j); line.add((j - 1) % B)
    cx, cy = _centroid(poly)
    Rm = sum(math.hypot(p[0] - cx, p[1] - cy) for p in pts) / B
    if areole: cy += 0.10 * Rm
    N = int(max(8, min(28, Rm / 0.0042)))
    amp = clamp(cfg['amp_k'] * Rm, cfg['amp_min'], cfg['amp_max'])
    kf = max(2, round(0.10 * N))

    rows = []
    for k in range(N):
        s = 1.0 - k / N; t = 1.0 - s; row = []
        mask = smoothstep(0.12, 0.2, t) * (1 - smoothstep(0.78, 0.9, t))
        ridge = cfg['ridge'] * math.sin(2 * math.pi * t * Rm / cfg['period']) * mask
        for j, (bx, by) in enumerate(pts):
            x = cx + (bx - cx) * s; y = cy + (by - cy) * s
            z = cfg['base'] + amp * (1 - s ** 2.3) - 0.0028 * smoothstep(0.93, 1.0, s) + ridge
            if cfg['frame'] and k in (kf, kf + 1): z -= 0.0013
            if star and isc[j] and 0.10 <= t <= 0.94: z -= 0.0013
            row.append(bm.verts.new((x, y, hfn(x, y) + sg * z)))
        rows.append(row)
    ctr = bm.verts.new((cx, cy, hfn(cx, cy) + sg * (cfg['base'] + amp)))
    bots = []
    for j, (bx, by) in enumerate(pts):
        zb = bottom_fn(bx, by) if (bottom_fn and _rnorm(bx, by) > RIM_R) else hfn(bx, by) - sg * 0.010
        bots.append(bm.verts.new((bx, by, zb)))

    def face(vs, idx):
        f = bm.faces.new(vs[::-1] if sg < 0 else vs); f.material_index = idx
    for k in range(N - 1):
        tm = (k + 0.5) / N
        for j in range(B):
            j2 = (j + 1) % B; idx = top_i
            if cfg['frame'] and k == kf: idx = dark_i
            elif star and j in line and 0.10 < tm < 0.93: idx = dark_i
            face((rows[k][j], rows[k][j2], rows[k + 1][j2], rows[k + 1][j]), idx)
    for j in range(B):
        j2 = (j + 1) % B
        face((rows[N - 1][j], rows[N - 1][j2], ctr), top_i)
        face((rows[0][j], bots[j], bots[j2], rows[0][j2]), dark_i)

# ───────────────────────── core, beads ─────────────────────────
def build_core(bm, nr=44, nt=120):
    def ring(i, fn):
        r = 0.99 * i / nr
        return [bm.verts.new((SHELL_B * r * math.cos(2 * math.pi * j / nt), SHELL_A * r * math.sin(2 * math.pi * j / nt),
                              fn(SHELL_B * r * math.cos(2 * math.pi * j / nt), SHELL_A * r * math.sin(2 * math.pi * j / nt))))
                for j in range(nt)]
    top_fn = lambda x, y: dome_h(x, y) - 0.006
    bot_fn = lambda x, y: belly_h(x, y) + 0.006
    ct, cb = bm.verts.new((0, 0, top_fn(0, 0))), bm.verts.new((0, 0, bot_fn(0, 0)))
    tops = [ring(i, top_fn) for i in range(1, nr + 1)]; bots = [ring(i, bot_fn) for i in range(1, nr + 1)]
    fs = []
    for j in range(nt):
        j2 = (j + 1) % nt
        fs.append(bm.faces.new((ct, tops[0][j], tops[0][j2]))); fs.append(bm.faces.new((cb, bots[0][j2], bots[0][j])))
        fs.append(bm.faces.new((tops[-1][j], bots[-1][j], bots[-1][j2], tops[-1][j2])))
        for i in range(nr - 1):
            fs.append(bm.faces.new((tops[i][j], tops[i + 1][j], tops[i + 1][j2], tops[i][j2])))
            fs.append(bm.faces.new((bots[i][j], bots[i][j2], bots[i + 1][j2], bots[i + 1][j])))
    bmesh.ops.recalc_face_normals(bm, faces=fs)

def build_beads(bm, mat_big=0, per_seg=5, n=24):
    seg = 2 * math.pi / n
    for k in range(n):
        for s in range(per_seg):
            t = k * seg - seg / 2 + seg * s / per_seg; x, y = ell(t, 1.0)
            big = (s == 0)
            uv_sphere(bm, (x, y, dome_h(x, y) + 0.006), 0.0165 if big else 0.0105, u=14, v=9, mat=mat_big)

# ───────────────────────── entry ─────────────────────────
def build(M, cols):
    c = cols['carapace']; bm = bmesh.new(); counts = {}
    CFG = dict(base=0.010, amp_k=0.16, amp_min=0.008, amp_max=0.022, ridge=0.0018, period=0.018, star=True, frame=True)
    e_in = 0.80 - 0.0105
    cells = voronoi_cells([(x, y) for x, y, _ in interior_layout()], _ellipse_poly(SHELL_B * e_in, SHELL_A * e_in), GROOVE)
    for (x, y, cls), poly in zip(interior_layout(), cells):
        if len(poly) < 3: continue
        make_plate(bm, poly, _corner_flags(poly), dome_h, +1, (0 if cls == 'V' else 2, 3), CFG,
                   bottom_fn=belly_h)
    for poly, cor in marginal_cells():
        make_plate(bm, poly, cor, dome_h, +1, (1, 3), CFG, bottom_fn=belly_h, areole=False)
    mats = [M["SG_Gold_Polished"], M["SG_Gold_Warm"], M["SG_Gold_Satin"], M["SG_Gold_Antique"]]
    scutes = to_object(bm, "Carapace_Scutes", c, mats)

    bm = bmesh.new(); build_core(bm)
    core = to_object(bm, "Carapace_Core", c, [M["SG_Gold_Antique"]])

    # plastron (belly): 6 pairs of scutes facing down
    bm = bmesh.new(); PC = dict(CFG, base=0.008, amp_min=0.004, amp_max=0.010, ridge=0.0010, star=False)
    seeds = [(sx * 0.13, -0.38 + 0.15 * i) for i in range(6) for sx in (-1, 1)]
    pcells = voronoi_cells(seeds, _ellipse_poly(0.40, 0.46, 96), GROOVE)
    for poly in pcells:
        if len(poly) >= 3: make_plate(bm, poly, _corner_flags(poly), belly_h, -1, (0, 1), PC)
    plast = to_object(bm, "Plastron_Scutes", c, [M["SG_Gold_Satin"], M["SG_Gold_Antique"]])
    objs = [scutes, core, plast]
    if RIM_BEADS:
        bm = bmesh.new(); build_beads(bm)
        objs.append(to_object(bm, "Carapace_RimBeads", cols['decor'], [M["SG_Gold_Warm"]]))
    for o in objs: translate_mesh(o, (0, BODY_Y_SHIFT, PED_TOP))
    return objs
