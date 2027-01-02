class_name Structures
extends Node3D
## Every destructible thing on the map: houses, barns, fences, sandbags, wire.
## Explosions break pieces, tanks flatten fences and low walls, straw roofs burn,
## and a house that loses enough walls caves in. Whatever changes is fed back into the
## walkability grids and the cover map, so soldiers and tanks see the new ground.

const CELL := 4.0  # spatial index for pieces
const ROOF_HIDE_DIST := 48.0

## Hit points per kind of piece (a 37 mm HE shell on the wall does ~450).
const HP := {
	"clay": 1300.0, "log": 1500.0, "brick": 2000.0, "plank": 380.0, "wattle": 150.0,
	"stone": 1100.0, "sandbag": 1700.0, "wire": 160.0, "hedgehog": 99999.0, "straw": 260.0,
	"thatch": 900.0, "roof": 1100.0, "rubble": 99999.0, "trunk": 700.0, "stove": 2500.0,
	"earth": 2600.0, "wreck": 99999.0, "well": 900.0,
	"pine": 520.0, "spruce": 460.0, "birch": 340.0, "sapling": 220.0, "deadwood": 2400.0, "logpile": 3500.0,
}
## How much a rifle or MG bullet does to each kind (most walls shrug it off).
const BULLET := {"plank": 6.0, "wattle": 9.0, "straw": 5.0, "wire": 1.5}

var battle
var grid
var terrain
var material: Material
const TEX_DIR := "res://assets/textures/world/"
const STRUCT_SHADER := """
shader_type spatial;
render_mode cull_back, depth_draw_opaque;
uniform sampler2D tex_clay : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_log : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_brick : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_thatch : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_wood : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_earth : source_color, filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
varying vec3 wnorm;
varying float lpos_y;

float h21s(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}
vec3 triplanar(sampler2D t, vec3 p, vec3 n, float scale) {
	vec3 w = pow(max(abs(n), vec3(0.0001)), vec3(4.0));
	w /= max(w.x + w.y + w.z, 0.0001);
	return texture(t, p.zy * scale).rgb * w.x
		+ texture(t, p.xz * scale).rgb * w.y
		+ texture(t, p.xy * scale).rgb * w.z;
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	lpos_y = VERTEX.y;
}
void fragment() {
	vec3 vc = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	vec3 n = normalize(wnorm);
	float horiz = step(0.62, abs(n.y));
	// Uniform MaterialStandard texel density (0.36 walls / 0.40 roofs)
	vec3 wall_tex = triplanar(tex_log, wpos, n, 0.36);
	float bright = max(vc.r, max(vc.g, vc.b));
	if (bright > 0.55 && min(vc.r, min(vc.g, vc.b)) > 0.45) {
		wall_tex = triplanar(tex_clay, wpos, n, 0.34);
	} else if (vc.r > vc.g * 1.35 && vc.r > vc.b * 1.45) {
		wall_tex = triplanar(tex_brick, wpos, n, 0.38);
	}
	vec3 roof_tex = triplanar(tex_wood, wpos, n, 0.40);
	if (vc.r > vc.b * 1.4 && vc.g > vc.b * 1.2 && bright > 0.16) {
		roof_tex = triplanar(tex_thatch, wpos, n, 0.40);
	} else if (bright < 0.18) {
		roof_tex = triplanar(tex_earth, wpos, n, 0.35);
	}
	vec3 tex = mix(wall_tex, roof_tex, horiz);
	float luma = dot(tex, vec3(0.299, 0.587, 0.114));
	vec3 grain = mix(vec3(1.0), tex / max(luma, 0.25) * (0.75 + 0.5 * luma), 0.68);

	// Ground-contact AO/grime at wall base + subtle weathering streaks + per-building tint variation
	float base_ao = mix(0.70, 1.0, smoothstep(0.0, 0.95, max(0.0, lpos_y)));
	float streak = 1.0 - 0.10 * h21s(floor(vec2(wpos.x * 2.2 + wpos.z * 2.2, 1.0))) * (1.0 - horiz);
	float damp = 1.0 - 0.12 * h21s(floor(wpos.xz * 0.45)) * horiz;
	float bld_var = 0.92 + 0.16 * h21s(floor(wpos.xz * 0.12));

	vec3 final_col = vc * grain * base_ao * streak * damp * bld_var;
	ALBEDO = clamp(final_col, vec3(0.045), vec3(0.80));
	ROUGHNESS = mix(0.89, 0.94, horiz);
	SPECULAR = 0.14;
}
"""
var buildings: Array = []
var _cells := {}
var _rng := RandomNumberGenerator.new()
var _pending: Array = []  # cover map rebuilds, waiting for the physics server
var _roof_t := 0.0
var _fire_t := 0.0
var destroyed_pieces := 0
var collapsed_houses := 0
var craters_dug := 0
## Only the generated maps dig new craters (the old maps' houses are not pieces).
var dig_craters := false
var _burning: Array = []


func setup(b, nav_grid, ground, seed_v: int) -> void:
	battle = b
	grid = nav_grid
	terrain = ground
	_rng.seed = seed_v
	name = "Structures"
	material = _make_material()


func _make_material() -> Material:
	return MaterialLibrary.build_structures_shader_material()


func hp_for(kind: String) -> float:
	return float(HP.get(kind, 1000.0))


func new_building(kind: String, centre: Vector3) -> Building:
	var b := Building.new()
	add_child(b)
	b.setup(self, kind, centre)
	buildings.append(b)
	return b


func register_piece(b: Building, idx: int) -> void:
	var p: Dictionary = b.pieces[idx]
	var c: Vector3 = p["c"]
	var s: Vector3 = p["s"]
	var yaw := float(p.get("yaw", 0.0))
	match p["nav"]:
		"block":
			grid.block_box(c, s, yaw)
		"vault":
			grid.vault_box(c, s, yaw)
	if p["soft"] and p["nav"] != "none":
		grid.soft_box(c, s, 1, yaw)
	if p["tank_block"]:
		grid.tank_block_box(c, s, 1, yaw)
	var cy := absf(cos(yaw))
	var sy := absf(sin(yaw))
	var hx := (s.x * cy + s.z * sy) * 0.5
	var hz := (s.x * sy + s.z * cy) * 0.5
	var k0 := Vector2i(floori((c.x - hx) / CELL), floori((c.z - hz) / CELL))
	var k1 := Vector2i(floori((c.x + hx) / CELL), floori((c.z + hz) / CELL))
	for kx in range(k0.x, k1.x + 1):
		for kz in range(k0.y, k1.y + 1):
			var k := Vector2i(kx, kz)
			if not _cells.has(k):
				_cells[k] = []
			_cells[k].append([b, idx])


## Live pieces whose box comes within r of p: [[building, idx, distance], ...]
func pieces_near(p: Vector3, r: float) -> Array:
	var out: Array = []
	var seen := {}
	var k0 := Vector2i(floori((p.x - r) / CELL), floori((p.z - r) / CELL))
	var k1 := Vector2i(floori((p.x + r) / CELL), floori((p.z + r) / CELL))
	for kx in range(k0.x, k1.x + 1):
		for kz in range(k0.y, k1.y + 1):
			for e in _cells.get(Vector2i(kx, kz), []):
				var b: Building = e[0]
				var i: int = e[1]
				var key := b.get_instance_id() * 4096 + i
				if seen.has(key):
					continue
				seen[key] = true
				var pc: Dictionary = b.pieces[i]
				if not pc["alive"]:
					continue
				var d := _box_dist(p, pc["c"], pc["s"], float(pc.get("yaw", 0.0)))
				if d <= r:
					out.append([b, i, d])
	return out


func _box_dist(p: Vector3, c: Vector3, s: Vector3, yaw := 0.0) -> float:
	var d := p - c
	if absf(yaw) > 0.0001:
		var cy := cos(yaw)
		var sy := sin(yaw)
		d = Vector3(d.x * cy - d.z * sy, d.y, d.x * sy + d.z * cy)
	var q := d.abs() - s * 0.5
	return Vector3(maxf(q.x, 0.0), maxf(q.y, 0.0), maxf(q.z, 0.0)).length()


## The building whose inside holds p, or null.
func building_at(p: Vector3) -> Building:
	for b in buildings:
		if b.contains(p):
			return b
	return null


## The same for a click: the eaves count too.
func house_at(p: Vector3) -> Building:
	var b := building_at(p)
	if b != null and not (b.shell != null and b.roof_gone):
		return b
	for h in grid.rooms:
		if not h.roof_gone and h.contains(p, 0.6):
			return h
	return null


# ---------------------------------------------------------------- damage

## An explosion. power: damage at the centre; radius: how far it reaches walls;
## fire: chance (0..1) that a straw roof or haystack in reach catches fire.
func blast(p: Vector3, power: float, radius: float, fire := 0.0) -> void:
	if power <= 0.0:
		return
	if power >= 200.0:
		for h in grid.rooms:
			if Vector2(h.position.x - p.x, h.position.z - p.z).length() < radius + maxf(5.0, h.room_half.length() + 1.5):
				HouseWreck.blast(self, h, p, power, radius)
	for e in pieces_near(p, radius):
		var b: Building = e[0]
		var i: int = e[1]
		var d: float = e[2]
		var k := pow(clampf(1.0 - d / radius, 0.0, 1.0), 1.4)
		# Walls between the blast and this piece take some of it.
		damage_piece(b, i, power * k, p)
		var pc: Dictionary = b.pieces[i]
		if fire > 0.0 and (pc["burn"] or pc["roof"]) and _rng.randf() < fire * (0.4 + 0.6 * k):
			ignite(b)


func on_bullet(b: Building, idx: int, point: Vector3, _dir: Vector3, _shooter) -> void:
	if battle != null and battle.fx != null:
		battle.fx.impact(point)
	var pc: Dictionary = b.pieces[idx]
	var dmg := float(BULLET.get(pc["kind"], 0.0))
	if dmg > 0.0:
		damage_piece(b, idx, dmg, point)


func damage_piece(b: Building, idx: int, dmg: float, from: Vector3) -> void:
	var pc: Dictionary = b.pieces[idx]
	if not pc["alive"] or dmg <= 0.0:
		return
	pc["hp"] = float(pc["hp"]) - dmg
	if float(pc["hp"]) <= 0.0:
		destroy_piece(b, idx, from)


## A tank drives here: everything soft under its hull goes flat.
func crush(xf: Transform3D, half_len: float, half_wid: float) -> void:
	var centre := xf.origin
	var r := Vector2(half_len, half_wid).length() + 0.5
	var inv := xf.affine_inverse()
	for e in pieces_near(centre, r):
		var b: Building = e[0]
		var i: int = e[1]
		var pc: Dictionary = b.pieces[i]
		if not pc["soft"]:
			continue
		var lp: Vector3 = inv * (pc["c"] as Vector3)
		var ext: float = maxf((pc["s"] as Vector3).x, (pc["s"] as Vector3).z) * 0.5
		if absf(lp.x) < half_wid + ext * 0.5 and absf(lp.z) < half_len + ext * 0.5:
			destroy_piece(b, i, centre, true)


func destroy_piece(b: Building, idx: int, from: Vector3, crushed := false) -> void:
	var pc: Dictionary = b.pieces[idx]
	if not pc["alive"]:
		return
	pc["alive"] = false
	destroyed_pieces += 1
	var c: Vector3 = pc["c"]
	var s: Vector3 = pc["s"]
	var body: StaticBody3D = pc["body"]
	if body != null:
		body.collision_layer = 0
		body.queue_free()
		pc["body"] = null
	var yaw := float(pc.get("yaw", 0.0))
	match pc["nav"]:
		"block":
			grid.unblock_box(c, s, yaw)
		"vault":
			grid.unvault_box(c, s, yaw)
	if pc["soft"] and pc["nav"] != "none":
		grid.soft_box(c, s, -1, yaw)
	if pc["tank_block"]:
		grid.tank_block_box(c, s, -1, yaw)
	# Rubble: a low heap that still gives cover (not for flattened fences).
	var rubble_kind: String = str(pc["rubble"])
	if rubble_kind == "auto":
		rubble_kind = "heap" if pc["kind"] in ["clay", "log", "brick", "stone", "stove", "sandbag", "earth"] else "bits"
	if crushed and rubble_kind == "heap":
		rubble_kind = "flat"
	_add_rubble(b, pc, rubble_kind, from)
	if pc.has("prop"):
		pc["owner"].on_gone(pc["prop"], from, crushed)
	if pc["wall"]:
		b.walls_lost += 1
		if not b.roof_gone and b.roof != "" and b.walls_lost * 100 >= b.walls_total * 40:
			collapse_roof(b, false)
	if pc["roof"] and not b.roof_gone:
		collapse_roof(b, false)
	if pc["kind"] == "straw" and b.burning:
		_put_out(b)
	b.dirty = true
	var reach := maxf(s.x, s.z) * 0.5 + 2.5
	if battle != null and battle.ready_done:
		battle.refresh_vehicle_grid(c, reach + 1.0)
		_pending.append([c, reach, 3])
		if battle.vfx != null and battle.vfx.has_method("structure_debris") and pc["nav"] != "none":
			battle.vfx.structure_debris(c, s, str(pc["kind"]), from, crushed)
		elif battle.fx != null and pc["nav"] != "none":
			battle.fx.dust_puff(Vector3(c.x, c.y - s.y * 0.3, c.z), clampf(maxf(s.x, s.z) * 0.7, 0.6, 2.5))
		if battle.sound != null:
			var k_str := str(pc["kind"])
			if crushed:
				# Crisp crunching wood/masonry audio when a tank smashes through fences, sheds, or low walls
				var now_t: float = battle.sim_time
				if now_t - float(get_meta("_last_crush_sfx", -9.0)) > 0.24:
					set_meta("_last_crush_sfx", now_t)
					battle.sound.impact("wood" if k_str in ["log", "plank", "wood", "fence", "wattle", "straw", "crate", "shed"] else "hard", c, -1.5)
			elif k_str in ["clay", "log", "brick", "stone", "plank", "wood", "fence", "wattle"]:
				battle.sound.impact("wood" if k_str in ["log", "plank", "wood", "fence", "wattle"] else "hard", c, 1.5)


func _add_rubble(b: Building, pc: Dictionary, how: String, from: Vector3) -> void:
	var c: Vector3 = pc["c"]
	var s: Vector3 = pc["s"]
	var col: Color = pc["col"]
	var ground: float = terrain.height_at(c.x, c.z)
	if how == "none":
		return
	if how == "heap" and s.y > 0.7:
		var long_x := s.x >= s.z
		var rs := Vector3(maxf(s.x, 0.9) + 0.4, 0.62, maxf(s.z, 0.9) + 0.4)
		if long_x:
			rs.z = maxf(s.z * 2.2, 1.2)
		else:
			rs.x = maxf(s.x * 2.2, 1.2)
		var rc := Vector3(c.x, ground + 0.31, c.z)
		var away := Vector3(c.x - from.x, 0.0, c.z - from.z)
		if away.length() > 0.1:
			rc += away.normalized() * 0.25
		var ri := b.add_piece(rc, rs, "rubble", {"nav": "vault", "soft": true, "rubble": "none", "col": col})
		var seed_v := _rng.randi()
		b.add_op(func(g): _draw_rubble(g, rc, rs, col, seed_v), ri, 1)
	else:
		# Splinters and bits on the ground, nothing to hide behind.
		var seed2 := _rng.randi()
		var flat := Vector3(c.x, ground + 0.06, c.z)
		var fs := Vector3(maxf(s.x, 0.4), 0.12, maxf(s.z, 0.4))
		b.add_op(func(g): _draw_bits(g, flat, fs, col, seed2), -1, 0)


func _draw_rubble(g: Geo, c: Vector3, s: Vector3, col: Color, seed_v: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	var dark := col.darkened(0.25)
	g.box(Transform3D(Basis(), c + Vector3(0, -0.12, 0)), Vector3(s.x * 0.9, s.y * 0.6, s.z * 0.9), dark, 0.2)
	for i in range(7):
		var o := Vector3(r.randf_range(-0.45, 0.45) * s.x, r.randf_range(-0.1, 0.2), r.randf_range(-0.45, 0.45) * s.z)
		var bs := Vector3(r.randf_range(0.25, 0.7), r.randf_range(0.15, 0.35), r.randf_range(0.25, 0.6))
		var bas := Basis.from_euler(Vector3(r.randf_range(-0.4, 0.4), r.randf() * TAU, r.randf_range(-0.4, 0.4)))
		g.box(Transform3D(bas, c + o), bs, col.lerp(dark, r.randf()), 0.15)
	# A charred beam or two sticking out.
	for i in range(2):
		var a := c + Vector3(r.randf_range(-0.4, 0.4) * s.x, 0.1, r.randf_range(-0.4, 0.4) * s.z)
		var bb := a + Vector3(r.randf_range(-1.2, 1.2), r.randf_range(0.2, 0.9), r.randf_range(-1.2, 1.2))
		g.log_between(a, bb, 0.07, Color(0.2, 0.16, 0.12), 4)


func _draw_bits(g: Geo, c: Vector3, s: Vector3, col: Color, seed_v: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	for i in range(5):
		var o := Vector3(r.randf_range(-0.5, 0.5) * s.x, 0.0, r.randf_range(-0.5, 0.5) * s.z)
		var bas := Basis.from_euler(Vector3(0.0, r.randf() * TAU, r.randf_range(-0.15, 0.15)))
		g.box(Transform3D(bas, c + o), Vector3(r.randf_range(0.4, 1.2), 0.06, r.randf_range(0.08, 0.2)), col.darkened(r.randf_range(0.1, 0.4)))


## The roof comes down: rubble inside, dust, and anyone under it gets hurt.
func collapse_roof(b: Building, from_fire: bool) -> void:
	if b.roof_gone:
		return
	b.roof_gone = true
	collapsed_houses += 1
	if b.shell != null:
		if b.wreck == null:
			b.wreck = HouseWreck.new()
			b.add_child(b.wreck)
			b.wreck._begin(self, b)
		b.wreck.fall()
	for i in range(b.pieces.size()):
		var pc: Dictionary = b.pieces[i]
		if pc["roof"] and pc["alive"]:
			pc["rubble"] = "none"
			destroy_piece(b, i, pc["c"])
	if b.has_interior:
		var r := b.footprint
		var cc := Vector3(r.get_center().x, b.floor_y, r.get_center().y)
		if battle != null and battle.ready_done and battle.vfx != null and battle.vfx.has_method("roof_collapse_burst") and b.shell == null:
			battle.vfx.roof_collapse_burst(cc, r)
		var col := Color(0.32, 0.27, 0.18) if from_fire else Color(0.48, 0.42, 0.28)
		var seed_v := _rng.randi()
		var rs := Vector3(r.size.x, 0.25, r.size.y)
		if b.shell == null:
			b.add_op(func(g): _draw_bits(g, cc + Vector3(0, 0.1, 0), rs, col, seed_v), -1, 1)
		if battle != null and battle.ready_done:
			for s in battle.soldiers:
				if (s.is_active() or s.is_down()) and b.contains(s.global_position):
					s.take_blast(_rng.randf_range(20.0, 70.0), 0.5, cc + Vector3(0, 2.5, 0), null)
					s.add_suppression(60.0, cc)
			if battle.fx != null:
				battle.fx.dust_puff(cc + Vector3(0, 1.0, 0), 3.0)
				battle.fx.dust_puff(cc + Vector3(0, 2.0, 0), 3.5)
	b.dirty = true


# ---------------------------------------------------------------- fire

func ignite(b: Building, force := false) -> void:
	if b.burning or b.burnt:
		return
	var flammable := force or ((b.roof == "thatch" or b.roof == "plank") and not b.roof_gone)
	if not flammable:
		for pc in b.pieces:
			if (pc["burn"] or pc["kind"] in ["wood", "plank", "log", "straw", "shed"]) and pc["alive"]:
				flammable = true
				break
	if not flammable:
		return
	b.burning = true
	_burning.append(b)
	b.burn_left = _rng.randf_range(35.0, 60.0) if b.has_interior else _rng.randf_range(18.0, 30.0)
	if battle != null and battle.fx != null:
		var top := b.floor_y + (3.2 if b.has_interior else 1.4)
		if b.shell != null:  # deep in the straw, or on what is left of it
			top = b.floor_y + (0.3 if b.roof_gone else (2.5 if b.room_half.y < 3.5 else 3.6))
		var pts: Array = []
		if b.has_interior:
			var r := b.footprint
			pts = [Vector3(r.position.x + r.size.x * 0.3, top, r.get_center().y), Vector3(r.end.x - r.size.x * 0.3, top, r.get_center().y)]
		else:
			pts = [Vector3(b.position.x, top, b.position.z)]
		for p in pts:
			var f: Node3D = battle.fx.fire(b, p - b.position)
			f.scale = Vector3(1.22, 0.82, 1.22) if b.has_interior else Vector3(0.95, 0.80, 0.95)
			b.fire_nodes.append(f)
			# Add thick billowing dark battle smoke column above the burning roof!
			if battle.vfx != null and battle.vfx.has_method("cloud"):
				for si in range(2):
					battle.vfx.cloud(VfxManager.PUFF, p + Vector3(randf_range(-0.8, 0.8), 0.9 + float(si) * 1.25, randf_range(-0.8, 0.8)), Vector3.ONE * (1.9 + float(si) * 0.60), {
						"col": Color(0.11, 0.10, 0.095), "life": 5.5, "vel": Vector3(0.40, 0.95, 0.18),
						"dense": 1.65, "fire": 0.16 if si == 0 else 0.0, "grow": 1.25, "wind": 0.40,
					})
		b.soot = maxf(b.soot, 0.45)
		battle.log_event("A house catches fire" if b.has_interior else "A structure catches fire")


## Ignites flammable/wooden buildings or roofs within radius (called by flamethrowers & incendiary blasts!).
func ignite_near(world_pos: Vector3, radius: float, force := true) -> int:
	var lit := 0
	for b in buildings:
		if b == null or b.burning or b.burnt:
			continue
		var c: Vector3 = b.centre()
		var span := maxf(b.footprint.size.x, b.footprint.size.y) * 0.5 if b.has_interior else 2.5
		if Vector2(c.x - world_pos.x, c.z - world_pos.z).length() <= radius + span:
			ignite(b, force)
			if b.burning:
				lit += 1
	return lit


func _put_out(b: Building) -> void:
	b.burning = false
	_burning.erase(b)
	b.burnt = true
	for f in b.fire_nodes:
		if is_instance_valid(f):
			f.queue_free()
	b.fire_nodes.clear()


func _physics_process(delta: float) -> void:
	if battle == null or not battle.ready_done:
		return
	# Cover map updates wait a few frames, until the physics server has the new bodies.
	if not _pending.is_empty():
		var keep: Array = []
		var merged := {}
		for e in _pending:
			e[2] -= 1
			if e[2] > 0:
				keep.append(e)
				continue
			var key := Vector2i(floori(e[0].x / 3.0), floori(e[0].z / 3.0))
			if merged.has(key):
				merged[key][1] = maxf(merged[key][1], e[1] + (merged[key][0] as Vector3).distance_to(e[0]))
			else:
				merged[key] = [e[0], e[1]]
		for k in merged:
			battle.cover.rebuild_area(battle._space, grid, terrain, merged[k][0], merged[k][1])
		_pending = keep
	_fire_t += delta
	if _fire_t < 0.5:
		return
	var dt := _fire_t
	_fire_t = 0.0
	for b in _burning.duplicate():
		if not b.burning:
			continue
		b.burn_left -= dt
		b.soot = minf(1.0, b.soot + dt / 40.0)
		if b.has_interior:
			for s in battle.soldiers:
				if (s.is_active() or s.is_down()) and b.contains(s.global_position):
					s.add_suppression(35.0 * dt, b.centre())
					s.take_blast(5.0 * dt, 1.0, b.centre(), null)
					# Smoke and falling thatch: get out of there.
					if s.is_active() and not s.is_moving():
						var away: Vector3 = s.global_position - b.centre()
						away.y = 0.0
						if away.length() < 0.2:
							away = Vector3(1, 0, 0)
						var reach := maxf(b.footprint.size.x, b.footprint.size.y) * 0.5 + 4.0
						s.hold_position = false
						s.order_move(battle.clamp_to_map(b.centre() + away.normalized() * reach), true, false)
		# Sparks carry to the next straw roof downwind.
		if _rng.randf() < 0.05 * dt:
			for o in buildings:
				if o != b and not o.burning and not o.burnt and o.position.distance_to(b.position) < 11.0:
					ignite(o)
					break
		if b.burn_left <= 0.0:
			for i in range(b.pieces.size()):
				var pc: Dictionary = b.pieces[i]
				if pc["burn"] and pc["alive"]:
					pc["rubble"] = "bits"
					destroy_piece(b, i, pc["c"])
			if not b.roof_gone and (b.roof == "thatch" or b.roof == "plank" or b.has_interior):
				collapse_roof(b, true)
			b.soot = 1.0
			_put_out(b)
			b.dirty = true


## Is this spot inside a burning house? (The AI will not take cover there.)
func is_hazard(p: Vector3) -> bool:
	for b in _burning:
		if b.burning and b.contains(p):
			return true
	return false


## Redo the cover map round c once the physics server has caught up.
func queue_cover(c: Vector3, r: float) -> void:
	_pending.append([c, r, 3])


## A shell or grenade bursts on open ground: dig a crater (not under a building).
## Returns the crater radius, 0 if none.
func crater(p: Vector3, power: float) -> float:
	if power < 60.0:
		return 0.0
	if not dig_craters:
		battle.foxholes.blast(p, power, 0.0)
		return 0.0
	var r := clampf(0.7 + power / 520.0, 0.8, 2.8)
	var depth := clampf(0.18 + power / 2200.0, 0.2, 0.85)
	for e in pieces_near(p, r + 0.8):
		var pc: Dictionary = e[0].pieces[e[1]]
		if pc["kind"] in ["clay", "log", "brick", "stove", "earth", "well", "rubble", "wreck"]:
			return 0.0
	if building_at(p) != null:
		return 0.0
	if not terrain.deform(p, r, depth):
		return 0.0
	grid.apply_terrain_area(terrain, p, r + 2.0)
	battle.refresh_vehicle_grid(p, r + 4.0)
	queue_cover(p, r + 2.5)
	craters_dug += 1
	battle.foxholes.blast(p, power, r)
	return r


func _process(delta: float) -> void:
	for b in buildings:
		if b.dirty:
			b.rebuild()
	_roof_t -= delta
	if _roof_t > 0.0 or battle == null or battle.camera_rig == null:
		return
	_roof_t = 0.15
	var rig = battle.camera_rig
	var close: bool = rig.distance < ROOF_HIDE_DIST
	var look: Vector3 = rig.position
	var reach: float = rig.distance * 0.9 + 18.0
	for b in buildings:
		if b.shell != null:
			var open := false
			if battle.as_soldier:
				b.look_out(b.contains(battle.camera_rig.cam.global_position))  # no roof comes off: he is in there himself
			else:
				b.look_out(false)
				if rig.distance < 170.0 and Vector2(b.position.x - look.x, b.position.z - look.z).length() < reach * 1.5:
					for s in battle.soldiers:
						if is_instance_valid(s) and (s.team == battle.player_team or s.seen) and b.contains(s.global_position):
							open = true
							break
			b.set_open(open)
			continue
		if b.roof == "":
			continue
		var hide := false
		if close:
			var c: Vector3 = b.position
			hide = Vector2(c.x - look.x, c.z - look.z).length() < reach
		b.set_roof_hidden(hide)
