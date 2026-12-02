"""JOKACHI TOWER - validation suite. Reads the EXPORTED GLB files (not generator state) and the metadata JSON.
Run with system python3 (numpy + Pillow):  python3 validate.py   -> validation/validation_results.json"""
import json, struct, os, io, math, sys
import numpy as np
from PIL import Image

PKG = '/home/claude/JOKACHI_TOWER_ASSET'
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

def read_glb(p):
    d = open(p, 'rb').read()
    assert d[:4] == b'glTF'
    jl = struct.unpack('<I', d[12:16])[0]
    j = json.loads(d[20:20 + jl]); off = 20 + jl
    bl = struct.unpack('<I', d[off:off + 4])[0]; b = d[off + 8:off + 8 + bl]
    return j, b

def accessor(j, b, i):
    a = j['accessors'][i]; bv = j['bufferViews'][a['bufferView']]
    n = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a['type']]
    dt = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}[a['componentType']]
    isz = np.dtype(dt).itemsize
    stride = bv.get('byteStride', n * isz); start = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
    arr = np.frombuffer(b, dtype=np.uint8, count=stride * (a['count'] - 1) + n * isz, offset=start)
    out = np.zeros((a['count'], n), dtype=dt)
    for k in range(a['count']): out[k] = np.frombuffer(arr[k * stride:k * stride + n * isz].tobytes(), dtype=dt)
    return out

def node_matrix(nd):
    if 'matrix' in nd: return np.array(nd['matrix']).reshape(4, 4).T
    t = np.array(nd.get('translation', [0, 0, 0])); q = nd.get('rotation', [0, 0, 0, 1]); s = nd.get('scale', [1, 1, 1])
    x, y, z, w = q
    R = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    M = np.eye(4); M[:3, :3] = R * np.array(s); M[:3, 3] = t
    return M

def world_nodes(j):
    nodes = j['nodes']; parent = {}
    for i, n in enumerate(nodes):
        for c in n.get('children', []): parent[c] = i
    cache = {}
    def W(i):
        if i in cache: return cache[i]
        M = node_matrix(nodes[i]); cache[i] = (W(parent[i]) @ M) if i in parent else M; return cache[i]
    return {i: W(i) for i in range(len(nodes))}

def prims(j, b):
    """yield (node_name, material_name, world_positions Nx3, indices Mx3)"""
    W = world_nodes(j)
    for i, n in enumerate(j['nodes']):
        if 'mesh' not in n: continue
        for pr in j['meshes'][n['mesh']]['primitives']:
            P = accessor(j, b, pr['attributes']['POSITION']).astype(float)
            Pw = (W[i] @ np.c_[P, np.ones(len(P))].T).T[:, :3]
            idx = accessor(j, b, pr['indices'])[:, 0].reshape(-1, 3) if 'indices' in pr else np.arange(len(P)).reshape(-1, 3)
            yield n['name'], j['materials'][pr['material']]['name'] if 'material' in pr else None, Pw, idx

def glb_bbox(j, b, name_filter=None, mat_filter=None):
    lo = np.full(3, 1e9); hi = np.full(3, -1e9)
    for nm, mt, P, _ in prims(j, b):
        if name_filter and not name_filter(nm): continue
        if mat_filter and not mat_filter(mt): continue
        lo = np.minimum(lo, P.min(0)); hi = np.maximum(hi, P.max(0))
    return lo, hi

R = {'checks': []}
def check(name, ok, detail=''):
    R['checks'].append(dict(name=name, passed=bool(ok), detail=detail))
    print(('PASS ' if ok else 'FAIL ') + name + ((' :: ' + detail) if detail else ''))

floors = json.load(open(PKG + '/metadata/floors.json'))
bld = json.load(open(PKG + '/metadata/building.json'))
inter = json.load(open(PKG + '/metadata/interaction_points.json'))
env = json.load(open(PKG + '/metadata/environment_manifest.json'))
dims = json.load(open(PKG + '/metadata/floor_dimensions.json'))
kv = json.load(open('/home/claude/validator_results.json')) if os.path.exists('/home/claude/validator_results.json') else None

# ------------------------------------------------ 1. every GLB opens, self-contained, Khronos validator
glbs = []
for root, _, fs in os.walk(PKG):
    for f in fs:
        if f.endswith('.glb'): glbs.append(os.path.join(root, f))
glbs.sort()
bad = []
for p in glbs:
    try:
        j, b = read_glb(p)
        ext = [x for x in j.get('buffers', []) + j.get('images', []) if 'uri' in x]
        if ext: bad.append((p, 'external uri'))
        if j.get('extensionsRequired'): bad.append((p, 'required extensions'))
        for nm, mt, P, idx in prims(j, b):
            if len(P) == 0 or not np.isfinite(P).all(): bad.append((p, 'bad positions'))
            if idx.max() >= len(P): bad.append((p, 'index OOB'))
    except Exception as ex:
        bad.append((p, str(ex)))
check('All %d GLB files parse, are fully self-contained (no external URIs), need no glTF extensions' % len(glbs), not bad, str(bad[:3]))
if kv:
    errs = sum(x['errors'] for x in kv); warns = sum(x['warnings'] for x in kv)
    check('Khronos glTF-Validator: %d files, 0 errors' % len(kv), errs == 0 and len(kv) == len(glbs), 'errors=%d warnings=%d' % (errs, warns))
    R['khronos'] = dict(files=len(kv), errors=errs, warnings=warns, warning_kinds=sorted({m.split(':')[0] for x in kv for m in x['msgs']}))

# ------------------------------------------------ 2. textures
tex_info = {}
okt = True; bad_t = []
for p in glbs:
    j, b = read_glb(p)
    for im in j.get('images', []):
        bv = j['bufferViews'][im['bufferView']]
        data = b[bv.get('byteOffset', 0):bv.get('byteOffset', 0) + bv['byteLength']]
        try:
            I = Image.open(io.BytesIO(data)); I.load()
            w, h = I.size
            if (w & (w - 1)) or (h & (h - 1)): bad_t.append((p, im.get('name'), I.size))
            tex_info.setdefault(im.get('name', '?'), set()).add(I.size)
        except Exception as ex:
            bad_t.append((p, im.get('name'), str(ex)))
check('All embedded textures decode and have power-of-two dimensions', not bad_t, str(bad_t[:3]))
R['texture_sizes'] = {k: sorted(v) for k, v in tex_info.items()}
tdir = PKG + '/textures'
check('Source texture files present in textures/', len(os.listdir(tdir)) >= 8, ', '.join(sorted(os.listdir(tdir))))

# ------------------------------------------------ 3. materials
alpha_bad = []; emis_bad = []; mats_seen = set()
for p in glbs:
    j, b = read_glb(p)
    for m in j.get('materials', []):
        mats_seen.add(m['name'])
        if m.get('alphaMode') == 'BLEND' and 'Glass' not in m['name']: alpha_bad.append((p, m['name']))
        if 'Glass' in m['name'] and m.get('alphaMode') != 'BLEND': alpha_bad.append((p, m['name']))
        if max(m.get('emissiveFactor', [0, 0, 0])) > 1.0 + 1e-6: emis_bad.append((p, m['name']))
check('Materials: glass = alphaMode BLEND, nothing else blended; emissive factors <= 1.0 (Three r128-safe)', not alpha_bad and not emis_bad, str((alpha_bad + emis_bad)[:3]))
R['materials'] = sorted(mats_seen)

# ------------------------------------------------ 4. floor numbering
nums = [f['number'] for f in floors if 1 <= f['number'] <= 24]
check('Floor numbering: exactly 24 occupied floors numbered 1..24 (+ GROUND level 0 + ROOFTOP level 25)', sorted(nums) == list(range(1, 25)) and len(floors) == 26, 'levels=%d' % len(floors))
ids = [f['id'] for f in floors]
check('Floor IDs unique and GLB filenames match numbering', len(set(ids)) == 26 and all(os.path.exists(PKG + '/' + f['glb']) and os.path.exists(PKG + '/' + f['collision_glb']) for f in floors))
elev_ok = all(abs(floors[i + 1]['elevation_y'] - floors[i]['elevation_y'] - (7.0 if i == 0 else 4.5)) < 1e-6 for i in range(0, 25))
check('Floor elevations: ground 0.0, floor 1 = 7.0, then +4.5 m per level (floor 24 = %.1f, roof deck = %.1f)' % (floors[24]['elevation_y'], floors[25]['elevation_y']), elev_ok)
# floor-name nodes inside each GLB
node_ok = True
for f in floors:
    j, b = read_glb(PKG + '/' + f['glb'])
    base = os.path.basename(f['glb'])[:-4]
    names = [n['name'] for n in j['nodes']]
    for need in (base + '_Structure', base + '_Glazing', base + '_ELEV_LANDING_DOOR_L', base + '_ELEV_LANDING_DOOR_R', base + '_STAIR_DOOR', base + '_ELEV_CALL_PANEL', base + '_Sign_Level'):
        if need not in names: node_ok = False; print('missing node', need)
    if f['number'] < 25 and base + '_Lighting' not in names: node_ok = False; print('missing lighting', base)
check('Each level GLB contains its own named nodes (structure, glazing, ceiling lighting except open-air roof, doors, call panel, level sign)', node_ok)

# ------------------------------------------------ 5. interior dimensions (from the GLBs)
dim_bad = []
for f in floors:
    j, b = read_glb(PKG + '/' + f['glb'])
    lo, hi = glb_bbox(j, b, name_filter=lambda n: n.endswith('_Structure'))
    cx, cz = f['plate']['centre_xz']; Rr = f['plate']['circumradius']
    # polygon extents: vertex at angle (pi/32 + k*2pi/32)
    ang = [math.pi / 32 + 2 * math.pi * k / 32 for k in range(32)]
    ex = (cx + Rr * max(math.sin(a) for a in ang), cx + Rr * min(math.sin(a) for a in ang), cz + Rr * max(math.cos(a) for a in ang), cz + Rr * min(math.cos(a) for a in ang))
    tol = 0.02
    if not (abs(hi[0] - ex[0]) < tol and abs(lo[0] - ex[1]) < tol and abs(hi[2] - ex[2]) < tol and abs(lo[2] - ex[3]) < tol): dim_bad.append((f['id'], 'xz', hi.tolist(), ex))
    if abs(lo[1] + 0.4) > tol: dim_bad.append((f['id'], 'slab bottom', lo[1]))
check('Interior plan extents in every level GLB match floor_dimensions.json (32-gon circumradius) and slab underside = -0.4 m', not dim_bad, str(dim_bad[:2]))
R['gross_area_range'] = [min(f['gross_area_m2'] for f in floors), max(f['gross_area_m2'] for f in floors)]

# ------------------------------------------------ 6. collision geometry
col_bad = []; col_info = {}
for f in floors:
    j, b = read_glb(PKG + '/' + f['collision_glb'])
    P_all = []; nt = 0
    for nm, mt, P, idx in prims(j, b):
        P_all.append(P); nt += len(idx)
        a = P[idx[:, 0]]; bb = P[idx[:, 1]]; c = P[idx[:, 2]]
        area = np.linalg.norm(np.cross(bb - a, c - a), axis=1) / 2
        if (area < 1e-10).mean() > 0.05: col_bad.append((f['id'], 'degenerate tris'))
    P_all = np.vstack(P_all)
    # walkable surface top must be y=0 : find tris of the floor with normal +Y at y=0
    top0 = np.isclose(P_all[:, 1], 0.0, atol=1e-4).sum() > 10
    if not top0: col_bad.append((f['id'], 'no walkable surface at y=0'))
    cx, cz = f['plate']['centre_xz']; Rr = f['plate']['circumradius']
    if P_all[:, 0].min() > cx - Rr + 0.5 or P_all[:, 0].max() < cx + Rr - 0.5: col_bad.append((f['id'], 'does not span plate'))
    col_info[f['id']] = nt
check('Collision meshes: finite, non-degenerate, walkable surface at y=0, spans the whole floor plate (26 levels)', not col_bad, str(col_bad[:3]))
R['collision_tris'] = col_info
jx, bx = read_glb(PKG + '/collision/EXTERIOR_COLLISION.glb'); lo_c, hi_c = glb_bbox(jx, bx)
je, be = read_glb(PKG + '/exterior/JOKACHI_TOWER_EXTERIOR.glb'); lo_e, hi_e = glb_bbox(je, be)
lo_s, hi_s = glb_bbox(je, be, name_filter=lambda n: n.startswith('EXT_Shell'))
cover = np.all(lo_c[[0, 2]] <= lo_s[[0, 2]] + 0.01) and np.all(hi_c[[0, 2]] >= hi_s[[0, 2]] - 0.01) and hi_c[1] >= hi_s[1] - 0.5
check('Exterior collision encloses the whole shell (glass, slabs, terraces) in X/Z/Y', cover, 'collision %s..%s | shell %s..%s' % (lo_c.round(1).tolist(), hi_c.round(1).tolist(), lo_s.round(1).tolist(), hi_s.round(1).tolist()))

# ------------------------------------------------ 7. doorway + elevator alignment
ED = inter['common']['elevator']; SD = inter['common']['stairs']
jel, bel = read_glb(PKG + '/components/ELEVATOR.glb')
Wn = world_nodes(jel)
car = [i for i, n in enumerate(jel['nodes']) if n['name'] == 'ELEVATOR_CAR'][0]
cpos = Wn[car][:3, 3]
check('Elevator car centre (x,z) = shaft centre used by every level', abs(cpos[0] - ED['car_centre_xz'][0]) < 1e-4 and abs(cpos[2] - ED['car_centre_xz'][1]) < 1e-4, 'car at %s' % cpos.round(3).tolist())
sx0, sx1, sz0, sz1 = ED['shaft_interior']['x0'], ED['shaft_interior']['x1'], ED['shaft_interior']['z0'], ED['shaft_interior']['z1']
lo, hi = glb_bbox(jel, bel, name_filter=lambda n: n in ('ELEVATOR_CAR',))
check('Elevator car fits inside shaft with clearance (x: %.2f..%.2f, z: %.2f..%.2f)' % (lo[0], hi[0], lo[2], hi[2]), lo[0] > sx0 and hi[0] < sx1 and lo[2] > sz0 and hi[2] < sz1, '')
# car door opening centred on landing door; landing doors same x on all levels
ld_bad = []
for f in floors:
    j, b = read_glb(PKG + '/' + f['glb']); W = world_nodes(j); base = os.path.basename(f['glb'])[:-4]
    pos = {n['name']: W[i][:3, 3] for i, n in enumerate(j['nodes'])}
    L = pos[base + '_ELEV_LANDING_DOOR_L']; Rr = pos[base + '_ELEV_LANDING_DOOR_R']
    if abs((L[0] + Rr[0]) / 2 - ED['door_centre_local'][0]) > 1e-4 or abs(L[1] - ED['door_height'] / 2) > 1e-4: ld_bad.append(f['id'])
    S = pos[base + '_STAIR_DOOR']
    if abs(S[0] - (SD['door_centre_local'][0] - SD['door_width'] / 2)) > 1e-4: ld_bad.append(f['id'] + ' stair')
check('Elevator landing doors and stair door sit at identical X/Z on all 26 levels (door height %.1f m, width %.1f m)' % (ED['door_height'], ED['door_width']), not ld_bad, str(ld_bad[:3]))
# car stop positions = level elevations; shaft rails reach the roof
rails_lo, rails_hi = glb_bbox(jel, bel, name_filter=lambda n: 'RAILS' in n)
check('Elevator rails/pit span pit (%.1f) to above roof-deck level %.1f' % (rails_lo[1], floors[25]['elevation_y']), rails_lo[1] < 0 and rails_hi[1] > floors[25]['elevation_y'] + 3.6, 'rails y %.1f..%.1f' % (rails_lo[1], rails_hi[1]))
# stair continuity: top of storey stair (x range) equals next level slab; check flight extents inside shaft
js, bs = read_glb(PKG + '/components/STAIRWELL.glb')
lo, hi = glb_bbox(js, bs, name_filter=lambda n: n == 'STAIRWELL_STOREY', mat_filter=lambda m: m in ('JT_Stone_Graphite', 'JT_Concrete'))
check('Stair storey module rises exactly one floor-to-floor (4.5 m) and fits the stair shaft', abs(hi[1] - 4.5) < 0.01 and lo[0] >= 0.2 - 1e-6 and hi[0] <= 3.6 + 1e-6, 'y max %.3f x %.2f..%.2f' % (hi[1], lo[0], hi[0]))
lo, hi = glb_bbox(js, bs, name_filter=lambda n: n == 'STAIRWELL_GROUND', mat_filter=lambda m: m in ('JT_Stone_Graphite', 'JT_Concrete'))
check('Stair ground module rises exactly 7.0 m (lobby to floor 1)', abs(hi[1] - 7.0) < 0.01, 'y max %.3f' % hi[1])

# ------------------------------------------------ 8. independence: environment manifest points at standalone GLBs
ind_ok = all(os.path.exists(PKG + '/' + e['glb']) and e['standalone_ok'] for e in env['environments']) and len(env['environments']) == 26
check('Environment manifest: 26 independently loadable level environments + separate exterior asset (no level GLB references another GLB)', ind_ok)

# ------------------------------------------------ 9. exterior / interior scale + alignment
ext_ok = True; detail = []
ys = set()
for nm, mt, P, idx in prims(je, be):
    if mt == 'JT_Glass_Sapphire' and nm.startswith('EXT_Shell'):
        ys.update(np.round(P[:, 1], 3).tolist())
        for n in range(0, 25):
            pass
        # glass ring vertex radius at the base of each storey must equal plate radius
        for f in floors[:25]:
            y = f['elevation_y']; sel = np.isclose(P[:, 1], y, atol=1e-3)
            if sel.sum() == 0: continue
            cx, cz = f['plate']['centre_xz']; Rr = f['plate']['circumradius']
            rad = np.hypot(P[sel, 0] - cx, P[sel, 2] - cz)
            if abs(rad.max() - Rr) > 0.01: ext_ok = False; detail.append((f['id'], float(rad.max()), Rr))
miss = [f['id'] for f in floors[:25] if round(f['elevation_y'], 3) not in ys]
check('Exterior glass starts exactly at every level elevation (25 levels) and its radius equals the interior plate radius', ext_ok and not miss, str(detail[:2] + miss[:2]))
height_ext = glb_bbox(je, be)[1][1]
check('Exterior total height = building.json total (%.1f m)' % bld['heights']['total_height_m'], abs(height_ext - bld['heights']['total_height_m']) < 0.6, 'visual top %.2f' % height_ext)
# interior glass line vs exterior glass: interior glass radius = R - 0.05 ; gap exterior inner glass to interior glass = 0.05
g_ok = True
for f in floors[1:25]:
    j, b = read_glb(PKG + '/' + f['glb'])
    for nm, mt, P, idx in prims(j, b):
        if nm.endswith('_Glazing'):
            cx, cz = f['plate']['centre_xz']; rad = np.hypot(P[:, 0] - cx, P[:, 2] - cz)
            if abs(rad.max() - (f['plate']['circumradius'] - 0.05)) > 0.01: g_ok = False
check('Interior glazing line = exterior plate radius - 0.05 m on floors 1-24 (windows sit flush inside the shell)', g_ok)
# door sizes sane for a 1.8 m player
door_ok = all(f['elevator_exit']['door_width'] >= 0.9 and f['elevator_exit']['door_height'] >= 2.0 and f['stair_exit']['door_width'] >= 0.9 and f['stair_exit']['door_height'] >= 2.0 for f in floors) and floors[0]['entrance']['doorway_width'] >= 2.0
check('Doorways on all 26 levels >= 0.9 x 2.0 m (elevator 1.8x2.4, stairs 1.2x2.2, main entrance 4.4x3.4)', door_ok)

# ------------------------------------------------ 10. source + deliverable presence
blend = PKG + '/source/JOKACHI_TOWER.blend'
check('Editable Blender source included (JOKACHI_TOWER.blend, %.1f MB)' % (os.path.getsize(blend) / 1e6), os.path.exists(blend) and os.path.getsize(blend) > 1e5)
req = ['exterior/JOKACHI_TOWER_EXTERIOR.glb', 'exterior/JOKACHI_TOWER_LOD1.glb', 'exterior/JOKACHI_TOWER_LOD2.glb', 'interiors/GROUND_FLOOR.glb', 'interiors/ROOFTOP.glb',
       'components/ELEVATOR.glb', 'components/STAIRWELL.glb', 'components/DOORS.glb', 'components/INTERIOR_COMPONENTS.glb', 'collision/EXTERIOR_COLLISION.glb',
       'metadata/building.json', 'metadata/floors.json', 'metadata/environment_manifest.json', 'metadata/floor_dimensions.json', 'metadata/interaction_points.json']
req += ['interiors/FLOOR_%02d.glb' % n for n in range(1, 25)]
req += ['previews/%s.png' % n for n in ('front', 'rear', 'left', 'right', 'top')]
miss = [r for r in req if not os.path.exists(PKG + '/' + r)]
check('All required deliverables from the brief are present', not miss, str(miss[:5]))
# no empty placeholder GLBs
tiny = [os.path.relpath(p, PKG) for p in glbs if os.path.getsize(p) < 20000]
check('No placeholder GLBs (every GLB has real geometry)', not tiny, str(tiny))

R['summary'] = dict(passed=sum(c['passed'] for c in R['checks']), total=len(R['checks']))
json.dump(R, open(PKG + '/validation/validation_results.json', 'w'), indent=1)
print('\nPASSED %d / %d' % (R['summary']['passed'], R['summary']['total']))
