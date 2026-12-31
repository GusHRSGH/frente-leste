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
import glob, json, os, struct, sys
import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
RAW = os.path.join(ROOT, "assets", "animations", "sam3d_raw")
CMU = os.path.join(ROOT, "assets", "animations", "cmu_raw")
OUT = os.path.join(ROOT, "data", "anim_clips.json")
OUT_MOVES = os.path.join(ROOT, "data", "anim_moves.json")

# Clips are named by the start of their file name, or by the id inside it when names repeat.
# One stride cycle each: clip, frames to search for the best seam, cycle length limits (frames).
LOOPS = {
    "walk": ("864640f8", 20, 118, 28, 38), "walk_heavy": ("01e029b3", 10, 95, 30, 42), "run": ("9ea00f4d", 10, 95, 22, 32),
    "sprint": ("a0a1df64", 30, 95, 20, 30), "crouch_walk": ("25ae7ece", 24, 95, 18, 30), "crawl": ("low_crawl", 6, 143, 24, 70),
    "limp": ("d9f67f6c", 5, 95, 30, 44), "panic": ("385a32ad", 5, 95, 13, 20),
    "walk:d": ("49dc3661", 8, 95, 26, 40), "limp:b": ("394278d3", 8, 95, 30, 48),
}
# Gaits from the CMU database, where the man really covers ground: file, frames to search, cycle limits (60 fps).
TRAVEL = {"walk": ("35_01", 20, 160, 56, 76), "run": ("35_17", 12, 78, 34, 50), "sprint": ("09_01", 14, 66, 30, 46)}
# Other men's ways of doing the same: "gait:who". Which of them a soldier has: Soldier._own_gait.
# "even" makes one step like the other where the capture was too short or lopsided, "mirror" adds a copy
# with left and right swapped (":bm"), so that not everybody swings the same arm higher.
OTHERS = {
    "walk:b": ("02_01", 10, 165, 50, 80), "walk:c": ("16_15", 10, 225, 50, 84),
    "run:b": ("02_03", 8, 86, 34, 56, "mirror"), "run:c": ("16_35", 8, 80, 34, 56, "mirror"), "run:d": ("09_05", 8, 70, 30, 48, "mirror"),
    "sprint:b": ("09_05", 8, 70, 30, 48, "mirror"), "sprint:c": ("16_55", 14, 90, 28, 50, "even"),
    "crouch_walk:b": ("77_14", 60, 480, 40, 110, "even"),
}
# Braking from a run to a stand, and turning right round on the spot: file, first and last frame (60 fps).
# The game matches them to the distance and to the angle it needs (Soldier._brake, Soldier._about_turn).
ONCE = {"stop": ("16_08", 14, 100, "way"), "turn": ("91_26", 478, 566, "yaw")}
# Metres per cycle where the arms do the pulling, so that the legs do not tell.
STRIDE = {"crawl": .65}
# Standing or kneeling still: played back and forth. clip, first and last frame.
HOLDS = {
    "idle_a": ("fdc83a15", 0, 95), "idle_b": ("e682b18e", 0, 95), "idle_c": ("119cfc18", 0, 95), "idle_d": ("db4ebbcb", 0, 95),
    "nervous": ("69c3b45f", 0, 95), "kneel": ("9e1c2894", 0, 95), "squat": ("c6391acf", 0, 95), "duck": ("d659ce79", 0, 95),
    "stance": ("6dbd066b", 72, 95), "idle_e": ("64f4e02d", 0, 95), "idle_f": ("4350ab9c", 0, 95),
}
# A man waiting, from the CMU database: he shifts his weight, scratches, looks along the road. Each is played
# once, forwards, and flows into another (SoldierModel._wait). file, first and last frame (30 fps). His hips
# really travel here ("xz"); the game keeps the feet where they stand.
WAITS = {
    "wait_a": ("40_10", 0, 180), "wait_b": ("40_10", 552, 738), "wait_c": ("40_10", 1168, 1304), "wait_d": ("40_11", 0, 166),
    "wait_e": ("40_11", 616, 730), "wait_f": ("18_08", 50, 300), "wait_g": ("56_02", 108, 330), "wait_h": ("80_28", 0, 300),
}
# One movement from a pose to another. clip, first and last frame, seconds it takes in the game.
SHOTS = {
    "stand_kneel": ("2864407d", 8, 32, .5), "kneel_stand": ("a8eb2043", 38, 64, .5), "stand_prone": ("2dbd494d", 28, 60, .85),
    "run_prone": ("bb230489", 54, 95, .95), "kneel_prone": ("0d8ac28e", 32, 60, .7), "prone_kneel": ("0b36fb12", 46, 76, .8),
    "prone_stand": ("9f4dec53", 34, 80, 1.1), "vault": ("vault_low", 38, 110, 1.0), "vault:b": ("7ac450ce", 22, 88, 1.0),
}

# What soldiers do besides moving and shooting (scripts/units/soldier_acts.gd says when and how).
# name: (capture, first, last frame, seconds, options). Captures named NN_NN are from the CMU database
# (assets/animations/cmu_raw), the others are ours. Options: "turn" degrees he is turned so that the
# enemy is ahead of him (he may have his back to the wall); "loop" (shortest, longest cycle) for a gait;
# "steady" takes a turn out of the capture; "stride" metres per cycle
# when the feet do not tell; "mirror" adds a left-right copy, "swap" uses
# that copy instead.
SWAP = {"swap": 1}  # filmed with the right arm, which in the game holds the weapon
ACTS = {
    # signals
    "signal_halt": ("signal_halt", 40, 130, 2.6, SWAP), "signal_advance": ("signal_advance", 14, 68, 2.1, SWAP),
    "signal_rally": ("signal_rally", 18, 96, 2.8, SWAP), "signal_point": ("signal_point", 20, 100, 2.4, SWAP),
    "signal_spread": ("signal_spread", 14, 62, 2.0, {}), "signal_flank": ("signal_flank", 14, 62, 1.9, SWAP),
    "tap_shoulder": ("tap_shoulder", 60, 104, 1.2, SWAP),
    # cover
    "peek_over": ("peek_over", 24, 132, 0, {"face": "mean"}), "peek_quick": ("peek_quick", 24, 88, 0, {"face": "mean"}),
    "peek_side": ("peek_side", 14, 98, 0, {"mirror": 1}), "wall_hug": ("peek_side", 100, 143, 0, {}),
    "helmet_bait": ("helmet_bait", 8, 143, 5.5, {"face": "mean"}), "hunker": ("hunker", 26, 143, 0, {"face": "mean"}),
    "sit_cover": ("sit_cover", 40, 143, 0, {"turn": 180}),
    # Firing blind the arms follow the weapon, so only the ducked body counts.
    "blind_over": ("hunker", 60, 143, 0, {"face": "mean"}), "blind_side": ("blind_side", 100, 143, 0, {"face": "mean"}),
    "slide_cover": ("slide_cover", 26, 90, 1.3, {}), "dive_cover": ("dive_cover", 14, 96, 1.3, {}),
    "wall_sidestep": ("wall_sidestep", 0, 999, 0, {}),
    # loading
    "reload_bolt": ("reload_bolt", 0, 999, 0, {"face": "mean"}), "reload_stand": ("reload_bolt", 0, 999, 0, {"face": "mean"}),
    "reload_mag": ("reload_mag", 0, 999, 0, {"face": "mean"}), "reload_prone": ("reload_prone", 4, 140, 0, {}),
    "feed_belt": ("feed_belt", 4, 143, 0, {"face": "mean"}), "tube_load": ("tube_load", 20, 135, 0, {}),
    # grenades and charges
    "throw_stand": ("throw_stand", 45, 110, 0, {}), "throw_cover": ("throw_cover", 56, 124, 0, {}),
    "throw_prone": ("throw_prone", 24, 74, 0, {"steady": 1}), "throw_back": ("throw_back", 34, 88, 0, {}),
    "place_charge": ("place_charge", 14, 94, 0, {}),
    # hurt
    "hit_chest": ("hit_chest", 28, 116, 2.4, {}), "hit_leg": ("hit_leg", 14, 128, 3.2, {}), "hit_arm": ("hit_arm", 28, 84, 1.7, {}),
    "lie_hurt": ("lie_hurt", 0, 143, 0, {"face": "mean", "turn": 180}), "crawl_hurt": ("crawl_hurt", 6, 84, 0, {"loop": (34, 70), "stride": .55}),
    "dazed": ("dazed", 0, 999, 0, {"steady": 1}),
    "fall_back": ("fall_back", 28, 100, 1.5, {}), "fall_knees": ("fall_knees", 28, 100, 1.7, {}),
    "fall_spin": ("fall_spin", 22, 72, 1.1, {}), "fall_run": ("fall_run", 44, 92, 1.0, {}),
    # helping each other
    "bandage": ("bandage", 0, 999, 0, {"face": "mean"}), "drag_backward": ("drag_backward", 6, 143, 0, {"loop": (30, 70), "stride": .7}),
    "carry_sack": ("carry_sack", 62, 143, 0, {"loop": (24, 60)}), "boost": ("boost", 30, 104, 1.8, {}),
    # terrain and crews
    "dig": ("tube_load", 20, 60, 0, {}),  # only the kneeling; the spade leads the arms (SoldierModel._spade)
    "climb_high": ("climb_high", 52, 124, 1.4, {"steady": 1}), "drop_in": ("drop_in", 26, 104, 1.1, {}),
    "kick_door": ("kick_door", 20, 92, 1.4, {}), "hatch_out": ("hatch_out", 26, 100, 1.9, {}),
    "binoculars": ("binoculars", 0, 143, 0, {"face": "mean"}),
    # nerves and rest
    "give_up": ("give_up", 44, 122, 2.6, {}), "exhausted": ("exhausted", 26, 126, 0, {}),
    "scared": ("79_73", 20, 160, 0, {"face": "mean"}), "smoke_sit": ("smoke_sit", 0, 999, 0, {"face": "mean"}),
    "clean_rifle": ("clean_rifle", 0, 143, 0, {"face": "mean"}), "cold_hands": ("cold_hands", 8, 136, 0, {"face": "mean"}),
    "cold_shiver": ("80_41", 48, 240, 0, {"face": "mean"}), "drink": ("80_40", 62, 190, 0, {"face": "mean"}),
    "talk_a": ("14_04", 17, 103, 0, {"face": "mean"}), "talk_b": ("18_12", 20, 200, 0, {"face": "mean"}),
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


def read_bvh(path, fps=30.0):
    """A CMU motion capture file as the same joint positions read_glb gives. The head joints are placed
    from the head bone, so that retarget() finds eyes and ears where it expects them."""
    lines = open(path).read().split("\n")
    names, parent, offs, chans, stack = [], [], [], [], []
    k = 0
    while not lines[k].startswith("MOTION"):
        w = lines[k].split()
        if w and w[0] in ("ROOT", "JOINT", "End"):
            names.append(w[1] if w[0] != "End" else names[stack[-1]] + "_end")
            parent.append(stack[-1] if stack else -1)
            offs.append([0, 0, 0])
            chans.append([])
            stack.append(len(names) - 1)
        elif w and w[0] == "OFFSET":
            offs[stack[-1]] = [float(x) for x in w[1:4]]
        elif w and w[0] == "CHANNELS":
            chans[stack[-1]] = w[2:]
        elif w and w[0] == "}":
            stack.pop()
        k += 1
    dt = float(lines[k + 2].split()[-1])
    step = max(1, round(1 / dt / fps))
    data = np.array([[float(x) for x in l.split()] for l in lines[k + 3:] if l.strip()][1::step])  # frame 0 is a T-pose
    n, c = len(data), 0
    pos, rot = [], []
    for i in range(len(names)):
        local, move = np.repeat(np.eye(3)[None], n, 0), np.repeat(np.array(offs[i], float)[None], n, 0)
        for ch in chans[i]:
            v = data[:, c]
            c += 1
            axis = "XYZ".index(ch[0])
            if ch.endswith("position"):
                move[:, axis] += v
                continue
            a, b = (axis + 1) % 3, (axis + 2) % 3
            m = np.repeat(np.eye(3)[None], n, 0)
            m[:, a, a], m[:, a, b], m[:, b, a], m[:, b, b] = np.cos(np.radians(v)), -np.sin(np.radians(v)), np.sin(np.radians(v)), np.cos(np.radians(v))
            local = local @ m
        if parent[i] < 0:
            pos.append(move), rot.append(local)
        else:
            pos.append(pos[parent[i]] + (rot[parent[i]] @ move[:, :, None])[:, :, 0]), rot.append(rot[parent[i]] @ local)
    j = dict(zip(names, range(len(names))))
    s = 0.056444  # the files are in odd units; this makes a man of about 1.75 m
    out = {}
    for S, side in (("L", "Left"), ("R", "Right")):
        for a, b in (("Shoulder", "Arm"), ("Elbow", "ForeArm"), ("Wrist", "Hand"), ("Hip", "UpLeg"), ("Knee", "Leg"), ("Ankle", "Foot")):
            out[S + a] = pos[j[side + b]] * s
    out["Neck"] = pos[j["Neck1"]] * s
    head = rot[j["Head"]]
    at = pos[j["Head"]] * s
    for name, off in (("LEar", (.07, .05, 0)), ("REar", (-.07, .05, 0)), ("LEye", (.03, .06, .09)), ("REye", (-.03, .06, .09))):
        out[name] = at + head @ np.array(off)
    return 1 / dt / step, out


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


def travel_loop(name, first, last, pmin, pmax, fps=60.0):
    """One cycle of a gait out of a capture of a man who really covers ground. Besides the pose it
    gives how far he has moved at each frame and which feet stand on the ground: in the game the
    steps move the soldier, not the other way round."""
    fps, p = read_bvh(os.path.join(CMU, name + ".bvh"), fps)
    p = {k: smooth(v, 1.5) for k, v in p.items()}
    hip = (p["LHip"] + p["RHip"]) / 2
    leg = np.median(sum(np.linalg.norm(p[a] - p[b], axis=1) for a, b in (("LHip", "LKnee"), ("LKnee", "LAnkle"))))
    k = .84 / leg
    path = smooth(hip, 4 * fps / 60)
    way = unit((path[-1] - path[0]) * [1, 0, 1])
    # He faces the way he goes.
    a = np.arctan2(way[0], -way[2])
    turn = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
    rot = retarget(p)[0]
    rot = turned(rot, yaw_of(mat(rot["pelvis"]) @ mat(rot["spine"]) @ mat(rot["chest"])).mean())
    gone = -(hip @ turn.T)[:, 2] * k
    feet = feet_of(rot)
    y = hip[:, 1] * k
    y = y - np.percentile(np.minimum(feet[0][:, 1], feet[1][:, 1]) + y, 8) + RADIUS["foot_l"]
    legs = np.concatenate([rot[b] for b in ("pelvis", "spine", "thigh_l", "shin_l", "thigh_r", "shin_r")], 1)
    m = 8
    best = (9., 0, 0)
    for n in range(pmin, pmax + 1):
        for a in range(max(first, m), min(last, len(y) - 1) - n):
            best = min(best, (np.abs(legs[a - m:a + 1] - legs[a - m + n:a + n + 1]).mean() + abs(gone[a + n] - gone[a + n - 1] - gone[a + 1] + gone[a]) * .5, a, n))
    e, a, n = best
    w = np.zeros(n)
    w[n - m:] = np.arange(1, m + 1) / (m + 1)
    rot = {b: slerpish(q[a:a + n], q[a - n:a] if a >= n else q[np.arange(a - n, a).clip(0)], w) for b, q in rot.items()}
    y = y[a:a + n] * (1 - w) + y[np.arange(a - n, a).clip(0)] * w
    step = np.diff(gone)[a:a + n]
    return fps, finish_loop(rot, y, step) + ("seam %.3f at %d+%d" % (e, a, n),)


def once(name, first, last, kind, fps=60.0):
    """A movement played through once that covers ground (adv, as in a gait) or an angle (yaw, 0..1)."""
    fps, p = read_bvh(os.path.join(CMU, name + ".bvh"), fps)
    p = {k: smooth(v, 1.5) for k, v in p.items()}
    hip = (p["LHip"] + p["RHip"]) / 2
    leg = np.median(sum(np.linalg.norm(p[a] - p[b], axis=1) for a, b in (("LHip", "LKnee"), ("LKnee", "LAnkle"))))
    k = .84 / leg
    rot = retarget(p)[0]
    yaw = smooth(np.unwrap(yaw_of(mat(rot["pelvis"])))[:, None], 4)[:, 0]
    path = smooth(hip, 4)
    way = unit((path[last] - path[first]) * [1, 0, 1])
    a = np.arctan2(way[0], -way[2])
    gone = (hip @ way) * k
    rot = turned(rot, yaw if kind == "yaw" else yaw[first:last + 1].mean())
    feet = feet_of(rot)
    y = hip[:, 1] * k
    y = y - np.percentile(np.minimum(feet[0][:, 1], feet[1][:, 1]) + y, 8) + RADIUS["foot_l"]
    con = np.zeros(len(y), int)
    ground = np.minimum(p["LAnkle"][:, 1], p["RAnkle"][:, 1])
    for bit, f in ((1, p["LAnkle"]), (2, p["RAnkle"])):
        v = np.linalg.norm(np.gradient(f[:, [0, 2]], axis=0), axis=1) * k * fps
        con += bit * ((v < .55) & ((f[:, 1] - ground) * k < .05))
    s = slice(first, last + 1)
    rot, y, con = {b: q[s] for b, q in rot.items()}, y[s], con[s]
    step = np.maximum(np.diff(gone)[s], 0) if kind == "way" else np.zeros(len(y))
    out = gait(rot, y, step, con, fps)
    other = gait(mirrored(rot), y, step, (con & 1) * 2 + (con >> 1), fps)
    if kind == "yaw":
        part = np.maximum.accumulate((yaw[s] - yaw[first]) / (yaw[last] - yaw[first])).clip(0, 1)
        for o in (out, other):
            o["yaw"] = np.round(part * 10000).astype(int).tolist()
    print("once %-10s %.2f m, %.0f deg in %.2f s, %.2f -> %.2f m/s, on the ground %s" % (name, step.sum(), np.degrees(yaw[last] - yaw[first]), len(y) / fps, step[:5].mean() * fps, step[-5:].mean() * fps, "".join(map(str, con[::4]))))
    for o in (out, other):
        o["cyclic"] = False
    return out, other


def fits_at(clip, loop):
    """The phase of a gait that looks most like the first frame of a clip."""
    n = len(loop["q"]) // loop["frames"]
    a, b = np.array(clip["q"][:n]).reshape(-1, 4), np.array(loop["q"]).reshape(loop["frames"], -1, 4)
    legs = [i for i, x in enumerate(BONES) if x[0].startswith(("thigh", "shin"))]
    near = 1 - np.abs((a[None] * b).sum(2) / np.linalg.norm(a, axis=1) / np.linalg.norm(b, axis=2))
    e = near[:, legs].sum(1)
    return round(float(np.argmin(e)) / loop["frames"], 3), float(e.min())


def finish_loop(rot, y, step=None):
    """Turns a cycle so that it begins with the left foot furthest ahead, and works out its ground contact.
    step: metres forward per frame, taken from the standing foot when the capture stayed in place."""
    f = feet_of(rot)
    h = np.stack([f[0][:, 1] + y, f[1][:, 1] + y])
    z = np.stack([f[0][:, 2], f[1][:, 2]])
    back = np.roll(z, -1, 1) - z
    if step is None:
        low = np.argmin(h, 0)
        step = back[low, np.arange(len(y))]
        step = np.where(step > 0, step, np.nan)
        step = np.where(np.isnan(step), np.nanmedian(step), step)
        step = smooth(np.tile(step, 3)[:, None], 1.5)[len(y):2 * len(y), 0]
    # A foot stands while it goes back about as fast as he goes forward, near the ground.
    ground = h.min(1, keepdims=True)
    con = (np.abs(back - step) < .3 * step.mean()) & (h < ground + .045)
    start = int(np.argmin(z[0]))
    rot = {k: np.roll(q, -start, 0) for k, q in rot.items()}
    con, step = np.roll(con, -start, 1), np.roll(step, -start)
    bits = (con[0] * 1 + con[1] * 2).astype(int)
    return rot, np.roll(y, -start), step, bits


def gait(rot, y, step, bits, fps):
    """Everything the game needs to walk on a loop: adv is the way covered up to each frame, in 0.1 mm."""
    adv = np.concatenate([[0], np.cumsum(step)])
    return dict(pack(rot, y, fps), stride=round(float(adv[-1]), 4), cyclic=True, adv=np.round(adv * 10000).astype(int).tolist(), con=bits.tolist())


def mirrored(rot):
    """The same movement with left and right swapped."""
    other = lambda k: k[:-1] + {"l": "r", "r": "l"}[k[-1]] if k[-2:] in ("_l", "_r") else k
    return {other(k): q * [1, -1, -1, 1] for k, q in rot.items()}


def evened(rot, y, step, bits):
    """Both steps of a cycle the same: the mean of the loop and of its mirror image half a cycle later."""
    n = len(y) // 2 * 2
    at = np.linspace(0, len(y), n, endpoint=False)
    i, w = at.astype(int), at - at.astype(int)
    j = (i + 1) % len(y)
    rot = {k: slerpish(q[i], q[j], w) for k, q in rot.items()}
    y, step = y[i] * (1 - w) + y[j] * w, (step[i] * (1 - w) + step[j] * w) * len(y) / n
    half = lambda a: np.roll(a, n // 2, 0)  # noqa: E731
    other = {k: half(q) for k, q in mirrored(rot).items()}
    rot = {k: slerpish(q, other[k], np.full(n, .5)) for k, q in rot.items()}
    return finish_loop(rot, (y + half(y)) / 2, (step + half(step)) / 2)


def cut_act(rot, y, fps, a, b, secs, opt):
    if "swap" in opt:
        rot = mirrored(rot)
    if "loop" in opt:
        rot, y, stride, note = make_loop(rot, y, a, b, *opt["loop"])
        stride = opt.get("stride", stride)
        return gait(rot, y, np.full(len(y), stride / len(y)), np.zeros(len(y), int), fps)
    b = min(b, len(y) - 1)
    rot, y = {k: q[a:b + 1] for k, q in rot.items()}, y[a:b + 1]
    g = mat(rot["pelvis"]) @ mat(rot["spine"]) @ mat(rot["chest"])
    # Facing ahead where the act begins (or ends, or on average); what he turns within it is part of it.
    yaw = yaw_of(g)
    ref = {"start": yaw[0], "end": yaw[-1], "mean": yaw.mean()}[opt.get("face", "start")]
    if "steady" in opt:  # the capture turned him round, the man did not
        ref = np.linspace(yaw[0], yaw[-1], len(yaw))
    rot = turned(rot, ref + np.radians(opt.get("turn", 0)))
    # 20 pictures a second are plenty: the game blends between them.
    n = max(2, round((len(y) - 1) / fps * 20) + 1)
    t = np.linspace(0, len(y) - 1, n)
    i = np.minimum(t.astype(int), len(y) - 2)
    rot = {k: slerpish(q[i], q[i + 1], t - i) for k, q in rot.items()}
    return dict(pack(rot, y[i] * (1 - (t - i)) + y[i + 1] * (t - i), 20.0), secs=round(secs or (len(y) - 1) / fps, 2))


def main():
    clips, parts = {}, {}
    for f in sorted(glob.glob(os.path.join(RAW, "*.glb"))):
        name = os.path.basename(f)[:-4]
        fps, p = read_glb(f)
        rot, y, tilt, feet = retarget(p)
        if any(name == v[0] for t in (ACTS, LOOPS, SHOTS) for v in t.values()):
            parts[name] = (rot, y, fps)
        else:
            clips[name] = pack(rot, y, fps)
            parts[name.replace("_1080p", "")[-8:]] = (rot, y, fps)
        print("%-42s %3d fr %4.1f fps  lean %3d..%3d deg  hip %.2f..%.2f  foot %.2f..%.2f" % (
            name[:42].encode("ascii", "replace").decode(), len(y), fps, tilt.min(), tilt.max(), y.min(), y.max(), feet.min(), feet.max()))
    save(OUT, "clips", clips)
    moves, parts_loop = {}, {}
    for name, (cid, a, b, lo, hi) in LOOPS.items():
        rot, y, fps = parts[cid]
        rot, y, stride, note = make_loop(rot, y, a, b, lo, hi)
        if name in ("crawl",):
            step, bits = np.full(len(y), STRIDE[name] / len(y)), np.zeros(len(y), int)
        else:
            rot, y, step, bits = finish_loop(rot, y)
        parts_loop[name] = (rot, y, step, fps)
        moves[name] = gait(rot, y, step, bits, fps)
        print("loop %-12s %s" % (name, note))
    for name, spec in TRAVEL.items():
        fps, (rot, y, step, bits, note) = travel_loop(*spec)
        moves[name] = gait(rot, y, step, bits, fps)
        print("travel %-9s %s, %.2f m in %.2f s = %.2f m/s, on the ground L %.0f%% R %.0f%%" % (name, note, step.sum(), len(y) / fps, step.sum() * fps / len(y),
              100 * np.mean(bits & 1 > 0), 100 * np.mean(bits & 2 > 0)))
    for name, spec in OTHERS.items():
        fps, (rot, y, step, bits, note) = travel_loop(*spec[:5])
        if "even" in spec:
            rot, y, step, bits = evened(rot, y, step, bits)
        moves[name] = gait(rot, y, step, bits, fps)
        if "mirror" in spec:
            moves[name + "m"] = gait(*finish_loop(mirrored(rot), y, step), fps)
        print("other %-13s %s, %.2f m, %.2f cycles/s, on the ground L %.0f%% R %.0f%%" % (name, note, step.sum(), fps / len(y), 100 * np.mean(bits & 1 > 0), 100 * np.mean(bits & 2 > 0)))
    moves["limp:m"] = gait(*finish_loop(mirrored(parts_loop["limp"][0]), *parts_loop["limp"][1:3]), parts_loop["limp"][3])
    moves["limp:bm"] = gait(*finish_loop(mirrored(parts_loop["limp:b"][0]), *parts_loop["limp:b"][1:3]), parts_loop["limp:b"][3])
    for name, spec in ONCE.items():
        moves[name], moves[name + "_m"] = once(*spec)
        for n in (name, name + "_m") if name == "stop" else ():
            moves[n]["from"], e = fits_at(moves[n], moves["run"])
            print("   %s follows the run at %.2f (off by %.3f)" % (n, moves[n]["from"], e))
    for name, (cid, a, b, *secs) in list(HOLDS.items()) + list(SHOTS.items()):
        rot, y, fps = parts[cid]
        rot, y = {k: q[a:b + 1] for k, q in rot.items()}, y[a:b + 1]
        yaw = yaw_of(mat(rot["pelvis"]) @ mat(rot["spine"]) @ mat(rot["chest"]))
        # A movement must begin and end facing ahead; a hold only on average.
        rot = turned(rot, np.linspace(yaw[0], yaw[-1], len(y)) if secs else yaw.mean())
        moves[name] = pack(rot, y, fps)
        if name[:5] == "idle_":
            moves[name + "m"] = pack(mirrored(rot), y, fps)
        if secs:
            moves[name]["secs"] = secs[0]
        print("%-17s turned %d..%d deg, hip %.2f -> %.2f" % (name, np.degrees(yaw[0]), np.degrees(yaw[-1]), y[0], y[-1]))
    for name, (cid, a, b, secs, opt) in ACTS.items():
        if cid[2:3] == "_" and cid not in parts:
            fps, p = read_bvh(os.path.join(CMU, cid + ".bvh"))
            parts[cid] = retarget(p)[:2] + (fps,)
        rot, y, fps = parts[cid]
        moves[name] = cut_act(rot, y, fps, a, b, secs, opt)
        if "mirror" in opt:
            moves[name + "_m"] = cut_act(mirrored(rot), y, fps, a, b, secs, dict(opt, turn=-opt.get("turn", 0)))
    moves.update(waits())
    save(OUT_MOVES, "moves", moves)


def waits():
    out = {}
    for name, (cid, a, b) in WAITS.items():
        fps, p = read_bvh(os.path.join(CMU, cid + ".bvh"))
        p = {k: v[max(0, a - 10):b + 11] for k, v in p.items()}
        rot, y, *_ = retarget(p)
        hip = smooth((p["LHip"] + p["RHip"]) / 2, 3.0)
        right = p["RHip"] - p["LHip"] + p["RShoulder"] - p["LShoulder"]
        ang = np.arctan2(right[:, 2], right[:, 0])  # the same turn retarget() gave him
        t = np.arctan2(np.sin(ang).mean(), np.cos(ang).mean())
        xz = np.stack([hip[:, 0] * np.cos(t) + hip[:, 2] * np.sin(t), -hip[:, 0] * np.sin(t) + hip[:, 2] * np.cos(t)], 1)
        xz -= (xz.min(0) + xz.max(0)) / 2
        s = slice(min(a, 10), min(a, 10) + b - a + 1, 2)  # 15 pictures a second
        rot, y, xz = {k: q[s] for k, q in rot.items()}, y[s], xz[s]
        flip = lambda v, m: np.round(v * [m, 1] * 10000).astype(int).ravel().tolist()  # noqa: E731
        out[name] = dict(pack(rot, y, fps / 2), xz=flip(xz, 1))
        out[name + "m"] = dict(pack(mirrored(rot), y, fps / 2), xz=flip(xz, -1))
        print("%-8s %4.1f s, hips travel %.2f x %.2f m" % (name, len(y) / fps * 2, *np.ptp(xz, axis=0)))
    return out


def pack(rot, y, fps):
    q = np.concatenate([rot[b[0]] for b in BONES], 1)
    return {"fps": round(fps, 3), "frames": len(y), "q": np.round(q * 10000).astype(int).ravel().tolist(), "y": np.round(y * 10000).astype(int).tolist()}


def save(path, key, data):
    json.dump({"bones": [b[0] for b in BONES], key: data}, open(path, "w", encoding="utf-8"), separators=(",", ":"), ensure_ascii=False)
    print(len(data), key + ",", os.path.getsize(path) // 1024, "KB")


if __name__ == "__main__":
    if "--waits" in sys.argv:  # only these, into the file that is there
        d = json.load(open(OUT_MOVES, encoding="utf-8"))
        save(OUT_MOVES, "moves", dict(d["moves"], **waits()))
    else:
        main()
