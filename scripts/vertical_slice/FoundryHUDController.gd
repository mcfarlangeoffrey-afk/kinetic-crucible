extends RefCounted
class_name FoundryHUDController

## Kinetic Crucible — Native-3D Vertical Slice HUD, Portrait & Whisper-Mediation Module
## State-canonical with UIController (`ui`) and Main (`m`): mutates canonical fields on `ui`
## directly so headless_suite.gd and sibling scripts see 100% consistent state.

const HP_BAR_INNER_W: float = 280.0
const FOCUS_BAR_INNER_W: float = 180.0
const DASH_BAR_INNER_W: float = 90.0
const SUBTITLE_WHISPER_MIN_GAP_PX: float = 16.0
const CRAG_MASK_PATH: String = "res://art/portraits/crag_forge_depth_mask.png"
const CRAG_ROAR_PATH: String = "res://art/portraits/variants/crag_forge_roar.png"
const CRAG_WOUNDED_PATH: String = "res://art/portraits/variants/crag_forge_wounded.png"
const CRAG_LOOP_PATH: String = "res://art/portraits/loops/crag_forge_loop.ogv"
const BLINK_MIN_CADENCE: float = 2.8
const BLINK_MAX_CADENCE: float = 6.4
const BLINK_DURATION: float = 0.175
const WOUNDED_HP_THRESHOLD: float = 0.35
const ENV_TINT_WARM: Color = Color(1.0, 0.50, 0.14)
const ENV_TINT_COOL: Color = Color(0.22, 0.38, 0.66)

var _ui_ref: WeakRef = null
var ui: Variant:
	get:
		return _ui_ref.get_ref() if _ui_ref != null else null
	set(v):
		_ui_ref = weakref(v) if v != null else null
var m: Node2D = null

var _portrait_tex_cache: Dictionary = {}
var _portrait_mask_bound_hid: String = ""
var _portrait_active_variant: String = "base"
var _portrait_roar_timer: float = 0.0
var _portrait_prev_warcry_t: float = 0.0
var _portrait_prev_chain_count: int = 0
var _portrait_prev_swing_heavy: bool = false
var _portrait_last_ent_hp: int = -1
var _portrait_use_vit_override: bool = false
var _blink_rng: RandomNumberGenerator = null
var _blink_wait_t: float = 3.4
var _blink_elapsed: float = -1.0
var _blink_val: float = 0.0
var _env_tint_target: Color = ENV_TINT_COOL
var _env_strength_target: float = 0.32
var _env_tint_cur: Color = ENV_TINT_COOL
var _env_strength_cur: float = 0.32
var _env_world_lit_active: bool = false
var _parallax_cur: Vector2 = Vector2.ZERO
var _portrait_loop_player: VideoStreamPlayer = null
var _portrait_loop_mat: ShaderMaterial = null
var _portrait_loop_checked_hid: String = ""
var _portrait_loop_exists_cache: bool = false
var _phase4_chain_panel: Label = null
var _p4_card_sb: StyleBoxFlat = null
var _phase4_last_summary: String = "ACT I: SMELTING · CLOCKWORK CHAINS: 0 / 5"
var _p4_cache_key: String = ""
var _p4_ui_cache_key: String = ""
var _p4_cache_vis: bool = false
var _p4_cache_has_sb: bool = false
var _p4_cache_top_y: float = -1.0
var _p4_cache_epitaph: String = ""
var _chain_panel_expanded: bool = false
var _chain_panel_pulse_t: float = 0.0
var _p4_prev_disc_cnt: int = 0
var _p4_prev_act_idx: int = 1
var _p4_prev_stamp: String = ""
var _p4_refreshing_pulse: bool = false
var _tutorial_badges_elapsed: float = 0.0
var _tutorial_badges_dismissed: bool = false
var _tutorial_badges_alpha: float = 1.0


func setup(ui_ref: RefCounted, main_ref: Node2D) -> void:
	ui = ui_ref
	m = main_ref
	if _blink_rng == null:
		_blink_rng = RandomNumberGenerator.new()
		_blink_rng.randomize()
		_blink_wait_t = _blink_rng.randf_range(BLINK_MIN_CADENCE, BLINK_MAX_CADENCE)


func dispose() -> void:
	_cleanup_portrait_loop_video()
	if _phase4_chain_panel != null:
		if is_instance_valid(_phase4_chain_panel):
			var par_p4: Node = _phase4_chain_panel.get_parent()
			if par_p4 != null:
				par_p4.remove_child(_phase4_chain_panel)
			_phase4_chain_panel.queue_free()
		_phase4_chain_panel = null
	_phase4_last_summary = "ACT I: SMELTING · CLOCKWORK CHAINS: 0 / 5"
	_p4_card_sb = null
	_p4_cache_key = ""
	_p4_ui_cache_key = ""
	_p4_cache_vis = false
	_p4_cache_has_sb = false
	_p4_cache_top_y = -1.0
	_p4_cache_epitaph = ""
	_chain_panel_expanded = false
	_chain_panel_pulse_t = 0.0
	_p4_prev_disc_cnt = 0
	_p4_prev_act_idx = 1
	_p4_prev_stamp = ""
	_p4_refreshing_pulse = false
	_tutorial_badges_elapsed = 0.0
	_tutorial_badges_dismissed = false
	_tutorial_badges_alpha = 1.0
	_portrait_tex_cache.clear()
	_portrait_mask_bound_hid = ""
	_portrait_active_variant = "base"
	_portrait_roar_timer = 0.0
	_portrait_loop_checked_hid = ""
	_portrait_loop_exists_cache = false
	_ui_ref = null
	m = null


func _get_active_hero_id() -> String:
	if m != null and m.get("hero_data") is Dictionary:
		return str((m.hero_data as Dictionary).get("id", "crag_forge"))
	if ui != null:
		var hid_v: Variant = ui.get("_hero_portrait_hid")
		if hid_v != null and not str(hid_v).is_empty():
			return str(hid_v)
	return "crag_forge"


func _load_portrait_tex(res_path: String) -> Texture2D:
	if res_path.is_empty():
		return null
	if _portrait_tex_cache.has(res_path):
		return _portrait_tex_cache[res_path] as Texture2D
	var tex: Texture2D = null
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(res_path) or FileAccess.file_exists(abs_path):
		var img := Image.new()
		if img.load(abs_path) == OK:
			if img.get_format() != Image.FORMAT_RGBA8:
				img.convert(Image.FORMAT_RGBA8)
			tex = ImageTexture.create_from_image(img)
	if tex == null and ResourceLoader.exists(res_path):
		tex = load(res_path) as Texture2D
	_portrait_tex_cache[res_path] = tex
	return tex


func _cleanup_portrait_loop_video() -> void:
	if _portrait_loop_player != null:
		if is_instance_valid(_portrait_loop_player):
			_portrait_loop_player.stop()
			_portrait_loop_player.stream = null
			_portrait_loop_player.material = null
			var par: Node = _portrait_loop_player.get_parent()
			if par != null:
				par.remove_child(_portrait_loop_player)
			_portrait_loop_player.queue_free()
		_portrait_loop_player = null
	_portrait_loop_mat = null


func _is_perf_atmosphere() -> bool:
	if m == null:
		return false
	var d3: Node3D = m.get("diorama_3d") as Node3D
	return d3 != null and is_instance_valid(d3) and str(d3.get("atmosphere_preset")) == "PERFORMANCE"


func _should_enable_portrait_loop(use_painted: bool, hid: String, rm_on: bool, ignore_headless: bool = false) -> bool:
	return use_painted and hid == "crag_forge" and (not rm_on) and (ignore_headless or DisplayServer.get_name() != "headless") and (not _is_perf_atmosphere())


func _ensure_portrait_loop_mat() -> ShaderMaterial:
	if _portrait_loop_mat == null and ui != null and ui._painted_portrait_mat is ShaderMaterial:
		_portrait_loop_mat = (ui._painted_portrait_mat as ShaderMaterial).duplicate() as ShaderMaterial
	if _portrait_loop_mat != null:
		_portrait_loop_mat.set_shader_parameter("has_depth_mask", 0.0)
		_portrait_loop_mat.set_shader_parameter("u_reduced_motion", 1.0)
	return _portrait_loop_mat


func _sync_portrait_loop_video(use_painted: bool, hid: String, rm_on: bool) -> void:
	var want_loop: bool = _should_enable_portrait_loop(use_painted, hid, rm_on)
	if not want_loop:
		if _portrait_loop_player != null:
			_cleanup_portrait_loop_video()
		return
	if _portrait_loop_checked_hid != hid:
		_portrait_loop_checked_hid = hid
		_portrait_loop_exists_cache = ResourceLoader.exists(CRAG_LOOP_PATH) or FileAccess.file_exists(CRAG_LOOP_PATH)
	if not _portrait_loop_exists_cache:
		if _portrait_loop_player != null:
			_cleanup_portrait_loop_video()
		return
	var want_loop_visible: bool = (_portrait_active_variant == "base")
	if _portrait_loop_player != null and is_instance_valid(_portrait_loop_player):
		_portrait_loop_player.visible = want_loop_visible
		_portrait_loop_player.paused = not want_loop_visible
		if want_loop_visible and not _portrait_loop_player.is_playing() and _portrait_loop_player.is_inside_tree():
			_portrait_loop_player.play()
		return
	if ui == null:
		return
	var hero_rect: TextureRect = ui._hero_portrait_rect as TextureRect
	if hero_rect == null or not is_instance_valid(hero_rect):
		return
	var port_stack: Node = hero_rect.get_parent()
	if port_stack == null or not is_instance_valid(port_stack):
		return
	var stream: VideoStream = ResourceLoader.load(CRAG_LOOP_PATH) as VideoStream
	if stream == null:
		_portrait_loop_exists_cache = false
		return
	var vsp := VideoStreamPlayer.new()
	vsp.name = "PortraitLoopVideo"
	vsp.set_anchors_preset(Control.PRESET_FULL_RECT)
	vsp.expand = true
	vsp.loop = true
	vsp.volume_db = -80.0
	vsp.autoplay = want_loop_visible
	vsp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vsp.stream = stream
	var loop_mat: ShaderMaterial = _ensure_portrait_loop_mat()
	if loop_mat != null:
		vsp.material = loop_mat
	vsp.visible = want_loop_visible
	vsp.paused = not want_loop_visible
	port_stack.add_child(vsp)
	port_stack.move_child(vsp, mini(hero_rect.get_index() + 1, port_stack.get_child_count() - 1))
	if want_loop_visible and vsp.is_inside_tree():
		vsp.play()
	_portrait_loop_player = vsp


func _sync_portrait_mask_binding(mat: ShaderMaterial, hid: String) -> void:
	if mat == null:
		return
	if hid == "crag_forge":
		var bound_tex: Variant = mat.get_shader_parameter("depth_mask_tex")
		if _portrait_mask_bound_hid != hid or bound_tex == null:
			var mask_tex: Texture2D = _load_portrait_tex(CRAG_MASK_PATH)
			if mask_tex != null:
				mat.set_shader_parameter("depth_mask_tex", mask_tex)
				mat.set_shader_parameter("has_depth_mask", 1.0)
			else:
				mat.set_shader_parameter("has_depth_mask", 0.0)
			_portrait_mask_bound_hid = hid
	elif _portrait_mask_bound_hid != hid:
		mat.set_shader_parameter("has_depth_mask", 0.0)
		_portrait_mask_bound_hid = hid


func _step_portrait_blink(dt: float, rm_on: bool, is_crag: bool) -> float:
	if rm_on or not is_crag:
		_blink_elapsed = -1.0
		_blink_val = 0.0
		return 0.0
	if _blink_rng == null:
		_blink_rng = RandomNumberGenerator.new()
		_blink_rng.randomize()
	if _blink_elapsed >= 0.0:
		_blink_elapsed += dt
		if _blink_elapsed >= BLINK_DURATION:
			_blink_elapsed = -1.0
			_blink_val = 0.0
		else:
			var close_end: float = BLINK_DURATION * 0.36
			var hold_end: float = BLINK_DURATION * 0.52
			if _blink_elapsed <= close_end:
				var tc: float = clampf(_blink_elapsed / maxf(0.001, close_end), 0.0, 1.0)
				_blink_val = tc * tc * (3.0 - 2.0 * tc)
			elif _blink_elapsed <= hold_end:
				_blink_val = 1.0
			else:
				var to: float = clampf((_blink_elapsed - hold_end) / maxf(0.001, BLINK_DURATION - hold_end), 0.0, 1.0)
				_blink_val = 1.0 - (to * to * (3.0 - 2.0 * to))
	else:
		_blink_wait_t -= dt
		if _blink_wait_t <= 0.0:
			_blink_elapsed = 0.0
			_blink_wait_t = _blink_rng.randf_range(BLINK_MIN_CADENCE, BLINK_MAX_CADENCE)
	return _blink_val


func _update_portrait_variant(hid: String) -> void:
	if ui == null:
		return
	var hero_rect: TextureRect = ui._hero_portrait_rect as TextureRect
	if hero_rect == null or not is_instance_valid(hero_rect):
		if _portrait_loop_player != null and is_instance_valid(_portrait_loop_player):
			var want_vis_0: bool = (_portrait_active_variant == "base")
			_portrait_loop_player.visible = want_vis_0
			_portrait_loop_player.paused = not want_vis_0
		return
	if hid != "crag_forge":
		_portrait_active_variant = "base"
		if _portrait_loop_player != null and is_instance_valid(_portrait_loop_player):
			_portrait_loop_player.visible = true
			_portrait_loop_player.paused = false
		return
	var hp_ratio: float = clampf(float(ui._pp_vitality), 0.0, 1.0)
	if m != null and m.get("player_ent") is Dictionary and not (m.player_ent as Dictionary).is_empty():
		var cur_hp_i: int = int((m.player_ent as Dictionary).get("hp", 1))
		var max_hp_f: float = maxf(1.0, float((m.player_ent as Dictionary).get("max_hp", 1)))
		if cur_hp_i != _portrait_last_ent_hp:
			_portrait_last_ent_hp = cur_hp_i
			_portrait_use_vit_override = false
		if not _portrait_use_vit_override:
			hp_ratio = clampf(float(cur_hp_i) / max_hp_f, 0.0, 1.0)
	var want_var: String = "base"
	var chosen_tex: Texture2D = null
	if _portrait_roar_timer > 0.0:
		chosen_tex = _load_portrait_tex(CRAG_ROAR_PATH)
		if chosen_tex != null:
			want_var = "roar"
	if want_var == "base" and hp_ratio < WOUNDED_HP_THRESHOLD:
		chosen_tex = _load_portrait_tex(CRAG_WOUNDED_PATH)
		if chosen_tex != null:
			want_var = "wounded"
	if want_var == _portrait_active_variant:
		if _portrait_loop_player != null and is_instance_valid(_portrait_loop_player):
			var want_vis_1: bool = (_portrait_active_variant == "base")
			_portrait_loop_player.visible = want_vis_1
			_portrait_loop_player.paused = not want_vis_1
		return
	if want_var == "base":
		chosen_tex = IconBank.get_hero_portrait("crag_forge")
	if chosen_tex != null:
		hero_rect.texture = chosen_tex
		_portrait_active_variant = want_var
	if _portrait_loop_player != null and is_instance_valid(_portrait_loop_player):
		var want_vis_2: bool = (_portrait_active_variant == "base")
		_portrait_loop_player.visible = want_vis_2
		_portrait_loop_player.paused = not want_vis_2
		if want_vis_2 and not _portrait_loop_player.is_playing() and _portrait_loop_player.is_inside_tree():
			_portrait_loop_player.play()


func _compute_parallax_target(rm_on: bool) -> Vector2:
	if rm_on or m == null:
		return Vector2.ZERO
	var tgt := Vector2.ZERO
	if m.is_inside_tree() and m.get_viewport() != null and DisplayServer.get_name() != "headless":
		var vp_sz: Vector2 = m.get_viewport_rect().size
		if vp_sz.x > 64.0 and vp_sz.y > 64.0:
			var mp: Vector2 = m.get_viewport().get_mouse_position()
			var nm: Vector2 = (mp / vp_sz) * 2.0 - Vector2.ONE
			tgt += Vector2(clampf(nm.x, -1.0, 1.0), clampf(nm.y, -1.0, 1.0)) * 0.72
	if m.realtime != null:
		var ad_v: Variant = m.realtime.get("aim_dir")
		if ad_v is Vector2 and (ad_v as Vector2).length_squared() > 0.001:
			var ad_n: Vector2 = (ad_v as Vector2).normalized()
			tgt += ad_n * 0.28
	return Vector2(clampf(tgt.x, -1.0, 1.0), clampf(tgt.y, -1.0, 1.0))


func trigger_portrait_roar(duration: float = 0.95) -> void:
	_portrait_roar_timer = maxf(_portrait_roar_timer, clampf(duration, 0.15, 3.0))
	_update_portrait_variant(_get_active_hero_id())


func get_portrait_blink_amount() -> float:
	return _blink_val


func get_portrait_active_variant() -> String:
	return _portrait_active_variant


func _is_painted_portrait_active() -> bool:
	if m == null:
		return true
	var mounted: bool = bool(ui._live_portrait_mounted) if ui != null else false
	return bool(m.get("painted_portraits_enabled")) or not mounted


func sync_portrait_display_mode() -> void:
	var use_painted: bool = true if m == null else bool(m.get("painted_portraits_enabled"))
	var lp: LivePortrait3D = (ui.live_portrait as LivePortrait3D) if ui != null else null
	var hero_rect: TextureRect = (ui._hero_portrait_rect as TextureRect) if ui != null else null
	var mounted: bool = bool(ui._live_portrait_mounted) if ui != null else false

	if use_painted or lp == null or not is_instance_valid(lp) or not mounted:
		if hero_rect != null and is_instance_valid(hero_rect):
			hero_rect.visible = true
		if lp != null and is_instance_valid(lp):
			lp.visible = false
			lp.set_process(false)
			var lp_vp: SubViewport = lp.get_subviewport()
			if lp_vp != null:
				lp_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	else:
		lp.visible = true
		if hero_rect != null and is_instance_valid(hero_rect):
			hero_rect.visible = false
		lp.set_process(true)
		if ui != null:
			lp.set_vitality(float(ui._pp_vitality))
			lp.set_arena_state(float(ui._pp_fire_glow), 0.0, 0.0, float(ui._pp_slow_mo))
		var lp_vp: SubViewport = lp.get_subviewport()
		if lp_vp != null:
			lp_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS

	# Enforce PortraitBackdropWorldVP sleep/wake parity on Diorama3DRenderer
	if m != null:
		var d3: Node3D = m.get("diorama_3d") as Node3D
		if d3 != null and is_instance_valid(d3):
			var pbg_vp: SubViewport = d3.get("_portrait_bg_vp") as SubViewport
			if use_painted:
				if pbg_vp != null and is_instance_valid(pbg_vp):
					pbg_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			else:
				if d3.has_method("_sync_portrait_backdrop_preset"):
					d3.call("_sync_portrait_backdrop_preset")
				if pbg_vp != null and is_instance_valid(pbg_vp):
					var d3_act: bool = bool(d3.get("active"))
					if d3_act:
						d3.set("_portrait_bg_bound", false)
						d3.set("_portrait_bg_accum", 0.0)
						pbg_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

	var rm_on_m: bool = m != null and bool(m.get("reduced_motion_enabled"))
	_sync_portrait_loop_video(use_painted or lp == null or not is_instance_valid(lp) or not mounted, _get_active_hero_id(), rm_on_m)


func step_hud_fx(delta: float) -> void:
	if ui == null:
		return
	var dt: float = clampf(delta, 0.0, 0.10)
	var rm_on: bool = m != null and bool(m.get("reduced_motion_enabled"))
	var hid: String = _get_active_hero_id()
	var is_crag: bool = (hid == "crag_forge")
	var use_painted: bool = _is_painted_portrait_active()
	if not rm_on:
		ui._pp_time = float(ui._pp_time) + dt
	ui._pp_hit_flash = maxf(0.0, float(ui._pp_hit_flash) - dt * 4.2)
	var smooth_a: float = clampf(dt * 10.0, 0.0, 1.0)
	ui._pp_cur_vitality = lerpf(float(ui._pp_cur_vitality), float(ui._pp_vitality), smooth_a)
	ui._pp_cur_fire_glow = lerpf(float(ui._pp_cur_fire_glow), float(ui._pp_fire_glow), smooth_a)
	ui._pp_cur_slow_mo = lerpf(float(ui._pp_cur_slow_mo), float(ui._pp_slow_mo), smooth_a)
	ui._pp_cur_stealth = lerpf(float(ui._pp_cur_stealth), float(ui._pp_stealth), smooth_a)

	# Detect roar triggers on heavy slam, warcry, or chain spike from realtime/combo state
	if _portrait_roar_timer > 0.0:
		_portrait_roar_timer = maxf(0.0, _portrait_roar_timer - dt)
	if m != null and m.realtime != null:
		var wc_v: Variant = m.realtime.get("warcry_brace_t")
		var wc_now: float = float(wc_v) if wc_v != null else 0.0
		if wc_now > _portrait_prev_warcry_t + 0.15:
			_portrait_roar_timer = maxf(_portrait_roar_timer, 1.10)
		_portrait_prev_warcry_t = wc_now
		var hvy_v: Variant = m.realtime.get("_fp_swing_heavy")
		var hvy_now: bool = bool(hvy_v) if hvy_v != null else false
		if hvy_now and not _portrait_prev_swing_heavy:
			_portrait_roar_timer = maxf(_portrait_roar_timer, 0.65)
		_portrait_prev_swing_heavy = hvy_now
	if m != null and m.combo != null:
		var cc_now: int = int(m.combo.chain_count)
		if cc_now >= 3 and cc_now > _portrait_prev_chain_count:
			_portrait_roar_timer = maxf(_portrait_roar_timer, 0.85)
		_portrait_prev_chain_count = cc_now

	_update_portrait_variant(hid)
	_sync_portrait_loop_video(use_painted, hid, rm_on)

	var blink_out: float = _step_portrait_blink(dt, rm_on, is_crag)
	if not _env_world_lit_active:
		var fg_fallback: float = clampf(float(ui._pp_cur_fire_glow), 0.0, 1.0)
		_env_tint_target = ENV_TINT_COOL.lerp(ENV_TINT_WARM, fg_fallback)
		_env_strength_target = lerpf(0.30, 0.82, fg_fallback)
	_env_tint_cur = _env_tint_cur.lerp(_env_tint_target, clampf(dt * 6.0, 0.0, 1.0))
	_env_strength_cur = lerpf(_env_strength_cur, _env_strength_target, clampf(dt * 6.0, 0.0, 1.0))
	var par_tgt: Vector2 = _compute_parallax_target(rm_on)
	if rm_on:
		_parallax_cur = Vector2.ZERO
	else:
		_parallax_cur = _parallax_cur.lerp(par_tgt, clampf(dt * 6.5, 0.0, 1.0))

	var mat: ShaderMaterial = ui._painted_portrait_mat as ShaderMaterial
	if mat != null:
		_sync_portrait_mask_binding(mat, hid)
		mat.set_shader_parameter("u_time", float(ui._pp_time))
		mat.set_shader_parameter("u_vitality", float(ui._pp_cur_vitality))
		mat.set_shader_parameter("u_fire_glow", float(ui._pp_cur_fire_glow))
		mat.set_shader_parameter("u_slow_mo", float(ui._pp_cur_slow_mo))
		mat.set_shader_parameter("u_stealth", float(ui._pp_cur_stealth))
		mat.set_shader_parameter("u_hit_flash", float(ui._pp_hit_flash))
		mat.set_shader_parameter("u_reduced_motion", 1.0 if rm_on else 0.0)
		mat.set_shader_parameter("u_blink", blink_out)
		mat.set_shader_parameter("u_env_tint", _env_tint_cur)
		mat.set_shader_parameter("u_env_strength", _env_strength_cur)
		mat.set_shader_parameter("u_parallax_offset", _parallax_cur)
	if _portrait_loop_mat != null:
		_portrait_loop_mat.set_shader_parameter("u_time", float(ui._pp_time))
		_portrait_loop_mat.set_shader_parameter("u_vitality", float(ui._pp_cur_vitality))
		_portrait_loop_mat.set_shader_parameter("u_fire_glow", float(ui._pp_cur_fire_glow))
		_portrait_loop_mat.set_shader_parameter("u_slow_mo", float(ui._pp_cur_slow_mo))
		_portrait_loop_mat.set_shader_parameter("u_stealth", float(ui._pp_cur_stealth))
		_portrait_loop_mat.set_shader_parameter("u_hit_flash", float(ui._pp_hit_flash))
		_portrait_loop_mat.set_shader_parameter("has_depth_mask", 0.0)
		_portrait_loop_mat.set_shader_parameter("u_reduced_motion", 1.0)

	# Keep LivePortrait3D & PortraitBackdropWorldVP asleep if painted portraits are enabled
	if m != null and bool(m.get("painted_portraits_enabled")):
		var lp: LivePortrait3D = ui.live_portrait as LivePortrait3D
		var d3_sleep: Node3D = m.get("diorama_3d") as Node3D
		var pbg_sleep: SubViewport = (d3_sleep.get("_portrait_bg_vp") as SubViewport) if (d3_sleep != null and is_instance_valid(d3_sleep)) else null
		var lp_awake: bool = lp != null and is_instance_valid(lp) and (lp.is_processing() or lp.visible)
		var pbg_awake: bool = pbg_sleep != null and is_instance_valid(pbg_sleep) and pbg_sleep.render_target_update_mode != SubViewport.UPDATE_DISABLED
		if lp_awake or pbg_awake:
			sync_portrait_display_mode()

	# Continuously enforce >= 16 px vertical clearance between subtitle and whisper
	var vp_sz := Vector2(1280.0, 720.0)
	if m != null and m.is_inside_tree() and m.get_viewport() != null:
		var r_sz: Vector2 = m.get_viewport_rect().size
		if r_sz.x > 64.0 and r_sz.y > 64.0:
			vp_sz = r_sz
	mediate_subtitle_and_whisper_rects(vp_sz)
	if _chain_panel_pulse_t > 0.0:
		_chain_panel_pulse_t = maxf(0.0, _chain_panel_pulse_t - dt)
		if _chain_panel_pulse_t <= 0.0 and not _chain_panel_expanded and not _p4_refreshing_pulse and ui != null and ui.has_method("refresh_hud"):
			_p4_refreshing_pulse = true
			ui.refresh_hud()
			_p4_refreshing_pulse = false
	_step_tutorial_badges_fade(dt)
	sync_phase4_chain_panel()


func reset_floor_hud_state() -> void:
	_chain_panel_expanded = false
	_chain_panel_pulse_t = 0.0
	_p4_prev_disc_cnt = 0
	_p4_prev_act_idx = 1
	_p4_prev_stamp = ""
	_tutorial_badges_elapsed = 0.0
	_tutorial_badges_dismissed = false
	_tutorial_badges_alpha = 1.0


func is_chain_panel_expanded() -> bool:
	return _chain_panel_expanded


func is_chain_hud_expanded() -> bool:
	return _chain_panel_expanded or _chain_panel_pulse_t > 0.0


func set_chain_panel_expanded(expanded: bool) -> void:
	_chain_panel_expanded = expanded
	if not expanded:
		_chain_panel_pulse_t = 0.0
	if not _p4_refreshing_pulse and ui != null and ui.has_method("refresh_hud"):
		_p4_refreshing_pulse = true
		ui.refresh_hud()
		_p4_refreshing_pulse = false
	sync_phase4_chain_panel()


func are_tutorial_badges_dismissed() -> bool:
	return _tutorial_badges_dismissed


func get_tutorial_badges_alpha() -> float:
	return _tutorial_badges_alpha


func _step_tutorial_badges_fade(dt: float) -> void:
	if m == null or not is_instance_valid(m) or _tutorial_badges_dismissed:
		return
	var title_hidden: bool = (ui != null and (bool(ui.get("_title_hud_hidden")) or bool(ui.get("_title_open"))))
	var modal_up: bool = (m.modal_overlay != null and is_instance_valid(m.modal_overlay) and m.modal_overlay.visible)
	var sd_v: Variant = m.get("slice_director")
	var fly_on: bool = (sd_v != null and (sd_v as Object).has_method("is_title_fly_in_active") and bool((sd_v as Object).call("is_title_fly_in_active")))
	if not m.realtime_mode or m.realtime == null or title_hidden or modal_up or bool(m.get("intro_pan_active")) or fly_on or bool(m.get("clip_mode")):
		return
	_tutorial_badges_elapsed += dt
	var rt_f = m.realtime
	var did_combat: bool = (
		float(rt_f.melee_cd) > 0.0
		or bool(rt_f.lmb_charging)
		or bool(rt_f.guard_active)
		or float(rt_f.parry_window_t) > 0.0
		or float(rt_f._fp_parry_flash_t) > 0.0
		or float(rt_f.kick_cd) > 0.0
		or float(rt_f.jump_cd) > 0.0
		or float(rt_f.lure_cd) > 0.0
		or rt_f.is_player_airborne()
	)
	if did_combat or _tutorial_badges_elapsed >= 6.0:
		var fade_rate: float = 1.0 if (m != null and bool(m.get("reduced_motion_enabled"))) else (dt / 0.45)
		_tutorial_badges_alpha = maxf(0.0, _tutorial_badges_alpha - fade_rate)
		if _tutorial_badges_alpha <= 0.005:
			_tutorial_badges_alpha = 0.0
			_tutorial_badges_dismissed = true
	if m.ability_bar != null and is_instance_valid(m.ability_bar):
		for ch in m.ability_bar.get_children():
			if ch is Control and ch.has_meta("is_tutorial_micro_badge"):
				var c_b := ch as Control
				if _tutorial_badges_dismissed:
					c_b.visible = false
				else:
					c_b.modulate.a = _tutorial_badges_alpha


func _get_pending_level_ups() -> int:
	if m == null:
		return 0
	var v: Variant = m.get("pending_level_ups")
	return int(v) if v != null else 0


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
	if ui == null:
		return
	var btn_lv: Button = ui._btn_level_up as Button
	if btn_lv == null or not is_instance_valid(btn_lv):
		return
	var pend: int = _get_pending_level_ups()
	btn_lv.visible = (pend > 0)
	if pend <= 0:
		return
	btn_lv.text = "▲ LEVEL UP! (+%d) [U]" % pend
	var lv_sb: StyleBoxFlat = ui._btn_level_up_sb as StyleBoxFlat
	if lv_sb != null:
		var pulse: float = 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.008)
		lv_sb.border_color = Color("#f59e0b").lerp(Color("#fef08a"), pulse)
		lv_sb.shadow_color = Color(0.98, 0.80, 0.08, lerpf(0.36, 0.78, pulse))


func sync_realtime_hud() -> void:
	if m == null or ui == null or not m.realtime_mode or m.realtime == null:
		return
	var cur_hp: int = int(m.player_ent.get("hp", 0))
	var max_hp: int = maxi(1, int(m.player_ent.get("max_hp", 1)))
	var cur_ward: int = int(m.player_ent.get("ward", 0))
	var hp_ratio: float = clampf(float(cur_hp) / float(max_hp), 0.0, 1.0)
	var hp_w: float = HP_BAR_INNER_W * hp_ratio
	if m.hp_bar_fill != null:
		m.hp_bar_fill.size.x = hp_w
	var hp_trail: ColorRect = ui._hp_trail_fill as ColorRect
	if hp_trail != null and is_instance_valid(hp_trail):
		if hp_trail.size.x < hp_w:
			hp_trail.size.x = hp_w
		else:
			hp_trail.size.x = lerpf(hp_trail.size.x, hp_w, 0.24)
	var hp_mat: ShaderMaterial = ui._hp_gauge_mat as ShaderMaterial
	if hp_mat != null:
		hp_mat.set_shader_parameter("pulse_amp", clampf((0.34 - hp_ratio) / 0.34, 0.0, 1.0) if hp_ratio <= 0.34 else 0.0)
	var hp_ward: ColorRect = ui._hp_ward_fill as ColorRect
	if hp_ward != null and is_instance_valid(hp_ward):
		hp_ward.size.x = HP_BAR_INNER_W * clampf(float(cur_ward) / float(max_hp), 0.0, 1.0)
	if m.hp_bar_lbl != null:
		m.hp_bar_lbl.text = "%d / %d HP%s" % [cur_hp, max_hp, ("  ·  +%d WARD" % cur_ward) if cur_ward > 0 else ""]
	if m.focus_bar_fill != null:
		var fpct: float = clampf(m.realtime.focus_energy / maxf(1.0, m.realtime.focus_max), 0.0, 1.0)
		m.focus_bar_fill.size.x = FOCUS_BAR_INNER_W * fpct
		var foc_mat: ShaderMaterial = ui._focus_gauge_mat as ShaderMaterial
		if foc_mat != null:
			foc_mat.set_shader_parameter("fill_color", Color("#275680") if m.realtime.focus_active else Color("#1a3a58"))
			foc_mat.set_shader_parameter("flow_speed", 6.0 if m.realtime.focus_active else 2.8)
			foc_mat.set_shader_parameter("shimmer_amp", 0.30 if m.realtime.focus_active else 0.15)
		else:
			m.focus_bar_fill.color = Color("#2e6291") if m.realtime.focus_active else Color("#1e4466")
	if m.focus_bar_lbl != null:
		m.focus_bar_lbl.text = "✦ BULLET-TIME ✦" if m.realtime.focus_active else "FOCUS  [Shift]"
	if m.dash_pip_lbl != null:
		var j_rem: float = m.realtime.jump_cd
		var max_jcd: float = maxf(0.20, float(m.hero_profile.get("jump_cd", 0.35)))
		var is_air_hud: bool = m.realtime.is_player_airborne()
		var bar_col: Color = Color("#366c74") if is_air_hud else (Color("#22464f") if j_rem <= 0.04 else Color("#263038"))
		var dash_fill: ColorRect = ui._dash_bar_fill as ColorRect
		if dash_fill != null and is_instance_valid(dash_fill):
			var dpct: float = 1.0 if is_air_hud else clampf(1.0 - (j_rem / max_jcd), 0.0, 1.0)
			dash_fill.size.x = DASH_BAR_INNER_W * dpct
			var dash_mat: ShaderMaterial = ui._dash_gauge_mat as ShaderMaterial
			if dash_mat != null:
				dash_mat.set_shader_parameter("fill_color", bar_col)
				dash_mat.set_shader_parameter("shimmer_amp", 0.24 if is_air_hud else (0.14 if j_rem <= 0.04 else 0.05))
			else:
				dash_fill.color = bar_col
		if is_air_hud:
			m.dash_pip_lbl.text = "AIRBORNE"
			m.dash_pip_lbl.add_theme_color_override("font_color", Color("#d8e6e8"))
		elif j_rem > 0.04:
			m.dash_pip_lbl.text = "JUMP %.1fs" % j_rem
			m.dash_pip_lbl.add_theme_color_override("font_color", Color("#94a3b8"))
		else:
			m.dash_pip_lbl.text = "JUMP [Spc]"
			m.dash_pip_lbl.add_theme_color_override("font_color", Color("#d8e6e8"))

	# Adaptive Hero-Specific Signature Resource Readout on Vitality Plate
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
	var l_foot: Label = ui.lbl_footing_status as Label
	if l_foot != null and is_instance_valid(l_foot):
		if m.realtime.has_method("get_footing_modifiers") and not m.player_ent.is_empty():
			var fm_d: Dictionary = m.realtime.call("get_footing_modifiers", m.player_ent) as Dictionary
			var flbl: String = str(fm_d.get("hud_label", ""))
			if not flbl.is_empty():
				l_foot.text = flbl
				var fcol_v: Variant = fm_d.get("hud_col", Color("#7dd3fc"))
				l_foot.add_theme_color_override("font_color", fcol_v if fcol_v is Color else Color("#7dd3fc"))
				l_foot.visible = true
				show_foot = true
			else:
				l_foot.visible = false
		else:
			l_foot.visible = false

	var show_hg: bool = false
	var l_hg: Label = ui.lbl_high_ground as Label
	if l_hg != null and is_instance_valid(l_hg):
		var hg_tiers_v: Variant = m.realtime.get("aim_high_ground_tiers")
		var hg_lbl_v: Variant = m.realtime.get("aim_high_ground_label")
		var hg_tiers: int = int(hg_tiers_v) if hg_tiers_v != null else 0
		var hg_lbl: String = str(hg_lbl_v) if hg_lbl_v != null else ""
		if hg_tiers >= 1 and not hg_lbl.is_empty():
			l_hg.text = hg_lbl
			l_hg.add_theme_color_override("font_color", Color("#fb923c") if hg_tiers >= 2 else Color("#fde047"))
			l_hg.visible = true
			show_hg = true
		else:
			l_hg.visible = false

	var tact_row: HBoxContainer = ui._tactical_status_row as HBoxContainer
	if tact_row != null and is_instance_valid(tact_row):
		tact_row.visible = show_foot or show_hg

	# Dramatic Waterfall Flash [E] Grotto Catch Banner
	var l_flume: Label = ui.lbl_flume_flash as Label
	var flume_panel: PanelContainer = ui._flume_flash_panel as PanelContainer
	if l_flume != null and is_instance_valid(l_flume):
		var fl_act_v: Variant = m.realtime.get("flume_catch_window_active")
		var fl_act: bool = bool(fl_act_v) if fl_act_v != null else false
		if fl_act:
			var fl_txt_v: Variant = m.realtime.get("flume_catch_prompt")
			var fl_txt: String = str(fl_txt_v) if fl_txt_v != null else ""
			if fl_txt.is_empty():
				fl_txt = "⚡ [E] CATCH GROTTO LEDGE!"
			l_flume.text = fl_txt
			l_flume.visible = true
			if flume_panel != null and is_instance_valid(flume_panel):
				flume_panel.visible = true
				var fl_pulse: float = 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.015)
				flume_panel.pivot_offset = flume_panel.size * 0.5
				var sc_f: float = lerpf(1.0, 1.045, fl_pulse)
				flume_panel.scale = Vector2(sc_f, sc_f)
				flume_panel.modulate = Color(1.0, lerpf(0.92, 1.08, fl_pulse), lerpf(0.86, 1.04, fl_pulse), 1.0)
		else:
			l_flume.visible = false
			if flume_panel != null and is_instance_valid(flume_panel):
				flume_panel.visible = false
				flume_panel.scale = Vector2.ONE
				flume_panel.modulate = Color.WHITE

	# Adaptive LMB / E / Q labels
	var chips: Dictionary = ui._verb_chips as Dictionary
	if chips.has("melee") and is_instance_valid(chips["melee"].get("name_lbl")):
		(chips["melee"]["name_lbl"] as Label).text = str(m.hero_profile.get("lmb_label", "Cleave"))
		(chips["melee"]["btn"] as Button).tooltip_text = "Left-Click (%s):\n%s" % [str(m.hero_profile.get("lmb_label", "Cleave")), str(m.hero_profile.get("lmb_desc", ""))]
	if chips.has("kick") and is_instance_valid(chips["kick"].get("name_lbl")):
		var cur_hid_rt: String = str(m.hero_data.get("id", "crag_forge"))
		if cur_hid_rt == "crag_forge":
			(chips["kick"]["name_lbl"] as Label).text = "Titan Kick"
			(chips["kick"]["btn"] as Button).tooltip_text = "E (Titan Kick / Act):\nSmart Interact & Titan Kick (STR 6) — kick Boulders, Casks, Braziers & foes, or use Doors/Shrines/Valves."
		else:
			(chips["kick"]["name_lbl"] as Label).text = str(m.hero_profile.get("rmb_label", "Kick / Act"))
			(chips["kick"]["btn"] as Button).tooltip_text = "E (%s):\n%s" % [str(m.hero_profile.get("rmb_label", "Kick / Act")), str(m.hero_profile.get("rmb_desc", ""))]
	if chips.has("lure") and is_instance_valid(chips["lure"].get("name_lbl")):
		(chips["lure"]["name_lbl"] as Label).text = str(m.hero_profile.get("q_label", "Lure"))
		(chips["lure"]["btn"] as Button).tooltip_text = "Q / Middle-Click: Hitman Slag Coin Lure!\nPulls the nearest UNWARY patrol right into your traps."

	# Smooth cooldown wipes on physical verb chips
	var v_cds: Dictionary = {"melee": m.realtime.melee_cd, "kick": m.realtime.kick_cd, "lure": m.realtime.lure_cd}
	var v_maxs: Dictionary = {
		"melee": float(m.hero_profile.get("melee_cd", 0.30)),
		"kick": float(m.hero_profile.get("kick_cd", 0.38)),
		"lure": 1.60,
	}
	for vk in v_cds.keys():
		if chips.has(vk):
			var vc: Dictionary = chips[vk]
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
				var aid_b: String = str(ch.get_meta("ab_id", ""))
				var cl_n: Label = ch.get_meta("cd_lbl", null) as Label
				var rem_s: float = m.realtime.get_ability_cd_sec(aid_b)
				var max_s: float = maxf(0.8, float(ch.get_meta("cd_max", 2.0)))
				if ch.has_meta("cd_curtain"):
					var curt_s: ColorRect = ch.get_meta("cd_curtain", null) as ColorRect
					if is_instance_valid(curt_s):
						curt_s.size.y = 60.0 * clampf(rem_s / max_s, 0.0, 1.0)
				if cl_n != null and is_instance_valid(cl_n):
					if rem_s > 0.05:
						cl_n.text = "%.1fs" % rem_s
						cl_n.add_theme_color_override("font_color", Color("#fbbf24"))
					else:
						cl_n.text = ""
				if bool(ch.get_meta("is_torv_active", false)) and ch.has_meta("slot_normal_sb"):
					var nsb: StyleBoxFlat = ch.get_meta("slot_normal_sb", null) as StyleBoxFlat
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
	sync_phase4_chain_panel()


func trigger_portrait_expression(kind: String, intensity: float = 1.0, dir_x: float = 0.0) -> void:
	if ui == null:
		return
	if kind in ["HIT", "HEAVY_HIT", "FLINCH"]:
		ui._pp_hit_flash = maxf(float(ui._pp_hit_flash), clampf(intensity, 0.35, 1.0))
	elif kind in ["PARRY", "APEX", "CRIT"]:
		ui._pp_hit_flash = maxf(float(ui._pp_hit_flash), clampf(0.45 * intensity, 0.0, 1.0))
	if kind in ["BATTLE_ROAR", "APEX"]:
		trigger_portrait_roar(1.10)
	elif kind == "HEAVY_ATTACK":
		trigger_portrait_roar(0.62)
	elif kind == "COMBO" and intensity >= 1.05:
		trigger_portrait_roar(0.75)
	var lp: LivePortrait3D = ui.live_portrait as LivePortrait3D
	if lp != null and is_instance_valid(lp) and not _is_painted_portrait_active():
		lp.trigger_expression(kind, intensity, dir_x)


func trigger_portrait_hair_gust(strength: float = 1.0, dir_x: float = 0.0) -> void:
	if ui == null:
		return
	var lp: LivePortrait3D = ui.live_portrait as LivePortrait3D
	if lp != null and is_instance_valid(lp) and not _is_painted_portrait_active():
		lp.trigger_hair_gust(strength, dir_x)


func glance_portrait_toward(dir_x: float, dir_y: float = 0.0, duration: float = 0.42) -> void:
	if ui == null:
		return
	var lp: LivePortrait3D = ui.live_portrait as LivePortrait3D
	if lp != null and is_instance_valid(lp) and not _is_painted_portrait_active():
		lp.glance_toward(dir_x, dir_y, duration)


func set_portrait_arena_state(fire_glow: float, wet_level: float, soot_level: float, slow_mo: float) -> void:
	if ui == null:
		return
	ui._pp_fire_glow = clampf(fire_glow, 0.0, 1.0)
	ui._pp_slow_mo = clampf(slow_mo, 0.0, 1.0)
	var lp: LivePortrait3D = ui.live_portrait as LivePortrait3D
	if lp != null and is_instance_valid(lp) and not _is_painted_portrait_active():
		lp.set_arena_state(fire_glow, wet_level, soot_level, slow_mo)


func sync_portrait_state(vitality: float, fire_glow: float, wet_level: float, soot_level: float, slow_mo: float, aim_yaw: float, aim_pitch: float, cold_breath: float = 0.0, combat_intensity: float = 0.0) -> void:
	if ui == null:
		return
	ui._pp_vitality = clampf(vitality, 0.0, 1.0)
	ui._pp_fire_glow = clampf(fire_glow, 0.0, 1.0)
	ui._pp_slow_mo = clampf(slow_mo, 0.0, 1.0)
	_portrait_use_vit_override = true
	if m != null and m.get("player_ent") is Dictionary and not (m.player_ent as Dictionary).is_empty():
		_portrait_last_ent_hp = int((m.player_ent as Dictionary).get("hp", 1))
	var lp: LivePortrait3D = ui.live_portrait as LivePortrait3D
	if lp != null and is_instance_valid(lp) and not _is_painted_portrait_active():
		lp.set_vitality(vitality)
		lp.set_arena_state(fire_glow, wet_level, soot_level, slow_mo)
		lp.set_aim_look(aim_yaw, aim_pitch)
		lp.set_cold_breath(cold_breath)
		lp.set_combat_intensity(combat_intensity)


func set_portrait_world_backdrop(tex: Texture2D, blend: float = 1.0) -> void:
	if ui == null:
		return
	var lp: LivePortrait3D = ui.live_portrait as LivePortrait3D
	if lp != null and is_instance_valid(lp) and not _is_painted_portrait_active():
		lp.set_live_world_backdrop(tex, blend)


func set_portrait_world_backdrop_sync(updated_this_frame: bool, active_60hz: bool) -> void:
	if ui == null:
		return
	var lp: LivePortrait3D = ui.live_portrait as LivePortrait3D
	if lp != null and is_instance_valid(lp) and not _is_painted_portrait_active() and lp.has_method("set_live_world_backdrop_sync"):
		lp.set_live_world_backdrop_sync(updated_this_frame, active_60hz)


func sync_portrait_world_lighting(data: Dictionary) -> void:
	if ui == null:
		return
	var conceal: float = clampf(float(data.get("stealth_conceal", 0.0)), 0.0, 1.0)
	ui._pp_stealth = conceal
	# Feed dynamic DioramaGI / Foundry proximity relight straight into the 2.5D painted portrait shader
	var fire_amt: float = clampf(float(data.get("fire_amt", 0.0)), 0.0, 1.0)
	var warm_w: float = clampf(maxf(fire_amt, float(ui._pp_fire_glow) * 0.85), 0.0, 1.0)
	var env_col: Color = ENV_TINT_COOL.lerp(ENV_TINT_WARM, warm_w)
	var bounce_v: Variant = data.get("bounce_col", null)
	if bounce_v is Color:
		var bc: Color = bounce_v as Color
		var bc_max: float = maxf(bc.r, maxf(bc.g, bc.b))
		if bc_max > 0.04:
			var bc_norm := Color(bc.r / bc_max, bc.g / bc_max, bc.b / bc_max)
			env_col = env_col.lerp(bc_norm, 0.32)
	_env_tint_target = env_col
	_env_strength_target = clampf(lerpf(0.32, 0.86, warm_w) * (1.0 - conceal * 0.45), 0.16, 0.88)
	_env_world_lit_active = true
	var lp: LivePortrait3D = ui.live_portrait as LivePortrait3D
	if lp != null and is_instance_valid(lp) and not _is_painted_portrait_active() and lp.has_method("set_world_lighting"):
		lp.set_world_lighting(data)
	if float(ui._combo_border_timer) <= 0.0 and str(ui._combo_border_phase).is_empty():
		var want_stealth_border: bool = conceal > 0.45
		if want_stealth_border and not bool(ui._portrait_stealth_border_active):
			ui._portrait_stealth_border_active = true
			_apply_portrait_border_style(Color("#4a6694"), 3, 0.38, 7)
		elif (not want_stealth_border) and bool(ui._portrait_stealth_border_active):
			ui._portrait_stealth_border_active = false
			_apply_portrait_border_style(Color("#d4a44a"), 2, 0.0, 0)


func trigger_portrait_spell_flash(col: Color, dir_x: float = 0.0, intensity: float = 1.0) -> void:
	if ui == null:
		return
	var lp: LivePortrait3D = ui.live_portrait as LivePortrait3D
	if lp != null and is_instance_valid(lp) and not _is_painted_portrait_active() and lp.has_method("trigger_spell_flash"):
		lp.trigger_spell_flash(col, dir_x, intensity)


func set_portrait_anticipation(charge_ratio: float) -> void:
	if ui == null:
		return
	var lp: LivePortrait3D = ui.live_portrait as LivePortrait3D
	if lp != null and is_instance_valid(lp) and not _is_painted_portrait_active() and lp.has_method("set_anticipation"):
		lp.set_anticipation(charge_ratio)


func _apply_portrait_frame_scale() -> void:
	if ui == null:
		return
	var pf: PanelContainer = ui._portrait_frame_panel as PanelContainer
	if pf == null or not is_instance_valid(pf):
		return
	if pf.size.x > 0.0 and pf.size.y > 0.0:
		pf.pivot_offset = pf.size * 0.5
	var pop: float = float(ui._portrait_frame_pop)
	pf.scale = Vector2(pop, pop)


func _apply_portrait_border_style(col: Color, width_px: int, glow_alpha: float = 0.0, glow_size: int = 0) -> void:
	if ui == null:
		return
	var sb: StyleBoxFlat = ui._portrait_frame_sb as StyleBoxFlat
	if sb == null:
		return
	sb.border_color = col
	sb.border_width_left = width_px
	sb.border_width_right = width_px
	sb.border_width_top = width_px
	sb.border_width_bottom = width_px
	if glow_alpha > 0.01 and glow_size > 0:
		sb.shadow_color = Color(col.r, col.g, col.b, glow_alpha)
		sb.shadow_size = glow_size
		sb.shadow_offset = Vector2.ZERO
	else:
		sb.shadow_color = Color(0.0, 0.0, 0.02, 0.85)
		sb.shadow_size = 8
		sb.shadow_offset = Vector2(2, 3)


func notify_combo_beat(phase: String, combo_name: String, grade: String, accent_col: Color, dir_v: Vector2 = Vector2.RIGHT) -> void:
	if ui == null:
		return
	ui._combo_border_phase = phase
	var combo_lbl: Label = ui._portrait_combo_lbl as Label
	match phase:
		"STEP":
			ui._combo_border_timer = 0.52
			_apply_portrait_border_style(Color("#e59838"), 3, 0.42, 6)
			glance_portrait_toward(dir_v.x, dir_v.y, 0.34)
			set_portrait_anticipation(0.55)
		"GLINT_OPEN":
			ui._combo_border_timer = 0.44
			_apply_portrait_border_style(Color("#fef08a"), 5, 0.95, 15)
			ui._portrait_frame_pop = 1.045
			_apply_portrait_frame_scale()
			set_portrait_anticipation(1.0)
			trigger_portrait_spell_flash(Color("#fde047"), dir_v.x, 1.22)
			if combo_lbl != null and is_instance_valid(combo_lbl):
				combo_lbl.text = "★ GLINT!"
				combo_lbl.add_theme_color_override("font_color", Color("#fef08a"))
				combo_lbl.visible = true
				ui._combo_lbl_timer = 0.38
		"FINISHER":
			ui._combo_border_timer = 0.72
			_apply_portrait_border_style(accent_col, 5, 0.92, 14)
			ui._portrait_frame_pop = 1.055
			_apply_portrait_frame_scale()
			set_portrait_anticipation(0.0)
			trigger_portrait_expression("APEX" if grade == "PERFECT" else "COMBO", 1.25, dir_v.x)
			trigger_portrait_hair_gust(1.15, dir_v.x)
			trigger_portrait_spell_flash(accent_col, dir_v.x, 1.35)
			if combo_lbl != null and is_instance_valid(combo_lbl):
				combo_lbl.text = "★ PERFECT!" if grade == "PERFECT" else ("✦ %s" % combo_name.left(13))
				combo_lbl.add_theme_color_override("font_color", Color("#fef08a") if grade == "PERFECT" else accent_col.lightened(0.22))
				combo_lbl.visible = true
				ui._combo_lbl_timer = 0.95
		"DROP":
			ui._combo_border_timer = 0.32
			ui._portrait_frame_pop = 1.0
			_apply_portrait_frame_scale()
			_apply_portrait_border_style(Color("#991b1b"), 2, 0.0, 0)
			set_portrait_anticipation(0.0)
			trigger_portrait_expression("FLINCH", 0.72, dir_v.x)
			if combo_lbl != null and is_instance_valid(combo_lbl):
				combo_lbl.visible = false
				ui._combo_lbl_timer = 0.0


func clear_combo_glint_border() -> void:
	if ui == null:
		return
	ui._combo_border_phase = ""
	ui._combo_border_timer = 0.0
	ui._portrait_frame_pop = 1.0
	_apply_portrait_frame_scale()
	var still_stealth: bool = false
	var lp: LivePortrait3D = ui.live_portrait as LivePortrait3D
	if lp != null and is_instance_valid(lp) and lp.has_method("get_diegetic_state"):
		still_stealth = float(lp.get_diegetic_state().get("stealth_conceal", 0.0)) > 0.45
	if still_stealth:
		ui._portrait_stealth_border_active = true
		_apply_portrait_border_style(Color("#4a6694"), 3, 0.38, 7)
	else:
		ui._portrait_stealth_border_active = false
		_apply_portrait_border_style(Color("#d4a44a"), 2, 0.0, 0)
	var combo_lbl: Label = ui._portrait_combo_lbl as Label
	if combo_lbl != null and is_instance_valid(combo_lbl) and float(ui._combo_lbl_timer) <= 0.0:
		combo_lbl.visible = false


func tick_combo_portrait_chrome(delta: float) -> void:
	if ui == null:
		return
	var pop: float = float(ui._portrait_frame_pop)
	if absf(pop - 1.0) > 0.0005:
		var dt_pop: float = maxf(0.0, delta)
		pop = lerpf(pop, 1.0, clampf(1.0 - exp(-dt_pop * 14.0), 0.0, 1.0))
		if absf(pop - 1.0) < 0.001:
			pop = 1.0
		ui._portrait_frame_pop = pop
		_apply_portrait_frame_scale()
	if float(ui._combo_lbl_timer) > 0.0:
		ui._combo_lbl_timer = maxf(0.0, float(ui._combo_lbl_timer) - delta)
		var combo_lbl: Label = ui._portrait_combo_lbl as Label
		if float(ui._combo_lbl_timer) <= 0.0 and combo_lbl != null and is_instance_valid(combo_lbl):
			combo_lbl.visible = false
	if float(ui._combo_border_timer) > 0.0:
		ui._combo_border_timer = maxf(0.0, float(ui._combo_border_timer) - delta)
		if float(ui._combo_border_timer) <= 0.0 and str(ui._combo_border_phase) != "GLINT_OPEN":
			clear_combo_glint_border()


func get_portrait_combo_border_width() -> int:
	if ui == null:
		return 2
	var sb: StyleBoxFlat = ui._portrait_frame_sb as StyleBoxFlat
	return sb.border_width_left if sb != null else 2


func get_portrait_combo_phase() -> String:
	if ui == null:
		return ""
	return str(ui._combo_border_phase)


func layout_boss_bar(vp_w_override: float = -1.0) -> void:
	if m == null or ui == null or m.boss_bar_panel == null or not is_instance_valid(m.boss_bar_panel):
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
	var boss_rim: ColorRect = ui._boss_rim as ColorRect
	var boss_bg: ColorRect = ui._boss_bg as ColorRect
	var boss_trail: ColorRect = ui._boss_trail_fill as ColorRect
	if vp_w < 1440.0:
		var bar_w: float = 420.0
		var inner_rim_w: float = 392.0
		ui._boss_bar_fill_max_w = inner_rim_w - 4.0
		if boss_rim != null and is_instance_valid(boss_rim):
			boss_rim.custom_minimum_size = Vector2(inner_rim_w, 15.0)
			boss_rim.size.x = inner_rim_w
		if boss_bg != null and is_instance_valid(boss_bg):
			boss_bg.size.x = inner_rim_w - 2.0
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
		ui._boss_bar_fill_max_w = 416.0
		if boss_rim != null and is_instance_valid(boss_rim):
			boss_rim.custom_minimum_size = Vector2(inner_rim_w_w, 15.0)
			boss_rim.size.x = inner_rim_w_w
		if boss_bg != null and is_instance_valid(boss_bg):
			boss_bg.size.x = 418.0
		m.boss_bar_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
		m.boss_bar_panel.offset_left = -224.0
		m.boss_bar_panel.offset_right = 224.0
		m.boss_bar_panel.offset_top = top_y
		m.boss_bar_panel.offset_bottom = top_y + 56.0
		m.boss_bar_panel.size = Vector2(448.0, 56.0)
	var fill_max: float = float(ui._boss_bar_fill_max_w)
	if m.boss_bar_fill != null and is_instance_valid(m.boss_bar_fill):
		m.boss_bar_fill.size.x = minf(m.boss_bar_fill.size.x, fill_max)
	if boss_trail != null and is_instance_valid(boss_trail):
		boss_trail.size.x = minf(boss_trail.size.x, fill_max)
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
	if m == null or ui == null or m.boss_bar_label == null or not is_instance_valid(m.boss_bar_label):
		return
	if ent.is_empty():
		if m.boss_bar_label.text.strip_edges().is_empty():
			m.boss_bar_label.text = "OVERSEER"
		return
	var fill_max: float = float(ui._boss_bar_fill_max_w)
	var bhp: int = int(ent.get("hp", 0))
	var bmax: int = maxi(1, int(ent.get("max_hp", maxi(1, bhp))))
	var bratio: float = clampf(float(bhp) / float(bmax), 0.0, 1.0)
	var bw_now: float = fill_max * bratio
	m.boss_bar_label.text = _format_boss_bar_title(ent)
	if m.boss_bar_fill != null and is_instance_valid(m.boss_bar_fill):
		m.boss_bar_fill.size.x = bw_now
	var boss_trail: ColorRect = ui._boss_trail_fill as ColorRect
	if boss_trail != null and is_instance_valid(boss_trail):
		var cur_tw: float = minf(boss_trail.size.x, fill_max)
		if snap_trail or cur_tw < bw_now:
			boss_trail.size.x = bw_now
		else:
			boss_trail.size.x = minf(lerpf(cur_tw, bw_now, 0.22), fill_max)


func refresh_boss_bar() -> void:
	if m == null or ui == null or m.boss_bar_panel == null or not is_instance_valid(m.boss_bar_panel):
		return
	var hide_for_mm_edit: bool = (bool(m.get("is_map_maker_mode")) and m.map_maker != null and bool(m.map_maker.is_editing))
	var allow_show: bool = (not hide_for_mm_edit) and (not bool(m.get("clip_mode"))) and (not bool(m.get("intro_pan_active")))
	var visible_boss: Dictionary = _pick_boss_bar_entity(false) if allow_show else {}
	var was_visible: bool = m.boss_bar_panel.visible
	var want_visible: bool = allow_show and (not visible_boss.is_empty())
	ui._updating_boss_bar = true
	m.boss_bar_panel.visible = want_visible
	ui._updating_boss_bar = false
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


func _is_whisper_active() -> bool:
	if m == null:
		return false
	var wui = m.get("wow_ui")
	if wui == null or not is_instance_valid(wui):
		return false
	if wui.has_method("is_overlook_whisper_open") and bool(wui.call("is_overlook_whisper_open")):
		return true
	var w_root: Control = wui.get("_whisper_root") as Control
	return w_root != null and is_instance_valid(w_root) and w_root.visible


func _resolve_whisper_rect(vp_size: Vector2) -> Rect2:
	var vp_sz := vp_size if (vp_size.x > 64.0 and vp_size.y > 64.0) else Vector2(1280.0, 720.0)
	var w: float = minf(680.0, maxf(260.0, vp_sz.x - 160.0))
	var h: float = 54.0
	var x: float = (vp_sz.x - w) * 0.5
	var y: float = vp_sz.y - 148.0 - h
	var ability_top: float = vp_sz.y - 120.0
	if m != null:
		var wui = m.get("wow_ui")
		if wui != null and is_instance_valid(wui):
			var w_root: Control = wui.get("_whisper_root") as Control
			if w_root != null and is_instance_valid(w_root):
				if w_root.size.x > 16.0:
					w = w_root.size.x
				if w_root.size.y > 16.0:
					h = maxf(h, w_root.size.y)
				if w_root.position.y > 16.0:
					x = w_root.position.x
					y = w_root.position.y
			var w_lbl: Control = wui.get("_whisper_lbl") as Control
			if w_lbl != null and is_instance_valid(w_lbl):
				h = maxf(h, w_lbl.get_combined_minimum_size().y + 14.0)
	# Never intersect bottom ability bar (which starts at vp_sz.y - 120.0)
	y = maxf(90.0, minf(y, ability_top - 16.0 - h))
	# Clear bottom-left inspect_panel (>= 18 px gap, x >= 300.0 on 1280x720)
	var min_wx: float = 300.0 if vp_sz.x >= 1200.0 else 16.0
	if m != null and m.inspect_panel != null and is_instance_valid(m.inspect_panel):
		var ip_c: Control = m.inspect_panel as Control
		var ip_w: float = clampf(maxf(ip_c.size.x, ip_c.offset_right - ip_c.offset_left), 0.0, 268.0)
		if ip_w > 1.0:
			min_wx = maxf(min_wx, ip_c.offset_left + ip_w + 18.0)
	if x < min_wx:
		x = min_wx
		w = minf(w, maxf(260.0, vp_sz.x - x - 16.0))
	return Rect2(Vector2(x, y), Vector2(w, h))


func mediate_subtitle_and_whisper_rects(vp_size: Vector2) -> void:
	if m == null:
		return
	var vp_sz := vp_size
	if vp_sz.x <= 64.0 or vp_sz.y <= 64.0:
		if m.is_inside_tree() and m.get_viewport() != null:
			vp_sz = m.get_viewport_rect().size
		if vp_sz.x <= 64.0 or vp_sz.y <= 64.0:
			vp_sz = Vector2(1280.0, 720.0)

	var whisper_rect: Rect2 = _resolve_whisper_rect(vp_sz)
	var wui = m.get("wow_ui")
	if wui != null and is_instance_valid(wui):
		var w_root: Control = wui.get("_whisper_root") as Control
		if w_root != null and is_instance_valid(w_root):
			w_root.set_anchors_preset(Control.PRESET_TOP_LEFT, true)
			w_root.position = whisper_rect.position
			w_root.size = whisper_rect.size

	var sub_lbl: Label = m.lbl_subtitle as Label
	if sub_lbl == null or not is_instance_valid(sub_lbl):
		return
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.custom_minimum_size = Vector2(600.0, 0.0)
	sub_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	sub_lbl.offset_left = -300.0
	sub_lbl.offset_right = 300.0
	sub_lbl.size.x = 600.0
	var sub_h: float = maxf(30.0, sub_lbl.get_combined_minimum_size().y)
	if _is_whisper_active():
		var max_bottom_y: float = whisper_rect.position.y - SUBTITLE_WHISPER_MIN_GAP_PX
		var bottom_off: float = minf(-238.0, max_bottom_y - vp_sz.y)
		sub_lbl.offset_bottom = bottom_off
		sub_lbl.offset_top = bottom_off - sub_h
	else:
		sub_lbl.offset_bottom = -210.0
		sub_lbl.offset_top = minf(-238.0, -210.0 - sub_h)
	sub_lbl.size.y = sub_h


func get_hud_rects_1280x720() -> Dictionary:
	var vp_sz := Vector2(1280.0, 720.0)
	mediate_subtitle_and_whisper_rects(vp_sz)

	var whisper_rect: Rect2 = _resolve_whisper_rect(vp_sz)

	var sub_rect := Rect2(Vector2(340.0, 482.0), Vector2(600.0, 28.0))
	if m != null and m.lbl_subtitle != null and is_instance_valid(m.lbl_subtitle):
		var sl: Label = m.lbl_subtitle
		var sx: float = vp_sz.x * 0.5 + sl.offset_left
		var sw: float = sl.offset_right - sl.offset_left
		var sy: float = vp_sz.y + sl.offset_top
		var sh: float = sl.offset_bottom - sl.offset_top
		sub_rect = Rect2(Vector2(sx, sy), Vector2(sw, sh))

	var ability_rect := Rect2(Vector2(120.0, 600.0), Vector2(1040.0, 110.0))
	if m != null:
		var dock_ctrl: Control = null
		if m.hud_chrome_nodes.size() >= 4 and is_instance_valid(m.hud_chrome_nodes[3]):
			dock_ctrl = m.hud_chrome_nodes[3]
		elif m.ability_bar != null and is_instance_valid(m.ability_bar):
			dock_ctrl = m.ability_bar
		if dock_ctrl != null and is_instance_valid(dock_ctrl):
			if is_equal_approx(dock_ctrl.anchor_bottom, 1.0):
				var ax: float = vp_sz.x * dock_ctrl.anchor_left + dock_ctrl.offset_left
				var aw: float = maxf(dock_ctrl.size.x, dock_ctrl.offset_right - dock_ctrl.offset_left)
				var ay: float = vp_sz.y + dock_ctrl.offset_top
				var ah: float = maxf(dock_ctrl.size.y, dock_ctrl.offset_bottom - dock_ctrl.offset_top)
				ability_rect = Rect2(Vector2(ax, ay), Vector2(aw, ah))
			elif dock_ctrl.is_inside_tree():
				var gr: Rect2 = dock_ctrl.get_global_rect()
				if gr.size.x > 16.0 and gr.size.y > 16.0:
					ability_rect = gr

	var boss_rect := Rect2()
	if m != null and m.boss_bar_panel != null and is_instance_valid(m.boss_bar_panel):
		var bb: Control = m.boss_bar_panel
		var bx: float = (vp_sz.x * bb.anchor_left) + bb.offset_left
		var bw: float = maxf(bb.size.x, bb.offset_right - bb.offset_left)
		var by: float = bb.offset_top
		var bh: float = maxf(bb.size.y, bb.offset_bottom - bb.offset_top)
		boss_rect = Rect2(Vector2(bx, by), Vector2(bw, bh))

	var inspect_rect := Rect2(Vector2(14.0, 504.0), Vector2(264.0, 112.0))
	if m != null and m.inspect_panel != null and is_instance_valid(m.inspect_panel):
		var ip: Control = m.inspect_panel
		var ix: float = ip.offset_left
		var iw: float = minf(maxf(ip.size.x, ip.offset_right - ip.offset_left), 268.0)
		if iw <= 1.0:
			iw = clampf(ip.get_combined_minimum_size().x, 264.0, 268.0)
		var ih: float = maxf(ip.size.y, maxf(ip.get_combined_minimum_size().y, ip.offset_bottom - ip.offset_top))
		if ih <= 1.0:
			ih = 112.0
		var ibot: float = vp_sz.y + ip.offset_bottom
		var iy: float = ibot - ih
		inspect_rect = Rect2(Vector2(ix, iy), Vector2(iw, ih))

	return {
		"subtitle_rect": sub_rect,
		"whisper_rect": whisper_rect,
		"ability_bar_rect": ability_rect,
		"boss_bar_rect": boss_rect,
		"inspect_rect": inspect_rect,
		"subtitle_whisper_gap_px": whisper_rect.position.y - sub_rect.end.y,
		"whisper_ability_gap_px": ability_rect.position.y - whisper_rect.end.y,
		"inspect_whisper_gap_px": whisper_rect.position.x - inspect_rect.end.x,
	}


static func _sanitize_gothic_text(raw: String) -> String:
	var out: String = ""
	for i in range(raw.length()):
		var cp: int = raw.unicode_at(i)
		if cp < 0x2600 or cp == 0x2726:
			out += raw.substr(i, 1)
	return out.strip_edges()


func _resolve_foundry_act_state() -> int:
	if not _is_foundry_hud_context():
		return 1
	var liv: Variant = m.get("living")
	if liv != null and is_instance_valid(liv):
		var liv_obj: Object = liv as Object
		var liv_active: bool = bool(liv_obj.call("is_active_foundry")) if liv_obj.has_method("is_active_foundry") else false
		if liv_active:
			var la: int = int(liv_obj.call("get_foundry_act")) if liv_obj.has_method("get_foundry_act") else int(liv_obj.get("_act"))
			return clampi(la, 1, 3)
	var sd: Variant = m.get("slice_director")
	if sd != null and (sd as Object).has_method("get_foundry_act"):
		return clampi(int((sd as Object).call("get_foundry_act")), 1, 3)
	return 1


func _is_foundry_hud_context() -> bool:
	if m == null or not is_instance_valid(m):
		return false
	if bool(m.get("is_puzzle_mode")) or bool(m.get("is_sandbox_mode")):
		return false
	var sd: Variant = m.get("slice_director")
	if sd != null and (sd as Object).has_method("is_foundry_slice_active"):
		if bool((sd as Object).call("is_foundry_slice_active")):
			return true
	var slug_ok: bool = str(m.get("active_campaign_map_slug")) == "crucible_foundry_grand_01"
	if slug_ok:
		return true
	if m.has_method("is_foundry_floor") and bool(m.call("is_foundry_floor")):
		return true
	var cb_v: Variant = m.get("current_biome")
	if cb_v is String:
		var cb_s: String = str(cb_v).strip_edges().to_upper()
		if cb_s == "FOUNDRY":
			return true
		if not cb_s.is_empty():
			return false
	elif cb_v is Dictionary:
		var cb_d: Dictionary = cb_v as Dictionary
		var cb_chap: int = int(cb_d.get("chapter", 0))
		var cb_id: String = str(cb_d.get("id", "")).strip_edges().to_upper()
		if cb_chap >= 5 or cb_id == "FOUNDRY":
			return true
		if cb_chap in [1, 2, 3, 4] and cb_id != "FOUNDRY":
			return false
	if m.has_method("is_foundry_chapter"):
		return bool(m.call("is_foundry_chapter"))
	var liv: Variant = m.get("living")
	if liv != null and is_instance_valid(liv):
		var liv_obj: Object = liv as Object
		if liv_obj.has_method("is_active_foundry") and bool(liv_obj.call("is_active_foundry")):
			return true
		if liv_obj.has_method("is_active") and bool(liv_obj.call("is_active")):
			return true
	return false


func _ensure_phase4_chain_panel() -> bool:
	if m == null or not is_instance_valid(m):
		return false
	var hud_layer: CanvasLayer = m.get("hud") as CanvasLayer
	if hud_layer == null or not is_instance_valid(hud_layer):
		return false
	if _phase4_chain_panel != null and is_instance_valid(_phase4_chain_panel):
		if _phase4_chain_panel.get_parent() != hud_layer:
			if _phase4_chain_panel.get_parent() != null:
				_phase4_chain_panel.get_parent().remove_child(_phase4_chain_panel)
			hud_layer.add_child(_phase4_chain_panel)
		return true

	var lbl := Label.new()
	lbl.name = "Phase4ChainPanel"
	if m.obj_panel != null and is_instance_valid(m.obj_panel) and m.obj_panel.theme != null:
		lbl.theme = m.obj_panel.theme
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	lbl.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	lbl.custom_minimum_size = Vector2(236.0, 0.0)
	lbl.offset_left = -256.0
	lbl.offset_right = -14.0
	lbl.offset_top = 240.0
	lbl.offset_bottom = 296.0
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.visible = false
	if _p4_card_sb == null:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.055, 0.048, 0.058, 0.91)
		sb.border_color = Color("#c89336")
		sb.set_border_width_all(1)
		sb.border_width_top = 2
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 6.0
		sb.content_margin_bottom = 6.0
		_p4_card_sb = sb
	hud_layer.add_child(lbl)
	_phase4_chain_panel = lbl
	_p4_ui_cache_key = ""
	_p4_cache_vis = false
	_p4_cache_has_sb = false
	_p4_cache_top_y = -1.0
	return true


func sync_phase4_chain_panel() -> void:
	var act_idx: int = _resolve_foundry_act_state()
	var disc_cnt: int = 0
	var tot_cnt: int = 5
	var raw_stamp_str: String = ""
	var max_links: int = 0
	var ec_obj: Object = null
	if m != null and is_instance_valid(m):
		var ec: Variant = m.get("emergent_chains")
		if ec != null:
			ec_obj = ec as Object
			if ec_obj.has_method("get_discovered_count"):
				disc_cnt = int(ec_obj.call("get_discovered_count"))
			if ec_obj.has_method("get_total_count"):
				tot_cnt = maxi(1, int(ec_obj.call("get_total_count")))
			var raw_stamp: Variant = null
			if ec_obj.has_method("get_last_epitaph_stamp"):
				raw_stamp = ec_obj.call("get_last_epitaph_stamp")
			else:
				raw_stamp = ec_obj.get("last_epitaph_stamp")
			if raw_stamp != null:
				raw_stamp_str = str(raw_stamp).strip_edges()
			if raw_stamp_str.is_empty() and ec_obj.has_method("get_foundry_epitaph"):
				max_links = int(ec_obj.call("get_max_chain_links")) if ec_obj.has_method("get_max_chain_links") else 0
				if disc_cnt > 0 or max_links >= 3:
					raw_stamp_str = str(ec_obj.call("get_foundry_epitaph")).strip_edges()

	var cache_key: String = "%d|%d|%d|%s" % [act_idx, disc_cnt, tot_cnt, raw_stamp_str]
	if cache_key != _p4_cache_key:
		_p4_cache_key = cache_key
		_p4_cache_epitaph = "" if raw_stamp_str.is_empty() else _sanitize_gothic_text(raw_stamp_str)
		var act_badge_sum: String = "ACT I: SMELTING"
		if act_idx == 2:
			act_badge_sum = "ACT II: OVERSTOKE"
		elif act_idx >= 3:
			act_badge_sum = "ACT III: UNSEALED"
		var summary: String = "%s · CLOCKWORK CHAINS: %d / %d" % [act_badge_sum, disc_cnt, tot_cnt]
		if not _p4_cache_epitaph.is_empty():
			summary += " — %s" % _p4_cache_epitaph
		_phase4_last_summary = summary

	if not _ensure_phase4_chain_panel():
		return

	var text_dirty: bool = (cache_key != _p4_ui_cache_key)
	if text_dirty:
		_p4_ui_cache_key = cache_key
		var act_badge: String = "ACT I: SMELTING"
		var act_glyph: String = "◆"
		if act_idx == 2:
			act_badge = "ACT II: OVERSTOKE"
			act_glyph = "◆"
		elif act_idx >= 3:
			act_badge = "ACT III: UNSEALED"
			act_glyph = "✦"
		var epitaph_txt: String = _p4_cache_epitaph
		var panel_txt: String = "%s %s\n◇ CLOCKWORK CHAINS: %d / %d" % [act_glyph, act_badge, disc_cnt, tot_cnt]
		if not epitaph_txt.is_empty():
			var dash_idx: int = epitaph_txt.find(" — ")
			var compact_epi: String = epitaph_txt.substr(0, dash_idx).strip_edges() if dash_idx >= 0 else epitaph_txt
			if not compact_epi.is_empty():
				var pref: String = "" if (compact_epi.begins_with("✦") or compact_epi.begins_with("◇") or compact_epi.begins_with("◆")) else "✦ "
				panel_txt += "\n%s%s" % [pref, compact_epi]
		_phase4_chain_panel.text = panel_txt
		var p4_col: Color = Color("#fef08a") if not epitaph_txt.is_empty() else (
			Color("#7be098") if disc_cnt >= tot_cnt else (
				Color("#fbbf24") if (disc_cnt > 0 or act_idx >= 2) else Color("#e7dfd0")
			)
		)
		_phase4_chain_panel.add_theme_color_override("font_color", p4_col)
		var want_sb: bool = not epitaph_txt.is_empty()
		if want_sb != _p4_cache_has_sb:
			_p4_cache_has_sb = want_sb
			if want_sb and _p4_card_sb != null:
				_phase4_chain_panel.add_theme_stylebox_override("normal", _p4_card_sb)
			else:
				_phase4_chain_panel.remove_theme_stylebox_override("normal")

	var prev_expanded_pulse: bool = is_chain_hud_expanded()
	if disc_cnt > _p4_prev_disc_cnt or act_idx > _p4_prev_act_idx or (not raw_stamp_str.is_empty() and raw_stamp_str != _p4_prev_stamp):
		_chain_panel_pulse_t = 4.5
	_p4_prev_disc_cnt = disc_cnt
	_p4_prev_act_idx = act_idx
	_p4_prev_stamp = raw_stamp_str
	var now_expanded_pulse: bool = is_chain_hud_expanded()
	if now_expanded_pulse and not prev_expanded_pulse and not _p4_refreshing_pulse and ui != null and ui.has_method("refresh_hud"):
		_p4_refreshing_pulse = true
		ui.refresh_hud()
		_p4_refreshing_pulse = false

	var hide_for_mm_edit: bool = (bool(m.get("is_map_maker_mode")) and m.get("map_maker") != null and bool(m.get("map_maker").get("is_editing")))
	var title_hidden: bool = (ui != null and (bool(ui.get("_title_hud_hidden")) or bool(ui.get("_title_open"))))
	var sd_vista: Variant = m.get("slice_director")
	var vista_or_flyin: bool = (
		sd_vista != null
		and (
			((sd_vista as Object).has_method("is_title_vista_active") and bool((sd_vista as Object).call("is_title_vista_active")))
			or ((sd_vista as Object).has_method("is_title_fly_in_active") and bool((sd_vista as Object).call("is_title_fly_in_active")))
		)
	)
	var hud_vis: bool = (m.hud != null and is_instance_valid(m.hud) and m.hud.visible)
	var show_p4: bool = (
		hud_vis
		and not title_hidden
		and not vista_or_flyin
		and not bool(m.get("clip_mode"))
		and not bool(m.get("intro_pan_active"))
		and not bool(m.get("is_puzzle_mode"))
		and not bool(m.get("is_sandbox_mode"))
		and not hide_for_mm_edit
		and _is_foundry_hud_context()
		and now_expanded_pulse
	)
	if show_p4 != _p4_cache_vis:
		_p4_cache_vis = show_p4
		_phase4_chain_panel.visible = show_p4
		if show_p4:
			text_dirty = true
	if show_p4:
		var top_y: float = 74.0
		if m.obj_panel != null and is_instance_valid(m.obj_panel) and m.obj_panel.visible:
			var obj_h: float = maxf(m.obj_panel.size.y, m.obj_panel.get_combined_minimum_size().y)
			top_y = m.obj_panel.offset_top + obj_h + 8.0
		if text_dirty or not is_equal_approx(top_y, _p4_cache_top_y):
			_p4_cache_top_y = top_y
			var p4_h: float = maxf(42.0, _phase4_chain_panel.get_combined_minimum_size().y)
			_phase4_chain_panel.offset_top = top_y
			_phase4_chain_panel.offset_bottom = top_y + p4_h


func get_hud_chain_summary_text() -> String:
	sync_phase4_chain_panel()
	return _phase4_last_summary
