"""Cuts the living country, the soldiers' kit and the paper on the table out of free recordings.

    python tools/audio/field_cuts.py FOLDER_WITH_THE_RECORDINGS [name ...]

The recordings are named by their Freesound number (505999.ogg, ...); which goes where is in field_cuts.json, whose
sources are credited in docs/FIELD_AUDIO.md. Needs ffmpeg and numpy. Eight kinds of cut:
  call  the passages that stand out most from their surroundings (an animal, a gust, thunder)
  hit   single short events, each from its attack until it has died away (a step, a bolt, a case on the ground)
  foot  footfalls out of somebody running, whole, each beginning 25 ms before the boot lands
  crowd many men running, as a stereo loop
  pass  an aircraft going over, its loudest moment 2.2 s in
  bed   the steadiest stretch, its end faded into its beginning, for a loop
  roar  an aircraft going down: engines at one level throughout, speeding up like a tape, thick in the low middle
  take  the exact passages listed as [recording, from, to] in seconds; a fourth number slows it like a tape (0.85: a deeper man)
A new cut takes the loudness of the file it replaces, so the mix stays as it was.
"tones": true clears the hiss of an old film from around a steady tone.
A name that ends in + adds takes to a bank and leaves the ones it has: they are numbered from 21.
"""
import json
import re
import subprocess
import sys
from pathlib import Path

import numpy as np

SR = 44100
HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / "assets" / "audio"


def load(path, chain="anull"):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(SR), "-af", chain, "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).copy()


def env(x, ms):
    w = int(SR * ms / 1000)
    n = len(x) // w
    return np.sqrt(np.mean(x[:n * w].reshape(n, w) ** 2, axis=1)) + 1e-7, w


def loud(x):
    return float(np.percentile(env(x, 20)[0], 92))


def fade(y, a, b):
    y = y.copy()
    a, b = min(int(a * SR), len(y) // 3), min(int(b * SR), len(y) // 2)
    if a: y[:a] *= np.sin(np.linspace(0, np.pi / 2, a)) ** 2
    if b: y[-b:] *= np.cos(np.linspace(0, np.pi / 2, b)) ** 2
    return y


def tones(x, keep=.22):
    """Lifts steady tones out of the hiss of an old film: bins that do not stand out from their neighbours go down to `keep`."""
    n, h = 4096, 1024
    w = np.hanning(n)
    f = np.fft.rfft(np.stack([x[i:i + n] * w for i in range(0, len(x) - n, h)]), axis=1)
    m = np.abs(f)
    k = 15  # about a third of a second, so the mask does not chirp
    m = np.stack([np.convolve(c, np.ones(k) / k, "same") for c in m.T]).T
    side = np.stack([np.median(m[:, max(0, i - 24):i + 25], axis=1) for i in range(m.shape[1])]).T
    g = np.clip((m / (side + 1e-9) - 1.15) / 1.3, keep, 1)
    y = np.zeros(len(x))
    for i, r in enumerate(np.fft.irfft(f * g, axis=1)):
        y[i * h:i * h + n] += r * w / 1.5
    return y.astype(np.float32)


def slow(x, by=1.0):
    return np.interp(np.arange(int(len(x) / by)) * by, np.arange(len(x)), x).astype(np.float32)


def save(name, x, target):
    ch = x.ndim
    x = x * (target / max(loud(x.mean(axis=1) if ch > 1 else x), 1e-6))
    x = np.where(np.abs(x) > .6, np.sign(x) * (.6 + .3 * np.tanh((np.abs(x) - .6) / .3)), x)
    p = OUT / name
    codec = ["-c:a", "libvorbis", "-q:a", "5"] if p.suffix == ".ogg" else ["-c:a", "pcm_s16le"]
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-i", "-", *codec, str(p)],
                   input=x.astype(np.float32).tobytes(), check=True)


def calls(x, secs, n):
    e, w = env(x, 100)
    k = max(3, int(secs * 10))
    if len(e) <= k:
        return [(1.0, fade(x, .05, .3))]
    floor = np.median(e)
    s = np.convolve(e, np.ones(k), "valid") / k - floor
    got = []
    for _ in range(n):
        b = int(np.argmax(s))
        if s[b] <= 0:
            break
        # begin and end in the quietest moment nearby, not in the middle of a cry
        lo, hi = max(0, b - 6), min(len(e) - 1, b + k + 6)
        b0 = lo + int(np.argmin(e[lo:b + 5])) if b > 0 else 0
        b1 = b + k - 5 + int(np.argmin(e[b + k - 5:hi + 1])) if b + k - 5 < hi else b + k
        got.append((float(s[b] / floor), fade(x[b0 * w:b1 * w], .25, .45)))
        s[max(0, b - k):b + k] = -1
    return got


def hits(x, longest, n, gap=.12):
    e, w = env(x, 5)
    floor = max(np.percentile(e, 25), e.max() * 1e-3)
    rise = np.r_[0, e[1:] / np.maximum(floor, np.convolve(e, np.ones(8) / 8, "same")[:-1])]
    order = np.argsort(-e)
    taken, got = np.zeros(len(e), bool), []
    for i in order:
        if len(got) >= n or e[i] < floor * 4:
            break
        if taken[i]:
            continue
        a = i
        while a > 0 and i - a < 60 and e[a - 1] > max(floor * 1.6, e[i] * .06):
            a -= 1
        z, quiet = i, 0
        while z < len(e) - 1 and (z - a) * w < longest * SR:
            z += 1
            quiet = quiet + 1 if e[z] < max(floor * 1.7, e[i] * .035) else 0
            if quiet * 5 > gap * 1000:
                break
        a = max(0, a - 2)
        if taken[a:z].any() or (z - a) * 5 < 25:
            taken[i] = True
            continue
        taken[max(0, a - 10):z + 10] = True
        got.append((float(e[i] / floor), fade(x[a * w:z * w], .004, min(.12, (z - a) * .005 * .35))))
    return got


def feet(x, secs, n):
    """Whole footfalls of a man on the run, the attack left as it was recorded (without it a boot has no weight).
    Each begins 25 ms before the boot is loudest. The faintest third and the few loudest stay out."""
    e, w = env(x, 5)
    at = [i for i in range(26, len(e) - 70) if e[i] == e[i - 26:i + 27].max()]
    v = np.array([e[i] for i in at])
    lo, hi = np.percentile(v, [35, 93])
    got = [fade(x[(i - 5) * w:(i - 5) * w + int(secs * SR)], .006, .13) for i, q in zip(at, v) if lo <= q <= hi]
    pick = np.linspace(0, len(got) - 1, min(n, len(got))).astype(int) if got else []
    return [(1.0, got[i]) for i in pick]


def crowd(x, secs, xf=1.2):
    """Many men running, as a stereo loop: the passage laid end to end, and a second reading of it on the other side."""
    k = int(xf * SR)
    t = np.linspace(0, np.pi / 2, k)
    out = x
    while len(out) < secs * SR + k:
        out = np.concatenate([out[:-k], out[-k:] * np.cos(t) + x[:k] * np.sin(t), x[k:]])
    n = int(secs * SR)
    y = out[:n].copy()
    y[:k] = out[:k] * np.sin(t) + out[n:n + k] * np.cos(t)
    z = np.roll(y, int(2.7 * SR))
    return np.stack([y * .8 + z * .35, y * .35 + z * .8], 1)


def bed(x, secs):
    e = 20 * np.log10(env(x, 250)[0])
    w, f = SR // 4, 4
    secs = min(secs, int(len(x) / SR) - f - 1)
    k = (secs + f) * 4
    best = min(range(0, max(1, len(e) - k), 2), key=lambda i: np.ptp(np.percentile(e[i:i + k], [2, 99.5])))
    y = x[best * w:best * w + (secs + f) * SR]
    n = f * SR
    t = np.linspace(0, np.pi / 2, n)
    out = y[:secs * SR].copy()
    out[:n] = y[:n] * np.sin(t) + y[secs * SR:secs * SR + n] * np.cos(t)
    return out


def roar(x, secs, speed, drive, level):
    """The passing by is taken out of the engines, and they race from speed[0] to speed[1]. What no speaker plays goes,
    90 to 350 Hz comes forward, and it is driven as an overloaded microphone would be."""
    n = int(1.2 * SR)
    c = np.cumsum(np.r_[np.zeros(n // 2 + 1), x.astype(float) ** 2, np.zeros(n - n // 2 - 1)])
    k = np.cumsum(np.r_[np.zeros(n // 2 + 1), np.ones(len(x)), np.zeros(n - n // 2 - 1)])
    e = np.sqrt((c[n:] - c[:-n])[:len(x)] / np.maximum((k[n:] - k[:-n])[:len(x)], 1))
    x = x / np.maximum(e, e.max() * .03)
    at = np.cumsum(np.linspace(*speed, int(secs * SR)))
    assert at[-1] < len(x), "the recording is too short for that speed"
    f = np.maximum(np.fft.rfftfreq(len(at), 1 / SR), 1)
    tone = (1 + 1.3 * np.exp(-(np.log2(f / 190) / .85) ** 2)) / (1 + (62 / f) ** 6) / (1 + (f / 3800) ** 2)
    shape = lambda y: np.fft.irfft(np.fft.rfft(y) * tone, len(y))
    y = shape(np.interp(at, np.arange(len(x)), x))
    y = shape(np.tanh(y / np.sqrt(np.mean(y ** 2)) * drive * .45))
    r = int(.4 * SR)
    y[:r] *= np.linspace(0, 1, r)
    y[-r:] *= np.linspace(1, 0, r)
    y *= level / np.sqrt(np.mean(y ** 2))
    return (y * min(1, .95 / np.abs(y).max())).astype(np.float32)


def main():
    src, want = Path(sys.argv[1]), sys.argv[2:]
    jobs = json.loads((HERE / "field_cuts.json").read_text(encoding="utf-8"))
    for name, j in jobs.items():
        if want and name not in want:
            continue
        more = name.endswith("+")
        folder, stem = name.rstrip("+").rsplit("/", 1)
        old = sorted(p for p in (OUT / folder).iterdir() if re.fullmatch(re.escape(stem) + r"(_\d+)?\.(ogg|wav)", p.name)
                     and not re.search(r"_[2-9]\d\.", p.name))
        count = j.get("n", max(1, len(old)))
        ref = float(np.median([loud(load(p)) for p in old])) if old else j.get("level", .1)
        chain = f"highpass=f={j.get('hp', 60)},lowpass=f={j.get('lp', 14000)}"
        if "low" in j:  # more weight, less edge
            chain += f",equalizer=f=110:t=q:w=0.9:g={j['low']},equalizer=f=3500:t=q:w=0.8:g={j.get('edge', 0)}"
        got = []
        if j["kind"] == "take":
            got = [(1.0, fade(slow(load(src / f"{s}.ogg", chain)[int(a * SR):int(b * SR)], *k), j.get("rise", .012), min(.6, (b - a) * .3))) for s, a, b, *k in j["takes"]]
            count = len(got)
        for i, s in enumerate(j.get("src", [])):
            x = load(src / f"{s}.ogg", chain)
            if j.get("tones"):
                x = tones(x)
            if "cut" in j and str(s) in j["cut"]:
                a, b = j["cut"][str(s)]
                x = x[int(a * SR):int(b * SR)]
            if j["kind"] == "pass":
                e, w = env(x, 250)
                c = int((j["at"][i] - 3) * 4)
                a = max(0, (c + int(np.argmax(e[c:c + 24]))) * w - int(2.2 * SR))
                got.append([(1.0, fade(x[a:a + int(j["secs"] * SR)], 1.4, 2.6))])
            elif j["kind"] == "bed":
                got.append([(1.0, bed(x, j["secs"]))])
            elif j["kind"] == "roar":
                got.append([(1.0, roar(x, j["secs"], j["speed"], j["drive"], j["level"]))])
                ref = loud(got[-1][0][1])  # its level is its own
            elif j["kind"] == "crowd":
                got.append([(1.0, crowd(x, j["secs"]))])
            elif j["kind"] == "foot":
                got.append(feet(x, j["secs"], -(-count // len(j["src"])) + 3))
            else:
                got.append(sorted((calls if j["kind"] == "call" else hits)(x, j["secs"], max(3, count)), key=lambda g: -g[0]))
        # One from each recording in turn, the clearest first.
        if j["kind"] != "take":
            got = [g[i] for i in range(count) for g in got if i < len(g)][:count]
        ext = old[0].suffix if old else ".ogg"
        names = [p.name for p in old] or [f"{stem}_{i + 1:02d}{ext}" for i in range(count)]
        if more:
            names = [f"{stem}_{i + 21}.ogg" for i in range(len(got))]
        while len(names) < len(got):
            names.append(f"{stem}_{len(names) + 1:02d}{ext}")
        for nm, (q, y) in zip(names, got):
            save(f"{folder}/{nm}", y, ref * j.get("gain", 1.0))
        for nm in names[len(got):]:  # fewer good takes than there were made ones
            (OUT / folder / nm).unlink(missing_ok=True)
        print(f"{name}: {len(got)}/{count}  " + " ".join(f"{len(y) / SR:.2f}s@{q:.0f}" for q, y in got), flush=True)


if __name__ == "__main__":
    main()
