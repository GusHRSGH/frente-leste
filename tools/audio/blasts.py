"""Explosions on the ground, a tank blowing up and shells glancing off armour, out of old public-domain recordings.

    python tools/audio/blasts.py FOLDER SET OUT

FOLDER holds the USC mp3s in `usc/` and Yle's ricochets as `401921.ogg`; SET is A or B; OUT gets the .ogg files.
Tape recordings of blasts are thin and die at once, so each is split into six bands and every band is led along a curve of
its own: a blow at the first instant, highs gone in half a second, lows and middles rolling on. The curves are ours.
"""
import sys
from pathlib import Path

import numpy as np

from dress_guns import db, level, save, start
from field_cuts import SR, fade, load

BANDS = ((20, 90), (90, 250), (250, 800), (800, 2500), (2500, 6000), (6000, 16000))
TIMES = (0, .05, .12, .25, .4, .7, 1, 1.5, 2, 3, 4, 5.5)
CURVES = {  # dB, by band and time
    "small": ((-10, -7, -5, -14, -26, -32, -37, -44, -55, -70, -75, -80), (0, -3, -7, -12, -16, -21, -25, -31, -35, -43, -55, -70),
              (-3, -6, -11, -14, -17, -21, -24, -28, -30, -36, -50, -66), (-9, -10, -13, -15, -18, -24, -28, -34, -40, -50, -64, -76),
              (-13, -15, -17, -20, -25, -34, -42, -54, -62, -72, -78, -80), (-16, -17, -21, -29, -37, -48, -56, -62, -68, -76, -80, -80)),
    "big": ((-4, 0, 0, -4, -14, -23, -29, -34, -38, -52, -66, -78), (-5, -7, -9, -12, -15, -17, -18, -19, -21, -25, -30, -40),
            (-9, -13, -14, -15, -17, -19, -20, -21, -22, -25, -30, -42), (-12, -17, -18, -18, -20, -24, -27, -31, -34, -40, -48, -60),
            (-16, -22, -23, -25, -30, -36, -42, -48, -53, -62, -70, -78), (-20, -27, -29, -35, -43, -51, -57, -62, -67, -74, -80, -80)),
    "far": ((-5, -3, -6, -14, -18, -24, -31, -42, -52, -70, -80, -80), (0, -5, -7, -13, -16, -21, -25, -27, -29, -33, -38, -48),
            (-4, -9, -12, -15, -17, -23, -26, -28, -30, -34, -40, -52), (-11, -18, -20, -21, -24, -31, -37, -42, -47, -56, -66, -78),
            (-20, -29, -31, -35, -41, -51, -60, -70, -76, -80, -80, -80), (-32, -42, -47, -54, -62, -72, -80, -80, -80, -80, -80, -80)),
    "tank": ((-8, -5, -2, 0, -4, -15, -24, -29, -34, -45, -60, -76), (-6, -6, -6, -10, -12, -14, -15, -18, -21, -24, -28, -38),
             (-9, -10, -9, -11, -12, -13, -15, -17, -19, -22, -27, -38), (-11, -13, -13, -15, -17, -20, -23, -28, -33, -42, -50, -64),
             (-14, -17, -18, -19, -23, -29, -36, -44, -52, -64, -72, -80), (-18, -21, -22, -26, -33, -40, -46, -52, -58, -68, -76, -80)),
    "glance": ((-20, -17, -15, -20, -32, -42, -50, -58, -66, -76, -80, -80), (-8, -5, -5, -10, -14, -22, -33, -46, -60, -76, -80, -80),
               (-5, 0, -4, -7, -10, -15, -21, -32, -48, -72, -80, -80), (-5, -2, -2, -6, -9, -14, -19, -29, -46, -72, -80, -80),
               (-6, -5, -6, -11, -18, -28, -38, -54, -70, -80, -80, -80), (-5, -5, -8, -14, -19, -28, -37, -58, -74, -80, -80, -80)),
}
# What each take is made of: file, second, speed, dB. Blows at several speeds sound like different shells.
C, H, G, W, T, P, M = "R30-06", "Heavy_sharp", "G33-19", "G33-07", "G33-03", "R30-07", "G35-15"
MIX = {"A": {
    "small": [[(T, 14.24, 1.1, 0), (C, 3.17, 1.35, -6)], [(T, 23.85, 1, 0), (C, 9.77, 1.4, -6)], [(M, 15.12, 1.15, 0), (T, 14.24, .9, -4)],
              [(T, 43.06, 1.05, 0), (G, 11.19, 1.4, -5)], [(M, 30.57, 1, 0), (C, 24.71, 1.3, -5)], [(M, 21.39, 1.2, 0), (T, 23.85, 1.2, -5)]],
    "big": [[(C, 3.17, 1, 0), (G, 27.7, .9, -5)], [(C, 9.77, .95, 0), (P, 4.21, .9, -5)], [(C, 24.71, 1, 0), (G, 11.19, .85, -5)],
            [(P, 12.57, .95, 0), (C, 9.77, .8, -4)], [(C, 3.17, .85, 0), (P, 19.98, .9, -4)], [(P, 19.98, 1, 0), (C, 24.71, .85, -3)]],
    "tank": [[(C, 9.77, .75, 0), (H, .08, .8, -4)], [(C, 24.71, .72, 0), (P, 12.57, .7, -4)], [(C, 3.17, .7, 0), (H, .08, .9, -5)]],
}, "B": {
    "small": [[(W, 18.76, 1.2, 0), (T, 23.85, 1, -3)], [(W, 52.51, 1.1, 0), (M, 15.12, 1, -4)], [(G, 27.7, 1.3, 0), (T, 43.06, 1, -3)],
              [(W, 31.42, 1.3, 0), (M, 30.57, .9, -4)], [(G, 19.16, 1.35, 0), (T, 14.24, 1, -3)], [(M, 21.39, 1, 0), (W, 18.76, 1, -4)]],
    "big": [[(G, 27.7, .95, 0), (H, .08, 1, -3)], [(W, 18.76, .8, 0), (G, 11.19, .9, -2)], [(H, .08, 1, 0), (P, 4.21, 1, -4)],
            [(G, 19.16, .85, 0), (W, 52.51, .8, -3)], [(H, .08, .88, 0), (G, 27.7, .8, -3)], [(W, 31.42, .75, 0), (P, 12.57, .9, -3)]],
    "tank": [[(H, .08, .75, 0), (G, 27.7, .7, -3)], [(G, 11.19, .68, 0), (W, 18.76, .65, -3)], [(H, .08, .66, 0), (P, 4.21, .7, -3)]],
}}
FAR = [(("G33-32", s, v, 0),) for s, v in ((2.87, 1), (15.41, 1.05), (25.7, .95), (36.68, 1), (47.82, .92), (61.4, 1.08))]
HIT, RICO, YLE, TONE = "Metal_hits_against", "BLLTRico_Rifle", "401921", "Misc_metal"
GLANCE = {"A": [[(HIT, a, .55, 0), (T, b, 1.5, -3), (RICO, c, .72, -3)] for a, b, c in
                ((.56, 14.24, 1.77), (10.41, 23.85, 3.61), (12.81, 43.06, 5.18), (5.13, 14.24, .18), (8.06, 23.85, 9.65), (15.3, 43.06, 11.48))],
          "B": [[(HIT, a, .45, 0), (TONE, d, .4, -4), (M, b, 1.6, -3), (YLE, c, v, 0)] for a, d, b, c, v in
                ((2.89, 5.55, 15.12, 22.71, .7), (12.81, 3.14, 30.57, 26.33, .62), (.56, 9.02, 21.39, 26.33, .78), (10.41, 5.55, 15.12, 22.71, .58),
                 (5.13, 11.58, 30.57, 8.85, .5), (15.3, 3.14, 21.39, 22.71, .82))]}
_read = {}


def part(src, key, at, speed, secs):
    if key not in _read:
        p = src / f"{key}.ogg"
        _read[key] = load(p if p.exists() else next((src / "usc").glob(f"*{key}*.mp3")), "highpass=f=24").astype(float)
    x = _read[key]
    i = start(x, at)
    y = x[i:i + int(secs * SR * speed)]
    return level(np.interp(np.arange(int(len(y) / speed)) * speed, np.arange(len(y)), y))


def lead(y, curve, secs, up, times=TIMES, step=441, w=.03):
    n = int(secs * SR)
    y = np.pad(y, (0, max(0, n - len(y))))[:n]
    spec, f = np.fft.rfft(y), np.fft.rfftfreq(n, 1 / SR)
    knots = np.arange(0, n, step)
    out = np.zeros(n)
    w = int(w * SR)
    for (a, b), c in zip(BANDS, curve):
        z = np.fft.irfft(spec / (1 + (a / np.maximum(f, 1)) ** 10) / (1 + (f / b) ** 10), n)
        s = np.concatenate([[0], np.cumsum(z ** 2)])
        lo, hi = np.maximum(0, knots - w // 3), np.minimum(n, knots + w)
        g = np.interp(knots / SR, times, c) - 10 * np.log10((s[hi] - s[lo]) / (hi - lo) + 1e-12)
        first = np.median(g[:15])
        g = np.clip(g, first - 40, first + up)  # `up` keeps the hiss of the tape from being lifted into a tail
        g = np.convolve(np.pad(g, 2, "edge"), np.ones(5) / 5, "valid")
        out += z * db(np.interp(np.arange(n), knots, g))
    return level(fade(out, .0006, secs * .3))


def main():
    src, which, out = Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3])
    out.mkdir(parents=True, exist_ok=True)
    kinds = [("burst_small", "small", MIX[which]["small"], 3.8, 15), ("burst_big", "big", MIX[which]["big"], 5.5, 20),
             ("burst_far", "far", FAR, 5., 12), ("cookoff", "tank", MIX[which]["tank"], 6.5, 20), ("wreck", "tank", MIX[which]["tank"], 5., 18),
             ("armor_skip", "glance", GLANCE[which], 2.2, 14)]
    for name, curve, takes, secs, up in kinds:
        for i, parts in enumerate(takes):
            z = np.zeros(int((secs + .1) * SR))
            for key, at, speed, g in parts:
                y = part(src, key, at, speed, secs)
                z[:len(y)] += y[:len(z)] * db(g)
            save(out / f"{name}_{i + 1:02d}.ogg", lead(z, CURVES[curve], secs, up) * .32)


if __name__ == "__main__":
    main()
