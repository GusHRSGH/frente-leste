"""Gives the tanks' guns their crack, weight and roll, from recordings of real guns.

    python tools/audio/tank_takes.py FOLDER BARE

FOLDER holds the USC mp3s in `usc/`. BARE holds the guns as they were before this (git show
93f1f03:assets/audio/field/tank_...). Chosen by the user: number 2 of the samples. Engines and tracks: engines.py.
"""
import sys
from pathlib import Path

import numpy as np

from dress_guns import cut, db, eq, level, save
from field_cuts import OUT, SR, fade, load

CLEAR = ("highpass=f=32,equalizer=f=70:t=q:w=0.8:g=2,equalizer=f=280:t=q:w=0.8:g=-5,equalizer=f=1600:t=q:w=0.9:g=3,"
         "equalizer=f=4500:t=q:w=0.7:g=7,lowpass=f=15000")


def lowpass(y, f):
    return np.fft.irfft(np.fft.rfft(y) / np.sqrt(1 + (np.fft.rfftfreq(len(y), 1 / SR) / f) ** 4), len(y))


def bright(y, much=1.0):
    """Gives a dull take its top back: overtones made from what is in it."""
    q = np.tanh(y / (y.std() * 2.2 + 1e-9))
    q -= lowpass(q, 2500)
    return y + (y - lowpass(y, 2500)) * much * .6 + q * y.std() / (q.std() + 1e-9) * .1 * much


def lay(parts):
    z = np.zeros(max(int(t * SR) + len(y) for t, y, _ in parts))
    for t, y, g in parts:
        i = int(t * SR)
        z[i:i + len(y)] += y * db(g)
    return z


def main():
    src, bare = Path(sys.argv[1]), Path(sys.argv[2])
    usc = lambda k: next((src / "usc").glob(f"*{k}*.mp3"))
    put = lambda name, y: save(OUT / "field" / f"{name}.ogg", y)
    snap = [cut(load(usc(k), eq(-4, 4)), t, .3) for k, t in (("R12-37", 6.2), ("Cannon_shot_CS", .02))]
    blow = [cut(load(usc(k), eq(8, -20, 150)), t, 1.7) for k, t in (("Single_heavy_explosions_1", .02), ("Explosion_good", .1))]
    away = [cut(load(usc("R09-47"), eq(3, -8, 1500)), t, 4.2, fall=.8) for t in (.49, 6.71)]
    for size, low, roll in (("big", -8, -16), ("mid", -11, -19)):
        for i, p in enumerate(sorted(bare.glob(f"tank_{size}_*.ogg"))):
            y = bright(load(p, CLEAR).astype(float))
            put(p.stem, lay([(0, level(y), 0), (0, snap[i % 2], -8), (.004, blow[i % 2], low), (.3, away[i % 2], roll)]) * .23)


if __name__ == "__main__":
    main()
