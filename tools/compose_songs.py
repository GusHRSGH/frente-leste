"""The marching songs of both armies, slowed to a funeral march and played by recorded instruments.

    python tools/compose_songs.py [name ...]      writes assets/audio/music/menu_<name>.ogg

The instruments are the VSCO 2 Community Edition (github.com/sgossner/VSCO-2-CE, CC0), unpacked in raw/vsco2,
which stays out of Git. The boots are the game's own recorded steps; only the echo of the room is worked out. The songs, all long in the public domain:
  Korobeiniki            folk song, words by Nekrasov, 1861
  The Internationale     Pierre De Geyter, 1888 (died 1932); the Soviet anthem until 1944
  Smelo, tovarishchi     Leonid Radin, 1896 (died 1900)
  Ein Heller             student song of the 1830s, sung on the march
  Wenn die Soldaten      soldiers' song, 19th century
  Der gute Kamerad       Friedrich Silcher, 1825
Not here on purpose: Katyusha, Tri tankista and Erika still belong to somebody, and nothing of the SS.
"""
import glob
import os
import re
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

import compose_menu_audio as base
from compose_menu_audio import SR, band, hall, pan, tune, wrap

LIB = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "raw", "vsco2")
PC = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}

# folder, octaves its file names are short of the truth, how to tell soft from loud, place in the room, strength
PLAYERS = {
    "cellos": ("Strings/Cello Section/susvib", 1, ("_v1_", "_v3_"), .30, 1.0),
    "bass": ("Strings/Solo Contrabass/SusVib", 1, ("_v1_", "_v3_"), .45, 1.0),
    "violins": ("Strings/Violin Section/susVib", 1, ("_v1", "_v2"), -.40, .8),
    "violin": ("Strings/Solo Violin/Arco Vib", 0, ("_p.", "_f."), -.15, .9),
    "trombones": ("Brass/Tenor Trombone/sus", 1, ("_v1_", "_v2_"), .35, .9),
    "horns": ("Brass/F Horn/sus", 1, ("_v1_", "_v2_"), -.30, .9),
    "trumpet": ("Brass/Trumpet/sus", 1, ("_v1_", "_v1_"), .10, .8),
    "piano": ("Keys/Upright Nr1", 0, ("_mf_", "_mf_"), -.05, 1.0),
}
_wavs = {}


def wav(path, trim=True):
    """16, 24 or 32 bit, as (channels, samples) at our rate."""
    if path in _wavs:
        return _wavs[path]
    raw = open(path, "rb").read()
    at, fmt, data = 12, None, b""
    while at + 8 <= len(raw):
        size = int.from_bytes(raw[at + 4:at + 8], "little")
        if raw[at:at + 4] == b"fmt ":
            fmt = raw[at + 8:at + 8 + size]
        elif raw[at:at + 4] == b"data":
            data = raw[at + 8:at + 8 + size]
        at += 8 + size + (size & 1)
    kind, ch, rate, bits = int.from_bytes(fmt[:2], "little"), fmt[2], int.from_bytes(fmt[4:8], "little"), fmt[14]
    if kind == 0xFFFE:
        kind = fmt[24]
    n = len(data) // (ch * bits // 8) * ch
    if kind == 3:
        x = np.frombuffer(data, "<f4", n).astype(float)
    elif bits == 24:
        b = np.frombuffer(data, np.uint8, n * 3).reshape(-1, 3).astype(np.int32)
        x = ((b[:, 0] << 8 | b[:, 1] << 16 | b[:, 2] << 24) >> 8) / 2 ** 23
    else:
        x = np.frombuffer(data, f"<i{bits // 8}", n) / 2 ** (bits - 1)
    x = x.reshape(-1, ch).T
    x = np.stack([x[0], x[-1]])
    if rate != SR:
        t = np.arange(int(x.shape[1] * SR / rate)) * rate / SR
        x = np.stack([np.interp(t, np.arange(x.shape[1]), c) for c in x])
    if trim:  # start where the note does
        e = np.abs(x).max(axis=0)
        x = x[:, max(0, int(np.argmax(e > .08 * e.max())) - int(.012 * SR)):]
    _wavs[path] = x
    return x


def heard(x, guess):
    """The pitch that really sounds, near the one the file is named after."""
    a = x.mean(axis=0)[int(.25 * SR):int(.25 * SR) + (1 << 16)]
    s = np.abs(np.fft.rfft(a * np.hanning(len(a)), 1 << 18))
    f0 = 440 * 2 ** ((guess - 69) / 12)
    cents = np.arange(-90, 91, 2)
    score = [sum(np.interp(f0 * 2 ** (c / 1200) * h * (1 << 18) / SR, np.arange(len(s)), s) / h ** .5 for h in range(1, 7)) for c in cents]
    return guess + cents[int(np.argmax(score))] / 100


class Player:
    """One recorded instrument: the nearest note, retuned, bowed again when the breath runs out."""

    def __init__(self, name, rng):
        folder, up, marks, self.place, self.strength = PLAYERS[name]
        self.name, self.rng = name, rng
        self.layers = []
        for mark in marks:
            got = {}
            for p in sorted(glob.glob(os.path.join(LIB, folder, "*.wav"))):
                m = re.search(r"_([A-G]#?)(-?\d)_", os.path.basename(p))
                if m and mark in os.path.basename(p):
                    got.setdefault(12 * (int(m[2]) + 1 + up) + PC[m[1]], p)
            assert got, (name, mark)
            self.layers.append(got)
        self.tuned = {}

    def sample(self, m, loud):
        got = self.layers[int(loud > .62)]
        near = min(got, key=lambda k: (abs(k - m), k))
        p = got[near]
        if p not in self.tuned:
            x = wav(p)
            body = x[:, int(.15 * SR):int(1.6 * SR)]
            self.tuned[p] = (heard(x, near), 1 / (np.sqrt((body ** 2).mean()) + 1e-9))
        return wav(p), *self.tuned[p]

    def note(self, out, t, m, dur, loud, attack=.05, release=.30, swell=.0):
        x, own, gain = self.sample(m, loud)
        ratio = 2 ** ((m + self.rng.normal(0, .025) - own) / 12)
        have = (x.shape[1] - 2) / ratio / SR
        if self.name == "piano":
            attack, dur = .002, min(dur, have - .1)
        elif dur + release > have * .92:  # a new bow, a new breath
            half = max(dur / 2, .5)
            self.note(out, t, m, half, loud, attack, .35, swell)
            if dur - half > .2:
                self.note(out, t + half - .12, m, dur - half + .12, loud * .96, .22, release, swell)
            return
        n = int((dur + release) * SR)
        at = np.arange(n) * ratio
        at = at[at < x.shape[1] - 1]
        n = len(at)
        s = np.arange(n) / SR
        env = np.clip(s / attack, 0, 1) * np.clip((dur + release - s) / release, 0, 1) ** 1.4
        env *= 1 + swell * np.sin(np.pi * np.clip(s / max(dur, .1), 0, 1))
        a = int(max(0, t) * SR)
        n = min(n, out.shape[1] - a)
        if n <= 0:
            return
        l, r = np.cos((self.place + 1) * np.pi / 4), np.sin((self.place + 1) * np.pi / 4)
        i = at[:n].astype(int)
        f = at[:n] - i
        for c, g in enumerate((l, r)):
            y = x[c, i] * (1 - f) + x[c, i + 1] * f
            out[c, a:a + n] += y * env[:n] * g * gain * loud * self.strength * .1

    def sing(self, out, notes, beat, start, loud, early=.05):
        """A melody, one note leaning into the next."""
        t = 0.0
        for m, d, shape in notes:
            if m is not None:
                k = loud(t) * shape
                self.note(out, start + t * beat - early + self.rng.normal(0, .010), m, d * beat, k, .09 if d >= .5 else .05, .34 if d >= 1 else .22, .22 if d >= 1.5 else .08)
            t += d

    def hold(self, out, voice, beat, start, loud, early=.09):
        """[(midi, beats)]: the same note twice running is held, not struck again."""
        t, i = 0.0, 0
        while i < len(voice):
            m, d = voice[i]
            while i + 1 < len(voice) and voice[i + 1][0] == m and d < 6:
                i += 1
                d += voice[i][1]
            if m is not None:
                self.note(out, start + t * beat - early + self.rng.normal(0, .02), m, d * beat, loud(t + d / 2), .28, .55, .12)
            t += d
            i += 1


# ---------------------------------------------------------------- the songs, turned to minor

def midi(n):
    return int(round(69 + 12 * np.log2(base.hz(n) / 440)))


class Song:
    """Melody written in its own major, a chord (or two) for every bar of the minor it is turned into.

    'there' are the bars that lean on the fifth and keep their sixth step; turn=False is a song in minor already."""

    def __init__(self, tonic, bpm, by, melody, chords, there=(), turn=True):
        self.beat = 60 / bpm
        self.chords = [(b.split() * 2)[:2] if len(b.split()) == 1 else b.split() for b in chords.split("|")]
        root = PC[tonic]
        self.by = by
        self.mel, t = [], 0.0
        for n, d, _ in tune(melody):
            m = None
            if n:
                m = midi(n)
                bar = int(t / 4 + 1e-6)
                chord = self.chords[bar][int((t % 4) / 2 + 1e-6)]
                step = (m - root) % 12
                away = bar in there
                dominant = chord == self.fifth(root)
                if turn and (step == 4 or (step == 9 and not away) or (step == 11 and not dominant)):
                    m -= 1
                m += by
            self.mel.append((m, d, 1.08 if t % 4 < .01 else 1.0))
            t += d
        assert abs(t - 4 * len(self.chords)) < 1e-6, (t, 4 * len(self.chords))
        self.bars = len(self.chords)

    @staticmethod
    def fifth(root):
        return [k for k, v in PC.items() if v == (root + 7) % 12][0]

    def tones(self, bar, half):
        c = self.chords[bar][half]
        flat = c[1:2] == "b"
        r = PC[c[0]] - flat + (c[1:2] == "#") + self.by
        return [r % 12, (r + (3 if c.endswith("m") else 4)) % 12, (r + 7) % 12]

    def roots(self, low):
        return [(low + (self.tones(b, h)[0] - low) % 12, 2) for b in range(self.bars) for h in (0, 1)]

    def voices(self, low, count=3):
        """Chords that move as little as they can."""
        had, out = [low + 4 * i for i in range(count)], [[] for _ in range(count)]
        for b in range(self.bars):
            for h in (0, 1):
                want = self.tones(b, h)
                can = [m for m in range(low - 3, low + 17) if m % 12 in want]
                best = None
                for i, a in enumerate(can):
                    for j in range(i + 1, len(can)):
                        for k in (range(j + 1, len(can)) if count == 3 else [None]):
                            v = [a, can[j]] + ([can[k]] if k is not None else [])
                            miss = len(set(want[:2] if count == 2 else want) - {m % 12 for m in v})
                            cost = sum(abs(p - q) for p, q in zip(v, had)) + 9 * miss + .15 * abs(v[0] - low)
                            if best is None or cost < best[0]:
                                best = (cost, v)
                had = best[1]
                for i, m in enumerate(had):
                    out[i].append((m, 2))
        return out


def up(notes, by):
    return [(None if m is None else m + by, d, k) for m, d, k in notes]


# ---------------------------------------------------------------- the drums of the column

class Drums:
    def __init__(self, rng):
        self.rng = rng
        p = os.path.join(LIB, "VSCO 1 Percussion", "drums")
        self.big = {k: [os.path.join(p, "bass", f"bdrum_{k}_{i}.wav") for i in n] for k, n in {"muted_mp": (1, 2), "muted_pp": (1, 2, 3), "mp": (1, 2), "f": (1, 2), "fff": (1, 2)}.items()}
        s = os.path.join(p, "snare")
        self.side = {"soft": [os.path.join(s, "drum2", f"snare2_nosnare_p_{i}.wav") for i in (1, 2, 3)], "firm": [os.path.join(s, "drum2", f"snare2_nosnare_mf_{i}.wav") for i in (1, 2)] + [os.path.join(s, "drum2", "snare2_nosnare_f_1.wav")]}
        self.pot = sorted(glob.glob(os.path.join(LIB, "Percussion", "Timpani", "Timpani*_Hit_v3_rr1_Sum.wav")))

    def hit(self, out, path, t, loud, place=0.0, ratio=1.0, long=3.5):
        x = wav(path)
        x = x / np.abs(x).max()
        at = np.arange(int(min(long, (x.shape[1] - 2) / ratio / SR) * SR)) * ratio
        a = int(max(0, t + self.rng.normal(0, .006)) * SR)
        n = min(len(at), out.shape[1] - a)
        if n <= 0:
            return
        i, fade = at[:n].astype(int), np.clip((len(at) - np.arange(n)) / (.25 * SR), 0, 1)
        f = at[:n] - i
        for c in range(2):
            out[c, a:a + n] += (x[c, i] * (1 - f) + x[c, i + 1] * f) * fade * loud * (1 + place * (1 if c else -1))

    def any(self, d, k):
        return d[k][self.rng.integers(len(d[k]))]

    def march(self, out, bars, beat, start, loud, heavy):
        """A dead march: a step, a step, and the muffled side drum between them."""
        for b in range(bars):
            k, t = loud(b * 4 + 1), start + b * 4 * beat
            self.hit(out, self.any(self.big, "f" if heavy(b) else "muted_mp"), t, .62 * k)
            self.hit(out, self.any(self.big, "mp" if heavy(b) else "muted_pp"), t + 2 * beat, .40 * k)
            if heavy(b) and b % 4 == 0:
                self.hit(out, self.any(self.big, "fff"), t, .55 * k, long=5)
            taps = [(0, .5), (1, .32), (2, .5), (2.75, .2), (3, .36)] + ([(3.5, .2), (3.67, .24), (3.83, .3)] if b % 2 else [])
            for q, l in taps:
                self.hit(out, self.any(self.side, "firm" if heavy(b) else "soft"), t + q * beat, l * .42 * k, .3)
                if q in (0, 2):  # the flam before the step
                    self.hit(out, self.any(self.side, "soft"), t + q * beat - .045, l * .16 * k, .3)


def boots(total, beat, rng, loud):
    """Many men in step, never quite together: recorded steps on dirt."""
    folder = os.path.join(base.OUT, "foley")
    steps = []
    for i in range(1, 6):
        raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", os.path.join(folder, f"step_dirt_0{i}.ogg"), "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"], capture_output=True, check=True).stdout
        x = band(np.frombuffer(raw, "<f4").astype(float), 120, 6000)
        steps.append(x / np.sqrt((x ** 2).mean()) * .12)
    out = np.zeros((2, int(total * SR)))
    for b in range(int(total / beat)):
        for _ in range(7):
            x = steps[rng.integers(5)]
            x = np.interp(np.arange(0, len(x) - 1, rng.uniform(.85, 1.1)), np.arange(len(x)), x)
            a = max(0, int((b * beat + rng.normal(0, .022)) * SR) - int(.04 * SR))
            n = min(len(x), out.shape[1] - a)
            if n > 0:
                out[:, a:a + n] += pan(x[:n] * rng.uniform(.4, 1) * loud(b), rng.uniform(-.8, .8))
    return out


def dead_march(parts, first, seed, second, intro=2):
    """The song comes out of the dark on one instrument, passes with the whole column, and goes."""
    rng = np.random.default_rng(seed)
    song = parts[0]
    beat = song.beat
    total_bars = intro + sum(p.bars for p in parts) + 1
    n = int(total_bars * 4 * beat * SR)
    room, floor = np.zeros((2, n)), np.zeros((2, n))
    who = {k: Player(k, np.random.default_rng(seed + i)) for i, k in enumerate(PLAYERS)}
    drums = Drums(rng)
    t0 = intro * 4 * beat
    end = (total_bars - 1) * 4 * beat
    line_low = {"cellos": -12, "horns": -12, "violin": 0, "trumpet": 0, "trombones": -12}

    # the ground everything stands on: basses on the tonic before and after
    home = song.roots(28)[0][0]
    tonic = [(home, 4)]
    who["bass"].hold(room, tonic * intro, beat, 0, lambda t: .45 + .02 * t)
    who["cellos"].hold(room, [(home + 19 if home + 19 < 55 else home + 7, 4)] * intro, beat, 0, lambda t: .28)
    who["bass"].hold(room, tonic, beat, end, lambda t: .45)
    drums.march(floor, intro, beat, 0, lambda t: .55, lambda b: False)

    start = t0
    for p, song in enumerate(parts):
        bars = song.bars
        full = p == len(parts) - 1
        rise = (lambda t: .50 + .16 * t / (bars * 4)) if not full else (lambda t: .66 + .30 * np.sin(np.pi * min(1, t / (bars * 4) * 1.08)) ** .8)
        who["bass"].hold(room, song.roots(28), beat, start, lambda t: rise(t) * .95)
        for name in (second if full else first).split():
            who[name].sing(room, up(song.mel, line_low[name]), beat, start, lambda t: rise(t) * 1.25)
        if not full:
            for v in song.voices(43, 2):
                who["cellos"].hold(room, v, beat, start, lambda t: rise(t) * .42)
            late = bars * 2  # violins only from the middle on
            for v in song.voices(58, 2):
                who["violins"].hold(room, v, beat, start, lambda t: .26 if t > late else .0001)
        else:
            who["violins"].sing(room, song.mel, beat, start, lambda t: rise(t) * .85)
            for v in song.voices(48, 3):
                who["cellos"].hold(room, v, beat, start, lambda t: rise(t) * .48)
            for v in song.voices(43, 2):
                who["trombones"].hold(room, v, beat, start, lambda t: max(.02, rise(t) * .62 - .12))
            who["horns"].hold(room, song.voices(55, 2)[0], beat, start, lambda t: rise(t) * .42)
        for b in range(0, bars, 1 if full else 2):  # a low bell of a piano under the step
            r = song.roots(28)[b * 2][0]
            k = rise(b * 4)
            who["piano"].note(room, start + b * 4 * beat, r, 3.6 * beat, k * .8, release=.8)
            who["piano"].note(room, start + b * 4 * beat, r + 12, 3.6 * beat, k * .5, release=.8)
        drums.march(floor, bars, beat, start, lambda t: rise(t) * (1.15 if full else 1.0), lambda b: full)
        start += bars * 4 * beat
    drums.march(floor, 1, beat, end, lambda t: .5, lambda b: False)

    walk = boots(n / SR - .5, beat, rng, lambda b: .16 + .22 * np.sin(np.pi * b / (total_bars * 4)))
    far = np.stack([band(c, 90, 1500) for c in walk])
    mix = wrap(hall(room, 3.2, .46, rng, dark=3800), n) + wrap(hall(floor * .62, 2.6, .38, rng, dark=3200), n)
    mix[:, :far.shape[1]] += far * .10
    f = np.maximum(np.fft.rfftfreq(n, 1 / SR), 1.0)
    db = -1.5 / (1 + (4000 / f) ** 2) - 24.0 / (1 + (f / 27) ** 4)  # a dark room, no rumble below hearing
    mix = np.fft.irfft(np.fft.rfft(mix) * 10 ** (db / 20), n)
    return level(mix)


def level(x, rms=.17, top=.89):
    """Only the drums' peaks are rounded; the orchestra keeps its loud and its soft."""
    x = x - x.mean(axis=1, keepdims=True)
    for _ in range(3):
        x = x * rms / np.sqrt((x ** 2).mean())
        over = np.abs(x) > .5
        x[over] = np.sign(x[over]) * (.5 + .4 * np.tanh((np.abs(x[over]) - .5) / .4))
    return x * min(1.0, top / np.abs(x).max())


def korobeiniki():
    a = "E4:1.5 G#4:.5 B4:1 G#4:.5 E4:.5 | A4:1.5 C5:.5 E5:1 D5:.5 C5:.5 | B4:1.5 C5:.5 D5:1 E5:1 | C5:1 A4:1 A4:2 "
    b = "F5:1.5 G5:.5 A5:1 G5:.5 F5:.5 | E5:1.5 F5:.5 E5:1 D5:.5 C5:.5 | B4:1.5 C5:.5 D5:1 E5:1 | C5:1 A4:1 A4:2 "
    s = Song("A", 66, 0, a + a + b, "E | Am | E | Am F | E | F Am | E | Am | Dm | Am | E | Am", turn=False)
    return dead_march([s, s], "cellos", 61, "cellos horns")


def internationale():
    v = """C5:1.5 B4:.5 D5:.5 C5:.5 G4:.5 E4:.5 A4:2 F4:1.5 A4:.5 D5:1.5 C5:.5 B4:.5 A4:.5 G4:.5 F4:.5 E4:3 -:.5 G4:.5
        C5:1.5 B4:.5 D5:.5 C5:.5 G4:.5 E4:.5 A4:2 F4:1 D5:.5 C5:.5 B4:1.5 D5:.5 F5:1.5 B4:.5 C5:2.5 -:.5 E5:.5 D5:.5
        B4:2 A4:.5 B4:.5 C5:.5 A4:.5 B4:2 G4:1 F#4:.5 G4:.5 A4:1 A4:.5 A4:.5 D5:1.5 C5:.5 B4:3 -:.5 D5:.5
        D5:1.5 B4:.5 G4:.5 G4:.5 F#4:.5 G4:.5 E5:2 C5:.5 A4:.5 B4:.5 C5:.5 B4:1 D5:1 C5:1 A4:1 G4:2.5 -:.5 E5:.5 D5:.5 """
    r = """C5:2 G4:1.5 E4:.5 A4:2 F4:1 D5:.5 C5:.5 B4:2 A4:1.5 G4:.5 G4:2.5 -:.5 G4:1
        E5:2 D5:1 G4:1 C5:2 B4:1.5 B4:.5 A4:1.5 G#4:.5 A4:1 D5:1 D5:2.5 -:.5 E5:.5 D5:.5
        C5:2 G4:1.5 E4:.5 A4:2 F4:1 D5:.5 C5:.5 B4:2 A4:1.5 G4:.5 E5:2.5 -:.5 E5:1
        G5:2 F5:1 E5:1 D5:.5 C#5:.5 D5:.5 E5:.5 F5:1.5 F5:.5 E5:1.5 E5:.5 D5:1.5 D5:.5 C5:3 -:.5 G4:.5"""
    V = Song("C", 76, -3, v, "Cm | Fm | Gm | Cm | Cm | Fm | G | Cm | Gm D | Gm | D | Gm | Gm | Cm | Gm D | G", range(8, 15))
    R = Song("C", 76, -3, r, "Cm | Fm | G | Cm | Cm Gm | Ab Gm | D | G | Cm | Fm | G | Cm | Eb | Bb Fm | Cm G | Cm", (6,))
    return dead_march([V, R], "cellos", 62, "horns trombones")


def comrades():
    m = """G4:1 G4:.75 G4:.25 A4:1 G4:.75 F#4:.25 | G4:2 E4:2 | G4:1 G4:.75 G4:.25 A4:1 B4:.75 B4:.25 | C5:3.5 -:.5
        | A4:1 A4:.75 A4:.25 C5:1 B4:.75 A4:.25 | G4:1 E5:1 E5:2 | F5:1 D5:.75 C5:.25 B4:1 A4:.75 B4:.25 | C5:3 -:1
        | A4:1 A4:.75 A4:.25 C5:1 B4:.75 A4:.25 | G4:1 E5:1 E5:2 | F5:1 D5:.75 C5:.25 B4:1 A4:.75 B4:.25 | C5:3 -:1"""
    s = Song("C", 60, 2, m, "Cm | Cm | Eb | Ab | Fm | Cm | Fm G | Cm | Fm | Eb | Fm G | Cm")
    return dead_march([s, s], "horns", 63, "cellos trombones")


def heller():
    v = """C4:1 G4:1 E4:1 C4:1 | B3:1 G4:1 G4:1.5 G4:.5 | G4:2.5 A4:.5 G4:.5 F4:.5 | E4:1 A4:1 G4:1 E4:1 | F4:1 A4:1 C5:1 C5:1 | C5:2 G4:1.5 C5:.5
        | B4:2.5 A4:.5 G4:.5 F4:.5 | E4:1 A4:1 G4:1 E4:1 | F4:1 A4:1 C5:1 C5:1 | E5:2 C5:1.5 C5:.5 | D5:2.5 F5:.5 E5:.5 D5:.5 | C5:3 -:1"""
    r = """G4:2 A4:1 G4:1 | E4:1.5 E4:.5 E4:2 | C5:2 D5:1 C5:1 | A4:1.5 A4:.5 A4:1.5 C5:.5 | B4:1.5 G4:.5 E5:1.5 D5:.5 | C5:.5 C5:.5 B4:.5 A4:.5 G4:.5 F4:.5 E4:.5 D4:.5
        | G4:2 A4:1 G4:1 | E4:1.5 E4:.5 E4:2 | C5:2 D5:1 E5:1 | F5:1.5 A4:.5 A4:1.5 C5:.5 | B4:1.5 G4:.5 E5:1.5 D5:.5 | C5:3 C4:1"""
    V = Song("C", 66, 0, v, "Cm | G | Gm | Cm | Fm | Cm | Gm | Cm | Fm | Ab | G | Cm")
    R = Song("C", 66, 0, r, "Cm | Cm | Ab | Fm | Gm Eb | Cm Gm | Cm | Ab | Ab | Fm | G Cm | Cm")
    return dead_march([V, R], "cellos", 64, "horns cellos")


def soldaten():
    m = """A4:1 A4:.75 A4:.25 B4:1 A4:1 | F#4:.5 F#4:.5 E4:.5 F#4:.5 A4:1 G4:1 | A4:1 A4:.75 A4:.25 C#5:1 B4:1 | G4:.5 G4:.5 G4:.5 G4:.5 B4:1 A4:.5 A4:.5
        | A4:1 A4:.5 A4:.5 A4:1 A4:.5 A4:.5 | A4:1 A4:.5 A4:.5 A4:1 A4:.5 A4:.5 | D5:1 C#5:.5 B4:.5 A4:.75 A4:.25 A4:.5 B4:.5 | G4:.75 G4:.25 G4:.5 A4:.5 F#4:.75 F#4:.25 F#4:.5 A4:.5
        | D5:1 C#5:.5 B4:.5 A4:.75 A4:.25 A4:.5 B4:.5 | G4:.75 G4:.25 G4:.5 A4:.5 F#4:1 -:1"""
    s = Song("D", 60, 2, m, "Dm | Dm A | F Gm | Gm Dm | Dm Bb | F A | Bb Dm | Gm Dm | Bb F | A Dm")
    return dead_march([s, s], "trombones", 65, "cellos horns")


def kamerad():
    m = """C5:1 E5:1 E5:1 D5:1 | C5:2 G4:1 C5:.5 D5:.5 | E5:1 G5:1 G5:1 F5:1 | E5:2 -:1 C5:.5 D5:.5 | E5:1 E5:1 E5:1 D5:1 | E5:1.5 F5:.5 G5:1 F5:.5 E5:.5
        | D5:1 D5:1 D5:1 D5:.5 C5:.5 | D5:1.5 E5:.5 F5:1 G5:1 | E5:1 E5:1 D5:1 D5:.5 E5:.5 | C5:2 D5:2 | E5:1 G5:1 D5:1 D5:.5 E5:.5 | C5:2 -:1 G4:1"""
    s = Song("C", 56, -5, m, "Cm G | Cm | Eb Bb | Eb | Cm Gm | Ab Eb | Gm | Bb G | Cm G | Ab G | Cm G | Cm")
    return dead_march([s, s], "trumpet", 66, "cellos horns")


base.JOBS.update({k: (f"music/menu_{k}", f, []) for k, f in [("korobeiniki", korobeiniki), ("internationale", internationale), ("comrades", comrades), ("heller", heller), ("soldaten", soldaten), ("kamerad", kamerad)]})
SONGS = list(base.JOBS)[-6:]

if __name__ == "__main__":
    with ProcessPoolExecutor(max_workers=3) as ex:  # the recordings are held in memory
        for r in ex.map(base.run, sys.argv[1:] or SONGS):
            print(r, flush=True)
