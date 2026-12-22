extends RefCounted
class_name FluidPhysics

## Mass-Conserving Cellular Fluid & Gravity Drainage Engine for Kinetic Crucible (Godot 4.7)
## Enforces physically coherent liquid behavior:
##   1. Strict volume conservation — liquids NEVER duplicate or spawn infinite oceans.
##   2. Gravity drainage — water & oil on elevated tiers (z=2, z=1) flow steadily to the lowest
##      reachable floor tier (z=0), leaving upper ledges completely dry once drained.
##   3. Temporary waterfalls — cliff & chasm waterfalls exist ONLY while liquid is actively
##      pouring over that edge, tapering and stopping once the upper pool drains.
##   4. Flat hydrostatic equilibrium — liquids equalize smoothly without oscillations or dry holes,
##      settling naturally under surface tension (Oil more viscous than Water).
##   5. Elemental coherence — flowing Water quenches Fire, Lit Braziers, & Burning Barrel fuses;
##      falling Water displaces lighter Oil; Oil ignites on Fire/Braziers; active Waterfalls
##      conduct Electricity between elevation tiers!

const MAX_DRAIN_DIST := 32
const WET_FILM_TICKS := 22
const OIL_FILM_TICKS := 34
const DIRS: Array[Vector2i] = [
	Vector2i(0, 1),  # South (front 3/4 cliffs prioritized on ties)
	Vector2i(1, 0),  # East
	Vector2i(-1, 0), # West
	Vector2i(0, -1), # North
]

static func _elev(elevation: Dictionary, p: Vector2i) -> int:
	return int(elevation.get(p, 1))

static func _is_blocked(p: Vector2i, walls: Dictionary, doors: Dictionary, map_w: int, map_h: int) -> bool:
	if p.x < 0 or p.y < 0 or p.x >= map_w or p.y >= map_h:
		return true
	if walls.has(p):
		return true
	if doors.has(p) and not bool(doors[p].get("open", false)):
		return true
	return false

static func _is_uphill_ramp_from_tier(p: Vector2i, tier_e: int, elevation: Dictionary, ramps: Dictionary) -> bool:
	# A ramp placed on the lower tier (e.g. z=1 connecting z=2 -> z=1) slopes UP above tier_e,
	# so flat liquid on tier_e must NOT flow uphill onto it!
	if not ramps.has(p):
		return false
	if _elev(elevation, p) != tier_e:
		return false
	var rd: Vector2i = ramps[p]
	var low_e: int = _elev(elevation, p + rd)
	var high_e: int = _elev(elevation, p - rd)
	return (low_e == tier_e) and (high_e > tier_e)

static func compute_drainage_field(
	walls: Dictionary,
	chasms: Dictionary,
	doors: Dictionary,
	elevation: Dictionary,
	ramps: Dictionary,
	map_w: int,
	map_h: int,
	max_dist: int = MAX_DRAIN_DIST,
	surfaces: Dictionary = {}
) -> Dictionary:
	# Multi-source BFS on each elevation tier from every tile that borders a strictly lower solid floor.
	# Treats solid ICE walls as frozen dams so liquid routes around them!
	# Does NOT seed from chasms (flat cisterns stay pooled unless reaching lip) and does NOT seed
	# same-elevation ramp foots (so flat floors never pull water uphill onto a ramp!).
	var drain_dist: Dictionary = {}
	var queue: Array[Vector2i] = []

	for y in range(map_h):
		for x in range(map_w):
			var p := Vector2i(x, y)
			if _is_blocked(p, walls, doors, map_w, map_h) or chasms.has(p) or str(surfaces.get(p, "")) == "ICE":
				continue
			var cur_e: int = _elev(elevation, p)
			if _is_uphill_ramp_from_tier(p, cur_e, elevation, ramps):
				continue
			var has_drop: bool = false
			for d in DIRS:
				var np: Vector2i = p + d
				if _is_blocked(np, walls, doors, map_w, map_h) or chasms.has(np) or str(surfaces.get(np, "")) == "ICE":
					continue
				if _elev(elevation, np) < cur_e:
					has_drop = true
					break
			if has_drop:
				drain_dist[p] = 0
				queue.append(p)

	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		var cur_d: int = int(drain_dist[cur])
		if cur_d >= max_dist:
			continue
		var cur_e: int = _elev(elevation, cur)
		for d in DIRS:
			var np: Vector2i = cur + d
			if drain_dist.has(np) or _is_blocked(np, walls, doors, map_w, map_h) or chasms.has(np) or str(surfaces.get(np, "")) == "ICE":
				continue
			if _elev(elevation, np) != cur_e:
				continue
			if _is_uphill_ramp_from_tier(np, cur_e, elevation, ramps):
				continue
			drain_dist[np] = cur_d + 1
			queue.append(np)

	return drain_dist

static func _find_displacement_tile(
	target_pos: Vector2i,
	push_dir: Vector2i,
	displaced_kind: String,
	surfaces: Dictionary,
	walls: Dictionary,
	chasms: Dictionary,
	doors: Dictionary,
	elevation: Dictionary,
	map_w: int,
	map_h: int,
	blocked_incoming: Dictionary,
	quenched_fire_set: Dictionary,
	quenched_brazier_set: Dictionary
) -> Vector2i:
	var target_e: int = _elev(elevation, target_pos)
	var perp := Vector2i(-push_dir.y, push_dir.x)
	var candidates: Array[Vector2i] = [
		target_pos + push_dir,
		target_pos + perp,
		target_pos - perp,
		target_pos - push_dir,
	]
	for cand in candidates:
		if _is_blocked(cand, walls, doors, map_w, map_h):
			continue
		if chasms.has(cand):
			return cand
		if _elev(elevation, cand) > target_e:
			continue
		if blocked_incoming.has(cand):
			continue
		if quenched_fire_set.has(cand) or quenched_brazier_set.has(cand):
			continue
		var ex: String = str(surfaces.get(cand, ""))
		if displaced_kind == "OIL":
			if ex == "" or ex == "OIL" or ex == "BURNING" or ex == "SMOKE" or ex == "STEAM":
				return cand
		else:
			if ex == "" or ex == "WET" or ex == "SMOKE" or ex == "STEAM":
				return cand
	return Vector2i(-1, -1)

static func _find_swap_tile(
	target_pos: Vector2i,
	push_dir: Vector2i,
	incoming_kind: String,
	surfaces: Dictionary,
	walls: Dictionary,
	chasms: Dictionary,
	doors: Dictionary,
	elevation: Dictionary,
	map_w: int,
	map_h: int,
	incoming_water: Dictionary,
	incoming_oil: Dictionary,
	displaced_wet_src: Dictionary,
	displaced_oil_src: Dictionary,
	quenched_fire_set: Dictionary,
	quenched_brazier_set: Dictionary
) -> Vector2i:
	var target_e: int = _elev(elevation, target_pos)
	var perp := Vector2i(-push_dir.y, push_dir.x)
	var candidates: Array[Vector2i] = [
		target_pos + push_dir,
		target_pos + perp,
		target_pos - perp,
		target_pos - push_dir,
	]
	for cand in candidates:
		if _is_blocked(cand, walls, doors, map_w, map_h) or chasms.has(cand):
			continue
		if _elev(elevation, cand) != target_e:
			continue
		if incoming_water.has(cand) or incoming_oil.has(cand):
			continue
		if displaced_wet_src.has(cand) or displaced_oil_src.has(cand):
			continue
		if quenched_fire_set.has(cand) or quenched_brazier_set.has(cand):
			continue
		if str(surfaces.get(cand, "")) == incoming_kind:
			return cand
	return Vector2i(-1, -1)

static func wake_dormant_pool(start: Vector2i, dormant_fluids: Dictionary, elevation: Dictionary = {}) -> void:
	# Wakes a generator pre-placed dormant fluid tile and any orthogonally connected
	# same-elevation dormant tiles in the same pool (leaving distant rooms untouched).
	if not dormant_fluids.has(start):
		return
	var check_elev: bool = not elevation.is_empty()
	var start_e: int = _elev(elevation, start) if check_elev else 1
	var queue: Array[Vector2i] = [start]
	dormant_fluids.erase(start)
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for d in DIRS:
			var np: Vector2i = cur + d
			if not dormant_fluids.has(np):
				continue
			if check_elev and _elev(elevation, np) != start_e:
				continue
			dormant_fluids.erase(np)
			queue.append(np)

static func step_simulation(state: Dictionary) -> Dictionary:
	# Mutates state["surfaces"], state["liquid_volume"], and (when present)
	# state["oil_slick"], state["wet_film"], state["oil_film"], state["dormant_fluids"]
	# in place while strictly conserving BOTH Water and Oil mass!
	# - Water flows steadily downhill & leaves a thin conductive wet_film as it drains.
	# - Oil is viscous and flows at HALF Water's speed (every 2nd fluid_tick, 1u/tick) & leaves a flammable oil_film.
	# - Oil is lighter than Water and FLOATS on top of Water (oil_slick) instead of displacing it!
	var surfaces: Dictionary = state["surfaces"]
	var liquid_volume: Dictionary = state["liquid_volume"]
	var walls: Dictionary = state["walls"]
	var chasms: Dictionary = state["chasms"]
	var doors: Dictionary = state["doors"]
	var elevation: Dictionary = state["elevation"]
	var ramps: Dictionary = state["ramps"]
	var map_w: int = int(state["map_w"])
	var map_h: int = int(state["map_h"])
	var dormant_fluids: Dictionary = state.get("dormant_fluids", {})
	var explored_tiles: Dictionary = state.get("explored_tiles", {})
	var oil_low_visc: bool = bool(state.get("oil_low_viscosity", false))
	var brazier_pos: Dictionary = state.get("brazier_positions", {})
	var burning_casks: Dictionary = state.get("burning_cask_positions", {})
	var oil_slick: Dictionary = state.get("oil_slick", {})
	var wet_film: Dictionary = state.get("wet_film", {})
	var oil_film: Dictionary = state.get("oil_film", {})
	var has_tick: bool = state.has("fluid_tick")
	var fluid_tick: int = int(state.get("fluid_tick", 0))
	var oil_can_flow: bool = oil_low_visc or (not has_tick) or ((fluid_tick % 2) == 0)

	# Wake any dormant generator pre-placed pools that have been explored (and prune stale non-liquid keys).
	if not dormant_fluids.is_empty():
		for dp in dormant_fluids.keys().duplicate():
			if not dormant_fluids.has(dp):
				continue
			var dsk: String = str(surfaces.get(dp, ""))
			if dsk != "WET" and dsk != "OIL" and not oil_slick.has(dp):
				dormant_fluids.erase(dp)
			elif not explored_tiles.is_empty() and explored_tiles.has(dp):
				wake_dormant_pool(dp, dormant_fluids, elevation)

	# Unified two-layer conserved snapshot (collected BEFORE drainage BFS so 0-liquid ticks skip the full-map BFS completely!):
	#   cur_water[p] = Water volume on tile p
	#   cur_oil[p]   = Total Oil volume on tile p (pure OIL on stone OR oil_slick floating on WET!)
	var cur_water: Dictionary = {}
	var cur_oil: Dictionary = {}
	var water_srcs: Array[Vector2i] = []
	var oil_srcs: Array[Vector2i] = []
	var ice_sig: int = 0

	for p in surfaces.keys():
		var sk: String = str(surfaces[p])
		if sk == "WET":
			var wv: int = maxi(1, int(liquid_volume.get(p, 1)))
			cur_water[p] = wv
			if not _is_blocked(p, walls, doors, map_w, map_h) and not dormant_fluids.has(p):
				water_srcs.append(p)
		elif sk == "OIL":
			var ov: int = maxi(1, int(liquid_volume.get(p, 1)))
			cur_oil[p] = ov
			if not _is_blocked(p, walls, doors, map_w, map_h) and not dormant_fluids.has(p):
				oil_srcs.append(p)
		elif sk == "ICE":
			var iv: Vector2i = p
			ice_sig = (ice_sig ^ ((iv.x * 73856093) ^ (iv.y * 19349663))) & 0x7FFFFFFF
	for sp_o in oil_slick.keys().duplicate():
		var sv: int = int(oil_slick[sp_o])
		if sv <= 0:
			oil_slick.erase(sp_o)
			continue
		cur_oil[sp_o] = int(cur_oil.get(sp_o, 0)) + sv
		if not _is_blocked(sp_o, walls, doors, map_w, map_h) and not dormant_fluids.has(sp_o):
			if not oil_srcs.has(sp_o):
				oil_srcs.append(sp_o)

	# Fast exit when zero awake liquids can move on this tick (skips full-map 50x32 drainage BFS completely!)
	if water_srcs.is_empty() and (oil_srcs.is_empty() or not oil_can_flow):
		var fast_wet_v: int = 0
		for wv_f in cur_water.values():
			fast_wet_v += int(wv_f)
		var fast_oil_v: int = 0
		for ov_f in cur_oil.values():
			fast_oil_v += int(ov_f)
		var empty_v2i: Array[Vector2i] = []
		return {
			"active_waterfalls": [],
			"changed_tiles": empty_v2i,
			"newly_wet_tiles": empty_v2i.duplicate(),
			"dried_tiles": empty_v2i.duplicate(),
			"dried_wet_tiles": empty_v2i.duplicate(),
			"dried_oil_tiles": empty_v2i.duplicate(),
			"quenched_fire_tiles": empty_v2i.duplicate(),
			"quenched_brazier_tiles": empty_v2i.duplicate(),
			"quenched_fuse_tiles": empty_v2i.duplicate(),
			"ignited_oil_tiles": empty_v2i.duplicate(),
			"flow_vectors": {},
			"oil_waterfall_rides": empty_v2i.duplicate(),
			"chasm_lost_wet": 0,
			"chasm_lost_oil": 0,
			"total_wet_vol": fast_wet_v,
			"total_oil_vol": fast_oil_v,
		}

	var drain_dist: Dictionary
	if state.get("drain_cache") is Dictionary:
		var dcache: Dictionary = state["drain_cache"]
		var geom_rev: int = int(state.get("geom_rev", -1))
		var closed_d_sig: int = 0
		for dp_c in doors.keys():
			if not bool(doors[dp_c].get("open", false)):
				var dv_c: Vector2i = dp_c
				closed_d_sig = (closed_d_sig ^ ((dv_c.x * 83492791) ^ (dv_c.y * 2971215073))) & 0x7FFFFFFF
		var cache_sig: String = "%d|%d|%d|%d|%d|%d|%d|%d|%d" % [
			map_w, map_h, geom_rev, walls.size(), chasms.size(), ramps.size(),
			elevation.size(), closed_d_sig, ice_sig
		]
		if map_w * map_h <= 256:
			cache_sig += "|%d|%d" % [walls.hash(), elevation.hash()]
		if str(dcache.get("sig", "")) == cache_sig and dcache.get("field") is Dictionary:
			drain_dist = dcache["field"]
		else:
			drain_dist = compute_drainage_field(walls, chasms, doors, elevation, ramps, map_w, map_h, MAX_DRAIN_DIST, surfaces)
			dcache["sig"] = cache_sig
			dcache["field"] = drain_dist
	else:
		drain_dist = compute_drainage_field(walls, chasms, doors, elevation, ramps, map_w, map_h, MAX_DRAIN_DIST, surfaces)

	var sort_top_down := func(a: Vector2i, b: Vector2i) -> bool:
		var ea: int = int(elevation.get(a, 1))
		var eb: int = int(elevation.get(b, 1))
		if ea != eb:
			return ea > eb
		var da: int = int(drain_dist.get(a, 999))
		var db: int = int(drain_dist.get(b, 999))
		if da != db:
			return da < db
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x
	water_srcs.sort_custom(sort_top_down)
	oil_srcs.sort_custom(sort_top_down)

	var water_delta: Dictionary = {}
	var oil_delta: Dictionary = {}
	var incoming_water: Dictionary = {}
	var incoming_oil: Dictionary = {}
	var incoming_w_amt: Dictionary = {}
	var incoming_o_amt: Dictionary = {}
	var disturbed_dormant: Dictionary = {}

	var active_waterfalls: Array = []
	var wf_index: Dictionary = {}
	var flow_vectors: Dictionary = {}
	var quenched_fire_set: Dictionary = {}
	var quenched_brazier_set: Dictionary = {}
	var quenched_fuse_set: Dictionary = {}
	var ignited_oil_set: Dictionary = {}
	var water_drop_targets: Dictionary = {}
	var oil_wf_ride_tiles: Array[Vector2i] = []
	var chasm_lost_wet: int = 0
	var chasm_lost_oil: int = 0

	var record_wf := func(hp: Vector2i, lp: Vector2i, kind: String, amt: int, to_chasm: bool) -> void:
		var k: String = "%d,%d_%d,%d_%s" % [hp.x, hp.y, lp.x, lp.y, kind]
		if wf_index.has(k):
			var idx: int = int(wf_index[k])
			active_waterfalls[idx]["flow"] = int(active_waterfalls[idx]["flow"]) + amt
		else:
			wf_index[k] = active_waterfalls.size()
			active_waterfalls.append({
				"high_p": hp,
				"low_p": lp,
				"kind": kind,
				"flow": amt,
				"to_chasm": to_chasm,
			})

	var record_flow := func(from_p: Vector2i, to_p: Vector2i, kind: String, amt: int, is_drop: bool, to_chasm: bool) -> void:
		if not flow_vectors.has(from_p):
			flow_vectors[from_p] = []
		var arr: Array = flow_vectors[from_p]
		arr.append({"to": to_p, "kind": kind, "amt": amt, "is_drop": is_drop, "to_chasm": to_chasm})

	# ==========================================================================
	# PASS A: WATER FLOW (Slower, realistic pour caps; slips cleanly UNDER Oil!)
	# ==========================================================================
	for p in water_srcs:
		var avail: int = int(cur_water[p])
		var cur_e: int = _elev(elevation, p)
		var has_floating_oil_here: bool = cur_oil.has(p)

		# Standing tile reactions (pure Water quenches Fire/Braziers; Oil on top ignites instead!)
		if brazier_pos.has(p):
			if has_floating_oil_here:
				ignited_oil_set[p] = true
			elif not quenched_brazier_set.has(p):
				quenched_brazier_set[p] = true
				water_delta[p] = int(water_delta.get(p, 0)) - 1
				avail -= 1
		if burning_casks.has(p):
			if has_floating_oil_here:
				ignited_oil_set[p] = true
			else:
				quenched_fuse_set[p] = true
		if avail <= 0:
			continue

		if not dormant_fluids.is_empty():
			for wd_d in DIRS:
				var wd_np: Vector2i = p + wd_d
				if dormant_fluids.has(wd_np) and not _is_blocked(wd_np, walls, doors, map_w, map_h) and _elev(elevation, wd_np) <= cur_e:
					disturbed_dormant[wd_np] = true

		# PRIORITY 1: Direct gravity drops (cliffs, downhill ramps, chasm lips)
		var drop_list: Array = []
		for d in DIRS:
			var np: Vector2i = p + d
			if _is_blocked(np, walls, doors, map_w, map_h):
				continue
			var to_chasm: bool = chasms.has(np)
			var ne: int = -1 if to_chasm else _elev(elevation, np)
			var is_floor_drop: bool = (not to_chasm) and (ne < cur_e)
			var is_ramp_down: bool = (not to_chasm) and ramps.has(p) and (ramps[p] == d) and (ne <= cur_e)
			if not (is_floor_drop or is_ramp_down or to_chasm):
				continue
			if not to_chasm and str(surfaces.get(np, "")) == "ICE":
				continue
			var prio: int = (20 + (cur_e - ne)) if is_floor_drop else (10 if is_ramp_down else 5)
			drop_list.append({"np": np, "d": d, "prio": prio, "to_chasm": to_chasm, "is_floor_drop": is_floor_drop, "is_ramp_down": is_ramp_down})

		if not drop_list.is_empty() and avail > 0:
			drop_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a["prio"]) > int(b["prio"])
			)
			# Slower, deliberate Water pour: 1u/tick (2u/tick on deep surges >= 4; chasm lips still drain smoothly)
			var pour_cap: int = mini(avail, 2 if avail >= 4 else (2 if bool(drop_list[0]["to_chasm"]) else 1))
			var alloc: Array[int] = []
			alloc.resize(drop_list.size())
			for i in range(alloc.size()):
				alloc[i] = 0
			var rem_pour: int = pour_cap
			var rr: int = 0
			while rem_pour > 0:
				alloc[rr] += 1
				rem_pour -= 1
				rr = (rr + 1) % drop_list.size()

			for i in range(drop_list.size()):
				var amt: int = alloc[i]
				if amt <= 0:
					continue
				var item: Dictionary = drop_list[i]
				var np: Vector2i = item["np"]
				var drop_d: Vector2i = item["d"]
				var to_chasm: bool = bool(item["to_chasm"])
				var is_floor_drop: bool = bool(item["is_floor_drop"])
				var is_ramp_down: bool = bool(item.get("is_ramp_down", false))
				var is_cliff_wf: bool = is_floor_drop and not (ramps.has(np) and ramps[np] == drop_d)

				if to_chasm:
					water_delta[p] = int(water_delta.get(p, 0)) - amt
					chasm_lost_wet += amt
					record_wf.call(p, np, "WET", amt, true)
					record_flow.call(p, np, "WET", amt, true, true)
					avail -= amt
					continue

				var ex: String = str(surfaces.get(np, ""))
				if (ex == "BURNING" or brazier_pos.has(np)) and not cur_oil.has(np) and not quenched_fire_set.has(np) and not quenched_brazier_set.has(np):
					water_delta[p] = int(water_delta.get(p, 0)) - 1
					if ex == "BURNING":
						quenched_fire_set[np] = true
					if brazier_pos.has(np):
						quenched_brazier_set[np] = true
					if is_cliff_wf:
						record_wf.call(p, np, "WET", 1, false)
					record_flow.call(p, np, "WET", 1, is_floor_drop, false)
					avail -= 1
					continue

				water_delta[p] = int(water_delta.get(p, 0)) - amt
				water_delta[np] = int(water_delta.get(np, 0)) + amt
				incoming_water[np] = true
				incoming_w_amt[np] = int(incoming_w_amt.get(np, 0)) + amt
				if burning_casks.has(np) and not cur_oil.has(np):
					quenched_fuse_set[np] = true
				if is_cliff_wf:
					record_wf.call(p, np, "WET", amt, false)
				if is_floor_drop or is_ramp_down:
					if not water_drop_targets.has(p):
						water_drop_targets[p] = []
					(water_drop_targets[p] as Array).append(np)
				record_flow.call(p, np, "WET", amt, is_floor_drop, false)
				avail -= amt

		# PRIORITY 2: Elevated drainage pull (gentle 1u/tick, 2u/tick on deep >= 4)
		if avail > 0 and drain_dist.has(p) and int(drain_dist[p]) > 0:
			var my_dd: int = int(drain_dist[p])
			var drain_nbrs: Array[Vector2i] = []
			for d in DIRS:
				var np: Vector2i = p + d
				if _is_blocked(np, walls, doors, map_w, map_h) or chasms.has(np):
					continue
				if _elev(elevation, np) != cur_e or _is_uphill_ramp_from_tier(np, cur_e, elevation, ramps):
					continue
				if not drain_dist.has(np) or int(drain_dist[np]) >= my_dd:
					continue
				if str(surfaces.get(np, "")) == "ICE":
					continue
				if quenched_fire_set.has(np) or quenched_brazier_set.has(np):
					continue
				drain_nbrs.append(np)

			if not drain_nbrs.is_empty():
				drain_nbrs.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
					var da: int = int(drain_dist[a])
					var db: int = int(drain_dist[b])
					if da != db:
						return da < db
					var va: int = int(cur_water.get(a, 0)) + int(water_delta.get(a, 0))
					var vb: int = int(cur_water.get(b, 0)) + int(water_delta.get(b, 0))
					return va < vb
				)
				var move_cap: int = mini(avail, 2 if avail >= 4 else 1)
				for _step in range(move_cap):
					if avail <= 0 or drain_nbrs.is_empty():
						break
					var np: Vector2i = drain_nbrs[0]
					var ex: String = str(surfaces.get(np, ""))
					if (ex == "BURNING" or brazier_pos.has(np)) and not cur_oil.has(np) and not quenched_fire_set.has(np) and not quenched_brazier_set.has(np):
						water_delta[p] = int(water_delta.get(p, 0)) - 1
						if ex == "BURNING":
							quenched_fire_set[np] = true
						if brazier_pos.has(np):
							quenched_brazier_set[np] = true
						record_flow.call(p, np, "WET", 1, false, false)
						avail -= 1
						drain_nbrs.remove_at(0)
						continue
					water_delta[p] = int(water_delta.get(p, 0)) - 1
					water_delta[np] = int(water_delta.get(np, 0)) + 1
					incoming_water[np] = true
					incoming_w_amt[np] = int(incoming_w_amt.get(np, 0)) + 1
					if burning_casks.has(np) and not cur_oil.has(np):
						quenched_fuse_set[np] = true
					record_flow.call(p, np, "WET", 1, false, false)
					avail -= 1
					if drain_nbrs.size() > 1:
						var first_n: Vector2i = drain_nbrs.pop_front()
						drain_nbrs.append(first_n)

		# PRIORITY 3: Flat hydrostatic leveling for Water (monotonic, zero oscillation!)
		var is_sloped_ramp: bool = ramps.has(p) and not _is_blocked(p + ramps[p], walls, doors, map_w, map_h) and _elev(elevation, p + ramps[p]) <= cur_e
		if avail >= 2 and not is_sloped_ramp:
			var is_draining: bool = drain_dist.has(p)
			var my_dd: int = int(drain_dist.get(p, -1))
			var flat_nbrs: Array[Vector2i] = []
			for d in DIRS:
				var np: Vector2i = p + d
				if _is_blocked(np, walls, doors, map_w, map_h) or chasms.has(np):
					continue
				if _elev(elevation, np) != cur_e or _is_uphill_ramp_from_tier(np, cur_e, elevation, ramps):
					continue
				if is_draining and (not drain_dist.has(np) or int(drain_dist[np]) > my_dd):
					continue
				if str(surfaces.get(np, "")) == "ICE":
					continue
				if quenched_fire_set.has(np) or quenched_brazier_set.has(np):
					continue
				flat_nbrs.append(np)

			var guard: int = 0
			while avail >= 2 and not flat_nbrs.is_empty() and guard < 8:
				guard += 1
				var best_idx: int = -1
				var best_est: int = 9999
				var best_reactive: bool = false
				for idx in range(flat_nbrs.size()):
					var np: Vector2i = flat_nbrs[idx]
					var est: int = int(cur_water.get(np, 0)) + int(incoming_w_amt.get(np, 0))
					var is_react: bool = (str(surfaces.get(np, "")) == "BURNING" or brazier_pos.has(np)) and not cur_oil.has(np)
					if est < best_est or (est == best_est and is_react and not best_reactive):
						best_est = est
						best_idx = idx
						best_reactive = is_react
				if best_idx < 0 or (avail - best_est) < 2:
					break
				var target_p: Vector2i = flat_nbrs[best_idx]
				var ex_t: String = str(surfaces.get(target_p, ""))
				if (ex_t == "BURNING" or brazier_pos.has(target_p)) and not cur_oil.has(target_p) and not quenched_fire_set.has(target_p) and not quenched_brazier_set.has(target_p):
					water_delta[p] = int(water_delta.get(p, 0)) - 1
					if ex_t == "BURNING":
						quenched_fire_set[target_p] = true
					if brazier_pos.has(target_p):
						quenched_brazier_set[target_p] = true
					record_flow.call(p, target_p, "WET", 1, false, false)
					avail -= 1
					flat_nbrs.remove_at(best_idx)
					continue
				water_delta[p] = int(water_delta.get(p, 0)) - 1
				water_delta[target_p] = int(water_delta.get(target_p, 0)) + 1
				incoming_water[target_p] = true
				incoming_w_amt[target_p] = int(incoming_w_amt.get(target_p, 0)) + 1
				if burning_casks.has(target_p) and not cur_oil.has(target_p):
					quenched_fuse_set[target_p] = true
				record_flow.call(p, target_p, "WET", 1, false, false)
				avail -= 1

	# ==========================================================================
	# PASS B: OIL FLOW (Viscous Half-Speed! Floats right on top of Water!)
	# ==========================================================================
	for p in oil_srcs:
		var avail_o: int = int(cur_oil[p])
		var cur_e: int = _elev(elevation, p)

		# Oil ALWAYS ignites immediately on Lit Braziers or Burning Barrels (even on off-flow ticks!)
		if brazier_pos.has(p) or burning_casks.has(p):
			ignited_oil_set[p] = true
		var riding_water_drop: bool = water_drop_targets.has(p)
		if avail_o <= 0 or (not oil_can_flow and not riding_water_drop):
			continue

		if not dormant_fluids.is_empty():
			for wd_d in DIRS:
				var wd_np: Vector2i = p + wd_d
				if dormant_fluids.has(wd_np) and not _is_blocked(wd_np, walls, doors, map_w, map_h) and _elev(elevation, wd_np) <= cur_e:
					disturbed_dormant[wd_np] = true

		# PRIORITY 1: Oil gravity drops (pours cleanly onto Stone OR floats onto Water below!)
		var o_drops: Array = []
		for d in DIRS:
			var np: Vector2i = p + d
			if _is_blocked(np, walls, doors, map_w, map_h):
				continue
			var to_chasm: bool = chasms.has(np)
			var ne: int = -1 if to_chasm else _elev(elevation, np)
			var is_floor_drop: bool = (not to_chasm) and (ne < cur_e)
			var is_ramp_down: bool = (not to_chasm) and ramps.has(p) and (ramps[p] == d) and (ne <= cur_e)
			if not (is_floor_drop or is_ramp_down or to_chasm):
				continue
			if not to_chasm and str(surfaces.get(np, "")) == "ICE":
				continue
			var prio: int = (20 + (cur_e - ne)) if is_floor_drop else (10 if is_ramp_down else 5)
			if riding_water_drop and (water_drop_targets[p] as Array).has(np):
				prio += 15
			o_drops.append({"np": np, "d": d, "prio": prio, "to_chasm": to_chasm, "is_floor_drop": is_floor_drop, "is_ramp_down": is_ramp_down})

		if not o_drops.is_empty() and avail_o > 0:
			o_drops.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a["prio"]) > int(b["prio"])
			)
			# Viscous oil pours gently: 1u per oil-flow step (2u only if low-viscosity or deep >= 5)
			var o_pour_cap: int = mini(avail_o, 2 if (oil_low_visc and avail_o >= 3) or avail_o >= 5 else 1)
			var o_alloc: Array[int] = []
			o_alloc.resize(o_drops.size())
			for i in range(o_alloc.size()):
				o_alloc[i] = 0
			var rem_op: int = o_pour_cap
			var orr: int = 0
			while rem_op > 0:
				o_alloc[orr] += 1
				rem_op -= 1
				orr = (orr + 1) % o_drops.size()

			for i in range(o_drops.size()):
				var amt: int = o_alloc[i]
				if amt <= 0:
					continue
				var item: Dictionary = o_drops[i]
				var np: Vector2i = item["np"]
				var drop_d: Vector2i = item["d"]
				var to_chasm: bool = bool(item["to_chasm"])
				var is_floor_drop: bool = bool(item["is_floor_drop"])
				var is_ramp_down: bool = bool(item.get("is_ramp_down", false))
				var is_cliff_wf: bool = is_floor_drop and not (ramps.has(np) and ramps[np] == drop_d)
				if to_chasm:
					oil_delta[p] = int(oil_delta.get(p, 0)) - amt
					chasm_lost_oil += amt
					record_wf.call(p, np, "OIL", amt, true)
					record_flow.call(p, np, "OIL", amt, true, true)
					avail_o -= amt
					continue
				oil_delta[p] = int(oil_delta.get(p, 0)) - amt
				oil_delta[np] = int(oil_delta.get(np, 0)) + amt
				incoming_oil[np] = true
				incoming_o_amt[np] = int(incoming_o_amt.get(np, 0)) + amt
				var ex_o: String = str(surfaces.get(np, ""))
				if not quenched_fire_set.has(np) and not quenched_brazier_set.has(np):
					if ex_o == "BURNING" or brazier_pos.has(np) or burning_casks.has(np):
						ignited_oil_set[np] = true
						ignited_oil_set[p] = true
				if is_cliff_wf:
					record_wf.call(p, np, "OIL", amt, false)
				if riding_water_drop and (water_drop_targets[p] as Array).has(np) and not oil_wf_ride_tiles.has(np):
					oil_wf_ride_tiles.append(np)
				record_flow.call(p, np, "OIL", amt, is_floor_drop, false)
				avail_o -= amt

		if riding_water_drop and not oil_can_flow:
			continue

		# PRIORITY 2: Oil elevated drainage pull (crawls steadily downhill, including across Water!)
		if avail_o > 0 and drain_dist.has(p) and int(drain_dist[p]) > 0:
			var my_dd_o: int = int(drain_dist[p])
			var o_drain: Array[Vector2i] = []
			for d in DIRS:
				var np: Vector2i = p + d
				if _is_blocked(np, walls, doors, map_w, map_h) or chasms.has(np):
					continue
				if _elev(elevation, np) != cur_e or _is_uphill_ramp_from_tier(np, cur_e, elevation, ramps):
					continue
				if not drain_dist.has(np) or int(drain_dist[np]) >= my_dd_o:
					continue
				if str(surfaces.get(np, "")) == "ICE":
					continue
				o_drain.append(np)

			if not o_drain.is_empty():
				o_drain.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
					var da: int = int(drain_dist[a])
					var db: int = int(drain_dist[b])
					if da != db:
						return da < db
					var va: int = int(cur_oil.get(a, 0)) + int(oil_delta.get(a, 0))
					var vb: int = int(cur_oil.get(b, 0)) + int(oil_delta.get(b, 0))
					return va < vb
				)
				var om_cap: int = mini(avail_o, 2 if (oil_low_visc and avail_o >= 3) else 1)
				for _step_o in range(om_cap):
					if avail_o <= 0 or o_drain.is_empty():
						break
					var np: Vector2i = o_drain[0]
					oil_delta[p] = int(oil_delta.get(p, 0)) - 1
					oil_delta[np] = int(oil_delta.get(np, 0)) + 1
					incoming_oil[np] = true
					incoming_o_amt[np] = int(incoming_o_amt.get(np, 0)) + 1
					var ex_o2: String = str(surfaces.get(np, ""))
					if ex_o2 == "BURNING" or brazier_pos.has(np) or burning_casks.has(np):
						ignited_oil_set[np] = true
						ignited_oil_set[p] = true
					record_flow.call(p, np, "OIL", 1, false, false)
					avail_o -= 1
					if o_drain.size() > 1:
						var fo: Vector2i = o_drain.pop_front()
						o_drain.append(fo)

		# PRIORITY 3: Oil flat hydrostatic spread (more viscous on dry stone, spreads smoothly across Water!)
		var on_water_now: bool = cur_water.has(p)
		var o_thresh: int = 2 if (oil_low_visc or on_water_now) else 3
		var is_sloped_o: bool = ramps.has(p) and not _is_blocked(p + ramps[p], walls, doors, map_w, map_h) and _elev(elevation, p + ramps[p]) <= cur_e
		if avail_o >= o_thresh and not is_sloped_o:
			var is_dr_o: bool = drain_dist.has(p)
			var my_dd_of: int = int(drain_dist.get(p, -1))
			var o_flat: Array[Vector2i] = []
			for d in DIRS:
				var np: Vector2i = p + d
				if _is_blocked(np, walls, doors, map_w, map_h) or chasms.has(np):
					continue
				if _elev(elevation, np) != cur_e or _is_uphill_ramp_from_tier(np, cur_e, elevation, ramps):
					continue
				if is_dr_o and (not drain_dist.has(np) or int(drain_dist[np]) > my_dd_of):
					continue
				if str(surfaces.get(np, "")) == "ICE":
					continue
				o_flat.append(np)

			var o_guard: int = 0
			while avail_o >= o_thresh and avail_o > 1 and not o_flat.is_empty() and o_guard < 4:
				o_guard += 1
				var best_idx: int = -1
				var best_est: int = 9999
				for idx in range(o_flat.size()):
					var np: Vector2i = o_flat[idx]
					var est: int = int(cur_oil.get(np, 0)) + int(incoming_o_amt.get(np, 0))
					if est < best_est:
						best_est = est
						best_idx = idx
				if best_idx < 0 or (avail_o - best_est) < o_thresh:
					break
				var target_p: Vector2i = o_flat[best_idx]
				oil_delta[p] = int(oil_delta.get(p, 0)) - 1
				oil_delta[target_p] = int(oil_delta.get(target_p, 0)) + 1
				incoming_oil[target_p] = true
				incoming_o_amt[target_p] = int(incoming_o_amt.get(target_p, 0)) + 1
				var ex_ot: String = str(surfaces.get(target_p, ""))
				if ex_ot == "BURNING" or brazier_pos.has(target_p) or burning_casks.has(target_p):
					ignited_oil_set[target_p] = true
					ignited_oil_set[p] = true
				record_flow.call(p, target_p, "OIL", 1, false, false)
				avail_o -= 1

	# Any dormant pre-placed pool disturbed by inflow, contact, quenching, or ignition wakes up immediately!
	if not dormant_fluids.is_empty():
		for tp in disturbed_dormant.keys(): wake_dormant_pool(tp, dormant_fluids, elevation)
		for tp in incoming_water.keys(): wake_dormant_pool(tp, dormant_fluids, elevation)
		for tp in incoming_oil.keys(): wake_dormant_pool(tp, dormant_fluids, elevation)
		for tp in quenched_fire_set.keys(): wake_dormant_pool(tp, dormant_fluids, elevation)
		for tp in quenched_brazier_set.keys(): wake_dormant_pool(tp, dormant_fluids, elevation)
		for tp in ignited_oil_set.keys(): wake_dormant_pool(tp, dormant_fluids, elevation)

	# Commit all conserved deltas into surfaces, liquid_volume, oil_slick, & thin capillary films!
	var touched: Dictionary = {}
	for tp in cur_water.keys(): touched[tp] = true
	for tp in cur_oil.keys(): touched[tp] = true
	for tp in water_delta.keys(): touched[tp] = true
	for tp in oil_delta.keys(): touched[tp] = true
	for tp in quenched_fire_set.keys(): touched[tp] = true
	for tp in quenched_brazier_set.keys(): touched[tp] = true

	var changed_tiles: Array[Vector2i] = []
	var newly_wet_tiles: Array[Vector2i] = []
	var dried_tiles: Array[Vector2i] = []
	var dried_wet_tiles: Array[Vector2i] = []
	var dried_oil_tiles: Array[Vector2i] = []

	for tp in touched.keys():
		var old_kind: String = str(surfaces.get(tp, ""))
		var old_w: int = int(cur_water.get(tp, 0))
		var old_o: int = int(cur_oil.get(tp, 0))
		var nw: int = maxi(0, old_w + int(water_delta.get(tp, 0)))
		var no: int = maxi(0, old_o + int(oil_delta.get(tp, 0)))

		if (quenched_fire_set.has(tp) or quenched_brazier_set.has(tp)) and nw == 0 and no == 0:
			surfaces[tp] = "STEAM"
			liquid_volume.erase(tp)
			oil_slick.erase(tp)
			wet_film.erase(tp)
			changed_tiles.append(tp)
			continue

		if nw > 0:
			surfaces[tp] = "WET"
			liquid_volume[tp] = nw
			wet_film.erase(tp)
			if no > 0:
				oil_slick[tp] = no
				oil_film.erase(tp)
			else:
				oil_slick.erase(tp)
				if old_o > 0 and not chasms.has(tp):
					oil_film[tp] = OIL_FILM_TICKS
					dried_oil_tiles.append(tp)
			if old_kind != "WET":
				newly_wet_tiles.append(tp)
				changed_tiles.append(tp)
			elif nw != old_w or no != old_o:
				changed_tiles.append(tp)
		elif no > 0:
			surfaces[tp] = "OIL"
			liquid_volume[tp] = no
			oil_slick.erase(tp)
			oil_film.erase(tp)
			if old_w > 0 and not chasms.has(tp):
				wet_film[tp] = WET_FILM_TICKS
				dried_wet_tiles.append(tp)
			if old_kind != "OIL":
				newly_wet_tiles.append(tp)
				changed_tiles.append(tp)
			elif no != old_o or old_w != 0:
				changed_tiles.append(tp)
		else:
			oil_slick.erase(tp)
			if old_kind == "WET" or old_kind == "OIL":
				surfaces.erase(tp)
				liquid_volume.erase(tp)
				dried_tiles.append(tp)
				changed_tiles.append(tp)
			if old_w > 0 and not chasms.has(tp) and not walls.has(tp):
				wet_film[tp] = WET_FILM_TICKS
				dried_wet_tiles.append(tp)
			if old_o > 0 and not chasms.has(tp) and not walls.has(tp):
				oil_film[tp] = OIL_FILM_TICKS
				dried_oil_tiles.append(tp)

	var total_wet_vol: int = 0
	var total_oil_vol: int = 0
	for p in surfaces.keys():
		var sk: String = str(surfaces[p])
		if sk == "WET":
			total_wet_vol += int(liquid_volume.get(p, 1))
		elif sk == "OIL":
			total_oil_vol += int(liquid_volume.get(p, 1))
	for sp_k in oil_slick.keys():
		total_oil_vol += int(oil_slick[sp_k])

	var q_fire_arr: Array[Vector2i] = []
	for qp in quenched_fire_set.keys(): q_fire_arr.append(qp)
	var q_braz_arr: Array[Vector2i] = []
	for qb in quenched_brazier_set.keys(): q_braz_arr.append(qb)
	var q_fuse_arr: Array[Vector2i] = []
	for qf in quenched_fuse_set.keys(): q_fuse_arr.append(qf)
	var ig_oil_arr: Array[Vector2i] = []
	for io in ignited_oil_set.keys(): ig_oil_arr.append(io)

	return {
		"active_waterfalls": active_waterfalls,
		"changed_tiles": changed_tiles,
		"newly_wet_tiles": newly_wet_tiles,
		"dried_tiles": dried_tiles,
		"dried_wet_tiles": dried_wet_tiles,
		"dried_oil_tiles": dried_oil_tiles,
		"quenched_fire_tiles": q_fire_arr,
		"quenched_brazier_tiles": q_braz_arr,
		"quenched_fuse_tiles": q_fuse_arr,
		"ignited_oil_tiles": ig_oil_arr,
		"flow_vectors": flow_vectors,
		"oil_waterfall_rides": oil_wf_ride_tiles,
		"chasm_lost_wet": chasm_lost_wet,
		"chasm_lost_oil": chasm_lost_oil,
		"total_wet_vol": total_wet_vol,
		"total_oil_vol": total_oil_vol,
	}

static func scoop_wave_volume(
	origin: Vector2i,
	wdir: Vector2i,
	s_kind: String,
	surfaces: Dictionary,
	liquid_volume: Dictionary,
	elevation: Dictionary,
	walls: Dictionary = {},
	doors: Dictionary = {}
) -> Dictionary:
	# Scoops real finite liquid from origin + connected adjacent same-elevation pool tiles
	# (never reaching through solid walls or closed doors!) so Gale Thrust physically moves the pool.
	var orig_e: int = _elev(elevation, origin)
	var perp := Vector2i(-wdir.y, wdir.x)
	var card_open := func(tp: Vector2i) -> bool:
		if walls.has(tp):
			return false
		if doors.has(tp) and not bool(doors[tp].get("open", false)):
			return false
		return int(elevation.get(tp, 1)) == orig_e

	var candidates: Array[Vector2i] = []
	if card_open.call(origin):
		candidates.append(origin)
	var c_p1: Vector2i = origin + perp
	var c_p2: Vector2i = origin - perp
	var c_bk: Vector2i = origin - wdir
	var ok_p1: bool = card_open.call(c_p1)
	var ok_p2: bool = card_open.call(c_p2)
	var ok_bk: bool = card_open.call(c_bk)
	if ok_p1:
		candidates.append(c_p1)
	if ok_p2:
		candidates.append(c_p2)
	if ok_bk:
		candidates.append(c_bk)
	var c_d1: Vector2i = origin - wdir + perp
	if (ok_bk or ok_p1) and card_open.call(c_d1):
		candidates.append(c_d1)
	var c_d2: Vector2i = origin - wdir - perp
	if (ok_bk or ok_p2) and card_open.call(c_d2):
		candidates.append(c_d2)

	var total_scooped: int = 0
	var drained: Array[Vector2i] = []
	for tp in candidates:
		if str(surfaces.get(tp, "")) != s_kind:
			continue
		var v: int = maxi(1, int(liquid_volume.get(tp, 1)))
		total_scooped += v
		surfaces.erase(tp)
		liquid_volume.erase(tp)
		drained.append(tp)
	return {
		"volume": total_scooped,
		"drained_tiles": drained,
	}

static func get_connected_conductive_wet(
	start: Vector2i,
	surfaces: Dictionary,
	elevation: Dictionary,
	ramps: Dictionary,
	active_waterfall_edges: Dictionary,
	doors: Dictionary = {},
	wet_film: Dictionary = {}
) -> Array[Vector2i]:
	# Flood-fill conductive WET & thin wet_film tiles respecting elevation cliffs, ramp slope axes, & closed doors:
	#   - Connects across same-elevation WET & thin wet_film tiles
	#   - Connects along Stone Ramp slope axes (NEVER jumps sideways up a sheer cliff flank!)
	#   - Connects UP/DOWN active temporary WET Waterfalls!
	#   - Does NOT jump dry vertical cliff faces once a waterfall has drained!
	if str(surfaces.get(start, "")) != "WET" and not wet_film.has(start):
		return []
	if doors.has(start) and not bool(doors[start].get("open", false)):
		return []
	var out: Array[Vector2i] = []
	var visited: Dictionary = {start: true}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		out.append(cur)
		var cur_e: int = _elev(elevation, cur)
		for d in DIRS:
			var np: Vector2i = cur + d
			if visited.has(np) or (str(surfaces.get(np, "")) != "WET" and not wet_film.has(np)):
				continue
			if doors.has(np) and not bool(doors[np].get("open", false)):
				continue
			var ne: int = _elev(elevation, np)
			var connected: bool = (ne == cur_e)
			if not connected:
				var aligned_ramp: bool = false
				if ramps.has(cur) and (ramps[cur] == d or ramps[cur] == -d):
					aligned_ramp = true
				elif ramps.has(np) and (ramps[np] == d or ramps[np] == -d):
					aligned_ramp = true
				if aligned_ramp:
					connected = true
				else:
					var k_down: String = "%d,%d_%d,%d_WET" % [cur.x, cur.y, np.x, np.y]
					var k_up: String = "%d,%d_%d,%d_WET" % [np.x, np.y, cur.x, cur.y]
					if active_waterfall_edges.has(k_down) or active_waterfall_edges.has(k_up):
						connected = true
			if connected:
				visited[np] = true
				queue.append(np)
	return out

static func step_acid_gravity(
	surfaces: Dictionary,
	liquid_volume: Dictionary,
	walls: Dictionary,
	chasms: Dictionary,
	doors: Dictionary,
	elevation: Dictionary,
	ramps: Dictionary,
	map_w: int,
	map_h: int
) -> Dictionary:
	# Conserved-mass gravity & hydrostatic flow for ACID (Vitriol):
	#   - Flows downhill off cliffs & ramps into lower tiers; dissolves closed WOOD doors on contact!
	#   - Equalizes flat pools without creating or destroying mass (except pouring into Chasms or Water dilution).
	var acid_tiles: Array[Vector2i] = []
	for p in surfaces.keys():
		if str(surfaces[p]) == "ACID" and not _is_blocked(p, walls, doors, map_w, map_h):
			acid_tiles.append(p)
	if acid_tiles.is_empty():
		return {
			"changed_tiles": [],
			"dissolved_doors": [],
			"active_falls": [],
			"total_acid_vol": 0,
		}
	acid_tiles.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var ea: int = _elev(elevation, a)
		var eb: int = _elev(elevation, b)
		if ea != eb:
			return ea > eb
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x
	)
	var delta: Dictionary = {}
	var dissolved_doors: Array[Vector2i] = []
	var active_falls: Array = []
	var changed_set: Dictionary = {}
	var diluted_set: Dictionary = {}

	for p in acid_tiles:
		var avail: int = maxi(1, int(liquid_volume.get(p, 1)))
		var cur_e: int = _elev(elevation, p)
		# Check closed WOOD doors adjacent to Acid -> corrode!
		for dd in DIRS:
			var dp: Vector2i = p + dd
			if doors.has(dp) and not bool(doors[dp].get("open", false)) and str(doors[dp].get("material", "WOOD")) == "WOOD":
				if not dissolved_doors.has(dp):
					dissolved_doors.append(dp)
		# 1. Downhill / Chasm drop
		var drops: Array[Vector2i] = []
		for d in DIRS:
			var np: Vector2i = p + d
			if _is_blocked(np, walls, doors, map_w, map_h):
				continue
			if chasms.has(np):
				drops.append(np)
				continue
			var ne: int = _elev(elevation, np)
			var ex: String = str(surfaces.get(np, ""))
			if ex in ["ICE", "OIL"]:
				continue
			var is_drop: bool = (ne < cur_e) or (ramps.has(p) and ramps[p] == d and ne <= cur_e)
			if is_drop:
				drops.append(np)
		if not drops.is_empty() and avail > 0:
			var pour: int = mini(avail, 2)
			for i in range(pour):
				var tgt: Vector2i = drops[i % drops.size()]
				delta[p] = int(delta.get(p, 0)) - 1
				avail -= 1
				changed_set[p] = true
				if chasms.has(tgt):
					active_falls.append({"high_p": p, "low_p": tgt, "kind": "ACID", "flow": 1, "to_chasm": true})
				elif str(surfaces.get(tgt, "")) == "WET":
					# Deep water dilutes dripping Acid
					diluted_set[tgt] = true
				else:
					delta[tgt] = int(delta.get(tgt, 0)) + 1
					changed_set[tgt] = true
					if _elev(elevation, tgt) < cur_e:
						active_falls.append({"high_p": p, "low_p": tgt, "kind": "ACID", "flow": 1, "to_chasm": false})
		# 2. Flat hydrostatic spread when volume >= 2
		if avail >= 2:
			for d in DIRS:
				if avail <= 1:
					break
				var np: Vector2i = p + d
				if _is_blocked(np, walls, doors, map_w, map_h) or chasms.has(np):
					continue
				if _elev(elevation, np) != cur_e or _is_uphill_ramp_from_tier(np, cur_e, elevation, ramps):
					continue
				var ex: String = str(surfaces.get(np, ""))
				if ex != "" and ex != "ACID" and ex != "SMOKE" and ex != "STEAM":
					continue
				var nv: int = int(liquid_volume.get(np, 0)) if ex == "ACID" else 0
				if avail - nv >= 2:
					delta[p] = int(delta.get(p, 0)) - 1
					delta[np] = int(delta.get(np, 0)) + 1
					avail -= 1
					changed_set[p] = true
					changed_set[np] = true

	for cp in delta.keys():
		var prev_v: int = int(liquid_volume.get(cp, 0)) if str(surfaces.get(cp, "")) == "ACID" else 0
		var next_v: int = prev_v + int(delta[cp])
		if next_v <= 0:
			if str(surfaces.get(cp, "")) == "ACID":
				surfaces.erase(cp)
				liquid_volume.erase(cp)
		else:
			surfaces[cp] = "ACID"
			liquid_volume[cp] = next_v

	var total_v: int = 0
	for p in surfaces.keys():
		if str(surfaces[p]) == "ACID":
			total_v += int(liquid_volume.get(p, 1))
	var changed_arr: Array[Vector2i] = []
	for cp in changed_set.keys():
		changed_arr.append(cp)
	return {
		"changed_tiles": changed_arr,
		"dissolved_doors": dissolved_doors,
		"active_falls": active_falls,
		"total_acid_vol": total_v,
	}

static func get_connected_conductive_network(
	start: Vector2i,
	surfaces: Dictionary,
	elevation: Dictionary,
	ramps: Dictionary,
	active_waterfall_edges: Dictionary,
	doors: Dictionary = {},
	entities: Array = [],
	wall_hazards: Dictionary = {},
	wet_film: Dictionary = {}
) -> Array[Vector2i]:
	# Unified Electrical Conduction Network:
	# Connects WET pools + Thin Wet Film + Active Pouring Waterfalls + Stone Ramps + Conductive Metal links
	# (IRON Doors even when closed, FORGE_ANVIL, ARC_PYLON, armored metal_conductor units like Shield-Wardens/Brutes, & WATER_GRATE)!
	var metal_set: Dictionary = {}
	for dp in doors.keys():
		if str(doors[dp].get("material", "WOOD")) == "IRON":
			metal_set[dp] = true
	for whp in wall_hazards.keys():
		if str(wall_hazards[whp].get("kind", "")) == "WATER_GRATE":
			metal_set[whp] = true
	for e in entities:
		if int(e.get("hp", 0)) <= 0:
			continue
		var pk: String = str(e.get("prop_kind", ""))
		var is_metal: bool = bool(e.get("metal_conductor", false)) or pk in ["FORGE_ANVIL", "ARC_PYLON"]
		if is_metal:
			var ep: Vector2i = e["pos"]
			var sz_t: int = int(e.get("size_tiles", 1))
			for dy in range(sz_t):
				for dx in range(sz_t):
					metal_set[Vector2i(ep.x + dx, ep.y + dy)] = true

	var is_cond := func(p: Vector2i) -> bool:
		if metal_set.has(p):
			return true
		if str(surfaces.get(p, "")) == "WET" or wet_film.has(p):
			if doors.has(p) and not bool(doors[p].get("open", false)):
				return false
			return true
		return false

	if not is_cond.call(start):
		return []
	var out: Array[Vector2i] = []
	var visited: Dictionary = {start: true}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		out.append(cur)
		var cur_e: int = _elev(elevation, cur)
		for d in DIRS:
			var np: Vector2i = cur + d
			if visited.has(np) or not is_cond.call(np):
				continue
			var ne: int = _elev(elevation, np)
			var connected: bool = (ne == cur_e)
			if not connected:
				var aligned_ramp: bool = false
				if ramps.has(cur) and (ramps[cur] == d or ramps[cur] == -d):
					aligned_ramp = true
				elif ramps.has(np) and (ramps[np] == d or ramps[np] == -d):
					aligned_ramp = true
				if aligned_ramp:
					connected = true
				else:
					var k_down: String = "%d,%d_%d,%d_WET" % [cur.x, cur.y, np.x, np.y]
					var k_up: String = "%d,%d_%d,%d_WET" % [np.x, np.y, cur.x, cur.y]
					if active_waterfall_edges.has(k_down) or active_waterfall_edges.has(k_up):
						connected = true
			if connected:
				visited[np] = true
				queue.append(np)
	return out
