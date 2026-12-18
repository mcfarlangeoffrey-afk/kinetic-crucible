extends RefCounted
class_name MapMakerGenerator

## Kinetic Crucible — Best-of-N 4-Stage Facility Flow Drafter & PNG Sketch Importer
## Synthesizes lore-coherent, Rubric v5.0 high-scoring curated map drafts across
## all 6 strata (Ch. I-VI) and converts indexed RGB pixel sketches into MapSchema docs.

const Schema = preload("res://scripts/MapSchema.gd")
const AUTO_TOOLS_PATH := "res://scripts/MapMakerAutoTools.gd"
const STAMPS_PATH := "res://scripts/MapMakerStamps.gd"

## 16 canonical maximally-separated RGB colors (exact hex matched in tools/import_map_sketch.py).
const SKETCH_PALETTE: Array[Dictionary] = [
	{"id": "WALL",     "label": "Solid Stone Wall",       "hex": "#223047", "color": Color("#223047")},
	{"id": "CRACKED",  "label": "Cracked Breach Wall",    "hex": "#d97706", "color": Color("#d97706")},
	{"id": "CHASM",    "label": "Abyssal Chasm",          "hex": "#000000", "color": Color("#000000")},
	{"id": "Z0",       "label": "Sunken Basin (z=0)",     "hex": "#5c5346", "color": Color("#5c5346")},
	{"id": "Z1",       "label": "Main Floor (z=1)",       "hex": "#8c8273", "color": Color("#8c8273")},
	{"id": "Z2",       "label": "Raised Tier (z=2)",      "hex": "#b8afa0", "color": Color("#b8afa0")},
	{"id": "Z3",       "label": "High Terrace (z=3)",     "hex": "#dcd5c9", "color": Color("#dcd5c9")},
	{"id": "Z4",       "label": "Summit Parapet (z=4)",   "hex": "#ffffff", "color": Color("#ffffff")},
	{"id": "BRIDGE",   "label": "Wooden Bridge",          "hex": "#8b4513", "color": Color("#8b4513")},
	{"id": "WATER",    "label": "Water Pool (WET)",       "hex": "#0ea5e9", "color": Color("#0ea5e9")},
	{"id": "OIL",      "label": "Pitch Oil Pool (OIL)",   "hex": "#7e22ce", "color": Color("#7e22ce")},
	{"id": "ACID",     "label": "Vitriol Acid (ACID)",    "hex": "#84cc16", "color": Color("#84cc16")},
	{"id": "SPAWN",    "label": "Player Spawn",           "hex": "#00e676", "color": Color("#00e676")},
	{"id": "EXIT",     "label": "Exit Stairs",            "hex": "#ffe600", "color": Color("#ffe600")},
	{"id": "GUARD",    "label": "Guard / Overseer",       "hex": "#ff1744", "color": Color("#ff1744")},
	{"id": "LANDMARK", "label": "Scenic Landmark",        "hex": "#ff2ec4", "color": Color("#ff2ec4")},
]

const CHAPTER_DEPTHS: Array[int] = [1, 4, 7, 10, 13, 16]

const CHAPTER_ABYSS_GLOW: Dictionary = {
	1: "#0e7490",
	2: "#c2410c",
	3: "#0284c7",
	4: "#6d28d9",
	5: "#b84414",
	6: "#dc2626",
}

const CHAPTER_CONDITIONS: Dictionary = {
	1: {"1": "CLEAR", "2": "PRESSURIZED", "3": "OIL_SEEP"},
	2: {"1": "CLEAR", "2": "OIL_SEEP", "3": "VOLATILE_AIR"},
	3: {"1": "CLEAR", "2": "PRESSURIZED", "3": "RIME_DRAFT"},
	4: {"1": "CLEAR", "2": "RIME_DRAFT", "3": "PRESSURIZED"},
	5: {"1": "CLEAR", "2": "OIL_SEEP", "3": "VOLATILE_AIR"},
	6: {"1": "CLEAR", "2": "OIL_SEEP", "3": "VOLATILE_AIR"},
}

const CHAPTER_TITLES: Dictionary = {
	1: ["Undercroft Sluice Gatehouse", "Aqueduct Intake Kill-Box", "Sunken Cargo Lockhouse"],
	2: ["Ember Pitch-Oil Manifold", "Deacon's Refining Vault", "Tar-Boiler Crypt Gallery"],
	3: ["Vitriol Quench Cisterns", "Garrick's Hydro-Sluice Bay", "Flooded Etching Reservoir"],
	4: ["Prism-Ward Relay Catacombs", "Orlov's Astral Mirror Nave", "Leyline Capacitor Vault"],
	5: ["Obsidian Drop-Stamp Mill", "Hagan's Plate-Shearing Bay", "Volcanic Kiln Pouring Hall"],
	6: ["Crucible Convergence Sanctum", "Severin's Tempering Altar", "Throne-Kiln Grand Conduit"],
}

const CHAPTER_OVERSEER_NAMES: Dictionary = {
	1: "Gatehouse Bailiff",
	2: "Vigil-Master Korr",
	3: "Sluice-Captain Voss",
	4: "Cantor-Warden Lyra",
	5: "Forge-Foreman Drax",
	6: "Marshal's Proctor",
}

const CHAPTER_WING_NAMES: Dictionary = {
	1: ["Intake Overlook", "North Aqueduct Sluice", "Central Cargo Kill-Box", "South Cistern Drain", "East Bailiff Lockhouse"],
	2: ["Fuel-Intake Terrace", "North Pitch-Boiling Vault", "Central Vapor-Purge Nave", "South Tar-Sump Gallery", "East Firebreak Lockhouse"],
	3: ["Cistern Intake Dais", "North Vitriol Etching Vat", "Central Hydro-Sluice Nave", "South Cooling Reservoir", "East Floodgate Lockhouse"],
	4: ["Leyline Viewing Gallery", "North Prism-Relay Wing", "Central Astral Capacitor Nave", "South Mirror-Pool Vault", "East Warded Lockhouse"],
	5: ["Ore-Charging Overlook", "North Plate-Shearing Bench", "Central Drop-Stamping Nave", "South Slag-Quench Sump", "East Dispatch Lockhouse"],
	6: ["Sanctum Approach Parapet", "North Prism-Quench Wing", "Central Crown-Kiln Nave", "South Pitch-Slag Sump", "East Throne Lockhouse"],
}

const COOL_CLERE := Color(0.68, 0.86, 1.0, 0.26)
const SLATE_CLERE := Color(0.58, 0.74, 0.94, 0.24)
const WARM_CLERE := Color(1.0, 0.78, 0.44, 0.28)
const EMBER_CLERE := Color(1.0, 0.52, 0.26, 0.27)

# ------------------------------------------------------------------------------
# Public API
# ------------------------------------------------------------------------------

static func _load_optional_script(res_path: String) -> Script:
	if not ResourceLoader.exists(res_path):
		return null
	var loaded: Resource = load(res_path)
	if loaded is Script:
		return loaded as Script
	return null

static func generate_draft(
	chapter: int,
	w: int = 44,
	h: int = 28,
	seed_val: int = 1001,
	candidates: int = 12,
	auto_dress: bool = true,
	title_override: String = ""
) -> Dictionary:
	var t0: int = Time.get_ticks_msec()
	var chap: int = clampi(chapter, 1, 6)
	var depth: int = CHAPTER_DEPTHS[chap - 1]
	var mw: int = clampi(w, Schema.MIN_MAP_W, Schema.MAX_MAP_W)
	var mh: int = clampi(h, Schema.MIN_MAP_H, Schema.MAX_MAP_H)
	var n_cand: int = clampi(candidates, 1, 24)
	if mw >= 54 and mh >= 34 and candidates > 8:
		n_cand = mini(n_cand, 8)

	var auto_tools: Script = _load_optional_script(AUTO_TOOLS_PATH)
	var _stamps: Script = _load_optional_script(STAMPS_PATH) # Optional reference if available

	var best_doc: Dictionary = {}
	var best_score: Dictionary = {}
	var best_rank: int = -999999
	var best_seed: int = seed_val
	var tried: int = 0

	for i in range(n_cand):
		var c_seed: int = seed_val + i * 7919 + chap * 101
		var rng := RandomNumberGenerator.new()
		rng.seed = c_seed
		tried += 1

		var v_idx: int = i + posmod(seed_val, 6)
		var cand: Dictionary = _build_candidate(chap, depth, mw, mh, v_idx, rng, title_override)
		var sc: Dictionary = Schema.score_map(cand)

		# Apply deterministic MapMakerAutoTools repairs only if fixable penalties remain
		if auto_tools != null and auto_tools.has_method("can_autofix") and auto_tools.has_method("apply_autofix"):
			var pens: Array = sc.get("penalties", [])
			if not pens.is_empty():
				for _pass_i in range(3):
					var fixed_any: bool = false
					for pen in pens:
						var pid: String = str((pen as Dictionary).get("id", ""))
						if bool(auto_tools.call("can_autofix", pid)):
							var fx: Variant = auto_tools.call("apply_autofix", cand, pen)
							if fx is Dictionary and bool((fx as Dictionary).get("ok", false)):
								fixed_any = true
								break
					if not fixed_any:
						break
					sc = Schema.score_map(cand)
					pens = sc.get("penalties", [])
					if pens.is_empty():
						break

		# If difficulty escalation pillar < max and auto_tools exposes auto_escalate_difficulties, nudge it
		var p7_score: int = _get_pillar_score(sc, "difficulty")
		var p7_max: int = _get_pillar_max(sc, "difficulty")
		if p7_score < p7_max and auto_tools != null and auto_tools.has_method("auto_escalate_difficulties"):
			var esc_copy: Dictionary = cand.duplicate(true)
			auto_tools.call("auto_escalate_difficulties", esc_copy, rng)
			var esc_sc: Dictionary = Schema.score_map(esc_copy)
			if _rank_score(esc_sc) > _rank_score(sc):
				cand = esc_copy
				sc = esc_sc

		var rk: int = _rank_score(sc)
		if rk > best_rank or best_doc.is_empty():
			best_rank = rk
			best_doc = cand
			best_score = sc
			best_seed = c_seed

		# Early exit on a flawless 100/100 zero-penalty candidate after sampling at least 3
		if i >= 2 and int(best_score.get("total", 0)) >= 100 and (best_score.get("penalties", []) as Array).is_empty():
			break

	# Optional MapMakerAutoTools polish pass on the winner (never allow score regression)
	if auto_dress and not best_doc.is_empty() and auto_tools != null and auto_tools.has_method("auto_dress_and_light"):
		var rng_d := RandomNumberGenerator.new()
		rng_d.seed = best_seed + 31337
		var dressed: Dictionary = best_doc.duplicate(true)
		auto_tools.call("auto_dress_and_light", dressed, rng_d, false)
		var d_sc: Dictionary = Schema.score_map(dressed)
		if _rank_score(d_sc) >= _rank_score(best_score):
			best_doc = dressed
			best_score = d_sc

	var elapsed_ms: int = Time.get_ticks_msec() - t0
	var ok_flag: bool = (not best_doc.is_empty()) and str(best_score.get("grade", "F")) != "F"
	return {
		"ok": ok_flag,
		"doc": best_doc,
		"score": best_score,
		"best_seed": best_seed,
		"tried": tried,
		"elapsed_ms": elapsed_ms,
	}

static func _rank_score(sc: Dictionary) -> int:
	var total: int = int(sc.get("total", 0))
	var base_t: int = int(sc.get("base_total", total))
	var pen_cnt: int = (sc.get("penalties", []) as Array).size()
	var grade: String = str(sc.get("grade", "F"))
	var metrics: Dictionary = sc.get("metrics", {})
	var err_all: int = int(metrics.get("errors_all_diffs", 0))
	var bonus: int = 0
	if grade != "F":
		bonus += 10000
	bonus -= pen_cnt * 150
	bonus -= err_all * 2000
	return bonus + total * 20 + base_t

static func _get_pillar_score(sc: Dictionary, pillar_id: String) -> int:
	for p in sc.get("pillars", []):
		if str((p as Dictionary).get("id", "")) == pillar_id:
			return int((p as Dictionary).get("score", 0))
	return 0

static func _get_pillar_max(sc: Dictionary, pillar_id: String) -> int:
	for p in sc.get("pillars", []):
		if str((p as Dictionary).get("id", "")) == pillar_id:
			return int((p as Dictionary).get("max", 10))
	return 5

# ------------------------------------------------------------------------------
# PNG Sketch Importer (Pure GDScript, Export-Safe)
# ------------------------------------------------------------------------------

static func import_png_sketch(path: String, biome_depth: int = 1, title: String = "Sketch Map") -> Dictionary:
	var clean_p: String = path.strip_edges()
	if clean_p == "":
		return {"ok": false, "doc": {}, "w": 0, "h": 0, "error": "Empty PNG path."}
	var abs_p: String = ProjectSettings.globalize_path(clean_p) if (clean_p.begins_with("res://") or clean_p.begins_with("user://")) else clean_p
	if not FileAccess.file_exists(abs_p):
		if FileAccess.file_exists(clean_p):
			abs_p = clean_p
		else:
			return {"ok": false, "doc": {}, "w": 0, "h": 0, "error": "PNG file not found: %s" % clean_p}

	var img: Image = Image.load_from_file(abs_p)
	if img == null or img.is_empty():
		return {"ok": false, "doc": {}, "w": 0, "h": 0, "error": "Failed to decode PNG image: %s" % clean_p}

	var max_iw: int = Schema.MAX_MAP_W - 4
	var max_ih: int = Schema.MAX_MAP_H - 4
	var iw: int = img.get_width()
	var ih: int = img.get_height()
	if iw > max_iw or ih > max_ih:
		var scale_f: float = minf(float(max_iw) / float(iw), float(max_ih) / float(ih))
		iw = maxi(1, int(round(float(iw) * scale_f)))
		ih = maxi(1, int(round(float(ih) * scale_f)))
		img.resize(iw, ih, Image.INTERPOLATE_NEAREST)

	var mw: int = clampi(iw + 4, Schema.MIN_MAP_W, Schema.MAX_MAP_W)
	var mh: int = clampi(ih + 4, Schema.MIN_MAP_H, Schema.MAX_MAP_H)
	var off_x: int = clampi(int((mw - iw) / 2), 2, mw - iw - 2)
	var off_y: int = clampi(int((mh - ih) / 2), 2, mh - ih - 2)

	var depth: int = clampi(biome_depth, 1, 18)
	var chap: int = Schema.get_chapter_for_depth(depth)
	var prof: Dictionary = Schema.get_chapter_industrial_profile(depth)
	var use_title: String = title.strip_edges()
	if use_title == "":
		use_title = clean_p.get_file().get_basename().replace("_", " ").capitalize()

	var doc: Dictionary = Schema.create_blank_map(mw, mh, use_title, depth)
	doc["notes"] = "Imported from PNG sketch: %s" % clean_p.get_file()
	doc["industrial_purpose"] = str(prof.get("what_is_processed", "Imported subterranean crucible facility floor."))
	doc["abyss_glow"] = str(CHAPTER_ABYSS_GLOW.get(chap, ""))
	doc["difficulty_conditions"] = (CHAPTER_CONDITIONS.get(chap, {"1": "CLEAR", "2": "OIL_SEEP", "3": "VOLATILE_AIR"}) as Dictionary).duplicate(true)
	doc["ramps"] = {}
	doc["props"] = []
	doc["monsters"] = []
	doc["obstacles"] = []
	doc["chandeliers"] = []
	doc["traps"] = []
	doc["scenic_landmarks"] = []
	doc["clerestory_spots"] = []
	doc["floor_scars"] = []
	doc["decor_props"] = []
	doc["room_meta"] = []
	doc["accident_challenges"] = []
	doc["waterfall_flumes"] = []

	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var bridges: Dictionary = doc["wooden_bridges"]
	var elev: Dictionary = doc["elevation"]
	var surfaces: Dictionary = doc["surfaces"]
	var liq: Dictionary = doc["liquid_volume"]

	# Pre-fill entire interior with default Z1 and keep outer 2-tile hull solid
	for y in range(mh):
		for x in range(mw):
			var p := Vector2i(x, y)
			elev[p] = 1
			if x < 2 or y < 2 or x >= mw - 2 or y >= mh - 2:
				walls[p] = "SOLID_STONE"
			else:
				walls.erase(p)

	var found_spawn := Vector2i(-1, -1)
	var found_exit := Vector2i(-1, -1)
	var guard_pts: Array[Vector2i] = []
	var landmark_pts: Array[Vector2i] = []

	for py in range(ih):
		for px in range(iw):
			var col: Color = img.get_pixel(px, py)
			var pid: String = _nearest_palette_id(col)
			var tp := Vector2i(off_x + px, off_y + py)
			if tp.x < 2 or tp.y < 2 or tp.x >= mw - 2 or tp.y >= mh - 2:
				continue
			match pid:
				"WALL":
					walls[tp] = "SOLID_STONE"
				"CRACKED":
					walls[tp] = "CRACKED_WALL"
				"CHASM":
					chasms[tp] = true
					elev[tp] = 0
				"Z0":
					elev[tp] = 0
				"Z1":
					elev[tp] = 1
				"Z2":
					elev[tp] = 2
				"Z3":
					elev[tp] = 3
				"Z4":
					elev[tp] = 4
				"BRIDGE":
					bridges[tp] = true
					elev[tp] = 1
				"WATER":
					elev[tp] = 0
					surfaces[tp] = "WET"
					liq[tp] = 2
				"OIL":
					elev[tp] = 1
					surfaces[tp] = "OIL"
					liq[tp] = 2
				"ACID":
					elev[tp] = 0
					surfaces[tp] = "ACID"
					liq[tp] = 2
				"SPAWN":
					elev[tp] = 2
					if found_spawn == Vector2i(-1, -1):
						found_spawn = tp
				"EXIT":
					elev[tp] = 1
					found_exit = tp
				"GUARD":
					elev[tp] = 1
					guard_pts.append(tp)
				"LANDMARK":
					elev[tp] = 1
					landmark_pts.append(tp)

	# Collect walkable interior tiles for automatic fallback spawn/exit
	var walkable: Array[Vector2i] = []
	for y in range(2, mh - 2):
		for x in range(2, mw - 2):
			var p := Vector2i(x, y)
			if not walls.has(p) and not chasms.has(p):
				walkable.append(p)

	if found_spawn == Vector2i(-1, -1):
		if not walkable.is_empty():
			var best_s: Vector2i = walkable[0]
			var best_sc: int = best_s.x * 100 + absi(best_s.y - int(mh / 2))
			for wp in walkable:
				var sc_v: int = wp.x * 100 + absi(wp.y - int(mh / 2))
				if sc_v < best_sc:
					best_sc = sc_v
					best_s = wp
			found_spawn = best_s
		else:
			found_spawn = Vector2i(3, int(mh / 2))
			walls.erase(found_spawn)
			chasms.erase(found_spawn)

	if found_exit == Vector2i(-1, -1) or found_exit == found_spawn:
		if walkable.size() >= 2:
			var best_e: Vector2i = walkable[walkable.size() - 1]
			var best_ec: float = -1.0
			for wp in walkable:
				if wp == found_spawn:
					continue
				var ec_v: float = float(wp.x) * 4.0 + Vector2(wp - found_spawn).length()
				if ec_v > best_ec:
					best_ec = ec_v
					best_e = wp
			found_exit = best_e
		else:
			found_exit = Vector2i(mw - 4, int(mh / 2))
			walls.erase(found_exit)
			chasms.erase(found_exit)

	walls.erase(found_spawn)
	chasms.erase(found_spawn)
	walls.erase(found_exit)
	chasms.erase(found_exit)
	doc["player_pos"] = found_spawn
	doc["stairs_pos"] = found_exit
	doc["entry_pos"] = Vector2i(maxi(2, found_spawn.x - 1), clampi(found_spawn.y - 1, 2, mh - 3))
	if walls.has(doc["entry_pos"]):
		doc["entry_pos"] = found_spawn

	# Populate guards with short safe 2-point patrol loops (furthest from spawn = Overseer)
	var arch_cycle: Array[String] = _chapter_archetypes(chap)
	var mons: Array = doc["monsters"]
	var far_idx: int = -1
	var far_d: float = -1.0
	for gi in range(mini(guard_pts.size(), 24)):
		var gp: Vector2i = guard_pts[gi]
		var arch: String = arch_cycle[gi % arch_cycle.size()]
		var st: Dictionary = _mon_stats(arch)
		var wp2: Vector2i = _find_patrol_partner(doc, gp, 3)
		var ppts: Array = [gp]
		if wp2 != gp:
			ppts.append(wp2)
		var is_ov: bool = false
		var d_sp: float = Vector2(gp - found_spawn).length()
		if d_sp > far_d:
			far_d = d_sp
			far_idx = mons.size()
		mons.append({
			"id": "sk_mon_%d" % gi,
			"name": str(st["name"]),
			"archetype": arch,
			"pos": gp,
			"hp": int(st["hp"]),
			"atk": int(st["atk"]),
			"armor": int(st["armor"]),
			"is_overseer": is_ov,
			"patrol_pts": ppts,
			"min_diff": 1,
			"max_diff": 3,
		})
	if far_idx >= 0 and far_idx < mons.size():
		(mons[far_idx] as Dictionary)["is_overseer"] = true
		(mons[far_idx] as Dictionary)["name"] = str(CHAPTER_OVERSEER_NAMES.get(chap, "Overseer"))

	# Populate chapter-native scenic landmarks
	var lm_kinds: Array[String] = []
	if chap >= 5:
		lm_kinds.assign(["BLAST_FURNACE", "CASTING_BED", "GANTRY_CRANE", "INGOT_STACK"])
	else:
		lm_kinds.assign(["WARRIOR_STATUE", "ROSE_WINDOW", "FOUNDRY_WHEEL", "SCENIC_WATERFALL"])
	var sl_arr: Array = doc["scenic_landmarks"]
	for li in range(mini(landmark_pts.size(), 20)):
		var lp: Vector2i = landmark_pts[li]
		var lk: String = lm_kinds[li % lm_kinds.size()]
		sl_arr.append({
			"kind": lk,
			"pos": lp,
			"dir": Vector2i(0, 1),
			"color_kind": "SAPPHIRE" if (chap in [3, 4] or lk == "SCENIC_WATERFALL") else "GOLD",
			"axis": "Z",
			"scale": 1.0,
		})

	doc["clerestory_spots"] = [
		{"pos": found_spawn, "color": COOL_CLERE},
		{"pos": found_exit, "color": WARM_CLERE},
	]

	return {"ok": true, "doc": doc, "w": mw, "h": mh}

static func _nearest_palette_id(c: Color) -> String:
	var best_id: String = "Z1"
	var best_d2: float = 1e9
	for entry in SKETCH_PALETTE:
		var ec: Color = entry["color"] as Color
		var dr: float = c.r - ec.r
		var dg: float = c.g - ec.g
		var db: float = c.b - ec.b
		var d2: float = dr * dr + dg * dg + db * db
		if d2 < best_d2:
			best_d2 = d2
			best_id = str(entry["id"])
			if d2 <= 0.00001:
				break
	return best_id

# ------------------------------------------------------------------------------
# 4-Stage Facility Flow Candidate Synthesizer
# ------------------------------------------------------------------------------

static func _build_candidate(
	chap: int,
	depth: int,
	mw: int,
	mh: int,
	variant_idx: int,
	rng: RandomNumberGenerator,
	title_override: String
) -> Dictionary:
	var prof: Dictionary = Schema.get_chapter_industrial_profile(depth)
	var titles: Array = CHAPTER_TITLES.get(chap, ["Crucible Facility"])
	var use_title: String = title_override.strip_edges()
	if use_title == "":
		use_title = str(titles[variant_idx % titles.size()])

	var doc: Dictionary = Schema.create_blank_map(mw, mh, use_title, depth)
	doc["industrial_purpose"] = str(prof.get("what_is_processed", "Subterranean industrial facility processing ore, water, oil, and ward energy."))
	doc["abyss_glow"] = str(CHAPTER_ABYSS_GLOW.get(chap, "#b84414"))
	doc["difficulty_conditions"] = (CHAPTER_CONDITIONS.get(chap, {"1": "CLEAR", "2": "OIL_SEEP", "3": "VOLATILE_AIR"}) as Dictionary).duplicate(true)
	doc["notes"] = "Generated 4-Stage Facility Draft (Ch.%d %s)" % [chap, str(prof.get("name", ""))]
	doc["ramps"] = {}
	doc["props"] = []
	doc["monsters"] = []
	doc["obstacles"] = []
	doc["chandeliers"] = []
	doc["traps"] = []
	doc["scenic_landmarks"] = []
	doc["clerestory_spots"] = []
	doc["floor_scars"] = []
	doc["decor_props"] = []
	doc["room_meta"] = []
	doc["accident_challenges"] = []
	doc["waterfall_flumes"] = []

	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var bridges: Dictionary = doc["wooden_bridges"]
	var doors: Dictionary = doc["doors"]
	var elev: Dictionary = doc["elevation"]
	var ramps: Dictionary = doc["ramps"]
	var weak_ledges: Dictionary = doc["weak_ledges"]
	var wall_hazards: Dictionary = doc["wall_hazards"]
	var carpets: Dictionary = doc["carpets"]
	var floor_grates: Dictionary = doc["floor_grates"]
	var surfaces: Dictionary = doc["surfaces"]
	var liq: Dictionary = doc["liquid_volume"]

	# Reset interior floor to z=1, keep 2-tile outer hull solid stone
	for y in range(mh):
		for x in range(mw):
			var p := Vector2i(x, y)
			elev[p] = 1
			if x < 2 or y < 2 or x >= mw - 2 or y >= mh - 2:
				walls[p] = "SOLID_STONE"
			else:
				walls.erase(p)

	var ix0: int = 2
	var ix1: int = mw - 3
	var iy0: int = 2
	var iy1: int = mh - 3
	var iw: int = ix1 - ix0 + 1
	var ih: int = iy1 - iy0 + 1
	var is_grand: bool = (mw >= 52 and mh >= 32)
	var is_compact: bool = (mw <= 30 or mh <= 21)
	var three_wings: bool = (ih >= 19)

	# Horizontal zone anchors (with controlled seed jitter)
	var jx_work: int = rng.randi_range(-1, 1) if iw >= 36 else 0
	var jx_lock: int = rng.randi_range(-1, 1) if iw >= 36 else 0
	var x_intake_end: int = ix0 + clampi(int(round(float(iw) * 0.13)), 3, 6)
	var x_work_l: int = clampi(x_intake_end + 3 + jx_work, x_intake_end + 2, x_intake_end + 5)
	var lock_w: int = clampi(int(round(float(iw) * 0.22)), 5, 11)
	var x_lock_l: int = clampi(ix1 - lock_w + jx_lock, x_work_l + 11, ix1 - 5)
	if is_compact:
		x_intake_end = ix0 + 3
		x_work_l = x_intake_end + 2
		x_lock_l = ix1 - 5
	var x_chasm_base: int = x_lock_l - (6 if iw >= 36 else (5 if iw >= 28 else 4))
	x_chasm_base = clampi(x_chasm_base, x_work_l + 5, x_lock_l - 4)

	# Dog-leg offsets for the abyssal chasm across wings
	var dl_n: int = rng.randi_range(-1, 1) if iw >= 32 else 0
	var dl_c: int = rng.randi_range(-1, 0) if iw >= 32 else 0
	var dl_s: int = rng.randi_range(-1, 1) if iw >= 32 else 0
	if iw >= 32 and dl_n == dl_c and dl_c == dl_s:
		dl_n = 1
		dl_s = -1

	# Vertical wing anchors
	var y_div_n: int = iy0 + int(ih / 2)
	var y_div_s: int = -1
	var y_n_mid: int = iy0 + 3
	var y_c_mid: int = iy0 + int(ih / 2)
	var y_s_mid: int = iy1 - 3

	if three_wings:
		var jy_n: int = rng.randi_range(-1, 0) if ih >= 24 else 0
		var jy_s: int = rng.randi_range(0, 1) if ih >= 24 else 0
		var third: int = int(round(float(ih) / 3.0))
		y_div_n = clampi(iy0 + third + jy_n, iy0 + 6, iy0 + 11)
		y_div_s = clampi(iy1 - third + jy_s, y_div_n + 7, iy1 - 6)
		y_n_mid = clampi(int((iy0 + y_div_n - 1) / 2), iy0 + 2, y_div_n - 2)
		y_c_mid = clampi(int((y_div_n + 1 + y_div_s - 1) / 2), y_div_n + 3, y_div_s - 3)
		y_s_mid = clampi(int((y_div_s + 1 + iy1) / 2), y_div_s + 2, iy1 - 2)
		# Guarantee >= 7 tile separation between crossings
		if y_c_mid - y_n_mid < 7:
			y_n_mid = maxi(iy0 + 1, y_c_mid - 7)
		if y_s_mid - y_c_mid < 7:
			y_s_mid = mini(iy1 - 1, y_c_mid + 7)
	else:
		y_div_n = clampi(iy0 + int(ih / 2), iy0 + 5, iy1 - 5)
		y_div_s = -1
		y_n_mid = clampi(int((iy0 + y_div_n - 1) / 2), iy0 + 2, y_div_n - 2)
		y_s_mid = clampi(int((y_div_n + 1 + iy1) / 2), y_div_n + 2, iy1 - 2)
		y_c_mid = y_s_mid

	var chasm_cx_fn := func(yy: int) -> int:
		if not three_wings:
			return x_chasm_base + (dl_n if yy < y_div_n else dl_s)
		if yy < y_div_n:
			return x_chasm_base + dl_n
		elif yy > y_div_s:
			return x_chasm_base + dl_s
		return x_chasm_base + dl_c

	# ------------------------------------------------------------------
	# STAGE 1: West Raised Intake Overlook (Open South/East Vista!)
	# ------------------------------------------------------------------
	var spawn_elev: int = 3 if is_grand else 2
	var ov_y0: int = (y_div_n - 1) if three_wings else (iy0 + 1)
	var ov_y1: int = (y_div_s + 1) if three_wings else (iy1 - 1)
	for y in range(ov_y0, ov_y1 + 1):
		for x in range(ix0, x_intake_end + 1):
			var p := Vector2i(x, y)
			elev[p] = spawn_elev
			if is_grand and (x == x_intake_end or y == ov_y0 or y == ov_y1):
				elev[p] = 2

	# Grand/Citadel 5th elevation tier (z=4 NW Charging Parapet)
	if is_grand:
		for y in range(iy0, iy0 + 4):
			for x in range(ix0, x_work_l - 1):
				elev[Vector2i(x, y)] = 4
		for x in range(ix0, x_work_l - 1):
			elev[Vector2i(x, iy0 + 4)] = 3
		ramps[Vector2i(ix0 + 2, iy0 + 4)] = Vector2i(0, 1)
		if iy0 + 5 < ov_y0:
			ramps[Vector2i(ix0 + 2, iy0 + 5)] = Vector2i(0, 1)
			elev[Vector2i(ix0 + 2, iy0 + 5)] = 2

	var spawn_y: int = clampi(y_c_mid + (rng.randi_range(-1, 1) if three_wings and not is_compact else 0), ov_y0 + 2, ov_y1 - 2)
	var spawn_p := Vector2i(ix0 + 2, spawn_y)
	if spawn_elev == 3:
		elev[spawn_p] = 3
	var entry_p := Vector2i(ix0, clampi(spawn_y - 2, ov_y0, ov_y1))
	doc["player_pos"] = spawn_p
	doc["entry_pos"] = entry_p

	# Two flat-threshold ramps feeding North & South spines (plus Weak Ledge parapet lip)
	var ramp_n := Vector2i(x_intake_end, clampi(y_n_mid + 2 if not three_wings else y_div_n + 1, ov_y0 + 1, spawn_y - 1))
	var ramp_s := Vector2i(x_intake_end, clampi(y_s_mid - 2 if not three_wings else y_div_s - 1, spawn_y + 1, ov_y1 - 1))
	ramps[ramp_n] = Vector2i(1, 0)
	elev[ramp_n] = spawn_elev - 1
	ramps[ramp_s] = Vector2i(1, 0)
	elev[ramp_s] = spawn_elev - 1
	if is_grand:
		ramps[ramp_n + Vector2i(1, 0)] = Vector2i(1, 0)
		elev[ramp_n + Vector2i(1, 0)] = 1
		ramps[ramp_s + Vector2i(1, 0)] = Vector2i(1, 0)
		elev[ramp_s + Vector2i(1, 0)] = 1
	# North & South overlook step-down ramps into West vestibule
	if three_wings and ov_y0 - 1 >= iy0:
		var r_top := Vector2i(ix0 + 2, ov_y0)
		ramps[r_top] = Vector2i(0, -1)
		elev[r_top] = spawn_elev - 1
	if three_wings and ov_y1 + 1 <= iy1:
		var r_bot := Vector2i(ix0 + 2, ov_y1)
		ramps[r_bot] = Vector2i(0, 1)
		elev[r_bot] = spawn_elev - 1

	var wl_p := Vector2i(x_intake_end, spawn_y)
	if not ramps.has(wl_p):
		weak_ledges[wl_p] = true
		elev[wl_p] = 2

	# ------------------------------------------------------------------
	# STAGE 2: Dual / Triple Parallel Workfloor Wings & Masonry Dividers
	# ------------------------------------------------------------------
	if three_wings:
		# Horizontal divider walls separating North <-> Center <-> South (stopping at chasm west rim)
		var n_end: int = int(chasm_cx_fn.call(y_div_n)) - 2
		for x in range(x_work_l, n_end + 1):
			walls[Vector2i(x, y_div_n)] = "SOLID_STONE"
		var s_end: int = int(chasm_cx_fn.call(y_div_s)) - 2
		for x in range(x_work_l, s_end + 1):
			walls[Vector2i(x, y_div_s)] = "SOLID_STONE"

		# West bulkhead walls gating North & South wings (leaving Center Nave 100% open to Spawn vista!)
		for y in range(iy0, y_div_n):
			walls[Vector2i(x_work_l, y)] = "SOLID_STONE"
		for y in range(y_div_s + 1, iy1 + 1):
			walls[Vector2i(x_work_l, y)] = "SOLID_STONE"

		# Framed WOOD doors entering North & South wings (far from ramps -> zero seam, huge detour -> zero redundancy!)
		var d_wn := Vector2i(x_work_l, y_n_mid)
		var d_ws := Vector2i(x_work_l, y_s_mid)
		walls.erase(d_wn)
		walls.erase(d_ws)
		doors[d_wn] = {"material": "WOOD", "barred": false, "open": false, "min_diff": 1, "max_diff": 3}
		doors[d_ws] = {"material": "WOOD", "barred": false, "open": false, "min_diff": 1, "max_diff": 3}

		# High-value CRACKED_WALL breach shortcuts in North & South dividers (saves > 15 tiles!)
		var cw_x: int = clampi(int((x_work_l + n_end) / 2) + rng.randi_range(-1, 2), x_work_l + 4, n_end - 2)
		walls[Vector2i(cw_x, y_div_n)] = "CRACKED_WALL"
		var cw_xs: int = clampi(int((x_work_l + s_end) / 2) + rng.randi_range(-2, 1), x_work_l + 4, s_end - 2)
		walls[Vector2i(cw_xs, y_div_s)] = "CRACKED_WALL"
	else:
		# Compact 2-wing divider
		var m_end: int = int(chasm_cx_fn.call(y_div_n)) - 2
		for x in range(x_work_l, m_end + 1):
			walls[Vector2i(x, y_div_n)] = "SOLID_STONE"
		var cw_c: int = clampi(int((x_work_l + m_end) / 2), x_work_l + 2, m_end - 1)
		walls[Vector2i(cw_c, y_div_n)] = "CRACKED_WALL"
		for y in range(iy0, iy1 + 1):
			if y != y_div_n:
				walls[Vector2i(x_work_l, y)] = "SOLID_STONE"
		var d_cn := Vector2i(x_work_l, y_n_mid)
		var d_cs := Vector2i(x_work_l, y_s_mid)
		walls.erase(d_cn)
		walls.erase(d_cs)
		doors[d_cn] = {"material": "WOOD", "barred": false, "open": false, "min_diff": 1, "max_diff": 3}
		doors[d_cs] = {"material": "WOOD", "barred": false, "open": false, "min_diff": 1, "max_diff": 3}

	# Sunken z=0 Quench / Acid Drainage Basin (North wing) + Secondary Sump (South wing)
	var wf_x0: int = x_work_l + 2
	var wf_x1_n: int = int(chasm_cx_fn.call(y_n_mid)) - 3
	var basin_x0: int = clampi(wf_x0 + 1, wf_x0, wf_x1_n - 3)
	var basin_x1: int = clampi(basin_x0 + (6 if not is_compact else 3), basin_x0 + 2, wf_x1_n - 1)
	var basin_y0: int = iy0 + 2
	var basin_y1: int = mini(y_div_n - 2, basin_y0 + (3 if is_grand else 2))
	var basin_cx: int = int((basin_x0 + basin_x1) / 2)
	for y in range(basin_y0, basin_y1 + 1):
		for x in range(basin_x0, basin_x1 + 1):
			var bp := Vector2i(x, y)
			elev[bp] = 0
			var sk: String = "ACID" if (chap == 3 and (x - basin_x0) % 3 == 0) else "WET"
			if chap == 3 and x >= basin_cx + 1:
				sk = "ACID"
			surfaces[bp] = sk
			liq[bp] = 2

	# South sunken oil/slag sump (only when space permits)
	var sump_y0: int = (y_div_s + 3) if three_wings else (y_div_n + 3)
	var sump_y1: int = mini(iy1 - 1, sump_y0 + 2)
	var sump_x0: int = wf_x0 + 2
	var sump_x1: int = mini(int(chasm_cx_fn.call(y_s_mid)) - 4, sump_x0 + 4)
	var sump_cx: int = int((sump_x0 + sump_x1) / 2)
	if sump_x1 >= sump_x0 + 1 and sump_y1 >= sump_y0 + 1:
		for y in range(sump_y0, sump_y1 + 1):
			for x in range(sump_x0, sump_x1 + 1):
				var sp2 := Vector2i(x, y)
				if not walls.has(sp2):
					elev[sp2] = 0
					if x == sump_cx or y == sump_y0:
						surfaces[sp2] = "OIL" if chap != 3 else "ACID"
						liq[sp2] = 2

	# Floor drain grates showing runoff plumbing
	for gx in range(basin_x0, basin_x1 + 1, 2):
		if basin_y0 - 1 >= iy0:
			floor_grates[Vector2i(gx, basin_y0 - 1)] = {"steam": true}
	if three_wings and sump_x1 >= sump_x0:
		for gx2 in range(sump_x0, sump_x1 + 1, 2):
			if sump_y0 - 1 > y_div_s:
				floor_grates[Vector2i(gx2, sump_y0 - 1)] = {"steam": true}

	# North & South Wall Hazards (WATER_GRATE on y=1 flowing south into basin; OIL_PIPE on north/south wall)
	var wg_pos := Vector2i(basin_cx, 1)
	walls[wg_pos] = "WATER_GRATE"
	wall_hazards[wg_pos] = {"kind": "WATER_GRATE", "flow_dir": Vector2i(0, 1)}
	var oil_wx: int = clampi(sump_cx, x_work_l + 2, x_chasm_base - 4)
	var op_pos := Vector2i(oil_wx, mh - 2)
	walls[op_pos] = "OIL_PIPE"
	wall_hazards[op_pos] = {"kind": "OIL_PIPE", "flow_dir": Vector2i(0, -1)}
	if chap in [2, 5, 6] and basin_x1 + 2 < int(chasm_cx_fn.call(iy0)) - 2:
		var op_n := Vector2i(basin_x1 + 2, 1)
		walls[op_n] = "OIL_PIPE"
		wall_hazards[op_n] = {"kind": "OIL_PIPE", "flow_dir": Vector2i(0, 1)}

	# ------------------------------------------------------------------
	# STAGE 3: Jagged Dog-Leg Chasm & Non-Redundant Crossings (>= 7t apart)
	# ------------------------------------------------------------------
	for y in range(iy0, iy1 + 1):
		var cx: int = int(chasm_cx_fn.call(y))
		for dx in range(-1, 2):
			var cp := Vector2i(cx + dx, y)
			if not walls.has(cp):
				chasms[cp] = true
				elev[cp] = 0

	var obstacles: Array = doc["obstacles"]
	var obs_uid: int = 1
	var add_obs := func(kind: String, pos: Vector2i, dir_v: Vector2i, length: int, period: float, active: float, phase: float, dmg: int, sw: Vector2i = Vector2i(-1, -1), start_open: bool = false, d_lo: int = 1, d_hi: int = 3) -> Dictionary:
		var rec: Dictionary = {
			"id": "gen_%s_%d" % [kind.to_lower(), obs_uid],
			"kind": kind,
			"pos": pos,
			"dir": dir_v,
			"length": length,
			"period": period,
			"active_dur": active,
			"phase": phase,
			"damage": dmg,
			"linked_switch_pos": sw,
			"start_open": start_open,
			"min_diff": d_lo,
			"max_diff": d_hi,
		}
		obs_uid += 1
		obstacles.append(rec)
		return rec

	# Crossing A (North, y_n_mid): Drawbridge + stone pier + Crumbling Slab (1+1 = 2 crossing entries, Apex-fair!)
	var cx_n: int = int(chasm_cx_fn.call(y_n_mid))
	var db_p := Vector2i(cx_n - 1, y_n_mid)
	var pier_p := Vector2i(cx_n, y_n_mid)
	var crm_p := Vector2i(cx_n + 1, y_n_mid)
	chasms.erase(db_p); elev[db_p] = 1
	chasms.erase(pier_p); elev[pier_p] = 1
	chasms.erase(crm_p); elev[crm_p] = 1
	var db_sw := Vector2i(cx_n - 3, y_n_mid)
	if walls.has(db_sw) or chasms.has(db_sw):
		db_sw = Vector2i(cx_n - 2, maxi(iy0, y_n_mid - 1))
	add_obs.call("DRAWBRIDGE", db_p, Vector2i(1, 0), 1, 4.8, 2.6, 0.0, 0, db_sw)
	if not is_compact:
		add_obs.call("CRUMBLING_SLAB", crm_p, Vector2i(1, 0), 1, 5.5, 0.94, 0.6, 0)
	else:
		# Keep compact obstacle kind count tight
		bridges[crm_p] = true

	# Crossing B (Center on 3-wing, y_c_mid; or South on 2-wing, y_s_mid): RAIL_SHUTTLE or SAW_TRACK
	var shuttle_y: int = y_c_mid if three_wings else y_s_mid
	var cx_c: int = int(chasm_cx_fn.call(shuttle_y))
	var sh_start := Vector2i(cx_c - 2, shuttle_y)
	var sh_end := Vector2i(cx_c + 2, shuttle_y)
	walls.erase(sh_start); chasms.erase(sh_start); elev[sh_start] = 1
	walls.erase(sh_end); chasms.erase(sh_end); elev[sh_end] = 1
	var sh_sw := Vector2i(cx_c - 3, mini((y_div_s - 1) if three_wings else iy1, shuttle_y + 1))
	if walls.has(sh_sw) or chasms.has(sh_sw):
		sh_sw = Vector2i(-1, -1)
	var use_saw_crossing: bool = (chap in [5, 6] and (variant_idx % 2 == 1) and not is_compact)
	if use_saw_crossing:
		add_obs.call("SAW_TRACK", sh_start, Vector2i(1, 0), 5, 4.2, 1.4, 0.4, 7)
	else:
		add_obs.call("RAIL_SHUTTLE", sh_start, Vector2i(1, 0), 5, 5.2, 1.05, 0.4, 0, sh_sw)

	# Crossing C (South on 3-wing, y_s_mid): 3-tile WOOD_BRIDGE (>= 8t from shuttle/saw -> zero redundancy!)
	var br_anchor := Vector2i(-1, -1)
	if three_wings:
		var cx_s: int = int(chasm_cx_fn.call(y_s_mid))
		for dx in range(-1, 2):
			var bp3 := Vector2i(cx_s + dx, y_s_mid)
			chasms.erase(bp3)
			walls.erase(bp3)
			elev[bp3] = 1
			bridges[bp3] = true
		br_anchor = Vector2i(cx_s, y_s_mid)

	# ------------------------------------------------------------------
	# STAGE 4: East Foreman's Lockhouse, WINCH_GATE, Elevated Gallery & Hoist
	# ------------------------------------------------------------------
	for y in range(iy0, iy1 + 1):
		walls[Vector2i(x_lock_l, y)] = "SOLID_STONE"

	var gate_y: int = y_c_mid if three_wings else y_n_mid
	var gate_p := Vector2i(x_lock_l, gate_y)
	walls.erase(gate_p)
	var gate_sw := Vector2i(x_lock_l - 2, mini(iy1 - 1, gate_y + 1))
	if walls.has(gate_sw) or chasms.has(gate_sw):
		gate_sw = Vector2i(x_lock_l - 1, gate_y + 1)
		if walls.has(gate_sw) or chasms.has(gate_sw):
			gate_sw = Vector2i(x_lock_l - 1, gate_y)
	add_obs.call("WINCH_GATE", gate_p, Vector2i(0, 1), 1, 5.0, 2.5, 0.0, 0, gate_sw, true, 1, 1)
	add_obs.call("WINCH_GATE", gate_p, Vector2i(0, 1), 1, 5.0, 2.5, 0.0, 0, gate_sw, false, 2, 3)

	if three_wings:
		var d_ln := Vector2i(x_lock_l, y_n_mid)
		var d_ls := Vector2i(x_lock_l, y_s_mid)
		walls.erase(d_ln)
		walls.erase(d_ls)
		doors[d_ln] = {"material": "IRON", "barred": false, "open": false, "min_diff": 1, "max_diff": 3}
		doors[d_ls] = {"material": "IRON", "barred": false, "open": false, "min_diff": 1, "max_diff": 3}
	else:
		var d_ls2 := Vector2i(x_lock_l, y_s_mid)
		walls.erase(d_ls2)
		doors[d_ls2] = {"material": "IRON", "barred": false, "open": false, "min_diff": 1, "max_diff": 3}

	# Raised Exit Dais inside East Lockhouse
	var exit_x: int = clampi(ix1 - 1, x_lock_l + 3, ix1 - 1)
	var exit_y: int = clampi(y_c_mid if three_wings else int((iy0 + iy1) / 2), iy0 + 3, iy1 - 3)
	var exit_p := Vector2i(exit_x, exit_y)
	doc["stairs_pos"] = exit_p
	if not is_compact:
		for dy in range(-2, 3):
			for dx in range(-2, 2):
				var dp := Vector2i(clampi(exit_x + dx, x_lock_l + 2, ix1), clampi(exit_y + dy, iy0, iy1))
				if not walls.has(dp):
					elev[dp] = 2
		var ex_ramp := Vector2i(maxi(x_lock_l + 2, exit_x - 2), exit_y)
		ramps[ex_ramp] = Vector2i(-1, 0)
		elev[ex_ramp] = 1

	# Open NE High Gallery (z=3) + FORGE_HOIST vertical lift (zero blind gallery!)
	var has_gallery: bool = (not is_compact and (ix1 - x_lock_l) >= 7)
	var gal_y0: int = iy0
	var gal_y1: int = iy0 + 2
	var gal_x0: int = x_lock_l + 3
	var gal_x1: int = ix1 - 1
	if has_gallery:
		for y in range(gal_y0, gal_y1 + 1):
			for x in range(gal_x0, gal_x1 + 1):
				elev[Vector2i(x, y)] = 3
		# Stepped z=2 landing strip on west edge (away from iron door)
		var hoist_p := Vector2i(gal_x0 + 1, gal_y1 + 1)
		if not walls.has(hoist_p) and not chasms.has(hoist_p) and hoist_p.y < exit_y - 2:
			elev[hoist_p] = 1
			var h_sw := Vector2i(gal_x0, gal_y1 + 1)
			add_obs.call("FORGE_HOIST", hoist_p, Vector2i(0, -1), 2, 5.2, 1.05, 0.2, 0, h_sw)
		# Keep open cliff rim along gal_y1 facing south into Lockhouse (z=1)
	elif not is_compact:
		# Place FORGE_HOIST beside the West Intake Overlook
		var wh_p := Vector2i(x_intake_end + 1, clampi(spawn_y - 2, ov_y0 + 1, ov_y1 - 1))
		if not walls.has(wh_p) and not chasms.has(wh_p) and not ramps.has(wh_p):
			add_obs.call("FORGE_HOIST", wh_p, Vector2i(0, -1), 2, 5.2, 1.05, 0.2, 0)

	# 2 Distributed SEAL_LOCK valves (North & South wings, both >= 7t from Exit and >= 5.5t from Spawn!)
	var seal_n := Vector2i(clampi(wf_x1_n - 1, x_work_l + 3, cx_n - 3), clampi(iy0 + 1, iy0, y_div_n - 2))
	if Vector2(seal_n - spawn_p).length() < 6.0:
		seal_n.x = mini(cx_n - 3, seal_n.x + 3)
	if not walls.has(seal_n) and not chasms.has(seal_n):
		add_obs.call("SEAL_LOCK", seal_n, Vector2i(0, 1), 1, 1.25, 1.25, 0.0, 0)

	var seal_s_y: int = iy1 - 1
	var seal_s_x: int = clampi(int(chasm_cx_fn.call(seal_s_y)) - 3, x_work_l + 3, x_lock_l - 4)
	var seal_s := Vector2i(seal_s_x, seal_s_y)
	if Vector2(seal_s - spawn_p).length() < 6.0:
		seal_s.x = mini(int(chasm_cx_fn.call(seal_s_y)) - 3, seal_s.x + 3)
	if not walls.has(seal_s) and not chasms.has(seal_s):
		add_obs.call("SEAL_LOCK", seal_s, Vector2i(0, -1), 1, 1.25, 1.25, 0.0, 0)

	# ------------------------------------------------------------------
	# Chapter-Native Signature Machinery (Zero Anachronisms!)
	# ------------------------------------------------------------------
	var ctx: Dictionary = {
		"doc": doc,
		"chap": chap,
		"mw": mw, "mh": mh,
		"ix0": ix0, "ix1": ix1, "iy0": iy0, "iy1": iy1,
		"is_grand": is_grand, "is_compact": is_compact, "three_wings": three_wings,
		"x_intake_end": x_intake_end, "x_work_l": x_work_l, "x_lock_l": x_lock_l,
		"x_chasm_base": x_chasm_base, "chasm_cx_fn": chasm_cx_fn,
		"y_div_n": y_div_n, "y_div_s": y_div_s,
		"y_n_mid": y_n_mid, "y_c_mid": y_c_mid, "y_s_mid": y_s_mid,
		"spawn_p": spawn_p, "exit_p": exit_p, "gate_p": gate_p, "gate_sw": gate_sw,
		"basin_x0": basin_x0, "basin_x1": basin_x1, "basin_y0": basin_y0, "basin_y1": basin_y1, "basin_cx": basin_cx,
		"sump_x0": sump_x0, "sump_x1": sump_x1, "sump_y0": sump_y0, "sump_y1": sump_y1, "sump_cx": sump_cx,
		"br_anchor": br_anchor, "has_gallery": has_gallery, "gal_x0": gal_x0, "gal_x1": gal_x1, "gal_y0": gal_y0, "gal_y1": gal_y1,
		"ramp_n": ramp_n, "ramp_s": ramp_s, "seal_n": seal_n, "seal_s": seal_s,
		"variant_idx": variant_idx, "use_saw_crossing": use_saw_crossing,
		"add_obs": add_obs,
	}

	_populate_chapter_machinery(ctx, rng)
	_populate_props_and_synergies(ctx, rng)
	_populate_guards_and_overseer(ctx, rng)
	_populate_traps_and_chandeliers(ctx, rng)
	_populate_difficulty_escalation(ctx, rng)
	_ensure_guard_density_and_no_dead_sectors(ctx, rng)
	_populate_scenic_and_dressing(ctx, rng)

	# Keep spawn/exit/doors/ramps completely unobstructed
	for keep_p in [spawn_p, exit_p]:
		walls.erase(keep_p)
		chasms.erase(keep_p)

	return doc

static func _is_open_floor(doc: Dictionary, p: Vector2i) -> bool:
	var mw: int = int(doc["map_w"])
	var mh: int = int(doc["map_h"])
	if p.x < 2 or p.y < 2 or p.x >= mw - 2 or p.y >= mh - 2:
		return false
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	return not walls.has(p) and not chasms.has(p)

static func _is_clear_spot(doc: Dictionary, p: Vector2i, extra_blocked: Dictionary = {}) -> bool:
	if not _is_open_floor(doc, p):
		return false
	if extra_blocked.has(p):
		return false
	if p == (doc["player_pos"] as Vector2i) or p == (doc["stairs_pos"] as Vector2i):
		return false
	if (doc["doors"] as Dictionary).has(p) or (doc["ramps"] as Dictionary).has(p):
		return false
	if (doc["wooden_bridges"] as Dictionary).has(p):
		return false
	return true

static func _find_near_clear(doc: Dictionary, anchor: Vector2i, max_r: int = 3, extra_blocked: Dictionary = {}) -> Vector2i:
	for r in range(0, max_r + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var p := anchor + Vector2i(dx, dy)
				if _is_clear_spot(doc, p, extra_blocked):
					return p
	return Vector2i(-1, -1)

static func _populate_chapter_machinery(ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var doc: Dictionary = ctx["doc"]
	var chap: int = int(ctx["chap"])
	var is_compact: bool = bool(ctx["is_compact"])
	var three_wings: bool = bool(ctx["three_wings"])
	var x_work_l: int = int(ctx["x_work_l"])
	var x_lock_l: int = int(ctx["x_lock_l"])
	var y_n_mid: int = int(ctx["y_n_mid"])
	var y_c_mid: int = int(ctx["y_c_mid"])
	var y_s_mid: int = int(ctx["y_s_mid"])
	var y_div_n: int = int(ctx["y_div_n"])
	var y_div_s: int = int(ctx["y_div_s"])
	var cx_c: int = int((ctx["chasm_cx_fn"] as Callable).call(y_c_mid))
	var cx_s: int = int((ctx["chasm_cx_fn"] as Callable).call(y_s_mid))
	var basin_cx: int = int(ctx["basin_cx"])
	var basin_y0: int = int(ctx["basin_y0"])
	var add_obs: Callable = ctx["add_obs"]
	var walls: Dictionary = doc["walls"]
	var gases: Dictionary = doc["air_gases_init"]
	var surfaces: Dictionary = doc["surfaces"]
	var liq: Dictionary = doc["liquid_volume"]

	# Center nave live-preview lane (visible straight from Spawn Overlook, x = x_work_l + 2..cx_c - 4)
	var mid_x: int = clampi(x_work_l + 3, x_work_l + 1, cx_c - 5)
	var mid_len: int = clampi(cx_c - 3 - mid_x, 2, 4)

	match chap:
		1:
			# Ch. I Sunken Undercroft: Secondary FLAME_VENT on oil-spillway fire lock (never on compact > 5 kinds)
			if not is_compact and three_wings and _lane_clear(doc, Vector2i(mid_x, y_c_mid), Vector2i(1, 0), mid_len):
				add_obs.call("FLAME_VENT", Vector2i(mid_x, y_c_mid), Vector2i(1, 0), mid_len, 3.6, 1.05, 0.0, 6)
				add_obs.call("FLAME_VENT", Vector2i(mid_x, y_s_mid - 1), Vector2i(1, 0), 3, 3.6, 1.05, 1.2, 6)
		2:
			# Ch. II Ember Crypts: Pressurized vapor-purge FLAME_VENT 3-beat wave + methane pockets!
			if three_wings:
				for i in range(3 if not is_compact else 1):
					var fx: int = clampi(x_work_l + 2 + i * 3, x_work_l + 1, cx_c - 4)
					var fy: int = y_c_mid - 1
					if _lane_clear(doc, Vector2i(fx, fy), Vector2i(0, 1), 3):
						add_obs.call("FLAME_VENT", Vector2i(fx, fy), Vector2i(0, 1), 3, 3.3, 0.95, float(i) * 1.1, 6)
			if _lane_clear(doc, Vector2i(x_work_l + 3, y_s_mid), Vector2i(1, 0), 3):
				add_obs.call("FLAME_VENT", Vector2i(x_work_l + 3, y_s_mid), Vector2i(1, 0), 3, 3.6, 1.0, 1.8, 6)
			for gx in range(x_work_l + 4, mini(cx_c - 3, x_work_l + 8)):
				var gp := Vector2i(gx, y_c_mid + 2 if three_wings else y_n_mid)
				if _is_open_floor(doc, gp):
					gases[gp] = 8
		3:
			# Ch. III Flooded Cisterns: Strictly ZERO FLAME_VENT/SHOCK_COIL/FORGE_PISTON/SAW_TRACK!
			# Rich floodgate WINCH_GATE baffle + sunken wet/acid conduits + secondary FORGE_HOIST/CRUMBLING_SLAB!
			if three_wings and not is_compact:
				var cf_x: int = clampi(x_work_l + 5, x_work_l + 3, cx_c - 5)
				for y in range(y_div_n + 2, y_div_s - 1):
					if y != y_c_mid:
						walls[Vector2i(cf_x, y)] = "SOLID_STONE"
				# Framed floodgate winch in center nave
				var fg_p := Vector2i(cf_x, y_c_mid)
				walls.erase(fg_p)
				if walls.has(fg_p + Vector2i(0, -1)) and walls.has(fg_p + Vector2i(0, 1)):
					add_obs.call("WINCH_GATE", fg_p, Vector2i(0, 1), 1, 4.8, 2.6, 1.1, 0, Vector2i(cf_x - 2, y_c_mid + 1), true)
				# Extra jumpable 1-tile drainage trench with CRUMBLING_SLAB (far from main chasm!)
				var pit_x: int = clampi(cf_x + 3, cf_x + 2, cx_c - 4)
				if pit_x < cx_c - 3:
					for py in range(y_c_mid - 1, y_c_mid + 2):
						var qp := Vector2i(pit_x, py)
						if not walls.has(qp):
							doc["chasms"][qp] = true
							doc["elevation"][qp] = 0
					var cs_p := Vector2i(pit_x, y_c_mid)
					(doc["chasms"] as Dictionary).erase(cs_p)
					doc["elevation"][cs_p] = 1
					add_obs.call("CRUMBLING_SLAB", cs_p, Vector2i(1, 0), 1, 5.5, 0.94, 2.2, 0)
			# Extra acid/water slicks in center
			for ax in range(x_work_l + 2, mini(cx_s - 3, x_work_l + 5)):
				var ap := Vector2i(ax, y_s_mid - 1)
				if _is_open_floor(doc, ap):
					surfaces[ap] = "ACID"
					liq[ap] = 2
		4:
			# Ch. IV Mirror Catacombs: SHOCK_COIL astral capacitor relays + conductive WET strips!
			if _lane_clear(doc, Vector2i(basin_cx, basin_y0 - 1), Vector2i(0, 1), 3):
				add_obs.call("SHOCK_COIL", Vector2i(basin_cx, basin_y0 - 1), Vector2i(0, 1), 3, 3.6, 0.95, 0.0, 6)
			if three_wings and not is_compact:
				for i in range(2):
					var sx: int = clampi(x_work_l + 3 + i * 4, x_work_l + 2, cx_c - 4)
					if _lane_clear(doc, Vector2i(sx, y_c_mid - 1), Vector2i(0, 1), 3):
						add_obs.call("SHOCK_COIL", Vector2i(sx, y_c_mid - 1), Vector2i(0, 1), 3, 3.6, 0.95, float(i + 1) * 1.2, 6)
			# Conductive mirror-ice strip in south wing
			for ix in range(x_work_l + 3, mini(cx_s - 3, x_work_l + 7)):
				var ip := Vector2i(ix, y_s_mid)
				if _is_open_floor(doc, ip):
					surfaces[ip] = "WET"
					liq[ip] = 2
		5:
			# Ch. V Obsidian Foundry: 3-beat FORGE_PISTON gallop + SAW_TRACK + FLAME_VENT + BELLOWS_DAMPER + SLAG_SLUICE!
			if three_wings:
				var p_cnt: int = 3 if not is_compact else 1
				for i in range(p_cnt):
					var px: int = clampi(x_work_l + 3 + i * 2, x_work_l + 1, cx_c - 4)
					var pp2 := Vector2i(px, y_c_mid)
					if _is_open_floor(doc, pp2):
						add_obs.call("FORGE_PISTON", pp2, Vector2i(0, 1), 1, 3.3, 0.72, float(i) * 1.1, 14)
				if not bool(ctx["use_saw_crossing"]) and _lane_clear(doc, Vector2i(x_work_l + 2, y_c_mid + 2), Vector2i(1, 0), 4):
					add_obs.call("SAW_TRACK", Vector2i(x_work_l + 2, y_c_mid + 2), Vector2i(1, 0), 4, 3.4, 1.4, 0.5, 7)
			if not is_compact and _lane_clear(doc, Vector2i(x_work_l + 2, y_s_mid - 1), Vector2i(1, 0), 3):
				add_obs.call("FLAME_VENT", Vector2i(x_work_l + 2, y_s_mid - 1), Vector2i(1, 0), 3, 3.4, 1.0, 1.6, 6)
			if not is_compact and _lane_clear(doc, Vector2i(x_work_l + 2, y_div_n + 2 if three_wings else y_n_mid), Vector2i(1, 0), 3):
				add_obs.call("BELLOWS_DAMPER", Vector2i(x_work_l + 2, y_div_n + 2 if three_wings else y_n_mid), Vector2i(1, 0), 3, 6.5, 1.6, 0.0, 0)
			if not is_compact and _lane_clear(doc, Vector2i(x_work_l + 7, y_s_mid - 2), Vector2i(0, 1), 3):
				add_obs.call("SLAG_SLUICE", Vector2i(x_work_l + 7, y_s_mid - 2), Vector2i(0, 1), 3, 5.5, 5.5, 0.0, 0)
		_:
			# Ch. VI Crucible & Throne Sanctum: All-Strata Convergence!
			if three_wings:
				for i in range(3 if not is_compact else 1):
					var px6: int = clampi(x_work_l + 3 + i * 2, x_work_l + 1, cx_c - 4)
					if _is_open_floor(doc, Vector2i(px6, y_c_mid)):
						add_obs.call("FORGE_PISTON", Vector2i(px6, y_c_mid), Vector2i(0, 1), 1, 3.3, 0.72, float(i) * 1.1, 14)
			if _lane_clear(doc, Vector2i(basin_cx, basin_y0 - 1), Vector2i(0, 1), 3):
				add_obs.call("SHOCK_COIL", Vector2i(basin_cx, basin_y0 - 1), Vector2i(0, 1), 3, 3.6, 0.95, 0.8, 6)
			if not is_compact and _lane_clear(doc, Vector2i(x_work_l + 2, y_s_mid - 1), Vector2i(1, 0), 3):
				add_obs.call("FLAME_VENT", Vector2i(x_work_l + 2, y_s_mid - 1), Vector2i(1, 0), 3, 3.4, 1.0, 1.7, 6)
			if not bool(ctx["use_saw_crossing"]) and not is_compact and _lane_clear(doc, Vector2i(x_work_l + 2, y_c_mid + 2), Vector2i(1, 0), 4):
				add_obs.call("SAW_TRACK", Vector2i(x_work_l + 2, y_c_mid + 2), Vector2i(1, 0), 4, 3.4, 1.4, 0.3, 7)

	# Climax Diff-1 active machinery inside East Lockhouse (<= 6t from Exit -> prevents climax_vacuum & feeds Overseer!)
	var clx_x: int = clampi(x_lock_l + 3, x_lock_l + 2, int(ctx["exit_p"].x) - 2)
	var clx_y: int = clampi(y_c_mid + 1, int(ctx["iy0"]) + 2, int(ctx["iy1"]) - 3)
	var clx_kind: String = "FLAME_VENT"
	match chap:
		1: clx_kind = "FLAME_VENT"
		2: clx_kind = "FLAME_VENT"
		3: clx_kind = "CRUMBLING_SLAB"
		4: clx_kind = "SHOCK_COIL"
		5: clx_kind = "FORGE_PISTON"
		6: clx_kind = "FORGE_PISTON"
	if clx_kind in ["FLAME_VENT", "SHOCK_COIL"]:
		if _lane_clear(doc, Vector2i(clx_x, clx_y), Vector2i(0, 1), 2):
			add_obs.call(clx_kind, Vector2i(clx_x, clx_y), Vector2i(0, 1), 2, 3.4, 0.95, 1.5, 6)
		elif _lane_clear(doc, Vector2i(clx_x, clx_y), Vector2i(0, -1), 2):
			add_obs.call(clx_kind, Vector2i(clx_x, clx_y), Vector2i(0, -1), 2, 3.4, 0.95, 1.5, 6)
	elif clx_kind == "FORGE_PISTON":
		if _is_clear_spot(doc, Vector2i(clx_x, clx_y)):
			add_obs.call("FORGE_PISTON", Vector2i(clx_x, clx_y), Vector2i(0, 1), 1, 3.4, 0.72, 1.5, 14)
	else:
		if _is_clear_spot(doc, Vector2i(clx_x, clx_y)):
			add_obs.call("CRUMBLING_SLAB", Vector2i(clx_x, clx_y), Vector2i(1, 0), 1, 5.5, 0.94, 1.5, 0)

	# Keep rng touched lightly for determinism across chapters
	if rng.randi_range(0, 1) == 1 and not is_compact:
		ctx["flip_cover"] = true
	else:
		ctx["flip_cover"] = false

static func _lane_clear(doc: Dictionary, origin: Vector2i, dir_v: Vector2i, length: int) -> bool:
	var walls: Dictionary = doc["walls"]
	var doors: Dictionary = doc["doors"]
	var chasms: Dictionary = doc["chasms"]
	for i in range(length):
		var tp: Vector2i = origin + dir_v * i
		if tp.x < 2 or tp.y < 2 or tp.x >= int(doc["map_w"]) - 2 or tp.y >= int(doc["map_h"]) - 2:
			return false
		if walls.has(tp) or doors.has(tp) or chasms.has(tp):
			return false
		if tp == (doc["player_pos"] as Vector2i) or tp == (doc["stairs_pos"] as Vector2i):
			return false
	return true

static func _populate_props_and_synergies(ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var doc: Dictionary = ctx["doc"]
	var chap: int = int(ctx["chap"])
	var is_compact: bool = bool(ctx["is_compact"])
	var is_grand: bool = bool(ctx["is_grand"])
	var three_wings: bool = bool(ctx["three_wings"])
	var x_intake_end: int = int(ctx["x_intake_end"])
	var x_work_l: int = int(ctx["x_work_l"])
	var x_lock_l: int = int(ctx["x_lock_l"])
	var y_n_mid: int = int(ctx["y_n_mid"])
	var y_c_mid: int = int(ctx["y_c_mid"])
	var y_s_mid: int = int(ctx["y_s_mid"])
	var y_div_n: int = int(ctx["y_div_n"])
	var spawn_p: Vector2i = ctx["spawn_p"]
	var exit_p: Vector2i = ctx["exit_p"]
	var gate_sw: Vector2i = ctx["gate_sw"]
	var basin_cx: int = int(ctx["basin_cx"])
	var basin_y0: int = int(ctx["basin_y0"])
	var basin_y1: int = int(ctx["basin_y1"])
	var sump_cx: int = int(ctx["sump_cx"])
	var sump_y0: int = int(ctx["sump_y0"])
	var ramp_n: Vector2i = ctx["ramp_n"]
	var props: Array = doc["props"]
	var occupied: Dictionary = {}
	for ob0 in doc["obstacles"]:
		for lpt in Schema._trace_obs_lane_static(doc, ob0):
			occupied[lpt] = true
		var sw0: Vector2i = ob0.get("linked_switch_pos", Vector2i(-1, -1))
		if sw0 != Vector2i(-1, -1):
			occupied[sw0] = true

	var p_uid: int = 1
	var add_prop := func(kind: String, anchor: Vector2i, nm: String = "", d_lo: int = 1, d_hi: int = 3, orient: String = "NE") -> Vector2i:
		var spot: Vector2i = _find_near_clear(doc, anchor, 3, occupied)
		if spot == Vector2i(-1, -1):
			return Vector2i(-1, -1)
		occupied[spot] = true
		props.append({
			"id": "gen_p_%s_%d" % [kind.to_lower(), p_uid],
			"prop_kind": kind,
			"name": nm,
			"pos": spot,
			"orientation": orient,
			"min_diff": d_lo,
			"max_diff": d_hi,
		})
		p_uid += 1
		return spot

	# 1. Braziers (4-5 for Pillar 1 + Pillar 10 + Nyx + Oil+Fire!)
	add_prop.call("BRAZIER", Vector2i(spawn_p.x - 1, spawn_p.y + 2), "Intake Brazier")
	add_prop.call("BRAZIER", Vector2i(x_work_l + 2, y_c_mid - 2 if three_wings else y_n_mid - 1), "Nave Brazier")
	var b_south: Vector2i = add_prop.call("BRAZIER", Vector2i(sump_cx - 1, maxi(int(ctx["iy0"]), sump_y0 - 1)), "Sump Brazier")
	var b_lock: Vector2i = add_prop.call("BRAZIER", Vector2i(x_lock_l + 4, mini(int(ctx["iy1"]), y_c_mid + 2)), "Lockhouse Brazier")
	add_prop.call("BRAZIER", Vector2i(exit_p.x - 1, exit_p.y - 2), "Exit Brazier")
	ctx["b_lock"] = b_lock

	# 2. Oil Casks (disciplined economy <= std_guards + 2; 2 tightened on Hard/Apex for Pillar 7!)
	if b_south != Vector2i(-1, -1):
		add_prop.call("OIL_CASK", b_south + Vector2i(2, 0), "Pitch Cask", 1, 3)
	else:
		add_prop.call("OIL_CASK", Vector2i(x_work_l + 4, y_s_mid), "Pitch Cask", 1, 3)
	if b_lock != Vector2i(-1, -1):
		add_prop.call("OIL_CASK", b_lock + Vector2i(0, 1), "Lockhouse Cask", 1, 3)
	# Hard/Apex tightened freebies (pr3 < pr1 -> +2 in Pillar 7!)
	add_prop.call("OIL_CASK", Vector2i(x_intake_end - 1, spawn_p.y - 1), "Spare Oil Cask", 1, 1)
	if not is_compact:
		add_prop.call("OIL_CASK", Vector2i(x_work_l + 4, y_n_mid), "Flank Oil Cask", 1, 2)

	# 3. Boulders (near ramp & near WINCH_GATE switch -> Boulder Ramp/Jam + Torvald + ranged cover!)
	add_prop.call("BOULDER", ramp_n + Vector2i(-1, 0), "Counterweight Boulder")
	add_prop.call("BOULDER", gate_sw + Vector2i(0, 1), "Gate-Weight Boulder")

	# 4. Twin Crumbling Pillars (within 3 tiles with clear LOS -> Domino Chain + Torvald + ranged cover!)
	var pil_y: int = y_s_mid + 1 if three_wings else y_s_mid - 1
	var pil_x: int = clampi(x_work_l + 4, x_work_l + 2, int(ctx["x_chasm_base"]) - 5)
	add_prop.call("CRUMBLING_PILLAR", Vector2i(pil_x, pil_y), "Weathered Pillar")
	add_prop.call("CRUMBLING_PILLAR", Vector2i(pil_x + 3, pil_y), "Weathered Pillar")
	if not is_compact:
		add_prop.call("CRUMBLING_PILLAR", Vector2i(x_work_l + 6, y_c_mid + 2 if three_wings else y_n_mid), "Nave Pillar")
		add_prop.call("CRUMBLING_PILLAR", Vector2i(x_lock_l + 3, y_n_mid + 1), "Gallery Cover Pillar")

	# 5. Forge Anvil right beside the WET quench basin -> Water+Shock/Anvil in ALL chapters!
	add_prop.call("FORGE_ANVIL", Vector2i(basin_cx + 1, mini(y_div_n - 1, basin_y1 + 1)), "Quench Anvil")
	if chap in [5, 6] and not is_compact:
		add_prop.call("FORGE_ANVIL", Vector2i(x_work_l + 4, y_c_mid - 1), "Stamping Anvil")

	# 6. Leyline Shrine (1 on standard, 2 on grand; strictly <= 2 -> never freebie_spam!)
	var shr_p := Vector2i(clampi(int(ctx["ix1"]) - 1, x_lock_l + 2, int(ctx["ix1"])), clampi(int(ctx["iy1"]) - 1, y_s_mid, int(ctx["iy1"])))
	add_prop.call("SHRINE", shr_p, "Leyline Shrine")
	if is_grand:
		add_prop.call("SHRINE", Vector2i(int(ctx["ix0"]) + 1, int(ctx["iy0"]) + 1), "Summit Shrine")

	# 7. Sapphire Prisms (Ch. IV & VI — strictly aligned cardinally with WET basin / BRAZIER / SHOCK_COIL!)
	if chap in [4, 6]:
		var pr_target := Vector2i(basin_cx, basin_y0)
		var pr_spot: Vector2i = Vector2i(-1, -1)
		for dy_p in [-2, -1, 3, 4]:
			var cand_p := Vector2i(pr_target.x, pr_target.y + dy_p)
			if _is_clear_spot(doc, cand_p, occupied) and Schema._has_wall_only_los(doc["walls"], cand_p, pr_target):
				pr_spot = cand_p
				break
		if pr_spot == Vector2i(-1, -1):
			for dx_p in [-3, -2, 2, 3, 4]:
				var cand_p2 := Vector2i(pr_target.x + dx_p, pr_target.y)
				if _is_clear_spot(doc, cand_p2, occupied) and Schema._has_wall_only_los(doc["walls"], cand_p2, pr_target):
					pr_spot = cand_p2
					break
		if pr_spot != Vector2i(-1, -1):
			var orients: Array[String] = ["NE", "SE", "SW", "NW"]
			add_prop.call("PRISM", pr_spot, "Sapphire Relay Prism", 1, 3, orients[rng.randi() % 4])

	ctx["occupied"] = occupied
	ctx["add_prop"] = add_prop

static func _chapter_archetypes(chap: int) -> Array[String]:
	match chap:
		1: return ["GOBLIN", "SHIELD_WARDEN", "MARKSMAN", "POWDER_BEARER", "FOUNDRY_BRUTE"]
		2: return ["POWDER_BEARER", "SHIELD_WARDEN", "ARC_ZEALOT", "GOBLIN", "FOUNDRY_BRUTE"]
		3: return ["SHIELD_WARDEN", "GOBLIN", "MARKSMAN", "POWDER_BEARER", "FOUNDRY_BRUTE"]
		4: return ["ARC_ZEALOT", "SHIELD_WARDEN", "MARKSMAN", "GOBLIN", "FOUNDRY_BRUTE"]
		5: return ["FOUNDRY_BRUTE", "SHIELD_WARDEN", "POWDER_BEARER", "MARKSMAN", "GOBLIN"]
		_: return ["SHIELD_WARDEN", "ARC_ZEALOT", "FOUNDRY_BRUTE", "MARKSMAN", "POWDER_BEARER"]

static func _mon_stats(arch: String) -> Dictionary:
	match arch:
		"SHIELD_WARDEN": return {"name": "Iron Shield-Warden", "hp": 22, "atk": 5, "armor": 3}
		"FOUNDRY_BRUTE": return {"name": "Foundry Brute", "hp": 28, "atk": 6, "armor": 2}
		"MARKSMAN": return {"name": "Crucible Marksman", "hp": 13, "atk": 5, "armor": 1}
		"POWDER_BEARER": return {"name": "Powder-Bearer", "hp": 12, "atk": 4, "armor": 0}
		"ARC_ZEALOT": return {"name": "Arc Zealot", "hp": 15, "atk": 5, "armor": 1}
		"BOSS": return {"name": "Sanctum Warden", "hp": 68, "atk": 7, "armor": 3}
		_: return {"name": "Foundry Skirmisher", "hp": 12, "atk": 4, "armor": 1}

static func _populate_guards_and_overseer(ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var doc: Dictionary = ctx["doc"]
	var chap: int = int(ctx["chap"])
	var is_compact: bool = bool(ctx["is_compact"])
	var is_grand: bool = bool(ctx["is_grand"])
	var three_wings: bool = bool(ctx["three_wings"])
	var x_work_l: int = int(ctx["x_work_l"])
	var x_lock_l: int = int(ctx["x_lock_l"])
	var ix1: int = int(ctx["ix1"])
	var iy0: int = int(ctx["iy0"])
	var iy1: int = int(ctx["iy1"])
	var y_n_mid: int = int(ctx["y_n_mid"])
	var y_c_mid: int = int(ctx["y_c_mid"])
	var y_s_mid: int = int(ctx["y_s_mid"])
	var spawn_p: Vector2i = ctx["spawn_p"]
	var gate_p: Vector2i = ctx["gate_p"]
	var cx_n: int = int((ctx["chasm_cx_fn"] as Callable).call(y_n_mid))
	var cx_c: int = int((ctx["chasm_cx_fn"] as Callable).call(y_c_mid))
	var cx_s: int = int((ctx["chasm_cx_fn"] as Callable).call(y_s_mid))
	var occupied: Dictionary = ctx["occupied"]
	var add_prop: Callable = ctx["add_prop"]
	var mons: Array = doc["monsters"]

	var m_uid: int = 1
	var add_mon := func(arch: String, raw_pts: Array, nm: String = "", is_ov: bool = false, d_lo: int = 1, d_hi: int = 3) -> Dictionary:
		var clean_pts: Array = []
		for rp in raw_pts:
			var rpv: Vector2i = rp as Vector2i
			var sp_ok: Vector2i = _find_safe_guard_tile(doc, rpv, spawn_p, occupied if clean_pts.is_empty() else {})
			if sp_ok != Vector2i(-1, -1) and not clean_pts.has(sp_ok):
				clean_pts.append(sp_ok)
		if clean_pts.is_empty():
			return {}
		var origin: Vector2i = clean_pts[0] as Vector2i
		if clean_pts.size() == 1:
			var partner: Vector2i = _find_patrol_partner(doc, origin, 3, spawn_p)
			if partner != origin:
				clean_pts.append(partner)
		if d_lo == 1:
			occupied[origin] = true
		var st: Dictionary = _mon_stats(arch)
		var rec: Dictionary = {
			"id": "gen_m_%d" % m_uid,
			"name": nm if nm != "" else str(st["name"]),
			"archetype": arch,
			"pos": origin,
			"hp": int(st["hp"]) + (10 if is_ov and arch != "BOSS" else 0),
			"atk": int(st["atk"]) + (1 if is_ov else 0),
			"armor": int(st["armor"]) + (1 if is_ov and arch != "BOSS" else 0),
			"is_overseer": is_ov,
			"patrol_pts": clean_pts,
			"min_diff": d_lo,
			"max_diff": d_hi,
		}
		m_uid += 1
		mons.append(rec)
		# Guarantee ranged cover (Pillar 5)
		if arch in ["MARKSMAN", "ARC_ZEALOT"]:
			_ensure_ranged_cover(doc, origin, add_prop)
		return rec

	var archs: Array[String] = _chapter_archetypes(chap)

	# 1. Overseer VIP patrolling inside East Lockhouse (threads WINCH_GATE, brazier, climax obstacle & chandelier!)
	var ov_arch: String = "BOSS" if (chap == 6 and is_grand) else ("ARC_ZEALOT" if chap == 4 else ("FOUNDRY_BRUTE" if chap == 5 else "SHIELD_WARDEN"))
	var ov_x0: int = clampi(gate_p.x + 2, x_lock_l + 1, ix1 - 3)
	var ov_x1: int = clampi(gate_p.x + 4, ov_x0 + 1, ix1 - 2)
	var ov_y0: int = clampi(gate_p.y - 3, iy0 + 3, gate_p.y - 1)
	var ov_y1: int = clampi(gate_p.y + 3, gate_p.y + 1, iy1 - 2)
	var ov_pts: Array = [
		Vector2i(ov_x0, gate_p.y),
		Vector2i(ov_x0, ov_y0),
		Vector2i(ov_x1, ov_y0),
		Vector2i(ov_x1, ov_y1),
		Vector2i(ov_x0, ov_y1),
	]
	var ov_rec: Dictionary = add_mon.call(ov_arch, ov_pts, str(CHAPTER_OVERSEER_NAMES.get(chap, "Overseer")), true, 1, 3)
	ctx["overseer"] = ov_rec

	# 2. North Wing Patrol (near Drawbridge + Quench Basin)
	add_mon.call(archs[0], [
		Vector2i(maxi(x_work_l + 3, cx_n - 6), y_n_mid),
		Vector2i(cx_n - 3, y_n_mid),
		Vector2i(cx_n - 3, maxi(iy0 + 1, y_n_mid - 2)),
	], "North Wing Warden")

	# 3. South Wing Patrol (near Wood Bridge -> Bridge Collapse synergy!)
	add_mon.call(archs[4], [
		Vector2i(maxi(x_work_l + 3, cx_s - 6), y_s_mid),
		Vector2i(cx_s - 2, y_s_mid),
		Vector2i(cx_s - 2, mini(iy1 - 1, y_s_mid + 2)),
	], "South Wing Enforcer")

	# 4. Center Nave Mid Patrol (near central machinery & shuttle -> Double-Duty!)
	if three_wings:
		add_mon.call(archs[3], [
			Vector2i(clampi(x_work_l + 4, int(spawn_p.x) + 10, cx_c - 4), y_c_mid - 1),
			Vector2i(cx_c - 3, y_c_mid),
			Vector2i(cx_c - 3, y_c_mid + 2),
		], "Nave Sapper")

		# 5. Center Nave Ranged Guard (on z=1/z=2 with guaranteed cover)
		add_mon.call(archs[2], [
			Vector2i(cx_c - 5, y_c_mid + 2),
			Vector2i(cx_c - 8, y_c_mid + 2),
		], "Nave Marksman")

	# 6. East Lockhouse Flanking Guard (South Lockhouse / Shrine)
	add_mon.call(archs[1], [
		Vector2i(x_lock_l + 2, y_s_mid),
		Vector2i(mini(ix1 - 1, x_lock_l + 6), y_s_mid),
	], "Lockhouse Flanker")

	# 7. Open NE Gallery Sniper (z=3 with wide open south rim -> zero blind_elevated_gallery!)
	if bool(ctx["has_gallery"]):
		var gx0: int = int(ctx["gal_x0"])
		var gx1: int = int(ctx["gal_x1"])
		var gy1: int = int(ctx["gal_y1"])
		add_mon.call("ARC_ZEALOT" if chap in [4, 6] else "MARKSMAN", [
			Vector2i(gx0 + 1, gy1 - 1),
			Vector2i(maxi(gx0 + 1, gx1 - 1), gy1 - 1),
		], "Gallery Lookout")

	# 8. North-West Workfloor Patrol (fills West-North 8x8 sector, >= 9t from spawn)
	if not is_compact:
		add_mon.call("GOBLIN" if chap != 4 else "ARC_ZEALOT", [
			Vector2i(maxi(x_work_l + 2, int(spawn_p.x) + 9), y_n_mid - 1),
			Vector2i(maxi(x_work_l + 5, int(spawn_p.x) + 12), y_n_mid - 1),
		], "Intake Sentinel")

		# 9. South-West Workfloor Patrol
		add_mon.call("POWDER_BEARER", [
			Vector2i(maxi(x_work_l + 2, int(spawn_p.x) + 9), y_s_mid - 1),
			Vector2i(maxi(x_work_l + 5, int(spawn_p.x) + 12), y_s_mid + 1),
		], "Sump Runner")

	ctx["add_mon"] = add_mon

static func _find_safe_guard_tile(doc: Dictionary, anchor: Vector2i, spawn_p: Vector2i, occupied: Dictionary) -> Vector2i:
	for r in range(0, 5):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var p := anchor + Vector2i(dx, dy)
				if not _is_clear_spot(doc, p, occupied):
					continue
				if Vector2(p - spawn_p).length() < 9.0:
					continue
				return p
	return Vector2i(-1, -1)

static func _find_patrol_partner(doc: Dictionary, origin: Vector2i, dist: int, spawn_p: Vector2i = Vector2i(-99, -99)) -> Vector2i:
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for d in dirs:
		var best: Vector2i = origin
		for s in range(1, dist + 1):
			var q: Vector2i = origin + d * s
			if not _is_open_floor(doc, q) or (doc["wooden_bridges"] as Dictionary).has(q):
				break
			if absi(int(doc["elevation"].get(q, 1)) - int(doc["elevation"].get(origin, 1))) > 1:
				break
			if spawn_p.x >= 0 and Vector2(q - spawn_p).length() < 9.0:
				break
			best = q
		if best != origin:
			return best
	return origin

static func _ensure_ranged_cover(doc: Dictionary, pos: Vector2i, add_prop: Callable) -> void:
	for pr in doc["props"]:
		var pk: String = str((pr as Dictionary).get("prop_kind", ""))
		if pk in ["CRUMBLING_PILLAR", "BOULDER"]:
			var pp2: Vector2i = pr["pos"]
			if Vector2(pp2 - pos).length() <= 5.0 and Schema._has_wall_only_los(doc["walls"], pos, pp2):
				return
	for dp in (doc["doors"] as Dictionary).keys():
		if Vector2((dp as Vector2i) - pos).length() <= 4.5:
			return
	# Place a nearby cover pillar
	for off in [Vector2i(-2, 0), Vector2i(2, 0), Vector2i(0, 2), Vector2i(0, -2), Vector2i(-1, 1), Vector2i(1, 1)]:
		var cp: Vector2i = pos + off
		if _is_open_floor(doc, cp) and Schema._has_wall_only_los(doc["walls"], pos, cp):
			var placed: Vector2i = add_prop.call("CRUMBLING_PILLAR", cp, "Cover Pillar")
			if placed != Vector2i(-1, -1):
				return

static func _populate_traps_and_chandeliers(ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var doc: Dictionary = ctx["doc"]
	var chap: int = int(ctx["chap"])
	var mh: int = int(ctx["mh"])
	var x_work_l: int = int(ctx["x_work_l"])
	var x_lock_l: int = int(ctx["x_lock_l"])
	var iy0: int = int(ctx["iy0"])
	var iy1: int = int(ctx["iy1"])
	var ix1: int = int(ctx["ix1"])
	var y_c_mid: int = int(ctx["y_c_mid"])
	var y_s_mid: int = int(ctx["y_s_mid"])
	var three_wings: bool = bool(ctx["three_wings"])
	var traps: Array = doc["traps"]
	var chans: Array = doc["chandeliers"]
	var occupied: Dictionary = ctx["occupied"]

	# Build Diff-1 expanded patrol set for safe winch placement (>= 2.2t clearance!)
	var patrol_d1: Dictionary = {}
	for m0 in doc["monsters"]:
		if int((m0 as Dictionary).get("min_diff", 1)) <= 1:
			for st_p in Schema._expand_patrol_segment_tiles(m0):
				patrol_d1[st_p] = true

	var place_safe_chandelier := func(cid: String, drop_p: Vector2i) -> void:
		if not _is_open_floor(doc, drop_p):
			return
		# Verify drop 3x3 hits a Diff-1 patrol or prop/flammable
		var hits: bool = false
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var q := drop_p + Vector2i(dx, dy)
				if patrol_d1.has(q):
					hits = true
					break
			if hits:
				break
		if not hits:
			return
		# Search flanking radius 2..5 for a safe walkable winch tile (>= 2.3t from ALL Diff-1 patrol segments!)
		var best_w := Vector2i(-1, -1)
		var best_d: float = 999.0
		for dy in range(-5, 6):
			for dx in range(-5, 6):
				var wp := drop_p + Vector2i(dx, dy)
				var wd: float = Vector2(dx, dy).length()
				if wd < 2.0 or wd > 5.5 or not _is_clear_spot(doc, wp, occupied):
					continue
				if not Schema._has_wall_only_los(doc["walls"], wp, drop_p):
					continue
				var min_g: float = 999.0
				for pt in patrol_d1.keys():
					min_g = minf(min_g, Vector2(wp - (pt as Vector2i)).length())
				if min_g >= 2.3 and wd < best_d:
					best_d = wd
					best_w = wp
		if best_w != Vector2i(-1, -1):
			occupied[best_w] = true
			chans.append({
				"id": cid,
				"pos": drop_p,
				"winch_pos": best_w,
				"min_diff": 1,
				"max_diff": 3,
			})

	# Lockhouse Chandelier over Overseer patrol (feeds Overseer hazard hook #2!)
	var ov_raw: Dictionary = ctx.get("overseer", {})
	if not ov_raw.is_empty():
		var ov_ppts: Array = ov_raw.get("patrol_pts", [])
		for wp_o in ov_ppts:
			if chans.is_empty():
				place_safe_chandelier.call("gen_chan_lock", wp_o as Vector2i)
		if chans.is_empty():
			place_safe_chandelier.call("gen_chan_lock", ov_raw["pos"] as Vector2i)

	# Central Nave Chandelier (extra spectacle + synergy)
	if three_wings:
		for m0 in doc["monsters"]:
			if chans.size() >= 2:
				break
			if bool((m0 as Dictionary).get("is_overseer", false)):
				continue
			var mp0: Vector2i = m0["pos"]
			if mp0.x > x_work_l and mp0.x < x_lock_l and mp0.y >= int(ctx["y_div_n"]):
				place_safe_chandelier.call("gen_chan_nave", mp0)

	# Aimed Pressure-Plate Wall Jet Trap (fires into a guaranteed patrol/prop/oil tile -> zero misaligned_plate_jet!)
	# Crucial for Ch. I & III where it grants full +2 jump_hazard in Pillar 3 with zero anachronisms!
	var jet_kind: String = "WALL_GALE_VENT" if chap == 3 else "WALL_FLAME_JET"
	var sump_cx: int = int(ctx["sump_cx"])
	var jet_placed: bool = false
	for cand_x in range(x_work_l + 2, x_lock_l - 4):
		var noz := Vector2i(cand_x, mh - 2)
		if not (doc["walls"] as Dictionary).has(noz):
			continue
		if (doc["wall_hazards"] as Dictionary).has(noz):
			continue
		# Check if firing north hits a Diff-1 patrol or prop/oil
		var tr_test: Dictionary = {
			"pos": Vector2i(cand_x, iy1 - 2),
			"kind": "PRESSURE_PLATE",
			"nozzle_pos": noz,
			"jet_dir": Vector2i(0, -1),
			"jet_kind": jet_kind,
			"revealed": true,
			"min_diff": 1,
			"max_diff": 3,
		}
		var flam: Dictionary = {}
		for sk in (doc["surfaces"] as Dictionary).keys():
			if str(doc["surfaces"][sk]) == "OIL":
				flam[sk] = true
		var pset: Dictionary = {}
		for pr in doc["props"]:
			pset[pr["pos"]] = true
		if _is_clear_spot(doc, tr_test["pos"], occupied) and Schema._plate_jet_hits_target(doc, tr_test, patrol_d1, flam, pset):
			occupied[tr_test["pos"]] = true
			traps.append(tr_test)
			jet_placed = true
			break
	if not jet_placed:
		# Fallback: fire from east wall into Lockhouse patrol
		for cand_y in range(iy0 + 2, iy1 - 1):
			var noz_e := Vector2i(ix1 + 1, cand_y)
			var plate_e := Vector2i(ix1 - 1, cand_y)
			var tr_e: Dictionary = {
				"pos": plate_e,
				"kind": "PRESSURE_PLATE",
				"nozzle_pos": noz_e,
				"jet_dir": Vector2i(-1, 0),
				"jet_kind": jet_kind,
				"revealed": true,
				"min_diff": 1,
				"max_diff": 3,
			}
			var flam2: Dictionary = {}
			var pset2: Dictionary = {}
			for pr in doc["props"]:
				pset2[pr["pos"]] = true
			if _is_clear_spot(doc, plate_e, occupied) and Schema._plate_jet_hits_target(doc, tr_e, patrol_d1, flam2, pset2):
				occupied[plate_e] = true
				traps.append(tr_e)
				break

	# Suppress unused variable warnings
	var _unused_sc: int = sump_cx + y_c_mid + y_s_mid

static func _populate_difficulty_escalation(ctx: Dictionary, _rng: RandomNumberGenerator) -> void:
	var doc: Dictionary = ctx["doc"]
	var chap: int = int(ctx["chap"])
	var is_compact: bool = bool(ctx["is_compact"])
	var three_wings: bool = bool(ctx["three_wings"])
	var x_work_l: int = int(ctx["x_work_l"])
	var x_lock_l: int = int(ctx["x_lock_l"])
	var ix1: int = int(ctx["ix1"])
	var iy0: int = int(ctx["iy0"])
	var iy1: int = int(ctx["iy1"])
	var y_n_mid: int = int(ctx["y_n_mid"])
	var y_c_mid: int = int(ctx["y_c_mid"])
	var y_s_mid: int = int(ctx["y_s_mid"])
	var add_obs: Callable = ctx["add_obs"]
	var add_mon: Callable = ctx["add_mon"]
	var occupied: Dictionary = ctx["occupied"]

	# Extra Hard (min_diff=2) chapter-native obstacle (ensures o2 > o1!)
	var h_kind: String = "FLAME_VENT"
	match chap:
		1: h_kind = "SEAL_LOCK" if is_compact else "FLAME_VENT"
		2: h_kind = "FLAME_VENT"
		3: h_kind = "SEAL_LOCK"
		4: h_kind = "SHOCK_COIL"
		5: h_kind = "FORGE_PISTON"
		6: h_kind = "SHOCK_COIL"

	var h_pos: Vector2i = _find_near_clear(doc, Vector2i(x_work_l + 6, y_n_mid + 1), 3, occupied)
	if h_kind in ["FLAME_VENT", "SHOCK_COIL"]:
		if h_pos != Vector2i(-1, -1) and _lane_clear(doc, h_pos, Vector2i(1, 0), 3):
			add_obs.call(h_kind, h_pos, Vector2i(1, 0), 3, 3.2, 0.95, 2.0, 7, Vector2i(-1, -1), false, 2, 3)
		elif h_pos != Vector2i(-1, -1):
			add_obs.call("SEAL_LOCK", h_pos, Vector2i(0, 1), 1, 1.25, 1.25, 0.0, 0, Vector2i(-1, -1), false, 2, 3)
	elif h_pos != Vector2i(-1, -1):
		add_obs.call(h_kind, h_pos, Vector2i(0, 1), 1, 3.2 if h_kind == "FORGE_PISTON" else 1.25, 0.72 if h_kind == "FORGE_PISTON" else 1.25, 2.0, 14 if h_kind == "FORGE_PISTON" else 0, Vector2i(-1, -1), false, 2, 3)

	# Extra Apex (min_diff=3) chapter-native obstacle (ensures o3 > o2!)
	var a_kind: String = "FLAME_VENT"
	match chap:
		1: a_kind = "SEAL_LOCK" if is_compact else "FLAME_VENT"
		2: a_kind = "FLAME_VENT"
		3: a_kind = "CRUMBLING_SLAB"
		4: a_kind = "SHOCK_COIL"
		5: a_kind = "SAW_TRACK" if not is_compact else "FORGE_PISTON"
		6: a_kind = "FLAME_VENT"

	var a_pos: Vector2i = _find_near_clear(doc, Vector2i(x_lock_l + 3, y_s_mid - 1 if three_wings else iy1 - 2), 3, occupied)
	if a_kind in ["FLAME_VENT", "SHOCK_COIL", "SAW_TRACK"]:
		if a_pos != Vector2i(-1, -1) and _lane_clear(doc, a_pos, Vector2i(1, 0), 3):
			add_obs.call(a_kind, a_pos, Vector2i(1, 0), 3, 3.2, 1.0, 2.5, 8, Vector2i(-1, -1), false, 3, 3)
		elif a_pos != Vector2i(-1, -1):
			add_obs.call("SEAL_LOCK", a_pos, Vector2i(0, 1), 1, 1.25, 1.25, 0.0, 0, Vector2i(-1, -1), false, 3, 3)
	elif a_pos != Vector2i(-1, -1):
		var a_per: float = 5.5 if a_kind == "CRUMBLING_SLAB" else 3.1
		var a_act: float = 0.94 if a_kind == "CRUMBLING_SLAB" else 0.72
		add_obs.call(a_kind, a_pos, Vector2i(1, 0), 1, a_per, a_act, 2.5, 0 if a_kind == "CRUMBLING_SLAB" else 14, Vector2i(-1, -1), false, 3, 3)

	# Extra Hard (min_diff=2) tactical guard (ensures sig2 != sig1!)
	add_mon.call("SHIELD_WARDEN" if chap != 4 else "ARC_ZEALOT", [
		Vector2i(x_lock_l + 2, y_n_mid + 2),
		Vector2i(mini(ix1 - 1, x_lock_l + 5), y_n_mid + 2),
	], "Artificer Guard", false, 2, 3)

	# Extra Apex (min_diff=3) flanker (ensures sig3 != sig2!)
	add_mon.call("ARC_ZEALOT" if chap in [2, 4, 6] else "FOUNDRY_BRUTE", [
		Vector2i(x_lock_l + 2, clampi(y_c_mid + 4, iy0 + 2, iy1 - 1)),
		Vector2i(mini(ix1 - 1, x_lock_l + 5), clampi(y_c_mid + 4, iy0 + 2, iy1 - 1)),
	], "Apex Enforcer", false, 3, 3)

static func _ensure_guard_density_and_no_dead_sectors(ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var doc: Dictionary = ctx["doc"]
	var mw: int = int(doc["map_w"])
	var mh: int = int(doc["map_h"])
	var walls: Dictionary = doc["walls"]
	var chasms: Dictionary = doc["chasms"]
	var spawn_p: Vector2i = ctx["spawn_p"]
	var chap: int = int(ctx["chap"])
	var add_mon: Callable = ctx["add_mon"]
	var wall_hazards: Dictionary = doc["wall_hazards"]
	var archs: Array[String] = _chapter_archetypes(chap)

	# Compute playable tile count and per-8x8-sector counts (mirrors MapSchema.score_map lines 3628-3672)
	var playable: int = 0
	var sec_tiles: Dictionary = {}
	for y in range(2, mh - 2):
		for x in range(2, mw - 2):
			var p := Vector2i(x, y)
			if not walls.has(p) and not chasms.has(p):
				playable += 1
				var sk := Vector2i(int(x / 8), int(y / 8))
				if not sec_tiles.has(sk):
					sec_tiles[sk] = []
				(sec_tiles[sk] as Array).append(p)

	# Mark currently active sectors
	var active_sec: Dictionary = {}
	var mark := func(pt: Vector2i) -> void:
		active_sec[Vector2i(int(pt.x / 8), int(pt.y / 8))] = true
	mark.call(spawn_p)
	mark.call(doc["stairs_pos"])
	var ep: Vector2i = doc.get("entry_pos", Vector2i(-1, -1))
	if ep.x >= 0:
		mark.call(ep)
	for m0 in doc["monsters"]:
		for seg in Schema._expand_patrol_segment_tiles(m0):
			mark.call(seg)
	for ob0 in doc["obstacles"]:
		for lpt in Schema._trace_obs_lane_static(doc, ob0):
			mark.call(lpt)
	for pr0 in doc["props"]:
		if str((pr0 as Dictionary).get("prop_kind", "")) == "SHRINE":
			mark.call(pr0["pos"])
	for tr0 in doc["traps"]:
		mark.call(tr0["pos"])
	for ch0 in doc["chandeliers"]:
		mark.call(ch0["pos"])
		mark.call(ch0["winch_pos"])
	for wh_k in wall_hazards.keys():
		mark.call(wh_k as Vector2i)

	# Activate any dead 8x8 sector (>= 10 playable tiles) with a safe patrolling guard or perimeter wall hazard
	var dead_keys: Array = []
	for sk in sec_tiles.keys():
		if (sec_tiles[sk] as Array).size() >= 10 and not active_sec.has(sk):
			dead_keys.append(sk)

	var extra_i: int = 0
	for sk_raw in dead_keys:
		var sk: Vector2i = sk_raw as Vector2i
		var tiles: Array = sec_tiles[sk]
		# Pick tile furthest from spawn inside this sector
		var pick: Vector2i = Vector2i(-1, -1)
		var best_d: float = -1.0
		for t_raw in tiles:
			var tv: Vector2i = t_raw as Vector2i
			var d_s: float = Vector2(tv - spawn_p).length()
			if d_s >= 9.0 and _is_clear_spot(doc, tv, ctx["occupied"]) and d_s > best_d:
				best_d = d_s
				pick = tv
		if pick != Vector2i(-1, -1):
			var arch: String = archs[(extra_i + rng.randi()) % archs.size()]
			# Avoid placing ranged on an unknown z>=3 spot that could be blind
			if int(doc["elevation"].get(pick, 1)) >= 3 and arch in ["MARKSMAN", "ARC_ZEALOT"]:
				arch = "SHIELD_WARDEN"
			var rec: Dictionary = add_mon.call(arch, [pick], "Sector Patrol")
			if not rec.is_empty():
				active_sec[sk] = true
				extra_i += 1
				continue
		# Otherwise place a clean perimeter wall hazard if sector is right near spawn (< 9t)
		var spawn_e: int = int(doc["elevation"].get(spawn_p, 1))
		var wh_added: bool = false
		for t_raw in tiles:
			var tv: Vector2i = t_raw as Vector2i
			if tv == spawn_p or (int(doc["elevation"].get(tv, 1)) >= spawn_e and absi(tv.x - spawn_p.x) < 4):
				continue
			if tv.y == 2 and walls.has(Vector2i(tv.x, 1)) and not wall_hazards.has(Vector2i(tv.x, 1)):
				var wk: String = "WATER_GRATE" if chap in [1, 3, 4] else "OIL_PIPE"
				var wp_h := Vector2i(tv.x, 1)
				walls[wp_h] = wk
				wall_hazards[wp_h] = {"kind": wk, "flow_dir": Vector2i(0, 1)}
				active_sec[sk] = true
				wh_added = true
				break
			elif tv.y == mh - 3 and walls.has(Vector2i(tv.x, mh - 2)) and not wall_hazards.has(Vector2i(tv.x, mh - 2)):
				var wk2: String = "WATER_GRATE" if chap in [1, 3, 4] else "OIL_PIPE"
				var wp_h2 := Vector2i(tv.x, mh - 2)
				walls[wp_h2] = wk2
				wall_hazards[wp_h2] = {"kind": wk2, "flow_dir": Vector2i(0, -1)}
				active_sec[sk] = true
				wh_added = true
				break
		if not wh_added and not tiles.is_empty():
			# Try an adjacent interior wall (e.g. north/south wing divider)
			for t_raw in tiles:
				var tv: Vector2i = t_raw as Vector2i
				var wn := tv + Vector2i(0, -1)
				if walls.has(wn) and str(walls[wn]) == "SOLID_STONE" and not wall_hazards.has(wn) and Vector2i(int(wn.x / 8), int(wn.y / 8)) == sk:
					walls[wn] = "WATER_GRATE"
					wall_hazards[wn] = {"kind": "WATER_GRATE", "flow_dir": Vector2i(0, 1)}
					active_sec[sk] = true
					break

	# Enforce Grand-map encounter density guardrail: playable_tiles / std_guards <= 105.0 (rubric cap 115.0)
	if playable >= 550:
		var std_cnt: int = 0
		for m0 in doc["monsters"]:
			if int((m0 as Dictionary).get("min_diff", 1)) <= 1:
				std_cnt += 1
		var needed: int = int(ceil(float(playable) / 102.0)) - std_cnt
		var guard_tries: int = 0
		while needed > 0 and guard_tries < 60:
			guard_tries += 1
			var rx: int = rng.randi_range(int(ctx["x_work_l"]) + 1, mw - 4)
			var ry: int = rng.randi_range(3, mh - 4)
			var rp := Vector2i(rx, ry)
			if not _is_clear_spot(doc, rp, ctx["occupied"]):
				continue
			if Vector2(rp - spawn_p).length() < 9.5:
				continue
			if int(doc["elevation"].get(rp, 1)) >= 3:
				continue
			var arch2: String = archs[guard_tries % archs.size()]
			var rec2: Dictionary = add_mon.call(arch2, [rp], "Wing Garrison")
			if not rec2.is_empty():
				needed -= 1

static func _populate_scenic_and_dressing(ctx: Dictionary, rng: RandomNumberGenerator) -> void:
	var doc: Dictionary = ctx["doc"]
	var chap: int = int(ctx["chap"])
	var mw: int = int(ctx["mw"])
	var mh: int = int(ctx["mh"])
	var ix0: int = int(ctx["ix0"])
	var ix1: int = int(ctx["ix1"])
	var iy0: int = int(ctx["iy0"])
	var iy1: int = int(ctx["iy1"])
	var ih: int = iy1 - iy0 + 1
	var x_work_l: int = int(ctx["x_work_l"])
	var x_lock_l: int = int(ctx["x_lock_l"])
	var y_div_n: int = int(ctx["y_div_n"])
	var y_div_s: int = int(ctx["y_div_s"])
	var y_n_mid: int = int(ctx["y_n_mid"])
	var y_c_mid: int = int(ctx["y_c_mid"])
	var y_s_mid: int = int(ctx["y_s_mid"])
	var three_wings: bool = bool(ctx["three_wings"])
	var spawn_p: Vector2i = ctx["spawn_p"]
	var exit_p: Vector2i = ctx["exit_p"]
	var basin_cx: int = int(ctx["basin_cx"])
	var basin_y0: int = int(ctx["basin_y0"])
	var cx_n: int = int((ctx["chasm_cx_fn"] as Callable).call(y_n_mid))
	var cx_c: int = int((ctx["chasm_cx_fn"] as Callable).call(y_c_mid))

	# 1. Chapter-Native Scenic Landmarks (ROSE_WINDOW ONLY in Ch. I-IV, NEVER Ch. V-VI!)
	var sl: Array = doc["scenic_landmarks"]
	var add_sl := func(kind: String, pos: Vector2i, dir_v: Vector2i = Vector2i(0, 1), ckind: String = "GOLD", axis: String = "Z", sc_f: float = 1.0, length_v: int = -1) -> void:
		var rec: Dictionary = {
			"kind": kind,
			"pos": pos,
			"dir": dir_v,
			"color_kind": ckind,
			"axis": axis,
			"scale": sc_f,
		}
		if length_v > 0:
			rec["length"] = length_v
		sl.append(rec)

	if chap <= 4:
		var rose_col: String = "GOLD"
		if chap == 2: rose_col = "CRIMSON"
		elif chap in [3, 4]: rose_col = "SAPPHIRE"
		add_sl.call("ROSE_WINDOW", Vector2i(clampi(x_work_l + 3, ix0 + 2, ix1 - 2), 1), Vector2i(0, 1), rose_col, "Z", 1.0)
		add_sl.call("ROSE_WINDOW", Vector2i(clampi(x_lock_l + 3, ix0 + 2, ix1 - 2), 1), Vector2i(0, 1), rose_col, "Z", 1.0)
		add_sl.call("WARRIOR_STATUE", Vector2i(ix0 + 1, clampi(spawn_p.y + 2, iy0, iy1)), Vector2i(1, 0), "GOLD", "X", 1.0)
		add_sl.call("WARRIOR_STATUE", Vector2i(x_lock_l + 1, clampi(y_c_mid - 2, iy0, iy1)), Vector2i(1, 0), "GOLD", "X", 1.0)
		if chap == 2:
			add_sl.call("MOLTEN_CASCADE", Vector2i(cx_c, iy0 + 1), Vector2i(0, 1), "GOLD", "Z", 1.0)
		else:
			add_sl.call("SCENIC_WATERFALL", Vector2i(cx_c, iy0 + 1), Vector2i(0, 1), "SAPPHIRE", "Z", 1.0)
		if chap in [1, 3]:
			add_sl.call("FOUNDRY_WHEEL", Vector2i(basin_cx + 2, iy0), Vector2i(0, 1), "GOLD", "Z", 1.0)
			add_sl.call("SPILLWAY_GUTTER", Vector2i(basin_cx, iy0), Vector2i(0, 1), "SAPPHIRE", "Z", 1.0, 4)
		elif chap == 4:
			add_sl.call("SCENIC_WATERFALL", Vector2i(cx_n, y_div_n), Vector2i(0, 1), "SAPPHIRE", "Z", 1.0)
	else:
		# Ch. V-VI: Heavy War-Foundry & Convergence Landmarks (ZERO ROSE_WINDOW!)
		add_sl.call("BLAST_FURNACE", Vector2i(clampi(x_work_l + 3, ix0 + 2, ix1 - 2), 1), Vector2i(0, 1), "GOLD", "Z", 1.0)
		add_sl.call("BELLOWS_RIG", Vector2i(clampi(x_work_l + 5, ix0 + 2, ix1 - 2), 1), Vector2i(-1, 0), "GOLD", "Z", 1.0)
		add_sl.call("BLAST_FURNACE", Vector2i(clampi(x_lock_l + 3, ix0 + 2, ix1 - 2), 1), Vector2i(0, 1), "GOLD", "Z", 1.0)
		add_sl.call("CASTING_BED", Vector2i(clampi(x_work_l + 3, ix0 + 2, ix1 - 2), iy0 + 1), Vector2i(0, 1), "GOLD", "Z", 1.0)
		add_sl.call("COLOSSUS_MOLD", Vector2i(clampi(x_work_l + 8, ix0 + 2, cx_c - 3), (y_div_n + 1) if three_wings else iy0 + 1), Vector2i(0, 1), "GOLD", "Z", 1.0)
		add_sl.call("GANTRY_CRANE", Vector2i(clampi(x_lock_l + 4, ix0 + 2, ix1 - 2), y_c_mid), Vector2i(1, 0), "GOLD", "X", 1.0)
		add_sl.call("ORE_RAIL", Vector2i(ix0 + 1, iy0 + 1), Vector2i(1, 0), "CART", "X", 1.0)
		add_sl.call("ORE_RAIL", Vector2i(ix0 + 3, iy0 + 1), Vector2i(1, 0), "GOLD", "X", 1.0)
		add_sl.call("INGOT_STACK", Vector2i(ix1 - 1, iy1 - 2), Vector2i(-1, 0), "GOLD", "Z", 1.0)
		add_sl.call("MOLTEN_CASCADE", Vector2i(cx_c, iy0 + 1), Vector2i(0, 1), "GOLD", "Z", 1.0)
		add_sl.call("FOUNDRY_WHEEL", Vector2i(basin_cx + 2, iy0), Vector2i(0, 1), "GOLD", "Z", 1.0)
		add_sl.call("SCENIC_WATERFALL", Vector2i(basin_cx, iy0), Vector2i(0, 1), "SAPPHIRE", "Z", 1.0)

	# 2. Axial Carpets / Metal Deck Plates (>= 10 tiles for Pillar 1 + Pillar 10)
	var carpets: Dictionary = doc["carpets"]
	var occ_terrain: Dictionary = {}
	for k in (doc["ramps"] as Dictionary).keys(): occ_terrain[k] = true
	for k in (doc["doors"] as Dictionary).keys(): occ_terrain[k] = true
	for k in (doc["weak_ledges"] as Dictionary).keys(): occ_terrain[k] = true
	for k in (doc["floor_grates"] as Dictionary).keys(): occ_terrain[k] = true
	for k in (doc["wooden_bridges"] as Dictionary).keys(): occ_terrain[k] = true
	for x in range(x_work_l + 2, mini(cx_n - 2, x_work_l + 9)):
		var cp_n := Vector2i(x, y_n_mid - 1)
		if _is_open_floor(doc, cp_n) and not occ_terrain.has(cp_n):
			carpets[cp_n] = true
	if three_wings:
		for x in range(x_work_l + 2, mini(cx_c - 3, x_work_l + 10)):
			var cp_c := Vector2i(x, y_c_mid - 2)
			if _is_open_floor(doc, cp_c) and not occ_terrain.has(cp_c):
				carpets[cp_c] = true
	for x in range(x_lock_l + 2, mini(ix1 - 1, x_lock_l + 7)):
		var cp_e := Vector2i(x, y_c_mid)
		if _is_open_floor(doc, cp_e) and not occ_terrain.has(cp_e):
			carpets[cp_e] = true

	# 3. Dual-Temperature Clerestory Light Shafts (>= 6 shafts, cool + warm -> full 2/2 Pillar 10!)
	var clere: Array = doc["clerestory_spots"]
	var cl_pts: Array = [
		{"pos": spawn_p, "color": COOL_CLERE},
		{"pos": Vector2i(basin_cx, basin_y0), "color": SLATE_CLERE},
		{"pos": Vector2i(cx_c, y_c_mid), "color": EMBER_CLERE if chap in [2, 5, 6] else COOL_CLERE},
		{"pos": Vector2i(clampi(x_work_l + 5, ix0 + 2, cx_c - 3), y_c_mid), "color": WARM_CLERE},
		{"pos": Vector2i(clampi(x_work_l + 5, ix0 + 2, cx_c - 3), y_s_mid), "color": EMBER_CLERE},
		{"pos": exit_p, "color": WARM_CLERE},
	]
	if bool(ctx["has_gallery"]):
		cl_pts.append({"pos": Vector2i(int(ctx["gal_x0"]) + 2, int(ctx["gal_y0"]) + 1), "color": COOL_CLERE})
	for cp_d in cl_pts:
		clere.append(cp_d)

	# 4. Contextual Floor Scars (>= 6)
	var scars: Array = doc["floor_scars"]
	var scar_kinds: Array[String] = ["SCORCH", "RUBBLE", "BONES"]
	for i in range(8):
		var sx: int = rng.randi_range(ix0 + 1, ix1 - 1)
		var sy: int = rng.randi_range(iy0 + 1, iy1 - 1)
		var sp_s := Vector2i(sx, sy)
		if _is_open_floor(doc, sp_s):
			scars.append({"pos": sp_s, "kind": scar_kinds[i % scar_kinds.size()]})

	# 5. Perimeter Decor Props (>= 6)
	var decor: Array = doc["decor_props"]
	var dec_kinds: Array[String] = ["CRATE_STACK", "SUPPLY_BARRELS", "WEAPON_RACK", "ORE_CART"]
	var dec_candidates: Array[Vector2i] = [
		Vector2i(ix0, iy0 + 1),
		Vector2i(ix0, iy1 - 1),
		Vector2i(x_work_l + 1, iy0),
		Vector2i(x_work_l + 1, iy1),
		Vector2i(ix1, iy0 + 1),
		Vector2i(ix1, iy1 - 1),
		Vector2i(x_lock_l + 1, iy0),
		Vector2i(x_lock_l + 1, iy1),
	]
	for di in range(dec_candidates.size()):
		var dp: Vector2i = dec_candidates[di]
		if _is_open_floor(doc, dp) and not (doc["doors"] as Dictionary).has(dp):
			var ox: float = -6.0 if dp.x <= x_work_l + 1 else 6.0
			var oy: float = 2.0 if dp.y < int(mh / 2) else 4.0
			decor.append({"pos": dp, "kind": dec_kinds[di % dec_kinds.size()], "offset": Vector2(ox, oy)})

	# 6. Named Room Meta Wings (>= 4 for Pillar 9 & Pillar 10!)
	var wnames: Array = CHAPTER_WING_NAMES.get(chap, ["Intake", "North Wing", "Center Nave", "South Wing", "Lockhouse"])
	var rmeta: Array = doc["room_meta"]
	rmeta.append({"name": str(wnames[0]), "rect": Rect2i(ix0, iy0, x_work_l - ix0, ih)})
	if three_wings:
		rmeta.append({"name": str(wnames[1]), "rect": Rect2i(x_work_l + 1, iy0, cx_n - x_work_l - 2, y_div_n - iy0)})
		rmeta.append({"name": str(wnames[2]), "rect": Rect2i(x_work_l + 1, y_div_n + 1, cx_c - x_work_l - 2, y_div_s - y_div_n - 1)})
		rmeta.append({"name": str(wnames[3]), "rect": Rect2i(x_work_l + 1, y_div_s + 1, cx_c - x_work_l - 2, iy1 - y_div_s)})
	else:
		rmeta.append({"name": str(wnames[1]), "rect": Rect2i(x_work_l + 1, iy0, cx_n - x_work_l - 2, y_div_n - iy0)})
		rmeta.append({"name": str(wnames[3]), "rect": Rect2i(x_work_l + 1, y_div_n + 1, cx_c - x_work_l - 2, iy1 - y_div_n)})
	rmeta.append({"name": str(wnames[4]), "rect": Rect2i(x_lock_l + 1, iy0, ix1 - x_lock_l, ih)})

	# 7. Grounded Accident Challenges (2-3 per chapter matching actual entities)
	var chals: Array = doc["accident_challenges"]
	if not (doc["chandeliers"] as Array).is_empty():
		chals.append({"id": "chandelier_kill", "title": "Lights Out", "desc": "Drop a hanging chandelier onto a patrolling guard or the Overseer", "reward_slag": 60, "done": false})
	if not (doc["wooden_bridges"] as Dictionary).is_empty():
		chals.append({"id": "bridge_kill", "title": "Timber!", "desc": "Collapse the southern timber bridge beneath a guard or knock one into the abyss", "reward_slag": 60, "done": false})
	match chap:
		2:
			chals.append({"id": "oil_ignite", "title": "Flash Point", "desc": "Ignite pitch-oil or methane vapor with a purge vent to eliminate a guard", "reward_slag": 65, "done": false})
		3:
			chals.append({"id": "quench_drop", "title": "Acid Bath", "desc": "Shove an armored guard into the sunken vitriol etching vat or abyssal sluice", "reward_slag": 65, "done": false})
		4:
			chals.append({"id": "prism_shock", "title": "Refracted Arc", "desc": "Conduct a Shock Coil surge across the flooded mirror basin or deflect via Prism", "reward_slag": 70, "done": false})
		5, 6:
			chals.append({"id": "piston_crush", "title": "Forge Stamped", "desc": "Crush a foe beneath a 3-beat Obsidian Forge Drop-Hammer or rail saw", "reward_slag": 75, "done": false})
	if chals.size() < 2:
		chals.append({"id": "domino_kill", "title": "Domino Effect", "desc": "Topple paired crumbling pillars to flatten a patrolling foe", "reward_slag": 55, "done": false})
	var _unused_mw: int = mw
