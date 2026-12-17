class_name PieceBody
extends StaticBody3D
## The solid part of one piece of a building or fence. Bullets that hit it tell the
## structures manager, so fences and plank walls are slowly shot to pieces.

var building
var idx := -1


func bullet_hit(point: Vector3, dir: Vector3, shooter) -> void:
	if building != null and is_instance_valid(building):
		building.structures.on_bullet(building, idx, point, dir, shooter)
