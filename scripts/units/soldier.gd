extends CharacterBody3D

const SoldierModel = preload("res://scripts/units/soldier_model.gd")
const WeaponMesh = preload("res://scripts/units/weapon_mesh.gd")
const Shell = preload("res://scripts/combat/shell.gd")
## One soldier: movement, posture, cover use, suppression, morale and firing.
## Bullets are physical rays, so cover protects because it really blocks them.

enum Posture { STAND, CROUCH, PRONE }
enum State { IDLE, MOVING, IN_COVER, RETREATING, PANIC, DEAD, FLED, DOWN, SURRENDERED }
enum Roe { FREE, RETURN, HOLD }

const MASK_UNITS := 2
# A hit that takes the last of his health kills outright this often; otherwise he goes down wounded.
const FATAL_TORSO := 0.65
const FATAL_LIMB := 0.12
const FATAL_BLAST := 0.55
const POSTURE_HEIGHT := [1.26, 0.85, 0.36]
const POSTURE_SPEED := [SoldierMoveConfig.SPEED_JOG, SoldierMoveConfig.SPEED_CROUCH, SoldierMoveConfig.SPEED_PRONE]
const KNEEL_UP := 1.0  # kneeling with a straight back
const POSTURE_ACCURACY := [1.0, 0.8, 0.6]
const PINNED_AT := 65.0

var battle
var team := 0
const FAR := 100.0  # metres from the camera beyond which a step may be skipped (see _physics_process)
var _saved := 0.0
var _step_dt := 0.0
var _officer_look := 0.0
var _officer_by := false
## Which commander of the side leads it (Skirmish); 0 is the player on his side.
var cmdr := 0
var squad_index := 0
var squad_id := 0
var faction: Dictionary = {}
var display_name := ""
var role := "rifleman"
var weapon: Dictionary = {}
var experience := 0.5
var training := ""
var training_rate := 1.0
var health := 100.0
var wounded := false
var morale := 80.0
var base_morale := 80.0
var suppression := 0.0
var last_suppressed_time := -100.0
var last_hit_time := -100.0
var _open: Array = []  # known enemies his cover does nothing against, see _open_to
var _flat_until := -1.0  # nowhere better to go: lying flat
var last_fired_time := -100.0
## What he wears and carries; the counters below only read it.
var inv := Inventory.new()
var ammo_mag: int:
	get:
		return inv.worn["primary"].rounds if inv.worn.has("primary") else 0
	set(v):
		if inv.worn.has("primary"):
			inv.worn["primary"].rounds = maxi(v, 0)
var _feed := ""  # the ItemDb id of what goes into his weapon
var ammo_reserve: int:
	get:
		return inv.count(_feed) if _feed != "" else 0
	set(v):
		if _feed != "":
			inv.set_count(_feed, maxi(v, 0))
var posture: int = Posture.STAND
var forced_posture := -1
var state: int = State.IDLE
var hold_position := false
var roe: int = Roe.FREE  # 0=FIRE FREE, 1=RETURN FIRE, 2=HOLD FIRE
var player_order_lock_until := -100.0  # firm obedience: suppress autonomous relocation after player orders
var manual_loot_target = null  # 1-click contextual resupply/loot target body
var eng_job: Dictionary = {}   # active engineering task: {kind, pos, tank, work_left, spark_t}
var riding_vehicle = null      # vehicle currently transporting this soldier (truck / halftrack / tank desant)
var board_target = null        # friendly vehicle this soldier is running to board
var gun_walk := false          # the order comes from the gun he belongs to (FieldGun._walk)
var gun_pace := 0.0            # how fast he walks beside it
var _arm := ""                 # arm of service, for the colours on his uniform
var _dress := ""               # looks like this job, whatever his role
var manned_gun = null          # emplaced FieldGun this soldier is currently crewing
var crew_gun_target = null     # unmanned/under-crewed FieldGun this soldier is running to crew
var selected := false
var seen := true
var kills := 0
var manual := false
var manual_move_dir := Vector3.ZERO
var manual_sight := false  # weapon at the shoulder, on purpose
var _manual_twist := 0.0   # how far his shoulders are turned from his hips
var _manual_back := false  # goes backwards, front to the enemy
var _manual_way := Vector3.FORWARD  # the line he moves along
const SIDE_STEP := 0.96     # radians between hips and aim when he side-steps
var manual_sprint := false
var manual_aim_point := Vector3.ZERO
var manual_facing := Vector3(1, 0, 0)
var home_x := 0.0
var withdrawing := false

var path := PackedVector3Array()
var path_index := 0
var take_cover_on_arrival := false
## Player's queued move points (Shift + right click).
var waypoints: Array = []
var cover_point = null
var cover_debug := {}  # why he picked his last cover (filled only in Dev Mode)
var pending_cover = null
var auto_cover_cooldown := 0.0
var target = null
var focus_target = null
var suppress_pos = null
var burst_left := 1
var fire_cooldown := 0.0
var reload_timer := 0.0
var aim_timer := 0.0
var think_timer := 0.0
var lean := Vector3.ZERO
var lean_timer := 0.0
var peek_stand := false
## Shooting from cover: hidden, up just as far as needed, one aimed shot or burst, down again.
const PEEK_RISE_S := 0.55
const PEEK_MAX_S := 4.0
const PEEK_AFTER_S := 0.5    # sees where the shot went before he goes down
const PEEK_AFTER_FIRE_S := 0.2  # the same with bullets coming in
const LEAN_SPEED := 1.6      # m/s stepping out round a corner
const LEAN_BODY := 0.7       # the part of him that can be hit: the rest of him is still behind the edge
const LEAN_BACK := 2.4       # and jumping back behind it
const MUZZLE_DROP := 0.25  # the muzzle sits this far below the top of his head
var _peek_t := 0.0         # since he started to come up or out
var _peek_shots := 0
var _lean_v := 0.0
var _prone_aim_yaw := 0.0     # upper-body horizontal aim offset while lying prone (legs stay anchored!)
var _prone_slope_basis := Basis.IDENTITY
var _flinch_t := 0.0          # brief reflexive duck when rounds snap close to cover
var _smoke_cd := 0.0          # tactical hand-smoke cooldown
var _body_h_v := 0.0
var _alert_until := -10.0  # weapon at the ready until then
var _wall_pull := 0.0
var _engaged_until := -10.0  # weapon ready at the corner until then
var peek_rest := 0.0       # stays hidden this long before the next look
var _body_h := 1.26        # how tall he is right now; follows the posture smoothly
var _lean_goal := Vector3.ZERO
var _peek_h := 1.26
var _peek_choice_h := 1.26
var _cover_top := 0.0      # height of what he hides behind, towards the threat (0 = nothing)
var _top_key := []
var _aim_high := false     # only the target's head shows over his cover
var _blind_since := 0.0    # in cover without a shot since then
var _lean_choice := Vector3.ZERO
var _stand_choice := false
var facing := Vector3(0, 0, -1)
var scavenged := false
var scavenge_from = null
# Grenades
var grenades: int:
	get:
		return inv.count("m24") + inv.count("rgd33")
	set(v):
		while grenades > maxi(v, 0):
			inv.take(grenade_kind())
var throw_cooldown := 0.0
var throw_windup := 0.0
var throw_target := Vector3.ZERO
var grenade_threat = null
var grenade_react := 0.0
var diving := false
var prone_timer := 0.0
var dazed_timer := 0.0
# Wounds: a soldier who would die from a body hit goes down instead, bleeds,
# and can be dragged to cover and patched up by a comrade.
var max_health := 100.0
var times_downed := 0
var bleed_left := 0.0
var medic_call_timer := 0.0
var rescuer = null
var rescuing = null
var rescue_phase := ""
var treat_left := 0.0
var rescue_kind := "down"  # "down": drag and save a downed man; "patch": bandage a walking wounded
# Sniper
var at_item: String:  # anti-tank: "bundle_de", "bundle_su" or "molotov"
	get:
		for k in ["bundle_de", "bundle_su", "molotov"]:
			if inv.count(k) > 0:
				return k
		return ""
var at_count: int:
	get:
		return inv.count(at_item) if at_item != "" else 0
	set(v):
		var k := at_item
		if k != "":
			inv.set_count(k, maxi(v, 0))
var throw_item := ""
var smoke_grenades := 1
var at_target = null
var hunt_crawl := false
var tank_hunt = null
var hunt_timer := 0.0
var hunt_refused := {}
var shots_since_move := 0
var relocate_timer := 0.0

# What he is doing besides moving and shooting (soldier_acts.gd), and for how long.
const BUSY := ["hit_chest", "hit_leg", "hit_arm", "exhausted", "throw_stand", "throw_cover", "throw_prone", "throw_back",
	"place_charge", "kick_door", "boost", "hatch_out", "helmet_bait", "tie_arm_l", "tie_arm_r", "tie_leg_l", "tie_leg_r", "get_up"]
const SEATED := ["sit_cover", "smoke_sit", "clean_rifle", "tie_arm_l", "tie_arm_r", "tie_leg_l", "tie_leg_r"]
const TIE_S := 7.8          # to sit down and put a tourniquet on his own arm or leg
const TIED_AT := 0.62       # of the tying: from here on the knot holds, even if he has to run
const ON_THE_MOVE := ["slide_cover", "dive_cover", "drop_in", "climb_high"]
const RESTING := ["sit_cover", "smoke_sit", "clean_rifle", "cold_hands", "cold_shiver", "drink", "talk_a", "talk_b", "binoculars"]
var act := ""
var open_wounds: Array = []  # hit there and nothing round it yet
var bandaged := false
var _treat_len := 1.0
# Digging in (see Foxholes)
var digging := false       # he has a hole to dig, though he may have stopped to fight
var hole = null            # Foxholes.Hole
var dig_there := false     # dig when he gets where he was sent
var dig_tired := -1.0      # until then the squad leader does not ask him again
var dig_watch := 0.0       # how long he has kept watch while the others dug
var _pit = null            # the foxhole he is in, dug by whom it may
# At the flagpole (see Capture)
var flag_job = null        # Capture.Flag he was sent to raise (or lower)
var flag_slot := 0         # which side of the rope
var hauling := false       # it is in his hands
var _flag_wait := 0.0
var _spading := false      # the spade is in his hands
var _dig_t := 0.0
var act_t := 0.0
var ride_p := {}  # set by VehicleRide while he gets in, sits in a vehicle or gets out: what his body does
var ride_tilt := Basis.IDENTITY
var leaving = null  # the vehicle he is climbing out of
var act_secs := 0.0  # 0 = until something else happens
var halt_until := -1.0
## Hand to hand with somebody (Melee), or on his way to it.
var melee: Melee = null
## The tank he had to leave and may go back to.
var own_tank = null
var charging = null
var frozen_until := -1.0   # too frightened to do anything at all
var _calm_until := 0.0
var _fell := false         # lies where he tripped, not in cover
var _slam_t := 0.0         # his back has just hit the wall
var _charge_end := 0.0
## An enemy turned up right in front of him: for a moment he does nothing at all.
var shocked_until := -1.0
var _near_at := -100.0
## He met an enemy on the way and stands to fight. His route is kept and he goes on by himself afterwards.
var halted := false
var _halt_since := 0.0
var _met_at := -100.0
## Until then only an enemy right in front of him stops him again.
var _go_free := -1.0
## Where he was going when he had to run for a nearer cover: [place, take cover there].
var _resume = null
const MEET := 70.0
const MEET_CLOSE := 25.0
var _boosted := false
var rest_timer := 15.0
var stamina := 1.0
# Looking from cover: hidden he sees nothing past it, with his head up he does, and can be hit there.
var look_t := 0.0
var look_len := 1.0
var look_rest := 1.0
var look_quick := false
var _look_side := Vector3.ZERO  # high cover: the side he can put his head round
var _blind_left := 0
var _blind_at := Vector3.ZERO
var _surrender_t := 0.0
var _dazed_len := 1.0
var _moan_in := 5.0
var _throw_low := false
var carrying := false  # the wounded man goes over his shoulders instead of along the ground
var _in_house = null
var _last_ground := []
var _charge_until := -1.0
var _hugging := false

var speech_label: Label3D
var speech_timer := 0.0
var _last_pos := Vector3.ZERO
var _move_speed := 0.0
var _gait: Array = []       # the steps of this moment, see _gait_step
var _gait_phase := 0.0
var _last_gait_time := -10.0
var _pivoting := false     # turning on the spot before he sets off
var _turn_v := 0.0         # rad/s
var _once := ""            # a captured stop or about-turn under way: stop, stop_m, turn, turn_m
var _once_u := 0.0         # how far through it he is, 0..1
var _once_k := 1.0         # its steps, stretched so that the last one ends on the spot
var _once_from := Vector3.ZERO  # where he faced before the turn
var _once_ang := 0.0       # how far round he has to turn
var _body_turn := 0.0      # the way round it is turning
var _body_yaw := INF       # which way the drawn body points: follows facing at a human pace
var _cur_vel_speed := 0.0
var watch_dir := Vector3.ZERO
var _moved_at := 0.0
var _reaction_delay := 0.0
var _speed_jitter := 1.0
var move_mode := "jog"   # "tactical" | "jog" | "sprint" | "assault"
var _bounding := false   # assault: his turn to stop and fire while the others run
var throw_windup_total := 1.0
var _drag_dir := Vector3.ZERO
var _drag_prev := Vector3.ZERO
var col: CollisionShape3D
var capsule: CapsuleShape3D
var pivot: Node3D
var model
var _hit_region := "torso"
var _hit_dir := Vector3.ZERO
var _hit_blast := 0.0
var _wound_region := "torso"
var _env_timer := 0.0
var _dead_shown := false
var ring: MeshInstance3D
var _outlined := false
var ring_mat: StandardMaterial3D
var status_label: Label3D


func setup(b, t: int, idx: int, f: Dictionary, slot: Dictionary, w: Dictionary, nm: String, pos: Vector3) -> void:
	battle = b
	team = t
	squad_index = idx
	faction = f
	role = slot["role"]
	_dress = slot.get("dress", role)
	weapon = w
	display_name = nm
	experience = randf_range(0.2, 0.8)
	if role == "officer" or role == "observer":
		experience = randf_range(0.6, 0.9)
	if slot.has("vet"):
		experience = clampf(float(slot["vet"]), 0.1, 1.0)
	base_morale = 55.0 + experience * 35.0
	morale = base_morale
	burst_left = int(w["burst"])
	var bombs := int(f.get("grenades_per_man", 1))
	if role == "mg" or role == "sniper":
		bombs = mini(bombs, 1)
	if role == "medic" or role == "crew":
		bombs = 0
	var at := []
	if slot.has("at"):
		at = [slot["at"]["item"], int(slot["at"]["count"])]
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	var side := "su" if String(f.get("id", "germany")) != "germany" else "de"
	var gun_id := String(battle.weapons.find_key(w))
	var late: bool = int(battle.get_tree().get_meta("front_battle", {}).get("year", 1941)) >= 1944
	if not battle.has_meta("depot"):
		battle.set_meta("depot", rng.randi() % 100000)
	var depot := Wardrobe.company(side, int(battle.get_meta("depot")) + squad_id * 31 + team * 7, late)
	_arm = Wardrobe.arm_of(side, role, String(slot.get("arm", "")))
	if depot in ["border", "sailors"] and _arm != "infantry" or role == "crew" and _dress != "crew":
		depot = "line"  # guns, sappers and medics of the army, not of the border troops or the fleet
	inv.issue(side, _dress, _rank_kind(), gun_id, int(w["reserve"]), bombs, String(f.get("grenade", "m24")), at, rng, Wardrobe.dress(side, _dress, _rank_kind(), depot, rng.randi(), late, "wrap" if slot.get("wrap", false) else (_arm if role == "crew" else "")))
	inv.worn["primary"].rounds = int(w["mag"])
	_feed = ItemDb.load_for(gun_id)
	load_free = maxf(30.0, inv.kg() + 5.0)
	inv.changed.connect(_kit_changed)
	throw_cooldown = randf_range(5.0, 15.0)
	smoke_grenades = 2 if role in ["officer", "leader", "medic", "smg", "assault"] else 1
	global_position = pos
	home_x = pos.x
	_last_pos = pos
	facing = Vector3(1, 0, 0) if team == 0 else Vector3(-1, 0, 0)
	think_timer = randf() * 0.4
	_build()


## What hangs on him now. The grenade he is about to throw is in his hand and no longer at his belt.
func _shown() -> PackedStringArray:
	var out := inv.pieces()
	if throw_windup > 0.0 and throw_item == "" and inv.worn.has("belt"):
		var kind := grenade_kind()
		var on_belt: int = inv.worn["belt"].inside.items.filter(func(i): return i.id == kind).size()
		if on_belt in [1, 2]:
			var k := out.find("%s_%d" % [ItemDb.T[kind]["hang"], on_belt])
			if k >= 0:
				out.remove_at(k)
	return out


# ---------------------------------------------------------------- what he carries

func grenade_kind() -> String:
	var own := String(faction.get("grenade", "m24"))
	if inv.count(own) > 0:
		return own
	return "m24" if inv.count("m24") > 0 else ("rgd33" if inv.count("rgd33") > 0 else own)


## Something was put on, taken off or used up: it shows on him.
func _kit_changed() -> void:
	if model != null and not _kit_stale:
		_kit_stale = true
		_show_kit.call_deferred()


var _kit_stale := false


func _show_kit() -> void:
	_kit_stale = false
	if is_instance_valid(model):
		model.wear(_shown())
		model.sling(inv.worn["sling"].id if inv.worn.has("sling") else "")


## The weapon in the "primary" slot is another one now.
func take_up_gun() -> void:
	if not inv.worn.has("primary"):
		return
	var id := String(ItemDb.T[inv.worn["primary"].id]["gun"])
	weapon = battle.weapons[id]
	_feed = ItemDb.load_for(id)
	burst_left = int(weapon["burst"])
	reload_timer = 0.0
	mortar_setup = 0.0
	fire_cooldown = maxf(fire_cooldown, 1.6)  # until it is at his shoulder
	aim_timer = maxf(aim_timer, 1.2)
	model.set_weapon(String(weapon.get("name", "")), String(weapon.get("type", "rifle")))


## Out of rounds: the weapon on his back or the pistol in its holster, if there is something in it.
func draw_spare() -> bool:
	for from in ["sling", "holster"]:
		var it: Inventory.Item = null
		if from == "sling":
			it = inv.worn.get("sling")
		elif inv.worn.has("holster"):
			for i in inv.worn["holster"].inside.items:
				if ItemDb.T[i.id].has("gun"):
					it = i
		if it == null or it.rounds + inv.count(ItemDb.load_for(ItemDb.T[it.id]["gun"])) <= 0:
			continue
		swap_gun(it)
		return true
	return false


## Into his hands with it; what he held goes over the shoulder, or to the ground when that is taken.
func swap_gun(it: Inventory.Item) -> void:
	inv.lift(it)
	var old: Inventory.Item = inv.worn.get("primary")
	inv.worn["primary"] = it
	if old != null:
		if inv.worn.has("sling"):
			battle.lay_down(old, global_position)
		else:
			inv.worn["sling"] = old
	inv.touch()
	take_up_gun()


## Something must be in his hands: false when there is nothing left to take up.
func ensure_gun() -> bool:
	if inv.worn.has("primary"):
		return true
	var it: Inventory.Item = inv.worn.get("sling")
	if it == null:
		for i in inv.all_items():
			if ItemDb.T[i.id].has("gun"):
				it = i
				break
	if it == null:
		return false
	swap_gun(it)
	return true


## Eats, drinks, smokes or patches himself up. Returns why not, or "".
func use_item(it: Inventory.Item) -> String:
	if not is_active() or is_pinned():
		return "Not under this fire"
	var kind := String(ItemDb.T[it.id].get("use", "bandage" if it.id == "bandage" else ""))
	match kind:
		"bandage":
			if open_wounds.is_empty():
				return "He has no open wound"
			_bind(open_wounds[0])
			return ""
		"heal":
			if health >= max_health and not wounded:
				return "He is not hurt"
			for r in open_wounds.duplicate():
				bandaged = true
				open_wounds.erase(r)
				model.set_band(r, 1.0)
			health = maxf(health, max_health)
			wounded = false
		"eat":
			stamina = 1.0
			morale = minf(100.0, morale + 6.0)
		"smoke":
			morale = minf(100.0, morale + 9.0)
			suppression = maxf(0.0, suppression - 12.0)
		"drink":
			if it.rounds <= 0:
				return "The canteen is empty"
			it.rounds -= 1
			stamina = 1.0
			inv.touch()
			return ""
		_:
			return "Nothing to do with it"
	inv.lift(it)
	return ""


## More than a soldier's load slows him down; it does nothing up to load_free.
var load_free := 30.0  # what he was issued with never slows him, a machine gun with all its belts included
const LOAD_MORE := 18.0  # so much above it and he is at his slowest


func burden() -> float:
	return clampf((inv.kg() - load_free) / LOAD_MORE, 0.0, 1.0)


func has_helmet() -> bool:
	return inv.worn.has("head") and "helmet" in String(inv.worn["head"].id)


# ---------------------------------------------------------------- queries

## An anti-tank rifle (PzB 39, PTRD): hunts tanks first, fires a real armour-piercing bullet.
func is_atr() -> bool:
	return String(weapon.get("type", "")) == "atr"


func is_mortar() -> bool:
	return String(weapon.get("type", "")) == "mortar"


## Crew-served weapons that cannot be fired on the move.
func _heavy_weapon() -> bool:
	return String(weapon.get("type", "")) in ["mg", "atr", "mortar"]


func is_alive() -> bool:
	return state != State.DEAD


func is_active() -> bool:
	return state != State.DEAD and state != State.FLED and state != State.DOWN and state != State.SURRENDERED


func is_down() -> bool:
	return state == State.DOWN


func is_dead() -> bool:
	return state == State.DEAD


func is_moving() -> bool:
	return path_index < path.size() and (not halted or diving or state == State.PANIC or state == State.RETREATING or withdrawing)


func is_pinned() -> bool:
	return suppression >= PINNED_AT and state != State.PANIC


func body_height() -> float:
	return _body_h


## Up over or around his cover to shoot.
func peeking() -> bool:
	return lean_timer > 0.0


## Behind cover with the threat on the far side of it.
func hidden_by_cover() -> bool:
	return _cover_top > 0.45 and posture != Posture.PRONE and not is_moving()


## A wall he cannot look over: he stands with his back to it and looks round the edge.
## Calibrated to standing muzzle height (1.01m) so zero 0.95-1.24m cover dead zone exists!
func _high_cover() -> bool:
	return _cover_top >= 1.05


## Starts something he does with his body. secs: how long; 0 = it goes on; -1 = as captured.
func do_act(name: String, secs := -1.0) -> void:
	act = name
	act_t = 0.0
	act_secs = ClipLibrary.secs(name) if secs < 0.0 else secs


func stop_act() -> void:
	act = ""


## Off the ground again: forward onto a knee, then up. He does nothing else meanwhile; shot at he is quicker.
func _get_up() -> void:
	var sat: bool = act in SEATED and model != null and model.sitting() > 0.3
	act = ""
	if sat and state in [State.IDLE, State.MOVING, State.IN_COVER]:
		do_act("get_up", SoldierModel.UP_FAST if _hurried() else SoldierModel.UP_SLOW)


func _hurried() -> bool:
	return suppression > 20.0 or battle.sim_time - last_suppressed_time < 2.0


## How far the tying itself has come, 0..1: before it he sits down.
func _tied() -> float:
	return clampf((act_t - SoldierModel.DOWN_S) / (act_secs - SoldierModel.DOWN_S), 0.0, 1.0)


func busy() -> bool:
	return act in BUSY


func _update_act(delta: float) -> void:
	if _move_speed > SoldierMoveConfig.SPEED_JOG * 0.9:
		stamina = maxf(0.0, stamina - delta / 22.0 * (1.0 + burden()))
	else:
		stamina = minf(1.0, stamina + delta / 30.0)
	if act == "":
		return
	act_t += delta
	if act == "get_up" and act_t > 0.15 and model.sitting() <= 0.0:
		act = ""
		return
	if act.begins_with("tie_") and _update_tying():
		return
	if act_secs > 0.0 and act_t >= act_secs:
		if act == "slide_cover" or act == "dive_cover":
			look_rest = 0.8
			if _fell:
				_fell = false
				prone_timer = randf_range(0.5, 1.3)
				_cur_vel_speed = 0.0
		_get_up()
	elif act in RESTING and (is_moving() or suppression > 5.0 or battle.sim_time - last_suppressed_time < 3.0):
		_get_up()


const LIMBS := ["arm_l", "arm_r", "leg_l", "leg_r"]


func _open_wound(region: String) -> void:
	if region in LIMBS + ["torso"] and region not in open_wounds:
		open_wounds.append(region)


## Hit in an arm or a leg and out of danger for the moment: he sits down and ties it off himself.
func _tend_wound(threats: Array, now: float) -> bool:
	if open_wounds.is_empty() or is_moving() or suppression > 35.0 or now - last_suppressed_time < 2.0 or now - last_hit_time < 2.5 \
			or throw_windup > 0.0 or reload_timer > 0.0 or digging or hauling or flag_job != null or rescue_phase != "" or rescuer != null \
			or posture == Posture.PRONE or not (act == "" or act in RESTING) or inv.count("bandage") <= 0:
		return false
	if not threats.is_empty() and (_nearest_dist(threats) < 25.0 or not (hidden_by_cover() or _open_to(threats).is_empty())):
		return false
	for region in open_wounds:
		if region in LIMBS:
			look_t = 0.0
			target = null
			do_act("tie_" + region, TIE_S)
			battle.log_event("%s ties a tourniquet" % display_name)
			return true
	return false


## The strip goes on turn by turn. True when he had to break off.
func _update_tying() -> bool:
	var region := act.substr(4)
	var u := _tied()
	if is_moving() or suppression > 45.0 or state == State.PANIC:
		_stop_tying()
		return true
	model.set_band(region, smoothstep(0.12, 0.50, u))
	if u >= 0.98:
		_bind(region)
	return false


func _stop_tying() -> void:
	var region := act.substr(4)
	if _tied() < TIED_AT:
		model.set_band(region, 0.0)  # it comes off again
	else:
		_bind(region)
	_get_up()


func _bind(region: String, by = null) -> void:
	if by == null or by.inv.take("bandage") == 0:
		inv.take("bandage")
	bandaged = true
	open_wounds.erase(region)
	model.set_band(region, 1.0)


## Head up over the edge, or round the corner of a high wall.
func _update_look(delta: float) -> void:
	if look_t > 0.0:
		look_t -= delta
		if look_t <= 0.0 or not hidden_by_cover() or peeking():
			_end_look()
		return
	if not hidden_by_cover() or peeking() or reload_timer > 0.0 or busy() or throw_windup > 0.0 or dazed_timer > 0.0 \
			or rescue_phase != "" or _blind_left > 0 or (_high_cover() and _look_side == Vector3.ZERO):
		return
	look_rest -= delta
	if look_rest > 0.0:
		return
	if is_pinned():
		look_rest = 0.9  # not for anything in the world
		return
	look_quick = suppression > 22.0 or battle.sim_time - last_suppressed_time < 2.5
	look_len = 0.75 if look_quick else randf_range(1.3, 2.1)
	look_t = look_len
	if _high_cover():
		_lean_goal = _look_side * 0.6


func _end_look() -> void:
	look_t = 0.0
	if not peeking():
		_lean_goal = Vector3.ZERO
	look_rest = randf_range(1.0, 2.6) * (1.3 - experience * 0.6) * (1.0 + suppression / 50.0)


## How much of him shows over what he hides behind, in metres.
func exposed_h() -> float:
	return maxf(0.0, _body_h - _cover_top)


## How tall he makes himself: kneeling behind low cover he keeps his head under the edge.
func _wanted_height() -> float:
	if manual:
		return POSTURE_HEIGHT[posture]  # the player says how low he is, not the wall before him
	if peeking() and peek_stand:
		return _peek_h
	if look_t > 0.0 and not _high_cover():
		return _cover_top + 0.17  # eyes and helmet, no more
	if posture == Posture.CROUCH and _cover_top > 0.0 and not is_moving():
		return clampf(_cover_top - 0.05, 0.5, POSTURE_HEIGHT[Posture.CROUCH])
	return POSTURE_HEIGHT[posture]


var _cover_recheck_t := 0.0


## Measures the cover between him and the threat, from the ground up to the first gap.
func _measure_cover(threats: Array) -> void:
	var at = null
	if target != null and is_instance_valid(target):
		at = target.global_position
	else:
		for p in threats:
			if at == null or global_position.distance_to(p) < global_position.distance_to(at):
				at = p
	if at == null or is_moving() or current_cover() == null:
		_cover_top = 0.0
		_top_key = []
		return
	var dir: Vector3 = at - global_position
	dir.y = 0.0
	if dir.length_squared() < 0.001:
		return
	dir = dir.normalized()
	var key := [battle.grid.world_to_cell(global_position), roundi(atan2(dir.x, dir.z) * 8.0)]
	if key == _top_key and battle.sim_time < _cover_recheck_t:
		return
	_top_key = key
	_cover_recheck_t = battle.sim_time + 0.65
	_cover_top = 0.0
	# Cap reach to 1.65m even indoors so window rays never hit exterior trees/walls across the street!
	var reach := 1.65
	var h := 0.36
	var hit_any := false
	while h < 1.50:
		var blocked: bool = not battle.has_los_solid(global_position + Vector3(0.0, h, 0.0), global_position + dir * reach + Vector3(0.0, h, 0.0))
		if blocked:
			_cover_top = h
			hit_any = true
		elif hit_any:
			break  # first open gap above real cover!
		elif h > 0.62:
			break  # nothing solid at knee/waist height in this direction
		h += 0.07
	_look_side = Vector3.ZERO
	if _high_cover():
		var perp := dir.cross(Vector3.UP)
		var eye := global_position + Vector3(0.0, 1.02, 0.0)
		for off in [perp * 0.24, -perp * 0.24, perp * 0.34, -perp * 0.34]:
			if battle.grid.is_walkable_world(global_position + off) and battle.has_los_solid(eye + off, eye + off + dir * 2.5):
				_look_side = off
				break


func eye_position() -> Vector3:
	return global_position + lean + Vector3(0.0, maxf(body_height() - 0.15, 0.35), 0.0)


## Where the soldier looks from when observing (aligned with true scaled soldier height!).
func observer_eye() -> Vector3:
	if hidden_by_cover():
		if look_t <= 0.0 and not peeking():
			return global_position + Vector3(0.0, minf(_body_h, _cover_top) - 0.12, 0.0)
		if _high_cover():
			var side_off := (_look_side if look_t > 0.0 else _lean_choice).limit_length(0.34)
			return global_position + side_off + Vector3(0.0, 1.05, 0.0)
		return global_position + lean + Vector3(0.0, maxf(_cover_top + 0.12, _body_h - 0.12), 0.0)
	var h := 0.35 if posture == Posture.PRONE else (0.76 if posture == Posture.CROUCH else 1.12)
	return global_position + Vector3(0.0, h, 0.0)


func aim_point() -> Vector3:
	return global_position + lean * LEAN_BODY + Vector3(0.0, body_height() * 0.6, 0.0)


func head_position() -> Vector3:
	return global_position + lean * (LEAN_BODY + 0.15) + Vector3(0.0, body_height() - 0.12, 0.0)


func current_cover():
	if cover_point != null and cover_point.pos.distance_to(global_position) < 0.8:
		return cover_point
	return battle.cover.point_near(global_position)


func protection_against(threats: Array) -> float:
	return battle.cover.protection(current_cover(), threats)


## Multiplier on the distance at which enemies spot this soldier.
func concealment_factor() -> float:
	var f := 1.0
	if posture == Posture.PRONE:
		f *= 0.45
	elif posture == Posture.CROUCH:
		f *= 0.8
	if current_cover() != null:
		f *= 0.75
	if is_moving():
		f *= 1.2
	elif role == "sniper":
		f *= 0.65  # camouflaged and patient
	match battle.terrain.zone_at(global_position.x, global_position.z):
		"field":
			# Standing wheat: hides a man who crouches, almost erases one lying down.
			f *= [0.9, 0.55, 0.3][posture]
		"wood":
			f *= 0.6
		"tall":
			# Sunflowers are taller than a man: only a standing soldier shows his head.
			f *= [0.6, 0.3, 0.2][posture]
		"orchard":
			f *= 0.7
		"thicket":
			# Young firs, close together: you see someone only when you nearly walk into him.
			f *= [0.45, 0.28, 0.18][posture]
		"swamp":
			f *= [0.9, 0.7, 0.55][posture]  # reeds and hummocks
	return f


func status_text() -> String:
	match state:
		State.SURRENDERED:
			return "Surrendered"
		State.DOWN:
			if rescuer != null and rescuer.rescue_phase == "treat":
				return "Being patched up"
			if rescuer != null and rescuer.rescue_phase == "drag":
				return "Being dragged"
			return "DOWN, bleeding (%ds)" % int(bleed_left)
		State.DEAD:
			return "KIA"
		State.FLED:
			return "Fled"
		State.PANIC:
			return "PANIC"
		State.RETREATING:
			return "Falling back"
	var s := ""
	if rescue_phase == "go":
		s = "Running to help %s" % rescuing.display_name.get_slice(" ", 2)
	elif rescue_phase == "drag":
		s = "Dragging %s" % rescuing.display_name.get_slice(" ", 2)
	elif rescue_phase == "treat":
		s = "Patching up %s" % rescuing.display_name.get_slice(" ", 2)
	elif dazed_timer > 0.0:
		s = "Dazed"
	elif act.begins_with("tie_"):
		s = "Tying a tourniquet"
	elif throw_windup > 0.0:
		s = "Throwing grenade"
	elif is_pinned():
		s = "PINNED"
	elif suppression > 30.0:
		s = "Suppressed"
	elif reload_timer > 0.0:
		s = "Reloading"
	elif hauling:
		s = "Setting the charges" if battle.capture.charges() else "Hauling the flag"
	elif digging:
		s = "Digging in"
	elif not eng_job.is_empty():
		var ek := String(eng_job.get("kind", ""))
		match ek:
			"mine_at": s = "Planting AT mine"
			"mine_ap": s = "Planting AP mine"
			"sandbags": s = "Building sandbags"
			"supply": s = "Deploying supply crate"
			"satchel": s = "Placing satchel"
			"repair": s = "Repairing tank"
			_: s = "Engineering"
	elif riding_vehicle != null and is_instance_valid(riding_vehicle):
		s = "Riding %s" % riding_vehicle.short_name
	elif board_target != null and is_instance_valid(board_target):
		s = "Boarding %s" % board_target.short_name
	elif manned_gun != null and is_instance_valid(manned_gun):
		s = "Manning %s" % manned_gun.short_name
	elif crew_gun_target != null and is_instance_valid(crew_gun_target):
		s = "Crewing %s" % crew_gun_target.short_name
	elif is_moving():
		s = "Moving"
	elif current_cover() != null:
		s = "In cover"
	else:
		s = "In the open"
	if hold_position:
		s += " (hold)"
	if roe == Roe.HOLD:
		s += " [HOLD FIRE]"
	elif roe == Roe.RETURN:
		s += " [RET FIRE]"
	return s


## Rules of Engagement check. Direct control and explicit focus_target orders always bypass ROE.
func roe_allows_fire(now: float, tgt = null) -> bool:
	if manual:
		return true
	if tgt != null and tgt == focus_target:
		return true
	if roe == Roe.FREE:
		return true
	if roe == Roe.HOLD:
		return false
	# Roe.RETURN: fire back if self or squadmate was shot/suppressed recently, or enemy is point-blank (<14m)
	if now - last_hit_time < 8.0 or now - last_suppressed_time < 6.0:
		return true
	if tgt != null and is_instance_valid(tgt) and global_position.distance_to(tgt.global_position) < 14.0:
		return true
	for f in battle.squad_members(team, squad_id):
		if f != self and (now - f.last_hit_time < 5.0 or now - f.last_suppressed_time < 4.5):
			return true
	return false


func is_player_obedient(now: float) -> bool:
	return not battle.ai_led(self) and (hold_position or now < player_order_lock_until)


# ---------------------------------------------------------------- orders

func set_tactical_mode(mode_str: String, hold := false) -> void:
	move_mode = mode_str
	hold_position = hold
	_reaction_delay = randf_range(SoldierMoveConfig.REACTION_DELAY_MIN_S, SoldierMoveConfig.REACTION_DELAY_MAX_S)
	_speed_jitter = randf_range(SoldierMoveConfig.SPEED_JITTER_MIN, SoldierMoveConfig.SPEED_JITTER_MAX)


func order_move(goal: Vector3, take_cover: bool, from_player: bool) -> bool:
	if from_player and _cur_vel_speed < 0.25:
		_reaction_delay = randf_range(SoldierMoveConfig.REACTION_DELAY_MIN_S, SoldierMoveConfig.REACTION_DELAY_MAX_S)
		_speed_jitter = randf_range(SoldierMoveConfig.SPEED_JITTER_MIN, SoldierMoveConfig.SPEED_JITTER_MAX)
	if not is_active():
		return false
	if riding_vehicle != null:
		if is_instance_valid(riding_vehicle) and riding_vehicle.has_method("disembark_one"):
			riding_vehicle.disembark_one(self)
		else:
			riding_vehicle = null
			visible = true
			collision_layer = 2
			collision_mask = 1
	if manned_gun != null and not from_player and not gun_walk and is_instance_valid(manned_gun):
		return false  # he stays with his gun
	if from_player and manned_gun != null:
		if is_instance_valid(manned_gun) and manned_gun.has_method("release_crewman"):
			manned_gun.release_crewman(self)
		else:
			manned_gun = null
	if not busy() and not act.begins_with("signal") and act != "tap_shoulder":
		_get_up()
	if from_player and state == State.PANIC:
		return false
	if flag_job != null and from_player:
		leave_flag()
	if digging and Vector2(hole.pos.x - goal.x, hole.pos.z - goal.z).length() > 0.6:
		stop_digging()
	if from_player and rescuing != null:
		_end_rescue()
	var start: Vector3 = leaving.ride.men[self]["drop"] if leaving != null and is_instance_valid(leaving) and leaving.ride.men.has(self) else global_position
	var p: PackedVector3Array = battle.grid.find_path(start, goal)
	if p.is_empty():
		return false
	path = p
	path_index = 0
	_resume = null
	if from_player:
		if halted:
			_go_free = battle.sim_time + 3.0  # ordered on in the middle of a fight: he breaks off
		halted = false
	take_cover_on_arrival = take_cover
	_release(pending_cover)
	pending_cover = null
	_set_cover(null)
	if from_player:
		auto_cover_cooldown = 2.0
		player_order_lock_until = battle.sim_time + 35.0
		if manual_loot_target != null and goal.distance_to(manual_loot_target.global_position) > 1.8:
			manual_loot_target = null
		if not eng_job.is_empty():
			var jp: Vector3 = eng_job.get("pos", Vector3.INF)
			if goal.distance_to(jp) > 3.2:
				if battle.engineering != null:
					battle.engineering.clear_repair_badge(self)
				eng_job.clear()
		if board_target != null and (not is_instance_valid(board_target) or goal.distance_to(board_target.global_position) > 4.5):
			board_target = null
		if crew_gun_target != null and (not is_instance_valid(crew_gun_target) or goal.distance_to(crew_gun_target.global_position) > 4.0):
			crew_gun_target = null
	return true


func move_to_cover(cp, from_player: bool) -> bool:
	if order_move(cp.pos, false, from_player):
		pending_cover = cp
		cp.reserved_by = self
		return true
	return false


## Laid out before the battle: he simply stands there now (Platoon).
func set_down_at(p: Vector3) -> void:
	stop()
	waypoints.clear()
	_release(pending_cover)
	pending_cover = null
	_set_cover(null)
	facing = watch_dir if watch_dir != Vector3.ZERO else facing
	global_position = p
	home_x = p.x
	_last_pos = p
	if model != null:
		model.snap_home()


func stop() -> void:
	path = PackedVector3Array()
	path_index = 0
	halted = false
	_resume = null


## Nobody walks past an enemy. A man on the move who sees one stops and fires; when the danger is over,
## or after a spell of fire against somebody further off, he goes on to where he was sent.
func _meet(threats: Array, now: float) -> void:
	var on_way := path_index < path.size()
	if not on_way and _resume == null:
		halted = false
		return
	if diving or charging != null or state == State.PANIC or state == State.RETREATING or withdrawing or tank_hunt != null or is_mortar():
		halted = false
		return
	var e = _met(now)
	if e != null:
		_met_at = now
		var d: float = global_position.distance_to(e.global_position)
		if not halted and on_way:
			halted = true
			_halt_since = now
			auto_cover_cooldown = maxf(auto_cover_cooldown, 1.6)  # the first shot counts more than the ditch
			_choose_target(threats)
		elif d > MEET_CLOSE and now - _halt_since > _fire_spell():
			_go_on(now)
	elif now - _met_at > 1.4:
		_go_on(now)


## An enemy within a few steps. A recruit freezes for a moment, an old hand does not. With the weapon
## empty he takes his pistol, or goes for him with bayonet and butt.
func _close_quarters(now: float) -> void:
	if charging != null and (not is_instance_valid(charging) or not charging.is_active() or now > _charge_end or is_pinned()):
		charging = null
		stop()
	if not Melee.can(self) or posture == Posture.PRONE and is_pinned():
		return
	var e = null
	var d := 14.0
	for o in battle.visible_enemies(team):
		var od: float = global_position.distance_to(o.global_position)
		if od < d and o.is_active() and o.riding_vehicle == null and (od < 2.0 or battle.has_los(eye_position(), o.aim_point())):
			e = o
			d = od
	if e == null:
		if String(weapon.get("type", "")) == "pistol" and now - _near_at > 6.0 and inv.worn.has("sling"):
			var g: Inventory.Item = inv.worn["sling"]
			if ItemDb.T[g.id].has("gun") and g.rounds + inv.count(ItemDb.load_for(ItemDb.T[g.id]["gun"])) > 0:
				swap_gun(g)
		return
	if now - _near_at > 7.0 and now > shocked_until + 7.0 and suppression < 60.0:
		var fright := randf_range(0.35, 1.25) * (1.15 - experience)
		if fright > 0.18:
			shocked_until = now + fright
			if fright > 0.6 and posture == Posture.STAND:
				do_act("scared", fright)
	_near_at = now
	if now < shocked_until or charging != null or role == "medic":
		return
	var empty: bool = ammo_mag <= 0 or reload_timer > 0.0
	if empty and d > 2.6 and String(weapon.get("type", "")) != "pistol" and _has_pistol() and draw_spare():
		reload_timer = 0.0
		return
	if d > 7.5 or morale < 35.0 or hold_position or not roe_allows_fire(now, e) or not Melee.can(e):
		return
	var bold: float = 0.18 + 0.35 * experience if Melee.bayonet(self) and fire_cooldown > 0.5 else 0.0
	if empty or total_ammo() <= 0 or randf() < bold:
		if order_move(e.global_position, false, false):
			halted = false
			charging = e
			_charge_end = now + 5.0
			battle.sound.shout("contact", self)


func _has_pistol() -> bool:
	return inv.worn.has("holster") and inv.worn["holster"].inside.items.any(func(i): return ItemDb.T[i.id].has("gun") and i.rounds + inv.count(ItemDb.load_for(ItemDb.T[i.id]["gun"])) > 0)


## Every tick: near enough to lay hands on somebody?
func _grapple() -> void:
	if not Melee.can(self):
		return
	if charging != null:
		if not is_instance_valid(charging) or not charging.is_active():
			charging = null
			stop()
		elif path_index < path.size():
			path[path.size() - 1] = charging.global_position
	elif battle.sim_time - _near_at > 1.0:
		return
	for e in battle.visible_enemies(team):
		if e.global_position.distance_squared_to(global_position) < Melee.REACH * Melee.REACH and Melee.can(e) and battle.has_los(eye_position(), e.aim_point()):
			Melee.begin(self, e)
			return


func _fire_spell() -> float:
	return (14.0 if _needs_support() else 7.0) + (3.5 if squad_index % 2 == 1 else 0.0) + (3.0 if not battle.ai_led(self) else 0.0)


func _go_on(now: float) -> void:
	if halted or _resume != null:
		_go_free = now + 4.5
	halted = false
	if _resume != null:
		var r: Array = _resume
		order_move(r[0], r[1], false)


## The nearest enemy in plain view that is worth stopping for.
func _met(now: float):
	if total_ammo() <= 0:
		return null
	var lim := minf(MEET, float(weapon["range"]) * 0.9)
	if now < _go_free:
		lim = 9.0
	elif move_mode == "sprint" and not halted:
		lim = 18.0  # told to run for it
	elif move_mode == "assault" and not halted:
		lim = 7.0  # they fire and run by turns already
	if role == "medic":
		lim = minf(lim, 15.0)
	if pending_cover != null and global_position.distance_to(pending_cover.pos) < 3.0 and not halted:
		lim = minf(lim, 9.0)  # two more steps and he fires from behind something
	var ahead := Vector3.ZERO
	if path_index < path.size():
		ahead = path[path.size() - 1] - global_position
		ahead.y = 0.0
		ahead = ahead.normalized()
	var best = null
	var best_d := INF
	for e in battle.visible_enemies(team):
		if e.riding_vehicle != null or not e.is_active():
			continue
		var to: Vector3 = e.global_position - global_position
		var d := to.length()
		if d >= best_d or d > lim or (d > 9.0 and ahead.dot(to / d) < -0.3):  # pulling back is pulling back
			continue
		if roe_allows_fire(now, e) and _sees_part(_muzzle_h(POSTURE_HEIGHT[Posture.STAND]), e):
			best = e
			best_d = d
	return best


## Runs for a cover close by and remembers where he was sent.
func _shelter(cp) -> void:
	var r = _resume
	if halted and path_index < path.size():
		r = [path[path.size() - 1], take_cover_on_arrival or pending_cover != null]
	if move_to_cover(cp, false):
		halted = false
		_resume = r
		_go_free = battle.sim_time + 5.0
		_halt_since = battle.sim_time


## Digs a hole where he stands (or on the nearest good spot). Returns why not, "" when he does.
func order_dig(from_player: bool) -> String:
	if not is_active() or state == State.PANIC or state == State.RETREATING or rescuing != null:
		return "He cannot dig now"
	if digging:
		return ""
	if not from_player:
		dig_tired = battle.sim_time + 20.0
	var spot: Vector3 = battle.foxholes.spot_near(global_position, self)
	if spot == Vector3.INF:
		return "No open ground to dig here"
	var threats: Array = battle.threat_positions(team)
	var to := Vector3(battle.enemy_side_x(team), 0.0, global_position.z)
	if not threats.is_empty():
		to = threats[0]
		for t in threats:
			if global_position.distance_to(t) < global_position.distance_to(to):
				to = t
	var face := to - spot
	face.y = 0.0
	if Vector2(spot.x - global_position.x, spot.z - global_position.z).length() > 0.15 and not order_move(spot, false, from_player):
		return "No open ground to dig here"
	dig_there = false
	hole = battle.foxholes.begin(spot, face, self)
	digging = true
	return ""


func stop_digging() -> void:
	if act == "dig":
		act = ""
	_spading = false
	digging = false
	var h = hole
	hole = null
	if h != null:
		battle.foxholes.leave(h)


## The spade goes away when there is shooting to be done, and comes out again when it is quiet.
func _update_dig(delta: float) -> void:
	_spading = false
	if not digging:
		return
	if state == State.PANIC or state == State.RETREATING or rescuing != null or hole == null:
		stop_digging()
		return
	if is_moving():
		if (path[path.size() - 1] as Vector3).distance_to(Vector3(hole.pos.x, path[path.size() - 1].y, hole.pos.z)) > 0.6:
			stop_digging()  # sent somewhere else
		return
	if Vector2(hole.pos.x - global_position.x, hole.pos.z - global_position.z).length() > 0.7:
		if not is_pinned() and not order_move(hole.pos, false, false):
			stop_digging()
		return
	var now: float = battle.sim_time
	var fight: bool = target != null and (global_position.distance_to(target.global_position) < 90.0 or now - last_suppressed_time < 6.0)
	if fight or suppression > 18.0 or now - last_hit_time < 4.0 or reload_timer > 0.0 or throw_windup > 0.0 or dazed_timer > 0.0 or diving or peeking() \
			or _cur_vel_speed > 0.05 or (act != "" and act != "dig" and busy()):
		if act == "dig":
			act = ""
		return
	if act != "dig":
		do_act("dig", 0.0)
		_dig_t = randf() * 0.4  # they do not all swing together
	_spading = true
	_turn_to(hole.face, 2.0, delta)
	var before := fposmod(_dig_t / DIG_STROKE, 1.0)
	_dig_t += delta * (0.85 + 0.3 * experience) * (0.75 if wounded else 1.0) * (1.0 if inv.worn.has("tool") else 0.55)  # with a borrowed plank it takes longer
	var u := fposmod(_dig_t / DIG_STROKE, 1.0)
	if before < 0.18 and u >= 0.18:
		battle.sound.foley("dig", global_position, -4.0)
	if before < 0.74 and u >= 0.74:
		battle.foxholes.dig(hole, DIG_STROKE / Foxholes.SECS)  # one spadeful
		if seen or team == battle.player_team:
			battle.fx.spadeful(global_position + hole.face * 0.75 + Vector3(0.0, 0.45, 0.0), hole.face)
	if hole.done >= 1.0:
		var h = hole
		stop_digging()
		h.by = null
		_top_key = []
		_set_cover(battle.cover.point_near(global_position))


func can_haul() -> bool:
	return is_active() and role != "crew" and state != State.PANIC and state != State.RETREATING and rescuing == null


## He goes to the pole and hauls until our flag flies.
func take_flag(f, slot: int, from_player: bool) -> bool:
	if not can_haul():
		return false
	flag_slot = slot
	if digging:
		stop_digging()
	if _flag_off(f) > 0.6 and not order_move(battle.capture.rope_spot(f, slot, model.scale.z), false, from_player):
		return false
	waypoints.clear()
	flag_job = f
	_flag_wait = 0.0
	return true


func leave_flag() -> void:
	flag_job = null
	hauling = false
	if act == "haul" or act == "place_charge":
		act = ""


func _flag_off(f) -> float:
	var p: Vector3 = battle.capture.rope_spot(f, flag_slot, model.scale.z)
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


## Both hands on the rope, rifle on his back. Under fire he lets go; when it is quiet he goes on.
func _update_flag(delta: float) -> void:
	hauling = false
	if flag_job == null:
		return
	if not can_haul() or battle.capture == null or not battle.capture.open_for(flag_job, team):
		leave_flag()
		return
	if is_moving() or halted:
		return
	var charge: bool = battle.capture.charges()
	var work := "place_charge" if charge else "haul"
	var spot: Vector3 = battle.capture.rope_spot(flag_job, flag_slot, model.scale.z)
	var off := _flag_off(flag_job)
	if off > 0.9:  # something drove him away: back to it
		_flag_wait -= delta
		if _flag_wait <= 0.0 and not is_pinned():
			_flag_wait = 1.5
			if not order_move(spot, false, false):
				leave_flag()
		return
	var now: float = battle.sim_time
	var close: bool = target != null and is_instance_valid(target) and global_position.distance_to(target.global_position) < 25.0
	if close or suppression > 35.0 or now - last_hit_time < 3.0 or reload_timer > 0.0 or throw_windup > 0.0 or dazed_timer > 0.0 or diving or peeking() \
			or _cur_vel_speed > 0.05 or (act != "" and act != work and busy()):
		if act == work:
			act = ""
		return
	if off > 0.01:  # the last half step, sideways to his place at the rope
		var to := Vector3(spot.x - global_position.x, 0.0, spot.z - global_position.z)
		global_position += to.limit_length(0.5 * delta)
	var at: Vector3 = battle.capture.rope_at(flag_job)
	var way := Vector3(at.x - global_position.x, 0.0, at.z - global_position.z)
	_turn_to(way.normalized(), 3.0, delta)
	if off > 0.05 or facing.angle_to(way) > 0.25:
		return
	if act != work:
		do_act(work, -1.0 if charge else 0.0)
	hauling = true
	watch_dir = Vector3.ZERO
	if not charge:
		_flag_wait -= delta
		if _flag_wait <= 0.0:
			_flag_wait = randf_range(0.7, 1.1)
			battle.sound.foley("strap" if randf() < 0.4 else "cloth", global_position + Vector3.UP, -5.0)


const DIG_STROKE := 2.5  # seconds per spadeful


## The halt signal: he stops where he is and gets down low.
func halt() -> void:
	stop()
	waypoints.clear()
	halt_until = battle.sim_time + 5.0


# ---------------------------------------------------------------- damage & morale events

func take_hit(dmg: float, head: bool, shooter, region := "", dir := Vector3.ZERO) -> void:
	if not is_alive():
		return
	if battle.dev != null and battle.dev.invulnerable:
		dmg = 0.0
	if dmg > 0.0 and not head and randf() < 0.75:
		battle.sound.foley("pain", global_position + Vector3(0.0, 0.9, 0.0), 0.0)
	if head:
		dmg *= 2.5
	_hit_region = "head" if head else (region if region != "" else "torso")
	_hit_dir = dir
	_hit_blast = 0.0 if region != "" or head else 0.6  # no region: a shell, not a bullet
	if _hit_dir == Vector3.ZERO and shooter != null and is_instance_valid(shooter):
		_hit_dir = global_position - shooter.global_position
	health -= dmg
	last_hit_time = battle.sim_time
	if battle.soldier_mode != null and battle.soldier_mode.man == self and battle.soldier_mode.has_method("on_threat"):
		var src_p: Vector3 = shooter.global_position if (shooter != null and is_instance_valid(shooter)) else (global_position - _hit_dir)
		battle.soldier_mode.on_threat(src_p, "hit", dmg)
	if dmg > 0.0:
		_open_wound(_hit_region)
	if state == State.DOWN or state == State.SURRENDERED:
		_die(shooter)
		return
	suppression = minf(100.0, suppression + 30.0)
	last_suppressed_time = battle.sim_time
	morale -= 6.0
	if health <= 0.0:
		if head or health < -45.0 or times_downed >= 2 or randf() < (FATAL_TORSO if _hit_region == "torso" else FATAL_LIMB):
			_die(shooter)
		else:
			_go_down(shooter)
		return
	if health < 60.0 and not wounded:
		wounded = true
		battle.log_event("%s is wounded" % display_name)
		_wound_region = _hit_region if _hit_region in ["arm_l", "arm_r", "leg_l", "leg_r"] else "torso"
	model.hit(_hit_region, _hit_dir)
	if posture == Posture.STAND and dmg > 12.0 and throw_windup <= 0.0 and rescue_phase == "" and act not in BUSY and current_cover() == null:
		# In the open and on his feet: it shows, and it costs him a moment.
		do_act("hit_leg" if _hit_region.begins_with("leg") else ("hit_arm" if _hit_region == "arm_l" else "hit_chest"))


func add_suppression(amount: float, from_pos: Vector3) -> void:
	if not is_active():
		return
	var prot: float = battle.cover.protection(current_cover(), [from_pos]) if not peeking() else 0.0
	amount *= (1.0 - 0.5 * prot) * (1.25 - experience * 0.5)
	suppression = minf(100.0, suppression + amount)
	if amount >= 3.0 and battle.soldier_mode != null and battle.soldier_mode.man == self and battle.soldier_mode.has_method("on_threat"):
		battle.soldier_mode.on_threat(from_pos, "supp", amount)
	if amount >= 4.0:
		_flinch_t = maxf(_flinch_t, 0.44)
		# Visceral near-miss dust/splinter puff right on the cover edge under incoming fire
		if current_cover() != null and battle.vfx != null and randf() < 0.35:
			var toward := from_pos - global_position
			toward.y = 0.0
			if toward.length_squared() > 0.25:
				var puff_p := global_position + toward.normalized() * 0.55 + Vector3(randf_range(-0.35, 0.35), randf_range(0.25, 0.85), randf_range(-0.35, 0.35))
				battle.vfx.bullet_dirt(puff_p)
	if suppression > 50.0:
		battle.sound.shout("fear", self)
	last_suppressed_time = battle.sim_time
	if peeking() and suppression > 40.0 + experience * 35.0:
		_end_peek()  # that was close: down again
	# Tactical AI hand-smoke: screen open-ground advances or casualty rescues under heavy fire!
	if smoke_grenades > 0 and _smoke_cd <= 0.0 and throw_windup <= 0.0 and suppression > 54.0 and (current_cover() == null or rescue_phase != "") and (is_moving() or rescue_phase != ""):
		var to_e := from_pos - global_position
		to_e.y = 0.0
		if to_e.length() > 14.0 and battle.team_may_throw(team):
			var screen_pt: Vector3 = battle.clamp_to_map(global_position + to_e.normalized() * clampf(to_e.length() * 0.35, 7.0, 14.0))
			if start_smoke_throw(screen_pt):
				_smoke_cd = 28.0


func on_friend_died(dead) -> void:
	if not is_active():
		return
	if global_position.distance_to(dead.global_position) > 25.0:
		return
	battle.sound.shout("casualty", self)
	morale -= 18.0 if dead.role == "officer" else 8.0
	suppression = minf(100.0, suppression + 10.0)


## Blast damage from a grenade. `frac` is distance / lethal radius.
func take_blast(dmg: float, frac: float, from_pos: Vector3, thrower) -> void:
	if not is_alive():
		return
	if not has_helmet():
		dmg *= 1.1
	health -= dmg
	last_hit_time = battle.sim_time
	if battle.soldier_mode != null and battle.soldier_mode.man == self and battle.soldier_mode.has_method("on_threat"):
		battle.soldier_mode.on_threat(from_pos, "hit", maxf(dmg, 28.0))
	_hit_region = "torso"
	_hit_dir = global_position - from_pos
	_hit_blast = clampf(1.0 - frac, 0.1, 1.0)
	if frac >= 1.0 and thrower == null:
		# Standing in fire, not a blast
		_hit_blast = 0.0
		_hit_region = "none"
		model.set_burning(minf(1.0, 0.3 + 0.2 * dmg))
	if state == State.DOWN or state == State.SURRENDERED:
		_die(thrower)
		return
	morale -= 10.0
	if health <= 0.0:
		if health < -45.0 or times_downed >= 2 or randf() < FATAL_BLAST:
			_die(thrower)
		else:
			_go_down(thrower)
		return
	if dmg > 6.0 and _hit_region != "none":
		_open_wound((LIMBS + ["torso"])[randi() % 5])  # fragments go anywhere
	if health < 60.0 and not wounded:
		wounded = true
		battle.log_event("%s is wounded by fragments" % display_name)
	if frac < 0.6 and throw_windup <= 0.0:
		dazed_timer = randf_range(2.5, 4.5)
		_dazed_len = dazed_timer
		act = ""
		diving = false
		stop()
		model.fall("torso", _hit_dir, _hit_blast * 0.5, false)
		battle.log_event("%s is knocked down by the blast" % display_name)


# ---------------------------------------------------------------- speech

## What each written line sounds like (names of the recordings in assets/audio/voices).
const SPOKEN := {"grenade_throw": "grenade_out", "grenade_incoming": "grenade_in", "medic": "medic", "rescue": "medic_answer", "panic": "panic",
	"surrender": "surrender", "low_ammo": "low_ammo", "retreat": "retreat", "tank": "tank", "at_throw": "grenade_out", "molotov": "grenade_out", "bail": "bail"}


## Shout a line in the soldier's own language (voice, bubble over his head + event log).
func say(key: String, log_it := true) -> void:
	var lines: Dictionary = faction.get("shouts", {})
	if not lines.has(key):
		return
	var text: String = lines[key]
	speech_label.text = text
	speech_timer = 1.8
	battle.sound.shout(SPOKEN.get(key, ""), self)
	if log_it:
		battle.log_event("%s: \"%s\"" % [display_name, text])


func _update_speech(delta: float) -> void:
	if speech_timer > 0.0:
		speech_timer -= delta
	speech_label.visible = speech_timer > 0.0 and state != State.DEAD and state != State.FLED \
		and (team == battle.player_team or seen)


# ---------------------------------------------------------------- wounds & rescue

func _go_down(by) -> void:
	if throw_windup > 0.0 and throw_windup < 0.6:
		battle.drop_grenade(self)
	if throw_windup > 0.0:
		throw_windup = 0.0
		if model != null:
			model.wear(_shown())
	_end_rescue()
	stop_digging()
	leave_flag()
	state = State.DOWN
	act = ""
	look_t = 0.0
	_blind_left = 0
	times_downed += 1
	health = 1.0
	battle.sound.cry("scream", self)
	if randf() < 0.4:
		battle.sound.shout("pain", self)  # and then he says where
	_moan_in = randf_range(3.0, 7.0)
	wounded = true
	bleed_left = randf_range(45.0, 80.0) / float(times_downed)
	medic_call_timer = randf_range(0.5, 1.5)
	stop()
	diving = false
	dazed_timer = 0.0
	target = null
	focus_target = null
	suppress_pos = null
	scavenge_from = null
	lean = Vector3.ZERO
	lean_timer = 0.0
	_release(pending_cover)
	pending_cover = null
	_set_cover(null)
	posture = Posture.PRONE
	model.fall(_hit_region, _hit_dir, _hit_blast, false)
	_wound_region = _hit_region if _hit_region in ["arm_l", "arm_r", "leg_l", "leg_r"] else "torso"
	_hit_region = "none"
	_hit_blast = 0.0
	battle.on_soldier_down(self, by)
	# If he still can, he crawls to the nearest cover.
	if randf() < 0.6:
		var threats: Array = battle.threat_positions(team)
		var cp = battle.cover.find_cover(self, global_position, 5.0, threats, Vector3.ZERO, battle)
		if cp != null and cp.pos.distance_to(global_position) > 0.8:
			var p: PackedVector3Array = battle.grid.find_path(global_position, cp.pos)
			if not p.is_empty():
				path = p
				path_index = 0
				pending_cover = cp
				cp.reserved_by = self


func _process_down(delta: float) -> void:
	if rescuer != null and (not is_instance_valid(rescuer) or not rescuer.is_active() or rescuer.rescuing != self):
		rescuer = null
	var treated: bool = rescuer != null and rescuer.rescue_phase == "treat"
	if not treated:
		bleed_left -= delta
		if bleed_left <= 0.0:
			battle.log_event("%s succumbs to his wounds" % display_name)
			battle.stats["bled_out"][team] += 1
			_die(null)
			return
	_moan_in -= delta
	if _moan_in <= 0.0:
		_moan_in = randf_range(5.0, 12.0)
		battle.sound.cry("moan", self, -2.0)
	medic_call_timer -= delta
	if medic_call_timer <= 0.0:
		medic_call_timer = randf_range(7.0, 12.0)
		if rescuer == null:
			say("medic")
	if rescuer == null and not model.is_ragdoll():
		_move(delta)
	_snap_to_ground()
	_update_posture()
	_apply_shape()
	_update_visuals()


## Rare: broken, alone and with the enemy right on top of him, he gives up.
func _consider_surrender() -> bool:
	if role == "officer" or melee != null:
		return false
	# Broken; or cut off among several of them, badly hurt or with nothing left to fire.
	var lost: bool = wounded and health < 45.0 or total_ammo() <= 0
	if morale >= (48.0 if lost else 30.0) or randf() > (0.10 if lost else 0.04):
		return false
	if battle.friend_near(self, global_position, 12.0):
		return false
	var close := false
	var round_him := 0
	for e in battle.visible_enemies(team):
		var d: float = e.global_position.distance_to(global_position)
		close = close or d < 13.0
		round_him += 1 if d < 24.0 else 0
	if not close or (morale >= 20.0 and round_him < 2):
		return false
	give_up()
	return true


func give_up() -> void:
	state = State.SURRENDERED
	act = ""
	look_t = 0.0
	_end_rescue()
	stop()
	if throw_windup > 0.0:
		throw_windup = 0.0
		if model != null:
			model.wear(_shown())
	target = null
	suppress_pos = null
	_release(pending_cover)
	pending_cover = null
	_set_cover(null)
	posture = Posture.STAND
	lean = Vector3.ZERO
	say("surrender", false)
	battle.on_soldier_surrendered(self)
	_apply_shape()
	_update_visuals()


## The battle is lost: he makes for his own edge and nothing stops him.
func withdraw() -> void:
	withdrawing = true
	manual = false
	hold_position = false
	digging = false
	board_target = null
	crew_gun_target = null
	_end_rescue()
	_flee()


func can_rescue() -> bool:
	return is_active() and not manual and rescuing == null and state != State.PANIC and state != State.RETREATING \
		and not is_pinned() and suppression < 45.0 and throw_windup <= 0.0 and dazed_timer <= 0.0 \
		and not diving and morale > 35.0 and not hold_position and scavenge_from == null


## Medic: bandage a walking wounded comrade (heals up to his current max health).
func start_patch(w) -> bool:
	if not order_move(w.global_position, false, false):
		return false
	rescuing = w
	w.rescuer = self
	rescue_phase = "go"
	rescue_kind = "patch"
	battle.log_event("%s goes to bandage %s" % [display_name, w.display_name])
	return true


func start_rescue(d) -> bool:
	if not order_move(d.global_position, false, false):
		return false
	rescuing = d
	d.rescuer = self
	rescue_phase = "go"
	rescue_kind = "down"
	battle.log_event("%s runs to help %s" % [display_name, d.display_name])
	say("rescue", false)
	battle.request_covering_fire(team)
	return true


func _end_rescue() -> void:
	if rescuing != null and is_instance_valid(rescuing) and rescuing.rescuer == self:
		rescuing.rescuer = null
	rescuing = null
	rescue_phase = ""
	carrying = false


func _rescue_think(threats: Array) -> void:
	var ok: bool = is_instance_valid(rescuing) and (rescuing.state == State.DOWN if rescue_kind == "down" else rescuing.is_active())
	if not ok:
		_end_rescue()
		return
	var d: float = global_position.distance_to(rescuing.global_position)
	if rescue_kind == "patch":
		if rescue_phase == "go":
			if d < 1.4:
				stop()
				_begin_treatment()
			elif not is_moving() and not order_move(rescuing.global_position, false, false):
				_end_rescue()
		elif d > 2.2:
			_end_rescue()  # he walked off
		return
	if rescue_phase == "go":
		if d < 1.3:
			stop()
			# Safe already? Treat him where he lies. Otherwise drag him into cover.
			if threats.is_empty() or battle.cover.protection_at(rescuing.global_position, threats) >= 0.6:
				_begin_treatment()
				return
			var home := Vector3(home_x, 0.0, global_position.z)
			var center: Vector3 = global_position + (home - global_position).normalized() * 5.0
			var cp = battle.cover.find_cover(self, center, 10.0, threats, Vector3.ZERO, battle)
			if cp != null and cp.pos.distance_to(global_position) < 16.0 and move_to_cover(cp, false):
				rescue_phase = "drag"
				# Nobody is shooting: over the shoulders. Otherwise low, along the ground.
				carrying = suppression < 5.0 and battle.sim_time - last_suppressed_time > 5.0 and cp.pos.distance_to(global_position) > 5.0
				target = null
				suppress_pos = null
				_drag_prev = global_position
				_drag_dir = Vector3.ZERO
				battle.request_covering_fire(team)
				battle.log_event("%s drags %s to cover" % [display_name, rescuing.display_name])
			else:
				_begin_treatment()
		elif not is_moving():
			if not order_move(rescuing.global_position, false, false):
				_end_rescue()
	elif rescue_phase == "drag":
		if not is_moving():
			_begin_treatment()


func _begin_treatment() -> void:
	rescue_phase = "treat"
	treat_left = randf_range(7.0, 11.0)
	if rescue_kind == "patch":
		treat_left = randf_range(4.0, 6.0)
	if role == "medic":
		treat_left *= 0.5  # trained, with a proper kit
	if training == "first_aid":
		treat_left /= training_rate
	if inv.count("bandage") + rescuing.inv.count("bandage") <= 0:
		treat_left *= 2.0  # with strips torn from a shirt
	_treat_len = maxf(treat_left, 0.1)


## Called every physics frame: pull the wounded along, or count down the first aid.
func _update_rescue(delta: float) -> void:
	if rescuing == null or not is_instance_valid(rescuing):
		return
	if rescue_phase == "drag":
		# Walk backwards, pulling him by the shoulders: he trails behind, head first.
		var mv := global_position - _drag_prev
		mv.y = 0.0
		_drag_prev = global_position
		if mv.length() > 0.005:
			_drag_dir = mv.normalized()
		if _drag_dir == Vector3.ZERO:
			_drag_dir = -facing
		if carrying and last_suppressed_time > battle.sim_time - 1.0:
			carrying = false  # down with him
		if carrying:
			facing = _drag_dir
			rescuing.global_position = global_position
			rescuing.facing = _drag_dir.cross(Vector3.UP)
			return
		facing = -_drag_dir
		var p: Vector3 = global_position - _drag_dir * 0.95
		if battle.grid.is_walkable_world(p):
			rescuing.global_position = p
		rescuing.facing = -_drag_dir  # his collar towards the man who pulls
	elif rescue_phase == "treat":
		var to: Vector3 = rescuing.global_position - global_position
		to.y = 0.0
		if to.length() > 0.1:
			facing = to.normalized()
		treat_left -= delta
		for region in rescuing.open_wounds:
			rescuing.model.set_band(region, smoothstep(0.15, 0.85, 1.0 - treat_left / _treat_len))
		if treat_left <= 0.0:
			for region in rescuing.open_wounds.duplicate():
				rescuing._bind(region, self)
			model.add_gore(0.45)
			if rescue_kind == "patch":
				rescuing.health = rescuing.max_health
				rescuing.wounded = false
				battle.log_event("%s bandaged %s" % [display_name, rescuing.display_name])
			else:
				rescuing.recover()
				if battle.soldier_mode != null:
					battle.soldier_mode.on_recovered(rescuing, self)
				battle.log_event("%s patched up %s" % [display_name, rescuing.display_name])
			_end_rescue()


## Patched up: back in the fight, but weaker each time he goes down.
func recover() -> void:
	state = State.IDLE
	rescuer = null
	max_health = maxf(35.0, 100.0 - 30.0 * times_downed)
	health = max_health
	morale = minf(base_morale, 45.0)
	suppression = 30.0
	last_suppressed_time = battle.sim_time
	battle.stats["rescued"][team] += 1
	_set_cover(battle.cover.point_near(global_position))


func vet_level() -> int:
	if kills >= 7:
		return 3
	if kills >= 4:
		return 2
	if kills >= 2:
		return 1
	return 0


func set_manual(on: bool) -> void:
	manual = on
	manual_move_dir = Vector3.ZERO
	manual_sprint = false
	# Whatever he was in the middle of ends here, or he would stay frozen in it.
	if not busy() or on:
		act = ""
		model.drop_gestures()
	_once = ""
	_gait = []
	_pivoting = false
	_cur_vel_speed = 0.0
	_turn_v = 0.0
	_manual_twist = 0.0
	_manual_back = false
	_manual_way = facing
	_vault = {}
	_vault_cd = 0.0
	_previous_step = global_position
	pivot.position = _pivot_at
	if on:
		stop_digging()
		if flag_job != null:
			leave_flag()
		if rescuing != null:
			_end_rescue()
		lean = Vector3.ZERO
		_lean_goal = Vector3.ZERO
		lean_timer = 0.0
		look_t = 0.0
		target = null
		suppress_pos = null
		stop()
		if state == State.PANIC or state == State.RETREATING:
			state = State.IDLE


func manual_reload() -> void:
	var mag_sz: int = int(weapon.get("mag", 5))
	if reload_timer > 0.0 or ammo_mag >= mag_sz or ammo_reserve <= 0:
		return
	var vet_mult := 1.0 - float(vet_level()) * 0.08
	reload_timer = maxf(0.4, float(weapon.get("reload", 2.5)) * vet_mult)
	if battle != null and battle.sound != null:
		battle.sound.play_ui("breech", -8.0)


func manual_throw_grenade(aim: Vector3) -> bool:
	return start_throw(aim, true)


var _raise_t := -9.0     # since when he brings the weapon up to a shot the player asked for
var _raise_asked := -9.0


## How far the barrel, as it is drawn, points past a place (radians).
func barrel_off(aim: Vector3) -> float:
	var g = model.gun_mi if model != null else null
	if g == null or not is_instance_valid(g) or not g.is_inside_tree() or not g.visible:
		return 0.0
	var way: Vector3 = -(g.global_transform.basis.z as Vector3).normalized()
	var to: Vector3 = aim - g.global_position
	return way.angle_to(to) if to.length() > 1.0 else 0.0


## The weapon has to be up and on the mark before it goes off. A machine gun carried at the hip only has to face it.
func _on_mark(aim: Vector3) -> bool:
	var now: float = battle.sim_time
	if now - _raise_asked > 0.25:
		_raise_t = now
	_raise_asked = now
	if manual and battle.camera_rig != null and battle.camera_rig.first and manual_sight:
		return barrel_off(aim) < 0.32 or now - _raise_t > 0.45
	var close_parallax := manual and global_position.distance_to(aim) < 4.0
	var heavy: bool = String(weapon.get("type", "")) in ["mg", "atr"]
	var lim := 0.28 if close_parallax else (0.12 if heavy else 0.09)
	return barrel_off(aim) < lim or (now - _raise_t > 1.2 and barrel_off(aim) < 0.35)


func manual_fire_at(aim: Vector3, ads: bool) -> bool:
	if not is_active() or fire_cooldown > 0.0 or reload_timer > 0.0 or throw_windup > 0.0:
		return false
	if ammo_mag <= 0:
		if ammo_reserve > 0:
			manual_reload()
		return false
	if not _on_mark(aim):
		return false
	var spread := float(weapon.get("spread", 1.5)) * (0.38 if ads else 0.92)
	if role == "sniper" and ads:
		spread *= 0.25
	if posture == Posture.PRONE:
		spread *= 0.55
	elif posture == Posture.CROUCH:
		spread *= 0.78
	spread *= (1.0 - float(vet_level()) * 0.10)
	if manual_move_dir.length_squared() > 0.01:
		spread *= 1.85
	if battle.camera_rig != null and battle.camera_rig.drive == self:
		if battle.camera_rig.braced:
			spread *= 0.58
		if battle.camera_rig.hold_breath:
			spread *= 0.70
	if _needs_support() and not _supported():
		spread *= 4.5  # from the hip it makes noise and little else
	var origin := eye_position()
	# In 1st-person mode, align bullet origin vertically with the actual player eye/sights height (no 22cm mismatch over cover!).
	if battle.camera_rig != null and battle.camera_rig.first and battle.camera_rig.drive == self and battle.camera_rig.cam != null:
		var cam_p: Vector3 = battle.camera_rig.cam.global_position
		var cam_y := clampf(cam_p.y - 0.03, global_position.y + 0.26, global_position.y + 1.15)
		origin = Vector3(origin.x, cam_y, origin.z)
	var wtype := str(weapon.get("type", "rifle"))
	if wtype == "atr" and has_method("_fire_atr"):
		_fire_atr(origin, aim, spread)
	else:
		battle.fire_shot(self, origin, aim, spread)
	model.on_fire()
	ammo_mag -= 1
	last_fired_time = battle.sim_time
	fire_cooldown = float(weapon.get("interval", 0.9)) * (1.0 - float(vet_level()) * 0.06)
	battle.report_heard(1 - team, self)
	if ammo_mag <= 0 and ammo_reserve > 0:
		manual_reload()
	return true


## The camera that goes with him draws him where he is between two steps of the physics, or he would tremble.
var _previous_step := Vector3.INF


func render_position() -> Vector3:
	var now := global_position
	if not manual or _previous_step.distance_squared_to(now) > 0.25:
		return now
	return _previous_step.lerp(now, Engine.get_physics_interpolation_fraction())


func glide(at: Vector3) -> void:
	pivot.position = _pivot_at + (at - global_position).limit_length(0.5)


## Nothing solid between him and a place a step away. The bodies of walls, fences and trunks say so and not the
## squares of the grid, which are as wide as a door; so he goes in and out of houses like through any other gap.
func _way_is_clear(to: Vector3) -> bool:
	var way := (to - global_position) * Vector3(1.0, 0.0, 1.0)
	if battle.river != null and battle.river.water_over(battle.terrain, to.x, to.z) > 0.75 and battle.river.water_over(battle.terrain, to.x, to.z) > battle.river.water_over(battle.terrain, global_position.x, global_position.z):
		return false
	if way.length_squared() < 0.000001:
		return true
	way = way.normalized()
	var side := way.cross(Vector3.UP) * 0.17
	for h: float in ([0.42, 0.85] if posture != Posture.PRONE else [0.25]):
		for off: Vector3 in [Vector3.ZERO, side, -side]:
			if _wall_at(global_position + off, way, h, 0.3) != null:
				return false
	return true


## What stands in his way at that height: the hit, or null. A slope is no wall.
func _wall_at(from: Vector3, way: Vector3, h: float, reach: float):
	var a := Vector3(from.x, global_position.y + h, from.z)
	var q := PhysicsRayQueryParameters3D.create(a, a + way * reach, battle.MASK_WORLD | battle.MASK_TRUNKS, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return null if hit.is_empty() or (hit["normal"] as Vector3).y > 0.6 else hit


var _pivot_at := Vector3.ZERO
var _slow_ground := 0.0  # wading, or through standing wheat
var _vault: Dictionary = {}  # active committed vault state (both AI and player): {from, to, edge, normal, h, t, dur, kind}
var _vault_cd := 0.0


func is_vaulting() -> bool:
	return not _vault.is_empty()


func _start_vault(start_p: Vector3, end_p: Vector3, edge_world: Vector3, normal: Vector3, height: float, kind: String) -> void:
	var n := Vector3(normal.x, 0.0, normal.z)
	if n.length_squared() < 0.001:
		n = (end_p - start_p) * Vector3(1.0, 0.0, 1.0)
	n = n.normalized() if n.length_squared() > 0.001 else facing
	var span := Vector2(end_p.x - start_p.x, end_p.z - start_p.z).length()
	var dur := clampf(0.50 + height * 0.26 + span * 0.14, 0.56, 0.94)
	_vault = {
		"from": start_p,
		"to": end_p,
		"edge": edge_world,
		"normal": n,
		"h": clampf(height, 0.25, 1.25),
		"t": 0.0,
		"dur": dur,
		"kind": kind,
	}
	_cur_vel_speed = maxf(_cur_vel_speed, 1.4)
	if battle != null and battle.sound != null:
		battle.sound.foley("cloth", global_position, -3.0)


func _vault_xz_u(t: float) -> float:
	if t < 0.16:
		return lerpf(0.0, 0.14, smoothstep(0.0, 0.16, t))
	if t < 0.78:
		return lerpf(0.14, 0.90, smoothstep(0.16, 0.78, t))
	return lerpf(0.90, 1.0, smoothstep(0.78, 1.0, t))


func _vault_root_lift() -> float:
	if _vault.is_empty():
		return 0.0
	var t: float = float(_vault["t"])
	var edge: Vector3 = _vault["edge"]
	# Goldilocks apex: pelvis clears rail by ~22-26cm so tucked boots clear top stakes cleanly
	# while the extended left arm bears weight directly on the top rail (zero floating, zero clipping!).
	var clear_h := clampf(edge.y - global_position.y - 0.24, 0.24, 0.62)
	if str(_vault["kind"]) == "step":
		clear_h = clampf(clear_h * 0.62, 0.14, 0.34)
	if t < 0.16:
		return -0.04 * sin((t / 0.16) * PI)
	if t < 0.82:
		var u := clampf((t - 0.14) / 0.68, 0.0, 1.0)
		return clear_h * pow(sin(u * PI), 0.78)
	return -0.05 * sin(((t - 0.82) / 0.18) * PI)


func _step_vault(delta: float) -> void:
	if _vault.is_empty():
		return
	var t := minf(1.0, float(_vault["t"]) + delta / maxf(0.2, float(_vault["dur"])))
	_vault["t"] = t
	var u := _vault_xz_u(t)
	var from_p: Vector3 = _vault["from"]
	var to_p: Vector3 = _vault["to"]
	var at := from_p.lerp(to_p, u)
	global_position.x = at.x
	global_position.z = at.z
	var n: Vector3 = _vault["normal"]
	if n.length_squared() > 0.01:
		_turn_to(n, 11.0, delta)
	var span := Vector2(to_p.x - from_p.x, to_p.z - from_p.z).length()
	_cur_vel_speed = span / maxf(0.25, float(_vault["dur"]))
	velocity = n * _cur_vel_speed
	if t >= 1.0:
		_vault = {}
		_vault_cd = 0.45
		if battle != null and battle.sound != null:
			battle.sound.foley("cloth", global_position, -7.0)
		if not manual and not path.is_empty():
			# Skip waypoints left behind the obstacle so AI resumes running cleanly on the far side!
			while path_index < path.size() - 1:
				var wp: Vector3 = path[path_index]
				var d_wp := (wp - global_position) * Vector3(1.0, 0.0, 1.0)
				if d_wp.length() < 0.75 or d_wp.dot(n) < -0.15:
					path_index += 1
				else:
					break


## Over a low wall, sandbag, fence or window sill, if there is one in front of him and ground behind it.
func manual_vault() -> bool:
	if not _vault.is_empty() or posture == Posture.PRONE or throw_windup > 0.0 or not is_active():
		return false
	var way := manual_move_dir if manual_move_dir.length_squared() > 0.01 else manual_facing
	way = (way * Vector3(1.0, 0.0, 1.0)).normalized()
	if way.length_squared() < 0.001:
		way = facing
	var hit = null
	for h: float in [0.30, 0.55, 0.80]:
		hit = _wall_at(global_position, way, h, 1.15)
		if hit != null:
			break
	if hit != null:
		var top := 0.30
		var blocked_high := false
		for h: float in [0.42, 0.58, 0.74, 0.90, 1.04, 1.18]:
			if _wall_at(global_position, way, h, 1.55) != null:
				top = h
			else:
				break
		if _wall_at(global_position, way, 1.24, 1.45) != null and top >= 1.15:
			blocked_high = true
		if blocked_high:
			return false  # solid full wall: too high to vault
		var hn: Vector3 = -(hit["normal"] as Vector3)
		hn.y = 0.0
		var cross_dir := hn.normalized() if hn.length_squared() > 0.04 and hn.normalized().dot(way) > 0.3 else way
		var hit_pos: Vector3 = hit["position"]
		var near := Vector2(hit_pos.x - global_position.x, hit_pos.z - global_position.z).length()
		for beyond: float in [0.75, 1.05, 1.38, 1.65]:
			var to: Vector3 = battle.clamp_to_map(global_position + cross_dir * (near + beyond))
			to = battle.terrain.on_ground(to)
			var q := PhysicsPointQueryParameters3D.new()
			q.position = to + Vector3(0.0, 0.55, 0.0)
			q.collision_mask = battle.MASK_WORLD | battle.MASK_TRUNKS
			if absf(to.y - global_position.y) < 1.1 and get_world_3d().direct_space_state.intersect_point(q, 1).is_empty():
				var edge_world := Vector3(hit_pos.x, global_position.y + maxf(0.32, top - 0.05), hit_pos.z) + cross_dir * 0.12
				_start_vault(global_position, to, edge_world, cross_dir, top, "step" if top < 0.48 else "vault")
				return true
		return false
	# Fallback for non-solid fences (picket / pole / wire) registered on NavGrid
	var vinfo: Dictionary = battle.grid.vault_info(global_position + way * 0.55, way)
	if not vinfo.is_empty():
		var cross_dir: Vector3 = vinfo["normal"]
		var edge_world: Vector3 = vinfo["edge_world"]
		var span_to := float(vinfo["half_thick"]) + 0.65
		var to: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(Vector3(edge_world.x, 0.0, edge_world.z) + cross_dir * span_to))
		if absf(to.y - global_position.y) < 1.1:
			_start_vault(global_position, to, edge_world, cross_dir, float(vinfo["height"]), str(vinfo["kind"]))
			return true
	return false


## Under direct control he kneels by a wounded comrade. Moving off ends it.
## Whoever is still on his way to the wounded man leaves him to the player.
func _take_over(w) -> void:
	if w != null and is_instance_valid(w) and w.rescuer != null and w.rescuer != self and is_instance_valid(w.rescuer) and not w.rescuer.manual and w.rescuer.rescue_phase != "treat":
		w.rescuer._end_rescue()


func manual_treat(w) -> bool:
	_take_over(w)
	if not is_active() or w == null or not is_instance_valid(w) or w.rescuer != null and w.rescuer != self:
		return false
	rescuing = w
	w.rescuer = self
	rescue_kind = "down" if w.is_down() else "patch"
	_begin_treatment()
	return true


func manual_drag(w) -> bool:
	_take_over(w)
	if not is_active() or w == null or not is_instance_valid(w) or not w.is_down() or w.rescuer != null and w.rescuer != self:
		return false
	rescuing = w
	w.rescuer = self
	rescue_kind = "down"
	rescue_phase = "drag"
	carrying = false
	_drag_prev = global_position
	_drag_dir = Vector3.ZERO
	return true


## The player's own fire with a mortar: "" when the round is on its way, else what is missing.
func manual_mortar(at: Vector3) -> String:
	if mortar_setup < float(weapon.get("setup", 6.0)):
		return "The tube is not set up yet"
	if total_ammo() <= 0:
		return "No rounds left"
	if fire_cooldown > 0.0:
		return ""
	facing = ((at - global_position) * Vector3(1.0, 0.0, 1.0)).normalized()
	if mortar_mission == null or (mortar_mission as Vector3).distance_to(at) > 12.0:
		_mortar_adjust = 0  # a new place: the first round only shows where it falls
	mortar_mission = at
	if not _fire_mortar(at):
		return "Out of range"
	if ammo_mag > 0:
		ammo_mag -= 1
	else:
		ammo_reserve -= 1
	last_fired_time = battle.sim_time
	fire_cooldown = float(weapon["interval"])
	do_act("tube_load")
	act_t = act_secs * 0.38
	return ""


func manual_let_go() -> void:
	_end_rescue()


func _manual_update(delta: float, _now: float) -> void:
	fire_cooldown = maxf(0.0, fire_cooldown - delta)
	_vault_cd = maxf(0.0, _vault_cd - delta)
	if not _vault.is_empty():
		_step_vault(delta)
		return
	if rescuing != null:
		if not is_instance_valid(rescuing) or not rescuing.is_alive() or (rescue_kind == "down") != rescuing.is_down() \
				or rescue_phase == "treat" and manual_move_dir.length_squared() > 0.01 and treat_left < _treat_len - 0.4:
			_end_rescue()
		else:
			_update_rescue(delta)
			if rescue_phase == "treat":
				_cur_vel_speed = 0.0
				return
	if reload_timer > 0.0:
		reload_timer -= delta
		if reload_timer <= 0.0:
			var need: int = int(weapon.get("mag", 5)) - ammo_mag
			var take: int = mini(need, ammo_reserve)
			ammo_mag += take
			ammo_reserve -= take
	_gait = []
	var look := manual_facing.normalized() if manual_facing.length_squared() > 0.001 else facing
	var wants: bool = manual_move_dir.length_squared() > 0.001 and throw_windup <= 0.0
	var ready: bool = manual_ready()
	if ready:  # from where he stands to the mark, not the way the camera looks past his shoulder
		var mark := (manual_aim_point - global_position) * Vector3(1.0, 0.0, 1.0)
		if mark.length() > 1.0:
			look = mark.normalized()
	# He goes exactly where the keys say, from the first step. Weapon up he keeps his front to where he aims and
	# side-steps or walks backwards; otherwise he first swings round on the spot, then sets off.
	var goes := manual_move_dir.normalized() if wants else look
	var prone := posture == Posture.PRONE
	var side := look.signed_angle_to(goes, Vector3.UP) if wants else 0.0
	_manual_back = wants and (ready or prone) and absf(side) > (1.75 if not _manual_back else 1.45)
	var body := look
	if wants:
		body = -goes if _manual_back else goes
		if ready or prone:  # never further from his aim than the shoulders can make good
			body = look.rotated(Vector3.UP, clampf(look.signed_angle_to(body, Vector3.UP), -SIDE_STEP, SIDE_STEP))
	var off := facing.signed_angle_to(body, Vector3.UP)
	var swing := (13.0 if not prone else 4.0) * delta
	facing = facing.rotated(Vector3.UP, clampf(off * (1.0 - exp(-delta * 16.0)), -swing, swing)).normalized()
	_turn_v = 0.0
	off = absf(facing.signed_angle_to(body, Vector3.UP))
	# The shoulders make good what the drawn body is still short of: it turns slower than he decides to.
	var drawn: Vector3 = (-pivot.global_transform.basis.z * Vector3(1.0, 0.0, 1.0)).normalized()
	var short := drawn.signed_angle_to(look, Vector3.UP) if drawn.length_squared() > 0.5 else 0.0
	_manual_twist = lerp_angle(_manual_twist, clampf(short, -1.35, 1.35) if ready else 0.0, 1.0 - exp(-delta * 22.0))
	var top := 0.0
	if wants:
		if prone:
			top = SoldierMoveConfig.SPEED_PRONE * 1.25
		elif posture == Posture.CROUCH:
			top = SoldierMoveConfig.SPEED_CROUCH * 1.2
		elif ready and (manual_sight or not battle.camera_rig.first):
			top = SoldierMoveConfig.SPEED_SLOW_TACTICAL * 1.15
		else:
			top = SoldierMoveConfig.SPEED_SPRINT * 1.2 if manual_sprint and stamina > 0.05 else SoldierMoveConfig.SPEED_JOG * 1.15
		if wounded and _wound_region.begins_with("leg"):
			top = minf(top, SoldierMoveConfig.SPEED_LIMP)
		if rescuing != null:
			top = minf(top, 0.75)  # he has a man by the collar
		if _slow_ground > 0.0:
			top *= 1.0 - _slow_ground
		top *= clampf(1.6 - off * 1.5, 0.0, 1.0)  # still turning: no step yet
		if off > 1.0:
			_cur_vel_speed = minf(_cur_vel_speed, 0.6)  # a sharp turn costs him his run
	_cur_vel_speed = move_toward(_cur_vel_speed, top, (SoldierMoveConfig.ACCELERATION if top > _cur_vel_speed else SoldierMoveConfig.DECELERATION) * 1.8 * delta)
	var step := _gait_step(_cur_vel_speed, delta)
	if _manual_back and not _gait.is_empty():
		_gait[3] = 1.0 - float(_gait[3])
	if wants:
		_manual_way = goes
	if step > 0.0 and off < 1.05:
		var way := _manual_way  # letting go of the keys he runs out along the line he was on
		var candidates: Array[Vector3] = [way * step]
		# Smooth normal-based sliding along angled walls, fences and sandbags (never snags on diagonal geometry!)
		var wh = _wall_at(global_position, way, 0.55 if posture != Posture.PRONE else 0.25, 0.55)
		if wh != null:
			var wn: Vector3 = wh["normal"]
			wn.y = 0.0
			if wn.length_squared() > 0.01:
				wn = wn.normalized()
				var slid := way - wn * way.dot(wn)
				if slid.length_squared() > 0.04:
					candidates.append(slid.normalized() * step * slid.length())
		candidates.append(Vector3(way.x * step, 0.0, 0.0))
		candidates.append(Vector3(0.0, 0.0, way.z * step))
		for part: Vector3 in candidates:
			var next_p: Vector3 = battle.clamp_to_map(global_position + part)
			if part.length() > step * 0.18 and _way_is_clear(next_p):
				global_position.x = next_p.x
				global_position.z = next_p.z
				break
	velocity = _manual_way * _cur_vel_speed
	if wants:
		if state == State.IN_COVER:
			_set_cover(null)
		state = State.MOVING
	elif state == State.MOVING:
		state = State.IDLE


## Under direct control: weapon at the shoulder, because he aims or has just fired.
func manual_ready() -> bool:
	if reload_timer > 0.0 or throw_windup > 0.0:
		return false
	if battle.camera_rig.first and not manual_sprint and is_active() and not is_mortar():
		return true  # through his own eyes he wants to see what he holds
	return manual_sight or battle.sim_time - last_fired_time < 1.6 or battle.sim_time - _raise_asked < 0.25


func on_kill() -> void:
	var prev_v := vet_level()
	kills += 1
	battle.sound.shout("hit", self)
	morale = minf(100.0, morale + 6.0)
	var new_v := vet_level()
	if new_v > prev_v:
		experience = minf(1.0, experience + 0.14)
		base_morale = minf(100.0, base_morale + 5.0)
		morale = minf(100.0, morale + 12.0)
		var titles := ["", "★ VETERAN", "★★ HARDENED", "★★★ ELITE"]
		battle.log_event("%s promoted to %s (%d kills)" % [display_name, titles[new_v], kills])
		if battle != null and battle.overlay != null and battle.overlay.has_method("spawn_callout"):
			battle.overlay.spawn_callout(global_position + Vector3(0, 0.8, 0), titles[new_v], Color(0.96, 0.80, 0.30), 1.05, 2.8)


# ---------------------------------------------------------------- simulation

func _physics_process(delta: float) -> void:
	if manual:
		_previous_step = global_position
	if speech_label != null:
		_update_speech(delta)
	if state == State.DOWN:
		_process_down(delta)
		return
	if state == State.SURRENDERED:
		_surrender_t += delta
		_update_visuals()
		return
	if not is_active():
		return
	if riding_vehicle != null:
		if not is_instance_valid(riding_vehicle) or not riding_vehicle.is_active():
			riding_vehicle = null
			visible = true
			collision_layer = 2
			collision_mask = 1
		else:
			posture = Posture.CROUCH
			_cur_vel_speed = 0.0
			_move_speed = 0.0
			return  # the vehicle moves and draws him (VehicleRide.tick)
	if leaving != null:
		if is_instance_valid(leaving) and leaving.is_physics_processing() and leaving.ride.men.has(self):
			_cur_vel_speed = 0.0
			return
		leaving = null
		ride_p = {}
		ride_tilt = Basis.IDENTITY
	if board_target != null:
		if not is_instance_valid(board_target) or not board_target.can_board(self):
			board_target = null
		elif global_position.distance_to(board_target.global_position) <= 4.8:
			board_target.embark_soldier(self)
			return
		elif not is_moving() and not halted:
			order_move(board_target.global_position, false, false)
	if manned_gun != null:
		if not is_instance_valid(manned_gun) or not manned_gun.is_alive():
			manned_gun = null
		else:
			_step_dt = delta
			_gait = []
			suppression = maxf(0.0, suppression - 14.0 * delta)
			target = null
			if manned_gun.carried:
				posture = Posture.STAND
				if act != "":
					_update_act(delta)
				_move(delta)
				_snap_to_ground()
			else:
				act = ""
				_cur_vel_speed = gun_pace
				_gait_step(gun_pace, delta)
			_apply_shape()
			_update_visuals()
			return
	if crew_gun_target != null:
		if not is_instance_valid(crew_gun_target) or not crew_gun_target.is_alive() or crew_gun_target.crew_needed() <= 0:
			crew_gun_target = null
		elif global_position.distance_to(crew_gun_target.global_position) <= 3.8:
			crew_gun_target.assign_crewman(self)
			return
		elif not is_moving() and not halted:
			order_move(crew_gun_target.global_position, false, false)
	# In a big battle those far from the camera take every second or third step, a longer one.
	_saved += delta
	if battle.crowded and not manual and melee == null and not diving:
		var away: float = battle.eye.distance_squared_to(global_position)
		var every := 1 if away < FAR * FAR else (2 if away < FAR * FAR * 3.0 else 3)
		if every < 3 and away > 900.0 and not battle.on_screen(global_position):
			every = 3
		if every > 1 and (roundi(battle.sim_time * 30.0) + squad_index) % every != 0:
			return
	delta = _saved
	_step_dt = delta
	_saved = 0.0
	var now: float = battle.sim_time
	if now - last_suppressed_time > 0.7:
		suppression = maxf(0.0, suppression - 14.0 * delta * (training_rate if training == "steady" else 1.0))
	_update_morale(delta, now)
	_update_act(delta)
	_update_grenade_state(delta)
	if melee != null:
		melee.tick(self, delta)
	if melee != null:
		posture = Posture.STAND
		_cur_vel_speed = 0.0
		lean = Vector3.ZERO
		_body_h = move_toward(_body_h, _wanted_height(), 2.0 * delta)
		_snap_to_ground()
		_apply_shape()
		_update_visuals()
		return
	if manual:
		_manual_update(delta, now)
		if _vault.is_empty():
			_round_hulls(delta)
		_body_h = move_toward(_body_h, _wanted_height(), 1.6 * delta)  # he is as low a target as he looks
		_snap_to_ground()
		_apply_shape()
		_update_visuals()
		return
	_vault_cd = maxf(0.0, _vault_cd - delta)
	auto_cover_cooldown -= delta
	think_timer -= delta
	if think_timer <= 0.0:
		# Staggered AI time-slicing per soldier instance to prevent synchronized CPU spikes
		think_timer = 0.42 + float(get_instance_id() % 7) * 0.025
		_think(now)
		if _nearest_dist(battle.threat_positions(team)) < 110.0:
			_alert_until = now + 5.0
		_wall_pull = _muzzle_blocked()
	_grapple()
	_move(delta)
	if _vault.is_empty():
		_round_hulls(delta)
	_snap_to_ground()
	_update_rescue(delta)
	_update_dig(delta)
	_update_eng_job(delta)
	_update_flag(delta)
	_update_posture()
	if not _spading and not hauling and throw_windup <= 0.0 and dazed_timer <= 0.0 and rescue_phase != "drag" and rescue_phase != "treat" and not busy():
		_combat(delta, now)
	_update_look(delta)
	peek_rest -= delta
	_flinch_t = maxf(0.0, _flinch_t - delta)
	_slam_t = maxf(0.0, _slam_t - delta / 0.5)
	_smoke_cd = maxf(0.0, _smoke_cd - delta)
	if lean_timer > 0.0:
		lean_timer -= delta
		if lean_timer <= 0.0 or is_moving() or posture == Posture.PRONE:
			_end_peek()
	if peeking():
		_peek_t += delta
	if target != null or suppress_pos != null or peeking():
		_engaged_until = now + 4.0
	# Anchor prone soldiers firmly on the ground (zero lateral cover-lean sliding while lying flat).
	if posture == Posture.PRONE:
		_lean_goal = Vector3.ZERO
		lean = lean.move_toward(Vector3.ZERO, 6.0 * delta)
		_lean_v = 0.0
	else:
		# Controlled short step-out around cover corner (<= 0.34m) paired with real torso lean (no ice skating).
		var capped_goal := _lean_goal.limit_length(0.32)
		var way_left := lean.distance_to(capped_goal)
		var back := capped_goal == Vector3.ZERO
		_lean_v = move_toward(_lean_v, minf((LEAN_BACK if back else LEAN_SPEED) * 0.72, sqrt(2.0 * 4.5 * way_left)), (9.0 if back else 6.5) * delta)
		lean = lean.move_toward(capped_goal, maxf(_lean_v, 0.04) * delta)
	# Up and down with the weight of a man: from low to standing in about half a second.
	var h_left := _wanted_height() - _body_h
	_body_h_v = move_toward(_body_h_v, clampf(h_left * 9.0, -1.7, 1.25), 14.0 * delta)
	_body_h = move_toward(_body_h, _wanted_height(), absf(_body_h_v) * delta) if _body_h_v * h_left > 0.0 else _body_h
	_apply_shape()
	_update_visuals()


## Back behind the cover, and how long he stays there: fire keeps him down, experience gets him up.
func _end_peek() -> void:
	lean_timer = 0.0
	peek_stand = false
	_lean_goal = Vector3.ZERO
	peek_rest = randf_range(0.5, 1.1) * (1.3 - experience * 0.6) * (1.0 + suppression / 40.0)


func _begin_peek() -> void:
	look_t = 0.0
	_lean_goal = _lean_choice
	peek_stand = _stand_choice
	_peek_h = _peek_choice_h
	lean_timer = PEEK_MAX_S
	_peek_t = 0.0
	_peek_shots = 0
	var out := PEEK_RISE_S if _lean_goal == Vector3.ZERO else 0.25 + lean.distance_to(_lean_goal) / LEAN_SPEED
	aim_timer = out + float(weapon.get("aim", 0.5)) * 0.5 * (1.2 - experience * 0.5)
	burst_left = int(weapon["burst"])


func _update_morale(delta: float, now: float) -> void:
	if suppression > 50.0:
		morale -= 2.5 * delta * (suppression / 100.0) * (1.3 - experience * 0.6)
	elif suppression < 15.0 and now - last_suppressed_time > 4.0:
		var rate := 1.2
		if now >= _officer_look:  # no need to look round for him thirty times a second
			_officer_look = now + 0.6 + 0.05 * (squad_index % 8)
			_officer_by = battle.officer_near(self, 15.0)
		if _officer_by:
			rate += 2.0
		morale = minf(base_morale, morale + rate * delta)
	morale = clampf(morale, 0.0, 100.0)


func _think(now: float) -> void:
	var threats: Array = battle.threat_positions(team)
	if withdrawing:
		if not is_moving():
			_flee()
		return
	_measure_cover(threats)
	# Morale state machine.
	if state != State.PANIC and morale < 10.0:
		state = State.PANIC
		battle.log_event("%s panics and runs!" % display_name)
		say("panic", false)
		_flee()
	elif state == State.PANIC and morale >= 35.0 and total_ammo() > 0:
		state = State.IDLE
		stop()
		battle.log_event("%s regains his nerve" % display_name)
	elif state != State.PANIC and state != State.RETREATING and morale < 25.0:
		_enter_retreat(threats)
	elif state == State.RETREATING and morale >= 45.0:
		state = State.IDLE
	if total_ammo() <= 0 and draw_spare():
		battle.log_event("%s is out of rounds and draws the %s" % [display_name, weapon["name"]])
	if state == State.PANIC or state == State.RETREATING:
		if rescuing != null:
			_end_rescue()
	if state == State.PANIC:
		if not is_moving():
			_flee()
		return
	if _consider_surrender():
		return
	if rescuing != null:
		_rescue_think(threats)
		if rescue_phase == "go":
			_choose_target(threats)
		return
	if own_tank != null and board_target == null and state != State.RETREATING:
		if not is_instance_valid(own_tank) or not own_tank.can_recrew(self):
			own_tank = null
		elif _nearest_dist(threats) > 45.0 and suppression < 25.0 and not is_player_obedient(now) and order_move(own_tank.global_position, false, false):
			board_target = own_tank
			return
	_update_fear(now)
	_close_quarters(now)
	_meet(threats, now)
	# Dedicated Field Engineering orders (repair, mines, sandbags, supply, satchel): never hijack with auto-cover or tank hunt!
	if not eng_job.is_empty() or riding_vehicle != null or board_target != null or manned_gun != null or crew_gun_target != null:
		return
	# Explicit 1-click RESUPPLY / LOOT order from the player.
	if manual_loot_target != null:
		if not is_instance_valid(manual_loot_target) or not manual_loot_target.is_dead():
			manual_loot_target = null
		elif global_position.distance_to(manual_loot_target.global_position) < 1.7:
			stop()
			_loot_body_full(manual_loot_target)
			manual_loot_target = null
		elif not is_moving():
			if not order_move(manual_loot_target.global_position, false, true):
				manual_loot_target = null
		if manual_loot_target != null:
			_choose_target(threats)
			return
	# Low on ammo: take compatible rounds from the dead (same caliber only).
	if scavenge_from != null:
		if not is_instance_valid(scavenge_from) or scavenge_from.total_ammo() <= 0:
			scavenge_from = null
		elif global_position.distance_to(scavenge_from.global_position) < 1.3:
			_take_ammo(scavenge_from)
			scavenge_from = null
		elif not is_moving():
			if not order_move(scavenge_from.global_position, false, false):
				scavenge_from = null
		if scavenge_from != null:
			_choose_target(threats)
			return
	elif total_ammo() < int(weapon["mag"]) and not is_pinned() and not is_player_obedient(now):
		var body = battle.find_ammo_body(self, 18.0)
		if body != null and order_move(body.global_position, false, false):
			scavenge_from = body
			battle.log_event("%s is low on ammo, going for %s's rounds" % [display_name, body.display_name])
			say("low_ammo", false)
			return
		if total_ammo() == 0 and battle.find_ammo_body(self, 60.0) == null and battle.ai_led(self):
			# Nothing left to fight with: withdraw off the map.
			state = State.PANIC
			morale = minf(morale, 30.0)
			battle.log_event("%s is out of ammunition and withdraws" % display_name)
			_flee()
			return
	if throw_windup > 0.0 or dazed_timer > 0.0 or diving:
		return
	if act.begins_with("tie_"):
		if threats.is_empty() or _nearest_dist(threats) > 25.0:
			return
		_stop_tying()  # they are nearly on him
	if _avoid_tanks():
		return
	if _tend_wound(threats, now):
		return
	_tank_fear()
	if _tank_hunt():
		_choose_target(threats)
		return
	if _consider_grenade():
		return
	if role == "sniper" and _sniper_think(threats):
		return
	if is_moving() and _needs_support() and rescue_phase == "" and suppression < 40.0 and battle.ai_led(self):
		# The squad's machine gun does not walk past a good shot: down, and cover the others.
		for e in battle.visible_enemies(team):
			if global_position.distance_to(e.global_position) < 150.0 and _sees_part(_muzzle_h(POSTURE_HEIGHT[Posture.PRONE]), e):
				stop()
				_release(pending_cover)
				pending_cover = null
				break
	_open = [] if is_moving() or threats.is_empty() else _open_to(threats)
	# Smart soldiers: under fire in a bad spot, they find cover on their own.
	# Firm obedience: when following a recent player order, hold the assigned cover/position
	# (self-preservation: hit the dirt if caught in the open under fire, never wander off!).
	var obedient := is_player_obedient(now) and not halted and _resume == null
	if not is_moving() and not hold_position and not digging and flag_job == null and auto_cover_cooldown <= 0.0 and not threats.is_empty():
		var prot := protection_against(threats)
		var under_fire := now - last_suppressed_time < 3.0
		var open_to := _open
		if obedient:
			if current_cover() == null and under_fire and not open_to.is_empty():
				_flat_until = now + 5.0
		else:
			# A wall in front is worth nothing to a man being shot at from the side: what counts are
			# the enemies who have a clear line to him where he crouches.
			if not open_to.is_empty() and prot >= 0.45 and (under_fire or _nearest_dist(open_to) < 70.0):
				prot = 0.0
			var laid := _needs_support() and target != null and suppression < 40.0  # the gun is down and firing
			if prot < 0.45 and not laid and (under_fire or _nearest_dist(threats) < 50.0):
				auto_cover_cooldown = 5.0
				var against: Array = threats if open_to.is_empty() else open_to + open_to + threats
				var cp = battle.cover.find_cover(self, global_position, 10.0, against, Vector3.ZERO, battle)
				if (cp == null or cp.pos.distance_to(global_position) <= 0.6 or cp == cover_point) and under_fire and not open_to.is_empty():
					# Nothing here helps: look further off, away from the men who have him in their sights.
					var away := global_position - _centre(open_to)
					away.y = 0.0
					cp = battle.cover.find_cover(self, battle.clamp_to_map(global_position + away.normalized() * 9.0), 13.0, open_to, Vector3.ZERO, battle)
				if not open_to.is_empty() and under_fire and (cp == null or battle.cover.protection(cp, open_to) < 0.6):
					# Running from one bad place to another only gets him shot: down flat, and fire back.
					_flat_until = now + 5.0
				elif cp != null and cp.pos.distance_to(global_position) > 0.6:
					_shelter(cp)
			elif prot >= 0.45 and now - _blind_since > 7.0 and not is_pinned() and role != "medic":
				# Safe but useless: nothing to shoot at from here. Look for a spot with a view.
				auto_cover_cooldown = 6.0
				_blind_since = now
				var cp2 = battle.cover.find_cover(self, global_position, 3.0 if team == battle.player_team else 6.0, threats, Vector3.ZERO, battle, true)
				if cp2 != null and cp2.pos.distance_to(global_position) > 0.6:
					_shelter(cp2)
	_choose_target(threats)
	if target != null or suppress_pos != null or is_moving() or threats.is_empty():
		_blind_since = now
	if threats.is_empty():
		_idle_life(now)
	else:
		if act in RESTING:
			act = ""
		_try_bait(now, threats)


## Nothing going on: what a man does while he waits.
func _idle_life(now: float) -> void:
	rest_timer -= 0.45
	if rest_timer > 0.0 or act != "" or is_moving() or forced_posture == Posture.PRONE or suppression > 5.0 or now - last_suppressed_time < 10.0 \
			or reload_timer > 0.0 or rescue_phase != "" or is_mortar():
		return
	rest_timer = randf_range(7.0, 20.0)
	if stamina < 0.3 and posture == Posture.STAND:
		do_act("exhausted")
		return
	var w: int = int(battle.weather.preset) if battle.weather != null else 0
	var mate = null
	for f in battle.active_soldiers(team):
		if f != self and f.act == "" and not f.is_moving() and f.global_position.distance_to(global_position) < 2.4 and f.state != State.PANIC:
			mate = f
			break
	if role == "officer" and randf() < 0.5:
		do_act("binoculars", randf_range(6.0, 11.0))
	elif w >= 2 and randf() < 0.45:
		do_act("cold_hands" if randf() < 0.5 else "cold_shiver", randf_range(5.0, 9.0))
	elif mate != null and randf() < 0.6:
		var to: Vector3 = mate.global_position - global_position
		to.y = 0.0
		if to.length() > 0.1:
			facing = to.normalized()
			mate.facing = -facing
		var t := randf_range(6.0, 12.0)
		do_act("talk_a", t)
		mate.do_act("talk_b", t)
	elif current_cover() != null or posture == Posture.CROUCH:
		do_act(["sit_cover", "smoke_sit", "clean_rifle"][randi() % 3], randf_range(9.0, 18.0))
	elif randf() < 0.4:
		do_act("drink")


## An old trick: the helmet on the muzzle, slowly over the edge. Whoever shoots at it shows himself.
func _try_bait(now: float, threats: Array) -> void:
	if act != "" or experience < 0.55 or not hidden_by_cover() or _high_cover() or peeking() or target != null or is_pinned() \
			or now - last_suppressed_time > 12.0 or suppression > 30.0 or role == "medic" or _heavy_weapon() or randf() > 0.02:
		return
	do_act("helmet_bait")
	look_t = 0.0
	var spot := global_position + Vector3(0.0, _cover_top + 0.15, 0.0)
	for e in battle.active_soldiers(1 - team):
		if e.global_position.distance_to(global_position) > 130.0 or e.is_pinned() or e.is_moving() or e.reload_timer > 0.0 or e.ammo_mag <= 0 or e.role == "medic":
			continue
		if randf() < 0.75 - e.experience * 0.6 and battle.has_los(e.observer_eye(), spot):
			battle.fire_shot(e, e.eye_position(), spot, e._spread())
			e.model.on_fire()
			e.ammo_mag -= 1
			e.last_fired_time = now
			battle.report_heard(team, e)
			battle.log_event("%s falls for the helmet trick" % e.display_name)
			break


# ---------------------------------------------------------------- grenades

func can_throw_smoke() -> bool:
	return is_active() and smoke_grenades > 0 and throw_windup <= 0.0 and dazed_timer <= 0.0 \
		and state != State.PANIC and state != State.RETREATING


func start_smoke_throw(point: Vector3) -> bool:
	if not can_throw_smoke():
		return false
	if battle.plan_throw(self, point) < 0.0:
		return false
	stop()
	throw_item = "smoke_de" if str(faction.get("id", "de")) == "de" else "smoke_su"
	at_target = null
	throw_target = point
	throw_windup = 0.85 * (1.2 - experience * 0.4)
	throw_windup_total = throw_windup
	look_t = 0.0
	_throw_low = posture == Posture.PRONE
	var how := "throw_prone" if _throw_low else ("throw_cover" if current_cover() != null else "throw_stand")
	do_act(how, throw_windup / float(SoldierActs.T[how]["cue"]))
	var to := point - global_position
	to.y = 0.0
	if to.length() > 0.1:
		facing = to.normalized()
	return true


func can_throw_now() -> bool:
	return is_active() and grenades > 0 and throw_windup <= 0.0 and dazed_timer <= 0.0 \
		and state != State.PANIC and state != State.RETREATING


## Pull the pin and wind up. The grenade leaves the hand after a short delay.
func start_throw(point: Vector3, from_player: bool) -> bool:
	if not can_throw_now():
		return false
	if battle.plan_throw(self, point) < 0.0:
		return false
	stop()
	throw_target = point
	throw_windup = 0.9 * (1.2 - experience * 0.4)
	throw_windup_total = throw_windup
	if model != null:
		model.wear(_shown())
	look_t = 0.0
	_throw_low = forced_posture == Posture.PRONE
	var how := "throw_prone" if _throw_low else ("throw_cover" if current_cover() != null else "throw_stand")
	do_act(how, throw_windup / float(SoldierActs.T[how]["cue"]))
	var to := point - global_position
	to.y = 0.0
	if to.length() > 0.1:
		facing = to.normalized()
	if from_player:
		throw_cooldown = 2.0
	say("grenade_throw")
	return true


func _release_grenade() -> void:
	var d := global_position.distance_to(throw_target)
	var sigma := 0.4 + d * (0.075 - experience * 0.04)
	if is_pinned():
		sigma *= 1.6
	var pt: Vector3 = battle.clamp_to_map(throw_target + Vector3(randfn(0.0, sigma), 0.0, randfn(0.0, sigma)))
	var t: float = battle.plan_throw(self, pt)
	if t < 0.0:
		t = battle.plan_throw(self, throw_target)
		pt = throw_target
	if t < 0.0:
		t = 0.8 + d * 0.035  # something moved into the way: it will bounce off
	battle.spawn_grenade(self, pt, t)
	grenades -= 1
	throw_cooldown = randf_range(10.0, 16.0)


func _update_grenade_state(delta: float) -> void:
	throw_cooldown -= delta
	prone_timer = maxf(0.0, prone_timer - delta)
	if dazed_timer > 0.0:
		dazed_timer -= delta
		suppression = maxf(suppression, 40.0)
	if throw_windup > 0.0:
		throw_windup -= delta
		if throw_windup <= 0.0:
			if throw_item != "":
				_release_at()
			else:
				_release_grenade()
	if grenade_threat != null:
		if not is_instance_valid(grenade_threat) or not grenade_threat.is_live():
			grenade_threat = null
		else:
			grenade_react -= delta
			if grenade_react <= 0.0 and dazed_timer <= 0.0:
				var g = grenade_threat
				grenade_threat = null
				_react_to_grenade(g)


func notice_grenade(g) -> void:
	if not is_active():
		return
	if grenade_threat != null and is_instance_valid(grenade_threat) \
			and grenade_threat.global_position.distance_to(global_position) < g.global_position.distance_to(global_position):
		return
	grenade_threat = g
	grenade_react = randf_range(0.2, 0.6) * (1.4 - experience * 0.8)


func _react_to_grenade(g) -> void:
	var gp: Vector3 = g.global_position
	var d := global_position.distance_to(gp)
	if not g.get("shouted"):
		g.set("shouted", true)
		say("grenade_incoming")
	# Rarely, a cool-headed man grabs it and throws it back.
	if g.team != team and d < 2.4 and g.fuse > 1.8 and not g.thrown_back and state != State.PANIC \
			and throw_windup <= 0.0 and randf() < 0.12 + experience * 0.2:
		var to = null
		if g.thrower != null and is_instance_valid(g.thrower):
			to = g.thrower.global_position
		else:
			to = battle.latest_threat_pos(team, global_position, 25.0, 10.0)
		if to != null and global_position.distance_to(to) < 28.0:
			var sigma := 0.8 + global_position.distance_to(to) * 0.05
			g.rethrow(self, battle.clamp_to_map(to + Vector3(randfn(0.0, sigma), 0.0, randfn(0.0, sigma))))
			do_act("throw_back")
			act_t = act_secs * 0.2  # it is already leaving his hand
			battle.stats["throwbacks"][team] += 1
			battle.log_event("%s throws the grenade back!" % display_name)
			return
	if d > 8.0:
		prone_timer = maxf(prone_timer, minf(g.fuse + 0.4, 3.0))
		return
	# Already behind something solid? Just get down.
	if not battle.has_los_solid(gp + Vector3(0.0, 0.25, 0.0), aim_point()) and d > 2.0:
		prone_timer = maxf(prone_timer, g.fuse + 0.4)
		return
	# Dive away: prefer a spot the blast cannot see, otherwise the farthest one.
	var away := global_position - gp
	away.y = 0.0
	if away.length() < 0.05:
		away = Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1))
	away = away.normalized()
	var best = null
	var best_score := -INF
	for ang in [0.0, 0.6, -0.6, 1.2, -1.2]:
		for dist in [4.5, 3.0]:
			var p: Vector3 = global_position + away.rotated(Vector3.UP, ang) * dist
			if not battle.grid.is_walkable_world(p) or not battle.grid.segment_clear(global_position, p):
				continue
			var score := p.distance_to(gp)
			if not battle.has_los_solid(gp + Vector3(0.0, 0.25, 0.0), p + Vector3(0.0, 0.4, 0.0)):
				score += 10.0
			if score > best_score:
				best_score = score
				best = p
	if best != null:
		_keep_order()
	if best != null and order_move(best, false, false):
		diving = true
	else:
		prone_timer = maxf(prone_timer, g.fuse + 0.4)


## Snipers work alone: overwatch from cover behind the squad, and move after a few shots.
func _sniper_think(threats: Array) -> bool:
	relocate_timer -= 0.35
	if is_moving() or is_player_obedient(battle.sim_time):
		return false
	var must_move: bool = shots_since_move >= 3 and battle.sim_time - last_fired_time > 1.5
	if not must_move and (target != null or relocate_timer > 0.0):
		return false
	relocate_timer = randf_range(18.0, 26.0)
	var home := Vector3(home_x, 0.0, global_position.z)
	var center := Vector3.ZERO
	if not threats.is_empty():
		# 35-45 m back from the nearest known enemy, on our side.
		var t: Vector3 = threats[0]
		for q in threats:
			if global_position.distance_to(q) < global_position.distance_to(t):
				t = q
		var back: Vector3 = home - t
		back.y = 0.0
		center = t + back.normalized() * randf_range(35.0, 45.0) + Vector3(0.0, 0.0, randf_range(-8.0, 8.0))
	else:
		var friends: Array = battle.active_soldiers(team)
		var c := Vector3.ZERO
		for f in friends:
			c += f.global_position
		c /= maxf(1.0, friends.size())
		var back2: Vector3 = home - c
		back2.y = 0.0
		center = c + back2.normalized() * 10.0 if back2.length() > 1.0 else c
	center = battle.clamp_to_map(center)
	var cur = current_cover()
	var cp = battle.cover.find_cover(self, center, 12.0, threats, Vector3(battle.enemy_side_x(team), 0.0, 0.0), battle)
	if cp == null or cp == cur or cp.pos.distance_to(global_position) < 3.0:
		return false
	if move_to_cover(cp, false):
		if must_move:
			battle.log_event("%s changes position" % display_name)
		shots_since_move = 0
		return true
	return false


## AI: lob a grenade at enemies dug in behind cover, or bunched up.
func _consider_grenade() -> bool:
	if not roe_allows_fire(battle.sim_time):
		return false
	if grenades <= 0 or throw_cooldown > 0.0 or is_moving() or is_pinned() or not can_throw_now():
		return false
	if not battle.team_may_throw(team) or randf() > 0.3:
		return false
	var gd: Dictionary = battle.grenade_def_for(self)
	var max_r := float(gd.get("max_throw", 25.0)) - 2.0
	var best = null
	var best_score := 0.0
	for e in battle.active_soldiers(1 - team):
		var pos = null
		if battle.is_visible_to(team, e):
			pos = e.global_position
		elif battle.last_known[team].has(e) and battle.sim_time - battle.last_known[team][e]["time"] < 5.0:
			pos = battle.last_known[team][e]["pos"]
		if pos == null:
			continue
		var d := global_position.distance_to(pos)
		if d < 8.0 or d > max_r:
			continue
		var score := 0.0
		if battle.cover.protection_at(pos, [global_position]) > 0.4:
			score += 1.0
		if e != target:
			score += 0.5
		for o in battle.active_soldiers(1 - team):
			if o != e and o.global_position.distance_to(pos) < 4.0:
				score += 0.6
		if score < 1.0 or score <= best_score:
			continue
		if battle.friend_near(self, pos, 7.0):
			continue
		best = pos
		best_score = score
	if best == null:
		return false
	return start_throw(best, false)


# ---------------------------------------------------------------- against tanks

## Nothing else to shoot: aim at a tank's vision slits (or its commander's head).
## It cannot hurt the armour, but it blinds the crew and makes them button up.
func _tank_slit_target():
	if role == "medic" or role == "crew" or tank_hunt != null:
		return null
	if not (role == "mg" or role == "sniper" or squad_index % 2 == 0):
		return null
	if total_ammo() < int(weapon["mag"]) * 2:
		return null
	var rmax := 300.0 if role == "sniper" else 150.0
	var best = null
	var best_d := rmax
	for t in battle.visible_enemy_tanks(team):
		var d: float = global_position.distance_to(t.global_position)
		if d < best_d and battle.has_los(eye_position(), t.vision_target(global_position)):
			best_d = d
			best = t
	return best


## A tank rolling at us: jump out of its way.
func _avoid_tanks() -> bool:
	for t in battle.tanks:
		if not t.is_active() or absf(t.speed) < 0.6:
			continue
		var rel: Vector3 = global_position - t.global_position
		rel.y = 0.0
		var d := rel.length()
		if d > 10.0:
			continue
		var fwd: Vector3 = t.hull_forward() * signf(t.speed)
		fwd.y = 0.0
		fwd = fwd.normalized()
		var ahead := rel.dot(fwd)
		var lateral := absf(rel.dot(fwd.cross(Vector3.UP)))
		if ahead > 0.0 and lateral < float(t.def["width"]) * 0.5 * WorldMetrics.VEHICLE_SCALE + 1.5:
			var side: Vector3 = fwd.cross(Vector3.UP) * (1.0 if rel.dot(fwd.cross(Vector3.UP)) >= 0.0 else -1.0)
			for dist in [5.0, 3.5]:
				var p: Vector3 = global_position + side * dist
				if battle.grid.is_walkable_world(p) and battle.grid.segment_clear(global_position, p):
					_keep_order()
					if order_move(p, false, false):
						diving = true
						return true
	return false


## Tank terror: an enemy tank close by, and nothing to fight it with.
func _tank_fear() -> void:
	var t = battle.nearest_enemy_tank(team, global_position, 60.0)
	if t == null or at_count > 0 or is_atr():
		return
	var d: float = global_position.distance_to(t.global_position)
	var prot: float = battle.cover.protection(current_cover(), [t.global_position])
	if prot > 0.5:
		return
	morale -= (1.0 - d / 60.0) * 1.2 * (1.3 - experience * 0.6)
	if d < 30.0:
		add_suppression(5.0, t.global_position)


## Men with a bundle charge or Molotov go after enemy tanks within reach:
## they work around to the side or rear (away from the turret) and throw.
func _tank_hunt() -> bool:
	hunt_timer -= 0.35
	if not roe_allows_fire(battle.sim_time) or is_player_obedient(battle.sim_time):
		tank_hunt = null
		return false
	if at_count <= 0 or role == "crew" or state == State.PANIC or state == State.RETREATING or is_pinned() or morale < 35.0 or hold_position:
		tank_hunt = null
		return false
	var best = null
	var best_d := 95.0
	for t in battle.visible_enemy_tanks(team):
		if hunt_refused.has(t) and battle.sim_time < float(hunt_refused[t]):
			continue
		var d: float = global_position.distance_to(t.global_position)
		# Running across open ground at an escorted tank is suicide: wait for
		# it to come close, or go after it when its infantry is not around.
		if d > 65.0 and t != tank_hunt and _tank_escorted(t):
			continue
		if d < best_d:
			best_d = d
			best = t
	if best == null:
		tank_hunt = null
		return false
	if tank_hunt != best:
		# Not everyone has the nerve to go after a tank.
		if randf() > 0.3 + experience * 0.35 + (morale - 50.0) / 150.0:
			hunt_refused[best] = battle.sim_time + 15.0
			return false
		tank_hunt = best
		hunt_timer = 0.0
		var gd: Dictionary = battle.grenade_defs.get(at_item, {})
		battle.log_event("%s goes after %s with a %s" % [display_name, best.display_name, gd.get("name", at_item)])
		say("tank", false)
	var gd2: Dictionary = battle.grenade_defs.get(at_item, {})
	var rmax := float(gd2.get("max_throw", 12.0)) - 1.5
	var tp: Vector3 = best.global_position
	var d2 := global_position.distance_to(tp)
	# A steady man goes right up to a tank that stands still and lays the charge on it.
	var lay: bool = at_item != "molotov" and experience > 0.55 and absf(best.speed) < 0.3 and not _tank_escorted(best) and d2 < rmax + 6.0
	if lay and _charge_until < 0.0:
		_charge_until = battle.sim_time + 9.0
	lay = lay and battle.sim_time < _charge_until
	if d2 <= (float(best.def["width"]) * 0.5 * WorldMetrics.VEHICLE_SCALE + 2.2 if lay else rmax) and (lay or d2 >= 3.0) and battle.has_los(eye_position(), best.deck_point(), [best.get_rid()]):
		return _start_at_throw(best)
	# Close in on the blind side: freeze in cover while the turret looks our way,
	# and crawl the last stretch.
	var watching := _tank_watching(best)
	hunt_crawl = d2 < 45.0 and watching
	if watching and d2 < 70.0 and current_cover() != null and not is_moving():
		return true
	if hunt_timer <= 0.0 or not is_moving():
		hunt_timer = 2.5
		var tf: Vector3 = best.turret_forward()
		tf.y = 0.0
		tf = tf.normalized()
		var away := global_position - tp
		away.y = 0.0
		away = away.normalized()
		var side := tf.cross(Vector3.UP)
		if side.dot(away) < 0.0:
			side = -side
		var dir := (side + away - tf * 0.6).normalized()
		var goal: Vector3 = battle.clamp_to_map(tp + dir * (float(best.def["width"]) * 0.5 * WorldMetrics.VEHICLE_SCALE + 1.1 if lay else maxf(rmax - 4.0, 5.0)))
		if lay:
			order_move(goal, false, false)
			return true
		var cp = battle.cover.find_cover(self, goal, 5.0, [tp], tp, battle)
		if cp != null:
			move_to_cover(cp, false)
		else:
			order_move(goal, false, false)
	return true


func _tank_watching(t) -> bool:
	var to: Vector3 = global_position - t.global_position
	to.y = 0.0
	if to.length() < 0.5:
		return true
	to = to.normalized()
	var tf: Vector3 = t.turret_forward()
	tf.y = 0.0
	return tf.normalized().dot(to) > 0.75


func _tank_escorted(t) -> bool:
	for o in battle.visible_enemies(team):
		if o.has_method("is_tank"):
			continue
		if o.global_position.distance_to(t.global_position) < 30.0:
			return true
	return false


func _start_at_throw(t) -> bool:
	if throw_windup > 0.0 or dazed_timer > 0.0:
		return false
	stop()
	at_target = t
	throw_item = at_item
	throw_target = t.deck_point()
	throw_windup = 1.1 * (1.2 - experience * 0.4)
	_throw_low = false
	var laying: bool = at_item != "molotov" and global_position.distance_to(t.global_position) < float(t.def["width"]) * 0.5 * WorldMetrics.VEHICLE_SCALE + 2.3
	if laying:
		throw_windup = 1.7
	throw_windup_total = throw_windup
	var how := "place_charge" if laying else "throw_stand"
	do_act(how, throw_windup / float(SoldierActs.T[how]["cue"]))
	var to: Vector3 = t.global_position - global_position
	to.y = 0.0
	if to.length() > 0.1:
		facing = to.normalized()
	say("molotov" if at_item == "molotov" else "at_throw")
	return true


func _release_at() -> void:
	if throw_item.begins_with("smoke"):
		var aim_s := throw_target
		var fl_s: float = battle.plan_throw(self, aim_s)
		if fl_s < 0.0:
			fl_s = 1.15
		battle.spawn_grenade(self, aim_s, fl_s)
		battle.log_event("%s throws a %s" % [display_name, battle.grenade_defs.get(throw_item, {}).get("name", "smoke grenade")])
		smoke_grenades = maxi(0, smoke_grenades - 1)
		throw_item = ""
		throw_cooldown = 3.0
		return
	var t = at_target
	var aim := throw_target
	var d := global_position.distance_to(aim)
	var flight := 0.55 + d * 0.045
	if t != null and is_instance_valid(t):
		aim = t.deck_point() + t.hull_forward() * t.speed * flight * 0.8
		d = global_position.distance_to(aim)
	var sigma := 0.25 + d * (0.05 - experience * 0.025)
	if is_pinned():
		sigma *= 1.6
	aim += Vector3(randfn(0.0, sigma), 0.0, randfn(0.0, sigma))
	battle.spawn_at_item(self, throw_item, aim, flight)
	battle.log_event("%s throws a %s at %s" % [display_name, battle.grenade_defs.get(throw_item, {}).get("name", throw_item), t.display_name if t != null and is_instance_valid(t) else "the tank"])
	at_count -= 1
	throw_item = ""
	at_target = null
	throw_cooldown = randf_range(4.0, 7.0)
	if at_count <= 0:
		tank_hunt = null


func total_ammo() -> int:
	return ammo_mag + ammo_reserve


func ammo_type() -> String:
	return weapon.get("ammo", weapon.get("name", ""))


func _take_ammo(body) -> void:
	var cap := int(weapon["reserve"]) + int(weapon["mag"]) - total_ammo()
	var take := mini(cap, body.total_ammo())
	if take <= 0:
		return
	# The same cartridge may come in another magazine: the rounds are pressed out and loaded anew.
	take -= inv.add(_feed, take)
	if take <= 0:
		body.scavenged = true  # no room for any of it
		return
	var from_reserve := mini(take, body.ammo_reserve)
	body.ammo_reserve -= from_reserve
	body.ammo_mag -= take - from_reserve
	battle.log_event("%s takes %d rounds from %s" % [display_name, take, body.display_name])


## Full 1-click player RESUPPLY / LOOT from a fallen soldier: ammo, grenades, smoke, bandages.
func _loot_body_full(body) -> void:
	var got: Array[String] = []
	# 1. Compatible ammunition (or partial field resupply if matching caliber)
	if body.ammo_type() == ammo_type() and body.total_ammo() > 0:
		var before := total_ammo()
		_take_ammo(body)
		var delta_r := total_ammo() - before
		if delta_r > 0:
			got.append("+%d rds" % delta_r)
	# 2. Frag grenades (up to 3 total)
	for g_id in ["m24", "rgd33"]:
		while grenades < 3 and body.inv.count(g_id) > 0:
			if inv.add(g_id, 1) == 0:
				body.inv.take(g_id)
				got.append("+1 gren")
			else:
				break
	# 3. Smoke grenades (up to 2 total)
	if smoke_grenades < 2 and body.smoke_grenades > 0:
		var take_sm := mini(2 - smoke_grenades, body.smoke_grenades)
		smoke_grenades += take_sm
		body.smoke_grenades -= take_sm
		got.append("+%d smoke" % take_sm)
	# 4. Bandages (up to 3 total)
	while inv.count("bandage") < 3 and body.inv.count("bandage") > 0:
		if inv.add("bandage", 1) == 0:
			body.inv.take("bandage")
			got.append("+1 bandage")
		else:
			break
	if got.is_empty():
		battle.hud.flash(L.tf("%s found nothing usable on %s", [display_name, body.display_name]))
	else:
		var msg := "RESUPPLIED! (%s)" % ", ".join(got)
		battle.log_event("%s resupplies from %s: %s" % [display_name, body.display_name, ", ".join(got)])
		if battle.hud != null:
			battle.hud.flash("%s: %s" % [display_name, msg])
		if battle.sound != null:
			battle.sound.play_ui("order_confirm", -7.0)


func _enter_retreat(threats: Array) -> void:
	state = State.RETREATING
	battle.log_event("%s falls back" % display_name)
	say("retreat", false)
	var back := signf(home_x - global_position.x) * minf(35.0, absf(home_x - global_position.x))
	var goal: Vector3 = battle.clamp_to_map(Vector3(global_position.x + back, 0.0, global_position.z))
	var fallback := Vector3(battle.enemy_side_x(team), 0.0, global_position.z)
	var cp = battle.cover.find_cover(self, goal, 12.0, threats, fallback, battle)
	if cp != null:
		move_to_cover(cp, false)
	else:
		order_move(goal, true, false)


func _flee() -> void:
	var edge: float = -(battle.MAP_HALF - 0.5) if home_x < 0.0 else battle.MAP_HALF - 0.5
	order_move(Vector3(edge, 0.0, global_position.z), false, false)


func _centre(points: Array) -> Vector3:
	var c := Vector3.ZERO
	for p in points:
		c += p
	return c / maxf(1.0, points.size())


## The known enemies (of the five nearest) his cover does nothing against, and who have a clear
## line to him as he crouches. Those on the far side of his cover do not count: he ducks.
func _open_to(threats: Array) -> Array:
	var near: Array = threats.filter(func(p): return global_position.distance_to(p) < 120.0)
	near.sort_custom(func(a, b): return global_position.distance_squared_to(a) < global_position.distance_squared_to(b))
	var cp = current_cover()
	return near.slice(0, 5).filter(func(p):
		return battle.cover.protection(cp, [p]) < 0.6 \
			and battle.has_los_solid(p + Vector3(0.0, 1.0, 0.0), global_position + Vector3(0.0, 0.55, 0.0)))


## Nothing in front of him, and bullets about or an enemy near who could send some.
func _keeps_low() -> bool:
	return _cover_top <= 0.0 and _bare() and (battle.sim_time - last_suppressed_time < 5.0 or (not _open.is_empty() and _nearest_dist(_open) < 90.0))


## Nothing between him and somebody who could shoot him.
func _bare() -> bool:
	return current_cover() == null or not _open.is_empty()


func _nearest_dist(points: Array) -> float:
	var best := INF
	for p in points:
		best = minf(best, global_position.distance_to(p))
	return best


## The AT rifleman's tank: the nearest he can see in range, a flank or rear shot preferred.
func _atr_tank_target():
	var best = null
	var best_score := INF
	var eye := eye_position()
	for t in battle.visible_enemy_tanks(team):
		var d: float = global_position.distance_to(t.global_position)
		if d > float(weapon["range"]):
			continue
		var to: Vector3 = (global_position - t.global_position)
		to.y = 0.0
		var facing_us: float = t.hull_forward().dot(to.normalized())
		var score := d + facing_us * 80.0
		if t == focus_target:
			score -= 1000.0
		if score < best_score and battle.has_los(eye, t.aim_point(), [t.get_rid()]):
			best = t
			best_score = score
	return best


func _choose_target(threats: Array) -> void:
	if roe == Roe.HOLD and (focus_target == null or not is_instance_valid(focus_target) or not focus_target.is_active()):
		target = null
		suppress_pos = null
		return
	var best = null
	var rng := float(weapon["range"])
	var best_lean := Vector3.ZERO
	var best_stand := false
	var best_h := POSTURE_HEIGHT[Posture.STAND] as float
	var best_high := false
	if is_mortar():
		var mt = _mortar_target()
		if mt != target:
			_mortar_adjust = 0
		target = mt
		suppress_pos = null
		return
	if is_atr():
		var tk = _atr_tank_target()
		if tk != null:
			if tk != target:
				aim_timer = float(weapon.get("aim", 0.5)) * (1.2 - experience * 0.5)
				target = tk
			_lean_choice = Vector3.ZERO
			_stand_choice = false
			_heavy_spot(tk.global_position, func(from: Vector3) -> bool: return _own_cover_clear(from, _atr_aim(tk)))
			suppress_pos = null
			return
		# No tank: the big rifle takes the odd shot at men close by, but keeps half its
		# rounds for the tanks.
		if total_ammo() <= int(weapon["reserve"]) / 2:
			target = null
			suppress_pos = null
			return
		rng = minf(rng, 200.0)
	var list: Array = []
	for e in battle.visible_enemies(team):
		var d: float = global_position.distance_to(e.global_position)
		if d > rng or (e.melee != null and d > 2.0):  # locked with one of ours: nobody shoots into that
			continue
		var score := d
		if e == focus_target:
			score -= 1000.0
		if role == "sniper":
			if e.role == "officer":
				score -= 40.0
			elif e.role == "mg" or e.role == "sniper":
				score -= 30.0
		elif e.role == "mg":
			score -= 15.0
		elif e.role == "officer":
			score -= 8.0
		score += battle.cover.protection_at(e.global_position, [global_position]) * 20.0
		list.append([score, e])
	# The best first, and the first one he can hit it is. In a big battle he does not try them all.
	list.sort_custom(func(a, b): return a[0] < b[0])
	for it in (list.slice(0, 6) if battle.crowded else list):
		var e = it[1]
		if _can_hit(e):
			best = e
			best_lean = _lean_choice
			best_stand = _stand_choice
			best_h = _peek_choice_h
			best_high = _aim_high
			break
	if best == null:
		best = _tank_slit_target()
	if best != target:
		# Already up with the rifle on his shoulder, swinging to the next man is quicker.
		if target == null and best != null:
			battle.sound.shout("contact", self)
		target = best
		aim_timer = maxf(aim_timer, 0.3) if peeking() else float(weapon.get("aim", 0.5)) * (1.2 - experience * 0.5) * (0.6 if _from_hip() else 1.0)
		if best != null and not best.has_method("is_tank") and best.global_position.distance_to(global_position) < 8.0:
			aim_timer *= 0.6  # a few steps away he throws it up and fires
	_lean_choice = best_lean
	_stand_choice = best_stand
	_peek_choice_h = best_h
	_aim_high = best_high
	suppress_pos = null
	if target == null and not threats.is_empty():
		var max_age := 6.0 if role == "mg" else 4.0
		var want := (role == "mg" and total_ammo() > int(weapon["mag"])) or (randf() < 0.3 and ammo_reserve > int(weapon["reserve"]) / 2)
		if role == "sniper" or role == "medic" or is_atr():
			want = false  # snipers never give away their position on a guess
		elif battle.sim_time < battle.covering_fire_until[team] and ammo_reserve > 0:
			want = true  # a comrade is being dragged to safety: keep their heads down
			max_age = 12.0
		if want:
			var p = battle.latest_threat_pos(team, global_position, rng, max_age)
			if p != null and _can_suppress(p):
				suppress_pos = p


## Can this soldier get a line of fire on e? Tries leaning around a corner
## (high cover) or standing up to fire over a hedge/wall (low cover).
func _can_hit(e) -> bool:
	_lean_choice = Vector3.ZERO
	_stand_choice = false
	if _needs_support() and not is_moving():
		return _heavy_spot(e.global_position, func(from: Vector3) -> bool: return _sees_part(from, e))
	# Judge from where the rifle rests between shots. While he is up peeking he sees over his
	# cover, but he will be down again for the next shot and would fire into it.
	var eye := _rest_muzzle()
	if _sees_part(eye, e):
		return true
	if (posture == Posture.PRONE and not peek_stand) or is_moving():
		return false
	if (posture != Posture.STAND or peek_stand) and _keeps_low():
		# Up on one knee at most, never on his feet.
		if _sees_part(_muzzle_h(KNEEL_UP), e):
			_stand_choice = true
			_peek_choice_h = KNEEL_UP
			return true
	elif (posture != Posture.STAND or peek_stand) and _sees_part(_muzzle_h(POSTURE_HEIGHT[Posture.STAND]), e):
		_stand_choice = true
		_peek_choice_h = POSTURE_HEIGHT[Posture.STAND]
		# No higher than the rifle needs to clear the edge.
		var low := _cover_top + 0.07 + MUZZLE_DROP
		if _cover_top > 0.0 and low < _peek_choice_h and _sees_part(_muzzle_h(low), e):
			_peek_choice_h = low
		return true
	var dir: Vector3 = e.global_position - global_position
	dir.y = 0.0
	var perp := dir.normalized().cross(Vector3.UP)
	for off in [perp * 0.24, -perp * 0.24, perp * 0.34, -perp * 0.34]:
		if battle.grid.is_walkable_world(global_position + off) and _sees_part(eye + off, e):
			_lean_choice = off
			return true
	return false


## Machine guns and anti-tank rifles only fire resting on something.
func _needs_support() -> bool:
	return String(weapon.get("type", "")) in ["mg", "atr"]


## Down on its bipod, or its bipod on the edge of what he hides behind.
func _supported() -> bool:
	return (posture == Posture.PRONE and _body_h < 0.55) or (peeking() and peek_stand and _cover_top > 0.0)


## Where a heavy weapon can be laid with a line of fire: over his cover, lying down, or lying
## beside the corner.
func _heavy_spot(at: Vector3, clear: Callable) -> bool:
	var low := _cover_top + 0.07 + MUZZLE_DROP
	if _cover_top > 0.0 and low <= POSTURE_HEIGHT[Posture.STAND] and clear.call(_muzzle_h(low)):
		_stand_choice = true
		_peek_choice_h = low
		return true
	var from := _muzzle_h(POSTURE_HEIGHT[Posture.PRONE])
	if clear.call(from):
		return true
	var dir := at - global_position
	dir.y = 0.0
	var perp := dir.normalized().cross(Vector3.UP)
	for off in [perp * 0.24, -perp * 0.24, perp * 0.34, -perp * 0.34]:
		if battle.grid.is_walkable_world(global_position + off) and clear.call(from + off):
			_lean_choice = off
			return true
	return false


## A line of fire to his chest, or at least to his head.
func _sees_part(from: Vector3, e) -> bool:
	_aim_high = false
	if battle.has_los(from, e.aim_point()):
		return true
	_aim_high = battle.has_los(from, e.head_position())
	return _aim_high


## Where his shots leave from at a given height, before any lean.
func _muzzle_h(h: float) -> Vector3:
	return global_position + Vector3(0.0, maxf(h - 0.15, 0.35) - 0.1, 0.0)


## Same, for how he waits between shots.
func _rest_muzzle() -> Vector3:
	if posture == Posture.CROUCH or peek_stand:
		return _muzzle_h(POSTURE_HEIGHT[Posture.CROUCH] if _cover_top <= 0.0 else clampf(_cover_top - 0.05, 0.5, POSTURE_HEIGHT[Posture.CROUCH]))
	return _muzzle_h(POSTURE_HEIGHT[posture])


## Suppressive fire at a remembered spot: the far end may be behind the enemy's cover, but the
## first metres must be clear, or he only shoots up his own. Picks the peek that clears them.
func _can_suppress(p: Vector3) -> bool:
	_lean_choice = Vector3.ZERO
	_stand_choice = false
	var at := p + Vector3(0.0, 0.7, 0.0)
	if _needs_support() and not is_moving():
		return _heavy_spot(p, func(from: Vector3) -> bool: return _own_cover_clear(from, at))
	var rest := _rest_muzzle()
	if _own_cover_clear(rest, at):
		return true
	if (posture == Posture.PRONE and not peek_stand) or is_moving():
		return false
	if not _keeps_low() and _own_cover_clear(_muzzle_h(POSTURE_HEIGHT[Posture.STAND]), at):
		_stand_choice = true
		_peek_choice_h = POSTURE_HEIGHT[Posture.STAND]
		var low := _cover_top + 0.07 + MUZZLE_DROP
		if _cover_top > 0.0 and low < _peek_choice_h and _own_cover_clear(_muzzle_h(low), at):
			_peek_choice_h = low
		return true
	var dir := at - global_position
	dir.y = 0.0
	var perp := dir.normalized().cross(Vector3.UP) * 0.32
	for off in [perp, -perp]:
		if battle.grid.is_walkable_world(global_position + off) and _own_cover_clear(rest + off, at):
			_lean_choice = off
			return true
	return false


func _own_cover_clear(from: Vector3, at: Vector3) -> bool:
	return battle.has_los_solid(from, from + (at - from).limit_length(4.0))


var _reroute_after := 0.0


## Facing can drift off a smoothed route. Try the route tangent before
## replanning. Retain the order, queued moves and cover reservation.
func _advance(step: Vector3, tgt: Vector3) -> bool:
	var at := global_position
	var next := at + step
	if battle.grid.permits_step(at, next, tgt):
		global_position = next
		return true
	var direct := Vector3(tgt.x - at.x, 0.0, tgt.z - at.z).limit_length(step.length())
	if battle.grid.permits_step(at, at + direct, tgt):
		global_position = at + direct
		return true
	_once = ""
	_cur_vel_speed = 0.0
	if battle.sim_time >= _reroute_after and not path.is_empty():
		_reroute_after = battle.sim_time + 0.6 + float(get_instance_id() % 8) * 0.05
		var revised: PackedVector3Array = battle.grid.find_path(at, path[-1])
		if not revised.is_empty():
			path = revised
			path_index = 0
	return false


const HULL_GAP := 0.24   # his own half width, off the plates
var _hull_side := 0.0    # which way round he goes, and until when he sticks to it
var _hull_until := 0.0


## Nobody walks through a vehicle. The routes do not know where they stand, so at the plates he turns along
## them and round the nearer corner; one that rolls onto him slowly pushes him aside.
func _round_hulls(delta: float) -> void:
	if riding_vehicle != null or melee != null or state >= State.DEAD or battle.grid.is_vault(battle.grid.world_to_cell(global_position)):
		return
	for t in battle.tanks:
		if not is_instance_valid(t) or t == board_target or t.global_position.distance_squared_to(global_position) > 36.0:
			continue
		var fwd: Vector3 = (t.hull_forward() * Vector3(1.0, 0.0, 1.0)).normalized()
		var right := fwd.cross(Vector3.UP)
		var half := Vector2(float(t.def["width"]), float(t.def["length"])) * 0.5 * WorldMetrics.VEHICLE_SCALE + Vector2(HULL_GAP, HULL_GAP)
		var mine: Vector3 = global_position - t.global_position
		var at := Vector2(mine.dot(right), mine.dot(fwd))
		var walks := is_moving()
		if walks and absf(t.speed) < 0.3 and at.length() < half.length() + 1.0:
			# Sent to a place under it: next to it will do.
			var last: Vector3 = path[path.size() - 1] - t.global_position
			var goal := Vector2(last.dot(right), last.dot(fwd))
			if absf(goal.x) < half.x and absf(goal.y) < half.y:
				var out := _off_box(at, half + Vector2(0.04, 0.04))
				path[path.size() - 1] = t.global_position + right * out.x + fwd * out.y
				path[path.size() - 1].y = 0.0
		if absf(at.x) >= half.x or absf(at.y) >= half.y:
			continue
		var edge := _off_box(at, half)
		var push := edge - at
		var along := Vector2.ZERO
		if walks:
			var to: Vector3 = path[path_index] - t.global_position
			var goal2 := Vector2(to.dot(right), to.dot(fwd))
			var side_face := absf(push.x) > absf(push.y)  # he stands at its flank, not at the bow or stern
			var reach := half.y if side_face else half.x
			var here := edge.y if side_face else edge.x
			if battle.sim_time > _hull_until:
				var way := func(s: float) -> float:
					var corner := Vector2(edge.x, s * reach) if side_face else Vector2(s * reach, edge.y)
					return edge.distance_to(corner) + corner.distance_to(goal2)
				_hull_side = 1.0 if way.call(1.0) < way.call(-1.0) else -1.0
				_hull_until = battle.sim_time + 1.2
			if absf(here) < reach + 0.05:
				along = (Vector2(0.0, _hull_side) if side_face else Vector2(_hull_side, 0.0)) * maxf(_cur_vel_speed, 0.7) * delta
		var most := (3.0 if absf(t.speed) > 0.3 else 5.0) * delta + _cur_vel_speed * delta
		var shift := push.limit_length(most) + along
		var next: Vector3 = global_position + right * shift.x + fwd * shift.y
		if battle.grid.is_walkable_world(next) or not battle.grid.is_walkable_world(global_position):
			global_position.x = next.x
			global_position.z = next.z
			if walks and along != Vector2.ZERO:
				_turn_to((right * along.x + fwd * along.y).normalized(), SoldierMoveConfig.TURN_RUN * 1.4, delta)
		else:
			_hull_side = -_hull_side  # a wall there: the other way round


## The nearest place on the edge of a box round the middle, for a point inside it.
static func _off_box(at: Vector2, half: Vector2) -> Vector2:
	if half.x - absf(at.x) < half.y - absf(at.y):
		return Vector2(half.x if at.x >= 0.0 else -half.x, at.y)
	return Vector2(at.x, half.y if at.y >= 0.0 else -half.y)


## Shots have come close in the last moments.
func _shot_at() -> bool:
	return battle.sim_time - last_suppressed_time < 3.5 and state != State.PANIC and state != State.DOWN


## The way through fire: never straight for long. Every man weaves in his own time.
func _weave(dir: Vector3, left: float) -> Vector3:
	if left < 2.5 or not _shot_at() or posture != Posture.STAND or _cur_vel_speed < 1.2 or rescue_phase != "" or charging != null:
		return dir
	var t: float = battle.sim_time * (1.5 + 0.5 * _speed_jitter) + float(get_instance_id() % 628) * 0.01
	var bent := dir.rotated(Vector3.UP, 0.42 * clampf(2.0 * sin(t), -1.0, 1.0))
	return bent if battle.grid.is_walkable_world(global_position + bent * 0.9) else dir


## Mud and wet grass off the road, 0..1.
func _heavy_ground() -> float:
	if battle.weather == null or int(battle.weather.preset) != 3:
		return 0.0
	return lerpf(1.0, 0.25, clampf(battle.terrain.road_coverage(global_position.x, global_position.z), 0.0, 1.0))


## Seldom, and more so when spent, loaded, frightened or on wet ground: he goes down full length,
## lies a moment and picks himself up. The order stands.
func _may_fall(delta: float) -> bool:
	if _cur_vel_speed < 1.7 or act != "" or not _on_his_feet() or pending_cover != null and _left_to_go() < 4.0:
		return false
	var often := (1.0 + 1.5 * _tired() + burden() + 1.5 * _heavy_ground() + (0.8 if _shot_at() else 0.0)) / 520.0
	if randf() > often * delta:
		return false
	do_act("dive_cover", 1.15)
	_fell = true
	battle.sound.foley("bodyfall", global_position, -6.0)
	return true


func _left_to_go() -> float:
	return global_position.distance_to(path[path.size() - 1]) if not path.is_empty() else 0.0


## The last metre into cover, when it matters: on his knees behind a low wall, his back against a high one.
func _land_in_cover(left: float) -> void:
	if left > 1.5 or left < 0.6 or _cur_vel_speed < 1.5 or act != "" or pending_cover == null or posture != Posture.STAND or state == State.DOWN \
			or not _shot_at() and _nearest_dist(battle.threat_positions(team)) > 60.0:
		return
	if suppression > 48.0:
		do_act("dive_cover")
	elif not pending_cover.high.has(true):
		if experience > 0.35 or suppression > 15.0:
			do_act("slide_cover")


func _slam(cp) -> void:
	if cp == null or not cp.high.has(true) or act != "" or not (_shot_at() or suppression > 6.0) or state == State.PANIC:
		return
	_slam_t = 1.0
	battle.sound.foley("bodyfall", global_position, -11.0)
	battle.sound.foley("kit_de" if team == 0 else "kit_su", global_position, -6.0)


func _move(delta: float) -> void:
	_gait = []
	if not _vault.is_empty():
		_step_vault(delta)
		return
	if not is_moving() or dazed_timer > 0.0:
		_run_out(delta)
		return
	if _reaction_delay > 0.0:
		_reaction_delay -= delta
		return
	var climbing: bool = battle.grid.is_vault(battle.grid.world_to_cell(global_position))
	# Trigger committed physical fence/sandbag vault as the soldier reaches the obstacle rail!
	if _vault_cd <= 0.0 and posture != Posture.PRONE and state != State.DOWN and ride_p.is_empty() and path_index < path.size():
		var peek_to: Vector3 = (path[path_index] - global_position) * Vector3(1.0, 0.0, 1.0)
		if peek_to.length_squared() > 0.04:
			var move_d := peek_to.normalized()
			var vinfo: Dictionary = battle.grid.vault_info(global_position + move_d * 0.35, move_d)
			if vinfo.is_empty() and climbing:
				vinfo = battle.grid.vault_info(global_position, move_d)
			if not vinfo.is_empty():
				var vn: Vector3 = vinfo["normal"]
				var dist_e: float = float(vinfo["dist_edge"])
				if dist_e <= 0.44 and move_d.dot(vn) > 0.35:
					var edge_w: Vector3 = vinfo["edge_world"]
					var land_dist := float(vinfo["half_thick"]) + 0.58
					var land_p: Vector3 = battle.terrain.on_ground(battle.clamp_to_map(Vector3(edge_w.x, 0.0, edge_w.z) + vn * land_dist))
					if battle.grid.in_bounds(battle.grid.world_to_cell(land_p)) and absf(land_p.y - global_position.y) < 1.2:
						if not _boosted and suppression < 15.0 and state != State.PANIC:
							_boosted = true
							for f in battle.squad_members(team, squad_id):
								if f != self and not f.busy() and f.target == null and f.rescue_phase == "" and f.dazed_timer <= 0.0 and f.posture != Posture.PRONE \
										and f.global_position.distance_to(global_position) < 1.8 and not battle.grid.is_vault(battle.grid.world_to_cell(f.global_position)):
									f.do_act("boost")
									f.act_t = f.act_secs * 0.25
									f.facing = (global_position - f.global_position).normalized() * Vector3(1, 0, 1)
									break
						_start_vault(global_position, land_p, edge_w, vn, float(vinfo["height"]), str(vinfo["kind"]))
						_step_vault(delta)
						return
	if climbing and not _boosted:
		_boosted = true
		# A comrade close by gives him a leg up.
		if suppression < 15.0 and state != State.PANIC:
			for f in battle.squad_members(team, squad_id):
				if f != self and not f.busy() and f.target == null and f.rescue_phase == "" and f.dazed_timer <= 0.0 and f.posture != Posture.PRONE \
						and f.global_position.distance_to(global_position) < 1.8 and not battle.grid.is_vault(battle.grid.world_to_cell(f.global_position)):
					f.do_act("boost")
					f.act_t = f.act_secs * 0.25
					f.facing = (global_position - f.global_position).normalized() * Vector3(1, 0, 1)
					break
	elif not climbing:
		_boosted = false
	if busy() and not climbing:
		_run_out(delta * 1.6)
		return
	if (is_pinned() or battle.sim_time < frozen_until) and not diving and state != State.DOWN and not climbing:
		_run_out(delta * 1.6)
		return  # hit the dirt; the order resumes when suppression drops
	var held := _bounding
	_bounding = _my_bound()
	if held and not _bounding:
		_send_on()
	if _bounding:
		_run_out(delta * 1.6)
		return
	var tgt: Vector3 = path[path_index]
	var to := tgt - global_position
	to.y = 0.0
	var dist_to_wp := to.length()
	var is_final := (path_index >= path.size() - 1) and waypoints.is_empty()
	var dir := to / maxf(0.0001, dist_to_wp)
	if is_final:
		_land_in_cover(dist_to_wp)
	else:
		_may_fall(delta)
	if _once == "":
		dir = _weave(dir, dist_to_wp)
	if _once != "" and _captured(delta, tgt, dist_to_wp, is_final, dir):
		return
	# He goes where he looks. A small change of direction is a curve; for a big one he brakes, turns
	# on the spot and sets off again.
	var off := absf(facing.signed_angle_to(dir, Vector3.UP))
	var pivot_at := deg_to_rad(SoldierMoveConfig.PIVOT_ANGLE_DEG)
	var free_move: bool = climbing or diving or act in ON_THE_MOVE or rescue_phase == "drag"
	var rate := SoldierMoveConfig.TURN_SPOT if _cur_vel_speed < 0.3 else (SoldierMoveConfig.TURN_WALK if _cur_vel_speed < 1.1 else SoldierMoveConfig.TURN_RUN)
	if dist_to_wp > 0.05:
		_turn_to(dir, rate * (1.6 if free_move else 1.0), delta)
	if _pivoting:
		_pivoting = off > 0.35
	elif off > pivot_at and not free_move:
		_pivoting = true
	if _pivoting and off > 2.1 and _cur_vel_speed < 0.4 and _on_his_feet() and not free_move:
		_about_turn(dir)
		return
	if is_final and off < 0.3 and not free_move and _brake(dist_to_wp):
		return
	var top := _speed()
	var desired := 0.0 if _pivoting else top * lerpf(1.0, 0.5, clampf(off / pivot_at, 0.0, 1.0))
	if is_final and not free_move:
		# Brakes so that the last step ends on the spot.
		desired = minf(desired, maxf(0.22, sqrt(2.0 * SoldierMoveConfig.DECELERATION * 0.85 * dist_to_wp)))
	var gain := SoldierMoveConfig.ACCELERATION * (1.45 if free_move else 1.0)
	_cur_vel_speed = move_toward(_cur_vel_speed, desired, (gain if desired > _cur_vel_speed else SoldierMoveConfig.DECELERATION) * delta)
	var step := _cur_vel_speed * delta if (climbing or diving or act == "dive_cover" or act == "slide_cover" or act == "drop_in" or act == "climb_high") else _gait_step(_cur_vel_speed, delta)
	if diving:  # away from a grenade: he sprints, and throws himself down at the end
		if is_final and dist_to_wp < 1.6:
			if act != "dive_cover":
				do_act("dive_cover", 0.8)
		elif act not in ON_THE_MOVE:
			act = ""
			_gait_step(2.4, delta * 1.3)
	# Between the points of the route it is enough to pass close by; he is never set over onto one.
	if not is_final and path_index < path.size() - 1 and dist_to_wp <= maxf(step, 0.22 if off < 0.6 else 0.45):
		path_index += 1
		dist_to_wp = 1.0
	elif dist_to_wp <= maxf(step, 0.03 if is_final else 0.22):
		if not _advance(to, tgt):
			return
		path_index += 1
		if path_index >= path.size():
			_cur_vel_speed = 0.0
			_pivoting = false
			if watch_dir.length_squared() > 0.01 and target == null:
				facing = watch_dir.normalized()  # the body follows at its own pace, see _update_visuals
			_arrived()
		return
	var way := dir
	if not free_move and dist_to_wp > 0.35:
		# Braking for a sharp turn he runs on the way his feet point: a man does not slide sideways.
		var ahead := facing * maxf(step, 0.2)
		if battle.grid.is_walkable_world(global_position + ahead):
			way = facing
		elif off >= pivot_at:
			_cur_vel_speed = 0.0
			return
	_advance(way * step, tgt)


## Told to stop while on the move: anchored immediately when prone or pinned (zero belly-sliding!).
func _run_out(delta: float) -> void:
	_pivoting = false
	if _cur_vel_speed <= 0.0:
		_once = ""
		return
	if posture == Posture.PRONE or is_pinned() or state == State.DOWN:
		_cur_vel_speed = 0.0
		_once = ""
		return
	if _once.begins_with("turn"):
		_once = ""
	if _once == "":
		_brake(-1.0)
	if _once != "" and _on_his_feet():
		var go := _once_step(delta * 1.2)
		if battle.grid.is_walkable_world(global_position + facing * maxf(go, 0.2)):
			global_position += facing * go
		if _once_u >= 1.0:
			_once = ""
			_cur_vel_speed = 0.0
		return
	_once = ""
	_cur_vel_speed = maxf(0.0, _cur_vel_speed - SoldierMoveConfig.DECELERATION * 2.2 * delta)
	var step := _gait_step(_cur_vel_speed, delta)
	if state != State.DEAD and battle.grid.is_walkable_world(global_position + facing * maxf(step, 0.2)):
		global_position += facing * step


## Standing upright with sound legs and nothing else to do: only then the captured stop and turn fit.
func _on_his_feet() -> bool:
	return posture == Posture.STAND and act == "" and state != State.PANIC and state != State.DOWN and state != State.DEAD and rescue_phase == "" \
		and not (wounded and _wound_region.begins_with("leg"))


## Begins the captured stop when what it covers is what he has left to go, with the foot forward
## that the capture begins with. left < 0: told to halt, wherever he comes to a stand.
func _brake(left: float) -> bool:
	if _cur_vel_speed < 1.45 or not _on_his_feet() or _last_gait_time < battle.sim_time - 0.1:
		return false
	var m := ClipLibrary.move("stop")
	var k: float = left / (float(m["stride"]) * model.body_scale()) if left >= 0.0 else 1.0
	if k > 1.15 or k < 0.8:
		return false
	var a := absf(wrapf(_gait_phase - float(m["from"]), -0.5, 0.5))
	var b := absf(wrapf(_gait_phase - float(ClipLibrary.move("stop_m")["from"]), -0.5, 0.5))
	if minf(a, b) > 0.07 and k > 0.9 and left >= 0.0:
		return false  # another half step first
	_once = "stop" if a <= b else "stop_m"
	_once_u = 0.0
	_once_k = k
	return true


func _about_turn(dir: Vector3) -> void:
	_once_ang = facing.signed_angle_to(dir, Vector3.UP)
	if absf(_once_ang) > 2.9 and absf(_turn_v) > 0.2:
		_once_ang = absf(_once_ang) * signf(_turn_v)  # he goes on the way he has begun
	_once = "turn" if _once_ang > 0.0 else "turn_m"
	_once_u = 0.0
	_once_from = facing
	_cur_vel_speed = 0.0
	_turn_v = 0.0


## Plays on the captured movement and returns the metres it covers.
func _once_step(delta: float) -> float:
	var m := ClipLibrary.move(_once)
	var size: float = model.body_scale() * _once_k
	var was := _once_u
	var pace := 1.0
	if _once.begins_with("stop"):
		# It begins at the speed he comes with and slows down as the capture does.
		var own: float = (ClipLibrary.way(m, 0.05) / 0.05) / float(m["cycle"]) * size
		pace = lerpf(clampf(_cur_vel_speed / own, 0.8, 1.45) if was == 0.0 else _once_pace, 1.1, smoothstep(0.0, 0.6, was))
		if was == 0.0:
			_once_pace = pace
	else:
		pace = SoldierMoveConfig.ABOUT_TURN_PACE
	_once_u = minf(1.0, was + delta * pace / float(m["cycle"]))
	var step := (ClipLibrary.way(m, _once_u) - ClipLibrary.way(m, was)) * size
	_cur_vel_speed = step / maxf(delta, 0.001)
	_gait = [_once, _once, 0.0, minf(_once_u, 0.999), 1.0]
	return step

var _once_pace := 1.0


## One tick of a captured stop or turn. false: it no longer fits, he goes on as usual.
func _captured(delta: float, tgt: Vector3, left: float, is_final: bool, dir: Vector3) -> bool:
	if not _on_his_feet():
		_once = ""
		return false
	if _once.begins_with("turn"):
		if absf(wrapf(_once_from.signed_angle_to(dir, Vector3.UP) - _once_ang, -PI, PI)) > 0.6:
			_once = ""  # sent somewhere else meanwhile
			return false
		_once_step(delta)
		_cur_vel_speed = 0.0
		facing = _once_from.rotated(Vector3.UP, _once_ang * ClipLibrary.turned(ClipLibrary.move(_once), _once_u)).normalized()
		if _once_u >= 1.0:
			_once = ""
			_pivoting = false
		return true
	var m := ClipLibrary.move(_once)
	var rest: float = (float(m["stride"]) - ClipLibrary.way(m, _once_u)) * model.body_scale() * _once_k
	if not is_final or absf(rest - left) > 0.25:
		_once = ""
		return false
	_turn_to(dir, SoldierMoveConfig.TURN_RUN, delta)
	var step := _once_step(delta)
	if _once_u >= 1.0 or left <= step:
		if not _advance(dir * left, tgt):
			return true
		_once = ""
		path_index += 1
		_cur_vel_speed = 0.0
		if watch_dir.length_squared() > 0.01 and target == null:
			facing = watch_dir.normalized()
		_arrived()
		return true
	_advance(dir * step, tgt)
	return true


## Turns towards dir: the turn builds up and eases off, never at once.
func _turn_to(dir: Vector3, rate: float, delta: float) -> void:
	var a := facing.signed_angle_to(dir, Vector3.UP)
	if absf(a) > 2.7 and absf(_turn_v) > 0.2 and signf(a) != signf(_turn_v):
		a -= signf(a) * TAU  # straight behind him either way will do: he keeps to the one he has begun
	var want := clampf(a * 7.0, -rate, rate)
	_turn_v = move_toward(_turn_v, want, SoldierMoveConfig.TURN_GAIN * delta)
	var turn := _turn_v * delta
	if absf(turn) >= absf(a):
		turn = a
		_turn_v = 0.0
	facing = facing.rotated(Vector3.UP, turn).normalized()


## Whose way of walking and running he has (tools/retarget_clips.py, OTHERS). Each man keeps to his own,
## now and then he sets off differently. All of them run straight ("sprint:c", bent low, looked crooked and is out).
const GAITS := {"walk": ["walk", "walk:b", "walk:c", "walk:d"], "run": ["run", "run:b", "run:bm", "run:c", "run:cm", "run:d", "run:dm"],
	"sprint": ["sprint", "sprint:b", "sprint:bm"], "crouch_walk": ["crouch_walk", "crouch_walk:b"]}
var _own := {}


func _roll_gaits() -> void:
	for k in GAITS:
		var of: Array = GAITS[k]
		var n: int = (int(model._seed) >> 5) + k.length() * 3
		_own[k] = of[posmod(n, of.size())] if randf() < 0.7 else of[randi() % of.size()]


func _own_gait(k: String) -> String:
	if _own.is_empty():
		_roll_gaits()
	return _own[k]


## The captured steps he uses at this speed: [slower, faster, share of the faster].
func _pick_gait(v: float) -> Array:
	if state == State.DOWN:
		return ["crawl_hurt", "crawl_hurt", 0.0]
	if rescue_phase == "drag" and not carrying:
		return ["drag_backward", "drag_backward", 0.0]
	if posture == Posture.PRONE:
		return ["crawl", "crawl", 0.0]
	if wounded and _wound_region.begins_with("leg"):
		# He spares the leg that is hurt. (Bent double, "limp:b", he looked crooked: out at the user's wish.)
		var bad := "limp" if _wound_region == "leg_l" else "limp:m"
		return [bad, bad, 0.0]
	if diving:
		return [_own_gait("run"), _own_gait("sprint"), 1.0]
	if posture == Posture.CROUCH and rescue_phase != "drag":
		# Real walking strides on bent knees (SoldierModel._stoop); the captured crouch only shuffled.
		var low := _own_gait("walk")
		return [low, low, 0.0]
	if v < 1.7:
		return [_own_gait("walk"), _own_gait("run"), smoothstep(1.06, 1.5, v)]
	return [_own_gait("run"), _own_gait("sprint"), smoothstep(2.35, 2.75, v)]


## The highest step rate of a gait, compared with its capture. A man with a shorter stride may step faster.
func _top_rate(name: String) -> float:
	var k := ClipLibrary.kind(name)
	var base: float = SoldierMoveConfig.GAIT_RATE[k]
	if name == k:
		return base
	return maxf(base * float(ClipLibrary.move(name)["cycle"]) / float(ClipLibrary.move(k)["cycle"]), 1.25)


## Takes him forward by what his steps cover: the animation moves the man. Returns the metres and
## leaves what the body has to show in _gait: [slower, faster, share, phase, size of the steps].
func _gait_step(v: float, delta: float) -> float:
	if v < 0.02:
		return 0.0
	if _last_gait_time < battle.sim_time - 0.2:
		_roll_gaits()
	var g := _pick_gait(v)
	var a := ClipLibrary.move(g[0])
	var b := ClipLibrary.move(g[1])
	var w: float = g[2]
	var size: float = model.body_scale()
	var stride := lerpf(a["stride"], b["stride"], w) * size
	var hz := 1.0 / lerpf(a["cycle"], b["cycle"], w)
	var most: float = lerpf(_top_rate(g[0]), _top_rate(g[1]), w)
	var rate := clampf(v / (stride * hz), SoldierMoveConfig.GAIT_SLOWEST, most)
	var amp := clampf(v / (stride * hz * rate), 0.12, 1.0)
	if _last_gait_time < battle.sim_time - 0.2:
		_gait_phase = 0.2 if randf() < 0.5 else 0.7  # from standing: one foot under him, the other goes first
	_last_gait_time = battle.sim_time
	var u := _gait_phase + hz * rate * delta
	var step := amp * size * lerpf(ClipLibrary.way(a, u) - ClipLibrary.way(a, _gait_phase), ClipLibrary.way(b, u) - ClipLibrary.way(b, _gait_phase), w)
	_gait_phase = fposmod(u, 1.0)
	_gait = [g[0], g[1], w, _gait_phase, amp]
	# Keep the stride and cadence, but don't transfer individual footfalls to the player's camera.
	if manual:
		return stride * hz * rate * amp * delta
	return maxf(step, 0.0)


func _snap_to_ground() -> void:
	global_position.y = battle.terrain.h(global_position)
	_pit = null if battle.terrain.dug.is_empty() else battle.foxholes.at(global_position)
	if not battle.terrain.dug.is_empty() and battle.foxholes.at(global_position, Foxholes.OUT_R) != null:
		_last_ground.clear()  # in and out of a foxhole is just a step
		return
	if not is_moving() or state == State.DOWN or state == State.PANIC:
		_last_ground.clear()
		return
	# Down into a trench or crater, or up out of it: half a metre within a step or two.
	_last_ground.append(global_position.y)
	if _last_ground.size() > 14:
		var drop: float = float(_last_ground.pop_front()) - global_position.y
		if absf(drop) > 0.5 and act == "" and posture != Posture.PRONE and rescue_phase == "":
			do_act("drop_in" if drop > 0.0 else "climb_high", 0.95)
			_last_ground.clear()
	if act == "" and battle.structures != null and int(battle.sim_time * 30.0) % 6 == squad_index % 6:
		var b = battle.structures.building_at(global_position)
		if b != _in_house:
			_in_house = b
			if b != null and b.has_interior and rescue_phase == "" and not b.has_meta("entered"):
				b.set_meta("entered", true)  # the first man in does it with his boot
				do_act("kick_door")
				battle.sound.play("door", global_position, 2.0)


## Assault: with an enemy in sight the two halves of the squad take turns, one fires while the
## other runs. The last few metres are run by all.
##
## Under fire anybody goes in short bounds: of two men one is down and fires while the other runs.
func _my_bound() -> bool:
	if move_mode != "assault" and move_mode != "sprint" and _shot_at() and target != null and is_instance_valid(target) and state <= State.IN_COVER and not diving \
			and rescue_phase == "" and charging == null and _left_to_go() > 6.0 and not halted and role != "medic" and not _heavy_weapon() \
			and global_position.distance_to(target.global_position) > 12.0:
		return fmod(battle.sim_time + 0.7 * float(squad_index / 2) + (2.6 if squad_index % 2 == 1 else 0.0), 5.2) < 2.6
	if move_mode != "assault" or state == State.DOWN or state == State.PANIC or diving or rescue_phase != "" or target == null or not is_instance_valid(target):
		return false
	return global_position.distance_to(target.global_position) > 12.0 and fmod(battle.sim_time + (3.5 if squad_index % 2 == 1 else 0.0), 7.0) < 3.5


## Falling back because his nerve is going, or because the battle is lost.
func _runs_for_it() -> bool:
	return state == State.RETREATING or withdrawing and state in [State.IDLE, State.MOVING, State.IN_COVER]


func _speed() -> float:
	if battle.grid.is_vault(battle.grid.world_to_cell(global_position)):
		return 1.2  # climbing over a low wall
	if diving:
		return 5.0
	if state == State.DOWN:
		return SoldierMoveConfig.SPEED_CRAWL_HURT
	if rescue_phase == "drag":
		return SoldierMoveConfig.SPEED_CARRY if carrying else SoldierMoveConfig.SPEED_DRAG
	if wounded and _wound_region.begins_with("leg") and posture == Posture.STAND:
		return SoldierMoveConfig.SPEED_LIMP
	if state == State.PANIC:
		return SoldierMoveConfig.SPEED_SPRINT * 0.95
	var v: float = POSTURE_SPEED[posture]
	if move_mode == "sprint" or charging != null:
		v = SoldierMoveConfig.SPEED_SPRINT
	elif move_mode == "tactical":
		v = SoldierMoveConfig.SPEED_SLOW_TACTICAL
	else:
		v = minf(v, SoldierMoveConfig.SPEED_JOG)
	if _shot_at() and posture == Posture.STAND and move_mode != "tactical" and stamina > 0.25:
		v = lerpf(v, SoldierMoveConfig.SPEED_SPRINT, 0.7)  # nobody jogs with bullets about his ears
	if _runs_for_it() and posture == Posture.STAND:
		v = SoldierMoveConfig.SPEED_SPRINT
	v *= _speed_jitter * (1.0 - 0.35 * burden()) * (1.0 - 0.22 * _tired()) * (1.0 - 0.13 * _heavy_ground())
	if act == "slide_cover":
		v = minf(v, 2.6 * (1.0 - clampf(act_t / 0.9, 0.0, 0.85)))
	if wounded:
		v *= 0.6
	if not battle.terrain.SWAMPS.is_empty() and battle.terrain.zone_at(global_position.x, global_position.z) == "swamp":
		v *= 0.55  # knee-deep in the bog
	if "river" in battle and battle.river != null and battle.river.water_state_at(global_position.x, global_position.z) == "ford":
		v *= 0.60  # wading through shallow rocky river ford
	return v


## Jumping aside (a tank, a grenade) must not cancel where he was going: the
## destination goes back on the route and he carries on once he is up again.
func _keep_order() -> void:
	if is_moving() and not diving:
		var dest: Vector3 = pending_cover.pos if pending_cover != null else path[path.size() - 1]
		if waypoints.is_empty() or (waypoints[0] as Vector3).distance_to(dest) > 0.5:
			waypoints.push_front(dest)


func _arrived() -> void:
	var back = _resume
	stop()
	_resume = back
	if diving:
		diving = false
		prone_timer = 2.0
	if state == State.PANIC:
		waypoints.clear()
		if absf(global_position.x) > battle.MAP_HALF - 2.5:
			_flee_out()
		return
	if not waypoints.is_empty() and state != State.DOWN and state != State.SURRENDERED:
		var nxt: Vector3 = waypoints.pop_front()
		# Only the last point of the route ends in cover; on the way they keep moving.
		if order_move(nxt, waypoints.is_empty(), true):
			return
	var cp = null
	if pending_cover != null and global_position.distance_to(pending_cover.pos) < 0.8:
		cp = pending_cover
	elif take_cover_on_arrival:
		take_cover_on_arrival = false
		var threats: Array = battle.threat_positions(team)
		var fallback := Vector3(battle.enemy_side_x(team), 0.0, global_position.z)
		cp = battle.cover.find_cover(self, global_position, 5.0, threats, fallback, battle)
		if cp != null and cp.pos.distance_to(global_position) > 0.6:
			_shelter(cp)
			return
	_release(pending_cover)
	pending_cover = null
	_set_cover(cp if cp != null else battle.cover.point_near(global_position))
	_slam(cp)
	if not battle.ai_led(self) and battle.sim_time < player_order_lock_until + 5.0:
		player_order_lock_until = maxf(player_order_lock_until, battle.sim_time + 35.0)
	if dig_there:
		dig_there = false
		if cp == null and not digging:
			order_dig(true)


## Your turn: the man beside him claps him on the shoulder.
func _send_on() -> void:
	var m = _beside(1.7)
	if m != null and m.reload_timer <= 0.0:
		m.do_act("tap_shoulder")
		battle.sound.foley("cloth", global_position, -8.0)


## A comrade within reach who has his hands and his head free.
func _beside(reach: float):
	for f in battle.squad_members(team, squad_id):
		if f != self and f.is_active() and f.act == "" and f.state <= State.IN_COVER and not f.is_pinned() and f.rescue_phase == "" \
				and f.posture != Posture.PRONE and not (f.is_moving() and not f._bounding) and f.global_position.distance_to(global_position) < reach:
			return f
	return null


## What fear does to him, asked now and then: a green man freezes and hears nothing; somebody who
## keeps his head shakes him out of it.
func _update_fear(now: float) -> void:
	if now < frozen_until:
		var m = _beside(2.2)
		if m != null and m.suppression < 40.0 and randf() < 0.35:
			m.do_act("tap_shoulder")
			frozen_until = now + 0.6
			suppression = maxf(0.0, suppression - 22.0)
			morale = minf(100.0, morale + 6.0)
		return
	if state > State.IN_COVER or melee != null or charging != null or act != "" or role in ["officer", "medic"] or diving or rescue_phase != "" or now < _calm_until:
		return
	if suppression > 45.0 and morale < 55.0 and randf() < 0.10 * (1.1 - experience):
		frozen_until = now + randf_range(2.5, 6.0)
		_calm_until = now + 40.0


func _set_cover(cp) -> void:
	if cover_point != null and cover_point != cp:
		_release(cover_point)
	cover_point = cp
	if cp != null:
		cp.reserved_by = self


func _release(cp) -> void:
	if cp != null and cp.reserved_by == self:
		cp.reserved_by = null


## How he will hold himself in that place once he is there and it is quiet (for the ghosts).
func pose_there(cp, forced: int, threats: Array) -> Dictionary:
	var p := {"moving": false, "steps": true, "speed": 0.0, "gun": "carry", "pose": "stand", "suppression": 0.0, "morale": morale, "officer": role == "officer"}
	var want := forced
	if want < 0:
		want = Posture.CROUCH if cp != null else (Posture.PRONE if _needs_support() else Posture.STAND)
	if want == Posture.PRONE:
		p["pose"] = "prone"
		p["mg_deployed"] = _needs_support()
	elif want == Posture.CROUCH:
		var high := false
		if cp != null and not threats.is_empty():
			var near: Vector3 = threats[0]
			for t in threats:
				if cp.pos.distance_to(t) < cp.pos.distance_to(near):
					near = t
			high = battle.cover.is_high_against(cp, near)
		p["pose"] = "stand" if high else "crouch"
		p["hidden"] = cp != null and not high
	if is_mortar():
		p["gun"] = "none"
		p["pose"] = "kneel"
	return p


## Going carefully he walks like anybody else, weapon ready. He only bends down once there is a reason:
## fire about his ears, or somebody near enough to see him.
var _stoop_on := false
var _stoop_look := 0.0


func _stoops() -> bool:
	if battle.sim_time > _stoop_look:
		_stoop_look = battle.sim_time + 0.5
		_stoop_on = suppression > 12.0 or _shot_at() or _nearest_dist(battle.threat_positions(team)) < (62.0 if _stoop_on else 50.0)
	return _stoop_on


func look_role() -> String:
	return _dress if _dress != "" else role


func look_rank() -> String:
	return _rank_kind()


func _update_posture() -> void:
	if is_moving():
		_moved_at = battle.sim_time
	var want: int = Posture.STAND
	if state == State.DOWN:
		want = Posture.PRONE
	elif rescue_phase == "drag" or rescue_phase == "treat":
		want = Posture.CROUCH
	elif dazed_timer > 0.0 or prone_timer > 0.0:
		want = Posture.PRONE
	elif diving:
		want = Posture.CROUCH
	elif throw_windup > 0.0:
		want = Posture.PRONE if _throw_low else Posture.STAND  # you have to get up to throw: the dangerous moment
	elif state == State.PANIC:
		want = Posture.STAND
	elif _runs_for_it() and is_moving() and not is_pinned():
		want = Posture.STAND
	elif _spading:
		want = Posture.CROUCH
	elif hauling:
		want = Posture.STAND
	elif lean_timer > 0.0 and peek_stand:
		want = Posture.STAND if _peek_h > 1.15 else Posture.CROUCH
	elif is_pinned() or battle.sim_time < frozen_until:
		var cp = current_cover()
		want = Posture.CROUCH if cp != null and suppression < 90.0 else Posture.PRONE
	elif tank_hunt != null and hunt_crawl and is_moving():
		want = Posture.PRONE
	elif _needs_support() and not is_moving() and (target != null or suppress_pos != null) and not _stand_choice:
		want = Posture.PRONE  # down behind the bipod
	elif act == "get_up" and (_needs_support() or role == "assistant") and forced_posture < 0:
		want = Posture.CROUCH  # from the knee straight down behind his gun, not up first
	elif forced_posture >= 0:
		want = forced_posture
	elif battle.sim_time < halt_until and not is_moving():
		want = Posture.CROUCH
	elif is_moving() and _bounding:
		want = Posture.CROUCH
	elif is_moving():
		want = Posture.CROUCH if (suppression > 30.0 or (move_mode == "tactical" and _stoops())) else Posture.STAND
	elif _feeds_mg() != null:
		want = Posture.PRONE
	elif battle.sim_time < _flat_until and _cover_top <= 0.0:
		want = Posture.PRONE
	elif _needs_support() and not is_moving() and current_cover() == null and battle.sim_time - _moved_at > 1.2 and act == "" and state != State.RETREATING:
		want = Posture.PRONE  # in the open the gun goes down on its bipod at once
	elif current_cover() != null and (_cover_top > 0.0 or not _bare() or (suppression < 14.0 and battle.sim_time - last_suppressed_time > 2.5)):
		want = Posture.CROUCH
	elif suppression > 22.0:
		want = Posture.PRONE
	elif target != null or suppress_pos != null:
		want = Posture.CROUCH
	if want == Posture.PRONE and _pit != null and _pit.solid >= 0.5 and state != State.DOWN and not is_moving():
		want = Posture.CROUCH  # no room to lie down in there: he sits below the edge
	posture = want


func _combat(delta: float, now: float) -> void:
	fire_cooldown -= delta
	if peeking() and reload_timer > 0.0 and lean_timer > PEEK_AFTER_S:
		lean_timer = PEEK_AFTER_S  # nobody loads with his head up
	if is_mortar():
		_mortar_combat(delta)
		return
	if not _vault.is_empty():
		return
	if reload_timer > 0.0:
		reload_timer -= delta * (training_rate if training == "reload" else 1.0)
		if reload_timer <= 0.0:
			var take := mini(int(weapon["mag"]) - ammo_mag, ammo_reserve)
			ammo_mag += take
			ammo_reserve -= take
		return
	if state == State.PANIC or charging != null or now < shocked_until or now < frozen_until:
		return
	if not roe_allows_fire(now, target):
		if peeking():
			_end_peek()
		return
	if _blind_left > 0:
		_blind_shot(now)
		return
	if ammo_reserve > 0 and (ammo_mag <= 0 or (target == null and suppress_pos == null and ammo_mag < int(weapon["mag"]) / 2)):
		reload_timer = float(weapon["reload"])
		battle.sound.shout("reload", self)
		return
	var aim_at = null
	var suppressing := false
	if target != null and is_instance_valid(target) and target.is_active() and battle.is_visible_to(team, target):
		if target.has_method("is_tank"):
			aim_at = _atr_aim(target) if is_atr() else target.vision_target(global_position)
		else:
			aim_at = target.head_position() if _aim_high else target.aim_point()
	elif suppress_pos != null:
		aim_at = suppress_pos + Vector3(randf_range(-1.5, 1.5), randf_range(0.3, 1.2), randf_range(-1.5, 1.5))
		suppressing = true
	else:
		target = null
		return
	# Strict combat flow: MOVING -> STOPPING -> TURN_TO_TARGET -> RAISE_AIM -> AIM_READY -> FIRE
	# Soldiers NEVER shoot while moving and must finish raising & aligning their weapon first.
	if (is_moving() and not _bounding) or _cur_vel_speed > 0.25:
		aim_timer = maxf(aim_timer, SoldierMoveConfig.AIM_RAISE_TIME_S)
		return
	var to: Vector3 = aim_at - global_position
	to.y = 0.0
	if to.length() > 0.1:
		var tdir := to.normalized()
		if posture == Posture.PRONE and not is_moving():
			# Prone firing arc (±32°): keep legs & pelvis 100% anchored on the ground;
			# only pivot the whole body slowly (0.85 rad/s) if the target leaves the frontal arc!
			var ang := facing.signed_angle_to(tdir, Vector3.UP)
			const PRONE_ARC := 0.56  # ~32 degrees each side
			if absf(ang) <= PRONE_ARC:
				_prone_aim_yaw = move_toward(_prone_aim_yaw, ang, 3.2 * delta)
				_turn_v = 0.0
			else:
				_prone_aim_yaw = move_toward(_prone_aim_yaw, clampf(ang, -PRONE_ARC, PRONE_ARC), 2.4 * delta)
				_turn_to(tdir, 0.85, delta)
			if absf(ang - _prone_aim_yaw) > 0.22:
				aim_timer = maxf(aim_timer, SoldierMoveConfig.AIM_RAISE_TIME_S * 0.6)
				return
		else:
			_prone_aim_yaw = move_toward(_prone_aim_yaw, 0.0, 5.0 * delta)
			_turn_to(tdir, SoldierMoveConfig.TURN_SPOT, delta)
			if facing.dot(tdir) < 0.90:
				aim_timer = maxf(aim_timer, SoldierMoveConfig.AIM_RAISE_TIME_S * 0.75)
				return
	var from_cover := _lean_choice != Vector3.ZERO or _stand_choice
	if from_cover and not peeking():
		if peek_rest > 0.0 or fire_cooldown > PEEK_RISE_S or ammo_mag <= 0:
			return  # hidden: works the bolt, waits, listens
		if is_pinned() and randf() < 0.75:
			peek_rest = 0.8  # too scared to put his head up
			if suppression < 95.0 and hidden_by_cover() and not _heavy_weapon() and role != "sniper" and to.length() < 70.0 and randf() < 0.3:
				_begin_blind(aim_at)
			return
		_begin_peek()
		return
	if _needs_support() and not _supported():
		aim_timer = maxf(aim_timer, 0.45)  # getting it down on something first
		return
	if aim_timer > 0.0:
		aim_timer -= delta * (training_rate if training == "aim" else 1.0)
		return
	if fire_cooldown > 0.0:
		return
	if ammo_mag <= 0:
		if ammo_reserve > 0:
			reload_timer = float(weapon["reload"])
			battle.sound.shout("reload", self)
		return
	if not from_cover and is_pinned() and randf() < 0.75:
		fire_cooldown = 0.6  # too scared to return fire most of the time
		return
	var origin := eye_position() - Vector3(0.0, 0.1, 0.0)
	# Strict real-time LOS gate before every single shot: NEVER fire into or through walls during SIGHT_MEMORY!
	var shot_clear: bool = _own_cover_clear(origin, aim_at)
	if shot_clear and not suppressing:
		var los_ex: Array = [target.get_rid()] if (target != null and is_instance_valid(target) and target.has_method("is_tank")) else []
		shot_clear = bool(battle.has_los(origin, aim_at, los_ex))
	if not shot_clear:
		if peeking():
			_end_peek()
		if not suppressing:
			target = null
		fire_cooldown = 0.25
		return
	var spread := _spread()
	if suppressing:
		spread *= 1.5
	if is_atr() and not suppressing and target != null and target.has_method("is_tank"):
		_fire_atr(origin, aim_at, spread)
	else:
		battle.fire_shot(self, origin, aim_at, spread)
	model.on_fire()
	ammo_mag -= 1
	last_fired_time = now
	shots_since_move += 1
	burst_left -= 1
	var low_ammo := ammo_reserve == 0 and ammo_mag < int(weapon["mag"]) / 2
	if low_ammo:
		# Last rounds: no more bursts, every shot is aimed.
		burst_left = 1
		fire_cooldown = maxf(float(weapon["interval"]) * 1.5, 0.7)
	elif burst_left > 0:
		fire_cooldown = float(weapon["interval"])
	else:
		burst_left = int(weapon["burst"])
		fire_cooldown = float(weapon["interval"]) + float(weapon["burst_pause"]) * randf_range(0.7, 1.4)
		if peeking():
			_peek_shots += 1
			var corner := _lean_goal != Vector3.ZERO  # nothing in front of him out there
			if suppression < (4.0 if corner else 12.0) and now - last_hit_time > 6.0 and ammo_mag > 0 and _peek_shots < (2 if corner else 3) and fire_cooldown < 2.6 and randf() < 0.2 + 0.4 * experience:
				lean_timer = maxf(lean_timer, fire_cooldown + 0.9)  # nobody shoots back: works the bolt up there and fires again
			else:
				lean_timer = minf(lean_timer, PEEK_AFTER_FIRE_S if corner or suppression > 25.0 else PEEK_AFTER_S)
	if is_pinned():
		fire_cooldown *= 2.0


## Only the weapon goes over the edge, or round it. He hits nothing on purpose, but it keeps heads down.
func _begin_blind(at: Vector3) -> void:
	_blind_at = at
	_blind_left = mini(ammo_mag, 2 if String(weapon["type"]) == "rifle" else 6)
	look_t = 0.0
	if _high_cover():
		var right := facing.cross(Vector3.UP)
		do_act("blind_side" if _lean_choice.dot(right) >= 0.0 else "blind_side_m", 0.7 + _blind_left * maxf(float(weapon["interval"]), 0.12))
	else:
		do_act("blind_over", 0.7 + _blind_left * maxf(float(weapon["interval"]), 0.12))
	fire_cooldown = 0.45


func _blind_shot(now: float) -> void:
	if act != "" and not act.begins_with("blind") or is_moving():
		_blind_left = 0
		return
	if fire_cooldown > 0.0:
		return
	var from := global_position + facing * 0.08 + Vector3(0.0, _cover_top + 0.14, 0.0)
	if _high_cover():
		from = global_position + _lean_choice.limit_length(0.34) + Vector3(0.0, 0.82, 0.0)
	if not _own_cover_clear(from, _blind_at):
		_blind_left = 0
		return
	battle.fire_shot(self, from, _blind_at, maxf(_spread(), 1.0) * 4.0)
	model.on_fire()
	ammo_mag -= 1
	last_fired_time = now
	_blind_left -= 1
	fire_cooldown = float(weapon["interval"]) if _blind_left > 0 else 1.2


## The assistant lies down beside his gunner and feeds the gun.
func _feeds_mg():
	if role != "assistant" or is_moving() or _cover_top > 0.0:
		return null
	for f in battle.squad_members(team, squad_id):
		if f.role == "mg" and f.posture == Posture.PRONE and not f.is_moving() and f.global_position.distance_to(global_position) < 2.6:
			return f
	return null


# ---------------------------------------------------------------- light mortar

## Time set up in place (the tube goes down on its baseplate, the sight is laid).
var mortar_setup := 0.0
## A fire mission from the player: a point on the ground and how many rounds.
var mortar_mission = null
var mortar_rounds_left := 0
## Rounds fired at the same target: each one is corrected from the last.
var _mortar_adjust := 0
var _mortar_mi: MeshInstance3D


## The crew picks what the platoon can see: infantry, MGs and bunched groups first,
## never close to our own men.
func _mortar_target():
	var best = null
	var best_score := INF
	var rmin := float(weapon.get("min_range", 50.0))
	var rmax := float(weapon["range"])
	var foes: Array = battle.visible_enemies(team)
	for e in foes:
		if e.has_method("is_tank"):
			continue
		var d := Vector2(e.global_position.x - global_position.x, e.global_position.z - global_position.z).length()
		if d < rmin or d > rmax:
			continue
		var score := d * 0.3
		if e == focus_target:
			score -= 1000.0
		if e.role == "mg":
			score -= 60.0
		for o in foes:
			if o != e and not o.has_method("is_tank") and o.global_position.distance_to(e.global_position) < 8.0:
				score -= 25.0
		if score >= best_score:
			continue
		var friendly_near := false
		for f in battle.active_soldiers(team):
			if f.global_position.distance_to(e.global_position) < 15.0:
				friendly_near = true
				break
		if not friendly_near:
			best = e
			best_score = score
	return best


## The player's fire mission. Returns "" or why it cannot be done.
func order_mortar(point: Vector3, rounds := 4) -> String:
	var d := Vector2(point.x - global_position.x, point.z - global_position.z).length()
	if d < float(weapon.get("min_range", 50.0)):
		return "too close for the mortar"
	if d > float(weapon["range"]):
		return "out of mortar range"
	if total_ammo() <= 0:
		return "no mortar rounds left"
	if is_moving():
		stop()
	mortar_mission = point
	mortar_rounds_left = mini(rounds, total_ammo())
	_mortar_adjust = 0
	return ""


func _mortar_combat(delta: float) -> void:
	if state == State.PANIC or is_moving() or dazed_timer > 0.0:
		mortar_setup = 0.0
		return
	var aim = null
	if mortar_mission != null:
		aim = mortar_mission
	elif roe_allows_fire(battle.sim_time, target) and target != null and is_instance_valid(target) and target.is_active() and battle.is_visible_to(team, target):
		aim = target.global_position
	if aim == null:
		mortar_setup = minf(mortar_setup + delta, float(weapon.get("setup", 6.0)))
		return
	var to: Vector3 = aim - global_position
	to.y = 0.0
	if to.length() > 0.1:
		facing = to.normalized()
	mortar_setup += delta
	if mortar_setup < float(weapon.get("setup", 6.0)) or fire_cooldown > 0.0:
		return
	if total_ammo() <= 0:
		mortar_mission = null
		return
	if not _fire_mortar(aim):
		mortar_mission = null
		return
	if ammo_mag > 0:
		ammo_mag -= 1
	else:
		ammo_reserve -= 1
	last_fired_time = battle.sim_time
	fire_cooldown = float(weapon["interval"]) * randf_range(0.9, 1.3) * (1.5 if is_pinned() else 1.0)
	do_act("tube_load")
	act_t = act_secs * 0.38  # the round is already at the mouth of the tube
	if mortar_mission != null:
		mortar_rounds_left -= 1
		if mortar_rounds_left <= 0:
			mortar_mission = null


## A round up in a high arc: the high-angle solution for the charge's muzzle velocity, with
## a range and line error that shrinks as the crew corrects onto the target.
func _fire_mortar(aim: Vector3) -> bool:
	var sh: Dictionary = weapon["shell"]
	var v := float(sh["velocity"])
	var from := global_position + facing * 0.75 + Vector3(0.0, 0.5, 0.0)
	var flat := Vector3(aim.x - from.x, 0.0, aim.z - from.z)
	var d := flat.length()
	if d < 1.0:
		return false
	var dir := flat / d
	var perp := dir.cross(Vector3.UP)
	var err := float(sh.get("error", 0.06)) * maxf(0.35, 1.0 - 0.2 * _mortar_adjust) * (1.35 - experience * 0.5)
	if is_pinned():
		err *= 1.5
	var p: Vector3 = aim + dir * randfn(0.0, d * err) + perp * randfn(0.0, d * err * 0.4)
	_mortar_adjust += 1
	flat = Vector3(p.x - from.x, 0.0, p.z - from.z)
	d = flat.length()
	dir = flat / maxf(d, 0.01)
	var h: float = battle.terrain.height_at(p.x, p.z) - from.y
	var g := 9.8
	var disc := v * v * v * v - g * (g * d * d + 2.0 * h * v * v)
	if disc < 0.0:
		return false
	var theta := atan((v * v + sqrt(disc)) / (g * d))
	var vel := dir * cos(theta) * v + Vector3.UP * sin(theta) * v
	var s = Shell.new()
	battle.world_root.add_child(s)
	s.setup(battle, self, from, vel, "HE", {"velocity": v, "he": sh["he"]}, 30.0)
	s.make_mortar()
	if OS.get_cmdline_user_args().has("--debug-shots"):
		var aim0 := aim
		s.on_result = func(r): print("[mortar] %s d=%.0f miss=%.1f m => %s" % [display_name, d, Vector2(s.global_position.x - aim0.x, s.global_position.z - aim0.z).length(), r.get("result", "?")])
	if battle.vfx != null:
		battle.vfx.flash(from + Vector3(0.0, 0.35, 0.0), Color(1.0, 0.78, 0.36), 2.2, 8.5, 0.09)
		battle.vfx.cloud(VfxManager.PUFF, from + Vector3(0.0, 0.35, 0.0), Vector3.ONE * 0.72, {
			"col": Color(0.86, 0.85, 0.82), "life": 0.95, "vel": vel.normalized() * 2.2 + Vector3(0.0, 1.4, 0.0),
			"dense": 2.4, "grow": 1.65, "instant": true,
		})
	battle.sound.shot({"type": "mortar"}, from, 2.0)
	return true


func _update_mortar_mesh() -> void:
	if _mortar_mi == null:
		_mortar_mi = MeshInstance3D.new()
		_mortar_mi.mesh = WeaponMesh.get_weapon(String(weapon.get("name", "")), "mortar")["mesh"]
		_mortar_mi.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(65.0)), Vector3(0.12, 0.02, -0.8))
		pivot.add_child(_mortar_mi)
	_mortar_mi.visible = state != State.DEAD and mortar_setup > 1.0 and not is_moving()


## Where to put an AT rifle bullet or Panzerfaust warhead: lead moving tanks + gravity drop arc.
func _atr_aim(t) -> Vector3:
	var p: Vector3 = t.aim_point()
	var at: Dictionary = weapon.get("at", {})
	var v := float(at.get("velocity", 1000.0))
	var flight := global_position.distance_to(p) / maxf(v, 10.0)
	return p + t.hull_forward() * float(t.speed) * flight + Vector3.UP * (0.5 * 9.8 * flight * flight)


func _fire_atr(origin: Vector3, aim_at: Vector3, spread_deg: float) -> void:
	var at: Dictionary = weapon["at"]
	var dir := (aim_at - origin).normalized()
	dir = dir.rotated(Vector3.UP, deg_to_rad(randfn(0.0, spread_deg)))
	var right := dir.cross(Vector3.UP)
	if right.length() > 0.01:
		dir = dir.rotated(right.normalized(), deg_to_rad(randfn(0.0, spread_deg * 0.6)))
	var am := {"velocity": float(at["velocity"]), "pen100": float(at["pen100"]), "pen500": float(at["pen500"])}
	var is_heat := bool(at.get("heat", false))
	if is_heat and at.has("he"):
		am["he"] = at["he"]
		am["filler"] = 1.4
	var s = Shell.new()
	battle.world_root.add_child(s)
	s.setup(battle, self, origin, dir * float(at["velocity"]), "AP", am, float(at["caliber"]))
	if is_heat and s.has_method("make_rocket"):
		s.make_rocket()
	if OS.get_cmdline_user_args().has("--debug-shots"):
		var tn: String = target.display_name
		var dd := origin.distance_to(aim_at)
		s.on_result = func(r): print("[atr] %s -> %s d=%.0f => %s" % [display_name, tn, dd, r.get("result", "?")])
	battle.sound.shot({"type": "mortar" if is_heat else "atr"}, origin, 7.0, global_position)
	if is_heat:
		battle.fx.muzzle_flash(origin + dir * 0.55, dir)
		battle.fx.dust_puff(origin - dir * 0.85, 0.72)  # soft volumetric Panzerfaust backblast cloud
		battle.fx.sparks(origin - dir * 0.65, -dir)
	else:
		battle.fx.muzzle_blast(origin + dir * 1.1, dir, 0.42)
	# The muzzle blast raises dust and gives the team away.
	battle.report_heard(1 - team, self)


## Field Engineering task runner (mines, sandbags, supply crate, satchel demolition, tank repair).
func start_eng_job(kind: String, pos: Vector3, tank = null) -> bool:
	if not is_active() or state == State.PANIC:
		return false
	var target_p: Vector3 = tank.global_position if (tank != null and is_instance_valid(tank)) else battle.terrain.on_ground(battle.clamp_to_map(pos))
	hold_position = false
	waypoints.clear()
	player_order_lock_until = battle.sim_time + 25.0
	auto_cover_cooldown = 8.0
	var work_t := 2.4
	match kind:
		"sandbags": work_t = 3.2
		"repair": work_t = 5.5
		"supply": work_t = 1.2
		"satchel": work_t = 1.0
	eng_job = {"kind": kind, "pos": target_p, "tank": tank, "work_left": work_t, "work_total": work_t, "spark_t": 0.0, "working": false}
	var reach := 3.8 if kind == "repair" else (9.0 if kind == "satchel" else 2.2)
	if global_position.distance_to(target_p) > reach:
		if not order_move(target_p, false, true):
			eng_job.clear()
			return false
	return true


func _update_eng_job(delta: float) -> void:
	if eng_job.is_empty():
		return
	if state == State.PANIC or is_pinned() or dazed_timer > 0.0:
		if battle.engineering != null:
			battle.engineering.clear_repair_badge(self)
		eng_job.clear()
		return
	var kind: String = String(eng_job.get("kind", ""))
	var tk = eng_job.get("tank")
	var target_p: Vector3 = eng_job["pos"]
	if kind == "repair":
		if tk == null or not is_instance_valid(tk) or not tk.is_active() or not FieldEngineering.tank_needs_repair(tk):
			if battle.engineering != null:
				battle.engineering.clear_repair_badge(self)
			eng_job.clear()
			return
		target_p = tk.global_position
		eng_job["pos"] = target_p
	var reach := 4.4 if kind == "repair" else (9.5 if kind == "satchel" else 2.5)
	var dist := Vector2(global_position.x - target_p.x, global_position.z - target_p.z).length()
	if dist > reach:
		if not is_moving() and not halted:
			if not order_move(target_p, false, true):
				eng_job.clear()
		return
	if is_moving():
		stop()
	var to := target_p - global_position
	to.y = 0.0
	if to.length_squared() > 0.01:
		facing = to.normalized()
	posture = Posture.CROUCH
	eng_job["working"] = true
	eng_job["work_left"] = float(eng_job["work_left"]) - delta
	var total_t := maxf(0.1, float(eng_job.get("work_total", 5.5)))
	var prog := clampf(1.0 - float(eng_job["work_left"]) / total_t, 0.0, 1.0)
	if kind == "repair" and battle.engineering != null:
		battle.engineering.update_repair_badge(self, tk, prog)
	eng_job["spark_t"] = float(eng_job["spark_t"]) - delta
	if float(eng_job["spark_t"]) <= 0.0:
		eng_job["spark_t"] = 0.36 if kind == "repair" else 0.55
		if kind == "repair" and battle.fx != null:
			var sp_pos := global_position + facing * 0.95 + Vector3(0.0, 0.85, 0.0)
			battle.fx.sparks(sp_pos, -facing + Vector3(0.0, 0.4, 0.0))
			battle.fx.dust_puff(sp_pos, 0.25)
			battle.sound.foley("bolt", global_position, -8.0)
	if float(eng_job["work_left"]) > 0.0:
		return
	var eng: FieldEngineering = battle.engineering
	eng_job.clear()
	if eng == null:
		return
	match kind:
		"mine_at":
			eng.plant_mine(self, "at", target_p)
		"mine_ap":
			eng.plant_mine(self, "ap", target_p)
		"sandbags":
			eng.build_sandbags(self, target_p, facing)
		"supply":
			eng.drop_supply_crate(self, target_p)
		"satchel":
			if eng.place_satchel(self, target_p):  # and away from it
				var off := global_position - target_p
				off.y = 0.0
				order_move(battle.clamp_to_map(global_position + (off.normalized() if off.length() > 0.1 else -facing) * 18.0), false, false)
		"repair":
			eng.complete_tank_repair(self, tk)


## Out of breath: 0 while he has half his wind left, 1 when he is spent.
func _tired() -> float:
	return clampf((0.5 - stamina) * 2.0, 0.0, 1.0)


## A man with a submachine gun surprised close by does not take time to aim.
func _from_hip() -> bool:
	return String(weapon.get("type", "")) == "smg" and target != null and is_instance_valid(target) and not peeking() \
		and posture != Posture.PRONE and not target.has_method("is_tank") and target.global_position.distance_to(global_position) < 9.0


## Enemy about: seen lately, or shot at.
func _alert() -> bool:
	return battle.sim_time < _alert_until or suppression > 8.0


## What is right before his muzzle: 1 = a wall at arm's length or a comrade in the line.
func _muzzle_blocked() -> float:
	if posture == Posture.PRONE or peeking() or not is_inside_tree():
		return 0.0
	var from := global_position + Vector3(0.0, maxf(_body_h * 0.72, 0.4), 0.0)
	var out := 0.0
	var q := PhysicsRayQueryParameters3D.create(from, from + facing * 0.85, 1 | 4 | 8)
	q.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		out = clampf((0.85 - from.distance_to(hit["position"])) / 0.35, 0.0, 1.0)
	if out < 0.8 and target == null:
		for f in battle.squad_members(team, squad_id):
			if f == self or f.posture == Posture.PRONE:
				continue
			var to: Vector3 = f.global_position - global_position
			to.y = 0.0
			if to.length() < 1.5 and to.length() > 0.05 and to.normalized().dot(facing) > 0.86:
				return 0.8
	return out


func _spread() -> float:
	var s := float(weapon["spread"])
	s *= POSTURE_ACCURACY[posture]
	if peeking() and peek_stand and _cover_top > 0.0:
		s *= 0.65  # the weapon rests on the cover
	s *= 1.0 + suppression / 35.0
	s *= 1.35 - experience * 0.5
	if is_moving() and not _bounding:
		s *= 2.5
	if wounded:
		s *= 1.5
	s *= 1.0 + 0.5 * _tired()
	if _from_hip():
		s *= 1.35
	if target != null and is_instance_valid(target) and target.is_moving():
		s *= 1.4
	return s


func _die(killer) -> void:
	if throw_windup > 0.0 and throw_windup < 0.6:
		battle.drop_grenade(self)
	if throw_windup > 0.0:
		throw_windup = 0.0
		if model != null:
			model.wear(_shown())
	_end_rescue()
	stop_digging()
	leave_flag()
	var was_down := state == State.DOWN
	if not was_down and _hit_region != "head" and (_hit_blast > 0.0 or randf() < 0.35):
		battle.sound.cry("scream", self)
	state = State.DEAD
	health = 0.0
	collision_layer = 0
	stop()
	_release(pending_cover)
	pending_cover = null
	_set_cover(null)
	posture = Posture.STAND
	lean = Vector3.ZERO
	var vel := Vector3.ZERO
	if _move_speed > 0.3 and not was_down:
		vel = facing * minf(_move_speed, 4.0)
	model.fall(_hit_region, _hit_dir, _hit_blast, true, vel)
	pivot.position = Vector3.ZERO
	if was_down:
		_blood_under(global_position)
	battle.on_soldier_died(self, killer)
	_update_visuals()


func _blood_under(at: Vector3) -> void:
	if state != State.DEAD or battle == null or battle.fx == null or battle.terrain == null:
		return
	var y: float = battle.terrain.height_at(at.x, at.z)
	battle.fx.blood_pool(Vector3(at.x, y, at.z), battle.terrain.normal_at(at.x, at.z))


## A wounded man goes on from where his body came to lie, the way it lies.
func _on_settled(at: Vector3, head: Vector3, face_up: bool) -> void:
	var to := Vector3(at.x, global_position.y, at.z)
	if battle.grid.is_walkable_world(to):
		global_position = to
		_snap_to_ground()
	if head.length() > 0.5:
		var crawls: bool = state == State.DOWN and is_moving()
		facing = head if crawls or (state != State.DOWN and not face_up) else -head
	_body_yaw = atan2(-facing.x, -facing.z)
	_last_pos = global_position
	pivot.position = Vector3.ZERO
	pivot.rotation = Vector3(0.0, _body_yaw, 0.0)


func _flee_out() -> void:
	leave_field()
	battle.on_soldier_fled(self)


## Off the map, for good or ill: he ran, or he got home.
func leave_field() -> void:
	state = State.FLED
	selected = false
	status_label.visible = false
	collision_layer = 0
	_set_cover(null)
	visible = false


# ---------------------------------------------------------------- visuals

func _build() -> void:
	collision_layer = MASK_UNITS
	collision_mask = 0
	capsule = CapsuleShape3D.new()
	capsule.radius = 0.18
	capsule.height = 1.26
	col = CollisionShape3D.new()
	col.shape = capsule
	add_child(col)

	pivot = Node3D.new()
	add_child(pivot)
	model = SoldierModel.new()
	pivot.add_child(model)
	model.height_fn = Callable(battle.terrain, "height_at")
	model.sound = battle.sound
	model.on_step = _on_step
	model.fx = battle.fx
	model.on_landed = _blood_under
	model.on_settled = _on_settled
	model.build(faction, String(weapon.get("type", "rifle")), _dress,
		{"weapon_name": String(weapon.get("name", "")), "rank": _rank_kind(), "seed": randi(),
			"head": inv.worn["head"].id, "suit": inv.worn["uniform"].id, "pieces": inv.pieces(), "arm": _arm})
	_env_timer = randf() * 2.0

	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.22
	tm.outer_radius = 0.265
	tm.rings = 24
	tm.ring_segments = 6
	ring.mesh = tm
	ring.scale = Vector3(1.0, 0.12, 1.0)
	ring.position.y = 0.025
	ring_mat = StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = ring_mat
	add_child(ring)

	speech_label = Label3D.new()
	speech_label.font_size = 44
	speech_label.outline_size = 12
	speech_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	speech_label.no_depth_test = true
	speech_label.fixed_size = true
	speech_label.pixel_size = 0.00026
	# Raised cleanly above 2D overhead panic/suppression (!) badges at all RTS camera zoom distances!
	speech_label.position.y = 2.58
	speech_label.modulate = Color(1.0, 1.0, 1.0)
	speech_label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
	speech_label.visible = false
	add_child(speech_label)

	status_label = Label3D.new()
	status_label.font_size = 40
	status_label.outline_size = 10
	status_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	status_label.no_depth_test = true
	status_label.fixed_size = true
	status_label.pixel_size = 0.00024
	status_label.position.y = 1.6
	status_label.visible = false
	add_child(status_label)
	_apply_shape()


func _apply_shape() -> void:
	# Told to the physics only when it changes: that is dear with a hundred men.
	var h := maxf(body_height(), 0.5)
	if absf(capsule.height - h) > 0.005:
		capsule.height = h
	var at := lean * LEAN_BODY + Vector3(0.0, h * 0.5, 0.0)
	if not col.position.is_equal_approx(at):
		col.position = at


func set_seen(b: bool) -> void:
	seen = b
	pivot.visible = b


func _update_visuals() -> void:
	if state == State.DEAD:
		# The body falls with physics: soldier_model.gd steps the ragdoll by itself.
		if not _dead_shown:
			_dead_shown = true
			model.darken(0.2)
		ring.visible = false
		status_label.visible = false
		return
	var lift: float = _vault_root_lift() if not _vault.is_empty() else (battle.grid.vault_lift(global_position) if ride_p.is_empty() and not manual else 0.0)
	# Tight physical step-out (<= 0.22m) combined with torso/shoulder lean in soldier_model.gd (zero cover sliding).
	var clear := 0.0
	if lean != Vector3.ZERO and posture != Posture.PRONE:
		clear = (0.04 if lean.dot(facing.cross(Vector3.UP)) > 0.0 else 0.07) * minf(1.0, lean.length() / 0.32)
	var out := (lean + lean.normalized() * clear).limit_length(0.22) if (lean != Vector3.ZERO and posture != Posture.PRONE) else Vector3.ZERO
	if out != Vector3.ZERO:
		var up: float = battle.terrain.h(global_position + out) - global_position.y
		if up > 0.15:
			out *= 0.15 / up
			up = battle.terrain.h(global_position + out) - global_position.y
		lift += clampf(up, -0.3, 0.3)
	_pivot_at = out + Vector3(0.0, lift, 0.0)
	# Solve the pose in physics space. The camera applies the render offset in glide().
	pivot.position = _pivot_at
	model.follow_pivot = manual
	if state == State.DOWN and rescuer != null and is_instance_valid(rescuer) and rescuer.carrying and rescuer.rescue_phase == "drag":
		pivot.position.y += 0.93 * WorldMetrics.SOLDIER_SCALE / 0.7
	var dt := _step_dt if _step_dt > 0.0 else get_physics_process_delta_time()
	_step_dt = 0.0
	if dt > 0.0:
		var mv := global_position - _last_pos
		mv.y = 0.0
		var inst_spd := mv.length() / dt
		# Kill residual micro-speed immediately when halted so prone/cover soldiers NEVER crawl or slide in place!
		if not is_moving() and _cur_vel_speed < 0.04 and not manual and inst_spd < 0.08:
			_move_speed = 0.0
		else:
			_move_speed = lerpf(_move_speed, inst_spd, 0.35)
	_last_pos = global_position
	# The drawn body turns at a human pace (very slow when anchored prone on the ground).
	var yaw := atan2(-facing.x, -facing.z)
	if _body_yaw == INF:
		_body_yaw = yaw
	var left := wrapf(yaw - _body_yaw, -PI, PI)
	if absf(left) > 2.7 and _body_turn != 0.0 and signf(left) != _body_turn:
		left -= signf(left) * TAU
	_body_turn = signf(left) if absf(left) > 0.3 else 0.0
	var prone_fixed: bool = (posture == Posture.PRONE and not is_moving())
	var most := (12.0 if _once.begins_with("turn") else 5.0 if is_moving() else (0.95 if prone_fixed else 3.6)) * dt
	var lively: bool = manual and posture != Posture.PRONE  # the player's own man answers at once
	if lively:
		most = 10.0 * dt
	elif manual:
		most = 2.6 * dt
	_body_yaw = wrapf(_body_yaw + clampf(left * (1.0 if is_moving() else minf(1.0, dt * (16.0 if lively else 3.5 if prone_fixed else 8.0))), -most, most), -PI, PI)
	if posture != Posture.PRONE:
		_prone_aim_yaw = move_toward(_prone_aim_yaw, 0.0, 5.0 * dt)
	# Align lying soldiers (PRONE / DOWN) smoothly to the real terrain slope so boots & chest never float/clip!
	var yaw_basis := Basis(Vector3.UP, _body_yaw)
	var tgt_basis := yaw_basis
	if (posture == Posture.PRONE or state == State.DOWN) and battle != null and battle.terrain != null and not (state == State.DOWN and rescuer != null and is_instance_valid(rescuer) and rescuer.carrying):
		var tn: Vector3 = battle.terrain.normal_at(global_position.x, global_position.z)
		var up_clamped := Vector3.UP.lerp(tn, 0.85).normalized()
		if up_clamped.y < 0.84:
			up_clamped = Vector3(up_clamped.x, 0.84, up_clamped.z).normalized()
		var fwd_s := (-yaw_basis.z).slide(up_clamped).normalized()
		if fwd_s.length_squared() > 0.01:
			var right_s := fwd_s.cross(up_clamped).normalized()
			tgt_basis = Basis(right_s, up_clamped, -fwd_s).orthonormalized()
	_prone_slope_basis = _prone_slope_basis.slerp(tgt_basis, minf(1.0, dt * (22.0 if lively else 7.5))).orthonormalized()
	pivot.basis = _prone_slope_basis
	if not ride_p.is_empty():
		pivot.position = Vector3.ZERO
		pivot.basis = ride_tilt * Basis(Vector3.UP, _body_yaw)
	if seen or team == battle.player_team or model.is_ragdoll():
		model.animate(dt, _model_pose())
		_update_env(dt)
	if is_mortar() and (seen or team == battle.player_team):
		_update_mortar_mesh()
	if not battle.mine(self):
		ring.visible = false
		status_label.visible = false
		return
	_update_status_label()
	var urgent := state in [State.SURRENDERED, State.DOWN, State.PANIC, State.RETREATING] or is_pinned()
	var lit: bool = selected and not manual  # the man you are needs no pointing out
	if lit != _outlined:
		_outlined = lit
		model.set_outline(lit)
	ring.visible = selected or urgent or (team == battle.player_team and suppression > 30.0)
	var color := Color(0.92, 0.48, 0.24, 0.88)
	if state == State.SURRENDERED:
		color = Color(0.85, 0.85, 0.85, 0.5)
	elif state == State.DOWN:
		color = Color(0.9, 0.1, 0.1, 0.6 + 0.35 * sin(battle.sim_time * 5.0))
	elif state == State.PANIC:
		color = Color(1.0, 0.15, 0.15, 0.95)
	elif state == State.RETREATING:
		color = Color(1.0, 0.4, 0.2, 0.9)
	elif is_pinned():
		color = Color(1.0, 0.55, 0.1, 0.9)
	elif suppression > 30.0:
		color = Color(1.0, 0.9, 0.2, 0.85)
	if selected:
		color = Color(0.94, 0.50, 0.24, 0.92) if not urgent else color.lightened(0.2)
		ring.scale = Vector3(1.08, 0.18, 1.08)
	else:
		ring.scale = Vector3(1.0, 0.15, 1.0)
	ring_mat.albedo_color = color


## What the body should be doing, for the procedural animation.
func _model_pose() -> Dictionary:
	var moving := _move_speed > 0.15
	var p := {"moving": moving, "steps": true, "speed": _move_speed, "gun": "carry", "pose": "stand",
		"suppression": suppression, "morale": morale, "officer": role == "officer",
		"panic": state == State.PANIC and moving,
		"rout": 0.0 if not moving else (1.0 if state == State.PANIC else (0.7 if _runs_for_it() else 0.0)),
		"vault": not _vault.is_empty()}
	if not _vault.is_empty():
		p["vault_data"] = {
			"t": float(_vault["t"]),
			"h": float(_vault["h"]),
			"edge": _vault["edge"],
			"dir": _vault["normal"],
			"kind": str(_vault["kind"]),
		}
	if not _gait.is_empty():
		p["gait"] = _gait
	if wounded:
		p["wound"] = _wound_region
	var engaging := (target != null or suppress_pos != null) and state != State.PANIC
	var hiding: bool = not peeking() and not moving and posture == Posture.CROUCH and (_stand_choice or _lean_choice != Vector3.ZERO)
	if peeking() and peek_stand:
		# The drawn man is shorter than his hit box: he rises until his rifle clears the edge.
		p["rise"] = clampf((_peek_h - MUZZLE_DROP - 0.52) / 0.27, 0.0, 1.0)
	elif posture == Posture.CROUCH and not moving and _cover_top > 0.0 and not peeking():
		p["hidden"] = true
	if engaging and not hiding and (not moving or posture == Posture.PRONE):
		p["gun"] = "aim"
		if peeking() and (_peek_t < 0.3 or lean.distance_to(_lean_goal) > 0.25):
			p["gun"] = "low"  # weapon in both hands until he is up, then to the shoulder
		var aim_at = null
		if target != null and is_instance_valid(target):
			aim_at = target.global_position
		elif suppress_pos != null:
			aim_at = suppress_pos
		if aim_at != null:
			var flat := Vector2(aim_at.x - global_position.x, aim_at.z - global_position.z).length()
			p["aim_pitch"] = clampf(atan2(aim_at.y - global_position.y, maxf(flat, 1.0)), -0.5, 0.5)
	elif engaging and hiding:
		p["gun"] = "low"
	if manual and p["gun"] == "carry":
		p["gun"] = "low"  # ready for the next shot: never swinging the weapon in one hand
	if manual and manual_ready():
		p["gun"] = "aim"
		p["manual"] = true
		p["twist"] = _manual_twist
		# Seen from his own body, which lies with the slope when he is prone.
		var to_mark: Vector3 = pivot.global_transform.basis.orthonormalized().inverse() * (manual_aim_point - eye_position())
		p["aim_pitch"] = clampf(atan2(to_mark.y, maxf(Vector2(to_mark.x, to_mark.z).length(), 1.0)), -0.6, 0.6)
	if lean.length() > 0.03 and posture != Posture.PRONE:
		var side_sign := signf(lean.dot(facing.cross(Vector3.UP)))
		p["corner"] = clampf(lean.length() / 0.30, 0.0, 1.0) * side_sign
		if _lean_v > 0.08:
			p["lean_step"] = clampf(_lean_v / LEAN_SPEED, 0.0, 1.0) * side_sign
	if posture == Posture.PRONE and not moving and absf(_prone_aim_yaw) > 0.01:
		p["prone_aim_yaw"] = _prone_aim_yaw
	if suppression > 24.0 or _flinch_t > 0.0:
		p["suppressed"] = true
	if _flinch_t > 0.0:
		p["flinch_w"] = clampf(_flinch_t / 0.45, 0.0, 1.0)
	p["fear"] = 1.0 if battle.sim_time < frozen_until else clampf((suppression - 35.0) / 45.0, 0.0, 1.0) * (1.15 - experience) * (0.6 if morale > 60.0 else 1.0)
	if _slam_t > 0.0:
		p["slam"] = _slam_t
	p["skill"] = experience
	p["tired"] = _tired()
	p["alert"] = _alert()
	if p["gun"] == "aim":
		if peeking() and peek_stand and _cover_top > 0.0 and lean.length() < 0.1:
			p["rest"] = _cover_top
		# Butt in the shoulder and looking over it until he is about to shoot.
		p["cheek"] = aim_timer < 0.55 or peeking() or posture == Posture.PRONE or manual
		p["hip"] = _from_hip()
	if _wall_pull > 0.0:
		p["wall"] = _wall_pull
	if not _vault.is_empty():
		p["gun"] = "carry"
		p["pose"] = "stand"
	elif reload_timer > 0.0:
		p["reload_t"] = clampf(1.0 - reload_timer / maxf(float(weapon["reload"]), 0.1), 0.0, 1.0)
	if String(weapon.get("type", "")) in ["mg", "atr"] and posture == Posture.PRONE and not moving:
		p["mg_deployed"] = true
	if is_mortar():
		# The tube rides on the back; set up, the crewman kneels at it with his hands free.
		if mortar_setup > 1.0 and not moving:
			p["gun"] = "none"
			p["pose_hint"] = "kneel"
		else:
			p["gun"] = "slung"
	if role == "officer" and speech_timer > 0.0:
		p["calling"] = true
	_act_pose(p, moving)
	if state == State.SURRENDERED:
		p["pose"] = "surrender"
	elif state == State.DOWN:
		var dragged: bool = rescuer != null and is_instance_valid(rescuer) and rescuer.rescue_phase == "drag"
		p["pose"] = ("carried" if rescuer.carrying else "dragged") if dragged else ("crawl" if moving else "down")
		if dragged:
			p.erase("act")
	elif throw_windup > 0.0:
		p["pose"] = "throw"
		p["throw_t"] = clampf(1.0 - throw_windup / maxf(throw_windup_total, 0.01), 0.0, 1.0)
		p["throw_prone"] = posture == Posture.PRONE
	elif rescue_phase == "drag":
		p["pose"] = "drag"
	elif rescue_phase == "treat":
		p["pose"] = "treat"
		p["gun"] = "slung"
	elif posture == Posture.PRONE:
		p["pose"] = "crawl" if moving else "prone"
	elif posture == Posture.CROUCH:
		p["pose"] = "stand" if _high_cover() and not moving and (peeking() or lean.length() > 0.14 or not is_pinned()) else "crouch"
	if p.has("pose_hint") and p["pose"] in ["stand", "crouch"]:
		p["pose"] = p["pose_hint"]
	if manned_gun != null and is_instance_valid(manned_gun):
		manned_gun.crew_pose(self, p)
	if melee != null:
		for k in ["act", "act_t", "gait", "rest", "reload_t", "hidden", "corner", "rise"]:
			p.erase(k)
		p["pose"] = "stand"
		p["gun"] = "low"
		p["fight"] = melee.pose(self)
		p["bayonet"] = Melee.bayonet(self)
	elif charging != null:
		p["bayonet"] = Melee.bayonet(self)
	if not ride_p.is_empty() and state != State.DOWN:
		for k in ["act", "act_t", "gait", "steps", "corner", "rise", "hidden", "rest", "reload_t", "vault", "panic", "wall"]:
			p.erase(k)
		p.merge(ride_p, true)
	return p


## Which captured act the body plays: one he started himself, or the one that goes with his state.
func _act_pose(p: Dictionary, moving: bool) -> void:
	p["edge"] = _cover_top
	if act != "":
		p["act"] = act
		if act == "dig":
			p["dig_u"] = fposmod(_dig_t / DIG_STROKE, 1.0)
		elif act == "haul" and flag_job != null:
			# Their hands go with the rope, his mate's in between his own.
			p["haul_u"] = fposmod(flag_job.rope / Capture.PULL + 0.25 * flag_slot, 1.0)
		p["act_t"] = _tied() if act.begins_with("tie_") else act_t / act_secs if act_secs > 0.0 and act not in RESTING and not act.begins_with("blind") else -1.0
		if act.begins_with("blind"):
			p["act_t"] = -1.0
			if act == "blind_side":
				p["side"] = 1.0
			elif act == "blind_side_m":
				p["side"] = -1.0
				p["act"] = "blind_side"
			if act != "blind_over":
				p["edge"] = 0.40  # round the side he fires from the chest, his face stays clear
		return
	if state == State.DOWN:
		p["act"] = "crawl_hurt" if moving else "lie_hurt"
	elif state == State.SURRENDERED:
		p["act"] = "give_up"
		p["act_t"] = minf(1.0, _surrender_t / ClipLibrary.secs("give_up"))
	elif dazed_timer > 0.0:
		p["act"] = "dazed"
		p["act_t"] = clampf(1.0 - dazed_timer / _dazed_len, 0.0, 1.0)
	elif rescue_phase == "treat":
		p["act"] = "bandage"
	elif rescue_phase == "drag":
		p["act"] = "carry_sack" if carrying else "drag_backward"
	elif state == State.PANIC or throw_windup > 0.0:
		return
	elif p.has("reload_t") and reload_timer > 0.0 and not is_mortar() and String(weapon.get("type", "")) != "mg":
		var bolt: bool = String(weapon.get("type", "")) in ["rifle", "atr"]
		if posture == Posture.PRONE:
			p["act"] = "reload_prone"
		elif not bolt or moving:
			p["act"] = "reload_mag"
		else:
			p["act"] = "reload_bolt" if posture == Posture.CROUCH else "reload_stand"
		p["act_t"] = p["reload_t"]
	elif look_t > 0.0 and hidden_by_cover():
		var k := 1.0 - look_t / look_len
		p["act_t"] = k
		if _high_cover():
			p["act"] = "peek_side" if _look_side.dot(facing.cross(Vector3.UP)) >= 0.0 else "peek_side_m"
		else:
			p["act"] = "peek_quick" if look_quick else "peek_over"
			p["rise"] = clampf((_cover_top - 0.54) / 0.27, 0.0, 1.0) * smoothstep(0.0, 0.2, k) * (1.0 - smoothstep(0.8, 1.0, k))
			p.erase("hidden")
	elif hidden_by_cover() and not peeking() or battle.sim_time < frozen_until and not moving and posture == Posture.CROUCH:
		if is_pinned() or battle.sim_time < frozen_until:
			p["act"] = "hunker"
		elif _high_cover() and battle.sim_time > _engaged_until:
			p["act"] = "wall_hug"  # back to the wall; with the enemy near he faces the corner, weapon ready
	elif not moving and posture == Posture.PRONE and role == "assistant" and _feeds_mg() != null:
		p["act"] = "feed_belt"


## Mud on boots and knees, wet in the rain, breath in the cold damp air.
var _soak := 0.0  # has been in the river; dries in a minute


func _on_step(speed: float) -> void:
	if battle.river != null and battle.river.water_over(battle.terrain, global_position.x, global_position.z) > 0.0:
		_soak = 0.75
		battle.vfx.wade(global_position, speed, facing)


func _update_env(dt: float) -> void:
	_env_timer -= dt
	if _env_timer > 0.0:
		return
	_env_timer = 1.0
	var w := 0
	if battle.weather != null:
		w = int(battle.weather.preset)
	var mud: float = model.mud_level()
	if _move_speed > 0.5:
		mud += 0.008 if w == 3 else 0.0035
	if posture == Posture.PRONE or state == State.DOWN:
		mud += 0.02 if w == 3 else 0.011
	var wet := 0.0
	if w == 3:
		wet = minf(1.0, 0.35 + battle.sim_time / 240.0)
	elif w == 2:
		wet = 0.15
	elif battle.weather != null and battle.weather.drizzle:
		wet = 0.22
	if battle.vfx.fire_near(global_position, 5.0):
		model.spatter(0.0, 0.03)
	_soak = maxf(0.0, _soak - 0.012)
	wet = maxf(wet, _soak)
	model.set_env(minf(mud, 0.9), wet, 0.0 if w == 3 else 0.2)
	if (w == 2 or w == 3) and battle.fx != null and is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if cam != null and cam.global_position.distance_to(global_position) < 14.0:
			var head: Vector3 = model.head_world()
			battle.fx.breath(head + facing * 0.12, facing)


## The rank written before his name, as a kind for the insignia.
func _rank_kind() -> String:
	match display_name.get_slice(" ", 0):
		"Lt.":
			return "officer"
		"Uffz.", "Sgt.":
			return "nco"
		"Gefr.", "Kpl.":
			return "corporal"
	return "private"


func _update_status_label() -> void:
	var text := ""
	var color := Color(1.0, 0.9, 0.3)
	if state == State.SURRENDERED:
		text = "SURRENDERED"
		color = Color(0.85, 0.85, 0.85)
	elif state == State.DOWN:
		if rescuer != null:
			text = "DOWN - BEING HELPED"
			color = Color(0.7, 0.9, 1.0)
		else:
			text = "DOWN - %ds" % int(bleed_left)
			color = Color(1.0, 0.25, 0.25)
	elif rescue_phase != "":
		text = "RESCUE"
		color = Color(0.7, 0.9, 1.0)
	elif dazed_timer > 0.0:
		text = "DAZED"
		color = Color(1.0, 0.6, 0.3)
	elif throw_windup > 0.0:
		text = "GRENADE!"
		color = Color(1.0, 0.85, 0.5)
	elif state == State.PANIC:
		text = "PANIC"
		color = Color(1.0, 0.25, 0.2)
	elif state == State.RETREATING:
		text = "FALLING BACK"
		color = Color(1.0, 0.5, 0.25)
	elif is_pinned():
		text = "PINNED"
		color = Color(1.0, 0.55, 0.15)
	elif total_ammo() == 0:
		text = "NO AMMO"
		color = Color(1.0, 0.3, 0.3)
	elif scavenge_from != null:
		text = "TAKING AMMO"
		color = Color(0.8, 0.85, 1.0)
	elif suppression > 30.0:
		text = "SUPPRESSED"
	elif reload_timer > 0.0:
		text = "RELOADING"
		color = Color(0.8, 0.85, 1.0)
	if wounded and state != State.DOWN:
		text = ("WOUNDED  " + text).strip_edges()
		if color == Color(1.0, 0.9, 0.3) and text == "WOUNDED":
			color = Color(1.0, 0.4, 0.4)
	status_label.visible = false
