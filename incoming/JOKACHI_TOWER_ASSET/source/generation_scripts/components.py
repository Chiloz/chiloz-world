"""JOKACHI TOWER - reusable components: ELEVATOR, STAIRWELL, DOORS, INTERIOR_COMPONENTS."""
from common import *
from interior import *

def empty(name, coll, loc=(0, 0, 0), parent=None):
    e = bpy.data.objects.new(name, None); coll.objects.link(e); e.location = conv(loc)
    if parent: e.parent = parent
    return e

def build_elevator(coll):
    objs = []
    cx, cz = ELEV_CAR_CENTER
    car = MB('ELEVATOR_CAR')
    iw = 1.3; H = 2.6; t = 0.2       # interior half-width, interior height, wall thickness
    # floor, ceiling, walls (local origin: centre of car floor)
    car.box((0, -0.1, 0), (3.0, 0.2, 3.0), 'JT_Titanium_Dark', mats={'py': 'JT_Stone_Graphite'})
    car.box((0, H + 0.1, 0), (3.0, 0.2, 3.0), 'JT_Titanium_Dark')
    car.box((0, H - 0.01, 0), (1.8, 0.02, 1.8), 'JT_Light_White', mats={'py': None, 'ny': 'JT_Light_White', 'px': None, 'nx': None, 'pz': None, 'nz': None})
    car.box((0, H / 2, -1.4), (3.0, H, t), 'JT_Core_Wall')                       # back wall
    car.box((0, H / 2, -1.39 + 0.12), (2.0, 1.8, 0.02), 'JT_Hex_Screen')
    car.box((-1.4, H / 2, 0), (t, H, 3.0), 'JT_Core_Wall'); car.box((1.4, H / 2, 0), (t, H, 3.0), 'JT_Core_Wall')
    car.box((-1.2, H / 2, 1.4), (0.6, H, t), 'JT_Core_Wall') ; car.box((1.2, H / 2, 1.4), (0.6, H, t), 'JT_Core_Wall')   # front returns
    car.box((0, H - 0.1, 1.4), (1.8, 0.2, t), 'JT_Core_Wall'); car.box((0, 0.05, 1.4), (1.8, 0.1, t), 'JT_Titanium')      # lintel + sill
    for sg in (-1, 1):
        car.box((sg * 0.93, H / 2, 1.5), (0.06, H, 0.05), 'JT_Gold_Champagne')
    car.box((0, H - 0.1, 1.5), (1.92, 0.06, 0.05), 'JT_Gold_Champagne')
    for sg in (-1, 1):                                                              # handrails
        car.bar((sg * 1.27, 0.95, -1.1), (sg * 1.27, 0.95, 0.5), 0.05, 0.05, 'JT_Gold_Champagne') if sg < 0 else car.bar((1.27, 0.95, -1.1), (1.27, 0.95, 0.2), 0.05, 0.05, 'JT_Gold_Champagne')
    car.bar((-1.0, 0.95, -1.33), (1.0, 0.95, -1.33), 0.05, 0.05, 'JT_Gold_Champagne')
    # control panel with 26 buttons (G, 1..24, R) on the right wall, 2 columns x 13 rows
    car.box((1.285, 1.45, 0.85), (0.03, 1.55, 0.62), 'JT_Titanium_Dark')
    for i in range(26):
        col, row = i % 2, i // 2
        car.box((1.265, 0.85 + row * 0.095, 0.69 + col * 0.32), (0.02, 0.06, 0.06), 'JT_Light_White' if i else 'JT_Light_Warm')
    car.box((0, H - 0.25, 1.36), (0.6, 0.18, 0.02), 'JT_Light_Blue')              # floor indicator
    carobj = car.build(coll, loc=(cx, 0, cz), name='ELEVATOR_CAR'); objs.append(carobj)
    for sgn, nm in ((-1, 'L'), (1, 'R')):                                           # car doors (parented, slide on X)
        d = MB('ELEVATOR_CAR_DOOR_' + nm); d.box((0, 0, 0), (0.89, 2.4, 0.06), 'JT_Titanium'); d.box((0, 0, 0.035), (0.04, 2.2, 0.01), 'JT_Gold_Champagne')
        o = d.build(coll, loc=(sgn * 0.45, 1.2, 1.5), name='ELEVATOR_CAR_DOOR_' + nm); o.parent = carobj; objs.append(o)
    top = level(25) + CLEAR + 0.4
    r = MB('ELEVATOR_RAILS')
    for x in (ELEV_IN['x0'] + 0.12, ELEV_IN['x1'] - 0.12):
        r.box((x, top / 2 - 1.0, cz), (0.1, top + 2.0, 0.14), 'JT_Titanium')
    # pit
    r.box((-1.9, -1.3, cz), (3.4, 0.2, 3.4), 'JT_Concrete')
    for dx in (-0.8, 0.8): r.frustum((cx + dx, -1.2, cz), 0.2, 0.14, 0.9, 8, 'JT_Titanium_Dark')   # buffers
    objs.append(r.build(coll, name='ELEVATOR_RAILS_PIT'))
    return objs

def build_stairwell(coll):
    objs = []
    for H, name, dx in ((FLOOR_H, 'STAIRWELL_STOREY', 0.0), (GROUND_H, 'STAIRWELL_GROUND', 16.0)):
        S = MB(name)
        build_stairs(S, H)
        for (nme, x0, x1, z0, z1, y0, y1, m) in core_boxes(H):
            if nme in ('right', 'back', 'partition', 'front_M', 'front_R', 'stair_lintel', 'stair_sill'):
                S.box(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), m)
        # slab at the arrival landing (south zone) so the module stands alone
        S.box(((STAIR_IN['x0'] + STAIR_IN['x1']) / 2, -0.2, (STAIR_ARRIVE_Z + STAIR_IN['z1']) / 2), (STAIR_IN['x1'] - STAIR_IN['x0'], 0.4, STAIR_IN['z1'] - STAIR_ARRIVE_Z), 'JT_Concrete', mats={'py': 'JT_Stone_Graphite'})
        o = S.build(coll, loc=(dx, 0, 0), name=name); objs.append(o)
    return objs

def door_group(coll, name, loc):
    return empty(name, coll, loc)

def build_doors(coll):
    objs = []
    e, s = ELEV_DOOR, STAIR_DOOR
    # 1 elevator landing door set
    g = door_group(coll, 'DOOR_ELEVATOR_LANDING', (0, 0, 0)); objs.append(g)
    fr = MB('DOOR_ELEVATOR_LANDING_FRAME')
    fr.box((-e['w'] / 2 - 0.06, e['h'] / 2, 0), (0.12, e['h'], 0.1), 'JT_Gold_Champagne'); fr.box((e['w'] / 2 + 0.06, e['h'] / 2, 0), (0.12, e['h'], 0.1), 'JT_Gold_Champagne')
    fr.box((0, e['h'] + 0.06, 0), (e['w'] + 0.24, 0.12, 0.1), 'JT_Gold_Champagne'); fr.box((0, -0.05, 0), (e['w'] + 0.24, 0.1, 0.3), 'JT_Titanium')
    o = fr.build(coll, name='DOOR_ELEVATOR_LANDING_FRAME'); o.parent = g; objs.append(o)
    for sgn, nm in ((-1, 'L'), (1, 'R')):
        d = MB('DOOR_ELEVATOR_LANDING_' + nm); d.box((0, 0, 0), (e['w'] / 2 - 0.01, e['h'], 0.07), 'JT_Titanium'); d.box((0, 0, 0.04), (0.04, e['h'] - 0.2, 0.01), 'JT_Gold_Champagne')
        o = d.build(coll, loc=(sgn * e['w'] / 4, e['h'] / 2, 0), name='DOOR_ELEVATOR_LANDING_' + nm); o.parent = g; objs.append(o)
    # 2 stair / roof-access door
    g = door_group(coll, 'DOOR_STAIR', (6, 0, 0)); objs.append(g)
    fr = MB('DOOR_STAIR_FRAME')
    fr.box((-s['w'] / 2 - 0.06, s['h'] / 2, 0), (0.12, s['h'], 0.1), 'JT_Gold_Champagne'); fr.box((s['w'] / 2 + 0.06, s['h'] / 2, 0), (0.12, s['h'], 0.1), 'JT_Gold_Champagne'); fr.box((0, s['h'] + 0.06, 0), (s['w'] + 0.24, 0.12, 0.1), 'JT_Gold_Champagne')
    o = fr.build(coll, name='DOOR_STAIR_FRAME'); o.parent = g; objs.append(o)
    d = MB('DOOR_STAIR_LEAF'); d.box((s['w'] / 2, 0, 0), (s['w'] - 0.02, s['h'], 0.06), 'JT_Titanium_Dark'); d.box((s['w'] - 0.2, 0, 0.035), (0.04, 0.3, 0.02), 'JT_Gold_Champagne')
    o = d.build(coll, loc=(-s['w'] / 2, s['h'] / 2, 0), name='DOOR_STAIR_LEAF'); o.parent = g; objs.append(o)   # origin on hinge edge
    # 3 main entrance (double glass)
    g = door_group(coll, 'DOOR_ENTRANCE_MAIN', (12, 0, 0)); objs.append(g)
    fr = MB('DOOR_ENTRANCE_MAIN_FRAME')
    fr.box((-2.3, 1.7, 0), (0.2, 3.4, 0.25), 'JT_Gold_Champagne'); fr.box((2.3, 1.7, 0), (0.2, 3.4, 0.25), 'JT_Gold_Champagne'); fr.box((0, 3.5, 0), (4.8, 0.2, 0.25), 'JT_Gold_Champagne')
    o = fr.build(coll, name='DOOR_ENTRANCE_MAIN_FRAME'); o.parent = g; objs.append(o)
    for sgn, nm in ((-1, 'L'), (1, 'R')):
        d = MB('DOOR_ENTRANCE_MAIN_' + nm)
        d.box((-sgn * 1.05, 0, 0), (2.1, 3.3, 0.06), 'JT_Glass_Interior'); d.box((-sgn * 1.05, 1.62, 0), (2.1, 0.08, 0.1), 'JT_Gold_Champagne'); d.box((-sgn * 1.05, -1.62, 0), (2.1, 0.08, 0.1), 'JT_Gold_Champagne')
        d.box((-sgn * 2.02, 0, 0), (0.08, 3.3, 0.1), 'JT_Gold_Champagne'); d.box((-sgn * 0.08, 0, 0), (0.08, 3.3, 0.1), 'JT_Gold_Champagne'); d.box((-sgn * 0.3, 0, 0.09), (0.05, 1.2, 0.05), 'JT_Gold_Champagne')
        o = d.build(coll, loc=(sgn * 2.2, 1.65, 0), name='DOOR_ENTRANCE_MAIN_' + nm); o.parent = g; objs.append(o)     # origin on hinge edge
    return objs

def build_interior_components(coll):
    objs = []
    def put(mb, name, x):
        o = mb.build(coll, loc=(x, 0, 0), name=name); objs.append(o)
    m = MB('COMP_COLUMN'); m.frustum((0, 0, 0), 0.34, 0.30, CLEAR, 8, 'JT_Titanium', rot=math.pi / 8); m.frustum((0, 0, 0), 0.42, 0.42, 0.25, 8, 'JT_Gold_Champagne', rot=math.pi / 8); m.frustum((0, CLEAR - 0.25, 0), 0.40, 0.40, 0.25, 8, 'JT_Gold_Champagne', rot=math.pi / 8); put(m, 'COMP_COLUMN', 0)
    m = MB('COMP_BOLLARD'); m.box((0, 0.5, 0), (0.22, 1.0, 0.22), 'JT_Titanium_Dark'); m.box((0, 1.05, 0), (0.26, 0.1, 0.26), 'JT_Light_Blue'); put(m, 'COMP_BOLLARD', 2)
    m = MB('COMP_HEX_PANEL'); m.box((0, 1.0, 0), (2.2, 2.0, 0.12), 'JT_Titanium_Dark'); m.add([(-1.05, 0.05, 0.065), (1.05, 0.05, 0.065), (1.05, 1.95, 0.065), (-1.05, 1.95, 0.065)], 'JT_Hex_Screen', want=(0, 0, 1), uvs=[(0, 0), (1.05 * 2 / 1.35, 0), (1.05 * 2 / 1.35, 1.9 / 0.78), (0, 1.9 / 0.78)]); put(m, 'COMP_HEX_PANEL', 4)
    m = MB('COMP_LIGHT_STRIP_4M'); m.box((0, 0, 0), (4.0, 0.03, 0.16), 'JT_Light_White'); put(m, 'COMP_LIGHT_STRIP_4M', 8)
    m = MB('COMP_CALL_PANEL'); m.box((0, 0, 0), (0.18, 0.36, 0.03), 'JT_Titanium_Dark'); m.box((0, 0.08, 0.02), (0.07, 0.07, 0.015), 'JT_Light_Blue'); m.box((0, -0.08, 0.02), (0.07, 0.07, 0.015), 'JT_Light_White'); put(m, 'COMP_CALL_PANEL', 10)
    m = MB('COMP_RECEPTION_DESK'); m.box((0, 0.55, 0), (5.6, 1.1, 1.1), 'JT_Titanium_Dark', mats={'py': 'JT_Stone_Ivory'}); m.box((0, 1.12, 0), (5.8, 0.06, 1.2), 'JT_Gold_Champagne'); put(m, 'COMP_RECEPTION_DESK', 16)
    m = MB('COMP_BALUSTRADE_2M'); m.box((0, 0.55, 0), (2.0, 1.1, 0.04), 'JT_Glass_Interior'); m.box((0, 1.12, 0), (2.04, 0.06, 0.1), 'JT_Gold_Champagne'); put(m, 'COMP_BALUSTRADE_2M', 20)
    m = MB('COMP_EXIT_SIGN'); m.box((0, 0, 0), (0.5, 0.18, 0.03), 'JT_Light_Cyan'); put(m, 'COMP_EXIT_SIGN', 22)
    return objs
