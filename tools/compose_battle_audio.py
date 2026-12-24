"""Synthesises every sound of the battle: weather, birds and farm animals, the soldiers' cloth and
kit, boots on each ground, and each gun near, at mid range and far off. Nothing is recorded.

    python tools/compose_battle_audio.py              all of it, into assets/audio
    python tools/compose_battle_audio.py bird shot    only the names that begin so

Needs numpy and ffmpeg. Files end in _01, _02...: the game (SoundBank) picks one and never the same
twice running. Beds are periodic, so they loop without a seam, and no two have the same length:
together they do not repeat for hours. When each is heard is in scripts/audio/ambience_controller.gd.
"""
import os, subprocess, sys, tempfile, wave
from concurrent.futures import ProcessPoolExecutor
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
PI2 = 2 * np.pi


def T(n): return np.arange(n) / SR
def N(s): return int(s * SR)


def band(x, lo, hi, soft=.25):
    """Circular band-pass with soft shoulders: periodic noise stays periodic."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = 1 / (1 + (lo / np.maximum(f, 1e-3)) ** (2 / soft)) if lo > 0 else np.ones_like(f)
    return np.fft.irfft(np.fft.rfft(x) * np.sqrt(g / (1 + (f / hi) ** (2 / soft))), len(x))


def noise(n, lo, hi, rng):
    y = band(rng.normal(size=n), lo, hi)
    return y / y.std()


def padded(x, lo, hi):
    return band(np.concatenate([x, np.zeros(N(.1))]), lo, hi)[:len(x)]


def drift(n, cycles, rng):
    """A slow random curve, about 0..1, that ends where it began."""
    k = np.arange(1, max(2, int(cycles)) + 1)
    u = np.arange(0, n, 256) / n
    y = sum(rng.normal() * np.sin(PI2 * (j * u + rng.random())) for j in k)
    y = (y - y.min()) / (np.ptp(y) + 1e-9)
    return np.interp(np.arange(n), np.append(np.arange(0, n, 256), n), np.append(y, y[0]))


def env(n, a, d, p=1.0):
    t = T(n)
    return np.clip(t / a, 0, 1) * np.exp(-(t / d) ** p)


def hump(n, a=1.0): return np.sin(np.pi * np.linspace(0, 1, n) ** a)


def put(x, at, y, g=1.0):
    a = N(at)
    if 0 <= a < len(x):
        m = min(len(y), len(x) - a)
        x[a:a + m] += y[:m] * g


def modes(n, fs, ds, rng):
    """Something struck: a few unrelated partials, each dying at its own pace."""
    t = T(n)
    return sum(np.sin(PI2 * f * t + rng.uniform(0, 6)) * np.exp(-t / d) * rng.uniform(.5, 1) for f, d in zip(fs, ds))


def room(x, secs, wet, rng, dark=2500, pre=.02):
    """Open-air tail: noise that dies and darkens, laid under the sound."""
    m = N(secs)
    ir = sum(noise(m, lo, hi, rng) * np.exp(-T(m) / (secs * d)) * g for lo, hi, d, g in [(80, dark * .4, .30, 1), (dark * .4, dark, .18, .6), (dark, dark * 3, .08, .3)])
    n = len(x) + m + N(pre)
    w = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(np.concatenate([np.zeros(N(pre)), ir]), n), n)
    out = np.concatenate([x, np.zeros(n - len(x))])
    return out + w / (np.abs(w).max() + 1e-9) * np.abs(x).max() * wet


def tail_fade(x, s=.05):
    m = min(len(x), N(s))
    x = x.copy()
    x[-m:] *= np.linspace(1, 0, m)
    return x


# ---------------------------------------------------------------- weather and ground: loops, stereo

def two(fn, rng):  # the same gusts in both ears, different air
    return np.stack([fn(np.random.default_rng(rng.integers(1 << 30))) for _ in range(2)])


def bed_wind(rng, secs, heavy):
    n = N(secs)
    g1, g2, g3 = drift(n, secs / 7, rng), drift(n, secs / 4, rng), drift(n, secs / 2.5, rng)
    w1, w2 = drift(n, secs / 5, rng), drift(n, secs / 3, rng)

    def ear(r):
        x = noise(n, 45, 190, r) * (.35 + .65 * g1) + noise(n, 180, 480, r) * .55 * (.15 + .85 * g2 ** 1.5)
        # The moan slides between two bands as the gust rises.
        x += noise(n, 420, 760, r) * .22 * w1 * g2 ** 2 + noise(n, 760, 1500, r) * .13 * w2 * g3 ** 2
        return x + noise(n, 1500, 5000, r) * (.05 if heavy else .025) * g3 ** 2
    return two(ear, rng)


def bed_leaves(rng, secs, lo, hi, grain):
    """Grass, wheat or a treetop: thousands of small brushes, thick in the gusts, near silent between."""
    n = N(secs)
    g = drift(n, secs / 4.5, rng) ** 1.6 * (.5 + .5 * drift(n, secs / 1.5, rng))

    def ear(r):
        flut = np.clip(noise(n, 4, grain, r) * .5 + .6, 0, None)
        return noise(n, lo, hi, r) * flut * (.08 + g) + noise(n, lo * .35, lo, r) * .3 * g
    return two(ear, rng)


def bubble(f, d, rise):
    n = N(d * 6)
    t = T(n)
    return np.sin(PI2 * (f * t + f * rise * t * t / d / 2)) * np.exp(-t / d) * np.clip(t / .0015, 0, 1)


def bed_drops(rng, secs, per_s, fr, dr, base, g_base):
    """Water: bubbles closing one after another over a soft rush."""
    n = N(secs)

    def ear(r):
        x = np.zeros(n)
        for _ in range(int(per_s * secs)):
            b = bubble(np.exp(r.uniform(*np.log(fr))), r.uniform(*dr), r.uniform(.05, .5)) * r.pareto(2.2) * .4
            a = r.integers(0, n)
            i = (a + np.arange(len(b))) % n
            x[i] += np.clip(b, -3, 3)
        x = band(x, 200, 9000)
        return x / x.std() * (.7 + .3 * drift(n, secs / 3, r)) + noise(n, *base, r) * g_base * (.7 + .3 * drift(n, secs / 5, r))
    return two(ear, rng)


def bed_rain(rng, secs, heavy):
    n = N(secs)
    x = bed_drops(rng, secs, 420 if heavy else 170, (900, 5200), (.0015, .006), (900, 9000), 1.1 if heavy else .7)
    return x + two(lambda r: noise(n, 150, 700, r) * (.35 if heavy else .15) * (.6 + .4 * drift(n, 6, r)), rng)


def bed_fire(rng, secs):
    n = N(secs)

    def ear(r):
        x = noise(n, 50, 260, r) * .5 * (.5 + .5 * drift(n, secs * 1.5, r)) + noise(n, 300, 1800, r) * .12 * (.3 + .7 * drift(n, secs * 3, r))
        for _ in range(int(secs * 11)):
            m = N(r.uniform(.004, .03))
            c = noise(m, r.uniform(700, 1800), r.uniform(3000, 9000), r) * np.exp(-T(m) / r.uniform(.001, .006))
            x[(r.integers(0, n) + np.arange(m)) % n] += c * min(4, r.pareto(1.6) * .5)
        return x
    return two(ear, rng)


def bed_front(rng, secs):
    """The front over the horizon: a mutter that swells, guns too far off to be counted."""
    n = N(secs)
    x = np.zeros(n)
    for _ in range(int(secs * .9)):
        m = N(rng.uniform(1.2, 3))
        y = noise(m, 28, rng.uniform(70, 170), rng) * env(m, rng.uniform(.03, .15), rng.uniform(.3, .9))
        x[(rng.integers(0, n) + np.arange(m)) % n] += y * rng.uniform(.15, 1)
    return two(lambda r: x + noise(n, 28, 90, r) * .2 * (.3 + .7 * drift(n, 5, r)), rng)


# ---------------------------------------------------------------- birds and beasts

def note(f0, f1, d, bend=0.0, warble=0.0, rate=40.0, harm=.12, a=.5):
    n = max(8, N(d))
    u = np.linspace(0, 1, n)
    f = f0 * (f1 / f0) ** u * (1 + bend * np.sin(np.pi * u)) * (1 + warble * np.sin(PI2 * rate * u * d))
    ph = PI2 * np.cumsum(f) / SR
    return (np.sin(ph) + harm * np.sin(2 * ph) + harm * .3 * np.sin(3 * ph)) * hump(n, a) ** 1.2


def song(rng, kind):
    x = np.zeros(N(22))
    t = 0.0
    R = rng.uniform
    if kind == "skylark":  # hangs over the field and does not stop for breath
        end = R(9, 17)
        while t < end:
            f, d, w = R(2200, 5600), R(.035, .10), R(0, .12)
            up, gap, g = R(.7, 1.4), R(.008, .04), R(.5, 1)
            for _ in range(rng.integers(2, 9)):
                y = note(f, f * up, d, R(-.1, .1), w, R(50, 90), .05)
                put(x, t, y, g * min(1, t + .3) * min(1, (end - t) / 2 + .2))
                t += d + gap
    elif kind == "sparrow":
        for _ in range(rng.integers(3, 9)):
            f = R(2900, 4300)
            put(x, t, note(f, f * R(.75, 1.15), R(.05, .11), R(.15, .4), R(0, .05), 120, .3), R(.5, 1))
            t += R(.16, .55)
    elif kind == "finch":  # quickens, falls, and ends with a flourish
        f, d = R(4300, 5200), .16
        for i in range(rng.integers(9, 14)):
            put(x, t, note(f, f * .72, d * .7, .05, 0, 40, .1, .35), .5 + i * .04)
            t += d
            f *= .945
            d *= .93
        for _ in range(3):
            put(x, t, note(R(2400, 3000), R(3800, 4800), .07, -.1), 1)
            t += .085
    elif kind == "tit":
        a, b, k = R(3900, 4600), R(3000, 3500), rng.integers(4, 9)
        for _ in range(k):
            put(x, t, note(a, a * .98, .10, .02), .9)
            put(x, t + .15, note(b, b * 1.01, .12, .02), 1)
            t += .33
    elif kind == "swallow":
        for _ in range(rng.integers(10, 26)):
            f = R(2600, 5200)
            put(x, t, note(f, f * R(.7, 1.4), R(.02, .07), R(-.2, .3), .05, 110, .2), R(.3, 1))
            t += R(.03, .11)
        if rng.random() < .5:
            put(x, t, note(3300, 3000, .4, 0, .16, 34, .4), .7)
            t += .4
    elif kind == "nightingale":
        for _ in range(rng.integers(2, 4)):
            f, d, k = R(1500, 3300), R(.05, .2), rng.integers(5, 14)
            up = R(.6, 1.5)
            for i in range(k):
                put(x, t, note(f, f * up, d, R(-.05, .05), 0, 40, .07), .25 + .75 * i / k)
                t += d * 1.25
            t += R(.25, .9)
    elif kind == "cuckoo":
        f = R(620, 700)
        for i in range(rng.integers(4, 10)):
            put(x, t, note(f, f * .97, .13, 0, 0, 1, .06, .6))
            put(x, t + .27, note(f * .82, f * .79, .24, 0, 0, 1, .06, .6))
            t += R(1.15, 1.25)
    elif kind == "owl":
        f = R(330, 400)
        for d, gap, g in [(.55, .9, .8), (.10, .16, .5), (.10, .16, .6), (.95, .5, 1)]:
            put(x, t, note(f, f * .95, d, .04, .012, 13, .04, .7), g)
            t += d + gap * R(.85, 1.15)
    elif kind == "woodpecker":
        t, step, k = .01, R(.042, .055), rng.integers(11, 20)
        body = [R(850, 1300), R(1700, 2400), R(3000, 3900)]
        for i in range(k):
            m = N(.09)
            put(x, t, modes(m, body, [.018, .010, .006], rng) + noise(m, 500, 5000, rng) * np.exp(-T(m) / .002), .4 + .6 * np.sin(np.pi * (i + 1) / (k + 1)))
            t += step
            step *= .985
    x = x[:N(t + .5)]
    return tail_fade(room(x, {"woodpecker": 1.4, "cuckoo": 1.8, "owl": 2.2, "nightingale": 1.2}.get(kind, .8), .3, rng, 4500))


def voice(f0, amp, forms, rough, rng, tilt=.9):
    """A throat: harmonics of the pitch curve through moving resonances."""
    ph = PI2 * np.cumsum(f0 * (1 + rough * noise(len(f0), 20, 160, rng))) / SR
    x = np.zeros(len(f0))
    for h in range(1, 40):
        f = f0 * h
        if f.min() > 9000:
            break
        x += np.sin(ph * h) * h ** -tilt * (.02 + sum(g / (1 + ((f - c) / w) ** 2) for c, w, g in forms))
    return x * amp


def curve(pts, n): return np.interp(np.linspace(0, 1, n), *zip(*pts))


def beast(rng, kind):
    x = np.zeros(N(12))
    t = 0.0
    R = rng.uniform
    if kind == "crow":
        f = R(420, 560)
        for _ in range(rng.integers(2, 6)):
            n = N(R(.22, .42))
            y = voice(f * curve([(0, .85), (.2, 1.05), (1, .8)], n), hump(n, .5) ** .7, [(1150, 260, 1), (1800, 350, .8), (3100, 600, .4)], .10, rng, .3)
            put(x, t, y / np.abs(y).max() + noise(n, 900, 4500, rng) * .12 * hump(n), R(.6, 1))
            t += n / SR + R(.18, .6)
        wet, secs = .35, 1.4
    elif kind == "rooster":
        f = R(480, 560)
        for d, pts, g in [(.17, [(0, .9), (1, 1.15)], .6), (.14, [(0, 1.1), (1, 1.3)], .7), (.30, [(0, 1.3), (.5, 1.6), (1, 1.5)], .9), (R(.8, 1.2), [(0, 1.45), (.15, 1.75), (.6, 1.5), (1, .85)], 1)]:
            n = N(d)
            y = voice(f * curve(pts, n), hump(n, .45) ** .6, [(1100, 300, 1), (2200, 500, .8), (3600, 700, .35)], .025, rng, .5)
            put(x, t, y / np.abs(y).max(), g)
            t += d + .03
        wet, secs = .3, 1.3
    elif kind == "hen":
        for _ in range(rng.integers(4, 12)):
            n = N(R(.05, .11))
            y = voice(R(330, 520) * curve([(0, 1.2), (1, .8)], n), hump(n, .5), [(900, 250, 1), (2100, 500, .6)], .05, rng, .5)
            put(x, t, y / np.abs(y).max(), R(.3, .8))
            t += R(.12, .5)
        if rng.random() < .5:
            n = N(.45)
            y = voice(R(480, 600) * curve([(0, .9), (.4, 1.5), (1, 1.1)], n), hump(n, .8), [(1200, 300, 1), (2500, 500, .7)], .05, rng, .5)
            put(x, t, y / np.abs(y).max())
            t += .5
        wet, secs = .12, .5
    elif kind == "dog":
        f = R(230, 420)
        for _ in range(rng.integers(2, 8)):
            n = N(R(.13, .22))
            y = voice(f * curve([(0, .8), (.15, 1.5), (1, .75)], n), env(n, .008, .07, 1.4), [(650, 200, 1), (1400, 300, .8), (2700, 600, .3)], .06, rng, .5)
            put(x, t, y / np.abs(y).max() + noise(n, 500, 3500, rng) * .10 * env(n, .005, .05), R(.7, 1))
            t += n / SR + (R(.10, .25) if rng.random() < .6 else R(.4, .9))
        wet, secs = .45, 1.6
    elif kind == "cow":
        n = N(R(1.5, 2.6))
        open_ = curve([(0, .1), (.35, 1), (.85, .9), (1, .2)], n)
        f = R(105, 140) * curve([(0, .8), (.3, 1.1), (.7, 1.15), (1, .75)], n)
        y = voice(f, hump(n, .7) ** .6, [(260, 90, 1), (620, 140, .7), (1250, 300, .3)], .012, rng, .6) * (.4 + .6 * open_)
        put(x, 0, y / np.abs(y).max())
        t = n / SR
        wet, secs = .4, 1.8
    elif kind == "wings":  # a flock put up by the first shot
        t = R(2.2, 3.2)
        for _ in range(rng.integers(9, 18)):
            a, rate, g = R(0, .5), R(7, 12), R(.3, 1)
            while a < t:
                m = N(R(.03, .06))
                put(x, a, noise(m, 250, R(1500, 4000), rng) * hump(m, .5), g * np.exp(-a / 1.1))
                a += 1 / rate * R(.9, 1.1)
        wet, secs = .15, .6
    elif kind == "fly":  # one bee crossing the yard
        n = N(R(2, 3.5))
        u = np.linspace(-1, 1, n)
        f = R(165, 235) * (1 - .05 * np.tanh(u * 4)) * (1 + .03 * drift(n, 9, rng))
        y = voice(f, np.exp(-(u * 2.4) ** 2), [(500, 400, 1), (1800, 900, .5)], .01, rng, .6)
        put(x, 0, y / np.abs(y).max())
        t = n / SR
        wet, secs = .02, .3
    return tail_fade(room(x[:N(t + .1)], secs, wet, rng, 2600))


def thing(rng, kind):
    R = rng.uniform
    if kind == "creak":  # a trunk leaning, a door on its hinge: sticks and slips
        n = N(R(.7, 1.9))
        rate = curve([(0, R(30, 60)), (.5, R(70, 150)), (1, R(25, 60))], n) * (1 + .2 * drift(n, 7, rng))
        ph = np.cumsum(rate) / SR
        tick = np.diff(np.floor(ph), prepend=0) * rng.uniform(.4, 1, n)
        k = N(.03)
        fs = [R(280, 480), R(700, 1100), R(1500, 2400)]
        x = np.convolve(tick, modes(k, fs, [.008, .005, .003], rng))[:n] * hump(n, R(.6, 1.4))
        return tail_fade(room(x, .9, .25, rng, 2200))
    if kind == "shutter":
        x = np.zeros(N(1.6))
        t = 0.0
        for g in [1, R(.3, .6), R(.1, .3)][:rng.integers(1, 4)]:
            m = N(.25)
            put(x, t, modes(m, [R(130, 190), R(330, 480), R(800, 1200)], [.04, .02, .01], rng) + noise(m, 200, 3000, rng) * .5 * np.exp(-T(m) / .008), g)
            t += R(.18, .4)
        return tail_fade(room(x, .8, .25, rng, 1800))
    if kind == "gust":  # one long breath over the field
        n = N(R(4.5, 7.5))
        e = hump(n, R(.6, 1.2)) ** 1.6
        x = noise(n, 90, 420, rng) * e + noise(n, 450, 1100, rng) * .3 * e ** 2 + noise(n, 1800, 7000, rng) * .28 * e ** 2.5 * np.clip(noise(n, 5, 28, rng) * .4 + .7, 0, None)
        return x
    if kind == "thunder":
        n = N(R(6, 9))
        x = noise(n, 24, 130, rng) * env(n, R(.05, .7), 2.2)
        for _ in range(rng.integers(4, 10)):
            m = N(R(.6, 2))
            put(x, R(0, 3), noise(m, 28, R(120, 420), rng) * env(m, R(.02, .1), R(.2, .6)), R(.4, 1.6))
        return tail_fade(x, 1.5)
    if kind == "plane":  # high up, two engines not quite in step
        n = N(R(18, 25))
        u = np.linspace(-1, 1, n)
        f = R(78, 105) * (1 - .035 * np.tanh(u * 2.5))
        a = np.exp(-(u * 1.7) ** 2)
        x = sum(voice(f * k, a, [(110, 80, 1), (260, 120, .5), (480, 200, .2)], .004, rng, .8) for k in (1, R(1.008, 1.02)))
        x = x / np.abs(x).max() + noise(n, 80, 600, rng) * .06 * a
        return padded(x * (.75 + .25 * drift(n, 16, rng)), 50, 750)
    if kind == "drip":
        x = np.zeros(N(1.2))
        for _ in range(rng.integers(1, 5)):
            put(x, R(0, .8), bubble(R(700, 2100), R(.008, .025), R(.1, .5)), R(.4, 1))
        return tail_fade(room(x, .4, .15, rng, 4000))


# ---------------------------------------------------------------- the soldier: cloth, kit, boots

def foley(rng, kind):
    R = rng.uniform
    if kind == "cloth":  # wool against wool, one arm or thigh past the other
        n = N(R(.16, .38))
        x = noise(n, R(350, 700), R(2600, 5200), rng) * np.clip(noise(n, 18, 110, rng) * .5 + .7, 0, None) * hump(n, R(.5, 1.3)) ** 1.5
        if rng.random() < .5:
            m = N(R(.05, .12))
            put(x, R(.05, .12), noise(m, 700, 6500, rng) * hump(m), .8)
        return x
    if kind in ("kit_de", "kit_su"):
        # German: the fluted gas-mask tin and the bottle knock on the belt. Soviet: canvas, wood, a mess tin.
        x = np.zeros(N(.42))
        for i in range(rng.integers(1, 4)):
            m = N(.13)
            if kind == "kit_de":
                y = modes(m, [R(620, 900), R(1500, 2100), R(2900, 4200), R(5000, 6800)], [.020, .013, .009, .005], rng) * .6 + noise(m, 300, 2500, rng) * .35 * np.exp(-T(m) / .006)
            else:
                y = modes(m, [R(240, 400), R(800, 1200), R(2200, 3100)], [.016, .008, .006], rng) * .5 + noise(m, 250, 1800, rng) * .5 * np.exp(-T(m) / .010)
            put(x, .01 + i * R(.05, .11), y, R(.4, 1))
        n = len(x)
        x += noise(n, 300, 1600, rng) * .04 * hump(n, .5)
        return tail_fade(x)
    if kind == "strap":  # leather under load
        n = N(R(.12, .3))
        tick = (rng.random(n) < curve([(0, 60), (.4, 260), (1, 40)], n) / SR) * rng.uniform(.3, 1, n)
        return np.convolve(tick, modes(N(.02), [R(500, 800), R(1300, 1900), R(2600, 3400)], [.004, .003, .002], rng))[:n] + noise(n, 300, 1200, rng) * .02 * hump(n)
    if kind.startswith("step_"):
        g = kind[5:]
        n = N(.36)
        x = np.zeros(n)
        for at, k in [(0, 1.0), (R(.05, .09), R(.4, .7))]:  # heel, then the sole
            m = N(.2)
            thud = np.sin(PI2 * (R(62, 85) + 45 * np.exp(-T(m) / .01)) * T(m)) * env(m, .002, .028)
            if g == "grass":
                y = thud * .8 + noise(m, 900, 6500, rng) * .30 * env(m, .012, .045) * np.clip(noise(m, 30, 160, rng) * .5 + .7, 0, None)
            elif g == "dirt":
                y = thud + noise(m, 250, 2400, rng) * .30 * env(m, .002, .022)
                for _ in range(rng.integers(3, 9)):
                    c = N(.012)
                    put(y, R(.005, .07), noise(c, 1500, 7000, rng) * np.exp(-T(c) / .002), R(.05, .2))
            elif g == "wood":
                y = thud * .8 + modes(m, [R(95, 130), R(210, 300), R(480, 640)], [.05, .035, .015], rng) * .8 * env(m, .001, .06) + noise(m, 400, 3000, rng) * .15 * env(m, .001, .006)
            elif g == "stone":
                y = thud * .5 + noise(m, 900, 6000, rng) * .35 * env(m, .0008, .008) + modes(m, [R(1700, 2600), R(3300, 4300)], [.006, .004], rng) * .25
                for _ in range(rng.integers(2, 6)):
                    c = N(.01)
                    put(y, R(.01, .09), noise(c, 2000, 8000, rng) * np.exp(-T(c) / .0015), R(.1, .3))
            elif g == "mud":
                y = thud * .6 + noise(m, 180, 1300, rng) * .4 * env(m, .012, .05)
                for _ in range(rng.integers(3, 8)):
                    put(y, R(.02, .13), bubble(R(260, 900), R(.006, .018), R(.2, .7)), R(.15, .5))
            else:  # water
                y = thud * .3 + noise(m, 500, 5500, rng) * .4 * env(m, .006, .055)
                for _ in range(rng.integers(8, 18)):
                    put(y, R(0, .16), bubble(R(500, 2600), R(.004, .014), R(.1, .5)), R(.1, .45))
            put(x, at, y, k * R(.85, 1.1))
        return tail_fade(x)
    if kind == "crawl":  # a body dragged through the grass
        n = N(R(.45, .8))
        x = noise(n, 500, 4800, rng) * np.clip(noise(n, 14, 90, rng) * .5 + .6, 0, None) * hump(n, R(.6, 1.2)) + noise(n, 70, 260, rng) * .5 * hump(n) ** 2
        return x
    if kind == "bodyfall":
        x = np.zeros(N(.9))
        for at, g in [(0, .6), (R(.09, .18), 1), (R(.25, .38), .35)]:
            m = N(.35)
            put(x, at, np.sin(PI2 * (R(46, 62) + 40 * np.exp(-T(m) / .02)) * T(m)) * env(m, .004, .07) + noise(m, 120, 1500, rng) * .35 * env(m, .004, .05), g)
        for at in (.12, .3):
            put(x, at, foley(rng, rng.choice(["kit_de", "kit_su", "cloth"])), .16)
        return tail_fade(x)
    if kind == "gunfall":
        x = np.zeros(N(.7))
        for at, g in [(0, 1), (R(.1, .18), .5), (R(.24, .34), .25)]:
            m = N(.2)
            put(x, at, modes(m, [R(190, 260), R(900, 1300), R(2300, 3300)], [.025, .014, .012], rng) * .6 + noise(m, 150, 2500, rng) * .4 * np.exp(-T(m) / .01), g)
        return tail_fade(x)
    if kind == "dig":  # the blade goes in, the earth lands
        x = np.zeros(N(.95))
        m = N(.2)
        put(x, 0, noise(m, 700, 6000, rng) * env(m, .02, .05) + modes(m, [R(1900, 2600), R(3700, 4600)], [.03, .02], rng) * .10)
        for _ in range(26):
            c = N(.03)
            put(x, R(.5, .8), noise(c, 150, 2200, rng) * np.exp(-T(c) / .006), R(.1, .4))
        return tail_fade(x)
    # Metal worked by hand: (when, how hard, how low, scrape before it)
    seq = {"bolt": [(0, .7, 1, 0), (R(.10, .15), 1, .8, .05), (R(.34, .42), .9, .8, .05), (R(.50, .58), .8, 1.1, 0)],
           "clip": [(0, .4, 1.4, 0), (R(.16, .24), .7, 1.2, .09), (R(.34, .42), .9, 1, 0)],
           "mag": [(0, .7, .8, 0), (R(.10, .16), .4, 1.1, .05), (R(.45, .6), 1, .7, .03)],
           "belt": [(R(0, .03), .4, 1.3, 0), (.09, .4, 1.4, 0), (.19, .5, 1.2, 0), (.31, .4, 1.3, 0), (R(.45, .52), 1, .6, .04)],
           "handle": [(0, .5, .9, 0)] + [(R(.05, .12), .3, 1.3, 0)] * (rng.random() < .5),
           "casing": [(0, .8, 2.6, 0), (R(.09, .14), .5, 2.7, 0), (R(.18, .24), .25, 2.7, 0)]}[kind]
    x = np.zeros(N(.95))
    for at, g, k, drag in seq:
        m = N(.12)
        ring = .010 if kind != "casing" else .022
        y = modes(m, [k * R(950, 1300), k * R(2100, 2900), k * R(3900, 5200)], [ring, ring * .7, ring * .5], rng) * .45 + noise(m, 700, 8000, rng) * .55 * np.exp(-T(m) / .0025)
        if kind != "casing":
            y += modes(m, [R(210, 340)], [.012], rng) * .4  # the wooden stock answers
        put(x, at, y, g)
        if drag:
            d = N(drag)
            put(x, max(0, at - drag), noise(d, 1500, 6500, rng) * hump(d, 1.6), g * .22)
    return tail_fade(x)


# ---------------------------------------------------------------- gunfire

# weight of the blast, brightness of the crack, length of the body, pitch of the thump, bolt clatter after it
GUN = {"kar98k": (1.0, 1.0, .050, 82, 0), "mosin": (1.05, .85, .058, 74, 0), "svt40": (.95, 1.1, .044, 88, .35),
       "mg34": (.85, 1.1, .030, 95, .30), "dp28": (.88, .85, .036, 80, .40), "mp40": (.52, .60, .026, 120, .45),
       "ppsh41": (.50, .95, .020, 140, .40), "pistol": (.45, .80, .022, 135, .15), "atr": (1.7, 1.15, .085, 52, 0),
       "mortar": (.8, .12, .070, 105, 0)}


def shot(rng, gun, dist):
    w, br, body, thump, clat = GUN[gun]
    R = lambda s=.10: rng.uniform(1 - s, 1 + s)
    w, br, body, thump = w * R(), br * R(.12), body * R(.12), thump * R(.06)
    n = N((.5 if gun not in ("atr", "mortar") else .9) if dist == "near" else 1.0 if dist == "mid" else 1.9)
    t = T(n)
    if gun == "mortar" and dist == "near":  # a hollow tube coughs
        x = modes(n, [thump, thump * 2.7, thump * 4.4], [body, body * .5, body * .3], rng) + noise(n, 80, 900, rng) * .5 * env(n, .002, .03)
        return tail_fade(room(np.tanh(x), .7, .25, rng, 900))
    d0 = .0006 * w * 1.6
    x = (1 - t / d0) * np.exp(-t / d0) * 2.4 * br                                     # the blast itself
    x += noise(n, 1500, 11000, rng) * 1.5 * br * env(n, .0003, .006 * (.7 + .3 * w))    # crack
    x += noise(n, 280, 2600, rng) * 1.1 * env(n, .0005, body * .55)                     # body
    x += noise(n, 60, 420, rng) * .9 * w * env(n, .001, body * 1.3)
    x += np.sin(PI2 * (thump * t + thump * .9 * .02 * (1 - np.exp(-t / .02)))) * 1.5 * w * env(n, .001, body * 1.2)
    for _ in range(5):  # ground, shoulder, whatever stands near
        k = N(rng.uniform(.004, .045))
        x[k:] += x[:-k].copy() * rng.uniform(.06, .22) * rng.choice([-1, 1])
    x = np.tanh(x * 1.1)
    x += noise(n, 300, 3200, rng) * .035 * w * np.exp(-t / .13)
    if clat and dist == "near":
        m = N(.06)
        put(x, rng.uniform(.028, .05), modes(m, [1200 * R(), 2700 * R(), 4600 * R()], [.008, .006, .004], rng), clat * .16)
    if dist == "near":
        return tail_fade(x, .12)
    # Air and ground take the top away, and the sound arrives by many ways.
    top, spread, count = (2600 * (.6 + .4 * br), .05, 14) if dist == "mid" else (900 * (.6 + .4 * br), .16, 26)
    y = np.zeros(n)
    for i in range(count):
        k = 0 if i == 0 else N(rng.exponential(spread))
        if k < n:
            y[k:] += x[:n - k] * (1 if i == 0 else rng.uniform(.1, .5) * np.exp(-k / SR / (spread * 2)))
    y = padded(y, 45, top)
    return tail_fade(room(y, 1.1 if dist == "mid" else 2.4, .35 if dist == "mid" else .6, rng, 900 if dist == "mid" else 420), .5)


def echo(rng, where):
    """What the country gives back: open fields roll, a wood hisses, a street claps."""
    n = N({"open": 2.8, "wood": 1.8, "town": 1.2}[where])
    t = T(n)
    x = np.zeros(n)
    if where == "open":
        x += noise(n, 60, 380, rng) * env(n, .05, .55) + noise(n, 350, 1000, rng) * .3 * env(n, .03, .25)
        for _ in range(4):
            m = N(.7)
            put(x, rng.uniform(.25, 1.5), noise(m, 60, 420, rng) * env(m, .05, .16), rng.uniform(.15, .5))
    elif where == "wood":
        x += noise(n, 250, 2600, rng) * env(n, .015, .22) * np.clip(noise(n, 20, 90, rng) * .4 + .7, 0, None) + noise(n, 80, 420, rng) * .7 * env(n, .03, .4)
    else:
        for _ in range(rng.integers(4, 8)):
            m = N(.16)
            at = rng.uniform(.05, .36)
            put(x, at, noise(m, 200, 3400, rng) * env(m, .001, .025), .9 * np.exp(-at / .16))
        x += noise(n, 120, 1100, rng) * .22 * env(n, .03, .2)
    return tail_fade(x, .4)


def gun(rng, cal, dist):
    """Tank guns: auto (20 mm), mid (37-50 mm), big (75 mm and up)."""
    w, top, d = {"auto": (.8, 6000, .06), "mid": (1.2, 5200, .12), "big": (1.7, 3800, .20)}[cal]
    n = N(1.0 if cal == "auto" else 2.4)
    t = T(n)
    f = rng.uniform(.93, 1.07) * {"auto": 90, "mid": 62, "big": 44}[cal]
    x = noise(n, 1200, 9000, rng) * 1.6 * env(n, .0004, .007 * w) + noise(n, 200, top * .4, rng) * 1.3 * env(n, .0006, d * .35)
    x += noise(n, 35, 260, rng) * 1.2 * w * env(n, .002, d) + np.sin(PI2 * (f * t + f * .03 * (1 - np.exp(-t / .03)))) * 2 * w * env(n, .001, d * 1.1)
    x = np.tanh(x)
    if cal != "auto":
        x += noise(n, 60, 700, rng) * .10 * env(n, .08, .7)
        if dist == "near":
            put(x, rng.uniform(.5, .8), foley(rng, "mag"), .10)  # breech and case
    if dist == "near":
        return tail_fade(room(x, 1.6, .22, rng, 900), .4)
    return tail_fade(room(padded(x, 28, 420 if cal != "auto" else 700), 3.4, .7, rng, 300, .05), .9)


def burst(rng, kind, dist):
    """Shells and grenades."""
    w = {"small": .75, "big": 1.5}[kind]
    n = N(2.4 + w)
    t = T(n)
    f = rng.uniform(34, 48) / w ** .3
    x = noise(n, 700, 9000, rng) * 1.5 * env(n, .0005, .018) + noise(n, 90, 1200, rng) * 1.5 * env(n, .001, .09 * w)
    x += noise(n, 26, 170, rng) * 1.4 * env(n, .004, .28 * w) + np.sin(PI2 * (f * t + 2.2 * (1 - np.exp(-t / .05)))) * 2 * env(n, .002, .25 * w)
    x = np.tanh(x) + noise(n, 40, 420, rng) * .16 * env(n, .1, .8 * w)
    if dist == "near":  # clods and splinters come down
        for _ in range(int(40 * w)):
            m = N(.05)
            put(x, .35 + rng.gamma(2, .35), noise(m, 250, rng.uniform(1500, 6000), rng) * np.exp(-T(m) / rng.uniform(.003, .012)), rng.uniform(.01, .07))
        return tail_fade(x, .5)
    return tail_fade(room(padded(x, 24, 300), 4.0, .7, rng, 240, .06), 1.0)


def hit(rng, kind):
    R = rng.uniform
    n = N(.35)
    t = T(n)
    if kind == "impact_dirt":
        x = noise(n, 120, 1700, rng) * env(n, .001, R(.02, .035)) + np.sin(PI2 * R(90, 130) * t) * .6 * env(n, .001, .02)
        for _ in range(8):
            c = N(.02)
            put(x, R(.04, .25), noise(c, 800, 5000, rng) * np.exp(-T(c) / .003), R(.04, .15))
    elif kind == "impact_wood":
        x = modes(n, [R(260, 420), R(700, 1100), R(1800, 2600)], [.03, .015, .007], rng) + noise(n, 900, 7000, rng) * .7 * env(n, .0005, .010)
    elif kind == "impact_hard":
        x = noise(n, 1200, 9000, rng) * env(n, .0004, .012) + modes(n, [R(2300, 3200), R(4500, 6000)], [.008, .005], rng) * .4
    elif kind == "crack":  # a bullet going by: a snap, then the air closing
        n = N(.12)
        t = T(n)
        d0 = R(.00012, .0002)
        x = (np.where(t < d0 * 2, 1 - t / d0, 0)) * 3 + noise(n, 2500, 14000, rng) * env(n, .0002, R(.002, .005)) + noise(n, 900, 4000, rng) * .15 * env(n, .004, .025)
    elif kind == "ricochet":
        n = N(R(.5, .9))
        u = np.linspace(0, 1, n)
        f = R(2600, 4200) * (1 - R(.35, .6) * u)
        x = np.sin(PI2 * np.cumsum(f * (1 + .03 * np.sin(PI2 * R(35, 70) * u * n / SR))) / SR) * np.exp(-u * 4) * .5 + noise(n, 1500, 9000, rng) * .8 * env(n, .0004, .008)
    elif kind == "clang":
        n = N(1.1)
        b = R(380, 620)
        x = modes(n, [b, b * 2.13, b * 3.37, b * 4.9, b * 6.8], [.28, .20, .13, .08, .05], rng) * .5 + noise(n, 500, 8000, rng) * env(n, .0004, .015)
        x = np.tanh(x)
    elif kind == "whistle":
        n = N(1.6)
        u = np.linspace(0, 1, n)
        f = R(1150, 1500) * (1 - .58 * u ** R(.8, 1.3))
        x = (np.sin(PI2 * np.cumsum(f) / SR) * .4 + noise(n, 700, 2600, rng) * .22) * np.clip(u / .6, 0, 1) ** 1.5 * np.clip((1 - u) / .06, 0, 1)
    return tail_fade(x, .03)


# ---------------------------------------------------------------- tanks: loops

def engine(rng, kind):
    """One turn of the loop holds a whole number of firings, so it closes."""
    secs, hz, cyl, rough, lo = {"diesel": (4, 27, 12, .55, 1.0), "petrol": (4, 36, 12, .28, .7), "light": (4, 30, 6, .35, .5)}[kind]
    n = N(secs)
    x = np.zeros(n)
    fires = hz * secs * 2
    strength = np.tile(rng.uniform(1 - rough, 1 + rough, cyl), fires // cyl + 1)
    for i in range(fires):
        m = N(.055)
        y = np.sin(PI2 * rng.uniform(.97, 1.03) * hz * 2.1 * T(m)) * env(m, .002, .014) + noise(m, 90, 1300 if kind == "diesel" else 900, rng) * .5 * env(m, .001, .008)
        a = int((i + rng.normal() * .03 * rough) / fires * n)
        x[(a + np.arange(m)) % n] += y * strength[i]
    x = band(x, 28, 2400)
    x = x / x.std() + noise(n, 40, 160, rng) * .5 * lo + noise(n, 900, 3500, rng) * .06
    k = round(rng.uniform(420, 620) * secs) / secs  # fan and gears
    return x + np.sin(PI2 * k * T(n)) * .05


def tracks(rng, kind):
    """Links laid down one by one, pins that squeal now and then."""
    secs = 5
    n = N(secs)
    x = np.zeros(n)
    links = 55
    for i in range(links):
        m = N(.10)
        y = modes(m, [rng.uniform(300, 460), rng.uniform(900, 1500), rng.uniform(2300, 3600)], [.016, .011, .007], rng) + noise(m, 300, 5000, rng) * .5 * np.exp(-T(m) / .006)
        a = int((i + rng.uniform(-.12, .12)) / links * n)
        x[(a + np.arange(m)) % n] += y * rng.uniform(.4, 1)
    for _ in range(4):
        m = N(rng.uniform(.25, .7))
        f = rng.uniform(1300, 2500) * curve([(0, 1), (.5, rng.uniform(.9, 1.15)), (1, .95)], m)
        x[(rng.integers(0, n) + np.arange(m)) % n] += voice(f, hump(m), [(2600, 1800, 1)], .02, rng, .8) * rng.uniform(.2, .5)
    return x / x.std() + noise(n, 40, 220, rng) * .5


# ---------------------------------------------------------------- the list

def many(path, k, fn, *a, peak=.85, loop=False):
    return {f"{path}_{i + 1:02d}": (fn, a, peak, loop) for i in range(k)}


JOBS = {}
for d in [many("ambience/bed_wind", 1, bed_wind, 47, False), many("ambience/bed_wind_high", 1, bed_wind, 41, True),
          many("ambience/bed_grass", 1, bed_leaves, 37, 1700, 7500, 45), many("ambience/bed_leaves", 1, bed_leaves, 43, 800, 5200, 22),
          many("ambience/bed_river", 1, bed_drops, 23, 260, (260, 1900), (.004, .022), (200, 1500), .55),
          many("ambience/bed_rain", 1, bed_rain, 29, False), many("ambience/bed_rain_hard", 1, bed_rain, 31, True),
          many("ambience/bed_fire", 1, bed_fire, 13), many("ambience/bed_front", 1, bed_front, 53),
          many("engine/diesel", 1, engine, "diesel"), many("engine/petrol", 1, engine, "petrol"), many("engine/light", 1, engine, "light"),
          many("engine/tracks", 2, tracks, "steel")]:
    JOBS.update({k: v[:3] + (True,) for k, v in d.items()})
for k, c in dict(skylark=5, sparrow=8, finch=6, tit=4, swallow=6, nightingale=5, cuckoo=3, owl=3, woodpecker=4).items():
    JOBS.update(many(f"ambience/bird_{k}", c, song, k, peak=.6))
for k, c in dict(crow=6, rooster=3, hen=5, dog=6, cow=4, wings=3, fly=3).items():
    JOBS.update(many(f"ambience/{k}", c, beast, k, peak=.7))
for k, c in dict(creak=6, shutter=4, gust=5, thunder=4, plane=2, drip=5).items():
    JOBS.update(many(f"ambience/{k}", c, thing, k, peak=.7))
for k, c in dict(cloth=12, kit_de=9, kit_su=9, strap=6, crawl=6, bodyfall=5, gunfall=4, dig=4, bolt=5, clip=4, mag=4, belt=3, handle=5, casing=4,
                 step_grass=8, step_dirt=8, step_wood=6, step_stone=6, step_mud=6, step_water=6).items():
    JOBS.update(many(f"foley/{k}", c, foley, k))
for g in GUN:
    for d, c in (("near", 5), ("mid", 3), ("far", 3)):
        JOBS.update(many(f"guns/{g}_{d}", c, shot, g, d, peak=.95))
for g, c in (("open", 5), ("wood", 4), ("town", 4)):
    JOBS.update(many(f"guns/echo_{g}", c, echo, g, peak=.8))
for g in ("auto", "mid", "big"):
    for d in ("near", "far"):
        JOBS.update(many(f"guns/tank_{g}_{d}", 3, gun, g, d, peak=.95))
for g in ("small", "big"):
    for d in ("near", "far"):
        JOBS.update(many(f"guns/burst_{g}_{d}", 4, burst, g, d, peak=.95))
for k, c in dict(impact_dirt=6, impact_wood=5, impact_hard=5, crack=7, ricochet=6, clang=5, whistle=4).items():
    JOBS.update(many(f"guns/{k}", c, hit, k))


def seed(name):  # by name, so one sound can be redone without touching the others
    h = 2166136261
    for c in name.encode():
        h = (h ^ c) * 16777619 % (1 << 32)
    return h


def run(name):
    fn, args, peak, loop = JOBS[name]
    x = np.atleast_2d(fn(np.random.default_rng(seed(name)), *args))
    assert np.isfinite(x).all(), name
    x = x - x.mean(axis=1, keepdims=True)
    if not loop:
        x[:, -N(.004):] *= np.linspace(1, 0, N(.004))
        x = x / np.abs(x).max() * peak
    else:  # beds are matched by loudness, with the rare peak rounded off
        x = np.tanh(x / np.sqrt((x ** 2).mean()) * .16)
    dst = os.path.join(OUT, name + ".ogg")
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    with tempfile.TemporaryDirectory() as d:
        w = os.path.join(d, "a.wav")
        with wave.open(w, "wb") as f:
            f.setnchannels(len(x))
            f.setsampwidth(2)
            f.setframerate(SR)
            f.writeframes((np.clip(x, -1, 1).T * 32767).astype("<i2").tobytes())
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", w, "-c:a", "libvorbis", "-q:a", "3", "-map_metadata", "-1", dst], check=True)
    s = np.abs(np.fft.rfft(x[0])) ** 2
    f = np.fft.rfftfreq(x.shape[1], 1 / SR)
    return "%-32s %6.2f s  rms %.3f  centre %5d Hz  seam %.3f" % (name, x.shape[1] / SR, np.sqrt((x ** 2).mean()), (s * f).sum() / s.sum(), np.abs(x[:, 0] - x[:, -1]).max())


if __name__ == "__main__":
    want = [n for n in JOBS if not sys.argv[1:] or any(n.split("/")[1].startswith(a) for a in sys.argv[1:])]
    with ProcessPoolExecutor(max_workers=6) as ex:
        for r in ex.map(run, want, chunksize=4):
            print(r)
    print(len(want), "files")
