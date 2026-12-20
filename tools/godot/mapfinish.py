#!/usr/bin/env python3
"""tools/godot/mapfinish.py — softens the raw minimap photo from tools/mapshot.gd (the grass tiles make a fine grid
pattern from straight above) and saves godot/data/minimap.jpg (~550 KB) for scripts/ui/minimap.gd.
    python3 tools/godot/mapfinish.py [/tmp/chiloz_minimap.png]"""
import os, sys
from PIL import Image, ImageFilter
src = sys.argv[1] if len(sys.argv) > 1 else '/tmp/chiloz_minimap.png'
dst = os.path.join(os.path.dirname(__file__), '..', '..', 'godot', 'data', 'minimap.jpg')
im = Image.open(src).convert('RGB')
# the land ends a little before the bottom edge: the empty sky shows there as a pale band; fill it with the row above
px = im.load(); W, H = im.size
def sky(c): return c[2] > 170 and c[0] > 120 and c[1] > 150 and c[2] - c[0] < 80
last = H
while last > 0 and sky(px[W // 4, last - 1]): last -= 1
for y in range(last, H):
    for x in range(W):
        if sky(px[x, y]): px[x, y] = px[x, max(0, 2 * last - y - 8)]   # mirror the land above
im.filter(ImageFilter.GaussianBlur(1.1)).save(dst, quality=86)
print('wrote', os.path.normpath(dst), os.path.getsize(dst), 'bytes')
