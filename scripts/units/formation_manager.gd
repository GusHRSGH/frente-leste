class_name FormationManager
extends RefCounted
## Tactical squad formation solver with 6 distinct military formations:
##   - LINE           : open firing line covering a wide front
##   - WEDGE          : V-shaped assault wedge (leader at point, flanks echeloned back)
##   - COLUMN         : staggered double file for roads and narrow passages
##   - STAGGERED_FILE : zigzag open-field advance
##   - SKIRMISH       : wide organic dispersion against artillery
##   - COVER_ARC      : slots distributed along nearby walls/fences/craters facing the threat
##
## Every soldier gets an individual slot offset + subtle organic jitter (never a rigid grid),
## a distinct spatial role (leader sets pace, flanks watch ±55°, rear watches back), and
## individual human reaction delay (0.10s–0.45s).

enum Kind {
	LINE,
	WEDGE,
	COLUMN,
	STAGGERED_FILE,
	SKIRMISH,
	COVER_ARC,
}

const NAMES := {
	Kind.LINE: "LINE",
	Kind.WEDGE: "WEDGE",
	Kind.COLUMN: "COLUMN",
	Kind.STAGGERED_FILE: "STAGGERED FILE",
	Kind.SKIRMISH: "SKIRMISH",
	Kind.COVER_ARC: "COVER ARC",
}


static func next_kind(cur: int) -> int:
	return (cur + 1) % 6


static func kind_name(k: int) -> String:
	return str(NAMES.get(k, "WEDGE"))


## Picks a sensible contextual formation when the player hasn't manually forced one.
static func choose_contextual(order_mode: String, on_road: bool, has_drag_line: bool, squad_id: int) -> int:
	if has_drag_line:
		return Kind.LINE
	if on_road:
		return Kind.COLUMN
	if order_mode == "cover" or order_mode == "defend":
		return Kind.COVER_ARC
	if order_mode == "assault" or order_mode == "attack":
		return Kind.WEDGE
	if order_mode == "tactical" or order_mode == "slow":
		return Kind.STAGGERED_FILE
	if order_mode == "sprint":
		return Kind.SKIRMISH
	# Default variety across squads so two squads don't look like identical clones
	var defaults := [Kind.WEDGE, Kind.LINE, Kind.STAGGERED_FILE, Kind.SKIRMISH]
	return defaults[absi(squad_id) % defaults.size()]


## Computes individual destination slots, watch directions and human reaction delays.
## Returns Dictionary: { soldier_node: { "pos": Vector3, "watch": Vector3, "delay": float, "formation": int } }
static func compute_slots(men: Array, center: Vector3, forward: Vector3, kind: int,
		spacing: float = 2.8, cover_map = null, rng_seed: int = 0) -> Dictionary:
	var out: Dictionary = {}
	var n := men.size()
	if n == 0:
		return out

	var fwd := Vector3(forward.x, 0.0, forward.z)
	if fwd.length_squared() < 0.001:
		fwd = Vector3(1.0, 0.0, 0.0)
	fwd = fwd.normalized()
	var right := Vector3(-fwd.z, 0.0, fwd.x)

	# For LINE (especially RMB drag lines), sort soldiers left-to-right along `right` so nobody crosses paths!
	# For other formations, put the squad leader (officer/NCO) first so the leader takes the command slot.
	var ordered: Array = men.duplicate()
	if kind == Kind.LINE:
		ordered.sort_custom(func(a, b): return a.global_position.dot(right) < b.global_position.dot(right))
	else:
		ordered.sort_custom(func(a, b):
			var a_lead := 1 if ("role" in a and (a.role == "officer" or a.role == "leader")) else 0
			var b_lead := 1 if ("role" in b and (b.role == "officer" or b.role == "leader")) else 0
			if a_lead != b_lead:
				return a_lead > b_lead
			return int(a.get_instance_id()) < int(b.get_instance_id())
		)

	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed if rng_seed != 0 else int(absf(center.x * 37.0 + center.z * 91.0) * 10.0) + kind * 7919 + n * 13

	# Pre-collect cover spots for COVER_ARC
	var cover_pts: Array = []
	if kind == Kind.COVER_ARC and cover_map != null and cover_map.has_method("nearest_free"):
		for i in range(n):
			var probe := center + right * ((float(i) - float(n - 1) * 0.5) * spacing * 0.9)
			var spot = cover_map.nearest_free(probe, center + fwd * 30.0, 9.0)
			if spot != null and "pos" in spot:
				cover_pts.append(spot.pos)

	for i in range(n):
		var s = ordered[i]
		var is_leader := (i == 0)
		var local_x := 0.0
		var local_z := 0.0  # positive = forward, negative = behind center
		var watch_ang := 0.0

		match kind:
			Kind.LINE:
				var half := float(n - 1) * 0.5
				local_x = (float(i) - half) * spacing
				local_z = -absf(float(i) - half) * 0.16 + rng.randf_range(-0.35, 0.35)
				if i == 0:
					watch_ang = 0.0
				elif i == n - 1:
					watch_ang = 0.45
				elif i == 1:
					watch_ang = -0.45
				else:
					watch_ang = rng.randf_range(-0.22, 0.22)

			Kind.WEDGE:
				if i == 0:
					local_x = 0.0
					local_z = spacing * 0.85
					watch_ang = 0.0
				else:
					var rank := int((i + 1) / 2)
					var side := -1.0 if (i % 2 == 1) else 1.0
					local_x = side * float(rank) * spacing * 0.85
					local_z = spacing * 0.85 - float(rank) * spacing * 0.78
					watch_ang = side * (0.55 if rank < 3 else 0.95)
					if i == n - 1 and n >= 5:
						watch_ang = PI  # rear security

			Kind.COLUMN:
				var row := i / 2
				var side := -1.0 if (i % 2 == 0) else 1.0
				local_x = side * (spacing * 0.42)
				local_z = (float(n) * 0.25 - float(row)) * (spacing * 0.75) - (0.45 if side > 0.0 else 0.0)
				watch_ang = 0.0 if i == 0 else (PI if i == n - 1 else side * 1.15)

			Kind.STAGGERED_FILE:
				var side := -1.0 if (i % 2 == 0) else 1.0
				local_x = side * spacing * 0.68
				local_z = (float(n - 1) * 0.5 - float(i)) * (spacing * 0.68)
				watch_ang = 0.0 if i == 0 else (PI if i == n - 1 else side * 0.78)

			Kind.SKIRMISH:
				var ring_i := 0 if i == 0 else (1 + (i - 1) / 5)
				var ang := float(i) * 2.399963 + rng.randf_range(-0.28, 0.28)
				var rad := 0.0 if i == 0 else spacing * (0.95 + float(ring_i) * 0.75) * rng.randf_range(0.82, 1.18)
				local_x = cos(ang) * rad
				local_z = sin(ang) * rad * 0.85
				watch_ang = clampf(atan2(local_x, maxf(0.2, local_z + 2.0)), -1.4, 1.4)

			Kind.COVER_ARC:
				if i < cover_pts.size():
					var cp: Vector3 = cover_pts[i]
					var rel := cp - center
					local_x = rel.dot(right)
					local_z = rel.dot(fwd)
					watch_ang = clampf(local_x * 0.06, -0.65, 0.65)
				else:
					var frac := (float(i) / maxf(1.0, float(n - 1))) - 0.5
					var arc_a := frac * 1.45
					var arc_r := spacing * maxf(1.4, float(n) * 0.38)
					local_x = sin(arc_a) * arc_r
					local_z = (cos(arc_a) - 0.75) * arc_r
					watch_ang = arc_a * 0.85

		# Organic human jitter so the squad never looks like a mathematical grid
		var jx := rng.randf_range(-0.32, 0.32) if not is_leader else rng.randf_range(-0.12, 0.12)
		var jz := rng.randf_range(-0.32, 0.32) if not is_leader else rng.randf_range(-0.12, 0.12)
		var world_pos := center + right * (local_x + jx) + fwd * (local_z + jz)
		var watch_dir := fwd.rotated(Vector3.UP, watch_ang).normalized()

		# Leader steps off first; squadmates react with staggered 0.10s..0.45s human delay
		var delay := rng.randf_range(0.0, 0.06) if is_leader else clampf(0.10 + float(i) * 0.045 + rng.randf_range(0.0, 0.09), 0.10, 0.45)

		out[s] = {
			"pos": world_pos,
			"watch": watch_dir,
			"delay": delay,
			"formation": kind,
		}
	return out
