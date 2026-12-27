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


# ---------------------------------------------------------------- old songs, new beat
# Songs both armies knew, all of them long in the public domain; the arrangements and every sound are ours.
#   Korobeiniki            folk song, words by Nekrasov, 1861
#   The Internationale     Pierre De Geyter, 1888 (died 1932); the Soviet anthem until 1944
#   Smelo, tovarishchi     Leonid Radin, 1896 (died 1900)
#   Ein Heller             student song of the 1830s, sung on the march
#   Wenn die Soldaten      soldiers' song, 19th century
#   Der gute Kamerad       Friedrich Silcher, 1825
# Not here on purpose: Katyusha, Tri tankista and Erika still belong to somebody, and nothing of the SS.

NAMES = "C C# D D# E F F# G G# A A# B".split()
HEY = [(530, 110, 1.3), (1840, 220, .7), (2480, 260, .35)]


# How loud each layer stands in the mix: the men in front, the rest behind them.
STAND = {"choir": 2.0, "brass": .55, "garmon": .65, "trumpet": .75, "fiddle": 1.3, "strings": .8, "hey": 5.0}


def midi(name):
    return int(round(69 + 12 * np.log2(hz(name) / 440)))


def named(m):
    return NAMES[m % 12] + str(m // 12 - 1)


def moved(notes, by):
    return [(n and named(midi(n) + by), d, k) for n, d, k in notes]


def tones(chord):
    """'F#m' -> the pitch classes of root, third, fifth."""
    r = NOTE[chord[0]] + (1 if "#" in chord else -1 if "b" in chord[1:2] else 0)
    return [r % 12, (r + (3 if chord.endswith("m") else 4)) % 12, (r + 7) % 12]


class Song:
    """One part of a song: its melody and a chord for every half bar."""

    def __init__(self, bpm, melody, chords_, by=0):
        self.beat = 60 / bpm
        self.mel = moved(tune(melody), by)
        self.chords = []
        for bar in chords_.split("|"):
            c = bar.split()
            self.chords += c * (2 // len(c))
        self.by = by
        self.beats = len(self.chords) * 2
        got = sum(d for _, d, _ in self.mel)
        assert abs(got - self.beats) < 1e-6, f"melody {got} beats, chords {self.beats}"
        self.secs = self.beats * self.beat
        self.made = {}

    def at(self, beat):
        return [(t + self.by) % 12 for t in tones(self.chords[min(int(beat / 2 + 1e-6), len(self.chords) - 1)])]

    def near(self, pc, low):
        return low + (pc - low) % 12

    def under(self, gap=3):
        """A second voice: the first note of the chord at least a third below the melody."""
        out, t = [], 0.0
        for n, d, k in self.mel:
            if n:
                m = midi(n) - gap
                while m % 12 not in self.at(t):
                    m -= 1
                n = named(m)
            out.append((n, d, k))
            t += d
        return out

    def layer(self, what, seed):
        """One instrument through the whole part, with a second to ring out in."""
        if what in self.made:
            return self.made[what]
        rng = np.random.default_rng(seed + sum(map(ord, what)))
        total, beat, mel = self.secs + 1.2, self.beat, self.mel
        half = range(len(self.chords))
        kw = dict(beat=beat, total=total, rng=rng)
        if what == "whistle":
            up = 12 if np.mean([midi(n) for n, _, _ in mel if n]) < 80 else 0
            out = pan(line(moved(mel, up), beat, total, [], rng, tilt=4.2, floor=1.0, vib=(5.2, .2), attack=.05, glide=.05, legato=.45, breath=.01), .1) * .34
        elif what == "garmon":
            a = line(mel, beat, total, REED, rng, tilt=.75, floor=.12, vib=(5, .03), attack=.03, glide=.01, legato=.2, breath=.004)
            x = np.arange(len(a))
            b = np.interp(x + 60 * np.sin(2 * np.pi * 3.1 * x / SR) / np.pi, x, a)
            c = line(self.under(), beat, total, REED, rng, tilt=.8, floor=.12, vib=(5, .03), attack=.03, glide=.01, legato=.2, breath=0)
            out = pan(a, -.25) * .26 + pan(b, .2) * .2 + pan(c, .35) * .15
        elif what == "brass":
            out = section([mel, self.under()], body=HORN, players=3, spread=.3, tilt=.8, floor=.04, attack=.035, glide=.02, legato=.3, breath=.004, **kw) * .34
            out += section([moved(mel, -12)], body=HORN, players=2, spread=.2, tilt=.75, floor=.05, attack=.04, glide=.02, legato=.3, breath=.004, **kw) * .26
        elif what == "trumpet":
            out = pan(line(mel, beat, total, HORN, rng, tilt=.75, floor=.06, vib=(5.2, .12), attack=.05, glide=.03, legato=.55, breath=.006), .05) * .42
        elif what == "fiddle":
            out = section([moved(mel, 12 if midi(max((n for n, _, _ in mel if n), key=midi)) < 81 else 0)], body=VIOLIN, players=4, spread=.5, centre=.2, tilt=.95, floor=.08, attack=.04, legato=.4, **kw) * .24
        elif what == "choir":  # the company: melody, second voice and the basses on the root
            kw2 = dict(body=BARITONE, tilt=.9, floor=.025, attack=.045, glide=.05, legato=.38, breath=.012, spread=.85)
            out = section([moved(mel, -12)], players=7, **kw2, **kw) * .46
            out += section([moved(self.under(), -12)], players=5, **kw2, **kw) * .32
            out += section([[(named(self.near(self.at(h * 2)[0], 38)), 2, 1.0) for h in half]], players=4, **kw2, **kw) * .34
        elif what == "hum":
            v = [[(named(self.near(self.at(h * 2)[k], low)), 2, 1.0) for h in half] for k, low in [(0, 40), (2, 47), (1, 52)]]
            out = section(v, body=BARITONE_OO, players=4, spread=.85, tilt=1.0, floor=.02, attack=.2, glide=.08, legato=.7, **kw) * .42
        elif what == "strings":
            v = [[(named(self.near(self.at(h * 2)[k], low)), 2, 1.0) for h in half] for k, low in [(0, 36), (2, 50), (1, 60)]]
            out = section(v, body=CELLO, players=4, spread=.8, tilt=1.0, floor=.07, attack=.15, legato=.7, **kw) * .24
        elif what == "guitar":
            g = []
            for h in half:
                c = self.at(h * 2)
                t = h * 2 * beat
                g.append((t, 440 * 2 ** ((self.near(c[0 if h % 2 == 0 else 2], 40) - 69) / 12), beat, .9))
                for q, k in [(1, 1.0), (1.5, .5)]:
                    for n, pc in enumerate(c):
                        g.append((t + q * beat + n * .010, 440 * 2 ** ((self.near(pc, 55) - 69) / 12), beat * .5, .5 * k))
            out = plucked(total, g, life=1.1, place=-.35) * .42
        elif what == "piano":
            g = []
            for h in half:
                c = self.at(h * 2)
                g += [((h * 2 + q) * beat, 440 * 2 ** ((m - 69) / 12), 1.4 * beat, k) for q, m, k in [(0, self.near(c[0], 33), .9), (.5, self.near(c[2], 45), .4), (1, self.near(c[1], 50), .45), (1.5, self.near(c[2], 45), .4)]]
            out = struck(total, g, rng) * .6
        elif what == "hey":  # shouted on the last beat of every other bar
            v = [(None, 7, 0), ("D4", .4, 1.0), (None, .6, 0)] * (self.beats // 8) + ([(None, self.beats % 8, 0)] if self.beats % 8 else [])
            out = section([v, moved(v, -5)], body=HEY, players=6, spread=.9, tilt=.7, floor=.05, attack=.012, glide=.01, legato=0, breath=.05, **kw) * .5
        self.made[what] = out
        return out


def kicked(total, hits, long=.24, top=170, low=47):
    out = np.zeros(int(total * SR))
    for t0, loud in hits:
        a = int(t0 * SR)
        n = min(int(.55 * SR), len(out) - a)
        x = np.arange(n) / SR
        ph = 2 * np.pi * (low * x + (top - low) * .028 * (1 - np.exp(-x / .028)))
        out[a:a + n] += np.tanh(np.sin(ph) * np.exp(-x / long) * 2.4 + np.exp(-x / .002) * .5) * np.clip((n - np.arange(n)) / 900, 0, 1) * loud
    return out


def clapped(total, hits, rng, big=1.0):
    """A field drum and a wall of hands at once."""
    out = np.zeros((2, int(total * SR)))
    for t0, loud in hits:
        a = int(t0 * SR)
        n = min(int(.6 * SR), out.shape[1] - a)
        x = np.arange(n) / SR
        for c in range(2):
            z = rng.normal(size=n)
            e = sum(np.exp(-np.clip(x - d, 0, None) / .012) * (x >= d) for d in (0, .011, .023)) * .5 + np.exp(-x / (.10 * big)) * .9
            out[c, a:a + n] += np.tanh((band(z, 700, 6500) * e * 1.5 + np.sin(2 * np.pi * 178 * x + 3 * np.exp(-x / .012)) * np.exp(-x / .08) * .9) * 1.3) * np.clip((n - np.arange(n)) / 2000, 0, 1) * loud
    return out


def hats(total, hits, rng):
    out = np.zeros(int(total * SR))
    for t0, loud, long in hits:
        a = int(t0 * SR)
        n = min(int(.2 * SR), len(out) - a)
        z = np.diff(rng.normal(size=n + 2), 2)
        out[a:a + n] += z * np.exp(-np.arange(n) / SR / long) * loud * .3
    return out


def bass(song, kind):
    """Saturated low notes: held, or struck between the kicks."""
    out = np.zeros(int((song.secs + 1.2) * SR))
    for h in range(len(song.chords)):
        c = song.at(h * 2)
        root = song.near(c[0], 33)
        play = {"long": [(0, 1.9, root)], "off": [(q + .5, .42, root) for q in (0, 1)], "run": [(0, .4, root), (.5, .4, root), (1, .4, song.near(c[2], 33)), (1.5, .4, root)]}[kind]
        for q, d, m in play:
            a, n = int((h * 2 + q) * song.beat * SR), int(d * song.beat * SR)
            x = np.arange(n) / SR
            f = 440 * 2 ** ((m - 69) / 12)
            s = sum(np.sin(2 * np.pi * f * k * x) / k * np.exp(-x * k * (.5 if kind == "long" else 2.2)) for k in range(1, 9))
            out[a:a + n] += np.tanh(s * 1.5) * np.clip(x / .006, 0, 1) * np.clip((n - np.arange(n)) / (.025 * SR), 0, 1)
    return out


def present(x):
    """Words and strings forward, the cellar tidied: it must still work on the speakers of a laptop."""
    n = x.shape[1]
    f = np.maximum(np.fft.rfftfreq(n, 1 / SR), 1.0)
    db = 8.0 / (1 + (1500 / f) ** 2) - 5.0 / (1 + (f / 95) ** 3) - 18.0 / (1 + (f / 30) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * 10 ** (db / 20), n)


BEATS = {  # per bar of four: kick, clap, hats (beat, loudness)
    "four": ([(0, 1), (1, 1), (2, 1), (3, 1)], [(1, .8), (3, .9)], [(q + .5, .8) for q in range(4)] + [(q + .25, .25) for q in range(4)] + [(q + .75, .3) for q in range(4)]),
    "march": ([(0, 1), (2, .95), (2.5, .5)], [(1, .8), (3, .9), (3.75, .35)], [(q * .5, .5 if q % 2 else .3) for q in range(8)]),
    "half": ([(0, 1), (.75, .6), (2.5, .85)], [(2, 1.0)], [(q * .5, .5) for q in range(8)] + [(3.25, .4), (3.625, .35), (3.75, .4), (3.875, .45)]),
    "tick": ([], [], [(q + .5, .5) for q in range(4)]),
}


def remix(form, seed, room=1.9, wet=.30, rms=.185):
    """form: [(song part, {layer: loudness}, beat, bass, snare roll)]"""
    rng = np.random.default_rng(seed)
    total = sum(f[0].secs for f in form)
    n = int(total * SR)
    warm, dry, duck = np.zeros((2, n)), np.zeros((2, n)), np.ones(n)
    low = np.zeros(n)

    def put(dst, x, at):
        """Added at its place; what rings past the end comes round to the beginning."""
        a = int(at * SR)
        k = min(x.shape[-1], n - a)
        dst[..., a:a + k] += x[..., :k]
        if x.shape[-1] > k:
            dst[..., :x.shape[-1] - k] += x[..., k:]

    t = 0.0
    for song, layers, beat, low_kind, roll in form:
        build = 1.0 if beat in BEATS and beat != "tick" else .72  # held back until the drums come in
        for what, k in layers.items():
            put(warm, song.layer(what, seed) * k * build * STAND.get(what, 1.0), t)
        nbars, b = song.beats // 4, song.beat
        if low_kind:
            put(low, bass(song, low_kind), t)
        if beat:
            kick, clap, hat = BEATS[beat]
            ks = [((i * 4 + q) * b, l) for i in range(nbars) for q, l in kick]
            if ks:
                put(dry, np.stack([kicked(song.secs + .6, ks, .34 if beat == "half" else .22)] * 2) * .36, t)
                for q, l in ks:
                    a = int((t + q) * SR)
                    m = min(int(.4 * SR), n - a)
                    duck[a:a + m] = np.minimum(duck[a:a + m], 1 - .55 * l * np.exp(-np.arange(m) / SR / .11))
            if clap:
                put(dry, clapped(song.secs + .7, [((i * 4 + q) * b, l) for i in range(nbars) for q, l in clap], rng, 1.8 if beat == "half" else 1.0) * .48, t)
            put(dry, pan(hats(song.secs + .3, [((i * 4 + q) * b, l, .06 if q % 1 == .5 and beat == "four" else .022) for i in range(nbars) for q, l in hat], rng), .25) * .30, t)
        if roll:  # the drummer of the column
            r = [((i * 4 + q) * b, l * roll) for i in range(nbars) for q, l in [(0, 1), (.75, .3), (1, .6), (1.5, .45), (2, .9), (2.75, .3), (3, .55), (3.25, .35), (3.5, .6), (3.75, .4)]]
            r += [((nbars * 4 - 1 + q / 8) * b, roll * (.3 + .09 * q)) for q in range(8)]
            put(warm, pan(snare(song.secs + .5, r, rng), .3) * .26, t)
        if t > 0 and beat in ("four", "march", "half"):  # the crash that opens a part
            m = int(1.8 * SR)
            x = np.arange(m) / SR
            put(dry, np.stack([band(rng.normal(size=m), 1800, 9000) for _ in range(2)]) * np.exp(-x / .5) * .16, t)
        t += song.secs
    warm *= duck ** .6
    wetted = wrap(hall(warm, room, wet, rng), n)
    air = wrap(hall(dry * [[1.0], [1.0]], .7, .16, rng), n)
    mix = wetted + air + np.stack([low, low]) * duck * .15
    return even(present(mix), rms, .93)


def korobeiniki():
    a = "E4:1.5 G#4:.5 B4:1 G#4:.5 E4:.5 | A4:1.5 C5:.5 E5:1 D5:.5 C5:.5 | B4:1.5 C5:.5 D5:1 E5:1 | C5:1 A4:1 A4:2 "
    b = "F5:1.5 G5:.5 A5:1 G5:.5 F5:.5 | E5:1.5 F5:.5 E5:1 D5:.5 C5:.5 | B4:1.5 C5:.5 D5:1 E5:1 | C5:1 A4:1 A4:2 "
    A, B = Song(140, a + a, "E | Am | E | Am | E | Am | E | Am"), Song(140, b + b, "Dm | Am | E | Am | Dm | Am | E | Am")
    return remix([(A, {"garmon": 1, "guitar": .9}, None, None, 0), (B, {"garmon": 1, "guitar": .9}, "tick", "off", .5),
                  (A, {"garmon": 1, "guitar": .7, "choir": .8}, "four", "off", 0), (B, {"garmon": .9, "choir": 1, "guitar": .6, "hey": .8}, "four", "off", 0),
                  (A, {"choir": 1, "strings": .9}, "half", "long", 0),
                  (A, {"garmon": 1, "choir": .8, "fiddle": .9, "hey": .8}, "four", "off", .4), (B, {"garmon": 1, "choir": 1, "fiddle": 1, "hey": .9}, "four", "off", .4)], 51)


def internationale():
    v = """C5:1.5 B4:.5 D5:.5 C5:.5 G4:.5 E4:.5 A4:2 F4:1.5 A4:.5 D5:1.5 C5:.5 B4:.5 A4:.5 G4:.5 F4:.5 E4:3 -:.5 G4:.5
        C5:1.5 B4:.5 D5:.5 C5:.5 G4:.5 E4:.5 A4:2 F4:1 D5:.5 C5:.5 B4:1.5 D5:.5 F5:1.5 B4:.5 C5:2.5 -:.5 E5:.5 D5:.5
        B4:2 A4:.5 B4:.5 C5:.5 A4:.5 B4:2 G4:1 F#4:.5 G4:.5 A4:1 A4:.5 A4:.5 D5:1.5 C5:.5 B4:3 -:.5 D5:.5
        D5:1.5 B4:.5 G4:.5 G4:.5 F#4:.5 G4:.5 E5:2 C5:.5 A4:.5 B4:.5 C5:.5 B4:1 D5:1 C5:1 A4:1 G4:2.5 -:.5 E5:.5 D5:.5"""
    c = """C5:2 G4:1.5 E4:.5 A4:2 F4:1 D5:.5 C5:.5 B4:2 A4:1.5 G4:.5 G4:2.5 -:.5 G4:1
        E5:2 D5:1 G4:1 C5:2 B4:1.5 B4:.5 A4:1.5 G#4:.5 A4:1 D5:1 D5:2.5 -:.5 E5:.5 D5:.5
        C5:2 G4:1.5 E4:.5 A4:2 F4:1 D5:.5 C5:.5 B4:2 A4:1.5 G4:.5 E5:2.5 -:.5 E5:1
        G5:2 F5:1 E5:1 D5:.5 C#5:.5 D5:.5 E5:.5 F5:1.5 F5:.5 E5:1.5 E5:.5 D5:1.5 D5:.5 C5:3 -:.5 G4:.5"""
    V = Song(100, v, "C | F Dm | G | C | C | F Dm | G | C | G D | G | D | G | G | C Am | G D | G", -2)
    R = Song(100, c, "C | F Dm | G | C | C G | Am E | Am D | G | C | F Dm | G | C | C F | Dm | C G | C", -2)
    return remix([(V, {"trumpet": 1, "hum": .9, "strings": .5}, None, "long", .55), (R, {"choir": 1, "brass": .9, "strings": .7}, "half", "long", .3)], 52, 2.6, .38)


def comrades():
    m = """G4:1 G4:.75 G4:.25 A4:1 G4:.75 F#4:.25 | G4:2 E4:2 | G4:1 G4:.75 G4:.25 A4:1 B4:.75 B4:.25 | C5:3.5 -:.5
        | A4:1 A4:.75 A4:.25 C5:1 B4:.75 A4:.25 | G4:1 E5:1 E5:2 | F5:1 D5:.75 C5:.25 B4:1 A4:.75 B4:.25 | C5:3 -:1
        | A4:1 A4:.75 A4:.25 C5:1 B4:.75 A4:.25 | G4:1 E5:1 E5:2 | F5:1 D5:.75 C5:.25 B4:1 A4:.75 B4:.25 | C5:3 -:1"""
    s = Song(108, m, "C F | C | G | C | F | C | Dm G | C | F | C | Dm G | C", -3)
    return remix([(s, {"whistle": 1, "guitar": 1, "hum": .5}, "tick", None, .6), (s, {"choir": 1, "strings": .7}, "march", "run", .4),
                  (s, {"choir": 1, "brass": .8, "fiddle": .7, "hey": .7}, "march", "run", .5)], 53, 2.1, .33)


def heller():
    v = """C4:1 G4:1 E4:1 C4:1 | B3:1 G4:1 G4:1.5 G4:.5 | G4:2.5 A4:.5 G4:.5 F4:.5 | E4:1 A4:1 G4:1 E4:1 | F4:1 A4:1 C5:1 C5:1 | C5:2 G4:1.5 C5:.5
        | B4:2.5 A4:.5 G4:.5 F4:.5 | E4:1 A4:1 G4:1 E4:1 | F4:1 A4:1 C5:1 C5:1 | E5:2 C5:1.5 C5:.5 | D5:2.5 F5:.5 E5:.5 D5:.5 | C5:3 -:1"""
    r = """G4:2 A4:1 G4:1 | E4:1.5 E4:.5 E4:2 | C5:2 D5:1 C5:1 | A4:1.5 A4:.5 A4:1.5 C5:.5 | B4:1.5 G4:.5 E5:1.5 D5:.5 | C5:.5 C5:.5 B4:.5 A4:.5 G4:.5 F4:.5 E4:.5 D4:.5
        | G4:2 A4:1 G4:1 | E4:1.5 E4:.5 E4:2 | C5:2 D5:1 E5:1 | F5:1.5 A4:.5 A4:1.5 C5:.5 | B4:1.5 G4:.5 E5:1.5 D5:.5 | C5:3 C4:1"""
    V = Song(122, v, "C | G | G | C | F | C | G | C | F | C | G | C")
    R = Song(122, r, "C | C | C F | F | G | C G | C | C | C | F | G | C")
    return remix([(V, {"whistle": 1, "guitar": .8}, "tick", None, .7), (R, {"choir": .9, "guitar": .7}, "march", "off", .5),
                  (V, {"choir": 1, "brass": .55, "strings": .6}, "march", "run", .4), (R, {"choir": 1, "brass": .9, "hey": .7}, "four", "off", .5)], 54)


def soldaten():
    m = """A4:1 A4:.75 A4:.25 B4:1 A4:1 | F#4:.5 F#4:.5 E4:.5 F#4:.5 A4:1 G4:1 | A4:1 A4:.75 A4:.25 C#5:1 B4:1 | G4:.5 G4:.5 G4:.5 G4:.5 B4:1 A4:.5 A4:.5
        | A4:1 A4:.5 A4:.5 A4:1 A4:.5 A4:.5 | A4:1 A4:.5 A4:.5 A4:1 A4:.5 A4:.5 | D5:1 C#5:.5 B4:.5 A4:.75 A4:.25 A4:.5 B4:.5 | G4:.75 G4:.25 G4:.5 A4:.5 F#4:.75 F#4:.25 F#4:.5 A4:.5
        | D5:1 C#5:.5 B4:.5 A4:.75 A4:.25 A4:.5 B4:.5 | G4:.75 G4:.25 G4:.5 A4:.5 F#4:1 -:1"""
    s = Song(118, m, "D | D A | A | A D | A D | A D | D | A D | D | A D")
    return remix([(s, {"whistle": .9, "guitar": 1}, "tick", None, .7), (s, {"brass": 1, "guitar": .6}, "march", "off", .6),
                  (s, {"choir": 1, "strings": .7}, "half", "long", 0), (s, {"choir": 1, "brass": .9, "hey": .8, "guitar": .5}, "four", "off", .5)], 55)


def kamerad():
    m = """C5:1 E5:1 E5:1 D5:1 | C5:2 G4:1 C5:.5 D5:.5 | E5:1 G5:1 G5:1 F5:1 | E5:2 -:1 C5:.5 D5:.5 | E5:1 E5:1 E5:1 D5:1 | E5:1.5 F5:.5 G5:1 F5:.5 E5:.5
        | D5:1 D5:1 D5:1 D5:.5 C5:.5 | D5:1.5 E5:.5 F5:1 G5:1 | E5:1 E5:1 D5:1 D5:.5 E5:.5 | C5:2 D5:2 | E5:1 G5:1 D5:1 D5:.5 E5:.5 | C5:2 -:1 G4:1"""
    s = Song(68, m, "C G | C | C G | C | C G | C | G | G | C G | Am G | C G | C", -4)
    return remix([(s, {"trumpet": 1, "piano": .9, "hum": .5}, None, None, .25), (s, {"choir": 1, "trumpet": .5, "strings": .9, "piano": .5}, "half", "long", .3)], 56, 3.4, .45, .175)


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
    **{k: (f"music/menu_{k}", f, []) for k, f in [("korobeiniki", korobeiniki), ("internationale", internationale), ("comrades", comrades), ("heller", heller), ("soldaten", soldaten), ("kamerad", kamerad)]},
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
