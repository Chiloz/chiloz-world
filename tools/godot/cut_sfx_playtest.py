#!/usr/bin/env python3
"""Play-test 1: real CC0 recordings -> single game sounds in godot/audio/sfx (numpy only).

Input: a folder of 16-bit WAVs decoded from the downloaded CC0 files (godot/tools/audio_decode.gd decodes ogg/mp3).
Usage:  python3 tools/godot/cut_sfx_playtest.py <decoded_dir> <oga_dir_with_splash_wavs> godot/audio/sfx
Every source, its author and licence is listed in SOURCES below and in REPORT_PLAYTEST1.md.

For each walking recording it finds the footsteps (energy onsets at least 0.28 s apart), cuts each one with a short
fade, removes rumble below 70 Hz, optionally adds a little 2-6 kHz "crunch", levels them to the same loudness and
keeps the cleanest N.
"""
import sys, wave, os
import numpy as np

SR = 44100

# kind -> list of (decoded file, what it is). All Creative Commons 0 (public domain).
SOURCES = {
    "grass": ["grass_685286.wav", "grass_682128.wav"],             # emilgasi / HenKonen (freesound, CC0)
    "sand": ["Fantozzi-SandL1.wav", "Fantozzi-SandL2.wav", "Fantozzi-SandL3.wav", "Fantozzi-SandR1.wav",
             "Fantozzi-SandR2.wav", "Fantozzi-SandR3.wav", "sand_383490.wav"],  # Fantozzi (OpenGameArt, CC0) / Daphne_in_Wonderland (freesound, CC0)
    "wetsand": ["wetsand_539175.wav"],                                # bruno.auzet (freesound, CC0)
    "puddle": ["puddle_531566.wav", "puddle_787465.wav"],             # patchytherat / pascalcolors (freesound, CC0)
    "wet": ["wetconcrete_215990.wav", "wetconcrete_454023.wav"],      # bushi3593 / kyles (freesound, CC0)
    "swim_stroke": ["swim_438845.wav"],                               # craigsmith (freesound, CC0)
    "drip": ["drips_155457.wav", "drips_683343.wav"],                 # Zwecker / eqavox (freesound, CC0)
}
# kind -> (how many to keep, length after the onset (s), loudness target (RMS), crunch boost dB)
SHAPE = {
    "grass": (6, 0.32, 0.21, 4.0),
    "sand": (6, 0.34, 0.21, 1.5),
    "wetsand": (5, 0.36, 0.21, 0.0),
    "puddle": (6, 0.45, 0.21, 0.0),
    "wet": (6, 0.30, 0.21, 0.0),
    "swim_stroke": (4, 0.75, 0.17, 0.0),
    "drip": (5, 0.35, 0.12, 0.0),
}


def read(path):
    w = wave.open(path)
    n, ch, sr = w.getnframes(), w.getnchannels(), w.getframerate()
    d = np.frombuffer(w.readframes(n), dtype=np.int16).astype(np.float32) / 32768.0
    if ch > 1:
        d = d.reshape(-1, ch).mean(1)
    if sr != SR:
        t = np.arange(int(len(d) * SR / sr)) * sr / SR
        d = np.interp(t, np.arange(len(d)), d).astype(np.float32)
    return d


def write(path, d):
    d = np.clip(d, -1, 1)
    w = wave.open(path, "wb")
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes((d * 32767).astype(np.int16).tobytes())
    w.close()


def filt(d, lo=70.0, crunch_db=0.0):
    n = 1 << int(np.ceil(np.log2(len(d) + 1)))
    f = np.fft.rfft(d, n)
    fr = np.fft.rfftfreq(n, 1 / SR)
    g = np.clip((fr - lo * 0.5) / (lo * 0.5), 0, 1)                  # high-pass
    if crunch_db:
        g = g * (1 + (10 ** (crunch_db / 20) - 1) * np.exp(-((np.log2(np.maximum(fr, 1) / 3500.0)) ** 2) / 0.5))
    return np.fft.irfft(f * g, n)[: len(d)].astype(np.float32)


def onsets(d, gap=0.28):
    win = int(0.01 * SR)
    e = np.sqrt(np.convolve(d * d, np.ones(win) / win, mode="same"))
    thr = max(np.percentile(e, 60) * 3.0, e.max() * 0.12)
    out, last = [], -1e9
    i = 0
    while i < len(e):
        if e[i] > thr and i - last > gap * SR:
            j = i + int(0.06 * SR)
            pk = i + int(np.argmax(e[i:j])) if j < len(e) else i
            out.append((i, e[pk], e[max(0, i - int(0.05 * SR)):i].mean() + 1e-6))
            last = i
            i += int(gap * SR)
        else:
            i += 1
    return out


def cut(d, at, length):
    a = max(0, at - int(0.012 * SR))
    b = min(len(d), at + int(length * SR))
    s = d[a:b].copy()
    fi = int(0.004 * SR)
    s[:fi] *= np.linspace(0, 1, fi)
    fo = min(int(min(0.12, length * 0.4) * SR), len(s) // 2)
    s[-fo:] *= np.linspace(1, 0, fo) ** 2
    return s


def level(s, target):
    """short-term loudness (the loudest 50 ms) to target, peaks kept under -1 dB"""
    win = int(0.05 * SR)
    r = np.sqrt(np.convolve(s * s, np.ones(win) / win, mode="valid").max()) + 1e-9 if len(s) > win else np.sqrt((s * s).mean()) + 1e-9
    s = s * (target / r)
    # soft limiter on the brief peaks only (recorded steps are very spiky): above 0.6 they bend smoothly toward 1.0
    a = np.abs(s)
    over = a > 0.6
    s[over] = np.sign(s[over]) * (0.6 + 0.38 * np.tanh((a[over] - 0.6) / 0.38))
    return s


def main():
    src, oga, out = sys.argv[1], sys.argv[2], sys.argv[3]
    for kind, files in SOURCES.items():
        keep, length, rms, crunch = SHAPE[kind]
        cands = []
        for fn in files:
            d = filt(read(os.path.join(src, fn)), crunch_db=crunch)
            if len(d) < SR * 0.8:                       # already a single step
                cands.append((10.0, cut(d, int(np.argmax(np.abs(d) > np.abs(d).max() * 0.2)), length)))
                continue
            for at, pk, before in onsets(d):
                if at + int(length * SR) > len(d):
                    continue
                cands.append((pk / before, cut(d, at, length)))
        cands.sort(key=lambda c: -c[0])                 # the cleanest (loudest over what was before them) first
        picked = [c[1] for c in cands[:keep]]
        for i, s in enumerate(picked):
            name = "%s_%d.wav" % (("step_" + kind) if kind in ("grass", "sand", "wetsand", "puddle", "wet") else kind, i + 1)
            write(os.path.join(out, name), level(s, rms))
        print("%-12s %d candidates -> %d kept" % (kind, len(cands), len(picked)))
    # big splashes (jumping in): Peludo, OpenGameArt "Water Splash and sand footsteps", CC0
    for i, fn in enumerate(["splash1_0.wav", "splash2_0.wav"]):
        d = filt(read(os.path.join(oga, fn)), lo=50.0)
        at = int(np.argmax(np.abs(d) > np.abs(d).max() * 0.15))
        write(os.path.join(out, "splash_big_%d.wav" % (i + 1)), level(cut(d, at, 1.6), 0.33))
    # the waterfall roar: VKProduktion "Waterfall 02 (loop)", freesound 215711, CC0 - a seamless loop
    d = filt(read(os.path.join(src, "waterfall_215711.wav")), lo=40.0)
    xf = int(1.0 * SR)
    body = d[: len(d) - xf].copy()
    body[:xf] = body[:xf] * np.linspace(0, 1, xf) + d[len(d) - xf:] * np.linspace(1, 0, xf)
    write(os.path.join(out, "falls_roar_loop.wav"), level(body, 0.25))
    print("splash_big x2, falls_roar_loop (%.1f s)" % (len(body) / SR))


if __name__ == "__main__":
    main()
