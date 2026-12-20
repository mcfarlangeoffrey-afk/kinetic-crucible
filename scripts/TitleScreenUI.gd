extends RefCounted
class_name TitleScreenUI

## AAA Steam Key-Art & Live 3D Hero Showcase Title Screen for Kinetic Crucible (Godot 4.7)

const TITLE_BACKDROP_PATH: String = "res://art/ui/title_foundry_backdrop.png"
static var _title_backdrop_tex: Texture2D = null
static var _title_backdrop_checked: bool = false

static func _get_title_backdrop_tex() -> Texture2D:
	if not _title_backdrop_checked:
		_title_backdrop_checked = true
		if ResourceLoader.exists(TITLE_BACKDROP_PATH):
			var loaded: Resource = ResourceLoader.load(TITLE_BACKDROP_PATH)
			if loaded is Texture2D:
				_title_backdrop_tex = loaded as Texture2D
	return _title_backdrop_tex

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
	on_custom_maps: Callable = Callable()
) -> void:
	cleanup(container)
	if sfx_ref != null and is_instance_valid(sfx_ref):
		sfx_ref.set_music_state("TITLE", 0.0)

	var root := Control.new()
	root.custom_minimum_size = Vector2(860, 480)
	root.clip_contents = true
	container.add_child(root)

	# Atmospheric painted Foundry backdrop behind embers & key-art crest (graceful fallback if absent).
	var backdrop_tex: Texture2D = _get_title_backdrop_tex()
	if backdrop_tex != null:
		var bg_rect := TextureRect.new()
		bg_rect.name = "TitleFoundryBackdrop"
		bg_rect.texture = backdrop_tex
		bg_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(bg_rect)
		var bg_scrim := ColorRect.new()
		bg_scrim.name = "TitleFoundryScrim"
		bg_scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg_scrim.color = Color(0.02, 0.02, 0.04, 0.16)
		bg_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(bg_scrim)

	# Subtle floating golden ambient embers drifting upward across the Title Screen backdrop!
	var embers := CPUParticles2D.new()
	embers.position = Vector2(430.0, 465.0)
	if ember_tex != null:
		embers.texture = ember_tex
	embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	embers.emission_rect_extents = Vector2(420.0, 24.0)
	embers.amount = 28
	embers.lifetime = 4.5
	embers.preprocess = 2.5
	embers.direction = Vector2(0.08, -1.0)
	embers.spread = 22.0
	embers.gravity = Vector2(0.0, -8.0)
	embers.initial_velocity_min = 24.0
	embers.initial_velocity_max = 58.0
	embers.scale_amount_min = 0.22
	embers.scale_amount_max = 0.52
	embers.color = Color(1.0, 0.74, 0.26, 0.58)
	root.add_child(embers)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.offset_left = 22
	vbox.offset_right = -22
	vbox.offset_top = 18
	vbox.offset_bottom = -18
	vbox.add_theme_constant_override("separation", 7)
	root.add_child(vbox)

	# 1) Dramatic Gilded Crucible Key-Art Crest Banner
	var banner_panel := PanelContainer.new()
	banner_panel.custom_minimum_size = Vector2(0, 120)
	banner_panel.add_theme_stylebox_override("panel", _make_btn_style(Color("#d97706"), Color(0.03, 0.04, 0.07, 0.56), 2))
	var banner_clip := Control.new()
	banner_clip.custom_minimum_size = Vector2(0, 104)
	banner_clip.clip_contents = true
	banner_panel.add_child(banner_clip)

	if crest_tex != null:
		var crest_rect := TextureRect.new()
		crest_rect.texture = crest_tex
		crest_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		crest_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crest_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		crest_rect.modulate = Color(1.0, 0.96, 0.90, 0.92)
		banner_clip.add_child(crest_rect)
		# Darkened bottom scrim so sculpted gold title typography pops crisply over the crest
		var scrim := ColorRect.new()
		scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
		scrim.color = Color(0.02, 0.02, 0.05, 0.36)
		banner_clip.add_child(scrim)

	var title_box := VBoxContainer.new()
	title_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_theme_constant_override("separation", 4)
	banner_clip.add_child(title_box)

	var title := Label.new()
	title.text = "⚔  KINETIC CRUCIBLE  ⚔"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color("#fef08a"))
	title.add_theme_color_override("font_outline_color", Color("#090d16"))
	title.add_theme_constant_override("outline_size", 7)
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title_box.add_child(title)

	var sub := Label.new()
	sub.text = "REAL-TIME 60 FPS ACTION-PHYSICS  ·  CRUCIBLE SANDBOX ROGUELIKE  ·  HD-2D"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", Color("#fcd34d"))
	sub.add_theme_color_override("font_outline_color", Color("#090d16"))
	sub.add_theme_constant_override("outline_size", 4)
	title_box.add_child(sub)
	vbox.add_child(banner_panel)

	# 2) Main Showcase Split: Left = Live Rotating 3D Hero Pedestal | Right = Hero Dossier & Embossed CTAs
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 18)
	vbox.add_child(split)

	# Left Live 3D Rotating Hero Pedestal Card (deep cathedral studio backdrop framing carved stone dais!)
	var hero_card := PanelContainer.new()
	hero_card.custom_minimum_size = Vector2(302, 240)
	hero_card.add_theme_stylebox_override("panel", _make_btn_style(Color("#b4782c"), Color(0.035, 0.042, 0.072, 0.62), 2))
	var hc_vb := VBoxContainer.new()
	hc_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	hc_vb.add_theme_constant_override("separation", 3)
	hero_card.add_child(hc_vb)

	var sv_wrap := CenterContainer.new()
	var svc := SubViewportContainer.new()
	svc.name = "TitleHeroShowcaseContainer"
	svc.custom_minimum_size = Vector2(252, 178)
	svc.stretch = true
	var rig := CharacterRig3D.new()
	rig.name = "TitleHeroShowcaseRig"
	rig.setup("HERO", 448, hero_model_key, str(hero_data.get("id", "crag_forge")))
	rig.msaa_3d = Viewport.MSAA_4X
	rig.set_lantern_lit(true)
	rig.showcase_spin = true
	rig.enable_showcase_dais()
	svc.add_child(rig)
	sv_wrap.add_child(svc)
	hc_vb.add_child(sv_wrap)

	var gender_s: String = str(hero_data.get("gender", "MALE")).to_upper()
	var g_icon: String = "♀" if gender_s == "FEMALE" else "♂"
	var g_col: Color = Color("#f472b6") if gender_s == "FEMALE" else Color("#60a5fa")
	var name_row := HBoxContainer.new()
	name_row.alignment = BoxContainer.ALIGNMENT_CENTER
	name_row.add_theme_constant_override("separation", 8)
	var arrow_sb := _make_btn_style(Color("#92400e"), Color(0.10, 0.08, 0.14, 0.95), 1)
	arrow_sb.content_margin_left = 6
	arrow_sb.content_margin_right = 6
	arrow_sb.content_margin_top = 2
	arrow_sb.content_margin_bottom = 2
	if on_cycle_hero.is_valid():
		var b_prev := Button.new()
		b_prev.text = "◀"
		b_prev.focus_mode = Control.FOCUS_NONE
		b_prev.add_theme_font_size_override("font_size", 11)
		b_prev.add_theme_color_override("font_color", Color("#fde68a"))
		b_prev.add_theme_stylebox_override("normal", arrow_sb)
		b_prev.add_theme_stylebox_override("hover", arrow_sb)
		b_prev.pressed.connect(func(): on_cycle_hero.call(-1))
		_wire_title_btn_audio(b_prev, sfx_ref, "ui_tab", -8.0)
		name_row.add_child(b_prev)
	var h_name := Label.new()
	h_name.text = "%s %s" % [g_icon, str(hero_data.get("heroName", "Kaelen"))]
	h_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h_name.add_theme_font_size_override("font_size", 14)
	h_name.add_theme_color_override("font_color", Color("#fde047"))
	h_name.add_theme_color_override("font_outline_color", Color("#090d16"))
	h_name.add_theme_constant_override("outline_size", 3)
	name_row.add_child(h_name)
	if on_cycle_hero.is_valid():
		var b_next := Button.new()
		b_next.text = "▶"
		b_next.focus_mode = Control.FOCUS_NONE
		b_next.add_theme_font_size_override("font_size", 11)
		b_next.add_theme_color_override("font_color", Color("#fde68a"))
		b_next.add_theme_stylebox_override("normal", arrow_sb)
		b_next.add_theme_stylebox_override("hover", arrow_sb)
		b_next.pressed.connect(func(): on_cycle_hero.call(1))
		_wire_title_btn_audio(b_next, sfx_ref, "ui_tab", -8.0)
		name_row.add_child(b_next)
	hc_vb.add_child(name_row)

	var arch_lbl := Label.new()
	arch_lbl.text = "%s %s  ·  %s" % [g_icon, "Female" if gender_s == "FEMALE" else "Male", str(hero_data.get("title", "Sun-Sworn Duelist"))]
	arch_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arch_lbl.add_theme_font_size_override("font_size", 11)
	arch_lbl.add_theme_color_override("font_color", g_col)
	hc_vb.add_child(arch_lbl)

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
	stat_lbl.add_theme_font_size_override("font_size", 11)
	stat_lbl.add_theme_color_override("font_color", Color("#7dd3fc"))
	hc_vb.add_child(stat_lbl)
	var kit_lbl := Label.new()
	kit_lbl.text = "LMB %s · E Kick/Act · Spc %s" % [
		str(prof_t.get("lmb_label", "Cleave")),
		str(prof_t.get("space_label", "Jump")),
	]
	kit_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kit_lbl.add_theme_font_size_override("font_size", 10)
	kit_lbl.add_theme_color_override("font_color", Color("#fde68a"))
	hc_vb.add_child(kit_lbl)
	split.add_child(hero_card)

	# Right Action Deck & Hero Quirk Dossier
	var right_vb := VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	right_vb.add_theme_constant_override("separation", 7)
	split.add_child(right_vb)

	var passive: Dictionary = AbilitySystem.get_hero_passive(hid_t)
	var dossier_row := HBoxContainer.new()
	dossier_row.alignment = BoxContainer.ALIGNMENT_CENTER
	dossier_row.add_theme_constant_override("separation", 12)
	var p_tex: Texture2D = IconBank.get_hero_portrait(hid_t)
	if p_tex != null:
		var p_card := PanelContainer.new()
		p_card.custom_minimum_size = Vector2(80, 80)
		p_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var p_sb := _make_btn_style(Color("#d97706"), Color("#090b12"), 2)
		p_sb.content_margin_left = 2
		p_sb.content_margin_right = 2
		p_sb.content_margin_top = 2
		p_sb.content_margin_bottom = 2
		p_card.add_theme_stylebox_override("panel", p_sb)
		var p_rect := TextureRect.new()
		p_rect.custom_minimum_size = Vector2(72, 72)
		p_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		p_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		p_rect.texture = p_tex
		p_card.add_child(p_rect)
		dossier_row.add_child(p_card)

	var lore_lbl := Label.new()
	lore_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lore_lbl.text = "%s %s: %s" % [
		str(passive.get("icon", "✦")),
		str(prof_t.get("quirk_name", passive.get("name", "Crucible Discipline"))),
		str(prof_t.get("quirk_desc", passive.get("desc", "Master momentum, elevation, and elemental chain reactions."))),
	]
	lore_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lore_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if p_tex != null else HORIZONTAL_ALIGNMENT_CENTER
	lore_lbl.add_theme_font_size_override("font_size", 12)
	lore_lbl.add_theme_color_override("font_color", Color("#e2e8f0"))
	dossier_row.add_child(lore_lbl)
	right_vb.add_child(dossier_row)

	if has_save:
		var b_cont := Button.new()
		b_cont.custom_minimum_size = Vector2(0, 38)
		b_cont.text = "▶   Continue Saved Crucible Run"
		b_cont.add_theme_font_size_override("font_size", 15)
		_style_title_btn(b_cont, Color("#22c55e"), Color(0.05, 0.16, 0.10, 0.88), Color("#86efac"))
		b_cont.pressed.connect(on_continue)
		_wire_title_btn_audio(b_cont, sfx_ref, "ui_confirm", -6.5)
		right_vb.add_child(b_cont)

	var b_new := Button.new()
	b_new.custom_minimum_size = Vector2(0, 44)
	b_new.text = "⚔   Descend into the Crucible"
	b_new.add_theme_font_size_override("font_size", 17)
	_style_title_btn(b_new, Color("#f59e0b"), Color(0.22, 0.10, 0.03, 0.88), Color("#fef08a"))
	b_new.pressed.connect(on_new_run)
	_wire_title_btn_audio(b_new, sfx_ref, "ui_confirm", -6.0)
	right_vb.add_child(b_new)

	if on_sandbox.is_valid() or on_map_maker.is_valid() or on_custom_maps.is_valid():
		var lab_count: int = (1 if on_sandbox.is_valid() else 0) + (1 if on_map_maker.is_valid() else 0) + (1 if on_custom_maps.is_valid() else 0)
		var is_three_lab: bool = lab_count >= 3
		var lab_font_sz: int = 12 if is_three_lab else 13
		var lab_row := HBoxContainer.new()
		lab_row.add_theme_constant_override("separation", 6 if is_three_lab else 10)
		if on_sandbox.is_valid():
			var b_sb := Button.new()
			b_sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_sb.custom_minimum_size = Vector2(0, 38)
			b_sb.text = "Proving Grounds" if is_three_lab else "Proving Grounds · Sandbox"
			b_sb.tooltip_text = "Proving Grounds · Sandbox"
			b_sb.add_theme_font_size_override("font_size", lab_font_sz)
			_style_title_btn(b_sb, Color("#38bdf8"), Color(0.04, 0.12, 0.20, 0.96), Color("#bae6fd"))
			if is_three_lab:
				for st_k in ["normal", "hover", "pressed"]:
					var sb_st: StyleBoxFlat = b_sb.get_theme_stylebox(st_k) as StyleBoxFlat
					if sb_st != null:
						sb_st.content_margin_left = 6
						sb_st.content_margin_right = 6
			b_sb.pressed.connect(on_sandbox)
			_wire_title_btn_audio(b_sb, sfx_ref, "ui_click", -8.0)
			lab_row.add_child(b_sb)
		if on_map_maker.is_valid():
			var b_mm := Button.new()
			b_mm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_mm.custom_minimum_size = Vector2(0, 38)
			b_mm.text = "Map Studio" if is_three_lab else "Map Studio · Curated Maker"
			b_mm.tooltip_text = "Map Studio · Curated Maker"
			b_mm.add_theme_font_size_override("font_size", lab_font_sz)
			_style_title_btn(b_mm, Color("#c89b44"), Color(0.18, 0.11, 0.04, 0.96), Color("#fef08a"))
			if is_three_lab:
				for st_k in ["normal", "hover", "pressed"]:
					var mm_st: StyleBoxFlat = b_mm.get_theme_stylebox(st_k) as StyleBoxFlat
					if mm_st != null:
						mm_st.content_margin_left = 6
						mm_st.content_margin_right = 6
			b_mm.pressed.connect(on_map_maker)
			_wire_title_btn_audio(b_mm, sfx_ref, "ui_click", -8.0)
			lab_row.add_child(b_mm)
		if on_custom_maps.is_valid():
			var b_cm := Button.new()
			b_cm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b_cm.custom_minimum_size = Vector2(0, 38)
			b_cm.text = "Custom Maps"
			b_cm.tooltip_text = "Browse, Play & Import Custom / Curated Maps"
			b_cm.add_theme_font_size_override("font_size", lab_font_sz)
			_style_title_btn(b_cm, Color("#2dd4bf"), Color(0.04, 0.15, 0.14, 0.96), Color("#99f6e4"))
			if is_three_lab:
				for st_k in ["normal", "hover", "pressed"]:
					var cm_st: StyleBoxFlat = b_cm.get_theme_stylebox(st_k) as StyleBoxFlat
					if cm_st != null:
						cm_st.content_margin_left = 6
						cm_st.content_margin_right = 6
			b_cm.pressed.connect(on_custom_maps)
			_wire_title_btn_audio(b_cm, sfx_ref, "ui_click", -8.0)
			lab_row.add_child(b_cm)
		right_vb.add_child(lab_row)

	var sub_row := HBoxContainer.new()
	sub_row.add_theme_constant_override("separation", 10)
	right_vb.add_child(sub_row)

	var b_hero := Button.new()
	b_hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_hero.custom_minimum_size = Vector2(0, 38)
	b_hero.text = "Choose Hero (4)"
	b_hero.add_theme_font_size_override("font_size", 13)
	_style_title_btn(b_hero, Color("#64748b"), Color(0.08, 0.11, 0.18, 0.95), Color("#e2e8f0"))
	b_hero.pressed.connect(on_pick_hero)
	_wire_title_btn_audio(b_hero, sfx_ref, "ui_tab", -8.0)
	sub_row.add_child(b_hero)

	if on_puzzle_trial.is_valid():
		var b_puz := Button.new()
		b_puz.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_puz.custom_minimum_size = Vector2(0, 38)
		b_puz.text = "🧩  Physics Puzzle Trials"
		b_puz.add_theme_font_size_override("font_size", 13)
		_style_title_btn(b_puz, Color("#0ea5e9"), Color(0.05, 0.13, 0.22, 0.95), Color("#bae6fd"))
		b_puz.pressed.connect(on_puzzle_trial)
		_wire_title_btn_audio(b_puz, sfx_ref, "ui_click", -8.0)
		sub_row.add_child(b_puz)

	# 3) Bottom Footer Strip
	var hint := Label.new()
	hint.text = "Fire · Water · Air · Electricity  ·  Conserved Waterfalls & Multi-Turn Momentum  ·  F10 Clip Mode"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color("#94a3b8"))
	vbox.add_child(hint)
