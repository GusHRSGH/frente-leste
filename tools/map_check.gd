extends SceneTree
## Checks the dressed map: do the props give cover, do men and tanks get past them, do they break.
## godot --headless --path . --fixed-fps 30 -s tools/map_check.gd -- props|move|fight --autobattle --map=eastern_sector_1941 --seconds=300 --seed=3
## props: every kind of prop, one by one (rays, cover points, shells, a tank driving over it).
## move: men and tanks ordered across a village. fight: both sides set 150 m apart in a village.

const LIMIT_MS := 85000
var b = null
var mode := "props"
var n := 0
var vil := Vector2.ZERO
var run := []
var inside := 0
var vaults := 0
var rooms := 0
var samples := 0
var where := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a in ["props", "move", "fight", "grid"]:
			mode = a
	root.get_node("Settings").background = false
	change_scene_to_file("res://scenes/main.tscn")
	physics_frame.connect(_tick)


func _tick() -> void:
	if current_scene == null or not current_scene.has_method("active_soldiers"):
		return
	b = current_scene
	n += 1
	paused = false
	if n == 5:
		vil = _village()
		if mode == "move":
			_start_move()
		elif mode == "fight":
			_start_fight()
		elif mode == "grid":
			_connected()
			quit()
	if n == 20 and mode == "props":
		_props()
		quit()
	if n > 20 and mode != "props":
		_watch()
	if mode != "props" and (Time.get_ticks_msec() > LIMIT_MS or n > 30 * 200):
		_report()
		quit()


## The place with the most houses round it.
func _village() -> Vector2:
	var best := Vector2.ZERO
	var most := -1
	var plan: Array = b.terrain.layout.get("plan", [])
	for e in plan:
		if not e.has("c"):
			continue
		var k := 0
		for o in plan:
			if o.has("c") and (o["c"] as Vector2).distance_to(e["c"]) < 70.0:
				k += 1
		if k > most:
			most = k
			best = e["c"]
	print("[check] village at %s, %d buildings" % [best, most])
	return best


func _free_spot(p: Vector2, g = null) -> Vector3:
	if g == null:
		g = b.grid
	var c: Vector2i = g.nearest_walkable(g.world_to_cell(Vector3(p.x, 0, p.y)))
	var w: Vector3 = b.grid.cell_to_world(c)
	return Vector3(w.x, b.terrain.height_at(w.x, w.z), w.z)


func _men() -> Array:
	return b.active_soldiers(0) + b.active_soldiers(1)


func _start_move() -> void:
	var i := 0
	_connected()
	for s in b.active_soldiers(0):
		var a := TAU * i / 40.0
		s.global_position = _free_spot(vil + Vector2.from_angle(a) * 85.0)
		var goal := _free_spot(vil - Vector2.from_angle(a) * 60.0)
		var ok: bool = s.order_move(goal, false, true)
		run.append({"o": s, "from": s.global_position, "goal": goal, "ok": ok, "tank": false, "t": -1.0})
		i += 1
	i = 0
	for t in b.tanks:
		if t.team != 0:
			continue
		var a := TAU * i / 8.0 + 0.4
		t.global_position = _free_spot(vil + Vector2.from_angle(a) * 95.0, b.vgrid)
		var goal := _free_spot(vil - Vector2.from_angle(a) * 80.0, b.vgrid)
		var ok: bool = t.order_move(goal)
		run.append({"o": t, "from": t.global_position, "goal": goal, "ok": ok, "tank": true, "t": -1.0})
		i += 1


## How much of the open ground can be reached from the village, on foot and by tank.
func _connected() -> void:
	for g in [b.grid, b.vgrid]:
		var start: Vector2i = g.nearest_walkable(g.world_to_cell(Vector3(-300, 0, 0)))
		var seen := {start: true}
		var st := [start]
		while not st.is_empty():
			var c: Vector2i = st.pop_back()
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = c + d
				if g.in_bounds(q) and not seen.has(q) and not g.astar.is_point_solid(q):
					seen[q] = true
					st.append(q)
		var img := Image.create(g.SIZE.x, g.SIZE.y, false, Image.FORMAT_RGB8)
		var open := 0
		var shut := 0
		for x in range(g.SIZE.x):
			for y in range(g.SIZE.y):
				var solid: bool = g.astar.is_point_solid(Vector2i(x, y))
				var col := Color(0.75, 0.75, 0.7) if seen.has(Vector2i(x, y)) else Color(0.8, 0.3, 0.2)
				if solid:
					col = Color(0.1, 0.1, 0.35) if b.grid._terrain_solid.has(Vector2i(x, y)) else Color.BLACK
				elif g.vault.has(Vector2i(x, y)):
					col = Color(0.2, 0.6, 0.2)
				img.set_pixel(x, y, col)
				if not solid:
					open += 1
					if not seen.has(Vector2i(x, y)):
						shut += 1
		if OS.has_environment("GRID_PNG"):
			img.save_png(OS.get_environment("GRID_PNG") + ("_men.png" if g == b.grid else "_tanks.png"))
		print("[check] %s: %d open cells, %d cut off" % ["men" if g == b.grid else "tanks", open, shut])


func _start_fight() -> void:
	var i := 0
	for s in _men():
		var sx := -75.0 if s.team == 0 else 75.0
		s.global_position = _free_spot(vil + Vector2(sx, -40.0 + (i % 20) * 4.0))
		i += 1
	i = 0
	for t in b.tanks:
		t.global_position = _free_spot(vil + Vector2(-100.0 if t.team == 0 else 100.0, -30.0 + i * 15.0))
		i += 1


func _watch() -> void:
	if n % 10 == 0:
		for s in _men():
			samples += 1
			if not b.grid.is_walkable_world(s.global_position):
				var c: Vector2i = b.grid.world_to_cell(s.global_position)
				if b.grid.is_vault(c):
					vaults += 1
					continue
				if b.grid.room_at(s.global_position) != null:
					rooms += 1
					continue
				inside += 1
				if inside <= 10:
					print("[blocked] ", n, " ", s.name, " ", s.global_position, " cell ", c, " state ", s.state)
				where[c] = int(where.get(c, 0)) + 1
	if n % 300 == 0 and mode == "move":
		for r in run:
			if r["tank"]:
				var t = r["o"]
				print("[tank] t=%d %s at %s speed %.1f state %s path %d/%d next %s goal %s" % [n / 30, t.name, t.global_position.snapped(Vector3.ONE * 0.1), t.speed, t.state, t.path_index, t.path.size(), t.path[t.path_index].snapped(Vector3.ONE) if t.path_index < t.path.size() else "-", t.order_goal])
	for r in run:
		if r["t"] < 0.0 and is_instance_valid(r["o"]) and (r["o"].global_position as Vector3).distance_to(r["goal"]) < (9.0 if r["tank"] else 5.0):
			r["t"] = n / 30.0


func _report() -> void:
	print("[check] excluded vaultable cells %d and rooms %d" % [vaults, rooms])
	print("[check] %d s simulated; soldier samples on blocked cells %d of %d, worst cells %s" % [n / 30, inside, samples, where.values().max() if where.size() > 0 else 0])
	if mode == "move":
		for tank in [false, true]:
			var l := run.filter(func(r): return r["tank"] == tank)
			print("[check] %s: %d ordered, %d refused, %d arrived" % ["tanks" if tank else "men", l.size(), l.filter(func(r): return not r["ok"]).size(), l.filter(func(r): return r["t"] >= 0.0).size()])
			for r in l:
				if r["t"] < 0.0:
					print("   missing %s from %s now %s goal %s" % [r["o"].name, r["from"].snapped(Vector3.ONE), r["o"].global_position.snapped(Vector3.ONE), r["goal"].snapped(Vector3.ONE)])
	else:
		var dead := [0, 0]
		for s in b.soldiers:
			if not s.is_alive():
				dead[s.team] += 1
		print("[check] dead %s, tanks %s" % [dead, b.tanks.map(func(t): return "%s alive=%s" % [t.name, t.is_alive() if t.has_method("is_alive") else "?"])])
	print("[check] props broken: %d pieces" % b.structures.destroyed_pieces)


func _props() -> void:
	var space: PhysicsDirectSpaceState3D = b.get_world_3d().direct_space_state
	var kinds := {}
	for bd in b.structures.buildings:
		for i in range(bd.pieces.size()):
			var pc: Dictionary = bd.pieces[i]
			if pc.has("prop") and pc["alive"]:
				var k: String = pc["prop"]["kind"]
				if not kinds.has(k):
					kinds[k] = []
				if kinds[k].is_empty() or kinds[k][-1][2] != pc["prop"]:
					kinds[k].append([bd, i, pc["prop"]])
	print("[check] kind             n   nav    size (m)            blocks low/high  cover pts  blast  tank")
	for k in kinds:
		var l: Array = kinds[k]
		var low := 0
		var high := 0
		var pts := 0
		var m := mini(l.size(), 8)
		for j in range(m):
			var pc: Dictionary = l[j][0].pieces[l[j][1]]
			var c: Vector3 = pc["c"]
			var y: float = c.y - pc["s"].y * 0.5
			var d := Vector3(0, 0, 1) if pc["s"].x > pc["s"].z else Vector3(1, 0, 0)
			for h in [0.4, 1.0]:
				var o := Vector3(c.x, y + h, c.z)
				var q := PhysicsRayQueryParameters3D.create(o - d * 6.0, o + d * 6.0, 1)
				if not space.intersect_ray(q).is_empty():
					if h < 0.5: low += 1
					else: high += 1
			for cp in b.cover.points:
				if Vector2(cp.pos.x - c.x, cp.pos.z - c.z).length() < maxf(pc["s"].x, pc["s"].z) * 0.5 + 2.2:
					pts += 1
		var pc0: Dictionary = l[0][0].pieces[l[0][1]]
		var shell := "holds"
		for pw in [160.0, 450.0, 1500.0]:
			if l[0][2]["alive"]:
				b.structures.blast((pc0["c"] as Vector3) + Vector3(0.6, 0.0, 0.0), pw, 4.0)
				if not l[0][2]["alive"]:
					shell = "at %d" % int(pw)
		var tank := "-"
		if l.size() > 1 and l[-1][2]["alive"]:
			var p1: Dictionary = l[-1][0].pieces[l[-1][1]]
			b.structures.crush(Transform3D(Basis(), p1["c"]), 3.0, 1.5)
			tank = "flattens" if not l[-1][2]["alive"] else "stands"
		print("[check] %-14s %4d  %-6s %-20s %d/%d of %d   %5.1f each  %-8s  %s" % [k, l.size(), pc0["nav"], (pc0["s"] as Vector3).snapped(Vector3.ONE * 0.1), low, high, m, float(pts) / m, shell, tank])
