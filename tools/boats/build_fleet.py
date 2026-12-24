#!/usr/bin/env python3
"""Gets the six ships of vinish.dev (CC BY 4.0) ready for the game.   python3 tools/boats/build_fleet.py <folder with the .glb files>

Per ship it writes godot/world/boats/<id>.glb:
  ship      one mesh; every plain paint is merged into ONE surface ("paint": colour in COLOR_0, roughness and metal in UV), so a
            200 m liner is about six draw calls instead of sixteen. teak / deck / glass / rail / clear keep a surface of their own.
  wheel, prop_*   the parts that turn, with their pivot in the axle
  col       what you bump into (tiny bits and everything under water left out)
and godot/world/boats/fleet.json: length, waterline, half width of the hull every few metres (foam, wake, ships keeping clear).
Kopala Queen also gets: doors cut into the glass house on her top deck, see-through windows there, a hole for a real pool and the
water slide moved next to it.
"""
import json, struct, sys, os, io
import numpy as np

SRC = sys.argv[1]
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'godot', 'world', 'boats')
lin = lambda h: [((int(h[i:i + 2], 16) / 255 + 0.055) / 1.055) ** 2.4 if int(h[i:i + 2], 16) > 10 else int(h[i:i + 2], 16) / 3294.6 for i in (0, 2, 4)]
NAVY, GOLD, COPPER, GREEN, WHITE, CREAM = map(lin, ('0f2340', 'f0c65a', 'b4602f', '1c6b45', 'f0eee8', 'f3ead6'))
SHIPS = {   # file, waterline (m over the keel), colours that change, walk decks (collision keeps every triangle from here up)
    'queen': dict(src='cruise_ship', wl=7.3, tint={'Paint_Blue': GOLD, 'Paint_White': WHITE, 'Paint_Yellow': GOLD}, walk=28.9),
    'steamer': dict(src='paddle_steamer', wl=1.45, tint={'Paint_White': CREAM, 'Paint_Red': lin('a5282a')}, walk=2.2, floor=('teak', (5.35, 8.27, 10.67))),
    'ferry': dict(src='double_ended_ferry', wl=1.9, tint={'Paint_Green': GREEN}, walk=4.0, floor=('deck', (11.9,))),
    'ropax': dict(src='ro_pax_car_ferry', wl=5.6, tint={}, walk=18.4),
    'river': dict(src='river_cruise_ship', wl=1.7, tint={'Paint_Navy': lin('5a1f3a')}, walk=11.2),
    'explorer': dict(src='expedition_cruise_ship', wl=4.9, tint={'Paint_Navy': lin('12343b'), 'Paint_Red': lin('e07a1f')}, walk=19.0, floor=('teak', (25.1,))),
}
OWN = {'Teak': 'teak', 'Deck_Grey': 'deck', 'Glass_Dark': 'glass', 'Glass_Rail': 'rail'}
CT = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8, 5120: np.int8, 5122: np.int16}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}


def read(path):
    d = open(path, 'rb').read()
    n = struct.unpack('<I', d[12:16])[0]
    j = json.loads(d[20:20 + n]); b = d[28 + n:]

    def acc(i):
        a = j['accessors'][i]; v = j['bufferViews'][a['bufferView']]
        t, c = CT[a['componentType']], NC[a['type']]
        o = v.get('byteOffset', 0) + a.get('byteOffset', 0); w = c * np.dtype(t).itemsize; st = v.get('byteStride') or w
        raw = np.frombuffer(b, np.uint8, offset=o, count=st * (a['count'] - 1) + w)
        r = raw[np.arange(a['count'])[:, None] * st + np.arange(w)].copy().view(t).reshape(-1, c)
        if a.get('normalized'):
            r = r.astype(np.float32) / np.iinfo(t).max
        return r
    return j, b, acc


def clip(tris, box):
    """tris: (n, 3, k) with xyz first. Cuts the box out. Returns what is left."""
    lo, hi = np.array(box[0]), np.array(box[1])
    mn, mx = tris[:, :, :3].min(1), tris[:, :, :3].max(1)
    hit = ((mx > lo + 1e-6) & (mn < hi - 1e-6)).all(1)
    out = [tris[~hit]]
    for t in tris[hit]:
        poly = list(t)
        for ax in range(3):
            for v, s in ((lo[ax], -1), (hi[ax], 1)):
                keep, rest = [], []
                for a, c in zip(poly, poly[1:] + poly[:1]):
                    da, dc = s * (a[ax] - v), s * (c[ax] - v)
                    (keep if da >= 0 else rest).append(a)
                    if da * dc < 0:
                        m = a + (c - a) * (da / (da - dc)); keep.append(m); rest.append(m)
                for k in range(1, len(keep) - 1):
                    out.append(np.array([[keep[0], keep[k], keep[k + 1]]], np.float32))
                poly = rest
                if len(poly) < 3: break
            if len(poly) < 3: break
    return np.concatenate(out).astype(np.float32)


def parts_of(T):
    """connected parts (by position) of a triangle soup"""
    P = np.round(T[:, :, :3].reshape(-1, 3), 3)
    _, inv = np.unique(P, axis=0, return_inverse=True); inv = inv.reshape(-1, 3)
    par = np.arange(inv.max() + 1)
    def find(a):
        while par[a] != a: par[a] = par[par[a]]; a = par[a]
        return a
    for a, b, c in inv:
        ra, rb, rc = find(a), find(b), find(c); par[rb] = ra; par[find(rc)] = ra
    return np.array([find(i) for i in inv[:, 0]])


class Glb:
    def __init__(s): s.b = bytearray(); s.j = dict(asset={'version': '2.0', 'generator': 'tools/boats/build_fleet.py', 'copyright': 'Ship models by vinish.dev (https://vinish.dev/free-3d-models/), CC BY 4.0, changed for Chiloz World'}, scene=0, scenes=[{'nodes': []}], nodes=[], meshes=[], materials=[], accessors=[], bufferViews=[]); s.m = {}
    def put(s, a, typ, target, mm=False):
        while len(s.b) % 4: s.b.append(0)
        s.j['bufferViews'].append(dict(buffer=0, byteOffset=len(s.b), byteLength=a.nbytes, target=target)); s.b += a.tobytes()
        d = dict(bufferView=len(s.j['bufferViews']) - 1, componentType={'float32': 5126, 'uint32': 5125, 'uint8': 5121}[a.dtype.name], count=len(a), type=typ)
        if a.dtype == np.uint8: d['normalized'] = True
        if mm: d['min'] = a.min(0).tolist(); d['max'] = a.max(0).tolist()
        s.j['accessors'].append(d); return len(s.j['accessors']) - 1
    def mat(s, n):
        if n not in s.m: s.m[n] = len(s.j['materials']); s.j['materials'].append({'name': n, 'pbrMetallicRoughness': {'baseColorFactor': [.8, .8, .8, 1]}})
        return s.m[n]
    def node(s, name, surfs, at=(0, 0, 0)):
        prims = []
        for mat, T in surfs.items():
            if not len(T): continue
            V = T.reshape(-1, T.shape[2]).astype(np.float32).copy(); V[:, :3] -= np.array(at, np.float32)
            U, ix = np.unique(np.round(V, 4), axis=0, return_inverse=True); U = U.astype(np.float32)
            at_ = dict(POSITION=s.put(U[:, :3].copy(), 'VEC3', 34962, True))
            if U.shape[1] > 3:
                N = U[:, 3:6]; N = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-6)
                at_['NORMAL'] = s.put(N.astype(np.float32), 'VEC3', 34962); at_['TEXCOORD_0'] = s.put(U[:, 6:8].copy(), 'VEC2', 34962)
                if mat == 'paint': at_['COLOR_0'] = s.put(np.concatenate([np.clip(U[:, 8:11] * 255 + .5, 0, 255), np.full((len(U), 1), 255)], 1).astype(np.uint8), 'VEC4', 34962)
            prims.append(dict(attributes=at_, indices=s.put(ix.astype(np.uint32).reshape(-1, 1), 'SCALAR', 34963), material=s.mat(mat)))
        s.j['meshes'].append(dict(name=name, primitives=prims)); s.j['nodes'].append(dict(name=name, mesh=len(s.j['meshes']) - 1, translation=[float(x) for x in at])); s.j['scenes'][0]['nodes'].append(len(s.j['nodes']) - 1)
    def save(s, p):
        while len(s.b) % 4: s.b.append(0)
        s.j['buffers'] = [{'byteLength': len(s.b)}]; h = json.dumps(s.j, separators=(',', ':')).encode(); h += b' ' * (-len(h) % 4)
        open(p, 'wb').write(struct.pack('<4sII', b'glTF', 2, 28 + len(h) + len(s.b)) + struct.pack('<I4s', len(h), b'JSON') + h + struct.pack('<I4s', len(s.b), b'BIN\0') + bytes(s.b))


info = {}
for sid, S in SHIPS.items():
    path = next(os.path.join(SRC, f) for f in sorted(os.listdir(SRC)) if f.replace('-', '_').endswith(S['src'] + '.glb'))
    j, b, acc = read(path)
    dz = (j['nodes'][0].get('translation') or [0, 0, 0])[2]
    surf = {}
    def add(k, T): surf[k] = np.concatenate([surf[k], T]) if k in surf else T
    turn = {}
    hull = []
    for p in j['meshes'][0]['primitives']:
        m = j['materials'][p['material']]; nm = m['name']; pb = m['pbrMetallicRoughness']
        P = acc(p['attributes']['POSITION']).astype(np.float32); P[:, 2] += dz
        N = acc(p['attributes']['NORMAL']).astype(np.float32); I = acc(p['indices']).ravel().astype(int)
        uv = acc(p['attributes']['TEXCOORD_0']).astype(np.float32) if 'TEXCOORD_0' in p['attributes'] else np.zeros((len(P), 2), np.float32)
        if nm not in OWN: uv = np.tile(np.array([pb.get('roughnessFactor', 1), pb.get('metallicFactor', 1)], np.float32), (len(P), 1))
        c = S['tint'].get(nm, pb.get('baseColorFactor', [1, 1, 1, 1])[:3])
        T = np.concatenate([P, N, uv, np.tile(np.array(c, np.float32), (len(P), 1))], 1)[I].reshape(-1, 3, 11)
        cen = T[:, :, :3].mean(1)
        if nm in ('Antifouling',) or nm.startswith('Paint'): hull.append(T[:, :, :3])
        if sid == 'steamer' and nm in ('Paint_Red', 'Dark_Metal'):                       # the paddle wheel
            lab = parts_of(T); w = np.zeros(len(T), bool)
            for l in np.unique(lab):
                k = lab == l
                if T[k][:, :, 2].max() < -30.4 + dz + 0.9: w |= k
            add_w = T[w]; T = T[~w]; turn.setdefault('wheel', []).append(add_w)
        if nm == 'Bronze':
            lab = parts_of(T)
            for l in np.unique(lab):
                k = lab == l; q = T[k][:, :, :3].reshape(-1, 3)
                e = q.max(0) - q.min(0)
                key = ('prop_l' if q[:, 0].mean() < -1.5 else 'prop_r' if q[:, 0].mean() > 1.5 else ('prop_f' if q[:, 2].mean() > 0 else 'prop_a'))
                turn.setdefault(key, []).append(T[k])
            continue
        if sid == 'queen':
            if nm == 'Paint_Yellow':
                T = T.copy(); T[:, :, 0] += 1.75; T[:, :, 2] += -64.9; T[:, :, 1] -= 0.93     # the slide, next to the pool
            if nm == 'Vinyl_White': T = T[cen[:, 0] < 2]                                      # its side: no deck chairs there
            if nm == 'Water_Pool': continue
            pool = ((-4, 36.5, -54.0 + dz), (4, 38.4, -44.0 + dz))
            if nm in ('Teak', 'Paint_White', 'Glass_Dark'): T = clip(T, pool)
            if nm == 'Paint_White': T = clip(T, ((-5.2, 37.80, -55.3 + dz), (5.2, 38.6, -42.9 + dz)))   # the old raised rim
            if nm in ('Glass_Dark', 'Paint_White'):
                for z0, z1 in ((-39.3, -37.2), (20.9, 23.2)):
                    T = clip(T, ((-1.7, 37.6, z0 + dz), (1.7, 40.35, z1 + dz)))
            if nm == 'Glass_Dark':
                cen = T[:, :, :3].mean(1)
                h = (cen[:, 1] > 37.75) & (np.abs(cen[:, 0]) < 8.75) & (cen[:, 2] > -38.6 + dz) & (cen[:, 2] < 22.6 + dz) & (np.abs(T[:, :, 4].mean(1)) < .5)
                f = (cen[:, 1] > 37.75) & ~h & (np.abs(cen[:, 0]) < 8.75) & (cen[:, 2] > -38.6 + dz) & (cen[:, 2] < 22.6 + dz)
                add('clear', T[h]); T = T[~h & ~f]
        if 'floor' in S and nm == 'Paint_White':                                          # bare white roofs you can walk on get a real deck
            up = (T[:, :, 4].mean(1) > .95) & np.any([np.abs(T[:, :, 1].mean(1) - h) < .09 for h in S['floor'][1]], axis=0)
            add(S['floor'][0], T[up]); T = T[~up]
        add(OWN.get(nm, 'paint'), T)
    g = Glb(); g.node('ship', surf)
    piv = {}
    for k, L in turn.items():
        T = np.concatenate(L); q = T[:, :, :3].reshape(-1, 3)
        at = (float((q[:, 0].max() + q[:, 0].min()) / 2), float((q[:, 1].max() + q[:, 1].min()) / 2), float((q[:, 2].max() + q[:, 2].min()) / 2))
        g.node(k, {'paint': T}, at); piv[k] = [round(x, 2) for x in at] + [round(float((q[:, 1].max() - q[:, 1].min()) / 2), 2)]
    C = np.concatenate([T[:, :, :3] for k, T in surf.items()])
    A = np.linalg.norm(np.cross(C[:, 1] - C[:, 0], C[:, 2] - C[:, 0]), axis=1) / 2
    top = C[:, :, 1].max(1)
    C = C[(top > S['walk']) & (A > 0.0015) | (A > 0.6) & (top > S['wl'] - 4)]
    g.node('col', {'col': C})
    g.save(os.path.join(ROOT, sid + '.glb'))
    # the hull at the waterline: half width every L/40
    H = np.concatenate(hull); z0, z1 = H[:, :, 2].min(), H[:, :, 2].max()
    seg = []
    lo, hi = H[:, :, 1].min(1), H[:, :, 1].max(1)
    for t in H[(lo < S['wl']) & (hi > S['wl'])]:
        pts = [a + (c - a) * ((S['wl'] - a[1]) / (c[1] - a[1])) for a, c in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])) if (a[1] - S['wl']) * (c[1] - S['wl']) < 0]
        if len(pts) == 2 and max(abs(pts[0][2]), abs(pts[1][2])) < max(-z0, z1) + 1: seg.append(pts)
    seg = np.array(seg); zz0, zz1 = seg[:, :, 2].min(), seg[:, :, 2].max()
    zs = np.linspace(zz0, zz1, 41); wid = []
    for z in zs:
        a, c = seg[:, 0], seg[:, 1]; k = (np.minimum(a[:, 2], c[:, 2]) <= z + .4) & (np.maximum(a[:, 2], c[:, 2]) >= z - .4)
        wid.append(round(float(np.abs(seg[k][:, :, 0]).max()) if k.any() else 0, 2))
    beam = float(np.abs(C[:, :, 0]).max())
    info[sid] = dict(z0=round(float(z0), 2), z1=round(float(z1), 2), wl=S['wl'], water=[round(float(zz0), 2), round(float(zz1), 2)], half=wid, beam=round(beam, 2), turn=piv, dz=round(dz, 3), tris=int(sum(len(T) for T in surf.values())), col=len(C))
    print(sid, {k: len(v) for k, v in surf.items()}, 'col', len(C), piv, 'water', info[sid]['water'], wid[::5], os.path.getsize(os.path.join(ROOT, sid + '.glb')) // 1024, 'KB')
json.dump(info, open(os.path.join(ROOT, 'fleet.json'), 'w'), separators=(',', ':'))
