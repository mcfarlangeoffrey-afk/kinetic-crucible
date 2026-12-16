class_name Inertializer
extends RefCounted

## Kinetic Crucible v2.1 — Exact C1 Critically-Damped Spring Inertializer
## ======================================================================
## Performs instantaneous zero-latency transitions between ANY two poses
## (Motion Matching frame jumps, Frame-1 combat interrupts, combat-to-locomotion
## recoveries, style shifts) by absorbing both pose and velocity discontinuities
## into per-bone critically damped spring offsets that decay smoothly to zero.
##
## Guarantees:
##   - C1 velocity continuity (zero snaps, zero linear-crossfade foot crossing)
##   - Safe under rapid repeated interrupts (absorbs stacked discontinuities)
##   - Never modifies bone scales (preserves gender silhouettes & ribcage breath)

const NUM_BONES := MotionDatabase.NUM_BONES

var initialized: bool = false
var active_halflife: float = 0.12
var _offsets_active: bool = false

# Decaying inertial offsets (hips position + 18 bone tangent-space rotation vectors)
var off_hips_pos: Vector3 = Vector3.ZERO
var off_hips_vel: Vector3 = Vector3.ZERO
var off_rot: Array[Vector3] = []
var off_angvel: Array[Vector3] = []

# Output pose history (2-frame ring so velocities are computed LAZILY only on transitions -> 0 trig cost on steady frames!)
var prev_out_hips: Vector3 = Vector3.ZERO
var last_out_hips: Vector3 = Vector3.ZERO
var prev_out_rot: Array[Quaternion] = []
var last_out_rot: Array[Quaternion] = []
var last_step_dt: float = 0.0167

# Pre-allocated scratch buffer for zero-alloc spring decay
var _tmp_xv: Array = [Vector3.ZERO, Vector3.ZERO]


func _init() -> void:
	off_rot.resize(NUM_BONES)
	off_angvel.resize(NUM_BONES)
	prev_out_rot.resize(NUM_BONES)
	last_out_rot.resize(NUM_BONES)
	reset()


func reset() -> void:
	initialized = false
	_offsets_active = false
	off_hips_pos = Vector3.ZERO
	off_hips_vel = Vector3.ZERO
	prev_out_hips = Vector3.ZERO
	last_out_hips = Vector3.ZERO
	last_step_dt = 0.0167
	for i in range(NUM_BONES):
		off_rot[i] = Vector3.ZERO
		off_angvel[i] = Vector3.ZERO
		prev_out_rot[i] = Quaternion.IDENTITY
		last_out_rot[i] = Quaternion.IDENTITY


func seed_from_pose(hips_pos: Vector3, bone_rots: Array) -> void:
	reset()
	prev_out_hips = hips_pos
	last_out_hips = hips_pos
	for i in range(mini(NUM_BONES, bone_rots.size())):
		var q: Quaternion = (bone_rots[i] as Quaternion).normalized()
		prev_out_rot[i] = q
		last_out_rot[i] = q
	initialized = true


func trigger_transition(
	dst_hips: Vector3,
	dst_hips_vel: Vector3,
	dst_rots: Array,
	dst_angvels: Array,
	halflife: float = 0.12
) -> void:
	## Absorbs the exact pose + lazily-computed velocity delta between the last rendered
	## output pose and the incoming destination pose into decaying spring offsets.
	active_halflife = clampf(halflife, 0.035, 0.35)
	if not initialized:
		seed_from_pose(dst_hips, dst_rots)
		return

	var inv_dt: float = 1.0 / maxf(last_step_dt, 0.004)
	var cur_hips_vel: Vector3 = ((last_out_hips - prev_out_hips) * inv_dt).limit_length(8.0)

	# Hips position & linear velocity discontinuity
	off_hips_pos = last_out_hips - dst_hips
	off_hips_vel = (cur_hips_vel - dst_hips_vel).limit_length(6.5)

	# Per-bone rotational & angular velocity discontinuity in tangent space
	for i in range(NUM_BONES):
		var src_q: Quaternion = last_out_rot[i]
		var dst_q: Quaternion = (dst_rots[i] as Quaternion).normalized()
		var q_delta: Quaternion = (src_q * dst_q.inverse()).normalized()
		off_rot[i] = MotionKernel.quat_to_scaled_angle_axis(q_delta)
		var q_step: Quaternion = (src_q * prev_out_rot[i].inverse()).normalized()
		var src_av: Vector3 = (MotionKernel.quat_to_scaled_angle_axis(q_step) * inv_dt).limit_length(22.0)
		var d_av: Vector3 = dst_angvels[i] if i < dst_angvels.size() else Vector3.ZERO
		off_angvel[i] = (src_av - d_av).limit_length(18.0)
	_offsets_active = true


func step_and_apply(
	in_hips: Vector3,
	in_rots: Array,
	dt: float,
	out_hips_arr: Array,
	out_rots: Array
) -> void:
	## Decays active offsets over dt, applies them onto incoming (in_hips, in_rots),
	## writes inertialized pose into (out_hips_arr[0], out_rots[0..17]), and shifts the
	## 2-frame pose history ring (ZERO trig calls on steady frames!).
	var safe_dt: float = clampf(dt, 0.0, 0.08)
	if not initialized:
		seed_from_pose(in_hips, in_rots)
		out_hips_arr[0] = in_hips
		for i in range(NUM_BONES):
			out_rots[i] = last_out_rot[i]
		return

	if safe_dt > 0.001:
		last_step_dt = safe_dt

	if not _offsets_active:
		prev_out_hips = last_out_hips
		last_out_hips = in_hips
		out_hips_arr[0] = in_hips
		for i in range(NUM_BONES):
			var in_q: Quaternion = in_rots[i] as Quaternion
			prev_out_rot[i] = last_out_rot[i]
			last_out_rot[i] = in_q
			out_rots[i] = in_q
		return

	# 1. Decay hips offset
	MotionKernel.decay_spring_damper_exact_v3(off_hips_pos, off_hips_vel, active_halflife, safe_dt, _tmp_xv)
	off_hips_pos = _tmp_xv[0] as Vector3
	off_hips_vel = _tmp_xv[1] as Vector3
	var cur_hips: Vector3 = in_hips + off_hips_pos
	out_hips_arr[0] = cur_hips
	prev_out_hips = last_out_hips
	last_out_hips = cur_hips

	var any_energy: bool = (off_hips_pos.length_squared() > 1e-8 or off_hips_vel.length_squared() > 1e-6)

	# 2. Decay all 18 bone rotation offsets & compose onto incoming rotations
	for i in range(NUM_BONES):
		var r_v: Vector3 = off_rot[i]
		var w_v: Vector3 = off_angvel[i]
		var in_q: Quaternion = in_rots[i] as Quaternion
		var out_q: Quaternion = in_q
		if r_v.length_squared() > 1e-8 or w_v.length_squared() > 1e-6:
			MotionKernel.decay_spring_damper_exact_v3(r_v, w_v, active_halflife, safe_dt, _tmp_xv)
			r_v = _tmp_xv[0] as Vector3
			w_v = _tmp_xv[1] as Vector3
			off_rot[i] = r_v
			off_angvel[i] = w_v
			out_q = (MotionKernel.scaled_angle_axis_to_quat(r_v) * in_q).normalized()
			any_energy = true
		else:
			off_rot[i] = Vector3.ZERO
			off_angvel[i] = Vector3.ZERO

		prev_out_rot[i] = last_out_rot[i]
		last_out_rot[i] = out_q
		out_rots[i] = out_q

	if not any_energy:
		_offsets_active = false


func capture_external_pose(skel: Skeleton3D, bone_indices: PackedInt32Array, dt: float) -> void:
	## Keeps 2-frame history ring synchronized while AnimationPlayer owns a combat clip!
	if skel == null or bone_indices.size() < NUM_BONES:
		return
	var safe_dt: float = clampf(dt, 0.004, 0.08)
	last_step_dt = safe_dt
	var h_idx: int = bone_indices[0]
	var cur_h: Vector3 = skel.get_bone_pose_position(h_idx) if h_idx >= 0 else Vector3.ZERO
	if not initialized:
		prev_out_hips = cur_h
		last_out_hips = cur_h
		for i in range(NUM_BONES):
			var bi: int = bone_indices[i]
			var q0: Quaternion = skel.get_bone_pose_rotation(bi).normalized() if bi >= 0 else Quaternion.IDENTITY
			prev_out_rot[i] = q0
			last_out_rot[i] = q0
		initialized = true
		return

	prev_out_hips = last_out_hips
	last_out_hips = cur_h
	for i in range(NUM_BONES):
		var bi: int = bone_indices[i]
		if bi < 0:
			continue
		prev_out_rot[i] = last_out_rot[i]
		last_out_rot[i] = skel.get_bone_pose_rotation(bi).normalized()


func get_max_offset_deg() -> float:
	if not _offsets_active:
		return 0.0
	var max_r: float = 0.0
	for i in range(NUM_BONES):
		var l: float = off_rot[i].length()
		if l > max_r:
			max_r = l
	return rad_to_deg(max_r)
