class_name LocomotionWarper
extends RefCounted

## Kinetic Crucible v2.1 — Orientation Warping & Stride Warping
## ============================================================
## Bridges the residual gap between the best matched mocap clip and exact
## analog gameplay velocity:
##   1. Orientation Warping (+/- 38 deg): rotates hips toward true movement
##      travel vector while counter-rotating spine (-45%), chest (-35%), and
##      head (-20%) so boots stride down the exact path while weapon & gaze
##      remain locked on the player's combat aim target!
##   2. Stride Warping: computes horizontal foot-target scale around pelvis
##      projection (0.78..1.28) passed cleanly into AnalyticalIKSolver so
##      ground displacement matches foot travel 1-for-1 at any analog speed!

const MAX_ORIENT_WARP_RAD := 0.663225 # 38 degrees
const MAX_BACK_WARP_RAD := 0.593412   # 34 degrees
const FWD_SECTOR_RAD := 1.134464      # 65 degrees
const STRAFE_ZERO_RAD := 1.658063     # 95 degrees
const BACK_SECTOR_RAD := 2.181662     # 125 degrees

var cur_orient_warp_rad: float = 0.0
var cur_stride_scale: float = 1.0


func reset() -> void:
	cur_orient_warp_rad = 0.0
	cur_stride_scale = 1.0


func apply_orientation_warp(
	skel: Skeleton3D,
	hips_idx: int,
	spine_idx: int,
	chest_idx: int,
	head_idx: int,
	local_move_vel: Vector2,    # (local_x, local_z) in m/s (calibrated mocap vel for heading)
	clip_root_vel: Vector3,     # (clip_vx, clip_vz, clip_speed_m_s)
	dt: float,
	enabled: bool = true,
	true_world_speed_m_s: float = -1.0,
	clip_eff_world_speed_m_s: float = -1.0,
	hero_id: String = ""
) -> float:
	## Applies smooth continuous 360-degree orientation twist to hips + spine/chest/head
	## counter-rotation in skeleton space (eliminating the 72-deg snap cliff across forward,
	## side-strafe blend, and diagonal backpedal sectors) and computes per-hero athletic
	## stride_scale so footsteps match real 3D arena travel 1:1!
	var target_warp: float = 0.0
	var target_stride: float = 1.0
	var move_spd: float = local_move_vel.length()

	if enabled and move_spd > 0.30 and clip_root_vel.length() > 0.25:
		var move_ang: float = atan2(local_move_vel.x, local_move_vel.y)
		var clip_ang: float = atan2(clip_root_vel.x, clip_root_vel.y)
		var diff: float = wrapf(move_ang - clip_ang, -PI, PI)
		var abs_d: float = absf(diff)
		var sgn: float = 1.0 if diff >= 0.0 else -1.0

		if abs_d <= FWD_SECTOR_RAD:
			# Forward sector (<= 65 deg): warp smoothly toward travel heading (+/- 38 deg)
			target_warp = clampf(diff, -MAX_ORIENT_WARP_RAD, MAX_ORIENT_WARP_RAD)
		elif abs_d < BACK_SECTOR_RAD:
			# Side-strafe blend sector (65 deg .. 125 deg): C1-smooth taper from +/-38 deg
			# through 0 deg at 95 deg into backpedal alignment (-/+34 deg at 125 deg)
			if abs_d <= STRAFE_ZERO_RAD:
				var t1: float = clampf((abs_d - FWD_SECTOR_RAD) / (STRAFE_ZERO_RAD - FWD_SECTOR_RAD), 0.0, 1.0)
				var s1: float = t1 * t1 * (3.0 - 2.0 * t1)
				target_warp = lerpf(sgn * MAX_ORIENT_WARP_RAD, 0.0, s1)
			else:
				var t2: float = clampf((abs_d - STRAFE_ZERO_RAD) / (BACK_SECTOR_RAD - STRAFE_ZERO_RAD), 0.0, 1.0)
				var s2: float = t2 * t2 * (3.0 - 2.0 * t2)
				target_warp = lerpf(0.0, -sgn * MAX_BACK_WARP_RAD, s2)
		else:
			# Backpedal sector (>= 125 deg): align hips cleanly to diagonal backpedal without crossover
			var back_diff: float = wrapf(diff + PI, -PI, PI)
			target_warp = clampf(back_diff, -MAX_BACK_WARP_RAD, MAX_BACK_WARP_RAD)

		var max_stride: float = 1.34
		match hero_id:
			"crag_forge":
				max_stride = 1.26
			"night_veil":
				max_stride = 1.38
			"rime_court":
				max_stride = 1.30
			"cinder_pact":
				max_stride = 1.34

		if true_world_speed_m_s > 0.30 and clip_eff_world_speed_m_s > 0.30:
			target_stride = clampf(true_world_speed_m_s / clip_eff_world_speed_m_s, 0.85, max_stride)
		else:
			var clip_ref_spd: float = maxf(maxf(clip_root_vel.z, Vector2(clip_root_vel.x, clip_root_vel.y).length()), 0.35)
			target_stride = clampf(move_spd / clip_ref_spd, 0.82, max_stride)

	var alpha: float = clampf(dt * 11.0, 0.0, 1.0)
	cur_orient_warp_rad = lerpf(cur_orient_warp_rad, target_warp, alpha)
	cur_stride_scale = lerpf(cur_stride_scale, target_stride, alpha)

	if skel == null or absf(cur_orient_warp_rad) < 0.004:
		return cur_stride_scale

	# Rotate hips toward exact travel heading, then counter-rotate upper chain cleanly
	_apply_skel_yaw_delta(skel, hips_idx, cur_orient_warp_rad)
	_apply_skel_yaw_delta(skel, spine_idx, -cur_orient_warp_rad * 0.45)
	_apply_skel_yaw_delta(skel, chest_idx, -cur_orient_warp_rad * 0.35)
	_apply_skel_yaw_delta(skel, head_idx, -cur_orient_warp_rad * 0.20)
	return cur_stride_scale


static func _apply_skel_yaw_delta(skel: Skeleton3D, bone_idx: int, yaw_rad: float) -> void:
	if bone_idx < 0 or absf(yaw_rad) < 1e-5:
		return
	var q_world := Quaternion(Vector3.UP, yaw_rad)
	var parent_idx: int = skel.get_bone_parent(bone_idx)
	var p_gq: Quaternion = skel.get_bone_global_pose(parent_idx).basis.get_rotation_quaternion() if parent_idx >= 0 else Quaternion.IDENTITY
	var cur_gq: Quaternion = skel.get_bone_global_pose(bone_idx).basis.get_rotation_quaternion()
	var new_gq: Quaternion = (q_world * cur_gq).normalized()
	skel.set_bone_pose_rotation(bone_idx, (p_gq.inverse() * new_gq).normalized())
