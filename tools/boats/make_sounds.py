#!/usr/bin/env python3
"""The fleet's sounds, all synthesised here (nothing downloaded): horn.wav, whistle.wav, engine_loop.wav, paddle_loop.wav, band_loop.wav"""
import numpy as np, wave, os
R = 22050; OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'godot', 'audio', 'ships')
rng = np.random.default_rng(7)
def save(n, x, peak=.85):
    x = x / np.abs(x).max() * peak; w = wave.open(os.path.join(OUT, n), 'wb'); w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes((x * 32767).astype('<i2').tobytes()); w.close(); print(n, round(len(x) / R, 2), 's')
def lp(x, f):                       # one-pole, twice, by FFT (no loop)
    X = np.fft.rfft(x); q = np.fft.rfftfreq(len(x), 1 / R); return np.fft.irfft(X / (1 + (q / f) ** 2), len(x))
def horn(fs, sec, air=.03, bright=9):
    t = np.arange(int(R * (sec + 1.6))) / R; x = 0
    for f in fs:
        ph = 2 * np.pi * f * t * (1 + .0015 * np.sin(2 * np.pi * .9 * t))
        for h in range(1, 16): x = x + np.sin(ph * h + h * .7) * np.exp(-h / bright) * (1 if h % 2 else .75)
    env = np.minimum(t / .18, 1) * np.where(t < sec, 1, np.exp(-(t - sec) * 5)); x = x * env + rng.normal(0, 1, len(t)) * air * env * np.abs(x).max()
    y = lp(x, 1400).copy()
    for d, g in ((.21, .32), (.43, .2), (.78, .12)): k = int(d * R); y[k:] += lp(x, 600)[:-k] * g      # it comes back over the water
    return y
save('horn.wav', horn([73.4, 92.5, 110.0], 2.6)); save('whistle.wav', horn([392, 494, 587], 1.7, .16, 3))
def loop(n, sec, f):
    N = int(R * sec); X = np.fft.rfft(f(np.arange(N) / R, N)); return np.fft.irfft(X, N)
def engine(t, N):
    n = np.fft.irfft(np.fft.rfft(rng.normal(0, 1, N)) / (1 + (np.fft.rfftfreq(N, 1 / R) / 140) ** 2), N)
    return sum(np.sin(2 * np.pi * f * t) * a for f, a in ((28, .8), (42, .6), (56, .5), (84.5, .25), (112, .15))) * (1 + .25 * np.sin(2 * np.pi * 3.5 * t)) + n / np.abs(n).max() * 1.1
save('engine_loop.wav', loop('e', 4, engine), .7)
def paddle(t, N):
    n = rng.normal(0, 1, N); q = np.fft.rfftfreq(N, 1 / R); n = np.fft.irfft(np.fft.rfft(n) * np.exp(-(np.log(np.maximum(q, 1) / 700) ** 2) / 1.2), N); n /= np.abs(n).max()
    b = (t * 3) % 1; return n * (.25 + np.exp(-b * 7) * np.minimum(b * 40, 1)) + .3 * np.sin(2 * np.pi * 60 * t) * np.exp(-((t * 1.5) % 1) * 9)
save('paddle_loop.wav', loop('p', 4, paddle), .7)
# the saloon band: an easy rhumba of our own, two guitars, bass, shaker and conga, 8 bars
bpm = 112; b = 60 / bpm; bars = 8; N = int(R * b * 4 * bars); mix = np.zeros(N + R * 2)
def put(x, at, g):
    k = int(at * R); mix[k:k + len(x)] += x[:len(mix) - k] * g
def pluck(f, s=.55, br=5):
    t = np.arange(int(R * s)) / R; return sum(np.sin(2 * np.pi * f * h * t) * np.exp(-t * (4 + h * 2.2)) / h ** (1 + 1 / br) for h in range(1, 9)) * np.minimum(t * 300, 1)
def bass(f):
    t = np.arange(int(R * .42)) / R; return (np.sin(2 * np.pi * f * t) + .35 * np.sin(4 * np.pi * f * t)) * np.exp(-t * 5) * np.minimum(t * 200, 1)
def hit(f, d, nz):
    t = np.arange(int(R * .25)) / R; return np.sin(2 * np.pi * f * t * (1 + .4 * np.exp(-t * 60))) * np.exp(-t * d) + rng.normal(0, 1, len(t)) * np.exp(-t * 90) * nz
note = lambda m: 440 * 2 ** ((m - 69) / 12)
CH = [(55, (67, 71, 74, 79)), (60, (67, 72, 76, 79)), (62, (66, 69, 74, 78)), (60, (67, 72, 76, 79))]      # G C D C
lead = [0, 2, 3, 2, 1, 2, 3, 1, 0, 2, 1, 3, 2, 1, 2, 0]
for bar in range(bars):
    root, ch = CH[bar % 4]; T0 = bar * 4 * b
    for i in range(16):
        m = ch[(lead[i] + (bar // 4) * (i % 3)) % 4] + (12 if (i + bar) % 5 == 0 else 0); put(pluck(note(m)), T0 + i * b / 4 + (.012 if i % 2 else 0), .30 if i % 4 else .42)
        put(rng.normal(0, 1, 700) * np.exp(-np.arange(700) / 160), T0 + i * b / 4, .035 if i % 2 else .06)
    for i in (1, 3, 5, 6): put(sum(pluck(note(x - 12), .3) for x in ch[:3]), T0 + i * b / 2, .12)
    for i, d in ((0, 0), (1.5, 7), (2, 0), (3, 4), (3.5, 7)): put(bass(note(root - 24 + d)), T0 + i * b, .75)
    for i, f in ((0, 210), (.75, 320), (1.5, 320), (2, 210), (2.5, 320), (3, 260), (3.5, 320)): put(hit(f, 22, .15), T0 + i * b, .28)
mix[:R * 2] += mix[N:N + R * 2]; save('band_loop.wav', lp(mix[:N], 5200), .8)
