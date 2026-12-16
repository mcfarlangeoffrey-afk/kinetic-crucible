class_name MotionMatcher
extends RefCounted

## Kinetic Crucible v2.1 — Real-Time Style-Indexed Motion Matcher
## ==============================================================
## Continuously matches desired future character trajectory + current foot/hips
## kinematics against our shared 100STYLE + UAL1 MotionDatabase (`KMDB v1`),
## driving Exact C1 Inertialization with Frame-1 combat interrupt support and
## 4-tier LOD scaling for locked 60 FPS on Intel Iris Xe.

const NUM_BONES := MotionDatabase.NUM_BONES
const FEAT_DIM := MotionDatabase.FEAT_DIM

var db: MotionDatabase = null
var predictor: TrajectoryPredictor = null
var inertializer: Inertializer = null

# Character identity & base style
var hero_id: String = ""
var archetype: String = "HERO"
var base_style: int = MotionDatabase.Style.NEUTRAL
var active_style: int = MotionDatabase.Style.NEUTRAL
var hips_scale: float = 1.0
var lod_tier: int = 0 # 0=Hero, 1=NearEnemy, 2=FarEnemy, 3=Sleep

# Playback cursor & search scheduling
var cur_frame_f: float = 0.0
var active: bool = false
var search_timer: float = 0.0
var jump_cooldown: float = 0.0
var prev_desired_dir: Vector2 = Vector2.ZERO
var prev_was_moving: bool = false
var force_next_search: bool = true
var idle_locked: bool = false
var _idle_dir: float = 1.0
var _idle_phase: float = 0.0
var is_micro_stepping: bool = false
var stop_settle_timer: float = 0.0
var next_creep_foot: int = 0 # 0=Left, 1=Right
var _micro_step_timer: float = 0.0
var _micro_step_lifted: bool = false
var hero_cadence_mult: float = 1.0
static var _stagger_seq: int = 0
static var _crowd_budget_frame: int = -1
static var _crowd_searches_this_frame: int = 0
var _stagger_offset: float = 0.0
var was_external_clip: bool = false

# Telemetry
var last_search_cost: float = 0.0
var last_chunks_pruned: int = 0
var last_frames_tested: int = 0
var last_search_us: int = 0
var total_transitions: int = 0
var last_root_vel_local: Vector3 = Vector3.ZERO # (vx, vz, speed_m_s)
var last_root_yaw_vel: float = 0.0
var last_playback_rate: float = 1.0
var last_contacts: PackedByteArray = PackedByteArray([1, 1, 1, 1])

# Pre-allocated zero-GC scratch buffers
var _raw_query: PackedFloat32Array = PackedFloat32Array()
var _norm_query: PackedFloat32Array = PackedFloat32Array()
var _sample_hips: Array = [Vector3.ZERO]
var _sample_rots: Array = []
var _sample_root_vel: Array = [Vector3.ZERO, 0.0]
var _next_hips: Array = [Vector3.ZERO]
var _next_rots: Array = []
var _next_root_vel: Array = [Vector3.ZERO, 0.0]
var _next_contacts: PackedByteArray = PackedByteArray([1, 1, 1, 1])
var _dst_angvels: Array = []
var _out_hips: Array = [Vector3.ZERO]
var _out_rots: Array = []


func _init() -> void:
	predictor = TrajectoryPredictor.new()
	inertializer = Inertializer.new()
	_raw_query.resize(FEAT_DIM)
	_norm_query.resize(FEAT_DIM)
	_sample_rots.resize(NUM_BONES)
	_next_rots.resize(NUM_BONES)
	_dst_angvels.resize(NUM_BONES)
	_out_rots.resize(NUM_BONES)
	for i in range(NUM_BONES):
		_sample_rots[i] = Quaternion.IDENTITY
		_next_rots[i] = Quaternion.IDENTITY
		_dst_angvels[i] = Vector3.ZERO
		_out_rots[i] = Quaternion.IDENTITY


func setup(p_db: MotionDatabase, p_hero_id: String, p_archetype: String, p_rest_hips_y: float) -> void:
	db = p_db
	hero_id = p_hero_id
	archetype = p_archetype
	predictor.configure_for_character(hero_id, archetype)
	base_style = _pick_signature_style(hero_id, archetype)
	active_style = db.resolve_valid_style(base_style) if (db != null and db.loaded) else MotionDatabase.Style.NEUTRAL
	if db != null and db.loaded and db.ref_hips_height_m > 0.2:
		hips_scale = clampf(p_rest_hips_y / db.ref_hips_height_m, 0.45, 1.65)
	else:
		hips_scale = 1.0
	active = (db != null and db.loaded and db.num_frames > 16)
	if active:
		var sb: int = active_style * 4
		cur_frame_f = float(db.style_ranges[sb])
		db.sample_pose_into(cur_frame_f, hips_scale, _sample_hips, _sample_rots, _sample_root_vel, last_contacts)
		inertializer.seed_from_pose(_sample_hips[0] as Vector3, _sample_rots)
	match hero_id:
		"crag_forge":
			hero_cadence_mult = 0.88
		"night_veil":
			hero_cadence_mult = 1.08
		"rime_court":
			hero_cadence_mult = 0.94
		"cinder_pact":
			hero_cadence_mult = 1.00
		_:
			hero_cadence_mult = 1.00
	force_next_search = true
	idle_locked = false
	_idle_dir = 1.0
	_idle_phase = 0.0
	is_micro_stepping = false
	stop_settle_timer = 0.0
	next_creep_foot = 0
	_micro_step_timer = 0.0
	_micro_step_lifted = false
	was_external_clip = false
	_stagger_seq += 1
	_stagger_offset = fposmod(float(_stagger_seq) * 0.037, 0.22)
	search_timer = _stagger_offset


static func _pick_signature_style(p_hero_id: String, p_archetype: String) -> int:
	# All 4 healthy playable heroes use our posture-perfected NEUTRAL human athletic foundation
	# (tall open-chest spine, level horizon gaze, zero caricature crouch/limbo/waddle!).
	# Surface & physical trauma overrides (CAUTIOUS_ICE, WADING, <35% HP INJURED) still engage dynamically,
	# and distinct creature archetypes (Goblin, Brute, Boss, Zealot) use specialized monster styles!
	if p_archetype == "HERO":
		return MotionDatabase.Style.NEUTRAL
	match p_archetype:
		"BOSS", "FOUNDRY_BRUTE", "SHIELD_WARDEN":
			return MotionDatabase.Style.HEAVY
		"GOBLIN":
			return MotionDatabase.Style.SNEAKY
		"ARC_ZEALOT":
			return MotionDatabase.Style.PROUD
		_:
			return MotionDatabase.Style.NEUTRAL


func resolve_contextual_style(vitality_ratio: float, surface_kind: String, speed_m_s: float) -> int:
	## Priority cascade: Low HP (<35% injured limp) > Slippery Ice/Oil > Wading Water > Signature Hero/Enemy Style!
	var desired: int = base_style
	if vitality_ratio < 0.35:
		desired = MotionDatabase.Style.INJURED
	elif surface_kind == "ICE" or surface_kind == "OIL":
		desired = MotionDatabase.Style.CAUTIOUS_ICE
	elif surface_kind == "WET" and speed_m_s > 0.35:
		desired = MotionDatabase.Style.WADING
	return db.resolve_valid_style(desired) if (db != null and db.loaded) else MotionDatabase.Style.NEUTRAL


func notify_external_combat_active(skel: Skeleton3D, bone_indices: PackedInt32Array, dt: float) -> void:
	## Called while a bespoke full-body combat/windup/dash clip owns the base pose.
	## Tracks bone velocities so returning to Motion Matching inertializes seamlessly!
	inertializer.capture_external_pose(skel, bone_indices, dt)
	was_external_clip = true
	idle_locked = false
	is_micro_stepping = false
	_micro_step_timer = 0.0
	_micro_step_lifted = false
	stop_settle_timer = 0.0
	force_next_search = true


func inertialize_external_skeleton_pose(
	skel: Skeleton3D,
	bone_indices: PackedInt32Array,
	dt: float,
	trigger_entry: bool,
	halflife: float = 0.095
) -> void:
	## Smoothly C1-inertializes INTO an external AnimationPlayer clip (such as standing Turn_Left_90 /
	## Turn_Right_90 pivots) with zero 1-frame snap on entry and continuous history tracking for exit!
	if skel == null or bone_indices.size() < NUM_BONES:
		return
	var h_idx: int = bone_indices[0]
	var in_h: Vector3 = skel.get_bone_pose_position(h_idx) if h_idx >= 0 else Vector3.ZERO
	for bi in range(NUM_BONES):
		var sk_i: int = bone_indices[bi]
		_sample_rots[bi] = skel.get_bone_pose_rotation(sk_i) if sk_i >= 0 else Quaternion.IDENTITY
		_dst_angvels[bi] = Vector3.ZERO
	if trigger_entry:
		inertializer.trigger_transition(in_h, Vector3.ZERO, _sample_rots, _dst_angvels, halflife)
	inertializer.step_and_apply(in_h, _sample_rots, clampf(dt, 0.0, 0.08), _out_hips, _out_rots)
	if h_idx >= 0:
		skel.set_bone_pose_position(h_idx, _out_hips[0] as Vector3)
	for bi in range(NUM_BONES):
		var sk_i: int = bone_indices[bi]
		if sk_i >= 0:
			skel.set_bone_pose_rotation(sk_i, _out_rots[bi] as Quaternion)
	was_external_clip = true
	idle_locked = false
	is_micro_stepping = false
	_micro_step_timer = 0.0
	_micro_step_lifted = false
	stop_settle_timer = 0.0
	force_next_search = true


func update_and_apply(
	skel: Skeleton3D,
	bone_indices: PackedInt32Array,
	dt: float,
	world_vel_xz: Vector2,
	desired_vel_xz: Vector2,
	cur_yaw: float,
	desired_yaw: float,
	vitality_ratio: float,
	surface_kind: String,
	p_lod_tier: int = 0,
	true_world_speed_m_s: float = -1.0,
	rig_scale_y: float = 1.0,
	move_hold_t: float = 1.0,
	is_creep_tap: bool = false
) -> bool:
	if not active or db == null or not db.loaded or skel == null or bone_indices.size() < NUM_BONES:
		return false

	lod_tier = p_lod_tier
	var safe_dt: float = clampf(dt, 0.0, 0.08)
	stop_settle_timer = maxf(0.0, stop_settle_timer - safe_dt)
	_micro_step_timer = maxf(0.0, _micro_step_timer - safe_dt)
	predictor.update_kinematics(world_vel_xz, safe_dt)

	var cur_spd: float = world_vel_xz.length()
	var des_spd: float = desired_vel_xz.length()
	# Clean hysteresis deadband so micro-velocity noise never flickers Idle <-> Move!
	var is_moving_now: bool = (cur_spd > 0.16 or des_spd > 0.16) if idle_locked else (cur_spd > 0.10 or des_spd > 0.10)
	var new_style: int = resolve_contextual_style(vitality_ratio, surface_kind, cur_spd)
	var style_changed: bool = (new_style != active_style)

	# ------------------------------------------------------------------
	# ROCK-SOLID IDLE-LOCK STATE + MICRO-STEP COMPLETION HOLD
	# ------------------------------------------------------------------
	if not is_moving_now:
		prev_desired_dir = Vector2.ZERO
		var was_moving_prev: bool = prev_was_moving
		prev_was_moving = false
		var cur_fi_i: int = clampi(int(floor(cur_frame_f)), 0, db.num_frames - 1)
		var cbounds_i: Vector3i = db.get_clip_bounds_for_frame(cur_fi_i)
		var cur_is_idle_clip: bool = (cbounds_i.z & 2) != 0

		# Step-Completion Hold (KILLS single-tap mid-air leg snap!):
		# Keep advancing the committed walking-start stride gently until the micro-step
		# finishes or the swing foot lands back into double-support, THEN settle to calm idle!
		var l_planted_i: bool = last_contacts.size() >= 2 and (last_contacts[0] != 0 or last_contacts[1] != 0)
		var r_planted_i: bool = last_contacts.size() >= 4 and (last_contacts[2] != 0 or last_contacts[3] != 0)
		var both_planted_i: bool = l_planted_i and r_planted_i
		if is_micro_stepping and not both_planted_i:
			_micro_step_lifted = true
		if is_micro_stepping and _micro_step_timer > 0.0 and not style_changed and not was_external_clip and not (_micro_step_lifted and both_planted_i):
			var hold_rate: float = clampf(0.55 + _micro_step_timer * 1.4, 0.55, 0.90)
			last_playback_rate = hold_rate
			cur_frame_f += safe_dt * db.fps * hold_rate
			var hc_start: int = cbounds_i.x
			var hc_end: int = cbounds_i.y
			var hc_loop: bool = (cbounds_i.z & 1) != 0
			if cur_frame_f >= float(hc_end - 1):
				if hc_loop:
					cur_frame_f = float(hc_start) + fposmod(cur_frame_f - float(hc_start), float(maxi(1, hc_end - hc_start)))
				else:
					cur_frame_f = float(hc_end - 2)
			db.sample_pose_into(cur_frame_f, hips_scale, _sample_hips, _sample_rots, _sample_root_vel, last_contacts)
			last_root_vel_local = _sample_root_vel[0] as Vector3
			last_root_yaw_vel = float(_sample_root_vel[1])
			inertializer.step_and_apply(_sample_hips[0] as Vector3, _sample_rots, safe_dt, _out_hips, _out_rots)
			var h_idx_h: int = bone_indices[0]
			if h_idx_h >= 0:
				skel.set_bone_pose_position(h_idx_h, _out_hips[0] as Vector3)
			for bi in range(NUM_BONES):
				var sk_idx_h: int = bone_indices[bi]
				if sk_idx_h >= 0:
					skel.set_bone_pose_rotation(sk_idx_h, _out_rots[bi] as Quaternion)
			return true

		var finishing_micro: bool = is_micro_stepping
		is_micro_stepping = false
		_micro_step_timer = 0.0
		_micro_step_lifted = false

		if (not idle_locked) or style_changed or was_external_clip or (not cur_is_idle_clip):
			var entering_idle_from_move: bool = (not idle_locked) and (was_moving_prev or finishing_micro)
			active_style = new_style
			_transition_into_calm_idle(cur_fi_i, world_vel_xz, cur_yaw, style_changed, was_external_clip, finishing_micro)
			idle_locked = true
			_idle_dir = 1.0
			var cbounds_n: Vector3i = db.get_clip_bounds_for_frame(clampi(int(floor(cur_frame_f)), 0, db.num_frames - 1))
			var p_lo_n: float = float(cbounds_n.x + 8)
			var p_hi_n: float = float(maxi(cbounds_n.x + 12, cbounds_n.y - 16))
			var u_idle: float = clampf((cur_frame_f - p_lo_n) / maxf(1.0, p_hi_n - p_lo_n), 0.0, 1.0)
			_idle_phase = acos(clampf(1.0 - 2.0 * u_idle, -1.0, 1.0))
			was_external_clip = false
			force_next_search = false
			if entering_idle_from_move:
				stop_settle_timer = 0.18 if finishing_micro else 0.22
		else:
			# Advance smoothly along the calm standing ID clip on a C-infinity harmonic cosine wave
			# (exact zero velocity at both turnaround crests — ZERO mechanical ping-pong bounce!)
			var pad_lo: float = float(cbounds_i.x + 8)
			var pad_hi: float = float(maxi(cbounds_i.x + 12, cbounds_i.y - 16))
			var span_f: float = maxf(4.0, pad_hi - pad_lo)
			# Target ~0.55x natural calm playback at mid-swing (never robotic fast reversals!)
			var omega_idle: float = clampf((db.fps * 0.55) / (0.5 * span_f), 0.16, 0.65)
			_idle_phase = fposmod(_idle_phase + safe_dt * omega_idle, TAU)
			cur_frame_f = lerpf(pad_lo, pad_hi, 0.5 - 0.5 * cos(_idle_phase))
			_idle_dir = 1.0 if sin(_idle_phase) >= 0.0 else -1.0

		db.sample_pose_into(cur_frame_f, hips_scale, _sample_hips, _sample_rots, _sample_root_vel, last_contacts)
		last_root_vel_local = Vector3.ZERO
		last_root_yaw_vel = 0.0
		inertializer.step_and_apply(_sample_hips[0] as Vector3, _sample_rots, safe_dt, _out_hips, _out_rots)
		var h_idx_i: int = bone_indices[0]
		if h_idx_i >= 0:
			skel.set_bone_pose_position(h_idx_i, _out_hips[0] as Vector3)
		for bi in range(NUM_BONES):
			var sk_idx_i: int = bone_indices[bi]
			if sk_idx_i >= 0:
				skel.set_bone_pose_rotation(sk_idx_i, _out_rots[bi] as Quaternion)
		return true

	# Moving -> release idle lock immediately on Frame 1 for snappy takeoff!
	var woke_from_idle: bool = idle_locked
	var started_step: bool = woke_from_idle or (not prev_was_moving and is_moving_now)
	idle_locked = false
	stop_settle_timer = 0.0

	# Micro-Step Entry & Commit: single taps & gentle walk-starts step cleanly Left -> Right -> Left!
	# Note: world_vel_xz is in mocap space (MOCAP_MAX_RUN_M_S = 1.78 m/s), so sprint threshold is ~1.15 m/s!
	var exited_micro_step: bool = false
	if started_step:
		if move_hold_t < 0.18 or is_creep_tap:
			is_micro_stepping = true
			_micro_step_timer = 0.18
			_micro_step_lifted = false
			next_creep_foot = 1 - next_creep_foot
		else:
			is_micro_stepping = false
	elif is_micro_stepping:
		if move_hold_t >= 0.16 and not is_creep_tap and cur_spd >= 1.05:
			is_micro_stepping = false
			_micro_step_timer = 0.0
			_micro_step_lifted = false
			exited_micro_step = true
	if is_micro_stepping:
		var l_ct_m: bool = last_contacts.size() >= 2 and (last_contacts[0] != 0 or last_contacts[1] != 0)
		var r_ct_m: bool = last_contacts.size() >= 4 and (last_contacts[2] != 0 or last_contacts[3] != 0)
		if not (l_ct_m and r_ct_m):
			_micro_step_lifted = true

	# Check instant-interrupt triggers (sharp cut/reversal, start, stop, style switch, combat exit)
	var start_or_stop: bool = started_step or (is_moving_now != prev_was_moving) or exited_micro_step
	var sharp_reversal: bool = false
	if des_spd > 0.45:
		var des_dir: Vector2 = desired_vel_xz / des_spd
		if prev_desired_dir.length_squared() > 0.25 and des_dir.dot(prev_desired_dir) < 0.58:
			sharp_reversal = true
		prev_desired_dir = des_dir
	prev_was_moving = is_moving_now

	# Advance current playback cursor at true physical push-off cadence!
	# Keeps athletic stride opening natural (<= 1.36x, never gymnastic splits!) while cadence carries
	# crisp foot-sweep speed (up to 2.55x) so planted feet match arena ground velocity cleanly!
	var rate_scale: float = 1.0
	var clip_spd_w: float = last_root_vel_local.z * maxf(0.5, rig_scale_y)
	if true_world_speed_m_s > 0.25 and clip_spd_w > 0.35:
		var total_ratio: float = true_world_speed_m_s / clip_spd_w
		var stride_share: float = clampf(sqrt(total_ratio * 0.55), 0.90, 1.36)
		rate_scale = clampf(total_ratio / stride_share, 0.80, 2.55)
	elif last_root_vel_local.z > 0.35 and cur_spd > 0.35:
		rate_scale = clampf(cur_spd / last_root_vel_local.z, 0.85, 1.45)
	rate_scale = clampf(rate_scale * hero_cadence_mult, 0.75, 2.55)
	if is_micro_stepping:
		rate_scale = clampf(rate_scale, 0.75, 1.25)
	last_playback_rate = rate_scale
	cur_frame_f += safe_dt * db.fps * rate_scale

	var cur_fi: int = clampi(int(floor(cur_frame_f)), 0, db.num_frames - 1)
	var cbounds: Vector3i = db.get_clip_bounds_for_frame(cur_fi)
	var c_start: int = cbounds.x
	var c_end: int = cbounds.y
	var c_is_loop: bool = (cbounds.z & 1) != 0
	var near_clip_end: bool = false
	if cur_frame_f >= float(c_end - 1):
		if c_is_loop:
			cur_frame_f = float(c_start) + fposmod(cur_frame_f - float(c_start), float(maxi(1, c_end - c_start)))
		else:
			cur_frame_f = float(c_end - 2)
			near_clip_end = true
	elif not c_is_loop and cur_fi >= c_end - 12:
		near_clip_end = true

	# Search cadence scaled by LOD tier (Hero 10 Hz + instant triggers; Near Enemy 4 Hz, Far Enemy 2.5 Hz + per-frame round-robin crowd cap!)
	var search_period: float = 0.10 if lod_tier == 0 else (0.25 if lod_tier == 1 else 0.42)
	search_timer -= safe_dt
	jump_cooldown = maxf(0.0, jump_cooldown - safe_dt)

	var urgent_search: bool = force_next_search or was_external_clip or style_changed or near_clip_end or (lod_tier == 0 and (start_or_stop or sharp_reversal))
	var should_search: bool = urgent_search or (search_timer <= 0.0 and jump_cooldown <= 0.0)
	if should_search and lod_tier >= 1 and not style_changed and not near_clip_end:
		var pf: int = Engine.get_process_frames()
		if pf != _crowd_budget_frame:
			_crowd_budget_frame = pf
			_crowd_searches_this_frame = 0
		if _crowd_searches_this_frame >= 1:
			should_search = false # Defer to next frame (16ms) so 10+ monsters NEVER cause a CPU frame spike!
		else:
			_crowd_searches_this_frame += 1

	if should_search:
		search_timer = search_period
		force_next_search = false
		active_style = new_style
		_run_search_and_maybe_transition(
			cur_fi, world_vel_xz, desired_vel_xz, cur_yaw, desired_yaw,
			surface_kind, style_changed, was_external_clip, sharp_reversal, near_clip_end, start_or_stop, started_step
		)
		was_external_clip = false

	# Sample matched pose at fractional 30 Hz cursor and apply Exact C1 Inertialization!
	db.sample_pose_into(cur_frame_f, hips_scale, _sample_hips, _sample_rots, _sample_root_vel, last_contacts)
	last_root_vel_local = _sample_root_vel[0] as Vector3
	last_root_yaw_vel = float(_sample_root_vel[1])

	inertializer.step_and_apply(_sample_hips[0] as Vector3, _sample_rots, safe_dt, _out_hips, _out_rots)

	# Write inertialized 18-bone pose cleanly onto Skeleton3D (never touching bone scales!)
	var h_idx: int = bone_indices[0]
	if h_idx >= 0:
		skel.set_bone_pose_position(h_idx, _out_hips[0] as Vector3)
	for bi in range(NUM_BONES):
		var sk_idx: int = bone_indices[bi]
		if sk_idx >= 0:
			skel.set_bone_pose_rotation(sk_idx, _out_rots[bi] as Quaternion)
	return true


func _run_search_and_maybe_transition(
	cur_fi: int,
	world_vel_xz: Vector2,
	desired_vel_xz: Vector2,
	cur_yaw: float,
	desired_yaw: float,
	surface_kind: String,
	style_changed: bool,
	exiting_combat: bool,
	sharp_reversal: bool,
	near_clip_end: bool,
	start_or_stop: bool = false,
	woke_from_idle: bool = false
) -> void:
	var t0: int = Time.get_ticks_usec()
	# 1. Assemble 27-D raw query: [0..11] predicted trajectory + [12..26] current bone kinematics
	#    During single-tap micro-steps, cap query velocities to <= 1.15 m/s (mocap walk-start range) so BVH selects calm
	#    upright walk-start frames rather than full sprint frames!
	var q_world_vel: Vector2 = world_vel_xz
	var q_des_vel: Vector2 = desired_vel_xz
	if is_micro_stepping:
		if q_world_vel.length() > 1.15:
			q_world_vel = q_world_vel.normalized() * 1.15
		if q_des_vel.length() > 1.15:
			q_des_vel = q_des_vel.normalized() * 1.15
	predictor.predict_local_trajectory_into(q_world_vel, q_des_vel, cur_yaw, desired_yaw, surface_kind, _raw_query)
	db.read_frame_raw_kinematics(cur_fi, _raw_query)
	# Override hips local velocity [24..26] with live physics velocity so starts/stops react on Frame 1!
	var s_y: float = sin(cur_yaw)
	var c_y: float = cos(cur_yaw)
	_raw_query[24] = q_world_vel.x * c_y - q_world_vel.y * s_y
	_raw_query[25] = 0.0
	_raw_query[26] = q_world_vel.x * s_y + q_world_vel.y * c_y

	# Alternating L/R creep-foot bias on walk-start wake-up (KMDB layout: L pos [12..14], L vel [15..17], R pos [18..20], R vel [21..23])
	if is_micro_stepping and woke_from_idle:
		var ref_v: Vector2 = q_des_vel if q_des_vel.length_squared() > 0.01 else q_world_vel
		var loc_dx: float = ref_v.x * c_y - ref_v.y * s_y
		var loc_dz: float = ref_v.x * s_y + ref_v.y * c_y
		var loc_len: float = sqrt(loc_dx * loc_dx + loc_dz * loc_dz)
		if loc_len > 0.01:
			loc_dx /= loc_len
			loc_dz /= loc_len
		else:
			loc_dx = 0.0
			loc_dz = 1.0
		var lead_pos_off: int = 12 if next_creep_foot == 0 else 18
		var lead_vel_off: int = 15 if next_creep_foot == 0 else 21
		var stance_pos_off: int = 18 if next_creep_foot == 0 else 12
		var stance_vel_off: int = 21 if next_creep_foot == 0 else 15
		_raw_query[lead_vel_off] += loc_dx * 0.35
		_raw_query[lead_vel_off + 1] += 0.08
		_raw_query[lead_vel_off + 2] += loc_dz * 0.35
		_raw_query[lead_pos_off] += loc_dx * 0.08
		_raw_query[lead_pos_off + 2] += loc_dz * 0.08
		_raw_query[stance_vel_off] -= loc_dx * 0.20
		_raw_query[stance_vel_off + 2] -= loc_dz * 0.20
		_raw_query[stance_pos_off] -= loc_dx * 0.06
		_raw_query[stance_pos_off + 2] -= loc_dz * 0.06

	db.normalize_query_into(_raw_query, _norm_query)

	# 2. Query style slice via fully-inlined 2-level AABB BVH!
	#    Proportional continuation favoring (0.58x - 0.55) during steady locomotion prevents Motion Matching
	#    from jumping OUT of real human heel-strike/push-off frames into mid-air flight frames every 0.10s,
	#    while starts, stops, sharp cuts, combat exits & clip ends still respond with 0.0 bias on Frame 1!
	var urgent: bool = start_or_stop or sharp_reversal or style_changed or exiting_combat or near_clip_end
	var seed_frame: int = -1 if (style_changed or exiting_combat or near_clip_end or start_or_stop) else cur_fi
	var bias: float = 0.0 if urgent else -0.55
	var mult: float = 1.0 if urgent else 0.58
	var f_stride: int = 1 if lod_tier == 0 else (2 if lod_tier == 1 else 4)
	var res: Dictionary = db.query_style(_norm_query, active_style, seed_frame, bias, f_stride, mult)
	last_search_us = Time.get_ticks_usec() - t0
	last_search_cost = float(res.get("cost", 0.0))
	last_chunks_pruned = int(res.get("chunks_pruned", 0))
	last_frames_tested = int(res.get("frames_tested", 0))

	var best_idx: int = int(res.get("frame_idx", -1))
	if best_idx < 0:
		return

	# Avoid trivial neighborhood micro-jumps inside the same stride cycle unless urgent
	var same_neighborhood: bool = (not urgent and abs(best_idx - cur_fi) <= 10)
	if same_neighborhood:
		return

	# 3. Compute exact destination pose & destination velocity (finite diff over 1 DB frame) for C1 Inertialization!
	var dt_db: float = 1.0 / maxf(db.fps, 1.0)
	db.sample_pose_into(float(best_idx), hips_scale, _sample_hips, _sample_rots, _sample_root_vel, last_contacts)
	var b_next: int = mini(best_idx + 1, db.num_frames - 1)
	db.sample_pose_into(float(b_next), hips_scale, _next_hips, _next_rots, _next_root_vel, _next_contacts)

	var dst_h: Vector3 = _sample_hips[0] as Vector3
	var dst_hv: Vector3 = ((_next_hips[0] as Vector3) - dst_h) / dt_db
	for bi in range(NUM_BONES):
		var q0: Quaternion = _sample_rots[bi] as Quaternion
		var q1: Quaternion = _next_rots[bi] as Quaternion
		var dq: Quaternion = (q1 * q0.inverse()).normalized()
		_dst_angvels[bi] = MotionKernel.quat_to_scaled_angle_axis(dq) / dt_db

	var hl: float = 0.14 if style_changed else (0.12 if exiting_combat else (0.065 if (woke_from_idle or is_micro_stepping) else (0.085 if sharp_reversal else 0.105)))
	inertializer.trigger_transition(dst_h, dst_hv, _sample_rots, _dst_angvels, hl)
	cur_frame_f = float(best_idx)
	jump_cooldown = 0.10 if urgent else 0.24
	total_transitions += 1


func _transition_into_calm_idle(cur_fi: int, world_vel_xz: Vector2, cur_yaw: float, style_changed: bool, exiting_combat: bool, from_micro_step: bool = false) -> void:
	## Queries strictly inside genuine standing Idle (`ID`) clips of active_style and performs
	## a crisp C1 inertialized settle (0.10s after micro-step, 0.16s after full sprint) so stopping feels athletic!
	var t0: int = Time.get_ticks_usec()
	predictor.predict_local_trajectory_into(world_vel_xz, Vector2.ZERO, cur_yaw, cur_yaw, "", _raw_query)
	db.read_frame_raw_kinematics(cur_fi, _raw_query)
	_raw_query[24] = 0.0; _raw_query[25] = 0.0; _raw_query[26] = 0.0
	db.normalize_query_into(_raw_query, _norm_query)

	var res: Dictionary = db.query_style_idle_only(_norm_query, active_style)
	last_search_us = Time.get_ticks_usec() - t0
	last_search_cost = float(res.get("cost", 0.0))
	var best_idx: int = int(res.get("frame_idx", -1))
	if best_idx < 0:
		return

	var dt_db: float = 1.0 / maxf(db.fps, 1.0)
	db.sample_pose_into(float(best_idx), hips_scale, _sample_hips, _sample_rots, _sample_root_vel, last_contacts)
	var b_next: int = mini(best_idx + 1, db.num_frames - 1)
	db.sample_pose_into(float(b_next), hips_scale, _next_hips, _next_rots, _next_root_vel, _next_contacts)
	var dst_h: Vector3 = _sample_hips[0] as Vector3
	var dst_hv: Vector3 = ((_next_hips[0] as Vector3) - dst_h) / dt_db
	for bi in range(NUM_BONES):
		var q0: Quaternion = _sample_rots[bi] as Quaternion
		var q1: Quaternion = _next_rots[bi] as Quaternion
		var dq: Quaternion = (q1 * q0.inverse()).normalized()
		_dst_angvels[bi] = MotionKernel.quat_to_scaled_angle_axis(dq) / dt_db

	var hl: float = 0.10 if from_micro_step else (0.16 if not (style_changed or exiting_combat) else 0.15)
	inertializer.trigger_transition(dst_h, dst_hv, _sample_rots, _dst_angvels, hl)
	cur_frame_f = float(best_idx)
	total_transitions += 1


func get_stats() -> Dictionary:
	return {
		"motion_db_ready": active,
		"active_style": MotionDatabase.STYLE_NAMES[active_style] if active_style < MotionDatabase.STYLE_NAMES.size() else "NEUTRAL",
		"matched_frame": int(floor(cur_frame_f)),
		"last_search_cost": last_search_cost,
		"last_chunks_pruned": last_chunks_pruned,
		"last_frames_tested": last_frames_tested,
		"last_search_us": last_search_us,
		"total_transitions": total_transitions,
		"inertial_offset_deg": inertializer.get_max_offset_deg(),
		"is_micro_stepping": is_micro_stepping,
		"next_creep_foot": next_creep_foot,
		"stop_settle_timer": stop_settle_timer,
		"hero_cadence_mult": hero_cadence_mult,
	}
