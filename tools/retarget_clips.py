"""Turns the raw SAM 3D Body captures (assets/animations/sam3d_raw/*.glb: joint positions, Y up)
into poses for the game's soldier skeleton, all in data/anim_clips.json (read by ClipLibrary).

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


def main():
    clips = {}
    for f in sorted(glob.glob(os.path.join(RAW, "*.glb"))):
        name = os.path.basename(f)[:-4]
        fps, p = read_glb(f)
        rot, y, tilt, feet = retarget(p)
        q = np.concatenate([rot[b[0]] for b in BONES], 1)
        clips[name] = {"fps": round(fps, 3), "frames": len(y), "q": np.round(q * 10000).astype(int).ravel().tolist(),
                       "y": np.round(y * 10000).astype(int).tolist()}
        print("%-42s %3d fr %4.1f fps  lean %3d..%3d deg  hip %.2f..%.2f  foot %.2f..%.2f" % (
            name[:42].encode("ascii", "replace").decode(), len(y), fps, tilt.min(), tilt.max(), y.min(), y.max(), feet.min(), feet.max()))
    json.dump({"bones": [b[0] for b in BONES], "clips": clips}, open(OUT, "w", encoding="utf-8"), separators=(",", ":"), ensure_ascii=False)
    print(len(clips), "clips,", os.path.getsize(OUT) // 1024, "KB")


main()
