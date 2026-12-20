class_name PerfOverlay
extends CanvasLayer
## Discreet tactical performance profiler toggled with F3 (Menu & In-Game).
## Displays live FPS, Frame Time (ms), CPU Process/Physics (ms), Draw Calls,
## Triangles/Primitives, Visible Objects, VRAM (MB), Node Count, and subsystem timings.

var _panel: PanelContainer
var _lbl: Label
var _acc := 0.0
var _frame_sum := 0.0
var _frame_cnt := 0
var _visible_state := false
var battle_ref: Node = null
var last_ai_tick_ms := 0.0
var last_frontline_ms := 0.0
var last_vfx_ms := 0.0
var last_ui_ms := 0.0


func _ready() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	_panel.position = Vector2(14, 52)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.067, 0.075, 0.086, 0.82)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.18)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	_panel.add_theme_stylebox_override("panel", sb)

	_lbl = Label.new()
	_lbl.add_theme_font_override("font", UiKit.mono())
	_lbl.add_theme_font_size_override("font_size", 11)
	_lbl.add_theme_color_override("font_color", Color(0.92, 0.91, 0.89))
	_lbl.text = "PERF [F3]"
	_panel.add_child(_lbl)
	add_child(_panel)
	_panel.visible = _visible_state


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		_visible_state = not _visible_state
		_panel.visible = _visible_state


func _process(delta: float) -> void:
	if not _visible_state:
		return
	_acc += delta
	_frame_sum += delta * 1000.0
	_frame_cnt += 1
	if _acc < 0.25:
		return
	var avg_ft := _frame_sum / float(maxi(1, _frame_cnt))
	_acc = 0.0
	_frame_sum = 0.0
	_frame_cnt = 0

	var fps := Performance.get_monitor(Performance.TIME_FPS)
	var proc_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var phys_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var objs := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var sold_n := 0
	var tank_n := 0
	if battle_ref != null and is_instance_valid(battle_ref):
		if "soldiers" in battle_ref:
			sold_n = battle_ref.soldiers.size()
		if "tanks" in battle_ref:
			tank_n = battle_ref.tanks.size()
	var q_names := ["LOW", "MED", "HIGH"]
	var q_idx := clampi(int(Settings.video.get("quality", 1)), 0, 2)
	_lbl.text = (
		"PERF PROFILER [F3] · QUALITY: %s\n"
		+ "FPS: %.0f  |  FRAME: %.2f ms\n"
		+ "CPU PROC: %.2f ms  |  PHYS: %.2f ms\n"
		+ "DRAWS: %d  |  TRIS: %dk  |  OBJS: %d\n"
		+ "VRAM: %.1f MB  |  NODES: %d\n"
		+ "UNITS: %d INF / %d TANKS\n"
		+ "AI/FRONT/VFX/UI: %.1f / %.1f / %.1f / %.1f ms"
	) % [
		q_names[q_idx], fps, avg_ft, proc_ms, phys_ms,
		draws, prims / 1000, objs, vram_mb, nodes,
		sold_n, tank_n, last_ai_tick_ms, last_frontline_ms, last_vfx_ms, last_ui_ms,
	]


static func snapshot_metrics(battle: Node = null) -> Dictionary:
	return {
		"fps": roundf(Performance.get_monitor(Performance.TIME_FPS) * 10.0) / 10.0,
		"frame_ms": roundf(Performance.get_monitor(Performance.TIME_PROCESS) * 100000.0) / 100.0,
		"cpu_phys_ms": roundf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 100000.0) / 100.0,
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"vram_mb": roundf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0) * 10.0) / 10.0,
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"soldiers": battle.soldiers.size() if (battle != null and "soldiers" in battle) else 0,
		"tanks": battle.tanks.size() if (battle != null and "tanks" in battle) else 0,
	}
