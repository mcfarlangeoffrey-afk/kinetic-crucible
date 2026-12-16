class_name TrajectoryPredictor
extends RefCounted

## Kinetic Crucible v2.1 — Critically Damped Future Trajectory Predictor
## =====================================================================
## Predicts future character-local root positions (x, z) and facing directions
## (fx, fz) at +0.20s, +0.40s, +0.60s using Daniel Holden's exact critically
## damped velocity spring tuned per hero weight class and floor surface (dry
## stone, slippery ICE/OIL, wading WATER).

const SAMPLE_TIMES: Array[float] = [0.20, 0.40, 0.60]

var vel_halflife: float = 0.14
var rot_halflife: float = 0.11

var sim_vel_xz: Vector2 = Vector2.ZERO
var sim_acc_xz: Vector2 = Vector2.ZERO
var prev_world_vel_xz: Vector2 = Vector2.ZERO
var smoothed_world_accel_xz: Vector2 = Vector2.ZERO

# Pre-allocated scratch arrays
var _tmp_xv: Array = [Vector3.ZERO, Vector3.ZERO]


func configure_for_character(hero_id: String, archetype: String) -> void:
	if hero_id == "night_veil" or archetype == "GOBLIN":
		vel_halflife = 0.105
		rot_halflife = 0.085
	elif hero_id == "crag_forge" or archetype in ["BOSS", "FOUNDRY_BRUTE"]:
		vel_halflife = 0.185
		rot_halflife = 0.145
	elif hero_id == "rime_court":
		vel_halflife = 0.135
		rot_halflife = 0.105
	else:
		vel_halflife = 0.140
		rot_halflife = 0.110


func update_kinematics(world_vel_xz: Vector2, dt: float) -> void:
	var safe_dt: float = maxf(dt, 0.004)
	var raw_acc: Vector2 = (world_vel_xz - prev_world_vel_xz) / safe_dt
	# Clamp impulse spikes (e.g., teleport/blink/spawn) so lean springs never explode
	if raw_acc.length() > 32.0:
		raw_acc = raw_acc.normalized() * 32.0
	smoothed_world_accel_xz = smoothed_world_accel_xz.lerp(raw_acc, clampf(safe_dt * 12.0, 0.0, 1.0))
	prev_world_vel_xz = world_vel_xz
	sim_vel_xz = world_vel_xz
	sim_acc_xz = smoothed_world_accel_xz


func predict_local_trajectory_into(
	cur_vel_xz: Vector2,
	desired_vel_xz: Vector2,
	cur_yaw: float,
	desired_yaw: float,
	surface_kind: String,
	out_raw_feat: PackedFloat32Array
) -> void:
	## Fills out_raw_feat[0..11]:
	##   [0..5]:  future local (x, z) positions at +0.20s, +0.40s, +0.60s
	##   [6..11]: future local (fx, fz) facing unit vectors at +0.20s, +0.40s, +0.60s
	## Godot rig convention: +Z = forward (sin(yaw), cos(yaw)), +X = character's left (cos(yaw), -sin(yaw)).
	var eff_hl: float = vel_halflife
	if surface_kind == "ICE":
		eff_hl = maxf(vel_halflife * 2.4, 0.34)
	elif surface_kind == "OIL":
		eff_hl = maxf(vel_halflife * 1.45, 0.21)
	elif surface_kind == "WET":
		eff_hl = vel_halflife * 1.15

	var y_v: float = (MotionKernel.LN2_4 * 0.5) / maxf(eff_hl, 0.02)
	var y_r: float = (MotionKernel.LN2_4 * 0.5) / maxf(rot_halflife, 0.02)

	# World-space critically damped spring from cur_vel -> desired_vel (integrated analytically for position!)
	var v0_err: Vector2 = cur_vel_xz - desired_vel_xz
	var a0: Vector2 = sim_acc_xz * 0.35
	var j1_v: Vector2 = a0 + v0_err * y_v

	# World-space forward & left basis at t = 0
	var s_y: float = sin(cur_yaw)
	var c_y: float = cos(cur_yaw)
	# World vector (wx, wz) -> character-local:
	#   local_z = wx * sin(yaw) + wz * cos(yaw)  (+Z = forward)
	#   local_x = wx * cos(yaw) - wz * sin(yaw)  (+X = left, matches Godot Basis(UP, yaw).x = (cos, 0, -sin))
	var yaw_err: float = wrapf(cur_yaw - desired_yaw, -PI, PI)

	for si in range(3):
		var t: float = SAMPLE_TIMES[si]
		var e_v: float = exp(-minf(y_v * t, 40.0))
		# Analytical integral of v(u) = desired_vel + e^(-y*u)*(v0_err + j1_v*u) from 0..t:
		var inv_y: float = 1.0 / maxf(y_v, 1e-4)
		var int_e: float = (1.0 - e_v) * inv_y
		var int_te: float = (1.0 - e_v * (1.0 + y_v * t)) * inv_y * inv_y
		var world_disp: Vector2 = desired_vel_xz * t + v0_err * int_e + j1_v * int_te

		var loc_x: float = world_disp.x * c_y - world_disp.y * s_y
		var loc_z: float = world_disp.x * s_y + world_disp.y * c_y
		out_raw_feat[si * 2] = loc_x
		out_raw_feat[si * 2 + 1] = loc_z

		# Critically damped future yaw relative to cur_yaw
		var e_r: float = exp(-minf(y_r * t, 40.0))
		var future_yaw: float = desired_yaw + yaw_err * e_r * (1.0 + y_r * t)
		var rel_yaw: float = wrapf(future_yaw - cur_yaw, -PI, PI)
		out_raw_feat[6 + si * 2] = sin(rel_yaw)
		out_raw_feat[6 + si * 2 + 1] = cos(rel_yaw)
