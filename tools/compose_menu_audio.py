"""Composes and synthesises the main menu's music and ambience. Everything is ours: the melodies
are written below as notes, the instruments are added up from sine waves, nothing is recorded.

    python tools/compose_menu_audio.py            all of it, into assets/audio
    python tools/compose_menu_audio.py elegy      one piece

Needs numpy and ffmpeg. The bow and the voice are harmonics of one gliding pitch, each as loud as the
violin body or the vowel lets it be at the frequency it has at that moment: that is what makes the
vibrato colour the sound instead of only shaking it. The end of each piece rings over into its
beginning, so it loops without a seam.
"""
import os, subprocess, sys, tempfile, wave
from concurrent.futures import ProcessPoolExecutor
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "audio")
NOTE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def hz(n):
    k = NOTE[n[0]] + n.count("#") - n[1:].count("b")
    return 440.0 * 2 ** ((k + 12 * (int(n[-1]) + 1) - 69) / 12)


def smooth(x, secs):
    """Gaussian-like smoothing: three box filters."""
    w = max(1, int(secs * SR / 3)) | 1
    for _ in range(3):
        c = np.cumsum(np.concatenate([np.full(w // 2 + 1, x[0]), x, np.full(w // 2, x[-1])]))
        x = (c[w:] - c[:-w]) / w
    return x


def slow_noise(n, rate, rng):
    k = max(4, int(n / SR * rate) + 4)
    return np.interp(np.arange(n) / SR * rate, np.arange(k), rng.normal(size=k))


# ---- what each body lets through: (centre Hz, width Hz, gain)
VIOLIN = [(280, 60, 1.0), (460, 90, 1.2), (560, 90, 1.0), (1000, 260, .75), (2500, 900, .75), (3900, 900, .22)]
CELLO = [(105, 30, .9), (200, 50, 1.2), (330, 110, .8), (650, 220, .5), (1400, 500, .3), (2300, 600, .12)]
SOPRANO = [(780, 170, 1.4), (1180, 180, .75), (2950, 320, .5), (3500, 350, .28)]
BARITONE = [(520, 120, 1.3), (860, 140, .8), (2450, 260, .22), (2900, 300, .13)]
BARITONE_OO = [(330, 90, 1.3), (720, 120, .45), (2300, 260, .06)]


def body_gain(f, body, floor):
    g = np.full_like(f, floor)
    for c, w, a in body:
        g += a / (1.0 + ((f - c) / w) ** 2)
    return g


def tone(f0, amp, body, tilt, floor, rng, partials=30):
    """Harmonics of the pitch curve f0, coloured by the body."""
    ph = 2 * np.pi * np.cumsum(f0) / SR + rng.uniform(0, 6.28)
    out = np.zeros_like(f0)
    # The colour moves slowly: work it out every 64 samples.
    idx = np.arange(0, len(f0), 64)
    top = f0.min()
    for h in range(1, partials + 1):
        if h * top > 11000:
            break
        g = body_gain(f0[idx] * h, body, floor) * h ** -tilt
        out += np.sin(ph * h + rng.uniform(0, 6.28)) * np.interp(np.arange(len(f0)), idx, g)
    return out * amp


def line(notes, beat, total, body, rng, tilt=1.0, floor=.1, vib=(5.6, .22), attack=.10, glide=.075, legato=.55, breath=.012):
    """One player or singer through a melody [(note or None, beats, loudness)], joined up."""
    n = int(total * SR)
    pitch = np.zeros(n)
    amp = np.zeros(n)
    vdep = np.zeros(n)
    t = 0.0
    last = next(hz(x[0]) for x in notes if x[0])
    for i, (name, beats, loud) in enumerate(notes):
        a, b = int(t * SR), min(n, int((t + beats * beat) * SR))
        t += beats * beat
        if name:
            last = hz(name)
        pitch[a:b] = np.log2(last)
        m = b - a
        if name is None or m <= 0:
            continue
        u = np.arange(m) / m
        x = np.arange(m) / SR
        # A long note swells and dies back; one that leads into another only dips.
        swell = .72 + .28 * np.sin(np.pi * np.clip(u * 1.08, 0, 1)) ** .8
        nxt = i + 1 < len(notes) and notes[i + 1][0] is not None
        prv = i > 0 and notes[i - 1][0] is not None
        e = np.ones(m)
        e *= np.minimum(1, (legato if prv else 0) + (1 - (legato if prv else 0)) * np.clip(x / (attack * (1 if prv else 2.2)), 0, 1))
        rel = x[::-1]
        e *= np.minimum(1, (legato if nxt else 0) + (1 - (legato if nxt else 0)) * np.clip(rel / (.09 if nxt else .5), 0, 1))
        amp[a:b] = loud * swell * e
        vdep[a:b] = np.clip((x - .18) / .55, 0, 1) if m > .35 * SR else .15
    pitch[int(t * SR):] = np.log2(last)
    pitch = smooth(pitch, glide)
    amp = smooth(amp, .05)
    vdep = smooth(vdep, .12)
    rate = vib[0] * (1 + .06 * slow_noise(n, 1.5, rng))
    wob = np.sin(2 * np.pi * np.cumsum(rate) / SR + rng.uniform(0, 6.28))
    cents = vib[1] * vdep * wob * (1 + .25 * slow_noise(n, 2, rng)) + .035 * slow_noise(n, 5, rng)
    f0 = 2 ** (pitch + cents / 12)
    amp = amp * (1 + .06 * slow_noise(n, 7, rng))
    s = tone(f0, amp, body, tilt, floor, rng)
    if breath:  # bow hair or breath
        s += band(rng.normal(size=n), 1800, 7000) * amp * breath * 8
    return s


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


def section(voices, beat, total, body, rng, players=4, spread=.5, centre=0.0, **kw):
    """Several players on each voice, a little apart in time, pitch and place."""
    out = np.zeros((2, int(total * SR)))
    for v in voices:
        for k in range(players):
            r = np.random.default_rng(rng.integers(1 << 31))
            det = 2 ** (r.normal(0, 5) / 1200)
            s = line(v, beat, total, body, r, vib=(r.uniform(4.9, 6.1), r.uniform(.10, .2)), **kw)
            # The detuning: read the sound slightly faster or slower than it was made.
            s = np.interp(np.arange(len(s)) * det, np.arange(len(s)), s)
            out += pan(s, centre + r.uniform(-spread, spread), r.uniform(0, .045)) / players ** .7
    return out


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


def drum(total, hits, f, rng):
    out = np.zeros(int(total * SR))
    for t, loud in hits:
        n = int(2.6 * SR)
        x = np.arange(n) / SR
        s = sum(np.sin(2 * np.pi * f * r * x + 9 * np.exp(-x / .03) * (r == 1)) * np.exp(-x / d) * g for r, d, g in [(1, .9, 1), (1.5, .55, .45), (1.99, .4, .3), (2.44, .25, .15)])
        s += band(rng.normal(size=n), 60, 900) * np.exp(-x / .05) * .8
        a = int(t * SR)
        k = min(n, len(out) - a)
        out[a:a + k] += s[:k] * loud
    return out


def bell(total, hits, f):
    out = np.zeros(int(total * SR))
    for t, loud in hits:
        n = min(int(9 * SR), len(out) - int(t * SR))
        x = np.arange(n) / SR
        s = sum(np.sin(2 * np.pi * f * r * x + i) * np.exp(-x / d) * g for i, (r, d, g) in enumerate([(.5, 5, .5), (1, 3.5, 1), (1.19, 2.6, .6), (1.5, 2, .35), (2, 1.6, .4), (2.6, .9, .2), (3.01, .7, .15)]))
        out[int(t * SR):int(t * SR) + n] += s * np.clip(x / .004, 0, 1) * loud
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


def chords(rows, beats=4, loud=1.0, shape=None):
    """['D2 A2 F3', ...] -> one line per voice."""
    cols = list(zip(*[r.split() for r in rows]))
    shape = shape or [1.0] * len(rows)
    return [[(None if c == "-" else c, beats, loud * shape[i]) for i, c in enumerate(v)] for v in cols]


def master(x, level=.89):
    x = x - x.mean(axis=1, keepdims=True)
    x = x / np.percentile(np.abs(x), 99.9)
    x = np.tanh(x * .95)
    return x / np.abs(x).max() * level


# ---------------------------------------------------------------- the pieces

def elegy():
    """A violin alone over low strings, D minor."""
    rng = np.random.default_rng(1941)
    beat = 60 / 54
    bars = 16
    total = bars * 4 * beat
    v = tune("""*.62 A4:3 Bb4:.5 A4:.5 | G4:2 Bb4:1 D5:1 | C#5:3 E5:.5 D5:.5 | D5:2 A4:2
        *.76 F5:3 E5:.5 D5:.5 | D5:1.5 Bb4:.5 G4:2 | E5:1 F5:.5 E5:.5 D5:1 Bb4:1 | C#5:2 A4:1.5 -:.5
        *1.0 A5:3 G5:.5 F5:.5 | F5:1.5 G5:.5 A5:2 | G5:2 E5:1 C5:1 | Bb5:2.5 A5:.5 G5:1
        *.8 F5:1 G5:.5 F5:.5 D5:2 | E5:1.5 F5:.5 E5:.5 D5:.5 Bb4:1 | *.62 A4:1 C#5:1 E5:1 C#5:1 | D5:3 -:1""")
    low = ["D2 A2 F3", "Bb1 G2 D3", "A1 E2 C#3", "D2 A2 D3", "Bb1 F2 D3", "G2 D3 Bb3", "G2 E3 Bb3", "A1 A2 E3",
           "D2 A2 F3", "F2 C3 A3", "E2 G2 C3", "D2 Bb2 G3", "Bb1 F2 D3", "E2 Bb2 G3", "A1 E2 C#3", "D2 A2 F3"]
    shape = [.5, .55, .6, .55, .65, .65, .7, .6, .85, .95, .9, 1, .8, .75, .65, .5]
    solo = line(v, beat, total, VIOLIN, rng, tilt=.85, floor=.10, vib=(5.7, .27))
    mix = pan(solo, .12) * .95
    mix += section(chords(low, shape=shape), beat, total, CELLO, rng, players=4, tilt=1.05, floor=.07, attack=.35, legato=.7) * .30
    high = ["A3 D4", "Bb3 D4", "A3 C#4", "A3 D4", "Bb3 D4", "Bb3 D4", "Bb3 D4", "A3 C#4", "A3 F4", "A3 F4", "G3 E4", "Bb3 G4", "Bb3 F4", "Bb3 E4", "A3 E4", "A3 F4"]
    mix += section(chords(high, shape=[0 if i < 4 else s for i, s in enumerate(shape)]), beat, total, VIOLIN, rng, players=4, spread=.7, tilt=1.25, floor=.05, attack=.5, legato=.75) * .13
    return master(wrap(hall(mix, 3.4, .55, rng), mix.shape[1]))


def lacrimosa():
    """A soprano without words over strings, C minor, answered by a violin."""
    rng = np.random.default_rng(1942)
    beat = 60 / 50
    v = tune("""*.5 G4:3.5 -:.5 | C5:2 Eb5:2 | *.62 F5:3 Eb5:.5 D5:.5 | D5:2 B4:1.5 -:.5
        *.8 G5:3 F5:1 | Eb5:2 Bb4:2 | F5:2 Db5:2 | D5:1 C5:.5 B4:2 -:.5
        *1.0 Ab5:3 G5:1 | F5:2 D5:1 F5:1 | *.85 Eb5:2 C5:2 | F5:1 Eb5:1 D5:1 C5:1
        *.62 B4:3.5 -:.5 | C5:4 | *.45 Ab4:2 F4:2 | G4:3 -:1""")
    total = 16 * 4 * beat
    low = ["C2 G2 Eb3", "Ab1 Eb2 C3", "F2 C3 Ab3", "G1 D2 B2", "C2 G2 Eb3", "Eb2 Bb2 G3", "Db2 Ab2 F3", "G1 D2 B2",
           "Ab1 Eb2 C3", "F2 D3 Ab3", "G1 G2 Eb3", "D2 Ab2 F3", "G1 D2 B2", "C2 G2 Eb3", "C2 Ab2 F3", "C2 G2 Eb3"]
    mid = ["C4 Eb4", "C4 Eb4", "C4 F4", "B3 G4", "C4 G4", "Bb3 G4", "Ab3 F4", "B3 G4", "C4 Eb4", "C4 F4", "C4 G4", "C4 F4", "D4 G4", "C4 G4", "C4 F4", "C4 Eb4"]
    shape = [.5, .55, .65, .6, .75, .75, .8, .7, 1, 1, .9, .85, .7, .6, .5, .42]
    answer = tune("""-:4 | -:4 | -:4 | *.6 -:2 G4:1 A4:.5 B4:.5 | *.45 C5:4 | Bb4:4 | Ab4:4 | *.7 -:1 G4:1 B4:1 D5:1
        *.6 Eb5:4 | D5:4 | C5:4 | Ab4:4 | *.75 G4:1 D5:1 F5:1 D5:1 | Eb5:3 D5:1 | *.6 C5:4 | C5:3 -:1""")
    voice = line(v, beat, total, SOPRANO, rng, tilt=.95, floor=.03, vib=(5.5, .48), attack=.16, glide=.11, legato=.62, breath=.008)
    mix = pan(voice, -.05) * .62
    mix += pan(line(answer, beat, total, VIOLIN, rng, tilt=.95, floor=.09, vib=(5.8, .24)), .45) * .42
    mix += section(chords(low, shape=shape), beat, total, CELLO, rng, players=4, tilt=1.05, floor=.07, attack=.4, legato=.7) * .28
    mix += section(chords(mid, shape=shape), beat, total, VIOLIN, rng, players=4, spread=.8, tilt=1.25, floor=.05, attack=.55, legato=.75) * .13
    mix += pan(drum(total, [(i * 4 * beat, l) for i, l in [(4, .5), (8, .9), (9, .5), (12, .45)]], 65.4, rng), -.2) * .5
    return master(wrap(hall(mix, 4.4, .68, rng), mix.shape[1]))


def chorus():
    """A choir of men, a bell and far drums, E minor. The heaviest one."""
    rng = np.random.default_rng(1943)
    beat = 60 / 46
    total = 14 * 4 * beat
    men = ["E2 B2 E3 G3", "C3 G3 C3 E3", "A2 E3 A3 C4", "B2 F#3 B3 D#4", "E2 B2 G3 E4", "G2 D3 B3 D4", "F#2 D3 A3 D4", "B2 F#3 A3 D#4",
           "C3 G3 C4 E4", "A2 E3 C4 F#4", "B2 G3 B3 E4", "F#2 C3 A3 E4", "B2 F#3 A3 D#4", "E2 B2 G3 E4"]
    shape = [.45, .5, .6, .62, .75, .8, .8, .85, 1, 1, .9, .85, .75, .5]
    mix = section(chords(men[:4] + ["-  - - -".replace("  ", " ")] * 10, shape=shape), beat, total, BARITONE_OO, rng, players=5, spread=.75, tilt=1.0, floor=.02, attack=.45, glide=.12, legato=.7) * .5
    mix += section(chords(["- - - -"] * 4 + men[4:], shape=shape), beat, total, BARITONE, rng, players=5, spread=.75, tilt=1.0, floor=.02, attack=.35, glide=.12, legato=.7) * .5
    bass = ["E1 E2", "C2 C2", "A1 A1", "B1 B1", "E1 E2", "G1 G2", "F#1 F#2", "B1 B1", "C2 C2", "A1 A2", "B1 B1", "F#1 F#2", "B1 B1", "E1 E2"]
    mix += section(chords(bass, shape=shape), beat, total, CELLO, rng, players=3, spread=.3, tilt=.9, floor=.08, attack=.4, legato=.7) * .42
    v = tune("""-:4 | -:4 | -:4 | *.45 -:2 F#5:1 D#5:1 | *.6 E5:4 | D5:2 B4:2 | *.75 A5:2.5 G5:.5 F#5:1 | F#5:2 D#5:2
        *1.0 G5:3 F#5:.5 E5:.5 | E5:2 C5:2 | *.85 B4:1 E5:1 G5:2 | F#5:1.5 E5:.5 C5:2 | *.6 B4:2 D#5:2 | E5:3 -:1""")
    mix += pan(line(v, beat, total, VIOLIN, rng, tilt=.95, floor=.08, vib=(5.6, .26)), .25) * .42
    mix += pan(drum(total, [(b * beat, l) for b, l in [(0, .7), (3.5, .25), (8, .5), (16, .8), (19.5, .3), (24, .6), (32, 1), (35.5, .4), (36, .7), (44, .6), (48, .5)]], 41.2 * 1.5, rng), -.15) * .55
    mix += pan(bell(total, [(b * beat, l) for b, l in [(0, .5), (16, .55), (32, .6), (52, .4)]], 164.8), .5) * .16
    return master(wrap(hall(mix, 5.2, .7, rng, dark=2600), mix.shape[1]))


def events(text, beat, start=0.0, loud=1.0, up=0):
    """A melody as (second, frequency, seconds, loudness): what plucked and struck strings are played from."""
    out, t = [], start
    for name, beats, k in tune(text, loud):
        if name:
            out.append((t, hz(name) * 2 ** up, beats * beat, k))
        t += beats * beat
    return out


def bars(text, per):
    """Every bar must be full: a slip in the writing would push all that follows off the beat."""
    for i, b in enumerate(text.split("|")):
        got = sum(x[1] for x in tune(b))
        assert abs(got - per) < 1e-6, f"bar {i + 1} has {got} beats: {b.strip()}"
    return text


def struck(total, notes, rng, soft=1.0, ring=1.0):
    """A small upright piano with felt over its strings: slightly stretched harmonics, the high ones gone first."""
    out = np.zeros((2, int(total * SR)))
    for t0, f, dur, loud in notes:
        life = min(7.0, 3.4 * (262 / f) ** .5) * ring
        n = min(int((dur + .9) * SR), out.shape[1] - max(0, int(t0 * SR)))
        if n <= 0:
            continue
        x = np.arange(n) / SR
        s = np.zeros(n)
        for h in range(1, 15):
            fh = f * h * np.sqrt(1 + .00035 * h * h)
            if fh > 7000:
                break
            g = h ** -.9 * np.exp(-(h - 1) * .42 * soft / (.6 + .4 * loud)) * (.35 + .65 * abs(np.sin(np.pi * h / 8.3)))
            fast, slow = np.exp(-x * (1 + .35 * h) * 3.2 / life), np.exp(-x * (1 + .2 * h) / life)
            s += (np.sin(2 * np.pi * fh * x) * .6 + np.sin(2 * np.pi * fh * 1.0006 * x + .7) * .4) * g * (.55 * fast + .45 * slow)
        s *= np.clip(x / .006, 0, 1) * np.clip((dur + .9 - x) / .6, 0, 1)
        s += band(rng.normal(size=n), 90, 700) * np.exp(-x / .018) * .10
        a = max(0, int(t0 * SR))
        out[:, a:a + n] += pan(s * loud, np.clip(np.log2(f / 262) * .28, -.6, .6))
    return out


def plucked(total, notes, at=.17, life=1.6, bright=1.0, place=0.0):
    """A gut string: which harmonics sound depends on where the finger takes it."""
    out = np.zeros(int(total * SR))
    for t0, f, dur, loud in notes:
        L = life * (196 / f) ** .45
        a = max(0, int(t0 * SR))
        n = min(int(min(L * 2.6, dur + 1.2) * SR), len(out) - a)
        if n <= 0:
            continue
        x = np.arange(n) / SR
        s = np.zeros(n)
        for h in range(1, 22):
            if f * h > 7500:
                break
            s += np.sin(2 * np.pi * f * h * x * (1 + .00004 * h * h)) * np.sin(np.pi * h * at) / h ** (1.35 / bright) * np.exp(-x * (1 + .32 * h) / L)
        out[a:a + n] += s * np.clip(x / .003, 0, 1) * np.clip((n - np.arange(n)) / (.12 * SR), 0, 1) * loud
    return pan(out, place)


def snare(total, hits, rng):
    """A field drum somewhere in the column."""
    out = np.zeros(int(total * SR))
    for t0, loud in hits:
        a = max(0, int((t0 + rng.normal(0, .004)) * SR))
        n = min(int(.35 * SR), len(out) - a)
        x = np.arange(n) / SR
        out[a:a + n] += (band(rng.normal(size=n), 900, 5200) * np.exp(-x / .055) * 1.3 + np.sin(2 * np.pi * 185 * x + 2 * np.exp(-x / .01)) * np.exp(-x / .05) * .6) * loud
    return out


def boots(total, beat, rng, loud):
    """Many men in step, never quite together."""
    out = np.zeros((2, int(total * SR)))
    for b in range(int(total / beat)):
        for _ in range(7):
            a = max(0, int((b * beat + rng.normal(0, .022)) * SR))
            n = min(int(.16 * SR), out.shape[1] - a)
            if n <= 0:
                continue
            x = np.arange(n) / SR
            s = band(rng.normal(size=n), 160, rng.uniform(900, 2400)) * np.exp(-x / rng.uniform(.02, .05)) * np.clip(x / .004, 0, 1)
            out[:, a:a + n] += pan(s * rng.uniform(.4, 1) * loud(b), rng.uniform(-.8, .8))
    return out


def even(x, rms=.215, level=.89):
    """As loud to the ear as the first three pieces."""
    x = x - x.mean(axis=1, keepdims=True)
    for _ in range(4):
        x = np.tanh(x * rms / np.sqrt((x ** 2).mean()) * 1.02)
    return x * min(1.0, level / np.abs(x).max())


HORN = [(330, 130, 1.2), (620, 200, .9), (1150, 380, .35), (2100, 600, .08)]
REED = [(420, 240, .9), (950, 420, .8), (1900, 700, .45), (3100, 900, .18)]


def road():
    """A man whistling on the march, a guitar on somebody's back, the company humming, A minor."""
    rng = np.random.default_rng(1944)
    beat = 60 / 96
    a = bars("""A4:1 C5:1 E5:1.5 D5:.5 | C5:1 B4:1 G4:2 | A4:1 C5:1 F5:1.5 E5:.5 | D5:3 -:1
        | E5:1 E5:.5 F5:.5 G5:1 E5:1 | D5:1 C5:1 A4:2 | B4:1 C5:.5 D5:.5 B4:1 G#4:1 | A4:3 -:1""", 4)
    b = bars("""A5:1.5 G5:.5 E5:2 | G5:1.5 F5:.5 D5:2 | F5:1 E5:1 D5:1 C5:1 | B4:3 -:1
        | C5:1 D5:.5 E5:.5 F5:1 A5:1 | G5:1 E5:1 C5:2 | D5:1 F5:1 E5:1 G#4:1 | A4:3 -:1""", 4)
    ca = ["A2 E3 A3 C4", "E2 B2 G3 B3", "F2 C3 A3 C4", "G2 D3 G3 B3", "C3 G3 C4 E4", "F2 C3 A3 C4", "E2 B2 G#3 D4", "A2 E3 A3 C4"]
    cb = ["A2 E3 A3 C4", "G2 D3 G3 B3", "D3 A3 D4 F4", "E2 B2 G#3 E4", "F2 C3 A3 C4", "C3 G3 C4 E4", "E2 B2 G#3 D4", "A2 E3 A3 C4"]
    all_ = [ca[0], ca[0], ca[2], ca[6]] + ca + cb + ca
    total = len(all_) * 4 * beat
    rest = "-:4 " * 4
    whistle = tune(rest + "*.8 " + a + " *.55 " + b + " *.95 " + a)
    whistle = [(n and n[:-1] + str(int(n[-1]) + 1), d, k) for n, d, k in whistle]
    mix = pan(line(whistle, beat, total, [], rng, tilt=4.2, floor=1.0, vib=(5.2, .20), attack=.05, glide=.05, legato=.5, breath=.010), .10) * .30
    g = []
    for i, c in enumerate(all_):
        n = [hz(x) for x in c.split()]
        t = i * 4 * beat
        k = .75 if i < 4 else 1.0
        for q, m in [(0, [0]), (1, [2, 3]), (2, [1]), (3, [2, 3]), (3.5, [3])]:
            for j, x in enumerate(m):
                g.append((t + q * beat + j * .014 + rng.normal(0, .005), n[x], beat * 1.4, k * (.9 if len(m) == 1 else .6) * rng.uniform(.85, 1.1)))
    mix += plucked(total, g, life=1.5, place=-.30) * .36
    hum = ["- - -"] * 12 + [" ".join(c.split()[1:]) for c in cb] + [" ".join(c.split()[1:]) for c in ca]
    mix += section(chords(hum, shape=[0] * 12 + [.8] * 8 + [.6] * 8), beat, total, BARITONE_OO, rng, players=4, spread=.8, tilt=1.0, floor=.02, attack=.25, glide=.10, legato=.7) * .30
    second = tune("-:4 " * 20 + "*.6 " + bars("E4:4 | D4:4 | F4:4 | B3:4 | G4:4 | F4:4 | E4:2 D4:2 | C4:3 -:1", 4))
    mix += pan(line(second, beat, total, VIOLIN, rng, tilt=1.05, floor=.08, vib=(5.6, .22)), .42) * .30
    roll = []
    for i in range(len(all_)):
        k = [.25, .30, .35, .40][min(i, 3)] if i < 4 else (.30 if i < 12 else .42)
        for q, l in [(0, 1), (1, .55), (1.5, .4), (2, .9), (3, .5), (3.25, .3), (3.5, .55), (3.75, .35)]:
            roll.append(((i * 4 + q) * beat, l * k))
    mix += pan(snare(total, roll, rng), .35) * .22
    mix += pan(drum(total, [((i * 4 + q) * beat, .5) for i in range(len(all_)) for q in (0, 2)], 55, rng), -.1) * .22
    mix += boots(total, beat, rng, lambda b: .9 if b < 16 else .55) * .35
    return even(wrap(hall(mix, 1.9, .34, rng), mix.shape[1]))


def lantern():
    """A felted piano late at night, F major."""
    rng = np.random.default_rng(1945)
    beat = 60 / 66
    m = bars("""*.62 C5:2 A4:1 C5:1 | G4:3 A4:.5 Bb4:.5 | A4:2 F4:1 A4:1 | *.72 D5:3 C5:1 | C5:1.5 D5:.5 F5:1 C5:1 | Bb4:2 A4:1 G4:1 | *.6 E4:1 G4:1 Bb4:1 D5:1 | C5:3 -:1
        | *.8 F5:2 E5:1 D5:1 | E5:2 C5:2 | D5:1.5 C5:.5 Bb4:1 D5:1 | C5:3 A4:1 | *.95 Bb4:1 D5:1 G5:1.5 F5:.5 | F5:2 D5:1 A4:1 | *.75 Bb4:1 C5:1 D5:1 F5:1 | E5:2 G5:1 E5:1
        | *.62 C5:2 A4:1 C5:1 | D5:2 Bb4:2 | *.5 G4:1 A4:.5 Bb4:.5 E4:2 | F4:3 -:1""", 4)
    left = ["F2 C3 A3", "E2 C3 G3", "D2 A2 F3", "Bb1 F2 D3", "A2 F3 C4", "G2 D3 Bb3", "C2 G2 E3", "F2 C3 A3",
            "D2 A2 F3", "A2 E3 C4", "Bb1 F2 D3", "F2 C3 A3", "G2 D3 Bb3", "D2 A2 F3", "Bb1 F2 D3", "C2 G2 E3", "F2 C3 A3", "Bb1 F2 D3", "C2 G2 E3", "F2 C3 A3"]
    total = len(left) * 4 * beat
    notes = [(t + rng.normal(0, .008) + .012, f, d * 1.05, k) for t, f, d, k in events(m, beat)]
    shape = [.6] * 8 + [.8] * 8 + [.6, .6, .5, .42]
    for i, c in enumerate(left):
        n = [hz(x) for x in c.split()]
        for q, x in enumerate([0, 1, 2, 1, 2, 1, 2, 1] if i < 19 else [0, 1, 2]):
            notes.append(((i * 4 + q * .5) * beat + abs(rng.normal(0, .010)), n[x], beat * (2.6 if x == 0 else 1.2) if i < 19 else beat * 3.4, shape[i] * (.62 if x == 0 else .36) * rng.uniform(.85, 1.1)))
    mix = struck(total, notes, rng) * .8
    pad = ["- -"] * 8 + ["A3 D4", "A3 C4", "Bb3 D4", "A3 C4", "Bb3 D4", "A3 D4", "Bb3 D4", "G3 C4", "A3 C4", "Bb3 D4", "G3 C4", "A3 C4"]
    mix += section(chords(pad, shape=[0] * 8 + [.45, .55, .7, .7, .9, .8, .7, .65, .5, .45, .4, .3]), beat, total, VIOLIN, rng, players=4, spread=.8, tilt=1.3, floor=.04, attack=.6, legato=.8) * .13
    return even(wrap(hall(mix, 2.6, .36, rng, dark=2800), mix.shape[1]), .185)


def letter():
    """A garmon and a guitar playing a slow waltz in a billet, G minor."""
    rng = np.random.default_rng(1946)
    beat = 60 / 104
    a1 = "D5:2 C5:.5 Bb4:.5 | A4:1 Bb4:1 G4:1 | Eb5:2 D5:.5 C5:.5 | G4:3 | F#4:1 A4:1 C5:1 | Eb5:1 D5:1 C5:1 | Bb4:2 G4:1 | A4:3"
    a2 = "D5:2 C5:.5 Bb4:.5 | B4:1 D5:1 F5:1 | Eb5:1.5 D5:.5 C5:1 | G5:2 Eb5:1 | D5:1 Bb4:1 G4:1 | C5:1 A4:1 F#4:1 | G4:3 | G4:2 -:1"
    b = """F5:2 D5:1 | C5:2 A4:1 | Bb4:1 D5:1 G5:1 | F5:3 | G5:1.5 F5:.5 Eb5:1 | D5:2 Bb4:1 | C5:1 Eb5:1 G5:1 | F#5:3
        | F5:2 D5:1 | C5:1 F5:1 A5:1 | G5:2 Eb5:1 | F5:1 D5:1 Bb4:1 | Eb5:1 D5:1 C5:1 | D5:1 C5:1 A4:1 | G4:3 | G4:2 -:1"""
    m = tune(bars("*.75 " + a1 + " | " + a2 + " | *.95 " + b + " | *.7 " + a2, 3))
    G, C, D, B, F, E, d, S = "G2 D3 G3 Bb3", "C3 G3 C4 Eb4", "D3 A3 C4 F#4", "Bb2 F3 Bb3 D4", "F2 C3 A3 C4", "Eb3 Bb3 Eb4 G4", "D3 A3 D4 F4", "G2 D3 F3 B3"
    row = [G, G, C, C, D, D, G, D] + [G, S, C, C, G, D, G, G] + [B, F, G, d, E, B, C, D] + [B, F, E, B, C, D, G, G] + [G, S, C, C, G, D, G, G]
    total = len(row) * 3 * beat
    mix = np.zeros((2, int(total * SR)))
    for det, p, k in [(1.0, -.12, 1.0), (1.0035, .12, .75), (.5, 0, .28)]:  # three reeds to a key, one of them a little sharp
        r = np.random.default_rng(7)
        s = line(m, beat, total, REED, r, tilt=.75, floor=.12, vib=(5.0, .03), attack=.045, glide=.012, legato=.35, breath=.004)
        x = np.arange(len(s))
        if det == .5:
            s = line([(n and n[:-1] + str(int(n[-1]) - 1), q, l) for n, q, l in m], beat, total, REED, r, tilt=.8, floor=.1, vib=(5, .02), attack=.05, glide=.012, legato=.35, breath=0)
        elif det != 1.0:  # the slow beating between the two reeds, without drifting off the time
            s = np.interp(x + 60 * np.sin(2 * np.pi * 3.1 * x / SR) / np.pi, x, s)
        mix += pan(s, p) * k * .26
    g = []
    for i, c in enumerate(row):
        n = [hz(x) for x in c.split()]
        t = i * 3 * beat
        low = n[0] if i % 2 == 0 else n[1]
        g.append((t + rng.normal(0, .005), low, beat * 2.5, 1.0))
        for q in (1, 2):
            for j, x in enumerate(n[1:]):
                g.append((t + q * beat + j * .011 + rng.normal(0, .004), x, beat * .55, .46 * rng.uniform(.85, 1.1)))
    mix += plucked(total, g, life=1.4, place=.35) * .40
    pad = [" ".join(c.split()[1:3]) for c in row]
    mix += section(chords(pad, beats=3, shape=[0] * 16 + [.6] * 16 + [.4] * 8), beat, total, CELLO, rng, players=3, spread=.7, tilt=1.15, floor=.05, attack=.35, legato=.75) * .16
    vio = tune("-:3 " * 16 + bars("*.55 D5:3 | A4:3 | D5:3 | A4:3 | Bb4:3 | F4:3 | G4:3 | A4:3 | D5:3 | A4:3 | Bb4:3 | F4:3 | G4:3 | F#4:3 | Bb4:3 | Bb4:2 -:1", 3) + " " + "-:3 " * 8)
    mix += pan(line(vio, beat, total, VIOLIN, rng, tilt=1.05, floor=.07, vib=(5.7, .24)), -.45) * .24
    return even(wrap(hall(mix, 1.5, .28, rng), mix.shape[1]))


def first_light():
    """A horn over a harp and strings, D major: the one that hopes."""
    rng = np.random.default_rng(1947)
    beat = 60 / 62
    m = bars("""-:4 | -:4 | -:4 | -:2 *.6 A3:1 D4:1 | *.75 F#4:2.5 E4:.5 D4:1 | G4:2 F#4:1 E4:1 | D4:1 G4:1 B4:2 | A4:3 F#4:1
        | *.95 B4:2 A4:1 F#4:1 | G4:1.5 A4:.5 B4:1 D5:1 | D5:2 A4:2 | C#5:2 B4:1 A4:1 | *1.0 B4:1.5 C#5:.5 D5:2 | E5:1.5 D5:.5 B4:2 | D5:1 C#5:1 B4:1 F#4:1 | A4:3 -:1
        | *.65 G4:1 B4:1 A4:1 G4:1 | F#4:3.5 -:.5""", 4)
    row = ["D2 A2 D3 F#3 A3", "G2 D3 G3 B3 D4", "B1 F#2 B2 D3 F#3", "A1 E2 A2 C#3 E3", "D2 A2 D3 F#3 A3", "E2 B2 E3 G3 B3", "G2 D3 G3 B3 D4", "A2 E3 A3 C#4 E4",
           "B1 F#2 B2 D3 F#3", "G2 D3 G3 B3 D4", "D2 A2 D3 F#3 A3", "A1 E2 A2 C#3 E3", "G2 D3 G3 B3 D4", "E2 B2 E3 G3 B3", "B1 F#2 B2 D3 F#3", "A1 E2 A2 C#3 E3", "G2 D3 G3 B3 D4", "D2 A2 D3 F#3 A3"]
    shape = [.4, .45, .5, .5, .6, .65, .7, .7, .85, .9, .9, .85, 1, 1, .9, .75, .55, .42]
    total = len(row) * 4 * beat
    mix = section([tune(m)], beat, total, HORN, rng, players=3, spread=.15, centre=-.25, tilt=1.15, floor=.02, attack=.09, glide=.05, legato=.6, breath=.004) * .42
    h = []
    for i, c in enumerate(row):
        n = [hz(x) * 2 for x in c.split()]
        for q, x in enumerate([0, 1, 2, 3, 4, 3, 2, 3]):
            h.append(((i * 4 + q * .5) * beat + rng.normal(0, .006), n[x], beat * 2, shape[i] ** .5 * (.8 if q == 0 else .5)))
    mix += plucked(total, h, at=.42, life=2.2, bright=.85, place=.40) * .30
    mix += section(chords([" ".join(c.split()[:3]) for c in row], shape=shape), beat, total, CELLO, rng, players=4, tilt=1.05, floor=.06, attack=.45, legato=.75) * .27
    mix += section(chords([" ".join(x[:-1] + str(int(x[-1]) + 1) for x in c.split()[3:]) for c in row], shape=[s * .9 for s in shape]), beat, total, VIOLIN, rng, players=4, spread=.8, tilt=1.25, floor=.05, attack=.6, legato=.8) * .14
    top = tune("-:4 " * 8 + "*.7 " + bars("""F#5:2 E5:1 D5:1 | D5:1.5 E5:.5 G5:2 | F#5:4 | E5:2 D5:1 C#5:1 | *.9 D5:1.5 E5:.5 G5:2 | G5:1.5 F#5:.5 E5:2 | F#5:2 D5:2 | C#5:3 -:1 | *.45 D5:4 | A4:3 -:1""", 4))
    mix += section([top], beat, total, VIOLIN, rng, players=4, spread=.6, centre=.1, tilt=1.05, floor=.07, attack=.18) * .26
    mix += pan(drum(total, [(i * 4 * beat, l) for i, l in [(8, .5), (12, .8), (13, .4)]], 73.4, rng), -.1) * .35
    return even(wrap(hall(mix, 3.6, .52, rng), mix.shape[1]), .200)


def zero_hour():
    """Short low strokes that will not stop, a horn, drums: the minutes before the attack, F minor."""
    rng = np.random.default_rng(1948)
    beat = 60 / 112
    four = [("F2", "Ab2", "C3"), ("Db2", "F2", "Ab2"), ("Bb1", "Db2", "F2"), ("C2", "E2", "G2")]
    row = [c for c in four for _ in range(2)] * 4
    total = len(row) * 4 * beat
    grow = [.45 + .05 * i for i in range(8)] + [.8] * 8 + [.95] * 7 + [.85] + [.7 - .03 * i for i in range(8)]
    ost = []
    for i, (r, t, f) in enumerate(row):
        for q, x in enumerate([r, r, f, r, t, r, f, t]):
            ost.append((x, .5, grow[i] * (1.0 if q in (0, 3, 6) else .62)))
    kw = dict(attack=.014, glide=.004, legato=.08, breath=.02)
    mix = section([ost], beat, total, CELLO, rng, players=5, spread=.45, centre=-.2, tilt=.9, floor=.09, **kw) * .50
    up = [(n and n[:-1] + str(int(n[-1]) + 1), d, k * (0 if i < 128 or i >= 192 else .8)) for i, (n, d, k) in enumerate(ost)]
    mix += section([up], beat, total, VIOLIN, rng, players=4, spread=.5, centre=.35, tilt=1.0, floor=.08, **kw) * .26
    theme = bars("F4:3 G4:1 | Ab4:2 C5:2 | Db5:3 C5:1 | Ab4:4 | Bb4:2 Db5:1 F5:1 | Eb5:2 Db5:2 | C5:2 Bb4:1 G4:1 | E4:3 -:1", 4)
    horn = tune("-:4 " * 8 + "*.7 " + theme + " | *1.0 " + theme + " " + "-:4 " * 8)
    mix += section([horn], beat, total, HORN, rng, players=4, spread=.25, centre=-.1, tilt=1.0, floor=.03, attack=.06, glide=.04, legato=.55, breath=.004) * .44
    high = tune("-:4 " * 16 + bars("*.7 C5:4 | F5:4 | Ab5:4 | F5:4 | F5:4 | Bb5:4 | G5:4 | E5:3 -:1 | *.42 Ab4:4 | F4:4 | F4:4 | Ab4:4 | Bb4:4 | F4:4 | G4:4 | E4:3 -:1", 4))
    mix += section([high], beat, total, VIOLIN, rng, players=4, spread=.7, tilt=1.1, floor=.06, attack=.25, legato=.7) * .28
    beats = []
    for i in range(len(row)):
        k = 0 if i < 4 else (.35 if i < 8 else .7 if i < 16 else .95 if i < 24 else .4)
        beats += [((i * 4 + q) * beat, l * k) for q, l in ([(0, 1), (1.5, .5), (2.5, .6)] if i % 2 == 0 else [(0, .8), (1.5, .45), (3, .5), (3.5, .7)])]
    mix += pan(drum(total, beats, 58.3, rng), .05) * .42
    tick = np.zeros(int(total * SR))
    for i in range(len(row) * 4):  # somebody's watch
        a = int(i * beat * SR)
        n = min(int(.03 * SR), len(tick) - a)
        x = np.arange(n) / SR
        tick[a:a + n] += (np.sin(2 * np.pi * (2900 if i % 2 else 2500) * x) * .5 + rng.normal(size=n) * .4) * np.exp(-x / .004) * (1 if i < 48 or i >= 96 else .4)
    mix += pan(tick, .5) * .16
    return even(wrap(hall(mix, 2.4, .40, rng), mix.shape[1]))


# ---------------------------------------------------------------- the front at night

def loop_noise(n, rng):
    """Noise that closes on itself: made in the frequency domain, so its end meets its beginning."""
    return rng.normal(size=n)


def wind():
    rng = np.random.default_rng(7)
    n = 30 * SR
    t = np.arange(n) / SR
    out = np.zeros((2, n))
    for lo, hi, g, k in [(60, 260, 1.0, 2), (260, 620, .5, 3), (700, 1500, .14, 5)]:
        gust = .55 + .45 * np.sin(2 * np.pi * k * t / 30 + rng.uniform(0, 6)) * np.sin(2 * np.pi * (k + 1) * t / 30 + rng.uniform(0, 6))
        for c in range(2):
            b = band(rng.normal(size=n), lo, hi)
            out[c] += b / b.std() * g * gust
    return out / np.abs(out).max() * .8


def radio():
    """A field set between stations: hiss, Morse, a voice too far off to be understood."""
    rng = np.random.default_rng(11)
    n = 36 * SR
    t = np.arange(n) / SR
    hiss = band(rng.normal(size=n), 500, 2600)
    s = hiss / hiss.std() * .10 * (1 + .5 * np.sin(2 * np.pi * 3 * t / 36) * np.sin(2 * np.pi * 7 * t / 36))
    code = {"d": 1, "a": 3}
    x = 2.0
    for word in ["dada", "aad", "d", "adad", "aaa", "ddd", "da", "aadd", "dd", "ada"]:
        for ch in word:
            L = code[ch] * .075
            a, b = int(x * SR), int((x + L) * SR)
            e = np.clip(np.minimum(np.arange(b - a), np.arange(b - a)[::-1]) / (.004 * SR), 0, 1)
            s[a:b] += np.sin(2 * np.pi * 790 * t[a:b]) * e * .17
            x += L + .075
        x += .24
    # Mumble: a buzz whose vowel changes, squeezed through a small loudspeaker.
    for a0, dur in [(15.0, 4.2), (21.4, 3.0), (27.5, 5.0)]:
        a, m = int(a0 * SR), int(dur * SR)
        f0 = 115 * (1 + .10 * slow_noise(m, 3, rng))
        syl = np.clip(slow_noise(m, 9, rng) + .4, 0, 1.6)
        ph = 2 * np.pi * np.cumsum(f0) / SR
        F1, F2 = 480 + 170 * slow_noise(m, 7, rng), 1450 + 420 * slow_noise(m, 7, rng)
        v = sum(np.sin(ph * h) * (1 / (1 + ((f0 * h - F1) / 110) ** 2) + .7 / (1 + ((f0 * h - F2) / 160) ** 2)) for h in range(3, 22))
        v = np.tanh(band(v * smooth(syl, .05), 480, 2300) * 1.6)
        s[a:a + m] += v * .16 * np.clip(np.minimum(np.arange(m), np.arange(m)[::-1]) / (.3 * SR), 0, 1)
    for _ in range(26):  # crackle
        a = rng.integers(0, n - 900)
        s[a:a + 400] += rng.normal(size=400) * np.exp(-np.arange(400) / 70) * rng.uniform(.1, .4)
    k = int(.5 * SR)
    f = np.linspace(0, 1, k)
    s[:k] = s[:k] * f + s[-k:] * (1 - f)
    s = s[:-k]
    return np.stack([s, s]) / np.abs(s).max() * .75


def far(kind, seed):
    """The front, kilometres off: only the low part arrives, and it rolls."""
    rng = np.random.default_rng(seed)
    n = int((6.5 if kind != "burst" else 5) * SR)
    x = np.zeros(n)
    t = np.arange(n) / SR
    if kind == "gun":
        hits = [(0, 1.0)] + ([(rng.uniform(.5, 1.1), .7)] if seed % 2 else [])
        for a, g in hits:
            k = int(a * SR)
            u = t[:n - k]
            x[k:] += (np.sin(2 * np.pi * (34 + 30 * np.exp(-u / .06)) * u) * np.exp(-u / .5) + band(rng.normal(size=len(u)), 30, 260) * 5 * np.exp(-u / .32)) * g
        top = 420
    elif kind == "blast":
        x = band(rng.normal(size=n), 25, 700) * 5 * (np.exp(-t / .28) + .35 * np.exp(-t / 1.3)) * np.clip(t / .006, 0, 1)
        x += np.sin(2 * np.pi * 41 * t) * np.exp(-t / .6) * 1.3
        top = 900
    else:
        step = rng.uniform(.066, .1)
        for i in range(int(rng.integers(7, 16))):
            k = int((i * step + rng.uniform(0, .006)) * SR)
            u = t[:n - k]
            x[k:] += band(rng.normal(size=len(u)), 120, 1500) * 4 * np.exp(-u / .03)
        top = 1300
    y = hall(np.stack([x, x]), 3.2 if kind != "burst" else 2.2, .75, rng, dark=1500)[:, :n]
    y = np.stack([band(c, 22, top) for c in y])
    y *= np.clip((n - np.arange(n)) / (1.2 * SR), 0, 1)
    return y / np.abs(y).max() * .85


def paper(seed):
    """A sheet drawn over others: many small crackles inside one stroke."""
    rng = np.random.default_rng(seed)
    dur = rng.uniform(.24, .42)
    n = int(dur * SR)
    t = np.arange(n) / n
    grain = np.clip(smooth(np.abs(rng.normal(size=n)) ** 3, .002), 0, None)
    x = band(rng.normal(size=n), 1100, 7500) * (.25 + grain / grain.max())
    x *= np.sin(np.pi * t ** rng.uniform(.5, .8)) ** 1.4
    x += band(rng.normal(size=n), 250, 900) * .4 * np.sin(np.pi * t) ** 2
    return np.stack([x, x]) / np.abs(x).max() * .55


def stamp():
    """A rubber stamp on a stack of orders."""
    rng = np.random.default_rng(3)
    n = int(.35 * SR)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * (75 + 60 * np.exp(-t / .012)) * t) * np.exp(-t / .05) + band(rng.normal(size=n), 200, 3000) * 2.4 * np.exp(-t / .012)
    return np.stack([x, x]) / np.abs(x).max() * .8


def touch(f):
    """The hand passes over a paper: a wooden tongue under felt, tuned, so that a run over the table is
    a little melody. The menu picks the notes from the key of the music playing."""
    rng = np.random.default_rng(int(f))
    n = int(1.1 * SR)
    t = np.arange(n) / SR
    x = sum(np.sin(2 * np.pi * f * r * t) * np.exp(-t / d) * g for r, d, g in [(1, .26, 1), (1.003, .34, .35), (2, .10, .16), (3.98, .035, .10), (.5, .16, .22)])
    x *= np.clip(t / .005, 0, 1) ** .7
    x += band(rng.normal(size=n), 500, 2600) * np.exp(-t / .006) * .16
    y = hall(np.stack([x, x]), .9, .20, rng, dark=2400, pre=.012)[:, :n]
    y *= np.clip((n - np.arange(n)) / (.3 * SR), 0, 1)
    return y / np.abs(y).max() * .6


def tap():
    """A finger put down on a thick pile of paper."""
    rng = np.random.default_rng(9)
    n = int(.22 * SR)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * (92 + 50 * np.exp(-t / .01)) * t) * np.exp(-t / .035) + band(rng.normal(size=n), 250, 1500) * np.exp(-t / .010) * .9
    x *= np.clip(t / .002, 0, 1) * np.clip((n - np.arange(n)) / (.03 * SR), 0, 1)
    return np.stack([x, x]) / np.abs(x).max() * .6


JOBS = {
    "road": ("music/menu_road", road, []), "lantern": ("music/menu_lantern", lantern, []), "letter": ("music/menu_letter", letter, []),
    "first_light": ("music/menu_first_light", first_light, []), "zero_hour": ("music/menu_zero_hour", zero_hour, []),
    **{f"touch{m}": (f"ui/touch_{m}", touch, [440.0 * 2 ** ((m - 69) / 12)]) for m in (60, 65, 70, 75, 80)}, "tap": ("ui/tap_01", tap, []),
    "elegy": ("music/menu_elegy", elegy, []), "lacrimosa": ("music/menu_lacrimosa", lacrimosa, []), "chorus": ("music/menu_chorus", chorus, []),
    "wind": ("ambience/menu_wind", wind, []), "radio": ("ambience/menu_radio", radio, []),
    **{f"gun{i}": (f"ambience/far_gun_0{i}", far, ["gun", 20 + i]) for i in (1, 2, 3)},
    **{f"blast{i}": (f"ambience/far_blast_0{i}", far, ["blast", 30 + i]) for i in (1, 2)},
    **{f"burst{i}": (f"ambience/far_burst_0{i}", far, ["burst", 40 + i]) for i in (1, 2, 3)},
    **{f"paper{i}": (f"ui/paper_0{i}", paper, [50 + i]) for i in (1, 2, 3, 4)},
    "stamp": ("ui/stamp_01", stamp, []),
}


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


if __name__ == "__main__":
    want = sys.argv[1:] or list(JOBS)
    with ProcessPoolExecutor(max_workers=5) as ex:
        for r in ex.map(run, want):
            print(r)
