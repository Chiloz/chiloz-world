"""JOKACHI TOWER - master build: builds every asset in Blender, exports GLBs, writes metadata, saves the .blend.
Run:  python build_all.py   (needs `bpy` 5.x, numpy; textures generated first by textures.py)"""
import sys, os, json, time, shutil
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
from interior import *
from exterior import build_exterior
from components import *
from collision import *
from exp import export_glb
from glbinfo import load, tris

STATS = {}
def rec(key, path, extra=None):
    j = load(path)
    STATS[key] = dict(file=os.path.relpath(path, PKG), bytes=os.path.getsize(path), tris=tris(j), nodes=len(j['nodes']), meshes=len(j['meshes']),
                      materials=len(j.get('materials', [])), images=len(j.get('images', [])), **(extra or {}))

def shift(objs, dx=0, dy=0, dz=0):
    """Move root objects by a glTF-space offset (used only to lay assets out inside the .blend after export)."""
    for o in objs:
        if o.parent is None: o.location = (o.location.x + dx, o.location.y - dz, o.location.z + dy)

t0 = time.time()
reset_scene()
root = bpy.context.scene.collection
C_EXT = new_coll('EXTERIOR'); C_FL = new_coll('INTERIORS'); C_CO = new_coll('COMPONENTS'); C_COL = new_coll('COLLISION')

# ---------------------------------------------------------------- exterior + LODs
for d, nm in ((2, 'JOKACHI_TOWER_EXTERIOR'), (1, 'JOKACHI_TOWER_LOD1'), (0, 'JOKACHI_TOWER_LOD2')):
    cc = new_coll(nm, C_EXT)
    objs = build_exterior(cc, d, {2: '', 1: '_LOD1', 0: '_LOD2'}[d])
    p = '%s/exterior/%s.glb' % (PKG, nm)
    export_glb(objs, p); rec(nm, p)
    if d == 2:
        xs = []; 
        for o in objs:
            for v in o.bound_box:
                w = o.matrix_world @ Vector(v); xs.append((w.x, w.z, -w.y))
        bb = [[min(a[i] for a in xs) for i in range(3)], [max(a[i] for a in xs) for i in range(3)]]
        STATS['exterior_bounds'] = [[round(c, 2) for c in bb[0]], [round(c, 2) for c in bb[1]]]
    if d != 2:
        cc.hide_viewport = True; cc.hide_render = True
print('exterior done', round(time.time() - t0, 1))

# ---------------------------------------------------------------- exterior collision
cc = new_coll('EXTERIOR_COLLISION', C_COL)
objs = build_exterior_collision(cc)
p = PKG + '/collision/EXTERIOR_COLLISION.glb'; export_glb(objs, p); rec('EXTERIOR_COLLISION', p)
cc.hide_viewport = True; cc.hide_render = True

# ---------------------------------------------------------------- levels
LEVELS = []
for n in range(0, 26):
    cc = new_coll(level_file(n), C_FL)
    objs, meta = build_level(n, cc)
    p = '%s/interiors/%s.glb' % (PKG, level_file(n)); export_glb(objs, p); rec(level_file(n), p)
    shift(objs, 0, level(n), 0)
    cl = new_coll(level_file(n) + '_COLLISION', C_COL)
    cobjs = build_level_collision(n, cl)
    p2 = '%s/collision/INTERIOR_COLLISION/%s_COLLISION.glb' % (PKG, level_file(n)); export_glb(cobjs, p2); rec(level_file(n) + '_COLLISION', p2)
    shift(cobjs, 0, level(n), 0); cl.hide_viewport = True; cl.hide_render = True
    meta['collision_glb'] = 'collision/INTERIOR_COLLISION/%s_COLLISION.glb' % level_file(n)
    meta['tris'] = STATS[level_file(n)]['tris']; meta['bytes'] = STATS[level_file(n)]['bytes']
    LEVELS.append(meta)
print('levels done', round(time.time() - t0, 1))

# ---------------------------------------------------------------- components
for fn, builder in (('ELEVATOR', build_elevator), ('STAIRWELL', build_stairwell), ('DOORS', build_doors), ('INTERIOR_COMPONENTS', build_interior_components)):
    cc = new_coll(fn, C_CO)
    objs = builder(cc)
    p = '%s/components/%s.glb' % (PKG, fn); export_glb(objs, p); rec(fn, p)
    shift(objs, 90, 0, 0)

# ---------------------------------------------------------------- metadata
tower_top = level(25) + 25.0
ap = plate(0)[2] * math.cos(math.pi / SEG)
e, s = ELEV_DOOR, STAIR_DOOR
floors = []
for m in LEVELS:
    n = m['number']; cx, cz, R = plate(n); H = m['clear_height']; gR = R - 0.05
    rmin = core_clear((cx, cz, R))
    lights = []
    for r in sorted({round(rmin + 1.5, 1), round(gR * 0.62, 1), round(gR - 3.0, 1)}):
        if r < rmin or r > gR - 1: continue
        for k in range(8):
            th = k * math.pi / 4 + math.pi / 8
            lights.append([round(cx + r * math.sin(th), 2), round(H - 0.3, 2), round(cz + r * math.cos(th), 2)])
    floors.append(dict(
        id=m['id'], number=n, label=m['label'], glb=m['glb'], collision_glb=m['collision_glb'], environment_id='JT_ENV_' + m['id'][3:],
        style=m['style'], elevation_y=m['elevation_y'], floor_to_floor=(GROUND_H if n == 0 else FLOOR_H), clear_height=H, slab_thickness=SLAB,
        plate=m['plate'], gross_area_m2=m['gross_area_m2'], open_area_m2=m['open_area_m2'],
        interior_bounds_local=dict(min=[round(cx - R, 2), 0.0, round(cz - R, 2)], max=[round(cx + R, 2), H, round(cz + R, 2)]),
        entrance=dict(
            kind='main_entrance' if n == 0 else ('elevator_or_stairs' if n < 25 else 'elevator_or_stairs_roof_access'),
            position=[0.0, 0.0, round(ap, 3)] if n == 0 else [e['cx'], 0.0, -1.0],
            doorway_width=4.4 if n == 0 else e['w'], doorway_height=3.4 if n == 0 else e['h']),
        elevator_exit=dict(position=[e['cx'], 0.0, 0.4], facing=[0, 0, 1], door_centre=[e['cx'], e['h'] / 2, -1.2], door_width=e['w'], door_height=e['h'], car_stop_y=m['elevation_y']),
        stair_exit=dict(position=[s['cx'], 0.0, 0.4], facing=[0, 0, 1], door_centre=[s['cx'], s['h'] / 2, -1.2], door_width=s['w'], door_height=s['h'],
                        arrival_inside_shaft=[s['cx'], 0.0, -2.1], stair_up_rise=(GROUND_H if n == 0 else FLOOR_H) if n < 25 else None),
        main_entrance_interior_spawn=[0.0, 0.0, round(ap - 2.5, 3)] if n == 0 else None,
        suggested_light_positions=lights, column_positions_xz=m['column_positions_xz'],
        tris=m['tris'], bytes=m['bytes']))
json.dump(floors, open(PKG + '/metadata/floors.json', 'w'), indent=1)

dims = [dict(id=f['id'], number=f['number'], elevation_y=f['elevation_y'], clear_height=f['clear_height'], shape=f['plate']['shape'], centre_xz=f['plate']['centre_xz'],
             circumradius=f['plate']['circumradius'], apothem=f['plate']['apothem'], glass_line_circumradius=f['plate']['glass_line_circumradius'],
             bounds_x=f['plate']['x_range'], bounds_z=f['plate']['z_range'], gross_area_m2=f['gross_area_m2'], open_area_m2=f['open_area_m2']) for f in floors]
json.dump(dict(units='metres', note='Plan is a regular 32-gon (circumradius = polygon vertex radius). Vertex k is at angle (pi/32 + 2*pi*k/32) from +Z toward +X. '
                'Core footprint (all levels, identical): x[-4,4] z[-8,-1].', core=dict(x=[-4.0, 4.0], z=[-8.0, -1.0], elevator_shaft_interior=ELEV_IN, stair_shaft_interior=STAIR_IN), levels=dims),
          open(PKG + '/metadata/floor_dimensions.json', 'w'), indent=1)

inter = dict(coordinate_system='glTF/Three.js: +Y up, +Z front. Local interior coordinates (origin = tower plan centre, y=0 = walking surface). World = tower_origin + (x, y + elevation_y, z).',
             common=dict(elevator=dict(door_centre_local=[e['cx'], e['h'] / 2, -1.2], door_width=e['w'], door_height=e['h'], car_centre_xz=list(ELEV_CAR_CENTER), car_size=[3.0, 2.6, 3.0],
                                       shaft_interior=ELEV_IN, call_button_local=[-0.65, 1.1, -0.985], exit_spawn_local=[e['cx'], 0.0, 0.4]),
                         stairs=dict(door_centre_local=[s['cx'], s['h'] / 2, -1.2], door_width=s['w'], door_height=s['h'], exit_spawn_local=[s['cx'], 0.0, 0.4],
                                     arrival_inside_shaft_local=[s['cx'], 0.0, -2.1], flight_x_ranges=[STAIR_FLIGHT_A, STAIR_FLIGHT_B], hinge_node_note='<LEVEL>_STAIR_DOOR origin is on the hinge edge (rotate about Y)')),
             exterior=dict(main_entrance_trigger_world=[0.0, 0.0, round(ap + 3.0, 3)], main_entrance_door_world=[0.0, 1.7, round(ap, 3)], doorway_width=4.4, doorway_height=3.4,
                           note='Exterior collision stops the player at the glass line; place the load trigger ~3 m in front of the door (cave-style).'),
             levels=[dict(id=f['id'], number=f['number'], environment_id=f['environment_id'], elevation_y=f['elevation_y'],
                          elevator_call_button_world=[-0.65, round(f['elevation_y'] + 1.1, 3), -0.985], elevator_door_world=[e['cx'], round(f['elevation_y'] + e['h'] / 2, 3), -1.2],
                          elevator_car_stop_y=f['elevation_y'], stair_door_world=[s['cx'], round(f['elevation_y'] + s['h'] / 2, 3), -1.2],
                          level_sign_world=[0.0, round(f['elevation_y'] + (3.05 if f['number'] else 4.4), 3), -0.985],
                          node_names=dict(landing_door_L=level_file(f['number']) + '_ELEV_LANDING_DOOR_L', landing_door_R=level_file(f['number']) + '_ELEV_LANDING_DOOR_R',
                                          stair_door=level_file(f['number']) + '_STAIR_DOOR', call_panel=level_file(f['number']) + '_ELEV_CALL_PANEL')) for f in floors])
json.dump(inter, open(PKG + '/metadata/interaction_points.json', 'w'), indent=1)

env = dict(schema=1, load_model='one level GLB at a time (like the Chiloz World caves). Exterior GLB is never required by an interior and vice-versa.',
           exterior=dict(id='JT_ENV_EXTERIOR', glb='exterior/JOKACHI_TOWER_EXTERIOR.glb', lods=['exterior/JOKACHI_TOWER_LOD1.glb', 'exterior/JOKACHI_TOWER_LOD2.glb'], collision='collision/EXTERIOR_COLLISION.glb',
                         lod_switch_distance_m=[0, 160, 380]),
           shared_components=dict(elevator='components/ELEVATOR.glb', stairwell='components/STAIRWELL.glb', doors='components/DOORS.glb', kit='components/INTERIOR_COMPONENTS.glb'),
           environments=[dict(environment_id=f['environment_id'], level_id=f['id'], number=f['number'], glb=f['glb'], collision=f['collision_glb'], origin='tower plan centre, y=0 at walking surface',
                              place_in_tower_at=[0, f['elevation_y'], 0], standalone_ok=True, needs_components=['elevator_car (components/ELEVATOR.glb, move on Y between car_stop_y values)'],
                              spawn_from_elevator=f['elevator_exit']['position'], spawn_from_stairs=f['stair_exit']['position'],
                              spawn_from_exterior=f['main_entrance_interior_spawn']) for f in floors])
json.dump(env, open(PKG + '/metadata/environment_manifest.json', 'w'), indent=1)

bld = dict(id='JOKACHI_TOWER', name='JOKACHI TOWER - African Futuristic Technology Headquarters', version='1.0.0', generator='Blender %s (bpy) + Python generation scripts in source/generation_scripts' % bpy.app.version_string,
           units='metres (1 unit = 1 m)', up_axis='+Y (glTF)', front_axis='+Z (main entrance faces +Z)', origin='plan centre of the tower at ground level (0,0,0)',
           angle_convention='theta measured from +Z toward +X',
           occupied_floors=24, numbering='GROUND (level 0, double-height lobby) + FLOOR_01..FLOOR_24 (24 occupied floors) + ROOFTOP deck (level 25, open air)',
           heights=dict(ground_floor_to_floor=GROUND_H, typical_floor_to_floor=FLOOR_H, slab_thickness=SLAB, clear_height_typical=CLEAR, floor_24_elevation=level(24), roof_deck_elevation=level(25),
                        spire_tip=tower_top, total_height_m=tower_top),
           footprint=dict(ground_lobby_circumradius=plate(0)[2], tower_max_extent_xz=STATS['exterior_bounds']),
           plate_schedule={'ground': plate(0), 'floors_1_4': 'R 22.0 -> 19.9 (-0.7/floor)', 'floors_5_15': 'R 17.0 -> 15.0 (-0.2/floor)', 'floors_7_8': 'cantilever circle centre (-2.5,1.5) R 19.9',
                           'floors_16_18': 'cantilever circle centre (-5,1) R 20.2', 'floors_19_24': 'R 13.2 -> 11.9', 'roof': plate(25)},
           core=dict(x=[-4, 4], z=[-8, -1], note='elevator + stair core, identical X/Z on every level'),
           exterior_files=dict(high='exterior/JOKACHI_TOWER_EXTERIOR.glb', lod1='exterior/JOKACHI_TOWER_LOD1.glb', lod2='exterior/JOKACHI_TOWER_LOD2.glb', collision='collision/EXTERIOR_COLLISION.glb'),
           stats=STATS, textures=sorted(os.listdir(TEX)), threejs_target='r128 (no extensions required; alphaMode BLEND for glass; emissive <= 1.0)')
json.dump(bld, open(PKG + '/metadata/building.json', 'w'), indent=1)
json.dump(STATS, open('/home/claude/stats.json', 'w'), indent=1)

# ---------------------------------------------------------------- save .blend
for img in bpy.data.images:
    if img.filepath: 
        try: img.pack()
        except Exception: pass
bpy.ops.wm.save_as_mainfile(filepath=PKG + '/source/JOKACHI_TOWER.blend', compress=True)
print('ALL DONE', round(time.time() - t0, 1), 's')
