extends Node
class_name MapMakerUI

## Forged Gothic Curated Map Maker Studio UI
## Provides:
##   - Top-Center Live Mode Bar (Edit <-> Playtest [P], Difficulty 1/2/3, Hero Swap, Cam/Timeline, Undo/Redo, Save, Grade)
##   - Collapsible Right-Side 8-Tab Studio Drawer ([Tab]: Terrain, Obstacles, Props/FX, Foes / Stamps, Lenses, Map/Check, Files)
##   - Bottom-Center Non-Blocking Tool & Ruler Status Bar

const Schema = preload("res://scripts/MapSchema.gd")
const DioramaLib = preload("res://scripts/DioramaLibrary.gd")
const GothicFrame = preload("res://scripts/GothicFrameOverlay.gd")
const Stamps = preload("res://scripts/MapMakerStamps.gd")
const AutoTools = preload("res://scripts/MapMakerAutoTools.gd")

var m: Node2D = null
var mm = null # MapMakerController
var root_ctrl: Control = null

var drawer_open: bool = true
var active_tab: String = "TERRAIN" # "TERRAIN" | "OBSTACLES" | "PROPS" | "FOES" | "STAMPS" | "LENSES" | "MAP" | "FILES"

var top_bar: PanelContainer = null
var top_bar_vb: VBoxContainer = null
var top_bar_hb: HBoxContainer = null
var top_bar_hb2: HBoxContainer = null
var _top_bar_collapsed: bool = false
var _last_top_bar_compact: bool = false
var _top_bar_style: StyleBoxFlat = null
var _score_btn: Button = null
var _cam_btn: Button = null
var _timeline_btn: Button = null
var drawer_panel: PanelContainer = null
var collapsed_btn: Button = null
var tab_btns: Dictionary = {}
var tab_body: VBoxContainer = null
var status_bar: PanelContainer = null
var status_lbl: Label = null

var _title_edit: LineEdit = null
var _slug_edit: LineEdit = null
var _purpose_edit: LineEdit = null
var _guard_name_edit: LineEdit = null
var _stamp_name_edit: LineEdit = null
var _share_code_edit: LineEdit = null
var _png_path_edit: LineEdit = null
var _png_dialog: FileDialog = null
var _draft_seed_edit: LineEdit = null
var _challenge_title_edit: LineEdit = null
var _challenge_desc_edit: LineEdit = null
var _timeline_slider: HSlider = null
var _timeline_val_lbl: Label = null
var _syncing_timeline_slider: bool = false

var _draft_chapter: int = 1
var _draft_size_idx: int = 2 # Compound (44x28)
var _draft_seed_text: String = "1001"
var _last_png_path: String = ""

func setup(host: Node2D, controller, hud_layer: CanvasLayer) -> void:
	m = host
	mm = controller
	if root_ctrl != null and is_instance_valid(root_ctrl):
		root_ctrl.queue_free()

	root_ctrl = Control.new()
	root_ctrl.name = "MapMakerUIRoot"
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.visible = false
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
	_score_btn = null
	_cam_btn = null
	_timeline_btn = null
	drawer_panel = null
	collapsed_btn = null
	tab_btns.clear()
	tab_body = null
	status_bar = null
	status_lbl = null
	_title_edit = null
	_slug_edit = null
	_purpose_edit = null
	_guard_name_edit = null
	_stamp_name_edit = null
	_share_code_edit = null
	_png_path_edit = null
	_png_dialog = null
	_draft_seed_edit = null
	_challenge_title_edit = null
	_challenge_desc_edit = null
	_timeline_slider = null
	_timeline_val_lbl = null

func set_visible_all(on: bool) -> void:
	var allow: bool = on and (m != null) and bool(m.is_map_maker_mode)
	if not allow:
		if root_ctrl != null and is_instance_valid(root_ctrl):
			root_ctrl.visible = false
		for p_node in [top_bar, drawer_panel, collapsed_btn, status_bar]:
			if p_node != null and is_instance_valid(p_node):
				(p_node as CanvasItem).visible = false
		return
	if root_ctrl == null or not is_instance_valid(root_ctrl):
		return
	root_ctrl.visible = true
	if top_bar != null and is_instance_valid(top_bar):
		top_bar.visible = true
	refresh_all()

func is_any_visible() -> bool:
	for p_node in [root_ctrl, top_bar, drawer_panel, collapsed_btn, status_bar]:
		if p_node != null and is_instance_valid(p_node) and (p_node as CanvasItem).visible:
			return true
	return false

func toggle_drawer() -> bool:
	if m == null or not bool(m.is_map_maker_mode):
		set_visible_all(false)
		return drawer_open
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
	if mm != null and bool(mm.is_editing) and mm.has_method("is_point_over_minimap") and bool(mm.is_point_over_minimap(pt)):
		return true
	return false

func _is_tab_line_edit_focused() -> bool:
	if tab_body == null or not is_instance_valid(tab_body) or not tab_body.is_inside_tree():
		return false
	var vp: Viewport = tab_body.get_viewport()
	if vp == null:
		return false
	var fo: Control = vp.gui_get_focus_owner()
	if fo == null or not is_instance_valid(fo):
		return false
	if not (fo is LineEdit or fo is TextEdit):
		return false
	return tab_body.is_ancestor_of(fo)

func _release_tab_focus() -> void:
	if _is_tab_line_edit_focused():
		var vp: Viewport = tab_body.get_viewport()
		if vp != null:
			vp.gui_release_focus()

static func _roman_chapter(chap: int) -> String:
	match clampi(chap, 1, 6):
		1: return "I"
		2: return "II"
		3: return "III"
		4: return "IV"
		5: return "V"
		_: return "VI"

static func _format_clear_stars_from_diffs(vdiffs_raw: Variant) -> String:
	if not (vdiffs_raw is Array):
		return ""
	var vdiffs: Array = vdiffs_raw as Array
	var out: String = ""
	for dv in [1, 2, 3]:
		if vdiffs.has(dv):
			out += "★%d" % dv
	return out

func _format_doc_clear_stars(doc_d: Dictionary) -> String:
	if doc_d.is_empty():
		return ""
	if not Schema.is_clear_verified_valid(doc_d):
		return ""
	var stars: String = _format_clear_stars_from_diffs(doc_d.get("verified_diffs", []))
	return (" " + stars) if stars != "" else ""

func _format_entry_clear_stars(entry_d: Dictionary) -> String:
	var vhash: String = str(entry_d.get("verified_hash", "")).strip_edges()
	if vhash.length() < 8:
		return ""
	var stars: String = _format_clear_stars_from_diffs(entry_d.get("verified_diffs", []))
	return (" " + stars) if stars != "" else ""

func _cam_mode_short_label() -> String:
	var cm: String = str(mm.get_camera_mode()) if (mm != null and mm.has_method("get_camera_mode")) else "SCULPT"
	match cm:
		"GAMEPLAY": return "39°"
		"TOPDOWN": return "85°"
		_: return "58°"

func _update_score_btn(b_sc: Button) -> void:
	if b_sc == null or not is_instance_valid(b_sc) or mm == null:
		return
	var sc_d: Dictionary = mm.map_score
	if sc_d.is_empty():
		b_sc.visible = false
		return
	b_sc.visible = true
	var gc: Color = sc_d.get("grade_color", Color("#fde047"))
	var dirty_sfx: String = "…" if bool(mm.get("score_dirty")) else ""
	var stars_sfx: String = _format_doc_clear_stars(mm.doc)
	var sim_sfx: String = " ✓" if bool(sc_d.get("sim_verified", false)) else ""
	b_sc.text = "★ %s · %d/100%s%s%s" % [str(sc_d.get("grade", "?")), int(sc_d.get("total", 0)), sim_sfx, dirty_sfx, stars_sfx]
	_apply_btn_style(b_sc, gc, Color(gc.r * 0.22, gc.g * 0.22, gc.b * 0.22, 0.96), Color("#ffffff"), true)

func refresh_score_badge() -> void:
	if mm == null:
		return
	if bool(mm.is_editing):
		if _score_btn != null and is_instance_valid(_score_btn):
			_update_score_btn(_score_btn)
		elif top_bar_hb != null and is_instance_valid(top_bar_hb) and not (mm.map_score as Dictionary).is_empty():
			_rebuild_top_bar()
	refresh_status()

func set_tab(tab_id: String) -> void:
	active_tab = tab_id
	if m != null and m.sfx != null:
		m.sfx.play("ui_click", -14.0)
	_rebuild_tab_body()
	_style_tab_buttons()

func refresh_all() -> void:
	if m == null or not bool(m.is_map_maker_mode):
		set_visible_all(false)
		return
	if root_ctrl == null or not is_instance_valid(root_ctrl) or mm == null:
		return
	if top_bar != null and is_instance_valid(top_bar):
		top_bar.visible = root_ctrl.visible
	var editing: bool = bool(mm.is_editing)
	if drawer_panel != null and is_instance_valid(drawer_panel):
		drawer_panel.visible = editing and drawer_open
	if collapsed_btn != null and is_instance_valid(collapsed_btn):
		collapsed_btn.visible = editing and (not drawer_open)
	if status_bar != null and is_instance_valid(status_bar):
		status_bar.visible = editing
	_rebuild_top_bar()
	if editing:
		if not _is_tab_line_edit_focused():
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
		link_hint = "  ·  [LINK: %s — LMB Target / RMB Cancel]" % mm.pending_link_mode
	var t_mode: String = str(mm.get("tool_mode"))
	var mode_tag: String = (" [%s]" % t_mode) if (t_mode != "" and t_mode != "BRUSH") else ""
	var dirty_tag: String = " · scoring…" if bool(mm.get("score_dirty")) else ""
	status_lbl.text = "BRUSH: %s%s (%dx%d) · DIR %s · DIFF %s · [V] Cam · [Spc] Time · [R] Rot · [P] Play%s%s" % [
		str(mm.active_brush_id),
		mode_tag,
		int(mm.brush_size), int(mm.brush_size),
		mm._dir_name(mm.brush_dir),
		str(d_cfg["name"]).to_upper(),
		dirty_tag,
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
	var play_only: bool = (not editing) and bool(mm.get("play_only"))
	var vp_w: float = _get_viewport_width()
	var want_compact: bool = (not editing) and (not play_only) and (not _top_bar_collapsed) and (vp_w < 1480.0)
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
	top_bar.visible = false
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
			_top_bar_style.content_margin_left = 10
			_top_bar_style.content_margin_right = 10
			_top_bar_style.content_margin_top = 6
			_top_bar_style.content_margin_bottom = 6
		var edit_w: float = minf(1060.0, maxf(640.0, vp_w - 24.0))
		top_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
		top_bar.offset_left = -roundf(edit_w * 0.5)
		top_bar.offset_right = roundf(edit_w * 0.5)
		top_bar.offset_top = 8.0
		top_bar.offset_bottom = 52.0
		top_bar.size = Vector2(edit_w, 44.0)
		return

	# Playtest Mode: guarantee zero overlap with Top-Left Vitality Plate (14..496) & Top-Right Utility Bar (vp_w-274..vp_w-14)!
	var clear_left: float = 504.0
	var clear_right: float = maxf(clear_left + 128.0, vp_w - 282.0)
	if bool(mm.get("play_only")):
		if _top_bar_style != null:
			_top_bar_style.content_margin_left = 8
			_top_bar_style.content_margin_right = 8
			_top_bar_style.content_margin_top = 4
			_top_bar_style.content_margin_bottom = 4
		var gap_po: float = clear_right - clear_left
		var bar_po: float = minf(340.0, maxf(240.0, gap_po - 16.0))
		var cx_po: float = (clear_left + clear_right) * 0.5
		top_bar.set_anchors_preset(Control.PRESET_TOP_LEFT)
		top_bar.offset_left = roundf(cx_po - bar_po * 0.5)
		top_bar.offset_right = roundf(cx_po + bar_po * 0.5)
		top_bar.offset_top = 10.0
		top_bar.offset_bottom = 44.0
		top_bar.size = Vector2(top_bar.offset_right - top_bar.offset_left, 34.0)
		_sync_boss_bar_layout(vp_w)
		return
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
	_sync_boss_bar_layout(vp_w)

func _sync_boss_bar_layout(vp_w: float = -1.0) -> void:
	if m == null:
		return
	var ui_ref: Variant = m.get("ui")
	if ui_ref != null and ui_ref.has_method("layout_boss_bar"):
		ui_ref.call("layout_boss_bar", vp_w)

func _rebuild_top_bar() -> void:
	if top_bar_hb == null or not is_instance_valid(top_bar_hb) or mm == null:
		return
	_score_btn = null
	_cam_btn = null
	_timeline_btn = null
	for ch in top_bar_hb.get_children():
		top_bar_hb.remove_child(ch)
		ch.queue_free()
	if top_bar_hb2 != null and is_instance_valid(top_bar_hb2):
		for ch2 in top_bar_hb2.get_children():
			top_bar_hb2.remove_child(ch2)
			ch2.queue_free()
		top_bar_hb2.visible = false

	var editing: bool = bool(mm.is_editing)
	var play_only: bool = (not editing) and bool(mm.get("play_only"))
	var vp_w: float = _get_viewport_width()
	var compact_play: bool = (not editing) and (not play_only) and (not _top_bar_collapsed) and (vp_w < 1480.0)
	_last_top_bar_compact = compact_play

	# Play-Only Custom Map strip (launched from Custom Maps Browser): Retry | Edit in Studio | Title
	if play_only:
		top_bar_hb.add_theme_constant_override("separation", 6)
		var b_retry := Button.new()
		b_retry.text = "↺ Retry"
		b_retry.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_retry, Color("#38bdf8"), Color(0.05, 0.12, 0.20, 0.95), Color("#bae6fd"), true)
		b_retry.tooltip_text = "Restart this map from the beginning"
		b_retry.pressed.connect(func(): mm.reset_playtest())
		top_bar_hb.add_child(b_retry)

		var b_studio := Button.new()
		b_studio.text = "Edit in Studio"
		b_studio.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_studio, Color("#c89b44"), Color(0.18, 0.11, 0.04, 0.96), Color("#fef08a"), true)
		b_studio.pressed.connect(func(): mm.exit_play_only_to_studio())
		top_bar_hb.add_child(b_studio)

		var b_title := Button.new()
		b_title.text = "Title"
		b_title.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_title, Color("#64748b"), Color(0.08, 0.09, 0.14, 0.95), Color("#e2e8f0"), true)
		b_title.pressed.connect(func(): mm.return_to_title_screen())
		top_bar_hb.add_child(b_title)
		_layout_top_bar(vp_w)
		return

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
	var btn_font_sz: int = 10
	top_bar_hb.add_theme_constant_override("separation", 4 if use_compact_btns else 5)
	if top_bar_hb2 != null:
		top_bar_hb2.add_theme_constant_override("separation", 4)
		top_bar_hb2.visible = compact_play

	var b_play := Button.new()
	b_play.text = "▶ PLAYTEST [P]" if editing else ("■ EDIT [P]" if use_compact_btns else "■ EDIT MAP [P]")
	b_play.add_theme_font_size_override("font_size", 11 if editing else 10)
	if editing:
		_apply_btn_style(b_play, Color("#4ade80"), Color(0.05, 0.22, 0.12, 0.96), Color("#bbf7d0"), true)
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
		_apply_btn_style(bd, dc if is_cur else Color("#475569"), Color(dc.r * 0.28, dc.g * 0.28, dc.b * 0.28, 0.96) if is_cur else Color(0.06, 0.07, 0.11, 0.92), Color("#ffffff") if is_cur else Color("#94a3b8"), true)
		bd.pressed.connect(func(): mm.set_difficulty(dl))
		top_bar_hb.add_child(bd)

	# Quick Hero Switcher (Iterate Hero Abilities <-> Map Obstacles in 1 Click!)
	var all_h: Array = DataDB.all_heroes
	var cur_h_name: String = str(m.hero_data.get("heroName", "Hero")) if m != null else "Hero"
	var b_hero := Button.new()
	b_hero.text = "Hero: %s ▸" % cur_h_name
	b_hero.add_theme_font_size_override("font_size", btn_font_sz)
	_apply_btn_style(b_hero, Color("#38bdf8"), Color(0.04, 0.12, 0.20, 0.95), Color("#bae6fd"), true)
	b_hero.pressed.connect(func():
		if not all_h.is_empty():
			var next_hi: int = (int(m.selected_hero_idx) + 1) % all_h.size()
			mm.switch_hero(next_hi)
	)
	var row2_target: HBoxContainer = top_bar_hb2 if (compact_play and top_bar_hb2 != null) else top_bar_hb

	if editing:
		top_bar_hb.add_child(b_hero)

		_cam_btn = Button.new()
		_cam_btn.text = "Cam [V]: %s" % _cam_mode_short_label()
		_cam_btn.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(_cam_btn, Color("#38bdf8"), Color(0.05, 0.13, 0.20, 0.95), Color("#e0f2fe"), true)
		_cam_btn.tooltip_text = "Cycle Camera Pitch: 58° Sculpt / 39° Gameplay / 85° Top-Down [V]"
		_cam_btn.pressed.connect(func():
			mm.cycle_camera_mode()
			if _cam_btn != null and is_instance_valid(_cam_btn):
				_cam_btn.text = "Cam [V]: %s" % _cam_mode_short_label()
		)
		top_bar_hb.add_child(_cam_btn)

		var tl_on: bool = bool(mm.get("timeline_playing"))
		_timeline_btn = Button.new()
		_timeline_btn.text = "⏸ [Spc]" if tl_on else "⏱ [Spc]"
		_timeline_btn.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(_timeline_btn, Color("#4ade80") if tl_on else Color("#a78bfa"), Color(0.06, 0.20, 0.11, 0.95) if tl_on else Color(0.11, 0.08, 0.20, 0.95), Color("#bbf7d0") if tl_on else Color("#ddd6fe"), true)
		_timeline_btn.tooltip_text = "Play/Pause Live Obstacle Timing Scrubber [Space]"
		_timeline_btn.pressed.connect(func():
			mm.toggle_timeline()
			if _timeline_btn != null and is_instance_valid(_timeline_btn):
				var now_on: bool = bool(mm.get("timeline_playing"))
				_timeline_btn.text = "⏸ [Spc]" if now_on else "⏱ [Spc]"
				_apply_btn_style(_timeline_btn, Color("#4ade80") if now_on else Color("#a78bfa"), Color(0.06, 0.20, 0.11, 0.95) if now_on else Color(0.11, 0.08, 0.20, 0.95), Color("#bbf7d0") if now_on else Color("#ddd6fe"), true)
		)
		top_bar_hb.add_child(_timeline_btn)

		var b_undo := Button.new()
		b_undo.text = "↶ Undo"
		b_undo.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_undo, Color("#64748b"), Color(0.08, 0.09, 0.14, 0.94), Color("#e2e8f0"), true)
		b_undo.pressed.connect(func(): mm.undo())
		top_bar_hb.add_child(b_undo)

		var b_redo := Button.new()
		b_redo.text = "↷ Redo"
		b_redo.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_redo, Color("#64748b"), Color(0.08, 0.09, 0.14, 0.94), Color("#e2e8f0"), true)
		b_redo.pressed.connect(func(): mm.redo())
		top_bar_hb.add_child(b_redo)

		var b_save := Button.new()
		b_save.text = "💾 Save"
		b_save.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_save, Color("#c89b44"), Color(0.18, 0.12, 0.04, 0.96), Color("#fef08a"), true)
		b_save.pressed.connect(func():
			var t_val: String = _title_edit.text if (_title_edit != null and is_instance_valid(_title_edit)) else ""
			var s_val: String = _slug_edit.text if (_slug_edit != null and is_instance_valid(_slug_edit)) else ""
			var p_val: String = _purpose_edit.text if (_purpose_edit != null and is_instance_valid(_purpose_edit)) else ""
			mm.save_current_map(t_val, s_val, p_val, "auto")
		)
		top_bar_hb.add_child(b_save)

		var sc_d: Dictionary = mm.map_score
		if not sc_d.is_empty():
			var b_sc := Button.new()
			b_sc.add_theme_font_size_override("font_size", 10)
			_update_score_btn(b_sc)
			b_sc.pressed.connect(func():
				drawer_open = true
				set_tab("MAP")
				refresh_all()
			)
			top_bar_hb.add_child(b_sc)
			_score_btn = b_sc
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
	status_bar.visible = false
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
	drawer_panel.visible = false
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

	# 2 rows of 4 crisp tabs (same 342 px drawer width, compact font size 10)
	var tab_defs: Array = [
		[{"id": "TERRAIN", "lbl": "Terrain"}, {"id": "OBSTACLES", "lbl": "Obstacles"}, {"id": "PROPS", "lbl": "Props/FX"}, {"id": "FOES", "lbl": "Foes"}],
		[{"id": "STAMPS", "lbl": "Stamps"}, {"id": "LENSES", "lbl": "Lenses"}, {"id": "MAP", "lbl": "Map/Check"}, {"id": "FILES", "lbl": "Files"}],
	]
	for row_d in tab_defs:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 3)
		for td in row_d:
			var tb := Button.new()
			tb.text = str(td["lbl"])
			tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tb.clip_text = true
			tb.add_theme_font_size_override("font_size", 10)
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
		_apply_btn_style(tb, Color("#f59e0b") if act else Color("#475569"), Color(0.22, 0.13, 0.04, 0.96) if act else Color(0.06, 0.07, 0.11, 0.94), Color("#fef08a") if act else Color("#cbd5e1"), true)

func _style_line_edit(le: LineEdit, font_sz: int = 10) -> void:
	le.add_theme_font_size_override("font_size", font_sz)
	le.add_theme_color_override("font_color", Color("#e2e8f0"))
	le.add_theme_color_override("font_placeholder_color", Color("#64748b"))
	var n_sb := StyleBoxFlat.new()
	n_sb.bg_color = Color(0.03, 0.036, 0.06, 0.96)
	n_sb.border_color = Color("#475569")
	n_sb.set_border_width_all(1)
	n_sb.set_corner_radius_all(3)
	n_sb.content_margin_left = 6
	n_sb.content_margin_right = 6
	n_sb.content_margin_top = 3
	n_sb.content_margin_bottom = 3
	var f_sb: StyleBoxFlat = n_sb.duplicate() as StyleBoxFlat
	f_sb.border_color = Color("#f59e0b")
	le.add_theme_stylebox_override("normal", n_sb)
	le.add_theme_stylebox_override("focus", f_sb)
	if m != null and m.fantasy_font != null:
		le.add_theme_font_override("font", m.fantasy_font)

func _make_inspector_box(title_txt: String, border_col: Color) -> VBoxContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(border_col.r * 0.10, border_col.g * 0.10, border_col.b * 0.12, 0.95)
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	pc.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	pc.add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 4)
	var lbl := _make_section_label(title_txt, border_col.lightened(0.18))
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 10)
	hdr.add_child(lbl)
	var bx := Button.new()
	bx.text = "×"
	bx.custom_minimum_size = Vector2(22, 0)
	bx.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(bx, Color("#64748b"), Color(0.08, 0.09, 0.14, 0.95), Color("#cbd5e1"), true)
	bx.tooltip_text = "Clear selection"
	bx.pressed.connect(func():
		_release_tab_focus()
		mm.clear_selection()
	)
	hdr.add_child(bx)
	vb.add_child(hdr)
	tab_body.add_child(pc)
	return vb

var _rebuilding_tabs: bool = false

# ------------------------------------------------------------------------------
# Tab Bodies
# ------------------------------------------------------------------------------

func _rebuild_tab_body() -> void:
	if tab_body == null or not is_instance_valid(tab_body) or mm == null:
		return
	_rebuilding_tabs = true
	_title_edit = null
	_slug_edit = null
	_purpose_edit = null
	_guard_name_edit = null
	_stamp_name_edit = null
	_share_code_edit = null
	_png_path_edit = null
	_draft_seed_edit = null
	_challenge_title_edit = null
	_challenge_desc_edit = null
	_timeline_slider = null
	_timeline_val_lbl = null
	for ch in tab_body.get_children():
		tab_body.remove_child(ch)
		ch.queue_free()

	match active_tab:
		"TERRAIN": _build_tab_terrain()
		"OBSTACLES": _build_tab_obstacles()
		"PROPS": _build_tab_props()
		"FOES": _build_tab_foes()
		"STAMPS": _build_tab_stamps()
		"LENSES": _build_tab_lenses()
		"MAP": _build_tab_map()
		"FILES": _build_tab_files()
	_rebuilding_tabs = false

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
			_release_tab_focus()
			mm.brush_min_diff = lo
			mm.brush_max_diff = hi
			if mm.selected_obs_id != "":
				mm.update_selected_obstacle_params()
			elif str(mm.get("selected_entity_kind")) == "MONSTER":
				mm.mutate_selected_monster("min_diff", lo)
				mm.mutate_selected_monster("max_diff", hi)
			else:
				_rebuild_tab_body()
		)
		hb.add_child(b)
	tab_body.add_child(hb)

func _add_brush_grid(tools: Array) -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	for td_raw in tools:
		if not (td_raw is Dictionary):
			continue
		var td: Dictionary = td_raw as Dictionary
		var bid: String = str(td["id"])
		var col: Color = td.get("col", Color("#94a3b8"))
		var is_cur: bool = (str(mm.active_brush_id) == bid)
		var disp: Dictionary = mm.get_tool_display(td) if mm.has_method("get_tool_display") else {}
		var lbl_s: String = str(disp.get("label", td.get("label", bid)))
		var hint_s: String = str(disp.get("hint", td.get("hint", "")))
		var warn_s: String = str(disp.get("warn_tag", ""))
		var b := Button.new()
		b.text = lbl_s
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 10 if lbl_s.length() > 16 else 11)
		if warn_s != "":
			b.tooltip_text = "%s\n%s" % [warn_s, hint_s] if hint_s != "" else warn_s
		elif hint_s != "":
			b.tooltip_text = hint_s
		var border_col: Color = Color("#fef08a") if is_cur else (col.lightened(0.32) if col.get_luminance() < 0.14 else col.darkened(0.18))
		var txt_col: Color = Color("#ffffff") if is_cur else col.lightened(0.32)
		if not is_cur and txt_col.get_luminance() < 0.45:
			txt_col = col.lightened(0.68)
		_apply_btn_style(b, border_col, Color(col.r * 0.30, col.g * 0.30, col.b * 0.30, 0.96) if is_cur else Color(0.06, 0.07, 0.11, 0.94), txt_col)
		b.pressed.connect(func():
			_release_tab_focus()
			mm.select_brush(bid)
		)
		grid.add_child(b)
	tab_body.add_child(grid)

func _build_tab_terrain() -> void:
	# Shape-mode row: Brush | Line | Rect | Fill | Pick | Box
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 3)
	var cur_mode: String = str(mm.get("tool_mode"))
	if cur_mode == "":
		cur_mode = "BRUSH"
	var mode_defs: Array = [
		{"id": "BRUSH", "lbl": "Brush", "tip": "Freehand terrain brush"},
		{"id": "LINE", "lbl": "Line", "tip": "Line stroke (or Shift-drag)"},
		{"id": "RECT", "lbl": "Rect", "tip": "Filled rectangle stroke"},
		{"id": "FILL", "lbl": "Fill", "tip": "Flood fill [F]"},
		{"id": "PICK", "lbl": "Pick", "tip": "Eyedropper [I] / Alt+LMB or Inspect"},
		{"id": "MARQUEE", "lbl": "Box", "tip": "Marquee box select (Copy with Ctrl+C)"},
	]
	for md in mode_defs:
		var mid: String = str(md["id"])
		var is_m: bool = (cur_mode == mid) or (mid == "PICK" and str(mm.active_brush_id) == "O_SELECT" and cur_mode == "BRUSH")
		var bm := Button.new()
		bm.text = str(md["lbl"])
		bm.tooltip_text = str(md["tip"])
		bm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bm.clip_text = true
		bm.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(bm, Color("#f59e0b") if is_m else Color("#475569"), Color(0.22, 0.13, 0.04, 0.96) if is_m else Color(0.06, 0.07, 0.11, 0.94), Color("#fef08a") if is_m else Color("#cbd5e1"), true)
		bm.pressed.connect(func():
			_release_tab_focus()
			if mid == "PICK":
				mm.set_tool_mode("PICK")
				if str(mm.get("tool_mode")) != "PICK":
					mm.select_brush("O_SELECT")
					mm.set_toast("Eyedropper: hover a tile & press [I] or Alt+LMB (LMB inspects).", 2.6)
			else:
				mm.set_tool_mode(mid)
		)
		mode_row.add_child(bm)
	tab_body.add_child(mode_row)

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

	var lock_e_raw: Variant = mm.get("drag_lock_elev")
	var lock_e: int = int(lock_e_raw) if lock_e_raw != null else -1
	var pl_lbl := Label.new()
	pl_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pl_lbl.add_theme_font_size_override("font_size", 9)
	if lock_e >= 0:
		pl_lbl.text = "Plane-Lock: LOCKED z=%d while dragging · Shift-drag = Line · [I] = Pick" % lock_e
		pl_lbl.add_theme_color_override("font_color", Color("#7dd3fc"))
	else:
		pl_lbl.text = "Plane-Lock: drag auto-locks elevation tier · Shift-drag = Line · [F] = Fill · [I]/Alt+LMB = Pick"
		pl_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
	tab_body.add_child(pl_lbl)

	tab_body.add_child(_make_section_label("ARCHITECTURE & ELEVATION", Color("#c89b44")))
	_add_brush_grid(mm.TERRAIN_TOOLS)
	_add_diff_tag_selector()

func _add_stepper_row(lbl_txt: String, val_txt: String, on_minus: Callable, on_plus: Callable, parent: Control = null) -> void:
	var host: Control = parent if parent != null else tab_body
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	var l := Label.new()
	l.text = lbl_txt
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 10 if parent != null else 11)
	l.add_theme_color_override("font_color", Color("#cbd5e1"))
	hb.add_child(l)
	var bm := Button.new()
	bm.text = "-"
	bm.custom_minimum_size = Vector2(26, 0)
	_apply_btn_style(bm, Color("#475569"), Color(0.08, 0.09, 0.14, 0.95), Color("#e2e8f0"), parent != null)
	bm.pressed.connect(func():
		_release_tab_focus()
		on_minus.call()
	)
	hb.add_child(bm)
	var lv := Label.new()
	lv.text = val_txt
	lv.custom_minimum_size = Vector2(50, 0)
	lv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_theme_font_size_override("font_size", 10 if parent != null else 11)
	lv.add_theme_color_override("font_color", Color("#fef08a"))
	hb.add_child(lv)
	var bp := Button.new()
	bp.text = "+"
	bp.custom_minimum_size = Vector2(26, 0)
	_apply_btn_style(bp, Color("#475569"), Color(0.08, 0.09, 0.14, 0.95), Color("#e2e8f0"), parent != null)
	bp.pressed.connect(func():
		_release_tab_focus()
		on_plus.call()
	)
	hb.add_child(bp)
	host.add_child(hb)

func _build_tab_obstacles() -> void:
	tab_body.add_child(_make_section_label("CLOCKWORK FOUNDRY OBSTACLES", Color("#fb923c")))
	_add_brush_grid(mm.OBSTACLE_TOOLS)

	var cur_bd_o: int = int(mm.doc.get("biome_depth", 1))
	var chap_o: int = Schema.get_chapter_for_depth(cur_bd_o)
	if str(mm.active_brush_id) == "O_CALTROPS" and chap_o >= 5:
		var warn_pc := PanelContainer.new()
		var warn_sb := StyleBoxFlat.new()
		warn_sb.bg_color = Color(0.28, 0.05, 0.09, 0.96)
		warn_sb.border_color = Color("#f43f5e")
		warn_sb.set_border_width_all(1)
		warn_sb.set_corner_radius_all(3)
		warn_sb.content_margin_left = 6
		warn_sb.content_margin_right = 6
		warn_sb.content_margin_top = 4
		warn_sb.content_margin_bottom = 4
		warn_pc.add_theme_stylebox_override("panel", warn_sb)
		var warn_l := Label.new()
		warn_l.text = "⚠ OUT-OF-STRATUM IN CH.V-VI — use steam Floor Grates instead to avoid theme clash penalty."
		warn_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warn_l.add_theme_font_size_override("font_size", 10)
		warn_l.add_theme_color_override("font_color", Color("#fecdd3"))
		warn_pc.add_child(warn_l)
		tab_body.add_child(warn_pc)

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

	# Compact Context Inspector for selected OBSTACLE / DOOR / TRAP
	_build_inspector_obstacle_door_trap()

	tab_body.add_child(_make_section_label("TIMING & LANE PARAMETERS", Color("#c89b44")))
	var b_rot := Button.new()
	b_rot.text = "Direction [R]: %s" % mm._dir_name(mm.brush_dir)
	b_rot.add_theme_font_size_override("font_size", 11)
	_apply_btn_style(b_rot, Color("#f59e0b"), Color(0.18, 0.11, 0.04, 0.96), Color("#fef08a"))
	b_rot.pressed.connect(func(): mm.rotate_brush_dir())
	tab_body.add_child(b_rot)

	_add_stepper_row("Lane Length (tiles)", str(int(mm.obs_length)),
		func(): mm.obs_length = maxi(1, int(mm.obs_length) - 1); mm.update_selected_obstacle_params(); _rebuild_tab_body(),
		func(): mm.obs_length = mini(14, int(mm.obs_length) + 1); mm.update_selected_obstacle_params(); _rebuild_tab_body())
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

	var b_wave := Button.new()
	b_wave.text = "〰 Snap 3-Beat Wave"
	b_wave.tooltip_text = "Unifies cycle period and staggers phase (0 / P/3 / 2P/3) across nearby matching periodic obstacles."
	b_wave.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_wave, Color("#2dd4bf"), Color(0.04, 0.16, 0.15, 0.95), Color("#99f6e4"))
	b_wave.pressed.connect(func(): mm.snap_selected_wave())
	tab_body.add_child(b_wave)

	if mm.selected_obs_id != "":
		var b_un := Button.new()
		b_un.text = "Unlink Floor Switch (Use Timer)"
		b_un.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_un, Color("#c084fc"), Color(0.14, 0.08, 0.20, 0.95), Color("#e9d5ff"))
		b_un.pressed.connect(func(): mm.clear_selected_obstacle_switch())
		tab_body.add_child(b_un)

	_add_diff_tag_selector()

func _build_inspector_obstacle_door_trap() -> void:
	var sk: String = str(mm.get("selected_entity_kind"))
	if sk != "OBSTACLE" and sk != "DOOR" and sk != "TRAP":
		return
	var ent: Dictionary = mm.get_selected_entity()
	if ent.is_empty():
		return
	if sk == "OBSTACLE":
		var vb := _make_inspector_box("INSPECT OBSTACLE: %s" % str(ent.get("kind", "OBS")), Color("#fb923c"))
		var so: bool = bool(ent.get("start_open", false))
		var b_so := Button.new()
		b_so.text = "Start Open: %s" % ("YES" if so else "NO")
		b_so.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_so, Color("#4ade80") if so else Color("#64748b"), Color(0.06, 0.18, 0.10, 0.95) if so else Color(0.08, 0.09, 0.14, 0.95), Color("#bbf7d0") if so else Color("#cbd5e1"), true)
		b_so.pressed.connect(func(): mm.mutate_selected_obstacle_flag("start_open", not so))
		vb.add_child(b_so)
	elif sk == "DOOR":
		var vb := _make_inspector_box("INSPECT DOOR", Color("#f59e0b"))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var mat: String = str(ent.get("material", "WOOD")).to_upper()
		var next_mat: String = "IRON" if mat == "WOOD" else "WOOD"
		var b_mat := Button.new()
		b_mat.text = "WOOD↔IRON: %s" % mat
		b_mat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_mat.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_mat, Color("#94a3b8") if mat == "IRON" else Color("#d97706"), Color(0.10, 0.11, 0.15, 0.95) if mat == "IRON" else Color(0.20, 0.12, 0.04, 0.95), Color("#e2e8f0") if mat == "IRON" else Color("#fde68a"), true)
		b_mat.pressed.connect(func(): mm.mutate_selected_door("material", next_mat))
		row.add_child(b_mat)

		var is_bar: bool = bool(ent.get("barred", false))
		var b_bar := Button.new()
		b_bar.text = "Barred: %s" % ("ON" if is_bar else "OFF")
		b_bar.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_bar, Color("#f43f5e") if is_bar else Color("#475569"), Color(0.24, 0.06, 0.10, 0.95) if is_bar else Color(0.07, 0.08, 0.12, 0.95), Color("#fecdd3") if is_bar else Color("#cbd5e1"), true)
		b_bar.pressed.connect(func(): mm.mutate_selected_door("barred", not is_bar))
		row.add_child(b_bar)

		var is_op: bool = bool(ent.get("open", false))
		var b_op := Button.new()
		b_op.text = "Open: %s" % ("ON" if is_op else "OFF")
		b_op.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_op, Color("#4ade80") if is_op else Color("#475569"), Color(0.06, 0.18, 0.10, 0.95) if is_op else Color(0.07, 0.08, 0.12, 0.95), Color("#bbf7d0") if is_op else Color("#cbd5e1"), true)
		b_op.pressed.connect(func(): mm.mutate_selected_door("open", not is_op))
		row.add_child(b_op)
		vb.add_child(row)
	elif sk == "TRAP":
		var tk: String = str(ent.get("kind", "TRAP"))
		var vb := _make_inspector_box("INSPECT TRAP: %s" % tk, Color("#f97316"))
		if tk == "PRESSURE_PLATE" or ent.has("jet_kind"):
			var jk: String = str(ent.get("jet_kind", "WALL_FLAME_JET"))
			var is_flame: bool = (jk.find("GALE") < 0)
			var b_jet := Button.new()
			b_jet.text = "Plate Jet: %s  (FLAME↔GALE)" % ("FLAME" if is_flame else "GALE")
			b_jet.add_theme_font_size_override("font_size", 10)
			_apply_btn_style(b_jet, Color("#fb923c") if is_flame else Color("#38bdf8"), Color(0.22, 0.10, 0.03, 0.95) if is_flame else Color(0.05, 0.14, 0.22, 0.95), Color("#fed7aa") if is_flame else Color("#bae6fd"), true)
			b_jet.pressed.connect(func(): mm.mutate_selected_trap_jet_kind())
			vb.add_child(b_jet)
		else:
			var tl := Label.new()
			tl.text = "Tile: %s" % str(ent.get("pos", mm.get("selected_tile")))
			tl.add_theme_font_size_override("font_size", 10)
			tl.add_theme_color_override("font_color", Color("#cbd5e1"))
			vb.add_child(tl)

func _build_tab_props() -> void:
	tab_body.add_child(_make_section_label("INTERACTIVE PROPS & ELEMENTS", Color("#38bdf8")))
	_add_brush_grid(mm.PROP_TOOLS)

	# Clerestory Light Tint Swatches
	tab_body.add_child(_make_section_label("CLERESTORY LIGHT TINT", Color("#fef08a")))
	var tint_row := HBoxContainer.new()
	tint_row.add_theme_constant_override("separation", 4)
	var cur_tint: String = str(mm.get("clerestory_tint")).to_upper()
	var tints_arr: Array = mm.CLERESTORY_TINTS
	for td_raw in tints_arr:
		var td: Dictionary = td_raw as Dictionary
		var tid: String = str(td.get("id", "COOL"))
		var tc_raw: Color = td.get("color", Color("#b8dcff"))
		var tc := Color(tc_raw.r, tc_raw.g, tc_raw.b, 1.0)
		var full_lbl: String = str(td.get("label", tid))
		var short_lbl: String = full_lbl.split(" ")[0]
		var is_t: bool = (cur_tint == tid.to_upper())
		var bt := Button.new()
		bt.text = "● %s" % short_lbl
		bt.tooltip_text = full_lbl
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bt.clip_text = true
		bt.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(bt, Color("#fef08a") if is_t else tc, Color(tc.r * 0.28, tc.g * 0.28, tc.b * 0.28, 0.96) if is_t else Color(tc.r * 0.14, tc.g * 0.14, tc.b * 0.14, 0.94), tc.lightened(0.35), true)
		bt.pressed.connect(func(): mm.set_clerestory_tint(tid))
		tint_row.add_child(bt)
	tab_body.add_child(tint_row)

	# Context Inspector for selected PROP / SCENIC
	_build_inspector_prop_scenic()

	tab_body.add_child(_make_section_label("DECOR, SCARS, FLUME & WING ZONE", Color("#2dd4bf")))
	_add_brush_grid(mm.DECOR_TOOLS)

	tab_body.add_child(_make_section_label("FOUNDRY & CATHEDRAL LANDMARKS", Color("#fbbf24")))
	_add_brush_grid(mm.SCENIC_TOOLS)
	_add_diff_tag_selector()

func _build_inspector_prop_scenic() -> void:
	var sk: String = str(mm.get("selected_entity_kind"))
	if sk != "PROP" and sk != "SCENIC":
		return
	var ent: Dictionary = mm.get_selected_entity()
	if ent.is_empty():
		return
	if sk == "PROP":
		var pk: String = str(ent.get("prop_kind", ent.get("kind", "PROP")))
		var vb := _make_inspector_box("INSPECT PROP: %s" % pk, Color("#38bdf8"))
		if pk == "PRISM":
			var ori: String = str(ent.get("orientation", "NE"))
			var bp := Button.new()
			bp.text = "↻ Rotate Prism [R]: %s  (NE/SE/SW/NW)" % ori
			bp.add_theme_font_size_override("font_size", 10)
			_apply_btn_style(bp, Color("#38bdf8"), Color(0.05, 0.15, 0.24, 0.96), Color("#e0f2fe"), true)
			bp.pressed.connect(func(): mm.mutate_selected_prop_prism_rotate())
			vb.add_child(bp)
		else:
			var pl := Label.new()
			pl.text = "Tile: %s" % str(ent.get("pos", mm.get("selected_tile")))
			pl.add_theme_font_size_override("font_size", 10)
			pl.add_theme_color_override("font_color", Color("#cbd5e1"))
			vb.add_child(pl)
	elif sk == "SCENIC":
		var kind_s: String = str(ent.get("kind", "SCENIC"))
		var vb := _make_inspector_box("INSPECT SCENIC: %s" % kind_s, Color("#fbbf24"))
		var sc_v: float = float(ent.get("scale", 1.0))
		_add_stepper_row("Scale", "%.2f" % sc_v,
			func(): mm.mutate_selected_scenic("scale", snappedf(clampf(sc_v - 0.1, 0.4, 2.5), 0.05)),
			func(): mm.mutate_selected_scenic("scale", snappedf(clampf(sc_v + 0.1, 0.4, 2.5), 0.05)),
			vb)
		var len_v: int = int(ent.get("length", 1))
		_add_stepper_row("Length", str(len_v),
			func(): mm.mutate_selected_scenic("length", clampi(len_v - 1, 1, 12)),
			func(): mm.mutate_selected_scenic("length", clampi(len_v + 1, 1, 12)),
			vb)
		var ax_s: String = str(ent.get("axis", "Z")).to_upper()
		var next_ax: String = "Z" if ax_s == "X" else "X"
		var b_ax := Button.new()
		b_ax.text = "Axis: %s  (Swap X↔Z)" % ax_s
		b_ax.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_ax, Color("#fbbf24"), Color(0.18, 0.12, 0.04, 0.95), Color("#fef08a"), true)
		b_ax.pressed.connect(func(): mm.mutate_selected_scenic("axis", next_ax))
		vb.add_child(b_ax)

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
	_build_inspector_monster()
	_add_diff_tag_selector()

	var tip := Label.new()
	tip.text = "Tip: Pick 'Edit Patrol Path', LMB click a Guard to select them, then LMB click tiles to draw their loop (RMB pops last waypoint)."
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.add_theme_font_size_override("font_size", 10)
	tip.add_theme_color_override("font_color", Color("#94a3b8"))
	tab_body.add_child(tip)

func _build_inspector_monster() -> void:
	if str(mm.get("selected_entity_kind")) != "MONSTER":
		return
	var ent: Dictionary = mm.get_selected_entity()
	if ent.is_empty():
		return
	var arch_s: String = str(ent.get("archetype", "GUARD"))
	var vb := _make_inspector_box("GUARD INSPECTOR: %s" % arch_s, Color("#f87171"))

	var orig_nm: String = str(ent.get("name", ""))
	var nm_row := HBoxContainer.new()
	nm_row.add_theme_constant_override("separation", 4)
	_guard_name_edit = LineEdit.new()
	_guard_name_edit.placeholder_text = "Guard Name"
	_guard_name_edit.text = orig_nm
	_guard_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_line_edit(_guard_name_edit, 10)
	_guard_name_edit.text_submitted.connect(func(nt: String):
		var clean: String = nt.strip_edges()
		if _guard_name_edit != null and is_instance_valid(_guard_name_edit):
			_guard_name_edit.release_focus()
		if clean != orig_nm:
			mm.mutate_selected_monster("name", clean)
	)
	_guard_name_edit.focus_exited.connect(func():
		if _rebuilding_tabs or _guard_name_edit == null or not is_instance_valid(_guard_name_edit):
			return
		var clean: String = _guard_name_edit.text.strip_edges()
		if clean != orig_nm:
			mm.mutate_selected_monster("name", clean)
	)
	nm_row.add_child(_guard_name_edit)
	vb.add_child(nm_row)

	var hp_v: int = int(ent.get("hp", 12))
	var atk_v: int = int(ent.get("atk", 4))
	var arm_v: int = int(ent.get("armor", 1))
	_add_stepper_row("HP", str(hp_v),
		func(): mm.mutate_selected_monster("hp", maxi(1, hp_v - 1)),
		func(): mm.mutate_selected_monster("hp", mini(250, hp_v + 1)),
		vb)
	_add_stepper_row("ATK", str(atk_v),
		func(): mm.mutate_selected_monster("atk", maxi(1, atk_v - 1)),
		func(): mm.mutate_selected_monster("atk", mini(50, atk_v + 1)),
		vb)
	_add_stepper_row("Armor", str(arm_v),
		func(): mm.mutate_selected_monster("armor", maxi(0, arm_v - 1)),
		func(): mm.mutate_selected_monster("armor", mini(20, arm_v + 1)),
		vb)

	var toggle_row := HBoxContainer.new()
	toggle_row.add_theme_constant_override("separation", 4)
	var ce_v: String = str(ent.get("caster_elem", "")).to_upper()
	var next_ce: String = "LIGHTNING" if ce_v == "FIRE" else "FIRE"
	var b_ce := Button.new()
	b_ce.text = "Elem: %s" % (ce_v if ce_v != "" else "AUTO")
	b_ce.tooltip_text = "Toggle caster_elem between FIRE and LIGHTNING"
	b_ce.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_ce.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_ce, Color("#fb923c") if ce_v == "FIRE" else Color("#38bdf8"), Color(0.22, 0.10, 0.03, 0.95) if ce_v == "FIRE" else Color(0.05, 0.14, 0.22, 0.95), Color("#fed7aa") if ce_v == "FIRE" else Color("#bae6fd"), true)
	b_ce.pressed.connect(func():
		_release_tab_focus()
		mm.mutate_selected_monster("caster_elem", next_ce)
	)
	toggle_row.add_child(b_ce)

	var is_ov: bool = bool(ent.get("is_overseer", false))
	var b_ov := Button.new()
	b_ov.text = "Overseer: %s" % ("YES" if is_ov else "NO")
	b_ov.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_ov.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_ov, Color("#fde047") if is_ov else Color("#475569"), Color(0.24, 0.16, 0.04, 0.95) if is_ov else Color(0.07, 0.08, 0.12, 0.95), Color("#fef08a") if is_ov else Color("#cbd5e1"), true)
	b_ov.pressed.connect(func():
		_release_tab_focus()
		mm.mutate_selected_monster("is_overseer", not is_ov)
	)
	toggle_row.add_child(b_ov)
	vb.add_child(toggle_row)

	var pts_n: int = (ent.get("patrol_pts", []) as Array).size()
	var b_cp := Button.new()
	b_cp.text = "Clear Patrol (%d pts)" % pts_n
	b_cp.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_cp, Color("#94a3b8"), Color(0.09, 0.10, 0.15, 0.95), Color("#e2e8f0"), true)
	b_cp.pressed.connect(func():
		_release_tab_focus()
		mm.clear_selected_monster_patrol()
	)
	vb.add_child(b_cp)

func _build_tab_stamps() -> void:
	tab_body.add_child(_make_section_label("STAMP TRANSFORM & CLIPBOARD", Color("#c89b44")))
	var rot_deg: int = (int(mm.get("stamp_rot")) % 4) * 90
	var flip_on: bool = bool(mm.get("stamp_flip_x"))
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 3)

	var b_rot := Button.new()
	b_rot.text = "Rotate [R] %d°" % rot_deg
	b_rot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_rot.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_rot, Color("#f59e0b"), Color(0.18, 0.11, 0.04, 0.95), Color("#fef08a"), true)
	b_rot.pressed.connect(func(): mm.rotate_stamp())
	act_row.add_child(b_rot)

	var b_flip := Button.new()
	b_flip.text = "Flip [X]%s" % (" ✓" if flip_on else "")
	b_flip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_flip.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_flip, Color("#38bdf8") if flip_on else Color("#475569"), Color(0.06, 0.16, 0.24, 0.95) if flip_on else Color(0.07, 0.08, 0.12, 0.95), Color("#e0f2fe") if flip_on else Color("#cbd5e1"), true)
	b_flip.pressed.connect(func(): mm.flip_stamp_x())
	act_row.add_child(b_flip)

	var b_cpy := Button.new()
	b_cpy.text = "Copy Box [Ctrl+C]"
	b_cpy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_cpy.clip_text = true
	b_cpy.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_cpy, Color("#2dd4bf"), Color(0.04, 0.16, 0.15, 0.95), Color("#99f6e4"), true)
	b_cpy.pressed.connect(func(): mm.copy_marquee_to_stamp())
	act_row.add_child(b_cpy)
	tab_body.add_child(act_row)

	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 4)
	_stamp_name_edit = LineEdit.new()
	_stamp_name_edit.placeholder_text = "Custom stamp name..."
	_stamp_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_line_edit(_stamp_name_edit, 10)
	save_row.add_child(_stamp_name_edit)
	var b_svs := Button.new()
	b_svs.text = "Save Stamp"
	b_svs.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_svs, Color("#4ade80"), Color(0.06, 0.19, 0.10, 0.95), Color("#bbf7d0"), true)
	b_svs.pressed.connect(func():
		var nm: String = _stamp_name_edit.text.strip_edges() if (_stamp_name_edit != null and is_instance_valid(_stamp_name_edit)) else ""
		if nm == "":
			nm = "Custom Stamp"
		_release_tab_focus()
		mm.save_marquee_as_custom_stamp(nm)
		_rebuild_tab_body()
	)
	save_row.add_child(b_svs)
	tab_body.add_child(save_row)

	var active_st_raw: Variant = mm.get("active_stamp")
	var active_st: Dictionary = (active_st_raw as Dictionary) if (active_st_raw is Dictionary) else {}
	var active_st_id: String = str(active_st.get("id", ""))
	if str(mm.get("tool_mode")) == "STAMP" and not active_st.is_empty():
		var cur_row := HBoxContainer.new()
		cur_row.add_theme_constant_override("separation", 4)
		var cl := Label.new()
		cl.text = "Active: %s (%dx%d · %d°)" % [str(active_st.get("label", active_st_id)), int(active_st.get("w", 0)), int(active_st.get("h", 0)), rot_deg]
		cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cl.clip_text = true
		cl.add_theme_font_size_override("font_size", 10)
		cl.add_theme_color_override("font_color", Color("#fef08a"))
		cur_row.add_child(cl)
		var b_ex := Button.new()
		b_ex.text = "Done"
		b_ex.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_ex, Color("#64748b"), Color(0.08, 0.09, 0.14, 0.95), Color("#e2e8f0"), true)
		b_ex.pressed.connect(func(): mm.set_tool_mode("BRUSH"))
		cur_row.add_child(b_ex)
		tab_body.add_child(cur_row)

	var cur_chap: int = Schema.get_chapter_for_depth(int(mm.doc.get("biome_depth", 1)))
	var builtins: Array[Dictionary] = Stamps.get_builtin_stamps()
	tab_body.add_child(_make_section_label("BUILT-IN CONTRAPTIONS (%d) · CH.%s GREEN" % [builtins.size(), _roman_chapter(cur_chap)], Color("#4ade80")))
	for st in builtins:
		var sid: String = str(st.get("id", ""))
		var chaps_raw: Variant = st.get("chapters", [])
		var chaps: Array = (chaps_raw as Array) if (chaps_raw is Array) else []
		var is_native: bool = chaps.has(cur_chap)
		var is_sel: bool = (str(mm.get("tool_mode")) == "STAMP" and active_st_id == sid)
		var b := Button.new()
		b.text = "%s%s  (%dx%d)" % ["✓ " if is_native else "", str(st.get("label", sid)), int(st.get("w", 0)), int(st.get("h", 0))]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 10)
		var chap_tags := PackedStringArray()
		for c_i in chaps:
			chap_tags.append(_roman_chapter(int(c_i)))
		b.tooltip_text = "%s\nChapters: %s" % [str(st.get("desc", "")), ", ".join(chap_tags)]
		if is_sel:
			_apply_btn_style(b, Color("#fef08a"), Color(0.24, 0.16, 0.04, 0.96), Color("#ffffff"), true)
		elif is_native:
			_apply_btn_style(b, Color("#4ade80"), Color(0.05, 0.18, 0.10, 0.95), Color("#bbf7d0"), true)
		else:
			_apply_btn_style(b, Color("#475569"), Color(0.06, 0.07, 0.11, 0.94), Color("#cbd5e1"), true)
		var cap_st: Dictionary = st
		b.pressed.connect(func(): mm.select_stamp(cap_st))
		tab_body.add_child(b)

	tab_body.add_child(_make_section_label("CUSTOM STAMPS (user://stamps/)", Color("#38bdf8")))
	var customs: Array[Dictionary] = Stamps.list_custom_stamps()
	if customs.is_empty():
		var none_l := Label.new()
		none_l.text = "No custom stamps yet. Drag with Box (Marquee) and click Save Stamp."
		none_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none_l.add_theme_font_size_override("font_size", 10)
		none_l.add_theme_color_override("font_color", Color("#94a3b8"))
		tab_body.add_child(none_l)
	else:
		for cst in customs:
			var c_slug: String = str(cst.get("slug", cst.get("id", "")))
			var c_row := HBoxContainer.new()
			c_row.add_theme_constant_override("separation", 4)
			var bc := Button.new()
			bc.text = "★ %s  (%dx%d)" % [str(cst.get("label", c_slug)), int(cst.get("w", 0)), int(cst.get("h", 0))]
			bc.alignment = HORIZONTAL_ALIGNMENT_LEFT
			bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bc.add_theme_font_size_override("font_size", 10)
			_apply_btn_style(bc, Color("#38bdf8"), Color(0.05, 0.13, 0.20, 0.95), Color("#bae6fd"), true)
			var cap_cst: Dictionary = cst
			bc.pressed.connect(func(): mm.select_stamp(cap_cst))
			c_row.add_child(bc)

			var bdel := Button.new()
			bdel.text = "✕"
			bdel.custom_minimum_size = Vector2(24, 0)
			bdel.tooltip_text = "Delete custom stamp"
			bdel.add_theme_font_size_override("font_size", 10)
			_apply_btn_style(bdel, Color("#f43f5e"), Color(0.24, 0.05, 0.09, 0.95), Color("#fecdd3"), true)
			bdel.pressed.connect(func():
				mm.delete_custom_stamp(c_slug)
				_rebuild_tab_body()
			)
			c_row.add_child(bdel)
			tab_body.add_child(c_row)

func _build_tab_lenses() -> void:
	tab_body.add_child(_make_section_label("X-RAY & AUTHORING LENSES", Color("#38bdf8")))
	var lens_defs: Array = [
		{"k": "grid", "lbl": "Grid [G]"},
		{"k": "links", "lbl": "Links"},
		{"k": "rulers", "lbl": "Rulers"},
		{"k": "routes", "lbl": "Bypass/Routes"},
		{"k": "vision", "lbl": "Guard Vision"},
		{"k": "synergy", "lbl": "Synergy/Runoff"},
		{"k": "dead_sectors", "lbl": "Dead/Gaps"},
		{"k": "occlusion", "lbl": "Occlusion"},
		{"k": "ghost_trail", "lbl": "Ghost Trail"},
		{"k": "minimap", "lbl": "Minimap"},
	]
	var lg := GridContainer.new()
	lg.columns = 2
	lg.add_theme_constant_override("h_separation", 4)
	lg.add_theme_constant_override("v_separation", 4)
	for ld in lens_defs:
		var lk: String = str(ld["k"])
		var is_on: bool = bool(mm.get("show_" + lk))
		var bl := Button.new()
		bl.text = "%s %s" % ["●" if is_on else "○", str(ld["lbl"])]
		bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bl.alignment = HORIZONTAL_ALIGNMENT_LEFT
		bl.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(bl, Color("#4ade80") if is_on else Color("#475569"), Color(0.06, 0.18, 0.10, 0.95) if is_on else Color(0.06, 0.07, 0.11, 0.94), Color("#bbf7d0") if is_on else Color("#94a3b8"), true)
		bl.pressed.connect(func():
			mm.toggle_lens(lk)
			_rebuild_tab_body()
		)
		lg.add_child(bl)
	tab_body.add_child(lg)

	var gt_raw: Variant = mm.get("ghost_trail")
	var gd_raw: Variant = mm.get("ghost_deaths")
	var gt_n: int = (gt_raw as Array).size() if (gt_raw is Array) else 0
	var gd_n: int = (gd_raw as Array).size() if (gd_raw is Array) else 0
	var b_cgt := Button.new()
	b_cgt.text = "Clear Ghost Trail (%d pts · %d ✕)" % [gt_n, gd_n]
	b_cgt.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_cgt, Color("#94a3b8"), Color(0.08, 0.09, 0.14, 0.95), Color("#e2e8f0"), true)
	b_cgt.pressed.connect(func():
		mm.clear_ghost_trail()
		_rebuild_tab_body()
	)
	tab_body.add_child(b_cgt)

	tab_body.add_child(_make_section_label("CAMERA PITCH & YAW ORBIT", Color("#c89b44")))
	var cur_cm: String = str(mm.get_camera_mode())
	var pitch_row := HBoxContainer.new()
	pitch_row.add_theme_constant_override("separation", 4)
	for pm in [
		{"id": "SCULPT", "lbl": "58° Sculpt"},
		{"id": "GAMEPLAY", "lbl": "39.5° Play"},
		{"id": "TOPDOWN", "lbl": "85° Top"},
	]:
		var pid: String = str(pm["id"])
		var is_p: bool = (cur_cm == pid)
		var bp := Button.new()
		bp.text = str(pm["lbl"])
		bp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bp.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(bp, Color("#38bdf8") if is_p else Color("#475569"), Color(0.06, 0.16, 0.24, 0.95) if is_p else Color(0.06, 0.07, 0.11, 0.94), Color("#e0f2fe") if is_p else Color("#cbd5e1"), true)
		bp.pressed.connect(func():
			for _i in range(3):
				if str(mm.get_camera_mode()) == pid:
					break
				var prev_m: String = str(mm.get_camera_mode())
				mm.cycle_camera_mode()
				if str(mm.get_camera_mode()) == prev_m:
					break
			_rebuild_top_bar()
			_rebuild_tab_body()
		)
		pitch_row.add_child(bp)
	tab_body.add_child(pitch_row)

	var cur_yaw: float = float(mm.get_camera_yaw())
	var yaw_row := HBoxContainer.new()
	yaw_row.add_theme_constant_override("separation", 4)
	var b_yl := Button.new()
	b_yl.text = "Yaw -15° [Q]"
	b_yl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_yl.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_yl, Color("#64748b"), Color(0.08, 0.09, 0.14, 0.95), Color("#e2e8f0"), true)
	b_yl.pressed.connect(func(): mm.nudge_camera_yaw(-15.0); _rebuild_tab_body())
	yaw_row.add_child(b_yl)

	var b_y0 := Button.new()
	b_y0.text = "0° (%.0f°)" % cur_yaw
	b_y0.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_y0.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_y0, Color("#f59e0b") if absf(cur_yaw) > 0.5 else Color("#475569"), Color(0.18, 0.11, 0.04, 0.95) if absf(cur_yaw) > 0.5 else Color(0.06, 0.07, 0.11, 0.94), Color("#fef08a") if absf(cur_yaw) > 0.5 else Color("#cbd5e1"), true)
	b_y0.pressed.connect(func(): mm.reset_camera_yaw(); _rebuild_tab_body())
	yaw_row.add_child(b_y0)

	var b_yr := Button.new()
	b_yr.text = "+15° [E]"
	b_yr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_yr.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_yr, Color("#64748b"), Color(0.08, 0.09, 0.14, 0.95), Color("#e2e8f0"), true)
	b_yr.pressed.connect(func(): mm.nudge_camera_yaw(15.0); _rebuild_tab_body())
	yaw_row.add_child(b_yr)
	tab_body.add_child(yaw_row)

	tab_body.add_child(_make_section_label("TIMING SCRUBBER (0..10s)", Color("#a78bfa")))
	var tl_on: bool = bool(mm.get("timeline_playing"))
	var tl_bpm: bool = bool(mm.get("timeline_bpm_sync"))
	var tl_t: float = float(mm.get("timeline_t"))
	var tl_row := HBoxContainer.new()
	tl_row.add_theme_constant_override("separation", 4)

	var b_pp := Button.new()
	b_pp.text = "⏸ Pause [Spc]" if tl_on else "▶ Play [Spc]"
	b_pp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_pp.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_pp, Color("#4ade80") if tl_on else Color("#a78bfa"), Color(0.06, 0.20, 0.11, 0.95) if tl_on else Color(0.11, 0.08, 0.20, 0.95), Color("#bbf7d0") if tl_on else Color("#ddd6fe"), true)
	b_pp.pressed.connect(func(): mm.toggle_timeline(); _rebuild_top_bar(); _rebuild_tab_body())
	tl_row.add_child(b_pp)

	var b_bpm := Button.new()
	b_bpm.text = "BPM Sync%s" % (" ✓" if tl_bpm else "")
	b_bpm.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_bpm, Color("#f59e0b") if tl_bpm else Color("#475569"), Color(0.20, 0.12, 0.04, 0.95) if tl_bpm else Color(0.07, 0.08, 0.12, 0.95), Color("#fef08a") if tl_bpm else Color("#cbd5e1"), true)
	b_bpm.pressed.connect(func():
		mm.timeline_bpm_sync = not tl_bpm
		_rebuild_tab_body()
	)
	tl_row.add_child(b_bpm)

	var b_trst := Button.new()
	b_trst.text = "Reset"
	b_trst.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_trst, Color("#64748b"), Color(0.08, 0.09, 0.14, 0.95), Color("#e2e8f0"), true)
	b_trst.pressed.connect(func():
		mm.set_timeline_t(0.0)
		_rebuild_tab_body()
	)
	tl_row.add_child(b_trst)
	tab_body.add_child(tl_row)

	var sl_row := HBoxContainer.new()
	sl_row.add_theme_constant_override("separation", 6)
	_syncing_timeline_slider = true
	_timeline_slider = HSlider.new()
	_timeline_slider.min_value = 0.0
	_timeline_slider.max_value = 10.0
	_timeline_slider.step = 0.05
	_timeline_slider.value = clampf(tl_t, 0.0, 10.0)
	_timeline_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline_slider.value_changed.connect(func(nv: float):
		if _syncing_timeline_slider:
			return
		mm.set_timeline_t(nv)
		if _timeline_val_lbl != null and is_instance_valid(_timeline_val_lbl):
			_timeline_val_lbl.text = "%.2fs" % nv
	)
	_syncing_timeline_slider = false
	sl_row.add_child(_timeline_slider)
	_timeline_val_lbl = Label.new()
	_timeline_val_lbl.text = "%.2fs" % clampf(tl_t, 0.0, 10.0)
	_timeline_val_lbl.custom_minimum_size = Vector2(44, 0)
	_timeline_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_timeline_val_lbl.add_theme_font_size_override("font_size", 10)
	_timeline_val_lbl.add_theme_color_override("font_color", Color("#ddd6fe"))
	sl_row.add_child(_timeline_val_lbl)
	tab_body.add_child(sl_row)

func _build_tab_map() -> void:
	tab_body.add_child(_make_section_label("MAP METADATA & SIZE", Color("#c89b44")))
	var orig_title: String = str(mm.doc.get("title", "Untitled Crucible"))
	_title_edit = LineEdit.new()
	_title_edit.placeholder_text = "Map Title"
	_title_edit.text = orig_title
	_style_line_edit(_title_edit, 10)
	_title_edit.text_submitted.connect(func(nt: String):
		mm.doc["title"] = nt.strip_edges()
		if _title_edit != null and is_instance_valid(_title_edit):
			_title_edit.release_focus()
	)
	_title_edit.focus_exited.connect(func():
		if _rebuilding_tabs or _title_edit == null or not is_instance_valid(_title_edit):
			return
		var nt: String = _title_edit.text.strip_edges()
		if nt != "" and nt != orig_title:
			mm.doc["title"] = nt
	)
	tab_body.add_child(_title_edit)

	var orig_slug: String = str(mm.doc.get("id", "untitled_map"))
	_slug_edit = LineEdit.new()
	_slug_edit.placeholder_text = "file_slug"
	_slug_edit.text = orig_slug
	_style_line_edit(_slug_edit, 10)
	_slug_edit.text_submitted.connect(func(ns: String):
		var cs: String = Schema.sanitize_slug(ns)
		if cs != "":
			mm.doc["id"] = cs
		if _slug_edit != null and is_instance_valid(_slug_edit):
			_slug_edit.release_focus()
	)
	_slug_edit.focus_exited.connect(func():
		if _rebuilding_tabs or _slug_edit == null or not is_instance_valid(_slug_edit):
			return
		var cs: String = Schema.sanitize_slug(_slug_edit.text)
		if cs != "" and cs != orig_slug:
			mm.doc["id"] = cs
	)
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

	# Abyss Glow Swatch Row
	tab_body.add_child(_make_section_label("ABYSS CHASM GLOW", Color("#fb923c")))
	var glow_grid := GridContainer.new()
	glow_grid.columns = 3
	glow_grid.add_theme_constant_override("h_separation", 4)
	glow_grid.add_theme_constant_override("v_separation", 4)
	var cur_glow: String = str(mm.doc.get("abyss_glow", "")).strip_edges().to_lower()
	for sw_raw in mm.ABYSS_GLOW_SWATCHES:
		var sw: Dictionary = sw_raw as Dictionary
		var hex_s: String = str(sw.get("hex", ""))
		var sc_raw: Color = sw.get("color", Color("#64748b"))
		var sc_col := Color(sc_raw.r, sc_raw.g, sc_raw.b, 1.0)
		var is_g: bool = (hex_s.to_lower() == cur_glow)
		var bg := Button.new()
		bg.text = "● %s" % str(sw.get("label", sw.get("id", "Default")))
		bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bg.clip_text = true
		bg.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(bg, Color("#fef08a") if is_g else sc_col, Color(sc_col.r * 0.28, sc_col.g * 0.28, sc_col.b * 0.28, 0.96) if is_g else Color(sc_col.r * 0.14, sc_col.g * 0.14, sc_col.b * 0.14, 0.94), sc_col.lightened(0.35), true)
		bg.pressed.connect(func(): mm.set_abyss_glow(hex_s))
		glow_grid.add_child(bg)
	tab_body.add_child(glow_grid)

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

	var orig_purp: String = str(mm.doc.get("industrial_purpose", ""))
	_purpose_edit = LineEdit.new()
	_purpose_edit.placeholder_text = "What is made/processed on this floor?"
	_purpose_edit.text = orig_purp
	_style_line_edit(_purpose_edit, 10)
	_purpose_edit.text_submitted.connect(func(np: String):
		if _purpose_edit != null and is_instance_valid(_purpose_edit):
			_purpose_edit.release_focus()
		mm.set_industrial_purpose(np)
	)
	_purpose_edit.focus_exited.connect(func():
		if _rebuilding_tabs or _purpose_edit == null or not is_instance_valid(_purpose_edit):
			return
		var np: String = _purpose_edit.text.strip_edges()
		if np != orig_purp:
			mm.set_industrial_purpose(np)
	)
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

	# Overlays quick row (synced via mm.toggle_lens)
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
		_apply_btn_style(bo, Color("#4ade80") if is_on else Color("#475569"), Color(0.06, 0.18, 0.10, 0.94) if is_on else Color(0.06, 0.07, 0.11, 0.94), Color("#bbf7d0") if is_on else Color("#94a3b8"), true)
		var ok: String = str(ov["k"])
		bo.pressed.connect(func():
			mm.toggle_lens(ok)
			_rebuild_tab_body()
		)
		ov_row.add_child(bo)
	tab_body.add_child(ov_row)

	# Studio Auto-Tools Action Row
	tab_body.add_child(_make_section_label("STUDIO AUTO-TOOLS & CAPTURE", Color("#2dd4bf")))
	var auto_row := HBoxContainer.new()
	auto_row.add_theme_constant_override("separation", 3)
	var b_dress := Button.new()
	b_dress.text = "Auto-Dress & Light"
	b_dress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_dress.clip_text = true
	b_dress.add_theme_font_size_override("font_size", 9)
	_apply_btn_style(b_dress, Color("#2dd4bf"), Color(0.04, 0.16, 0.15, 0.95), Color("#99f6e4"), true)
	b_dress.pressed.connect(func(): _release_tab_focus(); mm.run_autodress(true))
	auto_row.add_child(b_dress)

	var b_esc := Button.new()
	b_esc.text = "Auto-Escalate H/A"
	b_esc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_esc.clip_text = true
	b_esc.add_theme_font_size_override("font_size", 9)
	_apply_btn_style(b_esc, Color("#f59e0b"), Color(0.20, 0.12, 0.04, 0.95), Color("#fef08a"), true)
	b_esc.pressed.connect(func(): _release_tab_focus(); mm.run_auto_escalate())
	auto_row.add_child(b_esc)

	var b_4v := Button.new()
	b_4v.text = "4-View Sheet"
	b_4v.add_theme_font_size_override("font_size", 9)
	_apply_btn_style(b_4v, Color("#38bdf8"), Color(0.05, 0.14, 0.22, 0.95), Color("#bae6fd"), true)
	b_4v.pressed.connect(func(): _release_tab_focus(); mm.capture_4view_sheet())
	auto_row.add_child(b_4v)
	tab_body.add_child(auto_row)

	# Live 12-Pillar Curated Map Score Card (Rubric v6.0)
	var sc: Dictionary = mm.map_score
	if not sc.is_empty():
		var gcol: Color = sc.get("grade_color", Color("#fde047"))
		var p_tot: int = int(sc.get("penalty_total", 0))
		var p_sfx: String = ("  (-%d PENALTIES)" % p_tot) if p_tot > 0 else ""
		var rver: String = str(sc.get("rubric_version", "6.0"))
		var sim_ok: bool = bool(sc.get("sim_verified", false))
		var sim_badge: String = "  [SIM ✓]" if sim_ok else ""
		tab_body.add_child(_make_section_label("RUBRIC v%s: %s · %d / 100%s%s" % [rver, str(sc.get("grade", "?")), int(sc.get("total", 0)), sim_badge, p_sfx], gcol))
		var nar_l := Label.new()
		nar_l.text = str(sc.get("narrative", ""))
		nar_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nar_l.add_theme_font_size_override("font_size", 10)
		nar_l.add_theme_color_override("font_color", Color("#e2e8f0"))
		tab_body.add_child(nar_l)

		var pen_arr: Array = sc.get("penalties", [])
		if not pen_arr.is_empty():
			tab_body.add_child(_make_section_label("ADVERSARIAL EXPLOITS DETECTED (%d)" % pen_arr.size(), Color("#f43f5e")))
			for pen_raw in pen_arr:
				var pen: Dictionary = pen_raw as Dictionary
				var pen_row := HBoxContainer.new()
				pen_row.add_theme_constant_override("separation", 4)
				var bp := Button.new()
				bp.text = "[! -%d] %s" % [int(pen.get("pts", 0)), str(pen.get("msg", ""))]
				bp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				bp.alignment = HORIZONTAL_ALIGNMENT_LEFT
				bp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				bp.add_theme_font_size_override("font_size", 10)
				_apply_btn_style(bp, Color("#f43f5e"), Color(0.24, 0.05, 0.08, 0.96), Color("#fecdd3"))
				var ppos: Vector2i = pen.get("pos", Vector2i(-1, -1))
				bp.pressed.connect(func():
					if ppos.x >= 0:
						mm.focus_camera_on_tile(ppos)
				)
				pen_row.add_child(bp)
				if AutoTools.can_autofix(str(pen.get("id", ""))):
					var bfix := Button.new()
					bfix.text = "[Fix]"
					bfix.custom_minimum_size = Vector2(40, 0)
					bfix.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					bfix.add_theme_font_size_override("font_size", 10)
					_apply_btn_style(bfix, Color("#4ade80"), Color(0.06, 0.22, 0.12, 0.96), Color("#bbf7d0"), true)
					var cap_pen: Dictionary = pen
					bfix.pressed.connect(func():
						_release_tab_focus()
						mm.run_autofix(cap_pen)
					)
					pen_row.add_child(bfix)
				tab_body.add_child(pen_row)

		# 4-Hero Parity Mini-Bars (Torvald / Nyx / Vesper / Seraphina)
		var metrics_d: Dictionary = sc.get("metrics", {}) as Dictionary
		var hs_raw: Variant = metrics_d.get("hero_scores", {})
		var hs: Dictionary = (hs_raw as Dictionary) if (hs_raw is Dictionary) else {}
		if not hs.is_empty():
			tab_body.add_child(_make_section_label("4-HERO PARITY", Color("#38bdf8")))
			var hg := GridContainer.new()
			hg.columns = 2
			hg.add_theme_constant_override("h_separation", 8)
			hg.add_theme_constant_override("v_separation", 3)
			for hd in [
				{"k": "torvald", "lbl": "Torvald", "col": Color("#f59e0b")},
				{"k": "nyx", "lbl": "Nyx", "col": Color("#a855f7")},
				{"k": "vesper", "lbl": "Vesper", "col": Color("#fb923c")},
				{"k": "seraphina", "lbl": "Seraphina", "col": Color("#38bdf8")},
			]:
				var hv: float = float(hs.get(str(hd["k"]), 0.0))
				var hratio: float = clampf(hv / 2.5, 0.0, 1.0)
				var hcol: Color = hd["col"]
				var hcell := VBoxContainer.new()
				hcell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				hcell.add_theme_constant_override("separation", 1)
				var hl := Label.new()
				hl.text = "%s  %.1f/2.5" % [str(hd["lbl"]), hv]
				hl.add_theme_font_size_override("font_size", 9)
				hl.add_theme_color_override("font_color", Color("#86efac") if hv >= 1.75 else Color("#fda4af"))
				hcell.add_child(hl)
				var hbg := ColorRect.new()
				hbg.custom_minimum_size = Vector2(0, 4)
				hbg.color = Color(0.12, 0.14, 0.20, 0.95)
				var hfill := ColorRect.new()
				hfill.color = hcol
				hfill.anchor_right = hratio
				hfill.anchor_bottom = 1.0
				hbg.add_child(hfill)
				hcell.add_child(hbg)
				hg.add_child(hcell)
			tab_body.add_child(hg)

		# Highlighted Beauty & Layout Subtotal Bar (46 pts direct)
		var bl_sc: int = int(sc.get("beauty_layout_score", 0))
		var bl_mx: int = maxi(1, int(sc.get("beauty_layout_max", 46)))
		var bl_ratio: float = clampf(float(bl_sc) / float(bl_mx), 0.0, 1.0)
		var bl_col: Color = Color("#f0abfc") if bl_ratio >= 0.85 else (Color("#fbbf24") if bl_ratio >= 0.65 else Color("#fb923c"))
		var bl_row := VBoxContainer.new()
		bl_row.add_theme_constant_override("separation", 2)
		var bl_lbl := Label.new()
		bl_lbl.text = "✦ BEAUTY, LAYOUT & SPECTACLE: %d / %d" % [bl_sc, bl_mx]
		bl_lbl.add_theme_font_size_override("font_size", 10)
		bl_lbl.add_theme_color_override("font_color", bl_col)
		bl_row.add_child(bl_lbl)
		var bl_bg := ColorRect.new()
		bl_bg.custom_minimum_size = Vector2(0, 6)
		bl_bg.color = Color(0.16, 0.12, 0.22, 0.96)
		var bl_fill := ColorRect.new()
		bl_fill.color = bl_col
		bl_fill.anchor_right = bl_ratio
		bl_fill.anchor_bottom = 1.0
		bl_bg.add_child(bl_fill)
		bl_row.add_child(bl_bg)
		tab_body.add_child(bl_row)

		if metrics_d.has("empty_4x4_ratio"):
			var dead_pct: float = float(metrics_d.get("empty_4x4_ratio", 0.0)) * 100.0
			var sq_cnt: int = int(metrics_d.get("squad_count", 0))
			var surf_pct: float = float(metrics_d.get("surface_pct", 0.0)) * 100.0
			var dec_dens: float = float(metrics_d.get("decor_scar_per_100", 0.0))
			var mm_lbl := Label.new()
			mm_lbl.text = "4×4 Dead %.0f%% · Squads %d · Surf %.1f%% · Decor %.1f/100t" % [dead_pct, sq_cnt, surf_pct, dec_dens]
			mm_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			mm_lbl.add_theme_font_size_override("font_size", 9)
			mm_lbl.add_theme_color_override("font_color", Color("#cbd5e1"))
			tab_body.add_child(mm_lbl)

		for pil in sc.get("pillars", []):
			var psc: int = int(pil.get("score", 0))
			var pmx: int = maxi(1, int(pil.get("max", 10)))
			var ratio: float = float(psc) / float(pmx)
			var is_beauty: bool = (str(pil.get("group", "")) == "beauty")
			var pcol: Color = Color("#4ade80") if ratio >= 0.84 else (Color("#fbbf24") if ratio >= 0.60 else Color("#f87171"))
			var prow := VBoxContainer.new()
			prow.add_theme_constant_override("separation", 1)
			var plbl := Label.new()
			var b_pfx: String = "✦ " if is_beauty else ""
			plbl.text = "%s%s: %d/%d  (%s)" % [b_pfx, str(pil.get("name", "")), psc, pmx, str(pil.get("detail", ""))]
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

	# Named Wings (room_meta)
	var rooms: Array = mm.doc.get("room_meta", []) as Array
	tab_body.add_child(_make_section_label("NAMED WINGS (%d)" % rooms.size(), Color("#c89b44")))
	if rooms.is_empty():
		var rn_l := Label.new()
		rn_l.text = "No named wings yet — use Wing Zone in Props/FX or Auto-Dress."
		rn_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rn_l.add_theme_font_size_override("font_size", 10)
		rn_l.add_theme_color_override("font_color", Color("#94a3b8"))
		tab_body.add_child(rn_l)
	else:
		for ri in range(rooms.size()):
			var rm: Dictionary = rooms[ri] as Dictionary
			var orig_rn: String = str(rm.get("name", "Wing %d" % (ri + 1)))
			var cap_ri: int = ri
			var r_row := HBoxContainer.new()
			r_row.add_theme_constant_override("separation", 4)
			var r_ed := LineEdit.new()
			r_ed.text = orig_rn
			r_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_style_line_edit(r_ed, 10)
			r_ed.text_submitted.connect(func(nt: String):
				if is_instance_valid(r_ed):
					r_ed.release_focus()
				var cn: String = nt.strip_edges()
				if cn != "" and cn != orig_rn:
					mm.rename_room_meta(cap_ri, cn)
			)
			r_ed.focus_exited.connect(func():
				if _rebuilding_tabs or not is_instance_valid(r_ed):
					return
				var cn: String = r_ed.text.strip_edges()
				if cn != "" and cn != orig_rn:
					mm.rename_room_meta(cap_ri, cn)
			)
			r_row.add_child(r_ed)
			var b_rm := Button.new()
			b_rm.text = "✕"
			b_rm.custom_minimum_size = Vector2(24, 0)
			b_rm.add_theme_font_size_override("font_size", 10)
			_apply_btn_style(b_rm, Color("#f43f5e"), Color(0.24, 0.05, 0.09, 0.95), Color("#fecdd3"), true)
			b_rm.pressed.connect(func():
				_release_tab_focus()
				mm.remove_room_meta(cap_ri)
			)
			r_row.add_child(b_rm)
			tab_body.add_child(r_row)

	# Accident Challenges
	var chals: Array = mm.doc.get("accident_challenges", []) as Array
	tab_body.add_child(_make_section_label("ACCIDENT CHALLENGES (%d)" % chals.size(), Color("#fbbf24")))
	for ci in range(chals.size()):
		var ch_d: Dictionary = chals[ci] as Dictionary
		var cap_ci: int = ci
		var c_row := HBoxContainer.new()
		c_row.add_theme_constant_override("separation", 4)
		var cl := Label.new()
		cl.text = "• %s — %s" % [str(ch_d.get("title", "Challenge")), str(ch_d.get("desc", ""))]
		cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cl.add_theme_font_size_override("font_size", 9)
		cl.add_theme_color_override("font_color", Color("#fde68a"))
		c_row.add_child(cl)
		var b_rc := Button.new()
		b_rc.text = "✕"
		b_rc.custom_minimum_size = Vector2(24, 0)
		b_rc.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_rc, Color("#f43f5e"), Color(0.24, 0.05, 0.09, 0.95), Color("#fecdd3"), true)
		b_rc.pressed.connect(func():
			_release_tab_focus()
			mm.remove_accident_challenge(cap_ci)
		)
		c_row.add_child(b_rc)
		tab_body.add_child(c_row)

	_challenge_title_edit = LineEdit.new()
	_challenge_title_edit.placeholder_text = "Challenge title..."
	_style_line_edit(_challenge_title_edit, 10)
	tab_body.add_child(_challenge_title_edit)
	var add_c_row := HBoxContainer.new()
	add_c_row.add_theme_constant_override("separation", 4)
	_challenge_desc_edit = LineEdit.new()
	_challenge_desc_edit.placeholder_text = "Challenge description..."
	_challenge_desc_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_line_edit(_challenge_desc_edit, 10)
	add_c_row.add_child(_challenge_desc_edit)
	var b_ac := Button.new()
	b_ac.text = "+ Add"
	b_ac.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_ac, Color("#4ade80"), Color(0.06, 0.19, 0.10, 0.95), Color("#bbf7d0"), true)
	b_ac.pressed.connect(func():
		var ct: String = _challenge_title_edit.text.strip_edges() if (_challenge_title_edit != null and is_instance_valid(_challenge_title_edit)) else ""
		var cd: String = _challenge_desc_edit.text.strip_edges() if (_challenge_desc_edit != null and is_instance_valid(_challenge_desc_edit)) else ""
		if ct == "":
			return
		_release_tab_focus()
		mm.add_accident_challenge(ct, cd)
	)
	add_c_row.add_child(b_ac)
	tab_body.add_child(add_c_row)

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

func _ensure_png_dialog() -> FileDialog:
	if _png_dialog != null and is_instance_valid(_png_dialog):
		return _png_dialog
	_png_dialog = FileDialog.new()
	_png_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_png_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_png_dialog.title = "Select PNG Map Sketch"
	_png_dialog.filters = PackedStringArray(["*.png ; PNG Images"])
	_png_dialog.file_selected.connect(func(sel_path: String):
		_last_png_path = sel_path
		if _png_path_edit != null and is_instance_valid(_png_path_edit):
			_png_path_edit.text = sel_path
	)
	if root_ctrl != null and is_instance_valid(root_ctrl):
		root_ctrl.add_child(_png_dialog)
	return _png_dialog

func _build_tab_files() -> void:
	# Best-of-N 4-Stage Floor Drafter
	tab_body.add_child(_make_section_label("FLOOR DRAFTER (BEST OF 12)", Color("#2dd4bf")))
	var ch_row := HBoxContainer.new()
	ch_row.add_theme_constant_override("separation", 3)
	for ci in range(1, 7):
		var cap_ci: int = ci
		var is_c: bool = (_draft_chapter == ci)
		var bc := Button.new()
		bc.text = _roman_chapter(ci)
		bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bc.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(bc, Color("#2dd4bf") if is_c else Color("#475569"), Color(0.04, 0.16, 0.15, 0.96) if is_c else Color(0.06, 0.07, 0.11, 0.94), Color("#99f6e4") if is_c else Color("#cbd5e1"), true)
		bc.pressed.connect(func():
			_draft_chapter = cap_ci
			_rebuild_tab_body()
		)
		ch_row.add_child(bc)
	tab_body.add_child(ch_row)

	var preset_cnt: int = maxi(1, Schema.SIZE_PRESETS.size())
	_draft_size_idx = clampi(_draft_size_idx, 0, preset_cnt - 1)
	var cur_sp: Dictionary = Schema.SIZE_PRESETS[_draft_size_idx]
	var b_sz := Button.new()
	b_sz.text = "Size: %s ▸" % str(cur_sp.get("label", "44x28"))
	b_sz.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_sz, Color("#38bdf8"), Color(0.05, 0.13, 0.20, 0.95), Color("#bae6fd"), true)
	b_sz.pressed.connect(func():
		_draft_size_idx = (_draft_size_idx + 1) % preset_cnt
		_rebuild_tab_body()
	)
	tab_body.add_child(b_sz)

	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 4)
	_draft_seed_edit = LineEdit.new()
	_draft_seed_edit.placeholder_text = "Seed (int)"
	_draft_seed_edit.text = _draft_seed_text
	_draft_seed_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_line_edit(_draft_seed_edit, 10)
	_draft_seed_edit.text_changed.connect(func(ns: String): _draft_seed_text = ns)
	seed_row.add_child(_draft_seed_edit)

	var b_rnd := Button.new()
	b_rnd.text = "🎲"
	b_rnd.custom_minimum_size = Vector2(30, 0)
	b_rnd.tooltip_text = "Randomize seed"
	b_rnd.add_theme_font_size_override("font_size", 11)
	_apply_btn_style(b_rnd, Color("#f59e0b"), Color(0.18, 0.11, 0.04, 0.95), Color("#fef08a"), true)
	b_rnd.pressed.connect(func():
		_draft_seed_text = str(randi_range(100, 999999))
		if _draft_seed_edit != null and is_instance_valid(_draft_seed_edit):
			_draft_seed_edit.text = _draft_seed_text
	)
	seed_row.add_child(b_rnd)
	tab_body.add_child(seed_row)

	var b_draft := Button.new()
	b_draft.text = "Draft Floor (Best of 12)"
	b_draft.add_theme_font_size_override("font_size", 11)
	_apply_btn_style(b_draft, Color("#2dd4bf"), Color(0.04, 0.19, 0.17, 0.96), Color("#ccfbf1"))
	b_draft.pressed.connect(func():
		var seed_i: int = int(_draft_seed_text) if _draft_seed_text.strip_edges().is_valid_int() else 1001
		var sp_d: Dictionary = Schema.SIZE_PRESETS[clampi(_draft_size_idx, 0, preset_cnt - 1)]
		_release_tab_focus()
		mm.generate_draft_map(_draft_chapter, int(sp_d["w"]), int(sp_d["h"]), seed_i, 12, true)
	)
	tab_body.add_child(b_draft)

	# Save / Duplicate / Delete
	var cur_slug: String = Schema.sanitize_slug(str(mm.doc.get("id", "custom_map")))
	var saved_list: Array[Dictionary] = Schema.list_saved_maps()
	var cur_is_user: bool = false
	for sm_c in saved_list:
		if str(sm_c.get("slug", "")) == cur_slug and str(sm_c.get("source", "")) == "user":
			cur_is_user = true
			break

	tab_body.add_child(_make_section_label("SAVE CURATED MAP (JSON)", Color("#fde047")))
	var sv_row := HBoxContainer.new()
	sv_row.add_theme_constant_override("separation", 4)
	var b_sv_auto := Button.new()
	b_sv_auto.text = "💾 Save (Auto)"
	b_sv_auto.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_sv_auto.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_sv_auto, Color("#4ade80"), Color(0.06, 0.20, 0.10, 0.96), Color("#bbf7d0"), true)
	b_sv_auto.pressed.connect(func():
		_release_tab_focus()
		mm.save_current_map("", "", "", "auto")
	)
	sv_row.add_child(b_sv_auto)

	var b_sv_user := Button.new()
	b_sv_user.text = "Save (User)"
	b_sv_user.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_sv_user.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_sv_user, Color("#38bdf8"), Color(0.05, 0.14, 0.22, 0.96), Color("#bae6fd"), true)
	b_sv_user.pressed.connect(func():
		_release_tab_focus()
		mm.save_current_map("", "", "", "user")
	)
	sv_row.add_child(b_sv_user)
	tab_body.add_child(sv_row)

	var dup_row := HBoxContainer.new()
	dup_row.add_theme_constant_override("separation", 4)
	var b_dup := Button.new()
	b_dup.text = "Duplicate"
	b_dup.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_dup.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_dup, Color("#c89b44"), Color(0.14, 0.10, 0.04, 0.95), Color("#fef08a"), true)
	b_dup.pressed.connect(func():
		_release_tab_focus()
		mm.duplicate_current_map()
		_rebuild_tab_body()
	)
	dup_row.add_child(b_dup)

	if cur_is_user:
		var b_del_cur := Button.new()
		b_del_cur.text = "Delete User Map"
		b_del_cur.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_del_cur.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(b_del_cur, Color("#f43f5e"), Color(0.24, 0.05, 0.09, 0.95), Color("#fecdd3"), true)
		b_del_cur.pressed.connect(func():
			_release_tab_focus()
			mm.delete_user_map_slug(cur_slug)
			_rebuild_tab_body()
		)
		dup_row.add_child(b_del_cur)
	tab_body.add_child(dup_row)

	# Share Code (KC1:)
	tab_body.add_child(_make_section_label("SHARE CODE (KC1:)", Color("#a78bfa")))
	_share_code_edit = LineEdit.new()
	_share_code_edit.placeholder_text = "KC1:... share code"
	_style_line_edit(_share_code_edit, 10)
	tab_body.add_child(_share_code_edit)
	var sc_row := HBoxContainer.new()
	sc_row.add_theme_constant_override("separation", 4)
	var b_cc := Button.new()
	b_cc.text = "Copy Code"
	b_cc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_cc.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_cc, Color("#a78bfa"), Color(0.11, 0.08, 0.20, 0.95), Color("#ddd6fe"), true)
	b_cc.pressed.connect(func():
		var code_s: String = str(mm.export_share_code())
		if code_s != "":
			DisplayServer.clipboard_set(code_s)
			if _share_code_edit != null and is_instance_valid(_share_code_edit):
				_share_code_edit.text = code_s
			mm.set_toast("Copied KC1: share code (%d chars) to clipboard!" % code_s.length(), 3.0)
	)
	sc_row.add_child(b_cc)
	var b_ic := Button.new()
	b_ic.text = "Import Code"
	b_ic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_ic.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_ic, Color("#4ade80"), Color(0.06, 0.19, 0.10, 0.95), Color("#bbf7d0"), true)
	b_ic.pressed.connect(func():
		var raw_s: String = _share_code_edit.text.strip_edges() if (_share_code_edit != null and is_instance_valid(_share_code_edit)) else ""
		_release_tab_focus()
		mm.import_share_code(raw_s)
	)
	sc_row.add_child(b_ic)
	tab_body.add_child(sc_row)

	# Import PNG Sketch
	tab_body.add_child(_make_section_label("IMPORT PNG SKETCH", Color("#38bdf8")))
	_png_path_edit = LineEdit.new()
	_png_path_edit.placeholder_text = "Path to .png sketch..."
	_png_path_edit.text = _last_png_path
	_style_line_edit(_png_path_edit, 10)
	_png_path_edit.text_changed.connect(func(np: String): _last_png_path = np)
	tab_body.add_child(_png_path_edit)
	var png_row := HBoxContainer.new()
	png_row.add_theme_constant_override("separation", 4)
	var b_br := Button.new()
	b_br.text = "Browse..."
	b_br.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_br.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_br, Color("#64748b"), Color(0.08, 0.09, 0.14, 0.95), Color("#e2e8f0"), true)
	b_br.pressed.connect(func():
		var dlg: FileDialog = _ensure_png_dialog()
		dlg.popup_centered(Vector2i(680, 440))
	)
	png_row.add_child(b_br)
	var b_ip := Button.new()
	b_ip.text = "Import PNG"
	b_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_ip.add_theme_font_size_override("font_size", 10)
	_apply_btn_style(b_ip, Color("#38bdf8"), Color(0.05, 0.14, 0.22, 0.95), Color("#bae6fd"), true)
	b_ip.pressed.connect(func():
		var p_s: String = _png_path_edit.text.strip_edges() if (_png_path_edit != null and is_instance_valid(_png_path_edit)) else _last_png_path
		_release_tab_focus()
		mm.import_png_sketch(p_s, int(mm.doc.get("biome_depth", 1)), "")
	)
	png_row.add_child(b_ip)
	tab_body.add_child(png_row)

	tab_body.add_child(_make_section_label("IMPORT FLAGSHIP FOUNDRY MAP", Color("#38bdf8")))
	for imp in [
		{"idx": -1, "lbl": "★ Flagship Foundry: Outer Charging Kilns (50x32)"},
	]:
		var bi := Button.new()
		bi.text = str(imp["lbl"])
		bi.alignment = HORIZONTAL_ALIGNMENT_LEFT
		bi.clip_text = true
		bi.add_theme_font_size_override("font_size", 10)
		_apply_btn_style(bi, Color("#38bdf8"), Color(0.05, 0.12, 0.20, 0.94), Color("#bae6fd"), true)
		var cap_i: int = int(imp["idx"])
		bi.pressed.connect(func(): mm.import_builtin_diorama(cap_i))
		tab_body.add_child(bi)

	tab_body.add_child(_make_section_label("SAVED MAPS (%d)" % saved_list.size(), Color("#c89b44")))
	if saved_list.is_empty():
		var none_l := Label.new()
		none_l.text = "No saved JSON maps yet — click Save above!"
		none_l.add_theme_font_size_override("font_size", 10)
		none_l.add_theme_color_override("font_color", Color("#94a3b8"))
		tab_body.add_child(none_l)
	else:
		for sm in saved_list:
			var slug_s: String = str(sm.get("slug", ""))
			var src_s: String = str(sm.get("source", "builtin"))
			var is_bi: bool = (src_s == "builtin")
			var src_tag: String = "[BUILT-IN]" if is_bi else "[USER]"
			var chap_s: String = _roman_chapter(int(sm.get("chapter", 1)))
			var stars_s: String = _format_entry_clear_stars(sm)
			var m_row := HBoxContainer.new()
			m_row.add_theme_constant_override("separation", 4)
			var bl := Button.new()
			bl.text = "%s %s (Ch.%s · %s)%s" % [src_tag, str(sm.get("title", slug_s)), chap_s, str(sm.get("size", "")), stars_s]
			bl.alignment = HORIZONTAL_ALIGNMENT_LEFT
			bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bl.clip_text = true
			bl.add_theme_font_size_override("font_size", 10)
			_apply_btn_style(bl, Color("#c89b44") if is_bi else Color("#38bdf8"), Color(0.09, 0.08, 0.06, 0.94) if is_bi else Color(0.05, 0.11, 0.18, 0.94), Color("#fef08a") if is_bi else Color("#bae6fd"), true)
			bl.pressed.connect(func(): mm.load_saved_map(slug_s))
			m_row.add_child(bl)
			if not is_bi:
				var bd := Button.new()
				bd.text = "✕"
				bd.custom_minimum_size = Vector2(24, 0)
				bd.tooltip_text = "Delete user map"
				bd.add_theme_font_size_override("font_size", 10)
				_apply_btn_style(bd, Color("#f43f5e"), Color(0.24, 0.05, 0.09, 0.95), Color("#fecdd3"), true)
				bd.pressed.connect(func():
					mm.delete_user_map_slug(slug_s)
					_rebuild_tab_body()
				)
				m_row.add_child(bd)
			tab_body.add_child(m_row)
