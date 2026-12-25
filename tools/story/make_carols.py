#!/usr/bin/env python3
"""The kalimba by the Christmas tree (2026-12-25): "Jingle Bells" (Pierpont, 1857) and "Silent Night" (Gruber, 1818), both long free of rights,
   played by the instruments of make_sounds.py.   python3 tools/story/make_carols.py -> godot/audio/story/carols.ogg (a loop)"""
import re, os
src = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'make_sounds.py')).read()
exec(compile(src[:src.index('# ---- single sounds')].replace('__file__', repr(os.path.abspath(__file__))), 'sounds', 'exec'))
N = dict(C=60, D=62, E=64, F=65, G=67, A=69, B=71)
def notes(s): return [((N[a[0]] + 12 * a[1:].count("'") - 12 * a[1:].count(',') + a.count('#')), float(b)) for a, b in (x.split(':') for x in s.split())]
JV = "G,:1 E:1 D:1 C:1 G,:3 G,:.5 G,:.5 G,:1 E:1 D:1 C:1 A,:4 A,:1 F:1 E:1 D:1 B,:4 G:1 G:1 F:1 D:1 E:4 " \
     "G,:1 E:1 D:1 C:1 G,:4 G,:1 E:1 D:1 C:1 A,:3 A,:1 A,:1 F:1 E:1 D:1 G:1 G:1 G:1 G:1 A:1 G:1 F:1 D:1 C:2 G:2 "
JC = "E:1 E:1 E:2 E:1 E:1 E:2 E:1 G:1 C:1.5 D:.5 E:4 F:1 F:1 F:1.5 F:.5 F:1 E:1 E:1 E:.5 E:.5 E:1 D:1 D:1 E:1 D:2 G:2 " \
     "E:1 E:1 E:2 E:1 E:1 E:2 E:1 G:1 C:1.5 D:.5 E:4 F:1 F:1 F:1.5 F:.5 F:1 E:1 E:1 E:.5 E:.5 G:1 G:1 F:1 D:1 C:4 "
SN = "G:1.5 A:.5 G:1 E:3 G:1.5 A:.5 G:1 E:3 D':2 D':1 B:3 C':2 C':1 G:3 A:2 A:1 C':1.5 B:.5 A:1 G:1.5 A:.5 G:1 E:3 A:2 A:1 C':1.5 B:.5 A:1 G:1.5 A:.5 G:1 E:3 " \
     "D':2 D':1 F':1.5 D':.5 B:1 C':3 E':3 C':1.5 G:.5 E:1 G:1.5 F:.5 D:1 C:6 "
JH = "C C C F F G G C C C C F F G G C".split(); JCH = "C C C C F C D G C C C C F C G C".split(); SH = "C C C C G G C C F F C C F F C C G G C C C G C C".split()
ROOT = dict(C=48, F=41, G=43, D=50)
B1, B2 = 60 / 132, 60 / 84
def length(s, b): return sum(d for _, d in notes(s)) * b
gap = 1.6; T = length(JV + JC, B1) + gap + length(SN, B2) + 3
mix = np.zeros((int((T + 5) * R), 2))
def put(x, at, pan, v):
    a = int(at * R); e = min(len(mix), a + len(x)); mix[a:e] += np.stack([x * (1 - pan), x * (1 + pan)], 1)[:e - a] * v
def play(s, chords, b, per, at, bells):
    t = at
    for m, d in notes(s): put(kalimba(m + 12, 2.6), t, .1, .8); put(glass(m + 24, 1.6), t, -.3, .07); t += d * b
    for i, c in enumerate(chords):
        a = at + i * per * b; r = ROOT[c]; put(kalimba(r + 12, 2.6), a, -.2, .5)
        for j in range(1, int(per)): put(kalimba(r + (19 if j % 2 else 24 if per == 4 else 16 + 12 * 0 + 12), 1.8), a + j * b, -.35, .22)
        if bells:
            for j in range(int(per) * 2):
                n = filt(rng.standard_normal(int(.12 * R)), 'highpass', 6500) * np.exp(-np.arange(int(.12 * R)) / R * 45); put(n, a + j * b / 2, .4, .05 if j % 2 else .09)
    return t
assert abs(length(JV, 1) - 64) < .01 and abs(length(JC, 1) - 64) < .01 and abs(length(SN, 1) - 72) < .01, (length(JV, 1), length(JC, 1), length(SN, 1))
t = play(JV, JH, B1, 4, 0, True); t = play(JC, JCH, B1, 4, t, True); play(SN, SH, B2, 3, t + gap, False)
m = hall(mix, 2.2, .22)[:int(T * R)]; f = int(1.5 * R); m[-f:] *= np.linspace(1, 0, f)[:, None]
ogg('carols', norm(m, .85), 3); print('%.0f s' % (len(m) / R))
