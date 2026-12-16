extends RefCounted
class_name SeraphinaTech

## Kinetic Crucible v2.1 — Seraphina (Chronos Architect) Apex Tech Module
## Shift-Paused Grand Orrery Stasis Sync + Convergence Reticle + Temporal Paradox Collapse:
##   - Holding Shift pauses Stasis timers on all locked entities & projectiles
##   - Releasing Shift with 2+ charged Stasis locks unleashes them on the exact same frame
##     (single Tier I/III locks stay untouched on their normal 2.5s timer!)
##   - Diegetic Sapphire Convergence Reticle previews ray intersection & head-on convergence
##   - Converging Orrery bodies/bolts trigger a Temporal Paradox Collapse:
##     2.7-tile inward vortex pull, shield-break, -2 Armor, 22 dmg, 3x3 Seismic wall fracture,
##     +55 Focus, and instant Stasis + Prism + Kick cooldown resets!

var rt
var m: Node2D
var apex

var orrery_seq: int = 0
var _paradox_cd: float = 0.0
var _sim_time: float = 0.0
var _pulse_time: float = 0.0
var _recent_orrery_hits: Dictionary = {} # target_key -> {"group": int, "time": float, "pos": Vector2, "tp": Vector2i, "src_id": String}
var convergence_preview: Dictionary = {"valid": false, "pos": Vector2.ZERO, "lines": []}

func _init(controller, host: Node2D, apex_sys) -> void:
	rt = controller
	m = host
	apex = apex_sys

func reset_floor_state() -> void:
	orrery_seq = 0
	_paradox_cd = 0.0
	_sim_time = 0.0
	_pulse_time = 0.0
	_recent_orrery_hits.clear()
	convergence_preview = {"valid": false, "pos": Vector2.ZERO, "lines": []}

func cleanup() -> void:
	_recent_orrery_hits.clear()
	convergence_preview = {"valid": false, "pos": Vector2.ZERO, "lines": []}
	rt = null
	m = null
	apex = null

func _is_seraphina() -> bool:
	return rt != null and str(rt._pstat("quirk_id", "")) == "CHRONOS_ARCHITECT"

func _report_timing(grade: String, delta_ms: int, move_tag: String) -> void:
	if apex != null and apex.has_method("report_timing"):
		apex.report_timing(grade, delta_ms, move_tag)

func should_pause_stasis_timers() -> bool:
	return _is_seraphina() and bool(rt.focus_active)

func collect_active_stasis_locks() -> Array:
	var out: Array = []
	if rt == null or m == null:
		return out
	for e in m.entities:
		if int(e.get("hp", 0)) <= 0:
			continue
		if float(e.get("stasis_timer", 0.0)) > 0.0:
			var ep: Vector2i = e.get("pos", Vector2i.ZERO)
			var ew: Vector2 = e.get("wpos", rt._tile_center(ep))
			var sv: Vector2 = e.get("stasis_stored_vel", Vector2.ZERO)
			var sh: int = int(e.get("stasis_hits", 0))
			out.append({
				"is_proj": false,
				"ref": e,
				"wpos": ew,
				"vel": sv,
				"hits": sh,
			})
	for pr in rt.projectiles:
		if float(pr.get("stasis_timer", 0.0)) > 0.0:
			var pw: Vector2 = pr.get("wpos", Vector2.ZERO)
			var psv: Vector2 = pr.get("stasis_stored_vel", Vector2.ZERO)
			var psh: int = int(pr.get("stasis_hits", 0))
			out.append({
				"is_proj": true,
				"ref": pr,
				"wpos": pw,
				"vel": psv,
				"hits": psh,
			})
	return out

func on_focus_released() -> bool:
	if not _is_seraphina() or m == null:
		return false
	var locks: Array = collect_active_stasis_locks()
	var charged: Array = []
	for lk in locks:
		var vel_v: Vector2 = lk["vel"]
		if int(lk["hits"]) >= 1 or vel_v.length() > 40.0:
			charged.append(lk)
	# Non-destructive rule: single Stasis lock remains untouched on its normal 2.5s timer
	if charged.size() < 2:
		return false

	orrery_seq += 1
	for lk in charged:
		var ref_d: Dictionary = lk["ref"]
		ref_d["orrery_group_id"] = orrery_seq
		ref_d["orrery_release_t"] = _sim_time
		ref_d["orrery_paradox_done"] = false

	for lk in charged:
		var ref_d: Dictionary = lk["ref"]
		if bool(lk["is_proj"]):
			rt._release_stasis_projectile(ref_d)
		else:
			rt.release_stasis(ref_d)

	var lock_cnt: int = charged.size()
	var pop_tp: Vector2i = m.player_ent.get("pos", Vector2i.ZERO) if not m.player_ent.is_empty() else rt._world_to_tile(charged[0]["wpos"])
	if m.combo != null:
		m.combo.register_link("GRAND ORRERY!")
	m._spawn_popup(pop_tp, "GRAND ORRERY (%d LOCKS)!" % lock_cnt, Color("#38bdf8"))
	if m.is_sandbox_mode and m.sandbox != null:
		m.sandbox.record_physics_event("GRAND_ORRERY", float(lock_cnt), "Simultaneous %d-lock release" % lock_cnt)
	_report_timing("PERFECT", 0, "GRAND ORRERY x%d" % lock_cnt)
	convergence_preview = {"valid": false, "pos": Vector2.ZERO, "lines": []}
	return true

func compute_convergence_preview() -> Dictionary:
	var empty_res: Dictionary = {"valid": false, "pos": Vector2.ZERO, "lines": []}
	if not _is_seraphina() or m == null:
		return empty_res
	var locks: Array = collect_active_stasis_locks()
	var charged: Array = []
	for lk in locks:
		var vel_v: Vector2 = lk["vel"]
		if (int(lk["hits"]) >= 1 or vel_v.length() > 40.0) and vel_v.length() > 10.0:
			charged.append(lk)
	if charged.size() < 2:
		return empty_res

	var max_t: float = 9.5 * float(rt.TILE_SIZE)
	for i in range(charged.size()):
		var p_a: Vector2 = charged[i]["wpos"]
		var d_a: Vector2 = (charged[i]["vel"] as Vector2).normalized()
		for j in range(i + 1, charged.size()):
			var p_b: Vector2 = charged[j]["wpos"]
			var d_b: Vector2 = (charged[j]["vel"] as Vector2).normalized()
			var diff: Vector2 = p_b - p_a
			var det: float = d_a.cross(d_b)
			if absf(det) > 0.08:
				var t_a: float = diff.cross(d_b) / det
				var t_b: float = diff.cross(d_a) / det
				if t_a > 8.0 and t_b > 8.0 and t_a < max_t and t_b < max_t:
					var ix: Vector2 = p_a + d_a * t_a
					return {
						"valid": true,
						"pos": ix,
						"lines": [
							{"from_w": p_a, "to_w": ix},
							{"from_w": p_b, "to_w": ix},
						],
					}
			elif d_a.dot(d_b) < -0.85:
				# Near-antiparallel head-on pair aimed directly at each other within 34px perpendicular distance
				var dist_ab: float = diff.length()
				if dist_ab > 16.0 and dist_ab <= max_t * 2.0 and diff.dot(d_a) > 8.0 and (-diff).dot(d_b) > 8.0:
					var perp_a: float = absf(diff.cross(d_a))
					var perp_b: float = absf((-diff).cross(d_b))
					if perp_a <= 34.0 and perp_b <= 34.0:
						var ix_mid: Vector2 = (p_a + p_b) * 0.5
						return {
							"valid": true,
							"pos": ix_mid,
							"lines": [
								{"from_w": p_a, "to_w": ix_mid},
								{"from_w": p_b, "to_w": ix_mid},
							],
						}
	return empty_res

func on_orrery_entity_collision(ent_a: Dictionary, ent_b: Dictionary) -> bool:
	if m == null or rt == null or ent_a.is_empty() or ent_b.is_empty():
		return false
	var grp_a: int = int(ent_a.get("orrery_group_id", 0))
	var grp_b: int = int(ent_b.get("orrery_group_id", 0))
	var rel_a: float = float(ent_a.get("orrery_release_t", -99.0))
	var rel_b: float = float(ent_b.get("orrery_release_t", -99.0))
	var valid_a: bool = (grp_a > 0 and (_sim_time - rel_a) <= 2.2 and not bool(ent_a.get("orrery_paradox_done", false)))
	var valid_b: bool = (grp_b > 0 and (_sim_time - rel_b) <= 2.2 and not bool(ent_b.get("orrery_paradox_done", false)))

	# Case 1: Both colliding objects belong to the same active Grand Orrery volley
	if valid_a and valid_b and grp_a == grp_b:
		ent_a["orrery_paradox_done"] = true
		ent_b["orrery_paradox_done"] = true
		var wa: Vector2 = ent_a.get("wpos", rt._tile_center(ent_a.get("pos", Vector2i.ZERO)))
		var wb: Vector2 = ent_b.get("wpos", rt._tile_center(ent_b.get("pos", Vector2i.ZERO)))
		var mid_w: Vector2 = (wa + wb) * 0.5
		var tp_a: Vector2i = ent_a.get("pos", rt._world_to_tile(mid_w))
		trigger_temporal_paradox(mid_w, tp_a)
		return true

	# Case 2: One Orrery object strikes a MONSTER that another object from the same group struck within 0.24s
	var src_ent: Dictionary = {}
	var other: Dictionary = {}
	var grp: int = 0
	if valid_a and str(ent_b.get("kind", "")) == "MONSTER":
		src_ent = ent_a
		other = ent_b
		grp = grp_a
	elif valid_b and str(ent_a.get("kind", "")) == "MONSTER":
		src_ent = ent_b
		other = ent_a
		grp = grp_b
	else:
		return false

	var target_key: String = str(other.get("id", ""))
	if target_key == "":
		target_key = str(other.get("pos", Vector2i.ZERO))
	var src_key: String = str(src_ent.get("id", ""))
	var other_tp: Vector2i = other.get("pos", Vector2i.ZERO)
	var other_w: Vector2 = other.get("wpos", rt._tile_center(other_tp))

	if _recent_orrery_hits.has(target_key):
		var prev: Dictionary = _recent_orrery_hits[target_key]
		var prev_grp: int = int(prev.get("group", 0))
		var prev_t: float = float(prev.get("time", -99.0))
		var prev_src: String = str(prev.get("src_id", ""))
		if prev_grp == grp and (_sim_time - prev_t) <= 0.24 and (prev_src == "" or prev_src != src_key):
			src_ent["orrery_paradox_done"] = true
			_recent_orrery_hits.erase(target_key)
			trigger_temporal_paradox(other_w, other_tp)
			return true

	_recent_orrery_hits[target_key] = {
		"group": grp,
		"time": _sim_time,
		"pos": other_w,
		"tp": other_tp,
		"src_id": src_key,
	}
	return false

func check_paradox_proximity(_sim_dt: float) -> void:
	if m == null or rt == null or _paradox_cd > 0.0:
		return
	var active: Array = []
	for e in m.entities:
		if e == m.player_ent or int(e.get("hp", 0)) <= 0:
			continue
		if float(e.get("stasis_timer", 0.0)) > 0.0:
			continue
		var grp: int = int(e.get("orrery_group_id", 0))
		if grp <= 0 or bool(e.get("orrery_paradox_done", false)):
			continue
		var rel_t: float = float(e.get("orrery_release_t", -99.0))
		if (_sim_time - rel_t) > 2.2:
			continue
		var ew: Vector2 = e.get("wpos", rt._tile_center(e.get("pos", Vector2i.ZERO)))
		active.append({
			"ref": e,
			"group": grp,
			"rel_t": rel_t,
			"wpos": ew,
			"vel": e.get("vel", Vector2.ZERO),
		})

	for pr in rt.projectiles:
		if float(pr.get("stasis_timer", 0.0)) > 0.0:
			continue
		var grp_p: int = int(pr.get("orrery_group_id", 0))
		if grp_p <= 0 or bool(pr.get("orrery_paradox_done", false)):
			continue
		var rel_p: float = float(pr.get("orrery_release_t", -99.0))
		if (_sim_time - rel_p) > 2.2:
			continue
		active.append({
			"ref": pr,
			"group": grp_p,
			"rel_t": rel_p,
			"wpos": pr.get("wpos", Vector2.ZERO),
			"vel": pr.get("vel", Vector2.ZERO),
		})

	if active.size() < 2:
		return

	for i in range(active.size()):
		var a: Dictionary = active[i]
		var ref_a: Dictionary = a["ref"]
		if bool(ref_a.get("orrery_paradox_done", false)):
			continue
		for j in range(i + 1, active.size()):
			var b: Dictionary = active[j]
			if int(a["group"]) != int(b["group"]):
				continue
			var ref_b: Dictionary = b["ref"]
			if bool(ref_b.get("orrery_paradox_done", false)):
				continue
			var wa: Vector2 = a["wpos"]
			var wb: Vector2 = b["wpos"]
			var dist_ab: float = wa.distance_to(wb)
			if dist_ab <= 56.0:
				# Guard against instant false-trigger on release frame when adjacent locks launch directly apart
				var age_s: float = _sim_time - float(a["rel_t"])
				var va: Vector2 = a["vel"]
				var vb: Vector2 = b["vel"]
				if age_s < 0.06 and (wb - wa).dot(va - vb) < -50.0:
					continue
				ref_a["orrery_paradox_done"] = true
				ref_b["orrery_paradox_done"] = true
				var mid_w: Vector2 = (wa + wb) * 0.5
				trigger_temporal_paradox(mid_w, rt._world_to_tile(mid_w))
				return

func trigger_temporal_paradox(center_w: Vector2, center_tp: Vector2i) -> void:
	if m == null or rt == null or _paradox_cd > 0.0:
		return
	_paradox_cd = 0.25

	var radius_px: float = 2.7 * float(rt.TILE_SIZE)
	for e in m.entities.duplicate():
		if e == m.player_ent or int(e.get("hp", 0)) <= 0:
			continue
		var ep: Vector2i = e.get("pos", Vector2i.ZERO)
		var ew: Vector2 = e.get("wpos", rt._tile_center(ep))
		var dist_p: float = ew.distance_to(center_w)
		if dist_p > radius_px:
			continue
		if not m._is_immovable(e):
			var pull_dir: Vector2 = (center_w - ew).normalized() if dist_p > 2.0 else Vector2.ZERO
			rt.apply_impulse(e, pull_dir * 320.0, 5)
		if e.get("kind") == "MONSTER":
			e.erase("shield_dir")
			var arm_cur: int = int(e.get("armor", 0))
			if arm_cur > 0:
				e["armor"] = maxi(0, arm_cur - 2)
			m._damage_entity(e, 22, Color("#38bdf8"), "PARADOX -22!", true)

	if m.destruct != null:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var np: Vector2i = center_tp + Vector2i(dx, dy)
				if np.x < 0 or np.y < 0 or np.x >= m.map_w or np.y >= m.map_h:
					continue
				var hdir := Vector2i(signi(dx), signi(dy))
				if m.walls.has(np):
					m.destruct.damage_wall_at(np, 36, "SEISMIC", hdir)
				if m.doors.has(np) and not bool(m.doors[np].get("open", false)):
					m.destruct.damage_door_at(np, 36, "SEISMIC", hdir)
				if m.destruct.clutter_by_tile.has(np):
					m.destruct.damage_clutter_at(np, 24, "SEISMIC", hdir)

	# Reset Seraphina's active spell cooldowns + Kick + refund +55 Focus + Prismwright Pocket Prism charge!
	rt.ability_cd_sec.clear()
	rt.kick_cd = 0.0
	rt.refund_focus(55.0)
	m.grant_or_refill_belt_item("belt_pocket_prism", 1, true)

	if m.sfx != null:
		m.sfx.play_at("chronos_paradox", center_w, -4.0, 1.0, true)
	m.trigger_hitstop(0.064)
	m.shake_strength = maxf(m.shake_strength, 7.5)
	m._spawn_shockwave(center_tp, 195.0, Color("#38bdf8"), 0.026)
	m._spawn_hit_sparks(center_tp, Color("#38bdf8"), 28)
	if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("spawn_paradox_implosion_3d"):
		m.diorama_3d.spawn_paradox_implosion_3d(center_tp)
	if m.combo != null:
		m.combo.register_link("TEMPORAL PARADOX!")
	m._spawn_popup(center_tp, "TEMPORAL PARADOX COLLAPSE!", Color("#38bdf8"))
	if m.is_sandbox_mode and m.sandbox != null:
		m.sandbox.record_physics_event("TEMPORAL_PARADOX", 22.0, "Grand Orrery vector convergence")
	_report_timing("PERFECT", 0, "TEMPORAL PARADOX")
	m._refresh_hud()

func step(real_dt: float, sim_dt: float, _focus_active: bool, _was_focus_active: bool) -> void:
	_pulse_time += real_dt
	_sim_time += sim_dt
	if _paradox_cd > 0.0:
		_paradox_cd = maxf(0.0, _paradox_cd - real_dt)
	if not _recent_orrery_hits.is_empty():
		for tk_raw in _recent_orrery_hits.keys().duplicate():
			var rec: Dictionary = _recent_orrery_hits[tk_raw]
			if (_sim_time - float(rec.get("time", -99.0))) > 0.50:
				_recent_orrery_hits.erase(tk_raw)
	convergence_preview = compute_convergence_preview()
	check_paradox_proximity(sim_dt)

func append_indicators(out: Array) -> void:
	if rt == null or m == null:
		return
	if should_pause_stasis_timers():
		var locks: Array = collect_active_stasis_locks()
		var pulse_p: float = 0.5 + 0.5 * sin(_pulse_time * 8.0)
		for lk in locks:
			var ref_d: Dictionary = lk["ref"]
			var hz: float = float(ref_d.get("height_z", 0.35 if bool(lk["is_proj"]) else 0.06))
			out.append({
				"kind": "RING",
				"wpos": lk["wpos"],
				"height_z": hz,
				"radius_px": 30.0 + pulse_p * 5.0,
				"color": Color("#fbbf24"),
				"alpha": 0.78 + 0.18 * pulse_p,
				"pulse": pulse_p,
			})

	if bool(convergence_preview.get("valid", false)):
		var pulse_c: float = 0.5 + 0.5 * sin(_pulse_time * 14.0)
		var conv_pos: Vector2 = convergence_preview.get("pos", Vector2.ZERO)
		out.append({
			"kind": "RING",
			"wpos": conv_pos,
			"height_z": 0.12,
			"radius_px": 34.0 + pulse_c * 10.0,
			"color": Color("#38bdf8"),
			"alpha": 0.84 + 0.16 * pulse_c,
			"pulse": 0.5 + 0.5 * pulse_c,
		})
		var lines_arr: Array = convergence_preview.get("lines", [])
		for ln_d in lines_arr:
			out.append({
				"kind": "LINE",
				"from_w": ln_d["from_w"],
				"to_w": ln_d["to_w"],
				"color": Color("#38bdf8"),
				"alpha": 0.72 + 0.20 * pulse_c,
			})
