extends Node
class_name SandboxUI

## Forged Gothic Collapsible Sandbox Drawer, Live Physics Telemetry Strip,
## Armed Brush Banner & Active Mastery Drill Card for The Crucible Proving Grounds!

const Arena = preload("res://scripts/SandboxArena.gd")
const HeroDrills = preload("res://scripts/HeroDrillLibrary.gd")
const GothicFrame = preload("res://scripts/GothicFrameOverlay.gd")
const IconBank = preload("res://scripts/IconBank.gd")

var m: Node2D = null
var sb: SandboxController = null
var root_ctrl: Control = null

var drawer_open: bool = true
var active_tab: String = "BAYS" # "BAYS" | "SPAWN" | "KIT" | "DRILLS"
var drill_filter: String = "HERO" # "HERO" | "ALL_HEROES" | "PHYSICS"

var drawer_panel: PanelContainer = null
var collapsed_btn: Button = null
var tab_btns: Dictionary = {}
var tab_body: VBoxContainer = null

var bay_btns: Dictionary = {}
var ai_btn: Button = null
var hp_btn: Button = null
var cd_btn: Button = null
var resp_btn: Button = null

var telemetry_panel: PanelContainer = null
var tele_event_lbl: Label = null
var tele_stats_lbl: Label = null
var tele_timing_lbl: Label = null
var tele_feed_lbl: Label = null

var brush_banner: PanelContainer = null
var brush_lbl: Label = null

var drill_banner: PanelContainer = null
var drill_title_lbl: Label = null
var drill_inputs_lbl: Label = null
var drill_goal_lbl: Label = null
var drill_demo_btn: Button = null

func setup(host: Node2D, controller: SandboxController, hud_layer: CanvasLayer) -> void:
	m = host
	sb = controller
	if root_ctrl != null and is_instance_valid(root_ctrl):
		root_ctrl.queue_free()

	root_ctrl = Control.new()
	root_ctrl.name = "SandboxUIRoot"
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(root_ctrl)

	_build_telemetry_strip()
	_build_active_drill_banner()
	_build_brush_banner()
	_build_collapsed_pill()
	_build_drawer()
	set_visible_all(false)

func cleanup() -> void:
	if root_ctrl != null and is_instance_valid(root_ctrl):
		root_ctrl.queue_free()
	root_ctrl = null
	drawer_panel = null
	collapsed_btn = null
	tab_btns.clear()
	bay_btns.clear()
	telemetry_panel = null
	tele_timing_lbl = null
	brush_banner = null
	drill_banner = null
	drill_inputs_lbl = null
	drill_demo_btn = null

func set_visible_all(on: bool) -> void:
	if root_ctrl == null or not is_instance_valid(root_ctrl):
		return
	root_ctrl.visible = on
	if on:
		refresh()

func toggle_drawer() -> bool:
	drawer_open = not drawer_open
	if drawer_panel != null and is_instance_valid(drawer_panel):
		drawer_panel.visible = drawer_open
	if collapsed_btn != null and is_instance_valid(collapsed_btn):
		collapsed_btn.visible = not drawer_open
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -14.0)
	return drawer_open

func set_tab(tab_id: String) -> void:
	active_tab = tab_id
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -14.0)
	_rebuild_tab_body()
	_style_tab_buttons()

func set_drill_filter(filter_id: String) -> void:
	drill_filter = filter_id
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -14.0)
	_rebuild_tab_body()

func refresh() -> void:
	if root_ctrl == null or not is_instance_valid(root_ctrl) or sb == null:
		return
	if drawer_panel != null:
		drawer_panel.visible = drawer_open
	if collapsed_btn != null:
		collapsed_btn.visible = not drawer_open
	_rebuild_tab_body()
	_style_tab_buttons()
	refresh_telemetry()
	_refresh_banners()

func refresh_bay_highlight() -> void:
	if sb == null:
		return
	for bid in bay_btns.keys():
		var btn: Button = bay_btns[bid] as Button
		if is_instance_valid(btn):
			var is_cur: bool = (str(bid) == sb.current_bay_id)
			_apply_btn_style(btn, Color("#f59e0b") if is_cur else Color("#475569"), Color(0.24, 0.14, 0.04, 0.96) if is_cur else Color(0.06, 0.07, 0.11, 0.94), Color("#fef08a") if is_cur else Color("#cbd5e1"))

func refresh_telemetry() -> void:
	if sb == null or tele_event_lbl == null or not is_instance_valid(tele_event_lbl):
		return
	var td: Dictionary = sb.telemetry
	tele_event_lbl.text = str(td.get("last_event", "READY"))
	tele_stats_lbl.text = "SPD %d px/s  ·  ARC %.2fm  ·  DMG %d  ·  BEST %dx" % [
		int(round(float(td.get("last_speed", 0.0)))),
		float(td.get("peak_height_z", 0.0)),
		int(td.get("last_damage", 0)),
		int(td.get("best_chain", 0)),
	]
	if tele_timing_lbl != null and is_instance_valid(tele_timing_lbl):
		var t_grade: String = str(td.get("timing_grade", "")).to_upper()
		var t_delta: int = int(td.get("timing_delta_ms", 0))
		var t_move: String = str(td.get("timing_move", ""))
		if t_grade == "":
			tele_timing_lbl.text = "TIMING: —"
			tele_timing_lbl.add_theme_color_override("font_color", Color("#64748b"))
		else:
			var sign_s: String = "+" if t_delta > 0 else ""
			var move_part: String = (" · %s" % t_move) if t_move != "" else ""
			tele_timing_lbl.text = "TIMING: %s (%s%dms)%s" % [t_grade, sign_s, t_delta, move_part]
			var t_col: Color = Color("#94a3b8")
			match t_grade:
				"PERFECT": t_col = Color("#4ade80")
				"GOOD": t_col = Color("#fde047")
				"EARLY": t_col = Color("#fb923c")
				"LATE": t_col = Color("#f87171")
			tele_timing_lbl.add_theme_color_override("font_color", t_col)
	var rec: Array = td.get("recent_events", [])
	if rec.is_empty():
		tele_feed_lbl.text = "F1-F6 Teleports · R Reset · Tab Drawer"
	else:
		tele_feed_lbl.text = " > ".join(PackedStringArray(rec.slice(0, 3)))

func refresh_banners_only() -> void:
	_refresh_banners()

func _refresh_banners() -> void:
	if sb == null:
		return
	if brush_banner != null and is_instance_valid(brush_banner):
		var armed: bool = (sb.active_brush_id != "")
		brush_banner.visible = armed
		if armed and brush_lbl != null:
			var bd: Dictionary = sb.get_brush_by_id(sb.active_brush_id)
			brush_lbl.text = "SPAWNER BRUSH: %s  ·  LMB Place at Cursor  ·  RMB / Esc Cancel" % str(bd.get("label", sb.active_brush_id)).to_upper()
	if drill_banner != null and is_instance_valid(drill_banner):
		var has_d: bool = (sb.active_drill_id != "")
		var demo_on: bool = sb.is_demo_active()
		drill_banner.visible = has_d or demo_on
		if has_d or demo_on:
			var dd: Dictionary = sb.get_drill_by_id(sb.demo.drill_id if demo_on else sb.active_drill_id)
			if drill_title_lbl != null:
				if demo_on:
					drill_title_lbl.text = "AI DEMO  ·  %s" % str(dd.get("title", "")).to_upper()
					drill_title_lbl.add_theme_color_override("font_color", Color("#38bdf8"))
				else:
					drill_title_lbl.add_theme_color_override("font_color", Color("#fde047"))
					if dd.has("tier"):
						var t_str: String = HeroDrills.tier_stars(int(dd.get("tier", 1)))
						var h_str: String = str(dd.get("hero_name", "Hero")).to_upper()
						drill_title_lbl.text = "%s (%s)  ·  %s" % [h_str, t_str, str(dd.get("title", "")).to_upper()]
					else:
						drill_title_lbl.text = "ACTIVE MASTERY DRILL  ·  %s" % str(dd.get("title", "")).to_upper()
			if drill_inputs_lbl != null:
				var inp_txt: String = str(dd.get("inputs", ""))
				if not demo_on and bool(dd.get("is_combo_drill", false)) and m != null and m.realtime != null and m.realtime.get("martial_combos") != null:
					var snap_b: Dictionary = m.realtime.martial_combos.get_hud_snapshot()
					if bool(snap_b.get("active", false)):
						inp_txt = "%s   |   LIVE: %s" % [inp_txt, str(snap_b.get("step_display", ""))]
				drill_inputs_lbl.visible = (inp_txt != "")
				if inp_txt != "":
					drill_inputs_lbl.text = "[%s]" % inp_txt
			if drill_goal_lbl != null:
				if demo_on:
					drill_goal_lbl.text = sb.get_demo_banner_caption()
					drill_goal_lbl.add_theme_color_override("font_color", Color("#bae6fd"))
				else:
					drill_goal_lbl.text = "%s  (Shift+R resets bay)" % str(dd.get("goal", ""))
					drill_goal_lbl.add_theme_color_override("font_color", Color("#f1f5f9"))
			if drill_demo_btn != null and is_instance_valid(drill_demo_btn):
				drill_demo_btn.text = "Stop" if demo_on else "Demo"
				if demo_on:
					_apply_btn_style(drill_demo_btn, Color("#f87171"), Color(0.24, 0.06, 0.08, 0.96), Color("#fecaca"))
				else:
					_apply_btn_style(drill_demo_btn, Color("#38bdf8"), Color(0.05, 0.14, 0.22, 0.96), Color("#bae6fd"))

# ------------------------------------------------------------------------------
# Panel Builders (Forged Obsidian & Tarnished-Gold Gothic Chrome)
# ------------------------------------------------------------------------------

func _make_gothic_panel(border_col: Color = Color("#c89b44"), bg_col: Color = Color(0.04, 0.045, 0.07, 0.93), show_crest: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	var sb_style := StyleBoxFlat.new()
	sb_style.bg_color = bg_col
	sb_style.border_color = border_col.darkened(0.28)
	sb_style.set_border_width_all(1)
	sb_style.set_corner_radius_all(3)
	sb_style.content_margin_left = 16
	sb_style.content_margin_right = 16
	sb_style.content_margin_top = 12
	sb_style.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb_style)
	var fil := GothicFrame.new()
	fil.setup_filigree(border_col, show_crest, 10.0)
	p.add_child(fil)
	return p

func _apply_btn_style(btn: Button, border_col: Color, bg_col: Color, text_col: Color) -> void:
	var n_st := StyleBoxFlat.new()
	n_st.bg_color = bg_col
	n_st.border_color = border_col
	n_st.set_border_width_all(1)
	n_st.set_corner_radius_all(3)
	n_st.content_margin_left = 7
	n_st.content_margin_right = 7
	n_st.content_margin_top = 4
	n_st.content_margin_bottom = 4
	var h_st: StyleBoxFlat = n_st.duplicate() as StyleBoxFlat
	h_st.bg_color = bg_col.lightened(0.14)
	h_st.border_color = border_col.lightened(0.22)
	btn.add_theme_stylebox_override("normal", n_st)
	btn.add_theme_stylebox_override("hover", h_st)
	btn.add_theme_stylebox_override("pressed", h_st)
	btn.add_theme_stylebox_override("focus", h_st)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", text_col.lightened(0.12))
	btn.add_theme_color_override("font_pressed_color", text_col)
	if m != null and m.fantasy_font != null:
		btn.add_theme_font_override("font", m.fantasy_font)

func _build_telemetry_strip() -> void:
	telemetry_panel = _make_gothic_panel(Color("#c89b44"), Color(0.035, 0.042, 0.068, 0.90), false)
	telemetry_panel.position = Vector2(14, 158)
	telemetry_panel.custom_minimum_size = Vector2(292, 0)
	telemetry_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(telemetry_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	telemetry_panel.add_child(vb)

	var hdr := Label.new()
	hdr.text = "PROVING GROUNDS TELEMETRY"
	hdr.add_theme_font_size_override("font_size", 10)
	hdr.add_theme_color_override("font_color", Color("#c89b44"))
	if m != null and m.fantasy_display_font != null:
		hdr.add_theme_font_override("font", m.fantasy_display_font)
	vb.add_child(hdr)

	tele_event_lbl = Label.new()
	tele_event_lbl.text = "READY"
	tele_event_lbl.add_theme_font_size_override("font_size", 13)
	tele_event_lbl.add_theme_color_override("font_color", Color("#fef08a"))
	if m != null and m.fantasy_display_font != null:
		tele_event_lbl.add_theme_font_override("font", m.fantasy_display_font)
	vb.add_child(tele_event_lbl)

	tele_stats_lbl = Label.new()
	tele_stats_lbl.text = "SPD 0 px/s  ·  ARC 0.00m  ·  DMG 0  ·  BEST 0x"
	tele_stats_lbl.add_theme_font_size_override("font_size", 11)
	tele_stats_lbl.add_theme_color_override("font_color", Color("#7dd3fc"))
	if m != null and m.fantasy_font != null:
		tele_stats_lbl.add_theme_font_override("font", m.fantasy_font)
	vb.add_child(tele_stats_lbl)

	tele_timing_lbl = Label.new()
	tele_timing_lbl.text = "TIMING: —"
	tele_timing_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tele_timing_lbl.add_theme_font_size_override("font_size", 11)
	tele_timing_lbl.add_theme_color_override("font_color", Color("#64748b"))
	if m != null and m.fantasy_display_font != null:
		tele_timing_lbl.add_theme_font_override("font", m.fantasy_display_font)
	vb.add_child(tele_timing_lbl)

	tele_feed_lbl = Label.new()
	tele_feed_lbl.text = "F1-F6 Teleports · R Reset · Tab Drawer"
	tele_feed_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tele_feed_lbl.add_theme_font_size_override("font_size", 10)
	tele_feed_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
	if m != null and m.fantasy_font != null:
		tele_feed_lbl.add_theme_font_override("font", m.fantasy_font)
	vb.add_child(tele_feed_lbl)

func _build_active_drill_banner() -> void:
	drill_banner = _make_gothic_panel(Color("#f59e0b"), Color(0.09, 0.06, 0.02, 0.94), true)
	drill_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	drill_banner.offset_left = -190
	drill_banner.offset_right = 290
	drill_banner.offset_top = 12
	drill_banner.offset_bottom = 114
	drill_banner.visible = false
	root_ctrl.add_child(drill_banner)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	drill_banner.add_child(hb)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	hb.add_child(vb)

	drill_title_lbl = Label.new()
	drill_title_lbl.add_theme_font_size_override("font_size", 12)
	drill_title_lbl.add_theme_color_override("font_color", Color("#fde047"))
	if m != null and m.fantasy_display_font != null:
		drill_title_lbl.add_theme_font_override("font", m.fantasy_display_font)
	vb.add_child(drill_title_lbl)

	drill_inputs_lbl = Label.new()
	drill_inputs_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	drill_inputs_lbl.add_theme_font_size_override("font_size", 11)
	drill_inputs_lbl.add_theme_color_override("font_color", Color("#7dd3fc"))
	if m != null and m.fantasy_font != null:
		drill_inputs_lbl.add_theme_font_override("font", m.fantasy_font)
	vb.add_child(drill_inputs_lbl)

	drill_goal_lbl = Label.new()
	drill_goal_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	drill_goal_lbl.add_theme_font_size_override("font_size", 11)
	drill_goal_lbl.add_theme_color_override("font_color", Color("#f1f5f9"))
	if m != null and m.fantasy_font != null:
		drill_goal_lbl.add_theme_font_override("font", m.fantasy_font)
	vb.add_child(drill_goal_lbl)

	var btn_vb := VBoxContainer.new()
	btn_vb.add_theme_constant_override("separation", 4)
	hb.add_child(btn_vb)

	drill_demo_btn = Button.new()
	drill_demo_btn.text = "Demo"
	drill_demo_btn.custom_minimum_size = Vector2(52, 26)
	drill_demo_btn.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(drill_demo_btn, Color("#38bdf8"), Color(0.05, 0.14, 0.22, 0.96), Color("#bae6fd"))
	drill_demo_btn.pressed.connect(func():
		if sb != null:
			if sb.is_demo_active():
				sb.stop_demo(true)
			elif sb.active_drill_id != "":
				sb.start_demo(sb.active_drill_id)
	)
	btn_vb.add_child(drill_demo_btn)

	var b_x := Button.new()
	b_x.text = "End"
	b_x.custom_minimum_size = Vector2(52, 26)
	b_x.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_x, Color("#64748b"), Color(0.08, 0.09, 0.14, 0.95), Color("#cbd5e1"))
	b_x.pressed.connect(func():
		if sb != null:
			if sb.is_demo_active():
				sb.stop_demo(false)
			sb.active_drill_id = ""
			refresh()
	)
	btn_vb.add_child(b_x)

func _build_brush_banner() -> void:
	brush_banner = _make_gothic_panel(Color("#38bdf8"), Color(0.03, 0.09, 0.15, 0.95), false)
	brush_banner.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	brush_banner.offset_left = -268
	brush_banner.offset_right = 268
	brush_banner.offset_top = -170
	brush_banner.offset_bottom = -132
	brush_banner.visible = false
	root_ctrl.add_child(brush_banner)

	brush_lbl = Label.new()
	brush_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	brush_lbl.add_theme_font_size_override("font_size", 12)
	brush_lbl.add_theme_color_override("font_color", Color("#bae6fd"))
	if m != null and m.fantasy_display_font != null:
		brush_lbl.add_theme_font_override("font", m.fantasy_display_font)
	brush_banner.add_child(brush_lbl)

func _build_collapsed_pill() -> void:
	collapsed_btn = Button.new()
	collapsed_btn.text = "[Tab] Proving Grounds"
	collapsed_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	collapsed_btn.offset_left = -182
	collapsed_btn.offset_right = -14
	collapsed_btn.offset_top = 66
	collapsed_btn.offset_bottom = 98
	collapsed_btn.add_theme_font_size_override("font_size", 12)
	_apply_btn_style(collapsed_btn, Color("#c89b44"), Color(0.07, 0.06, 0.04, 0.95), Color("#fef08a"))
	collapsed_btn.pressed.connect(toggle_drawer)
	collapsed_btn.visible = false
	root_ctrl.add_child(collapsed_btn)

func _build_drawer() -> void:
	drawer_panel = _make_gothic_panel(Color("#c89b44"), Color(0.038, 0.042, 0.066, 0.94), true)
	drawer_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	drawer_panel.offset_left = -336
	drawer_panel.offset_right = -12
	drawer_panel.offset_top = 64
	drawer_panel.offset_bottom = -128
	root_ctrl.add_child(drawer_panel)

	var main_vb := VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 7)
	drawer_panel.add_child(main_vb)

	# Header bar with title & collapse button
	var hdr_hb := HBoxContainer.new()
	hdr_hb.add_theme_constant_override("separation", 6)
	main_vb.add_child(hdr_hb)

	var title_lbl := Label.new()
	title_lbl.text = "PROVING GROUNDS"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", Color("#f5d07a"))
	if m != null and m.fantasy_display_font != null:
		title_lbl.add_theme_font_override("font", m.fantasy_display_font)
	hdr_hb.add_child(title_lbl)

	var hide_btn := Button.new()
	hide_btn.text = "Hide [Tab]"
	hide_btn.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(hide_btn, Color("#64748b"), Color(0.08, 0.10, 0.14, 0.95), Color("#cbd5e1"))
	hide_btn.pressed.connect(toggle_drawer)
	hdr_hb.add_child(hide_btn)

	# 4 Sub-Tab buttons
	var tabs_hb := HBoxContainer.new()
	tabs_hb.add_theme_constant_override("separation", 4)
	main_vb.add_child(tabs_hb)
	for tdef in [["BAYS", "Bays"], ["SPAWN", "Spawn"], ["KIT", "Hero/Kit"], ["DRILLS", "Drills"]]:
		var tid: String = str(tdef[0])
		var tb := Button.new()
		tb.text = str(tdef[1])
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.add_theme_font_size_override("font_size", 11)
		tb.pressed.connect(set_tab.bind(tid))
		tabs_hb.add_child(tb)
		tab_btns[tid] = tb

	# Scrollable tab body
	var scr := ScrollContainer.new()
	scr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scr.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main_vb.add_child(scr)

	tab_body = VBoxContainer.new()
	tab_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_body.add_theme_constant_override("separation", 6)
	scr.add_child(tab_body)

	# Persistent Bottom Quick-Reset Bar
	var foot_hb := HBoxContainer.new()
	foot_hb.add_theme_constant_override("separation", 5)
	main_vb.add_child(foot_hb)

	var b_rst := Button.new()
	b_rst.text = "Reset Arena"
	b_rst.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_rst.add_theme_font_size_override("font_size", 11)
	_apply_btn_style(b_rst, Color("#38bdf8"), Color(0.05, 0.13, 0.21, 0.95), Color("#bae6fd"))
	b_rst.pressed.connect(func():
		if sb != null: sb.reset_full_arena(false)
	)
	foot_hb.add_child(b_rst)

	var b_bayr := Button.new()
	b_bayr.text = "Reset Bay"
	b_bayr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_bayr.add_theme_font_size_override("font_size", 11)
	_apply_btn_style(b_bayr, Color("#c89b44"), Color(0.14, 0.10, 0.04, 0.95), Color("#fef08a"))
	b_bayr.pressed.connect(func():
		if sb != null: sb.reset_current_bay()
	)
	foot_hb.add_child(b_bayr)

func _style_tab_buttons() -> void:
	for tid in tab_btns.keys():
		var tb: Button = tab_btns[tid] as Button
		if not is_instance_valid(tb):
			continue
		var on: bool = (str(tid) == active_tab)
		if tid == "DRILLS" and sb != null:
			var total_d: int = sb.get_total_drill_count()
			tb.text = "Drills %d/%d" % [sb.completed_drills.size(), total_d]
		_apply_btn_style(tb, Color("#f59e0b") if on else Color("#475569"), Color(0.24, 0.14, 0.04, 0.96) if on else Color(0.06, 0.08, 0.12, 0.92), Color("#fef08a") if on else Color("#94a3b8"))

func _add_section_lbl(txt: String) -> void:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", Color("#c89b44"))
	if m != null and m.fantasy_display_font != null:
		l.add_theme_font_override("font", m.fantasy_display_font)
	tab_body.add_child(l)

func _rebuild_tab_body() -> void:
	if tab_body == null or not is_instance_valid(tab_body) or sb == null:
		return
	for ch in tab_body.get_children():
		ch.queue_free()
	bay_btns.clear()

	match active_tab:
		"BAYS":
			_add_section_lbl("BAY TELEPORTS (F1 - F6)")
			var bgrid := GridContainer.new()
			bgrid.columns = 2
			bgrid.add_theme_constant_override("h_separation", 5)
			bgrid.add_theme_constant_override("v_separation", 5)
			tab_body.add_child(bgrid)
			for b in Arena.BAYS:
				var bid: String = str(b["id"])
				var btn := Button.new()
				btn.text = "[%s] %s" % [str(b["hotkey"]), str(b["short"])]
				btn.tooltip_text = str(b["subtitle"])
				btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn.add_theme_font_size_override("font_size", 11)
				btn.pressed.connect(sb.teleport_to_bay.bind(bid))
				bgrid.add_child(btn)
				bay_btns[bid] = btn
			refresh_bay_highlight()

			var cur_bay: Dictionary = Arena.get_bay_by_id(sb.current_bay_id)
			var desc := Label.new()
			desc.text = "%s: %s" % [str(cur_bay["name"]), str(cur_bay["subtitle"])]
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc.add_theme_font_size_override("font_size", 11)
			desc.add_theme_color_override("font_color", Color("#cbd5e1"))
			if m != null and m.fantasy_font != null:
				desc.add_theme_font_override("font", m.fantasy_font)
			tab_body.add_child(desc)

			_add_section_lbl("SIMULATION TOGGLES")
			var tgrid := GridContainer.new()
			tgrid.columns = 2
			tgrid.add_theme_constant_override("h_separation", 5)
			tgrid.add_theme_constant_override("v_separation", 5)
			tab_body.add_child(tgrid)

			ai_btn = Button.new()
			ai_btn.text = "AI: %s" % sb.ai_mode
			ai_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ai_btn.add_theme_font_size_override("font_size", 11)
			var ai_c: Color = Color("#ef4444") if sb.ai_mode == "COMBAT" else (Color("#38bdf8") if sb.ai_mode == "FROZEN" else Color("#4ade80"))
			_apply_btn_style(ai_btn, ai_c, ai_c.darkened(0.76), ai_c.lightened(0.35))
			ai_btn.pressed.connect(func(): sb.cycle_ai_mode())
			tgrid.add_child(ai_btn)

			hp_btn = Button.new()
			hp_btn.text = "HP: %s" % sb.health_mode
			hp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hp_btn.add_theme_font_size_override("font_size", 11)
			var hp_c: Color = Color("#4ade80") if sb.health_mode == "AUTO_HEAL" else (Color("#fde047") if sb.health_mode == "INVINCIBLE" else Color("#f87171"))
			_apply_btn_style(hp_btn, hp_c, hp_c.darkened(0.76), hp_c.lightened(0.35))
			hp_btn.pressed.connect(func(): sb.cycle_health_mode())
			tgrid.add_child(hp_btn)

			cd_btn = Button.new()
			cd_btn.text = "Spells: %s" % ("UNLIMITED" if sb.unlimited_cd else "REAL CD")
			cd_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cd_btn.add_theme_font_size_override("font_size", 11)
			var cd_c: Color = Color("#38bdf8") if sb.unlimited_cd else Color("#94a3b8")
			_apply_btn_style(cd_btn, cd_c, cd_c.darkened(0.76), cd_c.lightened(0.35))
			cd_btn.pressed.connect(func(): sb.toggle_unlimited_cd())
			tgrid.add_child(cd_btn)

			resp_btn = Button.new()
			resp_btn.text = "Respawn: %s" % ("ON" if sb.auto_respawn else "OFF")
			resp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			resp_btn.add_theme_font_size_override("font_size", 11)
			var rp_c: Color = Color("#c084fc") if sb.auto_respawn else Color("#64748b")
			_apply_btn_style(resp_btn, rp_c, rp_c.darkened(0.76), rp_c.lightened(0.35))
			resp_btn.pressed.connect(func(): sb.toggle_auto_respawn())
			tgrid.add_child(resp_btn)

			var b_clr := Button.new()
			b_clr.text = "Clear User-Spawned Entities"
			b_clr.add_theme_font_size_override("font_size", 11)
			_apply_btn_style(b_clr, Color("#64748b"), Color(0.08, 0.09, 0.13, 0.94), Color("#cbd5e1"))
			b_clr.pressed.connect(sb.clear_user_spawned)
			tab_body.add_child(b_clr)

		"SPAWN":
			var tip := Label.new()
			tip.text = "Click an item to arm cursor brush. LMB places, RMB/Esc exits."
			tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tip.add_theme_font_size_override("font_size", 10)
			tip.add_theme_color_override("font_color", Color("#94a3b8"))
			if m != null and m.fantasy_font != null:
				tip.add_theme_font_override("font", m.fantasy_font)
			tab_body.add_child(tip)

			for cat_spec in [["FOES", "FOES & DUMMIES"], ["PROPS", "PHYSICS PROPS"], ["ELEMENTS", "SURFACES & CLEAR"]]:
				_add_section_lbl(str(cat_spec[1]))
				var sgrid := GridContainer.new()
				sgrid.columns = 2
				sgrid.add_theme_constant_override("h_separation", 4)
				sgrid.add_theme_constant_override("v_separation", 4)
				tab_body.add_child(sgrid)
				for br in SandboxController.BRUSHES:
					if str(br["cat"]) != str(cat_spec[0]):
						continue
					var bid: String = str(br["id"])
					var is_armed: bool = (sb.active_brush_id == bid)
					var bcol: Color = br["col"]
					var btn := Button.new()
					btn.text = str(br["label"])
					btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					btn.add_theme_font_size_override("font_size", 11)
					var ic: Texture2D = IconBank.get_icon(str(br.get("icon", "arc")))
					if ic != null:
						btn.icon = ic
						btn.expand_icon = true
						btn.custom_minimum_size = Vector2(0, 28)
					_apply_btn_style(btn, Color("#38bdf8") if is_armed else bcol.darkened(0.35), Color(0.08, 0.24, 0.34, 0.98) if is_armed else Color(0.06, 0.07, 0.11, 0.94), Color("#ffffff") if is_armed else bcol.lightened(0.28))
					btn.pressed.connect(sb.set_active_brush.bind(bid))
					sgrid.add_child(btn)

		"KIT":
			_add_section_lbl("LIVE HERO SWAP (4 ASYMMETRICAL)")
			var h_hb := HBoxContainer.new()
			h_hb.add_theme_constant_override("separation", 6)
			tab_body.add_child(h_hb)

			var b_prev := Button.new()
			b_prev.text = "<"
			b_prev.custom_minimum_size = Vector2(30, 30)
			_apply_btn_style(b_prev, Color("#c89b44"), Color(0.10, 0.08, 0.05, 0.95), Color("#fef08a"))
			b_prev.pressed.connect(func(): sb.swap_hero(m.selected_hero_idx - 1))
			h_hb.add_child(b_prev)

			var h_nm := Label.new()
			h_nm.text = "%s (%d/%d)" % [str(m.player_ent.get("name", "Hero")), m.selected_hero_idx + 1, maxi(1, DataDB.all_heroes.size())]
			h_nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h_nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			h_nm.add_theme_font_size_override("font_size", 13)
			h_nm.add_theme_color_override("font_color", Color("#fef08a"))
			if m != null and m.fantasy_display_font != null:
				h_nm.add_theme_font_override("font", m.fantasy_display_font)
			h_hb.add_child(h_nm)

			var b_next := Button.new()
			b_next.text = ">"
			b_next.custom_minimum_size = Vector2(30, 30)
			_apply_btn_style(b_next, Color("#c89b44"), Color(0.10, 0.08, 0.05, 0.95), Color("#fef08a"))
			b_next.pressed.connect(func(): sb.swap_hero(m.selected_hero_idx + 1))
			h_hb.add_child(b_next)

			var q_lbl := Label.new()
			q_lbl.text = "LMB %s · E Kick/Act · Space %s · RMB Bound Spell\n%s" % [
				str(m.hero_profile.get("lmb_label", "Cleave")),
				str(m.hero_profile.get("space_label", "Jump")),
				str(m.hero_profile.get("quirk_name", "")),
			]
			q_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			q_lbl.add_theme_font_size_override("font_size", 10)
			q_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
			if m != null and m.fantasy_font != null:
				q_lbl.add_theme_font_override("font", m.fantasy_font)
			tab_body.add_child(q_lbl)

			_add_section_lbl("PRESET 8-SPELL BARS")
			var pr_hb := HBoxContainer.new()
			pr_hb.add_theme_constant_override("separation", 5)
			tab_body.add_child(pr_hb)
			for pdef in [["KINETIC", "Kinetic 2.0 Kit"], ["ALCHEMY", "Alchemy Kit"]]:
				var pb := Button.new()
				pb.text = str(pdef[1])
				pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				pb.add_theme_font_size_override("font_size", 11)
				_apply_btn_style(pb, Color("#38bdf8"), Color(0.05, 0.12, 0.19, 0.95), Color("#bae6fd"))
				pb.pressed.connect(sb.load_spell_preset.bind(str(pdef[0])))
				pr_hb.add_child(pb)

			_add_section_lbl("EQUIP SPELLS (UP TO 8 SLOTS)")
			var equipped: Dictionary = {}
			for ab in m.active_spell_bar:
				equipped[str((ab as Dictionary).get("id", ""))] = true
			var sp_grid := GridContainer.new()
			sp_grid.columns = 2
			sp_grid.add_theme_constant_override("h_separation", 4)
			sp_grid.add_theme_constant_override("v_separation", 4)
			tab_body.add_child(sp_grid)
			for sp in sb.get_all_sandbox_spells():
				var sid: String = str(sp["id"])
				var on_bar: bool = equipped.has(sid)
				var scol: Color = sp.get("color", Color("#38bdf8"))
				var btn := Button.new()
				btn.text = str(sp.get("name", sid))
				btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn.add_theme_font_size_override("font_size", 10)
				var ic_s: Texture2D = IconBank.get_ability_icon(sp)
				if ic_s != null:
					btn.icon = ic_s
					btn.expand_icon = true
					btn.custom_minimum_size = Vector2(0, 26)
				_apply_btn_style(btn, scol if on_bar else Color("#334155"), scol.darkened(0.74) if on_bar else Color(0.05, 0.06, 0.09, 0.92), Color("#ffffff") if on_bar else Color("#94a3b8"))
				btn.pressed.connect(sb.toggle_spell_on_bar.bind(sid))
				sp_grid.add_child(btn)

		"DRILLS":
			# 4 Compact Filter Pills: Active Hero | Combo Dojo | All Heroes (16) | Physics (10)
			var filt_hb := HBoxContainer.new()
			filt_hb.add_theme_constant_override("separation", 4)
			tab_body.add_child(filt_hb)
			for fdef in [
				["HERO", "Hero"],
				["COMBOS", "Combos (%d)" % HeroDrills.get_combo_drills().size()],
				["ALL_HEROES", "All (%d)" % HeroDrills.HERO_DRILLS.size()],
				["PHYSICS", "Physics (%d)" % SandboxController.DRILLS.size()],
			]:
				var fid: String = str(fdef[0])
				var is_f: bool = (drill_filter == fid)
				var fb := Button.new()
				fb.text = str(fdef[1])
				fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				fb.add_theme_font_size_override("font_size", 10)
				_apply_btn_style(
					fb,
					Color("#f59e0b") if is_f else Color("#475569"),
					Color(0.24, 0.14, 0.04, 0.96) if is_f else Color(0.06, 0.08, 0.12, 0.92),
					Color("#fef08a") if is_f else Color("#94a3b8")
				)
				fb.pressed.connect(set_drill_filter.bind(fid))
				filt_hb.add_child(fb)

			var drills_list: Array[Dictionary] = []
			if drill_filter == "HERO":
				var cur_hid: String = str(m.hero_data.get("id", "crag_forge"))
				drills_list = HeroDrills.get_drills_for_hero(cur_hid)
			elif drill_filter == "COMBOS":
				drills_list = HeroDrills.get_combo_drills()
			elif drill_filter == "ALL_HEROES":
				drills_list = HeroDrills.get_all_hero_drills()
			else:
				for pd in SandboxController.DRILLS:
					drills_list.append(pd)

			var done_in_view: int = 0
			for dv in drills_list:
				if sb.completed_drills.has(str(dv["id"])):
					done_in_view += 1

			if drill_filter == "HERO":
				var h_lbl_nm: String = str(m.player_ent.get("name", m.hero_data.get("heroName", "Hero"))).to_upper()
				var has_martial_c: bool = (not drills_list.is_empty() and bool(drills_list[0].get("is_combo_drill", false)))
				var lab_suffix: String = "MARTIAL COMBO DOJO" if has_martial_c else "MASTERY LAB"
				_add_section_lbl("%s %s (%d / %d)" % [h_lbl_nm, lab_suffix, done_in_view, drills_list.size()])
			elif drill_filter == "COMBOS":
				_add_section_lbl("MARTIAL COMBO DOJO — TORVALD (%d / %d)" % [done_in_view, drills_list.size()])
			elif drill_filter == "ALL_HEROES":
				_add_section_lbl("ALL HERO DRILLS (%d / %d)" % [done_in_view, drills_list.size()])
			else:
				_add_section_lbl("ARENA PHYSICS SANDBOX (%d / %d)" % [done_in_view, drills_list.size()])

			var last_hero_hdr: String = ""
			for d in drills_list:
				if drill_filter == "ALL_HEROES":
					var dh_id: String = str(d.get("hero_id", ""))
					if dh_id != last_hero_hdr:
						last_hero_hdr = dh_id
						var h_done: int = 0
						var h_group: Array[Dictionary] = HeroDrills.get_drills_for_hero(dh_id)
						for hg in h_group:
							if sb.completed_drills.has(str(hg["id"])):
								h_done += 1
						_add_section_lbl("%s  (%d / %d)" % [str(d.get("hero_name", dh_id)).to_upper(), h_done, h_group.size()])
				_add_drill_card(d, drill_filter == "ALL_HEROES")

func _add_drill_card(d: Dictionary, show_hero_tag: bool) -> void:
	var did: String = str(d["id"])
	var done: bool = sb.completed_drills.has(did)
	var is_act: bool = (sb.active_drill_id == did)
	var is_hero_drill: bool = d.has("tier")
	var tier: int = int(d.get("tier", 0))
	var is_tier4: bool = (is_hero_drill and tier >= 4)

	var card := PanelContainer.new()
	var cst := StyleBoxFlat.new()
	if done:
		cst.bg_color = Color(0.09, 0.16, 0.09, 0.94)
		cst.border_color = Color("#4ade80")
	elif is_act:
		cst.bg_color = Color(0.20, 0.13, 0.04, 0.96)
		cst.border_color = Color("#f59e0b")
	elif is_tier4:
		cst.bg_color = Color(0.11, 0.06, 0.16, 0.95)
		cst.border_color = Color("#c084fc")
	else:
		cst.bg_color = Color(0.055, 0.062, 0.095, 0.94)
		cst.border_color = Color("#334155")
	cst.set_border_width_all(1)
	cst.set_corner_radius_all(3)
	cst.content_margin_left = 7
	cst.content_margin_right = 7
	cst.content_margin_top = 5
	cst.content_margin_bottom = 5
	card.add_theme_stylebox_override("panel", cst)
	tab_body.add_child(card)

	var cvb := VBoxContainer.new()
	cvb.add_theme_constant_override("separation", 2)
	card.add_child(cvb)

	var chb := HBoxContainer.new()
	chb.add_theme_constant_override("separation", 4)
	cvb.add_child(chb)

	var dtitle := Label.new()
	dtitle.text = ("%s [DONE]" % str(d["title"])) if done else str(d["title"])
	dtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dtitle.add_theme_font_size_override("font_size", 11)
	dtitle.add_theme_color_override("font_color", Color("#86efac") if done else (Color("#fde047") if not is_tier4 else Color("#f5d07a")))
	if m != null and m.fantasy_display_font != null:
		dtitle.add_theme_font_override("font", m.fantasy_display_font)
	chb.add_child(dtitle)

	var is_demo_here: bool = sb.is_demo_active() and str(sb.demo.drill_id) == did
	var demo_btn := Button.new()
	demo_btn.text = "Stop" if is_demo_here else "Demo"
	demo_btn.tooltip_text = "Watch an AI live demonstration of this move in real-time 3D"
	demo_btn.add_theme_font_size_override("font_size", 10)
	if is_demo_here:
		_apply_btn_style(demo_btn, Color("#f87171"), Color(0.24, 0.06, 0.08, 0.96), Color("#fecaca"))
	else:
		_apply_btn_style(demo_btn, Color("#38bdf8"), Color(0.05, 0.14, 0.22, 0.95), Color("#bae6fd"))
	demo_btn.pressed.connect(sb.toggle_demo.bind(did))
	chb.add_child(demo_btn)

	var go_btn := Button.new()
	go_btn.text = "Retry" if done else ("Active" if is_act else "Start")
	go_btn.add_theme_font_size_override("font_size", 10)
	if done:
		_apply_btn_style(go_btn, Color("#4ade80"), Color(0.06, 0.16, 0.08, 0.95), Color("#86efac"))
		go_btn.pressed.connect(sb.retry_drill.bind(did))
	elif is_tier4 and not is_act:
		_apply_btn_style(go_btn, Color("#c084fc"), Color(0.18, 0.08, 0.24, 0.96), Color("#f5d0fe"))
		go_btn.pressed.connect(sb.start_drill.bind(did))
	else:
		_apply_btn_style(go_btn, Color("#f59e0b"), Color(0.18, 0.11, 0.03, 0.95), Color("#fef08a"))
		go_btn.pressed.connect(sb.start_drill.bind(did))
	chb.add_child(go_btn)

	if is_hero_drill:
		var meta_parts: Array[String] = [HeroDrills.tier_stars(tier)]
		if show_hero_tag:
			meta_parts.append(str(d.get("hero_name", "")))
		if str(d.get("ai_mode", "PASSIVE")) == "COMBAT":
			meta_parts.append("LIVE COMBAT")
		var stars_lbl := Label.new()
		stars_lbl.text = "  ·  ".join(PackedStringArray(meta_parts))
		stars_lbl.add_theme_font_size_override("font_size", 10)
		var s_col: Color = Color("#86efac") if done else (Color("#e879f9") if is_tier4 else (Color("#fbbf24") if tier >= 3 else Color("#d4af37")))
		stars_lbl.add_theme_color_override("font_color", s_col)
		if m != null and m.fantasy_display_font != null:
			stars_lbl.add_theme_font_override("font", m.fantasy_display_font)
		cvb.add_child(stars_lbl)

	var inp_s: String = str(d.get("inputs", ""))
	if inp_s != "":
		var dinp := Label.new()
		dinp.text = "[%s]" % inp_s
		dinp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		dinp.add_theme_font_size_override("font_size", 10)
		dinp.add_theme_color_override("font_color", Color("#fde68a") if is_tier4 else Color("#7dd3fc"))
		if m != null and m.fantasy_font != null:
			dinp.add_theme_font_override("font", m.fantasy_font)
		cvb.add_child(dinp)

	var dgoal := Label.new()
	dgoal.text = str(d["goal"])
	dgoal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dgoal.add_theme_font_size_override("font_size", 10)
	dgoal.add_theme_color_override("font_color", Color("#cbd5e1"))
	if m != null and m.fantasy_font != null:
		dgoal.add_theme_font_override("font", m.fantasy_font)
	cvb.add_child(dgoal)
