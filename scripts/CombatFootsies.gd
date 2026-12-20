extends RefCounted
class_name CombatFootsies

## Low-Skill-Floor / High-Skill-Ceiling SC2 + Street Fighter Combat Feel Module
## Owns directional footsies speed curves, Gear-3 Momentum Stride, Cut-Plant momentum
## transfer, 115 ms input buffering, on-hit-only recovery cancels, SC2 late-swing
## move-cancel, frame-state COUNTER!/PUNISH! evaluation, escalating PERFECT PARRY!
## chains, and capped mid-air VOLLEY SPIKE! redirection.
##
## Design invariants:
##   - Zero per-frame internal heap allocations (all timers/state are flat scalars).
##   - Pure evaluation on external target Dictionaries (never silently mutates targets).
##   - Strict GDScript 4 static typing everywhere; single source of truth in BALANCE.

const BALANCE: Dictionary = {
	# Directional sector boundaries (dot product of move_dir . aim_dir)
	"forward_dot_min": 0.55,
	"strafe_dot_min": -0.25,
	# Smooth cosine transition anchors (C1 continuous across [-1.0, 1.0], zero speed cliffs)
	"backpedal_blend_start": -0.70,
	"backpedal_blend_end": 0.00,
	"forward_blend_start": 0.10,
	"forward_blend_end": 0.58,
	# Global speed guardrails (hard clamps for trap/chasm/casual feel integrity)
	"forward_base_mult": 1.00,
	"momentum_stride_cap": 1.14,
	"backpedal_floor": 0.74,
	# Gear-3 Momentum Stride ramp & decay rates
	"momentum_ramp_sec": 0.65,
	"momentum_unobstructed_speed_ratio": 0.45,
	"momentum_blocked_speed_ratio": 0.35,
	"momentum_blocked_hold_min": 0.14,
	"momentum_strafe_bleed_rate": 0.85,
	"momentum_backpedal_bleed_rate": 2.20,
	"momentum_idle_bleed_rate": 2.80,
	"momentum_blocked_bleed_rate": 2.60,
	# Standardized directional speed multipliers (identical across all 4 heroes at 200 px/s base speed)
	"hero_speeds": {
		"crag_forge": { "forward_max": 1.10, "strafe": 0.91, "backpedal": 0.78 },
		"night_veil": { "forward_max": 1.10, "strafe": 0.91, "backpedal": 0.78 },
		"rime_court": { "forward_max": 1.10, "strafe": 0.91, "backpedal": 0.78 },
		"cinder_pact": { "forward_max": 1.10, "strafe": 0.91, "backpedal": 0.78 },
	},
	"default_hero_speed": { "forward_max": 1.10, "strafe": 0.91, "backpedal": 0.78 },
	# Universal Physical Inertia Burst Engine (mass-scaled, zero passive jogging charge)
	"inertia_runup_delay_sec": 0.35,
	"inertia_runup_rate": 68.0,
	"inertia_carry_grace_sec": 0.55,
	"inertia_decay_rate": 95.0,
	"inertia_min_discharge": 30.0,
	"inertia_supercharge_thresh": 65.0,
	"inertia_jump_gain": 22.0,
	"inertia_drop_gain": 45.0,
	"inertia_ice_slide_rate": 85.0,
	"inertia_downhill_rate": 48.0,
	"inertia_parry_gain": 55.0,
	"inertia_slam_gain": 30.0,
	# Universal Physical Momentum Jump (Spacebar — zero i-frames, zero speed boost, anti-bunnyhop)
	"jump_base_speed": 200.0,
	"jump_gravity": 29.0,
	"jump_vel_z_stand": 6.2,
	"jump_vel_z_run": 6.7,
	"jump_stand_tap_speed_ratio": 0.48,
	"jump_air_steer_accel": 2.2,
	"jump_stand_air_cap_px": 48.0,
	"jump_cooldown_sec": 0.35,
	"jump_land_settle_sec": 0.10,
	"jump_land_settle_mult": 0.78,
	"jump_floor_clear_z": 0.14,
	# Cut-Plant pivot & Momentum Transfer
	"cut_plant_window_sec": 0.28,
	"pivot_accel_sec": 0.15,
	"pivot_accel_cap": 1.12,
	"momentum_transfer_stride_min": 0.75,
	"momentum_transfer_cd_sec": 1.20,
	"momentum_kick_mult_min": 1.18,
	"momentum_kick_mult_max": 1.20,
	"pivot_kick_mult": 1.22,
	"momentum_transfer_force_bonus": 1,
	# Input Buffer & Hit-Confirm / SC2 Move-Cancel
	"input_buffer_ttl": 0.115,
	"hit_cancel_window_sec": 0.22,
	"move_cancel_default_delay": 0.06,
	"move_cancel_default_window": 0.16,
	# Frame-State COUNTER! & PUNISH! rewards + Diminishing Returns
	"counter_impulse_mult": 1.28,
	"counter_boss_impulse_mult": 1.12,
	"counter_bonus_dmg": 1,
	"counter_heavy_bonus_dmg": 2,
	"counter_hitstop_sec": 0.032,
	"counter_focus_refund": 6.0,
	"punish_impulse_mult": 1.42,
	"punish_boss_impulse_mult": 1.20,
	"punish_bonus_dmg": 2,
	"punish_hitstop_sec": 0.042,
	"punish_focus_refund": 12.0,
	"punish_armor_crack_sec": 3.5,
	"punish_dr_sec": 3.0,
	# Universal PERFECT PARRY! Escalating Chain Tracker
	"parry_chain_decay_sec": 1.60,
	"parry_windows": [0.115, 0.105, 0.095, 0.088, 0.088],
	"parry_focus_taper": [14.0, 11.0, 8.0, 6.0, 5.0],
	"parry_max_cd_resets": 5,
	"parry_hitstop_sec": 0.045,
	"parry_bolt_speed_mult": 1.55,
	"parry_bolt_dmg_mult": 1.50,
	# Mid-Air VOLLEY SPIKE! Billiard Redirection
	"volley_min_speed": 95.0,
	"volley_min_height_z": 0.14,
	"volley_min_jump_z": 4.0,
	"volley_max_chains": 2,
	"volley_rest_speed_max": 35.0,
	"volley_rest_sec": 0.35,
	"volley_speed_mult": 1.30,
	"volley_speed_min": 460.0,
	"volley_speed_max": 680.0,
	"volley_force_level": 5,
	"volley_hitstop_sec": 0.042,
	"volley_focus_gain": 8.0,
}

const _IMMOVABLE_PROP_KINDS: Dictionary = {
	"FORGE_ANVIL": true,
	"SHRINE": true,
	"STATUE": true,
	"CROWN": true,
	"ARC_PYLON": true,
	"CRUMBLING_PILLAR": true,
}

# Flat scalar simulation state (zero per-frame heap allocations)
var _clock_t: float = 0.0
var _momentum_stride: float = 0.0
var _last_speed_mult: float = 1.0
var _last_sector: String = "IDLE"

var _cut_plant_window_t: float = 0.0
var _pivot_accel_t: float = 0.0
var _last_cut_plant_dir: Vector2 = Vector2.ZERO
var _last_cut_plant_ratio: float = 0.0
var _momentum_transfer_cd: float = 0.0

var _buf_action: String = ""
var _buf_ttl: float = 0.0
var _buf_payload: Dictionary = {}

var _hit_cancel_src: String = ""
var _hit_cancel_t: float = 0.0

var _move_cancel_delay_t: float = 0.0
var _move_cancel_t: float = 0.0

var _parry_chain: int = 0
var _parry_chain_t: float = 0.0

var _inertia_cap: float = 100.0
var _inertia_mass_mult: float = 1.0
var _physical_inertia: float = 0.0
var _inertia_carry_t: float = 0.0
var _inertia_runup_t: float = 0.0


func _init() -> void:
	reset_floor_state()


func reset_floor_state() -> void:
	_clock_t = 0.0
	_momentum_stride = 0.0
	_last_speed_mult = 1.0
	_last_sector = "IDLE"

	_cut_plant_window_t = 0.0
	_pivot_accel_t = 0.0
	_last_cut_plant_dir = Vector2.ZERO
	_last_cut_plant_ratio = 0.0
	_momentum_transfer_cd = 0.0

	_buf_action = ""
	_buf_ttl = 0.0
	_buf_payload = {}

	_hit_cancel_src = ""
	_hit_cancel_t = 0.0

	_move_cancel_delay_t = 0.0
	_move_cancel_t = 0.0

	_parry_chain = 0
	_parry_chain_t = 0.0

	# Preserve hero-configured _inertia_cap and _inertia_mass_mult across floor resets
	_physical_inertia = 0.0
	_inertia_carry_t = 0.0
	_inertia_runup_t = 0.0


func step_timers(real_dt: float, player_dt: float) -> void:
	var rdt: float = maxf(0.0, real_dt)
	var pdt: float = maxf(0.0, player_dt)

	_clock_t += rdt

	# Input buffer ticks in real wall-clock time so 115 ms buffer never lingers in slow-mo
	if _buf_ttl > 0.0:
		_buf_ttl = maxf(0.0, _buf_ttl - rdt)
		if _buf_ttl <= 0.0:
			_buf_action = ""
			_buf_payload = {}

	# Hit-confirm cancel window ticks on player_dt (paused cleanly during hitstop!)
	if _hit_cancel_t > 0.0:
		_hit_cancel_t = maxf(0.0, _hit_cancel_t - pdt)
		if _hit_cancel_t <= 0.0:
			_hit_cancel_src = ""

	# SC2 late-swing move-cancel delay + active release window (ticks on player_dt)
	if _move_cancel_delay_t > 0.0:
		if pdt >= _move_cancel_delay_t:
			var rem_pdt: float = pdt - _move_cancel_delay_t
			_move_cancel_delay_t = 0.0
			_move_cancel_t = maxf(0.0, _move_cancel_t - rem_pdt)
		else:
			_move_cancel_delay_t -= pdt
	elif _move_cancel_t > 0.0:
		_move_cancel_t = maxf(0.0, _move_cancel_t - pdt)

	# Cut-plant momentum transfer & pivot acceleration windows (tick on player_dt)
	if _cut_plant_window_t > 0.0:
		_cut_plant_window_t = maxf(0.0, _cut_plant_window_t - pdt)
	if _pivot_accel_t > 0.0:
		_pivot_accel_t = maxf(0.0, _pivot_accel_t - pdt)
	if _momentum_transfer_cd > 0.0:
		_momentum_transfer_cd = maxf(0.0, _momentum_transfer_cd - pdt)

	# Perfect Parry escalating chain decays after 1.6s real-time quiet
	if _parry_chain_t > 0.0:
		_parry_chain_t = maxf(0.0, _parry_chain_t - rdt)
		if _parry_chain_t <= 0.0:
			_parry_chain = 0


# ------------------------------------------------------------------------------
# 1. Directional Speed Curves & Gear-3 Momentum Stride
# ------------------------------------------------------------------------------

func get_hero_speed_profile(hero_id: String) -> Dictionary:
	var table: Dictionary = BALANCE["hero_speeds"]
	if table.has(hero_id):
		return table[hero_id] as Dictionary
	return BALANCE["default_hero_speed"] as Dictionary


func compute_directional_speed_mult(
	move_dir: Vector2,
	aim_dir: Vector2,
	hero_id: String,
	move_hold_t: float,
	player_dt: float,
	is_airborne: bool,
	vel_len: float,
	base_spd: float
) -> Dictionary:
	var pdt: float = maxf(0.0, player_dt)
	var m_len_sq: float = move_dir.length_squared()

	# Airborne jumps carry launch momentum cleanly without adding or bleeding stride mid-air
	if is_airborne:
		_last_speed_mult = 1.0
		_last_sector = "AIR"
		return {
			"speed_mult": 1.0,
			"sector": "AIR",
			"momentum_stride": _momentum_stride,
		}

	# Stationary / no movement input: bleed Gear-3 Momentum Stride
	if m_len_sq < 0.0001:
		var idle_bleed: float = float(BALANCE["momentum_idle_bleed_rate"])
		_momentum_stride = maxf(0.0, _momentum_stride - pdt * idle_bleed)
		_last_speed_mult = 1.0
		_last_sector = "IDLE"
		return {
			"speed_mult": 1.0,
			"sector": "IDLE",
			"momentum_stride": _momentum_stride,
		}

	var m_norm: Vector2 = move_dir / sqrt(m_len_sq)
	var a_len_sq: float = aim_dir.length_squared()
	var dot: float = 1.0
	if a_len_sq >= 0.0001:
		var a_norm: Vector2 = aim_dir / sqrt(a_len_sq)
		dot = clampf(m_norm.dot(a_norm), -1.0, 1.0)

	var fwd_dot_min: float = float(BALANCE["forward_dot_min"])
	var strafe_dot_min: float = float(BALANCE["strafe_dot_min"])
	var sector: String
	if dot >= fwd_dot_min:
		sector = "FORWARD"
	elif dot >= strafe_dot_min:
		sector = "STRAFE"
	else:
		sector = "BACKPEDAL"

	# Update Gear-3 Momentum Stride (0.0 .. 1.0)
	if sector == "FORWARD":
		var ramp_sec: float = maxf(0.05, float(BALANCE["momentum_ramp_sec"]))
		var spd_ratio: float = (vel_len / base_spd) if base_spd > 0.01 else 1.0
		var unobs_min: float = float(BALANCE["momentum_unobstructed_speed_ratio"])
		var blocked_max: float = float(BALANCE["momentum_blocked_speed_ratio"])
		var blocked_hold: float = float(BALANCE["momentum_blocked_hold_min"])
		if spd_ratio >= unobs_min:
			_momentum_stride = minf(1.0, _momentum_stride + pdt / ramp_sec)
		elif move_hold_t >= blocked_hold and spd_ratio < blocked_max:
			# Nose-grinding a wall bleeds Momentum Stride cleanly
			var blk_bleed: float = float(BALANCE["momentum_blocked_bleed_rate"])
			_momentum_stride = maxf(0.0, _momentum_stride - pdt * blk_bleed)
	elif sector == "STRAFE":
		var strafe_bleed: float = float(BALANCE["momentum_strafe_bleed_rate"])
		_momentum_stride = maxf(0.0, _momentum_stride - pdt * strafe_bleed)
	else:
		var back_bleed: float = float(BALANCE["momentum_backpedal_bleed_rate"])
		_momentum_stride = maxf(0.0, _momentum_stride - pdt * back_bleed)

	# Hero-tuned bounds (strictly clamped inside global guardrails)
	var prof: Dictionary = get_hero_speed_profile(hero_id)
	var global_cap: float = float(BALANCE["momentum_stride_cap"])
	var global_floor: float = float(BALANCE["backpedal_floor"])
	var fwd_base: float = float(BALANCE["forward_base_mult"])
	var hero_fwd_max: float = minf(global_cap, float(prof.get("forward_max", 1.10)))
	var hero_strafe: float = clampf(float(prof.get("strafe", 0.91)), global_floor, fwd_base)
	var hero_back: float = maxf(global_floor, float(prof.get("backpedal", 0.78)))

	# Smooth C2 ease for Gear-3 Momentum Stride bonus on Forward speed
	var s_ease: float = _momentum_stride * _momentum_stride * (3.0 - 2.0 * _momentum_stride)
	var fwd_mult: float = lerpf(fwd_base, hero_fwd_max, s_ease)

	# Continuous C1 cosine blend across dot in [-1.0, 1.0] (zero speed cliffs when sweeping aim!)
	var bp_start: float = float(BALANCE["backpedal_blend_start"])
	var bp_end: float = float(BALANCE["backpedal_blend_end"])
	var fw_start: float = float(BALANCE["forward_blend_start"])
	var fw_end: float = float(BALANCE["forward_blend_end"])

	var speed_mult: float
	if dot <= bp_end:
		var u_bp: float = clampf((dot - bp_start) / maxf(0.001, bp_end - bp_start), 0.0, 1.0)
		var c_bp: float = 0.5 - 0.5 * cos(PI * u_bp)
		speed_mult = lerpf(hero_back, hero_strafe, c_bp)
	elif dot >= fw_start:
		var u_fw: float = clampf((dot - fw_start) / maxf(0.001, fw_end - fw_start), 0.0, 1.0)
		var c_fw: float = 0.5 - 0.5 * cos(PI * u_fw)
		speed_mult = lerpf(hero_strafe, fwd_mult, c_fw)
	else:
		speed_mult = hero_strafe

	speed_mult = clampf(speed_mult, global_floor, global_cap)
	_last_speed_mult = speed_mult
	_last_sector = sector

	return {
		"speed_mult": speed_mult,
		"sector": sector,
		"momentum_stride": _momentum_stride,
	}


# ------------------------------------------------------------------------------
# 1b. Universal Physical Inertia Burst Engine
# ------------------------------------------------------------------------------

func configure_hero_inertia(cap: float, mass_mult: float) -> void:
	var safe_cap: float = 100.0 if (is_nan(cap) or is_inf(cap)) else cap
	var safe_mass: float = 1.0 if (is_nan(mass_mult) or is_inf(mass_mult)) else mass_mult
	_inertia_cap = maxf(1.0, safe_cap)
	_inertia_mass_mult = clampf(safe_mass, 0.5, 2.0)
	_physical_inertia = clampf(_physical_inertia, 0.0, _inertia_cap)


func get_physical_inertia() -> float:
	return _physical_inertia


func get_inertia_frac() -> float:
	return clampf(_physical_inertia / maxf(1.0, _inertia_cap), 0.0, 1.0)


func add_inertia_burst(amount: float, carry_sec: float = 0.65) -> float:
	if is_nan(amount) or is_inf(amount):
		return _physical_inertia
	if amount > 0.0:
		var mass_scale: float = clampf(0.85 + 0.15 * _inertia_mass_mult, 0.80, 1.35)
		_physical_inertia = clampf(_physical_inertia + amount * mass_scale, 0.0, _inertia_cap)
		if not is_nan(carry_sec) and not is_inf(carry_sec):
			_inertia_carry_t = maxf(_inertia_carry_t, maxf(0.0, carry_sec))
	else:
		_physical_inertia = clampf(_physical_inertia + amount, 0.0, _inertia_cap)
	_momentum_stride = clampf(get_inertia_frac(), 0.0, 1.0)
	return _physical_inertia


func step_physical_inertia(
	move_dir: Vector2,
	aim_dir: Vector2,
	vel_len: float,
	base_spd: float,
	player_dt: float,
	is_airborne: bool,
	is_guarding: bool,
	on_ice: bool,
	is_downhill: bool
) -> float:
	var pdt: float = maxf(0.0, player_dt)
	var spd_ratio: float = (vel_len / base_spd) if base_spd > 0.01 else 0.0
	var m_len_sq: float = move_dir.length_squared()
	var has_move: bool = (m_len_sq >= 0.0001)
	var dot: float = 0.0
	if has_move:
		var m_norm: Vector2 = move_dir / sqrt(m_len_sq)
		var a_len_sq: float = aim_dir.length_squared()
		if a_len_sq >= 0.0001:
			dot = clampf(m_norm.dot(aim_dir / sqrt(a_len_sq)), -1.0, 1.0)
		else:
			dot = 1.0

	var unobs_min: float = float(BALANCE["momentum_unobstructed_speed_ratio"])
	var back_min: float = float(BALANCE["strafe_dot_min"])
	var fwd_min: float = float(BALANCE["forward_dot_min"])
	var runup_delay: float = float(BALANCE["inertia_runup_delay_sec"])
	var carry_grace: float = float(BALANCE["inertia_carry_grace_sec"])
	var decay_rate: float = float(BALANCE["inertia_decay_rate"])

	# Strictly ZERO gain while guarding, idle, wall-grinding, or backpedaling
	var can_gain: bool = (
		(not is_guarding)
		and has_move
		and (spd_ratio >= unobs_min)
		and (dot >= back_min)
	)

	var gained: bool = false
	if can_gain and not is_airborne:
		if dot >= fwd_min:
			_inertia_runup_t += pdt
		else:
			_inertia_runup_t = maxf(0.0, _inertia_runup_t - pdt * 2.5)

		if on_ice and spd_ratio >= 0.55:
			_physical_inertia = minf(_inertia_cap, _physical_inertia + float(BALANCE["inertia_ice_slide_rate"]) * pdt)
			_inertia_carry_t = maxf(_inertia_carry_t, carry_grace)
			gained = true
		elif is_downhill and spd_ratio >= unobs_min:
			_physical_inertia = minf(_inertia_cap, _physical_inertia + float(BALANCE["inertia_downhill_rate"]) * pdt)
			_inertia_carry_t = maxf(_inertia_carry_t, carry_grace)
			gained = true
		elif dot >= fwd_min and _inertia_runup_t >= runup_delay:
			_physical_inertia = minf(_inertia_cap, _physical_inertia + float(BALANCE["inertia_runup_rate"]) * pdt)
			_inertia_carry_t = maxf(_inertia_carry_t, 0.35)
			gained = true
	else:
		_inertia_runup_t = maxf(0.0, _inertia_runup_t - pdt * 2.5)

	if not gained:
		_inertia_carry_t = maxf(0.0, _inertia_carry_t - pdt)
		if _inertia_carry_t <= 0.0:
			var guard_mult: float = 1.5 if is_guarding else 1.0
			_physical_inertia = maxf(0.0, _physical_inertia - decay_rate * guard_mult * pdt)

	_momentum_stride = clampf(get_inertia_frac(), 0.0, 1.0)
	return _physical_inertia


func consume_physical_inertia(min_thresh: float = 30.0) -> Dictionary:
	if _physical_inertia < min_thresh:
		return {
			"triggered": false,
			"frac": get_inertia_frac(),
			"raw_inertia": _physical_inertia,
			"dmg_bonus": 0,
			"kb_mult": 1.0,
			"poise_mult": 1.0,
			"force_bonus": 0,
			"supercharged": false,
		}
	var raw: float = _physical_inertia
	var frac: float = get_inertia_frac()
	var supercharged: bool = (raw >= float(BALANCE["inertia_supercharge_thresh"]))
	_physical_inertia = 0.0
	_inertia_carry_t = 0.0
	_inertia_runup_t = 0.0
	_momentum_stride = 0.0
	return {
		"triggered": true,
		"frac": frac,
		"raw_inertia": raw,
		"dmg_bonus": maxi(1, int(round(frac * 4.0 * _inertia_mass_mult))),
		"kb_mult": lerpf(1.18, 1.48, frac) * lerpf(0.95, 1.12, clampf(_inertia_mass_mult - 0.85, 0.0, 0.5)),
		"poise_mult": lerpf(1.25, 1.85, frac),
		"force_bonus": (2 if supercharged else 1),
		"supercharged": supercharged,
	}


# ------------------------------------------------------------------------------
# 2. Cut-Plant Pivot & Momentum Transfer
# ------------------------------------------------------------------------------

func notify_cut_plant(vel_dir: Vector2, speed_ratio: float) -> void:
	_cut_plant_window_t = float(BALANCE["cut_plant_window_sec"])
	_pivot_accel_t = float(BALANCE["pivot_accel_sec"])
	_last_cut_plant_dir = vel_dir.normalized() if vel_dir.length_squared() > 0.0001 else Vector2.ZERO
	_last_cut_plant_ratio = clampf(speed_ratio, 0.0, 1.5)


func get_pivot_accel_mult() -> float:
	if _pivot_accel_t <= 0.0:
		return 1.0
	var max_dur: float = maxf(0.001, float(BALANCE["pivot_accel_sec"]))
	var cap: float = float(BALANCE["pivot_accel_cap"])
	var frac: float = clampf(_pivot_accel_t / max_dur, 0.0, 1.0)
	return clampf(1.0 + (cap - 1.0) * frac, 1.0, cap)


func consume_momentum_transfer(base_impulse: float) -> Dictionary:
	var safe_imp: float = maxf(0.0, base_impulse)
	var stride_min: float = float(BALANCE["momentum_transfer_stride_min"])
	var has_pivot: bool = _cut_plant_window_t > 0.0
	var has_stride: bool = _momentum_stride >= stride_min

	if (has_pivot or has_stride) and _momentum_transfer_cd <= 0.0:
		var mult: float
		var tag: String
		if has_pivot:
			mult = float(BALANCE["pivot_kick_mult"])
			tag = "PIVOT KICK!"
		else:
			var stride_frac: float = clampf((_momentum_stride - stride_min) / maxf(0.001, 1.0 - stride_min), 0.0, 1.0)
			mult = lerpf(
				float(BALANCE["momentum_kick_mult_min"]),
				float(BALANCE["momentum_kick_mult_max"]),
				stride_frac
			)
			tag = "MOMENTUM KICK!"

		var cd_sec: float = float(BALANCE["momentum_transfer_cd_sec"])
		var force_b: int = int(BALANCE["momentum_transfer_force_bonus"])
		_cut_plant_window_t = 0.0
		_momentum_stride = 0.0
		_physical_inertia = 0.0
		_inertia_carry_t = 0.0
		_inertia_runup_t = 0.0
		_momentum_transfer_cd = cd_sec

		return {
			"triggered": true,
			"impulse_mult": mult,
			"boosted_impulse": safe_imp * mult,
			"force_bonus": force_b,
			"tag": tag,
			"cooldown_sec": cd_sec,
		}

	return {
		"triggered": false,
		"impulse_mult": 1.0,
		"boosted_impulse": safe_imp,
		"force_bonus": 0,
		"tag": "",
		"cooldown_sec": _momentum_transfer_cd,
	}


# ------------------------------------------------------------------------------
# 3. 115 ms Input Buffer
# ------------------------------------------------------------------------------

func queue_input(action: String, payload: Dictionary = {}) -> void:
	if action == "":
		return
	_buf_action = action
	_buf_payload = payload
	_buf_ttl = float(BALANCE["input_buffer_ttl"])


func has_buffered_input(action: String = "") -> bool:
	if _buf_action == "" or _buf_ttl <= 0.0:
		return false
	if action == "":
		return true
	return _buf_action == action


func peek_buffered_input() -> Dictionary:
	if _buf_action == "" or _buf_ttl <= 0.0:
		return {}
	return {
		"action": _buf_action,
		"payload": _buf_payload,
		"ttl": _buf_ttl,
	}


func consume_buffered_input() -> Dictionary:
	if _buf_action == "" or _buf_ttl <= 0.0:
		clear_input_buffer()
		return {}
	var out: Dictionary = {
		"action": _buf_action,
		"payload": _buf_payload,
		"ttl": _buf_ttl,
	}
	clear_input_buffer()
	return out


func clear_input_buffer() -> void:
	_buf_action = ""
	_buf_ttl = 0.0
	_buf_payload = {}


# ------------------------------------------------------------------------------
# 4. On-Hit-Only Recovery Cancels & SC2 Move-Cancel
# ------------------------------------------------------------------------------

func open_hit_cancel(source_verb: String) -> void:
	var src: String = source_verb.to_upper()
	if src == "MELEE" or src == "KICK" or src == "PARRY":
		_hit_cancel_src = src
		_hit_cancel_t = float(BALANCE["hit_cancel_window_sec"])


func can_hit_cancel_into(target_verb: String) -> bool:
	if _hit_cancel_t <= 0.0 or _hit_cancel_src == "":
		return false
	var tgt: String = target_verb.to_upper()
	match _hit_cancel_src:
		"MELEE":
			# NEVER allow MELEE -> MELEE infinite spam!
			return tgt == "KICK" or tgt == "JUMP" or tgt == "SPELL" or tgt == "BELT"
		"KICK":
			return tgt == "JUMP" or tgt == "SPELL" or tgt == "BELT"
		"PARRY":
			return tgt == "MELEE" or tgt == "KICK" or tgt == "JUMP" or tgt == "SPELL" or tgt == "BELT"
		_:
			return false


func consume_hit_cancel() -> void:
	_hit_cancel_src = ""
	_hit_cancel_t = 0.0


func open_move_cancel(delay_sec: float = 0.06, window_sec: float = 0.16) -> void:
	_move_cancel_delay_t = maxf(0.0, delay_sec)
	_move_cancel_t = maxf(0.0, window_sec)


func is_move_cancel_active() -> bool:
	return _move_cancel_delay_t <= 0.0 and _move_cancel_t > 0.0


func consume_move_cancel() -> void:
	_move_cancel_delay_t = 0.0
	_move_cancel_t = 0.0


# ------------------------------------------------------------------------------
# 5. Street Fighter Frame-State COUNTER! & PUNISH! Evaluator
# ------------------------------------------------------------------------------

func evaluate_hit_state(attacker_verb: String, target: Dictionary) -> Dictionary:
	if target.is_empty():
		return _neutral_hit_state(false)

	var prop_kind: String = str(target.get("prop_kind", ""))
	if prop_kind != "" or str(target.get("kind", "")) == "PROP":
		return _neutral_hit_state(false)

	var phase: String = str(target.get("combat_phase", "IDLE")).to_upper()
	var is_boss: bool = bool(target.get("is_boss", false)) or (str(target.get("archetype", "")) == "BOSS")
	var hyper_armor: bool = bool(target.get("hyper_armor", false))
	var punish_dr_until: float = float(target.get("punish_dr_until", 0.0))

	if phase == "WINDUP":
		var verb: String = attacker_verb.to_upper()
		var is_heavy_melee: bool = (
			verb == "HEAVY_MELEE"
			or verb == "MELEE_HEAVY"
			or verb == "DASH_MELEE"
			or verb == "MAUL"
			or verb == "HEAVY"
		)
		var poised: bool = is_boss or hyper_armor
		var imp_mult: float = float(BALANCE["counter_boss_impulse_mult"]) if poised else float(BALANCE["counter_impulse_mult"])
		var b_dmg: int = int(BALANCE["counter_heavy_bonus_dmg"]) if is_heavy_melee else int(BALANCE["counter_bonus_dmg"])
		return {
			"grade": "COUNTER",
			"impulse_mult": imp_mult,
			"bonus_dmg": b_dmg,
			"hitstop_sec": float(BALANCE["counter_hitstop_sec"]),
			"focus_refund": float(BALANCE["counter_focus_refund"]),
			"armor_crack_sec": 0.0,
			"interrupt_windup": not poised,
			"set_punish_dr_until": 0.0,
			"dr_blocked": false,
		}

	if phase == "RECOVERY":
		if _clock_t >= punish_dr_until:
			var imp_mult_p: float = float(BALANCE["punish_boss_impulse_mult"]) if is_boss else float(BALANCE["punish_impulse_mult"])
			var dr_until: float = _clock_t + float(BALANCE["punish_dr_sec"])
			return {
				"grade": "PUNISH",
				"impulse_mult": imp_mult_p,
				"bonus_dmg": int(BALANCE["punish_bonus_dmg"]),
				"hitstop_sec": float(BALANCE["punish_hitstop_sec"]),
				"focus_refund": float(BALANCE["punish_focus_refund"]),
				"armor_crack_sec": float(BALANCE["punish_armor_crack_sec"]),
				"interrupt_windup": true,
				"set_punish_dr_until": dr_until,
				"dr_blocked": false,
			}
		return _neutral_hit_state(true)

	return _neutral_hit_state(false)


func _neutral_hit_state(dr_blocked: bool) -> Dictionary:
	return {
		"grade": "",
		"impulse_mult": 1.0,
		"bonus_dmg": 0,
		"hitstop_sec": 0.0,
		"focus_refund": 0.0,
		"armor_crack_sec": 0.0,
		"interrupt_windup": false,
		"set_punish_dr_until": 0.0,
		"dr_blocked": dr_blocked,
	}


# ------------------------------------------------------------------------------
# 6. Universal PERFECT PARRY! Escalating Chain Tracker
# ------------------------------------------------------------------------------

func get_current_parry_window() -> float:
	var active_chain: int = _parry_chain if _parry_chain_t > 0.0 else 0
	var windows: Array = BALANCE["parry_windows"]
	var idx: int = mini(maxi(0, active_chain), windows.size() - 1)
	return float(windows[idx])


func evaluate_perfect_parry(kind: String, time_to_impact: float) -> Dictionary:
	var kind_norm: String = kind.to_upper()
	if _parry_chain_t <= 0.0:
		_parry_chain = 0

	var window_sec: float = get_current_parry_window()
	var is_perfect: bool = (time_to_impact >= 0.0 and time_to_impact <= window_sec)
	var delta_ms: int = int(round(absf(time_to_impact) * 1000.0))

	if is_perfect:
		_parry_chain += 1
		_parry_chain_t = float(BALANCE["parry_chain_decay_sec"])

		var focus_table: Array = BALANCE["parry_focus_taper"]
		var f_idx: int = mini(maxi(0, _parry_chain - 1), focus_table.size() - 1)
		var focus_gain: float = float(focus_table[f_idx])
		var max_resets: int = int(BALANCE["parry_max_cd_resets"])
		var reset_cd: bool = (_parry_chain <= max_resets)

		return {
			"is_perfect": true,
			"kind": kind_norm,
			"chain_count": _parry_chain,
			"window_sec": window_sec,
			"hitstop_sec": float(BALANCE["parry_hitstop_sec"]),
			"focus_gain": focus_gain,
			"reset_cd": reset_cd,
			"bolt_speed_mult": float(BALANCE["parry_bolt_speed_mult"]),
			"bolt_dmg_mult": float(BALANCE["parry_bolt_dmg_mult"]),
			"delta_ms": delta_ms,
		}

	return {
		"is_perfect": false,
		"kind": kind_norm,
		"chain_count": _parry_chain,
		"window_sec": window_sec,
		"hitstop_sec": 0.0,
		"focus_gain": 0.0,
		"reset_cd": false,
		"bolt_speed_mult": 1.0,
		"bolt_dmg_mult": 1.0,
		"delta_ms": delta_ms,
	}


# ------------------------------------------------------------------------------
# 7. Mid-Air VOLLEY SPIKE! Evaluator & Rest-Decay Helper
# ------------------------------------------------------------------------------

func evaluate_volley_spike(target: Dictionary, aim_dir: Vector2) -> Dictionary:
	var max_chains: int = int(BALANCE["volley_max_chains"])
	if target.is_empty():
		return _denied_volley_spike(Vector2.ZERO, 0, false)

	var v_raw: Variant = target.get("vel", Vector2.ZERO)
	var cur_vel: Vector2 = v_raw if (v_raw is Vector2) else Vector2.ZERO
	var cur_spd: float = cur_vel.length()
	var cur_spikes: int = int(target.get("volley_spike_count", 0))

	# Immovable / dead gates
	if int(target.get("hp", 1)) <= 0 or bool(target.get("immovable", false)):
		return _denied_volley_spike(cur_vel, cur_spikes, false)
	if str(target.get("kind", "")) == "PROP":
		var pk: String = str(target.get("prop_kind", ""))
		if _IMMOVABLE_PROP_KINDS.has(pk):
			return _denied_volley_spike(cur_vel, cur_spikes, false)

	# Anti-pinball chain cap (strictly < 2 spikes per flight until body rests!)
	if cur_spikes >= max_chains:
		return _denied_volley_spike(cur_vel, cur_spikes, true)

	# Eligibility: fast-moving, rolling, or genuinely airborne target
	# (uses height_z / elev_jump_z — NEVER static terrace visual_elev_y!)
	var is_rolling: bool = bool(target.get("is_rolling", false))
	var height_z: float = float(target.get("height_z", 0.0))
	var elev_jump_z: float = float(target.get("elev_jump_z", 0.0))
	var min_spd: float = float(BALANCE["volley_min_speed"])
	var min_hz: float = float(BALANCE["volley_min_height_z"])
	var min_jz: float = float(BALANCE["volley_min_jump_z"])

	var eligible: bool = (
		cur_spd >= min_spd
		or is_rolling
		or height_z > min_hz
		or elev_jump_z > min_jz
	)
	if not eligible:
		return _denied_volley_spike(cur_vel, cur_spikes, false)

	var dir: Vector2
	if aim_dir.length_squared() > 0.0001:
		dir = aim_dir.normalized()
	elif cur_spd > 0.01:
		dir = cur_vel / cur_spd
	else:
		dir = Vector2.RIGHT

	var spd_min: float = float(BALANCE["volley_speed_min"])
	var spd_max: float = float(BALANCE["volley_speed_max"])
	var spd_mult: float = float(BALANCE["volley_speed_mult"])
	var new_spd: float = clampf(maxf(spd_min, cur_spd * spd_mult), spd_min, spd_max)
	var new_vel: Vector2 = dir * new_spd

	return {
		"is_spike": true,
		"new_vel": new_vel,
		"new_speed": new_spd,
		"force_level": int(BALANCE["volley_force_level"]),
		"hitstop_sec": float(BALANCE["volley_hitstop_sec"]),
		"focus_gain": float(BALANCE["volley_focus_gain"]),
		"next_spike_count": cur_spikes + 1,
		"capped": false,
	}


func _denied_volley_spike(cur_vel: Vector2, cur_spikes: int, capped: bool) -> Dictionary:
	return {
		"is_spike": false,
		"new_vel": cur_vel,
		"new_speed": cur_vel.length(),
		"force_level": 0,
		"hitstop_sec": 0.0,
		"focus_gain": 0.0,
		"next_spike_count": cur_spikes,
		"capped": capped,
	}


static func step_entity_volley_rest(ent: Dictionary, sim_dt: float) -> bool:
	## Advances an entity's volley rest timer; resets `volley_spike_count` to 0
	## once the body stays grounded and slower than 35 px/s for 0.35s.
	## Returns true on the exact frame `volley_spike_count` resets.
	var count: int = int(ent.get("volley_spike_count", 0))
	if count <= 0:
		if ent.has("volley_rest_t") and float(ent["volley_rest_t"]) != 0.0:
			ent["volley_rest_t"] = 0.0
		return false

	var v_raw: Variant = ent.get("vel", Vector2.ZERO)
	var spd: float = (v_raw as Vector2).length() if (v_raw is Vector2) else 0.0
	var is_rolling: bool = bool(ent.get("is_rolling", false))
	var height_z: float = float(ent.get("height_z", 0.0))
	var elev_jump_z: float = float(ent.get("elev_jump_z", 0.0))

	var rest_spd_max: float = float(BALANCE["volley_rest_speed_max"])
	var min_hz: float = float(BALANCE["volley_min_height_z"])
	var min_jz: float = float(BALANCE["volley_min_jump_z"])
	var at_rest: bool = (
		spd < rest_spd_max
		and not is_rolling
		and height_z <= min_hz
		and elev_jump_z <= min_jz
	)

	if at_rest:
		var rest_t: float = float(ent.get("volley_rest_t", 0.0)) + maxf(0.0, sim_dt)
		if rest_t >= float(BALANCE["volley_rest_sec"]):
			ent["volley_spike_count"] = 0
			ent["volley_rest_t"] = 0.0
			return true
		ent["volley_rest_t"] = rest_t
		return false

	ent["volley_rest_t"] = 0.0
	return false


# ------------------------------------------------------------------------------
# 8. Deterministic Inspection & Read-Only Getters
# ------------------------------------------------------------------------------

func get_clock_t() -> float:
	return _clock_t


func get_momentum_stride() -> float:
	return _momentum_stride


func get_last_speed_mult() -> float:
	return _last_speed_mult


func get_last_sector() -> String:
	return _last_sector


func get_debug_state() -> Dictionary:
	return {
		"clock_t": _clock_t,
		"momentum_stride": _momentum_stride,
		"last_speed_mult": _last_speed_mult,
		"last_sector": _last_sector,
		"cut_plant_window_t": _cut_plant_window_t,
		"pivot_accel_t": _pivot_accel_t,
		"pivot_accel_mult": get_pivot_accel_mult(),
		"momentum_transfer_cd": _momentum_transfer_cd,
		"buffered_action": _buf_action,
		"buffered_ttl": _buf_ttl,
		"hit_cancel_src": _hit_cancel_src,
		"hit_cancel_t": _hit_cancel_t,
		"move_cancel_delay_t": _move_cancel_delay_t,
		"move_cancel_t": _move_cancel_t,
		"move_cancel_active": is_move_cancel_active(),
		"parry_chain": _parry_chain,
		"parry_chain_t": _parry_chain_t,
		"next_parry_window": get_current_parry_window(),
		"physical_inertia": _physical_inertia,
		"inertia_cap": _inertia_cap,
		"inertia_mass_mult": _inertia_mass_mult,
		"inertia_frac": get_inertia_frac(),
		"inertia_carry_t": _inertia_carry_t,
		"inertia_runup_t": _inertia_runup_t,
	}
