class_name ClipLibrary
extends RefCounted
## Captured movements as poses for the game's soldier skeleton.
## data/anim_clips.json is made by tools/retarget_clips.py from the raw captures: one local
## rotation per bone and frame, plus the pelvis height that keeps the body on the ground.

const PATH := "res://data/anim_clips.json"  # every clip whole, for the studio
const MOVES := "res://data/anim_moves.json"  # the pieces the battle plays
const MAIN_BONES := 19
const BodyMesh := preload("res://scripts/units/body_mesh.gd")

static var _clips := {}
static var _bones: Array = []  # skeleton index of each bone in the file


static var _moves := {}
static var _moves_raw := {}
static var _moves_index: Array = []


## A piece the battle plays: {frames, fps, stride, secs, q: [frame][bone index] Quaternion, y: [frame] pelvis height}.
static func move(name: String) -> Dictionary:
	if _moves.has(name):
		return _moves[name]
	if _moves_raw.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(MOVES))
		if not d is Dictionary:
			push_error("[ClipLibrary] cannot read %s" % MOVES)
			return {}
		var index := {}
		var table: Array = BodyMesh.bone_table()
		for i in range(table.size()):
			index[table[i][0]] = i
		for b in d["bones"]:
			_moves_index.append(index[b])
		_moves_raw = d["moves"]
	# Each piece is unpacked the first time someone needs it.
	var n := _moves_index.size()
	var c: Dictionary = _moves_raw[name]
	var raw := PackedFloat32Array(c["q"])
	var frames: Array = []
	var ys := PackedFloat32Array()
	for f in range(int(c["frames"])):
		var pose: Array = []
		pose.resize(MAIN_BONES)
		pose.fill(Quaternion())
		for b in range(n):
			pose[_moves_index[b]] = _quat(raw, (f * n + b) * 4)
		frames.append(pose)
		ys.append(float(c["y"][f]) * 0.0001)
	_moves[name] = {"frames": frames.size(), "fps": float(c["fps"]), "stride": float(c.get("stride", 0.0)), "secs": float(c.get("secs", 0.0)),
		"cyclic": bool(c.get("cyclic", false)), "q": frames, "y": ys}
	if c.has("xz"):
		var xz := PackedVector2Array()
		for i in range(frames.size()):
			xz.append(Vector2(c["xz"][i * 2], c["xz"][i * 2 + 1]) * 0.0001)
		_moves[name]["xz"] = xz
	if c.has("adv"):
		var adv := PackedFloat32Array(c["adv"])
		for i in range(adv.size()):
			adv[i] *= 0.0001
		_moves[name]["adv"] = adv
		_moves[name]["con"] = PackedInt32Array(c["con"])
		_moves[name]["cycle"] = frames.size() / float(c["fps"])
		_moves[name]["from"] = float(c.get("from", 0.0))  # the phase of the run it follows on from
		if c.has("yaw"):
			var yaw := PackedFloat32Array(c["yaw"])
			for i in range(yaw.size()):
				yaw[i] *= 0.0001
			_moves[name]["yaw"] = yaw
	return _moves[name]


## The kind of movement a clip is: "run:bm" is another man's "run".
static func kind(name: String) -> String:
	return name.get_slice(":", 0)


## Metres (for a man of full size) a gait has covered at phase u, counting whole cycles.
static func way(m: Dictionary, u: float) -> float:
	var adv: PackedFloat32Array = m["adv"]
	var n := adv.size() - 1
	var whole := floorf(u)
	var f := (u - whole) * n
	var a := mini(int(f), n - 1)
	return whole * adv[n] + lerpf(adv[a], adv[a + 1], f - a)


## How much of the turn is done at u (0..1), as a share of the whole.
static func turned(m: Dictionary, u: float) -> float:
	var yaw: PackedFloat32Array = m["yaw"]
	var f := clampf(u, 0.0, 1.0) * (yaw.size() - 1)
	var a := mini(int(f), yaw.size() - 2)
	return lerpf(yaw[a], yaw[a + 1], f - a)


## Does this foot (0 left, 1 right) stand on the ground at phase u?
static func stands(m: Dictionary, u: float, foot: int) -> bool:
	var con: PackedInt32Array = m["con"]
	return con[int(fposmod(u, 1.0) * con.size()) % con.size()] & (1 << foot) != 0


## Seconds a movement takes in the game.
static func secs(name: String) -> float:
	var m := move(name)
	return float(m["secs"]) if float(m["secs"]) > 0.0 else (int(m["frames"]) - 1) / float(m["fps"])


static func _load() -> void:
	if not _clips.is_empty():
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not d is Dictionary:
		push_error("[ClipLibrary] cannot read %s" % PATH)
		return
	var index := {}
	var table: Array = BodyMesh.bone_table()
	for i in range(table.size()):
		index[table[i][0]] = i
	for b in d["bones"]:
		_bones.append(index[b])
	for n in d["clips"]:
		var c: Dictionary = d["clips"][n]
		_clips[n] = {"fps": float(c["fps"]), "frames": int(c["frames"]), "length": (int(c["frames"]) - 1) / float(c["fps"]),
			"q": PackedFloat32Array(c["q"]), "y": PackedFloat32Array(c["y"])}


static func files() -> Array:
	_load()
	var out := _clips.keys()
	out.sort()
	return out


## {fps, frames, length (seconds), q, y}; empty if there is no such clip.
static func clip(name: String) -> Dictionary:
	_load()
	return _clips.get(name, {})


## Pose at time t: {rot: {bone index: Quaternion}, pelvis: Vector3 or null}.
static func sample(name: String, t: float) -> Dictionary:
	var c := clip(name)
	var out := {"rot": {}, "pelvis": null}
	if c.is_empty():
		return out
	var f := clampf(t * c["fps"], 0.0, c["frames"] - 1.0)
	var a := int(f)
	var b := mini(a + 1, c["frames"] - 1)
	var w := f - a
	var n := _bones.size()
	for k in range(n):
		out["rot"][_bones[k]] = _quat(c["q"], (a * n + k) * 4).slerp(_quat(c["q"], (b * n + k) * 4), w)
	out["pelvis"] = Vector3(0.0, lerpf(c["y"][a], c["y"][b], w) * 0.0001, 0.0)
	return out


static func _quat(q: PackedFloat32Array, i: int) -> Quaternion:
	return Quaternion(q[i], q[i + 1], q[i + 2], q[i + 3]).normalized()


static func blend(a: Dictionary, b: Dictionary, w: float) -> Dictionary:
	var out := {"rot": {}, "pelvis": null}
	for k in a["rot"]:
		out["rot"][k] = (a["rot"][k] as Quaternion).slerp(b["rot"].get(k, Quaternion()), w)
	if a["pelvis"] != null and b["pelvis"] != null:
		out["pelvis"] = (a["pelvis"] as Vector3).lerp(b["pelvis"], w)
	return out
