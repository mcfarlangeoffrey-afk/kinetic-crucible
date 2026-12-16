class_name PhysicalPoseSprings
extends RefCounted

## Kinetic Crucible v2.1 — Active Physical PD-Spring Dynamics & Micro-Agency
## =========================================================================
## Transforms kinematic poses into living, weight-bearing human physics via:
##   1. Acceleration-Driven Inverted-Pendulum CoM Lean (forward takeoff pitch,
##      cornering bank roll, crisp heel-braking pitch-back!)
##   2. Vestibulo-Ocular Head Horizon Stabilization (eyes stay locked level!)
##   3. Proximal-to-Distal Gaze & Turning Wave (Head -> Chest -> Spine lag!)
##   4. Coupled Multi-Bone Hit / Blast / Wall-Slam Angular-Velocity PD Springs!
##   5. Environmental Micro-Agency: Chasm-Lip Teetering & Ice Balance Wobble!

# Cached bone indices
var hips_idx: int = -1
var spine_idx: int = -1
var chest_idx: int = -1
var head_idx: int = -1
var arm_l_idx: int = -1
var arm_r_idx: int = -1

# Acceleration CoM lean spring state (pitch_rad, roll_rad)
var com_pitch: float = 0.0; var com_pitch_vel: float = 0.0
var com_roll: float = 0.0;  var com_roll_vel: float = 0.0

# Proximal-to-distal gaze/torso wave states (staggered halflives!)
var wave_head_yaw: float = 0.0;  var wave_head_yaw_v: float = 0.0
var wave_chest_yaw: float = 0.0; var wave_chest_yaw_v: float = 0.0
var wave_spine_yaw: float = 0.0; var wave_spine_yaw_v: float = 0.0
var wave_head_pitch: float = 0.0; var wave_head_pitch_v: float = 0.0
var wave_head_roll: float = 0.0;  var wave_head_roll_v: float = 0.0
var back_look_side: float = -1.0 # +1 = glance over left shoulder (+Y), -1 = glance over right shoulder (-Y)
var default_back_side: float = -1.0

# Quiet unhurried human idle contemplation glances (smoothed at hl=0.34s -> alive, ZERO robotic whip-snaps!)
var idle_still_t: float = 0.0
var saccade_cd: float = 3.2
var saccade_yaw: float = 0.0
var saccade_pitch: float = 0.0
var idle_glance_yaw: float = 0.0;   var idle_glance_yaw_v: float = 0.0
var idle_glance_pitch: float = 0.0; var idle_glance_pitch_v: float = 0.0
var prev_aim_diff: float = 0.0
var saccade_seed: float = 1.0

# Coupled directional impact/blast/wobble PD spring (pitch, yaw, roll in rad)
var imp_rot: Vector3 = Vector3.ZERO
var imp_vel: Vector3 = Vector3.ZERO

# Environmental micro-agency state (chasm teeter + ice balance wobble)
var chasm_teeter: float = 0.0
var ice_wobble: float = 0.0
var ice_wobble_vel: float = 0.0
var anim_t: float = 0.0

# Personality weights
var _hero_id: String = ""
var mass_scale: float = 1.0 # Heavy heroes/bosses have deeper, slower inertia
var lean_gain: float = 1.0
var is_female: bool = false

# Telemetry
var last_com_pitch_deg: float = 0.0
var last_com_roll_deg: float = 0.0


func bind_skeleton(skel: Skeleton3D, hero_id: String, archetype: String, p_is_female: bool) -> void:
	if skel == null:
		return
	_hero_id = hero_id
	hips_idx = skel.find_bone("hips")
	spine_idx = skel.find_bone("spine")
	chest_idx = skel.find_bone("chest")
	head_idx = skel.find_bone("head")
	arm_l_idx = skel.find_bone("upperarm.l")
	arm_r_idx = skel.find_bone("upperarm.r")
	is_female = p_is_female
	if hero_id == "crag_forge" or archetype in ["BOSS", "FOUNDRY_BRUTE"]:
		mass_scale = 1.32
		lean_gain = 0.90
	elif hero_id == "night_veil" or archetype == "GOBLIN":
		mass_scale = 0.78
		lean_gain = 1.15
	elif hero_id == "rime_court":
		mass_scale = 0.88
		lean_gain = 0.76
		default_back_side = 1.0 # Glance over unobstructed left shoulder away from right-hand Spire Staff!
	else:
		mass_scale = 1.0
		lean_gain = 1.0
		default_back_side = -1.0
	if hero_id == "crag_forge":
		default_back_side = -1.0 # Glance cleanly over right shoulder away from elevated left Forge Maul haft!
	elif hero_id == "night_veil":
		default_back_side = -1.0
	back_look_side = default_back_side
	saccade_seed = 1.13 + float(abs(hash(hero_id + archetype)) % 97) * 0.17
	saccade_cd = 1.8 + fposmod(saccade_seed, 1.9)


func reset() -> void:
	com_pitch = 0.0; com_pitch_vel = 0.0
	com_roll = 0.0;  com_roll_vel = 0.0
	wave_head_yaw = 0.0;  wave_head_yaw_v = 0.0
	wave_chest_yaw = 0.0; wave_chest_yaw_v = 0.0
	wave_spine_yaw = 0.0; wave_spine_yaw_v = 0.0
	wave_head_pitch = 0.0; wave_head_pitch_v = 0.0
	wave_head_roll = 0.0;  wave_head_roll_v = 0.0
	back_look_side = default_back_side
	idle_still_t = 0.0; saccade_yaw = 0.0; saccade_pitch = 0.0
	idle_glance_yaw = 0.0; idle_glance_yaw_v = 0.0
	idle_glance_pitch = 0.0; idle_glance_pitch_v = 0.0
	imp_rot = Vector3.ZERO; imp_vel = Vector3.ZERO
	chasm_teeter = 0.0; ice_wobble = 0.0; ice_wobble_vel = 0.0


func trigger_brake_impulse(local_brake_dir_xz: Vector2, strength: float = 1.0) -> void:
	## Crisp weight-bearing heel-brake pitch-back & hairpin-cut torso counterbalance!
	var s: float = clampf(strength, 0.3, 1.6) / maxf(0.75, mass_scale * 0.9)
	var d: Vector2 = local_brake_dir_xz.normalized() if local_brake_dir_xz.length_squared() > 1e-4 else Vector2(0.0, 1.0)
	# Braking forward momentum (d.y > 0) pitches chest crisply upright/back (-X); lateral cut rolls into turn!
	imp_vel.x = clampf(imp_vel.x - d.y * 2.1 * s, -6.0, 6.0)
	imp_vel.z = clampf(imp_vel.z + d.x * 2.2 * s, -6.0, 6.0)


func apply_directional_impulse(local_impact_dir_xz: Vector2, strength: float = 1.0) -> void:
	## Injects a coupled multi-bone angular-velocity whiplash impulse aligned to the exact strike/blast vector!
	var s: float = clampf(strength, 0.25, 2.2) / maxf(0.65, mass_scale * 0.85)
	var d: Vector2 = local_impact_dir_xz.normalized() if local_impact_dir_xz.length_squared() > 1e-4 else Vector2(0.0, -1.0)
	# Hit from front (d.y < 0) snaps chest backward (-pitch around local +X); from left (d.x > 0) rolls right!
	imp_vel.x = clampf(imp_vel.x + d.y * 5.2 * s, -9.5, 9.5)
	imp_vel.z = clampf(imp_vel.z - d.x * 4.6 * s, -8.5, 8.5)
	imp_vel.y = clampf(imp_vel.y - d.x * 3.8 * s, -7.5, 7.5)


func step_and_apply(
	skel: Skeleton3D,
	dt: float,
	local_vel_xz: Vector2,    # (local_x, local_z) m/s
	local_accel_xz: Vector2,  # (local_ax, local_az) m/s^2
	yaw_vel_rad_s: float,
	aim_yaw_diff_rad: float,  # wrapf(aim_yaw - current_yaw, -PI, PI)
	surface_kind: String,
	near_chasm: bool,
	chasm_local_dir_xz: Vector2,
	combat_busy: bool,
	upper_active: bool,
	lod_tier: int = 0,
	terrain_normal_w: Vector3 = Vector3.UP,
	hero_yaw: float = 0.0,
	is_micro_step: bool = false
) -> void:
	if skel == null or lod_tier >= 2:
		return
	var safe_dt: float = clampf(dt, 0.002, 0.08)
	anim_t += safe_dt

	var speed: float = local_vel_xz.length()
	var damp_mult: float = 0.22 if combat_busy else 1.0
	# Micro-Step Lean Gate: single-tap creeps stay dead-calm upright (< 2.0 deg pitch, zero bobblehead lurch!)
	var step_commit: float = 0.0 if is_micro_step else clampf((speed - 1.35) / 1.40, 0.0, 1.0)
	var hero_dyn_mult: float = 0.68 if _hero_id == "rime_court" else 1.0

	# 1. Acceleration-Driven Inverted-Pendulum CoM Lean + 6-Riser Ramp Slope Posture + Hero Biomechanical Flavor!
	#    Steady running velocity lean ALREADY lives naturally inside the 100STYLE mocap -> never double-hunch!
	var accel_pitch: float = clampf(
		(local_accel_xz.y * 0.022 * step_commit) * lean_gain * damp_mult,
		-deg_to_rad(6.5), deg_to_rad(7.5)
	)
	var slope_pitch: float = 0.0
	if not combat_busy and speed > 0.25 and not is_micro_step:
		var tn: Vector3 = terrain_normal_w.normalized() if terrain_normal_w.length_squared() > 0.01 else Vector3.UP
		var slope_fwd: float = -(tn.x * sin(hero_yaw) + tn.z * cos(hero_yaw))
		var move_slope_w: float = clampf((speed - 0.25) / 1.25, 0.0, 1.0)
		var slope_n: float = clampf(slope_fwd / 0.50, -1.0, 1.0)
		slope_pitch = (deg_to_rad(5.5) * slope_n if slope_n >= 0.0 else deg_to_rad(4.5) * slope_n) * move_slope_w
	var hero_pitch_bias: float = 0.0
	if _hero_id == "night_veil" and not combat_busy and not is_micro_step and speed > 3.2:
		# Subtle predatory forward coil when Nyx hits full sprint!
		hero_pitch_bias = deg_to_rad(2.5) * clampf((speed - 3.2) / 1.4, 0.0, 1.0)

	var target_pitch: float = clampf(
		(accel_pitch + slope_pitch + hero_pitch_bias) * hero_dyn_mult,
		-deg_to_rad(9.5), deg_to_rad(10.5)
	)
	var lat_commit: float = 0.20 if is_micro_step else 1.0
	var centripetal: float = clampf(
		-yaw_vel_rad_s * minf(speed, 4.5) * 0.030 * lat_commit - local_accel_xz.x * 0.018 * step_commit,
		-deg_to_rad(11.0), deg_to_rad(11.0)
	)
	var target_roll: float = centripetal * lean_gain * damp_mult * hero_dyn_mult

	# 2. Environmental Micro-Agency: Chasm-Lip Teetering & Ice Slip Balance Wobble!
	var target_chasm: float = 0.0
	var chasm_head_pitch: float = 0.0
	if near_chasm and not combat_busy and speed < 1.35:
		# Character stands near an abyss drop-off -> subtle defensive pullback + downward peek + arm flare!
		if chasm_local_dir_xz.y > 0.20:
			target_chasm = clampf((1.35 - speed) / 1.35, 0.0, 1.0)
			target_pitch -= deg_to_rad(7.0) * target_chasm
			chasm_head_pitch = deg_to_rad(16.0) * target_chasm
	chasm_teeter = lerpf(chasm_teeter, target_chasm, clampf(safe_dt * 6.5, 0.0, 1.0))

	var ice_target: float = 0.0
	if (surface_kind == "ICE" or surface_kind == "OIL") and not combat_busy and speed > 0.28:
		var slip_excite: float = clampf((local_accel_xz.length() * 0.14 + absf(yaw_vel_rad_s) * 0.18), 0.0, 1.0)
		ice_target = sin(anim_t * 6.2) * deg_to_rad(5.5) * slip_excite
	var sp_ice: Vector2 = MotionKernel.decay_spring_damper_exact_f(ice_wobble - ice_target, ice_wobble_vel, 0.14, safe_dt)
	ice_wobble = ice_target + sp_ice.x
	ice_wobble_vel = sp_ice.y
	target_roll += ice_wobble

	var hl_com: float = 0.11 * mass_scale
	var sp_p: Vector2 = MotionKernel.decay_spring_damper_exact_f(com_pitch - target_pitch, com_pitch_vel, hl_com, safe_dt)
	com_pitch = target_pitch + sp_p.x
	com_pitch_vel = sp_p.y
	var sp_r: Vector2 = MotionKernel.decay_spring_damper_exact_f(com_roll - target_roll, com_roll_vel, hl_com, safe_dt)
	com_roll = target_roll + sp_r.x
	com_roll_vel = sp_r.y

	# 3. Coupled Directional Hit/Blast Impulse PD-Spring Decay
	var sp_ix: Vector2 = MotionKernel.decay_spring_damper_exact_f(imp_rot.x, imp_vel.x, 0.095 * mass_scale, safe_dt)
	var sp_iy: Vector2 = MotionKernel.decay_spring_damper_exact_f(imp_rot.y, imp_vel.y, 0.105 * mass_scale, safe_dt)
	var sp_iz: Vector2 = MotionKernel.decay_spring_damper_exact_f(imp_rot.z, imp_vel.z, 0.095 * mass_scale, safe_dt)
	imp_rot = Vector3(clampf(sp_ix.x, -0.52, 0.52), clampf(sp_iy.x, -0.52, 0.52), clampf(sp_iz.x, -0.48, 0.48))
	imp_vel = Vector3(sp_ix.y, sp_iy.y, sp_iz.y)

	# 4. Proximal-to-Distal Turning, Aim Gaze & Over-the-Shoulder Backpedal Check!
	#    When moving backwards (local_vel_xz.y < -0.28), a real human glances back over one shoulder
	#    to watch where they are stepping (~58 deg combined Head+Chest+Spine peek + slight downward step check!)
	#    while keeping their hips & weapon combat-ready toward the threat ahead.
	var back_w: float = 0.0
	if not combat_busy and not upper_active and local_vel_xz.y < -0.25:
		back_w = clampf((-local_vel_xz.y - 0.25) / 0.75, 0.0, 1.0)
		# Hysteresis shoulder selection: follow lateral travel drift if present, else hold hero's unobstructed shoulder!
		if local_vel_xz.x > 0.22:
			back_look_side = 1.0
		elif local_vel_xz.x < -0.22:
			back_look_side = -1.0

	# 4b. Unhurried Human Idle Attention Glances (smooth hl=0.34s drift — NEVER a 65ms animatronic head snap!)
	var aim_moved: bool = absf(aim_yaw_diff_rad - prev_aim_diff) > 0.045
	prev_aim_diff = aim_yaw_diff_rad
	if speed < 0.16 and not combat_busy and not upper_active and not aim_moved and not near_chasm:
		idle_still_t += safe_dt
		if idle_still_t > 1.8:
			saccade_cd -= safe_dt
			if saccade_cd <= 0.0:
				var h1: float = fposmod(sin(anim_t * 12.9898 + saccade_seed * 78.233) * 43758.5453, 1.0)
				var h2: float = fposmod(sin(anim_t * 37.719 + saccade_seed * 19.17) * 23421.631, 1.0)
				saccade_cd = lerpf(3.6, 6.8, h1)
				if h1 < 0.36:
					# Calm return to straight-ahead attention
					saccade_yaw = 0.0
					saccade_pitch = 0.0
				else:
					saccade_yaw = deg_to_rad(lerpf(-4.8, 4.8, h2))
					saccade_pitch = deg_to_rad(lerpf(-1.6, 1.4, fposmod(h1 + h2, 1.0)))
	else:
		idle_still_t = 0.0
		saccade_yaw = 0.0
		saccade_pitch = 0.0

	var glance_hl: float = 0.34 if (speed < 0.16 and not aim_moved) else 0.16
	var sp_gy: Vector2 = MotionKernel.decay_spring_damper_exact_f(idle_glance_yaw - saccade_yaw, idle_glance_yaw_v, glance_hl, safe_dt)
	idle_glance_yaw = saccade_yaw + sp_gy.x; idle_glance_yaw_v = sp_gy.y
	var sp_gp: Vector2 = MotionKernel.decay_spring_damper_exact_f(idle_glance_pitch - saccade_pitch, idle_glance_pitch_v, glance_hl, safe_dt)
	idle_glance_pitch = saccade_pitch + sp_gp.x; idle_glance_pitch_v = sp_gp.y

	var gaze_clamp: float = 0.0 if (combat_busy or upper_active) else clampf(aim_yaw_diff_rad, -deg_to_rad(56.0), deg_to_rad(56.0))
	var aim_blend: float = 1.0 - back_w * 0.65
	var goal_hy: float = clampf(gaze_clamp * 0.58 * aim_blend + back_look_side * deg_to_rad(28.0) * back_w + idle_glance_yaw * 0.85, -deg_to_rad(42.0), deg_to_rad(42.0))
	var goal_cy: float = clampf(gaze_clamp * 0.28 * aim_blend + back_look_side * deg_to_rad(13.0) * back_w + idle_glance_yaw * 0.12, -deg_to_rad(20.0), deg_to_rad(20.0))
	var goal_sy: float = clampf(gaze_clamp * 0.14 * aim_blend + back_look_side * deg_to_rad(6.0) * back_w + idle_glance_yaw * 0.03, -deg_to_rad(10.0), deg_to_rad(10.0))
	var goal_hp: float = chasm_head_pitch + deg_to_rad(4.5) * back_w + idle_glance_pitch
	var goal_hr: float = -back_look_side * deg_to_rad(3.5) * back_w - idle_glance_yaw * 0.12

	var head_hl: float = 0.095 if speed < 0.20 else 0.068
	var sp_hy: Vector2 = MotionKernel.decay_spring_damper_exact_f(wave_head_yaw - goal_hy, wave_head_yaw_v, head_hl, safe_dt)
	wave_head_yaw = goal_hy + sp_hy.x; wave_head_yaw_v = sp_hy.y
	var sp_cy: Vector2 = MotionKernel.decay_spring_damper_exact_f(wave_chest_yaw - goal_cy, wave_chest_yaw_v, 0.135 if speed < 0.20 else 0.115, safe_dt)
	wave_chest_yaw = goal_cy + sp_cy.x; wave_chest_yaw_v = sp_cy.y
	var sp_sy: Vector2 = MotionKernel.decay_spring_damper_exact_f(wave_spine_yaw - goal_sy, wave_spine_yaw_v, 0.185 if speed < 0.20 else 0.165, safe_dt)
	wave_spine_yaw = goal_sy + sp_sy.x; wave_spine_yaw_v = sp_sy.y
	var sp_hp: Vector2 = MotionKernel.decay_spring_damper_exact_f(wave_head_pitch - goal_hp, wave_head_pitch_v, 0.12, safe_dt)
	wave_head_pitch = goal_hp + sp_hp.x; wave_head_pitch_v = sp_hp.y
	var sp_hr: Vector2 = MotionKernel.decay_spring_damper_exact_f(wave_head_roll - goal_hr, wave_head_roll_v, 0.12, safe_dt)
	wave_head_roll = goal_hr + sp_hr.x; wave_head_roll_v = sp_hr.y

	last_com_pitch_deg = rad_to_deg(com_pitch)
	last_com_roll_deg = rad_to_deg(com_roll)

	# 5. Apply coupled skeleton-space rotational deltas cleanly (roll-invariant & bone-scale safe!)
	# Convention in skeleton space (+Y up, +Z forward, +X left):
	#   +X rot pitches torso FORWARD (+Z -> -Y); +Z rot rolls torso RIGHT; +Y rot yaws LEFT!
	# Per-hero heavy stride shoulder-drive torque for Torvald ("crag_forge"):
	var crag_drive_yaw: float = 0.0
	if _hero_id == "crag_forge" and not combat_busy and not upper_active and not is_micro_step and speed > 0.45:
		var drive_w: float = clampf((speed - 0.45) / 2.2, 0.0, 1.0)
		crag_drive_yaw = (sin(anim_t * 6.4) * deg_to_rad(3.2) + clampf(yaw_vel_rad_s * 0.025, -deg_to_rad(2.2), deg_to_rad(2.2))) * drive_w

	var hips_d := Vector3(com_pitch * 0.20 + imp_rot.x * 0.22, imp_rot.y * 0.20, com_roll * 0.22 + imp_rot.z * 0.22)
	var spine_d := Vector3(com_pitch * 0.45 + imp_rot.x * 0.42, wave_spine_yaw - crag_drive_yaw * 0.35 + imp_rot.y * 0.35, com_roll * 0.43 + imp_rot.z * 0.40)
	var chest_d := Vector3(com_pitch * 0.35 + imp_rot.x * 0.52, wave_chest_yaw + crag_drive_yaw + imp_rot.y * 0.55, com_roll * 0.35 + imp_rot.z * 0.48)
	# Vestibulo-ocular head horizon stabilization cancels 88% of dynamic torso lean & 75% of roll so gaze stays laser-level!
	var head_d := Vector3(
		-(com_pitch * 0.88) + wave_head_pitch + imp_rot.x * 0.38,
		wave_head_yaw - crag_drive_yaw * 0.65 + imp_rot.y * 0.30,
		-(com_roll * 0.75) + wave_head_roll + imp_rot.z * 0.32
	)

	_apply_skel_euler_delta(skel, hips_idx, hips_d)
	_apply_skel_euler_delta(skel, spine_idx, spine_d)
	_apply_skel_euler_delta(skel, chest_idx, chest_d)
	_apply_skel_euler_delta(skel, head_idx, head_d)

	# Subtle arm balance flare on Chasm-Lip Teetering or Ice Slip (only when not busy in combat/2H)
	var arm_balance: float = clampf(chasm_teeter * 0.85 + absf(ice_wobble) * 5.0, 0.0, 1.0)
	if lod_tier == 0 and arm_balance > 0.04 and not combat_busy and not upper_active:
		var flare: float = deg_to_rad(18.0) * arm_balance
		_apply_skel_euler_delta(skel, arm_l_idx, Vector3(0.0, 0.0, -flare))
		_apply_skel_euler_delta(skel, arm_r_idx, Vector3(0.0, 0.0, flare))


static func _apply_skel_euler_delta(skel: Skeleton3D, bone_idx: int, euler_skel_rad: Vector3) -> void:
	if bone_idx < 0 or euler_skel_rad.length_squared() < 1e-8:
		return
	var q_world: Quaternion = Quaternion.from_euler(euler_skel_rad)
	var p_idx: int = skel.get_bone_parent(bone_idx)
	var p_gq: Quaternion = skel.get_bone_global_pose(p_idx).basis.get_rotation_quaternion() if p_idx >= 0 else Quaternion.IDENTITY
	var cur_gq: Quaternion = skel.get_bone_global_pose(bone_idx).basis.get_rotation_quaternion()
	var new_gq: Quaternion = (q_world * cur_gq).normalized()
	skel.set_bone_pose_rotation(bone_idx, (p_gq.inverse() * new_gq).normalized())
