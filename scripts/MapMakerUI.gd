extends Node
class_name MapMakerUI

## Forged Gothic Curated Map Maker Studio UI
## Provides:
##   - Top-Center Live Mode Bar (Edit <-> Playtest [P], Difficulty 1/2/3, Hero Swap, Save/Undo/Redo, Reset/AI/God)
##   - Collapsible Right-Side 6-Tab Studio Drawer ([Tab]: Terrain, Obstacles, Props, Foes, Map/Validate, Files)
##   - Bottom-Center Non-Blocking Tool & Ruler Status Bar

const Schema = preload("res://scripts/MapSchema.gd")
const DioramaLib = preload("res://scripts/DioramaLibrary.gd")
const GothicFrame = preload("res://scripts/GothicFrameOverlay.gd")

var m: Node2D = null
var mm = null # MapMakerController
var root_ctrl: Control = null

var drawer_open: bool = true
var active_tab: String = "TERRAIN" # "TERRAIN" | "OBSTACLES" | "PROPS" | "FOES" | "MAP" | "FILES"

var top_bar: PanelContainer = null
var top_bar_vb: VBoxContainer = null
var top_bar_hb: HBoxContainer = null
var top_bar_hb2: HBoxContainer = null
var _top_bar_collapsed: bool = false
var _last_top_bar_compact: bool = false
var _top_bar_style: StyleBoxFlat = null
var drawer_panel: PanelContainer = null
var collapsed_btn: Button = null
var tab_btns: Dictionary = {}
var tab_body: VBoxContainer = null
var status_bar: PanelContainer = null
var status_lbl: Label = null

var _title_edit: LineEdit = null
var _slug_edit: LineEdit = null
var _purpose_edit: LineEdit = null

func setup(host: Node2D, controller, hud_layer: CanvasLayer) -> void:
	m = host
	mm = controller
	if root_ctrl != null and is_instance_valid(root_ctrl):
		root_ctrl.queue_free()

	root_ctrl = Control.new()
	root_ctrl.name = "MapMakerUIRoot"
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(root_ctrl)
	root_ctrl.resized.connect(_on_root_resized)

	_build_top_bar()
	_build_status_bar()
	_build_collapsed_pill()
	_build_drawer()
	set_visible_all(false)

func cleanup() -> void:
	if root_ctrl != null and is_instance_valid(root_ctrl):
		root_ctrl.queue_free()
	root_ctrl = null
	top_bar = null
	top_bar_vb = null
	top_bar_hb = null
	top_bar_hb2 = null
	_top_bar_collapsed = false
	_last_top_bar_compact = false
	_top_bar_style = null
	drawer_panel = null
	collapsed_btn = null
	tab_btns.clear()
	tab_body = null
	status_bar = null
	status_lbl = null
	_title_edit = null
	_slug_edit = null
	_purpose_edit = null

func set_visible_all(on: bool) -> void:
	if root_ctrl == null or not is_instance_valid(root_ctrl):
		return
	root_ctrl.visible = on
	if on:
		refresh_all()

func toggle_drawer() -> bool:
	drawer_open = not drawer_open
	if drawer_panel != null and is_instance_valid(drawer_panel):
		drawer_panel.visible = drawer_open and (mm != null and mm.is_editing)
	if collapsed_btn != null and is_instance_valid(collapsed_btn):
		collapsed_btn.visible = (not drawer_open) and (mm != null and mm.is_editing)
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -14.0)
	return drawer_open

func is_point_over_panel(pt: Vector2) -> bool:
	if root_ctrl == null or not root_ctrl.visible:
		return false
	for p_cand in [top_bar, drawer_panel, collapsed_btn]:
		if p_cand != null and is_instance_valid(p_cand) and (p_cand as Control).visible:
			if (p_cand as Control).get_global_rect().has_point(pt):
				return true
	return false

func set_tab(tab_id: String) -> void:
	active_tab = tab_id
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -14.0)
	_rebuild_tab_body()
	_style_tab_buttons()

func refresh_all() -> void:
	if root_ctrl == null or not is_instance_valid(root_ctrl) or mm == null:
		return
	var editing: bool = bool(mm.is_editing)
	if drawer_panel != null and is_instance_valid(drawer_panel):
		drawer_panel.visible = editing and drawer_open
	if collapsed_btn != null and is_instance_valid(collapsed_btn):
		collapsed_btn.visible = editing and (not drawer_open)
	if status_bar != null and is_instance_valid(status_bar):
		status_bar.visible = editing
	_rebuild_top_bar()
	if editing:
		_rebuild_tab_body()
		_style_tab_buttons()
	refresh_status()

func refresh_status() -> void:
	if status_lbl == null or not is_instance_valid(status_lbl) or mm == null:
		return
	if mm.status_toast_t > 0.0 and mm.status_toast != "":
		status_lbl.text = mm.status_toast
		status_lbl.add_theme_color_override("font_color", Color("#fef08a"))
		return
	var d_cfg: Dictionary = Schema.get_difficulty_cfg(int(mm.active_difficulty))
	var link_hint: String = ""
	if mm.pending_link_mode != "":
		link_hint = "  ·  [LINK ACTIVE: %s — LMB Target / RMB Cancel]" % mm.pending_link_mode
	status_lbl.text = "BRUSH: %s (%dx%d) · DIR %s · DIFF %s · LMB Paint · RMB Erase · WASD/MMB Pan · [R] Rotate · [P] Playtest%s" % [
		str(mm.active_brush_id),
		int(mm.brush_size), int(mm.brush_size),
		mm._dir_name(mm.brush_dir),
		str(d_cfg["name"]).to_upper(),
		link_hint,
	]
	status_lbl.add_theme_color_override("font_color", Color("#cbd5e1"))

# ------------------------------------------------------------------------------
# Panel Styling Helpers (Forged Obsidian & Tarnished Gold)
# ------------------------------------------------------------------------------

func _make_gothic_panel(border_col: Color = Color("#c89b44"), bg_col: Color = Color(0.04, 0.045, 0.07, 0.94), show_crest: bool = false) -> PanelContainer:
	var p := PanelContainer.new()
	var sb_style := StyleBoxFlat.new()
	sb_style.bg_color = bg_col
	sb_style.border_color = border_col.darkened(0.28)
	sb_style.set_border_width_all(1)
	sb_style.set_corner_radius_all(3)
	sb_style.content_margin_left = 12
	sb_style.content_margin_right = 12
	sb_style.content_margin_top = 8
	sb_style.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb_style)
	var fil := GothicFrame.new()
	fil.setup_filigree(border_col, show_crest, 9.0)
	p.add_child(fil)
	return p

func _apply_btn_style(btn: Button, border_col: Color, bg_col: Color, text_col: Color, compact: bool = false) -> void:
	var n_st := StyleBoxFlat.new()
	n_st.bg_color = bg_col
	n_st.border_color = border_col
	n_st.set_border_width_all(1)
	n_st.set_corner_radius_all(3)
	n_st.content_margin_left = 5 if compact else 7
	n_st.content_margin_right = 5 if compact else 7
	n_st.content_margin_top = 2 if compact else 4
	n_st.content_margin_bottom = 2 if compact else 4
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
	btn.focus_mode = Control.FOCUS_NONE
	if m != null and m.fantasy_font != null:
		btn.add_theme_font_override("font", m.fantasy_font)

func _make_section_label(txt: String, col: Color = Color("#c89b44")) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", col)
	if m != null and m.fantasy_display_font != null:
		l.add_theme_font_override("font", m.fantasy_display_font)
	return l

# ------------------------------------------------------------------------------
# Top Bar, Status Bar & Collapsible Drawer Shell
# ------------------------------------------------------------------------------

func _get_viewport_width() -> float:
	if root_ctrl != null and is_instance_valid(root_ctrl) and root_ctrl.size.x > 64.0:
		return root_ctrl.size.x
	if m != null and m.is_inside_tree():
		var vp_sz: Vector2 = m.get_viewport_rect().size
		if vp_sz.x > 64.0:
			return vp_sz.x
	return 1280.0

func set_top_bar_collapsed(collapsed: bool) -> void:
	if _top_bar_collapsed == collapsed:
		_layout_top_bar()
		return
	_top_bar_collapsed = collapsed
	_rebuild_top_bar()

func toggle_top_bar_collapsed() -> bool:
	_top_bar_collapsed = not _top_bar_collapsed
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -14.0)
	_rebuild_top_bar()
	return _top_bar_collapsed

func _on_root_resized() -> void:
	if mm == null or top_bar == null or not is_instance_valid(top_bar):
		return
	var editing: bool = bool(mm.is_editing)
	var vp_w: float = _get_viewport_width()
	var want_compact: bool = (not editing) and (not _top_bar_collapsed) and (vp_w < 1480.0)
	if want_compact != _last_top_bar_compact:
		_rebuild_top_bar()
	else:
		_layout_top_bar(vp_w)

func _build_top_bar() -> void:
	top_bar = _make_gothic_panel(Color("#c89b44"), Color(0.035, 0.042, 0.072, 0.94), false)
	top_bar.name = "StudioTopBar"
	_top_bar_style = top_bar.get_theme_stylebox("panel") as StyleBoxFlat
	top_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top_bar.offset_left = -430
	top_bar.offset_right = 430
	top_bar.offset_top = 8
	top_bar.offset_bottom = 52
	top_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	root_ctrl.add_child(top_bar)

	top_bar_vb = VBoxContainer.new()
	top_bar_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	top_bar_vb.add_theme_constant_override("separation", 4)
	top_bar.add_child(top_bar_vb)

	top_bar_hb = HBoxContainer.new()
	top_bar_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	top_bar_hb.add_theme_constant_override("separation", 6)
	top_bar_vb.add_child(top_bar_hb)

	top_bar_hb2 = HBoxContainer.new()
	top_bar_hb2.alignment = BoxContainer.ALIGNMENT_CENTER
	top_bar_hb2.add_theme_constant_override("separation", 4)
	top_bar_hb2.visible = false
	top_bar_vb.add_child(top_bar_hb2)

func _layout_top_bar(vp_w_override: float = -1.0) -> void:
	if top_bar == null or not is_instance_valid(top_bar) or mm == null:
		return
	var editing: bool = bool(mm.is_editing)
	var vp_w: float = vp_w_override if vp_w_override > 64.0 else _get_viewport_width()
	top_bar.custom_minimum_size = Vector2.ZERO
	if editing:
		if _top_bar_style != null:
			_top_bar_style.content_margin_left = 12
			_top_bar_style.content_margin_right = 12
			_top_bar_style.content_margin_top = 8
			_top_bar_style.content_margin_bottom = 8
		top_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
		top_bar.offset_left = -430.0
		top_bar.offset_right = 430.0
		top_bar.offset_top = 8.0
		top_bar.offset_bottom = 52.0
		top_bar.size = Vector2(860.0, 44.0)
		return

	# Playtest Mode: guarantee zero overlap with Top-Left Vitality Plate (14..496) & Top-Right Utility Bar (vp_w-274..vp_w-14)!
	var clear_left: float = 504.0
	var clear_right: float = maxf(clear_left + 128.0, vp_w - 282.0)
	if _top_bar_collapsed:
		if _top_bar_style != null:
			_top_bar_style.content_margin_left = 6
			_top_bar_style.content_margin_right = 6
			_top_bar_style.content_margin_top = 3
			_top_bar_style.content_margin_bottom = 3
		top_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
		top_bar.offset_left = clear_left
		top_bar.offset_right = clear_left + 120.0
		top_bar.offset_top = 12.0
		top_bar.offset_bottom = 42.0
		top_bar.size = Vector2(120.0, 30.0)
	elif vp_w >= 1480.0:
		if _top_bar_style != null:
			_top_bar_style.content_margin_left = 8
			_top_bar_style.content_margin_right = 8
			_top_bar_style.content_margin_top = 5
			_top_bar_style.content_margin_bottom = 5
		var gap_w_wide: float = clear_right - clear_left
		var bar_w_wide: float = minf(600.0, gap_w_wide - 16.0)
		var cx_wide: float = clampf(vp_w * 0.5, clear_left + bar_w_wide * 0.5 + 8.0, clear_right - bar_w_wide * 0.5 - 8.0)
		top_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
		top_bar.offset_left = roundf(cx_wide - bar_w_wide * 0.5)
		top_bar.offset_right = roundf(cx_wide + bar_w_wide * 0.5)
		top_bar.offset_top = 10.0
		top_bar.offset_bottom = 46.0
		top_bar.size = Vector2(top_bar.offset_right - top_bar.offset_left, 36.0)
	else:
		# Compact 2-row Playtest toolbar centered in the actual clear gap (at 1280x720 -> x = 523..979, y = 10..70, 27px margin both sides!)
		if _top_bar_style != null:
			_top_bar_style.content_margin_left = 8
			_top_bar_style.content_margin_right = 8
			_top_bar_style.content_margin_top = 4
			_top_bar_style.content_margin_bottom = 4
		var gap_w: float = clear_right - clear_left
		var bar_w: float = minf(456.0, maxf(320.0, gap_w - 16.0))
		var cx: float = (clear_left + clear_right) * 0.5
		top_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
		top_bar.offset_left = roundf(cx - bar_w * 0.5)
		top_bar.offset_right = roundf(cx + bar_w * 0.5)
		top_bar.offset_top = 10.0
		top_bar.offset_bottom = 70.0
		top_bar.size = Vector2(top_bar.offset_right - top_bar.offset_left, 60.0)

func _rebuild_top_bar() -> void:
	if top_bar_hb == null or not is_instance_valid(top_bar_hb) or mm == null:
		return
	for ch in top_bar_hb.get_children():
		top_bar_hb.remove_child(ch)
		ch.queue_free()
	if top_bar_hb2 != null and is_instance_valid(top_bar_hb2):
		for ch2 in top_bar_hb2.get_children():
			top_bar_hb2.remove_child(ch2)
			ch2.queue_free()
		top_bar_hb2.visible = false

	var editing: bool = bool(mm.is_editing)
	var vp_w: float = _get_viewport_width()
	var compact_play: bool = (not editing) and (not _top_bar_collapsed) and (vp_w < 1480.0)
	_last_top_bar_compact = compact_play

	# Collapsed Playtest Pill: sleek 112x30 "[■ STUDIO [P] ▴]" tucked cleanly beside Vitality Plate!
	if (not editing) and _top_bar_collapsed:
		top_bar_hb.add_theme_constant_override("separation", 4)
		var b_exp := Button.new()
		b_exp.name = "StudioCollapsedPill"
		b_exp.text = "■ STUDIO [P] ▴"
		b_exp.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_exp, Color("#f59e0b"), Color(0.22, 0.12, 0.03, 0.96), Color("#fef08a"), true)
		b_exp.tooltip_text = "Expand Map Studio Playtest Bar (or press [P] to edit map)"
		b_exp.pressed.connect(func(): toggle_top_bar_collapsed())
		top_bar_hb.add_child(b_exp)
		_layout_top_bar(vp_w)
		return

	var use_compact_btns: bool = not editing
	var btn_font_sz: int = 10 if use_compact_btns else 11
	top_bar_hb.add_theme_constant_override("separation", 4 if use_compact_btns else 6)
	if top_bar_hb2 != null:
		top_bar_hb2.add_theme_constant_override("separation", 4)
		top_bar_hb2.visible = compact_play

	var b_play := Button.new()
	b_play.text = "▶ PLAYTEST [P]" if editing else ("■ EDIT [P]" if use_compact_btns else "■ EDIT MAP [P]")
	b_play.add_theme_font_size_override("font_size", 12 if editing else 10)
	if editing:
		_apply_btn_style(b_play, Color("#4ade80"), Color(0.05, 0.22, 0.12, 0.96), Color("#bbf7d0"), false)
	else:
		_apply_btn_style(b_play, Color("#f59e0b"), Color(0.26, 0.14, 0.03, 0.96), Color("#fef08a"), true)
	b_play.pressed.connect(func(): mm.toggle_playtest())
	top_bar_hb.add_child(b_play)

	# Difficulty Switcher (Standard / Hard / Apex)
	for dt in Schema.DIFFICULTY_TIERS:
		var dl: int = int(dt["level"])
		var is_cur: bool = (int(mm.active_difficulty) == dl)
		var dc: Color = dt["color"]
		var bd := Button.new()
		bd.text = ("%d %s" % [dl, str(dt["name"]).substr(0, 4).to_upper()]) if use_compact_btns else ("%s [%d]" % [str(dt["name"]).substr(0, 4).to_upper(), dl])
		bd.add_theme_font_size_override("font_size", btn_font_sz)
		_apply_btn_style(bd, dc if is_cur else Color("#475569"), Color(dc.r * 0.28, dc.g * 0.28, dc.b * 0.28, 0.96) if is_cur else Color(0.06, 0.07, 0.11, 0.92), Color("#ffffff") if is_cur else Color("#94a3b8"), use_compact_btns)
		bd.pressed.connect(func(): mm.set_difficulty(dl))
		top_bar_hb.add_child(bd)

	# Quick Hero Switcher (Iterate Hero Abilities <-> Map Obstacles in 1 Click!)
	var all_h: Array = DataDB.all_heroes
	var cur_h_name: String = str(m.hero_data.get("heroName", "Hero")) if m != null else "Hero"
	var b_hero := Button.new()
	b_hero.text = "Hero: %s ▸" % cur_h_name
	b_hero.add_theme_font_size_override("font_size", btn_font_sz)
	_apply_btn_style(b_hero, Color("#38bdf8"), Color(0.04, 0.12, 0.20, 0.95), Color("#bae6fd"), use_compact_btns)
	b_hero.pressed.connect(func():
		if not all_h.is_empty():
			var next_hi: int = (int(m.selected_hero_idx) + 1) % all_h.size()
			mm.switch_hero(next_hi)
	)
	var row2_target: HBoxContainer = top_bar_hb2 if (compact_play and top_bar_hb2 != null) else top_bar_hb

	if editing:
		top_bar_hb.add_child(b_hero)

		var b_undo := Button.new()
		b_undo.text = "↶ Undo"
		b_undo.add_theme_font_size_override("font_size", 11)
		_apply_btn_style(b_undo, Color("#64748b"), Color(0.08, 0.09, 0.14, 0.94), Color("#e2e8f0"))
		b_undo.pressed.connect(func(): mm.undo())
		top_bar_hb.add_child(b_undo)

		var b_redo := Button.new()
		b_redo.text = "↷ Redo"
		b_redo.add_theme_font_size_override("font_size", 11)
		_apply_btn_style(b_redo, Color("#64748b"), Color(0.08, 0.09, 0.14, 0.94), Color("#e2e8f0"))
		b_redo.pressed.connect(func(): mm.redo())
		top_bar_hb.add_child(b_redo)

		var b_save := Button.new()
		b_save.text = "💾 Save"
		b_save.add_theme_font_size_override("font_size", 11)
		_apply_btn_style(b_save, Color("#c89b44"), Color(0.18, 0.12, 0.04, 0.96), Color("#fef08a"))
		b_save.pressed.connect(func():
			var t_val: String = _title_edit.text if (_title_edit != null and is_instance_valid(_title_edit)) else ""
			var s_val: String = _slug_edit.text if (_slug_edit != null and is_instance_valid(_slug_edit)) else ""
			var p_val: String = _purpose_edit.text if (_purpose_edit != null and is_instance_valid(_purpose_edit)) else ""
			mm.save_current_map(t_val, s_val, p_val)
		)
		top_bar_hb.add_child(b_save)

		var sc_d: Dictionary = mm.map_score
		if not sc_d.is_empty():
			var gc: Color = sc_d.get("grade_color", Color("#fde047"))
			var b_sc := Button.new()
			b_sc.text = "★ %s · %d/100" % [str(sc_d.get("grade", "?")), int(sc_d.get("total", 0))]
			b_sc.add_theme_font_size_override("font_size", 11)
			_apply_btn_style(b_sc, gc, Color(gc.r * 0.22, gc.g * 0.22, gc.b * 0.22, 0.96), Color("#ffffff"))
			b_sc.pressed.connect(func():
				drawer_open = true
				set_tab("MAP")
				refresh_all()
			)
			top_bar_hb.add_child(b_sc)
	else:
		var b_rst := Button.new()
		b_rst.text = "↺ Reset"
		b_rst.add_theme_font_size_override("font_size", btn_font_sz)
		_apply_btn_style(b_rst, Color("#38bdf8"), Color(0.05, 0.12, 0.20, 0.95), Color("#bae6fd"), true)
		b_rst.tooltip_text = "Reset Playtest"
		b_rst.pressed.connect(func(): mm.reset_playtest())
		top_bar_hb.add_child(b_rst)

		row2_target.add_child(b_hero)

		var b_ai := Button.new()
		b_ai.text = ("AI: OFF" if mm.ai_frozen else "AI: ON") if use_compact_btns else ("AI: FROZEN" if mm.ai_frozen else "AI: ACTIVE")
		b_ai.add_theme_font_size_override("font_size", btn_font_sz)
		_apply_btn_style(b_ai, Color("#94a3b8") if mm.ai_frozen else Color("#f87171"), Color(0.10, 0.11, 0.16, 0.95), Color("#e2e8f0"), true)
		b_ai.tooltip_text = "Toggle Enemy AI Active / Frozen"
		b_ai.pressed.connect(func():
			mm.ai_frozen = not mm.ai_frozen
			_rebuild_top_bar()
		)
		row2_target.add_child(b_ai)

		var b_god := Button.new()
		b_god.text = "GOD: ON" if mm.god_mode else "GOD: OFF"
		b_god.add_theme_font_size_override("font_size", btn_font_sz)
		_apply_btn_style(b_god, Color("#fde047") if mm.god_mode else Color("#64748b"), Color(0.20, 0.15, 0.04, 0.95) if mm.god_mode else Color(0.08, 0.09, 0.14, 0.95), Color("#fef08a") if mm.god_mode else Color("#cbd5e1"), true)
		b_god.pressed.connect(func():
			mm.god_mode = not mm.god_mode
			_rebuild_top_bar()
		)
		row2_target.add_child(b_god)

		var b_col := Button.new()
		b_col.name = "StudioCollapseBtn"
		b_col.text = "▾"
		b_col.add_theme_font_size_override("font_size", btn_font_sz)
		_apply_btn_style(b_col, Color("#94a3b8"), Color(0.07, 0.08, 0.13, 0.95), Color("#e2e8f0"), true)
		b_col.tooltip_text = "Collapse Map Studio Bar"
		b_col.pressed.connect(func(): toggle_top_bar_collapsed())
		top_bar_hb.add_child(b_col)

	_layout_top_bar(vp_w)

func _build_status_bar() -> void:
	status_bar = _make_gothic_panel(Color("#64748b"), Color(0.03, 0.036, 0.06, 0.90), false)
	status_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	status_bar.offset_left = -460
	status_bar.offset_right = 460
	status_bar.offset_top = -44
	status_bar.offset_bottom = -8
	status_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(status_bar)

	status_lbl = Label.new()
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_lbl.add_theme_font_size_override("font_size", 11)
	status_lbl.add_theme_color_override("font_color", Color("#cbd5e1"))
	status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if m != null and m.fantasy_font != null:
		status_lbl.add_theme_font_override("font", m.fantasy_font)
	status_bar.add_child(status_lbl)

func _build_collapsed_pill() -> void:
	collapsed_btn = Button.new()
	collapsed_btn.text = "Map Studio [Tab]"
	collapsed_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	collapsed_btn.offset_left = -168
	collapsed_btn.offset_right = -12
	collapsed_btn.offset_top = 60
	collapsed_btn.offset_bottom = 92
	_apply_btn_style(collapsed_btn, Color("#c89b44"), Color(0.08, 0.07, 0.05, 0.95), Color("#fef08a"))
	collapsed_btn.pressed.connect(func(): toggle_drawer())
	collapsed_btn.visible = false
	root_ctrl.add_child(collapsed_btn)

func _build_drawer() -> void:
	drawer_panel = _make_gothic_panel(Color("#c89b44"), Color(0.035, 0.042, 0.068, 0.95), true)
	drawer_panel.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	drawer_panel.offset_left = -352
	drawer_panel.offset_right = -10
	drawer_panel.offset_top = 58
	drawer_panel.offset_bottom = -52
	drawer_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root_ctrl.add_child(drawer_panel)

	var main_vb := VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 6)
	drawer_panel.add_child(main_vb)

	var hdr_row := HBoxContainer.new()
	var title_l := _make_section_label("CRUCIBLE MAP STUDIO", Color("#fef08a"))
	title_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_l.add_theme_font_size_override("font_size", 13)
	hdr_row.add_child(title_l)

	var b_hide := Button.new()
	b_hide.text = "Hide [Tab]"
	b_hide.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_hide, Color("#64748b"), Color(0.08, 0.09, 0.14, 0.94), Color("#cbd5e1"))
	b_hide.pressed.connect(func(): toggle_drawer())
	hdr_row.add_child(b_hide)
	main_vb.add_child(hdr_row)

	# 2 rows of 3 crisp tabs
	var tab_defs: Array = [
		[{"id": "TERRAIN", "lbl": "Terrain"}, {"id": "OBSTACLES", "lbl": "Obstacles"}, {"id": "PROPS", "lbl": "Props/FX"}],
		[{"id": "FOES", "lbl": "Foes"}, {"id": "MAP", "lbl": "Map/Check"}, {"id": "FILES", "lbl": "Files"}],
	]
	for row_d in tab_defs:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		for td in row_d:
			var tb := Button.new()
			tb.text = str(td["lbl"])
			tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tb.add_theme_font_size_override("font_size", 11)
			var tid: String = str(td["id"])
			tb.pressed.connect(func(): set_tab(tid))
			hb.add_child(tb)
			tab_btns[tid] = tb
		main_vb.add_child(hb)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main_vb.add_child(sc)

	tab_body = VBoxContainer.new()
	tab_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_body.add_theme_constant_override("separation", 6)
	sc.add_child(tab_body)

func _style_tab_buttons() -> void:
	for tid in tab_btns.keys():
		var tb: Button = tab_btns[tid] as Button
		if not is_instance_valid(tb): continue
		var act: bool = (str(tid) == active_tab)
		_apply_btn_style(tb, Color("#f59e0b") if act else Color("#475569"), Color(0.22, 0.13, 0.04, 0.96) if act else Color(0.06, 0.07, 0.11, 0.94), Color("#fef08a") if act else Color("#cbd5e1"))

# ------------------------------------------------------------------------------
# Tab Bodies
# ------------------------------------------------------------------------------

func _rebuild_tab_body() -> void:
	if tab_body == null or not is_instance_valid(tab_body) or mm == null:
		return
	for ch in tab_body.get_children():
		ch.queue_free()
	_title_edit = null
	_slug_edit = null
	_purpose_edit = null

	match active_tab:
		"TERRAIN": _build_tab_terrain()
		"OBSTACLES": _build_tab_obstacles()
		"PROPS": _build_tab_props()
		"FOES": _build_tab_foes()
		"MAP": _build_tab_map()
		"FILES": _build_tab_files()

func _add_diff_tag_selector() -> void:
	tab_body.add_child(_make_section_label("PLACEMENT DIFFICULTY TAG", Color("#94a3b8")))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	var presets: Array = [
		{"lbl": "All (1-3)", "lo": 1, "hi": 3, "col": Color("#94a3b8")},
		{"lbl": "Std (1)", "lo": 1, "hi": 1, "col": Color("#4ade80")},
		{"lbl": "Hard+ (2-3)", "lo": 2, "hi": 3, "col": Color("#f59e0b")},
		{"lbl": "Apex (3)", "lo": 3, "hi": 3, "col": Color("#f43f5e")},
	]
	for pr in presets:
		var lo: int = int(pr["lo"])
		var hi: int = int(pr["hi"])
		var is_cur: bool = (int(mm.brush_min_diff) == lo and int(mm.brush_max_diff) == hi)
		var pc: Color = pr["col"]
		var b := Button.new()
		b.text = str(pr["lbl"])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b, pc if is_cur else Color("#334155"), Color(pc.r * 0.25, pc.g * 0.25, pc.b * 0.25, 0.95) if is_cur else Color(0.06, 0.07, 0.10, 0.94), Color("#ffffff") if is_cur else Color("#94a3b8"))
		b.pressed.connect(func():
			mm.brush_min_diff = lo
			mm.brush_max_diff = hi
			if mm.selected_obs_id != "":
				mm.update_selected_obstacle_params()
			else:
				_rebuild_tab_body()
		)
		hb.add_child(b)
	tab_body.add_child(hb)

func _add_brush_grid(tools: Array[Dictionary]) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	for td in tools:
		var bid: String = str(td["id"])
		var col: Color = td.get("col", Color("#94a3b8"))
		var is_cur: bool = (str(mm.active_brush_id) == bid)
		var b := Button.new()
		b.text = str(td["label"])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 11)
		_apply_btn_style(b, Color("#fef08a") if is_cur else col.darkened(0.18), Color(col.r * 0.30, col.g * 0.30, col.b * 0.30, 0.96) if is_cur else Color(0.06, 0.07, 0.11, 0.94), Color("#ffffff") if is_cur else col.lightened(0.32))
		b.pressed.connect(func(): mm.select_brush(bid))
		grid.add_child(b)
	tab_body.add_child(grid)

func _build_tab_terrain() -> void:
	# Brush size & Direction row
	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 4)
	for sz in [1, 2, 3]:
		var bs := Button.new()
		bs.text = "%dx%d" % [sz, sz]
		bs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bs.add_theme_font_size_override("font_size", 11)
		var cur_s: bool = (int(mm.brush_size) == sz)
		_apply_btn_style(bs, Color("#38bdf8") if cur_s else Color("#475569"), Color(0.06, 0.16, 0.24, 0.96) if cur_s else Color(0.06, 0.07, 0.11, 0.94), Color("#e0f2fe") if cur_s else Color("#94a3b8"))
		var cap_sz: int = sz
		bs.pressed.connect(func():
			mm.brush_size = cap_sz
			_rebuild_tab_body()
			refresh_status()
		)
		ctrl_row.add_child(bs)
	var b_rot := Button.new()
	b_rot.text = "Dir [R]: %s" % mm._dir_name(mm.brush_dir).substr(0, 1)
	b_rot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_rot.add_theme_font_size_override("font_size", 11)
	_apply_btn_style(b_rot, Color("#f59e0b"), Color(0.18, 0.11, 0.04, 0.96), Color("#fef08a"))
	b_rot.pressed.connect(func(): mm.rotate_brush_dir())
	ctrl_row.add_child(b_rot)
	tab_body.add_child(ctrl_row)

	tab_body.add_child(_make_section_label("ARCHITECTURE & ELEVATION", Color("#c89b44")))
	_add_brush_grid(mm.TERRAIN_TOOLS)
	_add_diff_tag_selector()

func _add_stepper_row(lbl_txt: String, val_txt: String, on_minus: Callable, on_plus: Callable) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	var l := Label.new()
	l.text = lbl_txt
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color("#cbd5e1"))
	hb.add_child(l)
	var bm := Button.new()
	bm.text = "-"
	bm.custom_minimum_size = Vector2(28, 0)
	_apply_btn_style(bm, Color("#475569"), Color(0.08, 0.09, 0.14, 0.95), Color("#e2e8f0"))
	bm.pressed.connect(on_minus)
	hb.add_child(bm)
	var lv := Label.new()
	lv.text = val_txt
	lv.custom_minimum_size = Vector2(54, 0)
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_theme_font_size_override("font_size", 11)
	lv.add_theme_color_override("font_color", Color("#fef08a"))
	hb.add_child(lv)
	var bp := Button.new()
	bp.text = "+"
	bp.custom_minimum_size = Vector2(28, 0)
	_apply_btn_style(bp, Color("#475569"), Color(0.08, 0.09, 0.14, 0.95), Color("#e2e8f0"))
	bp.pressed.connect(on_plus)
	hb.add_child(bp)
	tab_body.add_child(hb)

func _build_tab_obstacles() -> void:
	tab_body.add_child(_make_section_label("CLOCKWORK FOUNDRY OBSTACLES", Color("#fb923c")))
	_add_brush_grid(mm.OBSTACLE_TOOLS)

	var desc_l := Label.new()
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_l.add_theme_font_size_override("font_size", 10)
	desc_l.add_theme_color_override("font_color", Color("#94a3b8"))
	var match_k: String = ""
	for ot in mm.OBSTACLE_TOOLS:
		if str(ot["id"]) == str(mm.active_brush_id):
			match_k = str(ot.get("kind", ""))
			break
	if match_k != "":
		var odef_ui: Dictionary = Schema.get_obstacle_def(match_k)
		var cur_bd_o: int = int(mm.doc.get("biome_depth", 1))
		var chap_o: int = Schema.get_chapter_for_depth(cur_bd_o)
		var fit_tag: String = Schema.is_obstacle_native_to_chapter(match_k, cur_bd_o)
		var fit_l := Label.new()
		fit_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fit_l.add_theme_font_size_override("font_size", 10)
		if fit_tag == "NATIVE":
			fit_l.text = "✓ NATIVE TO CH.%d · %s" % [chap_o, str(odef_ui.get("industrial_role", ""))]
			fit_l.add_theme_color_override("font_color", Color("#86efac"))
		elif fit_tag == "SECONDARY":
			fit_l.text = "◐ SECONDARY IN CH.%d · %s" % [chap_o, str(odef_ui.get("industrial_role", ""))]
			fit_l.add_theme_color_override("font_color", Color("#fde68a"))
		else:
			fit_l.text = "⚠ OUT-OF-STRATUM FOR CH.%d · %s" % [chap_o, str(odef_ui.get("industrial_role", ""))]
			fit_l.add_theme_color_override("font_color", Color("#fda4af"))
		tab_body.add_child(fit_l)
		desc_l.text = str(odef_ui.get("desc", ""))
	else:
		desc_l.text = "Use Link Floor Switch to bind Drawbridges, Winch Gates, or Hazard suppressors to weight plates!"
	tab_body.add_child(desc_l)

	tab_body.add_child(_make_section_label("TIMING & LANE PARAMETERS", Color("#c89b44")))
	var b_rot := Button.new()
	b_rot.text = "Direction [R]: %s" % mm._dir_name(mm.brush_dir)
	b_rot.add_theme_font_size_override("font_size", 11)
	_apply_btn_style(b_rot, Color("#f59e0b"), Color(0.18, 0.11, 0.04, 0.96), Color("#fef08a"))
	b_rot.pressed.connect(func(): mm.rotate_brush_dir())
	tab_body.add_child(b_rot)

	_add_stepper_row("Lane Length (tiles)", str(int(mm.obs_length)),
		func(): mm.obs_length = maxi(1, int(mm.obs_length) - 1); mm.update_selected_obstacle_params(); _rebuild_tab_body(),
		func(): mm.obs_length = mini(8, int(mm.obs_length) + 1); mm.update_selected_obstacle_params(); _rebuild_tab_body())
	_add_stepper_row("Cycle Period (s)", "%.1fs" % float(mm.obs_period),
		func(): mm.obs_period = maxf(1.0, snappedf(float(mm.obs_period) - 0.2, 0.1)); mm.update_selected_obstacle_params(); _rebuild_tab_body(),
		func(): mm.obs_period = minf(10.0, snappedf(float(mm.obs_period) + 0.2, 0.1)); mm.update_selected_obstacle_params(); _rebuild_tab_body())
	_add_stepper_row("Active / Crumble (s)", "%.2fs" % float(mm.obs_active_dur),
		func(): mm.obs_active_dur = maxf(0.25, snappedf(float(mm.obs_active_dur) - 0.1, 0.05)); mm.update_selected_obstacle_params(); _rebuild_tab_body(),
		func(): mm.obs_active_dur = minf(5.0, snappedf(float(mm.obs_active_dur) + 0.1, 0.05)); mm.update_selected_obstacle_params(); _rebuild_tab_body())
	_add_stepper_row("Phase Offset (s)", "%.1fs" % float(mm.obs_phase),
		func(): mm.obs_phase = maxf(0.0, snappedf(float(mm.obs_phase) - 0.2, 0.1)); mm.update_selected_obstacle_params(); _rebuild_tab_body(),
		func(): mm.obs_phase = minf(8.0, snappedf(float(mm.obs_phase) + 0.2, 0.1)); mm.update_selected_obstacle_params(); _rebuild_tab_body())
	_add_stepper_row("Damage", str(int(mm.obs_damage)),
		func(): mm.obs_damage = maxi(0, int(mm.obs_damage) - 1); mm.update_selected_obstacle_params(); _rebuild_tab_body(),
		func(): mm.obs_damage = mini(30, int(mm.obs_damage) + 1); mm.update_selected_obstacle_params(); _rebuild_tab_body())

	if mm.selected_obs_id != "":
		var b_un := Button.new()
		b_un.text = "Unlink Floor Switch (Use Timer)"
		b_un.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_un, Color("#c084fc"), Color(0.14, 0.08, 0.20, 0.95), Color("#e9d5ff"))
		b_un.pressed.connect(func(): mm.clear_selected_obstacle_switch())
		tab_body.add_child(b_un)

	_add_diff_tag_selector()

func _build_tab_props() -> void:
	tab_body.add_child(_make_section_label("INTERACTIVE PROPS & ELEMENTS", Color("#38bdf8")))
	_add_brush_grid(mm.PROP_TOOLS)
	tab_body.add_child(_make_section_label("FOUNDRY & CATHEDRAL LANDMARKS", Color("#fbbf24")))
	_add_brush_grid(mm.SCENIC_TOOLS)
	_add_diff_tag_selector()

func _build_tab_foes() -> void:
	tab_body.add_child(_make_section_label("CLOCKWORK GUARDS & PATROLS", Color("#f87171")))
	var b_vip := Button.new()
	b_vip.text = "Place as Overseer VIP: %s" % ("YES (Seals Exit)" if mm.place_overseer else "NO (Standard)")
	b_vip.add_theme_font_size_override("font_size", 11)
	_apply_btn_style(b_vip, Color("#fde047") if mm.place_overseer else Color("#475569"), Color(0.24, 0.16, 0.04, 0.95) if mm.place_overseer else Color(0.07, 0.08, 0.12, 0.95), Color("#fef08a") if mm.place_overseer else Color("#cbd5e1"))
	b_vip.pressed.connect(func():
		mm.place_overseer = not mm.place_overseer
		_rebuild_tab_body()
	)
	tab_body.add_child(b_vip)

	_add_brush_grid(mm.FOE_TOOLS)
	_add_diff_tag_selector()

	var tip := Label.new()
	tip.text = "Tip: Pick 'Edit Patrol Path', LMB click a Guard to select them, then LMB click tiles to draw their loop (RMB pops last waypoint)."
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_font_size_override("font_size", 10)
	tip.add_theme_color_override("font_color", Color("#94a3b8"))
	tab_body.add_child(tip)

func _build_tab_map() -> void:
	tab_body.add_child(_make_section_label("MAP METADATA & SIZE", Color("#c89b44")))
	_title_edit = LineEdit.new()
	_title_edit.placeholder_text = "Map Title"
	_title_edit.text = str(mm.doc.get("title", "Untitled Crucible"))
	_title_edit.text_submitted.connect(func(nt: String): mm.doc["title"] = nt)
	tab_body.add_child(_title_edit)

	_slug_edit = LineEdit.new()
	_slug_edit.placeholder_text = "file_slug"
	_slug_edit.text = str(mm.doc.get("id", "untitled_map"))
	tab_body.add_child(_slug_edit)

	var sz_lbl := Label.new()
	sz_lbl.text = "Current Size: %dx%d  ·  Resize or Create Blank:" % [int(mm.doc.get("map_w", 36)), int(mm.doc.get("map_h", 24))]
	sz_lbl.add_theme_font_size_override("font_size", 10)
	sz_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
	tab_body.add_child(sz_lbl)

	for sp in Schema.SIZE_PRESETS:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		var pw: int = int(sp["w"])
		var ph: int = int(sp["h"])
		var b_res := Button.new()
		b_res.text = "Resize %s" % str(sp["label"])
		b_res.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_res.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_res, Color("#475569"), Color(0.07, 0.08, 0.12, 0.94), Color("#e2e8f0"))
		b_res.pressed.connect(func(): mm.resize_current_map(pw, ph))
		hb.add_child(b_res)

		var b_new := Button.new()
		b_new.text = "New"
		b_new.custom_minimum_size = Vector2(46, 0)
		b_new.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_new, Color("#f59e0b"), Color(0.18, 0.11, 0.04, 0.94), Color("#fef08a"))
		b_new.pressed.connect(func(): mm.new_blank_map(pw, ph, _title_edit.text if _title_edit != null else "New Crucible"))
		hb.add_child(b_new)
		tab_body.add_child(hb)

	# Biome / Chapter Palette Picker
	tab_body.add_child(_make_section_label("BIOME / CHAPTER PALETTE", Color("#38bdf8")))
	var chap_grid := GridContainer.new()
	chap_grid.columns = 2
	chap_grid.add_theme_constant_override("h_separation", 4)
	chap_grid.add_theme_constant_override("v_separation", 4)
	var cur_bd: int = int(mm.doc.get("biome_depth", 1))
	var chaps: Array = [
		{"d": 1, "lbl": "I: Undercroft"}, {"d": 4, "lbl": "II: Ember Crypts"},
		{"d": 7, "lbl": "III: Cisterns"}, {"d": 10, "lbl": "IV: Catacombs"},
		{"d": 13, "lbl": "V: Obsidian Forge"}, {"d": 16, "lbl": "VI: Sanctum"},
	]
	for ch_d in chaps:
		var dd: int = int(ch_d["d"])
		var cur_c: bool = (int((cur_bd - 1) / 3) == int((dd - 1) / 3))
		var bc := Button.new()
		bc.text = str(ch_d["lbl"])
		bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bc.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(bc, Color("#38bdf8") if cur_c else Color("#475569"), Color(0.06, 0.16, 0.24, 0.95) if cur_c else Color(0.06, 0.07, 0.11, 0.94), Color("#e0f2fe") if cur_c else Color("#cbd5e1"))
		bc.pressed.connect(func(): mm.set_biome_depth(dd))
		chap_grid.add_child(bc)
	tab_body.add_child(chap_grid)

	# Diegetic Stratum Industrial Brief & Floor Purpose (LORE_BIBLE.md)
	var c_prof: Dictionary = Schema.get_chapter_industrial_profile(cur_bd)
	tab_body.add_child(_make_section_label("STRATUM INDUSTRIAL ROLE (CH.%d)" % int(c_prof["chapter"]), Color("#fbbf24")))
	var brief_l := Label.new()
	brief_l.text = "%s — %s\nNative Machines: %s" % [
		str(c_prof["facility_role"]),
		str(c_prof["what_is_processed"]),
		", ".join(PackedStringArray(c_prof.get("native_obstacles", []))),
	]
	brief_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	brief_l.add_theme_font_size_override("font_size", 10)
	brief_l.add_theme_color_override("font_color", Color("#cbd5e1"))
	tab_body.add_child(brief_l)

	_purpose_edit = LineEdit.new()
	_purpose_edit.placeholder_text = "What is made/processed on this floor?"
	_purpose_edit.text = str(mm.doc.get("industrial_purpose", ""))
	_purpose_edit.text_submitted.connect(func(np: String): mm.set_industrial_purpose(np))
	tab_body.add_child(_purpose_edit)

	var b_def_p := Button.new()
	b_def_p.text = "⚙ Stamp Ch.%d Industrial Purpose" % int(c_prof["chapter"])
	b_def_p.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_def_p, Color("#c89b44"), Color(0.14, 0.10, 0.04, 0.94), Color("#fef08a"))
	var cap_def_p: String = "%s: %s" % [str(c_prof["facility_role"]), str(c_prof["what_is_processed"])]
	b_def_p.pressed.connect(func(): mm.set_industrial_purpose(cap_def_p))
	tab_body.add_child(b_def_p)

	# Per-Difficulty Crucible Condition selector
	var d_cfg: Dictionary = Schema.get_difficulty_cfg(int(mm.active_difficulty))
	tab_body.add_child(_make_section_label("CONDITION FOR %s" % str(d_cfg["name"]).to_upper(), d_cfg["color"]))
	var cond_map: Dictionary = mm.doc.get("difficulty_conditions", {})
	var cur_cond: String = str(cond_map.get(str(mm.active_difficulty), "CLEAR"))
	var cond_grid := GridContainer.new()
	cond_grid.columns = 2
	cond_grid.add_theme_constant_override("h_separation", 4)
	cond_grid.add_theme_constant_override("v_separation", 4)
	for c_def in DioramaLib.CONDITIONS:
		var cid: String = str(c_def["id"])
		var act_c: bool = (cid == cur_cond)
		var b_co := Button.new()
		b_co.text = str(c_def["name"]).substr(0, 16)
		b_co.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_co.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_co, Color("#f59e0b") if act_c else Color("#475569"), Color(0.22, 0.13, 0.04, 0.95) if act_c else Color(0.06, 0.07, 0.11, 0.94), Color("#fef08a") if act_c else Color("#cbd5e1"))
		b_co.pressed.connect(func(): mm.set_difficulty_condition(int(mm.active_difficulty), cid))
		cond_grid.add_child(b_co)
	tab_body.add_child(cond_grid)

	# Overlays
	tab_body.add_child(_make_section_label("AUTHORING OVERLAYS", Color("#94a3b8")))
	var ov_row := HBoxContainer.new()
	ov_row.add_theme_constant_override("separation", 4)
	for ov in [
		{"k": "grid", "lbl": "Grid [G]", "on": mm.show_grid},
		{"k": "links", "lbl": "Links", "on": mm.show_links},
		{"k": "rulers", "lbl": "Jump/Kick", "on": mm.show_rulers},
	]:
		var bo := Button.new()
		bo.text = str(ov["lbl"])
		bo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bo.add_theme_font_size_override("font_size", 10)
		var is_on: bool = bool(ov["on"])
		_apply_btn_style(bo, Color("#4ade80") if is_on else Color("#475569"), Color(0.06, 0.18, 0.10, 0.94) if is_on else Color(0.06, 0.07, 0.11, 0.94), Color("#bbf7d0") if is_on else Color("#94a3b8"))
		var ok: String = str(ov["k"])
		bo.pressed.connect(func():
			if ok == "grid": mm.show_grid = not mm.show_grid
			elif ok == "links": mm.show_links = not mm.show_links
			else: mm.show_rulers = not mm.show_rulers
			_rebuild_tab_body()
		)
		ov_row.add_child(bo)
	tab_body.add_child(ov_row)

	# Live 8-Pillar Curated Map Score Card
	var sc: Dictionary = mm.map_score
	if not sc.is_empty():
		var gcol: Color = sc.get("grade_color", Color("#fde047"))
		var p_tot: int = int(sc.get("penalty_total", 0))
		var p_sfx: String = ("  (-%d PENALTIES)" % p_tot) if p_tot > 0 else ""
		tab_body.add_child(_make_section_label("RUBRIC v4.1: %s · %d / 100%s" % [str(sc.get("grade", "?")), int(sc.get("total", 0)), p_sfx], gcol))
		var nar_l := Label.new()
		nar_l.text = str(sc.get("narrative", ""))
		nar_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nar_l.add_theme_font_size_override("font_size", 10)
		nar_l.add_theme_color_override("font_color", Color("#e2e8f0"))
		tab_body.add_child(nar_l)

		var pen_arr: Array = sc.get("penalties", [])
		if not pen_arr.is_empty():
			tab_body.add_child(_make_section_label("ADVERSARIAL EXPLOITS DETECTED (%d)" % pen_arr.size(), Color("#f43f5e")))
			for pen in pen_arr:
				var bp := Button.new()
				bp.text = "[! -%d] %s" % [int(pen.get("pts", 0)), str(pen.get("msg", ""))]
				bp.alignment = HORIZONTAL_ALIGNMENT_LEFT
				bp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				bp.add_theme_font_size_override("font_size", 10)
				_apply_btn_style(bp, Color("#f43f5e"), Color(0.24, 0.05, 0.08, 0.96), Color("#fecdd3"))
				var ppos: Vector2i = pen.get("pos", Vector2i(-1, -1))
				bp.pressed.connect(func():
					if ppos.x >= 0:
						mm.focus_camera_on_tile(ppos)
				)
				tab_body.add_child(bp)

		for pil in sc.get("pillars", []):
			var psc: int = int(pil.get("score", 0))
			var pmx: int = maxi(1, int(pil.get("max", 10)))
			var ratio: float = float(psc) / float(pmx)
			var pcol: Color = Color("#4ade80") if ratio >= 0.84 else (Color("#fbbf24") if ratio >= 0.60 else Color("#f87171"))
			var prow := VBoxContainer.new()
			prow.add_theme_constant_override("separation", 1)
			var plbl := Label.new()
			plbl.text = "%s: %d/%d  (%s)" % [str(pil.get("name", "")), psc, pmx, str(pil.get("detail", ""))]
			plbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			plbl.add_theme_font_size_override("font_size", 10)
			plbl.add_theme_color_override("font_color", pcol)
			prow.add_child(plbl)
			var bar_bg := ColorRect.new()
			bar_bg.custom_minimum_size = Vector2(0, 4)
			bar_bg.color = Color(0.12, 0.14, 0.20, 0.95)
			var bar_fill := ColorRect.new()
			bar_fill.color = pcol
			bar_fill.anchor_right = clampf(ratio, 0.0, 1.0)
			bar_fill.anchor_bottom = 1.0
			bar_bg.add_child(bar_fill)
			prow.add_child(bar_bg)
			tab_body.add_child(prow)

		for st_txt in sc.get("strengths", []):
			var sl := Label.new()
			sl.text = "+ %s" % str(st_txt)
			sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sl.add_theme_font_size_override("font_size", 10)
			sl.add_theme_color_override("font_color", Color("#86efac"))
			tab_body.add_child(sl)
		for imp_txt in sc.get("improvements", []):
			var il := Label.new()
			il.text = "• %s" % str(imp_txt)
			il.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			il.add_theme_font_size_override("font_size", 10)
			il.add_theme_color_override("font_color", Color("#fde68a"))
			tab_body.add_child(il)

	# Automated Curated Map Validator
	tab_body.add_child(_make_section_label("CURATED MAP VALIDATOR", Color("#fde047")))
	for iss in mm.validation_issues:
		var sev: String = str(iss.get("sev", "OK"))
		var ic: Color = Color("#4ade80") if sev == "OK" else (Color("#ef4444") if sev == "ERROR" else (Color("#f59e0b") if sev == "WARN" else Color("#38bdf8")))
		var bi := Button.new()
		bi.text = "[%s] %s" % [sev, str(iss.get("msg", ""))]
		bi.alignment = HORIZONTAL_ALIGNMENT_LEFT
		bi.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bi.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(bi, ic, Color(ic.r * 0.14, ic.g * 0.14, ic.b * 0.14, 0.92), ic.lightened(0.32))
		var ip: Vector2i = iss.get("pos", Vector2i(-1, -1))
		bi.pressed.connect(func():
			if ip.x >= 0:
				mm.focus_camera_on_tile(ip)
		)
		tab_body.add_child(bi)

func _build_tab_files() -> void:
	tab_body.add_child(_make_section_label("SAVE CURATED MAP (JSON)", Color("#fde047")))
	var b_sv := Button.new()
	b_sv.text = "💾 Save to data/maps/%s.json [Ctrl+S]" % Schema.sanitize_slug(str(mm.doc.get("id", "custom_map")))
	b_sv.add_theme_font_size_override("font_size", 11)
	_apply_btn_style(b_sv, Color("#4ade80"), Color(0.06, 0.20, 0.10, 0.96), Color("#bbf7d0"))
	b_sv.pressed.connect(func(): mm.save_current_map())
	tab_body.add_child(b_sv)

	tab_body.add_child(_make_section_label("IMPORT STARTER / BUILT-IN DIORAMAS", Color("#38bdf8")))
	for imp in [
		{"idx": -1, "lbl": "★ Grand Multi-Floor: Terraced Crucible Works (Ch.V · 56x36)"},
		{"idx": 0, "lbl": "★ Gauntlet: Obsidian Stamping Floor (Ch.V · 36x24)"},
		{"idx": 1, "lbl": "Import Depth 1: Cistern Gatehouse (44x28)"},
		{"idx": 2, "lbl": "Import Depth 2: Smelting Works (44x28)"},
		{"idx": 3, "lbl": "Import Depth 3: Spillway Cathedral (44x28)"},
	]:
		var bi := Button.new()
		bi.text = str(imp["lbl"])
		bi.alignment = HORIZONTAL_ALIGNMENT_LEFT
		bi.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(bi, Color("#38bdf8"), Color(0.05, 0.12, 0.20, 0.94), Color("#bae6fd"))
		var cap_i: int = int(imp["idx"])
		bi.pressed.connect(func(): mm.import_builtin_diorama(cap_i))
		tab_body.add_child(bi)

	tab_body.add_child(_make_section_label("SAVED MAPS IN data/maps/", Color("#c89b44")))
	var saved_list: Array[Dictionary] = Schema.list_saved_maps()
	if saved_list.is_empty():
		var none_l := Label.new()
		none_l.text = "No saved JSON maps yet — click Save above!"
		none_l.add_theme_font_size_override("font_size", 10)
		none_l.add_theme_color_override("font_color", Color("#94a3b8"))
		tab_body.add_child(none_l)
	else:
		for sm in saved_list:
			var bl := Button.new()
			bl.text = "📂 %s  (%s · %d obs · %d foes)" % [str(sm["title"]), str(sm["size"]), int(sm["obstacles"]), int(sm["monsters"])]
			bl.alignment = HORIZONTAL_ALIGNMENT_LEFT
			bl.add_theme_font_size_override("font_size", 10)
			_apply_btn_style(bl, Color("#c89b44"), Color(0.09, 0.08, 0.06, 0.94), Color("#fef08a"))
			var slug_s: String = str(sm["slug"])
			bl.pressed.connect(func(): mm.load_saved_map(slug_s))
			tab_body.add_child(bl)
