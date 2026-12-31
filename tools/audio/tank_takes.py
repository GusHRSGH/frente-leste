"""Makes the tanks' engines on the move, their guns and the shells that glance off, from recordings of real tanks.

    python tools/audio/tank_takes.py FOLDER BARE

FOLDER holds the recordings named in docs/FIELD_AUDIO.md ("Real tanks"): USC mp3s in `usc/`, sound of the two T-34 films
as `t34_idle.wav` and `t34_drive.wav`, the Sherman as `368670.ogg` and `368671.ogg`. BARE holds the guns as they were
before this (git show 93f1f03:assets/audio/field/tank_...). Chosen by the user: number 2 of the samples.
"""
import sys
from pathlib import Path

import numpy as np

from dress_guns import cut, db, eq, level, save
from field_cuts import OUT, SR, fade, load

CLEAR = ("highpass=f=32,equalizer=f=70:t=q:w=0.8:g=2,equalizer=f=280:t=q:w=0.8:g=-5,equalizer=f=1600:t=q:w=0.9:g=3,"
         "equalizer=f=4500:t=q:w=0.7:g=7,lowpass=f=15000")


def real(low, high):
    return (f"highpass=f=35,equalizer=f=65:t=q:w=0.8:g={low},equalizer=f=350:t=q:w=0.9:g=-2,"
            f"equalizer=f=3800:t=q:w=0.7:g={high},lowpass=f=13000")


def lowpass(y, f):
    return np.fft.irfft(np.fft.rfft(y) / np.sqrt(1 + (np.fft.rfftfreq(len(y), 1 / SR) / f) ** 4), len(y))


def bright(y, much=1.0):
    """Gives a dull take its top back: overtones made from what is in it."""
    q = np.tanh(y / (y.std() * 2.2 + 1e-9))
    q -= lowpass(q, 2500)
    return y + (y - lowpass(y, 2500)) * much * .6 + q * y.std() / (q.std() + 1e-9) * .1 * much


def ring(path, at, secs, chain, seam=.6):
    """A loop with no seam: its end fades into its own start. Steady in loudness."""
    x = load(path, chain)[int(at * SR):int((at + secs) * SR)].astype(float)
    w = int(.8 * SR)
    c = np.concatenate([[0], np.cumsum(x ** 2)])
    i = np.arange(len(x))
    a, b = np.maximum(0, i - w // 2), np.minimum(len(x), i + w // 2)
    e = np.sqrt((c[b] - c[a]) / (b - a)) + 1e-5
    x = x / e * np.median(e)
    k = int(seam * SR)
    t = np.linspace(0, np.pi / 2, k)
    y = x[:-k].copy()
    y[:k] = x[:k] * np.sin(t) + x[-k:] * np.cos(t)
    return y / y.std() * db(-20)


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
    put("diesel_idle_01", ring(src / "t34_idle.wav", 12, 7, real(4, 2)))
    put("diesel_drive_01", ring(src / "t34_drive.wav", 8, 8, real(3, 3)))
    put("petrol_idle_01", ring(src / "368670.ogg", 12, 14, real(1, 5)))
    put("petrol_drive_01", ring(src / "368671.ogg", 44.5, 8, real(5, 1)))

    snap = [cut(load(usc(k), eq(-4, 4)), t, .3) for k, t in (("R12-37", 6.2), ("Cannon_shot_CS", .02))]
    blow = [cut(load(usc(k), eq(8, -20, 150)), t, 1.7) for k, t in (("Single_heavy_explosions_1", .02), ("Explosion_good", .1))]
    away = [cut(load(usc("R09-47"), eq(3, -8, 1500)), t, 4.2, fall=.8) for t in (.49, 6.71)]
    for size, low, roll in (("big", -8, -16), ("mid", -11, -19)):
        for i, p in enumerate(sorted(bare.glob(f"tank_{size}_*.ogg"))):
            y = bright(load(p, CLEAR).astype(float))
            put(p.stem, lay([(0, level(y), 0), (0, snap[i % 2], -8), (.004, blow[i % 2], low), (.3, away[i % 2], roll)]) * .23)

    hits, whines = load(usc("Metal_hits_against"), eq(4, 2)), load(usc("BLLTRico_Rifle"), eq(0, 1))
    thud = cut(load(usc("Single_heavy_explosions_1"), eq(8, -20, 150)), .02, .35)
    slow = lambda y, r: np.interp(np.arange(int(len(y) / r)) * r, np.arange(len(y)), y)
    for i, (a, ra, b, rb, secs) in enumerate(((.56, .62, 1.77, .78, 1.3), (10.41, .58, 3.61, .74, 1.15), (12.81, .6, .18, .8, 1.05),
                                              (5.13, .62, 5.18, .72, 1.2))):
        hit = slow(cut(hits, a, .42 * ra), ra)
        whine = slow(cut(whines, b, secs * rb), rb)
        put(f"armor_skip_{i + 1:02d}", lay([(0, hit, 0), (.02, whine, -6), (0, thud, -8)]) * .26)


if __name__ == "__main__":
    main()
