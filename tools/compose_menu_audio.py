"""What the menu's music scripts share: notation, stereo, the echo of a hall, a loop without a seam, writing the file.

Nothing is played from here: compose_songs.py has the marches and compose_laments.py the laments, both on
recorded instruments. Needs numpy and ffmpeg.
"""
import os, subprocess, tempfile, wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
JOBS = {}  # name -> (path under assets/audio, function, arguments)


def hz(n):
    k = NOTE[n[0]] + n.count("#") - n[1:].count("b")
    return 440.0 * 2 ** ((k + 12 * (int(n[-1]) + 1) - 69) / 12)


def band(x, lo, hi):
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    X *= 1 / (1 + (lo / np.maximum(f, 1e-3)) ** 4) / (1 + (f / hi) ** 4)
    return np.fft.irfft(X, len(x))


def pan(s, p, delay=0.0):
    d = int(delay * SR)
    if d:
        s = np.concatenate([np.zeros(d), s])[:len(s)]
    a = (p + 1) * np.pi / 4
    return np.stack([s * np.cos(a), s * np.sin(a)])


def hall(x, secs, wet, rng, dark=3200, pre=.028):
    """A big stone room: noise that dies away, the high notes sooner."""
    n = int(secs * 1.3 * SR)
    t = np.arange(n) / SR
    ir = np.zeros((2, n))
    for lo, hi, k, g in [(60, 350, 1.15, 1.0), (350, 1400, 1.0, .9), (1400, dark, .7, .6), (dark, 9000, .4, .25)]:
        for c in range(2):
            ir[c] += band(rng.normal(size=n), lo, hi) * np.exp(-6.9 * t / (secs * k)) * g
    ir *= np.clip(t / .03, 0, 1)
    ir /= np.sqrt((ir ** 2).sum(axis=1, keepdims=True))
    m = x.shape[1]
    size = 1 << int(np.ceil(np.log2(m + n)))
    y = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[:, :m + n]
    d = int(pre * SR)
    out = np.zeros((2, m + n + d))
    out[:, :m] += x * (1 - wet * .45)
    out[:, d:] += y * wet
    return out


def wrap(x, n):
    """The tail of the loop over its beginning."""
    out = x[:, :n].copy()
    rest = x[:, n:]
    while rest.shape[1]:
        k = min(n, rest.shape[1])
        out[:, :k] += rest[:, :k]
        rest = rest[:, k:]
    return out


def tune(text, loud=1.0):
    """'A4:3 Bb4:.5 -:1' -> notes. A bar's loudness: '*.8' after it applies from there on."""
    out = []
    k = loud
    for w in text.split():
        if w[0] == "*":
            k = loud * float(w[1:])
        elif w != "|":
            a, b = w.split(":")
            out.append((None if a == "-" else a, float(b), k))
    return out


def run(name):
    path, fn, args = JOBS[name]
    x = fn(*args)
    assert np.isfinite(x).all()
    dst = os.path.join(OUT, path + ".ogg")
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    with tempfile.TemporaryDirectory() as d:
        w = os.path.join(d, "a.wav")
        with wave.open(w, "wb") as f:
            f.setnchannels(2)
            f.setsampwidth(2)
            f.setframerate(SR)
            f.writeframes((np.clip(x, -1, 1).T * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", w, "-c:a", "libvorbis", "-q:a", "5" if "music" in path else "3", "-map_metadata", "-1", dst], check=True)
    return "%-28s %5.1f s  rms %.3f  seam %.4f" % (path, x.shape[1] / SR, np.sqrt((x ** 2).mean()), np.abs(x[:, 0] - x[:, -1]).max())
