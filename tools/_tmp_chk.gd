extends SceneTree
func _init():
	var s = load("res://scripts/vehicles/tank_model.gd")
	print("loaded=", s != null and s.can_instantiate())
	quit()