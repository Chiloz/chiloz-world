#!/usr/bin/env python3
"""Packs incoming/Realistic Car Pack - Nov 2018/OBJ (Quaternius, CC0) into public/assets/models/cars.json.
Each car is centred, wheels on y=0, nose towards +z, in millimetres, indexed, grouped by what the surface is.
Run from the project root:  python3 tools/packcars.py"""
import glob, json, os

SRC = 'incoming/Realistic Car Pack - Nov 2018/OBJ'
OUT = 'public/assets/models/cars.json'
PAINT = {'Cop': 'White', 'NormalCar1': 'Blue', 'NormalCar2': 'LightBlue', 'SUV': 'White', 'SportsCar': 'Orange', 'SportsCar2': 'White', 'Taxi': 'Yellow'}
ROLE = {'Windows': 'glass', 'Black': 'tyre', 'Grey': 'trim', 'Headlights': 'head', 'TailLights': 'tail', 'WhiteLights': 'chrome', 'BlueLights': 'beacon', 'Material.007': 'chrome', 'DarkOrange': 'paint2'}

out = {}
for f in sorted(glob.glob(SRC + '/*.obj')):
    name = os.path.basename(f)[:-4]
    verts, groups, mat = [], {}, None
    for line in open(f):
        p = line.split()
        if not p: continue
        if p[0] == 'v': verts.append([float(v) for v in p[1:4]])
        elif p[0] == 'usemtl': mat = 'paint' if p[1] == PAINT[name] else ROLE[p[1]]
        elif p[0] == 'f':
            ids = [int(t.split('/')[0]) - 1 for t in p[1:]]
            for k in range(1, len(ids) - 1): groups.setdefault(mat, []).extend([ids[0], ids[k], ids[k + 1]])
    used = sorted({i for g in groups.values() for i in g})
    lo = [min(verts[i][a] for i in used) for a in range(3)]; hi = [max(verts[i][a] for i in used) for a in range(3)]
    off = [(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2]
    new = {old: n for n, old in enumerate(used)}
    # a lighter copy for big car parks: snap vertices to a 14 cm grid and drop the triangles that collapse
    cell, rep, lite, seen = 0.14, {}, {}, set()
    for m, idx in groups.items():
        for k in range(0, len(idx), 3):
            tri = [rep.setdefault((m,) + tuple(round(verts[i][a] / cell) for a in range(3)), i) for i in idx[k:k + 3]]
            key = (m, frozenset(tri))
            if len(set(tri)) == 3 and key not in seen:
                seen.add(key); lite.setdefault(m, []).extend(new[i] for i in tri)
    out[name] = {'size': [round(hi[a] - lo[a], 3) for a in range(3)],
                 'v': [round((verts[i][a] - off[a]) * 1000) for i in used for a in range(3)],
                 'parts': {m: [new[i] for i in idx] for m, idx in groups.items()}, 'lite': lite}
    print(name, out[name]['size'], sum(len(g) for g in groups.values()) // 3, 'tris, lite', sum(len(g) for g in lite.values()) // 3)
json.dump(out, open(OUT, 'w'), separators=(',', ':'))
print(os.path.getsize(OUT) // 1024, 'KB')
