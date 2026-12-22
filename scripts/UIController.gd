extends RefCounted
class_name UIController

## Kinetic Crucible — HUD Chrome, Theme, Hover Inspector, Context Menu & All Modals
## Extracted cleanly from Main.gd so UI polish and layout iteration stay isolated from gameplay.

const RelicSys = preload("res://scripts/RelicSystem.gd")
const KineticPhys = preload("res://scripts/KineticPhysics.gd")
const GothicFrame = preload("res://scripts/GothicFrameOverlay.gd")
const IconBank = preload("res://scripts/IconBank.gd")
const LivePortraitScript = preload("res://scripts/LivePortrait3D.gd")
const MapSchemaScript = preload("res://scripts/MapSchema.gd")
const ProgressionSys = preload("res://scripts/ProgressionSystem.gd")

const PORTRAIT_BEZEL_PATH: String = "res://art/ui/hud_portrait_bezel.png"
const SLOT_9SLICE_PATH: String = "res://art/ui/hud_slot_frame_9slice.png"
const SLOT_9SLICE_PATCH: int = 20

static var _portrait_bezel_tex: Texture2D = null
static var _portrait_bezel_checked: bool = false
static var _slot_9slice_tex: Texture2D = null
static var _slot_9slice_checked: bool = false

static func _get_portrait_bezel_tex() -> Texture2D:
	if not _portrait_bezel_checked:
		_portrait_bezel_checked = true
		if ResourceLoader.exists(PORTRAIT_BEZEL_PATH):
			var loaded: Resource = ResourceLoader.load(PORTRAIT_BEZEL_PATH)
			if loaded is Texture2D:
				_portrait_bezel_tex = loaded as Texture2D
	return _portrait_bezel_tex

static func _get_slot_9slice_tex() -> Texture2D:
	if not _slot_9slice_checked:
		_slot_9slice_checked = true
		if ResourceLoader.exists(SLOT_9SLICE_PATH):
			var loaded: Resource = ResourceLoader.load(SLOT_9SLICE_PATH)
			if loaded is Texture2D:
				_slot_9slice_tex = loaded as Texture2D
	return _slot_9slice_tex

func _attach_slot_frame_9slice(btn: Control, tint: Color = Color(0.92, 0.86, 0.74, 0.76)) -> void:
	if btn == null:
		return
	var tex: Texture2D = _get_slot_9slice_tex()
	if tex == null:
		return
	var np := NinePatchRect.new()
	np.name = "SlotFrame9Slice"
	np.texture = tex
	np.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	np.set_anchors_preset(Control.PRESET_FULL_RECT)
	np.mouse_filter = Control.MOUSE_FILTER_IGNORE
	np.draw_center = false
	np.patch_margin_left = SLOT_9SLICE_PATCH
	np.patch_margin_right = SLOT_9SLICE_PATCH
	np.patch_margin_top = SLOT_9SLICE_PATCH
	np.patch_margin_bottom = SLOT_9SLICE_PATCH
	np.modulate = tint
	btn.add_child(np)

var m: Node2D
var _intro_pan_root: Control = null
var _intro_title_lbl: Label = null
var _intro_sub_lbl: Label = null
var _intro_pan_tween: Tween = null
var _hero_portrait_rect: TextureRect = null
var live_portrait: LivePortrait3D = null
var _hero_portrait_hid: String = ""
var _painted_portrait_mat: ShaderMaterial = null
var _live_portrait_mounted: bool = false
var _pp_time: float = 0.0
var _pp_vitality: float = 1.0
var _pp_fire_glow: float = 0.0
var _pp_slow_mo: float = 0.0
var _pp_stealth: float = 0.0
var _pp_hit_flash: float = 0.0
var _pp_cur_vitality: float = 1.0
var _pp_cur_fire_glow: float = 0.0
var _pp_cur_slow_mo: float = 0.0
var _pp_cur_stealth: float = 0.0
var _portrait_frame_panel: PanelContainer = null
var _portrait_frame_sb: StyleBoxFlat = null
var _portrait_combo_lbl: Label = null
var _combo_border_phase: String = ""
var _combo_border_timer: float = 0.0
var _combo_lbl_timer: float = 0.0
var _portrait_frame_pop: float = 1.0
var _portrait_stealth_border_active: bool = false
var lbl_footing_status: Label = null
var lbl_high_ground: Label = null
var lbl_flume_flash: Label = null
var _tactical_status_row: HBoxContainer = null
var _flume_flash_panel: PanelContainer = null
var _boss_rim: ColorRect = null
var _boss_bg: ColorRect = null
var _boss_bar_fill_max_w: float = 416.0
var _updating_boss_bar: bool = false
const _HP_BAR_INNER_W: float = 280.0
const _FOCUS_BAR_INNER_W: float = 180.0
const _DASH_BAR_INNER_W: float = 90.0
var _boss_vp_connected: bool = false
var _pause_muffle_active: bool = false
var _title_open: bool = false
var _title_scrim: ColorRect = null
var _title_hud_hidden: bool = false

func _init(host: Node2D) -> void:
	m = host

func clear_pause_muffle(play_close_sfx: bool = false) -> void:
	if not _pause_muffle_active:
		return
	_pause_muffle_active = false
	if m != null and m.sfx != null:
		m.sfx.set_paused_muffle(false)
		if play_close_sfx:
			m.sfx.play("ui_modal_close", -8.0)

func _wire_btn_audio(btn: BaseButton, is_confirm: bool = false, is_cancel: bool = false, play_on_press: bool = true) -> void:
	if btn == null:
		return
	btn.mouse_entered.connect(func():
		if m != null and m.sfx != null:
			m.sfx.play("ui_hover", -14.0)
	)
	if play_on_press:
		var cue: String = "ui_cancel" if is_cancel else ("ui_confirm" if is_confirm else "ui_click")
		var db: float = -7.5 if is_cancel else (-6.5 if is_confirm else -8.0)
		btn.pressed.connect(func():
			if m != null and m.sfx != null:
				m.sfx.play(cue, db)
		)

static func _pct_to_db(pct: float) -> float:
	var p: float = clampf(pct, 0.0, 100.0)
	if p <= 0.5:
		return -80.0
	return clampf(linear_to_db(p / 100.0), -40.0, 0.0)

static func _db_to_pct(db: float) -> float:
	if db <= -45.0:
		return 0.0
	return clampf(db_to_linear(db) * 100.0, 0.0, 100.0)

static func _fmt_vol_pct(pct: float) -> String:
	return "MUTE" if pct <= 0.5 else "%d%%" % int(round(pct))

# ------------------------------------------------------------------------------
# Theme & Card Styling
# ------------------------------------------------------------------------------

func make_card_style(border_col: Color, bg_col: Color, border_w: int) -> StyleBoxFlat:
	# Forged dark-obsidian & hammered-bronze Gothic bevel card style
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.border_width_left = border_w
	sb.border_width_right = border_w
	sb.border_width_top = border_w
	sb.border_width_bottom = maxi(border_w, border_w + 1)
	sb.border_blend = true
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(0.0, 0.0, 0.01, 0.78)
	sb.shadow_size = 9
	sb.shadow_offset = Vector2(0, 4)
	return sb

func _attach_filigree(panel: Control, gold_col: Color = Color("#c89b44"), show_crest: bool = true, c_len: float = 12.0) -> void:
	if panel == null:
		return
	var ov := GothicFrame.new()
	ov.setup_filigree(gold_col, show_crest, c_len)
	panel.add_child(ov)

func _short_spell_label(full_name: String) -> String:
	# Clean readable dark-fantasy short titles so hotbar medallions NEVER truncate mid-word!
	match full_name:
		"Arc Conduit": return "Arc Bolt"
		"Conjure Prism": return "Prism"
		"Kinetic Grapple": return "Grapple"
		"Frost Runway": return "Frost Run"
		"Vitriol Splash": return "Vitriol"
		"Granite Drop": return "Boulder"
		"Lodestone Surge": return "Lodestone"
		"Stasis Lock": return "Stasis"
		"Spark Snap": return "Ignite"
		"Gale Push": return "Gale"
		"Tidepool": return "Tidepool"
		"Fume Bomb": return "Fume"
		"Ash Smoke": return "Smoke"
		"Void Snuff": return "Snuff"
		"Oil Flask": return "Oil Flask"
		"Water Flask": return "Water"
		"Acid Flask": return "Acid"
		"Smoke Bomb": return "Smoke"
		"Seismic Stomp": return "Stomp"
		"Iron Chain-Yank": return "Chain-Yank"
		"Bull-Charge Ram": return "Bull Ram"
		"Siege Warcry": return "Warcry"
		_:
			if full_name.length() <= 10:
				return full_name
			var parts := full_name.split(" ")
			return parts[0].left(10) if parts.size() > 0 else full_name.left(10)

func make_aaa_theme() -> Theme:
	var th := Theme.new()
	if m.fantasy_font != null:
		th.default_font = m.fantasy_font
	var tip_sb := StyleBoxFlat.new()
	tip_sb.bg_color = Color(0.048, 0.042, 0.052, 0.97)
	tip_sb.border_color = Color("#b88a3c")
	tip_sb.border_width_left = 1
	tip_sb.border_width_right = 1
	tip_sb.border_width_top = 1
	tip_sb.border_width_bottom = 1
	tip_sb.corner_radius_top_left = 4
	tip_sb.corner_radius_top_right = 4
	tip_sb.corner_radius_bottom_left = 4
	tip_sb.corner_radius_bottom_right = 4
	tip_sb.content_margin_left = 12
	tip_sb.content_margin_right = 12
	tip_sb.content_margin_top = 8
	tip_sb.content_margin_bottom = 8
	tip_sb.shadow_color = Color(0, 0, 0, 0.78)
	tip_sb.shadow_size = 10
	th.set_stylebox("panel", "TooltipPanel", tip_sb)
	th.set_font_size("font_size", "TooltipLabel", 12)
	th.set_color("font_color", "TooltipLabel", Color("#f3ead8"))

	var btn_n: StyleBox = GothicFrame.make_forged_button_style("normal", Color.WHITE, 12, 5)
	var btn_h: StyleBox = GothicFrame.make_forged_button_style("hover", Color.WHITE, 12, 5)
	var btn_p: StyleBox = GothicFrame.make_forged_button_style("pressed", Color.WHITE, 12, 5)
	th.set_stylebox("normal", "Button", btn_n)
	th.set_stylebox("hover", "Button", btn_h)
	th.set_stylebox("pressed", "Button", btn_p)
	th.set_color("font_color", "Button", Color("#e2e8f0"))
	th.set_color("font_hover_color", "Button", Color("#fef08a"))
	th.set_color("font_pressed_color", "Button", Color("#fef9c3"))
	th.set_color("font_outline_color", "Button", Color("#090b10"))
	th.set_constant("outline_size", "Button", 2)
	# Keep compact CheckButton toggles & OptionButton dropdowns crisp without oversized 9-slice button rails.
	var ctl_n := make_card_style(Color("#5a4a30"), Color(0.075, 0.082, 0.115, 0.92), 1)
	ctl_n.content_margin_left = 8
	ctl_n.content_margin_right = 8
	ctl_n.content_margin_top = 4
	ctl_n.content_margin_bottom = 4
	var ctl_h := make_card_style(Color("#c89b44"), Color(0.125, 0.122, 0.145, 0.96), 1)
	ctl_h.content_margin_left = 8
	ctl_h.content_margin_right = 8
	ctl_h.content_margin_top = 4
	ctl_h.content_margin_bottom = 4
	var ctl_p := make_card_style(Color("#f0c96c"), Color(0.055, 0.062, 0.090, 0.98), 1)
	ctl_p.content_margin_left = 8
	ctl_p.content_margin_right = 8
	ctl_p.content_margin_top = 4
	ctl_p.content_margin_bottom = 4
	for cls_nm in ["CheckButton", "OptionButton"]:
		th.set_stylebox("normal", cls_nm, ctl_n)
		th.set_stylebox("hover", cls_nm, ctl_h)
		th.set_stylebox("pressed", cls_nm, ctl_p)
		th.set_stylebox("hover_pressed", cls_nm, ctl_h)
	return th

func toggle_clip_mode() -> void:
	m.clip_mode = not m.clip_mode
	for ctrl in m.hud_chrome_nodes:
		if ctrl != null and is_instance_valid(ctrl):
			ctrl.visible = not m.clip_mode
	if m.btn_clip != null and is_instance_valid(m.btn_clip):
		m.btn_clip.text = "📷 Clip*" if m.clip_mode else "📷"
	if m.clip_mode:
		m._spawn_popup(m.player_ent["pos"], "📷 CLIP MODE ON (F10 to restore HUD)", Color("#fef08a"))
	else:
		m._log("📷 Clip Mode OFF — HUD restored.")

# ------------------------------------------------------------------------------
# HUD Construction & Live Refresh
# ------------------------------------------------------------------------------

func make_accent_card_style(accent_col: Color, bg_col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = accent_col
	sb.border_width_left = 4
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 6
	sb.corner_radius_bottom_right = 8
	sb.content_margin_left = 20
	sb.content_margin_right = 18
	sb.content_margin_top = 18
	sb.content_margin_bottom = 16
	sb.shadow_color = Color(0, 0, 0, 0.65)
	sb.shadow_size = 8
	sb.shadow_offset = Vector2(0, 4)
	return sb

var _verb_chips: Dictionary = {} # "melee"|"kick"|"dash"|"lure" -> { "btn": Button, "curtain": ColorRect, "cd_lbl": Label, "max_cd": float }
var _hp_trail_fill: ColorRect = null
var _hp_ward_fill: ColorRect = null
var _dash_bar_fill: ColorRect = null
var _hp_gauge_mat: ShaderMaterial = null
var _focus_gauge_mat: ShaderMaterial = null
var _dash_gauge_mat: ShaderMaterial = null
var _boss_trail_fill: ColorRect = null
var _boss_gauge_mat: ShaderMaterial = null
var _passive_icon_rect: TextureRect = null
var _btn_level_up: Button = null
var _btn_level_up_sb: StyleBoxFlat = null

func _strip_leading_emoji(s: String) -> String:
	# Strips leading non-ASCII emoji prefixes (e.g. "🌉 Timber!", "🕯 Lights Out", "⚔ Kaelen") so zero Windows emoji appear in Gothic HUD panels!
	var i: int = 0
	var n: int = s.length()
	while i < n:
		var cp: int = s.unicode_at(i)
		# Keep standard ASCII letters/digits/brackets and allowed Gothic dividers (✦ ◇ · —)
		if (cp >= 32 and cp <= 126) or cp in [0x2726, 0x25C7, 0x00B7, 0x2014]:
			break
		i += 1
	return s.substr(i).strip_edges()

func _apply_display_font(ctrl: Control) -> void:
	if ctrl != null and m.fantasy_display_font != null:
		ctrl.add_theme_font_override("font", m.fantasy_display_font)

func _make_icon_rect(tex: Texture2D, sz: int = 24, tint: Color = Color.WHITE) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(sz, sz)
	tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.modulate = tint
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr

func _set_util_btn_icon(btn: Button, icon_id: String, tint: Color = Color.WHITE) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	btn.text = ""
	var tex: Texture2D = IconBank.get_icon(icon_id)
	var tr: TextureRect = (btn.get_meta("icon_rect") as TextureRect) if btn.has_meta("icon_rect") else null
	if tr == null or not is_instance_valid(tr):
		var cc := CenterContainer.new()
		cc.set_anchors_preset(Control.PRESET_FULL_RECT)
		cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr = _make_icon_rect(tex, 20, tint)
		cc.add_child(tr)
		btn.add_child(cc)
		btn.set_meta("icon_rect", tr)
	else:
		tr.texture = tex
		tr.modulate = tint

func _make_gauge_mat(base_col: Color, hi_col: Color, speed: float = 2.4, shimmer: float = 0.22) -> ShaderMaterial:
	if m.hud_gauge_shader == null:
		return null
	var sm := ShaderMaterial.new()
	sm.shader = m.hud_gauge_shader
	sm.set_shader_parameter("fill_color", base_col)
	sm.set_shader_parameter("hi_color", hi_col)
	sm.set_shader_parameter("flow_speed", speed)
	sm.set_shader_parameter("shimmer_amp", shimmer)
	sm.set_shader_parameter("pulse_amp", 0.0)
	return sm

func show_challenge_toast(title: String, reward_slag: int) -> void:
	# Celebratory Gilded Accident Challenge Toast sliding down from top-center!
	if m.hud == null or not is_instance_valid(m.hud):
		return
	var toast := PanelContainer.new()
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.offset_left = -210
	toast.offset_right = 210
	toast.offset_top = -54
	toast.offset_bottom = -8
	toast.add_theme_stylebox_override("panel", make_card_style(Color("#f59e0b"), Color(0.06, 0.045, 0.025, 0.96), 2))
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 10)
	hb.add_child(_make_icon_rect(IconBank.get_icon("ui_crown"), 24))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	var t_lbl := Label.new()
	t_lbl.text = "ACCIDENT CHALLENGE: %s" % title.to_upper()
	t_lbl.add_theme_font_size_override("font_size", 12)
	t_lbl.add_theme_color_override("font_color", Color("#fef08a"))
	_apply_display_font(t_lbl)
	vb.add_child(t_lbl)
	var r_lbl := Label.new()
	r_lbl.text = "+%d Crucible Slag   ·   +25 Focus Restored" % reward_slag
	r_lbl.add_theme_font_size_override("font_size", 10)
	r_lbl.add_theme_color_override("font_color", Color("#86efac"))
	vb.add_child(r_lbl)
	hb.add_child(vb)
	toast.add_child(hb)
	m.hud.add_child(toast)
	var tw := m.create_tween()
	tw.tween_property(toast, "offset_top", 18.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(toast, "offset_bottom", 64.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.6)
	tw.tween_property(toast, "modulate:a", 0.0, 0.35).set_ease(Tween.EASE_IN)
	tw.tween_callback(toast.queue_free)

func build_hud() -> void:
	var aaa_theme := make_aaa_theme()
	if m.vignette_shader != null:
		var vig := ColorRect.new()
		vig.set_anchors_preset(Control.PRESET_FULL_RECT)
		vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.vig_mat = ShaderMaterial.new()
		m.vig_mat.shader = m.vignette_shader
		vig.material = m.vig_mat
		m.hud.add_child(vig)

	# ==========================================================================
	# 1. TOP-LEFT: Forged-Bronze Hero Vitality, Crucible Focus, Dash & Relics
	# ==========================================================================
	var tl_stack := VBoxContainer.new()
	tl_stack.theme = aaa_theme
	tl_stack.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tl_stack.offset_left = 14
	tl_stack.offset_top = 12
	tl_stack.offset_right = 496
	tl_stack.offset_bottom = 264
	tl_stack.add_theme_constant_override("separation", 6)
	tl_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var vit_panel := PanelContainer.new()
	vit_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	vit_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	vit_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var vit_sb := make_card_style(Color("#9e7532"), Color(0.055, 0.048, 0.058, 0.93), 2)
	vit_sb.content_margin_left = 28
	vit_sb.content_margin_right = 18
	vit_sb.content_margin_top = 18
	vit_sb.content_margin_bottom = 16
	vit_panel.add_theme_stylebox_override("panel", vit_sb)
	_attach_filigree(vit_panel, Color("#d4a44a"), false, 10.0)
	var vit_vb := VBoxContainer.new()
	vit_vb.custom_minimum_size = Vector2(284, 0)
	vit_vb.add_theme_constant_override("separation", 6)
	vit_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# Row 1: Hero Name + Slag + Room/Depth
	var hdr_row := HBoxContainer.new()
	hdr_row.add_theme_constant_override("separation", 6)
	hdr_row.add_child(_make_icon_rect(IconBank.get_icon("verb_cleave"), 16))
	m.lbl_status = Label.new()
	m.lbl_status.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	m.lbl_status.add_theme_font_size_override("font_size", 12)
	m.lbl_status.add_theme_color_override("font_color", Color("#f7df9e"))
	_apply_display_font(m.lbl_status)
	hdr_row.add_child(m.lbl_status)
	m.lbl_biome = Label.new()
	m.lbl_biome.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.lbl_biome.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	m.lbl_biome.clip_text = true
	m.lbl_biome.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	m.lbl_biome.add_theme_font_size_override("font_size", 11)
	m.lbl_biome.add_theme_color_override("font_color", Color("#c2b8a6"))
	hdr_row.add_child(m.lbl_biome)
	vit_vb.add_child(hdr_row)

	# Row 2: Hammered-Brass Beveled Crimson HP Bar + Delayed Drain Trail + Animated Shimmer + Ward Overlay
	var hp_wrap := Control.new()
	hp_wrap.custom_minimum_size = Vector2(284, 21)
	hp_wrap.tooltip_text = "Vitality (HP) & Arcane Ward Shield"
	var hp_bevel := ColorRect.new()
	hp_bevel.size = Vector2(284, 21)
	hp_bevel.color = Color("#5c3f1d")
	hp_bevel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_wrap.add_child(hp_bevel)
	var hp_bg := ColorRect.new()
	hp_bg.position = Vector2(1, 1)
	hp_bg.size = Vector2(282, 19)
	hp_bg.color = Color("#120d10")
	hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_wrap.add_child(hp_bg)
	_hp_trail_fill = ColorRect.new()
	_hp_trail_fill.position = Vector2(2, 2)
	_hp_trail_fill.size = Vector2(_HP_BAR_INNER_W, 17)
	_hp_trail_fill.color = Color(0.98, 0.88, 0.62, 0.90)
	_hp_trail_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_wrap.add_child(_hp_trail_fill)
	m.hp_bar_fill = ColorRect.new()
	m.hp_bar_fill.position = Vector2(2, 2)
	m.hp_bar_fill.size = Vector2(_HP_BAR_INNER_W, 17)
	m.hp_bar_fill.color = Color.WHITE
	_hp_gauge_mat = _make_gauge_mat(Color("#7e181d"), Color("#c44530"), 2.0, 0.15)
	if _hp_gauge_mat != null:
		m.hp_bar_fill.material = _hp_gauge_mat
	else:
		m.hp_bar_fill.color = Color("#8c1d22")
	m.hp_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_wrap.add_child(m.hp_bar_fill)
	_hp_ward_fill = ColorRect.new()
	_hp_ward_fill.position = Vector2(2, 15)
	_hp_ward_fill.size = Vector2(0, 4)
	_hp_ward_fill.color = Color("#5698c4")
	_hp_ward_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_wrap.add_child(_hp_ward_fill)
	m.hp_bar_lbl = Label.new()
	m.hp_bar_lbl.size = Vector2(284, 21)
	m.hp_bar_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m.hp_bar_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	m.hp_bar_lbl.add_theme_font_size_override("font_size", 11)
	m.hp_bar_lbl.add_theme_color_override("font_color", Color("#f5ead6"))
	m._style_outlined_label(m.hp_bar_lbl, 3)
	m.hp_bar_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_wrap.add_child(m.hp_bar_lbl)
	GothicFrame.attach_gauge_bezel(hp_wrap, Color(0.88, 0.78, 0.64), 3.0)
	vit_vb.add_child(hp_wrap)

	# Row 3: Crucible Focus [Shift] (Animated Flowing Sapphire) + Dash [Space]
	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 6)

	var foc_wrap := Control.new()
	foc_wrap.custom_minimum_size = Vector2(184, 18)
	foc_wrap.tooltip_text = "Crucible Focus (Hold Shift): 0.2× Bullet-Time Slow-Mo & Hitman Room Links!\nRefills over time and instantly on kills & physics combos."
	var foc_rim := ColorRect.new()
	foc_rim.size = Vector2(184, 18)
	foc_rim.color = Color("#26384a")
	foc_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foc_wrap.add_child(foc_rim)
	var foc_bg := ColorRect.new()
	foc_bg.position = Vector2(1, 1)
	foc_bg.size = Vector2(182, 16)
	foc_bg.color = Color("#090e16")
	foc_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foc_wrap.add_child(foc_bg)
	m.focus_bar_fill = ColorRect.new()
	m.focus_bar_fill.position = Vector2(2, 2)
	m.focus_bar_fill.size = Vector2(_FOCUS_BAR_INNER_W, 14)
	m.focus_bar_fill.color = Color.WHITE
	_focus_gauge_mat = _make_gauge_mat(Color("#1a3a58"), Color("#5686b0"), 2.8, 0.15)
	if _focus_gauge_mat != null:
		m.focus_bar_fill.material = _focus_gauge_mat
	else:
		m.focus_bar_fill.color = Color("#1e4466")
	m.focus_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foc_wrap.add_child(m.focus_bar_fill)
	m.focus_bar_lbl = Label.new()
	m.focus_bar_lbl.size = Vector2(184, 18)
	m.focus_bar_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m.focus_bar_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	m.focus_bar_lbl.add_theme_font_size_override("font_size", 10)
	m.focus_bar_lbl.add_theme_color_override("font_color", Color("#dce6f0"))
	m._style_outlined_label(m.focus_bar_lbl, 2)
	m.focus_bar_lbl.text = "FOCUS [Shift]"
	m.focus_bar_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foc_wrap.add_child(m.focus_bar_lbl)
	GothicFrame.attach_gauge_bezel(foc_wrap, Color(0.76, 0.80, 0.86), 2.5)
	res_row.add_child(foc_wrap)

	var dash_wrap := Control.new()
	dash_wrap.custom_minimum_size = Vector2(94, 18)
	dash_wrap.tooltip_text = "Momentum Jump (Space): Stand still to jump straight up; move with momentum to leap over floor hazards, traps & 1-tile chasms.\nBalanced: zero free i-frames, minimal air steering, brief landing settle & cooldown (no bunnyhop spam)."
	var dash_rim := ColorRect.new()
	dash_rim.size = Vector2(94, 18)
	dash_rim.color = Color("#2b3f44")
	dash_rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dash_wrap.add_child(dash_rim)
	var dash_bg := ColorRect.new()
	dash_bg.position = Vector2(1, 1)
	dash_bg.size = Vector2(92, 16)
	dash_bg.color = Color("#090f15")
	dash_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dash_wrap.add_child(dash_bg)
	_dash_bar_fill = ColorRect.new()
	_dash_bar_fill.position = Vector2(2, 2)
	_dash_bar_fill.size = Vector2(_DASH_BAR_INNER_W, 14)
	_dash_bar_fill.color = Color.WHITE
	_dash_gauge_mat = _make_gauge_mat(Color("#22464f"), Color("#68989f"), 2.2, 0.14)
	if _dash_gauge_mat != null:
		_dash_bar_fill.material = _dash_gauge_mat
	else:
		_dash_bar_fill.color = Color("#264f59")
	_dash_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dash_wrap.add_child(_dash_bar_fill)
	m.dash_pip_lbl = Label.new()
	m.dash_pip_lbl.size = Vector2(94, 18)
	m.dash_pip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m.dash_pip_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	m.dash_pip_lbl.add_theme_font_size_override("font_size", 10)
	m.dash_pip_lbl.add_theme_color_override("font_color", Color("#d8e6e8"))
	m._style_outlined_label(m.dash_pip_lbl, 2)
	m.dash_pip_lbl.text = "JUMP [Spc]"
	m.dash_pip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dash_wrap.add_child(m.dash_pip_lbl)
	GothicFrame.attach_gauge_bezel(dash_wrap, Color(0.76, 0.82, 0.82), 2.5)
	res_row.add_child(dash_wrap)
	vit_vb.add_child(res_row)

	# Row 4: Hero Signature Passive Pill (bespoke painted icon + hoverable tooltip!)
	var pas_row := HBoxContainer.new()
	pas_row.add_theme_constant_override("separation", 6)
	pas_row.mouse_filter = Control.MOUSE_FILTER_PASS
	_passive_icon_rect = _make_icon_rect(IconBank.get_icon("spell_prism"), 15)
	pas_row.add_child(_passive_icon_rect)
	m.lbl_dread = Label.new()
	m.lbl_dread.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.lbl_dread.clip_text = true
	m.lbl_dread.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	m.lbl_dread.add_theme_font_size_override("font_size", 12)
	m.lbl_dread.add_theme_color_override("font_color", Color("#e6be6c"))
	m.lbl_dread.mouse_filter = Control.MOUSE_FILTER_PASS
	pas_row.add_child(m.lbl_dread)
	vit_vb.add_child(pas_row)

	# Row 4b: Compact Tactical Status Strip (Surface Footing & High-Ground Advantage pills, hidden when neutral)
	_tactical_status_row = HBoxContainer.new()
	_tactical_status_row.add_theme_constant_override("separation", 6)
	_tactical_status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tactical_status_row.visible = false
	lbl_footing_status = Label.new()
	lbl_footing_status.name = "FootingStatusLabel"
	lbl_footing_status.add_theme_font_size_override("font_size", 10)
	lbl_footing_status.add_theme_color_override("font_color", Color("#7dd3fc"))
	m._style_outlined_label(lbl_footing_status, 2)
	lbl_footing_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_footing_status.visible = false
	_tactical_status_row.add_child(lbl_footing_status)
	lbl_high_ground = Label.new()
	lbl_high_ground.name = "HighGroundLabel"
	lbl_high_ground.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_high_ground.clip_text = true
	lbl_high_ground.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl_high_ground.add_theme_font_size_override("font_size", 10)
	lbl_high_ground.add_theme_color_override("font_color", Color("#fde047"))
	m._style_outlined_label(lbl_high_ground, 2)
	lbl_high_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_high_ground.visible = false
	_tactical_status_row.add_child(lbl_high_ground)
	vit_vb.add_child(_tactical_status_row)

	# Keep lbl_stats available for legacy turn-based mode / tests (hidden in Real-Time!)
	m.lbl_stats = Label.new()
	m.lbl_stats.clip_text = true
	m.lbl_stats.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	m.lbl_stats.add_theme_font_size_override("font_size", 10)
	m.lbl_stats.add_theme_color_override("font_color", Color("#94a3b8"))
	m.lbl_stats.visible = not m.realtime_mode
	vit_vb.add_child(m.lbl_stats)

	vit_panel.add_child(vit_vb)

	# Protruding Medallion Row: 164x164 framed portrait overlaps the slimmer vitality plate on the left (164 - 14 + 326 = 476px -> right edge 490px <= 496px clear of boss/studio bars!)
	var vit_row := HBoxContainer.new()
	vit_row.add_theme_constant_override("separation", -14)
	vit_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	vit_row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Real-Time 3D Cinema Facial Expression Portrait Medallion (156x156 framed, 256x256 TAA SubViewport = ~1.6x supersampled clarity at 0.00ms extra GPU!)
	var port_frame := PanelContainer.new()
	port_frame.custom_minimum_size = Vector2(164, 164)
	port_frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	port_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	port_frame.pivot_offset = Vector2(82, 82)
	port_frame.z_index = 2
	port_frame.mouse_filter = Control.MOUSE_FILTER_STOP
	var port_sb := StyleBoxFlat.new()
	port_sb.bg_color = Color("#0b0d14")
	port_sb.border_color = Color("#d4a44a")
	port_sb.border_width_left = 2
	port_sb.border_width_right = 2
	port_sb.border_width_top = 2
	port_sb.border_width_bottom = 2
	port_sb.corner_radius_top_left = 6
	port_sb.corner_radius_top_right = 6
	port_sb.corner_radius_bottom_left = 6
	port_sb.corner_radius_bottom_right = 6
	port_sb.content_margin_left = 4
	port_sb.content_margin_right = 4
	port_sb.content_margin_top = 4
	port_sb.content_margin_bottom = 4
	port_sb.shadow_color = Color(0.0, 0.0, 0.02, 0.85)
	port_sb.shadow_size = 8
	port_sb.shadow_offset = Vector2(2, 3)
	port_frame.add_theme_stylebox_override("panel", port_sb)
	_portrait_frame_panel = port_frame
	_portrait_frame_sb = port_sb
	var port_stack := Control.new()
	port_stack.custom_minimum_size = Vector2(156, 156)
	port_stack.clip_contents = true
	port_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_hero_portrait_rect = TextureRect.new()
	_hero_portrait_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hero_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hero_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_hero_portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var init_hid: String = str(m.hero_data.get("id", "crag_forge"))
	_hero_portrait_rect.texture = IconBank.get_hero_portrait(init_hid)
	_hero_portrait_hid = init_hid
	if ResourceLoader.exists("res://shaders/hud_painted_portrait.gdshader"):
		var pp_sh: Shader = ResourceLoader.load("res://shaders/hud_painted_portrait.gdshader") as Shader
		if pp_sh != null:
			_painted_portrait_mat = ShaderMaterial.new()
			_painted_portrait_mat.shader = pp_sh
			_painted_portrait_mat.set_shader_parameter("u_time", 0.0)
			_painted_portrait_mat.set_shader_parameter("u_vitality", 1.0)
			_painted_portrait_mat.set_shader_parameter("u_fire_glow", 0.0)
			_painted_portrait_mat.set_shader_parameter("u_slow_mo", 0.0)
			_painted_portrait_mat.set_shader_parameter("u_stealth", 0.0)
			_painted_portrait_mat.set_shader_parameter("u_hit_flash", 0.0)
			_painted_portrait_mat.set_shader_parameter("u_reduced_motion", 1.0 if (m != null and bool(m.get("reduced_motion_enabled"))) else 0.0)
			_hero_portrait_rect.material = _painted_portrait_mat
	port_stack.add_child(_hero_portrait_rect)

	live_portrait = LivePortraitScript.new(320)
	live_portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
	port_stack.add_child(live_portrait)
	var mounted_live: bool = live_portrait.set_hero(init_hid)
	_live_portrait_mounted = mounted_live
	sync_portrait_display_mode()

	_portrait_combo_lbl = Label.new()
	_portrait_combo_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_portrait_combo_lbl.offset_top = -24
	_portrait_combo_lbl.offset_bottom = -3
	_portrait_combo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_portrait_combo_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_portrait_combo_lbl.add_theme_font_size_override("font_size", 13)
	_portrait_combo_lbl.add_theme_color_override("font_color", Color("#fef08a"))
	m._style_outlined_label(_portrait_combo_lbl, 4)
	_portrait_combo_lbl.visible = false
	port_stack.add_child(_portrait_combo_lbl)

	port_frame.add_child(port_stack)
	port_frame.clip_contents = false
	var bezel_tex: Texture2D = _get_portrait_bezel_tex()
	if bezel_tex != null:
		# Plain non-Container anchor sits inside port_frame's 4 px content_margin so the overlay
		# extends 8 px outside the 164x164 frame perimeter without PanelContainer clamping or port_stack clipping.
		var bezel_anchor := Control.new()
		bezel_anchor.name = "PortraitBezelAnchor"
		bezel_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bezel_anchor.clip_contents = false
		var bezel_rect := TextureRect.new()
		bezel_rect.name = "PortraitBezelOverlay"
		bezel_rect.texture = bezel_tex
		bezel_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		bezel_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		bezel_rect.offset_left = -12
		bezel_rect.offset_top = -12
		bezel_rect.offset_right = 12
		bezel_rect.offset_bottom = 12
		bezel_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bezel_rect.stretch_mode = TextureRect.STRETCH_SCALE
		bezel_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bezel_anchor.add_child(bezel_rect)
		port_frame.add_child(bezel_anchor)
	else:
		_attach_filigree(port_frame, Color("#e2b458"), false, 12.0)
	vit_row.add_child(port_frame)
	vit_row.add_child(vit_panel)
	tl_stack.add_child(vit_row)

	# Compact Active Relics Row directly under Vitality Plate
	m.relic_bar = HBoxContainer.new()
	m.relic_bar.add_theme_constant_override("separation", 6)
	m.relic_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl_stack.add_child(m.relic_bar)

	# Non-intrusive Solar-Gold Level-Up Pill (visible ONLY when pending_level_ups > 0)
	_btn_level_up = Button.new()
	_btn_level_up.name = "BtnLevelUp"
	_btn_level_up.text = "▲ LEVEL UP! (+1) [U]"
	_btn_level_up.custom_minimum_size = Vector2(198, 32)
	_btn_level_up.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_btn_level_up.focus_mode = Control.FOCUS_NONE
	_btn_level_up.tooltip_text = "Unclaimed Level-Up Draft! Press [U] or click to choose 1 of 3 upgrades."
	_btn_level_up.add_theme_font_size_override("font_size", 12)
	_btn_level_up.add_theme_color_override("font_color", Color("#fef08a"))
	_btn_level_up.add_theme_color_override("font_hover_color", Color("#ffffff"))
	_btn_level_up.add_theme_color_override("font_pressed_color", Color("#fde047"))
	_apply_display_font(_btn_level_up)
	_btn_level_up_sb = make_card_style(Color("#facc15"), Color(0.18, 0.11, 0.02, 0.96), 2)
	_btn_level_up_sb.content_margin_left = 14
	_btn_level_up_sb.content_margin_right = 14
	_btn_level_up_sb.content_margin_top = 5
	_btn_level_up_sb.content_margin_bottom = 5
	_btn_level_up_sb.shadow_color = Color(0.98, 0.80, 0.08, 0.56)
	_btn_level_up_sb.shadow_size = 10
	_btn_level_up_sb.shadow_offset = Vector2.ZERO
	var lv_hover_sb: StyleBoxFlat = _btn_level_up_sb.duplicate() as StyleBoxFlat
	lv_hover_sb.bg_color = Color(0.28, 0.18, 0.04, 0.98)
	lv_hover_sb.border_color = Color("#ffffff")
	lv_hover_sb.shadow_color = Color(1.0, 0.92, 0.45, 0.78)
	var lv_press_sb: StyleBoxFlat = _btn_level_up_sb.duplicate() as StyleBoxFlat
	lv_press_sb.bg_color = Color(0.12, 0.08, 0.02, 0.98)
	_btn_level_up.add_theme_stylebox_override("normal", _btn_level_up_sb)
	_btn_level_up.add_theme_stylebox_override("hover", lv_hover_sb)
	_btn_level_up.add_theme_stylebox_override("pressed", lv_press_sb)
	_btn_level_up.visible = false
	_btn_level_up.pressed.connect(func():
		if _get_pending_level_ups() > 0:
			show_progression_draft_modal()
	)
	_wire_btn_audio(_btn_level_up, true, false)
	tl_stack.add_child(_btn_level_up)
	m.hud.add_child(tl_stack)

	# ==========================================================================
	# 2. TOP-RIGHT: Minimal Sleek Utility Cluster (5 icons — Menu holds the rest!)
	# ==========================================================================
	var tr_panel := PanelContainer.new()
	tr_panel.theme = aaa_theme
	tr_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	tr_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr_panel.offset_left = -268
	tr_panel.offset_right = -14
	tr_panel.offset_top = 12
	tr_panel.offset_bottom = 64
	var tr_sb := make_card_style(Color("#8c6d3c"), Color(0.055, 0.048, 0.058, 0.91), 2)
	tr_sb.content_margin_left = 12
	tr_sb.content_margin_right = 12
	tr_sb.content_margin_top = 10
	tr_sb.content_margin_bottom = 10
	tr_panel.add_theme_stylebox_override("panel", tr_sb)
	_attach_filigree(tr_panel, Color("#c89b44"), false, 8.0)
	var tr_hb := HBoxContainer.new()
	tr_hb.alignment = BoxContainer.ALIGNMENT_END
	tr_hb.add_theme_constant_override("separation", 5)

	# Compact hammered-bronze square bezel for 36x30 icon buttons (zero compressed side-rails over icons!).
	var ico_n := make_card_style(Color("#705730"), Color(0.09, 0.082, 0.088, 0.94), 1)
	ico_n.content_margin_left = 3
	ico_n.content_margin_right = 3
	ico_n.content_margin_top = 3
	ico_n.content_margin_bottom = 3
	var ico_h := make_card_style(Color("#d4a44a"), Color(0.16, 0.135, 0.11, 0.98), 1)
	ico_h.content_margin_left = 3
	ico_h.content_margin_right = 3
	ico_h.content_margin_top = 3
	ico_h.content_margin_bottom = 3
	var ico_p := make_card_style(Color("#fef08a"), Color(0.06, 0.055, 0.06, 1.0), 1)
	ico_p.content_margin_left = 3
	ico_p.content_margin_right = 3
	ico_p.content_margin_top = 3
	ico_p.content_margin_bottom = 3
	var style_util_ico := func(b: Button) -> void:
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("normal", ico_n)
		b.add_theme_stylebox_override("hover", ico_h)
		b.add_theme_stylebox_override("pressed", ico_p)

	m.btn_lantern = Button.new()
	m.btn_lantern.custom_minimum_size = Vector2(36, 30)
	_set_util_btn_icon(m.btn_lantern, "ui_lantern")
	style_util_ico.call(m.btn_lantern)
	m.btn_lantern.tooltip_text = "Toggle Lantern Stealth (L) — Dim lantern cuts enemy sight range in half!"
	m.btn_lantern.pressed.connect(func(): m._toggle_lantern())
	_wire_btn_audio(m.btn_lantern, false, false, false)
	tr_hb.add_child(m.btn_lantern)

	var btn_sfx := Button.new()
	btn_sfx.custom_minimum_size = Vector2(36, 30)
	_set_util_btn_icon(btn_sfx, "ui_sound")
	style_util_ico.call(btn_sfx)
	btn_sfx.tooltip_text = "Toggle Sound Effects"
	btn_sfx.pressed.connect(func():
		m.sfx.set_enabled(not m.sfx.enabled)
		if not m.sfx.enabled and m.voice_player != null and m.voice_player.playing:
			m.voice_player.stop()
		if m.sfx.enabled:
			m.sfx.play("ui_click", -8.0)
		_set_util_btn_icon(btn_sfx, "ui_sound" if m.sfx.enabled else "ui_sound_off")
	)
	_wire_btn_audio(btn_sfx, false, false, false)
	tr_hb.add_child(btn_sfx)

	var btn_music := Button.new()
	btn_music.custom_minimum_size = Vector2(36, 30)
	_set_util_btn_icon(btn_music, "ui_music")
	style_util_ico.call(btn_music)
	btn_music.tooltip_text = "Toggle Music Score"
	btn_music.pressed.connect(func():
		var on: bool = m.sfx.toggle_music()
		m.sfx.play("ui_click", -8.0)
		m.sfx.save_settings()
		_set_util_btn_icon(btn_music, "ui_music", Color.WHITE if on else Color(0.46, 0.44, 0.52, 0.68))
	)
	_wire_btn_audio(btn_music, false, false, false)
	tr_hb.add_child(btn_music)

	var btn_help := Button.new()
	btn_help.custom_minimum_size = Vector2(36, 30)
	_set_util_btn_icon(btn_help, "ui_help")
	style_util_ico.call(btn_help)
	btn_help.tooltip_text = "Controls & Physics Guide (H)"
	btn_help.pressed.connect(func():
		m.sfx.play("ui_modal_open", -8.0)
		show_help_modal()
	)
	_wire_btn_audio(btn_help, false, false, false)
	tr_hb.add_child(btn_help)

	var btn_menu := Button.new()
	btn_menu.custom_minimum_size = Vector2(72, 30)
	btn_menu.text = "MENU"
	btn_menu.add_theme_font_size_override("font_size", 11)
	_apply_display_font(btn_menu)
	GothicFrame.style_forged_button(btn_menu, "iron", Color(1.0, 0.94, 0.84), Color("#ebd29d"), Color("#fef0c7"), 10, 4)
	btn_menu.tooltip_text = "Game Menu (Esc): Heroes, Audio Mixer, Save/Load, New Run, Puzzles, DoF & Clip Mode"
	btn_menu.pressed.connect(func():
		show_pause_menu_modal()
	)
	_wire_btn_audio(btn_menu, false, false, false)
	tr_hb.add_child(btn_menu)

	tr_panel.add_child(tr_hb)
	m.hud.add_child(tr_panel)

	# Sleek Compact Objectives & Hitman Accident Challenges Card tucked below Top-Right utility cluster
	m.obj_panel = PanelContainer.new()
	m.obj_panel.theme = aaa_theme
	m.obj_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	m.obj_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	m.obj_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	m.obj_panel.custom_minimum_size = Vector2(236, 0)
	m.obj_panel.offset_left = -256
	m.obj_panel.offset_right = -14
	m.obj_panel.offset_top = 74
	m.obj_panel.offset_bottom = 116
	m.obj_panel.add_theme_stylebox_override("panel", make_accent_card_style(Color("#c89336"), Color(0.055, 0.048, 0.058, 0.91)))
	_attach_filigree(m.obj_panel, Color("#c89336"), false, 9.0)
	m.obj_panel.visible = false
	m.obj_list_box = VBoxContainer.new()
	m.obj_list_box.add_theme_constant_override("separation", 3)
	m.obj_list_box.mouse_filter = Control.MOUSE_FILTER_PASS
	m.obj_panel.add_child(m.obj_list_box)
	m.hud.add_child(m.obj_panel)

	# Keep legacy optional pointers null-safe (accessible through Pause Menu!)
	m.btn_speed = null
	m.btn_dof = null
	m.btn_clip = null
	m.btn_stack_hold = null
	m.btn_brace_orb = null
	m.btn_shove = null
	m.minimap_rect = null
	m.minimap_depth_lbl = null

	# ==========================================================================
	# 3. TOP-CENTER: Boss Health Bar, Live Chain Banner & Combo Celebration
	# ==========================================================================
	m.boss_bar_panel = PanelContainer.new()
	m.boss_bar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.boss_bar_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	m.boss_bar_panel.offset_left = -224
	m.boss_bar_panel.offset_right = 224
	m.boss_bar_panel.offset_top = 12
	m.boss_bar_panel.offset_bottom = 68
	var boss_sb := make_card_style(Color("#d4862c"), Color(0.075, 0.040, 0.040, 0.95), 2)
	boss_sb.content_margin_left = 14
	boss_sb.content_margin_right = 14
	boss_sb.content_margin_top = 11
	boss_sb.content_margin_bottom = 9
	m.boss_bar_panel.add_theme_stylebox_override("panel", boss_sb)
	_attach_filigree(m.boss_bar_panel, Color("#f0a442"), true, 12.0)
	m.boss_bar_panel.visible = false
	var b_box := VBoxContainer.new()
	b_box.add_theme_constant_override("separation", 4)
	var b_hdr := HBoxContainer.new()
	b_hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	b_hdr.add_theme_constant_override("separation", 8)
	b_hdr.add_child(_make_icon_rect(IconBank.get_icon("ui_skull"), 17))
	m.boss_bar_label = Label.new()
	m.boss_bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m.boss_bar_label.add_theme_color_override("font_color", Color("#fef0c7"))
	m.boss_bar_label.add_theme_font_size_override("font_size", 13)
	_apply_display_font(m.boss_bar_label)
	m._style_outlined_label(m.boss_bar_label, 3)
	b_hdr.add_child(m.boss_bar_label)
	b_hdr.add_child(_make_icon_rect(IconBank.get_icon("ui_skull"), 17))
	b_box.add_child(b_hdr)
	_boss_rim = ColorRect.new()
	_boss_rim.custom_minimum_size = Vector2(420, 15)
	_boss_rim.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_boss_rim.color = Color("#7a4f22")
	_boss_bg = ColorRect.new()
	_boss_bg.position = Vector2(1, 1)
	_boss_bg.size = Vector2(418, 13)
	_boss_bg.color = Color("#140b0a")
	_boss_rim.add_child(_boss_bg)
	_boss_trail_fill = ColorRect.new()
	_boss_trail_fill.position = Vector2(2, 2)
	_boss_trail_fill.size = Vector2(416, 11)
	_boss_trail_fill.color = Color(1.0, 0.92, 0.72, 0.90)
	_boss_rim.add_child(_boss_trail_fill)
	m.boss_bar_fill = ColorRect.new()
	m.boss_bar_fill.position = Vector2(2, 2)
	m.boss_bar_fill.size = Vector2(416, 11)
	m.boss_bar_fill.color = Color.WHITE
	_boss_gauge_mat = _make_gauge_mat(Color("#b91c1c"), Color("#fb923c"), 2.8, 0.34)
	if _boss_gauge_mat != null:
		m.boss_bar_fill.material = _boss_gauge_mat
	else:
		m.boss_bar_fill.color = Color("#ea580c")
	_boss_rim.add_child(m.boss_bar_fill)
	GothicFrame.attach_gauge_bezel(_boss_rim, Color(1.0, 0.86, 0.68), 3.0)
	b_box.add_child(_boss_rim)
	m.boss_bar_panel.add_child(b_box)
	m.hud.add_child(m.boss_bar_panel)
	layout_boss_bar()
	m.boss_bar_panel.visibility_changed.connect(_on_boss_bar_visibility_changed)
	if not _boss_vp_connected and m.is_inside_tree() and m.get_viewport() != null:
		_boss_vp_connected = true
		m.get_viewport().size_changed.connect(func(): layout_boss_bar())

	m.chain_status_panel = PanelContainer.new()
	m.chain_status_panel.theme = aaa_theme
	m.chain_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.chain_status_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	m.chain_status_panel.offset_left = -240
	m.chain_status_panel.offset_right = 240
	m.chain_status_panel.offset_top = 64
	m.chain_status_panel.offset_bottom = 96
	m.chain_status_panel.add_theme_stylebox_override("panel", make_card_style(Color("#f59e0b"), Color(0.14, 0.06, 0.02, 0.92), 2))
	m.chain_status_panel.visible = false
	m.chain_status_label = Label.new()
	m.chain_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m.chain_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.chain_status_label.clip_text = true
	m.chain_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	m.chain_status_label.add_theme_font_size_override("font_size", 12)
	m.chain_status_label.add_theme_color_override("font_color", Color("#fef08a"))
	m.chain_status_panel.add_child(m.chain_status_label)
	m.hud.add_child(m.chain_status_panel)
	layout_chain_status_panel()
	m.chain_status_panel.visibility_changed.connect(func():
		if m != null and m.chain_status_panel != null and is_instance_valid(m.chain_status_panel) and m.chain_status_panel.visible:
			layout_chain_status_panel()
	)

	m.combo_banner = Label.new()
	m.combo_banner.theme = aaa_theme
	m.combo_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.combo_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	m.combo_banner.offset_left = -320
	m.combo_banner.offset_right = 320
	m.combo_banner.offset_top = 104
	m.combo_banner.offset_bottom = 160
	m.combo_banner.pivot_offset = Vector2(320, 28)
	m.combo_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m.combo_banner.add_theme_font_size_override("font_size", 19)
	m.combo_banner.add_theme_color_override("font_color", Color("#fde047"))
	_apply_display_font(m.combo_banner)
	m._style_outlined_label(m.combo_banner, 5)
	m.combo_banner.visible = false
	m.hud.add_child(m.combo_banner)

	# Dramatic Waterfall Flash [E] Catch Prompt Banner (upper-middle screen, gold-cyan forged card)
	_flume_flash_panel = PanelContainer.new()
	_flume_flash_panel.theme = aaa_theme
	_flume_flash_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flume_flash_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_flume_flash_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_flume_flash_panel.offset_left = -220
	_flume_flash_panel.offset_right = 220
	_flume_flash_panel.offset_top = 154
	_flume_flash_panel.offset_bottom = 200
	_flume_flash_panel.add_theme_stylebox_override("panel", make_card_style(Color("#38bdf8"), Color(0.06, 0.10, 0.17, 0.94), 2))
	_attach_filigree(_flume_flash_panel, Color("#fde047"), true, 10.0)
	_flume_flash_panel.visible = false
	lbl_flume_flash = Label.new()
	lbl_flume_flash.name = "FlumeFlashPrompt"
	lbl_flume_flash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_flume_flash.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_flume_flash.add_theme_font_size_override("font_size", 16)
	lbl_flume_flash.add_theme_color_override("font_color", Color("#fef08a"))
	_apply_display_font(lbl_flume_flash)
	m._style_outlined_label(lbl_flume_flash, 4)
	lbl_flume_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_flume_flash.visible = false
	_flume_flash_panel.add_child(lbl_flume_flash)
	m.hud.add_child(_flume_flash_panel)

	# ==========================================================================
	# 4. BOTTOM-LEFT: Restored Color-Coded World Hover Inspector Tooltip Card!
	# ==========================================================================
	m.inspect_panel = PanelContainer.new()
	m.inspect_panel.theme = aaa_theme
	m.inspect_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.inspect_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	m.inspect_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	m.inspect_panel.custom_minimum_size = Vector2(272, 0)
	m.inspect_panel.offset_left = 14
	m.inspect_panel.offset_right = 294
	m.inspect_panel.offset_top = -148
	m.inspect_panel.offset_bottom = -104
	m.inspect_panel.add_theme_stylebox_override("panel", make_accent_card_style(Color("#c89336"), Color(0.055, 0.048, 0.058, 0.94)))
	_attach_filigree(m.inspect_panel, Color("#b88a3c"), false, 9.0)
	m.inspect_panel.visible = false
	var ins_vb := VBoxContainer.new()
	ins_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ins_vb.add_theme_constant_override("separation", 4)
	m.inspect_title = Label.new()
	m.inspect_title.add_theme_font_size_override("font_size", 13)
	m.inspect_title.add_theme_color_override("font_color", Color("#f6df9d"))
	_apply_display_font(m.inspect_title)
	m.inspect_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ins_vb.add_child(m.inspect_title)
	m.inspect_body = Label.new()
	m.inspect_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	m.inspect_body.add_theme_font_size_override("font_size", 11)
	m.inspect_body.add_theme_color_override("font_color", Color("#e2e8f0"))
	m.inspect_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ins_vb.add_child(m.inspect_body)
	m.inspect_panel.add_child(ins_vb)
	m.hud.add_child(m.inspect_panel)

	# Legacy stack panel kept hidden in real-time mode (only shown in turn-based tests/fallback)
	m.stack_panel = PanelContainer.new()
	m.stack_panel.theme = aaa_theme
	m.stack_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	m.stack_panel.offset_left = -228
	m.stack_panel.offset_right = -14
	m.stack_panel.offset_top = 58
	m.stack_panel.offset_bottom = 250
	m.stack_panel.add_theme_stylebox_override("panel", make_card_style(Color("#f59e0b"), Color(0.06, 0.08, 0.14, 0.94), 2))
	m.stack_panel.visible = false
	m.stack_list = VBoxContainer.new()
	m.stack_list.add_theme_constant_override("separation", 6)
	m.stack_panel.add_child(m.stack_list)
	m.hud.add_child(m.stack_panel)

	m.lbl_subtitle = Label.new()
	m.lbl_subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.lbl_subtitle.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	m.lbl_subtitle.offset_top = -238
	m.lbl_subtitle.offset_bottom = -210
	m.lbl_subtitle.offset_left = -300
	m.lbl_subtitle.offset_right = 300
	m.lbl_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m.lbl_subtitle.add_theme_color_override("font_color", Color("#fef08a"))
	m._style_outlined_label(m.lbl_subtitle, 3)
	m.lbl_subtitle.visible = false
	m.hud.add_child(m.lbl_subtitle)

	# ==========================================================================
	# 5. BOTTOM-CENTER: Sleek Dark-Forged Action Dock (Verbs + Instant Spell Bar)
	# ==========================================================================
	var bottom := VBoxContainer.new()
	bottom.theme = aaa_theme
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.offset_left = -520
	bottom.offset_right = 520
	bottom.offset_top = -120
	bottom.offset_bottom = -10
	bottom.add_theme_constant_override("separation", 5)

	m.lbl_log = Label.new()
	m.lbl_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.lbl_log.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m.lbl_log.add_theme_font_size_override("font_size", 11)
	m.lbl_log.add_theme_color_override("font_color", Color("#e2d9c8"))
	m._style_outlined_label(m.lbl_log, 3)
	bottom.add_child(m.lbl_log)

	var tray_wrap := CenterContainer.new()
	tray_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tray_panel := PanelContainer.new()
	tray_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	tray_panel.add_theme_stylebox_override("panel", make_card_style(Color("#a87d34"), Color(0.050, 0.044, 0.054, 0.95), 2))
	_attach_filigree(tray_panel, Color("#d4a44a"), true, 13.0)
	var dock_hb := HBoxContainer.new()
	dock_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	dock_hb.add_theme_constant_override("separation", 6)

	# Compact Real-Time Physical Verb Chips (LMB Attack, E Kick / Act, Q Lure)
	_verb_chips.clear()
	var verb_defs: Array = [
		{"key": "melee", "bind": "LMB", "icon": "⚔", "name": "Cleave", "col": Color("#f87171"), "max_cd": 0.30, "tip": "Left-Click: Instant Melee Weapon Strike & Projectile Parry-Deflect!\nBackstab-crits UNWARY foes & shatters BRITTLE enemies (2×)."},
		{"key": "kick", "bind": "E", "icon": "🥾", "name": "Kick / Act", "col": Color("#fb923c"), "max_cd": 0.38, "tip": "E: Smart Interact & Universal Kick!\nKick Boulders, overturn/kick Oil Casks & Braziers, open Doors, use Shrines/Prisms/Winches, or kick enemies."},
		{"key": "lure", "bind": "Q", "icon": "🪙", "name": "Lure", "col": Color("#fde047"), "max_cd": 1.60, "tip": "Q / Middle-Click: Hitman Slag Coin Lure!\nPulls the nearest UNWARY patrol (❓) right into your traps."},
	]
	for vd in verb_defs:
		var vbtn := _make_verb_chip(vd)
		dock_hb.add_child(vbtn)

	var v_div := ColorRect.new()
	v_div.custom_minimum_size = Vector2(2, 58)
	v_div.color = Color("#92400e")
	v_div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock_hb.add_child(v_div)

	m.ability_bar = HBoxContainer.new()
	m.ability_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	m.ability_bar.add_theme_constant_override("separation", 5)
	dock_hb.add_child(m.ability_bar)

	tray_panel.add_child(dock_hb)
	tray_wrap.add_child(tray_panel)
	bottom.add_child(tray_wrap)
	m.hud.add_child(bottom)
	m.hud_chrome_nodes.assign([tl_stack, tr_panel, m.obj_panel, bottom])

	m.ctx_menu = PanelContainer.new()
	m.ctx_menu.theme = aaa_theme
	m.ctx_menu.custom_minimum_size = Vector2(215, 40)
	m.ctx_menu.add_theme_stylebox_override("panel", make_card_style(Color("#fbbf24"), Color(0.050, 0.044, 0.054, 0.97), 2))
	m.ctx_menu.visible = false
	m.ctx_menu_box = VBoxContainer.new()
	m.ctx_menu_box.add_theme_constant_override("separation", 4)
	m.ctx_menu.add_child(m.ctx_menu_box)
	m.hud.add_child(m.ctx_menu)

	_build_intro_pan_overlay(aaa_theme)

	_title_scrim = ColorRect.new()
	_title_scrim.name = "TitleFullscreenScrim"
	_title_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title_scrim.color = Color(0.014, 0.012, 0.018, 0.88)
	_title_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_title_scrim.visible = false
	m.hud.add_child(_title_scrim)

	m.modal_overlay = PanelContainer.new()
	m.modal_overlay.theme = aaa_theme
	m.modal_overlay.set_anchors_preset(Control.PRESET_CENTER)
	m.modal_overlay.offset_left = -450
	m.modal_overlay.offset_right = 450
	m.modal_overlay.offset_top = -255
	m.modal_overlay.offset_bottom = 255
	m.modal_overlay.add_theme_stylebox_override("panel", make_card_style(Color("#c89336"), Color(0.055, 0.048, 0.060, 0.97), 2))
	_attach_filigree(m.modal_overlay, Color("#e2b454"), true, 16.0)
	m.modal_overlay.visible = false
	m.hud.add_child(m.modal_overlay)
	m.modal_overlay.visibility_changed.connect(_on_modal_overlay_visibility_changed)

func layout_boss_bar(vp_w_override: float = -1.0) -> void:
	if m == null or m.boss_bar_panel == null or not is_instance_valid(m.boss_bar_panel):
		return
	var vp_w: float = vp_w_override
	if vp_w <= 64.0 and m.is_inside_tree():
		vp_w = m.get_viewport_rect().size.x
	if vp_w <= 64.0:
		vp_w = 1280.0
	var top_y: float = 12.0
	var hide_for_mm_edit: bool = (bool(m.get("is_map_maker_mode")) and m.map_maker != null and bool(m.map_maker.is_editing))
	if bool(m.get("is_map_maker_mode")) and not hide_for_mm_edit and m.map_maker_ui != null and is_instance_valid(m.map_maker_ui):
		var mm_root: Control = m.map_maker_ui.root_ctrl as Control
		var mm_tb: Control = m.map_maker_ui.top_bar as Control
		if mm_tb != null and is_instance_valid(mm_tb) and mm_tb.visible and (mm_root == null or mm_root.visible):
			top_y = maxf(top_y, mm_tb.offset_bottom + 6.0)
	if vp_w < 1440.0:
		var bar_w: float = 420.0
		var inner_rim_w: float = 392.0
		_boss_bar_fill_max_w = inner_rim_w - 4.0
		if _boss_rim != null and is_instance_valid(_boss_rim):
			_boss_rim.custom_minimum_size = Vector2(inner_rim_w, 15.0)
			_boss_rim.size.x = inner_rim_w
		if _boss_bg != null and is_instance_valid(_boss_bg):
			_boss_bg.size.x = inner_rim_w - 2.0
		var cx: float = maxf(vp_w * 0.5, 504.0 + bar_w * 0.5)
		var max_cx: float = maxf(504.0 + bar_w * 0.5, vp_w - 276.0 - bar_w * 0.5)
		cx = minf(cx, max_cx)
		m.boss_bar_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
		m.boss_bar_panel.offset_left = roundf(cx - bar_w * 0.5)
		m.boss_bar_panel.offset_right = roundf(cx + bar_w * 0.5)
		m.boss_bar_panel.offset_top = top_y
		m.boss_bar_panel.offset_bottom = top_y + 56.0
		m.boss_bar_panel.size = Vector2(bar_w, 56.0)
	else:
		var inner_rim_w_w: float = 420.0
		_boss_bar_fill_max_w = 416.0
		if _boss_rim != null and is_instance_valid(_boss_rim):
			_boss_rim.custom_minimum_size = Vector2(inner_rim_w_w, 15.0)
			_boss_rim.size.x = inner_rim_w_w
		if _boss_bg != null and is_instance_valid(_boss_bg):
			_boss_bg.size.x = 418.0
		m.boss_bar_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
		m.boss_bar_panel.offset_left = -224.0
		m.boss_bar_panel.offset_right = 224.0
		m.boss_bar_panel.offset_top = top_y
		m.boss_bar_panel.offset_bottom = top_y + 56.0
		m.boss_bar_panel.size = Vector2(448.0, 56.0)
	if m.boss_bar_fill != null and is_instance_valid(m.boss_bar_fill):
		m.boss_bar_fill.size.x = minf(m.boss_bar_fill.size.x, _boss_bar_fill_max_w)
	if _boss_trail_fill != null and is_instance_valid(_boss_trail_fill):
		_boss_trail_fill.size.x = minf(_boss_trail_fill.size.x, _boss_bar_fill_max_w)
	layout_chain_status_panel(vp_w)

func layout_chain_status_panel(vp_w_override: float = -1.0) -> void:
	if m == null or m.chain_status_panel == null or not is_instance_valid(m.chain_status_panel):
		return
	var vp_w: float = vp_w_override
	if vp_w <= 64.0 and m.is_inside_tree():
		vp_w = m.get_viewport_rect().size.x
	if vp_w <= 64.0:
		vp_w = 1280.0
	var top_y: float = 16.0
	var hide_for_mm_edit: bool = (bool(m.get("is_map_maker_mode")) and m.map_maker != null and bool(m.map_maker.is_editing))
	if bool(m.get("is_map_maker_mode")) and not hide_for_mm_edit and m.map_maker_ui != null and is_instance_valid(m.map_maker_ui):
		var mm_root: Control = m.map_maker_ui.root_ctrl as Control
		var mm_tb: Control = m.map_maker_ui.top_bar as Control
		if mm_tb != null and is_instance_valid(mm_tb) and mm_tb.visible and (mm_root == null or mm_root.visible):
			top_y = maxf(top_y, mm_tb.offset_bottom + 8.0)
	if m.boss_bar_panel != null and is_instance_valid(m.boss_bar_panel) and m.boss_bar_panel.visible:
		var bb: Control = m.boss_bar_panel as Control
		var bb_top: float = bb.offset_top if is_zero_approx(bb.anchor_top) else bb.position.y
		var bb_min_h: float = bb.get_combined_minimum_size().y
		var bb_h: float = maxf(bb.offset_bottom - bb.offset_top, maxf(bb.size.y, bb_min_h))
		top_y = maxf(top_y, bb_top + bb_h + 10.0)
	var desired_w: float = 420.0 if vp_w < 1440.0 else 480.0
	if m.chain_status_label != null and is_instance_valid(m.chain_status_label):
		var lbl_txt: String = m.chain_status_label.text
		var lbl_font: Font = m.chain_status_label.get_theme_font("font")
		if lbl_font != null and not lbl_txt.is_empty():
			var txt_w: float = lbl_font.get_string_size(lbl_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 12).x
			desired_w = maxf(desired_w, ceilf(txt_w) + 32.0)
	var panel_h: float = maxf(32.0, m.chain_status_panel.get_combined_minimum_size().y)
	if vp_w < 1440.0:
		var clear_left: float = 504.0
		var clear_right: float = vp_w - 276.0
		if m.relic_bar != null and is_instance_valid(m.relic_bar):
			var tl_c := m.relic_bar.get_parent() as Control
			if tl_c != null and is_instance_valid(tl_c) and tl_c.visible and tl_c.offset_right > 100.0:
				clear_left = maxf(clear_left, tl_c.offset_right + 8.0)
		if m.obj_panel != null and is_instance_valid(m.obj_panel) and m.obj_panel.visible and is_equal_approx(m.obj_panel.anchor_right, 1.0):
			clear_right = minf(clear_right, vp_w + m.obj_panel.offset_left - 8.0)
		var gap_w: float = maxf(240.0, clear_right - clear_left)
		var panel_w: float = clampf(desired_w, 240.0, gap_w)
		var min_cx: float = clear_left + panel_w * 0.5
		var max_cx: float = maxf(min_cx, clear_right - panel_w * 0.5)
		var cx: float = clampf(vp_w * 0.5, min_cx, max_cx)
		m.chain_status_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
		m.chain_status_panel.offset_left = roundf(cx - panel_w * 0.5)
		m.chain_status_panel.offset_right = roundf(cx + panel_w * 0.5)
		m.chain_status_panel.offset_top = top_y
		m.chain_status_panel.offset_bottom = top_y + panel_h
		m.chain_status_panel.size = Vector2(panel_w, panel_h)
	else:
		var panel_w_w: float = clampf(desired_w, 448.0, minf(680.0, maxf(448.0, vp_w - 780.0)))
		m.chain_status_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
		m.chain_status_panel.offset_left = -roundf(panel_w_w * 0.5)
		m.chain_status_panel.offset_right = roundf(panel_w_w * 0.5)
		m.chain_status_panel.offset_top = top_y
		m.chain_status_panel.offset_bottom = top_y + panel_h
		m.chain_status_panel.size = Vector2(panel_w_w, panel_h)

func _pick_boss_bar_entity(include_unengaged_fallback: bool = false) -> Dictionary:
	if m == null:
		return {}
	var raw_ents: Variant = m.get("entities")
	if not (raw_ents is Array):
		return {}
	var engaged_ov: Dictionary = {}
	var fallback_boss: Dictionary = {}
	var fallback_ov: Dictionary = {}
	for raw_e in raw_ents as Array:
		if not (raw_e is Dictionary):
			continue
		var e: Dictionary = raw_e as Dictionary
		var hp: int = int(e.get("hp", 0))
		if hp <= 0:
			continue
		var is_boss: bool = (str(e.get("archetype", "")) == "BOSS")
		var is_ov: bool = bool(e.get("is_overseer", false))
		if not is_boss and not is_ov:
			continue
		var in_fov: bool = m.has_method("is_entity_in_fov") and bool(m.is_entity_in_fov(e))
		if is_boss and in_fov:
			return e
		if is_ov and in_fov and engaged_ov.is_empty():
			var max_hp: int = maxi(1, int(e.get("max_hp", hp)))
			var is_engaged: bool = (str(e.get("alert", "UNWARY")) == "HOSTILE") or (hp < max_hp)
			if is_engaged:
				engaged_ov = e
		if include_unengaged_fallback:
			if is_boss and fallback_boss.is_empty():
				fallback_boss = e
			elif is_ov and fallback_ov.is_empty():
				fallback_ov = e
	if not engaged_ov.is_empty():
		return engaged_ov
	if include_unengaged_fallback:
		if not fallback_boss.is_empty():
			return fallback_boss
		return fallback_ov
	return {}

static func _format_boss_bar_title(ent: Dictionary) -> String:
	var raw_name: String = str(ent.get("name", "")).strip_edges()
	if raw_name.is_empty():
		raw_name = "OVERSEER" if bool(ent.get("is_overseer", false)) else "BOSS"
	var bhp: int = int(ent.get("hp", 0))
	var bmax: int = maxi(1, int(ent.get("max_hp", maxi(1, bhp))))
	return "%s  —  %d / %d HP" % [raw_name.to_upper(), bhp, bmax]

func _apply_boss_bar_entity(ent: Dictionary, snap_trail: bool = false) -> void:
	if m == null or m.boss_bar_label == null or not is_instance_valid(m.boss_bar_label):
		return
	if ent.is_empty():
		if m.boss_bar_label.text.strip_edges().is_empty():
			m.boss_bar_label.text = "OVERSEER"
		return
	var bhp: int = int(ent.get("hp", 0))
	var bmax: int = maxi(1, int(ent.get("max_hp", maxi(1, bhp))))
	var bratio: float = clampf(float(bhp) / float(bmax), 0.0, 1.0)
	var bw_now: float = _boss_bar_fill_max_w * bratio
	m.boss_bar_label.text = _format_boss_bar_title(ent)
	if m.boss_bar_fill != null and is_instance_valid(m.boss_bar_fill):
		m.boss_bar_fill.size.x = bw_now
	if _boss_trail_fill != null and is_instance_valid(_boss_trail_fill):
		var cur_tw: float = minf(_boss_trail_fill.size.x, _boss_bar_fill_max_w)
		if snap_trail or cur_tw < bw_now:
			_boss_trail_fill.size.x = bw_now
		else:
			_boss_trail_fill.size.x = minf(lerpf(cur_tw, bw_now, 0.22), _boss_bar_fill_max_w)

func _on_boss_bar_visibility_changed() -> void:
	if _updating_boss_bar or m == null or m.boss_bar_panel == null or not is_instance_valid(m.boss_bar_panel):
		return
	if m.boss_bar_panel.visible:
		layout_boss_bar()
		var ent: Dictionary = _pick_boss_bar_entity(true)
		_apply_boss_bar_entity(ent, true)
		if m.chain_status_panel != null and is_instance_valid(m.chain_status_panel) and m.chain_status_panel.visible:
			layout_chain_status_panel()
	elif m.chain_status_panel != null and is_instance_valid(m.chain_status_panel) and m.chain_status_panel.visible:
		layout_chain_status_panel()

func refresh_boss_bar() -> void:
	if m == null or m.boss_bar_panel == null or not is_instance_valid(m.boss_bar_panel):
		return
	var hide_for_mm_edit: bool = (bool(m.get("is_map_maker_mode")) and m.map_maker != null and bool(m.map_maker.is_editing))
	var allow_show: bool = (not hide_for_mm_edit) and (not bool(m.get("clip_mode"))) and (not bool(m.get("intro_pan_active")))
	var visible_boss: Dictionary = _pick_boss_bar_entity(false) if allow_show else {}
	var was_visible: bool = m.boss_bar_panel.visible
	var want_visible: bool = allow_show and (not visible_boss.is_empty())
	_updating_boss_bar = true
	m.boss_bar_panel.visible = want_visible
	_updating_boss_bar = false
	if want_visible:
		layout_boss_bar()
		_apply_boss_bar_entity(visible_boss, not was_visible)
		if m.chain_status_panel != null and is_instance_valid(m.chain_status_panel) and m.chain_status_panel.visible:
			layout_chain_status_panel()
	else:
		var fallback_ent: Dictionary = _pick_boss_bar_entity(true)
		if not fallback_ent.is_empty():
			_apply_boss_bar_entity(fallback_ent, true)
		elif m.boss_bar_label != null and is_instance_valid(m.boss_bar_label):
			m.boss_bar_label.text = ""
		if was_visible and m.chain_status_panel != null and is_instance_valid(m.chain_status_panel) and m.chain_status_panel.visible:
			layout_chain_status_panel()

func _make_verb_chip(vd: Dictionary) -> Button:
	var col: Color = vd["col"]
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(60, 70)
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = str(vd["tip"])
	btn.add_theme_stylebox_override("normal", make_card_style(col.darkened(0.38), Color(0.08, 0.07, 0.085, 0.96), 2))
	btn.add_theme_stylebox_override("hover", make_card_style(col.lightened(0.18), Color(0.14, 0.12, 0.15, 0.98), 2))
	btn.add_theme_stylebox_override("pressed", make_card_style(Color.WHITE, Color(0.05, 0.045, 0.06, 1.0), 2))

	var curtain := ColorRect.new()
	curtain.position = Vector2(2, 2)
	curtain.size = Vector2(56, 0)
	curtain.color = Color(0.01, 0.01, 0.02, 0.66)
	curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(curtain)
	_attach_slot_frame_9slice(btn, Color(0.92, 0.86, 0.74, 0.72))

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 3
	vb.offset_right = -3
	vb.offset_top = 3
	vb.offset_bottom = -3
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 1)

	var bk := Label.new()
	bk.text = str(vd["bind"])
	bk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bk.add_theme_font_size_override("font_size", 9)
	bk.add_theme_color_override("font_color", col.lightened(0.25))
	bk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(bk)

	var vkey: String = str(vd["key"])
	var ic_tex: Texture2D = IconBank.get_verb_icon(vkey)
	var ic_rect := _make_icon_rect(ic_tex, 30)
	vb.add_child(ic_rect)

	var nm := Label.new()
	nm.text = str(vd["name"])
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 10)
	nm.add_theme_color_override("font_color", Color("#ddd6c7"))
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(nm)

	btn.add_child(vb)
	btn.pressed.connect(func():
		if m.realtime == null:
			return
		match vkey:
			"melee": m.realtime.trigger_melee()
			"kick": m.realtime.trigger_interact()
			"lure": m.realtime.trigger_lure()
			"act": m.realtime.trigger_interact()
	)
	_verb_chips[vkey] = {"btn": btn, "curtain": curtain, "cd_lbl": bk, "name_lbl": nm, "bind": str(vd["bind"]), "max_cd": float(vd["max_cd"])}
	return btn

func sync_realtime_hud() -> void:
	if not m.realtime_mode or m.realtime == null:
		return
	var cur_hp: int = int(m.player_ent.get("hp", 0))
	var max_hp: int = maxi(1, int(m.player_ent.get("max_hp", 1)))
	var cur_ward: int = int(m.player_ent.get("ward", 0))
	var hp_ratio: float = clampf(float(cur_hp) / float(max_hp), 0.0, 1.0)
	var hp_w: float = _HP_BAR_INNER_W * hp_ratio
	if m.hp_bar_fill != null:
		m.hp_bar_fill.size.x = hp_w
	if _hp_trail_fill != null and is_instance_valid(_hp_trail_fill):
		if _hp_trail_fill.size.x < hp_w:
			_hp_trail_fill.size.x = hp_w
		else:
			_hp_trail_fill.size.x = lerpf(_hp_trail_fill.size.x, hp_w, 0.24)
	if _hp_gauge_mat != null:
		_hp_gauge_mat.set_shader_parameter("pulse_amp", clampf((0.34 - hp_ratio) / 0.34, 0.0, 1.0) if hp_ratio <= 0.34 else 0.0)
	if _hp_ward_fill != null:
		_hp_ward_fill.size.x = _HP_BAR_INNER_W * clampf(float(cur_ward) / float(max_hp), 0.0, 1.0)
	if m.hp_bar_lbl != null:
		m.hp_bar_lbl.text = "%d / %d HP%s" % [cur_hp, max_hp, ("  ·  +%d WARD" % cur_ward) if cur_ward > 0 else ""]
	if m.focus_bar_fill != null:
		var fpct: float = clampf(m.realtime.focus_energy / maxf(1.0, m.realtime.focus_max), 0.0, 1.0)
		m.focus_bar_fill.size.x = _FOCUS_BAR_INNER_W * fpct
		if _focus_gauge_mat != null:
			_focus_gauge_mat.set_shader_parameter("fill_color", Color("#275680") if m.realtime.focus_active else Color("#1a3a58"))
			_focus_gauge_mat.set_shader_parameter("flow_speed", 6.0 if m.realtime.focus_active else 2.8)
			_focus_gauge_mat.set_shader_parameter("shimmer_amp", 0.30 if m.realtime.focus_active else 0.15)
		else:
			m.focus_bar_fill.color = Color("#2e6291") if m.realtime.focus_active else Color("#1e4466")
	if m.focus_bar_lbl != null:
		m.focus_bar_lbl.text = "✦ BULLET-TIME ✦" if m.realtime.focus_active else "FOCUS  [Shift]"
	if m.dash_pip_lbl != null:
		var j_rem: float = m.realtime.jump_cd
		var max_jcd: float = maxf(0.20, float(m.hero_profile.get("jump_cd", 0.35)))
		var is_air_hud: bool = m.realtime.is_player_airborne()
		var bar_col: Color = Color("#366c74") if is_air_hud else (Color("#22464f") if j_rem <= 0.04 else Color("#263038"))
		if _dash_bar_fill != null:
			var dpct: float = 1.0 if is_air_hud else clampf(1.0 - (j_rem / max_jcd), 0.0, 1.0)
			_dash_bar_fill.size.x = _DASH_BAR_INNER_W * dpct
			if _dash_gauge_mat != null:
				_dash_gauge_mat.set_shader_parameter("fill_color", bar_col)
				_dash_gauge_mat.set_shader_parameter("shimmer_amp", 0.24 if is_air_hud else (0.14 if j_rem <= 0.04 else 0.05))
			else:
				_dash_bar_fill.color = bar_col
		if is_air_hud:
			m.dash_pip_lbl.text = "AIRBORNE"
			m.dash_pip_lbl.add_theme_color_override("font_color", Color("#d8e6e8"))
		elif j_rem > 0.04:
			m.dash_pip_lbl.text = "JUMP %.1fs" % j_rem
			m.dash_pip_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
		else:
			m.dash_pip_lbl.text = "JUMP [Spc]"
			m.dash_pip_lbl.add_theme_color_override("font_color", Color("#d8e6e8"))
	# Adaptive Hero-Specific Signature Resource Readout on Vitality Plate!
	var in_raw_hud: float = _get_current_inertia_val()
	var in_cap_hud: float = _get_inertia_cap_val()
	var in_pct_hud: int = int(round(clampf((in_raw_hud / in_cap_hud) * 100.0, 0.0, 100.0)))
	var in_super_hud: bool = (in_raw_hud >= 65.0 or in_pct_hud >= 65)
	if m.lbl_dread != null:
		var q_hud: String = str(m.hero_profile.get("quirk_id", ""))
		if q_hud == "EARTHBREAKER":
			var combo_txt: String = "Pure Steel Maul"
			if m.realtime.get("martial_combos") != null:
				var snap_c: Dictionary = m.realtime.martial_combos.get_hud_snapshot()
				if bool(snap_c.get("active", false)):
					combo_txt = str(snap_c.get("step_display", combo_txt))
			m.lbl_dread.text = ("INERTIA %d%% ★  ·  %s" if in_super_hud else "INERTIA %d%%  ·  %s") % [in_pct_hud, combo_txt]
			var in_col: Color = Color("#fef08a") if (in_super_hud or combo_txt.contains("★")) else (Color("#fb923c") if in_pct_hud >= 30 else Color("#d6c7a8"))
			m.lbl_dread.add_theme_color_override("font_color", in_col)
		elif q_hud == "VEIL_STEP":
			m.lbl_dread.text = "PHANTOM ECLIPSE  ·  Smoke Ambush & 3× Crits"
			m.lbl_dread.add_theme_color_override("font_color", Color("#d8b4fe"))
		elif q_hud == "ALCHEMIST_SAPPER":
			m.lbl_dread.text = "ALCHEMIST  ·  Brass Bellows & 2× Burn"
			m.lbl_dread.add_theme_color_override("font_color", Color("#fb923c"))
		elif q_hud == "CHRONOS_ARCHITECT":
			m.lbl_dread.text = "DEEP CHRONOS %d/%d  ·  Prisms & 0.24× Slow-Mo" % [int(round(m.realtime.focus_energy)), int(round(m.realtime.focus_max))]
			m.lbl_dread.add_theme_color_override("font_color", Color("#7dd3fc"))
	# Tactical Surface Footing & High-Ground Advantage Readouts on Vitality Plate
	var show_foot: bool = false
	if lbl_footing_status != null and is_instance_valid(lbl_footing_status):
		if m.realtime.has_method("get_footing_modifiers") and not m.player_ent.is_empty():
			var fm_d: Dictionary = m.realtime.call("get_footing_modifiers", m.player_ent) as Dictionary
			var flbl: String = str(fm_d.get("hud_label", ""))
			if not flbl.is_empty():
				lbl_footing_status.text = flbl
				var fcol_v: Variant = fm_d.get("hud_col", Color("#7dd3fc"))
				lbl_footing_status.add_theme_color_override("font_color", fcol_v if fcol_v is Color else Color("#7dd3fc"))
				lbl_footing_status.visible = true
				show_foot = true
			else:
				lbl_footing_status.visible = false
		else:
			lbl_footing_status.visible = false
	var show_hg: bool = false
	if lbl_high_ground != null and is_instance_valid(lbl_high_ground):
		var hg_tiers_v: Variant = m.realtime.get("aim_high_ground_tiers")
		var hg_lbl_v: Variant = m.realtime.get("aim_high_ground_label")
		var hg_tiers: int = int(hg_tiers_v) if hg_tiers_v != null else 0
		var hg_lbl: String = str(hg_lbl_v) if hg_lbl_v != null else ""
		if hg_tiers >= 1 and not hg_lbl.is_empty():
			lbl_high_ground.text = hg_lbl
			lbl_high_ground.add_theme_color_override("font_color", Color("#fb923c") if hg_tiers >= 2 else Color("#fde047"))
			lbl_high_ground.visible = true
			show_hg = true
		else:
			lbl_high_ground.visible = false
	if _tactical_status_row != null and is_instance_valid(_tactical_status_row):
		_tactical_status_row.visible = show_foot or show_hg
	# Dramatic Waterfall Flash [E] Grotto Catch Banner
	if lbl_flume_flash != null and is_instance_valid(lbl_flume_flash):
		var fl_act_v: Variant = m.realtime.get("flume_catch_window_active")
		var fl_act: bool = bool(fl_act_v) if fl_act_v != null else false
		if fl_act:
			var fl_txt_v: Variant = m.realtime.get("flume_catch_prompt")
			var fl_txt: String = str(fl_txt_v) if fl_txt_v != null else ""
			if fl_txt.is_empty():
				fl_txt = "⚡ [E] CATCH GROTTO LEDGE!"
			lbl_flume_flash.text = fl_txt
			lbl_flume_flash.visible = true
			if _flume_flash_panel != null and is_instance_valid(_flume_flash_panel):
				_flume_flash_panel.visible = true
				var fl_pulse: float = 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.015)
				_flume_flash_panel.pivot_offset = _flume_flash_panel.size * 0.5
				var sc_f: float = lerpf(1.0, 1.045, fl_pulse)
				_flume_flash_panel.scale = Vector2(sc_f, sc_f)
				_flume_flash_panel.modulate = Color(1.0, lerpf(0.92, 1.08, fl_pulse), lerpf(0.86, 1.04, fl_pulse), 1.0)
		else:
			lbl_flume_flash.visible = false
			if _flume_flash_panel != null and is_instance_valid(_flume_flash_panel):
				_flume_flash_panel.visible = false
				_flume_flash_panel.scale = Vector2.ONE
				_flume_flash_panel.modulate = Color.WHITE
	# Adaptive LMB / E / Q labels for our 4 Heroes!
	if _verb_chips.has("melee") and is_instance_valid(_verb_chips["melee"].get("name_lbl")):
		(_verb_chips["melee"]["name_lbl"] as Label).text = str(m.hero_profile.get("lmb_label", "Cleave"))
		(_verb_chips["melee"]["btn"] as Button).tooltip_text = "Left-Click (%s):\n%s" % [str(m.hero_profile.get("lmb_label", "Cleave")), str(m.hero_profile.get("lmb_desc", ""))]
	if _verb_chips.has("kick") and is_instance_valid(_verb_chips["kick"].get("name_lbl")):
		var cur_hid_rt: String = str(m.hero_data.get("id", "crag_forge"))
		if cur_hid_rt == "crag_forge":
			(_verb_chips["kick"]["name_lbl"] as Label).text = "Titan Kick"
			(_verb_chips["kick"]["btn"] as Button).tooltip_text = "E (Titan Kick / Act):\nSmart Interact & Titan Kick (STR 6) — kick Boulders, Casks, Braziers & foes, or use Doors/Shrines/Valves."
		else:
			(_verb_chips["kick"]["name_lbl"] as Label).text = str(m.hero_profile.get("rmb_label", "Kick / Act"))
			(_verb_chips["kick"]["btn"] as Button).tooltip_text = "E (%s):\n%s" % [str(m.hero_profile.get("rmb_label", "Kick / Act")), str(m.hero_profile.get("rmb_desc", ""))]
	if _verb_chips.has("lure") and is_instance_valid(_verb_chips["lure"].get("name_lbl")):
		(_verb_chips["lure"]["name_lbl"] as Label).text = str(m.hero_profile.get("q_label", "Lure"))
		(_verb_chips["lure"]["btn"] as Button).tooltip_text = "Q / Middle-Click: Hitman Slag Coin Lure!\nPulls the nearest UNWARY patrol right into your traps."
	# Smooth cooldown wipes on physical verb chips
	var v_cds: Dictionary = {"melee": m.realtime.melee_cd, "kick": m.realtime.kick_cd, "lure": m.realtime.lure_cd}
	var v_maxs: Dictionary = {
		"melee": float(m.hero_profile.get("melee_cd", 0.30)),
		"kick": float(m.hero_profile.get("kick_cd", 0.38)),
		"lure": 1.60,
	}
	for vk in v_cds.keys():
		if _verb_chips.has(vk):
			var vc: Dictionary = _verb_chips[vk]
			var rem_v: float = float(v_cds[vk])
			var max_v: float = maxf(0.1, float(v_maxs.get(vk, vc["max_cd"])))
			var curt: ColorRect = vc["curtain"]
			var blbl: Label = vc["cd_lbl"]
			if is_instance_valid(curt):
				curt.color = Color(0.01, 0.01, 0.02, 0.66)
				curt.size.y = 58.0 * clampf(rem_v / max_v, 0.0, 1.0)
			if is_instance_valid(blbl):
				blbl.text = ("%.1fs" % rem_v) if rem_v > 0.08 else str(vc["bind"])
	# Smooth cooldown curtains, countdown labels & Inertia Supercharge border pulse on active cards
	if m.ability_bar != null:
		var super_pulse: float = 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.012)
		for ch in m.ability_bar.get_children():
			if ch is Button and ch.has_meta("ab_id") and ch.has_meta("cd_lbl"):
				var aid_b: String = str(ch.get_meta("ab_id"))
				var cl_n: Label = ch.get_meta("cd_lbl")
				var rem_s: float = m.realtime.get_ability_cd_sec(aid_b)
				var max_s: float = maxf(0.8, float(ch.get_meta("cd_max", 2.0)))
				if ch.has_meta("cd_curtain"):
					var curt_s: ColorRect = ch.get_meta("cd_curtain")
					if is_instance_valid(curt_s):
						curt_s.size.y = 60.0 * clampf(rem_s / max_s, 0.0, 1.0)
				if is_instance_valid(cl_n):
					if rem_s > 0.05:
						cl_n.text = "%.1fs" % rem_s
						cl_n.add_theme_color_override("font_color", Color("#fbbf24"))
					else:
						cl_n.text = ""
				if bool(ch.get_meta("is_torv_active", false)) and ch.has_meta("slot_normal_sb"):
					var nsb: StyleBoxFlat = ch.get_meta("slot_normal_sb") as StyleBoxFlat
					if nsb != null:
						var base_acol: Color = ch.get_meta("ab_color", Color("#fb923c"))
						if rem_s <= 0.05 and in_super_hud:
							nsb.border_color = Color("#fb923c").lerp(Color("#fef08a"), super_pulse)
							nsb.set_border_width_all(3)
							nsb.border_width_bottom = 4
							nsb.shadow_color = Color(0.99, 0.88, 0.35, lerpf(0.36, 0.72, super_pulse))
							nsb.shadow_size = 11
						else:
							nsb.border_color = base_acol.lerp(Color("#c89b44"), 0.35) if rem_s <= 0.05 else Color("#3a363c")
							nsb.set_border_width_all(2)
							nsb.border_width_bottom = 3
							nsb.shadow_color = Color(0.0, 0.0, 0.01, 0.78)
							nsb.shadow_size = 9
	_sync_level_up_pill()

func _is_painted_portrait_active() -> bool:
	return true if m == null else (bool(m.get("painted_portraits_enabled")) or not _live_portrait_mounted)

func sync_portrait_display_mode() -> void:
	var use_painted: bool = true if m == null else bool(m.get("painted_portraits_enabled"))
	if use_painted or live_portrait == null or not is_instance_valid(live_portrait) or not _live_portrait_mounted:
		if _hero_portrait_rect != null and is_instance_valid(_hero_portrait_rect):
			_hero_portrait_rect.visible = true
		if live_portrait != null and is_instance_valid(live_portrait):
			live_portrait.visible = false
			live_portrait.set_process(false)
			var lp_vp: SubViewport = live_portrait.get_subviewport()
			if lp_vp != null:
				lp_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		live_portrait.visible = true
		if _hero_portrait_rect != null and is_instance_valid(_hero_portrait_rect):
			_hero_portrait_rect.visible = false
		live_portrait.set_process(true)
		live_portrait.set_vitality(_pp_vitality)
		live_portrait.set_arena_state(_pp_fire_glow, 0.0, 0.0, _pp_slow_mo)
		var lp_vp: SubViewport = live_portrait.get_subviewport()
		if lp_vp != null:
			lp_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS

func step_hud_fx(delta: float) -> void:
	var dt: float = clampf(delta, 0.0, 0.10)
	var rm_on: bool = m != null and bool(m.get("reduced_motion_enabled"))
	if not rm_on:
		_pp_time += dt
	_pp_hit_flash = maxf(0.0, _pp_hit_flash - dt * 4.2)
	var smooth_a: float = clampf(dt * 10.0, 0.0, 1.0)
	_pp_cur_vitality = lerpf(_pp_cur_vitality, _pp_vitality, smooth_a)
	_pp_cur_fire_glow = lerpf(_pp_cur_fire_glow, _pp_fire_glow, smooth_a)
	_pp_cur_slow_mo = lerpf(_pp_cur_slow_mo, _pp_slow_mo, smooth_a)
	_pp_cur_stealth = lerpf(_pp_cur_stealth, _pp_stealth, smooth_a)
	if _painted_portrait_mat != null:
		_painted_portrait_mat.set_shader_parameter("u_time", _pp_time)
		_painted_portrait_mat.set_shader_parameter("u_vitality", _pp_cur_vitality)
		_painted_portrait_mat.set_shader_parameter("u_fire_glow", _pp_cur_fire_glow)
		_painted_portrait_mat.set_shader_parameter("u_slow_mo", _pp_cur_slow_mo)
		_painted_portrait_mat.set_shader_parameter("u_stealth", _pp_cur_stealth)
		_painted_portrait_mat.set_shader_parameter("u_hit_flash", _pp_hit_flash)
		_painted_portrait_mat.set_shader_parameter("u_reduced_motion", 1.0 if rm_on else 0.0)

func trigger_portrait_expression(kind: String, intensity: float = 1.0, dir_x: float = 0.0) -> void:
	if kind in ["HIT", "HEAVY_HIT", "FLINCH"]:
		_pp_hit_flash = maxf(_pp_hit_flash, clampf(intensity, 0.35, 1.0))
	elif kind in ["PARRY", "APEX", "CRIT"]:
		_pp_hit_flash = maxf(_pp_hit_flash, clampf(0.45 * intensity, 0.0, 1.0))
	if live_portrait != null and is_instance_valid(live_portrait) and not _is_painted_portrait_active():
		live_portrait.trigger_expression(kind, intensity, dir_x)

func trigger_portrait_hair_gust(strength: float = 1.0, dir_x: float = 0.0) -> void:
	if live_portrait != null and is_instance_valid(live_portrait) and not _is_painted_portrait_active():
		live_portrait.trigger_hair_gust(strength, dir_x)

func glance_portrait_toward(dir_x: float, dir_y: float = 0.0, duration: float = 0.42) -> void:
	if live_portrait != null and is_instance_valid(live_portrait) and not _is_painted_portrait_active():
		live_portrait.glance_toward(dir_x, dir_y, duration)

func set_portrait_arena_state(fire_glow: float, wet_level: float, soot_level: float, slow_mo: float) -> void:
	_pp_fire_glow = clampf(fire_glow, 0.0, 1.0)
	_pp_slow_mo = clampf(slow_mo, 0.0, 1.0)
	if live_portrait != null and is_instance_valid(live_portrait) and not _is_painted_portrait_active():
		live_portrait.set_arena_state(fire_glow, wet_level, soot_level, slow_mo)

func sync_portrait_state(vitality: float, fire_glow: float, wet_level: float, soot_level: float, slow_mo: float, aim_yaw: float, aim_pitch: float, cold_breath: float = 0.0, combat_intensity: float = 0.0) -> void:
	_pp_vitality = clampf(vitality, 0.0, 1.0)
	_pp_fire_glow = clampf(fire_glow, 0.0, 1.0)
	_pp_slow_mo = clampf(slow_mo, 0.0, 1.0)
	if live_portrait != null and is_instance_valid(live_portrait) and not _is_painted_portrait_active():
		live_portrait.set_vitality(vitality)
		live_portrait.set_arena_state(fire_glow, wet_level, soot_level, slow_mo)
		live_portrait.set_aim_look(aim_yaw, aim_pitch)
		live_portrait.set_cold_breath(cold_breath)
		live_portrait.set_combat_intensity(combat_intensity)

func set_portrait_world_backdrop(tex: Texture2D, blend: float = 1.0) -> void:
	if live_portrait != null and is_instance_valid(live_portrait) and not _is_painted_portrait_active():
		live_portrait.set_live_world_backdrop(tex, blend)

func set_portrait_world_backdrop_sync(updated_this_frame: bool, active_60hz: bool) -> void:
	if live_portrait != null and is_instance_valid(live_portrait) and not _is_painted_portrait_active() and live_portrait.has_method("set_live_world_backdrop_sync"):
		live_portrait.set_live_world_backdrop_sync(updated_this_frame, active_60hz)

func sync_portrait_world_lighting(data: Dictionary) -> void:
	_pp_stealth = clampf(float(data.get("stealth_conceal", 0.0)), 0.0, 1.0)
	if live_portrait != null and is_instance_valid(live_portrait) and not _is_painted_portrait_active() and live_portrait.has_method("set_world_lighting"):
		live_portrait.set_world_lighting(data)
	if _combo_border_timer <= 0.0 and _combo_border_phase.is_empty():
		var want_stealth_border: bool = float(data.get("stealth_conceal", 0.0)) > 0.45
		if want_stealth_border and not _portrait_stealth_border_active:
			_portrait_stealth_border_active = true
			_apply_portrait_border_style(Color("#4a6694"), 3, 0.38, 7)
		elif (not want_stealth_border) and _portrait_stealth_border_active:
			_portrait_stealth_border_active = false
			_apply_portrait_border_style(Color("#d4a44a"), 2, 0.0, 0)

func trigger_portrait_spell_flash(col: Color, dir_x: float = 0.0, intensity: float = 1.0) -> void:
	if live_portrait != null and is_instance_valid(live_portrait) and not _is_painted_portrait_active() and live_portrait.has_method("trigger_spell_flash"):
		live_portrait.trigger_spell_flash(col, dir_x, intensity)

func set_portrait_anticipation(charge_ratio: float) -> void:
	if live_portrait != null and is_instance_valid(live_portrait) and not _is_painted_portrait_active() and live_portrait.has_method("set_anticipation"):
		live_portrait.set_anticipation(charge_ratio)

func _apply_portrait_frame_scale() -> void:
	if _portrait_frame_panel == null or not is_instance_valid(_portrait_frame_panel):
		return
	if _portrait_frame_panel.size.x > 0.0 and _portrait_frame_panel.size.y > 0.0:
		_portrait_frame_panel.pivot_offset = _portrait_frame_panel.size * 0.5
	_portrait_frame_panel.scale = Vector2(_portrait_frame_pop, _portrait_frame_pop)

func _apply_portrait_border_style(col: Color, width_px: int, glow_alpha: float = 0.0, glow_size: int = 0) -> void:
	if _portrait_frame_sb == null:
		return
	_portrait_frame_sb.border_color = col
	_portrait_frame_sb.border_width_left = width_px
	_portrait_frame_sb.border_width_right = width_px
	_portrait_frame_sb.border_width_top = width_px
	_portrait_frame_sb.border_width_bottom = width_px
	if glow_alpha > 0.01 and glow_size > 0:
		_portrait_frame_sb.shadow_color = Color(col.r, col.g, col.b, glow_alpha)
		_portrait_frame_sb.shadow_size = glow_size
		_portrait_frame_sb.shadow_offset = Vector2.ZERO
	else:
		_portrait_frame_sb.shadow_color = Color(0.0, 0.0, 0.02, 0.85)
		_portrait_frame_sb.shadow_size = 8
		_portrait_frame_sb.shadow_offset = Vector2(2, 3)

func clear_combo_glint_border() -> void:
	_combo_border_phase = ""
	_combo_border_timer = 0.0
	_portrait_frame_pop = 1.0
	_apply_portrait_frame_scale()
	var still_stealth: bool = false
	if live_portrait != null and is_instance_valid(live_portrait) and live_portrait.has_method("get_diegetic_state"):
		still_stealth = float(live_portrait.get_diegetic_state().get("stealth_conceal", 0.0)) > 0.45
	if still_stealth:
		_portrait_stealth_border_active = true
		_apply_portrait_border_style(Color("#4a6694"), 3, 0.38, 7)
	else:
		_portrait_stealth_border_active = false
		_apply_portrait_border_style(Color("#d4a44a"), 2, 0.0, 0)
	if _portrait_combo_lbl != null and is_instance_valid(_portrait_combo_lbl) and _combo_lbl_timer <= 0.0:
		_portrait_combo_lbl.visible = false

func get_portrait_combo_border_width() -> int:
	return _portrait_frame_sb.border_width_left if _portrait_frame_sb != null else 2

func get_portrait_combo_phase() -> String:
	return _combo_border_phase

func notify_combo_beat(phase: String, combo_name: String, grade: String, accent_col: Color, dir_v: Vector2 = Vector2.RIGHT) -> void:
	## Synchronized Peripheral Vision Ring + Spectator/Replay 3D Portrait FACS Choreography!
	## Zero edits to LivePortrait3D.gd — uses existing outer PanelContainer StyleBoxFlat + FACS hooks.
	_combo_border_phase = phase
	match phase:
		"STEP":
			_combo_border_timer = 0.52
			_apply_portrait_border_style(Color("#e59838"), 3, 0.42, 6)
			glance_portrait_toward(dir_v.x, dir_v.y, 0.34)
			set_portrait_anticipation(0.55)
		"GLINT_OPEN":
			_combo_border_timer = 0.44
			_apply_portrait_border_style(Color("#fef08a"), 5, 0.95, 15)
			_portrait_frame_pop = 1.045
			_apply_portrait_frame_scale()
			set_portrait_anticipation(1.0)
			trigger_portrait_spell_flash(Color("#fde047"), dir_v.x, 1.22)
			if _portrait_combo_lbl != null and is_instance_valid(_portrait_combo_lbl):
				_portrait_combo_lbl.text = "★ GLINT!"
				_portrait_combo_lbl.add_theme_color_override("font_color", Color("#fef08a"))
				_portrait_combo_lbl.visible = true
				_combo_lbl_timer = 0.38
		"FINISHER":
			_combo_border_timer = 0.72
			_apply_portrait_border_style(accent_col, 5, 0.92, 14)
			_portrait_frame_pop = 1.055
			_apply_portrait_frame_scale()
			set_portrait_anticipation(0.0)
			trigger_portrait_expression("APEX" if grade == "PERFECT" else "COMBO", 1.25, dir_v.x)
			trigger_portrait_hair_gust(1.15, dir_v.x)
			trigger_portrait_spell_flash(accent_col, dir_v.x, 1.35)
			if _portrait_combo_lbl != null and is_instance_valid(_portrait_combo_lbl):
				_portrait_combo_lbl.text = "★ PERFECT!" if grade == "PERFECT" else ("✦ %s" % combo_name.left(13))
				_portrait_combo_lbl.add_theme_color_override("font_color", Color("#fef08a") if grade == "PERFECT" else accent_col.lightened(0.22))
				_portrait_combo_lbl.visible = true
				_combo_lbl_timer = 0.95
		"DROP":
			_combo_border_timer = 0.32
			_portrait_frame_pop = 1.0
			_apply_portrait_frame_scale()
			_apply_portrait_border_style(Color("#991b1b"), 2, 0.0, 0)
			set_portrait_anticipation(0.0)
			trigger_portrait_expression("FLINCH", 0.72, dir_v.x)
			if _portrait_combo_lbl != null and is_instance_valid(_portrait_combo_lbl):
				_portrait_combo_lbl.visible = false
				_combo_lbl_timer = 0.0

func tick_combo_portrait_chrome(real_dt: float) -> void:
	if absf(_portrait_frame_pop - 1.0) > 0.0005:
		var dt_pop: float = maxf(0.0, real_dt)
		_portrait_frame_pop = lerpf(_portrait_frame_pop, 1.0, clampf(1.0 - exp(-dt_pop * 14.0), 0.0, 1.0))
		if absf(_portrait_frame_pop - 1.0) < 0.001:
			_portrait_frame_pop = 1.0
		_apply_portrait_frame_scale()
	if _combo_lbl_timer > 0.0:
		_combo_lbl_timer = maxf(0.0, _combo_lbl_timer - real_dt)
		if _combo_lbl_timer <= 0.0 and _portrait_combo_lbl != null and is_instance_valid(_portrait_combo_lbl):
			_portrait_combo_lbl.visible = false
	if _combo_border_timer > 0.0:
		_combo_border_timer = maxf(0.0, _combo_border_timer - real_dt)
		if _combo_border_timer <= 0.0 and _combo_border_phase != "GLINT_OPEN":
			clear_combo_glint_border()

func _get_pending_level_ups() -> int:
	if m == null:
		return 0
	var v: Variant = m.get("pending_level_ups")
	return int(v) if v != null else 0

func _get_hero_level() -> int:
	if m == null:
		return 1
	var v: Variant = m.get("hero_level")
	return maxi(1, int(v)) if v != null else 1

func _get_ability_morph_id(aid: String) -> String:
	if m == null or aid.is_empty():
		return ""
	var am_v: Variant = m.get("ability_morphs")
	if am_v is Dictionary:
		return str((am_v as Dictionary).get(aid, ""))
	return ""

func _get_ability_cd_max_rt(ab: Dictionary) -> float:
	if ab.has("cooldown_sec") and float(ab.get("cooldown_sec", 0.0)) > 0.0:
		return maxf(0.75, float(ab["cooldown_sec"]))
	return maxf(0.75, float(int(ab.get("cooldown", 1))) * 1.45 * float(m.hero_profile.get("spell_cd_mult", 1.0)))

func _get_current_inertia_val() -> float:
	if m == null or m.realtime == null:
		return 0.0
	return maxf(0.0, float(m.realtime.torvald_momentum))

func _get_inertia_cap_val() -> float:
	if m == null:
		return 100.0
	var base_cap: float = float(m.hero_profile.get("inertia_cap", 100.0))
	var bonus_cap: float = float(m.player_ent.get("inertia_cap_bonus", 0.0)) if (m.player_ent is Dictionary) else 0.0
	return maxf(1.0, base_cap + bonus_cap)

func _sync_level_up_pill() -> void:
	if _btn_level_up == null or not is_instance_valid(_btn_level_up):
		return
	var pend: int = _get_pending_level_ups()
	_btn_level_up.visible = (pend > 0)
	if pend <= 0:
		return
	_btn_level_up.text = "▲ LEVEL UP! (+%d) [U]" % pend
	if _btn_level_up_sb != null:
		var pulse: float = 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.008)
		_btn_level_up_sb.border_color = Color("#f59e0b").lerp(Color("#fef08a"), pulse)
		_btn_level_up_sb.shadow_color = Color(0.98, 0.80, 0.08, lerpf(0.36, 0.78, pulse))

func _make_core_action_badge(key_txt: String, action_txt: String, accent: Color, tip_txt: String) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(72, 70)
	badge.tooltip_text = tip_txt
	var bsb := make_card_style(Color("#6b5535"), Color(0.042, 0.038, 0.048, 0.94), 1)
	bsb.content_margin_left = 4
	bsb.content_margin_right = 4
	bsb.content_margin_top = 4
	bsb.content_margin_bottom = 4
	badge.add_theme_stylebox_override("panel", bsb)
	_attach_slot_frame_9slice(badge, Color(0.76, 0.68, 0.56, 0.58))
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 3)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var strip := ColorRect.new()
	strip.custom_minimum_size = Vector2(36, 2)
	strip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	strip.color = Color(accent.r, accent.g, accent.b, 0.58)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(strip)
	var kl := Label.new()
	kl.text = "[%s]" % key_txt
	kl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kl.add_theme_font_size_override("font_size", 10)
	kl.add_theme_color_override("font_color", Color("#f3e6cc"))
	m._style_outlined_label(kl, 2)
	_apply_display_font(kl)
	kl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(kl)
	var al := Label.new()
	al.text = action_txt
	al.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	al.add_theme_font_size_override("font_size", 10)
	al.add_theme_color_override("font_color", Color("#c6bba6"))
	al.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(al)
	badge.add_child(vb)
	return badge

func refresh_hud() -> void:
	if m.player_ent.get("brace_ring") != null and is_instance_valid(m.player_ent["brace_ring"]):
		var ring: Polygon2D = m.player_ent["brace_ring"]
		ring.visible = m.braced and not m.realtime_mode

	var cur_hp: int = int(m.player_ent.get("hp", 0))
	var max_hp: int = maxi(1, int(m.player_ent.get("max_hp", 1)))
	var cur_ward: int = int(m.player_ent.get("ward", 0))
	var hp_w_r: float = _HP_BAR_INNER_W * clampf(float(cur_hp) / float(max_hp), 0.0, 1.0)
	if m.hp_bar_fill != null:
		m.hp_bar_fill.size.x = hp_w_r
	if _hp_trail_fill != null and is_instance_valid(_hp_trail_fill):
		if _hp_trail_fill.size.x < hp_w_r or not m.realtime_mode:
			_hp_trail_fill.size.x = hp_w_r
	if _hp_ward_fill != null:
		_hp_ward_fill.size.x = _HP_BAR_INNER_W * clampf(float(cur_ward) / float(max_hp), 0.0, 1.0)
	if m.hp_bar_lbl != null:
		m.hp_bar_lbl.text = "%d / %d HP%s" % [cur_hp, max_hp, ("  ·  +%d WARD" % cur_ward) if cur_ward > 0 else ""]

	m.lbl_status.text = "%s  Lv %d · ✦ %d Slag" % [str(m.player_ent.get("name", "Hero")), _get_hero_level(), m.xp_total]
	_sync_level_up_pill()
	var cur_hid_p: String = str(m.hero_data.get("id", "crag_forge"))
	if cur_hid_p != _hero_portrait_hid:
		_hero_portrait_hid = cur_hid_p
		if _hero_portrait_rect != null and is_instance_valid(_hero_portrait_rect):
			_hero_portrait_rect.texture = IconBank.get_hero_portrait(cur_hid_p)
		if live_portrait != null and is_instance_valid(live_portrait):
			var ok_lp: bool = live_portrait.set_hero(cur_hid_p)
			_live_portrait_mounted = ok_lp
			sync_portrait_display_mode()
	var vit_r: float = clampf(float(cur_hp) / float(max_hp), 0.0, 1.0)
	_pp_vitality = vit_r
	if _painted_portrait_mat != null:
		_painted_portrait_mat.set_shader_parameter("u_reduced_motion", 1.0 if (m != null and bool(m.get("reduced_motion_enabled"))) else 0.0)
	if live_portrait != null and is_instance_valid(live_portrait) and not _is_painted_portrait_active():
		live_portrait.set_vitality(vit_r)
	if m.lbl_biome != null:
		var disp_d: int = int(m.call("get_display_depth")) if m.has_method("get_display_depth") else m.depth
		var depth_tag: String = "D%d BOSS" % disp_d if (not m.is_puzzle_mode and disp_d % 3 == 0) else ("Trial" if m.is_puzzle_mode else "D%d" % disp_d)
		m.lbl_biome.text = "%s · %s" % [depth_tag, m.current_room_name]
	if m.lbl_dread != null:
		var p_nm: String = str(m.hero_passive.get("name", "Crucible Hero"))
		m.lbl_dread.text = p_nm
		m.lbl_dread.tooltip_text = "%s\n%s" % [p_nm, str(m.hero_passive.get("desc", ""))]
		if _passive_icon_rect != null and is_instance_valid(_passive_icon_rect):
			_passive_icon_rect.texture = IconBank.get_passive_icon(str(m.hero_passive.get("id", "")))
	if m.btn_lantern != null:
		_set_util_btn_icon(m.btn_lantern, "ui_lantern" if m.lantern_lit else "ui_lantern_off")
	if m.chain_status_panel != null and m.chain_status_label != null:
		if not m.realtime_mode and m._has_active_physics_chain():
			m.chain_status_label.text = m.combo.get_in_motion_label()
			m.chain_status_panel.visible = true
		elif not m.realtime_mode:
			m.chain_status_panel.visible = false

	# Hide combat HUD chrome cleanly during Map Maker Edit Mode (restored automatically in Playtest & Gameplay!)
	var hide_for_mm_edit: bool = (m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing)
	refresh_boss_bar()
	if m.chain_status_panel != null and is_instance_valid(m.chain_status_panel) and m.chain_status_panel.visible:
		layout_chain_status_panel()

	for hc_mm in m.hud_chrome_nodes:
		if hc_mm != null and is_instance_valid(hc_mm):
			hc_mm.visible = (not m.clip_mode) and (not m.intro_pan_active) and (not hide_for_mm_edit)

	# Compact Hitman Objectives, Crucible Condition & Live Accident Challenges Card!
	if m.obj_panel != null and m.obj_list_box != null:
		var all_locks_hud: Array = m.get_all_seal_locks()
		var locked_locks_hud: Array = m.get_locked_seal_locks()
		var show_obj: bool = (not m.is_puzzle_mode) and (not m.is_sandbox_mode) and (not hide_for_mm_edit) and (not m.clip_mode) and (not m.intro_pan_active) and (not m.overseer_ids.is_empty() or not all_locks_hud.is_empty() or not m.accident_challenges.is_empty())
		m.obj_panel.visible = show_obj
		if show_obj:
			for och in m.obj_list_box.get_children():
				och.queue_free()
			var living_ov: Array = m.get_living_overseers()
			var ov_row := HBoxContainer.new()
			ov_row.add_theme_constant_override("separation", 6)
			ov_row.mouse_filter = Control.MOUSE_FILTER_PASS
			ov_row.add_child(_make_icon_rect(IconBank.get_icon("ui_crown" if (not living_ov.is_empty() or not locked_locks_hud.is_empty()) else "verb_act"), 15))
			var ov_lbl := Label.new()
			ov_lbl.add_theme_font_size_override("font_size", 11)
			_apply_display_font(ov_lbl)
			ov_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
			if not living_ov.is_empty():
				var ov_names := PackedStringArray()
				for ov_e in living_ov:
					ov_names.append(str(ov_e.get("name", "Overseer")))
				ov_lbl.text = "OVERSEERS: %d LEFT" % living_ov.size()
				ov_lbl.add_theme_color_override("font_color", Color("#f2d179"))
				ov_lbl.tooltip_text = "Floor Overseer Target(s): %s\nEliminate all Overseers to unseal the Descending Stairs!" % ", ".join(ov_names)
			elif not locked_locks_hud.is_empty():
				ov_lbl.text = "SEAL VALVES: %d LEFT" % locked_locks_hud.size()
				ov_lbl.add_theme_color_override("font_color", Color("#5eead4"))
				ov_lbl.tooltip_text = "Release all pressurized Facility Seal Lock Valves ([E] 1.25s crank) to unlock the Descent Hatch!"
			else:
				ov_lbl.text = "EXIT HATCH UNSEALED"
				ov_lbl.add_theme_color_override("font_color", Color("#7be098"))
				ov_lbl.tooltip_text = "All Overseers & Seal Locks cleared! Reach the Descent Hatch, lose or clear nearby pursuers, and unlatch ([E] 1.5s)."
			ov_row.add_child(ov_lbl)
			m.obj_list_box.add_child(ov_row)

			if not all_locks_hud.is_empty():
				var lk_done: int = all_locks_hud.size() - locked_locks_hud.size()
				var lk_lbl := Label.new()
				lk_lbl.text = "⚙ SEAL LOCKS: %d / %d" % [lk_done, all_locks_hud.size()]
				lk_lbl.add_theme_font_size_override("font_size", 11)
				lk_lbl.add_theme_color_override("font_color", Color("#7be098") if locked_locks_hud.is_empty() else Color("#5eead4"))
				lk_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
				lk_lbl.tooltip_text = "Pressurized shaft interlocks distributed across facility wings. Crank each valve with [E] (1.25s, interrupted by hits)."
				m.obj_list_box.add_child(lk_lbl)

			if bool(m.garrison_lockdown):
				var ld_lbl := Label.new()
				ld_lbl.text = "⚠ GARRISON LOCKDOWN"
				ld_lbl.add_theme_font_size_override("font_size", 11)
				ld_lbl.add_theme_color_override("font_color", Color("#fda4af"))
				ld_lbl.mouse_filter = Control.MOUSE_FILTER_PASS
				ld_lbl.tooltip_text = "Alarm active! Open security bulkheads slammed shut & alerted pursuers move faster. Weight floor switches or break LOS!"
				m.obj_list_box.add_child(ld_lbl)

			var cond_id: String = str(m.crucible_condition.get("id", "CLEAR"))
			if cond_id != "" and cond_id != "CLEAR":
				var clbl := Label.new()
				clbl.text = "✦ %s" % str(m.crucible_condition.get("name", ""))
				clbl.add_theme_font_size_override("font_size", 11)
				clbl.add_theme_color_override("font_color", Color("#8ad3f5"))
				clbl.mouse_filter = Control.MOUSE_FILTER_PASS
				clbl.tooltip_text = "Active Crucible Condition:\n%s" % str(m.crucible_condition.get("desc", ""))
				m.obj_list_box.add_child(clbl)

			for ac in m.accident_challenges:
				var is_done: bool = bool(ac.get("done", false))
				var acl := Label.new()
				var rew_s: int = int(ac.get("reward_slag", 50))
				var ac_title: String = _strip_leading_emoji(str(ac.get("title", "")))
				acl.text = ("✦ %s (+%d)" % [ac_title, rew_s]) if is_done else ("◇ %s" % ac_title)
				acl.add_theme_font_size_override("font_size", 11)
				acl.add_theme_color_override("font_color", Color("#7be098") if is_done else Color("#cfc8ba"))
				acl.mouse_filter = Control.MOUSE_FILTER_PASS
				acl.tooltip_text = "%s\n%s\nReward: +%d Slag & +25 Focus%s" % [
					ac_title, str(ac.get("desc", "")), rew_s, " (COMPLETED!)" if is_done else ""
				]
				m.obj_list_box.add_child(acl)

	m.stack_panel.visible = (not m.realtime_mode) and (not m.spell_stack.is_empty())
	if m.stack_panel.visible:
		for ch in m.stack_list.get_children():
			ch.queue_free()
		var s_hdr := Label.new()
		s_hdr.text = "📚 KINETIC STACK (%d · LIFO)" % m.spell_stack.size()
		s_hdr.add_theme_color_override("font_color", Color("#fbbf24"))
		m.stack_list.add_child(s_hdr)
		for si in range(m.spell_stack.size() - 1, -1, -1):
			var it: Dictionary = m.spell_stack.items[si]
			var sl := Label.new()
			var sab: Dictionary = it.get("ability", {})
			sl.text = "%s %d. %s %s" % ["▶" if si == m.spell_stack.size() - 1 else "·", si + 1, str(sab.get("icon", "✦")), str(sab.get("name", "Ability")).left(20)]
			m.stack_list.add_child(sl)

	for ch in m.relic_bar.get_children():
		ch.queue_free()
	for r_i in range(m.active_relics.size()):
		var rel: Dictionary = m.active_relics[r_i]
		var rcol: Color = rel.get("color", Color("#fbbf24"))
		var rb := PanelContainer.new()
		rb.mouse_filter = Control.MOUSE_FILTER_STOP
		rb.add_theme_stylebox_override("panel", make_card_style(rcol, Color(0.050, 0.044, 0.054, 0.92), 1))
		rb.tooltip_text = "%s %s\n%s" % [str(rel.get("icon", "✦")), str(rel.get("name", "Relic")), str(rel.get("desc", ""))]
		var rlbl := Label.new()
		rlbl.text = "%s %s" % [str(rel.get("icon", "✦")), str(rel.get("name", "Relic")).left(14)]
		rlbl.add_theme_font_size_override("font_size", 10)
		rlbl.add_theme_color_override("font_color", rcol.lightened(0.2))
		rlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rb.add_child(rlbl)
		m.relic_bar.add_child(rb)

	for ch in m.ability_bar.get_children():
		ch.queue_free()

	# Render ONLY unlocked actives/spells (Torvald starts Pure Steel at 0, cap 3; others start at 3, cap 8)
	if m.active_spell_bar.is_empty():
		m.ability_bar.add_child(_make_core_action_badge("LMB", "Hold:\nHeavy", Color("#f87171"), "Hold & Release LMB (0.42–0.62s sweet-spot glint) for a lunge-step Charged Heavy Poise break!"))
		m.ability_bar.add_child(_make_core_action_badge("RMB", "Guard\n/ Parry", Color("#fbbf24"), "Right-Click: Hold to Guard/Brace (50% Amber chip), or Tap for Timed Parry-Clash (0 dmg, +55 Inertia, staggers melee)!"))
		m.ability_bar.add_child(_make_core_action_badge("Spc", "Jump", Color("#38bdf8"), "Space: Jump straight up or leap with momentum across hazards & 1-tile gaps!"))
	else:
		for i in range(m.active_spell_bar.size()):
			m.ability_bar.add_child(make_ability_slot_btn(m.active_spell_bar[i], str(i + 1), false))

	# Show a subtle locked "+Draft" slot cue when room remains under the hero's active cap!
	var active_cap_hud: int = int(m.hero_profile.get("active_cap", 6))
	var draft_cue_cap: int = active_cap_hud if cur_hid_p == "crag_forge" else mini(active_cap_hud, 6)
	if not m.is_puzzle_mode and m.active_spell_bar.size() < draft_cue_cap:
		var slot_hint := PanelContainer.new()
		slot_hint.custom_minimum_size = Vector2(60 if cur_hid_p == "crag_forge" else 56, 70)
		var pend_lv_hud: int = _get_pending_level_ups()
		if cur_hid_p == "crag_forge":
			slot_hint.tooltip_text = "Active Slot Locked (%d / %d)\nEarn XP & press [U] to draft a physical Active, Martial Combo, or Branching Morph!" % [m.active_spell_bar.size(), active_cap_hud]
		else:
			slot_hint.tooltip_text = "Spell Slot Locked\nClear a Floor or claim a Leyline Shrine to draft 1 of 3 new Spells!"
		var sh_border: Color = Color("#facc15") if pend_lv_hud > 0 else Color("#473d34")
		slot_hint.add_theme_stylebox_override("panel", make_card_style(sh_border, Color(0.035, 0.032, 0.042, 0.70), 1))
		var sh_vb := VBoxContainer.new()
		sh_vb.alignment = BoxContainer.ALIGNMENT_CENTER
		sh_vb.add_theme_constant_override("separation", 2)
		sh_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sh_ic := Label.new()
		sh_ic.text = "▲" if (cur_hid_p == "crag_forge" and pend_lv_hud > 0) else "✦"
		sh_ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sh_ic.add_theme_font_size_override("font_size", 18)
		_apply_display_font(sh_ic)
		sh_ic.add_theme_color_override("font_color", Color("#fef08a") if pend_lv_hud > 0 else Color("#8d7952"))
		sh_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sh_vb.add_child(sh_ic)
		var sh_tx := Label.new()
		sh_tx.text = "+Draft [U]" if cur_hid_p == "crag_forge" else "+Draft"
		sh_tx.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sh_tx.add_theme_font_size_override("font_size", 9 if cur_hid_p == "crag_forge" else 10)
		sh_tx.add_theme_color_override("font_color", Color("#fef08a") if pend_lv_hud > 0 else Color("#8c8376"))
		sh_tx.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sh_vb.add_child(sh_tx)
		slot_hint.add_child(sh_vb)
		m.ability_bar.add_child(slot_hint)

	# Render carried tactical belt tools (visible even at 0 charges so Floor Recharge stays clear!)
	if not m.belt_items.is_empty():
		var sep2 := ColorRect.new()
		sep2.custom_minimum_size = Vector2(2, 58)
		sep2.color = Color("#92400e")
		sep2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.ability_bar.add_child(sep2)
		var act_b: int = clampi(m.active_belt_idx, 0, maxi(0, m.belt_items.size() - 1))
		for k in range(m.belt_items.size()):
			var b_key: String = ("F" if k == act_b else "C") if m.realtime_mode else ""
			m.ability_bar.add_child(make_ability_slot_btn(m.belt_items[k], b_key, true))

	if m.realtime_mode:
		sync_realtime_hud()

func make_ability_slot_btn(ab: Dictionary, key_txt: String, is_belt: bool) -> Button:
	var aid: String = str(ab.get("id", ""))
	var acol: Color = ab.get("color", Color("#38bdf8"))
	var locked: bool = false
	var cd: int = 0 if (is_belt or m.is_puzzle_mode) else int(m.ability_cooldowns.get(aid, 0))
	var cd_rt: float = 0.0 if (is_belt or m.is_puzzle_mode or not m.realtime_mode or m.realtime == null) else m.realtime.get_ability_cd_sec(aid)
	var charges: int = int(ab.get("charges", 0))
	var max_charges: int = maxi(charges, int(ab.get("max_charges", 2)))
	var empty_belt: bool = (is_belt and not m.is_puzzle_mode and charges <= 0)
	var ready: bool = (not locked and (cd_rt <= 0.05 if m.realtime_mode else cd <= 0) and not empty_belt)
	var is_inst: bool = m._is_instant_ability(ab)
	var stack_open: bool = not m.spell_stack.is_empty()
	var usable_on_stack: bool = (not stack_open) or (is_inst and (m.stack_reactions_used < 1 or m.is_puzzle_mode))
	var eff_ready: bool = ready and usable_on_stack
	var is_torvald: bool = (str(m.hero_data.get("id", "crag_forge")) == "crag_forge")
	var morph_id: String = _get_ability_morph_id(aid) if (not is_belt) else ""
	var morph_info: Dictionary = ProgressionSys.get_morph_info(aid, morph_id) if (is_torvald and not morph_id.is_empty()) else {}
	var is_active_belt: bool = (is_belt and m.realtime_mode and key_txt == "F")
	var is_rmb_bound: bool = (not is_torvald and not is_belt and m.realtime_mode and m.realtime != null and not m.realtime.rmb_ability.is_empty() and str(m.realtime.rmb_ability.get("id", "")) == aid)
	var is_selected: bool = is_rmb_bound or is_active_belt or (not m.targeting_ability.is_empty() and str(m.targeting_ability.get("id", "")) == aid) or (m.realtime_mode and m.realtime != null and not m.realtime.armed_ability.is_empty() and str(m.realtime.armed_ability.get("id", "")) == aid)

	var in_super_btn: bool = is_torvald and not is_belt and eff_ready and (_get_current_inertia_val() >= 65.0 or (_get_current_inertia_val() / _get_inertia_cap_val()) >= 0.65)
	var border_col: Color = Color("#fef08a") if in_super_btn else (Color("#fde047") if is_selected else (Color("#fde047") if (stack_open and eff_ready) else (acol.lerp(Color("#c89b44"), 0.35) if eff_ready else Color("#3a363c"))))
	var bg_col: Color = Color(0.14, 0.11, 0.08, 0.98) if is_selected else (Color(0.10, 0.09, 0.13, 0.98) if (stack_open and eff_ready) else (Color(0.075, 0.068, 0.082, 0.96) if eff_ready else Color(0.03, 0.028, 0.035, 0.80)))

	var btn := Button.new()
	var slot_w: int = 78 if not is_belt else 68
	btn.custom_minimum_size = Vector2(slot_w, 70)
	btn.focus_mode = Control.FOCUS_NONE
	var normal_sb: StyleBoxFlat = make_card_style(border_col, bg_col, 3 if (is_selected or in_super_btn) else 2)
	btn.add_theme_stylebox_override("normal", normal_sb)
	btn.add_theme_stylebox_override("hover", make_card_style(acol.lightened(0.32), Color(0.14, 0.12, 0.15, 0.98), 2))
	btn.add_theme_stylebox_override("pressed", make_card_style(Color.WHITE, Color(0.05, 0.045, 0.06, 1.0), 2))

	var accent := ColorRect.new()
	accent.set_anchors_preset(Control.PRESET_TOP_WIDE)
	accent.offset_left = 4
	accent.offset_right = -4
	accent.offset_top = 2
	accent.offset_bottom = 6
	accent.color = acol if ready else Color(acol.r * 0.4, acol.g * 0.4, acol.b * 0.4, 0.45)
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(accent)

	# Subtle top-edge forged metallic bevel sheen inside every ready socket!
	if eff_ready:
		var sheen_r := ColorRect.new()
		sheen_r.set_anchors_preset(Control.PRESET_TOP_WIDE)
		sheen_r.offset_left = 4
		sheen_r.offset_right = -4
		sheen_r.offset_top = 6
		sheen_r.offset_bottom = 20
		sheen_r.color = Color(acol.r, acol.g, acol.b, 0.14)
		sheen_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(sheen_r)

	var max_cd_rt: float = _get_ability_cd_max_rt(ab)
	var cd_curtain := ColorRect.new()
	cd_curtain.position = Vector2(2, 2)
	cd_curtain.size = Vector2(slot_w - 4, 66.0 * clampf(cd_rt / max_cd_rt, 0.0, 1.0) if m.realtime_mode else (66.0 if cd > 0 else 0.0))
	cd_curtain.color = Color(0.01, 0.01, 0.03, 0.66)
	cd_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(cd_curtain)
	var slot_tint: Color = Color(1.0, 0.95, 0.82, 0.86) if is_selected else (Color(0.92, 0.86, 0.74, 0.72) if eff_ready else Color(0.55, 0.55, 0.60, 0.44))
	_attach_slot_frame_9slice(btn, slot_tint)

	if m.realtime_mode:
		var cycle_hint: String = " · [C] Cycle" if (is_belt and m.belt_items.size() > 1) else ""
		var morph_tip: String = ("\n◆ Morph: %s — %s" % [str(morph_info.get("name", morph_id)), str(morph_info.get("desc", ""))]) if not morph_info.is_empty() else ""
		var rt_tip: String = ("\nCharges: %d/%d (Refills each floor) · Press [F] to quick-cast%s!" % [charges, max_charges, cycle_hint]) if is_belt else (("\nCooldown: %.1fs · Press [1–3] to Direct-Cast!%s" % [max_cd_rt, morph_tip]) if is_torvald else ("\nCooldown: %.1fs · Press [%s] or Click to assign to Right-Click (RMB)!" % [max_cd_rt, key_txt]))
		btn.tooltip_text = "%s\n%s%s" % [str(ab.get("name", "")), str(ab.get("rules", "")), rt_tip]
	else:
		var tip_extra: String = "\nCooldown: %d turn(s)" % cd if cd > 0 else ("\nCharges: %d" % charges if is_belt else "\nCooldown: %d turn(s)" % int(ab.get("cooldown", 0)))
		var speed_tip: String = "\nINSTANT" if is_inst else "\nSorcery Speed"
		btn.tooltip_text = "%s\n%s%s%s" % [str(ab.get("name", "")), str(ab.get("rules", "")), speed_tip, tip_extra]

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 4
	vb.offset_right = -4
	vb.offset_top = 3
	vb.offset_bottom = -3
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 1)

	var top_r := HBoxContainer.new()
	top_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kl := Label.new()
	var base_k: String = ("%s·%d/%d" % [key_txt, charges, max_charges]) if (is_belt and key_txt != "") else (key_txt if key_txt != "" else ("×%d" % charges))
	if not morph_info.is_empty():
		kl.text = "%s ◆" % base_k
		kl.add_theme_color_override("font_color", Color("#fef08a"))
	else:
		kl.text = ("%s·RMB" % base_k) if is_rmb_bound else base_k
		kl.add_theme_color_override("font_color", Color("#fde047") if (is_rmb_bound or is_active_belt) else (Color("#fbbf24") if is_belt else (Color("#fdba74") if is_torvald else Color("#b6ad9d"))))
	kl.add_theme_font_size_override("font_size", 9)
	top_r.add_child(kl)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_r.add_child(sp)

	var cl := Label.new()
	if m.realtime_mode and not is_belt:
		cl.text = ("%.1fs" % cd_rt) if cd_rt > 0.05 else ""
		cl.add_theme_color_override("font_color", Color("#fbbf24"))
	elif cd > 0:
		cl.text = "%dt" % cd
		cl.add_theme_color_override("font_color", Color("#fbbf24"))
	cl.add_theme_font_size_override("font_size", 9)
	top_r.add_child(cl)
	btn.set_meta("ab_id", aid)
	btn.set_meta("ab_color", acol)
	btn.set_meta("is_torv_active", is_torvald and not is_belt)
	btn.set_meta("slot_normal_sb", normal_sb)
	btn.set_meta("cd_lbl", cl)
	btn.set_meta("cd_curtain", cd_curtain)
	btn.set_meta("cd_max", max_cd_rt)
	vb.add_child(top_r)

	var ab_tex: Texture2D = IconBank.get_ability_icon(ab)
	var ic_rect := _make_icon_rect(ab_tex, 32, Color.WHITE if eff_ready else Color(0.50, 0.52, 0.58, 0.78))
	vb.add_child(ic_rect)

	var nm := Label.new()
	nm.text = _short_spell_label(str(ab.get("name", "")))
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.add_theme_font_size_override("font_size", 10)
	nm.add_theme_color_override("font_color", Color("#f5efe2") if ready else Color("#8a8592"))
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(nm)

	btn.add_child(vb)
	if not morph_info.is_empty():
		var m_short: String = str(morph_info.get("name", morph_id)).split("-")[0].split(" ")[0].left(9)
		var m_badge := Label.new()
		m_badge.name = "MorphTagPip"
		m_badge.text = "◆ %s" % m_short
		m_badge.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		m_badge.offset_left = 4
		m_badge.offset_right = -4
		m_badge.offset_top = -31
		m_badge.offset_bottom = -17
		m_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		m_badge.add_theme_font_size_override("font_size", 8)
		m_badge.add_theme_color_override("font_color", Color("#fef08a"))
		m._style_outlined_label(m_badge, 2)
		m_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(m_badge)
	btn.mouse_entered.connect(func():
		var htw := m.create_tween()
		htw.tween_property(btn, "position:y", -5.0, 0.09).set_ease(Tween.EASE_OUT)
	)
	btn.mouse_exited.connect(func():
		var htw := m.create_tween()
		htw.tween_property(btn, "position:y", 0.0, 0.09).set_ease(Tween.EASE_OUT)
	)
	var ab_ref: Dictionary = ab
	var belt_ref: bool = is_belt
	var slot_idx_ref: int = int(key_txt) - 1 if (is_torvald and not is_belt and key_txt.is_valid_int()) else -1
	btn.pressed.connect(func():
		if is_torvald and not is_belt and m.realtime_mode and m.realtime != null and slot_idx_ref >= 0 and m.realtime.has_method("cast_direct_slot"):
			m.realtime.call("cast_direct_slot", slot_idx_ref)
		else:
			m._select_ability(ab_ref, belt_ref)
	)
	return btn

# ------------------------------------------------------------------------------
# Hover Inspector & Right-Click Tactical Context Menu
# ------------------------------------------------------------------------------

func update_hover_inspector(gp: Vector2i, ent: Dictionary, surf: String) -> void:
	if m.inspect_panel == null:
		return
	var title_txt: String = ""
	var accent_col := Color("#d97706")
	var body_lines := PackedStringArray()

	if not ent.is_empty() and (ent["kind"] != "MONSTER" or m.visible_tiles.has(gp)):
		var kind: String = str(ent.get("kind", ""))
		if kind == "MONSTER":
			accent_col = Color("#fbbf24") if bool(ent.get("is_overseer", false)) else Color("#ef4444")
			var alert_s: String = str(ent.get("alert", "HOSTILE"))
			var alert_tag: String = "UNWARY (2× Backstab)" if alert_s == "UNWARY" else ("INVESTIGATING Lure" if alert_s == "INVESTIGATING" else ("FLEEING" if alert_s == "FLEEING" else "HOSTILE"))
			title_txt = "%s%s (%d/%d HP)" % ["OVERSEER " if bool(ent.get("is_overseer", false)) else "", ent["name"], int(ent["hp"]), int(ent["max_hp"])]
			var traits_line: String = "%s  ·  Armor %d" % [alert_tag, int(ent.get("armor", 1))]
			if bool(ent.get("metal_conductor", false)):
				traits_line += " · METAL"
			if ent.has("shield_dir"):
				traits_line += " · SHIELD"
			body_lines.append(traits_line)
			if alert_s == "UNWARY":
				var idle_act: String = str(ent.get("idle_activity", ""))
				if idle_act == "WARM_HANDS":
					body_lines.append("Warming hands beside the fire (distracted — ideal backstab window!)")
				elif idle_act == "INSPECT":
					body_lines.append("Inspecting mechanism (eyes fixed on fixture!)")
				elif idle_act == "LOOKOUT":
					body_lines.append("Sweeping vision across the abyssal overlook...")
			if bool(ent.get("is_overseer", false)):
				body_lines.append("FLOOR OVERSEER — Eliminate to unseal Exit Stairs! (Kill without weapon hits for Clean Accident!)")
			if str(ent.get("role_desc", "")) != "":
				body_lines.append(str(ent["role_desc"]))
			if int(ent.get("brittle_turns", 0)) > 0:
				accent_col = Color("#38bdf8")
				body_lines.append("BRITTLE: Next Kick, Boulder, Fall, or Slam deals 2× SHATTER!")
			if float(ent.get("windup_timer", 0.0)) > 0.0:
				body_lines.append("ATTACKING — Sidestep, Kick [E] to interrupt, or Parry [LMB]!")
		elif kind == "ALLY":
			accent_col = Color("#38bdf8")
			title_txt = "%s (%d/%d HP)" % [ent["name"], int(ent["hp"]), int(ent["max_hp"])]
			body_lines.append("Friendly Crucible Ally")
		elif kind == "PLAYER":
			accent_col = Color("#fde047")
			title_txt = "%s (You)" % ent["name"]
			if str(m.hero_data.get("id", "crag_forge")) == "crag_forge":
				body_lines.append("WASD Move · LMB Cleave/Hold · RMB Guard/Parry · E Kick · 1-3 Direct-Cast · Spc Jump")
			else:
				var rmb_nm: String = str(m.realtime.rmb_ability.get("name", "Spell")) if (m.realtime != null and not m.realtime.rmb_ability.is_empty()) else "Unbound"
				body_lines.append("WASD Move · LMB %s · E Kick/Act · RMB %s [1-8] · Space %s" % [
					str(m.hero_profile.get("lmb_label", "Cleave")),
					rmb_nm,
					str(m.hero_profile.get("space_label", "Jump")),
				])
		elif kind == "PROP":
			var p_hp: int = int(ent.get("hp", 1))
			var p_mhp: int = int(ent.get("max_hp", p_hp))
			title_txt = "%s (%d/%d HP)" % [str(ent.get("name", "Prop")), p_hp, p_mhp]
			match str(ent.get("prop_kind", "")):
				"BOULDER":
					accent_col = Color("#94a3b8")
					title_txt = "Rolling Stone Boulder (%d/%d HP)" % [p_hp, p_mhp]
					body_lines.append("Press E to Kick or Gale Thrust: Bowls through foes, accelerates down ramps & breaches Walls!")
				"BRAZIER":
					accent_col = Color("#f97316")
					body_lines.append("Press E or LMB: Overturn away for 3×3 Fire AoE · Knock into an Oil Cask for instant blast!")
				"OIL_CASK":
					accent_col = Color("#c084fc")
					body_lines.append("Press E to Kick / Overturn into walls & cliffs for 3×3 Oil · LMB to rupture · Fire/Lightning = 3×3 Blast!")
				"FORGE_ANVIL":
					accent_col = Color("#fbbf24")
					body_lines.append("Immovable Conductive Iron — Zap with Arc Conduit (4) for 3×3 Lightning, or melt/shatter w/ Acid, Blasts & Quakes for a Molten Supernova!")
				"PRISM":
					accent_col = Color("#38bdf8")
					body_lines.append("Orientation: %s · Press E to rotate 90° (reflects Arc Conduit & enemy bolts — shatters in a 360° Arc Burst!)" % str(ent.get("orientation", "NE")))
				"SHRINE":
					accent_col = Color("#e879f9")
					body_lines.append("Press E: +10 HP, Reset Cooldowns & Claim a Crucible Relic — or shatter it for a wild Leyline Rupture!")
				"CROWN":
					accent_col = Color("#fde047")
					body_lines.append("Press E: Seize the Crown of the Crucible!")
				"CRUMBLING_PILLAR":
					accent_col = Color("#fbbf24")
					title_txt = "Directional Domino Pillar (%d/%d HP)" % [p_hp, p_mhp]
					body_lines.append("Topples 3 tiles AWAY from impact (14 Crush dmg · 28 on Brittle), chains into adjacent Pillars & drops a Boulder!")
			if m.destruct != null and not (str(ent.get("prop_kind", "")) in ["OIL_CASK", "CRUMBLING_PILLAR"]):
				body_lines.append(m.destruct.get_prop_inspector_suffix(ent))
		if float(ent.get("stasis_timer", 0.0)) > 0.0:
			body_lines.append("CHRONOS STASIS (%.1fs · ×%d hits charged) — Hit with Kick/Slash/Gale to supercharge launch!" % [float(ent.get("stasis_timer", 0.0)), int(ent.get("stasis_hits", 0))])
	elif m.wall_hazards.has(gp) and not bool(m.wall_hazards[gp].get("ruptured", false)):
		var wh_k: String = str(m.wall_hazards[gp].get("kind", "WATER_GRATE"))
		if wh_k == "OIL_PIPE":
			accent_col = Color("#c084fc")
			title_txt = "Seeping Wall Oil Pipe"
			body_lines.append("Press E, LMB Slash, Zap, Gale, or Blast to rupture 8u pressurized flammable Oil!")
		else:
			accent_col = Color("#38bdf8")
			title_txt = "Aqueduct Water Grate"
			body_lines.append("Press E, LMB Slash, Zap, Gale, or Blast to rupture 10u pressurized Water!")
	elif str(m.walls.get(gp, "")) == "CRACKED_WALL":
		var cw_info: Dictionary = m.destruct.get_wall_inspector_info(gp) if m.destruct != null else {}
		accent_col = cw_info.get("accent", Color("#fbbf24"))
		title_txt = str(cw_info.get("title", "Cracked Stone Wall"))
		body_lines.append("Kick a Boulder, trigger an Explosion/Earthquake, or batter through to carve a tactical flank!")
		if not cw_info.is_empty():
			body_lines.append(str(cw_info.get("body", "")))
	elif str(m.walls.get(gp, "")) in ["PORTCULLIS", "PORTCULLIS_GATE"]:
		var pc_info: Dictionary = m.destruct.get_wall_inspector_info(gp) if m.destruct != null else {}
		accent_col = pc_info.get("accent", Color("#94a3b8"))
		title_txt = str(pc_info.get("title", "Subterranean Portcullis"))
		body_lines.append(str(pc_info.get("body", "Heavy wrought-iron bars — melt with Vitriol Acid, shock with Thermal Shock, or blow apart!")))
	elif m.walls.has(gp) and m.destruct != null:
		var sw_info: Dictionary = m.destruct.get_wall_inspector_info(gp)
		accent_col = sw_info.get("accent", Color("#94a3b8"))
		title_txt = str(sw_info.get("title", "Cathedral Stone Wall"))
		body_lines.append(str(sw_info.get("body", "")))
	elif m.doors.has(gp) and not bool(m.doors[gp].get("open", false)):
		var d_mat: String = str(m.doors[gp].get("material", "WOOD"))
		var d_bar: bool = bool(m.doors[gp].get("barred", false))
		var ds_i: Dictionary = m.destruct.get_door_info(gp) if m.destruct != null else {}
		var d_hp_s: String = (" (%d/%d HP)" % [int(ds_i["hp"]), int(ds_i["max_hp"])]) if not ds_i.is_empty() else ""
		accent_col = Color("#38bdf8") if d_mat == "IRON" else Color("#d97706")
		title_txt = "%s%s Door%s" % ["Barred " if d_bar else "", "Iron" if d_mat == "IRON" else "Wooden", d_hp_s]
		if d_mat == "IRON":
			body_lines.append("Press [E] to open/close · Conducts Arc Conduit (4) · Melts in Vitriol Acid (2.5×), Thermal Shock, Blasts & Quakes!")
		elif d_bar:
			body_lines.append("Barred Wood — Burn with Fire, dissolve with Acid, or smash with Earthbreaker / Boulder!")
		else:
			body_lines.append("Press [E] to open/close quietly · Bash via Hold-LMB Kick / Fire / Acid · Blocks sightlines & acoustics!")
	elif gp == m.stairs_pos:
		var living_ov_s: Array = m.get_living_overseers()
		var locked_sl_s: Array = m.get_locked_seal_locks()
		if not living_ov_s.is_empty() and not m.is_puzzle_mode and not m.has_crown:
			accent_col = Color("#ef4444")
			title_txt = "Descent Hatch (Sealed)"
			var nms := PackedStringArray()
			for ov_s in living_ov_s:
				nms.append(str(ov_s.get("name", "Overseer")))
			body_lines.append("Eliminate Floor Overseer(s): %s to unseal the Exit!" % ", ".join(nms))
		elif not locked_sl_s.is_empty() and not m.is_puzzle_mode and not m.has_crown:
			accent_col = Color("#2dd4bf")
			title_txt = "Descent Hatch (Pressurized)"
			body_lines.append("Release %d Facility Seal Lock Valve(s) across the floor wings before unlatching!" % locked_sl_s.size())
		else:
			accent_col = Color("#fde047")
			title_txt = "Descending Hatch" if not m.has_crown else "Ascent Stairs"
			body_lines.append("Stand here with no hostile pursuers contesting the room & press [E] to unlatch (1.45s).")

	var ch_w_tip: Dictionary = m.arch.find_chandelier_at_winch(gp)
	var ch_d_tip: Dictionary = m.arch.find_chandelier_at_drop(gp)
	if not ch_w_tip.is_empty():
		if title_txt == "":
			accent_col = Color("#fde047")
			title_txt = "⚓ Chandelier Winch Anchor"
		body_lines.append("Press E, Slash (LMB), Zap (4), Gale (3), or bait enemy bolts here to drop the Hanging Chandelier (3×3 · 16 Crush + Fire)!")
	elif not ch_d_tip.is_empty():
		if title_txt == "":
			accent_col = Color("#fde047")
			title_txt = "🕯 Hanging Iron Chandelier (Overhead)"
		body_lines.append("Lure foes underneath (Q Coin), then snap the Winch Anchor or Zap with Arc Conduit (4) for a blazing 3×3 16-dmg crash!")

	if m.wooden_bridges.has(gp):
		var wb_t: Dictionary = m.wooden_bridges[gp]
		if title_txt == "":
			accent_col = Color("#d97706")
			title_txt = "🌉 Destructible Wooden Bridge (%d/%d HP)" % [int(wb_t.get("hp", 6)), int(wb_t.get("max_hp", 6))]
		body_lines.append("Spans an Abyssal Chasm · Burn with Fire, dissolve with Acid, roll a Boulder across, or chop (LMB) to plunge foes!")

	if m.traps.has(gp) and bool(m.traps[gp].get("revealed", false)) and not bool(m.traps[gp].get("disarmed", false)):
		var tr_h: Dictionary = m.traps[gp]
		if str(tr_h.get("kind", "")) == "PRESSURE_PLATE":
			accent_col = Color("#fb923c")
			var jk: String = str(tr_h.get("jet_kind", "WALL_FLAME_JET"))
			var j_desc: String = "🔥 Wall Flame Jet (ignites Oil & deals 8 Fire)" if jk == "WALL_FLAME_JET" else "💨 Wall Gale Vent (launches foes & boulders!)"
			if title_txt == "":
				title_txt = "⚙ Stone Pressure Plate"
			body_lines.append("Triggered by Creatures, Boulders, or Oil Casks → Fires %s" % j_desc)
		else:
			accent_col = Color("#facc15")
			if title_txt == "":
				title_txt = "▲ %s Trap" % str(tr_h.get("kind", "Hazard"))
			body_lines.append("Kick foes onto it — Leap [Space] cleanly across with momentum!")
	if title_txt == "" and m.destruct != null:
		var cl_h: Dictionary = m.destruct.get_living_clutter_at(gp)
		if not cl_h.is_empty():
			var cl_mat: String = str(cl_h.get("material", "WOOD"))
			accent_col = Color("#fb923c") if int(cl_h.get("burning", 0)) > 0 else (Color("#84cc16") if bool(cl_h.get("acid_softened", false)) else Color("#fbbf24"))
			title_txt = "%s (%d/%d HP)" % [str(cl_h.get("name", "Furniture")), int(cl_h.get("hp", 1)), int(cl_h.get("max_hp", 1))]
			var cl_extra: String = "🔥 BURNING! · " if int(cl_h.get("burning", 0)) > 0 else ""
			body_lines.append("%sDestructible %s — Smash, Burn, Dissolve w/ Acid, or Crumble in an Earthquake!" % [cl_extra, cl_mat.capitalize()])
	if m.weak_ledges.has(gp):
		body_lines.append("⛰ FRACTURED CLIFF LIP: Rolling Boulder or Blast collapses elevation permanently!")

	if surf != "":
		var lv: int = int(m.liquid_volume.get(gp, 1))
		var buoy_thr: int = 3 if m._get_elev(gp) <= 0 else 4
		match surf:
			"ICE":
				if title_txt == "": accent_col = Color("#7dd3fc")
				body_lines.append("❄ ICE: Near-zero friction slide · Blocks liquid flow (Ice Dam!)")
			"OIL":
				if title_txt == "": accent_col = Color("#c084fc")
				var o_tag: String = "Deep (%d)" % lv if lv >= 3 else ("Pool (%d)" % lv if lv == 2 else "Slick (1)")
				body_lines.append("🛢 OIL [%s]: Thick viscous crawl (½ Water speed) · Floats on Water · Ignites into racing firefront!" % o_tag)
			"WET":
				if m.burning_oil_water.has(gp):
					if title_txt == "": accent_col = Color("#f97316")
					body_lines.append("🔥💧 BURNING OIL ON WATER [%du Water]: Flaming Oil roaring across Water — still conducts Lightning!" % lv)
				elif m.oil_slick.has(gp):
					if title_txt == "": accent_col = Color("#c084fc")
					var slk_u: int = int(m.oil_slick[gp])
					body_lines.append("🛢💧 OIL SLICK ON WATER [Oil %du over Water %du]: Lighter Oil floats on top — Spark to ignite the water surface!" % [slk_u, lv])
				else:
					if title_txt == "": accent_col = Color("#38bdf8")
					var w_tag: String = "Deep · Buoyant (%d)" % lv if lv >= buoy_thr else ("Pooling (%d)" % lv if lv >= 2 else "Shallow (1)")
					body_lines.append("💧 WATER [%s]: Flows downhill leaving conductive wet film · Conducts Lightning!" % w_tag)
			"ACID":
				if title_txt == "": accent_col = Color("#84cc16")
				body_lines.append("🧪 ACID [%du]: Drains downhill · Permanently melts -2 Enemy Armor & Wood Doors!" % lv)
			"BURNING":
				if title_txt == "": accent_col = Color("#f97316")
				body_lines.append("🔥 BURNING: Damages creatures lingering inside · Quenches to Steam on Water!")
			"STEAM":
				body_lines.append("☁ STEAM CLOUD: Obscures enemy sight · +2 Heat upgrades to Scalding Steam!")
			"SCALDING_STEAM":
				if title_txt == "": accent_col = Color("#fb923c")
				body_lines.append("♨ SCALDING STEAM: Deals 6 burn dmg & strips stealth!")
			"SMOKE":
				body_lines.append("🌫 SMOKE: Hides you from enemy sightlines for stealth backstabs!")
	if surf == "":
		if m.oil_film.has(gp):
			if title_txt == "":
				accent_col = Color("#a855f7")
				title_txt = "🛢 Thin Oil Residue Film"
			body_lines.append("Flammable oily sheen left by creeping Oil — Spark to flash fire down the trail! Slowly dries.")
		elif m.wet_film.has(gp):
			if title_txt == "":
				accent_col = Color("#38bdf8")
				title_txt = "💧 Thin Wet Film"
			body_lines.append("Glistening damp stone left by flowing Water — Conducts Lightning! Slowly air-dries or evaporates on Fire.")
	if m.is_foundry_metal_plate_at(gp):
		if title_txt == "":
			accent_col = Color("#38bdf8")
			title_txt = "🔩 Iron Deck Plate"
		body_lines.append("⚡ Iron Deck Plate (Fireproof · Conducts Electricity — bridges Shock Coils, Lightning & Water!)")
	elif m.is_flammable_carpet_at(gp):
		if title_txt == "":
			accent_col = Color("#dc2626")
			title_txt = "🔥 Woven Carpet Runner"
		body_lines.append("Flammable textile — Ignite with Fire to carry a racing flame fuse across the hall!")
	if m.air_gases.has(gp):
		if title_txt == "": accent_col = Color("#bef264")
		body_lines.append("☢ EXPLOSIVE GAS (Air Layer): Spark to trigger Thermobaric Blast + inward Vacuum Pull!")
	var el_h: int = m._get_elev(gp)
	if m.ramps.has(gp):
		body_lines.append("📐 STONE RAMP: Accelerates rolling Boulders & liquids downhill!")
	elif el_h == 2:
		body_lines.append("⛰ HIGH DAIS (Upper Tier): Kick foes off the lip for Fall damage!")
	elif el_h == 0:
		body_lines.append("🕳 SUNKEN BASIN (Lower Tier): Collects draining Water & Oil!")

	if title_txt == "" and body_lines.is_empty():
		m.inspect_panel.visible = false
		return
	if title_txt == "":
		title_txt = "Dungeon Floor"
	m.inspect_panel.add_theme_stylebox_override("panel", make_accent_card_style(accent_col, Color(0.050, 0.044, 0.054, 0.95)))
	m.inspect_title.text = title_txt
	m.inspect_body.text = "\n".join(body_lines)
	m.inspect_panel.visible = true

func dir_arrow_glyph(d: Vector2i) -> String:
	if d == Vector2i(1, 0): return "→"
	if d == Vector2i(-1, 0): return "←"
	if d == Vector2i(0, -1): return "↑"
	if d == Vector2i(0, 1): return "↓"
	if d == Vector2i(1, -1): return "↗"
	if d == Vector2i(-1, -1): return "↖"
	if d == Vector2i(1, 1): return "↘"
	if d == Vector2i(-1, 1): return "↙"
	return "▸"

func append_angled_kinetic_actions(actions: Array, ent_label: String, gp: Vector2i, step_dir: Vector2i, max_sp: int) -> void:
	var arrow: String = dir_arrow_glyph(step_dir)
	actions.append({"label": "💥 Shove %s %s (Max %d)" % [ent_label, arrow, max_sp], "fn": func(): m._try_shove(step_dir, gp)})
	if absi(step_dir.x) == 1 and absi(step_dir.y) == 1:
		var card_x := Vector2i(step_dir.x, 0)
		var card_y := Vector2i(0, step_dir.y)
		actions.append({"label": "💥 Shove %s %s (Cardinal)" % [ent_label, dir_arrow_glyph(card_x)], "fn": func(): m._try_shove(card_x, gp)})
		actions.append({"label": "💥 Shove %s %s (Cardinal)" % [ent_label, dir_arrow_glyph(card_y)], "fn": func(): m._try_shove(card_y, gp)})
	actions.append({"label": "👉 Push %s %s (1 tile)" % [ent_label, arrow], "fn": func(): m._try_push_one(step_dir, gp)})
	actions.append({"label": "👈 Pull %s %s (1 tile)" % [ent_label, dir_arrow_glyph(-step_dir)], "fn": func(): m._try_pull_one(step_dir, gp)})

func find_walk_adjacent_tile(target_gp: Vector2i) -> Vector2i:
	var pp: Vector2i = m.player_ent["pos"]
	var best := Vector2i(-1, -1)
	var best_len: int = 9999
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var cand := target_gp + Vector2i(dx, dy)
			if cand.x < 0 or cand.y < 0 or cand.x >= m.map_w or cand.y >= m.map_h:
				continue
			if m.walls.has(cand) or m.chasms.has(cand) or not m._get_entity_at(cand).is_empty():
				continue
			var pth: Array[Vector2i] = m._find_bfs_path(pp, cand)
			if not pth.is_empty() and pth.size() < best_len:
				best_len = pth.size()
				best = cand
	return best

func open_context_menu(gp: Vector2i, screen_pos: Vector2) -> void:
	if m.ctx_menu == null or m.ctx_menu_box == null:
		return
	for ch in m.ctx_menu_box.get_children():
		m.ctx_menu_box.remove_child(ch)
		ch.queue_free()

	var pp: Vector2i = m.player_ent["pos"]
	var ent: Dictionary = m._get_entity_at(gp)
	var diff: Vector2i = gp - pp
	var step_dir := Vector2i(signi(diff.x), signi(diff.y))
	var is_adj: bool = (m._entity_chebyshev_dist(ent, pp) <= 1 and ent != m.player_ent) if not ent.is_empty() else (absi(diff.x) <= 1 and absi(diff.y) <= 1 and gp != pp)
	var header := Label.new()
	header.add_theme_font_size_override("font_size", 11)
	header.add_theme_color_override("font_color", Color("#fbbf24"))

	var actions: Array = []

	if gp == pp:
		header.text = "⚔ %s (You)" % m.player_ent["name"]
		actions.append({"label": "🛡 Wait, Search & Brace (Space)", "fn": func(): m._do_brace_wait()})
		actions.append({"label": "🔦 Toggle Lantern (L)", "fn": func(): m._toggle_lantern()})
		actions.append({"label": "🧭 Auto-Explore (O)", "fn": func(): m._start_auto_explore()})
		if pp == m.stairs_pos:
			actions.append({"label": "⬇ Descend Stairs (Enter)", "fn": func(): m._descend_stairs()})
	elif not ent.is_empty() and (ent["kind"] != "MONSTER" or m.visible_tiles.has(gp)):
		header.text = str(ent.get("name", "Target"))
		var kind: String = str(ent["kind"])
		var max_sp: int = maxi(3, 2 + int(m.player_ent.get("str_bonus", 3))) + (2 if m._has_relic("RELIC_TITAN_KNUCKLES") else 0)
		if kind == "MONSTER":
			if is_adj and step_dir != Vector2i.ZERO:
				actions.append({"label": "⚔ Sil-Q Melee Attack", "fn": func(): m._try_player_move_or_attack(step_dir)})
				append_angled_kinetic_actions(actions, "Foe", ent["pos"], step_dir, max_sp)
		elif kind == "ALLY" and is_adj and step_dir != Vector2i.ZERO:
			actions.append({"label": "⇄ Swap Places (SWAP_ALLY)", "fn": func(): m._try_player_move_or_attack(step_dir)})
		elif kind == "PROP":
			var pk: String = str(ent.get("prop_kind", ""))
			if pk == "BRAZIER" and is_adj and step_dir != Vector2i.ZERO:
				actions.append({"label": "🔥 Tip Brazier %s (3×3 Fire AoE)" % dir_arrow_glyph(step_dir), "fn": func():
					m._tip_brazier_from(gp, step_dir)
				})
				actions.append({"label": "🌑 Snuff Flame (Stealth)", "fn": func(): m._snuff_brazier(ent)})
				append_angled_kinetic_actions(actions, "Brazier", gp, step_dir, max_sp)
			elif pk == "SNUFFED_BRAZIER" and is_adj and step_dir != Vector2i.ZERO:
				append_angled_kinetic_actions(actions, "Brazier", gp, step_dir, max_sp)
			elif pk == "OIL_CASK" and is_adj and step_dir != Vector2i.ZERO:
				actions.append({"label": "🛢 Tip & Spill 3×3 Oil Slick", "fn": func(): m._spill_oil_cask(ent)})
				append_angled_kinetic_actions(actions, "Oil Cask", gp, step_dir, max_sp)
			elif pk == "BOULDER" and is_adj and step_dir != Vector2i.ZERO:
				append_angled_kinetic_actions(actions, "Boulder", gp, step_dir, max_sp)
			elif pk == "PRISM" and is_adj:
				actions.append({"label": "◇ Rotate 90° Prism", "fn": func():
					var new_ori: String = SpellStack.rotate_prism_orientation(str(ent.get("orientation", "NE")))
					ent["orientation"] = new_ori
					if ent.get("ori_lbl") != null and is_instance_valid(ent["ori_lbl"]):
						var ol: Label = ent["ori_lbl"]
						ol.text = "◇ %s" % new_ori
					if ent.get("prop_rig3d") != null and is_instance_valid(ent["prop_rig3d"]):
						ent["prop_rig3d"].set_prism_orientation(new_ori)
					m.sfx.play("prism")
					m._spawn_popup(gp, "◇ ROTATE %s" % new_ori, Color("#7dd3fc"))
					m._rebuild_active_telegraphs()
				})
				if step_dir != Vector2i.ZERO:
					append_angled_kinetic_actions(actions, "Prism", gp, step_dir, max_sp)
			elif pk == "FORGE_ANVIL" and is_adj:
				actions.append({"label": "⚒ Inspect Conductive Iron Anvil", "fn": func():
					if m.sfx != null: m.sfx.play_at("upgrade_anvil", m._grid_to_world(gp), -7.5)
					m._spawn_popup(gp, "⚒ IRON ANVIL (CONDUCTIVE)", Color("#fbbf24"))
					m._log("⚒ Heavy Iron Anvil — Immovable conductor. Zap with Lightning for a 3×3 discharge!")
				})
				actions.append({"label": "⚡ Anvil Info (Conducts Lightning!)", "fn": func():
					m._spawn_popup(gp, "⚒ HEAVY IRON ANVIL", Color("#fbbf24"))
					m._log("⚒ Heavy Iron Anvil — Immovable iron block. Zap it with Arc Conduit for a 3×3 Lightning discharge!")
				})
			elif pk == "SHRINE" and is_adj:
				actions.append({"label": "✨ Claim Leyline Shrine", "fn": func(): m._use_leyline_shrine(ent)})
			elif pk == "CROWN" and is_adj:
				actions.append({"label": "👑 Seize Crown of the Crucible", "fn": func(): m._seize_crown(ent)})
			elif pk == "CRUMBLING_PILLAR" and is_adj and step_dir != Vector2i.ZERO:
				var chip_d: int = 6 + int(m.player_ent.get("str_bonus", 3))
				actions.append({"label": "⛏ Strike Crumbling Pillar (-%d HP)" % chip_d, "fn": func():
					m._lunge_entity(m.player_ent, step_dir)
					if m.sfx != null: m.sfx.play_at("pillar_chip", m._grid_to_world(gp), -5.0)
					m._damage_entity(ent, chip_d, Color("#fde047"), "⛏ CRACK -%d" % chip_d)
					m._end_player_turn()
				})
		if not is_adj and m.explored_tiles.has(gp):
			var approach_p: Vector2i = find_walk_adjacent_tile(gp)
			if approach_p != Vector2i(-1, -1):
				actions.append({"label": "👣 Approach %s" % str(ent.get("name", "Object")), "fn": func():
					var path: Array[Vector2i] = m._find_bfs_path(pp, approach_p)
					if not path.is_empty():
						m.auto_walk_path = path
						m.walk_step_timer = 0.0
				})
	else:
		header.text = "Dungeon Tile (%d, %d)" % [gp.x, gp.y]
		if m.doors.has(gp):
			var is_open_d: bool = bool(m.doors[gp].get("open", false))
			if is_adj:
				actions.append({"label": "🚪 Close Door" if is_open_d else "🥾 Open / Kick Door", "fn": func():
					m._toggle_door(gp)
					m._end_player_turn()
				})
			elif m.explored_tiles.has(gp):
				var door_app: Vector2i = find_walk_adjacent_tile(gp)
				if door_app != Vector2i(-1, -1):
					actions.append({"label": "👣 Approach Door", "fn": func():
						var path: Array[Vector2i] = m._find_bfs_path(pp, door_app)
						if not path.is_empty():
							m.auto_walk_path = path
							m.walk_step_timer = 0.0
					})
		if m.chasms.has(gp):
			header.text = "🕳 Abyssal Chasm"
		if m.wall_hazards.has(gp) and not bool(m.wall_hazards[gp].get("ruptured", false)):
			var is_oil_h: bool = (str(m.wall_hazards[gp].get("kind", "")) == "OIL_PIPE")
			header.text = "🛢 Seeping Wall Oil Pipe" if is_oil_h else "💧 Wall Aqueduct Grate"
			if is_adj:
				actions.append({"label": "⛏ Rupture Oil Pipe (8u Oil)" if is_oil_h else "⛏ Rupture Aqueduct Grate (10u Water)", "fn": func():
					m._lunge_entity(m.player_ent, step_dir)
					m._rupture_wall_hazard(gp)
					m._end_player_turn()
				})
			elif m.explored_tiles.has(gp):
				var haz_app: Vector2i = find_walk_adjacent_tile(gp)
				if haz_app != Vector2i(-1, -1):
					actions.append({"label": "👣 Approach Wall Fixture", "fn": func():
						var path: Array[Vector2i] = m._find_bfs_path(pp, haz_app)
						if not path.is_empty():
							m.auto_walk_path = path
							m.walk_step_timer = 0.0
					})
		if m.traps.has(gp) and bool(m.traps[gp].get("revealed", false)) and not bool(m.traps[gp].get("disarmed", false)) and is_adj:
			if str(m.traps[gp].get("kind", "")) == "PRESSURE_PLATE":
				header.text = "⚙ Stone Pressure Plate"
				actions.append({"label": "🔧 Jam / Disarm Pressure Plate (+10 XP)", "fn": func(): m._disarm_trap(gp)})
			else:
				actions.append({"label": "🔧 Disarm %s Trap (+10 XP)" % str(m.traps[gp]["kind"]), "fn": func(): m._disarm_trap(gp)})
		if not m.walls.has(gp) and m.explored_tiles.has(gp):
			actions.append({"label": "👣 Walk Here", "fn": func():
				var path: Array[Vector2i] = m._find_bfs_path(pp, gp)
				if not path.is_empty():
					m.auto_walk_path = path
					m.walk_step_timer = 0.0
			})
		actions.append({"label": "🛡 Wait, Search & Brace (Space)", "fn": func(): m._do_brace_wait()})

	actions.append({"label": "🔍 Inspect Details", "fn": func():
		update_hover_inspector(gp, ent, str(m.surfaces.get(gp, "")))
		m._log("Inspected %s" % header.text)
	})

	m.ctx_menu_box.add_child(header)
	for act in actions:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = str(act["label"])
		var fn: Callable = act["fn"]
		b.pressed.connect(func():
			m.ctx_menu.visible = false
			fn.call()
		)
		_wire_btn_audio(b, false, false, false)
		m.ctx_menu_box.add_child(b)

	m.ctx_menu.reset_size()
	var vp_sz: Vector2 = m.get_viewport_rect().size
	var est_h: float = 34.0 + float(actions.size()) * 34.0
	m.ctx_menu.position = Vector2(
		clampf(screen_pos.x, 12.0, maxf(12.0, vp_sz.x - 260.0)),
		clampf(screen_pos.y, 52.0, maxf(52.0, vp_sz.y - est_h - 140.0))
	)
	m.ctx_menu.visible = true

# ------------------------------------------------------------------------------
# Title Screen & Modal Overlays
# ------------------------------------------------------------------------------

func _set_modal_overlay_bounds(half_w: float, top_off: float, bot_off: float) -> void:
	if m == null or m.modal_overlay == null or not is_instance_valid(m.modal_overlay):
		return
	m.modal_overlay.set_anchors_preset(Control.PRESET_CENTER)
	m.modal_overlay.offset_left = -half_w
	m.modal_overlay.offset_right = half_w
	m.modal_overlay.offset_top = top_off
	m.modal_overlay.offset_bottom = bot_off

func _get_draft_card_icon_id(card: Dictionary) -> String:
	var cid: String = str(card.get("id", ""))
	var pid: String = str(card.get("parent_id", ""))
	var key_id: String = pid if not pid.is_empty() else cid
	match cid:
		"COMBO_FORGE_SHUNT": return "verb_kick"
		"COMBO_ANVIL_DROP": return "spell_boulder"
		"COMBO_SIEGE_BREAKER": return "spell_stomp"
		"COMBO_FURNACE_CYCLONE": return "verb_cleave"
		"COMBO_SKYHOOK_CATACLYSM": return "spell_grapple"
		"belt_siege_stone": return "spell_boulder"
		"belt_oil_flask": return "belt_oil"
		"mastery_iron_conditioning": return "ui_crown"
		"mastery_titan_grip": return "verb_cleave"
	match key_id:
		"h_torv_stomp": return "spell_stomp"
		"h_torv_chain": return "spell_grapple"
		"h_torv_ram": return "spell_boulder"
		"h_torv_warcry": return "ui_crown"
	match str(card.get("kind", "")).to_upper():
		"ACTIVE": return "spell_stomp"
		"COMBO": return "verb_cleave"
		"MORPH": return "spell_prism"
		"BELT": return "belt_oil"
		_: return "ui_crown"

func _get_draft_card_rune(card: Dictionary) -> String:
	match str(card.get("kind", "")).to_upper():
		"ACTIVE": return "◈"
		"COMBO": return "▲"
		"MORPH": return "◆"
		"BELT": return "◇"
		_: return "✦"

func _set_title_chrome_hidden(hide_chrome: bool) -> void:
	if hide_chrome:
		_title_hud_hidden = true
		if _title_scrim != null and is_instance_valid(_title_scrim):
			_title_scrim.visible = true
		for ctrl in m.hud_chrome_nodes:
			if ctrl != null and is_instance_valid(ctrl):
				ctrl.visible = false
		if m.inspect_panel != null and is_instance_valid(m.inspect_panel):
			m.inspect_panel.visible = false
		if m.boss_bar_panel != null and is_instance_valid(m.boss_bar_panel):
			m.boss_bar_panel.visible = false
		if m.lbl_subtitle != null and is_instance_valid(m.lbl_subtitle):
			m.lbl_subtitle.visible = false
		if m.wow_ui != null and is_instance_valid(m.wow_ui):
			m.wow_ui.visible = false
	else:
		if not _title_hud_hidden:
			return
		_title_hud_hidden = false
		if _title_scrim != null and is_instance_valid(_title_scrim):
			_title_scrim.visible = false
		for ctrl in m.hud_chrome_nodes:
			if ctrl != null and is_instance_valid(ctrl):
				ctrl.visible = not bool(m.clip_mode)
		if m.wow_ui != null and is_instance_valid(m.wow_ui):
			m.wow_ui.visible = true

func _on_modal_overlay_visibility_changed() -> void:
	if m == null or m.modal_overlay == null or not is_instance_valid(m.modal_overlay):
		return
	if not m.modal_overlay.visible:
		_set_title_chrome_hidden(false)

func dismiss_modal_overlay() -> void:
	if m == null or m.modal_overlay == null or not is_instance_valid(m.modal_overlay):
		clear_pause_muffle(false)
		_title_open = false
		_set_title_chrome_hidden(false)
		return
	var was_vis: bool = m.modal_overlay.visible
	var was_title: bool = _title_open
	_title_open = false
	m.modal_overlay.visible = false
	if was_title:
		_set_title_chrome_hidden(false)
	_set_modal_overlay_bounds(450.0, -255.0, 255.0)
	TitleScreenUI.cleanup(m.modal_overlay)
	if _pause_muffle_active:
		clear_pause_muffle(was_vis)
	elif was_vis and not was_title and m.sfx != null:
		m.sfx.play("ui_modal_close", -9.0)

func dismiss_title_screen() -> void:
	dismiss_modal_overlay()

func show_title_screen() -> void:
	_set_modal_overlay_bounds(450.0, -255.0, 255.0)
	clear_pause_muffle(false)
	var was_title: bool = _title_open
	_title_open = true
	if m.sfx != null:
		m.sfx.stop_all_loops(0.15)
		m.sfx.set_low_hp_blend(0.0)
		m.sfx.set_music_state("TITLE", 0.0)
	TitleScreenUI.build_title_overlay(
		m.modal_overlay,
		SaveManager.has_save(),
		m.hero_data,
		func():
			dismiss_title_screen()
			m._load_saved_run(),
		func():
			dismiss_title_screen()
			m.start_crucible_descent(),
		func():
			_title_open = false
			show_hero_picker(),
		m.art.title_crest_tex,
		m._pick_hero_model_key(),
		m.art.ember_tex,
		Callable(),
		func(step_dir: int):
			var all_h: Array = m._get_all_heroes()
			if all_h.is_empty():
				return
			m.selected_hero_idx = (m.selected_hero_idx + step_dir + all_h.size()) % all_h.size()
			m.hero_data = all_h[m.selected_hero_idx]
			show_title_screen(),
		func():
			dismiss_title_screen()
			m.start_sandbox_mode(),
		func():
			dismiss_title_screen()
			m.start_map_maker_mode(),
		m.sfx,
		func():
			dismiss_title_screen()
			show_custom_maps_modal(),
		bool(m.reduced_motion_enabled),
		m.fantasy_display_font
	)
	_set_title_chrome_hidden(true)
	m.modal_overlay.visible = true
	if not was_title and m.sfx != null and bool(m.get("_boot_init_done")):
		m.sfx.play("ui_modal_open", -8.5)

static func _roman_chapter(chap: int) -> String:
	match clampi(chap, 1, 6):
		1: return "I"
		2: return "II"
		3: return "III"
		4: return "IV"
		5: return "V"
		_: return "VI"

func _style_compact_modal_btn(btn: Button, border_col: Color, bg_col: Color, text_col: Color, font_sz: int = 11) -> void:
	var n_sb := make_card_style(border_col, bg_col, 1)
	n_sb.content_margin_left = 8
	n_sb.content_margin_right = 8
	n_sb.content_margin_top = 4
	n_sb.content_margin_bottom = 4
	var h_sb: StyleBoxFlat = n_sb.duplicate() as StyleBoxFlat
	h_sb.bg_color = bg_col.lightened(0.14)
	h_sb.border_color = border_col.lightened(0.24)
	btn.add_theme_stylebox_override("normal", n_sb)
	btn.add_theme_stylebox_override("hover", h_sb)
	btn.add_theme_stylebox_override("pressed", h_sb)
	btn.add_theme_stylebox_override("focus", h_sb)
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", Color("#fef9c3"))
	btn.add_theme_color_override("font_pressed_color", text_col)
	btn.add_theme_font_size_override("font_size", font_sz)
	btn.focus_mode = Control.FOCUS_NONE

func show_custom_maps_modal() -> void:
	_set_modal_overlay_bounds(450.0, -255.0, 255.0)
	_title_open = false
	TitleScreenUI.cleanup(m.modal_overlay)

	var vbox := VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(880, 490)
	vbox.add_theme_constant_override("separation", 8)

	# Top bar: Title | Paste KC1: Share Code | Import & Play | Back to Title
	var hdr_row := HBoxContainer.new()
	hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr_row.add_theme_constant_override("separation", 8)

	var head := Label.new()
	head.text = "CUSTOM & CURATED MAPS"
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_theme_font_size_override("font_size", 18)
	head.add_theme_color_override("font_color", Color("#fde047"))
	_apply_display_font(head)
	hdr_row.add_child(head)

	var code_edit := LineEdit.new()
	code_edit.placeholder_text = "Paste KC1: Share Code..."
	code_edit.custom_minimum_size = Vector2(250, 32)
	code_edit.add_theme_font_size_override("font_size", 11)
	code_edit.add_theme_color_override("font_color", Color("#e2e8f0"))
	code_edit.add_theme_color_override("font_placeholder_color", Color("#64748b"))
	var ce_sb := make_card_style(Color("#475569"), Color(0.03, 0.035, 0.055, 0.96), 1)
	ce_sb.content_margin_left = 8
	ce_sb.content_margin_right = 8
	ce_sb.content_margin_top = 4
	ce_sb.content_margin_bottom = 4
	code_edit.add_theme_stylebox_override("normal", ce_sb)
	var ce_f: StyleBoxFlat = ce_sb.duplicate() as StyleBoxFlat
	ce_f.border_color = Color("#c89b44")
	code_edit.add_theme_stylebox_override("focus", ce_f)
	hdr_row.add_child(code_edit)

	var b_imp := Button.new()
	b_imp.text = "Import & Play"
	_style_compact_modal_btn(b_imp, Color("#2dd4bf"), Color(0.04, 0.16, 0.15, 0.96), Color("#99f6e4"), 11)
	_wire_btn_audio(b_imp, true, false, false)
	hdr_row.add_child(b_imp)

	var b_back := Button.new()
	b_back.text = "← Back to Title"
	_style_compact_modal_btn(b_back, Color("#c89b44"), Color(0.14, 0.10, 0.04, 0.95), Color("#fef08a"), 11)
	b_back.pressed.connect(func(): show_title_screen())
	_wire_btn_audio(b_back, false, true)
	hdr_row.add_child(b_back)
	vbox.add_child(hdr_row)

	var status_lbl := Label.new()
	status_lbl.text = "Launch any curated or user map directly into play, open it in Map Studio, or import a KC1: share code."
	status_lbl.add_theme_font_size_override("font_size", 11)
	status_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
	vbox.add_child(status_lbl)

	var maps: Array[Dictionary] = MapSchemaScript.list_saved_maps()
	var builtin_slugs: Dictionary = {}
	for sm_chk in maps:
		if str(sm_chk.get("source", "")) == "builtin":
			builtin_slugs[str(sm_chk.get("slug", ""))] = true

	b_imp.pressed.connect(func():
		var raw_code: String = code_edit.text.strip_edges()
		if raw_code == "":
			status_lbl.text = "Paste a KC1: share code first."
			status_lbl.add_theme_color_override("font_color", Color("#fda4af"))
			return
		var decoded: Dictionary = MapSchemaScript.decode_share_code(raw_code)
		if decoded.is_empty():
			status_lbl.text = "Invalid or oversized KC1: share code."
			status_lbl.add_theme_color_override("font_color", Color("#fda4af"))
			if m != null and m.sfx != null:
				m.sfx.play("ui_error", -10.0)
			return
		var base_slug: String = MapSchemaScript.sanitize_slug(str(decoded.get("id", decoded.get("title", "shared_map"))))
		if builtin_slugs.has(base_slug):
			base_slug += "_shared"
		var sv_res: Dictionary = MapSchemaScript.save_map_json(decoded, base_slug, "user")
		if not bool(sv_res.get("ok", false)):
			status_lbl.text = "Failed to save imported map: %s" % str(sv_res.get("error", "unknown"))
			status_lbl.add_theme_color_override("font_color", Color("#fda4af"))
			return
		var play_slug: String = str(sv_res.get("slug", base_slug))
		if m != null and m.sfx != null:
			m.sfx.play("ui_confirm", -6.5)
		m.active_difficulty = 1
		m.start_map_maker_mode(play_slug, true, true)
	)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(sc)

	var list_vb := VBoxContainer.new()
	list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vb.add_theme_constant_override("separation", 8)
	sc.add_child(list_vb)

	if maps.is_empty():
		var empty_l := Label.new()
		empty_l.text = "No saved or curated maps found yet. Open Map Studio to draft or save a map!"
		empty_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_l.add_theme_font_size_override("font_size", 13)
		empty_l.add_theme_color_override("font_color", Color("#94a3b8"))
		list_vb.add_child(empty_l)
	else:
		for sm in maps:
			var slug_s: String = str(sm.get("slug", ""))
			var title_s: String = str(sm.get("title", slug_s))
			var sz_s: String = str(sm.get("size", "%dx%d" % [int(sm.get("map_w", 0)), int(sm.get("map_h", 0))]))
			var chap_i: int = int(sm.get("chapter", 1))
			var src_s: String = str(sm.get("source", "builtin"))
			var is_builtin: bool = (src_s == "builtin")
			var obs_n: int = int(sm.get("obstacles", 0))
			var mon_n: int = int(sm.get("monsters", 0))

			var card := PanelContainer.new()
			var card_sb := make_card_style(Color("#c89b44").darkened(0.22) if is_builtin else Color("#38bdf8").darkened(0.22), Color(0.055, 0.062, 0.098, 0.96), 1)
			card_sb.content_margin_left = 10
			card_sb.content_margin_right = 10
			card_sb.content_margin_top = 8
			card_sb.content_margin_bottom = 8
			card.add_theme_stylebox_override("panel", card_sb)

			var row := HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", 12)
			card.add_child(row)

			# Optional cached 16:9 thumbnail (user://map_thumbs/<slug>.png)
			var thumb_frame := PanelContainer.new()
			thumb_frame.custom_minimum_size = Vector2(128, 72)
			thumb_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var tf_sb := make_card_style(Color("#92400e") if is_builtin else Color("#0284c7"), Color(0.025, 0.03, 0.05, 0.98), 1)
			tf_sb.content_margin_left = 2
			tf_sb.content_margin_right = 2
			tf_sb.content_margin_top = 2
			tf_sb.content_margin_bottom = 2
			thumb_frame.add_theme_stylebox_override("panel", tf_sb)
			var thumb_abs: String = ProjectSettings.globalize_path("user://map_thumbs/%s.png" % slug_s)
			var thumb_loaded: bool = false
			if FileAccess.file_exists(thumb_abs):
				var t_img: Image = Image.load_from_file(thumb_abs)
				if t_img != null and not t_img.is_empty():
					var t_rect := TextureRect.new()
					t_rect.custom_minimum_size = Vector2(122, 66)
					t_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					t_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
					t_rect.texture = ImageTexture.create_from_image(t_img)
					thumb_frame.add_child(t_rect)
					thumb_loaded = true
			if not thumb_loaded:
				var ph_lbl := Label.new()
				ph_lbl.text = "CH.%s\n%s" % [_roman_chapter(chap_i), sz_s]
				ph_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				ph_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				ph_lbl.add_theme_font_size_override("font_size", 11)
				ph_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
				thumb_frame.add_child(ph_lbl)
			row.add_child(thumb_frame)

			# Map info column
			var info_vb := VBoxContainer.new()
			info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info_vb.alignment = BoxContainer.ALIGNMENT_CENTER
			info_vb.add_theme_constant_override("separation", 3)

			var title_row := HBoxContainer.new()
			title_row.alignment = BoxContainer.ALIGNMENT_BEGIN
			title_row.add_theme_constant_override("separation", 6)

			var pill := Label.new()
			pill.text = "[BUILT-IN]" if is_builtin else "[USER]"
			pill.add_theme_font_size_override("font_size", 10)
			pill.add_theme_color_override("font_color", Color("#fde047") if is_builtin else Color("#7dd3fc"))
			title_row.add_child(pill)

			var tl := Label.new()
			tl.text = title_s
			tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tl.clip_text = true
			tl.add_theme_font_size_override("font_size", 14)
			tl.add_theme_color_override("font_color", Color("#fef08a"))
			_apply_display_font(tl)
			title_row.add_child(tl)
			info_vb.add_child(title_row)

			var meta_l := Label.new()
			meta_l.text = "Ch.%s  ·  %s  ·  %d obstacles  ·  %d foes  ·  %s" % [_roman_chapter(chap_i), sz_s, obs_n, mon_n, slug_s]
			meta_l.add_theme_font_size_override("font_size", 11)
			meta_l.add_theme_color_override("font_color", Color("#cbd5e1"))
			info_vb.add_child(meta_l)

			var vdiffs: Array = sm.get("verified_diffs", []) as Array
			var vhash: String = str(sm.get("verified_hash", "")).strip_edges()
			var has_verified: bool = (vhash.length() >= 8 and not vdiffs.is_empty())
			var star_l := Label.new()
			if has_verified:
				var star_parts: String = ""
				for dv in [1, 2, 3]:
					if vdiffs.has(dv):
						star_parts += "★%d" % dv
				star_l.text = "Creator Clear-Check: %s" % star_parts
				star_l.add_theme_color_override("font_color", Color("#86efac"))
			else:
				star_l.text = "Creator Clear-Check: Unverified"
				star_l.add_theme_color_override("font_color", Color("#64748b"))
			star_l.add_theme_font_size_override("font_size", 10)
			info_vb.add_child(star_l)
			row.add_child(info_vb)

			# Action buttons (Play Std / Hard / Apex + Edit)
			var act_vb := VBoxContainer.new()
			act_vb.alignment = BoxContainer.ALIGNMENT_CENTER
			act_vb.add_theme_constant_override("separation", 4)

			var play_row := HBoxContainer.new()
			play_row.add_theme_constant_override("separation", 4)
			var tier_defs: Array = [
				{"dl": 1, "lbl": "Play Std", "col": Color("#4ade80")},
				{"dl": 2, "lbl": "Hard", "col": Color("#f59e0b")},
				{"dl": 3, "lbl": "Apex", "col": Color("#f43f5e")},
			]
			for td in tier_defs:
				var cap_dl: int = int(td["dl"])
				var cap_slug: String = slug_s
				var tc: Color = td["col"]
				var bp := Button.new()
				bp.text = str(td["lbl"])
				_style_compact_modal_btn(bp, tc, Color(tc.r * 0.22, tc.g * 0.22, tc.b * 0.22, 0.96), Color("#ffffff"), 11)
				bp.pressed.connect(func():
					m.active_difficulty = cap_dl
					m.start_map_maker_mode(cap_slug, true, true)
					if m.map_maker != null and int(m.map_maker.get("active_difficulty")) != cap_dl and m.map_maker.has_method("set_difficulty"):
						m.map_maker.set_difficulty(cap_dl)
				)
				_wire_btn_audio(bp, true, false)
				play_row.add_child(bp)
			act_vb.add_child(play_row)

			var b_edit := Button.new()
			b_edit.text = "Edit"
			_style_compact_modal_btn(b_edit, Color("#c89b44"), Color(0.14, 0.10, 0.04, 0.95), Color("#fef08a"), 11)
			var cap_edit_slug: String = slug_s
			b_edit.pressed.connect(func():
				m.start_map_maker_mode(cap_edit_slug, false, false)
			)
			_wire_btn_audio(b_edit, false, false)
			act_vb.add_child(b_edit)
			row.add_child(act_vb)

			list_vb.add_child(card)

	m.modal_overlay.add_child(vbox)
	m.modal_overlay.move_to_front()
	m.modal_overlay.visible = true

func show_chronicle_modal(victory: bool) -> void:
	_set_modal_overlay_bounds(450.0, -255.0, 255.0)
	_title_open = false
	TitleScreenUI.cleanup(m.modal_overlay)
	var wrap := Control.new()
	wrap.custom_minimum_size = Vector2(760, 360)
	wrap.clip_contents = true
	var bg_tint: Color = Color(1.0, 0.86, 0.58, 0.52) if victory else Color(0.95, 0.36, 0.36, 0.48)
	var bg_tex: Texture2D = TitleScreenUI._get_title_backdrop_tex()
	if bg_tex != null:
		var bg_rect := TextureRect.new()
		bg_rect.name = "ChronicleBackdrop"
		bg_rect.texture = bg_tex
		bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg_rect.modulate = bg_tint
		bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		wrap.add_child(bg_rect)
	var cvsp := VideoStreamPlayer.new()
	cvsp.name = "ChronicleVideoBackdrop"
	cvsp.set_anchors_preset(Control.PRESET_FULL_RECT)
	cvsp.expand = true
	cvsp.loop = true
	cvsp.volume_db = -80.0
	cvsp.modulate = bg_tint
	cvsp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not bool(m.reduced_motion_enabled) and DisplayServer.get_name() != "headless":
		var vid_s: VideoStream = TitleScreenUI._get_title_video_stream()
		if vid_s != null:
			cvsp.stream = vid_s
			cvsp.autoplay = true
	else:
		cvsp.visible = false
	wrap.add_child(cvsp)
	if cvsp.stream != null and cvsp.is_inside_tree():
		cvsp.play()
	var scrim := ColorRect.new()
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.02, 0.02, 0.04, 0.46)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(scrim)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 28
	vbox.offset_right = -28
	vbox.offset_top = 24
	vbox.offset_bottom = -24
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	var is_foundry_opening: bool = str(m.get("active_campaign_map_slug")).strip_edges() != ""
	var head := Label.new()
	head.text = ("OUTER CHARGING KILNS CLEARED" if is_foundry_opening else "CRUCIBLE VICTORY") if victory else "FALLEN IN THE CRUCIBLE"
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_color_override("font_color", Color("#fef0c7") if victory else Color("#fda4af"))
	head.add_theme_font_size_override("font_size", 28)
	_apply_display_font(head)
	head.add_theme_color_override("font_outline_color", Color("#090b10"))
	head.add_theme_constant_override("outline_size", 6)
	vbox.add_child(head)

	var body := Label.new()
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_theme_font_size_override("font_size", 14)
	body.add_theme_color_override("font_color", Color("#f1f5f9"))
	body.add_theme_color_override("font_outline_color", Color("#090b10"))
	body.add_theme_constant_override("outline_size", 4)
	var disp_d_chr: int = int(m.call("get_display_depth")) if m.has_method("get_display_depth") else m.depth
	body.text = "Hero: %s\nDepth Reached: %d\nTurns Survived: %d\nMonsters Slain: %d\nAbilities Cast: %d\nTotal XP: %d\nRelics Collected: %d" % [
		m.player_ent.get("name", "Hero"), disp_d_chr, m.turn_num, m.monsters_slain, m.spells_cast, m.xp_total, m.active_relics.size()
	]
	vbox.add_child(body)

	var btn_row := HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 14)
	if victory:
		var cont := Button.new()
		if is_foundry_opening:
			cont.text = "Title Screen"
			cont.custom_minimum_size = Vector2(200, 42)
			GothicFrame.style_forged_button(cont, "iron", Color(1.0, 0.94, 0.80), Color("#f7df9e"), Color("#fef9c3"), 22, 7)
			cont.pressed.connect(func():
				dismiss_modal_overlay()
				show_title_screen()
			)
		else:
			cont.text = "Keep Descending (Endless)"
			cont.custom_minimum_size = Vector2(268, 42)
			GothicFrame.style_forged_button(cont, "iron", Color(1.0, 0.94, 0.80), Color("#f7df9e"), Color("#fef9c3"), 22, 7)
			cont.pressed.connect(func(): dismiss_modal_overlay())
		_wire_btn_audio(cont, false, false)
		btn_row.add_child(cont)
	var new_btn := Button.new()
	new_btn.text = "Descend Again" if (victory and is_foundry_opening) else "Start New Run"
	new_btn.custom_minimum_size = Vector2(220, 44)
	_apply_display_font(new_btn)
	GothicFrame.style_forged_button(new_btn, "ember", Color.WHITE, Color("#fef0c7"), Color("#ffffff"), 22, 8)
	new_btn.pressed.connect(func():
		dismiss_modal_overlay()
		m.start_crucible_descent()
	)
	_wire_btn_audio(new_btn, true, false)
	btn_row.add_child(new_btn)
	vbox.add_child(btn_row)
	wrap.add_child(vbox)
	m.modal_overlay.add_child(wrap)
	m.modal_overlay.move_to_front()
	m.modal_overlay.visible = true

func show_hero_picker() -> void:
	_set_modal_overlay_bounds(450.0, -255.0, 255.0)
	_title_open = false
	TitleScreenUI.cleanup(m.modal_overlay)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	var head := Label.new()
	head.text = "CHOOSE YOUR CRUCIBLE HERO (4 ASYMMETRICAL ARCHETYPES)"
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 16)
	head.add_theme_color_override("font_color", Color("#fde047"))
	_apply_display_font(head)
	vbox.add_child(head)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	var heroes: Array = m._get_all_heroes()
	for i in range(heroes.size()):
		var h: Dictionary = heroes[i]
		var hid_p: String = str(h.get("id", "crag_forge"))
		var prof_p: Dictionary = AbilitySystem.get_hero_combat_profile(hid_p)
		var start_sp: Array = AbilitySystem.get_starting_spell_bar(hid_p)
		var sp_tags := PackedStringArray()
		for ssp in start_sp:
			sp_tags.append(str(ssp.get("name", "")).split(" ")[0])
		var b := Button.new()
		b.custom_minimum_size = Vector2(474, 138)
		b.focus_mode = Control.FOCUS_NONE
		var res_col: Color = prof_p.get("resource_color", Color("#fde047"))
		b.add_theme_stylebox_override("normal", make_card_style(res_col.darkened(0.22), Color(0.055, 0.060, 0.095, 0.96), 2))
		b.add_theme_stylebox_override("hover", make_card_style(res_col.lightened(0.18), Color(0.10, 0.11, 0.17, 0.98), 2))
		var gender_p: String = str(h.get("gender", "MALE")).to_upper()
		var g_sym: String = "♀" if gender_p == "FEMALE" else "♂"
		var g_c: Color = Color("#f472b6") if gender_p == "FEMALE" else Color("#60a5fa")

		var card_hb := HBoxContainer.new()
		card_hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		card_hb.offset_left = 10
		card_hb.offset_right = -10
		card_hb.offset_top = 8
		card_hb.offset_bottom = -8
		card_hb.add_theme_constant_override("separation", 12)
		card_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE

		# Gold-framed Hand-Painted 2D Hero Portrait!
		var pf := PanelContainer.new()
		pf.custom_minimum_size = Vector2(114, 114)
		pf.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pf.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var psb := StyleBoxFlat.new()
		psb.bg_color = Color("#090b12")
		psb.border_color = res_col.lightened(0.10)
		psb.border_width_left = 2
		psb.border_width_right = 2
		psb.border_width_top = 2
		psb.border_width_bottom = 2
		psb.corner_radius_top_left = 5
		psb.corner_radius_top_right = 5
		psb.corner_radius_bottom_left = 5
		psb.corner_radius_bottom_right = 5
		psb.content_margin_left = 2
		psb.content_margin_right = 2
		psb.content_margin_top = 2
		psb.content_margin_bottom = 2
		pf.add_theme_stylebox_override("panel", psb)
		var p_img := TextureRect.new()
		p_img.custom_minimum_size = Vector2(106, 106)
		p_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		p_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		p_img.texture = IconBank.get_hero_portrait(hid_p)
		p_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pf.add_child(p_img)
		card_hb.add_child(pf)

		var info_vb := VBoxContainer.new()
		info_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_vb.alignment = BoxContainer.ALIGNMENT_CENTER
		info_vb.add_theme_constant_override("separation", 4)
		info_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var nm_lbl := Label.new()
		nm_lbl.text = "%s %s — %s" % [g_sym, str(h.get("heroName", "Hero")).to_upper(), str(h.get("title", ""))]
		nm_lbl.add_theme_font_size_override("font_size", 14)
		nm_lbl.add_theme_color_override("font_color", Color("#fef08a"))
		_apply_display_font(nm_lbl)
		nm_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_vb.add_child(nm_lbl)

		var st_lbl := Label.new()
		st_lbl.text = "HP %d · ARM %d · SPD %d · FOC %d  |  %s" % [
			int(prof_p.get("max_hp", 34)),
			int(prof_p.get("armor", 2)),
			int(round(float(prof_p.get("move_speed", 200.0)))),
			int(round(float(prof_p.get("focus_max", 100.0)))),
			str(prof_p.get("resource_name", "FOCUS")),
		]
		st_lbl.add_theme_font_size_override("font_size", 11)
		st_lbl.add_theme_color_override("font_color", g_c.lightened(0.22))
		st_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_vb.add_child(st_lbl)

		var kt_lbl := Label.new()
		kt_lbl.text = "LMB: %s · E: Kick/Act · Spc: %s" % [
			str(prof_p.get("lmb_label", "Cleave")),
			str(prof_p.get("space_label", "Jump")),
		]
		kt_lbl.add_theme_font_size_override("font_size", 11)
		kt_lbl.add_theme_color_override("font_color", Color("#e2e8f0"))
		kt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_vb.add_child(kt_lbl)

		var sp_lbl := Label.new()
		if hid_p == "crag_forge":
			sp_lbl.text = "Pure Steel Start (0 Spells · 4 Physical Actives)"
		else:
			sp_lbl.text = "Start: %s" % " · ".join(sp_tags)
		sp_lbl.add_theme_font_size_override("font_size", 11)
		sp_lbl.add_theme_color_override("font_color", res_col.lightened(0.18))
		sp_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info_vb.add_child(sp_lbl)

		card_hb.add_child(info_vb)
		b.add_child(card_hb)
		b.tooltip_text = "%s\nLMB: %s\nE: %s\nSPACE: %s\nSHIFT: %s" % [
			str(prof_p.get("quirk_name", "")),
			str(prof_p.get("lmb_desc", "")),
			str(prof_p.get("rmb_desc", "")),
			str(prof_p.get("space_desc", "")),
			str(prof_p.get("shift_desc", "")),
		]
		var idx_c: int = i
		b.pressed.connect(func():
			m.selected_hero_idx = idx_c
			dismiss_modal_overlay()
			m.start_crucible_descent()
		)
		_wire_btn_audio(b, true, false)
		grid.add_child(b)
	vbox.add_child(grid)

	var close_btn := Button.new()
	close_btn.text = "Close (Esc)"
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(func(): dismiss_modal_overlay())
	_wire_btn_audio(close_btn, false, true)
	vbox.add_child(close_btn)
	m.modal_overlay.add_child(vbox)
	m.modal_overlay.move_to_front()
	m.modal_overlay.visible = true

func show_progression_draft_modal(on_done: Callable = Callable()) -> void:
	TitleScreenUI.cleanup(m.modal_overlay)
	var hid_p: String = str(m.hero_data.get("id", "crag_forge"))
	var uc_v: Variant = m.get("unlocked_combos")
	var am_v: Variant = m.get("ability_morphs")
	var state: Dictionary = {
		"active_spell_bar": m.active_spell_bar,
		"unlocked_spell_ids": m.unlocked_spell_ids,
		"unlocked_combos": uc_v as Dictionary if uc_v is Dictionary else {},
		"ability_morphs": am_v as Dictionary if am_v is Dictionary else {},
		"belt_items": m.belt_items,
		"hero_level": _get_hero_level(),
	}
	var choices: Array = ProgressionSys.roll_level_up_draft(hid_p, state, m.rng, 3)
	if choices.is_empty():
		dismiss_modal_overlay()
		if on_done.is_valid():
			on_done.call()
		return

	# Compact centered bounds (748x316 -> x:266..1014, y:188..504 at 1280x720):
	# zero overlap with Vitality Plate, Level-Up pill, OVERSEERS panel, or Dungeon Floor tooltip!
	_set_modal_overlay_bounds(374.0, -172.0, 144.0)

	var mc := MarginContainer.new()
	mc.add_theme_constant_override("margin_left", 8)
	mc.add_theme_constant_override("margin_right", 8)
	mc.add_theme_constant_override("margin_top", 8)
	mc.add_theme_constant_override("margin_bottom", 6)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	mc.add_child(vbox)

	var cur_lv: int = _get_hero_level()
	var pend_n: int = _get_pending_level_ups()
	var head := Label.new()
	head.text = "▲ LEVEL %d — CHOOSE AN UPGRADE" % cur_lv
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 18)
	head.add_theme_color_override("font_color", Color("#fef08a"))
	_apply_display_font(head)
	vbox.add_child(head)

	var active_cap_m: int = int(m.hero_profile.get("active_cap", 3 if hid_p == "crag_forge" else 8))
	var queue_txt: String = ("  ·  %d picks queued" % pend_n) if pend_n > 1 else ""
	var sub_h := Label.new()
	sub_h.text = "%s (%d / %d Actives)%s — Forge your combat style!" % [str(m.player_ent.get("name", "Hero")), m.active_spell_bar.size(), active_cap_m, queue_txt]
	sub_h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_h.add_theme_font_size_override("font_size", 11)
	sub_h.add_theme_color_override("font_color", Color("#d6c7a8"))
	vbox.add_child(sub_h)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)

	for card_v in choices:
		if not (card_v is Dictionary):
			continue
		var card: Dictionary = card_v as Dictionary
		var kind_s: String = str(card.get("kind", "MASTERY")).to_upper()
		var kind_col: Color = Color("#94a3b8")
		var bg_col: Color = Color(0.055, 0.062, 0.088, 0.97)
		match kind_s:
			"ACTIVE":
				kind_col = Color("#fb923c")
				bg_col = Color(0.095, 0.060, 0.036, 0.97)
			"COMBO":
				kind_col = Color("#facc15")
				bg_col = Color(0.092, 0.078, 0.030, 0.97)
			"MORPH":
				kind_col = Color("#f97316")
				bg_col = Color(0.098, 0.052, 0.032, 0.97)
			_:
				kind_col = Color("#94a3b8")
				bg_col = Color(0.058, 0.066, 0.090, 0.97)

		var card_btn := Button.new()
		card_btn.custom_minimum_size = Vector2(222, 220)
		card_btn.focus_mode = Control.FOCUS_NONE
		var n_sb: StyleBoxFlat = make_accent_card_style(kind_col, bg_col)
		var h_sb: StyleBoxFlat = make_accent_card_style(kind_col.lightened(0.28), bg_col.lightened(0.09))
		h_sb.shadow_color = Color(kind_col.r, kind_col.g, kind_col.b, 0.45)
		h_sb.shadow_size = 12
		var p_sb: StyleBoxFlat = make_accent_card_style(Color("#fef08a"), bg_col.darkened(0.18))
		card_btn.add_theme_stylebox_override("normal", n_sb)
		card_btn.add_theme_stylebox_override("hover", h_sb)
		card_btn.add_theme_stylebox_override("pressed", p_sb)

		# Match make_accent_card_style iron-rail inner padding (L20 / R18 / T18 / B16)
		var cvb := VBoxContainer.new()
		cvb.set_anchors_preset(Control.PRESET_FULL_RECT)
		cvb.offset_left = 20
		cvb.offset_right = -18
		cvb.offset_top = 18
		cvb.offset_bottom = -16
		cvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_theme_constant_override("separation", 5)

		var tag_l := Label.new()
		tag_l.text = str(card.get("tag", kind_s))
		tag_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tag_l.add_theme_font_size_override("font_size", 9)
		tag_l.add_theme_color_override("font_color", kind_col.lightened(0.20))
		tag_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(tag_l)

		var card_tex: Texture2D = IconBank.get_icon(_get_draft_card_icon_id(card))
		if card_tex != null:
			var ic_frame := PanelContainer.new()
			ic_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			ic_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ifs := make_card_style(kind_col.darkened(0.18), Color(0.03, 0.025, 0.035, 0.88), 1)
			ifs.content_margin_left = 4
			ifs.content_margin_right = 4
			ifs.content_margin_top = 4
			ifs.content_margin_bottom = 4
			ic_frame.add_theme_stylebox_override("panel", ifs)
			ic_frame.add_child(_make_icon_rect(card_tex, 32, Color.WHITE.lerp(kind_col.lightened(0.35), 0.25)))
			cvb.add_child(ic_frame)
		else:
			var ic_l := Label.new()
			ic_l.text = _get_draft_card_rune(card)
			ic_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			ic_l.add_theme_font_size_override("font_size", 26)
			ic_l.add_theme_color_override("font_color", kind_col.lightened(0.32))
			_apply_display_font(ic_l)
			ic_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cvb.add_child(ic_l)

		var nm_l := Label.new()
		nm_l.text = str(card.get("name", "Upgrade"))
		nm_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nm_l.add_theme_font_size_override("font_size", 14)
		nm_l.add_theme_color_override("font_color", kind_col.lightened(0.32))
		_apply_display_font(nm_l)
		nm_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(nm_l)

		var ds_l := Label.new()
		ds_l.text = str(card.get("desc", ""))
		ds_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ds_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ds_l.size_flags_vertical = Control.SIZE_EXPAND_FILL
		ds_l.add_theme_font_size_override("font_size", 10)
		ds_l.add_theme_color_override("font_color", Color("#e2e8f0"))
		ds_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(ds_l)

		var claim_l := Label.new()
		claim_l.text = "Click to Claim"
		claim_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		claim_l.add_theme_font_size_override("font_size", 9)
		claim_l.add_theme_color_override("font_color", Color("#b6a27b"))
		claim_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(claim_l)

		card_btn.add_child(cvb)
		var card_copy: Dictionary = card.duplicate(true)
		var cb_done: Callable = on_done
		var pop_col: Color = kind_col
		var rune_txt: String = _get_draft_card_rune(card)
		card_btn.pressed.connect(func():
			var applied: bool = ProgressionSys.apply_draft_choice(m, card_copy)
			var k_txt: String = str(card_copy.get("kind", "UPGRADE"))
			var nm_txt: String = str(card_copy.get("name", "Upgrade"))
			var cur_pend: int = _get_pending_level_ups()
			if m.get("pending_level_ups") != null:
				m.set("pending_level_ups", maxi(0, cur_pend - 1))
			if applied:
				if m.sfx != null:
					m.sfx.play("relic_equip", -4.5)
					m.sfx.play_stinger("relic_found", -3.0)
				if m.has_method("_spawn_popup"):
					m._spawn_popup(m.player_ent["pos"], "%s %s: %s!" % [rune_txt, k_txt, nm_txt], pop_col)
				m._log("▲ Level-Up [%s]: %s %s — %s" % [k_txt, rune_txt, nm_txt, str(card_copy.get("desc", ""))])
			else:
				m._log("⚠ Could not apply Level-Up choice: %s" % nm_txt)
			refresh_hud()
			if _get_pending_level_ups() > 0:
				show_progression_draft_modal(cb_done)
			else:
				dismiss_modal_overlay()
				if cb_done.is_valid():
					cb_done.call()
		)
		_wire_btn_audio(card_btn, false, false, false)
		row.add_child(card_btn)
	vbox.add_child(row)

	m.modal_overlay.add_child(mc)
	m.modal_overlay.move_to_front()
	m.modal_overlay.visible = true

func show_spell_draft_modal(title_txt: String, on_done: Callable = Callable()) -> void:
	_set_modal_overlay_bounds(450.0, -255.0, 255.0)
	TitleScreenUI.cleanup(m.modal_overlay)
	var hid_d: String = str(m.hero_data.get("id", "crag_forge"))
	var choices: Array = AbilitySystem.roll_spell_draft_choices(hid_d, m.unlocked_spell_ids, m.rng, 3)
	if choices.is_empty():
		dismiss_modal_overlay()
		if on_done.is_valid():
			on_done.call()
		return

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	var head := Label.new()
	head.text = title_txt
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 18)
	head.add_theme_color_override("font_color", Color("#7dd3fc"))
	vbox.add_child(head)

	var sub_h := Label.new()
	sub_h.text = "Expand %s's spellbook (%d / 8 slots) — unlock signature tricks or draft missing Elements!" % [str(m.player_ent.get("name", "Hero")), m.active_spell_bar.size()]
	sub_h.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_h.add_theme_font_size_override("font_size", 12)
	sub_h.add_theme_color_override("font_color", Color("#cbd5e1"))
	vbox.add_child(sub_h)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	var cd_mult: float = float(m.hero_profile.get("spell_cd_mult", 1.0))
	for sp in choices:
		var scol: Color = sp.get("color", Color("#38bdf8"))
		var tag_s: String = str(sp.get("draft_tag", "📜 ARCANE TOME"))
		var tag_col: Color = Color("#fde047") if tag_s.contains("HERO") else (Color("#38bdf8") if tag_s.contains("ELEMENT") else Color("#c084fc"))
		var card_btn := Button.new()
		card_btn.custom_minimum_size = Vector2(256, 210)
		card_btn.focus_mode = Control.FOCUS_NONE
		card_btn.add_theme_stylebox_override("normal", make_card_style(scol, Color(0.05, 0.08, 0.14, 0.97), 2))
		card_btn.add_theme_stylebox_override("hover", make_card_style(scol.lightened(0.28), Color("#1e293b"), 3))
		var cvb := VBoxContainer.new()
		cvb.set_anchors_preset(Control.PRESET_FULL_RECT)
		cvb.offset_left = 12
		cvb.offset_right = -12
		cvb.offset_top = 10
		cvb.offset_bottom = -10
		cvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_theme_constant_override("separation", 6)

		var tag_l := Label.new()
		tag_l.text = tag_s
		tag_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_l.add_theme_font_size_override("font_size", 10)
		tag_l.add_theme_color_override("font_color", tag_col)
		tag_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(tag_l)

		var ic := Label.new()
		ic.text = str(sp.get("icon", "✦"))
		ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ic.add_theme_font_size_override("font_size", 32)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(ic)

		var nm := Label.new()
		var rt_cd_s: float = maxf(0.75, float(int(sp.get("cooldown", 2))) * 1.45 * cd_mult)
		nm.text = "%s  (%.1fs)" % [str(sp.get("name", "Spell")), rt_cd_s]
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.add_theme_font_size_override("font_size", 14)
		nm.add_theme_color_override("font_color", scol.lightened(0.25))
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(nm)

		var ds := Label.new()
		ds.text = str(sp.get("rules", ""))
		ds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ds.add_theme_font_size_override("font_size", 11)
		ds.add_theme_color_override("font_color", Color("#e2e8f0"))
		ds.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(ds)

		card_btn.add_child(cvb)
		var sp_copy: Dictionary = (sp as Dictionary).duplicate(true)
		var cb_done: Callable = on_done
		card_btn.pressed.connect(func():
			m.unlock_spell(sp_copy)
			if m.sfx != null:
				m.sfx.play("relic_equip", -5.0)
			m._spawn_popup(m.player_ent["pos"], "📖 LEARNED %s %s!" % [str(sp_copy["icon"]), str(sp_copy["name"])], scol)
			m._log("📖 Learned Spell [%d]: %s %s — %s" % [m.active_spell_bar.size(), str(sp_copy["icon"]), str(sp_copy["name"]), str(sp_copy["rules"])])
			dismiss_modal_overlay()
			refresh_hud()
			if cb_done.is_valid():
				cb_done.call()
		)
		_wire_btn_audio(card_btn, false, false, false)
		row.add_child(card_btn)
	vbox.add_child(row)

	var skip_btn := Button.new()
	skip_btn.text = "Skip Spell (+25 Crucible Slag)"
	skip_btn.focus_mode = Control.FOCUS_NONE
	var cb_skip: Callable = on_done
	skip_btn.pressed.connect(func():
		m.xp_total += 25
		dismiss_modal_overlay()
		refresh_hud()
		if cb_skip.is_valid():
			cb_skip.call()
	)
	_wire_btn_audio(skip_btn, false, true)
	vbox.add_child(skip_btn)
	m.modal_overlay.add_child(vbox)
	m.modal_overlay.move_to_front()
	m.modal_overlay.visible = true

func show_relic_draft_modal(title_txt: String) -> void:
	_set_modal_overlay_bounds(450.0, -255.0, 255.0)
	TitleScreenUI.cleanup(m.modal_overlay)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	var head := Label.new()
	head.text = title_txt
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 18)
	head.add_theme_color_override("font_color", Color("#fde047"))
	vbox.add_child(head)

	var choices: Array = RelicSys.roll_draft_choices(m.active_relic_ids, m.rng, 3)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	for rel in choices:
		var rcol: Color = rel.get("color", Color("#fbbf24"))
		var card_btn := Button.new()
		card_btn.custom_minimum_size = Vector2(250, 175)
		card_btn.focus_mode = Control.FOCUS_NONE
		card_btn.add_theme_stylebox_override("normal", make_card_style(rcol, Color(0.06, 0.08, 0.14, 0.96), 2))
		card_btn.add_theme_stylebox_override("hover", make_card_style(rcol.lightened(0.25), Color("#1e293b"), 3))
		var cvb := VBoxContainer.new()
		cvb.set_anchors_preset(Control.PRESET_FULL_RECT)
		cvb.offset_left = 12
		cvb.offset_right = -12
		cvb.offset_top = 12
		cvb.offset_bottom = -12
		cvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_theme_constant_override("separation", 8)
		var ic := Label.new()
		ic.text = str(rel.get("icon", "✦"))
		ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ic.add_theme_font_size_override("font_size", 34)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(ic)
		var nm := Label.new()
		nm.text = str(rel.get("name", "Relic"))
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.add_theme_font_size_override("font_size", 15)
		nm.add_theme_color_override("font_color", rcol.lightened(0.2))
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(nm)
		var ds := Label.new()
		ds.text = str(rel.get("desc", ""))
		ds.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		ds.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ds.add_theme_font_size_override("font_size", 12)
		ds.add_theme_color_override("font_color", Color("#e2e8f0"))
		ds.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cvb.add_child(ds)
		card_btn.add_child(cvb)
		var rel_copy: Dictionary = rel
		card_btn.pressed.connect(func():
			var rid: String = str(rel_copy["id"])
			m.active_relics.append(rel_copy)
			m.active_relic_ids[rid] = true
			if rid == "RELIC_AEGIS_WARD":
				m.player_ent["ward"] = int(m.player_ent.get("ward", 0)) + 8
			elif rid == "RELIC_PRISM_LENS":
				m.apply_prism_lens_belt_bonus()
			if m.sfx != null:
				m.sfx.play("relic_equip", -4.5)
				m.sfx.play_stinger("relic_found", -3.0)
			m._spawn_popup(m.player_ent["pos"], "%s %s!" % [str(rel_copy["icon"]), str(rel_copy["name"])], rcol)
			m._log("✨ Claimed Crucible Relic: %s %s — %s" % [str(rel_copy["icon"]), str(rel_copy["name"]), str(rel_copy["desc"])])
			dismiss_modal_overlay()
			refresh_hud()
		)
		_wire_btn_audio(card_btn, false, false, false)
		row.add_child(card_btn)
	vbox.add_child(row)

	var skip_btn := Button.new()
	skip_btn.text = "Skip Relic"
	skip_btn.focus_mode = Control.FOCUS_NONE
	skip_btn.pressed.connect(func():
		dismiss_modal_overlay()
		refresh_hud()
	)
	_wire_btn_audio(skip_btn, false, true)
	vbox.add_child(skip_btn)
	m.modal_overlay.add_child(vbox)
	m.modal_overlay.move_to_front()
	m.modal_overlay.visible = true

func show_combat_log_modal() -> void:
	_set_modal_overlay_bounds(450.0, -255.0, 255.0)
	TitleScreenUI.cleanup(m.modal_overlay)
	var vbox := VBoxContainer.new()
	var head := Label.new()
	head.text = "📜 COMBAT CHRONICLE (Recent Events)"
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_color_override("font_color", Color("#fbbf24"))
	vbox.add_child(head)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var lb := VBoxContainer.new()
	for i in range(m.combat_log_history.size() - 1, -1, -1):
		var l := Label.new()
		l.text = m.combat_log_history[i]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb.add_child(l)
	sc.add_child(lb)
	vbox.add_child(sc)
	var cb := Button.new()
	cb.text = "Close (Esc)"
	cb.focus_mode = Control.FOCUS_NONE
	cb.pressed.connect(func():
		dismiss_modal_overlay()
	)
	_wire_btn_audio(cb, false, true)
	vbox.add_child(cb)
	m.modal_overlay.add_child(vbox)
	m.modal_overlay.move_to_front()
	m.modal_overlay.visible = true

func show_pause_menu_modal() -> void:
	_set_modal_overlay_bounds(450.0, -255.0, 255.0)
	_title_open = false
	TitleScreenUI.cleanup(m.modal_overlay)
	if not _pause_muffle_active:
		_pause_muffle_active = true
		if m.sfx != null:
			m.sfx.set_paused_muffle(true)
			m.sfx.play("ui_modal_open", -7.5)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	var head := Label.new()
	head.text = "KINETIC CRUCIBLE — GAME MENU"
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_font_size_override("font_size", 17)
	head.add_theme_color_override("font_color", Color("#f7df9e"))
	_apply_display_font(head)
	vbox.add_child(head)

	# Expanded 5-Slider Forged-Iron Live Audio Mixer (Master/SFX/Music/Ambience/Voice + DR + Accessibility + Device + Audition Bench)
	if m.sfx != null:
		var mix_panel := PanelContainer.new()
		var mix_sb := StyleBoxFlat.new()
		mix_sb.bg_color = Color(0.055, 0.070, 0.115, 0.94)
		mix_sb.border_color = Color(0.62, 0.46, 0.24, 0.72)
		mix_sb.set_border_width_all(1)
		mix_sb.set_corner_radius_all(6)
		mix_sb.content_margin_left = 10
		mix_sb.content_margin_right = 10
		mix_sb.content_margin_top = 7
		mix_sb.content_margin_bottom = 7
		mix_panel.add_theme_stylebox_override("panel", mix_sb)
		var mix_vb := VBoxContainer.new()
		mix_vb.add_theme_constant_override("separation", 6)

		var make_vol_row := func(slider_name: String, lbl_txt: String, col: Color, init_db: float, setter_fn: Callable) -> HBoxContainer:
			var row_h := HBoxContainer.new()
			row_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row_h.add_theme_constant_override("separation", 6)
			var lb := Label.new()
			lb.text = lbl_txt
			lb.custom_minimum_size = Vector2(76, 0)
			lb.add_theme_font_size_override("font_size", 12)
			lb.add_theme_color_override("font_color", col)
			row_h.add_child(lb)
			var sl := HSlider.new()
			sl.name = slider_name
			sl.min_value = 0.0
			sl.max_value = 100.0
			sl.step = 1.0
			var init_pct: float = round(_db_to_pct(init_db))
			sl.value = init_pct
			sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sl.focus_mode = Control.FOCUS_NONE
			var vl := Label.new()
			vl.custom_minimum_size = Vector2(40, 0)
			vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			vl.text = _fmt_vol_pct(init_pct)
			vl.add_theme_font_size_override("font_size", 11)
			vl.add_theme_color_override("font_color", Color("#cbd5e1"))
			sl.value_changed.connect(func(v: float):
				setter_fn.call(_pct_to_db(v))
				vl.text = _fmt_vol_pct(v)
			)
			sl.drag_ended.connect(func(_changed: bool):
				if m.sfx != null:
					m.sfx.play("ui_slider", -10.0, 1.0, true)
					m.sfx.save_settings()
			)
			row_h.add_child(sl)
			row_h.add_child(vl)
			return row_h

		var sl_grid := GridContainer.new()
		sl_grid.columns = 2
		sl_grid.add_theme_constant_override("h_separation", 18)
		sl_grid.add_theme_constant_override("v_separation", 4)
		sl_grid.add_child(make_vol_row.call("MasterVolumeSlider", "Master", Color("#fef08a"), m.sfx.master_volume_db, Callable(m.sfx, "set_master_volume_db")))
		sl_grid.add_child(make_vol_row.call("SfxVolumeSlider", "SFX", Color("#fde68a"), m.sfx.sfx_volume_db, Callable(m.sfx, "set_sfx_volume_db")))
		sl_grid.add_child(make_vol_row.call("MusicVolumeSlider", "Music", Color("#c4b5fd"), m.sfx.music_volume_db, Callable(m.sfx, "set_music_volume_db")))
		sl_grid.add_child(make_vol_row.call("AmbienceVolumeSlider", "Ambience", Color("#bae6fd"), m.sfx.ambience_volume_db, Callable(m.sfx, "set_ambience_volume_db")))
		sl_grid.add_child(make_vol_row.call("VoiceVolumeSlider", "Voice", Color("#86efac"), m.sfx.voice_volume_db, Callable(m.sfx, "set_voice_volume_db")))

		# Dynamic Range Preset cell
		var dr_row := HBoxContainer.new()
		dr_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dr_row.add_theme_constant_override("separation", 6)
		var dr_lbl := Label.new()
		dr_lbl.text = "Dyn Range"
		dr_lbl.custom_minimum_size = Vector2(76, 0)
		dr_lbl.add_theme_font_size_override("font_size", 12)
		dr_lbl.add_theme_color_override("font_color", Color("#fbbf24"))
		dr_row.add_child(dr_lbl)
		var dr_opt := OptionButton.new()
		dr_opt.name = "DynamicRangeOption"
		dr_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dr_opt.focus_mode = Control.FOCUS_NONE
		dr_opt.add_theme_font_size_override("font_size", 11)
		dr_opt.add_item("Cinema")
		dr_opt.add_item("Standard")
		dr_opt.add_item("Night Mode")
		var dr_keys: PackedStringArray = PackedStringArray(["CINEMA", "STANDARD", "NIGHT"])
		var cur_dr: String = str(m.sfx.dynamic_range_preset).to_upper()
		var dr_sel: int = 1
		for dri in range(dr_keys.size()):
			if dr_keys[dri] == cur_dr:
				dr_sel = dri
				break
		dr_opt.select(dr_sel)
		dr_opt.item_selected.connect(func(idx: int):
			if idx >= 0 and idx < dr_keys.size() and m.sfx != null:
				m.sfx.set_dynamic_range(dr_keys[idx])
				m.sfx.play("ui_click", -8.0)
				m.sfx.save_settings()
		)
		_wire_btn_audio(dr_opt, false, false, false)
		dr_row.add_child(dr_opt)
		sl_grid.add_child(dr_row)
		mix_vb.add_child(sl_grid)

		# Row 2: Accessibility, Voice & Phase 8 Toggles (compact 3×2 grid)
		var tog_grid := GridContainer.new()
		tog_grid.columns = 3
		tog_grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tog_grid.add_theme_constant_override("h_separation", 14)
		tog_grid.add_theme_constant_override("v_separation", 2)
		var make_toggle := func(node_name: String, lbl_txt: String, init_on: bool, on_toggle: Callable) -> CheckButton:
			var cb_t := CheckButton.new()
			cb_t.name = node_name
			cb_t.text = lbl_txt
			cb_t.button_pressed = init_on
			cb_t.focus_mode = Control.FOCUS_NONE
			cb_t.add_theme_font_size_override("font_size", 11)
			cb_t.add_theme_color_override("font_color", Color("#e2e8f0"))
			cb_t.toggled.connect(func(on: bool):
				on_toggle.call(on)
				if m.sfx != null:
					m.sfx.play("ui_click", -9.0)
					m.sfx.save_settings()
			)
			_wire_btn_audio(cb_t, false, false, false)
			return cb_t
		tog_grid.add_child(make_toggle.call("MonoDownmixCheck", "Mono", bool(m.sfx.mono_downmix), func(on: bool): m.sfx.set_mono_downmix(on)))
		tog_grid.add_child(make_toggle.call("GlintBoostCheck", "Glint +3dB", bool(m.sfx.glint_boost_enabled), func(on: bool): m.sfx.set_glint_boost(on)))
		tog_grid.add_child(make_toggle.call("EffortsCheck", "Efforts", bool(m.sfx.efforts_enabled), func(on: bool): m.sfx.set_efforts_enabled(on)))
		tog_grid.add_child(make_toggle.call("DialogueCheck", "Dialogue", bool(m.sfx.dialogue_enabled), func(on: bool):
			m.sfx.set_dialogue_enabled(on)
			m.voices_enabled = on
		))
		tog_grid.add_child(make_toggle.call("EmblemsCheck", "Voice Emblems", bool(m.sfx.emblems_enabled), func(on: bool): m.sfx.set_emblems_enabled(on)))
		tog_grid.add_child(make_toggle.call("BeatSyncCheck", "Beat-Sync Foundry", bool(m.sfx.beat_sync_machinery), func(on: bool): m.sfx.set_beat_sync_machinery(on)))
		mix_vb.add_child(tog_grid)

		# Row 3: Live Audio Output Device Picker + Sound Test + Audio Bench (F9)
		var dev_hb := HBoxContainer.new()
		dev_hb.add_theme_constant_override("separation", 8)
		var dev_lbl := Label.new()
		dev_lbl.text = "🎧 Output"
		dev_lbl.add_theme_font_size_override("font_size", 11)
		dev_lbl.add_theme_color_override("font_color", Color("#cbd5e1"))
		dev_hb.add_child(dev_lbl)
		var dev_opt := OptionButton.new()
		dev_opt.name = "OutputDeviceOption"
		dev_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dev_opt.focus_mode = Control.FOCUS_NONE
		dev_opt.add_theme_font_size_override("font_size", 11)
		var devs: PackedStringArray = m.sfx.get_output_devices()
		if devs.is_empty():
			devs = PackedStringArray(["Default"])
		var cur_dev: String = m.sfx.get_output_device()
		var sel_idx: int = 0
		for di in range(devs.size()):
			dev_opt.add_item(devs[di])
			if devs[di] == cur_dev:
				sel_idx = di
		dev_opt.select(sel_idx)
		dev_opt.item_selected.connect(func(idx: int):
			if idx >= 0 and idx < dev_opt.item_count and m.sfx != null:
				m.sfx.set_output_device(dev_opt.get_item_text(idx))
				m.sfx.save_settings()
				m.sfx.play_test_tone()
		)
		_wire_btn_audio(dev_opt, false, false, false)
		dev_hb.add_child(dev_opt)
		var test_btn := Button.new()
		test_btn.name = "TestSoundBtn"
		test_btn.text = "🔔 Test Sound"
		test_btn.custom_minimum_size = Vector2(114, 24)
		test_btn.focus_mode = Control.FOCUS_NONE
		test_btn.add_theme_font_size_override("font_size", 11)
		test_btn.pressed.connect(func():
			if m.sfx != null:
				m.sfx.play_test_tone()
		)
		_wire_btn_audio(test_btn, false, false, false)
		dev_hb.add_child(test_btn)
		var bench_btn := Button.new()
		bench_btn.name = "AudioBenchBtn"
		bench_btn.text = "🎛 Audio Bench (F9)"
		bench_btn.custom_minimum_size = Vector2(142, 24)
		bench_btn.focus_mode = Control.FOCUS_NONE
		bench_btn.add_theme_font_size_override("font_size", 11)
		bench_btn.pressed.connect(func():
			dismiss_modal_overlay()
			m.open_audio_audition_bench()
		)
		_wire_btn_audio(bench_btn, false, false)
		dev_hb.add_child(bench_btn)
		mix_vb.add_child(dev_hb)

		mix_panel.add_child(mix_vb)
		vbox.add_child(mix_panel)

	# Compact Display / Atmosphere Toggle Bar (Impact Flash & Foreground Framing)
	var vis_bar := HBoxContainer.new()
	vis_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	vis_bar.add_theme_constant_override("separation", 18)
	var init_iflash: bool = bool(m.diorama_3d.impact_flash_enabled) if (m.diorama_3d != null and "impact_flash_enabled" in m.diorama_3d) else true
	var init_fframe: bool = bool(m.diorama_3d.fore_frame_enabled) if (m.diorama_3d != null and "fore_frame_enabled" in m.diorama_3d) else true
	var cb_iflash := CheckButton.new()
	cb_iflash.name = "ImpactFlashCheck"
	cb_iflash.text = "Impact Flash"
	cb_iflash.button_pressed = init_iflash
	cb_iflash.focus_mode = Control.FOCUS_NONE
	cb_iflash.add_theme_font_size_override("font_size", 11)
	cb_iflash.add_theme_color_override("font_color", Color("#e2e8f0"))
	cb_iflash.toggled.connect(func(on: bool):
		if m.diorama_3d != null:
			if m.diorama_3d.has_method("set_impact_flash_enabled"):
				m.diorama_3d.call("set_impact_flash_enabled", on)
			elif "impact_flash_enabled" in m.diorama_3d:
				m.diorama_3d.impact_flash_enabled = on
		if m.sfx != null:
			m.sfx.play("ui_click", -9.0)
	)
	_wire_btn_audio(cb_iflash, false, false, false)
	vis_bar.add_child(cb_iflash)
	var cb_fframe := CheckButton.new()
	cb_fframe.name = "ForeFrameCheck"
	cb_fframe.text = "Foreground Framing"
	cb_fframe.button_pressed = init_fframe
	cb_fframe.focus_mode = Control.FOCUS_NONE
	cb_fframe.add_theme_font_size_override("font_size", 11)
	cb_fframe.add_theme_color_override("font_color", Color("#e2e8f0"))
	cb_fframe.toggled.connect(func(on: bool):
		if m.diorama_3d != null:
			if m.diorama_3d.has_method("set_fore_frame_enabled"):
				m.diorama_3d.call("set_fore_frame_enabled", on)
			elif "fore_frame_enabled" in m.diorama_3d:
				m.diorama_3d.fore_frame_enabled = on
		if m.sfx != null:
			m.sfx.play("ui_click", -9.0)
	)
	_wire_btn_audio(cb_fframe, false, false, false)
	vis_bar.add_child(cb_fframe)
	vbox.add_child(vis_bar)

	# Accessibility / Visual Neuroscience Toggle Bar (Reduced Motion, High-Vis Telegraphs, Smart Platform Zoom & Oil-Painted Portraits)
	var vis_bar2 := HBoxContainer.new()
	vis_bar2.alignment = BoxContainer.ALIGNMENT_CENTER
	vis_bar2.add_theme_constant_override("separation", 12)
	var init_rm: bool = bool(m.reduced_motion_enabled)
	var init_hv: bool = bool(m.high_vis_telegraphs_enabled)
	var init_sz: bool = bool(m.smart_zoom_enabled)
	var init_pp: bool = bool(m.painted_portraits_enabled)
	var cb_rm := CheckButton.new()
	cb_rm.name = "ReducedMotionCheck"
	cb_rm.text = "Reduced Motion"
	cb_rm.button_pressed = init_rm
	cb_rm.focus_mode = Control.FOCUS_NONE
	cb_rm.add_theme_font_size_override("font_size", 11)
	cb_rm.add_theme_color_override("font_color", Color("#e2e8f0"))
	cb_rm.toggled.connect(func(on: bool):
		m.set_reduced_motion(on)
		m.save_visual_settings()
		if m.sfx != null:
			m.sfx.play("ui_click", -9.0)
	)
	_wire_btn_audio(cb_rm, false, false, false)
	vis_bar2.add_child(cb_rm)
	var cb_hv := CheckButton.new()
	cb_hv.name = "HighVisTelegraphsCheck"
	cb_hv.text = "High-Vis Telegraphs"
	cb_hv.button_pressed = init_hv
	cb_hv.focus_mode = Control.FOCUS_NONE
	cb_hv.add_theme_font_size_override("font_size", 11)
	cb_hv.add_theme_color_override("font_color", Color("#e2e8f0"))
	cb_hv.toggled.connect(func(on: bool):
		m.set_high_vis_telegraphs(on)
		m.save_visual_settings()
		if m.sfx != null:
			m.sfx.play("ui_click", -9.0)
	)
	_wire_btn_audio(cb_hv, false, false, false)
	vis_bar2.add_child(cb_hv)
	var cb_sz := CheckButton.new()
	cb_sz.name = "SmartZoomCheck"
	cb_sz.text = "Smart Platform Zoom"
	cb_sz.button_pressed = init_sz
	cb_sz.focus_mode = Control.FOCUS_NONE
	cb_sz.add_theme_font_size_override("font_size", 11)
	cb_sz.add_theme_color_override("font_color", Color("#e2e8f0"))
	cb_sz.toggled.connect(func(on: bool):
		m.set_smart_zoom(on)
		m.save_visual_settings()
		if m.sfx != null:
			m.sfx.play("ui_click", -9.0)
	)
	_wire_btn_audio(cb_sz, false, false, false)
	vis_bar2.add_child(cb_sz)
	var cb_pp := CheckButton.new()
	cb_pp.name = "PaintedPortraitCheck"
	cb_pp.text = "Oil-Painted Portraits"
	cb_pp.button_pressed = init_pp
	cb_pp.focus_mode = Control.FOCUS_NONE
	cb_pp.add_theme_font_size_override("font_size", 11)
	cb_pp.add_theme_color_override("font_color", Color("#e2e8f0"))
	cb_pp.toggled.connect(func(on: bool):
		m.set_painted_portraits(on)
		m.save_visual_settings()
		if m.sfx != null:
			m.sfx.play("ui_click", -9.0)
	)
	_wire_btn_audio(cb_pp, false, false, false)
	vis_bar2.add_child(cb_pp)
	vbox.add_child(vis_bar2)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 7)
	var fn_3d := func() -> void:
		m.toggle_diorama_3d()
		show_pause_menu_modal()
	var fn_atmo := func() -> void:
		if m.diorama_3d != null and m.diorama_3d.has_method("cycle_atmosphere_preset"):
			var np: String = str(m.diorama_3d.call("cycle_atmosphere_preset"))
			m._log("Atmosphere Quality: %s" % np)
		show_pause_menu_modal()
	var fn_dof := func() -> void:
		m.dof_enabled = not m.dof_enabled
		if m.vig_mat != null:
			m.vig_mat.set_shader_parameter("dof_strength", 0.55 if m.dof_enabled else 0.0)
		show_pause_menu_modal()
	var fn_clip := func() -> void:
		dismiss_modal_overlay()
		toggle_clip_mode()
	var fn_pan_toggle := func() -> void:
		m.intro_pan_enabled = not m.intro_pan_enabled
		show_pause_menu_modal()
	var fn_pan_replay := func() -> void:
		dismiss_modal_overlay()
		m.start_floor_intro_pan()
	var fn_sandbox := func() -> void:
		dismiss_modal_overlay()
		if m.is_sandbox_mode and m.sandbox != null:
			m.sandbox.reset_full_arena(false)
		else:
			m.start_sandbox_mode()
	var fn_map_maker := func() -> void:
		dismiss_modal_overlay()
		if m.is_map_maker_mode and m.map_maker != null:
			if not m.map_maker.is_editing:
				m.map_maker.toggle_playtest()
		else:
			m.start_map_maker_mode()
	var atmo_lbl: String = str(m.diorama_3d.atmosphere_preset) if (m.diorama_3d != null and "atmosphere_preset" in m.diorama_3d) else "CINEMATIC"
	var menu_items: Array = [
		{"lbl": "Resume Game (Esc)", "fn": func(): dismiss_modal_overlay()},
		{"lbl": "Switch Hero", "fn": show_hero_picker},
		{"lbl": "Start New Run", "fn": func(): dismiss_modal_overlay(); m.start_crucible_descent()},
		{"lbl": "Proving Grounds (Sandbox)" if not m.is_sandbox_mode else "Reset Sandbox Arena", "fn": fn_sandbox},
		{"lbl": "Map Studio (Curated Map Maker)" if not m.is_map_maker_mode else "Return to Map Editor", "fn": fn_map_maker},
		{"lbl": "Save Run", "fn": func(): m._save_current_run(false); dismiss_modal_overlay()},
		{"lbl": "Load Saved Run", "fn": func(): dismiss_modal_overlay(); m._load_saved_run()},
		{"lbl": "3D Diorama Mode (F8): %s" % ("ON" if m.diorama_3d_enabled else "OFF"), "fn": fn_3d},
		{"lbl": "Atmosphere: %s" % atmo_lbl, "fn": fn_atmo},
		{"lbl": "Tilt-Shift DoF: %s" % ("ON" if m.dof_enabled else "OFF"), "fn": fn_dof},
		{"lbl": "Clip Mode (F10): %s" % ("ON" if m.clip_mode else "OFF"), "fn": fn_clip},
		{"lbl": "Floor Intro Pan: %s" % ("ON" if m.intro_pan_enabled else "OFF"), "fn": fn_pan_toggle},
		{"lbl": "Survey Room (Floor Pan)", "fn": fn_pan_replay},
		{"lbl": "Combat Chronicle (T)", "fn": show_combat_log_modal},
		{"lbl": "Controls & Guide (H)", "fn": show_help_modal},
	]
	for item in menu_items:
		var b := Button.new()
		b.custom_minimum_size = Vector2(360, 32)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		var lbl_s: String = str(item["lbl"])
		b.text = lbl_s
		var is_resume: bool = lbl_s.begins_with("Resume")
		if is_resume:
			GothicFrame.style_forged_button(b, "ember", Color.WHITE, Color("#fef0c7"), Color("#ffffff"), 16, 5)
		var fn_ref: Callable = item["fn"]
		b.pressed.connect(func():
			fn_ref.call()
		)
		_wire_btn_audio(b, is_resume, false)
		grid.add_child(b)
	vbox.add_child(grid)
	m.modal_overlay.add_child(vbox)
	m.modal_overlay.move_to_front()
	m.modal_overlay.visible = true

func show_help_modal() -> void:
	_set_modal_overlay_bounds(450.0, -255.0, 255.0)
	TitleScreenUI.cleanup(m.modal_overlay)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	var head := Label.new()
	head.text = "❓ KINETIC CRUCIBLE — CONTROLS & KEYBINDS"
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_theme_color_override("font_color", Color("#fbbf24"))
	vbox.add_child(head)
	var txt := Label.new()
	txt.text = """• WASD / Arrows : 60 FPS Continuous Movement (Ramps, Ice Slide, Water Wading)
• Mouse Aim : 360° Aim Reticle & Live Kick Trajectory Preview
• Left-Click (LMB) : Tap Cleave / Parry-Deflect · Hold & Release (0.42–0.62s) Sweet-Spot Heavy!
• Right-Click (RMB) : Torvald: Hold Guard/Brace · Tap Timed Parry-Clash · Others: Cast bound Spell
• 1–8 / Click Hotbar : Torvald [1–3] Direct-Cast Physical Actives · Others assign/cast Spells
• E : Smart Interact & Universal Kick — Kick Boulders, Overturn/Kick Oil Casks & Braziers, Kick Enemies, Open Doors, Rotate Prisms, Rupture Pipes, Claim Shrines & Descend
• Space : Momentum Jump — Stand still to jump straight up; move with momentum to leap floor hazards, traps & 1-tile chasms!
  ↳ Honest physical jump: zero free i-frames, minimal air steering & anti-bunnyhop landing settle.
• Hold Shift : CRUCIBLE FOCUS (0.2× Bullet-Time Slow-Mo + Hitman Instinct + Spell Aim Preview!)
• Q / Middle-Click : Hitman Slag Coin Lure — distracts the nearest Unwary guard into traps!
• L : Lantern Stealth   ·   U : Level-Up Draft   ·   Wheel / Z : Zoom (Iso → OTS → 1st-Person)   ·   V : Toggle View   ·   Alt : Cursor   ·   T : Log"""
	vbox.add_child(txt)
	var cb := Button.new()
	cb.text = "Close (Esc)"
	cb.focus_mode = Control.FOCUS_NONE
	cb.pressed.connect(func():
		dismiss_modal_overlay()
	)
	_wire_btn_audio(cb, false, true)
	vbox.add_child(cb)
	m.modal_overlay.add_child(vbox)
	m.modal_overlay.move_to_front()
	m.modal_overlay.visible = true

# ------------------------------------------------------------------------------
# Crucible Establishing Pan — Cinematic Letterbox & Engraved Floor Title Card
# ------------------------------------------------------------------------------

func _build_intro_pan_overlay(aaa_theme: Theme) -> void:
	_intro_pan_root = Control.new()
	_intro_pan_root.theme = aaa_theme
	_intro_pan_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_intro_pan_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro_pan_root.visible = false

	# Top dark cinema letterbox bar + subtle 1px antique-gold trim
	var bar_top := ColorRect.new()
	bar_top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar_top.offset_top = 0
	bar_top.offset_bottom = 54
	bar_top.color = Color(0.014, 0.018, 0.032, 0.94)
	bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top_trim := ColorRect.new()
	top_trim.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	top_trim.offset_top = -1
	top_trim.offset_bottom = 0
	top_trim.color = Color(0.76, 0.56, 0.22, 0.58)
	top_trim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_top.add_child(top_trim)
	_intro_pan_root.add_child(bar_top)

	# Bottom dark cinema letterbox bar + antique-gold trim + Skip hint
	var bar_bot := ColorRect.new()
	bar_bot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar_bot.offset_top = -62
	bar_bot.offset_bottom = 0
	bar_bot.color = Color(0.014, 0.018, 0.032, 0.94)
	bar_bot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bot_trim := ColorRect.new()
	bot_trim.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bot_trim.offset_top = 0
	bot_trim.offset_bottom = 1
	bot_trim.color = Color(0.76, 0.56, 0.22, 0.58)
	bot_trim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bot.add_child(bot_trim)

	var skip_lbl := Label.new()
	skip_lbl.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	skip_lbl.offset_left = -280
	skip_lbl.offset_right = -24
	skip_lbl.offset_top = -12
	skip_lbl.offset_bottom = 12
	skip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	skip_lbl.text = "Press Any Key or Click to Skip ⏭"
	skip_lbl.add_theme_font_size_override("font_size", 11)
	skip_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
	skip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_bot.add_child(skip_lbl)
	_intro_pan_root.add_child(bar_bot)

	# Engraved gilded Floor Title Card resting cleanly above the bottom letterbox bar
	var card_vb := VBoxContainer.new()
	card_vb.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	card_vb.offset_top = -132
	card_vb.offset_bottom = -68
	card_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	card_vb.add_theme_constant_override("separation", 3)
	card_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_intro_title_lbl = Label.new()
	_intro_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro_title_lbl.add_theme_font_size_override("font_size", 23)
	_intro_title_lbl.add_theme_color_override("font_color", Color("#fef08a"))
	m._style_outlined_label(_intro_title_lbl, 5)
	_intro_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vb.add_child(_intro_title_lbl)

	_intro_sub_lbl = Label.new()
	_intro_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro_sub_lbl.add_theme_font_size_override("font_size", 13)
	_intro_sub_lbl.add_theme_color_override("font_color", Color("#e2e8f0"))
	m._style_outlined_label(_intro_sub_lbl, 3)
	_intro_sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vb.add_child(_intro_sub_lbl)

	_intro_pan_root.add_child(card_vb)
	m.hud.add_child(_intro_pan_root)

func show_intro_pan_overlay(title_txt: String, sub_txt: String) -> void:
	for ctrl in m.hud_chrome_nodes:
		if ctrl != null and is_instance_valid(ctrl):
			ctrl.visible = false
	if m.inspect_panel != null and is_instance_valid(m.inspect_panel):
		m.inspect_panel.visible = false
	if m.combo_banner != null and is_instance_valid(m.combo_banner):
		m.combo_banner.visible = false
	if _intro_pan_root == null or not is_instance_valid(_intro_pan_root):
		return
	if _intro_title_lbl != null:
		_intro_title_lbl.text = title_txt
		_intro_title_lbl.add_theme_color_override("font_color", Color("#fef08a"))
	if _intro_sub_lbl != null:
		_intro_sub_lbl.text = sub_txt
		_intro_sub_lbl.visible = (sub_txt != "")
	if _intro_pan_tween != null and _intro_pan_tween.is_valid():
		_intro_pan_tween.kill()
	_intro_pan_root.visible = true
	if m.is_inside_tree():
		_intro_pan_root.modulate.a = 0.0
		_intro_pan_tween = m.create_tween()
		_intro_pan_tween.tween_property(_intro_pan_root, "modulate:a", 1.0, 0.30).set_ease(Tween.EASE_OUT)
	else:
		_intro_pan_root.modulate.a = 1.0

func set_intro_pan_callout(title_txt: String, sub_txt: String, is_boss_spotlight: bool = false) -> void:
	if _intro_title_lbl != null and is_instance_valid(_intro_title_lbl):
		_intro_title_lbl.text = title_txt
		_intro_title_lbl.add_theme_color_override("font_color", Color("#fda4af") if is_boss_spotlight else Color("#fef08a"))
	if _intro_sub_lbl != null and is_instance_valid(_intro_sub_lbl):
		_intro_sub_lbl.text = sub_txt
		_intro_sub_lbl.visible = (sub_txt != "")
		_intro_sub_lbl.add_theme_color_override("font_color", Color("#fde047") if is_boss_spotlight else Color("#e2e8f0"))

func hide_intro_pan_overlay(instant: bool = false) -> void:
	for ctrl in m.hud_chrome_nodes:
		if ctrl != null and is_instance_valid(ctrl):
			ctrl.visible = not m.clip_mode
	if _intro_pan_root == null or not is_instance_valid(_intro_pan_root):
		return
	if _intro_pan_tween != null and _intro_pan_tween.is_valid():
		_intro_pan_tween.kill()
	if instant or not m.is_inside_tree():
		_intro_pan_root.visible = false
		_intro_pan_root.modulate.a = 1.0
	else:
		_intro_pan_tween = m.create_tween()
		_intro_pan_tween.tween_property(_intro_pan_root, "modulate:a", 0.0, 0.24).set_ease(Tween.EASE_IN)
		_intro_pan_tween.tween_callback(func():
			if not m.intro_pan_active and is_instance_valid(_intro_pan_root):
				_intro_pan_root.visible = false
		)
