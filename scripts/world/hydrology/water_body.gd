class_name WaterBody
extends Node3D
## Variable-width Eastern European river & tributary water renderer + modular bridges,
## rocky fords, and GPU-instanced shoreline details (reeds, river rocks, driftwood).
## Water aesthetic: cold, muddy, subdued Eastern European river — ZERO tropical blue!

const EASTERN_WATER_SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled;

uniform vec3 shallow_col : source_color = vec3(0.24, 0.25, 0.19); // muddy olive-brown shallows
uniform vec3 deep_col    : source_color = vec3(0.08, 0.12, 0.13); // cold dark slate-green deep channel
uniform vec3 mud_foam    : source_color = vec3(0.48, 0.46, 0.39); // subdued silty shoreline froth
uniform float flow_speed = 0.36;

varying vec3 v_wpos;

float h21e(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}
float vne(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21e(i), h21e(i + vec2(1.0, 0.0)), f.x),
	           mix(h21e(i + vec2(0.0, 1.0)), h21e(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(v_wpos.x * 0.38 + TIME * 1.45) * cos(v_wpos.z * 0.42 - TIME * 1.15) * 0.022;
	VERTEX.y += w;
}

void fragment() {
	float bank_t = 1.0 - abs(UV.x * 2.0 - 1.0);
	float depth_k = smoothstep(0.0, 0.58, bank_t);
	vec2 flow_uv = vec2(v_wpos.x * 0.26, v_wpos.z * 0.26 - TIME * flow_speed);
	float r1 = vne(flow_uv * 2.4);
	float r2 = vne(flow_uv * 5.6 + vec2(TIME * 0.14, -TIME * 0.32));
	float ripple = r1 * 0.58 + r2 * 0.42;

	float shore_silt = smoothstep(0.22, 0.03, bank_t) * smoothstep(0.42, 0.80, ripple);
	vec3 col = mix(shallow_col, deep_col, depth_k);
	col = mix(col, mud_foam, shore_silt * 0.38);
	// Subtle cold sky glint on wave crests
	col += vec3(0.045, 0.055, 0.060) * smoothstep(0.68, 0.94, ripple);

	ALBEDO = col;
	ALPHA = clamp(mix(0.38, 0.92, depth_k) + shore_silt * 0.18, 0.32, 0.94);
	ROUGHNESS = mix(0.32, 0.16, depth_k);
	SPECULAR = 0.52;
	METALLIC = 0.06;
}
"""

const SHORE_ASSETS := {
	"reeds": "res://assets/models/modular/hydrology/reeds_cluster.glb",
	"river_rock": "res://assets/models/modular/hydrology/river_rock.glb",
	"driftwood": "res://assets/models/modular/hydrology/driftwood_log.glb",
}


func build(parent: Node3D, hydro: Hydrology, terrain) -> void:
	name = "WaterBody"
	parent.add_child(self)
	if hydro == null or hydro.river_nodes.size() < 2:
		return

	var sh := Shader.new()
	sh.code = EASTERN_WATER_SHADER
	var wmat := ShaderMaterial.new()
	wmat.shader = sh

	# 1. Variable-width main river surface mesh
	_build_ribbon(hydro.river_nodes, hydro.water_y, wmat, 1.4)

	# 2. Tributary stream surfaces
	for trib in hydro.tributaries:
		_build_ribbon(trib["nodes"], hydro.water_y - 0.04, wmat, 0.8)

	# 3. Modular Bridges & Shallow Rocky Fords
	_build_crossings(hydro, terrain)

	# 4. Context-aware GPU-instanced shoreline details (reeds, river rocks, driftwood)
	_build_shoreline_details(hydro, terrain)


func _build_ribbon(nodes: Array, wy: float, mat: Material, margin: float) -> void:
	if nodes.size() < 2:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v_acc := 0.0
	for i in range(nodes.size() - 1):
		var a: Vector2 = nodes[i]["pos"]
		var b: Vector2 = nodes[i + 1]["pos"]
		var seg := b - a
		var slen := seg.length()
		if slen < 0.1:
			continue
		var perp := Vector2(-seg.y, seg.x).normalized()
		var wa := float(nodes[i]["width"]) * 0.5 + margin
		var wb := float(nodes[i + 1]["width"]) * 0.5 + margin
		var p0 := Vector3(a.x - perp.x * wa, wy, a.y - perp.y * wa)
		var p1 := Vector3(a.x + perp.x * wa, wy, a.y + perp.y * wa)
		var p2 := Vector3(b.x + perp.x * wb, wy, b.y + perp.y * wb)
		var p3 := Vector3(b.x - perp.x * wb, wy, b.y - perp.y * wb)
		var v0 := v_acc * 0.08
		var v1 := (v_acc + slen) * 0.08
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0, v0)); st.add_vertex(p0)
		st.set_uv(Vector2(1, v0)); st.add_vertex(p1)
		st.set_uv(Vector2(1, v1)); st.add_vertex(p2)
		st.set_uv(Vector2(0, v0)); st.add_vertex(p0)
		st.set_uv(Vector2(1, v1)); st.add_vertex(p2)
		st.set_uv(Vector2(0, v1)); st.add_vertex(p3)
		v_acc += slen
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _make_namaqualand_mat(base_name: String, tint: Color, tri_scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * tri_scale
	m.roughness = 0.90
	const NAMA := "res://assets/textures/namaqualand/"
	if ResourceLoader.exists(NAMA + base_name + "_albedo.jpg"):
		m.albedo_texture = load(NAMA + base_name + "_albedo.jpg")
	if ResourceLoader.exists(NAMA + base_name + "_normal.jpg"):
		m.normal_enabled = true
		m.normal_texture = load(NAMA + base_name + "_normal.jpg")
		m.normal_scale = 1.25
	if ResourceLoader.exists(NAMA + base_name + "_roughness.jpg"):
		m.roughness_texture = load(NAMA + base_name + "_roughness.jpg")
	return m


func _build_crossings(hydro: Hydrology, terrain) -> void:
	var deck_mat := MaterialLibrary.get_triplanar_material("log_wood", Color(0.68, 0.61, 0.50), 0.62)
	var stone_mat := _make_namaqualand_mat("rock_face", Color(0.86, 0.84, 0.80), 0.35)
	var rail_mat := MaterialLibrary.get_triplanar_material("fence_wood", Color(0.62, 0.55, 0.46), 0.75)
	var ford_mat := _make_namaqualand_mat("sandy_gravel_02", Color(0.85, 0.82, 0.76), 0.38)

	for cr in hydro.crossings:
		var cp: Vector2 = cr["pos"]
		var cdir: Vector2 = cr["dir"]
		var w: float = float(cr["width"])
		var l: float = float(cr["length"])
		if str(cr["kind"]) == "bridge":
			var variant: String = str(cr.get("variant", "rural_wooden_bridge"))
			var holder := Node3D.new()
			holder.name = "Bridge_" + variant
			var deck_y := hydro.water_y + (0.95 if variant == "large_road_bridge" else 0.72)
			holder.position = Vector3(cp.x, deck_y, cp.y)
			holder.rotation.y = atan2(-cdir.x, -cdir.y)
			add_child(holder)

			# Main deck
			var deck := MeshInstance3D.new()
			var dbm := BoxMesh.new()
			dbm.size = Vector3(w, 0.32, l)
			deck.mesh = dbm
			deck.material_override = stone_mat if variant == "large_road_bridge" else deck_mat
			holder.add_child(deck)

			# Approach ramps smoothly meeting both riverbanks
			for end_s in [-1.0, 1.0]:
				var ramp := MeshInstance3D.new()
				var rbm := BoxMesh.new()
				rbm.size = Vector3(w, 0.28, 4.2)
				ramp.mesh = rbm
				ramp.material_override = deck_mat
				ramp.position = Vector3(0.0, -0.22, float(end_s) * (l * 0.5 + 1.8))
				ramp.rotation.x = float(end_s) * 0.14
				holder.add_child(ramp)

			# Guardrails / parapets
			for sx in [-w * 0.5 + 0.16, w * 0.5 - 0.16]:
				var rail := MeshInstance3D.new()
				var rbm := BoxMesh.new()
				rbm.size = Vector3(0.24, 0.78 if variant == "large_road_bridge" else 0.64, l)
				rail.mesh = rbm
				rail.material_override = stone_mat if variant == "large_road_bridge" else rail_mat
				rail.position = Vector3(sx, 0.46, 0.0)
				holder.add_child(rail)

			# Heavy support piers anchored into riverbed
			var pier_span := maxf(4.0, l * 0.28)
			for pz in [-pier_span, 0.0, pier_span]:
				for px in [-w * 0.38, w * 0.38]:
					var pier := MeshInstance3D.new()
					var pbm := BoxMesh.new()
					pbm.size = Vector3(0.75, 3.2, 0.75)
					pier.mesh = pbm
					pier.material_override = stone_mat if variant == "large_road_bridge" else deck_mat
					pier.position = Vector3(px, -1.65, pz)
					holder.add_child(pier)
		else:
			# Rocky Ford: submerged gravel roadbed + bank approach gravel strips
			var fmi := MeshInstance3D.new()
			fmi.name = "RockyFord"
			var fbm := BoxMesh.new()
			fbm.size = Vector3(w, 0.16, l)
			fmi.mesh = fbm
			fmi.material_override = ford_mat
			fmi.position = Vector3(cp.x, hydro.water_y - 0.26, cp.y)
			fmi.rotation.y = atan2(-cdir.x, -cdir.y)
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(fmi)


func _build_shoreline_details(hydro: Hydrology, terrain) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hydro.seed_val ^ 0x9931
	var reed_xfs: Array = []
	var rock_xfs: Array = []
	var drift_xfs: Array = []

	for i in range(hydro.river_nodes.size() - 1):
		var nd: Dictionary = hydro.river_nodes[i]
		var p: Vector2 = nd["pos"]
		var hw: float = float(nd["width"]) * 0.5
		var tan: Vector2 = nd["tangent"]
		var perp := Vector2(-tan.y, tan.x)
		for side_v in [-1.0, 1.0]:
			var side: float = float(side_v)
			var btype: int = int(nd["bank_l_type"]) if side < 0.0 else int(nd["bank_r_type"])
			# Skip crossings so reeds/rocks never block bridges or fords
			var edge_p := p + perp * (side * (hw + rng.randf_range(0.4, 2.8)))
			var q := hydro.query_point(edge_p.x, edge_p.y)
			if not (q["crossing"] as Dictionary).is_empty():
				continue
			var gy: float = terrain.height_at(edge_p.x, edge_p.y)
			if btype == Hydrology.BankType.REED_MARSH or btype == Hydrology.BankType.GRASSY:
				for _r in range(3):
					var rp := edge_p + Vector2(rng.randf_range(-2.5, 2.5), rng.randf_range(-2.5, 2.5))
					var ry: float = terrain.height_at(rp.x, rp.y)
					var s := rng.randf_range(0.75, 1.35)
					reed_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.85, 1.25), s)), Vector3(rp.x, ry - 0.05, rp.y)))
			elif btype == Hydrology.BankType.ROCKY or rng.randf() < 0.30:
				var s2 := rng.randf_range(0.55, 1.25)
				rock_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s2, s2 * 0.75, s2)), Vector3(edge_p.x, gy - 0.04, edge_p.y)))
			if rng.randf() < 0.22:
				var s3 := rng.randf_range(0.75, 1.15)
				drift_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s3), Vector3(edge_p.x, gy + 0.02, edge_p.y)))

	# Populate islands with reeds & rocks too
	for isl in hydro.islands:
		var ip: Vector2 = isl["pos"]
		for _k in range(5):
			var rp := ip + Vector2(rng.randf_range(-4.0, 4.0), rng.randf_range(-4.0, 4.0))
			var ry: float = terrain.height_at(rp.x, rp.y)
			if ry > hydro.water_y - 0.15:
				var s := rng.randf_range(0.8, 1.3)
				reed_xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(rp.x, ry - 0.04, rp.y)))

	_spawn_shore_mm("ShoreReeds", SHORE_ASSETS["reeds"], reed_xfs, false, 155.0)
	_spawn_shore_mm("ShoreRocks", SHORE_ASSETS["river_rock"], rock_xfs, false, 165.0)
	_spawn_shore_mm("ShoreDriftwood", SHORE_ASSETS["driftwood"], drift_xfs, false, 145.0)


func _spawn_shore_mm(node_name: String, glb_path: String, xforms: Array, shadows: bool, vis_end: float) -> void:
	if xforms.is_empty() or not ResourceLoader.exists(glb_path):
		return
	var ps := load(glb_path) as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate()
	var mesh: Mesh = null
	var stack: Array = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			mesh = (n as MeshInstance3D).mesh
			break
		for c in n.get_children():
			stack.append(c)
	inst.free()
	if mesh == null:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = vis_end
	add_child(mi)
