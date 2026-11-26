#!/usr/bin/env python3
"""Bakes the sky data the game ships, from the d3-celestial data files (BSD-3, ofrohn/d3-celestial; stars from Hipparcos/Tycho,
Milky Way outline from the Skymap project). Run once; the results are committed:

  public/assets/stars.bin         5044 stars (V mag <= 6.0): 6 bytes each = ra u16, dec u16, (mag+2)*20 u8, (B-V+0.5)*95 u8
  public/assets/stars.names.json  the named bright stars (name, ra, dec, mag) and the constellation names + label positions
  public/assets/constellations.json   stick-figure lines (RA/Dec in degrees, J2000)
  public/assets/milkyway.jpg      1024 x 512 equirectangular map (x = RA 0..360, top = +90 dec) of the Milky Way glow, the dark
                                  lanes (Great Rift, Coalsack) and the two Magellanic Clouds

Usage: python3 tools/buildsky.py <folder holding stars.6.json constellations.lines.json constellations.json starnames.json mw.json>
"""
import json, struct, sys, os, math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

src = sys.argv[1] if len(sys.argv) > 1 else '/tmp/cel'
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'public', 'assets')
L = lambda n: json.load(open(os.path.join(src, n)))

# ---- stars
S = L('stars.6.json')['features']
rows = []
for f in S:
    ra, dec = f['geometry']['coordinates']; ra %= 360
    mag = float(f['properties']['mag']); bv = f['properties'].get('bv'); bv = float(bv) if bv not in (None, '') else 0.6
    rows.append((ra, dec, mag, bv, f['id']))
buf = bytearray()
for ra, dec, mag, bv, _ in rows:
    buf += struct.pack('<HHBB', min(65535, round(ra / 360 * 65535)), min(65535, round((dec + 90) / 180 * 65535)),
                       max(0, min(255, round((mag + 2) * 20))), max(0, min(255, round((bv + 0.5) * 95))))
open(os.path.join(out, 'stars.bin'), 'wb').write(buf)
print('stars.bin', len(rows), 'stars,', len(buf), 'bytes')

# ---- names
N = L('starnames.json'); C = L('constellations.json')['features']
byhip = {r[4]: r for r in rows}
named = []
for hip, v in N.items():
    r = byhip.get(int(hip))
    if r and v.get('name') and r[2] < 3.0:
        named.append([v['name'], round(r[0], 3), round(r[1], 3), round(r[2], 2)])
named.sort(key=lambda x: x[3])
cons = []
for f in C:
    ra, dec = f['geometry']['coordinates']
    cons.append([f['properties']['en'], f['id'], round(ra % 360, 2), round(dec, 2)])
json.dump({'stars': named, 'constellations': cons}, open(os.path.join(out, 'stars.names.json'), 'w'), separators=(',', ':'), ensure_ascii=False)
print('names', len(named), 'constellations', len(cons))

# ---- constellation lines
CL = L('constellations.lines.json')['features']; lines = []
for f in CL:
    for ln in f['geometry']['coordinates']:
        flat = []
        for ra, dec in ln: flat += [round(ra % 360, 2), round(dec, 2)]
        lines.append(flat)
json.dump({'lines': lines}, open(os.path.join(out, 'constellations.json'), 'w'), separators=(',', ':'))
print('constellation polylines', len(lines))

# ---- Milky Way map
W, H = 1024, 512
acc = np.zeros((H, W), np.float32)
def px(ra, dec): return ra / 360 * W, (90 - dec) / 180 * H
def draw_poly(mask, rings, val):
    for k, ring in enumerate(rings):
        ras = [p[0] % 360 for p in ring]; raw = [p[0] for p in ring]
        shifts = [0]
        if max(ras) - min(ras) > 180:                         # crosses RA 0h: draw it shifted both ways
            ras = [r if r > 180 else r + 360 for r in ras]; shifts = [0, -360]
        for sh in shifts:
            pts = [px(r + sh, p[1]) for r, p in zip(ras, ring)]
            ImageDraw.Draw(mask).polygon(pts, fill=val if k == 0 else 0)
MW = L('mw.json')['features']
for f in MW:
    m = Image.new('L', (W, H), 0)
    for poly in f['geometry']['coordinates']:
        draw_poly(m, poly, 255)
    acc += np.asarray(m, np.float32) / 255.0
acc /= len(MW)
img = Image.fromarray((acc * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3.0))
a = np.asarray(img, np.float32) / 255.0
# the Magellanic Clouds
yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
for ra, dec, rad, amp in [(80.894, -69.756, 3.2, 0.55), (13.187, -72.829, 1.9, 0.5)]:
    cx, cy = px(ra, dec); sx = rad / 360 * W / max(0.2, math.cos(math.radians(dec))); sy = rad / 180 * H
    a = np.maximum(a, amp * np.exp(-(((xx - cx) / sx) ** 2 + ((yy - cy) / sy) ** 2) / 2))
a = np.clip(a * 1.15, 0, 1)
Image.fromarray((a * 255).astype(np.uint8)).save(os.path.join(out, 'milkyway.jpg'), quality=82)
print('milkyway.jpg', os.path.getsize(os.path.join(out, 'milkyway.jpg')), 'bytes; mean', float(a.mean()))
