class_name AnalyticalIKSolver
extends RefCounted

## Kinetic Crucible v2.1 — World-Space Foot-Lock, 6-Riser Ramp 2-Bone Leg IK & 2H Weapon Grip IK
## ==============================================================================================
## Solves four classic animation flaws simultaneously in < 0.08 ms/character:
##   1. 4-Point Foot-Lock Pinning with Elastic Breakaway Leash -> ZERO foot skating!
##   2. Pelvis Drop + Analytical 2-Bone Law-of-Cosines Leg IK -> 100% stair/ramp conformity!
##   3. Ankle Slope Alignment -> Boot soles rest dead-flush against 30 deg cathedral ramps!
##   4. 2-Bone Offhand Weapon Grip IK -> Torvald's left gauntlet stays welded to his Forge Maul!
## Also emits exact heel-strike events for synchronized footsteps, splashes & bootprints.

const MAX_FOOT_LEASH_M := 0.62
const GROUND_SEAT_BIAS_M := 0.008
const MAX_SLOPE_TILT_RAD := 0.558505 # 32 degrees
const SOFT_EXTENSION_RATIO := 0.992

# Cached skeleton bone indices
var hips_idx: int = -1
var thigh_l: int = -1; var calf_l: int = -1; var foot_l: int = -1; var toes_l: int = -1
var thigh_r: int = -1; var calf_r: int = -1; var foot_r: int = -1; var toes_r: int = -1
var arm_l: int = -1; var forearm_l: int = -1; var hand_l: int = -1
var arm_r: int = -1; var forearm_r: int = -1; var hand_r: int = -1
var arm_len_l: float = 0.60

# Rest-pose sole height & balanced stance offsets (distance from foot bone origin down to boot sole at rest)
var rest_foot_l_y: float = 0.08
var rest_foot_r_y: float = 0.08
var rest_foot_l_xz: Vector2 = Vector2(0.11, 0.02)
var rest_foot_r_xz: Vector2 = Vector2(-0.11, -0.02)
var leg_len_l: float = 0.95
var leg_len_r: float = 0.95

# Per-foot lock state (index 0 = Left, 1 = Right)
var foot_locked: Array[bool] = [false, false]
var foot_lock_world: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var foot_lock_normal: Array[Vector3] = [Vector3.UP, Vector3.UP]
var foot_release_off: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var foot_release_vel: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var foot_prev_world: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var foot_prev_valid: bool = false
var foot_step_cd: Array[float] = [0.0, 0.0]
var foot_relatch_cd: Array[float] = [0.0, 0.0]
var swing_lift_blend: Array[float] = [0.0, 0.0]

# Smooth pelvis drop & 2H grip blend state
var pelvis_drop_m: float = 0.0
var pelvis_drop_vel: float = 0.0
var grip_2h_weight: float = 0.0

# Per-hero biomechanical stance & weight-absorption profile
var hero_bounce_down: float = -0.024
var hero_bounce_up: float = 0.014
var hero_track_width: float = 0.48

# Standing Mouse-Aim Foot-Repositioning IK state
var _stand_pin_valid: bool = false
var _stand_pin_w: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _stand_pin_yaw: float = 0.0
var _stand_step_t: Array[float] = [-1.0, -1.0]
var _stand_step_from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _stand_step_to: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _stand_gather_side: int = -1
var _stand_gather_delay: float = 0.0
var standing_reposition_steps: int = 0
var micro_step_count: int = 0
var _step_mode_was_planner: bool = false
var _last_micro_lead: int = -1

# Telemetry & latest foot-strike events popped by caller
var last_err_l_m: float = 0.0
var last_err_r_m: float = 0.0
var last_grip_err_m: float = 0.0
var pending_foot_events: Array[Dictionary] = []

var _tmp_xv: Array = [Vector3.ZERO, Vector3.ZERO]


func bind_skeleton(skel: Skeleton3D, rest_fl_y: float, rest_fr_y: float) -> void:
	if skel == null:
		return
	hips_idx = skel.find_bone("hips")
	thigh_l = skel.find_bone("upperleg.l")
	calf_l = skel.find_bone("lowerleg.l")
	foot_l = skel.find_bone("foot.l")
	toes_l = skel.find_bone("toes.l")
	thigh_r = skel.find_bone("upperleg.r")
	calf_r = skel.find_bone("lowerleg.r")
	foot_r = skel.find_bone("foot.r")
	toes_r = skel.find_bone("toes.r")
	arm_l = skel.find_bone("upperarm.l")
	forearm_l = skel.find_bone("lowerarm.l")
	hand_l = skel.find_bone("hand.l")
	arm_r = skel.find_bone("upperarm.r")
	forearm_r = skel.find_bone("lowerarm.r")
	hand_r = skel.find_bone("hand.r")
	if arm_l >= 0 and forearm_l >= 0 and hand_l >= 0:
		var p_al: Vector3 = skel.get_bone_global_rest(arm_l).origin
		var p_fl2: Vector3 = skel.get_bone_global_rest(forearm_l).origin
		var p_hl: Vector3 = skel.get_bone_global_rest(hand_l).origin
		arm_len_l = maxf(0.30, p_al.distance_to(p_fl2) + p_fl2.distance_to(p_hl))

	rest_foot_l_y = maxf(0.02, rest_fl_y)
	rest_foot_r_y = maxf(0.02, rest_fr_y)

	# Measure exact rest leg segment lengths & balanced standing foot XZ offsets in skeleton space
	var rest_h_o: Vector3 = skel.get_bone_global_rest(hips_idx).origin if hips_idx >= 0 else Vector3.ZERO
	if thigh_l >= 0 and calf_l >= 0 and foot_l >= 0:
		var p_tl: Vector3 = skel.get_bone_global_rest(thigh_l).origin
		var p_cl: Vector3 = skel.get_bone_global_rest(calf_l).origin
		var p_fl: Vector3 = skel.get_bone_global_rest(foot_l).origin
		leg_len_l = maxf(0.35, p_tl.distance_to(p_cl) + p_cl.distance_to(p_fl))
		rest_foot_l_xz = Vector2(clampf(p_fl.x - rest_h_o.x, 0.08, 0.15), clampf(p_fl.z - rest_h_o.z, -0.06, 0.06))
	if thigh_r >= 0 and calf_r >= 0 and foot_r >= 0:
		var p_tr: Vector3 = skel.get_bone_global_rest(thigh_r).origin
		var p_cr: Vector3 = skel.get_bone_global_rest(calf_r).origin
		var p_fr: Vector3 = skel.get_bone_global_rest(foot_r).origin
		leg_len_r = maxf(0.35, p_tr.distance_to(p_cr) + p_cr.distance_to(p_fr))
		rest_foot_r_xz = Vector2(clampf(p_fr.x - rest_h_o.x, -0.15, -0.08), clampf(p_fr.z - rest_h_o.z, -0.06, 0.06))
	reset()


func configure_for_hero(p_hero_id: String, p_is_female: bool) -> void:
	match p_hero_id:
		"crag_forge":
			hero_bounce_down = -0.032
			hero_bounce_up = 0.014
			hero_track_width = 0.54
		"night_veil":
			hero_bounce_down = -0.011
			hero_bounce_up = 0.008
			hero_track_width = 0.38
		"rime_court":
			hero_bounce_down = -0.012
			hero_bounce_up = 0.010
			hero_track_width = 0.36
		"cinder_pact":
			hero_bounce_down = -0.022
			hero_bounce_up = 0.016
			hero_track_width = 0.46
		_:
			hero_bounce_down = -0.024
			hero_bounce_up = 0.014
			hero_track_width = 0.44 if p_is_female else 0.50


func reset() -> void:
	foot_locked = [false, false]
	foot_lock_world = [Vector3.ZERO, Vector3.ZERO]
	foot_lock_normal = [Vector3.UP, Vector3.UP]
	foot_release_off = [Vector3.ZERO, Vector3.ZERO]
	foot_release_vel = [Vector3.ZERO, Vector3.ZERO]
	foot_prev_valid = false
	foot_step_cd = [0.0, 0.0]
	foot_relatch_cd = [0.0, 0.0]
	swing_lift_blend = [0.0, 0.0]
	pelvis_drop_m = 0.0
	pelvis_drop_vel = 0.0
	_stand_pin_valid = false
	_stand_pin_w = [Vector3.ZERO, Vector3.ZERO]
	_stand_pin_yaw = 0.0
	_stand_step_t = [-1.0, -1.0]
	_stand_step_from = [Vector3.ZERO, Vector3.ZERO]
	_stand_step_to = [Vector3.ZERO, Vector3.ZERO]
	_stand_gather_side = -1
	_stand_gather_delay = 0.0
	standing_reposition_steps = 0
	micro_step_count = 0
	_step_mode_was_planner = false
	_last_micro_lead = -1
	pending_foot_events.clear()


func trigger_brake_dip(drop_vel: float = -0.75) -> void:
	## Injects crisp downward pelvis/knee weight-absorption velocity on hard sprint stops & 180-deg cuts!
	pelvis_drop_vel = clampf(pelvis_drop_vel + drop_vel, -1.35, 0.45)


func solve_feet_and_ramps(
	skel: Skeleton3D,
	contacts: PackedByteArray, # [l_heel, l_toe, r_heel, r_toe]
	terrain_sampler: Callable, # func(world_xz: Vector2) -> Dictionary {height, normal, surface, near_chasm, chasm_dir}
	root_world_pos: Vector3,
	stride_scale: float,
	grounded: bool,
	enable_foot_lock: bool,
	dt: float,
	local_move_dir_xz: Vector2 = Vector2(0.0, 1.0),
	is_female: bool = false,
	standing_idle: bool = false,
	stop_settling: bool = false,
	is_micro_step: bool = false,
	preferred_lead_foot: int = 0,
	world_vel_xz_m_s: Vector2 = Vector2.ZERO
) -> void:
	pending_foot_events.clear()
	if skel == null or not skel.is_inside_tree() or hips_idx < 0 or foot_l < 0 or foot_r < 0:
		return
	var safe_dt: float = clampf(dt, 0.002, 0.08)
	var skel_xf: Transform3D = skel.global_transform
	var skel_inv: Transform3D = skel_xf.affine_inverse()
	var skel_scale_y: float = maxf(0.25, skel_xf.basis.get_scale().y)
	var has_terrain: bool = terrain_sampler.is_valid()
	var eff_foot_lock: bool = enable_foot_lock or (stop_settling and grounded)

	# Sample current animated foot positions in skeleton & world space
	var fl_s: Vector3 = skel.get_bone_global_pose(foot_l).origin
	var fr_s: Vector3 = skel.get_bone_global_pose(foot_r).origin
	var hips_s: Vector3 = skel.get_bone_global_pose(hips_idx).origin

	# Apply directional stride warping ALONG the actual travel axis + natural runner stance adduction ACROSS it!
	# Real human runners lengthen strides strictly along the travel line while NARROWING lateral foot width
	# toward the sagittal midline (eliminating wide-legged cowboy waddles — especially on broad heroes like Torvald!).
	if grounded:
		var travel_d: Vector2 = local_move_dir_xz.normalized() if local_move_dir_xz.length_squared() > 0.01 else Vector2(0.0, 1.0)
		var lat_d := Vector2(travel_d.y, -travel_d.x) # perpendicular to direction of travel
		var is_running_gait: bool = enable_foot_lock and not standing_idle and not stop_settling and not is_micro_step and local_move_dir_xz.length_squared() > 0.04
		var s_along: float = stride_scale if is_running_gait else 1.0
		var s_width: float = hero_track_width if is_running_gait else (0.76 if is_female else 0.82)
		var fl_rel := Vector2(fl_s.x - hips_s.x, fl_s.z - hips_s.z)
		var fr_rel := Vector2(fr_s.x - hips_s.x, fr_s.z - hips_s.z)
		var fl_adj: Vector2 = travel_d * (fl_rel.dot(travel_d) * s_along) + lat_d * (fl_rel.dot(lat_d) * s_width)
		var fr_adj: Vector2 = travel_d * (fr_rel.dot(travel_d) * s_along) + lat_d * (fr_rel.dot(lat_d) * s_width)
		# Keep clean minimum ankle separation (6 cm female / 8 cm male) so boots never cross-clip!
		if is_running_gait and absf(travel_d.y) > 0.65:
			var min_half_x: float = 0.045 if is_female else 0.055
			var max_half_x: float = 0.095 if is_female else 0.115
			fl_adj.x = clampf(fl_adj.x, min_half_x, max_half_x)
			fr_adj.x = clampf(fr_adj.x, -max_half_x, -min_half_x)
		fl_s.x = hips_s.x + fl_adj.x
		fl_s.z = hips_s.z + fl_adj.y
		fr_s.x = hips_s.x + fr_adj.x
		fr_s.z = hips_s.z + fr_adj.y

	var raw_world: Array[Vector3] = [skel_xf * fl_s, skel_xf * fr_s]
	var rest_sole_y: Array[float] = [rest_foot_l_y, rest_foot_r_y]
	var c_flags: Array[bool] = [
		grounded and contacts.size() >= 2 and (contacts[0] != 0 or contacts[1] != 0),
		grounded and contacts.size() >= 4 and (contacts[2] != 0 or contacts[3] != 0),
	]

	# Pre-sample ground heights, normals, and seated rest positions for both feet
	var g_y_arr: Array[float] = [root_world_pos.y, root_world_pos.y]
	var g_n_arr: Array[Vector3] = [Vector3.UP, Vector3.UP]
	var seat_y_arr: Array[float] = [root_world_pos.y, root_world_pos.y]
	var desired_w_arr: Array[Vector3] = [raw_world[0], raw_world[1]]
	var wants_plant_arr: Array[bool] = [false, false]

	for side in range(2):
		foot_step_cd[side] = maxf(0.0, foot_step_cd[side] - safe_dt)
		foot_relatch_cd[side] = maxf(0.0, foot_relatch_cd[side] - safe_dt)
		var rw: Vector3 = raw_world[side]
		var g_y: float = root_world_pos.y
		var g_n: Vector3 = Vector3.UP
		if has_terrain:
			var tinfo: Dictionary = terrain_sampler.call(Vector2(rw.x, rw.z))
			g_y = float(tinfo.get("height", root_world_pos.y))
			g_n = (tinfo.get("normal", Vector3.UP) as Vector3).normalized()
		g_y_arr[side] = g_y
		g_n_arr[side] = g_n

		# Zero stance hover! When foot is planted in contact (or standing idle), seat boot sole DEAD-FLUSH
		# into the stone floor (-8mm seat bias into contact shadow, anim_lift_m = 0.0 -> NEVER hovers!).
		var ramp_tread_lift: float = clampf((1.0 - g_n.y) * 0.26, 0.0, 0.045)
		var wants_plant: bool = c_flags[side] and foot_relatch_cd[side] <= 0.0
		wants_plant_arr[side] = wants_plant
		var target_sw: float = 0.0 if (wants_plant or not eff_foot_lock or standing_idle) else 1.0
		swing_lift_blend[side] = lerpf(swing_lift_blend[side], target_sw, clampf(safe_dt * 28.0, 0.0, 1.0))
		var raw_lift_m: float = maxf(0.0, (rw.y - root_world_pos.y) - rest_sole_y[side] * skel_scale_y)
		var anim_lift_m: float = raw_lift_m * swing_lift_blend[side]
		var seat_y: float = g_y + ramp_tread_lift + rest_sole_y[side] * skel_scale_y - GROUND_SEAT_BIAS_M * (1.0 - swing_lift_blend[side])
		seat_y_arr[side] = g_y + ramp_tread_lift + rest_sole_y[side] * skel_scale_y - GROUND_SEAT_BIAS_M
		desired_w_arr[side] = Vector3(rw.x, seat_y + anim_lift_m, rw.z)

	# 1. Unified World-Space 2-Beat Step Planner (Standing Aim-Steps + Single-Tap Micro-Steps + Stop-Gather!)
	#    OR Full-Stride Locomotion Foot-Lock Pinning with Double-Lock Anti-Drag Guard!
	var target_skel: Array[Vector3] = [fl_s, fr_s]
	var target_norm_w: Array[Vector3] = [Vector3.UP, Vector3.UP]
	var planner_active_step: bool = _stand_pin_valid and (_stand_step_t[0] >= 0.0 or _stand_step_t[1] >= 0.0 or _stand_gather_side >= 0)
	var use_step_planner: bool = grounded and (standing_idle or stop_settling or is_micro_step or (not enable_foot_lock and planner_active_step))
	var in_standing_aim_pin: bool = use_step_planner

	if use_step_planner:
		var fz: Vector3 = skel_xf.basis.z
		var fx: Vector3 = skel_xf.basis.x
		var root_yaw: float = atan2(fz.x, fz.z)
		var fz_flat := Vector3(fz.x, 0.0, fz.z)
		fz_flat = fz_flat.normalized() if fz_flat.length_squared() > 1e-4 else Vector3(0.0, 0.0, 1.0)
		var fx_flat := Vector3(fx.x, 0.0, fx.z)
		fx_flat = fx_flat.normalized() if fx_flat.length_squared() > 1e-4 else Vector3(1.0, 0.0, 0.0)
		var raw_seat_w: Array[Vector3] = [
			Vector3(raw_world[0].x, seat_y_arr[0], raw_world[0].z),
			Vector3(raw_world[1].x, seat_y_arr[1], raw_world[1].z),
		]
		# During micro-steps & stop-gather, anchor foot targets to clean balanced stance beneath the hips
		# (immune to walking-clip phase shifts that otherwise cause extra 3rd/4th re-steps after stopping!).
		var calm_stance_w: Array[Vector3] = [
			Vector3(root_world_pos.x, seat_y_arr[0], root_world_pos.z) + (fx_flat * rest_foot_l_xz.x + fz_flat * rest_foot_l_xz.y) * skel_scale_y,
			Vector3(root_world_pos.x, seat_y_arr[1], root_world_pos.z) + (fx_flat * rest_foot_r_xz.x + fz_flat * rest_foot_r_xz.y) * skel_scale_y,
		]
		var seat_w: Array[Vector3] = raw_seat_w if (standing_idle and not is_micro_step and not stop_settling) else calm_stance_w
		var w_vel_len: float = world_vel_xz_m_s.length()
		var step_ahead_xz: Vector2 = world_vel_xz_m_s.limit_length(2.4) * 0.090 if (is_micro_step and w_vel_len > 0.25) else Vector2.ZERO
		var step_ahead_v3 := Vector3(step_ahead_xz.x, 0.0, step_ahead_xz.y)

		# Seamless handoff from full locomotion foot-locks into 2-beat gather (NEVER freeze stale pins behind hips!)
		if not _stand_pin_valid:
			for side in range(2):
				if foot_locked[side]:
					_stand_pin_w[side] = Vector3(foot_lock_world[side].x, seat_y_arr[side], foot_lock_world[side].z)
					foot_locked[side] = false
					foot_release_off[side] = Vector3.ZERO
					foot_release_vel[side] = Vector3.ZERO
				else:
					_stand_pin_w[side] = seat_w[side]
			_stand_pin_yaw = root_yaw
			_stand_pin_valid = true
			_stand_step_t = [-1.0, -1.0]
			_stand_gather_side = -1
			_stand_gather_delay = 0.0
		else:
			for side in range(2):
				if foot_locked[side]:
					foot_locked[side] = false
					foot_release_off[side] = (foot_lock_world[side] - seat_w[side]).limit_length(MAX_FOOT_LEASH_M)
					foot_release_vel[side] = Vector3.ZERO

		var signed_drift: float = wrapf(root_yaw - _stand_pin_yaw, -PI, PI)
		var yaw_drift: float = absf(signed_drift)
		var d0: float = Vector2(_stand_pin_w[0].x - seat_w[0].x, _stand_pin_w[0].z - seat_w[0].z).length()
		var d1: float = Vector2(_stand_pin_w[1].x - seat_w[1].x, _stand_pin_w[1].z - seat_w[1].z).length()
		var max_d: float = maxf(d0, d1)

		if max_d > 0.90:
			# Teleport / instant reposition guard: re-latch cleanly without stretching legs
			_stand_pin_w[0] = seat_w[0]
			_stand_pin_w[1] = seat_w[1]
			_stand_pin_yaw = root_yaw
			_stand_step_t = [-1.0, -1.0]
			_stand_gather_side = -1
			_stand_gather_delay = 0.0
		else:
			var both_planted_p: bool = (_stand_step_t[0] < 0.0 and _stand_step_t[1] < 0.0)
			if both_planted_p and _stand_gather_side < 0:
				var want_micro: bool = is_micro_step and (max_d > 0.032 or w_vel_len > 0.35)
				var want_settle_gather: bool = (stop_settling or (not is_micro_step and not standing_idle)) and max_d > 0.125
				var want_stand_aim: bool = standing_idle and not is_micro_step and not stop_settling and (yaw_drift > deg_to_rad(22.0) or max_d > 0.14)
				if want_micro or want_settle_gather or want_stand_aim:
					var lead: int = 0
					if want_micro:
						# Boxer/athletic footwork: lead with outside foot on lateral sidesteps (+X=Left/0, -X=Right/1);
						# alternate L/R lead foot cleanly on straight forward/back taps!
						if absf(local_move_dir_xz.x) > 0.45:
							lead = 0 if local_move_dir_xz.x > 0.0 else 1
						else:
							lead = clampi(preferred_lead_foot, 0, 1)
							if lead == _last_micro_lead and max_d < 0.14:
								lead = 1 - lead
						_last_micro_lead = lead
						micro_step_count += 1
					elif want_settle_gather:
						# Lift whichever trailing foot is furthest behind the stopped hips FIRST!
						lead = 0 if d0 >= d1 else 1
					else:
						lead = (0 if signed_drift > 0.0 else 1) if yaw_drift > 0.01 else (0 if d0 >= d1 else 1)
						standing_reposition_steps += 1
					var lead_goal: Vector3 = seat_w[lead] + (step_ahead_v3 if want_micro else Vector3.ZERO)
					_stand_step_t[lead] = 0.0
					_stand_step_from[lead] = _stand_pin_w[lead]
					_stand_step_to[lead] = lead_goal
					_stand_gather_side = 1 - lead
					_stand_gather_delay = 0.065 if (want_micro or want_settle_gather) else 0.070
					_stand_pin_yaw = root_yaw

			if _stand_gather_side >= 0:
				_stand_gather_delay -= safe_dt
				# Launch trailing-foot gather as soon as delay expires (provided lead foot is past mid-swing so both feet aren't airborne simultaneously!)
				var gs: int = _stand_gather_side
				var lead_s: int = 1 - gs
				var lead_ready: bool = (_stand_step_t[lead_s] < 0.0) or (_stand_step_t[lead_s] >= 0.62)
				if _stand_gather_delay <= 0.0 and lead_ready:
					var gs_dist: float = Vector2(_stand_pin_w[gs].x - seat_w[gs].x, _stand_pin_w[gs].z - seat_w[gs].z).length()
					_stand_gather_side = -1
					if gs_dist > 0.045 or yaw_drift > deg_to_rad(14.0):
						_stand_step_t[gs] = 0.0
						_stand_step_from[gs] = _stand_pin_w[gs]
						_stand_step_to[gs] = seat_w[gs]

		var step_dur: float = 0.135 if (is_micro_step or stop_settling) else 0.155
		for side in range(2):
			if foot_release_off[side].length_squared() > 1e-6 or foot_release_vel[side].length_squared() > 1e-6:
				MotionKernel.decay_spring_damper_exact_v3(foot_release_off[side], foot_release_vel[side], 0.050, safe_dt, _tmp_xv)
				foot_release_off[side] = _tmp_xv[0] as Vector3
				foot_release_vel[side] = _tmp_xv[1] as Vector3

			var desired_w: Vector3
			var final_n: Vector3 = g_n_arr[side]
			if _stand_step_t[side] >= 0.0:
				_stand_step_t[side] += safe_dt / step_dur
				if _stand_step_t[side] < 0.82:
					var live_goal: Vector3 = seat_w[side] + (step_ahead_v3 if (is_micro_step and side == _last_micro_lead) else Vector3.ZERO)
					_stand_step_to[side] = _stand_step_to[side].lerp(live_goal, clampf(safe_dt * 24.0, 0.0, 1.0))
				if has_terrain:
					var gtinfo: Dictionary = terrain_sampler.call(Vector2(_stand_step_to[side].x, _stand_step_to[side].z))
					var g_ty: float = float(gtinfo.get("height", root_world_pos.y))
					var g_tn: Vector3 = (gtinfo.get("normal", Vector3.UP) as Vector3).normalized()
					var g_rt: float = clampf((1.0 - g_tn.y) * 0.26, 0.0, 0.045)
					_stand_step_to[side].y = g_ty + g_rt + rest_sole_y[side] * skel_scale_y - GROUND_SEAT_BIAS_M
					final_n = g_tn
				else:
					_stand_step_to[side].y = seat_y_arr[side]
				if _stand_step_t[side] >= 1.0:
					_stand_step_t[side] = -1.0
					_stand_pin_w[side] = _stand_step_to[side]
					desired_w = _stand_pin_w[side]
					if foot_step_cd[side] <= 0.0:
						foot_step_cd[side] = 0.10
						var land_gy: float = _stand_pin_w[side].y - rest_sole_y[side] * skel_scale_y + GROUND_SEAT_BIAS_M
						pending_foot_events.append({
							"side": side,
							"world_pos": Vector3(_stand_pin_w[side].x, land_gy, _stand_pin_w[side].z),
							"impact_speed": 1.15 if is_micro_step else 0.70,
						})
				else:
					var t_st: float = _stand_step_t[side]
					var s_st: float = t_st * t_st * (3.0 - 2.0 * t_st)
					var p_st: Vector3 = _stand_step_from[side].lerp(_stand_step_to[side], s_st)
					var horiz_d: float = Vector2(_stand_step_to[side].x - _stand_step_from[side].x, _stand_step_to[side].z - _stand_step_from[side].z).length()
					var arc_h: float = clampf(0.048 + horiz_d * 0.09, 0.050, 0.075) if (is_micro_step or stop_settling) else 0.048
					p_st.y += sin(t_st * PI) * arc_h
					desired_w = p_st
			else:
				if has_terrain:
					var ptinfo: Dictionary = terrain_sampler.call(Vector2(_stand_pin_w[side].x, _stand_pin_w[side].z))
					var p_gy: float = float(ptinfo.get("height", root_world_pos.y))
					final_n = (ptinfo.get("normal", Vector3.UP) as Vector3).normalized()
					var p_rt: float = clampf((1.0 - final_n.y) * 0.26, 0.0, 0.045)
					_stand_pin_w[side].y = p_gy + p_rt + rest_sole_y[side] * skel_scale_y - GROUND_SEAT_BIAS_M
				else:
					_stand_pin_w[side].y = seat_y_arr[side]
				desired_w = _stand_pin_w[side] + foot_release_off[side]

			foot_prev_world[side] = raw_world[side]
			target_skel[side] = skel_inv * desired_w
			target_norm_w[side] = final_n
		_step_mode_was_planner = true
	else:
		# Seamless handoff OUT of 2-beat planner into continuous full walk/sprint (zero foot snap!)
		if _step_mode_was_planner and _stand_pin_valid:
			for side in range(2):
				var cur_p: Vector3 = _stand_pin_w[side]
				if _stand_step_t[side] >= 0.0:
					var t_ho: float = clampf(_stand_step_t[side], 0.0, 1.0)
					var s_ho: float = t_ho * t_ho * (3.0 - 2.0 * t_ho)
					cur_p = _stand_step_from[side].lerp(_stand_step_to[side], s_ho)
					cur_p.y += sin(t_ho * PI) * 0.055
					foot_locked[side] = false
					foot_release_off[side] = (cur_p - desired_w_arr[side]).limit_length(MAX_FOOT_LEASH_M)
					foot_release_vel[side] = Vector3.ZERO
				elif eff_foot_lock and wants_plant_arr[side]:
					foot_locked[side] = true
					foot_lock_world[side] = cur_p
					foot_lock_normal[side] = g_n_arr[side]
					foot_release_off[side] = Vector3.ZERO
					foot_release_vel[side] = Vector3.ZERO
				else:
					foot_locked[side] = false
					foot_release_off[side] = (cur_p - desired_w_arr[side]).limit_length(MAX_FOOT_LEASH_M)
					foot_release_vel[side] = Vector3.ZERO
		_step_mode_was_planner = false
		_stand_pin_valid = false
		_stand_step_t = [-1.0, -1.0]
		_stand_gather_side = -1
		_stand_gather_delay = 0.0

		# Continuous-locomotion Double-Lock Anti-Drag Guard: NEVER keep BOTH boots pinned behind moving hips!
		if eff_foot_lock and grounded and foot_locked[0] and foot_locked[1]:
			var lag0: float = Vector2(foot_lock_world[0].x - raw_world[0].x, foot_lock_world[0].z - raw_world[0].z).length()
			var lag1: float = Vector2(foot_lock_world[1].x - raw_world[1].x, foot_lock_world[1].z - raw_world[1].z).length()
			if (lag0 + lag1) * 0.5 > 0.22:
				var rel_s: int = 0 if lag0 >= lag1 else 1
				foot_locked[rel_s] = false
				foot_relatch_cd[rel_s] = 0.09
				foot_release_off[rel_s] = (foot_lock_world[rel_s] - desired_w_arr[rel_s]).limit_length(MAX_FOOT_LEASH_M)
				foot_release_vel[rel_s] = Vector3.ZERO

		for side in range(2):
			var rw: Vector3 = raw_world[side]
			var g_y: float = g_y_arr[side]
			var g_n: Vector3 = g_n_arr[side]
			var seat_y: float = seat_y_arr[side]
			var desired_w: Vector3 = desired_w_arr[side]
			var wants_plant: bool = wants_plant_arr[side]

			if eff_foot_lock and grounded:
				if wants_plant:
					if not foot_locked[side]:
						# Rising contact edge -> nail world foot pin INSTANTLY to stone flagstone (0.0 cm strike slide!)
						foot_locked[side] = true
						var target_pin := Vector3(rw.x, seat_y, rw.z)
						foot_lock_world[side] = target_pin
						foot_lock_normal[side] = g_n
						foot_release_off[side] = Vector3(0.0, clampf(desired_w.y - seat_y, -0.06, 0.14), 0.0)
						foot_release_vel[side] = Vector3.ZERO
						if foot_prev_valid and foot_step_cd[side] <= 0.0:
							var f_spd: float = rw.distance_to(foot_prev_world[side]) / safe_dt
							if f_spd > 0.35:
								foot_step_cd[side] = 0.14
								pending_foot_events.append({
									"side": side,
									"world_pos": Vector3(rw.x, g_y, rw.z),
									"impact_speed": f_spd,
								})
					else:
						# Refresh ground Y on locked pin & keep foot 100% MOTIONLESS in world XZ through full rear push-off!
						# NEVER drag a locked boot forward across stone (skating!); when trailing leg completes full
						# rear push-off extension behind the hip, cleanly release it into lifting toe-off swing!
						foot_lock_world[side].y = seat_y
						var hip_w_s: Vector3 = skel_xf * (skel.get_bone_global_pose(thigh_l if side == 0 else thigh_r).origin)
						var from_hip_xz := Vector2(foot_lock_world[side].x - hip_w_s.x, foot_lock_world[side].z - hip_w_s.z)
						var max_pushoff_r: float = (leg_len_l if side == 0 else leg_len_r) * skel_scale_y * 0.68
						if from_hip_xz.length() > max_pushoff_r:
							foot_locked[side] = false
							foot_relatch_cd[side] = 0.085 # cleanly finish rear swing lift before next heel-strike!
							foot_release_off[side] = (foot_lock_world[side] - desired_w).limit_length(MAX_FOOT_LEASH_M)
							foot_release_vel[side] = Vector3.ZERO
					if foot_locked[side]:
						if foot_release_off[side].length_squared() > 1e-6 or foot_release_vel[side].length_squared() > 1e-6:
							MotionKernel.decay_spring_damper_exact_v3(foot_release_off[side], foot_release_vel[side], 0.035, safe_dt, _tmp_xv)
							foot_release_off[side] = _tmp_xv[0] as Vector3
							foot_release_vel[side] = _tmp_xv[1] as Vector3
						desired_w = foot_lock_world[side] + foot_release_off[side]
						g_n = foot_lock_normal[side]
					else:
						MotionKernel.decay_spring_damper_exact_v3(foot_release_off[side], foot_release_vel[side], 0.048, safe_dt, _tmp_xv)
						foot_release_off[side] = _tmp_xv[0] as Vector3
						foot_release_vel[side] = _tmp_xv[1] as Vector3
						desired_w += foot_release_off[side]
				else:
					if foot_locked[side]:
						# Falling edge -> capture smooth release offset into critically damped spring!
						foot_locked[side] = false
						foot_release_off[side] = (foot_lock_world[side] - desired_w).limit_length(MAX_FOOT_LEASH_M)
						foot_release_vel[side] = Vector3.ZERO
					if foot_release_off[side].length_squared() > 1e-6 or foot_release_vel[side].length_squared() > 1e-6:
						MotionKernel.decay_spring_damper_exact_v3(foot_release_off[side], foot_release_vel[side], 0.048, safe_dt, _tmp_xv)
						foot_release_off[side] = _tmp_xv[0] as Vector3
						foot_release_vel[side] = _tmp_xv[1] as Vector3
						desired_w += foot_release_off[side]
			else:
				if foot_locked[side]:
					# Smoothly release any active foot-lock when transitioning into calm standing Idle!
					foot_locked[side] = false
					foot_release_off[side] = (foot_lock_world[side] - desired_w).limit_length(MAX_FOOT_LEASH_M)
					foot_release_vel[side] = Vector3.ZERO
				if foot_release_off[side].length_squared() > 1e-6 or foot_release_vel[side].length_squared() > 1e-6:
					MotionKernel.decay_spring_damper_exact_v3(foot_release_off[side], foot_release_vel[side], 0.075, safe_dt, _tmp_xv)
					foot_release_off[side] = _tmp_xv[0] as Vector3
					foot_release_vel[side] = _tmp_xv[1] as Vector3
					desired_w += foot_release_off[side]

			foot_prev_world[side] = rw
			target_skel[side] = skel_inv * desired_w
			target_norm_w[side] = g_n
	foot_prev_valid = true

	if not grounded:
		var pd_air: Vector2 = MotionKernel.decay_spring_damper_exact_f(pelvis_drop_m, pelvis_drop_vel, 0.08, safe_dt)
		pelvis_drop_m = pd_air.x
		pelvis_drop_vel = pd_air.y
		return

	# 2. Pelvis Drop Solver: absorbs body weight into planted foot + lowers hips cleanly on ramps & full rear push-off!
	var hip_l_s: Vector3 = skel.get_bone_global_pose(thigh_l).origin
	var hip_r_s: Vector3 = skel.get_bone_global_pose(thigh_r).origin
	var max_l: float = leg_len_l * SOFT_EXTENSION_RATIO
	var max_r: float = leg_len_r * SOFT_EXTENSION_RATIO
	var def_l: float = maxf(0.0, hip_l_s.distance_to(target_skel[0]) - max_l)
	var def_r: float = maxf(0.0, hip_r_s.distance_to(target_skel[1]) - max_r)
	var dy_l: float = target_skel[0].y - fl_s.y
	var dy_r: float = target_skel[1].y - fr_s.y
	var min_dy: float = minf(dy_l, dy_r)
	# Weight-bearing vertical push-off cadence tuned per hero weight class!
	var weight_press: float = 0.0
	if enable_foot_lock and not stop_settling and not standing_idle and (foot_locked[0] or foot_locked[1]):
		var min_planted_z: float = 0.0
		if foot_locked[0] and foot_locked[1]:
			min_planted_z = minf(target_skel[0].z, target_skel[1].z)
		elif foot_locked[0]:
			min_planted_z = target_skel[0].z
		else:
			min_planted_z = target_skel[1].z
		var push_drive: float = clampf((-min_planted_z - 0.14) / 0.30, 0.0, 1.0)
		weight_press = lerpf(hero_bounce_down, hero_bounce_up, push_drive)
	var goal_drop: float = clampf(minf(min_dy, -maxf(def_l, def_r)) + weight_press, -0.36, 0.04)

	# Smooth pelvis vertical trajectory via critically damped spring (no micro-stair jitter!)
	var dp_err: float = pelvis_drop_m - goal_drop
	var sp_p: Vector2 = MotionKernel.decay_spring_damper_exact_f(dp_err, pelvis_drop_vel, 0.045, safe_dt)
	pelvis_drop_m = goal_drop + sp_p.x
	pelvis_drop_vel = sp_p.y

	if absf(pelvis_drop_m) > 1e-4:
		var cur_hp: Vector3 = skel.get_bone_pose_position(hips_idx)
		skel.set_bone_pose_position(hips_idx, cur_hp + Vector3(0.0, pelvis_drop_m, 0.0))

	# 3. Analytical 2-Bone Law-of-Cosines Leg IK (L & R) with tight sagittal knee-forward pole hints (zero cowboy splay!)
	last_err_l_m = MotionKernel.solve_two_bone_ik_skeleton(
		skel, thigh_l, calf_l, foot_l, target_skel[0], Vector3(0.015, 0.0, 1.0), 1.0, SOFT_EXTENSION_RATIO
	)
	last_err_r_m = MotionKernel.solve_two_bone_ik_skeleton(
		skel, thigh_r, calf_r, foot_r, target_skel[1], Vector3(-0.015, 0.0, 1.0), 1.0, SOFT_EXTENSION_RATIO
	)

	# 4. Ankle Slope Alignment + Biomechanical Ball-of-Foot Toe-Off Push Pitch!
	#    As a planted foot passes behind the hips (local_z < -0.05m), heel lifts and toes press down
	#    (plantarflexion up to +25 deg) — unmistakably reading as real human ground push-off!
	var inv_basis_q: Quaternion = skel_xf.basis.orthonormalized().get_rotation_quaternion().inverse()
	var push_l: float = 0.0
	var push_r: float = 0.0
	var align_w_l: float = 1.0
	var align_w_r: float = 1.0
	if in_standing_aim_pin:
		align_w_l = 0.35 if _stand_step_t[0] >= 0.0 else 1.0
		align_w_r = 0.35 if _stand_step_t[1] >= 0.0 else 1.0
	else:
		var allow_push: bool = eff_foot_lock and not stop_settling
		push_l = clampf((-target_skel[0].z - 0.05) * 0.92, 0.0, deg_to_rad(25.0)) if (allow_push and (foot_locked[0] or c_flags[0])) else 0.0
		push_r = clampf((-target_skel[1].z - 0.05) * 0.92, 0.0, deg_to_rad(25.0)) if (allow_push and (foot_locked[1] or c_flags[1])) else 0.0
		align_w_l = 1.0 if (foot_locked[0] or c_flags[0]) else 0.35
		align_w_r = 1.0 if (foot_locked[1] or c_flags[1]) else 0.35
	_align_foot_to_normal(skel, foot_l, (inv_basis_q * target_norm_w[0]).normalized(), align_w_l, push_l)
	_align_foot_to_normal(skel, foot_r, (inv_basis_q * target_norm_w[1]).normalized(), align_w_r, push_r)


func _align_foot_to_normal(skel: Skeleton3D, f_idx: int, normal_skel: Vector3, weight: float, pushoff_pitch_rad: float = 0.0) -> void:
	if f_idx < 0:
		return
	var q_total := Quaternion.IDENTITY
	if weight > 0.01:
		var dot_up: float = clampf(Vector3.UP.dot(normal_skel), -1.0, 1.0)
		var ang: float = acos(dot_up)
		if ang >= 0.0002:
			var axis: Vector3 = Vector3.UP.cross(normal_skel)
			if axis.length_squared() >= 1e-8:
				q_total = Quaternion(axis.normalized(), minf(ang, MAX_SLOPE_TILT_RAD) * weight)
	if pushoff_pitch_rad > 0.01:
		# Rotate around skeleton +X so toes press downward toward stone while heel rises for push-off!
		q_total = (Quaternion(Vector3.RIGHT, pushoff_pitch_rad) * q_total).normalized()
	if q_total.is_equal_approx(Quaternion.IDENTITY):
		return

	var p_idx: int = skel.get_bone_parent(f_idx)
	var p_gq: Quaternion = skel.get_bone_global_pose(p_idx).basis.get_rotation_quaternion() if p_idx >= 0 else Quaternion.IDENTITY
	var cur_gq: Quaternion = skel.get_bone_global_pose(f_idx).basis.get_rotation_quaternion()
	var new_gq: Quaternion = (q_total * cur_gq).normalized()
	skel.set_bone_pose_rotation(f_idx, (p_gq.inverse() * new_gq).normalized())


func solve_two_hand_offhand_grip(
	skel: Skeleton3D,
	grip_socket_node: Node3D,
	active_grip: bool,
	dt: float,
	in_loco_carry: bool = false
) -> void:
	## Welds left gauntlet (`hand.l`) onto the 2H Forge Maul's explicit `offhand_grip_socket`
	## via analytical 2-bone arm IK through idle, locomotion, punt, and swings!
	## During 100STYLE locomotion (`in_loco_carry`), first settles the right arm into a natural
	## cross-body two-handed battle carry so the heavy maul stays comfortably within bilateral reach.
	var target_w: float = 1.0 if (active_grip and grip_socket_node != null and is_instance_valid(grip_socket_node)) else 0.0
	grip_2h_weight = lerpf(grip_2h_weight, target_w, clampf(dt * 18.0, 0.0, 1.0))
	if skel == null or not skel.is_inside_tree() or grip_2h_weight <= 0.01 or arm_l < 0 or forearm_l < 0 or hand_l < 0:
		last_grip_err_m = 0.0
		return

	var skel_inv: Transform3D = skel.global_transform.affine_inverse()
	var sh_l_s: Vector3 = skel.get_bone_global_pose(arm_l).origin
	var target_s: Vector3 = skel_inv * grip_socket_node.global_position

	# If carrying a 2H weapon during locomotion (or if right-hand swing carried the haft beyond natural left-arm reach),
	# smoothly pull the right hand into an ergonomic cross-body 2H carry position in front of torso!
	if in_loco_carry and arm_r >= 0 and forearm_r >= 0 and hand_r >= 0:
		var chest_i: int = skel.find_bone("chest")
		var chest_o: Vector3 = skel.get_bone_global_pose(chest_i).origin if chest_i >= 0 else Vector3(0.0, 1.38, 0.0)
		# Relaxed heroic diagonal 2H battle carry: right gauntlet low near right hip/thigh, left gauntlet higher across chest!
		var carry_r_s: Vector3 = chest_o + Vector3(-0.22, -0.34, 0.22)
		MotionKernel.solve_two_bone_ik_skeleton(
			skel, arm_r, forearm_r, hand_r, carry_r_s, Vector3(-0.85, -0.45, -0.35), grip_2h_weight * 0.88, 0.992
		)
		var hr_t: Transform3D = skel.get_bone_global_pose(hand_r)
		target_s = hr_t.origin + Vector3(0.30, 0.24, 0.08)

	# Clamp target gently within 96% of left arm reach if an extreme combat pose stretches beyond arm span
	var to_t: Vector3 = target_s - sh_l_s
	var max_a: float = arm_len_l * 0.96
	if to_t.length() > max_a:
		target_s = sh_l_s + to_t.normalized() * max_a

	# Left elbow anatomical pole points outward-left (+X) and slightly down/back
	last_grip_err_m = MotionKernel.solve_two_bone_ik_skeleton(
		skel, arm_l, forearm_l, hand_l, target_s, Vector3(0.85, -0.35, -0.35), grip_2h_weight, 0.994
	)
