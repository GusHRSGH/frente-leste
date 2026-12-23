"""Turns the raw SAM 3D Body captures (assets/animations/sam3d_raw/*.glb: joint positions, Y up)
into poses for the game's soldier skeleton. Two files, both read by ClipLibrary:
  data/anim_clips.json  every clip whole, for the animation studio
  data/anim_moves.json  the pieces the battle plays (LOOPS, HOLDS and SHOTS below)

    python tools/retarget_clips.py

Each body part gets its full orientation from the joints (hips and shoulders give left/right, ears
and eyes give the head, the bend of elbows and knees gives the twist of the limbs). The clip is
turned to face forward and the lowest part of the body is laid on the ground.
Needs numpy. Prints posture numbers per clip so a bad capture stands out.
"""
import glob, json, os, struct
import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
RAW = os.path.join(ROOT, "assets", "animations", "sam3d_raw")
OUT = os.path.join(ROOT, "data", "anim_clips.json")
OUT_MOVES = os.path.join(ROOT, "data", "anim_moves.json")

# Clips are named by the start of their file name, or by the id inside it when names repeat.
# One stride cycle each: clip, frames to search for the best seam, cycle length limits (frames).
LOOPS = {
    "walk": ("864640f8", 20, 118, 28, 38), "walk_heavy": ("01e029b3", 10, 95, 30, 42), "run": ("9ea00f4d", 10, 95, 22, 32),
    "sprint": ("a0a1df64", 30, 95, 20, 30), "crouch_walk": ("25ae7ece", 24, 95, 18, 30), "crawl": ("4a498fcd", 5, 95, 40, 60),
    "limp": ("d9f67f6c", 5, 95, 30, 44), "panic": ("385a32ad", 5, 95, 13, 20),
}
# Standing or kneeling still: played back and forth. clip, first and last frame.
HOLDS = {
    "idle_a": ("fdc83a15", 0, 95), "idle_b": ("e682b18e", 0, 95), "idle_c": ("119cfc18", 0, 95), "idle_d": ("db4ebbcb", 0, 95),
    "nervous": ("69c3b45f", 0, 95), "kneel": ("9e1c2894", 0, 95), "squat": ("c6391acf", 0, 95), "duck": ("d659ce79", 0, 95),
    "stance": ("6dbd066b", 72, 95),
}
# One movement from a pose to another. clip, first and last frame, seconds it takes in the game.
SHOTS = {
    "stand_kneel": ("2864407d", 8, 32, .5), "kneel_stand": ("a8eb2043", 38, 64, .5), "stand_prone": ("2dbd494d", 28, 60, .85),
    "run_prone": ("bb230489", 54, 95, .95), "kneel_prone": ("0d8ac28e", 32, 60, .7), "prone_kneel": ("0b36fb12", 46, 76, .8),
    "prone_stand": ("9f4dec53", 34, 80, 1.1), "vault": ("7ac450ce", 26, 82, 1.0),
}

# Same as BodyMesh.BONES: name, parent, offset. Forward is -Z, the soldier's right is +X.
BONES = [("pelvis", -1, (0, .96, 0)), ("spine", 0, (0, .10, 0)), ("chest", 1, (0, .20, 0)), ("neck", 2, (0, .22, 0)),
         ("head", 3, (0, .09, 0)), ("upperarm_l", 2, (-.185, .165, 0)), ("forearm_l", 5, (0, -.29, 0)), ("hand_l", 6, (0, -.255, 0)),
         ("upperarm_r", 2, (.185, .165, 0)), ("forearm_r", 8, (0, -.29, 0)), ("hand_r", 9, (0, -.255, 0)),
         ("thigh_l", 0, (-.095, -.06, 0)), ("shin_l", 11, (0, -.43, 0)), ("foot_l", 12, (0, -.41, 0)),
         ("thigh_r", 0, (.095, -.06, 0)), ("shin_r", 14, (0, -.43, 0)), ("foot_r", 15, (0, -.41, 0))]
IDX = {b[0]: i for i, b in enumerate(BONES)}
# How far the body's surface is from each joint, to rest it on the ground.
RADIUS = {"pelvis": .11, "chest": .12, "head": .06, "hand_l": .04, "hand_r": .04, "shin_l": .06, "shin_r": .06,
          "foot_l": .06, "foot_r": .06, "forearm_l": .05, "forearm_r": .05}


def read_glb(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j, data = json.loads(b[20:20 + n]), b[20 + n + 8:]

    def acc(i):
        a = j["accessors"][i]
        v = j["bufferViews"][a["bufferView"]]
        w = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[a["type"]]
        o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(data, "<f4", a["count"] * w, o).reshape(a["count"], w).astype(float)

    an = j["animations"][0]
    out, times = {}, None
    for c in an["channels"]:
        if c["target"]["path"] == "translation":
            s = an["samplers"][c["sampler"]]
            name = j["nodes"][c["target"]["node"]]["name"].replace("openpose_", "")
            out[name] = (acc(s["input"])[:, 0], acc(s["output"]))
            if times is None or len(out[name][0]) > len(times):
                times = out[name][0]
    fps = (len(times) - 1) / (times[-1] - times[0])
    return fps, {k: np.stack([np.interp(times, t, p[:, a]) for a in range(3)], 1) for k, (t, p) in out.items()}


def smooth(x, sigma):
    r = int(3 * sigma + 1)
    k = np.exp(-.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    y = np.concatenate([np.repeat(x[:1], r, 0), x, np.repeat(x[-1:], r, 0)])
    return np.stack([np.convolve(y[:, a], k, "valid") for a in range(x.shape[1])], 1)


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


def basis(x, y):
    """Rotation matrices (columns x, y, z) keeping y exact and x as near as possible."""
    y = unit(y)
    x = unit(x - (x * y).sum(-1, keepdims=True) * y)
    return np.stack([x, y, np.cross(x, y)], -1)


def quat(m):
    q = np.empty((len(m), 4))
    for i, r in enumerate(m):
        t = np.trace(r)
        k = int(np.argmax([r[0, 0], r[1, 1], r[2, 2], t]))
        if k == 3:
            v = [r[2, 1] - r[1, 2], r[0, 2] - r[2, 0], r[1, 0] - r[0, 1], 1 + t]
        else:
            a, b, c = k, (k + 1) % 3, (k + 2) % 3
            v = [0, 0, 0, 0]
            v[a] = 1 + r[a, a] - r[b, b] - r[c, c]
            v[b] = r[b, a] + r[a, b]
            v[c] = r[c, a] + r[a, c]
            v[3] = r[c, b] - r[b, c]
        q[i] = np.array(v) / np.linalg.norm(v)
        if i and np.dot(q[i], q[i - 1]) < 0:
            q[i] = -q[i]
    return q


def mat(q):
    x, y, z, w = q.T
    return np.stack([1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w), 2 * (x * y + z * w), 1 - 2 * (x * x + z * z),
                     2 * (y * z - x * w), 2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)], -1).reshape(-1, 3, 3)


def halfway(a, b, w=.5):
    qa, qb = quat(a), quat(b)
    qb = np.where((qa * qb).sum(1, keepdims=True) < 0, -qb, qb)
    return mat(unit(qa * (1 - w) + qb * w))


def limb(upper, lower, side_axis, sign):
    """Upper and lower segment orientations. The hinge is where they bend; a straight limb has none,
    so there it takes the left-right axis of the body part it hangs from."""
    u, l = unit(upper), unit(lower)
    h = np.cross(u, l) * sign
    bend = np.linalg.norm(h, axis=1, keepdims=True)
    w = np.clip((bend - .15) / .35, 0, 1)
    fall = unit(side_axis - (side_axis * u).sum(1, keepdims=True) * u)
    x = smooth(unit(unit(h) * w + fall * (1 - w)), 1.5)
    return basis(x, -u), basis(x, -l)


def retarget(p):
    p = {k: smooth(v, 1.2) for k, v in p.items()}
    hip = (p["LHip"] + p["RHip"]) / 2
    # Turn the whole clip so that on average he faces -Z.
    right = p["RHip"] - p["LHip"] + p["RShoulder"] - p["LShoulder"]
    ang = np.arctan2(right[:, 2], right[:, 0])
    a = np.arctan2(np.sin(ang).mean(), np.cos(ang).mean())
    turn = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
    p = {k: (v - hip) @ turn.T for k, v in p.items()}
    G = {}
    torso = p["Neck"]
    G["pelvis"] = basis(p["RHip"] - p["LHip"], torso)
    G["chest"] = basis(p["RShoulder"] - p["LShoulder"], torso)
    G["spine"] = halfway(G["pelvis"], G["chest"])
    ears = (p["LEar"] + p["REar"]) / 2
    x = unit(p["REar"] - p["LEar"])
    # Not the "Nose" joint: in these captures it sits down at the throat.
    up = np.cross(x, unit((p["LEye"] + p["REye"]) / 2 - ears))  # right x forward = up
    G["head"] = basis(x, up)
    tip = np.radians(-6.0)  # the eyes sit a little above the ears on a level head
    G["head"] = G["head"] @ np.array([[1, 0, 0], [0, np.cos(tip), -np.sin(tip)], [0, np.sin(tip), np.cos(tip)]])
    G["neck"] = halfway(G["chest"], G["head"])
    for s, S in (("l", "L"), ("r", "R")):
        G["upperarm_" + s], G["forearm_" + s] = limb(p[S + "Elbow"] - p[S + "Shoulder"], p[S + "Wrist"] - p[S + "Elbow"], G["chest"][:, :, 0], 1)
        G["hand_" + s] = G["forearm_" + s]
        G["thigh_" + s], G["shin_" + s] = limb(p[S + "Knee"] - p[S + "Hip"], p[S + "Ankle"] - p[S + "Knee"], G["pelvis"][:, :, 0], -1)
        # No toes in the capture: flat on the ground under an upright shin, in line with it otherwise.
        shin = G["shin_" + s]
        flat = basis(shin[:, :, 0] * [1, 0, 1], np.repeat([[0., 1, 0]], len(shin), 0))
        w = np.clip((shin[:, 1, 1] - .3) / .4, 0, 1)
        G["foot_" + s] = np.stack([halfway(shin[i:i + 1], flat[i:i + 1], w[i])[0] for i in range(len(shin))])
    n = len(torso)
    pos, loc = {}, {}
    for name, par, off in BONES:
        if par < 0:
            pos[name], loc[name] = np.zeros((n, 3)), G[name]
        else:
            pn = BONES[par][0]
            pos[name] = pos[pn] + G[pn] @ np.array(off, float)
            loc[name] = np.swapaxes(G[pn], 1, 2) @ G[name]
    low = np.min([pos[k][:, 1] - r for k, r in RADIUS.items()], 0)
    y = smooth(-low[:, None], 2.0)[:, 0]
    tilt = np.degrees(np.arccos(np.clip(unit(torso)[:, 1], -1, 1)))
    feet = np.minimum(pos["foot_l"][:, 1], pos["foot_r"][:, 1]) + y
    return {k: quat(v) for k, v in loc.items()}, y, tilt, feet


def yaw_of(g):
    """Which way the body points: chest forward when upright, head direction when lying face down."""
    v = -g[:, :, 2] + g[:, :, 1]
    return np.unwrap(np.arctan2(-v[:, 0], -v[:, 2]))


def turned(rot, angle):
    """The same movement with the whole body turned by -angle (one value or one per frame)."""
    a = -np.broadcast_to(angle, len(rot["pelvis"]))
    c, s, z = np.cos(a), np.sin(a), np.zeros(len(a))
    m = np.stack([c, z, s, z, z + 1, z, -s, z, c], -1).reshape(-1, 3, 3)
    out = dict(rot)
    out["pelvis"] = quat(m @ mat(rot["pelvis"]))
    return out


def feet_of(rot):
    """Ankles relative to the hips."""
    out = []
    for s, x in (("l", -.095), ("r", .095)):
        g = mat(rot["pelvis"])
        p = g @ np.array([x, -.06, 0])
        g = g @ mat(rot["thigh_" + s])
        p = p + g @ np.array([0, -.43, 0])
        g = g @ mat(rot["shin_" + s])
        out.append(p + g @ np.array([0, -.41, 0]))
    return out


def slerpish(a, b, w):
    b = np.where((a * b).sum(1, keepdims=True) < 0, -b, b)
    return unit(a * (1 - w[:, None]) + b * w[:, None])


def make_loop(rot, y, first, last, pmin, pmax):
    keys = ("pelvis", "spine", "thigh_l", "shin_l", "thigh_r", "shin_r")
    legs = np.concatenate([rot[k] for k in keys], 1)
    m = 5  # frames of overlap that hide the seam
    best = (9., 0, 0)
    for n in range(pmin, pmax + 1):
        for a in range(max(first, m), min(last, len(y) - 1) - n):
            e = np.abs(legs[a - m:a + 1] - legs[a - m + n:a + n + 1]).mean()
            best = min(best, (e, a, n))
    e, a, n = best
    w = np.zeros(n)
    w[n - m:] = np.arange(1, m + 1) / (m + 1)
    before = np.arange(a - n, a).clip(0)
    rot = {k: slerpish(q[a:a + n], q[before], w) for k, q in rot.items()}
    y = y[a:a + n] * (1 - w) + y[before] * w
    g = mat(rot["pelvis"]) @ mat(rot["spine"]) @ mat(rot["chest"])
    rot = turned(rot, yaw_of(g).mean())
    fl, fr = feet_of(rot)
    # Distance covered per cycle: how far the foot on the ground slides back under him.
    d = np.roll(np.stack([fl, fr]), -1, 1) - np.stack([fl, fr])
    low = np.argmin(np.stack([fl[:, 1], fr[:, 1]]), 0)
    stride = float(np.maximum(d[low, np.arange(n), 2], 0).sum())
    start = int(np.argmin(fl[:, 2]))  # left foot furthest ahead: heel strike, the same point in every loop
    rot = {k: np.roll(q, -start, 0) for k, q in rot.items()}
    second = (int(np.argmin(fr[:, 2])) - start) % n / n
    return rot, np.roll(y, -start), stride, "seam %.3f at %d+%d, stride %.2f m, right foot at %.2f" % (e, a, n, stride, second)


def main():
    clips, parts = {}, {}
    for f in sorted(glob.glob(os.path.join(RAW, "*.glb"))):
        name = os.path.basename(f)[:-4]
        fps, p = read_glb(f)
        rot, y, tilt, feet = retarget(p)
        clips[name] = pack(rot, y, fps)
        parts[name.replace("_1080p", "")[-8:]] = (rot, y, fps)
        print("%-42s %3d fr %4.1f fps  lean %3d..%3d deg  hip %.2f..%.2f  foot %.2f..%.2f" % (
            name[:42].encode("ascii", "replace").decode(), len(y), fps, tilt.min(), tilt.max(), y.min(), y.max(), feet.min(), feet.max()))
    save(OUT, "clips", clips)
    moves = {}
    for name, (cid, a, b, lo, hi) in LOOPS.items():
        rot, y, fps = parts[cid]
        rot, y, stride, note = make_loop(rot, y, a, b, lo, hi)
        moves[name] = dict(pack(rot, y, fps), stride=round(stride, 3))
        print("loop %-12s %s" % (name, note))
    for name, (cid, a, b, *secs) in list(HOLDS.items()) + list(SHOTS.items()):
        rot, y, fps = parts[cid]
        rot, y = {k: q[a:b + 1] for k, q in rot.items()}, y[a:b + 1]
        yaw = yaw_of(mat(rot["pelvis"]) @ mat(rot["spine"]) @ mat(rot["chest"]))
        # A movement must begin and end facing ahead; a hold only on average.
        rot = turned(rot, np.linspace(yaw[0], yaw[-1], len(y)) if secs else yaw.mean())
        moves[name] = pack(rot, y, fps)
        if secs:
            moves[name]["secs"] = secs[0]
        print("%-17s turned %d..%d deg, hip %.2f -> %.2f" % (name, np.degrees(yaw[0]), np.degrees(yaw[-1]), y[0], y[-1]))
    save(OUT_MOVES, "moves", moves)


def pack(rot, y, fps):
    q = np.concatenate([rot[b[0]] for b in BONES], 1)
    return {"fps": round(fps, 3), "frames": len(y), "q": np.round(q * 10000).astype(int).ravel().tolist(), "y": np.round(y * 10000).astype(int).tolist()}


def save(path, key, data):
    json.dump({"bones": [b[0] for b in BONES], key: data}, open(path, "w", encoding="utf-8"), separators=(",", ":"), ensure_ascii=False)
    print(len(data), key + ",", os.path.getsize(path) // 1024, "KB")


main()
