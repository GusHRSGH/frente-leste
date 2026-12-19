class_name MapCode
extends RefCounted
## Deterministic Mulberry32 PRNG + compact shareable Map Code encoder/decoder.
## Format: <B><SZ>-<C>C<T>T<I>I-R<R>H<H>W<W>-<ST><G><TM>-<HASH4>
## Example: W1-1C4T1I-R1H1W1-FRD-7L8W  (also accepts shorter W2-1C4T-R1H1W1-F-7L8W)

const BASE36 := "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"


class Mulberry32:
	var state: int = 1

	func _init(seed_int: int) -> void:
		state = seed_int & 0xFFFFFFFF
		if state == 0:
			state = 0x6D2B79F5

	func next_u32() -> int:
		state = (state + 0x6D2B79F5) & 0xFFFFFFFF
		var t: int = state
		t = _imul32(t ^ ((t >> 15) & 0xFFFFFFFF), t | 1)
		t = (t ^ ((t + _imul32(t ^ ((t >> 7) & 0xFFFFFFFF), t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF
		return (t ^ ((t >> 14) & 0xFFFFFFFF)) & 0xFFFFFFFF

	func next_f() -> float:
		return float(next_u32()) / 4294967296.0

	func range_f(lo: float, hi: float) -> float:
		return lo + (hi - lo) * next_f()

	func range_i(lo: int, hi: int) -> int:
		if hi <= lo:
			return lo
		return lo + int(next_u32() % (hi - lo + 1))

	func pick(arr: Array):
		return arr[int(next_u32() % arr.size())]

	func sub(salt: String) -> Mulberry32:
		var h := state
		for i in range(salt.length()):
			h = ((h * 33) ^ salt.unicode_at(i)) & 0xFFFFFFFF
		return Mulberry32.new(h)

	static func _imul32(a: int, b: int) -> int:
		var ah := (a >> 16) & 0xFFFF
		var al := a & 0xFFFF
		var bh := (b >> 16) & 0xFFFF
		var bl := b & 0xFFFF
		return (((al * bl) + ((((ah * bl + al * bh) & 0xFFFF) << 16))) & 0xFFFFFFFF)


static func hash_string(s: String) -> int:
	var h: int = 2166136261
	for i in range(s.length()):
		h = (h ^ s.unicode_at(i)) & 0xFFFFFFFF
		h = Mulberry32._imul32(h, 16777619)
	return h & 0xFFFFFFFF


static func random_suffix() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var out := ""
	for _i in range(4):
		out += BASE36[rng.randi() % BASE36.length()]
	return out


static func increment_suffix(suffix: String, step: int = 1) -> String:
	var v := 0
	var up := suffix.to_upper()
	for i in range(up.length()):
		var idx := BASE36.find(up[i])
		v = v * 36 + maxi(idx, 0)
	v = (v + step) % (36 * 36 * 36 * 36)
	var out := ""
	for _i in range(4):
		out = BASE36[v % 36] + out
		v /= 36
	return out


static func encode(p: Dictionary) -> String:
	var b_ch := str(p.get("biome", "WINTER"))[0]
	var sz_i := maxi(0, MapGenConfig.SIZES.find(str(p.get("size", "MEDIUM")))) + 1
	var c_i := clampi(int(p.get("cities", 1)), 0, MapGenConfig.CITIES_MAX)
	var t_i := clampi(int(p.get("towns", 4)), 0, MapGenConfig.TOWNS_MAX)
	var ind_i := clampi(int(p.get("industry", 1)), 0, MapGenConfig.INDUSTRY_MAX)
	var r_i := maxi(0, MapGenConfig.RIVERS.find(str(p.get("rivers", "ONE"))))
	var h_i := maxi(0, MapGenConfig.HILLS.find(str(p.get("hills", "SOME"))))
	var w_i := maxi(0, MapGenConfig.WOODS.find(str(p.get("woods", "SOME"))))
	var st_ch := str(p.get("starts", "FACING"))[0]
	var g_str := str(p.get("ground", "REALISTIC"))
	var g_ch := "G" if g_str == "ROUGH" else g_str[0]
	var tm_str := str(p.get("time", "DAY"))
	var tm_ch := "U" if tm_str == "DUSK" else ("A" if tm_str == "DAWN" else tm_str[0])
	var suf := str(p.get("seed_suffix", "7L8W")).to_upper().substr(0, 4)
	while suf.length() < 4:
		suf += "0"
	return "%s%d-%dC%dT%dI-R%dH%dW%d-%s%s%s-%s" % [b_ch, sz_i, c_i, t_i, ind_i, r_i, h_i, w_i, st_ch, g_ch, tm_ch, suf]


static func decode(code_str: String) -> Dictionary:
	var clean := code_str.strip_edges().to_upper()
	var parts := clean.split("-")
	if parts.size() < 5:
		return {}
	var p := MapGenConfig.default_params()
	# Part 0: Biome + Size (e.g. W2)
	var p0 := parts[0]
	if p0.length() < 2:
		return {}
	var b_map := {"W": "WINTER", "A": "AUTUMN", "S": "SUMMER", "D": "DESERT"}
	if not b_map.has(p0[0]):
		return {}
	p["biome"] = b_map[p0[0]]
	var sz_idx := clampi(int(p0.substr(1)) - 1, 0, MapGenConfig.SIZES.size() - 1)
	p["size"] = MapGenConfig.SIZES[sz_idx]

	# Part 1: Cities/Towns/Industry (e.g. 1C4T1I or 1C4T)
	var p1 := parts[1]
	var ci := p1.find("C")
	var ti := p1.find("T")
	if ci <= 0 or ti <= ci:
		return {}
	p["cities"] = clampi(int(p1.substr(0, ci)), 0, MapGenConfig.CITIES_MAX)
	p["towns"] = clampi(int(p1.substr(ci + 1, ti - ci - 1)), 0, MapGenConfig.TOWNS_MAX)
	var ii := p1.find("I")
	if ii > ti:
		p["industry"] = clampi(int(p1.substr(ti + 1, ii - ti - 1)), 0, MapGenConfig.INDUSTRY_MAX)

	# Part 2: R<r>H<h>W<w>
	var p2 := parts[2]
	var ri := p2.find("R")
	var hi := p2.find("H")
	var wi := p2.find("W")
	if ri < 0 or hi < 0 or wi < 0:
		return {}
	p["rivers"] = MapGenConfig.RIVERS[clampi(int(p2.substr(ri + 1, hi - ri - 1)), 0, MapGenConfig.RIVERS.size() - 1)]
	p["hills"] = MapGenConfig.HILLS[clampi(int(p2.substr(hi + 1, wi - hi - 1)), 0, MapGenConfig.HILLS.size() - 1)]
	p["woods"] = MapGenConfig.WOODS[clampi(int(p2.substr(wi + 1)), 0, MapGenConfig.WOODS.size() - 1)]

	# Part 3: Starts (+ optional Ground + Time)
	var p3 := parts[3]
	if p3.length() < 1:
		return {}
	var st_map := {"F": "FACING", "D": "DIAGONAL", "R": "RANDOM"}
	if st_map.has(p3[0]):
		p["starts"] = st_map[p3[0]]
	if p3.length() >= 2:
		var g_map := {"R": "REALISTIC", "B": "BALANCED", "F": "FLAT"}
		if p3[1] == "G":
			p["ground"] = "ROUGH"
		elif g_map.has(p3[1]):
			p["ground"] = g_map[p3[1]]
	if p3.length() >= 3:
		var t_map := {"D": "DAY", "U": "DUSK", "A": "DAWN", "N": "NIGHT"}
		if t_map.has(p3[2]):
			p["time"] = t_map[p3[2]]

	# Part 4: 4-char seed suffix
	var p4 := parts[4].substr(0, 4)
	if p4.length() < 2:
		return {}
	p["seed_suffix"] = p4
	return p
