#!/usr/bin/env python3
"""The Chiloz World APP ICON (2026-12-12), made from Josaphat's CHILOZ WORLD logo (tools/brand/chiloz-world-logo.png):
the big blue C with the gold crown on it and the gold orbit ring, on a deep-blue rounded tile with a thin gold rim.
The whole word logo is unreadable at taskbar size (32 px), so the app icon is the C monogram; the full logo stays
on the loading screen, the download page and the web.
Writes: godot/icon.png (window/taskbar), godot/ui/icon/* (Windows .ico, Android legacy + adaptive layers),
tools/brand/chiloz-world-app-icon-1024.png.   Run: python3 tools/godot/makeicon.py   (needs Pillow, numpy, scipy)"""
import math, os, shutil
from PIL import Image, ImageDraw, ImageFilter, ImageChops
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..')
OUT = os.path.join(ROOT, 'build', 'icon')
os.makedirs(OUT, exist_ok=True)
os.chdir(OUT)
L = Image.open(os.path.join(ROOT, 'tools/brand/chiloz-world-logo.png')).convert('RGBA')
S = 2048

def cut(box, poly=None, stroke=10):
    im = L.crop(box)
    if poly:
        m = Image.new('L', im.size, 0)
        ImageDraw.Draw(m).polygon([(x - box[0], y - box[1]) for x, y in poly], fill=255)
        m = m.filter(ImageFilter.GaussianBlur(1.2))
        a = ImageChops.multiply(im.getchannel('A'), m)
        im.putalpha(a)
    # dark navy outline around the cut piece (like the logo's own outline)
    a = im.getchannel('A')
    pad = stroke * 2
    big = Image.new('RGBA', (im.width + pad * 2, im.height + pad * 2), (0, 0, 0, 0))
    ab = Image.new('L', big.size, 0); ab.paste(a, (pad, pad))
    ol = ab.filter(ImageFilter.MaxFilter(stroke * 2 + 1)).filter(ImageFilter.GaussianBlur(1.5))
    navy = Image.new('RGBA', big.size, (8, 22, 66, 255)); navy.putalpha(ol)
    big = Image.alpha_composite(big, navy)
    big.alpha_composite(im, (pad, pad))
    return big

def seg(box, xmax=None, keep=None):
    im = L.crop(box)
    import numpy as np
    a = np.asarray(im).astype(int)
    r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    face = keep(r, g, b) & (al > 200)
    if xmax is not None:
        face[:, xmax - box[0]:] = False
    m = Image.fromarray((face * 255).astype('uint8'))
    m = m.filter(ImageFilter.MaxFilter(9)).filter(ImageFilter.MinFilter(9))       # fill small holes
    # keep only the biggest blob
    from scipy import ndimage
    lab, n = ndimage.label(np.asarray(m) > 128)
    if n > 1:
        sizes = ndimage.sum(np.ones_like(lab), lab, range(1, n + 1))
        m = Image.fromarray(((lab == (1 + int(np.argmax(sizes)))) * 255).astype('uint8'))
    m = m.filter(ImageFilter.MaxFilter(17)).filter(ImageFilter.GaussianBlur(1.5))  # include the dark outline around it
    notorange = Image.fromarray((~((r > b + 70) & (r > 120)) * 255).astype('uint8')).filter(ImageFilter.MinFilter(5))
    m = ImageChops.multiply(m, notorange)
    out = im.copy(); out.putalpha(ImageChops.multiply(im.getchannel('A'), m))
    return out
C = seg((20, 270, 340, 590), xmax=300, keep=lambda r, g, b: (b > 170) & (b > r + 50))
crown = cut((235, 115, 535, 320), [(235, 115), (512, 115), (512, 200), (505, 260), (478, 300), (300, 300), (235, 285)], 8)
sky = seg((520, 55, 840, 300), xmax=805, keep=lambda r, g, b: ((b > 150) & (b > r + 40)) | ((r > 200) & (g > 200) & (b > 200)))

# background: rounded square, deep blue gradient + soft light
bg = Image.new('RGBA', (S, S), (0, 0, 0, 0))
grad = Image.new('RGBA', (S, S))
gd = ImageDraw.Draw(grad)
for y in range(S):
    t = y / S
    r = int(30 + (8 - 30) * t); g = int(86 + (24 - 86) * t); b = int(178 + (78 - 178) * t)
    gd.line([(0, y), (S, y)], fill=(r, g, b, 255))
glow = Image.new('L', (S, S), 0)
ImageDraw.Draw(glow).ellipse((S * 0.12, S * 0.05, S * 0.88, S * 0.7), fill=120)
glow = glow.filter(ImageFilter.GaussianBlur(S * 0.09))
light = Image.new('RGBA', (S, S), (90, 170, 255, 255)); light.putalpha(glow)
grad = Image.alpha_composite(grad, light)
mask = Image.new('L', (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle((0, 0, S - 1, S - 1), radius=int(S * 0.225), fill=255)
bg.paste(grad, (0, 0), mask)
# gold rim
rim = Image.new('L', (S, S), 0)
ImageDraw.Draw(rim).rounded_rectangle((14, 14, S - 15, S - 15), radius=int(S * 0.215), outline=255, width=18)
rim = ImageChops.multiply(rim, mask).filter(ImageFilter.GaussianBlur(2))
gold = Image.new('RGBA', (S, S), (255, 196, 70, 200)); gold.putalpha(ImageChops.multiply(rim, Image.new('L', (S, S), 170)))
bg = Image.alpha_composite(bg, gold)

def place(img, cx, cy, h, rot=0):
    k = h / img.height
    im = img.resize((int(img.width * k), int(h)), Image.LANCZOS)
    if rot:
        im = im.rotate(rot, resample=Image.BICUBIC, expand=True)
    bg.alpha_composite(im, (int(cx - im.width / 2), int(cy - im.height / 2)))

# skyline behind, a little darker
skyd = sky.copy(); px = skyd.split(); skyd = Image.merge('RGBA', [p.point(lambda v: int(v * 0.82)) for p in px[:3]] + [px[3]])
pass

# the orbit ring: back half (behind the C)
def ring(front):
    # the logo's orbit: a glowing gold band, tapered at both ends, tilted up to the right
    R = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(R)
    box = (S * 0.06, S * 0.44, S * 0.94, S * 0.78)
    a0, a1 = (196, 344) if not front else (16, 176)
    steps = 60
    for k in range(steps):
        u = k / steps
        taper = math.sin(u * math.pi) ** 0.7
        s0 = a0 + (a1 - a0) * u
        s1 = a0 + (a1 - a0) * (u + 1.0 / steps) + 0.6
        for w, col in [(90, (255, 140, 20, 70)), (52, (255, 160, 35, 190)), (30, (255, 200, 80, 255)), (11, (255, 250, 215, 255))]:
            ww = max(1, int(w * taper))
            d.arc(box, s0, s1, fill=col, width=ww)
    R = R.filter(ImageFilter.GaussianBlur(1.5))
    return R.rotate(14, resample=Image.BICUBIC, center=(S / 2, S * 0.61))
bg = Image.alpha_composite(bg, ring(False))
place(C, S * 0.5, S * 0.6, S * 0.58)
bg = Image.alpha_composite(bg, ring(True))
place(crown, S * 0.43, S * 0.27, S * 0.29, rot=10)

# shadow under everything inside the tile edge is fine; final sizes
icon = bg
icon.save('icon-1024.png')
for s in [512, 256, 192, 128, 64, 48, 32, 16]:
    icon.resize((s, s), Image.LANCZOS).save(f'icon-{s}.png')
# preview sheet
P = Image.new('RGBA', (1400, 560), (235, 235, 235, 255))
P.alpha_composite(icon.resize((512, 512), Image.LANCZOS), (20, 24))
x = 560
for s in [256, 128, 64, 48, 32, 16]:
    P.alpha_composite(icon.resize((s, s), Image.LANCZOS), (x, 280 - s // 2)); x += s + 30
D = Image.new('RGBA', (1400, 560), (30, 30, 34, 255)); D.alpha_composite(P.crop((540, 0, 1400, 560)), (0, 0))
P.save('preview.png')

# ---- layers for Android adaptive icons (foreground on transparent, background gradient) and other formats
tile = icon
bg = Image.new('RGBA', (S, S), (0, 0, 0, 0))
bg = Image.alpha_composite(bg, ring(False))
place(C, S * 0.5, S * 0.6, S * 0.58)
bg = Image.alpha_composite(bg, ring(True))
place(crown, S * 0.43, S * 0.27, S * 0.29, rot=10)
fg = bg
fg.save('fg-2048.png')
# adaptive: the art must sit inside the middle 66 % (safe zone 288 of 432)
A = 432
fga = Image.new('RGBA', (A, A), (0, 0, 0, 0))
f2 = fg.resize((int(A * 0.70), int(A * 0.70)), Image.LANCZOS)
fga.alpha_composite(f2, ((A - f2.width) // 2, (A - f2.height) // 2 + 4))
fga.save('adaptive-fg-432.png')
grad.resize((A, A), Image.LANCZOS).save('adaptive-bg-432.png')
mono = Image.new('RGBA', (A, A), (255, 255, 255, 0)); mono.putalpha(fga.getchannel('A')); mono.save('adaptive-mono-432.png')
tile.save('app_icon.ico', sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])

# copy into the project
G = os.path.join(ROOT, 'godot')
icon.resize((256, 256), Image.LANCZOS).save(os.path.join(G, 'icon.png'))
os.makedirs(os.path.join(G, 'ui/icon'), exist_ok=True)
for src, dst in [('icon-512.png', 'app_icon.png'), ('app_icon.ico', 'app_icon.ico'), ('icon-192.png', 'android_192.png'),
                 ('adaptive-fg-432.png', 'adaptive_fg.png'), ('adaptive-bg-432.png', 'adaptive_bg.png'), ('adaptive-mono-432.png', 'adaptive_mono.png')]:
    shutil.copy(src, os.path.join(G, 'ui/icon', dst))
shutil.copy('icon-1024.png', os.path.join(ROOT, 'tools/brand/chiloz-world-app-icon-1024.png'))
os.makedirs(os.path.join(ROOT, 'tools/brand/linux-icons'), exist_ok=True)
for sz in [16, 24, 32, 48, 64, 128, 256, 512]:                     # for the Linux .deb (hicolor icon theme)
    icon.resize((sz, sz), Image.LANCZOS).save(os.path.join(ROOT, 'tools/brand/linux-icons/%d.png' % sz))
print('app icon written')
