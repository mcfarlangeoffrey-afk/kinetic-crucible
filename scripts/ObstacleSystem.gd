extends RefCounted
class_name ObstacleSystem

## Kinetic Crucible — Clockwork Foundry Obstacle Engine (6 Systemic Double-Duty Hazards)
## Every obstacle operates on `sim_dt` (slowed cleanly by Shift Bullet-Time), scales with
## map Difficulty (Standard / Hard / Apex), affects BOTH Player & Enemies symmetrically,
## integrates with Space Momentum Jump (`height_z > 0.14m`), LMB Parry, Elements & Destructibility,
## and renders cleanly in both True 3D Diorama and HD-2D Classic with ZERO extra OmniLight3Ds!

const TILE_SIZE := 48.0
const TILE_3D := 2.0
const SCALE_2D_TO_3D := TILE_3D / TILE_SIZE
const Builder = preload("res://scripts/Diorama3DBuilder.gd")

const SAW_DECK_Z := 0.42
const SHUTTLE_DECK_Z := 0.16
const HOIST_DECK_Z := 0.08

var m: Node2D = null
var _root_3d: Node3D = null
var _shared_mats_3d: Dictionary = {}
var _shared_meshes_3d: Dictionary = {}
var _press_archways_3d: Array = [] # Array of { "node": Node3D, "tiles": Array[Vector2i] }
var _press_vis_sig: int = -1
var _step_jam_ents: Array = []
var _step_jam_wpos: PackedVector2Array = PackedVector2Array()
var _step_saw_prop_ents: Array = []
var _step_saw_prop_wpos: PackedVector2Array = PackedVector2Array()
var _step_actor_ents: Array = []
var _step_actor_wpos: PackedVector2Array = PackedVector2Array()
var _step_gw_wpos: PackedVector2Array = PackedVector2Array()
var _step_gw_slab_trig: PackedByteArray = PackedByteArray()
var _step_geom_sig: int = -1
var _step_vis_sig: int = -1
var _step_ticks_ms: float = 0.0
var _sim_time_ms: float = 0.0
var _step_d3_active: bool = false
var _step_in_frame: bool = false
var _loop_sync_accum: float = 0.10
var _loop_ww_active: bool = false
var _loop_saw_active: bool = false
var _loop_mol_active: bool = false
var _loop_el_active: bool = false
var _active_slag_waves: Array = [] # Array of { "tiles": Array[Vector2i], "elapsed": float, "duration": float, "hit_ids": Dictionary }

func _init(host: Node2D) -> void:
	m = host

func cleanup() -> void:
	clear()
	_shared_mats_3d.clear()
	_shared_meshes_3d.clear()
	_press_archways_3d.clear()
	_step_jam_ents.clear()
	_step_jam_wpos.clear()
	_step_saw_prop_ents.clear()
	_step_saw_prop_wpos.clear()
	_step_actor_ents.clear()
	_step_actor_wpos.clear()
	_step_gw_wpos.clear()
	_step_gw_slab_trig.clear()
	_press_vis_sig = -1
	_step_vis_sig = -1
	_step_geom_sig = -1
	_sim_time_ms = 0.0
	_step_ticks_ms = 0.0
	_root_3d = null

func clear() -> void:
	_stop_foundry_loops(0.12)
	_loop_sync_accum = 0.10
	_sim_time_ms = 0.0
	_step_ticks_ms = 0.0
	_active_slag_waves.clear()
	if m != null:
		for ob in m.obstacles:
			# Revert any temporary slag-sluice molten tiles before clearing floor obstacles
			var tmp_sl: Variant = ob.get("sluice_temp_tiles")
			if tmp_sl is Dictionary and m.get("hot_casting_beds") is Dictionary:
				for tp_clr in (tmp_sl as Dictionary).keys():
					(m.hot_casting_beds as Dictionary).erase(tp_clr)
			var n2: Variant = ob.get("node2d")
			if is_instance_valid(n2):
				(n2 as Node).queue_free()
			var sw2: Variant = ob.get("switch_node2d")
			if is_instance_valid(sw2):
				(sw2 as Node).queue_free()
			var n3: Variant = ob.get("node3d")
			if is_instance_valid(n3):
				(n3 as Node).queue_free()
			var sw3: Variant = ob.get("switch_node3d")
			if is_instance_valid(sw3):
				(sw3 as Node).queue_free()
			_release_sluice_dup_mat(ob)
		m.obstacles.clear()
	_press_archways_3d.clear()
	if _root_3d != null and is_instance_valid(_root_3d):
		for ch in _root_3d.get_children():
			ch.queue_free()

func setup_floor(obs_specs: Array) -> void:
	clear()
	if m == null:
		return
	for idx in range(obs_specs.size()):
		var spec: Dictionary = obs_specs[idx]
		var kind: String = str(spec.get("kind", "FLAME_VENT"))
		var pos: Vector2i = spec.get("pos", Vector2i(5, 5))
		var dir: Vector2i = spec.get("dir", Vector2i(1, 0))
		if dir == Vector2i.ZERO:
			dir = Vector2i(1, 0)
		var def_period: float = 6.0 if kind == "BELLOWS_DAMPER" else (5.5 if kind == "SLAG_SLUICE" else 3.4)
		var def_len: int = 4 if (kind == "BELLOWS_DAMPER" or kind == "SLAG_SLUICE") else 3
		var period: float = maxf(0.75, float(spec.get("period", def_period)))
		var active_dur: float = clampf(float(spec.get("active_dur", 1.0)), 0.22, period * 0.85)
		var phase: float = fposmod(float(spec.get("phase", 0.0)), period)
		var length: int = clampi(int(spec.get("length", def_len)), 1, 8)
		var sw_pos: Vector2i = spec.get("linked_switch_pos", Vector2i(-1, -1))
		var start_open: bool = bool(spec.get("start_open", false))

		var ob: Dictionary = {
			"id": str(spec.get("id", "obs_%d" % idx)),
			"kind": kind,
			"pos": pos,
			"dir": dir,
			"length": length,
			"period": period,
			"active_dur": active_dur,
			"phase": phase,
			"clock": phase,
			"damage": int(spec.get("damage", 6)),
			"linked_switch_pos": sw_pos,
			"start_open": start_open,
			"switch_pressed": false,
			"state": "IDLE", # IDLE | TELEGRAPH | ACTIVE | JAMMED | QUENCHED | DESTROYED | SHAKING | COLLAPSED
			"is_open": start_open,
			"open_frac": 1.0 if start_open else 0.0,
			"crank_frac": 0.0,
			"crumble_timer": 0.0,
			"respawn_timer": 0.0,
			"quench_timer": 0.0,
			"suppress_timer": 0.0,
			"hp": 40 if kind == "SHOCK_COIL" else 999,
			"max_hp": 40 if kind == "SHOCK_COIL" else 999,
			"destroyed": false,
			"jammed": false,
			"heavy_jammed": false,
			"rope_snapped": false,
			"saw_t": fposmod(phase / maxf(0.5, period), 1.0),
			"saw_dir_sign": 1.0,
			"saw_wpos": _tile_center(pos),
			"saw_parry_cd": 0.0,
			"pulse_fired_id": -1,
			"cycle_count": 0,
			"hit_cds": {}, # entity_id -> float sec
			"vault_pop_cd": 0.0,
			"node2d": null,
			"switch_node2d": null,
			"node3d": null,
			"switch_node3d": null,
			"_pos_w": _tile_center(pos),
			"_sw_w": _tile_center(sw_pos) if sw_pos != Vector2i(-1, -1) else Vector2.ZERO,
		}
		if kind == "CRUMBLING_SLAB":
			ob["state"] = "INTACT"
		elif kind == "DRAWBRIDGE" or kind == "WINCH_GATE":
			ob["is_open"] = start_open
			ob["open_frac"] = 1.0 if start_open else 0.0
			ob["state"] = "OPEN" if start_open else "CLOSED"
		elif kind == "SEAL_LOCK":
			ob["is_open"] = false
			ob["open_frac"] = 0.0
			ob["crank_frac"] = 0.0
			ob["state"] = "CLOSED"
		elif kind == "SAW_TRACK":
			var saw_lane: Array[Vector2i] = get_obstacle_lane_tiles(ob)
			var base_e: int = _compute_lane_base_elev(ob, saw_lane)
			var start_w: Vector2 = _tile_center(saw_lane[0]) if not saw_lane.is_empty() else _tile_center(pos)
			var end_w: Vector2 = _tile_center(saw_lane[saw_lane.size() - 1]) if not saw_lane.is_empty() else start_w
			var init_w: Vector2 = start_w.lerp(end_w, float(ob["saw_t"]))
			ob["base_elev"] = base_e
			ob["saw_wpos"] = init_w
			ob["plat_prev_wpos"] = init_w
			ob["plat_wpos"] = init_w
			ob["plat_delta_wpos"] = Vector2.ZERO
			ob["plat_base_y3"] = Builder.elev_to_y(base_e)
			ob["plat_deck_z"] = SAW_DECK_Z
			ob["plat_radius"] = 22.0
			ob["state"] = "ACTIVE"
		elif kind == "RAIL_SHUTTLE":
			var sh_lane: Array[Vector2i] = get_obstacle_lane_tiles(ob)
			var base_es: int = _compute_lane_base_elev(ob, sh_lane)
			var cyc_s: Dictionary = _eval_shuttle_cycle(phase, period, active_dur)
			var st_s: float = float(cyc_s["t"])
			var sw0: Vector2 = _tile_center(sh_lane[0]) if not sh_lane.is_empty() else _tile_center(pos)
			var sw1: Vector2 = _tile_center(sh_lane[sh_lane.size() - 1]) if not sh_lane.is_empty() else sw0
			var init_sw: Vector2 = sw0.lerp(sw1, st_s)
			ob["base_elev"] = base_es
			ob["shuttle_t"] = st_s
			ob["docked_end"] = int(cyc_s["docked"])
			ob["state"] = str(cyc_s["state"])
			ob["plat_prev_wpos"] = init_sw
			ob["plat_wpos"] = init_sw
			ob["plat_delta_wpos"] = Vector2.ZERO
			ob["plat_base_y3"] = Builder.elev_to_y(base_es)
			ob["plat_deck_z"] = SHUTTLE_DECK_Z
			ob["plat_radius"] = 26.0
		elif kind == "FORGE_HOIST":
			var eb: Vector2i = _compute_hoist_elev_bounds(ob)
			var cyc_h: Dictionary = _eval_shuttle_cycle(phase, period, active_dur)
			var ht0: float = float(cyc_h["t"])
			var hw0: Vector2 = _tile_center(pos)
			ob["elev_lo"] = eb.x
			ob["elev_hi"] = eb.y
			ob["base_elev"] = eb.x
			ob["hoist_t"] = ht0
			ob["hoist_snap_t"] = 0.0
			ob["hoist_snap_dur"] = 0.45
			ob["hoist_snap_from"] = ht0
			ob["hoist_snap_to"] = ht0
			ob["docked_end"] = int(cyc_h["docked"])
			ob["state"] = str(cyc_h["state"])
			ob["plat_prev_wpos"] = hw0
			ob["plat_wpos"] = hw0
			ob["plat_delta_wpos"] = Vector2.ZERO
			ob["plat_base_y3"] = lerpf(Builder.elev_to_y(eb.x), Builder.elev_to_y(eb.y), ht0)
			ob["plat_deck_z"] = HOIST_DECK_Z
			ob["plat_radius"] = 26.0
		elif kind == "BELLOWS_DAMPER":
			ob["state"] = "IDLE"
			ob["overstoke_timer"] = 0.0
			ob["overstoke_triggered"] = false
		elif kind == "SLAG_SLUICE":
			ob["state"] = "IDLE"
			ob["sluice_timer"] = 0.0
			ob["sluice_progress"] = 0.0
			ob["sluice_active_tiles"] = []
			ob["sluice_temp_tiles"] = {}
		elif kind == "SLAG_SEALED_GATE":
			ob["is_open"] = false
			ob["open_frac"] = 0.0
			ob["state"] = "CLOSED"
		elif kind == "SABOTEUR_PULLEY":
			ob["state"] = "IDLE"
			ob["used"] = false
		m.obstacles.append(ob)
		_spawn_2d_visual(ob)

# ------------------------------------------------------------------------------
# Moving Platform Queries & Helpers (Shared Contract with Renderer & Controller)
# ------------------------------------------------------------------------------

func _eval_shuttle_cycle(clk: float, period: float, dwell: float) -> Dictionary:
	var v: Vector3 = _eval_shuttle_cycle_v3(clk, period, dwell)
	return {"t": v.x, "docked": int(v.y), "state": "ACTIVE" if v.z > 0.5 else "IDLE"}

func _eval_shuttle_cycle_v3(clk: float, period: float, dwell: float) -> Vector3:
	var p_eff: float = maxf(0.75, period)
	var d_eff: float = clampf(dwell, 0.15, p_eff * 0.42)
	var travel: float = maxf(0.16, (p_eff - 2.0 * d_eff) * 0.5)
	var c: float = fposmod(clk, p_eff)
	if c < d_eff:
		return Vector3(0.0, 0.0, 0.0)
	elif c < d_eff + travel:
		var u1: float = clampf((c - d_eff) / travel, 0.0, 1.0)
		return Vector3(0.5 - 0.5 * cos(u1 * PI), -1.0, 1.0)
	elif c < 2.0 * d_eff + travel:
		return Vector3(1.0, 1.0, 0.0)
	else:
		var u2: float = clampf((c - (2.0 * d_eff + travel)) / travel, 0.0, 1.0)
		return Vector3(0.5 + 0.5 * cos(u2 * PI), -1.0, 1.0)

func _compute_lane_base_elev(ob: Dictionary, lane_in: Array[Vector2i] = []) -> int:
	if m == null:
		return 1
	if _step_in_frame and int(ob.get("_be_fast_sig", -2)) == _step_geom_sig:
		return int(ob["_cached_base_elev"])
	var c_wsz: int = m.walls.size()
	var c_csz: int = m.chasms.size()
	if ob.has("_cached_base_elev") and int(ob.get("_cached_be_wsz", -1)) == c_wsz and int(ob.get("_cached_be_csz", -1)) == c_csz:
		if _step_in_frame:
			ob["_be_fast_sig"] = _step_geom_sig
		return int(ob["_cached_base_elev"])
	var lane: Array[Vector2i] = lane_in if not lane_in.is_empty() else get_obstacle_lane_tiles(ob)
	var best_e: int = -1
	for tp in lane:
		if not m.chasms.has(tp) and not m.walls.has(tp):
			best_e = maxi(best_e, m._get_elev(tp))
	if best_e >= 0:
		ob["_cached_base_elev"] = best_e
		ob["_cached_be_wsz"] = c_wsz
		ob["_cached_be_csz"] = c_csz
		ob["_be_fast_sig"] = _step_geom_sig if _step_in_frame else -2
		return best_e
	# Fallback: inspect non-chasm cardinal rims bordering the lane endpoints
	for tp in lane:
		for d4 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var np: Vector2i = tp + d4
			if np.x >= 0 and np.y >= 0 and np.x < m.map_w and np.y < m.map_h:
				if not m.chasms.has(np) and not m.walls.has(np):
					best_e = maxi(best_e, m._get_elev(np))
	var res_e: int = best_e if best_e >= 0 else 1
	ob["_cached_base_elev"] = res_e
	ob["_cached_be_wsz"] = c_wsz
	ob["_cached_be_csz"] = c_csz
	ob["_be_fast_sig"] = _step_geom_sig if _step_in_frame else -2
	return res_e

func _compute_hoist_elev_bounds(ob: Dictionary) -> Vector2i:
	var op: Vector2i = ob["pos"]
	var span_len: int = maxi(1, int(ob.get("length", 2)))
	if m == null:
		return Vector2i(0, clampi(span_len, 1, 4))
	var min_e: int = 99
	var max_e: int = -1
	for d4 in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var np: Vector2i = op + d4
		if np.x < 0 or np.y < 0 or np.x >= m.map_w or np.y >= m.map_h:
			continue
		if m.walls.has(np) or m.chasms.has(np):
			continue
		var ev: int = m._get_elev(np)
		min_e = mini(min_e, ev)
		max_e = maxi(max_e, ev)
	if min_e > max_e:
		var self_e: int = clampi(m._get_elev(op), 0, 3)
		return Vector2i(self_e, clampi(self_e + span_len, self_e + 1, 4))
	if max_e > min_e:
		return Vector2i(min_e, max_e)
	if min_e >= 4:
		return Vector2i(clampi(4 - span_len, 0, 3), 4)
	return Vector2i(min_e, clampi(min_e + span_len, min_e + 1, 4))

func get_platform_by_id(plat_id: String) -> Dictionary:
	if m == null or plat_id == "" or m.obstacles.is_empty():
		return {}
	for ob in m.obstacles:
		if str(ob.get("id", "")) == plat_id:
			var ok: String = str(ob.get("kind", ""))
			if ok in ["SAW_TRACK", "RAIL_SHUTTLE", "FORGE_HOIST"]:
				return ob
	return {}

func get_platform_deck_info(ob: Dictionary) -> Dictionary:
	if ob.is_empty():
		return {}
	return {
		"id": str(ob.get("id", "")),
		"kind": str(ob.get("kind", "")),
		"wpos": ob.get("plat_wpos", _tile_center(ob.get("pos", Vector2i.ZERO))) as Vector2,
		"delta_wpos": ob.get("plat_delta_wpos", Vector2.ZERO) as Vector2,
		"base_y3": float(ob.get("plat_base_y3", 0.0)),
		"deck_z": float(ob.get("plat_deck_z", 0.0)),
		"radius": float(ob.get("plat_radius", 24.0)),
		"elev_lo": int(ob.get("elev_lo", 0)),
		"elev_hi": int(ob.get("elev_hi", 0)),
		"hoist_t": float(ob.get("hoist_t", 0.0)),
	}

func get_rideable_platform_under(
	wpos: Vector2,
	cur_base_y3: float,
	height_z: float,
	vel_z: float,
	active_plat_id: String = "",
	allow_step_on: bool = true,
	extra_rim_px: float = 0.0
) -> Dictionary:
	if m == null or m.obstacles.is_empty():
		return {}
	var best_ob: Dictionary = {}
	var best_d2: float = 1e12
	var rim_pad: float = clampf(extra_rim_px, 0.0, 10.0)
	for ob in m.obstacles:
		if bool(ob.get("destroyed", false)):
			continue
		var ok: String = str(ob.get("kind", ""))
		if not (ok in ["SAW_TRACK", "RAIL_SHUTTLE", "FORGE_HOIST"]):
			continue
		var pw: Vector2 = ob.get("plat_wpos", _tile_center(ob["pos"])) as Vector2
		var prad: float = float(ob.get("plat_radius", 24.0)) + rim_pad
		var d2: float = wpos.distance_squared_to(pw)
		if d2 > prad * prad:
			continue
		var p_y3: float = float(ob.get("plat_base_y3", 0.0))
		var oid: String = str(ob.get("id", ""))
		var is_active: bool = (active_plat_id != "" and oid == active_plat_id)
		var matched: bool = false
		if ok == "SAW_TRACK":
			if absf(cur_base_y3 - p_y3) <= 1.35 and (is_active or (height_z >= 0.28 and vel_z <= 0.65)):
				matched = true
		elif ok == "RAIL_SHUTTLE":
			if absf(cur_base_y3 - p_y3) <= 1.35 and (is_active or allow_step_on or (height_z >= 0.08 and vel_z <= 0.65)):
				matched = true
		elif ok == "FORGE_HOIST":
			if is_active or (absf(cur_base_y3 - p_y3) <= 0.72 and allow_step_on) or (cur_base_y3 >= p_y3 - 0.55 and height_z >= 0.08 and vel_z <= 0.65):
				matched = true
		if matched:
			if is_active:
				return ob
			if d2 < best_d2:
				best_d2 = d2
				best_ob = ob
	return best_ob

func is_point_on_rideable_platform(wpos: Vector2, cur_base_y3: float = -99.0, include_saw_top: bool = false) -> bool:
	if m == null or m.obstacles.is_empty():
		return false
	for ob in m.obstacles:
		if bool(ob.get("destroyed", false)):
			continue
		var ok: String = str(ob.get("kind", ""))
		if ok == "SAW_TRACK" and not include_saw_top:
			continue
		if not (ok in ["SAW_TRACK", "RAIL_SHUTTLE", "FORGE_HOIST"]):
			continue
		var pw: Vector2 = ob.get("plat_wpos", _tile_center(ob["pos"])) as Vector2
		var prad: float = float(ob.get("plat_radius", 24.0))
		if wpos.distance_squared_to(pw) > prad * prad:
			continue
		if cur_base_y3 < -50.0:
			return true
		var p_y3: float = float(ob.get("plat_base_y3", 0.0))
		var tol: float = 0.72 if ok == "FORGE_HOIST" else 1.35
		if absf(cur_base_y3 - p_y3) <= tol:
			return true
	return false

# ------------------------------------------------------------------------------
# Walkability, Collision & Dynamic Chasm Queries
# ------------------------------------------------------------------------------

func is_tile_blocked_by_obstacle(p: Vector2i, ent: Dictionary = {}) -> bool:
	if m == null or m.obstacles.is_empty():
		return false
	for ob in m.obstacles:
		if bool(ob.get("destroyed", false)):
			continue
		var ok: String = str(ob.get("kind", ""))
		if ok == "WINCH_GATE" or ok == "SLAG_SEALED_GATE":
			if (ob["pos"] as Vector2i) == p and not bool(ob.get("is_open", false)):
				return true
		elif ok == "FORGE_PISTON":
			if (ob["pos"] as Vector2i) == p and str(ob.get("state", "")) == "ACTIVE":
				# Allow entities already inside the stamp tile to exit/be pushed rather than stuck
				if not ent.is_empty() and (ent.get("pos", Vector2i(-99, -99)) as Vector2i) == p:
					return false
				return true
		elif ok == "FORGE_HOIST":
			if (ob["pos"] as Vector2i) == p:
				if ent.is_empty():
					return false
				var oid_h: String = str(ob.get("id", ""))
				if str(ent.get("platform_id", "")) == oid_h:
					return false
				var ent_y3: float = Builder.elev_to_y(m._get_elev(ent.get("pos", p)))
				if str(ent.get("platform_id", "")) != "":
					ent_y3 = float(ent.get("platform_base_y3", ent_y3))
				var hoist_y3: float = float(ob.get("plat_base_y3", Builder.elev_to_y(int(ob.get("elev_lo", 0)))))
				if absf(ent_y3 - hoist_y3) > 0.72:
					return true
	return false

func is_tile_dynamic_chasm(p: Vector2i) -> bool:
	if m == null or m.obstacles.is_empty():
		return false
	for ob in m.obstacles:
		var ok: String = str(ob.get("kind", ""))
		if (ob["pos"] as Vector2i) != p:
			continue
		if ok == "CRUMBLING_SLAB" and str(ob.get("state", "INTACT")) == "COLLAPSED":
			return true
		if ok == "DRAWBRIDGE" and not bool(ob.get("is_open", false)):
			return true
	return false

func is_tile_obstacle_deck(p: Vector2i) -> bool:
	if m == null or m.obstacles.is_empty():
		return false
	for ob in m.obstacles:
		var ok: String = str(ob.get("kind", ""))
		if (ob["pos"] as Vector2i) != p:
			continue
		if ok == "CRUMBLING_SLAB" and str(ob.get("state", "INTACT")) != "COLLAPSED":
			return true
		if ok == "DRAWBRIDGE" and bool(ob.get("is_open", false)):
			return true
	return false

func is_tile_active_hazard(p: Vector2i) -> bool:
	if m == null or m.obstacles.is_empty():
		return false
	for ob in m.obstacles:
		if bool(ob.get("destroyed", false)) or bool(ob.get("jammed", false)):
			continue
		var ok: String = str(ob.get("kind", ""))
		if ok == "FORGE_PISTON":
			if (ob["pos"] as Vector2i) == p and str(ob.get("state", "")) in ["TELEGRAPH", "ACTIVE"]:
				return true
		elif ok in ["FLAME_VENT", "SHOCK_COIL"]:
			if str(ob.get("state", "")) in ["TELEGRAPH", "ACTIVE"] and get_obstacle_lane_tiles(ob).has(p):
				return true
		elif ok == "SAW_TRACK":
			if get_obstacle_lane_tiles(ob).has(p):
				return true
		elif ok == "BELLOWS_DAMPER":
			if str(ob.get("state", "")) == "ACTIVE" and get_obstacle_lane_tiles(ob).has(p):
				return true
		elif ok == "SLAG_SLUICE":
			if str(ob.get("state", "")) == "ACTIVE" and (ob.get("sluice_active_tiles", []) as Array).has(p):
				return true
	return false

func get_obstacle_lane_tiles(ob: Dictionary) -> Array[Vector2i]:
	if _step_in_frame and int(ob.get("_lane_fast_sig", -2)) == _step_geom_sig and not bool(ob.get("_lane_has_doors", true)):
		return ob["_lane_cache"] as Array[Vector2i]
	var origin: Vector2i = ob["pos"]
	var dir: Vector2i = ob.get("dir", Vector2i(1, 0))
	var length: int = maxi(1, int(ob.get("length", 1)))
	var ok: String = str(ob.get("kind", ""))
	var w_sz: int = m.walls.size() if m != null else -1
	var d_sz: int = m.doors.size() if m != null else -1
	if ob.has("_lane_cache") and ob.get("_lane_pos") == origin and ob.get("_lane_dir") == dir and int(ob.get("_lane_len", -1)) == length and int(ob.get("_lane_wsz", -2)) == w_sz and int(ob.get("_lane_dsz", -2)) == d_sz:
		var dpts: Variant = ob.get("_lane_door_pts")
		if not (dpts is Array) or (dpts as Array).is_empty():
			if _step_in_frame:
				ob["_lane_fast_sig"] = _step_geom_sig
				ob["_lane_has_doors"] = false
			return ob["_lane_cache"] as Array[Vector2i]
		var mask_now: int = 0
		var bit_i: int = 1
		for dtp in dpts as Array:
			if m != null and m.doors.has(dtp) and bool(m.doors[dtp].get("open", false)):
				mask_now |= bit_i
			bit_i <<= 1
		if mask_now == int(ob.get("_lane_door_mask", -1)):
			return ob["_lane_cache"] as Array[Vector2i]
	var out: Array[Vector2i] = []
	var door_pts: Array[Vector2i] = []
	var door_mask: int = 0
	if ok in ["FORGE_PISTON", "CRUMBLING_SLAB", "DRAWBRIDGE", "WINCH_GATE", "SEAL_LOCK", "FORGE_HOIST", "SLAG_SEALED_GATE", "SABOTEUR_PULLEY"]:
		out.append(origin)
	else:
		var bit_c: int = 1
		for i in range(length):
			var tp: Vector2i = origin + dir * i
			if m != null and (tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h):
				break
			if i > 0 and m != null:
				if m.walls.has(tp):
					break
				if m.doors.has(tp):
					var d_open: bool = bool(m.doors[tp].get("open", false))
					door_pts.append(tp)
					if d_open:
						door_mask |= bit_c
					bit_c <<= 1
					if not d_open:
						break
			out.append(tp)
	var lane_set_c: Dictionary = {}
	for tp_ls in out:
		lane_set_c[tp_ls] = true
	var l_start_w: Vector2 = _tile_center(out[0]) if not out.is_empty() else _tile_center(origin)
	var l_end_w: Vector2 = _tile_center(out[out.size() - 1]) if not out.is_empty() else l_start_w
	ob["_lane_cache"] = out
	ob["_lane_set"] = lane_set_c
	ob["_lane_start_w"] = l_start_w
	ob["_lane_end_w"] = l_end_w
	ob["_lane_dir2"] = (l_end_w - l_start_w).normalized() if out.size() > 1 else Vector2.RIGHT
	ob["_lane_pos"] = origin
	ob["_lane_dir"] = dir
	ob["_lane_len"] = length
	ob["_lane_wsz"] = w_sz
	ob["_lane_dsz"] = d_sz
	ob["_lane_door_pts"] = door_pts
	ob["_lane_door_mask"] = door_mask
	ob["_lane_has_doors"] = not door_pts.is_empty()
	ob["_lane_fast_sig"] = _step_geom_sig if (_step_in_frame and door_pts.is_empty()) else -2
	return out

# ------------------------------------------------------------------------------
# Interactive Counterplay: Parry Saw Blade & Damage/Shatter Coils/Slabs
# ------------------------------------------------------------------------------

func try_parry_saw(hero_wpos: Vector2, aim_dir: Vector2, reach: float) -> bool:
	if m == null or m.obstacles.is_empty():
		return false
	var aim_n: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	var p_plat_id: String = str(m.player_ent.get("platform_id", "")) if not m.player_ent.is_empty() else ""
	for ob in m.obstacles:
		if str(ob.get("kind", "")) != "SAW_TRACK" or bool(ob.get("destroyed", false)):
			continue
		if float(ob.get("saw_parry_cd", 0.0)) > 0.0:
			continue
		var sw: Vector2 = ob.get("plat_wpos", ob.get("saw_wpos", _tile_center(ob["pos"])))
		# Mid-Ride Saw-Carriage Express Reverse (zero velocity smuggling, instant carriage flip + Focus refund!)
		if p_plat_id != "" and p_plat_id == str(ob.get("id", "")):
			ob["saw_dir_sign"] = -float(ob.get("saw_dir_sign", 1.0))
			ob["saw_parry_cd"] = 0.55
			var gp_r := Vector2i(int(floor(sw.x / TILE_SIZE)), int(floor(sw.y / TILE_SIZE)))
			m.shake_strength = maxf(m.shake_strength, 3.2)
			m.hitstop_timer = maxf(m.hitstop_timer, 0.028)
			if m.realtime != null:
				m.realtime.refund_focus(10.0)
			m._spawn_popup(gp_r, "EXPRESS REVERSE!", Color("#fde047"))
			if m.diorama_3d != null and m.diorama_3d.active:
				m.diorama_3d.spawn_combat_callout_fx_3d(sw, "PERFECT_PARRY", aim_n)
			if m.has_method("record_chain_event"):
				m.record_chain_event("PARRY_OR_DEFLECT", {"kind": "SAW_REVERSE", "pos": gp_r})
				m.record_chain_event("OBSTACLE_ACTUATED", {"id": str(ob.get("id", "")), "kind": "SAW_TRACK", "pos": gp_r})
			return true
		var to_saw: Vector2 = sw - hero_wpos
		var d: float = to_saw.length()
		if d > reach + 22.0 or d < 1.0:
			continue
		if to_saw.normalized().dot(aim_n) < 0.20:
			continue
		# Reverse saw direction + sparks + Focus!
		ob["saw_dir_sign"] = -float(ob.get("saw_dir_sign", 1.0))
		ob["saw_parry_cd"] = 0.42
		var gp := Vector2i(int(floor(sw.x / TILE_SIZE)), int(floor(sw.y / TILE_SIZE)))
		if m.sfx != null:
			m.sfx.play_at("parry", sw, -6.5, 1.18)
		m.shake_strength = maxf(m.shake_strength, 4.2)
		m.hitstop_timer = maxf(m.hitstop_timer, 0.036)
		if m.realtime != null:
			m.realtime.refund_focus(14.0)
		m._spawn_popup(gp, "SPARK PARRY!", Color("#fde047"))
		if m.diorama_3d != null and m.diorama_3d.active:
			m.diorama_3d.spawn_combat_callout_fx_3d(sw, "PERFECT_PARRY", aim_n)
		if m.has_method("record_chain_event"):
			m.record_chain_event("PARRY_OR_DEFLECT", {"kind": "SAW_PARRY", "pos": gp})
			m.record_chain_event("OBSTACLE_ACTUATED", {"id": str(ob.get("id", "")), "kind": "SAW_TRACK", "pos": gp})
		return true
	return false

func find_interactive_obstacle_near(wpos: Vector2, radius_px: float = 68.0) -> Dictionary:
	if m == null or m.obstacles.is_empty():
		return {}
	var best_ob: Dictionary = {}
	var best_d2: float = radius_px * radius_px
	for ob in m.obstacles:
		if bool(ob.get("destroyed", false)):
			continue
		var ok: String = str(ob.get("kind", ""))
		var is_closed_slag: bool = (ok == "SLAG_SEALED_GATE" and not bool(ob.get("is_open", false)))
		if not (ok in ["BELLOWS_DAMPER", "SLAG_SLUICE", "FORGE_HOIST", "SABOTEUR_PULLEY"]) and not is_closed_slag:
			continue
		var d2: float = wpos.distance_squared_to(_tile_center(ob["pos"]))
		if d2 <= best_d2:
			best_d2 = d2
			best_ob = ob
		# SABOTEUR_PULLEY is strictly one-way from its grotto winch tile (pos -> linked_switch_pos)
		if ok != "SABOTEUR_PULLEY":
			var swp: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
			if swp != Vector2i(-1, -1):
				var d2_sw: float = wpos.distance_squared_to(_tile_center(swp))
				if d2_sw <= best_d2:
					best_d2 = d2_sw
					best_ob = ob
	return best_ob

func trigger_hoist_snap(world_or_grid: Variant, direct_ob: Dictionary = {}) -> bool:
	if m == null or m.obstacles.is_empty():
		return false
	var target_ob: Dictionary = {}
	if not direct_ob.is_empty() and str(direct_ob.get("kind", "")) == "FORGE_HOIST":
		target_ob = direct_ob
	elif world_or_grid is Dictionary and str((world_or_grid as Dictionary).get("kind", "")) == "FORGE_HOIST":
		target_ob = world_or_grid as Dictionary
	else:
		var q_wpos := Vector2(-99999.0, -99999.0)
		if world_or_grid is Vector2i:
			q_wpos = _tile_center(world_or_grid as Vector2i)
		elif world_or_grid is Vector2:
			q_wpos = world_or_grid as Vector2
		else:
			return false
		var best_d2: float = 72.0 * 72.0
		for ob in m.obstacles:
			if str(ob.get("kind", "")) != "FORGE_HOIST" or bool(ob.get("destroyed", false)):
				continue
			var d2: float = q_wpos.distance_squared_to(_tile_center(ob["pos"]))
			if d2 <= best_d2:
				best_d2 = d2
				target_ob = ob
			var swp: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
			if swp != Vector2i(-1, -1):
				var d2_sw: float = q_wpos.distance_squared_to(_tile_center(swp))
				if d2_sw <= best_d2:
					best_d2 = d2_sw
					target_ob = ob
	if target_ob.is_empty() or bool(target_ob.get("destroyed", false)) or bool(target_ob.get("jammed", false)):
		return false
	var cur_ht: float = clampf(float(target_ob.get("hoist_t", 0.0)), 0.0, 1.0)
	var next_t: float = 0.0 if cur_ht >= 0.5 else 1.0
	if float(target_ob.get("hoist_snap_t", 0.0)) > 0.0:
		next_t = 0.0 if float(target_ob.get("hoist_snap_to", 0.0)) >= 0.5 else 1.0
	target_ob["hoist_snap_dur"] = 0.45
	target_ob["hoist_snap_t"] = 0.45
	target_ob["hoist_snap_from"] = cur_ht
	target_ob["hoist_snap_to"] = next_t
	target_ob["state"] = "ACTIVE"
	target_ob["docked_end"] = -1
	m._spawn_popup(target_ob["pos"], "HOIST SNAP!", Color("#38bdf8"))
	_sync_single_visual(target_ob, 0.0)
	if m.has_method("record_chain_event"):
		m.record_chain_event("OBSTACLE_ACTUATED", {"id": str(target_ob.get("id", "")), "kind": "FORGE_HOIST", "pos": target_ob["pos"]})
	return true

func trigger_bellows_choke(ob: Dictionary) -> bool:
	if m == null or ob.is_empty() or str(ob.get("kind", "")) != "BELLOWS_DAMPER" or bool(ob.get("destroyed", false)):
		return false
	var dur: float = maxf(4.0, float(ob.get("period", 6.0)))
	ob["state"] = "QUENCHED"
	ob["suppress_timer"] = dur
	ob["overstoke_timer"] = 0.0
	var op: Vector2i = ob["pos"]
	var swp: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
	for other in m.obstacles:
		if str(other.get("kind", "")) != "FLAME_VENT" or bool(other.get("destroyed", false)):
			continue
		var vp: Vector2i = other["pos"]
		var in_range: bool = maxi(absi(vp.x - op.x), absi(vp.y - op.y)) <= 9
		if not in_range and swp != Vector2i(-1, -1):
			in_range = maxi(absi(vp.x - swp.x), absi(vp.y - swp.y)) <= 4
		if in_range:
			other["suppress_timer"] = maxf(float(other.get("suppress_timer", 0.0)), 6.0)
			other["state"] = "IDLE"
			_sync_single_visual(other, 0.0)
	m._spawn_popup(op, "DRAFT CHOKED (6s)!", Color("#7dd3fc"))
	_sync_single_visual(ob, 0.0)
	return true

func trigger_bellows_overstoke(ob: Dictionary) -> bool:
	if m == null or ob.is_empty() or str(ob.get("kind", "")) != "BELLOWS_DAMPER" or bool(ob.get("destroyed", false)):
		return false
	var op: Vector2i = ob["pos"]
	var dir: Vector2i = ob.get("dir", Vector2i(1, 0))
	if dir == Vector2i.ZERO:
		dir = Vector2i(1, 0)
	ob["state"] = "ACTIVE"
	ob["overstoke_timer"] = 6.5
	ob["overstoke_triggered"] = true
	ob["suppress_timer"] = 0.0
	var reach_n: int = maxi(3, int(ob.get("length", 4)))
	var gale_tiles: Array[Vector2i] = []
	for gi in range(reach_n):
		var tp: Vector2i = op + dir * gi
		if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
			break
		if gi > 0:
			if m.walls.has(tp):
				break
			if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
				break
		gale_tiles.append(tp)

	# 1) Directional Thermal Gale kinetic shove (380 px/s) to monsters & movable props in lane!
	var push_v: Vector2 = Vector2(float(dir.x), float(dir.y)).normalized() * 380.0
	var base_y3: float = Builder.elev_to_y(m._get_elev(op))
	for e in m.entities.duplicate():
		if int(e.get("hp", 0)) <= 0:
			continue
		var ek: String = str(e.get("kind", ""))
		if ek != "MONSTER" and ek != "PROP":
			continue
		if ek == "PROP":
			var pk_g: String = str(e.get("prop_kind", ""))
			if pk_g == "STATUE" or bool(e.get("immovable", false)):
				continue
		var ew: Vector2 = e.get("wpos", _tile_center(e.get("pos", Vector2i(-99, -99))))
		var hit_lane: bool = false
		for gtp in gale_tiles:
			if ew.distance_squared_to(_tile_center(gtp)) <= 34.0 * 34.0:
				hit_lane = true
				break
		if not hit_lane:
			continue
		var ey3: float = Builder.elev_to_y(m._get_elev(e.get("pos", op)))
		if absf(ey3 - base_y3) > 1.35:
			continue
		if m.realtime != null:
			m.realtime.apply_impulse(e, push_v, 4)
		else:
			e["vel"] = (e.get("vel", Vector2.ZERO) as Vector2) + push_v

	# 2) Ignite any OIL tiles caught in the Thermal Gale!
	var oil_sl_g: Variant = m.get("oil_slick")
	var oil_fl_g: Variant = m.get("oil_film")
	for gtp2 in gale_tiles:
		var s_g: String = str(m.surfaces.get(gtp2, ""))
		var is_oil_g: bool = (s_g == "OIL") or (oil_sl_g is Dictionary and (oil_sl_g as Dictionary).has(gtp2)) or (oil_fl_g is Dictionary and (oil_fl_g as Dictionary).has(gtp2))
		if is_oil_g and m.elemental != null:
			m.elemental.ignite_connected_oil(gtp2, 12)

	# 3) Re-melt any quenched Casting Beds within 10 tiles back into active hot_casting_beds + sync 3D shader cool_t!
	var q_beds: Variant = m.get("quenched_casting_beds")
	var h_beds: Variant = m.get("hot_casting_beds")
	var remelted_cnt: int = 0
	if q_beds is Dictionary and h_beds is Dictionary:
		var remelted: Array[Vector2i] = []
		for cbp_raw in (q_beds as Dictionary).keys().duplicate():
			var cbp: Vector2i = cbp_raw
			if maxi(absi(cbp.x - op.x), absi(cbp.y - op.y)) <= 10:
				(q_beds as Dictionary).erase(cbp)
				(h_beds as Dictionary)[cbp] = true
				remelted.append(cbp)
		remelted_cnt = remelted.size()
		if not remelted.is_empty() and m.diorama_3d != null and is_instance_valid(m.diorama_3d):
			var ld_raw: Variant = m.diorama_3d.get("_level_data")
			if ld_raw is Dictionary:
				for cb_d in (ld_raw as Dictionary).get("casting_beds", []):
					var cpos_d: Vector2i = cb_d.get("pos", Vector2i(-1, -1))
					if remelted.has(cpos_d):
						cb_d["cool_t"] = 0.0
						var cb_m: Variant = cb_d.get("mat")
						if cb_m is ShaderMaterial:
							(cb_m as ShaderMaterial).set_shader_parameter("cool_blend", 0.0)
						var hz_n: Variant = cb_d.get("haze_node")
						if is_instance_valid(hz_n):
							(hz_n as Node3D).visible = true

	# 4) Molten Taphole Blowout: auto-trigger any linked or nearby SLAG_SLUICE within 16 tiles!
	var swp_b: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
	var sluice_cnt: int = 0
	for other_sl in m.obstacles:
		if str(other_sl.get("kind", "")) != "SLAG_SLUICE" or bool(other_sl.get("destroyed", false)):
			continue
		var slp: Vector2i = other_sl["pos"]
		var near_sl: bool = maxi(absi(slp.x - op.x), absi(slp.y - op.y)) <= 16
		if not near_sl and swp_b != Vector2i(-1, -1):
			near_sl = maxi(absi(slp.x - swp_b.x), absi(slp.y - swp_b.y)) <= 6
		if near_sl:
			if trigger_slag_sluice(other_sl):
				sluice_cnt += 1

	# 5) Melt open every SLAG_SEALED_GATE on the floor!
	var first_gate_pos := Vector2i(-1, -1)
	var first_gate_d: float = 999999.0
	for ob_mg in m.obstacles:
		if str(ob_mg.get("kind", "")) == "SLAG_SEALED_GATE" and not bool(ob_mg.get("is_open", false)):
			var mgp: Vector2i = ob_mg.get("pos", Vector2i(-1, -1))
			var mgd: float = Vector2(mgp - op).length()
			if mgd < first_gate_d:
				first_gate_d = mgd
				first_gate_pos = mgp
	var melted_cnt: int = melt_all_slag_gates(false)

	# 5b) Launch traveling molten slag wave along connected SLAG_CHANNEL tiles!
	var wave_tiles: Array[Vector2i] = _collect_overstoke_slag_wave_tiles(op)
	if not wave_tiles.is_empty():
		var dup_wave: bool = false
		for ew_chk in _active_slag_waves:
			var ew_ts: Array = (ew_chk as Dictionary).get("tiles", [])
			if float((ew_chk as Dictionary).get("elapsed", 1.0)) < 0.10 and not ew_ts.is_empty() and ew_ts[0] == wave_tiles[0]:
				dup_wave = true
				break
		if not dup_wave:
			_active_slag_waves.append({"tiles": wave_tiles, "elapsed": 0.0, "duration": 1.5, "hit_ids": {}})
			if m.diorama_3d != null and is_instance_valid(m.diorama_3d) and m.diorama_3d.has_method("trigger_slag_channel_wave_3d"):
				m.diorama_3d.call("trigger_slag_channel_wave_3d", wave_tiles, 1.5)

	# 6) Trigger monumental 6m chimney flame plume + 3x bellows surge FX + valve spin + ladle pendulum kick!
	var op_w_os: Vector2 = _tile_center(op)
	if m.diorama_3d != null and is_instance_valid(m.diorama_3d):
		if m.diorama_3d.has_method("trigger_furnace_overstoke_fx_3d"):
			m.diorama_3d.trigger_furnace_overstoke_fx_3d(op_w_os)
		if m.diorama_3d.has_method("spin_valve_wheel_3d"):
			m.diorama_3d.call("spin_valve_wheel_3d", op)
		if m.diorama_3d.has_method("kick_ladle_pendulum_3d"):
			m.diorama_3d.call("kick_ladle_pendulum_3d", op_w_os, 1.4)
		if m.diorama_3d.active:
			m.diorama_3d.spawn_hit_sparks_3d(op, Color("#fb923c"), 18)
	if m.has_method("play_entity_foundry_action") and not m.player_ent.is_empty():
		var pw_os: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent.get("pos", op))) as Vector2
		if pw_os.distance_squared_to(op_w_os) <= (160.0 * 160.0):
			m.play_entity_foundry_action(m.player_ent, "Wheel_Crank_Heavy", 0.08)

	if m.sfx != null:
		m.sfx.play_at("bellows_overstoke", _tile_center(op), -3.5, 1.0, true)

	# 7) Notify Main for Thermal Shock Cataclysm synergy if Endless Aqueduct is also flowing!
	var shock_fired: bool = false
	if m.has_method("check_thermal_shock_cataclysm"):
		shock_fired = bool(m.check_thermal_shock_cataclysm(op))

	# 8) Brief camera peek toward the off-screen melted gate or COLOSSUS_MOLD (when Thermal Shock didn't already peek)!
	if not shock_fired and m.has_method("request_brief_camera_peek_tile"):
		var peeked_os: bool = false
		if melted_cnt > 0 and first_gate_pos != Vector2i(-1, -1):
			peeked_os = bool(m.request_brief_camera_peek_tile(first_gate_pos, 0.65, 7.0))
		if not peeked_os:
			var mold_pos := Vector2i(-1, -1)
			var mold_d: float = 999999.0
			for sl_m in m.scenic_landmarks:
				if str((sl_m as Dictionary).get("kind", "")) == "COLOSSUS_MOLD":
					var mp_os: Vector2i = (sl_m as Dictionary).get("pos", Vector2i(-1, -1))
					var md_os: float = Vector2(mp_os - op).length()
					if md_os < mold_d:
						mold_d = md_os
						mold_pos = mp_os
			if mold_pos != Vector2i(-1, -1):
				m.request_brief_camera_peek_tile(mold_pos, 0.65, 7.0)

	var pop_os: String = "🔥 FURNACE OVER-STOKED!"
	if melted_cnt > 0:
		pop_os = "🔥 OVER-STOKE — SLAG GATE MELTED!"
	elif shock_fired:
		pop_os = "🔥 OVER-STOKE — THERMAL SHOCK!"
	elif sluice_cnt > 0:
		pop_os = "🔥 OVER-STOKE — SLAG SLUICE OPEN!"
	elif remelted_cnt > 0:
		pop_os = "🔥 OVER-STOKE — BEDS RE-MELTED!"
	m._spawn_popup(op, pop_os, Color("#fb923c"))
	if melted_cnt > 0 or sluice_cnt > 0 or remelted_cnt > 0:
		var os_parts: Array[String] = []
		if melted_cnt > 0:
			os_parts.append("%d Slag Gate(s) melted" % melted_cnt)
		if sluice_cnt > 0:
			os_parts.append("%d Slag Sluice(s) fired" % sluice_cnt)
		if remelted_cnt > 0:
			os_parts.append("%d Casting Bed(s) re-melted" % remelted_cnt)
		m._log("🔥 Over-Stoke: %s!" % ", ".join(os_parts))
	_sync_single_visual(ob, 0.0)
	var w_bo: Variant = m.get("wow")
	if w_bo != null:
		w_bo.on_bellows_overstoke(ob)
	var lv_bo: Variant = m.get("living") if (is_instance_valid(m) and m is Node and "living" in m) else null
	if lv_bo != null:
		lv_bo.on_overstoke()
	if m.has_method("record_chain_event"):
		m.record_chain_event("OBSTACLE_ACTUATED", {"id": str(ob.get("id", "")), "kind": "BELLOWS_DAMPER", "pos": op, "melted_gates": melted_cnt, "shock_fired": shock_fired})
	return true

func melt_slag_gate(ob: Dictionary, via_cataclysm: bool = false) -> bool:
	if m == null or ob.is_empty() or str(ob.get("kind", "")) != "SLAG_SEALED_GATE" or bool(ob.get("is_open", false)):
		return false
	var op: Vector2i = ob["pos"]
	ob["is_open"] = true
	ob["state"] = "OPEN"
	ob["open_frac"] = 1.0
	if via_cataclysm:
		m._spawn_popup(op, "⚡ THERMAL SHOCK BREACH!", Color("#67e8f9"))
	else:
		m._spawn_popup(op, "🔥 SLAG VAULT MELTED OPEN!", Color("#fb923c"))
	if m.diorama_3d != null and is_instance_valid(m.diorama_3d):
		if m.diorama_3d.has_method("trigger_slag_gate_melt_3d"):
			m.diorama_3d.call("trigger_slag_gate_melt_3d", op)
		if m.diorama_3d.active:
			m.diorama_3d.spawn_hit_sparks_3d(op, Color("#fb923c"), 18)
			m.diorama_3d.spawn_debris_3d(op, "STONE", 10)
	if m.has_method("mark_nav_dirty"):
		m.mark_nav_dirty()
	elif m.realtime != null:
		m.realtime.mark_nav_dirty()
	if m.has_method("_recompute_fov_and_minimap"):
		m._recompute_fov_and_minimap()
	_sync_single_visual(ob, 0.0)
	var w_mg: Variant = m.get("wow")
	if w_mg != null:
		w_mg.on_thermal_shock(op)
	if m.has_method("record_chain_event"):
		m.record_chain_event("OBSTACLE_ACTUATED", {"id": str(ob.get("id", "")), "kind": "SLAG_SEALED_GATE", "pos": op, "via_cataclysm": via_cataclysm})
	return true

func melt_all_slag_gates(via_cataclysm: bool = false) -> int:
	if m == null or m.obstacles.is_empty():
		return 0
	var count: int = 0
	for ob in m.obstacles:
		if str(ob.get("kind", "")) == "SLAG_SEALED_GATE" and not bool(ob.get("is_open", false)):
			if melt_slag_gate(ob, via_cataclysm):
				count += 1
	return count

func trigger_saboteur_pulley(ob: Dictionary) -> bool:
	if m == null or ob.is_empty() or str(ob.get("kind", "")) != "SABOTEUR_PULLEY" or bool(ob.get("destroyed", false)):
		return false
	if m.player_ent.is_empty():
		return false
	var op: Vector2i = ob["pos"]
	var dst: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
	if dst == Vector2i(-1, -1):
		var d_fb: Vector2i = ob.get("dir", Vector2i(1, 0))
		if d_fb == Vector2i.ZERO:
			d_fb = Vector2i(1, 0)
		dst = op + d_fb * 3
	var dst_w: Vector2 = _tile_center(dst)
	m.player_ent["platform_id"] = ""
	m.player_ent["platform_jump_active"] = false
	m.player_ent["pos"] = dst
	m.player_ent["wpos"] = dst_w
	m.player_ent["vel"] = Vector2.ZERO
	m.player_ent["height_z"] = 0.48
	m.player_ent["vel_z"] = 2.6
	ob["state"] = "ACTIVE"
	ob["used"] = true
	ob["suppress_timer"] = 0.85
	m._spawn_popup(dst, "⛓ GROTTO ESCAPE — AMBUSH!", Color("#38bdf8"))
	if m.realtime != null and m.realtime.has_method("on_zipline_ride_started"):
		m.realtime.call("on_zipline_ride_started", 0.45)
	elif m.has_method("play_entity_foundry_action"):
		m.play_entity_foundry_action(m.player_ent, "Zipline_Hang", 0.08, 0.45)
	if m.diorama_3d != null and is_instance_valid(m.diorama_3d) and m.diorama_3d.active:
		m.diorama_3d.spawn_hit_sparks_3d(dst, Color("#38bdf8"), 12)
	if m.has_method("_recompute_fov_and_minimap"):
		m._recompute_fov_and_minimap()
	_sync_single_visual(ob, 0.0)
	var w_sp: Variant = m.get("wow")
	if w_sp != null:
		w_sp.on_saboteur_pulley(ob)
	return true

func trigger_slag_sluice(ob: Dictionary) -> bool:
	if m == null or ob.is_empty() or str(ob.get("kind", "")) != "SLAG_SLUICE" or bool(ob.get("destroyed", false)):
		return false
	var dur: float = maxf(4.0, float(ob.get("period", 5.5)))
	var was_active: bool = (str(ob.get("state", "IDLE")) == "ACTIVE" and float(ob.get("sluice_timer", 0.0)) > 0.0)
	ob["state"] = "ACTIVE"
	ob["sluice_timer"] = dur
	if not was_active:
		ob["sluice_progress"] = 0.0
		ob["sluice_active_tiles"] = []
		ob["sluice_temp_tiles"] = {}
	m._spawn_popup(ob["pos"], "SLAG SLUICE OPEN!", Color("#fb923c"))
	_sync_single_visual(ob, 0.0)
	if m.has_method("record_chain_event"):
		m.record_chain_event("OBSTACLE_ACTUATED", {"id": str(ob.get("id", "")), "kind": "SLAG_SLUICE", "pos": ob["pos"]})
	return true

func find_obstacle_at_or_near(tp: Vector2i, wpos: Vector2 = Vector2(-1.0, -1.0)) -> Dictionary:
	if m == null or m.obstacles.is_empty():
		return {}
	for ob in m.obstacles:
		if bool(ob.get("destroyed", false)):
			continue
		if (ob["pos"] as Vector2i) == tp:
			return ob
		if (ob.get("linked_switch_pos", Vector2i(-1, -1)) as Vector2i) == tp:
			return ob
		var ok: String = str(ob.get("kind", ""))
		if ok in ["SAW_TRACK", "RAIL_SHUTTLE"]:
			var pw: Vector2 = ob.get("plat_wpos", _tile_center(ob["pos"])) as Vector2
			var cmp_w: Vector2 = wpos if wpos.x >= 0.0 else _tile_center(tp)
			if cmp_w.distance_squared_to(pw) <= 32.0 * 32.0:
				return ob
	return {}

func actuate_by_kinetic_impact(ob: Dictionary, impact_dir: Vector2, impact_speed: float, source_ent: Dictionary = {}) -> bool:
	if m == null or ob.is_empty() or bool(ob.get("destroyed", false)):
		return false
	var is_boulder_src: bool = str(source_ent.get("prop_kind", "")) == "BOULDER"
	var is_charge_src: bool = bool(source_ent.get("charge_active", false))
	if impact_speed < 110.0 and not is_boulder_src and not is_charge_src:
		return false
	if _sim_time_ms < float(ob.get("_kinetic_act_cd", 0.0)):
		return false
	var ok: String = str(ob.get("kind", ""))
	var op: Vector2i = ob.get("pos", Vector2i.ZERO)
	var actuated: bool = false
	match ok:
		"BELLOWS_DAMPER":
			m.furnace_overstoked = true
			actuated = trigger_bellows_overstoke(ob)
		"SLAG_SLUICE":
			actuated = trigger_slag_sluice(ob)
		"FORGE_HOIST":
			if not bool(ob.get("jammed", false)) and not bool(ob.get("heavy_jammed", false)):
				if impact_speed >= 420.0 or bool(source_ent.get("snap_rope", false)) or str(source_ent.get("kick_elem", "")) == "SLASH":
					ob["rope_snapped"] = true
					ob["hoist_snap_dur"] = 0.25
					ob["hoist_snap_t"] = 0.25
					ob["hoist_snap_from"] = clampf(float(ob.get("hoist_t", 0.0)), 0.0, 1.0)
					ob["hoist_snap_to"] = 0.0
					ob["state"] = "ACTIVE"
					ob["docked_end"] = -1
					m._spawn_popup(op, "ROPE SNAPPED!", Color("#fde047"))
					if m.sfx != null:
						m.sfx.play_at("parry", _tile_center(op), -6.0, 1.25)
					_sync_single_visual(ob, 0.0)
					actuated = true
				else:
					actuated = trigger_hoist_snap(op, ob)
		"SAW_TRACK":
			if float(ob.get("saw_parry_cd", 0.0)) <= 0.0:
				ob["saw_dir_sign"] = -float(ob.get("saw_dir_sign", 1.0))
				ob["saw_parry_cd"] = 0.42
				var sw_s: Vector2 = ob.get("plat_wpos", ob.get("saw_wpos", _tile_center(op)))
				if m.sfx != null:
					m.sfx.play_at("parry", sw_s, -6.5, 1.15)
				m._spawn_popup(op, "SAW REVERSED!", Color("#fde047"))
				actuated = true
		"RAIL_SHUTTLE":
			if not bool(ob.get("jammed", false)) and not bool(ob.get("heavy_jammed", false)):
				var period_r: float = maxf(1.0, float(ob.get("period", 4.0)))
				var act_r: float = float(ob.get("active_dur", 1.0))
				var d_eff_r: float = clampf(act_r, 0.15, period_r * 0.42)
				var travel_r: float = maxf(0.16, (period_r - 2.0 * d_eff_r) * 0.5)
				var cur_dock_r: int = int(ob.get("docked_end", -1))
				if cur_dock_r == 0:
					ob["clock"] = d_eff_r + 0.02
				elif cur_dock_r == 1:
					ob["clock"] = 2.0 * d_eff_r + travel_r + 0.02
				else:
					ob["clock"] = fposmod(float(ob.get("clock", 0.0)) + 0.35, period_r)
				if m.sfx != null:
					m.sfx.play_machinery_at("machinery_latch", ob.get("plat_wpos", _tile_center(op)), -12.0, 1.1)
				m._spawn_popup(op, "SHUTTLE LAUNCHED!", Color("#f59e0b"))
				actuated = true
		"DRAWBRIDGE", "WINCH_GATE":
			if not bool(ob.get("jammed", false)) and not bool(ob.get("heavy_jammed", false)):
				var next_open: bool = not bool(ob.get("is_open", false))
				ob["start_open"] = next_open
				ob["is_open"] = next_open
				ob["open_frac"] = 1.0 if next_open else 0.0
				ob["state"] = "OPEN" if next_open else "CLOSED"
				var p_tg: float = maxf(0.75, float(ob.get("period", 4.0)))
				var a_tg: float = float(ob.get("active_dur", 1.5))
				ob["clock"] = 0.0 if next_open else minf(p_tg * 0.9, a_tg + 0.1)
				if m.sfx != null:
					m.sfx.play_machinery_at("gate_slide", _tile_center(op), -14.0, 1.0)
				if m.realtime != null:
					m.realtime.mark_nav_dirty()
				if ok == "DRAWBRIDGE" and not next_open:
					_drop_grounded_actors_at(op, "saw_or_crumble")
				m._spawn_popup(op, "BRIDGE OPEN!" if (ok == "DRAWBRIDGE" and next_open) else ("GATE OPEN!" if next_open else "LATCHED SHUT!"), Color("#4ade80") if next_open else Color("#fb923c"))
				_sync_single_visual(ob, 0.0)
				actuated = true
		"SEAL_LOCK":
			if impact_speed >= 180.0 and not bool(ob.get("is_open", false)):
				actuated = release_seal_lock(ob)
		"SHOCK_COIL":
			var dmg_c: int = maxi(8, int(round(impact_speed * 0.05)))
			var dtype_c: String = "HEAVY_KINETIC" if (impact_speed >= 240.0 or is_boulder_src) else "KINETIC"
			actuated = damage_obstacles_in_radius(op, 0, dmg_c, dtype_c) > 0
		"CRUMBLING_SLAB":
			if str(ob.get("state", "INTACT")) == "INTACT" and (impact_speed >= 160.0 or is_boulder_src):
				ob["state"] = "SHAKING"
				ob["crumble_timer"] = minf(0.18, float(ob.get("active_dur", 0.62)))
				_sync_single_visual(ob, 0.0)
				actuated = true
		"FORGE_PISTON":
			if is_boulder_src or str(source_ent.get("prop_kind", "")) == "FORGE_ANVIL" or bool(source_ent.get("heavy_mass", false)):
				ob["jammed"] = true
				ob["heavy_jammed"] = true
				ob["state"] = "JAMMED"
				m._spawn_popup(op, "PISTON JAMMED!", Color("#fde047"))
				_sync_single_visual(ob, 0.0)
				actuated = true
	if actuated:
		ob["_kinetic_act_cd"] = _sim_time_ms + 220.0
		if m.has_method("record_chain_event"):
			m.record_chain_event("OBSTACLE_ACTUATED", {
				"id": str(ob.get("id", "")),
				"kind": ok,
				"pos": op,
				"impact_speed": impact_speed,
				"impact_dir": impact_dir,
				"source_ent": source_ent,
				"rope_snapped": bool(ob.get("rope_snapped", false)),
				"heavy_jammed": bool(ob.get("heavy_jammed", false)),
			})
	return actuated

func damage_obstacles_in_radius(center: Vector2i, radius_tiles: int, dmg: int, dmg_type: String = "KINETIC") -> int:
	if m == null or m.obstacles.is_empty():
		return 0
	var hits: int = 0
	for ob in m.obstacles:
		if bool(ob.get("destroyed", false)):
			continue
		var op: Vector2i = ob["pos"]
		if maxi(absi(op.x - center.x), absi(op.y - center.y)) > radius_tiles:
			continue
		var ok: String = str(ob.get("kind", ""))
		if ok == "SHOCK_COIL":
			var mult: float = 1.85 if dmg_type in ["SEISMIC", "EXPLOSION", "HEAVY_KINETIC"] else 1.0
			var final_d: int = maxi(1, int(round(float(dmg) * mult)))
			ob["hp"] = maxi(0, int(ob.get("hp", 40)) - final_d)
			hits += 1
			if int(ob["hp"]) <= 0:
				ob["destroyed"] = true
				ob["state"] = "DESTROYED"
				if m.sfx != null:
					m.sfx.play_at("boom", _tile_center(op), -7.5, 1.15)
				m._spawn_popup(op, "COIL SHATTERED!", Color("#7dd3fc"))
				if m.diorama_3d != null and m.diorama_3d.active:
					m.diorama_3d.spawn_debris_3d(op, "CRYSTAL", 12)
					m.diorama_3d.spawn_hit_sparks_3d(op, Color("#38bdf8"), 14)
				_sync_single_visual(ob, 0.0)
			else:
				m._spawn_popup(op, "COIL -%d" % final_d, Color("#bae6fd"))
		elif ok == "CRUMBLING_SLAB" and str(ob.get("state", "")) == "INTACT" and dmg_type in ["SEISMIC", "EXPLOSION", "HEAVY_KINETIC"]:
			ob["state"] = "SHAKING"
			ob["crumble_timer"] = minf(0.18, float(ob.get("active_dur", 0.62)))
			hits += 1
	return hits

# ------------------------------------------------------------------------------
# Real-Time 60 FPS Simulation Step (Runs on sim_dt for Bullet-Time synergy!)
# ------------------------------------------------------------------------------

func _collect_overstoke_slag_wave_tiles(damper_pos: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if m == null:
		return out
	var landmarks_v: Variant = m.get("scenic_landmarks")
	if not (landmarks_v is Array):
		return out
	var ch_set: Dictionary = {}
	var bridge_set: Dictionary = {}
	var molds: Array[Vector2i] = []
	for sl_v in landmarks_v as Array:
		if not (sl_v is Dictionary):
			continue
		var sl: Dictionary = sl_v as Dictionary
		var lk: String = str(sl.get("kind", ""))
		var sp_v: Variant = sl.get("pos", Vector2i(-1, -1))
		var sp: Vector2i = sp_v if sp_v is Vector2i else Vector2i(-1, -1)
		if sp.x < 0 or sp.y < 0 or sp.x >= m.map_w or sp.y >= m.map_h:
			continue
		if lk == "COLOSSUS_MOLD":
			molds.append(sp)
			bridge_set[sp] = true
		elif lk == "SLAG_CHANNEL":
			var sd_v: Variant = sl.get("dir", Vector2i(0, 1))
			var sdir: Vector2i = sd_v if sd_v is Vector2i else Vector2i(0, 1)
			if sdir == Vector2i.ZERO:
				sdir = Vector2i(0, 1)
			var slen: int = clampi(int(sl.get("length", 1)), 1, 16)
			for i in range(slen):
				var tp: Vector2i = sp + sdir * i
				if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
					break
				ch_set[tp] = true
	if ch_set.is_empty():
		return out
	for ob_b in m.obstacles:
		if str(ob_b.get("kind", "")) == "SLAG_SEALED_GATE" and not bool(ob_b.get("destroyed", false)):
			var gp_b: Vector2i = ob_b.get("pos", Vector2i(-1, -1))
			if gp_b.x >= 0 and gp_b.y >= 0:
				bridge_set[gp_b] = true
	var anchor_pos: Vector2i = damper_pos
	var best_mold_d2: float = 24.0 * 24.0 + 0.01
	for mp in molds:
		var md2: float = Vector2(mp - damper_pos).length_squared()
		if md2 < best_mold_d2:
			best_mold_d2 = md2
			anchor_pos = mp
	var seed_comp := Vector2i(-1, -1)
	var best_seed_d2: float = 16.01 if anchor_pos != damper_pos else (20.0 * 20.0 + 0.01)
	for cp_v in ch_set.keys():
		var cp: Vector2i = cp_v as Vector2i
		var cd2: float = Vector2(cp - anchor_pos).length_squared()
		if cd2 < best_seed_d2:
			best_seed_d2 = cd2
			seed_comp = cp
	if seed_comp.x < 0 and anchor_pos != damper_pos:
		anchor_pos = damper_pos
		best_seed_d2 = 20.0 * 20.0 + 0.01
		for cp_v2 in ch_set.keys():
			var cp2: Vector2i = cp_v2 as Vector2i
			var cd2_2: float = Vector2(cp2 - damper_pos).length_squared()
			if cd2_2 < best_seed_d2:
				best_seed_d2 = cd2_2
				seed_comp = cp2
	if seed_comp.x < 0:
		return out
	var dirs4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
	var comp_set: Dictionary = {seed_comp: true}
	var q_c: Array[Vector2i] = [seed_comp]
	var h_c: int = 0
	while h_c < q_c.size():
		var cur_c: Vector2i = q_c[h_c]
		h_c += 1
		for d_c in dirs4:
			var np_c: Vector2i = cur_c + d_c
			if comp_set.has(np_c):
				continue
			if ch_set.has(np_c) or bridge_set.has(np_c):
				comp_set[np_c] = true
				q_c.append(np_c)
	# Trim any dangling bridge tile (not in ch_set) that doesn't link at least 2 tiles in comp_set
	for bp_v in comp_set.keys().duplicate():
		var bp: Vector2i = bp_v as Vector2i
		if ch_set.has(bp):
			continue
		var adj_n: int = 0
		for d_b in dirs4:
			if comp_set.has(bp + d_b):
				adj_n += 1
		if adj_n < 2:
			comp_set.erase(bp)
	# Start at the channel tile in comp_set closest to damper_pos (tie-break: anchor_pos, then x/y)
	var start_tp: Vector2i = seed_comp
	var best_st_key := Vector3(1e9, 1e9, 1e9)
	for tp_v in comp_set.keys():
		var tp_s: Vector2i = tp_v as Vector2i
		if not ch_set.has(tp_s):
			continue
		var sk := Vector3(Vector2(tp_s - damper_pos).length_squared(), Vector2(tp_s - anchor_pos).length_squared(), float(tp_s.y * 1000 + tp_s.x))
		if sk.x < best_st_key.x or (sk.x == best_st_key.x and (sk.y < best_st_key.y or (sk.y == best_st_key.y and sk.z < best_st_key.z))):
			best_st_key = sk
			start_tp = tp_s
	var vis_o: Dictionary = {start_tp: true}
	var q_o: Array[Vector2i] = [start_tp]
	var h_o: int = 0
	while h_o < q_o.size():
		var cur_o: Vector2i = q_o[h_o]
		h_o += 1
		out.append(cur_o)
		for d_o in dirs4:
			var np_o: Vector2i = cur_o + d_o
			if not vis_o.has(np_o) and comp_set.has(np_o):
				vis_o[np_o] = true
				q_o.append(np_o)
	return out

func _step_active_slag_waves(sim_dt: float) -> void:
	if m == null or _active_slag_waves.is_empty():
		return
	var hit_r2: float = (0.85 * TILE_SIZE) * (0.85 * TILE_SIZE)
	var has_bt: bool = (m.get("burn_timers") is Dictionary)
	var wi: int = _active_slag_waves.size() - 1
	while wi >= 0:
		var w: Dictionary = _active_slag_waves[wi] as Dictionary
		var tiles: Array = w.get("tiles", []) as Array
		var n: int = tiles.size()
		if n <= 0:
			_active_slag_waves.remove_at(wi)
			wi -= 1
			continue
		var dur: float = maxf(0.1, float(w.get("duration", 1.5)))
		var prev_el: float = float(w.get("elapsed", 0.0))
		var cur_el: float = prev_el + maxf(0.0, sim_dt)
		w["elapsed"] = cur_el
		var u0: float = clampf(prev_el / dur, 0.0, 1.0)
		var u1: float = clampf(cur_el / dur, 0.0, 1.0)
		var samples: Array = []
		if n == 1:
			var t0: Vector2i = tiles[0] as Vector2i
			samples.append([_tile_center(t0), m._get_elev(t0)])
		else:
			var f0: float = u0 * float(n - 1)
			var f1: float = u1 * float(n - 1)
			var i_start: int = int(ceil(f0))
			var i_end: int = int(floor(f1))
			var ia0: int = clampi(int(floor(f0)), 0, n - 2)
			var ta0: Vector2i = tiles[ia0] as Vector2i
			var tb0: Vector2i = tiles[ia0 + 1] as Vector2i
			samples.append([_tile_center(ta0).lerp(_tile_center(tb0), f0 - float(ia0)), m._get_elev(ta0)])
			for ii in range(maxi(0, i_start), mini(n - 1, i_end) + 1):
				var tii: Vector2i = tiles[ii] as Vector2i
				samples.append([_tile_center(tii), m._get_elev(tii)])
			var ia1: int = clampi(int(floor(f1)), 0, n - 2)
			var ta1: Vector2i = tiles[ia1] as Vector2i
			var tb1: Vector2i = tiles[ia1 + 1] as Vector2i
			samples.append([_tile_center(ta1).lerp(_tile_center(tb1), f1 - float(ia1)), m._get_elev(tb1)])
		var hit_ids: Dictionary = w["hit_ids"] as Dictionary
		for e in m.entities.duplicate():
			if str(e.get("kind", "")) != "MONSTER" or int(e.get("hp", 0)) <= 0:
				continue
			if float(e.get("height_z", 0.0)) > 0.65:
				continue
			var eid: String = str(e.get("id", ""))
			var hkey: Variant = eid if eid != "" else e
			if hit_ids.has(hkey):
				continue
			var ep: Vector2i = e.get("pos", Vector2i(-99, -99))
			var ew: Vector2 = e.get("wpos", _tile_center(ep)) as Vector2
			var e_elev: int = m._get_elev(ep)
			var hit_now: bool = false
			for smp in samples:
				var sw: Vector2 = smp[0] as Vector2
				var se: int = int(smp[1])
				if absi(e_elev - se) <= 1 and ew.distance_squared_to(sw) <= hit_r2:
					hit_now = true
					break
			if not hit_now:
				continue
			hit_ids[hkey] = true
			if not m.walls.has(ep) and not m.chasms.has(ep):
				var cur_s_w: String = str(m.surfaces.get(ep, ""))
				if cur_s_w == "OIL" and m.elemental != null:
					m.elemental.ignite_connected_oil(ep, 10)
				elif cur_s_w == "":
					if m.has_method("_set_surface"):
						m._set_surface(ep, "BURNING")
					else:
						m.surfaces[ep] = "BURNING"
					if has_bt:
						m.burn_timers[ep] = 2
			if m.combo != null:
				m.combo.register_link("CAST IN IRON")
			if m.has_method("_spawn_hit_sparks"):
				m._spawn_hit_sparks(ep, Color("#fb923c"), 14)
			m._damage_entity(e, 12, Color("#fb923c"), "🔥 CAST IN IRON!")
		if cur_el >= dur:
			_active_slag_waves.remove_at(wi)
		wi -= 1

func step(sim_dt: float, real_dt: float) -> void:
	if m == null:
		return
	if m.obstacles.is_empty():
		if not _active_slag_waves.is_empty():
			_step_active_slag_waves(sim_dt)
		return
	# Lean single-pass entity pre-filter (flat typed arrays, zero str()/floor()/inner-array allocations!)
	_step_jam_ents.clear()
	_step_jam_wpos.clear()
	_step_saw_prop_ents.clear()
	_step_saw_prop_wpos.clear()
	_step_actor_ents.clear()
	_step_actor_wpos.clear()
	_step_gw_wpos.clear()
	_step_gw_slab_trig.clear()
	for e_pre in m.entities:
		if int(e_pre.get("hp", 0)) <= 0:
			continue
		var ek_p: Variant = e_pre.get("kind", "")
		var ew_p: Vector2 = e_pre.get("wpos", _tile_center(e_pre.get("pos", Vector2i(-99, -99))))
		if ek_p == "PROP":
			var pk_p: Variant = e_pre.get("prop_kind", "")
			if pk_p == "BOULDER" or pk_p == "FORGE_ANVIL":
				_step_jam_ents.append(e_pre)
				_step_jam_wpos.append(ew_p)
				_step_saw_prop_ents.append(e_pre)
				_step_saw_prop_wpos.append(ew_p)
				if float(e_pre.get("height_z", 0.0)) <= 0.14:
					_step_gw_wpos.append(ew_p)
					_step_gw_slab_trig.append(1 if pk_p == "BOULDER" else 0)
			elif pk_p == "OIL_CASK":
				if not bool(e_pre.get("ruptured", false)):
					_step_saw_prop_ents.append(e_pre)
					_step_saw_prop_wpos.append(ew_p)
				if float(e_pre.get("height_z", 0.0)) <= 0.14:
					_step_gw_wpos.append(ew_p)
					_step_gw_slab_trig.append(0)
			elif pk_p == "CRUMBLING_PILLAR" and float(e_pre.get("height_z", 0.0)) <= 0.14:
				_step_gw_wpos.append(ew_p)
				_step_gw_slab_trig.append(0)
		else:
			_step_actor_ents.append(e_pre)
			_step_actor_wpos.append(ew_p)
			if float(e_pre.get("height_z", 0.0)) <= 0.14:
				_step_gw_wpos.append(ew_p)
				_step_gw_slab_trig.append(1 if (ek_p == "PLAYER" or ek_p == "MONSTER") else 0)
	_step_geom_sig = m.walls.size() + (m.doors.size() << 14) + (m.chasms.size() << 22)
	_step_vis_sig = (1 if m.intro_pan_active else 0) | (2 if m.is_map_maker_mode else 0) | (m.explored_tiles.size() << 2)
	_sim_time_ms += maxf(0.0, sim_dt) * 1000.0
	_step_ticks_ms = _sim_time_ms
	_step_d3_active = (m.diorama_3d != null and m.diorama_3d.active)
	if m.sfx != null and not m.player_ent.is_empty():
		var pw_l: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent.get("pos", Vector2i.ZERO))) as Vector2
		var list_l: Vector2 = pw_l
		var yaw_l: float = 0.0
		if _step_d3_active and m.diorama_3d.has_method("get_audio_listener_focus_2d_and_yaw"):
			var lf_l: Dictionary = m.diorama_3d.get_audio_listener_focus_2d_and_yaw()
			if bool(lf_l.get("active", false)):
				list_l = lf_l.get("wpos", pw_l) as Vector2
				yaw_l = float(lf_l.get("yaw_deg", 0.0))
		if not m.sfx._has_listener_wpos:
			m.sfx.update_listener_context(list_l, m.sfx._waterfall_dist_px, false, 0.0, false, Vector2.INF, yaw_l)
		elif m.sfx._listener_wpos.distance_squared_to(list_l) > 4.0:
			# Preserve RealTimeController combat/threat/waterfall_wpos context while keeping position synced with 3D camera focus
			m.sfx._listener_wpos = list_l
	_step_in_frame = true

	for ob in m.obstacles:
		# Tick per-entity hit cooldowns (skip keys() when empty!)
		var hcds: Dictionary = ob["hit_cds"]
		if not hcds.is_empty():
			for k in hcds.keys():
				var rem: float = float(hcds[k]) - real_dt
				if rem <= 0.0:
					hcds.erase(k)
				else:
					hcds[k] = rem
		var vp_cd: float = float(ob["vault_pop_cd"])
		if vp_cd > 0.0:
			ob["vault_pop_cd"] = maxf(0.0, vp_cd - real_dt)
		var sp_cd: float = float(ob["saw_parry_cd"])
		if sp_cd > 0.0:
			ob["saw_parry_cd"] = maxf(0.0, sp_cd - real_dt)

		if bool(ob["destroyed"]):
			if not bool(ob.get("_vis_settled", false)) or int(ob.get("_vis_sig", -2)) != _step_vis_sig or bool(ob.get("_synced_vis_active", true)):
				_sync_single_visual(ob, real_dt)
			continue

		# Check linked floor switch weight (Player, Monster, or Movable Prop!) — SABOTEUR_PULLEY uses linked_switch_pos as its upper escape landing, NOT a floor switch!
		var kind_s: Variant = ob["kind"]
		var swp: Vector2i = ob["linked_switch_pos"]
		var has_sw: bool = (swp != Vector2i(-1, -1) and kind_s != "SABOTEUR_PULLEY")
		var sw_now: bool = false
		if has_sw:
			sw_now = _is_switch_weighted_w(ob["_sw_w"] as Vector2) if ob.has("_sw_w") else _is_switch_weighted(swp)
			if sw_now != bool(ob["switch_pressed"]):
				ob["switch_pressed"] = sw_now
				if m.sfx != null:
					m.sfx.play_machinery_at("ui_arm", _tile_center(swp), -14.0, 1.10 if sw_now else 0.88)
				if sw_now and (kind_s == "FLAME_VENT" or kind_s == "SHOCK_COIL" or kind_s == "FORGE_PISTON"):
					ob["suppress_timer"] = 2.6

		var sup_t: float = float(ob["suppress_timer"])
		if sup_t > 0.0:
			ob["suppress_timer"] = maxf(0.0, sup_t - sim_dt)

		match kind_s:
			"FLAME_VENT":
				_step_flame_vent(ob, sim_dt)
			"SHOCK_COIL":
				_step_shock_coil(ob, sim_dt)
			"FORGE_PISTON":
				_step_forge_piston(ob, sim_dt)
			"CRUMBLING_SLAB":
				_step_crumbling_slab(ob, sim_dt)
			"SAW_TRACK":
				_step_saw_track(ob, sim_dt)
			"RAIL_SHUTTLE":
				_step_rail_shuttle(ob, sim_dt, has_sw, sw_now)
			"FORGE_HOIST":
				_step_forge_hoist(ob, sim_dt, has_sw, sw_now)
			"BELLOWS_DAMPER":
				_step_bellows_damper(ob, sim_dt)
			"SLAG_SLUICE":
				_step_slag_sluice(ob, sim_dt)
			"SLAG_SEALED_GATE":
				var sg_open_s: bool = bool(ob["is_open"])
				ob["state"] = "OPEN" if sg_open_s else "CLOSED"
				var sg_tgt: float = 1.0 if sg_open_s else 0.0
				var sg_cur: float = float(ob["open_frac"])
				if absf(sg_cur - sg_tgt) > 0.001:
					ob["open_frac"] = lerpf(sg_cur, sg_tgt, minf(1.0, sim_dt * 10.0))
				elif sg_cur != sg_tgt:
					ob["open_frac"] = sg_tgt
			"SABOTEUR_PULLEY":
				ob["state"] = "ACTIVE" if float(ob["suppress_timer"]) > 0.0 else "IDLE"
			"DRAWBRIDGE", "WINCH_GATE":
				_step_toggle_mechanism(ob, sim_dt, has_sw, sw_now)
			"SEAL_LOCK":
				if bool(ob["is_open"]):
					ob["state"] = "OPEN"
					var sl_cur: float = float(ob["open_frac"])
					if sl_cur < 0.999:
						ob["open_frac"] = lerpf(sl_cur, 1.0, minf(1.0, sim_dt * 10.0))
					elif sl_cur != 1.0:
						ob["open_frac"] = 1.0
				elif float(ob["crank_frac"]) > 0.01:
					ob["state"] = "TELEGRAPH"
				else:
					ob["state"] = "CLOSED"

		# Inline zero-call fast skip for visually settled obstacles (avoids 15 dict lookups/frame on ~15 idle obstacles!)
		if bool(ob.get("_vis_settled", false)) and int(ob.get("_vis_sig", -2)) == _step_vis_sig and ob["state"] == ob.get("_synced_st") and ob["switch_pressed"] == ob.get("_synced_sw") and ob["is_open"] == ob.get("_synced_open") and ob["open_frac"] == ob.get("_synced_ofr") and ob["crank_frac"] == ob.get("_synced_cf"):
			continue
		_sync_single_visual(ob, real_dt)
	_step_in_frame = false
	if not _active_slag_waves.is_empty():
		_step_active_slag_waves(sim_dt)
	_sync_press_archways_visibility()
	_update_foundry_loops(real_dt)

func _stop_foundry_loops(fade_sec: float = 0.16) -> void:
	if m != null and m.sfx != null:
		if _loop_ww_active:
			m.sfx.stop_loop("_waterwheel", fade_sec)
		if _loop_saw_active:
			m.sfx.stop_loop("_saw_track", fade_sec)
		if _loop_mol_active:
			m.sfx.stop_loop("_molten", fade_sec)
		if _loop_el_active:
			m.sfx.stop_loop("_elec_hum", fade_sec)
	_loop_ww_active = false
	_loop_saw_active = false
	_loop_mol_active = false
	_loop_el_active = false

func _update_foundry_loops(real_dt: float) -> void:
	if m == null or m.sfx == null:
		return
	if m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing:
		if _loop_ww_active or _loop_saw_active or _loop_mol_active or _loop_el_active:
			_stop_foundry_loops(0.15)
		return
	_loop_sync_accum += real_dt
	if _loop_sync_accum < 0.10:
		return
	_loop_sync_accum = 0.0
	if m.player_ent.is_empty():
		return
	var pw: Vector2 = m.sfx._listener_wpos if m.sfx._has_listener_wpos else (m.player_ent.get("wpos", _tile_center(m.player_ent.get("pos", Vector2i.ZERO))) as Vector2)
	var rider_id: String = str(m.player_ent.get("platform_id", ""))

	var best_ww_dsq: float = 560.0 * 560.0
	var best_ww_w := Vector2.ZERO
	var has_ww: bool = false

	var best_saw_dsq: float = 520.0 * 520.0
	var best_saw_w := Vector2.ZERO
	var best_saw_rider: bool = false
	var has_saw: bool = false

	var best_mol_dsq: float = 480.0 * 480.0
	var best_mol_w := Vector2.ZERO
	var has_mol: bool = false

	var best_el_dsq: float = 360.0 * 360.0
	var best_el_w := Vector2.ZERO
	var best_el_active: bool = false
	var has_el: bool = false

	# 1) Scenic landmarks: FOUNDRY_WHEEL & furnaces/molten troughs/cascades/casting beds
	var s_lands: Array = m.scenic_landmarks if "scenic_landmarks" in m else []
	for lm_v in s_lands:
		if not (lm_v is Dictionary):
			continue
		var lm: Dictionary = lm_v as Dictionary
		var lk: String = str(lm.get("kind", ""))
		if lk == "FOUNDRY_WHEEL" or lk == "WATERWHEEL":
			var lw: Vector2 = _tile_center(lm.get("pos", Vector2i.ZERO))
			var dsq: float = pw.distance_squared_to(lw)
			if dsq <= best_ww_dsq:
				best_ww_dsq = dsq
				best_ww_w = lw
				has_ww = true
		elif lk == "MOLTEN_TROUGH" or lk == "MOLTEN_CASCADE" or lk == "KILN" or lk == "FURNACE" or lk == "BLAST_FURNACE" or lk == "CASTING_BED" or lk == "SLAG_CHANNEL":
			var lp: Vector2i = lm.get("pos", Vector2i.ZERO)
			if lk == "CASTING_BED" and m.quenched_casting_beds.has(lp):
				continue
			var mw: Vector2 = _tile_center(lp)
			var mdsq: float = pw.distance_squared_to(mw)
			if mdsq <= best_mol_dsq:
				best_mol_dsq = mdsq
				best_mol_w = mw
				has_mol = true

	# 2) Live hot casting beds (including re-melted / sluice-flooded molten tiles)
	for hcp_v in m.hot_casting_beds.keys():
		var hcp: Vector2i = hcp_v as Vector2i
		var hcw: Vector2 = _tile_center(hcp)
		var hdsq: float = pw.distance_squared_to(hcw)
		if hdsq <= best_mol_dsq:
			best_mol_dsq = hdsq
			best_mol_w = hcw
			has_mol = true

	# 3) Live obstacles: SAW_TRACK / MOVING_SAW, SHOCK_COIL, SLAG_SLUICE, and any obstacle-based wheel/molten
	for ob in m.obstacles:
		if bool(ob.get("destroyed", false)):
			continue
		var ok: String = str(ob.get("kind", ""))
		if ok == "SAW_TRACK" or ok == "MOVING_SAW":
			var sw: Vector2 = ob.get("saw_wpos", ob.get("plat_wpos", _tile_center(ob.get("pos", Vector2i.ZERO)))) as Vector2
			var is_r: bool = (rider_id != "" and str(ob.get("id", "")) == rider_id)
			var sdsq: float = pw.distance_squared_to(sw)
			if is_r or (not best_saw_rider and sdsq <= best_saw_dsq):
				best_saw_dsq = sdsq
				best_saw_w = sw
				best_saw_rider = is_r
				has_saw = true
		elif ok == "SHOCK_COIL":
			if float(ob.get("suppress_timer", 0.0)) > 0.0:
				continue
			var cst: String = str(ob.get("state", "IDLE"))
			if cst == "ACTIVE" or cst == "TELEGRAPH":
				var ew: Vector2 = _tile_center(ob.get("pos", Vector2i.ZERO))
				var edsq: float = pw.distance_squared_to(ew)
				if edsq <= best_el_dsq:
					best_el_dsq = edsq
					best_el_w = ew
					best_el_active = (cst == "ACTIVE")
					has_el = true
		elif ok == "FOUNDRY_WHEEL" or ok == "WATERWHEEL":
			var ww_o: Vector2 = _tile_center(ob.get("pos", Vector2i.ZERO))
			var wdsq: float = pw.distance_squared_to(ww_o)
			if wdsq <= best_ww_dsq:
				best_ww_dsq = wdsq
				best_ww_w = ww_o
				has_ww = true
		elif ok == "MOLTEN_TROUGH" or ok == "KILN" or ok == "FURNACE" or ok == "CASTING_BED":
			var mo_w: Vector2 = _tile_center(ob.get("pos", Vector2i.ZERO))
			var modsq: float = pw.distance_squared_to(mo_w)
			if modsq <= best_mol_dsq:
				best_mol_dsq = modsq
				best_mol_w = mo_w
				has_mol = true
		elif ok == "SLAG_SLUICE":
			var sl_act: Variant = ob.get("sluice_active_tiles")
			if sl_act is Array and not (sl_act as Array).is_empty():
				var sl_w: Vector2 = _tile_center(ob.get("pos", Vector2i.ZERO))
				var sldsq: float = pw.distance_squared_to(sl_w)
				if sldsq <= best_mol_dsq:
					best_mol_dsq = sldsq
					best_mol_w = sl_w
					has_mol = true

	if has_ww:
		var ww_g: float = lerpf(-11.0, -25.0, clampf(sqrt(best_ww_dsq) / 560.0, 0.0, 1.0))
		m.sfx.upsert_loop("_waterwheel", "loop_waterwheel", best_ww_w, ww_g, 1.0, true, "Machinery")
		_loop_ww_active = true
	elif _loop_ww_active:
		m.sfx.stop_loop("_waterwheel", 0.22)
		_loop_ww_active = false

	if has_saw:
		var saw_g: float = lerpf(-13.5, -26.0, clampf(sqrt(best_saw_dsq) / 520.0, 0.0, 1.0))
		m.sfx.upsert_loop("_saw_track", "loop_saw_track", best_saw_w, saw_g + (4.5 if best_saw_rider else 0.0), 1.06 if best_saw_rider else 0.96, true, "Machinery")
		_loop_saw_active = true
	elif _loop_saw_active:
		m.sfx.stop_loop("_saw_track", 0.18)
		_loop_saw_active = false

	if has_mol:
		var mol_g: float = lerpf(-12.5, -26.0, clampf(sqrt(best_mol_dsq) / 480.0, 0.0, 1.0)) + (2.0 if bool(m.get("furnace_overstoked")) else 0.0)
		m.sfx.upsert_loop("_molten", "loop_molten", best_mol_w, mol_g, 1.0, true, "Ambience")
		_loop_mol_active = true
	elif _loop_mol_active:
		m.sfx.stop_loop("_molten", 0.25)
		_loop_mol_active = false

	if has_el:
		var el_g: float = lerpf(-14.0, -27.0, clampf(sqrt(best_el_dsq) / 360.0, 0.0, 1.0))
		m.sfx.upsert_loop("_elec_hum", "loop_elec_hum", best_el_w, el_g, 1.08 if best_el_active else 0.94, true, "Machinery")
		_loop_el_active = true
	elif _loop_el_active:
		m.sfx.stop_loop("_elec_hum", 0.16)
		_loop_el_active = false

func _is_switch_weighted_w(sw_w: Vector2) -> bool:
	var gw_n: int = _step_gw_wpos.size()
	for gi in range(gw_n):
		if _step_gw_wpos[gi].distance_squared_to(sw_w) <= 784.0:
			return true
	return false

func _is_switch_weighted(swp: Vector2i) -> bool:
	var sw_w: Vector2 = _tile_center(swp)
	if _step_in_frame:
		var gw_n: int = _step_gw_wpos.size()
		for gi in range(gw_n):
			if _step_gw_wpos[gi].distance_squared_to(sw_w) <= 784.0:
				return true
		return false
	for e in m.entities:
		if int(e.get("hp", 0)) <= 0:
			continue
		if float(e.get("height_z", 0.0)) > 0.14:
			continue
		var k: String = str(e.get("kind", ""))
		if k == "PROP":
			var pk: String = str(e.get("prop_kind", ""))
			if not (pk in ["BOULDER", "OIL_CASK", "FORGE_ANVIL", "CRUMBLING_PILLAR"]):
				continue
		var ew: Vector2 = e.get("wpos", _tile_center(e.get("pos", Vector2i(-99, -99))))
		if ew.distance_squared_to(sw_w) <= 28.0 * 28.0:
			return true
	return false

func _step_flame_vent(ob: Dictionary, sim_dt: float) -> void:
	var op: Vector2i = ob["pos"]
	var cur_surf: String = str(m.surfaces.get(op, ""))
	if cur_surf == "WET" or cur_surf == "ICE":
		if float(ob.get("quench_timer", 0.0)) <= 0.05:
			m._spawn_popup(op, "VENT QUENCHED!", Color("#7dd3fc"))
			if m.sfx != null:
				m.sfx.play_steam(2, _tile_center(op))
		ob["quench_timer"] = 4.5
	if float(ob.get("quench_timer", 0.0)) > 0.0:
		ob["quench_timer"] = maxf(0.0, float(ob["quench_timer"]) - sim_dt)
		ob["state"] = "QUENCHED"
		return
	if float(ob.get("suppress_timer", 0.0)) > 0.0:
		ob["state"] = "IDLE"
		return

	var period: float = float(ob["period"])
	var act_d: float = float(ob["active_dur"])
	var prev_clk: float = float(ob["clock"])
	var clk: float = prev_clk + sim_dt
	if clk >= period:
		clk = fposmod(clk, period)
		ob["cycle_count"] = int(ob["cycle_count"]) + 1
	ob["clock"] = clk

	var prev_st: String = str(ob["state"])
	var tele_win: float = minf(0.65, (period - act_d) * 0.55)
	if clk < act_d:
		ob["state"] = "ACTIVE"
		if prev_st != "ACTIVE":
			if m.sfx != null:
				m.sfx.play_machinery_at("vent_flare", _tile_center(op), -18.0, 1.0)
		var lane: Array[Vector2i] = get_obstacle_lane_tiles(ob)
		_apply_lane_hazard(ob, lane, true)
	elif clk >= period - tele_win:
		ob["state"] = "TELEGRAPH"
	else:
		ob["state"] = "IDLE"

func _step_shock_coil(ob: Dictionary, sim_dt: float) -> void:
	if float(ob.get("suppress_timer", 0.0)) > 0.0:
		ob["state"] = "IDLE"
		return
	var period: float = float(ob["period"])
	var act_d: float = float(ob["active_dur"])
	var clk: float = float(ob["clock"]) + sim_dt
	if clk >= period:
		clk = fposmod(clk, period)
		ob["cycle_count"] = int(ob["cycle_count"]) + 1
	ob["clock"] = clk

	var prev_st: String = str(ob["state"])
	var tele_win: float = minf(0.70, (period - act_d) * 0.55)
	if clk < act_d:
		ob["state"] = "ACTIVE"
		var lane: Array[Vector2i] = get_obstacle_lane_tiles(ob)
		if prev_st != "ACTIVE":
			if m.sfx != null:
				m.sfx.play_machinery_at("coil_spark", _tile_center(ob["pos"]), -17.0, 1.0)
			if m.diorama_3d != null and m.diorama_3d.active and lane.size() >= 1:
				m.diorama_3d.spawn_beam_3d(lane, Color("#38bdf8"))
		_apply_lane_hazard(ob, lane, false)
	elif clk >= period - tele_win:
		ob["state"] = "TELEGRAPH"
	else:
		ob["state"] = "IDLE"

func _apply_lane_hazard(ob: Dictionary, lane: Array[Vector2i], is_fire: bool) -> void:
	if lane.is_empty():
		return
	var lane_set: Dictionary = ob.get("_lane_set", {}) as Dictionary
	if lane_set.size() != lane.size():
		lane_set = {}
		for tp_s in lane:
			lane_set[tp_s] = true
	var surfs_d: Dictionary = m.surfaces
	var oil_sl_d: Dictionary = m.oil_slick
	var oil_fl_d: Dictionary = m.oil_film
	var gas_d: Dictionary = m.air_gases
	var wet_fl_d: Dictionary = m.wet_film
	for tp in lane:
		if is_fire:
			if surfs_d.get(tp, "") == "OIL" or oil_sl_d.has(tp) or oil_fl_d.has(tp):
				var player_caused_tile: bool = m.player_altered_tiles.has(tp)
				if not player_caused_tile: m.begin_env_autonomous()
				m._ignite_connected_oil(tp, 12)
				if not player_caused_tile: m.end_env_autonomous()
			elif gas_d.has(tp) and str(gas_d[tp].get("kind", "")) == "EXPLOSIVE_GAS":
				var player_caused_tile2: bool = m.player_altered_tiles.has(tp)
				if not player_caused_tile2: m.begin_env_autonomous()
				m._ignite_connected_oil(tp, 14)
				if not player_caused_tile2: m.end_env_autonomous()
		else:
			if surfs_d.get(tp, "") == "WET" or wet_fl_d.has(tp) or m.is_foundry_metal_plate_at(tp):
				var need_pulse: bool = (int(ob.get("pulse_fired_id", -1)) != int(ob.get("cycle_count", 0))) or (not m.is_tile_electrified_water(tp))
				if need_pulse:
					var player_caused_tile3: bool = m.player_altered_tiles.has(tp)
					ob["pulse_fired_id"] = int(ob.get("cycle_count", 0))
					if m.elemental != null:
						if not player_caused_tile3: m.begin_env_autonomous()
						m.elemental.trigger_wet_conduction(tp, int(ob.get("damage", 6)) + 2, {}, {}, true, true)
						if not player_caused_tile3: m.end_env_autonomous()

	var dmg: int = int(ob.get("damage", 6))
	var hcds: Dictionary = ob["hit_cds"]
	var lane_hits: Array = []
	for e in m.entities:
		if int(e.get("hp", 0)) <= 0:
			continue
		var ew: Vector2 = e.get("wpos", _tile_center(e.get("pos", Vector2i(-99, -99))))
		var etp := Vector2i(int(floor(ew.x / TILE_SIZE)), int(floor(ew.y / TILE_SIZE)))
		if not lane_set.has(etp):
			continue
		var eid: String = str(e.get("id", ""))
		if hcds.has(eid):
			continue
		lane_hits.append([e, etp, eid])
	if lane_hits.is_empty():
		return
	for lh in lane_hits:
		var e: Dictionary = lh[0] as Dictionary
		if int(e.get("hp", 0)) <= 0:
			continue
		var etp: Vector2i = lh[1] as Vector2i
		var eid: String = str(lh[2])
		var ek: String = str(e.get("kind", ""))
		if ek == "PROP":
			var p_prop_touched: bool = (float(e.get("player_touched_t", 0.0)) > 0.0 or m.player_altered_tiles.has(etp))
			if is_fire and str(e.get("prop_kind", "")) == "OIL_CASK" and m.elemental != null:
				hcds[eid] = 0.8
				if not p_prop_touched: m.begin_env_autonomous()
				m.elemental.ignite_oil_cask_fuse(e)
				if not p_prop_touched: m.end_env_autonomous()
			elif not is_fire and str(e.get("prop_kind", "")) == "FORGE_ANVIL" and int(ob.get("pulse_fired_id", -1)) != int(ob.get("cycle_count", 0)):
				ob["pulse_fired_id"] = int(ob.get("cycle_count", 0))
				if not p_prop_touched: m.begin_env_autonomous()
				m._trigger_anvil_discharge(e, dmg + 2, {}, {}, true)
				if not p_prop_touched: m.end_env_autonomous()
			continue
		# Honest Space Momentum Jump clearance (`air_above_deck_z > 0.14m` when on/leaping from a moving platform,
		# else standard `height_z > 0.14m` so non-platform jumps/lobs clear while passive riders STILL take honest damage!)
		var on_or_from_plat: bool = (str(e.get("platform_id", "")) != "" or bool(e.get("platform_jump_active", false)))
		var air_z: float = float(e.get("air_above_deck_z", 0.0)) if on_or_from_plat else float(e.get("height_z", 0.0))
		if air_z > 0.14:
			if ek == "PLAYER" and float(ob.get("vault_pop_cd", 0.0)) <= 0.0:
				ob["vault_pop_cd"] = 0.9
				m._spawn_popup(etp, "HAZARD VAULT!", Color("#7dd3fc"))
			continue
		hcds[eid] = 0.58
		if ek == "PLAYER":
			var col: Color = Color("#fb923c") if is_fire else Color("#38bdf8")
			var lbl: String = "FLAME VENT -%d!" if is_fire else "SHOCK COIL -%d!"
			m._damage_player_hazard(dmg, col, lbl, is_fire)
		elif ek == "MONSTER":
			var p_eng: bool = m.is_monster_player_engaged(e)
			var col_m: Color = Color("#fb923c") if is_fire else Color("#7dd3fc")
			var lbl_m: String = "SCORCHED -%d!" if is_fire else "ZAPPED -%d!"
			if not p_eng: m.begin_env_autonomous()
			m._damage_entity(e, dmg, col_m, lbl_m)
			if not is_fire:
				e["knockdown_timer"] = maxf(float(e.get("knockdown_timer", 0.0)), 0.35)
			if not p_eng: m.end_env_autonomous()

func _step_forge_piston(ob: Dictionary, sim_dt: float) -> void:
	var op: Vector2i = ob["pos"]
	var op_w: Vector2 = _tile_center(op)
	var sf_p: float = float(ob.get("_piston_slam_flash", 0.0))
	if sf_p > 0.0:
		ob["_piston_slam_flash"] = maxf(0.0, sf_p - sim_dt / 0.35)
	var rt_p: float = float(ob.get("_piston_rebound_t", -1.0))
	if rt_p >= 0.0:
		rt_p += sim_dt
		ob["_piston_rebound_t"] = -1.0 if rt_p >= 0.28 else rt_p
	# Check Boulder / Forge Anvil jam!
	var jammed_now: bool = false
	if _step_in_frame:
		var jn_p: int = _step_jam_wpos.size()
		for ji_p in range(jn_p):
			if _step_jam_wpos[ji_p].distance_squared_to(op_w) <= 900.0:
				jammed_now = true
				break
	else:
		for e in m.entities:
			if int(e.get("hp", 0)) <= 0 or str(e.get("kind", "")) != "PROP":
				continue
			var pk: String = str(e.get("prop_kind", ""))
			if pk in ["BOULDER", "FORGE_ANVIL"]:
				var ew: Vector2 = e.get("wpos", _tile_center(e.get("pos", Vector2i(-99, -99))))
				if ew.distance_squared_to(op_w) <= 30.0 * 30.0:
					jammed_now = true
					break
	if jammed_now:
		if not bool(ob.get("jammed", false)):
			ob["jammed"] = true
			ob["heavy_jammed"] = true
			if m.sfx != null:
				m.sfx.play_at("shield_block", op_w, -6.5, 0.86)
			m._spawn_popup(op, "PISTON JAMMED!", Color("#fde047"))
			var w_pj: Variant = m.get("wow")
			if w_pj != null:
				w_pj.on_piston_jammed(ob)
			if m.has_method("record_chain_event"):
				m.record_chain_event("OBSTACLE_ACTUATED", {"id": str(ob.get("id", "")), "kind": "FORGE_PISTON", "pos": op, "heavy_jammed": true})
		ob["state"] = "JAMMED"
		ob["_piston_warn_t"] = 0.0
		return
	ob["jammed"] = false
	ob["heavy_jammed"] = false

	if float(ob.get("suppress_timer", 0.0)) > 0.0:
		ob["state"] = "IDLE"
		ob["_piston_warn_t"] = 0.0
		return

	var period: float = float(ob["period"])
	var act_d: float = float(ob["active_dur"])
	var clk: float = float(ob["clock"]) + sim_dt
	if clk >= period:
		clk = fposmod(clk, period)
		ob["cycle_count"] = int(ob["cycle_count"]) + 1
	ob["clock"] = clk

	var prev_st: String = str(ob["state"])
	var tele_win: float = minf(0.62, (period - act_d) * 0.55)
	if clk < act_d:
		ob["state"] = "ACTIVE"
		if prev_st != "ACTIVE":
			ob["_piston_slam_flash"] = 1.0
			ob["_piston_rebound_t"] = 0.0
			ob["_piston_warn_t"] = 1.0
			# Heavy impact frame! (Distance-gate both audio & camera shake so distant pistons never rattle or clang!)
			if m.sfx != null:
				m.sfx.play_machinery_at("piston_thud", op_w, -16.0, 0.96)
			var dist_to_player: float = 0.0
			if not m.player_ent.is_empty():
				var player_wpos: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent.get("pos", op))) as Vector2
				dist_to_player = op_w.distance_to(player_wpos)
			if dist_to_player < 520.0:
				var shake_f: float = clampf(1.0 - dist_to_player / 520.0, 0.0, 1.0)
				m.shake_strength = maxf(m.shake_strength, 6.2 * shake_f)
				if m.diorama_3d != null and m.diorama_3d.active:
					m.diorama_3d.add_camera_punch_3d(Vector2(0.0, 1.0), 0.35 * shake_f)
			if dist_to_player < 650.0 and m.diorama_3d != null and is_instance_valid(m.diorama_3d) and m.diorama_3d.has_method("spawn_piston_slam_fx_3d"):
				m.diorama_3d.call("spawn_piston_slam_fx_3d", op, false)
			if m.diorama_3d != null and m.diorama_3d.active:
				m.diorama_3d.spawn_debris_3d(op, "STONE", 8)
			var w_ps: Variant = m.get("wow")
			if w_ps != null:
				var env_depth_v: Variant = m.get("_autonomous_env_depth")
				var env_forced: bool = (env_depth_v != null and int(env_depth_v) > 0)
				var from_env_p: bool = true
				if not env_forced:
					if m.player_altered_tiles.has(op) and (str(m.surfaces.get(op, "")) == "WET" or m.wet_film.has(op)):
						from_env_p = false
					else:
						for ep_chk in m.entities:
							if int(ep_chk.get("hp", 0)) <= 0 or str(ep_chk.get("kind", "")) != "PROP":
								continue
							var pk_chk: String = str(ep_chk.get("prop_kind", ""))
							if (pk_chk == "OIL_CASK" or pk_chk == "PRISM") and float(ep_chk.get("player_touched_t", 0.0)) > 0.0:
								var ep_t: Vector2i = ep_chk.get("pos", Vector2i(-99, -99))
								var ew_chk: Vector2 = ep_chk.get("wpos", _tile_center(ep_t))
								if ep_t == op or ew_chk.distance_squared_to(op_w) <= 32.0 * 32.0:
									from_env_p = false
									break
				w_ps.on_piston_slam(ob, from_env_p)
			var dmg: int = int(ob.get("damage", 14))
			for e in m.entities.duplicate():
				if int(e.get("hp", 0)) <= 0:
					continue
				var ew: Vector2 = e.get("wpos", _tile_center(e.get("pos", Vector2i(-99, -99))))
				if ew.distance_squared_to(op_w) > 30.0 * 30.0:
					continue
				var ek: String = str(e.get("kind", ""))
				if ek == "PLAYER":
					m._damage_player_hazard(dmg, Color("#facc15"), "PISTON CRUSH -%d!")
				elif ek == "MONSTER":
					var p_eng_p: bool = m.is_monster_player_engaged(e)
					var was_alive: bool = int(e.get("hp", 0)) > 0
					e["armor_crack_timer"] = maxf(float(e.get("armor_crack_timer", 0.0)), 4.0)
					if not p_eng_p: m.begin_env_autonomous()
					m._damage_entity(e, dmg, Color("#facc15"), "FORGE CRUSH -%d!", true)
					if was_alive and int(e.get("hp", 0)) <= 0 and p_eng_p:
						m.complete_accident_challenge("piston_crush")
					if not p_eng_p: m.end_env_autonomous()
				elif ek == "PROP" and str(e.get("prop_kind", "")) == "OIL_CASK" and not bool(e.get("ruptured", false)) and m.elemental != null:
					var p_pr_p: bool = float(e.get("player_touched_t", 0.0)) > 0.0
					if not p_pr_p: m.begin_env_autonomous()
					m.elemental.ignite_oil_cask_fuse(e)
					if not p_pr_p: m.end_env_autonomous()
			# Push surviving actors cleanly outside the lowered piston head (<= 22 px -> 30 px).
			var push_dirs: Array[Vector2] = [
				Vector2(1.0, 0.0),
				Vector2(-1.0, 0.0),
				Vector2(0.0, 1.0),
				Vector2(0.0, -1.0),
			]
			var diag_dirs: Array[Vector2] = [
				Vector2(1.0, 1.0).normalized(),
				Vector2(1.0, -1.0).normalized(),
				Vector2(-1.0, 1.0).normalized(),
				Vector2(-1.0, -1.0).normalized(),
			]
			for e_pc in m.entities:
				if int(e_pc.get("hp", 0)) <= 0 or bool(e_pc.get("dead_handled", false)):
					continue
				var ek_pc: String = str(e_pc.get("kind", ""))
				if ek_pc != "PLAYER" and ek_pc != "MONSTER":
					continue
				var ew_pc: Vector2 = e_pc.get("wpos", _tile_center(e_pc.get("pos", Vector2i(-99, -99)))) as Vector2
				if ew_pc.distance_squared_to(op_w) > 22.0 * 22.0:
					continue
				var d_pc: Vector2 = ew_pc - op_w
				var pref_pc: Vector2 = d_pc.normalized() if d_pc.length_squared() > 0.01 else Vector2(1.0, 0.0)
				var chosen_ok: bool = false
				var best_w_pc: Vector2 = ew_pc
				var best_t_pc: Vector2i = e_pc.get("pos", op) as Vector2i
				if d_pc.length_squared() > 0.01:
					var rad_w: Vector2 = op_w + pref_pc * 30.0
					var rad_t := Vector2i(int(floor(rad_w.x / TILE_SIZE)), int(floor(rad_w.y / TILE_SIZE)))
					if rad_t != op and rad_t.x >= 0 and rad_t.y >= 0 and rad_t.x < m.map_w and rad_t.y < m.map_h and not m.walls.has(rad_t) and not m.chasms.has(rad_t) and not (m.doors.has(rad_t) and not bool(m.doors[rad_t].get("open", false))):
						best_w_pc = rad_w
						best_t_pc = rad_t
						chosen_ok = true
				if not chosen_ok:
					var best_dot: float = -2.0
					for pd_c in push_dirs:
						var cw_c: Vector2 = op_w + pd_c * 30.0
						var ct_c := Vector2i(int(floor(cw_c.x / TILE_SIZE)), int(floor(cw_c.y / TILE_SIZE)))
						if ct_c.x < 0 or ct_c.y < 0 or ct_c.x >= m.map_w or ct_c.y >= m.map_h:
							continue
						if m.walls.has(ct_c) or m.chasms.has(ct_c):
							continue
						if m.doors.has(ct_c) and not bool(m.doors[ct_c].get("open", false)):
							continue
						var dot_c: float = pd_c.dot(pref_pc)
						if dot_c > best_dot:
							best_dot = dot_c
							best_w_pc = cw_c
							best_t_pc = ct_c
							chosen_ok = true
				if not chosen_ok:
					var best_dot_d: float = -2.0
					for dd_c in diag_dirs:
						var cw_d: Vector2 = op_w + dd_c * 30.0
						var ct_d := Vector2i(int(floor(cw_d.x / TILE_SIZE)), int(floor(cw_d.y / TILE_SIZE)))
						if ct_d.x < 0 or ct_d.y < 0 or ct_d.x >= m.map_w or ct_d.y >= m.map_h:
							continue
						if m.walls.has(ct_d) or m.chasms.has(ct_d):
							continue
						if m.doors.has(ct_d) and not bool(m.doors[ct_d].get("open", false)):
							continue
						var dot_d: float = dd_c.dot(pref_pc)
						if dot_d > best_dot_d:
							best_dot_d = dot_d
							best_w_pc = cw_d
							best_t_pc = ct_d
							chosen_ok = true
				if chosen_ok:
					e_pc["wpos"] = best_w_pc
					e_pc["pos"] = best_t_pc
		else:
			var cur_rt_a: float = float(ob.get("_piston_rebound_t", -1.0))
			ob["_piston_warn_t"] = 1.0 if (cur_rt_a >= 0.0 and cur_rt_a < 0.08) else 0.0
	elif clk >= period - tele_win:
		ob["state"] = "TELEGRAPH"
		ob["_piston_warn_t"] = clampf((clk - (period - tele_win)) / maxf(0.05, tele_win), 0.0, 1.0)
		if prev_st != "TELEGRAPH":
			var near_wu: bool = true
			if not m.player_ent.is_empty():
				var pw_wu: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent.get("pos", op))) as Vector2
				near_wu = op_w.distance_squared_to(pw_wu) < (650.0 * 650.0)
			if near_wu and m.diorama_3d != null and is_instance_valid(m.diorama_3d) and m.diorama_3d.has_method("spawn_piston_slam_fx_3d"):
				m.diorama_3d.call("spawn_piston_slam_fx_3d", op, true)
	else:
		ob["state"] = "IDLE"
		ob["_piston_warn_t"] = 0.0

func _step_crumbling_slab(ob: Dictionary, sim_dt: float) -> void:
	var op: Vector2i = ob["pos"]
	var op_w: Vector2 = _tile_center(op)
	var st: String = str(ob.get("state", "INTACT"))
	if st == "INTACT":
		# Any grounded actor or heavy rolling boulder triggers the crack!
		if _step_in_frame:
			var gw_cn: int = _step_gw_wpos.size()
			for gci in range(gw_cn):
				if _step_gw_slab_trig[gci] != 0 and _step_gw_wpos[gci].distance_squared_to(op_w) <= 676.0:
					ob["state"] = "SHAKING"
					ob["crumble_timer"] = maxf(0.22, float(ob.get("active_dur", 0.62)))
					if m.sfx != null:
						m.sfx.play_at("pillar_crumble", op_w, -8.0, 1.08)
					m._spawn_popup(op, "CRUMBLING!", Color("#fbbf24"))
					break
		else:
			for e in m.entities:
				if int(e.get("hp", 0)) <= 0:
					continue
				if float(e.get("height_z", 0.0)) > 0.14:
					continue
				var ek: String = str(e.get("kind", ""))
				if ek == "PROP" and str(e.get("prop_kind", "")) != "BOULDER":
					continue
				var ew: Vector2 = e.get("wpos", _tile_center(e.get("pos", Vector2i(-99, -99))))
				if ew.distance_squared_to(op_w) <= 26.0 * 26.0:
					ob["state"] = "SHAKING"
					ob["crumble_timer"] = maxf(0.22, float(ob.get("active_dur", 0.62)))
					if m.sfx != null:
						m.sfx.play_at("pillar_crumble", op_w, -8.0, 1.08)
					m._spawn_popup(op, "CRUMBLING!", Color("#fbbf24"))
					break
	elif st == "SHAKING":
		ob["crumble_timer"] = float(ob["crumble_timer"]) - sim_dt
		if float(ob["crumble_timer"]) <= 0.0:
			ob["state"] = "COLLAPSED"
			ob["respawn_timer"] = float(ob.get("period", 5.5))
			if m.sfx != null:
				m.sfx.play_at("boom", op_w, -9.0, 1.12)
			if m.diorama_3d != null and m.diorama_3d.active:
				m.diorama_3d.spawn_debris_3d(op, "STONE", 10)
			if m.realtime != null:
				m.realtime.mark_nav_dirty()
			_drop_grounded_actors_at(op, "saw_or_crumble")
	elif st == "COLLAPSED":
		var resp: float = float(ob.get("period", 5.5))
		if resp > 0.5:
			ob["respawn_timer"] = float(ob.get("respawn_timer", resp)) - sim_dt
			if float(ob["respawn_timer"]) <= 0.0:
				ob["state"] = "INTACT"
				if m.realtime != null:
					m.realtime.mark_nav_dirty()

func _drop_grounded_actors_at(op: Vector2i, challenge_id: String = "") -> void:
	var op_w: Vector2 = _tile_center(op)
	for e in m.entities.duplicate():
		if int(e.get("hp", 0)) <= 0:
			continue
		if float(e.get("height_z", 0.0)) > 0.14:
			continue
		var ew: Vector2 = e.get("wpos", _tile_center(e.get("pos", Vector2i(-99, -99))))
		if ew.distance_squared_to(op_w) > 28.0 * 28.0:
			continue
		var ek: String = str(e.get("kind", ""))
		if ek == "PLAYER":
			var safe_t: Vector2i = m.arch._find_nearest_safe_floor(op)
			if safe_t != Vector2i(-1, -1):
				e["pos"] = safe_t
				e["wpos"] = _tile_center(safe_t)
				e["vel"] = Vector2.ZERO
			m._damage_player_hazard(3, Color("#fb923c"), "PIT SCRAMBLE -%d!")
		elif ek == "MONSTER":
			var p_eng_d: bool = m.is_monster_player_engaged(e)
			var m_hp: int = int(e.get("hp", 1))
			if not p_eng_d: m.begin_env_autonomous()
			m._damage_entity(e, m_hp + 20, Color("#f43f5e"), "ABYSS DROP!")
			if challenge_id != "" and p_eng_d:
				m.complete_accident_challenge(challenge_id)
			if not p_eng_d: m.end_env_autonomous()

func _step_saw_track(ob: Dictionary, sim_dt: float) -> void:
	var lane: Array[Vector2i] = get_obstacle_lane_tiles(ob)
	if lane.is_empty():
		lane.append(ob["pos"])
	var base_e: int = _compute_lane_base_elev(ob, lane)
	var base_y3: float = Builder.elev_to_y(base_e)
	ob["base_elev"] = base_e
	ob["plat_base_y3"] = base_y3
	ob["plat_deck_z"] = SAW_DECK_Z
	ob["plat_radius"] = 22.0

	var span: float = maxf(1.0, float(lane.size() - 1))
	var period: float = maxf(1.0, float(ob["period"]))
	var speed_t: float = (2.0 / period) # full back-and-forth in `period` seconds
	var st: float = float(ob.get("saw_t", 0.0)) + float(ob.get("saw_dir_sign", 1.0)) * speed_t * sim_dt
	if st >= 1.0:
		st = 1.0 - (st - 1.0)
		ob["saw_dir_sign"] = -1.0
	elif st <= 0.0:
		st = -st
		ob["saw_dir_sign"] = 1.0
	st = clampf(st, 0.0, 1.0)
	ob["saw_t"] = st
	ob["state"] = "ACTIVE"

	var start_w: Vector2 = ob.get("_lane_start_w", _tile_center(lane[0])) as Vector2
	var end_w: Vector2 = ob.get("_lane_end_w", _tile_center(lane[lane.size() - 1])) as Vector2
	var prev_w: Vector2 = ob.get("plat_wpos", ob.get("saw_wpos", start_w)) as Vector2
	var saw_w: Vector2 = start_w.lerp(end_w, st)
	ob["saw_wpos"] = saw_w
	ob["plat_prev_wpos"] = prev_w
	ob["plat_wpos"] = saw_w
	ob["plat_delta_wpos"] = saw_w - prev_w

	var oid: String = str(ob["id"])
	var hcds: Dictionary = ob["hit_cds"]
	var saw_hits: Array = []
	if _step_in_frame:
		var an_s: int = _step_actor_ents.size()
		for lsi in range(an_s):
			var ew_s: Vector2 = _step_actor_wpos[lsi]
			if ew_s.distance_squared_to(saw_w) > 625.0:
				continue
			var e_s: Dictionary = _step_actor_ents[lsi] as Dictionary
			if int(e_s.get("hp", 0)) <= 0:
				continue
			if str(e_s.get("platform_id", "")) == oid:
				continue
			var eid_s: String = str(e_s.get("id", ""))
			if hcds.has(eid_s):
				continue
			saw_hits.append([e_s, str(e_s.get("kind", "")), eid_s, ew_s])
	else:
		for e in m.entities:
			if int(e.get("hp", 0)) <= 0:
				continue
			var ek: String = str(e.get("kind", ""))
			if ek == "PROP":
				continue
			if str(e.get("platform_id", "")) == oid:
				continue
			var eid: String = str(e.get("id", ""))
			if hcds.has(eid):
				continue
			var ew: Vector2 = e.get("wpos", _tile_center(e.get("pos", Vector2i(-99, -99))))
			if ew.distance_squared_to(saw_w) <= 25.0 * 25.0:
				saw_hits.append([e, ek, eid, ew])
	var w_saw: Variant = m.get("wow")
	if w_saw != null:
		var saw_dir2_p: Vector2 = (ob.get("_lane_dir2", Vector2.RIGHT) as Vector2) * float(ob["saw_dir_sign"])
		var move_dir_i := Vector2i(int(round(saw_dir2_p.x)), int(round(saw_dir2_p.y)))
		if move_dir_i == Vector2i.ZERO:
			move_dir_i = Vector2i(1, 0)
		var blade_tile := Vector2i(int(floor(saw_w.x / TILE_SIZE)), int(floor(saw_w.y / TILE_SIZE)))
		var saw_props: Array = []
		if _step_in_frame:
			var pn_s: int = _step_saw_prop_ents.size()
			for lpi in range(pn_s):
				if _step_saw_prop_wpos[lpi].distance_squared_to(saw_w) <= 625.0:
					saw_props.append(_step_saw_prop_ents[lpi])
		else:
			for ep_s in m.entities.duplicate():
				if int(ep_s.get("hp", 0)) <= 0 or str(ep_s.get("kind", "")) != "PROP":
					continue
				var pk_s: String = str(ep_s.get("prop_kind", ""))
				if pk_s == "OIL_CASK" or pk_s == "BOULDER" or pk_s == "FORGE_ANVIL":
					var ew_sp: Vector2 = ep_s.get("wpos", _tile_center(ep_s.get("pos", Vector2i(-99, -99))))
					if ew_sp.distance_squared_to(saw_w) <= 625.0:
						saw_props.append(ep_s)
		for p_raw in saw_props:
			var p_s: Dictionary = p_raw as Dictionary
			if int(p_s.get("hp", 0)) <= 0 or bool(p_s.get("ruptured", false)):
				continue
			if str(p_s.get("kind", "")) != "PROP":
				continue
			if str(p_s.get("platform_id", "")) == oid:
				continue
			if float(p_s.get("height_z", 0.0)) > 0.14:
				continue
			var p_tile: Vector2i = p_s.get("pos", blade_tile)
			var p_y3: float = float(p_s.get("platform_base_y3", Builder.elev_to_y(m._get_elev(p_tile)))) if str(p_s.get("platform_id", "")) != "" else Builder.elev_to_y(m._get_elev(p_tile))
			if absf(p_y3 - base_y3) > 1.35:
				continue
			var pid_s: String = str(p_s.get("id", ""))
			var pcd_key: String = "_wsp_" + (pid_s if pid_s != "" else "%d_%d" % [p_tile.x, p_tile.y])
			if hcds.has(pcd_key):
				continue
			var consumed: bool = bool(w_saw.on_saw_contact(ob, p_s, blade_tile, move_dir_i))
			if consumed and str(p_s.get("prop_kind", "")) == "OIL_CASK":
				p_s["ruptured"] = true
				p_s["hp"] = 0
				hcds[pcd_key] = 0.55
			else:
				hcds[pcd_key] = 0.45
	if saw_hits.is_empty():
		return
	var saw_dir2: Vector2 = (ob.get("_lane_dir2", Vector2.RIGHT) as Vector2) * float(ob["saw_dir_sign"])
	var dmg: int = int(ob.get("damage", 7))
	for sh in saw_hits:
		var e: Dictionary = sh[0] as Dictionary
		if int(e.get("hp", 0)) <= 0:
			continue
		var ek: String = str(sh[1])
		var eid: String = str(sh[2])
		var ew: Vector2 = sh[3] as Vector2
		var e_y3: float = float(e.get("platform_base_y3", Builder.elev_to_y(m._get_elev(e.get("pos", lane[0]))))) if str(e.get("platform_id", "")) != "" else Builder.elev_to_y(m._get_elev(e.get("pos", lane[0])))
		if absf(e_y3 - base_y3) > 1.35:
			continue
		if float(e.get("height_z", 0.0)) > 0.14:
			if ek == "PLAYER" and float(ob.get("vault_pop_cd", 0.0)) <= 0.0:
				ob["vault_pop_cd"] = 0.8
				var gp := Vector2i(int(floor(ew.x / TILE_SIZE)), int(floor(ew.y / TILE_SIZE)))
				m._spawn_popup(gp, "BLADE VAULT!", Color("#7dd3fc"))
			continue
		hcds[eid] = 0.55
		var push_d: Vector2 = (ew - saw_w).normalized() if ew.distance_squared_to(saw_w) > 1.0 else saw_dir2
		e["vel"] = push_d * 290.0
		if m.sfx != null:
			m.sfx.play_at("slash", saw_w, -7.5, 1.16)
		if ek == "PLAYER":
			m._damage_player_hazard(dmg, Color("#f43f5e"), "FOUNDRY SAW -%d!")
		elif ek == "MONSTER":
			var p_eng_s: bool = m.is_monster_player_engaged(e)
			var was_a: bool = int(e.get("hp", 0)) > 0
			if not p_eng_s: m.begin_env_autonomous()
			m._damage_entity(e, dmg, Color("#f43f5e"), "SLICED -%d!", true)
			if was_a and int(e.get("hp", 0)) <= 0 and p_eng_s:
				m.complete_accident_challenge("saw_or_crumble")
			if not p_eng_s: m.end_env_autonomous()

func _play_dock_clack(wpos: Vector2, dock_end: int, ob_id: String = "") -> void:
	if m == null or m.sfx == null:
		return
	var pitch_v: float = 0.95 if dock_end == 0 else 1.04
	var is_rider: bool = (ob_id != "" and not m.player_ent.is_empty() and str(m.player_ent.get("platform_id", "")) == ob_id)
	m.sfx.play_machinery_at("machinery_latch", wpos, -18.5, pitch_v, is_rider)

func _step_rail_shuttle(ob: Dictionary, sim_dt: float, has_sw: bool, sw_now: bool) -> void:
	var lane: Array[Vector2i] = get_obstacle_lane_tiles(ob)
	if lane.is_empty():
		lane.append(ob["pos"])
	var base_e: int = _compute_lane_base_elev(ob, lane)
	var base_y3: float = Builder.elev_to_y(base_e)
	ob["base_elev"] = base_e
	ob["plat_base_y3"] = base_y3
	ob["plat_deck_z"] = SHUTTLE_DECK_Z
	ob["plat_radius"] = 26.0

	var start_w: Vector2 = ob.get("_lane_start_w", _tile_center(lane[0])) as Vector2
	var end_w: Vector2 = ob.get("_lane_end_w", _tile_center(lane[lane.size() - 1])) as Vector2
	var prev_w: Vector2 = ob.get("plat_wpos", start_w) as Vector2
	ob["plat_prev_wpos"] = prev_w

	# Heavy Boulder / Forge Anvil jam check (turns moving shuttle into a stationary pinned bridge!)
	var jammed_now: bool = false
	if _step_in_frame:
		var jn_r: int = _step_jam_wpos.size()
		for ji_r in range(jn_r):
			if _step_jam_wpos[ji_r].distance_squared_to(prev_w) <= 784.0:
				var er: Dictionary = _step_jam_ents[ji_r] as Dictionary
				var e_y3: float = float(er.get("platform_base_y3", Builder.elev_to_y(m._get_elev(er.get("pos", lane[0]))))) if str(er.get("platform_id", "")) != "" else Builder.elev_to_y(m._get_elev(er.get("pos", lane[0])))
				if absf(e_y3 - base_y3) <= 1.35:
					jammed_now = true
					break
	else:
		for e in m.entities:
			if int(e.get("hp", 0)) <= 0 or str(e.get("kind", "")) != "PROP":
				continue
			var pk: String = str(e.get("prop_kind", ""))
			if pk in ["BOULDER", "FORGE_ANVIL"]:
				var ew: Vector2 = e.get("wpos", _tile_center(e.get("pos", Vector2i(-99, -99))))
				if ew.distance_squared_to(prev_w) <= 28.0 * 28.0:
					var e_y3: float = float(e.get("platform_base_y3", Builder.elev_to_y(m._get_elev(e.get("pos", lane[0]))))) if str(e.get("platform_id", "")) != "" else Builder.elev_to_y(m._get_elev(e.get("pos", lane[0])))
					if absf(e_y3 - base_y3) <= 1.35:
						jammed_now = true
						break
	if jammed_now:
		if not bool(ob.get("jammed", false)):
			ob["jammed"] = true
			ob["heavy_jammed"] = true
			if m.sfx != null:
				m.sfx.play_at("shield_block", prev_w, -6.0, 0.84)
			var jtp := Vector2i(int(floor(prev_w.x / TILE_SIZE)), int(floor(prev_w.y / TILE_SIZE)))
			m._spawn_popup(jtp, "SHUTTLE JAMMED!", Color("#fde047"))
			if m.has_method("record_chain_event"):
				m.record_chain_event("OBSTACLE_ACTUATED", {"id": str(ob.get("id", "")), "kind": "RAIL_SHUTTLE", "pos": jtp, "heavy_jammed": true})
		ob["state"] = "JAMMED"
		ob["plat_delta_wpos"] = Vector2.ZERO
		return
	ob["jammed"] = false
	ob["heavy_jammed"] = false

	# Linked switch brakes & holds shuttle in place while pressed
	if has_sw and sw_now:
		ob["state"] = "IDLE"
		ob["plat_delta_wpos"] = Vector2.ZERO
		return

	var period: float = maxf(1.0, float(ob["period"]))
	var act_d: float = float(ob["active_dur"])
	var clk: float = float(ob["clock"]) + sim_dt
	if clk >= period:
		clk = fposmod(clk, period)
		ob["cycle_count"] = int(ob["cycle_count"]) + 1
	ob["clock"] = clk

	var cyc_v: Vector3 = _eval_shuttle_cycle_v3(clk, period, act_d)
	var st_t: float = cyc_v.x
	var dock_now: int = int(cyc_v.y)
	var prev_dock: int = int(ob.get("docked_end", -1))
	ob["shuttle_t"] = st_t
	ob["docked_end"] = dock_now
	ob["state"] = "ACTIVE" if cyc_v.z > 0.5 else "IDLE"

	var new_w: Vector2 = start_w.lerp(end_w, st_t)
	ob["plat_wpos"] = new_w
	ob["plat_delta_wpos"] = new_w - prev_w
	if prev_dock == -1 and dock_now >= 0:
		_play_dock_clack(new_w, dock_now, str(ob.get("id", "")))

func _step_forge_hoist(ob: Dictionary, sim_dt: float, has_sw: bool, sw_now: bool) -> void:
	var op: Vector2i = ob["pos"]
	var op_w: Vector2 = _tile_center(op)
	var elev_lo: int = int(ob.get("elev_lo", 0))
	var elev_hi: int = int(ob.get("elev_hi", 2))
	var lo_y: float = Builder.elev_to_y(elev_lo)
	var hi_y: float = Builder.elev_to_y(elev_hi)
	var cur_y3: float = float(ob.get("plat_base_y3", lerpf(lo_y, hi_y, float(ob.get("hoist_t", 0.0)))))

	ob["plat_prev_wpos"] = op_w
	ob["plat_wpos"] = op_w
	ob["plat_delta_wpos"] = Vector2.ZERO
	ob["plat_deck_z"] = HOIST_DECK_Z
	ob["plat_radius"] = 26.0

	# Heavy Boulder / Forge Anvil jam check when aligned with the hoist deck!
	var jammed_now: bool = false
	if _step_in_frame:
		var jn_h: int = _step_jam_wpos.size()
		for ji_h in range(jn_h):
			if _step_jam_wpos[ji_h].distance_squared_to(op_w) <= 784.0:
				var eh: Dictionary = _step_jam_ents[ji_h] as Dictionary
				var e_y3: float = float(eh.get("platform_base_y3", Builder.elev_to_y(m._get_elev(eh.get("pos", op))))) if str(eh.get("platform_id", "")) != "" else Builder.elev_to_y(m._get_elev(eh.get("pos", op)))
				if absf(e_y3 - cur_y3) <= 0.72:
					jammed_now = true
					break
	else:
		for e in m.entities:
			if int(e.get("hp", 0)) <= 0 or str(e.get("kind", "")) != "PROP":
				continue
			var pk: String = str(e.get("prop_kind", ""))
			if pk in ["BOULDER", "FORGE_ANVIL"]:
				var ew: Vector2 = e.get("wpos", _tile_center(e.get("pos", Vector2i(-99, -99))))
				if ew.distance_squared_to(op_w) <= 28.0 * 28.0:
					var e_y3: float = float(e.get("platform_base_y3", Builder.elev_to_y(m._get_elev(e.get("pos", op))))) if str(e.get("platform_id", "")) != "" else Builder.elev_to_y(m._get_elev(e.get("pos", op)))
					if absf(e_y3 - cur_y3) <= 0.72:
						jammed_now = true
						break
	if jammed_now:
		if not bool(ob.get("jammed", false)):
			ob["jammed"] = true
			ob["heavy_jammed"] = true
			if m.sfx != null:
				m.sfx.play_at("shield_block", op_w, -6.0, 0.80)
			m._spawn_popup(op, "HOIST JAMMED!", Color("#fde047"))
			if m.has_method("record_chain_event"):
				m.record_chain_event("OBSTACLE_ACTUATED", {"id": str(ob.get("id", "")), "kind": "FORGE_HOIST", "pos": op, "heavy_jammed": true})
		ob["state"] = "JAMMED"
		return
	ob["jammed"] = false
	ob["heavy_jammed"] = false

	var period: float = maxf(1.0, float(ob["period"]))
	var act_d: float = float(ob["active_dur"])
	var d_eff: float = clampf(act_d, 0.15, period * 0.42)
	var travel: float = maxf(0.16, (period - 2.0 * d_eff) * 0.5)
	var prev_dock: int = int(ob.get("docked_end", -1))

	# Express Counterweight Snap-Latch transit (0.45s crisp flip ignoring current dwell, slams monsters on down-snap!)
	if float(ob.get("hoist_snap_t", 0.0)) > 0.0:
		var rem_s: float = maxf(0.0, float(ob["hoist_snap_t"]) - sim_dt)
		ob["hoist_snap_t"] = rem_s
		var dur_s: float = maxf(0.05, float(ob.get("hoist_snap_dur", 0.45)))
		var u_s: float = clampf(1.0 - rem_s / dur_s, 0.0, 1.0)
		var ease_u: float = 0.5 - 0.5 * cos(u_s * PI)
		var from_t: float = float(ob.get("hoist_snap_from", 0.0))
		var to_t: float = float(ob.get("hoist_snap_to", 0.0))
		var ht_snap: float = lerpf(from_t, to_t, ease_u)
		ob["hoist_t"] = ht_snap
		ob["plat_base_y3"] = lerpf(lo_y, hi_y, ht_snap)
		ob["state"] = "ACTIVE"
		ob["docked_end"] = -1
		if rem_s <= 0.0:
			ob["hoist_t"] = to_t
			ob["plat_base_y3"] = lerpf(lo_y, hi_y, to_t)
			ob["state"] = "IDLE"
			ob["docked_end"] = 1 if to_t >= 0.5 else 0
			ob["clock"] = (d_eff + travel) if to_t >= 0.5 else 0.0
			_play_dock_clack(op_w, int(ob["docked_end"]), str(ob.get("id", "")))
			if to_t <= 0.01:
				# Snapped down to lower landing — crush grounded non-rider MONSTERs standing under the cage!
				var oid_hs: String = str(ob.get("id", ""))
				for e_hs in m.entities.duplicate():
					if int(e_hs.get("hp", 0)) <= 0 or str(e_hs.get("kind", "")) != "MONSTER":
						continue
					if str(e_hs.get("platform_id", "")) == oid_hs or float(e_hs.get("height_z", 0.0)) > 0.14:
						continue
					var ew_hs: Vector2 = e_hs.get("wpos", _tile_center(e_hs.get("pos", Vector2i(-99, -99))))
					if ew_hs.distance_squared_to(op_w) > 30.0 * 30.0:
						continue
					var ey_hs: float = Builder.elev_to_y(m._get_elev(e_hs.get("pos", op)))
					if absf(ey_hs - lo_y) > 0.85:
						continue
					e_hs["knockdown_timer"] = maxf(float(e_hs.get("knockdown_timer", 0.0)), 0.65)
					m._damage_entity(e_hs, 10, Color("#facc15"), "HOIST DROP -10!", true)
		return

	# Linked switch calls & holds lift at the switch's nearest landing elevation!
	if has_sw and sw_now:
		var swp: Vector2i = ob.get("linked_switch_pos", op)
		var sw_y3: float = Builder.elev_to_y(m._get_elev(swp))
		var target_t: float = 1.0 if absf(sw_y3 - hi_y) < absf(sw_y3 - lo_y) else 0.0
		var cur_t: float = float(ob.get("hoist_t", 0.0))
		if absf(cur_t - target_t) <= 0.005:
			ob["hoist_t"] = target_t
			ob["state"] = "IDLE"
			ob["docked_end"] = 1 if target_t >= 0.5 else 0
			ob["clock"] = (d_eff + travel) if target_t >= 0.5 else 0.0
		else:
			ob["hoist_t"] = move_toward(cur_t, target_t, sim_dt / travel)
			ob["state"] = "ACTIVE"
			ob["docked_end"] = -1
		ob["plat_base_y3"] = lerpf(lo_y, hi_y, float(ob["hoist_t"]))
		if prev_dock == -1 and int(ob["docked_end"]) >= 0:
			_play_dock_clack(op_w, int(ob["docked_end"]), str(ob.get("id", "")))
		return

	var clk: float = float(ob["clock"]) + sim_dt
	if clk >= period:
		clk = fposmod(clk, period)
		ob["cycle_count"] = int(ob["cycle_count"]) + 1
	ob["clock"] = clk

	var cyc_h: Vector3 = _eval_shuttle_cycle_v3(clk, period, act_d)
	var ht: float = cyc_h.x
	var dock_now: int = int(cyc_h.y)
	ob["hoist_t"] = ht
	ob["docked_end"] = dock_now
	ob["state"] = "ACTIVE" if cyc_h.z > 0.5 else "IDLE"
	ob["plat_base_y3"] = lerpf(lo_y, hi_y, ht)
	if prev_dock == -1 and dock_now >= 0:
		_play_dock_clack(op_w, dock_now, str(ob.get("id", "")))

func _step_bellows_damper(ob: Dictionary, sim_dt: float) -> void:
	if float(ob.get("overstoke_timer", 0.0)) > 0.0:
		ob["overstoke_timer"] = maxf(0.0, float(ob["overstoke_timer"]) - sim_dt)
		ob["state"] = "ACTIVE" if float(ob["overstoke_timer"]) > 0.0 else "IDLE"
	elif float(ob.get("suppress_timer", 0.0)) > 0.0:
		ob["state"] = "QUENCHED"
	else:
		ob["state"] = "IDLE"

func _step_slag_sluice(ob: Dictionary, sim_dt: float) -> void:
	if str(ob.get("state", "IDLE")) != "ACTIVE":
		return
	ob["sluice_timer"] = maxf(0.0, float(ob.get("sluice_timer", 0.0)) - sim_dt)
	var tmp_tiles: Dictionary = ob.get("sluice_temp_tiles", {}) as Dictionary
	if float(ob["sluice_timer"]) <= 0.0:
		if m.get("hot_casting_beds") is Dictionary:
			for tp_rev in tmp_tiles.keys():
				(m.hot_casting_beds as Dictionary).erase(tp_rev)
		ob["sluice_temp_tiles"] = {}
		ob["sluice_active_tiles"] = []
		ob["sluice_progress"] = 0.0
		ob["state"] = "IDLE"
		return

	var prog: float = float(ob.get("sluice_progress", 0.0)) + sim_dt / 0.18
	ob["sluice_progress"] = prog
	var lane: Array[Vector2i] = get_obstacle_lane_tiles(ob)
	var reach_cnt: int = mini(lane.size(), maxi(1, int(floor(prog)) + 1))
	var act_tiles: Array = ob.get("sluice_active_tiles", []) as Array
	var oil_sl: Variant = m.get("oil_slick")
	var oil_fl: Variant = m.get("oil_film")
	var has_hcb: bool = (m.get("hot_casting_beds") is Dictionary)
	var has_qcb: bool = (m.get("quenched_casting_beds") is Dictionary)
	var has_stm: bool = (m.get("steam_timers") is Dictionary)

	for ti in range(reach_cnt):
		var tp: Vector2i = lane[ti]
		if act_tiles.has(tp):
			continue
		act_tiles.append(tp)
		if m.walls.has(tp) or m.chasms.has(tp):
			continue
		var cur_s: String = str(m.surfaces.get(tp, ""))
		if cur_s == "WET":
			# Water meets molten slag -> billowing 3x3 QUENCH STEAM cloud blinding enemy LOS + cools tp!
			var steam_cnt: int = 0
			for dy_s in range(-1, 2):
				for dx_s in range(-1, 2):
					var np_s: Vector2i = tp + Vector2i(dx_s, dy_s)
					if np_s.x <= 0 or np_s.y <= 0 or np_s.x >= m.map_w - 1 or np_s.y >= m.map_h - 1:
						continue
					if m.walls.has(np_s) or m.chasms.has(np_s):
						continue
					if m.doors.has(np_s) and not bool(m.doors[np_s].get("open", false)):
						continue
					var ns_cur: String = str(m.surfaces.get(np_s, ""))
					if ns_cur in ["WET", "OIL", "ACID", "BURNING"]:
						continue
					if m.has_method("_set_surface"):
						m._set_surface(np_s, "STEAM")
					else:
						m.surfaces[np_s] = "STEAM"
					if has_stm:
						m.steam_timers[np_s] = 5
					if m.has_method("_refresh_surface_neighbors"):
						m._refresh_surface_neighbors(np_s)
					steam_cnt += 1
			if steam_cnt == 0:
				if m.has_method("_set_surface"):
					m._set_surface(tp, "STEAM")
				else:
					m.surfaces[tp] = "STEAM"
				if has_stm:
					m.steam_timers[tp] = 5
				if m.has_method("_refresh_surface_neighbors"):
					m._refresh_surface_neighbors(tp)
			if has_hcb:
				(m.hot_casting_beds as Dictionary).erase(tp)
			m._spawn_popup(tp, "QUENCH STEAM!", Color("#e2e8f0"))
			if m.has_method("record_chain_event"):
				m.record_chain_event("STEAM_ERUPTION", {"pos": tp, "source": "SLAG_SLUICE_QUENCH"})
		else:
			if has_hcb and not (m.hot_casting_beds as Dictionary).has(tp):
				(m.hot_casting_beds as Dictionary)[tp] = true
				tmp_tiles[tp] = true
				if has_qcb:
					(m.quenched_casting_beds as Dictionary).erase(tp)
			var is_oil_s: bool = (cur_s == "OIL") or (oil_sl is Dictionary and (oil_sl as Dictionary).has(tp)) or (oil_fl is Dictionary and (oil_fl as Dictionary).has(tp))
			if is_oil_s:
				if m.elemental != null:
					m.elemental.ignite_connected_oil(tp, 12)
				m._spawn_popup(tp, "MOLTEN FLASH!", Color("#fde047"))
	ob["sluice_active_tiles"] = act_tiles
	ob["sluice_temp_tiles"] = tmp_tiles

func release_seal_lock(ob: Dictionary) -> bool:
	if ob.is_empty() or str(ob.get("kind", "")) != "SEAL_LOCK" or bool(ob.get("is_open", false)):
		return false
	ob["is_open"] = true
	ob["open_frac"] = 1.0
	ob["crank_frac"] = 1.0
	ob["state"] = "OPEN"
	var op: Vector2i = ob.get("pos", Vector2i.ZERO)
	if m != null:
		if m.sfx != null:
			m.sfx.play("brass_clutch", -5.5, 1.06)
		m.alert_noise_grid(op, 5.5)
		var rem_locks: int = m.get_locked_seal_locks().size()
		var broken_count: int = 0
		for ob_slc in m.obstacles:
			if str(ob_slc.get("kind", "")) == "SEAL_LOCK" and not bool(ob_slc.get("destroyed", false)) and bool(ob_slc.get("is_open", false)):
				broken_count += 1
		if m.diorama_3d != null and is_instance_valid(m.diorama_3d):
			if m.diorama_3d.has_method("spin_valve_wheel_3d"):
				m.diorama_3d.call("spin_valve_wheel_3d", op)
			if m.diorama_3d.has_method("on_seal_broken_3d"):
				m.diorama_3d.call("on_seal_broken_3d", broken_count)
		if m.has_method("play_entity_foundry_action") and not m.player_ent.is_empty():
			m.play_entity_foundry_action(m.player_ent, "Wheel_Crank_Heavy", 0.08)
		if rem_locks <= 0:
			m._spawn_popup(op, "🔓 ALL FACILITY LOCKS RELEASED!", Color("#4ade80"))
			m._log("🔓 All Industrial Seal Locks released!")
			if m.get_living_overseers().is_empty() and not m.exit_unsealed_announced:
				m.exit_unsealed_announced = true
				if m.sfx != null:
					m.sfx.play_stinger("exit_unsealed")
				m._spawn_popup(m.stairs_pos, "🔓 DESCENT HATCH UNSEALED!", Color("#4ade80"))
		else:
			m._spawn_popup(op, "🔓 SEAL VALVE RELEASED (%d LEFT)!" % rem_locks, Color("#2dd4bf"))
			m._log("🔓 Seal Lock Valve released — %d remaining on this floor." % rem_locks)
		m._refresh_hud()
		var w_sl: Variant = m.get("wow")
		if w_sl != null:
			w_sl.on_seal_lock_released(ob, rem_locks)
		var lv_sl: Variant = m.get("living") if (is_instance_valid(m) and m is Node and "living" in m) else null
		if lv_sl != null:
			lv_sl.on_seal_lock_released(ob, rem_locks)
		if m.has_method("record_chain_event"):
			m.record_chain_event("OBSTACLE_ACTUATED", {"id": str(ob.get("id", "")), "kind": "SEAL_LOCK", "pos": op, "rem_locks": rem_locks})
	_sync_single_visual(ob, 0.0)
	return true

func _step_toggle_mechanism(ob: Dictionary, sim_dt: float, has_sw: bool, sw_now: bool) -> void:
	var op: Vector2i = ob["pos"]
	var op_w: Vector2 = _tile_center(op)
	var jammed_gate: bool = false
	if _step_in_frame:
		var jn_g: int = _step_jam_wpos.size()
		for ji_g in range(jn_g):
			if _step_jam_wpos[ji_g].distance_squared_to(op_w) <= 676.0:
				jammed_gate = true
				break
	if jammed_gate:
		if not bool(ob.get("jammed", false)):
			ob["jammed"] = true
			ob["heavy_jammed"] = true
			if m.has_method("record_chain_event"):
				m.record_chain_event("OBSTACLE_ACTUATED", {"id": str(ob.get("id", "")), "kind": str(ob.get("kind", "")), "pos": op, "heavy_jammed": true})
		ob["state"] = "JAMMED"
		return
	ob["jammed"] = false
	ob["heavy_jammed"] = false
	var lockdown_on: bool = (m != null and bool(m.get("garrison_lockdown")))
	var want_open: bool = bool(ob.get("start_open", false))
	if has_sw:
		if lockdown_on and want_open:
			# During Garrison Lockdown, open security bulkheads/drawbridges slam SHUT unless switch is weighted!
			want_open = sw_now
		else:
			want_open = (not want_open) if sw_now else want_open
	else:
		var period: float = float(ob["period"])
		var act_d: float = float(ob["active_dur"]) * (0.68 if lockdown_on else 1.0)
		var clk: float = fposmod(float(ob["clock"]) + sim_dt, period)
		ob["clock"] = clk
		want_open = (clk < act_d)

	var prev_open: bool = bool(ob.get("is_open", false))
	if want_open != prev_open:
		ob["is_open"] = want_open
		ob["state"] = "OPEN" if want_open else "CLOSED"
		if m.sfx != null:
			m.sfx.play_machinery_at("gate_slide", _tile_center(ob["pos"]), -16.5, 0.96 if want_open else 0.88)
		if m.realtime != null:
			m.realtime.mark_nav_dirty()
		if str(ob.get("kind", "")) == "DRAWBRIDGE" and not want_open:
			_drop_grounded_actors_at(ob["pos"], "saw_or_crumble")

	var target_f: float = 1.0 if want_open else 0.0
	var cur_ofr: float = float(ob.get("open_frac", target_f))
	if absf(cur_ofr - target_f) > 0.001:
		ob["open_frac"] = lerpf(cur_ofr, target_f, minf(1.0, sim_dt * 11.0))
	elif cur_ofr != target_f:
		ob["open_frac"] = target_f

# ------------------------------------------------------------------------------
# 2D Classic Visuals (Lightweight ColorRect / Polygon2D markers)
# ------------------------------------------------------------------------------

func _spawn_2d_visual(ob: Dictionary) -> void:
	if m == null or m.surface_layer == null:
		return
	var op: Vector2i = ob["pos"]
	var el: int = m._get_elev(op)
	var n := Node2D.new()
	n.position = _tile_center(op) + Vector2(0.0, m._elev_y_offset(el))
	n.z_index = 4 if el >= 2 else 2

	var bg := ColorRect.new()
	bg.name = "Base"
	bg.position = Vector2(-18.0, -18.0)
	bg.size = Vector2(36.0, 36.0)
	bg.color = Color(0.18, 0.16, 0.20, 0.78)
	n.add_child(bg)

	var kind: String = str(ob.get("kind", ""))
	if kind == "CRUMBLING_SLAB":
		# Crisp 2D fractured flagstone slab with branching dark stone fissures & chipped bevels
		bg.position = Vector2(-22.0, -22.0)
		bg.size = Vector2(44.0, 44.0)
		bg.color = Color(0.24, 0.25, 0.29, 0.96)
		var cracks_2d := Node2D.new()
		cracks_2d.name = "Cracks2D"
		var c_paths: Array = [
			PackedVector2Array([Vector2(-20, -14), Vector2(-6, -4), Vector2(3, 2), Vector2(18, 15)]),
			PackedVector2Array([Vector2(16, -18), Vector2(5, -5), Vector2(3, 2), Vector2(-15, 18)]),
			PackedVector2Array([Vector2(-6, -4), Vector2(-19, 5)]),
			PackedVector2Array([Vector2(5, -5), Vector2(20, -2)]),
		]
		for cp2 in c_paths:
			var hi := Line2D.new()
			hi.points = cp2
			hi.position = Vector2(1.0, 1.0)
			hi.width = 2.6
			hi.default_color = Color(0.54, 0.56, 0.62, 0.65)
			cracks_2d.add_child(hi)
			var ln := Line2D.new()
			ln.points = cp2
			ln.width = 2.2
			ln.default_color = Color(0.04, 0.045, 0.06, 0.96)
			cracks_2d.add_child(ln)
		n.add_child(cracks_2d)
	elif kind == "SAW_TRACK":
		# Spinning crimson saw blade base + crisp rideable iron-and-brass carriage cap on top!
		bg.position = Vector2(-20.0, -20.0)
		bg.size = Vector2(40.0, 40.0)
		bg.color = Color(0.86, 0.24, 0.22, 0.90)
		var brass_rim := ColorRect.new()
		brass_rim.name = "CarriageRim"
		brass_rim.position = Vector2(-14.0, -14.0)
		brass_rim.size = Vector2(28.0, 28.0)
		brass_rim.color = Color("#d9a441")
		n.add_child(brass_rim)
		var deck_2d := ColorRect.new()
		deck_2d.name = "CarriageDeck"
		deck_2d.position = Vector2(-11.0, -11.0)
		deck_2d.size = Vector2(22.0, 22.0)
		deck_2d.color = Color(0.20, 0.22, 0.27, 0.98)
		n.add_child(deck_2d)
	elif kind == "RAIL_SHUTTLE":
		# Heavy iron flatbed cart + brass corner bollards + dock/transit status bar
		bg.position = Vector2(-21.0, -21.0)
		bg.size = Vector2(42.0, 42.0)
		bg.color = Color(0.22, 0.24, 0.29, 0.96)
		for bx2 in [-20.0, 14.0]:
			for by2 in [-20.0, 14.0]:
				var bol := ColorRect.new()
				bol.position = Vector2(bx2, by2)
				bol.size = Vector2(6.0, 6.0)
				bol.color = Color("#e2b04a")
				n.add_child(bol)
		var glow_s := ColorRect.new()
		glow_s.name = "Glow"
		glow_s.position = Vector2(-12.0, -4.0)
		glow_s.size = Vector2(24.0, 8.0)
		glow_s.color = Color("#fde047")
		n.add_child(glow_s)
	elif kind == "FORGE_HOIST":
		# Grated vertical lift cage with brass safety border + status bar
		bg.position = Vector2(-22.0, -22.0)
		bg.size = Vector2(44.0, 44.0)
		bg.color = Color("#d9a441")
		var inner_h := ColorRect.new()
		inner_h.name = "HoistDeck2D"
		inner_h.position = Vector2(-18.0, -18.0)
		inner_h.size = Vector2(36.0, 36.0)
		inner_h.color = Color(0.18, 0.21, 0.26, 0.96)
		n.add_child(inner_h)
		var glow_h := ColorRect.new()
		glow_h.name = "Glow"
		glow_h.position = Vector2(-12.0, -4.0)
		glow_h.size = Vector2(24.0, 8.0)
		glow_h.color = Color("#38bdf8")
		n.add_child(glow_h)
	elif kind == "BELLOWS_DAMPER":
		# Forged iron draft damper valve + brass lever indicator
		bg.position = Vector2(-18.0, -18.0)
		bg.size = Vector2(36.0, 36.0)
		bg.color = Color(0.20, 0.22, 0.27, 0.95)
		var lever2 := ColorRect.new()
		lever2.name = "DamperBar2D"
		lever2.position = Vector2(-4.0, -16.0)
		lever2.size = Vector2(8.0, 26.0)
		lever2.color = Color("#e2b04a")
		n.add_child(lever2)
		var glow_bd := ColorRect.new()
		glow_bd.name = "Glow"
		glow_bd.position = Vector2(-9.0, -9.0)
		glow_bd.size = Vector2(18.0, 18.0)
		glow_bd.color = Color("#f59e0b")
		n.add_child(glow_bd)
	elif kind == "SLAG_SLUICE":
		# Forged iron sluice diverter gate + brass wheel cross + molten status glow
		bg.position = Vector2(-19.0, -19.0)
		bg.size = Vector2(38.0, 38.0)
		bg.color = Color(0.22, 0.18, 0.20, 0.96)
		var wh_h := ColorRect.new()
		wh_h.position = Vector2(-14.0, -3.0)
		wh_h.size = Vector2(28.0, 6.0)
		wh_h.color = Color("#d9a441")
		n.add_child(wh_h)
		var wh_v := ColorRect.new()
		wh_v.position = Vector2(-3.0, -14.0)
		wh_v.size = Vector2(6.0, 28.0)
		wh_v.color = Color("#d9a441")
		n.add_child(wh_v)
		var glow_ss := ColorRect.new()
		glow_ss.name = "Glow"
		glow_ss.position = Vector2(-9.0, -9.0)
		glow_ss.size = Vector2(18.0, 18.0)
		glow_ss.color = Color("#fb923c")
		n.add_child(glow_ss)
	elif kind == "SLAG_SEALED_GATE":
		# Heavy iron vault bulkhead welded shut with dark orange cooled slag crust
		bg.position = Vector2(-22.0, -22.0)
		bg.size = Vector2(44.0, 44.0)
		bg.color = Color(0.16, 0.17, 0.22, 0.98)
		var slag2 := ColorRect.new()
		slag2.name = "SlagCrust2D"
		slag2.position = Vector2(-18.0, -8.0)
		slag2.size = Vector2(36.0, 16.0)
		slag2.color = Color(0.45, 0.16, 0.08, 0.96)
		n.add_child(slag2)
		var glow_sg := ColorRect.new()
		glow_sg.name = "Glow"
		glow_sg.position = Vector2(-14.0, -3.0)
		glow_sg.size = Vector2(28.0, 6.0)
		glow_sg.color = Color("#fb923c")
		n.add_child(glow_sg)
	elif kind == "SABOTEUR_PULLEY":
		# Brass escape winch pulley + cyan anchor hook
		bg.position = Vector2(-16.0, -16.0)
		bg.size = Vector2(32.0, 32.0)
		bg.color = Color("#b88930")
		var glow_sp := ColorRect.new()
		glow_sp.name = "Glow"
		glow_sp.position = Vector2(-8.0, -8.0)
		glow_sp.size = Vector2(16.0, 16.0)
		glow_sp.color = Color("#38bdf8")
		n.add_child(glow_sp)
	else:
		var glow := ColorRect.new()
		glow.name = "Glow"
		glow.position = Vector2(-12.0, -12.0)
		glow.size = Vector2(24.0, 24.0)
		glow.color = Color("#fb923c")
		n.add_child(glow)

	m.surface_layer.add_child(n)
	ob["node2d"] = n

	var swp: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
	if swp != Vector2i(-1, -1) and kind != "SABOTEUR_PULLEY" and m.floor_layer != null:
		var swn := Node2D.new()
		swn.position = _tile_center(swp) + Vector2(0.0, m._elev_y_offset(m._get_elev(swp)))
		swn.z_index = 3
		var sr := ColorRect.new()
		sr.name = "Plate"
		sr.position = Vector2(-14.0, -14.0)
		sr.size = Vector2(28.0, 28.0)
		sr.color = Color(0.62, 0.48, 0.20, 0.85)
		swn.add_child(sr)
		m.floor_layer.add_child(swn)
		ob["switch_node2d"] = swn

# ------------------------------------------------------------------------------
# True 3D Diorama Visuals (Zero Extra Lights, Shared Meshes & Materials!)
# ------------------------------------------------------------------------------

func _release_sluice_dup_mat(ob: Dictionary) -> void:
	if not ob.has("_sluice_dup_mat"):
		return
	var old_m: Variant = ob["_sluice_dup_mat"]
	ob.erase("_sluice_dup_mat")
	if m != null and m.diorama_3d != null and is_instance_valid(m.diorama_3d):
		var fm_v: Variant = m.diorama_3d.get("_fov_shader_mats")
		if fm_v is Array:
			(fm_v as Array).erase(old_m)

func _get_flame_vent_jet_mat() -> Material:
	if _shared_mats_3d.has("flame_beam_jet"):
		var cached: Variant = _shared_mats_3d["flame_beam_jet"]
		if cached is ShaderMaterial:
			return cached as ShaderMaterial
	if m != null and m.diorama_3d != null and is_instance_valid(m.diorama_3d):
		var dm_v: Variant = m.diorama_3d.get("_mats")
		if dm_v is Dictionary:
			var dm := dm_v as Dictionary
			var base_v: Variant = dm.get("fire_oil", dm.get("fire"))
			if base_v is ShaderMaterial:
				var jet_m := (base_v as ShaderMaterial).duplicate() as ShaderMaterial
				jet_m.render_priority = 5
				jet_m.set_shader_parameter("billboard_y", 0.0)
				jet_m.set_shader_parameter("speed", 2.6)
				jet_m.set_shader_parameter("hdr_intensity", 0.86)
				jet_m.set_shader_parameter("soft_depth", 0.22)
				jet_m.set_shader_parameter("alpha_mult", 0.92)
				jet_m.set_shader_parameter("multi_tongue", 1.0)
				jet_m.set_shader_parameter("smoke_mode", 0.0)
				jet_m.set_shader_parameter("tint_color", Color(1.0, 0.86, 0.70))
				_shared_mats_3d["flame_beam_jet"] = jet_m
				return jet_m
	return _get_mat_3d("flame_beam", Color(0.95, 0.32, 0.05), 0.0, 0.35, Color(1.0, 0.38, 0.06), 1.45, 0.78)

func _get_flame_vent_jet_mesh(lane_tiles: int) -> ArrayMesh:
	var n_tiles: int = maxi(1, lane_tiles)
	var mkey: String = "flame_jet_%d" % n_tiles
	if _shared_meshes_3d.has(mkey):
		return _shared_meshes_3d[mkey] as ArrayMesh
	var z_end: float = maxf(1.2, float(n_tiles) * TILE_3D - 0.85)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var add_ribbon := func(z0: float, z1: float, y_base: float, y_mid: float, y_tip: float, hw0: float, hw1: float, hw2: float, roll_rad: float) -> void:
		var segs: int = 4
		var cr: float = cos(roll_rad)
		var sr: float = sin(roll_rad)
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		var prev_v: float = 1.0
		var nrm := Vector3(-sr, cr, 0.0)
		for si in range(segs + 1):
			var t: float = float(si) / float(segs)
			var zv: float = lerpf(z0, z1, t)
			var yc: float = lerpf(lerpf(y_base, y_mid, t), lerpf(y_mid, y_tip, t), t)
			var hw: float = lerpf(lerpf(hw0, hw1, t), lerpf(hw1, hw2, t), t)
			var side := Vector3(cr * hw, sr * hw, 0.0)
			var pl := Vector3(0.0, yc, zv) - side
			var pr := Vector3(0.0, yc, zv) + side
			var uv_y: float = 1.0 - t
			if si > 0:
				st.set_normal(nrm); st.set_color(Color.WHITE); st.set_uv(Vector2(0.0, prev_v)); st.add_vertex(prev_l)
				st.set_normal(nrm); st.set_color(Color.WHITE); st.set_uv(Vector2(1.0, prev_v)); st.add_vertex(prev_r)
				st.set_normal(nrm); st.set_color(Color.WHITE); st.set_uv(Vector2(1.0, uv_y)); st.add_vertex(pr)
				st.set_normal(nrm); st.set_color(Color.WHITE); st.set_uv(Vector2(0.0, prev_v)); st.add_vertex(prev_l)
				st.set_normal(nrm); st.set_color(Color.WHITE); st.set_uv(Vector2(1.0, uv_y)); st.add_vertex(pr)
				st.set_normal(nrm); st.set_color(Color.WHITE); st.set_uv(Vector2(0.0, uv_y)); st.add_vertex(pl)
			prev_l = pl
			prev_r = pr
			prev_v = uv_y
	# 4 layered tapered ribbons (0 extra MIs): ground blanket + dual V-wings + central upright tongue fin
	add_ribbon.call(-0.35, z_end + 0.25, 0.20, 0.26, 0.22, 0.58, 0.88, 0.62, 0.0)
	add_ribbon.call(-0.30, z_end, 0.24, 0.30, 0.24, 0.46, 0.70, 0.44, deg_to_rad(32.0))
	add_ribbon.call(-0.30, z_end, 0.24, 0.30, 0.24, 0.46, 0.70, 0.44, deg_to_rad(-32.0))
	add_ribbon.call(-0.32, z_end + 0.10, 0.28, 0.34, 0.26, 0.26, 0.36, 0.22, PI * 0.5)
	var mesh_out: ArrayMesh = st.commit()
	_shared_meshes_3d[mkey] = mesh_out
	return mesh_out

func _get_mat_3d(key: String, col: Color, metallic: float = 0.55, rough: float = 0.42, emit: Color = Color.BLACK, emit_e: float = 0.0, alpha: float = 1.0) -> StandardMaterial3D:
	if _shared_mats_3d.has(key):
		return _shared_mats_3d[key] as StandardMaterial3D
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, alpha)
	mat.metallic = metallic
	mat.roughness = rough
	if emit_e > 0.01:
		mat.emission_enabled = true
		mat.emission = emit
		mat.emission_energy_multiplier = emit_e
	if alpha < 0.99:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shared_mats_3d[key] = mat
	return mat

func rebuild_3d_visuals(parent_3d: Node3D) -> void:
	_root_3d = parent_3d
	_press_archways_3d.clear()
	_press_vis_sig = -1
	if _root_3d == null or not is_instance_valid(_root_3d) or m == null:
		return
	for ch in _root_3d.get_children():
		_root_3d.remove_child(ch)
		ch.queue_free()
	var st_obs_i := SurfaceTool.new(); st_obs_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_obs_b := SurfaceTool.new(); st_obs_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var obs_static_buckets: Dictionary = {"iron": st_obs_i, "brass": st_obs_b}
	for ob in m.obstacles:
		ob["node3d"] = null
		ob["switch_node3d"] = null
		ob["conduit_glow_nodes"] = []
		ob.erase("_lane_cache")
		ob.erase("_cached_base_elev")
		ob.erase("_vc3")
		ob.erase("_vc_sw3")
		ob.erase("_last_mat_key")
		ob.erase("_last_sw_on")
		ob.erase("_last_sh_heat")
		ob.erase("_last_piston_warn_t")
		ob.erase("_last_piston_slam_flash")
		ob.erase("_was_shaking")
		ob.erase("_vis_sig")
		ob.erase("_synced_vis_active")
		ob.erase("_synced_sw_vis")
		ob.erase("_synced_st")
		ob.erase("_synced_open")
		ob.erase("_synced_sw")
		ob.erase("_synced_ofr")
		ob.erase("_synced_cf")
		ob.erase("_synced_ht")
		ob.erase("_synced_pw")
		ob.erase("_fm_synced")
		ob.erase("_sluice_mat_synced")
		_release_sluice_dup_mat(ob)
		ob.erase("_lerp_active")
		ob.erase("_vis_settled")
		ob.erase("_lane_fast_sig")
		ob.erase("_be_fast_sig")
		_spawn_3d_visual(ob, obs_static_buckets)
		_sync_single_visual(ob, 0.0)
	_build_drop_forge_press_archways(obs_static_buckets)
	var iron_mat_s: Material = _get_world_metal("iron", _get_mat_3d("iron_dark", Color(0.16, 0.17, 0.21), 0.78, 0.38))
	var brass_mat_s: Material = _get_world_metal("brass", _get_mat_3d("brass", Color(0.62, 0.46, 0.22), 0.82, 0.34))
	Builder._commit_multi_surface(_root_3d, [[st_obs_i, iron_mat_s], [st_obs_b, brass_mat_s]], "ObstaclesStatic3D", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_sync_press_archways_visibility()

func _get_world_metal(world_key: String, fallback_mat: Material) -> Material:
	if m != null and m.diorama_3d != null and m.diorama_3d._mats.has(world_key):
		var wm: Variant = m.diorama_3d._mats[world_key]
		if wm is Material:
			return wm as Material
	return fallback_mat

func _build_drop_forge_press_archways(static_buckets: Dictionary = {}) -> void:
	if _root_3d == null or not is_instance_valid(_root_3d) or m == null:
		return
	var pistons: Array = []
	for ob in m.obstacles:
		if str(ob.get("kind", "")) == "FORGE_PISTON" and not bool(ob.get("destroyed", false)):
			pistons.append(ob)
	if pistons.size() < 2:
		return
	var iron_mat: Material = _get_world_metal("iron", _get_mat_3d("iron_dark", Color(0.16, 0.17, 0.21), 0.78, 0.38))
	var brass_mat: Material = _get_world_metal("brass", _get_mat_3d("brass", Color(0.62, 0.46, 0.22), 0.82, 0.34))
	var ir_d := Color(0.22, 0.24, 0.28)
	var ir_m := Color(0.32, 0.34, 0.40)
	var br_c := Color(0.86, 0.68, 0.32)
	var paired: Dictionary = {}
	for i in range(pistons.size()):
		var pa: Vector2i = pistons[i]["pos"]
		var ea: int = m._get_elev(pa)
		for j in range(i + 1, pistons.size()):
			var pb: Vector2i = pistons[j]["pos"]
			if m._get_elev(pb) != ea:
				continue
			var dx: int = absi(pa.x - pb.x)
			var dy: int = absi(pa.y - pb.y)
			var aligned_x: bool = (dy == 0 and dx >= 1 and dx <= 3)
			var aligned_y: bool = (dx == 0 and dy >= 1 and dy <= 3)
			if not aligned_x and not aligned_y:
				continue
			var pk: String = "%d,%d-%d,%d" % [mini(pa.x, pb.x), mini(pa.y, pb.y), maxi(pa.x, pb.x), maxi(pa.y, pb.y)]
			if paired.has(pk):
				continue
			paired[pk] = true

			var p3a: Vector3 = _grid_to_3d(pa, 0.0)
			var p3b: Vector3 = _grid_to_3d(pb, 0.0)
			var mid3: Vector3 = (p3a + p3b) * 0.5
			var span_len: float = p3a.distance_to(p3b) + 2.35
			var arch := Node3D.new()
			arch.name = "DropForgePressArchway_%d_%d" % [pa.x, pa.y]
			arch.position = mid3
			if aligned_y:
				arch.rotation.y = PI * 0.5

			# Batched Monumental 45-deg Beveled Stamping Press Archway (9 MIs -> 1 multi-surface MI!)
			var st_ai := SurfaceTool.new(); st_ai.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_ab := SurfaceTool.new(); st_ab.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_beveled_box(st_ai, Vector3(0.0, 3.68, 0.0), Vector3(span_len, 0.52, 0.86), 0.045, ir_d, 0.45, false)
			Builder._add_beveled_box(st_ai, Vector3(0.0, 3.98, 0.0), Vector3(span_len + 0.18, 0.14, 0.98), 0.032, ir_m, 0.45, false)
			Builder._add_box(st_ab, Vector3(0.0, 3.68, 0.0), Vector3(span_len - 0.36, 0.12, 0.94), br_c, 0.6, false)
			var half_s: float = span_len * 0.5 - 0.18
			for sgn_a in [-1.0, 1.0]:
				var sf_a: float = float(sgn_a)
				Builder._add_box(st_ai, Vector3(sf_a * half_s, 1.87, 0.0), Vector3(0.32, 3.74, 0.62), ir_d, 0.45)
				Builder._add_beveled_box(st_ai, Vector3(sf_a * half_s, 0.11, 0.0), Vector3(0.46, 0.22, 0.78), 0.035, ir_m, 0.45)
				Builder._add_oriented_box(st_ab, Vector3(sf_a * (half_s - 0.34), 3.22, 0.0), Vector3(0.68, 0.16, 0.42), Basis(Vector3.BACK, sf_a * 0.72), br_c, 0.6, false)
			Builder._commit_or_merge_surfaces(arch, [[st_ai, iron_mat, "iron"], [st_ab, brass_mat, "brass"]], "PressArchwayMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, arch.transform)

			_root_3d.add_child(arch)
			var tiles_a: Array[Vector2i] = [pa, pb]
			_press_archways_3d.append({"node": arch, "tiles": tiles_a})

func _sync_press_archways_visibility() -> void:
	if _press_archways_3d.is_empty() or m == null:
		return
	var vis_sig: int = (1 if m.intro_pan_active else 0) | ((1 if m.is_map_maker_mode else 0) << 1) | (m.explored_tiles.size() << 2)
	if vis_sig == _press_vis_sig:
		return
	_press_vis_sig = vis_sig
	for pa_d in _press_archways_3d:
		var an: Variant = pa_d.get("node")
		if not is_instance_valid(an):
			continue
		var vis_a: bool = m.intro_pan_active or m.is_map_maker_mode
		if not vis_a:
			for tp_a in pa_d.get("tiles", []):
				if m.is_tile_known(tp_a as Vector2i):
					vis_a = true
					break
		(an as Node3D).visible = vis_a

func _grid_to_3d(p: Vector2i, y_off: float = 0.0) -> Vector3:
	var el: int = m._get_elev(p) if m != null else 1
	return Vector3((float(p.x) + 0.5) * TILE_3D, Builder.elev_to_y(el) + y_off, (float(p.y) + 0.5) * TILE_3D)

func _spawn_3d_visual(ob: Dictionary, static_buckets: Dictionary = {}) -> void:
	if _root_3d == null or not is_instance_valid(_root_3d):
		return
	var kind: String = str(ob.get("kind", "FLAME_VENT"))
	var op: Vector2i = ob["pos"]
	var lane: Array[Vector2i] = get_obstacle_lane_tiles(ob)
	var root := Node3D.new()
	var root_pos: Vector3 = _grid_to_3d(op, 0.0)
	if kind == "SAW_TRACK" or kind == "RAIL_SHUTTLE":
		var base_e3: int = int(ob.get("base_elev", _compute_lane_base_elev(ob, lane)))
		root_pos.y = Builder.elev_to_y(base_e3)
	elif kind == "FORGE_HOIST":
		var elo3: int = int(ob.get("elev_lo", _compute_hoist_elev_bounds(ob).x))
		root_pos.y = Builder.elev_to_y(elo3)
	elif kind in ["FLAME_VENT", "SHOCK_COIL"] and m != null and m.chasms.has(op):
		# Align chasm-mounted cross-gorge jets cleanly with intersecting chasm track elevation (e.g. z=2 saw ride!)
		var cross_e: int = -1
		for other_ob in m.obstacles:
			var ook: String = str(other_ob.get("kind", ""))
			if ook in ["SAW_TRACK", "RAIL_SHUTTLE"]:
				var olane: Array[Vector2i] = get_obstacle_lane_tiles(other_ob)
				for ltp in lane:
					if olane.has(ltp):
						cross_e = maxi(cross_e, int(other_ob.get("base_elev", _compute_lane_base_elev(other_ob, olane))))
						break
		if cross_e < 0:
			cross_e = _compute_lane_base_elev(ob, lane)
		root_pos.y = Builder.elev_to_y(cross_e)
	root.position = root_pos
	_root_3d.add_child(root)
	ob["node3d"] = root

	var iron_mat: Material = _get_world_metal("iron", _get_mat_3d("iron_dark", Color(0.16, 0.17, 0.21), 0.78, 0.38))
	var iron_tread_mat: Material = iron_mat
	var brass_mat: Material = _get_world_metal("brass", _get_mat_3d("brass", Color(0.62, 0.46, 0.22), 0.82, 0.34))
	var brass_bright_mat: Material = brass_mat
	var stone_mat: Material = _get_mat_3d("stone_slab", Color(0.36, 0.35, 0.37), 0.08, 0.86)
	var ir_d := Color(0.22, 0.24, 0.28)
	var ir_m := Color(0.32, 0.34, 0.40)
	var br_c := Color(0.86, 0.68, 0.32)

	match kind:
		"FLAME_VENT":
			# Sculpted 45-deg beveled iron furnace exhaust hood + 5 angled louvered grate slats + corner brass bolts (1 multi-surface MI!)
			var st_vi := SurfaceTool.new(); st_vi.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_vb := SurfaceTool.new(); st_vb.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_beveled_box(st_vi, Vector3(0.0, 0.055, -0.64), Vector3(1.50, 0.11, 0.22), 0.024, ir_d, 0.5)
			Builder._add_beveled_box(st_vi, Vector3(0.0, 0.055, 0.64), Vector3(1.50, 0.11, 0.22), 0.024, ir_d, 0.5)
			Builder._add_beveled_box(st_vi, Vector3(-0.64, 0.055, 0.0), Vector3(0.22, 0.11, 1.06), 0.024, ir_d, 0.5)
			Builder._add_beveled_box(st_vi, Vector3(0.64, 0.055, 0.0), Vector3(0.22, 0.11, 1.06), 0.024, ir_d, 0.5)
			var slat_rot := Basis(Vector3.RIGHT, deg_to_rad(24.0))
			for sl_z in [-0.42, -0.21, 0.0, 0.21, 0.42]:
				Builder._add_oriented_box(st_vi, Vector3(0.0, 0.095, float(sl_z)), Vector3(1.12, 0.032, 0.12), slat_rot, ir_m, 0.5, false)
			for b_cx in [-0.64, 0.64]:
				for b_cz in [-0.64, 0.64]:
					Builder._add_box(st_vb, Vector3(float(b_cx), 0.12, float(b_cz)), Vector3(0.11, 0.04, 0.11), br_c, 0.6)
			Builder._commit_or_merge_surfaces(root, [[st_vi, iron_mat, "iron"], [st_vb, brass_mat, "brass"]], "FlameVentGrate", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

			var core := MeshInstance3D.new()
			core.name = "GlowCore"
			var cm := BoxMesh.new()
			cm.size = Vector3(1.06, 0.07, 1.06)
			core.mesh = cm
			core.position.y = 0.045
			core.material_override = _get_mat_3d("flame_idle", Color(0.30, 0.12, 0.04), 0.2, 0.6, Color(1.0, 0.35, 0.06), 0.8)
			core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(core)

			# Low jump-clearable tapered layered flame-jet ribbons (1 MI, reuses diorama_3d_fire shader!)
			var beam := MeshInstance3D.new()
			beam.name = "ActiveBeam"
			var dir2: Vector2i = ob.get("dir", Vector2i(1, 0))
			if dir2 == Vector2i.ZERO:
				dir2 = Vector2i(1, 0)
			beam.mesh = _get_flame_vent_jet_mesh(lane.size())
			beam.position = Vector3.ZERO
			beam.rotation.y = atan2(float(dir2.x), float(dir2.y))
			beam.material_override = _get_flame_vent_jet_mat()
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			beam.visible = false
			root.add_child(beam)

		"SHOCK_COIL":
			# Sculpted Tesla Arc Pylon: 45-deg beveled plinth + 3 tripod stabilizer fins + tapered iron core + 4 stacked brass insulator rings (1 multi-surface MI!)
			var st_si := SurfaceTool.new(); st_si.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_sb := SurfaceTool.new(); st_sb.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_beveled_box(st_si, Vector3(0.0, 0.11, 0.0), Vector3(0.96, 0.22, 0.96), 0.038, ir_d, 0.5)
			Builder._add_cylinder_st(st_si, Vector3(0.0, 0.76, 0.0), 0.22, 0.38, 1.24, 12, Basis.IDENTITY, ir_m, true, false)
			for fi_s in range(3):
				var f_ang: float = float(fi_s) * (TAU / 3.0)
				var f_rot := Basis(Vector3.UP, f_ang) * Basis(Vector3.RIGHT, deg_to_rad(-22.0))
				Builder._add_oriented_beveled_box(st_si, Vector3(sin(f_ang) * 0.34, 0.52, cos(f_ang) * 0.34), Vector3(0.11, 0.76, 0.22), f_rot, 0.018, ir_d, 0.5)
			for ci_r in range(4):
				var ry_c: float = 0.46 + float(ci_r) * 0.26
				var rm_c: float = 0.39 - float(ci_r) * 0.038
				Builder._add_torus_st(st_sb, Vector3(0.0, ry_c, 0.0), rm_c, 0.048, 14, 6, Basis.IDENTITY, br_c)
			Builder._commit_or_merge_surfaces(root, [[st_si, iron_mat, "iron"], [st_sb, brass_mat, "brass"]], "ShockCoilBase", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

			var orb := MeshInstance3D.new()
			orb.name = "GlowCore"
			var sm := SphereMesh.new()
			sm.radius = 0.32
			sm.height = 0.64
			orb.mesh = sm
			orb.position.y = 1.56
			orb.material_override = _get_mat_3d("shock_idle", Color(0.18, 0.55, 0.90), 0.1, 0.25, Color(0.24, 0.72, 1.0), 1.4)
			orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(orb)

			var beam := MeshInstance3D.new()
			beam.name = "ActiveBeam"
			var l_len: float = maxf(1.2, float(lane.size()) * TILE_3D - 0.3)
			var dir2: Vector2i = ob.get("dir", Vector2i(1, 0))
			var beam_m := BoxMesh.new()
			beam_m.size = Vector3(l_len if dir2.x != 0 else 0.42, 0.22, l_len if dir2.y != 0 else 0.42)
			beam.mesh = beam_m
			beam.position = Vector3(float(dir2.x) * (l_len * 0.5 - 0.5), 0.20, float(dir2.y) * (l_len * 0.5 - 0.5))
			beam.material_override = _get_mat_3d("shock_beam", Color(0.45, 0.88, 1.0), 0.0, 0.15, Color(0.35, 0.86, 1.0), 4.6, 0.86)
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			beam.visible = false
			root.add_child(beam)

		"FORGE_PISTON":
			# 45-deg beveled floor impact anvil plate + 4 brass corner shock bolts (1 multi-surface MI!)
			var st_pi := SurfaceTool.new(); st_pi.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_pb := SurfaceTool.new(); st_pb.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_beveled_box(st_pi, Vector3(0.0, 0.05, 0.0), Vector3(1.78, 0.10, 1.78), 0.025, ir_d, 0.45)
			for ax_p in [-0.78, 0.78]:
				for az_p in [-0.78, 0.78]:
					Builder._add_box(st_pb, Vector3(float(ax_p), 0.11, float(az_p)), Vector3(0.14, 0.045, 0.14), br_c, 0.6)
			Builder._commit_or_merge_surfaces(root, [[st_pi, iron_mat, "iron"], [st_pb, brass_mat, "brass"]], "PistonAnvilPlate", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

			# Warning danger square on floor
			var warn := MeshInstance3D.new()
			warn.name = "WarnPlate"
			var wm := BoxMesh.new()
			wm.size = Vector3(1.68, 0.13, 1.68)
			warn.mesh = wm
			warn.position.y = 0.07
			warn.material_override = _get_mat_3d("piston_warn", Color(1.0, 0.65, 0.10), 0.0, 0.3, Color(1.0, 0.58, 0.08), 3.0, 0.48)
			warn.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			warn.visible = false
			root.add_child(warn)

			# Sculpted Heavy Overhead Stamp Die + Corner Guide Sleeves + Brass Impact Shoe + Hydraulic Piston Shaft (1 multi-surface MI, SHADOW_CASTING_SETTING_OFF!)
			var head_root := Node3D.new()
			head_root.name = "PistonHead"
			head_root.position.y = 2.65
			var st_hi := SurfaceTool.new(); st_hi.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_hb := SurfaceTool.new(); st_hb.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_beveled_box(st_hi, Vector3(0.0, 0.48, 0.0), Vector3(1.60, 0.88, 1.60), 0.075, ir_d, 0.45, false)
			Builder._add_beveled_box(st_hb, Vector3(0.0, 0.10, 0.0), Vector3(1.68, 0.14, 1.68), 0.032, br_c, 0.55, false)
			for g_px in [-0.74, 0.74]:
				for g_pz in [-0.74, 0.74]:
					Builder._add_cylinder_st(st_hi, Vector3(float(g_px), 0.54, float(g_pz)), 0.13, 0.15, 0.96, 8, Basis.IDENTITY, ir_m, true, false)
			Builder._add_cylinder_st(st_hb, Vector3(0.0, 0.98, 0.0), 0.46, 0.52, 0.22, 12, Basis.IDENTITY, br_c, true, false)
			Builder._add_cylinder_st(st_hi, Vector3(0.0, 2.40, 0.0), 0.34, 0.34, 3.10, 12, Basis.IDENTITY, ir_m, true, false)
			Builder._commit_multi_surface(head_root, [[st_hi, iron_mat], [st_hb, brass_mat]], "PistonHeadMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			root.add_child(head_root)

		"CRUMBLING_SLAB":
			# Sculpted jagged polygonal 4-shard fractured stone floor slab bridging an open abyssal chasm (zero boxy cubes!)
			var slab_root := Node3D.new()
			slab_root.name = "SlabMesh"
			var frac_mat_use: Material = stone_mat
			if m != null and m.diorama_3d != null and m.diorama_3d._mats.has("fractured_floor"):
				var base_fm: Variant = m.diorama_3d._mats["fractured_floor"]
				if base_fm is ShaderMaterial:
					var dup_fm: ShaderMaterial = (base_fm as ShaderMaterial).duplicate() as ShaderMaterial
					frac_mat_use = dup_fm
					ob["frac_mat3d"] = dup_fm
				elif base_fm is Material:
					frac_mat_use = base_fm as Material
			# Dark recessed fracture shadow backing peeking cleanly between broken flagstone chunks
			var pit_lip := MeshInstance3D.new()
			var plm := BoxMesh.new()
			plm.size = Vector3(1.94, 0.06, 1.94)
			pit_lip.mesh = plm
			pit_lip.position = Vector3(0.0, -0.17, 0.0)
			pit_lip.material_override = _get_mat_3d("crumble_shadow_lip", Color(0.025, 0.028, 0.036), 0.0, 0.98)
			pit_lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			slab_root.add_child(pit_lip)

			# 4 interlocked jagged polygonal stone fracture slabs with chamfered edges & real Y-crack seams!
			var shard_defs: Array = [
				["ShardNW", Vector3(-0.46, -0.11, -0.46), [Vector2(-0.48, -0.48), Vector2(0.38, -0.46), Vector2(0.48, 0.02), Vector2(0.30, 0.42), Vector2(-0.10, 0.48), Vector2(-0.46, 0.30)], Vector3(0.012, 0.020, -0.016)],
				["ShardNE", Vector3(0.46, -0.115, -0.46), [Vector2(-0.38, -0.48), Vector2(0.48, -0.46), Vector2(0.46, 0.38), Vector2(0.02, 0.48), Vector2(-0.42, 0.32), Vector2(-0.34, -0.06)], Vector3(-0.015, -0.024, 0.014)],
				["ShardSW", Vector3(-0.46, -0.118, 0.46), [Vector2(-0.48, -0.40), Vector2(-0.02, -0.32), Vector2(0.42, -0.42), Vector2(0.34, 0.10), Vector2(0.40, 0.48), Vector2(-0.46, 0.46)], Vector3(-0.014, -0.018, -0.018)],
				["ShardSE", Vector3(0.46, -0.112, 0.46), [Vector2(-0.40, -0.36), Vector2(0.08, -0.32), Vector2(0.48, -0.40), Vector2(0.46, 0.48), Vector2(-0.36, 0.46), Vector2(-0.44, 0.02)], Vector3(0.016, 0.022, 0.015)],
			]
			for sdef in shard_defs:
				var sh_mi := MeshInstance3D.new()
				sh_mi.name = str(sdef[0])
				sh_mi.mesh = Builder._build_jagged_shard_mesh(sdef[2] as Array, 0.22, 0.032, Color.WHITE, 0.42)
				sh_mi.position = sdef[1] as Vector3
				sh_mi.rotation = sdef[3] as Vector3
				sh_mi.set_meta("base_pos", sdef[1] as Vector3)
				sh_mi.set_meta("base_rot", sdef[3] as Vector3)
				sh_mi.material_override = frac_mat_use
				sh_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				slab_root.add_child(sh_mi)
			root.add_child(slab_root)

		"SAW_TRACK":
			# Batched Static Track Rail + Twin Chasm I-Beam Girders + Brass End Anchors + Spark Bumpers (1 multi-surface MI!)
			var l_len: float = maxf(TILE_3D, float(lane.size()) * TILE_3D)
			var dir2: Vector2i = ob.get("dir", Vector2i(1, 0))
			var mid_off := Vector3(float(dir2.x) * (l_len * 0.5 - 1.0), 0.0, float(dir2.y) * (l_len * 0.5 - 1.0))
			var perp_s := Vector3(-float(dir2.y), 0.0, float(dir2.x))
			var st_ti := SurfaceTool.new(); st_ti.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_tb := SurfaceTool.new(); st_tb.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_ts := SurfaceTool.new(); st_ts.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_box(st_ti, mid_off + Vector3(0.0, 0.04, 0.0), Vector3(l_len - 0.2 if dir2.x != 0 else 0.28, 0.08, l_len - 0.2 if dir2.y != 0 else 0.28), ir_d, 0.5)
			var spans_chasm_s: bool = false
			if m != null:
				for ltp_s in lane:
					if m.chasms.has(ltp_s):
						spans_chasm_s = true
						break
			if spans_chasm_s:
				for g_sgn in [-0.62, 0.62]:
					var gf: float = float(g_sgn)
					Builder._add_box(st_ti, mid_off + perp_s * gf + Vector3(0.0, -0.14, 0.0), Vector3(l_len + 0.24 if dir2.x != 0 else 0.18, 0.28, l_len + 0.24 if dir2.y != 0 else 0.18), ir_d, 0.5, false)
					Builder._add_beveled_box(st_ti, mid_off + perp_s * gf + Vector3(0.0, 0.01, 0.0), Vector3(l_len + 0.28 if dir2.x != 0 else 0.28, 0.06, l_len + 0.28 if dir2.y != 0 else 0.28), 0.015, ir_m, 0.5, false)
				for end_i in [0, lane.size() - 1]:
					var ep_off := Vector3(float(dir2.x) * float(end_i) * TILE_3D, -0.02, float(dir2.y) * float(end_i) * TILE_3D)
					Builder._add_beveled_box(st_tb, ep_off, Vector3(0.32 if dir2.x != 0 else 1.56, 0.18, 0.32 if dir2.y != 0 else 1.56), 0.025, br_c, 0.6, false)
			for bump_end in [0, lane.size() - 1]:
				var bp_s: float = -0.58 if bump_end == 0 else (float(lane.size() - 1) * TILE_3D + 0.58)
				var b_pos := Vector3(float(dir2.x) * bp_s, 0.16, float(dir2.y) * bp_s)
				Builder._add_beveled_box(st_tb, b_pos, Vector3(0.24 if dir2.x != 0 else 1.24, 0.28, 0.24 if dir2.y != 0 else 1.24), 0.028, br_c, 0.6)
				var bc_pos := b_pos + Vector3(float(dir2.x) * (0.12 if bump_end == 0 else -0.12), 0.04, float(dir2.y) * (0.12 if bump_end == 0 else -0.12))
				Builder._add_box(st_ts, bc_pos, Vector3(0.10 if dir2.x != 0 else 0.92, 0.12, 0.10 if dir2.y != 0 else 0.92), Color.WHITE, 0.5, false)
			var spark_mat: Material = _get_mat_3d("saw_spark_pad", Color(1.0, 0.62, 0.16), 0.2, 0.25, Color(1.0, 0.54, 0.12), 1.8)
			Builder._commit_or_merge_surfaces(root, [[st_ti, iron_mat, "iron"], [st_tb, brass_mat, "brass"], [st_ts, spark_mat, ""]], "SawTrackFrame", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

			# Spinning circular saw disc underneath (Y = 0.18m, glowing steel blade!)
			var disc := MeshInstance3D.new()
			disc.name = "SawDisc"
			var dm := CylinderMesh.new()
			dm.top_radius = 0.78
			dm.bottom_radius = 0.78
			dm.height = 0.09
			dm.radial_segments = 16
			disc.mesh = dm
			disc.position.y = 0.18
			disc.material_override = _get_mat_3d("saw_steel", Color(0.76, 0.78, 0.84), 0.92, 0.24, Color(0.95, 0.24, 0.14), 1.2)
			disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(disc)

			# Batched Rideable SawCarriage top housing at Y = SAW_DECK_Z (unified iron_mat + brass_mat = 2 surfaces, -2 surfs per saw!)
			var carriage := Node3D.new()
			carriage.name = "SawCarriage"
			carriage.position.y = SAW_DECK_Z
			var st_ci := SurfaceTool.new(); st_ci.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_cb := SurfaceTool.new(); st_cb.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_beveled_box(st_ci, Vector3(0.0, -0.08, 0.0), Vector3(1.36, 0.16, 1.36), 0.025, ir_d, 0.5, false)
			Builder._add_beveled_box(st_cb, Vector3(0.0, -0.025, 0.0), Vector3(1.44, 0.05, 1.44), 0.014, br_c, 0.6, false)
			Builder._add_box(st_ci, Vector3(0.0, -0.008, 0.0), Vector3(1.18, 0.03, 1.18), ir_m, 0.5)
			var dir_yaw_s: float = atan2(float(dir2.x), float(dir2.y))
			for chev_z in [-0.26, 0.26]:
				for ch_s in [-1.0, 1.0]:
					var chf: float = float(ch_s)
					var cb_local := Basis(Vector3.UP, dir_yaw_s) * Vector3(chf * 0.19, 0.012, float(chev_z))
					Builder._add_oriented_box(st_cb, cb_local, Vector3(0.46, 0.024, 0.085), Basis(Vector3.UP, dir_yaw_s + chf * 0.48), br_c, 0.6)
			for f_sgn in [-0.71, 0.71]:
				Builder._add_box(st_cb, perp_s * float(f_sgn) + Vector3(0.0, -0.15, 0.0), Vector3(1.26 if dir2.x != 0 else 0.08, 0.14, 1.26 if dir2.y != 0 else 0.08), br_c, 0.6, false)
			Builder._commit_multi_surface(carriage, [[st_ci, iron_mat], [st_cb, brass_mat]], "SawCarriageMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			root.add_child(carriage)

		"RAIL_SHUTTLE":
			# Batched Twin Narrow-Gauge I-Beam Rails + Haulage Cable + Twin Brass Sheaves (merged into ObstaclesStatic3D!)
			var l_len_r: float = maxf(TILE_3D, float(lane.size()) * TILE_3D)
			var dir_r: Vector2i = ob.get("dir", Vector2i(1, 0))
			var mid_r := Vector3(float(dir_r.x) * (l_len_r * 0.5 - 1.0), 0.0, float(dir_r.y) * (l_len_r * 0.5 - 1.0))
			var perp_r := Vector3(-float(dir_r.y), 0.0, float(dir_r.x))
			var st_ri := SurfaceTool.new(); st_ri.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_rb := SurfaceTool.new(); st_rb.begin(Mesh.PRIMITIVE_TRIANGLES)
			for r_sgn in [-0.62, 0.62]:
				var rsf: float = float(r_sgn)
				Builder._add_box(st_ri, mid_r + perp_r * rsf + Vector3(0.0, -0.10, 0.0), Vector3(l_len_r + 0.20 if dir_r.x != 0 else 0.16, 0.22, l_len_r + 0.20 if dir_r.y != 0 else 0.16), ir_d, 0.5, false)
				Builder._add_beveled_box(st_ri, mid_r + perp_r * rsf + Vector3(0.0, 0.02, 0.0), Vector3(l_len_r + 0.22 if dir_r.x != 0 else 0.24, 0.05, l_len_r + 0.22 if dir_r.y != 0 else 0.24), 0.014, ir_m, 0.5, false)
			Builder._add_box(st_ri, mid_r + perp_r * 0.84 + Vector3(0.0, 0.10, 0.0), Vector3(l_len_r if dir_r.x != 0 else 0.045, 0.045, l_len_r if dir_r.y != 0 else 0.045), ir_m, 0.5, false)
			for end_r in [0, lane.size() - 1]:
				var ep_r := Vector3(float(dir_r.x) * float(end_r) * TILE_3D, 0.10, float(dir_r.y) * float(end_r) * TILE_3D)
				Builder._add_cylinder_st(st_rb, ep_r + perp_r * 0.84, 0.16, 0.16, 0.10, 10, Basis.IDENTITY, br_c, true, true)
			Builder._commit_or_merge_surfaces(root, [[st_ri, iron_mat, "iron"], [st_rb, brass_mat, "brass"]], "ShuttleTrackMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

			# Batched Heavy Sculpted Forged-Iron ShuttleCart Flatbed Deck at Y = SHUTTLE_DECK_Z (recessed perimeter channels, 6 slatted deck grate bars, beveled ram bumpers + coupling loops, 4 iron corner lantern cages with weathered tarnished-brass hoods & flanged wheels in ONE 2-surface MI — -1 draw call! + StatusBar)
			var cart := Node3D.new()
			cart.name = "ShuttleCart"
			cart.position.y = SHUTTLE_DECK_Z
			var st_ki := SurfaceTool.new(); st_ki.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_kb := SurfaceTool.new(); st_kb.begin(Mesh.PRIMITIVE_TRIANGLES)
			var run_x: bool = (dir_r.x != 0)
			# Dark recessed iron under-pan + heavy 4-sided beveled perimeter C-channel frame
			Builder._add_box(st_ki, Vector3(0.0, -0.095, 0.0), Vector3(1.52, 0.07, 1.52), ir_d * 0.72, 0.5, false)
			for pf_s in [-0.79, 0.79]:
				var psf: float = float(pf_s)
				Builder._add_beveled_box(st_ki, Vector3(0.0, -0.055, psf), Vector3(1.76, 0.145, 0.16), 0.022, ir_d, 0.45, false)
				Builder._add_beveled_box(st_ki, Vector3(psf, -0.055, 0.0), Vector3(0.16, 0.145, 1.46), 0.022, ir_d, 0.45, false)
			# 6 transverse slatted steel deck grate bars spanning across the recessed bay + twin under-stringers
			for gi_s in range(6):
				var go_s: float = lerpf(-0.56, 0.56, float(gi_s) / 5.0)
				var g_pos := Vector3(go_s, -0.008, 0.0) if run_x else Vector3(0.0, -0.008, go_s)
				var g_sz := Vector3(0.115, 0.034, 1.44) if run_x else Vector3(1.44, 0.034, 0.115)
				Builder._add_beveled_box(st_ki, g_pos, g_sz, 0.010, ir_m, 0.55, false)
			for str_s in [-0.36, 0.36]:
				var s_pos := Vector3(0.0, -0.038, float(str_s)) if run_x else Vector3(float(str_s), -0.038, 0.0)
				var s_sz := Vector3(1.44, 0.040, 0.075) if run_x else Vector3(0.075, 0.040, 1.44)
				Builder._add_box(st_ki, s_pos, s_sz, ir_d * 0.90, 0.5, false)
			# Beveled front & rear forged-iron ram bumpers with buffer pads & central coupling rings
			var coup_rot := Basis(Vector3.UP, 0.0) if run_x else Basis(Vector3.UP, PI * 0.5)
			for end_s in [-0.91, 0.91]:
				var esf: float = float(end_s)
				var b_pos := Vector3(esf, -0.055, 0.0) if run_x else Vector3(0.0, -0.055, esf)
				var b_sz := Vector3(0.11, 0.125, 1.38) if run_x else Vector3(1.38, 0.125, 0.11)
				Builder._add_beveled_box(st_ki, b_pos, b_sz, 0.022, ir_m, 0.5, false)
				for pad_o in [-0.46, 0.46]:
					var p_pos := Vector3(esf + signf(esf) * 0.06, -0.055, float(pad_o)) if run_x else Vector3(float(pad_o), -0.055, esf + signf(esf) * 0.06)
					var p_sz := Vector3(0.065, 0.105, 0.18) if run_x else Vector3(0.18, 0.105, 0.065)
					Builder._add_beveled_box(st_ki, p_pos, p_sz, 0.014, ir_d, 0.5, false)
				var c_pos := Vector3(esf + signf(esf) * 0.08, -0.06, 0.0) if run_x else Vector3(0.0, -0.06, esf + signf(esf) * 0.08)
				Builder._add_torus_st(st_ki, c_pos, 0.085, 0.022, 10, 6, coup_rot, ir_m)
				Builder._add_box(st_kb, b_pos + Vector3(0.0, 0.068, 0.0), Vector3(0.08, 0.028, 0.14) if run_x else Vector3(0.14, 0.028, 0.08), br_c, 0.6)
			# 4 Forged-iron corner stanchion lantern cages capped with weathered tarnished-brass hooded lanterns (zero neon cubes!)
			for bx_c in [-0.78, 0.78]:
				for bz_c in [-0.78, 0.78]:
					var c_base := Vector3(float(bx_c), 0.0, float(bz_c))
					Builder._add_beveled_box(st_ki, c_base + Vector3(0.0, 0.032, 0.0), Vector3(0.18, 0.064, 0.18), 0.016, ir_d, 0.5, false)
					for cr_x in [-0.058, 0.058]:
						for cr_z in [-0.058, 0.058]:
							Builder._add_box(st_ki, c_base + Vector3(float(cr_x), 0.115, float(cr_z)), Vector3(0.024, 0.125, 0.024), ir_m, 0.5, false)
					Builder._add_beveled_box(st_kb, c_base + Vector3(0.0, 0.115, 0.0), Vector3(0.095, 0.105, 0.095), 0.016, br_c, 0.6, false)
					Builder._add_beveled_box(st_kb, c_base + Vector3(0.0, 0.185, 0.0), Vector3(0.155, 0.042, 0.155), 0.014, br_c * 0.92, 0.6, false)
					Builder._add_box(st_ki, c_base + Vector3(0.0, 0.214, 0.0), Vector3(0.055, 0.024, 0.055), ir_d, 0.5, false)
			# 4 Flanged iron rail wheels + axle shafts (batched directly into st_ki — 0 extra tread surface!)
			var w_rot_r := Basis(Vector3.RIGHT, PI * 0.5) if run_x else Basis(Vector3.BACK, PI * 0.5)
			for wx_c in [-0.56, 0.56]:
				for wz_c in [-0.62, 0.62]:
					var wpos_r := Vector3(float(wx_c), -0.10, float(wz_c)) if run_x else Vector3(float(wz_c), -0.10, float(wx_c))
					Builder._add_cylinder_st(st_ki, wpos_r, 0.145, 0.145, 0.08, 10, w_rot_r, ir_m, true, true)
					Builder._add_cylinder_st(st_kb, wpos_r, 0.048, 0.048, 0.105, 8, w_rot_r, br_c, true, true)
			Builder._commit_multi_surface(cart, [[st_ki, iron_mat], [st_kb, brass_mat]], "ShuttleCartMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			var sbar := MeshInstance3D.new()
			sbar.name = "StatusBar"
			var sb_m := BoxMesh.new()
			sb_m.size = Vector3(1.06 if run_x else 0.13, 0.055, 0.13 if run_x else 1.06)
			sbar.mesh = sb_m
			sbar.position = perp_r * 0.86 + Vector3(0.0, -0.025, 0.0)
			sbar.material_override = _get_mat_3d("plat_status_dock", Color(0.95, 0.58, 0.18), 0.18, 0.30, Color(0.95, 0.54, 0.14), 1.15)
			sbar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cart.add_child(sbar)
			root.add_child(cart)

		"FORGE_HOIST":
			# Batched Static 4-Post Shaft + Overhead Pulley Beam + Twin Brass Sheaves + Cables (1 multi-surface MI!)
			var elo_v: int = int(ob.get("elev_lo", 0))
			var ehi_v: int = int(ob.get("elev_hi", 2))
			var travel_h: float = maxf(1.15, Builder.elev_to_y(ehi_v) - Builder.elev_to_y(elo_v))
			var shaft_h: float = travel_h + 2.35
			var ew_walled: bool = (m != null and (m.walls.has(op + Vector2i(-1, 0)) or m.walls.has(op + Vector2i(1, 0))))
			var st_fi := SurfaceTool.new(); st_fi.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_fb := SurfaceTool.new(); st_fb.begin(Mesh.PRIMITIVE_TRIANGLES)
			for sx_h in [-0.88, 0.88]:
				for sz_h in [-0.88, 0.88]:
					Builder._add_box(st_fi, Vector3(float(sx_h), shaft_h * 0.5, float(sz_h)), Vector3(0.14, shaft_h, 0.14), ir_d, 0.5)
			Builder._add_beveled_box(st_fi, Vector3(0.0, shaft_h, 0.0), Vector3(1.94, 0.24, 0.42) if ew_walled else Vector3(0.42, 0.24, 1.94), 0.032, ir_d, 0.45, false)
			var sh_rot_h := Basis(Vector3.RIGHT, PI * 0.5) if ew_walled else Basis(Vector3.BACK, PI * 0.5)
			for sh_off in [-0.52, 0.52]:
				var shf: float = float(sh_off)
				var sp_h := Vector3(shf, shaft_h + 0.08, 0.0) if ew_walled else Vector3(0.0, shaft_h + 0.08, shf)
				Builder._add_cylinder_st(st_fb, sp_h, 0.22, 0.22, 0.12, 12, sh_rot_h, br_c, true, true)
				var cp_h := Vector3(shf, shaft_h * 0.5, 0.0) if ew_walled else Vector3(0.0, shaft_h * 0.5, shf)
				Builder._add_cylinder_st(st_fi, cp_h, 0.026, 0.026, shaft_h, 6, Basis.IDENTITY, ir_m, false, false)
			Builder._commit_or_merge_surfaces(root, [[st_fi, iron_mat, "iron"], [st_fb, brass_mat, "brass"]], "HoistShaftFrame", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

			# Opposite-phase Heavy Iron Counterweight Block (1 multi-surface MI!)
			var cw_node := Node3D.new()
			cw_node.name = "Counterweight"
			cw_node.position = Vector3(-0.88, travel_h, 0.0) if ew_walled else Vector3(0.0, travel_h, -0.88)
			var st_cwt := SurfaceTool.new(); st_cwt.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_cwb := SurfaceTool.new(); st_cwb.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_beveled_box(st_cwt, Vector3(0.0, 0.44, 0.0), Vector3(0.24, 0.88, 0.76) if ew_walled else Vector3(0.76, 0.88, 0.24), 0.028, ir_m, 0.5, false)
			Builder._add_box(st_cwb, Vector3(0.0, 0.44, 0.0), Vector3(0.28, 0.12, 0.80) if ew_walled else Vector3(0.80, 0.12, 0.28), br_c, 0.6, false)
			Builder._commit_multi_surface(cw_node, [[st_cwt, iron_mat], [st_cwb, brass_mat]], "CounterweightMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			root.add_child(cw_node)

			# Batched Grated Iron HoistDeck + Brass Rim + Guard Rails (unified 2-surface MI + StatusBar!)
			var h_deck := Node3D.new()
			h_deck.name = "HoistDeck"
			h_deck.position.y = HOIST_DECK_Z
			var st_di := SurfaceTool.new(); st_di.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_db := SurfaceTool.new(); st_db.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_beveled_box(st_di, Vector3(0.0, -0.07, 0.0), Vector3(1.74, 0.14, 1.74), 0.025, ir_d, 0.45, false)
			Builder._add_beveled_box(st_db, Vector3(0.0, -0.02, 0.0), Vector3(1.80, 0.045, 1.80), 0.014, br_c, 0.6, false)
			Builder._add_box(st_di, Vector3(0.0, -0.005, 0.0), Vector3(1.48, 0.025, 1.48), ir_m, 0.5)
			for rail_s in [-0.82, 0.82]:
				var rsf_h: float = float(rail_s)
				var rsz_h := Vector3(0.08, 0.56, 1.56) if ew_walled else Vector3(1.56, 0.56, 0.08)
				var rpos_h := Vector3(rsf_h, 0.28, 0.0) if ew_walled else Vector3(0.0, 0.28, rsf_h)
				Builder._add_beveled_box(st_di, rpos_h, rsz_h, 0.016, ir_d, 0.5, false)
			Builder._commit_multi_surface(h_deck, [[st_di, iron_mat], [st_db, brass_mat]], "HoistDeckMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			var hbar := MeshInstance3D.new()
			hbar.name = "StatusBar"
			var hbm := BoxMesh.new()
			hbm.size = Vector3(0.14, 0.10, 1.12) if ew_walled else Vector3(1.12, 0.10, 0.14)
			hbar.mesh = hbm
			hbar.position = Vector3(0.84, 0.58, 0.0) if ew_walled else Vector3(0.0, 0.58, 0.84)
			hbar.material_override = _get_mat_3d("plat_status_dock", Color(0.95, 0.58, 0.18), 0.18, 0.30, Color(0.95, 0.54, 0.14), 1.15)
			hbar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			h_deck.add_child(hbar)
			root.add_child(h_deck)

		"DRAWBRIDGE":
			var st_dbi := SurfaceTool.new(); st_dbi.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_dbb := SurfaceTool.new(); st_dbb.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_beveled_box(st_dbb, Vector3(0.0, -0.06, 0.0), Vector3(1.94, 0.18, 1.94), 0.032, br_c, 0.5, false)
			Builder._add_box(st_dbi, Vector3(0.0, 0.032, 0.0), Vector3(1.56, 0.024, 1.56), ir_m, 0.5)
			Builder._commit_multi_surface(root, [[st_dbb, brass_mat], [st_dbi, iron_mat]], "BridgeDeck", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

		"WINCH_GATE":
			# Batched 5 Iron Portcullis Bars + Beveled Brass Crossbeam (6 -> 1 MI, SHADOW_CASTING_SETTING_OFF!)
			var gate_root := Node3D.new()
			gate_root.name = "GateBars"
			var st_gi := SurfaceTool.new(); st_gi.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_gb := SurfaceTool.new(); st_gb.begin(Mesh.PRIMITIVE_TRIANGLES)
			for bi in range(-2, 3):
				Builder._add_cylinder_st(st_gi, Vector3(float(bi) * 0.38, 1.22, 0.0), 0.07, 0.07, 2.45, 10, Basis.IDENTITY, ir_d, true, true)
			Builder._add_beveled_box(st_gb, Vector3(0.0, 1.85, 0.0), Vector3(1.88, 0.16, 0.18), 0.025, br_c, 0.6, false)
			Builder._commit_multi_surface(gate_root, [[st_gi, iron_mat], [st_gb, brass_mat]], "GateBarsMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			root.add_child(gate_root)

		"SEAL_LOCK":
			# Forged iron beveled pressure pedestal + batched rotating brass valve wheel + status core (5 -> 3 MIs!)
			var st_sli := SurfaceTool.new(); st_sli.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_slb := SurfaceTool.new(); st_slb.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_beveled_box(st_sli, Vector3(0.0, 0.08, 0.0), Vector3(0.98, 0.16, 0.98), 0.03, ir_d, 0.5)
			Builder._add_cylinder_st(st_sli, Vector3(0.0, 0.48, 0.0), 0.34, 0.46, 0.78, 14, Basis.IDENTITY, ir_m, true, false)
			Builder._add_torus_st(st_slb, Vector3(0.0, 0.84, 0.0), 0.36, 0.045, 14, 6, Basis.IDENTITY, br_c)
			Builder._commit_or_merge_surfaces(root, [[st_sli, iron_mat, "iron"], [st_slb, brass_mat, "brass"]], "SealPedestal", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

			var wheel_piv := Node3D.new()
			wheel_piv.name = "ValveWheel"
			wheel_piv.position.y = 0.96
			var st_wlb := SurfaceTool.new(); st_wlb.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_wli := SurfaceTool.new(); st_wli.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_torus_st(st_wlb, Vector3.ZERO, 0.46, 0.075, 16, 8, Basis.IDENTITY, br_c)
			Builder._add_box(st_wli, Vector3.ZERO, Vector3(0.92, 0.08, 0.10), ir_m, 0.5, false)
			Builder._add_box(st_wli, Vector3.ZERO, Vector3(0.10, 0.08, 0.92), ir_m, 0.5, false)
			Builder._commit_multi_surface(wheel_piv, [[st_wlb, brass_mat], [st_wli, iron_mat]], "ValveWheelMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			root.add_child(wheel_piv)

			var core_l := MeshInstance3D.new()
			core_l.name = "SealCore"
			var scm := SphereMesh.new()
			scm.radius = 0.22
			scm.height = 0.44
			core_l.mesh = scm
			core_l.position.y = 1.06
			core_l.material_override = _get_mat_3d("seal_locked", Color(0.95, 0.22, 0.28), 0.15, 0.25, Color(0.96, 0.20, 0.26), 2.8)
			core_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(core_l)

		"BELLOWS_DAMPER":
			# Batched Blast Furnace Over-Stoke Throttle (16 -> 6 MIs: 1 static body + 2 handle/wheel + 3 live glow nodes!)
			var dir_bd: Vector2i = ob.get("dir", Vector2i(1, 0))
			var yaw_bd: float = atan2(float(dir_bd.x), float(dir_bd.y))
			var crimson_mat := _get_mat_3d("throttle_crimson", Color(0.78, 0.14, 0.12), 0.35, 0.32, Color(0.65, 0.12, 0.08), 0.65)
			var idle_g_mat := _get_mat_3d("damper_idle", Color(0.96, 0.68, 0.22), 0.15, 0.25, Color(0.95, 0.62, 0.16), 2.0)
			var perp_bd := Vector3(-float(dir_bd.y), 0.0, float(dir_bd.x))

			# Static beveled manifold pedestal + brass collar + horizontal tuyere duct + twin pressure-pipe shells & caps (merged into ObstaclesStatic3D!)
			var st_bdi := SurfaceTool.new(); st_bdi.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_bdb := SurfaceTool.new(); st_bdb.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_beveled_box(st_bdi, Vector3(0.0, 0.48, 0.0), Vector3(0.92, 0.96, 0.92), 0.04, ir_d, 0.45)
			Builder._add_beveled_box(st_bdb, Vector3(0.0, 0.96, 0.0), Vector3(1.04, 0.12, 1.04), 0.025, br_c, 0.6)
			var duct_rot := Basis(Vector3.UP, yaw_bd) * Basis(Vector3.RIGHT, PI * 0.5)
			Builder._add_cylinder_st(st_bdi, Vector3(float(dir_bd.x) * 0.66, 0.50, float(dir_bd.y) * 0.66), 0.20, 0.24, 1.08, 12, duct_rot, ir_m, true, true)
			var pipe_idx: int = 0
			for ps_bd in [-0.46, 0.46]:
				var p_off: Vector3 = perp_bd * float(ps_bd)
				Builder._add_cylinder_st(st_bdi, p_off + Vector3(0.0, 0.74, 0.0), 0.11, 0.13, 1.48, 10, Basis.IDENTITY, ir_m, true, false)
				Builder._add_cylinder_st(st_bdb, p_off + Vector3(0.0, 1.52, 0.0), 0.14, 0.14, 0.10, 10, Basis.IDENTITY, br_c, true, true)
				var p_glow := MeshInstance3D.new()
				p_glow.name = "PressurePipeGlow_%d" % pipe_idx
				var pgl_m := CylinderMesh.new()
				pgl_m.top_radius = 0.125
				pgl_m.bottom_radius = 0.125
				pgl_m.height = 0.86
				pgl_m.radial_segments = 10
				p_glow.mesh = pgl_m
				p_glow.position = p_off + Vector3(0.0, 1.06, 0.0)
				p_glow.material_override = idle_g_mat
				p_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(p_glow)
				pipe_idx += 1
			Builder._commit_or_merge_surfaces(root, [[st_bdi, iron_mat, "iron"], [st_bdb, brass_mat, "brass"]], "DamperStaticBody", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

			# Giant Brass-and-Crimson Blast Furnace Throttle Wheel + Over-Stoke Lever (DamperHandle -> stem + 1-MI ThrottleWheel!)
			var handle_piv := Node3D.new()
			handle_piv.name = "DamperHandle"
			handle_piv.position = Vector3(0.0, 1.24, 0.0)
			handle_piv.rotation.y = yaw_bd
			var st_stm := SurfaceTool.new(); st_stm.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_cylinder_st(st_stm, Vector3(0.0, -0.10, 0.0), 0.075, 0.09, 0.42, 10, Basis.IDENTITY, ir_m, true, false)
			Builder._commit_bucket(handle_piv, st_stm, iron_tread_mat, "DamperStem", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)

			var tw_node := Node3D.new()
			tw_node.name = "ThrottleWheel"
			tw_node.position.y = 0.14
			var st_twc := SurfaceTool.new(); st_twc.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_twb := SurfaceTool.new(); st_twb.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_torus_st(st_twc, Vector3.ZERO, 0.47, 0.09, 18, 8, Basis.IDENTITY, Color.WHITE)
			Builder._add_torus_st(st_twb, Vector3(0.0, 0.04, 0.0), 0.28, 0.04, 14, 6, Basis.IDENTITY, br_c)
			for sp_bd in range(3):
				Builder._add_oriented_box(st_twb, Vector3.ZERO, Vector3(1.06, 0.075, 0.095), Basis(Vector3.UP, float(sp_bd) * (PI / 3.0)), br_c, 0.6, false)
			Builder._commit_multi_surface(tw_node, [[st_twc, crimson_mat], [st_twb, brass_bright_mat]], "ThrottleWheelMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			handle_piv.add_child(tw_node)
			root.add_child(handle_piv)

			var gauge_bd := MeshInstance3D.new()
			gauge_bd.name = "DamperGlow"
			var gbd_m := SphereMesh.new()
			gbd_m.radius = 0.20
			gbd_m.height = 0.40
			gauge_bd.mesh = gbd_m
			gauge_bd.position = Vector3(0.0, 1.48, 0.0)
			gauge_bd.material_override = idle_g_mat
			gauge_bd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(gauge_bd)

		"SLAG_SLUICE":
			# Batched Valve Housing + Recessed Launder Trough (1 MI) + Batched SluiceWheel (1 MI) + SluiceGlowPivot (1 MI) = 3 MIs!
			var dir_ss: Vector2i = ob.get("dir", Vector2i(0, 1))
			var l_len_ss: float = maxf(TILE_3D, float(lane.size()) * TILE_3D)
			var mid_ss := Vector3(float(dir_ss.x) * (l_len_ss * 0.5 - 1.0), 0.0, float(dir_ss.y) * (l_len_ss * 0.5 - 1.0))
			var perp_ss := Vector3(-float(dir_ss.y), 0.0, float(dir_ss.x))
			var st_ssi := SurfaceTool.new(); st_ssi.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_beveled_box(st_ssi, perp_ss * 0.54 + Vector3(0.0, 0.45, 0.0), Vector3(0.68, 0.90, 0.68), 0.035, ir_d, 0.5)
			Builder._add_beveled_box(st_ssi, mid_ss + Vector3(0.0, 0.022, 0.0), Vector3(l_len_ss - 0.12 if dir_ss.x != 0 else 0.58, 0.045, l_len_ss - 0.12 if dir_ss.y != 0 else 0.58), 0.012, ir_d, 0.5)
			Builder._commit_or_merge_surfaces(root, [[st_ssi, iron_mat, "iron"]], "SluiceStaticBody", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

			var swheel_piv := Node3D.new()
			swheel_piv.name = "SluiceWheel"
			swheel_piv.position = perp_ss * 0.54 + Vector3(0.0, 0.98, 0.0)
			var st_swb := SurfaceTool.new(); st_swb.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_swt := SurfaceTool.new(); st_swt.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_torus_st(st_swb, Vector3.ZERO, 0.32, 0.06, 14, 8, Basis.IDENTITY, br_c)
			Builder._add_box(st_swt, Vector3.ZERO, Vector3(0.66, 0.07, 0.08), ir_m, 0.5, false)
			Builder._add_box(st_swt, Vector3.ZERO, Vector3(0.08, 0.07, 0.66), ir_m, 0.5, false)
			Builder._commit_multi_surface(swheel_piv, [[st_swb, brass_bright_mat], [st_swt, iron_tread_mat]], "SluiceWheelMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			root.add_child(swheel_piv)

			var glow_piv := Node3D.new()
			glow_piv.name = "SluiceGlowPivot"
			glow_piv.position = Vector3(-float(dir_ss.x) * 0.88, 0.052, -float(dir_ss.y) * 0.88)
			var glow_strip := MeshInstance3D.new()
			glow_strip.name = "SluiceGlowStrip"
			var gss_m := BoxMesh.new()
			gss_m.size = Vector3(l_len_ss - 0.16 if dir_ss.x != 0 else 0.38, 0.032, l_len_ss - 0.16 if dir_ss.y != 0 else 0.38)
			glow_strip.mesh = gss_m
			glow_strip.position = Vector3(float(dir_ss.x) * (l_len_ss * 0.5 - 0.08), 0.0, float(dir_ss.y) * (l_len_ss * 0.5 - 0.08))
			glow_strip.material_override = _get_mat_3d("sluice_molten_idle", Color(0.16, 0.10, 0.08), 0.15, 0.62, Color(0.78, 0.24, 0.04), 0.72)
			glow_strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			glow_piv.add_child(glow_strip)
			glow_piv.visible = true
			root.add_child(glow_piv)

		"SLAG_SEALED_GATE":
			# Batched Armored Vault Bulkhead + Sculpted Faceted Cooled-Slag Crust Polyhedra (15 -> 3 MIs!)
			var is_ew_sg: bool = (m != null and (m.walls.has(op + Vector2i(-1, 0)) or m.walls.has(op + Vector2i(1, 0))))
			var gate_align := Node3D.new()
			gate_align.name = "SlagGateAlign"
			if not is_ew_sg:
				gate_align.rotation.y = PI * 0.5
			root.add_child(gate_align)

			# Standing heavy 45-deg beveled riveted vault frame jambs + bolted overhead header (unified iron_mat -> merged into ObstaclesStatic3D!)
			var st_gfi := SurfaceTool.new(); st_gfi.begin(Mesh.PRIMITIVE_TRIANGLES)
			for jx_s in [-0.90, 0.90]:
				Builder._add_beveled_box(st_gfi, Vector3(float(jx_s), 1.37, 0.0), Vector3(0.26, 2.74, 0.54), 0.032, ir_d, 0.45)
			Builder._add_beveled_box(st_gfi, Vector3(0.0, 2.84, 0.0), Vector3(2.14, 0.38, 0.60), 0.045, ir_m, 0.45, false)
			Builder._commit_or_merge_surfaces(gate_align, [[st_gfi, iron_mat, "iron"]], "SlagGateFrame", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform * gate_align.transform)

			# Heavy armored steel vault bulkhead door slabs + brass ribs (1 multi-surface MI!)
			var bulk_door := Node3D.new()
			bulk_door.name = "BulkheadDoor"
			var st_bdi2 := SurfaceTool.new(); st_bdi2.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_bdb2 := SurfaceTool.new(); st_bdb2.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_box(st_bdi2, Vector3(0.0, 1.31, 0.0), Vector3(1.58, 2.62, 0.34), ir_d, 0.45)
			for bar_y in [0.58, 1.32, 2.06]:
				Builder._add_beveled_box(st_bdb2, Vector3(0.0, float(bar_y), 0.0), Vector3(1.56, 0.14, 0.42), 0.022, br_c, 0.6, false)
			Builder._commit_multi_surface(bulk_door, [[st_bdi2, iron_mat], [st_bdb2, brass_mat]], "BulkheadDoorMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			gate_align.add_child(bulk_door)

			# Sculpted faceted chiseled volcanic slag lobes + glowing thermal seam fissure veins (1 multi-surface MI!)
			var slag_crust := Node3D.new()
			slag_crust.name = "SlagCrust"
			var slag_dark_mat := _get_mat_3d("slag_crust_dark", Color(0.14, 0.10, 0.10), 0.35, 0.72, Color(0.45, 0.12, 0.04), 0.65)
			var slag_crack_mat := _get_mat_3d("slag_crust_crack", Color(1.0, 0.44, 0.08), 0.05, 0.25, Color(1.0, 0.42, 0.06), 3.0)
			var st_sld := SurfaceTool.new(); st_sld.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_slc := SurfaceTool.new(); st_slc.begin(Mesh.PRIMITIVE_TRIANGLES)
			var lobe_specs: Array = [
				[Vector3(-0.36, 0.72, 0.22), Vector3(0.42, 0.36, 0.22), Vector3(0.15, 0.22, -0.35), 41],
				[Vector3(0.28, 1.18, 0.24), Vector3(0.46, 0.38, 0.24), Vector3(-0.12, -0.18, 0.42), 42],
				[Vector3(-0.18, 1.66, 0.20), Vector3(0.50, 0.32, 0.20), Vector3(0.18, 0.10, -0.25), 43],
				[Vector3(0.42, 0.48, -0.22), Vector3(0.40, 0.34, 0.22), Vector3(-0.16, 0.24, 0.30), 44],
				[Vector3(-0.26, 1.24, -0.24), Vector3(0.48, 0.40, 0.23), Vector3(0.14, -0.20, -0.38), 45],
				[Vector3(0.10, 2.08, 0.18), Vector3(0.44, 0.28, 0.19), Vector3(-0.10, 0.14, 0.22), 46],
			]
			for lb in lobe_specs:
				Builder._add_chiseled_rock_st(st_sld, lb[0] as Vector3, lb[1] as Vector3, Basis.from_euler(lb[2] as Vector3), int(lb[3]), Color.WHITE)
			for f_z in [-0.26, 0.26]:
				var fzf: float = float(f_z)
				Builder._add_oriented_box(st_slc, Vector3(0.0, 1.18, fzf), Vector3(0.14, 1.72, 0.08), Basis(Vector3.BACK, 0.16 if fzf > 0.0 else -0.14), Color.WHITE, 0.5, false)
			Builder._commit_multi_surface(slag_crust, [[st_sld, slag_dark_mat], [st_slc, slag_crack_mat]], "SlagCrustMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			gate_align.add_child(slag_crust)

		"SABOTEUR_PULLEY":
			# Batched Lower & Upper Escape Winch Stanchions (1 MI) + Batched PulleyDrum (1 MI) + ZiplineCable (1 MI) = 3 MIs!
			var dst_p: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
			if dst_p == Vector2i(-1, -1):
				var dfb: Vector2i = ob.get("dir", Vector2i(1, 0))
				if dfb == Vector2i.ZERO:
					dfb = Vector2i(1, 0)
				dst_p = op + dfb * 3
			var dst_rel: Vector3 = _grid_to_3d(dst_p, 1.35) - root.position
			var dst_floor_rel: Vector3 = _grid_to_3d(dst_p, 0.0) - root.position

			var st_spi := SurfaceTool.new(); st_spi.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_spb := SurfaceTool.new(); st_spb.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_beveled_box(st_spi, Vector3(0.0, 0.07, 0.0), Vector3(0.74, 0.14, 0.74), 0.025, ir_d, 0.5)
			Builder._add_cylinder_st(st_spi, Vector3(0.0, 0.78, 0.0), 0.10, 0.14, 1.56, 10, Basis.IDENTITY, ir_m, true, false)
			Builder._add_cylinder_st(st_spb, dst_floor_rel + Vector3(0.0, 0.71, 0.0), 0.09, 0.13, 1.42, 10, Basis.IDENTITY, br_c, true, false)
			var p_start := Vector3(0.0, 1.46, 0.0)
			var dv_zip: Vector3 = dst_rel - p_start
			var zip_len: float = dv_zip.length()
			if zip_len > 0.15:
				var dir_u: Vector3 = dv_zip / zip_len
				var ref_up: Vector3 = Vector3.UP if absf(dir_u.y) < 0.96 else Vector3.RIGHT
				var bx_z: Vector3 = ref_up.cross(dir_u).normalized()
				var bz_z: Vector3 = bx_z.cross(dir_u).normalized()
				Builder._add_cylinder_st(st_spi, (p_start + dst_rel) * 0.5, 0.036, 0.036, zip_len, 8, Basis(bx_z, dir_u, bz_z), ir_m, false, false)
			Builder._commit_or_merge_surfaces(root, [[st_spi, iron_mat, "iron"], [st_spb, brass_mat, "brass"]], "PulleyPostsMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, root.transform)

			var drum_piv := Node3D.new()
			drum_piv.name = "PulleyDrum"
			drum_piv.position = Vector3(0.0, 1.46, 0.0)
			var st_drb := SurfaceTool.new(); st_drb.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_drc := SurfaceTool.new(); st_drc.begin(Mesh.PRIMITIVE_TRIANGLES)
			Builder._add_torus_st(st_drb, Vector3.ZERO, 0.24, 0.06, 22, 10, Basis(Vector3.RIGHT, PI * 0.5), br_c)
			Builder._add_cylinder_st(st_drc, Vector3(0.0, -0.26, 0.0), 0.11, 0.11, 0.24, 16, Basis.IDENTITY, Color.WHITE, true, true)
			var pulley_cyan_mat := _get_mat_3d("pulley_cyan", Color(0.32, 0.86, 1.0), 0.1, 0.2, Color(0.28, 0.84, 1.0), 2.6)
			Builder._commit_multi_surface(drum_piv, [[st_drb, brass_mat], [st_drc, pulley_cyan_mat]], "PulleyDrumMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
			root.add_child(drum_piv)

	# Linked Floor Switch 3D plate + Batched Wired Iron-and-Brass Floor Conduit Line (Layer 2 -> excluded from _portrait_bg_cam!)
	var swp: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
	if swp != Vector2i(-1, -1) and kind != "SABOTEUR_PULLEY":
		var sw3 := Node3D.new()
		sw3.position = _grid_to_3d(swp, 0.0)
		var st_sw := SurfaceTool.new(); st_sw.begin(Mesh.PRIMITIVE_TRIANGLES)
		Builder._add_beveled_box(st_sw, Vector3.ZERO, Vector3(1.24, 0.14, 1.24), 0.028, br_c, 0.6)
		var swm := Builder._commit_bucket(sw3, st_sw, brass_mat, "SwitchCap", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2)
		if swm != null:
			swm.position.y = 0.07

		# Batched Floor Switch Conduit (all iron casings merged into 1 MI + all glow strips merged into 1 MI on Layer 2!)
		var conduit := Node3D.new()
		conduit.name = "ConduitLine"
		var end_rel: Vector3 = root.position - sw3.position
		var c_glow_nodes: Array = []
		var c_idle_mat := _get_mat_3d("conduit_idle", Color(0.68, 0.48, 0.18), 0.55, 0.35, Color(0.86, 0.54, 0.16), 0.75)
		var pts_c: Array[Vector3] = [Vector3(0.0, 0.02, 0.0)]
		if absf(end_rel.x) > 0.12 and absf(end_rel.z) > 0.12:
			pts_c.append(Vector3(end_rel.x, 0.02, 0.0))
			if absf(end_rel.y) > 0.15:
				pts_c.append(Vector3(end_rel.x, end_rel.y + 0.02, 0.0))
			pts_c.append(Vector3(end_rel.x, end_rel.y + 0.02, end_rel.z))
		else:
			if absf(end_rel.y) > 0.15:
				pts_c.append(Vector3(end_rel.x * 0.5, 0.02, end_rel.z * 0.5))
				pts_c.append(Vector3(end_rel.x * 0.5, end_rel.y + 0.02, end_rel.z * 0.5))
			pts_c.append(Vector3(end_rel.x, end_rel.y + 0.02, end_rel.z))
		var st_cc := SurfaceTool.new(); st_cc.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_cg := SurfaceTool.new(); st_cg.begin(Mesh.PRIMITIVE_TRIANGLES)
		for ci_p in range(pts_c.size() - 1):
			var pa_c: Vector3 = pts_c[ci_p]
			var pb_c: Vector3 = pts_c[ci_p + 1]
			var dv_c: Vector3 = pb_c - pa_c
			var seg_l: float = dv_c.length()
			if seg_l < 0.08:
				continue
			var mid_c: Vector3 = (pa_c + pb_c) * 0.5
			var is_vert: bool = absf(dv_c.y) > absf(dv_c.x) and absf(dv_c.y) > absf(dv_c.z)
			var is_x_seg: bool = (not is_vert) and (absf(dv_c.x) >= absf(dv_c.z))
			var c_sz := Vector3(0.14, seg_l + 0.06, 0.14) if is_vert else (Vector3(seg_l + 0.08, 0.04, 0.18) if is_x_seg else Vector3(0.18, 0.04, seg_l + 0.08))
			var g_sz := Vector3(0.075, seg_l + 0.02, 0.16) if is_vert else (Vector3(seg_l + 0.04, 0.024, 0.075) if is_x_seg else Vector3(0.075, 0.024, seg_l + 0.04))
			Builder._add_box(st_cc, mid_c, c_sz, ir_d, 0.5, not is_vert)
			Builder._add_box(st_cg, mid_c + (Vector3.ZERO if is_vert else Vector3(0.0, 0.018, 0.0)), g_sz, Color.WHITE, 0.5, not is_vert)
		Builder._commit_or_merge_surfaces(conduit, [[st_cc, iron_mat, "iron"]], "ConduitCasingMesh", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, static_buckets, sw3.transform, 2)
		var cg_mi := Builder._commit_bucket(conduit, st_cg, c_idle_mat, "ConduitGlow_0", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 2)
		if cg_mi != null:
			c_glow_nodes.append(cg_mi)
		sw3.add_child(conduit)
		ob["conduit_glow_nodes"] = c_glow_nodes
		_root_3d.add_child(sw3)
		ob["switch_node3d"] = sw3

func _sync_single_visual(ob: Dictionary, dt: float) -> void:
	var kind: String = str(ob["kind"])
	var st: String = str(ob["state"])
	var destroyed: bool = bool(ob["destroyed"])
	var vis: bool = true
	if m != null:
		if _step_in_frame and int(ob.get("_vis_sig", -2)) == _step_vis_sig:
			vis = bool(ob["_vis_cached"])
		else:
			vis = m.intro_pan_active or m.is_tile_known(ob["pos"]) or m.is_map_maker_mode
			if not vis and (kind == "SAW_TRACK" or kind == "RAIL_SHUTTLE" or kind == "FLAME_VENT" or kind == "SHOCK_COIL" or kind == "SLAG_SLUICE"):
				for ltp_v in get_obstacle_lane_tiles(ob):
					if m.is_tile_known(ltp_v):
						vis = true
						break
			elif not vis and kind == "FORGE_HOIST":
				var hop: Vector2i = ob["pos"]
				if m.is_tile_known(hop + Vector2i(0, -1)) or m.is_tile_known(hop + Vector2i(0, 1)) or m.is_tile_known(hop + Vector2i(-1, 0)) or m.is_tile_known(hop + Vector2i(1, 0)):
					vis = true
			if _step_in_frame:
				ob["_vis_sig"] = _step_vis_sig
				ob["_vis_cached"] = vis

	var vis_active: bool = vis and not destroyed

	# Ultra-fast early-out for hidden OR settled obstacles (0 node/property touches when visually unchanged!)
	if _step_in_frame and ob.has("_synced_vis_active"):
		var sw_chk: bool = bool(ob["switch_pressed"])
		if not vis_active and not bool(ob["_synced_vis_active"]) and bool(ob.get("_synced_sw_vis", true)) == vis and ob.get("_synced_sw") == sw_chk:
			ob["_vis_settled"] = true
			return
		var need_tick: bool = (kind == "SAW_TRACK")
		if not need_tick:
			if kind == "RAIL_SHUTTLE":
				need_tick = (st == "ACTIVE" or ob.get("_synced_pw") != ob.get("plat_wpos"))
			elif kind == "FORGE_HOIST":
				need_tick = (st == "ACTIVE" or ob.get("_synced_ht") != ob.get("hoist_t"))
			elif kind == "CRUMBLING_SLAB":
				need_tick = (st == "SHAKING" or (m != null and m.intro_pan_active) or not bool(ob.get("_fm_synced", false)))
			elif kind == "FORGE_PISTON":
				need_tick = (
					st == "TELEGRAPH"
					or bool(ob.get("_lerp_active", false))
					or float(ob.get("_piston_slam_flash", 0.0)) > 0.0
					or float(ob.get("_piston_rebound_t", -1.0)) >= 0.0
					or absf(float(ob.get("_piston_warn_t", 0.0)) - float(ob.get("_last_piston_warn_t", 0.0))) > 0.002
					or absf(float(ob.get("_last_piston_slam_flash", 0.0))) > 0.001
				)
			elif kind == "FLAME_VENT" or kind == "SHOCK_COIL":
				need_tick = (st == "TELEGRAPH")
			elif kind == "BELLOWS_DAMPER":
				need_tick = (st == "ACTIVE" or bool(ob.get("_lerp_active", false)))
			elif kind == "SLAG_SLUICE":
				need_tick = (st == "ACTIVE" or not bool(ob.get("_sluice_mat_synced", false)))
			elif kind == "SABOTEUR_PULLEY":
				need_tick = (st == "ACTIVE")
			elif kind == "DRAWBRIDGE" or kind == "WINCH_GATE":
				need_tick = (ob.get("_synced_ofr") != ob["open_frac"])
			elif kind == "SEAL_LOCK":
				need_tick = (ob.get("_synced_cf") != ob["crank_frac"])
			elif kind == "SLAG_SEALED_GATE":
				var vc_sg: Variant = ob.get("_vc3")
				if vc_sg is Dictionary:
					var cn_sg: Variant = (vc_sg as Dictionary).get("crust")
					var cm_sg: Variant = (vc_sg as Dictionary).get("crust_mesh")
					need_tick = (is_instance_valid(cn_sg) and bool((cn_sg as Node).get_meta("melting", false))) or (is_instance_valid(cm_sg) and bool((cm_sg as Node).get_meta("melting", false)))
		if not need_tick and bool(ob["_synced_vis_active"]) == vis_active and bool(ob.get("_synced_sw_vis", false)) == vis and ob.get("_synced_st") == st and ob.get("_synced_open") == bool(ob["is_open"]) and ob.get("_synced_sw") == sw_chk:
			ob["_vis_settled"] = (kind != "SAW_TRACK" and kind != "RAIL_SHUTTLE" and kind != "FORGE_HOIST")
			return
	ob["_vis_settled"] = false

	ob["_synced_vis_active"] = vis_active
	ob["_synced_sw_vis"] = vis
	ob["_synced_st"] = st
	ob["_synced_open"] = bool(ob["is_open"])
	ob["_synced_sw"] = bool(ob["switch_pressed"])
	ob["_synced_ofr"] = ob["open_frac"]
	ob["_synced_cf"] = ob["crank_frac"]
	if kind == "FORGE_HOIST":
		ob["_synced_ht"] = ob.get("hoist_t", 0.0)
	elif kind == "RAIL_SHUTTLE":
		ob["_synced_pw"] = ob.get("plat_wpos")

	# 2D Visual update (cached child refs + dirty-gated so idle obstacles do near-zero work!)
	var raw_n2: Variant = ob.get("node2d")
	if is_instance_valid(raw_n2):
		var n2 := raw_n2 as Node2D
		var vc2: Dictionary = ob.get("_vc2", {}) as Dictionary
		if vc2.get("root") != n2:
			vc2 = {
				"root": n2,
				"bg": n2.get_node_or_null("Base") as ColorRect,
				"cracks": n2.get_node_or_null("Cracks2D") as Node2D,
				"slag": n2.get_node_or_null("SlagCrust2D") as ColorRect,
				"glow": n2.get_node_or_null("Glow") as ColorRect,
			}
			ob["_vc2"] = vc2
		var open_flag2: bool = bool(ob.get("is_open", false))
		var st2_dirty: bool = (ob.get("_last_vis2") != vis_active or ob.get("_last_st2") != st or ob.get("_last_open2") != open_flag2)
		if st2_dirty:
			ob["_last_vis2"] = vis_active
			ob["_last_st2"] = st
			ob["_last_open2"] = open_flag2
			n2.visible = vis_active
			if kind == "CRUMBLING_SLAB":
				var fallen_2d: bool = (st == "COLLAPSED")
				var bg_c: ColorRect = vc2["bg"] as ColorRect
				var cr_2d: Node2D = vc2["cracks"] as Node2D
				if bg_c != null:
					bg_c.visible = not fallen_2d
					bg_c.color = Color(0.36, 0.28, 0.24, 0.96) if st == "SHAKING" else Color(0.24, 0.25, 0.29, 0.96)
				if cr_2d != null:
					cr_2d.visible = not fallen_2d
			elif kind == "SLAG_SEALED_GATE":
				var sc_2d: ColorRect = vc2["slag"] as ColorRect
				if sc_2d != null:
					sc_2d.visible = not open_flag2
				var bg_sg: ColorRect = vc2["bg"] as ColorRect
				if bg_sg != null:
					bg_sg.visible = not open_flag2
			var glow_n: ColorRect = vc2["glow"] as ColorRect
			if glow_n != null:
				if kind == "RAIL_SHUTTLE":
					glow_n.color = Color("#64748b") if st == "JAMMED" else (Color("#f59e0b") if st == "ACTIVE" else Color("#fde047"))
				elif kind == "FORGE_HOIST":
					glow_n.color = Color("#64748b") if st == "JAMMED" else (Color("#38bdf8") if st == "ACTIVE" else Color("#fde047"))
				else:
					match st:
						"ACTIVE": glow_n.color = Color("#ef4444") if kind != "SHOCK_COIL" else Color("#38bdf8")
						"TELEGRAPH", "SHAKING": glow_n.color = Color("#fde047")
						"JAMMED", "QUENCHED": glow_n.color = Color("#64748b")
						"OPEN": glow_n.color = Color("#4ade80")
						"COLLAPSED", "CLOSED": glow_n.color = Color(0.12, 0.12, 0.16, 0.4)
						_: glow_n.color = Color(0.35, 0.35, 0.42, 0.75)
		var is_d3_on: bool = _step_d3_active if _step_in_frame else (m != null and m.diorama_3d != null and m.diorama_3d.active)
		if vis_active and not is_d3_on:
			if kind == "SAW_TRACK":
				var sw: Vector2 = ob.get("plat_wpos", ob.get("saw_wpos", _tile_center(ob["pos"])))
				var bel_s: int = int(ob.get("base_elev", m._get_elev(ob["pos"])))
				n2.position = sw + Vector2(0.0, m._elev_y_offset(bel_s))
			elif kind == "RAIL_SHUTTLE":
				var rpw: Vector2 = ob.get("plat_wpos", _tile_center(ob["pos"]))
				var bel_r: int = int(ob.get("base_elev", m._get_elev(ob["pos"])))
				n2.position = rpw + Vector2(0.0, m._elev_y_offset(bel_r))
			elif kind == "FORGE_HOIST":
				var y_lo2: float = m._elev_y_offset(int(ob.get("elev_lo", 0)))
				var y_hi2: float = m._elev_y_offset(int(ob.get("elev_hi", 2)))
				n2.position = _tile_center(ob["pos"]) + Vector2(0.0, lerpf(y_lo2, y_hi2, float(ob.get("hoist_t", 0.0))))

	# 3D Visual update (cached child node pointers + dirty-gated materials & shader params -> zero get_node_or_null per frame!)
	var raw_n3: Variant = ob.get("node3d")
	if is_instance_valid(raw_n3):
		var n3 := raw_n3 as Node3D
		if n3.visible != vis_active:
			n3.visible = vis_active
		var vc3: Dictionary = ob.get("_vc3", {}) as Dictionary
		if vc3.get("root") != n3:
			vc3 = {"root": n3}
			match kind:
				"FLAME_VENT", "SHOCK_COIL":
					vc3["beam"] = n3.get_node_or_null("ActiveBeam") as Node3D
					vc3["core"] = n3.get_node_or_null("GlowCore") as MeshInstance3D
				"FORGE_PISTON":
					vc3["head"] = n3.get_node_or_null("PistonHead") as Node3D
					vc3["warn"] = n3.get_node_or_null("WarnPlate") as Node3D
				"CRUMBLING_SLAB":
					var sl_n := n3.get_node_or_null("SlabMesh") as Node3D
					vc3["slab"] = sl_n
					var sh_arr: Array = []
					if sl_n != null:
						for ci_s in range(sl_n.get_child_count()):
							var ch_s: Node = sl_n.get_child(ci_s)
							if ch_s is MeshInstance3D and ch_s.has_meta("base_pos"):
								sh_arr.append([ch_s as MeshInstance3D, ch_s.get_meta("base_pos") as Vector3, ch_s.get_meta("base_rot") as Vector3, 1.0 if (ci_s % 2 == 0) else -1.0, float(ci_s)])
					vc3["shards"] = sh_arr
				"SAW_TRACK":
					vc3["disc"] = n3.get_node_or_null("SawDisc") as Node3D
					vc3["carriage"] = n3.get_node_or_null("SawCarriage") as Node3D
				"RAIL_SHUTTLE":
					var cn_r := n3.get_node_or_null("ShuttleCart") as Node3D
					vc3["cart"] = cn_r
					vc3["sbar"] = cn_r.get_node_or_null("StatusBar") as MeshInstance3D if cn_r != null else null
				"FORGE_HOIST":
					var hd_n := n3.get_node_or_null("HoistDeck") as Node3D
					vc3["hdeck"] = hd_n
					vc3["hbar"] = hd_n.get_node_or_null("StatusBar") as MeshInstance3D if hd_n != null else null
					vc3["cw"] = n3.get_node_or_null("Counterweight") as Node3D
				"DRAWBRIDGE":
					vc3["deck"] = n3.get_node_or_null("BridgeDeck") as Node3D
				"WINCH_GATE":
					vc3["bars"] = n3.get_node_or_null("GateBars") as Node3D
				"SEAL_LOCK":
					vc3["wheel"] = n3.get_node_or_null("ValveWheel") as Node3D
					vc3["core"] = n3.get_node_or_null("SealCore") as MeshInstance3D
				"BELLOWS_DAMPER":
					var dh_i := n3.get_node_or_null("DamperHandle") as Node3D
					vc3["dh"] = dh_i
					vc3["tw"] = dh_i.get_node_or_null("ThrottleWheel") as Node3D if dh_i != null else null
					vc3["dg"] = n3.get_node_or_null("DamperGlow") as MeshInstance3D
					var pps: Array = []
					for pi_g in range(2):
						var pg_n: MeshInstance3D = n3.get_node_or_null("PressurePipeGlow_%d" % pi_g) as MeshInstance3D
						if pg_n != null:
							pps.append(pg_n)
					vc3["pipes"] = pps
				"SLAG_SLUICE":
					vc3["swheel"] = n3.get_node_or_null("SluiceWheel") as Node3D
					var gp_c := n3.get_node_or_null("SluiceGlowPivot") as Node3D
					vc3["gpiv"] = gp_c
					vc3["gstrip"] = gp_c.get_node_or_null("SluiceGlowStrip") as MeshInstance3D if gp_c != null else null
				"SLAG_SEALED_GATE":
					var ga_i := n3.get_node_or_null("SlagGateAlign") as Node3D
					var cr_i: Node3D = ga_i.get_node_or_null("SlagCrust") as Node3D if ga_i != null else null
					vc3["crust"] = cr_i
					vc3["crust_mesh"] = cr_i.get_node_or_null("SlagCrustMesh") as Node3D if cr_i != null else null
					vc3["door"] = ga_i.get_node_or_null("BulkheadDoor") as Node3D if ga_i != null else null
				"SABOTEUR_PULLEY":
					vc3["drum"] = n3.get_node_or_null("PulleyDrum") as Node3D
			ob["_vc3"] = vc3

		match kind:
			"FLAME_VENT", "SHOCK_COIL":
				var beam: Node3D = vc3.get("beam") as Node3D
				if beam != null:
					var want_b: bool = (st == "ACTIVE")
					if beam.visible != want_b:
						beam.visible = want_b
				var core: MeshInstance3D = vc3.get("core") as MeshInstance3D
				if core != null:
					if st == "ACTIVE":
						if ob.get("_last_core_st") != "ACTIVE":
							core.scale = Vector3(1.22, 1.22, 1.22)
							ob["_last_core_st"] = "ACTIVE"
					elif st == "TELEGRAPH":
						var tk_v: float = _step_ticks_ms if _step_in_frame else _sim_time_ms
						var p_osc: float = 1.0 + 0.18 * sin(tk_v * 0.024)
						core.scale = Vector3(p_osc, p_osc, p_osc)
						ob["_last_core_st"] = "TELEGRAPH"
					elif ob.get("_last_core_st") != "IDLE":
						core.scale = Vector3.ONE
						ob["_last_core_st"] = "IDLE"
			"FORGE_PISTON":
				var head: Node3D = vc3.get("head") as Node3D
				var warn: Node3D = vc3.get("warn") as Node3D
				var pad_raw: Variant = vc3.get("pad_node")
				var pad_node: MeshInstance3D = (pad_raw as MeshInstance3D) if (is_instance_valid(pad_raw) and pad_raw is MeshInstance3D) else null
				if pad_node == null and (not _step_in_frame or not bool(vc3.get("pad_checked_live", false))):
					pad_node = n3.get_node_or_null("PistonPadMesh") as MeshInstance3D
					if pad_node != null:
						vc3["pad_node"] = pad_node
					if _step_in_frame:
						vc3["pad_checked_live"] = true
				var pad_mat_v: Variant = vc3.get("piston_pad_mat")
				var pad_mat: ShaderMaterial = (pad_mat_v as ShaderMaterial) if (pad_mat_v is ShaderMaterial) else null
				if pad_mat == null and pad_node != null and pad_node.material_override is ShaderMaterial:
					pad_mat = pad_node.material_override as ShaderMaterial
					vc3["piston_pad_mat"] = pad_mat
				if warn != null and is_instance_valid(warn):
					var want_w: bool = (pad_node == null) and (st == "TELEGRAPH" or st == "ACTIVE")
					if warn.visible != want_w:
						warn.visible = want_w
				if pad_mat != null:
					var wt_p: float = float(ob.get("_piston_warn_t", 0.0))
					var sf_pv: float = float(ob.get("_piston_slam_flash", 0.0))
					if absf(wt_p - float(ob.get("_last_piston_warn_t", -1.0))) > 0.002:
						pad_mat.set_shader_parameter("warn_t", wt_p)
						ob["_last_piston_warn_t"] = wt_p
					if absf(sf_pv - float(ob.get("_last_piston_slam_flash", -1.0))) > 0.002:
						pad_mat.set_shader_parameter("slam_flash", sf_pv)
						ob["_last_piston_slam_flash"] = sf_pv
				if head != null and is_instance_valid(head):
					var rt_v: float = float(ob.get("_piston_rebound_t", -1.0))
					if st == "ACTIVE" and rt_v >= 0.0:
						if rt_v < 0.04:
							var u_c: float = sin((rt_v / 0.04) * PI * 0.5)
							head.position.y = lerpf(head.position.y, 0.06, minf(1.0, maxf(0.65, dt * 42.0)))
							head.scale = Vector3(1.0 + 0.045 * u_c, 1.0 - 0.08 * u_c, 1.0 + 0.045 * u_c)
						else:
							var u_r: float = clampf((rt_v - 0.04) / 0.24, 0.0, 1.0)
							var env_r: float = exp(-u_r * 5.2)
							var y_b: float = maxf(0.0, sin(u_r * PI * 2.0) * env_r * 0.085)
							var sy_off: float = -cos(u_r * PI * 2.5) * env_r * 0.08
							head.position.y = 0.06 + y_b
							head.scale = Vector3(1.0 - sy_off * 0.5, 1.0 + sy_off, 1.0 - sy_off * 0.5)
						ob["_lerp_active"] = true
					else:
						if head.scale != Vector3.ONE:
							head.scale = Vector3.ONE
						var tgt_y: float = 2.65
						if st == "ACTIVE":
							tgt_y = 0.06
						elif st == "TELEGRAPH":
							var tk_p: float = _step_ticks_ms if _step_in_frame else _sim_time_ms
							tgt_y = 2.15 + 0.12 * sin(tk_p * 0.03)
						elif st == "JAMMED":
							tgt_y = 1.32
						if absf(head.position.y - tgt_y) > 0.002:
							head.position.y = lerpf(head.position.y, tgt_y, minf(1.0, maxf(0.15, dt * 18.0)))
							ob["_lerp_active"] = (absf(head.position.y - tgt_y) > 0.002)
						else:
							ob["_lerp_active"] = false
			"CRUMBLING_SLAB":
				var slab: Node3D = vc3.get("slab") as Node3D
				var fallen: bool = (st == "COLLAPSED")
				var is_shaking: bool = (st == "SHAKING")
				var fmat_s: ShaderMaterial = ob.get("frac_mat3d") as ShaderMaterial
				if fmat_s != null:
					var sh_heat: float = 0.0
					if is_shaking:
						var dur_c: float = maxf(0.15, float(ob.get("active_dur", 0.62)))
						var rem_c: float = clampf(float(ob.get("crumble_timer", 0.0)) / dur_c, 0.0, 1.0)
						sh_heat = clampf(0.28 + (1.0 - rem_c) * 0.72, 0.0, 1.0)
					if is_shaking or absf(float(ob.get("_last_sh_heat", -1.0)) - sh_heat) > 0.005:
						fmat_s.set_shader_parameter("shake_heat", sh_heat)
						ob["_last_sh_heat"] = sh_heat
					if (not bool(ob.get("_fm_synced", false)) or (m != null and m.intro_pan_active)) and m != null and m.diorama_3d != null and m.diorama_3d._mats.has("fractured_floor"):
						var master_fm: ShaderMaterial = m.diorama_3d._mats["fractured_floor"] as ShaderMaterial
						if master_fm != null:
							var mp_pan: Variant = master_fm.get_shader_parameter("pan_reveal")
							if ob.get("_last_fm_pan") != mp_pan:
								fmat_s.set_shader_parameter("pan_reveal", mp_pan)
								ob["_last_fm_pan"] = mp_pan
							if not bool(ob.get("_fm_synced", false)):
								var mp_tint: Variant = master_fm.get_shader_parameter("biome_tint")
								fmat_s.set_shader_parameter("biome_tint", mp_tint)
								var mp_sz: Variant = master_fm.get_shader_parameter("map_size_3d")
								fmat_s.set_shader_parameter("map_size_3d", mp_sz)
								ob["_fm_synced"] = true
				if slab != null:
					var want_sl_vis: bool = not fallen
					if slab.visible != want_sl_vis:
						slab.visible = want_sl_vis
					if is_shaking:
						ob["_was_shaking"] = true
						var tk_s: float = (_step_ticks_ms if _step_in_frame else _sim_time_ms) * 0.055
						var sn_s: float = sin(tk_s)
						var jx: float = sn_s * 0.055
						slab.position = Vector3(jx, -0.025, -jx * 0.6)
						var sh_drop: float = -0.025 - absf(sn_s) * 0.03
						for sh_d in vc3.get("shards", []) as Array:
							var sh_mi: MeshInstance3D = sh_d[0] as MeshInstance3D
							var bp_s: Vector3 = sh_d[1] as Vector3
							var br_s: Vector3 = sh_d[2] as Vector3
							var sgn_s: float = float(sh_d[3])
							sh_mi.position = Vector3(bp_s.x * 1.07, bp_s.y + sh_drop, bp_s.z * 1.07)
							sh_mi.rotation = Vector3(br_s.x + sgn_s * 0.055, br_s.y, br_s.z - sgn_s * 0.045)
					elif bool(ob.get("_was_shaking", false)):
						ob["_was_shaking"] = false
						slab.position = Vector3.ZERO
						for sh_d in vc3.get("shards", []) as Array:
							var sh_mi: MeshInstance3D = sh_d[0] as MeshInstance3D
							sh_mi.position = sh_d[1] as Vector3
							sh_mi.rotation = sh_d[2] as Vector3
			"SAW_TRACK":
				var sw: Vector2 = ob.get("plat_wpos", ob.get("saw_wpos", _tile_center(ob["pos"])))
				var orig_w: Vector2 = _tile_center(ob["pos"])
				var d_rel: Vector2 = (sw - orig_w) * SCALE_2D_TO_3D
				var disc: Node3D = vc3.get("disc") as Node3D
				if disc != null:
					disc.position.x = d_rel.x
					disc.position.z = d_rel.y
					disc.rotation.y += dt * 16.0 * float(ob.get("saw_dir_sign", 1.0))
				var carriage_n: Node3D = vc3.get("carriage") as Node3D
				if carriage_n != null:
					carriage_n.position.x = d_rel.x
					carriage_n.position.y = SAW_DECK_Z
					carriage_n.position.z = d_rel.y
			"RAIL_SHUTTLE":
				var cart_n: Node3D = vc3.get("cart") as Node3D
				if cart_n != null:
					var pw_r: Vector2 = ob.get("plat_wpos", _tile_center(ob["pos"]))
					var orig_r: Vector2 = _tile_center(ob["pos"])
					var rel_r: Vector2 = (pw_r - orig_r) * SCALE_2D_TO_3D
					cart_n.position.x = rel_r.x
					cart_n.position.y = SHUTTLE_DECK_Z
					cart_n.position.z = rel_r.y
					var sbar_n: MeshInstance3D = vc3.get("sbar") as MeshInstance3D
					if sbar_n != null and ob.get("_last_mat_key") != st:
						ob["_last_mat_key"] = st
						if st == "JAMMED":
							sbar_n.material_override = _get_mat_3d("plat_status_jammed", Color(0.42, 0.48, 0.56), 0.2, 0.4, Color(0.28, 0.34, 0.42), 0.35)
						elif st == "ACTIVE":
							sbar_n.material_override = _get_mat_3d("plat_status_move", Color(1.0, 0.48, 0.12), 0.15, 0.28, Color(1.0, 0.44, 0.08), 1.55)
						else:
							sbar_n.material_override = _get_mat_3d("plat_status_dock", Color(0.95, 0.58, 0.18), 0.18, 0.30, Color(0.95, 0.54, 0.14), 1.15)
			"FORGE_HOIST":
				var elo_s: int = int(ob.get("elev_lo", 0))
				var ehi_s: int = int(ob.get("elev_hi", 2))
				var travel_s: float = maxf(1.15, Builder.elev_to_y(ehi_s) - Builder.elev_to_y(elo_s))
				var ht_s: float = clampf(float(ob.get("hoist_t", 0.0)), 0.0, 1.0)
				var hdeck_n: Node3D = vc3.get("hdeck") as Node3D
				if hdeck_n != null:
					hdeck_n.position.y = lerpf(0.0, travel_s, ht_s) + HOIST_DECK_Z
					var hbar_n: MeshInstance3D = vc3.get("hbar") as MeshInstance3D
					if hbar_n != null and ob.get("_last_mat_key") != st:
						ob["_last_mat_key"] = st
						if st == "JAMMED":
							hbar_n.material_override = _get_mat_3d("plat_status_jammed", Color(0.42, 0.48, 0.56), 0.2, 0.4, Color(0.28, 0.34, 0.42), 0.35)
						elif st == "ACTIVE":
							hbar_n.material_override = _get_mat_3d("plat_status_hoist_move", Color(0.32, 0.82, 1.0), 0.1, 0.25, Color(0.26, 0.78, 1.0), 2.2)
						else:
							hbar_n.material_override = _get_mat_3d("plat_status_dock", Color(0.95, 0.58, 0.18), 0.18, 0.30, Color(0.95, 0.54, 0.14), 1.15)
				var cw_n: Node3D = vc3.get("cw") as Node3D
				if cw_n != null:
					cw_n.position.y = lerpf(0.0, travel_s, 1.0 - ht_s)
			"DRAWBRIDGE":
				var deck: Node3D = vc3.get("deck") as Node3D
				if deck != null:
					var ofr: float = float(ob.get("open_frac", 0.0))
					deck.visible = (ofr > 0.04)
					deck.scale = Vector3(maxf(0.05, ofr), 1.0, maxf(0.05, ofr))
			"WINCH_GATE":
				var bars: Node3D = vc3.get("bars") as Node3D
				if bars != null:
					var ofr2: float = float(ob.get("open_frac", 0.0))
					bars.position.y = ofr2 * 2.45
			"SEAL_LOCK":
				var wheel_n: Node3D = vc3.get("wheel") as Node3D
				var core_n: MeshInstance3D = vc3.get("core") as MeshInstance3D
				var is_rel: bool = bool(ob.get("is_open", false))
				var cf: float = float(ob.get("crank_frac", 0.0))
				if wheel_n != null:
					if is_rel:
						wheel_n.rotation.y = PI * 1.5
					elif cf > 0.01:
						wheel_n.rotation.y = cf * TAU * 1.5
				var seal_mk: String = "open" if is_rel else ("crank" if cf > 0.01 else "locked")
				if core_n != null and ob.get("_last_mat_key") != seal_mk:
					ob["_last_mat_key"] = seal_mk
					if is_rel:
						core_n.material_override = _get_mat_3d("seal_open", Color(0.24, 0.92, 0.56), 0.15, 0.25, Color(0.26, 0.94, 0.58), 2.6)
					elif cf > 0.01:
						core_n.material_override = _get_mat_3d("seal_crank", Color(0.98, 0.82, 0.24), 0.15, 0.25, Color(1.0, 0.82, 0.22), 3.6)
					else:
						core_n.material_override = _get_mat_3d("seal_locked", Color(0.95, 0.22, 0.28), 0.15, 0.25, Color(0.96, 0.20, 0.26), 2.8)
			"BELLOWS_DAMPER":
				var dh_n: Node3D = vc3.get("dh") as Node3D
				if dh_n != null:
					var tgt_rx: float = 0.46 if st == "ACTIVE" else (-0.42 if st == "QUENCHED" else 0.0)
					if absf(dh_n.rotation.x - tgt_rx) > 0.002:
						dh_n.rotation.x = lerpf(dh_n.rotation.x, tgt_rx, minf(1.0, maxf(0.18, dt * 12.0)))
						ob["_lerp_active"] = (absf(dh_n.rotation.x - tgt_rx) > 0.002)
					else:
						ob["_lerp_active"] = false
					var tw_n: Node3D = vc3.get("tw") as Node3D
					if tw_n != null and st == "ACTIVE":
						tw_n.rotation.y += dt * 7.5
				if ob.get("_last_mat_key") != st:
					ob["_last_mat_key"] = st
					var g_mat_bd: Material = _get_mat_3d("damper_idle", Color(0.96, 0.68, 0.22), 0.15, 0.25, Color(0.95, 0.62, 0.16), 2.0)
					if st == "ACTIVE":
						g_mat_bd = _get_mat_3d("damper_overstoke", Color(1.0, 0.56, 0.16), 0.05, 0.18, Color(1.0, 0.52, 0.10), 4.4)
					elif st == "QUENCHED":
						g_mat_bd = _get_mat_3d("damper_choked", Color(0.38, 0.84, 1.0), 0.1, 0.2, Color(0.32, 0.80, 1.0), 2.6)
					var dg_n: MeshInstance3D = vc3.get("dg") as MeshInstance3D
					if dg_n != null:
						dg_n.material_override = g_mat_bd
					for pg_n in vc3.get("pipes", []) as Array:
						(pg_n as MeshInstance3D).material_override = g_mat_bd
			"SLAG_SLUICE":
				var sw_n: Node3D = vc3.get("swheel") as Node3D
				if sw_n != null and st == "ACTIVE":
					sw_n.rotation.y += dt * 4.5
				var gp_n: Node3D = vc3.get("gpiv") as Node3D
				if gp_n != null:
					var is_pouring: bool = (st == "ACTIVE")
					if not gp_n.visible:
						gp_n.visible = true
					if is_pouring:
						var lane_ss: Array[Vector2i] = get_obstacle_lane_tiles(ob)
						var act_sz: int = maxi(1, (ob.get("sluice_active_tiles", []) as Array).size())
						var frac_ss: float = clampf(float(act_sz) / maxf(1.0, float(lane_ss.size())), 0.12, 1.0)
						var d_ss: Vector2i = ob.get("dir", Vector2i(0, 1))
						gp_n.scale = Vector3(frac_ss if d_ss.x != 0 else 1.0, 1.0, frac_ss if d_ss.y != 0 else 1.0)
					elif gp_n.scale != Vector3.ONE:
						gp_n.scale = Vector3.ONE
					var gs_n: MeshInstance3D = vc3.get("gstrip") as MeshInstance3D
					if gs_n != null:
						var cur_m: Material = gs_n.material_override
						if cur_m is ShaderMaterial:
							var dup_m: ShaderMaterial = ob.get("_sluice_dup_mat") as ShaderMaterial
							var is_new_mat: bool = (dup_m == null or cur_m != dup_m)
							if is_new_mat:
								dup_m = (cur_m as ShaderMaterial).duplicate() as ShaderMaterial
								gs_n.material_override = dup_m
								ob["_sluice_dup_mat"] = dup_m
								if m != null and m.diorama_3d != null and is_instance_valid(m.diorama_3d):
									var fm_v: Variant = m.diorama_3d.get("_fov_shader_mats")
									if fm_v is Array and not (fm_v as Array).has(dup_m):
										(fm_v as Array).append(dup_m)
							if is_new_mat or ob.get("_last_mat_key") != st:
								ob["_last_mat_key"] = st
								dup_m.set_shader_parameter("cool_blend", 0.02 if is_pouring else 0.42)
								dup_m.set_shader_parameter("bellows_pulse", 1.25 if is_pouring else 0.22)
							ob["_sluice_mat_synced"] = true
						else:
							if ob.get("_last_mat_key") != st:
								ob["_last_mat_key"] = st
								gs_n.material_override = _get_mat_3d("sluice_molten", Color(1.0, 0.44, 0.08), 0.05, 0.22, Color(1.0, 0.48, 0.08), 2.8) if is_pouring else _get_mat_3d("sluice_molten_idle", Color(0.16, 0.10, 0.08), 0.15, 0.62, Color(0.78, 0.24, 0.04), 0.72)
							if _step_in_frame or m == null or m.diorama_3d == null:
								ob["_sluice_mat_synced"] = true
			"SLAG_SEALED_GATE":
				var sg_open: bool = bool(ob.get("is_open", false))
				var crust_raw: Variant = vc3.get("crust")
				if is_instance_valid(crust_raw) and crust_raw is Node3D:
					var crust_n := crust_raw as Node3D
					var cm_raw: Variant = vc3.get("crust_mesh")
					if not is_instance_valid(cm_raw):
						cm_raw = crust_n.get_node_or_null("SlagCrustMesh")
						if cm_raw != null:
							vc3["crust_mesh"] = cm_raw
					var is_melting: bool = bool(crust_n.get_meta("melting", false)) or (is_instance_valid(cm_raw) and cm_raw is Node and bool((cm_raw as Node).get_meta("melting", false)))
					if not is_melting and crust_n.visible == sg_open:
						crust_n.visible = not sg_open
				var door_raw: Variant = vc3.get("door")
				if is_instance_valid(door_raw) and door_raw is Node3D and (door_raw as Node3D).visible == sg_open:
					(door_raw as Node3D).visible = not sg_open
			"SABOTEUR_PULLEY":
				var dr_n: Node3D = vc3.get("drum") as Node3D
				if dr_n != null and st == "ACTIVE":
					dr_n.rotation.z += dt * 10.0

	var raw_sw3: Variant = ob.get("switch_node3d")
	if is_instance_valid(raw_sw3):
		var sw3 := raw_sw3 as Node3D
		if sw3.visible != vis:
			sw3.visible = vis
		var vc_sw: Dictionary = ob.get("_vc_sw3", {}) as Dictionary
		if vc_sw.get("root") != sw3:
			vc_sw = {"root": sw3, "cap": sw3.get_node_or_null("SwitchCap") as Node3D}
			ob["_vc_sw3"] = vc_sw
		var sw_on: bool = bool(ob.get("switch_pressed", false))
		if ob.get("_last_sw_on") != sw_on:
			ob["_last_sw_on"] = sw_on
			var cap: Node3D = vc_sw.get("cap") as Node3D
			if cap != null:
				cap.position.y = 0.02 if sw_on else 0.08
			var cg_arr: Variant = ob.get("conduit_glow_nodes")
			if cg_arr is Array:
				var c_mat: Material = _get_mat_3d("conduit_active", Color(1.0, 0.86, 0.34), 0.2, 0.2, Color(1.0, 0.78, 0.22), 3.4) if sw_on else _get_mat_3d("conduit_idle", Color(0.68, 0.48, 0.18), 0.55, 0.35, Color(0.86, 0.54, 0.16), 0.75)
				for cgn in cg_arr as Array:
					if is_instance_valid(cgn) and cgn is MeshInstance3D:
						(cgn as MeshInstance3D).material_override = c_mat

func _tile_center(p: Vector2i) -> Vector2:
	return Vector2((float(p.x) + 0.5) * TILE_SIZE, (float(p.y) + 0.5) * TILE_SIZE)
