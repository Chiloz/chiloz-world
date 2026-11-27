"""sg_pedestal.py - tiered obsidian plinth, gold mouldings, dentils, framed panels, engraved plates."""
import bpy, bmesh, math, os
from mathutils import Vector, Matrix
from sg_common import *

HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else ""
FONTS = [os.path.join(HERE, "fonts", f) for f in ("Cinzel-Bold.ttf", "Cinzel-Regular.ttf")] + [
    "C:/Windows/Fonts/BOD_B.TTF", "C:/Windows/Fonts/georgiab.ttf", "C:/Windows/Fonts/timesbd.ttf",
    "/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf",
    "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf", "/Library/Fonts/Georgia Bold.ttf"]

def _font():
    for p in FONTS:
        if os.path.exists(p):
            try: return bpy.data.fonts.load(p)
            except Exception: pass
    return None

def _bevel(ob, w, seg=2):
    m = ob.modifiers.new("Bevel", 'BEVEL'); m.width = w; m.segments = seg
    m.limit_method = 'ANGLE'; m.angle_limit = math.radians(35)

def engrave_plate(name, text, size_xyz, center, facing, col, mats, text_fill=(0.92, 0.55)):
    """Gold plate with `text` cut INTO it (Boolean EXACT, baked).  facing=-1 -> front (-Y), +1 -> rear."""
    sx, sy, sz = size_xyz; cx, cy, cz = center
    tmp = collection("_tmp"); view = bpy.context.view_layer
    bm = bmesh.new(); add_box(bm, cx, cy, cz, sx, sy, sz)
    pm = bpy.data.meshes.new(name + "_src"); bm.to_mesh(pm); bm.free()
    plate = bpy.data.objects.new(name + "_src", pm); tmp.objects.link(plate)

    cu = bpy.data.curves.new(name + "_txt", 'FONT'); cu.body = text; cu.align_x = 'CENTER'; cu.align_y = 'CENTER'
    cu.extrude = 0.006; cu.size = 1.0; cu.space_character = 1.10; cu.resolution_u = 8
    f = _font()
    if f: cu.font = f; cu.font_bold = f
    to = bpy.data.objects.new(name + "_txt", cu); tmp.objects.link(to)
    rot = (math.pi / 2, 0, 0) if facing < 0 else (math.pi / 2, 0, math.pi)
    to.rotation_euler = rot
    view.update(); dg = bpy.context.evaluated_depsgraph_get()
    m0 = bpy.data.meshes.new_from_object(to.evaluated_get(dg), depsgraph=dg)
    xs = [v.co.x for v in m0.vertices]; zs = [v.co.y for v in m0.vertices]     # local text X / Y
    w1, h1 = max(xs) - min(xs), max(zs) - min(zs); bpy.data.meshes.remove(m0)
    k = min(sx * text_fill[0] / w1, sz * text_fill[1] / h1); cu.size = k
    y_mid = cy + (-sy / 2 + 0.008 - 0.004 if facing < 0 else sy / 2 - 0.008 + 0.004)
    to.location = (cx, y_mid, cz)
    view.update(); dg = bpy.context.evaluated_depsgraph_get()
    tm = bpy.data.meshes.new_from_object(to.evaluated_get(dg), depsgraph=dg)
    cutter = bpy.data.objects.new(name + "_cut", tm); cutter.matrix_world = to.matrix_world.copy()
    tm.transform(to.matrix_world); cutter.matrix_world = Matrix.Identity(4); tmp.objects.link(cutter)

    md = plate.modifiers.new("Engrave", 'BOOLEAN'); md.operation = 'DIFFERENCE'; md.object = cutter; md.solver = 'EXACT'
    view.update(); dg = bpy.context.evaluated_depsgraph_get()
    fm = bpy.data.meshes.new_from_object(plate.evaluated_get(dg), depsgraph=dg)
    ok = len(fm.polygons) > 12
    if not ok:
        log("WARNING: boolean engraving failed for", name, "- plate left blank"); fm = bpy.data.meshes.new_from_object(plate.data)
    bm = bmesh.new(); bm.from_mesh(fm); bpy.data.meshes.remove(fm)
    face_y = cy + facing * (sy / 2)                         # outer surface plane
    for fc in bm.faces:                                     # everything below the face = engraving -> patina
        depth = -facing * (fc.calc_center_median().y - face_y)
        fc.material_index = 1 if depth > 0.0015 else 0
    ob = to_object(bm, name, col, mats)
    for o in (plate, to, cutter): bpy.data.objects.remove(o, do_unlink=True)
    for d in (cu, tm, pm): 
        try: bpy.data.curves.remove(d) if isinstance(d, bpy.types.Curve) else bpy.data.meshes.remove(d)
        except Exception: pass
    return ob, ok

def build(M, cols):
    c = cols['pedestal']; stone = M["SG_Obsidian"] if OBSIDIAN_PEDESTAL else M["SG_Gold_Satin"]
    gold = M["SG_Gold_Satin"]; objs = []
    # ── stone body ──
    bm = bmesh.new()
    add_box(bm, 0, 0, 0.025, 2.20, 1.50, 0.050)         # plinth
    add_box(bm, 0, 0, 0.075, 2.06, 1.36, 0.050)         # base
    add_box(bm, 0, 0, 0.215, 1.90, 1.20, 0.200)         # die
    add_box(bm, 0, 0, 0.3375, 1.94, 1.24, 0.015)        # dentil band
    add_box(bm, 0, 0, 0.3925, 2.00, 1.30, 0.015)        # top slab (feet stand on Z = PED_TOP)
    o = to_object(bm, "Pedestal_Stone", c, [stone], smooth=True, split_deg=40); _bevel(o, 0.006); objs.append(o)
    # ── gold mouldings ──
    bm = bmesh.new()
    add_box(bm, 0, 0, 0.110, 2.00, 1.30, 0.020)         # lower fillet
    add_box(bm, 0, 0, 0.3225, 1.96, 1.26, 0.015)        # upper fillet
    add_box(bm, 0, 0, 0.3675, 2.04, 1.34, 0.045)        # crown moulding
    for sx in (-1, 1):
        for sy in (-1, 1): add_box(bm, sx * 0.890, sy * 0.540, 0.215, 0.140, 0.140, 0.204)   # corner pilasters
    for sy in (-1, 1):                                  # framed panels (front/back)
        yy = sy * 0.606
        for (px, pz, w, h) in ((0, 0.280, 1.40, 0.012), (0, 0.150, 1.40, 0.012), (-0.700, 0.215, 0.012, 0.142), (0.700, 0.215, 0.012, 0.142)):
            add_box(bm, px, yy, pz, w, 0.012, h)
    for sx in (-1, 1):                                  # framed panels (sides)
        xx = sx * 0.956
        for (py, pz, w, h) in ((0, 0.280, 0.76, 0.012), (0, 0.150, 0.76, 0.012), (-0.380, 0.215, 0.012, 0.142), (0.380, 0.215, 0.012, 0.142)):
            add_box(bm, xx, py, pz, 0.012, w, h)
    o = to_object(bm, "Pedestal_GoldTrim", c, [gold], split_deg=40); _bevel(o, 0.003); objs.append(o)
    # ── dentils ──
    bm = bmesh.new(); n = 0
    for i in range(int(1.90 / 0.050)):
        x = -0.95 + 0.025 + i * 0.050
        for sy in (-1, 1): add_box(bm, x, sy * 0.632, 0.3375, 0.028, 0.016, 0.016); n += 1
    for i in range(int(1.20 / 0.050)):
        y = -0.60 + 0.025 + i * 0.050
        for sx in (-1, 1): add_box(bm, sx * 0.972, y, 0.3375, 0.016, 0.028, 0.016); n += 1
    objs.append(to_object(bm, "Pedestal_Dentils", cols['decor'], [gold], split_deg=40))
    # ── engraved plates ──
    ob, ok = engrave_plate("Pedestal_Nameplate", PLATE_TEXT, (1.22, 0.016, 0.110), (0, -0.60 - 0.002, 0.215), -1, c,
                           [M["SG_Gold_Polished"], M["SG_Gold_Antique"]]); objs.append(ob)
    if BRAND_PLAQUE:
        ob, _ = engrave_plate("Pedestal_BrandPlate", BRAND_TEXT, (0.70, 0.012, 0.060), (0, 0.60 + 0.002, 0.215), +1, c,
                              [M["SG_Gold_Polished"], M["SG_Gold_Antique"]], text_fill=(0.88, 0.55)); objs.append(ob)
    tmp = bpy.data.collections.get("_tmp")
    if tmp: bpy.data.collections.remove(tmp)
    return objs
