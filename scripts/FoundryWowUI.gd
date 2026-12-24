extends Control
class_name FoundryWowUI

## Diegetic floating bark pills (#20) and Saboteur's Workbench blueprint overlay (#3)
## for the Foundry "Wow-Factor" system. Mounted on Main.hud ($HUD CanvasLayer).
## Full-rect, mouse-ignored during normal play, auto-hidden in clip_mode unless allowed.

const GothicFrame = preload("res://scripts/GothicFrameOverlay.gd")

const BLUEPRINT_PATH: String = "res://art/pbr3d/saboteur_blueprint.png"
const BOSS_BANNER_EMBLEM_PATH: String = "res://art/ui/boss_banner_emblem.png"
const TILE_SIZE: float = 48.0
const TILE_3D: float = 2.0
const SCALE_2D_TO_3D: float = TILE_3D / TILE_SIZE

const MAX_BARKS: int = 4
const BARK_HEAD_OFFSET_3D: float = 2.15
const BARK_OVERSEER_HEAD_OFFSET_3D: float = 2.65
const BARK_BOSS_HEAD_OFFSET_3D: float = 3.55
const BARK_MAX_PILL_W: float = 300.0
const BARK_PAD_X: int = 10
const BARK_PAD_Y: int = 5
const BARK_POINTER_H: float = 6.0
const BARK_POINTER_HALF_W: float = 5.0
const BARK_POP_IN_SEC: float = 0.12
const BARK_FADE_OUT_SEC: float = 0.35
const BARK_PANIC_JITTER_SEC: float = 0.25
const BARK_BG_COLOR: Color = Color(0.07, 0.06, 0.07, 0.88)
const BARK_MARGIN_X: float = 16.0
const BARK_MARGIN_TOP: float = 64.0
const BARK_MARGIN_BOTTOM: float = 96.0
const BARK_STACK_GAP_Y: float = 6.0
const BARK_STACK_PAD_X: float = 8.0
const BARK_SMOOTH_RATE: float = 22.0
const BARK_FONT_SIZE: int = 13
const BARK_KICKER_FONT_SIZE: int = 9

const BLUEPRINT_POP_IN_SEC: float = 0.16
const BLUEPRINT_FADE_OUT_SEC: float = 0.30
const BLUEPRINT_TARGET_PX: float = 420.0
const BLUEPRINT_MIN_PX: float = 240.0
const BLUEPRINT_BARK_PAD_PX: float = 10.0

const BOSS_BANNER_FADE_IN_SEC: float = 0.28
const BOSS_BANNER_FADE_OUT_SEC: float = 0.42
const BOSS_BANNER_SLIDE_PX: float = 12.0
const BOSS_BANNER_BAND_Y_FRAC: float = 0.288
const BOSS_BANNER_MIN_W: float = 520.0
const BOSS_BANNER_MAX_W: float = 720.0
const BOSS_BANNER_BARK_PAD_PX: float = 10.0
const BOSS_BANNER_ACTIVE_ALPHA: float = 0.08
const BOSS_BANNER_TITLE_FONT_SIZE: int = 25
const BOSS_BANNER_SUBTITLE_FONT_SIZE: int = 12
const BOSS_BANNER_RULE_COLOR: Color = Color("#c89b52")
const BOSS_BANNER_TITLE_COLOR: Color = Color("#f4e2c1")
const BOSS_BANNER_SUBTITLE_COLOR: Color = Color("#d4a662")

const WHISPER_DURATION_SEC: float = 4.8
const WHISPER_FADE_IN_SEC: float = 0.65
const WHISPER_FADE_OUT_SEC: float = 1.25
const WHISPER_BOTTOM_CLEAR_PX: float = 148.0
const WHISPER_MAX_W: float = 680.0
const WHISPER_FONT_SIZE: int = 15
const WHISPER_TEXT_COLOR: Color = Color(0.86, 0.80, 0.68, 0.94)

var allow_in_clip_mode: bool = false
var blueprint_backdrop: ColorRect = null

var _m: Node2D = null
var _built: bool = false
var _body_font: Font = null
var _italic_font: Font = null
var _bold_font: Font = null
var _bold_italic_font: Font = null
var _display_font: Font = null
var _banner_title_font: Font = null
var _banner_subtitle_font: Font = null

var _bark_layer: Control = null
var _bark_slots: Array[_BarkSlot] = []
var _next_seq_id: int = 1
var _next_anon_id: int = 1

var _boss_banner_root: Control = null
var _boss_banner_bg: Control = null
var _boss_banner_emblem: TextureRect = null
var _boss_banner_content: VBoxContainer = null
static var _boss_banner_emblem_tex: Texture2D = null
static var _boss_banner_emblem_checked: bool = false
var _boss_banner_title_lbl: Label = null
var _boss_banner_subtitle_lbl: Label = null
var _boss_banner_open: bool = false
var _boss_banner_elapsed: float = 0.0
var _boss_banner_duration: float = 0.0
var _boss_banner_base_pos: Vector2 = Vector2.ZERO
var _boss_banner_rule_reveal: float = 1.0
var _last_banner_safe_top: float = -1.0

var _blueprint_center: CenterContainer = null
var _blueprint_card: PanelContainer = null
var _blueprint_tex_rect: TextureRect = null
var _blueprint_missing_lbl: Label = null
var _blueprint_title_lbl: Label = null
var _blueprint_legend_rtl: RichTextLabel = null
var _blueprint_hint_lbl: Label = null
var _blueprint_tex: Texture2D = null
var _blueprint_tex_attempted: bool = false
var _blueprint_open: bool = false
var _blueprint_elapsed: float = 0.0
var _blueprint_duration: float = 0.0
var _opening_key_e_event: InputEvent = null
var _last_vp_size: Vector2 = Vector2.ZERO

var _whisper_root: Control = null
var _whisper_panel: Panel = null
var _whisper_lbl: Label = null
var _whisper_open: bool = false
var _whisper_elapsed: float = 0.0
var _whisper_duration: float = WHISPER_DURATION_SEC


class _BarkSlot extends RefCounted:
	var active: bool = false
	var speaker_id: String = ""
	var tone: String = "guard"
	var elapsed: float = 0.0
	var duration: float = 2.2
	var is_replace: bool = false
	var prev_alpha: float = 1.0
	var seq_id: int = 0
	var world_pos_2d: Vector2 = Vector2.ZERO
	var world_pos_3d: Vector3 = Vector3.ZERO
	var ent_ref: Dictionary = {}
	var is_overseer: bool = false
	var head_height_3d: float = 2.15
	var has_screen_pos: bool = false
	var smooth_pos: Vector2 = Vector2.ZERO
	var fallback_size: Vector2 = Vector2(96.0, 28.0)
	var border_col: Color = Color("#94a3b8")
	var pointer_x: float = 48.0
	var show_pointer: bool = true

	var root: Control = null
	var pill_panel: PanelContainer = null
	var style: StyleBoxFlat = null
	var kicker_lbl: Label = null
	var body_rtl: RichTextLabel = null
	var pointer_ctrl: Control = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	name = "FoundryWowUI"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = 25
	z_index = 0
	_ensure_built()
	_sync_clip_visibility()


func setup(host: Node2D) -> void:
	_m = host if (is_instance_valid(host) and host is Node2D) else null
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_priority = 25
	_refresh_fonts()
	_ensure_built()
	_apply_fonts_to_nodes()
	_sync_boss_banner_layout()
	_sync_blueprint_layout()
	_sync_whisper_layout()
	_sync_clip_visibility()


func reset_floor() -> void:
	_opening_key_e_event = null
	hush_all_barks()
	hide_boss_banner()
	hide_overlook_whisper()
	close_blueprint()


func hush_all_barks() -> void:
	for slot: _BarkSlot in _bark_slots:
		_clear_bark_slot(slot)


func show_bark(
	speaker_id: String,
	text: String,
	world_pos_2d: Vector2,
	world_pos_3d: Vector3,
	tone: String = "guard",
	duration: float = 2.2,
	ent_ref: Dictionary = {}
) -> void:
	var clean_text: String = text.strip_edges()
	if clean_text.is_empty() or duration <= 0.0:
		return
	_ensure_built()

	var resolved_id: String = speaker_id
	if resolved_id.is_empty():
		resolved_id = "__anon_%d" % _next_anon_id
		_next_anon_id += 1

	var target_slot: _BarkSlot = null
	var replacing: bool = false
	for slot: _BarkSlot in _bark_slots:
		if slot.active and slot.speaker_id == resolved_id:
			target_slot = slot
			replacing = true
			break

	if target_slot == null:
		for slot: _BarkSlot in _bark_slots:
			if not slot.active:
				target_slot = slot
				break

	if target_slot == null:
		target_slot = _pick_eviction_slot()

	if target_slot == null:
		return

	var prev_alpha: float = 1.0
	if replacing and is_instance_valid(target_slot.root):
		prev_alpha = target_slot.root.modulate.a

	var norm_tone: String = tone.to_lower().strip_edges()
	if norm_tone == "overseer":
		norm_tone = "kael"
	if norm_tone not in ["kael", "guard", "hero", "panic", "curious", "thrall"]:
		norm_tone = "guard"

	target_slot.active = true
	target_slot.speaker_id = resolved_id
	target_slot.tone = norm_tone
	target_slot.elapsed = 0.0
	target_slot.duration = duration
	target_slot.is_replace = replacing
	target_slot.prev_alpha = prev_alpha
	target_slot.seq_id = _next_seq_id
	_next_seq_id += 1
	target_slot.world_pos_2d = world_pos_2d
	target_slot.world_pos_3d = world_pos_3d
	target_slot.ent_ref = ent_ref if not ent_ref.is_empty() else {}
	target_slot.is_overseer = (norm_tone == "kael") or bool(ent_ref.get("is_overseer", false))
	var sz_t: int = int(ent_ref.get("size_tiles", 1))
	if sz_t >= 2:
		target_slot.head_height_3d = BARK_BOSS_HEAD_OFFSET_3D
	elif target_slot.is_overseer:
		target_slot.head_height_3d = BARK_OVERSEER_HEAD_OFFSET_3D
	else:
		target_slot.head_height_3d = BARK_HEAD_OFFSET_3D
	if not replacing:
		target_slot.has_screen_pos = false

	var cam3d: Camera3D = _get_active_cam3d()
	_snapshot_entity_position(target_slot, cam3d, true)
	_configure_bark_slot_visuals(target_slot, clean_text)

	var hidden_for_clip: bool = _is_hidden_for_clip()
	visible = not hidden_for_clip
	if not hidden_for_clip:
		_update_barks(0.0)


func open_blueprint(duration: float = 2.5) -> void:
	_ensure_built()
	if duration <= 0.0:
		close_blueprint()
		return
	_ensure_blueprint_texture()
	_blueprint_open = true
	_blueprint_elapsed = 0.0
	_blueprint_duration = duration
	_sync_blueprint_layout()
	if is_instance_valid(blueprint_backdrop) and blueprint_backdrop is ColorRect:
		blueprint_backdrop.visible = true
	_sync_clip_visibility()
	_update_blueprint_visuals()
	if not _is_hidden_for_clip():
		_update_barks(0.0)


func close_blueprint() -> void:
	_blueprint_open = false
	_blueprint_elapsed = 0.0
	_blueprint_duration = 0.0
	if is_instance_valid(blueprint_backdrop) and blueprint_backdrop is ColorRect:
		blueprint_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		blueprint_backdrop.visible = false
		blueprint_backdrop.modulate = Color.WHITE
	if is_instance_valid(_blueprint_card) and _blueprint_card is PanelContainer:
		_blueprint_card.scale = Vector2.ONE


func is_blueprint_open() -> bool:
	return _blueprint_open


func show_boss_banner(title: String, subtitle: String = "", duration: float = 2.0) -> void:
	var clean_title: String = title.strip_edges()
	if clean_title.is_empty() or duration <= 0.0:
		hide_boss_banner()
		return
	_ensure_built()
	var clean_sub: String = subtitle.strip_edges()
	_boss_banner_open = true
	_boss_banner_elapsed = 0.0
	_boss_banner_duration = duration
	_boss_banner_rule_reveal = 0.72

	if is_instance_valid(_boss_banner_title_lbl) and _boss_banner_title_lbl is Label:
		_boss_banner_title_lbl.text = clean_title.to_upper()
	if is_instance_valid(_boss_banner_subtitle_lbl) and _boss_banner_subtitle_lbl is Label:
		_boss_banner_subtitle_lbl.text = clean_sub
		_boss_banner_subtitle_lbl.visible = not clean_sub.is_empty()

	_sync_boss_banner_layout()
	_sync_clip_visibility()
	if is_instance_valid(_boss_banner_root) and _boss_banner_root is Control:
		_boss_banner_root.visible = true
	_update_boss_banner_visuals()
	if not _is_hidden_for_clip():
		_update_barks(0.0)


func hide_boss_banner() -> void:
	_boss_banner_open = false
	_boss_banner_elapsed = 0.0
	_boss_banner_duration = 0.0
	_boss_banner_rule_reveal = 1.0
	if is_instance_valid(_boss_banner_root) and _boss_banner_root is Control:
		_boss_banner_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_boss_banner_root.visible = false
		_boss_banner_root.modulate = Color.WHITE


func is_boss_banner_open() -> bool:
	return _boss_banner_open


func is_boss_banner_active() -> bool:
	if not _boss_banner_open or not visible or _is_hidden_for_clip():
		return false
	if not (is_instance_valid(_boss_banner_root) and _boss_banner_root is Control):
		return false
	return _boss_banner_root.visible and _boss_banner_root.modulate.a > BOSS_BANNER_ACTIVE_ALPHA


func get_boss_banner_rect(pad_px: float = 0.0) -> Rect2:
	if not _boss_banner_open:
		return Rect2()
	if not (is_instance_valid(_boss_banner_root) and _boss_banner_root is Control):
		return Rect2()
	if not _boss_banner_root.visible:
		return Rect2()
	var sz: Vector2 = _boss_banner_root.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return Rect2()
	var pos: Vector2 = _boss_banner_root.position
	if is_inside_tree():
		var gr: Rect2 = _boss_banner_root.get_global_rect()
		if gr.size.x > 1.0 and gr.size.y > 1.0:
			pos = gr.position
			sz = gr.size
	var grow_px: float = maxf(0.0, pad_px)
	return Rect2(pos, sz).grow(grow_px) if grow_px > 0.0 else Rect2(pos, sz)


func show_overlook_whisper(text: String) -> void:
	var clean_text: String = text.strip_edges()
	if clean_text.is_empty():
		hide_overlook_whisper()
		return
	_ensure_built()
	_whisper_open = true
	_whisper_elapsed = 0.0
	_whisper_duration = WHISPER_DURATION_SEC
	if is_instance_valid(_whisper_lbl) and _whisper_lbl is Label:
		_whisper_lbl.add_theme_color_override("font_color", WHISPER_TEXT_COLOR)
		_whisper_lbl.text = clean_text
	_sync_whisper_layout()
	_sync_clip_visibility()
	if is_instance_valid(_whisper_root) and _whisper_root is Control:
		_whisper_root.visible = true
	_notify_subtitle_whisper_mediation()
	_update_whisper_visuals()


func show_tether_whisper(text: String, duration: float = 4.8) -> void:
	if is_instance_valid(_m) and bool(_m.get("has_crown")):
		hide_overlook_whisper()
		return
	var clean_text: String = text.strip_edges()
	if clean_text.is_empty():
		hide_overlook_whisper()
		return
	_ensure_built()
	_whisper_open = true
	_whisper_elapsed = 0.0
	_whisper_duration = maxf(2.4, duration)
	if is_instance_valid(_whisper_lbl) and _whisper_lbl is Label:
		_whisper_lbl.add_theme_color_override("font_color", Color(0.84, 0.78, 1.0, 0.96))
		if clean_text.begins_with("ARCHMAGE GIDEON:") or clean_text.begins_with("TORVALD:") or clean_text.begins_with("OVERSEER KAEL:") or clean_text.begins_with("FREED SMITHS:"):
			_whisper_lbl.text = clean_text
		else:
			_whisper_lbl.text = "ARCHMAGE GIDEON:  \"%s\"" % clean_text
	_sync_whisper_layout()
	_sync_clip_visibility()
	if is_instance_valid(_whisper_root) and _whisper_root is Control:
		_whisper_root.visible = true
	_notify_subtitle_whisper_mediation()
	_update_whisper_visuals()


func hide_overlook_whisper() -> void:
	_whisper_open = false
	_whisper_elapsed = 0.0
	if is_instance_valid(_whisper_root) and _whisper_root is Control:
		_whisper_root.visible = false
		_whisper_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_notify_subtitle_whisper_mediation()


func is_overlook_whisper_open() -> bool:
	return _whisper_open


func get_active_bark_count() -> int:
	var count: int = 0
	for slot: _BarkSlot in _bark_slots:
		if slot.active:
			count += 1
	return count


func _process(delta: float) -> void:
	_opening_key_e_event = null
	var dt: float = maxf(0.0, delta)
	var anim_dt: float = clampf(dt, 0.0, 0.1)

	# Always tick & expire timers even while hidden in clip_mode so state never stalls.
	if _blueprint_open:
		_blueprint_elapsed += dt
		if _blueprint_elapsed >= _blueprint_duration:
			close_blueprint()

	if _boss_banner_open:
		_boss_banner_elapsed += dt
		if _boss_banner_elapsed >= _boss_banner_duration:
			hide_boss_banner()

	if _whisper_open:
		_whisper_elapsed += dt
		if _whisper_elapsed >= _whisper_duration:
			hide_overlook_whisper()

	var any_bark: bool = false
	for slot: _BarkSlot in _bark_slots:
		if not slot.active:
			continue
		slot.elapsed += dt
		if slot.elapsed >= slot.duration:
			_clear_bark_slot(slot)
		else:
			any_bark = true

	var hidden_for_clip: bool = _sync_clip_visibility()
	if hidden_for_clip:
		return

	if _blueprint_open or _boss_banner_open or _whisper_open:
		var vp_sz: Vector2 = _get_viewport_size()
		var vp_changed: bool = (vp_sz != _last_vp_size)
		if vp_changed:
			_last_vp_size = vp_sz
			if _blueprint_open:
				_sync_blueprint_layout()
			if _whisper_open:
				_sync_whisper_layout()
		if _boss_banner_open:
			var cur_safe_top: float = _get_safe_top_margin()
			if vp_changed or absf(cur_safe_top - _last_banner_safe_top) > 0.5:
				_sync_boss_banner_layout()
		if _blueprint_open:
			_update_blueprint_visuals()
		if _boss_banner_open:
			_update_boss_banner_visuals()
		if _whisper_open:
			_update_whisper_visuals()

	if any_bark:
		_update_barks(anim_dt)


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo:
			if not _blueprint_open:
				# Track the exact KEY_E event that may open the blueprint in Main._input
				# so _unhandled_input does not immediately dismiss it on the same frame.
				if key_ev.keycode == KEY_E:
					_opening_key_e_event = event
				return
			if _is_parent_modal_visible():
				return
			if key_ev.keycode == KEY_E or key_ev.keycode == KEY_ESCAPE:
				close_blueprint()
				_consume_input_event()


func _unhandled_input(event: InputEvent) -> void:
	if not _blueprint_open:
		return
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if not key_ev.pressed or key_ev.echo:
			return
		if key_ev.keycode == KEY_E and _opening_key_e_event != null and event == _opening_key_e_event:
			_opening_key_e_event = null
			return
		if key_ev.keycode == KEY_E or key_ev.keycode == KEY_ESCAPE:
			close_blueprint()
			_consume_input_event()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			close_blueprint()
			_consume_input_event()


func _on_blueprint_backdrop_gui_input(event: InputEvent) -> void:
	if not _blueprint_open:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and (mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT):
			close_blueprint()
			if is_instance_valid(blueprint_backdrop) and blueprint_backdrop is Control:
				blueprint_backdrop.accept_event()
			_consume_input_event()


func _consume_input_event() -> void:
	var vp: Viewport = get_viewport()
	if is_instance_valid(vp) and vp is Viewport:
		vp.set_input_as_handled()


func _is_parent_modal_visible() -> bool:
	if not (is_instance_valid(_m) and _m is Node):
		return false
	var raw_modal: Variant = _m.get("modal_overlay")
	if is_instance_valid(raw_modal) and raw_modal is CanvasItem:
		return (raw_modal as CanvasItem).visible
	return false


func _is_hidden_for_clip() -> bool:
	if allow_in_clip_mode:
		return false
	if is_instance_valid(_m) and _m is Node:
		return bool(_m.get("clip_mode"))
	return false


func _sync_clip_visibility() -> bool:
	var hidden_for_clip: bool = _is_hidden_for_clip()
	visible = not hidden_for_clip
	if is_instance_valid(blueprint_backdrop) and blueprint_backdrop is ColorRect:
		var should_block: bool = _blueprint_open and not hidden_for_clip
		blueprint_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP if should_block else Control.MOUSE_FILTER_IGNORE
	return hidden_for_clip


# ------------------------------------------------------------------------------
# Construction & Native Dark-Fantasy Styling
# ------------------------------------------------------------------------------

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	_refresh_fonts()

	_bark_layer = Control.new()
	_bark_layer.name = "BarkLayer"
	_bark_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bark_layer)
	_bark_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_bark_slots.clear()
	for i: int in range(MAX_BARKS):
		var slot: _BarkSlot = _create_bark_slot(i)
		_bark_slots.append(slot)

	_build_boss_banner()
	_build_overlook_whisper()
	_build_blueprint_overlay()
	_apply_fonts_to_nodes()


func _refresh_fonts() -> void:
	var body: Font = null
	var disp: Font = null
	if is_instance_valid(_m) and _m is Node:
		var raw_body: Variant = _m.get("fantasy_font")
		if raw_body is Font:
			body = raw_body as Font
		var raw_disp: Variant = _m.get("fantasy_display_font")
		if raw_disp is Font:
			disp = raw_disp as Font

	if body == null:
		body = ThemeDB.fallback_font
	if disp == null:
		disp = body

	if body != _body_font:
		_body_font = body
		if _body_font != null:
			# In Godot 4's TextServerAdvanced, columns[0].y maps to FreeType FT_Matrix.xy (horizontal shear
			# in Y-up glyph space), so +0.28 produces a crisp ~15.6 deg right-leaning italic slant.
			var italic_xf := Transform2D(Vector2(1.0, 0.28), Vector2(0.0, 1.0), Vector2.ZERO)
			var iv := FontVariation.new()
			iv.base_font = _body_font
			iv.variation_transform = italic_xf
			_italic_font = iv

			var bv := FontVariation.new()
			bv.base_font = _body_font
			bv.variation_embolden = 0.30
			_bold_font = bv

			var biv := FontVariation.new()
			biv.base_font = _body_font
			biv.variation_transform = italic_xf
			biv.variation_embolden = 0.24
			_bold_italic_font = biv

			var bsv := FontVariation.new()
			bsv.base_font = _body_font
			bsv.variation_transform = italic_xf
			bsv.spacing_glyph = 2
			bsv.spacing_space = 2
			_banner_subtitle_font = bsv
		else:
			_italic_font = null
			_bold_font = null
			_bold_italic_font = null
			_banner_subtitle_font = null
	if disp != _display_font or _banner_title_font == null:
		_display_font = disp
		if _display_font != null:
			var btv := FontVariation.new()
			btv.base_font = _display_font
			btv.spacing_glyph = 5
			btv.spacing_space = 4
			_banner_title_font = btv
		else:
			_banner_title_font = null


func _create_bark_slot(idx: int) -> _BarkSlot:
	var slot := _BarkSlot.new()

	var root := Control.new()
	root.name = "BarkPill_%d" % idx
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.visible = false
	_bark_layer.add_child(root)

	var sb := StyleBoxFlat.new()
	sb.bg_color = BARK_BG_COLOR
	sb.border_color = Color("#94a3b8")
	sb.border_width_left = 3
	sb.border_width_right = 2
	sb.border_width_top = 1
	sb.border_width_bottom = 2
	sb.border_blend = true
	sb.corner_radius_top_left = 5
	sb.corner_radius_top_right = 5
	sb.corner_radius_bottom_left = 5
	sb.corner_radius_bottom_right = 5
	sb.content_margin_left = BARK_PAD_X
	sb.content_margin_right = BARK_PAD_X
	sb.content_margin_top = BARK_PAD_Y
	sb.content_margin_bottom = BARK_PAD_Y
	sb.shadow_color = Color(0.0, 0.0, 0.01, 0.72)
	sb.shadow_size = 7
	sb.shadow_offset = Vector2(0, 3)
	sb.anti_aliasing = true
	sb.anti_aliasing_size = 0.75

	var pill := PanelContainer.new()
	pill.name = "PillPanel"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", sb)
	root.add_child(pill)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 0)
	pill.add_child(vb)

	var kicker := Label.new()
	kicker.name = "KickerLabel"
	kicker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kicker.visible = false
	kicker.add_theme_font_size_override("font_size", BARK_KICKER_FONT_SIZE)
	kicker.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	kicker.add_theme_constant_override("shadow_offset_x", 1)
	kicker.add_theme_constant_override("shadow_offset_y", 1)
	vb.add_child(kicker)

	var rtl := RichTextLabel.new()
	rtl.name = "BodyText"
	rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rtl.bbcode_enabled = true
	rtl.fit_content = true
	rtl.scroll_active = false
	rtl.selection_enabled = false
	rtl.shortcut_keys_enabled = false
	rtl.context_menu_enabled = false
	rtl.autowrap_mode = TextServer.AUTOWRAP_OFF
	rtl.add_theme_font_size_override("normal_font_size", BARK_FONT_SIZE)
	rtl.add_theme_font_size_override("italics_font_size", BARK_FONT_SIZE)
	rtl.add_theme_font_size_override("bold_font_size", BARK_FONT_SIZE)
	rtl.add_theme_font_size_override("bold_italics_font_size", BARK_FONT_SIZE)
	rtl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.88))
	rtl.add_theme_constant_override("shadow_offset_x", 1)
	rtl.add_theme_constant_override("shadow_offset_y", 1)
	rtl.add_theme_constant_override("shadow_outline_size", 1)
	vb.add_child(rtl)

	var ptr := Control.new()
	ptr.name = "Pointer"
	ptr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ptr.custom_minimum_size = Vector2(BARK_POINTER_HALF_W * 2.0 + 4.0, BARK_POINTER_H + 4.0)
	ptr.draw.connect(_draw_bark_pointer.bind(slot))
	root.add_child(ptr)

	slot.root = root
	slot.pill_panel = pill
	slot.style = sb
	slot.kicker_lbl = kicker
	slot.body_rtl = rtl
	slot.pointer_ctrl = ptr
	return slot


func _draw_bark_pointer(slot: _BarkSlot) -> void:
	if not slot.show_pointer or not (is_instance_valid(slot.pointer_ctrl) and slot.pointer_ctrl is Control):
		return
	var ctrl: Control = slot.pointer_ctrl
	var cx: float = ctrl.size.x * 0.5
	var hw: float = BARK_POINTER_HALF_W
	var ph: float = BARK_POINTER_H
	var sh_pts := PackedVector2Array([
		Vector2(cx - hw - 1.0, 1.5),
		Vector2(cx + hw + 1.0, 1.5),
		Vector2(cx, ph + 2.5),
	])
	ctrl.draw_colored_polygon(sh_pts, Color(0.0, 0.0, 0.01, 0.50))

	var fill_pts := PackedVector2Array([
		Vector2(cx - hw, -0.5),
		Vector2(cx + hw, -0.5),
		Vector2(cx, ph),
	])
	ctrl.draw_colored_polygon(fill_pts, BARK_BG_COLOR)

	var rim_pts := PackedVector2Array([
		Vector2(cx - hw, 0.0),
		Vector2(cx, ph + 0.3),
		Vector2(cx + hw, 0.0),
	])
	ctrl.draw_polyline(rim_pts, slot.border_col, 1.6, true)


func _build_blueprint_overlay() -> void:
	blueprint_backdrop = ColorRect.new()
	blueprint_backdrop.name = "BlueprintBackdrop"
	blueprint_backdrop.color = Color(0.02, 0.016, 0.018, 0.48)
	blueprint_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blueprint_backdrop.visible = false
	blueprint_backdrop.gui_input.connect(_on_blueprint_backdrop_gui_input)
	add_child(blueprint_backdrop)
	blueprint_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_blueprint_center = CenterContainer.new()
	_blueprint_center.name = "BlueprintCenter"
	_blueprint_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	blueprint_backdrop.add_child(_blueprint_center)
	_blueprint_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blueprint_center.offset_top = 8.0
	_blueprint_center.offset_bottom = -28.0

	# Outer forged dark-iron & burnished brass frame matching UIController.make_card_style.
	var card_sb := StyleBoxFlat.new()
	card_sb.bg_color = Color(0.068, 0.055, 0.044, 0.96)
	card_sb.border_color = Color("#c89336")
	card_sb.border_width_left = 2
	card_sb.border_width_right = 2
	card_sb.border_width_top = 2
	card_sb.border_width_bottom = 3
	card_sb.border_blend = true
	card_sb.corner_radius_top_left = 5
	card_sb.corner_radius_top_right = 5
	card_sb.corner_radius_bottom_left = 5
	card_sb.corner_radius_bottom_right = 5
	card_sb.content_margin_left = 18
	card_sb.content_margin_right = 18
	card_sb.content_margin_top = 24
	card_sb.content_margin_bottom = 22
	card_sb.shadow_color = Color(0.0, 0.0, 0.01, 0.84)
	card_sb.shadow_size = 18
	card_sb.shadow_offset = Vector2(0, 8)

	_blueprint_card = PanelContainer.new()
	_blueprint_card.name = "BlueprintCard"
	_blueprint_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blueprint_card.clip_contents = false
	_blueprint_card.add_theme_stylebox_override("panel", card_sb)
	_blueprint_card.resized.connect(_update_blueprint_pivot)
	_blueprint_center.add_child(_blueprint_card)

	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 4)
	pad.add_theme_constant_override("margin_right", 4)
	pad.add_theme_constant_override("margin_top", 4)
	pad.add_theme_constant_override("margin_bottom", 4)
	_blueprint_card.add_child(pad)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 6)
	pad.add_child(vb)

	_blueprint_title_lbl = Label.new()
	_blueprint_title_lbl.name = "BlueprintTitle"
	_blueprint_title_lbl.text = "SABOTEUR'S SURVEY — CRUCIBLE WORKS"
	_blueprint_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_blueprint_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blueprint_title_lbl.add_theme_font_size_override("font_size", 14)
	_blueprint_title_lbl.add_theme_color_override("font_color", Color("#f7df9e"))
	_blueprint_title_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.9))
	_blueprint_title_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_blueprint_title_lbl.add_theme_constant_override("shadow_offset_y", 1)
	vb.add_child(_blueprint_title_lbl)

	var top_rule := ColorRect.new()
	top_rule.custom_minimum_size = Vector2(0.0, 1.0)
	top_rule.color = Color(0.78, 0.58, 0.22, 0.48)
	top_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(top_rule)

	# Recessed drafting-mat bezel framing the aged-parchment blueprint sheet.
	var mat_sb := StyleBoxFlat.new()
	mat_sb.bg_color = Color(0.14, 0.11, 0.08, 0.98)
	mat_sb.border_color = Color("#8f6b32")
	mat_sb.border_width_left = 1
	mat_sb.border_width_right = 1
	mat_sb.border_width_top = 1
	mat_sb.border_width_bottom = 1
	mat_sb.corner_radius_top_left = 2
	mat_sb.corner_radius_top_right = 2
	mat_sb.corner_radius_bottom_left = 2
	mat_sb.corner_radius_bottom_right = 2
	mat_sb.content_margin_left = 4
	mat_sb.content_margin_right = 4
	mat_sb.content_margin_top = 4
	mat_sb.content_margin_bottom = 4

	var mat_panel := PanelContainer.new()
	mat_panel.name = "BlueprintMat"
	mat_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mat_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat_panel.add_theme_stylebox_override("panel", mat_sb)
	vb.add_child(mat_panel)

	_blueprint_tex_rect = TextureRect.new()
	_blueprint_tex_rect.name = "BlueprintTexture"
	_blueprint_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_blueprint_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	# Override project default NEAREST filter so fine blueprint ink lines stay crisp at 420x420.
	_blueprint_tex_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_blueprint_tex_rect.custom_minimum_size = Vector2(BLUEPRINT_TARGET_PX, BLUEPRINT_TARGET_PX)
	_blueprint_tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat_panel.add_child(_blueprint_tex_rect)

	_blueprint_missing_lbl = Label.new()
	_blueprint_missing_lbl.text = "SURVEY PARCHMENT UNAVAILABLE"
	_blueprint_missing_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_blueprint_missing_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_blueprint_missing_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blueprint_missing_lbl.visible = false
	_blueprint_missing_lbl.add_theme_font_size_override("font_size", 12)
	_blueprint_missing_lbl.add_theme_color_override("font_color", Color("#c2b8a6"))
	mat_panel.add_child(_blueprint_missing_lbl)

	var bot_rule := ColorRect.new()
	bot_rule.custom_minimum_size = Vector2(0.0, 1.0)
	bot_rule.color = Color(0.78, 0.58, 0.22, 0.36)
	bot_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(bot_rule)

	_blueprint_legend_rtl = RichTextLabel.new()
	_blueprint_legend_rtl.name = "BlueprintLegend"
	_blueprint_legend_rtl.bbcode_enabled = true
	_blueprint_legend_rtl.fit_content = true
	_blueprint_legend_rtl.scroll_active = false
	_blueprint_legend_rtl.selection_enabled = false
	_blueprint_legend_rtl.shortcut_keys_enabled = false
	_blueprint_legend_rtl.context_menu_enabled = false
	_blueprint_legend_rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_blueprint_legend_rtl.custom_minimum_size = Vector2(BLUEPRINT_TARGET_PX + 8.0, 0.0)
	_blueprint_legend_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blueprint_legend_rtl.add_theme_font_size_override("normal_font_size", 11)
	_blueprint_legend_rtl.add_theme_font_size_override("bold_font_size", 11)
	_blueprint_legend_rtl.add_theme_color_override("default_color", Color("#e7dcc6"))
	_blueprint_legend_rtl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_blueprint_legend_rtl.add_theme_constant_override("shadow_offset_x", 1)
	_blueprint_legend_rtl.add_theme_constant_override("shadow_offset_y", 1)
	vb.add_child(_blueprint_legend_rtl)

	_blueprint_hint_lbl = Label.new()
	_blueprint_hint_lbl.name = "BlueprintHint"
	_blueprint_hint_lbl.text = "[E] / [ESC] / Click to close"
	_blueprint_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_blueprint_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blueprint_hint_lbl.add_theme_font_size_override("font_size", 10)
	_blueprint_hint_lbl.add_theme_color_override("font_color", Color("#a89f8e"))
	vb.add_child(_blueprint_hint_lbl)

	var filigree := GothicFrame.new()
	filigree.name = "BlueprintFiligree"
	filigree.mouse_filter = Control.MOUSE_FILTER_IGNORE
	filigree.setup_filigree(Color("#e2b454"), true, 16.0)
	_blueprint_card.add_child(filigree)

	_refresh_blueprint_legend_text()


func _build_boss_banner() -> void:
	_boss_banner_root = Control.new()
	_boss_banner_root.name = "BossBannerRoot"
	_boss_banner_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_banner_root.clip_contents = false
	_boss_banner_root.visible = false
	add_child(_boss_banner_root)

	_boss_banner_bg = Control.new()
	_boss_banner_bg.name = "BossBannerBackdrop"
	_boss_banner_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_banner_bg.clip_contents = false
	_boss_banner_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boss_banner_bg.draw.connect(_draw_boss_banner_bg)
	_boss_banner_bg.resized.connect(_boss_banner_bg.queue_redraw)
	_boss_banner_root.add_child(_boss_banner_bg)

	var emblem_tex: Texture2D = _get_boss_banner_emblem_tex()
	if emblem_tex != null:
		_boss_banner_emblem = TextureRect.new()
		_boss_banner_emblem.name = "BossBannerEmblem"
		_boss_banner_emblem.texture = emblem_tex
		_boss_banner_emblem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		_boss_banner_emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_boss_banner_emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_boss_banner_emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_boss_banner_emblem.modulate = Color(1.0, 0.96, 0.90, 0.95)
		_boss_banner_emblem.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_boss_banner_emblem.offset_top = -34.0
		_boss_banner_emblem.offset_bottom = 8.0
		_boss_banner_root.add_child(_boss_banner_emblem)

	_boss_banner_content = VBoxContainer.new()
	_boss_banner_content.name = "BossBannerContent"
	_boss_banner_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_banner_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_boss_banner_content.add_theme_constant_override("separation", 3)
	_boss_banner_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_boss_banner_root.add_child(_boss_banner_content)

	_boss_banner_title_lbl = Label.new()
	_boss_banner_title_lbl.name = "BossBannerTitle"
	_boss_banner_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_banner_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_banner_title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_boss_banner_title_lbl.add_theme_font_size_override("font_size", BOSS_BANNER_TITLE_FONT_SIZE)
	_boss_banner_title_lbl.add_theme_color_override("font_color", BOSS_BANNER_TITLE_COLOR)
	_boss_banner_title_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.94))
	_boss_banner_title_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.024, 0.014, 0.90))
	_boss_banner_title_lbl.add_theme_constant_override("outline_size", 3)
	_boss_banner_title_lbl.add_theme_constant_override("shadow_offset_x", 0)
	_boss_banner_title_lbl.add_theme_constant_override("shadow_offset_y", 2)
	_boss_banner_title_lbl.add_theme_constant_override("shadow_outline_size", 2)
	_boss_banner_content.add_child(_boss_banner_title_lbl)

	_boss_banner_subtitle_lbl = Label.new()
	_boss_banner_subtitle_lbl.name = "BossBannerSubtitle"
	_boss_banner_subtitle_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_banner_subtitle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_banner_subtitle_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_boss_banner_subtitle_lbl.add_theme_font_size_override("font_size", BOSS_BANNER_SUBTITLE_FONT_SIZE)
	_boss_banner_subtitle_lbl.add_theme_color_override("font_color", BOSS_BANNER_SUBTITLE_COLOR)
	_boss_banner_subtitle_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
	_boss_banner_subtitle_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.018, 0.012, 0.85))
	_boss_banner_subtitle_lbl.add_theme_constant_override("outline_size", 2)
	_boss_banner_subtitle_lbl.add_theme_constant_override("shadow_offset_x", 0)
	_boss_banner_subtitle_lbl.add_theme_constant_override("shadow_offset_y", 1)
	_boss_banner_content.add_child(_boss_banner_subtitle_lbl)


func _draw_boss_banner_bg() -> void:
	if not (is_instance_valid(_boss_banner_bg) and _boss_banner_bg is Control):
		return
	var ctrl: Control = _boss_banner_bg
	var sz: Vector2 = ctrl.size
	if sz.x < 48.0 or sz.y < 16.0:
		return

	var cx: float = sz.x * 0.5
	var hw: float = sz.x * 0.5
	var h: float = sz.y
	var pad_v: float = 4.0

	# Soft feathered dark translucent horizontal gradient band (deep obsidian center, zero-alpha wings).
	var xs: Array[float] = [
		0.0,
		cx - hw * 0.78,
		cx - hw * 0.44,
		cx,
		cx + hw * 0.44,
		cx + hw * 0.78,
		sz.x,
	]
	var alphas: Array[float] = [0.0, 0.28, 0.74, 0.82, 0.74, 0.28, 0.0]
	var bg_rgb := Color(0.032, 0.024, 0.022, 1.0)
	var edge_rgb := Color(0.020, 0.015, 0.016, 1.0)
	var y_mid: float = h * 0.5
	for i: int in range(xs.size() - 1):
		var x0: float = xs[i]
		var x1: float = xs[i + 1]
		var a0: float = alphas[i]
		var a1: float = alphas[i + 1]
		var c_top0 := Color(edge_rgb.r, edge_rgb.g, edge_rgb.b, a0 * 0.72)
		var c_top1 := Color(edge_rgb.r, edge_rgb.g, edge_rgb.b, a1 * 0.72)
		var c_mid0 := Color(bg_rgb.r, bg_rgb.g, bg_rgb.b, a0)
		var c_mid1 := Color(bg_rgb.r, bg_rgb.g, bg_rgb.b, a1)
		ctrl.draw_polygon(
			PackedVector2Array([Vector2(x0, pad_v), Vector2(x1, pad_v), Vector2(x1, y_mid), Vector2(x0, y_mid)]),
			PackedColorArray([c_top0, c_top1, c_mid1, c_mid0])
		)
		ctrl.draw_polygon(
			PackedVector2Array([Vector2(x0, y_mid), Vector2(x1, y_mid), Vector2(x1, h - pad_v), Vector2(x0, h - pad_v)]),
			PackedColorArray([c_mid0, c_mid1, c_top1, c_top0])
		)

	# Subtle warm forged-brass center bloom behind typography (clamped well below blown white).
	var glow_hw: float = hw * 0.48
	var g_c0 := Color(0.46, 0.27, 0.08, 0.0)
	var g_c1 := Color(0.46, 0.27, 0.08, 0.11)
	ctrl.draw_polygon(
		PackedVector2Array([Vector2(cx - glow_hw, pad_v + 6.0), Vector2(cx, pad_v + 6.0), Vector2(cx, h - pad_v - 6.0), Vector2(cx - glow_hw, h - pad_v - 6.0)]),
		PackedColorArray([g_c0, g_c1, g_c1, g_c0])
	)
	ctrl.draw_polygon(
		PackedVector2Array([Vector2(cx, pad_v + 6.0), Vector2(cx + glow_hw, pad_v + 6.0), Vector2(cx + glow_hw, h - pad_v - 6.0), Vector2(cx, h - pad_v - 6.0)]),
		PackedColorArray([g_c1, g_c0, g_c0, g_c1])
	)

	# Ornate top and bottom tapered brass rules (#c89b52) with heraldic diamond filigree crests.
	var rule_hw: float = hw * 0.88 * clampf(_boss_banner_rule_reveal, 0.2, 1.0)
	_draw_tapered_brass_rule(ctrl, cx, pad_v + 1.0, rule_hw, true)
	_draw_tapered_brass_rule(ctrl, cx, h - pad_v - 1.0, rule_hw, false)


static func _draw_tapered_brass_rule(ctrl: Control, cx: float, y: float, half_w: float, is_top: bool) -> void:
	if half_w < 16.0:
		return
	var brass: Color = BOSS_BANNER_RULE_COLOR
	var hi: Color = brass.lightened(0.28)
	var dark: Color = brass.darkened(0.62)
	var stops: Array[float] = [0.0, 0.14, 0.56, 1.0]
	var thk: Array[float] = [1.35, 1.15, 0.72, 0.0]
	var cols: Array[Color] = [
		Color(hi.r, hi.g, hi.b, 0.96),
		Color(brass.r, brass.g, brass.b, 0.92),
		Color(brass.r, brass.g, brass.b, 0.62),
		Color(brass.r, brass.g, brass.b, 0.0),
	]
	for sgn_f: float in [-1.0, 1.0]:
		for i: int in range(stops.size() - 1):
			var x0: float = cx + sgn_f * half_w * stops[i]
			var x1: float = cx + sgn_f * half_w * stops[i + 1]
			var t0: float = thk[i]
			var t1: float = thk[i + 1]
			var c0: Color = cols[i]
			var c1: Color = cols[i + 1]
			var pts: PackedVector2Array
			if sgn_f > 0.0:
				pts = PackedVector2Array([Vector2(x0, y - t0), Vector2(x1, y - t1), Vector2(x1, y + t1), Vector2(x0, y + t0)])
			else:
				pts = PackedVector2Array([Vector2(x1, y - t1), Vector2(x0, y - t0), Vector2(x0, y + t0), Vector2(x1, y + t1)])
			var pcols: PackedColorArray = PackedColorArray([c0, c1, c1, c0]) if sgn_f > 0.0 else PackedColorArray([c1, c0, c0, c1])
			ctrl.draw_polygon(pts, pcols)

	# Secondary engraved hairline inset slightly toward the banner interior.
	var iy: float = y + (3.6 if is_top else -3.6)
	var ihw: float = half_w * 0.66
	var ic_mid := Color(brass.r, brass.g, brass.b, 0.34)
	var ic_tip := Color(brass.r, brass.g, brass.b, 0.0)
	ctrl.draw_polygon(
		PackedVector2Array([Vector2(cx - ihw, iy), Vector2(cx, iy - 0.55), Vector2(cx, iy + 0.55)]),
		PackedColorArray([ic_tip, ic_mid, ic_mid])
	)
	ctrl.draw_polygon(
		PackedVector2Array([Vector2(cx, iy - 0.55), Vector2(cx + ihw, iy), Vector2(cx, iy + 0.55)]),
		PackedColorArray([ic_mid, ic_tip, ic_mid])
	)

	# Centered forged diamond crest and twin flanking studs (matching GothicFrameOverlay).
	var outer_d := PackedVector2Array([
		Vector2(cx, y - 4.4),
		Vector2(cx + 8.5, y),
		Vector2(cx, y + 4.4),
		Vector2(cx - 8.5, y),
	])
	ctrl.draw_colored_polygon(outer_d, Color(dark.r, dark.g, dark.b, 0.95))
	var inner_d := PackedVector2Array([
		Vector2(cx, y - 2.6),
		Vector2(cx + 5.4, y),
		Vector2(cx, y + 2.6),
		Vector2(cx - 5.4, y),
	])
	ctrl.draw_colored_polygon(inner_d, Color(hi.r, hi.g, hi.b, 0.96))
	for sgn_f: float in [-1.0, 1.0]:
		var px: float = cx + sgn_f * 15.0
		var pip := PackedVector2Array([
			Vector2(px, y - 2.0),
			Vector2(px + 2.8, y),
			Vector2(px, y + 2.0),
			Vector2(px - 2.8, y),
		])
		ctrl.draw_colored_polygon(pip, Color(brass.r, brass.g, brass.b, 0.88))


func _sync_boss_banner_layout() -> void:
	if not (is_instance_valid(_boss_banner_root) and _boss_banner_root is Control):
		return
	var vp_sz: Vector2 = _get_viewport_size()
	var title_w: float = 240.0
	var title_h: float = 30.0
	var t_font: Font = _banner_title_font if _banner_title_font != null else _display_font
	if t_font != null and is_instance_valid(_boss_banner_title_lbl):
		var t_sz: Vector2 = t_font.get_string_size(_boss_banner_title_lbl.text, HORIZONTAL_ALIGNMENT_CENTER, -1, BOSS_BANNER_TITLE_FONT_SIZE)
		if t_sz.x > 1.0:
			title_w = t_sz.x
		if t_sz.y > 4.0:
			title_h = t_sz.y
	var has_sub: bool = is_instance_valid(_boss_banner_subtitle_lbl) and _boss_banner_subtitle_lbl.visible and not _boss_banner_subtitle_lbl.text.is_empty()
	var sub_w: float = 0.0
	var sub_h: float = 0.0
	if has_sub:
		sub_h = 16.0
		var s_font: Font = _banner_subtitle_font if _banner_subtitle_font != null else (_italic_font if _italic_font != null else _body_font)
		if s_font != null:
			var s_sz: Vector2 = s_font.get_string_size(_boss_banner_subtitle_lbl.text, HORIZONTAL_ALIGNMENT_CENTER, -1, BOSS_BANNER_SUBTITLE_FONT_SIZE)
			if s_sz.x > 1.0:
				sub_w = s_sz.x
			if s_sz.y > 4.0:
				sub_h = s_sz.y

	var max_w: float = maxf(280.0, minf(BOSS_BANNER_MAX_W, vp_sz.x - 96.0))
	var min_w: float = minf(BOSS_BANNER_MIN_W, max_w)
	var banner_w: float = clampf(maxf(title_w, sub_w) + 210.0, min_w, max_w)
	var banner_h: float = title_h + (sub_h + 2.0 if has_sub else 0.0) + 22.0
	var raw_safe_top: float = _get_safe_top_margin()
	_last_banner_safe_top = raw_safe_top
	var safe_top: float = raw_safe_top + 10.0
	var target_cy: float = vp_sz.y * BOSS_BANNER_BAND_Y_FRAC
	var top_y: float = maxf(safe_top, target_cy - banner_h * 0.5)
	_boss_banner_base_pos = Vector2((vp_sz.x - banner_w) * 0.5, top_y)
	_boss_banner_root.set_anchors_preset(Control.PRESET_TOP_LEFT, true)
	_boss_banner_root.size = Vector2(banner_w, banner_h)
	_boss_banner_root.position = _boss_banner_base_pos
	if is_instance_valid(_boss_banner_bg) and _boss_banner_bg is Control:
		_boss_banner_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_boss_banner_bg.queue_redraw()
	if is_instance_valid(_boss_banner_content) and _boss_banner_content is Control:
		_boss_banner_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _update_boss_banner_visuals() -> void:
	if not _boss_banner_open or not (is_instance_valid(_boss_banner_root) and _boss_banner_root is Control):
		return
	var dur: float = maxf(0.001, _boss_banner_duration)
	var fade_in: float = minf(BOSS_BANNER_FADE_IN_SEC, dur * 0.35)
	var fade_out: float = minf(BOSS_BANNER_FADE_OUT_SEC, dur * 0.40)
	var remaining: float = maxf(0.0, dur - _boss_banner_elapsed)

	var alpha: float = 1.0
	var slide_y: float = 0.0
	var reveal: float = 1.0
	if fade_in > 0.0 and _boss_banner_elapsed < fade_in:
		var u: float = clampf(_boss_banner_elapsed / fade_in, 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - u, 3.0)
		alpha = ease_out
		slide_y = lerpf(-BOSS_BANNER_SLIDE_PX, 0.0, ease_out)
		reveal = lerpf(0.72, 1.0, ease_out)
	elif fade_out > 0.0 and remaining < fade_out:
		var v: float = clampf(remaining / fade_out, 0.0, 1.0)
		var ease_v: float = v * v * (3.0 - 2.0 * v)
		alpha = ease_v
		slide_y = lerpf(-4.0, 0.0, ease_v)
		reveal = lerpf(0.92, 1.0, ease_v)

	_boss_banner_root.position = _boss_banner_base_pos + Vector2(0.0, slide_y)
	_boss_banner_root.modulate = Color(1.0, 1.0, 1.0, alpha)
	if absf(reveal - _boss_banner_rule_reveal) > 0.002:
		_boss_banner_rule_reveal = reveal
		if is_instance_valid(_boss_banner_bg) and _boss_banner_bg is Control:
			_boss_banner_bg.queue_redraw()


func _build_overlook_whisper() -> void:
	_whisper_root = Control.new()
	_whisper_root.name = "OverlookWhisperRoot"
	_whisper_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_whisper_root.visible = false
	_whisper_root.modulate = Color(1.0, 1.0, 1.0, 0.0)
	add_child(_whisper_root)

	_whisper_panel = Panel.new()
	_whisper_panel.name = "OverlookWhisperPanel"
	_whisper_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wp_sb := StyleBoxFlat.new()
	wp_sb.bg_color = Color(0.032, 0.028, 0.038, 0.68)
	wp_sb.border_color = Color(0.72, 0.56, 0.28, 0.42)
	wp_sb.border_width_top = 1
	wp_sb.border_width_bottom = 1
	wp_sb.border_width_left = 0
	wp_sb.border_width_right = 0
	wp_sb.corner_radius_top_left = 4
	wp_sb.corner_radius_top_right = 4
	wp_sb.corner_radius_bottom_left = 4
	wp_sb.corner_radius_bottom_right = 4
	wp_sb.content_margin_left = 14
	wp_sb.content_margin_right = 14
	wp_sb.content_margin_top = 5
	wp_sb.content_margin_bottom = 5
	_whisper_panel.add_theme_stylebox_override("panel", wp_sb)
	_whisper_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_whisper_root.add_child(_whisper_panel)

	_whisper_lbl = Label.new()
	_whisper_lbl.name = "OverlookWhisperLabel"
	_whisper_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_whisper_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_whisper_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_whisper_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_whisper_lbl.add_theme_font_size_override("font_size", WHISPER_FONT_SIZE)
	_whisper_lbl.add_theme_color_override("font_color", WHISPER_TEXT_COLOR)
	_whisper_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.94))
	_whisper_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.025, 0.02, 0.88))
	_whisper_lbl.add_theme_constant_override("outline_size", 2)
	_whisper_lbl.add_theme_constant_override("shadow_offset_x", 0)
	_whisper_lbl.add_theme_constant_override("shadow_offset_y", 2)
	_whisper_lbl.add_theme_constant_override("shadow_outline_size", 2)
	_whisper_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_whisper_lbl.offset_left = 16
	_whisper_lbl.offset_right = -16
	_whisper_lbl.offset_top = 6
	_whisper_lbl.offset_bottom = -6
	_whisper_root.add_child(_whisper_lbl)
	_sync_whisper_layout()


func _sync_whisper_layout() -> void:
	if not (is_instance_valid(_whisper_root) and _whisper_root is Control):
		return
	var vp_sz: Vector2 = _get_viewport_size()
	var w: float = minf(WHISPER_MAX_W, maxf(260.0, vp_sz.x - 160.0))
	var safe_top_y: float = _get_safe_top_margin() + 90.0
	if is_instance_valid(_whisper_lbl) and _whisper_lbl is Control:
		_whisper_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_whisper_lbl.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_whisper_lbl.custom_minimum_size = Vector2(w - 32.0, 0.0)
		_whisper_lbl.size = Vector2(w - 32.0, 0.0)
	var min_lbl_h: float = _whisper_lbl.get_combined_minimum_size().y if (is_instance_valid(_whisper_lbl) and _whisper_lbl is Control) else 0.0
	var max_h: float = maxf(54.0, vp_sz.y - WHISPER_BOTTOM_CLEAR_PX - safe_top_y)
	var h: float = clampf(maxf(54.0, min_lbl_h + 14.0), 54.0, max_h)
	var x: float = (vp_sz.x - w) * 0.5
	var y: float = maxf(safe_top_y, vp_sz.y - WHISPER_BOTTOM_CLEAR_PX - h)
	_whisper_root.set_anchors_preset(Control.PRESET_TOP_LEFT, true)
	_whisper_root.size = Vector2(w, h)
	_whisper_root.position = Vector2(x, y)
	if is_instance_valid(_whisper_panel) and _whisper_panel is Control:
		_whisper_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if is_instance_valid(_whisper_lbl) and _whisper_lbl is Control:
		_whisper_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_whisper_lbl.offset_left = 16
		_whisper_lbl.offset_right = -16
		_whisper_lbl.offset_top = 6
		_whisper_lbl.offset_bottom = -6
	_notify_subtitle_whisper_mediation()


func _notify_subtitle_whisper_mediation() -> void:
	if not (is_instance_valid(_m) and _m is Node):
		return
	var ui_ref: Variant = _m.get("ui")
	if ui_ref == null:
		return
	var vp_sz: Vector2 = _get_viewport_size()
	if ui_ref.has_method("mediate_subtitle_and_whisper_rects"):
		ui_ref.call("mediate_subtitle_and_whisper_rects", vp_sz)
	else:
		var fhud: Variant = ui_ref.get("foundry_hud")
		if fhud != null and fhud.has_method("mediate_subtitle_and_whisper_rects"):
			fhud.call("mediate_subtitle_and_whisper_rects", vp_sz)


func _update_whisper_visuals() -> void:
	if not _whisper_open or not (is_instance_valid(_whisper_root) and _whisper_root is Control):
		return
	var dur: float = maxf(0.001, _whisper_duration)
	var rem: float = maxf(0.0, dur - _whisper_elapsed)
	var alpha: float = 1.0
	if _whisper_elapsed < WHISPER_FADE_IN_SEC:
		var u: float = clampf(_whisper_elapsed / WHISPER_FADE_IN_SEC, 0.0, 1.0)
		alpha = u * u * (3.0 - 2.0 * u)
	elif rem < WHISPER_FADE_OUT_SEC:
		var v: float = clampf(rem / WHISPER_FADE_OUT_SEC, 0.0, 1.0)
		alpha = v * v * (3.0 - 2.0 * v)
	_whisper_root.modulate = Color(1.0, 1.0, 1.0, alpha)


func _apply_fonts_to_nodes() -> void:
	for slot: _BarkSlot in _bark_slots:
		if is_instance_valid(slot.kicker_lbl) and _display_font != null:
			slot.kicker_lbl.add_theme_font_override("font", _display_font)
		if is_instance_valid(slot.body_rtl):
			if _body_font != null:
				slot.body_rtl.add_theme_font_override("normal_font", _body_font)
			if _italic_font != null:
				slot.body_rtl.add_theme_font_override("italics_font", _italic_font)
			if _bold_italic_font != null:
				slot.body_rtl.add_theme_font_override("bold_italics_font", _bold_italic_font)
			if _bold_font != null:
				slot.body_rtl.add_theme_font_override("bold_font", _bold_font)

	if is_instance_valid(_blueprint_title_lbl) and _display_font != null:
		_blueprint_title_lbl.add_theme_font_override("font", _display_font)
	if is_instance_valid(_blueprint_legend_rtl):
		if _body_font != null:
			_blueprint_legend_rtl.add_theme_font_override("normal_font", _body_font)
		if _bold_font != null:
			_blueprint_legend_rtl.add_theme_font_override("bold_font", _bold_font)
	if is_instance_valid(_blueprint_hint_lbl) and _body_font != null:
		_blueprint_hint_lbl.add_theme_font_override("font", _body_font)
	if is_instance_valid(_blueprint_missing_lbl) and _display_font != null:
		_blueprint_missing_lbl.add_theme_font_override("font", _display_font)
	if is_instance_valid(_boss_banner_title_lbl):
		var bt_f: Font = _banner_title_font if _banner_title_font != null else _display_font
		if bt_f != null:
			_boss_banner_title_lbl.add_theme_font_override("font", bt_f)
	if is_instance_valid(_boss_banner_subtitle_lbl):
		var bs_f: Font = _banner_subtitle_font if _banner_subtitle_font != null else (_italic_font if _italic_font != null else _body_font)
		if bs_f != null:
			_boss_banner_subtitle_lbl.add_theme_font_override("font", bs_f)
	if is_instance_valid(_whisper_lbl):
		var wf: Font = _italic_font if _italic_font != null else _body_font
		if wf != null:
			_whisper_lbl.add_theme_font_override("font", wf)
	_refresh_blueprint_legend_text()


func _refresh_blueprint_legend_text() -> void:
	if not (is_instance_valid(_blueprint_legend_rtl) and _blueprint_legend_rtl is RichTextLabel):
		return
	var d_tag: String = "[color=#fbbf24]◆[/color]"
	_blueprint_legend_rtl.text = (
		"[center]%s Cracked Walls  %s Slag Gate  %s Dampers  %s Winches  %s Traps — [color=#fde68a]MARKED IN GOLD[/color]\n[color=#fca5a5][i]Bram's Note: \"Don't open the bottom hoist. Cold water cracks the black hide—use the quench valves!\"[/i][/color][/center]"
		% [d_tag, d_tag, d_tag, d_tag, d_tag]
	)


static func _get_boss_banner_emblem_tex() -> Texture2D:
	if not _boss_banner_emblem_checked:
		_boss_banner_emblem_checked = true
		if ResourceLoader.exists(BOSS_BANNER_EMBLEM_PATH):
			var loaded: Resource = ResourceLoader.load(BOSS_BANNER_EMBLEM_PATH)
			if loaded is Texture2D:
				_boss_banner_emblem_tex = loaded as Texture2D
	return _boss_banner_emblem_tex


func _ensure_blueprint_texture() -> void:
	if not _blueprint_tex_attempted:
		_blueprint_tex_attempted = true
		if ResourceLoader.exists(BLUEPRINT_PATH):
			var loaded: Resource = load(BLUEPRINT_PATH)
			if loaded is Texture2D:
				_blueprint_tex = loaded as Texture2D
	if is_instance_valid(_blueprint_tex_rect) and _blueprint_tex_rect is TextureRect:
		_blueprint_tex_rect.texture = _blueprint_tex
		_blueprint_tex_rect.visible = (_blueprint_tex != null)
	if is_instance_valid(_blueprint_missing_lbl) and _blueprint_missing_lbl is Label:
		_blueprint_missing_lbl.visible = (_blueprint_tex == null)


func _sync_blueprint_layout() -> void:
	var vp_sz: Vector2 = _get_viewport_size()
	var tex_px: float = clampf(minf(vp_sz.y - 240.0, vp_sz.x - 160.0), BLUEPRINT_MIN_PX, BLUEPRINT_TARGET_PX)
	if is_instance_valid(_blueprint_tex_rect) and _blueprint_tex_rect is TextureRect:
		_blueprint_tex_rect.custom_minimum_size = Vector2(tex_px, tex_px)
	if is_instance_valid(_blueprint_legend_rtl) and _blueprint_legend_rtl is RichTextLabel:
		var leg_w: float = tex_px + 8.0
		_blueprint_legend_rtl.custom_minimum_size = Vector2(leg_w, 0.0)
		_blueprint_legend_rtl.size = Vector2(leg_w, _blueprint_legend_rtl.size.y)
	_update_blueprint_pivot()


func _update_blueprint_pivot() -> void:
	if is_instance_valid(_blueprint_card) and _blueprint_card is PanelContainer:
		_blueprint_card.pivot_offset = _blueprint_card.size * 0.5


func _update_blueprint_visuals() -> void:
	if not _blueprint_open:
		return
	var dur: float = maxf(0.001, _blueprint_duration)
	var fade_in: float = minf(BLUEPRINT_POP_IN_SEC, dur * 0.30)
	var fade_out: float = minf(BLUEPRINT_FADE_OUT_SEC, dur * 0.35)
	var remaining: float = maxf(0.0, dur - _blueprint_elapsed)

	var alpha: float = 1.0
	var sc: float = 1.0
	if fade_in > 0.0 and _blueprint_elapsed < fade_in:
		var u: float = clampf(_blueprint_elapsed / fade_in, 0.0, 1.0)
		var ease_out: float = 1.0 - pow(1.0 - u, 3.0)
		alpha = ease_out
		sc = lerpf(0.92, 1.0, ease_out)
	elif fade_out > 0.0 and remaining < fade_out:
		var v: float = clampf(remaining / fade_out, 0.0, 1.0)
		alpha = v
		sc = lerpf(0.97, 1.0, v)

	if is_instance_valid(blueprint_backdrop) and blueprint_backdrop is ColorRect:
		blueprint_backdrop.modulate = Color(1.0, 1.0, 1.0, alpha)
	if is_instance_valid(_blueprint_card) and _blueprint_card is PanelContainer:
		_blueprint_card.pivot_offset = _blueprint_card.size * 0.5
		_blueprint_card.scale = Vector2(sc, sc)


# ------------------------------------------------------------------------------
# Floating Bark Pill Styling, Formatting & Projection
# ------------------------------------------------------------------------------

func _clear_bark_slot(slot: _BarkSlot) -> void:
	slot.active = false
	slot.speaker_id = ""
	slot.elapsed = 0.0
	slot.duration = 0.0
	slot.has_screen_pos = false
	slot.ent_ref = {}
	if is_instance_valid(slot.root) and slot.root is Control:
		slot.root.visible = false
		slot.root.modulate = Color.WHITE
		slot.root.scale = Vector2.ONE


func _pick_eviction_slot() -> _BarkSlot:
	var best: _BarkSlot = null
	var best_rem: float = INF
	var best_seq: int = 2147483647
	for slot: _BarkSlot in _bark_slots:
		var rem: float = maxf(0.0, slot.duration - slot.elapsed)
		if best == null or rem < best_rem - 0.001 or (absf(rem - best_rem) <= 0.001 and slot.seq_id < best_seq):
			best = slot
			best_rem = rem
			best_seq = slot.seq_id
	return best


func _configure_bark_slot_visuals(slot: _BarkSlot, raw_text: String) -> void:
	var border_col: Color = Color("#94a3b8")
	var text_col: Color = Color("#f1f5f9")
	var emph_hex: String = "#fde68a"
	var kicker_text: String = ""
	var kicker_col: Color = Color("#fbbf24")

	match slot.tone:
		"kael":
			border_col = Color("#f59e0b")
			text_col = Color("#fef3c7")
			emph_hex = "#fbbf24"
			kicker_text = "KAEL"
			kicker_col = Color("#fbbf24")
		"hero":
			border_col = Color("#d97706")
			text_col = Color("#fde68a")
			emph_hex = "#ffffff"
		"panic":
			border_col = Color("#ef4444")
			text_col = Color("#fee2e2")
			emph_hex = "#ffffff"
		"curious":
			border_col = Color("#e2c07d")
			text_col = Color("#f8fafc")
			emph_hex = "#fde68a"
		"thrall", "smith", "freed_smith":
			border_col = Color("#f59e0b") if slot.tone in ["smith", "freed_smith"] else Color("#b48a54")
			text_col = Color("#fef3c7") if slot.tone in ["smith", "freed_smith"] else Color("#efe1c6")
			emph_hex = "#fde68a" if slot.tone in ["smith", "freed_smith"] else "#e7c38a"
			kicker_text = "SMITH" if slot.tone in ["smith", "freed_smith"] else "THRALL"
			kicker_col = Color("#fbbf24") if slot.tone in ["smith", "freed_smith"] else Color("#d8b07a")
		_:
			border_col = Color("#94a3b8")
			text_col = Color("#f1f5f9")
			emph_hex = "#fde68a"

	slot.border_col = border_col
	slot.style.border_color = border_col
	slot.body_rtl.add_theme_color_override("default_color", text_col)

	if kicker_text.is_empty():
		slot.kicker_lbl.visible = false
		slot.kicker_lbl.text = ""
	else:
		slot.kicker_lbl.text = kicker_text
		slot.kicker_lbl.add_theme_color_override("font_color", kicker_col)
		slot.kicker_lbl.visible = true

	var plain_text: String = _strip_italic_markers(raw_text)
	var bbcode_text: String = _format_bark_bbcode(raw_text, emph_hex)

	var max_text_w: float = BARK_MAX_PILL_W - float(BARK_PAD_X * 2) - 6.0
	var measured_w: float = float(plain_text.length()) * 6.8 + 8.0
	var line_h: float = 18.0
	if _body_font != null:
		var m_sz: Vector2 = _body_font.get_string_size(plain_text, HORIZONTAL_ALIGNMENT_LEFT, -1, BARK_FONT_SIZE)
		if m_sz.x > 1.0:
			# Add slight allowance for faux-italic slant overhang & bold emphasis.
			var emph_pad: float = 12.0 if raw_text.contains("*") else 6.0
			measured_w = m_sz.x + emph_pad
		if m_sz.y > 4.0:
			line_h = m_sz.y

	var est_lines: int = 1
	var est_text_w: float = measured_w
	if measured_w > max_text_w:
		slot.body_rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		slot.body_rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.body_rtl.custom_minimum_size = Vector2(max_text_w, 0.0)
		slot.body_rtl.size = Vector2(max_text_w, 0.0)
		est_text_w = max_text_w
		est_lines = maxi(2, int(ceil(measured_w / max_text_w)))
	else:
		slot.body_rtl.autowrap_mode = TextServer.AUTOWRAP_OFF
		slot.body_rtl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		slot.body_rtl.custom_minimum_size = Vector2.ZERO
		slot.body_rtl.size = Vector2.ZERO

	var kicker_h: float = 12.0 if slot.kicker_lbl.visible else 0.0
	var kicker_w: float = 0.0
	if slot.kicker_lbl.visible:
		kicker_w = maxf(42.0, float(kicker_text.length()) * 7.5 + 8.0)
		if _display_font != null:
			var k_sz: Vector2 = _display_font.get_string_size(kicker_text, HORIZONTAL_ALIGNMENT_LEFT, -1, BARK_KICKER_FONT_SIZE)
			if k_sz.x > 1.0:
				kicker_w = maxf(kicker_w, k_sz.x + 6.0)
	var fw: float = clampf(maxf(est_text_w, kicker_w) + float(BARK_PAD_X * 2) + 5.0, 44.0, BARK_MAX_PILL_W)
	var fh: float = line_h * float(est_lines) + kicker_h + float(BARK_PAD_Y * 2) + 3.0
	slot.fallback_size = Vector2(fw, fh)

	slot.body_rtl.text = bbcode_text
	if measured_w > max_text_w:
		slot.pill_panel.size = Vector2(fw, 0.0)
	else:
		slot.pill_panel.reset_size()
	if is_instance_valid(slot.pointer_ctrl) and slot.pointer_ctrl is Control:
		slot.pointer_ctrl.queue_redraw()


static func _format_bark_bbcode(raw: String, emphasis_hex: String = "") -> String:
	var escaped: String = raw.replace("[", "[lb]")
	var out: String = ""
	var n: int = escaped.length()
	var i: int = 0
	while i < n:
		var ch: String = escaped.substr(i, 1)
		if ch == "*":
			var close_idx: int = escaped.find("*", i + 1)
			if close_idx > i + 1:
				var first_inner: String = escaped.substr(i + 1, 1)
				var last_inner: String = escaped.substr(close_idx - 1, 1)
				if first_inner != " " and last_inner != " " and first_inner != "\t" and last_inner != "\t":
					var inner: String = escaped.substr(i + 1, close_idx - i - 1)
					if emphasis_hex.is_empty():
						out += "[i]" + inner + "[/i]"
					else:
						out += "[color=" + emphasis_hex + "][b][i]" + inner + "[/i][/b][/color]"
					i = close_idx + 1
					continue
		out += ch
		i += 1
	return out


static func _strip_italic_markers(raw: String) -> String:
	var out: String = ""
	var n: int = raw.length()
	var i: int = 0
	while i < n:
		var ch: String = raw.substr(i, 1)
		if ch == "*":
			var close_idx: int = raw.find("*", i + 1)
			if close_idx > i + 1:
				var first_inner: String = raw.substr(i + 1, 1)
				var last_inner: String = raw.substr(close_idx - 1, 1)
				if first_inner != " " and last_inner != " ":
					out += raw.substr(i + 1, close_idx - i - 1)
					i = close_idx + 1
					continue
		out += ch
		i += 1
	return out


func _get_active_cam3d() -> Camera3D:
	if not (is_instance_valid(_m) and _m is Node):
		return null
	if not bool(_m.get("diorama_3d_enabled")):
		return null
	var d3: Variant = _m.get("diorama_3d")
	if not (is_instance_valid(d3) and d3 is Node3D):
		return null
	if not bool((d3 as Node3D).get("active")):
		return null
	var raw_cam: Variant = (d3 as Node3D).get("cam3d")
	if is_instance_valid(raw_cam) and raw_cam is Camera3D:
		var cam: Camera3D = raw_cam as Camera3D
		if cam.is_inside_tree():
			return cam
	return null


func _snapshot_entity_position(slot: _BarkSlot, cam3d: Camera3D, force_if_dead: bool) -> void:
	var ent: Dictionary = slot.ent_ref
	if ent.is_empty():
		if slot.world_pos_3d == Vector3.ZERO and slot.world_pos_2d != Vector2.ZERO and cam3d != null:
			slot.world_pos_3d = _wpos_2d_to_feet_3d(slot.world_pos_2d, 0.0)
		return

	var alive: bool = int(ent.get("hp", 1)) > 0
	if not alive and not force_if_dead:
		return

	var has_w2: bool = false
	var w2: Vector2 = slot.world_pos_2d
	var raw_wpos: Variant = ent.get("wpos")
	if raw_wpos is Vector2:
		w2 = raw_wpos as Vector2
		has_w2 = true
	elif ent.has("pos"):
		var raw_pos: Variant = ent.get("pos")
		if raw_pos is Vector2i:
			var gp: Vector2i = raw_pos as Vector2i
			w2 = Vector2((float(gp.x) + 0.5) * TILE_SIZE, (float(gp.y) + 0.5) * TILE_SIZE)
			has_w2 = true
		elif raw_pos is Vector2:
			w2 = raw_pos as Vector2
			has_w2 = true
	if has_w2:
		slot.world_pos_2d = w2

	if cam3d != null:
		var resolved_3d: bool = false
		var raw_rig: Variant = ent.get("rig3d")
		if is_instance_valid(raw_rig) and raw_rig is Node:
			if raw_rig is Node3D:
				var r3: Node3D = raw_rig as Node3D
				if r3.is_inside_tree() and r3.get_world_3d() == cam3d.get_world_3d():
					slot.world_pos_3d = r3.global_position
					resolved_3d = true
			elif raw_rig is SubViewport:
				# CharacterRig3D is a SubViewport whose rig_root is reparented into Diorama3D.actors_root.
				var raw_rr: Variant = (raw_rig as Node).get("rig_root")
				if is_instance_valid(raw_rr) and raw_rr is Node3D:
					var rr: Node3D = raw_rr as Node3D
					if rr.is_inside_tree() and rr.get_parent() != raw_rig and rr.get_world_3d() == cam3d.get_world_3d():
						slot.world_pos_3d = rr.global_position
						resolved_3d = true
		if not resolved_3d and has_w2:
			var hz: float = maxf(0.0, float(ent.get("height_z", 0.0)))
			slot.world_pos_3d = _wpos_2d_to_feet_3d(w2, hz)


func _wpos_2d_to_feet_3d(w2: Vector2, height_z: float) -> Vector3:
	var y3: float = 0.0
	if is_instance_valid(_m) and _m is Node:
		var d3: Variant = _m.get("diorama_3d")
		if is_instance_valid(d3) and d3 is Node3D and (d3 as Node3D).has_method("sample_height_3d"):
			y3 = float((d3 as Node3D).call("sample_height_3d", w2))
	return Vector3(w2.x * SCALE_2D_TO_3D, y3 + height_z, w2.y * SCALE_2D_TO_3D)


func _get_viewport_size() -> Vector2:
	var vp: Viewport = get_viewport()
	if is_instance_valid(vp) and vp is Viewport:
		var sz: Vector2 = vp.get_visible_rect().size
		if sz.x > 64.0 and sz.y > 64.0:
			return sz
	if size.x > 64.0 and size.y > 64.0:
		return size
	return Vector2(1280.0, 720.0)


func _get_safe_top_margin() -> float:
	var top_m: float = BARK_MARGIN_TOP
	if is_instance_valid(_m) and _m is Node:
		if bool(_m.get("is_map_maker_mode")):
			var raw_mmui: Variant = _m.get("map_maker_ui")
			if is_instance_valid(raw_mmui) and raw_mmui is Object:
				var raw_tb: Variant = (raw_mmui as Object).get("top_bar")
				var raw_rc: Variant = (raw_mmui as Object).get("root_ctrl")
				var rc_vis: bool = true
				if is_instance_valid(raw_rc) and raw_rc is CanvasItem:
					rc_vis = (raw_rc as CanvasItem).visible
				if rc_vis and is_instance_valid(raw_tb) and raw_tb is Control and (raw_tb as Control).visible:
					top_m = maxf(top_m, (raw_tb as Control).offset_bottom + 8.0)
		for panel_prop: String in ["boss_bar_panel", "chain_status_panel"]:
			var raw_bb: Variant = _m.get(panel_prop)
			if is_instance_valid(raw_bb) and raw_bb is Control:
				var bb: Control = raw_bb as Control
				var bb_par: Node = bb.get_parent()
				var bb_par_vis: bool = true
				if bb_par is CanvasLayer:
					bb_par_vis = (bb_par as CanvasLayer).visible
				elif bb_par is CanvasItem:
					bb_par_vis = (bb_par as CanvasItem).visible
				if bb.visible and bb_par_vis:
					var bb_rect: Rect2 = bb.get_global_rect()
					if is_zero_approx(bb.anchor_top) and is_zero_approx(bb.anchor_bottom) and bb.offset_bottom > bb.offset_top + 4.0:
						top_m = maxf(top_m, maxf(bb.offset_bottom, bb.offset_top + bb.size.y) + 12.0)
					elif bb_rect.size.y > 4.0:
						top_m = maxf(top_m, bb_rect.end.y + 12.0)
	return top_m


func _get_blueprint_avoid_rect(vp_sz: Vector2, pad_px: float = BLUEPRINT_BARK_PAD_PX) -> Rect2:
	if not _blueprint_open:
		return Rect2()
	var tex_px: float = clampf(minf(vp_sz.y - 240.0, vp_sz.x - 160.0), BLUEPRINT_MIN_PX, BLUEPRINT_TARGET_PX)
	var est_sz := Vector2(tex_px + 50.0, tex_px + 116.0)
	var center_rect := Rect2(Vector2(0.0, 8.0), Vector2(vp_sz.x, maxf(0.0, vp_sz.y - 36.0)))
	var base_rect := Rect2(center_rect.position + (center_rect.size - est_sz) * 0.5, est_sz)
	if is_instance_valid(_blueprint_card) and _blueprint_card is PanelContainer:
		var min_sz: Vector2 = _blueprint_card.get_combined_minimum_size()
		var live_sz: Vector2 = _blueprint_card.size
		if live_sz.x >= BLUEPRINT_MIN_PX and live_sz.y >= BLUEPRINT_MIN_PX:
			var use_sz := Vector2(maxf(live_sz.x, min_sz.x), maxf(live_sz.y, min_sz.y))
			var gpos: Vector2 = _blueprint_card.position
			if is_instance_valid(_blueprint_center) and _blueprint_center is Control:
				gpos += _blueprint_center.position
			if gpos.x > 4.0 or vp_sz.x <= use_sz.x + 16.0:
				base_rect = Rect2(gpos + (live_sz - use_sz) * 0.5, use_sz)
			else:
				base_rect = Rect2(center_rect.position + (center_rect.size - use_sz) * 0.5, use_sz)
		else:
			var use_sz2 := Vector2(maxf(est_sz.x, min_sz.x), maxf(est_sz.y, min_sz.y))
			base_rect = Rect2(center_rect.position + (center_rect.size - use_sz2) * 0.5, use_sz2)
	return base_rect.grow(pad_px)


static func _push_rect_outside_avoid(
	pos: Vector2,
	sz: Vector2,
	safe_rect: Rect2,
	avoid_rect: Rect2
) -> Dictionary:
	var min_x: float = safe_rect.position.x
	var max_x: float = safe_rect.end.x - sz.x
	var min_y: float = safe_rect.position.y
	var max_y: float = safe_rect.end.y - sz.y
	if max_x < min_x - 0.001 or max_y < min_y - 0.001:
		return {"fits": false, "pos": pos, "moved": false}
	max_x = maxf(min_x, max_x)
	max_y = maxf(min_y, max_y)
	var cur := Vector2(clampf(pos.x, min_x, max_x), clampf(pos.y, min_y, max_y))
	if avoid_rect.size.x <= 0.0 or avoid_rect.size.y <= 0.0:
		return {"fits": true, "pos": cur, "moved": false}
	if not Rect2(cur, sz).intersects(avoid_rect):
		return {"fits": true, "pos": cur, "moved": false}

	var best_pos := cur
	var best_d2: float = INF
	var found: bool = false
	var candidates: Array[Vector2] = [
		Vector2(avoid_rect.position.x - sz.x, cur.y), # left
		Vector2(avoid_rect.end.x, cur.y),             # right
		Vector2(cur.x, avoid_rect.position.y - sz.y), # above
		Vector2(cur.x, avoid_rect.end.y),             # below
	]
	for cand: Vector2 in candidates:
		if cand.x < min_x - 0.001 or cand.x > max_x + 0.001 or cand.y < min_y - 0.001 or cand.y > max_y + 0.001:
			continue
		var clamped_c := Vector2(clampf(cand.x, min_x, max_x), clampf(cand.y, min_y, max_y))
		if Rect2(clamped_c, sz).intersects(avoid_rect):
			continue
		var d2: float = clamped_c.distance_squared_to(cur)
		if d2 < best_d2:
			best_d2 = d2
			best_pos = clamped_c
			found = true
	return {"fits": found, "pos": best_pos, "moved": true}


static func _rect_intersects_any(r: Rect2, avoid_rects: Array[Rect2]) -> bool:
	for ar: Rect2 in avoid_rects:
		if ar.size.x > 0.0 and ar.size.y > 0.0 and r.intersects(ar):
			return true
	return false


static func _push_rect_outside_avoids(
	pos: Vector2,
	sz: Vector2,
	safe_rect: Rect2,
	avoid_rects: Array[Rect2]
) -> Dictionary:
	if avoid_rects.size() == 1:
		return _push_rect_outside_avoid(pos, sz, safe_rect, avoid_rects[0])
	var min_x: float = safe_rect.position.x
	var max_x: float = safe_rect.end.x - sz.x
	var min_y: float = safe_rect.position.y
	var max_y: float = safe_rect.end.y - sz.y
	if max_x < min_x - 0.001 or max_y < min_y - 0.001:
		return {"fits": false, "pos": pos, "moved": false}
	max_x = maxf(min_x, max_x)
	max_y = maxf(min_y, max_y)
	var cur := Vector2(clampf(pos.x, min_x, max_x), clampf(pos.y, min_y, max_y))
	if not _rect_intersects_any(Rect2(cur, sz), avoid_rects):
		return {"fits": true, "pos": cur, "moved": false}

	var xs: Array[float] = [cur.x]
	var ys: Array[float] = [cur.y]
	for ar: Rect2 in avoid_rects:
		if ar.size.x <= 0.0 or ar.size.y <= 0.0:
			continue
		xs.append(ar.position.x - sz.x)
		xs.append(ar.end.x)
		ys.append(ar.position.y - sz.y)
		ys.append(ar.end.y)

	var best_pos := cur
	var best_d2: float = INF
	var found: bool = false
	for cx_f: float in xs:
		if cx_f < min_x - 0.001 or cx_f > max_x + 0.001:
			continue
		var ccx: float = clampf(cx_f, min_x, max_x)
		for cy_f: float in ys:
			if cy_f < min_y - 0.001 or cy_f > max_y + 0.001:
				continue
			var ccy: float = clampf(cy_f, min_y, max_y)
			var cand := Vector2(ccx, ccy)
			if _rect_intersects_any(Rect2(cand, sz), avoid_rects):
				continue
			var d2: float = cand.distance_squared_to(cur)
			if d2 < best_d2:
				best_d2 = d2
				best_pos = cand
				found = true
	return {"fits": found, "pos": best_pos, "moved": true}


func _is_ctrl_and_parent_visible(raw_ctrl: Variant) -> bool:
	if not (is_instance_valid(raw_ctrl) and raw_ctrl is Control):
		return false
	var ctrl: Control = raw_ctrl as Control
	if not ctrl.visible:
		return false
	var par: Node = ctrl.get_parent()
	if par is CanvasLayer:
		return (par as CanvasLayer).visible
	if par is CanvasItem:
		return (par as CanvasItem).visible
	return true


func _is_chain_status_visible() -> bool:
	if not (is_instance_valid(_m) and _m is Node):
		return false
	return _is_ctrl_and_parent_visible(_m.get("chain_status_panel"))


func _get_hud_side_avoid_rects(vp_sz: Vector2, pad_px: float = BOSS_BANNER_BARK_PAD_PX) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not (is_instance_valid(_m) and _m is Node):
		return out
	# Top-left hero card (use combined_minimum_size.y so empty relic_bar tail isn't treated as solid).
	var raw_rb: Variant = _m.get("relic_bar")
	if is_instance_valid(raw_rb) and raw_rb is Control:
		var tl_node: Node = (raw_rb as Control).get_parent()
		if _is_ctrl_and_parent_visible(tl_node):
			var tl: Control = tl_node as Control
			var tl_pos: Vector2 = tl.get_global_rect().position if is_inside_tree() else tl.position
			var tl_min: Vector2 = tl.get_combined_minimum_size()
			var tl_w: float = maxf(tl_min.x, tl.offset_right - tl.offset_left)
			var tl_h: float = maxf(tl_min.y, 164.0)
			if tl_w > 16.0 and tl_h > 16.0:
				out.append(Rect2(tl_pos, Vector2(tl_w, tl_h)).grow(pad_px))
	# Top-right objectives panel.
	var raw_obj: Variant = _m.get("obj_panel")
	if _is_ctrl_and_parent_visible(raw_obj):
		var obj: Control = raw_obj as Control
		var obj_r: Rect2 = obj.get_global_rect() if is_inside_tree() else Rect2(obj.position, obj.size)
		var obj_min: Vector2 = obj.get_combined_minimum_size()
		if obj_min.x > obj_r.size.x:
			if is_equal_approx(obj.anchor_right, 1.0):
				obj_r.position.x -= (obj_min.x - obj_r.size.x)
			obj_r.size.x = obj_min.x
		obj_r.size.y = maxf(obj_r.size.y, obj_min.y)
		if obj_r.size.x <= 4.0 and is_equal_approx(obj.anchor_right, 1.0):
			obj_r = Rect2(vp_sz.x + obj.offset_left, obj.offset_top, obj.offset_right - obj.offset_left, maxf(120.0, obj.offset_bottom - obj.offset_top))
		if obj_r.size.x > 16.0 and obj_r.size.y > 16.0:
			out.append(obj_r.grow(pad_px))
	return out


static func _push_rect_outside_avoids_prefer_sides(
	pos: Vector2,
	sz: Vector2,
	safe_rect: Rect2,
	avoid_rects: Array[Rect2],
	ban_rect: Rect2,
	side_hud_rects: Array[Rect2]
) -> Dictionary:
	var min_x: float = safe_rect.position.x
	var max_x: float = safe_rect.end.x - sz.x
	var min_y: float = safe_rect.position.y
	var max_y: float = safe_rect.end.y - sz.y
	if max_x < min_x - 0.001 or max_y < min_y - 0.001:
		return {"fits": false, "pos": pos, "moved": false}
	max_x = maxf(min_x, max_x)
	max_y = maxf(min_y, max_y)
	var cur := Vector2(clampf(pos.x, min_x, max_x), clampf(pos.y, min_y, max_y))
	if not _rect_intersects_any(Rect2(cur, sz), avoid_rects):
		return {"fits": true, "pos": cur, "moved": false}

	# Tier 0: keep directly above the boss banner when a taller viewport leaves room (never over the boss).
	var y_above: float = ban_rect.position.y - sz.y
	if y_above >= min_y - 0.001 and y_above <= max_y + 0.001:
		var cand_above := Vector2(cur.x, clampf(y_above, min_y, max_y))
		var r_above := Rect2(cand_above, sz)
		if not _rect_intersects_any(r_above, avoid_rects) and not _rect_intersects_any(r_above, side_hud_rects):
			return {"fits": true, "pos": cand_above, "moved": true}

	# Tier 1: prefer left or right of the boss banner (clear of hero/objectives cards) before dropping below over the boss.
	var side_xs: Array[float] = [ban_rect.position.x - sz.x, ban_rect.end.x]
	var side_ys: Array[float] = [
		cur.y,
		ban_rect.get_center().y - sz.y * 0.5,
		ban_rect.position.y,
		ban_rect.end.y - sz.y,
	]
	for hr: Rect2 in side_hud_rects:
		if hr.size.x > 0.0 and hr.size.y > 0.0:
			side_ys.append(hr.end.y)
			side_ys.append(hr.position.y - sz.y)

	var best_pos := cur
	var best_d2: float = INF
	var found: bool = false
	for sx: float in side_xs:
		if sx < min_x - 0.001 or sx > max_x + 0.001:
			continue
		var csx: float = clampf(sx, min_x, max_x)
		for sy: float in side_ys:
			if sy < min_y - 0.001 or sy > max_y + 0.001:
				continue
			var csy: float = clampf(sy, min_y, max_y)
			var cand := Vector2(csx, csy)
			var r_cand := Rect2(cand, sz)
			if _rect_intersects_any(r_cand, avoid_rects) or _rect_intersects_any(r_cand, side_hud_rects):
				continue
			var d2: float = cand.distance_squared_to(cur)
			if d2 < best_d2:
				best_d2 = d2
				best_pos = cand
				found = true
	if found:
		return {"fits": true, "pos": best_pos, "moved": true}

	# Tier 2: fall back to general solver (e.g. directly below banner on narrow viewports).
	return _push_rect_outside_avoids(pos, sz, safe_rect, avoid_rects)


func _update_barks(anim_dt: float) -> void:
	var cam3d: Camera3D = _get_active_cam3d()
	var vp: Viewport = get_viewport()
	var vp_sz: Vector2 = _get_viewport_size()
	var min_y: float = _get_safe_top_margin()
	var safe_rect := Rect2(
		Vector2(BARK_MARGIN_X, min_y),
		Vector2(maxf(0.0, vp_sz.x - BARK_MARGIN_X * 2.0), maxf(0.0, vp_sz.y - min_y - BARK_MARGIN_BOTTOM))
	)
	var avoid_rects: Array[Rect2] = []
	var ban_rect := Rect2()
	if _blueprint_open:
		var bp_rect: Rect2 = _get_blueprint_avoid_rect(vp_sz, BLUEPRINT_BARK_PAD_PX)
		if bp_rect.size.x > 0.0 and bp_rect.size.y > 0.0:
			avoid_rects.append(bp_rect)
	if _boss_banner_open:
		ban_rect = get_boss_banner_rect(BOSS_BANNER_BARK_PAD_PX)
		if ban_rect.size.x > 0.0 and ban_rect.size.y > 0.0:
			avoid_rects.append(ban_rect)
	var d3_v: Variant = _m.get("diorama_3d") if (is_instance_valid(_m) and _m is Node) else null
	if is_instance_valid(d3_v) and d3_v.has_method("get_active_interact_prompt_rect"):
		var ip_rect: Rect2 = d3_v.call("get_active_interact_prompt_rect") as Rect2
		if ip_rect.size.x > 0.0 and ip_rect.size.y > 0.0:
			avoid_rects.append(ip_rect.grow(6.0))
	var has_avoid: bool = not avoid_rects.is_empty()
	var prefer_banner_sides: bool = _boss_banner_open and ban_rect.size.x > 0.0 and ban_rect.size.y > 0.0
	var side_hud_rects: Array[Rect2] = []
	if prefer_banner_sides:
		side_hud_rects = _get_hud_side_avoid_rects(vp_sz, BOSS_BANNER_BARK_PAD_PX)
	var has_vp: bool = is_instance_valid(vp) and vp is Viewport
	var canvas_xf: Transform2D = vp.get_canvas_transform() if has_vp else Transform2D.IDENTITY
	var lerp_alpha: float = 1.0 if anim_dt <= 0.0 else (1.0 - exp(-BARK_SMOOTH_RATE * anim_dt))

	var items: Array[Dictionary] = []
	for slot: _BarkSlot in _bark_slots:
		if not slot.active:
			continue

		_snapshot_entity_position(slot, cam3d, false)

		var anchor_sp := Vector2.ZERO
		if cam3d != null:
			var p3: Vector3 = slot.world_pos_3d + Vector3(0.0, slot.head_height_3d, 0.0)
			if cam3d.is_position_behind(p3):
				slot.root.visible = false
				continue
			anchor_sp = cam3d.unproject_position(p3)
			# Lift cleanly above micro-HUD HP bar (and OVERSEER plate for bosses/Kael).
			anchor_sp.y -= 42.0 if slot.is_overseer else 18.0
		else:
			anchor_sp = canvas_xf * slot.world_pos_2d
			anchor_sp.y -= 38.0 if slot.is_overseer else 26.0

		if not anchor_sp.is_finite():
			slot.root.visible = false
			continue

		var wrap_w: float = BARK_MAX_PILL_W - float(BARK_PAD_X * 2) - 6.0
		var min_sz: Vector2 = slot.pill_panel.get_combined_minimum_size()
		if min_sz.x > BARK_MAX_PILL_W and slot.body_rtl.autowrap_mode == TextServer.AUTOWRAP_OFF:
			slot.body_rtl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			slot.body_rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			slot.body_rtl.custom_minimum_size = Vector2(wrap_w, 0.0)
			slot.body_rtl.size = Vector2(wrap_w, 0.0)
			slot.pill_panel.size = Vector2(BARK_MAX_PILL_W, 0.0)
			min_sz = slot.pill_panel.get_combined_minimum_size()
		if slot.body_rtl.autowrap_mode != TextServer.AUTOWRAP_OFF and slot.body_rtl.size.x < wrap_w - 1.0:
			slot.body_rtl.size = Vector2(wrap_w, slot.body_rtl.size.y)
			slot.pill_panel.size = Vector2(BARK_MAX_PILL_W, 0.0)
			min_sz = slot.pill_panel.get_combined_minimum_size()
		var pill_w: float = min_sz.x if min_sz.x >= 16.0 else slot.fallback_size.x
		var pill_h: float = min_sz.y if min_sz.y >= 12.0 else slot.fallback_size.y
		pill_w = clampf(pill_w, 40.0, BARK_MAX_PILL_W)
		var total_h: float = pill_h + BARK_POINTER_H

		var target_pos := Vector2(anchor_sp.x - pill_w * 0.5, anchor_sp.y - total_h)
		var max_x: float = maxf(BARK_MARGIN_X, vp_sz.x - pill_w - BARK_MARGIN_X)
		var max_y: float = maxf(min_y, vp_sz.y - total_h - BARK_MARGIN_BOTTOM)
		target_pos.x = clampf(target_pos.x, BARK_MARGIN_X, max_x)
		target_pos.y = clampf(target_pos.y, min_y, max_y)
		var pill_sz := Vector2(pill_w, total_h)
		var t_pushed: bool = false
		if has_avoid:
			var t_push: Dictionary = (
				_push_rect_outside_avoids_prefer_sides(target_pos, pill_sz, safe_rect, avoid_rects, ban_rect, side_hud_rects)
				if prefer_banner_sides
				else _push_rect_outside_avoids(target_pos, pill_sz, safe_rect, avoid_rects)
			)
			if bool(t_push["fits"]):
				target_pos = t_push["pos"] as Vector2
				t_pushed = bool(t_push["moved"])
				if slot.has_screen_pos and _rect_intersects_any(Rect2(slot.smooth_pos, pill_sz), avoid_rects):
					slot.smooth_pos = target_pos

		if not slot.has_screen_pos:
			slot.smooth_pos = target_pos
			slot.has_screen_pos = true
		else:
			slot.smooth_pos = slot.smooth_pos.lerp(target_pos, lerp_alpha)

		items.append({
			"slot": slot,
			"x": slot.smooth_pos.x,
			"y": slot.smooth_pos.y,
			"w": pill_w,
			"h": total_h,
			"pill_h": pill_h,
			"anchor_x": anchor_sp.x,
			"max_y": max_y,
			"pushed": t_pushed,
		})

	# Sort bottom-most first so simultaneous stacked barks push neatly upward without overlapping.
	if items.size() > 1:
		items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ay: float = float(a["y"])
			var by: float = float(b["y"])
			if absf(ay - by) > 0.5:
				return ay > by
			var sa: _BarkSlot = a["slot"] as _BarkSlot
			var sb: _BarkSlot = b["slot"] as _BarkSlot
			return sa.seq_id > sb.seq_id
		)
		for i: int in range(items.size()):
			var cur: Dictionary = items[i]
			var cx: float = float(cur["x"])
			var cy: float = float(cur["y"])
			var cw: float = float(cur["w"])
			var ch: float = float(cur["h"])
			for j: int in range(i):
				var below: Dictionary = items[j]
				var bx: float = float(below["x"])
				var by: float = float(below["y"])
				var bw: float = float(below["w"])
				var bh: float = float(below["h"])
				var horiz_overlap: bool = (cx < bx + bw + BARK_STACK_PAD_X) and (bx < cx + cw + BARK_STACK_PAD_X)
				if horiz_overlap and (cy + ch + BARK_STACK_GAP_Y > by) and (cy < by + bh + BARK_STACK_GAP_Y):
					cy = by - ch - BARK_STACK_GAP_Y
			cur["y"] = cy

		# Clamp back inside top margin and nudge downward only if stacking hit the top edge.
		for i: int in range(items.size() - 1, -1, -1):
			var cur2: Dictionary = items[i]
			var cy2: float = clampf(float(cur2["y"]), min_y, float(cur2["max_y"]))
			var cx2: float = float(cur2["x"])
			var cw2: float = float(cur2["w"])
			var ch2: float = float(cur2["h"])
			for j: int in range(items.size() - 1, i, -1):
				var above: Dictionary = items[j]
				var ax: float = float(above["x"])
				var ay: float = float(above["y"])
				var aw: float = float(above["w"])
				var ah: float = float(above["h"])
				var horiz_overlap2: bool = (cx2 < ax + aw + BARK_STACK_PAD_X) and (ax < cx2 + cw2 + BARK_STACK_PAD_X)
				if horiz_overlap2 and (cy2 < ay + ah + BARK_STACK_GAP_Y):
					cy2 = minf(float(cur2["max_y"]), ay + ah + BARK_STACK_GAP_Y)
			cur2["y"] = cy2

	for item: Dictionary in items:
		var slot: _BarkSlot = item["slot"] as _BarkSlot
		var px: float = float(item["x"])
		var py: float = float(item["y"])
		var pw: float = float(item["w"])
		var total_h: float = float(item["h"])
		var pill_h: float = float(item["pill_h"])
		var anchor_x: float = float(item["anchor_x"])

		var was_pushed: bool = bool(item["pushed"])
		if has_avoid:
			var f_push: Dictionary = (
				_push_rect_outside_avoids_prefer_sides(Vector2(px, py), Vector2(pw, total_h), safe_rect, avoid_rects, ban_rect, side_hud_rects)
				if prefer_banner_sides
				else _push_rect_outside_avoids(Vector2(px, py), Vector2(pw, total_h), safe_rect, avoid_rects)
			)
			if not bool(f_push["fits"]):
				slot.root.visible = false
				continue
			var fp: Vector2 = f_push["pos"] as Vector2
			px = fp.x
			py = fp.y
			was_pushed = was_pushed or bool(f_push["moved"])
			if was_pushed and _rect_intersects_any(Rect2(slot.smooth_pos, Vector2(pw, total_h)), avoid_rects):
				slot.smooth_pos = fp

		var jitter := Vector2.ZERO
		if slot.tone == "panic" and slot.elapsed < BARK_PANIC_JITTER_SEC:
			var decay: float = 1.0 - (slot.elapsed / BARK_PANIC_JITTER_SEC)
			var amp: float = 2.6 * decay
			jitter = Vector2(sin(slot.elapsed * 95.0), cos(slot.elapsed * 123.0)) * amp
			var jit_rect := Rect2(Vector2(px, py) + jitter, Vector2(pw, total_h))
			if has_avoid and (_rect_intersects_any(jit_rect, avoid_rects) or (prefer_banner_sides and was_pushed and _rect_intersects_any(jit_rect, side_hud_rects))):
				jitter = Vector2.ZERO

		var dur: float = maxf(0.001, slot.duration)
		var pop_in: float = minf(BARK_POP_IN_SEC, dur * 0.25)
		var fade_out: float = minf(BARK_FADE_OUT_SEC, dur * 0.35)
		var rem: float = maxf(0.0, dur - slot.elapsed)

		var alpha: float = 1.0
		var sc: float = 1.0
		if pop_in > 0.0 and slot.elapsed < pop_in:
			var u: float = clampf(slot.elapsed / pop_in, 0.0, 1.0)
			var ease_out: float = 1.0 - pow(1.0 - u, 3.0)
			if slot.is_replace:
				alpha = lerpf(maxf(0.75, slot.prev_alpha), 1.0, ease_out)
				sc = lerpf(0.93, 1.0, ease_out)
			else:
				alpha = ease_out
				sc = lerpf(0.86, 1.0, ease_out)
		if fade_out > 0.0 and rem < fade_out:
			alpha *= clampf(rem / fade_out, 0.0, 1.0)

		slot.pill_panel.position = Vector2.ZERO
		slot.pill_panel.size = Vector2(pw, pill_h)

		var ptr_w: float = BARK_POINTER_HALF_W * 2.0 + 4.0
		var ptr_center_x: float = clampf(anchor_x - px, 14.0, maxf(14.0, pw - 14.0))
		slot.pointer_x = ptr_center_x
		var want_ptr: bool = not was_pushed
		if slot.show_pointer != want_ptr:
			slot.show_pointer = want_ptr
			slot.pointer_ctrl.queue_redraw()
		slot.pointer_ctrl.position = Vector2(ptr_center_x - ptr_w * 0.5, pill_h - 0.5)
		slot.pointer_ctrl.size = Vector2(ptr_w, BARK_POINTER_H + 4.0)

		slot.root.size = Vector2(pw, total_h)
		slot.root.pivot_offset = Vector2(ptr_center_x, total_h)
		slot.root.position = Vector2(px, py) + jitter
		slot.root.scale = Vector2(sc, sc)
		slot.root.modulate = Color(1.0, 1.0, 1.0, alpha)
		slot.root.visible = true
