extends RefCounted
## The armies of the grand campaign and what they have been told: to hold a stretch of the front, to attack
## along an arrow once they are ready, or to fall back to a line behind them. The player's army and those of
## the staff obey the same words. Everything lies in m.armies (front_model.gd keeps and saves it); the
## functions here only read and write that. Also here: high command's tasks and what can be asked of it.

const COUNT := 5  # armies on each side, from north to south
const TITLES := [[["16th Army", "9th Army", "4th Army", "6th Army", "11th Army"], ["8th Army", "3rd Army", "4th Army", "5th Army", "9th Army"]],
	[["16th Army", "3rd Panzer Army", "4th Army", "9th Army", "8th Army"], ["2nd Shock Army", "43rd Army", "11th Guards Army", "65th Army", "27th Army"]]]
const BACK := 33.0  # how far behind the line its defenders stand
const WIDTH := 56.0  # the front one division needs
const WIDE := 88.0  # either side of an arrow belongs to the offensive
const NEED := [1.25, 1.02, 0.82]  # how good the odds must be: careful, steady, bold
const MANNER := ["Careful", "Steady", "Bold"]
const READY := 1.9  # preparation an hour
const MOST := 3  # arrows of one army
## What can be asked of high command: [what it costs in confidence, hours before it can be asked again].
const ASKS := {"reserves": [20, 168], "stores": [10, 96], "air": [10, 72], "help": [15, 120]}

static var _rim: AStarGrid2D
static var _weighed := PackedInt32Array()


# ---------------------------------------------------------------- lines

static func length(line: PackedVector2Array) -> float:
	var sum := 0.0
	for k in line.size() - 1:
		sum += line[k].distance_to(line[k + 1])
	return sum


## A point so far along a line, and which way the line runs there.
static func along(line: PackedVector2Array, far: float) -> Array:
	var left := maxf(0.0, far)
	for k in line.size() - 1:
		var d := line[k].distance_to(line[k + 1])
		if left <= d or k == line.size() - 2:
			return [line[k].move_toward(line[k + 1], left), (line[k + 1] - line[k]).normalized()]
		left -= d
	return [line[0], Vector2.DOWN]


## Where a place lies by a line: [how far along, how far off].
static func beside(line: PackedVector2Array, p: Vector2) -> Array:
	var best := [0.0, INF]
	var far := 0.0
	for k in line.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, line[k], line[k + 1])
		var d := q.distance_to(p)
		if d < best[1]:
			best = [far + line[k].distance_to(q), d]
		far += line[k].distance_to(line[k + 1])
	return best


static func part(line: PackedVector2Array, from: float, to: float) -> PackedVector2Array:
	var out := PackedVector2Array([along(line, from)[0]])
	var far := 0.0
	for k in line.size() - 1:
		far += line[k].distance_to(line[k + 1])
		if far > from + 1.0 and far < to - 1.0:
			out.append(line[k + 1])
	out.append(along(line, to)[0])
	return out


## A line drawn by hand, without its tremble, and no longer than it needs to be.
static func tidy(line: PackedVector2Array, step := 14.0) -> PackedVector2Array:
	if line.size() < 2:
		return PackedVector2Array()
	var n := maxi(1, roundi(length(line) / step))
	var out := PackedVector2Array()
	for k in n + 1:
		out.append(along(line, length(line) * k / n)[0])
	for _n in 2:
		var soft := out.duplicate()
		for k in range(1, out.size() - 1):
			soft[k] = (out[k - 1] + out[k] * 2.0 + out[k + 1]) * 0.25
		out = soft
	return out


## The squares where our joined country meets theirs, once for every hour.
static func rim(m) -> PackedInt32Array:
	if m.rim_at == m.hour and not m.rim.is_empty():
		return m.rim
	var blue: PackedByteArray = m.network(0)
	var red: PackedByteArray = m.network(1)
	var n: int = m.N
	var out := PackedInt32Array()
	for y in range(1, n - 1):
		for x in range(1, n - 1):
			var c := y * n + x
			if blue[c] == 1 and (red[c - 1] == 1 or red[c + 1] == 1 or red[c - n] == 1 or red[c + n] == 1 or red[c - n - 1] == 1 or red[c - n + 1] == 1 or red[c + n - 1] == 1 or red[c + n + 1] == 1):
				out.append(c)
	m.rim = out
	m.rim_at = m.hour
	m.front = PackedVector2Array()
	return out


## The front between two places, as it runs today.
static func trace(m, a: Vector2, b: Vector2) -> PackedVector2Array:
	var edge := rim(m)
	if edge.is_empty():
		return PackedVector2Array()
	var n: int = m.N
	if _rim == null:
		_rim = AStarGrid2D.new()
		_rim.region = Rect2i(0, 0, n, n)
		_rim.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ALWAYS
		_rim.update()
		_rim.fill_weight_scale_region(_rim.region, 14.0)
	if _weighed != edge:
		for c in _weighed:
			_rim.set_point_weight_scale(Vector2i(c % n, c / n), 14.0)
		for c in edge:
			_rim.set_point_weight_scale(Vector2i(c % n, c / n), 1.0)
		_weighed = edge.duplicate()
	var ends: Array = []
	for p in [a, b]:
		var best := edge[0]
		for c in edge:
			if m.mid(c).distance_squared_to(p) < m.mid(best).distance_squared_to(p):
				best = c
		ends.append(Vector2i(best % n, best / n))
	var out := PackedVector2Array()
	for q in _rim.get_id_path(ends[0], ends[1]):
		out.append(m.mid(q.y * n + q.x))
	return tidy(out) if out.size() > 1 else out


## The whole front from north to south.
static func whole(m) -> PackedVector2Array:
	var edge := rim(m)
	if m.front.is_empty() and not edge.is_empty():
		m.front = trace(m, m.mid(edge[0]), m.mid(edge[-1]))
	return m.front


# ---------------------------------------------------------------- the armies

static func _army(team: int, name_: String) -> Dictionary:
	return {"team": team, "name": name_, "led": false, "plan": "hold", "line": PackedVector2Array(), "fixed": false, "arrows": [], "back": PackedVector2Array(), "works": 0.0, "prep": 0.0, "bold": 1, "since": 0, "air": 0, "rest": 0}


## Shares the formations out to the armies, from north to south. cmd: which one the player leads, -1 for all.
static func raise(m, cmd: int) -> void:
	m.armies = []
	m.cmd = cmd
	var line := whole(m)
	for team in 2:
		var mine: Array = []
		for i in m.units.size():
			if m.units[i].team == team and m.units[i].men > 0:
				mine.append([beside(line, m.units[i].p)[0] if line.size() > 1 else m.units[i].p.y, i])
		mine.sort_custom(func(a, b): return a[0] < b[0])
		for k in COUNT:
			var a := _army(team, TITLES[m.scenario][team][k])
			a.led = team == m.side and (cmd < 0 or cmd == k)
			a.prep = 100.0 if team == m.scenario and m.hour == 0 else 0.0
			m.armies.append(a)
		for k in mine.size():
			m.units[mine[k][1]].army = team * COUNT + mini(COUNT - 1, k * COUNT / maxi(1, mine.size()))
		share_out(m, team, true)


static func staffed(m, k: int) -> bool:
	return m.auto[m.armies[k].team] or not m.armies[k].led


static func who(m, k: int) -> Array:
	var out: Array = []
	for i in m.units.size():
		if m.units[i].army == k and m.units[i].men > 0:
			out.append(i)
	return out


## The army a new formation at p joins: the one that holds the front nearest to it.
static func nearest(m, team: int, p: Vector2) -> int:
	var best := team * COUNT
	var near := INF
	for k in range(team * COUNT, team * COUNT + COUNT):
		var line: PackedVector2Array = m.armies[k].line
		if line.size() > 1 and beside(line, p)[1] < near:
			near = beside(line, p)[1]
			best = k
	return best


## Gives every army of the staff its stretch of the front: all that the player's own do not hold.
static func share_out(m, team: int, all := false) -> void:
	var line := whole(m)
	if line.size() < 2:
		return
	var far := length(line)
	var taken: Array = []
	var list: Array = []
	var sum := 0.0
	for k in range(team * COUNT, team * COUNT + COUNT):
		var a: Dictionary = m.armies[k]
		if not all and not staffed(m, k) and a.line.size() > 1:
			if not a.fixed:
				var s: float = beside(line, a.line[0])[0]
				var e: float = beside(line, a.line[-1])[0]
				taken.append([minf(s, e), maxf(s, e)])
			continue
		var n := float(who(m, k).size())
		if n > 0.0:
			list.append([k, n])
			sum += n
	taken.sort_custom(func(x, y): return x[0] < y[0])
	var open: Array = []
	var at := 0.0
	for t in taken + [[far, far]]:
		if t[0] - at > 20.0:
			open.append([at, t[0]])
		at = maxf(at, t[1])
	var free := 0.0
	for o in open:
		free += o[1] - o[0]
	if free < 1.0:
		return
	var c := 0.0
	for e in list:
		var lo: float = c * free / sum
		c += e[1]
		var hi: float = c * free / sum
		var best := [0.0, 0.0]
		var gone := 0.0
		for o in open:  # the player may stand in the middle of it: then the larger piece
			var s: float = maxf(lo - gone, 0.0) + o[0]
			var t: float = minf(hi - gone, o[1] - o[0]) + o[0]
			if t - s > best[1] - best[0]:
				best = [s, t]
			gone += o[1] - o[0]
		if best[1] - best[0] > 10.0 and m.armies[e[0]].plan != "back":
			m.armies[e[0]].line = part(line, best[0], best[1])
			m.armies[e[0]].fixed = false


# ---------------------------------------------------------------- the player's words

static func set_line(m, k: int, line: PackedVector2Array) -> bool:
	var a: Dictionary = m.armies[k]
	if line.size() < 2 or length(line) < 30.0:
		return false
	var found := trace(m, line[0], line[-1])
	if found.size() < 2:
		return false
	a.line = found
	a.fixed = false
	if a.plan == "back":
		a.plan = "hold"
	rejoin(m, who(m, k))
	share_out(m, a.team)
	return true


static func add_arrow(m, k: int, line: PackedVector2Array) -> bool:
	var a: Dictionary = m.armies[k]
	line = tidy(line, 16.0)
	if line.size() < 2 or length(line) < 45.0 or a.arrows.size() >= MOST:
		return false
	a.arrows.append({"line": line, "got": 0.0, "at": m.hour})
	if m.hour > 0:
		a.prep *= 0.7
	_forget(m, k)
	return true


static func set_back(m, k: int, line: PackedVector2Array) -> bool:
	var a: Dictionary = m.armies[k]
	line = tidy(line)
	if line.size() < 2 or length(line) < 30.0:
		return false
	var ours := 0
	for p in line:
		ours += int(m.land[m.cell(p)] == a.team)
	if ours < line.size() * 0.7:
		return false
	a.back = line
	a.works = 0.0
	return true


static func launch(m, k: int) -> bool:
	var a: Dictionary = m.armies[k]
	if a.arrows.is_empty() or a.plan == "attack":
		return false
	a.plan = "attack"
	a.since = m.hour
	for r in a.arrows:
		r.got = 0.0
		r.at = m.hour
	if a.team == m.side:
		m.tell("army", "The %s goes over to the attack." % a.name, 0, a.arrows[0].line[0])
	return true


## The offensive is over, for whatever reason.
static func stop(m, k: int, why := "") -> void:
	var a: Dictionary = m.armies[k]
	a.plan = "hold"
	a.arrows = []
	a.prep = 0.0
	a.rest = m.hour + (m.EDGE[m.scenario].rest if a.team == m.scenario else 24)
	_forget(m, k)
	if why != "" and a.team == m.side:
		m.tell("army", why % a.name, 1 if "goal" in why else 0, null if a.line.is_empty() else a.line[a.line.size() / 2])


static func fall_back(m, k: int) -> bool:
	var a: Dictionary = m.armies[k]
	if a.back.size() < 2 or a.plan == "back":
		return false
	a.arrows = []
	a.prep = 0.0
	a.plan = "back"
	a.since = m.hour
	_forget(m, k)
	for i in who(m, k):
		var u = m.units[i]
		if u.rout > m.hour or u.get("hold", false):
			continue
		u["hand"] = false
		if m.engaged(i):
			m.break_off(i)
	if a.team == m.side:
		m.tell("army", "The %s falls back." % a.name, 0, a.back[a.back.size() / 2])
	return true


static func wipe(m, k: int) -> void:
	var a: Dictionary = m.armies[k]
	if a.plan == "attack":
		stop(m, k)
	a.arrows = []
	a.back = PackedVector2Array()
	a.plan = "hold"
	_forget(m, k)


## Back under the army's orders after a command of their own.
static func rejoin(m, list: Array) -> void:
	for i in list:
		m.units[i]["hand"] = false
		m.units[i]["spear"] = -1


static func _forget(m, k: int) -> void:
	for i in who(m, k):
		m.units[i]["spear"] = -1


# ---------------------------------------------------------------- the staff at work

static func think(m, team: int) -> void:
	if m.hour % 12 == (1 if team == 0 else 7):
		share_out(m, team)
	for k in range(team * COUNT, team * COUNT + COUNT):
		if k % 3 == m.hour % 3:
			_drive(m, k)
		if staffed(m, k) and m.hour % 12 == (2 + k % 5 if team == m.scenario else 7 + k % 5):
			_plan(m, k)
	if m.auto[team] or m.cmd >= 0:
		m.clerk = true  # the staff pays from its own stores
		if m.hour % 12 == (1 if team == 0 else 7):
			m._economy(team)
		for i in m.units.size():
			var u = m.units[i]
			if u.team == team and u.men > 0 and i % 6 == m.hour % 6 and u.rout <= m.hour and staffed(m, u.army):
				_look_after(m, i)
		m.clerk = false


static func _fit(m, i: int) -> bool:
	return m._fit(i) and m.hour >= m.units[i].wait and not m.engaged(i)


static func _free(m, i: int) -> bool:
	var u = m.units[i]
	return u.rout <= m.hour and not u.get("hand", false) and not u.get("hold", false)


## Carries the army's orders out, every three hours.
static func _drive(m, k: int) -> void:
	var a: Dictionary = m.armies[k]
	var all := who(m, k)
	if all.is_empty() or a.line.size() < 2:
		return
	var net: PackedByteArray = m.network(a.team)
	var list := all.filter(func(i): return _free(m, i) and m.supplied(m.units[i], net))
	if a.back.size() > 1 and a.plan != "back":
		a.works = minf(70.0, a.works + 1.6)
	if a.plan == "back":
		_withdraw(m, a, list)
		return
	if not a.fixed:
		var now := trace(m, a.line[0], a.line[-1])
		if now.size() > 1:
			a.line = now
	var spears: Array = []
	if not a.arrows.is_empty():
		spears = _spears(m, a, list)
		if a.plan == "attack":
			if _push(m, k, a, spears):
				return
		else:
			_gather(m, a, spears)
	_man(m, a, a.line, list.filter(func(i): return i not in spears))
	if staffed(m, k):
		_seize(m, k, list.filter(func(i): return i not in spears))


## Who goes with the arrows: all the armour, and foot until half the army does.
static func _spears(m, a: Dictionary, list: Array) -> Array:
	var n: int = a.arrows.size()
	var out := list.filter(func(i): return int(m.units[i].get("spear", -1)) in range(n))
	var want := clampi(maxi(ceili(list.size() * 0.5), n), 0, maxi(1, list.size() - 1))
	var rest := list.filter(func(i): return i not in out and m.units[i].men > m.units[i].full * 0.4)
	rest.sort_custom(func(x, y): return _call(m, a, x) < _call(m, a, y))
	for i in rest:
		if out.size() >= want and not m.units[i].arm:
			break
		var few := []
		for r in n:
			few.append(out.filter(func(j): return m.units[j].spear == r).size() * 60.0 + m.units[i].p.distance_to(a.arrows[r].line[0]))
		m.units[i]["spear"] = few.find(few.min())
		out.append(i)
	return out


static func _call(m, a: Dictionary, i: int) -> float:
	var near := INF
	for r in a.arrows:
		near = minf(near, m.units[i].p.distance_to(r.line[0]))
	return near - (1000.0 if m.units[i].arm else 0.0)


## They move up behind the arrows and make ready.
static func _gather(m, a: Dictionary, spears: Array) -> void:
	var there := 0
	for r in a.arrows.size():
		var mine := spears.filter(func(i): return m.units[i].spear == r)
		var q := along(a.arrows[r].line, 0.0)
		for j in mine.size():
			var u = m.units[mine[j]]
			var side_: Vector2 = q[1].orthogonal() * (j - (mine.size() - 1) * 0.5) * 50.0
			var p := behind(m, a.team, q[0] + side_, q[1].orthogonal(), BACK + 6.0)
			if u.p.distance_to(q[0]) < 125.0:
				there += int(u.ammo > 45.0 and u.fuel > 30.0)
			_to(m, mine[j], p, 34.0)
	if not spears.is_empty():
		a.prep = minf(100.0, a.prep + 3.0 * READY * there / spears.size() * (0.5 if m.wet > 60.0 else 1.0))


## Sends a formation somewhere, if it is not there or on its way already.
static func _to(m, i: int, p: Vector2, near := 26.0, pose := 1) -> void:
	var u = m.units[i]
	if m.engaged(i) or u.p.distance_to(p) < near and u.route.is_empty():
		u.pose = pose if not m.engaged(i) else u.pose
		return
	if not u.route.is_empty() and m.dest(i).distance_to(p) < near + 8.0 and u.aim < 0:
		return
	u.aim = -1
	u.pose = pose
	u.route = m.route(i, m.room(i, p))


## A place on our own side of the line, out of the enemy's reach.
static func behind(m, team: int, p: Vector2, across: Vector2, far := BACK) -> Vector2:
	var home := Vector2.LEFT if team == 0 else Vector2.RIGHT
	var a := int(m.land[m.cell(p + across * 24.0)] == team) + int(m.land[m.cell(p + across * 44.0)] == team)
	var b := int(m.land[m.cell(p - across * 24.0)] == team) + int(m.land[m.cell(p - across * 44.0)] == team)
	var way := across if a > b or a == b and across.dot(home) > 0.0 else -across
	var foes: Array = m.foes(team)
	for step in 6:
		var q := p + way * (far + step * 9.0)
		if m.sea(m.cell(q)) or foes.any(func(j): return m.units[j].p.distance_to(q) < m.CONTACT + 5.0):
			continue
		return q
	return m.ashore(p + way * far)


## The defenders spread along the line, each where he has the shortest way; armour waits behind them.
static func _man(m, a: Dictionary, line: PackedVector2Array, list: Array, pose := 1) -> int:
	if list.is_empty() or line.size() < 2:
		return 0
	var far := length(line)
	var foot := list.filter(func(i): return not m.units[i].arm)
	var steel := list.filter(func(i): return m.units[i].arm)
	while not steel.is_empty() and far / maxf(1.0, foot.size()) > 105.0:
		foot.append(steel.pop_back())
	var room := maxi(1, int(far / WIDTH) + 1)
	while foot.size() > room:
		steel.append(foot.pop_back())
	var there := 0
	for rank in 2:
		var row: Array = [foot, steel][rank]
		var order: Array = row.map(func(i): return [beside(line, m.units[i].p)[0], i])
		order.sort_custom(func(x, y): return x[0] < y[0])
		for k in order.size():
			var q := along(line, far * (k + 0.5) / order.size())
			var p: Vector2 = q[0] if a.fixed or a.plan == "back" else behind(m, a.team, q[0], q[1].orthogonal(), BACK + rank * 46.0)
			if rank == 1 and (a.fixed or a.plan == "back"):
				p = m.ashore(q[0] + Vector2(-46.0 if a.team == 0 else 46.0, 0.0))
			there += int(m.units[order[k][1]].p.distance_to(p) < 34.0)
			if m.units[order[k][1]].aim < 0 or not m.known(m.units[order[k][1]].aim, a.team):
				_to(m, order[k][1], p, 28.0, pose)
	return there


static func _withdraw(m, a: Dictionary, list: Array) -> void:
	var there := _man(m, a, a.back, list, m.RETREAT)
	for i in list:
		var u = m.units[i]
		if beside(a.back, u.p)[1] < 30.0 and u.route.is_empty():
			u.pose = m.DEFEND
			u.dig = maxf(u.dig, a.works)
	if there >= list.size() * 0.8 or m.hour - a.since > 120:
		a.line = a.back
		a.back = PackedVector2Array()
		a.works = 0.0
		a.fixed = true
		a.plan = "hold"
		a.since = m.hour
		if a.team == m.side:
			m.tell("army", "The %s stands on its new line." % a.name, 1, a.line[a.line.size() / 2])


## Drives the spearheads along the arrows. True when the offensive is over.
static func _push(m, k: int, a: Dictionary, spears: Array) -> bool:
	a.prep = maxf(0.0, a.prep - 2.2)
	var need: float = NEED[a.bold]
	var done := 0
	for r in a.arrows.size():
		var ar: Dictionary = a.arrows[r]
		var far := length(ar.line)
		var mine := spears.filter(func(i): return m.units[i].spear == r)
		for i in mine:
			var at := beside(ar.line, m.units[i].p)
			if at[1] < 70.0 and at[0] > ar.got + 4.0:
				ar.got = at[0]
				ar.at = m.hour
		if ar.got >= far - 42.0 or m.hour - ar.at > 90 or mine.is_empty():
			done += 1
			continue
		var ahead: Array = []
		for j in m.foes(a.team):
			var at := beside(ar.line, m.units[j].p)
			if at[1] < WIDE and at[0] > ar.got - 30.0 and at[0] < ar.got + 150.0:
				ahead.append([at[0] + at[1] * 0.5, j])
		ahead.sort_custom(func(x, y): return x[0] < y[0])
		var free := mine.filter(func(i): return _fit(m, i) and not (m.units[i].aim >= 0 and not m.units[i].route.is_empty() and m.known(m.units[i].aim, a.team) and m.units[m.units[i].aim].men > 0))
		for e in ahead.slice(0, 3):
			_strike(m, e[1], free, need)
		var n := 0
		for i in free:  # the rest keeps up
			var q := along(ar.line, minf(far, ar.got + 105.0) if ahead.is_empty() else maxf(0.0, ahead[0][0] - 84.0))
			_to(m, i, m.ashore(q[0] + q[1].orthogonal() * (ceili(n * 0.5) * (1 if n % 2 == 1 else -1)) * 46.0), 24.0)
			n += 1
	if done < a.arrows.size():
		return false
	var got: bool = a.arrows.any(func(ar): return ar.got >= length(ar.line) - 42.0)
	stop(m, k, "The %s has reached its goal." if got else "The offensive of the %s has come to a standstill.")
	return true


## Sets as many of a list on enemy j as it takes, up to four. Those who go are struck off the list.
static func _strike(m, j: int, free: Array, need: float, reach := 1.0) -> bool:
	var e = m.units[j]
	var at: Array = []
	for f in m.fights:
		if f.d == j:
			at = f.a.duplicate()
	var had := at.size()
	var near := free.filter(func(i): return m.units[i].p.distance_to(e.p) < (230.0 if m.units[i].arm else 140.0) * reach)
	near.sort_custom(func(x, y): return m.units[x].p.distance_to(e.p) - (60.0 if m.units[x].arm else 0.0) < m.units[y].p.distance_to(e.p) - (60.0 if m.units[y].arm else 0.0))
	while not near.is_empty() and at.size() < 4 and (at.is_empty() or m._promise(at, j) < need * (1.0 if had == 0 else 1.15)):
		at.append(near.pop_front())
	if at.size() == had or had == 0 and m._promise(at, j) < need * 0.97:
		return false
	for k in range(had, at.size()):
		free.erase(at[k])
		m._send(at[k], j, k)
	return true


## The staff does not let a chance go by: open flanks, the cut off, and spearheads that have come too far.
static func _seize(m, k: int, list: Array) -> void:
	var a: Dictionary = m.armies[k]
	var push: bool = a.team == m.scenario
	if not push and m.hour < 72:  # taken by surprise
		return
	var free := list.filter(func(i): return _fit(m, i) and m.units[i].aim < 0)
	if free.is_empty():
		return
	var net: PackedByteArray = m.network(1 - a.team)
	var found: Array = []
	for j in m.foes(a.team):
		var e = m.units[j]
		if e.rout > m.hour or not free.any(func(i): return m.units[i].p.distance_to(e.p) < 140.0):
			continue
		var v := 0.0
		for o in m.units:
			if o.team == e.team and o.men > 0 and o != e and o.p.distance_to(e.p) < m.SUPPORT:
				v -= 0.18
		if not m.supplied(e, net):
			v += 0.7
		for n in m.objectives:
			v += clampf(0.5 - m.points[n].distance_to(e.p) / 700.0, 0.0, 0.5) * (1.3 if m.held(n) != a.team else 1.0)
		found.append([v, j])
	found.sort_custom(func(x, y): return x[0] > y[0])
	for t in found.slice(0, 4):
		_strike(m, t[1], free, 1.12 if push else 1.24, 0.8)


## What keeps a formation of the staff alive: drafts, the way to a depot, and not being run over.
static func _look_after(m, i: int) -> void:
	var u = m.units[i]
	if m.engaged(i):
		var f = m.fight_of(i)  # a lost cause is broken off in time
		if f.d == i and f.tilt > 55.0 and not u.get("hold", false) and u.men < u.full * 0.45:
			m.break_off(i)
		return
	if u.get("hold", false):
		return
	if not m.supplied(u, m.network(u.team)):
		if u.route.is_empty():
			break_out(m, i)
		return
	if m.depot(i) >= 0 and (u.men < u.full * 0.8 or u.tanks < u.full_tanks * 0.7) and m.hour >= u.rest:
		m.reinforce(i)
	if u.men < u.full * 0.33 or u.fuel < 12.0 or u.ammo < 15.0:
		var d: Array = m.depot_of(u)
		if not d.is_empty() and d[1] > 60.0 and u.route.is_empty():
			_to(m, i, m.points[d[0]], 40.0)
		return
	if u.team != m.scenario and not m.stands[u.team]:  # is it about to be overrun?
		var threat := 0.0
		var from := Vector2.ZERO
		for j in m.foes(u.team):
			if m.units[j].p.distance_to(u.p) < 125.0:
				threat += m._worth(m.units[j])
				from = m.units[j].p
		var help: float = m._worth(u)
		for o in m.units:
			if o != u and o.team == u.team and o.men > 0 and o.p.distance_to(u.p) < 100.0:
				help += m._worth(o) * 0.7
		if threat > help * 2.9:
			var back: PackedVector2Array = m._retreat(i, from)
			if back.size() > 1:
				u.pose = m.DEFEND
				u.aim = -1
				u.route = back.slice(1)


## The shortest way from a pocket to our own lines, through whoever stands there.
static func break_out(m, i: int) -> bool:
	var u = m.units[i]
	var net: PackedByteArray = m.network(u.team)
	var best := -1
	var here: Vector2 = u.p
	for c in net.size():
		if net[c] == 1 and (best < 0 or m.mid(c).distance_squared_to(here) < m.mid(best).distance_squared_to(here)):
			best = c
	if best < 0 or u.rout > m.hour:
		return false
	var to: Vector2 = m.mid(best)
	to += (to - here).normalized() * 30.0
	u.pose = m.ATTACK
	u.aim = -1
	u.route = m.route(i, m.room(i, m.ashore(to)))
	return not u.route.is_empty()


## What the staff makes of the situation of one of its armies.
static func _plan(m, k: int) -> void:
	var a: Dictionary = m.armies[k]
	var list := who(m, k).filter(func(i): return _free(m, i))
	if a.line.size() < 2 or list.size() < 2 or a.plan == "back":
		return
	var push: bool = a.team == m.scenario
	a.bold = 1
	if a.plan == "attack":
		return
	if not a.arrows.is_empty():
		if a.prep >= 72.0 or a.prep >= 45.0 and m.hour - a.since > 110:
			launch(m, k)
		return
	if m.hour < a.rest:
		return
	var ours := 0.0
	var fit := 0
	for i in list:
		ours += m._worth(m.units[i])
		fit += int(m._fit(i))
	var theirs := 1.0
	for j in m.foes(a.team):
		if beside(a.line, m.units[j].p)[1] < 105.0:
			theirs += m._worth(m.units[j])
	if fit < list.size() * 0.6:
		return
	if not push and ours < theirs * 1.25:
		return
	aim_at(m, k, _goal(m, a, push))
	if push and m.hour < 12 and not a.arrows.is_empty():
		launch(m, k)


static func _goal(m, a: Dictionary, push: bool) -> Vector2:
	var mid: Vector2 = along(a.line, length(a.line) * 0.5)[0]
	var best := Vector2.INF
	var score := INF
	for n in 64:
		if m.held(n) == a.team:
			continue
		var p: Vector2 = m.points[n]
		var v: float = mid.distance_to(p)
		if n in m.objectives:
			v -= 260.0 if push else 120.0
		elif push:
			var on := INF
			for o in m.objectives:
				if m.held(o) != a.team:
					on = minf(on, m.points[o].distance_to(p))
			v += on * 0.45 if on < INF else 0.0
		elif v > 190.0:
			continue
		if v < score:
			score = v
			best = p
	return best


## Arrows from an army's front towards a place: one, or a pair of pincers that close on it.
static func aim_at(m, k: int, goal: Vector2) -> void:
	var a: Dictionary = m.armies[k]
	if goal == Vector2.INF:
		return
	var far := length(a.line)
	var at: float = clampf(beside(a.line, goal)[0], far * 0.2, far * 0.8)
	var two: bool = who(m, k).size() >= 5 and far > 190.0
	a.arrows = []
	for s in ([-1.0, 1.0] if two else [0.0]):
		var from: Vector2 = along(a.line, clampf(at + s * 75.0, 12.0, far - 12.0))[0]
		var to: Vector2 = from + (goal - from).limit_length(230.0)
		var line := PackedVector2Array()
		for j in 9:
			var bow: Vector2 = (to - from).orthogonal().normalized() * sin(j / 8.0 * PI) * 26.0 * s
			if s != 0.0 and bow.dot(from - along(a.line, at)[0]) < 0.0:
				bow = -bow
			line.append(m.ashore(from.lerp(to, j / 8.0) + bow))
		a.arrows.append({"line": tidy(line, 16.0), "got": 0.0, "at": m.hour})
	a.since = m.hour
	_forget(m, k)


# ---------------------------------------------------------------- pockets

## Who is cut off together with whom. Three hours after three hours they grow weaker; in the end they give up.
static func pockets(m) -> void:
	var out: Array = []
	for team in 2:
		var net: PackedByteArray = m.network(team)
		var left: Array = []
		for i in m.units.size():
			var u = m.units[i]
			if u.team == team and u.men > 0 and not m.supplied(u, net):
				left.append(i)
		while not left.is_empty():
			var ring: Array = [left.pop_back()]
			var k := 0
			while k < ring.size():
				for i in left.duplicate():
					if m.units[i].p.distance_to(m.units[ring[k]].p) < 120.0:
						ring.append(i)
						left.erase(i)
				k += 1
			var mean := Vector2.ZERO
			var men := 0
			for i in ring:
				mean += m.units[i].p / ring.size()
				men += m.units[i].men
			var old = null
			for p in m.pockets:
				if p.team == team and p.who.any(func(i): return i in ring):
					old = p
			out.append({"team": team, "who": ring, "p": mean, "men": men, "since": old.since if old != null else m.hour})
			if ring.size() > 1 and (old == null or old.who.size() < 2):
				m.tell("pocket", "%d divisions with %d men are surrounded %s." % [ring.size(), men, m.where(mean)], -1 if team == m.side else 1, mean)
	for p in m.pockets:  # has somebody got through to them?
		var left: Array = p.who.filter(func(i): return m.units[i].men > 0)
		if p.who.size() > 1 and not left.is_empty() and not out.any(func(q): return q.who.any(func(i): return i in left)):
			m.tell("pocket", "The ring %s is broken." % m.where(p.p), 1 if p.team == m.side else -1, p.p)
	m.pockets = out


# ---------------------------------------------------------------- high command

static func command(m) -> void:
	if m.cmd < 0 or m.auto[m.side] or m.result != "":
		return
	var k: int = m.side * COUNT + m.cmd
	var a: Dictionary = m.armies[k]
	if m.task.is_empty():
		if m.hour >= m.task_at and m.hour % 3 == 0:
			_set_task(m, k, a)
		return
	var ours: bool = m.held(m.task.city) == m.side
	var over: bool = m.hour >= m.task.due
	if m.task.kind == "take" and ours or m.task.kind == "hold" and over and ours:
		m.trust = mini(100, m.trust + 12)
		for j in 5:
			m.stock[m.side][j] = mini(99, m.stock[m.side][j] + [6, 6, 5, 5, 5][j])
		m.tell("command", "High command is satisfied: %s %s. Stores are on their way." % [m.NAMES[m.task.city], "is taken" if m.task.kind == "take" else "was held"], 1, m.points[m.task.city])
	elif over or m.task.kind == "hold" and not ours:
		m.trust = maxi(0, m.trust - 12)
		m.tell("command", "High command is displeased: %s %s." % [m.NAMES[m.task.city], "was not taken in time" if m.task.kind == "take" else "has been lost"], -1, m.points[m.task.city])
	else:
		return
	m.task = {}
	m.task_at = m.hour + 9


static func _set_task(m, k: int, a: Dictionary) -> void:
	if a.line.size() < 2:
		return
	var best := -1
	var score := INF
	var push: bool = a.team == m.scenario
	for n in 64:
		if (m.held(n) == a.team) == push:
			continue
		var d: float = beside(a.line, m.points[n])[1]
		if d > (360.0 if push else 170.0) or d < 24.0:
			continue
		var v := d
		if push:
			var on := INF
			for o in m.objectives:
				if m.held(o) != a.team:
					on = minf(on, m.points[o].distance_to(m.points[n]))
			v += minf(on, 900.0) * 0.5
		if v < score:
			score = v
			best = n
	if best < 0:
		m.task_at = m.hour + 24
		return
	var far: float = beside(a.line, m.points[best])[1]
	m.task = {"kind": "take" if push else "hold", "city": best, "due": m.hour + (int(clampf(far * 1.3 + 84.0, 120.0, 420.0)) / 24 * 24 if push else 168)}
	m.tell("command", "Order of high command: %s %s." % ["take" if push else "hold", m.NAMES[best]], 0, m.points[best])


## Why something cannot be asked for now, or "".
static func refusal(m, what: String) -> String:
	if m.trust < ASKS[what][0]:
		return "High command has lost confidence in you."
	var wait: int = int(m.asked.get(what, -9999)) + ASKS[what][1] - m.hour
	if wait > 0:
		return "Already granted. Ask again in %d hours." % wait
	if what == "help" and _beside(m).is_empty():
		return "Your neighbours are already attacking."
	return ""


static func _beside(m) -> Array:
	var k: int = m.side * COUNT + m.cmd
	return [k - 1, k + 1].filter(func(j): return j >= m.side * COUNT and j < m.side * COUNT + COUNT and m.armies[j].plan == "hold" and m.armies[j].line.size() > 1 and who(m, j).size() > 1)


static func ask(m, what: String) -> bool:
	m.note = refusal(m, what)
	if m.cmd < 0 or m.note != "":
		return false
	var k: int = m.side * COUNT + m.cmd
	var a: Dictionary = m.armies[k]
	var mid: Vector2 = along(a.line, length(a.line) * 0.5)[0] if a.line.size() > 1 else m.units[0].p
	match what:
		"reserves":
			var best := -1
			for n in 64:
				var d: float = m.points[n].distance_to(mid)
				if m.held(n) == m.side and m.network(m.side)[m.cell(m.points[n])] == 1 and d > 50.0 and (best < 0 or d < m.points[best].distance_to(mid)):
					best = n
			if best < 0:
				m.note = "There is no city of ours to unload them in."
				return false
			m.forming.append({"team": m.side, "city": best, "kind": 3 if m.rng.randf() < 0.4 else 0, "due": m.hour + 48, "army": k})
			m.note = "High command sends a division. It is unloaded in %s in two days." % m.NAMES[best]
		"stores":
			for j in 5:
				m.stock[m.side][j] = mini(99, m.stock[m.side][j] + [8, 10, 8, 6, 6][j])
			for n in 64:
				if 0 in m.sites[n] and m.held(n) == m.side and m.points[n].distance_to(mid) < 260.0:
					m.store[n] = minf(m.FULL, m.store[n] + 180.0)
			m.note = "High command sends stores, and fills the depots behind your front."
		"air":
			a.air = m.hour + 48
			m.note = "Bombers support the %s for two days, whenever they can fly." % a.name
		"help":
			var to: Vector2 = a.arrows[0].line[-1] if not a.arrows.is_empty() else _goal(m, a, true)
			for j in _beside(m):
				var b: Dictionary = m.armies[j]
				aim_at(m, j, to)
				b.prep = maxf(b.prep, 60.0)
				launch(m, j)
			m.note = "Your neighbours attack in the same direction."
	m.trust -= ASKS[what][0]
	m.asked[what] = m.hour
	return true
