extends Node3D
## Battle controller.
## Owns the map, cover map, soldiers, visibility (fog of war), shooting and player input.
##
## Command-line (after "--"):
##   --autobattle      both sides AI, prints a summary and quits (headless testing)
##   --seconds=N       autobattle duration in simulated seconds (default 240)
##   --seed=N          fixed random seed
##   --play-soviet     player controls the Soviet squad
##   --test-orders     at 1 s, select the player squad and order it into the village
##   --shots=a,b,c     save screenshots at these simulated seconds, then quit
##   --cam=x,z,dist,yaw  initial camera placement
##   --test-chat       prints what idle men say to each other, with short breaks between the talks
##   --test-tourniquet  the first four men are hit in an arm or a leg and tie it off
##   --follow-cam=D    the camera follows one of the player's men at D metres (for shots)

const NavGrid = preload("res://scripts/world/nav_grid.gd")
const Village = preload("res://scripts/world/village.gd")
const Terrain = preload("res://scripts/world/terrain.gd")
const Soldier = preload("res://scripts/units/soldier.gd")
const Commander = preload("res://scripts/ai/squad_commander.gd")
const CameraRig = preload("res://scripts/camera_rig.gd")
const Hud = preload("res://scripts/ui/hud.gd")
const Fx = preload("res://scripts/fx/fx.gd")
const Overlay = preload("res://scripts/ui/overlay.gd")
const Sound = preload("res://scripts/fx/sound.gd")
const Grenade = preload("res://scripts/combat/grenade.gd")
const Tank = preload("res://scripts/vehicles/tank.gd")
const Shell = preload("res://scripts/combat/shell.gd")
const SoldierDriverScr = preload("res://scripts/units/soldier_driver.gd")
const SoldierPanelScr = preload("res://scripts/ui/soldier_panel.gd")

const MASK_WORLD := 1
const MASK_UNITS := 2
const MASK_VEHICLE := 4
const MASK_TRUNKS := OrganicTrees.TRUNK_LAYER
const FACTION_IDS := ["germany", "soviet"]

var grid
var vgrid  # tanks: obstacles grown by half a hull width, woods and steep slopes closed
var cover
var battle_scars: BattleScars
var crops: CropMap
var terrain
var squad_count := 3  # the player's squads
## Squads per side (the enemy gets one more on hard).
var team_squads := [3, 3]
## 0 easy, 1 normal, 2 hard: changes the enemy (quality, size, how sharp its squads are).
var difficulty := 1
## Started with --autobattle from the command line: print a summary and quit.
var headless_test := false
## Watching the AI fight itself, from the menu.
var spectator := false
## The battle behind the main menu.
var background := false
var sun: DirectionalLight3D
signal battle_finished
var MAP_HALF := 150.0
var map_id := "eastern_sector_1941"
var map_seed := -1  # generated maps: which village (--map-seed=N, else random)
var structures: Structures
var foxholes: Foxholes
var mode := "skirmish"
var capture: Capture = null
var squad_labels := [{}, {}]
var minimap: Minimap
var map_def: Dictionary = {}
const VIEW_RANGE := 90.0
var weather: Weather
var vfx: VfxManager
var river: RiverSystem
var weather_choice := 0
var SPAWN_X := 135.0
var LANES: Array = [-45.0, 0.0, 45.0]
var fx
var sound
var hud
var overlay
var sandbox_ctrl: SandboxController = null
var is_sandbox := false
var sandbox_ai_vs_ai := false
var dev: DevMode = null  # Dev Mode panel, overlays and scenarios
var _want_dev := false
var camera_rig
var driver: TankDriver  # direct control of one of our tanks
var soldier_driver  # direct control of any friendly soldier (T)
var support: Support  # off-map fire support
var engineering: FieldEngineering = null  # mines, sandbags, supply crates, satchels, tank repair
var active_flares: Array = []  # illumination flares revealing night/dusk areas: {pos, r, until}
var world_root: Node3D
var units_root: Node3D
var soldiers: Array = []
var tanks: Array = []
var tank_spotted := [{}, {}]
var test_at := false
var visible_tanks: Array = [{}, {}]
var vehicle_defs: Dictionary = {}
var fire_zones: Array = []
var no_tanks := false
var test_armor := false
var _armor_log: Array = []
var weapons: Dictionary = {}
var factions: Dictionary = {}
var fallen: Fallen = null  # the dead and the burnt tanks of the days before
var grenade_defs: Dictionary = {}
var field_gun_defs: Dictionary = {}
var field_guns: Array = []
var _gun_num := [1, 1]
var live_grenades: Array = []
var last_team_grenade := [-100.0, -100.0]
var covering_fire_until := [-100.0, -100.0]
var _rescue_timer := 0.0
var player_team := 0
var autobattle := false
var autobattle_seconds := 240.0
var sim_time := 0.0
var visible_to: Array = [{}, {}]
var last_known: Array = [{}, {}]
var vis_timer := 0.0
var commanders: Array = []
var _threats := [[], []]
var _threats_at := [-1.0, -1.0]
## Where the player looks from, and whether there are so many men that those far away think less often.
var eye := Vector3.ZERO
var crowded := false
var _frustum: Array[Plane] = []
const CROWD := 80
## Skirmish: the commanders of each side (see Skirmish.seats_from), what was set up for it, whose squad is
## whose, and for whom troops are being put on the field right now.
var seats := [[], []]
var versus := {}
var squad_cmdr := [{}, {}]
var spawning := 0
var selected: Array = []
var event_log: Array = []
var ready_done := false
var game_over := false
var winner := -1
var stats := {"shots": [0, 0], "hits": [0, 0], "kills": [0, 0], "fled": [0, 0], "engaged": [0, 0], "covered": [0, 0], "grenades": [0, 0], "blasts": [0, 0], "throwbacks": [0, 0], "gkills": [0, 0], "gwounds": [0, 0], "downed": [0, 0], "rescued": [0, 0], "bled_out": [0, 0], "surrendered": [0, 0], "tank_shots": [0, 0], "tank_hits": [0, 0], "pens": [0, 0], "ricochets": [0, 0], "nonpens": [0, 0], "tanks_lost": [0, 0], "crew_killed": [0, 0], "at_throws": [0, 0], "tanks_killed_by_inf": [0, 0]}
var _dragging := false
var _drag_start := Vector2.ZERO
var _space: PhysicsDirectSpaceState3D
var test_orders := false
var test_grenade := false
var test_rescue := false
var test_chat := false  # --test-chat: prints what the men say to each other, with short breaks
var test_tourniquet := false  # --test-tourniquet: the first four men are hit in an arm or a leg
var test_vault := false
var test_waypoints := false
var _wp_goal := Vector3.ZERO
var _orders_sent := false
var shot_times: Array = []
var shot_dir := "user://"
var cam_override := ""
## --follow-cam=D: for screenshots, the camera follows one of the player's men at D metres.
var follow_cam := 0.0
## Screenshot of a piece of interface (pause, options, report), for checking the UI.
var ui_test := ""
## Platoon against platoon with armies bought with points (Platoon); null in the other modes.
var platoon: Platoon = null
var _roster = null
## The player is one man of his side and the computer leads everybody (SoldierBattle); null in the other battles.
var soldier_mode = null
var as_soldier := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	randomize()
	if get_tree().has_meta("front_battle") or OS.get_cmdline_user_args().is_empty() or Settings.background or OS.get_cmdline_user_args().has("--menu") or OS.get_cmdline_user_args().has("--qa-smoke") or OS.get_cmdline_user_args().has("--qa-world") or OS.get_cmdline_user_args().has("--qa-river"):
		# Started from the menu: take the battle it set up.
		var b: Dictionary = get_tree().get_meta("front_battle", Settings.battle)
		background = Settings.background
		spectator = bool(b.get("spectator", false)) and not background
		player_team = int(b.get("side", 0))
		no_tanks = not bool(b.get("tanks", true))
		squad_count = clampi(int(b.get("squads", 3)), 1, 3)
		difficulty = clampi(int(b.get("difficulty", 1)), 0, 2)
		weather_choice = int(b.get("weather", 0))
		map_id = str(b.get("map", "eastern_sector_1941"))
		map_seed = int(b.get("seed", -1))
		mode = str(b.get("mode", "skirmish"))
		versus = b.get("versus", {}).duplicate(true)
		if mode == "platoon" or BattleModes.is_operation(mode):
			_roster = b.get("tank_roster" if mode == "armour" else "roster", {}).get(player_team, null) if not spectator or get_tree().has_meta("front_battle") else null
			if _roster == null or (_roster as Dictionary).is_empty():
				_roster = Platoon.default_roster(player_team, mode)
		is_sandbox = (bool(b.get("sandbox", false)) or mode == "sandbox") and not background
		_want_dev = bool(b.get("dev", false)) and is_sandbox
		if background:
			# Behind the menu: always the same quick battle.
			map_id = "eastern_sector_1941"
			mode = "skirmish"
			_roster = null
		if spectator or background:
			autobattle = true
			difficulty = 1
		as_soldier = b.has("soldier") and not autobattle
	# Behind the menu the command line is the menu's, not this battle's.
	var args: PackedStringArray = PackedStringArray() if Settings.background else OS.get_cmdline_user_args()
	for a in args:
		if a == "--autobattle":
			autobattle = true
			headless_test = true
		elif a.begins_with("--roster="):
			# --roster=rifle:2,pz3:1  a platoon battle with this army (tests)
			_roster = {}
			for part in a.get_slice("=", 1).split(",", false):
				_roster[part.get_slice(":", 0)] = int(part.get_slice(":", 1))
		elif a == "--sandbox":
			is_sandbox = true
			mode = "sandbox"
		elif a == "--dev" or a.begins_with("--dev-scenario="):
			_want_dev = true
		elif a.begins_with("--difficulty="):
			difficulty = clampi(int(a.get_slice("=", 1)), 0, 2)
		elif a == "--spectator":
			spectator = true
			autobattle = true
		elif a.begins_with("--ui-test="):
			ui_test = a.get_slice("=", 1)
		elif a.begins_with("--lang="):
			Settings.game["language"] = a.get_slice("=", 1)
		elif a.begins_with("--mode="):
			mode = a.get_slice("=", 1)
		elif a.begins_with("--seats="):
			# --seats=2x3:hard:1000  how many a side, how good, points to start with (tests)
			versus["seats"] = Skirmish.seats_of_text(a.get_slice("=", 1))
			if a.get_slice_count(":") > 2:
				versus["cp"] = int(a.get_slice(":", 2))
		elif a.begins_with("--year="):
			Settings.battle["year"] = float(a.get_slice("=", 1))
		elif a.begins_with("--map="):
			map_id = a.get_slice("=", 1)
		elif a.begins_with("--map-seed="):
			map_seed = int(a.get_slice("=", 1))
		elif a.begins_with("--weather="):
			weather_choice = int(a.get_slice("=", 1))
		elif a.begins_with("--squads="):
			squad_count = clampi(int(a.get_slice("=", 1)), 1, 3)
		elif a.begins_with("--seconds="):
			autobattle_seconds = float(a.get_slice("=", 1))
		elif a.begins_with("--seed="):
			var sv := int(a.get_slice("=", 1))
			seed(sv)
			map_seed = sv
		elif a == "--play-soviet":
			player_team = 1
		elif a == "--test-orders":
			test_orders = true
		elif a == "--test-grenade":
			test_grenade = true
		elif a == "--test-chat":
			test_chat = true
		elif a == "--test-tourniquet":
			test_tourniquet = true
		elif a == "--test-rescue":
			test_rescue = true
		elif a == "--test-vault":
			test_vault = true
		elif a == "--test-waypoints":
			test_waypoints = true
		elif a.begins_with("--shots="):
			for t in a.get_slice("=", 1).split(","):
				shot_times.append(float(t))
		elif a.begins_with("--shot-dir="):
			shot_dir = a.get_slice("=", 1)
		elif a.begins_with("--cam="):
			cam_override = a.get_slice("=", 1)
		elif a.begins_with("--follow-cam="):
			follow_cam = float(a.get_slice("=", 1))
		elif a == "--no-tanks":
			no_tanks = true
		elif a == "--test-at":
			test_at = true
		elif a == "--test-support":
			test_support = 1
		elif a.begins_with("--test-buy="):
			test_buy = a.get_slice("=", 1).split(",")
		elif a.begins_with("--test-drive"):
			test_drive = a.get_slice("=", 1) if a.contains("=") else "drive"
		elif a == "--test-armor":
			test_armor = true
			autobattle = true
	if mode == "armour":
		no_tanks = false
	if OS.get_cmdline_user_args().has("--as-soldier"):
		as_soldier = true
	team_squads = [squad_count, squad_count]
	if difficulty == 2:
		team_squads[1 - player_team] = squad_count + 1
	if mode == "versus":
		difficulty = 1  # every computer commander has his own
		seats = Skirmish.seats_from(versus, player_team, autobattle)
		for t in 2:
			team_squads[t] = seats[t].size() * Skirmish.SQUADS
			for sq in team_squads[t]:
				squad_cmdr[t][sq] = sq / Skirmish.SQUADS
	weapons = _load_json("res://data/weapons.json")
	factions = _load_json("res://data/factions.json")
	if OS.get_cmdline_user_args().has("--swap-squads"):
		# Balance test: each side fights with the other's men and weapons. Tells the map from the troops.
		var other: Array = factions["germany"]["squad"]
		factions["germany"]["squad"] = factions["soviet"]["squad"]
		factions["soviet"]["squad"] = other
	grenade_defs = _load_json("res://data/grenades.json")
	vehicle_defs = _load_json("res://data/vehicles.json")
	field_gun_defs = _load_json("res://data/field_guns.json")

	world_root = Node3D.new()
	world_root.name = "World"
	world_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world_root)
	if map_seed < 0 and map_id in MapDefs.GENERATED:
		map_seed = randi() % 1000000
	WorldPipeline.country = get_tree().get_meta("front_battle", {}).get("country", _country_arg())
	map_def = MapDefs.get_map(map_id, map_seed)
	if map_def.has("seed"):
		map_seed = int(map_def["seed"])
	MAP_HALF = float(map_def["half"])
	SPAWN_X = float(map_def["spawn_x"])
	LANES = map_def["lanes"]
	Loading.step("Surveying the ground", 0.08)
	terrain = Terrain.new()
	terrain.configure(map_def)
	_setup_environment()
	terrain.generate(1941 if not map_def.has("seed") else map_seed)
	river = RiverSystem.new()
	river.setup_for_terrain(terrain, 1941 if not map_def.has("seed") else map_seed)
	river.carve_into_terrain(terrain)
	Loading.step("Laying the roads and the river", 0.15)
	terrain.build(world_root)
	river.build_visuals(world_root)
	Loading.step("Sowing the fields", 0.23)
	battle_scars = BattleScars.new()
	world_root.add_child(battle_scars)
	battle_scars.setup(terrain)
	crops = CropMap.new()
	world_root.add_child(crops)
	crops.setup(self, terrain)
	vfx = VfxManager.new()
	vfx.battle = self
	world_root.add_child(vfx)
	if OS.get_cmdline_user_args().has("--test-scars"):
		call_deferred("_seed_scars_showcase")
	var nav_cell := 2.5 if MAP_HALF > 650.0 else (2.0 if MAP_HALF > 350.0 else 1.0)
	grid = NavGrid.new(MAP_HALF, nav_cell)
	if river != null:
		river.apply_nav_blocking(grid, null)
	Loading.step("Raising the villages", 0.25)
	Village.new().build(world_root, grid, terrain)
	structures = Structures.new()
	world_root.add_child(structures)
	structures.setup(self, grid, terrain, map_seed)
	foxholes = Foxholes.new()
	world_root.add_child(foxholes)
	foxholes.setup(self)
	var bp_bldgs: Array = map_def.get("blueprint_buildings", [])
	for building in bp_bldgs:
		ModularBuildingKit.block_ground(grid, building)
		HouseRoom.open_up(structures, grid, terrain, building)
	if not bp_bldgs.is_empty():
		HouseWreck.warm()
	if map_def.has("blueprint"):
		var snow := str(map_def["blueprint"].params.get("biome", "")) == "WINTER"
		var wf := PropField.new()
		world_root.add_child(wf)
		wf.setup(structures, terrain, grid)
		wf.snowed = snow
		for pit in SetDresser.new().build_steppe(wf, terrain, battle_scars, map_seed, snow):
			var at: Vector3 = terrain.on_ground(Vector3(pit[0].x, 0.0, pit[0].y))
			if foxholes._free(grid.world_to_cell(at), at, null):
				foxholes.dig(foxholes.begin(at, Vector3(pit[1].x, 0.0, pit[1].y), null), 1.0)
		foxholes.finish_all()
		print("[props] ", wf.count)
	if map_def.has("plan"):
		structures.dig_craters = true
		var legacy_plan: Array = []
		var modular_plan: Array = []
		for pe in map_def["plan"]:
			if str(pe.get("t", "")).begins_with("modular_"):
				modular_plan.append(pe)
			else:
				legacy_plan.append(pe)
		if not legacy_plan.is_empty():
			UkrBuild.new().build_plan(structures, terrain, legacy_plan, map_seed)
		if not modular_plan.is_empty():
			var mod_holder := Node3D.new()
			mod_holder.name = "ModularBuildings"
			world_root.add_child(mod_holder)
			var mod_rng := RandomNumberGenerator.new()
			mod_rng.seed = map_seed ^ 0x41B1
			for me in modular_plan:
				ModularBuildingKit.build_entry(mod_holder, me, terrain, mod_rng)
				ModularBuildingKit.block_ground(grid, me)
				HouseRoom.open_up(structures, grid, terrain, me)
			HouseWreck.warm()
		Loading.step("Setting up the yards", 0.28)
		if map_def.has("parcels"):
			var field := PropField.new()
			world_root.add_child(field)
			field.setup(structures, terrain, grid)
			SetDresser.new().build(field, terrain, battle_scars, modular_plan, map_seed)
			Loading.step("Clearing the wrecks off the road", 0.46)
			fallen = Fallen.new()
			fallen.battle = self
			world_root.add_child(fallen)
			for q in (map_def.get("war", {}) as Dictionary).get("bodies", []):
				battle_scars.bare_ground(terrain.on_ground(Vector3(q[1].x, 0.0, q[1].y)), 0.8)
				crops.stamp(q[1].x, q[1].y, 1.4)
			for q in (map_def.get("war", {}) as Dictionary).get("props", []):
				var trod: float = {"stretcher": 1.6, "grave_de": 1.3, "grave_su": 1.3, "refugee_cart": 2.0, "refugee_goods": 1.6}.get(q[0], 0.0)
				if trod > 0.0:
					battle_scars.bare_ground(terrain.on_ground(Vector3(q[1].x, 0.0, q[1].y)), trod * 0.6)
					crops.stamp(q[1].x, q[1].y, trod)
			fallen.put_wrecks((map_def.get("war", {}) as Dictionary).get("wrecks", []))
			# Rifle pits from before the battle, finished and empty: whoever gets there first has them.
			for pit in (map_def.get("war", {}) as Dictionary).get("pits", []):
				var at: Vector3 = terrain.on_ground(Vector3(pit[0].x, 0.0, pit[0].y))
				if foxholes._free(grid.world_to_cell(at), at, null):
					foxholes.dig(foxholes.begin(at, Vector3(pit[1].x, 0.0, pit[1].y), null), 1.0)
			foxholes.finish_all()
			print("[props] ", field.count)
		elif map_def.has("detail_props"):
			var det_holder := Node3D.new()
			det_holder.name = "WorldDetails"
			world_root.add_child(det_holder)
			ModularBuildingKit.spawn_detail_props(det_holder, map_def["detail_props"], terrain)
		log_event("Map: sector %dm, seed %d (%d buildings) [F3 perf]" % [int(MAP_HALF * 2.0), int(map_def.get("seed", map_seed)), structures.buildings.size() + modular_plan.size()])
		if map_def.has("validation"):
			var val: Dictionary = map_def["validation"]
			print("[MapValidator] id=%s seed=%d size=%dm ok=%s attempts=%d fixes=%d stats=%s" % [
				map_id, int(map_def.get("seed", map_seed)), int(MAP_HALF * 2.0),
				str(val.get("ok", false)), int(val.get("attempt", 1)),
				(val.get("fixes", []) as Array).size(), str(val.get("stats", {}))
			])
	Loading.step("Issuing uniforms", 0.55)
	const Sleeves := preload("res://scripts/units/bare_arms.gd")
	Sleeves.warm("de")
	Sleeves.warm("su")
	# Both navigation grids use the same cell centres. Reuse the first slope
	# sample during loading only, so crater updates always read live heights.
	Loading.step("Reading the map", 0.59)
	var slopes := PackedFloat64Array()
	slopes.resize(grid.SIZE.x * grid.SIZE.y)
	slopes.fill(-1.0)
	vgrid = _build_vehicle_grid(slopes)
	grid.apply_terrain(terrain, slopes)
	slopes.clear()
	units_root = Node3D.new()
	units_root.name = "Units"
	world_root.add_child(units_root)
	fx = Fx.new()
	fx.name = "Fx"
	fx.battle = self
	world_root.add_child(fx)
	Loading.step("Planting the woods", 0.65)
	Scenery.new().build(world_root, terrain, weather.preset, fx, structures)
	Loading.step("Laying the field telephone", 0.67)
	sound = Sound.new()
	sound.name = "Sound"
	world_root.add_child(sound)
	camera_rig = CameraRig.new()
	add_child(camera_rig)
	camera_rig.position = Vector3(-(SPAWN_X - 20.0) if player_team == 0 else SPAWN_X - 20.0, 0.0, 0.0)
	camera_rig.distance = WorldMetrics.CAM_DEFAULT_DIST
	camera_rig._target_distance = WorldMetrics.CAM_DEFAULT_DIST
	camera_rig.terrain = terrain
	weather.dress(camera_rig, terrain.material)
	sound.setup(self, camera_rig, weather.time_key, weather.raining)
	if cam_override != "":
		var c := cam_override.split(",")
		camera_rig.position = Vector3(float(c[0]), 0.0, float(c[1]))
		camera_rig.distance = maxf(WorldMetrics.CAM_MIN_DIST, float(c[2]))
		camera_rig._target_distance = camera_rig.distance
		if c.size() > 3:
			camera_rig.yaw = float(c[3])
	if background:
		camera_rig.orbit = true
		camera_rig.position = Vector3(0.0, 0.0, 0.0)
		camera_rig.distance = 110.0 * MAP_HALF / 150.0
		camera_rig._target_distance = camera_rig.distance
	hud = Hud.new()
	hud.battle = self
	add_child(hud)
	var perf_ov := PerfOverlay.new()
	perf_ov.battle_ref = self
	add_child(perf_ov)
	head_tags = SoldierHeadTags.new()
	head_tags.battle = self
	add_child(head_tags)
	soldier_chat = SoldierChat.new()
	soldier_chat.battle = self
	add_child(soldier_chat)
	radial_menu = RadialOrderMenu.new()
	add_child(radial_menu)
	radial_menu.order_chosen.connect(_execute_radial_order)
	overlay = Overlay.new()
	overlay.battle = self
	add_child(overlay)
	if not background:
		var fow := FowOverlay.new()
		world_root.add_child(fow)
		fow.setup(self)
		minimap = Minimap.new(self)
		hud.add_child(minimap)
		order_cursor = OrderCursor.new(self)
		world_root.add_child(MarchTrail.new(self))
		ghosts = MoveGhosts.new(self)
		world_root.add_child(ghosts)
		hud.add_child(order_cursor)
		hud.move_child(order_cursor, 0)
		hud.bar = CommandBar.new(self)
		follow_view = FollowView.new(self)
		hud.add_child(follow_view)
		camera_rig.blocked = func(a: Vector3, b: Vector3) -> bool: return not _space.intersect_ray(PhysicsRayQueryParameters3D.create(a, b, MASK_WORLD)).is_empty()
		hud.add_child(hud.bar)
		hud.tank_panel = TankPanel.new(self)
		hud.add_child(hud.tank_panel)
		hud.soldier_panel = SoldierPanelScr.new(self)
		hud.add_child(hud.soldier_panel)
	driver = TankDriver.new()
	driver.battle = self
	add_child(driver)
	soldier_driver = SoldierDriverScr.new()
	soldier_driver.battle = self
	add_child(soldier_driver)
	if background:
		hud.visible = false
		overlay.visible = false
	Settings.changed.connect(_apply_settings)

	# Physics bodies need a couple of frames before rays can hit them.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_space = get_world_3d().direct_space_state
	if fallen != null:
		fallen.lay(map_def["war"].get("bodies", []), map_seed)
		var lr := RandomNumberGenerator.new()
		lr.seed = map_seed ^ 0x10057
		for it in map_def["war"].get("lost", []):
			fallen.loose(it[0][lr.randi() % (it[0] as Array).size()], it[1], lr)
	Loading.step("Finding cover", 0.8)
	cover = CoverMap.new()
	cover.live_vehicles = func() -> Array: return (active_tanks(0) + active_tanks(1)).map(func(t): return t.get_rid())
	cover.build(_space, grid, terrain)
	cover.add_rooms(grid.rooms)
	engineering = FieldEngineering.new()
	world_root.add_child(engineering)
	engineering.setup(self)
	Loading.step("Bringing up the troops", 0.92)
	if test_armor:
		ready_done = true
		_armor_test()
		return
	if is_sandbox:
		camera_rig.position = Vector3(0.0, 0.0, 0.0)
		team_squads = [0, 0]
		sandbox_ctrl = SandboxController.new()
		add_child(sandbox_ctrl)
		sandbox_ctrl.setup(self)
	elif mode not in ["capture", "versus"] and (_roster != null or BattleModes.is_operation(mode)):
		if _roster == null:
			_roster = Platoon.default_roster(player_team, mode)
		team_squads = [0, 0]
		if BattleModes.is_operation(mode):
			platoon = Operation.new()
			capture = platoon
			platoon.name = "Operation"
			world_root.add_child(platoon)
			(platoon as Operation).open(self, mode, _roster)
		else:
			platoon = Platoon.new()
			platoon.name = "Platoon"
			world_root.add_child(platoon)
			platoon.setup(self)
			platoon.deploy(_roster)
		for c in commanders:
			var men := squad_members(c.team, c.squad)
			c.lane_z = clampf(men[0].global_position.z, -60.0, 60.0) if not men.is_empty() else 0.0
			if not autobattle:
				c.timer = 10.0 + c.squad * 2.0  # the enemy waits a little before moving out
	else:
		_spawn_team(0)
		_spawn_team(1)
		if not no_tanks and mode != "versus":  # there they are bought
			_spawn_tanks(0)
			_spawn_tanks(1)
		for sq in range(team_squads[1 - player_team]):
			var enemy_ai = Commander.new(self, 1 - player_team, sq)
			if not autobattle:
				enemy_ai.timer = 10.0 + sq * 4.0  # the enemy waits a little before moving out
			_set_pace(enemy_ai)
			commanders.append(enemy_ai)
		for sq in range(team_squads[player_team]):
			if autobattle or as_soldier or squad_cmdr[player_team].get(sq, 0) != 0:
				var own_ai = Commander.new(self, player_team, sq)
				_set_pace(own_ai)
				commanders.append(own_ai)
	if platoon == null:  # its units are toughened as they appear
		_apply_difficulty()
	if mode in ["capture", "versus"]:
		capture = Skirmish.new() if mode == "versus" else Capture.new()
		capture.name = "Capture"
		world_root.add_child(capture)
		capture.setup(self)
		var cui := CaptureUi.new(self)
		hud.add_child(cui)
		hud.capture_ui = cui
		if mode == "versus":
			hud.diorama_hud.add_child(CommandersPanel.new(self))
		hud._build_help()
		if background:
			cui.visible = false
	support = Support.new()
	support.name = "Support"
	world_root.add_child(support)
	support.setup(self)
	collapse.setup(self)
	if not background:
		var sp := SupportPanel.new(self)
		hud.add_child(sp)
		hud.support_panel = sp
		hud.dim_to_front()
	if ui_test != "":
		_run_ui_test()
	log_event("Cover points generated from map geometry: %d" % cover.points.size())
	log_event("Weather: %s" % weather.display_name())
	if spectator or background:
		log_event("%s (%d squads, %d tanks) against %s (%d squads, %d tanks)." % [team_name(0), team_squads[0], active_tanks(0).size(),
			team_name(1), team_squads[1], active_tanks(1).size()])
	elif not as_soldier:
		_intro_message()
	ready_done = true
	Loading.done()
	if cam_override == "" and not background and not is_sandbox:
		_look_at_own_men()
	_apply_settings()
	if _want_dev and is_sandbox:
		open_dev_mode()
		return
	if as_soldier:
		soldier_mode = SoldierBattle.new()
		soldier_mode.battle = self
		add_child(soldier_mode)
		if platoon != null:
			platoon.begin()
		soldier_mode.start(get_tree().get_meta("front_battle", {}).get("soldier", {}))
		return
	if headless_test:
		_self_test()
	elif not test_orders and shot_times.is_empty() and not autobattle:
		# Deployment phase: the battle starts paused so the player can place the squad.
		if platoon != null:
			platoon.deploying = true
		set_game_paused(true, "DEPLOYMENT - give orders, then press %s to start" % Settings.key_name("pause").to_upper())


## Who buys troops here: Capture or Platoon, null where nothing is bought.
func army() -> Capture:
	return capture if capture != null else platoon


## The battle opens looking at our own troops, not at an empty field.
func _look_at_own_men() -> void:
	var own: Array = active_soldiers(player_team).filter(mine)
	if own.is_empty():
		own = active_tanks(player_team).filter(mine)
	if own.is_empty():
		return
	var c := Vector3.ZERO
	for s in own:
		c += s.global_position
	c /= own.size()
	var best: Vector3 = own[0].global_position
	for s in own:
		if s.global_position.distance_to(c) < best.distance_to(c):
			best = s.global_position
	# A little towards the enemy: the ground ahead matters, the edge of the map does not.
	camera_rig.position = best + Vector3(8.0 if player_team == 0 else -8.0, 0.0, 0.0)


func open_dev_mode() -> void:
	if dev != null:
		return
	dev = DevMode.new()
	add_child(dev)
	dev.setup(self)


func _load_json(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text())
	return data if data is Dictionary else {}


func _setup_environment() -> void:
	weather = Weather.new()
	weather.name = "Weather"
	weather.battle = self
	add_child(weather)
	weather.process_mode = Node.PROCESS_MODE_PAUSABLE
	weather.setup(self, weather_choice)
	sun = weather.sun
	sun.shadow_enabled = int(Settings.video["shadows"]) > 0


var _used_names := [{}, {}]


func _spawn_team(team: int) -> void:
	var f: Dictionary = factions[FACTION_IDS[team]]
	var squad: Array = f["squad"]
	var x := -SPAWN_X if team == 0 else SPAWN_X
	for sq in range(team_squads[team]):
		var at := Vector3(x, 0.0, lane_for(team, sq))
		# In large capture battles, the point squad has already marched to
		# the approaches. The remaining squads and reinforcements use the rear.
		if mode in ["capture", "versus"] and MAP_HALF >= 500.0 and not get_tree().has_meta("front_battle") and not test_at:
			var flags: Array = map_def["flags"]
			var centre: Vector2 = flags[flags.size() / 2][1]
			var side := -1.0 if team == 0 else 1.0
			var forward := Vector3(clampf(centre.x, -85.0, 85.0) + side * (112.0 + 55.0 * (sq if seats[team].is_empty() else sq % 2)), 0.0, centre.y + clampf(at.z, -60.0, 60.0))
			var cell: Vector2i = grid.nearest_walkable(grid.world_to_cell(clamp_to_map(forward)))
			if cell.x >= 0:
				var spot: Vector3 = grid.cell_to_world(cell)
				if not grid.find_path(spot, Vector3(centre.x, 0.0, centre.y)).is_empty():
					at = spot
		_place_squad(team, sq, squad, at)


## Where each man of a squad stands when it appears at `at` looking along `fwd`: {man: {pos, watch}}.
func squad_spots(men: Array, at: Vector3, fwd: Vector3, form_kind: int, rng_seed: int) -> Dictionary:
	var out := FormationManager.compute_slots(men, at, fwd, form_kind, 2.35, cover, rng_seed)
	for m in men:
		var pos: Vector3 = out[m]["pos"] if out.has(m) else at
		var cell: Vector2i = grid.nearest_walkable(grid.world_to_cell(clamp_to_map(pos)))
		if cell.x < 0:
			cell = grid.nearest_walkable(grid.world_to_cell(clamp_to_map(at)))
		pos = grid.cell_to_world(cell)
		pos.y = terrain.h(pos)
		out[m] = {"pos": pos, "watch": out[m]["watch"] if out.has(m) else fwd}
	return out


## look / form: direction and formation number chosen by hand (Dev Mode); otherwise it faces the enemy side.
func _place_squad(team: int, sq: int, slots: Array, at: Vector3, look := Vector3.ZERO, form := -1) -> void:
	var f: Dictionary = factions[FACTION_IDS[team]]
	var squad_used_lasts: Dictionary = {}
	var form_kind := FormationManager.choose_contextual("", false, false, sq if form < 0 else form)
	var fwd := look if look != Vector3.ZERO else Vector3(signf(-at.x), 0.0, 0.0)
	if fwd.length_squared() < 0.1:
		fwd = Vector3(1.0, 0.0, 0.0)
	var spawned: Array = []
	for i in range(slots.size()):
		var slot: Dictionary = slots[i].merged({"weapon": Era.gun(slots[i]["weapon"])}, true)  # what he carried by that date
		var s = Soldier.new()
		s.name = "%s_%d_%d" % [FACTION_IDS[team], sq, i]
		s.squad_id = sq
		s.cmdr = squad_cmdr[team].get(sq, 0)
		units_root.add_child(s)
		spawned.append({"s": s, "slot": slot, "i": i})
	var men_nodes: Array = []
	for item in spawned:
		men_nodes.append(item["s"])
	var spots := squad_spots(men_nodes, at, fwd, form_kind, (sq if form < 0 else form) * 997 + team * 31 + 1941)
	for item in spawned:
		var s = item["s"]
		var slot: Dictionary = item["slot"]
		var i: int = item["i"]
		var pos: Vector3 = spots[s]["pos"]
		s.setup(self, team, i, f, slot, weapons[slot["weapon"]], _make_name(f, slot, _used_names[team], squad_used_lasts), pos)
		s.watch_dir = spots[s]["watch"]
		s.facing = spots[s]["watch"]
		soldiers.append(s)
		if level_of(team, s.cmdr) != 1:
			_harden(s)
		_from_campaign(s)


## A new squad in the middle of the battle (capture mode reinforcements). Returns its number.
func spawn_squad(team: int, slots: Array, at: Vector3, label: String, look := Vector3.ZERO, form := -1) -> int:
	var sq: int = team_squads[team]
	team_squads[team] += 1
	squad_cmdr[team][sq] = spawning
	if label != "":
		squad_labels[team][sq] = label
	_place_squad(team, sq, slots, at, look, form)
	if commander_teams().has(team) and (spawning != 0 or team != player_team or autobattle or as_soldier or sandbox_ai_vs_ai):
		var c = Commander.new(self, team, sq)
		_set_pace(c)
		commanders.append(c)
		if capture != null:
			capture.plan.call_deferred(team)
	return sq


## Sandbox spawner: places a custom infantry squad directly at world position `at`.
func spawn_sandbox_squad(team: int, unit_id: String, at: Vector3, look := Vector3.ZERO, form := -1) -> int:
	var sq_def := sandbox_squad(team, unit_id)
	return spawn_squad(team, sq_def["slots"], at, sq_def["label"], look, form)


## Sandbox 2.0 universal unit spawner: handles ANY Wave 1-4 reinforcement item (infantry,
## mounted mechanized squad + embarked passengers, any of the 47 vehicles, or any of the 8 field guns)!
func spawn_sandbox_unit(team: int, unit_id: String, at: Vector3, yaw := 0.0, src_faction_idx := -1):
	var f_idx := src_faction_idx if src_faction_idx >= 0 else team
	var fac_dict: Dictionary = factions[FACTION_IDS[clampi(f_idx, 0, FACTION_IDS.size() - 1)]]
	var reinf_item: Dictionary = {}
	for it in fac_dict.get("reinforcements", []):
		if str(it.get("id", "")) == unit_id:
			reinf_item = it
			break
	if reinf_item.is_empty():
		# Fallback search across both factions for cross-faction sandbox kits
		for fk in FACTION_IDS:
			for it in factions[fk].get("reinforcements", []):
				if str(it.get("id", "")) == unit_id:
					reinf_item = it
					break
			if not reinf_item.is_empty():
				break
	# 1. Mounted mechanized/motorized squad (transport + embarked infantry!)
	if reinf_item.has("transport"):
		var t = spawn_sandbox_tank(team, str(reinf_item["transport"]), at, yaw)
		var raw_slots = reinf_item.get("slots", [])
		var slots_arr: Array = fac_dict.get("squad", []) if raw_slots is String else raw_slots
		var sq_id: int = spawn_squad(team, slots_arr, t.global_position if t != null else at, str(reinf_item.get("label", reinf_item.get("name", unit_id))))
		if t != null:
			for s in squad_members(team, sq_id):
				t.embark_soldier(s, true)
		return t
	# 2. Towed/crewed Field Gun (all 8 guns)
	var fg_key: String = str(reinf_item.get("field_gun", unit_id if field_gun_defs.has(unit_id) else ""))
	if fg_key != "" and field_gun_defs.has(fg_key):
		var fg = spawn_field_gun(team, fg_key, at, true)
		if fg != null:
			fg.heading = yaw
			fg.rotation.y = yaw
		return fg
	# 3. Vehicle / Tank / SPAA / Rocket / Flame / Transport (all 47 vehicles)
	var tk_key: String = str(reinf_item.get("tank", unit_id if vehicle_defs.has(unit_id) else ""))
	if tk_key != "" and vehicle_defs.has(tk_key):
		return spawn_sandbox_tank(team, tk_key, at, yaw)
	# 4. Wave 1-4 Infantry Squad from factions.json (or legacy Dev Mode IDs)
	if not reinf_item.is_empty() and reinf_item.has("slots"):
		var raw_s = reinf_item["slots"]
		reinf_item = Era.item(reinf_item)
		raw_s = reinf_item["slots"]
		var slots2: Array = fac_dict.get("squad", []) if raw_s is String else raw_s
		var look_v := Vector3(-sin(yaw), 0.0, -cos(yaw))
		return spawn_squad(team, slots2, at, str(reinf_item.get("label", reinf_item.get("name", unit_id))), look_v)
	return spawn_sandbox_squad(team, unit_id, at, Vector3(-sin(yaw), 0.0, -cos(yaw)))


## Wipes all units, vehicles, field guns and engineering items cleanly during Sandbox 2.0 resets.
func clear_sandbox_units() -> void:
	selected.clear()
	for s in soldiers:
		if is_instance_valid(s): s.queue_free()
	soldiers.clear()
	for t in tanks:
		if is_instance_valid(t): t.queue_free()
	tanks.clear()
	for fg in field_guns:
		if is_instance_valid(fg): fg.queue_free()
	field_guns.clear()
	commanders.clear()
	team_squads = [0, 0]
	squad_labels = [{}, {}]
	squad_cmdr = [{}, {}]
	if engineering != null and engineering.has_method("clear_all"):
		engineering.clear_all()
	if foxholes != null and foxholes.has_method("clear"):
		foxholes.clear()


## Who is in a Sandbox squad: {"label", "slots": [{role, rank, weapon, skill}]}.
func sandbox_squad(team: int, unit_id: String) -> Dictionary:
	var f: Dictionary = factions[FACTION_IDS[team]]
	var base_slots: Array = f.get("squad", [])
	var slots: Array = []
	var label := "Rifle Squad"
	if unit_id == "smg_sq":
		label = "SMG Squad"
		var w := "mp40" if team == 0 else "ppsh41"
		for i in range(5):
			slots.append({"role": "submachine", "rank": "NCO" if i == 0 else "Pvt", "weapon": w, "skill": 1.05})
	elif unit_id == "mg_team":
		label = "MG Team"
		var mg_w := "mg34" if team == 0 else "dp28"
		var rf_w := "kar98k" if team == 0 else "mosin"
		slots.append({"role": "mg", "rank": "Cpl", "weapon": mg_w, "skill": 1.1})
		slots.append({"role": "rifle", "rank": "Pvt", "weapon": rf_w, "skill": 1.0})
		slots.append({"role": "rifle", "rank": "Pvt", "weapon": rf_w, "skill": 1.0})
	elif unit_id == "sniper":
		label = "Sniper Team"
		var rf_w := "kar98k" if team == 0 else "mosin"
		slots.append({"role": "sniper", "rank": "Sgt", "weapon": rf_w, "skill": 1.45})
		slots.append({"role": "rifle", "rank": "Pvt", "weapon": rf_w, "skill": 1.1})
	elif unit_id == "mortar":
		label = "Mortar Team"
		var rf_w := "kar98k" if team == 0 else "mosin"
		for i in range(3):
			slots.append({"role": "rifle", "rank": "Cpl" if i == 0 else "Pvt", "weapon": rf_w, "skill": 1.0})
	else:
		slots = base_slots.slice(0, mini(6, base_slots.size()))
	if slots.is_empty():
		var rf_w := "kar98k" if team == 0 else "mosin"
		slots.append({"role": "rifle", "rank": "Pvt", "weapon": rf_w, "skill": 1.0})
	return {"label": label, "slots": slots}


## Sandbox spawner: places any vehicle/tank directly at world position `at` with orientation `yaw`.
func spawn_sandbox_tank(team: int, kind: String, at: Vector3, yaw := 0.0):
	if not vehicle_defs.has(kind):
		if not vehicle_defs.is_empty():
			kind = str(vehicle_defs.keys()[0])
		else:
			return null
	var f: Dictionary = factions[FACTION_IDS[team]]
	var used := {}
	var names: Array = []
	for cd in vehicle_defs[kind]["crew"]:
		names.append(_crew_name(f, cd["station"], used))
	var t = Tank.new()
	t.name = "%s_sb_tank_%d" % [FACTION_IDS[team], tanks.size()]
	var pos := Vector3(at.x, terrain.h(at), at.z)
	t.position = pos  # while paused its body stays where it first entered the world
	units_root.add_child(t)
	t.setup(self, team, kind, vehicle_defs[kind], f, 200 + tanks.size(), pos, names)
	t.heading = yaw
	t.rotation.y = yaw
	tanks.append(t)
	return t


## Which teams the AI commands: always the enemy, and the player's side when nobody plays it (or Sandbox AI vs AI).
func commander_teams() -> Array:
	return [0, 1] if (autobattle or as_soldier or sandbox_ai_vs_ai or seats[player_team].size() > 1) else [1 - player_team]


## Is it the player's own to select and order? An ally's troops are not.
func mine(u) -> bool:
	return not as_soldier and u.team == player_team and u.cmdr == 0


## Does the computer lead this man, tank or gun?
func ai_led(u) -> bool:
	return autobattle or as_soldier or sandbox_ai_vs_ai or u.team != player_team or u.cmdr != 0


## The player's squads in the order they came, the fallen ones too: 1, 2, 3 on the keys.
func my_squads() -> Array:
	return range(team_squads[player_team]).filter(func(sq): return squad_cmdr[player_team].get(sq, 0) == 0)


## How good the computer is in a commander's place: 0 easy, 1 normal (also the player's own men), 2 hard, 3 veteran.
func level_of(team: int, cmdr: int) -> int:
	if cmdr < seats[team].size():
		return int(seats[team][cmdr]["level"])
	return difficulty if team != player_team else 1


func _set_pace(c) -> void:
	var level := level_of(c.team, squad_cmdr[c.team].get(c.squad, 0))
	c.think_interval = [4.5, 3.0, 2.2, 1.7][level]
	c.flank_interval = [16.0, 10.0, 7.0, 5.0][level]


## Toggles live AI vs AI autonomous command in Sandbox 2.0, attaching/detaching SquadCommanders for player_team squads.
func set_sandbox_ai_vs_ai(on: bool) -> void:
	sandbox_ai_vs_ai = on
	if on:
		for sq in range(team_squads[player_team]):
			var has_c := commanders.any(func(c): return c.team == player_team and c.squad == sq)
			if not has_c and not squad_members(player_team, sq).is_empty():
				var c = Commander.new(self, player_team, sq)
				c.think_interval = 2.5
				c.flank_interval = 9.0
				commanders.append(c)
	else:
		commanders = commanders.filter(func(c): return c.team != player_team)


func end_battle(w: int, reason: String) -> void:
	if game_over:
		return
	game_over = true
	winner = w
	end_reason = reason
	log_event(reason)
	log_event(("%s win." % team_name(w)) if w >= 0 else "Draw.")
	_on_game_over()


func squad_name(team: int, sq: int) -> String:
	if squad_labels[team].has(sq):
		return str(squad_labels[team][sq])
	var names: Array = factions[FACTION_IDS[team]].get("squad_names", ["1st Squad", "2nd Squad", "3rd Squad"])
	if sq < names.size():
		return names[sq]
	# Rifle squads bought later keep counting.
	var rifle := 0
	for k in range(sq + 1):
		if not squad_labels[team].has(k):
			rifle += 1
	return str(factions[FACTION_IDS[team]].get("squad_name_fmt", "Squad %d")) % rifle


func squad_members(team: int, sq: int) -> Array:
	var out: Array = []
	for s in soldiers:
		if s.team == team and s.squad_id == sq and s.is_active():
			out.append(s)
	return out


func _spawn_tanks(team: int) -> void:
	var f: Dictionary = factions[FACTION_IDS[team]]
	var kinds: Array = f.get("tanks", []).map(func(k): return Era.tank(k))
	if get_tree().has_meta("front_battle"):
		var fb: Dictionary = get_tree().get_meta("front_battle")
		if fb.has("armour"):
			kinds = kinds.slice(0, int(fb["armour"][team]))
	# Test flag: --tanks=GERMAN,IDS|SOVIET,IDS overrides the starting tanks.
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tanks="):
			var sides := a.get_slice("=", 1).split("|")
			if sides.size() > team:
				kinds = Array(sides[team].split(",", false))
	if difficulty == 0 and team != player_team and kinds.size() > 1:
		kinds.pop_back()  # easy: one enemy tank fewer
	var n := kinds.size()
	var nums: Array = f.get("tank_numbers", [])
	var used := {}
	for i in range(n):
		var k: String = kinds[i]
		if not vehicle_defs.has(k):
			continue
		var z := 0.0
		if n == 2:
			z = [-24.0, 24.0][i]
		elif n >= 3:
			z = -32.0 + 64.0 * i / float(n - 1)
		var pos := _tank_spawn_point(team, z)
		var t = Tank.new()
		t.name = "%s_tank_%d" % [FACTION_IDS[team], i]
		units_root.add_child(t)
		var names: Array = []
		var crew_def: Array = vehicle_defs[k]["crew"]
		for cd in crew_def:
			names.append(_crew_name(f, cd["station"], used))
		if test_at:
			# Close-assault test: one lone tank parked out in front, no escort, no enemy tanks.
			if team == 1 or i > 0:
				t.queue_free()
				continue
			pos = vgrid.cell_to_world(vgrid.world_to_cell(Vector3(45.0, 0.0, -20.0)))
		t.setup(self, team, k, vehicle_defs[k], f, int(nums[i]) if i < nums.size() else 100 + i, pos, names)
		if test_at:
			t.hold_position = true
		tanks.append(t)


## A tank bought in the capture mode: it drives in from our edge.
func spawn_tank(team: int, kind: String, z: float, at_edge := false):
	if not vehicle_defs.has(kind):
		return null
	# Real variants in their June 1941 proportions (e.g. T-34 with the F-34 or the L-11 gun).
	var vars: Array = vehicle_defs[kind].get("variants", [])
	if Era.now() >= 1944.0:  # the newest build of each
		kind = {"pz4": "pz4_f", "t34": "t34", "pz3": "pz3", "kv1": "kv1e"}.get(kind, kind)
		vars = []
	if not vars.is_empty():
		var r := randf()
		for v in vars:
			r -= float(v[1])
			if r <= 0.0 and vehicle_defs.has(str(v[0])):
				kind = str(v[0])
				break
	var f: Dictionary = factions[FACTION_IDS[team]]
	var used := {}
	var names: Array = []
	for cd in vehicle_defs[kind]["crew"]:
		names.append(_crew_name(f, cd["station"], used))
	var num := 0
	var nums: Array = f.get("tank_numbers", [])
	for t in tanks:
		if t.team == team:
			num = maxi(num, t.number)
	num = maxi(num + 1, int(nums[0]) if not nums.is_empty() else 100)
	var t = Tank.new()
	t.name = "%s_tank_r%d" % [FACTION_IDS[team], num]
	t.cmdr = spawning
	units_root.add_child(t)
	t.setup(self, team, kind, vehicle_defs[kind], f, num, _tank_spawn_point(team, z, at_edge), names)
	tanks.append(t)
	if level_of(team, t.cmdr) != 1:
		_harden(t)
	_from_campaign(t)
	return t


## How far from the middle line (x) reinforcements of a side gather on a big map: down the road behind their own
## men; at the edge when the enemy already stands there. They enter at the edge (Capture.entry_point) and march.
func rear_x(team: int) -> float:
	var edge := MAP_HALF - 10.0
	if MAP_HALF < 300.0 or is_sandbox:
		return edge
	var sx := -1.0 if team == 0 else 1.0
	var xs: Array = []
	for s in soldiers:
		if s.team == team and s.is_active():
			xs.append(s.global_position.x * sx)
	if xs.is_empty():
		return minf(SPAWN_X, edge)
	xs.sort()
	var x := clampf(float(xs[xs.size() / 2]) + 95.0, 150.0, minf(SPAWN_X, edge))
	for o in soldiers:
		if o.team != team and o.is_active() and o.global_position.x * sx > x - 130.0:
			return minf(SPAWN_X, edge)
	return x


## Behind our start line, on open ground a tank can drive from (guaranteed >=9.5m clearance from all vehicles & guns!).
func _tank_spawn_point(team: int, z: float, at_edge := false) -> Vector3:
	var sx := -1.0 if team == 0 else 1.0
	var dz_list := [0.0, 10.0, -10.0, 20.0, -20.0, 30.0, -30.0, 42.0, -42.0, 56.0, -56.0, 70.0, -70.0]
	var back_list := [10.0, 18.0, 26.0, 34.0, 44.0, 54.0]
	var fallback_clear := Vector3.INF
	var rear := MAP_HALF if at_edge else rear_x(team) + 10.0
	for back in back_list:
		for dz in dz_list:
			var p := Vector3(sx * minf(rear - 10.0 + back, MAP_HALF - 10.0) if rear < MAP_HALF - 1.0 else sx * (MAP_HALF - back), 0.0, clampf(z + dz, -MAP_HALF + 16.0, MAP_HALF - 16.0))
			var c: Vector2i = vgrid.world_to_cell(p)
			if not vgrid.is_walkable(c):
				continue
			var wp: Vector3 = vgrid.cell_to_world(c)
			var taken := false
			for t in tanks:
				if is_instance_valid(t) and Vector2(t.global_position.x - wp.x, t.global_position.z - wp.z).length() < 9.5:
					taken = true; break
			if not taken:
				for fg in field_guns:
					if is_instance_valid(fg) and Vector2(fg.global_position.x - wp.x, fg.global_position.z - wp.z).length() < 7.5:
						taken = true; break
			if taken:
				continue
			if fallback_clear == Vector3.INF:
				fallback_clear = wp
			if not vgrid.find_path(wp, Vector3(0.0, 0.0, clampf(z, -120.0, 120.0))).is_empty():
				return wp
	if fallback_clear != Vector3.INF:
		return fallback_clear
	var slot_k := tanks.size()
	var z_stagger := clampf(z + (float(slot_k % 9) - 4.0) * 11.0, -MAP_HALF + 18.0, MAP_HALF - 18.0)
	var x_stagger := sx * (MAP_HALF - 14.0 - float(slot_k / 9) * 11.0)
	return Vector3(x_stagger, 0.0, z_stagger)


func _crew_name(f: Dictionary, station: String, used: Dictionary) -> String:
	var ranks: Dictionary = f.get("crew_ranks", f["ranks"])
	var rank: String = ranks.get(station, ranks.get("default", ""))
	for i in range(50):
		var nm := "%s %s %s" % [rank, f["first_names"].pick_random(), f["last_names"].pick_random()]
		if not used.has(nm):
			used[nm] = true
			return nm
	return "%s %d" % [rank, used.size()]


## The tanks' own walkability grid: every obstacle grows by ~2 m (half a hull
## plus margin), woods are closed (trees), and slopes a tank cannot climb too.
func _build_vehicle_grid(slopes: PackedFloat64Array):
	var vg = NavGrid.new(MAP_HALF, grid.CELL)
	var r := 1 if grid.CELL >= 2.0 else 2
	for x in range(vg.SIZE.x):
		Loading.beat()
		for y in range(vg.SIZE.y):
			var c := Vector2i(x, y)
			if not grid.hard_for_tanks(c):
				continue
			for dx in range(-r, r + 1):
				for dy in range(-r, r + 1):
					if dx * dx + dy * dy > r * r + 1:
						continue
					var nb := c + Vector2i(dx, dy)
					if vg.in_bounds(nb):
						vg.astar.set_point_solid(nb, true)
	for x in range(vg.SIZE.x):
		for y in range(vg.SIZE.y):
			var c := Vector2i(x, y)
			if vg.astar.is_point_solid(c):
				continue
			_vehicle_cell_rules(vg, c, slopes)
	_open_bridges(vg)
	return vg


## The banks grow by half a hull like any obstacle, which would choke the bridges: open the whole deck.
func _open_bridges(vg) -> void:
	for dk in terrain.decks:
		var box: Rect2 = dk["box"]
		var a: Vector2i = vg.world_to_cell(Vector3(box.position.x, 0.0, box.position.y))
		var z: Vector2i = vg.world_to_cell(Vector3(box.end.x, 0.0, box.end.y))
		for x in range(a.x, z.x + 1):
			for y in range(a.y, z.y + 1):
				var c := Vector2i(x, y)
				var p: Vector3 = vg.cell_to_world(c)
				if vg.in_bounds(c) and terrain.on_deck(p.x, p.z) and not grid.hard_for_tanks(c):
					vg.astar.set_point_solid(c, false)


## --country=woods:0.8,town:2 fights in country like that of a place on the campaign's map.
func _country_arg() -> Dictionary:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--country="):
			var out := {}
			for q in a.trim_prefix("--country=").split(","):
				out[q.get_slice(":", 0)] = float(q.get_slice(":", 1))
			return out
	return {}


## Map edge, woods and steep slopes, for one cell of the tanks' grid.
func _vehicle_cell_rules(vg, c: Vector2i, slopes := PackedFloat64Array()) -> void:
	if c.x < 3 or c.y < 3 or c.x >= vg.SIZE.x - 3 or c.y >= vg.SIZE.y - 3:
		vg.astar.set_point_solid(c, true)
		return
	var p: Vector3 = vg.cell_to_world(c)
	if not terrain.decks.is_empty() and terrain.on_deck(p.x, p.z):
		return
	if terrain.zone_at(p.x, p.z) in ["wood", "thicket", "swamp"]:
		vg.astar.set_point_solid(c, true)
		return
	var sl: float = terrain.slope_at(p.x, p.z)
	if not slopes.is_empty():
		slopes[c.y * vg.SIZE.x + c.x] = sl
	if sl > 0.55:
		vg.astar.set_point_solid(c, true)
	elif sl > 0.12:
		vg.astar.set_point_weight_scale(c, 1.0 + sl * 5.0)


## Something was destroyed or the ground changed: redo the tanks' grid around it.
func refresh_vehicle_grid(center: Vector3, radius: float) -> void:
	var cc: Vector2i = vgrid.world_to_cell(center)
	var r := ceili(radius / vgrid.CELL)
	var grow := 1 if vgrid.CELL >= 2.0 else 2  # as in _build_vehicle_grid
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			var c: Vector2i = cc + Vector2i(dx, dy)
			if not vgrid.in_bounds(c):
				continue
			vgrid.astar.set_point_solid(c, false)
			vgrid.astar.set_point_weight_scale(c, 1.0)
			var blocked := false
			for ox in range(-grow, grow + 1):
				for oy in range(-grow, grow + 1):
					if ox * ox + oy * oy > grow * grow + 1:
						continue
					if grid.hard_for_tanks(c + Vector2i(ox, oy)):
						blocked = true
			if blocked:
				vgrid.astar.set_point_solid(c, true)
			else:
				_vehicle_cell_rules(vgrid, c)
	_open_bridges(vgrid)


func active_tanks(team: int) -> Array:
	var out: Array = []
	for t in tanks:
		if t.team == team and t.is_active():
			out.append(t)
	return out


func visible_enemy_tanks(team: int) -> Array:
	var out: Array = []
	for t in visible_tanks[team].keys():
		if is_instance_valid(t) and t.is_active():
			out.append(t)
	return out


func nearest_enemy_tank(team: int, from: Vector3, r: float):
	var best = null
	var best_d := r
	for t in visible_enemy_tanks(team):
		var d: float = t.global_position.distance_to(from)
		if d < best_d:
			best_d = d
			best = t
	return best


## Can an observer at `from` see tank e (its turret top or engine deck)?
## A ray that stops on e itself counts as seeing it.
func tank_los(from: Vector3, e, exclude: Array = []) -> bool:
	if smoke_blocks(from, e.global_position + Vector3(0.0, 1.2, 0.0)):
		return false
	var ex: Array[RID] = []
	ex.assign(exclude)
	for p in [e.head_position(), e.deck_point()]:
		var q := PhysicsRayQueryParameters3D.create(from, p, MASK_WORLD | MASK_VEHICLE, ex)
		var hit := _space.intersect_ray(q)
		if hit.is_empty() or hit["collider"] == e:
			return true
	return false


## Where the mouse points on the ground (real terrain, not a flat plane).
func mouse_ground(pos: Vector2):
	var cam: Camera3D = camera_rig.cam
	var from := cam.project_ray_origin(pos)
	var dir := cam.project_ray_normal(pos)
	if _space != null:
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * 600.0, MASK_WORLD)
		var hit := _space.intersect_ray(q)
		if not hit.is_empty():
			return hit["position"]
	if absf(dir.y) < 0.001:
		return null
	return from + dir * (-from.y / dir.y)


func _make_name(f: Dictionary, slot: Dictionary, used: Dictionary, squad_used_lasts: Dictionary = {}) -> String:
	var ranks: Dictionary = f["ranks"]
	var rank: String = ranks["officer"] if slot["role"] == "officer" else ranks["default"]
	var firsts: Array = f["first_names"]
	var lasts: Array = f["last_names"]
	# Guarantee unique surnames within the same squad (never two HARTMANN or two KOCH together)
	var avail_lasts: Array = []
	for ln in lasts:
		if not squad_used_lasts.has(ln):
			avail_lasts.append(ln)
	if avail_lasts.is_empty():
		avail_lasts = lasts.duplicate()
	for _i in range(60):
		var fn: String = str(firsts.pick_random())
		var ln: String = str(avail_lasts.pick_random())
		var nm := "%s %s %s" % [rank, fn, ln]
		if not used.has(nm):
			used[nm] = true
			squad_used_lasts[ln] = true
			return nm
	var fallback_ln: String = str(avail_lasts.pick_random())
	squad_used_lasts[fallback_ln] = true
	return "%s %s" % [rank, fallback_ln]


# ---------------------------------------------------------------- queries used by soldiers & AI

func team_name(team: int) -> String:
	return factions[FACTION_IDS[team]]["display"]


func enemy_side_x(team: int) -> float:
	return SPAWN_X - 5.0 if team == 0 else -(SPAWN_X - 5.0)


func clamp_to_map(p: Vector3) -> Vector3:
	var lim := MAP_HALF - 1.5
	return Vector3(clampf(p.x, -lim, lim), 0.0, clampf(p.z, -lim, lim))


func active_soldiers(team: int) -> Array:
	var out: Array = []
	for s in soldiers:
		if s.team == team and s.is_active():
			out.append(s)
	return out


## Smoke on the field (smoke_bank.gd): {pos, r, until}, growing and creeping as it is drawn. It blocks sight, not
## bullets or blast.
const SmokeBank := preload("res://scripts/fx/smoke_bank.gd")
var smokes: Array = []
var _smokes_at := -1.0


## Through this much smoke a man still sees another: in the middle of a cloud they run into each other.
const SMOKE_NEAR := 7.0


## Does a smoke cloud hide b from a? (the segment against each cloud's sphere)
func smoke_blocks(a: Vector3, b: Vector3) -> bool:
	if smokes.is_empty():
		return false
	if _smokes_at != sim_time:
		_smokes_at = sim_time
		for sm in smokes:
			SmokeBank.settle(sm, sim_time)
	var ab := b - a
	var len2 := ab.length_squared()
	if len2 < SMOKE_NEAR * SMOKE_NEAR:
		return false
	for sm in smokes:
		var c: Vector3 = sm["pos"]
		var r: float = sm["r"]
		var t := clampf((c - a).dot(ab) / len2, 0.0, 1.0)
		if (a + ab * t).distance_squared_to(c) < r * r:
			return true
	return false


## Can a see b: solid things and smoke.
func has_los(a: Vector3, b: Vector3, exclude: Array = []) -> bool:
	if smoke_blocks(a, b):
		return false
	return has_los_solid(a, b, exclude)


## Only solid things block it: blast, fragments, grenades rolling. A tree trunk hides one man from another; with
## something left out (`exclude`) it is about a vehicle, and no trunk hides that.
func has_los_solid(a: Vector3, b: Vector3, exclude: Array = []) -> bool:
	var q: PhysicsRayQueryParameters3D
	if exclude.is_empty():
		q = PhysicsRayQueryParameters3D.create(a, b, MASK_WORLD | MASK_VEHICLE | MASK_TRUNKS)
	else:
		var ex: Array[RID] = []
		ex.assign(exclude)
		q = PhysicsRayQueryParameters3D.create(a, b, MASK_WORLD | MASK_VEHICLE, ex)
	q.hit_from_inside = true
	return _space.intersect_ray(q).is_empty()


func is_visible_to(team: int, e) -> bool:
	return visible_to[team].has(e) or visible_tanks[team].has(e)


func visible_enemies(team: int) -> Array:
	var out: Array = []
	for e in visible_to[team].keys():
		if is_instance_valid(e) and e.is_active():
			if "riding_vehicle" in e and e.riding_vehicle != null and is_instance_valid(e.riding_vehicle) and not e.riding_vehicle.is_open_rider():
				continue
			out.append(e)
	return out


## Within the picture, with a few metres to spare.
func on_screen(p: Vector3) -> bool:
	for f in _frustum:
		if f.distance_to(p) > 8.0:
			return false
	return true


## Positions of enemies this team has seen or heard in the last 20 seconds.
## Everybody asks for this several times a step: worked out once, so do not change the list.
func threat_positions(team: int) -> Array:
	if _threats_at[team] == sim_time:
		return _threats[team]
	var out: Array = []
	_threats[team] = out
	_threats_at[team] = sim_time
	var lk: Dictionary = last_known[team]
	for e in lk.keys():
		if not is_instance_valid(e) or not e.is_active():
			continue
		var info: Dictionary = lk[e]
		if sim_time - float(info["time"]) < 20.0:
			out.append(info["pos"])
	return out


func latest_threat_pos(team: int, from: Vector3, max_range: float, max_age := 12.0):
	var best = null
	var best_t := -INF
	var lk: Dictionary = last_known[team]
	for e in lk.keys():
		if not is_instance_valid(e) or not e.is_active():
			continue
		var info: Dictionary = lk[e]
		var t := float(info["time"])
		var p: Vector3 = info["pos"]
		if sim_time - t < max_age and t > best_t and from.distance_to(p) < max_range:
			best_t = t
			best = p
	return best


## Nearest dead soldier carrying ammo this soldier can use.
func find_ammo_body(s, r: float):
	var best = null
	var best_d := r
	for o in soldiers:
		if not o.is_dead() or o.scavenged or o.total_ammo() <= 0 or o.ammo_type() != s.ammo_type():
			continue
		var d: float = o.global_position.distance_to(s.global_position)
		if d < best_d:
			best_d = d
			best = o
	return best


## Heaps of things laid down on the ground (Inventory.heap), each with its little model.
var heaps: Array = []


func heap_near(at: Vector3, make := true):
	for h in heaps:
		if h.where.distance_to(at) < 2.0:
			return h
	if not make:
		return null
	var h := Inventory.heap(terrain.on_ground(at))
	heaps.append(h)
	var n := GroundHeap.new()
	world_root.add_child(n)
	n.setup(h)
	return h


func lay_down(it, at: Vector3) -> void:
	var h: Inventory = heap_near(at + Vector3(0.4, 0.0, 0.3))
	if not h.stow(it):
		h = Inventory.heap(terrain.on_ground(at + Vector3(randf_range(-0.8, 0.8), 0.0, randf_range(-0.8, 0.8))))
		heaps.append(h)
		var n := GroundHeap.new()
		world_root.add_child(n)
		n.setup(h)
		h.stow(it)


func friend_near(s, pos: Vector3, r: float) -> bool:
	for o in soldiers:
		if o == s or o.team != s.team or not o.is_active():
			continue
		if o.global_position.distance_to(pos) < r:
			return true
	return false


func officer_near(s, r: float) -> bool:
	for o in soldiers:
		if o != s and o.team == s.team and o.role == "officer" and o.is_active():
			if o.global_position.distance_to(s.global_position) < r:
				return true
	return false


func time_string() -> String:
	return "%02d:%02d" % [int(sim_time) / 60, int(sim_time) % 60]


func log_event(text: String) -> void:
	var line := "[%s] %s" % [time_string(), text]
	event_log.append(line)
	if headless_test:
		print(line)


# ---------------------------------------------------------------- simulation

func _physics_process(delta: float) -> void:
	if not ready_done or get_tree().paused:
		return
	sim_time += delta
	if test_armor:
		return
	_run_pending_orders()
	vis_timer -= delta
	if vis_timer <= 0.0:
		vis_timer = 0.20
		_update_visibility()
		_threats_at = [-1.0, -1.0]
		crowded = soldiers.size() > CROWD and soldiers.reduce(func(n, s): return n + int(s.is_active()), 0) > CROWD
	if camera_rig != null and camera_rig.cam != null:
		eye = camera_rig.cam.global_position
		if crowded:
			_frustum = camera_rig.cam.get_frustum()
	for c in commanders:
		c.update(delta)
	_rescue_timer -= delta
	if _rescue_timer <= 0.0:
		_rescue_timer = 1.0
		_assign_rescues()
	_update_fire_zones(delta)
	if OS.get_cmdline_user_args().has("--debug-tanks") and Engine.get_physics_frames() % 60 == 0:
		for a1 in active_tanks(0):
			for b1 in active_tanks(1):
				print("[vis] t=%.0f %s(%.0f,%.0f) <-> %s(%.0f,%.0f) d=%.0f  G sees R: %s (los %s)  R sees G: %s (los %s) Rbuttoned %s Rview %.0f" % [sim_time, a1.display_name, a1.global_position.x, a1.global_position.z, b1.display_name, b1.global_position.x, b1.global_position.z,
					a1.global_position.distance_to(b1.global_position), visible_tanks[0].has(b1), tank_los(a1.observer_eye(), b1, [a1.get_rid()]),
					visible_tanks[1].has(a1), tank_los(b1.observer_eye(), a1, [b1.get_rid()]), b1.buttoned, b1.view_range()])
	for s in (soldiers if Engine.get_physics_frames() % 15 == 0 else []):
		if s.is_active() and not threat_positions(s.team).is_empty():
			stats["engaged"][s.team] += 1
			if s.current_cover() != null:
				stats["covered"][s.team] += 1
	if test_orders and not _orders_sent and sim_time > 1.0:
		_orders_sent = true
		_select(active_soldiers(player_team), false)
		_command(camera_rig.cam.unproject_position(Vector3(-15.0, 0.0, 2.0)))
		Input.warp_mouse(camera_rig.cam.unproject_position(Vector3(-19.0, 0.0, 6.0)))
		print("[test] ordered %d soldiers; moving: %d" % [selected.size(), selected.filter(func(x): return x.is_moving()).size()])
	if test_grenade and not _orders_sent and sim_time > 0.5:
		_orders_sent = true
		var s0 = active_soldiers(player_team)[3]
		var ok: bool = s0.start_throw(s0.global_position + Vector3(14.0, 0.0, 1.0), true)
		print("[test] grenade throw started: %s" % ok)
	if test_vault and not _orders_sent and sim_time > 0.5:
		_orders_sent = true
		var v = active_soldiers(player_team)[0]
		var ends := _low_wall()
		v.global_position = ends[0]
		v.order_move(ends[1], false, true)
		v.say("grenade_incoming", false)
		print("[test] vault path: %s" % v.path)
	if test_waypoints and not _orders_sent and sim_time > 0.5:
		# Squad 1 and a tank: form a line 30 m ahead, then (queued) walk on to a second point.
		_orders_sent = true
		var men: Array = squad_members(player_team, 0)
		var sx := -1.0 if player_team == 0 else 1.0
		var c := Vector3.ZERO
		for m in men:
			c += m.global_position
		c /= men.size()
		var tk: Array = active_tanks(player_team).slice(0, 1)
		_select(men + tk, false)
		var la := clamp_to_map(c + Vector3(-sx * 30.0, 0.0, -14.0))
		var lb := clamp_to_map(c + Vector3(-sx * 30.0, 0.0, 14.0))
		command_world((la + lb) * 0.5, false, la, lb)
		_wp_goal = clamp_to_map(c + Vector3(-sx * 55.0, 0.0, 0.0))
		command_world(_wp_goal, true)
		print("[test] waypoints queued: %s" % [men.map(func(m): return m.waypoints.size())])
	if test_waypoints and _orders_sent and int(sim_time * 30.0) % 300 == 0:
		var men2: Array = squad_members(player_team, 0)
		var dsum := 0.0
		for m in men2:
			dsum += Vector2(m.global_position.x - _wp_goal.x, m.global_position.z - _wp_goal.z).length()
		var tk2: Array = active_tanks(player_team)
		print("[test] t=%.0f men avg distance to final point %.1f, waypoints left %d, tank %.1f" % [sim_time, dsum / maxf(1, men2.size()),
			men2.reduce(func(acc, m): return acc + m.waypoints.size(), 0),
			tk2[0].global_position.distance_to(_wp_goal) if not tk2.is_empty() else -1.0])
	if test_tourniquet and not _orders_sent and sim_time > 2.0:
		_orders_sent = true
		var hurt: Array = active_soldiers(player_team).slice(0, 4)
		for i in range(hurt.size()):
			hurt[i].stop()
			hurt[i].open_wounds = [hurt[i].LIMBS[i]]
			hurt[i].model.bleed(hurt[i].LIMBS[i])
	if test_rescue and not _orders_sent and sim_time > 0.5:
		_orders_sent = true
		var w = active_soldiers(player_team)[2]
		w.global_position += Vector3(6.0, 0.0, 0.0)
		w._go_down(null)
		print("[test] %s is down: %s" % [w.display_name, w.is_down()])
	if not game_over:
		_check_end()
	if not is_sandbox and (capture == null or str(capture.get("kind")) in ["breakthrough", "defence", "crossing", "meeting"]):
		collapse.update(delta)
	if headless_test and (sim_time >= autobattle_seconds or (game_over and sim_time > 1.0)):
		_finish_autobattle()


var _vis_team_toggle := 0
# Eyes stay on a man for a moment after he ducks: that is what keeps a duel over cover going.
const SIGHT_MEMORY := 2.5
var _sighted := [{}, {}]

# Orders the men carry out once the hand signal has been given: [when, what to do, who].
const SIGNAL_DELAY := 0.45
var _pending_orders: Array = []


## The group's leader gives the order by hand and everybody moves on it together. Returns false
## when there is nobody to signal to, or no time for it: then the order goes out at once.
func signal_group(men: Array, sign: String) -> bool:
	var group: Array = men.filter(func(s): return is_instance_valid(s) and s.is_active())
	if group.size() < 3 or sign == "":
		return false
	var lead = group[0]
	var c := Vector3.ZERO
	for s in group:
		c += s.global_position
		if s.role == "officer" and lead.role != "officer":
			lead = s
	c /= group.size()
	if lead.global_position.distance_to(c) > 25.0 or lead.suppression > 25.0 or lead.busy() or lead.rescue_phase != "" or lead.throw_windup > 0.0:
		return false
	if not lead.is_moving() and lead.target == null and c.distance_to(lead.global_position) > 1.0:
		lead.facing = ((c - lead.global_position) * Vector3(1, 0, 1)).normalized()
	lead.do_act(sign)
	return true


## Runs what once the signal has been seen. A newer order for the same men replaces it.
func after_signal(men: Array, given: bool, what: Callable) -> void:
	for o in _pending_orders:
		o[2] = o[2].filter(func(s): return not men.has(s))
	if given:
		_pending_orders.append([sim_time + SIGNAL_DELAY, what, men.duplicate()])
	else:
		what.call(men)


func _run_pending_orders() -> void:
	while not _pending_orders.is_empty() and float(_pending_orders[0][0]) <= sim_time:
		var o: Array = _pending_orders.pop_front()
		if (o[1] as Callable).is_valid():
			o[1].call(o[2].filter(func(s): return is_instance_valid(s) and s.is_active()))


## Which hand signal suits a move order.
func _sign_for(men: Array, point: Vector3) -> String:
	if men.is_empty():
		return ""
	var from: Vector3 = men[0].global_position
	var move := (point - from) * Vector3(1, 0, 1)
	if move.length() < 9.0:
		return "signal_rally"
	var foe = latest_threat_pos(player_team, from, 120.0, 20.0)
	if foe != null:
		var ang := absf(move.angle_to((foe - from) * Vector3(1, 0, 1)))
		if ang > PI * 0.7:
			return "signal_rally"
		if ang > PI * 0.25:
			return "signal_flank"
	return "signal_advance"

func is_illuminated(pos: Vector3) -> bool:
	for fl in active_flares:
		if float(fl["until"]) > sim_time:
			var fp: Vector3 = fl["pos"]
			var fr: float = float(fl["r"])
			if Vector2(pos.x - fp.x, pos.z - fp.z).length_squared() <= fr * fr:
				return true
	return false


func _update_visibility() -> void:
	# Time-sliced visibility: process 1 team per tick (alternating 0 / 1) to halve physics raycast spikes
	var team := _vis_team_toggle
	_vis_team_toggle = 1 - _vis_team_toggle
	if true:
		var vis := {}
		var tvis := {}
		var mine := active_soldiers(team)
		var my_tanks := active_tanks(team)
		var base_range := VIEW_RANGE * weather.visibility
		for e in active_soldiers(1 - team):
			if e.riding_vehicle != null and is_instance_valid(e.riding_vehicle) and not e.riding_vehicle.is_open_rider():
				continue
			var firing: bool = sim_time - e.last_fired_time < 1.0
			var e_conc: float = e.concealment_factor()
			var e_pos: Vector3 = e.global_position
			var lit: bool = is_illuminated(e_pos)
			for s in mine:
				if s.riding_vehicle != null and is_instance_valid(s.riding_vehicle) and not s.riding_vehicle.is_open_rider():
					continue
				var r: float = (VIEW_RANGE if lit else base_range) * (1.0 if lit else e_conc)
				if lit:
					r = maxf(r, 175.0)
				if s.role == "sniper":
					r *= 1.5  # telescopic sight
				elif s.role == "observer":
					r *= 1.85  # 6x30 binoculars + artillery spotting
				if firing:
					r = maxf(r, 220.0)
				if s.global_position.distance_squared_to(e_pos) > r * r:
					continue
				var eye: Vector3 = s.observer_eye()
				if has_los(eye, e.head_position()) or has_los(eye, e.aim_point()):
					vis[e] = true
					break
			if not vis.has(e):
				# Tank crews look through slits and periscopes (or head-out from the hatch).
				for t in my_tanks:
					var r2: float = t.view_range() * weather.visibility * e_conc
					if firing:
						r2 = maxf(r2, 180.0)
					if t.global_position.distance_squared_to(e_pos) > r2 * r2 or not t.can_see_dir(e_pos - t.global_position):
						continue
					var teye: Vector3 = t.observer_eye()
					if has_los(teye, e.head_position(), [t.get_rid()]) or has_los(teye, e.aim_point(), [t.get_rid()]):
						vis[e] = true
						break
			if vis.has(e):
				last_known[team][e] = {"pos": e_pos, "time": sim_time}
				_sighted[team][e] = sim_time
			elif sim_time - float(_sighted[team].get(e, -100.0)) < SIGHT_MEMORY:
				vis[e] = true
			elif e._cur_vel_speed > 1.1 and (not last_known[team].has(e) or sim_time - float(last_known[team][e]["time"]) > 3.0):
				# Running boots and rattling mess tins are heard behind a wall or in the wheat, roughly.
				for s in mine:
					if s.global_position.distance_squared_to(e_pos) < 400.0:
						last_known[team][e] = {"pos": e_pos + Vector3(randf_range(-4.0, 4.0), 0.0, randf_range(-4.0, 4.0)), "time": sim_time}
						break
		for e in active_tanks(1 - team):
			var firing2: bool = sim_time - e.last_fired_time < 1.5
			var lit_t: bool = is_illuminated(e.global_position)
			var seen_it := false
			for s in mine:
				var d3: float = s.global_position.distance_to(e.global_position)
				var r3: float = (VIEW_RANGE if lit_t else VIEW_RANGE * weather.visibility) * (1.0 if lit_t else e.concealment_factor())
				if lit_t:
					r3 = maxf(r3, 210.0)
				if s.role == "sniper":
					r3 *= 1.3
				elif s.role == "observer":
					r3 *= 1.75  # 6x30 binoculars spot armor from far away
				if firing2:
					r3 = maxf(r3, 400.0)
				if d3 <= r3 and tank_los(s.observer_eye(), e):
					seen_it = true
					break
			if not seen_it:
				for t in my_tanks:
					var d4: float = t.global_position.distance_to(e.global_position)
					var r4: float = t.view_range() * weather.visibility * (1.3 if not e.is_moving() else 1.4)
					if firing2:
						r4 = maxf(r4, 400.0)
					if d4 <= r4 and t.can_see_dir(e.global_position - t.global_position) and tank_los(t.observer_eye(), e, [t.get_rid()]):
						seen_it = true
						break
			if seen_it:
				if team == player_team and not tank_spotted[team].has(e):
					_ease_off("Enemy tank spotted")
					_autopause("autopause_tank", "Enemy tank spotted: %s" % e.display_name)
				tank_spotted[team][e] = sim_time
			elif visible_tanks[team].has(e) and sim_time - float(tank_spotted[team].get(e, -100.0)) < 15.0:
				# Once spotted, a tank is watched: it stays in sight while anyone can still see it.
				for t in my_tanks:
					if tank_los(t.observer_eye(), e, [t.get_rid()]):
						seen_it = true
						break
				if not seen_it:
					for s in mine:
						if tank_los(s.observer_eye(), e):
							seen_it = true
							break
			if seen_it:
				tvis[e] = true
				last_known[team][e] = {"pos": e.global_position, "time": sim_time}
			elif e.is_moving():
				# Engines and tracks carry far: a moving tank is heard, roughly.
				var lk: Dictionary = last_known[team]
				if not lk.has(e) or sim_time - float(lk[e]["time"]) > 3.0:
					for s in mine:
						if s.global_position.distance_to(e.global_position) < 130.0:
							lk[e] = {"pos": e.global_position + Vector3(randf_range(-8, 8), 0, randf_range(-8, 8)), "time": sim_time}
							break
		visible_to[team] = vis
		visible_tanks[team] = tvis
		if team == player_team and not (vis.is_empty() and tvis.is_empty()):
			if sim_time - _last_contact > 40.0:
				_ease_off("Contact")
			_last_contact = sim_time
	refresh_seen()


## Fog of war: whom the player gets to see. Dev Mode can look through either side's eyes, or see everything.
func refresh_seen() -> void:
	var eyes: int = player_team if dev == null else dev.eyes
	var all: bool = autobattle if dev == null else dev.eyes < 0
	for e in soldiers:
		if e.team != player_team or dev != null:
			e.set_seen(all or e.team == eyes or e.is_dead() or visible_to[eyes].has(e) or (soldier_mode != null and soldier_mode.sees(e)))
	for t in tanks:
		if t.team != player_team or dev != null:
			t.set_seen(all or t.team == eyes or not t.is_active() or visible_tanks[eyes].has(t) or (soldier_mode != null and soldier_mode.sees(t)))


## Someone shot near a soldier of listener_team: they now roughly know where the shooter is.
func report_heard(listener_team: int, shooter) -> void:
	var lk: Dictionary = last_known[listener_team]
	if lk.has(shooter) and sim_time - float(lk[shooter]["time"]) < 0.5:
		return
	var noise := Vector3(randf_range(-3.0, 3.0), 0.0, randf_range(-3.0, 3.0))
	if visible_to[listener_team].has(shooter):
		noise = Vector3.ZERO
	lk[shooter] = {"pos": shooter.global_position + noise, "time": sim_time}


func fire_shot(shooter, origin: Vector3, aim: Vector3, spread_deg: float) -> void:
	var w: Dictionary = shooter.weapon
	var dir := (aim - origin).normalized()
	var yaw := deg_to_rad(randfn(0.0, spread_deg))
	var pitch := deg_to_rad(randfn(0.0, spread_deg * 0.6))
	dir = dir.rotated(Vector3.UP, yaw)
	var right := dir.cross(Vector3.UP)
	if right.length() > 0.01:
		dir = dir.rotated(right.normalized(), pitch)
	var end := origin + dir * float(w["range"])
	var excl: Array[RID] = []
	for s in soldiers:
		if s.team == shooter.team:
			excl.append(s.get_rid())
	for t in tanks:
		if t.team == shooter.team:
			excl.append(t.get_rid())
	var q := PhysicsRayQueryParameters3D.create(origin, end, MASK_WORLD | MASK_UNITS | MASK_VEHICLE | MASK_TRUNKS, excl)
	q.hit_from_inside = true
	var hit := _space.intersect_ray(q)
	var impact := end
	var victim = null
	stats["shots"][shooter.team] += 1
	if not hit.is_empty():
		impact = hit["position"]
		var c = hit["collider"]
		if c is Soldier and c.is_alive():
			victim = c
		elif c != null and c.has_method("bullet_hit"):
			c.bullet_hit(impact, dir, shooter)
	if dev != null:
		dev.on_shot(shooter, origin, impact, victim)
	if victim != null:
		stats["hits"][shooter.team] += 1
		# Hit location: head kills, torso may kill, limbs wound.
		var head: bool = impact.y > victim.global_position.y + victim.body_height() - 0.22
		var dmg := float(w["damage"])
		if not head:
			dmg *= randf_range(0.2, 0.45) if randf() < 0.4 else randf_range(0.55, 1.0)
		# Which part was hit, for the body's reaction: legs low, arms out to the side.
		var region := "head"
		if not head:
			var bh: float = victim.body_height()
			var rel: float = impact.y - victim.global_position.y
			var vright: Vector3 = victim.facing.cross(Vector3.UP)
			var side: float = (impact - victim.global_position).dot(vright)
			if bh > 1.0 and rel < bh * 0.5:
				region = "leg_r" if side > 0.0 else "leg_l"
			elif absf(side) > 0.17:
				region = "arm_r" if side > 0.0 else "arm_l"
			else:
				region = "torso"
		victim.take_hit(dmg, head, shooter, region, dir)
		fx.blood_spray(impact, dir)
	elif not hit.is_empty():
		var col = hit["collider"]
		var nrm: Vector3 = hit.get("normal", Vector3.UP)
		if col.has_method("is_tank"):
			fx.impact(impact, nrm, "metal")
			if randf() < 0.75:
				sound.impact("hard", impact, -7.0)
		elif col.has_method("bullet_hit"):
			var pk := "wood"
			if "building" in col and col.building != null and "idx" in col and col.idx >= 0 and col.idx < col.building.pieces.size():
				var k_str := String(col.building.pieces[col.idx].get("kind", "wood"))
				if k_str in ["brick", "stone", "clay", "concrete", "stove", "rubble"]:
					pk = "masonry"
			fx.impact(impact, nrm, pk)
			if randf() < 0.7:
				sound.impact("hard" if pk == "masonry" else "wood", impact, -7.0)
		elif col.has_meta("wood"):
			fx.impact(impact, nrm, "wood")
			if randf() < 0.7:
				sound.impact("wood", impact, -7.0)
		elif col.has_meta("house"):
			fx.impact(impact, nrm, "masonry")
			if randf() < 0.55:
				sound.impact("hard", impact, -8.0)
		else:
			fx.impact(impact, nrm, "earth")
			if randf() < 0.4:
				sound.impact("dirt", impact, -9.0)
	# The flash, sound, cordite puff and tracer start strictly at the weapon's MuzzleSocket (anchored so moving
	# units never leave muzzle flashes floating behind!) and aim colinearly at the exact impact point.
	var flash_at := origin + dir * (0.04 if shooter.has_method("is_tank") else 0.55)
	var flash_anchor: Node3D = null
	if shooter.has_method("is_tank"):
		if "last_mg_socket" in shooter and shooter.last_mg_socket != null and is_instance_valid(shooter.last_mg_socket):
			flash_anchor = shooter.last_mg_socket
			flash_at = flash_anchor.global_position
		elif shooter.model != null and shooter.model.coax_socket != null:
			flash_anchor = shooter.model.coax_socket
	elif shooter.has_method("is_field_gun"):
		flash_anchor = shooter.muzzle_socket
		flash_at = origin
	elif shooter.model != null and shooter.model.has_method("muzzle_world") and (shooter.seen or shooter.team == player_team):
		var mz: Vector3 = shooter.model.muzzle_world()
		if mz != Vector3.INF and mz.distance_to(origin) < 2.2:
			flash_at = mz
		if shooter.model.gun_mi != null and is_instance_valid(shooter.model.gun_mi):
			flash_anchor = shooter.model.gun_mi
	var vis_dir := (impact - flash_at).normalized() if flash_at.distance_to(impact) > 1.2 else dir
	sound.shot(w, flash_at, 0.0, shooter.global_position)
	var wtype := str(w.get("type", "rifle"))
	# Selective probabilistic muzzle flash (~40% rifles, alternating ~55% MGs/SMGs) — never 100% spam
	var flash_prob := 0.55 if (wtype == "mg" or wtype == "smg") else 0.40
	if randf() < flash_prob:
		fx.muzzle_flash(flash_at, vis_dir, flash_anchor)
	if vfx != null and randf() < 0.65:
		vfx.cordite_puff(flash_at, vis_dir)
	for s in soldiers:
		if s.team == shooter.team or not s.is_active() or s == victim:
			continue
		var d := _dist_point_segment(s.aim_point(), origin, impact)
		if d < 2.5:
			s.add_suppression(float(w["suppression"]) * (1.0 - d / 2.5), origin)
			if s.team == player_team and d < 1.5:
				sound.near_miss(s.aim_point())
			report_heard(s.team, shooter)
	if victim != null:
		report_heard(victim.team, shooter)
	# Realistic ballistic tracer ratio: ~1 in 4-5 rounds for MG/SMG, rare (~1 in 7) for bolt-action rifles
	var tracer_prob := 0.23 if (wtype == "mg" or wtype == "smg") else 0.14
	if randf() < tracer_prob:
		fx.tracer(flash_at, impact)


func _dist_point_segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func on_soldier_died(s, killer) -> void:
	if killer != null and is_instance_valid(killer) and killer.team == s.team:
		log_event("%s killed by friendly grenade" % s.display_name)
		killer = null
	elif killer != null and is_instance_valid(killer):
		stats["kills"][killer.team] += 1
		killer.on_kill()
		log_event("%s killed by %s" % [s.display_name, killer.display_name])
	else:
		log_event("%s killed" % s.display_name)
	if capture != null:
		capture.on_loss(s.team, false)
	selected.erase(s)
	s.selected = false
	for o in soldiers:
		if o.team == s.team and o != s:
			o.on_friend_died(s)


func on_soldier_down(s, by) -> void:
	stats["downed"][s.team] += 1
	if by != null and is_instance_valid(by) and by.team != s.team:
		by.on_kill()
	log_event("%s is down!" % s.display_name)
	if mine(s):
		_autopause("autopause_down", "%s is down!" % s.display_name)
	selected.erase(s)
	s.selected = false
	for o in soldiers:
		if o.team == s.team and o != s and o.is_active() and o.global_position.distance_to(s.global_position) < 25.0:
			o.morale -= 5.0


## A prisoner talks: his comrades' current positions become known to the captors.
func on_soldier_surrendered(s) -> void:
	stats["surrendered"][s.team] += 1
	selected.erase(s)
	s.selected = false
	log_event("%s surrenders!" % s.display_name)
	var captors: int = 1 - s.team
	var n := 0
	for e in active_soldiers(s.team):
		last_known[captors][e] = {"pos": e.global_position, "time": sim_time}
		n += 1
	if n > 0:
		log_event("The prisoner talks: %d enemy positions revealed" % n)
	for o in active_soldiers(s.team):
		if o.global_position.distance_to(s.global_position) < 30.0:
			o.morale -= 4.0


func request_covering_fire(team: int) -> void:
	covering_fire_until[team] = sim_time + 10.0


## Each wounded man without help gets the nearest comrade able to go (with some hesitation).
func _assign_rescues() -> void:
	for d in soldiers:
		if not d.is_down() or d.rescuer != null:
			continue
		var best = null
		var best_d := 25.0
		for s in active_soldiers(d.team):
			if not s.can_rescue():
				continue
			var dist: float = s.global_position.distance_to(d.global_position)
			if s.role == "medic" and dist < 45.0:
				dist = 0.0  # this is his job
			if s.role == "mg" or s.role == "sniper":
				dist += 10.0  # the gunner keeps the gun firing if anyone else can go
			if dist < best_d:
				best_d = dist
				best = s
		if best != null and (best.role == "medic" or randf() < 0.6):
			best.start_rescue(d)
	# Medics also bandage walking wounded when it is quiet around them.
	for m in soldiers:
		if m.role != "medic" or not m.can_rescue() or m.suppression > 20.0:
			continue
		var pick = null
		var pick_d := 20.0
		for w in active_soldiers(m.team):
			if w == m or w.rescuer != null or w.health >= w.max_health * 0.75:
				continue
			var dist: float = m.global_position.distance_to(w.global_position)
			if dist < pick_d:
				pick_d = dist
				pick = w
		if pick != null:
			m.start_patch(pick)


func on_soldier_fled(s) -> void:
	stats["fled"][s.team] += 1
	log_event("%s fled the battlefield" % s.display_name)
	selected.erase(s)
	s.selected = false


func _infantry_count(team: int) -> int:
	var n := 0
	for s in active_soldiers(team):
		if s.role != "crew":
			n += 1
	return n


var end_reason := ""
var sim_speed := 1.0
var _user_paused := false
var _last_contact := -99.0
var collapse := preload("res://scripts/core/collapse.gd").new()


## Space bar pause (orders still work). The deployment phase is this same pause.
func set_game_paused(p: bool, text := "PAUSED - orders still work") -> void:
	_user_paused = p
	if platoon != null and not p:
		platoon.begin()
	get_tree().paused = p or hud.menu_open()
	hud.set_paused(p, text)


## Optional pause on important events (Options > Game).
func _autopause(setting: String, text: String) -> void:
	if autobattle or as_soldier or game_over or _user_paused or dev != null or not bool(Settings.game.get(setting, false)):
		return
	set_game_paused(true, "%s - %s to continue" % [text, Settings.key_name("pause").to_upper()])


const SPEEDS := [0.5, 1.0, 2.0, 4.0]
const TICKS := 30


## How fast the battle runs. Up to 2x every step of the simulation stays 1/30 s long, only more of
## them are made; at 4x the steps are twice as long, or a big battle would not keep up. When the PC
## cannot follow, the battle runs slower instead of the picture stuttering.
func set_speed(v: float, silent := false) -> void:
	sim_speed = clampf(v, SPEEDS[0], SPEEDS[-1])
	Engine.time_scale = sim_speed
	Engine.physics_ticks_per_second = int(TICKS * clampf(sim_speed, 1.0, 2.0))
	Engine.max_physics_steps_per_frame = 3 if sim_speed <= 1.0 else 4
	if not silent:
		hud.flash("Speed x%s" % str(sim_speed))


func _normal_time() -> void:
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = TICKS
	Engine.max_physics_steps_per_frame = 3


## Running fast and something happens: back to normal time (Options > Game).
func _ease_off(why: String) -> void:
	if sim_speed > 1.0 and not autobattle and bool(Settings.game.get("slow_on_contact", true)):
		set_speed(1.0, true)
		hud.flash("%s: normal speed" % why)


func restart() -> void:
	if get_tree().has_meta("front_battle"):
		get_tree().get_meta("front_battle").erase("outcome")
	_normal_time()
	get_tree().paused = false
	Loading.travel("res://scenes/main.tscn", Loading.last)


func go_to_menu() -> void:
	if get_tree().has_meta("front_battle"):
		var handoff: Dictionary = get_tree().get_meta("front_battle")
		get_tree().remove_meta("front_battle")
		get_tree().set_meta("front_return", handoff)
	_normal_time()
	get_tree().paused = false
	Loading.travel("res://scenes/menu.tscn")


func _on_game_over() -> void:
	if winner == player_team and sound != null and not background:
		sound.manager.voices.announce("de" if player_team == 0 else "ru", "victory")
	if get_tree().has_meta("front_battle"):
		var handoff: Dictionary = get_tree().get_meta("front_battle")
		var dead := [0, 0]
		var lost := [0, 0]
		var men := [0, 0]
		var armour := [0, 0]
		for s in soldiers:
			men[s.team] += 1
			if s.is_dead():
				dead[s.team] += 1
		for tank in tanks:
			armour[tank.team] += 1
			if tank.state == "knocked_out":
				lost[tank.team] += 1
		var wrecks := [[], []]  # by the names the campaign has for them
		var survivors := [[], []]  # Grand Campaign 2.0: persistent veteran crews, kills & nicknames!
		var gone := [[], []]  # what the campaign had attached and lost here: no loss of the company's own tanks
		var brought: Dictionary = handoff.get("attached", {}).duplicate(true)
		for u in tanks + field_guns:
			if is_instance_valid(u) and u.state in ["knocked_out", "destroyed"] and brought.get(u.team, []).has(str(u.kind)):
				brought[u.team].erase(str(u.kind))
				gone[u.team].append(str(u.kind))
		var apart: Array = gone.duplicate(true)
		for tank in tanks:
			if tank.state == "knocked_out":
				if apart[tank.team].has(str(tank.kind)):
					apart[tank.team].erase(str(tank.kind))
					continue
				wrecks[tank.team].append(str(tank.kind).get_slice("_", 0).replace("t60", "t40").replace("kv1e", "kv1"))
			elif tank.is_active():
				survivors[tank.team].append({
					"kind": str(tank.kind), "name": str(tank.display_name),
					"kills": int(tank.kills), "vet": int(tank.vet_level()) if tank.has_method("vet_level") else 0,
					"hull_pct": 100 if not tank.track_broken[0] and not tank.track_broken[1] else 70,
				})
		for s in soldiers:
			if s.is_active() and s.role != "crew" and int(s.kills) >= 1:
				survivors[s.team].append({
					"kind": "infantry", "name": str(s.display_name),
					"kills": int(s.kills), "vet": int(s.vet_level()) if s.has_method("vet_level") else 1,
					"hull_pct": int(s.health),
				})
		handoff["outcome"] = [winner, dead, lost, men, armour, wrecks, survivors, gone]
	if headless_test:
		return
	if background:
		# Behind the menu: let it play out a moment, then the menu starts a new one.
		get_tree().create_timer(6.0).timeout.connect(func(): battle_finished.emit())
		return
	if soldier_mode != null:
		soldier_mode.battle_over()
		return
	get_tree().create_timer(2.5, true).timeout.connect(func(): hud.show_report(build_report()))


## Everything the end-of-battle screen shows.
func build_report() -> Dictionary:
	var sides: Array = []
	for team in range(2):
		var started := 0
		var killed := 0
		var alive := 0
		var best = null
		for s in soldiers:
			if s.team != team:
				continue
			if s.role != "crew":
				started += 1
			if s.is_dead():
				killed += 1
			elif s.is_active() and s.role != "crew":
				alive += 1
			if best == null or s.kills > best.kills:
				best = s
		var tank_lines: Array = []
		var best_tank = null
		for t in tanks:
			if t.team != team:
				continue
			tank_lines.append([t.display_name, t.status_text(), t.kills])
			if best_tank == null or t.kills > best_tank.kills:
				best_tank = t
		var mvp := ""
		var mvp_kills := 0
		if best != null and best.kills > 0:
			mvp = best.display_name
			mvp_kills = best.kills
		if best_tank != null and best_tank.kills > mvp_kills:
			mvp = best_tank.display_name
			mvp_kills = best_tank.kills
		sides.append({
			"name": team_name(team), "started": started, "alive": alive, "killed": killed,
			"downed": stats["downed"][team], "rescued": stats["rescued"][team], "bled_out": stats["bled_out"][team],
			"fled": stats["fled"][team], "surrendered": stats["surrendered"][team],
			"shots": stats["shots"][team], "hits": stats["hits"][team],
			"grenades": stats["grenades"][team], "at_throws": stats["at_throws"][team],
			"tank_shots": stats["tank_shots"][team], "tank_hits": stats["tank_hits"][team], "pens": stats["pens"][team],
			"tanks": tank_lines, "mvp": mvp, "mvp_kills": mvp_kills})
		if mode in ["capture", "versus"]:
			sides[team]["vp"] = int(ceil(capture.vp[team]))
			sides[team]["flags"] = capture.owned(team)
			sides[team]["bought"] = capture.bought[team]
		if capture is Skirmish:
			sides[team]["commanders"] = range(seats[team].size()).map(func(c): return [seats[team][c], capture.tally(team, c)])
	return {"winner": winner, "player_team": player_team, "spectator": spectator, "reason": end_reason,
		"time": time_string(), "sides": sides, "difficulty": difficulty}


## Enemy quality from the difficulty: experience and nerve of men and tank crews.
func _apply_difficulty() -> void:
	if difficulty == 1:
		return
	for t in tanks:
		if t.team == 1 - player_team:
			_harden(t)


## Enemy quality from the difficulty, for one man or tank (also for reinforcements).
func _harden(u) -> void:
	var dx: float = [-0.15, 0.0, 0.1, 0.18][level_of(u.team, u.cmdr)]
	if u.has_method("is_tank"):
		u.experience = clampf(u.experience + dx, 0.1, 0.9)
		return
	u.experience = clampf(u.experience + dx, 0.05, 0.95)
	u.base_morale = 55.0 + u.experience * 35.0
	u.morale = u.base_morale


## A man or tank of a grand campaign's formation brings along what it has been through (including persistent veteran stars & kills!).
func _from_campaign(u) -> void:
	var b: Dictionary = get_tree().get_meta("front_battle", {})
	if not b.has("xp"):
		return
	u.experience = clampf(float(b.xp[u.team]) + randf_range(-0.14, 0.14), 0.08, 0.95)
	if not u.has_method("is_tank"):
		u.base_morale = (55.0 + u.experience * 35.0) * lerpf(0.72, 1.04, float(b.nerve[u.team]))
		u.morale = u.base_morale
	# Apply persistent surviving veteran crew kills, stars & names from previous Grand Campaign battles!
	if b.has("veterans") and b["veterans"] is Dictionary:
		var vlist: Array = b["veterans"].get(u.team, [])
		var is_tk: bool = u.has_method("is_tank")
		for idx in range(vlist.size()):
			var v = vlist[idx]
			if not (v is Dictionary) or bool(v.get("_used", false)):
				continue
			var match_ok: bool = (is_tk and str(v.get("kind", "")) != "infantry") or (not is_tk and str(v.get("kind", "")) == "infantry" and u.role != "crew")
			if match_ok:
				v["_used"] = true
				u.kills = maxi(int(u.kills), int(v.get("kills", 0)))
				u.experience = minf(0.96, u.experience + 0.08 * float(v.get("vet", 1)))
				var vname := str(v.get("name", ""))
				if vname != "":
					u.display_name = vname
				break


func _apply_settings() -> void:
	if sun != null:
		sun.shadow_enabled = int(Settings.video["shadows"]) > 0
	if weather != null and weather.env != null:
		weather.env.ssao_enabled = int(Settings.video["shadows"]) >= 1
		weather.env.ssao_intensity = AtmosphereConfig.SSAO_INTENSITY
	var sz := Settings.shadow_size()
	if sz > 0:
		RenderingServer.directional_shadow_atlas_set_size(sz, true)


## Lane (z) of a squad: three lanes as before, spread evenly for other counts.
func lane_for(team: int, sq: int) -> float:
	var n: int = team_squads[team]
	if n == 3:
		return LANES[sq] if sq < 3 else 0.0
	if n <= 1:
		return 0.0
	return -60.0 + 120.0 * sq / float(n - 1) if n >= 4 else [-30.0, 30.0][sq]


func _check_end() -> void:
	if is_sandbox:
		return  # an empty side only means it has not been placed yet
	if capture != null:
		return  # the capture mode decides (victory points, time)
	for team in range(2):
		# Tanks cannot hold ground alone: once the infantry is gone, they withdraw.
		# A last couple of stragglers facing a whole platoon slip away as well.
		# Bailed-out tank crews do not count: they cannot hold ground.
		var mine := _infantry_count(team)
		var theirs := _infantry_count(1 - team)
		if platoon != null and platoon.reserve_coming(team):
			continue  # more men are on their way
		if mine <= 3 and mine > 0 and theirs >= 5 and theirs >= mine * 3:
			game_over = true
			winner = 1 - team
			log_event("The last %s stragglers slip away. %s win." % [team_name(team), team_name(winner)])
			end_reason = "The last %s stragglers slip away." % team_name(team)
			_on_game_over()
			return
		if mine == 0:
			game_over = true
			winner = 1 - team
			if active_tanks(team).is_empty():
				log_event("%s squad is destroyed or routed. %s win." % [team_name(team), team_name(winner)])
				end_reason = "%s squad is destroyed or routed." % team_name(team)
			else:
				log_event("%s infantry is destroyed or routed; its tanks withdraw. %s win." % [team_name(team), team_name(winner)])
				end_reason = "%s infantry is destroyed or routed; its tanks withdraw." % team_name(team)
			_on_game_over()
			return


# ---------------------------------------------------------------- headless testing

## --test-drive[=sight]: take over our first tank, drive it forward, lay the gun on the
## nearest enemy tank we can see (else on a point ahead) and fire when the gun is on.
var test_drive := ""
var _td_fire := 0.0
var _td_shots := 0


func _test_drive_tick(delta: float) -> void:
	if driver == null or not ready_done or game_over:
		return
	if not driver.active():
		if sim_time > 1.0 and sim_time < 2.0:
			var mine := active_tanks(player_team)
			if not mine.is_empty():
				driver.scripted = true
				driver.take(mine[0])
				camera_rig.sight = test_drive == "sight"
				print("[drive] took %s" % mine[0].display_name)
		return
	var t = driver.tank
	t.drive_throttle = 1.0 if sim_time < 14.0 else 0.0
	t.drive_steer = 0.3 if sim_time > 6.0 and sim_time < 9.0 else 0.0
	var tgt = null
	var best := 600.0
	for e in visible_enemy_tanks(player_team):
		var d: float = e.global_position.distance_to(t.global_position)
		if d < best:
			best = d
			tgt = e
	var look_at_p: Vector3 = tgt.aim_point() if tgt != null else t.global_position + t.hull_forward() * 150.0 + Vector3(0, 1.5, 0)
	var eye: Vector3 = camera_rig.cam.global_position
	var dir := (look_at_p - eye).normalized()
	camera_rig.drive_yaw = rad_to_deg(atan2(-dir.x, -dir.z))
	camera_rig.drive_pitch = rad_to_deg(asin(clampf(dir.y, -1.0, 1.0)))
	_td_fire -= delta
	if tgt != null and _td_fire <= 0.0 and t.fire_block() == "" and t.gun_direction().angle_to(t.manual_aim - t.muzzle_position()) < 0.01:
		_td_fire = 2.0
		_td_shots += 1
		print("[drive] t=%.1f fires %s at %s d=%.0f moving=%s" % [sim_time, t.loaded, tgt.display_name, best, t.is_moving()])
		t.request_fire()
	if Engine.get_physics_frames() % 90 == 0:
		print("[drive] t=%.0f pos=%s speed=%.1f km/h heading=%.0f turret=%.0f loaded=%s block=%s aim=%s" % [sim_time, t.global_position.snapped(Vector3.ONE), t.kmh(), rad_to_deg(t.heading), rad_to_deg(t.turret_yaw), t.loaded, t.fire_block(), driver.aim_point.snapped(Vector3.ONE)])


## --test-buy=atr,mortar (capture mode): both sides get these reinforcements for free at once.
var test_buy: PackedStringArray = []


## --test-support: our officer calls smoke 70 m ahead at 8 s, then the heaviest barrage
## on the nearest enemy he can see (or 120 m ahead) at 30 s; the camera watches.
var test_support := 0


func _test_support_tick() -> void:
	if test_support == 0 or not ready_done:
		return
	var team := player_team
	var off = null
	for s in active_soldiers(team):
		if s.role == "officer":
			off = s
			break
	if off == null:
		return
	var ahead := Vector3(1.0 if team == 0 else -1.0, 0.0, 0.0)
	if test_support == 1 and sim_time > 8.0:
		test_support = 2
		support.pts[team] = 2000.0
		var p: Vector3 = terrain.on_ground(clamp_to_map(off.global_position + ahead * 70.0))
		for dist in [70.0, 55.0, 40.0, 28.0]:
			for ang in [0.0, 0.5, -0.5, 1.0, -1.0]:
				var c: Vector3 = terrain.on_ground(clamp_to_map(off.global_position + ahead.rotated(Vector3.UP, ang) * dist))
				if support.observer_for(team, c) != null:
					p = c
					break
			if support.observer_for(team, p) != null:
				break
		var cat: Array = support.catalog(team)
		var why: String = support.call_fire(team, cat[cat.size() - 1], p)
		print("[support] smoke at %s: %s" % [p.snapped(Vector3.ONE), why if why != "" else "called"])
		camera_rig.position = Vector3(p.x - ahead.x * 25.0, 0.0, p.z)
		camera_rig.distance = 55.0
	elif test_support == 2 and sim_time < 45.0 and not smokes.is_empty():
		var sp: Vector3 = smokes[0]["pos"]
		camera_rig.position = Vector3(sp.x - ahead.x * 20.0, 0.0, sp.z)
	elif test_support == 2 and sim_time > 45.0:
		var tgt = null
		for e in visible_enemies(team):
			if tgt == null or e.global_position.distance_to(off.global_position) < tgt.global_position.distance_to(off.global_position):
				tgt = e
		var p2: Vector3 = tgt.global_position if tgt != null else terrain.on_ground(clamp_to_map(off.global_position + ahead * 120.0))
		var why2: String = support.call_fire(team, support.catalog(team)[1], p2)
		if why2 == "":
			test_support = 3
			print("[support] barrage at %s" % p2.snapped(Vector3.ONE))
			camera_rig.position = Vector3(p2.x - ahead.x * 30.0, 0.0, p2.z)
			camera_rig.distance = 70.0
		elif Engine.get_physics_frames() % 60 == 0:
			print("[support] barrage refused: %s" % why2)


var _under_leaves: Array = []
var _leaf_look := 0.0

## Who the leaves open for: the chosen men first, then ours, then the enemies we see; one for every few metres.
func _look_through_leaves(dt: float) -> void:
	if camera_rig == null or world_root == null or as_soldier:
		return
	_leaf_look -= dt
	if _leaf_look <= 0.0:
		_leaf_look = 0.25
		_under_leaves = []
		var at: Vector3 = camera_rig.position
		var near: Array = soldiers.filter(func(s): return is_instance_valid(s) and s.is_alive() and (s.team == player_team or s.seen) and s.global_position.distance_squared_to(at) < 4900.0)
		var rank := func(s) -> float: return s.global_position.distance_to(at) + (0.0 if s in selected else (100.0 if s.team == player_team else 200.0))
		near.sort_custom(func(a, b): return rank.call(a) < rank.call(b))
		for s in near:
			if _under_leaves.size() >= 14:
				break
			if not _under_leaves.any(func(o): return o.global_position.distance_squared_to(s.global_position) < 5.0):
				_under_leaves.append(s)
	OrganicTrees.show_through(_under_leaves.filter(func(s): return is_instance_valid(s)), dt)


func _process(_delta: float) -> void:
	if not headless_test:
		_look_through_leaves(_delta)
	_poll_radial_hold()
	_test_support_tick()
	if test_drive != "":
		_test_drive_tick(_delta)
	if not test_buy.is_empty() and ready_done and sim_time > 1.0 and capture != null:
		for team in [0, 1]:
			for item in capture.catalog(team):
				if item["id"] in test_buy:
					capture.cp[team] += float(item["cost"])
					capture.buy(team, item)
		test_buy = []
	if shot_times.is_empty() or not ready_done:
		return
	if follow_cam > 0.0 and (camera_rig.follow == null or not camera_rig.follow.is_alive()):
		# Screenshots up close: keep the camera on a man who is fighting.
		var best = null
		for s in soldiers:
			if s.is_active() and s.team == player_team and (best == null or (s.act.begins_with("tie_") if test_tourniquet else s.target != null)):
				best = s
		if best != null:
			camera_rig.follow = best
			camera_rig.distance = follow_cam
			camera_rig._target_distance = follow_cam
			camera_rig.position = best.global_position
	if sim_time >= float(shot_times[0]):
		shot_times.pop_front()
		var img := get_viewport().get_texture().get_image()
		var path := "%s/shot_%03d.png" % [shot_dir, int(sim_time)]
		img.save_png(path)
		print("[test] screenshot %s" % path)
		if shot_times.is_empty():
			get_tree().quit()


func _intro_message() -> void:
	log_event("You command a %s platoon (%d squads%s). The enemy is somewhere to the %s." % [
		team_name(player_team), team_squads[player_team], "" if tanks.is_empty() else (" and %d tank%s" % [active_tanks(player_team).size(), "" if active_tanks(player_team).size() == 1 else "s"]),
		"east" if player_team == 0 else "west"])


func _run_ui_test() -> void:
	await get_tree().create_timer(float(OS.get_environment("UI_TEST_WAIT")) if OS.get_environment("UI_TEST_WAIT") != "" else 4.0, true, false, true).timeout
	match ui_test:
		"pause":
			hud.toggle_pause_menu()
		"options":
			hud.toggle_pause_menu()
			hud._open_options()
		"report":
			hud.show_report(build_report())
		"capture":
			# Player view of the capture mode: a squad selected, reinforcements panel open,
			# one squad already bought and on its way.
			_select(squad_members(player_team, 0), false)
			if hud.capture_ui != null:
				capture.buy(player_team, capture.catalog(player_team)[2])
				hud.diorama_hud.toggle_build(0)
			if OS.get_environment("UI_DRAG") != "":
				rdrag_line = [clamp_to_map(camera_rig.position + Vector3(14, 0, -14)), clamp_to_map(camera_rig.position + Vector3(14, 0, 14))]
		"fx":
			# Effects close up: a burning patch, a smoking wreck and two blasts.
			var c: Vector3 = terrain.on_ground(camera_rig.position)
			var holder := Node3D.new()
			world_root.add_child(holder)
			holder.global_position = c + Vector3(-6.0, 0.0, 4.0)
			var only := OS.get_environment("FX_ONLY")
			if only != "boom":
				fx.fire(holder, Vector3(0, 0.5, 0))
				fx.fire_patch(c + Vector3(6.0, 0.0, 6.0), 30.0)
			await get_tree().create_timer(2.5, true, false, true).timeout
			if only != "fire":
				fx.explosion(terrain.on_ground(c + Vector3(-2.0, 0.0, -6.0)))
			await get_tree().create_timer(float(OS.get_environment("FX_DT")) if OS.get_environment("FX_DT") != "" else 1.2, true, false, true).timeout
			if only != "fire":
				fx.explosion(terrain.on_ground(c + Vector3(5.0, 0.0, -3.0)))
			await get_tree().create_timer(0.35, true, false, true).timeout
			get_viewport().get_texture().get_image().save_png("%s/ui_fx.png" % shot_dir)
			print("[test] ui screenshot fx")
			get_tree().quit()
			return
	await get_tree().create_timer(1.0, true, false, true).timeout
	# Slow software renderers: make sure the frame on screen shows the latest state.
	for i in range(3):
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/ui_%s.png" % [shot_dir, ui_test])
	print("[test] ui screenshot %s" % ui_test)
	get_tree().quit()


## Two places on open ground with something low to climb between them, for the tests.
func _low_wall() -> Array:
	for x in range(-250, 251):
		for z in range(-250, 251):
			var c: Vector2i = grid.world_to_cell(Vector3(x + 0.5, 0.0, z + 0.5))
			if not range(-2, 3).all(func(i): return grid.is_vault(c + Vector2i(i, 0))):
				continue
			var a := c - Vector2i(0, 3)
			var b := c + Vector2i(0, 3)
			if grid.is_walkable(a) and grid.is_walkable(b) and not grid.is_vault(a) and not grid.is_vault(b):
				return [terrain.on_ground(grid.cell_to_world(a)), terrain.on_ground(grid.cell_to_world(b))]
	return [Vector3.ZERO, Vector3(0.0, 0.0, 6.0)]


func _self_test() -> void:
	var p: PackedVector3Array = grid.find_path(Vector3(-SPAWN_X, 0, 0), Vector3(SPAWN_X, 0, 0))
	print("[test] path west->east: %d waypoints" % p.size())
	var ends := _low_wall()
	var over: PackedVector3Array = grid.find_path(ends[0], ends[1])
	var climbs := 0
	for q in over:
		if grid.is_vault(grid.world_to_cell(q)):
			climbs += 1
	print("[test] path over low wall: %d waypoints, %d on the wall" % [over.size(), climbs])
	var high := 0
	for cp in cover.points:
		if cp.high.has(true):
			high += 1
	print("[test] cover points: %d (with high cover: %d)" % [cover.points.size(), high])


func _finish_autobattle() -> void:
	set_physics_process(false)
	print("==== AUTOBATTLE SUMMARY (%.0f s simulated) ====" % sim_time)
	for team in range(2):
		print("%-10s alive %d | shots %d | hits %d | kills %d | fled %d | downed %d, rescued %d, bled out %d, surrendered %d" % [
			team_name(team), active_soldiers(team).size(), stats["shots"][team], stats["hits"][team],
			stats["kills"][team], stats["fled"][team], stats["downed"][team], stats["rescued"][team], stats["bled_out"][team], stats["surrendered"][team]])
	for team in range(2):
		var e: int = stats["engaged"][team]
		print("%-10s time in cover while enemy known: %d%% | grenades thrown %d, blasts %d, thrown back %d, killed %d, hurt %d" % [
			team_name(team), 100 * stats["covered"][team] / maxi(e, 1), stats["grenades"][team], stats["blasts"][team], stats["throwbacks"][team], stats["gkills"][team], stats["gwounds"][team]])
	for team in range(2):
		print("%-10s tanks: shots %d, hits on tanks %d (pen %d, non-pen %d, ricochet %d) | tanks lost %d, crew killed %d | AT throws %d, tanks lost to infantry %d" % [
			team_name(team), stats["tank_shots"][team], stats["tank_hits"][team], stats["pens"][team], stats["nonpens"][team],
			stats["ricochets"][team], stats["tanks_lost"][team], stats["crew_killed"][team], stats["at_throws"][team], stats["tanks_killed_by_inf"][1 - team]])
	for t in tanks:
		print("  %-14s %-9s pos(%5.1f,%5.1f) crew %d/%d  AP %d HE %d  kills %d  hits taken %d (pen %d)  %s" % [
			t.display_name, team_name(t.team), t.global_position.x, t.global_position.z, t.crew_alive(), t.crew.size(),
			t.ammo.get("AP", 0), t.ammo.get("HE", 0), t.kills, t.hits_taken, t.pens_taken, t.status_text()])
	for s in soldiers:
		if s.is_active():
			print("  %-28s %-6s pos(%5.1f,%5.1f) %-14s morale %3d ammo %d/%d visible_foes %d threats %d" % [
				s.display_name, s.role, s.global_position.x, s.global_position.z, s.status_text(), int(s.morale),
				s.ammo_mag, s.ammo_reserve, visible_enemies(s.team).size(), threat_positions(s.team).size()])
	if capture != null:
		var fl := ""
		for f in capture.flags:
			fl += "%s:%s " % [f.letter, "-" if f.owner < 0 else ("G" if f.owner == 0 else "S")]
		print("capture: flags %s| VP %.0f / %.0f | CP %.0f / %.0f | bought %d / %d | squads %d / %d | tanks %d / %d" % [fl,
			capture.vp[0], capture.vp[1], capture.cp[0], capture.cp[1], capture.bought[0], capture.bought[1],
			team_squads[0], team_squads[1], active_tanks(0).size(), active_tanks(1).size()])
	if structures != null and structures.dig_craters:
		var burnt := 0
		for b in structures.buildings:
			if b.burnt:
				burnt += 1
		print("structures: pieces destroyed %d | roofs collapsed %d | burnt %d | craters %d" % [
			structures.destroyed_pieces, structures.collapsed_houses, burnt, structures.craters_dug])
	print("winner: %s" % (team_name(winner) if winner >= 0 else "none (time limit)"))
	get_tree().quit()


# ---------------------------------------------------------------- player input

func _unhandled_input(event: InputEvent) -> void:
	if not ready_done or background:
		return
	if soldier_mode != null:
		if soldier_mode.handle_input(event):
			get_viewport().set_input_as_handled()
		return
	if driver != null and driver.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if soldier_driver != null and soldier_driver.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if armed_order != "":
				armed_order = ""
			elif support != null and support.pending != null:
				support.pending = null
				hud.flash(L.t("Fire mission cancelled"))
			elif follow_view.on() and not hud.menu_open():
				follow_view.stop()
			else:
				hud.toggle_pause_menu()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F10 and is_sandbox and dev == null:
			open_dev_mode()
			return
		if hud.menu_open():
			return
		if event.is_action_pressed("pause"):
			set_game_paused(not _user_paused)
		elif event.is_action_pressed("toggle_help"):
			hud.toggle_help()
		elif event.is_action_pressed("toggle_minimap") and minimap != null:
			minimap.visible = not minimap.visible
		elif event.is_action_pressed("restart"):
			restart()
		elif event.is_action_pressed("speed_up"):
			set_speed(sim_speed * 2.0)
		elif event.is_action_pressed("speed_down"):
			set_speed(sim_speed * 0.5)
		elif event.is_action_pressed("follow"):
			follow_view.toggle()
			return
		elif event.is_action_pressed("follow_next"):
			follow_view.step(-1 if event.shift_pressed else 1)
		if autobattle:
			return
		for o in CommandBar.ORDERS:
			if event.is_action_pressed(o[2]):
				give_order(o[0], true)
				return
		if event.is_action_pressed("select_all"):
			_select((active_soldiers(player_team) + active_tanks(player_team)).filter(mine), false)
			sound.answer("select", selected)
		elif event.is_action_pressed("reinforce"):
			hud.diorama_hud.toggle_build(0)
		elif event.is_action_pressed("drive_tank"):
			_take_tank()
		elif event.is_action_pressed("support"):
			hud.diorama_hud.toggle_build(3)
		elif event.keycode == KEY_U:
			if selected.any(func(u): return is_instance_valid(u) and u.has_method("is_tank") and u.passengers.size() > 0):
				order_unload_vehicles()
			elif selected.any(func(u): return is_instance_valid(u) and u.has_method("is_tank") and u.towed_gun != null):
				order_unhook_vehicles()
		elif event.keycode >= KEY_1 and event.keycode <= KEY_9:
			var gidx: int = event.keycode - KEY_1
			if event.ctrl_pressed:
				_save_control_group(gidx)
			else:
				_select_by_number(gidx, event.shift_pressed)
		return
	if autobattle or hud.menu_open():
		return
	if support != null and support.pending != null and event is InputEventMouseButton and event.pressed:
		# Picking the target of a fire mission.
		if event.button_index == MOUSE_BUTTON_LEFT:
			var gp = mouse_ground(event.position)
			if gp != null:
				support.player_click(terrain.on_ground(clamp_to_map(gp)))
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			support.pending = null
			hud.flash(L.t("Fire mission cancelled"))
		get_viewport().set_input_as_handled()
		return
	if platoon != null and platoon.placing != null and event is InputEventMouseButton and event.pressed \
			and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		# Laying out the army: the card in hand goes down here.
		if event.button_index == MOUSE_BUTTON_LEFT:
			var pp = mouse_ground(event.position)
			if pp != null:
				platoon.place(clamp_to_map(pp), event.shift_pressed)
		else:
			platoon.placing = null
		get_viewport().set_input_as_handled()
		return
	if radial_menu != null and radial_menu.is_open:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			radial_menu.close_cancel()
			_rdragging = false
			get_viewport().set_input_as_handled()
			return
		elif event is InputEventMouseMotion:
			radial_menu.update_cursor(event.position)
			get_viewport().set_input_as_handled()
			return
		elif event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed:
				radial_menu.confirm_current()
				_rdragging = false
				get_viewport().set_input_as_handled()
				return
			elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
				radial_menu.confirm_current()
				_rdragging = false
				get_viewport().set_input_as_handled()
				return
	if armed_order != "" and event is InputEventMouseButton and event.pressed:
		# An order in hand: this click says where.
		if event.button_index == MOUSE_BUTTON_LEFT:
			_place_order(event.position, event.shift_pressed)
			get_viewport().set_input_as_handled()
			return
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			armed_order = ""
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_dragging = true
				_drag_start = event.position
				_drag_double = event.double_click
			elif _dragging:
				_dragging = false
				hud.set_drag(Rect2(), false)
				if _drag_start.distance_to(event.position) < 6.0:
					_click_select(event.position, event.shift_pressed, _drag_double or event.ctrl_pressed)
					sound.answer("select", selected)
				else:
					_box_select(Rect2(_drag_start, event.position - _drag_start).abs(), event.shift_pressed)
					sound.answer("select", selected)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				_rdragging = true
				_rdrag_start = event.position
				_rmb_down_ms = Time.get_ticks_msec()
			elif _rdragging:
				_rdragging = false
				rdrag_line = []
				if _rdrag_start.distance_to(event.position) < 24.0:
					_command(event.position)
				else:
					# Right-drag: the line the men should form, from where it started to where it ended.
					var a = mouse_ground(_rdrag_start)
					var b = mouse_ground(event.position)
					if a != null and b != null:
						move_order(clamp_to_map((a + b) * 0.5), event.shift_pressed, clamp_to_map(a), clamp_to_map(b))
	elif event is InputEventMouseMotion and _dragging:
		hud.set_drag(Rect2(_drag_start, event.position - _drag_start).abs(), true)
	elif event is InputEventMouseMotion and _rdragging and _rdrag_start.distance_to(event.position) >= 24.0:
		var a2 = mouse_ground(_rdrag_start)
		var b2 = mouse_ground(event.position)
		rdrag_line = [] if a2 == null or b2 == null else [clamp_to_map(a2), clamp_to_map(b2)]


## An order picked from the bar or with its key, waiting for the click that says where.
var armed_order := ""
var order_cursor: OrderCursor = null
var ghosts: MoveGhosts = null
var order_plan := {}  # man -> where and how his last order ends (plan_move), until he is there
var _order_kind := "move"
var _posture_by_order := {}  # men whose posture came with an order: the next plain move frees them
var _drag_double := false
var _rdragging := false
var _rdrag_start := Vector2.ZERO
var _rmb_down_ms := 0
var radial_menu: RadialOrderMenu = null
var head_tags: SoldierHeadTags = null
var soldier_chat: SoldierChat = null
var follow_view: FollowView = null


func _poll_radial_hold() -> void:
	# Optional CLI preview flag (--show-radial) for automated visual verification
	if OS.get_cmdline_user_args().has("--show-radial") and ready_done and sim_time > 1.2 and radial_menu != null and not radial_menu.is_open:
		var vp := get_viewport().get_visible_rect().size
		radial_menu.open_at(vp * 0.5, camera_rig.position, false, world_root)
		radial_menu.hovered_idx = 0
		radial_menu._open_anim = 1.0
	# Open RMB Radial Wheel when player holds RMB > 220ms without drawing a formation drag line
	if _rdragging and radial_menu != null and not radial_menu.is_open and not selected.is_empty():
		var held_ms := Time.get_ticks_msec() - _rmb_down_ms
		var cur_mp := get_viewport().get_mouse_position()
		if held_ms >= SoldierMoveConfig.RMB_HOLD_THRESHOLD_MS and _rdrag_start.distance_to(cur_mp) < 24.0:
			var gp = mouse_ground(_rdrag_start)
			if gp != null:
				var wpos: Vector3 = terrain.on_ground(clamp_to_map(gp))
				var over_b := false
				if structures != null:
					for bld in structures.buildings:
						if bld == structures.house_at(wpos):
							over_b = true
							break
				radial_menu.open_at(_rdrag_start, wpos, over_b, world_root)


## [how they move, stay put on arrival, posture (-1: each his own), answer]
const ORDER_HOW := {
	"auto_cover": ["jog", false, -1, "move"],
	"occupy": ["jog", false, -1, "move"],
	"attack": ["assault", false, -1, "attack"],
	"sprint": ["sprint", false, 0, "move"],
	"tactical": ["tactical", false, 1, "move"],
	"defend": ["tactical", true, 1, "hold"],
	"dig": ["jog", false, -1, "dig"],
	"retreat": ["sprint", false, -1, "retreat"],
}


func _set_order_mode(how: Array) -> void:
	if how[0] == "assault" and not selected.is_empty() and selected[0].has_method("is_active"):
		# They answer first, then go in shouting.
		var first = selected[0]
		get_tree().create_timer(1.6, false).timeout.connect(func():
			if is_instance_valid(first) and first.is_active() and first.has_method("set_tactical_mode"):
				sound.cry("warcry", first))
	for u in selected:
		if not is_instance_valid(u) or not u.has_method("set_tactical_mode"):
			continue
		u.set_tactical_mode(how[0], how[1])
		if how[2] >= 0:
			u.forced_posture = how[2]
			_posture_by_order[u] = true
		elif _posture_by_order.has(u):
			u.forced_posture = -1
			_posture_by_order.erase(u)


func _execute_radial_order(order_id: String, world_pos: Vector3, queue := false) -> void:
	if selected.is_empty():
		return
	if order_id == "ambush":
		order_ambush_sector(world_pos)
		return
	if not ORDER_HOW.has(order_id):
		return
	sound.play_ui("order_confirm", -5.0)
	var how: Array = ORDER_HOW[order_id]
	_set_order_mode(how)
	_order_kind = order_id
	command_world(world_pos, queue)
	_order_kind = "move"
	if order_id == "dig":
		for u in selected:
			if "dig_there" in u:
				u.dig_there = true
	sound.answer(how[3], selected)


## The plain order to go somewhere (right button, minimap): back to the normal pace.
func move_order(point: Vector3, queue := false, line_a = null, line_b = null) -> void:
	if selected.is_empty():
		return
	if not queue:
		_set_order_mode(ORDER_HOW["auto_cover"])
	command_world(point, queue, line_a, line_b)
	sound.answer("move", selected)


## An order from the bar or from its key. Some work at once; the others wait for a click on the
## ground (the same key again: right where the mouse is).
func give_order(id: String, from_key := false) -> void:
	if autobattle or spectator or game_over or selected.is_empty():
		return
	match id:
		"hold":
			_order_hold()
		"roe":
			cycle_roe()
		"rejoin":
			order_rejoin()
		"dig_now":
			order_dig()
		"flag_up":
			order_flag()
		"stand":
			_set_posture(Soldier.Posture.STAND)
		"crouch":
			_set_posture(Soldier.Posture.CROUCH)
		"prone":
			_set_posture(Soldier.Posture.PRONE)
		"auto_posture":
			_set_posture(-1)
		"drive":
			_take_tank()
		"follow":
			follow_view.toggle()
		"smoke_pop":
			for u in selected:
				if is_instance_valid(u) and u.has_method("deploy_defensive_smoke"):
					u.deploy_defensive_smoke()
		"kit":
			for u in selected:
				if InventoryScreen.can_open(u):
					hud.open_inventory(u)
					return
		"repair":
			_order_repair_nearest()
		"unload":
			order_unload_vehicles()
		"unhook":
			order_unhook_vehicles()
		"barrage":
			if not selected.any(func(u): return is_instance_valid(u) and u.has_method("has_barrage_order") and u.has_barrage_order()):
				return
			if armed_order != id:
				armed_order = id
				if hud != null:
					hud.flash("BARRAGE: click target area on the battlefield (RMB cancels)")
			elif from_key:
				_place_order(get_viewport().get_mouse_position(), false)
			else:
				armed_order = ""
		_:
			if not selected.any(func(u): return is_instance_valid(u) and not u.has_method("is_tank")):
				return
			if armed_order != id:
				armed_order = id
			elif from_key:
				_place_order(get_viewport().get_mouse_position(), false)
			else:
				armed_order = ""


func _place_order(pos: Vector2, keep: bool) -> void:
	var id := armed_order
	if not keep:
		armed_order = ""
	if id == "grenade":
		_order_grenade(pos)
		return
	if id == "smoke":
		_order_smoke(pos)
		return
	if id in ["mine_at", "mine_ap", "sandbags", "supply", "satchel"]:
		_order_engineering(id, pos)
		return
	if id == "flare":
		_order_manual_flare(pos)
		return
	if id == "barrage":
		var gb = mouse_ground(pos)
		if gb != null:
			var pt: Vector3 = terrain.on_ground(clamp_to_map(gb))
			for u in selected:
				if is_instance_valid(u) and u.has_method("has_barrage_order") and u.has_barrage_order():
					u.order_barrage(pt)
			if order_cursor != null:
				order_cursor.ping("attack", pt)
		return
	var enemy = enemy_at(pos)
	if id == "attack" and enemy != null:
		_order_fire_at(enemy)
		return
	var g = mouse_ground(pos)
	if g != null:
		_execute_radial_order(id, terrain.on_ground(clamp_to_map(g)), keep)


func _order_hold() -> void:
	var all_hold := true
	for s in selected:
		all_hold = all_hold and s.hold_position
	for s in selected:
		s.hold_position = not all_hold
		if "player_order_lock_until" in s:
			s.player_order_lock_until = sim_time + 35.0
	if not all_hold:
		# Halt: the arm goes up, everybody stops and gets down at once.
		var men: Array = selected.filter(func(s): return not s.has_method("is_tank") and s.is_moving())
		signal_group(men, "signal_halt")
		after_signal(men, false, func(who): for s in who: s.halt())
		sound.answer("hold", selected)


## Cycle Rules of Engagement (0=FIRE FREE, 1=RETURN FIRE, 2=HOLD FIRE) for selected units.
func cycle_roe() -> void:
	var live: Array = selected.filter(func(u): return is_instance_valid(u) and u.is_active() and "roe" in u)
	if live.is_empty():
		return
	var next_roe: int = (int(live[0].roe) + 1) % 3
	for u in live:
		u.roe = next_roe
		if next_roe == 2:
			u.focus_target = null
	var labels := ["FIRE FREE", "RETURN FIRE", "HOLD FIRE"]
	sound.play_ui("order_confirm", -7.0)
	hud.flash("ROE: %s" % labels[next_roe])
	log_event("ROE set to %s (%d units)" % [labels[next_roe], live.size()])


## Regroup detached soldier(s) back onto their squad leader (or remaining squadmates).
func order_rejoin() -> void:
	var men: Array = selected.filter(func(u): return is_instance_valid(u) and u.is_active() and not u.has_method("is_tank"))
	if men.is_empty():
		return
	var moved := 0
	var places := {}
	var anchor_pos := Vector3.ZERO
	for u in men:
		var squad: Array = squad_members(player_team, u.squad_id)
		if squad.size() <= 1:
			continue
		# Prefer squad officer/leader, otherwise nearest non-selected active squadmate.
		var leader = null
		for m in squad:
			if m != u and not men.has(m) and (m.role == "officer" or m.role == "leader"):
				leader = m
				break
		if leader == null:
			var best_d := INF
			for m in squad:
				if m != u and not men.has(m):
					var dm: float = u.global_position.distance_to(m.global_position)
					if dm < best_d:
						best_d = dm
						leader = m
		if leader == null:
			# Whole squad selected: regroup stragglers onto the squad leader.
			for m in squad:
				if m.role == "officer" or m.role == "leader":
					leader = m
					break
			if leader == null or leader == u:
				continue
		u.hold_position = false
		u.focus_target = null
		u.waypoints.clear()
		var threats := threat_positions(player_team)
		var fallback := Vector3(enemy_side_x(player_team), 0.0, leader.global_position.z)
		var cp = cover.find_cover(u, leader.global_position, 5.5, threats, fallback, self) if cover != null else null
		if cp != null and u.move_to_cover(cp, true):
			places[u] = cp.pos
			anchor_pos = leader.global_position
			moved += 1
		elif u.order_move(leader.global_position, true, true):
			places[u] = leader.global_position
			anchor_pos = leader.global_position
			moved += 1
	if moved > 0:
		sound.play_ui("order_confirm", -6.0)
		sound.answer("move", men)
		_show_order("move", anchor_pos, places)
		hud.flash(L.tf("%d soldier(s) rejoining squad", [moved]))
	else:
		hud.flash(L.t("Squad is already together"))


## Damaged allied tank under the cursor (for 1-click contextual Engineer REPAIR).
func damaged_ally_tank_at(pos: Vector2):
	var t = _tank_pick(pos, player_team, false)
	if t != null and FieldEngineering.tank_needs_repair(t):
		return t
	return null


func order_repair_tank(tk) -> void:
	if tk == null or not is_instance_valid(tk) or not FieldEngineering.tank_needs_repair(tk):
		hud.flash(L.t("Tank does not need repairs"))
		return
	var eng = null
	var best_d := INF
	for u in selected:
		if is_instance_valid(u) and u.is_active() and not u.has_method("is_tank") and u.role == "engineer":
			var d: float = u.global_position.distance_to(tk.global_position)
			if d < best_d:
				best_d = d
				eng = u
	if eng == null:
		hud.flash(L.t("Select an Engineer to repair vehicles"))
		return
	if eng.start_eng_job("repair", tk.global_position, tk):
		sound.play_ui("order_confirm", -6.0)
		sound.answer("move", [eng])
		_show_order("repair", tk.global_position, {eng: tk.global_position})
		hud.flash("%s repairing %s" % [eng.display_name, tk.display_name])


## Allied transport or tank with free passenger seats under the cursor (for 1-click BOARD).
func boardable_ally_tank_at(pos: Vector2):
	var t = _tank_pick(pos, player_team, false)
	if t != null and mine(t) and t.is_active() and not t.on_fire and t.free_seats() > 0:
		return t
	# A tank its crew gave up, sound enough to be manned again.
	var cam: Camera3D = camera_rig.cam
	for e in tanks:
		if e.team == player_team and e.state == "abandoned" and not cam.is_position_behind(e.aim_point()) \
				and cam.unproject_position(e.aim_point()).distance_to(pos) < 45.0 \
				and selected.any(func(u): return is_instance_valid(u) and not u.has_method("is_tank") and e.can_recrew(u)):
			return e
	return null


func order_board_vehicle(tk) -> void:
	var empty: bool = tk != null and is_instance_valid(tk) and tk.state == "abandoned"
	if tk == null or not is_instance_valid(tk) or (tk.free_seats() <= 0 and not empty):
		hud.flash(L.t("Vehicle has no free seats"))
		return
	var men: Array = selected.filter(func(u): return is_instance_valid(u) and u.is_active() and not u.has_method("is_tank") and u.riding_vehicle == null)
	if men.is_empty():
		return
	men.sort_custom(func(a, b): return a.global_position.distance_squared_to(tk.global_position) < b.global_position.distance_squared_to(tk.global_position))
	var slots: int = tk._empty_posts().size() if empty else tk.free_seats()
	var sent: Array = []
	var places := {}
	for i in range(mini(slots, men.size())):
		var s = men[i]
		s.hold_position = false
		s.waypoints.clear()
		s.board_target = tk
		if s.global_position.distance_to(tk.global_position) <= 4.8:
			tk.embark_soldier(s)
		else:
			s.order_move(tk.global_position, false, true)
		sent.append(s)
		places[s] = tk.global_position
	if not sent.is_empty():
		sound.play_ui("order_confirm", -6.0)
		sound.answer("move", sent)
		_show_order("board", tk.global_position, places)
		hud.flash("%d soldier(s) boarding %s" % [sent.size(), tk.short_name])


func order_unload_vehicles() -> void:
	var unloaded := 0
	for u in selected:
		if is_instance_valid(u) and u.has_method("is_tank") and u.passengers.size() > 0:
			unloaded += u.passengers.size()
			u.disembark_all(false)
	if unloaded > 0:
		sound.play_ui("order_confirm", -6.0)
	else:
		hud.flash(L.t("No passengers on board"))


func order_unhook_vehicles() -> void:
	var unhooked := 0
	for u in selected:
		if is_instance_valid(u) and u.has_method("is_tank") and u.towed_gun != null:
			if is_instance_valid(u.towed_gun) and u.towed_gun.has_method("unhook"):
				u.towed_gun.unhook()
			else:
				u.towed_gun = null
			unhooked += 1
	if unhooked > 0:
		sound.play_ui("order_confirm", -6.0)
		hud.flash(L.t("Field gun unhooked and deployed"))


# ---------------------------------------------------------------- field guns (Wave 3)

func spawn_field_gun(team: int, kind: String, pos: Vector3, spawn_crew := true):
	var d: Dictionary = field_gun_defs.get(kind, {})
	if d.is_empty():
		push_error("[Main] Unknown field gun kind: " + kind)
		return null
	var fg := FieldGun.new()
	fg.cmdr = spawning
	world_root.add_child(fg)
	var num: int = _gun_num[team]
	_gun_num[team] += 1
	fg.setup(self, team, kind, d, terrain.on_ground(clamp_to_map(pos)), num, spawn_crew)
	field_guns.append(fg)
	return fg


func active_field_guns(team: int) -> Array:
	var out: Array = []
	for fg in field_guns:
		if is_instance_valid(fg) and fg.team == team and fg.is_active():
			out.append(fg)
	return out


func _gun_pick(pos: Vector2, team: int, only_seen: bool):
	var cam: Camera3D = camera_rig.cam
	var best = null
	var best_d := 42.0
	for fg in field_guns:
		if not is_instance_valid(fg) or not fg.is_alive():
			continue
		if team >= 0 and fg.team != team:
			continue
		if only_seen and not fg.seen:
			continue
		if cam.is_position_behind(fg.aim_point()):
			continue
		var d := cam.unproject_position(fg.aim_point()).distance_to(pos)
		if d < best_d:
			best_d = d
			best = fg
	return best


func unmanned_gun_at(pos: Vector2):
	var fg = _gun_pick(pos, -1, false)
	if fg != null and (fg.is_unmanned() or (fg.team == player_team and fg.crew_needed() > 0)):
		return fg
	return null


func towable_gun_at(pos: Vector2, veh):
	var fg = _gun_pick(pos, -1, false)
	if fg != null and fg.can_tow_me(veh):
		return fg
	return null


func order_crew_gun(fg) -> void:
	if fg == null or not is_instance_valid(fg) or not fg.is_alive():
		return
	var need: int = fg.crew_needed()
	if need <= 0:
		hud.flash(L.t("Field gun is already fully crewed"))
		return
	var men: Array = selected.filter(func(u): return is_instance_valid(u) and u.is_active() and not u.has_method("is_tank") and not u.has_method("is_field_gun") and u.manned_gun == null)
	if men.is_empty():
		return
	men.sort_custom(func(a, b): return a.global_position.distance_squared_to(fg.global_position) < b.global_position.distance_squared_to(fg.global_position))
	var sent: Array = []
	var places := {}
	for i in range(mini(need, men.size())):
		var s = men[i]
		s.hold_position = false
		s.waypoints.clear()
		s.crew_gun_target = fg
		if s.global_position.distance_to(fg.global_position) <= 3.8:
			fg.assign_crewman(s)
		else:
			s.order_move(fg.global_position, false, true)
		sent.append(s)
		places[s] = fg.global_position
	if not sent.is_empty():
		sound.play_ui("order_confirm", -6.0)
		sound.answer("move", sent)
		_show_order("crew_gun", fg.global_position, places)
		hud.flash("%d soldier(s) crewing %s" % [sent.size(), fg.short_name])


func order_tow_gun(veh, fg) -> void:
	if veh == null or fg == null or not is_instance_valid(veh) or not is_instance_valid(fg):
		return
	if not fg.can_tow_me(veh):
		return
	if veh.global_position.distance_to(fg.global_position) <= 9.5:
		fg.hook_to(veh)
	else:
		veh.order_move(fg.global_position, false, true)
		hud.flash("%s moving to hook %s" % [veh.short_name, fg.short_name])
	sound.play_ui("order_confirm", -6.0)
	_show_order("tow", fg.global_position, {veh: fg.global_position})


func _order_repair_nearest() -> void:
	var best_t = null
	var best_d := INF
	var ref_p := Vector3.ZERO
	var cnt := 0
	for u in selected:
		if is_instance_valid(u) and u.is_active() and not u.has_method("is_tank") and u.role == "engineer":
			ref_p += u.global_position
			cnt += 1
	if cnt == 0:
		hud.flash(L.t("Select an Engineer to repair vehicles"))
		return
	ref_p /= float(cnt)
	for t in active_tanks(player_team):
		if FieldEngineering.tank_needs_repair(t):
			var d: float = t.global_position.distance_to(ref_p)
			if d < best_d:
				best_d = d
				best_t = t
	if best_t != null:
		order_repair_tank(best_t)
	else:
		hud.flash(L.t("No damaged allied tanks to repair"))


func _order_engineering(kind: String, pos: Vector2) -> void:
	var g = mouse_ground(pos)
	if g == null:
		return
	var wpos: Vector3 = terrain.on_ground(clamp_to_map(g))
	var eng = null
	var best_d := INF
	for u in selected:
		if not is_instance_valid(u) or not u.is_active() or u.has_method("is_tank") or u.role != "engineer":
			continue
		var de: bool = u.team == 0
		var has_item := true
		match kind:
			"mine_at": has_item = u.inv.count("mine_at_de" if de else "mine_at_su") > 0
			"mine_ap": has_item = u.inv.count("mine_ap_de" if de else "mine_ap_su") > 0
			"supply": has_item = u.inv.count("supply_crate") > 0
			"satchel": has_item = u.inv.count("satchel_de" if de else "satchel_su") > 0
		if not has_item:
			continue
		var d: float = u.global_position.distance_to(wpos)
		if d < best_d:
			best_d = d
			eng = u
	if eng == null:
		hud.flash(L.t("No engineer with remaining equipment"))
		return
	if eng.start_eng_job(kind, wpos):
		sound.play_ui("order_confirm", -6.0)
		sound.answer("move", [eng])
		_show_order(kind, wpos, {eng: wpos})


func _order_manual_flare(pos: Vector2) -> void:
	var g = mouse_ground(pos)
	if g == null:
		return
	var wpos: Vector3 = terrain.on_ground(clamp_to_map(g))
	var shooter = null
	var best_d := INF
	for u in selected:
		if is_instance_valid(u) and u.is_active() and not u.has_method("is_tank") and u.inv.count("flare_gun") > 0:
			var d: float = u.global_position.distance_to(wpos)
			if d < best_d and d <= 140.0:
				best_d = d
				shooter = u
	if shooter == null:
		hud.flash(L.t("No observer/officer in range (140m) with flare gun"))
		return
	shooter.inv.take("flare_gun")
	if vfx != null and vfx.has_method("spawn_flare"):
		vfx.spawn_flare(wpos, 36.0, 80.0)
	sound.play("whistle", wpos + Vector3(0.0, 20.0, 0.0), -4.0)
	active_flares.append({"pos": wpos, "r": 80.0, "until": sim_time + 36.0})
	_show_order("flare", wpos)
	hud.flash("ILLUMINATION FLARE FIRED!")


## Downed friendly soldier under the cursor (for 1-click contextual RESCUE).
func downed_friend_at(pos: Vector2):
	var cam: Camera3D = camera_rig.cam
	if cam == null:
		return null
	var best = null
	var best_d := 34.0
	for s in soldiers:
		if s.team != player_team or not s.is_down():
			continue
		var p: Vector3 = s.global_position + Vector3(0.0, 0.35, 0.0)
		if cam.is_position_behind(p):
			continue
		var d := cam.unproject_position(p).distance_to(pos)
		if d < best_d:
			best_d = d
			best = s
	return best


## Fallen soldier with usable ammo, grenades, smoke or bandages (for 1-click contextual RESUPPLY/LOOT).
func lootable_body_at(pos: Vector2):
	var cam: Camera3D = camera_rig.cam
	if cam == null:
		return null
	var best = null
	var best_d := 30.0
	for s in soldiers:
		if not s.is_dead():
			continue
		if s.total_ammo() <= 0 and s.grenades <= 0 and s.smoke_grenades <= 0 and s.inv.count("bandage") <= 0:
			continue
		var p: Vector3 = s.global_position + Vector3(0.0, 0.28, 0.0)
		if cam.is_position_behind(p):
			continue
		var d := cam.unproject_position(p).distance_to(pos)
		if d < best_d:
			best_d = d
			best = s
	return best


## 1-click contextual RESCUE: sends the best selected soldier (preferring medic) to save a downed comrade.
func order_rescue_target(downed) -> void:
	if downed == null or not is_instance_valid(downed) or not downed.is_down():
		return
	var men: Array = selected.filter(func(u): return is_instance_valid(u) and u.is_active() and not u.has_method("is_tank"))
	if men.is_empty():
		return
	var best = null
	var best_score := INF
	for s in men:
		if s.state == Soldier.State.PANIC:
			continue
		var sc: float = s.global_position.distance_to(downed.global_position)
		if s.role == "medic":
			sc -= 40.0
		if s.rescuing != null:
			sc += 25.0
		if sc < best_score:
			best_score = sc
			best = s
	if best == null:
		hud.flash(L.t("No available soldier to rescue"))
		return
	if downed.rescuer != null and is_instance_valid(downed.rescuer) and downed.rescuer != best:
		downed.rescuer._end_rescue()
	best.hold_position = false
	best.scavenge_from = null
	best.manual_loot_target = null
	best.waypoints.clear()
	if best.start_rescue(downed):
		sound.play_ui("order_confirm", -5.0)
		_show_order("rescue", downed.global_position, {best: downed.global_position})
		hud.flash(L.tf("%s rescuing %s", [best.display_name, downed.display_name]))
	else:
		hud.flash(L.t("Cannot reach downed soldier"))


## 1-click contextual RESUPPLY/LOOT: sends nearest selected soldier needing supplies to loot a fallen body.
func order_resupply_from(body) -> void:
	if body == null or not is_instance_valid(body) or not body.is_dead():
		return
	var men: Array = selected.filter(func(u): return is_instance_valid(u) and u.is_active() and not u.has_method("is_tank"))
	if men.is_empty():
		return
	var best = null
	var best_score := INF
	for s in men:
		if s.state == Soldier.State.PANIC:
			continue
		var sc: float = s.global_position.distance_to(body.global_position)
		if s.ammo_type() == body.ammo_type() and s.total_ammo() < int(s.weapon["reserve"]):
			sc -= 18.0
		if s.grenades < 2 and body.grenades > 0:
			sc -= 6.0
		if sc < best_score:
			best_score = sc
			best = s
	if best == null:
		return
	best.hold_position = false
	best.scavenge_from = null
	best.manual_loot_target = body
	best.waypoints.clear()
	if best.order_move(body.global_position, false, true):
		sound.play_ui("order_confirm", -6.0)
		sound.answer("move", [best])
		_show_order("resupply", body.global_position, {best: body.global_position})
		hud.flash(L.tf("%s moving to resupply", [best.display_name]))
	else:
		best.manual_loot_target = null
		hud.flash(L.t("Cannot reach body for resupply"))


## The enemy we can see under the mouse.
func enemy_at(pos: Vector2):
	var enemy = _tank_pick(pos, 1 - player_team, true)
	if enemy != null:
		return enemy
	var egun = _gun_pick(pos, 1 - player_team, true)
	if egun != null and egun.is_active():
		return egun
	return _screen_pick(pos, 1 - player_team, true)


func _order_fire_at(enemy) -> void:
	for s in selected:
		s.focus_target = enemy
	log_event("Focus fire on %s" % enemy.display_name)
	sound.play_ui("order_confirm", -5.0)
	sound.answer("attack", selected)
	_show_order("attack", enemy.global_position)
	signal_group(selected.filter(func(s): return not s.has_method("is_tank") and not s.is_moving()), "signal_point")


func _show_order(kind: String, point: Vector3, places := {}) -> void:
	if order_cursor != null:
		order_cursor.ping(kind, point, places)


func look_at_units(list: Array) -> void:
	if list.is_empty():
		return
	var c := Vector3.ZERO
	for u in list:
		c += u.global_position
	camera_rig.glide_to(c / list.size())


## While the right button is dragged: the line being drawn (the overlay previews the slots).
var rdrag_line: Array = []
var control_groups: Dictionary = {}  # key 0..8 -> Array of units (Ctrl+1..9)
var _last_number := -1
var _last_number_time := -10.0


func _save_control_group(i: int) -> void:
	var live: Array = []
	for u in selected:
		if is_instance_valid(u) and u.is_active():
			live.append(u)
	if live.is_empty():
		control_groups.erase(i)
		hud.flash("GROUP %d CLEARED" % (i + 1))
		return
	control_groups[i] = live
	hud.flash("GROUP %d ASSIGNED (%d)" % [i + 1, live.size()])


## Number keys select custom Ctrl+1..9 control groups (or squad/tank by default);
## pressing twice smoothly centres the camera on the group; Shift adds to selection.
func _select_by_number(i: int, add: bool) -> void:
	if control_groups.has(i):
		var grp: Array = []
		for u in control_groups[i]:
			if is_instance_valid(u) and u.is_active():
				grp.append(u)
		if not grp.is_empty():
			var now_g := Time.get_ticks_msec() / 1000.0
			if _last_number == i and now_g - _last_number_time < 0.4:
				look_at_units(grp)
			_last_number = i
			_last_number_time = now_g
			_select(grp, add)
			sound.answer("select", grp)
			return
	var my_sq := my_squads()
	var squad_count := my_sq.size()
	if i >= squad_count:
		# 4, 5, 6...: the platoon's tanks.
		var own: Array = tanks.filter(mine)
		var k := i - squad_count
		if k < own.size() and own[k].is_active():
			var now2 := Time.get_ticks_msec() / 1000.0
			if _last_number == i and now2 - _last_number_time < 0.4:
				look_at_units([own[k]])
			_last_number = i
			_last_number_time = now2
			_select([own[k]], add)
			sound.answer("select", [own[k]])
		return
	var men := squad_members(player_team, my_sq[i])
	if men.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if _last_number == i and now - _last_number_time < 0.4:
		look_at_units(men)
	_last_number = i
	_last_number_time = now
	_select(men, add)
	sound.answer("select", men)


## Ambush Sector of Fire (Cone de Emboscada): locks selected tanks, field guns & infantry onto a ±35° fire corridor.
func order_ambush_sector(world_pos: Vector3, half_arc_deg := 35.0) -> void:
	if selected.is_empty():
		return
	var cnt := 0
	for u in selected:
		if not is_instance_valid(u) or not u.is_active():
			continue
		if u.has_method("set_ambush_sector"):
			u.set_ambush_sector(world_pos, half_arc_deg)
			cnt += 1
		else:
			u.stop()
			u.hold_position = true
			if "watch_dir" in u:
				var wd: Vector3 = world_pos - u.global_position
				wd.y = 0.0
				if wd.length_squared() > 0.1:
					u.watch_dir = wd.normalized()
					u.facing = u.watch_dir
			u.forced_posture = 1
			cnt += 1
	if cnt > 0:
		sound.play_ui("order_confirm", -5.0)
		sound.answer("hold", selected)
		hud.flash("AMBUSH SECTOR SET (±%d°)" % int(half_arc_deg))


## Take direct control of the selected tank, field gun, or friendly soldier (T / E).
func _take_tank() -> void:
	if spectator or autobattle:
		return
	var pick_tank = null
	var pick_gun = null
	var pick_man = null
	for s in selected:
		if not is_instance_valid(s) or not s.is_active():
			continue
		if s.has_method("is_tank") and pick_tank == null:
			pick_tank = s
		elif s.has_method("is_field_gun") and s.team == player_team and pick_gun == null:
			pick_gun = s
		elif not s.has_method("is_tank") and not s.has_method("is_field_gun") and s.team == player_team and pick_man == null:
			pick_man = s
	if pick_tank != null and driver != null:
		driver.take(pick_tank)
		return
	if pick_gun != null and driver != null:
		driver.take(pick_gun)
		return
	if pick_man != null and soldier_driver != null:
		soldier_driver.take(pick_man)
		return
	var own := active_tanks(player_team).filter(mine)
	if own.size() == 1 and driver != null:
		driver.take(own[0])
		return
	var my_guns := active_field_guns(player_team).filter(mine)
	if my_guns.size() == 1 and driver != null:
		driver.take(my_guns[0])
		return
	hud.flash(L.t("Select a friendly soldier, field gun or tank first"))


## The flag under the mouse our men could go and turn: its mast, or the ground at its foot.
func flag_under(pos: Vector2):
	if capture == null or not selected.any(func(u): return is_instance_valid(u) and not u.has_method("is_tank")):
		return null
	var cam: Camera3D = camera_rig.cam
	var g = mouse_ground(pos)
	for f in capture.flags:
		if not capture.open_for(f, player_team):
			continue
		if g != null and Vector2(g.x - f.pos.x, g.z - f.pos.z).length() < 2.0:
			return f
		var top: Vector3 = f.pos + Vector3.UP * 10.0
		if cam.is_position_behind(f.pos) or cam.is_position_behind(top):
			continue
		var a := cam.unproject_position(f.pos)
		var b := cam.unproject_position(top)
		if Geometry2D.get_closest_point_to_segment(pos, a, b).distance_to(pos) < 13.0:
			return f
	return null


## Up to two of the selected men go to the rope of that flag (the nearest one, if none is named);
## the others cover the place. Given again to the men already at it: they stop.
func order_flag(f = null) -> void:
	if capture == null:
		return
	var men: Array = selected.filter(func(s): return is_instance_valid(s) and not s.has_method("is_tank") and s.is_active())
	if men.is_empty():
		return
	if f == null:
		var busy: Array = men.filter(func(s): return s.flag_job != null)
		if not busy.is_empty():
			for s in busy:
				s.leave_flag()
				s.stop()
			return
		var c := Vector3.ZERO
		for s in men:
			c += s.global_position / men.size()
		for x in capture.flags:
			if capture.open_for(x, player_team) and (f == null or c.distance_to(x.pos) < c.distance_to(f.pos)):
				f = x
	if f == null:
		hud.flash(L.t("Every flag here is already ours"))
		return
	var crew: Array = capture.send(f, player_team, men, true)
	if crew.is_empty():
		hud.flash(L.t("Nobody can get to the flag"))
		return
	sound.play_ui("order_confirm", -5.0)
	var rest: Array = men.filter(func(s): return not crew.has(s) and Vector2(s.global_position.x - f.pos.x, s.global_position.z - f.pos.z).length() > f.radius * 0.8)
	if not rest.is_empty():
		var all := selected
		selected = rest
		command_world(f.pos)
		selected = all
	var places := {}
	for s in crew:
		places[s] = capture.rope_spot(f, s.flag_slot)
	_show_order("flag", f.pos, places)
	log_event("%d men to flag %s" % [crew.size(), f.letter])
	sound.answer("move", crew)


## The selected men dig in where they are, facing the enemy; again to stop.
func order_dig() -> void:
	var men: Array = selected.filter(func(s): return is_instance_valid(s) and not s.has_method("is_tank") and s.is_active())
	if men.is_empty():
		return
	if men.all(func(s): return s.digging):
		for s in men:
			s.stop_digging()
		return
	var why := ""
	var n := 0
	for s in men:
		if s.digging:
			n += 1
			continue
		var no: String = s.order_dig(true)
		if no == "":
			n += 1
		else:
			why = no
	if n > 0:
		log_event("%d men dig in" % n)
		sound.answer("dig", men)
	else:
		hud.flash(L.t(why))


func _set_posture(p: int) -> void:
	for s in selected:
		if not s.has_method("is_tank"):
			s.forced_posture = p
			if "player_order_lock_until" in s:
				s.player_order_lock_until = sim_time + 35.0
			_posture_by_order.erase(s)


func _select(list: Array, add: bool) -> void:
	armed_order = ""
	if not add:
		for s in selected:
			s.selected = false
		selected.clear()
	for s in list:
		if not selected.has(s):
			selected.append(s)
			s.selected = true


func _screen_pick(pos: Vector2, team: int, only_seen: bool):
	var cam: Camera3D = camera_rig.cam
	var best = null
	var best_d := 30.0
	for s in soldiers:
		if s.team != team or not s.is_active():
			continue
		if only_seen and not s.seen:
			continue
		if cam.is_position_behind(s.aim_point()):
			continue
		var d := cam.unproject_position(s.aim_point()).distance_to(pos)
		if d < best_d:
			best_d = d
			best = s
	return best


func _tank_pick(pos: Vector2, team: int, only_seen: bool):
	var cam: Camera3D = camera_rig.cam
	var best = null
	var best_d := 45.0
	for t in tanks:
		if t.team != team or not t.is_active() or (only_seen and not t.seen):
			continue
		if cam.is_position_behind(t.aim_point()):
			continue
		var d := cam.unproject_position(t.aim_point()).distance_to(pos)
		if d < best_d:
			best_d = d
			best = t
	return best


## One click takes the whole squad, a double click only that man. The flag over a squad or a tank
## can be clicked too. Shift adds, or takes away what was already selected.
func _click_select(pos: Vector2, add: bool, one := false) -> void:
	var list: Array = []
	var tk = _tank_pick(pos, player_team, false)
	var fg = _gun_pick(pos, player_team, false)
	var s = _screen_pick(pos, player_team, false)
	if tk != null:
		list = [tk]
	elif fg != null and fg.is_active():
		list = [fg]
	elif s != null:
		list = [s] if one else squad_members(player_team, s.squad_id)
	else:
		list = hud.diorama_hud.badge_at(pos)
	if not list.is_empty() and not mine(list[0]):
		hud.flash(L.tf("These are the men of %s", [seats[player_team][list[0].cmdr]["name"]]))
		list = []
	if add and not list.is_empty() and list.all(func(u): return selected.has(u)):
		for u in list:
			u.selected = false
			selected.erase(u)
		return
	_select(list, add)


func _box_select(rect: Rect2, add: bool) -> void:
	var cam: Camera3D = camera_rig.cam
	var list: Array = []
	for s in (active_soldiers(player_team) + active_tanks(player_team) + active_field_guns(player_team)).filter(mine):
		if not cam.is_position_behind(s.aim_point()) and rect.has_point(cam.unproject_position(s.aim_point())):
			list.append(s)
	_select(list, add)


func _command(pos: Vector2) -> void:
	if selected.is_empty():
		return
	var enemy = enemy_at(pos)
	if enemy != null:
		_order_fire_at(enemy)
		return
	var fl = flag_under(pos)
	if fl != null:
		order_flag(fl)
		return
	var has_inf: bool = selected.any(func(u): return is_instance_valid(u) and u.is_active() and not u.has_method("is_tank") and not u.has_method("is_field_gun"))
	if has_inf and not Input.is_key_pressed(KEY_SHIFT):
		var has_eng: bool = selected.any(func(u): return is_instance_valid(u) and u.is_active() and not u.has_method("is_tank") and not u.has_method("is_field_gun") and u.role == "engineer")
		if has_eng:
			var dmg_tk = damaged_ally_tank_at(pos)
			if dmg_tk != null:
				order_repair_tank(dmg_tk)
				return
		var crew_fg = unmanned_gun_at(pos)
		if crew_fg != null:
			order_crew_gun(crew_fg)
			return
		var board_tk = boardable_ally_tank_at(pos)
		if board_tk != null:
			order_board_vehicle(board_tk)
			return
		var downed = downed_friend_at(pos)
		if downed != null:
			order_rescue_target(downed)
			return
		var body = lootable_body_at(pos)
		if body != null:
			order_resupply_from(body)
			return
	elif not has_inf and not Input.is_key_pressed(KEY_SHIFT):
		for u in selected:
			if is_instance_valid(u) and u.has_method("is_tank") and u.can_tow():
				var tfg = towable_gun_at(pos, u)
				if tfg != null:
					order_tow_gun(u, tfg)
					return
	var g = mouse_ground(pos)
	if g != null:
		sound.play_ui("order_confirm", -9.0)
		move_order(clamp_to_map(g), Input.is_key_pressed(KEY_SHIFT))


## Move order for the selection. The men spread along a line across the direction of
## travel (or along the line the player dragged with the right button), keeping their
## left-to-right order so nobody crosses the others' paths; tanks stay a little behind.
## With queue (Shift) the point is added to each unit's list of waypoints.
func command_world(point: Vector3, queue := false, line_a = null, line_b = null) -> void:
	if selected.is_empty():
		return
	for x in selected:
		if is_instance_valid(x) and "dig_there" in x:
			x.dig_there = false
	var sent := _who_goes()
	var men: Array = sent[0]
	var veh: Array = sent[1]
	if not queue and line_a == null and not men.is_empty() and _garrison(men, point):
		var inside := {}
		for u in men:
			if u.is_moving():
				inside[u] = u.path[u.path.size() - 1]
		_show_order("occupy", point, inside)
		men = []
		if veh.is_empty():
			return
	var plan := plan_move(point, _order_kind if _order_kind != "move" else "", queue, line_a, line_b, men, veh)
	var slots := {}
	for u in plan.keys():
		slots[u] = plan[u]["pos"]
		if plan[u].has("watch"):
			u.watch_dir = plan[u]["watch"]
			if not queue:
				u._reaction_delay = plan[u]["delay"]
	if platoon != null and platoon.deploying and not queue:
		slots = platoon.set_down(slots)
		for u in plan.keys():
			if plan[u].has("vehicle") and not slots.has(u):
				u.heading = atan2(-plan[u]["face"].x, -plan[u]["face"].z)
	_show_order(_order_kind, point, slots)
	var on_foot: Array = []
	for u in slots.keys():
		var goal: Vector3 = clamp_to_map(slots[u])
		u.focus_target = null
		if queue and (_pending_orders.any(func(o): return o[2].has(u)) or u.is_moving() or not u.waypoints.is_empty() or (u.has_method("is_tank") and u.order_goal != null)):
			u.waypoints.append(goal)
			if plan[u].has("vehicle"):
				u.end_facing = plan[u]["face"]
			continue
		u.waypoints.clear()
		if u.has_method("is_tank") or u.has_method("is_field_gun"):
			u.order_move(goal, false, true)
			u.end_facing = plan[u]["face"]
			order_plan[u] = plan[u]
		else:
			on_foot.append(u)
			order_plan[u] = plan[u]
	if on_foot.is_empty():
		return
	var given := signal_group(on_foot, "signal_spread" if line_a != null else _sign_for(on_foot, point))
	after_signal(on_foot, given, func(who):
		for u in who:
			var cp = plan[u].get("point")
			var free: bool = cp != null and (cp.reserved_by == null or cp.reserved_by == u or not is_instance_valid(cp.reserved_by) or not cp.reserved_by.is_active())
			if not free or not u.move_to_cover(cp, true):
				u.order_move(clamp_to_map(slots[u]), true, true))


## How an order to go there would end for each of the selected, without giving it:
## {unit: {pos, face, pose, cover, point}}. The order itself and the ghosts both ask here.
func plan_move(point: Vector3, kind: String, queue := false, line_a = null, line_b = null, men = null, veh = null) -> Dictionary:
	if men == null:
		men = []
		veh = []
		var sent := _who_goes()
		men = sent[0]
		veh = sent[1]
		if line_a == null and not queue and not men.is_empty():
			var inside := _house_plan(men, point)
			if not inside.is_empty():
				return inside
	var out := {}
	var slots := formation(men, veh, point, queue, line_a, line_b, kind)
	var deploying: bool = platoon != null and platoon.deploying and not queue
	var how: Array = ORDER_HOW.get(kind, ORDER_HOW["auto_cover"])
	var threats := threat_positions(player_team)
	var snapped := {}
	if not deploying and cover != null and not men.is_empty() and kind != "dig":
		# Compute squad line axis & desired facing direction (respects RMB drag line directly!)
		var c_pos := Vector3.ZERO
		for u in men:
			c_pos += _order_origin(u, queue)
		c_pos /= float(men.size())
		var face_dir := point - c_pos
		face_dir.y = 0.0
		if face_dir.length() < 0.8:
			var yaw_rad := deg_to_rad(camera_rig.yaw)
			face_dir = Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad))
		face_dir = face_dir.normalized()
		var line_axis := Vector3(-face_dir.z, 0.0, face_dir.x)
		var grp_center := point
		if line_a != null and line_b != null:
			var ab_v: Vector3 = line_b - line_a
			ab_v.y = 0.0
			if ab_v.length() > 1.5:
				line_axis = ab_v.normalized()
				grp_center = (line_a + line_b) * 0.5
				face_dir = Vector3(line_axis.z, 0.0, -line_axis.x)
				if face_dir.dot(grp_center - c_pos) < 0.0:
					face_dir = -face_dir
		var snap_r := 6.5
		if kind == "auto_cover" or kind == "defend":
			snap_r = 9.0
		elif kind == "sprint" or kind == "retreat":
			snap_r = 0.0
		elif kind == "attack" or kind == "tactical":
			snap_r = 4.5
		snapped = cover.find_cover_slots_for_group(men, grp_center, line_axis, face_dir, line_a, line_b, threats, self, snap_r)
	var taken: Array = []
	for u in slots.keys():
		var p := clamp_to_map(slots[u])
		if u.has_method("is_tank") or u.has_method("is_field_gun"):
			out[u] = _plan_vehicle(u, p, threats, deploying)
			continue
		var cp = snapped.get(u, null)
		if cp == null and not deploying and cover != null and kind != "dig" and kind != "sprint" and kind != "retreat" and line_a == null:
			var watch_ref: Vector3 = _watch_plan[u][0] if _watch_plan.has(u) else u.facing
			var fb := p + watch_ref.normalized() * 60.0 if watch_ref.length_squared() > 0.01 else Vector3(enemy_side_x(u.team), 0.0, p.z)
			cp = cover.find_cover(u, p, 3.8, threats, fb, self)
		if cp != null:
			taken.append([cp, cp.reserved_by])
			cp.reserved_by = u  # nobody else of them gets it; put back below
			p = cp.pos
		else:
			var c: Vector2i = grid.nearest_walkable(grid.world_to_cell(p))
			if c.x >= 0 and c != grid.world_to_cell(p):
				p = grid.cell_to_world(c)
		var watch: Vector3 = _watch_plan[u][0] if _watch_plan.has(u) else u.facing
		if cp != null and not cp.dirs.is_empty():
			# Align soldier's watch direction cleanly over the cover edge toward the desired facing!
			var best_d: Vector3 = cp.dirs[0]
			var best_dot := -2.0
			var ref_w := watch.normalized() if watch.length_squared() > 0.01 else Vector3.RIGHT
			for cd in cp.dirs:
				var dd: float = (cd as Vector3).dot(ref_w)
				if dd > best_dot:
					best_dot = dd
					best_d = cd
			if best_dot > 0.25:
				watch = best_d
		var forced: int = how[2] if how[2] >= 0 else (-1 if _posture_by_order.has(u) else u.forced_posture)
		out[u] = {"pos": terrain.on_ground(p), "face": watch, "watch": watch, "delay": _watch_plan[u][1] if _watch_plan.has(u) else 0.2,
			"cover": cp != null, "point": cp, "at": sim_time, "pose": u.pose_there(cp, forced, threats)}
	for t in taken:
		t[0].reserved_by = t[1]
	return out


## Where a vehicle or a gun will come to stand, and which way its front will point there.
func _plan_vehicle(u, p: Vector3, threats: Array, deploying: bool) -> Dictionary:
	var g = vgrid if u.has_method("is_tank") else grid
	var c: Vector2i = g.world_to_cell(p)
	if not g.is_walkable(c):
		var free: Vector2i = g.nearest_walkable(c)
		if free.x >= 0:
			p = g.cell_to_world(free)
	var plan: Array = _watch_plan.get(u, [Vector3.ZERO, false])
	var face: Vector3 = plan[0]
	if not bool(plan[1]) and (u.has_method("is_field_gun") or deploying):
		# Nobody said which way: a gun is laid on the nearest enemy known, or on his side of the map.
		var foe := Vector3(enemy_side_x(u.team), 0.0, p.z)
		var best := 180.0
		for t in threats:
			var d := Vector2(t.x - p.x, t.z - p.z).length()
			if d < best:
				best = d
				foe = t
		face = foe - p
	face.y = 0.0
	face = face.normalized() if face.length_squared() > 0.01 else (u.hull_forward() as Vector3)
	return {"pos": terrain.on_ground(p), "face": face, "at": sim_time, "pose": {}, "vehicle": true, "drawn": bool(plan[1])}


## The selected who obey an order to go somewhere: [men, vehicles and guns]. The crew of a gun goes
## with the gun; one man picked out of it alone leaves it.
func _who_goes() -> Array:
	var men: Array = []
	var veh: Array = []
	for x in selected:
		if not is_instance_valid(x) or not x.is_active():
			continue
		if x.has_method("is_tank") or x.has_method("is_field_gun"):
			if not veh.has(x):
				veh.append(x)
			continue
		var g = x.manned_gun
		if g != null and is_instance_valid(g) and g.is_active() and (selected.has(g) or g.crew.all(func(c): return selected.has(c)) and g.crew.size() > 1):
			if not veh.has(g):
				veh.append(g)
			continue
		men.append(x)
	return [men, veh]


## The windows of a house for these men, as far from each other as they can be.
func _house_spots(b: Building, men: Array, point: Vector3) -> Array:
	var spots: Array = []
	for cp in (b.stations if not b.stations.is_empty() else cover.by_cell.values()):
		var cc: Vector2i = grid.world_to_cell(cp.pos)
		if cp.room != null or (b.contains(cp.pos) and grid.is_walkable(cc) and not grid.is_vault(cc)):
			var owner = cp.reserved_by
			if owner != null and is_instance_valid(owner) and owner.is_active() and not men.has(owner):
				continue
			spots.append(cp)
	if spots.is_empty():
		return []
	# Prioritize windows facing known threats (or the enemy side of the map) so garrisoned squads
	# immediately cover the active firing arcs instead of staring out rear windows!
	var team: int = men[0].team if not men.is_empty() else player_team
	var threats: Array = threat_positions(team)
	var threat_dir := Vector3(enemy_side_x(team) - b.centre().x, 0.0, 0.0)
	if not threats.is_empty():
		var nearest_t: Vector3 = threats[0]
		var best_td := b.centre().distance_to(nearest_t)
		for t in threats:
			var td := b.centre().distance_to(t)
			if td < best_td:
				best_td = td
				nearest_t = t
		threat_dir = nearest_t - b.centre()
	threat_dir.y = 0.0
	if threat_dir.length_squared() > 0.01:
		threat_dir = threat_dir.normalized()
	else:
		threat_dir = Vector3.RIGHT if team == 0 else Vector3.LEFT

	var picked: Array = []
	while picked.size() < mini(men.size(), spots.size()):
		var best = null
		var best_score := -INF
		for cp in spots:
			if picked.has(cp):
				continue
			var out_dir: Vector3 = cp.dirs[1] if cp.dirs.size() >= 2 else (cp.dirs[0] if not cp.dirs.is_empty() else Vector3.ZERO)
			var align: float = out_dir.dot(threat_dir) if out_dir.length_squared() > 0.01 else 0.0
			var min_sep := 4.0
			if not picked.is_empty():
				min_sep = INF
				for q in picked:
					min_sep = minf(min_sep, cp.pos.distance_to(q.pos))
			# Balance enemy-facing window priority (dominant) + natural spacing across windows
			var score: float = align * 3.8 + minf(min_sep, 3.5) * 0.55 - float(cp.pos.distance_to(point)) * 0.05
			if score > best_score:
				best_score = score
				best = cp
		if best == null:
			break
		picked.append(best)
	return picked


## The same for men sent into a house: the windows they would take.
func _house_plan(men: Array, point: Vector3) -> Dictionary:
	var b: Building = structures.house_at(point) if structures != null else null
	if b == null or not b.has_interior or b.burning or cover == null:
		return {}
	var out := {}
	var spots := _house_spots(b, men, point)
	for i in range(mini(men.size(), spots.size())):
		var cp = spots[i]
		var face: Vector3 = cp.dirs[1] if cp.dirs.size() >= 2 else (cp.dirs[0] if not cp.dirs.is_empty() else men[i].facing)
		out[men[i]] = {"pos": terrain.on_ground(cp.pos), "face": face, "watch": face, "delay": 0.2, "cover": true, "point": cp, "at": sim_time, "pose": men[i].pose_there(cp, -1, [])}
	return out


## An order to a point inside a house: the men spread to its windows and doors.
## Returns false when the point is not in a house with room inside.
func _garrison(men: Array, point: Vector3) -> bool:
	var b: Building = structures.house_at(point) if structures != null else null
	if b == null or not b.has_interior or b.burning or cover == null:
		return false
	var picked := _house_spots(b, men, point)
	if picked.is_empty():
		return false
	for u in _house_plan(men, point).keys():
		order_plan.erase(u)
	# More men than windows: the rest stand on free floor inside.
	var floor_cells: Array = []
	var r := b.footprint
	for cz in range(floori(r.position.y) + 1, ceili(r.end.y) - 1):
		for cx in range(floori(r.position.x) + 1, ceili(r.end.x) - 1):
			var c: Vector2i = grid.world_to_cell(Vector3(cx + 0.5, 0.0, cz + 0.5))
			if grid.is_walkable(c) and not grid.is_vault(c):
				var wp: Vector3 = grid.cell_to_world(c)
				if b.contains(wp) and not picked.any(func(q): return q.pos.distance_to(wp) < 1.0):
					floor_cells.append(wp)
	for cp in b.floor_spots:
		floor_cells.append(cp.pos)
	floor_cells.sort_custom(func(a, c): return a.distance_to(b.centre()) < c.distance_to(b.centre()))
	if b.shell != null and men.size() > picked.size() + floor_cells.size():
		# No room for all: the rest take cover outside, round the door.
		for s in men.slice(picked.size() + floor_cells.size()):
			s.waypoints.clear()
			s.order_move(b.doors[0][0], true, true)
		men = men.slice(0, picked.size() + floor_cells.size())
	for i in range(men.size()):
		var s = men[i]
		s.focus_target = null
		s.waypoints.clear()
		var ok := false
		if i < picked.size():
			var wcp = picked[i]
			var wface: Vector3 = wcp.dirs[1] if wcp.dirs.size() >= 2 else (wcp.dirs[0] if not wcp.dirs.is_empty() else s.facing)
			s.watch_dir = wface
			ok = s.move_to_cover(wcp, true)
		if not ok and not floor_cells.is_empty():
			var k: int = (i - picked.size()) % floor_cells.size() if b.shell != null else (i * 3) % floor_cells.size()
			ok = s.order_move(terrain.on_ground(floor_cells[k]), false, true)
		if not ok:
			s.order_move(picked[i % picked.size()].pos, false, true)
	log_event("%d men take up positions in the house" % men.size())
	return true


## Where each unit of an order goes. Returns {unit: point}.
## Uses FormationManager (LINE, WEDGE, COLUMN, STAGGERED_FILE, SKIRMISH, COVER_ARC) with
## per-soldier watch sectors and human staggered reaction delays.
var _watch_plan := {}  # man -> [the way he faces there, how long he takes to react], from formation()


func formation(men: Array, veh: Array, point: Vector3, queue: bool, line_a = null, line_b = null, order_mode: String = "") -> Dictionary:
	var out := {}
	var all: Array = men + veh
	if all.is_empty():
		return out
	var c := Vector3.ZERO
	for u in all:
		c += _order_origin(u, queue)
	c /= all.size()
	var dir := point - c
	dir.y = 0.0
	if dir.length() < 1.0:
		var y := deg_to_rad(camera_rig.yaw)
		dir = Vector3(-sin(y), 0.0, -cos(y))
	dir = dir.normalized()
	var axis := Vector3(-dir.z, 0.0, dir.x)
	var spacing := 2.9
	var center := point
	var has_drag := false
	if line_a != null and line_b != null:
		var ab: Vector3 = line_b - line_a
		ab.y = 0.0
		if ab.length() > 2.0:
			has_drag = true
			axis = ab.normalized()
			center = (line_a + line_b) * 0.5
			dir = Vector3(axis.z, 0.0, -axis.x)
			if dir.dot(center - c) < 0.0:
				dir = -dir
			spacing = clampf(ab.length() / maxf(1.0, men.size() - 1), 1.6, 10.0)
	var n := men.size()
	if n > 0:
		var sq_id: int = int(men[0].squad_id) if "squad_id" in men[0] else 0
		var on_road: bool = terrain != null and terrain.road_net != null and terrain.road_net.road_weight(center.x, center.z) > 0.28
		var fkind := FormationManager.choose_contextual(order_mode, on_road, has_drag, sq_id)
		var fslots := FormationManager.compute_slots(men, center, dir, fkind, spacing, cover, sq_id * 31 + 7)
		for s in men:
			if fslots.has(s):
				out[s] = fslots[s]["pos"]
				_watch_plan[s] = [fslots[s]["watch"], float(fslots[s]["delay"])]
			else:
				out[s] = center
	var m := veh.size()
	if m > 0:
		var sorted_veh: Array = veh.duplicate()
		sorted_veh.sort_custom(func(a, b): return _order_origin(a, queue).dot(axis) < _order_origin(b, queue).dot(axis))
		var back := 12.0 if n > 0 else 0.0
		var gap := 10.0
		var front := dir
		if has_drag and n == 0:
			if m == 1:
				# One alone: it stands where the line begins, and its front points along it.
				front = axis
				center = line_a
			else:
				gap = clampf((line_b as Vector3).distance_to(line_a) / float(m - 1), 5.5, 22.0)
		for i in range(m):
			out[sorted_veh[i]] = center - dir * back + axis * (i - (m - 1) * 0.5) * gap
			_watch_plan[sorted_veh[i]] = [front, has_drag]
	return out


## Where a unit will be when this order starts: its last queued waypoint, or where it is.
func _order_origin(u, queue: bool) -> Vector3:
	if queue and not u.waypoints.is_empty():
		return u.waypoints[u.waypoints.size() - 1]
	if queue and u.has_method("is_tank") and u.order_goal != null:
		return u.order_goal
	return u.global_position


# ---------------------------------------------------------------- grenades

func grenade_def_for(s) -> Dictionary:
	if s.get("throw_item") != null and s.throw_item != "":
		return grenade_defs.get(s.throw_item, {})
	return grenade_defs.get(s.grenade_kind(), {})


## A team throws at most one grenade every few seconds (squad discipline,
## and so a whole squad never empties its pouches at the same target).
func team_may_throw(team: int) -> bool:
	return sim_time - last_team_grenade[team] > 5.0


## Plan an arc from the thrower's hand to `to`. Returns the flight time, or -1.0 if blocked.
func plan_throw(s, to: Vector3) -> float:
	to = terrain.on_ground(to)
	var from: Vector3 = s.global_position + Vector3(0.0, 1.7, 0.0)
	var d := from.distance_to(to)
	for t in [0.75 + d * 0.035, 1.0 + d * 0.05, 1.3 + d * 0.06]:
		if Grenade.arc_clear(self, from, to, t):
			return t
	return -1.0


func spawn_grenade(s, to: Vector3, flight_time: float) -> void:
	to = terrain.on_ground(to)
	var gd := grenade_def_for(s)
	var from: Vector3 = s.global_position + Vector3(0.0, 1.7, 0.0)
	var g = Grenade.new()
	world_root.add_child(g)
	var fuse: float = float(gd.get("fuse", 4.0)) + randf_range(-0.3, 0.3)
	g.setup(self, gd, s, from, Grenade.launch_velocity(from, to, flight_time), fuse)
	live_grenades.append(g)
	last_team_grenade[s.team] = sim_time
	stats["grenades"][s.team] += 1


## Shot while winding up: the pin is already out and the grenade drops at his feet.
func drop_grenade(s) -> void:
	var gd := grenade_def_for(s)
	var from: Vector3 = s.global_position + Vector3(0.0, 1.2, 0.0)
	var g = Grenade.new()
	world_root.add_child(g)
	var v := Vector3(randf_range(-1.0, 1.0), 0.5, randf_range(-1.0, 1.0))
	g.setup(self, gd, s, from, v, float(gd.get("fuse", 4.0)) * randf_range(0.5, 0.9))
	live_grenades.append(g)
	log_event("%s drops his grenade!" % s.display_name)


func grenade_landed(g) -> void:
	var p: Vector3 = g.global_position
	var nearest := INF
	for s in soldiers:
		if s.is_active() and s.team != g.team:
			nearest = minf(nearest, s.global_position.distance_to(p))
	if autobattle and OS.get_cmdline_user_args().has("--log-grenades"):
		print("[grenade] landed %.1f m from nearest enemy" % nearest)
	for s in soldiers:
		if not s.is_active():
			continue
		var d: float = s.global_position.distance_to(p)
		if d > 9.0:
			continue
		# They notice it if they can see it land, or it is right next to them.
		if d < 3.0 or has_los(s.observer_eye(), p + Vector3(0.0, 0.2, 0.0)):
			s.notice_grenade(g)


func smoke_burst(g) -> void:
	live_grenades.erase(g)
	var p: Vector3 = terrain.on_ground(g.global_position)
	var rad: float = clampf(float(g.def.get("radius", 8.5)), 6.0, 9.5)
	var dur: float = float(g.def.get("duration", 22.0))
	deploy_smoke_screen(p, rad, dur, g.team, "SMOKE SCREEN")


## A smoke pot or grenade starts to burn here, for `duration` seconds; its smoke hangs about as long again and hides
## both sides from each other.
func deploy_smoke_screen(p: Vector3, radius: float, duration: float, _team: int, callout_txt: String = "") -> void:
	var g: Vector3 = terrain.on_ground(p)
	light_smoke(g, clampf(radius, 4.2, 5.6), duration, duration * 1.4)
	if sound != null:
		sound.foley("cloth", g + Vector3.UP, -2.0)
	if overlay != null and callout_txt != "":
		overlay.spawn_callout(g + Vector3(0.0, 2.0, 0.0), callout_txt, Color(0.86, 0.90, 0.94), 0.90, 2.2)


## radius: of the bank it makes, burn: how long it gives off smoke, hang: how long that stays in the air.
func light_smoke(g: Vector3, radius: float, burn: float, hang: float) -> void:
	var sm: Dictionary = SmokeBank.pot(g, radius, burn, hang, vfx.get_wind_vector() if vfx != null else Vector3(2.8, 0.0, 1.9), sim_time)
	smokes.append(sm)
	_smokes_at = -1.0
	if vfx != null:
		vfx.burn_smoke(sm)


func _order_smoke(pos: Vector2) -> void:
	if selected.is_empty():
		return
	var g = mouse_ground(pos)
	if g == null:
		return
	var point: Vector3 = terrain.on_ground(clamp_to_map(g))
	var best = null
	var best_d := INF
	for s in selected:
		if is_instance_valid(s) and s.has_method("can_throw_smoke") and s.can_throw_smoke():
			var d: float = s.global_position.distance_to(point)
			if d < best_d and d <= 28.0:
				best_d = d
				best = s
	if best == null:
		hud.flash(L.t("No soldier in range with a smoke grenade"))
		return
	if not best.start_smoke_throw(point):
		hud.flash(L.t("No clear throw arc for smoke"))
		return
	_show_order("grenade", point)


func explode(g) -> void:
	live_grenades.erase(g)
	var p: Vector3 = g.global_position + Vector3(0.0, 0.15, 0.0)
	var thrower = g.thrower if is_instance_valid(g.thrower) else null
	stats["blasts"][g.team] += 1
	var r := blast(p, g.def, g.team, thrower)
	stats["gkills"][g.team] += r[0]
	stats["gwounds"][g.team] += r[1]


## An explosion: fragments and blast against soldiers (walls shield them) and tanks.
## Returns [killed or downed, wounded].
func blast(p: Vector3, gd: Dictionary, team: int, source, skip_tank = null) -> Array:
	var radius := float(gd.get("radius", 9.0))
	var sup_r := float(gd.get("suppress_radius", 16.0))
	var thrower = source if source != null and is_instance_valid(source) else null
	var out := [0, 0]
	var power := float(gd.get("struct_power", float(gd.get("damage", 180.0)) * 0.9))
	if not gd.get("own_fx", false):
		fx.explosion(p, "artillery", clampf(float(gd.get("burst", pow(power / 1365.0, 0.65))), 0.36, 1.25))
		if p.y - terrain.h(p) < 0.8:
			battle_scars.burn_ground(p, clampf(power / 420.0, 0.8, 3.4))
	if not gd.get("own_audio", false):
		sound.explosion(p, radius >= 12.0)
	# Heavy HE shells, rockets & bombs physically knock down trees radially & ignite nearby wooden structures!
	if power >= 120.0 or radius >= 7.0:
		OrganicTrees.knock_down_trees(p, clampf(radius * 0.68, 3.2, 10.5), Vector3.ZERO, self)
		if structures != null and structures.has_method("ignite_near") and power >= 320.0:
			structures.ignite_near(p, clampf(radius * 0.65, 4.0, 9.5), true)
	# Walls, fences and roofs; a crater in open ground.
	structures.blast(p, power, float(gd.get("struct_radius", radius * 0.4)), float(gd.get("fire", 0.04)))
	if p.y - terrain.h(p) < 0.8:
		structures.crater(p, power)
	for t in tanks:
		if t != skip_tank:
			t.blast_hit(p, gd, thrower)
	for fg in field_guns:
		if is_instance_valid(fg) and fg.is_alive():
			fg.take_blast(p, float(gd.get("damage", 180.0)), radius, team)
	for s in soldiers.duplicate():
		if not s.is_active() and not s.is_down():
			continue
		var d: float = s.global_position.distance_to(p)
		if d > sup_r:
			continue
		if d < radius:
			s.model.spatter(0.22 * (1.0 - d / radius), 0.28 * (1.0 - d / radius))
		# Walls stop blast and fragments: count how much of the body is exposed.
		var exposed := 0.0
		for q in [s.head_position(), s.aim_point(), s.global_position + Vector3(0.0, 0.2, 0.0)]:
			if has_los_solid(p, q):
				exposed += 1.0 / 3.0
		if not foxholes.holes.is_empty():
			var in_hole = foxholes.at(s.global_position)
			if in_hole != null and in_hole == foxholes.at(p):
				exposed = 1.0  # it went off in there with him
		var sup := 95.0 * (1.0 - d / sup_r)
		s.add_suppression(sup * (0.5 + 0.5 * exposed), p)
		if exposed <= 0.0 or d > radius:
			continue
		var dmg := float(gd.get("damage", 180.0)) * pow(1.0 - d / radius, float(gd.get("falloff", 2.0))) * exposed
		if s.posture == Soldier.Posture.PRONE and d > 1.5:
			dmg *= 0.45  # fragments fly up and out; lying flat is the drill
		s.take_blast(dmg, d / radius, p, thrower)
		if s.is_dead() or s.is_down():
			out[0] += 1
		else:
			out[1] += 1
		if thrower != null and s.team != team:
			report_heard(s.team, thrower)
	return out


# ---------------------------------------------------------------- tanks

func on_tank_fired(t, muzzle: Vector3, dir: Vector3) -> void:
	stats["tank_shots"][t.team] += 1
	var cal: float = float(t.def.get("gun", {}).get("caliber", 45.0))
	var m_anc: Node3D = t.model.muzzle_socket if (t.model != null and t.model.muzzle_socket != null and is_instance_valid(t.model.muzzle_socket)) else null
	fx.muzzle_blast(muzzle, dir, clampf(pow(cal / 75.0, 0.7), 0.35, 1.25), m_anc)
	sound.cannon(cal, muzzle)
	if camera_rig != null:
		var is_driven: bool = driver != null and driver.active() and driver.tank == t
		var shake_amt := clampf(cal / 180.0, 0.14, 0.42) * (1.55 if is_driven else 0.75)
		camera_rig.add_trauma(shake_amt, muzzle)
	if minimap != null and (t.team == player_team or spectator or is_visible_to(player_team, t)):
		minimap.ping(muzzle, Color(1.0, 0.80, 0.35, 0.92), 0.65)
	# The flash and the bang give the tank away to everyone nearby.
	for s in active_soldiers(1 - t.team):
		if s.global_position.distance_to(muzzle) < 300.0:
			report_heard(s.team, t)
			break
	for s in soldiers:
		if s.is_active() and s.global_position.distance_to(muzzle) < 8.0:
			s.add_suppression(25.0, muzzle)


func on_shell_result(shell, t, res: Dictionary, _p: Vector3) -> void:
	var team: int = shell.team
	if t.team == team:
		return
	stats["tank_hits"][team] += 1
	match res["result"]:
		"pen":
			stats["pens"][team] += 1
			if minimap != null and (t.team == player_team or spectator or is_visible_to(player_team, t)):
				minimap.ping(_p, Color(1.0, 0.36, 0.18, 0.95), 0.95)
		"ricochet":
			stats["ricochets"][team] += 1
			if minimap != null and (t.team == player_team or spectator or is_visible_to(player_team, t)):
				minimap.ping(_p, Color(1.0, 0.92, 0.55, 0.90), 0.55)
		"nonpen":
			stats["nonpens"][team] += 1
	if is_instance_valid(shell.shooter):
		report_heard(t.team, shell.shooter)


## The hit line in the log, written before the damage it causes.
func log_tank_hit(shell, t, res: Dictionary) -> void:
	var word := {"pen": "PENETRATES", "ricochet": "ricochets", "nonpen": "does not penetrate"}
	var who: String = shell.shooter.display_name if is_instance_valid(shell.shooter) else "?"
	var what := "%s round" % shell.round_kind
	if res["result"] == "ricochet":
		log_event("%s hits %s (%s): %s at %.0f deg - %s" % [who, t.display_name, what, res["facet"], res["angle"], word["ricochet"]])
	else:
		log_event("%s hits %s (%s): %s, %.0f mm effective at %.0f deg vs %.0f mm pen - %s" % [
			who, t.display_name, what, res["facet"], res["eff"], res["angle"], res["pen"], word.get(res["result"], res["result"])])


func on_tank_lost(t, by) -> void:
	stats["tanks_lost"][t.team] += 1
	if minimap != null:
		minimap.ping(t.global_position, Color(1.0, 0.22, 0.16, 1.0), 1.45)
	if capture != null:
		capture.on_loss(t.team, true)
	if by != null and is_instance_valid(by) and by.team != t.team:
		by.on_kill()
		if not by.has_method("is_tank"):
			stats["tanks_killed_by_inf"][by.team] += 1
	selected.erase(t)
	t.selected = false
	for o in active_soldiers(t.team):
		if o.global_position.distance_to(t.global_position) < 40.0:
			o.morale -= 8.0
	for o in active_soldiers(1 - t.team):
		if o.global_position.distance_to(t.global_position) < 60.0:
			o.morale = minf(100.0, o.morale + 10.0)
	_make_wreck_cover.call_deferred(t)


## A man who is in a tank now: off the field as a soldier, without being a loss.
func absorb_soldier(s) -> void:
	selected.erase(s)
	soldiers.erase(s)
	for k in 2:
		last_known[k].erase(s)
		visible_to[k].erase(s)
		_sighted[k].erase(s)
	s.queue_free()


## Its crew, or others, have climbed back into a tank that was given up.
func on_tank_retaken(t) -> void:
	stats["tanks_lost"][t.team] = maxi(0, int(stats["tanks_lost"][t.team]) - 1)
	var areas := open_wreck_ground([t])
	t.remove_meta("wreck")
	for a in areas:
		cover.rebuild_area(_space, grid, terrain, a[0], a[1])
	log_event("%s is manned again" % t.display_name)
	if t.team == player_team and hud != null:
		hud.flash("%s MANNED AGAIN" % t.short_name)


## Dev Mode takes wrecks off the field: their ground opens again. Returns [centre, radius] areas
## whose cover has to be rebuilt once the bodies are gone.
func open_wreck_ground(units: Array) -> Array:
	var areas: Array = []
	for t in units:
		if is_instance_valid(t) and t.has_meta("wreck"):
			var w: Array = t.get_meta("wreck")
			grid.unblock_box(w[0], w[1])
			vgrid.unblock_box(w[0], w[1] + Vector3(2.0, 0.0, 2.0))
			areas.append([w[0], w[2]])
			if t.has_meta("wreck_fx"):
				grid.unblock_box(t.get_meta("wreck_fx")[0], t.get_meta("wreck_fx")[1])
	return areas


## A knocked-out tank becomes a solid obstacle and a source of cover.
func _make_wreck_cover(t) -> void:
	if not is_instance_valid(t) or t.is_queued_for_deletion():
		return
	var footprint := _wreck_footprint(t)
	var centre: Vector3 = footprint[0]
	var size: Vector3 = footprint[1]
	var radius := maxf(t.def["length"], t.def["width"]) * WorldMetrics.VEHICLE_SCALE + 3.0
	grid.block_box(centre, size)
	vgrid.block_box(centre, size + Vector3(2.0, 0.0, 2.0))
	t.set_meta("wreck", [centre, size, radius])
	cover.rebuild_area(_space, grid, terrain, centre, radius)


func _wreck_footprint(t) -> Array[Vector3]:
	var L: float = t.def["length"] * WorldMetrics.VEHICLE_SCALE
	var W: float = t.def["width"] * WorldMetrics.VEHICLE_SCALE
	var corners: Array = []
	for cx in [-W * 0.45, W * 0.45]:
		for cz in [-L * 0.45, L * 0.45]:
			corners.append(t.global_transform * Vector3(cx, 0.0, cz))
	var lo := Vector3(INF, 0, INF)
	var hi := Vector3(-INF, 0, -INF)
	for c in corners:
		lo = Vector3(minf(lo.x, c.x), 0, minf(lo.z, c.z))
		hi = Vector3(maxf(hi.x, c.x), 0, maxf(hi.z, c.z))
	var size := hi - lo
	# Footprint of a rotated hull is wider than the hull: shrink a little.
	var centre := (lo + hi) * 0.5
	size = Vector3(maxf(W * 0.9, size.x * 0.8), 1.0, maxf(W * 0.9, size.z * 0.8))
	return [centre, size]


func spawn_crewman(t, c: Dictionary, pos: Vector3, wait := 0.0, side := 1.0) -> void:
	var f: Dictionary = factions[FACTION_IDS[t.team]]
	var wname: String = f.get("crew_weapon", "p08")
	var clothes := Wardrobe.vehicle(t.def)
	var slot := {"role": "crew", "weapon": wname, "arm": clothes[1], "wrap": clothes[0] == "wrap"}
	if clothes[0] == "tunic":
		slot["dress"] = "rifleman"
	elif t.team == 1 and String(c.get("station", "")) == "commander" and randf() < 0.4:
		slot["dress"] = "officer"
	var s = Soldier.new()
	s.name = "%s_crew_%d" % [FACTION_IDS[t.team], soldiers.size()]
	s.squad_id = -1
	s.cmdr = t.cmdr
	units_root.add_child(s)
	var p := pos
	# The wreck is registered after the last crewman exits. Reserve it now.
	var footprint := _wreck_footprint(t)
	var reserved := {}
	for occupied in grid.box_cells(footprint[0], footprint[1]):
		reserved[occupied] = true
	for other in soldiers:
		if other.is_alive() and other.role == "crew":
			reserved[grid.world_to_cell(other.global_position)] = true
	var cell: Vector2i = grid.nearest_walkable(grid.world_to_cell(p), reserved)
	if cell.x >= 0:
		p = grid.cell_to_world(cell)
	p.y = terrain.h(p)
	s.setup(self, t.team, 0, f, slot, weapons[wname], c["name"], p)
	s.health = maxf(5.0, float(c["health"]))
	if s.health < 60.0:
		s.wounded = true
	s.base_morale = 15.0
	s.morale = 15.0
	if not t.on_fire and t.gun_state < 2 and t.state == "abandoned":
		s.base_morale = 50.0  # it still stands there: once he has got over the fright he goes back to it
		s.morale = 22.0
		s.own_tank = t
	soldiers.append(s)
	if t.on_fire:
		s.model.set_burning(randf_range(0.4, 0.8))  # scorched by the fire he climbed out of
		if randf() < 0.4:
			vfx.man_alight(s, randf_range(3.0, 6.0))
	if s.health < 25.0:
		s._go_down(null)
	else:
		# Up through the hatch, over the side and down; then he runs.
		s.state = Soldier.State.PANIC
		t.ride.crew_out(s, String(c["seat"]), side, wait)
		s._flee()


func shell_near_miss(p: Vector3, team: int) -> void:
	for s in soldiers:
		if s.team != team and s.is_active() and s.global_position.distance_to(p) < 5.0:
			s.add_suppression(30.0, p)


## An AT item (bundle charge or Molotov) thrown at a tank's deck: no ground snap.
func spawn_at_item(s, item: String, to: Vector3, flight_time: float) -> void:
	var gd: Dictionary = grenade_defs.get(item, {})
	var from: Vector3 = s.global_position + Vector3(0.0, 1.7, 0.0)
	var g = Grenade.new()
	world_root.add_child(g)
	var fuse: float = float(gd.get("fuse", 4.0)) + randf_range(-0.3, 0.3)
	g.setup(self, gd, s, from, Grenade.launch_velocity(from, to, flight_time), fuse)
	if gd.get("kind", "") != "molotov":
		live_grenades.append(g)
	stats["at_throws"][s.team] += 1


func molotov_burst(g, collider, p: Vector3) -> void:
	var gd: Dictionary = g.def
	var life := float(gd.get("burn_time", 10.0))
	sound.impact("hard", p, 2.0)  # the bottle breaks
	var thrower = g.thrower if is_instance_valid(g.thrower) else null
	var hit_tank = collider if collider != null and collider.has_method("molotov_hit") else null
	if hit_tank == null:
		for t in tanks:
			var lp: Vector3 = t.global_transform.affine_inverse() * p
			if absf(lp.x) < float(t.def["width"]) * 0.5 * WorldMetrics.VEHICLE_SCALE + 0.6 and absf(lp.z) < float(t.def["length"]) * 0.5 * WorldMetrics.VEHICLE_SCALE + 0.6 and lp.y < float(t.def["hull_height"]) * WorldMetrics.VEHICLE_SCALE + 1.0:
				hit_tank = t
	if hit_tank != null:
		hit_tank.molotov_hit(p, thrower)
	var gp: Vector3 = terrain.on_ground(p)
	# Thatch and hay catch at once; a burning house is no place to stay.
	structures.blast(p, 1.0, 3.0, 0.9)
	fx.fire_patch(gp if hit_tank == null else p, life)
	fire_zones.append({"pos": gp, "r": float(gd.get("radius", 2.5)), "until": sim_time + life, "team": g.team})


func _update_fire_zones(delta: float) -> void:
	var keep: Array = []
	for z in fire_zones:
		if sim_time > float(z["until"]):
			continue
		keep.append(z)
		for s in soldiers:
			if not (s.is_active() or s.is_down()):
				continue
			var d: float = s.global_position.distance_to(z["pos"])
			if d > float(z["r"]):
				continue
			s.take_blast(30.0 * delta, 1.0, z["pos"], null)
			s.add_suppression(40.0 * delta, z["pos"])
			if s.is_active() and not s.is_moving():
				var away: Vector3 = s.global_position - z["pos"]
				away.y = 0.0
				if away.length() < 0.1:
					away = Vector3(1, 0, 0)
				s.order_move(clamp_to_map(s.global_position + away.normalized() * (float(z["r"]) + 2.5)), false, false)
	fire_zones = keep


# ---------------------------------------------------------------- armour test range

## --test-armor: every gun against every tank, at 100/300/500 m, into the front,
## side and rear (target turned so the shot comes in 0 and 30 degrees off the axis).
## Real shells are fired through the full pipeline; the target is repaired between shots.
func _armor_test() -> void:
	print("==== ARMOUR TEST ====")
	var pairs := [["pz38t", "t26"], ["pz38t", "bt7"], ["t26", "pz38t"], ["bt7", "pz38t"]]
	var f0: Dictionary = factions["germany"]
	var f1: Dictionary = factions["soviet"]
	for pr in pairs:
		var sd: Dictionary = vehicle_defs[pr[0]]
		var td: Dictionary = vehicle_defs[pr[1]]
		var steam := 0 if pr[0] == "pz38t" else 1
		for rng in [100.0, 300.0, 500.0]:
			for face in ["front", "side", "rear"]:
				for off in [0.0, 30.0]:
					var counts := {"pen": 0, "nonpen": 0, "ricochet": 0, "miss": 0, "crew_dead": 0, "knocked_out": 0, "track": 0}
					var n := 12
					for i in range(n):
						var r := await _armor_shot(sd, td, steam, f0 if steam == 0 else f1, f1 if steam == 0 else f0, rng, face, off)
						counts[r["result"]] = counts.get(r["result"], 0) + 1
						counts["crew_dead"] += r.get("crew_dead", 0)
						if r.get("ko", false):
							counts["knocked_out"] += 1
						if r.get("track", false):
							counts["track"] += 1
					print("%-7s -> %-7s %4d m %-5s +%2d deg | pen %2d  nonpen %2d  rico %2d  miss %2d | crew killed %2d  KO %2d  track %2d  (of %d)" % [
						pr[0], pr[1], int(rng), face, int(off), counts["pen"], counts["nonpen"], counts["ricochet"], counts.get("lost", 0) + counts.get("ground", 0) + counts.get("miss", 0),
						counts["crew_dead"], counts["knocked_out"], counts["track"], n])
	print("==== END ARMOUR TEST ====")
	get_tree().quit()


func _armor_shot(sd: Dictionary, td: Dictionary, steam: int, fs: Dictionary, ft: Dictionary, rng: float, face: String, off: float) -> Dictionary:
	var shooter = Tank.new()
	units_root.add_child(shooter)
	shooter.setup(self, steam, sd.get("model", ""), sd, fs, 1, Vector3(-125.0, 0.0, 40.0), ["a", "b", "c", "d"])
	shooter.test_dummy = true
	var target = Tank.new()
	units_root.add_child(target)
	var tpos := Vector3(-75.0, 0.0, 40.0)  # 50 m; the shell is told it has already flown the rest
	target.setup(self, 1 - steam, td.get("model", ""), td, ft, 2, tpos, ["a", "b", "c", "d"])
	target.test_dummy = true
	# Flat test ground: fake it by aligning both to their own spots (terrain may roll a little).
	var base := 0.0
	match face:
		"front":
			base = PI * 0.5  # facing west, toward the shooter
		"side":
			base = PI
		"rear":
			base = -PI * 0.5
	target.heading = base + deg_to_rad(off)
	shooter.heading = -PI * 0.5  # facing east
	# Flat, level test range.
	target.global_transform = Transform3D(Basis(Vector3.UP, target.heading), Vector3(tpos.x, 1.0, tpos.z))
	shooter.global_transform = Transform3D(Basis(Vector3.UP, shooter.heading), Vector3(-125.0, 1.0, 40.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var box := [{"result": "miss"}, false]
	var muzzle: Vector3 = shooter.global_transform * (Vector3(0.0, float(sd["turret"]["pos"][1]) + 0.35, -float(sd["muzzle"])) * WorldMetrics.VEHICLE_SCALE)
	# Aim at the middle of the face being tested (a real gunner aims centre of mass;
	# here we want the plate itself).
	var lz := randf_range(-0.6, 0.6)
	if face == "front":
		lz = -float(td["length"]) * 0.42
	elif face == "rear":
		lz = float(td["length"]) * 0.42
	var aim: Vector3 = target.global_transform * (Vector3(0.0, (float(td["track_top"]) + float(td["hull_height"])) * 0.5 + randf_range(-0.15, 0.25), lz) * WorldMetrics.VEHICLE_SCALE)
	var am: Dictionary = sd["gun"]["ammo"]["AP"]
	var t := muzzle.distance_to(aim) / float(am["velocity"])
	aim.y += 0.5 * 9.8 * t * t
	var sh = Shell.new()
	world_root.add_child(sh)
	sh.setup(self, shooter, muzzle, (aim - muzzle).normalized() * float(am["velocity"]), "AP", am, float(sd["gun"]["caliber"]))
	sh.travelled = rng - muzzle.distance_to(aim)
	sh.mask = MASK_VEHICLE  # the test is about armour, not about a bump in the field
	sh.on_result = func(r):
		box[0] = r
		box[1] = true
	for i in range(120):
		await get_tree().physics_frame
		if box[1]:
			break
	await get_tree().physics_frame
	var dead := 0
	for c in target.crew:
		if not c["alive"]:
			dead += 1
	var out: Dictionary = box[0].duplicate()
	if OS.get_cmdline_user_args().has("--debug-armor"):
		print("[dbg] ", box[0], " muzzle ", muzzle, " aim ", aim, " tgt ", target.global_position, " shooter ", shooter.global_position)
	out["crew_dead"] = dead
	out["ko"] = target.state != "active" or not target.can_fire() or not target.can_move()
	out["track"] = target.track_broken[0] or target.track_broken[1]
	if is_instance_valid(sh):
		sh.queue_free()
	shooter.queue_free()
	target.queue_free()
	await get_tree().physics_frame
	return out


func _order_grenade(pos: Vector2) -> void:
	if selected.is_empty():
		return
	var g = mouse_ground(pos)
	if g == null:
		return
	var point: Vector3 = terrain.on_ground(clamp_to_map(g))
	# A mortar among the selected: G is a fire mission on that point, not a grenade.
	var mortars: Array = []
	for s in selected:
		if is_instance_valid(s) and s.has_method("is_mortar") and s.is_mortar() and s.is_active():
			mortars.append(s)
	if not mortars.is_empty():
		for m in mortars:
			var why: String = m.order_mortar(point)
			if why == "":
				log_event("%s: fire mission, %d rounds" % [m.display_name, m.mortar_rounds_left])
			else:
				log_event("%s: %s" % [m.display_name, why])
		return
	var why := grenade_problem(point)
	if why == "" and not grenadier(point).start_throw(point, true):
		why = "He has no clear throw from there"
	if why != "":
		hud.flash(L.t(why))
		return
	_show_order("grenade", point)


## Who would throw a grenade there: the nearest of the selected who can reach it.
func grenadier(point: Vector3):
	var best = null
	var best_d := INF
	for s in selected:
		if not is_instance_valid(s) or not s.has_method("can_throw_now") or not s.can_throw_now() or s.is_mortar():
			continue
		var d: float = s.global_position.distance_to(point)
		if d < best_d and d <= float(grenade_def_for(s).get("max_throw", 25.0)):
			best = s
			best_d = d
	return best


## Why nobody can throw a grenade there; "" when somebody can.
func grenade_problem(point: Vector3) -> String:
	if selected.any(func(s): return is_instance_valid(s) and s.has_method("is_mortar") and s.is_mortar()) or grenadier(point) != null:
		return ""
	if selected.any(func(s): return is_instance_valid(s) and s.has_method("can_throw_now") and s.can_throw_now()):
		return "Too far to throw"
	return "No one selected can throw a grenade now"


func _seed_scars_showcase() -> void:
	if battle_scars == null:
		return
	var cx := -128.0
	var cz := -48.0
	# Parallel vehicle track lines crossing the sunlit grassy field
	for i in range(65):
		var t := float(i) / 64.0
		var p1 := Vector3(cx + lerpf(-22.0, 24.0, t), 0.0, cz + lerpf(-16.0, 14.0, t))
		battle_scars.stamp_track(p1, Vector3(46.0, 0.0, 30.0).normalized(), 1.05, 0.88)
		var p2 := Vector3(cx + lerpf(-20.0, 22.0, t), 0.0, cz + lerpf(15.0, -13.0, t))
		battle_scars.stamp_track(p2, Vector3(42.0, 0.0, -28.0).normalized(), 1.05, 0.80)
	# Irregular craters of varying calibers (including craters interrupting the vehicle tracks!)
	battle_scars.stamp_crater(Vector3(cx - 10.0, 0.0, cz - 8.5), "artillery", 3.4)
	battle_scars.stamp_crater(Vector3(cx + 0.5, 0.0, cz + 0.5), "artillery", 3.6)
	battle_scars.stamp_crater(Vector3(cx + 10.5, 0.0, cz - 5.5), "tank_he", 2.9)
	battle_scars.stamp_crater(Vector3(cx - 11.5, 0.0, cz + 8.5), "mortar", 2.6)
	battle_scars.stamp_crater(Vector3(cx + 9.0, 0.0, cz + 9.5), "artillery", 3.2)
	battle_scars.stamp_crater(Vector3(cx + 3.0, 0.0, cz - 10.5), "mortar", 2.2)
	# Blood pools & aligned casualties on flat ground and inside a crater
	var pts := [Vector3(cx - 1.5, 0.0, cz - 4.2), Vector3(cx + 5.5, 0.0, cz - 1.2), Vector3(cx + 10.5, 0.0, cz - 5.5), Vector3(cx - 7.5, 0.0, cz + 4.5)]
	for bp in pts:
		battle_scars.stamp_blood(bp, 0.80)
	for i in range(mini(4, soldiers.size())):
		var s = soldiers[i]
		s.global_position = Vector3(pts[i].x, terrain.height_at(pts[i].x, pts[i].z), pts[i].z)
		s._die(null)
