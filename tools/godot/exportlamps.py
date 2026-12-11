#!/usr/bin/env python3
"""Where every street-lamp bulb is, for the Godot app's lights at night (phase G6).

The web builds its ~256 lamps in streetlights.js; tools/godot/exportworld.mjs bakes the posts and the (dark) bulbs into
godot/world/world_town.glb as separate pieces named streetlights_<n>. This reads the bulbs back out of that file
(they are the small spheres, radius 0.17) and writes godot/world/lamps.json = [[x, y, z], ...].
Re-run after re-baking the world:  python3 tools/godot/exportlamps.py
"""
import json
import os
import struct

ROOT = os.path.join(os.path.dirname(__file__), '..', '..', 'godot', 'world')


def quat_apply(q, v):
    x, y, z, w = q
    ix = w * v[0] + y * v[2] - z * v[1]
    iy = w * v[1] + z * v[0] - x * v[2]
    iz = w * v[2] + x * v[1] - y * v[0]
    iw = -x * v[0] - y * v[1] - z * v[2]
    return [ix * w + iw * -x + iy * -z - iz * -y, iy * w + iw * -y + iz * -x - ix * -z, iz * w + iw * -z + ix * -y - iy * -x]


def main():
    data = open(os.path.join(ROOT, 'world_town.glb'), 'rb').read()
    n = struct.unpack('<I', data[12:16])[0]
    j = json.loads(data[20:20 + n])
    out = []
    for node in j['nodes']:
        if not node.get('name', '').startswith('streetlights_') or 'mesh' not in node:
            continue
        prim = j['meshes'][node['mesh']]['primitives'][0]
        acc = j['accessors'][prim['attributes']['POSITION']]
        if abs(acc['max'][1] - 0.17) > 0.01 or abs(acc['max'][0] - 0.17) > 0.01:
            continue                                    # a post, not a bulb
        if 'matrix' in node:
            m = node['matrix']
            p = [m[12], m[13], m[14]]
        else:
            p = node.get('translation', [0, 0, 0])
        out.append([round(p[0], 2), round(p[1], 2), round(p[2], 2)])
    json.dump(out, open(os.path.join(ROOT, 'lamps.json'), 'w'), separators=(',', ':'))
    print('lamps.json:', len(out), 'bulbs')


main()
