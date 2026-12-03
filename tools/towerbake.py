#!/usr/bin/env python3
"""towerbake.py: turns the JOKACHI_TOWER_ASSET package (incoming/) into what the game streams at run time.

    python3 tools/towerbake.py            (needs numpy; reads incoming/JOKACHI_TOWER_ASSET, writes public/assets/models/jokachi-tower/)

Writes
  exterior_v1.glb, lod1_v1.glb, lod2_v1.glb   the exterior models, copied as supplied (new file name = new cache entry)
  lvl00_v1.glb .. lvl25_v1.glb                the 26 level models (0 = ground lobby, 1..24 = floors, 25 = rooftop), copied as supplied
  elevator_v1.glb, doors_v1.glb               the lift car + rails, the entrance door, copied as supplied
  col/lvl00_v1.json .. col/lvl25_v1.json      per-level collision, baked from collision/INTERIOR_COLLISION/*.glb
  col/ext_v1.json                             the outdoor collision of the lower part (podium, canopy columns, glass line)
  tower_v1.json                               the level table + elevator / stair / entrance anchors (from the package metadata)

Why baked instead of loading the collision GLBs: the player collides in 2D (x, z) with a height range (controls.js). A level is
   segs  [x0, z0, x1, z1, y0, y1, flag]   vertical walls as line segments with a height range (flag 1 = lift door, 2 = stair door, 3 = entrance door)
   tris  [ax, ay, az, bx, by, bz, cx, cy, cz]   upward faces you can stand on (the slab and the stair ramps)
which is a few KB per level, exact (no grid dilation), and streams with the level's own GLB. All numbers are tower-local metres
(origin = plan centre at ground level, +Z = the main entrance), y relative to the level's own walking surface.
"""
import json, os, shutil, struct, sys
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
SRC = os.path.join(ROOT, 'incoming', 'JOKACHI_TOWER_ASSET')
OUT = os.path.join(ROOT, 'public', 'assets', 'models', 'jokachi-tower')
V = '_v1'


def read_glb(path):
    d = open(path, 'rb').read()
    jl = struct.unpack('<I', d[12:16])[0]
    j = json.loads(d[20:20 + jl])
    b = d[20 + jl + 8:]
    out = []

    def acc(i):
        a = j['accessors'][i]; bv = j['bufferViews'][a['bufferView']]
        comp = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}[a['componentType']]
        n = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a['type']]
        off = bv.get('byteOffset', 0) + a.get('byteOffset', 0)
        return np.frombuffer(b, dtype=comp, count=a['count'] * n, offset=off).reshape(a['count'], n)

    for n in j['nodes']:
        if 'mesh' not in n:
            continue
        t = np.array(n.get('translation', [0, 0, 0]), dtype=np.float64)
        for pr in j['meshes'][n['mesh']]['primitives']:
            P = acc(pr['attributes']['POSITION']).astype(np.float64) + t
            I = acc(pr['indices']).reshape(-1, 3).astype(np.int64) if 'indices' in pr else np.arange(len(P)).reshape(-1, 3)
            out.append(P[I])
    return np.concatenate(out) if out else np.zeros((0, 3, 3))


def faces(T):
    n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    ln = np.linalg.norm(n, axis=1)
    keep = ln > 1e-9
    T, n, ln = T[keep], n[keep], ln[keep]
    return T, n / ln[:, None]


def r3(v):
    return round(float(v) + 0.0, 3)


def wall_segments(T, n, ymax=None):
    """vertical (and near-vertical) faces -> deduplicated line segments with a y range"""
    side = np.abs(n[:, 1]) < 0.5
    seg = {}
    for t in T[side]:
        xz = t[:, [0, 2]]
        best, pair = 0, None
        for a, b in ((0, 1), (1, 2), (0, 2)):
            d = float(np.hypot(*(xz[a] - xz[b])))
            if d > best:
                best, pair = d, (a, b)
        if best < 0.02:
            continue
        a, b = pair
        p, q = xz[a], xz[b]
        if (p[0], p[1]) > (q[0], q[1]):
            p, q = q, p
        key = (r3(p[0]), r3(p[1]), r3(q[0]), r3(q[1]))
        y0, y1 = float(t[:, 1].min()), float(t[:, 1].max())
        seg.setdefault(key, []).append([y0, y1])
    out = []
    for (x0, z0, x1, z1), iv in seg.items():
        iv.sort(); merged = [iv[0][:]]
        for a, b in iv[1:]:                                   # join only ranges that touch: a lintel above a doorway must not fill the doorway
            if a <= merged[-1][1] + 0.05:
                merged[-1][1] = max(merged[-1][1], b)
            else:
                merged.append([a, b])
        for y0, y1 in merged:
            if ymax is not None and y0 >= ymax:
                continue
            out.append([x0, z0, x1, z1, round(y0, 2), round(y1, 2), 0])
    return out


def up_faces(T, n):
    """standable faces: sloped ramps and horizontal tops that are walking surfaces (not ceilings, lintels or the next slab)"""
    up = n[:, 1] > 0.5
    tris = []
    for t, nn in zip(T[up], n[up]):
        flat = nn[1] > 0.999
        ymax = float(t[:, 1].max())
        if flat and ymax > 3.9 and abs(ymax - 4.5) < 1e-3 or flat and 3.95 < ymax < 4.2:
            continue                                         # ceiling slab top (= the next level's floor) and shaft lintel tops
        if flat and 2.15 < ymax < 2.45 and t[:, 0].max() - t[:, 0].min() < 2.0 and t[:, 2].max() - t[:, 2].min() < 0.2:
            continue                                         # the strip on top of a door frame
        tris.append([r3(v) for p in t for v in p])
    return tris


def tag_doors(segs):
    """the closed door panels are wall segments on the lobby side of the core (z = -1.2); they open at run time"""
    for s in segs:
        x0, z0, x1, z1, y0, y1, _ = s
        if -1.26 <= z0 <= -1.14 and -1.26 <= z1 <= -1.14 and y0 > -0.01:        # a thin box 0.1 m deep: its four faces are all the door
            xs = sorted([x0, x1])
            if -2.85 <= xs[0] and xs[1] <= -0.95 and 2.3 <= y1 <= 2.5:
                s[6] = 1                                     # lift landing door
            elif 1.25 <= xs[0] and xs[1] <= 2.55 and 2.1 <= y1 <= 2.3:
                s[6] = 2                                     # stair door
    return segs


def main():
    if not os.path.isdir(SRC):
        sys.exit('missing ' + SRC)
    os.makedirs(os.path.join(OUT, 'col'), exist_ok=True)
    floors = json.load(open(os.path.join(SRC, 'metadata', 'floors.json')))
    inter = json.load(open(os.path.join(SRC, 'metadata', 'interaction_points.json')))
    bld = json.load(open(os.path.join(SRC, 'metadata', 'building.json')))
    levels = []
    for f in floors:
        n = f['number'] if f['id'] != 'JT-ROOF' else 25
        glb = os.path.join(SRC, f['glb']); col = os.path.join(SRC, f['collision_glb'])
        name = 'lvl%02d' % n
        shutil.copyfile(glb, os.path.join(OUT, name + V + '.glb'))
        T, nn = faces(read_glb(col))
        segs = tag_doors(wall_segments(T, nn))
        tris = up_faces(T, nn)
        json.dump({'level': n, 'segs': segs, 'tris': tris}, open(os.path.join(OUT, 'col', name + V + '.json'), 'w'), separators=(',', ':'))
        levels.append({
            'n': n, 'id': f['id'], 'label': f['label'], 'style': f.get('style'), 'elev': f['elevation_y'], 'h': f.get('clear_height'),
            'r': f['plate']['circumradius'], 'c': f['plate']['centre_xz'], 'glb': name + V + '.glb', 'col': 'col/' + name + V + '.json',
            'tris': f.get('tris'), 'bytes': f.get('bytes'),
            'elevator_exit': f.get('elevator_exit', {}).get('position'), 'stair_exit': f.get('stair_exit', {}).get('position'),
            'stair_inside': f.get('stair_exit', {}).get('arrival_inside_shaft')
        })
        print(name, f['id'], len(segs), 'segs', len(tris), 'tris')
    levels.sort(key=lambda l: l['n'])
    for src, dst in (('exterior/JOKACHI_TOWER_EXTERIOR.glb', 'exterior' + V + '.glb'), ('exterior/JOKACHI_TOWER_LOD1.glb', 'lod1' + V + '.glb'),
                     ('exterior/JOKACHI_TOWER_LOD2.glb', 'lod2' + V + '.glb'), ('components/ELEVATOR.glb', 'elevator' + V + '.glb'),
                     ('components/DOORS.glb', 'doors' + V + '.glb')):
        shutil.copyfile(os.path.join(SRC, src), os.path.join(OUT, dst))

    # outdoor collision: everything of the exterior hull below the first slab (podium, glass line, canopy columns), minus the open doorway
    T, nn = faces(read_glb(os.path.join(SRC, 'collision', 'EXTERIOR_COLLISION.glb')))
    ext = wall_segments(T, nn, ymax=6.9)
    ext2 = []
    for s in ext:
        x0, z0, x1, z1, y0, y1, _ = s
        if abs(z0 - 27.2) < 0.05 and abs(z1 - 27.2) < 0.05 and min(x0, x1) <= -5.3 and max(x0, x1) >= 5.3:
            # the glass line across the doorway: left and right of the 4.2 m opening stay solid, the middle part is the entrance door
            ext2.append([-5.4, 27.2, -2.1, 27.2, y0, y1, 0]); ext2.append([2.1, 27.2, 5.4, 27.2, y0, y1, 0]); ext2.append([-2.1, 27.2, 2.1, 27.2, y0, y1, 3])
        else:
            ext2.append(s)
    json.dump({'segs': ext2}, open(os.path.join(OUT, 'col', 'ext' + V + '.json'), 'w'), separators=(',', ':'))
    print('ext', len(ext2), 'segs')

    common = inter['common']
    meta = {
        'version': 1, 'source': 'JOKACHI_TOWER_ASSET ' + bld.get('version', ''), 'height': bld['heights']['total_height_m'], 'radius': 27.2,
        'levels': levels, 'elevator': common['elevator'], 'stairs': common['stairs'], 'exterior': inter['exterior'],
        'files': {'exterior': 'exterior' + V + '.glb', 'lod1': 'lod1' + V + '.glb', 'lod2': 'lod2' + V + '.glb', 'elevator': 'elevator' + V + '.glb', 'doors': 'doors' + V + '.glb', 'ext_col': 'col/ext' + V + '.json'},
        'lod_switch_m': [0, 160, 380]
    }
    json.dump(meta, open(os.path.join(OUT, 'tower' + V + '.json'), 'w'), indent=1)
    tot = sum(os.path.getsize(os.path.join(dp, f)) for dp, _, fs in os.walk(OUT) for f in fs)
    print('wrote', OUT, round(tot / 1e6, 2), 'MB')


if __name__ == '__main__':
    main()
