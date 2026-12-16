class_name MotionKernel
extends RefCounted

## Kinetic Crucible v2.1 — High-Performance Motion Matching & IK Math Kernel
## =========================================================================
## Isolated computational core behind a clean static facade so Phase 1 runs in
## pure zero-toolchain GDScript (< 0.9 ms CPU for Hero + 10 enemies on Iris Xe)
## while supporting a seamless drop-in C++ GDExtension upgrade later without
## touching any gameplay, rig, or caller code.

const FEAT_DIM := 27
const LN2_4 := 2.772588722239781  # 4.0 * ln(2.0) for exact critically damped halflife
const EPS := 1e-6


# ==============================================================================
# 1. EXACT CRITICALLY DAMPED SPRING-DAMPER & ROTATIONAL TANGENT MATH
#    (Daniel Holden "Spring-It-On" — unconditionally stable at ANY dt!)
# ==============================================================================

static func halflife_to_damping(halflife: float) -> float:
	return LN2_4 / maxf(halflife, 1e-4)


static func fast_neg_exp(x: float) -> float:
	# Exact exp(-x) is fast in Godot 4 C++ math; clamp to prevent underflow
	return exp(-clampf(x, 0.0, 40.0))


static func decay_spring_damper_exact_f(x: float, v: float, halflife: float, dt: float) -> Vector2:
	# Decays scalar offset (x, v) smoothly toward (0, 0) with zero overshoot!
	if dt <= 0.0:
		return Vector2(x, v)
	var y: float = (LN2_4 * 0.5) / maxf(halflife, 1e-4)
	var j1: float = v + x * y
	var eydt: float = exp(-minf(y * dt, 40.0))
	return Vector2(
		eydt * (x + j1 * dt),
		eydt * (v - j1 * y * dt)
	)


static func decay_spring_damper_exact_v3(x: Vector3, v: Vector3, halflife: float, dt: float, out_xv: Array) -> void:
	# Writes [new_x, new_v] into pre-allocated 2-element out_xv to avoid GC churn.
	if dt <= 0.0:
		out_xv[0] = x
		out_xv[1] = v
		return
	var y: float = (LN2_4 * 0.5) / maxf(halflife, 1e-4)
	var j1: Vector3 = v + x * y
	var eydt: float = exp(-minf(y * dt, 40.0))
	out_xv[0] = (x + j1 * dt) * eydt
	out_xv[1] = (v - j1 * (y * dt)) * eydt


static func track_spring_damper_exact_v3(x: Vector3, v: Vector3, x_goal: Vector3, v_goal: Vector3, halflife: float, dt: float, out_xv: Array) -> void:
	# Tracks moving target (x_goal, v_goal) smoothly with exact critically damped response!
	if dt <= 0.0:
		out_xv[0] = x
		out_xv[1] = v
		return
	var y: float = (LN2_4 * 0.5) / maxf(halflife, 1e-4)
	var c: Vector3 = x_goal + (v_goal / maxf(y, 1e-4))
	var j0: Vector3 = x - c
	var j1: Vector3 = v + j0 * y
	var eydt: float = exp(-minf(y * dt, 40.0))
	out_xv[0] = eydt * (j0 + j1 * dt) + c
	out_xv[1] = eydt * (v - j1 * (y * dt))


static func simple_spring_damper_exact_v3(x: Vector3, v: Vector3, x_goal: Vector3, halflife: float, dt: float, out_xv: Array) -> void:
	if dt <= 0.0:
		out_xv[0] = x
		out_xv[1] = v
		return
	var y: float = (LN2_4 * 0.5) / maxf(halflife, 1e-4)
	var j0: Vector3 = x - x_goal
	var j1: Vector3 = v + j0 * y
	var eydt: float = exp(-minf(y * dt, 40.0))
	out_xv[0] = eydt * (j0 + j1 * dt) + x_goal
	out_xv[1] = eydt * (v - j1 * (y * dt))


static func quat_abs(q: Quaternion) -> Quaternion:
	return -q if q.w < 0.0 else q


static func quat_to_scaled_angle_axis(q_in: Quaternion) -> Vector3:
	# Maps unit quaternion into shortest-arc tangent vector (theta * axis) in [-pi, pi].
	var q: Quaternion = q_in.normalized()
	if q.w < 0.0:
		q = -q
	var sin_half: float = sqrt(q.x * q.x + q.y * q.y + q.z * q.z)
	if sin_half < 1e-5:
		return Vector3(q.x, q.y, q.z) * 2.0
	var angle: float = 2.0 * atan2(sin_half, clampf(q.w, -1.0, 1.0))
	var inv_s: float = angle / sin_half
	return Vector3(q.x * inv_s, q.y * inv_s, q.z * inv_s)


static func scaled_angle_axis_to_quat(v: Vector3) -> Quaternion:
	var angle_sq: float = v.length_squared()
	if angle_sq < 1e-10:
		return Quaternion(v.x * 0.5, v.y * 0.5, v.z * 0.5, 1.0).normalized()
	var angle: float = sqrt(angle_sq)
	var half: float = angle * 0.5
	var s: float = sin(half) / angle
	return Quaternion(v.x * s, v.y * s, v.z * s, cos(half)).normalized()


# ==============================================================================
# 2. HIERARCHICAL 2-LEVEL AABB BVH-PRUNED MOTION MATCHING SEARCH
# ==============================================================================

static func query_best_frame(
	query_feat: PackedFloat32Array,
	features: PackedFloat32Array,
	searchable: PackedByteArray,
	chunk_ranges: PackedInt32Array,
	chunk_min: PackedFloat32Array,
	chunk_max: PackedFloat32Array,
	subchunk_ranges: PackedInt32Array,
	subchunk_min: PackedFloat32Array,
	subchunk_max: PackedFloat32Array,
	chunk_start: int,
	chunk_end: int,
	cur_frame: int,
	cur_cost_bias: float = -0.08,
	frame_stride: int = 1,
	cur_cost_mult: float = 1.0
) -> Dictionary:
	## Fully-inlined 2-level AABB branch-and-bound nearest-neighbor search in 27-D feature space.
	## Eliminates all inner-loop GDScript function-call / Variant-boxing overhead while preserving
	## exact brute-force equivalence (frame_stride=1) and ultra-fast LOD crowd search (frame_stride=2)!
	var best_idx: int = -1
	var best_cost: float = INF
	var chunks_tested: int = 0
	var chunks_pruned: int = 0
	var frames_tested: int = 0

	var q0: float = query_feat[0];   var q1: float = query_feat[1];   var q2: float = query_feat[2]
	var q3: float = query_feat[3];   var q4: float = query_feat[4];   var q5: float = query_feat[5]
	var q6: float = query_feat[6];   var q7: float = query_feat[7];   var q8: float = query_feat[8]
	var q9: float = query_feat[9];   var q10: float = query_feat[10]; var q11: float = query_feat[11]
	var q12: float = query_feat[12]; var q13: float = query_feat[13]; var q14: float = query_feat[14]
	var q15: float = query_feat[15]; var q16: float = query_feat[16]; var q17: float = query_feat[17]
	var q18: float = query_feat[18]; var q19: float = query_feat[19]; var q20: float = query_feat[20]
	var q21: float = query_feat[21]; var q22: float = query_feat[22]; var q23: float = query_feat[23]
	var q24: float = query_feat[24]; var q25: float = query_feat[25]; var q26: float = query_feat[26]

	var d: float
	var s: float
	var lo: float
	var hi: float

	# Seed tight upper bound immediately with cur_frame (or middle of slice if no cur_frame) so chunk 0 prunes hard!
	if cur_frame >= 0 and cur_frame < searchable.size() and searchable[cur_frame] != 0:
		var fb0: int = cur_frame * FEAT_DIM
		s = 0.0
		d = features[fb0] - q0; s += d * d; d = features[fb0 + 1] - q1; s += d * d
		d = features[fb0 + 2] - q2; s += d * d; d = features[fb0 + 3] - q3; s += d * d
		d = features[fb0 + 4] - q4; s += d * d; d = features[fb0 + 5] - q5; s += d * d
		d = features[fb0 + 6] - q6; s += d * d; d = features[fb0 + 7] - q7; s += d * d
		d = features[fb0 + 8] - q8; s += d * d; d = features[fb0 + 9] - q9; s += d * d
		d = features[fb0 + 10] - q10; s += d * d; d = features[fb0 + 11] - q11; s += d * d
		d = features[fb0 + 12] - q12; s += d * d; d = features[fb0 + 13] - q13; s += d * d
		d = features[fb0 + 14] - q14; s += d * d; d = features[fb0 + 15] - q15; s += d * d
		d = features[fb0 + 16] - q16; s += d * d; d = features[fb0 + 17] - q17; s += d * d
		d = features[fb0 + 18] - q18; s += d * d; d = features[fb0 + 19] - q19; s += d * d
		d = features[fb0 + 20] - q20; s += d * d; d = features[fb0 + 21] - q21; s += d * d
		d = features[fb0 + 22] - q22; s += d * d; d = features[fb0 + 23] - q23; s += d * d
		d = features[fb0 + 24] - q24; s += d * d; d = features[fb0 + 25] - q25; s += d * d
		d = features[fb0 + 26] - q26; s += d * d
		best_idx = cur_frame
		best_cost = maxf(0.0, s * cur_cost_mult + cur_cost_bias)
		frames_tested = 1

	# Fast 10-probe upper-bound seeder across the style slice (~10 us!) so Chunk 0 prunes aggressively!
	var n_chunks_span: int = chunk_end - chunk_start
	if n_chunks_span > 4:
		var p_step: int = maxi(1, n_chunks_span / 10)
		var pci: int = chunk_start
		while pci < chunk_end:
			var pfi: int = chunk_ranges[pci * 4]
			if searchable[pfi] != 0:
				var pfb: int = pfi * FEAT_DIM
				d = features[pfb + 4] - q4; s = d * d
				d = features[pfb + 5] - q5; s += d * d
				d = features[pfb + 10] - q10; s += d * d
				d = features[pfb + 11] - q11; s += d * d
				d = features[pfb + 24] - q24; s += d * d
				d = features[pfb + 26] - q26; s += d * d
				if s < best_cost:
					d = features[pfb + 2] - q2; s += d * d; d = features[pfb + 3] - q3; s += d * d
					d = features[pfb + 8] - q8; s += d * d; d = features[pfb + 9] - q9; s += d * d
					d = features[pfb] - q0; s += d * d; d = features[pfb + 1] - q1; s += d * d
					d = features[pfb + 6] - q6; s += d * d; d = features[pfb + 7] - q7; s += d * d
					d = features[pfb + 12] - q12; s += d * d; d = features[pfb + 13] - q13; s += d * d
					d = features[pfb + 14] - q14; s += d * d; d = features[pfb + 15] - q15; s += d * d
					d = features[pfb + 16] - q16; s += d * d; d = features[pfb + 17] - q17; s += d * d
					d = features[pfb + 18] - q18; s += d * d; d = features[pfb + 19] - q19; s += d * d
					d = features[pfb + 20] - q20; s += d * d; d = features[pfb + 21] - q21; s += d * d
					d = features[pfb + 22] - q22; s += d * d; d = features[pfb + 23] - q23; s += d * d
					d = features[pfb + 25] - q25; s += d * d
					if s < best_cost:
						best_cost = s
						best_idx = pfi
			pci += p_step

	var f_step: int = maxi(1, frame_stride)

	for ci in range(chunk_start, chunk_end):
		chunks_tested += 1
		var cb: int = ci * FEAT_DIM
		# Inline Chunk AABB lower bound: test highest-variance dims (future pos +0.60/+0.40s, dir +0.60s, hips vel) FIRST!
		s = 0.0
		lo = chunk_min[cb + 4]; hi = chunk_max[cb + 4]; d = (lo - q4) if q4 < lo else ((q4 - hi) if q4 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 5]; hi = chunk_max[cb + 5]; d = (lo - q5) if q5 < lo else ((q5 - hi) if q5 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 10]; hi = chunk_max[cb + 10]; d = (lo - q10) if q10 < lo else ((q10 - hi) if q10 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 11]; hi = chunk_max[cb + 11]; d = (lo - q11) if q11 < lo else ((q11 - hi) if q11 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 24]; hi = chunk_max[cb + 24]; d = (lo - q24) if q24 < lo else ((q24 - hi) if q24 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 26]; hi = chunk_max[cb + 26]; d = (lo - q26) if q26 < lo else ((q26 - hi) if q26 > hi else 0.0); s += d * d
		if s >= best_cost:
			chunks_pruned += 1; continue
		lo = chunk_min[cb + 2]; hi = chunk_max[cb + 2]; d = (lo - q2) if q2 < lo else ((q2 - hi) if q2 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 3]; hi = chunk_max[cb + 3]; d = (lo - q3) if q3 < lo else ((q3 - hi) if q3 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 8]; hi = chunk_max[cb + 8]; d = (lo - q8) if q8 < lo else ((q8 - hi) if q8 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 9]; hi = chunk_max[cb + 9]; d = (lo - q9) if q9 < lo else ((q9 - hi) if q9 > hi else 0.0); s += d * d
		lo = chunk_min[cb]; hi = chunk_max[cb]; d = (lo - q0) if q0 < lo else ((q0 - hi) if q0 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 1]; hi = chunk_max[cb + 1]; d = (lo - q1) if q1 < lo else ((q1 - hi) if q1 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 6]; hi = chunk_max[cb + 6]; d = (lo - q6) if q6 < lo else ((q6 - hi) if q6 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 7]; hi = chunk_max[cb + 7]; d = (lo - q7) if q7 < lo else ((q7 - hi) if q7 > hi else 0.0); s += d * d
		if s >= best_cost:
			chunks_pruned += 1; continue
		lo = chunk_min[cb + 12]; hi = chunk_max[cb + 12]; d = (lo - q12) if q12 < lo else ((q12 - hi) if q12 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 13]; hi = chunk_max[cb + 13]; d = (lo - q13) if q13 < lo else ((q13 - hi) if q13 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 14]; hi = chunk_max[cb + 14]; d = (lo - q14) if q14 < lo else ((q14 - hi) if q14 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 15]; hi = chunk_max[cb + 15]; d = (lo - q15) if q15 < lo else ((q15 - hi) if q15 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 16]; hi = chunk_max[cb + 16]; d = (lo - q16) if q16 < lo else ((q16 - hi) if q16 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 17]; hi = chunk_max[cb + 17]; d = (lo - q17) if q17 < lo else ((q17 - hi) if q17 > hi else 0.0); s += d * d
		if s >= best_cost:
			chunks_pruned += 1; continue
		lo = chunk_min[cb + 18]; hi = chunk_max[cb + 18]; d = (lo - q18) if q18 < lo else ((q18 - hi) if q18 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 19]; hi = chunk_max[cb + 19]; d = (lo - q19) if q19 < lo else ((q19 - hi) if q19 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 20]; hi = chunk_max[cb + 20]; d = (lo - q20) if q20 < lo else ((q20 - hi) if q20 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 21]; hi = chunk_max[cb + 21]; d = (lo - q21) if q21 < lo else ((q21 - hi) if q21 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 22]; hi = chunk_max[cb + 22]; d = (lo - q22) if q22 < lo else ((q22 - hi) if q22 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 23]; hi = chunk_max[cb + 23]; d = (lo - q23) if q23 < lo else ((q23 - hi) if q23 > hi else 0.0); s += d * d
		lo = chunk_min[cb + 25]; hi = chunk_max[cb + 25]; d = (lo - q25) if q25 < lo else ((q25 - hi) if q25 > hi else 0.0); s += d * d
		if s >= best_cost:
			chunks_pruned += 1; continue

		var cr_base: int = ci * 4
		var sc_start: int = chunk_ranges[cr_base + 2]
		var sc_end: int = chunk_ranges[cr_base + 3]

		for sci in range(sc_start, sc_end):
			var scb: int = sci * FEAT_DIM
			s = 0.0
			lo = subchunk_min[scb + 4]; hi = subchunk_max[scb + 4]; d = (lo - q4) if q4 < lo else ((q4 - hi) if q4 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 5]; hi = subchunk_max[scb + 5]; d = (lo - q5) if q5 < lo else ((q5 - hi) if q5 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 10]; hi = subchunk_max[scb + 10]; d = (lo - q10) if q10 < lo else ((q10 - hi) if q10 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 11]; hi = subchunk_max[scb + 11]; d = (lo - q11) if q11 < lo else ((q11 - hi) if q11 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 24]; hi = subchunk_max[scb + 24]; d = (lo - q24) if q24 < lo else ((q24 - hi) if q24 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 26]; hi = subchunk_max[scb + 26]; d = (lo - q26) if q26 < lo else ((q26 - hi) if q26 > hi else 0.0); s += d * d
			if s >= best_cost: continue
			lo = subchunk_min[scb + 2]; hi = subchunk_max[scb + 2]; d = (lo - q2) if q2 < lo else ((q2 - hi) if q2 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 3]; hi = subchunk_max[scb + 3]; d = (lo - q3) if q3 < lo else ((q3 - hi) if q3 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 8]; hi = subchunk_max[scb + 8]; d = (lo - q8) if q8 < lo else ((q8 - hi) if q8 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 9]; hi = subchunk_max[scb + 9]; d = (lo - q9) if q9 < lo else ((q9 - hi) if q9 > hi else 0.0); s += d * d
			lo = subchunk_min[scb]; hi = subchunk_max[scb]; d = (lo - q0) if q0 < lo else ((q0 - hi) if q0 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 1]; hi = subchunk_max[scb + 1]; d = (lo - q1) if q1 < lo else ((q1 - hi) if q1 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 6]; hi = subchunk_max[scb + 6]; d = (lo - q6) if q6 < lo else ((q6 - hi) if q6 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 7]; hi = subchunk_max[scb + 7]; d = (lo - q7) if q7 < lo else ((q7 - hi) if q7 > hi else 0.0); s += d * d
			if s >= best_cost: continue
			lo = subchunk_min[scb + 12]; hi = subchunk_max[scb + 12]; d = (lo - q12) if q12 < lo else ((q12 - hi) if q12 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 13]; hi = subchunk_max[scb + 13]; d = (lo - q13) if q13 < lo else ((q13 - hi) if q13 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 14]; hi = subchunk_max[scb + 14]; d = (lo - q14) if q14 < lo else ((q14 - hi) if q14 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 15]; hi = subchunk_max[scb + 15]; d = (lo - q15) if q15 < lo else ((q15 - hi) if q15 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 16]; hi = subchunk_max[scb + 16]; d = (lo - q16) if q16 < lo else ((q16 - hi) if q16 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 17]; hi = subchunk_max[scb + 17]; d = (lo - q17) if q17 < lo else ((q17 - hi) if q17 > hi else 0.0); s += d * d
			if s >= best_cost: continue
			lo = subchunk_min[scb + 18]; hi = subchunk_max[scb + 18]; d = (lo - q18) if q18 < lo else ((q18 - hi) if q18 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 19]; hi = subchunk_max[scb + 19]; d = (lo - q19) if q19 < lo else ((q19 - hi) if q19 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 20]; hi = subchunk_max[scb + 20]; d = (lo - q20) if q20 < lo else ((q20 - hi) if q20 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 21]; hi = subchunk_max[scb + 21]; d = (lo - q21) if q21 < lo else ((q21 - hi) if q21 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 22]; hi = subchunk_max[scb + 22]; d = (lo - q22) if q22 < lo else ((q22 - hi) if q22 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 23]; hi = subchunk_max[scb + 23]; d = (lo - q23) if q23 < lo else ((q23 - hi) if q23 > hi else 0.0); s += d * d
			lo = subchunk_min[scb + 25]; hi = subchunk_max[scb + 25]; d = (lo - q25) if q25 < lo else ((q25 - hi) if q25 > hi else 0.0); s += d * d
			if s >= best_cost: continue

			var sr_base: int = sci * 2
			var f_start: int = subchunk_ranges[sr_base]
			var f_end: int = subchunk_ranges[sr_base + 1]
			var fi: int = f_start
			while fi < f_end:
				if searchable[fi] != 0:
					frames_tested += 1
					var fb: int = fi * FEAT_DIM
					d = features[fb + 4] - q4; s = d * d
					d = features[fb + 5] - q5; s += d * d
					d = features[fb + 10] - q10; s += d * d
					d = features[fb + 11] - q11; s += d * d
					d = features[fb + 24] - q24; s += d * d
					d = features[fb + 26] - q26; s += d * d
					if s < best_cost:
						d = features[fb + 2] - q2; s += d * d
						d = features[fb + 3] - q3; s += d * d
						d = features[fb + 8] - q8; s += d * d
						d = features[fb + 9] - q9; s += d * d
						d = features[fb] - q0; s += d * d
						d = features[fb + 1] - q1; s += d * d
						d = features[fb + 6] - q6; s += d * d
						d = features[fb + 7] - q7; s += d * d
						if s < best_cost:
							d = features[fb + 12] - q12; s += d * d
							d = features[fb + 13] - q13; s += d * d
							d = features[fb + 14] - q14; s += d * d
							d = features[fb + 15] - q15; s += d * d
							d = features[fb + 16] - q16; s += d * d
							d = features[fb + 17] - q17; s += d * d
							if s < best_cost:
								d = features[fb + 18] - q18; s += d * d
								d = features[fb + 19] - q19; s += d * d
								d = features[fb + 20] - q20; s += d * d
								d = features[fb + 21] - q21; s += d * d
								d = features[fb + 22] - q22; s += d * d
								d = features[fb + 23] - q23; s += d * d
								d = features[fb + 25] - q25; s += d * d
								if fi == cur_frame:
									s = maxf(0.0, s + cur_cost_bias)
								if s < best_cost:
									best_cost = s
									best_idx = fi
				fi += f_step

	return {
		"frame_idx": best_idx,
		"cost": best_cost,
		"chunks_tested": chunks_tested,
		"chunks_pruned": chunks_pruned,
		"frames_tested": frames_tested,
	}


# ==============================================================================
# 3. ANALYTICAL 2-BONE LAW-OF-COSINES IK SOLVER (ZERO KNEE/ELBOW POP!)
# ==============================================================================

static func solve_two_bone_ik_skeleton(
	skel: Skeleton3D,
	root_idx: int,
	mid_idx: int,
	end_idx: int,
	target_skel_pos: Vector3,
	pole_hint_dir: Vector3,
	weight: float = 1.0,
	soft_max_ratio: float = 0.992
) -> float:
	## Exact analytical Law-of-Cosines 2-bone IK directly in Skeleton3D space.
	## Preserves bone pose scales 100% and smoothly clamps extension at 0.992*(L1+L2)
	## to prevent straight-knee hyperextension snaps. Returns remaining end error (m).
	if skel == null or root_idx < 0 or mid_idx < 0 or end_idx < 0 or weight <= 0.001:
		return 0.0

	var t_root: Transform3D = skel.get_bone_global_pose(root_idx)
	var t_mid: Transform3D = skel.get_bone_global_pose(mid_idx)
	var t_end: Transform3D = skel.get_bone_global_pose(end_idx)

	var a: Vector3 = t_root.origin
	var b: Vector3 = t_mid.origin
	var c: Vector3 = t_end.origin
	var target: Vector3 = c.lerp(target_skel_pos, clampf(weight, 0.0, 1.0))

	var ab: Vector3 = b - a
	var bc: Vector3 = c - b
	var ac: Vector3 = c - a
	var at: Vector3 = target - a

	var len_ab: float = ab.length()
	var len_bc: float = bc.length()
	if len_ab < 1e-4 or len_bc < 1e-4:
		return 0.0

	var len_ac: float = ac.length()
	var max_reach: float = (len_ab + len_bc) * soft_max_ratio
	var min_reach: float = maxf(absf(len_ab - len_bc) + 0.015, 0.05)
	var len_at: float = clampf(at.length(), min_reach, max_reach)
	if len_at < 1e-4 or len_ac < 1e-4:
		return 0.0

	var ac_n: Vector3 = ac / len_ac
	var at_n: Vector3 = at / maxf(at.length(), 1e-5)

	# 1. Exact singularity-free triangle bend axis:
	#    When the limb is near-straight (e.g. resting idle arms), raw (ab x bc) is tiny/noisy and used to snap
	#    discontinuously at len_sq == 1e-5 (causing 40+ deg 1-frame elbow/orb teleports!).
	#    Smoothly C2-blend from anatomical (pole_hint x ac_n) into (ab x bc) only once bend is clearly real & well-aligned!
	var raw_cross: Vector3 = ab.cross(bc)
	var raw_len: float = raw_cross.length()
	var hint_axis: Vector3 = pole_hint_dir.cross(ac_n) if pole_hint_dir.length_squared() > 1e-4 else Vector3.ZERO
	var bend_axis: Vector3
	if hint_axis.length_squared() > 1e-6:
		var hint_n: Vector3 = hint_axis.normalized()
		if raw_len > 1e-5:
			var raw_n: Vector3 = raw_cross / raw_len
			var bend_t0: float = clampf((raw_len - 0.008) / 0.018, 0.0, 1.0)
			var bend_s0: float = bend_t0 * bend_t0 * (3.0 - 2.0 * bend_t0)
			var hemi_t0: float = clampf((raw_n.dot(hint_n) - 0.10) / 0.35, 0.0, 1.0)
			var hemi_s0: float = hemi_t0 * hemi_t0 * (3.0 - 2.0 * hemi_t0)
			var blended_ax: Vector3 = hint_n.lerp(raw_n, bend_s0 * hemi_s0)
			bend_axis = blended_ax.normalized() if blended_ax.length_squared() > 1e-6 else hint_n
		else:
			bend_axis = hint_n
	elif raw_len > 1e-5:
		bend_axis = raw_cross / raw_len
	else:
		bend_axis = Vector3.RIGHT

	# 2. Law of Cosines: interior angles at root (A) and mid (B) for current vs target distances
	var cos_a_cur: float = clampf((len_ab * len_ab + len_ac * len_ac - len_bc * len_bc) / (2.0 * len_ab * len_ac), -1.0, 1.0)
	var cos_b_cur: float = clampf((len_ab * len_ab + len_bc * len_bc - len_ac * len_ac) / (2.0 * len_ab * len_bc), -1.0, 1.0)
	var cos_a_des: float = clampf((len_ab * len_ab + len_at * len_at - len_bc * len_bc) / (2.0 * len_ab * len_at), -1.0, 1.0)
	var cos_b_des: float = clampf((len_ab * len_ab + len_bc * len_bc - len_at * len_at) / (2.0 * len_ab * len_bc), -1.0, 1.0)

	var d_ang_a: float = acos(cos_a_des) - acos(cos_a_cur)
	var d_ang_b: float = acos(cos_b_des) - acos(cos_b_cur)

	# 3. Swing root -> target line + apply exact Law-of-Cosines interior triangle deltas in skeleton space
	var q_swing := Quaternion(ac_n, at_n)
	var q_root_delta: Quaternion = (q_swing * Quaternion(bend_axis, -d_ang_a)).normalized()
	var bend_axis_post: Vector3 = (q_swing * bend_axis).normalized()
	var q_mid_post_delta: Quaternion = Quaternion(bend_axis_post, -d_ang_b).normalized()

	# 4. Convert skeleton-space deltas cleanly into bone-local pose rotations (preserving bone scales!)
	var root_parent: int = skel.get_bone_parent(root_idx)
	var p_root_q: Quaternion = skel.get_bone_global_pose(root_parent).basis.get_rotation_quaternion() if root_parent >= 0 else Quaternion.IDENTITY
	var cur_root_gq: Quaternion = t_root.basis.get_rotation_quaternion()
	var new_root_gq: Quaternion = (q_root_delta * cur_root_gq).normalized()
	var new_root_lq: Quaternion = (p_root_q.inverse() * new_root_gq).normalized()
	skel.set_bone_pose_rotation(root_idx, new_root_lq)

	var cur_mid_gq: Quaternion = t_mid.basis.get_rotation_quaternion()
	var new_mid_gq: Quaternion = (q_mid_post_delta * q_root_delta * cur_mid_gq).normalized()
	var new_mid_lq: Quaternion = (new_root_gq.inverse() * new_mid_gq).normalized()
	skel.set_bone_pose_rotation(mid_idx, new_mid_lq)

	# Smooth anatomical pole-plane tracking (ONLY when limb has a clear athletic bend > 5.5 cm off chord,
	# so straight standing legs NEVER jitter or snap!):
	#   - Strong backward bend (dot < -0.55): full chord-twist rescue.
	#   - Moderate outward knee/elbow splay (dot < 0.985): blend 62% toward anatomical sagittal pole plane
	#     so running knees pump straight forward instead of splaying outward into a wide cowboy waddle!
	if pole_hint_dir.length_squared() > 1e-4:
		var b_after: Vector3 = skel.get_bone_global_pose(mid_idx).origin
		var c_after: Vector3 = skel.get_bone_global_pose(end_idx).origin
		var chord: Vector3 = c_after - a
		if chord.length_squared() > 1e-4:
			var at_dir: Vector3 = chord.normalized()
			var cur_pole: Vector3 = (b_after - a) - at_dir * (b_after - a).dot(at_dir)
			var des_pole: Vector3 = pole_hint_dir - at_dir * pole_hint_dir.dot(at_dir)
			var bend_mag: float = cur_pole.length()
			if bend_mag > 0.045 and des_pole.length_squared() > 1e-4:
				var cp_n: Vector3 = cur_pole / bend_mag
				var dp_n: Vector3 = des_pole.normalized()
				var d_pole: float = cp_n.dot(dp_n)
				# Smooth C2 Hermite ramp on BOTH bend magnitude & backward-bend severity (ZERO frame-to-frame elbow/knee pops!)
				var bend_t: float = clampf((bend_mag - 0.045) / 0.095, 0.0, 1.0)
				var bend_s: float = bend_t * bend_t * (3.0 - 2.0 * bend_t)
				var back_t: float = clampf((-0.25 - d_pole) / 0.45, 0.0, 1.0)
				var back_s: float = back_t * back_t * (3.0 - 2.0 * back_t)
				var splay_t: float = clampf((0.995 - d_pole) / 0.035, 0.0, 1.0)
				var splay_s: float = splay_t * splay_t * (3.0 - 2.0 * splay_t)
				var pole_w: float = bend_s * splay_s * lerpf(0.68, 1.0, back_s)
				if pole_w > 0.002:
					var q_pole: Quaternion = Quaternion.IDENTITY.slerp(Quaternion(cp_n, dp_n), pole_w).normalized()
					var fixed_root_gq: Quaternion = (q_pole * new_root_gq).normalized()
					skel.set_bone_pose_rotation(root_idx, (p_root_q.inverse() * fixed_root_gq).normalized())
					# Mid local rotation relative to root stays invariant under pure chord twist!

	var final_end: Vector3 = skel.get_bone_global_pose(end_idx).origin
	return final_end.distance_to(target)
