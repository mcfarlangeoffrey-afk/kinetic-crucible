extends CanvasLayer
class_name AudioAuditionUI

## Kinetic Crucible — In-Game AAA Audio Audition Bench (F9 or Pause Menu)
## Dark-fantasy forged-iron CanvasLayer modal (layer 95) for rapid 2-minute human listening passes.

var m: Node2D = null
var _root: Control = null
var _tab_buttons: Array[Button] = []
var _tab_panels: Array[Control] = []
var _active_tab: int = 0
var _footer_lbl: Label = null
var _tier_opt: OptionButton = null
var _tier_idx: int = 0 # 0=Near, 1=Mid, 2=Far, 3=1 Wall, 4=2 Walls
var _footer_accum: float = 0.0
var _loop_keepalive_accum: float = 0.0
var _active_aud_loops: Dictionary = {} # slot_id -> { key, bus, spatial, gain }
var _focus_btn: CheckButton = null
var _focus_slider: HSlider = null
var _muffle_btn: CheckButton = null
var _dr_opt: OptionButton = null
var _mono_btn: CheckButton = null
var _glint_btn: CheckButton = null
var _low_hp_sl: HSlider = null
var _low_hp_val: Label = null

# Combat tab state
var _sel_weapon: String = "MAUL"
var _sel_material: String = "FLESH"
var _cb_crit: CheckBox = null
var _cb_kill: CheckBox = null
var _cb_backstab: CheckBox = null
var _cb_air: CheckBox = null
var _cb_hg: CheckBox = null
var _cb_offbal: CheckBox = null
var _combat_int_sl: HSlider = null

# Combo tab state
var _combo_perfect: bool = true
var _combo_spell_opt: OptionButton = null

# Footstep tab state
var _sel_hero: String = "crag_forge"
var _step_int_sl: HSlider = null

# Music tab state
var _music_int_sl: HSlider = null

const TIER_LABELS := ["Near (<120px)", "Mid (540px)", "Far (980px)", "1 Wall Occ", "2 Walls Occ"]
const WEAPONS := ["MAUL", "DIRK", "BELLOWS", "STAFF"]
const MATERIALS := ["FLESH", "ARMOR", "WOOD", "STONE", "IRON", "ICE"]
const SURFACES := ["STONE", "WOOD", "ICE", "METAL", "WATER", "OIL", "RUBBLE"]
const HEROES := [
	{"id": "crag_forge", "label": "Torvald (Plate)"},
	{"id": "night_veil", "label": "Nyx (Cloth)"},
	{"id": "cinder_pact", "label": "Vesper (Vials)"},
	{"id": "rime_court", "label": "Seraphina (Silk)"},
]
const COMBOS := [
	{"id": "COMBO_SHUNT_PUNT", "label": "Shunt Punt"},
	{"id": "COMBO_ANVIL_DROP", "label": "Anvil Drop"},
	{"id": "COMBO_SIEGE_BREAKER", "label": "Siege-Breaker"},
	{"id": "COMBO_FURNACE_CYCLONE", "label": "Furnace Cyclone"},
	{"id": "COMBO_SKYHOOK_POP", "label": "Skyhook Pop"},
	{"id": "COMBO_SKYHOOK_DUNK", "label": "Skyhook Dunk"},
	{"id": "COMBO_SKYHOOK_METEOR", "label": "Skyhook Meteor"},
	{"id": "COMBO_SKYHOOK_OVERCAST", "label": "Skyhook Overcast"},
]
const STINGERS := [
	"overseer_slain", "exit_unsealed", "seal_lock_released", "challenge_complete",
	"floor_cleared", "crown_seized", "secret_discovered", "hero_death",
	"relic_found", "alert_spotted", "lockdown",
]
const UI_CUES := [
	"ui_hover", "ui_click", "ui_confirm", "ui_cancel", "ui_tab",
	"ui_slider", "ui_modal_open", "ui_modal_close", "ui_arm", "ui_cd_ready", "test_tone",
]
const SETPIECE_CUES := [
	"bellows_overstoke", "thermal_cataclysm", "aqueduct_open", "chandelier_crash",
	"pillar_crumble", "wood_collapse", "brute_horn", "crossbow_draw",
	"mage_charge", "melee_windup", "shield_raise", "flume_secret_glint",
	"flume_secret_enter", "flume_plunge", "valve_complete", "hatch_complete",
	"lockdown_alarm", "chasm_fall", "chasm_splash", "exit_sealed_rattle",
	"iron_wall_clank", "pillar_chip", "boulder_spark", "brazier_flip",
	"upgrade_anvil", "relic_equip", "punish_crush", "piston_thud",
	"gate_slide", "vent_flare", "coil_spark", "machinery_latch",
]
const LOOP_SPECS := [
	{"key": "loop_waterfall", "label": "Waterfall", "bus": "Ambience", "spatial": true, "gain": -10.0},
	{"key": "loop_waterwheel", "label": "Waterwheel", "bus": "Machinery", "spatial": true, "gain": -11.0},
	{"key": "loop_saw_track", "label": "Saw Track", "bus": "Machinery", "spatial": true, "gain": -11.5},
	{"key": "loop_molten", "label": "Molten Trough", "bus": "Ambience", "spatial": true, "gain": -12.0},
	{"key": "loop_fire_burn", "label": "Fire Bed", "bus": "Ambience", "spatial": true, "gain": -12.5},
	{"key": "loop_elec_hum", "label": "Shock Coil Hum", "bus": "Machinery", "spatial": true, "gain": -13.0},
	{"key": "loop_boulder_roll", "label": "Boulder Roll", "bus": "World_SFX", "spatial": true, "gain": -10.5},
	{"key": "loop_valve_crank", "label": "Valve Crank", "bus": "Hero_Combat", "spatial": true, "gain": -10.0},
	{"key": "loop_hatch_crank", "label": "Hatch Crank", "bus": "Hero_Combat", "spatial": true, "gain": -10.0},
	{"key": "loop_flume_ride", "label": "Flume Ride (St)", "bus": "Hero_Combat", "spatial": false, "gain": -9.0},
]
const CHAPTERS := [
	"Ch.1 Undercroft", "Ch.2 Ember Crypts", "Ch.3 Flooded Cisterns",
	"Ch.4 Mirror Catacombs", "Ch.5 Obsidian Foundry", "Ch.6 Crucible Sanctum",
]
const MUSIC_STATES := ["TITLE", "EXPLORE", "TENSION", "COMBAT", "APEX", "SILENT"]

func _ready() -> void:
	layer = 95
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS

func setup(host: Node2D) -> void:
	m = host
	if _root != null and is_instance_valid(_root):
		_root.queue_free()
	_build_ui()

func cleanup() -> void:
	stop_all_audition_loops()
	_restore_occlusion()
	if _root != null and is_instance_valid(_root):
		_root.queue_free()
	_root = null
	_tab_buttons.clear()
	_tab_panels.clear()

func is_open() -> bool:
	return visible

func toggle() -> void:
	set_open(not visible)

func set_open(open: bool) -> void:
	if visible == open:
		return
	visible = open
	if open:
		_sync_controls_from_sfx()
		_refresh_footer()
		if m != null and m.sfx != null:
			m.sfx.play("ui_modal_open", -7.5)
	else:
		stop_all_audition_loops()
		_restore_occlusion()
		if m != null and m.sfx != null:
			m.sfx.set_focus_blend(0.0)
			m.sfx.set_low_hp_blend(0.0)
			if m.ui != null and not m.ui._pause_muffle_active:
				m.sfx.set_paused_muffle(false)
			m.sfx.play("ui_modal_close", -8.0)
		if _low_hp_sl != null:
			_low_hp_sl.set_value_no_signal(0.0)
		if _low_hp_val != null:
			_low_hp_val.text = "0.00"

func _process(delta: float) -> void:
	if not visible or m == null or m.sfx == null:
		return
	_footer_accum += delta
	if _footer_accum >= 0.15:
		_footer_accum = 0.0
		_refresh_footer()
	if not _active_aud_loops.is_empty():
		_loop_keepalive_accum += delta
		if _loop_keepalive_accum >= 0.12:
			_loop_keepalive_accum = 0.0
			var pos: Vector2 = _audition_world_pos()
			for sid in _active_aud_loops.keys():
				var spec: Dictionary = _active_aud_loops[sid] as Dictionary
				_with_occlusion(func():
					m.sfx.upsert_loop(str(sid), str(spec["key"]), pos, float(spec["gain"]), 1.0, bool(spec["spatial"]), str(spec["bus"]))
				)

func _audition_world_pos() -> Vector2:
	var base := Vector2.ZERO
	if m != null:
		if m.sfx != null and m.sfx._has_listener_wpos:
			base = m.sfx._listener_wpos
		elif not m.player_ent.is_empty():
			var ppos: Variant = m.player_ent.get("wpos")
			if ppos is Vector2:
				base = ppos as Vector2
	match _tier_idx:
		0: return base + Vector2(64.0, 0.0)
		1: return base + Vector2(540.0, 0.0)
		2: return base + Vector2(980.0, 0.0)
		3: return base + Vector2(220.0, 0.0)
		4: return base + Vector2(220.0, 0.0)
	return base + Vector2(64.0, 0.0)

func _restore_occlusion() -> void:
	if m != null and m.sfx != null and m.has_method("_count_acoustic_walls_between"):
		m.sfx.set_occlusion_callable(Callable(m, "_count_acoustic_walls_between"))

func _with_occlusion(fn: Callable) -> void:
	if m == null or m.sfx == null:
		return
	if _tier_idx == 3:
		m.sfx.set_occlusion_callable(func(_a: Vector2, _b: Vector2) -> int: return 1)
	elif _tier_idx == 4:
		m.sfx.set_occlusion_callable(func(_a: Vector2, _b: Vector2) -> int: return 2)
	else:
		m.sfx.set_occlusion_callable(func(_a: Vector2, _b: Vector2) -> int: return 0)
	fn.call()
	_restore_occlusion()

func _toggle_audition_loop(spec: Dictionary, btn: Button) -> void:
	if m == null or m.sfx == null:
		return
	var sid := "_aud_" + str(spec["key"])
	if _active_aud_loops.has(sid):
		_active_aud_loops.erase(sid)
		m.sfx.stop_loop(sid, 0.14)
		btn.text = "▶ " + str(spec["label"])
		btn.button_pressed = false
	else:
		_active_aud_loops[sid] = spec
		var pos: Vector2 = _audition_world_pos()
		_with_occlusion(func():
			m.sfx.upsert_loop(sid, str(spec["key"]), pos, float(spec["gain"]), 1.0, bool(spec["spatial"]), str(spec["bus"]))
		)
		btn.text = "■ " + str(spec["label"])
		btn.button_pressed = true

func stop_all_audition_loops() -> void:
	if m != null and m.sfx != null:
		for sid in _active_aud_loops.keys():
			m.sfx.stop_loop(str(sid), 0.10)
	_active_aud_loops.clear()
	if _root != null and is_instance_valid(_root):
		for n in _find_buttons_by_meta(_root, "aud_loop_label"):
			n.button_pressed = false
			n.text = "▶ " + str(n.get_meta("aud_loop_label"))

func _find_buttons_by_meta(node: Node, meta_key: String) -> Array[Button]:
	var out: Array[Button] = []
	var stk: Array[Node] = [node]
	while not stk.is_empty():
		var cur: Node = stk.pop_back()
		if cur is Button and cur.has_meta(meta_key):
			out.append(cur as Button)
		for ch in cur.get_children():
			stk.append(ch)
	return out

func _sync_controls_from_sfx() -> void:
	if m == null or m.sfx == null:
		return
	if _mono_btn != null:
		_mono_btn.set_pressed_no_signal(bool(m.sfx.mono_downmix))
	if _glint_btn != null:
		_glint_btn.set_pressed_no_signal(bool(m.sfx.glint_boost_enabled))
	if _muffle_btn != null and m.ui != null:
		_muffle_btn.set_pressed_no_signal(bool(m.ui._pause_muffle_active))
	if _dr_opt != null:
		var cur_dr: String = str(m.sfx.dynamic_range_preset).to_upper()
		var idx: int = 0 if cur_dr == "CINEMA" else (2 if cur_dr == "NIGHT" else 1)
		_dr_opt.select(idx)

func _refresh_footer() -> void:
	if _footer_lbl == null or m == null or m.sfx == null:
		return
	var st: Dictionary = m.sfx.get_active_voice_stats()
	var act_v: int = int(st.get("total", int(st.get("spatial", 0)) + int(st.get("non_spatial", 0))))
	var max_v: int = int(st.get("total_cap", 48))
	var loops_v: int = int(st.get("loops", _active_aud_loops.size()))
	var loops_cap: int = int(st.get("loops_cap", 8))
	var steals: int = int(st.get("voice_steal_count", m.sfx.voice_steal_count))
	var mus_st: String = str(st.get("music_state", "—"))
	var dr: String = str(st.get("dynamic_range", m.sfx.dynamic_range_preset)).to_upper()
	var last_k: String = str(m.sfx.get("last_played_key") if "last_played_key" in m.sfx else "—")
	_footer_lbl.text = "Voices: %d/%d  ·  Loops: %d/%d  ·  Steals: %d  ·  Music: %s  ·  DR: %s  ·  Tier: %s  ·  Last: %s" % [
		act_v, max_v, loops_v, loops_cap, steals, mus_st, dr, TIER_LABELS[_tier_idx], last_k
	]

static func _make_box(border: Color, bg: Color, bw: int = 2, pad_x: int = 12, pad_y: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb

func _mk_btn(txt: String, col: Color = Color("#64748b"), bg: Color = Color(0.08, 0.10, 0.16, 0.96), txt_col: Color = Color("#e2e8f0"), min_sz: Vector2 = Vector2(0, 28), fsz: int = 11) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_sz
	b.add_theme_font_size_override("font_size", fsz)
	b.add_theme_color_override("font_color", txt_col)
	b.add_theme_color_override("font_hover_color", Color("#fef9c3"))
	b.add_theme_stylebox_override("normal", _make_box(col, bg, 1, 8, 4))
	b.add_theme_stylebox_override("hover", _make_box(col.lightened(0.32), bg.lightened(0.16), 1, 8, 4))
	b.add_theme_stylebox_override("pressed", _make_box(Color("#f59e0b"), Color(0.24, 0.14, 0.04, 0.98), 2, 8, 4))
	return b

func _mk_section_lbl(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color("#fbbf24"))
	return l

func _select_tab(idx: int) -> void:
	_active_tab = clampi(idx, 0, _tab_panels.size() - 1)
	for i in range(_tab_panels.size()):
		_tab_panels[i].visible = (i == _active_tab)
		_tab_buttons[i].button_pressed = (i == _active_tab)
	if m != null and m.sfx != null and visible:
		m.sfx.play("ui_tab", -8.0)

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "AudioAuditionRoot"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.015, 0.02, 0.038, 0.72)
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "AudioAuditionPanel"
	panel.custom_minimum_size = Vector2(1060, 610)
	panel.add_theme_stylebox_override("panel", _make_box(Color("#b4782c"), Color(0.042, 0.048, 0.078, 0.98), 2, 16, 12))
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	var title := Label.new()
	title.text = "🎛  AUDIO AUDITION BENCH  ·  AAA MIX & FOLEY INSPECTOR"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color("#fef08a"))
	hdr.add_child(title)

	var tier_lbl := Label.new()
	tier_lbl.text = "Distance/Occ:"
	tier_lbl.add_theme_font_size_override("font_size", 11)
	tier_lbl.add_theme_color_override("font_color", Color("#cbd5e1"))
	hdr.add_child(tier_lbl)
	_tier_opt = OptionButton.new()
	_tier_opt.name = "AuditionTierOption"
	_tier_opt.focus_mode = Control.FOCUS_NONE
	_tier_opt.add_theme_font_size_override("font_size", 11)
	for tl in TIER_LABELS:
		_tier_opt.add_item(tl)
	_tier_opt.select(0)
	_tier_opt.item_selected.connect(func(idx: int):
		_tier_idx = idx
		_refresh_footer()
	)
	hdr.add_child(_tier_opt)

	var b_stop := _mk_btn("■ Stop Loops", Color("#ef4444"), Color(0.18, 0.05, 0.06, 0.96), Color("#fecaca"), Vector2(104, 26))
	b_stop.pressed.connect(func():
		stop_all_audition_loops()
		if m != null and m.sfx != null:
			m.sfx.stop_all_loops(0.10)
	)
	hdr.add_child(b_stop)

	var b_close := _mk_btn("✕ Close (Esc/F9)", Color("#d97706"), Color(0.16, 0.09, 0.03, 0.96), Color("#fde68a"), Vector2(124, 26))
	b_close.pressed.connect(func(): set_open(false))
	hdr.add_child(b_close)
	vb.add_child(hdr)

	# Tab Bar
	var tab_hb := HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 6)
	var tab_names := [
		"⚔ Combat",
		"🔥 Combos",
		"👣 Footsteps",
		"⚙ Foundry",
		"🎺 Stingers & UI",
		"🎵 Music & Biomes",
		"✨ Innovation (P8)",
	]
	_tab_buttons.clear()
	_tab_panels.clear()
	for ti in range(tab_names.size()):
		var tb := _mk_btn(tab_names[ti], Color("#b4782c"), Color(0.07, 0.08, 0.13, 0.96), Color("#fde68a"), Vector2(0, 30), 11)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.toggle_mode = true
		var idx_c: int = ti
		tb.pressed.connect(func(): _select_tab(idx_c))
		tab_hb.add_child(tb)
		_tab_buttons.append(tb)
	vb.add_child(tab_hb)

	# Body
	var body_sc := ScrollContainer.new()
	body_sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var body_wrap := PanelContainer.new()
	body_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_wrap.add_theme_stylebox_override("panel", _make_box(Color(0.38, 0.30, 0.18, 0.55), Color(0.03, 0.036, 0.06, 0.95), 1, 14, 12))
	body_sc.add_child(body_wrap)
	vb.add_child(body_sc)

	var stack := MarginContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_wrap.add_child(stack)

	var p_combat := _build_tab_combat()
	var p_combo := _build_tab_combos()
	var p_step := _build_tab_footsteps()
	var p_foundry := _build_tab_foundry()
	var p_stinger := _build_tab_stingers()
	var p_music := _build_tab_music()
	var p_p8 := _build_tab_innovation()
	for p in [p_combat, p_combo, p_step, p_foundry, p_stinger, p_music, p_p8]:
		stack.add_child(p)
		_tab_panels.append(p)
	_select_tab(0)

	# Live Footer
	var ftr := PanelContainer.new()
	ftr.add_theme_stylebox_override("panel", _make_box(Color(0.45, 0.35, 0.20, 0.6), Color(0.025, 0.03, 0.052, 0.98), 1, 10, 5))
	_footer_lbl = Label.new()
	_footer_lbl.name = "AuditionFooterLabel"
	_footer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer_lbl.add_theme_font_size_override("font_size", 11)
	_footer_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
	_footer_lbl.text = "Voices: 0/48"
	ftr.add_child(_footer_lbl)
	vb.add_child(ftr)

func _build_tab_combat() -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.add_child(_mk_section_lbl("WEAPON × MATERIAL IMPACT SELECTOR"))

	var sel_hb := HBoxContainer.new()
	sel_hb.add_theme_constant_override("separation", 16)
	var w_opt := OptionButton.new()
	w_opt.focus_mode = Control.FOCUS_NONE
	for w in WEAPONS:
		w_opt.add_item(w)
	w_opt.item_selected.connect(func(i: int): _sel_weapon = WEAPONS[i])
	var wl := Label.new(); wl.text = "Weapon:"; sel_hb.add_child(wl); sel_hb.add_child(w_opt)

	var m_opt := OptionButton.new()
	m_opt.focus_mode = Control.FOCUS_NONE
	for mat in MATERIALS:
		m_opt.add_item(mat)
	m_opt.item_selected.connect(func(i: int): _sel_material = MATERIALS[i])
	var ml := Label.new(); ml.text = "Material:"; sel_hb.add_child(ml); sel_hb.add_child(m_opt)

	var il := Label.new(); il.text = "Intensity:"
	_combat_int_sl = HSlider.new()
	_combat_int_sl.min_value = 0.0; _combat_int_sl.max_value = 1.0; _combat_int_sl.step = 0.05; _combat_int_sl.value = 0.75
	_combat_int_sl.custom_minimum_size = Vector2(140, 20); _combat_int_sl.focus_mode = Control.FOCUS_NONE
	var iv := Label.new(); iv.text = "0.75"; iv.custom_minimum_size = Vector2(36, 0)
	_combat_int_sl.value_changed.connect(func(v: float): iv.text = "%.2f" % v)
	sel_hb.add_child(il); sel_hb.add_child(_combat_int_sl); sel_hb.add_child(iv)
	vb.add_child(sel_hb)

	var mod_hb := HBoxContainer.new()
	mod_hb.add_theme_constant_override("separation", 12)
	_cb_crit = CheckBox.new(); _cb_crit.text = "Crit"; _cb_crit.focus_mode = Control.FOCUS_NONE; mod_hb.add_child(_cb_crit)
	_cb_kill = CheckBox.new(); _cb_kill.text = "Kill"; _cb_kill.focus_mode = Control.FOCUS_NONE; mod_hb.add_child(_cb_kill)
	_cb_backstab = CheckBox.new(); _cb_backstab.text = "Backstab"; _cb_backstab.focus_mode = Control.FOCUS_NONE; mod_hb.add_child(_cb_backstab)
	_cb_air = CheckBox.new(); _cb_air.text = "Air Exec"; _cb_air.focus_mode = Control.FOCUS_NONE; mod_hb.add_child(_cb_air)
	_cb_hg = CheckBox.new(); _cb_hg.text = "High Ground"; _cb_hg.focus_mode = Control.FOCUS_NONE; mod_hb.add_child(_cb_hg)
	_cb_offbal = CheckBox.new(); _cb_offbal.text = "Off-Balance"; _cb_offbal.focus_mode = Control.FOCUS_NONE; mod_hb.add_child(_cb_offbal)
	vb.add_child(mod_hb)

	var fire_hit := func(wcat: String, mat: String) -> void:
		if m == null or m.sfx == null:
			return
		var opts := {
			"is_crit": _cb_crit.button_pressed,
			"is_kill": _cb_kill.button_pressed,
			"is_backstab": _cb_backstab.button_pressed,
			"is_air": _cb_air.button_pressed,
			"is_high_ground": _cb_hg.button_pressed,
			"off_balance": _cb_offbal.button_pressed,
			"intensity": _combat_int_sl.value,
			"is_player": true,
		}
		_with_occlusion(func(): m.sfx.play_weapon_hit(wcat, mat, _audition_world_pos(), opts))

	var act_hb := HBoxContainer.new()
	act_hb.add_theme_constant_override("separation", 8)
	var b_wh := _mk_btn("Swing Whoosh", Color("#38bdf8"), Color(0.05, 0.12, 0.20, 0.96), Color("#bae6fd"), Vector2(120, 34))
	b_wh.pressed.connect(func():
		if m != null and m.sfx != null:
			_with_occlusion(func(): m.sfx.play_weapon_whoosh(_sel_weapon, _audition_world_pos(), _combat_int_sl.value))
	)
	act_hb.add_child(b_wh)
	var b_ht := _mk_btn("Land Weapon Hit", Color("#f59e0b"), Color(0.22, 0.10, 0.03, 0.96), Color("#fef08a"), Vector2(132, 34))
	b_ht.pressed.connect(func(): fire_hit.call(_sel_weapon, _sel_material))
	act_hb.add_child(b_ht)
	var b_seq := _mk_btn("Swing → Hit (110ms)", Color("#22c55e"), Color(0.05, 0.16, 0.09, 0.96), Color("#bbf7d0"), Vector2(148, 34))
	b_seq.pressed.connect(func():
		if m != null and m.sfx != null:
			_with_occlusion(func(): m.sfx.play_weapon_whoosh(_sel_weapon, _audition_world_pos(), _combat_int_sl.value))
			get_tree().create_timer(0.11).timeout.connect(func():
				if is_instance_valid(self):
					fire_hit.call(_sel_weapon, _sel_material)
			)
	)
	act_hb.add_child(b_seq)
	var b_kick := _mk_btn("Running Kick", Color("#fb923c"), Color(0.18, 0.09, 0.04, 0.96), Color("#fed7aa"), Vector2(110, 34))
	b_kick.pressed.connect(func():
		if m != null and m.sfx != null:
			var sn: float = _combat_int_sl.value
			_with_occlusion(func(): m.sfx.play_kick(sn, 4.0, _audition_world_pos(), sn >= 0.72))
	)
	act_hb.add_child(b_kick)
	var b_par := _mk_btn("Parry", Color("#a855f7"), Color(0.14, 0.06, 0.20, 0.96), Color("#e9d5ff"), Vector2(78, 34))
	b_par.pressed.connect(func():
		if m != null and m.sfx != null:
			m.sfx.play("parry", -4.5)
	)
	act_hb.add_child(b_par)
	var b_blk := _mk_btn("Shield Block", Color("#94a3b8"))
	b_blk.custom_minimum_size = Vector2(96, 34)
	b_blk.pressed.connect(func():
		if m != null and m.sfx != null:
			_with_occlusion(func(): m.sfx.play_at("shield_block", _audition_world_pos(), -5.0))
	)
	act_hb.add_child(b_blk)
	var b_sh := _mk_btn("Shield Shatter", Color("#ef4444"))
	b_sh.custom_minimum_size = Vector2(106, 34)
	b_sh.pressed.connect(func():
		if m != null and m.sfx != null:
			_with_occlusion(func(): m.sfx.play_at("shield_shatter", _audition_world_pos(), -4.5, 1.0, true))
	)
	act_hb.add_child(b_sh)
	var b_vac := _mk_btn("Hit-Stop Vacuum", Color("#f43f5e"))
	b_vac.custom_minimum_size = Vector2(118, 34)
	b_vac.pressed.connect(func():
		if m != null and m.sfx != null:
			m.sfx.play("hitstop_thump", -8.0)
			m.sfx.trigger_hitstop_vacuum(0.055)
	)
	act_hb.add_child(b_vac)
	vb.add_child(act_hb)

	vb.add_child(_mk_section_lbl("QUICK-FIRE 4 × 6 MATRIX"))
	var grid := GridContainer.new()
	grid.columns = MATERIALS.size() + 1
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	grid.add_child(Label.new())
	for mat in MATERIALS:
		var hl := Label.new()
		hl.text = mat
		hl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hl.add_theme_font_size_override("font_size", 11)
		hl.add_theme_color_override("font_color", Color("#94a3b8"))
		grid.add_child(hl)
	for w in WEAPONS:
		var rl := Label.new()
		rl.text = w
		rl.add_theme_font_size_override("font_size", 11)
		rl.add_theme_color_override("font_color", Color("#fde68a"))
		grid.add_child(rl)
		for mat in MATERIALS:
			var cb := _mk_btn("%s→%s" % [w.substr(0, 1), mat.substr(0, 3)], Color("#475569"), Color(0.06, 0.08, 0.13, 0.96), Color("#cbd5e1"), Vector2(0, 30), 11)
			cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var wc: String = w
			var mc: String = mat
			cb.pressed.connect(func(): fire_hit.call(wc, mc))
			grid.add_child(cb)
	vb.add_child(grid)
	return vb

func _build_tab_combos() -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.add_child(_mk_section_lbl("GLINTS & TIMING TELEGRAPHS"))
	var g_hb := HBoxContainer.new()
	g_hb.add_theme_constant_override("separation", 10)
	var b_pg := _mk_btn("✦ Pause Glint", Color("#f59e0b"), Color(0.20, 0.12, 0.03, 0.96), Color("#fef08a"), Vector2(140, 36), 12)
	b_pg.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.play_combo_glint(false))
	g_hb.add_child(b_pg)
	var b_ag := _mk_btn("✧ Air Apex Glint", Color("#38bdf8"), Color(0.05, 0.13, 0.22, 0.96), Color("#bae6fd"), Vector2(150, 36), 12)
	b_ag.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.play_combo_glint(true))
	g_hb.add_child(b_ag)
	var b_em := _mk_btn("✕ Early Miss", Color("#94a3b8"), Color(0.10, 0.10, 0.14, 0.96), Color("#cbd5e1"), Vector2(120, 36), 12)
	b_em.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.play_combo_early_miss())
	g_hb.add_child(b_em)

	var coil_spec := {"key": "loop_combo_coil", "label": "Combo Coil Loop", "bus": "Hero_Combat", "spatial": false, "gain": -14.0}
	var b_coil := _mk_btn("▶ Combo Coil Loop", Color("#f59e0b"))
	b_coil.toggle_mode = true; b_coil.custom_minimum_size = Vector2(150, 36)
	b_coil.set_meta("aud_loop_label", "Combo Coil Loop")
	b_coil.pressed.connect(func(): _toggle_audition_loop(coil_spec, b_coil))
	g_hb.add_child(b_coil)

	var pl_spec := {"key": "loop_anvil_plunge", "label": "Anvil Plunge Loop", "bus": "Hero_Combat", "spatial": false, "gain": -11.0}
	var b_pl := _mk_btn("▶ Anvil Plunge Loop", Color("#ef4444"))
	b_pl.toggle_mode = true; b_pl.custom_minimum_size = Vector2(156, 36)
	b_pl.set_meta("aud_loop_label", "Anvil Plunge Loop")
	b_pl.pressed.connect(func(): _toggle_audition_loop(pl_spec, b_pl))
	g_hb.add_child(b_pl)
	vb.add_child(g_hb)

	vb.add_child(_mk_section_lbl("TORVALD 5 FINISHERS (+ SKYHOOK VARIANTS)"))
	var opt_hb := HBoxContainer.new()
	opt_hb.add_theme_constant_override("separation", 14)
	var grade_btn := CheckButton.new()
	grade_btn.text = "Grade: PERFECT (off = GOOD)"
	grade_btn.button_pressed = true
	grade_btn.focus_mode = Control.FOCUS_NONE
	grade_btn.toggled.connect(func(on: bool): _combo_perfect = on)
	opt_hb.add_child(grade_btn)
	var sl := Label.new(); sl.text = "Shunt Punt Infusion:"; opt_hb.add_child(sl)
	_combo_spell_opt = OptionButton.new(); _combo_spell_opt.focus_mode = Control.FOCUS_NONE
	for sp_id in ["(None)", "fire", "ice", "elec_arc", "wind", "oil"]:
		_combo_spell_opt.add_item(sp_id)
	opt_hb.add_child(_combo_spell_opt)
	vb.add_child(opt_hb)

	var cgrid := GridContainer.new()
	cgrid.columns = 4
	cgrid.add_theme_constant_override("h_separation", 8)
	cgrid.add_theme_constant_override("v_separation", 8)
	for cm in COMBOS:
		var cid: String = str(cm["id"])
		var b := _mk_btn(str(cm["label"]), Color("#d97706"), Color(0.14, 0.08, 0.04, 0.96), Color("#fef08a"), Vector2(0, 42), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func():
			if m == null or m.sfx == null:
				return
			var grade: String = "PERFECT" if _combo_perfect else "GOOD"
			var sp_txt: String = _combo_spell_opt.get_item_text(_combo_spell_opt.selected)
			if sp_txt == "(None)":
				sp_txt = ""
			_with_occlusion(func(): m.sfx.play_combo_finisher(cid, grade, _audition_world_pos(), sp_txt))
		)
		cgrid.add_child(b)
	vb.add_child(cgrid)

	vb.add_child(_mk_section_lbl("D-MINOR PENTATONIC COMBO CHIMES (2 → 7)"))
	var ch_hb := HBoxContainer.new()
	ch_hb.add_theme_constant_override("separation", 8)
	var notes := ["2 · D5", "3 · F5", "4 · G5", "5 · A5", "6 · C6", "7 · D6"]
	for ni in range(notes.size()):
		var cnt: int = ni + 2
		var b := _mk_btn(notes[ni], Color("#eab308"), Color(0.12, 0.10, 0.04, 0.96), Color("#fef08a"), Vector2(96, 36), 12)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.play_combo_chime(cnt))
		ch_hb.add_child(b)
	var b_cas := _mk_btn("▶ Cascade 2→7", Color("#22c55e"), Color(0.05, 0.16, 0.09, 0.96), Color("#bbf7d0"), Vector2(138, 36), 12)
	b_cas.pressed.connect(func():
		for ci in range(6):
			var cc: int = ci + 2
			get_tree().create_timer(float(ci) * 0.14).timeout.connect(func():
				if is_instance_valid(self) and m != null and m.sfx != null:
					m.sfx.play_combo_chime(cc)
			)
	)
	ch_hb.add_child(b_cas)
	vb.add_child(ch_hb)
	return vb

func _build_tab_footsteps() -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.add_child(_mk_section_lbl("HERO FOLEY PROFILE & SPEED"))
	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 12)
	var h_opt := OptionButton.new(); h_opt.focus_mode = Control.FOCUS_NONE
	for h in HEROES:
		h_opt.add_item(str(h["label"]))
	h_opt.item_selected.connect(func(i: int): _sel_hero = str(HEROES[i]["id"]))
	top_hb.add_child(h_opt)
	var il := Label.new(); il.text = "Speed / Intensity:"
	_step_int_sl = HSlider.new()
	_step_int_sl.min_value = 0.0; _step_int_sl.max_value = 1.0; _step_int_sl.step = 0.05; _step_int_sl.value = 0.75
	_step_int_sl.custom_minimum_size = Vector2(180, 20); _step_int_sl.focus_mode = Control.FOCUS_NONE
	var iv := Label.new(); iv.text = "0.75"; iv.custom_minimum_size = Vector2(36, 0)
	_step_int_sl.value_changed.connect(func(v: float): iv.text = "%.2f" % v)
	top_hb.add_child(il); top_hb.add_child(_step_int_sl); top_hb.add_child(iv)
	vb.add_child(top_hb)

	vb.add_child(_mk_section_lbl("7 SURFACES (SINGLE STEP & 4-STEP WALK BURST)"))
	var sgrid := GridContainer.new()
	sgrid.columns = 7
	sgrid.add_theme_constant_override("h_separation", 6)
	sgrid.add_theme_constant_override("v_separation", 6)
	for surf in SURFACES:
		var sf: String = surf
		var bs := _mk_btn(sf, Color("#38bdf8"), Color(0.05, 0.11, 0.18, 0.96), Color("#e0f2fe"), Vector2(0, 38), 11)
		bs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bs.pressed.connect(func():
			if m != null and m.sfx != null:
				_with_occlusion(func(): m.sfx.play_footstep(sf, _sel_hero, _step_int_sl.value, _audition_world_pos(), true))
		)
		sgrid.add_child(bs)
	for surf in SURFACES:
		var sf: String = surf
		var bw := _mk_btn("▶ 4× " + sf.substr(0, 3), Color("#64748b"), Color(0.06, 0.08, 0.13, 0.96), Color("#cbd5e1"), Vector2(0, 28), 10)
		bw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bw.pressed.connect(func():
			var gap: float = lerpf(0.36, 0.21, _step_int_sl.value)
			for si in range(4):
				get_tree().create_timer(float(si) * gap).timeout.connect(func():
					if is_instance_valid(self) and m != null and m.sfx != null:
						_with_occlusion(func(): m.sfx.play_footstep(sf, _sel_hero, _step_int_sl.value, _audition_world_pos(), true))
				)
		)
		sgrid.add_child(bw)
	vb.add_child(sgrid)

	vb.add_child(_mk_section_lbl("JUMPS, LANDINGS & LOCOMOTION"))
	var j_hb := HBoxContainer.new()
	j_hb.add_theme_constant_override("separation", 8)
	var b_jt := _mk_btn("Jump Takeoff", Color("#a855f7"))
	b_jt.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.play("jump_takeoff", -8.0))
	j_hb.add_child(b_jt)
	for ls in [["Land Soft", 0.3], ["Land Med", 1.2], ["Land Heavy", 2.8]]:
		var fh: float = float(ls[1])
		var bl := _mk_btn(str(ls[0]), Color("#f59e0b"))
		bl.pressed.connect(func():
			if m != null and m.sfx != null:
				_with_occlusion(func(): m.sfx.play_landing("STONE", _sel_hero, fh, _audition_world_pos()))
		)
		j_hb.add_child(bl)
	var b_lw := _mk_btn("Land Water", Color("#0ea5e9"))
	b_lw.pressed.connect(func(): if m != null and m.sfx != null: _with_occlusion(func(): m.sfx.play_landing("WATER", _sel_hero, 1.5, _audition_world_pos())))
	j_hb.add_child(b_lw)
	var b_sk := _mk_btn("Sprint Skid", Color("#fb923c"))
	b_sk.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.play("sprint_skid", -9.0))
	j_hb.add_child(b_sk)
	var b_br := _mk_btn("Brute Step", Color("#ef4444"))
	b_br.pressed.connect(func(): if m != null and m.sfx != null: _with_occlusion(func(): m.sfx.play_at("step_brute", _audition_world_pos(), -6.0)))
	j_hb.add_child(b_br)
	vb.add_child(j_hb)

	vb.add_child(_mk_section_lbl("HERO EFFORTS & ENEMY BARKS"))
	var e_hb := HBoxContainer.new()
	e_hb.add_theme_constant_override("separation", 8)
	for ek in [["Effort: Atk", "atk"], ["Effort: Heavy", "hvy"], ["Effort: Hurt", "hurt"]]:
		var kk: String = str(ek[1])
		var be := _mk_btn(str(ek[0]), Color("#22c55e"))
		be.pressed.connect(func(): if m != null and m.sfx != null: _with_occlusion(func(): m.sfx.play_effort(_sel_hero, kk, _audition_world_pos())))
		e_hb.add_child(be)
	for bk in [["Goblin Bark", "GOBLIN"], ["Brute Bellow", "BRUTE"], ["Guard Shout", "GUARD"]]:
		var ak: String = str(bk[1])
		var bb := _mk_btn(str(bk[0]), Color("#f43f5e"))
		bb.pressed.connect(func(): if m != null and m.sfx != null: _with_occlusion(func(): m.sfx.play_enemy_bark(ak, "alert", _audition_world_pos())))
		e_hb.add_child(bb)
	vb.add_child(e_hb)
	return vb

func _build_tab_foundry() -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.add_child(_mk_section_lbl("CONTINUOUS POOLED LOOPS (TOGGLE)"))
	var lgrid := GridContainer.new()
	lgrid.columns = 5
	lgrid.add_theme_constant_override("h_separation", 6)
	lgrid.add_theme_constant_override("v_separation", 6)
	for sp in LOOP_SPECS:
		var spec: Dictionary = sp
		var bl := _mk_btn("▶ " + str(spec["label"]), Color("#0ea5e9"), Color(0.05, 0.11, 0.18, 0.96), Color("#bae6fd"), Vector2(0, 32), 11)
		bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bl.toggle_mode = true
		bl.set_meta("aud_loop_label", str(spec["label"]))
		bl.pressed.connect(func(): _toggle_audition_loop(spec, bl))
		lgrid.add_child(bl)
	vb.add_child(lgrid)

	vb.add_child(_mk_section_lbl("SET-PIECES, TELEGRAPHS, MACHINERY & UN-OVERLOADED CUES"))
	var sgrid := GridContainer.new()
	sgrid.columns = 4
	sgrid.add_theme_constant_override("h_separation", 6)
	sgrid.add_theme_constant_override("v_separation", 6)
	for ck in SETPIECE_CUES:
		var cue_k: String = ck
		var bc := _mk_btn(cue_k, Color("#64748b"), Color(0.07, 0.09, 0.14, 0.96), Color("#e2e8f0"), Vector2(0, 30), 11)
		bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bc.pressed.connect(func():
			if m != null and m.sfx != null:
				_with_occlusion(func(): m.sfx.play_at(cue_k, _audition_world_pos(), -5.0, 1.0, true))
		)
		sgrid.add_child(bc)
	vb.add_child(sgrid)
	return vb

func _build_tab_stingers() -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.add_child(_mk_section_lbl("D-MINOR MUSICAL STINGERS (ALL 11)"))
	var st_grid := GridContainer.new()
	st_grid.columns = 4
	st_grid.add_theme_constant_override("h_separation", 8)
	st_grid.add_theme_constant_override("v_separation", 8)
	for sk in STINGERS:
		var sid: String = sk
		var bs := _mk_btn("🎺 " + sid, Color("#eab308"), Color(0.14, 0.10, 0.04, 0.96), Color("#fef08a"), Vector2(0, 38), 11)
		bs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bs.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.play_stinger(sid))
		st_grid.add_child(bs)
	vb.add_child(st_grid)

	vb.add_child(_mk_section_lbl("UI & FEEDBACK CUES"))
	var ui_grid := GridContainer.new()
	ui_grid.columns = 4
	ui_grid.add_theme_constant_override("h_separation", 8)
	ui_grid.add_theme_constant_override("v_separation", 8)
	for uk in UI_CUES:
		var ucue: String = uk
		var bu := _mk_btn(ucue, Color("#38bdf8"), Color(0.05, 0.11, 0.18, 0.96), Color("#e0f2fe"), Vector2(0, 34), 11)
		bu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bu.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.play(ucue, -6.5, 1.0, true))
		ui_grid.add_child(bu)
	vb.add_child(ui_grid)
	return vb

func _build_tab_music() -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.add_child(_mk_section_lbl("CHAPTER 1–6 STEREO AMBIENCE & REVERB PROFILES"))
	var ch_grid := GridContainer.new()
	ch_grid.columns = 3
	ch_grid.add_theme_constant_override("h_separation", 8)
	ch_grid.add_theme_constant_override("v_separation", 8)
	for ci in range(CHAPTERS.size()):
		var chap_num: int = ci + 1
		var bc := _mk_btn(CHAPTERS[ci], Color("#14b8a6"), Color(0.04, 0.13, 0.14, 0.96), Color("#ccfbf1"), Vector2(0, 36), 12)
		bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bc.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.set_biome_chapter(chap_num))
		ch_grid.add_child(bc)
	vb.add_child(ch_grid)

	vb.add_child(_mk_section_lbl("ADAPTIVE MUSIC STATES (D MINOR)"))
	var m_hb := HBoxContainer.new()
	m_hb.add_theme_constant_override("separation", 8)
	for ms in MUSIC_STATES:
		var st_name: String = ms
		var bm := _mk_btn(st_name, Color("#a855f7"), Color(0.12, 0.06, 0.19, 0.96), Color("#f3e8ff"), Vector2(0, 38), 12)
		bm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bm.pressed.connect(func():
			if m != null and m.sfx != null:
				if st_name != "BOSS_KAEL":
					m.sfx.set_boss_music("")
				m.sfx.set_music_state(st_name, _music_int_sl.value)
				_refresh_footer()
		)
		m_hb.add_child(bm)
	vb.add_child(m_hb)

	var int_hb := HBoxContainer.new()
	int_hb.add_theme_constant_override("separation", 12)
	var il := Label.new(); il.text = "Music Intensity:"
	_music_int_sl = HSlider.new()
	_music_int_sl.min_value = 0.0; _music_int_sl.max_value = 1.0; _music_int_sl.step = 0.05; _music_int_sl.value = 0.5
	_music_int_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _music_int_sl.focus_mode = Control.FOCUS_NONE
	var iv := Label.new(); iv.text = "0.50"; iv.custom_minimum_size = Vector2(36, 0)
	_music_int_sl.value_changed.connect(func(v: float):
		iv.text = "%.2f" % v
		if m != null and m.sfx != null:
			var md: Variant = m.sfx.get("music_director")
			if md != null and is_instance_valid(md) and md.has_method("set_intensity"):
				md.call("set_intensity", v)
	)
	int_hb.add_child(il); int_hb.add_child(_music_int_sl); int_hb.add_child(iv)
	vb.add_child(int_hb)

	vb.add_child(_mk_section_lbl("DSP BUS INSPECTOR (FOCUS, PAUSE MUFFLE & ACCESSIBILITY)"))
	var dsp_hb := HBoxContainer.new()
	dsp_hb.add_theme_constant_override("separation", 14)
	_focus_btn = CheckButton.new(); _focus_btn.text = "Crucible Focus"; _focus_btn.focus_mode = Control.FOCUS_NONE
	_focus_btn.toggled.connect(func(on: bool):
		var val: float = 1.0 if on else 0.0
		if _focus_slider != null: _focus_slider.set_value_no_signal(val)
		if m != null and m.sfx != null: m.sfx.set_focus_blend(val)
	)
	dsp_hb.add_child(_focus_btn)
	_focus_slider = HSlider.new()
	_focus_slider.min_value = 0.0; _focus_slider.max_value = 1.0; _focus_slider.step = 0.05; _focus_slider.value = 0.0
	_focus_slider.custom_minimum_size = Vector2(120, 20); _focus_slider.focus_mode = Control.FOCUS_NONE
	_focus_slider.value_changed.connect(func(v: float):
		if _focus_btn != null: _focus_btn.set_pressed_no_signal(v >= 0.5)
		if m != null and m.sfx != null: m.sfx.set_focus_blend(v)
	)
	dsp_hb.add_child(_focus_slider)
	_muffle_btn = CheckButton.new(); _muffle_btn.text = "Pause Muffle"; _muffle_btn.focus_mode = Control.FOCUS_NONE
	_muffle_btn.toggled.connect(func(on: bool):
		if m != null and m.sfx != null: m.sfx.set_paused_muffle(on)
	)
	dsp_hb.add_child(_muffle_btn)

	_dr_opt = OptionButton.new(); _dr_opt.focus_mode = Control.FOCUS_NONE
	_dr_opt.add_item("Cinema"); _dr_opt.add_item("Standard"); _dr_opt.add_item("Night Mode")
	_dr_opt.select(1)
	var dr_keys := ["CINEMA", "STANDARD", "NIGHT"]
	_dr_opt.item_selected.connect(func(i: int):
		if m != null and m.sfx != null:
			m.sfx.set_dynamic_range(dr_keys[i])
			_refresh_footer()
	)
	dsp_hb.add_child(_dr_opt)
	_mono_btn = CheckButton.new(); _mono_btn.text = "Mono"; _mono_btn.focus_mode = Control.FOCUS_NONE
	_mono_btn.toggled.connect(func(on: bool): if m != null and m.sfx != null: m.sfx.set_mono_downmix(on))
	dsp_hb.add_child(_mono_btn)
	_glint_btn = CheckButton.new(); _glint_btn.text = "Glint +3dB"; _glint_btn.focus_mode = Control.FOCUS_NONE
	_glint_btn.toggled.connect(func(on: bool): if m != null and m.sfx != null: m.sfx.set_glint_boost(on))
	dsp_hb.add_child(_glint_btn)
	vb.add_child(dsp_hb)
	return vb

func _build_tab_innovation() -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)

	# 1) Pre-Baked Real-World Convolution Tails (blast/steel/horn/early × Ch. 1–6)
	vb.add_child(_mk_section_lbl("PRE-BAKED CONVOLUTION TAILS (BLAST / STEEL / HORN / EARLY × CH. 1–6)"))
	var t_grid := GridContainer.new()
	t_grid.columns = 7
	t_grid.add_theme_constant_override("h_separation", 6)
	t_grid.add_theme_constant_override("v_separation", 5)
	for fam_spec in [["blast", "Blast", Color("#f97316")], ["steel", "Steel", Color("#38bdf8")], ["horn", "Horn", Color("#eab308")], ["early", "Early ER", Color("#22c55e")]]:
		var fam_id: String = str(fam_spec[0])
		var fam_lbl := Label.new()
		fam_lbl.text = str(fam_spec[1])
		fam_lbl.add_theme_font_size_override("font_size", 11)
		fam_lbl.add_theme_color_override("font_color", fam_spec[2] as Color)
		t_grid.add_child(fam_lbl)
		for ch_i in range(1, 7):
			var ch_num: int = ch_i
			var bt := _mk_btn("Ch.%d" % ch_num, fam_spec[2] as Color, Color(0.06, 0.08, 0.13, 0.96), Color("#e2e8f0"), Vector2(0, 26), 11)
			bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bt.pressed.connect(func():
				if m != null and m.sfx != null:
					m.sfx.play_tail_preview(fam_id, ch_num, 0.0)
			)
			t_grid.add_child(bt)
	vb.add_child(t_grid)

	# 2) 4 Surface Boulder Loops (Toggleable)
	vb.add_child(_mk_section_lbl("4 SURFACE BOULDER LOOPS (TOGGLE)"))
	var b_hb := HBoxContainer.new()
	b_hb.add_theme_constant_override("separation", 8)
	var b_specs := [
		{"key": "loop_boulder_stone", "label": "Boulder: Stone", "bus": "World_SFX", "spatial": true, "gain": -10.5},
		{"key": "loop_boulder_ice", "label": "Boulder: Ice", "bus": "World_SFX", "spatial": true, "gain": -10.5},
		{"key": "loop_boulder_metal", "label": "Boulder: Metal", "bus": "World_SFX", "spatial": true, "gain": -10.5},
		{"key": "loop_boulder_water", "label": "Boulder: Water", "bus": "World_SFX", "spatial": true, "gain": -10.5},
	]
	for bsp in b_specs:
		var spec_d: Dictionary = bsp
		var bb := _mk_btn("▶ " + str(spec_d["label"]), Color("#0ea5e9"), Color(0.05, 0.11, 0.18, 0.96), Color("#bae6fd"), Vector2(0, 30), 11)
		bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bb.toggle_mode = true
		bb.set_meta("aud_loop_label", str(spec_d["label"]))
		bb.pressed.connect(func(): _toggle_audition_loop(spec_d, bb))
		b_hb.add_child(bb)
	vb.add_child(b_hb)

	# 3) Doppler Pass-By, Dash Whip, Door-Spill & Time-Warp
	vb.add_child(_mk_section_lbl("DOPPLER PASS-BY, DASH WHIP, DOOR-SPILL & TIME-WARP"))
	var fx_hb := HBoxContainer.new()
	fx_hb.add_theme_constant_override("separation", 6)
	for ck_spec in [["passby_heavy", "Pass-By Heavy", Color("#fb923c")], ["passby_bolt", "Pass-By Bolt", Color("#38bdf8")], ["dash_whip", "Dash Whip", Color("#a855f7")]]:
		var cue_k: String = str(ck_spec[0])
		var bc := _mk_btn(str(ck_spec[1]), ck_spec[2] as Color, Color(0.08, 0.10, 0.16, 0.96), Color("#e2e8f0"), Vector2(0, 30), 11)
		bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bc.pressed.connect(func():
			if m != null and m.sfx != null:
				_with_occlusion(func(): m.sfx.play_cue(cue_k, _audition_world_pos(), {"spatial": cue_k != "dash_whip"}))
		)
		fx_hb.add_child(bc)
	var b_do := _mk_btn("Door-Spill Open", Color("#22c55e"), Color(0.05, 0.14, 0.09, 0.96), Color("#bbf7d0"), Vector2(0, 30), 11)
	b_do.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_do.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.trigger_door_spill(_audition_world_pos(), true))
	fx_hb.add_child(b_do)
	var b_dc := _mk_btn("Door-Spill Close", Color("#14b8a6"), Color(0.04, 0.12, 0.13, 0.96), Color("#ccfbf1"), Vector2(0, 30), 11)
	b_dc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_dc.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.trigger_door_spill(_audition_world_pos(), false))
	fx_hb.add_child(b_dc)
	var b_twc := _mk_btn("Time-Warp 0.42s", Color("#f59e0b"), Color(0.16, 0.10, 0.03, 0.96), Color("#fef08a"), Vector2(0, 30), 11)
	b_twc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_twc.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.trigger_time_warp(0.42, 920.0))
	fx_hb.add_child(b_twc)
	var b_twd := _mk_btn("Death Warp 0.65s", Color("#ef4444"), Color(0.18, 0.05, 0.06, 0.96), Color("#fecaca"), Vector2(0, 30), 11)
	b_twd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_twd.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.trigger_time_warp(0.65, 580.0))
	fx_hb.add_child(b_twd)
	vb.add_child(fx_hb)

	# 4) Low-HP Visceral Blend
	var hp_hb := HBoxContainer.new()
	hp_hb.add_theme_constant_override("separation", 10)
	var hp_lbl := Label.new()
	hp_lbl.text = "Low-HP Visceral Blend (0..1):"
	hp_lbl.add_theme_font_size_override("font_size", 12)
	hp_lbl.add_theme_color_override("font_color", Color("#fca5a5"))
	hp_hb.add_child(hp_lbl)
	_low_hp_sl = HSlider.new()
	_low_hp_sl.name = "AuditionLowHpSlider"
	_low_hp_sl.min_value = 0.0; _low_hp_sl.max_value = 1.0; _low_hp_sl.step = 0.05; _low_hp_sl.value = 0.0
	_low_hp_sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _low_hp_sl.focus_mode = Control.FOCUS_NONE
	_low_hp_val = Label.new()
	_low_hp_val.text = "0.00"; _low_hp_val.custom_minimum_size = Vector2(40, 0)
	_low_hp_sl.value_changed.connect(func(v: float):
		_low_hp_val.text = "%.2f" % v
		if m != null and m.sfx != null:
			m.sfx.set_low_hp_blend(v)
	)
	hp_hb.add_child(_low_hp_sl)
	hp_hb.add_child(_low_hp_val)
	var b_hpr := _mk_btn("Reset HP Blend", Color("#94a3b8"), Color(0.09, 0.10, 0.14, 0.96), Color("#cbd5e1"), Vector2(114, 24), 10)
	b_hpr.pressed.connect(func():
		_low_hp_sl.value = 0.0
	)
	hp_hb.add_child(b_hpr)
	vb.add_child(hp_hb)

	# 5) All 5 Stylized Voice Emblems
	vb.add_child(_mk_section_lbl("STYLIZED VOICE EMBLEMS (0% AI TTS)"))
	var em_hb := HBoxContainer.new()
	em_hb.add_theme_constant_override("separation", 8)
	for spk in [["torvald", "Torvald"], ["nyx", "Nyx"], ["vesper", "Vesper"], ["seraphina", "Seraphina"], ["malakor", "Malakor (Boss)"], ["kael", "Kael (Boss)"]]:
		var sid: String = str(spk[0])
		var be := _mk_btn(str(spk[1]), Color("#c084fc"), Color(0.12, 0.07, 0.18, 0.96), Color("#f3e8ff"), Vector2(0, 30), 11)
		be.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		be.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.play_voice_emblem(sid))
		em_hb.add_child(be)
	vb.add_child(em_hb)

	# 6) Chain Escalation (2..7) & Spectral Sidechain Test
	vb.add_child(_mk_section_lbl("CHAIN ESCALATION (2 → 7) & SPECTRAL 1–4 KHZ SIDECHAIN"))
	var ch_hb := HBoxContainer.new()
	ch_hb.add_theme_constant_override("separation", 6)
	for cnt_i in range(2, 8):
		var cc: int = cnt_i
		var bc := _mk_btn("Chain ×%d" % cc, Color("#eab308"), Color(0.12, 0.10, 0.04, 0.96), Color("#fef08a"), Vector2(0, 30), 11)
		bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bc.pressed.connect(func():
			if m != null and m.sfx != null:
				_with_occlusion(func(): m.sfx.play_chain_escalation(cc, _audition_world_pos(), clampf(float(cc) / 7.0, 0.3, 1.0)))
		)
		ch_hb.add_child(bc)
	var b_cas := _mk_btn("▶ 2→7", Color("#22c55e"), Color(0.05, 0.16, 0.09, 0.96), Color("#bbf7d0"), Vector2(68, 30), 11)
	b_cas.pressed.connect(func():
		for ci in range(6):
			var cc: int = ci + 2
			get_tree().create_timer(float(ci) * 0.16).timeout.connect(func():
				if is_instance_valid(self) and m != null and m.sfx != null:
					_with_occlusion(func(): m.sfx.play_chain_escalation(cc, _audition_world_pos(), clampf(float(cc) / 7.0, 0.3, 1.0)))
			)
	)
	ch_hb.add_child(b_cas)
	var b_scg := _mk_btn("COMBAT + Glint", Color("#f59e0b"), Color(0.18, 0.10, 0.03, 0.96), Color("#fef08a"), Vector2(118, 30), 11)
	b_scg.pressed.connect(func():
		if m != null and m.sfx != null:
			m.sfx.set_music_state("COMBAT", 0.85)
			get_tree().create_timer(0.45).timeout.connect(func():
				if is_instance_valid(self) and m != null and m.sfx != null:
					m.sfx.play_combo_glint(false)
			)
	)
	ch_hb.add_child(b_scg)
	var b_sch := _mk_btn("COMBAT + Horn", Color("#ef4444"), Color(0.18, 0.05, 0.06, 0.96), Color("#fecaca"), Vector2(118, 30), 11)
	b_sch.pressed.connect(func():
		if m != null and m.sfx != null:
			m.sfx.set_music_state("COMBAT", 0.85)
			get_tree().create_timer(0.45).timeout.connect(func():
				if is_instance_valid(self) and m != null and m.sfx != null:
					_with_occlusion(func(): m.sfx.play_cue("brute_horn", _audition_world_pos(), {"spatial": true}))
			)
	)
	ch_hb.add_child(b_sch)
	var b_sil := _mk_btn("Silence", Color("#64748b"), Color(0.08, 0.09, 0.13, 0.96), Color("#cbd5e1"), Vector2(68, 30), 11)
	b_sil.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.set_music_state("SILENT", 0.0))
	ch_hb.add_child(b_sil)
	vb.add_child(ch_hb)

	# 7) Per-Biome EXPLORE Motif Selector (Ch. 1–6)
	vb.add_child(_mk_section_lbl("PER-BIOME EXPLORE MOTIF CROSSFADE (CH. 1–6)"))
	var ex_hb := HBoxContainer.new()
	ex_hb.add_theme_constant_override("separation", 6)
	for ci in range(CHAPTERS.size()):
		var ch_num: int = ci + 1
		var bx := _mk_btn(CHAPTERS[ci], Color("#14b8a6"), Color(0.04, 0.13, 0.14, 0.96), Color("#ccfbf1"), Vector2(0, 30), 10)
		bx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bx.pressed.connect(func():
			if m != null and m.sfx != null:
				m.sfx.set_boss_music("")
				m.sfx.set_music_state("EXPLORE", 0.5)
				m.sfx.set_biome_chapter(ch_num)
				_refresh_footer()
		)
		ex_hb.add_child(bx)
	vb.add_child(ex_hb)

	# 8) A9 Crucible Acoustics Quick Preview (keeps existing 7-tab layout intact)
	vb.add_child(_mk_section_lbl("A9 CRUCIBLE ACOUSTICS (GRATES, FOUNDRY, SPELLS, BOSS KAEL & ZONES)"))
	var a9_cues_hb := HBoxContainer.new()
	a9_cues_hb.add_theme_constant_override("separation", 6)
	var b_sg := _mk_btn("step_grate", Color("#38bdf8"), Color(0.05, 0.11, 0.18, 0.96), Color("#e0f2fe"), Vector2(0, 28), 11)
	b_sg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_sg.pressed.connect(func(): if m != null and m.sfx != null: _with_occlusion(func(): m.sfx.play_footstep("GRATE", _sel_hero, 0.75, _audition_world_pos(), true)))
	a9_cues_hb.add_child(b_sg)
	var b_lg := _mk_btn("land_grate", Color("#0ea5e9"), Color(0.05, 0.11, 0.18, 0.96), Color("#e0f2fe"), Vector2(0, 28), 11)
	b_lg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_lg.pressed.connect(func(): if m != null and m.sfx != null: _with_occlusion(func(): m.sfx.play_landing("GRATE", _sel_hero, 1.5, _audition_world_pos())))
	a9_cues_hb.add_child(b_lg)
	var b_wb := _mk_btn("warplate_bell_toll", Color("#f59e0b"), Color(0.16, 0.10, 0.03, 0.96), Color("#fef08a"), Vector2(0, 28), 11)
	b_wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_wb.pressed.connect(func(): if m != null and m.sfx != null: _with_occlusion(func(): m.sfx.play_at("warplate_bell_toll", _audition_world_pos(), -4.5, 1.0, true)))
	a9_cues_hb.add_child(b_wb)
	var b_kr := _mk_btn("kael_phase2_roar", Color("#ef4444"), Color(0.18, 0.05, 0.06, 0.96), Color("#fecaca"), Vector2(0, 28), 11)
	b_kr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_kr.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.play_cue("kael_phase2_roar", Vector2.ZERO, {"spatial": false, "force": true}))
	a9_cues_hb.add_child(b_kr)
	var b_ps := _mk_btn("spell_phase_swap", Color("#c084fc"), Color(0.12, 0.07, 0.18, 0.96), Color("#f3e8ff"), Vector2(0, 28), 11)
	b_ps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_ps.pressed.connect(func(): if m != null and m.sfx != null: _with_occlusion(func(): m.sfx.play_spell_cast("h_nyx_2", _audition_world_pos())))
	a9_cues_hb.add_child(b_ps)
	vb.add_child(a9_cues_hb)

	var a9_mus_hb := HBoxContainer.new()
	a9_mus_hb.add_theme_constant_override("separation", 6)
	var b_kp1 := _mk_btn("BOSS_KAEL P1", Color("#dc2626"), Color(0.18, 0.05, 0.06, 0.96), Color("#fecaca"), Vector2(0, 28), 11)
	b_kp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_kp1.pressed.connect(func():
		if m != null and m.sfx != null:
			m.sfx.set_boss_music("kael", 1)
			_refresh_footer()
	)
	a9_mus_hb.add_child(b_kp1)
	var b_kp2 := _mk_btn("BOSS_KAEL P2", Color("#b91c1c"), Color(0.24, 0.04, 0.06, 0.96), Color("#fee2e2"), Vector2(0, 28), 11)
	b_kp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_kp2.pressed.connect(func():
		if m != null and m.sfx != null:
			m.sfx.set_boss_music("kael", 2)
			_refresh_footer()
	)
	a9_mus_hb.add_child(b_kp2)
	var b_kclr := _mk_btn("Clear Boss", Color("#64748b"), Color(0.08, 0.09, 0.13, 0.96), Color("#cbd5e1"), Vector2(0, 28), 11)
	b_kclr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_kclr.pressed.connect(func():
		if m != null and m.sfx != null:
			m.sfx.set_boss_music("")
			_refresh_footer()
	)
	a9_mus_hb.add_child(b_kclr)
	var b_c5 := _mk_btn("Ch.5 Combat Stem", Color("#f97316"), Color(0.18, 0.09, 0.03, 0.96), Color("#ffedd5"), Vector2(0, 28), 11)
	b_c5.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_c5.pressed.connect(func():
		if m != null and m.sfx != null:
			m.sfx.set_boss_music("")
			m.sfx.set_biome_chapter(5)
			m.sfx.set_music_state("COMBAT", 0.8)
			_refresh_footer()
	)
	a9_mus_hb.add_child(b_c5)
	vb.add_child(a9_mus_hb)

	var a9_zone_hb := HBoxContainer.new()
	a9_zone_hb.add_theme_constant_override("separation", 6)
	for z_spec in [
		["", "Zone: Default"],
		["CATHEDRAL_NAVE", "Nave"],
		["TIGHT_GROTTO", "Grotto"],
		["WET_CISTERN", "Cistern"],
		["OPEN_CALDERA", "Caldera"],
		["STONE_CHAMBER", "Chamber"],
	]:
		var z_id: String = str(z_spec[0])
		var bz := _mk_btn(str(z_spec[1]), Color("#22c55e"), Color(0.05, 0.13, 0.09, 0.96), Color("#dcfce7"), Vector2(0, 26), 10)
		bz.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bz.pressed.connect(func(): if m != null and m.sfx != null: m.sfx.set_acoustic_zone(z_id))
		a9_zone_hb.add_child(bz)
	vb.add_child(a9_zone_hb)
	return vb
