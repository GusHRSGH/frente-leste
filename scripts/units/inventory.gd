class_name Inventory
extends RefCounted
## What one man wears and carries. Worn pieces sit in slots (ItemDb.SLOTS), some of them have room
## inside: a grid of cells, as many as the bag is big. Ammunition, grenades and dressings exist only
## here; the soldier's counters read them (Soldier.ammo_reserve, grenades, at_count).
## A heap on the ground and a dead man's kit are inventories too.

signal changed


## A thing, or several alike in one place. `box` is the room inside, if it has any.
class Item:
	var id := ""
	var n := 1
	var at := Vector2i.ZERO
	var turned := false
	var inside: Box = null
	var rounds := 0  # in the weapon; sips in the canteen

	func _init(what: String, count := 1) -> void:
		id = what
		n = count
		rounds = int(ItemDb.T[what].get("sips", 0))
		var g: Array = ItemDb.T[what].get("grid", [])
		if not g.is_empty():
			inside = Box.new(g[0], g[1])

	func cells() -> Rect2i:
		return Rect2i(at, ItemDb.size_of(id, turned))

	func kg() -> float:
		var d: Dictionary = ItemDb.T[id]
		var out := float(d["kg"]) * n
		if inside != null:
			for i: Item in inside.items:
				out += i.kg()
		if d.has("gun") and rounds > 0:
			out += rounds * 0.03
		return out


class Box:
	var w := 1
	var h := 1
	var items: Array = []

	func _init(wide: int, high: int) -> void:
		w = wide
		h = high

	func fits(id: String, at: Vector2i, turned: bool, but: Item = null) -> bool:
		var r := Rect2i(at, ItemDb.size_of(id, turned))
		if r.position.x < 0 or r.position.y < 0 or r.end.x > w or r.end.y > h:
			return false
		for i: Item in items:
			if i != but and i.cells().intersects(r):
				return false
		return true

	## [place, turned] or [].
	func room_for(id: String, but: Item = null) -> Array:
		for turned in [false, true]:
			var s := ItemDb.size_of(id, turned)
			if turned and s.x == s.y:
				break
			for y in range(h - s.y + 1):
				for x in range(w - s.x + 1):
					if fits(id, Vector2i(x, y), turned, but):
						return [Vector2i(x, y), turned]
		return []

	func at_cell(c: Vector2i) -> Item:
		for i: Item in items:
			if i.cells().has_point(c):
				return i
		return null


var worn := {}  # slot -> Item
var ground: Box = null  # a heap on the ground: everything lies here
var where := Vector3.ZERO  # of the heap
var _counts := {}
var _kg := -1.0


func touch() -> void:
	_counts.clear()
	_kg = -1.0
	changed.emit()


## Every grid, in the order in which things are put away: [Box, the item it belongs to].
func boxes() -> Array:
	if ground != null:
		return [[ground, null]]
	var out := []
	for s in ["pouch", "belt", "uniform", "holster", "side", "mask", "back"]:
		if worn.has(s) and (worn[s] as Item).inside != null:
			out.append([(worn[s] as Item).inside, worn[s]])
	return out


func all_items() -> Array:
	var out := worn.values()
	for b in boxes():
		out.append_array((b[0] as Box).items)
	return out


func count(id: String) -> int:
	if not _counts.has(id):
		var n := 0
		for b in boxes():
			for i: Item in (b[0] as Box).items:
				if i.id == id:
					n += i.n
		_counts[id] = n
	return _counts[id]


func kg() -> float:
	if _kg < 0.0:
		_kg = 0.0
		for i: Item in worn.values():
			_kg += i.kg()
		if ground != null:
			for i: Item in ground.items:
				_kg += i.kg()
	return _kg


## Puts things away wherever there is room; returns how many would not fit.
func add(id: String, n := 1, only: Box = null) -> int:
	if n <= 0 or id == "":
		return n
	var most := ItemDb.stack_of(id)
	var list := [[only, null]] if only != null else boxes()
	for b in list:  # fill up what is already open
		for i: Item in (b[0] as Box).items:
			if i.id == id and i.n < most and n > 0:
				var k := mini(most - i.n, n)
				i.n += k
				n -= k
	for b in list:
		while n > 0:
			var spot := (b[0] as Box).room_for(id)
			if spot.is_empty():
				break
			var it := Item.new(id, mini(most, n))
			it.at = spot[0]
			it.turned = spot[1]
			(b[0] as Box).items.append(it)
			n -= it.n
	touch()
	return n


## Takes things out, the smallest lots first; returns how many there were.
func take(id: String, n := 1) -> int:
	var left := n
	while left > 0:
		var least: Item = null
		var from: Box = null
		for b in boxes():
			for i: Item in (b[0] as Box).items:
				if i.id == id and (least == null or i.n < least.n):
					least = i
					from = b[0]
		if least == null:
			break
		var k := mini(least.n, left)
		least.n -= k
		left -= k
		if least.n <= 0:
			from.items.erase(least)
	if left < n:
		touch()
	return n - left


func set_count(id: String, n: int) -> void:
	var have := count(id)
	if n > have:
		add(id, n - have)
	elif n < have:
		take(id, have - n)


func wear(id: String) -> Item:
	var it := Item.new(id)
	worn[ItemDb.T[id]["slot"]] = it
	touch()
	return it


# ---------------------------------------------------------------- moving things about

func holder_of(it: Item) -> Box:
	for b in boxes():
		if it in (b[0] as Box).items:
			return b[0]
	return null


func has(it: Item) -> bool:
	return it in worn.values() or holder_of(it) != null


func slot_of(it: Item) -> String:
	for s: String in worn:
		if worn[s] == it:
			return s
	return ""


## May it be worn there? Weapons go into the hands or over the shoulder, a pistol also into its holster's grid.
static func may_wear(it: Item, slot: String) -> bool:
	var s := String(ItemDb.T[it.id].get("slot", ""))
	return s == slot or (s == "primary" and slot == "sling")


## A full bag does not go into another bag.
static func may_pack(it: Item, into: Box) -> bool:
	return it.inside == null or it.inside.items.is_empty() or into.w >= 10


## Leaves this inventory, with everything inside it.
func lift(it: Item) -> void:
	var s := slot_of(it)
	if s != "":
		worn.erase(s)
	else:
		var b := holder_of(it)
		if b != null:
			b.items.erase(it)
	touch()


func put(it: Item, into: Box, at: Vector2i, turned: bool) -> bool:
	if not may_pack(it, into):
		return false
	var there := into.at_cell(at)
	if there != null and there != it and there.id == it.id and there.n < ItemDb.stack_of(it.id):
		var k := mini(ItemDb.stack_of(it.id) - there.n, it.n)
		there.n += k
		it.n -= k
		touch()
		return it.n <= 0
	if not into.fits(it.id, at, turned, it):
		return false
	it.at = at
	it.turned = turned
	if it not in into.items:
		into.items.append(it)
	touch()
	return true


## Finds a place by itself: worn if that slot is free, else in a bag.
func stow(it: Item) -> bool:
	var s := String(ItemDb.T[it.id].get("slot", ""))
	if ground == null and s != "":
		for want in ([s, "sling"] if s == "primary" else [s]):
			if not worn.has(want):
				worn[want] = it
				touch()
				return true
	if ItemDb.stack_of(it.id) > 1:
		it.n = add(it.id, it.n)
		return it.n <= 0
	for b in boxes():
		var spot := (b[0] as Box).room_for(it.id)
		if not spot.is_empty() and put(it, b[0], spot[0], spot[1]):
			return true
	return false


static func heap(at: Vector3) -> Inventory:
	var h := Inventory.new()
	h.ground = Box.new(10, 14)
	h.where = at
	return h


# ---------------------------------------------------------------- what is seen on him

## Names of the pieces that hang on him now (Gear), sorted: men who carry the same share one mesh.
func pieces() -> PackedStringArray:
	var out := PackedStringArray()
	for s: String in worn:
		for p in ItemDb.T[(worn[s] as Item).id].get("show", []):
			out.append(p)
	if worn.has("belt"):  # behind the belt, in the order they were pushed in
		var hung := {}
		for i: Item in (worn["belt"] as Item).inside.items:
			var h := String(ItemDb.T[i.id].get("hang", ""))
			if h != "" and int(hung.get(h, 0)) < 2:
				hung[h] = int(hung.get(h, 0)) + 1
				out.append("%s_%d" % [h, hung[h]])
	if count("belt_792") >= 100 and worn.has("belt"):
		out.append("de_mgbelts")
	out.sort()
	return out


# ---------------------------------------------------------------- issue

## The kit of his army and his job. `dressed`: uniform and hat from Wardrobe. `load` rounds, `bombs` grenades and `at` [item, count] always fit.
func issue(side: String, role: String, rank: String, gun: String, rounds: int, bombs: int, bomb: String, at: Array, rng: RandomNumberGenerator, dressed := {}) -> void:
	var de := side == "de"
	var officer := role == "officer" and rank == "officer"
	var crew := role == "crew"
	var head := "helmet"
	if crew:
		head = "beret" if de else "tanker"
	elif officer:
		head = "cap"
	elif role == "medic":
		head = "medhelmet"
	elif rng.randf() < (0.12 if de else 0.45):
		head = "fieldcap" if de else "pilotka"
	var hat: String = dressed.get("head", "")  # Wardrobe.dress
	wear(hat if hat != "" else side + "_" + head)
	wear(gun)
	wear(dressed.get("suit", ("de_panzer" if de else "su_overall") if crew else ("de_tunic" if de else "su_tunic")))
	wear("su_belt" if not de else ("de_belt_plain" if crew or officer or role == "medic" else "de_belt"))
	if gun in ["p08", "tt33"] or officer or role == "mg" or crew:
		wear("de_holster" if de else "su_holster")
	if role == "medic":
		wear("de_medbag" if de else "su_medbag")
	elif role == "officer" or role == "observer":
		wear("de_mapcase" if de else "su_mapcase")
		wear("de_binoc" if de else "su_binoc")
	elif not crew:
		wear("de_breadbag" if de else "su_gasbag")
	match gun:
		"kar98k", "kar98k_zf", "g43": wear("de_pouches")
		"mosin", "mosin_pu", "mosin_pe", "svt40": wear("su_pouches")
		"mp40", "stg44": wear("de_pouches_mp")
		"ppsh41", "ppd40", "pps43": wear("su_drumpouch")
		"mg34", "mg42": wear("de_ammobox")
		"dp28": wear("su_panbag")
	if not crew and not officer:
		wear("de_canteen" if de else "su_canteen")
		if role != "medic" and (role == "engineer" or rng.randf() < 0.6):
			wear("de_spade" if de else "su_spade")
		if de and rng.randf() < 0.75:
			wear("de_mask")
		if de and gun.begins_with("kar98k") and rng.randf() < 0.8:
			wear("de_bayonet")
		if rng.randf() < 0.72 and role != "medic":
			var r := rng.randf()
			if de:
				wear("de_aframe" if r < 0.45 else ("de_tent" if r < 0.8 else "de_pack"))
			else:
				wear("su_coat" if r < 0.45 else "su_sidor")
	if gun in ["legrw36", "rm40", "grw34", "pm37", "pzb39", "ptrd41", "ptrs41", "panzerfaust"] or role in ["engineer", "observer", "radio_op"]:
		wear("de_pack" if de else "su_sidor")
	var feed := ItemDb.load_for(gun)
	add("bandage", 4 if role == "medic" else 2, (worn["uniform"] as Item).inside)
	if worn.has("holster") and gun not in ["p08", "tt33"]:
		var pistol := Item.new("p08" if de else "tt33")
		pistol.rounds = 8
		(worn["holster"] as Item).inside.items.append(pistol)
	# The order matters: what he fights with comes first, then what keeps him alive.
	for i in range(bombs):
		add(bomb, 1, (worn["belt"] as Item).inside)
	if not at.is_empty():
		var left := int(at[1])
		while left > 0 and add(at[0], 1, (worn["belt"] as Item).inside) == 0:
			left -= 1
		add(at[0], left)
	var over := add(feed, rounds)
	if over > 0:  # he needs a bag for that
		var before: Item = worn.get("back")
		wear("de_pack" if de else "su_sidor")
		if before != null and before.inside != null:  # what was in the smaller one goes along
			for i: Item in before.inside.items:
				if i.id == feed:
					over += i.n
				else:
					stow(i)
		over = add(feed, over)
	if over > 0:
		push_warning("[Inventory] %d of %s do not fit on a %s with %s" % [over, feed, role, gun])
	if role == "medic":
		add("bandage", 10)
		add("medkit", 2)
	if role == "engineer":
		add("repair_kit", 1)
		add("satchel_de" if de else "satchel_su", 1)
		add("mine_at_de" if de else "mine_at_su", 2)
		add("mine_ap_de" if de else "mine_ap_su", 2)
		add("supply_crate", 1)
	if role == "observer" or role == "radio_op":
		add("flare_gun", 2)
	if worn.has("holster") and gun not in ["p08", "tt33"]:
		add("mag_p08" if de else "mag_tt", 8)
	if role == "assistant":
		add("belt_792" if de else "pan_dp", 100 if de else 47)
	for small in [["bread", 0.45], ["tin", 0.4], ["tobacco", 0.5], ["letters", 0.3], ["medkit", 0.06]]:
		if not crew and rng.randf() < float(small[1]):
			add(small[0])
	touch()
