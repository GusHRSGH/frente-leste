"""The three laments of the menu, played by recorded instruments and sung by recorded singers.

    python tools/compose_laments.py [name ...]      writes assets/audio/music/menu_<name>.ogg

The tunes are our own. They walk to the same dead march as compose_songs.py: they start low and almost
alone, the whole column passes, and they go. Instruments: VSCO 2 Community Edition in raw/vsco2 and the
tubular bell of VCSL in raw/vcsl (github.com/sgossner, both CC0). Singers: VocalSet in raw/vocalset
(CC BY 4.0), see choir.py. Nothing here is synthesised; only the echo of the room is worked out.
"""
import glob
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

import compose_menu_audio as base
import compose_songs as songs
from choir import Choir
from compose_menu_audio import SR, band, hall, tune, wrap
from compose_songs import LIB, Drums, Player, boots, heard, level, midi, up, wav

songs.PLAYERS.update({
    "violas": ("Strings/Viola Section/susvib", 1, ("_v1_", "_v2_"), -.10, .9),
    "shiver": ("Strings/Cello Section/trem", 1, ("_v1_", "_v2_"), .20, .8),
    "tuba": ("Brass/Tuba/sus", 1, ("_v1_", "_v2_"), .25, .9),
    "bassoon": ("Woodwinds/Bassoon/sus", 1, ("_v1_", "_v2_"), .05, .8),
})
BELL = os.path.join(LIB, "..", "vcsl", "Idiophones", "Struck Idiophones", "Tubular Bells 1")
MEN = ["m%d" % i for i in range(1, 12)]
WOMEN = ["f%d" % i for i in range(1, 10)]


def notes(text):
    """The melody as (midi, beats, how strongly), one list for every bar."""
    out, bar, t = [], [], 0.0
    for n, d, k in tune(text):
        bar.append((midi(n) if n else None, d, k))
        t += d
        if t > 3.999:
            assert abs(t - 4) < 1e-6, (len(out) + 1, t)
            out.append(bar)
            bar, t = [], 0.0
    assert not bar
    return out


def parts(rows):
    """['D2 A2 F3', ...] -> one voice after another, a chord to the bar."""
    return [[(midi(n), 4) for n in v] for v in zip(*[r.split() for r in rows])]


class Lament:
    def __init__(self, bpm, bars, seed):
        self.beat, self.bars, self.seed = 60 / bpm, bars, seed
        self.rng = np.random.default_rng(seed)
        self.n = int(bars * 4 * self.beat * SR)
        self.room, self.floor, self.far = (np.zeros((2, self.n)) for _ in range(3))
        self.drums = Drums(self.rng)
        self.who = {}

    def at(self, bar):
        return bar * 4 * self.beat

    def player(self, name):
        if name not in self.who:
            self.who[name] = Player(name, np.random.default_rng(self.seed + len(self.who)))
        return self.who[name]

    def sing(self, names, bars, start, loud, by=0):
        line = up([x for b in bars for x in b], by)
        for name in names.split():
            self.player(name).sing(self.room, line, self.beat, self.at(start), loud)

    def hold(self, names, voices, start, loud, by=0):
        for name in names.split():
            for v in voices:
                self.player(name).hold(self.room, [(m + by, d) for m, d in v], self.beat, self.at(start), loud)

    def toll(self, bar, note, loud):
        """The bell of a church: the recorded tube, an octave and more below itself."""
        p = os.path.join(BELL, "chimes_E3_ff_rr2.wav")
        own = heard(wav(p), 64)
        self.drums.hit(self.far, p, self.at(bar), loud, .25, 2 ** ((note - own) / 12), 9)

    def pots(self, note):
        """The kettledrum that is nearest to this note, retuned to it."""
        best = None
        for i in range(1, 6):
            p = os.path.join(LIB, "Percussion", "Timpani", f"Timpani{i}_Hit_v3_rr1_Sum.wav")
            x = wav(p).mean(axis=0)[int(.1 * SR):int(1.1 * SR)]
            s = np.abs(np.fft.rfft(x * np.hanning(len(x)), 1 << 18))
            f = np.arange(len(s)) * SR / (1 << 18)
            s[(f < 55) | (f > 240)] = 0
            own = 69 + 12 * np.log2(f[int(np.argmax(s))] / 440)
            by = (note - own + 6) % 12 - 6
            if best is None or abs(by) < abs(best[1]):
                best = (i, by)
        return best

    def roll(self, bar, note, loud, beats=4):
        """A roll that swells into the bar line."""
        i, by = self.pots(note)
        x = wav(glob.glob(os.path.join(LIB, "Percussion", "Timpani", "Rolls", f"Timpani{i}_Roll_v[45]_rr1_Sum.wav"))[0])
        n = int(min(beats * self.beat, (x.shape[1] - 2) / 2 ** (by / 12) / SR) * SR)
        i = np.arange(n) * 2 ** (by / 12)
        k = i.astype(int)
        y = (x[:, k] * (1 - (i - k)) + x[:, k + 1] * (i - k)) / np.abs(x).max()
        s = np.arange(n) / n
        a = int(self.at(bar) * SR) - n
        self.floor[:, a:a + n] += y * s ** 1.8 * np.clip((1 - s) / .03, 0, 1) * loud

    def stroke(self, bar, note, loud, late=0.0):
        i, by = self.pots(note)
        self.drums.hit(self.floor, os.path.join(LIB, "Percussion", "Timpani", f"Timpani{i}_Hit_v3_rr{self.rng.integers(1, 3)}_Sum.wav"), self.at(bar) + late * self.beat, loud, -.15, 2 ** (by / 12), 4)

    def gong(self, bar, loud, kind="mf"):
        for p in glob.glob(os.path.join(LIB, "VSCO 1 Percussion", "varMetal", "Gong", "**", f"gong_hit_{kind}.wav"), recursive=True)[:1]:
            self.drums.hit(self.far, p, self.at(bar), loud, -.2, .8, 9)

    def march(self, start, bars, loud, heavy=False):
        self.drums.march(self.floor, bars, self.beat, self.at(start), loud, lambda b: heavy)

    def done(self, wet=.5, secs=3.8, walk=.10):
        steps = boots(self.n / SR - .5, self.beat, self.rng, lambda b: .16 + .22 * np.sin(np.pi * b / (self.bars * 4)))
        mix = wrap(hall(self.room, secs, wet, self.rng, dark=3600), self.n)
        mix += wrap(hall(self.floor * .62, 2.8, .40, self.rng, dark=3200), self.n)
        mix += wrap(hall(self.far, 4.6, .75, self.rng, dark=2600), self.n)
        mix[:, :steps.shape[1]] += np.stack([band(c, 90, 1500) for c in steps]) * walk
        f = np.maximum(np.fft.rfftfreq(self.n, 1 / SR), 1.0)
        db = -1.5 / (1 + (4000 / f) ** 2) - 24.0 / (1 + (f / 27) ** 4)
        return level(np.fft.irfft(np.fft.rfft(mix) * 10 ** (db / 20), self.n))


def men_of(rows):
    """The chords for the choir. Nobody in it sings below A2, so what lies lower goes up an octave."""
    return [[(x if x > 44 else x + 12, d) for x, d in v] for v in parts(rows)]


def swell(lo, hi, bars):
    """Rises to its height a little after the middle."""
    return lambda t: lo + (hi - lo) * np.sin(np.pi * min(1, t / (bars * 4) * 1.02)) ** .8


def elegy():
    """Strings and brass, D minor. The cellos carry it, a single violin is left over."""
    m = notes("""*.62 A4:3 Bb4:.5 A4:.5 | G4:2 Bb4:1 D5:1 | C#5:3 E5:.5 D5:.5 | D5:2 A4:2
        *.76 F5:3 E5:.5 D5:.5 | D5:1.5 Bb4:.5 G4:2 | E5:1 F5:.5 E5:.5 D5:1 Bb4:1 | C#5:2 A4:1.5 -:.5
        *1.0 A5:3 G5:.5 F5:.5 | F5:1.5 G5:.5 A5:2 | G5:2 E5:1 C5:1 | Bb5:2.5 A5:.5 G5:1
        *.9 F5:1 G5:.5 F5:.5 D5:2 | E5:1.5 F5:.5 E5:.5 D5:.5 Bb4:1 | *.75 A4:1 C#5:1 E5:1 C#5:1 | D5:3 -:1""")
    low = ["D2 A2 F3", "G1 G2 D3", "A1 E2 C#3", "D2 A2 D3", "Bb1 F2 D3", "G1 D3 Bb3", "G1 E3 Bb3", "A1 A2 E3",
           "D2 A2 F3", "F1 C3 A3", "C2 G2 C3", "G1 Bb2 G3", "Bb1 F2 D3", "G1 Bb2 G3", "A1 E2 C#3", "D2 A2 F3"]
    high = ["F3 A3 D4", "G3 Bb3 D4", "G3 A3 C#4", "F3 A3 D4", "F3 Bb3 D4", "G3 Bb3 D4", "G3 Bb3 E4", "G3 A3 C#4",
            "A3 D4 F4", "A3 C4 F4", "G3 C4 E4", "Bb3 D4 G4", "Bb3 D4 F4", "G3 Bb3 E4", "G3 A3 E4", "F3 A3 D4"]
    p = Lament(54, 27, 1941)
    d = parts(["D1 D2"] * 2)
    p.hold("bass", d[:1], 0, lambda t: .5)
    p.hold("shiver", d[1:], 0, lambda t: .20 + .03 * t)
    p.march(0, 2, lambda t: .55)
    # the cellos, low; the others hold their breath
    bass = [[(x if x > 29 else x + 12, l) for x, l in parts(low)[0]]]
    p.sing("cellos", m[:8], 2, lambda t: 1.0 + .015 * t, -12)
    p.sing("bassoon", m[4:8], 6, lambda t: .55, -12)
    p.hold("bass", [bass[0][:8]], 2, lambda t: .62)
    p.hold("violas", [v[:8] for v in parts(high)[:2]], 2, lambda t: .20 + .008 * t)
    p.march(2, 8, lambda t: .62)
    # the column passes
    big = swell(.80, 1.0, 8)
    p.roll(10, midi("A2"), .5)
    p.sing("violins", m[8:], 10, lambda t: big(t) * .95)
    p.sing("cellos horns", m[8:], 10, lambda t: big(t) * .95, -12)
    p.hold("bass", [bass[0][8:]], 10, lambda t: big(t) * .9)
    p.hold("trombones", [v[8:] for v in parts(low)[1:]], 10, lambda t: big(t) * .52)
    p.hold("tuba", [bass[0][8:]], 10, lambda t: big(t) * .45)
    p.hold("violas", [v[8:] for v in parts(high)], 10, lambda t: big(t) * .45)
    p.march(10, 8, lambda t: big(t) * 1.1, True)
    for b in range(0, 8):
        p.stroke(10 + b, midi("D2") if b not in (6,) else midi("A2"), .50 if b % 2 == 0 else .3)
    # one of them is left
    p.sing("violin", m[:8], 18, lambda t: .95)
    p.hold("bass", [bass[0][:8]], 18, lambda t: .5)
    p.hold("cellos", [v[:8] for v in parts(low)[1:]], 18, lambda t: .34)
    p.march(18, 8, lambda t: .55)
    p.hold("bass", parts(["D1"]), 26, lambda t: .5)
    p.hold("cellos", parts(["D2 A2"]), 26, lambda t: .34)
    p.march(26, 1, lambda t: .5)
    return p.done()


def lacrimosa():
    """Women without words, C minor; men and brass come in under them."""
    m = notes("""*.6 G4:3.5 -:.5 | C5:2 Eb5:2 | *.7 F5:3 Eb5:.5 D5:.5 | D5:2 B4:1.5 -:.5
        *.8 G5:3 F5:1 | Eb5:2 Bb4:2 | F5:2 Db5:2 | D5:1 C5:.5 B4:2 -:.5
        *1.0 Ab5:3 G5:1 | F5:2 D5:1 F5:1 | *.95 Eb5:2 C5:2 | F5:1 Eb5:1 D5:1 C5:1
        *.8 B4:3.5 -:.5 | C5:4 | *.65 Ab4:2 F4:2 | G4:3 -:1""")
    low = ["C2 G2 Eb3", "Ab1 Eb2 C3", "F1 C3 Ab3", "G1 D3 B3", "C2 G2 Eb3", "Eb2 Bb2 G3", "Db2 Ab2 F3", "G1 D3 B3",
           "Ab1 Eb3 C4", "F1 D3 Ab3", "G1 G2 Eb3", "D2 Ab2 F3", "G1 D3 B3", "C2 G2 Eb3", "F1 Ab2 F3", "C2 G2 Eb3"]
    men = ["C3 G3 Eb4", "C3 Ab3 Eb4", "F2 Ab3 C4", "G2 G3 D4", "C3 G3 Eb4", "Eb3 Bb3 Eb4", "Db3 Ab3 F4", "G2 G3 D4",
           "Ab2 C4 Eb4", "F2 Ab3 D4", "G2 G3 Eb4", "D3 Ab3 F4", "G2 G3 D4", "C3 G3 Eb4", "F2 Ab3 C4", "C3 G3 Eb4"]
    p = Lament(52, 27, 1942)
    bass = [[(x if x > 28 else x + 12, l) for x, l in parts(low)[0]]]
    women = Choir(WOMEN, np.random.default_rng(5), "oau", ("forte", "vibrato", "vibrado", "straight"), -.10, .45, 1.0)
    chor = Choir(MEN, np.random.default_rng(6), "oua", ("forte", "vibrato", "vibrado", "straight"), .05, .75, 1.0)

    def women_sing(bars, start, loud, count, by=0):
        t = 0.0
        for x, d, k in [n for b in bars for n in b]:
            if x is not None:
                women.note(p.room, p.at(start) + t * p.beat - .08, x + by, d * p.beat, loud * k, count, .13 if d < 1 else .2, .4)
            t += d

    p.hold("bass", parts(["C1", "C1"]), 0, lambda t: .5)
    p.hold("shiver", parts(["C2", "C2"]), 0, lambda t: .2 + .02 * t)
    p.march(0, 2, lambda t: .5)
    women_sing(m[:8], 2, 1.75, 3)
    p.hold("bass", [bass[0][:8]], 2, lambda t: .55)
    p.hold("cellos", [v[:8] for v in parts(low)[1:]], 2, lambda t: .34 + .004 * t)
    p.march(2, 8, lambda t: .5)
    women_sing(m[8:], 10, 1.45, 5)
    for v in men_of(men)[:2]:
        chor.hold(p.room, v[8:], p.beat, p.at(10), lambda t: .42, 4)
    p.hold("bass", [bass[0][8:]], 10, lambda t: .7)
    p.hold("cellos", [v[8:] for v in parts(low)[1:]], 10, lambda t: .46)
    p.hold("violas", [men_of(men)[2][8:]], 10, lambda t: .4)
    p.march(10, 8, lambda t: .68)
    for b in (0, 2, 4):
        p.stroke(10 + b, midi("C3"), .28)
    # everybody
    big = swell(.85, 1.0, 8)
    p.roll(18, midi("G2"), .55)
    women_sing(m[8:], 18, 1.6, 7)
    women_sing(m[8:], 18, .55, 4, -12)
    for v in men_of(men):
        chor.hold(p.room, v[8:], p.beat, p.at(18), lambda t: big(t) * .62, 6)
    p.sing("violins", m[8:], 18, lambda t: big(t) * .6)
    p.sing("horns", m[8:], 18, lambda t: big(t) * .6, -12)
    p.hold("bass tuba", [bass[0][8:]], 18, lambda t: big(t) * .7)
    p.hold("trombones", [v[8:] for v in parts(low)[1:]], 18, lambda t: big(t) * .46)
    p.hold("cellos", [v[8:] for v in parts(low)[1:]], 18, lambda t: big(t) * .5)
    p.march(18, 8, lambda t: big(t) * 1.05, True)
    for b in range(8):
        p.stroke(18 + b, midi("G2") if b in (2, 4) else midi("C3"), .5 if b % 2 == 0 else .3)
    p.hold("bass", parts(["C1"]), 26, lambda t: .5)
    p.hold("cellos", parts(["C2 G2"]), 26, lambda t: .3)
    p.march(26, 1, lambda t: .5)
    return p.done(.58, 4.4)


def chorus():
    """A choir of men, a bell and the big drum, E minor. The heaviest one."""
    men = ["E2 B2 E3 G3", "C3 G3 C4 E4", "A2 E3 A3 C4", "B2 F#3 B3 D#4", "E2 B2 G3 E4", "G2 D3 B3 D4", "F#2 D3 A3 D4", "B2 F#3 A3 D#4",
           "C3 G3 C4 E4", "A2 E3 C4 F#4", "B2 G3 B3 E4", "F#2 C3 A3 E4", "B2 F#3 A3 D#4", "E2 B2 G3 E4"]
    bass = parts(["E1", "C2", "A1", "B1", "E1", "G1", "F#1", "B1", "C2", "A1", "B1", "F#1", "B1", "E1"])
    m = notes("""*.7 E5:4 | D5:2 B4:2 | *.85 A5:2.5 G5:.5 F#5:1 | F#5:2 D#5:2
        *1.0 G5:3 F#5:.5 E5:.5 | E5:2 C5:2 | *.95 B4:1 E5:1 G5:2 | F#5:1.5 E5:.5 C5:2 | *.8 B4:2 D#5:2 | E5:3 -:1""")
    p = Lament(50, 27, 1943)
    hum = Choir(MEN, np.random.default_rng(7), "uo", ("forte", "straight", "vibrato", "vibrado", "messa"), 0, .85, 1.0)
    chor = Choir(MEN, np.random.default_rng(8), "ao", ("forte", "vibrato", "vibrado", "straight"), 0, .85, 1.0)
    p.toll(0, midi("E3"), .5)
    p.hold("bass", parts(["E1", "E1"]), 0, lambda t: .5)
    p.march(0, 2, lambda t: .6)
    for v in men_of(men):
        hum.hold(p.room, v[:4], p.beat, p.at(2), lambda t: .62 + .01 * t, 5)
        chor.hold(p.room, v[4:], p.beat, p.at(6), lambda t: .72 + .006 * t, 6)
    p.toll(2, midi("E3"), .4)
    p.toll(6, midi("E3"), .55)
    p.toll(11, midi("E3"), .5)
    p.hold("bass", bass, 2, lambda t: .55 + .003 * t)
    p.sing("cellos", m, 6, lambda t: .8, -12)
    p.march(2, 4, lambda t: .62)
    p.march(6, 10, lambda t: .75)
    big = swell(.85, 1.0, 10)
    p.roll(16, midi("B2"), .6)
    p.gong(16, .4)
    for v in men_of(men):
        chor.hold(p.room, v[4:], p.beat, p.at(16), lambda t: big(t) * .95, 9)
    p.sing("horns cellos", m, 16, lambda t: big(t) * .9, -12)
    p.sing("violins", m, 16, lambda t: big(t) * .55)
    p.hold("bass tuba", [bass[0][4:]], 16, lambda t: big(t) * .75)
    p.hold("trombones", [v[4:] for v in men_of(men)[1:3]], 16, lambda t: big(t) * .5)
    p.march(16, 10, lambda t: big(t) * 1.15, True)
    for b in range(10):
        p.stroke(16 + b, midi("B2") if b in (3, 6, 8) else midi("E2"), .5 if b % 2 == 0 else .32)
    p.toll(16, midi("E3"), .7)
    p.toll(20, midi("E3"), .6)
    p.toll(25, midi("E3"), .6)
    p.hold("bass", parts(["E1"]), 26, lambda t: .5)
    p.march(26, 1, lambda t: .55)
    return p.done(.6, 4.6)


base.JOBS.clear()
base.JOBS.update({k: (f"music/menu_{k}", f, []) for k, f in [("elegy", elegy), ("lacrimosa", lacrimosa), ("chorus", chorus)]})

if __name__ == "__main__":
    with ProcessPoolExecutor(max_workers=3) as ex:
        for r in ex.map(base.run, sys.argv[1:] or list(base.JOBS)):
            print(r, flush=True)
