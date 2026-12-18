extends RefCounted
class_name MapRubricV5

## Kinetic Crucible — Rubric v6.0 Evaluator (Absolute AAA Calibration)
## 12 smooth-scaled pillars (100 base pts: 46 direct Beauty/Layout/Spectacle, 53 incl. Pacing Arc)
## + 12 adversarial exploit detectors (#25..#36, appended onto v4.1's 24).
## Zero preload of MapSchema.gd (no circular dependency); receives helper context dict from score_map().

const RUBRIC_VERSION := "6.0"
const BEAUTY_LAYOUT_MAX := 46

const DIRS_4: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]

const SOLID_WALL_KINDS: Array[String] = [
	"SOLID_STONE",
	"CRACKED_WALL",
	"WATER_GRATE",
	"OIL_PIPE",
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

const HERO_LANDMARK_KINDS: Array[String] = [
	"SCENIC_WATERFALL",
	"MOLTEN_CASCADE",
	"BLAST_FURNACE",
	"FOUNDRY_WHEEL",
	"COLOSSUS_MOLD",
	"ROSE_WINDOW",
	"GANTRY_CRANE",
	"CRUCIBLE_CAULDRON",
	"WARRIOR_STATUE",
]

const KINETIC_LANDMARK_KINDS: Array[String] = [
	"SCENIC_WATERFALL",
	"MOLTEN_CASCADE",
	"FOUNDRY_WHEEL",
	"BLAST_FURNACE",
	"BELLOWS_RIG",
	"CASTING_BED",
	"COLOSSUS_MOLD",
	"CRUCIBLE_CAULDRON",
	"GANTRY_CRANE",
	"ROSE_WINDOW",
]

const LIVING_MOTION_LANDMARKS: Array[String] = [
	"SCENIC_WATERFALL",
	"MOLTEN_CASCADE",
	"FOUNDRY_WHEEL",
	"BELLOWS_RIG",
	"CASTING_BED",
]

const WARM_LANDMARK_KINDS: Array[String] = [
	"BLAST_FURNACE",
	"MOLTEN_CASCADE",
	"CASTING_BED",
	"CRUCIBLE_CAULDRON",
	"BELLOWS_RIG",
]

const COOL_LANDMARK_KINDS: Array[String] = [
	"SCENIC_WATERFALL",
]

const PERIODIC_HAZARD_KINDS: Array[String] = [
	"FLAME_VENT",
	"SHOCK_COIL",
	"FORGE_PISTON",
]

const PLATFORM_KINDS: Array[String] = [
	"SAW_TRACK",
	"RAIL_SHUTTLE",
	"FORGE_HOIST",
	"DRAWBRIDGE",
	"CRUMBLING_SLAB",
]

const LANE_OBS_KINDS: Array[String] = [
	"FLAME_VENT",
	"SHOCK_COIL",
	"SAW_TRACK",
	"RAIL_SHUTTLE",
	"BELLOWS_DAMPER",
	"SLAG_SLUICE",
]

const ACTIVE_HAZARD_KINDS: Array[String] = [
	"FLAME_VENT",
	"SHOCK_COIL",
	"FORGE_PISTON",
	"SAW_TRACK",
	"RAIL_SHUTTLE",
	"FORGE_HOIST",
	"CRUMBLING_SLAB",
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

const ACTIVE_SURFACE_KINDS: Array[String] = [
	"WET",
	"OIL",
	"ICE",
	"ACID",
]

const LIGHT_LANDMARK_KINDS: Array[String] = [
	"BLAST_FURNACE",
	"MOLTEN_CASCADE",
	"CASTING_BED",
	"CRUCIBLE_CAULDRON",
]

static func grade_for_score(total: int, penalty_total: int = 0, sim_verified: bool = false) -> Dictionary:
	var eff: int = clampi(total, 0, 100)
	if eff >= 95 and penalty_total == 0 and sim_verified:
		return {"grade": "S+", "title": "Mythic Crucible", "color": Color("#f0abfc")}
	if eff >= 88 and penalty_total == 0:
		return {"grade": "S", "title": "Flagship Masterpiece", "color": Color("#fde047")}
	if eff >= 78:
		return {"grade": "A", "title": "Strong Curated Floor", "color": Color("#4ade80")}
	if eff >= 68:
		return {"grade": "B", "title": "Solid Blueprint", "color": Color("#38bdf8")}
	if eff >= 55:
		return {"grade": "C", "title": "Early Draft", "color": Color("#fb923c")}
	if eff >= 40:
		return {"grade": "D", "title": "Weak Structure", "color": Color("#f87171")}
	return {"grade": "F", "title": "Broken / Soft-Locked", "color": Color("#ef4444")}

static func evaluate(doc: Dictionary, ctx: Dictionary) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	var bridges: Dictionary = doc.get("wooden_bridges", {})
	var doors: Dictionary = doc.get("doors", {})
	var elev: Dictionary = doc.get("elevation", {})
	var ramps: Dictionary = doc.get("ramps", {})
	var weak_ledges: Dictionary = doc.get("weak_ledges", {})
	var wall_hazards: Dictionary = doc.get("wall_hazards", {})
	var carpets: Dictionary = doc.get("carpets", {})
	var floor_grates: Dictionary = doc.get("floor_grates", {})
	var surfaces: Dictionary = doc.get("surfaces", {})
	var air_gases: Dictionary = doc.get("air_gases_init", {})
	var chandeliers: Array = doc.get("chandeliers", [])
	var traps: Array = doc.get("traps", [])
	var obstacles: Array = doc.get("obstacles", [])
	var props: Array = doc.get("props", [])
	var monsters: Array = doc.get("monsters", [])
	var scars: Array = doc.get("floor_scars", [])
	var decor_props: Array = doc.get("decor_props", [])
	var room_meta: Array = doc.get("room_meta", [])
	var clere: Array = doc.get("clerestory_spots", [])
	var scenic: Array = doc.get("scenic_landmarks", [])
	var flumes: Array = doc.get("waterfall_flumes", [])
	var challenges: Array = doc.get("accident_challenges", [])
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var sp: Vector2i = doc.get("stairs_pos", Vector2i(mw - 4, 4))
	var biome_depth: int = clampi(int(doc.get("biome_depth", 1)), 1, 18)

	var can_reach: bool = bool(ctx.get("can_reach", false))
	var spawn_aggro_warn: bool = bool(ctx.get("spawn_aggro_warn", false))
	var spawn_valid: bool = bool(ctx.get("spawn_valid", false))
	var playable_tiles: int = int(ctx.get("playable_tiles", 0))
	var active_elev_tiers: int = int(ctx.get("active_elev_tiers", 1))
	var distinct_routes: int = int(ctx.get("distinct_routes", 0))
	var min_resist: int = int(ctx.get("min_resist", -1))
	var distributed_seal_locks: int = int(ctx.get("distributed_seal_locks", 0))
	var post_ov_mech_resist: int = int(ctx.get("post_ov_mech_resist", -1))
	var distinct_paths: Array = ctx.get("distinct_paths", [])
	var bypass_path: Array = ctx.get("bypass_path", [])
	var dead_sec: int = int(ctx.get("dead_sec", 0))
	var total_sec: int = maxi(1, int(ctx.get("total_sec", 1)))
	var dead_ratio: float = float(ctx.get("dead_ratio", 0.0))
	var ok_cnt: int = int(ctx.get("ok_cnt", 0))
	var double_duty_obs: int = int(ctx.get("double_duty_obs", 0))
	var distinct_phases_cnt: int = int(ctx.get("distinct_phases_cnt", 0))
	var syn_tags: Array = ctx.get("syn_tags", [])
	var std_mons_cnt: int = int(ctx.get("std_mons_cnt", 0))
	var mon_archs_cnt: int = int(ctx.get("mon_archs_cnt", 0))
	var patrolling_mons: int = int(ctx.get("patrolling_mons", 0))
	var overseer_count: int = int(ctx.get("overseer_count", 0))
	var ov_hazards: int = int(ctx.get("ov_hazards", 0))
	var h_torv: float = clampf(float(ctx.get("h_torv", 0.0)), 0.0, 2.5)
	var h_nyx: float = clampf(float(ctx.get("h_nyx", 0.0)), 0.0, 2.5)
	var h_vesp: float = clampf(float(ctx.get("h_vesp", 0.0)), 0.0, 2.5)
	var h_sera: float = clampf(float(ctx.get("h_sera", 0.0)), 0.0, 2.5)
	var o1: int = int(ctx.get("o1", 0))
	var o2: int = int(ctx.get("o2", 0))
	var o3: int = int(ctx.get("o3", 0))
	var pr1: int = int(ctx.get("pr1", 0))
	var pr3: int = int(ctx.get("pr3", 0))
	var cond_distinct_cnt: int = int(ctx.get("cond_distinct_cnt", 1))
	var err_all: int = int(ctx.get("err_all", 0))
	var ind_purp_ok: bool = bool(ctx.get("ind_purp_ok", false))
	var anach_list: Array = ctx.get("anach_list", [])
	var chap_i: int = int(ctx.get("chap_i", 1))
	var chap_name: String = str(ctx.get("chap_name", "Crucible"))
	var fit_lbl: String = str(ctx.get("fit_lbl", "0 anach"))
	var spine_count: int = int(ctx.get("spine_count", 0))
	var sim_verified: bool = bool(ctx.get("sim_verified", false))
	var v4_p2: int = int(ctx.get("v4_p2", 0))
	var v4_p3: int = int(ctx.get("v4_p3", 0))
	var v4_p4: int = int(ctx.get("v4_p4", 0))
	var v4_p5: int = int(ctx.get("v4_p5", 0))
	var v4_p7: int = int(ctx.get("v4_p7", 0))
	var best_cw_saving: int = int(ctx.get("best_cw_saving", 0))

	var penalties: Array = []
	for p_raw in ctx.get("v4_penalties", []):
		penalties.append((p_raw as Dictionary).duplicate(true))
	var strengths: Array[String] = []
	var improvements: Array[String] = []

	# Precompute reusable spatial sets + flat PackedByteArrays (keeps evaluate() < 15 ms!)
	var n_cells: int = mw * mh
	var is_wall := PackedByteArray(); is_wall.resize(n_cells); is_wall.fill(0)
	var is_solid_wall := PackedByteArray(); is_solid_wall.resize(n_cells); is_solid_wall.fill(0)
	var is_chasm := PackedByteArray(); is_chasm.resize(n_cells); is_chasm.fill(0)
	var is_walk := PackedByteArray(); is_walk.resize(n_cells); is_walk.fill(0)
	var is_ramp := PackedByteArray(); is_ramp.resize(n_cells); is_ramp.fill(0)
	var is_plat := PackedByteArray(); is_plat.resize(n_cells); is_plat.fill(0)
	var is_obs_lane := PackedByteArray(); is_obs_lane.resize(n_cells); is_obs_lane.fill(0)
	var is_active_surf := PackedByteArray(); is_active_surf.resize(n_cells); is_active_surf.fill(0)
	var is_kb_surf := PackedByteArray(); is_kb_surf.resize(n_cells); is_kb_surf.fill(0)
	var el_arr := PackedByteArray(); el_arr.resize(n_cells); el_arr.fill(1)
	for ek in elev.keys():
		var ep: Vector2i = ek as Vector2i
		if ep.x >= 0 and ep.y >= 0 and ep.x < mw and ep.y < mh:
			el_arr[ep.y * mw + ep.x] = clampi(int(elev[ek]), 0, 255)
	for wk in walls.keys():
		var wp: Vector2i = wk as Vector2i
		if wp.x >= 0 and wp.y >= 0 and wp.x < mw and wp.y < mh:
			var wi: int = wp.y * mw + wp.x
			var wks: String = str(walls[wk])
			is_wall[wi] = 2 if wks == "PORTCULLIS_GATE" else 1
			if wks in SOLID_WALL_KINDS:
				is_solid_wall[wi] = 1
	for ck in chasms.keys():
		var cp: Vector2i = ck as Vector2i
		if cp.x >= 0 and cp.y >= 0 and cp.x < mw and cp.y < mh:
			is_chasm[cp.y * mw + cp.x] = 1
	for bk in bridges.keys():
		var bp: Vector2i = bk as Vector2i
		if bp.x >= 0 and bp.y >= 0 and bp.x < mw and bp.y < mh:
			is_chasm[bp.y * mw + bp.x] = 0
	for rk in ramps.keys():
		var rp: Vector2i = rk as Vector2i
		if rp.x >= 0 and rp.y >= 0 and rp.x < mw and rp.y < mh:
			is_ramp[rp.y * mw + rp.x] = 1
	for sfk in surfaces.keys():
		var sfp: Vector2i = sfk as Vector2i
		if sfp.x >= 0 and sfp.y >= 0 and sfp.x < mw and sfp.y < mh:
			var sfs: String = str(surfaces[sfk])
			if sfs in ACTIVE_SURFACE_KINDS:
				var sfi: int = sfp.y * mw + sfp.x
				is_active_surf[sfi] = 1
				if sfs == "ACID" or sfs == "OIL":
					is_kb_surf[sfi] = 1

	var walk_count: int = 0
	var occluded_set: Dictionary = {}
	var obs_lanes: Dictionary = {} # obs idx -> Array[Vector2i]
	for y in range(1, mh - 1):
		var row: int = y * mw
		for x in range(1, mw - 1):
			var idx: int = row + x
			if is_wall[idx] == 0 and is_chasm[idx] == 0:
				is_walk[idx] = 1
				walk_count += 1
				var s_idx: int = idx + mw
				if is_solid_wall[s_idx] == 1:
					occluded_set[Vector2i(x, y)] = true
				elif is_wall[s_idx] == 0 and is_chasm[s_idx] == 0 and el_arr[s_idx] - el_arr[idx] >= 2:
					if not bridges.has(Vector2i(x, y + 1)):
						occluded_set[Vector2i(x, y)] = true
	for oi in range(obstacles.size()):
		var ob: Dictionary = obstacles[oi] as Dictionary
		var lane: Array[Vector2i] = _trace_lane(doc, ob)
		obs_lanes[oi] = lane
		var ok: String = str(ob.get("kind", ""))
		var is_pl: bool = (ok in PLATFORM_KINDS)
		for lp in lane:
			if lp.x >= 0 and lp.y >= 0 and lp.x < mw and lp.y < mh:
				var li: int = lp.y * mw + lp.x
				is_obs_lane[li] = 1
				if is_pl:
					is_plat[li] = 1

	var grid: Dictionary = {
		"mw": mw, "mh": mh, "walk_count": walk_count,
		"is_wall": is_wall, "is_solid_wall": is_solid_wall, "is_chasm": is_chasm,
		"is_walk": is_walk, "is_ramp": is_ramp, "is_plat": is_plat,
		"is_obs_lane": is_obs_lane, "is_active_surf": is_active_surf,
		"is_kb_surf": is_kb_surf, "el_arr": el_arr,
	}

	var occlusion_ratio: float = float(occluded_set.size()) / float(maxi(1, walk_count))
	var sil: Dictionary = _compute_silhouette(mw, mh, walls, is_wall)
	var jacq: Dictionary = _compute_jacquaying(doc, distinct_paths, best_cw_saving)
	var tour_tiles: int = _compute_objective_tour(doc, grid)
	var spec: Dictionary = _compute_spectacle_secrets(doc, best_cw_saving)
	var grand: Dictionary = _compute_visual_grandeur(doc, ctx, grid, occlusion_ratio)
	var open_r: Dictionary = _compute_opening(doc, spawn_valid, spawn_aggro_warn, grid, grand["warm_pts"], grand["cool_pts"])
	var primary_path: Array = bypass_path if not bypass_path.is_empty() else (distinct_paths[0] if not distinct_paths.is_empty() else [])
	var sector4: Dictionary = _compute_4x4_empty_and_rooms(doc, grid, playable_tiles, std_mons_cnt)
	var pace: Dictionary = _compute_pacing_arc(doc, primary_path, grid, sector4, err_all)
	var squads: Dictionary = _compute_squads_and_surfaces(doc, walk_count, playable_tiles)
	var combat: Dictionary = _compute_combat_staging(doc, grid, squads)

	# 12 adversarial exploit detectors (#25..#36)
	var v5_diag: Dictionary = _detect_v5_exploits(doc, penalties, occluded_set, grid, obs_lanes, sil, sector4, float(grand["decor_scar_per_100"]), playable_tiles, active_elev_tiers, biome_depth)

	# ------------------------------------------------------------------
	# 12 Smooth-Scaled Pillars (100 Base Points)
	# ------------------------------------------------------------------
	var pillars: Array = []

	# 1. Opening Sightline & Vista Framing (9 pts)
	var p_open: int = clampi(int(round(float(open_r["score"]))), 0, 9)
	pillars.append({"id": "opening", "name": "Opening Sightline & Vista", "group": "beauty", "score": p_open, "max": 9, "detail": str(open_r["detail"])})
	if p_open >= 8:
		strengths.append("Dramatic opening sightline framing hero landmark & living motion inside frame-0 frustum.")
	elif p_open <= 5:
		improvements.append("Opening Vista (%d/9): light spawn well and place a hero landmark, >= 2-tier drop/chasm & living motion inside the frame-0 Camera3D frustum." % p_open)

	# 2. Macro-Layout, Silhouette & Non-Linear Loops (12 pts)
	var fill_r: float = float(sil["fill_ratio"])
	var opened_fill_r: float = float(sil["opened_fill_ratio"])
	var turns: int = int(sil["outer_turns"])
	var fill_comp: float = clampf((0.97 - fill_r) / (0.97 - 0.78), 0.0, 1.0) * 2.5
	var open_comp: float = clampf((0.96 - opened_fill_r) / (0.96 - 0.74), 0.0, 1.0) * 2.0
	var sil_pts: float = clampf(fill_comp + open_comp, 0.0, 4.5)
	if fill_r >= 0.96:
		# Near-full rectangles with 1-tile corner notches stay capped until outer rock is deeply carved.
		sil_pts = minf(sil_pts, 0.5)
	var tour_pts: float = 0.0
	if can_reach and tour_tiles > 0:
		if playable_tiles >= 500:
			if tour_tiles <= 78:
				tour_pts = 2.0
			elif tour_tiles <= 105:
				tour_pts = lerpf(2.0, 0.25, float(tour_tiles - 78) / 27.0)
			else:
				tour_pts = lerpf(0.25, 0.0, clampf(float(tour_tiles - 105) / 15.0, 0.0, 1.0))
		else:
			if tour_tiles <= 62:
				tour_pts = 2.0
			elif tour_tiles <= 92:
				tour_pts = lerpf(2.0, 0.2, float(tour_tiles - 62) / 30.0)
			else:
				tour_pts = 0.0
	var y_def: float = float(jacq["y_deflection"])
	var non_mono_pts: float = clampf((y_def - 0.14) / 0.30, 0.0, 1.0) * 1.5 if distinct_routes >= 2 else 0.2
	var tier_x: int = int(jacq["tier_crossings"])
	var cross_c: int = int(jacq["cross_connectors"])
	var loop_pts: float = clampf(float(mini(distinct_routes, 3)) * 0.40 + clampf(float(cross_c) / 6.0, 0.0, 1.0) * 0.95 + clampf(float(tier_x) / 6.0, 0.0, 1.0) * 0.75, 0.0, 2.5)
	var sc_cnt: int = int(jacq["shortcut_count"])
	var short_pts: float = clampf(float(sc_cnt) * 0.50, 0.0, 1.5)
	var p_layout: int = clampi(int(round(sil_pts + tour_pts + non_mono_pts + loop_pts + short_pts)), 0, 12)
	var layout_det: String = "fill %.2f (open %.2f) · tour %dt · %d loops · %d sc" % [fill_r, opened_fill_r, tour_tiles, cross_c, sc_cnt]
	pillars.append({"id": "layout_silhouette", "name": "Layout, Silhouette & Loops", "group": "beauty", "score": p_layout, "max": 12, "detail": layout_det})
	if p_layout >= 10:
		strengths.append("Organic carved silhouette (fill %.2f, opened %.2f) with tight %dt objective tour." % [fill_r, opened_fill_r, tour_tiles])
	elif p_layout <= 7:
		improvements.append("Layout & Silhouette (%d/12): carve deep negative-space voids (fill <= 0.78, opened <= 0.74) and keep the objective tour <= 78t with real shortcuts." % p_layout)

	# 3. Interactive Spectacle & Secrets (13 pts)
	var p_spec: int = clampi(int(round(float(spec["score"]))), 0, 13)
	pillars.append({"id": "spectacle_secrets", "name": "Interactive Spectacle & Secrets", "group": "beauty", "score": p_spec, "max": 13, "detail": str(spec["detail"])})
	if p_spec >= 11:
		strengths.append("Standout interactive spectacle (%d playable landmarks, %d causal setpieces, %d secrets)." % [int(spec["playable_landmarks"]), int(spec["causal_setpieces"]), int(spec["secret_count"])])
	elif p_spec <= 8:
		improvements.append("Spectacle & Secrets (%d/13): pair landmarks with live gameplay (e.g. rideable waterfall flume + timed [E] secret, Over-Stoke gate, prism relay) and co-located story vignettes." % p_spec)

	# 4. Visual Grandeur, Lighting & Atmosphere (12 pts)
	var p_grand: int = clampi(int(round(float(grand["score"]))), 0, 12)
	pillars.append({"id": "visual_grandeur", "name": "Visual Grandeur & Lighting", "group": "beauty", "score": p_grand, "max": 12, "detail": str(grand["detail"])})
	if p_grand >= 10:
		strengths.append("Rich visual grandeur across %d tiers with %d warm-vs-cool contrast pairs." % [active_elev_tiers, int(grand["warm_cool_pairs"])])
	elif p_grand <= 7:
		improvements.append("Visual Grandeur (%d/12): add sheer >= 2-tier overlooks, distribute focal landmarks per wing, and balance warm-vs-cool light contrast." % p_grand)

	var beauty_layout_score: int = p_open + p_layout + p_spec + p_grand

	# 5. Pacing Arc & Spatial Contrast (7 pts)
	var p_pace: int = clampi(int(round(float(pace["score"]))), 0, 7)
	pillars.append({"id": "pacing", "name": "Pacing Arc & Contrast", "group": "pacing", "score": p_pace, "max": 7, "detail": str(pace["detail"])})
	if p_pace <= 4:
		improvements.append("Pacing Arc (%d/7): alternate tight 1-2t thresholds with wide >= 6t vista reveals and keep a brief breather before the climax." % p_pace)

	# 6. Kinetic Combat Staging (9 pts)
	var p_combat: int = clampi(int(round(float(combat["score"]))), 0, 9)
	pillars.append({"id": "combat_staging", "name": "Kinetic Combat Staging", "group": "combat", "score": p_combat, "max": 9, "detail": str(combat["detail"])})
	if p_combat <= 5:
		improvements.append("Combat Staging (%d/9): place accessible +1/+2 high-ground flanks, footing-penalty pools (wet/oil/ice), and >= 3x3 knockback pockets near guards." % p_combat)

	# 7. Anti-Bypass & Objective Tension (7 pts)
	var lock_bonus: float = 0.0
	if playable_tiles >= 550:
		lock_bonus = 1.0 if distributed_seal_locks >= 2 else (0.4 if distributed_seal_locks == 1 else -0.5)
	elif distributed_seal_locks >= 1:
		lock_bonus = 0.75
	var resist_bonus: float = 0.5 if (can_reach and min_resist >= 40) else (0.2 if (can_reach and min_resist >= 28) else 0.0)
	var p_route_f: float = (float(v4_p2) / 14.0) * 5.5 + lock_bonus + resist_bonus
	var p_route: int = clampi(int(round(p_route_f)), 0, 7) if can_reach else 0
	pillars.append({"id": "routing", "name": "Anti-Bypass & Objectives", "group": "gameplay", "score": p_route, "max": 7, "detail": "%d routes · resist %d · %d locks · %d/4 spines" % [distinct_routes, maxi(0, min_resist), distributed_seal_locks, spine_count]})

	# 8. Mechanical Mastery & Rhythm (7 pts)
	var active_haz_kinds: Dictionary = {}
	for ob_ak in obstacles:
		var ak: String = str((ob_ak as Dictionary).get("kind", ""))
		if ak in ACTIVE_HAZARD_KINDS:
			active_haz_kinds[ak] = true
	var active_haz_cnt: int = active_haz_kinds.size()
	var rhythm_b: float = 0.75 if distinct_phases_cnt >= 3 else (0.25 if distinct_phases_cnt >= 2 else 0.0)
	var dd_b: float = clampf(float(double_duty_obs) / 18.0, 0.0, 0.75)
	var p_obs_f: float = (float(v4_p3) / 12.0) * 5.5 + rhythm_b + dd_b
	if playable_tiles < 360 and active_haz_cnt > 5:
		p_obs_f -= float(active_haz_cnt - 5) * 1.0
	elif playable_tiles >= 360 and active_haz_cnt >= 8:
		p_obs_f -= float(active_haz_cnt - 7) * 1.0
	var p_obs: int = clampi(int(round(p_obs_f)), 0, 7)
	pillars.append({"id": "obstacles", "name": "Mechanical Mastery & Rhythm", "group": "gameplay", "score": p_obs, "max": 7, "detail": "%d active/%d kinds · %d LOS · %d phases" % [active_haz_cnt, ok_cnt, double_duty_obs, distinct_phases_cnt]})

	# 9. Physics & Elemental Synergies (7 pts)
	var surf_pct: float = float(squads["surface_pct"])
	var rooms_surf_r: float = float(squads["rooms_with_surf_ratio"])
	var surf_factor: float = float(squads["surf_factor"])
	var chal_b: float = 1.0 if challenges.size() >= 2 else (0.4 if challenges.size() == 1 else 0.0)
	var base_syn: float = (float(v4_p4) / 12.0) * 3.75
	if surf_pct < 0.03:
		base_syn *= 0.75
	var p_syn: int = clampi(int(round(base_syn + surf_factor * 2.25 + chal_b)), 0, 7)
	var syn_preview: String = ", ".join(PackedStringArray(syn_tags.slice(0, 3)))
	pillars.append({"id": "synergy", "name": "Physics & Synergies", "group": "gameplay", "score": p_syn, "max": 7, "detail": "%d clusters · surf %.1f%% · %d chal (%s)" % [syn_tags.size(), surf_pct * 100.0, challenges.size(), syn_preview]})
	if surf_pct < 0.05:
		improvements.append("Synergy & Surfaces (%d/7): paint >= 8%% active WET/OIL/ICE/ACID coverage across >= 50%% of rooms (currently %.1f%%)." % [p_syn, surf_pct * 100.0])

	# 10. Enemy Choreography & Safe Patrols (6 pts)
	var squad_cnt: int = int(squads["squad_count"])
	var mixed_sq_cnt: int = int(squads["mixed_squad_count"])
	var max_arch_share: float = float(squads["max_archetype_share"])
	var base_ene: float = (float(v4_p5) / 11.0) * 2.5
	var sq_ene: float = clampf(float(squad_cnt) / 4.0, 0.0, 1.0) * 1.5 + clampf(float(mixed_sq_cnt) / 3.0, 0.0, 1.0) * 1.0
	var arch_cap_ene: float = 0.0
	if std_mons_cnt > 0:
		if max_arch_share <= 0.30:
			arch_cap_ene = 1.0
		elif max_arch_share <= 0.35:
			arch_cap_ene = lerpf(1.0, 0.5, (max_arch_share - 0.30) / 0.05)
		else:
			arch_cap_ene = maxf(-0.75, 0.5 - (max_arch_share - 0.35) * 8.0)
	var p_ene_f: float = base_ene + sq_ene + arch_cap_ene
	if int(v5_diag.get("unreachable_patrol_cnt", 0)) > 0:
		p_ene_f -= 1.5
	var p_ene: int = clampi(int(round(p_ene_f)), 0, 6)
	pillars.append({"id": "enemies", "name": "Enemy Choreography & Patrols", "group": "gameplay", "score": p_ene, "max": 6, "detail": "%d std/%d roles · %d sq (%d mix) · max %.0f%%" % [std_mons_cnt, mon_archs_cnt, squad_cnt, mixed_sq_cnt, max_arch_share * 100.0]})
	if squad_cnt < 2 and std_mons_cnt >= 4:
		improvements.append("Enemy Squads (%d/6): group guards into >= 4 mixed 2-3-enemy squads within 6.5t (currently %d) for domino & elemental combos." % [p_ene, squad_cnt])
	elif max_arch_share > 0.35 and std_mons_cnt >= 4:
		improvements.append("Archetype Balance (%d/6): single archetype is %.0f%% of Diff-1 guards — cap <= 30%%." % [p_ene, max_arch_share * 100.0])

	# 11. 4-Hero Parity (Weakest-Link Weighted, 6 pts)
	var sum_h: float = h_torv + h_nyx + h_vesp + h_sera
	var min_h: float = minf(minf(h_torv, h_nyx), minf(h_vesp, h_sera))
	var p_hero: int = clampi(int(round((0.5 * (sum_h / 10.0) + 0.5 * (min_h / 2.5)) * 6.0)), 0, 6)
	pillars.append({"id": "heroes", "name": "4-Hero Parity (Min-Weighted)", "group": "gameplay", "score": p_hero, "max": 6, "detail": "T:%.1f N:%.1f V:%.1f S:%.1f (min %.1f)" % [h_torv, h_nyx, h_vesp, h_sera, min_h]})
	if min_h < 1.5:
		improvements.append("Hero Parity (%d/6): weakest hero sits at %.1f/2.5 — add signature loops for all 4 heroes." % [p_hero, min_h])

	# 12. Difficulty Escalation (1->2->3, 5 pts)
	var p_diff: int = clampi(int(round((float(v4_p7) / 9.0) * 5.0)), 0, 5)
	pillars.append({"id": "difficulty", "name": "Difficulty Escalation", "group": "gameplay", "score": p_diff, "max": 5, "detail": "Obs %d->%d->%d · Props %d->%d · Conds %d/3" % [o1, o2, o3, pr1, pr3, cond_distinct_cnt]})

	var base_total: int = p_open + p_layout + p_spec + p_grand + p_pace + p_combat + p_route + p_obs + p_syn + p_ene + p_hero + p_diff
	var pen_total: int = 0
	for pen_r in penalties:
		pen_total += int((pen_r as Dictionary).get("pts", 0))
	var total: int = clampi(base_total - pen_total, 0, 100)
	var raw_uncapped_total: int = total
	if total >= 95 and (pen_total > 0 or not sim_verified):
		total = 94
	if total >= 88 and pen_total > 0:
		total = 87
	if (not can_reach) or spawn_aggro_warn:
		total = mini(total, 39)
	var g_info: Dictionary = grade_for_score(total, pen_total, sim_verified)

	var title_s: String = str(doc.get("title", "Untitled Map"))
	var top_str: String = strengths[0] if not strengths.is_empty() else "Clean architectural base ready for spectacle & layout sculpting."
	var top_imp: String = ""
	if not penalties.is_empty():
		top_imp = "FIX EXPLOIT FIRST -> %s" % str((penalties[0] as Dictionary).get("msg", ""))
	elif not improvements.is_empty():
		top_imp = improvements[0]
	elif raw_uncapped_total >= 95 and not sim_verified:
		top_imp = "Run sim_map_bot.gd --stamp-sim to earn the [SIM ✓] seal and unlock S+ (Mythic Crucible)!"
	else:
		top_imp = "Zero exploit deductions — ready for live playtest & 4-view critic sign-off!"
	var pen_note: String = (" (base %d, -%d penalties across %d exploit(s))" % [base_total, pen_total, penalties.size()]) if pen_total > 0 else " (0 exploit penalties)"
	var sim_note: String = " [SIM ✓]" if sim_verified else ""
	var narrative: String = "%s [Ch.%d %s] scores %d/100%s [%s — %s]%s · Beauty/Layout %d/%d across %dx%d (%d playable, fill %.2f, %d turns). Standout: %s Priority: %s" % [
		title_s, chap_i, chap_name, total, pen_note, str(g_info["grade"]), str(g_info["title"]), sim_note,
		beauty_layout_score, BEAUTY_LAYOUT_MAX, mw, mh, playable_tiles, fill_r, turns,
		top_str, top_imp,
	]

	var extra_metrics: Dictionary = {
		"rubric_version": RUBRIC_VERSION,
		"beauty_layout_score": beauty_layout_score,
		"beauty_layout_max": BEAUTY_LAYOUT_MAX,
		"sim_verified": sim_verified,
		"fill_ratio": snappedf(fill_r, 0.001),
		"outer_turns": turns,
		"y_deflection": snappedf(y_def, 0.001),
		"jacquaying_loops": cross_c,
		"tier_crossings": tier_x,
		"shortcut_count": sc_cnt,
		"interactive_spectacles": int(spec["playable_landmarks"]),
		"causal_setpieces": int(spec["causal_setpieces"]),
		"secret_count": int(spec["secret_count"]),
		"vignette_count": int(spec["vignette_count"]),
		"sheer_cliff_tiles": int(grand["sheer_cliffs"]),
		"focal_wings": int(grand["focal_wings"]),
		"warm_cool_pairs": int(grand["warm_cool_pairs"]),
		"occlusion_ratio": snappedf(occlusion_ratio, 0.001),
		"occluded_tiles": occluded_set.size(),
		"pacing_reveals": int(pace["reveals"]),
		"high_ground_encounters": int(combat["high_ground_encounters"]),
		"footing_encounters": int(combat["footing_encounters"]),
		"knockback_arenas": int(combat["knockback_arenas"]),
		"world_function_fit": fit_lbl,
		"v5_exploits_count": int(v5_diag.get("v5_pen_added", 0)),
		"empty_4x4_ratio": snappedf(float(sector4["empty_4x4_ratio"]), 0.001),
		"worst_room_tpg": snappedf(float(sector4["worst_room_tpg"]), 0.1),
		"decor_scar_per_100": snappedf(float(grand["decor_scar_per_100"]), 0.01),
		"squad_count": squad_cnt,
		"mixed_squad_count": mixed_sq_cnt,
		"max_archetype_share": snappedf(max_arch_share, 0.001),
		"surface_pct": snappedf(surf_pct, 0.001),
		"rooms_with_surf_ratio": snappedf(rooms_surf_r, 0.001),
		"objective_tour_tiles": tour_tiles,
		"opened_fill_ratio": snappedf(opened_fill_r, 0.001),
		"frame0_vista_hits": int(open_r["frame0_vista_hits"]),
		"v6_exploits_count": int(v5_diag.get("v6_pen_added", 0)),
	}

	return {
		"rubric_version": RUBRIC_VERSION,
		"total": total,
		"base_total": base_total,
		"penalty_total": pen_total,
		"beauty_layout_score": beauty_layout_score,
		"beauty_layout_max": BEAUTY_LAYOUT_MAX,
		"sim_verified": sim_verified,
		"grade": str(g_info["grade"]),
		"grade_title": str(g_info["title"]),
		"grade_color": g_info["color"],
		"pillars": pillars,
		"penalties": penalties,
		"strengths": strengths,
		"improvements": improvements,
		"narrative": narrative,
		"extra_metrics": extra_metrics,
	}

# ------------------------------------------------------------------------------
# Geometry, Silhouette & Topology Helpers
# ------------------------------------------------------------------------------

static func _compute_silhouette(mw: int, mh: int, walls: Dictionary, pre_wall: PackedByteArray = PackedByteArray()) -> Dictionary:
	# Flood-fill outer connected rock hull from the border using flat byte arrays for speed.
	var n: int = mw * mh
	if n <= 0:
		return {"fill_ratio": 1.0, "opened_fill_ratio": 1.0, "outer_turns": 0, "carved_cnt": 0}
	var is_wall: PackedByteArray = pre_wall
	if is_wall.size() != n:
		is_wall = PackedByteArray()
		is_wall.resize(n)
		is_wall.fill(0)
		for wk in walls.keys():
			var wp: Vector2i = wk as Vector2i
			if wp.x >= 0 and wp.y >= 0 and wp.x < mw and wp.y < mh:
				is_wall[wp.y * mw + wp.x] = 1
	var outer := PackedByteArray()
	outer.resize(n)
	outer.fill(0)
	var q: Array[int] = []
	for x in range(mw):
		var i0: int = x
		if is_wall[i0] != 0 and outer[i0] == 0:
			outer[i0] = 1
			q.append(i0)
		var i1: int = (mh - 1) * mw + x
		if is_wall[i1] != 0 and outer[i1] == 0:
			outer[i1] = 1
			q.append(i1)
	for y in range(1, mh - 1):
		var i2: int = y * mw
		if is_wall[i2] != 0 and outer[i2] == 0:
			outer[i2] = 1
			q.append(i2)
		var i3: int = y * mw + (mw - 1)
		if is_wall[i3] != 0 and outer[i3] == 0:
			outer[i3] = 1
			q.append(i3)
	var head: int = 0
	while head < q.size():
		var ci: int = q[head]
		head += 1
		var cx: int = ci % mw
		var cy: int = int(ci / mw)
		if cx + 1 < mw:
			var ni: int = ci + 1
			if is_wall[ni] != 0 and outer[ni] == 0:
				outer[ni] = 1
				q.append(ni)
		if cx - 1 >= 0:
			var ni2: int = ci - 1
			if is_wall[ni2] != 0 and outer[ni2] == 0:
				outer[ni2] = 1
				q.append(ni2)
		if cy + 1 < mh:
			var ni3: int = ci + mw
			if is_wall[ni3] != 0 and outer[ni3] == 0:
				outer[ni3] = 1
				q.append(ni3)
		if cy - 1 >= 0:
			var ni4: int = ci - mw
			if is_wall[ni4] != 0 and outer[ni4] == 0:
				outer[ni4] = 1
				q.append(ni4)

	var min_x: int = mw
	var max_x: int = -1
	var min_y: int = mh
	var max_y: int = -1
	var carved_cnt: int = 0
	for y in range(mh):
		var row: int = y * mw
		for x in range(mw):
			if outer[row + x] == 0:
				carved_cnt += 1
				if x < min_x: min_x = x
				if x > max_x: max_x = x
				if y < min_y: min_y = y
				if y > max_y: max_y = y
	if carved_cnt <= 0 or max_x < min_x:
		return {"fill_ratio": 1.0, "opened_fill_ratio": 1.0, "outer_turns": 0, "carved_cnt": 0}
	var bbox_area: int = (max_x - min_x + 1) * (max_y - min_y + 1)
	var fill_ratio: float = clampf(float(carved_cnt) / float(maxi(1, bbox_area)), 0.0, 1.0)

	# 2-tile-deep morphological opening on the carved non-outer region (erode x2, dilate x2, 4-neighbor)
	var mask_a := PackedByteArray()
	mask_a.resize(n)
	mask_a.fill(0)
	var oy0: int = maxi(1, min_y)
	var oy1: int = mini(mh - 2, max_y)
	var ox0: int = maxi(1, min_x)
	var ox1: int = mini(mw - 2, max_x)
	for y in range(oy0, oy1 + 1):
		var row: int = y * mw
		for x in range(ox0, ox1 + 1):
			if outer[row + x] == 0:
				mask_a[row + x] = 1
	var mask_b := PackedByteArray()
	mask_b.resize(n)
	for _er in range(2):
		mask_b.fill(0)
		for y in range(oy0, oy1 + 1):
			var row: int = y * mw
			for x in range(ox0, ox1 + 1):
				var idx: int = row + x
				if mask_a[idx] == 1 and mask_a[idx - 1] == 1 and mask_a[idx + 1] == 1 and mask_a[idx - mw] == 1 and mask_a[idx + mw] == 1:
					mask_b[idx] = 1
		var tmp_e := mask_a
		mask_a = mask_b
		mask_b = tmp_e
	var opened_cnt: int = 0
	for _dl in range(2):
		mask_b.fill(0)
		var last_dl: bool = (_dl == 1)
		for y in range(oy0, oy1 + 1):
			var row: int = y * mw
			for x in range(ox0, ox1 + 1):
				var idx: int = row + x
				if mask_a[idx] == 1 or mask_a[idx - 1] == 1 or mask_a[idx + 1] == 1 or mask_a[idx - mw] == 1 or mask_a[idx + mw] == 1:
					mask_b[idx] = 1
					if last_dl:
						opened_cnt += 1
		var tmp_d := mask_a
		mask_a = mask_b
		mask_b = tmp_d
	var opened_fill_ratio: float = clampf(float(opened_cnt) / float(maxi(1, bbox_area)), 0.0, 1.0)

	# Count L-corner vertices (1 or 3 of the 4 surrounding cells are carved) — a plain rectangle has exactly 4!
	var turns: int = 0
	var vx0: int = maxi(0, min_x)
	var vx1: int = mini(mw, max_x + 1)
	var vy0: int = maxi(0, min_y)
	var vy1: int = mini(mh, max_y + 1)
	for vy in range(vy0, vy1 + 1):
		var top_ok: bool = (vy > 0)
		var bot_ok: bool = (vy < mh)
		var r_top: int = (vy - 1) * mw
		var r_bot: int = vy * mw
		for vx in range(vx0, vx1 + 1):
			var tl: int = 1 if (top_ok and vx > 0 and outer[r_top + vx - 1] == 0) else 0
			var tr: int = 1 if (top_ok and vx < mw and outer[r_top + vx] == 0) else 0
			var bl: int = 1 if (bot_ok and vx > 0 and outer[r_bot + vx - 1] == 0) else 0
			var br: int = 1 if (bot_ok and vx < mw and outer[r_bot + vx] == 0) else 0
			var c_sum: int = tl + tr + bl + br
			if c_sum == 1 or c_sum == 3:
				turns += 1
			elif c_sum == 2 and tl == br:
				turns += 2
	return {"fill_ratio": fill_ratio, "opened_fill_ratio": opened_fill_ratio, "outer_turns": turns, "carved_cnt": carved_cnt}

static func _compute_jacquaying(doc: Dictionary, distinct_paths: Array, best_cw_saving: int) -> Dictionary:
	var doors: Dictionary = doc.get("doors", {})
	var ramps: Dictionary = doc.get("ramps", {})
	var weak_ledges: Dictionary = doc.get("weak_ledges", {})
	var obstacles: Array = doc.get("obstacles", [])
	var flumes: Array = doc.get("waterfall_flumes", [])
	var walls: Dictionary = doc.get("walls", {})

	var def_sum: float = 0.0
	var def_cnt: int = 0
	for path_raw in distinct_paths:
		var path: Array = path_raw as Array
		if path.size() < 4:
			continue
		var min_y: int = 9999
		var max_y: int = -9999
		var min_x: int = 9999
		var max_x: int = -9999
		for pv in path:
			var pt: Vector2i = pv as Vector2i
			if pt.y < min_y: min_y = pt.y
			if pt.y > max_y: max_y = pt.y
			if pt.x < min_x: min_x = pt.x
			if pt.x > max_x: max_x = pt.x
		var dx: int = maxi(1, max_x - min_x)
		var dy: int = maxi(0, max_y - min_y)
		# Measure actual path meander ratio (min(dx,dy)/max(dx,dy) + detour ratio)
		var aspect: float = float(mini(dx, dy)) / float(maxi(1, maxi(dx, dy)))
		var straight: float = maxf(1.0, Vector2((path[path.size() - 1] as Vector2i) - (path[0] as Vector2i)).length())
		var meander: float = clampf((float(path.size() - 1) / straight) - 1.0, 0.0, 0.6)
		def_sum += clampf(aspect * 0.55 + meander * 0.55, 0.0, 1.0)
		def_cnt += 1
	var y_def: float = (def_sum / float(def_cnt)) if def_cnt > 0 else 0.0

	var tier_x: int = mini(ramps.size(), 8) + mini(weak_ledges.size(), 3)
	var pulleys: int = 0
	var slag_gates: int = 0
	var gates: int = 0
	var open_d1_gates: Array[Vector2i] = _get_open_d1_winch_gates(obstacles)
	for ob_r in obstacles:
		var ob: Dictionary = ob_r as Dictionary
		var ok: String = str(ob.get("kind", ""))
		if ok == "FORGE_HOIST":
			tier_x += 2
		elif ok == "SABOTEUR_PULLEY":
			var lp: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
			if lp.x >= 0:
				pulleys += 1
				tier_x += 2
		elif ok == "SLAG_SEALED_GATE":
			var sgp: Vector2i = ob.get("pos", Vector2i(-99, -99))
			if not _near_vec_arr(open_d1_gates, sgp, 4.0):
				slag_gates += 1
		elif ok == "WINCH_GATE":
			gates += 1
	tier_x += flumes.size() * 2

	var cw_cnt: int = 0
	for wp in walls.keys():
		if str(walls[wp]) == "CRACKED_WALL":
			cw_cnt += 1
	var cross_connectors: int = doors.size() + gates + slag_gates + mini(cw_cnt, 3) + mini(ramps.size() / 2, 3)
	var shortcuts: int = pulleys + slag_gates + flumes.size() + (1 if best_cw_saving >= 10 else 0)
	return {
		"y_deflection": y_def,
		"tier_crossings": tier_x,
		"cross_connectors": cross_connectors,
		"shortcut_count": shortcuts,
	}

# ------------------------------------------------------------------------------
# Pillar 1, 3, 4, 5, 6 Evaluators (v6.0)
# ------------------------------------------------------------------------------

static func _in_cam_frustum(origin: Vector2i, target: Vector2i, origin_el: int = 0, target_el: int = 0) -> bool:
	# Calibrated elevation-aware Camera3D frustum (fov=31 deg, dist=22.68, pitch=38.4 deg, aspect=16/9).
	# Elevation shift = ELEV_STEP / TILE_3D / tan(38.4 deg) = 1.15 / 2.0 / 0.7926 ~= 0.725 tiles/tier.
	var dx: float = float(target.x - origin.x)
	var dy_eff: float = float(target.y - origin.y) + float(origin_el - target_el) * 0.725
	if dy_eff < -4.2 or dy_eff > 5.5:
		return false
	var half_w: float = 7.5 - 0.35 * dy_eff
	return absf(dx) <= half_w

static func _compute_opening(doc: Dictionary, spawn_valid: bool, spawn_aggro_warn: bool, grid: Dictionary, warm_pts: Array, cool_pts: Array) -> Dictionary:
	if not spawn_valid or spawn_aggro_warn:
		return {"score": 0.0, "frame0_vista_hits": 0, "detail": "unsafe or invalid spawn"}
	var mw: int = int(grid["mw"])
	var mh: int = int(grid["mh"])
	var is_wall: PackedByteArray = grid["is_wall"]
	var is_solid_wall: PackedByteArray = grid["is_solid_wall"]
	var is_chasm: PackedByteArray = grid["is_chasm"]
	var is_walk: PackedByteArray = grid["is_walk"]
	var el_arr: PackedByteArray = grid["el_arr"]
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	var elev: Dictionary = doc.get("elevation", {})
	var wall_hazards: Dictionary = doc.get("wall_hazards", {})
	var flumes: Array = doc.get("waterfall_flumes", [])
	var scenic: Array = doc.get("scenic_landmarks", [])
	var obstacles: Array = doc.get("obstacles", [])
	var monsters: Array = doc.get("monsters", [])
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var sp_el: int = int(el_arr[pp.y * mw + pp.x]) if _in_bounds(pp, mw, mh) else 1

	var pts: float = 1.5 # Safe valid spawn
	var notes: Array[String] = ["safe"]

	# Lit & framed arrival
	var has_light: bool = false
	for lp_arr in [warm_pts, cool_pts]:
		for lp in lp_arr:
			var lpv: Vector2i = lp as Vector2i
			var dxl: int = lpv.x - pp.x
			var dyl: int = lpv.y - pp.y
			if dxl * dxl + dyl * dyl <= 25:
				has_light = true
				break
		if has_light:
			break
	if has_light:
		pts += 1.0
		notes.append("lit")
	if sp_el >= 3:
		pts += 1.0
		notes.append("z=%d" % sp_el)
	elif sp_el >= 2:
		pts += 0.5
		notes.append("z=%d" % sp_el)

	# Continuous-flow waterfall anchors count as both hero landmark & living motion
	var cont_water_pts: Array[Vector2i] = []
	for wh_k in wall_hazards.keys():
		var wh: Dictionary = wall_hazards[wh_k] as Dictionary
		if str(wh.get("kind", "")) == "WATER_GRATE" and bool(wh.get("continuous_flow", false)):
			var whp: Vector2i = wh_k as Vector2i
			cont_water_pts.append(whp)
			var spout: Vector2i = whp + (wh.get("flow_dir", Vector2i(0, 1)) as Vector2i)
			if _in_bounds(spout, mw, mh):
				cont_water_pts.append(spout)
	for fl_r in flumes:
		var fl: Dictionary = fl_r as Dictionary
		if _is_flume_continuous(fl, wall_hazards):
			for et in fl.get("entry_tiles", []):
				cont_water_pts.append(et as Vector2i)
			for wt in fl.get("waypoints", []):
				cont_water_pts.append(wt as Vector2i)

	var f0_hero_set: Dictionary = {}
	var f0_motion_set: Dictionary = {}
	var f0_chasm: bool = false
	var f2_hero: bool = false
	var f2_motion: bool = false
	var f2_chasm: bool = false
	var seen_f0_tiers: Dictionary = {sp_el: true}
	var f0_water_hit: bool = false

	# Pre-filter scenic/obstacles/monsters to avoid repeated dict lookups across vantages
	var cand_scenic: Array = []
	for si in range(scenic.size()):
		var sl: Dictionary = scenic[si] as Dictionary
		var sk: String = str(sl.get("kind", ""))
		var is_h: bool = (sk in HERO_LANDMARK_KINDS)
		var is_m: bool = (sk in LIVING_MOTION_LANDMARKS)
		if not is_h and not is_m:
			continue
		var lp: Vector2i = sl.get("pos", Vector2i(-99, -99))
		if not _in_bounds(lp, mw, mh):
			continue
		if sk == "SCENIC_WATERFALL" and not _waterfall_has_backing(lp, mw, mh, walls, chasms, elev):
			continue
		cand_scenic.append([si, lp, int(el_arr[lp.y * mw + lp.x]), is_h, is_m])
	var cand_obs: Array = []
	for oi in range(obstacles.size()):
		var ob: Dictionary = obstacles[oi] as Dictionary
		var ok: String = str(ob.get("kind", ""))
		if ok in ["SAW_TRACK", "RAIL_SHUTTLE", "FORGE_HOIST", "FLAME_VENT", "SHOCK_COIL", "FORGE_PISTON"]:
			var op: Vector2i = ob.get("pos", Vector2i(-99, -99))
			if _in_bounds(op, mw, mh):
				cand_obs.append([oi, op, int(el_arr[op.y * mw + op.x])])
	var cand_mon: Array = []
	for mi in range(monsters.size()):
		var mo: Dictionary = monsters[mi] as Dictionary
		if not _passes_diff(mo, 1) or (mo.get("patrol_pts", []) as Array).size() < 2:
			continue
		var mp: Vector2i = mo.get("pos", Vector2i(-99, -99))
		if not _in_bounds(mp, mw, mh):
			continue
		var dxm: int = mp.x - pp.x
		var dym: int = mp.y - pp.y
		if dxm * dxm + dym * dym > 42:
			cand_mon.append([mi, mp, int(el_arr[mp.y * mw + mp.x])])

	var vantages: Array[Vector2i] = [pp]
	var built_steps: bool = false
	var vi: int = 0
	while vi < vantages.size():
		var vp: Vector2i = vantages[vi]
		var is_f0: bool = (vi == 0)
		vi += 1
		var vp_el: int = int(el_arr[vp.y * mw + vp.x]) if _in_bounds(vp, mw, mh) else sp_el
		var need_hero: bool = is_f0 or (f0_hero_set.is_empty() and not f2_hero)
		var need_mot: bool = is_f0 or (f0_motion_set.is_empty() and not f2_motion)
		var need_chasm: bool = is_f0 or ((not f0_chasm) and (not f2_chasm))
		if not is_f0 and not need_hero and not need_mot and not need_chasm:
			break
		if need_hero or need_mot:
			for cwp in cont_water_pts:
				var c_el: int = int(el_arr[cwp.y * mw + cwp.x]) if _in_bounds(cwp, mw, mh) else vp_el
				if _in_cam_frustum(vp, cwp, vp_el, c_el) and _wall_los_39_flat(is_wall, el_arr, mw, vp, cwp):
					if is_f0:
						f0_hero_set["CONT_WATER"] = true
						f0_motion_set["CONT_WATER"] = true
						f0_water_hit = true
						seen_f0_tiers[c_el] = true
					else:
						f2_hero = true
						f2_motion = true
						break
			for cs in cand_scenic:
				var is_h: bool = bool(cs[3])
				var is_m: bool = bool(cs[4])
				if not is_f0 and not ((need_hero and is_h and not f2_hero) or (need_mot and is_m and not f2_motion)):
					continue
				var lp: Vector2i = cs[1] as Vector2i
				var l_el: int = int(cs[2])
				if _in_cam_frustum(vp, lp, vp_el, l_el) and _wall_los_39_flat(is_wall, el_arr, mw, vp, lp):
					if is_f0:
						var tag: String = "SL_%d" % int(cs[0])
						if is_h: f0_hero_set[tag] = true
						if is_m: f0_motion_set[tag] = true
						seen_f0_tiers[l_el] = true
					else:
						if is_h: f2_hero = true
						if is_m: f2_motion = true
		if need_mot and (is_f0 or not f2_motion):
			for co in cand_obs:
				var op: Vector2i = co[1] as Vector2i
				var o_el: int = int(co[2])
				if _in_cam_frustum(vp, op, vp_el, o_el) and _wall_los_39_flat(is_wall, el_arr, mw, vp, op):
					if is_f0:
						f0_motion_set["OB_%d" % int(co[0])] = true
						seen_f0_tiers[o_el] = true
					else:
						f2_motion = true
						break
		if need_mot and (is_f0 or not f2_motion):
			for cm in cand_mon:
				var mp: Vector2i = cm[1] as Vector2i
				var m_el: int = int(cm[2])
				if _in_cam_frustum(vp, mp, vp_el, m_el) and _wall_los_39_flat(is_wall, el_arr, mw, vp, mp):
					if is_f0:
						f0_motion_set["M_%d" % int(cm[0])] = true
						seen_f0_tiers[m_el] = true
					else:
						f2_motion = true
						break
		if need_chasm:
			var y_lo: int = maxi(1, vp.y - 6)
			var y_hi: int = mini(mh - 2, vp.y + 6)
			var x_lo: int = maxi(1, vp.x - 9)
			var x_hi: int = mini(mw - 2, vp.x + 9)
			var done_scan: bool = false
			for ty in range(y_lo, y_hi + 1):
				var row_t: int = ty * mw
				for tx in range(x_lo, x_hi + 1):
					var ti: int = row_t + tx
					var te: int = int(el_arr[ti])
					var dy_eff: float = float(ty - vp.y) + float(vp_el - te) * 0.725
					if dy_eff < -4.2 or dy_eff > 5.5:
						continue
					if absf(float(tx - vp.x)) > 7.5 - 0.35 * dy_eff:
						continue
					if is_chasm[ti] == 1:
						if (is_f0 and (not f0_chasm or not seen_f0_tiers.has(0))) or (not is_f0 and not f2_chasm):
							if _wall_los_39_flat(is_wall, el_arr, mw, vp, Vector2i(tx, ty)):
								if is_f0:
									f0_chasm = true
									seen_f0_tiers[0] = true
								else:
									f2_chasm = true
									done_scan = true
									break
					elif is_walk[ti] == 1:
						var is_drop: bool = (vp_el - te >= 2)
						if is_f0 and ((is_drop and not f0_chasm) or not seen_f0_tiers.has(te)):
							if _wall_los_39_flat(is_wall, el_arr, mw, vp, Vector2i(tx, ty)):
								seen_f0_tiers[te] = true
								if is_drop:
									f0_chasm = true
						elif not is_f0 and is_drop and not f2_chasm:
							if _wall_los_39_flat(is_wall, el_arr, mw, vp, Vector2i(tx, ty)):
								f2_chasm = true
								done_scan = true
								break
				if done_scan or (is_f0 and f0_chasm and seen_f0_tiers.size() >= 3):
					break
		# Only expand 2-step vantages if any of the 3 frame-0 categories missed
		if is_f0 and not built_steps and (f0_hero_set.is_empty() or f0_motion_set.is_empty() or not f0_chasm):
			built_steps = true
			var vis_v: Dictionary = {pp: 0}
			var q_v: Array[Vector2i] = [pp]
			var head_v: int = 0
			while head_v < q_v.size():
				var cv: Vector2i = q_v[head_v]
				head_v += 1
				var cd: int = int(vis_v[cv])
				if cd >= 2:
					continue
				for d in DIRS_4:
					var nv: Vector2i = cv + d
					if not vis_v.has(nv) and _in_bounds(nv, mw, mh) and is_walk[nv.y * mw + nv.x] == 1:
						vis_v[nv] = cd + 1
						q_v.append(nv)
						vantages.append(nv)

	var f0_hero: bool = not f0_hero_set.is_empty()
	var f0_motion: bool = not f0_motion_set.is_empty()
	if f0_hero:
		pts += 2.0
		notes.append("f0:wf" if f0_water_hit else "f0:lm")
	elif f2_hero:
		pts += 0.8
		notes.append("+2s:lm")
	if f0_chasm:
		pts += 1.5
		notes.append("f0:drop")
	elif f2_chasm:
		pts += 0.6
		notes.append("+2s:drop")
	if f0_motion:
		pts += 1.5
		notes.append("f0:mot")
	elif f2_motion:
		pts += 0.6
		notes.append("+2s:mot")
	if seen_f0_tiers.size() >= 3:
		pts += 0.5
		notes.append("%dt" % seen_f0_tiers.size())
	elif seen_f0_tiers.size() >= 2:
		pts += 0.25

	# Deduct 1.5 if solid blocking walls occupy >= 5 of the 7 tiles directly south of spawn (y+2..y+3, x-3..x+3)
	var south_blocked_cols: int = 0
	for sdx in range(-3, 4):
		var sx_c: int = pp.x + sdx
		if sx_c < 0 or sx_c >= mw:
			continue
		var y2: int = pp.y + 2
		var y3: int = pp.y + 3
		if (y2 < mh and is_solid_wall[y2 * mw + sx_c] == 1) or (y3 < mh and is_solid_wall[y3 * mw + sx_c] == 1):
			south_blocked_cols += 1
	if south_blocked_cols >= 5:
		pts -= 1.5
		notes.append("south-blocked(-1.5)")

	var f0_all_hits: Dictionary = f0_hero_set.duplicate()
	for mk in f0_motion_set.keys():
		f0_all_hits[mk] = true
	var vista_hits: int = f0_all_hits.size() + (1 if f0_chasm else 0)
	return {"score": clampf(pts, 0.0, 9.0), "frame0_vista_hits": vista_hits, "detail": ", ".join(PackedStringArray(notes))}

static func _compute_spectacle_secrets(doc: Dictionary, best_cw_saving: int) -> Dictionary:
	var scenic: Array = doc.get("scenic_landmarks", [])
	var flumes: Array = doc.get("waterfall_flumes", [])
	var obstacles: Array = doc.get("obstacles", [])
	var props: Array = doc.get("props", [])
	var wall_hazards: Dictionary = doc.get("wall_hazards", {})
	var surfaces: Dictionary = doc.get("surfaces", {})
	var elev: Dictionary = doc.get("elevation", {})
	var chasms: Dictionary = doc.get("chasms", {})
	var chandeliers: Array = doc.get("chandeliers", [])
	var traps: Array = doc.get("traps", [])
	var scars: Array = doc.get("floor_scars", [])
	var walls: Dictionary = doc.get("walls", {})
	var clere: Array = doc.get("clerestory_spots", [])

	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var bridges: Dictionary = doc.get("wooden_bridges", {})
	var has_water_grate: bool = false
	var has_cont_water_grate: bool = false
	var has_visible_oil_pipe: bool = false
	var cont_water_grate_pts: Array[Vector2i] = []
	var dry_water_grate_pts: Array[Vector2i] = []
	var water_grate_pts: Array[Vector2i] = []
	for wp in wall_hazards.keys():
		var wh: Dictionary = wall_hazards[wp] as Dictionary
		var hk: String = str(wh.get("kind", ""))
		var fdir: Vector2i = wh.get("flow_dir", Vector2i(0, 1))
		if hk == "WATER_GRATE":
			has_water_grate = true
			water_grate_pts.append(wp as Vector2i)
			if bool(wh.get("continuous_flow", false)):
				has_cont_water_grate = true
				cont_water_grate_pts.append(wp as Vector2i)
			else:
				dry_water_grate_pts.append(wp as Vector2i)
		elif hk == "OIL_PIPE":
			if fdir != Vector2i(0, -1):
				has_visible_oil_pipe = true

	var cont_flumes: Array = []
	var dry_flumes: Array = []
	for fl_c in flumes:
		if _is_flume_continuous(fl_c as Dictionary, wall_hazards):
			cont_flumes.append(fl_c)
		else:
			dry_flumes.append(fl_c)

	var obs_by_kind: Dictionary = {}
	for ob_r in obstacles:
		var ob: Dictionary = ob_r as Dictionary
		var ok: String = str(ob.get("kind", ""))
		if not obs_by_kind.has(ok):
			obs_by_kind[ok] = []
		(obs_by_kind[ok] as Array).append(ob)

	var prop_by_kind: Dictionary = {}
	for pr_r in props:
		var pr: Dictionary = pr_r as Dictionary
		var pk: String = str(pr.get("prop_kind", ""))
		if not prop_by_kind.has(pk):
			prop_by_kind[pk] = []
		(prop_by_kind[pk] as Array).append(pr.get("pos", Vector2i(-99, -99)))

	var has_wet: bool = false
	var has_oil_basin: bool = false
	var has_water_basin: bool = false
	var has_acid: bool = false
	for sp_k in surfaces.keys():
		var sk: String = str(surfaces[sp_k])
		var se: int = int(elev.get(sp_k, 1))
		if sk == "WET":
			has_wet = true
			if se <= 0:
				has_water_basin = true
		elif sk == "OIL" and se <= 0:
			has_oil_basin = true
		elif sk == "ACID":
			has_acid = true

	# A. Kinetic Interactive Landmarks (up to 4.0 pts; decorative-only capped at 0.85)
	var playable_lm: int = 0
	var decor_lm_pts: float = 0.0
	var playable_lm_pts: float = 0.0
	var seen_playable_kinds: Dictionary = {}
	for sl_r in scenic:
		var sl: Dictionary = sl_r as Dictionary
		var sk: String = str(sl.get("kind", ""))
		if not (sk in KINETIC_LANDMARK_KINDS):
			continue
		var lp: Vector2i = sl.get("pos", Vector2i(-99, -99))
		var play_mult: float = 0.0
		if sk == "SCENIC_WATERFALL":
			if not _waterfall_has_backing(lp, mw, mh, walls, chasms, elev):
				continue
			if _near_flume(cont_flumes, lp, 5.0) or _near_vec_arr(cont_water_grate_pts, lp, 6.0):
				play_mult = 1.0
			elif _near_flume(dry_flumes, lp, 5.0) or _near_vec_arr(dry_water_grate_pts, lp, 6.0) or _near_obs_kind(obs_by_kind, ["SHOCK_COIL"], lp, 5.0):
				play_mult = 0.5
		elif sk in ["BLAST_FURNACE", "BELLOWS_RIG", "CASTING_BED", "MOLTEN_CASCADE"]:
			if _near_obs_kind(obs_by_kind, ["BELLOWS_DAMPER", "SLAG_SLUICE", "SLAG_SEALED_GATE", "FLAME_VENT"], lp, 6.0):
				play_mult = 1.0
		elif sk == "FOUNDRY_WHEEL":
			if _near_obs_kind(obs_by_kind, ["SAW_TRACK", "RAIL_SHUTTLE", "FORGE_HOIST"], lp, 5.0) or _near_flume(cont_flumes, lp, 5.0) or _near_vec_arr(cont_water_grate_pts, lp, 5.0):
				play_mult = 1.0
			elif _near_flume(dry_flumes, lp, 5.0) or _near_vec_arr(dry_water_grate_pts, lp, 5.0):
				play_mult = 0.5
		elif sk == "GANTRY_CRANE":
			if _near_chandeliers(chandeliers, lp, 5.0) or _near_obs_kind(obs_by_kind, ["FORGE_PISTON", "FORGE_HOIST", "RAIL_SHUTTLE"], lp, 5.0) or _near_vec_arr(prop_by_kind.get("FORGE_ANVIL", []), lp, 5.0):
				play_mult = 1.0
		elif sk == "ROSE_WINDOW":
			if _near_vec_arr(prop_by_kind.get("PRISM", []), lp, 6.0) or _near_vec_arr(prop_by_kind.get("SHRINE", []), lp, 6.0):
				play_mult = 1.0
		elif sk in ["COLOSSUS_MOLD", "CRUCIBLE_CAULDRON"]:
			if _near_obs_kind(obs_by_kind, ["BELLOWS_DAMPER", "SLAG_SLUICE", "FORGE_PISTON"], lp, 6.0):
				play_mult = 1.0
		if play_mult > 0.0:
			if play_mult >= 0.99:
				playable_lm += 1
			var base_w: float = 0.18 if seen_playable_kinds.has(sk) else 0.72
			playable_lm_pts += base_w * play_mult
			seen_playable_kinds[sk] = true
		else:
			decor_lm_pts += 0.20
	# Direct credit for WATER_GRATE / waterfall_flumes (full only when continuous_flow == true; dry = half)
	if not flumes.is_empty() or has_water_grate:
		var aq_mult: float = 1.0 if (not cont_flumes.is_empty() or has_cont_water_grate) else 0.5
		if aq_mult >= 0.99:
			playable_lm += 1
		playable_lm_pts += 0.72 * aq_mult
	var lm_score: float = clampf(minf(0.85, decor_lm_pts) + playable_lm_pts, 0.0, 4.0)

	# B. Multi-System Causal Setpieces (up to 3.5 pts, distinct weighted chains!)
	var causal_w: Dictionary = {}
	if not flumes.is_empty() and (has_water_grate or has_water_basin or _has_scenic_kind(scenic, "SCENIC_WATERFALL")):
		causal_w["aqueduct_flume"] = 1.0 if not cont_flumes.is_empty() else 0.5
	if obs_by_kind.has("BELLOWS_DAMPER") and (has_water_grate or has_wet or obs_by_kind.has("SLAG_SEALED_GATE")):
		var dampers: Array = obs_by_kind.get("BELLOWS_DAMPER", [])
		var slag_gates: Array = obs_by_kind.get("SLAG_SEALED_GATE", [])
		var mold_bed_pts: Array[Vector2i] = []
		for sl_mb in scenic:
			var smbk: String = str((sl_mb as Dictionary).get("kind", ""))
			if smbk in ["COLOSSUS_MOLD", "CASTING_BED"]:
				mold_bed_pts.append((sl_mb as Dictionary).get("pos", Vector2i(-99, -99)))
		var min_d_target: float = 999.0
		var min_d_gate: float = 999.0
		for dm_r in dampers:
			var dp: Vector2i = (dm_r as Dictionary).get("pos", Vector2i(-99, -99))
			for mbp in mold_bed_pts:
				min_d_target = minf(min_d_target, Vector2(mbp - dp).length())
			for sg_r in slag_gates:
				var sgp: Vector2i = (sg_r as Dictionary).get("pos", Vector2i(-99, -99))
				var dg: float = Vector2(sgp - dp).length()
				min_d_gate = minf(min_d_gate, dg)
				min_d_target = minf(min_d_target, dg)
		var gate_ok: bool = slag_gates.is_empty() or (min_d_gate <= 11.0)
		var in_frame_os: bool = (min_d_target <= 11.0) and gate_ok
		causal_w["thermal_overstoke"] = 1.0 if in_frame_os else 0.35
	if obs_by_kind.has("SLAG_SLUICE") and (has_oil_basin or has_wet or _has_scenic_kind(scenic, "CASTING_BED")):
		causal_w["slag_pour"] = 1.0
	var prisms: Array = prop_by_kind.get("PRISM", [])
	if prisms.size() >= 2 and _has_cardinal_prism_pair(prisms, walls) and (obs_by_kind.has("SHOCK_COIL") or has_wet or prop_by_kind.has("ARC_PYLON")):
		causal_w["multi_prism_relay"] = 1.0
	if has_visible_oil_pipe and has_oil_basin and (obs_by_kind.has("FLAME_VENT") or prop_by_kind.has("BRAZIER") or not traps.is_empty()):
		causal_w["oil_caldera"] = 1.0
	if not chandeliers.is_empty() and (prop_by_kind.has("OIL_CASK") or has_oil_basin or has_wet):
		causal_w["chandelier_killbox"] = 1.0
	var has_chasm_platform: bool = false
	for pk_m in ["SAW_TRACK", "RAIL_SHUTTLE"]:
		for ob_m in obs_by_kind.get(pk_m, []):
			for lp_m in _trace_lane(doc, ob_m as Dictionary):
				if chasms.has(lp_m):
					has_chasm_platform = true
					break
	if has_chasm_platform and (obs_by_kind.has("FLAME_VENT") or obs_by_kind.has("SHOCK_COIL") or prop_by_kind.has("OIL_CASK")):
		causal_w["platform_gauntlet"] = 1.0
	if has_acid and (has_wet or has_water_grate) and (obs_by_kind.has("DRAWBRIDGE") or prop_by_kind.has("FORGE_ANVIL")):
		causal_w["vitriol_quench"] = 1.0
	var causal_sum: float = 0.0
	var causal_full_cnt: int = 0
	for ck_v in causal_w.values():
		var wv: float = float(ck_v)
		causal_sum += wv
		if wv >= 0.5:
			causal_full_cnt += 1
	var causal_score: float = clampf(causal_sum / 5.5, 0.0, 1.0) * 3.5

	# C. Playable Secrets & Discovery (up to 3.5 pts)
	# Build occupied-tile set for grotto breathing room (incl. SHRINE flanking statues at (-1,0)/(+1,0))
	var grotto_blocked: Dictionary = {}
	for pr_r in props:
		var pr: Dictionary = pr_r as Dictionary
		var prp: Vector2i = pr.get("pos", Vector2i(-99, -99))
		grotto_blocked[prp] = true
		if str(pr.get("prop_kind", "")) == "SHRINE":
			grotto_blocked[prp + Vector2i(-1, 0)] = true
			grotto_blocked[prp + Vector2i(1, 0)] = true
	for sl_r in scenic:
		var sl: Dictionary = sl_r as Dictionary
		if str(sl.get("kind", "")) in SOLID_SCENIC_KINDS:
			grotto_blocked[sl.get("pos", Vector2i(-99, -99))] = true
	for ob_r in obstacles:
		grotto_blocked[(ob_r as Dictionary).get("pos", Vector2i(-99, -99))] = true

	var secret_cnt: int = 0
	var secret_pts: float = 0.0
	for fl_r in flumes:
		var fl: Dictionary = fl_r as Dictionary
		var fl_mult: float = 1.0 if _is_flume_continuous(fl, wall_hazards) else 0.5
		var swu: Array = fl.get("secret_window_u", [])
		var slt: Vector2i = fl.get("secret_landing_tile", Vector2i(-1, -1))
		if swu.size() >= 2 and slt.x >= 0 and slt.y >= 0:
			var slt_clear: bool = _in_bounds(slt, mw, mh) and not walls.has(slt) and (not chasms.has(slt) or bridges.has(slt)) and not grotto_blocked.has(slt)
			var open_around: int = 0
			for gdy in range(-1, 2):
				for gdx in range(-1, 2):
					if gdx == 0 and gdy == 0:
						continue
					var gp := Vector2i(slt.x + gdx, slt.y + gdy)
					if _in_bounds(gp, mw, mh) and not walls.has(gp) and (not chasms.has(gp) or bridges.has(gp)) and not grotto_blocked.has(gp):
						open_around += 1
			secret_cnt += 1
			if slt_clear and open_around >= 2:
				secret_pts += 1.45 * fl_mult
			elif slt_clear:
				secret_pts += 1.00 * fl_mult
			else:
				secret_pts += 0.65 * fl_mult
		else:
			secret_pts += 0.55 * fl_mult
	for ob_p in obs_by_kind.get("SABOTEUR_PULLEY", []):
		if ((ob_p as Dictionary).get("linked_switch_pos", Vector2i(-1, -1)) as Vector2i).x >= 0:
			secret_cnt += 1
			secret_pts += 0.80
	var open_d1_gates: Array[Vector2i] = _get_open_d1_winch_gates(obstacles)
	var has_meaningful_slag_gate: bool = false
	for sg_r in obs_by_kind.get("SLAG_SEALED_GATE", []):
		var sgp: Vector2i = (sg_r as Dictionary).get("pos", Vector2i(-99, -99))
		if not _near_vec_arr(open_d1_gates, sgp, 4.0):
			has_meaningful_slag_gate = true
			break
	if has_meaningful_slag_gate:
		secret_cnt += 1
		secret_pts += 0.65
	if best_cw_saving >= 12:
		secret_cnt += 1
		secret_pts += 0.70
	elif best_cw_saving >= 8:
		secret_pts += 0.30
	var secret_score: float = clampf(secret_pts, 0.0, 3.5)

	# D. Co-located Environmental Storytelling Vignettes (up to 2.0 pts)
	var scar_pts_by_k: Dictionary = {}
	for sc_r in scars:
		var sd: Dictionary = sc_r as Dictionary
		var sk2: String = str(sd.get("kind", ""))
		if not scar_pts_by_k.has(sk2):
			scar_pts_by_k[sk2] = []
		(scar_pts_by_k[sk2] as Array).append(sd.get("pos", Vector2i(-99, -99)))
	var scenic_pts_by_k: Dictionary = {}
	for sl_r2 in scenic:
		var sd2: Dictionary = sl_r2 as Dictionary
		var sk3: String = str(sd2.get("kind", ""))
		if not scenic_pts_by_k.has(sk3):
			scenic_pts_by_k[sk3] = []
		(scenic_pts_by_k[sk3] as Array).append(sd2.get("pos", Vector2i(-99, -99)))

	var vig_kinds: Dictionary = {}
	for dc_p in scenic_pts_by_k.get("DERAILED_CART", []):
		if _near_vec_arr(scenic_pts_by_k.get("ORE_RAIL", []), dc_p, 3.5) or _near_vec_arr(scar_pts_by_k.get("RUBBLE", []), dc_p, 3.5) or _near_vec_arr(scar_pts_by_k.get("BONES", []), dc_p, 3.5) or _near_vec_arr(scenic_pts_by_k.get("INGOT_STACK", []), dc_p, 3.5):
			vig_kinds["derailed_cart"] = true
	for wb_p in scenic_pts_by_k.get("SABOTEUR_WORKBENCH", []):
		if _near_obs_kind(obs_by_kind, ["SABOTEUR_PULLEY"], wb_p, 5.0) or _near_flume(flumes, wb_p, 5.0) or _near_cracked(walls, wb_p, 4.0):
			vig_kinds["saboteur_hideout"] = true
	for wp_s in scenic_pts_by_k.get("WARPLATE_STAGING", []) + scenic_pts_by_k.get("COLOSSUS_MOLD", []):
		if _near_vec_arr(scenic_pts_by_k.get("CASTING_BED", []), wp_s, 4.5) or _near_vec_arr(scenic_pts_by_k.get("INGOT_STACK", []), wp_s, 4.5) or _near_vec_arr(prop_by_kind.get("FORGE_ANVIL", []), wp_s, 4.5):
			vig_kinds["forge_assembly"] = true
	for tr_r in traps:
		var td: Dictionary = tr_r as Dictionary
		var tp: Vector2i = td.get("pos", Vector2i(-99, -99))
		if _near_vec_arr(scar_pts_by_k.get("SCORCH", []), tp, 3.0) or _near_vec_arr(scar_pts_by_k.get("BONES", []), tp, 3.0):
			vig_kinds["trap_warning"] = true
	for cw_p in walls.keys():
		if str(walls[cw_p]) == "CRACKED_WALL" and _near_vec_arr(scar_pts_by_k.get("RUBBLE", []), cw_p as Vector2i, 2.5):
			vig_kinds["breach_rubble"] = true
			break
	for st_p in prop_by_kind.get("SHRINE", []) + scenic_pts_by_k.get("WARRIOR_STATUE", []):
		if _near_vec_arr(scenic_pts_by_k.get("ROSE_WINDOW", []), st_p, 4.0) or _near_vec_arr(prop_by_kind.get("BRAZIER", []), st_p, 3.5) or _near_clere(clere, st_p, 3.5):
			vig_kinds["shrine_vignette"] = true
	var vig_score: float = clampf(float(vig_kinds.size()) / 4.0, 0.0, 1.0) * 2.0

	var total_s: float = lm_score + causal_score + secret_score + vig_score
	return {
		"score": total_s,
		"playable_landmarks": playable_lm,
		"causal_setpieces": causal_full_cnt,
		"secret_count": secret_cnt,
		"vignette_count": vig_kinds.size(),
		"detail": "%d playable lm · %d chains · %d secrets · %d vignettes" % [playable_lm, causal_full_cnt, secret_cnt, vig_kinds.size()],
	}

static func _compute_visual_grandeur(doc: Dictionary, ctx: Dictionary, grid: Dictionary, occlusion_ratio: float) -> Dictionary:
	var mw: int = int(grid["mw"])
	var mh: int = int(grid["mh"])
	var is_wall: PackedByteArray = grid["is_wall"]
	var is_chasm: PackedByteArray = grid["is_chasm"]
	var is_walk: PackedByteArray = grid["is_walk"]
	var is_ramp: PackedByteArray = grid["is_ramp"]
	var el_arr: PackedByteArray = grid["el_arr"]
	var carpets: Dictionary = doc.get("carpets", {})
	var floor_grates: Dictionary = doc.get("floor_grates", {})
	var wall_hazards: Dictionary = doc.get("wall_hazards", {})
	var surfaces: Dictionary = doc.get("surfaces", {})
	var scenic: Array = doc.get("scenic_landmarks", [])
	var decor_props: Array = doc.get("decor_props", [])
	var scars: Array = doc.get("floor_scars", [])
	var chandeliers: Array = doc.get("chandeliers", [])
	var props: Array = doc.get("props", [])
	var obstacles: Array = doc.get("obstacles", [])
	var clere: Array = doc.get("clerestory_spots", [])
	var room_meta: Array = doc.get("room_meta", [])
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var sp: Vector2i = doc.get("stairs_pos", Vector2i(mw - 4, 4))

	var active_elev_tiers: int = int(ctx.get("active_elev_tiers", 1))
	var playable_tiles: int = maxi(1, int(ctx.get("playable_tiles", int(grid["walk_count"]))))
	var ind_purp_ok: bool = bool(ctx.get("ind_purp_ok", false))
	var anach_list: Array = ctx.get("anach_list", [])

	# A. Verticality + sheer >= 2-tier cliffs/overlooks (2.5 pts) + wing occupancy
	var sheer: int = 0
	var z0_tiles: int = 0
	var occ_mask: int = 0
	var inv_cw: float = 3.0 / maxf(1.0, float(mw))
	var inv_ch: float = 2.0 / maxf(1.0, float(mh))
	for y in range(1, mh - 1):
		var row: int = y * mw
		var cy: int = mini(1, int(float(y) * inv_ch))
		for x in range(1, mw - 1):
			var idx: int = row + x
			if is_walk[idx] == 0:
				continue
			var cx: int = mini(2, int(float(x) * inv_cw))
			occ_mask |= (1 << (cy * 3 + cx))
			var pe: int = el_arr[idx]
			if pe == 0:
				z0_tiles += 1
			if is_ramp[idx] == 1 or pe == 0:
				continue
			var n0: int = idx + 1
			var n1: int = idx - 1
			var n2: int = idx + mw
			var n3: int = idx - mw
			if (is_wall[n0] == 0 and (is_chasm[n0] == 1 or (pe - el_arr[n0] >= 2 and is_ramp[n0] == 0))) \
				or (is_wall[n1] == 0 and (is_chasm[n1] == 1 or (pe - el_arr[n1] >= 2 and is_ramp[n1] == 0))) \
				or (is_wall[n2] == 0 and (is_chasm[n2] == 1 or (pe - el_arr[n2] >= 2 and is_ramp[n2] == 0))) \
				or (is_wall[n3] == 0 and (is_chasm[n3] == 1 or (pe - el_arr[n3] >= 2 and is_ramp[n3] == 0))):
				sheer += 1
	var tier_pts: float = 1.6 if active_elev_tiers >= 5 else (1.2 if active_elev_tiers == 4 else (0.8 if active_elev_tiers == 3 else (0.25 if active_elev_tiers == 2 else 0.0)))
	var cliff_pts: float = clampf(float(sheer) / 70.0, 0.0, 1.0) * 0.9
	var vert_score: float = tier_pts + cliff_pts

	# B. Per-wing focal anchors & dressing density per 100 playable tiles (3.0 pts)
	var occ_cells_cnt: int = 0
	for b_i in range(6):
		if (occ_mask & (1 << b_i)) != 0:
			occ_cells_cnt += 1
	var focal_mask: int = 0
	for sl_r in scenic:
		var lp: Vector2i = (sl_r as Dictionary).get("pos", Vector2i(-1, -1))
		if lp.x >= 0:
			focal_mask |= (1 << (clampi(int(float(lp.y) * inv_ch), 0, 1) * 3 + clampi(int(float(lp.x) * inv_cw), 0, 2)))
	for ch_r in chandeliers:
		var cp: Vector2i = (ch_r as Dictionary).get("pos", Vector2i(-1, -1))
		if cp.x >= 0:
			focal_mask |= (1 << (clampi(int(float(cp.y) * inv_ch), 0, 1) * 3 + clampi(int(float(cp.x) * inv_cw), 0, 2)))
	for pr_r in props:
		if str((pr_r as Dictionary).get("prop_kind", "")) == "SHRINE":
			var shp: Vector2i = (pr_r as Dictionary).get("pos", Vector2i(-1, -1))
			if shp.x >= 0:
				focal_mask |= (1 << (clampi(int(float(shp.y) * inv_ch), 0, 1) * 3 + clampi(int(float(shp.x) * inv_cw), 0, 2)))
	var focal_cnt: int = 0
	for b_i in range(6):
		if (focal_mask & (1 << b_i)) != 0:
			focal_cnt += 1
	var focal_ratio: float = float(focal_cnt) / float(maxi(1, occ_cells_cnt))
	var decor_scar_per_100: float = float(decor_props.size() + scars.size()) * 100.0 / float(playable_tiles)
	var decor_pts: float = 0.0
	if decor_scar_per_100 >= 6.5:
		decor_pts = 1.5
	elif decor_scar_per_100 >= 4.0:
		decor_pts = lerpf(0.9, 1.5, (decor_scar_per_100 - 4.0) / 2.5)
	elif decor_scar_per_100 >= 2.5:
		decor_pts = lerpf(0.2, 0.9, (decor_scar_per_100 - 2.5) / 1.5)
	else:
		decor_pts = lerpf(0.0, 0.2, clampf(decor_scar_per_100 / 2.5, 0.0, 1.0))
	var focal_score: float = focal_ratio * 1.5 + decor_pts

	# C. Dual-temperature lighting contrast & per-room light coverage (4.0 pts)
	var warm_pts: Array[Vector2i] = []
	var cool_pts: Array[Vector2i] = []
	var room_light_pts_arr: Array[Vector2i] = []
	for pr_r in props:
		var pr: Dictionary = pr_r as Dictionary
		var pk2: String = str(pr.get("prop_kind", ""))
		var pp0: Vector2i = pr.get("pos", Vector2i(-99, -99))
		if pk2 == "BRAZIER":
			warm_pts.append(pp0)
			room_light_pts_arr.append(pp0)
		elif pk2 in ["PRISM", "SHRINE"]:
			cool_pts.append(pp0)
			if pk2 == "PRISM":
				room_light_pts_arr.append(pp0)
	for sl_r in scenic:
		var sl: Dictionary = sl_r as Dictionary
		var sk2: String = str(sl.get("kind", ""))
		var sp0: Vector2i = sl.get("pos", Vector2i(-99, -99))
		if sk2 in WARM_LANDMARK_KINDS:
			warm_pts.append(sp0)
			if sk2 in LIGHT_LANDMARK_KINDS:
				room_light_pts_arr.append(sp0)
		elif sk2 in COOL_LANDMARK_KINDS:
			cool_pts.append(sp0)
		elif sk2 == "ROSE_WINDOW":
			var ck: String = str(sl.get("color_kind", "GOLD"))
			if ck == "SAPPHIRE":
				cool_pts.append(sp0)
			else:
				warm_pts.append(sp0)
			room_light_pts_arr.append(sp0)
	for ob_r in obstacles:
		var ob: Dictionary = ob_r as Dictionary
		var ok: String = str(ob.get("kind", ""))
		var op: Vector2i = ob.get("pos", Vector2i(-99, -99))
		if ok in ["FLAME_VENT", "SLAG_SLUICE"]:
			warm_pts.append(op)
			room_light_pts_arr.append(op)
		elif ok in ["SHOCK_COIL", "SEAL_LOCK"]:
			cool_pts.append(op)
			if ok == "SHOCK_COIL":
				room_light_pts_arr.append(op)
	for cl_r in clere:
		var cd: Dictionary = cl_r as Dictionary
		var cp2: Vector2i = cd.get("pos", Vector2i(-99, -99))
		var col: Color = cd.get("color", Color(0.84, 0.90, 1.0, 0.25))
		if col.r > col.b + 0.12:
			warm_pts.append(cp2)
		else:
			cool_pts.append(cp2)
		room_light_pts_arr.append(cp2)
	for wh_p in wall_hazards.keys():
		var wh: Dictionary = wall_hazards[wh_p] as Dictionary
		if str(wh.get("kind", "")) == "WATER_GRATE":
			cool_pts.append(wh_p as Vector2i)
			if bool(wh.get("continuous_flow", false)):
				room_light_pts_arr.append(wh_p as Vector2i)
	var surf_cool_step: int = 0
	for sf_p in surfaces.keys():
		if str(surfaces[sf_p]) in ["WET", "ICE"]:
			surf_cool_step += 1
			if surf_cool_step % 4 == 1:
				cool_pts.append(sf_p as Vector2i)

	var warm_cool_pairs: int = 0
	var used_cool := PackedByteArray()
	used_cool.resize(cool_pts.size())
	used_cool.fill(0)
	for wp in warm_pts:
		for ci in range(cool_pts.size()):
			if used_cool[ci] == 1:
				continue
			var cp_c: Vector2i = cool_pts[ci]
			var dxw: int = cp_c.x - wp.x
			var dyw: int = cp_c.y - wp.y
			var d2: int = dxw * dxw + dyw * dyw
			if d2 >= 7 and d2 <= 121:
				warm_cool_pairs += 1
				used_cool[ci] = 1
				break
	var contrast_pts: float = clampf(float(warm_cool_pairs) / 14.0, 0.0, 1.0) * 1.75
	var lit_anchors: int = 0
	var mid_anchor := Vector2i(int((pp.x + sp.x) / 2), int((pp.y + sp.y) / 2))
	for anc in [pp, sp, mid_anchor]:
		if _near_vec_arr(warm_pts, anc, 6.0) or _near_vec_arr(cool_pts, anc, 6.0):
			lit_anchors += 1
	var lit_rooms: int = 0
	for rm_r in room_meta:
		var rm: Dictionary = rm_r as Dictionary
		var rr: Rect2i = _room_rect(rm).grow(2)
		for lap in room_light_pts_arr:
			if rr.has_point(lap):
				lit_rooms += 1
				break
	var room_light_cov: float = (float(lit_rooms) / float(room_meta.size())) if not room_meta.is_empty() else 0.0
	var light_score: float = contrast_pts + (float(lit_anchors) / 3.0) * 0.75 + room_light_cov * 1.5

	# D. Axial framing, diegetic grounding & clean sightlines (2.5 pts)
	var ground_pts: float = 0.0
	if carpets.size() >= 8: ground_pts += 0.4
	elif carpets.size() >= 4: ground_pts += 0.2
	if ind_purp_ok: ground_pts += 0.4
	if anach_list.is_empty(): ground_pts += 0.45
	if (floor_grates.size() + wall_hazards.size()) >= 2 or z0_tiles >= 6: ground_pts += 0.4
	if room_meta.size() >= 3: ground_pts += 0.4
	elif room_meta.size() >= 1: ground_pts += 0.15
	if occlusion_ratio <= 0.14: ground_pts += 0.45
	elif occlusion_ratio <= 0.19: ground_pts += 0.2

	var total_g: float = vert_score + focal_score + light_score + ground_pts
	return {
		"score": total_g,
		"sheer_cliffs": sheer,
		"focal_wings": focal_cnt,
		"warm_cool_pairs": warm_cool_pairs,
		"lit_anchors": lit_anchors,
		"decor_scar_per_100": decor_scar_per_100,
		"room_light_cov": room_light_cov,
		"warm_pts": warm_pts,
		"cool_pts": cool_pts,
		"detail": "%dt · %.1f/100t · %d/%d lit rm · %d W/C" % [active_elev_tiers, decor_scar_per_100, lit_rooms, room_meta.size(), warm_cool_pairs],
	}

static func _compute_4x4_empty_and_rooms(doc: Dictionary, grid: Dictionary, playable_tiles: int, std_mons_cnt: int) -> Dictionary:
	var mw: int = int(grid["mw"])
	var mh: int = int(grid["mh"])
	var is_walk: PackedByteArray = grid["is_walk"]
	var sw_cnt: int = int((mw + 3) / 4)
	var sh_cnt: int = int((mh + 3) / 4)
	var content_arr := PackedByteArray()
	content_arr.resize(sw_cnt * sh_cnt)
	content_arr.fill(0)
	var mark4 := func(pt: Vector2i) -> void:
		if pt.x >= 0 and pt.y >= 0 and pt.x < mw and pt.y < mh:
			content_arr[int(pt.y / 4) * sw_cnt + int(pt.x / 4)] = 1
	mark4.call(doc.get("player_pos", Vector2i(-1, -1)) as Vector2i)
	mark4.call(doc.get("stairs_pos", Vector2i(-1, -1)) as Vector2i)
	mark4.call(doc.get("entry_pos", Vector2i(-1, -1)) as Vector2i)
	var d1_mon_pts: Array[Vector2i] = []
	for m_r in doc.get("monsters", []):
		var mo: Dictionary = m_r as Dictionary
		if _passes_diff(mo, 1):
			var mp: Vector2i = mo.get("pos", Vector2i(-1, -1))
			mark4.call(mp)
			d1_mon_pts.append(mp)
	for pr_r in doc.get("props", []):
		mark4.call((pr_r as Dictionary).get("pos", Vector2i(-1, -1)) as Vector2i)
	for ob_r in doc.get("obstacles", []):
		var ob: Dictionary = ob_r as Dictionary
		mark4.call(ob.get("pos", Vector2i(-1, -1)) as Vector2i)
		mark4.call(ob.get("linked_switch_pos", Vector2i(-1, -1)) as Vector2i)
	for tr_r in doc.get("traps", []):
		mark4.call((tr_r as Dictionary).get("pos", Vector2i(-1, -1)) as Vector2i)
	for ch_r in doc.get("chandeliers", []):
		var ch: Dictionary = ch_r as Dictionary
		mark4.call(ch.get("pos", Vector2i(-1, -1)) as Vector2i)
		mark4.call(ch.get("winch_pos", Vector2i(-1, -1)) as Vector2i)
	for sl_r in doc.get("scenic_landmarks", []):
		mark4.call((sl_r as Dictionary).get("pos", Vector2i(-1, -1)) as Vector2i)
	for dp_r in doc.get("decor_props", []):
		mark4.call((dp_r as Dictionary).get("pos", Vector2i(-1, -1)) as Vector2i)
	for fs_r in doc.get("floor_scars", []):
		mark4.call((fs_r as Dictionary).get("pos", Vector2i(-1, -1)) as Vector2i)
	var surfaces: Dictionary = doc.get("surfaces", {})
	for sk in surfaces.keys():
		if str(surfaces[sk]) in ACTIVE_SURFACE_KINDS:
			mark4.call(sk as Vector2i)
	var wall_hazards: Dictionary = doc.get("wall_hazards", {})
	for wk in wall_hazards.keys():
		var wp: Vector2i = wk as Vector2i
		mark4.call(wp)
		mark4.call(wp + ((wall_hazards[wk] as Dictionary).get("flow_dir", Vector2i(0, 1)) as Vector2i))

	var sec_walk := PackedByteArray()
	sec_walk.resize(sw_cnt * sh_cnt)
	sec_walk.fill(0)
	for y in range(1, mh - 1):
		var row: int = y * mw
		var srow: int = int(y / 4) * sw_cnt
		for x in range(1, mw - 1):
			if is_walk[row + x] == 1:
				sec_walk[srow + int(x / 4)] += 1
	var total_4: int = 0
	var empty_4: int = 0
	var first_empty_pos: Vector2i = doc.get("player_pos", Vector2i(4, 4)) as Vector2i
	for sy in range(sh_cnt):
		var srow: int = sy * sw_cnt
		for sx in range(sw_cnt):
			var si: int = srow + sx
			if sec_walk[si] >= 4:
				total_4 += 1
				if content_arr[si] == 0:
					if empty_4 == 0:
						first_empty_pos = Vector2i(clampi(sx * 4 + 2, 1, mw - 2), clampi(sy * 4 + 2, 1, mh - 2))
					empty_4 += 1
	var empty_ratio: float = float(empty_4) / float(maxi(1, total_4)) if total_4 > 0 else 0.0

	var worst_tpg: float = 0.0
	var had_room_45: bool = false
	var worst_60_tpg: float = 0.0
	var worst_60_name: String = ""
	var worst_60_pos: Vector2i = first_empty_pos
	for rm_r in doc.get("room_meta", []):
		var rm: Dictionary = rm_r as Dictionary
		var rr: Rect2i = _room_rect(rm)
		var ry0: int = maxi(0, rr.position.y)
		var ry1: int = mini(mh, rr.end.y)
		var rx0: int = maxi(0, rr.position.x)
		var rx1: int = mini(mw, rr.end.x)
		var wt: int = 0
		for y in range(ry0, ry1):
			var row: int = y * mw
			for x in range(rx0, rx1):
				wt += is_walk[row + x]
		if wt >= 45:
			had_room_45 = true
			var gc: int = 0
			for mp in d1_mon_pts:
				if rr.has_point(mp):
					gc += 1
			var tpg: float = float(wt) / float(maxi(1, gc))
			if tpg > worst_tpg:
				worst_tpg = tpg
			if wt >= 60 and tpg > worst_60_tpg:
				worst_60_tpg = tpg
				worst_60_name = str(rm.get("name", "Room"))
				worst_60_pos = rr.position + rr.size / 2
	if not had_room_45:
		worst_tpg = float(playable_tiles) / float(maxi(1, std_mons_cnt))
	return {
		"empty_4x4": empty_4,
		"total_4x4": total_4,
		"empty_4x4_ratio": empty_ratio,
		"first_empty_pos": first_empty_pos,
		"worst_room_tpg": worst_tpg,
		"worst_60_tpg": worst_60_tpg,
		"worst_60_name": worst_60_name,
		"worst_60_pos": worst_60_pos,
	}

static func _compute_squads_and_surfaces(doc: Dictionary, walk_count: int, playable_tiles: int) -> Dictionary:
	var d1_pts: Array[Vector2i] = []
	var d1_arch: Array[String] = []
	var arch_cnt: Dictionary = {}
	for m_r in doc.get("monsters", []):
		var mo: Dictionary = m_r as Dictionary
		if not _passes_diff(mo, 1):
			continue
		d1_pts.append(mo.get("pos", Vector2i(-99, -99)) as Vector2i)
		var ar: String = str(mo.get("archetype", "GOBLIN"))
		d1_arch.append(ar)
		arch_cnt[ar] = int(arch_cnt.get(ar, 0)) + 1
	var n_m: int = d1_pts.size()
	var vis := PackedByteArray()
	vis.resize(n_m)
	vis.fill(0)
	var squad_count: int = 0
	var mixed_squad_count: int = 0
	for i in range(n_m):
		if vis[i] == 1:
			continue
		vis[i] = 1
		var q: Array[int] = [i]
		var head: int = 0
		var kinds: Dictionary = {d1_arch[i]: true}
		while head < q.size():
			var ci: int = q[head]
			head += 1
			for j in range(n_m):
				if vis[j] == 0 and Vector2(d1_pts[j] - d1_pts[ci]).length() <= 6.5:
					vis[j] = 1
					q.append(j)
					kinds[d1_arch[j]] = true
		if q.size() >= 2:
			squad_count += 1
			if kinds.size() >= 2:
				mixed_squad_count += 1
	var max_ac: int = 0
	for cv in arch_cnt.values():
		max_ac = maxi(max_ac, int(cv))
	var max_arch_share: float = (float(max_ac) / float(n_m)) if n_m > 0 else 1.0

	var walls: Dictionary = doc.get("walls", {})
	var surfaces: Dictionary = doc.get("surfaces", {})
	var active_surf_pts: Array[Vector2i] = []
	for sk in surfaces.keys():
		var sp_k: Vector2i = sk as Vector2i
		if not walls.has(sp_k) and str(surfaces[sk]) in ACTIVE_SURFACE_KINDS:
			active_surf_pts.append(sp_k)
	var denom: int = maxi(1, playable_tiles if playable_tiles > 0 else walk_count)
	var surface_pct: float = float(active_surf_pts.size()) / float(denom)
	var room_meta: Array = doc.get("room_meta", [])
	var rooms_with_surf: int = 0
	for rm_r in room_meta:
		var rr: Rect2i = _room_rect(rm_r as Dictionary)
		for sp_k in active_surf_pts:
			if rr.has_point(sp_k):
				rooms_with_surf += 1
				break
	var rooms_with_surf_ratio: float = (float(rooms_with_surf) / float(room_meta.size())) if not room_meta.is_empty() else clampf(float(active_surf_pts.size()) / 24.0, 0.0, 1.0) * 0.5
	var pct_f: float = 0.0
	if surface_pct >= 0.08:
		pct_f = 1.0
	elif surface_pct >= 0.03:
		pct_f = lerpf(0.30, 1.0, (surface_pct - 0.03) / 0.05)
	else:
		pct_f = lerpf(0.0, 0.30, clampf(surface_pct / 0.03, 0.0, 1.0))
	var room_f: float = clampf(rooms_with_surf_ratio / 0.50, 0.0, 1.0)
	var surf_factor: float = pct_f * 0.65 + room_f * 0.35
	if surface_pct < 0.03:
		surf_factor = minf(surf_factor, 0.25)
	return {
		"d1_count": n_m,
		"squad_count": squad_count,
		"mixed_squad_count": mixed_squad_count,
		"max_archetype_share": max_arch_share,
		"surface_pct": surface_pct,
		"rooms_with_surf_ratio": rooms_with_surf_ratio,
		"surf_factor": surf_factor,
	}

static func _compute_pacing_arc(doc: Dictionary, primary_path: Array, grid: Dictionary, sector4: Dictionary, err_all: int) -> Dictionary:
	var mw: int = int(grid["mw"])
	var mh: int = int(grid["mh"])
	var is_walk: PackedByteArray = grid["is_walk"]
	var is_chasm: PackedByteArray = grid["is_chasm"]
	var is_obs_lane: PackedByteArray = grid["is_obs_lane"]
	var el_arr: PackedByteArray = grid["el_arr"]
	var d1_mon_pts: Array[Vector2i] = []
	for m_r in doc.get("monsters", []):
		var mo: Dictionary = m_r as Dictionary
		if _passes_diff(mo, 1):
			d1_mon_pts.append(mo.get("pos", Vector2i(-99, -99)) as Vector2i)

	var reveals: int = 0
	var tension_waves: int = 0
	var has_breather: bool = false
	if primary_path.size() >= 10:
		var clearances: Array[int] = []
		var tensions: Array[float] = []
		for pv in primary_path:
			var p: Vector2i = pv as Vector2i
			var clr: int = 0
			var near_chasm_or_drop: bool = false
			var pe: int = int(el_arr[p.y * mw + p.x]) if _in_bounds(p, mw, mh) else 1
			var y0: int = maxi(0, p.y - 2)
			var y1: int = mini(mh - 1, p.y + 2)
			var x0: int = maxi(0, p.x - 2)
			var x1: int = mini(mw - 1, p.x + 2)
			for qy in range(y0, y1 + 1):
				var row: int = qy * mw
				var ady: int = absi(qy - p.y)
				for qx in range(x0, x1 + 1):
					var qi: int = row + qx
					clr += is_walk[qi]
					if not near_chasm_or_drop and ady + absi(qx - p.x) <= 2:
						if is_chasm[qi] == 1 or pe - el_arr[qi] >= 2:
							near_chasm_or_drop = true
			if near_chasm_or_drop:
				clr += 3
			clearances.append(clr)

			var obs_hits: int = 0
			var ty0: int = maxi(0, p.y - 3)
			var ty1: int = mini(mh - 1, p.y + 3)
			var tx0: int = maxi(0, p.x - 3)
			var tx1: int = mini(mw - 1, p.x + 3)
			for qy2 in range(ty0, ty1 + 1):
				var row2: int = qy2 * mw
				for qx2 in range(tx0, tx1 + 1):
					obs_hits += is_obs_lane[row2 + qx2]
			var ten: float = float(obs_hits) * 0.4
			for mp in d1_mon_pts:
				var dxm: int = mp.x - p.x
				var dym: int = mp.y - p.y
				if dxm * dxm + dym * dym <= 20:
					ten += 1.2
			tensions.append(ten)

		var last_rev: int = -10
		for i in range(clearances.size() - 3):
			if i - last_rev < 5:
				continue
			if clearances[i] <= 12:
				for j in range(i + 2, mini(clearances.size(), i + 8)):
					if clearances[j] >= clearances[i] + 5 and clearances[j] >= 16:
						reveals += 1
						last_rev = j
						break

		var bins: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0]
		var counts: Array[int] = [0, 0, 0, 0, 0]
		for i in range(tensions.size()):
			var bi: int = clampi(int(float(i) * 5.0 / float(tensions.size())), 0, 4)
			bins[bi] += tensions[i]
			counts[bi] += 1
		var min_b: float = 999.0
		var max_b: float = 0.0
		for bi in range(5):
			if counts[bi] > 0:
				bins[bi] /= float(counts[bi])
			min_b = minf(min_b, bins[bi])
			max_b = maxf(max_b, bins[bi])
		if max_b - min_b >= 1.4:
			tension_waves += 1
		for bi in range(1, 4):
			if bins[bi] < bins[bi - 1] * 0.85 and bins[bi] < bins[bi + 1] * 0.85:
				has_breather = true
				tension_waves += 1
				break

	var empty_4_r: float = float(sector4["empty_4x4_ratio"])
	var worst_tpg: float = float(sector4["worst_room_tpg"])
	var rev_pts: float = clampf(float(reveals) / 2.0, 0.0, 1.0) * 1.5
	var wave_pts: float = 1.5 if (tension_waves >= 2 and has_breather) else (0.9 if tension_waves >= 1 else 0.2)
	var dead_pts: float = 0.0
	if empty_4_r <= 0.12:
		dead_pts = 2.0
	elif empty_4_r <= 0.20:
		dead_pts = lerpf(2.0, 1.1, (empty_4_r - 0.12) / 0.08)
	elif empty_4_r <= 0.30:
		dead_pts = lerpf(1.1, 0.1, (empty_4_r - 0.20) / 0.10)
	else:
		dead_pts = lerpf(0.1, 0.0, clampf((empty_4_r - 0.30) / 0.15, 0.0, 1.0))
	var tpg_pts: float = 0.0
	if worst_tpg <= 80.0:
		tpg_pts = 1.5
	elif worst_tpg <= 100.0:
		tpg_pts = lerpf(1.5, 0.75, (worst_tpg - 80.0) / 20.0)
	elif worst_tpg < 125.0:
		tpg_pts = lerpf(0.75, 0.0, (worst_tpg - 100.0) / 25.0)
	var err_pts: float = 0.5 if err_all == 0 else 0.0
	return {
		"score": rev_pts + wave_pts + dead_pts + tpg_pts + err_pts,
		"reveals": reveals,
		"has_breather": has_breather,
		"detail": "4×4 %.0f%% dead · max %.0f t/g · %d rev · %s" % [empty_4_r * 100.0, worst_tpg, reveals, "wave+rest" if has_breather else ("wave" if tension_waves >= 1 else "flat")],
	}

static func _compute_combat_staging(doc: Dictionary, grid: Dictionary, squads: Dictionary) -> Dictionary:
	var mw: int = int(grid["mw"])
	var mh: int = int(grid["mh"])
	var is_wall: PackedByteArray = grid["is_wall"]
	var is_chasm: PackedByteArray = grid["is_chasm"]
	var is_walk: PackedByteArray = grid["is_walk"]
	var is_obs_lane: PackedByteArray = grid["is_obs_lane"]
	var is_active_surf: PackedByteArray = grid["is_active_surf"]
	var is_kb_surf: PackedByteArray = grid["is_kb_surf"]
	var el_arr: PackedByteArray = grid["el_arr"]
	var monsters: Array = doc.get("monsters", [])
	var props: Array = doc.get("props", [])

	var pillar_set: Dictionary = {}
	for pr_r in props:
		if str((pr_r as Dictionary).get("prop_kind", "")) == "CRUMBLING_PILLAR":
			pillar_set[(pr_r as Dictionary).get("pos", Vector2i(-99, -99))] = true

	var d1_mons: int = 0
	var hg_cnt: int = 0
	var foot_cnt: int = 0
	var kb_cnt: int = 0
	var ranged_cnt: int = 0
	var ranged_cov: int = 0

	for m_r in monsters:
		var mo: Dictionary = m_r as Dictionary
		if not _passes_diff(mo, 1):
			continue
		d1_mons += 1
		var mp: Vector2i = mo.get("pos", Vector2i(-1, -1))
		if not _in_bounds(mp, mw, mh):
			continue
		var me: int = el_arr[mp.y * mw + mp.x]
		var has_hg: bool = false
		var has_foot: bool = false
		var has_kb_hazard: bool = false
		var open_nb: int = 0

		var y0: int = maxi(0, mp.y - 4)
		var y1: int = mini(mh - 1, mp.y + 4)
		var x0: int = maxi(0, mp.x - 4)
		var x1: int = mini(mw - 1, mp.x + 4)
		for qy in range(y0, y1 + 1):
			var row: int = qy * mw
			var dy: int = qy - mp.y
			var dy2: int = dy * dy
			for qx in range(x0, x1 + 1):
				var dx: int = qx - mp.x
				var d2: int = dx * dx + dy2
				var qi: int = row + qx
				if d2 <= 2:
					open_nb += is_walk[qi]
				if d2 <= 20 and not has_hg and is_walk[qi] == 1 and el_arr[qi] >= me + 1:
					if _wall_los_simple_flat(is_wall, mw, Vector2i(qx, qy), mp):
						has_hg = true
				if d2 <= 12:
					if not has_foot and is_active_surf[qi] == 1:
						has_foot = true
					if not has_kb_hazard:
						if is_chasm[qi] == 1 or is_obs_lane[qi] == 1 or is_kb_surf[qi] == 1 or (is_walk[qi] == 1 and me - el_arr[qi] >= 2):
							has_kb_hazard = true
		if has_hg: hg_cnt += 1
		if has_foot: foot_cnt += 1
		if has_kb_hazard and open_nb >= 5: kb_cnt += 1

		var arch: String = str(mo.get("archetype", ""))
		if arch in ["MARKSMAN", "ARC_ZEALOT"]:
			ranged_cnt += 1
			var cov: bool = false
			for d in DIRS_4:
				for step in range(2, 5):
					var q3 := mp + d * step
					if not _in_bounds(q3, mw, mh):
						break
					if is_wall[q3.y * mw + q3.x] != 0 or pillar_set.has(q3):
						cov = true
						break
				if cov:
					break
			if cov:
				ranged_cov += 1

	if d1_mons <= 0:
		return {"score": 0.0, "high_ground_encounters": 0, "footing_encounters": 0, "knockback_arenas": 0, "detail": "0 guards"}
	var sq_cnt: int = int(squads["squad_count"])
	var mix_sq: int = int(squads["mixed_squad_count"])
	var surf_pct: float = float(squads["surface_pct"])
	var surf_factor: float = float(squads["surf_factor"])
	var hg_pts: float = clampf((float(hg_cnt) / float(d1_mons)) / 0.55, 0.0, 1.0) * 2.0
	var foot_pts: float = clampf((float(foot_cnt) / float(d1_mons)) / 0.50, 0.0, 1.0) * 1.0 + surf_factor * 1.25
	if surf_pct < 0.03:
		foot_pts *= 0.45
	var kb_pts: float = clampf((float(kb_cnt) / float(d1_mons)) / 0.65, 0.0, 1.0) * 1.75
	var squad_pts: float = clampf(float(sq_cnt) / 4.0, 0.0, 1.0) * 1.50 + clampf(float(mix_sq) / 3.0, 0.0, 1.0) * 0.75
	var cov_pts: float = (float(ranged_cov) / float(maxi(1, ranged_cnt))) * 0.75 if ranged_cnt > 0 else 0.35
	return {
		"score": hg_pts + foot_pts + kb_pts + squad_pts + cov_pts,
		"high_ground_encounters": hg_cnt,
		"footing_encounters": foot_cnt,
		"knockback_arenas": kb_cnt,
		"detail": "HG %d/%d · foot %d/%d · KB %d/%d · %d sq" % [hg_cnt, d1_mons, foot_cnt, d1_mons, kb_cnt, d1_mons, sq_cnt],
	}

# ------------------------------------------------------------------------------
# 12 Adversarial Exploit Detectors (#25..#36)
# ------------------------------------------------------------------------------

static func _detect_v5_exploits(
	doc: Dictionary, penalties: Array, occluded_set: Dictionary,
	grid: Dictionary, obs_lanes: Dictionary, sil: Dictionary,
	sector4: Dictionary, decor_scar_per_100: float,
	playable_tiles: int, active_elev_tiers: int, biome_depth: int
) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	var bridges: Dictionary = doc.get("wooden_bridges", {})
	var elev: Dictionary = doc.get("elevation", {})
	var ramps: Dictionary = doc.get("ramps", {})
	var wall_hazards: Dictionary = doc.get("wall_hazards", {})
	var surfaces: Dictionary = doc.get("surfaces", {})
	var air_gases: Dictionary = doc.get("air_gases_init", {})
	var chandeliers: Array = doc.get("chandeliers", [])
	var traps: Array = doc.get("traps", [])
	var obstacles: Array = doc.get("obstacles", [])
	var props: Array = doc.get("props", [])
	var monsters: Array = doc.get("monsters", [])
	var scenic: Array = doc.get("scenic_landmarks", [])
	var flumes: Array = doc.get("waterfall_flumes", [])
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))

	var added: int = 0
	var unreachable_patrol_cnt: int = 0

	# #25: scenic_obstacle_overlap (-6)
	var solid_scenic_pos: Dictionary = {}
	for sl_r in scenic:
		var sl: Dictionary = sl_r as Dictionary
		var sk: String = str(sl.get("kind", ""))
		if sk in SOLID_SCENIC_KINDS:
			solid_scenic_pos[sl.get("pos", Vector2i(-99, -99))] = sk
	var hit_25: bool = false
	for oi in range(obstacles.size()):
		if hit_25: break
		var ob: Dictionary = obstacles[oi] as Dictionary
		var lane: Array = obs_lanes.get(oi, [ob.get("pos", Vector2i(-99, -99))])
		for lp_v in lane:
			var lp: Vector2i = lp_v as Vector2i
			if solid_scenic_pos.has(lp):
				penalties.append({
					"id": "scenic_obstacle_overlap",
					"pts": 6,
					"pos": lp,
					"msg": "Scenic/Obstacle Overlap (-6): %s clips solid landmark %s on tile %s — shift 1 tile apart!" % [str(ob.get("kind", "OBS")), str(solid_scenic_pos[lp]), str(lp)],
				})
				added += 1
				hit_25 = true
				break

	# #26: hazard_baked_patrol (-8) & #30: unreachable_patrol_leg (-6)
	var crumble_set: Dictionary = {}
	var unswitched_haz_set: Dictionary = {}
	var high_duty_haz_set: Dictionary = {}
	for oi in range(obstacles.size()):
		var ob: Dictionary = obstacles[oi] as Dictionary
		var ok: String = str(ob.get("kind", ""))
		var op: Vector2i = ob.get("pos", Vector2i(-99, -99))
		if ok == "CRUMBLING_SLAB":
			crumble_set[op] = true
		elif ok in PERIODIC_HAZARD_KINDS:
			var swp: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
			if swp.x < 0:
				var per: float = maxf(0.5, float(ob.get("period", 3.2)))
				var act: float = float(ob.get("active_dur", 1.0))
				for lp_v in obs_lanes.get(oi, [op]):
					unswitched_haz_set[lp_v] = ok
					if act / per >= 0.45:
						high_duty_haz_set[lp_v] = ok

	# Precompute O(1) connected walkable components (1x1 always; 2x2 only if a BOSS is present)
	var has_boss: bool = false
	for m_cb in monsters:
		if str((m_cb as Dictionary).get("archetype", "")) == "BOSS":
			has_boss = true
			break
	var comp_1: PackedInt32Array = _build_guard_components_grid(grid, false)
	var comp_2: PackedInt32Array = _build_guard_components_grid(grid, true) if has_boss else PackedInt32Array()

	var hit_26: bool = false
	var hit_30: bool = false
	for m_r in monsters:
		var mo: Dictionary = m_r as Dictionary
		var mp: Vector2i = mo.get("pos", Vector2i(-99, -99))
		var m_name: String = str(mo.get("name", mo.get("archetype", "Guard")))
		var is_boss: bool = (str(mo.get("archetype", "")) == "BOSS")
		var comp_arr: PackedInt32Array = comp_2 if is_boss else comp_1
		var pts_arr: Array = mo.get("patrol_pts", [])
		var check_pts: Array[Vector2i] = [mp]
		if pts_arr.size() >= 2:
			for pi in range(pts_arr.size()):
				var a: Vector2i = pts_arr[pi] as Vector2i
				var b: Vector2i = pts_arr[(pi + 1) % pts_arr.size()] as Vector2i
				if a != b:
					var ca: int = comp_arr[a.y * mw + a.x] if _in_bounds(a, mw, mh) else 0
					var cb: int = comp_arr[b.y * mw + b.x] if _in_bounds(b, mw, mh) else 0
					if ca <= 0 or ca != cb:
						unreachable_patrol_cnt += 1
						if not hit_30:
							penalties.append({
								"id": "unreachable_patrol_leg",
								"pts": 6,
								"pos": a,
								"msg": "Unreachable Patrol Leg (-6): '%s' cannot walk from %s to %s (wall, chasm, sheer step, or boss clearance)!" % [m_name, str(a), str(b)],
							})
							added += 1
							hit_30 = true
				for seg_p in _line_tiles(a, b):
					check_pts.append(seg_p)
		if not hit_26:
			for cp in check_pts:
				var why: String = ""
				var c_surf: String = str(surfaces.get(cp, ""))
				# Note: unwary patrols never trigger PRESSURE_PLATEs (RealTimeController.gd:7863), so only lethal idle tiles are flagged.
				if crumble_set.has(cp): why = "CRUMBLING_SLAB"
				elif c_surf == "ACID": why = "ACID pool"
				elif c_surf == "BURNING": why = "BURNING fire"
				elif cp == mp and unswitched_haz_set.has(cp): why = "un-switched %s" % str(unswitched_haz_set[cp])
				elif high_duty_haz_set.has(cp): why = "high-duty %s" % str(high_duty_haz_set[cp])
				if why != "":
					penalties.append({
						"id": "hazard_baked_patrol",
						"pts": 8,
						"pos": cp,
						"msg": "Hazard-Baked Patrol (-8): '%s' %s touches %s at %s — risks idle self-damage!" % [m_name, "spawn" if cp == mp else "patrol", why, str(cp)],
					})
					added += 1
					hit_26 = true
					break

	# #27: idle_auto_ignition (-6)
	var flammables: Dictionary = {}
	for sf_p in surfaces.keys():
		if str(surfaces[sf_p]) == "OIL":
			flammables[sf_p] = "OIL"
	for gp in air_gases.keys():
		flammables[gp] = "GAS"
	for bp in bridges.keys():
		flammables[bp] = "WOOD_BRIDGE"
	for pr_r in props:
		if str((pr_r as Dictionary).get("prop_kind", "")) == "OIL_CASK":
			flammables[(pr_r as Dictionary).get("pos", Vector2i(-99, -99))] = "OIL_CASK"
	var igniters: Array[Dictionary] = []
	for oi in range(obstacles.size()):
		var ob: Dictionary = obstacles[oi] as Dictionary
		if str(ob.get("kind", "")) == "FLAME_VENT" and ((ob.get("linked_switch_pos", Vector2i(-1, -1)) as Vector2i).x < 0):
			for lp_v in obs_lanes.get(oi, []):
				igniters.append({"pos": lp_v, "kind": "FLAME_VENT"})
	for pr_r in props:
		if str((pr_r as Dictionary).get("prop_kind", "")) == "BRAZIER":
			igniters.append({"pos": (pr_r as Dictionary).get("pos", Vector2i(-99, -99)), "kind": "BRAZIER"})
	# Matches engine ignition (ObstacleSystem.gd:1364): active FLAME_VENT lane overlaps flammable directly,
	# or a BRAZIER shares the exact same tile as OIL/GAS/WOOD_BRIDGE/OIL_CASK (adjacent brazier + oil is the intentional [E] tip combo).
	var hit_27: bool = false
	for ig in igniters:
		if hit_27: break
		var ip: Vector2i = ig["pos"] as Vector2i
		if flammables.has(ip):
			penalties.append({
				"id": "idle_auto_ignition",
				"pts": 6,
				"pos": ip,
				"msg": "Idle Auto-Ignition (-6): %s at %s overlaps %s on frame 0 — clear or separate the tile!" % [str(ig["kind"]), str(ip), str(flammables[ip])],
			})
			added += 1
			hit_27 = true

	# #28: occluded_interactable (-5)
	var interactables: Array[Dictionary] = []
	for ob_r in obstacles:
		var ob: Dictionary = ob_r as Dictionary
		var ok: String = str(ob.get("kind", ""))
		if ok in ["SEAL_LOCK", "SABOTEUR_PULLEY", "BELLOWS_DAMPER", "SLAG_SLUICE"]:
			interactables.append({"pos": ob.get("pos", Vector2i(-99, -99)), "kind": ok})
		var swp: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
		if swp.x >= 0 and ok != "SABOTEUR_PULLEY":
			interactables.append({"pos": swp, "kind": "FLOOR_SWITCH"})
	for ch_r in chandeliers:
		interactables.append({"pos": (ch_r as Dictionary).get("winch_pos", Vector2i(-99, -99)), "kind": "CHANDELIER_WINCH"})
	for tr_r in traps:
		if str((tr_r as Dictionary).get("kind", "")) == "PRESSURE_PLATE":
			interactables.append({"pos": (tr_r as Dictionary).get("pos", Vector2i(-99, -99)), "kind": "PRESSURE_PLATE"})
	for fl_r in flumes:
		for et in (fl_r as Dictionary).get("entry_tiles", []):
			interactables.append({"pos": et as Vector2i, "kind": "FLUME_ENTRY"})
	for ia in interactables:
		var iap: Vector2i = ia["pos"] as Vector2i
		if occluded_set.has(iap):
			penalties.append({
				"id": "occluded_interactable",
				"pts": 5,
				"pos": iap,
				"msg": "Occluded Interactable (-5): %s at %s sits directly behind a taller south wall/tier at 39.5° — shift north or open parapet!" % [str(ia["kind"]), str(iap)],
			})
			added += 1
			break

	# #29: live_cone_exposure (-5) — target watched across >= 50% of a guard's patrol poses
	var stealth_targets: Array[Dictionary] = [{"pos": pp, "kind": "SPAWN"}]
	for ch_r in chandeliers:
		if _passes_diff(ch_r as Dictionary, 1):
			stealth_targets.append({"pos": (ch_r as Dictionary).get("winch_pos", Vector2i(-99, -99)), "kind": "WINCH"})
	for ob_r in obstacles:
		var ob: Dictionary = ob_r as Dictionary
		if _passes_diff(ob, 1) and str(ob.get("kind", "")) == "SEAL_LOCK":
			stealth_targets.append({"pos": ob.get("pos", Vector2i(-99, -99)), "kind": "SEAL_LOCK"})
	var is_wall_g: PackedByteArray = grid["is_wall"]
	var hit_29: bool = false
	for m_r in monsters:
		if hit_29: break
		var mo: Dictionary = m_r as Dictionary
		if not _passes_diff(mo, 1):
			continue
		var poses: Array[Dictionary] = []
		var pts_m: Array = mo.get("patrol_pts", [])
		var m_pos: Vector2i = mo.get("pos", Vector2i(-99, -99))
		if pts_m.size() >= 2:
			for pi in range(pts_m.size()):
				var a: Vector2i = pts_m[pi] as Vector2i
				var b: Vector2i = pts_m[(pi + 1) % pts_m.size()] as Vector2i
				var dv := Vector2(b - a)
				var fd := dv.normalized() if dv.length_squared() > 0.01 else Vector2(-1.0, 0.0)
				poses.append({"pos": a, "dir": fd})
				if a.distance_to(b) >= 3.0:
					poses.append({"pos": Vector2i(int((a.x + b.x) / 2), int((a.y + b.y) / 2)), "dir": fd})
		else:
			poses.append({"pos": m_pos, "dir": Vector2(-1.0, 0.0)})
		for st in stealth_targets:
			var stp: Vector2i = st["pos"] as Vector2i
			if stp.x < 0:
				continue
			var seen_cnt: int = 0
			for po in poses:
				var gp2: Vector2i = po["pos"] as Vector2i
				var fd2: Vector2 = po["dir"] as Vector2
				var to_t := Vector2(stp - gp2)
				var d_t: float = to_t.length()
				var in_prox: bool = d_t <= 1.25
				var in_cone: bool = d_t <= 6.0 and d_t > 0.05 and to_t.normalized().dot(fd2) >= 0.62
				if (in_prox or in_cone) and _wall_los_simple_flat(is_wall_g, mw, gp2, stp):
					seen_cnt += 1
			var exp_limit: float = 0.75 if str(st["kind"]) == "SEAL_LOCK" else 0.50
			if seen_cnt > 0 and float(seen_cnt) / float(maxi(1, poses.size())) >= exp_limit:
				penalties.append({
					"id": "live_cone_exposure",
					"pts": 5,
					"pos": stp,
					"msg": "Live Vision-Cone Exposure (-5): %s at %s is watched by '%s' across %d/%d patrol poses — adjust winch or patrol loop!" % [str(st["kind"]), str(stp), str(mo.get("name", "Guard")), seen_cnt, poses.size()],
				})
				added += 1
				hit_29 = true
				break

	# #31: disconnected_plumbing (-4)
	var hit_31: bool = false
	for wh_p in wall_hazards.keys():
		if hit_31: break
		var wp: Vector2i = wh_p as Vector2i
		var wh: Dictionary = wall_hazards[wp] as Dictionary
		var fdir: Vector2i = wh.get("flow_dir", Vector2i(0, 1))
		var run: Dictionary = _predict_runoff(doc, wp, fdir, 24)
		if int(run["count"]) <= 1 or bool(run["hits_spawn"]):
			penalties.append({
				"id": "disconnected_plumbing",
				"pts": 4,
				"pos": wp,
				"msg": "Disconnected Plumbing (-4): %s at %s %s!" % [str(wh.get("kind", "PIPE")), str(wp), "floods Player Spawn" if bool(run["hits_spawn"]) else "is blocked (runoff <= 1 tile)"],
			})
			added += 1
			hit_31 = true
	if not hit_31 and biome_depth >= 10 and biome_depth <= 12:
		for tr_r in traps:
			var td: Dictionary = tr_r as Dictionary
			if str(td.get("kind", "")) == "PRESSURE_PLATE" and str(td.get("jet_kind", "")) == "WALL_FLAME_JET":
				penalties.append({
					"id": "disconnected_plumbing",
					"pts": 4,
					"pos": td.get("pos", pp),
					"msg": "Sooty Trap in Mirror Catacombs (-4): WALL_FLAME_JET at %s violates soot-free Ch. IV — swap to WALL_GALE_VENT!" % str(td.get("pos", pp)),
				})
				added += 1
				hit_31 = true
				break
	if not hit_31:
		for sl_r in scenic:
			var sl: Dictionary = sl_r as Dictionary
			var sk: String = str(sl.get("kind", ""))
			var lp: Vector2i = sl.get("pos", Vector2i(-99, -99))
			if sk == "SCENIC_WATERFALL":
				var ok_wf: bool = _near_flume(flumes, lp, 3.0) or _near_dict_key(chasms, lp, 2.5) or _near_dict_key(wall_hazards, lp, 3.0) or _near_surface_kind(surfaces, "WET", lp, 3.0)
				if not ok_wf:
					penalties.append({
						"id": "disconnected_plumbing",
						"pts": 4,
						"pos": lp,
						"msg": "Disconnected Waterfall (-4): SCENIC_WATERFALL at %s has no nearby chasm, water, flume, or aqueduct pipe!" % str(lp),
					})
					added += 1
					hit_31 = true
					break
			elif sk == "SLAG_CHANNEL":
				var has_src: bool = _near_scenic_kinds(scenic, ["BLAST_FURNACE", "CASTING_BED", "MOLTEN_CASCADE", "CRUCIBLE_CAULDRON"], lp, 4.5)
				if not has_src:
					for ob_r in obstacles:
						if str((ob_r as Dictionary).get("kind", "")) in ["SLAG_SLUICE", "BELLOWS_DAMPER"] and Vector2(((ob_r as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i) - lp).length() <= 4.5:
							has_src = true
							break
				if not has_src:
					penalties.append({
						"id": "disconnected_plumbing",
						"pts": 4,
						"pos": lp,
						"msg": "Disconnected Slag Channel (-4): SLAG_CHANNEL at %s is not connected to any furnace, sluice, or casting bed!" % str(lp),
					})
					added += 1
					hit_31 = true
					break

	# #32: boxy_flat_layout (-4)
	var fill_r: float = float(sil["fill_ratio"])
	var turns: int = int(sil["outer_turns"])
	if playable_tiles >= 500:
		if (fill_r >= 0.94 and turns <= 6) or active_elev_tiers <= 1:
			var reason: String = "completely flat (%d elevation tier)" % active_elev_tiers if active_elev_tiers <= 1 else "plain rectangle (fill %.2f, %d outer turns)" % [fill_r, turns]
			penalties.append({
				"id": "boxy_flat_layout",
				"pts": 4,
				"pos": pp,
				"msg": "Boxy / Flat Layout (-4): %s — carve eroded corners, recessed alcoves, or stepped cliff terraces!" % reason,
			})
			added += 1

	var v6_added: int = 0

	# #33: prop_patrol_overlap (-5) — Diff-overlapping solid prop on exact monster spawn or patrol_pts (Diff 1-3)
	var hit_33: bool = false
	for pr_r in props:
		if hit_33: break
		var pr: Dictionary = pr_r as Dictionary
		var pk: String = str(pr.get("prop_kind", ""))
		if not (pk in SOLID_PROP_KINDS):
			continue
		var pr_p: Vector2i = pr.get("pos", Vector2i(-99, -99))
		var p_lo: int = clampi(int(pr.get("min_diff", 1)), 1, 3)
		var p_hi: int = clampi(int(pr.get("max_diff", 3)), 1, 3)
		for m_r in monsters:
			var mo: Dictionary = m_r as Dictionary
			var m_lo: int = clampi(int(mo.get("min_diff", 1)), 1, 3)
			var m_hi: int = clampi(int(mo.get("max_diff", 3)), 1, 3)
			var ov_lo: int = maxi(p_lo, m_lo)
			var ov_hi: int = mini(p_hi, m_hi)
			if ov_lo > ov_hi:
				continue
			var match_kind: String = ""
			if (mo.get("pos", Vector2i(-99, -99)) as Vector2i) == pr_p:
				match_kind = "spawn"
			else:
				for wp_v in mo.get("patrol_pts", []):
					if (wp_v as Vector2i) == pr_p:
						match_kind = "patrol waypoint"
						break
			if match_kind != "":
				var d_tag: String = "Diff %d" % ov_lo if ov_lo == ov_hi else "Diff %d-%d" % [ov_lo, ov_hi]
				penalties.append({
					"id": "prop_patrol_overlap",
					"pts": 5,
					"pos": pr_p,
					"msg": "Prop/Patrol Overlap (-5): %s on %s shares exact tile with '%s' %s (%s) — nudge 1-2 tiles apart!" % [pk, str(pr_p), str(mo.get("name", "Guard")), match_kind, d_tag],
				})
				v6_added += 1
				hit_33 = true
				break

	# #34: prop_scenic_overlap (-4) — Any prop sharing exact tile of a solid vertical scenic landmark
	for pr_r in props:
		var pr: Dictionary = pr_r as Dictionary
		var pr_p: Vector2i = pr.get("pos", Vector2i(-99, -99))
		if solid_scenic_pos.has(pr_p):
			penalties.append({
				"id": "prop_scenic_overlap",
				"pts": 4,
				"pos": pr_p,
				"msg": "Prop/Scenic Overlap (-4): %s clips solid landmark %s on tile %s — shift 1-2 tiles clear!" % [str(pr.get("prop_kind", "PROP")), str(solid_scenic_pos[pr_p]), str(pr_p)],
			})
			v6_added += 1
			break

	# #35: south_wall_hazard (-5) — North-facing (0,-1) wall hazard / pressure-plate nozzle, or floating SCENIC_WATERFALL over chasm
	var hit_35: bool = false
	for wh_p in wall_hazards.keys():
		var wp: Vector2i = wh_p as Vector2i
		var wh: Dictionary = wall_hazards[wp] as Dictionary
		if (wh.get("flow_dir", Vector2i(0, 1)) as Vector2i) == Vector2i(0, -1):
			penalties.append({
				"id": "south_wall_hazard",
				"pts": 5,
				"pos": wp,
				"msg": "South-Wall Hazard (-5): %s at %s faces (0,-1) (hidden in south wall at 39.5°) — mount on north/side wall!" % [str(wh.get("kind", "PIPE")), str(wp)],
			})
			v6_added += 1
			hit_35 = true
			break
	if not hit_35:
		for tr_r in traps:
			var tr: Dictionary = tr_r as Dictionary
			if str(tr.get("kind", "")) == "PRESSURE_PLATE" and (tr.has("nozzle_pos") or tr.has("jet_dir")):
				if (tr.get("jet_dir", Vector2i.ZERO) as Vector2i) == Vector2i(0, -1):
					var np_tr: Vector2i = tr.get("nozzle_pos", tr.get("pos", pp)) as Vector2i
					penalties.append({
						"id": "south_wall_hazard",
						"pts": 5,
						"pos": np_tr,
						"msg": "South-Wall Nozzle (-5): PRESSURE_PLATE nozzle at %s fires (0,-1) from south wall (occluded at 39.5°) — relocate to north/side wall!" % str(np_tr),
					})
					v6_added += 1
					hit_35 = true
					break
	if not hit_35:
		for sl_r in scenic:
			var sl: Dictionary = sl_r as Dictionary
			if str(sl.get("kind", "")) == "SCENIC_WATERFALL":
				var lp: Vector2i = sl.get("pos", Vector2i(-99, -99))
				if chasms.has(lp) and not _waterfall_has_backing(lp, mw, mh, walls, chasms, elev):
					penalties.append({
						"id": "south_wall_hazard",
						"pts": 5,
						"pos": lp,
						"msg": "Floating Waterfall (-5): SCENIC_WATERFALL at %s sits directly on a chasm with no solid backing — anchor flush to a wall or north cliff lip!" % str(lp),
					})
					v6_added += 1
					break

	# #36: sparse_empty_room (-5) — Grand map (>= 500 playable) with dead 4x4 sectors, bare room, or low dressing density
	if playable_tiles >= 500:
		var e4_r: float = float(sector4.get("empty_4x4_ratio", 0.0))
		var w60_tpg: float = float(sector4.get("worst_60_tpg", 0.0))
		var rm_cnt: int = (doc.get("room_meta", []) as Array).size()
		var reasons: Array[String] = []
		var pen_p36: Vector2i = pp
		if e4_r > 0.28:
			reasons.append("4×4 dead %.0f%% > 28%%" % (e4_r * 100.0))
			pen_p36 = sector4.get("first_empty_pos", pp) as Vector2i
		if w60_tpg > 120.0:
			reasons.append("'%s' %.0f t/guard > 120" % [str(sector4.get("worst_60_name", "Room")), w60_tpg])
			pen_p36 = sector4.get("worst_60_pos", pen_p36) as Vector2i
		if rm_cnt >= 4 and decor_scar_per_100 < 2.5:
			reasons.append("decor+scar %.1f/100t < 2.5" % decor_scar_per_100)
		if not reasons.is_empty():
			penalties.append({
				"id": "sparse_empty_room",
				"pts": 5,
				"pos": pen_p36,
				"msg": "Sparse / Empty Room (-5): %s — tighten footprint, stage guard squads, and add clustered dressing!" % ", ".join(PackedStringArray(reasons)),
			})
			v6_added += 1

	return {"v5_pen_added": added, "v6_pen_added": v6_added, "unreachable_patrol_cnt": unreachable_patrol_cnt}

# ------------------------------------------------------------------------------
# Small Pure Utility Helpers
# ------------------------------------------------------------------------------

static func _in_bounds(p: Vector2i, mw: int, mh: int) -> bool:
	return p.x >= 0 and p.y >= 0 and p.x < mw and p.y < mh

static func _passes_diff(item: Dictionary, diff: int) -> bool:
	return diff >= int(item.get("min_diff", 1)) and diff <= int(item.get("max_diff", 3))

static func _trace_lane(doc: Dictionary, ob: Dictionary) -> Array[Vector2i]:
	var op: Vector2i = ob.get("pos", Vector2i(-99, -99))
	var ok: String = str(ob.get("kind", ""))
	if not (ok in LANE_OBS_KINDS):
		return [op]
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var odir: Vector2i = ob.get("dir", Vector2i(1, 0))
	if odir == Vector2i.ZERO:
		odir = Vector2i(1, 0)
	var olen: int = clampi(int(ob.get("length", 3)), 1, 14)
	var out: Array[Vector2i] = []
	for i in range(olen):
		var p: Vector2i = op + odir * i
		if not _in_bounds(p, mw, mh) or (i > 0 and walls.has(p) and str(walls[p]) != "PORTCULLIS_GATE"):
			break
		out.append(p)
	if out.is_empty():
		out.append(op)
	return out

static func _wall_los_simple(walls: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	var steps: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
	if steps <= 1:
		return true
	var fa := Vector2(float(a.x) + 0.5, float(a.y) + 0.5)
	var fb := Vector2(float(b.x) + 0.5, float(b.y) + 0.5)
	for i in range(1, steps):
		var t: float = float(i) / float(steps)
		var q: Vector2 = fa.lerp(fb, t)
		var gp := Vector2i(int(floor(q.x)), int(floor(q.y)))
		if gp == a or gp == b:
			continue
		if walls.has(gp) and str(walls[gp]) != "PORTCULLIS_GATE":
			return false
	return true

static func _wall_los_39(walls: Dictionary, elev: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	var steps: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
	if steps <= 1:
		return true
	var fa := Vector2(float(a.x) + 0.5, float(a.y) + 0.5)
	var fb := Vector2(float(b.x) + 0.5, float(b.y) + 0.5)
	var ea: float = float(int(elev.get(a, 1)))
	var eb: float = float(int(elev.get(b, 1)))
	for i in range(1, steps):
		var t: float = float(i) / float(steps)
		var q: Vector2 = fa.lerp(fb, t)
		var gp := Vector2i(int(floor(q.x)), int(floor(q.y)))
		if gp == a or gp == b:
			continue
		if walls.has(gp) and str(walls[gp]) != "PORTCULLIS_GATE":
			var we: float = float(int(elev.get(gp, 1))) + 1.5
			if we >= lerpf(ea, eb, t) + 1.0:
				return false
	return true

static func _line_tiles(a: Vector2i, b: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var steps: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
	if steps == 0:
		return [a]
	for i in range(steps + 1):
		var t: float = float(i) / float(steps)
		out.append(Vector2i(int(round(lerpf(float(a.x), float(b.x), t))), int(round(lerpf(float(a.y), float(b.y), t)))))
	return out

static func _build_guard_components(mw: int, mh: int, walls: Dictionary, chasms: Dictionary, bridges: Dictionary, elev: Dictionary, ramps: Dictionary, platform_tiles: Dictionary, is_boss: bool) -> PackedInt32Array:
	var n: int = mw * mh
	var comp := PackedInt32Array()
	comp.resize(n)
	comp.fill(0)
	if n <= 0:
		return comp
	var stand := PackedByteArray()
	stand.resize(n)
	stand.fill(0)
	var el_arr := PackedByteArray()
	el_arr.resize(n)
	el_arr.fill(1)
	var ramp_or_plat := PackedByteArray()
	ramp_or_plat.resize(n)
	ramp_or_plat.fill(0)
	for ek in elev.keys():
		var ep: Vector2i = ek as Vector2i
		if ep.x >= 0 and ep.y >= 0 and ep.x < mw and ep.y < mh:
			el_arr[ep.y * mw + ep.x] = clampi(int(elev[ek]), 0, 255)
	for rk in ramps.keys():
		var rp: Vector2i = rk as Vector2i
		if rp.x >= 0 and rp.y >= 0 and rp.x < mw and rp.y < mh:
			ramp_or_plat[rp.y * mw + rp.x] = 1
	for pk in platform_tiles.keys():
		var pp0: Vector2i = pk as Vector2i
		if pp0.x >= 0 and pp0.y >= 0 and pp0.x < mw and pp0.y < mh:
			ramp_or_plat[pp0.y * mw + pp0.x] = 1
	var blocked := PackedByteArray()
	blocked.resize(n)
	blocked.fill(0)
	for wk in walls.keys():
		var wp: Vector2i = wk as Vector2i
		if wp.x >= 0 and wp.y >= 0 and wp.x < mw and wp.y < mh:
			blocked[wp.y * mw + wp.x] = 1
	for ck in chasms.keys():
		var cp: Vector2i = ck as Vector2i
		if cp.x >= 0 and cp.y >= 0 and cp.x < mw and cp.y < mh and not bridges.has(cp) and ramp_or_plat[cp.y * mw + cp.x] == 0:
			blocked[cp.y * mw + cp.x] = 1
	var lim_x: int = mw - (2 if is_boss else 1)
	var lim_y: int = mh - (2 if is_boss else 1)
	for y in range(1, lim_y):
		var row: int = y * mw
		for x in range(1, lim_x):
			var idx: int = row + x
			if blocked[idx] == 1:
				continue
			if is_boss and (blocked[idx + 1] == 1 or blocked[idx + mw] == 1 or blocked[idx + mw + 1] == 1):
				continue
			stand[idx] = 1
	var cur_id: int = 0
	var q := PackedInt32Array()
	for sy in range(1, lim_y):
		var srow: int = sy * mw
		for sx in range(1, lim_x):
			var si: int = srow + sx
			if stand[si] == 0 or comp[si] != 0:
				continue
			cur_id += 1
			comp[si] = cur_id
			q.resize(0)
			q.append(si)
			var head: int = 0
			while head < q.size():
				var ci: int = q[head]
				head += 1
				var ce: int = el_arr[ci]
				var crp: int = ramp_or_plat[ci]
				var cx: int = ci % mw
				var cy: int = int(ci / mw)
				if cx + 1 < lim_x:
					var ni: int = ci + 1
					if stand[ni] == 1 and comp[ni] == 0 and (absi(el_arr[ni] - ce) <= 1 or crp == 1 or ramp_or_plat[ni] == 1):
						comp[ni] = cur_id
						q.append(ni)
				if cx - 1 >= 1:
					var ni2: int = ci - 1
					if stand[ni2] == 1 and comp[ni2] == 0 and (absi(el_arr[ni2] - ce) <= 1 or crp == 1 or ramp_or_plat[ni2] == 1):
						comp[ni2] = cur_id
						q.append(ni2)
				if cy + 1 < lim_y:
					var ni3: int = ci + mw
					if stand[ni3] == 1 and comp[ni3] == 0 and (absi(el_arr[ni3] - ce) <= 1 or crp == 1 or ramp_or_plat[ni3] == 1):
						comp[ni3] = cur_id
						q.append(ni3)
				if cy - 1 >= 1:
					var ni4: int = ci - mw
					if stand[ni4] == 1 and comp[ni4] == 0 and (absi(el_arr[ni4] - ce) <= 1 or crp == 1 or ramp_or_plat[ni4] == 1):
						comp[ni4] = cur_id
						q.append(ni4)
	return comp

static func _can_guard_walk_leg(doc: Dictionary, a: Vector2i, b: Vector2i, is_boss: bool, platform_tiles: Dictionary) -> bool:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	var bridges: Dictionary = doc.get("wooden_bridges", {})
	var elev: Dictionary = doc.get("elevation", {})
	var ramps: Dictionary = doc.get("ramps", {})
	if not _guard_can_stand(a, is_boss, mw, mh, walls, chasms, bridges, platform_tiles):
		return false
	if not _guard_can_stand(b, is_boss, mw, mh, walls, chasms, bridges, platform_tiles):
		return false
	var vis: Dictionary = {a: true}
	var q: Array[Vector2i] = [a]
	var head: int = 0
	var max_visit: int = 600
	while head < q.size() and head < max_visit:
		var cur: Vector2i = q[head]
		head += 1
		if cur == b:
			return true
		var ce: int = int(elev.get(cur, 1))
		for d in DIRS_4:
			var nxt: Vector2i = cur + d
			if vis.has(nxt):
				continue
			if not _guard_can_stand(nxt, is_boss, mw, mh, walls, chasms, bridges, platform_tiles):
				continue
			var ne: int = int(elev.get(nxt, 1))
			if absi(ne - ce) > 1 and not ramps.has(cur) and not ramps.has(nxt) and not platform_tiles.has(cur) and not platform_tiles.has(nxt):
				continue
			vis[nxt] = true
			q.append(nxt)
	return false

static func _guard_can_stand(p: Vector2i, is_boss: bool, mw: int, mh: int, walls: Dictionary, chasms: Dictionary, bridges: Dictionary, platform_tiles: Dictionary) -> bool:
	var sz: int = 2 if is_boss else 1
	for dy in range(sz):
		for dx in range(sz):
			var q := Vector2i(p.x + dx, p.y + dy)
			if q.x < 1 or q.y < 1 or q.x >= mw - 1 or q.y >= mh - 1:
				return false
			if walls.has(q):
				return false
			if chasms.has(q) and not bridges.has(q) and not platform_tiles.has(q):
				return false
	return true

static func _predict_runoff(doc: Dictionary, origin: Vector2i, flow_dir: Vector2i, max_tiles: int) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	var elev: Dictionary = doc.get("elevation", {})
	var pp: Vector2i = doc.get("player_pos", Vector2i(-99, -99))
	var start: Vector2i = origin + flow_dir
	if not _in_bounds(start, mw, mh) or walls.has(start):
		return {"count": 0, "hits_spawn": false}
	var vis: Dictionary = {start: true}
	var q: Array[Vector2i] = [start]
	var head: int = 0
	var hits_spawn: bool = (start == pp)
	while head < q.size() and vis.size() < max_tiles:
		var cur: Vector2i = q[head]
		head += 1
		if chasms.has(cur):
			continue
		var ce: int = int(elev.get(cur, 1))
		for d in DIRS_4:
			var nxt: Vector2i = cur + d
			if vis.has(nxt) or not _in_bounds(nxt, mw, mh) or walls.has(nxt):
				continue
			var ne: int = int(elev.get(nxt, 1)) if not chasms.has(nxt) else ce - 1
			if ne <= ce:
				vis[nxt] = true
				if nxt == pp:
					hits_spawn = true
				q.append(nxt)
	return {"count": vis.size(), "hits_spawn": hits_spawn}

static func _near_vec_arr(arr: Array, p: Vector2i, r: float) -> bool:
	for v in arr:
		if Vector2((v as Vector2i) - p).length() <= r:
			return true
	return false

static func _near_dict_key(d: Dictionary, p: Vector2i, r: float) -> bool:
	for k in d.keys():
		if Vector2((k as Vector2i) - p).length() <= r:
			return true
	return false

static func _near_surface_kind(surfaces: Dictionary, kind: String, p: Vector2i, r: float) -> bool:
	for k in surfaces.keys():
		if str(surfaces[k]) == kind and Vector2((k as Vector2i) - p).length() <= r:
			return true
	return false

static func _near_cracked(walls: Dictionary, p: Vector2i, r: float) -> bool:
	for k in walls.keys():
		if str(walls[k]) == "CRACKED_WALL" and Vector2((k as Vector2i) - p).length() <= r:
			return true
	return false

static func _near_clere(clere: Array, p: Vector2i, r: float) -> bool:
	for c in clere:
		if Vector2(((c as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i) - p).length() <= r:
			return true
	return false

static func _near_chandeliers(chans: Array, p: Vector2i, r: float) -> bool:
	for c in chans:
		if Vector2(((c as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i) - p).length() <= r:
			return true
	return false

static func _near_obs_kind(obs_by_kind: Dictionary, kinds: Array[String], p: Vector2i, r: float) -> bool:
	for k in kinds:
		for ob_r in obs_by_kind.get(k, []):
			if Vector2(((ob_r as Dictionary).get("pos", Vector2i(-99, -99)) as Vector2i) - p).length() <= r:
				return true
	return false

static func _near_scenic_kinds(scenic: Array, kinds: Array[String], p: Vector2i, r: float) -> bool:
	for sl_r in scenic:
		var sl: Dictionary = sl_r as Dictionary
		if str(sl.get("kind", "")) in kinds and Vector2((sl.get("pos", Vector2i(-99, -99)) as Vector2i) - p).length() <= r:
			return true
	return false

static func _has_scenic_kind(scenic: Array, kind: String) -> bool:
	for sl_r in scenic:
		if str((sl_r as Dictionary).get("kind", "")) == kind:
			return true
	return false

static func _near_flume(flumes: Array, p: Vector2i, r: float) -> bool:
	for fl_r in flumes:
		var fl: Dictionary = fl_r as Dictionary
		for et in fl.get("entry_tiles", []):
			if Vector2((et as Vector2i) - p).length() <= r:
				return true
		for wt in fl.get("waypoints", []):
			if Vector2((wt as Vector2i) - p).length() <= r:
				return true
		var lt: Vector2i = fl.get("landing_tile", Vector2i(-99, -99))
		if lt.x >= 0 and Vector2(lt - p).length() <= r:
			return true
	return false

static func _has_cardinal_prism_pair(prisms: Array, walls: Dictionary) -> bool:
	for i in range(prisms.size()):
		var a: Vector2i = prisms[i] as Vector2i
		for j in range(i + 1, prisms.size()):
			var b: Vector2i = prisms[j] as Vector2i
			if (a.x == b.x or a.y == b.y) and a != b and _wall_los_simple(walls, a, b):
				return true
	return false

static func _room_rect(rm: Dictionary) -> Rect2i:
	var rv: Variant = rm.get("rect", Rect2i(0, 0, 0, 0))
	if rv is Rect2i:
		return rv as Rect2i
	if rv is Array and (rv as Array).size() >= 4:
		var a: Array = rv as Array
		return Rect2i(int(a[0]), int(a[1]), int(a[2]), int(a[3]))
	return Rect2i(0, 0, 0, 0)

static func _is_flume_continuous(fl: Dictionary, wall_hazards: Dictionary) -> bool:
	if bool(fl.get("continuous_flow", false)):
		return true
	var sh: Variant = fl.get("source_hazard", Vector2i(-1, -1))
	if sh is Vector2i and wall_hazards.has(sh):
		return bool((wall_hazards[sh] as Dictionary).get("continuous_flow", false))
	return false

static func _get_open_d1_winch_gates(obstacles: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for ob_r in obstacles:
		var ob: Dictionary = ob_r as Dictionary
		if str(ob.get("kind", "")) == "WINCH_GATE" and _passes_diff(ob, 1) and bool(ob.get("start_open", false)):
			out.append(ob.get("pos", Vector2i(-99, -99)) as Vector2i)
	return out

static func _waterfall_has_backing(lp: Vector2i, mw: int, mh: int, walls: Dictionary, chasms: Dictionary, elev: Dictionary) -> bool:
	if not chasms.has(lp):
		return true
	for d in DIRS_4:
		var nb: Vector2i = lp + d
		if _in_bounds(nb, mw, mh) and walls.has(nb):
			return true
	var north: Vector2i = lp + Vector2i(0, -1)
	if _in_bounds(north, mw, mh) and not chasms.has(north) and int(elev.get(north, 0)) >= 1:
		return true
	return false

static func _wall_los_simple_flat(is_wall: PackedByteArray, mw: int, a: Vector2i, b: Vector2i) -> bool:
	var steps: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
	if steps <= 1:
		return true
	var fx: float = float(a.x) + 0.5
	var fy: float = float(a.y) + 0.5
	var dx: float = float(b.x - a.x) / float(steps)
	var dy: float = float(b.y - a.y) / float(steps)
	for i in range(1, steps):
		var gx: int = int(floor(fx + dx * float(i)))
		var gy: int = int(floor(fy + dy * float(i)))
		if (gx == a.x and gy == a.y) or (gx == b.x and gy == b.y):
			continue
		if is_wall[gy * mw + gx] == 1:
			return false
	return true

static func _wall_los_39_flat(is_wall: PackedByteArray, el_arr: PackedByteArray, mw: int, a: Vector2i, b: Vector2i) -> bool:
	var steps: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
	if steps <= 1:
		return true
	var fx: float = float(a.x) + 0.5
	var fy: float = float(a.y) + 0.5
	var inv_s: float = 1.0 / float(steps)
	var dx: float = float(b.x - a.x) * inv_s
	var dy: float = float(b.y - a.y) * inv_s
	var ea: float = float(el_arr[a.y * mw + a.x])
	var de: float = float(el_arr[b.y * mw + b.x]) - ea
	for i in range(1, steps):
		var fi: float = float(i)
		var gx: int = int(floor(fx + dx * fi))
		var gy: int = int(floor(fy + dy * fi))
		if (gx == a.x and gy == a.y) or (gx == b.x and gy == b.y):
			continue
		var gi: int = gy * mw + gx
		if is_wall[gi] == 1:
			if float(el_arr[gi]) + 0.5 >= ea + de * (fi * inv_s):
				return false
	return true

static func _build_guard_components_grid(grid: Dictionary, is_boss: bool) -> PackedInt32Array:
	var mw: int = int(grid["mw"])
	var mh: int = int(grid["mh"])
	var is_wall: PackedByteArray = grid["is_wall"]
	var is_chasm: PackedByteArray = grid["is_chasm"]
	var is_ramp: PackedByteArray = grid["is_ramp"]
	var is_plat: PackedByteArray = grid["is_plat"]
	var el_arr: PackedByteArray = grid["el_arr"]
	var n: int = mw * mh
	var comp := PackedInt32Array()
	comp.resize(n)
	comp.fill(0)
	if n <= 0:
		return comp
	var stand := PackedByteArray()
	stand.resize(n)
	stand.fill(0)
	var lim_x: int = mw - (2 if is_boss else 1)
	var lim_y: int = mh - (2 if is_boss else 1)
	for y in range(1, lim_y):
		var row: int = y * mw
		for x in range(1, lim_x):
			var idx: int = row + x
			if is_wall[idx] != 0 or (is_chasm[idx] == 1 and is_plat[idx] == 0):
				continue
			if is_boss:
				var i1: int = idx + 1; var i2: int = idx + mw; var i3: int = idx + mw + 1
				if is_wall[i1] != 0 or (is_chasm[i1] == 1 and is_plat[i1] == 0) \
					or is_wall[i2] != 0 or (is_chasm[i2] == 1 and is_plat[i2] == 0) \
					or is_wall[i3] != 0 or (is_chasm[i3] == 1 and is_plat[i3] == 0):
					continue
			stand[idx] = 1
	var cur_id: int = 0
	var q: Array[int] = []
	for sy in range(1, lim_y):
		var srow: int = sy * mw
		for sx in range(1, lim_x):
			var si: int = srow + sx
			if stand[si] == 0 or comp[si] != 0:
				continue
			cur_id += 1
			comp[si] = cur_id
			q.clear()
			q.append(si)
			var head: int = 0
			while head < q.size():
				var ci: int = q[head]
				head += 1
				var ce: int = el_arr[ci]
				var crp: int = is_ramp[ci] | is_plat[ci]
				var cx: int = ci % mw
				var cy: int = int(ci / mw)
				if cx + 1 < lim_x:
					var ni: int = ci + 1
					if stand[ni] == 1 and comp[ni] == 0 and (absi(el_arr[ni] - ce) <= 1 or crp == 1 or is_ramp[ni] == 1 or is_plat[ni] == 1):
						comp[ni] = cur_id; q.append(ni)
				if cx - 1 >= 1:
					var ni2: int = ci - 1
					if stand[ni2] == 1 and comp[ni2] == 0 and (absi(el_arr[ni2] - ce) <= 1 or crp == 1 or is_ramp[ni2] == 1 or is_plat[ni2] == 1):
						comp[ni2] = cur_id; q.append(ni2)
				if cy + 1 < lim_y:
					var ni3: int = ci + mw
					if stand[ni3] == 1 and comp[ni3] == 0 and (absi(el_arr[ni3] - ce) <= 1 or crp == 1 or is_ramp[ni3] == 1 or is_plat[ni3] == 1):
						comp[ni3] = cur_id; q.append(ni3)
				if cy - 1 >= 1:
					var ni4: int = ci - mw
					if stand[ni4] == 1 and comp[ni4] == 0 and (absi(el_arr[ni4] - ce) <= 1 or crp == 1 or is_ramp[ni4] == 1 or is_plat[ni4] == 1):
						comp[ni4] = cur_id; q.append(ni4)
	return comp

static func _compute_objective_tour(doc: Dictionary, grid: Dictionary) -> int:
	# Approximate shortest tour: Spawn -> (Seals + Overseer, any order) -> Exit via Dial's weighted BFS.
	var mw: int = int(grid["mw"])
	var mh: int = int(grid["mh"])
	var n: int = mw * mh
	if n <= 0:
		return 0
	var is_wall: PackedByteArray = grid["is_wall"]
	var is_chasm: PackedByteArray = grid["is_chasm"]
	var is_ramp: PackedByteArray = grid["is_ramp"]
	var is_plat: PackedByteArray = grid["is_plat"]
	var el_arr: PackedByteArray = grid["el_arr"]
	var pp: Vector2i = doc.get("player_pos", Vector2i(-1, -1))
	var sp: Vector2i = doc.get("stairs_pos", Vector2i(-1, -1))
	if not _in_bounds(pp, mw, mh) or not _in_bounds(sp, mw, mh):
		return 0

	var mid_nodes: Array[Vector2i] = []
	for ob_r in doc.get("obstacles", []):
		var ob: Dictionary = ob_r as Dictionary
		if _passes_diff(ob, 1) and str(ob.get("kind", "")) == "SEAL_LOCK":
			var op: Vector2i = ob.get("pos", Vector2i(-1, -1))
			if _in_bounds(op, mw, mh):
				mid_nodes.append(op)
	for m_r in doc.get("monsters", []):
		var mo: Dictionary = m_r as Dictionary
		if _passes_diff(mo, 1) and bool(mo.get("is_overseer", false)):
			var mp: Vector2i = mo.get("pos", Vector2i(-1, -1))
			if _in_bounds(mp, mw, mh):
				mid_nodes.append(mp)
	if mid_nodes.size() > 4:
		mid_nodes.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			return absi(a.x - pp.x) + absi(a.y - pp.y) < absi(b.x - pp.x) + absi(b.y - pp.y)
		)
		mid_nodes = mid_nodes.slice(0, 4)

	# One-way traversal edges (flumes cost 5 tiles, pulleys cost 3 tiles)
	var warps: Dictionary = {} # int -> Array[Vector2i(dst_idx, cost)]
	for fl_r in doc.get("waterfall_flumes", []):
		var fl: Dictionary = fl_r as Dictionary
		var lt: Vector2i = fl.get("landing_tile", Vector2i(-1, -1))
		if not _in_bounds(lt, mw, mh):
			continue
		var li: int = lt.y * mw + lt.x
		for et_v in (fl.get("entry_tiles", []) as Array) + (fl.get("side_entry_tiles", []) as Array):
			var et: Vector2i = et_v as Vector2i
			if _in_bounds(et, mw, mh):
				var ei: int = et.y * mw + et.x
				if not warps.has(ei):
					warps[ei] = []
				(warps[ei] as Array).append(Vector2i(li, 5))
	for ob_r in doc.get("obstacles", []):
		var ob: Dictionary = ob_r as Dictionary
		if str(ob.get("kind", "")) == "SABOTEUR_PULLEY":
			var op: Vector2i = ob.get("pos", Vector2i(-1, -1))
			var lp: Vector2i = ob.get("linked_switch_pos", Vector2i(-1, -1))
			if _in_bounds(op, mw, mh) and _in_bounds(lp, mw, mh):
				var oi: int = op.y * mw + op.x
				if not warps.has(oi):
					warps[oi] = []
				(warps[oi] as Array).append(Vector2i(lp.y * mw + lp.x, 3))
	var has_warps: bool = not warps.is_empty()

	var nodes: Array[Vector2i] = [pp]
	nodes.append_array(mid_nodes)
	nodes.append(sp)
	var k: int = nodes.size()
	var node_idx: PackedInt32Array = PackedInt32Array()
	node_idx.resize(k)
	for i in range(k):
		node_idx[i] = nodes[i].y * mw + nodes[i].x
	var dist_mat: Array = []
	for _i in range(k):
		var row: Array[int] = []
		row.resize(k)
		row.fill(999999)
		dist_mat.append(row)

	var is_target := PackedByteArray()
	is_target.resize(n)
	is_target.fill(0)
	for i in range(k):
		is_target[node_idx[i]] = 1

	var passable := PackedByteArray()
	passable.resize(n)
	var gap := PackedByteArray()
	gap.resize(n)
	var rp_arr := PackedByteArray()
	rp_arr.resize(n)
	for i in range(n):
		rp_arr[i] = is_ramp[i] | is_plat[i]
		if is_wall[i] == 1:
			passable[i] = 0
			gap[i] = 0
		elif is_chasm[i] == 1 and is_plat[i] == 0:
			passable[i] = 0
			gap[i] = 1
		else:
			passable[i] = 1
			gap[i] = 0

	var dist := PackedInt32Array()
	dist.resize(n)
	var buckets: Array = [[], [], [], [], [], []]
	var max_d: int = n
	var mw_m1: int = mw - 1
	var mw_m2: int = mw - 2
	var mh_m1: int = mh - 1
	var mh_m2: int = mh - 2
	var unique_targets: int = 0
	for i in range(k):
		if is_target[node_idx[i]] == 1:
			unique_targets += 1
			is_target[node_idx[i]] = 2
	for i in range(k):
		is_target[node_idx[i]] = 1

	for src_k in range(k - 1):
		var si: int = node_idx[src_k]
		dist.fill(999999)
		for b in range(6):
			(buckets[b] as Array).clear()
		dist[si] = 0
		(buckets[0] as Array).append(si)
		var remaining: int = 1
		var settled_targets: int = 0
		var cur_d: int = 0
		while remaining > 0 and cur_d <= max_d:
			var bi: int = cur_d % 6
			var bk: Array = buckets[bi]
			var bsz: int = bk.size()
			if bsz == 0:
				cur_d += 1
				continue
			buckets[bi] = []
			var nd: int = cur_d + 1
			var ndj: int = cur_d + 2
			var b_nd: Array = buckets[nd % 6]
			var b_ndj: Array = buckets[ndj % 6]
			for q_i in range(bsz):
				var ci: int = int(bk[q_i])
				remaining -= 1
				if dist[ci] != cur_d:
					continue
				if is_target[ci] == 1:
					settled_targets += 1
					if settled_targets >= unique_targets:
						remaining = 0
						break
				var ce_p1: int = el_arr[ci] + 1
				var crp: int = rp_arr[ci]
				var cx: int = ci % mw
				var cy: int = int(ci / mw)
				if cx < mw_m1:
					var ni: int = ci + 1
					if passable[ni] == 1:
						if nd < dist[ni] and (el_arr[ni] <= ce_p1 or crp == 1 or rp_arr[ni] == 1):
							dist[ni] = nd; b_nd.append(ni); remaining += 1
					elif gap[ni] == 1 and cx < mw_m2:
						var ji: int = ci + 2
						if passable[ji] == 1 and ndj < dist[ji] and el_arr[ji] <= ce_p1:
							dist[ji] = ndj; b_ndj.append(ji); remaining += 1
				if cx > 0:
					var ni2: int = ci - 1
					if passable[ni2] == 1:
						if nd < dist[ni2] and (el_arr[ni2] <= ce_p1 or crp == 1 or rp_arr[ni2] == 1):
							dist[ni2] = nd; b_nd.append(ni2); remaining += 1
					elif gap[ni2] == 1 and cx > 1:
						var ji2: int = ci - 2
						if passable[ji2] == 1 and ndj < dist[ji2] and el_arr[ji2] <= ce_p1:
							dist[ji2] = ndj; b_ndj.append(ji2); remaining += 1
				if cy < mh_m1:
					var ni3: int = ci + mw
					if passable[ni3] == 1:
						if nd < dist[ni3] and (el_arr[ni3] <= ce_p1 or crp == 1 or rp_arr[ni3] == 1):
							dist[ni3] = nd; b_nd.append(ni3); remaining += 1
					elif gap[ni3] == 1 and cy < mh_m2:
						var ji3: int = ci + mw * 2
						if passable[ji3] == 1 and ndj < dist[ji3] and el_arr[ji3] <= ce_p1:
							dist[ji3] = ndj; b_ndj.append(ji3); remaining += 1
				if cy > 0:
					var ni4: int = ci - mw
					if passable[ni4] == 1:
						if nd < dist[ni4] and (el_arr[ni4] <= ce_p1 or crp == 1 or rp_arr[ni4] == 1):
							dist[ni4] = nd; b_nd.append(ni4); remaining += 1
					elif gap[ni4] == 1 and cy > 1:
						var ji4: int = ci - mw * 2
						if passable[ji4] == 1 and ndj < dist[ji4] and el_arr[ji4] <= ce_p1:
							dist[ji4] = ndj; b_ndj.append(ji4); remaining += 1
				if has_warps and warps.has(ci):
					for we_v in warps[ci]:
						var we: Vector2i = we_v as Vector2i
						var ndw: int = cur_d + we.y
						if ndw < dist[we.x]:
							dist[we.x] = ndw
							(buckets[ndw % 6] as Array).append(we.x)
							remaining += 1
		var spt: Vector2i = nodes[src_k]
		var drow: Array[int] = dist_mat[src_k]
		for dst_k in range(k):
			var dpt: Vector2i = nodes[dst_k]
			var dv: int = dist[node_idx[dst_k]]
			if dv >= 999999:
				dv = absi(dpt.x - spt.x) + absi(dpt.y - spt.y) + absi(int(el_arr[node_idx[dst_k]]) - int(el_arr[si])) * 4
			drow[dst_k] = dv

	var m_cnt: int = mid_nodes.size()
	if m_cnt == 0:
		return int((dist_mat[0] as Array[int])[k - 1])
	var perm: Array[int] = []
	for i in range(m_cnt):
		perm.append(i + 1)
	var perms: Array = []
	_gen_perms(perm, 0, perms)
	var best: int = 999999
	for pr_arr in perms:
		var order: Array[int] = pr_arr as Array[int]
		var acc: int = 0
		var prev: int = 0
		for nxt in order:
			acc += int((dist_mat[prev] as Array[int])[nxt])
			prev = nxt
		acc += int((dist_mat[prev] as Array[int])[k - 1])
		if acc < best:
			best = acc
	return best

static func _gen_perms(arr: Array[int], idx: int, out: Array) -> void:
	if idx >= arr.size():
		out.append(arr.duplicate())
		return
	for i in range(idx, arr.size()):
		var tmp: int = arr[idx]
		arr[idx] = arr[i]
		arr[i] = tmp
		_gen_perms(arr, idx + 1, out)
		arr[i] = arr[idx]
		arr[idx] = tmp
