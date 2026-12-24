extends RefCounted
class_name FoundryCameraRig3D

## Kinetic Crucible — Native-3D Camera Rig Module
## Owns 3-level Iso/OTS/FP zoom curve & spring, OTS mouselook & reticle,
## spring-arm wall occlusion probe, Overlook lean rail framing, Act III breath,
## crane-glide intro, First-Person viewmodel/ceiling/fog/cutaway management,
## and 3D-to-2D raycasts while keeping all canonical state on Diorama3DRenderer (d3).

const Builder = preload("res://scripts/Diorama3DBuilder.gd")
const TILE_SIZE := 48.0
const TILE_3D := 2.0
const SCALE_2D_TO_3D := TILE_3D / TILE_SIZE

const CAM_BASE_FOV_DEG: float = 31.0
const CAM_OTS_DIST_M: float = 3.45
const CAM_OTS_PITCH_DEG: float = 12.0
const CAM_OTS_FOV_DEG: float = 58.0
const CAM_OTS_FOCUS_Y_ADD: float = 1.52
const CAM_OTS_SHOULDER_MAX_M: float = 0.56
const CAM_FP_FOV_DEG: float = 72.0
const CAM_FP_EYE_H: float = 1.62
const CAM_FP_ZOOM_THRESH: float = 2.95
const CAM_ATTUNEMENT_SETTLE_SEC: float = 0.35
const ACT3_BREATH_DUR: float = 1.0
const ACT3_BREATH_FOV_DEG: float = 1.5
const CRANE_GLIDE_DUR: float = 2.5

const OVERLOOK_PAUSE_SEC: float = 0.55
const OVERLOOK_LOOKAHEAD_M: float = 2.2
const OVERLOOK_ZOOM_MULT: float = 0.88
const OVERLOOK_PITCH_DEG: float = 15.5
const OVERLOOK_MAX_YAW_DEG: float = 16.0
const OVERLOOK_MIN_CAM_HEIGHT_ABOVE_PLAYER_M: float = 2.6

const TITLE_VISTA_DIST_M: float = 24.5
const TITLE_VISTA_PITCH_DEG: float = -10.5
const TITLE_VISTA_YAW_DEG: float = -4.0
const TITLE_VISTA_FOV_DEG: float = 65.0
const TITLE_VISTA_RIGHT_SHIFT_M: float = 6.2
const TITLE_VISTA_MID_OFFSET := Vector3(0.0, 8.2, -12.0)
const TITLE_FLY_IN_ARC_DIST_M: float = 3.2
const TITLE_FLY_IN_CRANE_LIFT_M: float = 4.2

var d3: Node3D = null
var m: Node2D = null
var _title_vista_t: float = 0.0
var _title_vista_last_valid: bool = false
var _title_vista_last_focus: Vector3 = Vector3.ZERO
var _title_vista_last_dist: float = TITLE_VISTA_DIST_M
var _title_vista_last_pitch: float = TITLE_VISTA_PITCH_DEG
var _title_vista_last_yaw: float = TITLE_VISTA_YAW_DEG
var _title_vista_last_fov: float = TITLE_VISTA_FOV_DEG
var _fly_in_pose_captured: bool = false
var _fly_in_start_focus: Vector3 = Vector3.ZERO
var _fly_in_start_dist: float = TITLE_VISTA_DIST_M
var _fly_in_start_pitch: float = TITLE_VISTA_PITCH_DEG
var _fly_in_start_yaw: float = TITLE_VISTA_YAW_DEG
var _fly_in_start_fov: float = TITLE_VISTA_FOV_DEG
var _fp_ceiling_title_only: bool = false
var _overlook_tremor_amp: float = 0.0
var _overlook_tremor_t: float = 0.0

func setup(d3_ref: Node3D, main_ref: Node2D) -> void:
	d3 = d3_ref
	m = main_ref

func build_reticles() -> void:
	if d3 == null or not is_instance_valid(d3.reticle_root):
		return
	# 1. Diegetic Engraved Tarnished-Brass / Arcane Ground Reticle Quad
	var aim_ring := MeshInstance3D.new()
	var rq := QuadMesh.new()
	rq.size = Vector2(1.22, 1.22)
	aim_ring.mesh = rq
	aim_ring.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	aim_ring.material_override = d3._mats.get("reticle")
	aim_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aim_ring.sorting_offset = 1.2
	aim_ring.visible = false
	d3.reticle_root.add_child(aim_ring)
	d3._aim_ring_3d = aim_ring
	d3._aim_dot_3d = null

	# 2. Animated Directional Force-Chevron 3D Kick Trajectory Ribbon & Engraved Impact Rune
	var kick_mat := StandardMaterial3D.new()
	kick_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	kick_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	kick_mat.albedo_color = Color(1.0, 0.78, 0.28, 0.88)
	d3._kick_mat = kick_mat

	var kick_beam := MeshInstance3D.new()
	var kq := QuadMesh.new()
	kq.size = Vector2(0.76, 1.0)
	kick_beam.mesh = kq
	kick_beam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	kick_beam.material_override = d3._kick_ribbon_mat if d3._kick_ribbon_mat != null else kick_mat
	kick_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kick_beam.visible = false
	d3.reticle_root.add_child(kick_beam)
	d3._kick_beam_3d = kick_beam

	# 2b. Second Bank-Shot / Prism-Bounce Kick Ribbon Segment
	var kick_bounce := MeshInstance3D.new()
	var kbq := QuadMesh.new()
	kbq.size = Vector2(0.72, 1.0)
	kick_bounce.mesh = kbq
	kick_bounce.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	kick_bounce.material_override = d3._kick_bounce_ribbon_mat if d3._kick_bounce_ribbon_mat != null else kick_mat
	kick_bounce.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kick_bounce.visible = false
	d3.reticle_root.add_child(kick_bounce)
	d3._kick_bounce_beam_3d = kick_bounce

	# 2b-3. Batched Auxiliary Reticles (3 chain impact rings [0..2], kick tip [3], armed spell ring [4])
	var spell_mat := StandardMaterial3D.new()
	spell_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spell_mat.albedo_color = Color(0.42, 0.85, 1.0, 0.78)
	d3._spell_mat = spell_mat

	var aux_mat: ShaderMaterial = null
	if d3._kick_tip_mat != null and d3._kick_tip_mat.shader != null:
		aux_mat = ShaderMaterial.new()
		aux_mat.shader = d3._kick_tip_mat.shader
		aux_mat.set_shader_parameter("use_instance_data", true)
	d3._aux_reticles_mat = aux_mat

	var aux_q := QuadMesh.new()
	aux_q.size = Vector2(1.0, 1.0)
	var aux_mm := MultiMesh.new()
	aux_mm.transform_format = MultiMesh.TRANSFORM_3D
	aux_mm.use_colors = true
	aux_mm.use_custom_data = true
	aux_mm.mesh = aux_q
	aux_mm.instance_count = 5
	var hide_ret_xf := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0.0, -999.0, 0.0))
	for ai_r in range(5):
		aux_mm.set_instance_transform(ai_r, hide_ret_xf)
		aux_mm.set_instance_color(ai_r, Color(0.0, 0.0, 0.0, 0.0))
		aux_mm.set_instance_custom_data(ai_r, Color(0.0, 0.0, 0.0, 0.0))
	var aux_mmi := MultiMeshInstance3D.new()
	aux_mmi.name = "AuxReticlesMM3D"
	aux_mmi.multimesh = aux_mm
	aux_mmi.material_override = aux_mat if aux_mat != null else kick_mat
	aux_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aux_mmi.layers = 1
	aux_mmi.visibility_range_end = 0.0
	aux_mmi.extra_cull_margin = 64.0
	aux_mmi.visible = false
	d3.reticle_root.add_child(aux_mmi)
	d3._aux_reticles_mmi = aux_mmi
	d3._kick_tip_visible = false
	d3._kick_tip_pos = Vector3.ZERO

func zoom_to_cam_dist(zoom_2d: float) -> float:
	# Maps Main's 2D zoom (0.42 editor overview .. 1.48 gameplay .. 1.96 precision .. 2.65 Heroic OTS .. 3.20 First-Person) to 3D dolly distance
	var is_mm_ed: bool = (m != null and m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing)
	if is_mm_ed:
		var z_ed: float = clampf(zoom_2d, 0.34, 2.2)
		return clampf(30.8 / z_ed, 15.5, 96.0)
	if zoom_2d <= 1.96:
		var z: float = clampf(zoom_2d, 0.55, 1.96)
		return clampf(30.8 / z, 13.8, 48.0)
	if zoom_2d <= 2.65:
		var u: float = clampf((zoom_2d - 1.96) / (2.65 - 1.96), 0.0, 1.0)
		var s: float = u * u * (3.0 - 2.0 * u)
		return lerpf(30.8 / 1.96, CAM_OTS_DIST_M, s)
	var u_fp: float = clampf((zoom_2d - 2.65) / (3.20 - 2.65), 0.0, 1.0)
	var s_fp: float = u_fp * u_fp * (3.0 - 2.0 * u_fp)
	return lerpf(CAM_OTS_DIST_M, 0.0, s_fp)

func add_camera_nudge(dir_2d: Vector2, strength_px: float = 5.0) -> void:
	if d3 == null or not d3.active or not dir_2d.is_finite() or not is_finite(strength_px):
		return
	var px: float = clampf(strength_px, 0.0, 24.0)
	if px <= 0.001:
		return
	var d2: Vector2 = dir_2d.normalized() if dir_2d.length_squared() > 0.0001 else Vector2(0.0, 1.0)
	var meters: float = px * SCALE_2D_TO_3D
	d3._cam_nudge_3d = ((d3._cam_nudge_3d as Vector3) + Vector3(d2.x * meters, 0.0, d2.y * meters)).limit_length(0.65)

func add_camera_punch_3d(dir_2d: Vector2, strength: float = 0.30) -> void:
	if d3 == null or not d3.active:
		return
	var d2: Vector2 = dir_2d.normalized() if dir_2d.length_squared() > 0.0001 else Vector2(0.0, 1.0)
	var imp := Vector3(d2.x * strength, -strength * 0.22, d2.y * strength)
	d3._cam_punch_3d = ((d3._cam_punch_3d as Vector3) + imp).limit_length(0.95)
	if d3._cam_fp_hide_hero:
		d3._fp_recoil_t = 0.16
		d3._fp_recoil_amt = maxf(float(d3._fp_recoil_amt), clampf(strength, 0.15, 0.65))

func trigger_directional_punch_3d(dir_2d: Vector2, mag: float) -> void:
	if d3 == null or not dir_2d.is_finite() or not is_finite(mag):
		return
	var d2: Vector2 = dir_2d.normalized() if dir_2d.length_squared() > 0.0001 else Vector2.RIGHT
	var rm_k: float = 0.25 if (m != null and bool(m.get("reduced_motion_enabled"))) else 1.0
	var impulse_spd: float = 0.065 * clampf(mag, 0.5, 16.0) * rm_k * 14.0
	d3._cam_spring_vel_3d = ((d3._cam_spring_vel_3d as Vector3) + Vector3(d2.x * impulse_spd, 0.0, d2.y * impulse_spd)).limit_length(12.0)

func request_brief_camera_peek(world_2d_pos: Vector2, hold_sec: float = 0.65) -> void:
	if d3 == null or not d3.active or m == null or not world_2d_pos.is_finite():
		return
	var is_mm_edit: bool = (bool(m.get("is_map_maker_mode")) and m.get("map_maker") != null and bool(m.map_maker.is_editing))
	if is_mm_edit or bool(m.get("clip_mode")) or bool(m.get("intro_pan_active")):
		return
	var max_x: float = maxf(TILE_3D, float(maxi(2, int(m.get("map_w"))) - 1) * TILE_3D)
	var max_z: float = maxf(TILE_3D, float(maxi(2, int(m.get("map_h"))) - 1) * TILE_3D)
	var px: float = clampf(world_2d_pos.x * SCALE_2D_TO_3D, TILE_3D, max_x)
	var pz: float = clampf(world_2d_pos.y * SCALE_2D_TO_3D, TILE_3D, max_z)
	var py: float = float(d3.sample_height_3d(world_2d_pos)) + 0.85
	d3._cam_peek_target_3d = Vector3(px, py, pz)
	d3._cam_peek_hold = clampf(hold_sec, 0.10, 2.50)
	d3._cam_peek_elapsed = 0.0
	d3._cam_peek_start_player_2d = m.player_ent.get("wpos", world_2d_pos) if not m.player_ent.is_empty() else world_2d_pos
	d3._cam_peek_active = true

func trigger_act3_breath() -> void:
	if d3 == null or not d3.active:
		return
	d3._act3_breath_t = ACT3_BREATH_DUR

func get_act3_breath_weight() -> float:
	if d3 == null or float(d3._act3_breath_t) <= 0.0:
		return 0.0
	var u: float = clampf(1.0 - float(d3._act3_breath_t) / ACT3_BREATH_DUR, 0.0, 1.0)
	return clampf(0.5 - 0.5 * cos(u * TAU), 0.0, 1.0)

func is_overlook_lean_active() -> bool:
	if d3 == null:
		return false
	return bool(d3._overlook_active)

func snap_camera_to_hero_home() -> void:
	if d3 == null or m == null:
		return
	var home_2d: Vector2 = m._get_hero_camera_home()
	var hx: float = home_2d.x * SCALE_2D_TO_3D
	var hz: float = home_2d.y * SCALE_2D_TO_3D
	var hy: float = float(d3.sample_height_3d(m.player_ent.get("wpos", home_2d)))
	d3._cam_focus_3d = Vector3(hx, hy, hz)
	d3._cam_dist = zoom_to_cam_dist(m.cam.zoom.x if m.cam != null else 1.48)

func _compute_title_vista_pose(drift_on: bool) -> Dictionary:
	var hero_2d: Vector2 = Vector2(13.5 * TILE_SIZE, 5.5 * TILE_SIZE)
	if m != null and not m.player_ent.is_empty():
		hero_2d = m.player_ent.get("wpos", m._grid_to_world(m.player_ent.get("pos", Vector2i(13, 5))))
	var hero_y: float = float(d3.sample_height_3d(hero_2d)) if d3 != null else 4.6
	var hero_3d := Vector3(hero_2d.x * SCALE_2D_TO_3D, hero_y, hero_2d.y * SCALE_2D_TO_3D)
	var yaw_deg: float = TITLE_VISTA_YAW_DEG + (sin(_title_vista_t * 0.20) * 2.4 if drift_on else 0.0)
	var pitch_deg: float = TITLE_VISTA_PITCH_DEG + (cos(_title_vista_t * 0.16) * 0.85 if drift_on else 0.0)
	var dist_m: float = TITLE_VISTA_DIST_M + (sin(_title_vista_t * 0.14) * 0.75 if drift_on else 0.0)
	var yr: float = deg_to_rad(yaw_deg)
	var cam_right := Vector3(cos(yr), 0.0, -sin(yr))
	var vista_focus: Vector3 = hero_3d + TITLE_VISTA_MID_OFFSET - cam_right * TITLE_VISTA_RIGHT_SHIFT_M
	return {
		"focus": vista_focus,
		"dist": dist_m,
		"pitch": pitch_deg,
		"yaw": yaw_deg,
		"fov": TITLE_VISTA_FOV_DEG,
	}

func _compute_goal_overlook() -> float:
	if m == null or m.player_ent.is_empty():
		return 0.0
	var hp_ov: Vector2i = m.player_ent.get("pos", Vector2i(-1, -1))
	if hp_ov.x < 0 or hp_ov.y < 0 or m.chasms.has(hp_ov):
		return 0.0
	var h_ev: int = int(m.elevation.get(hp_ov, 1))
	if h_ev < 2:
		return 0.0
	var blocked_s: bool = false
	const OVERLOOK_W := [0.0, 1.0, 0.80, 0.56, 0.38]
	for sy_off in [1, 2, 3, 4]:
		var sp_ov := Vector2i(hp_ov.x, hp_ov.y + sy_off)
		if sp_ov.y >= m.map_h or m.walls.has(sp_ov):
			blocked_s = true
			break
		if m.chasms.has(sp_ov):
			return OVERLOOK_W[sy_off]
		var s_ev: int = int(m.elevation.get(sp_ov, h_ev))
		if h_ev - s_ev >= 2:
			return OVERLOOK_W[sy_off]
	if not blocked_s:
		for dx_ov in [-1, 1]:
			var dp_ov := Vector2i(hp_ov.x + dx_ov, hp_ov.y + 1)
			if dp_ov.x >= 0 and dp_ov.x < m.map_w and dp_ov.y < m.map_h and not m.walls.has(dp_ov):
				if m.chasms.has(dp_ov) or (h_ev - int(m.elevation.get(dp_ov, h_ev))) >= 2:
					return 0.65
	return 0.0

func _compute_goal_smart_zoom(goal_overlook: float, target_2d: Vector2, rm_on: bool) -> Vector2:
	if rm_on or m == null or m.player_ent.is_empty():
		return Vector2.ZERO
	var smart_zoom_v: Variant = m.get("smart_zoom_enabled")
	if smart_zoom_v == null or not bool(smart_zoom_v):
		return Vector2.ZERO
	var near_plat_or_chasm: bool = (str(m.player_ent.get("platform_id", "")) != "")
	if not near_plat_or_chasm and m.realtime != null and m.realtime.has_method("is_near_moving_platform_or_chasm"):
		near_plat_or_chasm = bool(m.realtime.call("is_near_moving_platform_or_chasm"))
	if near_plat_or_chasm:
		return Vector2(-1.8, -1.5)
	if goal_overlook <= 0.1:
		var pw_sz: Vector2 = m.player_ent.get("wpos", target_2d)
		const ENGAGE_R2: float = (4.5 * TILE_SIZE) * (4.5 * TILE_SIZE)
		var has_eng_fn: bool = m.has_method("is_monster_player_engaged")
		for e_sz in m.entities:
			if str(e_sz.get("kind", "")) != "MONSTER" or int(e_sz.get("hp", 0)) <= 0:
				continue
			var is_vip_sz: bool = (str(e_sz.get("archetype", "")) == "BOSS" or bool(e_sz.get("is_boss", false)) or bool(e_sz.get("is_overseer", false)))
			if not is_vip_sz:
				continue
			var is_eng_sz: bool = (str(e_sz.get("alert", "")) == "HOSTILE")
			if not is_eng_sz and has_eng_fn:
				is_eng_sz = bool(m.call("is_monster_player_engaged", e_sz))
			if not is_eng_sz:
				continue
			var ew_sz: Vector2 = e_sz["wpos"] if e_sz.has("wpos") else m._grid_to_world(e_sz.get("pos", Vector2i.ZERO))
			if ew_sz.distance_squared_to(pw_sz) <= ENGAGE_R2:
				return Vector2(-0.8, -0.8)
	return Vector2.ZERO

func _compute_goal_lookahead(overlook_val: float, ots_t: float, rm_on: bool) -> Vector3:
	if m == null or m.player_ent.is_empty() or m.realtime == null:
		return Vector3(0.0, 0.0, overlook_val * 0.8)
	var z_prec: float = clampf(float(m.call("get_zoom_precision_factor")), 0.0, 1.0) if m.has_method("get_zoom_precision_factor") else 0.0
	var ad_c: Vector2 = m.realtime.aim_dir
	var pv_c: Vector2 = m.player_ent.get("vel", Vector2.ZERO)
	var rm_la: float = 0.55 if rm_on else 1.0
	var aim_reach: float = lerpf(0.65, 1.45, z_prec) * rm_la
	var lead_cap: float = lerpf(1.10, 1.95, z_prec) * rm_la
	var lead_2d: Vector2 = ad_c * aim_reach + (pv_c * 0.0024).limit_length(0.55)
	if ots_t > 0.001:
		lead_2d.x *= lerpf(1.0, 0.45, ots_t)
		if lead_2d.y > 0.0:
			lead_2d.y *= lerpf(1.0, 0.35, ots_t)
	lead_2d = lead_2d.limit_length(lead_cap)
	return Vector3(lead_2d.x, 0.0, lead_2d.y + overlook_val * 0.8)

func _compute_gameplay_iso_pose() -> Dictionary:
	var z_goal: float = float(m.get("target_zoom")) if (m != null and m.get("target_zoom") != null) else 1.48
	var rm_on: bool = (m != null and bool(m.get("reduced_motion_enabled")))
	var target_2d: Vector2 = Vector2(13.5 * TILE_SIZE, 5.5 * TILE_SIZE)
	var hero_y: float = 1.15
	if m != null and not m.player_ent.is_empty():
		target_2d = m.player_ent.get("wpos", m._grid_to_world(m.player_ent.get("pos", Vector2i(13, 5))))
		hero_y = float(d3.sample_height_3d(target_2d)) if d3 != null else 1.15
	var ov_b: float = _compute_goal_overlook()
	var plat_dp: Vector2 = _compute_goal_smart_zoom(ov_b, target_2d, rm_on)
	var la_v: Vector3 = _compute_goal_lookahead(ov_b, 0.0, rm_on)
	var z_norm_p: float = clampf((z_goal - 1.12) / (1.96 - 1.12), 0.0, 1.0)
	return {
		"focus": Vector3(target_2d.x * SCALE_2D_TO_3D, hero_y + 0.85, target_2d.y * SCALE_2D_TO_3D) + la_v,
		"dist": maxf(4.95, zoom_to_cam_dist(z_goal) + ov_b * 2.6 + plat_dp.x),
		"pitch": maxf(15.5, lerpf(42.5, 35.5, z_norm_p) - ov_b * 2.8 + plat_dp.y),
		"yaw": 0.0,
		"fov": CAM_BASE_FOV_DEG,
		"overlook": ov_b,
		"plat_dp": plat_dp,
		"lookahead": la_v,
	}

func begin_title_fly_in_transition() -> void:
	if d3 == null:
		return
	var start_pose: Dictionary
	if _title_vista_last_valid:
		start_pose = {
			"focus": _title_vista_last_focus,
			"dist": _title_vista_last_dist,
			"pitch": _title_vista_last_pitch,
			"yaw": _title_vista_last_yaw,
			"fov": _title_vista_last_fov,
		}
	else:
		start_pose = _compute_title_vista_pose(false)
	_fly_in_start_focus = start_pose["focus"] as Vector3
	_fly_in_start_dist = float(start_pose["dist"])
	_fly_in_start_pitch = float(start_pose["pitch"])
	_fly_in_start_yaw = float(start_pose["yaw"])
	_fly_in_start_fov = float(start_pose["fov"])
	_fly_in_pose_captured = true
	d3._crane_glide_active = false
	d3._crane_glide_done_for_floor = true
	d3._cam_peek_active = false
	d3._overlook_active = false
	d3._overlook_lean_01 = 0.0
	d3._cam_ots_snap_active = false
	d3._cam_ots_glide_settled = false
	d3._cam_fp_active = false
	d3._cam_fp_blend = 0.0
	d3._cam_punch_3d = Vector3.ZERO
	d3._cam_nudge_3d = Vector3.ZERO
	d3._cam_spring_pos_3d = Vector3.ZERO
	d3._cam_spring_vel_3d = Vector3.ZERO
	_set_ots_mouse_captured(false)
	d3._cam_focus_3d = _fly_in_start_focus
	d3._cam_dist = _fly_in_start_dist
	d3._cam_pitch_deg = _fly_in_start_pitch
	d3._cam_yaw_deg = _fly_in_start_yaw
	d3._cam_base_fov_deg = _fly_in_start_fov
	if is_instance_valid(d3._fp_ceiling_root) and not bool(d3._cam_ots_snap_active):
		var ce_par: Node = d3._fp_ceiling_root.get_parent()
		if ce_par != null:
			ce_par.remove_child(d3._fp_ceiling_root)
		d3._fp_ceiling_root.queue_free()
		d3._fp_ceiling_root = null
	if d3.cam3d != null and is_instance_valid(d3.cam3d):
		var pr: float = deg_to_rad(_fly_in_start_pitch)
		var off_d := Vector3(0.0, sin(pr), cos(pr)).rotated(Vector3.UP, deg_to_rad(_fly_in_start_yaw))
		d3.cam3d.look_at_from_position(_fly_in_start_focus + off_d * _fly_in_start_dist, _fly_in_start_focus, Vector3.UP)
		d3.cam3d.fov = _fly_in_start_fov

func snap_to_gameplay_camera() -> void:
	if d3 == null or m == null:
		return
	var end_pose: Dictionary = _compute_gameplay_iso_pose()
	var end_focus: Vector3 = end_pose["focus"] as Vector3
	var end_dist: float = float(end_pose["dist"])
	var end_pitch: float = float(end_pose["pitch"])
	var end_yaw: float = float(end_pose["yaw"])
	var end_fov: float = float(end_pose["fov"])
	var ov_b: float = float(end_pose["overlook"])
	var plat_dp: Vector2 = end_pose["plat_dp"] as Vector2
	var la_v: Vector3 = end_pose["lookahead"] as Vector3
	_fly_in_pose_captured = false
	d3._crane_glide_active = false
	d3._crane_glide_done_for_floor = true
	d3._cam_peek_active = false
	d3._overlook_active = false
	d3._overlook_lean_01 = 0.0
	d3._cam_overlook_blend = ov_b
	d3._cam_overlook_dist = ov_b * 2.6
	d3._cam_overlook_pitch = -ov_b * 2.8
	d3._cam_overlook_look_z = ov_b * 0.8
	d3._cam_platform_dist = plat_dp.x
	d3._cam_platform_pitch = plat_dp.y
	d3._cam_lookahead_3d = la_v
	d3._cam_breath_dist = 0.0
	d3._cam_breath_pitch = 0.0
	d3._cam_punch_3d = Vector3.ZERO
	d3._cam_nudge_3d = Vector3.ZERO
	d3._cam_spring_pos_3d = Vector3.ZERO
	d3._cam_spring_vel_3d = Vector3.ZERO
	d3._cam_focus_3d = end_focus
	d3._cam_dist = end_dist
	d3._cam_pitch_deg = end_pitch
	d3._cam_yaw_deg = end_yaw
	d3._cam_base_fov_deg = end_fov
	if is_instance_valid(d3._fp_ceiling_root):
		if _fp_ceiling_title_only:
			var ce_par: Node = d3._fp_ceiling_root.get_parent()
			if ce_par != null:
				ce_par.remove_child(d3._fp_ceiling_root)
			d3._fp_ceiling_root.queue_free()
			d3._fp_ceiling_root = null
			_fp_ceiling_title_only = false
		else:
			d3._fp_ceiling_root.visible = false
	if d3.cam3d != null and is_instance_valid(d3.cam3d):
		var pr: float = deg_to_rad(end_pitch)
		var off_d := Vector3(0.0, sin(pr), cos(pr))
		if absf(end_yaw) > 0.05:
			off_d = off_d.rotated(Vector3.UP, deg_to_rad(end_yaw))
		d3.cam3d.look_at_from_position(end_focus + off_d * end_dist, end_focus, Vector3.UP)
		d3.cam3d.fov = end_fov

func on_notification(what: int) -> void:
	if what == Node.NOTIFICATION_APPLICATION_FOCUS_OUT or what == Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_set_ots_mouse_captured(false)

func handle_input(event: InputEvent) -> void:
	if d3 == null:
		return
	if bool(d3._cam_ots_mouse_captured) and bool(d3._cam_ots_snap_active) and event is InputEventMouseMotion:
		if float(d3._cam_ots_capture_guard_t) <= 0.0:
			var mm := event as InputEventMouseMotion
			var rel: Vector2 = mm.relative.limit_length(220.0)
			const OTS_SENS_X: float = 0.18
			const OTS_SENS_Y: float = 0.14
			d3._cam_ots_snap_yaw_deg = rad_to_deg(wrapf(deg_to_rad(float(d3._cam_ots_snap_yaw_deg) - rel.x * OTS_SENS_X), -PI, PI))
			var fp_act: bool = bool(d3._cam_fp_active)
			var p_off_min: float = -45.0 if fp_act else -28.0
			var p_off_max: float = 55.0 if fp_act else 28.0
			d3._cam_ots_pitch_offset_deg = clampf(float(d3._cam_ots_pitch_offset_deg) + rel.y * OTS_SENS_Y, p_off_min, p_off_max)
			if bool(d3._cam_fp_hide_hero):
				d3._fp_sway_target = ((d3._fp_sway_target as Vector2) + Vector2(-rel.x * 0.0007, rel.y * 0.0006)).limit_length(0.035)
			# 1:1 zero-lag mouselook once entry glide finishes
			if bool(d3._cam_ots_glide_settled):
				d3._cam_yaw_deg = d3._cam_ots_snap_yaw_deg
				var base_p_in: float = 0.0 if fp_act else CAM_OTS_PITCH_DEG
				var p_min_in: float = -45.0 if fp_act else -16.0
				var p_max_in: float = 55.0 if fp_act else 40.0
				d3._cam_pitch_deg = clampf(base_p_in + float(d3._cam_ots_pitch_offset_deg), p_min_in, p_max_in)
	if not bool(d3._crane_glide_active):
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			_cancel_crane_glide(true)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_cancel_crane_glide(true)

func step_camera(delta: float) -> void:
	if d3 == null or d3.cam3d == null or m == null or m.cam == null:
		return
	var cam3d: Camera3D = d3.cam3d
	if float(d3._cam_ots_capture_guard_t) > 0.0:
		d3._cam_ots_capture_guard_t = maxf(0.0, float(d3._cam_ots_capture_guard_t) - maxf(0.0, delta))
	var is_mm_edit: bool = (m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing)
	var rm_on: bool = bool(m.get("reduced_motion_enabled"))
	var dt_cam: float = clampf(delta, 0.0, 0.10)
	var sd_cam: Variant = m.get("slice_director")
	var title_vista_on: bool = (not is_mm_edit and sd_cam != null and sd_cam.has_method("is_title_vista_active") and bool(sd_cam.call("is_title_vista_active")))
	var title_fly_on: bool = (not is_mm_edit and not title_vista_on and sd_cam != null and sd_cam.has_method("is_title_fly_in_active") and bool(sd_cam.call("is_title_fly_in_active")))
	var title_cam_override: bool = title_vista_on or title_fly_on
	if title_vista_on and not rm_on:
		_title_vista_t += dt_cam
	if not title_fly_on and _fly_in_pose_captured and not title_vista_on:
		_fly_in_pose_captured = false
	var ots_u: float = clampf((m.cam.zoom.x - 1.96) / (2.65 - 1.96), 0.0, 1.0)
	var ots_t: float = 0.0 if (is_mm_edit or m.intro_pan_active or title_cam_override) else (ots_u * ots_u * (3.0 - 2.0 * ots_u))
	var want_ots_mode: bool = (m.target_zoom >= 2.25 and not is_mm_edit and not m.intro_pan_active and not title_cam_override and not bool(d3._crane_glide_active) and not m.player_ent.is_empty())
	var want_fp_mode: bool = (want_ots_mode and m.target_zoom >= CAM_FP_ZOOM_THRESH)
	d3._cam_fp_active = want_fp_mode
	var cur_view_idx: int = 2 if want_fp_mode else (1 if want_ots_mode else 0)
	var prev_view_idx: int = int(d3._cam_attunement_view_idx)
	if cur_view_idx != prev_view_idx:
		if prev_view_idx >= 1 and cur_view_idx == 0 and m.realtime != null and m.realtime.has_method("engage_pullout_wasd_latch"):
			m.realtime.call("engage_pullout_wasd_latch")
		d3._cam_attunement_view_idx = cur_view_idx
		d3._cam_attunement_t = 1.0 if rm_on else 0.0
	elif not is_mm_edit and not m.intro_pan_active and not title_cam_override:
		if rm_on:
			d3._cam_attunement_t = 1.0
		else:
			d3._cam_attunement_t = minf(1.0, float(d3._cam_attunement_t) + clampf(delta, 0.0, 1.0) / CAM_ATTUNEMENT_SETTLE_SEC)
	if _overlook_tremor_t > 0.0:
		_overlook_tremor_t = maxf(0.0, _overlook_tremor_t - dt_cam)
		if _overlook_tremor_t <= 0.0:
			_overlook_tremor_amp = 0.0
	var fp_u: float = clampf((m.cam.zoom.x - 2.65) / (3.20 - 2.65), 0.0, 1.0)
	var fp_s: float = fp_u * fp_u * (3.0 - 2.0 * fp_u)
	var fp_goal: float = 0.0
	if want_fp_mode:
		fp_goal = fp_s
	elif want_ots_mode and float(d3._cam_fp_blend) > 0.001 and m.cam.zoom.x > 2.76:
		fp_goal = fp_s
	var fp_alpha: float = 1.0 - exp(-(22.0 if rm_on else 12.0) * dt_cam)
	d3._cam_fp_blend = lerpf(float(d3._cam_fp_blend), fp_goal, fp_alpha)
	if not want_fp_mode and float(d3._cam_fp_blend) < 0.004:
		d3._cam_fp_blend = 0.0
	elif want_fp_mode and float(d3._cam_fp_blend) > 0.996:
		d3._cam_fp_blend = 1.0

	if want_ots_mode:
		var ots_modal_open: bool = (m.modal_overlay != null and m.modal_overlay.visible)
		var ots_ctx_open: bool = (m.ctx_menu != null and m.ctx_menu.visible)
		var ots_demo_on: bool = (m.is_sandbox_mode and m.sandbox != null and m.sandbox.is_demo_active())
		var ots_win_focused: bool = (d3.is_inside_tree() and d3.get_window() != null and d3.get_window().has_focus())
		if not bool(d3._cam_ots_snap_active):
			var ots_face := Vector2(0.0, -1.0)
			if m.realtime != null and m.realtime.aim_dir.length_squared() > 0.001:
				ots_face = m.realtime.aim_dir.normalized()
			elif m.player_ent.has("facing_dir") and (m.player_ent["facing_dir"] as Vector2).length_squared() > 0.001:
				ots_face = (m.player_ent["facing_dir"] as Vector2).normalized()
			elif m.player_ent.get("vel") is Vector2 and (m.player_ent["vel"] as Vector2).length_squared() > 9.0:
				ots_face = (m.player_ent["vel"] as Vector2).normalized()
			elif is_instance_valid(m.player_ent.get("rig3d")):
				var r_yaw: float = float((m.player_ent["rig3d"] as Node3D).rotation.y)
				ots_face = Vector2(sin(r_yaw), cos(r_yaw)).normalized()
			d3._cam_ots_snap_yaw_deg = rad_to_deg(atan2(-ots_face.x, -ots_face.y))
			d3._cam_ots_pitch_offset_deg = 0.0
			d3._cam_ots_arm_dist = maxf(float(d3._cam_dist), CAM_OTS_DIST_M)
			d3._cam_ots_snap_active = true
			d3._cam_ots_glide_settled = false
		var want_cap: bool = (
			m.realtime_mode
			and not ots_modal_open
			and not ots_ctx_open
			and not ots_demo_on
			and not bool(m.get("clip_mode"))
			and not Input.is_key_pressed(KEY_ALT)
			and ots_win_focused
			and DisplayServer.get_name() != "headless"
		)
		_set_ots_mouse_captured(want_cap)
		if not bool(d3._cam_ots_mouse_captured) and not ots_modal_open:
			# Fallback chase-cam follow when cursor isn't captured (headless, unfocused, turn-based, demo)
			var ots_dt: float = clampf(delta, 0.0, 0.05)
			var ots_typing: bool = false
			if d3.is_inside_tree() and d3.get_viewport() != null:
				var ots_fo: Control = d3.get_viewport().gui_get_focus_owner()
				ots_typing = (ots_fo is LineEdit or ots_fo is TextEdit)
			var ots_raw_x: float = 0.0
			var ots_raw_y: float = 0.0
			if not ots_typing and not ots_demo_on:
				if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
					ots_raw_x += 1.0
				if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
					ots_raw_x -= 1.0
				if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
					ots_raw_y += 1.0
				if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
					ots_raw_y -= 1.0
			if absf(ots_raw_x) > 0.01 and ots_raw_y <= 0.1:
				var ots_turn_dps: float = 95.0 if ots_raw_y < -0.1 else 78.0
				d3._cam_ots_snap_yaw_deg = rad_to_deg(wrapf(deg_to_rad(float(d3._cam_ots_snap_yaw_deg) - ots_raw_x * ots_turn_dps * ots_dt), -PI, PI))
			elif ots_raw_x == 0.0 and ots_raw_y == 0.0:
				var pv_ots: Vector2 = m.player_ent.get("vel", Vector2.ZERO)
				if pv_ots.length_squared() > 900.0:
					var vel_yaw_rad: float = atan2(-pv_ots.x, -pv_ots.y)
					d3._cam_ots_snap_yaw_deg = rad_to_deg(lerp_angle(deg_to_rad(float(d3._cam_ots_snap_yaw_deg)), vel_yaw_rad, minf(1.0, ots_dt * 3.5)))
	else:
		d3._cam_ots_snap_active = false
		d3._cam_ots_glide_settled = false
		d3._cam_ots_pitch_offset_deg = 0.0
		_set_ots_mouse_captured(false)

	var cam_off_2d: Vector2 = m.cam.offset
	var sp2_v: Variant = m.get("_cam_spring_pos")
	if sp2_v is Vector2:
		cam_off_2d -= sp2_v as Vector2
	var target_2d: Vector2 = m.cam.position if is_mm_edit else (m.cam.position + cam_off_2d)
	# Undo 2D elevation pixel bias so 3D target stays cleanly locked on actual (X, Z) floor
	var hero_ground_y: float = 1.15
	var focus_y: float = 1.15
	if not is_mm_edit and not m.intro_pan_active and not m.player_ent.is_empty():
		var pw: Vector2 = m.player_ent.get("wpos", target_2d)
		var pey: float = float(m.player_ent.get("visual_elev_y", 0.0))
		target_2d.y -= pey
		if ots_t > 0.001:
			# Anchor pivot directly onto hero wpos in Band-3 OTS so 2D parallax & lead never cause orbit wobble
			target_2d = target_2d.lerp(pw, ots_t)
		var cam_hy: float = float(d3.sample_height_3d(pw))
		var cam_air: bool = bool(m.player_ent.get("platform_jump_active", false)) or (m.realtime != null and m.realtime.is_player_airborne())
		if str(m.player_ent.get("platform_id", "")) != "":
			cam_hy = float(m.player_ent.get("platform_base_y3", cam_hy)) + float(m.player_ent.get("platform_deck_z", 0.0))
		elif cam_air and bool(d3._is_wpos_over_chasm_3d(pw, m.player_ent.get("pos", Vector2i(-1, -1)))):
			cam_hy = float(m.player_ent.get("platform_jump_y3", cam_hy))
		hero_ground_y = cam_hy
		var hz_p: float = maxf(0.0, float(m.player_ent.get("height_z", 0.0)))
		var p_spd_fp: float = (m.player_ent.get("vel", Vector2.ZERO) as Vector2).length()
		var move_ratio_fp: float = clampf(p_spd_fp / 180.0, 0.0, 1.0) if (hz_p <= 0.05) else 0.0
		if move_ratio_fp > 0.05 and not rm_on:
			d3._fp_bob_phase = float(d3._fp_bob_phase) + delta * 10.5
		var bob_y: float = (sin(float(d3._fp_bob_phase)) * 0.024 * move_ratio_fp * float(d3._cam_fp_blend)) if not rm_on else 0.0
		focus_y = cam_hy + lerpf(lerpf(0.85, CAM_OTS_FOCUS_Y_ADD, ots_t), CAM_FP_EYE_H, float(d3._cam_fp_blend)) + hz_p * float(d3._cam_fp_blend) + bob_y
		d3._intro_focus_y_init = false
	elif is_mm_edit:
		focus_y = clampf(float(d3.sample_height_3d(target_2d)) + 0.55, 1.15, 5.15)
		d3._intro_focus_y_init = false
	else:
		var pan_target_y: float = float(d3.sample_height_3d(target_2d)) + 0.65
		if not bool(d3._intro_focus_y_init):
			d3._intro_focus_y = pan_target_y
			d3._intro_focus_y_init = true
		else:
			d3._intro_focus_y = lerpf(float(d3._intro_focus_y), pan_target_y, minf(1.0, delta * 5.5))
		focus_y = float(d3._intro_focus_y)

	var goal_lookahead := Vector3.ZERO
	var goal_breath_dist: float = 0.0
	var goal_breath_pitch: float = 0.0
	var goal_overlook: float = 0.0
	var modal_up: bool = (m.modal_overlay != null and m.modal_overlay.visible)
	if not is_mm_edit and not m.intro_pan_active and not modal_up and not m.player_ent.is_empty():
		goal_overlook = _compute_goal_overlook()
	d3._cam_overlook_blend = lerpf(float(d3._cam_overlook_blend), goal_overlook, minf(1.0, delta * 3.2))
	d3._cam_overlook_dist = float(d3._cam_overlook_blend) * 2.6
	d3._cam_overlook_pitch = -float(d3._cam_overlook_blend) * 2.8
	d3._cam_overlook_look_z = float(d3._cam_overlook_blend) * 0.8

	var goal_plat_dp: Vector2 = Vector2.ZERO
	if not is_mm_edit and not m.intro_pan_active and not modal_up and not m.player_ent.is_empty():
		goal_plat_dp = _compute_goal_smart_zoom(goal_overlook, target_2d, rm_on)
	d3._cam_platform_dist = lerpf(float(d3._cam_platform_dist), goal_plat_dp.x, minf(1.0, delta * 2.8))
	d3._cam_platform_pitch = lerpf(float(d3._cam_platform_pitch), goal_plat_dp.y, minf(1.0, delta * 2.8))

	if not is_mm_edit and not m.intro_pan_active and not modal_up and not m.player_ent.is_empty() and m.realtime != null:
		var rt_c = m.realtime
		if bool(d3._cam_ots_snap_active):
			goal_lookahead = Vector3.ZERO
		else:
			goal_lookahead = _compute_goal_lookahead(float(d3._cam_overlook_blend), ots_t, rm_on)
		if rt_c.focus_active:
			goal_breath_dist = -1.45
			goal_breath_pitch = -2.0
		elif rt_c.is_player_airborne():
			goal_breath_dist = 0.30
			goal_breath_pitch = 0.35
	else:
		goal_lookahead.z += float(d3._cam_overlook_look_z)
	d3._cam_lookahead_3d = (d3._cam_lookahead_3d as Vector3).lerp(goal_lookahead, minf(1.0, delta * (14.0 if bool(d3._cam_ots_snap_active) else 4.6)))
	d3._cam_breath_dist = lerpf(float(d3._cam_breath_dist), goal_breath_dist, minf(1.0, delta * 6.5))
	d3._cam_breath_pitch = lerpf(float(d3._cam_breath_pitch), goal_breath_pitch, minf(1.0, delta * 6.5))

	if rm_on:
		d3._cam_ots_shoulder_x = 0.0
	else:
		var goal_shoulder_x: float = 0.0
		if not is_mm_edit and not m.intro_pan_active and not modal_up and not m.player_ent.is_empty():
			goal_shoulder_x = (CAM_OTS_SHOULDER_MAX_M * ots_t * (1.0 - float(d3._cam_fp_blend))) if bool(d3._cam_ots_snap_active) else 0.0
		d3._cam_ots_shoulder_x = lerpf(float(d3._cam_ots_shoulder_x), goal_shoulder_x, 1.0 - exp(-(18.0 if rm_on else 7.5) * dt_cam))

	var ots_right_yr: float = deg_to_rad(float(d3._cam_yaw_deg))
	var ots_right_3d := Vector3(cos(ots_right_yr), 0.0, -sin(ots_right_yr))
	var goal_3d := Vector3(target_2d.x * SCALE_2D_TO_3D, focus_y, target_2d.y * SCALE_2D_TO_3D) + ots_right_3d * float(d3._cam_ots_shoulder_x) + (d3._cam_lookahead_3d as Vector3)
	var lerp_rate: float = minf(1.0, delta * (14.0 if not m.intro_pan_active else 9.0))
	var crane_override: bool = false
	var crane_eu: float = 0.0
	var allow_crane: bool = (bool(d3.active) and not is_mm_edit and not title_cam_override and not bool(m.get("clip_mode")) and bool(m.intro_pan_active) and _is_flagship_foundry_map())
	var crane_just_started: bool = false
	if allow_crane and not bool(d3._crane_glide_active) and not bool(d3._crane_glide_done_for_floor):
		d3._crane_glide_active = true
		d3._crane_glide_t = 0.0
		d3._crane_glide_start_player_2d = m.player_ent.get("wpos", Vector2.ZERO) if not m.player_ent.is_empty() else Vector2.ZERO
		crane_just_started = true
	if bool(d3._crane_glide_active):
		var cancel_cg: bool = not allow_crane
		if not cancel_cg and not m.player_ent.is_empty():
			var cur_pw_cg: Vector2 = m.player_ent.get("wpos", d3._crane_glide_start_player_2d)
			if cur_pw_cg.distance_squared_to(d3._crane_glide_start_player_2d as Vector2) > 16.0:
				cancel_cg = true
		if cancel_cg:
			_cancel_crane_glide(allow_crane)
		else:
			if not crane_just_started:
				d3._crane_glide_t = float(d3._crane_glide_t) + clampf(delta, 0.0, 0.10)
			var u_cg: float = clampf(float(d3._crane_glide_t) / CRANE_GLIDE_DUR, 0.0, 1.0)
			crane_eu = (4.0 * u_cg * u_cg * u_cg) if u_cg < 0.5 else (1.0 - pow(-2.0 * u_cg + 2.0, 3.0) * 0.5)
			var tp_mold := Vector2i(28, 11)
			var tp_fall := Vector2i(15, 6)
			var tp_hero: Vector2i = m.player_ent.get("pos", Vector2i(13, 5)) if not m.player_ent.is_empty() else Vector2i(13, 5)
			var p0_cg := Vector3((float(tp_mold.x) + 0.5) * TILE_3D, Builder.elev_to_y(int(m.elevation.get(tp_mold, 2))) + 1.0, (float(tp_mold.y) + 0.5) * TILE_3D)
			var p1_cg := Vector3((float(tp_fall.x) + 0.5) * TILE_3D, Builder.elev_to_y(int(m.elevation.get(tp_fall, 4))) + 1.25, (float(tp_fall.y) + 0.5) * TILE_3D)
			var p2_cg := Vector3((float(tp_hero.x) + 0.5) * TILE_3D, Builder.elev_to_y(int(m.elevation.get(tp_hero, 4))) + 0.85, (float(tp_hero.y) + 0.5) * TILE_3D)
			var ctrl_cg: Vector3 = p1_cg * 2.0 - (p0_cg + p2_cg) * 0.5
			var inv_eu: float = 1.0 - crane_eu
			goal_3d = p0_cg * (inv_eu * inv_eu) + ctrl_cg * (2.0 * inv_eu * crane_eu) + p2_cg * (crane_eu * crane_eu)
			lerp_rate = 1.0
			crane_override = true
			if u_cg >= 1.0:
				d3._crane_glide_active = false
				d3._crane_glide_done_for_floor = true
				if m.has_method("finish_floor_intro_pan"):
					m.call("finish_floor_intro_pan", false)

	if bool(d3._cam_peek_active):
		var cancel_peek: bool = is_mm_edit or bool(m.get("clip_mode")) or bool(m.get("intro_pan_active"))
		if not cancel_peek and not m.player_ent.is_empty():
			var cur_pw: Vector2 = m.player_ent.get("wpos", d3._cam_peek_start_player_2d)
			if cur_pw.distance_squared_to(d3._cam_peek_start_player_2d as Vector2) > (24.0 * 24.0):
				cancel_peek = true
		d3._cam_peek_elapsed = float(d3._cam_peek_elapsed) + delta
		if cancel_peek or float(d3._cam_peek_elapsed) >= float(d3._cam_peek_hold):
			d3._cam_peek_active = false
		else:
			var ramp_t: float = minf(0.22, float(d3._cam_peek_hold) * 0.45)
			var u_in: float = clampf(float(d3._cam_peek_elapsed) / maxf(0.02, ramp_t), 0.0, 1.0)
			var ease_in: float = u_in * u_in * (3.0 - 2.0 * u_in)
			var peek_tgt: Vector3 = d3._cam_peek_target_3d
			var peek_off: Vector3 = peek_tgt - goal_3d
			var peek_xz := Vector2(peek_off.x, peek_off.z).limit_length(12.0 * TILE_3D)
			var clamped_peek := Vector3(goal_3d.x + peek_xz.x, clampf(peek_tgt.y, goal_3d.y - 4.0, goal_3d.y + 4.0), goal_3d.z + peek_xz.y)
			goal_3d = goal_3d.lerp(clamped_peek, ease_in * 0.82)
			lerp_rate = minf(1.0, delta * 7.5)

	step_overlook_rail_lean_ex(delta, is_mm_edit, modal_up or bool(d3._cam_ots_snap_active), rm_on, crane_override, focus_y)
	if float(d3._overlook_lean_01) > 0.001 and not bool(d3._cam_ots_snap_active) and not crane_override and not is_mm_edit:
		var vista_c: Vector3 = d3._overlook_vista_center
		var dir_ov := Vector3(vista_c.x - goal_3d.x, 0.0, vista_c.z - goal_3d.z)
		dir_ov = dir_ov.normalized() if dir_ov.length_squared() > 0.01 else Vector3(0.0, 0.0, -1.0)
		goal_3d += dir_ov * (OVERLOOK_LOOKAHEAD_M * float(d3._overlook_lean_01))
	if bool(d3._cam_ots_snap_active) and not crane_override and not is_mm_edit and not title_cam_override:
		# Crisp hero tracking in OTS: tight XZ lock so hero never drifts off-shoulder, smooth Y for stairs/jumps
		var xz_r: float = minf(1.0, delta * 34.0)
		var y_r: float = minf(1.0, delta * 16.0)
		var cf_cur: Vector3 = d3._cam_focus_3d
		d3._cam_focus_3d = Vector3(lerpf(cf_cur.x, goal_3d.x, xz_r), lerpf(cf_cur.y, goal_3d.y, y_r), lerpf(cf_cur.z, goal_3d.z, xz_r))
	elif not title_cam_override:
		d3._cam_focus_3d = (d3._cam_focus_3d as Vector3).lerp(goal_3d, lerp_rate)

	d3._cam_punch_3d = (d3._cam_punch_3d as Vector3).lerp(Vector3.ZERO, minf(1.0, delta * 14.0))
	const CAM_SPRING_3D_OMEGA: float = 22.0
	var sp_pos: Vector3 = d3._cam_spring_pos_3d
	var sp_vel: Vector3 = d3._cam_spring_vel_3d
	if not sp_pos.is_finite() or not sp_vel.is_finite():
		sp_pos = Vector3.ZERO
		sp_vel = Vector3.ZERO
	var sp3_dt: float = clampf(delta, 0.0, 0.10)
	if sp3_dt > 0.0 and (sp_pos.length_squared() > 0.0 or sp_vel.length_squared() > 0.0):
		var sp3_e: float = exp(-CAM_SPRING_3D_OMEGA * sp3_dt)
		var sp3_j: Vector3 = sp_vel + sp_pos * CAM_SPRING_3D_OMEGA
		sp_pos = ((sp_pos + sp3_j * sp3_dt) * sp3_e).limit_length(0.35)
		sp_vel = ((sp_vel - sp3_j * (CAM_SPRING_3D_OMEGA * sp3_dt)) * sp3_e).limit_length(12.0)
	if sp_pos.length_squared() < 1e-6 and sp_vel.length_squared() < 1e-4:
		sp_pos = Vector3.ZERO
		sp_vel = Vector3.ZERO
	d3._cam_spring_pos_3d = sp_pos
	d3._cam_spring_vel_3d = sp_vel

	var nudge_cur: Vector3 = d3._cam_nudge_3d
	if nudge_cur.length_squared() > 1e-8:
		nudge_cur = nudge_cur.lerp(Vector3.ZERO, minf(1.0, maxf(0.0, delta) * 18.0))
		if nudge_cur.length_squared() <= 1e-6:
			nudge_cur = Vector3.ZERO
		d3._cam_nudge_3d = nudge_cur

	var ots_eff: float = 0.0 if (is_mm_edit or m.intro_pan_active or crane_override or title_cam_override) else ots_t
	var iso_mod_w: float = 1.0 - ots_eff
	var neg_mod_scale: float = lerpf(1.0, 0.25, ots_eff)
	var b_dist: float = float(d3._cam_breath_dist)
	var p_dist: float = float(d3._cam_platform_dist)
	var b_pitch: float = float(d3._cam_breath_pitch)
	var p_pitch: float = float(d3._cam_platform_pitch)
	var eff_breath_dist: float = b_dist * (neg_mod_scale if b_dist < 0.0 else 1.0) * iso_mod_w
	var eff_plat_dist: float = p_dist * (neg_mod_scale if p_dist < 0.0 else 1.0) * iso_mod_w
	var eff_breath_pitch: float = b_pitch * (neg_mod_scale if b_pitch < 0.0 else 1.0) * iso_mod_w
	var eff_plat_pitch: float = p_pitch * (neg_mod_scale if p_pitch < 0.0 else 1.0) * iso_mod_w

	var zoom_punch_off: float = 0.0
	if float(d3._zoom_punch_t) > 0.0 and float(d3._zoom_punch_dur) > 0.001:
		var zpu: float = clampf(float(d3._zoom_punch_t) / float(d3._zoom_punch_dur), 0.0, 1.0)
		zoom_punch_off = float(d3._zoom_punch_amt) * sin(zpu * PI)
	var goal_dist: float = zoom_to_cam_dist(m.cam.zoom.x + zoom_punch_off) + eff_breath_dist + float(d3._cam_overlook_dist) * iso_mod_w + (eff_plat_dist if not is_mm_edit else 0.0)
	if float(d3._overlook_lean_01) > 0.001 and not bool(d3._cam_ots_snap_active) and not crane_override and not is_mm_edit and not title_cam_override:
		goal_dist = minf(goal_dist * lerpf(1.0, 1.0 / OVERLOOK_ZOOM_MULT, float(d3._overlook_lean_01)), 42.0)
	if not is_mm_edit and not crane_override and not title_cam_override:
		goal_dist = maxf(goal_dist, lerpf(3.0, 0.0, float(d3._cam_fp_blend)) if bool(d3._cam_ots_snap_active) else 4.95)
	if crane_override:
		goal_dist = lerpf(28.5, zoom_to_cam_dist(1.48), crane_eu)
	if title_vista_on:
		var tv_pose: Dictionary = _compute_title_vista_pose(not rm_on)
		_title_vista_last_valid = true
		_title_vista_last_focus = tv_pose["focus"] as Vector3
		_title_vista_last_dist = float(tv_pose["dist"])
		_title_vista_last_pitch = float(tv_pose["pitch"])
		_title_vista_last_yaw = float(tv_pose["yaw"])
		_title_vista_last_fov = float(tv_pose["fov"])
		d3._cam_focus_3d = _title_vista_last_focus
		d3._cam_dist = _title_vista_last_dist
		d3._cam_pitch_deg = _title_vista_last_pitch
		d3._cam_yaw_deg = _title_vista_last_yaw
		d3._cam_base_fov_deg = _title_vista_last_fov
	elif title_fly_on:
		if not _fly_in_pose_captured:
			begin_title_fly_in_transition()
		var q_fly: float = clampf(float(sd_cam.call("get_title_fly_in_progress")), 0.0, 1.0)
		var end_fly: Dictionary = _compute_gameplay_iso_pose()
		var end_ov_fly: float = float(end_fly["overlook"])
		var end_plat_fly: Vector2 = end_fly["plat_dp"] as Vector2
		var end_la_fly: Vector3 = end_fly["lookahead"] as Vector3
		var crane_arc: float = sin(q_fly * PI)
		var q_pitch: float = pow(q_fly, 0.72)
		q_pitch = q_pitch * q_pitch * (3.0 - 2.0 * q_pitch)
		d3._crane_glide_done_for_floor = true
		d3._cam_overlook_blend = end_ov_fly * q_fly
		d3._cam_overlook_dist = d3._cam_overlook_blend * 2.6
		d3._cam_overlook_pitch = -d3._cam_overlook_blend * 2.8
		d3._cam_overlook_look_z = d3._cam_overlook_blend * 0.8
		d3._cam_platform_dist = end_plat_fly.x * q_fly
		d3._cam_platform_pitch = end_plat_fly.y * q_fly
		d3._cam_lookahead_3d = end_la_fly * q_fly
		d3._cam_focus_3d = _fly_in_start_focus.lerp(end_fly["focus"] as Vector3, q_fly) + Vector3(0.0, crane_arc * TITLE_FLY_IN_CRANE_LIFT_M, 0.0)
		d3._cam_dist = lerpf(_fly_in_start_dist, float(end_fly["dist"]), q_fly) + crane_arc * TITLE_FLY_IN_ARC_DIST_M
		d3._cam_pitch_deg = lerpf(_fly_in_start_pitch, float(end_fly["pitch"]), q_pitch)
		d3._cam_yaw_deg = rad_to_deg(lerp_angle(deg_to_rad(_fly_in_start_yaw), deg_to_rad(float(end_fly["yaw"])), q_fly))
		d3._cam_base_fov_deg = lerpf(_fly_in_start_fov, float(end_fly["fov"]), q_fly)
	else:
		var dist_rate: float = 18.0 if (zoom_punch_off > 0.001 or rm_on) else (12.0 if crane_override else 9.0)
		d3._cam_dist = lerpf(float(d3._cam_dist), goal_dist, 1.0 - exp(-dist_rate * dt_cam))

		# Heroic angled 3D diorama camera pitch (zoom-coupled 42.5..35.5 deg, 39.5 at default 1.48 -> Band-3 OTS 12.0 deg)
		var z_norm_p: float = clampf((m.cam.zoom.x - 1.12) / (1.96 - 1.12), 0.0, 1.0)
		var base_pitch_z: float = lerpf(42.5, 35.5, z_norm_p)
		if ots_eff > 0.0001:
			base_pitch_z = lerpf(base_pitch_z, lerpf(CAM_OTS_PITCH_DEG, 0.0, float(d3._cam_fp_blend)), ots_eff)
		var goal_pitch: float = (base_pitch_z + eff_breath_pitch + float(d3._cam_overlook_pitch) * iso_mod_w + eff_plat_pitch) if not m.intro_pan_active else lerpf(45.5, 34.0, clampf((m.cam.zoom.x - 0.85) / 0.75, 0.0, 1.0))
		if bool(d3._cam_ots_snap_active) and not is_mm_edit and not crane_override:
			goal_pitch = clampf(goal_pitch + float(d3._cam_ots_pitch_offset_deg) * ots_eff, lerpf(-16.0, -45.0, float(d3._cam_fp_blend)), lerpf(40.0, 55.0, float(d3._cam_fp_blend)))
		elif not is_mm_edit and not crane_override:
			goal_pitch = maxf(goal_pitch, 15.5)
		if crane_override:
			goal_pitch = lerpf(44.0, 39.5, crane_eu)
		if float(d3._overlook_lean_01) > 0.001 and not bool(d3._cam_ots_snap_active) and not crane_override and not is_mm_edit:
			goal_pitch = lerpf(goal_pitch, OVERLOOK_PITCH_DEG, float(d3._overlook_lean_01))
		if is_mm_edit:
			match str(d3.editor_cam_mode):
				"GAMEPLAY":
					goal_pitch = 39.5
				"TOPDOWN":
					goal_pitch = 85.0
				_:
					goal_pitch = lerpf(58.0, 44.0, clampf((m.cam.zoom.x - 0.45) / 1.05, 0.0, 1.0))

		var goal_yaw: float = float(d3.editor_cam_yaw_deg) if is_mm_edit else (float(d3._cam_ots_snap_yaw_deg) if (bool(d3._cam_ots_snap_active) and not crane_override) else 0.0)
		if float(d3._overlook_lean_01) > 0.001 and not bool(d3._cam_ots_snap_active) and not crane_override and not is_mm_edit and (d3._overlook_vista_center as Vector3) != Vector3.ZERO:
			var vista_ov: Vector3 = d3._overlook_vista_center
			var dx_ov: float = vista_ov.x - goal_3d.x
			var dz_ov: float = vista_ov.z - goal_3d.z
			if dz_ov < -2.0:
				var target_ov_yaw: float = -clampf(rad_to_deg(atan2(dx_ov, maxf(2.0, -dz_ov))), -OVERLOOK_MAX_YAW_DEG, OVERLOOK_MAX_YAW_DEG)
				goal_yaw = lerpf(goal_yaw, target_ov_yaw, float(d3._overlook_lean_01))
		var yaw_diff_rad: float = wrapf(deg_to_rad(goal_yaw - float(d3._cam_yaw_deg)), -PI, PI)
		if bool(d3._cam_ots_snap_active) and ots_t >= 0.96 and absf(yaw_diff_rad) < 0.035 and absf(goal_pitch - float(d3._cam_pitch_deg)) < 1.5:
			d3._cam_ots_glide_settled = true
		if bool(d3._cam_ots_mouse_captured) and bool(d3._cam_ots_glide_settled):
			d3._cam_pitch_deg = goal_pitch
			d3._cam_yaw_deg = goal_yaw
		else:
			var pitch_rate: float = 18.0 if rm_on else (8.5 if bool(d3._cam_ots_snap_active) else 6.5)
			d3._cam_pitch_deg = lerpf(float(d3._cam_pitch_deg), goal_pitch, 1.0 - exp(-pitch_rate * dt_cam))
			if absf(yaw_diff_rad) > 0.0009:
				var yaw_rate: float = 18.0 if rm_on else 8.5
				d3._cam_yaw_deg = rad_to_deg(lerp_angle(deg_to_rad(float(d3._cam_yaw_deg)), deg_to_rad(goal_yaw), 1.0 - exp(-yaw_rate * dt_cam)))
			else:
				d3._cam_yaw_deg = goal_yaw

	var pitch_rad: float = deg_to_rad(float(d3._cam_pitch_deg))
	var cam_off_dir := Vector3(0.0, sin(pitch_rad), cos(pitch_rad))
	if absf(float(d3._cam_yaw_deg)) > 0.05:
		cam_off_dir = cam_off_dir.rotated(Vector3.UP, deg_to_rad(float(d3._cam_yaw_deg)))

	var cam_dist_cur: float = float(d3._cam_dist)
	var cam_focus_cur: Vector3 = d3._cam_focus_3d
	var eff_arm_dist: float = cam_dist_cur
	if bool(d3._cam_ots_snap_active) and cam_dist_cur > 0.25 and cam_dist_cur <= 7.5 and not is_mm_edit and not m.intro_pan_active and not crane_override and not m.player_ent.is_empty() and m.map_w > 0 and m.map_h > 0:
		# Smooth 24-step spring-arm (walls + closed doors + large immovable props) with lateral clearance
		var arm_orig := Vector3(cam_focus_cur.x, hero_ground_y + 1.48, cam_focus_cur.z)
		var arm_right := Vector3(cos(deg_to_rad(float(d3._cam_yaw_deg))), 0.0, -sin(deg_to_rad(float(d3._cam_yaw_deg)))) * 0.26
		var probe_len: float = cam_dist_cur + 0.35
		var max_prop_r2: float = (cam_dist_cur + 2.0) * (cam_dist_cur + 2.0)
		var block_props_xz: Array[Vector2] = []
		for e_bp in m.entities:
			if e_bp.get("kind") == "PROP" and int(e_bp.get("hp", 1)) > 0:
				var pk_bp: String = str(e_bp.get("prop_kind", ""))
				if pk_bp in ["CRUMBLING_PILLAR", "SHRINE", "FORGE_ANVIL", "BOULDER"]:
					var pw_bp: Vector2 = e_bp["wpos"] if e_bp.has("wpos") else m._grid_to_world(e_bp.get("pos", Vector2i.ZERO))
					var px_bp: float = pw_bp.x * SCALE_2D_TO_3D
					var pz_bp: float = pw_bp.y * SCALE_2D_TO_3D
					var dx_fbp: float = px_bp - cam_focus_cur.x
					var dz_fbp: float = pz_bp - cam_focus_cur.z
					if dx_fbp * dx_fbp + dz_fbp * dz_fbp <= max_prop_r2:
						block_props_xz.append(Vector2(px_bp, pz_bp))
		var block_furnaces_xz: Array[Vector2] = []
		for fp_arm in d3._foundry_furnace_positions:
			var fpx_arm: float = fp_arm.x
			var fpz_arm: float = fp_arm.z - 0.45
			var dxf_arm: float = fpx_arm - cam_focus_cur.x
			var dzf_arm: float = fpz_arm - cam_focus_cur.z
			if dxf_arm * dxf_arm + dzf_arm * dzf_arm <= max_prop_r2 + 4.0:
				block_furnaces_xz.append(Vector2(fpx_arm, fpz_arm))
		var target_arm: float = cam_dist_cur
		for si_arm in range(1, 25):
			var d_arm: float = probe_len * (float(si_arm) / 24.0)
			var sp_c: Vector3 = arm_orig + cam_off_dir * d_arm
			var hit_w: bool = false
			for lat_off in [Vector3.ZERO, arm_right, -arm_right]:
				var sp_chk: Vector3 = sp_c + (lat_off as Vector3)
				var gp_arm := Vector2i(int(floor(sp_chk.x / TILE_3D)), int(floor(sp_chk.z / TILE_3D)))
				if gp_arm.x >= 0 and gp_arm.y >= 0 and gp_arm.x < m.map_w and gp_arm.y < m.map_h:
					if m.walls.has(gp_arm):
						var wt_arm: float = float(m.elevation.get(gp_arm, 1)) * 1.15 + 4.2
						if sp_chk.y < wt_arm:
							hit_w = true
							break
					elif m.doors.has(gp_arm) and not bool(m.doors[gp_arm].get("open", false)):
						var dt_arm: float = float(m.elevation.get(gp_arm, 1)) * 1.15 + 3.2
						if sp_chk.y < dt_arm:
							hit_w = true
							break
					elif not m.chasms.has(gp_arm):
						var fl_arm_y: float = Builder.elev_to_y(int(m.elevation.get(gp_arm, 1))) + 0.42
						if sp_chk.y < fl_arm_y:
							hit_w = true
							break
				if sp_chk.y < hero_ground_y + 2.4 and not block_props_xz.is_empty():
					for bp_xz in block_props_xz:
						var dx_bp: float = sp_chk.x - bp_xz.x
						var dz_bp: float = sp_chk.z - bp_xz.y
						if dx_bp * dx_bp + dz_bp * dz_bp <= 0.7225:
							hit_w = true
							break
					if hit_w:
						break
				if sp_chk.y < hero_ground_y + 4.8 and not block_furnaces_xz.is_empty():
					for bf_xz in block_furnaces_xz:
						var dx_bf: float = sp_chk.x - bf_xz.x
						var dz_bf: float = sp_chk.z - bf_xz.y
						if dx_bf * dx_bf + dz_bf * dz_bf <= 1.25:
							hit_w = true
							break
					if hit_w:
						break
			if hit_w:
				target_arm = clampf(d_arm - 0.32, lerpf(1.35, 0.0, float(d3._cam_fp_blend)), cam_dist_cur)
				break
		var arm_spd: float = 30.0 if target_arm < float(d3._cam_ots_arm_dist) else 7.5
		d3._cam_ots_arm_dist = lerpf(float(d3._cam_ots_arm_dist), target_arm, minf(1.0, delta * arm_spd))
		eff_arm_dist = minf(cam_dist_cur, float(d3._cam_ots_arm_dist))
	else:
		d3._cam_ots_arm_dist = cam_dist_cur

	var tremor_imp := Vector3.ZERO
	if _overlook_tremor_t > 0.0 and _overlook_tremor_amp > 0.0005 and not title_cam_override and not is_mm_edit:
		var tr_u: float = _overlook_tremor_t / 0.28
		tremor_imp = Vector3(sin(_overlook_tremor_t * 64.0) * 0.45, cos(_overlook_tremor_t * 82.0), sin(_overlook_tremor_t * 47.0) * 0.35) * (_overlook_tremor_amp * tr_u)
	var cam_imp: Vector3 = Vector3.ZERO if title_cam_override else ((d3._cam_punch_3d as Vector3) + (d3._cam_nudge_3d as Vector3) + (d3._cam_spring_pos_3d as Vector3) + tremor_imp)
	var cam_pos_3d: Vector3
	if eff_arm_dist < 0.08:
		cam_pos_3d = cam_focus_cur + cam_imp * 0.28
		cam3d.look_at_from_position(cam_pos_3d, cam_pos_3d - cam_off_dir * 8.0, Vector3.UP)
	else:
		var cam_off: Vector3 = cam_off_dir * eff_arm_dist
		cam_pos_3d = cam_focus_cur + cam_off + cam_imp
		if float(d3._overlook_lean_01) > 0.001 and not bool(d3._cam_ots_snap_active) and not is_mm_edit and not title_cam_override and not m.player_ent.is_empty():
			var min_cam_y: float = hero_ground_y + OVERLOOK_MIN_CAM_HEIGHT_ABOVE_PLAYER_M
			if cam_pos_3d.y < min_cam_y:
				cam_pos_3d.y = min_cam_y
		if not is_mm_edit and not m.intro_pan_active and not crane_override and not title_cam_override and not m.player_ent.is_empty():
			cam_pos_3d.y = maxf(cam_pos_3d.y, hero_ground_y + lerpf(2.55, 0.55, ots_eff))
		elif title_fly_on and not m.player_ent.is_empty():
			cam_pos_3d.y = maxf(cam_pos_3d.y, hero_ground_y + 1.40)
		cam3d.look_at_from_position(cam_pos_3d, cam_focus_cur + cam_imp * 0.45, Vector3.UP)
	cam3d.near = lerpf(0.60, lerpf(0.15, 0.04, float(d3._cam_fp_blend)), ots_eff)

	if not title_cam_override:
		var goal_fov: float = lerpf(lerpf(CAM_BASE_FOV_DEG, CAM_OTS_FOV_DEG, ots_eff), CAM_FP_FOV_DEG, float(d3._cam_fp_blend))
		d3._cam_base_fov_deg = lerpf(float(d3._cam_base_fov_deg), goal_fov, 1.0 - exp(-(18.0 if rm_on else 8.5) * dt_cam))
	cam3d.fov = clampf(float(d3._cam_base_fov_deg) + ACT3_BREATH_FOV_DEG * get_act3_breath_weight(), 28.0, 78.0)

	var want_cut_en: float = 0.0 if bool(d3._cam_ots_snap_active) else 1.0
	if absf(want_cut_en - float(d3._last_cutaway_enabled)) > 0.01:
		apply_cutaway_enabled_float(want_cut_en)

	var want_rz: float = lerpf(6.4, 7.4, ots_eff)
	if absf(want_rz - float(d3._last_cutaway_rz)) > 0.02:
		d3._last_cutaway_rz = want_rz
		for sm_rz in d3._cutaway_shader_mats:
			if sm_rz != null and is_instance_valid(sm_rz):
				sm_rz.set_shader_parameter("cutaway_rz", want_rz)
		for mk_rz in ["wall_cathedral", "wall_cap"]:
			var mw_rz: ShaderMaterial = d3._mats.get(mk_rz) as ShaderMaterial
			if mw_rz != null and is_instance_valid(mw_rz) and not d3._cutaway_shader_mats.has(mw_rz):
				mw_rz.set_shader_parameter("cutaway_rz", want_rz)

	d3._cam_fp_hide_hero = (bool(d3._cam_ots_snap_active) and eff_arm_dist < 0.72 and not is_mm_edit and not m.intro_pan_active)
	var fp_vis_ots: float = ots_eff if (not is_mm_edit and not m.intro_pan_active and not crane_override and not title_cam_override and not bool(d3._crane_glide_active)) else 0.0
	sync_fp_visual_state_values(fp_vis_ots, float(d3._cam_fp_blend) if fp_vis_ots > 0.001 else 0.0)
	var want_title_dome: bool = (title_cam_override and not is_mm_edit and not m.intro_pan_active and not crane_override and int(d3._current_chapter()) >= 5 and is_instance_valid(d3.level_root))
	var want_ots_canopy: bool = (bool(d3._cam_ots_snap_active) and not is_mm_edit and not m.intro_pan_active and not crane_override and int(d3._current_chapter()) >= 5 and is_instance_valid(d3.level_root))
	if want_ots_canopy or want_title_dome:
		if not is_instance_valid(d3._fp_ceiling_root):
			d3._fp_ceiling_root = Builder.build_foundry_fp_ceiling_canopy(m, d3._mats)
			d3.level_root.add_child(d3._fp_ceiling_root)
			_fp_ceiling_title_only = (want_title_dome and not want_ots_canopy)
			var m_peri_fp: ShaderMaterial = d3._mats.get("_fmat_fp_perimeter_wall") as ShaderMaterial
			if m_peri_fp != null and is_instance_valid(m_peri_fp):
				var map_sz_fp := Vector2(float(maxi(1, int(d3._fov_w))) * TILE_3D, float(maxi(1, int(d3._fov_h))) * TILE_3D)
				var gi_fp: Texture2D = d3._get_gi_texture()
				m_peri_fp.set_shader_parameter("fov_tex", d3._fov_tex)
				m_peri_fp.set_shader_parameter("map_size_3d", map_sz_fp)
				m_peri_fp.set_shader_parameter("gi_tex", gi_fp)
				m_peri_fp.set_shader_parameter("gi_strength", 0.24 if gi_fp != null else 0.0)
				m_peri_fp.set_shader_parameter("bellows_pulse", d3._bellows_pulse)
				m_peri_fp.set_shader_parameter("pan_reveal", 1.0)
				m_peri_fp.set_shader_parameter("fp_view", fp_vis_ots)
				m_peri_fp.set_shader_parameter("ots_view", fp_vis_ots)
				m_peri_fp.set_shader_parameter("cutaway_enabled", 0.0)
				if not d3._fov_shader_mats.has(m_peri_fp):
					d3._fov_shader_mats.append(m_peri_fp)
			var m_canopy_fp: ShaderMaterial = d3._mats.get("_fmat_foundry_trim_canopy_dark") as ShaderMaterial
			if m_canopy_fp != null and is_instance_valid(m_canopy_fp):
				m_canopy_fp.set_shader_parameter("fp_view", fp_vis_ots)
				m_canopy_fp.set_shader_parameter("ots_view", fp_vis_ots)
		elif want_ots_canopy:
			_fp_ceiling_title_only = false
		d3._fp_ceiling_root.visible = true
		for ch_ce in d3._fp_ceiling_root.get_children():
			if ch_ce is Node3D:
				var is_dome_n: bool = (ch_ce.name == "FoundryCalderaCeilingDomeMI")
				(ch_ce as Node3D).visible = true if want_ots_canopy else is_dome_n
	elif is_instance_valid(d3._fp_ceiling_root):
		if _fp_ceiling_title_only:
			var ce_par2: Node = d3._fp_ceiling_root.get_parent()
			if ce_par2 != null:
				ce_par2.remove_child(d3._fp_ceiling_root)
			d3._fp_ceiling_root.queue_free()
			d3._fp_ceiling_root = null
			_fp_ceiling_title_only = false
		else:
			d3._fp_ceiling_root.visible = false
	if bool(d3._cam_ots_mouse_captured) and is_instance_valid(d3._cam_ots_reticle) and d3._cam_ots_reticle.visible:
		_update_ots_reticle_tint()
	_step_fp_weapon_viewmodel(delta)

	# Keep orthogonal real-time shadow frustum centered, dynamically zoomed in OTS/FP & texel-snapped
	if d3.key_light != null:
		var key_light: DirectionalLight3D = d3.key_light
		var ots_z: float = clampf(float(d3._last_fp_vis_ots), 0.0, 1.0)
		var dyn_sh_dist: float = lerpf(25.0, 13.5, ots_z)
		key_light.directional_shadow_max_distance = dyn_sh_dist
		key_light.shadow_normal_bias = lerpf(0.28, 0.14, ots_z)
		var fwd_xz := Vector3.ZERO
		if is_instance_valid(cam3d):
			var cf_s: Vector3 = -cam3d.global_basis.z
			var cf_xz := Vector3(cf_s.x, 0.0, cf_s.z)
			if cf_xz.length_squared() > 0.001:
				fwd_xz = cf_xz.normalized()
		var raw_lp: Vector3 = cam_focus_cur + fwd_xz * (3.5 * ots_z) + Vector3(12.0, 22.0, 14.0)
		if key_light.is_inside_tree():
			var lb: Basis = key_light.global_basis.orthonormalized()
			var texel_sz: float = (dyn_sh_dist * 2.0) / 1024.0
			var lx: float = floor(raw_lp.dot(lb.x) / texel_sz) * texel_sz
			var ly: float = floor(raw_lp.dot(lb.y) / texel_sz) * texel_sz
			var lz: float = raw_lp.dot(lb.z)
			key_light.global_position = lb.x * lx + lb.y * ly + lb.z * lz
		else:
			key_light.position = raw_lp

func apply_cutaway_enabled(enabled: bool) -> void:
	apply_cutaway_enabled_float(1.0 if enabled else 0.0)

func apply_cutaway_enabled_float(want_cut_en: float) -> void:
	if d3 == null:
		return
	d3._last_cutaway_enabled = want_cut_en
	for sm_ce in d3._cutaway_shader_mats:
		if sm_ce != null and is_instance_valid(sm_ce):
			sm_ce.set_shader_parameter("cutaway_enabled", want_cut_en)
	for mk_ce in ["wall_cathedral", "wall_cap"]:
		var mw_ce: ShaderMaterial = d3._mats.get(mk_ce) as ShaderMaterial
		if mw_ce != null and is_instance_valid(mw_ce) and not d3._cutaway_shader_mats.has(mw_ce):
			mw_ce.set_shader_parameter("cutaway_enabled", want_cut_en)
	var va_ce_v: Variant = d3._cat_data.get("vault_arch_mats")
	if va_ce_v is Array:
		for vam_ce_v in va_ce_v as Array:
			if vam_ce_v is ShaderMaterial and is_instance_valid(vam_ce_v):
				(vam_ce_v as ShaderMaterial).set_shader_parameter("cutaway_enabled", want_cut_en)

func sync_fp_visual_state(force_reset: bool = false) -> void:
	if d3 == null:
		return
	if force_reset:
		d3._last_fp_vis_ots = -1.0
		d3._last_fp_vis_blend = -1.0
		sync_fp_visual_state_values(0.0, 0.0)
		return
	if m == null or m.cam == null:
		sync_fp_visual_state_values(0.0, 0.0)
		return
	var is_mm_edit: bool = (m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing)
	var ots_u: float = clampf((m.cam.zoom.x - 1.96) / (2.65 - 1.96), 0.0, 1.0)
	var ots_t: float = 0.0 if (is_mm_edit or m.intro_pan_active or bool(d3._crane_glide_active)) else (ots_u * ots_u * (3.0 - 2.0 * ots_u))
	var fp_vis_ots: float = ots_t if (not is_mm_edit and not m.intro_pan_active and not bool(d3._crane_glide_active)) else 0.0
	var fp_blend_eff: float = float(d3._cam_fp_blend) if fp_vis_ots > 0.001 else 0.0
	sync_fp_visual_state_values(fp_vis_ots, fp_blend_eff)

func sync_fp_visual_state_values(ots_eff: float, fp_blend: float) -> void:
	if d3 == null:
		return
	var oc: float = clampf(ots_eff, 0.0, 1.0)
	var fb: float = clampf(fp_blend, 0.0, 1.0)
	if absf(oc - float(d3._last_fp_vis_ots)) <= 0.005 and absf(fb - float(d3._last_fp_vis_blend)) <= 0.005:
		return
	d3._last_fp_vis_ots = oc
	d3._last_fp_vis_blend = fb
	if m != null and m.sfx != null and m.sfx.has_method("set_camera_perspective_blend"):
		var persp_01: float = clampf(maxf(oc * 0.72, lerpf(oc * 0.72, 1.0, fb)), 0.0, 1.0)
		m.sfx.call("set_camera_perspective_blend", persp_01)
	for sm_fp in d3._world_shader_mats:
		if sm_fp != null and is_instance_valid(sm_fp):
			sm_fp.set_shader_parameter("fp_view", oc)
			sm_fp.set_shader_parameter("ots_view", oc)
	for gk_fp in ["godray", "godray_cool", "godray_crimson", "godray_slate", "godray_amethyst"]:
		var gm_fp: ShaderMaterial = d3._mats.get(gk_fp) as ShaderMaterial
		if gm_fp != null and is_instance_valid(gm_fp):
			gm_fp.set_shader_parameter("fp_view", oc)
	for fmk_fp in [
		"iron_deck_plate",
		"_fmat_foundry_trim_world",
		"_fmat_foundry_trim_prop",
		"_fmat_foundry_trim_furnace",
		"_fmat_foundry_trim_hang",
		"_fmat_foundry_trim_oil_cask",
		"_fmat_foundry_trim_canopy_dark",
		"_fmat_foundry_quad_iron",
		"_fmat_foundry_rocks_world",
		"_fmat_foundry_rocks_prop",
		"_fmat_fp_perimeter_wall",
	]:
		var fmm_fp: ShaderMaterial = d3._mats.get(fmk_fp) as ShaderMaterial
		if fmm_fp != null and is_instance_valid(fmm_fp):
			fmm_fp.set_shader_parameter("fp_view", oc)
			fmm_fp.set_shader_parameter("ots_view", oc)
	var is_ultra: bool = (str(d3.atmosphere_preset) == "ULTRA")
	var vp_fp: Viewport = d3.get_viewport() if d3.is_inside_tree() else null
	if vp_fp != null:
		vp_fp.mesh_lod_threshold = 0.65 if is_ultra else lerpf(3.5, 0.80, oc)
	if bool(d3._fp_env_base_valid) and m != null:
		var we_fp := m.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we_fp != null and we_fp.environment != null:
			var env_fp: Environment = we_fp.environment
			var is_f_fp: bool = (int(d3._current_chapter()) >= 5)
			var k_fp: float = oc if is_f_fp else (oc * 0.45)
			env_fp.fog_density = lerpf(float(d3._fp_env_base_fog_density), float(d3._fp_env_base_fog_density) * 0.28, k_fp)
			env_fp.fog_height = lerpf(float(d3._fp_env_base_fog_height), -1.8, k_fp)
			env_fp.fog_height_density = lerpf(float(d3._fp_env_base_fog_h_density), 0.03, k_fp)
			env_fp.fog_sky_affect = lerpf(float(d3._fp_env_base_fog_sky_affect), 0.04, k_fp)
			env_fp.volumetric_fog_density = lerpf(float(d3._fp_env_base_vfog_density), 0.0056 if is_f_fp else 0.0045, k_fp)
			env_fp.volumetric_fog_albedo = (d3._fp_env_base_vfog_albedo as Color).lerp(Color(0.28, 0.17, 0.13) if is_f_fp else Color(0.22, 0.18, 0.17), k_fp)
			env_fp.ssao_detail = 0.35 if is_ultra else ((0.42 * oc) if (str(d3.atmosphere_preset) == "CINEMATIC") else float(d3._fp_env_base_ssao_detail))
			env_fp.ssao_radius = lerpf(float(d3._fp_env_base_ssao_radius), 0.72, fb)
		if d3.hero_lantern != null:
			var kl_fp: float = oc if (int(d3._current_chapter()) >= 5) else (oc * 0.45)
			d3.hero_lantern.light_volumetric_fog_energy = lerpf(float(d3._fp_env_base_hero_vfog_en), 0.22, kl_fp)
	if d3.has_method("_apply_living_env_mood"):
		d3.call("_apply_living_env_mood")
	elif d3.get("lighting_rig") != null and d3.lighting_rig.has_method("apply_living_env_mood"):
		d3.lighting_rig.apply_living_env_mood(0.0)

func reset_fp_camera_state() -> void:
	if d3 == null:
		return
	d3._cam_fp_active = false
	d3._cam_fp_blend = 0.0
	d3._cam_fp_hide_hero = false
	d3._fp_bob_phase = 0.0
	d3._fp_swing_vis_t = 0.0
	d3._fp_parry_vis_t = 0.0
	d3._fp_sway_pos = Vector2.ZERO
	d3._fp_sway_target = Vector2.ZERO
	d3._fp_recoil_t = 0.0
	d3._fp_recoil_amt = 0.0
	d3._fp_weapon_hero_id = ""
	d3._fp_weapon_shader_mat = null
	d3._fp_gauntlet_mi = null
	d3._fp_charge_mat = null
	d3._fp_charge_mat_base_albedo = Color.WHITE
	d3._fp_charge_mat_base_em_on = false
	d3._fp_charge_mat_base_em_col = Color.BLACK
	d3._fp_charge_mat_base_em_e = 0.0
	if is_instance_valid(d3._fp_weapon_root):
		d3._fp_weapon_root.queue_free()
	d3._fp_weapon_root = null
	d3._fp_weapon_pivot = null
	if is_instance_valid(d3._fp_ceiling_root):
		d3._fp_ceiling_root.queue_free()
	d3._fp_ceiling_root = null
	d3._solid_decor_cache.clear()
	d3._solid_decor_dirty = true
	apply_cutaway_enabled_float(1.0)
	d3._last_fp_vis_ots = -1.0
	d3._last_fp_vis_blend = -1.0
	sync_fp_visual_state_values(0.0, 0.0)
	var m_id_r: Variant = d3._mats.get("iron_deck_plate")
	if m_id_r is ShaderMaterial and is_instance_valid(m_id_r):
		(m_id_r as ShaderMaterial).set_shader_parameter("ots_view", 0.0)
	_fp_ceiling_title_only = false
	if d3.cam3d != null and is_instance_valid(d3.cam3d):
		d3.cam3d.near = 0.60

func reset_overlook_camera_state() -> void:
	if d3 == null:
		return
	_duck_overlook_machinery(false)
	d3._overlook_vista_root = null
	d3._overlook_rail_tiles.clear()
	d3._overlook_rail_set.clear()
	d3._overlook_vista_center = Vector3.ZERO
	d3._cam_ots_shoulder_x = 0.0
	d3._cam_ots_snap_active = false
	d3._cam_ots_glide_settled = false
	d3._cam_ots_snap_yaw_deg = 0.0
	d3._cam_ots_pitch_offset_deg = 0.0
	d3._cam_ots_capture_guard_t = 0.0
	d3._cam_ots_arm_dist = CAM_OTS_DIST_M
	reset_fp_camera_state()
	_set_ots_mouse_captured(false)
	if is_instance_valid(d3._cam_ots_reticle):
		d3._cam_ots_reticle.visible = false
	d3._overlook_pause_t = 0.0
	d3._overlook_lean_01 = 0.0
	d3._overlook_active = false
	d3._overlook_last_player_2d = Vector2.ZERO
	d3._overlook_has_last_pos = false
	d3._overlook_whisper_fired_on_pause = false

func step_overlook_rail_lean(delta: float) -> void:
	if d3 == null:
		return
	var is_mm_edit: bool = (m != null and m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing)
	var modal_up: bool = (m != null and m.modal_overlay != null and m.modal_overlay.visible) or bool(d3._cam_ots_snap_active)
	var rm_on: bool = (m != null and bool(m.get("reduced_motion_enabled")))
	var crane_override: bool = bool(d3._crane_glide_active)
	var focus_y: float = (d3._cam_focus_3d as Vector3).y
	step_overlook_rail_lean_ex(delta, is_mm_edit, modal_up, rm_on, crane_override, focus_y)

func step_overlook_rail_lean_ex(delta: float, is_mm_edit: bool, modal_up: bool, rm_on: bool, crane_override: bool, focus_y: float) -> void:
	if d3 == null or bool(d3._c4_in_build_snap):
		return
	var eligible: bool = (
		bool(d3._c4_is_foundry)
		and not is_mm_edit
		and not modal_up
		and not rm_on
		and not crane_override
		and m != null
		and not bool(m.intro_pan_active)
		and not bool(d3._cam_peek_active)
		and not bool(m.get("clip_mode"))
		and not m.player_ent.is_empty()
		and not (d3._overlook_rail_set as Dictionary).is_empty()
	)
	var moved: bool = false
	var on_rail: bool = false
	var in_combat: bool = false
	var cur_pw_ov: Vector2 = Vector2.ZERO
	if eligible:
		cur_pw_ov = m.player_ent.get("wpos", Vector2.ZERO)
		var pv_ov: Vector2 = m.player_ent.get("vel", Vector2.ZERO)
		if bool(d3._overlook_has_last_pos) and cur_pw_ov.distance_squared_to(d3._overlook_last_player_2d as Vector2) > 4.0:
			moved = true
		if pv_ov.length_squared() > 16.0:
			moved = true
		d3._overlook_last_player_2d = cur_pw_ov
		d3._overlook_has_last_pos = true
		var hp_ov: Vector2i = m.player_ent.get("pos", Vector2i(-1, -1))
		on_rail = _is_player_on_overlook_rail(hp_ov)
		if on_rail and not moved:
			in_combat = _is_player_in_combat_for_overlook()
	else:
		d3._overlook_has_last_pos = false

	if eligible and on_rail and not moved and not in_combat:
		d3._overlook_pause_t = float(d3._overlook_pause_t) + maxf(0.0, delta)
		if float(d3._overlook_pause_t) >= OVERLOOK_PAUSE_SEC:
			if not bool(d3._overlook_active):
				d3._overlook_active = true
				_duck_overlook_machinery(true)
			if not bool(d3._overlook_whisper_fired_on_pause):
				d3._overlook_whisper_fired_on_pause = true
				var lv: Variant = m.get("living")
				if lv != null and lv.has_method("on_overlook_vista_enter"):
					var hid: String = ""
					var hd_v: Variant = m.get("hero_data")
					if hd_v is Dictionary:
						hid = str((hd_v as Dictionary).get("id", ""))
					if hid == "":
						hid = str(m.player_ent.get("hero_id", ""))
					var pw3 := Vector3(cur_pw_ov.x * SCALE_2D_TO_3D, focus_y, cur_pw_ov.y * SCALE_2D_TO_3D)
					lv.call("on_overlook_vista_enter", hid, pw3)
	else:
		if bool(d3._overlook_active):
			d3._overlook_active = false
			_duck_overlook_machinery(false)
		d3._overlook_pause_t = 0.0
		d3._overlook_whisper_fired_on_pause = false

	if rm_on or not bool(d3._c4_is_foundry) or is_mm_edit or (m != null and bool(m.intro_pan_active)):
		d3._overlook_lean_01 = 0.0
	else:
		var dt_l: float = maxf(0.0, delta)
		var ov_act: bool = bool(d3._overlook_active)
		d3._overlook_lean_01 = move_toward(float(d3._overlook_lean_01), 1.0 if ov_act else 0.0, dt_l * (2.1 if ov_act else 4.8))

func screen_to_sim_world(mouse_vp: Vector2, include_hero_elev_offset: bool = false) -> Vector2:
	if d3 == null or d3.cam3d == null or m == null or not d3.cam3d.is_inside_tree():
		return m.get_global_mouse_position() if m != null else Vector2.ZERO
	var cam3d: Camera3D = d3.cam3d
	var orig: Vector3 = cam3d.project_ray_origin(mouse_vp)
	var dir: Vector3 = cam3d.project_ray_normal(mouse_vp)

	var hit_xz := Vector2.ZERO
	var found: bool = false
	var best_t: float = 1e12

	if dir.y < -0.025:
		# Pass 1: Live Moving/Rideable Platform Decks FIRST (RAIL_SHUTTLE, SAW_TRACK, FORGE_HOIST with +0.18m margin)
		if m.get("obstacles") is Array and not m.obstacles.is_empty():
			for ob_v in m.obstacles:
				if not (ob_v is Dictionary):
					continue
				var pinfo: Dictionary = d3._get_moving_platform_deck_3d(ob_v as Dictionary)
				if pinfo.is_empty():
					continue
				var py: float = float(pinfo["y"])
				var t_p: float = (py - orig.y) / dir.y
				if t_p <= 0.0 or t_p >= best_t or t_p > 65.0:
					continue
				var hp_p: Vector3 = orig + dir * t_p
				var c_xz: Vector2 = pinfo["center_xz"]
				var hm: float = float(pinfo["half_m"])
				if absf(hp_p.x - c_xz.x) <= hm and absf(hp_p.z - c_xz.y) <= hm:
					best_t = t_p
					hit_xz = Vector2(hp_p.x, hp_p.z)
					found = true

		# Pass 2: Static Floors, Intact Wooden Bridges & Open Drawbridges top-down (z=4 -> z=0)
		for test_elev in [4, 3, 2, 1, 0]:
			var plane_y: float = Builder.elev_to_y(test_elev)
			var t: float = (plane_y - orig.y) / dir.y
			if t <= 0.0 or t >= best_t or t > 65.0:
				continue
			var hp: Vector3 = orig + dir * t
			var gx: int = int(floor(hp.x / TILE_3D))
			var gy: int = int(floor(hp.z / TILE_3D))
			if gx >= 0 and gy >= 0 and gx < m.map_w and gy < m.map_h:
				var gp := Vector2i(gx, gy)
				if m.walls.has(gp) or int(m.elevation.get(gp, 1)) != test_elev:
					continue
				var open_bridge: bool = bool(d3._is_tile_open_bridge_or_deck(gp))
				var dyn_chasm: bool = (m.obstacles_sys != null and m.obstacles_sys.is_tile_dynamic_chasm(gp))
				if open_bridge or (not m.chasms.has(gp) and not dyn_chasm):
					best_t = t
					hit_xz = Vector2(hp.x, hp.z)
					found = true
					break

	# Pass 3: Empty Pit / Chasm Fallback at Hero's LIVE elevation
	if not found and dir.y < -0.025:
		var fallback_y: float = float(d3._get_hero_live_y_3d())
		var tf: float = (fallback_y - orig.y) / dir.y
		if tf > 0.1 and tf <= 48.0:
			var hp_f: Vector3 = orig + dir * tf
			hit_xz = Vector2(hp_f.x, hp_f.z)
			found = true
	if not found:
		var hero_w2: Vector2 = m.player_ent.get("wpos", Vector2(200.0, 200.0))
		var hdir := Vector2(dir.x, dir.z)
		hdir = hdir.normalized() if hdir.length_squared() >= 1e-6 else Vector2(0.0, -1.0)
		hit_xz = hero_w2 * SCALE_2D_TO_3D + hdir * (8.5 * TILE_3D)

	var sim_pos := Vector2(hit_xz.x / SCALE_2D_TO_3D, hit_xz.y / SCALE_2D_TO_3D)
	if include_hero_elev_offset and not m.player_ent.is_empty():
		sim_pos.y += float(m.player_ent.get("visual_elev_y", 0.0))
	return sim_pos

func screen_to_editor_tile(mouse_vp: Vector2, lock_elev: int = -1) -> Vector2i:
	if d3 == null or d3.cam3d == null or m == null or not d3.cam3d.is_inside_tree():
		var w2: Vector2 = m.get_global_mouse_position() if m != null else Vector2.ZERO
		return Vector2i(int(floor(w2.x / TILE_SIZE)), int(floor(w2.y / TILE_SIZE)))
	var cam3d: Camera3D = d3.cam3d
	var orig: Vector3 = cam3d.project_ray_origin(mouse_vp)
	var dir: Vector3 = cam3d.project_ray_normal(mouse_vp)
	if absf(dir.y) < 0.001:
		return Vector2i(-1, -1)
	if lock_elev >= 0:
		var lock_y: float = Builder.elev_to_y(lock_elev)
		var tl: float = (lock_y - orig.y) / dir.y
		if tl <= 0.0:
			return Vector2i(-1, -1)
		var hp_l: Vector3 = orig + dir * tl
		return Vector2i(int(floor(hp_l.x / TILE_3D)), int(floor(hp_l.z / TILE_3D)))
	for test_elev in [4, 3, 2, 1, 0]:
		var plane_y: float = Builder.elev_to_y(test_elev)
		var t: float = (plane_y - orig.y) / dir.y
		if t <= 0.0:
			continue
		var hp: Vector3 = orig + dir * t
		var gx: int = int(floor(hp.x / TILE_3D))
		var gy: int = int(floor(hp.z / TILE_3D))
		if gx >= 0 and gy >= 0 and gx < m.map_w and gy < m.map_h:
			var gp := Vector2i(gx, gy)
			if test_elev >= 2 and not m.chasms.has(gp) and int(m.elevation.get(gp, 1)) == test_elev:
				return gp
			if test_elev == 1 and (m.walls.has(gp) or (not m.chasms.has(gp) and int(m.elevation.get(gp, 1)) == 1)):
				return gp
			if test_elev == 0 and (m.chasms.has(gp) or int(m.elevation.get(gp, 1)) <= 0):
				return gp
	var tf: float = (Builder.elev_to_y(1) - orig.y) / dir.y
	if tf <= 0.0:
		return Vector2i(-1, -1)
	var hp_f: Vector3 = orig + dir * tf
	return Vector2i(int(floor(hp_f.x / TILE_3D)), int(floor(hp_f.z / TILE_3D)))

func get_audio_listener_focus_2d_and_yaw() -> Dictionary:
	if d3 == null:
		return {"wpos": Vector2.ZERO, "yaw_deg": 0.0, "active": false}
	var cf: Vector3 = d3._cam_focus_3d
	return {
		"wpos": Vector2(cf.x, cf.z) / SCALE_2D_TO_3D,
		"yaw_deg": float(d3._cam_yaw_deg),
		"active": bool(d3.active) and is_instance_valid(d3.cam3d),
	}

func update_reticles_3d(_delta: float) -> void:
	if d3 == null:
		return
	var hide_ret_xf := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0.0, -999.0, 0.0))
	var sd_ret: Variant = m.get("slice_director") if m != null else null
	var title_ret_block: bool = (sd_ret != null and ((sd_ret.has_method("is_title_vista_active") and bool(sd_ret.call("is_title_vista_active"))) or (sd_ret.has_method("is_title_fly_in_active") and bool(sd_ret.call("is_title_fly_in_active")))))
	if m == null or m.realtime == null or m.intro_pan_active or title_ret_block or (m.modal_overlay != null and m.modal_overlay.visible) or (m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing):
		if d3._aim_ring_3d != null:
			d3._aim_ring_3d.visible = false
		if d3._aim_dot_3d != null:
			d3._aim_dot_3d.visible = false
		if d3._kick_beam_3d != null:
			d3._kick_beam_3d.visible = false
		if d3._kick_bounce_beam_3d != null:
			d3._kick_bounce_beam_3d.visible = false
		d3._kick_tip_visible = false
		if is_instance_valid(d3._aux_reticles_mmi) and d3._aux_reticles_mmi.multimesh != null:
			d3._aux_reticles_mmi.visible = false
			var mm_clr: MultiMesh = d3._aux_reticles_mmi.multimesh
			for ci_clr in range(5):
				mm_clr.set_instance_transform(ci_clr, hide_ret_xf)
		return

	var rt = m.realtime
	var aw: Vector2 = rt.aim_world
	var plat_hit: Dictionary = d3._sample_rideable_platform_3d(aw)
	var is_moving_plat: bool = bool(plat_hit.get("hit", false)) and bool(plat_hit.get("is_moving", false))
	var is_static_bridge: bool = bool(plat_hit.get("hit", false)) and not is_moving_plat
	var aim_gx: int = clampi(int(floor(aw.x / TILE_SIZE)), 0, maxi(0, m.map_w - 1))
	var aim_gy: int = clampi(int(floor(aw.y / TILE_SIZE)), 0, maxi(0, m.map_h - 1))
	var aim_gp := Vector2i(aim_gx, aim_gy)
	var aim_dyn_chasm: bool = (m.obstacles_sys != null and m.obstacles_sys.is_tile_dynamic_chasm(aim_gp))
	var is_over_pit: bool = (not is_moving_plat) and (not is_static_bridge) and (m.chasms.has(aim_gp) or aim_dyn_chasm)
	var ay: float = float(d3.sample_height_3d(aw)) + 0.04
	var ret_alpha: float = 0.76
	if is_moving_plat:
		ay = float(plat_hit["y"]) + 0.06
		ret_alpha = 0.90
	elif is_static_bridge:
		ay = float(plat_hit["y"]) + 0.04
		ret_alpha = 0.76
	elif is_over_pit:
		ay = float(d3._get_hero_live_y_3d()) + 0.06
		ret_alpha = 0.88
	var aim_3d := Vector3(aw.x * SCALE_2D_TO_3D, ay, aw.y * SCALE_2D_TO_3D)
	if d3._aim_ring_3d != null:
		d3._aim_ring_3d.visible = true
		d3._aim_ring_3d.position = aim_3d
		if d3._reticle_mat != null:
			var hover_hostile: bool = false
			for e_h in m.entities:
				if int(e_h.get("hp", 0)) > 0 and e_h.get("kind") == "MONSTER" and m.is_entity_in_fov(e_h):
					var ew: Vector2 = e_h.get("wpos", m._grid_to_world(e_h["pos"]))
					if ew.distance_squared_to(aw) < 1296.0:
						hover_hostile = true
						break
			d3._aim_ring_3d.scale = Vector3.ONE
			d3._reticle_mat.set_shader_parameter("reticle_alpha", ret_alpha)
			if rt.focus_active:
				d3._reticle_mat.set_shader_parameter("reticle_color", Vector3(0.36, 0.88, 1.0))
				d3._reticle_mat.set_shader_parameter("spin_speed", 2.2)
			elif hover_hostile:
				d3._reticle_mat.set_shader_parameter("reticle_color", Vector3(1.0, 0.34, 0.22))
				d3._reticle_mat.set_shader_parameter("spin_speed", 1.5)
			elif is_moving_plat:
				d3._reticle_mat.set_shader_parameter("reticle_color", Vector3(0.30, 0.98, 0.72))
				d3._reticle_mat.set_shader_parameter("spin_speed", 1.65)
			else:
				d3._reticle_mat.set_shader_parameter("reticle_color", Vector3(0.96, 0.74, 0.34))
				d3._reticle_mat.set_shader_parameter("spin_speed", 0.65)
	if d3._aim_dot_3d != null:
		d3._aim_dot_3d.visible = false

	var k_vis: bool = is_instance_valid(rt.kick_preview_line) and rt.kick_preview_line.visible and rt.kick_preview_line.points.size() >= 2
	var pv_info: Dictionary = rt.last_kick_preview if not rt.last_kick_preview.is_empty() else {}
	var raw_pts_3d: Array = pv_info.get("points", [])
	if raw_pts_3d.size() < 2 and k_vis:
		raw_pts_3d = [rt.kick_preview_line.points[0], rt.kick_preview_line.points[1]]
	var aux_mm: MultiMesh = d3._aux_reticles_mmi.multimesh if (is_instance_valid(d3._aux_reticles_mmi) and d3._aux_reticles_mmi.multimesh != null) else null
	var any_aux_vis: bool = false
	var flat_rot := Basis(Vector3.RIGHT, -PI * 0.5)
	if k_vis and raw_pts_3d.size() >= 2 and d3._kick_beam_3d != null and aux_mm != null:
		var p0_2d: Vector2 = raw_pts_3d[0]
		var p1_2d: Vector2 = raw_pts_3d[1]
		var kcol: Color = pv_info.get("col", rt.kick_preview_line.default_color)
		d3._kick_col = kcol
		var ky: float = float(d3._get_hero_live_y_3d()) + 0.11
		var a3 := Vector3(p0_2d.x * SCALE_2D_TO_3D, ky, p0_2d.y * SCALE_2D_TO_3D)
		var b3 := Vector3(p1_2d.x * SCALE_2D_TO_3D, ky, p1_2d.y * SCALE_2D_TO_3D)
		var seg: Vector3 = b3 - a3
		var seg_len: float = maxf(0.25, seg.length())
		if d3._kick_mat != null:
			d3._kick_mat.albedo_color = Color(kcol.r, kcol.g, kcol.b, 0.86)
		if d3._kick_ribbon_mat != null:
			d3._kick_ribbon_mat.set_shader_parameter("ribbon_color", Vector3(kcol.r, kcol.g, kcol.b))
			d3._kick_ribbon_mat.set_shader_parameter("ribbon_len", seg_len)
		if d3._kick_tip_mat != null:
			d3._kick_tip_mat.set_shader_parameter("reticle_color", Vector3(kcol.r, kcol.g, kcol.b))
		var k_pow: float = clampf(float(pv_info.get("power_frac", 0.35)), 0.0, 1.0)
		d3._kick_beam_3d.visible = true
		d3._kick_beam_3d.position = (a3 + b3) * 0.5
		d3._kick_beam_3d.scale = Vector3(lerpf(0.92, 1.42, k_pow), seg_len, 1.0)
		d3._kick_beam_3d.rotation = Vector3(-PI * 0.5, atan2(-seg.x, -seg.z), 0.0)

		var tip_2d: Vector2 = raw_pts_3d[raw_pts_3d.size() - 1]
		if raw_pts_3d.size() >= 3 and d3._kick_bounce_beam_3d != null:
			var p2_2d: Vector2 = raw_pts_3d[2]
			var c3 := Vector3(p2_2d.x * SCALE_2D_TO_3D, ky, p2_2d.y * SCALE_2D_TO_3D)
			var seg2: Vector3 = c3 - b3
			var seg2_len: float = seg2.length()
			if seg2_len > 0.20:
				var bcol := Color(0.26, 0.88, 1.0)
				if d3._kick_bounce_ribbon_mat != null:
					d3._kick_bounce_ribbon_mat.set_shader_parameter("ribbon_color", Vector3(bcol.r, bcol.g, bcol.b))
					d3._kick_bounce_ribbon_mat.set_shader_parameter("ribbon_len", seg2_len)
				d3._kick_bounce_beam_3d.visible = true
				d3._kick_bounce_beam_3d.position = (b3 + c3) * 0.5
				d3._kick_bounce_beam_3d.scale = Vector3(1.0, seg2_len, 1.0)
				d3._kick_bounce_beam_3d.rotation = Vector3(-PI * 0.5, atan2(-seg2.x, -seg2.z), 0.0)
			else:
				d3._kick_bounce_beam_3d.visible = false
		elif d3._kick_bounce_beam_3d != null:
			d3._kick_bounce_beam_3d.visible = false

		var tip_plat: Dictionary = d3._sample_rideable_platform_3d(tip_2d)
		var tip_gx: int = clampi(int(floor(tip_2d.x / TILE_SIZE)), 0, maxi(0, m.map_w - 1))
		var tip_gy: int = clampi(int(floor(tip_2d.y / TILE_SIZE)), 0, maxi(0, m.map_h - 1))
		var tip_gp := Vector2i(tip_gx, tip_gy)
		var tip_y: float = float(d3.sample_height_3d(tip_2d)) + 0.06
		if bool(tip_plat.get("hit", false)):
			tip_y = float(tip_plat["y"]) + 0.06
		elif m.chasms.has(tip_gp) or (m.obstacles_sys != null and m.obstacles_sys.is_tile_dynamic_chasm(tip_gp)):
			tip_y = ky - 0.05
		d3._kick_tip_visible = true
		d3._kick_tip_pos = Vector3(tip_2d.x * SCALE_2D_TO_3D, tip_y, tip_2d.y * SCALE_2D_TO_3D)
		aux_mm.set_instance_transform(3, Transform3D(flat_rot.scaled_local(Vector3(1.42, 1.42, 1.0)), d3._kick_tip_pos))
		aux_mm.set_instance_color(3, Color(kcol.r, kcol.g, kcol.b, 0.88))
		aux_mm.set_instance_custom_data(3, Color(2.4, 0.10, 0.0, 0.0))
		any_aux_vis = true

		var ch_hits: Array = pv_info.get("chain_hits", [])
		for ci_h in range(3):
			if ci_h < ch_hits.size():
				var ch_d: Dictionary = ch_hits[ci_h]
				var cw_h: Vector2 = ch_d["wpos"]
				var cc_h: Color = ch_d.get("col", Color("#fde047"))
				var cpos_h := Vector3(cw_h.x * SCALE_2D_TO_3D, float(d3.sample_height_3d(cw_h)) + 0.08, cw_h.y * SCALE_2D_TO_3D)
				aux_mm.set_instance_transform(ci_h, Transform3D(flat_rot.scaled_local(Vector3(1.56, 1.56, 1.0)), cpos_h))
				aux_mm.set_instance_color(ci_h, Color(cc_h.r, cc_h.g, cc_h.b, 0.90))
				aux_mm.set_instance_custom_data(ci_h, Color(3.0, 0.10, 0.0, 0.0))
			else:
				aux_mm.set_instance_transform(ci_h, hide_ret_xf)
	else:
		if d3._kick_beam_3d != null:
			d3._kick_beam_3d.visible = false
		if d3._kick_bounce_beam_3d != null:
			d3._kick_bounce_beam_3d.visible = false
		d3._kick_tip_visible = false
		if aux_mm != null:
			for ci_h2 in range(4):
				aux_mm.set_instance_transform(ci_h2, hide_ret_xf)

	if aux_mm != null:
		var pv_rmb: bool = (not rt.rmb_ability.is_empty()) and (rt.rmb_preview_timer > 0.0 or rt.focus_active)
		var has_armed: bool = (not rt.armed_ability.is_empty()) or pv_rmb
		if has_armed:
			var pv_ab3: Dictionary = rt.armed_ability if not rt.armed_ability.is_empty() else rt.rmb_ability
			var scol: Color = pv_ab3.get("color", Color("#38bdf8"))
			if d3._spell_ring_mat != null:
				d3._spell_ring_mat.set_shader_parameter("reticle_color", Vector3(scol.r, scol.g, scol.b))
			aux_mm.set_instance_transform(4, Transform3D(flat_rot.scaled_local(Vector3(3.65, 3.65, 1.0)), aim_3d + Vector3(0.0, 0.05, 0.0)))
			aux_mm.set_instance_color(4, Color(scol.r, scol.g, scol.b, 0.74))
			aux_mm.set_instance_custom_data(4, Color(-1.4, 0.10, 0.0, 0.0))
			any_aux_vis = true
		else:
			aux_mm.set_instance_transform(4, hide_ret_xf)
		d3._aux_reticles_mmi.visible = any_aux_vis

func dispose() -> void:
	if d3 != null:
		_duck_overlook_machinery(false)
		_set_ots_mouse_captured(false)
		if is_instance_valid(d3._cam_ots_reticle):
			d3._cam_ots_reticle.queue_free()
		d3._cam_ots_reticle = null
		if is_instance_valid(d3._fp_weapon_root):
			d3._fp_weapon_root.queue_free()
		d3._fp_weapon_root = null
		d3._fp_weapon_pivot = null
		d3._fp_weapon_shader_mat = null
		d3._fp_charge_mat = null
		d3._fp_gauntlet_mi = null
		if is_instance_valid(d3._fp_ceiling_root):
			d3._fp_ceiling_root.queue_free()
		d3._fp_ceiling_root = null
		d3._overlook_vista_root = null
		d3._overlook_rail_tiles.clear()
		d3._overlook_rail_set.clear()
		d3._cam_peek_active = false
		d3._crane_glide_active = false
		d3._crane_glide_done_for_floor = false
		d3._crane_glide_t = 0.0
		d3._aim_ring_3d = null
		d3._aim_dot_3d = null
		d3._kick_beam_3d = null
		d3._kick_bounce_beam_3d = null
		d3._kick_mat = null
		d3._spell_mat = null
		d3._aux_reticles_mmi = null
		d3._aux_reticles_mat = null
		d3._kick_tip_visible = false
	_title_vista_t = 0.0
	_title_vista_last_valid = false
	_fly_in_pose_captured = false
	_fp_ceiling_title_only = false
	d3 = null
	m = null

# ==============================================================================
# Internal Helpers
# ==============================================================================

func _is_flagship_foundry_map() -> bool:
	if m == null or d3 == null or int(d3._current_chapter()) < 5:
		return false
	if m.map_maker != null:
		var doc_v: Variant = m.map_maker.get("doc")
		if doc_v is Dictionary and str((doc_v as Dictionary).get("id", "")) == "crucible_foundry_grand_01":
			return true
	var did_v: Variant = m.get("diorama_id")
	if did_v != null and str(did_v) == "crucible_foundry_grand_01":
		return true
	return false

func _cancel_crane_glide(also_skip_intro: bool = false) -> void:
	if d3 == null or not bool(d3._crane_glide_active):
		return
	d3._crane_glide_active = false
	d3._crane_glide_done_for_floor = true
	if also_skip_intro and m != null and is_instance_valid(m) and bool(m.get("intro_pan_active")) and m.has_method("skip_floor_intro_pan"):
		m.call("skip_floor_intro_pan")

func _sync_ots_reticle(show_pip: bool) -> void:
	if d3 == null:
		return
	if not show_pip:
		if is_instance_valid(d3._cam_ots_reticle):
			d3._cam_ots_reticle.visible = false
		return
	if m == null or m.hud == null or not is_instance_valid(m.hud):
		return
	if not is_instance_valid(d3._cam_ots_reticle):
		var ctr := Control.new()
		ctr.name = "OtsAimReticle"
		ctr.set_anchors_preset(Control.PRESET_CENTER)
		ctr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bg := ColorRect.new()
		bg.color = Color(0.04, 0.04, 0.06, 0.72)
		bg.size = Vector2(6.0, 6.0)
		bg.position = Vector2(-3.0, -3.0)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ctr.add_child(bg)
		var dot := ColorRect.new()
		dot.name = "Dot"
		dot.color = Color(0.98, 0.92, 0.78, 0.92)
		dot.size = Vector2(4.0, 4.0)
		dot.position = Vector2(-2.0, -2.0)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ctr.add_child(dot)
		m.hud.add_child(ctr)
		d3._cam_ots_reticle = ctr
	d3._cam_ots_reticle.visible = true
	_update_ots_reticle_tint()

func _update_ots_reticle_tint() -> void:
	if d3 == null or not is_instance_valid(d3._cam_ots_reticle) or not d3._cam_ots_reticle.visible:
		return
	var dot: ColorRect = d3._cam_ots_reticle.get_node_or_null("Dot") as ColorRect
	if dot == null:
		return
	var on_tgt: bool = false
	if m != null and m.realtime != null:
		if m.realtime.has_method("is_crosshair_on_target"):
			on_tgt = bool(m.realtime.call("is_crosshair_on_target"))
		else:
			var aw_r: Vector2 = m.realtime.aim_world
			for e_r in m.entities:
				if int(e_r.get("hp", 0)) <= 0:
					continue
				var ek_r: String = str(e_r.get("kind", ""))
				if ek_r == "MONSTER":
					if not m.is_entity_in_fov(e_r):
						continue
				elif ek_r == "PROP":
					var pk_r: String = str(e_r.get("prop_kind", ""))
					if pk_r not in ["SHRINE", "BRAZIER", "OIL_CASK", "FORGE_ANVIL", "PRISM", "ARC_PYLON", "CROWN"]:
						continue
				else:
					continue
				var ew_r: Vector2 = e_r["wpos"] if e_r.has("wpos") else m._grid_to_world(e_r.get("pos", Vector2i.ZERO))
				if ew_r.distance_squared_to(aw_r) < 1296.0:
					on_tgt = true
					break
	var mag_active: bool = (bool(d3._cam_fp_active) and float(d3._cam_attunement_t) >= 0.65 and m != null and m.realtime != null and m.realtime.has_method("get_fp_magnet_target") and not (m.realtime.call("get_fp_magnet_target") as Dictionary).is_empty())
	var chasm_warn: float = get_fp_chasm_edge_warning()
	if mag_active or on_tgt:
		dot.color = Color(1.0, 0.90, 0.30, 0.98)
		dot.scale = Vector2(1.25, 1.25) if mag_active else Vector2.ONE
	elif chasm_warn > 0.35:
		dot.color = Color(0.98, 0.56, 0.32, 0.94)
		dot.scale = Vector2.ONE
	else:
		dot.color = Color(0.98, 0.92, 0.78, 0.92)
		dot.scale = Vector2.ONE

func get_view_attunement() -> float:
	if d3 == null:
		return 1.0
	return clampf(float(d3._cam_attunement_t), 0.0, 1.0)

func trigger_overlook_micro_tremor(amp: float = 0.04) -> void:
	if m != null and bool(m.get("reduced_motion_enabled")):
		return
	var c_amp: float = clampf(amp, 0.0, 0.14)
	if c_amp <= 0.0005:
		return
	_overlook_tremor_amp = maxf(_overlook_tremor_amp, c_amp)
	_overlook_tremor_t = 0.28

func get_overlook_micro_tremor_amp() -> float:
	return _overlook_tremor_amp if _overlook_tremor_t > 0.0 else 0.0

func get_fp_chasm_edge_warning() -> float:
	if m != null and m.realtime != null and m.realtime.has_method("get_fp_chasm_edge_warning"):
		return float(m.realtime.call("get_fp_chasm_edge_warning"))
	return 0.0

func _set_ots_mouse_captured(want: bool) -> void:
	if d3 == null:
		return
	if want == bool(d3._cam_ots_mouse_captured):
		return
	if want and DisplayServer.get_name() == "headless":
		return
	d3._cam_ots_mouse_captured = want
	if want:
		d3._cam_ots_capture_guard_t = 0.08
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if want else Input.MOUSE_MODE_VISIBLE
	_sync_ots_reticle(want)

func _build_fp_fallback_maul_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.055, 1.05, 0.055)
	st.append_from(bm, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.35, 0.0)))
	var hm := BoxMesh.new()
	hm.size = Vector3(0.36, 0.19, 0.18)
	st.append_from(hm, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.88, 0.0)))
	var mesh_out: ArrayMesh = st.commit()
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.55, 0.54, 0.58)
	fmat.metallic = 0.72
	fmat.roughness = 0.42
	mesh_out.surface_set_material(0, fmat)
	return mesh_out

func _tex_channel_vec4(ch: int) -> Vector4:
	match ch:
		BaseMaterial3D.TEXTURE_CHANNEL_RED:
			return Vector4(1.0, 0.0, 0.0, 0.0)
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN:
			return Vector4(0.0, 1.0, 0.0, 0.0)
		BaseMaterial3D.TEXTURE_CHANNEL_BLUE:
			return Vector4(0.0, 0.0, 1.0, 0.0)
		BaseMaterial3D.TEXTURE_CHANNEL_ALPHA:
			return Vector4(0.0, 0.0, 0.0, 1.0)
		_:
			return Vector4(0.3333, 0.3333, 0.3333, 0.0)

func _rebuild_fp_weapon_mesh(hero_id: String) -> void:
	if d3 == null or not is_instance_valid(d3._fp_weapon_pivot):
		return
	var pivot: Node3D = d3._fp_weapon_pivot
	for ch_w in pivot.get_children():
		pivot.remove_child(ch_w)
		ch_w.queue_free()
	d3._fp_weapon_shader_mat = null
	d3._fp_gauntlet_mi = null
	d3._fp_charge_mat = null
	d3._fp_charge_mat_base_albedo = Color.WHITE
	d3._fp_charge_mat_base_em_on = false
	d3._fp_charge_mat_base_em_col = Color.BLACK
	d3._fp_charge_mat_base_em_e = 0.0
	d3._fp_weapon_hero_id = hero_id

	var glb_path: String = "res://models/weapons/war_hammer.glb"
	var sc_w: float = 0.68
	var rot_deg_w := Vector3(-14.0, -34.0, 22.0)
	var grip_local_y: float = 0.37
	var g_basis_w: Basis = Basis.from_euler(Vector3(deg_to_rad(rot_deg_w.x), deg_to_rad(rot_deg_w.y), deg_to_rad(rot_deg_w.z)))
	var off_w: Vector3 = -(g_basis_w * Vector3(0.0, grip_local_y * sc_w, 0.0))
	match hero_id:
		"night_veil":
			glb_path = "res://models/weapons/dagger.glb"
			sc_w = 0.95
			off_w = Vector3(0.0, 0.02, 0.0)
			rot_deg_w = Vector3(-22.0, 18.0, 10.0)
		"cinder_pact":
			glb_path = "res://models/weapons/alchemist_bellows.glb"
			sc_w = 0.60
			off_w = Vector3(0.0, -0.04, 0.0)
			rot_deg_w = Vector3(-18.0, -14.0, 6.0)
		"rime_court":
			glb_path = "res://models/weapons/spire_staff.glb"
			sc_w = 0.48
			off_w = Vector3(0.0, -0.10, 0.0)
			rot_deg_w = Vector3(-16.0, 8.0, 6.0)

	var w_mesh: Mesh = d3._extract_glb_mesh(glb_path) if ResourceLoader.exists(glb_path) else null
	if w_mesh == null:
		w_mesh = _build_fp_fallback_maul_mesh()
		sc_w = 0.50
		rot_deg_w = Vector3(-14.0, -34.0, 22.0)
		var fb_basis: Basis = Basis.from_euler(Vector3(deg_to_rad(rot_deg_w.x), deg_to_rad(rot_deg_w.y), deg_to_rad(rot_deg_w.z)))
		off_w = -(fb_basis * Vector3(0.0, grip_local_y * sc_w, 0.0))

	var mi_w := MeshInstance3D.new()
	mi_w.name = "FPWeaponMesh"
	mi_w.mesh = w_mesh
	mi_w.position = off_w
	mi_w.rotation_degrees = rot_deg_w
	mi_w.scale = Vector3.ONE * sc_w
	mi_w.lod_bias = 4.0
	mi_w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi_w.layers = 2
	var sc_cnt: int = w_mesh.get_surface_count()
	if sc_cnt > 0:
		var tip_si: int = sc_cnt - 1
		var src_mat: Material = mi_w.get_active_material(tip_si)
		if hero_id == "crag_forge" and ResourceLoader.exists("res://shaders/diorama_3d_fp_weapon.gdshader") and src_mat is StandardMaterial3D:
			var sm_src := src_mat as StandardMaterial3D
			var sh_wpn := load("res://shaders/diorama_3d_fp_weapon.gdshader") as Shader
			if sh_wpn != null:
				var w_smat := ShaderMaterial.new()
				w_smat.shader = sh_wpn
				w_smat.set_shader_parameter("albedo_color", sm_src.albedo_color)
				w_smat.set_shader_parameter("roughness_val", sm_src.roughness)
				w_smat.set_shader_parameter("metallic_val", sm_src.metallic)
				w_smat.set_shader_parameter("normal_scale", sm_src.normal_scale if sm_src.normal_enabled else 1.0)
				if sm_src.albedo_texture != null:
					w_smat.set_shader_parameter("albedo_tex", sm_src.albedo_texture)
					w_smat.set_shader_parameter("has_albedo_tex", true)
				if sm_src.normal_texture != null:
					w_smat.set_shader_parameter("normal_tex", sm_src.normal_texture)
					w_smat.set_shader_parameter("has_normal_tex", true)
				if sm_src.roughness_texture != null:
					w_smat.set_shader_parameter("rough_tex", sm_src.roughness_texture)
					w_smat.set_shader_parameter("has_rough_tex", true)
					w_smat.set_shader_parameter("rough_channel", _tex_channel_vec4(sm_src.roughness_texture_channel))
				if sm_src.metallic_texture != null:
					w_smat.set_shader_parameter("metal_tex", sm_src.metallic_texture)
					w_smat.set_shader_parameter("has_metal_tex", true)
					w_smat.set_shader_parameter("metal_channel", _tex_channel_vec4(sm_src.metallic_texture_channel))
				if sm_src.ao_enabled and sm_src.ao_texture != null:
					w_smat.set_shader_parameter("ao_tex", sm_src.ao_texture)
					w_smat.set_shader_parameter("has_ao_tex", true)
					w_smat.set_shader_parameter("ao_channel", _tex_channel_vec4(sm_src.ao_texture_channel))
				w_smat.set_shader_parameter("head_y_min", 0.84)
				w_smat.set_shader_parameter("head_y_max", 0.96)
				w_smat.set_shader_parameter("charge_01", 0.0)
				w_smat.set_shader_parameter("sweet_spot", 0.0)
				w_smat.set_shader_parameter("heat_pulse", 0.0)
				mi_w.set_surface_override_material(tip_si, w_smat)
				d3._fp_weapon_shader_mat = w_smat
		if d3._fp_weapon_shader_mat == null and src_mat is StandardMaterial3D:
			var dup_m: StandardMaterial3D = (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			d3._fp_charge_mat = dup_m
			d3._fp_charge_mat_base_albedo = dup_m.albedo_color
			d3._fp_charge_mat_base_em_on = dup_m.emission_enabled
			d3._fp_charge_mat_base_em_col = dup_m.emission
			d3._fp_charge_mat_base_em_e = dup_m.emission_energy_multiplier
			mi_w.set_surface_override_material(tip_si, dup_m)
	pivot.add_child(mi_w)
	# Mount sculpted dark-iron/leather armored gauntlet gripping Torvald's hammer shaft (lazy, +0 Iso/OTS MIs)
	if hero_id == "crag_forge" and ResourceLoader.exists("res://models/weapons/fp_gauntlet_arm.glb"):
		var g_mesh: Mesh = d3._extract_glb_mesh("res://models/weapons/fp_gauntlet_arm.glb")
		if g_mesh != null:
			var g_mi := MeshInstance3D.new()
			g_mi.name = "FPGauntletArmMesh"
			g_mi.mesh = g_mesh
			g_mi.position = Vector3.ZERO
			g_mi.rotation_degrees = rot_deg_w
			g_mi.scale = Vector3.ONE
			g_mi.lod_bias = 4.0
			g_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g_mi.layers = 2
			var g_sc: int = g_mesh.get_surface_count()
			for si in range(g_sc):
				var g_src_mat: Material = g_mi.get_active_material(si)
				if g_src_mat is StandardMaterial3D:
					var dup_g: StandardMaterial3D = (g_src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					if dup_g.ao_enabled and dup_g.ao_texture != null:
						dup_g.ao_light_affect = 0.78
					g_mi.set_surface_override_material(si, dup_g)
			pivot.add_child(g_mi)
			d3._fp_gauntlet_mi = g_mi
	d3._disable_shadows_recursive(d3._fp_weapon_root)
	d3._set_visual_layers_recursive(d3._fp_weapon_root, 2)

func _step_fp_weapon_viewmodel(delta: float) -> void:
	if d3 == null:
		return
	if not bool(d3._cam_fp_hide_hero) or d3.cam3d == null or not is_instance_valid(d3.cam3d):
		if is_instance_valid(d3._fp_weapon_root):
			d3._fp_weapon_root.visible = false
		return
	if not is_instance_valid(d3._fp_weapon_root):
		var fp_root := Node3D.new()
		fp_root.name = "FirstPersonWeaponRoot"
		fp_root.scale = Vector3.ONE * 0.42
		d3.cam3d.add_child(fp_root)
		d3._fp_weapon_root = fp_root
		var fp_piv := Node3D.new()
		fp_piv.name = "WeaponPivot"
		fp_piv.position = Vector3(0.46, -0.35, -0.60)
		fp_root.add_child(fp_piv)
		d3._fp_weapon_pivot = fp_piv
	d3._fp_weapon_root.visible = true

	var fp_state: Dictionary = {}
	if m != null and m.realtime != null and m.realtime.has_method("get_fp_weapon_state"):
		var st_v: Variant = m.realtime.call("get_fp_weapon_state")
		if st_v is Dictionary:
			fp_state = st_v as Dictionary
	var hero_id: String = str(fp_state.get("hero_id", ""))
	if hero_id == "" and m != null and not m.player_ent.is_empty():
		hero_id = str(m.player_ent.get("hero_id", ""))
	if hero_id == "" and m != null:
		var hd_fp: Variant = m.get("hero_data")
		if hd_fp is Dictionary:
			hero_id = str((hd_fp as Dictionary).get("id", ""))
	if hero_id == "" and m != null:
		var sh_fp: Variant = m.get("selected_hero")
		if sh_fp is Dictionary:
			hero_id = str((sh_fp as Dictionary).get("id", ""))
	if hero_id == "":
		hero_id = "crag_forge"
	if hero_id != str(d3._fp_weapon_hero_id):
		_rebuild_fp_weapon_mesh(hero_id)

	var swing_t: float = float(fp_state.get("swing_t", 0.0))
	var swing_dur: float = maxf(0.08, float(fp_state.get("swing_dur", 0.24)))
	var swing_dir: float = float(fp_state.get("swing_dir", 1.0))
	var swing_heavy: bool = bool(fp_state.get("swing_heavy", false))
	var charge_01: float = clampf(float(fp_state.get("charge_01", 0.0)), 0.0, 1.0)
	var sweet_spot: bool = bool(fp_state.get("sweet_spot", false))
	var guard_active: bool = bool(fp_state.get("guard_active", false))
	var parry_flash_t: float = float(fp_state.get("parry_flash_t", 0.0))
	var move_01: float = clampf(float(fp_state.get("move_01", 0.0)), 0.0, 1.0)
	d3._fp_swing_vis_t = swing_t
	d3._fp_parry_vis_t = parry_flash_t

	var rm_fp: bool = (m != null and bool(m.get("reduced_motion_enabled")))
	var bob_ph: float = float(d3._fp_bob_phase)
	var sway_x: float = (cos(bob_ph * 0.5) * 0.018 * move_01) if not rm_fp else 0.0
	var sway_y: float = (sin(bob_ph) * 0.016 * move_01) if not rm_fp else 0.0
	if rm_fp:
		d3._fp_sway_target = Vector2.ZERO
		d3._fp_sway_pos = Vector2.ZERO
	else:
		d3._fp_sway_target = (d3._fp_sway_target as Vector2).lerp(Vector2.ZERO, minf(1.0, delta * 9.0))
		d3._fp_sway_pos = (d3._fp_sway_pos as Vector2).lerp(d3._fp_sway_target as Vector2, minf(1.0, delta * 14.0))
	var rec_kick: float = 0.0
	if float(d3._fp_recoil_t) > 0.0:
		d3._fp_recoil_t = maxf(0.0, float(d3._fp_recoil_t) - delta)
		if not rm_fp:
			rec_kick = sin(clampf(float(d3._fp_recoil_t) / 0.16, 0.0, 1.0) * PI) * float(d3._fp_recoil_amt) * 0.09
		if float(d3._fp_recoil_t) <= 0.0:
			d3._fp_recoil_amt = 0.0
	var sway_pos: Vector2 = d3._fp_sway_pos
	var target_pos := Vector3(0.46 + sway_x + sway_pos.x, -0.35 + sway_y + sway_pos.y - rec_kick * 0.45, -0.60 - rec_kick * 0.30)
	var target_rot := Vector3(sway_pos.y * 1.4 - rec_kick * 0.9, sway_pos.x * 1.6, 0.0)
	var lerp_spd: float = 14.0
	var cur_time: float = float(d3._time)

	if swing_t > 0.001:
		var u_sw: float = clampf(1.0 - swing_t / swing_dur, 0.0, 1.0)
		lerp_spd = 26.0
		if not swing_heavy:
			var arc_u: float = sin(minf(1.0, u_sw * 1.15) * PI * 0.5)
			var pos_from: Vector3
			var pos_to: Vector3
			var rot_from: Vector3
			var rot_to: Vector3
			if swing_dir >= 0.0:
				pos_from = Vector3(0.62, -0.36, -0.62)
				pos_to = Vector3(-0.22, -0.42, -0.74)
				rot_from = Vector3(deg_to_rad(6.0), deg_to_rad(-26.0), deg_to_rad(-18.0))
				rot_to = Vector3(deg_to_rad(-22.0), deg_to_rad(46.0), deg_to_rad(56.0))
			else:
				pos_from = Vector3(-0.22, -0.42, -0.74)
				pos_to = Vector3(0.62, -0.36, -0.62)
				rot_from = Vector3(deg_to_rad(-22.0), deg_to_rad(46.0), deg_to_rad(56.0))
				rot_to = Vector3(deg_to_rad(6.0), deg_to_rad(-26.0), deg_to_rad(-18.0))
			target_pos = pos_from.lerp(pos_to, arc_u) + Vector3(0.0, 0.04 * sin(u_sw * PI), -0.06 * sin(u_sw * PI))
			target_rot = rot_from.lerp(rot_to, arc_u)
		else:
			if u_sw < 0.45:
				var slam_u: float = clampf(u_sw / 0.45, 0.0, 1.0)
				var slam_w: float = slam_u * slam_u
				target_pos = Vector3(0.54, -0.24, -0.58).lerp(Vector3(0.24, -0.50, -0.78), slam_w)
				target_rot = Vector3(deg_to_rad(18.0), deg_to_rad(-14.0), deg_to_rad(-14.0)).lerp(Vector3(deg_to_rad(-46.0), deg_to_rad(12.0), deg_to_rad(16.0)), slam_w)
			else:
				var rec_u: float = clampf((u_sw - 0.45) / 0.55, 0.0, 1.0)
				target_pos = Vector3(0.24, -0.50, -0.78).lerp(Vector3(0.46, -0.35, -0.60), rec_u)
				target_rot = Vector3(deg_to_rad(-46.0), deg_to_rad(12.0), deg_to_rad(16.0)).lerp(Vector3.ZERO, rec_u)
	elif charge_01 > 0.01:
		var jit: float = (sin(cur_time * 42.0) * 0.004) if (sweet_spot and not rm_fp) else 0.0
		target_pos = Vector3(0.46, -0.35, -0.60).lerp(Vector3(0.54 + jit, -0.24 + jit, -0.58), charge_01)
		target_rot = Vector3(deg_to_rad(18.0) * charge_01, deg_to_rad(-14.0) * charge_01, deg_to_rad(-14.0) * charge_01)
	elif guard_active or parry_flash_t > 0.001:
		var pf_u: float = clampf(parry_flash_t / 0.28, 0.0, 1.0)
		lerp_spd = 26.0 if parry_flash_t > 0.001 else 16.0
		target_pos = Vector3(0.32 - 0.04 * pf_u, -0.38 + 0.05 * pf_u, -0.66 - 0.10 * pf_u)
		target_rot = Vector3(deg_to_rad(-8.0 - 12.0 * pf_u), deg_to_rad(16.0), deg_to_rad(46.0 - 12.0 * pf_u))

	if is_instance_valid(d3._fp_weapon_pivot):
		var blend_w: float = minf(1.0, delta * lerp_spd)
		d3._fp_weapon_pivot.position = d3._fp_weapon_pivot.position.lerp(target_pos, blend_w)
		d3._fp_weapon_pivot.rotation = d3._fp_weapon_pivot.rotation.lerp(target_rot, blend_w)

	var w_smat: ShaderMaterial = d3._fp_weapon_shader_mat as ShaderMaterial
	var c_mat: StandardMaterial3D = d3._fp_charge_mat as StandardMaterial3D
	if w_smat != null and is_instance_valid(w_smat):
		var chap_wpn: int = int(d3._current_chapter())
		var bounce_c := Color(0.18, 0.22, 0.28)
		var hot_w: float = 0.0
		var moon_exp: float = 0.0
		if chap_wpn >= 5 and is_instance_valid(d3.cam3d):
			var cp_w: Vector3 = d3.cam3d.global_position
			var near_hot_d2: float = 9999.0
			for bf_pw in d3._foundry_furnace_positions:
				var hd2: float = cp_w.distance_squared_to(bf_pw)
				if hd2 < near_hot_d2:
					near_hot_d2 = hd2
			hot_w = clampf(1.0 - sqrt(near_hot_d2) / 14.0, 0.0, 1.0)
			bounce_c = Color(0.18, 0.20, 0.24).lerp(Color(0.42, 0.18, 0.07), maxf(0.32, hot_w))
			var dome_v: Variant = d3._mats.get("_fmat_fp_caldera_dome")
			if dome_v is ShaderMaterial:
				var oculus_v: Variant = (dome_v as ShaderMaterial).get_shader_parameter("sky_oculus_strength")
				if oculus_v != null and float(oculus_v) > 0.5:
					moon_exp = clampf((24.0 - cp_w.z) / 14.0, 0.0, 1.0) * (1.0 - hot_w * 0.55)
		w_smat.set_shader_parameter("charge_01", charge_01)
		w_smat.set_shader_parameter("sweet_spot", 1.0 if sweet_spot else 0.0)
		w_smat.set_shader_parameter("heat_pulse", 0.5 + 0.5 * sin(cur_time * 18.0))
		w_smat.set_shader_parameter("env_bounce_col", bounce_c)
		w_smat.set_shader_parameter("bellows_pulse", d3._bellows_pulse if chap_wpn >= 5 else 0.0)
		w_smat.set_shader_parameter("moonlight_expose", moon_exp)
	elif c_mat != null and is_instance_valid(c_mat):
		var base_alb: Color = d3._fp_charge_mat_base_albedo
		if sweet_spot:
			c_mat.albedo_color = base_alb.lerp(Color(1.0, 0.86, 0.62), 0.14)
			c_mat.emission_enabled = true
			c_mat.emission = Color(0.82, 0.38, 0.06)
			c_mat.emission_energy_multiplier = 0.16 + 0.06 * sin(cur_time * 18.0)
		elif charge_01 > 0.02:
			c_mat.albedo_color = base_alb.lerp(Color(1.0, 0.88, 0.68), 0.06 * charge_01)
			c_mat.emission_enabled = true
			c_mat.emission = Color(0.75, 0.32, 0.05)
			c_mat.emission_energy_multiplier = minf(0.10, charge_01 * 0.10)
		else:
			c_mat.albedo_color = base_alb
			c_mat.emission_enabled = bool(d3._fp_charge_mat_base_em_on)
			c_mat.emission = d3._fp_charge_mat_base_em_col
			c_mat.emission_energy_multiplier = float(d3._fp_charge_mat_base_em_e)

func _duck_overlook_machinery(duck_on: bool) -> void:
	if d3 == null or duck_on == bool(d3._overlook_audio_ducked):
		return
	var mach_idx: int = AudioServer.get_bus_index("Machinery")
	if duck_on:
		if mach_idx >= 0:
			d3._overlook_saved_mach_db = AudioServer.get_bus_volume_db(mach_idx)
			AudioServer.set_bus_volume_db(mach_idx, float(d3._overlook_saved_mach_db) - 3.5)
		d3._overlook_audio_ducked = true
	else:
		if mach_idx >= 0:
			var cur_db: float = AudioServer.get_bus_volume_db(mach_idx)
			if absf(cur_db - (float(d3._overlook_saved_mach_db) - 3.5)) <= 0.35:
				AudioServer.set_bus_volume_db(mach_idx, float(d3._overlook_saved_mach_db))
		d3._overlook_audio_ducked = false

func _is_player_on_overlook_rail(hp: Vector2i) -> bool:
	if d3 == null or not bool(d3._c4_is_foundry) or (d3._overlook_rail_set as Dictionary).is_empty() or m == null:
		return false
	if hp.x < 0 or hp.y < 0 or m.chasms.has(hp):
		return false
	var rail_set: Dictionary = d3._overlook_rail_set
	if rail_set.has(hp):
		return true
	var borders_chasm: bool = false
	for off_c in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var nc: Vector2i = hp + off_c
		if nc.x >= 0 and nc.y >= 0 and nc.x < m.map_w and nc.y < m.map_h and m.chasms.has(nc):
			borders_chasm = true
			break
	if not borders_chasm:
		return false
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			if rail_set.has(Vector2i(hp.x + dx, hp.y + dy)):
				return true
	return false

func _is_player_in_combat_for_overlook() -> bool:
	if m == null or not is_instance_valid(m):
		return false
	if m.sfx != null and bool(m.sfx.get("_was_in_combat")):
		return true
	if m.realtime != null:
		var rt_ic: Variant = m.realtime.get("in_combat")
		if rt_ic is bool and bool(rt_ic):
			return true
	var pw: Vector2 = m.player_ent.get("wpos", Vector2.ZERO)
	const ALERT_R2: float = (7.5 * TILE_SIZE) * (7.5 * TILE_SIZE)
	var has_eng_fn: bool = m.has_method("is_monster_player_engaged")
	for e_ov in m.entities:
		if not (e_ov is Dictionary):
			continue
		var ed := e_ov as Dictionary
		if str(ed.get("kind", "")) != "MONSTER" or int(ed.get("hp", 0)) <= 0:
			continue
		var is_eng: bool = has_eng_fn and bool(m.call("is_monster_player_engaged", ed))
		if str(ed.get("alert", "")) == "HOSTILE" or is_eng:
			var ew: Vector2 = ed["wpos"] if ed.has("wpos") else m._grid_to_world(ed.get("pos", Vector2i.ZERO))
			if is_eng or ew.distance_squared_to(pw) <= ALERT_R2:
				return true
	return false
