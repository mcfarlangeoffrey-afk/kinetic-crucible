extends RefCounted
class_name TitleScreenUI

## AAA Steam Key-Art & Live 3D Hero Showcase Title Screen for Kinetic Crucible (Godot 4.7)

const TITLE_BACKDROP_PATH: String = "res://art/ui/title_foundry_backdrop.png"
const TITLE_VIDEO_PATH: String = "res://art/ui/title_foundry_loop.ogv"
const TITLE_PLAQUE_PATH: String = "res://art/ui/title_banner_plaque.png"
static var _title_backdrop_tex: Texture2D = null
static var _title_backdrop_checked: bool = false
static var _title_plaque_tex: Texture2D = null
static var _title_plaque_checked: bool = false
static var _title_video_stream: VideoStream = null
static var _title_video_checked: bool = false

static func _get_title_backdrop_tex() -> Texture2D:
	if not _title_backdrop_checked:
		_title_backdrop_checked = true
		if ResourceLoader.exists(TITLE_BACKDROP_PATH):
			var loaded: Resource = ResourceLoader.load(TITLE_BACKDROP_PATH)
			if loaded is Texture2D:
				_title_backdrop_tex = loaded as Texture2D
	return _title_backdrop_tex

static func _get_title_plaque_tex() -> Texture2D:
	if not _title_plaque_checked:
		_title_plaque_checked = true
		if ResourceLoader.exists(TITLE_PLAQUE_PATH):
			var loaded: Resource = ResourceLoader.load(TITLE_PLAQUE_PATH)
			if loaded is Texture2D:
				_title_plaque_tex = loaded as Texture2D
	return _title_plaque_tex

static func _get_title_video_stream() -> VideoStream:
	if not _title_video_checked:
		_title_video_checked = true
		if ResourceLoader.exists(TITLE_VIDEO_PATH):
			var loaded: Resource = ResourceLoader.load(TITLE_VIDEO_PATH)
			if loaded is VideoStream:
				_title_video_stream = loaded as VideoStream
	return _title_video_stream

static func _strip_ui_emoji(s: String) -> String:
	var out: String = ""
	for i in range(s.length()):
		var cp: int = s.unicode_at(i)
		if cp >= 0x2600 and not (cp in [0x2726, 0x25C7, 0x25C6, 0x00B7, 0x2014, 0x2039, 0x203A]):
			continue
		out += s[i]
	return out.strip_edges()

static func _make_btn_style(border: Color, bg: Color, border_w: int = 2) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.border_width_left = border_w
	sb.border_width_right = border_w
	sb.border_width_top = border_w
	sb.border_width_bottom = border_w
	sb.corner_radius_top_left = 7
	sb.corner_radius_top_right = 7
	sb.corner_radius_bottom_left = 7
	sb.corner_radius_bottom_right = 7
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 6
	return sb

static func _style_title_btn(btn: Button, border: Color, bg: Color, text_col: Color) -> void:
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_color_override("font_color", text_col)
	btn.add_theme_color_override("font_hover_color", Color("#fef9c3"))
	btn.add_theme_color_override("font_outline_color", Color("#090d16"))
	btn.add_theme_constant_override("outline_size", 3)
	btn.add_theme_stylebox_override("normal", _make_btn_style(border, bg, 2))
	btn.add_theme_stylebox_override("hover", _make_btn_style(border.lightened(0.32), bg.lightened(0.14), 2))
	btn.add_theme_stylebox_override("pressed", _make_btn_style(Color("#fef08a"), bg.darkened(0.18), 2))

static func _disable_subviewports_recursive(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is VideoStreamPlayer:
		var vsp := node as VideoStreamPlayer
		vsp.stop()
		vsp.stream = null
		vsp.process_mode = Node.PROCESS_MODE_DISABLED
		vsp.set_process(false)
		vsp.set_physics_process(false)
	if node is SubViewportContainer:
		(node as SubViewportContainer).stretch = false
	if node is SubViewport:
		var sv := node as SubViewport
		sv.render_target_update_mode = SubViewport.UPDATE_DISABLED
		sv.msaa_3d = Viewport.MSAA_DISABLED
		sv.size = Vector2i(2, 2)
		sv.process_mode = Node.PROCESS_MODE_DISABLED
		sv.set_process(false)
		sv.set_physics_process(false)
		if "showcase_spin" in sv:
			sv.set("showcase_spin", false)
	for c in node.get_children():
		_disable_subviewports_recursive(c)

static func cleanup(container: Node) -> void:
	if container == null or not is_instance_valid(container):
		return
	for ch in container.get_children():
		if ch is GothicFrameOverlay:
			continue
		_disable_subviewports_recursive(ch)
		container.remove_child(ch)
		ch.queue_free()

static func _wire_title_btn_audio(btn: BaseButton, sfx_ref: AudioFX, click_cue: String = "ui_click", click_db: float = -8.0) -> void:
	if btn == null or sfx_ref == null:
		return
	btn.mouse_entered.connect(func():
		if is_instance_valid(sfx_ref):
			sfx_ref.play("ui_hover", -14.0)
	)
	if click_cue != "":
		btn.pressed.connect(func():
			if is_instance_valid(sfx_ref):
				sfx_ref.play(click_cue, click_db)
		)

static func build_title_overlay(
	container: PanelContainer,
	has_save: bool,
	hero_data: Dictionary,
	on_continue: Callable,
	on_new_run: Callable,
	on_pick_hero: Callable,
	crest_tex: Texture2D = null,
	hero_model_key: String = "hero_knight",
	ember_tex: Texture2D = null,
	on_puzzle_trial: Callable = Callable(),
	on_cycle_hero: Callable = Callable(),
	on_sandbox: Callable = Callable(),
	on_map_maker: Callable = Callable(),
	sfx_ref: AudioFX = null,
	on_custom_maps: Callable = Callable(),
	reduced_motion: bool = false,
	display_font: Font = null,
	live_vista_active: bool = false
) -> void:
	cleanup(container)
	if sfx_ref != null and is_instance_valid(sfx_ref):
		sfx_ref.set_music_state("TITLE", 0.0)

	var root := Control.new()
	root.custom_minimum_size = Vector2(416, 656) if live_vista_active else Vector2(860, 480)
	root.clip_contents = true
	container.add_child(root)

	# Atmospheric painted Foundry backdrop behind living video loop, embers & crest (subtly dimmed in live-3D left dock, full fallback in 2D/headless).
	var backdrop_tex: Texture2D = _get_title_backdrop_tex()
	if backdrop_tex != null:
		var bg_rect := TextureRect.new()
		bg_rect.name = "TitleFoundryBackdrop"
		bg_rect.texture = backdrop_tex
		bg_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		if live_vista_active:
			bg_rect.modulate = Color(0.90, 0.80, 0.68, 0.22)
		bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(bg_rect)
	var vsp := VideoStreamPlayer.new()
	vsp.name = "TitleFoundryVideoBackdrop"
	vsp.set_anchors_preset(Control.PRESET_FULL_RECT)
	vsp.expand = true
	vsp.loop = true
	vsp.volume_db = -80.0
	if live_vista_active:
		vsp.modulate = Color(1.0, 0.94, 0.86, 0.14)
	vsp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not reduced_motion and DisplayServer.get_name() != "headless":
		var vid_stream: VideoStream = _get_title_video_stream()
		if vid_stream != null:
			vsp.stream = vid_stream
			vsp.autoplay = true
	else:
		vsp.visible = false
	root.add_child(vsp)
	if vsp.stream != null and vsp.is_inside_tree():
		vsp.play()
	if backdrop_tex != null or vsp.stream != null:
		var bg_scrim := ColorRect.new()
		bg_scrim.name = "TitleFoundryScrim"
		bg_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg_scrim.color = Color(0.016, 0.012, 0.020, 0.34 if live_vista_active else 0.14)
		bg_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(bg_scrim)

	# Subtle floating golden ambient embers drifting upward across the Title Screen backdrop!
	var embers := CPUParticles2D.new()
	embers.position = Vector2(208.0, 668.0) if live_vista_active else Vector2(430.0, 465.0)
	if ember_tex != null:
		embers.texture = ember_tex
	embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	embers.emission_rect_extents = Vector2(198.0, 18.0) if live_vista_active else Vector2(420.0, 24.0)
	embers.amount = 18 if live_vista_active else 28
	embers.lifetime = 4.5
	embers.preprocess = 2.5
	embers.direction = Vector2(0.08, -1.0)
	embers.spread = 22.0
	embers.gravity = Vector2(0.0, -8.0)
	embers.initial_velocity_min = 24.0
	embers.initial_velocity_max = 58.0
	embers.scale_amount_min = 0.22
	embers.scale_amount_max = 0.52
	embers.color = Color(1.0, 0.74, 0.26, 0.50 if live_vista_active else 0.58)
	embers.visible = not reduced_motion
	embers.emitting = not reduced_motion
	root.add_child(embers)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 9 if live_vista_active else 22
	vbox.offset_right = -9 if live_vista_active else -22
	vbox.offset_top = 10 if live_vista_active else 18
	vbox.offset_bottom = -8 if live_vista_active else -18
	var vista_sep: int = 8 if has_save else 10
	vbox.add_theme_constant_override("separation", vista_sep if live_vista_active else 7)
	root.add_child(vbox)

	# 1) Dramatic Gilded Crucible Key-Art Crest Banner + Sculpted Forged-Iron Plaque
	var banner_panel := PanelContainer.new()
	var vista_banner_h: int = 114 if has_save else 122
	banner_panel.custom_minimum_size = Vector2(0, vista_banner_h if live_vista_active else 124)
	var ban_sb := _make_btn_style(Color(0.62, 0.46, 0.22, 0.52), Color(0.02, 0.02, 0.035, 0.46), 1)
	ban_sb.content_margin_left = 4
	ban_sb.content_margin_right = 4
	ban_sb.content_margin_top = 4
	ban_sb.content_margin_bottom = 4
	banner_panel.add_theme_stylebox_override("panel", ban_sb)
	var banner_clip := Control.new()
	banner_clip.custom_minimum_size = Vector2(0, (vista_banner_h - 10) if live_vista_active else 114)
	banner_clip.clip_contents = true
	banner_panel.add_child(banner_clip)

	if crest_tex != null:
		var crest_rect := TextureRect.new()
		crest_rect.texture = crest_tex
		crest_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		crest_rect.offset_top = -14
		crest_rect.offset_bottom = 14
		crest_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crest_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		crest_rect.modulate = Color(1.0, 0.94, 0.84, 0.78)
		var add_mat := CanvasItemMaterial.new()
		add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		crest_rect.material = add_mat
		crest_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner_clip.add_child(crest_rect)
		# Soft central dark vignette behind lettering so gold typography stays effortlessly legible over the glowing crest
		var scrim := ColorRect.new()
		scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
		scrim.color = Color(0.02, 0.02, 0.04, 0.24)
		scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner_clip.add_child(scrim)

	var plaque_tex: Texture2D = _get_title_plaque_tex()
	if plaque_tex != null:
		var plaque_rect := TextureRect.new()
		plaque_rect.name = "TitleBannerPlaque"
		plaque_rect.texture = plaque_tex
		plaque_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		plaque_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		plaque_rect.offset_left = -18 if live_vista_active else -28
		plaque_rect.offset_right = 18 if live_vista_active else 28
		plaque_rect.offset_top = -10
		plaque_rect.offset_bottom = 10
		plaque_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		plaque_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		plaque_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner_clip.add_child(plaque_rect)

	var title_box := VBoxContainer.new()
	title_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_theme_constant_override("separation", 3)
	banner_clip.add_child(title_box)

	var title := Label.new()
	title.text = "KINETIC CRUCIBLE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 27 if live_vista_active else 35)
	if display_font != null:
		title.add_theme_font_override("font", display_font)
	title.add_theme_color_override("font_color", Color("#fef0c7"))
	title.add_theme_color_override("font_outline_color", Color("#090b10"))
	title.add_theme_constant_override("outline_size", 6 if live_vista_active else 7)
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.90))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title_box.add_child(title)

	var sub := Label.new()
	sub.text = "WHAT SLEEPS BENEATH THE KILNS MUST NEVER REACH THE SKY" if live_vista_active else "ARMIES DIED AT THE GATE  ·  WHAT SLEEPS BENEATH THE KILNS MUST NEVER REACH THE SKY"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if live_vista_active else TextServer.AUTOWRAP_OFF
	sub.add_theme_font_size_override("font_size", 9 if live_vista_active else 11)
	sub.add_theme_color_override("font_color", Color("#e6be6c"))
	sub.add_theme_color_override("font_outline_color", Color("#090b10"))
	sub.add_theme_constant_override("outline_size", 3 if live_vista_active else 4)
	title_box.add_child(sub)
	vbox.add_child(banner_panel)

	# 2) Showcase & Action Deck: Left-docked vertical obsidian column when live-3D vista active; wide split fallback otherwise.
	var body_box: BoxContainer
	if live_vista_active:
		var dock_vb := VBoxContainer.new()
		dock_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
		dock_vb.add_theme_constant_override("separation", vista_sep)
		vbox.add_child(dock_vb)
		body_box = dock_vb
	else:
		var split := HBoxContainer.new()
		split.size_flags_vertical = Control.SIZE_EXPAND_FILL
		split.add_theme_constant_override("separation", 18)
		vbox.add_child(split)
		body_box = split

	# Live 3D Rotating Hero Pedestal Card (compact horizontal row inside left dock, tall studio card in fallback)
	var hero_card := PanelContainer.new()
	var vista_hero_h: int = 180 if has_save else 184
	hero_card.custom_minimum_size = Vector2(0, vista_hero_h) if live_vista_active else Vector2(302, 240)
	var hc_sb := _make_btn_style(Color(0.71, 0.48, 0.19, 0.84) if live_vista_active else Color("#b4782c"), Color(0.028, 0.032, 0.052, 0.60) if live_vista_active else Color(0.035, 0.042, 0.072, 0.62), 2)
	if live_vista_active:
		hc_sb.content_margin_left = 7
		hc_sb.content_margin_right = 7
		hc_sb.content_margin_top = 8
		hc_sb.content_margin_bottom = 8
	hero_card.add_theme_stylebox_override("panel", hc_sb)

	var sv_wrap := CenterContainer.new()
	var svc := SubViewportContainer.new()
	svc.name = "TitleHeroShowcaseContainer"
	svc.custom_minimum_size = Vector2(168, 160) if live_vista_active else Vector2(252, 178)
	svc.stretch = true
	var rig := CharacterRig3D.new()
	rig.name = "TitleHeroShowcaseRig"
	rig.setup("HERO", 352 if live_vista_active else 448, hero_model_key, str(hero_data.get("id", "crag_forge")))
	rig.msaa_3d = Viewport.MSAA_4X
	rig.set_lantern_lit(true)
	rig.showcase_spin = not reduced_motion
	rig.enable_showcase_dais()
	svc.add_child(rig)
	sv_wrap.add_child(svc)

	var gender_s: String = str(hero_data.get("gender", "MALE")).to_upper()
	var g_col: Color = Color("#e8b4d0") if gender_s == "FEMALE" else Color("#93c5fd")
	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	name_row.add_theme_constant_override("separation", 5 if live_vista_active else 8)
	if on_cycle_hero.is_valid():
		var b_prev := Button.new()
		b_prev.text = "‹"
		b_prev.add_theme_font_size_override("font_size", 14)
		GothicFrameOverlay.style_forged_button(b_prev, "iron", Color(1.0, 0.94, 0.82), Color("#fde68a"), Color("#fef9c3"), 6 if live_vista_active else 8, 2)
		b_prev.pressed.connect(func(): on_cycle_hero.call(-1))
		_wire_title_btn_audio(b_prev, sfx_ref, "ui_tab", -8.0)
		name_row.add_child(b_prev)
	var h_name := Label.new()
	h_name.text = "◆ %s ◆" % str(hero_data.get("heroName", "Kaelen")) if live_vista_active else "◆  %s  ◆" % str(hero_data.get("heroName", "Kaelen"))
	h_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h_name.add_theme_font_size_override("font_size", 13 if live_vista_active else 14)
	if display_font != null:
		h_name.add_theme_font_override("font", display_font)
	h_name.add_theme_color_override("font_color", Color("#f7df9e"))
	h_name.add_theme_color_override("font_outline_color", Color("#090d16"))
	h_name.add_theme_constant_override("outline_size", 3)
	name_row.add_child(h_name)
	if on_cycle_hero.is_valid():
		var b_next := Button.new()
		b_next.text = "›"
		b_next.add_theme_font_size_override("font_size", 14)
		GothicFrameOverlay.style_forged_button(b_next, "iron", Color(1.0, 0.94, 0.82), Color("#fde68a"), Color("#fef9c3"), 6 if live_vista_active else 8, 2)
		b_next.pressed.connect(func(): on_cycle_hero.call(1))
		_wire_title_btn_audio(b_next, sfx_ref, "ui_tab", -8.0)
		name_row.add_child(b_next)

	var arch_lbl := Label.new()
	arch_lbl.text = ("%s · %s" if live_vista_active else "%s  ·  %s") % ["Female" if gender_s == "FEMALE" else "Male", str(hero_data.get("title", "Sun-Sworn Duelist"))]
	arch_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arch_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if live_vista_active else TextServer.AUTOWRAP_OFF
	arch_lbl.add_theme_font_size_override("font_size", 10 if live_vista_active else 11)
	arch_lbl.add_theme_color_override("font_color", g_col)

	var hid_t: String = str(hero_data.get("id", "crag_forge"))
	var prof_t: Dictionary = AbilitySystem.get_hero_combat_profile(hid_t)
	var stats_t: Dictionary = hero_data.get("stats", {})
	var str_t: int = int(stats_t.get("str", int(prof_t.get("base_str", 3))))
	var stat_lbl := Label.new()
	stat_lbl.text = "HP %d · ARM %d · STR %d · FOC %d" % [
		int(prof_t.get("max_hp", 36)),
		int(prof_t.get("armor", 2)),
		str_t,
		int(round(float(prof_t.get("focus_max", 100.0)))),
	]
	stat_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stat_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if live_vista_active else TextServer.AUTOWRAP_OFF
	stat_lbl.add_theme_font_size_override("font_size", 10 if live_vista_active else 11)
	stat_lbl.add_theme_color_override("font_color", Color("#7dd3fc"))
	var kit_lbl := Label.new()
	kit_lbl.text = "LMB %s · E Kick · Spc %s" % [
		str(prof_t.get("lmb_label", "Cleave")),
		str(prof_t.get("space_label", "Jump")),
	] if live_vista_active else "LMB %s · E Kick/Act · Spc %s" % [
		str(prof_t.get("lmb_label", "Cleave")),
		str(prof_t.get("space_label", "Jump")),
	]
	kit_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kit_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if live_vista_active else TextServer.AUTOWRAP_OFF
	kit_lbl.add_theme_font_size_override("font_size", 9 if live_vista_active else 10)
	kit_lbl.add_theme_color_override("font_color", Color("#fde68a"))

	if live_vista_active:
		var hc_hb := HBoxContainer.new()
		hc_hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hc_hb.add_theme_constant_override("separation", 6)
		hc_hb.add_child(sv_wrap)
		var hc_info := VBoxContainer.new()
		hc_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hc_info.alignment = BoxContainer.ALIGNMENT_CENTER
		hc_info.add_theme_constant_override("separation", 5)
		hc_info.add_child(name_row)
		hc_info.add_child(arch_lbl)
		hc_info.add_child(stat_lbl)
		hc_info.add_child(kit_lbl)
		hc_hb.add_child(hc_info)
		hero_card.add_child(hc_hb)
	else:
		var hc_vb := VBoxContainer.new()
		hc_vb.alignment = BoxContainer.ALIGNMENT_CENTER
		hc_vb.add_theme_constant_override("separation", 3)
		hc_vb.add_child(sv_wrap)
		hc_vb.add_child(name_row)
		hc_vb.add_child(arch_lbl)
		hc_vb.add_child(stat_lbl)
		hc_vb.add_child(kit_lbl)
		hero_card.add_child(hc_vb)
	body_box.add_child(hero_card)

	# Action Deck & Hero Quirk Dossier
	var right_vb := VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if live_vista_active:
		right_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vb.alignment = BoxContainer.ALIGNMENT_BEGIN if live_vista_active else BoxContainer.ALIGNMENT_CENTER
	right_vb.add_theme_constant_override("separation", vista_sep if live_vista_active else 7)
	body_box.add_child(right_vb)

	var passive: Dictionary = AbilitySystem.get_hero_passive(hid_t)
	var dossier_row := HBoxContainer.new()
	dossier_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dossier_row.add_theme_constant_override("separation", 12)
	if live_vista_active:
		dossier_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var lore_card := PanelContainer.new()
	lore_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lore_sb := _make_btn_style(Color(0.58, 0.44, 0.22, 0.55), Color(0.022, 0.018, 0.028, 0.62) if live_vista_active else Color(0.025, 0.022, 0.032, 0.68), 1)
	if live_vista_active:
		lore_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		lore_card.custom_minimum_size = Vector2(0, 82)
		lore_sb.content_margin_left = 12
		lore_sb.content_margin_right = 12
		lore_sb.content_margin_top = 8
		lore_sb.content_margin_bottom = 8
	lore_card.add_theme_stylebox_override("panel", lore_sb)
	var lore_lbl := Label.new()
	lore_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if live_vista_active:
		lore_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		lore_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var passive_icon_s: String = _strip_ui_emoji(str(passive.get("icon", "✦")))
	if passive_icon_s == "":
		passive_icon_s = "✦"
	lore_lbl.text = "%s %s: %s" % [
		passive_icon_s,
		str(prof_t.get("quirk_name", passive.get("name", "Crucible Discipline"))),
		str(prof_t.get("quirk_desc", passive.get("desc", "Master momentum, elevation, and elemental chain reactions."))),
	]
	lore_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lore_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	lore_lbl.add_theme_font_size_override("font_size", 11 if live_vista_active else 12)
	lore_lbl.add_theme_color_override("font_color", Color("#ece3d2"))
	lore_card.add_child(lore_lbl)
	dossier_row.add_child(lore_card)
	right_vb.add_child(dossier_row)

	var vista_btn_h: int = 40 if has_save else 44
	if has_save:
		var b_cont := Button.new()
		b_cont.custom_minimum_size = Vector2(0, 40 if live_vista_active else 38)
		b_cont.text = "◆  Continue Saved Run" if live_vista_active else "◆   Continue Saved Crucible Run"
		b_cont.add_theme_font_size_override("font_size", 13 if live_vista_active else 14)
		GothicFrameOverlay.style_forged_button(b_cont, "iron", Color(0.82, 1.0, 0.88), Color("#bbf7d0"), Color("#ecfdf5"), 12 if live_vista_active else 14, 6 if live_vista_active else 7)
		b_cont.pressed.connect(on_continue)
		_wire_title_btn_audio(b_cont, sfx_ref, "ui_confirm", -6.5)
		right_vb.add_child(b_cont)

	var b_new := Button.new()
	b_new.custom_minimum_size = Vector2(0, (52 if has_save else 56) if live_vista_active else 48)
	b_new.text = "Descend into the Crucible"
	b_new.add_theme_font_size_override("font_size", 16 if live_vista_active else 17)
	if display_font != null:
		b_new.add_theme_font_override("font", display_font)
	GothicFrameOverlay.style_forged_button(b_new, "ember", Color.WHITE, Color("#fef0c7"), Color("#ffffff"), 16 if live_vista_active else 24, 9)
	b_new.pressed.connect(on_new_run)
	_wire_title_btn_audio(b_new, sfx_ref, "ui_confirm", -6.0)
	right_vb.add_child(b_new)

	if on_sandbox.is_valid() or on_map_maker.is_valid() or on_custom_maps.is_valid():
		var lab_count: int = (1 if on_sandbox.is_valid() else 0) + (1 if on_map_maker.is_valid() else 0) + (1 if on_custom_maps.is_valid() else 0)
		var is_three_lab: bool = lab_count >= 3
		var lab_font_sz: int = (11 if live_vista_active else 12) if is_three_lab else 13
		var lab_mh: int = (4 if live_vista_active else 8) if is_three_lab else 14
		var lab_row := HBoxContainer.new()
		lab_row.add_theme_constant_override("separation", 5 if live_vista_active else (6 if is_three_lab else 10))
		if on_sandbox.is_valid():
			var b_sb := Button.new()
			b_sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_sb.custom_minimum_size = Vector2(0, vista_btn_h if live_vista_active else 38)
			b_sb.text = "Proving Grounds" if is_three_lab else "Proving Grounds · Sandbox"
			b_sb.tooltip_text = "Proving Grounds · Sandbox"
			b_sb.add_theme_font_size_override("font_size", lab_font_sz)
			GothicFrameOverlay.style_forged_button(b_sb, "iron", Color(0.84, 0.94, 1.0), Color("#dbeafe"), Color("#fef0c7"), lab_mh, 6)
			b_sb.pressed.connect(on_sandbox)
			_wire_title_btn_audio(b_sb, sfx_ref, "ui_click", -8.0)
			lab_row.add_child(b_sb)
		if on_map_maker.is_valid():
			var b_mm := Button.new()
			b_mm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_mm.custom_minimum_size = Vector2(0, vista_btn_h if live_vista_active else 38)
			b_mm.text = "Map Studio" if is_three_lab else "Map Studio · Curated Maker"
			b_mm.tooltip_text = "Map Studio · Curated Maker"
			b_mm.add_theme_font_size_override("font_size", lab_font_sz)
			GothicFrameOverlay.style_forged_button(b_mm, "iron", Color(1.0, 0.92, 0.80), Color("#f7df9e"), Color("#fef9c3"), lab_mh, 6)
			b_mm.pressed.connect(on_map_maker)
			_wire_title_btn_audio(b_mm, sfx_ref, "ui_click", -8.0)
			lab_row.add_child(b_mm)
		if on_custom_maps.is_valid():
			var b_cm := Button.new()
			b_cm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_cm.custom_minimum_size = Vector2(0, vista_btn_h if live_vista_active else 38)
			b_cm.text = "Custom Maps"
			b_cm.tooltip_text = "Browse, Play & Import Custom / Curated Maps"
			b_cm.add_theme_font_size_override("font_size", lab_font_sz)
			GothicFrameOverlay.style_forged_button(b_cm, "iron", Color(0.80, 0.98, 0.94), Color("#ccfbf1"), Color("#fef9c3"), lab_mh, 6)
			b_cm.pressed.connect(on_custom_maps)
			_wire_title_btn_audio(b_cm, sfx_ref, "ui_click", -8.0)
			lab_row.add_child(b_cm)
		right_vb.add_child(lab_row)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 8 if live_vista_active else 10)
	right_vb.add_child(sub_row)

	var b_hero := Button.new()
	b_hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_hero.custom_minimum_size = Vector2(0, vista_btn_h if live_vista_active else 38)
	b_hero.text = "Choose Hero (4)"
	b_hero.add_theme_font_size_override("font_size", 12 if live_vista_active else 13)
	GothicFrameOverlay.style_forged_button(b_hero, "iron", Color(0.94, 0.95, 0.98), Color("#e2e8f0"), Color("#fef0c7"), 10 if live_vista_active else 12, 6)
	b_hero.pressed.connect(on_pick_hero)
	_wire_title_btn_audio(b_hero, sfx_ref, "ui_tab", -8.0)
	sub_row.add_child(b_hero)

	if on_puzzle_trial.is_valid():
		var b_puz := Button.new()
		b_puz.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_puz.custom_minimum_size = Vector2(0, vista_btn_h if live_vista_active else 38)
		b_puz.text = "Physics Puzzle Trials"
		b_puz.add_theme_font_size_override("font_size", 12 if live_vista_active else 13)
		GothicFrameOverlay.style_forged_button(b_puz, "iron", Color(0.84, 0.93, 1.0), Color("#dbeafe"), Color("#fef0c7"), 10 if live_vista_active else 12, 6)
		b_puz.pressed.connect(on_puzzle_trial)
		_wire_title_btn_audio(b_puz, sfx_ref, "ui_click", -8.0)
		sub_row.add_child(b_puz)

	# 3) Bottom Footer Strip
	var hint := Label.new()
	hint.text = "Fire · Water · Air · Electricity\nConserved Waterfalls & Multi-Turn Momentum · F10 Clip Mode" if live_vista_active else "Fire · Water · Air · Electricity  ·  Conserved Waterfalls & Multi-Turn Momentum  ·  F10 Clip Mode"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if live_vista_active else TextServer.AUTOWRAP_OFF
	hint.add_theme_font_size_override("font_size", 10 if live_vista_active else 11)
	hint.add_theme_color_override("font_color", Color("#94a3b8"))
	vbox.add_child(hint)
