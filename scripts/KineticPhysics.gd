extends RefCounted
class_name KineticPhysics

## Unified Multi-Turn Momentum & Fire Wavefront Engine for Kinetic Crucible (Godot 4.7)
## Makes Rube Goldberg physics breathe across turns while staying 100% deterministic & testable:
##   1. Persistent Momentum — Boulders, heavy props, gravity drops & long ice slides roll across
##      multiple turns (2 tiles/turn flat, 3 tiles/turn downhill or on zero-friction Ice).
##   2. Vector Impulse Merging — Players can intervene mid-roll (Gale Thrust redirection, Ice runways,
##      90-degree Prism insertion/rotation, Tether Yank into a rolling boulder's lane!).
##   3. True Slope Gravity — Uphill ramps drain extra momentum and roll Boulders back downhill if
##      they stall mid-ramp; deep water applies hydrodynamic drag to heavy bodies.
##   4. Travelling Oil Fire Wavefront — Oil fires race across puddles & down active Oil-Falls at
##      2 tiles/turn flat / 3 tiles/turn downhill, stopping cleanly at Water/Ice firebreaks.

const DIRS: Array[Vector2i] = [
	Vector2i(0, 1),
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, -1),
]

static func _elev(elevation: Dictionary, p: Vector2i) -> int:
	return int(elevation.get(p, 1))

static func create_momentum(dir: Vector2i, momentum: int, base_force: int, is_boulder: bool = false) -> Dictionary:
	return {
		"dir": dir,
		"momentum": maxi(1, momentum),
		"force": maxi(1, base_force),
		"gravity_boost": 0,
		"slid_ice": false,
		"speed_per_turn": 2,
		"age_turns": 0,
		"is_boulder": is_boulder,
	}

static func merge_impulse(existing: Dictionary, add_dir: Vector2i, add_momentum: int, add_force: int, is_boulder: bool = false) -> Dictionary:
	if existing.is_empty() or int(existing.get("momentum", 0)) <= 0:
		return create_momentum(add_dir, add_momentum, add_force, is_boulder)
	var cur_dir: Vector2i = existing.get("dir", add_dir)
	var cur_mom: int = int(existing.get("momentum", 0))
	var cur_force: int = int(existing.get("force", 3))
	var out: Dictionary = existing.duplicate(true)
	if add_dir == cur_dir:
		# Same direction: supercharge existing momentum & force!
		out["momentum"] = mini(14, cur_mom + add_momentum)
		out["force"] = maxi(cur_force, add_force) + 1
		out["speed_per_turn"] = 3
		out["merge_kind"] = "SUPERCHARGE"
	elif add_dir == -cur_dir:
		# Opposite direction: brake or reverse!
		var net: int = add_momentum - cur_mom
		if net > 0:
			out["dir"] = add_dir
			out["momentum"] = net
			out["force"] = add_force
			out["gravity_boost"] = 0
			out["merge_kind"] = "REVERSE"
		else:
			out["momentum"] = maxi(0, cur_mom - add_momentum)
			out["merge_kind"] = "BRAKE"
	else:
		# Perpendicular vector redirection: curve a rolling boulder mid-flight!
		out["dir"] = add_dir
		out["momentum"] = mini(12, add_momentum + maxi(1, int(cur_mom / 2)))
		out["force"] = maxi(cur_force, add_force)
		out["merge_kind"] = "REDIRECT"
	return out

static func compute_effective_force(kinetic: Dictionary) -> int:
	return int(kinetic.get("force", 3)) + int(int(kinetic.get("gravity_boost", 0)) / 2) + (1 if bool(kinetic.get("slid_ice", false)) else 0)

static func compute_turn_budget(kinetic: Dictionary, cur_pos: Vector2i, surfaces: Dictionary, ramps: Dictionary) -> int:
	var dir: Vector2i = kinetic.get("dir", Vector2i.ZERO)
	if bool(kinetic.get("slid_ice", false)) or int(kinetic.get("gravity_boost", 0)) > 0:
		return 3
	if str(surfaces.get(cur_pos, "")) == "ICE":
		return 3
	if ramps.has(cur_pos) and ramps[cur_pos] == dir:
		return 3
	return clampi(int(kinetic.get("speed_per_turn", 2)), 1, 3)

static func apply_terrain_step(
	kinetic: Dictionary,
	is_boulder: bool,
	prev_elev: int,
	next_elev: int,
	next_p: Vector2i,
	cur_surf: String,
	water_vol: int,
	ramps: Dictionary,
	walls: Dictionary,
	chasms: Dictionary,
	elevation: Dictionary
) -> Dictionary:
	# Mutates kinetic in place for one entered tile and returns structured event telemetry.
	var dir: Vector2i = kinetic.get("dir", Vector2i.ZERO)
	var mom: int = int(kinetic.get("momentum", 0))
	var grav: int = int(kinetic.get("gravity_boost", 0))
	var event_tag: String = ""
	var drop_h: int = 0
	var dragged: bool = false
	var rollback: bool = false
	var slid_ice_now: bool = false

	if next_elev > prev_elev:
		# Climbing up a Stone Ramp drains extra kinetic energy against gravity
		mom -= 1
		event_tag = "UPHILL_RAMP"
	elif next_elev < prev_elev:
		drop_h = prev_elev - next_elev
		if is_boulder:
			var extra_steps: int = 6 if drop_h >= 2 else 4
			mom += extra_steps
			grav += extra_steps
			kinetic["speed_per_turn"] = 3
			event_tag = "STEEP_DROP" if drop_h >= 2 else "GRAVITY_ROLL"
		elif ramps.has(next_p):
			mom += 3
			grav += 4
			kinetic["speed_per_turn"] = 3
			event_tag = "RAMP_TUMBLE"
		else:
			event_tag = "CLIFF_DROP"
	elif is_boulder and ramps.has(next_p) and ramps[next_p] == dir:
		mom += 2
		grav += 2
		kinetic["speed_per_turn"] = 3
		event_tag = "RAMP_BOOST"

	# Surface friction / hydrodynamic drag
	if cur_surf == "ICE":
		slid_ice_now = true
		kinetic["slid_ice"] = true
		kinetic["speed_per_turn"] = 3
		# Zero friction on Ice -> momentum does NOT decay!
	elif cur_surf == "WET" and water_vol >= 3 and is_boulder:
		# Deep water applies hydrodynamic drag to heavy rolling boulders
		mom -= 2
		dragged = true
	else:
		mom -= 1

	# Boulders never balance stationary on a sloped ramp or perched right on a drop lip!
	if is_boulder and mom <= 0:
		if ramps.has(next_p):
			var rdir: Vector2i = ramps[next_p]
			if rdir != dir:
				rollback = true
			kinetic["dir"] = rdir
			dir = rdir
			mom = 2
		else:
			var ahead_p: Vector2i = next_p + dir
			if not walls.has(ahead_p) and not chasms.has(ahead_p) and _elev(elevation, ahead_p) < next_elev:
				mom = 1

	kinetic["momentum"] = maxi(0, mom)
	kinetic["gravity_boost"] = grav

	return {
		"event": event_tag,
		"drop_h": drop_h,
		"dragged": dragged,
		"rollback": rollback,
		"slid_ice_now": slid_ice_now,
	}

static func predict_turn_segmented_path(
	start: Vector2i,
	init_kinetic: Dictionary,
	walls: Dictionary,
	chasms: Dictionary,
	surfaces: Dictionary,
	entities: Array,
	moving_ent: Dictionary,
	doors: Dictionary = {},
	elevation: Dictionary = {},
	ramps: Dictionary = {},
	liquid_volume: Dictionary = {},
	weak_ledges: Dictionary = {}
) -> Dictionary:
	# Multi-turn deterministic trajectory preview using exact KineticPhysics step budgets!
	# Returns full points, per-turn boundary markers (turn 1, 2, 3...), & next-turn danger tiles.
	var pk_m: String = str(moving_ent.get("prop_kind", ""))
	var is_boulder: bool = (pk_m == "BOULDER")
	var sz_m: int = int(moving_ent.get("size_tiles", 1))
	if pk_m in ["FORGE_ANVIL", "SHRINE", "STATUE", "CROWN", "ARC_PYLON", "CRUMBLING_PILLAR"]:
		return {
			"points": [start],
			"turn_marks": [],
			"danger_next_turn": [],
			"outcome": "IMMOVABLE",
			"end_pos": start,
			"total_turns": 0,
			"ledge_collapse": false,
		}

	var kin: Dictionary = init_kinetic.duplicate(true)
	var pts: Array[Vector2i] = [start]
	var turn_marks: Array = []
	var danger_next_turn: Array[Vector2i] = []
	var outcome: String = "SLIDE"
	var ledge_collapse: bool = false
	var cur: Vector2i = start
	var transit_pos: Vector2i = start
	var turn_idx: int = 0
	var max_turns: int = 8

	while int(kin.get("momentum", 0)) > 0 and turn_idx < max_turns:
		turn_idx += 1
		var budget: int = compute_turn_budget(kin, cur, surfaces, ramps)
		var steps_done: int = 0
		var stopped: bool = false
		var safety: int = 0
		while steps_done < budget and int(kin.get("momentum", 0)) > 0 and safety < 10:
			safety += 1
			var dir: Vector2i = kin["dir"]
			var prev_e: int = _elev(elevation, transit_pos)
			var next_p: Vector2i = transit_pos + dir
			var blocked_wall: bool = false
			var blocked_chasm: bool = false
			var blocked_door: bool = false
			var blocked_cliff: bool = false
			var hit_ent: Dictionary = {}
			var hit_wall_p: Vector2i = next_p
			for dy in range(sz_m):
				for dx in range(sz_m):
					var fp := Vector2i(next_p.x + dx, next_p.y + dy)
					var src_fp := Vector2i(transit_pos.x + dx, transit_pos.y + dy)
					if walls.has(fp):
						blocked_wall = true
						hit_wall_p = fp
						break
					if dir.x != 0 and dir.y != 0 and walls.has(src_fp + Vector2i(dir.x, 0)) and walls.has(src_fp + Vector2i(0, dir.y)):
						blocked_wall = true
						hit_wall_p = src_fp + Vector2i(dir.x, 0)
						break
					if chasms.has(fp):
						blocked_chasm = true
					if doors.has(fp) and not bool(doors[fp].get("open", false)):
						blocked_door = true
					if _elev(elevation, fp) > _elev(elevation, src_fp):
						var up_ramp: bool = (ramps.has(src_fp) and ramps[src_fp] == -dir) or (ramps.has(fp) and ramps[fp] == -dir)
						if not up_ramp:
							blocked_cliff = true
					if hit_ent.is_empty():
						for e in entities:
							if e == moving_ent or int(e.get("hp", 0)) <= 0:
								continue
							var ep: Vector2i = e["pos"]
							var sz_t: int = int(e.get("size_tiles", 1))
							if fp.x >= ep.x and fp.x < ep.x + sz_t and fp.y >= ep.y and fp.y < ep.y + sz_t:
								hit_ent = e
								break
				if blocked_wall:
					break
			if blocked_wall:
				var eff_f: int = compute_effective_force(kin)
				var wkind_hit: String = str(walls.get(hit_wall_p, ""))
				if wkind_hit == "CRACKED_WALL" and eff_f >= 3:
					outcome = "BREACH"
				elif wkind_hit in ["WATER_GRATE", "OIL_PIPE"]:
					outcome = "PIPE_RUPTURE"
				else:
					outcome = "SLAM"
				pts.append(next_p)
				if turn_idx == 1 and not danger_next_turn.has(next_p):
					danger_next_turn.append(next_p)
				stopped = true
				break
			if blocked_chasm:
				outcome = "CHASM_KILL"
				pts.append(next_p)
				if turn_idx == 1 and not danger_next_turn.has(next_p):
					danger_next_turn.append(next_p)
				stopped = true
				break
			if blocked_door:
				outcome = "DOOR_CRASH"
				pts.append(next_p)
				if turn_idx == 1 and not danger_next_turn.has(next_p):
					danger_next_turn.append(next_p)
				stopped = true
				break
			if blocked_cliff:
				outcome = "CLIFF_SLAM"
				pts.append(next_p)
				stopped = true
				break
			if not hit_ent.is_empty():
				pts.append(next_p)
				if turn_idx == 1 and not danger_next_turn.has(next_p):
					danger_next_turn.append(next_p)
				var pk_h: String = str(hit_ent.get("prop_kind", ""))
				if (pk_m == "OIL_CASK" and pk_h == "BRAZIER") or (pk_m == "BRAZIER" and pk_h == "OIL_CASK"):
					outcome = "CHAIN_BLAST"
					stopped = true
					break
				elif pk_h == "PRISM" and sz_m == 1:
					kin["dir"] = SpellStack.reflect_dir_through_prism(dir, str(hit_ent.get("orientation", "NE")))
					outcome = "PRISM_BOUNCE"
					transit_pos = next_p
					continue
				elif pk_h == "CRUMBLING_PILLAR":
					outcome = "PILLAR_COLLAPSE" if compute_effective_force(kin) >= 3 else "SLAM"
					stopped = true
					break
				elif is_boulder and hit_ent.get("kind") == "MONSTER":
					outcome = "DOMINO"
					stopped = true
					break
				else:
					outcome = "DOMINO"
					stopped = true
					break

			cur = next_p
			transit_pos = next_p
			steps_done += 1
			pts.append(cur)
			if is_boulder and weak_ledges.has(cur):
				ledge_collapse = true
			if turn_idx == 1 and not danger_next_turn.has(cur):
				danger_next_turn.append(cur)

			var next_e: int = _elev(elevation, cur)
			var surf_cur: String = str(surfaces.get(cur, ""))
			var wv: int = int(liquid_volume.get(cur, 0)) if surf_cur == "WET" else 0
			var step_res: Dictionary = apply_terrain_step(kin, is_boulder, prev_e, next_e, cur, surf_cur, wv, ramps, walls, chasms, elevation)
			if str(step_res["event"]) in ["STEEP_DROP", "GRAVITY_ROLL", "RAMP_TUMBLE", "CLIFF_DROP"]:
				outcome = "CLIFF_DROP"
				if next_e < prev_e and pk_m == "OIL_CASK" and not (surf_cur == "WET" and wv >= 3) and not ramps.has(cur):
					stopped = true
					break
				# Mid-turn speed burst on gravity/ice!
				budget = maxi(budget, 3)
			elif bool(step_res["slid_ice_now"]):
				budget = maxi(budget, 3)
			if (surf_cur == "BURNING" and pk_m == "OIL_CASK") or (surf_cur == "OIL" and pk_m == "BRAZIER"):
				outcome = "CHAIN_BLAST"
				stopped = true
				break

		if stopped:
			turn_marks.append({"turn": turn_idx, "pos": pts[pts.size() - 1]})
			break
		turn_marks.append({"turn": turn_idx, "pos": cur})
		# Stop infinite loop on closed ice track with no exit
		if pts.size() > 26:
			break

	return {
		"points": pts,
		"turn_marks": turn_marks,
		"danger_next_turn": danger_next_turn,
		"outcome": outcome,
		"end_pos": pts[pts.size() - 1],
		"total_turns": turn_idx,
		"ledge_collapse": ledge_collapse,
	}

static func seed_fire_wavefront(
	start: Vector2i,
	dmg: int,
	surfaces: Dictionary,
	elevation: Dictionary,
	ramps: Dictionary,
	doors: Dictionary,
	active_waterfall_edges: Dictionary,
	initial_hops: int = 1,
	oil_slick: Dictionary = {},
	oil_film: Dictionary = {}
) -> Dictionary:
	# Ignites start + immediate connected OIL, floating Oil-on-Water (oil_slick), & Oil Residue Film (oil_film) neighbors!
	# Pure Oil-free WET water still sizzles and acts as a clean firebreak!
	var ignited: Array = [] # Array of { "pos": Vector2i, "hop": int, "dmg": int, "is_cascade": bool }
	var visited: Dictionary = {}
	var frontier: Array = [{"pos": start, "hop": 0, "is_cascade": false}]
	visited[start] = true
	var next_fronts: Dictionary = {}
	var sizzle_wet: Array[Vector2i] = []

	var head: int = 0
	while head < frontier.size():
		var item: Dictionary = frontier[head]
		head += 1
		var cur: Vector2i = item["pos"]
		var cur_hop: int = int(item["hop"])
		ignited.append({
			"pos": cur,
			"hop": cur_hop,
			"dmg": dmg,
			"is_cascade": bool(item["is_cascade"]),
		})
		var cur_e: int = _elev(elevation, cur)
		var has_unlit_oil_nbr: bool = false
		for d in DIRS:
			var np: Vector2i = cur + d
			if doors.has(np) and not bool(doors[np].get("open", false)):
				continue
			var nsurf: String = str(surfaces.get(np, ""))
			var has_flam_oil: bool = (nsurf == "OIL") or oil_slick.has(np) or oil_film.has(np)
			if nsurf == "WET" and not has_flam_oil:
				if not sizzle_wet.has(np):
					sizzle_wet.append(np)
				continue
			if not has_flam_oil or visited.has(np):
				continue
			var conn: Dictionary = _oil_edge_connected(cur, np, d, cur_e, elevation, ramps, active_waterfall_edges)
			if not bool(conn["connected"]):
				continue
			var max_h: int = initial_hops + (1 if bool(conn["is_cascade"]) else 0)
			if cur_hop < max_h:
				visited[np] = true
				frontier.append({"pos": np, "hop": cur_hop + 1, "is_cascade": bool(conn["is_cascade"])})
			else:
				has_unlit_oil_nbr = true
		if has_unlit_oil_nbr:
			next_fronts[cur] = {"dmg": dmg}

	return {
		"ignited": ignited,
		"next_fronts": next_fronts,
		"sizzle_wet": sizzle_wet,
	}

static func step_fire_wavefront(
	active_fronts: Dictionary,
	surfaces: Dictionary,
	elevation: Dictionary,
	ramps: Dictionary,
	doors: Dictionary,
	active_waterfall_edges: Dictionary,
	flat_hops: int = 2,
	downhill_hops: int = 3,
	oil_slick: Dictionary = {},
	oil_film: Dictionary = {},
	burning_oil_water: Dictionary = {}
) -> Dictionary:
	# Advances all live burning Oil wavefronts (including burning Oil-on-Water & Oil Residue Film trails!).
	# Stops cleanly at pure Oil-free WET/ICE firebreaks, walls, and closed doors.
	var ignited: Array = []
	var visited: Dictionary = {}
	var queue: Array = []
	var next_fronts: Dictionary = {}
	var sizzle_wet: Array[Vector2i] = []

	for fp in active_fronts.keys():
		if str(surfaces.get(fp, "")) != "BURNING" and not burning_oil_water.has(fp):
			continue
		var f_dmg: int = int(active_fronts[fp].get("dmg", 13))
		visited[fp] = true
		queue.append({"pos": fp, "hop": 0, "dmg": f_dmg, "is_cascade": false, "had_downhill": false})

	var head: int = 0
	while head < queue.size() and ignited.size() < 36:
		var item: Dictionary = queue[head]
		head += 1
		var cur: Vector2i = item["pos"]
		var cur_hop: int = int(item["hop"])
		var cur_dmg: int = int(item["dmg"])
		var had_down: bool = bool(item["had_downhill"])
		if cur_hop > 0:
			ignited.append({
				"pos": cur,
				"hop": cur_hop,
				"dmg": cur_dmg,
				"is_cascade": bool(item["is_cascade"]),
			})
		var cur_e: int = _elev(elevation, cur)
		var has_more_oil: bool = false
		for d in DIRS:
			var np: Vector2i = cur + d
			if doors.has(np) and not bool(doors[np].get("open", false)):
				continue
			var nsurf: String = str(surfaces.get(np, ""))
			var has_flam_oil: bool = (nsurf == "OIL") or oil_slick.has(np) or oil_film.has(np)
			if nsurf == "WET" and not has_flam_oil:
				if cur_hop > 0 and not sizzle_wet.has(np):
					sizzle_wet.append(np)
				continue
			if not has_flam_oil or visited.has(np):
				continue
			var conn: Dictionary = _oil_edge_connected(cur, np, d, cur_e, elevation, ramps, active_waterfall_edges)
			if not bool(conn["connected"]):
				continue
			var step_down: bool = had_down or bool(conn["is_downhill"]) or bool(conn["is_cascade"])
			var cap: int = downhill_hops if step_down else flat_hops
			if cur_hop < cap:
				visited[np] = true
				queue.append({
					"pos": np,
					"hop": cur_hop + 1,
					"dmg": cur_dmg,
					"is_cascade": bool(conn["is_cascade"]),
					"had_downhill": step_down,
				})
			else:
				has_more_oil = true
		if has_more_oil and cur_hop > 0:
			next_fronts[cur] = {"dmg": cur_dmg}

	return {
		"ignited": ignited,
		"next_fronts": next_fronts,
		"sizzle_wet": sizzle_wet,
	}

static func _oil_edge_connected(
	cur: Vector2i,
	np: Vector2i,
	d: Vector2i,
	cur_e: int,
	elevation: Dictionary,
	ramps: Dictionary,
	active_waterfall_edges: Dictionary
) -> Dictionary:
	var ne: int = _elev(elevation, np)
	if ne == cur_e:
		var is_ramp_down: bool = ramps.has(cur) and ramps[cur] == d
		return {"connected": true, "is_downhill": is_ramp_down, "is_cascade": false}
	if (ramps.has(cur) and (ramps[cur] == d or ramps[cur] == -d)) or (ramps.has(np) and (ramps[np] == d or ramps[np] == -d)):
		return {"connected": true, "is_downhill": ne < cur_e, "is_cascade": false}
	var k_down: String = "%d,%d_%d,%d_OIL" % [cur.x, cur.y, np.x, np.y]
	var k_up: String = "%d,%d_%d,%d_OIL" % [np.x, np.y, cur.x, cur.y]
	if active_waterfall_edges.has(k_down) or active_waterfall_edges.has(k_up):
		return {"connected": true, "is_downhill": ne < cur_e, "is_cascade": true}
	return {"connected": false, "is_downhill": false, "is_cascade": false}
