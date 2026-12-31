extends Node
## The river's surface answers to whoever walks or drives through it. One sheet of waves round the camera is worked
## out on the graphics card (two textures that take turns), so the wakes of a whole squad meet, cross and die out
## together. The water shader reads it: red = height, green = height one step ago, blue = foam, alpha = stirred mud.

const N := 512
const SIZE := 40.0  # metres across
const MOST := 40  # pushes at once
const REST := 9.0  # seconds after the last push until it all lies still
const HIGH := 85.0  # camera distance: from higher up nobody sees a ripple
const SIM := """
shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D before : filter_nearest, repeat_disable;
uniform vec2 moved;  // how far the sheet has moved, in texels
uniform vec4 push[40];  // xy: texel, z: radius in texels, w: strength
uniform vec4 stir[40];  // x: foam, y: mud
uniform int count = 0;
uniform float pace = 0.05;
uniform float keep = 0.99;
uniform vec2 fade = vec2(0.98, 0.99);

vec4 old(ivec2 p) {
	return all(greaterThanEqual(p, ivec2(0))) && all(lessThan(p, ivec2(512))) ? texelFetch(before, p, 0) : vec4(0.0);
}

void fragment() {
	ivec2 p = ivec2(UV * 512.0) + ivec2(moved);
	vec4 c = old(p);
	vec4 n = old(p + ivec2(0, -1)), s = old(p + ivec2(0, 1)), w = old(p + ivec2(-1, 0)), e = old(p + ivec2(1, 0));
	vec4 round_ = (n + s + w + e) * 0.2 + (old(p + ivec2(1, 1)) + old(p + ivec2(-1, 1)) + old(p + ivec2(1, -1)) + old(p + ivec2(-1, -1))) * 0.05;
	float h = (2.0 * c.r - c.g + pace * (round_.r - c.r) * 4.0) * keep;
	vec2 dirt = mix(c.ba, round_.ba, vec2(0.10, 0.16)) * fade;
	vec2 at = UV * 512.0;
	for (int i = 0; i < count; i++) {
		vec2 d = (at - push[i].xy) / push[i].z;
		float k = exp(-dot(d, d) * 2.0);
		h -= push[i].w * k * (1.0 - 0.9 * dot(d, d));
		dirt += stir[i].xy * k;
	}
	vec2 edge = min(at, 512.0 - at);
	float rim = smoothstep(0.0, 28.0, min(edge.x, edge.y));
	COLOR = vec4(clamp(h, -1.0, 1.0) * mix(0.9, 1.0, rim), c.r * mix(0.9, 1.0, rim), clamp(dirt, 0.0, 1.0));
}
"""

var battle
var _views: Array = []
var _mats: Array = []
var _turn := 0
var _centre := Vector2.ZERO  # in whole texels
var _pushes: Array = []  # {at, r, k, foam, mud, t, len}
var _still := REST
var _water: Array = []
var _run := false


func _build() -> void:
	var sh := Shader.new()
	sh.code = SIM
	for _i in 2:
		var v := SubViewport.new()
		v.size = Vector2i(N, N)
		v.disable_3d = true
		v.use_hdr_2d = true
		v.transparent_bg = true
		v.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var m := ShaderMaterial.new()
		m.shader = sh
		var r := ColorRect.new()
		r.size = Vector2(N, N)
		r.material = m
		v.add_child(r)
		add_child(v)
		_views.append(v)
		_mats.append(m)
	for i in 2:
		_mats[i].set_shader_parameter("before", _views[1 - i].get_texture())


## Something pushes the water: r in metres, k how hard, for `secs`.
func push(at: Vector3, r: float, k: float, foam: float, mud: float, secs := 0.13) -> void:
	if DisplayServer.get_name() == "headless" or battle.camera_rig == null or battle.camera_rig.distance > HIGH:
		return
	if _views.is_empty():
		_build()
	if _pushes.size() >= MOST:
		_pushes.pop_front()
	_pushes.append({"at": Vector2(at.x, at.z), "r": r, "k": k, "foam": foam, "mud": mud, "t": 0.0, "len": secs})
	_still = 0.0


func tick(dt: float) -> void:
	if _views.is_empty() or _still >= REST:
		if _run:
			_run = false
			_tell(0.0)
		return
	_still += dt
	var fresh := not _run
	_run = true
	var texel := SIZE / N
	var look: Vector3 = battle.camera_rig.global_position
	var now := (Vector2(look.x, look.z) / texel).round()
	var moved := Vector2(N, N) * 4.0 if fresh else now - _centre
	_centre = now
	var beat := clampf(dt * 60.0, 0.2, 2.6)
	var p := PackedVector4Array()
	var q := PackedVector4Array()
	p.resize(MOST)
	q.resize(MOST)
	var n := 0
	for e in _pushes:
		e["t"] += dt
		var way: float = sin(clampf(e["t"] / e["len"], 0.0, 1.0) * PI) * beat
		var at: Vector2 = e["at"] / texel - now + Vector2(N, N) * 0.5
		p[n] = Vector4(at.x, at.y, e["r"] / texel, e["k"] * way)
		q[n] = Vector4(e["foam"] * way, e["mud"] * way, 0.0, 0.0)
		n += 1
	_pushes = _pushes.filter(func(e): return e["t"] < e["len"])
	var m: ShaderMaterial = _mats[_turn]
	m.set_shader_parameter("moved", moved)
	m.set_shader_parameter("push", p)
	m.set_shader_parameter("stir", q)
	m.set_shader_parameter("count", n)
	m.set_shader_parameter("pace", minf(0.030 * beat * beat, 0.20))
	m.set_shader_parameter("keep", pow(0.983, beat))
	m.set_shader_parameter("fade", Vector2(pow(0.970, beat), pow(0.988, beat)))
	_views[_turn].render_target_update_mode = SubViewport.UPDATE_ONCE
	_tell(1.0 - smoothstep(REST - 2.0, REST, _still))
	_turn = 1 - _turn


func _tell(much: float) -> void:
	if _water.is_empty():
		for mi in battle.find_children("*", "MeshInstance3D", true, false):
			var m = mi.material_override
			if m is ShaderMaterial and m.shader != null and m.shader.code == WaterBody.EASTERN_WATER_SHADER and not _water.has(m):
				_water.append(m)
	for m in _water:
		m.set_shader_parameter("wake_tex", _views[_turn].get_texture())
		m.set_shader_parameter("wake", Vector4(_centre.x * SIZE / N, _centre.y * SIZE / N, SIZE, much))
