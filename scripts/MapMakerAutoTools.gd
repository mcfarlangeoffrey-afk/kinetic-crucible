extends RefCounted
class_name MapMakerAutoTools

## Kinetic Crucible — Deterministic Exploit Auto-Fixer (21 Penalty IDs),
## Protected Mask Builder, Auto-Dress & Light, Auto-Escalate & Wave Phase Snapper.

const Schema = preload("res://scripts/MapSchema.gd")
const DioramaLib = preload("res://scripts/DioramaLibrary.gd")

const DIRS_4: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]

const AUTOFIXABLE_IDS: Array[String] = [
	"unfair_crumble",
	"unfair_platform_timing",
	"theme_landmark_clash",
	"stratum_anachronism",
	"dead_wall_stub",
	"floating_door",
	"floating_gate",
	"redundant_or_dead_door",
	"door_on_ramp_seam",
	"dead_prism_alignment",
	"freebie_spam",
	"blind_spawn_closet",
	"crossing_redundancy",
	"scenic_obstacle_overlap",
	"hazard_baked_patrol",
	"idle_auto_ignition",
	"occluded_interactable",
	"disconnected_plumbing",
	"boxy_flat_layout",
	"prop_patrol_overlap",
	"prop_scenic_overlap",
]

const SOLID_PROP_KINDS: Array[String] = [
	"OIL_CASK",
	"BOULDER",
	"CRUMBLING_PILLAR",
	"PRISM",
	"FORGE_ANVIL",
	"SHRINE",
	"BRAZIER",
]

const NUDGE_OFFSETS_2: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
	Vector2i(1, 1),
	Vector2i(-1, 1),
	Vector2i(1, -1),
	Vector2i(-1, -1),
	Vector2i(2, 0),
	Vector2i(-2, 0),
	Vector2i(0, 2),
	Vector2i(0, -2),
]

const SOLID_SCENIC_KINDS: Array[String] = [
	"SCENIC_WATERFALL",
	"MOLTEN_CASCADE",
	"BLAST_FURNACE",
	"BELLOWS_RIG",
	"FOUNDRY_WHEEL",
	"CRUCIBLE_CAULDRON",
	"WARRIOR_STATUE",
	"COLOSSUS_MOLD",
	"GANTRY_CRANE",
	"WARPLATE_STAGING",
	"DERAILED_CART",
	"SABOTEUR_WORKBENCH",
]

const PERIODIC_OBSTACLE_KINDS: Array[String] = [
	"FLAME_VENT",
	"SHOCK_COIL",
	"FORGE_PISTON",
	"SAW_TRACK",
	"DRAWBRIDGE",
	"WINCH_GATE",
	"RAIL_SHUTTLE",
	"FORGE_HOIST",
]

const LANE_OBSTACLE_KINDS: Array[String] = [
	"FLAME_VENT",
	"SHOCK_COIL",
	"SAW_TRACK",
	"RAIL_SHUTTLE",
	"BELLOWS_DAMPER",
	"SLAG_SLUICE",
]

# ------------------------------------------------------------------------------
# Shared Helpers
# ------------------------------------------------------------------------------

static func _in_playable(p: Vector2i, mw: int, mh: int) -> bool:
	return p.x >= 2 and p.y >= 2 and p.x <= mw - 3 and p.y <= mh - 3

static func _in_inner(p: Vector2i, mw: int, mh: int) -> bool:
	return p.x >= 1 and p.y >= 1 and p.x <= mw - 2 and p.y <= mh - 2

static func _is_solid_floor(doc: Dictionary, p: Vector2i) -> bool:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	if not _in_inner(p, mw, mh):
		return false
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	return not walls.has(p) and not chasms.has(p)

static func _ensure_containers(doc: Dictionary) -> void:
	for dk in ["walls", "chasms", "wooden_bridges", "doors", "elevation", "ramps", "weak_ledges", "wall_hazards", "carpets", "floor_grates", "surfaces", "liquid_volume", "air_gases_init", "difficulty_conditions"]:
		if not doc.has(dk) or not (doc[dk] is Dictionary):
			doc[dk] = {}
	for ak in ["chandeliers", "traps", "obstacles", "props", "monsters", "floor_scars", "decor_props", "clerestory_spots", "scenic_landmarks", "room_meta", "accident_challenges", "waterfall_flumes"]:
		if not doc.has(ak) or not (doc[ak] is Array):
			doc[ak] = []

static func _snapshot_reach(doc: Dictionary) -> Dictionary:
	return {
		"r1": Schema._can_reach_exit(doc, 1, true, true),
		"r2": Schema._can_reach_exit(doc, 2, true, true),
		"r3": Schema._can_reach_exit(doc, 3, true, true),
		"nb1": Schema._can_reach_exit(doc, 1, false, true),
	}

static func _preserves_reach(doc: Dictionary, snap: Dictionary) -> bool:
	var pp: Vector2i = doc.get("player_pos", Vector2i(-1, -1))
	var sp: Vector2i = doc.get("stairs_pos", Vector2i(-1, -1))
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	if walls.has(pp) or chasms.has(pp) or walls.has(sp) or chasms.has(sp):
		return false
	if bool(snap["r1"]) and not Schema._can_reach_exit(doc, 1, true, true):
		return false
	if bool(snap["r2"]) and not Schema._can_reach_exit(doc, 2, true, true):
		return false
	if bool(snap["r3"]) and not Schema._can_reach_exit(doc, 3, true, true):
		return false
	if bool(snap["nb1"]) and not Schema._can_reach_exit(doc, 1, false, true):
		return false
	return true

static func _build_gate_door_set(doc: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for dp in (doc.get("doors", {}) as Dictionary).keys():
		out[dp] = true
	for ob_raw in doc.get("obstacles", []):
		var ob: Dictionary = ob_raw as Dictionary
		if str(ob.get("kind", "")) in ["WINCH_GATE", "SLAG_SEALED_GATE"]:
			out[ob.get("pos", Vector2i(-1, -1))] = true
	return out

static func _add_dirty(dirty: Array[Vector2i], seen: Dictionary, p: Vector2i) -> void:
	if not seen.has(p):
		seen[p] = true
		dirty.append(p)

static func _collect_entity_tiles(doc: Dictionary) -> Dictionary:
	var occ: Dictionary = {}
	occ[doc.get("player_pos", Vector2i(-1, -1))] = true
	occ[doc.get("stairs_pos", Vector2i(-1, -1))] = true
	var ep: Vector2i = doc.get("entry_pos", Vector2i(-1, -1))
	if ep != Vector2i(-1, -1):
		occ[ep] = true
	for raw in doc.get("monsters", []):
		var m: Dictionary = raw as Dictionary
		occ[m.get("pos", Vector2i(-1, -1))] = true
		for wp in m.get("patrol_pts", []):
			occ[wp as Vector2i] = true
	for raw in doc.get("props", []):
		occ[(raw as Dictionary).get("pos", Vector2i(-1, -1))] = true
	for raw in doc.get("obstacles", []):
		var ob: Dictionary = raw as Dictionary
		occ[ob.get("pos", Vector2i(-1, -1))] = true
		var sw: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
		if sw != Vector2i(-1, -1):
			occ[sw] = true
	for raw in doc.get("traps", []):
		occ[(raw as Dictionary).get("pos", Vector2i(-1, -1))] = true
	for raw in doc.get("chandeliers", []):
		var ch: Dictionary = raw as Dictionary
		occ[ch.get("pos", Vector2i(-1, -1))] = true
		occ[ch.get("winch_pos", Vector2i(-1, -1))] = true
	return occ

static func _unique_id(doc: Dictionary, prefix: String, seed_n: int) -> String:
	var used: Dictionary = {}
	for ak in ["obstacles", "props", "monsters", "chandeliers"]:
		for raw in doc.get(ak, []):
			used[str((raw as Dictionary).get("id", ""))] = true
	var n: int = seed_n
	var cand: String = "auto_%s_%d" % [prefix, n]
	while used.has(cand):
		n += 1
		cand = "auto_%s_%d" % [prefix, n]
	return cand

# ------------------------------------------------------------------------------
# 1. Deterministic Exploit Auto-Fixer (21 Penalty IDs)
# ------------------------------------------------------------------------------

static func can_autofix(penalty_id: String) -> bool:
	return AUTOFIXABLE_IDS.has(penalty_id)

static func apply_autofix(doc: Dictionary, penalty: Dictionary) -> Dictionary:
	_ensure_containers(doc)
	var pid: String = str(penalty.get("id", ""))
	var raw_pos: Variant = penalty.get("pos", Vector2i(-1, -1))
	var pen_pos: Vector2i = raw_pos as Vector2i if raw_pos is Vector2i else Vector2i(-1, -1)
	var empty_dirty: Array[Vector2i] = []

	match pid:
		"unfair_crumble":
			return _fix_unfair_crumble(doc, pen_pos)
		"unfair_platform_timing":
			return _fix_unfair_platform_timing(doc, pen_pos)
		"theme_landmark_clash":
			return _fix_theme_landmark_clash(doc)
		"stratum_anachronism":
			return _fix_stratum_anachronism(doc)
		"dead_wall_stub":
			return _fix_dead_wall_stub(doc, pen_pos)
		"floating_door":
			return _fix_floating_choke(doc, pen_pos, false)
		"floating_gate":
			return _fix_floating_choke(doc, pen_pos, true)
		"redundant_or_dead_door":
			return _fix_redundant_or_dead_door(doc, pen_pos)
		"door_on_ramp_seam":
			return _fix_door_on_ramp_seam(doc, pen_pos)
		"dead_prism_alignment":
			return _fix_dead_prism_alignment(doc, pen_pos)
		"freebie_spam":
			return _fix_freebie_spam(doc)
		"blind_spawn_closet":
			return _fix_blind_spawn_closet(doc)
		"crossing_redundancy":
			return _fix_crossing_redundancy(doc, pen_pos)
		"scenic_obstacle_overlap":
			return _fix_scenic_obstacle_overlap(doc, pen_pos)
		"hazard_baked_patrol":
			return _fix_hazard_baked_patrol(doc, pen_pos)
		"idle_auto_ignition":
			return _fix_idle_auto_ignition(doc, pen_pos)
		"occluded_interactable":
			return _fix_occluded_interactable(doc, pen_pos)
		"disconnected_plumbing":
			return _fix_disconnected_plumbing(doc, pen_pos)
		"boxy_flat_layout":
			return _fix_boxy_flat_layout(doc)
		"prop_patrol_overlap":
			return _fix_prop_patrol_overlap(doc, pen_pos)
		"prop_scenic_overlap":
			return _fix_prop_scenic_overlap(doc, pen_pos)
		_:
			return {"ok": false, "msg": "Penalty '%s' has no deterministic auto-fix." % pid, "dirty_tiles": empty_dirty, "tier": 3}

static func _fix_unfair_crumble(doc: Dictionary, pen_pos: Vector2i) -> Dictionary:
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}
	var fixed: int = 0
	for raw in doc["obstacles"]:
		var ob: Dictionary = raw as Dictionary
		if str(ob.get("kind", "")) != "CRUMBLING_SLAB":
			continue
		var max_d: int = clampi(int(ob.get("max_diff", 3)), 1, 3)
		var crm_mult: float = float(Schema.get_difficulty_cfg(max_d).get("crumble_time_mult", 1.0))
		var cur_act: float = float(ob.get("active_dur", 0.62))
		var op: Vector2i = ob.get("pos", Vector2i(-1, -1))
		if cur_act * crm_mult < 0.50 or (op == pen_pos and cur_act < 0.85):
			ob["active_dur"] = maxf(0.85, cur_act)
			ob["period"] = maxf(2.5, float(ob.get("period", 5.5)))
			_add_dirty(dirty, seen, op)
			fixed += 1
	if fixed > 0:
		return {"ok": true, "msg": "Raised %d Crumbling Slab timer(s) to >= 0.85s (Apex-safe >= 0.52s)." % fixed, "dirty_tiles": dirty, "tier": 3}
	return {"ok": false, "msg": "No unfair Crumbling Slabs found.", "dirty_tiles": dirty, "tier": 3}

static func _fix_unfair_platform_timing(doc: Dictionary, pen_pos: Vector2i) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var elev: Dictionary = doc["elevation"]
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}
	var fixed: int = 0

	var ensure_pad := func(p: Vector2i, fallback_e: int) -> bool:
		if not _in_playable(p, mw, mh):
			return false
		if walls.has(p):
			return false
		if chasms.has(p):
			chasms.erase(p)
			elev[p] = clampi(maxi(1, fallback_e), 1, 4)
			_add_dirty(dirty, seen, p)
			return true
		return false

	for raw in doc["obstacles"]:
		var ob: Dictionary = raw as Dictionary
		var ok: String = str(ob.get("kind", ""))
		var op: Vector2i = ob.get("pos", Vector2i(-1, -1))
		var base_e: int = maxi(1, int(elev.get(op, 1)))
		var changed: bool = false

		if ok == "SAW_TRACK":
			var lane: Array[Vector2i] = Schema._trace_obs_lane_static(doc, ob)
			var spans_chasm: bool = false
			for lp in lane:
				if chasms.has(lp):
					spans_chasm = true
					break
			if spans_chasm or op == pen_pos:
				var cur_p: float = float(ob.get("period", 3.2))
				if cur_p < 2.9:
					ob["period"] = 2.9
					changed = true
				if lane.size() >= 2:
					if ensure_pad.call(lane[0], base_e):
						changed = true
					if ensure_pad.call(lane[lane.size() - 1], base_e):
						changed = true
		elif ok == "RAIL_SHUTTLE":
			var cur_a: float = float(ob.get("active_dur", 0.95))
			if cur_a < 0.90:
				ob["active_dur"] = 0.90
				cur_a = 0.90
				changed = true
			var min_p: float = maxf(2.5, cur_a * 2.5)
			if float(ob.get("period", 5.0)) < min_p:
				ob["period"] = min_p
				changed = true
			var lane_r: Array[Vector2i] = Schema._trace_obs_lane_static(doc, ob)
			if lane_r.size() >= 2:
				for end_p in [lane_r[0], lane_r[lane_r.size() - 1]]:
					var has_land: bool = _is_solid_floor(doc, end_p)
					if not has_land:
						for d4 in DIRS_4:
							if _is_solid_floor(doc, end_p + d4):
								has_land = true
								break
					if not has_land and ensure_pad.call(end_p, base_e):
						changed = true
		elif ok == "FORGE_HOIST":
			var cur_ah: float = float(ob.get("active_dur", 1.0))
			if cur_ah < 0.90:
				ob["active_dur"] = 0.90
				cur_ah = 0.90
				changed = true
			var min_ph: float = maxf(2.5, cur_ah * 2.5)
			if float(ob.get("period", 5.0)) < min_ph:
				ob["period"] = min_ph
				changed = true
			var adj_cnt: int = 0
			for d4 in DIRS_4:
				if _is_solid_floor(doc, op + d4):
					adj_cnt += 1
			if adj_cnt < 2:
				for d4 in DIRS_4:
					if adj_cnt >= 2:
						break
					var nb: Vector2i = op + d4
					if chasms.has(nb) and ensure_pad.call(nb, base_e):
						adj_cnt += 1
						changed = true
			if adj_cnt < 2:
				for d4 in DIRS_4:
					if adj_cnt >= 2:
						break
					var nb2: Vector2i = op + d4
					if _in_playable(nb2, mw, mh) and walls.has(nb2) and str(walls[nb2]) in ["SOLID_STONE", "CRACKED_WALL"]:
						walls.erase(nb2)
						elev[nb2] = base_e
						_add_dirty(dirty, seen, nb2)
						adj_cnt += 1
						changed = true

		if changed:
			_add_dirty(dirty, seen, op)
			fixed += 1

	if fixed > 0:
		return {"ok": true, "msg": "Repaired timing/landings on %d moving platform(s) (Apex-fair)." % fixed, "dirty_tiles": dirty, "tier": 3}
	return {"ok": false, "msg": "No unfair moving platforms found.", "dirty_tiles": dirty, "tier": 3}

static func _fix_theme_landmark_clash(doc: Dictionary) -> Dictionary:
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}
	var depth: int = int(doc.get("biome_depth", 1))
	if depth < 13:
		return {"ok": false, "msg": "No Ch. V-VI theme clash at depth %d." % depth, "dirty_tiles": dirty, "tier": 3}
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var traps: Array = doc["traps"]
	var grates: Dictionary = doc["floor_grates"]
	var fixed_c: int = 0
	for i in range(traps.size() - 1, -1, -1):
		var tr: Dictionary = traps[i] as Dictionary
		if str(tr.get("kind", "")) == "CALTROPS":
			var tp: Vector2i = tr.get("pos", Vector2i(-1, -1))
			traps.remove_at(i)
			if _in_playable(tp, mw, mh) and _is_solid_floor(doc, tp):
				grates[tp] = {"steam": true}
			_add_dirty(dirty, seen, tp)
			fixed_c += 1
	var scenics: Array = doc["scenic_landmarks"]
	var fixed_r: int = 0
	for raw in scenics:
		var sl: Dictionary = raw as Dictionary
		if str(sl.get("kind", "")) == "ROSE_WINDOW":
			sl["kind"] = "INGOT_STACK" if (fixed_r % 2 == 0) else "WARPLATE_STAGING"
			sl["color_kind"] = "GOLD"
			_add_dirty(dirty, seen, sl.get("pos", Vector2i(-1, -1)) as Vector2i)
			fixed_r += 1
	if fixed_c + fixed_r > 0:
		return {"ok": true, "msg": "Replaced %d Caltrops with steam grates and swapped %d Rose Window(s) to foundry landmarks." % [fixed_c, fixed_r], "dirty_tiles": dirty, "tier": 3}
	return {"ok": false, "msg": "No theme/landmark clashes found.", "dirty_tiles": dirty, "tier": 3}

static func _pick_native_equiv(doc: Dictionary, ob: Dictionary, depth: int) -> String:
	var ok: String = str(ob.get("kind", ""))
	var op: Vector2i = ob.get("pos", Vector2i(-1, -1))
	var chasms: Dictionary = doc["chasms"]
	var walls: Dictionary = doc["walls"]
	var lane: Array[Vector2i] = Schema._trace_obs_lane_static(doc, ob)
	var spans_chasm: bool = false
	for lp in lane:
		if chasms.has(lp):
			spans_chasm = true
			break
	var is_ok := func(cand_k: String) -> bool:
		return Schema.is_obstacle_native_to_chapter(cand_k, depth) != "ANACHRONISTIC"

	var candidates: Array[String] = []
	match ok:
		"SAW_TRACK":
			if spans_chasm:
				candidates = ["RAIL_SHUTTLE"]
			else:
				candidates = ["FLAME_VENT", "SHOCK_COIL"]
		"FLAME_VENT":
			candidates = ["SHOCK_COIL"]
		"SHOCK_COIL":
			candidates = ["FLAME_VENT"]
		"FORGE_PISTON":
			candidates = ["FLAME_VENT", "SHOCK_COIL"]
		"SLAG_SEALED_GATE":
			var gd: Dictionary = _build_gate_door_set(doc)
			if Schema._is_choke_framed(walls, chasms, gd, op):
				candidates = ["WINCH_GATE"]
		"DRAWBRIDGE":
			if spans_chasm or _has_adj_chasm(chasms, op):
				candidates = ["CRUMBLING_SLAB"]
		_:
			candidates = []

	for ck in candidates:
		if not is_ok.call(ck):
			continue
		if ck in LANE_OBSTACLE_KINDS:
			var test_ob: Dictionary = ob.duplicate(true)
			test_ob["kind"] = ck
			var odef: Dictionary = Schema.get_obstacle_def(ck)
			test_ob["length"] = maxi(2, int(test_ob.get("length", odef["default_length"])))
			var tl: Array[Vector2i] = Schema._trace_obs_lane_static(doc, test_ob)
			if tl.size() < 2:
				continue
			if ck == "RAIL_SHUTTLE":
				if not _is_solid_floor(doc, tl[0]) or not _is_solid_floor(doc, tl[tl.size() - 1]):
					continue
		return ck
	return ""

static func _has_adj_chasm(chasms: Dictionary, p: Vector2i) -> bool:
	for d4 in DIRS_4:
		if chasms.has(p + d4):
			return true
	return false

static func _fix_stratum_anachronism(doc: Dictionary) -> Dictionary:
	var depth: int = clampi(int(doc.get("biome_depth", 1)), 1, 18)
	var obs: Array = doc["obstacles"]
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}
	var swapped: int = 0
	var removed: int = 0

	for i in range(obs.size() - 1, -1, -1):
		var ob: Dictionary = obs[i] as Dictionary
		var ok: String = str(ob.get("kind", ""))
		if Schema.is_obstacle_native_to_chapter(ok, depth) != "ANACHRONISTIC":
			continue
		var op: Vector2i = ob.get("pos", Vector2i(-1, -1))
		var snap: Dictionary = _snapshot_reach(doc)
		var equiv: String = _pick_native_equiv(doc, ob, depth)
		if equiv != "":
			var backup: Dictionary = ob.duplicate(true)
			var odef: Dictionary = Schema.get_obstacle_def(equiv)
			ob["kind"] = equiv
			ob["damage"] = int(odef["default_damage"])
			ob["period"] = float(odef["default_period"])
			ob["active_dur"] = float(odef["default_active"])
			if equiv == "RAIL_SHUTTLE":
				ob["length"] = clampi(int(backup.get("length", 5)), 2, 8)
				ob["active_dur"] = maxf(0.95, float(ob["active_dur"]))
				ob["period"] = maxf(5.0, float(ob["period"]))
			elif equiv == "CRUMBLING_SLAB":
				ob["active_dur"] = maxf(0.85, float(ob["active_dur"]))
			elif equiv in ["FLAME_VENT", "SHOCK_COIL"]:
				ob["length"] = clampi(int(odef["default_length"]), 2, 8)
			if _preserves_reach(doc, snap):
				_add_dirty(dirty, seen, op)
				swapped += 1
				continue
			else:
				obs[i] = backup
		# Remove cleanly if no safe equivalent (and preserves reachability)
		var removed_ob: Dictionary = obs[i] as Dictionary
		obs.remove_at(i)
		if _preserves_reach(doc, snap):
			_add_dirty(dirty, seen, op)
			removed += 1
		else:
			# Last resort for chasm-spanning bridge/saw needed for reachability: swap to RAIL_SHUTTLE + pad endpoints
			obs.insert(i, removed_ob)
			var odef_rs: Dictionary = Schema.get_obstacle_def("RAIL_SHUTTLE")
			removed_ob["kind"] = "RAIL_SHUTTLE"
			removed_ob["period"] = maxf(5.0, float(odef_rs["default_period"]))
			removed_ob["active_dur"] = 0.95
			removed_ob["damage"] = 0
			_fix_unfair_platform_timing(doc, op)
			_add_dirty(dirty, seen, op)
			swapped += 1

	if swapped + removed > 0:
		return {"ok": true, "msg": "Resolved stratum anachronisms: %d swapped to native equivalent, %d removed." % [swapped, removed], "dirty_tiles": dirty, "tier": 3}
	return {"ok": false, "msg": "No out-of-stratum obstacles found.", "dirty_tiles": dirty, "tier": 3}

static func _fix_dead_wall_stub(doc: Dictionary, pen_pos: Vector2i) -> Dictionary:
	var obs: Array = doc["obstacles"]
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}
	var fixed: int = 0
	var snap: Dictionary = _snapshot_reach(doc)

	for i in range(obs.size() - 1, -1, -1):
		var ob: Dictionary = obs[i] as Dictionary
		var ok: String = str(ob.get("kind", ""))
		if not (ok in LANE_OBSTACLE_KINDS):
			continue
		var cur_lane: Array[Vector2i] = Schema._trace_obs_lane_static(doc, ob)
		if cur_lane.size() >= 2:
			continue
		var op: Vector2i = ob.get("pos", Vector2i(-1, -1))
		if pen_pos != Vector2i(-1, -1) and op != pen_pos and fixed > 0:
			continue
		var desired_len: int = clampi(maxi(2, int(ob.get("length", 3))), 2, 8)
		var best_dir := Vector2i.ZERO
		var best_len: int = 1
		var orig_dir: Vector2i = ob.get("dir", Vector2i(1, 0))
		var orig_len: int = int(ob.get("length", 3))
		ob["length"] = desired_len
		for d4 in DIRS_4:
			ob["dir"] = d4
			var tl: Array[Vector2i] = Schema._trace_obs_lane_static(doc, ob)
			if tl.size() > best_len:
				best_len = tl.size()
				best_dir = d4
		if best_len >= 2:
			ob["dir"] = best_dir
			ob["length"] = mini(desired_len, best_len)
			if _preserves_reach(doc, snap):
				_add_dirty(dirty, seen, op)
				fixed += 1
			else:
				ob["dir"] = orig_dir
				ob["length"] = orig_len
		else:
			ob["dir"] = orig_dir
			ob["length"] = orig_len
			obs.remove_at(i)
			if _preserves_reach(doc, snap):
				_add_dirty(dirty, seen, op)
				fixed += 1
			else:
				obs.insert(i, ob)

	if fixed > 0:
		return {"ok": true, "msg": "Repaired %d dead-wall obstacle stub(s)." % fixed, "dirty_tiles": dirty, "tier": 3}
	return {"ok": false, "msg": "No dead-wall obstacle stubs could be repaired safely.", "dirty_tiles": dirty, "tier": 3}

static func _fix_floating_choke(doc: Dictionary, pen_pos: Vector2i, is_gate: bool) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var doors: Dictionary = doc["doors"]
	var ramps: Dictionary = doc["ramps"]
	var carpets: Dictionary = doc["carpets"]
	var grates: Dictionary = doc["floor_grates"]
	var gd_set: Dictionary = _build_gate_door_set(doc)
	var occ: Dictionary = _collect_entity_tiles(doc)
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}

	var target := Vector2i(-1, -1)
	if is_gate:
		for raw in doc["obstacles"]:
			var ob: Dictionary = raw as Dictionary
			if str(ob.get("kind", "")) == "WINCH_GATE":
				var op: Vector2i = ob.get("pos", Vector2i(-1, -1))
				if not Schema._is_choke_framed(walls, chasms, gd_set, op):
					if op == pen_pos:
						target = op
						break
					if target == Vector2i(-1, -1):
						target = op
	else:
		if doors.has(pen_pos) and not Schema._is_choke_framed(walls, chasms, gd_set, pen_pos):
			target = pen_pos
		else:
			for dp_k in doors.keys():
				var dpv: Vector2i = dp_k as Vector2i
				if not Schema._is_choke_framed(walls, chasms, gd_set, dpv):
					target = dpv
					break

	if target == Vector2i(-1, -1):
		return {"ok": false, "msg": "No floating %s found." % ("Winch Gate" if is_gate else "Door"), "dirty_tiles": dirty, "tier": 1}

	var is_frame_solid := func(q: Vector2i) -> bool:
		return walls.has(q) or chasms.has(q) or gd_set.has(q)

	var pairs: Array = [
		{"flanks": [target + Vector2i(0, -1), target + Vector2i(0, 1)], "pass": [target + Vector2i(-1, 0), target + Vector2i(1, 0)], "label": "N+S"},
		{"flanks": [target + Vector2i(-1, 0), target + Vector2i(1, 0)], "pass": [target + Vector2i(0, -1), target + Vector2i(0, 1)], "label": "E+W"},
	]
	var snap: Dictionary = _snapshot_reach(doc)
	var best_pair: Dictionary = {}
	var best_score: int = -9999

	for pair_raw in pairs:
		var pair: Dictionary = pair_raw as Dictionary
		var flanks: Array = pair["flanks"]
		var pass_s: Array = pair["pass"]
		var to_add: Array[Vector2i] = []
		var valid: bool = true
		var sc: int = 0
		for fl_raw in flanks:
			var fl: Vector2i = fl_raw as Vector2i
			if is_frame_solid.call(fl):
				sc += 4
				continue
			if not _in_playable(fl, mw, mh):
				valid = false
				break
			if occ.has(fl) or ramps.has(fl) or doors.has(fl):
				valid = false
				break
			to_add.append(fl)
			sc -= 1
		if not valid:
			continue
		var pa: Vector2i = pass_s[0] as Vector2i
		var pb: Vector2i = pass_s[1] as Vector2i
		if _is_solid_floor(doc, pa) and _is_solid_floor(doc, pb):
			sc += 6
		for ap in to_add:
			walls[ap] = "SOLID_STONE"
		var reach_ok: bool = _preserves_reach(doc, snap)
		for ap in to_add:
			walls.erase(ap)
		if reach_ok and sc > best_score:
			best_score = sc
			best_pair = {"to_add": to_add, "label": str(pair["label"])}

	if best_pair.is_empty():
		return {"ok": false, "msg": "Cannot frame %s at %s without blocking entities or exit reachability." % ["Winch Gate" if is_gate else "Door", str(target)], "dirty_tiles": dirty, "tier": 1}

	var added_list: Array = best_pair["to_add"]
	for ap_raw in added_list:
		var ap: Vector2i = ap_raw as Vector2i
		walls[ap] = "SOLID_STONE"
		carpets.erase(ap)
		grates.erase(ap)
		_add_dirty(dirty, seen, ap)
	_add_dirty(dirty, seen, target)
	return {"ok": true, "msg": "Framed %s at %s on %s flanks (%d stone wall tile(s))." % ["Winch Gate" if is_gate else "Door", str(target), str(best_pair["label"]), added_list.size()], "dirty_tiles": dirty, "tier": 1}

static func _is_door_redundant_or_dead(doc: Dictionary, dp: Vector2i) -> bool:
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var ew_pass: bool = (not walls.has(dp + Vector2i(-1, 0)) and not chasms.has(dp + Vector2i(-1, 0)) and not walls.has(dp + Vector2i(1, 0)) and not chasms.has(dp + Vector2i(1, 0)))
	var ns_pass: bool = (not walls.has(dp + Vector2i(0, -1)) and not chasms.has(dp + Vector2i(0, -1)) and not walls.has(dp + Vector2i(0, 1)) and not chasms.has(dp + Vector2i(0, 1)))
	if not ew_pass and not ns_pass:
		return true
	var side_a: Vector2i = (dp + Vector2i(-1, 0)) if ew_pass else (dp + Vector2i(0, -1))
	var side_b: Vector2i = (dp + Vector2i(1, 0)) if ew_pass else (dp + Vector2i(0, 1))
	var det: Array[Vector2i] = Schema._bfs_point_to_point(doc, 1, side_a, side_b, {dp: true}, false)
	return not det.is_empty() and det.size() <= 9

static func _is_portcullis_bricked(doc: Dictionary, gp: Vector2i) -> bool:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var open_sides: int = 0
	var has_vista: bool = false
	for d4 in DIRS_4:
		var nb: Vector2i = gp + d4
		if _in_inner(nb, mw, mh) and not walls.has(nb):
			open_sides += 1
			if chasms.has(nb):
				has_vista = true
	return open_sides <= 1 and not has_vista

static func _fix_redundant_or_dead_door(doc: Dictionary, pen_pos: Vector2i) -> Dictionary:
	var doors: Dictionary = doc["doors"]
	var walls: Dictionary = doc["walls"]
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}

	if doors.has(pen_pos) and _is_door_redundant_or_dead(doc, pen_pos):
		doors.erase(pen_pos)
		_add_dirty(dirty, seen, pen_pos)
		return {"ok": true, "msg": "Removed redundant/dead-end door at %s." % str(pen_pos), "dirty_tiles": dirty, "tier": 3}
	if str(walls.get(pen_pos, "")) == "PORTCULLIS_GATE" and _is_portcullis_bricked(doc, pen_pos):
		walls[pen_pos] = "SOLID_STONE"
		_add_dirty(dirty, seen, pen_pos)
		return {"ok": true, "msg": "Converted bricked-up Portcullis at %s to solid stone." % str(pen_pos), "dirty_tiles": dirty, "tier": 1}

	for dp_k in doors.keys():
		var dpv: Vector2i = dp_k as Vector2i
		if _is_door_redundant_or_dead(doc, dpv):
			doors.erase(dpv)
			_add_dirty(dirty, seen, dpv)
			return {"ok": true, "msg": "Removed redundant/dead-end door at %s." % str(dpv), "dirty_tiles": dirty, "tier": 3}
	for wp_k in walls.keys():
		if str(walls[wp_k]) == "PORTCULLIS_GATE":
			var wpv: Vector2i = wp_k as Vector2i
			if _is_portcullis_bricked(doc, wpv):
				walls[wpv] = "SOLID_STONE"
				_add_dirty(dirty, seen, wpv)
				return {"ok": true, "msg": "Converted bricked-up Portcullis at %s to solid stone." % str(wpv), "dirty_tiles": dirty, "tier": 1}

	return {"ok": false, "msg": "No redundant/dead-end doors or bricked-up portcullises found.", "dirty_tiles": dirty, "tier": 3}

static func _touches_ramp_axis(ramps: Dictionary, p: Vector2i) -> bool:
	for rp_k in ramps.keys():
		var rpv: Vector2i = rp_k as Vector2i
		var rdir: Vector2i = ramps[rpv] as Vector2i
		if p == rpv or p == rpv + rdir or p == rpv - rdir:
			return true
	return false

static func _fix_door_on_ramp_seam(doc: Dictionary, pen_pos: Vector2i) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var doors: Dictionary = doc["doors"]
	var ramps: Dictionary = doc["ramps"]
	var elev: Dictionary = doc["elevation"]
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}

	var target_dp := Vector2i(-1, -1)
	var target_rp := Vector2i(-1, -1)
	for dp_k in doors.keys():
		var dpv: Vector2i = dp_k as Vector2i
		for rp_k in ramps.keys():
			var rpv: Vector2i = rp_k as Vector2i
			var rdir: Vector2i = ramps[rpv] as Vector2i
			if dpv == rpv + rdir or dpv == rpv - rdir:
				if dpv == pen_pos:
					target_dp = dpv
					target_rp = rpv
					break
				if target_dp == Vector2i(-1, -1):
					target_dp = dpv
					target_rp = rpv
		if target_dp == pen_pos and target_dp != Vector2i(-1, -1):
			break

	if target_dp == Vector2i(-1, -1):
		return {"ok": false, "msg": "No door-on-ramp seam found.", "dirty_tiles": dirty, "tier": 3}

	var door_data: Dictionary = (doors[target_dp] as Dictionary).duplicate(true)
	var ramp_dir: Vector2i = ramps[target_rp] as Vector2i
	var away_dir: Vector2i = target_dp - target_rp
	var gd_set: Dictionary = _build_gate_door_set(doc)
	gd_set.erase(target_dp)
	var snap: Dictionary = _snapshot_reach(doc)

	# Strategy 1: Shift door 1 tile away from the ramp onto a flat framed tile
	var dp_new: Vector2i = target_dp + away_dir
	if _in_playable(dp_new, mw, mh) and _is_solid_floor(doc, dp_new) and not doors.has(dp_new) and not _touches_ramp_axis(ramps, dp_new) and Schema._is_choke_framed(walls, chasms, gd_set, dp_new):
		doors.erase(target_dp)
		doors[dp_new] = door_data
		if _preserves_reach(doc, snap):
			_add_dirty(dirty, seen, target_dp)
			_add_dirty(dirty, seen, dp_new)
			return {"ok": true, "msg": "Shifted door from %s to flat framed tile %s." % [str(target_dp), str(dp_new)], "dirty_tiles": dirty, "tier": 3}
		doors.erase(dp_new)
		doors[target_dp] = door_data

	# Strategy 2: Shift ramp 1 tile away from the door, turning target_rp into a flat threshold
	var rp_new: Vector2i = target_rp - away_dir
	var door_e: int = int(elev.get(target_dp, 1))
	var old_rp_e: int = int(elev.get(target_rp, 1))
	var old_rn_e: int = int(elev.get(rp_new, 1))
	var rn_hits_door: bool = doors.has(rp_new) or doors.has(rp_new + ramp_dir) or doors.has(rp_new - ramp_dir)
	if _in_playable(rp_new, mw, mh) and _is_solid_floor(doc, rp_new) and not ramps.has(rp_new) and not rn_hits_door:
		ramps.erase(target_rp)
		ramps[rp_new] = ramp_dir
		elev[target_rp] = door_e
		var hi_e: int = int(elev.get(rp_new - ramp_dir, door_e))
		var lo_e: int = int(elev.get(rp_new + ramp_dir, door_e))
		elev[rp_new] = clampi(int((hi_e + lo_e) / 2), 0, 4) if (hi_e - lo_e >= 2) else clampi(mini(hi_e, lo_e), 0, 4)
		if _preserves_reach(doc, snap):
			_add_dirty(dirty, seen, target_rp)
			_add_dirty(dirty, seen, rp_new)
			return {"ok": true, "msg": "Shifted ramp %s -> %s to create a flat threshold at %s." % [str(target_rp), str(rp_new), str(target_dp)], "dirty_tiles": dirty, "tier": 3}
		ramps.erase(rp_new)
		ramps[target_rp] = ramp_dir
		elev[target_rp] = old_rp_e
		elev[rp_new] = old_rn_e

	# Strategy 3: Clear ramp on the door's threshold axis if reachability holds (leveling midpoint if needed)
	ramps.erase(target_rp)
	var hi2: int = int(elev.get(target_rp - ramp_dir, old_rp_e))
	var lo2: int = int(elev.get(target_rp + ramp_dir, old_rp_e))
	if absi(hi2 - lo2) >= 2:
		elev[target_rp] = clampi(int((hi2 + lo2) / 2), 0, 4)
	if _preserves_reach(doc, snap):
		_add_dirty(dirty, seen, target_rp)
		return {"ok": true, "msg": "Cleared threshold ramp at %s flush with door %s." % [str(target_rp), str(target_dp)], "dirty_tiles": dirty, "tier": 3}
	ramps[target_rp] = ramp_dir
	elev[target_rp] = old_rp_e

	# Strategy 4: Remove the door so the ramp stays functional without soft-locking
	doors.erase(target_dp)
	_add_dirty(dirty, seen, target_dp)
	return {"ok": true, "msg": "Removed door at %s blocking required ramp %s." % [str(target_dp), str(target_rp)], "dirty_tiles": dirty, "tier": 3}

static func _choose_prism_orientation(walls: Dictionary, cp: Vector2i, hit_dir: Vector2i) -> String:
	# Mirror '/' (NE/SW): (1,0)->(0,-1), (-1,0)->(0,1), (0,1)->(-1,0), (0,-1)->(1,0)
	# Mirror '\' (SE/NW): (1,0)->(0,1), (-1,0)->(0,-1), (0,1)->(1,0), (0,-1)->(-1,0)
	var perp_a := Vector2i(-hit_dir.y, hit_dir.x)
	var perp_b := Vector2i(hit_dir.y, -hit_dir.x)
	var open_a: bool = not walls.has(cp + perp_a)
	var open_b: bool = not walls.has(cp + perp_b)
	var use_side: Vector2i = perp_a if open_a else (perp_b if open_b else perp_a)
	# Incoming ray traveling from cp + use_side toward cp has direction -use_side
	var in_d: Vector2i = -use_side
	var slash_out := Vector2i(-in_d.y, -in_d.x)
	if slash_out == hit_dir:
		return "NE" if (hit_dir == Vector2i(1, 0) or hit_dir == Vector2i(0, -1)) else "SW"
	return "SE" if (hit_dir == Vector2i(1, 0) or hit_dir == Vector2i(0, 1)) else "NW"

static func _fix_dead_prism_alignment(doc: Dictionary, pen_pos: Vector2i) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var doors: Dictionary = doc["doors"]
	var ramps: Dictionary = doc["ramps"]
	var surfaces: Dictionary = doc["surfaces"]
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}

	var patrol_set: Dictionary = {}
	for m_raw in doc["monsters"]:
		for st_p in Schema._expand_patrol_segment_tiles(m_raw as Dictionary):
			patrol_set[st_p] = true
	var target_props: Dictionary = {}
	for pr_raw in doc["props"]:
		var pr0: Dictionary = pr_raw as Dictionary
		if str(pr0.get("prop_kind", "")) in ["FORGE_ANVIL", "OIL_CASK", "BRAZIER", "CRUMBLING_PILLAR"]:
			target_props[pr0.get("pos", Vector2i(-1, -1))] = true
	for ob_raw in doc["obstacles"]:
		var ob0: Dictionary = ob_raw as Dictionary
		if str(ob0.get("kind", "")) in ["SHOCK_COIL", "FORGE_PISTON", "FLAME_VENT"]:
			target_props[ob0.get("pos", Vector2i(-1, -1))] = true

	var target_pr: Dictionary = {}
	for pr_raw in doc["props"]:
		var pr0: Dictionary = pr_raw as Dictionary
		if str(pr0.get("prop_kind", "")) != "PRISM":
			continue
		var pp0: Vector2i = pr0.get("pos", Vector2i(-1, -1))
		if not Schema._prism_has_cardinal_target(doc, pp0, patrol_set, target_props):
			if pp0 == pen_pos:
				target_pr = pr0
				break
			if target_pr.is_empty():
				target_pr = pr0

	if target_pr.is_empty():
		return {"ok": false, "msg": "No dead-aligned Prism found.", "dirty_tiles": dirty, "tier": 3}

	var old_pos: Vector2i = target_pr.get("pos", Vector2i(-1, -1))
	var occ: Dictionary = _collect_entity_tiles(doc)
	occ.erase(old_pos)

	var cands: Array[Vector2i] = []
	for rad in range(1, 4):
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if maxi(absi(dx), absi(dy)) != rad:
					continue
				var cp: Vector2i = old_pos + Vector2i(dx, dy)
				if not _in_playable(cp, mw, mh) or not _is_solid_floor(doc, cp):
					continue
				if occ.has(cp) or doors.has(cp) or ramps.has(cp):
					continue
				cands.append(cp)

	cands.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - old_pos).length_squared() < (b - old_pos).length_squared())

	for cp in cands:
		if not Schema._prism_has_cardinal_target(doc, cp, patrol_set, target_props):
			continue
		var hit_dir := Vector2i(1, 0)
		for d4 in DIRS_4:
			var found_d: bool = false
			for step in range(1, 15):
				var tp: Vector2i = cp + d4 * step
				if not _in_inner(tp, mw, mh) or walls.has(tp):
					break
				if patrol_set.has(tp) or target_props.has(tp) or str(surfaces.get(tp, "")) in ["WET", "OIL"]:
					hit_dir = d4
					found_d = true
					break
			if found_d:
				break
		target_pr["pos"] = cp
		target_pr["orientation"] = _choose_prism_orientation(walls, cp, hit_dir)
		_add_dirty(dirty, seen, old_pos)
		_add_dirty(dirty, seen, cp)
		return {"ok": true, "msg": "Moved Prism %s -> %s (orientation %s) onto cardinal target line." % [str(old_pos), str(cp), str(target_pr["orientation"])], "dirty_tiles": dirty, "tier": 3}

	return {"ok": false, "msg": "No prism target reachable within 3 tiles of %s." % str(old_pos), "dirty_tiles": dirty, "tier": 3}

static func _fix_freebie_spam(doc: Dictionary) -> Dictionary:
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}
	var props: Array = doc["props"]
	var std_mons: int = 0
	for m_raw in doc["monsters"]:
		if Schema._passes_diff(m_raw as Dictionary, 1):
			std_mons += 1

	var max_shrines := 2
	var max_casks: int = maxi(4, std_mons + 2)
	var shrine_idxs: Array[int] = []
	var cask_idxs: Array[int] = []
	for i in range(props.size()):
		var pk: String = str((props[i] as Dictionary).get("prop_kind", ""))
		if pk == "SHRINE":
			shrine_idxs.append(i)
		elif pk == "OIL_CASK":
			cask_idxs.append(i)

	var to_remove: Array[int] = []
	var trimmed_shrines := 0
	var trimmed_casks := 0
	if shrine_idxs.size() > max_shrines:
		for k in range(max_shrines, shrine_idxs.size()):
			to_remove.append(shrine_idxs[k])
			trimmed_shrines += 1
	if cask_idxs.size() > max_casks:
		# Note: MapSchema.score_map counts ALL OIL_CASK props regardless of max_diff, so remove excess beyond cap
		var excess_c: int = cask_idxs.size() - max_casks
		for k in range(excess_c):
			to_remove.append(cask_idxs[k])
			trimmed_casks += 1

	if to_remove.is_empty():
		return {"ok": false, "msg": "No excess Shrines or Oil Casks to trim.", "dirty_tiles": dirty, "tier": 3}
	to_remove.sort()
	for j in range(to_remove.size() - 1, -1, -1):
		var idx: int = to_remove[j]
		var pr: Dictionary = props[idx] as Dictionary
		_add_dirty(dirty, seen, pr.get("pos", Vector2i(-1, -1)) as Vector2i)
		props.remove_at(idx)
	return {"ok": true, "msg": "Trimmed %d excess Shrine(s) and %d excess Oil Cask(s)." % [trimmed_shrines, trimmed_casks], "dirty_tiles": dirty, "tier": 3}

static func _count_spawn_visibility(doc: Dictionary) -> Vector2i:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var elev: Dictionary = doc["elevation"]
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var se: int = int(elev.get(pp, 1))
	var vis: int = 0
	var lower: int = 0
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			if dx * dx + dy * dy > 36:
				continue
			var tv: Vector2i = pp + Vector2i(dx, dy)
			if not _in_inner(tv, mw, mh) or walls.has(tv):
				continue
			if Schema._has_wall_only_los(walls, pp, tv):
				vis += 1
				if chasms.has(tv) or int(elev.get(tv, 1)) < se:
					lower += 1
	return Vector2i(vis, lower)

static func _would_trigger_spawn_aggro(doc: Dictionary) -> bool:
	var walls: Dictionary = doc["walls"]
	var doors: Dictionary = doc["doors"]
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	for m_raw in doc["monsters"]:
		var mon: Dictionary = m_raw as Dictionary
		if not Schema._passes_diff(mon, 1):
			continue
		var mp: Vector2i = mon.get("pos", Vector2i(-1, -1))
		if (mp - pp).length() <= 6.5 and Schema._has_tile_los(walls, doors, pp, mp):
			return true
	return false

static func _would_unframe_neighbor_choke(doc: Dictionary, wp: Vector2i) -> bool:
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var gd_set: Dictionary = _build_gate_door_set(doc)
	for d4 in DIRS_4:
		var nb: Vector2i = wp + d4
		if gd_set.has(nb) and not Schema._is_choke_framed(walls, chasms, gd_set, nb):
			return true
	return false

static func _fix_blind_spawn_closet(doc: Dictionary) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var elev: Dictionary = doc["elevation"]
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var se: int = int(elev.get(pp, 1))
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}
	var opened: int = 0

	for _step in range(3):
		var base_v: Vector2i = _count_spawn_visibility(doc)
		if base_v.x >= 28 and base_v.y > 0 and opened > 0:
			break
		var best_wp := Vector2i(-1, -1)
		var best_gain: int = 0
		for dy in range(-3, 5):
			for dx in range(-3, 5):
				var wp: Vector2i = pp + Vector2i(dx, dy)
				if not _in_playable(wp, mw, mh) or not walls.has(wp):
					continue
				if not (str(walls[wp]) in ["SOLID_STONE", "CRACKED_WALL"]):
					continue
				var prev_w: String = str(walls[wp])
				walls.erase(wp)
				var safe: bool = not _would_trigger_spawn_aggro(doc) and not _would_unframe_neighbor_choke(doc, wp)
				var nv: Vector2i = _count_spawn_visibility(doc) if safe else base_v
				walls[wp] = prev_w
				if not safe:
					continue
				var gain: int = (nv.x - base_v.x) + (nv.y - base_v.y) * 4
				if dy >= 0:
					gain += 2
				if dx >= 0:
					gain += 2
				if (nv.x > base_v.x or nv.y > base_v.y) and gain > best_gain:
					best_gain = gain
					best_wp = wp
		if best_wp == Vector2i(-1, -1):
			break
		walls.erase(best_wp)
		elev[best_wp] = clampi(se, 0, 4)
		_add_dirty(dirty, seen, best_wp)
		opened += 1

	if opened > 0:
		return {"ok": true, "msg": "Opened %d parapet wall tile(s) near Spawn for an overlook sightline." % opened, "dirty_tiles": dirty, "tier": 1}
	return {"ok": false, "msg": "Could not open Spawn enclosure safely without causing close guard LOS or unframing a door.", "dirty_tiles": dirty, "tier": 1}

static func _fix_crossing_redundancy(doc: Dictionary, pen_pos: Vector2i) -> Dictionary:
	var chasms: Dictionary = doc["chasms"]
	var bridges: Dictionary = doc["wooden_bridges"]
	var elev: Dictionary = doc["elevation"]
	var obstacles: Array = doc["obstacles"]
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}

	# Build chasm + crossing footprint components (mirrors MapSchema.score_map)
	var fp: Dictionary = {}
	for k in chasms.keys():
		fp[k] = true
	for k in bridges.keys():
		fp[k] = true
	for raw in obstacles:
		var ob: Dictionary = raw as Dictionary
		if str(ob.get("kind", "")) in ["CRUMBLING_SLAB", "DRAWBRIDGE"]:
			var op: Vector2i = ob.get("pos", Vector2i(-1, -1))
			if _has_adj_chasm(chasms, op):
				fp[op] = true
	var comp_of: Dictionary = {}
	var next_cid := 0
	for k in fp.keys():
		if comp_of.has(k):
			continue
		var q: Array[Vector2i] = [k as Vector2i]
		comp_of[k] = next_cid
		var hd := 0
		while hd < q.size():
			var cur: Vector2i = q[hd]
			hd += 1
			for d4 in DIRS_4:
				var nb: Vector2i = cur + d4
				if fp.has(nb) and not comp_of.has(nb):
					comp_of[nb] = next_cid
					q.append(nb)
		next_cid += 1

	var comp_cross: Dictionary = {}
	var seen_br: Dictionary = {}
	for k in bridges.keys():
		var bv: Vector2i = k as Vector2i
		if seen_br.has(bv) or not comp_of.has(bv):
			continue
		var bq: Array[Vector2i] = [bv]
		seen_br[bv] = true
		var hd := 0
		while hd < bq.size():
			var cur: Vector2i = bq[hd]
			hd += 1
			for d4 in DIRS_4:
				var nb: Vector2i = cur + d4
				if bridges.has(nb) and not seen_br.has(nb):
					seen_br[nb] = true
					bq.append(nb)
		var cid: int = int(comp_of[bv])
		if not comp_cross.has(cid):
			comp_cross[cid] = []
		(comp_cross[cid] as Array).append({"kind": "WOOD_BRIDGE", "tiles": bq, "anchor": bq[int(bq.size() / 2)]})

	for i in range(obstacles.size()):
		var ob: Dictionary = obstacles[i] as Dictionary
		if not Schema._passes_diff(ob, 1):
			continue
		var ok: String = str(ob.get("kind", ""))
		if ok in ["CRUMBLING_SLAB", "DRAWBRIDGE"]:
			var op: Vector2i = ob.get("pos", Vector2i(-1, -1))
			if comp_of.has(op):
				var cid_o: int = int(comp_of[op])
				if not comp_cross.has(cid_o):
					comp_cross[cid_o] = []
				(comp_cross[cid_o] as Array).append({"kind": ok, "tiles": [op], "anchor": op, "obs_idx": i})
		elif ok in ["SAW_TRACK", "RAIL_SHUTTLE"]:
			var hits: Array[Vector2i] = []
			var cid_m := -1
			for lt in Schema._trace_obs_lane_static(doc, ob):
				if chasms.has(lt) and comp_of.has(lt):
					hits.append(lt)
					cid_m = int(comp_of[lt])
			if cid_m >= 0 and not hits.is_empty():
				if not comp_cross.has(cid_m):
					comp_cross[cid_m] = []
				(comp_cross[cid_m] as Array).append({"kind": ok, "tiles": hits, "anchor": hits[int(hits.size() / 2)], "obs_idx": i})

	var try_remove_bridge_tiles := func(tile_list: Array) -> bool:
		var snap_r1: bool = Schema._can_reach_exit(doc, 1, true, true)
		var snap_r2: bool = Schema._can_reach_exit(doc, 2, true, true)
		var snap_r3: bool = Schema._can_reach_exit(doc, 3, true, true)
		var saved_e: Dictionary = {}
		for t_raw in tile_list:
			var tp: Vector2i = t_raw as Vector2i
			saved_e[tp] = int(elev.get(tp, 1))
			bridges.erase(tp)
			chasms[tp] = true
			elev[tp] = 0
		var ok_r: bool = (not snap_r1 or Schema._can_reach_exit(doc, 1, true, true)) and (not snap_r2 or Schema._can_reach_exit(doc, 2, true, true)) and (not snap_r3 or Schema._can_reach_exit(doc, 3, true, true))
		if ok_r:
			for t_raw in tile_list:
				_add_dirty(dirty, seen, t_raw as Vector2i)
			return true
		for t_raw in tile_list:
			var tp: Vector2i = t_raw as Vector2i
			chasms.erase(tp)
			bridges[tp] = true
			elev[tp] = int(saved_e[tp])
		return false

	# Check A: Static WOOD_BRIDGE within <= 3 Manhattan tiles of a moving SAW_TRACK / RAIL_SHUTTLE
	var pairs_a: Array = []
	for cid_k in comp_cross.keys():
		var xl: Array = comp_cross[cid_k]
		for xa_raw in xl:
			var xa: Dictionary = xa_raw as Dictionary
			if str(xa["kind"]) != "WOOD_BRIDGE":
				continue
			for xb_raw in xl:
				var xb: Dictionary = xb_raw as Dictionary
				if not (str(xb["kind"]) in ["SAW_TRACK", "RAIL_SHUTTLE"]):
					continue
				var near_tiles: Array[Vector2i] = []
				var min_md := 999
				for ta_raw in xa["tiles"]:
					var ta: Vector2i = ta_raw as Vector2i
					var t_md := 999
					for tb_raw in xb["tiles"]:
						var tb: Vector2i = tb_raw as Vector2i
						t_md = mini(t_md, absi(ta.x - tb.x) + absi(ta.y - tb.y))
					min_md = mini(min_md, t_md)
					if t_md <= 3:
						near_tiles.append(ta)
				if min_md <= 3:
					var dist_pen: float = ((xb["anchor"] as Vector2i) - pen_pos).length() if pen_pos != Vector2i(-1, -1) else 0.0
					pairs_a.append({"xa": xa, "xb": xb, "near": near_tiles, "dp": dist_pen})
	pairs_a.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["dp"]) < float(b["dp"]))
	for pa_raw in pairs_a:
		var pa: Dictionary = pa_raw as Dictionary
		var full_tiles: Array = (pa["xa"] as Dictionary)["tiles"]
		if try_remove_bridge_tiles.call(full_tiles):
			return {"ok": true, "msg": "Removed redundant %d-tile wooden bridge beside moving %s." % [full_tiles.size(), str((pa["xb"] as Dictionary)["kind"])], "dirty_tiles": dirty, "tier": 3}
		var near_tiles: Array = pa["near"]
		if try_remove_bridge_tiles.call(near_tiles):
			return {"ok": true, "msg": "Trimmed %d redundant wooden bridge tile(s) beside moving %s." % [near_tiles.size(), str((pa["xb"] as Dictionary)["kind"])], "dirty_tiles": dirty, "tier": 3}

	# Check B: >= 4 parallel crossings crammed within 6 Manhattan tiles on the same chasm
	for cid_k in comp_cross.keys():
		var xl: Array = comp_cross[cid_k]
		if xl.size() < 4:
			continue
		for xi in range(xl.size()):
			var anc_i: Vector2i = (xl[xi] as Dictionary)["anchor"]
			var cluster: Array = []
			for xj in range(xl.size()):
				var anc_j: Vector2i = (xl[xj] as Dictionary)["anchor"]
				if absi(anc_i.x - anc_j.x) + absi(anc_i.y - anc_j.y) <= 6:
					cluster.append(xl[xj])
			if cluster.size() < 4:
				continue
			# Prefer removing WOOD_BRIDGE first, then DRAWBRIDGE, then CRUMBLING_SLAB
			for pref_k in ["WOOD_BRIDGE", "DRAWBRIDGE", "CRUMBLING_SLAB"]:
				for cx_raw in cluster:
					var cx: Dictionary = cx_raw as Dictionary
					if str(cx["kind"]) != pref_k:
						continue
					if pref_k == "WOOD_BRIDGE":
						var bt: Array = cx["tiles"]
						if try_remove_bridge_tiles.call(bt):
							return {"ok": true, "msg": "Removed crowded redundant wooden bridge near %s." % str(anc_i), "dirty_tiles": dirty, "tier": 3}
					else:
						var oidx: int = int(cx.get("obs_idx", -1))
						if oidx >= 0 and oidx < obstacles.size():
							var snap_b: Dictionary = _snapshot_reach(doc)
							var saved_ob: Dictionary = obstacles[oidx] as Dictionary
							var op_b: Vector2i = saved_ob.get("pos", Vector2i(-1, -1))
							var saved_ev: int = int(elev.get(op_b, 1))
							obstacles.remove_at(oidx)
							chasms[op_b] = true
							elev[op_b] = 0
							if _preserves_reach(doc, snap_b):
								_add_dirty(dirty, seen, op_b)
								return {"ok": true, "msg": "Removed crowded %s at %s." % [pref_k, str(op_b)], "dirty_tiles": dirty, "tier": 3}
							chasms.erase(op_b)
							elev[op_b] = saved_ev
							obstacles.insert(oidx, saved_ob)

	return {"ok": false, "msg": "No redundant crossing could be removed without breaking exit reachability.", "dirty_tiles": dirty, "tier": 3}

static func _is_tile_occluded_south(doc: Dictionary, p: Vector2i) -> bool:
	var mh: int = int(doc.get("map_h", 24))
	var south := Vector2i(p.x, p.y + 1)
	if south.y >= mh:
		return false
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	var elev: Dictionary = doc.get("elevation", {})
	var sw: String = str(walls.get(south, ""))
	if sw in ["SOLID_STONE", "CRACKED_WALL", "WATER_GRATE", "OIL_PIPE"]:
		return true
	if not walls.has(south) and not chasms.has(south):
		if int(elev.get(south, 1)) - int(elev.get(p, 1)) >= 2:
			return true
	return false

static func _fix_scenic_obstacle_overlap(doc: Dictionary, _pen_pos: Vector2i) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var scenic: Array = doc["scenic_landmarks"]
	var obstacles: Array = doc["obstacles"]
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}
	var solid_scenic: Dictionary = {}
	for sl_r in scenic:
		var sl: Dictionary = sl_r as Dictionary
		if str(sl.get("kind", "")) in SOLID_SCENIC_KINDS:
			solid_scenic[sl.get("pos", Vector2i(-99, -99))] = true
	var fixed: int = 0
	for ob_r in obstacles:
		var ob: Dictionary = ob_r as Dictionary
		var lane: Array[Vector2i] = Schema._trace_obs_lane_static(doc, ob)
		var collides: bool = false
		for lp in lane:
			if solid_scenic.has(lp):
				collides = true
				break
		if not collides:
			continue
		var orig_p: Vector2i = ob.get("pos", Vector2i(-1, -1))
		var odir: Vector2i = ob.get("dir", Vector2i(1, 0))
		var perp_a := Vector2i(-odir.y, odir.x) if odir != Vector2i.ZERO else Vector2i(0, 1)
		var perp_b := -perp_a
		var offsets: Array[Vector2i] = [perp_a, perp_b, -odir, odir, perp_a * 2, perp_b * 2, Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
		var snap: Dictionary = _snapshot_reach(doc)
		var orig_is_chasm: bool = chasms.has(orig_p)
		for off in offsets:
			var np: Vector2i = orig_p + off
			if not _in_playable(np, mw, mh) or walls.has(np) or solid_scenic.has(np):
				continue
			if chasms.has(np) != orig_is_chasm:
				continue
			ob["pos"] = np
			var nlane: Array[Vector2i] = Schema._trace_obs_lane_static(doc, ob)
			var bad: bool = false
			for nlp in nlane:
				if solid_scenic.has(nlp):
					bad = true
					break
			if not bad and _preserves_reach(doc, snap):
				_add_dirty(dirty, seen, orig_p)
				_add_dirty(dirty, seen, np)
				fixed += 1
				break
			ob["pos"] = orig_p
	if fixed > 0:
		return {"ok": true, "msg": "Shifted %d obstacle(s) clear of solid scenic landmarks." % fixed, "dirty_tiles": dirty, "tier": 3}
	return {"ok": false, "msg": "No obstacle/landmark overlap could be shifted cleanly without blocking reachability.", "dirty_tiles": dirty, "tier": 3}

static func _diffs_overlap(a: Dictionary, b: Dictionary) -> bool:
	var a_lo: int = clampi(int(a.get("min_diff", 1)), 1, 3)
	var a_hi: int = clampi(int(a.get("max_diff", 3)), 1, 3)
	var b_lo: int = clampi(int(b.get("min_diff", 1)), 1, 3)
	var b_hi: int = clampi(int(b.get("max_diff", 3)), 1, 3)
	return maxi(a_lo, b_lo) <= mini(a_hi, b_hi)

static func _prop_conflicts_igniter(doc: Dictionary, prop_kind: String, np: Vector2i, props: Array, skip_idx: int) -> bool:
	var surfaces: Dictionary = doc["surfaces"]
	var air_gases: Dictionary = doc["air_gases_init"]
	var bridges: Dictionary = doc["wooden_bridges"]
	if prop_kind == "BRAZIER":
		if str(surfaces.get(np, "")) == "OIL" or air_gases.has(np) or bridges.has(np):
			return true
		for pi in range(props.size()):
			if pi == skip_idx:
				continue
			var pr2: Dictionary = props[pi] as Dictionary
			if str(pr2.get("prop_kind", "")) == "OIL_CASK" and (pr2.get("pos", Vector2i(-99, -99)) as Vector2i) == np:
				return true
	elif prop_kind == "OIL_CASK":
		for pi in range(props.size()):
			if pi == skip_idx:
				continue
			var pr2: Dictionary = props[pi] as Dictionary
			if str(pr2.get("prop_kind", "")) == "BRAZIER" and (pr2.get("pos", Vector2i(-99, -99)) as Vector2i) == np:
				return true
		for ob_r in doc["obstacles"]:
			var ob: Dictionary = ob_r as Dictionary
			if str(ob.get("kind", "")) == "FLAME_VENT" and (ob.get("linked_switch_pos", Vector2i(-1, -1)) as Vector2i).x < 0:
				if np in Schema._trace_obs_lane_static(doc, ob):
					return true
	return false

static func _fix_prop_patrol_overlap(doc: Dictionary, _pen_pos: Vector2i) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var elev: Dictionary = doc["elevation"]
	var doors: Dictionary = doc["doors"]
	var ramps: Dictionary = doc["ramps"]
	var surfaces: Dictionary = doc["surfaces"]
	var props: Array = doc["props"]
	var monsters: Array = doc["monsters"]
	var scenic: Array = doc["scenic_landmarks"]
	var obstacles: Array = doc["obstacles"]
	var traps: Array = doc["traps"]
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var sp: Vector2i = doc.get("stairs_pos", Vector2i(mw - 4, 4))
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}

	var solid_scenic: Dictionary = {}
	for sl_r in scenic:
		var sl: Dictionary = sl_r as Dictionary
		if str(sl.get("kind", "")) in SOLID_SCENIC_KINDS:
			solid_scenic[sl.get("pos", Vector2i(-99, -99))] = true
	var obs_tiles: Dictionary = {}
	for ob_r in obstacles:
		var ob: Dictionary = ob_r as Dictionary
		for lp in Schema._trace_obs_lane_static(doc, ob):
			obs_tiles[lp] = true
		var swp: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
		if swp.x >= 0:
			obs_tiles[swp] = true
	var trap_tiles: Dictionary = {}
	for tr_r in traps:
		trap_tiles[(tr_r as Dictionary).get("pos", Vector2i(-99, -99))] = true

	var fixed: int = 0
	var snap: Dictionary = _snapshot_reach(doc)
	for pi in range(props.size()):
		var pr: Dictionary = props[pi] as Dictionary
		var pk: String = str(pr.get("prop_kind", ""))
		if not (pk in SOLID_PROP_KINDS):
			continue
		var orig_p: Vector2i = pr.get("pos", Vector2i(-99, -99))
		var colliding_mons: Array[int] = []
		for mi in range(monsters.size()):
			var mo: Dictionary = monsters[mi] as Dictionary
			if not _diffs_overlap(pr, mo):
				continue
			var hit: bool = ((mo.get("pos", Vector2i(-99, -99)) as Vector2i) == orig_p)
			if not hit:
				for wp_v in mo.get("patrol_pts", []):
					if (wp_v as Vector2i) == orig_p:
						hit = true
						break
			if hit:
				colliding_mons.append(mi)
		if colliding_mons.is_empty():
			continue

		# Build set of all spawn/patrol tiles for monsters overlapping this prop's difficulty band
		var mon_blocked: Dictionary = {}
		for mi in range(monsters.size()):
			var mo: Dictionary = monsters[mi] as Dictionary
			if not _diffs_overlap(pr, mo):
				continue
			mon_blocked[mo.get("pos", Vector2i(-99, -99))] = true
			for wp_v in mo.get("patrol_pts", []):
				mon_blocked[wp_v as Vector2i] = true
		var other_props: Dictionary = {}
		for pj in range(props.size()):
			if pj != pi:
				other_props[(props[pj] as Dictionary).get("pos", Vector2i(-99, -99))] = true

		# 1) Try nudging the prop 1-2 tiles off (prefer same elevation, then +-1)
		var orig_e: int = int(elev.get(orig_p, 1))
		var moved_prop: bool = false
		for max_de in [0, 1]:
			for off in NUDGE_OFFSETS_2:
				var np: Vector2i = orig_p + off
				if not _in_playable(np, mw, mh) or walls.has(np) or chasms.has(np) or doors.has(np) or ramps.has(np):
					continue
				if np == pp or np == sp or solid_scenic.has(np) or obs_tiles.has(np) or trap_tiles.has(np):
					continue
				if mon_blocked.has(np) or other_props.has(np):
					continue
				if absi(int(elev.get(np, 1)) - orig_e) > max_de:
					continue
				if _prop_conflicts_igniter(doc, pk, np, props, pi):
					continue
				pr["pos"] = np
				if _preserves_reach(doc, snap):
					_add_dirty(dirty, seen, orig_p)
					_add_dirty(dirty, seen, np)
					moved_prop = true
					fixed += 1
					break
				pr["pos"] = orig_p
			if moved_prop:
				break
		if moved_prop:
			continue

		# 2) Fallback: nudge each colliding monster's overlapping spawn/waypoint 1-2 tiles off
		for mi in colliding_mons:
			var mo: Dictionary = monsters[mi] as Dictionary
			var prop_blocked: Dictionary = {}
			for pj in range(props.size()):
				var pr2: Dictionary = props[pj] as Dictionary
				if str(pr2.get("prop_kind", "")) in SOLID_PROP_KINDS and _diffs_overlap(pr2, mo):
					prop_blocked[pr2.get("pos", Vector2i(-99, -99))] = true
			var m_pos: Vector2i = mo.get("pos", Vector2i(-99, -99))
			var moving_spawn: bool = (m_pos == orig_p)
			var orig_me: int = int(elev.get(orig_p, 1))
			var chosen: Vector2i = Vector2i(-99, -99)
			for off in NUDGE_OFFSETS_2:
				var np: Vector2i = orig_p + off
				if not _in_playable(np, mw, mh) or walls.has(np) or chasms.has(np) or doors.has(np):
					continue
				if np == pp or np == sp or prop_blocked.has(np) or solid_scenic.has(np) or obs_tiles.has(np):
					continue
				if str(surfaces.get(np, "")) in ["ACID", "BURNING"]:
					continue
				if int(elev.get(np, 1)) != orig_me:
					continue
				if moving_spawn and Vector2(np - pp).length() <= 6.5:
					continue
				chosen = np
				break
			if chosen.x < 0:
				continue
			var pts_m: Array = (mo.get("patrol_pts", []) as Array).duplicate()
			var old_pos: Vector2i = m_pos
			if moving_spawn:
				mo["pos"] = chosen
			var new_pts: Array = []
			for wp_v in pts_m:
				new_pts.append(chosen if (wp_v as Vector2i) == orig_p else (wp_v as Vector2i))
			mo["patrol_pts"] = new_pts
			if _preserves_reach(doc, snap):
				_add_dirty(dirty, seen, orig_p)
				_add_dirty(dirty, seen, chosen)
				fixed += 1
			else:
				mo["pos"] = old_pos
				mo["patrol_pts"] = pts_m

	if fixed > 0:
		return {"ok": true, "msg": "Separated %d prop/patrol overlap(s) across Diff 1-3." % fixed, "dirty_tiles": dirty, "tier": 3}
	return {"ok": false, "msg": "No prop/patrol overlap could be nudged cleanly without blocking reachability.", "dirty_tiles": dirty, "tier": 3}

static func _fix_prop_scenic_overlap(doc: Dictionary, _pen_pos: Vector2i) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var elev: Dictionary = doc["elevation"]
	var doors: Dictionary = doc["doors"]
	var ramps: Dictionary = doc["ramps"]
	var props: Array = doc["props"]
	var monsters: Array = doc["monsters"]
	var scenic: Array = doc["scenic_landmarks"]
	var obstacles: Array = doc["obstacles"]
	var traps: Array = doc["traps"]
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var sp: Vector2i = doc.get("stairs_pos", Vector2i(mw - 4, 4))
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}

	var solid_scenic: Dictionary = {}
	for sl_r in scenic:
		var sl: Dictionary = sl_r as Dictionary
		if str(sl.get("kind", "")) in SOLID_SCENIC_KINDS:
			solid_scenic[sl.get("pos", Vector2i(-99, -99))] = true
	var obs_tiles: Dictionary = {}
	for ob_r in obstacles:
		var ob: Dictionary = ob_r as Dictionary
		for lp in Schema._trace_obs_lane_static(doc, ob):
			obs_tiles[lp] = true
		var swp: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
		if swp.x >= 0:
			obs_tiles[swp] = true
	var trap_tiles: Dictionary = {}
	for tr_r in traps:
		trap_tiles[(tr_r as Dictionary).get("pos", Vector2i(-99, -99))] = true
	var mon_tiles: Dictionary = {}
	for mo_r in monsters:
		var mo: Dictionary = mo_r as Dictionary
		mon_tiles[mo.get("pos", Vector2i(-99, -99))] = true
		for wp_v in mo.get("patrol_pts", []):
			mon_tiles[wp_v as Vector2i] = true

	var fixed: int = 0
	var snap: Dictionary = _snapshot_reach(doc)
	for pi in range(props.size()):
		var pr: Dictionary = props[pi] as Dictionary
		var orig_p: Vector2i = pr.get("pos", Vector2i(-99, -99))
		if not solid_scenic.has(orig_p):
			continue
		var pk: String = str(pr.get("prop_kind", ""))
		var other_props: Dictionary = {}
		for pj in range(props.size()):
			if pj != pi:
				other_props[(props[pj] as Dictionary).get("pos", Vector2i(-99, -99))] = true
		var orig_e: int = int(elev.get(orig_p, 1))
		var moved: bool = false
		for max_de in [0, 1]:
			for off in NUDGE_OFFSETS_2:
				var np: Vector2i = orig_p + off
				if not _in_playable(np, mw, mh) or walls.has(np) or chasms.has(np) or doors.has(np) or ramps.has(np):
					continue
				if np == pp or np == sp or solid_scenic.has(np) or obs_tiles.has(np) or trap_tiles.has(np):
					continue
				if other_props.has(np) or mon_tiles.has(np):
					continue
				if absi(int(elev.get(np, 1)) - orig_e) > max_de:
					continue
				if _prop_conflicts_igniter(doc, pk, np, props, pi):
					continue
				pr["pos"] = np
				if _preserves_reach(doc, snap):
					_add_dirty(dirty, seen, orig_p)
					_add_dirty(dirty, seen, np)
					moved = true
					fixed += 1
					break
				pr["pos"] = orig_p
			if moved:
				break
	if fixed > 0:
		return {"ok": true, "msg": "Shifted %d prop(s) clear of solid scenic landmarks." % fixed, "dirty_tiles": dirty, "tier": 3}
	return {"ok": false, "msg": "No prop/landmark overlap could be shifted cleanly without blocking reachability.", "dirty_tiles": dirty, "tier": 3}

static func _fix_hazard_baked_patrol(doc: Dictionary, _pen_pos: Vector2i) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var bridges: Dictionary = doc["wooden_bridges"]
	var elev: Dictionary = doc["elevation"]
	var surfaces: Dictionary = doc["surfaces"]
	var obstacles: Array = doc["obstacles"]
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}

	var haz_any: Dictionary = {}
	var haz_spawn: Dictionary = {}
	for sp_k in surfaces.keys():
		if str(surfaces[sp_k]) in ["ACID", "BURNING"]:
			haz_any[sp_k] = true
			haz_spawn[sp_k] = true
	for ob_r in obstacles:
		var ob: Dictionary = ob_r as Dictionary
		var ok: String = str(ob.get("kind", ""))
		var op: Vector2i = ob.get("pos", Vector2i(-99, -99))
		if ok == "CRUMBLING_SLAB":
			haz_any[op] = true
			haz_spawn[op] = true
		elif ok in ["FLAME_VENT", "SHOCK_COIL", "FORGE_PISTON"]:
			var swp: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
			if swp.x < 0:
				var per: float = maxf(0.5, float(ob.get("period", 3.2)))
				var act: float = float(ob.get("active_dur", 1.0))
				for lp in Schema._trace_obs_lane_static(doc, ob):
					haz_spawn[lp] = true
					if act / per >= 0.45:
						haz_any[lp] = true

	var find_safe := func(origin: Vector2i, ref_e: int, for_spawn: bool) -> Vector2i:
		var hset: Dictionary = haz_spawn if for_spawn else haz_any
		for rad in range(1, 5):
			for dy in range(-rad, rad + 1):
				for dx in range(-rad, rad + 1):
					if absi(dx) != rad and absi(dy) != rad:
						continue
					var q := origin + Vector2i(dx, dy)
					if not _in_playable(q, mw, mh):
						continue
					if walls.has(q) or (chasms.has(q) and not bridges.has(q)):
						continue
					if hset.has(q) or q == pp:
						continue
					if for_spawn and Vector2(q - pp).length() <= 6.8:
						continue
					if absi(int(elev.get(q, 1)) - ref_e) > 1:
						continue
					return q
		return Vector2i(-1, -1)

	var fixed: int = 0
	for m_r in doc["monsters"]:
		var mo: Dictionary = m_r as Dictionary
		var mp: Vector2i = mo.get("pos", Vector2i(-1, -1))
		var me: int = int(elev.get(mp, 1))
		var moved: bool = false
		if haz_spawn.has(mp):
			var ns: Vector2i = find_safe.call(mp, me, true)
			if ns.x >= 0:
				mo["pos"] = ns
				_add_dirty(dirty, seen, mp)
				_add_dirty(dirty, seen, ns)
				mp = ns
				moved = true
		var pts: Array = mo.get("patrol_pts", [])
		for pi in range(pts.size()):
			var wp: Vector2i = pts[pi] as Vector2i
			if haz_any.has(wp):
				var nw: Vector2i = find_safe.call(wp, int(elev.get(wp, me)), false)
				if nw.x >= 0:
					pts[pi] = nw
					_add_dirty(dirty, seen, wp)
					_add_dirty(dirty, seen, nw)
					moved = true
		# Also scrub segment midpoints that cut straight across a hazardous tile
		if pts.size() >= 2:
			for pi in range(pts.size()):
				var a: Vector2i = pts[pi] as Vector2i
				var b: Vector2i = pts[(pi + 1) % pts.size()] as Vector2i
				var steps: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
				var cuts_haz: bool = false
				for si in range(1, steps):
					var t: float = float(si) / float(steps)
					var mid := Vector2i(int(round(lerpf(float(a.x), float(b.x), t))), int(round(lerpf(float(a.y), float(b.y), t))))
					if haz_any.has(mid):
						cuts_haz = true
						break
				if cuts_haz:
					pts[(pi + 1) % pts.size()] = a
					_add_dirty(dirty, seen, b)
					moved = true
		if moved:
			fixed += 1
	if fixed > 0:
		return {"ok": true, "msg": "Nudged %d guard spawn/patrol loop(s) off idle hazard tiles." % fixed, "dirty_tiles": dirty, "tier": 3}
	return {"ok": false, "msg": "No hazard-baked patrol could be relocated cleanly.", "dirty_tiles": dirty, "tier": 3}

static func _fix_idle_auto_ignition(doc: Dictionary, _pen_pos: Vector2i) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var surfaces: Dictionary = doc["surfaces"]
	var air_gases: Dictionary = doc["air_gases_init"]
	var bridges: Dictionary = doc["wooden_bridges"]
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var props: Array = doc["props"]
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}

	var igniter_set: Dictionary = {}
	for ob_r in doc["obstacles"]:
		var ob: Dictionary = ob_r as Dictionary
		if str(ob.get("kind", "")) == "FLAME_VENT" and (ob.get("linked_switch_pos", Vector2i(-1, -1)) as Vector2i).x < 0:
			for lp in Schema._trace_obs_lane_static(doc, ob):
				igniter_set[lp] = true
	for pr_r in props:
		var pr: Dictionary = pr_r as Dictionary
		if str(pr.get("prop_kind", "")) == "BRAZIER":
			igniter_set[pr.get("pos", Vector2i(-99, -99))] = true

	var fixed: int = 0
	for ip_k in igniter_set.keys():
		var ip: Vector2i = ip_k as Vector2i
		if str(surfaces.get(ip, "")) == "OIL":
			surfaces.erase(ip)
			_add_dirty(dirty, seen, ip)
			fixed += 1
		if air_gases.has(ip):
			air_gases.erase(ip)
			_add_dirty(dirty, seen, ip)
			fixed += 1
		if bridges.has(ip):
			var snap: Dictionary = _snapshot_reach(doc)
			bridges.erase(ip)
			if _preserves_reach(doc, snap):
				_add_dirty(dirty, seen, ip)
				fixed += 1
			else:
				bridges[ip] = true
	for i in range(props.size() - 1, -1, -1):
		var pr: Dictionary = props[i] as Dictionary
		if str(pr.get("prop_kind", "")) == "OIL_CASK":
			var cp: Vector2i = pr.get("pos", Vector2i(-99, -99))
			if igniter_set.has(cp):
				var moved: bool = false
				for rad in range(2, 5):
					for dy in range(-rad, rad + 1):
						for dx in range(-rad, rad + 1):
							if absi(dx) + absi(dy) != rad:
								continue
							var np := cp + Vector2i(dx, dy)
							if _in_playable(np, mw, mh) and not walls.has(np) and not chasms.has(np) and not igniter_set.has(np):
								pr["pos"] = np
								_add_dirty(dirty, seen, cp)
								_add_dirty(dirty, seen, np)
								moved = true
								break
						if moved: break
					if moved: break
				if not moved:
					props.remove_at(i)
					_add_dirty(dirty, seen, cp)
				fixed += 1
	if fixed > 0:
		return {"ok": true, "msg": "Cleared/separated %d frame-0 auto-ignition overlap(s)." % fixed, "dirty_tiles": dirty, "tier": 3}
	return {"ok": false, "msg": "No frame-0 auto-ignition overlap found.", "dirty_tiles": dirty, "tier": 3}

static func _fix_occluded_interactable(doc: Dictionary, _pen_pos: Vector2i) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var occ_ent: Dictionary = _collect_entity_tiles(doc)
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}

	var find_open_unocc := func(orig: Vector2i) -> Vector2i:
		for off in [Vector2i(0, -1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -2)]:
			var np: Vector2i = orig + off
			if not _in_playable(np, mw, mh) or walls.has(np) or chasms.has(np) or occ_ent.has(np):
				continue
			if not _is_tile_occluded_south(doc, np):
				return np
		return Vector2i(-1, -1)

	var fixed: int = 0
	var snap: Dictionary = _snapshot_reach(doc)
	for ob_r in doc["obstacles"]:
		var ob: Dictionary = ob_r as Dictionary
		var ok: String = str(ob.get("kind", ""))
		if ok in ["SEAL_LOCK", "SABOTEUR_PULLEY", "BELLOWS_DAMPER", "SLAG_SLUICE"]:
			var op: Vector2i = ob.get("pos", Vector2i(-1, -1))
			if _is_tile_occluded_south(doc, op):
				var np: Vector2i = find_open_unocc.call(op)
				if np.x >= 0:
					ob["pos"] = np
					if _preserves_reach(doc, snap):
						occ_ent.erase(op); occ_ent[np] = true
						_add_dirty(dirty, seen, op); _add_dirty(dirty, seen, np)
						fixed += 1
					else:
						ob["pos"] = op
		var swp: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
		if swp.x >= 0 and ok != "SABOTEUR_PULLEY" and _is_tile_occluded_south(doc, swp):
			var nsw: Vector2i = find_open_unocc.call(swp)
			if nsw.x >= 0:
				ob["linked_switch_pos"] = nsw
				occ_ent[nsw] = true
				_add_dirty(dirty, seen, swp); _add_dirty(dirty, seen, nsw)
				fixed += 1
	for ch_r in doc["chandeliers"]:
		var ch: Dictionary = ch_r as Dictionary
		var wp: Vector2i = ch.get("winch_pos", Vector2i(-1, -1))
		if wp.x >= 0 and _is_tile_occluded_south(doc, wp):
			var nw: Vector2i = find_open_unocc.call(wp)
			if nw.x >= 0:
				ch["winch_pos"] = nw
				occ_ent[nw] = true
				_add_dirty(dirty, seen, wp); _add_dirty(dirty, seen, nw)
				fixed += 1
	for tr_r in doc["traps"]:
		var tr: Dictionary = tr_r as Dictionary
		if str(tr.get("kind", "")) == "PRESSURE_PLATE":
			var tp: Vector2i = tr.get("pos", Vector2i(-1, -1))
			if _is_tile_occluded_south(doc, tp):
				var nt: Vector2i = find_open_unocc.call(tp)
				if nt.x >= 0:
					tr["pos"] = nt
					occ_ent[nt] = true
					_add_dirty(dirty, seen, tp); _add_dirty(dirty, seen, nt)
					fixed += 1
	if fixed > 0:
		return {"ok": true, "msg": "Shifted %d occluded interactable(s) clear of south walls at 39.5°." % fixed, "dirty_tiles": dirty, "tier": 3}
	return {"ok": false, "msg": "Could not shift occluded interactable onto an open unoccluded tile — adjust wall/parapet manually.", "dirty_tiles": dirty, "tier": 3}

static func _fix_disconnected_plumbing(doc: Dictionary, _pen_pos: Vector2i) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var elev: Dictionary = doc["elevation"]
	var depth: int = int(doc.get("biome_depth", 1))
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}
	var fixed: int = 0

	# 1. Swap sooty WALL_FLAME_JET -> WALL_GALE_VENT inside Ch. IV Mirror Catacombs
	if depth >= 10 and depth <= 12:
		for tr_r in doc["traps"]:
			var tr: Dictionary = tr_r as Dictionary
			if str(tr.get("kind", "")) == "PRESSURE_PLATE" and str(tr.get("jet_kind", "")) == "WALL_FLAME_JET":
				tr["jet_kind"] = "WALL_GALE_VENT"
				_add_dirty(dirty, seen, tr.get("pos", Vector2i(-1, -1)) as Vector2i)
				fixed += 1

	# 2. Unblock interior walls directly in front of blocked WATER_GRATE / OIL_PIPE nozzles
	var wh_dict: Dictionary = doc["wall_hazards"]
	for wp_k in wh_dict.keys():
		var wp: Vector2i = wp_k as Vector2i
		var wh: Dictionary = wh_dict[wp] as Dictionary
		var fdir: Vector2i = wh.get("flow_dir", Vector2i(0, 1))
		var p1: Vector2i = wp + fdir
		var p2: Vector2i = p1 + fdir
		for cand in [p1, p2]:
			if _in_playable(cand, mw, mh) and walls.has(cand) and str(walls[cand]) in ["SOLID_STONE", "CRACKED_WALL"] and not _would_unframe_neighbor_choke(doc, cand):
				var snap: Dictionary = _snapshot_reach(doc)
				var prev_w: String = str(walls[cand])
				walls.erase(cand)
				elev[cand] = maxi(0, int(elev.get(wp, 1)))
				if _preserves_reach(doc, snap):
					_add_dirty(dirty, seen, cand)
					fixed += 1
				else:
					walls[cand] = prev_w

	if fixed > 0:
		return {"ok": true, "msg": "Repaired %d plumbing/conduit issue(s)." % fixed, "dirty_tiles": dirty, "tier": 3}
	return {"ok": false, "msg": "Disconnected landmark/plumbing requires manual repositioning near a furnace, sluice, or basin.", "dirty_tiles": dirty, "tier": 3}

static func _fix_boxy_flat_layout(doc: Dictionary) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var elev: Dictionary = doc["elevation"]
	var ramps: Dictionary = doc["ramps"]
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var sp: Vector2i = doc.get("stairs_pos", Vector2i(mw - 4, 4))
	var protected: Dictionary = build_protected_mask(doc)
	var snap: Dictionary = _snapshot_reach(doc)
	var dirty: Array[Vector2i] = []
	var seen: Dictionary = {}
	var changes: int = 0

	# 1. If completely flat (<= 1 active elevation tier with >= 10 interior tiles), raise a safe stepped 4x4 balcony
	var tiers: Dictionary = {}
	for y in range(2, mh - 2):
		for x in range(2, mw - 2):
			var p := Vector2i(x, y)
			if not walls.has(p) and not chasms.has(p):
				var ev0: int = int(elev.get(p, 1))
				tiers[ev0] = int(tiers.get(ev0, 0)) + 1
	var active_tiers: int = 0
	for tk in tiers.keys():
		if int(tiers[tk]) >= 10:
			active_tiers += 1
	if active_tiers <= 1:
		var base_e: int = int(elev.get(pp, 1))
		var target_e: int = clampi(base_e + 1, 1, 4)
		for sz_pair in [Vector2i(4, 4), Vector2i(4, 3), Vector2i(3, 4)]:
			var placed_t: bool = false
			for cy in range(4, mh - sz_pair.y - 3):
				for cx in range(5, mw - sz_pair.x - 4):
					var ok_b: bool = true
					for dy in range(sz_pair.y):
						for dx in range(sz_pair.x):
							var q := Vector2i(cx + dx, cy + dy)
							if protected.has(q) or walls.has(q) or chasms.has(q) or q == pp or q == sp:
								ok_b = false
								break
						if not ok_b: break
					if ok_b:
						for dy in range(sz_pair.y):
							for dx in range(sz_pair.x):
								var q := Vector2i(cx + dx, cy + dy)
								elev[q] = target_e
								protected[q] = true
								_add_dirty(dirty, seen, q)
						var rp := Vector2i(cx + sz_pair.x, cy + int(sz_pair.y / 2))
						if _in_playable(rp, mw, mh) and not walls.has(rp) and not chasms.has(rp):
							ramps[rp] = Vector2i(-1, 0)
							protected[rp] = true
							_add_dirty(dirty, seen, rp)
						changes += sz_pair.x * sz_pair.y
						placed_t = true
						break
				if placed_t: break
			if placed_t: break

	# 2. Carve BFS-safe stepped outer corner blocks + recessed edge notches to break plain 4-corner rectangles
	var rng := RandomNumberGenerator.new()
	rng.seed = int(hash("boxy_%s_%d_%d" % [str(doc.get("id", "map")), mw, mh]))
	var res_d: Dictionary = auto_dress_and_light(doc, rng, true)
	if int(res_d.get("eroded", 0)) > 0:
		changes += int(res_d.get("eroded", 0))

	# Also push 3x3 chamfer blocks on the 4 outer interior corners + 2 mid-wall notches so fill_ratio < 0.94 & turns >= 10
	var patch_rects: Array[Rect2i] = [
		Rect2i(1, 1, 3, 3),
		Rect2i(mw - 4, 1, 3, 3),
		Rect2i(1, mh - 4, 3, 3),
		Rect2i(mw - 4, mh - 4, 3, 3),
		Rect2i(int(mw / 2) - 2, 1, 4, 2),
		Rect2i(int(mw / 2) - 2, mh - 3, 4, 2),
		Rect2i(int(mw / 4), 1, 3, 2),
		Rect2i(int(mw * 3 / 4) - 2, mh - 3, 3, 2),
	]
	for rc in patch_rects:
		var added_pts: Array[Vector2i] = []
		var aborted: bool = false
		for y in range(rc.position.y, rc.position.y + rc.size.y):
			for x in range(rc.position.x, rc.position.x + rc.size.x):
				var q := Vector2i(x, y)
				if not _in_inner(q, mw, mh) or walls.has(q):
					continue
				if protected.has(q) or chasms.has(q) or q == pp or q == sp or Vector2(q - pp).length() < 4.0 or Vector2(q - sp).length() < 4.0:
					aborted = true
					break
				walls[q] = "SOLID_STONE"
				added_pts.append(q)
			if aborted: break
		if aborted or added_pts.is_empty() or not _preserves_reach(doc, snap):
			for ap in added_pts:
				walls.erase(ap)
		else:
			for ap in added_pts:
				_add_dirty(dirty, seen, ap)
			changes += added_pts.size()

	if changes > 0:
		return {"ok": true, "msg": "Carved organic corner/edge silhouette & elevation (%d tile changes)." % changes, "dirty_tiles": dirty, "tier": 3}
	return {"ok": false, "msg": "Could not erode outer corners without violating protected entities or reachability.", "dirty_tiles": dirty, "tier": 3}

# ------------------------------------------------------------------------------
# 2. Protected Tile Mask
# ------------------------------------------------------------------------------

static func build_protected_mask(doc: Dictionary) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var mask: Dictionary = {}

	var mark := func(p: Vector2i) -> void:
		if p.x >= 0 and p.y >= 0 and p.x < mw and p.y < mh:
			mask[p] = true
	var mark_box := func(center: Vector2i, rad: int) -> void:
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				mark.call(center + Vector2i(dx, dy))

	# Spawn / entry / exit 3x3
	mark_box.call(doc.get("player_pos", Vector2i(-1, -1)) as Vector2i, 1)
	mark_box.call(doc.get("stairs_pos", Vector2i(-1, -1)) as Vector2i, 1)
	var ep: Vector2i = doc.get("entry_pos", Vector2i(-1, -1)) as Vector2i
	if ep != Vector2i(-1, -1):
		mark_box.call(ep, 1)

	# Doors + approaches
	for dp_k in (doc.get("doors", {}) as Dictionary).keys():
		var dp: Vector2i = dp_k as Vector2i
		mark.call(dp)
		for d4 in DIRS_4:
			mark.call(dp + d4)
			if not walls.has(dp + d4):
				mark.call(dp + d4 * 2)

	# Ramps + thresholds
	var ramps: Dictionary = doc.get("ramps", {})
	for rp_k in ramps.keys():
		var rp: Vector2i = rp_k as Vector2i
		var rd: Vector2i = ramps[rp] as Vector2i
		mark.call(rp)
		mark.call(rp + rd)
		mark.call(rp - rd)

	# Weak ledges + adjacent drop tiles
	for wl_k in (doc.get("weak_ledges", {}) as Dictionary).keys():
		var wl: Vector2i = wl_k as Vector2i
		mark.call(wl)
		for d4 in DIRS_4:
			mark.call(wl + d4)

	# Cracked walls + 4 cardinal neighbors
	for wp_k in walls.keys():
		if str(walls[wp_k]) == "CRACKED_WALL":
			var cw: Vector2i = wp_k as Vector2i
			mark.call(cw)
			for d4 in DIRS_4:
				mark.call(cw + d4)

	# Obstacle lanes + linked switches (+ boarding pads for moving platforms)
	for ob_raw in doc.get("obstacles", []):
		var ob: Dictionary = ob_raw as Dictionary
		var ok: String = str(ob.get("kind", ""))
		var lane: Array[Vector2i] = Schema._trace_obs_lane_static(doc, ob)
		for lp in lane:
			mark.call(lp)
		if ok == "FORGE_HOIST" or ok == "DRAWBRIDGE" or ok == "CRUMBLING_SLAB":
			var op: Vector2i = ob.get("pos", Vector2i(-1, -1)) as Vector2i
			for d4 in DIRS_4:
				mark.call(op + d4)
		elif (ok == "RAIL_SHUTTLE" or ok == "SAW_TRACK") and not lane.is_empty():
			for end_p in [lane[0], lane[lane.size() - 1]]:
				for d4 in DIRS_4:
					mark.call(end_p + d4)
		var sw: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1)) as Vector2i
		if sw != Vector2i(-1, -1):
			mark.call(sw)

	# Patrols + monster footprints
	for m_raw in doc.get("monsters", []):
		var mon: Dictionary = m_raw as Dictionary
		for pt in Schema._expand_patrol_segment_tiles(mon):
			mark.call(pt)
		if str(mon.get("archetype", "")) == "BOSS":
			var mp: Vector2i = mon.get("pos", Vector2i(-1, -1)) as Vector2i
			mark.call(mp + Vector2i(1, 0))
			mark.call(mp + Vector2i(0, 1))
			mark.call(mp + Vector2i(1, 1))

	# Props + Prism cardinal rays
	for pr_raw in doc.get("props", []):
		var pr: Dictionary = pr_raw as Dictionary
		var pp: Vector2i = pr.get("pos", Vector2i(-1, -1)) as Vector2i
		mark.call(pp)
		if str(pr.get("prop_kind", "")) == "PRISM":
			for d4 in DIRS_4:
				for step in range(1, 15):
					var tp: Vector2i = pp + d4 * step
					if not _in_inner(tp, mw, mh) or walls.has(tp):
						break
					mark.call(tp)

	# Traps + plate-jet lanes
	for tr_raw in doc.get("traps", []):
		var tr: Dictionary = tr_raw as Dictionary
		mark.call(tr.get("pos", Vector2i(-1, -1)) as Vector2i)
		if tr.has("nozzle_pos"):
			var noz: Vector2i = tr.get("nozzle_pos", Vector2i(-1, -1)) as Vector2i
			var jdir: Vector2i = tr.get("jet_dir", Vector2i(0, -1)) as Vector2i
			mark.call(noz)
			if jdir != Vector2i.ZERO:
				for step in range(1, 11):
					var tp: Vector2i = noz + jdir * step
					if not _in_inner(tp, mw, mh) or walls.has(tp):
						break
					mark.call(tp)

	# Chandeliers + winches
	for ch_raw in doc.get("chandeliers", []):
		var ch: Dictionary = ch_raw as Dictionary
		mark.call(ch.get("pos", Vector2i(-1, -1)) as Vector2i)
		var wp: Vector2i = ch.get("winch_pos", Vector2i(-1, -1)) as Vector2i
		mark.call(wp)
		for d4 in DIRS_4:
			mark.call(wp + d4)

	# Wall hazards + front chute tiles
	var whs: Dictionary = doc.get("wall_hazards", {})
	var elev: Dictionary = doc.get("elevation", {})
	for wh_k in whs.keys():
		var whp: Vector2i = wh_k as Vector2i
		var fdir: Vector2i = (whs[whp] as Dictionary).get("flow_dir", Vector2i(0, 1)) as Vector2i
		mark.call(whp)
		if fdir != Vector2i.ZERO:
			var prev_e: int = 99
			for step in range(1, 4):
				var fp: Vector2i = whp + fdir * step
				if not _in_inner(fp, mw, mh) or walls.has(fp):
					break
				var fe: int = int(elev.get(fp, 1))
				if step == 1 or fe <= prev_e:
					mark.call(fp)
					prev_e = fe

	# Terrain/surface overlays & flumes
	for dk in ["carpets", "floor_grates", "wooden_bridges", "chasms", "surfaces"]:
		for k in (doc.get(dk, {}) as Dictionary).keys():
			mark.call(k as Vector2i)
	for fl_raw in doc.get("waterfall_flumes", []):
		var fl: Dictionary = fl_raw as Dictionary
		mark.call(fl.get("landing_tile", Vector2i(-1, -1)) as Vector2i)
		if fl.has("secret_landing_tile"):
			mark.call(fl.get("secret_landing_tile", Vector2i(-1, -1)) as Vector2i)
		for ak in ["entry_tiles", "waypoints", "secret_waypoints", "side_entry_tiles"]:
			for pt_raw in fl.get(ak, []):
				mark.call(pt_raw as Vector2i)
	for sl_raw in doc.get("scenic_landmarks", []):
		var sl: Dictionary = sl_raw as Dictionary
		var sp: Vector2i = sl.get("pos", Vector2i(-1, -1)) as Vector2i
		var sd: Vector2i = sl.get("dir", Vector2i(0, 1)) as Vector2i
		var slen: int = maxi(1, int(sl.get("length", 1)))
		for i in range(slen):
			mark.call(sp + sd * i)

	return mask

# ------------------------------------------------------------------------------
# 3. Auto-Dress & Light
# ------------------------------------------------------------------------------

static func _shuffle_arr(arr: Array, rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Variant = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

static func _chapter_decor_pool(chap: int) -> Array[String]:
	match chap:
		1: return ["CRATE_STACK", "SUPPLY_BARRELS", "WEAPON_RACK"]
		2: return ["SUPPLY_BARRELS", "CRATE_STACK", "WEAPON_RACK"]
		3: return ["SUPPLY_BARRELS", "CRATE_STACK", "ORE_CART"]
		4: return ["CRATE_STACK", "WEAPON_RACK", "SUPPLY_BARRELS"]
		5: return ["ORE_CART", "CRATE_STACK", "WEAPON_RACK", "SUPPLY_BARRELS"]
		_: return ["WEAPON_RACK", "ORE_CART", "CRATE_STACK", "SUPPLY_BARRELS"]

static func _chapter_wing_names(chap: int) -> Array[String]:
	match chap:
		1: return ["West Gatehouse Intake", "North Aqueduct Gallery", "South Kill-Box Vault", "East Warden Lockhouse"]
		2: return ["West Pitch-Oil Intake", "North Refining Vault", "South Tar-Boiler Crypt", "East Kiln Manifold"]
		3: return ["West Reservoir Overlook", "North Hydro-Cooling Basin", "South Vitriol Etching Vat", "East Floodgate Lockhouse"]
		4: return ["West Leyline Vestibule", "North Prism-Ward Relay", "South Reflection Nave", "East Sanctum Capacitor"]
		5: return ["West Ore-Charging Overlook", "North Plate-Shearing Bay", "South Drop-Stamping & Quench", "East Dispatch Lockhouse"]
		_: return ["West Convergence Gate", "North Astral-Fuel Conduit", "South Crucible Foundry Floor", "East Throne Altar Vault"]

static func _all_targets_reachable(doc: Dictionary, targets: Array[Vector2i]) -> bool:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var elev: Dictionary = doc["elevation"]
	var ramps: Dictionary = doc["ramps"]
	var start_p: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	if walls.has(start_p) or chasms.has(start_p):
		return false
	var obs_walk: Dictionary = {}
	var hoist_tiles: Dictionary = {}
	var obs_elev: Dictionary = {}
	for raw in doc["obstacles"]:
		var ob: Dictionary = raw as Dictionary
		if not Schema._passes_diff(ob, 1):
			continue
		var ok: String = str(ob.get("kind", ""))
		var op: Vector2i = ob.get("pos", Vector2i(-1, -1))
		if ok == "DRAWBRIDGE" or ok == "CRUMBLING_SLAB":
			obs_walk[op] = true
		elif ok == "RAIL_SHUTTLE" or ok == "SAW_TRACK":
			var de: int = int(elev.get(op, 1))
			for lp in Schema._trace_obs_lane_static(doc, ob):
				obs_walk[lp] = true
				obs_elev[lp] = de
		elif ok == "FORGE_HOIST":
			obs_walk[op] = true
			hoist_tiles[op] = true
	var need: Dictionary = {}
	for t in targets:
		if not walls.has(t) and not chasms.has(t):
			need[t] = true
	if need.is_empty():
		return true
	var vis: Dictionary = {start_p: true}
	var q: Array[Vector2i] = [start_p]
	var hd := 0
	var found := 0
	if need.has(start_p):
		found += 1
	while hd < q.size():
		if found >= need.size():
			return true
		var cur: Vector2i = q[hd]
		hd += 1
		var ce: int = int(obs_elev.get(cur, elev.get(cur, 1)))
		for d4 in DIRS_4:
			var np: Vector2i = cur + d4
			if not _in_inner(np, mw, mh) or walls.has(np):
				continue
			if chasms.has(np) and not obs_walk.has(np):
				var land: Vector2i = cur + d4 * 2
				if _in_inner(land, mw, mh) and not vis.has(land) and not walls.has(land) and (not chasms.has(land) or obs_walk.has(land)):
					if int(obs_elev.get(land, elev.get(land, 1))) - ce <= 1:
						vis[land] = true
						if need.has(land):
							found += 1
						q.append(land)
				continue
			if vis.has(np):
				continue
			var ne: int = int(obs_elev.get(np, elev.get(np, 1)))
			if ne - ce >= 2 and not (ramps.has(cur) or ramps.has(np) or hoist_tiles.has(cur) or hoist_tiles.has(np)):
				continue
			vis[np] = true
			if need.has(np):
				found += 1
			q.append(np)
	return found >= need.size()

static func auto_dress_and_light(doc: Dictionary, rng: RandomNumberGenerator = null, erode_corners: bool = true) -> Dictionary:
	_ensure_containers(doc)
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var use_rng: RandomNumberGenerator = rng
	if use_rng == null:
		use_rng = RandomNumberGenerator.new()
		use_rng.seed = int(hash("%s_%d_%d" % [str(doc.get("id", "map")), mw, mh]))

	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var elev: Dictionary = doc["elevation"]
	var doors: Dictionary = doc["doors"]
	var surfaces: Dictionary = doc["surfaces"]
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var sp: Vector2i = doc.get("stairs_pos", Vector2i(mw - 4, 4))
	var chap: int = Schema.get_chapter_for_depth(int(doc.get("biome_depth", 1)))
	var protected: Dictionary = build_protected_mask(doc)

	var playable_tiles := 0
	for y in range(2, mh - 2):
		for x in range(2, mw - 2):
			var p := Vector2i(x, y)
			if not walls.has(p) and not chasms.has(p):
				playable_tiles += 1

	var eroded := 0
	var added_decor := 0
	var added_scars := 0
	var added_lights := 0
	var added_rooms := 0
	var added_challenges := 0
	var eroded_rubble_pts: Array[Vector2i] = []

	# 1. BFS-safe organic corner erosion
	if erode_corners:
		var must_reach: Array[Vector2i] = [sp]
		for m_raw in doc["monsters"]:
			var mon: Dictionary = m_raw as Dictionary
			if Schema._passes_diff(mon, 1):
				must_reach.append(mon.get("pos", sp) as Vector2i)
		for ob_raw in doc["obstacles"]:
			var ob: Dictionary = ob_raw as Dictionary
			if str(ob.get("kind", "")) == "SEAL_LOCK":
				must_reach.append(ob.get("pos", sp) as Vector2i)
		for dp_k in doors.keys():
			must_reach.append(dp_k as Vector2i)
		# Keep only targets that are currently reachable so we never reject all edits on an already split map
		var reach_snap: Dictionary = _snapshot_reach(doc)
		var reachable_targets: Array[Vector2i] = []
		if bool(reach_snap["r1"]):
			reachable_targets.append(sp)
		for t in must_reach:
			if t != sp and not Schema._bfs_point_to_point(doc, 1, pp, t).is_empty():
				reachable_targets.append(t)

		var corner_cands: Array = []
		for y in range(2, mh - 2):
			for x in range(2, mw - 2):
				var p := Vector2i(x, y)
				if protected.has(p) or walls.has(p) or chasms.has(p):
					continue
				if (p - pp).length() < 5.0:
					continue
				var wn: bool = walls.has(p + Vector2i(0, -1))
				var ws: bool = walls.has(p + Vector2i(0, 1))
				var ww: bool = walls.has(p + Vector2i(-1, 0))
				var we: bool = walls.has(p + Vector2i(1, 0))
				var w_cnt: int = (1 if wn else 0) + (1 if ws else 0) + (1 if ww else 0) + (1 if we else 0)
				if w_cnt != 2 or (wn and ws) or (ww and we):
					continue
				var inward := Vector2i(1 if ww else -1, 1 if wn else -1)
				if walls.has(p + inward) or chasms.has(p + inward):
					continue
				if not _is_solid_floor(doc, p + Vector2i(inward.x, 0)) or not _is_solid_floor(doc, p + Vector2i(0, inward.y)):
					continue
				# Avoid pinching a 1-tile-wide corridor: require at least one axis to stay >= 2 tiles open
				var wide_x: bool = _is_solid_floor(doc, p + Vector2i(inward.x * 2, 0))
				var wide_y: bool = _is_solid_floor(doc, p + Vector2i(0, inward.y * 2))
				if not wide_x and not wide_y:
					continue
				corner_cands.append({"pos": p, "inward": inward})

		_shuffle_arr(corner_cands, use_rng)
		var max_erode: int = clampi(int(playable_tiles / 45), 2, 14)
		for cc_raw in corner_cands:
			if eroded >= max_erode:
				break
			var cc: Dictionary = cc_raw as Dictionary
			var p: Vector2i = cc["pos"] as Vector2i
			if protected.has(p):
				continue
			# Re-verify still an open 90-deg corner
			var prev_e: int = int(elev.get(p, 1))
			walls[p] = "SOLID_STONE"
			var ok_e: bool = _preserves_reach(doc, reach_snap) and _all_targets_reachable(doc, reachable_targets)
			if ok_e:
				eroded += 1
				protected[p] = true
				eroded_rubble_pts.append(p + (cc["inward"] as Vector2i))
			else:
				walls.erase(p)
				elev[p] = prev_e

	# 2. Chapter-native decor_props along unprotected perimeter wall edges
	var decor_arr: Array = doc["decor_props"]
	var decor_pts: Array[Vector2i] = []
	for dp_raw in decor_arr:
		decor_pts.append((dp_raw as Dictionary).get("pos", Vector2i(-1, -1)) as Vector2i)
	var target_decor: int = clampi(int(playable_tiles / 50), 6, 16)
	if decor_arr.size() < target_decor:
		var edge_cands: Array = []
		for y in range(2, mh - 2):
			for x in range(2, mw - 2):
				var p := Vector2i(x, y)
				if protected.has(p) or walls.has(p) or chasms.has(p):
					continue
				var w_sum := Vector2.ZERO
				var w_n := 0
				for d4 in DIRS_4:
					if walls.has(p + d4) and str(walls[p + d4]) == "SOLID_STONE":
						w_sum += Vector2(float(d4.x), float(d4.y))
						w_n += 1
				if w_n >= 1:
					var off := Vector2(clampf(w_sum.x * 6.0, -7.0, 7.0), clampf(w_sum.y * 5.0, -5.0, 5.0))
					edge_cands.append({"pos": p, "offset": off, "w_n": w_n})
		_shuffle_arr(edge_cands, use_rng)
		edge_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["w_n"]) > int(b["w_n"]))
		var pool: Array[String] = _chapter_decor_pool(chap)
		for ec_raw in edge_cands:
			if decor_arr.size() >= target_decor:
				break
			var ec: Dictionary = ec_raw as Dictionary
			var p: Vector2i = ec["pos"] as Vector2i
			var too_close := false
			for ep_d in decor_pts:
				if absi(p.x - ep_d.x) + absi(p.y - ep_d.y) < 3:
					too_close = true
					break
			if too_close:
				continue
			var kind_d: String = pool[added_decor % pool.size()]
			decor_arr.append({"pos": p, "kind": kind_d, "offset": ec["offset"] as Vector2})
			decor_pts.append(p)
			added_decor += 1

	# 3. Contextual floor_scars (SCORCH, RUBBLE, BONES)
	var scars_arr: Array = doc["floor_scars"]
	var scar_pts: Dictionary = {}
	for sc_raw in scars_arr:
		scar_pts[(sc_raw as Dictionary).get("pos", Vector2i(-1, -1)) as Vector2i] = true
	var target_scars: int = clampi(int(playable_tiles / 45), 6, 16)
	if scars_arr.size() < target_scars:
		var scar_cands: Array = []
		var scar_cand_seen: Dictionary = {}
		var push_scar := func(p: Vector2i, kind_s: String) -> void:
			if not _in_playable(p, mw, mh) or walls.has(p) or chasms.has(p):
				return
			if p == pp or p == sp or scar_pts.has(p) or scar_cand_seen.has(p):
				return
			scar_cand_seen[p] = true
			scar_cands.append({"pos": p, "kind": kind_s})
		for rp in eroded_rubble_pts:
			push_scar.call(rp, "RUBBLE")
		for wp_k in walls.keys():
			if str(walls[wp_k]) == "CRACKED_WALL":
				var cw: Vector2i = wp_k as Vector2i
				for d4 in DIRS_4:
					push_scar.call(cw + d4, "RUBBLE")
		for ob_raw in doc["obstacles"]:
			var ob: Dictionary = ob_raw as Dictionary
			var ok: String = str(ob.get("kind", ""))
			var op: Vector2i = ob.get("pos", Vector2i(-1, -1)) as Vector2i
			if ok == "FLAME_VENT":
				push_scar.call(op, "SCORCH")
				for d4 in DIRS_4:
					push_scar.call(op + d4, "SCORCH")
			elif ok == "FORGE_PISTON":
				push_scar.call(op, "RUBBLE")
				for d4 in DIRS_4:
					push_scar.call(op + d4, "RUBBLE")
			elif ok == "SAW_TRACK":
				push_scar.call(op, "BONES")
		for pr_raw in doc["props"]:
			var pr_s: Dictionary = pr_raw as Dictionary
			var pk_s: String = str(pr_s.get("prop_kind", ""))
			var pp_s: Vector2i = pr_s.get("pos", Vector2i(-1, -1)) as Vector2i
			if pk_s == "BRAZIER":
				for d4 in DIRS_4:
					push_scar.call(pp_s + d4, "SCORCH")
			elif pk_s == "CRUMBLING_PILLAR":
				for d4 in DIRS_4:
					push_scar.call(pp_s + d4, "RUBBLE")
		for ch_raw in doc["chandeliers"]:
			var chp_s: Vector2i = (ch_raw as Dictionary).get("pos", Vector2i(-1, -1)) as Vector2i
			for d4 in DIRS_4:
				push_scar.call(chp_s + d4, "BONES")
		for wl_k in (doc["weak_ledges"] as Dictionary).keys():
			var wlp_s: Vector2i = wl_k as Vector2i
			for d4 in DIRS_4:
				push_scar.call(wlp_s + d4, "RUBBLE")
		for sl_raw in doc["scenic_landmarks"]:
			var sl: Dictionary = sl_raw as Dictionary
			if str(sl.get("kind", "")) in ["BLAST_FURNACE", "CASTING_BED", "SLAG_CHANNEL"]:
				var sp_l: Vector2i = sl.get("pos", Vector2i(-1, -1)) as Vector2i
				for d4 in DIRS_4:
					push_scar.call(sp_l + d4, "SCORCH")
		for sp_k in surfaces.keys():
			var sk: String = str(surfaces[sp_k])
			if sk == "OIL":
				for d4 in DIRS_4:
					push_scar.call((sp_k as Vector2i) + d4, "SCORCH")
			elif sk == "ACID":
				for d4 in DIRS_4:
					push_scar.call((sp_k as Vector2i) + d4, "BONES")
		for tr_raw in doc["traps"]:
			var trp: Vector2i = (tr_raw as Dictionary).get("pos", Vector2i(-1, -1)) as Vector2i
			for d4 in DIRS_4:
				push_scar.call(trp + d4, "BONES")
		for ch_k in chasms.keys():
			var chp: Vector2i = ch_k as Vector2i
			for d4 in DIRS_4:
				push_scar.call(chp + d4, "BONES")
		_shuffle_arr(scar_cands, use_rng)
		for sc_raw in scar_cands:
			if scars_arr.size() >= target_scars:
				break
			var sc: Dictionary = sc_raw as Dictionary
			var scp: Vector2i = sc["pos"] as Vector2i
			var close_s := false
			for ex_k in scar_pts.keys():
				if absi(scp.x - (ex_k as Vector2i).x) + absi(scp.y - (ex_k as Vector2i).y) < 2:
					close_s = true
					break
			if close_s:
				continue
			scars_arr.append({"pos": scp, "kind": str(sc["kind"])})
			scar_pts[scp] = true
			added_scars += 1
		# Ensure at least 4-6 scars when map is sparse (Pillar 10 craft_hits threshold >= 4)
		var min_scars: int = mini(target_scars, 6)
		if scars_arr.size() < min_scars:
			var fallback_pts: Array[Vector2i] = []
			for y in range(2, mh - 2):
				for x in range(2, mw - 2):
					var p := Vector2i(x, y)
					if not protected.has(p) and not walls.has(p) and not chasms.has(p) and not scar_pts.has(p):
						fallback_pts.append(p)
			_shuffle_arr(fallback_pts, use_rng)
			for fp in fallback_pts:
				if scars_arr.size() >= min_scars:
					break
				var close_f := false
				for ex_k in scar_pts.keys():
					if absi(fp.x - (ex_k as Vector2i).x) + absi(fp.y - (ex_k as Vector2i).y) < 3:
						close_f = true
						break
				if close_f:
					continue
				scars_arr.append({"pos": fp, "kind": "RUBBLE"})
				scar_pts[fp] = true
				added_scars += 1

	# 4. Dual-temperature clerestory_spots (cool #b8dcff vs warm #ffd48a, spaced >= 4t)
	var clere_arr: Array = doc["clerestory_spots"]
	var cool_col := Color("#b8dcff")
	cool_col.a = 0.25
	var warm_col := Color("#ffd48a")
	warm_col.a = 0.27
	var has_cool := false
	var has_warm := false
	var light_pts: Array[Vector2i] = []
	for cl_raw in clere_arr:
		var cl: Dictionary = cl_raw as Dictionary
		light_pts.append(cl.get("pos", Vector2i(-1, -1)) as Vector2i)
		var cc: Color = cl.get("color", cool_col) as Color
		if cc.b >= cc.r + 0.06:
			has_cool = true
		if cc.r >= cc.b + 0.08:
			has_warm = true

	var cool_cands: Array[Vector2i] = [pp]
	var warm_cands: Array[Vector2i] = [sp]
	for sp_k in surfaces.keys():
		if str(surfaces[sp_k]) in ["WET", "ICE"]:
			cool_cands.append(sp_k as Vector2i)
	for wh_k in (doc["wall_hazards"] as Dictionary).keys():
		var whp: Vector2i = wh_k as Vector2i
		var wh0: Dictionary = doc["wall_hazards"][whp] as Dictionary
		var front: Vector2i = whp + (wh0.get("flow_dir", Vector2i(0, 1)) as Vector2i)
		if str(wh0.get("kind", "")) == "WATER_GRATE":
			cool_cands.append(front)
		else:
			warm_cands.append(front)
	for pr_raw in doc["props"]:
		var pr: Dictionary = pr_raw as Dictionary
		var pk: String = str(pr.get("prop_kind", ""))
		if pk == "BRAZIER":
			warm_cands.append(pr.get("pos", sp) as Vector2i)
		elif pk in ["PRISM", "SHRINE"]:
			cool_cands.append(pr.get("pos", pp) as Vector2i)
	for sl_raw in doc["scenic_landmarks"]:
		var sl: Dictionary = sl_raw as Dictionary
		var sk: String = str(sl.get("kind", ""))
		if sk in ["BLAST_FURNACE", "CASTING_BED", "MOLTEN_CASCADE"]:
			warm_cands.append((sl.get("pos", sp) as Vector2i) + (sl.get("dir", Vector2i(0, 1)) as Vector2i))
		elif sk == "SCENIC_WATERFALL":
			cool_cands.append((sl.get("pos", pp) as Vector2i) + (sl.get("dir", Vector2i(0, 1)) as Vector2i))
	for ob_raw in doc["obstacles"]:
		var ob: Dictionary = ob_raw as Dictionary
		if str(ob.get("kind", "")) in ["FLAME_VENT", "FORGE_PISTON"]:
			warm_cands.append(ob.get("pos", sp) as Vector2i)
	for y in range(3, mh - 3, 4):
		for x in range(3, mw - 3, 5):
			var p := Vector2i(x, y)
			if not walls.has(p) and not chasms.has(p):
				if int(elev.get(p, 1)) >= 2:
					cool_cands.append(p)
				else:
					warm_cands.append(p)

	var try_place_light := func(cands: Array[Vector2i], col: Color) -> bool:
		for c in cands:
			if not _in_playable(c, mw, mh) or walls.has(c):
				continue
			var ok_sp := true
			for lp in light_pts:
				if (c - lp).length() < 4.0:
					ok_sp = false
					break
			if ok_sp:
				clere_arr.append({"pos": c, "color": col})
				light_pts.append(c)
				return true
		return false

	var target_lights: int = clampi(int(playable_tiles / 75), 4, 10)
	if not has_cool and try_place_light.call(cool_cands, cool_col):
		has_cool = true
		added_lights += 1
	if not has_warm and try_place_light.call(warm_cands, warm_col):
		has_warm = true
		added_lights += 1
	var prefer_cool := not has_cool
	for _it in range(target_lights * 2):
		if clere_arr.size() >= target_lights:
			break
		var placed := false
		if prefer_cool:
			placed = try_place_light.call(cool_cands, cool_col) or try_place_light.call(warm_cands, warm_col)
		else:
			placed = try_place_light.call(warm_cands, warm_col) or try_place_light.call(cool_cands, cool_col)
		if not placed:
			break
		added_lights += 1
		prefer_cool = not prefer_cool

	# 5. Named room_meta wings (if empty)
	var room_meta: Array = doc["room_meta"]
	if room_meta.is_empty():
		var names: Array[String] = _chapter_wing_names(chap)
		var iw: int = maxi(4, mw - 4)
		var ih: int = maxi(4, mh - 4)
		var hw: int = maxi(2, int(iw / 2))
		var hh: int = maxi(2, int(ih / 2))
		var rects: Array[Rect2i] = [
			Rect2i(2, 2, hw, hh),
			Rect2i(2 + hw, 2, maxi(2, iw - hw), hh),
			Rect2i(2, 2 + hh, hw, maxi(2, ih - hh)),
			Rect2i(2 + hw, 2 + hh, maxi(2, iw - hw), maxi(2, ih - hh)),
		]
		for i in range(4):
			room_meta.append({"name": names[i], "rect": rects[i]})
			added_rooms += 1

	# 6. Grounded accident_challenges (if < 2)
	var chals: Array = doc["accident_challenges"]
	if chals.size() < 2:
		var have_ids: Dictionary = {}
		for c_raw in chals:
			have_ids[str((c_raw as Dictionary).get("id", ""))] = true
		var obs_kinds: Dictionary = {}
		for ob_raw in doc["obstacles"]:
			obs_kinds[str((ob_raw as Dictionary).get("kind", ""))] = true
		var prop_counts: Dictionary = {}
		for pr_raw in doc["props"]:
			var pk: String = str((pr_raw as Dictionary).get("prop_kind", ""))
			prop_counts[pk] = int(prop_counts.get(pk, 0)) + 1
		var has_oil: bool = int(prop_counts.get("OIL_CASK", 0)) > 0
		var has_water := false
		for sp_k in surfaces.keys():
			if str(surfaces[sp_k]) == "OIL":
				has_oil = true
			elif str(surfaces[sp_k]) == "WET":
				has_water = true
		for wh_k in (doc["wall_hazards"] as Dictionary).keys():
			var wk: String = str((doc["wall_hazards"][wh_k] as Dictionary).get("kind", ""))
			if wk == "OIL_PIPE":
				has_oil = true
			elif wk == "WATER_GRATE":
				has_water = true
		var has_fire: bool = int(prop_counts.get("BRAZIER", 0)) > 0 or obs_kinds.has("FLAME_VENT")
		var has_overseer := false
		for m_raw in doc["monsters"]:
			if bool((m_raw as Dictionary).get("is_overseer", false)):
				has_overseer = true
				break

		var pool_c: Array[Dictionary] = []
		if not (doc["chandeliers"] as Array).is_empty():
			pool_c.append({"id": "chandelier_kill", "title": "Lights Out", "desc": "Crush a foe beneath a dropped Hanging Chandelier", "reward_slag": 60, "done": false})
		if obs_kinds.has("FORGE_PISTON"):
			pool_c.append({"id": "piston_crush", "title": "Forge Stamped", "desc": "Crush a foe beneath an Obsidian Forge Drop-Hammer", "reward_slag": 60, "done": false})
		if obs_kinds.has("BELLOWS_DAMPER") or (has_water and (obs_kinds.has("FLAME_VENT") or obs_kinds.has("SLAG_SLUICE"))):
			pool_c.append({"id": "thermal_shock", "title": "Thermal Shock", "desc": "Trigger an Over-Stoke flare or Quench Steam cataclysm on a foe", "reward_slag": 65, "done": false})
		if not (doc["wooden_bridges"] as Dictionary).is_empty():
			pool_c.append({"id": "bridge_kill", "title": "Timber!", "desc": "Drop a foe into the abyss by collapsing a Wooden Bridge", "reward_slag": 60, "done": false})
		if obs_kinds.has("CRUMBLING_SLAB") or obs_kinds.has("SAW_TRACK"):
			pool_c.append({"id": "saw_or_crumble", "title": "Plate Sheared", "desc": "Drop a foe via Crumbling Slab or knock them into a Rail Saw", "reward_slag": 60, "done": false})
		if int(prop_counts.get("CRUMBLING_PILLAR", 0)) >= 2:
			pool_c.append({"id": "domino_kill", "title": "Domino Effect", "desc": "Crush a foe with a toppling Crumbling Pillar chain", "reward_slag": 60, "done": false})
		if has_oil and has_fire:
			pool_c.append({"id": "oil_ignite", "title": "Flash Point", "desc": "Ignite an Oil slick or Pitch Cask to incinerate a patrol", "reward_slag": 60, "done": false})
		if int(prop_counts.get("PRISM", 0)) > 0 or obs_kinds.has("SHOCK_COIL"):
			pool_c.append({"id": "prism_shock", "title": "Arc Conductor", "desc": "Deflect a beam through a Prism or shock a foe in conductive water", "reward_slag": 60, "done": false})
		if not chasms.is_empty() or not (doc["weak_ledges"] as Dictionary).is_empty():
			pool_c.append({"id": "gravity_drop", "title": "Mind the Gap", "desc": "Shove or drop a foe into an abyssal chasm or off a weak ledge", "reward_slag": 60, "done": false})
		if has_overseer:
			pool_c.append({"id": "clean_overseer", "title": "Clean Accident", "desc": "Eliminate the Overseer VIP using an environmental hazard", "reward_slag": 75, "done": false})
		pool_c.append({"id": "friendly_fire", "title": "Et Tu?", "desc": "Trick a guard into triggering Friendly Fire or an enemy trap", "reward_slag": 55, "done": false})

		for cand_c in pool_c:
			if chals.size() >= 2:
				break
			var cid: String = str(cand_c["id"])
			if not have_ids.has(cid):
				chals.append(cand_c)
				have_ids[cid] = true
				added_challenges += 1

	var msg: String = "Auto-Dress: eroded %d corners, +%d decor, +%d scars, +%d lights, +%d wings, +%d challenges." % [eroded, added_decor, added_scars, added_lights, added_rooms, added_challenges]
	return {
		"ok": true,
		"added_decor": added_decor,
		"added_scars": added_scars,
		"added_lights": added_lights,
		"eroded": eroded,
		"added_rooms": added_rooms,
		"added_challenges": added_challenges,
		"msg": msg,
	}

# ------------------------------------------------------------------------------
# 4. Auto-Escalate Difficulties (Standard -> Hard -> Apex)
# ------------------------------------------------------------------------------

static func _chapter_conditions(chap: int) -> Dictionary:
	match chap:
		1: return {"1": "CLEAR", "2": "PRESSURIZED", "3": "OIL_SEEP"}
		2: return {"1": "CLEAR", "2": "OIL_SEEP", "3": "VOLATILE_AIR"}
		3: return {"1": "CLEAR", "2": "PRESSURIZED", "3": "RIME_DRAFT"}
		4: return {"1": "CLEAR", "2": "RIME_DRAFT", "3": "VOLATILE_AIR"}
		5: return {"1": "CLEAR", "2": "OIL_SEEP", "3": "VOLATILE_AIR"}
		_: return {"1": "CLEAR", "2": "VOLATILE_AIR", "3": "RIME_DRAFT"}

static func _valid_condition_ids() -> Dictionary:
	var out: Dictionary = {}
	for cd in DioramaLib.CONDITIONS:
		out[str((cd as Dictionary).get("id", ""))] = true
	return out

static func _diff_roster_sig(mons: Array, diff: int) -> String:
	var parts: Array[String] = []
	for raw in mons:
		var m: Dictionary = raw as Dictionary
		if Schema._passes_diff(m, diff):
			parts.append("%s:%s:%s" % [str(m.get("archetype", "")), str(m.get("pos", "")), "V" if bool(m.get("is_overseer", false)) else "g"])
	parts.sort()
	return "|".join(PackedStringArray(parts))

static func _find_safe_guard_tile(doc: Dictionary, rng: RandomNumberGenerator) -> Vector2i:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var doors: Dictionary = doc["doors"]
	var ramps: Dictionary = doc["ramps"]
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var sp: Vector2i = doc.get("stairs_pos", Vector2i(mw - 4, 4))
	var occ: Dictionary = _collect_entity_tiles(doc)
	for ob_raw in doc["obstacles"]:
		for lp in Schema._trace_obs_lane_static(doc, ob_raw as Dictionary):
			occ[lp] = true

	var cands: Array[Vector2i] = []
	for y in range(2, mh - 2):
		for x in range(2, mw - 2):
			var p := Vector2i(x, y)
			if walls.has(p) or chasms.has(p) or doors.has(p) or ramps.has(p) or occ.has(p):
				continue
			if (p - pp).length() <= 7.0:
				continue
			if (p - sp).length() < 2.0:
				continue
			cands.append(p)
	if cands.is_empty():
		return Vector2i(-1, -1)
	_shuffle_arr(cands, rng)
	return cands[0]

static func _build_short_patrol(doc: Dictionary, start_p: Vector2i) -> Array:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var doors: Dictionary = doc["doors"]
	var elev: Dictionary = doc["elevation"]
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var se: int = int(elev.get(start_p, 1))
	for d4 in DIRS_4:
		var furthest: Vector2i = start_p
		for step in range(1, 4):
			var q: Vector2i = start_p + d4 * step
			if not _in_playable(q, mw, mh) or walls.has(q) or chasms.has(q) or doors.has(q):
				break
			if int(elev.get(q, 1)) != se or (q - pp).length() <= 7.0:
				break
			furthest = q
		if furthest != start_p:
			return [start_p, furthest]
	return []

static func _try_add_native_obstacle(doc: Dictionary, min_d: int, max_d: int, phase_off: float, depth: int, rng: RandomNumberGenerator) -> bool:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var doors: Dictionary = doc["doors"]
	var ramps: Dictionary = doc["ramps"]
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var sp: Vector2i = doc.get("stairs_pos", Vector2i(mw - 4, 4))
	var occ: Dictionary = _collect_entity_tiles(doc)
	for ob_raw in doc["obstacles"]:
		for lp in Schema._trace_obs_lane_static(doc, ob_raw as Dictionary):
			occ[lp] = true

	var pref_kinds: Array[String] = ["FORGE_PISTON", "FLAME_VENT", "SHOCK_COIL", "SAW_TRACK", "SEAL_LOCK"]
	var chosen_kind := ""
	for k in pref_kinds:
		if Schema.is_obstacle_native_to_chapter(k, depth) != "ANACHRONISTIC":
			chosen_kind = k
			break
	if chosen_kind == "":
		return false

	var cands: Array[Vector2i] = []
	for y in range(2, mh - 2):
		for x in range(2, mw - 2):
			var p := Vector2i(x, y)
			if walls.has(p) or chasms.has(p) or doors.has(p) or ramps.has(p) or occ.has(p):
				continue
			if (p - pp).length() < 4.5 or (p - sp).length() < 2.5:
				continue
			if chosen_kind == "SEAL_LOCK" and ((p - sp).length() < 7.0 or (p - pp).length() < 5.5):
				continue
			cands.append(p)
	if cands.is_empty():
		return false
	_shuffle_arr(cands, rng)

	var odef: Dictionary = Schema.get_obstacle_def(chosen_kind)
	var obs: Array = doc["obstacles"]
	var snap: Dictionary = _snapshot_reach(doc)

	for p in cands:
		if chosen_kind in LANE_OBSTACLE_KINDS:
			var want_len: int = clampi(int(odef["default_length"]), 2, 4)
			for d4 in DIRS_4:
				var ob_c: Dictionary = {
					"id": _unique_id(doc, "obs", obs.size() + 100),
					"kind": chosen_kind,
					"pos": p,
					"dir": d4,
					"length": want_len,
					"period": maxf(3.0, float(odef["default_period"])),
					"active_dur": float(odef["default_active"]),
					"phase": snappedf(phase_off, 0.01),
					"damage": int(odef["default_damage"]),
					"linked_switch_pos": Vector2i(-1, -1),
					"start_open": false,
					"min_diff": min_d,
					"max_diff": max_d,
				}
				var lane: Array[Vector2i] = Schema._trace_obs_lane_static(doc, ob_c)
				if lane.size() < 2:
					continue
				var lane_ok := true
				for lp in lane:
					if lp == pp or lp == sp or walls.has(lp) or doors.has(lp) or chasms.has(lp):
						lane_ok = false
						break
				if not lane_ok:
					continue
				ob_c["length"] = lane.size()
				obs.append(ob_c)
				if _preserves_reach(doc, snap):
					return true
				obs.pop_back()
		else:
			var ob_s: Dictionary = {
				"id": _unique_id(doc, "obs", obs.size() + 100),
				"kind": chosen_kind,
				"pos": p,
				"dir": Vector2i(0, 1),
				"length": 1,
				"period": float(odef["default_period"]),
				"active_dur": float(odef["default_active"]),
				"phase": snappedf(phase_off, 0.01),
				"damage": int(odef["default_damage"]),
				"linked_switch_pos": Vector2i(-1, -1),
				"start_open": false,
				"min_diff": min_d,
				"max_diff": max_d,
			}
			obs.append(ob_s)
			if _preserves_reach(doc, snap):
				return true
			obs.pop_back()
	return false

static func auto_escalate_difficulties(doc: Dictionary, rng: RandomNumberGenerator = null) -> Dictionary:
	_ensure_containers(doc)
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var use_rng: RandomNumberGenerator = rng
	if use_rng == null:
		use_rng = RandomNumberGenerator.new()
		use_rng.seed = int(hash("esc_%s_%d_%d" % [str(doc.get("id", "map")), mw, mh]))

	var depth: int = clampi(int(doc.get("biome_depth", 1)), 1, 18)
	var chap: int = Schema.get_chapter_for_depth(depth)
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var changed := 0
	var notes: Array[String] = []

	# 1. Tighten freebie Oil Casks / Prisms / Shrines so pr3 < pr1
	var props: Array = doc["props"]
	var pr1 := 0
	var pr3 := 0
	for raw in props:
		var pr: Dictionary = raw as Dictionary
		if Schema._passes_diff(pr, 1):
			pr1 += 1
		if Schema._passes_diff(pr, 3):
			pr3 += 1
	if pr3 >= pr1:
		var tightened := 0
		var casks_d1: Array[Dictionary] = []
		var prisms_d1: Array[Dictionary] = []
		var shrines_d1: Array[Dictionary] = []
		for raw in props:
			var pr: Dictionary = raw as Dictionary
			if int(pr.get("min_diff", 1)) <= 1 and int(pr.get("max_diff", 3)) >= 3:
				var pk: String = str(pr.get("prop_kind", ""))
				if pk == "OIL_CASK":
					casks_d1.append(pr)
				elif pk == "PRISM":
					prisms_d1.append(pr)
				elif pk == "SHRINE":
					shrines_d1.append(pr)
		var max_tighten := 2 if casks_d1.size() >= 3 else 1
		for pr_c in casks_d1:
			if tightened >= max_tighten:
				break
			pr_c["max_diff"] = 1 if tightened == 0 else 2
			tightened += 1
		if tightened == 0 and shrines_d1.size() >= 2:
			shrines_d1[shrines_d1.size() - 1]["max_diff"] = 2
			tightened += 1
		if tightened == 0 and prisms_d1.size() >= 2:
			prisms_d1[prisms_d1.size() - 1]["max_diff"] = 2
			tightened += 1
		if tightened > 0:
			changed += tightened
			notes.append("tightened %d prop(s)" % tightened)

	# 2. Escalating 3-distinct difficulty_conditions
	var valid_c: Dictionary = _valid_condition_ids()
	var cond_map: Dictionary = doc["difficulty_conditions"]
	var c1: String = str(cond_map.get("1", "CLEAR"))
	var c2: String = str(cond_map.get("2", "CLEAR"))
	var c3: String = str(cond_map.get("3", "CLEAR"))
	var distinct_c: Dictionary = {}
	for cs in [c1, c2, c3]:
		if valid_c.has(cs):
			distinct_c[cs] = true
	if distinct_c.size() < 3 or c1 != "CLEAR":
		doc["difficulty_conditions"] = _chapter_conditions(chap)
		changed += 1
		notes.append("set 3 chapter conditions")

	# 3. Escalate obstacles: o2 > o1 and o3 > o2
	var obs: Array = doc["obstacles"]
	var o1 := 0
	var o2 := 0
	var o3 := 0
	for raw in obs:
		var ob: Dictionary = raw as Dictionary
		if Schema._passes_diff(ob, 1): o1 += 1
		if Schema._passes_diff(ob, 2): o2 += 1
		if Schema._passes_diff(ob, 3): o3 += 1
	if o2 <= o1:
		if _try_add_native_obstacle(doc, 2, 3, 1.1, depth, use_rng):
			o2 += 1
			o3 += 1
			changed += 1
			notes.append("+1 [H+] obstacle")
	if o3 <= o2:
		if _try_add_native_obstacle(doc, 3, 3, 2.2, depth, use_rng):
			o3 += 1
			changed += 1
			notes.append("+1 [A] obstacle")

	# 4. Escalate guards: sig2 != sig1 and sig3 != sig2 (strictly > 7.0t from player_pos!)
	var mons: Array = doc["monsters"]
	var sig1: String = _diff_roster_sig(mons, 1)
	var sig2: String = _diff_roster_sig(mons, 2)
	var sig3: String = _diff_roster_sig(mons, 3)

	if sig2 == sig1:
		var upgraded := false
		for i in range(mons.size()):
			var m0: Dictionary = mons[i] as Dictionary
			if str(m0.get("archetype", "")) == "GOBLIN" and not bool(m0.get("is_overseer", false)):
				if int(m0.get("min_diff", 1)) == 1 and int(m0.get("max_diff", 3)) == 3:
					var mp: Vector2i = m0.get("pos", Vector2i(-1, -1)) as Vector2i
					if (mp - pp).length() > 7.0:
						m0["max_diff"] = 1
						var sw_stats: Dictionary = Schema._default_monster_stats("SHIELD_WARDEN")
						var clone: Dictionary = m0.duplicate(true)
						clone["id"] = _unique_id(doc, "mon", mons.size() + 200)
						clone["archetype"] = "SHIELD_WARDEN"
						clone["name"] = str(sw_stats["name"])
						clone["hp"] = int(sw_stats["hp"])
						clone["atk"] = int(sw_stats["atk"])
						clone["armor"] = int(sw_stats["armor"])
						clone["min_diff"] = 2
						clone["max_diff"] = 3
						mons.append(clone)
						upgraded = true
						changed += 1
						notes.append("upgraded Goblin -> [H+] Shield Warden")
						break
		if not upgraded:
			var gp2: Vector2i = _find_safe_guard_tile(doc, use_rng)
			if gp2 != Vector2i(-1, -1):
				var defs2: Dictionary = Schema._default_monster_stats("SHIELD_WARDEN")
				mons.append({
					"id": _unique_id(doc, "mon", mons.size() + 200),
					"name": str(defs2["name"]),
					"archetype": "SHIELD_WARDEN",
					"pos": gp2,
					"hp": int(defs2["hp"]),
					"atk": int(defs2["atk"]),
					"armor": int(defs2["armor"]),
					"is_overseer": false,
					"patrol_pts": _build_short_patrol(doc, gp2),
					"min_diff": 2,
					"max_diff": 3,
				})
				changed += 1
				notes.append("+1 [H+] Shield Warden")

	sig2 = _diff_roster_sig(mons, 2)
	sig3 = _diff_roster_sig(mons, 3)
	if sig3 == sig2:
		var gp3: Vector2i = _find_safe_guard_tile(doc, use_rng)
		if gp3 != Vector2i(-1, -1):
			var arch3 := "MARKSMAN"
			if chap == 5:
				arch3 = "FOUNDRY_BRUTE"
			elif chap == 4 or chap == 6:
				arch3 = "ARC_ZEALOT"
			var defs3: Dictionary = Schema._default_monster_stats(arch3)
			mons.append({
				"id": _unique_id(doc, "mon", mons.size() + 300),
				"name": str(defs3["name"]),
				"archetype": arch3,
				"pos": gp3,
				"hp": int(defs3["hp"]),
				"atk": int(defs3["atk"]),
				"armor": int(defs3["armor"]),
				"is_overseer": false,
				"patrol_pts": _build_short_patrol(doc, gp3),
				"min_diff": 3,
				"max_diff": 3,
			})
			changed += 1
			notes.append("+1 [A] %s" % arch3)

	var msg: String = ("Auto-Escalate: " + ", ".join(PackedStringArray(notes)) + ".") if changed > 0 else "Difficulty escalation already complete across Standard / Hard / Apex."
	return {"ok": true, "changed": changed, "msg": msg}

# ------------------------------------------------------------------------------
# 5. Snap Obstacles to Staggered Wave (0 / P/n / 2P/n)
# ------------------------------------------------------------------------------

static func snap_obstacles_to_wave(doc: Dictionary, anchor: Vector2i, kind: String = "", radius: float = 10.0) -> Dictionary:
	_ensure_containers(doc)
	var obs: Array = doc["obstacles"]
	var target_kind: String = kind
	var anchor_ob: Dictionary = {}

	if target_kind == "":
		var best_d := 99999.0
		for raw in obs:
			var ob: Dictionary = raw as Dictionary
			var ok: String = str(ob.get("kind", ""))
			if not (ok in PERIODIC_OBSTACLE_KINDS):
				continue
			var op: Vector2i = ob.get("pos", Vector2i(-1, -1)) as Vector2i
			var d: float = (op - anchor).length()
			if op == anchor:
				anchor_ob = ob
				target_kind = ok
				break
			if d <= radius and d < best_d:
				best_d = d
				anchor_ob = ob
				target_kind = ok
	else:
		for raw in obs:
			var ob: Dictionary = raw as Dictionary
			if str(ob.get("kind", "")) == target_kind and (ob.get("pos", Vector2i(-1, -1)) as Vector2i) == anchor:
				anchor_ob = ob
				break

	if target_kind == "":
		return {"ok": false, "count": 0, "period": 0.0, "msg": "No periodic obstacles found within %.1f tiles." % radius}

	var matches: Array[Dictionary] = []
	for raw in obs:
		var ob: Dictionary = raw as Dictionary
		if str(ob.get("kind", "")) != target_kind:
			continue
		var op: Vector2i = ob.get("pos", Vector2i(-1, -1)) as Vector2i
		if (op - anchor).length() <= radius:
			matches.append(ob)

	if matches.is_empty():
		return {"ok": false, "count": 0, "period": 0.0, "msg": "No %s obstacles within %.1f tiles." % [target_kind, radius]}

	var min_x := 999999
	var max_x := -999999
	var min_y := 999999
	var max_y := -999999
	for ob in matches:
		var op: Vector2i = ob.get("pos", Vector2i.ZERO) as Vector2i
		min_x = mini(min_x, op.x)
		max_x = maxi(max_x, op.x)
		min_y = mini(min_y, op.y)
		max_y = maxi(max_y, op.y)
	var sort_x: bool = (max_x - min_x) >= (max_y - min_y)
	matches.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: Vector2i = a.get("pos", Vector2i.ZERO) as Vector2i
		var pb: Vector2i = b.get("pos", Vector2i.ZERO) as Vector2i
		if sort_x:
			return pa.x < pb.x if pa.x != pb.x else pa.y < pb.y
		return pa.y < pb.y if pa.y != pb.y else pa.x < pb.x
	)

	var base_period: float = float(anchor_ob.get("period", matches[0].get("period", 3.3)))
	if target_kind == "SAW_TRACK":
		base_period = maxf(2.9, base_period)
	elif target_kind == "RAIL_SHUTTLE" or target_kind == "FORGE_HOIST":
		var max_act := 0.90
		for ob in matches:
			max_act = maxf(max_act, float(ob.get("active_dur", 0.95)))
		base_period = maxf(base_period, max_act * 2.5)
	else:
		base_period = maxf(1.2, base_period)
	var period_out: float = snappedf(base_period, 0.01)

	var n: int = matches.size()
	for i in range(n):
		matches[i]["period"] = period_out
		matches[i]["phase"] = snappedf(period_out * float(i) / float(n), 0.01)

	return {
		"ok": true,
		"count": n,
		"period": period_out,
		"msg": "Snapped %d %s obstacle(s) to %.2fs staggered wave (step %.2fs)." % [n, target_kind, period_out, period_out / float(n)],
	}
