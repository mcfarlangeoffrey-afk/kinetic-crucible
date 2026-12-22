extends SceneTree

## Kinetic Crucible — Native-3D Vertical Slice Fast Verification Suite (< 60 s)
## Run via:
##   <godot-console> --headless --quit-after 70 --script res://tests/vertical_slice_suite.gd

const VERTICAL_SLICE_MODULES: Array[String] = [
	"res://scripts/vertical_slice/FoundryCameraRig3D.gd",
	"res://scripts/vertical_slice/FoundryLightingRig3D.gd",
	"res://scripts/vertical_slice/FoundryCombatVFX3D.gd",
	"res://scripts/vertical_slice/FoundryHUDController.gd",
	"res://scripts/vertical_slice/FoundrySliceDirector.gd",
]

const LEAKED_STUDIO_TEXTS: Array[String] = [
	"EDIT [P]",
	"EDIT MAP [P]",
	"PLAYTEST [P]",
	"STUDIO [P]",
	"Map Studio [Tab]",
	"1 STAN",
	"2 HARD",
	"3 APEX",
]

const STUDIO_TAB_TEXTS: Array[String] = [
	"Terrain",
	"Obstacles",
	"Props/FX",
	"Foes",
	"Stamps",
	"Lenses",
	"Map/Check",
	"Files",
]

var _pass_count: int = 0
var _fail_count: int = 0
var _t0_usec: int = 0


func _initialize() -> void:
	_t0_usec = Time.get_ticks_usec()
	call_deferred("_run_suite")


func _check(cond: bool, label: String, dbg: String = "") -> bool:
	if cond:
		_pass_count += 1
		print("PASS: %s" % label)
		return true
	_fail_count += 1
	if dbg.is_empty():
		print("FAIL: %s" % label)
	else:
		print("FAIL: %s [%s]" % [label, dbg])
	return false


func _collect_visible_studio_buttons(root_n: Node) -> Array[String]:
	var hits: Array[String] = []
	if root_n == null or not is_instance_valid(root_n):
		return hits
	var stk: Array[Node] = [root_n]
	while not stk.is_empty():
		var cur: Node = stk.pop_back()
		if not is_instance_valid(cur) or cur.is_queued_for_deletion():
			continue
		if cur is CanvasItem and not (cur as CanvasItem).visible:
			continue
		if cur is CanvasLayer and not (cur as CanvasLayer).visible:
			continue
		if cur is Button:
			var txt: String = (cur as Button).text.strip_edges()
			if not txt.is_empty():
				for pat in LEAKED_STUDIO_TEXTS:
					if txt.contains(pat):
						hits.append(txt)
						break
				if STUDIO_TAB_TEXTS.has(txt):
					hits.append(txt)
		for ch in cur.get_children():
			stk.append(ch)
	return hits


func _count_live_nodes(root_n: Node, actors_root: Node) -> Vector2i:
	var mi_cnt: int = 0
	var omni_cnt: int = 0
	if root_n == null or not is_instance_valid(root_n):
		return Vector2i.ZERO
	var stk: Array[Node] = [root_n]
	while not stk.is_empty():
		var cur: Node = stk.pop_back()
		if not is_instance_valid(cur) or cur.is_queued_for_deletion():
			continue
		if cur is MeshInstance3D:
			mi_cnt += 1
		elif cur is OmniLight3D and (actors_root == null or not actors_root.is_ancestor_of(cur)):
			omni_cnt += 1
		for ch in cur.get_children():
			stk.append(ch)
	return Vector2i(mi_cnt, omni_cnt)


func _strip_shader_comments(src: String) -> String:
	var re_blk := RegEx.new()
	re_blk.compile("/\\*[\\s\\S]*?\\*/")
	var s1: String = re_blk.sub(src, " ", true)
	var re_ln := RegEx.new()
	re_ln.compile("//[^\\r\\n]*")
	return re_ln.sub(s1, " ", true)


func _shader_has_discard(res_path: String) -> bool:
	if not FileAccess.file_exists(res_path):
		return true
	var clean: String = _strip_shader_comments(FileAccess.get_file_as_string(res_path))
	var re_d := RegEx.new()
	re_d.compile("\\bdiscard\\b")
	return re_d.search(clean) != null


func _shader_light_has_pow_exp(res_path: String) -> bool:
	if not FileAccess.file_exists(res_path):
		return true
	var clean: String = _strip_shader_comments(FileAccess.get_file_as_string(res_path))
	var re_l := RegEx.new()
	re_l.compile("void\\s+light\\s*\\([^)]*\\)\\s*\\{")
	var m_re: RegExMatch = re_l.search(clean)
	if m_re == null:
		return false
	var start: int = m_re.get_end()
	var i: int = start
	var depth: int = 1
	while i < clean.length() and depth > 0:
		var ch: String = clean.substr(i, 1)
		if ch == "{":
			depth += 1
		elif ch == "}":
			depth -= 1
		i += 1
	var body: String = clean.substr(start, maxi(0, i - 1 - start))
	var re_op := RegEx.new()
	re_op.compile("\\b(pow|exp|exp2)\\s*\\(")
	return re_op.search(body) != null


func _count_pcm16_wav_imports(dir_path: String) -> Vector2i:
	var total: int = 0
	var ok: int = 0
	var da := DirAccess.open(dir_path)
	if da == null:
		return Vector2i(0, 0)
	da.list_dir_begin()
	var fn: String = da.get_next()
	while fn != "":
		if not da.current_is_dir() and fn.ends_with(".wav.import"):
			total += 1
			var txt: String = FileAccess.get_file_as_string(dir_path.path_join(fn))
			if txt.contains("compress/mode=0\n") or txt.contains("compress/mode=0\r\n") or txt.ends_with("compress/mode=0"):
				ok += 1
		fn = da.get_next()
	da.list_dir_end()
	return Vector2i(ok, total)


func _run_suite() -> void:
	await process_frame
	print("=== KINETIC CRUCIBLE — VERTICAL SLICE FAST SUITE ===")

	# --------------------------------------------------------------------------
	# 1. Foundry Clean Boot & Module Wiring
	# --------------------------------------------------------------------------
	var main_scene := load("res://scenes/Main.tscn") as PackedScene
	if not _check(main_scene != null, "1a-pre. Load res://scenes/Main.tscn"):
		quit(1)
		return
	var ma: Node2D = main_scene.instantiate() as Node2D
	root.add_child(ma)
	await process_frame

	ma.start_crucible_descent("torvald")
	if ma.ui != null:
		ma.ui.dismiss_modal_overlay()
	ma.finish_floor_intro_pan(true)

	_check(
		(not ma.is_map_maker_mode)
		and str(ma.active_campaign_map_slug) == "crucible_foundry_grand_01"
		and bool(ma.diorama_3d_enabled)
		and ma.diorama_3d != null
		and bool(ma.diorama_3d.active),
		"1a. Foundry clean boot (crucible_foundry_grand_01, Play mode, 3D active)",
		"mm=%s slug=%s d3_en=%s d3_act=%s" % [str(ma.is_map_maker_mode), str(ma.active_campaign_map_slug), str(ma.diorama_3d_enabled), str(ma.diorama_3d != null and ma.diorama_3d.active)]
	)

	var modules_wired: bool = (
		ma.slice_director is FoundrySliceDirector
		and ma.diorama_3d != null
		and ma.diorama_3d.camera_rig is FoundryCameraRig3D
		and ma.diorama_3d.lighting_rig is FoundryLightingRig3D
		and ma.diorama_3d.combat_vfx is FoundryCombatVFX3D
		and ma.ui != null
		and ma.ui.foundry_hud is FoundryHUDController
	)
	_check(modules_wired, "1b. All 5 scripts/vertical_slice/*.gd modules instantiated & attached")

	var timer_leaks: Array[String] = []
	for mod_path in VERTICAL_SLICE_MODULES:
		if not FileAccess.file_exists(mod_path):
			timer_leaks.append("missing:" + mod_path.get_file())
		else:
			var msrc: String = FileAccess.get_file_as_string(mod_path)
			if msrc.contains("SceneTreeTimer") or msrc.contains("create_timer"):
				timer_leaks.append(mod_path.get_file())
	_check(timer_leaks.is_empty(), "1c. Zero SceneTreeTimer / create_timer substrings in vertical_slice modules", str(timer_leaks))

	# --------------------------------------------------------------------------
	# 2. 2D Bypass, SubViewport Sleep & F8 Fallback
	# --------------------------------------------------------------------------
	var d3 = ma.diorama_3d
	d3.step(0.016)

	var world_layer: CanvasItem = ma.get_node_or_null("WorldLayer") as CanvasItem
	var layers_bypassed: bool = (world_layer != null and not world_layer.visible)
	for l_node in [ma.floor_layer, ma.surface_layer, ma.wall_layer, ma.entity_layer, ma.fx_layer]:
		if l_node == null or not is_instance_valid(l_node):
			layers_bypassed = false
			break
		if (l_node is CanvasItem and (l_node as CanvasItem).visible) or l_node.process_mode != Node.PROCESS_MODE_DISABLED:
			layers_bypassed = false
			break
	_check(layers_bypassed, "2a. WorldLayer & all 5 2D layers hidden + PROCESS_MODE_DISABLED in 3D mode")

	var prop_rigs: Array[SubViewport] = []
	var prop_sleep_bad: int = 0
	for pd in d3._mounted_props.values():
		if pd is Dictionary:
			var pr: Variant = (pd as Dictionary).get("prop_rig3d")
			if is_instance_valid(pr) and pr is SubViewport:
				var psv := pr as SubViewport
				prop_rigs.append(psv)
				if psv.size != Vector2i(2, 2) or psv.render_target_update_mode != SubViewport.UPDATE_DISABLED or psv.can_process():
					prop_sleep_bad += 1

	var actor_sleep_bad: int = 0
	var all_ents: Array = ma.entities.duplicate()
	if not ma.player_ent.is_empty() and not all_ents.has(ma.player_ent):
		all_ents.append(ma.player_ent)
	for ent_v in all_ents:
		if ent_v is Dictionary:
			var r3: Variant = (ent_v as Dictionary).get("rig3d")
			if is_instance_valid(r3) and r3 is SubViewport:
				var rsv := r3 as SubViewport
				if rsv.render_target_update_mode != SubViewport.UPDATE_DISABLED or rsv.process_mode != Node.PROCESS_MODE_PAUSABLE:
					actor_sleep_bad += 1

	var p_rig_vp: SubViewport = ma.player_ent.get("rig3d") as SubViewport
	var p_rig_anim_ok: bool = (
		p_rig_vp != null
		and p_rig_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED
		and p_rig_vp.process_mode == Node.PROCESS_MODE_PAUSABLE
		and p_rig_vp.is_processing()
		and p_rig_vp.can_process()
	)
	var lp_vp: SubViewport = ma.ui.live_portrait.get_subviewport() if (ma.ui.live_portrait != null) else null
	var lp_asleep: bool = (lp_vp != null and lp_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED and not ma.ui.live_portrait.is_processing())
	var bg_vp_asleep: bool = (d3._portrait_bg_vp != null and d3._portrait_bg_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED)

	_check(
		prop_rigs.size() >= 1 and prop_sleep_bad == 0 and actor_sleep_bad == 0 and p_rig_anim_ok and lp_asleep and bg_vp_asleep,
		"2b. PropRig3D (2x2/disabled), actor rig3d (UPDATE_DISABLED + PROCESS_MODE_PAUSABLE, player animating) & portrait VPs asleep",
		"props=%d(bad=%d) actor_bad=%d p_anim=%s lp_asleep=%s bg_asleep=%s" % [prop_rigs.size(), prop_sleep_bad, actor_sleep_bad, str(p_rig_anim_ok), str(lp_asleep), str(bg_vp_asleep)]
	)

	# Toggle F8 -> 2D Classic
	ma.toggle_diorama_3d()
	var layers_restored: bool = (not d3.active) and (not ma.diorama_3d_enabled) and (world_layer != null and world_layer.visible)
	for l_node in [ma.floor_layer, ma.surface_layer, ma.wall_layer, ma.entity_layer, ma.fx_layer]:
		if l_node == null or (l_node is CanvasItem and not (l_node as CanvasItem).visible) or l_node.process_mode != Node.PROCESS_MODE_INHERIT:
			layers_restored = false
			break
	var props_restored: bool = not prop_rigs.is_empty()
	for psv in prop_rigs:
		if not is_instance_valid(psv) or psv.size.x < 96 or psv.size.y < 96:
			props_restored = false
			break
	_check(layers_restored and props_restored, "2c. F8 2D fallback restores WorldLayer, 5 layers (INHERIT) & PropRig3D >= 96x96")

	# Toggle F8 back -> Native 3D
	ma.toggle_diorama_3d()
	d3.step(0.016)
	var re_bypassed: bool = d3.active and ma.diorama_3d_enabled and (world_layer != null and not world_layer.visible)
	for l_node in [ma.floor_layer, ma.surface_layer, ma.wall_layer, ma.entity_layer, ma.fx_layer]:
		if l_node == null or (l_node is CanvasItem and (l_node as CanvasItem).visible) or l_node.process_mode != Node.PROCESS_MODE_DISABLED:
			re_bypassed = false
			break
	for psv in prop_rigs:
		if is_instance_valid(psv) and (psv.size != Vector2i(2, 2) or psv.render_target_update_mode != SubViewport.UPDATE_DISABLED):
			re_bypassed = false
			break
	_check(re_bypassed, "2d. F8 back to 3D re-engages 2D layer bypass & 2x2 PropRig3D sleep")

	# --------------------------------------------------------------------------
	# 3. Clean Play-Mode HUD (Zero Map Studio Clutter, Whisper/Subtitle Gap)
	# --------------------------------------------------------------------------
	var mm_hidden: bool = (ma.map_maker_ui == null or not ma.map_maker_ui.is_any_visible())
	var hud_vis: bool = (ma.hud != null and ma.hud.visible)
	var leaked_btns: Array[String] = _collect_visible_studio_buttons(ma)
	_check(
		mm_hidden and hud_vis and leaked_btns.is_empty(),
		"3a. Play-mode HUD clean: MapMakerUI hidden, Main.hud visible, 0 leaked Studio buttons",
		"mm_hidden=%s hud=%s leaked=%s" % [str(mm_hidden), str(hud_vis), str(leaked_btns)]
	)

	ma.wow_ui.show_overlook_whisper("The foundry bellows groan beneath the basalt arch.")
	if ma.lbl_subtitle != null:
		ma.lbl_subtitle.text = "“Watch the slag sluice below.”"
		ma.lbl_subtitle.visible = true
	ma.ui.mediate_subtitle_and_whisper_rects(Vector2(1280.0, 720.0))
	var hud_rects: Dictionary = ma.ui.foundry_hud.get_hud_rects_1280x720()
	var sub_rect: Rect2 = hud_rects.get("subtitle_rect", Rect2())
	var wh_rect: Rect2 = hud_rects.get("whisper_rect", Rect2())
	var ab_rect: Rect2 = hud_rects.get("ability_bar_rect", Rect2())
	var sub_wh_gap: float = float(hud_rects.get("subtitle_whisper_gap_px", -999.0))
	_check(
		(not sub_rect.intersects(wh_rect))
		and (not wh_rect.intersects(ab_rect))
		and sub_wh_gap >= 16.0,
		"3b. 1280x720 whisper/subtitle & whisper/ability-bar zero overlap (gap >= 16 px)",
		"sub=%s wh=%s ab=%s gap=%.1f" % [str(sub_rect), str(wh_rect), str(ab_rect), sub_wh_gap]
	)
	ma.wow_ui.hide_overlook_whisper()
	if ma.lbl_subtitle != null:
		ma.lbl_subtitle.visible = false

	# Regression: long multi-line whisper + multi-line subtitle must fit inside containers & stay centered at 1280x720
	var ml_whisper: String = "Line 1: The slag sluice groans beneath the western arch while molten iron surges.\nLine 2: Aqueduct channels rupture into the lower foundry basin.\nLine 3: Overseer Kael awakens the iron golems across the bridge!"
	var ml_sub: String = "TORVALD: \"Hold the western ridge before the aqueduct collapses!\nIf the blast furnace ruptures now, the entire lower crucible will flood with liquid slag!\""
	ma.wow_ui.show_tether_whisper(ml_whisper, 5.0)
	if ma.lbl_subtitle != null:
		ma.lbl_subtitle.text = ml_sub
		ma.lbl_subtitle.visible = true
	ma.ui.mediate_subtitle_and_whisper_rects(Vector2(1280.0, 720.0))
	await process_frame
	var ml_rects: Dictionary = ma.ui.foundry_hud.get_hud_rects_1280x720()
	var ml_sub_r: Rect2 = ml_rects.get("subtitle_rect", Rect2())
	var ml_wh_r: Rect2 = ml_rects.get("whisper_rect", Rect2())
	var ml_ab_r: Rect2 = ml_rects.get("ability_bar_rect", Rect2())
	var ml_gap: float = float(ml_rects.get("subtitle_whisper_gap_px", -999.0))
	var w_lbl_n: Label = ma.wow_ui.get("_whisper_lbl") as Label
	var w_root_n: Control = ma.wow_ui.get("_whisper_root") as Control
	var w_lbl_min_h: float = w_lbl_n.get_combined_minimum_size().y if is_instance_valid(w_lbl_n) else 0.0
	var w_root_h: float = w_root_n.size.y if is_instance_valid(w_root_n) else 0.0
	var sub_min_sz: Vector2 = ma.lbl_subtitle.get_combined_minimum_size() if is_instance_valid(ma.lbl_subtitle) else Vector2.ZERO
	var sub_center_x: float = (ml_sub_r.position.x + ml_sub_r.end.x) * 0.5
	_check(
		(not ml_sub_r.intersects(ml_wh_r))
		and (not ml_wh_r.intersects(ml_ab_r))
		and ml_gap >= 16.0
		and w_lbl_min_h <= w_root_h + 1.0
		and sub_min_sz.x <= 600.0 + 1.0
		and absf(sub_center_x - 640.0) <= 2.0,
		"3b-reg. Multi-line whisper & subtitle fit containers without overflow/off-center at 1280x720",
		"gap=%.1f w_min_h=%.1f/root_h=%.1f sub_min=%s sub_cx=%.1f" % [ml_gap, w_lbl_min_h, w_root_h, str(sub_min_sz), sub_center_x]
	)
	ma.wow_ui.hide_overlook_whisper()
	if ma.lbl_subtitle != null:
		ma.lbl_subtitle.visible = false
	ma.ui.mediate_subtitle_and_whisper_rects(Vector2(1280.0, 720.0))

	ma.realtime_mode = true
	ma.realtime.step(0.016)
	var pre_studio_tweens: Array = get_processed_tweens()
	ma.start_map_maker_mode("crucible_foundry_grand_01")
	var mm_shown_in_studio: bool = (ma.is_map_maker_mode and ma.map_maker_ui != null and ma.map_maker_ui.is_any_visible())
	await process_frame
	ma.start_crucible_descent("torvald")
	if ma.ui != null:
		ma.ui.dismiss_modal_overlay()
	ma.finish_floor_intro_pan(true)
	d3.step(0.016)
	await process_frame
	var stale_tweens: int = 0
	for ptw in pre_studio_tweens:
		if ptw != null and is_instance_valid(ptw) and ptw.is_valid():
			stale_tweens += 1
	var mm_rehidden_in_play: bool = (not ma.is_map_maker_mode) and (ma.map_maker_ui == null or not ma.map_maker_ui.is_any_visible()) and _collect_visible_studio_buttons(ma).is_empty()
	_check(mm_shown_in_studio and mm_rehidden_in_play and stale_tweens == 0, "3c. MapMakerUI shows in Map Studio, hides on return to Play mode, and zero floor tweens leak across mode switch", "stale_tweens=%d" % stale_tweens)

	# --------------------------------------------------------------------------
	# 4. Painted Portrait Default & Live 3D Toggle
	# --------------------------------------------------------------------------
	var painted_default_ok: bool = (
		bool(ma.painted_portraits_enabled)
		and ma.ui._hero_portrait_rect != null
		and ma.ui._hero_portrait_rect.visible
		and ma.ui.live_portrait != null
		and not ma.ui.live_portrait.visible
		and ma.ui.live_portrait.get_subviewport().render_target_update_mode == SubViewport.UPDATE_DISABLED
		and d3._portrait_bg_vp != null
		and d3._portrait_bg_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED
	)
	_check(painted_default_ok, "4a. Painted portrait enabled by default & LivePortrait3D / Backdrop VP asleep")

	ma.set_painted_portraits(false)
	var live_woke_ok: bool = (
		(not bool(ma.painted_portraits_enabled))
		and ma.ui.live_portrait.visible
		and ma.ui.live_portrait.is_processing()
		and ma.ui.live_portrait.get_subviewport().render_target_update_mode == SubViewport.UPDATE_ALWAYS
		and d3._portrait_bg_vp != null
		and d3._portrait_bg_vp.render_target_update_mode != SubViewport.UPDATE_DISABLED
		and (d3._portrait_bg_vp.size == Vector2i(64, 64) or d3._portrait_bg_vp.size == Vector2i(128, 128))
	)
	_check(
		live_woke_ok,
		"4b. set_painted_portraits(false) wakes LivePortrait3D & PortraitBackdropWorldVP (64x64 or 128x128)",
		"vis=%s proc=%s lp_mode=%d bg_mode=%d bg_sz=%s" % [
			str(ma.ui.live_portrait.visible),
			str(ma.ui.live_portrait.is_processing()),
			int(ma.ui.live_portrait.get_subviewport().render_target_update_mode),
			int(d3._portrait_bg_vp.render_target_update_mode) if d3._portrait_bg_vp != null else -1,
			str(d3._portrait_bg_vp.size) if d3._portrait_bg_vp != null else "null",
		]
	)

	ma.set_painted_portraits(true)
	var reslept_ok: bool = (
		bool(ma.painted_portraits_enabled)
		and ma.ui._hero_portrait_rect.visible
		and not ma.ui.live_portrait.visible
		and not ma.ui.live_portrait.is_processing()
		and ma.ui.live_portrait.get_subviewport().render_target_update_mode == SubViewport.UPDATE_DISABLED
		and d3._portrait_bg_vp.render_target_update_mode == SubViewport.UPDATE_DISABLED
	)
	_check(reslept_ok, "4c. set_painted_portraits(true) re-sleeps LivePortrait3D & PortraitBackdropWorldVP")

	# --------------------------------------------------------------------------
	# 5. 3-Level Iso / OTS / FP Camera Transitions & Analytical Spring Stability
	# --------------------------------------------------------------------------
	ma.target_zoom = 1.48
	ma.cam.zoom = Vector2(1.48, 1.48)
	d3.step(0.016)
	var iso_spawn_ok: bool = (not bool(d3._cam_fp_active)) and (not bool(d3._cam_ots_snap_active)) and (d3._fp_ceiling_root == null)
	_check(iso_spawn_ok, "5a. Initial Iso spawn (1.48): _cam_fp_active=false, _cam_ots_snap_active=false, _fp_ceiling_root=null")

	var spring_bad: Array[String] = []
	for dt_val: float in [0.016, 0.033, 0.05, 0.10]:
		var steps_per_stage: int = maxi(12, int(ceil(1.2 / dt_val)))
		d3.camera_rig.trigger_directional_punch_3d(Vector2.RIGHT, 8.0)

		# OTS (2.65)
		ma.target_zoom = 2.65
		ma.cam.zoom = Vector2(2.65, 2.65)
		for _i in range(steps_per_stage):
			d3.step(dt_val)
			if not d3.cam3d.global_position.is_finite() or not (d3._cam_spring_pos_3d as Vector3).is_finite() or (d3._cam_spring_pos_3d as Vector3).length() > 0.3501:
				spring_bad.append("ots_spring_dt=%.3f" % dt_val)
				break
		if not bool(d3._cam_ots_snap_active) or bool(d3._cam_fp_active):
			spring_bad.append("ots_flags_dt=%.3f(ots=%s,fp=%s)" % [dt_val, str(d3._cam_ots_snap_active), str(d3._cam_fp_active)])

		# FP (3.20)
		ma.target_zoom = 3.20
		ma.cam.zoom = Vector2(3.20, 3.20)
		for _i in range(steps_per_stage):
			d3.step(dt_val)
			if not d3.cam3d.global_position.is_finite() or not (d3._cam_spring_pos_3d as Vector3).is_finite() or (d3._cam_spring_pos_3d as Vector3).length() > 0.3501:
				spring_bad.append("fp_spring_dt=%.3f" % dt_val)
				break
		if not bool(d3._cam_fp_active) or float(d3._cam_fp_blend) <= 0.5:
			spring_bad.append("fp_flags_dt=%.3f(fp=%s,blend=%.2f)" % [dt_val, str(d3._cam_fp_active), float(d3._cam_fp_blend)])

		# Return to Iso (1.48)
		ma.target_zoom = 1.48
		ma.cam.zoom = Vector2(1.48, 1.48)
		for _i in range(steps_per_stage):
			d3.step(dt_val)
			if not d3.cam3d.global_position.is_finite() or not (d3._cam_spring_pos_3d as Vector3).is_finite() or (d3._cam_spring_pos_3d as Vector3).length() > 0.3501:
				spring_bad.append("iso_spring_dt=%.3f" % dt_val)
				break
		var ceil_hidden: bool = (d3._fp_ceiling_root == null or not is_instance_valid(d3._fp_ceiling_root) or not d3._fp_ceiling_root.visible)
		if bool(d3._cam_fp_active) or bool(d3._cam_ots_snap_active) or not ceil_hidden:
			spring_bad.append("iso_ret_dt=%.3f(fp=%s,ots=%s,ceil_vis=%s)" % [dt_val, str(d3._cam_fp_active), str(d3._cam_ots_snap_active), str(not ceil_hidden)])

	d3.camera_rig.reset_fp_camera_state()
	_check(spring_bad.is_empty() and d3._fp_ceiling_root == null, "5b. Iso->OTS->FP->Iso transitions & spring stability across dt=[0.016,0.033,0.05,0.10]", str(spring_bad))

	# --------------------------------------------------------------------------
	# 6. Torvald Pure-Steel Combat Actions & VFX Pool Caps
	# --------------------------------------------------------------------------
	ma.realtime_mode = true
	var rt: RealTimeController = ma.realtime
	rt.melee_cd = 0.0
	rt.kick_cd = 0.0
	rt.lure_cd = 0.0
	rt.jump_cd = 0.0
	rt.parry_cd = 0.0
	rt.guard_lockout_t = 0.0
	ma.hitstop_timer = 0.0

	var p_tile: Vector2i = ma.player_ent["pos"]
	var pw: Vector2 = ma.player_ent.get("wpos", rt._tile_center(p_tile))
	# Find an open adjacent tile to place a test enemy cleanly
	var dummy_tile: Vector2i = p_tile + Vector2i(1, 0)
	for cand_off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var ct: Vector2i = p_tile + cand_off
		if ct.x > 0 and ct.y > 0 and ct.x < ma.map_w - 1 and ct.y < ma.map_h - 1 and not ma.walls.has(ct) and not ma.chasms.has(ct):
			dummy_tile = ct
			break
	var aim_to_dummy: Vector2 = (rt._tile_center(dummy_tile) - pw).normalized()
	if aim_to_dummy.length_squared() < 0.01:
		aim_to_dummy = Vector2.RIGHT
	rt.aim_dir = aim_to_dummy
	rt.aim_world = pw + aim_to_dummy * 72.0

	var dummy: Dictionary = ma._spawn_entity(DungeonGen._make_monster("vs_dummy", "Forge Dummy", "GOBLIN", dummy_tile, 120, 4, 0))
	dummy["alert"] = "HOSTILE"
	rt.init_entity(dummy, true)

	# 6a. Light Cleave
	rt.trigger_melee()
	_check(rt.melee_cd > 0.0 and int(dummy.get("hp", 120)) < 120, "6a. Torvald light cleave (trigger_melee)", "cd=%.2f hp=%d" % [rt.melee_cd, int(dummy.get("hp", -1))])

	# 6b. Charged Sweet-Spot Heavy
	rt.melee_cd = 0.0
	ma.hitstop_timer = 0.0
	var hp_before_hvy: int = int(dummy.get("hp", 120))
	dummy["pos"] = dummy_tile
	dummy["wpos"] = rt._tile_center(dummy_tile)
	dummy["vel"] = Vector2.ZERO
	rt.trigger_charged_heavy(true)
	_check(rt.melee_cd > 0.0 and int(dummy.get("hp", hp_before_hvy)) < hp_before_hvy, "6b. Torvald charged heavy (trigger_charged_heavy)", "before=%d after=%d" % [hp_before_hvy, int(dummy.get("hp", -1))])

	# 6c. Guard / Parry
	rt.parry_cd = 0.0
	rt.guard_lockout_t = 0.0
	rt.on_rmb_pressed()
	var rmb_on_ok: bool = rt.guard_active and rt.parry_window_t > 0.0
	rt.on_rmb_released()
	var rmb_off_ok: bool = not rt.guard_active
	_check(rmb_on_ok and rmb_off_ok, "6c. Torvald RMB Guard & Timed Parry window (on_rmb_pressed/released)")

	# 6d. Titan Kick
	rt.kick_cd = 0.0
	ma.hitstop_timer = 0.0
	dummy["hp"] = 120
	dummy["pos"] = dummy_tile
	var kick_wpos_before: Vector2 = rt._tile_center(dummy_tile)
	dummy["wpos"] = kick_wpos_before
	dummy["vel"] = Vector2.ZERO
	var kick_hp_before: int = int(dummy.get("hp", 120))
	rt.aim_dir = aim_to_dummy
	rt.aim_world = kick_wpos_before
	rt.trigger_kick(aim_to_dummy)
	var kick_vel_len: float = (dummy.get("vel", Vector2.ZERO) as Vector2).length()
	var kick_disp: float = (dummy.get("wpos", kick_wpos_before) as Vector2).distance_to(kick_wpos_before)
	var kick_hp_after: int = int(dummy.get("hp", kick_hp_before))
	var kick_impact_ok: bool = (kick_vel_len > 1.0 or kick_disp > 0.5 or kick_hp_after < kick_hp_before)
	_check(
		rt.kick_cd > 0.0 and kick_impact_ok,
		"6d. Torvald Titan Kick (trigger_kick hits/launches target)",
		"kick_cd=%.2f vel=%.1f disp=%.1f hp=%d->%d" % [rt.kick_cd, kick_vel_len, kick_disp, kick_hp_before, kick_hp_after]
	)

	# 6e. Aqueduct Valve (WATER_GRATE -> ruptured + valve_opened + aqueduct_flowing)
	var grate_pos := Vector2i(-1, -1)
	var grate_flow := Vector2i(0, 1)
	for wp_v in ma.wall_hazards.keys():
		var wh_d: Dictionary = ma.wall_hazards[wp_v]
		if str(wh_d.get("kind", "")) == "WATER_GRATE" and not bool(wh_d.get("ruptured", false)):
			grate_pos = wp_v
			grate_flow = wh_d.get("flow_dir", Vector2i(0, 1))
			break
	var pre_valve_ok: bool = (
		grate_pos != Vector2i(-1, -1)
		and not bool(ma.wall_hazards[grate_pos].get("ruptured", false))
		and not bool(ma.wall_hazards[grate_pos].get("valve_opened", false))
	)
	var post_valve_ok: bool = false
	if pre_valve_ok:
		var adj_tile: Vector2i = grate_pos + grate_flow
		# Clear any entity sitting on adj_tile so interact prioritizes the valve
		for ent_clr in ma.entities:
			if ent_clr != ma.player_ent and ent_clr.get("pos") == adj_tile:
				ent_clr["pos"] = Vector2i(0, 0)
				ent_clr["wpos"] = rt._tile_center(Vector2i(0, 0))
		ma.player_ent["pos"] = adj_tile
		ma.player_ent["wpos"] = rt._tile_center(adj_tile)
		rt.aim_dir = (rt._tile_center(grate_pos) - rt._tile_center(adj_tile)).normalized()
		rt.aim_world = rt._tile_center(grate_pos)
		rt.trigger_interact()
		var wh_after: Dictionary = ma.wall_hazards.get(grate_pos, {})
		post_valve_ok = (
			bool(wh_after.get("ruptured", false))
			and bool(wh_after.get("valve_opened", false))
			and bool(ma.aqueduct_flowing)
		)
	_check(
		pre_valve_ok and post_valve_ok,
		"6e. Aqueduct valve interaction (pre-unactuated -> ruptured + valve_opened + aqueduct_flowing)",
		"grate=%s pre=%s post=%s flowing=%s" % [str(grate_pos), str(pre_valve_ok), str(post_valve_ok), str(ma.aqueduct_flowing)]
	)

	# 6f. Coin Lure
	rt.lure_cd = 0.0
	var prev_proj_cnt: int = rt.projectiles.size()
	rt.aim_dir = Vector2.RIGHT
	rt.aim_world = (ma.player_ent.get("wpos", pw) as Vector2) + Vector2.RIGHT * 96.0
	rt.trigger_lure()
	_check(rt.lure_cd > 0.0 and rt.projectiles.size() > prev_proj_cnt, "6f. Hitman Slag Coin Lure (trigger_lure)", "lure_cd=%.2f projs=%d->%d" % [rt.lure_cd, prev_proj_cnt, rt.projectiles.size()])

	# 6g. Momentum Jump
	ma.player_ent["pos"] = p_tile
	ma.player_ent["wpos"] = pw
	ma.player_ent["vel"] = Vector2.ZERO
	rt.jump_cd = 0.0
	rt.jump_active = false
	rt.player_arc_height_z = 0.0
	rt.player_arc_vel_z = 0.0
	rt.trigger_jump(Vector2.RIGHT)
	_check(rt.jump_active or rt.player_arc_vel_z > 0.0, "6g. Universal Momentum Jump (trigger_jump)")

	# 6h. VFX Spawners & Pool / Render Budgets
	d3.spawn_melee_slash_3d(pw, Vector2.RIGHT, Color("#fde047"), 1.0)
	d3.spawn_heavy_slam_3d(pw, Vector2.RIGHT, true, false)
	d3.spawn_inertia_discharge_3d(pw, Vector2.RIGHT, true)
	d3.spawn_hit_sparks_3d(p_tile, Color("#fde047"), 10)
	d3.spawn_scorch_3d(p_tile, 1.0, 0.85)
	d3.spawn_shockwave_3d(p_tile, 140.0, Color(1.0, 0.80, 0.44), false, 0.25, false)
	for _vfxi in range(10):
		d3.step(0.016)
	var counts: Vector2i = _count_live_nodes(d3, d3.actors_root)
	var arch_mi: int = 0
	for arch_root in [d3.level_root, d3.clutter_root, d3.chandeliers_root, d3.obstacles_root, d3.surfaces_root]:
		arch_mi += _count_live_nodes(arch_root, d3.actors_root).x
	var pools_ok: bool = (
		d3._attack_tele_slots.size() <= 6
		and d3._brute_charge_lanes.size() <= 3
		and d3._active_scorch_decals.size() <= 36
		and d3._omni_pool.size() == 8
		and counts.y <= 10
		and arch_mi <= 290
		and counts.x <= 470
	)
	_check(
		pools_ok,
		"6h. Combat VFX spawners & strict pool/light/mesh budgets",
		"tele=%d/6 lanes=%d/3 scorch=%d/36 omni_pool=%d world_omni=%d/10 arch_MI=%d/290 total_MI=%d/470" % [
			d3._attack_tele_slots.size(),
			d3._brute_charge_lanes.size(),
			d3._active_scorch_decals.size(),
			d3._omni_pool.size(),
			counts.y,
			arch_mi,
			counts.x,
		]
	)

	# --------------------------------------------------------------------------
	# 7. Shader Hygiene, SFX PCM16 & Timing Budget
	# --------------------------------------------------------------------------
	var shader_bad: Array[String] = []
	var sh_dir := DirAccess.open("res://shaders")
	if sh_dir == null:
		shader_bad.append("shaders_dir_missing")
	else:
		sh_dir.list_dir_begin()
		var sfn: String = sh_dir.get_next()
		while sfn != "":
			if not sh_dir.current_is_dir() and sfn.ends_with(".gdshader"):
				var spath: String = "res://shaders/" + sfn
				var sraw: String = _strip_shader_comments(FileAccess.get_file_as_string(spath))
				var is_spatial: bool = sraw.contains("shader_type spatial")
				var is_opaque_d3: bool = is_spatial and sfn.begins_with("diorama_3d_") and (not sraw.contains("blend_")) and (sfn != "diorama_3d_character.gdshader")
				if is_opaque_d3 and _shader_has_discard(spath):
					shader_bad.append("discard:" + sfn)
				if sfn.begins_with("diorama_3d_") and _shader_light_has_pow_exp(spath):
					shader_bad.append("light_pow_exp:" + sfn)
			sfn = sh_dir.get_next()
		sh_dir.list_dir_end()
	var hpp_path := "res://shaders/hud_painted_portrait.gdshader"
	if not FileAccess.file_exists(hpp_path):
		shader_bad.append("missing_hud_painted_portrait")
	else:
		var hpp_clean: String = _strip_shader_comments(FileAccess.get_file_as_string(hpp_path))
		var re_hp := RegEx.new()
		re_hp.compile("\\b(pow|exp|exp2)\\s*\\(")
		if re_hp.search(hpp_clean) != null:
			shader_bad.append("hud_painted_portrait_pow_exp")
	var mc_path := "res://shaders/diorama_3d_molten_cascade.gdshader"
	if FileAccess.file_exists(mc_path) and FileAccess.get_file_as_string(mc_path).contains("hint_screen_texture"):
		shader_bad.append("molten_cascade_screen_tex")
	_check(shader_bad.is_empty(), "7a. Shader hygiene (0 discard in opaque 3D, 0 pow/exp in void light & painted portrait)", str(shader_bad))

	var pcm_res: Vector2i = _count_pcm16_wav_imports("res://audio/sfx")
	_check(pcm_res.y == 488 and pcm_res.x == 488, "7b. SFX PCM16 integrity (%d/%d compress/mode=0)" % [pcm_res.x, pcm_res.y])

	var elapsed_s: float = float(Time.get_ticks_usec() - _t0_usec) / 1000000.0
	_check(elapsed_s < 60.0, "7c. Timing budget (< 60.0 s): %.3f s" % elapsed_s)

	ma.queue_free()
	await process_frame
	print("=== VERTICAL SLICE SUITE COMPLETE: %d PASS, %d FAIL (%.3f s) ===" % [_pass_count, _fail_count, elapsed_s])
	quit(0 if _fail_count == 0 else 1)
