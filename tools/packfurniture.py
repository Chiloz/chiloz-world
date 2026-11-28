#!/usr/bin/env python3
"""Packs incoming/Furniture Pack - Oct 2017/OBJ into public/assets/models/furniture.json (centred, base at y=0, grouped by material).
Run from the project root:  python3 tools/packfurniture.py"""
import glob, json, os
out = {}
for f in sorted(glob.glob('incoming/Furniture Pack - Oct 2017/OBJ/*.obj')):
    verts, groups, mat = [], {}, 'Wood'
    for line in open(f):
        p = line.split()
        if not p: continue
        if p[0] == 'v': verts.append([float(v) for v in p[1:4]])
        elif p[0] == 'usemtl': mat = p[1].split('.')[0]
        elif p[0] == 'f':
            ids = [int(t.split('/')[0]) - 1 for t in p[1:]]
            for k in range(1, len(ids) - 1): groups.setdefault(mat, []).extend([ids[0], ids[k], ids[k + 1]])
    used = sorted({i for g in groups.values() for i in g})
    lo = [min(verts[i][a] for i in used) for a in range(3)]; hi = [max(verts[i][a] for i in used) for a in range(3)]
    off = [(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2]
    name = os.path.basename(f)[:-4]
    out[name] = {'size': [round(hi[a] - lo[a], 3) for a in range(3)],
                 'parts': {m: [round(verts[i][a] - off[a], 3) for i in idx for a in range(3)] for m, idx in groups.items()}}
    top = [verts[i] for i in used if verts[i][1] > lo[1] + 0.82 * (hi[1] - lo[1])]
    print(name, out[name]['size'], 'tall side x,z', round(sum(v[0] for v in top) / len(top) - off[0], 2), round(sum(v[2] for v in top) / len(top) - off[2], 2))
json.dump(out, open('public/assets/models/furniture.json', 'w'), separators=(',', ':'))
print(os.path.getsize('public/assets/models/furniture.json') // 1024, 'KB')
