extends SceneTree
## The player's own man falls, is carried off and is replaced, in both views, with a picture on the screen.
## Needs a window: the fault this guards against only shows when he is drawn between two steps.
## An exported game has no check for a missing node, so an error here is a closed game there. Also runs on the exe:
## Ostfront.exe -s scripts/qa/fall_smoke.gd -- --as-soldier --map=sandbox_flat --seed=1 --soldier-death=another
var t := 0.0
var step := 0
var falls := 0


func _initialize() -> void:
	change_scene_to_file.call_deferred("res://scenes/main.tscn")


func _process(delta: float) -> bool:
	var b = current_scene
	if b == null or not ("ready_done" in b) or not b.ready_done or b.soldier_mode == null:
		return false
	t += delta
	var sm = b.soldier_mode
	if t < 2.0 + step * 6.0:
		return false
	if step >= 5 or b.game_over:
		print("FALL PASS %d falls" % falls if falls >= 4 else "FALL FAIL only %d falls" % falls)
		quit(0 if falls >= 4 else 1)
		return false
	step += 1
	b.camera_rig.first = step % 2 == 0
	if sm.man != null and is_instance_valid(sm.man) and sm.man.is_active():
		falls += 1
		if step % 3 == 2:
			sm.man._go_down(null)
		else:
			sm.man._die(null)
	return false
