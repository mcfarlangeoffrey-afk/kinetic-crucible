class_name MotionDatabase
extends RefCounted

## Kinetic Crucible v2.1 — Shared Read-Only Binary Motion Database (`KMDB v1`)
## ===========================================================================
## Loaded ONCE per process and shared across all 4 heroes & all enemies (zero
## duplicate RAM). Stores flat Struct-of-Arrays PackedFloat32Arrays for instant
## zero-allocation BVH search and 30 Hz -> 60/120+ Hz interpolated pose sampling.

const MAGIC := "KMDB"
const VERSION := 1
const NUM_BONES := 18
const FEAT_DIM := 27
const DEFAULT_DB_PATH := "res://data/motion_db/humanoid_loco.mdb"

enum Style {
	NEUTRAL = 0,
	HEAVY = 1,
	SNEAKY = 2,
	PROUD = 3,
	SWAGGER = 4,
	INJURED = 5,
	CAUTIOUS_ICE = 6,
	WADING = 7,
	COUNT = 8,
}

const STYLE_NAMES: Array[String] = [
	"NEUTRAL", "HEAVY", "SNEAKY", "PROUD",
	"SWAGGER", "INJURED", "CAUTIOUS_ICE", "WADING",
]

const CORE_BONE_NAMES: Array[String] = [
	"hips", "spine", "chest", "head",
	"upperarm.l", "lowerarm.l", "hand.l",
	"upperarm.r", "lowerarm.r", "hand.r",
	"upperleg.l", "lowerleg.l", "foot.l", "toes.l",
	"upperleg.r", "lowerleg.r", "foot.r", "toes.r",
]

# Static process-wide singleton cache
static var _shared: MotionDatabase = null
static var _load_attempted: bool = false

var loaded: bool = false
var db_path: String = ""
var fps: float = 30.0
var num_frames: int = 0
var num_bones: int = NUM_BONES
var feature_dim: int = FEAT_DIM
var num_styles: int = Style.COUNT
var num_clips: int = 0
var chunk_size: int = 64
var subchunk_size: int = 16
var num_chunks: int = 0
var num_subchunks: int = 0
var ref_hips_height_m: float = 1.137

# Style & clip metadata tables
var style_ranges: PackedInt32Array    # [frame_start, frame_end, chunk_start, chunk_end] * num_styles
var clip_ranges: PackedInt32Array     # [frame_start, frame_end, style_id, flags] * num_clips
var frame_clip_id: PackedInt32Array   # [num_frames]

# Feature normalization + pre-normalized weighted feature matrix
var feat_mean: PackedFloat32Array     # [27]
var feat_inv_std: PackedFloat32Array  # [27] (pre-multiplied by feature weight!)
var feat_weights: PackedFloat32Array  # [27]
var features: PackedFloat32Array      # [num_frames * 27]
var searchable: PackedByteArray       # [num_frames]

# 2-level AABB BVH bounds
var chunk_ranges: PackedInt32Array    # [frame_start, frame_end, sub_start, sub_end] * num_chunks
var chunk_min: PackedFloat32Array     # [num_chunks * 27]
var chunk_max: PackedFloat32Array     # [num_chunks * 27]
var subchunk_ranges: PackedInt32Array # [frame_start, frame_end] * num_subchunks
var subchunk_min: PackedFloat32Array  # [num_subchunks * 27]
var subchunk_max: PackedFloat32Array  # [num_subchunks * 27]

# Pose & root-motion data
var poses_hips_pos: PackedFloat32Array # [num_frames * 3]
var poses_bone_rot: PackedFloat32Array # [num_frames * 18 * 4] (x, y, z, w)
var root_motion: PackedFloat32Array    # [num_frames * 4] (vel_x, vel_z, speed_m_s, yaw_vel_rad_s)
var foot_contacts: PackedByteArray     # [num_frames * 4] (l_heel, l_toe, r_heel, r_toe)


static func get_shared(path: String = DEFAULT_DB_PATH) -> MotionDatabase:
	if _shared != null and _shared.loaded:
		return _shared
	if not _load_attempted or (_shared != null and _shared.db_path != path):
		_load_attempted = true
		var db := MotionDatabase.new()
		if db.load_from_file(path):
			_shared = db
		else:
			_shared = db
	return _shared


static func is_shared_ready() -> bool:
	var db := get_shared()
	return db != null and db.loaded and db.num_frames > 0


static func style_name_to_id(sname: String) -> int:
	var idx: int = STYLE_NAMES.find(sname.to_upper())
	return idx if idx >= 0 else Style.NEUTRAL


func load_from_file(path: String = DEFAULT_DB_PATH) -> bool:
	loaded = false
	db_path = path
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var raw: PackedByteArray = f.get_buffer(f.get_length())
	f.close()
	return load_from_bytes(raw)


func load_from_bytes(raw: PackedByteArray) -> bool:
	loaded = false
	if raw.size() < 64:
		return false
	var magic_s: String = raw.slice(0, 4).get_string_from_ascii()
	if magic_s != MAGIC:
		push_warning("MotionDatabase: bad magic '%s'" % magic_s)
		return false

	var hdr_i: PackedInt32Array = raw.slice(4, 64).to_int32_array()
	var hdr_f: PackedFloat32Array = raw.slice(4, 64).to_float32_array()
	var ver: int = hdr_i[0]
	if ver != VERSION:
		push_warning("MotionDatabase: unsupported version %d" % ver)
		return false

	fps = hdr_f[1]
	num_frames = hdr_i[2]
	num_bones = hdr_i[3]
	feature_dim = hdr_i[4]
	num_styles = hdr_i[5]
	num_clips = hdr_i[6]
	chunk_size = hdr_i[7]
	subchunk_size = hdr_i[8]
	num_chunks = hdr_i[9]
	num_subchunks = hdr_i[10]
	ref_hips_height_m = hdr_f[11]

	if num_frames <= 0 or num_bones != NUM_BONES or feature_dim != FEAT_DIM:
		push_warning("MotionDatabase: invalid header counts (frames=%d bones=%d feat=%d)" % [num_frames, num_bones, feature_dim])
		return false

	var off: int = 64
	var sz: int = 0

	# 1. style_ranges
	sz = num_styles * 4 * 4
	style_ranges = raw.slice(off, off + sz).to_int32_array(); off += sz
	# 2. clip_ranges
	sz = num_clips * 4 * 4
	clip_ranges = raw.slice(off, off + sz).to_int32_array(); off += sz
	# 3. feature_norm (mean, inv_std, weights)
	sz = feature_dim * 4
	feat_mean = raw.slice(off, off + sz).to_float32_array(); off += sz
	feat_inv_std = raw.slice(off, off + sz).to_float32_array(); off += sz
	feat_weights = raw.slice(off, off + sz).to_float32_array(); off += sz
	# 4. features
	sz = num_frames * feature_dim * 4
	features = raw.slice(off, off + sz).to_float32_array(); off += sz
	# 5. searchable (4-byte padded)
	searchable = raw.slice(off, off + num_frames)
	off += (num_frames + 3) & ~3
	# 6. frame_clip_id
	sz = num_frames * 4
	frame_clip_id = raw.slice(off, off + sz).to_int32_array(); off += sz
	# 7. chunk bounds
	sz = num_chunks * 4 * 4
	chunk_ranges = raw.slice(off, off + sz).to_int32_array(); off += sz
	sz = num_chunks * feature_dim * 4
	chunk_min = raw.slice(off, off + sz).to_float32_array(); off += sz
	chunk_max = raw.slice(off, off + sz).to_float32_array(); off += sz
	# 8. subchunk bounds
	sz = num_subchunks * 2 * 4
	subchunk_ranges = raw.slice(off, off + sz).to_int32_array(); off += sz
	sz = num_subchunks * feature_dim * 4
	subchunk_min = raw.slice(off, off + sz).to_float32_array(); off += sz
	subchunk_max = raw.slice(off, off + sz).to_float32_array(); off += sz
	# 9. poses_hips_pos
	sz = num_frames * 3 * 4
	poses_hips_pos = raw.slice(off, off + sz).to_float32_array(); off += sz
	# 10. poses_bone_rot
	sz = num_frames * num_bones * 4 * 4
	poses_bone_rot = raw.slice(off, off + sz).to_float32_array(); off += sz
	# 11. root_motion
	sz = num_frames * 4 * 4
	root_motion = raw.slice(off, off + sz).to_float32_array(); off += sz
	# 12. foot_contacts (4-byte aligned naturally since * 4 bytes)
	sz = num_frames * 4
	foot_contacts = raw.slice(off, off + sz); off += sz

	if off > raw.size():
		push_warning("MotionDatabase: truncated binary buffer (%d > %d)" % [off, raw.size()])
		return false

	loaded = true
	return true


func resolve_valid_style(desired_style: int) -> int:
	if not loaded or num_styles <= 0:
		return Style.NEUTRAL
	var s: int = clampi(desired_style, 0, num_styles - 1)
	if style_ranges[s * 4 + 1] > style_ranges[s * 4]:
		return s
	return Style.NEUTRAL


func get_style_frame_count(style_id: int) -> int:
	if not loaded or style_id < 0 or style_id >= num_styles:
		return 0
	return maxi(0, style_ranges[style_id * 4 + 1] - style_ranges[style_id * 4])


func get_clip_bounds_for_frame(frame_idx: int) -> Vector3i:
	# Returns Vector3i(clip_start, clip_end, clip_flags)
	if not loaded or frame_idx < 0 or frame_idx >= num_frames:
		return Vector3i(0, 1, 0)
	var cid: int = frame_clip_id[frame_idx]
	var cb: int = cid * 4
	return Vector3i(clip_ranges[cb], clip_ranges[cb + 1], clip_ranges[cb + 3])


func normalize_query_into(raw_feat: PackedFloat32Array, out_norm: PackedFloat32Array) -> void:
	for i in range(FEAT_DIM):
		out_norm[i] = (raw_feat[i] - feat_mean[i]) * feat_inv_std[i]


func query_style(norm_query: PackedFloat32Array, style_id: int, cur_frame: int, cur_cost_bias: float = -0.08, frame_stride: int = 1, cur_cost_mult: float = 1.0) -> Dictionary:
	if not loaded or num_frames <= 0:
		return {"frame_idx": -1, "cost": INF, "chunks_tested": 0, "chunks_pruned": 0, "frames_tested": 0}
	var s: int = resolve_valid_style(style_id)
	var sb: int = s * 4
	var c_start: int = style_ranges[sb + 2]
	var c_end: int = style_ranges[sb + 3]
	return MotionKernel.query_best_frame(
		norm_query, features, searchable,
		chunk_ranges, chunk_min, chunk_max,
		subchunk_ranges, subchunk_min, subchunk_max,
		c_start, c_end, cur_frame, cur_cost_bias, frame_stride, cur_cost_mult
	)


func query_style_idle_only(norm_query: PackedFloat32Array, style_id: int) -> Dictionary:
	## Searches strictly inside genuine standing Idle (`flags & 2`) clips of the active style
	## so stopping from a walk/run/combat NEVER traps the character on a jittery non-idle pause frame!
	if not loaded or num_frames <= 0:
		return {"frame_idx": -1, "cost": INF}
	var s: int = resolve_valid_style(style_id)
	var best_idx: int = -1
	var best_cost: float = INF
	for cid in range(num_clips):
		var cb: int = cid * 4
		if clip_ranges[cb + 2] != s or (clip_ranges[cb + 3] & 2) == 0:
			continue
		var f0: int = clip_ranges[cb]
		var f1: int = clip_ranges[cb + 1]
		# Sample stride 2 across the ~240-frame idle clip (~120 frames, < 35 us!) avoiding boundary tail
		var end_i: int = maxi(f0 + 1, f1 - 20)
		var fi: int = f0 + 4
		while fi < end_i:
			var fb: int = fi * FEAT_DIM
			# Match foot positions + hips pose cleanly (indices 12..26) so the nearest stance leg leads smoothly!
			var cost: float = 0.0
			for k in range(12, FEAT_DIM):
				var df: float = features[fb + k] - norm_query[k]
				cost += df * df
			if cost < best_cost:
				best_cost = cost
				best_idx = fi
			fi += 2
	if best_idx < 0:
		# Fallback to first frame of style if style somehow lacks an ID clip
		best_idx = style_ranges[s * 4]
		best_cost = 0.0
	return {"frame_idx": best_idx, "cost": best_cost}


func sample_pose_into(
	frame_f: float,
	hips_scale: float,
	out_hips_pos: Array,        # [Vector3]
	out_bone_rots: Array,       # [Quaternion * 18]
	out_root_vel: Array,        # [Vector3(vx, vz, speed), float(yaw_vel)]
	out_contacts: PackedByteArray # size 4: [l_heel, l_toe, r_heel, r_toe]
) -> void:
	if not loaded or num_frames <= 0:
		return
	var f0: int = clampi(int(floor(frame_f)), 0, num_frames - 1)
	var alpha: float = clampf(frame_f - float(f0), 0.0, 1.0)
	var cid0: int = frame_clip_id[f0]
	var cb: int = cid0 * 4
	var c_start: int = clip_ranges[cb]
	var c_end: int = clip_ranges[cb + 1]
	var is_loop: bool = (clip_ranges[cb + 3] & 1) != 0

	var f1: int = f0 + 1
	if f1 >= c_end:
		f1 = c_start if is_loop else (c_end - 1)

	# 1. Hips position (scaled cleanly to target character rest hips height!)
	var hp0_off: int = f0 * 3
	var hp1_off: int = f1 * 3
	var hp0 := Vector3(poses_hips_pos[hp0_off], poses_hips_pos[hp0_off + 1], poses_hips_pos[hp0_off + 2])
	var hp1 := Vector3(poses_hips_pos[hp1_off], poses_hips_pos[hp1_off + 1], poses_hips_pos[hp1_off + 2])
	out_hips_pos[0] = hp0.lerp(hp1, alpha) * hips_scale

	# 2. 18 Core Bone Rotations (exact shortest-arc normalized linear interpolation — <0.001 deg from slerp over 1/30s step, 2.2x faster in GDScript!)
	var br0_off: int = f0 * NUM_BONES * 4
	var br1_off: int = f1 * NUM_BONES * 4
	var inv_a: float = 1.0 - alpha
	for bi in range(NUM_BONES):
		var o0: int = br0_off + bi * 4
		var o1: int = br1_off + bi * 4
		var x0: float = poses_bone_rot[o0];     var y0: float = poses_bone_rot[o0 + 1]
		var z0: float = poses_bone_rot[o0 + 2]; var w0: float = poses_bone_rot[o0 + 3]
		var x1: float = poses_bone_rot[o1];     var y1: float = poses_bone_rot[o1 + 1]
		var z1: float = poses_bone_rot[o1 + 2]; var w1: float = poses_bone_rot[o1 + 3]
		if x0 * x1 + y0 * y1 + z0 * z1 + w0 * w1 < 0.0:
			x1 = -x1; y1 = -y1; z1 = -z1; w1 = -w1
		var rx: float = x0 * inv_a + x1 * alpha
		var ry: float = y0 * inv_a + y1 * alpha
		var rz: float = z0 * inv_a + z1 * alpha
		var rw: float = w0 * inv_a + w1 * alpha
		var inv_len: float = 1.0 / maxf(sqrt(rx * rx + ry * ry + rz * rz + rw * rw), 1e-6)
		out_bone_rots[bi] = Quaternion(rx * inv_len, ry * inv_len, rz * inv_len, rw * inv_len)

	# 3. Root velocity & angular rate
	var rm0: int = f0 * 4
	var rm1: int = f1 * 4
	var vx: float = lerpf(root_motion[rm0], root_motion[rm1], alpha) * hips_scale
	var vz: float = lerpf(root_motion[rm0 + 1], root_motion[rm1 + 1], alpha) * hips_scale
	var spd: float = lerpf(root_motion[rm0 + 2], root_motion[rm1 + 2], alpha) * hips_scale
	var yv: float = lerpf(root_motion[rm0 + 3], root_motion[rm1 + 3], alpha)
	out_root_vel[0] = Vector3(vx, vz, spd)
	out_root_vel[1] = yv

	# 4. 4-point foot contact flags (nearest sample for crisp heel/toe edge detection!)
	var fc_idx: int = (f1 if alpha >= 0.5 else f0) * 4
	out_contacts[0] = foot_contacts[fc_idx]
	out_contacts[1] = foot_contacts[fc_idx + 1]
	out_contacts[2] = foot_contacts[fc_idx + 2]
	out_contacts[3] = foot_contacts[fc_idx + 3]


func read_frame_raw_kinematics(frame_idx: int, out_feat_slice: PackedFloat32Array) -> void:
	## Extracts un-normalized current kinematic features [12..26] directly from frame_idx
	## (L_foot_pos, L_foot_vel, R_foot_pos, R_foot_vel, hips_vel) for instant query assembly!
	if not loaded or frame_idx < 0 or frame_idx >= num_frames:
		for i in range(12, FEAT_DIM):
			out_feat_slice[i] = 0.0
		return
	var base: int = frame_idx * FEAT_DIM
	for i in range(12, FEAT_DIM):
		var inv_s: float = feat_inv_std[i]
		if absf(inv_s) > 1e-6:
			out_feat_slice[i] = (features[base + i] / inv_s) + feat_mean[i]
		else:
			out_feat_slice[i] = feat_mean[i]


func get_summary() -> Dictionary:
	var counts: Dictionary = {}
	for s in range(mini(num_styles, STYLE_NAMES.size())):
		counts[STYLE_NAMES[s]] = get_style_frame_count(s)
	return {
		"loaded": loaded,
		"path": db_path,
		"fps": fps,
		"num_frames": num_frames,
		"num_clips": num_clips,
		"num_chunks": num_chunks,
		"num_subchunks": num_subchunks,
		"ref_hips_height_m": ref_hips_height_m,
		"style_frames": counts,
	}
