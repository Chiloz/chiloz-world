"""sg_body.py - head/neck, legs, tail, claws, eyes.  Everything is a lofted skin + scale displacement."""
import bpy, bmesh, math
from mathutils import Vector, Matrix
from sg_common import *

# (cx, cy, cz, half-width, r_up, r_down, superellipse n)   facing -Y, feet plane z = 0
HEAD_CTRL = [
    (0, -0.40, 0.270, 0.130, 0.110, 0.100, 2.2), (0, -0.56, 0.275, 0.105, 0.090, 0.085, 2.2),
    (0, -0.70, 0.290, 0.085, 0.078, 0.075, 2.2), (0, -0.78, 0.310, 0.082, 0.078, 0.072, 2.2),
    (0, -0.84, 0.330, 0.095, 0.085, 0.070, 2.4), (0, -0.90, 0.338, 0.108, 0.092, 0.068, 2.5),
    (0, -0.955, 0.335, 0.100, 0.084, 0.060, 2.5), (0, -1.00, 0.322, 0.082, 0.068, 0.052, 2.6),
    (0, -1.035, 0.308, 0.062, 0.055, 0.045, 2.7), (0, -1.060, 0.296, 0.042, 0.045, 0.037, 2.8),
    (0, -1.075, 0.286, 0.020, 0.030, 0.024, 3.0)]
FRONT_LEG = [
    (0.26, -0.36, 0.38, .100, .100, .090, 2.2), (0.32, -0.42, 0.28, .110, .110, .100, 2.2),
    (0.38, -0.47, 0.17, .115, .120, .105, 2.3), (0.43, -0.505, 0.09, .120, .125, .105, 2.4),
    (0.455, -0.525, 0.035, .130, .135, .110, 2.6), (0.46, -0.53, 0.0, .133, .138, .112, 3.0)]
HIND_LEG = [
    (0.24, 0.38, 0.27, .105, .105, .115, 2.2), (0.30, 0.41, 0.20, .112, .112, .122, 2.2),
    (0.34, 0.425, 0.10, .118, .118, .128, 2.4), (0.36, 0.43, 0.03, .124, .124, .134, 2.7),
    (0.36, 0.43, 0.0, .127, .127, .137, 3.0)]
TAIL = [(0, 0.52, 0.20, .050, .045, .040, 2.2), (0, 0.62, 0.175, .040, .036, .034, 2.2),
        (0, 0.70, 0.140, .026, .023, .022, 2.2), (0, 0.745, 0.120, .008, .010, .010, 2.2)]

def _bump(p, c, r): d = (p - Vector(c)).length; return math.exp(-(d / r) ** 2)

def head_disp(co, n):
    x, y, z = co.x, co.y, co.z; ax = abs(x); d = 0.0; dk = 0.0
    hw = smoothstep(-0.78, -0.86, y); cell = 0.034 + (0.018 - 0.034) * hw
    d1, d2 = worley(x / cell, y / cell * 0.9, z / cell, 3)
    d += 0.0017 * (smoothstep(0, 0.2, d2 - d1) - 1.0) + 0.0009 * (1.0 - min(1.0, (d1 / 0.6) ** 2))
    nf = smoothstep(-0.80, -0.76, y) * (1 - smoothstep(-0.52, -0.46, y))        # neck skin folds
    if nf > 0:
        w = (0.5 + 0.5 * math.cos(2 * math.pi * (y / 0.040 + 0.25 * math.sin(z * 30 + ax * 17)))) ** 3
        d -= 0.0040 * nf * w; dk = 1.0 if nf * w > 0.6 else dk
    if ax > 0.012 and -1.07 < y < -0.88:                                      # mouth line
        zm = 0.288 + 0.020 * smoothstep(-1.06, -0.90, y); w = abs(z - zm)
        if w < 0.0045: d -= 0.0035 * (1 - (w / 0.0045) ** 2); dk = 1.0 if w < 0.0032 else dk
    sx = 1 if x >= 0 else -1
    e = _bump(co, (sx * 0.095, -0.945, 0.345), 0.036); d -= 0.004 * e                # eye socket
    d += 0.0045 * _bump(co, (sx * 0.088, -0.945, 0.390), 0.024)                       # brow ridge
    nn = _bump(co, (sx * 0.016, -1.057, 0.318), 0.008); d -= 0.007 * nn; dk = 1.0 if nn > 0.35 else dk
    return d, dk

def shingle(t, phi, rows, cols, amp):
    rt = t * rows; row = math.floor(rt); fy = rt - row
    cp = phi / (2 * math.pi) * cols + (0.5 if row % 2 else 0.0); fx = cp - math.floor(cp)
    sx = max(1 - (2 * fx - 1) ** 2, 0.0)
    return amp * (math.sqrt(sx) * (0.25 + 0.75 * fy ** 0.7) - 1.0)

def leg_disp_factory(cx, cy, ztop, front, seed):
    def fn(co, n):
        x, y, z = co.x - cx, co.y - cy, co.z; t = clamp((ztop - z) / ztop)
        cell = 0.034; d1, d2 = worley(x / cell, y / cell, z / (cell * 1.15), seed)
        d = 0.0026 * (smoothstep(0, 0.2, d2 - d1) - 1.0) + 0.0014 * (1.0 - min(1.0, (d1 / 0.6) ** 2)); dk = 0.0
        if front:
            fw = smoothstep(-0.15, 0.65, -n.y) * smoothstep(0.92, 0.7, t)
            d = d * (1 - fw) + shingle(t, math.atan2(y, x), 7, 10, 0.0042) * fw
        for tc, wd in ((0.30, 0.035), (0.62, 0.030)):                              # joint creases
            g = abs(t - tc) / wd
            if g < 1:
                w = 0.6 + 0.4 * math.cos(math.atan2(y, x) * 3 + 6 * t)
                d -= 0.0045 * (1 - g * g) * w; dk = 1.0 if g < 0.35 else dk
        return d, dk
    return fn

def tail_disp(co, n):
    d1, d2 = worley(co.x / 0.022, co.y / 0.022, co.z / 0.022, 9)
    return 0.002 * (smoothstep(0, 0.2, d2 - d1) - 1.0), 0.0

def claw(bm, base, dirv, length, width, droop, mat):
    rows = []
    for i in range(5):
        t = i / 4; c = Vector(base) + dirv * (length * t) + Vector((0, 0, -droop * t * t)); w = width * (1 - 0.86 * t ** 1.3)
        rows.append((c.x, c.y, c.z, w, w * 0.95, w * 0.70, 2.4))
    loft(bm, sample_path(rows, 12), segs=14, up=(0, 0, 1), cap_start=False, mat=mat)

def foot_claws(bm, cx, cy, fwd, n, dist, length, width, spread, mat):
    f = Vector((fwd[0], fwd[1], 0)).normalized()
    for i in range(n):
        a = math.radians((i - (n - 1) / 2) * spread); R = Matrix.Rotation(-a, 3, 'Z'); d = R @ f
        claw(bm, (cx + d.x * dist, cy + d.y * dist, 0.028), d, length, width, 0.012, mat)

def build(M, cols):
    c = cols['anatomy']; skin = [M["SG_Gold_Satin"], M["SG_Gold_Antique"], M["SG_Gold_Polished"]]; objs = []

    bm = bmesh.new(); loft(bm, sample_path(HEAD_CTRL, 150), segs=72, up=(0, 0, 1), cap_start=False)
    displace(bm, head_disp, dark_mat=1); objs.append(to_object(bm, "Tortoise_HeadNeck", c, skin)); log("head/neck done")

    claws_bm = bmesh.new()
    for name, ctrl, front in (("FrontLeg", FRONT_LEG, True), ("HindLeg", HIND_LEG, False)):
        for sx, side in ((1, "R"), (-1, "L")):
            rows = [(r[0] * sx, *r[1:]) for r in ctrl]
            bm = bmesh.new(); loft(bm, sample_path(rows, 90), segs=64, up=(0, -1, 0))
            ztop = ctrl[0][2]; fn = leg_disp_factory(rows[-1][0], rows[-1][1], ztop, front, 5 if sx > 0 else 6)
            displace(bm, fn, dark_mat=1); objs.append(to_object(bm, f"Tortoise_{name}_{side}", c, skin))
            fx, fy = rows[-1][0], rows[-1][1]
            if front: foot_claws(claws_bm, fx, fy, (sx * 0.18, -1), 5, 0.118, 0.034, 0.0175, 24, 0)
            else:     foot_claws(claws_bm, fx, fy, (-sx * 0.10, -1), 4, 0.122, 0.028, 0.0160, 24, 0)
    log("legs done")
    objs.append(to_object(claws_bm, "Tortoise_Claws", c, [M["SG_Gold_Polished"]]))

    bm = bmesh.new(); loft(bm, sample_path(TAIL, 40), segs=32, up=(0, 0, 1), cap_start=False)
    displace(bm, tail_disp); objs.append(to_object(bm, "Tortoise_Tail", c, skin))

    bm = bmesh.new()   # eyes: ball (satin) + pupil (antique) + lid ring (polished)
    for sx in (1, -1):
        E = Vector((sx * 0.094, -0.945, 0.347)); g = Vector((sx * 1.0, -0.30, 0.10)).normalized()
        rot = g.to_track_quat('Z', 'Y').to_matrix().to_4x4()
        uv_sphere(bm, E, 0.0225, u=28, v=18, mat=0)
        uv_sphere(bm, E + g * 0.0155, 0.0115, scale=(1, 1, 0.45), rot=rot, u=20, v=12, mat=1)
        torus(bm, E + g * 0.003, 0.0238, 0.0058, rot=rot, u=36, v=10, mat=2)
    objs.append(to_object(bm, "Tortoise_Eyes", c, skin))
    for o in objs: translate_mesh(o, (0, BODY_Y_SHIFT, PED_TOP))
    return objs
