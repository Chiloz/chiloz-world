#!/usr/bin/env python3
"""Draws the Chiloz World interface kit (godot/ui/kit/*.png): toggle switches, slider knob and the small white icons
the HUD uses (settings gear, travel compass, close, back arrow, map pin, tab icons). Run again after changing it:

    python3 tools/godot/makeuikit.py

Everything is drawn with cairo (antialiased) at 2x so it stays sharp; Godot shows them at half size via the theme.
The Kenney UI pack (godot/kenney/ui, CC0) supplies the yellow buttons, check boxes and the Kenney Future font."""
import math
import os
import sys

import cairocffi as cairo

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "godot", "ui", "kit")
GOLD = (0.98, 0.78, 0.25)
GOLD_D = (0.78, 0.55, 0.10)
NAVY = (0.06, 0.10, 0.20)


def surface(w, h):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, w, h)
    return s, cairo.Context(s)


def rrect(c, x, y, w, h, r):
    c.new_sub_path()
    c.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    c.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    c.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    c.arc(x + r, y + r, r, math.pi, 3 * math.pi / 2)
    c.close_path()


def switch(on, disabled=False):
    w, h = 104, 60
    s, c = surface(w, h)
    a = 0.45 if disabled else 1.0
    # track
    rrect(c, 4, 8, w - 8, h - 16, (h - 16) / 2)
    if on:
        g = cairo.LinearGradient(0, 8, 0, h - 8)
        g.add_color_stop_rgba(0, 1.0, 0.86, 0.38, a)
        g.add_color_stop_rgba(1, *GOLD_D, a)
        c.set_source(g)
    else:
        c.set_source_rgba(0.22, 0.27, 0.38, a)
    c.fill_preserve()
    c.set_line_width(2)
    c.set_source_rgba(1, 1, 1, 0.18 * a)
    c.stroke()
    # knob with a soft shadow
    cx = w - 30 if on else 30
    c.arc(cx, h / 2 + 2, 22, 0, 2 * math.pi)
    c.set_source_rgba(0, 0, 0, 0.30 * a)
    c.fill()
    c.arc(cx, h / 2, 21, 0, 2 * math.pi)
    g = cairo.RadialGradient(cx - 6, h / 2 - 8, 2, cx, h / 2, 22)
    g.add_color_stop_rgba(0, 1, 1, 1, a)
    g.add_color_stop_rgba(1, 0.86, 0.88, 0.92, a)
    c.set_source(g)
    c.fill()
    if on:   # a small tick on the knob
        c.set_line_width(4)
        c.set_line_cap(cairo.LINE_CAP_ROUND)
        c.set_source_rgba(*GOLD_D, a)
        c.move_to(cx - 8, h / 2)
        c.line_to(cx - 2, h / 2 + 6)
        c.line_to(cx + 9, h / 2 - 7)
        c.stroke()
    return s


def knob(hl=False):
    d = 52
    s, c = surface(d, d)
    c.arc(d / 2, d / 2 + 2, 20, 0, 2 * math.pi)
    c.set_source_rgba(0, 0, 0, 0.35)
    c.fill()
    c.arc(d / 2, d / 2, 20 if not hl else 22, 0, 2 * math.pi)
    g = cairo.RadialGradient(d / 2 - 6, d / 2 - 7, 2, d / 2, d / 2, 22)
    g.add_color_stop_rgb(0, 1.0, 0.93, 0.62)
    g.add_color_stop_rgb(1, *GOLD)
    c.set_source(g)
    c.fill_preserve()
    c.set_line_width(4)
    c.set_source_rgb(1, 1, 1)
    c.stroke()
    return s


def icon(draw, size=64):
    s, c = surface(size, size)
    c.set_source_rgb(1, 1, 1)
    c.set_line_cap(cairo.LINE_CAP_ROUND)
    c.set_line_join(cairo.LINE_JOIN_ROUND)
    draw(c, size)
    return s


def gear(c, n):
    cx = cy = n / 2
    teeth = 8
    c.new_path()
    for i in range(teeth * 2):
        a0 = i * math.pi / teeth
        r = 27 if i % 2 == 0 else 21
        for k in (0, 1):
            a = a0 + (k - 0.5) * math.pi / teeth * 0.8 + math.pi / teeth * 0.5
            x, y = cx + r * math.cos(a), cy + r * math.sin(a)
            c.line_to(x, y)
    c.close_path()
    c.new_sub_path()
    c.arc_negative(cx, cy, 9, 2 * math.pi, 0)
    c.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
    c.fill()


def compass(c, n):
    cx = cy = n / 2
    c.set_line_width(5)
    c.arc(cx, cy, 26, 0, 2 * math.pi)
    c.stroke()
    a = math.radians(-40)
    ux, uy = math.cos(a), math.sin(a)
    px, py = -uy, ux
    c.move_to(cx + ux * 18, cy + uy * 18)
    c.line_to(cx + px * 7, cy + py * 7)
    c.line_to(cx - px * 7, cy - py * 7)
    c.close_path()
    c.fill()
    c.set_source_rgba(1, 1, 1, 0.55)
    c.move_to(cx - ux * 18, cy - uy * 18)
    c.line_to(cx + px * 7, cy + py * 7)
    c.line_to(cx - px * 7, cy - py * 7)
    c.close_path()
    c.fill()


def close(c, n):
    c.set_line_width(7)
    c.move_to(18, 18)
    c.line_to(n - 18, n - 18)
    c.move_to(n - 18, 18)
    c.line_to(18, n - 18)
    c.stroke()


def back(c, n):
    c.set_line_width(6)
    c.move_to(n - 14, n / 2 + 10)
    c.curve_to(n - 14, 16, 30, 16, 18, 26)
    c.stroke()
    c.move_to(10, 26)
    c.line_to(26, 14)
    c.line_to(26, 38)
    c.close_path()
    c.fill()


def pin(c, n):
    cx = n / 2
    c.move_to(cx, n - 6)
    c.curve_to(cx - 26, 30, cx - 18, 6, cx, 6)
    c.curve_to(cx + 18, 6, cx + 26, 30, cx, n - 6)
    c.close_path()
    c.new_sub_path()
    c.arc_negative(cx, 25, 8, 2 * math.pi, 0)
    c.set_fill_rule(cairo.FILL_RULE_EVEN_ODD)
    c.fill()


def monitor(c, n):           # Graphics tab
    c.set_line_width(5)
    rrect(c, 8, 10, n - 16, 34, 5)
    c.stroke()
    c.move_to(n / 2, 46)
    c.line_to(n / 2, 54)
    c.move_to(20, 56)
    c.line_to(n - 20, 56)
    c.stroke()


def cloud(c, n):             # Atmosphere tab
    c.arc(22, 38, 12, math.pi * 0.5, math.pi * 1.5)
    c.arc(32, 26, 14, math.pi, math.pi * 1.9)
    c.arc(45, 34, 11, math.pi * 1.4, math.pi * 0.5)
    c.close_path()
    c.fill()
    c.set_line_width(4)
    for x in (22, 34, 46):
        c.move_to(x, 54)
        c.line_to(x - 3, 60)
    c.stroke()


def speaker(c, n):           # Sound tab
    c.move_to(10, 26)
    c.line_to(20, 26)
    c.line_to(32, 14)
    c.line_to(32, 50)
    c.line_to(20, 38)
    c.line_to(10, 38)
    c.close_path()
    c.fill()
    c.set_line_width(5)
    c.arc(32, 32, 12, -0.8, 0.8)
    c.stroke()
    c.arc(32, 32, 22, -0.8, 0.8)
    c.stroke()


def person(c, n):            # Player tab
    c.arc(n / 2, 20, 11, 0, 2 * math.pi)
    c.fill()
    c.move_to(12, 58)
    c.curve_to(12, 34, n - 12, 34, n - 12, 58)
    c.close_path()
    c.fill()


def download(c, n):          # Updates tab
    c.set_line_width(6)
    c.move_to(n / 2, 8)
    c.line_to(n / 2, 40)
    c.stroke()
    c.move_to(n / 2 - 14, 28)
    c.line_to(n / 2, 42)
    c.line_to(n / 2 + 14, 28)
    c.stroke()
    c.move_to(10, 44)
    c.line_to(10, 56)
    c.line_to(n - 10, 56)
    c.line_to(n - 10, 44)
    c.stroke()


def isle(c, n):              # sky isle (Travel "found" cards)
    c.move_to(8, 30)
    c.line_to(n - 8, 30)
    c.line_to(n / 2 + 6, 58)
    c.line_to(n / 2 - 4, 50)
    c.close_path()
    c.fill()
    c.arc(22, 22, 8, 0, 2 * math.pi)
    c.fill()
    c.arc(36, 18, 10, 0, 2 * math.pi)
    c.fill()


def chevron(c, n):           # drop-down arrow
    c.set_line_width(7)
    c.move_to(14, 24)
    c.line_to(n / 2, 42)
    c.line_to(n - 14, 24)
    c.stroke()


def eye(c, n):               # first-person "eye view" (2026-12-19 late)
    cx, cy = n / 2, n / 2
    c.set_line_width(5)
    c.move_to(6, cy)
    c.curve_to(18, 14, n - 18, 14, n - 6, cy)
    c.curve_to(n - 18, n - 14, 18, n - 14, 6, cy)
    c.close_path()
    c.stroke()
    c.arc(cx, cy, 9, 0, 2 * math.pi)
    c.fill()


def torch(c, n):             # the torch (2026-12-19 late)
    c.save()
    c.translate(n / 2, n / 2)
    c.rotate(-math.pi / 4)
    c.rectangle(-6, 2, 12, 24)          # handle
    c.fill()
    c.move_to(-11, -8)                   # head
    c.line_to(11, -8)
    c.line_to(7, 4)
    c.line_to(-7, 4)
    c.close_path()
    c.fill()
    c.set_line_width(4)
    for a in (-0.45, 0.0, 0.45):         # rays
        c.move_to(math.sin(a) * 15, -13 - math.cos(a) * 2)
        c.line_to(math.sin(a) * 22, -13 - math.cos(a) * 11)
        c.stroke()
    c.restore()


def main():
    os.makedirs(OUT, exist_ok=True)
    out = {
        "switch_on": switch(True), "switch_off": switch(False),
        "switch_on_disabled": switch(True, True), "switch_off_disabled": switch(False, True),
        "knob": knob(), "knob_hl": knob(True),
        "ic_gear": icon(gear), "ic_travel": icon(compass), "ic_close": icon(close), "ic_back": icon(back),
        "ic_pin": icon(pin), "ic_graphics": icon(monitor), "ic_atmos": icon(cloud), "ic_sound": icon(speaker),
        "ic_player": icon(person), "ic_updates": icon(download), "ic_isle": icon(isle), "ic_chevron": icon(chevron),
        "ic_eye": icon(eye), "ic_torch": icon(torch),
    }
    for name, s in out.items():
        s.write_to_png(os.path.join(OUT, name + ".png"))
    print("wrote %d images to %s" % (len(out), os.path.normpath(OUT)))


if __name__ == "__main__":
    sys.exit(main())
