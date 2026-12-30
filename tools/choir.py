"""A choir of recorded singers.

    python tools/choir.py        finds the held notes in raw/vocalset and writes raw/vocalset/notes.json

The voices are VocalSet 1.2 (Wilkins, Seetharaman, Wahl and Pardo, 2018, CC BY 4.0,
https://doi.org/10.5281/zenodo.1442513): twenty singers, each recorded alone. Every man of our choir is one
of them holding a note he really sang, moved a little to the note that is wanted. raw/ stays out of Git.
"""
import glob
import json
import os
import re
from concurrent.futures import ProcessPoolExecutor

import numpy as np

from compose_songs import SR, wav

LIB = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "raw", "vocalset")
HOP, WIN = 882, 2646


def pitch(x):
    """MIDI pitch and strength every 20 ms, 0 where nobody sings."""
    n = max(0, (len(x) - WIN) // HOP)
    f = np.stack([x[i * HOP:i * HOP + WIN] for i in range(n)]) * np.hanning(WIN)
    s = np.fft.rfft(f, 8192)
    ac = np.fft.irfft(np.abs(s) ** 2, 8192)[:, :WIN]
    w = np.fft.irfft(np.abs(np.fft.rfft(np.hanning(WIN), 8192)) ** 2, 8192)[:WIN]
    ac = ac / (ac[:, :1] + 1e-12) / np.maximum(w / w[0], .05)
    lo, hi = SR // 1100, SR // 62
    out = np.zeros(n)
    for i, a in enumerate(ac):
        top = a[lo:hi].max()
        if top < .6:
            continue
        near = np.flatnonzero((a[lo:hi] > .92 * top) & (a[lo:hi] >= a[lo - 1:hi - 1]) & (a[lo:hi] >= a[lo + 1:hi + 1]))
        if len(near):
            k = near[0] + lo
            d = a[k - 1] - 2 * a[k] + a[k + 1]
            out[i] = 69 + 12 * np.log2(SR / (k + (.5 * (a[k - 1] - a[k + 1]) / d if d else 0)) / 440)
    return out, np.sqrt((f ** 2).mean(axis=1))


def held(path):
    """The stretches of one recording where a single note is held: [start s, length s, midi, vibrato, loudness]."""
    x = wav(path)
    p, e = pitch(x.mean(axis=0))
    e = e / (np.percentile(e, 95) + 1e-9)
    out, i = [], 0
    while i < len(p):
        if not p[i] or e[i] < .12:
            i += 1
            continue
        j, mid = i + 1, p[i]
        while j < len(p) and p[j] and e[j] > .1 and abs(p[j] - mid) < 1.0:
            mid = np.median(p[max(i, j - 25):j + 1])
            j += 1
        if j - i > 45:
            q = p[i + 8:j - 8]
            out.append([i * HOP / SR, (j - i) * HOP / SR, float(np.median(q)), float(q.std()), float(np.sqrt((x[:, i * HOP:j * HOP] ** 2).mean()))])
        i = j
    return os.path.basename(path), out


class Choir:
    """who: the singers' names ('m1', 'f3' ...); how many of them stand on each note; vowels in order of taste."""
    notes = None

    def __init__(self, who, rng, vowels="a", ways=("forte", "vibrato", "straight"), place=0.0, spread=.6, strength=1.0):
        if Choir.notes is None:
            Choir.notes = json.load(open(os.path.join(LIB, "notes.json")))
        self.rng, self.place, self.spread, self.strength = rng, place, spread, strength
        self.men = {}
        for name, found in Choir.notes.items():
            m = re.match(r"([fm]\d+)_ ?.*_([a-z])\.wav$", name)
            if m[1] in who and m[2] in vowels and any(w in name for w in ways):
                for t, long, midi, shake, loud in found:
                    if long > 1.3 and shake < .8:
                        self.men.setdefault(m[1], []).append((name, t, long, midi, loud, vowels.index(m[2])))
        self.seat = {m: self.rng.uniform(-1, 1) for m in sorted(self.men)}

    def best(self, man, midi, dur):
        """A note he sang near this one, long enough if there is one."""
        return min(self.men[man], key=lambda n: abs(n[3] - midi) * 1.0 + max(0, min(dur, 5) - n[2]) * .5 + n[5] * 1.5)

    def note(self, out, t, midi, dur, loud, count=5, attack=.16, release=.45):
        far = sorted(self.men, key=lambda m: abs(self.best(m, midi, dur)[3] - midi) + self.rng.uniform(0, 1.2))
        for k in range(count):
            man = far[k % min(len(far), count)]
            self.voice(out, man, t + self.rng.normal(0, .025), midi + self.rng.normal(0, .05), dur, loud / count ** .6, attack, release)

    def voice(self, out, man, t, midi, dur, loud, attack, release):
        name, at, long, own, _, _ = self.best(man, midi, dur)
        x = wav(os.path.join(LIB, name), trim=False)
        ratio = 2 ** ((midi - own) / 12)
        skip = .12 + self.rng.uniform(0, .10)
        have = (long - skip - .10) / ratio
        while dur + release > have:  # he takes a breath while the others hold on
            part = have - .45
            if dur - part < .4:
                part = dur * .55
            self.one(out, x, at + skip, ratio, t, part, loud, attack, .45)
            t, dur, attack = t + part - .05, dur - part + .05, .35
            if part <= .1:
                break
        self.one(out, x, at + skip, ratio, t, dur, loud, attack, release, man)

    def one(self, out, x, at, ratio, t, dur, gain, attack, release, man=None):
        n = int((dur + release) * SR)
        i = at * SR + np.arange(n) * ratio
        i = i[i < x.shape[1] - 1]
        a = max(0, int(t * SR))
        n = min(len(i), out.shape[1] - a)
        if n <= 0:
            return
        s = np.arange(n) / SR
        env = np.sin(np.pi / 2 * np.clip(s / attack, 0, 1)) ** 2 * np.sin(np.pi / 2 * np.clip((dur + release - s) / release, 0, 1)) ** 2
        k = i[:n].astype(int)
        y = x[0, k] + (x[0, k + 1] - x[0, k]) * (i[:n] - k)
        y /= np.sqrt((y ** 2).mean()) + 1e-6  # as loud as the others, whatever part of his note this is
        p = np.clip(self.place + self.spread * self.seat.get(man, 0.0), -1, 1)
        for c, g in enumerate((np.cos((p + 1) * np.pi / 4), np.sin((p + 1) * np.pi / 4))):
            out[c, a:a + n] += y * env * g * gain * self.strength * .1

    def hold(self, out, notes, beat, start, loud, count=5, attack=.22, early=.10):
        """[(midi or None, beats)]: the same note twice running is held."""
        t, i = 0.0, 0
        while i < len(notes):
            m, d = notes[i][:2]
            while i + 1 < len(notes) and notes[i + 1][0] == m and d < 8:
                i += 1
                d += notes[i][1]
            if m is not None:
                self.note(out, start + t * beat - early, m, d * beat, loud(t + d / 2), count, attack)
            t += d
            i += 1


if __name__ == "__main__":
    with ProcessPoolExecutor(max_workers=6) as ex:
        found = dict(ex.map(held, sorted(glob.glob(os.path.join(LIB, "*.wav"))), chunksize=8))
    json.dump(found, open(os.path.join(LIB, "notes.json"), "w"))
    who = {}
    for name, got in found.items():
        who.setdefault(name.split("_")[0], []).extend(n[2] for n in got if n[1] > 1.3)
    for m, p in sorted(who.items()):
        print(m, len(p), "notes", " ".join(str(k) for k in sorted({round(v) for v in p})))
