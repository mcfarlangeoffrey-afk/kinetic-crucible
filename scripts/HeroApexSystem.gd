extends RefCounted
class_name HeroApexSystem

## Modular Coordinator for Kinetic Crucible's 4 Radically Asymmetrical Hero Special-Move Modules
## Owns TorvaldTech, NyxTech, VesperTech, and SeraphinaTech, plus live timing telemetry
## and diegetic 3D Timing Halo / Convergence Reticle synchronization.

const NyxTechScript = preload("res://scripts/heroes/NyxTech.gd")
const VesperTechScript = preload("res://scripts/heroes/VesperTech.gd")
const SeraphinaTechScript = preload("res://scripts/heroes/SeraphinaTech.gd")

var rt = null
var m: Node2D = null

var torvald = null # Retired in favor of universal MartialComboSystem
var nyx = null
var vesper = null
var seraphina = null

var last_timing_grade: String = ""
var last_timing_delta_ms: int = 0
var last_timing_move: String = ""

var _indicators_buf: Array = []

func _init(controller, host: Node2D) -> void:
	rt = controller
	m = host
	nyx = NyxTechScript.new(rt, m, self)
	vesper = VesperTechScript.new(rt, m, self)
	seraphina = SeraphinaTechScript.new(rt, m, self)

func reset_floor_state() -> void:
	last_timing_grade = ""
	last_timing_delta_ms = 0
	last_timing_move = ""
	_indicators_buf.clear()
	if torvald != null:
		torvald.reset_floor_state()
	if nyx != null:
		nyx.reset_floor_state()
	if vesper != null:
		vesper.reset_floor_state()
	if seraphina != null:
		seraphina.reset_floor_state()
	if m != null and m.diorama_3d != null and m.diorama_3d.has_method("sync_apex_indicators_3d"):
		m.diorama_3d.sync_apex_indicators_3d([])

func cleanup() -> void:
	if torvald != null and torvald.has_method("cleanup"):
		torvald.cleanup()
	if nyx != null and nyx.has_method("cleanup"):
		nyx.cleanup()
	if vesper != null and vesper.has_method("cleanup"):
		vesper.cleanup()
	if seraphina != null and seraphina.has_method("cleanup"):
		seraphina.cleanup()
	torvald = null
	nyx = null
	vesper = null
	seraphina = null
	rt = null
	m = null
	_indicators_buf.clear()

func step(real_dt: float, sim_dt: float, focus_active: bool, was_focus_active: bool) -> void:
	if m == null or rt == null or m.player_ent.is_empty():
		return
	if focus_active and not was_focus_active:
		if torvald != null:
			torvald.on_focus_pressed()
	elif not focus_active and was_focus_active:
		if seraphina != null:
			seraphina.on_focus_released()

	if torvald != null:
		torvald.step(real_dt, sim_dt, focus_active, was_focus_active)
	if nyx != null:
		nyx.step(real_dt, sim_dt, focus_active, was_focus_active)
	if vesper != null:
		vesper.step(real_dt, sim_dt, focus_active, was_focus_active)
	if seraphina != null:
		seraphina.step(real_dt, sim_dt, focus_active, was_focus_active)

	_indicators_buf.clear()
	if torvald != null:
		torvald.append_indicators(_indicators_buf)
	if nyx != null:
		nyx.append_indicators(_indicators_buf)
	if vesper != null:
		vesper.append_indicators(_indicators_buf)
	if seraphina != null:
		seraphina.append_indicators(_indicators_buf)
	if rt != null and rt.get("martial_combos") != null:
		rt.martial_combos.append_indicators(_indicators_buf)
	if rt != null and rt.has_method("append_combat_indicators"):
		rt.append_combat_indicators(_indicators_buf)

	if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("sync_apex_indicators_3d"):
		m.diorama_3d.sync_apex_indicators_3d(_indicators_buf)

func get_active_time_scale_override() -> float:
	var best: float = -1.0
	if torvald != null:
		var t_ts: float = float(torvald.get_time_scale_override())
		if t_ts > 0.0 and (best < 0.0 or t_ts < best):
			best = t_ts
	if nyx != null:
		var n_ts: float = float(nyx.get_time_scale_override())
		if n_ts > 0.0 and (best < 0.0 or n_ts < best):
			best = n_ts
	return best

func is_noise_muted() -> bool:
	return nyx != null and bool(nyx.is_noise_muted())

func report_timing(grade: String, delta_ms: int, move_tag: String) -> void:
	last_timing_grade = grade
	last_timing_delta_ms = delta_ms
	last_timing_move = move_tag
	if m != null and m.is_sandbox_mode and m.sandbox != null and m.sandbox.has_method("record_timing_feedback"):
		m.sandbox.record_timing_feedback(grade, delta_ms, move_tag)
