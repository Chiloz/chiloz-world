#!/usr/bin/env python3
"""Weather and footstep sounds for the G11 atmosphere update, written to godot/audio/sfx/*.wav.

Josaphat has recordings for wind, forest, birds and the river (public/assets/audio, used as they are), but none for
rain, thunder or footsteps on sand, concrete or puddles, so these are made here from shaped noise (like makesfx.py,
but with numpy only: the filters are done in the frequency domain, no scipy needed):
    python3 tools/godot/makesfx_atmos.py
Deterministic (fixed seed), 22,050 Hz mono 16-bit. Loops end where they begin. Drop real recordings with the same
names into godot/audio/sfx/ to replace them.
  rain_light_loop, rain_heavy_loop   rain beds (weather.gd)
  thunder_1..3                       distant rolls and a close crack (weather.gd)
  step_sand_1..3, step_concrete_1..3, step_puddle_1..3   footsteps (sound.gd)
"""
import os
import wave
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'godot', 'audio', 'sfx')
rng = np.random.default_rng(20261212)


def white(n):
    return rng.uniform(-1, 1, n)


def shape(x, lo=None, hi=None, tilt=0.0):
    """band-limit x between lo and hi Hz (soft edges) and tilt the spectrum (dB per octave)."""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if lo:
        g *= 1 / (1 + (lo / np.maximum(f, 1)) ** 4)
    if hi:
        g *= 1 / (1 + (f / hi) ** 4)
    if tilt:
        g *= (np.maximum(f, 20) / 1000.0) ** (tilt / 6.02)
    return np.fft.irfft(X * g, len(x))


def env(n, attack, curve):
    e = np.ones(n)
    a = max(1, int(attack * SR))
    e[:a] = np.linspace(0, 1, a)
    d = np.linspace(0, 1, n - a)
    e[a:] = np.exp(-curve * d) * (1 - d)
    return e


def tone(sec, f0, f1):
    t = np.arange(int(sec * SR)) / SR
    f = f0 * (f1 / f0) ** (t / sec)
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def save(name, x, peak=0.85):
    os.makedirs(OUT, exist_ok=True)
    m = np.max(np.abs(x)) or 1.0
    y = np.int16(np.clip(x / m * peak, -1, 1) * 32767)
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(y.tobytes())


def seamless(x, fade=0.5):
    n = int(fade * SR)
    head, tail = x[:n].copy(), x[-n:].copy()
    r = np.linspace(0, 1, n)
    x = x[:-n].copy()
    x[:n] = head * r + tail * (1 - r)
    return x


def drops(n, rate, lo, hi, amp):
    """many small drop ticks: a short decaying tone burst each."""
    out = np.zeros(n)
    k = int(rate * n / SR)
    for _ in range(k):
        at = rng.integers(0, n - 400)
        L = int(rng.uniform(0.004, 0.02) * SR)
        f = rng.uniform(lo, hi)
        t = np.arange(L) / SR
        out[at:at + L] += np.sin(2 * np.pi * f * t * (1 + t * 30)) * np.exp(-t * rng.uniform(200, 500)) * rng.uniform(0.2, 1.0) * amp
    return out


# ---------------------------------------------------------------- rain beds
n = int(14 * SR)
hiss = shape(white(n), 600, 9000, -2.0)
slow = 0.8 + 0.2 * np.sin(np.linspace(0, 2 * np.pi * 3, n))
light = hiss * 0.35 * slow + drops(n, 160, 1800, 5200, 0.5) + shape(drops(n, 40, 400, 1200, 0.6), 200, 3000)
save('rain_light_loop', seamless(light), 0.55)
roar = shape(white(n), 150, 7000, -3.0)
heavy = roar * 0.9 + shape(white(n), 40, 400) * 0.6 + drops(n, 650, 1200, 6000, 0.35)
save('rain_heavy_loop', seamless(heavy), 0.7)


# ---------------------------------------------------------------- thunder
def thunder(sec, crack):
    n = int(sec * SR)
    rumble = shape(white(n), 20, 180, -4.0)
    am = np.zeros(n)
    c = 0.0
    while c < sec * 0.8:                       # the roll: several swelling peals
        at = int(c * SR)
        L = int(rng.uniform(0.6, 1.8) * SR)
        e = np.sin(np.linspace(0, np.pi, L)) ** 1.5 * rng.uniform(0.4, 1.0)
        am[at:at + L] += e[:n - at]
        c += rng.uniform(0.3, 1.1)
    x = rumble * am * env(n, 0.05, 2.2) * 1.6
    x += shape(white(n), 60, 900) * am * env(n, 0.02, 3.0) * 0.35
    if crack:
        L = int(0.5 * SR)
        x[:L] += shape(white(L), 300, 6000) * env(L, 0.002, 9.0) * 2.0
    return x


save('thunder_1', thunder(7.0, False), 0.85)
save('thunder_2', thunder(9.0, False), 0.85)
save('thunder_3', thunder(6.0, True), 0.9)


# ---------------------------------------------------------------- footsteps
def step(kind, i):
    j = 1 + (i - 1) * 0.07
    n = int(0.26 * SR)
    if kind == 'sand':                          # soft crunchy shuffle, no hard click
        x = shape(white(n), 700 * j, 5200 * j, -1.0) * env(n, 0.02, 5) * 0.8
        x += drops(n, 260, 2500, 6000, 0.18) * env(n, 0.03, 4)
        x += shape(white(n), 80, 400) * env(n, 0.01, 8) * 0.5
    elif kind == 'concrete':                    # hard heel click and a gritty scrape
        x = shape(white(n), 1500 * j, 7000, 0) * env(n, 0.001, 16) * 1.0
        x += np.pad(tone(0.06, 210 * j, 95), (0, n - int(0.06 * SR))) * env(n, 0.001, 14) * 0.7
        x += shape(white(n), 2500, 8000) * env(n, 0.04, 9) * 0.12
    else:                                       # puddle: a slap and a few droplets
        x = shape(white(n), 500 * j, 4000 * j) * env(n, 0.003, 7) * 0.9
        for _ in range(4):
            at = int(rng.uniform(0.02, 0.15) * SR)
            p = tone(0.05, rng.uniform(700, 1700), rng.uniform(1200, 2800)) * env(int(0.05 * SR), 0.003, 5) * 0.35
            x[at:at + len(p)] += p[:n - at]
    return x


for kind in ['sand', 'concrete', 'puddle']:
    for i in (1, 2, 3):
        save('step_%s_%d' % (kind, i), step(kind, i), 0.8)
print('atmosphere sfx written to', os.path.abspath(OUT))
