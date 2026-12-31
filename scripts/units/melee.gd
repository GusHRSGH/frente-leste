class_name Melee
extends RefCounted
## Two men hand to hand. They take turns: one lunges with the bayonet or swings the butt, the other
## wards it off or goes down. Soldier starts it (_close_quarters) and calls tick(); the pose is
## WeaponHold's "fight" (pose() says which blow and how far through it).

const REACH := 1.25        # metres of the world at which it begins
const GAP := 0.86          # how far apart they stand
const HIT_AT := 0.46       # part of a blow after which it lands
const SECS := {"thrust": 0.95, "butt": 1.10}
const WARY := 0.35         # facing each other before the next blow

var men: Array = []        # [the one who came, the one he came for]
var blow := 0              # whose turn it is
var kind := "thrust"
var t := 0.0
var rest := 0.25
var blows := 0
var landed := false
var warded := false
var over := false


static func can(s) -> bool:
	return s.is_active() and s.melee == null and s.riding_vehicle == null and s.leaving == null and s.manned_gun == null and s.rescuing == null \
		and s.throw_windup <= 0.0 and s.dazed_timer <= 0.0 and not s.diving and not s.manual and s.role != "crew"


static func begin(a, b) -> void:
	var d := Melee.new()
	d.men = [a, b]
	d.kind = d._pick(a)
	for s in d.men:
		s.melee = d
		s.charging = null
		s.stop()
		s.stop_digging()
		if s.flag_job != null:
			s.leave_flag()
		s.act = ""
		s.reload_timer = 0.0
		s.prone_timer = 0.0
		s._end_peek()
		s._set_cover(null)
		s.target = null
		s.suppress_pos = null
	a.battle.stats["melees"] = int(a.battle.stats.get("melees", 0)) + 1
	a.battle.sound.shout("contact", a)


func foe(s):
	return men[1] if men[0] == s else men[0]


func _pick(s) -> String:
	return "thrust" if bayonet(s) and randf() < 0.72 else "butt"


## A rifle of the line has its bayonet on for this; snipers, tommy guns and pistols have not.
static func bayonet(s) -> bool:
	return String(s.weapon.get("type", "")) == "rifle" and s.role != "sniper"


func tick(s, delta: float) -> void:
	var o = foe(s)
	if over or not is_instance_valid(o) or not o.is_active() or o.melee != self:
		s.melee = null
		s.fire_cooldown = maxf(s.fire_cooldown, 0.7)
		s.aim_timer = maxf(s.aim_timer, 0.6)
		return
	var to: Vector3 = o.global_position - s.global_position
	to.y = 0.0
	var d := to.length()
	if d > 2.6:
		over = true
		return
	var dir := to / maxf(d, 0.001)
	s._turn_to(dir, 7.0, delta)
	# The lunge carries him a step forward, the man who wards it off gives ground.
	var want := GAP
	var u := t / float(SECS[kind])
	if rest <= 0.0:
		var push := smoothstep(0.18, HIT_AT, u) * (1.0 - smoothstep(0.62, 1.0, u))
		want -= 0.16 * push
	var step: Vector3 = dir * clampf((d - want) * 0.5, -(1.3 if d > 0.6 else 2.6) * delta, 1.3 * delta)
	if s.battle.grid.is_walkable_world(s.global_position + step):
		s.global_position += step
	if s != men[0]:
		return
	_make_room(s, o, delta)
	# the clock runs once for both
	if rest > 0.0:
		rest -= delta
		if rest <= 0.0:
			t = 0.0
			landed = false
			warded = randf() > _chance(men[blow], men[1 - blow])
		return
	t += delta
	if not landed and u >= HIT_AT:
		landed = true
		_land(men[blow], men[1 - blow])
		if over:
			return
	if t >= float(SECS[kind]):
		blows += 1
		if warded:
			blow = 1 - blow
		rest = WARY * randf_range(0.7, 1.5)
		kind = _pick(men[blow])
		t = 0.0


## Nobody walks through two men fighting: the others keep an arm's length away.
func _make_room(a, b, delta: float) -> void:
	for x in a.battle.soldiers:
		if not is_instance_valid(x) or x == a or x == b or not x.is_active() or x.manual or x.riding_vehicle != null or x.leaving != null or x.manned_gun != null:
			continue
		for m in [a, b]:
			var to: Vector3 = x.global_position - m.global_position
			to.y = 0.0
			var d := to.length()
			if d > 0.72:
				continue
			var way: Vector3 = to / d if d > 0.05 else (b.global_position - a.global_position).normalized().cross(Vector3.UP)
			var at: Vector3 = x.global_position + way * minf(0.72 - d, 2.2 * delta)
			if a.battle.grid.is_walkable_world(at):
				x.global_position = Vector3(at.x, x.global_position.y, at.z)


func _chance(a, b) -> float:
	var c: float = 0.46 + 0.40 * (float(a.experience) - float(b.experience)) + 0.06 * blows
	if blows == 0:
		c += 0.18 if b.battle.sim_time < b.shocked_until or b.is_pinned() else 0.05
	c += 0.12 if b.wounded else 0.0
	c -= 0.12 if a.wounded else 0.0
	return clampf(c, 0.15, 0.9)


func _land(a, b) -> void:
	var at: Vector3 = (a.global_position + b.global_position) * 0.5 + Vector3(0.0, 0.72, 0.0)
	if warded:
		a.battle.sound.foley("metal", at, 3.0)
		b.morale -= 1.0
		return
	var dir: Vector3 = (b.global_position - a.global_position).normalized()
	a.battle.sound.foley("bodyfall", at, 1.0)
	a.battle.sound.foley("effort", at, 0.0)
	if kind == "thrust":
		if a.battle.vfx != null:
			a.battle.vfx.flesh_hit(b.global_position + Vector3(0.0, 0.7, 0.0) - dir * 0.08, dir, false)
		b.take_hit(randf_range(62.0, 125.0), false, a, "torso", dir)
		a.model.add_gore(0.6)
	else:
		b.take_hit(randf_range(35.0, 85.0), false, a, "head", dir)
		a.model.add_gore(0.25)
	if not b.is_active():
		over = true
		return
	b.act = ""
	if b.wounded and b.morale < 45.0 and randf() < 0.35:
		over = true
		b.melee = null
		b.give_up()


## What the model needs: whose blow, which one, how far through it.
func pose(s) -> Dictionary:
	if rest > 0.0:
		return {"k": "guard", "u": 0.0}
	var u := clampf(t / float(SECS[kind]), 0.0, 1.0)
	if men[blow] == s:
		return {"k": kind, "u": u}
	return {"k": "ward" if warded else "guard", "u": u}
