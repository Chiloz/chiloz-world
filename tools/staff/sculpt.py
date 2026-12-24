"""JOKACHI TOWER staff sculptor (2026-12-24). Turns solids described in the PIXELS of Josaphat's/Airie's turnaround sheets
(1500 px wide; x right, y up from the ground, z towards the viewer) into one smooth, skinned GLB per character.
Every colour is a solid of its own, so edges are crisp without textures. Normals come from the solid, not the triangles,
which is why a few thousand triangles look round. Bones have no rest rotation: turning a bone turns it in model axes."""
import numpy as np, json, struct, io
from skimage.measure import marching_cubes
import meshoptimizer as mo
A = np.array
def F(*v): return np.array(v, float)

class S:
    """a solid: signed distance function + bounding box"""
    def __init__(s, f, lo, hi): s.f, s.lo, s.hi = f, np.array(lo, float), np.array(hi, float)
    def __call__(s, p): return s.f(p)
    def u(s, o, k=0.0): return S(lambda p: smin(s.f(p), o.f(p), k), np.minimum(s.lo, o.lo) - k*.3, np.maximum(s.hi, o.hi) + k*.3)
    def __or__(s, o): return s.u(o)
    def cut(s, o, k=1.5): return S(lambda p: -smin(-s.f(p), o.f(p), k), s.lo, s.hi)
    def __sub__(s, o): return s.cut(o)
    def on(s, r, k=1.5): return S(lambda p: -smin(-s.f(p), -(r.f if isinstance(r, S) else r)(p), k), *( (np.maximum(s.lo, r.lo), np.minimum(s.hi, r.hi)) if isinstance(r, S) else (s.lo, s.hi)))
    def grow(s, r): return S(lambda p: s.f(p) - r, s.lo - r, s.hi + r)
    def box(s, lo, hi): return S(s.f, np.maximum(s.lo, lo), np.minimum(s.hi, hi))
    def rot(s, deg, o, ax=2):
        c, n = np.cos(np.radians(deg)), np.sin(np.radians(deg)); i, j = [(1, 2), (2, 0), (0, 1)][ax]; o = np.array(o, float)
        def back(p):
            q = p - o; r = q.copy(); r[:, i] = c*q[:, i] + n*q[:, j]; r[:, j] = -n*q[:, i] + c*q[:, j]; return r + o
        cs = A([[x, y, z] for x in (s.lo[0], s.hi[0]) for y in (s.lo[1], s.hi[1]) for z in (s.lo[2], s.hi[2])]) - o
        r = cs.copy(); r[:, i] = c*cs[:, i] - n*cs[:, j]; r[:, j] = n*cs[:, i] + c*cs[:, j]; r += o
        return S(lambda p: s.f(back(p)), r.min(0), r.max(0))
    def mv(s, x, y=0, z=0): d = F(x, y, z); return S(lambda p: s.f(p - d), s.lo + d, s.hi + d)
    def flip(s): m = F(-1, 1, 1); return S(lambda p: s.f(p*m), F(-s.hi[0], s.lo[1], s.lo[2]), F(-s.lo[0], s.hi[1], s.hi[2]))

def smin(a, b, k):
    if k <= 0: return np.minimum(a, b)
    h = np.maximum(k - np.abs(a - b), 0)/k; return np.minimum(a, b) - h*h*k*.25
def uni(*ss, k=0.0):
    r = ss[0]
    for s in ss[1:]: r = r.u(s, k)
    return r
def ell(x, y, z, a, b=None, c=None):
    b = a if b is None else b; c = a if c is None else c; o, r = F(x, y, z), F(a, b, c)
    def f(p):
        q = (p - o); k0 = np.linalg.norm(q/r, axis=1); k1 = np.linalg.norm(q/(r*r), axis=1); return k0*(k0 - 1)/np.maximum(k1, 1e-6)
    return S(f, o - r, o + r)
def sup(x, y, z, a, b, c, n=4):
    """soft box (superellipsoid)"""
    o, r = F(x, y, z), F(a, b, c)
    def f(p): q = np.abs((p - o)/r) + 1e-6; k = (q**n).sum(1)**(1/n); g = np.linalg.norm((q/k[:, None])**(n - 1)/r, axis=1); return (k - 1)/np.maximum(g, 1e-6)
    return S(f, o - r, o + r)
def box(x, y, z, a, b, c, r=3):
    o, h = F(x, y, z), F(a, b, c); r = min(r, a, b, c)
    def f(p): q = np.abs(p - o) - (h - r); return np.linalg.norm(np.maximum(q, 0), axis=1) + np.minimum(q.max(1), 0) - r
    return S(f, o - h, o + h)
def cap(p, q, r1, r2=None):
    a, b = F(*p), F(*q); r2 = r1 if r2 is None else r2; d = b - a; L = max(d @ d, 1e-9)
    def f(x): t = np.clip((x - a) @ d/L, 0, 1); return np.linalg.norm(x - a - t[:, None]*d, axis=1) - (r1 + (r2 - r1)*t)
    m = max(r1, r2); return S(f, np.minimum(a, b) - m, np.maximum(a, b) + m)
def curve(pts, n=6):
    P = [F(*p) for p in pts]; P = [2*P[0] - P[1]] + P + [2*P[-1] - P[-2]]; out = []
    for i in range(1, len(P) - 2):
        for t in np.linspace(0, 1, n, endpoint=False):
            a, b, c, d = P[i-1:i+3]; out.append(.5*((2*b) + (c - a)*t + (2*a - 5*b + 4*c - d)*t*t + (3*b - a - 3*c + d)*t**3))
    return out + [P[-2]]
def tube(pts, r, n=5, k=0.0, flat=None):
    """r: one radius or one per point; flat=(axis, factor) squashes"""
    C = curve(pts, n); rs = np.full(len(C), r) if np.isscalar(r) else np.interp(np.linspace(0, 1, len(C)), np.linspace(0, 1, len(r)), r)
    C = np.array(C); a, d = C[:-1], C[1:] - C[:-1]; L = np.maximum((d*d).sum(1), 1e-9)
    def f(p):
        best = np.full(len(p), 1e9)
        for i in range(len(a)):
            q = p - a[i]; t = np.clip(q @ d[i]/L[i], 0, 1); e = q - t[:, None]*d[i]
            if flat: e[:, flat[0]] /= flat[1]
            best = np.minimum(best, np.linalg.norm(e, axis=1) - (rs[i] + (rs[i+1] - rs[i])*t))
        return best*(min(1, flat[1]) if flat else 1)
    m = np.max(rs)*(max(1, flat[1]) if flat else 1); return S(f, C.min(0) - m, C.max(0) + m)
def tor(c, R, r, ax=1, sq=(1, 1)):
    c = F(*c); i, j = [(1, 2), (0, 2), (0, 1)][ax]
    def f(p): q = p - c; return np.hypot(np.hypot(q[:, i]/sq[0], q[:, j]/sq[1]) - R, q[:, ax]) - r
    h = np.zeros(3); h[i], h[j], h[ax] = R*sq[0] + r*2, R*sq[1] + r*2, r; return S(f, c - h, c + h)
def lathe(prof, x=0, z=0, sz=1.0, smooth=True, sx=1.0):
    """turned solid from (radius, y) points, bottom to top; sz squashes the depth"""
    P = A(prof, float)
    if smooth: P = A([c[:2] for c in curve([(a, b, 0) for a, b in P], 7)]); P[:, 0] = np.maximum(P[:, 0], 0)
    V = np.vstack([[0, P[0, 1]], P, [0, P[-1, 1]]]); a, b = V, np.roll(V, -1, 0)
    def f(p):
        q = np.stack([np.hypot((p[:, 0] - x)/sx, (p[:, 2] - z)/sz), p[:, 1]], 1); d = np.full(len(q), 1e18); ins = np.zeros(len(q), bool)
        for i in range(len(a)):
            e = b[i] - a[i]; w = q - a[i]; t = np.clip((w @ e)/max(e @ e, 1e-9), 0, 1)
            if i < len(a) - 1: d = np.minimum(d, ((w - t[:, None]*e)**2).sum(1))
            y0, y1 = a[i, 1], b[i, 1]; c = (q[:, 1] >= min(y0, y1)) & (q[:, 1] < max(y0, y1))
            if y0 != y1: ins ^= c & (q[:, 0] < a[i, 0] + (q[:, 1] - y0)/(y1 - y0)*e[0])
        return np.sqrt(d)*np.where(ins, -1, 1)*min(1, sz, sx)
    R = P[:, 0].max(); return S(f, (x - R*sx, P[:, 1].min(), z - R*sz), (x + R*sx, P[:, 1].max(), z + R*sz))
def poly(pts, z, h, smooth=False, r=1.0):
    """extruded xy outline"""
    P = A(pts, float)
    if smooth: P = A([c[:2] for c in curve([(a, b, 0) for a, b in list(pts) + [pts[0]]], 6)][:-1])
    a, b = P, np.roll(P, -1, 0)
    def f2(q):
        d = np.full(len(q), 1e18); ins = np.zeros(len(q), bool)
        for i in range(len(a)):
            e = b[i] - a[i]; w = q - a[i]; t = np.clip((w @ e)/max(e @ e, 1e-9), 0, 1); d = np.minimum(d, ((w - t[:, None]*e)**2).sum(1))
            y0, y1 = a[i, 1], b[i, 1]; c = (q[:, 1] >= min(y0, y1)) & (q[:, 1] < max(y0, y1))
            if y0 != y1: ins ^= c & (q[:, 0] < a[i, 0] + (q[:, 1] - y0)/(y1 - y0)*e[0])
        return np.sqrt(d)*np.where(ins, -1, 1)
    def f(p):
        q = np.stack([f2(p[:, :2]) + r, np.abs(p[:, 2] - z) - h + r], 1); return np.linalg.norm(np.maximum(q, 0), axis=1) + np.minimum(q.max(1), 0) - r
    s = S(f, (P[:, 0].min(), P[:, 1].min(), z - h), (P[:, 0].max(), P[:, 1].max(), z + h)); s.f2 = f2; return s
def leaf(base, tip, w, t=2.2, bend=0, up=(0, 0, 1)):
    """a flat pointed blade from base to tip, width w, thickness t, bulging along up"""
    a, b, u = F(*base), F(*tip), F(*up); d = b - a; L = np.linalg.norm(d); d /= L; u = u - (u @ d)*d; u /= np.linalg.norm(u); s = np.cross(d, u)
    def f(p):
        q = p - a; x = q @ d/L; y = q @ s; z = q @ u - bend*4*x*(1 - x) + np.abs(y)*.12; xx = np.clip(x, 0, 1); hw = w*np.sin(np.pi*xx**.72)**.8 + .01
        return np.maximum(np.maximum((np.abs(y) - hw)*.75, (np.abs(x - .5) - .5)*L), np.abs(z) - t*(1 - .5*xx))*.9
    m = w + abs(bend) + t; return S(f, np.minimum(a, b) - m, np.maximum(a, b) + m)
def slab(x, z, w, l, y0, y1, r=2.5):
    """an oval plate lying flat"""
    m, h = (y0 + y1)/2, (y1 - y0)/2; r = min(r, h)
    def f(p):
        q = np.stack([p[:, 0] - x, p[:, 2] - z], 1); a = F(w, l); k0 = np.linalg.norm(q/a, axis=1); k1 = np.maximum(np.linalg.norm(q/(a*a), axis=1), 1e-6); d = np.where(k0 < .05, -min(w, l), k0*(k0 - 1)/k1)
        g = np.stack([d + r, np.abs(p[:, 1] - m) - h + r], 1); return np.linalg.norm(np.maximum(g, 0), axis=1) + np.minimum(g.max(1), 0) - r
    return S(f, (x - w, y0, z - l), (x + w, y1, z + l))
def disc(o, ax, R, h, r=2):
    """a round plate, radius R, half thickness h, facing along ax"""
    o, a = F(*o), F(*ax); a /= np.linalg.norm(a)
    def f(p):
        q = p - o; y = q @ a; x = np.linalg.norm(q - y[:, None]*a, axis=1); g = np.stack([x - R + r, np.abs(y) - h + r], 1); return np.linalg.norm(np.maximum(g, 0), axis=1) + np.minimum(g.max(1), 0) - r
    e = R*np.sqrt(np.maximum(1 - a*a, 0)) + h*np.abs(a) + .5; return S(f, o - e, o + e)
def half(ax, v, sg=1): return lambda p: (v - p[:, ax])*sg          # keeps p[ax] > v (sg 1) or < v (sg -1)
def front(z=0): return half(2, z)
def both(*rs): return lambda p: np.max([(r.f if isinstance(r, S) else r)(p) for r in rs], axis=0)
def edge(body, region, r, k=0):
    """piping: a cord where the edge of region meets the skin of body"""
    g = region.f if isinstance(region, S) else region
    return S(lambda p: np.hypot(body.f(p), g(p)) - r, body.lo - r, body.hi + r)
def srgb(h):
    c = A([int(h[i:i+2], 16) for i in (1, 3, 5)])/255; return c      # kept as sRGB on purpose: staff.gd sets vertex_color_is_srgb

MATS = {"skin": dict(m=0, r=.48), "cloth": dict(m=0, r=.85), "metal": dict(m=.85, r=.26), "gloss": dict(m=0, r=.12), "glow": dict(m=0, r=.4, e=1),
        "glass": dict(m=0, r=.05, a=.13), "decal": dict(m=0, r=.6)}

class Char:
    def __init__(c, id, px, metres):
        c.id, c.px, c.metres, c.parts, c.bones, c.meta, c.decals = id, px, metres, [], {}, {}, []
        c.bone("root", None, (0, 0, 0))
    def bone(c, n, parent, pos): c.bones[n] = (parent, F(*pos)); return n
    def add(c, s, col, bone="spine", mat="skin", e=None, keep=False, ao=True, flat=False):
        """bone: a name, ("y", low bone, high bone, y0, y1) or ("near", [bones along a chain], sharpness)"""
        c.parts.append(dict(s=s, col=col, bone=bone, mat=mat, e=e, keep=keep, ao=ao, flat=flat)); return s
    def zon(c, s, x, y, z0=300, sg=1):
        """depth of the front (sg 1) or back of solid s at x, y"""
        z = np.linspace(sg*z0, -sg*z0, 1201); d = s(np.stack([np.full(1201, x), np.full(1201, y), z], 1)); i = np.argmax(d < 0); return z[i] if d[i] < 0 else 0.0
    def decal(c, img, body, rect, bone, side=1, lift=1.0, n=10, mat="decal"):
        """a picture laid on the front of a solid. rect = x0, y0, x1, y1"""
        c.decals.append((img, body, rect, bone, side, lift, n))

    # ---------------------------------------------------------------- ready-made pieces
    def eye(c, head, x, y, R, iris, name, lid, rest=0.0, sink=.38, white="#ffffff", pupil=.62, big=.64, bone="head", z=None, rim=None, glint=1, gaze=(0, 0)):
        z = (c.zon(head, x, y) if z is None else z) - R*sink
        c.bone("eye_" + name, bone, (x, y, z)); b = "eye_" + name
        c.add(ell(x, y, z, R), white, b, "gloss", keep=True, e=R/3.2)
        gx, gy = gaze[0]*R, gaze[1]*R
        cyl = lambda r: (lambda p: np.hypot(p[:, 0] - x - gx, p[:, 1] - y - gy) - r)
        for r, o, col in [(big, .7, iris), (big*pupil, 1.25, "#120d14")]:
            c.add(ell(x, y, z, R + o).on(both(cyl(R*r), half(2, z)), .4), col, b, "gloss", keep=True, e=R/4.2, ao=False)
        q = lambda dx, dy, r: ell(x + gx + dx*R, y + gy + dy*R, z + np.sqrt(max(R*R*(1 - (gx/R + dx)**2 - (gy/R + dy)**2), 1)) + .6, r*R, r*R, r*R*.32 + .9)
        if glint: c.add(q(-.22, .26, .17), "#ffffff", b, "glow", keep=True, e=R/6, ao=False); c.add(q(.17, -.2, .08), "#ffffff", b, "glow", keep=True, e=R/6, ao=False)
        if lid:
            c.bone("lid_" + name, bone, (x, y, z))
            c.add(ell(x, y, z, R*1.09).on(half(1, y), 1.5).cut(ell(x, y, z, R*1.015), .5), lid, "lid_" + name, keep=True, e=R/3.6)
            c.meta.setdefault("lids", {})[name] = rest; c.meta.setdefault("rot", {})["lid_" + name] = -78 + rest*90      # 0 open .. 1 half shut
        if rim: c.add(tor((x, y, z + R*.2), R*1.0, R*.13, 2), rim, bone)
    def eyes(c, head, dx, y, R, iris, lid, x=0, **k):
        c.eye(head, x - dx, y, R, iris, "R", lid, **k); c.eye(head, x + dx, y, R, iris, "L", lid, **k)
    def brows(c, head, dx, y, w, r, col, tilt=0, arch=3, x=0, bone="head", lift=1.5, taper=.6):
        for sg, n in ((-1, "R"), (1, "L")):
            cx = x + sg*dx; c.bone("brow_" + n, bone, (cx, y, c.zon(head, cx, y)))
            P = [(cx + sg*t*w, y + arch*(1 - t*t) + tilt*t, c.zon(head, cx + sg*t*w, y + arch*(1 - t*t) + tilt*t) + lift) for t in (-1, -.35, .35, 1)]
            c.add(tube(P, [r*.9, r, r, r*taper]), col, "brow_" + n, keep=True, e=r*1.1)
    def smile(c, head, x, y, w, h, bone="head", tongue="#e8596b", teeth=None, dark="#4a1018", top=.25, lift=1.5, gap=None):
        """an open mouth: w half width, h depth below the lip line"""
        z = c.zon(head, x, y); c.bone("mouth", bone, (x, y, z))
        up = lambda p: p[:, 1] - (y + top*h*((p[:, 0] - x)/w)**2)
        el = lambda p: (np.hypot((p[:, 0] - x)/w, np.minimum(p[:, 1] - y, 0)/h) - 1)*min(w, h)
        reg = both(up, el, half(2, z - 30))
        lo, hi = (x - w - 2, y - h - 2, z - 34), (x + w + 2, y + top*h + 3, z + 30)
        c.add(head.grow(lift).box(lo, hi).on(reg, 1), dark, "mouth", keep=True, e=min(w, h)/3.2, ao=False)
        if tongue: c.add(head.grow(lift + .7).box(lo, hi).on(both(reg, lambda p: (np.hypot((p[:, 0] - x)/(w*.62), (p[:, 1] - (y - h*1.02))/(h*.55)) - 1)*h*.5), 1), tongue, "mouth", keep=True, e=min(w, h)/3, ao=False)
        if teeth:                                       # half width, height
            c.add(head.grow(lift + 1.4).box(lo, hi).on(both(reg, lambda p: np.abs(p[:, 0] - x) - teeth[0], half(1, y - teeth[1])), 1.0), "#fffdf5", "mouth", keep=True, e=3, ao=False)
    def buttons(c, body, pts, r, col, bone, mat="metal", side=1):
        for x, y in pts: c.add(ell(x, y, c.zon(body, x, y, sg=side), r, r, r*.6), col, bone, mat)
    def line(c, body, pts, r, col, bone, mat="skin", side=1, e=None, lift=0, n=5):
        """a cord drawn on the front (or back) of a solid through xy points"""
        q = curve([(x, y, 0) for x, y in pts], 4) if len(pts) > 2 else [F(*(np.array(pts[0])*(1 - t) + np.array(pts[1])*t), 0) for t in np.linspace(0, 1, 5)]
        c.add(tube([(a[0], a[1], c.zon(body, a[0], a[1], sg=side) + side*lift) for a in q], r, 1), col, bone, mat, e=e or max(r*1.6, 2.4))
    def patch(c, body, x, y, a, b, col, bone, mat="skin", side=1, lift=1.6, rot=0):
        """an oval spot on the skin"""
        cs, sn = np.cos(np.radians(rot)), np.sin(np.radians(rot)); z = c.zon(body, x, y, sg=side)
        def reg(p): u, v = p[:, 0] - x, p[:, 1] - y; return (np.hypot((u*cs + v*sn)/a, (v*cs - u*sn)/b) - 1)*min(a, b)
        m = max(a, b) + 3; c.add(body.grow(lift).box((x - m, y - m, z - m), (x + m, y + m, z + m)).on(both(reg, half(2, z - m*.9 if side > 0 else z + m*.9, side)), 1), col, bone, mat)
    def grin(c, head, x, y, w, h, r, col="#3a1a22", bone="head", flip=1):
        z = c.zon(head, x, y); c.bone("mouth", bone, (x, y, z))
        P = [(x + t*w, y + flip*(h*t*t - h*.5), c.zon(head, x + t*w, y + flip*(h*t*t - h*.5)) + .2) for t in np.linspace(-1, 1, 5)]
        c.add(tube(P, [r*.7, r, r, r, r*.7]), col, "mouth", keep=True, e=r*1.3, ao=False)
    def arm(c, side, sh, el, wr, r, col, hand=None, hr=0, mat="skin", parent="spine", dirn=None, thumb=None, fingers=3, sleeve=None, k=8):
        """side L = viewer's right. r = radii at shoulder, elbow, wrist. sleeve = (colour, end 0..2, extra, mat, cuff colour)"""
        n = side; c.bone("arm_" + n, parent, sh); c.bone("fore_" + n, "arm_" + n, el); c.bone("hand_" + n, "fore_" + n, wr)
        w = ("near", ["arm_" + n, "fore_" + n, "hand_" + n], 6); a = tube([sh, el, wr], list(r), 7)
        c.add(a, col, w, mat)
        sgx = 1 if n == "L" else -1
        if hr:
            d = F(*(dirn or (F(*wr) - F(*el)))); d /= np.linalg.norm(d); o = F(*wr) + d*hr*.55
            u = np.cross(d, F(0, 0, 1)); u = u/np.linalg.norm(u) if np.linalg.norm(u) > .2 else F(1, 0, 0)
            t = F(*(thumb or (-sgx*.6, .3, .7))); t /= np.linalg.norm(t)
            h = ell(*o, hr*.95).u(cap(o + t*hr*.3, o + t*hr*1.12 + d*hr*.3, hr*.42, hr*.32), hr*.3)
            for i in range(fingers):
                v = (i - (fingers - 1)/2)/max(fingers - 1, 1)*2; f0 = o + u*v*hr*.52 + d*hr*.35; h = h.u(cap(f0, f0 + d*hr*(.72 - .12*abs(v)), hr*.40, hr*.37), hr*.26)
            c.add(h, hand or col, "hand_" + n, e=hr/3.0)
        if sleeve:
            sc, end, ex, sm, cuff = sleeve; pts = A(curve([sh, el, wr], 10)); m = int(len(pts)*end/2); q = pts[:max(m, 3)]
            rr = np.interp(np.linspace(0, end/2, len(q)), [0, .5, 1], r) + ex
            c.add(tube([q[0], q[len(q)//2], q[-1]], [rr[0], rr[len(q)//2], rr[-1]], 6), sc, w, sm)
            if cuff:
                d = q[-1] - q[-3]; d /= np.linalg.norm(d); p0 = q[-1] + d*ex*.3; R = rr[-1]
                c.add(S(lambda p: np.hypot(np.maximum(np.linalg.norm((p - p0) - ((p - p0) @ d)[:, None]*d, axis=1) - R, 0), (p - p0) @ d) - max(ex*.9, 2.6), p0 - R - 6, p0 + R + 6), cuff, w, sm)
        return a
    def leg(c, side, x, hip, ankle, r, col, mat="skin", z=0, knee=2, trouser=None):
        n = side; c.bone("leg_" + n, "hips", (x, hip, z)); m = (hip + ankle)/2
        c.bone("shin_" + n, "leg_" + n, (x, m, z + knee)); c.bone("foot_" + n, "shin_" + n, (x, ankle, z))
        w = ("near", ["leg_" + n, "shin_" + n, "foot_" + n], 6); c.add(tube([(x, hip, z), (x, m, z + knee), (x, ankle, z)], list(r) if not np.isscalar(r) else r, 5).on(half(1, 3), 2), col, w, mat)
        return w
    def foot(c, side, x, w, l, h, col, z=8, toes=0, toecol=None, mat="skin", out=0):
        """soft foot: w half width, l half length, h height"""
        b = "foot_" + side; f = ell(x, h*.42, z, w, h*.78, l).on(half(1, 0), 3); f = f.rot(out*(1 if side == "L" else -1), (x, 0, 0), 1)
        for i in range(toes):
            v = (i - (toes - 1)/2)/max(toes - 1, 1)*2; t = ell(x + v*w*.6 + out*.4*(1 if side == "L" else -1), h*.34, z + l*(.86 - .1*abs(v)), w*.42, h*.36, w*.46).on(half(1, 0), 2)
            if toecol: c.add(t, toecol, b, mat)
            else: f = f.u(t, 3)
        c.add(f, col, b, mat)
    def shoe(c, side, x, w, l, h, col, sole="#f4f1ec", toe="#f4f1ec", lace="#f0b429", z=8, rim=None):
        b = "foot_" + side; up = ell(x, h*.3, z, w*.94, h*.62, l*.96).u(cap((x, h*.4, z - l*.4), (x, h*.95, z - l*.42), w*.66, w*.6), 8).on(half(1, h*.12), 2)
        c.add(up, col, b, "cloth")
        c.add(slab(x, z, w*1.06, l*1.05, h*.04, h*.27), sole, b, "cloth")
        if rim: c.add(slab(x, z, w*1.08, l*1.07, 0, h*.12), rim, b, "cloth")
        if toe: c.add(up.grow(2).on(half(2, z + l*.48), 2), toe, b, "cloth")
        if lace:
            for i in range(3):
                zz = z + l*(.34 - .26*i); yy = c.zon_y(up, x, zz); c.add(cap((x - w*.4, yy - 1.5, zz), (x + w*.4, yy - 1.5, zz), 1.9), lace, b, "cloth", e=2.4)
    def zon_y(c, s, x, z, y0=400):
        y = np.linspace(y0, -5, 1601); d = s(np.stack([np.full(1601, x), y, np.full(1601, z)], 1)); i = np.argmax(d < 0); return y[i]

    # ---------------------------------------------------------------- out
    def weights(c, v, spec):
        N = list(c.bones); J = np.zeros((len(v), 4), np.uint8); W = np.zeros((len(v), 4), np.float32)
        if isinstance(spec, str): J[:, 0] = N.index(spec); W[:, 0] = 1
        elif spec[0] == "y":
            t = np.clip((v[:, 1] - spec[3])/(spec[4] - spec[3]), 0, 1); t = t*t*(3 - 2*t); J[:, 0], J[:, 1] = N.index(spec[1]), N.index(spec[2]); W[:, 0], W[:, 1] = 1 - t, t
        else:                                   # along a chain: position on the polyline decides
            B = spec[1]; P = A([c.bones[b][1] for b in B]); k = len(B)
            d = P[1:] - P[:-1]; L = np.linalg.norm(d, axis=1); best = np.full(len(v), 1e9); pos = np.zeros(len(v)); acc = np.r_[0, np.cumsum(L)]
            for i in range(k - 1):
                t = np.clip((v - P[i]) @ d[i]/(L[i]**2), 0, 1) if i < k - 2 else np.maximum((v - P[i]) @ d[i]/(L[i]**2), 0); t = t if i else np.maximum(t, 0)
                e = np.linalg.norm(v - P[i] - np.clip(t, 0, 1)[:, None]*d[i], axis=1); m = e < best; best[m] = e[m]; pos[m] = acc[i] + t[m]*L[i]
            s = spec[2]; w = np.zeros((len(v), k)); w[:, 0] = 1
            for i in range(1, k): h = np.clip((pos - acc[i])/(2*s) + .5, 0, 1); h = h*h*(3 - 2*h); w[:, :i] *= (1 - h)[:, None]; w[:, i] = h
            o = np.argsort(-w, 1)[:, :4]; J[:, :o.shape[1]] = A([N.index(b) for b in B])[o]; W[:, :o.shape[1]] = np.take_along_axis(w, o, 1); W /= W.sum(1, keepdims=True)
        return J, W
    def mesh(c, part, cell=None):
        s = part["s"]; size = s.hi - s.lo; big = size.max(); e = part["e"] or np.clip(big/7.5, 2.6, 13); cell = cell or min(max(big/86, .55), e*.5)
        lo = s.lo - 2.5*cell; n = np.maximum(((s.hi - lo)/cell + 3.5).astype(int), 4)
        ax = [lo[i] + np.arange(n[i])*cell for i in range(3)]; G = np.stack(np.meshgrid(*ax, indexing="ij"), -1).reshape(-1, 3)
        D = np.concatenate([s(G[i:i+200000]) for i in range(0, len(G), 200000)]).reshape(n)
        D[0], D[-1] = np.maximum(D[0], .01), np.maximum(D[-1], .01)
        D[:, 0], D[:, -1], D[:, :, 0], D[:, :, -1] = np.maximum(D[:, 0], .01), np.maximum(D[:, -1], .01), np.maximum(D[:, :, 0], .01), np.maximum(D[:, :, -1], .01)
        if D.min() >= 0: print("   EMPTY", c.id, part["col"], part["bone"]); return None
        v, f, _, _ = marching_cubes(D, 0); v = v*cell + lo; f = f[:, ::-1]
        for _ in range(2):                              # on the true surface first, then fewer triangles where it is flat
            g = np.stack([s(v + np.eye(3)[i]*.35) - s(v - np.eye(3)[i]*.35) for i in range(3)], 1)/.7; q = (g*g).sum(1); v = v - (np.clip(s(v), -cell*.6, cell*.6)/np.maximum(q, .25))[:, None]*g
        v = v.astype(np.float32); idx = f.astype(np.uint32).ravel(); dst = np.zeros_like(idx)
        m = mo.simplify(dst, idx, v, target_index_count=36, target_error=float((.24 + .0021*big)*c.meta.get("err", 1.0)), options=mo.SIMPLIFY_ERROR_ABSOLUTE)
        f = dst[:m].reshape(-1, 3).astype(int); u, inv = np.unique(f, return_inverse=True); v, f = v[u], inv.reshape(-1, 3)
        v = v.astype(float); f = np.asarray(f)
        def grad(v, h=.35): return np.stack([s(v + np.eye(3)[i]*h) - s(v - np.eye(3)[i]*h) for i in range(3)], 1)/(2*h)
        for _ in range(2): g = grad(v); q = (g*g).sum(1); d = np.clip(s(v), -cell, cell); v -= (d/np.maximum(q, .2))[:, None]*g
        g = grad(v); nn = g/np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-6)
        fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]]); vn = np.zeros_like(v)
        for i in range(3): np.add.at(vn, f[:, i], fn)
        if (vn*nn).sum() < 0: f = f[:, ::-1]; vn = -vn
        bad = (np.linalg.norm(g, axis=1) < .5) | ((vn/np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-9)*nn).sum(1) < .3); nn[bad] = (vn/np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-9))[bad]
        return v, f, nn
    def build(c, out):
        k = c.metres/c.px; groups = {}; ms = []
        for p in c.parts:
            m = c.mesh(p); ms.append(m)
            if p["flat"] and m: v, f, _ = m; v = v[f].reshape(-1, 3); n = np.cross(v[1::3] - v[::3], v[2::3] - v[::3]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9); ms[-1] = (v, np.arange(len(v)).reshape(-1, 3), np.repeat(n, 3, 0))
        solid = [p for p in c.parts if p["mat"] != "glass"]
        tris = 0
        for p, m in zip(c.parts, ms):
            if m is None: continue
            v, f, n = m
            if not p["keep"]:                            # drop what is buried in a part that moves the same way
                T = v[f]; pr = np.concatenate([v, T.mean(1), T[:, :2].mean(1), T[:, 1:].mean(1), T[:, ::2].mean(1)]); ins = np.zeros(len(pr), bool)
                for q in solid:
                    if q is p or q["bone"] != p["bone"] or np.any(q["s"].lo > v.max(0)) or np.any(q["s"].hi < v.min(0)): continue
                    ins |= q["s"](pr) < -1.6
                m = len(v); f = f[~(ins[f].all(1) & ins[m:].reshape(4, -1).all(0))]
                if len(f) == 0: continue
                u, inv = np.unique(f, return_inverse=True); v, n, f = v[u], n[u], inv.reshape(-1, 3)
            ao = np.ones(len(v))
            if p["ao"] and p["mat"] not in ("glow", "glass"):
                for t, w in ((5, .26), (14, .26), (32, .24)):
                    q = v + n*t; d = np.full(len(v), float(t))
                    for o in solid:
                        near = np.all((q > o["s"].lo - t) & (q < o["s"].hi + t), axis=1)
                        if near.any(): d[near] = np.minimum(d[near], o["s"](q[near]))
                    d = np.minimum(d, q[:, 1]); ao -= w*np.clip((t - d)/t, 0, 1)
                ao = np.clip(ao + .06, .34, 1)
            col = srgb(p["col"])[None]*(ao[:, None]**A([.62, .74, .72]))
            J, W = c.weights(v, p["bone"]); g = groups.setdefault(p["mat"], [[], [], [], [], [], [], 0])
            for i, x in enumerate((v*k, n, np.c_[col, np.ones(len(v))], J, W, f + g[6])): g[i].append(x)
            g[6] += len(v); tris += len(f)
        dg = []
        for img, body, (x0, y0, x1, y1), bone, side, lift, m in c.decals:
            U, V = np.meshgrid(np.linspace(0, 1, m), np.linspace(0, 1, m)); xs, ys = x0 + U.ravel()*(x1 - x0), y1 + V.ravel()*(y0 - y1)
            v = np.stack([xs, ys, [c.zon(body, a, b, sg=side) + side*lift for a, b in zip(xs, ys)]], 1)
            i = np.arange((m-1)*m).reshape(m-1, m)[:, :-1].ravel(); f = np.r_[np.c_[i, i+m, i+1], np.c_[i+1, i+m, i+m+1]]
            uv = np.c_[U.ravel() if side > 0 else 1 - U.ravel(), V.ravel()]
            if side < 0: f = f[:, ::-1]
            g3 = np.gradient(v.reshape(m, m, 3), axis=(0, 1)); n = np.cross(g3[1].reshape(-1, 3), -g3[0].reshape(-1, 3)); n /= np.linalg.norm(n, axis=1, keepdims=True); n *= np.sign(n[:, 2:3])*side
            J, W = c.weights(v, bone); dg.append((img, v*k, n, uv, J, W, f)); tris += len(f)
        glb(out, c, k, groups, dg)
        return tris

def glb(out, c, k, groups, decals):
    B = bytearray(); G = dict(asset=dict(version="2.0", generator="JOKACHI staff sculptor"), scene=0, scenes=[dict(nodes=[0])], nodes=[], meshes=[dict(name=c.id, primitives=[])], skins=[], accessors=[], bufferViews=[], materials=[], buffers=[])
    def view(b, t=None):
        while len(B) % 4: B.append(0)
        G["bufferViews"].append(dict(buffer=0, byteOffset=len(B), byteLength=len(b), **({"target": t} if t else {}))); B.extend(b); return len(G["bufferViews"]) - 1
    def acc(a, ty, ct, t=34962, norm=False):
        d = dict(bufferView=view(a.tobytes(), t), componentType=ct, count=len(a) if ty != "SCALAR" else a.size, type=ty)
        if ty == "VEC3" and ct == 5126: d["min"], d["max"] = a.min(0).tolist(), a.max(0).tolist()
        if norm: d["normalized"] = True
        G["accessors"].append(d); return len(G["accessors"]) - 1
    names = list(c.bones); G["nodes"].append(dict(name=c.id, children=[1, 2])); G["nodes"].append(dict(name="body", mesh=0, skin=0)); base = 2
    for n in names:
        p, o = c.bones[n]; q = c.bones[p][1] if p else 0; nd = dict(name=n, translation=((o - q)*k).tolist()); ch = [base + names.index(m) for m in names if c.bones[m][0] == n]
        if ch: nd["children"] = ch
        if n in c.meta.get("rot", {}): h = np.radians(c.meta["rot"][n])/2; nd["rotation"] = [float(np.sin(h)), 0, 0, float(np.cos(h))]
        G["nodes"].append(nd)
    ib = np.tile(np.eye(4), (len(names), 1, 1)); ib[:, 3, :3] = [-c.bones[n][1]*k for n in names]
    G["skins"].append(dict(joints=[base + i for i in range(len(names))], skeleton=base, inverseBindMatrices=acc(ib.astype("<f4").reshape(-1, 16), "MAT4", 5126, None)))
    G["bufferViews"][-1].pop("target", None)
    for mat, g in groups.items():
        m = MATS[mat]; v, n, col, J, W, f = [np.concatenate(x) for x in g[:6]]
        d = dict(name=mat, pbrMetallicRoughness=dict(metallicFactor=m["m"], roughnessFactor=m["r"], baseColorFactor=[1, 1, 1, m.get("a", 1)]))
        if m.get("a"): d["alphaMode"] = "BLEND"
        G["materials"].append(d)
        G["meshes"][0]["primitives"].append(dict(attributes=dict(POSITION=acc(v.astype("<f4"), "VEC3", 5126), NORMAL=acc(n.astype("<f4"), "VEC3", 5126), COLOR_0=acc((np.clip(col, 0, 1)*65535).astype("<u2"), "VEC4", 5123, norm=True),
            JOINTS_0=acc(J.astype(np.uint8), "VEC4", 5121), WEIGHTS_0=acc(W.astype("<f4"), "VEC4", 5126)), indices=acc(f.astype("<u2").reshape(-1) if len(v) < 65535 else f.astype("<u4").reshape(-1), "SCALAR", 5123 if len(v) < 65535 else 5125, 34963), material=len(G["materials"]) - 1))
    for i, (img, v, n, uv, J, W, f) in enumerate(decals):
        b = io.BytesIO(); img.save(b, "PNG"); G.setdefault("images", []).append(dict(bufferView=view(b.getvalue()), mimeType="image/png", name="%s_%d" % (c.id, i))); G.setdefault("textures", []).append(dict(source=i))
        G["materials"].append(dict(name="decal%d" % i, alphaMode="MASK" if img.mode == "RGBA" else "OPAQUE", pbrMetallicRoughness=dict(metallicFactor=0, roughnessFactor=.6, baseColorTexture=dict(index=i))))
        G["meshes"][0]["primitives"].append(dict(attributes=dict(POSITION=acc(v.astype("<f4"), "VEC3", 5126), NORMAL=acc(n.astype("<f4"), "VEC3", 5126), TEXCOORD_0=acc(uv.astype("<f4"), "VEC2", 5126), JOINTS_0=acc(J, "VEC4", 5121), WEIGHTS_0=acc(W.astype("<f4"), "VEC4", 5126)),
            indices=acc(f.astype("<u2").reshape(-1), "SCALAR", 5123, 34963), material=len(G["materials"]) - 1))
    while len(B) % 4: B.append(0)
    G["buffers"] = [dict(byteLength=len(B))]; j = json.dumps(G, separators=(",", ":")).encode(); j += b" "*(-len(j) % 4)
    open(out, "wb").write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(j) + 8 + len(B)) + struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(B), 0x004E4942) + bytes(B))
