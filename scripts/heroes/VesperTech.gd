extends RefCounted
class_name VesperTech

## Kinetic Crucible v2.x — Vesper (Crucible Alchemist) Tech Module
## LMB is standardized to a melee weapon strike with his Brass Bellows;
## the Bandolier vial-throw & Sky Catalysis intercept hooks are cleanly paused for future combos.

var rt
var m: Node2D
var apex

var pogo_used_in_air: bool = false
var _pulse_time: float = 0.0

func _init(controller, host: Node2D, apex_sys) -> void:
	rt = controller
	m = host
	apex = apex_sys

func reset_floor_state() -> void:
	pogo_used_in_air = false
	_pulse_time = 0.0

func cleanup() -> void:
	rt = null
	m = null
	apex = null

func step(real_dt: float, _sim_dt: float, _focus_active: bool, _was_focus_active: bool) -> void:
	_pulse_time += real_dt
	if rt != null and float(rt.player_arc_height_z) <= 0.01:
		pogo_used_in_air = false

func try_intercept_flask_with_spark(_aim_w: Vector2) -> bool:
	return false

func try_intercept_flask_with_bellows(_origin_w: Vector2, _cone_dir: Vector2) -> bool:
	return false

func try_aerial_blast_pogo(_aim_dir: Vector2) -> bool:
	return false

func append_indicators(_out: Array) -> void:
	return
