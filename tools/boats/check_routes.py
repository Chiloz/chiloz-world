#!/usr/bin/env python3
"""Checks godot/data/fleet_routes.json: sails all ships through a whole timetable and prints the closest any two come (hull to hull),
how near they get to the shore, and their speeds.   python3 tools/boats/check_routes.py"""
import json, math, os, sys
import numpy as np
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'godot')
D = json.load(open(R + '/data/fleet_routes.json')); F = json.load(open(R + '/world/boats/fleet.json'))
T = D['period']
sea_x = lambda z: 276 + 7 * math.sin(z * .028) + 3 * math.sin(z * .071 + 1)
class Ship:
    def __init__(s, k, d):
        s.k = k; s.d = d; P = np.array(d['route'], float); n = len(P); loop = d['loop']; s.loop = loop
        pts = []; marks = []
        for i in range(n if loop else n - 1):
            a, b = P[i], P[(i + 1) % n]
            pa = P[i - 1] if (loop or i > 0) else a - (b - a); nb = P[(i + 2) % n] if (loop or i + 2 < n) else b + (b - a)
            la = np.linalg.norm(b - a)
            ta = (b - pa) / np.linalg.norm(b - pa) * la / 3; tb = (nb - a) / np.linalg.norm(nb - a) * la / 3
            marks.append(len(pts))
            for u in np.linspace(0, 1, 40, endpoint=False):
                pts.append((1-u)**3*a + 3*(1-u)**2*u*(a+ta) + 3*(1-u)*u*u*(b-tb) + u**3*b)
        if not loop: marks.append(len(pts))
        pts.append(P[0] if loop else P[-1]); s.p = np.array(pts)
        s.c = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(s.p, axis=0), axis=1))]); s.L = s.c[-1]
        s.st = [(s.c[marks[q[0]]], q[1], q[2]) for q in d['stops']]
        i = F[k]; s.half = (i['water'][1] - i['water'][0]) / 2; s.beam = max(i['half'])
    def at(s, x):
        x = x % s.L if s.loop else min(max(x, 0), s.L); return np.array([np.interp(x, s.c, s.p[:, 0]), np.interp(x, s.c, s.p[:, 1])])
    def pos(s, t):
        t %= T; n = len(s.st)
        for q in range(n):
            a, b = s.st[q], s.st[(q + 1) % n]
            if (t - a[1]) % T <= a[2] - a[1]: x, v = a[0], 0; break
            dur = (b[1] - a[2]) % T; u = (t - a[2]) % T
            if u < dur:
                D = (b[0] - a[0]) if not s.loop else ((b[0] - a[0]) % s.L or s.L); r = min(60, dur * .25); V = D / (dur - r)
                x = a[0] + (V*u*u/(2*r) if u < r else V*(u - r/2) if u < dur - r else D - V*(dur-u)**2/(2*r)); v = abs(V) * min(1, u/r, (dur-u)/r); break
        h = s.half * .6
        if s.loop: d = s.at(x + h) - s.at(x - h)
        else:
            y = min(max(x, 5), s.L - 5); d = s.at(y + 5) - s.at(y - 5)
        return s.at(x), d / np.linalg.norm(d), v
S = {k: Ship(k, d) for k, d in D['ships'].items()}
def sd(p1, q1, p2, q2):
    a = np.linspace(0, 1, 15)[:, None]; A = p1 + (q1 - p1) * a; B = p2 + (q2 - p2) * a
    return np.linalg.norm(A[:, None] - B[None], axis=2).min()
best = {}; vm = {}; shore = {}
for t in range(0, T, 2):
    st = {k: s.pos(t) for k, s in S.items()}
    ks = list(S)
    for i, a in enumerate(ks):
        p, d, v = st[a]; vm[a] = max(vm.get(a, 0), v); e = S[a].half
        for q in (p + d * e, p - d * e, p): shore[a] = min(shore.get(a, (9e9,)), (q[0] - sea_x(q[1]) - (0 if abs(q[1]) < 600 else 402), t, q.round().tolist()))
        for b in ks[i+1:]:
            p2, d2, _ = st[b]
            if np.linalg.norm(p - p2) > 400: continue
            m = sd(p - d*(e-S[a].beam), p + d*(e-S[a].beam), p2 - d2*(S[b].half-S[b].beam), p2 + d2*(S[b].half-S[b].beam)) - S[a].beam - S[b].beam
            if m < best.get((a, b), (9e9,))[0]: best[a, b] = (round(m, 1), t, p.round().tolist(), p2.round().tolist())
for k, s in S.items(): print(k, 'route %.0f m, top speed %.1f m/s' % (s.L, vm[k]), 'shore', shore[k])
bad = 0
for k, v in sorted(best.items(), key=lambda q: q[1][0]): print(' ', k, v); bad += v[0] < 25 and not (v[0] > 5 and 'ferry' in k)
sys.exit(1 if bad else 0)
