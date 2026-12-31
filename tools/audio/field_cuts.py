"""Cuts the living country, the soldiers' kit and the paper on the table out of free recordings.

    python tools/audio/field_cuts.py FOLDER_WITH_THE_RECORDINGS [name ...]

The recordings are named by their Freesound number (505999.ogg, ...); which goes where is in field_cuts.json, whose
sources are credited in docs/FIELD_AUDIO.md. Needs ffmpeg and numpy. Six kinds of cut:
  call  the passages that stand out most from their surroundings (an animal, a gust, thunder)
  hit   single short events, each from its attack until it has died away (a step, a bolt, a case on the ground)
  step  footfalls out of somebody running: the ordinary ones, not the loudest, each without its hard click
  pass  an aircraft going over, its loudest moment 2.2 s in
  bed   the steadiest stretch, its end faded into its beginning, for a loop
  take  the exact passages listed as [recording, from, to] in seconds; a fourth number slows it like a tape (0.85: a deeper man)
A new cut takes the loudness of the file it replaces, so the mix stays as it was.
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


def slow(x, by=1.0):
    return np.interp(np.arange(int(len(x) / by)) * by, np.arange(len(x)), x).astype(np.float32)


def save(name, x, target):
    x = x * (target / max(loud(x), 1e-6))
    x = np.where(np.abs(x) > .6, np.sign(x) * (.6 + .3 * np.tanh((np.abs(x) - .6) / .3)), x)
    p = OUT / name
    codec = ["-c:a", "libvorbis", "-q:a", "5"] if p.suffix == ".ogg" else ["-c:a", "pcm_s16le"]
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-", *codec, str(p)],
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


def steps(x, longest, n):
    """The footfalls of a man on the run. The loudest tenth (a stone, a stumble) and the faintest stay out."""
    e, w = env(x, 10)
    soft = np.convolve(e, np.hanning(9) / np.hanning(9).sum(), "same")
    near = np.array([np.median(soft[max(0, i - 60):i + 60]) for i in range(len(soft))])
    at = [i for i in range(3, len(e) - 30) if soft[i] == soft[max(0, i - 11):i + 12].max() and soft[i] > near[i] * 1.35]
    if not at:
        return []
    lo, hi = np.percentile([soft[i] for i in at], [25, 90])
    got = []
    for i in at:
        if not lo <= soft[i] <= hi:
            continue
        a = i - 1
        while a > 0 and i - a < 9 and soft[a - 1] < soft[a]:
            a -= 1
        z = i + 6
        while z < len(e) - 1 and (z - a) * w < longest * SR and soft[z] > max(near[i] * .6, soft[i] * .10):
            z += 1
        y = x[a * w:z * w].copy()
        # A boot heard from some way off: its first hard edge goes down to the level of the body of the step.
        g, k = env(y, 3)
        cap = np.percentile(g, 80) * 1.5
        gain = np.minimum(1.0, cap / np.maximum(np.convolve(g, np.ones(3) / 3, "same"), 1e-7))
        y *= np.interp(np.arange(len(y)), np.arange(len(g)) * k + k / 2, gain)
        got.append(fade(y, .008, min(.12, len(y) / SR * .5)))
    pick = np.linspace(0, len(got) - 1, min(n, len(got))).astype(int) if got else []
    return [(1.0, got[i]) for i in pick]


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
        got = []
        if j["kind"] == "take":
            got = [(1.0, fade(slow(load(src / f"{s}.ogg", chain)[int(a * SR):int(b * SR)], *k), j.get("rise", .012), min(.6, (b - a) * .3))) for s, a, b, *k in j["takes"]]
            count = len(got)
        for i, s in enumerate(j.get("src", [])):
            x = load(src / f"{s}.ogg", chain)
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
            elif j["kind"] == "step":
                got.append(steps(x, j["secs"], -(-count // len(j["src"])) + 3))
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
