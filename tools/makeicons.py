#!/usr/bin/env python3
"""Builds the app icon set in public/icons/ from the CHILOZ WORLD game logo (tools/brand/chiloz-world-logo.png).
Run from anywhere:  python3 tools/makeicons.py     (needs Pillow). Output is committed; re-run only if the logo changes.

This is the GAME's logo (favicon, home-screen icon, share preview). The JOKACHI mark is a separate brand and is only used
on billboards / inside the tower.
The logo is bright and has its own dark navy outline, so every icon sits on a deep-blue plate that matches the game's theme colour.
Maskable icons keep the logo inside the middle ~62% (Android crops to a circle / squircle, safe zone is the middle 80%).
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / 'tools' / 'brand' / 'chiloz-world-logo.png'
OUT = ROOT / 'public' / 'icons'
OUT.mkdir(parents=True, exist_ok=True)

logo = Image.open(SRC).convert('RGBA')
logo = logo.crop(logo.getchannel('A').point(lambda v: 255 if v > 20 else 0).getbbox())   # trim the transparent margin


def plate(w, h, radius_frac=0.0):
    """Deep-blue plate: vertical gradient plus a soft light bloom behind the logo."""
    top, bot = (22, 74, 156), (6, 24, 64)
    px = Image.new('RGB', (w, h))
    d = ImageDraw.Draw(px)
    for y in range(h):
        t = y / max(1, h - 1)
        d.line([(0, y), (w, y)], fill=tuple(round(top[i] + (bot[i] - top[i]) * t) for i in range(3)))
    glow = Image.new('L', (w, h), 0)
    ImageDraw.Draw(glow).ellipse([w * .12, h * .2, w * .88, h * .8], fill=120)
    glow = glow.filter(ImageFilter.GaussianBlur(min(w, h) * .14))
    px = Image.composite(Image.new('RGB', (w, h), (70, 150, 255)), px, glow.point(lambda v: v * 6 // 10))
    img = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    mask = Image.new('L', (w, h), 255)
    if radius_frac:
        mask = Image.new('L', (w, h), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], radius=int(min(w, h) * radius_frac), fill=255)
    img.paste(px, (0, 0), mask)
    return img


def icon(size, fill=0.84, radius_frac=0.0, w=None, h=None):
    """Logo centred on a plate. `fill` is the share of the plate width the logo may take (it is wide, so width limits it)."""
    W, H = w or size, h or size
    base = plate(W, H, radius_frac)
    lw = int(W * fill)
    lh = round(logo.height * lw / logo.width)
    if lh > H * fill:
        lh = int(H * fill); lw = round(logo.width * lh / logo.height)
    mark = logo.resize((lw, lh), Image.LANCZOS)
    x, y = (W - lw) // 2, (H - lh) // 2
    shadow = Image.new('RGBA', base.size, (0, 0, 0, 0))
    sh = Image.new('RGBA', mark.size, (0, 6, 30, 140)); sh.putalpha(mark.getchannel('A').point(lambda a: a * 140 // 255))
    shadow.paste(sh, (x, y + max(2, min(W, H) // 80)), sh)
    shadow = shadow.filter(ImageFilter.GaussianBlur(min(W, H) / 70))
    base = Image.alpha_composite(base, shadow)
    base.alpha_composite(mark, (x, y))
    return base


def save(img, name):
    img.save(OUT / name, optimize=True)
    print('wrote', name, img.size)


# "any" icons: full-bleed square (the OS rounds it)
save(icon(192, .86), 'icon-192.png')
save(icon(512, .86), 'icon-512.png')
# maskable: content inside the middle 60%
save(icon(192, .66), 'maskable-192.png')
save(icon(512, .66), 'maskable-512.png')
# iOS rounds the corners itself and dislikes transparency
save(icon(180, .84).convert('RGB'), 'apple-touch-icon.png')
save(icon(48, .94, .18), 'favicon-48.png')
save(icon(32, .96, .18), 'favicon-32.png')
# shortcut icons (96px, shown in the long-press menu)
for name, tint in [('town', (47, 128, 237)), ('city', (60, 70, 120)), ('beach', (240, 170, 60)), ('mountain', (60, 130, 90))]:
    im = icon(96, .82)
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
    tile = icon(s, .84, .22)
    can.paste(tile, ((W - s) // 2, int(H * .40 - s / 2)), tile)
    can.save(sp / f'splash-{W}x{H}.png', optimize=True)
print('splash images:', len(SPLASH))

# link-share preview (WhatsApp, Facebook, X, Google...): 1200x630, logo big on the plate
og = icon(0, .66, w=1200, h=630)
save(og.convert('RGB'), 'og-image.png')
