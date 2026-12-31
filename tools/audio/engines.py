"""Every tank's own engine and tracks, out of the few free recordings there are of real tanks.

    python tools/audio/engines.py FOLDER OUT

FOLDER holds the recordings named in docs/FIELD_AUDIO.md ("Real tanks"): USC mp3s in `usc/`, the sound of the two T-34 films
as `t34_idle.wav` and `t34_drive.wav`, the Sherman as `368670.ogg` and `368671.ogg`. For each kind of tank two loops are made: `run_<kind>_idle` and `run_<kind>_drive`,
the second with the tracks in it. A recording is slowed for a big engine and quickened for a small one, a copy an octave
lower gives it the bottom the tape has not got, and its bands are brought to the balance that kind should have. Real
sound all through; the numbers are ours.
"""
import sys
from pathlib import Path

import numpy as np

from dress_guns import db, level, save
from field_cuts import SR, load

EDGES = np.array((30, 60, 90, 140, 220, 350, 600, 1000, 1800, 3000, 5000, 10000), float)
T_IDLE, T_DRIVE, SHER_IDLE, SHER = "t34_idle", "t34_drive", "368670", "368671"
LIGHT, SQUEAK, SLOW, NEAR, PASS, ARMY = "G15-21", "G15-24", "G15-25", "G15-26", "G15-23", "Army_tank"
# kind: standing, moving and tracks as (recording, second, speed); how loud the tracks are under the engine, dB; then
# how many dB each band has standing, moving and in the tracks.
KINDS = {
    "t34": ((T_IDLE, 12, 1), (T_DRIVE, 8, 1), (ARMY, 14, 1), -4, (-5, -14, -8, -15, -9, -12, -12, -8, -17, -23, -20),
            (-22, -20, -5, -6, -9, -11, -13, -9, -18, -21, -16), (-22, -19, -12, -10, -9, -6, -9, -8, -9, -13, -21)),
    "kv": ((T_IDLE, 13, .84), (T_DRIVE, 9, .86), (NEAR, 22, .8), -4, (-9, -10, -3, -9, -12, -14, -13, -14, -22, -27, -27),
           (-13, -6, -8, -9, -8, -10, -12, -12, -19, -22, -20), (-43, -35, -25, -18, -8, -5, -6, -8, -12, -17, -21)),
    "is": ((T_IDLE, 12, .92), (T_DRIVE, 8.5, .92), (NEAR, 152, .85), -6, (-12, -2, -7, -18, -15, -14, -14, -15, -21, -24, -29),
           (-6, -6, -7, -10, -14, -12, -13, -14, -19, -21, -17), (-29, -25, -18, -16, -7, -6, -6, -8, -13, -16, -16)),
    "bt": ((SHER_IDLE, 24, 1.16), (SHER, 44.5, 1.12), (SQUEAK, 48, 1.15), -8, (-3, -15, -9, -12, -11, -12, -12, -11, -17, -22, -27),
           (-23, -20, -6, -6, -11, -9, -12, -10, -15, -17, -14), (-34, -25, -20, -16, -13, -9, -8, -6, -6, -10, -17)),
    "t26": ((LIGHT, 38, 1.1), (LIGHT, 26, 1.12), (ARMY, 24, 1.2), -8, (-2, -12, -19, -10, -10, -16, -21, -22, -26, -31, -38),
            (-17, -2, -15, -10, -11, -13, -13, -13, -18, -20, -18), (-34, -27, -23, -19, -16, -9, -10, -6, -6, -7, -16)),
    "t60": ((LIGHT, 37, 1.3), (LIGHT, 27, 1.3), (SQUEAK, 44, 1.3), -8, (-5, -5, -10, -11, -13, -13, -16, -15, -21, -24, -21),
            (-10, -4, -9, -12, -11, -13, -13, -10, -18, -20, -16), (-33, -26, -22, -18, -14, -8, -9, -5, -8, -9, -18)),
    "pz2": ((SHER_IDLE, 12, 1.28), (LIGHT, 28, 1.2), (SLOW, 50, 1.2), -7, (-7, -8, -4, -10, -15, -15, -15, -14, -14, -19, -21),
            (-15, -5, -7, -9, -14, -13, -12, -10, -15, -15, -16), (-41, -32, -28, -22, -19, -13, -11, -6, -5, -7, -12)),
    "pz38": ((LIGHT, 38, .95), (LIGHT, 26, .95), (SLOW, 26, 1.1), -6, (-12, -7, -10, -4, -10, -9, -13, -19, -23, -23, -24),
             (-12, -5, -11, -6, -14, -9, -15, -14, -18, -21, -25), (-50, -45, -25, -18, -16, -13, -6, -4, -9, -12, -20)),
    "pz3": ((SHER_IDLE, 14, 1), (SHER, 44.5, 1), (SLOW, 24, 1), -9, (-15, -2, -8, -9, -12, -18, -20, -24, -31, -29, -32),
            (-9, -7, -5, -9, -11, -12, -12, -21, -24, -21, -19), (-29, -25, -20, -20, -15, -10, -9, -6, -5, -9, -15)),
    "pz4": ((SHER_IDLE, 20, .93), (SHER, 45, .93), (PASS, 64, 1), -7, (-8, -5, -13, -8, -10, -9, -11, -13, -19, -25, -31),
            (-16, -9, -6, -10, -4, -16, -16, -17, -22, -19, -18), (-32, -23, -21, -15, -12, -10, -9, -6, -6, -8, -14)),
    "pz5": ((SHER_IDLE, 26, .86), (SHER, 44.5, .87), (NEAR, 156, .9), -5, (-11, -14, -8, -4, -8, -10, -14, -18, -22, -26, -34),
            (-18, -16, -11, -5, -7, -9, -11, -12, -15, -18, -19), (-31, -22, -18, -14, -10, -8, -5, -7, -12, -12, -17)),
    "pz6": ((SHER_IDLE, 12, .77), (SHER, 45, .79), (NEAR, 20, .72), -5, (-14, -10, -3, -8, -9, -14, -16, -14, -20, -19, -26),
            (-17, -13, -8, -5, -9, -11, -10, -13, -18, -21, -22), (-48, -40, -20, -20, -15, -8, -6, -5, -10, -12, -14)),
    "half": ((LIGHT, 37, .84), (LIGHT, 28, .9), (SLOW, 56, 1.3), -10, (-4, -4, -11, -16, -20, -23, -24, -23, -25, -31, -31),
             (-8, -20, -10, -6, -13, -7, -9, -12, -14, -18, -20), (-47, -30, -20, -17, -15, -12, -7, -3, -10, -11, -15)),
}
_read = {}


def take(src, key):
    if key not in _read:
        near = [p for p in (src / f"{key}.ogg", src / f"{key}.wav") if p.exists()]
        _read[key] = load(near[0] if near else next((src / "usc").glob(f"*{key}*.mp3")), "highpass=f=24").astype(float)
    return _read[key]


def loop(x, at, speed, secs, seam=.7):
    """A steady stretch played at `speed`, its end faded into its own start."""
    n = int((secs + seam) * SR)
    x = x[int(at * SR):int(at * SR + n * speed) + 2]
    low = np.interp(np.arange(n) * speed / 2, np.arange(len(x)), x)  # the same, an octave down
    x = np.interp(np.arange(n) * speed, np.arange(len(x)), x)
    f = np.fft.rfftfreq(n, 1 / SR)
    x = x + np.fft.irfft(np.fft.rfft(low) / (1 + (f / 85) ** 6), n) * 1.5
    w, c = int(.8 * SR), np.concatenate([[0], np.cumsum(x ** 2)])
    i = np.arange(n)
    a, b = np.maximum(0, i - w // 2), np.minimum(n, i + w // 2)
    x = x / (np.sqrt((c[b] - c[a]) / (b - a)) + 1e-6)
    k = int(seam * SR)
    t = np.linspace(0, np.pi / 2, k)
    y = x[:-k].copy()
    y[:k] = x[:k] * np.sin(t) + x[-k:] * np.cos(t)
    return y


def weigh(y, want, most=16.0):
    """Turns the bands of a loop up or down, the curve running smoothly from one to the next."""
    s, f = np.fft.rfft(y), np.fft.rfftfreq(len(y), 1 / SR)
    mid = np.log(np.sqrt(EDGES[1:] * EDGES[:-1]))
    want = np.maximum(np.array(want, float), -34)
    g = np.zeros(len(mid))
    for _ in range(12):
        z = np.abs(s * db(np.interp(np.log(np.maximum(f, 1)), mid, g))) ** 2
        now = 10 * np.log10(np.array([z[(f >= a) & (f < b)].sum() for a, b in zip(EDGES, EDGES[1:])]) + 1e-9)
        now -= 10 * np.log10(z[f > 30].sum())
        g += (want - now) * .7
        g = np.clip(g, np.median(g) - 26, np.median(g) + most)
    cut = 1 / (1 + (28 / np.maximum(f, 1)) ** 8) / (1 + (f / 13500) ** 10)
    y = np.fft.irfft(s * db(np.interp(np.log(np.maximum(f, 1)), mid, g)) * cut, len(y))
    return y / y.std() * db(-20)


def main():
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    for kind, (idle, full, track, under, *bands) in KINDS.items():
        secs = min([8] + [(len(take(src, key)) / SR - at) / speed - .75 for key, at, speed in (full, track)])
        rest = weigh(loop(take(src, idle[0]), *idle[1:], 6 if idle[0] == T_IDLE else 8), bands[0])
        y = weigh(loop(take(src, full[0]), *full[1:], secs), bands[1])
        y = y + weigh(loop(take(src, track[0]), *track[1:], secs), bands[2]) * db(under)
        save(out / f"run_{kind}_idle_01.ogg", rest)
        save(out / f"run_{kind}_drive_01.ogg", y / y.std() * db(-20))


if __name__ == "__main__":
    main()
