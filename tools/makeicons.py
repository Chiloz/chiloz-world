#!/usr/bin/env python3
"""Builds the PWA icon set in public/icons/ from the JOKACHI JKC mark (public/assets/billboards/jkc.webp).
Run from anywhere:  python3 tools/makeicons.py     (needs Pillow). Output is committed; re-run only if the logo changes.

The JKC mark is dark blue on transparent, so every icon sits on a light plate. Maskable icons keep the mark inside the
central 60% (Android crops to a circle / squircle, safe zone is the middle 80%).
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / 'public' / 'assets' / 'billboards' / 'jkc.webp'
OUT = ROOT / 'public' / 'icons'
OUT.mkdir(parents=True, exist_ok=True)

logo = Image.open(SRC).convert('RGBA')
logo = logo.crop(logo.getbbox())                       # trim the transparent margin so scaling is predictable


def plate(size, radius_frac=0.0):
    """Soft pale-sky plate with a faint glow in the middle."""
    img = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    px = Image.new('RGB', (size, size))
    top, bot = (250, 253, 255), (196, 220, 255)
    d = ImageDraw.Draw(px)
    for y in range(size):
        t = y / (size - 1)
        d.line([(0, y), (size, y)], fill=tuple(round(top[i] + (bot[i] - top[i]) * t) for i in range(3)))
    glow = Image.new('L', (size, size), 0)
    ImageDraw.Draw(glow).ellipse([size * .18, size * .18, size * .82, size * .82], fill=150)
    glow = glow.filter(ImageFilter.GaussianBlur(size * .12))
    px = Image.composite(Image.new('RGB', (size, size), (255, 255, 255)), px, glow.point(lambda v: v // 2))
    mask = Image.new('L', (size, size), 255)
    if radius_frac:
        mask = Image.new('L', (size, size), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, size - 1, size - 1], radius=int(size * radius_frac), fill=255)
    img.paste(px, (0, 0), mask)
    return img


def icon(size, fill=0.62, radius_frac=0.0):
    base = plate(size, radius_frac)
    w = int(size * fill)
    h = round(logo.height * w / logo.width)
    if h > size * fill:
        h = int(size * fill); w = round(logo.width * h / logo.height)
    mark = logo.resize((w, h), Image.LANCZOS)
    shadow = Image.new('RGBA', base.size, (0, 0, 0, 0))
    sh = Image.new('RGBA', mark.size, (10, 30, 90, 70)); sh.putalpha(mark.getchannel('A').point(lambda a: a * 70 // 255))
    shadow.paste(sh, ((size - w) // 2, (size - h) // 2 + max(2, size // 90)), sh)
    shadow = shadow.filter(ImageFilter.GaussianBlur(size / 90))
    base = Image.alpha_composite(base, shadow)
    base.alpha_composite(mark, ((size - w) // 2, (size - h) // 2))
    return base


def save(img, name):
    img.save(OUT / name, optimize=True)
    print('wrote', name, img.size)


# "any" icons: full-bleed square (the OS rounds it); a little more breathing room is not needed
save(icon(192, .70), 'icon-192.png')
save(icon(512, .70), 'icon-512.png')
# maskable: content inside the middle 60%
save(icon(192, .52), 'maskable-192.png')
save(icon(512, .52), 'maskable-512.png')
# iOS rounds the corners itself and dislikes transparency
save(icon(180, .66).convert('RGB'), 'apple-touch-icon.png')
save(icon(48, .78), 'favicon-48.png')
save(icon(32, .8), 'favicon-32.png')
# shortcut icons (96px, shown in the long-press menu)
for name, tint in [('town', (47, 128, 237)), ('city', (60, 70, 120)), ('beach', (240, 170, 60)), ('mountain', (60, 130, 90))]:
    im = icon(96, .66)
    ring = Image.new('RGBA', (96, 96), (0, 0, 0, 0))
    ImageDraw.Draw(ring).rectangle([0, 88, 96, 96], fill=tint + (255,))
    im.alpha_composite(ring)
    save(im, 'shortcut-' + name + '.png')

# iOS launch images: dark game background, light logo plate in the middle
SPLASH = [  # (css width, css height, device pixel ratio)
    (430, 932, 3), (393, 852, 3), (428, 926, 3), (390, 844, 3), (375, 812, 3), (414, 896, 3), (414, 896, 2),
    (375, 667, 2), (320, 568, 2), (834, 1194, 2), (820, 1180, 2), (768, 1024, 2), (744, 1133, 2),
]
sp = OUT / 'splash'; sp.mkdir(exist_ok=True)
for cw, ch, r in SPLASH:
    W, H = cw * r, ch * r
    can = Image.new('RGB', (W, H), (4, 6, 12))
    g = Image.new('L', (W, H), 0)
    ImageDraw.Draw(g).ellipse([W * .1, H * .22, W * .9, H * .78], fill=90)
    g = g.filter(ImageFilter.GaussianBlur(min(W, H) * .18))
    can = Image.composite(Image.new('RGB', (W, H), (18, 36, 26)), can, g)
    s = int(min(W, H) * .34)
    tile = icon(s, .72, .22)
    can.paste(tile, ((W - s) // 2, int(H * .40 - s / 2)), tile)
    can.save(sp / f'splash-{W}x{H}.png', optimize=True)
print('splash images:', len(SPLASH))
