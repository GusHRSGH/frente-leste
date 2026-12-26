class_name GroundHeap
extends Node3D
## Things laid on the ground, side by side. It goes when the last of them is taken.

const BodyMesh = preload("res://scripts/units/body_mesh.gd")

var _inv: Inventory


func setup(h: Inventory) -> void:
	_inv = h
	global_position = h.where
	h.changed.connect(func(): _lay.call_deferred())


func _lay() -> void:
	for c in get_children():
		c.queue_free()
	var k := 0
	for it: Inventory.Item in _inv.ground.items:
		var m := Gear.loose(it.id)
		if m.is_empty() or k >= 10:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = m[0]
		mi.material_override = m[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := k * 2.4
		var out := 0.12 + 0.13 * sqrt(float(k))
		var box: AABB = m[0].get_aabb()
		var lie := Basis(Vector3.UP, a * 1.7)
		var lift := -box.position.y
		if m[2] or box.size.y > box.size.z * 1.4:  # guns on their side, tall things on their back
			lie *= Basis(Vector3.BACK, PI * 0.5) if m[2] else Basis(Vector3.RIGHT, -PI * 0.5)
			lift = -box.position.x if m[2] else box.end.z
		mi.scale = Vector3.ONE
		mi.transform = Transform3D(lie.scaled(Vector3.ONE * WorldMetrics.SOLDIER_SCALE), Vector3(cos(a) * out, lift * WorldMetrics.SOLDIER_SCALE + 0.01, sin(a) * out))
		add_child(mi)
		k += 1
