"""Gives each small arm its body, and cuts the echo that rolls over the field after the last round.

    python tools/audio/dress_guns.py FOLDER_WITH_THE_USC_MP3 FOLDER_WITH_THE_BARE_TAKES

The bare takes are the gun recordings as they were before this (git show 93f1f03:assets/audio/field/...): run on takes
that are already dressed it would add the body twice. Each keeps its own recording; a low thump from a rifle shot
(R30-21) goes under it, automatic fire is cut short so that one round does not cover the next, and all come out equally
loud but for the step given here. The echo (G35-18) is heard by `Sound._roll()`. Chosen by the user among three samples.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np

from field_cuts import OUT, SR, fade, load

#        seconds kept, step in dB, body in dB
GUNS = {"kar98k": (.9, 0, -6), "mosin": (.9, 0, -4.5), "svt40": (.9, -.5, -6), "pistol": (.6, -3, -12),
        "mp40": (.16, -.5, -12), "ppsh41": (.12, -1, -15), "mg34": (.13, 2, -8), "dp28": (.18, 1.5, -7)}
THUMPS, ROLLS = (.41, 4.26, 8.12, 11.98), (2.5, 10.21, 17.92, 25.63, 33.34)


def eq(low, high, lp=16000):
    return f"highpass=f=28,equalizer=f=90:t=q:w=0.8:g={low},equalizer=f=4200:t=q:w=0.7:g={high},lowpass=f={lp}"


def db(v):
    return 10 ** (v / 20)


def level(y):
    n = max(1, len(y) // 441)
    return y / np.sqrt((y[:n * 441].reshape(n, 441) ** 2).mean(1)).max()


def start(x, t):
    a = max(0, int((t - .01) * SR))
    z = np.abs(x[a:a + int(.06 * SR)])
    return max(0, a + int(np.argmax(z > .35 * z.max())) - int(.004 * SR))


def cut(x, t, secs, rise=.0008, fall=.5):
    i = start(x, t)
    return level(fade(x[i:i + int(secs * SR)], rise, secs * fall))


def save(path, y):
    if np.abs(y).max() > .97:
        y = np.where(np.abs(y) > .7, np.sign(y) * (.7 + .27 * np.tanh((np.abs(y) - .7) / .27)), y)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", "-c:a", "libvorbis",
                    "-q:a", "6", str(path)], input=y.astype(np.float32).tobytes(), check=True)


def main():
    usc, bare = Path(sys.argv[1]), Path(sys.argv[2])
    find = lambda k: next(usc.glob(f"*{k}*.mp3"))
    low = load(find("R30-21"), eq(8, -20, 230))
    thumps = [cut(low, t, .34) for t in THUMPS]
    for gun, (secs, step, body) in GUNS.items():
        for i, p in enumerate(sorted(bare.glob(f"{gun}_*.ogg"))):
            y = cut(load(p, eq(2, 1)), 0, min(secs, .9))
            t = thumps[i % 4][:int(.11 * SR)] if secs < .5 else thumps[i % 4]
            if secs < .5:
                y, t = y * np.linspace(1, 0, len(y)) ** .6, t * np.linspace(1, 0, len(t)) ** .7
            z = np.zeros(max(len(y), len(t)))
            z[:len(y)] += y
            z[:len(t)] += t * db(body)
            save(OUT / "field" / p.name, z * .2 * db(step))
    x = load(find("G35-18"), eq(3, -3, 3000))
    for i, t in enumerate(ROLLS):
        j = start(x, t) + int(.12 * SR)
        save(OUT / "field" / f"roll_{i + 1:02d}.ogg", level(fade(x[j:j + int(2.4 * SR)], .05, 1.8)) * .2)


if __name__ == "__main__":
    main()
