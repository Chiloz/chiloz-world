#!/usr/bin/env python3
"""tools/godot/makevoice.py — N4 (2026-12-20): the "babble" syllables every Chiloz World character talks with.

No downloads, no API: each syllable is synthesised here (formant synthesis: a glottal pulse train through three vowel
formant resonators, with a consonant onset: a noise burst for k/t/p/s/sh, a nasal hum for m/n, a soft glide for l/w/y).
Godot plays them in random order with a pitch per character (scripts/sound/voices.gd), so a penguin squeaks, a bunny
sounds soft, and an angry argument is fast, loud and low. Writes godot/audio/voice/syl_<c><v>.wav (22050 Hz, mono).
   python3 tools/godot/makevoice.py
"""
import math, os, random, struct, wave
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'godot', 'audio', 'voice')
VOWELS = {  # F1, F2, F3 (Hz) for a neutral adult voice; Godot pitch-shifts the whole thing per character
    'a': (800, 1250, 2600), 'e': (500, 1900, 2600), 'i': (330, 2300, 3000), 'o': (520, 900, 2500), 'u': (350, 800, 2300),
}
CONS = ['', 'b', 'd', 'k', 'l', 'm', 'n', 'p', 's', 't', 'w', 'y', 'sh', 'ch']

def resonator(x, f, bw):
    r = math.exp(-math.pi * bw / SR); th = 2 * math.pi * f / SR
    a1, a2 = -2 * r * math.cos(th), r * r; g = 1 - r
    y = np.zeros_like(x); y1 = y2 = 0.0
    for i in range(len(x)):
        v = g * x[i] - a1 * y1 - a2 * y2; y[i] = v; y2, y1 = y1, v
    return y

def glottal(n, f0, rng):
    t = np.arange(n) / SR
    vib = 1 + 0.03 * np.sin(2 * math.pi * 5.5 * t) + 0.015 * rng.standard_normal(n).cumsum() / max(1, n) * 20
    contour = np.linspace(1.04, 0.94, n)                 # syllables fall a little in pitch, like speech
    ph = np.cumsum(f0 * vib * contour / SR)
    saw = 2 * (ph % 1.0) - 1
    return (saw - np.convolve(saw, np.ones(3) / 3, 'same')) + 0.02 * rng.standard_normal(n)

def env(n, a=0.012, r=0.05):
    e = np.ones(n); ai = int(a * SR); ri = int(r * SR)
    e[:ai] = np.linspace(0, 1, ai); e[-ri:] = np.linspace(1, 0, ri) ** 1.5
    return e

def syllable(c, v, rng):
    dur = 0.13 + rng.random() * 0.05
    n = int(dur * SR)
    f1, f2, f3 = VOWELS[v]
    src = glottal(n, 190, rng)
    voiced = resonator(src, f1, 90) * 1.0 + resonator(src, f2, 110) * 0.55 + resonator(src, f3, 160) * 0.25
    voiced *= env(n)
    out = voiced.copy()
    if c:
        cn = int((0.05 if c in ('s', 'sh', 'ch') else 0.025) * SR)
        noise = rng.standard_normal(cn)
        if c in ('k', 't', 'p', 'ch', 'd', 'b'):
            f = {'k': 2200, 't': 3800, 'p': 900, 'ch': 3000, 'd': 3000, 'b': 700}[c]
            burst = resonator(noise, f, 900) * np.linspace(1, 0, cn) ** 2 * (0.9 if c in ('k', 't', 'p', 'ch') else 0.5)
            out = np.concatenate([burst, out * (1.0 if c not in ('b', 'd') else 1.0)])
        elif c in ('s', 'sh'):
            f = 5200 if c == 's' else 2800
            hiss = resonator(noise, f, 1800) * np.sin(np.linspace(0, math.pi, cn)) * 0.7
            out = np.concatenate([hiss, out])
        elif c in ('m', 'n'):
            hn = int(0.05 * SR); hs = glottal(hn, 190, rng)
            hum = resonator(hs, 260, 80) * (0.9 if c == 'm' else 0.7) * env(hn, 0.01, 0.01)
            out = np.concatenate([hum, out])
        elif c in ('l', 'w', 'y'):
            gn = int(0.04 * SR); gs = glottal(gn, 190, rng)
            gf = {'l': (360, 1300), 'w': (300, 700), 'y': (280, 2300)}[c]
            glide = (resonator(gs, gf[0], 90) + resonator(gs, gf[1], 120) * 0.4) * env(gn, 0.01, 0.005)
            out = np.concatenate([glide, out])
    out = out / (np.max(np.abs(out)) + 1e-6) * 0.85
    return out

def write(path, x):
    d = (np.clip(x, -1, 1) * 32767).astype('<i2').tobytes()
    with wave.open(path, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(d)

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    rng = np.random.default_rng(2026)
    n = 0
    for c in CONS:
        for v in VOWELS:
            write(os.path.join(OUT, f'syl_{c or "_"}{v}.wav'), syllable(c, v, rng)); n += 1
    print('wrote', n, 'syllables to', os.path.normpath(OUT))
