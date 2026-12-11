#!/usr/bin/env python3
"""Short sound effects for the Godot app (phase G6), written to godot/audio/sfx/*.wav.

Josaphat's own recordings (public/assets/audio: citywind, forest, nature, river) carry every ambience bed.
He has no recordings for footsteps, splashes, crickets, frogs or the hush under water, so these are made here,
the same way the web game's audiosynth.js makes them: shaped noise and tones. Run it again to remake them:
    python3 tools/godot/makesfx.py
Deterministic (fixed seed), 22,050 Hz mono 16-bit. Loops (crickets, frogs, underwater) end where they begin.
"""
import os
import wave
import numpy as np
from scipy.signal import butter, lfilter

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'godot', 'audio', 'sfx')
rng = np.random.default_rng(20261211)


def t_(sec):
    return np.arange(int(sec * SR)) / SR


def white(sec):
    return rng.uniform(-1, 1, int(sec * SR))


def pink(sec):
    w = white(sec)
    b = [0.049922035, -0.095993537, 0.050612699, -0.004408786]
    a = [1, -2.494956002, 2.017265875, -0.522189400]
    return lfilter(b, a, w) * 3.0


def brown(sec):
    x = np.cumsum(white(sec)) * 0.02
    return x - lfilter([1], [1, -0.995], x) * 0.005 - np.mean(x)


def band(x, lo, hi, order=2):
    b, a = butter(order, [lo / (SR / 2), min(hi, SR / 2 - 100) / (SR / 2)], btype='band')
    return lfilter(b, a, x)


def low(x, f, order=2):
    b, a = butter(order, f / (SR / 2), btype='low')
    return lfilter(b, a, x)


def high(x, f, order=2):
    b, a = butter(order, f / (SR / 2), btype='high')
    return lfilter(b, a, x)


def env(n, attack, decay, curve=4.0):
    """attack seconds linear up, then an exponential fall that reaches silence at the end."""
    e = np.ones(n)
    a = max(1, int(attack * SR))
    e[:a] = np.linspace(0, 1, a)
    d = np.linspace(0, 1, n - a)
    e[a:] = np.exp(-curve * d) * (1 - d)
    return e


def tone(sec, f0, f1, amp=1.0):
    t = t_(sec)
    f = f0 * (f1 / f0) ** (t / sec)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * amp


def fit(x, n):
    out = np.zeros(n)
    out[:min(n, len(x))] = x[:n]
    return out


def save(name, x, peak=0.85):
    os.makedirs(OUT, exist_ok=True)
    m = np.max(np.abs(x)) or 1.0
    y = np.int16(np.clip(x / m * peak, -1, 1) * 32767)
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(y.tobytes())


def seamless(x, fade=0.4):
    """crossfade the tail into the head so the loop has no click."""
    n = int(fade * SR)
    head, tail = x[:n].copy(), x[-n:].copy()
    r = np.linspace(0, 1, n)
    x = x[:-n].copy()
    x[:n] = head * r + tail * (1 - r)
    return x


# ---------------------------------------------------------------- footsteps
def step(kind, i):
    j = 1 + (i - 1) * 0.07
    n = int(0.22 * SR)
    if kind == 'grass':
        x = band(pink(0.22), 500 * j, 2600 * j) * env(n, 0.012, 0.2, 5) + 0.25 * high(white(0.22), 3500) * env(n, 0.02, 0.2, 7)
    elif kind == 'tar':
        x = band(pink(0.22), 900 * j, 3000 * j) * env(n, 0.003, 0.1, 9) + 0.6 * fit(tone(0.08, 120 * j, 62), n) * env(n, 0.002, 0.08, 9)
    elif kind == 'wood':
        x = 0.9 * fit(tone(0.12, 165 * j, 82), n) * env(n, 0.002, 0.1, 7) + 0.5 * band(pink(0.22), 500 * j, 1600 * j) * env(n, 0.003, 0.06, 10)
    elif kind == 'floor':
        x = band(pink(0.22), 1400 * j, 4200 * j) * env(n, 0.002, 0.05, 12) + 0.7 * fit(tone(0.07, 135 * j, 70), n) * env(n, 0.002, 0.06, 10)
    else:  # water: a wading step
        x = band(white(0.35), 700 * j, 3200 * j) * env(int(0.35 * SR), 0.006, 0.3, 4)
        for _ in range(3):
            at = int(rng.uniform(0.03, 0.2) * SR)
            p = tone(0.06, rng.uniform(500, 1600), rng.uniform(900, 2600)) * env(int(0.06 * SR), 0.004, 0.05, 5) * 0.4
            x[at:at + len(p)] += p[:len(x) - at]
        return x
    return x


for kind in ['grass', 'tar', 'wood', 'floor', 'water']:
    for i in (1, 2, 3):
        save('step_%s_%d' % (kind, i), step(kind, i), 0.8)


# ---------------------------------------------------------------- water
def splash(power, sec=1.3):
    n = int(sec * SR)
    x = band(white(sec), 380, 2600) * env(n, 0.006, sec, 3.5) * 0.8 * power
    x += low(pink(sec), 1400) * env(n, 0.006, sec, 4) * 0.7 * power
    x += fit(tone(0.3, 150, 48), n) * env(n, 0.002, 0.3, 6) * 0.6 * power
    for _ in range(int(5 + 5 * power)):
        at = int(min(sec - 0.12, 0.04 + rng.uniform(0, 1) ** 1.4 * 0.7) * SR)
        f = rng.uniform(380, 1700)
        p = tone(0.08, f, f * rng.uniform(1.5, 2.3)) * env(int(0.08 * SR), 0.004, 0.08, 4) * rng.uniform(0.15, 0.35)
        x[at:at + len(p)] += p[:n - at]
    return x


save('splash_in', splash(1.2), 0.9)
save('splash_small', splash(0.55, 0.8), 0.8)
x = low(brown(0.9), 900) * env(int(0.9 * SR), 0.03, 0.9, 3)
for i in range(4):
    at = int((0.08 + i * rng.uniform(0.1, 0.22)) * SR)
    p = tone(0.05, rng.uniform(900, 2300), rng.uniform(1400, 3000)) * env(int(0.05 * SR), 0.003, 0.05, 4) * 0.35
    x[at:at + len(p)] += p[:len(x) - at]
save('splash_out', x, 0.7)
for i in (1, 2):
    sec = 0.7
    n = int(sec * SR)
    x = band(pink(sec), 300 + 80 * i, 1800) * np.sin(np.linspace(0, np.pi, n)) ** 1.5
    x += 0.3 * band(white(sec), 1800, 4500) * np.sin(np.linspace(0, np.pi, n)) ** 3
    save('swim_stroke_%d' % i, x, 0.55)

# under water: a deep hush with slow bubbles (loop)
sec = 8.4
x = low(brown(sec), 380) * 1.0 + 0.25 * low(pink(sec), 700)
for _ in range(26):
    at = int(rng.uniform(0, sec - 0.2) * SR)
    f = rng.uniform(300, 900)
    p = tone(0.12, f, f * 2.4) * env(int(0.12 * SR), 0.01, 0.12, 4) * rng.uniform(0.06, 0.18)
    x[at:at + len(p)] += p
save('underwater_loop', seamless(x), 0.6)


# ---------------------------------------------------------------- night: crickets and frogs (loops)
def crickets(sec):
    n = int(sec * SR)
    out = np.zeros(n)
    t = t_(sec)
    for k in range(7):                          # seven crickets, each with its own pitch and rhythm
        f = rng.uniform(4100, 5200)
        rate = rng.uniform(2.2, 3.6)            # chirps per second
        pulses = int(rng.integers(3, 5))
        amp = rng.uniform(0.35, 1.0) * (0.6 if k > 3 else 1.0)
        phase = rng.uniform(0, 1)
        car = np.sin(2 * np.pi * f * t)
        g = np.zeros(n)
        c = phase / rate
        while c < sec:
            for p in range(pulses):
                a = int((c + p * 0.018) * SR)
                L = int(0.012 * SR)
                if a + L < n:
                    g[a:a + L] += np.sin(np.linspace(0, np.pi, L)) ** 2
            c += 1 / rate * rng.uniform(0.92, 1.08)
        out += car * g * amp
    out = high(out, 2500) + 0.02 * band(pink(sec), 2000, 6000)
    return out


save('crickets_loop', seamless(crickets(10.4)), 0.7)


def frogs(sec):
    n = int(sec * SR)
    out = np.zeros(n)
    for k in range(5):
        f = rng.uniform(160, 420)
        c = rng.uniform(0, 1.5)
        while c < sec - 0.5:
            croaks = int(rng.integers(1, 4))
            for q in range(croaks):
                a = int((c + q * 0.22) * SR)
                L = int(0.17 * SR)
                tt = np.arange(L) / SR
                buzz = np.sign(np.sin(2 * np.pi * f * tt)) * 0.5 + np.sin(2 * np.pi * f * 2 * tt) * 0.5
                am = (0.5 + 0.5 * np.sin(2 * np.pi * 28 * tt)) * np.sin(np.linspace(0, np.pi, L)) ** 1.2
                if a + L < n:
                    out[a:a + L] += low(buzz * am, 1500) * rng.uniform(0.4, 1.0)
            c += rng.uniform(1.2, 3.2)
    return out


save('frogs_loop', seamless(frogs(12.4)), 0.6)

# ---------------------------------------------------------------- interface
save('ui_click', fit(tone(0.05, 1400, 900), int(0.06 * SR)) * env(int(0.06 * SR), 0.002, 0.05, 6), 0.5)
x = fit(tone(0.12, 660, 680), int(0.3 * SR)) * env(int(0.3 * SR), 0.004, 0.3, 5)
x += fit(np.concatenate([np.zeros(int(0.07 * SR)), fit(tone(0.15, 990, 1000), int(0.23 * SR)) * env(int(0.23 * SR), 0.004, 0.23, 5)]), len(x))
save('ui_open', x, 0.45)
x = np.zeros(int(0.5 * SR))
for i, f in enumerate([1318, 1760]):
    a = int(i * 0.08 * SR)
    p = (tone(0.4, f, f) + 0.3 * tone(0.4, f * 2.01, f * 2.01)) * env(int(0.4 * SR), 0.003, 0.4, 6)
    x[a:a + len(p)] += p[:len(x) - a]
save('coin', x, 0.5)
x = np.zeros(int(1.2 * SR))
for i, f in enumerate([880, 1108.7]):     # lift / door ding
    a = int(i * 0.35 * SR)
    p = (tone(0.8, f, f) + 0.25 * tone(0.8, f * 3, f * 3)) * env(int(0.8 * SR), 0.004, 0.8, 4)
    x[a:a + len(p)] += p[:len(x) - a]
save('ding', x, 0.45)
print('sfx written to', os.path.abspath(OUT))
