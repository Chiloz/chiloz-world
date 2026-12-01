#!/usr/bin/env python3
"""
CHILOZ TOWER - exterior_v1.glb generator (JOKACHI Labs)

Procedural build, no Blender needed. Pure numpy + Pillow, writes a binary glTF 2.0 file
that Three.js r128 GLTFLoader reads natively (no extensions, no Draco/meshopt, one UV set).

Units: metres. Up: +Y. Front (main entrance): +Z. Origin: centre of the podium footprint at ground level.
Run:   python3 build_exterior_v1.py <output_dir>
"""
import io, json, math, os, random, struct, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

OUT = sys.argv[1] if len(sys.argv) > 1 else "."
GLB_NAME = "exterior_v1.glb"
FLOOR_H = 3.6
FONT_B = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"

# ----------------------------------------------------------------------------- geometry
PLANAR = {"M_CONCRETE"}                      # auto box-mapped UVs (4 m per tile)
EXPLICIT_UV = {"M_TOWER_GLASS", "M_BRAND_CHILOZ", "M_BRAND_JOKACHI", "M_BRAND_SILENT", "M_BRAND_BUNNY", "M_SIGN"}

def V(*a): return np.array(a, float)

class Mesh:
    def __init__(self, name):
        self.name, self.prims = name, {}

    def quad(self, mat, pts, uvs=None):
        p = [np.array(q, float) for q in pts]
        n = np.cross(p[1] - p[0], p[2] - p[0])
        if np.linalg.norm(n) < 1e-9:
            n = np.cross(p[2] - p[0], p[3] - p[0])
        if np.linalg.norm(n) < 1e-9:
            return
        n = n / np.linalg.norm(n)
        if mat in PLANAR:
            ax = int(np.argmax(np.abs(n)))
            pick = {0: (2, 1), 1: (0, 2), 2: (0, 1)}[ax]
            uvs = [(q[pick[0]] / 4.0, q[pick[1]] / 4.0) for q in p]
        if mat in EXPLICIT_UV and uvs is None:
            raise ValueError("uvs required for " + mat)
        pr = self.prims.setdefault(mat, {"pos": [], "nrm": [], "uv": [], "idx": [], "hasuv": uvs is not None})
        if pr["hasuv"] != (uvs is not None):
            raise ValueError("inconsistent uv use in " + mat)
        b = len(pr["pos"])
        for q in p:
            pr["pos"].append(q.tolist()); pr["nrm"].append(n.tolist())
        if uvs is not None:
            pr["uv"].extend([list(map(float, u)) for u in uvs])
        pr["idx"] += [b, b + 1, b + 2, b, b + 2, b + 3]

    def prism(self, mat, A, B):
        """Hexahedron from two matching quads A and B (faces auto-oriented outward)."""
        A = [np.array(q, float) for q in A]; B = [np.array(q, float) for q in B]
        c = np.mean(A + B, axis=0)
        faces = [A, B, [A[0], A[1], B[1], B[0]], [A[1], A[2], B[2], B[1]], [A[2], A[3], B[3], B[2]], [A[3], A[0], B[0], B[3]]]
        for f in faces:
            n = np.cross(f[1] - f[0], f[2] - f[0])
            if np.dot(n, np.mean(f, axis=0) - c) < 0:
                f = f[::-1]
            self.quad(mat, f)

    def box(self, mat, cx, cy, cz, sx, sy, sz):
        x0, x1, y0, y1, z0, z1 = cx - sx / 2, cx + sx / 2, cy - sy / 2, cy + sy / 2, cz - sz / 2, cz + sz / 2
        self.prism(mat, [V(x0, y0, z0), V(x1, y0, z0), V(x1, y0, z1), V(x0, y0, z1)],
                        [V(x0, y1, z0), V(x1, y1, z0), V(x1, y1, z1), V(x0, y1, z1)])

class Frust:
    """Four-sided tapered volume. Face param s in [-1,1] runs to the viewer's right when looking at the face."""
    def __init__(self, cx, cz, y0, y1, hx0, hz0, hx1, hz1):
        self.cx, self.cz, self.y0, self.y1 = cx, cz, y0, y1
        self.hx0, self.hz0, self.hx1, self.hz1 = hx0, hz0, hx1, hz1
    def h(self, y):
        t = (y - self.y0) / (self.y1 - self.y0)
        return self.hx0 + (self.hx1 - self.hx0) * t, self.hz0 + (self.hz1 - self.hz0) * t
    def pt(self, f, s, y):
        hx, hz = self.h(y)
        if f == "N": return V(self.cx + s * hx, y, self.cz + hz)
        if f == "S": return V(self.cx - s * hx, y, self.cz - hz)
        if f == "E": return V(self.cx + hx, y, self.cz - s * hz)
        if f == "W": return V(self.cx - hx, y, self.cz + s * hz)
    def quad(self, f, s0, s1, y0, y1):
        return [self.pt(f, s0, y0), self.pt(f, s1, y0), self.pt(f, s1, y1), self.pt(f, s0, y1)]
    def normal(self, f):
        q = self.quad(f, -1, 1, self.y0, self.y1)
        n = np.cross(q[1] - q[0], q[2] - q[0]); return n / np.linalg.norm(n)
    def slab(self, mesh, mat, f, s0, s1, y0, y1, depth):
        A = self.quad(f, s0, s1, y0, y1); n = self.normal(f)
        mesh.prism(mat, A, [q + n * depth for q in A])

FACES = ["N", "E", "S", "W"]
OUTWARD = {"N": V(0, 0, 1), "E": V(1, 0, 0), "S": V(0, 0, -1), "W": V(-1, 0, 0)}

# ----------------------------------------------------------------------------- textures
def font(sz): return ImageFont.truetype(FONT_B, sz)

def gradient(w, h, c0, c1, horizontal=True):
    t = np.linspace(0, 1, w if horizontal else h, dtype=np.float32)
    c0, c1 = np.array(c0, np.float32), np.array(c1, np.float32)
    line = c0[None, :] * (1 - t[:, None]) + c1[None, :] * t[:, None]
    arr = np.tile(line[None, :, :], (h, 1, 1)) if horizontal else np.tile(line[:, None, :], (1, w, 1))
    return Image.fromarray(arr.astype(np.uint8), "RGB")

def fit(draw, text, max_w, max_h, start=260, spacing=0):
    sz = start
    while sz > 10:
        f = font(sz); l, t, r, b = draw.textbbox((0, 0), text, font=f)
        if (r - l) + spacing * (len(text) - 1) <= max_w and (b - t) <= max_h:
            return f, (l, t, r, b)
        sz -= 4
    return font(10), draw.textbbox((0, 0), text, font=font(10))

def text_at(draw, text, cx, cy, f, bb, fill, spacing=0):
    l, t, r, b = bb; total = (r - l) + spacing * (len(text) - 1)
    x, y = cx - total / 2 - l, cy - (t + b) / 2
    if spacing == 0:
        draw.text((x, y), text, font=f, fill=fill)
    else:
        for ch in text:
            draw.text((x, y), ch, font=f, fill=fill)
            x += draw.textlength(ch, font=f) + spacing

def jpg(img, q=88):
    b = io.BytesIO(); img.save(b, "JPEG", quality=q, optimize=True); return b.getvalue(), "image/jpeg"
def png(img):
    b = io.BytesIO(); img.save(b, "PNG", optimize=True); return b.getvalue(), "image/png"

def tex_windows():
    """256x512 emissive map: 10 bays x 14 floors. Windows sit above the spandrel band of each floor."""
    rnd = random.Random(1729)
    W, H, C, R = 256, 512, 10, 14
    img = Image.new("RGB", (W, H), (0, 0, 0)); d = ImageDraw.Draw(img)
    cw, ch = W / C, H / R
    palette = [((255, 232, 176), 0.55), ((255, 196, 110), 0.25), ((205, 228, 255), 0.12), ((255, 245, 225), 0.08)]
    for r in range(R):
        row_p = rnd.uniform(0.12, 0.5)
        for c in range(C):
            if rnd.random() > row_p: continue
            x = rnd.random(); acc = 0
            for col, w in palette:
                acc += w
                if x <= acc: break
            k = rnd.uniform(0.55, 1.0)
            col = tuple(int(v * k) for v in col)
            x0, x1 = c * cw + 0.14 * cw, (c + 1) * cw - 0.14 * cw
            y0, y1 = r * ch + 0.10 * ch, r * ch + (0.72 if rnd.random() > 0.2 else 0.45) * ch
            d.rectangle([round(x0), round(y0), round(x1), round(y1)], fill=col)
    return png(img)

def tex_concrete():
    rs = np.random.RandomState(7)
    base = np.array([176, 171, 162], np.float32)
    n = rs.normal(0, 7, (256, 256, 1)).astype(np.float32)
    n += rs.normal(0, 3, (1, 256, 1)).astype(np.float32)           # faint board-formed streaks
    arr = np.clip(base[None, None, :] + n, 0, 255).astype(np.uint8)
    img = Image.fromarray(arr, "RGB"); d = ImageDraw.Draw(img)
    for y in (0, 128): d.line([(0, y), (255, y)], fill=(150, 146, 138), width=1)
    return jpg(img, 85)

def tex_brand(name):
    W, H = 1024, 256
    if name == "CHILOZ":
        img = gradient(W, H, (255, 138, 0), (214, 72, 0)); d = ImageDraw.Draw(img)
        d.ellipse([60, 38, 220, 198], outline=(255, 255, 255), width=10)
        d.ellipse([100, 38, 180, 198], outline=(255, 255, 255), width=6)
        d.line([(60, 118), (220, 118)], fill=(255, 255, 255), width=6)
        f, bb = fit(d, "CHILOZ", 640, 150); text_at(d, "CHILOZ", 600, 112, f, bb, (255, 255, 255))
        f2, bb2 = fit(d, "WORLD", 300, 36, 60, 18); text_at(d, "WORLD", 600, 208, f2, bb2, (255, 235, 210), 18)
    elif name == "JOKACHI":
        img = gradient(W, H, (6, 28, 78), (30, 92, 214)); d = ImageDraw.Draw(img)
        for i, col in enumerate([(120, 128, 140), (214, 220, 230), (150, 158, 170), (236, 240, 246)]):   # JKC emblem placeholder
            d.ellipse([60 + i * 6, 36 + i * 6, 216 - i * 6, 192 - i * 6], fill=col)
        d.ellipse([84, 60, 192, 168], fill=(14, 52, 140))
        f, bb = fit(d, "JKC", 100, 52, 120); text_at(d, "JKC", 138, 114, f, bb, (226, 232, 242))
        f, bb = fit(d, "JOKACHI", 680, 140); text_at(d, "JOKACHI", 610, 108, f, bb, (222, 228, 238))
        f2, bb2 = fit(d, "LABS", 260, 36, 60, 24); text_at(d, "LABS", 610, 204, f2, bb2, (180, 196, 224), 24)
    elif name == "SILENT":
        img = gradient(W, H, (8, 8, 9), (34, 26, 8)); d = ImageDraw.Draw(img)
        gold, dark = (232, 182, 36), (120, 88, 12)
        d.rectangle([10, 10, W - 11, H - 11], outline=gold, width=4)
        cx, cy, s = 140, 150, 80                                              # tortoise icon
        d.pieslice([cx - s, cy - s * 0.85, cx + s, cy + s * 0.85], 180, 360, fill=gold)
        d.rectangle([cx - s, cy - 2, cx + s, cy + 12], fill=gold)
        d.ellipse([cx + s - 8, cy - 30, cx + s + 46, cy + 12], fill=gold)
        for lx in (cx - s + 14, cx + s - 46): d.rectangle([lx, cy + 10, lx + 28, cy + 44], fill=gold)
        d.line([(cx, cy - s * 0.85), (cx, cy)], fill=dark, width=4)
        d.line([(cx - s * 0.5, cy - s * 0.65), (cx - s * 0.3, cy)], fill=dark, width=4)
        d.line([(cx + s * 0.5, cy - s * 0.65), (cx + s * 0.3, cy)], fill=dark, width=4)
        f, bb = fit(d, "SILENT", 640, 150); text_at(d, "SILENT", 620, 118, f, bb, gold)
        f2, bb2 = fit(d, "GOLDY", 240, 30, 50, 22); text_at(d, "GOLDY", 620, 214, f2, bb2, (200, 160, 40), 22)
    elif name == "BUNNY":
        img = gradient(W, H, (255, 150, 195), (255, 200, 224)); d = ImageDraw.Draw(img)
        cx, cy = 140, 150
        for ex in (-34, 34):
            d.ellipse([cx + ex - 20, 20, cx + ex + 20, 130], fill=(255, 255, 255))
            d.ellipse([cx + ex - 9, 40, cx + ex + 9, 118], fill=(255, 170, 205))
        d.ellipse([cx - 70, cy - 52, cx + 70, cy + 70], fill=(255, 255, 255))
        for ex in (-24, 24): d.ellipse([cx + ex - 7, cy - 6, cx + ex + 7, cy + 12], fill=(60, 30, 50))
        d.ellipse([cx - 8, cy + 14, cx + 8, cy + 26], fill=(255, 120, 170))
        f, bb = fit(d, "BUNNY", 620, 150)
        text_at(d, "BUNNY", 628, 126, f, bb, (194, 24, 91)); text_at(d, "BUNNY", 622, 120, f, bb, (255, 255, 255))
    return jpg(img, 88)

def tex_sign():
    img = Image.new("RGB", (1024, 128), (12, 20, 34)); d = ImageDraw.Draw(img)
    d.rectangle([0, 0, 1023, 6], fill=(255, 138, 0)); d.rectangle([0, 121, 1023, 127], fill=(255, 138, 0))
    f, bb = fit(d, "CHILOZ TOWER", 940, 84, 120, 6); text_at(d, "CHILOZ TOWER", 512, 64, f, bb, (232, 238, 246), 6)
    return jpg(img, 90)

# ----------------------------------------------------------------------------- build the tower
meshes, anchors, colliders = {}, [], []
def M(name):
    meshes[name] = Mesh(name); return meshes[name]

# --- key levels
CX, CZ = 0.0, -3.0                              # tower shaft centre (set back from the podium front)
Y_POD, Y_TR, Y_SH0 = 2 * FLOOR_H, 3 * FLOOR_H, 3 * FLOOR_H      # podium roof 7.2, transfer 7.2-10.8, shaft starts 10.8
Y_SH1 = 17 * FLOOR_H                            # 61.2  shaft top / crown base (floors 3-16 = 14 floors)
Y_ROOF = 19 * FLOOR_H                           # 68.4  roof deck level (floor 19, matches TOWER_CONFIG.rooftop)
Y_BB = Y_ROOF + 7.2                             # 75.6  billboard top edge
assert abs(Y_SH0 - 10.8) < 1e-6 and abs(Y_SH1 - 61.2) < 1e-6 and abs(Y_ROOF - 68.4) < 1e-6

# --- PODIUM (floors 0-1) + wings
pod = M("Podium")
pod.box("M_CONCRETE", 0, 3.6, 0, 56, 7.2, 36)
pod.box("M_CONCRETE", -36, 1.8, 6, 16, 3.6, 24)         # left wing, 1 storey
pod.box("M_CONCRETE", 35, 3.6, 1, 14, 7.2, 22)          # right wing, 2 storeys
for (cx, cz, sx, sz) in [(0, 17.8, 56, .4), (0, -17.8, 56, .4), (-27.8, 0, .4, 36), (27.8, 0, .4, 36)]:
    pod.box("M_CONCRETE", cx, 7.65, cz, sx, .9, sz)      # parapet ring
pod.box("M_CONCRETE", 0, 6.95, 18.15, 56.6, .5, .5)      # cornice, front
OFF = 0.12
def front_glass(x0, x1, y0, y1, z, mat="M_GLASS_PODIUM"):    # +Z facing
    pod.quad(mat, [V(x0, y0, z), V(x1, y0, z), V(x1, y1, z), V(x0, y1, z)])
def back_glass(x0, x1, y0, y1, z, mat="M_GLASS_PODIUM"):     # -Z facing
    pod.quad(mat, [V(x1, y0, z), V(x0, y0, z), V(x0, y1, z), V(x1, y1, z)])
for sgn in (-1, 1):
    a, b = sorted((sgn * 8.0, sgn * 27.5))
    front_glass(a, b, .35, 3.3, 18 + OFF)                 # ground lobby glazing
    a, b = sorted((sgn * 7.5, sgn * 26.0))
    front_glass(a, b, 4.6, 6.4, 18 + OFF)                 # first-floor ribbon
    back_glass(a, b, 4.6, 6.4, -18 - OFF); back_glass(*sorted((sgn * 8.0, sgn * 27.5)), .35, 3.3, -18 - OFF)
front_glass(-43.5, -28.5, .35, 3.2, 18 + OFF)             # left wing glazing
front_glass(28.5, 41.5, .35, 3.2, 12 + OFF); front_glass(28.5, 41.5, 4.6, 6.4, 12 + OFF)   # right wing
for x in [-26, -21.5, -17, -12.5, -8, 8, 12.5, 17, 21.5, 26]:
    pod.box("M_CONCRETE", x, 1.8, 18.25, .9, 3.6, .5)     # pilasters
for x in (-27.5, 27.5):
    pod.box("M_BRONZE", x * 0.999, 1.8, 18.12, .35, 3.6, .3)

# --- ENTRANCE (+Z), flat threshold, canopy, door frame, sign
ent = M("Entrance")
ent.box("M_CONCRETE", 0, 4.3, 21.75, 14, .8, 7.5)         # canopy z 18..25.5
for x in (-6.4, 6.4): ent.box("M_CONCRETE", x, 1.95, 24.8, .7, 3.9, .7)
ent.quad("M_GLASS_DOOR", [V(-2.4, 0, 18 + OFF), V(2.4, 0, 18 + OFF), V(2.4, 3.2, 18 + OFF), V(-2.4, 3.2, 18 + OFF)])
for x in (-2.55, 2.55): ent.box("M_BRONZE", x, 1.7, 18.2, .3, 3.4, .35)
ent.box("M_BRONZE", 0, 3.35, 18.2, 5.4, .3, .35); ent.box("M_BRONZE", 0, 1.6, 18.2, .12, 3.2, .3)
for x in (-3.2, 3.2):
    for z in (21.0, 24.0): ent.box("M_LIGHT_EMISSIVE", x, 3.86, z, .6, .06, .6)
ent.quad("M_SIGN", [V(-6, 5.0, 18 + OFF), V(6, 5.0, 18 + OFF), V(6, 6.5, 18 + OFF), V(-6, 6.5, 18 + OFF)],
         [(0, 1), (1, 1), (1, 0), (0, 0)])
for x in (-10, 10, -20, 20): ent.box("M_LIGHT_EMISSIVE", x, 3.45, 18.6, .5, .25, .3)   # wall-wash lamps

# --- TRANSFER LEVEL (floor 2): recessed glazed core + four angled buttresses
tr = M("Transfer")
tr.box("M_GLASS_PODIUM", CX, 9.0, CZ, 15, 3.6, 13)
for sx in (-1, 1):
    for sz in (-1, 1):
        def sq(cx, cz, y, r): return [V(cx - r, y, cz - r), V(cx + r, y, cz - r), V(cx + r, y, cz + r), V(cx - r, y, cz + r)]
        tr.prism("M_CONCRETE", sq(sx * 6.8, CZ + sz * 5.8, Y_POD, 1.1), sq(sx * 10.6, CZ + sz * 9.2, Y_TR, 1.1))
tr.box("M_BRONZE", CX, 9.0, CZ + 6.55, 15, .18, .12); tr.box("M_BRONZE", CX, 9.0, CZ - 6.55, 15, .18, .12)

# --- SHAFT (floors 3-16): widens upward like Findeco House
sh = M("Shaft")
shaft = Frust(CX, CZ, Y_SH0, Y_SH1, 11.5, 10.0, 14.5, 13.0)
FLOORS_SH = 14
UVSHIFT = {"N": (0.0, 0), "E": (0.4, 5), "S": (0.7, 9), "W": (0.2, 3)}      # per-face variation of the lit-window pattern
for f in FACES:
    du, dr = UVSHIFT[f]; dv = dr / FLOORS_SH
    sh.quad("M_TOWER_GLASS", shaft.quad(f, -1, 1, Y_SH0, Y_SH1), [(du, dv + 1), (du + 1, dv + 1), (du + 1, dv), (du, dv)])
    for k in range(FLOORS_SH):                                             # spandrel band at the foot of every floor
        shaft.slab(sh, "M_SPANDREL", f, -1, 1, Y_SH0 + k * FLOOR_H, Y_SH0 + k * FLOOR_H + 0.9, 0.32)
    mid_h = (shaft.hx0 + shaft.hx1 + shaft.hz0 + shaft.hz1) / 4
    ds = 0.225 / mid_h
    for i in range(1, 10):                                                 # 9 vertical fins -> 10 bays
        s = -1 + 0.2 * i
        shaft.slab(sh, "M_BRONZE", f, s - ds, s + ds, Y_SH0, Y_SH1, 0.5)
for sx in (-1, 1):                                                         # corner posts
    for sz in (-1, 1):
        def post(y, r=0.55):
            hx, hz = shaft.h(y); cx, cz = CX + sx * hx, CZ + sz * hz
            return [V(cx - r, y, cz - r), V(cx + r, y, cz - r), V(cx + r, y, cz + r), V(cx - r, y, cz + r)]
        sh.prism("M_BRONZE", post(Y_SH0), post(Y_SH1))
hx0, hz0 = shaft.hx0, shaft.hz0
sh.quad("M_CONCRETE", [V(CX - hx0, Y_SH0, CZ - hz0), V(CX + hx0, Y_SH0, CZ - hz0), V(CX + hx0, Y_SH0, CZ + hz0), V(CX - hx0, Y_SH0, CZ + hz0)])  # soffit

# --- CROWN (floors 17-18): overhanging ribbon-window cap
cr = M("Crown")
CW, CD = 15.4, 13.9
cr.box("M_CONCRETE", CX, 61.75, CZ, 2 * CW, 1.1, 2 * CD)                   # soffit fascia 61.2-62.3
cr.box("M_CONCRETE", CX, 64.8, CZ, 2 * CW - .2, .4, 2 * CD - .2)           # mid slab
cr.box("M_CONCRETE", CX, 67.8, CZ, 2 * CW, 1.2, 2 * CD)                    # top fascia 67.2-68.4 (roof deck surface at 68.4)
crown = Frust(CX, CZ, 62.3, 67.2, 15.0, 13.5, 15.0, 13.5)
for f in FACES:
    du, _ = UVSHIFT[f]
    for (y0, y1, row) in ((62.3, 64.6, 2), (65.0, 67.2, 7)):
        v0, v1 = row / FLOORS_SH, (row + 1) / FLOORS_SH
        cr_q = crown.quad(f, -1, 1, y0, y1)
        cr.quad("M_TOWER_GLASS", cr_q, [(du, v1), (du + 1, v1), (du + 1, v0), (du, v0)])
    for i in range(1, 10):
        s = -1 + 0.2 * i; ds = 0.2 / (CW if f in "NS" else CD)
        crown.slab(cr, "M_BRONZE", f, s - ds, s + ds, 62.3, 67.2, 0.5)

# --- BILLBOARD CROWN: four leaning panels, one brand each
bbf = Frust(CX, CZ, Y_ROOF, Y_BB, CW, CD, CW + 2.0, CD + 2.0)
inner = Frust(CX, CZ, Y_ROOF, Y_BB, CW - .35, CD - .35, CW + 1.65, CD + 1.65)
BRANDS = {"N": "CHILOZ", "E": "JOKACHI", "S": "SILENT", "W": "BUNNY"}
for f, b in BRANDS.items():
    m = M("BRAND_" + b)
    m.quad("M_BRAND_" + b, bbf.quad(f, -1, 1, Y_ROOF, Y_BB), [(0, 1), (1, 1), (1, 0), (0, 0)])
frame = M("BillboardFrame")
for f in FACES:
    frame.quad("M_STEEL_DARK", inner.quad(f, -1, 1, Y_ROOF, Y_BB)[::-1])             # inward-facing backing
    bbf.slab(frame, "M_STEEL_DARK", f, -1, 1, Y_BB - 0.35, Y_BB, 0.18)               # top rim
    bbf.slab(frame, "M_STEEL_DARK", f, -1, 1, Y_ROOF, Y_ROOF + 0.3, 0.18)            # bottom rim

# --- ROOF DECK: lounge pavilion, service block, masts, beacons
rf = M("RoofDeck")
rf.box("M_CONCRETE", 0, 70.4, -9, 12, 4.0, 6)                                         # lift overrun / plant
rf.box("M_GLASS_PODIUM", 0, 70.0, 4, 16, 3.2, 6)                                      # rooftop lounge (glazed)
rf.box("M_CONCRETE", 0, 71.5, 4, 17, .5, 7)                                           # lounge roof slab
for x in (-8, 8):
    for z in (1, 7): rf.box("M_BRONZE", x, 70.0, z, .3, 3.2, .3)
for x in (-4.5, 4.5):
    rf.box("M_STEEL_DARK", x, 76.9, -9, .3, 9.0, .3)                                  # masts, top at 81.4
    rf.box("M_BEACON_RED", x, 81.55, -9, .5, .3, .5)
rf.box("M_STEEL_DARK", 0, 79.0, -9, 9, .12, .12)

# --- EXTERIOR LIGHTING: lamp bars at the billboard top edge
lt = M("ExteriorLights")
for f in FACES:
    o = OUTWARD[f]
    for s in (-0.55, 0.0, 0.55):
        p = bbf.pt(f, s, Y_BB) + o * 0.9 + V(0, 0.1, 0)
        size = (3.0, .2, .35) if f in "NS" else (.35, .2, 3.0)
        lt.box("M_LIGHT_EMISSIVE", p[0], p[1], p[2], *size)

# --- ANCHORS (empty nodes; extras carry meaning) and COLLIDERS (empty nodes with box extras)
def anchor(name, pos, **extras): anchors.append((name, pos, extras))
def collider(name, c, size): colliders.append((name, c, {"type": "box", "size": list(size)}))

anchor("ANCHOR_ENTRANCE_MAIN", (0, 0, 18.0), role="entrance", id="main", facing=[0, 0, 1], triggerRadius=2.5)
anchor("ANCHOR_EXIT_SPAWN_MAIN", (0, 0, 20.5), role="exitSpawn", id="main", facing=[0, 0, 1])
anchor("ANCHOR_ROOFTOP_DECK_CENTER", (0, Y_ROOF, CZ), role="rooftopDeck")
anchor("ANCHOR_ROOFTOP_LOUNGE_DOOR", (0, Y_ROOF, 7.1), role="rooftopAccess", facing=[0, 0, 1])
for f, b in BRANDS.items():
    p = bbf.pt(f, 0, (Y_ROOF + Y_BB) / 2); n = bbf.normal(f)
    anchor("ANCHOR_BRAND_" + b, tuple(p), role="brandDisplay", brand=b, face=f, normal=[round(float(x), 4) for x in n])
anchor("ANCHOR_BEACON_1", (-4.5, 81.55, -9), role="aircraftBeacon"); anchor("ANCHOR_BEACON_2", (4.5, 81.55, -9), role="aircraftBeacon")
collider("COL_PODIUM", (0, 3.6, 0), (56, 7.2, 36))
collider("COL_WING_L", (-36, 1.8, 6), (16, 3.6, 24)); collider("COL_WING_R", (35, 3.6, 1), (14, 7.2, 22))
collider("COL_CORE", (CX, 9.0, CZ), (15, 3.6, 13))
collider("COL_SHAFT", (CX, 36.0, CZ), (29.0, 50.4, 26.0))
collider("COL_CROWN", (CX, 65.0, CZ), (30.8, 7.2, 27.8))
collider("COL_CANOPY_COLUMN_L", (-6.4, 1.95, 24.8), (.7, 3.9, .7)); collider("COL_CANOPY_COLUMN_R", (6.4, 1.95, 24.8), (.7, 3.9, .7))

# ----------------------------------------------------------------------------- materials & textures
IMAGES = {  # key -> (bytes, mime)
    "windows": tex_windows(), "concrete": tex_concrete(), "sign": tex_sign(),
    **{("brand_" + b.lower()): tex_brand(b) for b in BRANDS.values()},
}
MATERIALS = [
    dict(name="M_TOWER_GLASS", base=(0.035, 0.03, 0.028, 1), metal=0.25, rough=0.2, emissive_tex="windows", emissive=(0.5, 0.5, 0.5)),
    dict(name="M_BRONZE", base=(0.50, 0.30, 0.12, 1), metal=0.35, rough=0.45),
    dict(name="M_SPANDREL", base=(0.16, 0.10, 0.07, 1), metal=0.2, rough=0.6),
    dict(name="M_CONCRETE", base=(1, 1, 1, 1), metal=0.0, rough=0.92, base_tex="concrete"),
    dict(name="M_GLASS_PODIUM", base=(0.05, 0.07, 0.09, 1), metal=0.3, rough=0.15, emissive=(0.35, 0.27, 0.16)),
    dict(name="M_GLASS_DOOR", base=(0.08, 0.12, 0.15, 1), metal=0.3, rough=0.1, emissive=(0.30, 0.25, 0.15)),
    dict(name="M_STEEL_DARK", base=(0.08, 0.08, 0.09, 1), metal=0.5, rough=0.5),
    dict(name="M_LIGHT_EMISSIVE", base=(1, 1, 1, 1), metal=0.0, rough=0.5, emissive=(1.0, 0.92, 0.75)),
    dict(name="M_BEACON_RED", base=(1, 0.1, 0.1, 1), metal=0.0, rough=0.5, emissive=(1.0, 0.1, 0.1)),
    dict(name="M_SIGN", base=(1, 1, 1, 1), metal=0.0, rough=0.6, base_tex="sign", emissive_tex="sign", emissive=(0.5, 0.5, 0.5)),
] + [dict(name="M_BRAND_" + b, base=(1, 1, 1, 1), metal=0.0, rough=0.6, base_tex="brand_" + b.lower(),
          emissive_tex="brand_" + b.lower(), emissive=(0.45, 0.45, 0.45)) for b in BRANDS.values()]

# ----------------------------------------------------------------------------- glTF writer
class GLB:
    def __init__(self):
        self.bin = bytearray(); self.views = []; self.acc = []; self.images = []; self.textures = []
        self.mats = []; self.meshes = []; self.nodes = []; self.mat_index = {}; self.tex_index = {}

    def view(self, data, target=None):
        self.bin += b"\0" * ((-len(self.bin)) % 4)
        v = {"buffer": 0, "byteOffset": len(self.bin), "byteLength": len(data)}
        if target: v["target"] = target
        self.bin += data; self.views.append(v); return len(self.views) - 1

    def accessor(self, arr, ctype, typ, target, minmax=False):
        vi = self.view(arr.tobytes(), target)
        a = {"bufferView": vi, "componentType": ctype, "count": int(arr.shape[0]), "type": typ}
        if minmax: a["min"] = arr.min(axis=0).astype(float).tolist(); a["max"] = arr.max(axis=0).astype(float).tolist()
        self.acc.append(a); return len(self.acc) - 1

    def texture(self, key):
        if key in self.tex_index: return self.tex_index[key]
        data, mime = IMAGES[key]
        vi = self.view(data)
        self.images.append({"bufferView": vi, "mimeType": mime, "name": key})
        self.textures.append({"sampler": 0, "source": len(self.images) - 1, "name": key})
        self.tex_index[key] = len(self.textures) - 1; return self.tex_index[key]

    def material(self, m):
        pbr = {"baseColorFactor": list(m["base"]), "metallicFactor": m["metal"], "roughnessFactor": m["rough"]}
        if "base_tex" in m: pbr["baseColorTexture"] = {"index": self.texture(m["base_tex"])}
        d = {"name": m["name"], "pbrMetallicRoughness": pbr}
        if "emissive" in m: d["emissiveFactor"] = list(m["emissive"])
        if "emissive_tex" in m: d["emissiveTexture"] = {"index": self.texture(m["emissive_tex"])}
        self.mats.append(d); self.mat_index[m["name"]] = len(self.mats) - 1

    def add_mesh(self, mesh):
        prims = []
        for mat, p in mesh.prims.items():
            pos = np.array(p["pos"], np.float32); nrm = np.array(p["nrm"], np.float32)
            idx = np.array(p["idx"], np.uint16 if len(pos) < 65535 else np.uint32)
            at = {"POSITION": self.accessor(pos, 5126, "VEC3", 34962, True), "NORMAL": self.accessor(nrm, 5126, "VEC3", 34962)}
            if p["hasuv"]: at["TEXCOORD_0"] = self.accessor(np.array(p["uv"], np.float32), 5126, "VEC2", 34962)
            ia = self.accessor(idx.reshape(-1, 1), 5123 if idx.dtype == np.uint16 else 5125, "SCALAR", 34963)
            prims.append({"attributes": at, "indices": ia, "material": self.mat_index[mat], "mode": 4})
        self.meshes.append({"name": mesh.name, "primitives": prims}); return len(self.meshes) - 1

    def node(self, name, mesh=None, children=None, t=None, extras=None):
        n = {"name": name}
        if mesh is not None: n["mesh"] = mesh
        if children: n["children"] = children
        if t is not None: n["translation"] = [float(x) for x in t]
        if extras: n["extras"] = extras
        self.nodes.append(n); return len(self.nodes) - 1

g = GLB()
g.views.clear()
for m in MATERIALS: g.material(m)
mesh_idx = {k: g.add_mesh(v) for k, v in meshes.items()}
sampler = {"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}

def n_of(name): return g.node(name, mesh=mesh_idx[name])
body = [n_of(n) for n in ("Podium", "Entrance", "Transfer", "Shaft", "Crown", "RoofDeck", "ExteriorLights")]
bb_nodes = [n_of("BRAND_" + b) for b in BRANDS.values()] + [n_of("BillboardFrame")]
billboards = g.node("Billboards", children=bb_nodes)
anchor_nodes = [g.node(n, t=p, extras=e) for n, p, e in anchors]
collider_nodes = [g.node(n, t=c, extras=e) for n, c, e in colliders]
anchors_g = g.node("Anchors", children=anchor_nodes)
colliders_g = g.node("Colliders", children=collider_nodes, extras={"note": "Empty nodes. Read extras.size as a box (metres) centred on the node; not meant to be rendered."})

# stats
allpos = np.concatenate([np.array(p["pos"]) for m in meshes.values() for p in m.prims.values()])
tris = sum(len(p["idx"]) // 3 for m in meshes.values() for p in m.prims.values())
verts = sum(len(p["pos"]) for m in meshes.values() for p in m.prims.values())
bmin, bmax = allpos.min(0).round(2).tolist(), allpos.max(0).round(2).tolist()

root_extras = {"name": "CHILOZ TOWER", "version": "exterior_v1", "units": "m", "up": "+Y", "front": "+Z",
               "origin": "centre of podium footprint at ground level", "floorHeight": FLOOR_H, "roofDeckY": round(Y_ROOF, 3),
               "author": "JOKACHI Labs"}
root = g.node("CHILOZ_TOWER", children=body + [billboards, anchors_g, colliders_g], extras=root_extras)

doc = {"asset": {"version": "2.0", "generator": "JOKACHI Labs build_exterior_v1.py", "extras": root_extras},
       "scene": 0, "scenes": [{"name": "CHILOZ_TOWER", "nodes": [root]}], "nodes": g.nodes, "meshes": g.meshes,
       "materials": g.mats, "textures": g.textures, "images": g.images, "samplers": [sampler],
       "buffers": [{"byteLength": len(g.bin)}], "bufferViews": g.views, "accessors": g.acc}

js = json.dumps(doc, separators=(",", ":")).encode(); js += b" " * ((-len(js)) % 4)
bn = bytes(g.bin) + b"\0" * ((-len(g.bin)) % 4)
glb = struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(js) + 8 + len(bn)) + struct.pack("<I4s", len(js), b"JSON") + js + struct.pack("<I4s", len(bn), b"BIN\0") + bn

os.makedirs(OUT, exist_ok=True)
with open(os.path.join(OUT, GLB_NAME), "wb") as fh: fh.write(glb)

floors = [{"floor": i, "yBottom": round(i * FLOOR_H, 3), "yTop": round((i + 1) * FLOOR_H, 3)} for i in range(20)]
meta = {
    "file": GLB_NAME, "sizeBytes": len(glb), "triangles": tris, "vertices": verts, "meshes": len(g.meshes), "materials": len(g.mats),
    "textures": {k: {"bytes": len(v[0]), "mime": v[1]} for k, v in IMAGES.items()},
    "units": "m", "up": "+Y", "front": "+Z", "bounds": {"min": bmin, "max": bmax},
    "floorHeight": FLOOR_H, "roofDeckY": round(Y_ROOF, 3), "levels": floors,
    "layout": {"podium": "floors 0-1, 56 x 36 m", "transferLevel": "floor 2", "shaft": "floors 3-16 (14 floors), tapered 23x20 m to 29x26 m",
               "crown": "floors 17-18", "roofDeck": "floor 19 level (y=68.4)", "shaftCentreXZ": [CX, CZ]},
    "nodes": {"meshes": list(meshes.keys()), "anchors": [a[0] for a in anchors], "colliders": [c[0] for c in colliders]},
    "brandMeshes": {"CHILOZ": "BRAND_CHILOZ (+Z)", "JOKACHI": "BRAND_JOKACHI (+X)", "SILENT": "BRAND_SILENT (-Z)", "BUNNY": "BRAND_BUNNY (-X)"},
    "tuning": {"M_TOWER_GLASS.emissiveIntensity": "0 day, 1-2 night", "M_BRAND_*.emissiveIntensity": "0.3 day, 1 night",
               "M_LIGHT_EMISSIVE": "off by day, on at night"},
}
with open(os.path.join(OUT, "exterior_v1.meta.json"), "w") as fh: json.dump(meta, fh, indent=2)
print(f"OK  {GLB_NAME}: {len(glb)/1024:.0f} KB, {tris} tris, {verts} verts, {len(g.mats)} materials, {len(g.meshes)} meshes")
print("bounds", bmin, bmax)
