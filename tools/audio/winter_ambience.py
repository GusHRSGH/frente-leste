"""Cuts the winter ambience out of the free recordings listed in docs/FIELD_AUDIO.md.

    python tools/audio/winter_ambience.py FOLDER_WITH_THE_RECORDINGS

The recordings are named by their Freesound number (505999.ogg, ...). Needs ffmpeg and numpy.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np

SR = 44100
SRC = Path(sys.argv[1])
OUT = Path(__file__).resolve().parents[2] / "assets" / "audio" / "ambience"


def load(name, chain):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(SRC / f"{name}.ogg"), "-ac", "1", "-ar", str(SR),
                          "-af", chain, "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).copy()


def save(name, x, peak_db, rms_db=None):
    if rms_db is not None:
        x = x * 10 ** (rms_db / 20) / max(np.sqrt(np.mean(x ** 2)), 1e-9)
    top = np.abs(x).max()
    if rms_db is None or top > 10 ** (peak_db / 20):
        x = x * 10 ** (peak_db / 20) / max(top, 1e-9)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-",
                    "-c:a", "libvorbis", "-q:a", "4", str(OUT / f"{name}.ogg")], input=x.astype(np.float32).tobytes(), check=True)
    print(name, round(len(x) / SR, 1), "s")


def envelope(x, win):
    n = len(x) // win
    return np.sqrt(np.mean(x[:n * win].reshape(n, win) ** 2, axis=1))


def bed(name, src, secs, chain):
    """The steadiest stretch, its end faded into its beginning."""
    x = load(src, chain)
    win = SR // 4
    e = 20 * np.log10(envelope(x, win) + 1e-6)
    fade = 4
    k = (secs + fade) * 4
    best = min(range(8, len(e) - k - 8, 4), key=lambda i: np.ptp(np.percentile(e[i:i + k], [2, 99.5])) + abs(np.median(e[i:i + k]) - np.median(e)))
    y = x[best * win:best * win + (secs + fade) * SR]
    n = fade * SR
    t = np.linspace(0, np.pi / 2, n)
    out = y[:secs * SR].copy()
    out[:n] = y[:n] * np.sin(t) + y[secs * SR:secs * SR + n] * np.cos(t)
    save(name, out, -3.0, -20.0)


def calls(name, src, count, secs, chain, peak):
    """The passages that stand out most from their surroundings, faded in and out."""
    x = load(src, chain)
    win = SR // 10
    e = envelope(x, win)
    k = int(secs * 10)
    score = np.convolve(e, np.ones(k), "valid") / k - np.median(e)
    for i in range(1, count + 1):
        b = int(np.argmax(score))
        y = x[b * win:(b + k) * win].copy()
        n = int(0.35 * SR)
        y[:n] *= np.linspace(0, 1, n) ** 2
        y[-2 * n:] *= np.linspace(1, 0, 2 * n) ** 2
        save(f"{name}_{i:02d}", y, peak)
        score[max(0, b - k):b + k] = -1


bed("bed_blizzard_01", "505999", 48, "highpass=f=70,lowpass=f=7000")
calls("winter_pine", "798280", 4, 4.0, "highpass=f=180,lowpass=f=8000", -8.0)
calls("winter_crows", "98379", 4, 6.0, "highpass=f=350,lowpass=f=7000", -9.0)
calls("winter_dogs", "705299", 4, 8.0, "highpass=f=200,lowpass=f=4500", -9.0)
