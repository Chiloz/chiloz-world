#!/usr/bin/env python3
"""The sounds of THE BROKEN CROWN, chapter 5 and the finale (2026-12-24, cloud Claude). Everything is made here, nothing downloaded:
   crystal.wav (the singing crystals; the game changes the pitch), stone_slide.wav, clunk.wav, whoosh.wav, boom_1/2.wav, crackle.wav,
   vault_hum.ogg (loop) and crown_theme.ogg (the finale; the melody is the one the crystals teach you).
   python3 tools/story/make_sounds.py      -> godot/audio/story/   (needs numpy, scipy, ffmpeg)"""
import numpy as np, subprocess, wave, os
from scipy.signal import butter, sosfilt, fftconvolve
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../godot/audio/story'); os.makedirs(OUT, exist_ok=True)
R = 44100; rng = np.random.default_rng(5)
t_ = lambda s: np.arange(int(s * R)) / R
def filt(x, kind, f): return sosfilt(butter(2, f, kind, fs=R, output='sos'), x, axis=0)
def norm(x, p=0.9): return x / np.max(np.abs(x)) * p
def wav(name, x, r=R):
    x = (np.clip(x, -1, 1) * 32767).astype('<i2')
    with wave.open(f'{OUT}/{name}.wav', 'wb') as w: w.setnchannels(1 if x.ndim == 1 else 2); w.setsampwidth(2); w.setframerate(r); w.writeframes(x.tobytes())
def ogg(name, x, q=4):
    wav('_tmp', x); subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', f'{OUT}/_tmp.wav', '-c:a', 'libvorbis', '-q:a', str(q), f'{OUT}/{name}.ogg'], check=True); os.remove(f'{OUT}/_tmp.wav')
hz = lambda m: 440 * 2 ** ((m - 69) / 12)
def kalimba(m, s=2.6, v=1.0):
    t, f = t_(s), hz(m)
    x = np.sin(2*np.pi*f*t)*np.exp(-t*1.9) + .28*np.sin(2*np.pi*2*f*t+.4)*np.exp(-t*4) + .20*np.sin(2*np.pi*5.4*f*t)*np.exp(-t*13) + .1*np.sin(2*np.pi*8.9*f*t)*np.exp(-t*26)
    x += .05*filt(rng.standard_normal(len(t)), 'bandpass', [900, 5000])*np.exp(-t*90)
    return x*v*np.minimum(1, t/.002)*np.minimum(1, (s-t)/.05)
def glass(m, s=3.2):
    t, f = t_(s), hz(m)
    return sum(a*np.sin(2*np.pi*f*k*t+p)*np.exp(-t*d) for k, a, d, p in [(1,1,1.5,0),(1.004,.5,1.4,1),(2.76,.32,3.2,.3),(5.4,.14,6,.7),(8.93,.06,11,0)])*np.minimum(1, t/.004)*np.minimum(1, (s-t)/.1)
def strings(m, s, v=1.0, att=1.2, bright=1.0):
    t, f = t_(s), hz(m); x = np.zeros((len(t), 2))
    for i, det in enumerate((-.11, -.05, .0, .06, .12)):
        vib = 1 + .0022*np.sin(2*np.pi*(4.7+i*.13)*t + i*1.7)
        ph = 2*np.pi*np.cumsum(f*2**(det/12)*vib)/R + i*2.1
        y = sum(np.sin(k*ph)/k**(1.75-.35*bright) for k in range(1, 9) if f*k < 9000)
        x[:, 0] += y*(1-.15*i); x[:, 1] += y*(.4+.15*i)
    env = np.minimum(1, t/att)*np.minimum(1, (s-t)/1.0)
    return x*env[:, None]*v*.16
def voice(m, s, v=1.0):                                                   # an "ah" choir: formants over a saw
    x = strings(m, s, 1.0, 1.4, 1.6); y = sum(filt(x, 'bandpass', [c*.88, c*1.12])*g for c, g in ((730, 1), (1090, .55), (2440, .2)))
    return y*v*3.0
def drum(v=1.0):
    t = t_(1.4); return v*(np.sin(2*np.pi*(46*t + 34*(1-np.exp(-t*22))/22))*np.exp(-t*3.6) + .25*filt(rng.standard_normal(len(t)), 'lowpass', 500)*np.exp(-t*18))
def hall(x, s=2.8, wet=.3):
    n = int(s*R); ir = rng.standard_normal((n, 2))*np.exp(-np.arange(n)/R*2.6)[:, None]; ir = filt(filt(ir, 'lowpass', 5200), 'highpass', 180); ir /= np.sqrt((ir**2).sum(0))
    out = np.zeros((len(x)+n-1, 2)); out[:len(x)] = x
    for c in (0, 1): out[:, c] += wet*fftconvolve(x[:, c], ir[:, c])
    return out
# ---- single sounds
wav('crystal', norm(glass(72), .75))                                       # C5; the five crystals are 0, 2, 4, 7, 9 half steps up
t = t_(2.4); n = filt(filt(rng.standard_normal(len(t)), 'lowpass', 420), 'highpass', 40)*(1+.6*np.sin(2*np.pi*11*t+3*np.sin(2*np.pi*1.3*t)))
wav('stone_slide', norm(n*np.minimum(1, t/.15)*np.where(t < 1.9, 1, np.exp(-(t-1.9)*14)) + .9*np.where(t > 1.9, np.sin(2*np.pi*52*(t-1.9))*np.exp(-(t-1.9)*12), 0)*.12*4, .8))
t = t_(.5); wav('clunk', norm(np.sin(2*np.pi*140*t)*np.exp(-t*26)+.5*np.sin(2*np.pi*391*t)*np.exp(-t*34)+.4*filt(rng.standard_normal(len(t)), 'bandpass', [500, 3000])*np.exp(-t*70), .7))
t = t_(1.6); w = rng.standard_normal(len(t)); wav('whoosh', norm(filt(w, 'bandpass', [250, 1500])*np.sin(np.pi*np.minimum(1, t/1.6))**2, .55))
for i in (1, 2):
    t = t_(2.6); n = rng.standard_normal(len(t))
    x = 1.6*np.sin(2*np.pi*(38+6*i)*t+5*np.exp(-t*12))*np.exp(-t*4.4) + filt(n, 'lowpass', 900-250*i)*np.exp(-t*(5+i)) + .3*filt(n, 'highpass', 1800)*np.exp(-t*38)
    wav(f'boom_{i}', norm(filt(x, 'lowpass', 3500), .85))
t = t_(1.8); x = np.zeros(len(t))
for _ in range(130):
    a = int(rng.beta(1.6, 2.4)*1.6*R); k = int(.02*R); x[a:a+k] += rng.uniform(.2, 1)*rng.standard_normal(k)*np.exp(-np.arange(k)/R*260)
wav('crackle', norm(filt(x, 'highpass', 1500), .5))
L = 16; t = t_(L); f = lambda k: round(k*L)/L                                # whole periods: the loop has no seam
x = np.stack([sum(a*np.sin(2*np.pi*f(q)*t+p+c)*(1+.35*np.sin(2*np.pi*f(m)*t+p)) for q, a, m, p in ((49, 1, .125, 0), (73.5, .6, .1875, 1), (98, .4, .25, 2), (147.1, .16, .125, 3), (220.6, .06, .3125, .5))) for c in (0, .5)], 1)
ogg('vault_hum', norm(x, .4), 3)
# ---- the crown's theme: 84 beats a minute, C major. The crystals' melody is E G A G E D
B = 60/84; N = 4*B; tot = 34*N; mix = np.zeros((int((tot+6)*R), 2))
def put(x, at, pan=0.0, v=1.0):
    a = int(at*R)
    if x.ndim == 1: x = np.stack([x*np.sqrt((1-pan)/2), x*np.sqrt((1+pan)/2)], 1)*1.2
    e = min(len(mix), a+len(x)); mix[a:e] += x[:e-a]*v
CH = {'C': (48, 55, 60, 64), 'G': (43, 55, 59, 62), 'Am': (45, 52, 60, 64), 'F': (41, 53, 57, 60), 'Dm': (50, 53, 57, 62), 'Em': (40, 52, 55, 59)}
prog = ['C','C','Am','F', 'C','G','Am','F', 'C','G','Am','F', 'C','G','F','G', 'Am','F','C','G', 'Am','F','C','G', 'F','G','Am','C', 'F','G','C','C', 'C','C']
mel = [(0,76),(1,79),(2,81),(3,79), (4,76),(5.5,74)]                                       # two bars: E G A G | E . D
ans = [(0,72),(1,74),(2,76),(3,79), (4,77),(5,76),(6,74)]
high = [(0,84),(1.5,83),(2,81),(3,79), (4,81),(5,79),(6,76), (8,77),(9,79),(10,81),(11,84), (12,83),(14,79)]
for i, c in enumerate(prog):
    a, k = i*N, i/len(prog); full = i >= 8; big = 16 <= i < 32
    lvl = .35 if i < 4 else .55 if i < 8 else .8 if i < 16 else 1.05 if i < 32 else .7
    for m in CH[c][1:]: put(strings(m, N+1.0, lvl*.8, 1.0 if i < 8 else .5, .7+.5*full), a)
    put(strings(CH[c][0]-(12 if CH[c][0] > 47 else 0), N+1.0, lvl, .6, .5), a)
    if big: [put(voice(m+12, N+1.0, .55), a) for m in CH[c][1:]]
    if i < 32:                                                              # kalimba arpeggio
        pat = [0, 2, 3, 2, 1, 3, 2, 3]
        for j, q in enumerate(pat): put(kalimba(CH[c][q]+12, 2.0, .30 if i < 8 else .24), a+j*B/2, -.5+.14*j)
    if 8 <= i < 32: put(drum(.5 if i < 16 else .8), a); put(drum(.35 if i < 16 else .6), a+2.5*B); 
    if big: put(drum(.45), a+3.5*B)
def tune(notes, bar, v, oct=0, extra=False):
    for b, m in notes:
        put(kalimba(m+oct, 3.0, v), bar*N+b*B, .12); put(glass(m+oct, 3.0), bar*N+b*B, -.2, v*.16)
        if extra: put(strings(m+oct, 1.5*B+.5, 1.0, .12, 1.6), bar*N+b*B, v=v*.8)
for bar, v in ((4, .8), (8, .85), (12, .9)): tune(mel, bar, v); tune(ans, bar+2, v)
for bar in (16, 20): tune(high, bar, .8, 0, True)
tune(mel, 24, .9, 0, True); tune(ans, 26, .9, 0, True); tune(mel, 28, 1, 0, True)
tune([(0, 79), (1, 76), (2, 74), (4, 72)], 30, 1.0, 0, True)
put(glass(84, 3.2), 31*N, 0, .3); put(kalimba(72, 3.0, .7), 32*N); put(kalimba(79, 3.0, .5), 32*N+B); put(kalimba(84, 3.0, .5), 32*N+2*B)
sw = t_(2*N); put(filt(rng.standard_normal(len(sw)), 'highpass', 3000)*(sw/(2*N))**3*.12, 14*N)                    # a breath before the big part
m = hall(mix, 3.0, .33)[:int((tot+4)*R)]; m = np.tanh(norm(m, 1.5))*.8; f = int(4*R); m[-f:] *= np.linspace(1, 0, f)[:, None]**1.5
ogg('crown_theme', norm(m, .88), 5); print('theme %.1f s, melody at %.1f s, big part at %.1f s' % (len(m)/R, 4*N, 16*N))
