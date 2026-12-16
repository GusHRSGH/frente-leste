extends CanvasLayer
## Minimal HUD: help, pause banner, selected soldiers, event log, end message, drag box.

const HELP := """LMB select / drag box    RMB move (they take cover at the destination)
RMB on a visible enemy: focus fire    G throw grenade at cursor (they also throw on their own)
Z stand  X crouch  C prone  V auto posture    H hold position (no auto cover)
1-3 select squad, 4-7 select tank (twice: centre camera)   ` select all   ESC deselect
SPACE pause (orders work while paused)    WASD pan  Q/E rotate  wheel zoom
F1 hide help    R restart"""

var battle
var mono: SystemFont
var help_label: Label
var pause_label: Label
var info_label: Label
var log_label: Label
var end_label: Label
var drag_rect: ColorRect
var drag_border: ReferenceRect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mono = SystemFont.new()
	mono.font_names = PackedStringArray(["DejaVu Sans Mono", "Consolas", "Menlo", "monospace"])
	help_label = _label(14)
	help_label.text = HELP
	pause_label = _label(22)
	pause_label.text = "PAUSED - orders still work"
	pause_label.visible = false
	info_label = _label(14)
	log_label = _label(13)
	end_label = _label(30)
	end_label.visible = false
	drag_rect = ColorRect.new()
	drag_rect.color = Color(1, 1, 1, 0.07)
	drag_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_rect.visible = false
	add_child(drag_rect)
	drag_border = ReferenceRect.new()
	drag_border.editor_only = false
	drag_border.border_color = Color(1, 1, 1, 0.8)
	drag_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_border.visible = false
	add_child(drag_border)


func _label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", mono)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.93, 0.92, 0.88))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func toggle_help() -> void:
	help_label.visible = not help_label.visible


func set_paused(p: bool, text := "PAUSED - orders still work") -> void:
	pause_label.text = text
	pause_label.visible = p


func show_end(text: String) -> void:
	end_label.text = text
	end_label.visible = true


func set_drag(rect: Rect2, on: bool) -> void:
	drag_rect.visible = on
	drag_border.visible = on
	drag_rect.position = rect.position
	drag_rect.size = rect.size
	drag_border.position = rect.position
	drag_border.size = rect.size


func _process(_delta: float) -> void:
	if battle == null:
		return
	var vs := get_viewport().get_visible_rect().size
	help_label.position = Vector2(12, 10)
	pause_label.position = Vector2((vs.x - pause_label.size.x) * 0.5, 70)
	end_label.position = Vector2((vs.x - end_label.size.x) * 0.5, vs.y * 0.4)

	var lines: Array[String] = []
	# One line per squad, then details of the selected men (if not too many).
	for sq in range(battle.squad_count):
		var active := 0
		var down := 0
		var mor := 0.0
		var pinned := 0
		var sel := 0
		for s in battle.soldiers:
			if s.team != battle.player_team or s.squad_id != sq:
				continue
			if s.is_active():
				active += 1
				mor += s.morale
				if s.is_pinned():
					pinned += 1
				if s.selected:
					sel += 1
			elif s.is_down():
				down += 1
		var mark := ">" if sel > 0 else " "
		lines.append("%s[%d] %-14s %2d in action  %d down  %d pinned  morale %3d" % [
			mark, sq + 1, battle.squad_name(battle.player_team, sq), active, down, pinned,
			int(mor / maxf(1.0, active))])
	var tk_i := 0
	for t in battle.tanks:
		if t.team != battle.player_team:
			continue
		lines.append("%s[%d] %-14s crew %d/%d  AP %3d HE %3d  %s" % [">" if t.selected else " ", battle.squad_count + 1 + tk_i,
			t.display_name, t.crew_alive(), t.crew.size(), t.ammo.get("AP", 0), t.ammo.get("HE", 0), t.status_text()])
		tk_i += 1
	if not battle.selected.is_empty() and battle.selected.size() <= 10:
		lines.append("")
		for s in battle.selected:
			if not is_instance_valid(s):
				continue
			if s.has_method("is_tank"):
				lines.append(" %s - %s, %s" % [s.display_name, s.def["name"], s.def["gun"]["name"]])
				for c in s.crew:
					var st := "KIA" if not c["alive"] else ("bailed out" if c["out"] else "HP %d%s" % [int(c["health"]), " (changing seats)" if c["moving"] > 0.0 else ""])
					lines.append("   %-28s %-17s at %-9s %s" % [c["name"], c["title"], s._station_word(c["seat"]), st])
				var mods: Array[String] = []
				for m in s.modules:
					if m["state"] > 0:
						mods.append("%s %s" % [m["id"], "destroyed" if m["state"] == 2 else "damaged"])
				for v in s.vision_damage.keys():
					if s.vision_damage[v] > 0:
						mods.append("%s vision %s" % [v, "smashed" if s.vision_damage[v] >= 2 else "cracked"])
				lines.append("   Damage: %s   Nerve %d   %s" % [", ".join(mods) if not mods.is_empty() else "none", int(s.nerve), "buttoned up" if s.buttoned else "commander head-out"])
				continue
			lines.append(" %-27s %-9s HP %3d  %-7s %2d/%-3d G%d  Morale %3d  Supp %3d  %s" % [
				s.display_name, s.role, int(s.health), s.weapon["name"].left(7),
				s.ammo_mag, s.ammo_reserve, s.grenades, int(s.morale), int(s.suppression), s.status_text()])
	elif battle.selected.size() > 10:
		lines.append("")
		lines.append(" %d men selected" % battle.selected.size())
	var own: Array = battle.active_soldiers(battle.player_team)
	lines.append("%s: %d in action    Enemy contacts: %d    Time %s" % [
		battle.team_name(battle.player_team), own.size(), battle.visible_enemies(battle.player_team).size(),
		battle.time_string()])
	info_label.text = "\n".join(PackedStringArray(lines))
	info_label.position = Vector2(12, vs.y - info_label.size.y - 12)

	var ev: Array = battle.event_log
	var start := maxi(0, ev.size() - 9)
	log_label.text = "\n".join(PackedStringArray(ev.slice(start)))
	log_label.position = Vector2(vs.x - log_label.size.x - 12, 10)
	# Long lines would run over the help text: drop the log below it.
	if help_label.visible and log_label.position.x < help_label.position.x + help_label.size.x + 16:
		log_label.position.y = help_label.position.y + help_label.size.y + 10
