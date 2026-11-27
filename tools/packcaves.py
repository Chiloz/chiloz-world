#!/usr/bin/env python3
"""Pack the cave props from Quaternius' CC0 Modular Dungeon + Ultimate Modular Ruins packs into one small file.
   python3 tools/packcaves.py <Dungeon/OBJ dir> <Ruins/OBJ dir>   ->  public/assets/models/caves_v1.{json,bin}
   Vertex colours come from the .mtl Kd values (no textures). Every piece is centred in x/z with its base at y = 0.
   assets/** is cached by browsers: if the content changes, bump to caves_v2."""
import json, os, struct, sys
PICK = {
 'D': ['Cobweb','Cobweb2','Skull','Spikes','Torch','Banner','Woodfire','Pedestal','Table_Small','Chair','Arch_bars','Fence_Straight_Modular','Chest','Bag_Coins','Coin_Pile'],
 'R': ['Arch_Gothic','Column_Round','Column_Square','Column_Round_Short','Wall_Broken','Bookcase_Full','Bookcase_Empty','Candles_1','Candles_2','Statue_Fox','Statue_Stag',
       'Pot1','Pot1_Broken','Pot3_Broken','Barrel','Crate','Cart','BridgeSection','Doors_GothicArch','Flag_Wall','DeadTree_3','Bricks','BearTrap_Open'],
}
root = os.path.join(os.path.dirname(__file__), '..', 'public', 'assets', 'models')
dirs = {'D': sys.argv[1], 'R': sys.argv[2]}
blob = bytearray(); meta = {}
for key, names in PICK.items():
    for name in names:
        base = os.path.join(dirs[key], name)
        mats, cur = {}, None
        for line in open(base + '.mtl', errors='ignore'):
            p = line.split()
            if not p: continue
            if p[0] == 'newmtl': cur = p[1]
            elif p[0] == 'Kd': mats[cur] = [float(v) for v in p[1:4]]
        V, N, tris, col = [], [], [], [0.2, 0.2, 0.2]
        for line in open(base + '.obj', errors='ignore'):
            p = line.split()
            if not p: continue
            if p[0] == 'v': V.append([float(v) for v in p[1:4]])
            elif p[0] == 'vn': N.append([float(v) for v in p[1:4]])
            elif p[0] == 'usemtl': col = mats.get(p[1], col)
            elif p[0] == 'f':
                c = []
                for t in p[1:]:
                    s = t.split('/'); c.append((int(s[0]) - 1, int(s[2]) - 1 if len(s) > 2 and s[2] else None))
                for i in range(1, len(c) - 1): tris.append((c[0], c[i], c[i + 1], col))
        lo = [min(v[i] for v in V) for i in range(3)]; hi = [max(v[i] for v in V) for i in range(3)]
        off = [(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2]
        pos, nor, rgb = [], [], []
        for a, b, c, k in tris:
            for vi, ni in (a, b, c):
                pos += [round((V[vi][i] - off[i]) * 1000) for i in range(3)]
                n = N[ni] if ni is not None else [0, 1, 0]
                nor += [max(-127, min(127, round(x * 127))) for x in n]
                rgb += [max(0, min(255, round(x * 255))) for x in k]
        if len(blob) % 2: blob.append(0)
        n = len(pos) // 3
        meta[name] = {'off': len(blob), 'n': n, 'size': [round(hi[i] - lo[i], 2) for i in range(3)]}
        blob += struct.pack('<%dh' % len(pos), *pos) + struct.pack('<%db' % len(nor), *nor) + bytes(rgb)
open(os.path.join(root, 'caves_v1.bin'), 'wb').write(blob)
json.dump({'licence': 'CC0 1.0, models by Quaternius', 'pieces': meta}, open(os.path.join(root, 'caves_v1.json'), 'w'), separators=(',', ':'))
print(len(meta), 'pieces,', sum(m['n'] for m in meta.values()) // 3, 'triangles,', len(blob) // 1024, 'KB')
