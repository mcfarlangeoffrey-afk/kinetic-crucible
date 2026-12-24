extends RefCounted
class_name AudioCue

## Data-driven multi-layer audio cue descriptor for Kinetic Crucible (Godot 4.7).
## Keeps logical gameplay events decoupled from raw WAV/OGG asset keys so
## layers, shuffle-bag variants, micro-delays, RTPC curves, bus routing,
## priorities, cooldowns, and graceful fallbacks live in one declarative table.

var id: String = ""
var bus: StringName = &"World_SFX"
var priority: int = 50 # 0..100 (higher wins voice stealing)
var cooldown_ms: int = 55
var max_instances: int = 4
var cull_radius_px: float = 1150.0
var occludable: bool = true
var spatial_default: bool = false
var tail_family: String = "" # "", "blast", "steel", "horn", "early" (pre-baked convolution tail)
var tail_gain_db: float = 0.0
var layers: Array[Dictionary] = []

static func make_layer(
	variants: Array[String],
	gain_db: float = -6.0,
	delay_ms: float = 0.0,
	pitch_lo: float = 0.94,
	pitch_hi: float = 1.06,
	jitter_db: float = 0.6,
	rtpc_gain_db: float = 0.0,
	rtpc_pitch: float = 0.0,
	min_intensity: float = 0.0,
	fallback_variants: Array[String] = [],
	bus_override: StringName = &"",
	focus_exempt: bool = false
) -> Dictionary:
	return {
		"variants": variants,
		"fallback_variants": fallback_variants,
		"gain_db": gain_db,
		"delay_ms": delay_ms,
		"pitch_lo": pitch_lo,
		"pitch_hi": pitch_hi,
		"jitter_db": jitter_db,
		"rtpc_gain_db": rtpc_gain_db,
		"rtpc_pitch": rtpc_pitch,
		"min_intensity": min_intensity,
		"bus_override": bus_override,
		"focus_exempt": focus_exempt,
	}

static func make_cue(
	cue_id: String,
	cue_bus: StringName,
	cue_priority: int,
	cue_cooldown_ms: int,
	cue_max_instances: int,
	cue_cull_radius_px: float,
	cue_occludable: bool,
	cue_spatial_default: bool,
	cue_layers: Array[Dictionary]
) -> AudioCue:
	var c: AudioCue = new()
	c.id = cue_id
	c.bus = cue_bus
	c.priority = clampi(cue_priority, 0, 100)
	c.cooldown_ms = maxi(0, cue_cooldown_ms)
	c.max_instances = maxi(1, cue_max_instances)
	c.cull_radius_px = maxf(0.0, cue_cull_radius_px)
	c.occludable = cue_occludable
	c.spatial_default = cue_spatial_default
	c.layers = cue_layers
	return c

static func _str_arr(items: Array) -> Array[String]:
	var out: Array[String] = []
	for it in items:
		out.append(str(it))
	return out

static func _seq(prefix: String, count: int, start_idx: int = 0) -> Array[String]:
	var out: Array[String] = []
	for i in range(start_idx, start_idx + count):
		out.append("%s_%d" % [prefix, i])
	return out

static func _add_simple(
	lib: Dictionary,
	cue_id: String,
	cue_bus: StringName,
	cue_priority: int,
	cd_ms: int,
	variants: Array[String],
	gain_db: float = -6.0,
	pitch_lo: float = 0.94,
	pitch_hi: float = 1.06,
	spatial_default: bool = true,
	occludable: bool = true,
	max_inst: int = 4,
	cull_r: float = 1150.0,
	fallback: Array[String] = [],
	rtpc_gain_db: float = 0.0,
	rtpc_pitch: float = 0.0,
	jitter_db: float = 0.6,
	focus_exempt: bool = false
) -> void:
	var lyrs: Array[Dictionary] = [
		make_layer(
			variants, gain_db, 0.0, pitch_lo, pitch_hi, jitter_db,
			rtpc_gain_db, rtpc_pitch, 0.0, fallback, &"", focus_exempt
		)
	]
	lib[cue_id] = make_cue(
		cue_id, cue_bus, cue_priority, cd_ms, max_inst, cull_r, occludable, spatial_default, lyrs
	)

static func _set_tail(lib: Dictionary, cue_id: String, family: String, gain_db: float = 0.0) -> void:
	if lib.has(cue_id):
		var c: AudioCue = lib[cue_id] as AudioCue
		if c != null:
			c.tail_family = family
			c.tail_gain_db = gain_db

static func build_default_library() -> Dictionary:
	var lib: Dictionary = {}

	# ------------------------------------------------------------------
	# 1. Locomotion, Footsteps & Hero Gear Foley
	# ------------------------------------------------------------------
	var fb_step: Array[String] = ["step", "step_1", "step_2", "step_3", "step_4"]
	var v_step: Array[String] = ["step", "step_1", "step_2", "step_3", "step_4", "step_5", "step_6"]
	_add_simple(lib, "step", &"Foley", 28, 55, v_step, -10.5, 0.91, 1.09, true, false, 4, 900.0, fb_step, 3.0, 0.06, 0.8)
	_add_simple(lib, "step_stone", &"Foley", 28, 55, v_step, -10.5, 0.91, 1.09, true, false, 4, 900.0, fb_step, 3.0, 0.06, 0.8)
	_add_simple(lib, "step_wood", &"Foley", 28, 55, _seq("step_wood", 6), -10.5, 0.92, 1.08, true, false, 4, 900.0, _seq("step_wood", 4), 3.0, 0.06, 0.8)
	_add_simple(lib, "step_ice", &"Foley", 28, 55, _seq("step_ice", 5), -11.0, 0.92, 1.08, true, false, 4, 900.0, _seq("step_ice", 3), 2.8, 0.06, 0.8)
	lib["step_metal"] = make_cue("step_metal", &"Foley", 30, 58, 4, 950.0, false, true, [
		make_layer(_seq("step_metal", 6), -11.5, 0.0, 0.93, 1.07, 0.7, 2.8, 0.05, 0.0, _seq("step_metal", 4)),
		make_layer(_seq("gear_plate", 4), -22.0, 4.0, 0.95, 1.06, 0.5, 2.0, 0.03, 0.45, []),
	])
	lib["step_grate"] = make_cue("step_grate", &"Foley", 30, 58, 4, 950.0, false, true, [
		make_layer(_seq("step_grate", 6), -11.0, 0.0, 0.92, 1.08, 0.7, 2.8, 0.05, 0.0, _seq("step_metal", 4)),
		make_layer(_seq("gear_plate", 4), -20.5, 5.0, 0.94, 1.08, 0.5, 2.0, 0.04, 0.40, []),
	])
	lib["step_water"] = make_cue("step_water", &"Foley", 32, 60, 4, 950.0, false, true, [
		make_layer(_seq("step_water", 6), -10.0, 0.0, 0.91, 1.09, 0.8, 3.2, 0.08, 0.0, _seq("splash", 4)),
		make_layer(_seq("splash", 4), -19.5, 14.0, 0.92, 1.10, 0.6, 2.4, 0.05, 0.40, []),
	])
	lib["step_oil"] = make_cue("step_oil", &"Foley", 30, 62, 4, 900.0, false, true, [
		make_layer(_seq("step_oil", 4), -11.0, 0.0, 0.90, 1.08, 0.8, 2.8, 0.06, 0.0, ["oil", "oil_1"]),
		make_layer(["oil", "oil_1"], -18.5, 10.0, 0.90, 1.06, 0.5, 2.0, 0.04, 0.35, []),
	])
	lib["step_rubble"] = make_cue("step_rubble", &"Foley", 30, 58, 4, 900.0, false, true, [
		make_layer(_seq("step_rubble", 4), -10.5, 0.0, 0.90, 1.09, 0.8, 3.0, 0.06, 0.0, fb_step),
		make_layer(_seq("scatter_stone_chips", 4), -20.5, 10.0, 0.92, 1.08, 0.6, 2.2, 0.04, 0.40, []),
	])
	_add_simple(lib, "step_brute", &"Foley", 44, 180, _seq("step_brute", 4), -8.5, 0.88, 1.02, true, true, 3, 1050.0, ["domino", "roll"], 2.5, -0.04, 0.7)

	_add_simple(lib, "gear_plate", &"Foley", 20, 75, _seq("gear_plate", 4), -16.5, 0.94, 1.06, true, false, 2, 700.0, [], 3.5, 0.05, 0.6)
	_add_simple(lib, "gear_cloth", &"Foley", 18, 75, _seq("gear_cloth", 4), -18.0, 0.94, 1.08, true, false, 2, 650.0, [], 3.0, 0.06, 0.6)
	_add_simple(lib, "gear_vials", &"Foley", 20, 80, _seq("gear_vials", 4), -17.5, 0.95, 1.07, true, false, 2, 700.0, [], 3.2, 0.05, 0.6)
	_add_simple(lib, "gear_silk", &"Foley", 18, 80, _seq("gear_silk", 4), -18.5, 0.95, 1.08, true, false, 2, 650.0, [], 3.0, 0.06, 0.6)

	_add_simple(lib, "jump_takeoff", &"Foley", 38, 90, _seq("jump_takeoff", 3), -9.5, 0.94, 1.07, true, false, 2, 850.0, ["dash"], 2.0, 0.05, 0.6)
	_add_simple(lib, "land_soft", &"Foley", 36, 80, _seq("land_soft", 3), -10.5, 0.93, 1.07, true, false, 3, 900.0, ["step", "step_1"], 3.0, 0.04, 0.6)
	_add_simple(lib, "land_heavy", &"Foley", 52, 95, _seq("land_heavy", 3), -7.0, 0.88, 1.02, true, false, 3, 1100.0, ["roll", "domino"], 3.5, -0.05, 0.6)
	_add_simple(lib, "land_stone", &"Foley", 42, 80, _seq("land_stone", 3), -8.5, 0.92, 1.06, true, false, 3, 950.0, ["step", "step_2"], 3.2, 0.0, 0.6)
	_add_simple(lib, "land_wood", &"Foley", 42, 80, _seq("land_wood", 3), -8.5, 0.92, 1.06, true, false, 3, 950.0, ["step_wood_0", "step_wood_1"], 3.2, 0.0, 0.6)
	_add_simple(lib, "land_water", &"Foley", 44, 85, _seq("land_water", 3), -7.5, 0.91, 1.07, true, false, 3, 1000.0, ["splash_0", "splash_1"], 3.5, 0.02, 0.7)
	_add_simple(lib, "land_grate", &"Foley", 48, 78, _seq("land_grate", 3), -7.5, 0.92, 1.06, true, false, 3, 1050.0, ["iron_land", "iron_land_1", "iron_land_2"], 3.0, -0.02, 0.6)
	_add_simple(lib, "sprint_skid", &"Foley", 34, 120, _seq("sprint_skid", 3), -11.0, 0.92, 1.08, true, false, 2, 850.0, ["step_ice_0"], 2.5, 0.05, 0.6)
	_add_simple(lib, "iron_land", &"Foley", 48, 75, ["iron_land", "iron_land_1", "iron_land_2"], -7.5, 0.93, 1.06, true, true, 3, 1000.0, [], 2.5, -0.03, 0.6)
	_add_simple(lib, "dash", &"Foley", 50, 85, ["dash"], -8.0, 0.94, 1.07, false, false, 2, 950.0)
	_add_simple(lib, "roll", &"World_SFX", 45, 75, ["roll"], -7.5, 0.92, 1.06, true, true, 3, 1100.0)

	# ------------------------------------------------------------------
	# 2. Weapon Whooshes (Independent of Hit-Confirm Cooldowns!)
	# ------------------------------------------------------------------
	var fb_slash: Array[String] = ["slash", "slash_1", "slash_2", "slash_3"]
	_add_simple(lib, "slash", &"Hero_Combat", 74, 55, fb_slash, -6.5, 0.91, 1.09, true, false, 4, 1050.0)
	_add_simple(lib, "whoosh_maul", &"Hero_Combat", 76, 55, _seq("whoosh_maul", 4), -3.5, 0.92, 1.06, true, false, 3, 1050.0, fb_slash, 2.5, -0.05, 0.6)
	_add_simple(lib, "whoosh_dirk", &"Hero_Combat", 74, 42, _seq("whoosh_dirk", 4), -4.5, 0.95, 1.10, true, false, 4, 950.0, fb_slash, 2.0, 0.06, 0.5)
	_add_simple(lib, "whoosh_bellows", &"Hero_Combat", 74, 55, _seq("whoosh_bellows", 4), -4.0, 0.92, 1.07, true, false, 3, 1000.0, fb_slash, 2.5, 0.02, 0.6)
	_add_simple(lib, "whoosh_staff", &"Hero_Combat", 74, 50, _seq("whoosh_staff", 4), -4.0, 0.94, 1.08, true, false, 3, 1000.0, fb_slash, 2.2, 0.04, 0.5)

	# ------------------------------------------------------------------
	# 3. Material Hits, Weapon Bodies & 24-Cell Weapon x Material Matrix
	# ------------------------------------------------------------------
	var mat_defs: Dictionary = {
		"flesh": {"v": _seq("hit_flesh", 6), "fb": _str_arr(["hurt", "crit"]), "g": -4.8, "plo": 0.92, "phi": 1.05},
		"armor": {"v": _seq("hit_armor", 6), "fb": _str_arr(["shield_block", "parry_0"]), "g": -4.4, "plo": 0.95, "phi": 1.07},
		"wood": {"v": _seq("hit_wood", 5), "fb": _str_arr(["wood_crack", "wood_crack_1"]), "g": -4.9, "plo": 0.93, "phi": 1.09},
		"stone": {"v": _seq("hit_stone", 5), "fb": _str_arr(["domino", "pillar_crumble"]), "g": -4.8, "plo": 0.88, "phi": 1.02},
		"iron": {"v": _seq("hit_iron", 5), "fb": _str_arr(["iron_land", "forge"]), "g": -4.3, "plo": 0.96, "phi": 1.08},
		"ice": {"v": _seq("hit_ice", 4), "fb": _str_arr(["ice", "flask_shatter"]), "g": -5.0, "plo": 0.95, "phi": 1.09},
	}
	for mk in mat_defs.keys():
		var md: Dictionary = mat_defs[mk]
		var mv: Array[String] = md["v"]
		var mfb: Array[String] = md["fb"]
		_add_simple(lib, "hit_" + str(mk), &"Hero_Combat", 84, 35, mv, float(md["g"]), float(md["plo"]), float(md["phi"]), true, true, 5, 1150.0, mfb, 3.0, 0.04, 0.6)

	var v_scat_gore: Array[String] = _seq("scatter_gore", 4)
	var v_scat_sparks: Array[String] = _seq("scatter_plate_sparks", 4)
	var v_scat_stone: Array[String] = _seq("scatter_stone_chips", 4)
	var v_scat_wood: Array[String] = _seq("scatter_wood_splinters", 4)
	var v_scat_ice: Array[String] = _seq("scatter_ice_shards", 3)
	_add_simple(lib, "scatter_gore", &"Hero_Combat", 64, 40, v_scat_gore, -9.0, 0.93, 1.07, true, false, 4, 1100.0, [], 2.0, 0.02, 0.7)
	_add_simple(lib, "scatter_plate_sparks", &"Hero_Combat", 64, 40, v_scat_sparks, -9.0, 0.94, 1.08, true, false, 4, 1100.0, [], 2.0, 0.02, 0.7)
	_add_simple(lib, "scatter_stone_chips", &"World_SFX", 60, 40, v_scat_stone, -9.0, 0.92, 1.07, true, true, 4, 1100.0, [], 2.0, 0.02, 0.7)
	_add_simple(lib, "scatter_wood_splinters", &"World_SFX", 60, 40, v_scat_wood, -9.0, 0.92, 1.08, true, true, 4, 1100.0, [], 2.0, 0.02, 0.7)
	_add_simple(lib, "scatter_ice_shards", &"World_SFX", 60, 40, v_scat_ice, -9.0, 0.94, 1.08, true, true, 4, 1100.0, [], 2.0, 0.02, 0.7)
	var scatter_by_mat: Dictionary = {
		"flesh": {"v": v_scat_gore, "d": 16.0},
		"armor": {"v": v_scat_sparks, "d": 13.0},
		"iron": {"v": v_scat_sparks, "d": 12.0},
		"stone": {"v": v_scat_stone, "d": 18.0},
		"wood": {"v": v_scat_wood, "d": 16.0},
		"ice": {"v": v_scat_ice, "d": 14.0},
	}

	var wpn_defs: Dictionary = {
		"maul": {"body": _seq("body_maul", 3), "fb": _str_arr(["hitstop_thump"]), "bg": -6.0, "sub_g": -7.0, "sub_min": 0.25, "bp_lo": 0.88, "bp_hi": 1.00},
		"dirk": {"body": _seq("body_dirk", 3), "fb": _str_arr(["slash"]), "bg": -7.5, "sub_g": -11.5, "sub_min": 0.65, "bp_lo": 0.96, "bp_hi": 1.10},
		"bellows": {"body": _seq("body_bellows", 3), "fb": _str_arr(["wind"]), "bg": -6.5, "sub_g": -8.5, "sub_min": 0.40, "bp_lo": 0.92, "bp_hi": 1.05},
		"staff": {"body": _seq("body_staff", 3), "fb": _str_arr(["cast"]), "bg": -6.8, "sub_g": -10.0, "sub_min": 0.55, "bp_lo": 0.94, "bp_hi": 1.08},
	}
	var v_sub: Array[String] = _seq("sub_punch", 3)
	var fb_sub: Array[String] = ["hitstop_thump"]
	_add_simple(lib, "sub_punch", &"Hero_Combat", 82, 40, v_sub, -6.5, 0.90, 1.04, false, false, 3, 1200.0, fb_sub)

	for wk in wpn_defs.keys():
		var wd: Dictionary = wpn_defs[wk]
		var wb: Array[String] = wd["body"]
		var wfb: Array[String] = wd["fb"]
		_add_simple(lib, "body_" + str(wk), &"Hero_Combat", 82, 35, wb, float(wd["bg"]), float(wd["bp_lo"]), float(wd["bp_hi"]), true, true, 4, 1100.0, wfb)
		for mk2 in mat_defs.keys():
			var md2: Dictionary = mat_defs[mk2]
			var mv2: Array[String] = md2["v"]
			var mfb2: Array[String] = md2["fb"]
			var sc_def: Dictionary = scatter_by_mat[mk2] as Dictionary
			var sc_v: Array[String] = sc_def["v"]
			var hit_layers: Array[Dictionary] = [
				# Layer 0: crisp material transient (primary)
				make_layer(mv2, float(md2["g"]), 0.0, float(md2["plo"]), float(md2["phi"]), 0.6, 3.0, 0.04, 0.0, mfb2),
				# Layer 1: weapon mass/body (+5 ms micro-offset for punch separation)
				make_layer(wb, float(wd["bg"]), 5.0, float(wd["bp_lo"]), float(wd["bp_hi"]), 0.5, 2.5, -0.04, 0.15, wfb),
				# Layer 2: sub punch scaled by impact intensity
				make_layer(v_sub, float(wd["sub_g"]), 2.0, 0.90, 1.02, 0.4, 3.2, -0.05, float(wd["sub_min"]), fb_sub),
				# Layer 3: true-stereo micro-debris scatter (+14..18 ms after mono transient)
				make_layer(sc_v, -9.5, float(sc_def["d"]), 0.93, 1.07, 0.7, 2.5, 0.02, 0.20, []),
			]
			var cid: String = "weapon_hit_%s_%s" % [str(wk), str(mk2)]
			lib[cid] = make_cue(cid, &"Hero_Combat", 88, 30, 5, 1150.0, true, true, hit_layers)

	# ------------------------------------------------------------------
	# 4. Combat Confirm, Kick, Parry & Tactical Modifiers
	# ------------------------------------------------------------------
	_add_simple(lib, "hurt", &"Hero_Combat", 82, 95, ["hurt"], -6.0, 0.93, 1.06, true, false, 3, 1100.0)
	lib["crit"] = make_cue("crit", &"Hero_Combat", 90, 55, 4, 1200.0, false, true, [
		make_layer(["crit"], -4.5, 0.0, 0.96, 1.06, 0.4, 1.5, 0.04, 0.0, [], &"", true),
		make_layer(v_scat_sparks, -10.5, 16.0, 0.96, 1.08, 0.6, 1.5, 0.02, 0.0, [], &"", false),
	])
	_add_simple(lib, "hitstop_thump", &"Hero_Combat", 86, 65, ["hitstop_thump"], -6.5, 0.90, 1.02, false, false, 3, 1200.0)
	lib["enemy_kill"] = make_cue("enemy_kill", &"Hero_Combat", 92, 45, 4, 1200.0, false, true, [
		make_layer(_seq("enemy_kill", 3), -4.5, 0.0, 0.95, 1.07, 0.4, 1.5, 0.03, 0.0, ["crit"], &"", true),
		make_layer(v_scat_gore, -9.5, 18.0, 0.92, 1.06, 0.6, 1.5, 0.0, 0.0, [], &"", false),
	])
	_add_simple(lib, "enemy_death", &"World_SFX", 70, 55, _seq("enemy_death", 3), -6.5, 0.92, 1.06, true, true, 4, 1150.0, ["hurt"])
	_add_simple(lib, "shield_block", &"World_SFX", 76, 65, ["shield_block", "shield_block_1"], -6.0, 0.93, 1.06, true, true, 4, 1100.0)
	_add_simple(lib, "shield_shatter", &"Hero_Combat", 90, 60, _seq("shield_shatter", 2), -4.0, 0.94, 1.05, true, false, 3, 1250.0, ["cask_shatter_0", "shield_block"], 1.5, 0.0, 0.4, true)
	_add_simple(lib, "backstab_sting", &"Hero_Combat", 91, 60, ["backstab_sting"], -4.5, 0.97, 1.04, false, false, 2, 1200.0, ["crit"], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "air_exec_sting", &"Hero_Combat", 91, 60, ["air_exec_sting"], -4.5, 0.97, 1.05, false, false, 2, 1200.0, ["crit"], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "high_ground_hit", &"Hero_Combat", 80, 65, ["high_ground_hit"], -7.0, 0.97, 1.04, false, false, 3, 1100.0, ["combo_chime"], 0.0, 0.0, 0.4, true)
	_add_simple(lib, "footing_slip", &"Foley", 52, 120, _seq("footing_slip", 2), -8.5, 0.92, 1.08, true, false, 2, 900.0, ["step_ice_0"])
	_add_simple(lib, "chasm_fall", &"World_SFX", 72, 90, _seq("chasm_fall", 2), -5.5, 0.92, 1.06, true, false, 3, 1250.0, ["wind"])
	_add_simple(lib, "chasm_splash", &"World_SFX", 66, 90, ["chasm_splash"], -7.5, 0.90, 1.05, true, false, 3, 1250.0, ["splash_1"])
	_add_simple(lib, "ledge_teeter", &"Telegraphs", 95, 320, ["ledge_teeter"], -5.5, 0.98, 1.03, false, false, 2, 1200.0, ["ui_arm"], 0.0, 0.0, 0.2, true)
	_add_simple(lib, "combo_early_miss", &"Hero_Combat", 72, 85, ["combo_early_miss"], -8.0, 0.95, 1.04, false, false, 2, 900.0, ["ui_error"], 0.0, 0.0, 0.3, true)

	_add_simple(lib, "kick", &"Hero_Combat", 84, 60, _seq("kick", 3), -5.5, 0.92, 1.06, true, false, 3, 1100.0, [], 3.5, -0.06, 0.5)
	lib["kick_heavy"] = make_cue("kick_heavy", &"Hero_Combat", 92, 60, 3, 1200.0, false, true, [
		make_layer(_seq("kick_heavy", 3), -4.0, 0.0, 0.90, 1.02, 0.5, 2.5, -0.05, 0.0, _seq("kick", 3)),
		make_layer(v_sub, -6.5, 4.0, 0.88, 1.00, 0.4, 2.5, -0.04, 0.4, fb_sub),
	])
	_add_simple(lib, "parry", &"Hero_Combat", 92, 55, _seq("parry", 3), -4.5, 0.95, 1.05, true, false, 4, 1200.0, [], 1.0, 0.02, 0.3, true)
	_add_simple(lib, "parry_perfect", &"Hero_Combat", 96, 45, _seq("parry_perfect", 2), -3.5, 0.98, 1.03, false, false, 3, 1250.0, _seq("parry", 3), 0.0, 0.0, 0.2, true)

	# ------------------------------------------------------------------
	# 5. Un-Overloaded `forge` Replacements + Legacy `forge`
	# ------------------------------------------------------------------
	_add_simple(lib, "forge", &"World_SFX", 62, 75, ["forge", "forge_1", "forge_2"], -6.5, 0.92, 1.06, true, true, 3, 1100.0)
	_add_simple(lib, "exit_sealed_rattle", &"World_SFX", 68, 140, ["exit_sealed_rattle"], -6.5, 0.95, 1.05, false, false, 2, 1000.0, ["ui_error"])
	_add_simple(lib, "boulder_spark", &"World_SFX", 64, 70, _seq("boulder_spark", 3), -6.5, 0.93, 1.08, true, true, 4, 1100.0, ["domino"])
	_add_simple(lib, "iron_wall_clank", &"World_SFX", 66, 70, _seq("iron_wall_clank", 3), -6.0, 0.92, 1.06, true, true, 4, 1100.0, ["iron_land", "forge"])
	_add_simple(lib, "pillar_chip", &"World_SFX", 66, 75, _seq("pillar_chip", 2), -6.0, 0.92, 1.06, true, true, 3, 1150.0, ["pillar_crumble"])
	_add_simple(lib, "brazier_flip", &"World_SFX", 70, 90, ["brazier_flip"], -5.5, 0.93, 1.06, true, true, 3, 1150.0, ["fire"])
	_add_simple(lib, "relic_equip", &"UI", 85, 80, ["relic_equip"], -5.5, 0.98, 1.02, false, false, 2, 0.0, ["ui_arm"], 0.0, 0.0, 0.2, true)
	_add_simple(lib, "upgrade_anvil", &"UI", 86, 80, ["upgrade_anvil"], -5.0, 0.97, 1.03, false, false, 2, 0.0, ["forge"], 0.0, 0.0, 0.2, true)
	_add_simple(lib, "punish_crush", &"Hero_Combat", 90, 60, ["punish_crush"], -4.5, 0.92, 1.02, true, false, 3, 1200.0, ["forge"], 1.5, -0.02, 0.3, true)
	_add_simple(lib, "test_tone", &"UI", 90, 120, ["test_tone"], -5.0, 1.0, 1.0, false, false, 1, 0.0, ["chime_a5", "ui_arm"], 0.0, 0.0, 0.0, true)

	# ------------------------------------------------------------------
	# 6. Tuned D-Minor Chimes, Glints & Torvald 5-Pattern Combos
	# ------------------------------------------------------------------
	for note in ["chime_d5", "chime_f5", "chime_g5", "chime_a5", "chime_c6", "chime_d6"]:
		var note_v: Array[String] = [note]
		_add_simple(lib, note, &"Telegraphs", 90, 45, note_v, -5.5, 1.0, 1.0, false, false, 4, 0.0, ["combo_chime"], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "combo_chime", &"Telegraphs", 88, 55, ["combo_chime"], -6.5, 0.99, 1.01, false, false, 4, 0.0, [], 0.0, 0.0, 0.0, true)

	_add_simple(lib, "combo_glint_pause", &"Telegraphs", 99, 40, ["combo_glint_pause"], -4.0, 1.0, 1.0, false, false, 2, 0.0, ["ui_arm"], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "combo_glint_air", &"Telegraphs", 99, 40, ["combo_glint_air"], -4.0, 1.0, 1.0, false, false, 2, 0.0, ["ui_arm"], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "combo_perfect_ring", &"Telegraphs", 100, 40, ["combo_perfect_ring"], -3.5, 1.0, 1.0, false, false, 2, 0.0, ["combo_chime"], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "glint_nyx", &"Telegraphs", 99, 40, ["glint_nyx"], -4.0, 1.0, 1.0, false, false, 2, 0.0, ["combo_glint_pause"], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "glint_vesper", &"Telegraphs", 99, 40, ["glint_vesper"], -4.0, 1.0, 1.0, false, false, 2, 0.0, ["combo_glint_pause"], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "glint_seraphina", &"Telegraphs", 99, 40, ["glint_seraphina"], -4.0, 1.0, 1.0, false, false, 2, 0.0, ["combo_glint_pause"], 0.0, 0.0, 0.0, true)

	_add_simple(lib, "combo_shunt_punt", &"Hero_Combat", 96, 60, ["combo_shunt_punt"], -3.5, 0.96, 1.03, true, false, 2, 1300.0, ["kick_0"], 1.5, -0.02, 0.3, true)
	lib["combo_anvil_drop"] = make_cue("combo_anvil_drop", &"Hero_Combat", 98, 60, 2, 1350.0, false, false, [
		make_layer(["combo_anvil_drop"], -3.0, 0.0, 0.96, 1.02, 0.3, 1.5, -0.03, 0.0, ["boom"], &"", true),
		make_layer(v_sub, -5.5, 6.0, 0.88, 0.98, 0.3, 2.0, -0.04, 0.5, fb_sub, &"", true),
	])
	lib["combo_siege_breaker"] = make_cue("combo_siege_breaker", &"Hero_Combat", 98, 60, 2, 1350.0, false, true, [
		make_layer(["combo_siege_breaker"], -3.0, 0.0, 0.95, 1.02, 0.3, 1.5, -0.02, 0.0, ["boom_1"], &"", true),
		make_layer(v_sub, -6.0, 5.0, 0.90, 1.00, 0.3, 2.0, -0.03, 0.5, fb_sub, &"", true),
	])
	_add_simple(lib, "combo_furnace_cyclone", &"Hero_Combat", 96, 60, ["combo_furnace_cyclone"], -3.5, 0.96, 1.04, true, false, 2, 1300.0, ["slash"], 1.5, 0.02, 0.3, true)
	_add_simple(lib, "combo_skyhook_pop", &"Hero_Combat", 95, 55, ["combo_skyhook_pop"], -4.0, 0.97, 1.05, true, false, 2, 1250.0, ["wind"], 1.0, 0.03, 0.3, true)
	lib["combo_skyhook_dunk"] = make_cue("combo_skyhook_dunk", &"Hero_Combat", 98, 60, 2, 1350.0, false, false, [
		make_layer(["combo_skyhook_dunk"], -3.0, 0.0, 0.95, 1.02, 0.3, 1.5, -0.03, 0.0, ["boom"], &"", true),
		make_layer(v_sub, -5.5, 6.0, 0.88, 0.98, 0.3, 2.0, -0.03, 0.5, fb_sub, &"", true),
	])
	_add_simple(lib, "combo_skyhook_meteor", &"Hero_Combat", 98, 60, ["combo_skyhook_meteor"], -3.0, 0.95, 1.03, true, false, 2, 1350.0, ["boom_2"], 1.5, -0.02, 0.3, true)
	_add_simple(lib, "combo_skyhook_overcast", &"Hero_Combat", 97, 60, ["combo_skyhook_overcast"], -3.5, 0.95, 1.03, true, false, 2, 1350.0, ["boom_1"], 1.5, 0.0, 0.3, true)

	# ------------------------------------------------------------------
	# 7. Foundry Set-Pieces, Destructibles & Biome Detail One-Shots
	# ------------------------------------------------------------------
	_add_simple(lib, "bellows_overstoke", &"World_SFX", 92, 220, ["bellows_overstoke"], -3.5, 0.96, 1.03, false, false, 2, 1400.0, ["fire"])
	_add_simple(lib, "thermal_cataclysm", &"World_SFX", 96, 200, ["thermal_cataclysm"], -3.0, 0.94, 1.02, false, false, 2, 1450.0, ["boom"])
	_add_simple(lib, "aqueduct_open", &"World_SFX", 86, 180, ["aqueduct_open"], -4.5, 0.94, 1.04, true, false, 2, 1350.0, ["splash_1"])
	_add_simple(lib, "flume_plunge", &"Hero_Combat", 84, 120, ["flume_plunge"], -4.5, 0.94, 1.06, true, false, 2, 1250.0, ["splash_2"])
	_add_simple(lib, "flume_secret_enter", &"Hero_Combat", 88, 120, ["flume_secret_enter"], -4.5, 0.96, 1.05, false, false, 2, 0.0, ["splash_0"], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "flume_secret_glint", &"Telegraphs", 98, 180, ["flume_secret_glint"], -3.5, 1.0, 1.0, false, false, 2, 0.0, ["combo_chime"], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "valve_complete", &"Hero_Combat", 86, 120, ["valve_complete"], -4.5, 0.96, 1.04, true, false, 2, 1200.0, ["brass_clutch"])
	_add_simple(lib, "hatch_complete", &"Hero_Combat", 88, 120, ["hatch_complete"], -4.5, 0.95, 1.03, true, false, 2, 1200.0, ["gate_slide"])
	_add_simple(lib, "lockdown_alarm", &"Telegraphs", 98, 450, ["lockdown_alarm"], -4.5, 0.98, 1.02, false, false, 2, 0.0, ["brute_horn"], 0.0, 0.0, 0.2, true)

	# A9 Campaign 1-4 Living Foundry & 24 Wow-Factor Set-Piece Cues (35 WAVs / 28 cues)
	_add_simple(lib, "thrall_shovel", &"Foley", 22, 650, _seq("thrall_shovel", 2), -13.5, 0.92, 1.08, true, true, 1, 460.0, ["step_rubble_0"])
	_add_simple(lib, "thrall_hammer", &"Foley", 22, 650, _seq("thrall_hammer", 2), -13.5, 0.92, 1.08, true, true, 1, 460.0, ["forge"])
	_add_simple(lib, "thrall_haul", &"Foley", 22, 800, ["thrall_haul_0"], -13.5, 0.92, 1.08, true, true, 1, 460.0, ["roll"])
	_add_simple(lib, "thrall_sweep", &"Foley", 20, 650, ["thrall_sweep_0"], -14.5, 0.92, 1.08, true, true, 1, 460.0, ["gear_cloth_0"])
	_add_simple(lib, "stockade_chain_rattle", &"Foley", 38, 260, ["stockade_chain_rattle"], -10.0, 0.93, 1.07, true, true, 2, 700.0, ["amb_detail_chain_0"])
	_add_simple(lib, "stockade_chain_snap", &"World_SFX", 80, 160, ["stockade_chain_snap"], -5.0, 0.94, 1.06, true, false, 2, 1100.0, ["rope_snap"])
	_add_simple(lib, "thrall_gasp", &"Voice", 58, 1200, _seq("thrall_gasp", 2), -9.0, 0.93, 1.08, true, true, 2, 850.0, ["alert_huh"])
	_add_simple(lib, "thrall_relief", &"Voice", 62, 1400, _seq("thrall_relief", 2), -8.5, 0.93, 1.07, true, false, 2, 950.0)
	_add_simple(lib, "pour_valve_telegraph", &"Telegraphs", 94, 220, ["pour_valve_telegraph"], -5.0, 0.96, 1.04, true, false, 2, 1300.0, ["steam_m"], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "slag_encase_lock", &"World_SFX", 86, 140, ["slag_encase_lock"], -4.5, 0.93, 1.06, true, false, 2, 1250.0, ["iron_wall_clank_0"])
	_add_simple(lib, "bridge_groan_telegraph", &"Telegraphs", 95, 260, ["bridge_groan_telegraph"], -5.0, 0.96, 1.04, true, false, 2, 1300.0, ["wood_crack"], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "bridge_plank_snap", &"World_SFX", 84, 55, _seq("bridge_plank_snap", 2), -5.0, 0.90, 1.08, true, false, 4, 1300.0, ["wood_crack"])
	_add_simple(lib, "crane_hook_latch", &"Hero_Combat", 80, 120, ["crane_hook_latch"], -5.5, 0.95, 1.05, true, false, 2, 1100.0, ["machinery_latch_0"])
	_add_simple(lib, "crane_swing_arc", &"Hero_Combat", 82, 180, ["crane_swing_arc"], -5.5, 0.95, 1.05, false, false, 1, 1200.0, ["wind"])
	_add_simple(lib, "crane_drop_slam", &"Hero_Combat", 92, 140, ["crane_drop_slam"], -4.0, 0.92, 1.04, true, false, 2, 1350.0, ["iron_land"])
	_add_simple(lib, "zipline_pulley_whine", &"Hero_Combat", 78, 180, ["zipline_pulley_whine"], -6.5, 0.95, 1.06, true, false, 1, 1100.0, ["dash"])
	_add_simple(lib, "ore_cart_crash", &"World_SFX", 92, 180, ["ore_cart_crash"], -3.5, 0.92, 1.04, true, false, 2, 1400.0, ["chandelier_crash"])
	_add_simple(lib, "warplate_bell_toll", &"World_SFX", 88, 240, ["warplate_bell_toll"], -4.5, 0.95, 1.05, true, false, 2, 1450.0, ["hit_armor_0"])
	_add_simple(lib, "warplate_topple_crash", &"World_SFX", 82, 160, ["warplate_topple_crash"], -5.0, 0.93, 1.06, true, true, 2, 1250.0, ["iron_wall_clank_0"])
	_add_simple(lib, "ingot_stack_scatter", &"World_SFX", 74, 110, ["ingot_stack_scatter"], -6.0, 0.93, 1.07, true, true, 3, 1150.0, ["iron_land"])
	_add_simple(lib, "ingot_magnet_zip", &"World_SFX", 76, 90, ["ingot_magnet_zip"], -6.0, 0.94, 1.07, true, true, 3, 1150.0, ["magnet_pulse"])
	_add_simple(lib, "casting_bed_quench_blast", &"World_SFX", 92, 220, ["casting_bed_quench_blast"], -3.5, 0.92, 1.04, true, false, 2, 1400.0, ["steam_xl"])
	_add_simple(lib, "quench_crack_shatter", &"World_SFX", 86, 140, ["quench_crack_shatter"], -4.5, 0.93, 1.06, true, false, 2, 1300.0, ["ice_shatter_0"])
	_add_simple(lib, "kael_crown_bounce", &"World_SFX", 84, 80, _seq("kael_crown_bounce", 3), -5.5, 0.95, 1.06, true, false, 3, 1250.0, ["iron_land"])
	_add_simple(lib, "act2_overstoke_surge", &"World_SFX", 94, 300, ["act2_overstoke_surge"], -3.5, 0.95, 1.03, false, false, 1, 0.0, ["bellows_overstoke"], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "act3_crucible_breath", &"World_SFX", 94, 300, ["act3_crucible_breath"], -3.5, 0.96, 1.03, false, false, 1, 0.0, ["steam_xl"], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "guard_gauge_tap", &"Foley", 20, 600, ["guard_gauge_tap"], -14.0, 0.94, 1.06, true, true, 1, 400.0, ["coin_clink"])
	_add_simple(lib, "guard_keg_heft", &"Foley", 20, 600, ["guard_keg_heft"], -14.0, 0.93, 1.06, true, true, 1, 400.0, ["wood_crack"])

	_add_simple(lib, "amb_detail_creak", &"Ambience", 14, 1200, _seq("amb_detail_creak", 2), -20.0, 0.88, 1.08, true, true, 1, 900.0)
	_add_simple(lib, "amb_detail_coal", &"Ambience", 14, 1200, ["amb_detail_coal"], -21.0, 0.88, 1.10, true, true, 1, 900.0)
	_add_simple(lib, "amb_detail_drip", &"Ambience", 14, 1200, _seq("amb_detail_drip", 3), -20.0, 0.88, 1.12, true, true, 1, 900.0)
	_add_simple(lib, "amb_detail_iron_tick", &"Ambience", 14, 1200, _seq("amb_detail_iron_tick", 3), -20.5, 0.90, 1.10, true, true, 1, 900.0)
	_add_simple(lib, "amb_detail_steam_far", &"Ambience", 14, 1200, _seq("amb_detail_steam_far", 2), -21.5, 0.88, 1.08, true, true, 1, 900.0)
	_add_simple(lib, "amb_detail_chain", &"Ambience", 14, 1200, _seq("amb_detail_chain", 2), -21.0, 0.90, 1.08, true, true, 1, 900.0)
	_add_simple(lib, "amb_detail_ember", &"Ambience", 14, 1200, _seq("amb_detail_ember", 2), -21.5, 0.90, 1.12, true, true, 1, 900.0)
	_add_simple(lib, "amb_detail_pebble", &"Ambience", 14, 1200, _seq("amb_detail_pebble", 2), -21.0, 0.88, 1.12, true, true, 1, 900.0)
	_add_simple(lib, "amb_detail_glass", &"Ambience", 14, 1200, _seq("amb_detail_glass", 2), -21.0, 0.92, 1.12, true, true, 1, 900.0)
	_add_simple(lib, "amb_detail_banner", &"Ambience", 14, 1200, ["amb_detail_banner"], -20.5, 0.90, 1.08, true, true, 1, 900.0)

	# ------------------------------------------------------------------
	# 8. Enemy Telegraphs & Elemental Chemistry
	# ------------------------------------------------------------------
	_add_simple(lib, "brute_horn", &"Telegraphs", 98, 220, ["brute_horn"], -4.0, 0.94, 1.04, true, false, 2, 1450.0, [], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "crossbow_draw", &"Telegraphs", 90, 110, ["crossbow_draw"], -6.5, 0.94, 1.06, true, true, 3, 1200.0, ["crossbow_lock"], 0.0, 0.0, 0.4, true)
	_add_simple(lib, "crossbow_lock", &"Telegraphs", 93, 90, ["crossbow_lock"], -6.0, 0.95, 1.05, true, true, 3, 1200.0, [], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "crossbow_shot", &"World_SFX", 76, 70, ["crossbow_shot"], -6.0, 0.94, 1.07, true, true, 4, 1200.0)
	_add_simple(lib, "mage_charge", &"Telegraphs", 92, 130, ["mage_charge"], -6.0, 0.94, 1.06, true, true, 3, 1250.0, ["cast"], 0.0, 0.0, 0.4, true)
	_add_simple(lib, "melee_windup", &"Telegraphs", 88, 120, _seq("melee_windup", 3), -7.5, 0.93, 1.07, true, true, 3, 1050.0, ["wind"], 0.0, 0.0, 0.5, true)
	_add_simple(lib, "shield_raise", &"Telegraphs", 82, 130, ["shield_raise"], -7.5, 0.94, 1.06, true, true, 3, 1050.0, ["shield_block"], 0.0, 0.0, 0.4, true)
	_add_simple(lib, "powder_flask_prime", &"Telegraphs", 93, 140, ["powder_flask_prime"], -5.5, 0.95, 1.05, true, true, 3, 1250.0, ["fire"], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "alert_huh", &"Telegraphs", 80, 180, ["alert_huh"], -8.0, 0.95, 1.06, true, true, 2, 1100.0, [], 0.0, 0.0, 0.4, true)
	_add_simple(lib, "alert_spotted", &"Telegraphs", 94, 240, ["alert_spotted"], -6.0, 0.96, 1.05, true, false, 2, 1300.0, [], 0.0, 0.0, 0.3, true)

	_add_simple(lib, "boom", &"World_SFX", 86, 110, ["boom", "boom_1", "boom_2"], -4.5, 0.90, 1.04, true, true, 4, 1350.0)
	_add_simple(lib, "fire", &"World_SFX", 68, 90, ["fire"], -6.5, 0.92, 1.08, true, true, 4, 1150.0)
	_add_simple(lib, "oil_ignite", &"World_SFX", 76, 85, _seq("oil_ignite", 2), -5.5, 0.92, 1.08, true, true, 4, 1200.0, ["fire"])
	_add_simple(lib, "ice", &"World_SFX", 70, 80, ["ice"], -6.0, 0.94, 1.08, true, true, 4, 1150.0)
	_add_simple(lib, "ice_shatter", &"World_SFX", 80, 75, _seq("ice_shatter", 2), -5.0, 0.93, 1.08, true, true, 4, 1200.0, ["flask_shatter", "ice"])
	_add_simple(lib, "oil", &"World_SFX", 58, 85, ["oil", "oil_1"], -7.5, 0.92, 1.08, true, true, 4, 1100.0)
	_add_simple(lib, "wind", &"World_SFX", 66, 85, ["wind"], -7.0, 0.92, 1.08, true, true, 4, 1150.0)
	_add_simple(lib, "splash", &"World_SFX", 62, 70, _seq("splash", 4), -7.0, 0.90, 1.10, true, true, 4, 1150.0)
	_add_simple(lib, "steam", &"World_SFX", 60, 130, ["steam_s"], -9.0, 0.95, 1.06, true, true, 4, 1150.0)
	_add_simple(lib, "steam_s", &"World_SFX", 58, 120, ["steam_s"], -10.0, 0.95, 1.06, true, true, 4, 1100.0)
	_add_simple(lib, "steam_m", &"World_SFX", 64, 130, ["steam_m"], -8.5, 0.90, 1.02, true, true, 3, 1150.0)
	_add_simple(lib, "steam_l", &"World_SFX", 70, 140, ["steam_l"], -7.0, 0.85, 0.96, true, true, 3, 1250.0)
	_add_simple(lib, "steam_xl", &"World_SFX", 80, 160, ["steam_xl"], -5.5, 0.84, 0.96, true, false, 2, 1350.0, ["steam_l"])
	_add_simple(lib, "prism", &"World_SFX", 72, 75, ["prism"], -6.5, 0.94, 1.08, true, true, 4, 1150.0)
	_add_simple(lib, "prism_bounce", &"World_SFX", 76, 55, _seq("prism_bounce", 3), -6.0, 0.98, 1.03, true, true, 5, 1200.0, ["prism"])
	_add_simple(lib, "elec_arc", &"World_SFX", 72, 75, _seq("elec_arc", 3), -6.5, 0.92, 1.08, true, true, 4, 1200.0)
	_add_simple(lib, "cast", &"Hero_Combat", 74, 70, ["cast"], -6.5, 0.94, 1.06, false, false, 3, 1100.0)
	_add_simple(lib, "spell_spark_snap", &"Hero_Combat", 78, 70, ["spell_spark_snap"], -5.5, 0.95, 1.05, true, false, 3, 1250.0, ["fire", "cast"])
	_add_simple(lib, "spell_riptide_surge", &"Hero_Combat", 78, 70, ["spell_riptide_surge"], -5.5, 0.95, 1.05, true, false, 3, 1250.0, ["splash_0", "cast"])
	_add_simple(lib, "spell_gale_thrust", &"Hero_Combat", 78, 70, ["spell_gale_thrust"], -5.5, 0.95, 1.05, true, false, 3, 1250.0, ["wind", "cast"])
	_add_simple(lib, "spell_arc_conduit", &"Hero_Combat", 78, 70, ["spell_arc_conduit"], -5.5, 0.95, 1.05, true, false, 3, 1250.0, ["elec_arc_0", "cast"])
	_add_simple(lib, "spell_seismic_stomp", &"Hero_Combat", 82, 75, ["spell_seismic_stomp"], -5.0, 0.94, 1.04, true, false, 3, 1300.0, ["boom", "cast"])
	_add_simple(lib, "spell_lodestone_surge", &"Hero_Combat", 82, 75, ["spell_lodestone_surge"], -5.0, 0.95, 1.05, true, false, 3, 1300.0, ["magnet_pulse", "cast"])
	_add_simple(lib, "spell_phase_swap", &"Hero_Combat", 82, 75, ["spell_phase_swap"], -5.0, 0.95, 1.05, true, false, 3, 1300.0, ["dash", "cast"])
	_add_simple(lib, "spell_kinetic_tether", &"Hero_Combat", 82, 75, ["spell_kinetic_tether"], -5.0, 0.95, 1.05, true, false, 3, 1300.0, ["eclipse_chain", "cast"])
	_add_simple(lib, "spell_catalyst_boil", &"Hero_Combat", 82, 75, ["spell_catalyst_boil"], -5.0, 0.94, 1.05, true, false, 3, 1300.0, ["fire", "steam_l"])
	_add_simple(lib, "spell_vacuum_implosion", &"Hero_Combat", 82, 75, ["spell_vacuum_implosion"], -5.0, 0.94, 1.04, true, false, 3, 1300.0, ["gas_implode", "cast"])
	_add_simple(lib, "spell_glacial_runway", &"Hero_Combat", 82, 75, ["spell_glacial_runway"], -5.0, 0.95, 1.05, true, false, 3, 1300.0, ["ice", "cast"])
	_add_simple(lib, "spell_ricochet_ward", &"Hero_Combat", 82, 75, ["spell_ricochet_ward"], -5.0, 0.96, 1.05, true, false, 3, 1300.0, ["prism", "cast"])
	_add_simple(lib, "stack_push_lock", &"Hero_Combat", 88, 50, ["stack_push_lock"], -5.5, 0.99, 1.01, false, false, 4, 0.0, ["ui_arm"], 0.0, 0.0, 0.2, true)
	_add_simple(lib, "stack_counter_snap", &"Telegraphs", 96, 60, ["stack_counter_snap"], -4.5, 0.99, 1.01, false, false, 3, 0.0, ["combo_chime"], 0.0, 0.0, 0.2, true)
	_add_simple(lib, "stack_spell_fizzle", &"Hero_Combat", 86, 80, ["stack_spell_fizzle"], -5.5, 0.94, 1.06, true, false, 3, 1200.0, ["void_snuff"], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "domino", &"World_SFX", 68, 65, ["domino", "domino_1", "domino_2"], -6.0, 0.92, 1.07, true, true, 4, 1150.0)
	_add_simple(lib, "cask_shatter", &"World_SFX", 74, 80, _seq("cask_shatter", 2), -5.8, 0.93, 1.07, true, true, 4, 1200.0)
	_add_simple(lib, "flask_shatter", &"World_SFX", 72, 75, ["flask_shatter"], -6.0, 0.93, 1.08, true, true, 4, 1150.0)
	_add_simple(lib, "wood_crack", &"World_SFX", 66, 75, ["wood_crack", "wood_crack_1"], -6.0, 0.92, 1.08, true, true, 4, 1150.0)
	_add_simple(lib, "wood_collapse", &"World_SFX", 82, 125, ["wood_collapse"], -5.0, 0.91, 1.04, true, true, 3, 1300.0)
	_add_simple(lib, "rope_snap", &"World_SFX", 70, 80, ["rope_snap"], -6.5, 0.94, 1.06, true, true, 3, 1100.0)
	_add_simple(lib, "chandelier_crash", &"World_SFX", 88, 140, ["chandelier_crash"], -4.5, 0.91, 1.03, true, true, 2, 1350.0)
	_add_simple(lib, "pillar_crumble", &"World_SFX", 86, 135, ["pillar_crumble", "pillar_crumble_1"], -5.0, 0.91, 1.04, true, true, 3, 1350.0)
	_add_simple(lib, "acid_sizzle", &"World_SFX", 64, 90, ["acid_sizzle"], -7.0, 0.93, 1.07, true, true, 4, 1100.0)
	_add_simple(lib, "gas_vent", &"World_SFX", 64, 90, ["gas_vent"], -7.0, 0.93, 1.07, true, true, 4, 1100.0)
	_add_simple(lib, "gas_implode", &"World_SFX", 88, 130, ["gas_implode"], -4.5, 0.91, 1.03, true, true, 3, 1350.0)
	_add_simple(lib, "smoke_poof", &"World_SFX", 60, 90, ["smoke_poof"], -7.5, 0.93, 1.07, true, true, 3, 1100.0)
	_add_simple(lib, "magnet_pulse", &"World_SFX", 74, 100, ["magnet_pulse"], -6.5, 0.93, 1.06, true, true, 3, 1200.0)
	_add_simple(lib, "void_snuff", &"World_SFX", 68, 95, ["void_snuff"], -7.0, 0.92, 1.06, true, true, 3, 1150.0)
	_add_simple(lib, "stasis_lock", &"World_SFX", 78, 90, ["stasis_lock"], -6.0, 0.95, 1.05, true, true, 3, 1200.0)
	_add_simple(lib, "stasis_tick", &"World_SFX", 52, 55, ["stasis_tick"], -10.5, 0.98, 1.02, true, true, 3, 950.0, [], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "stasis_release", &"World_SFX", 80, 100, ["stasis_release"], -5.5, 0.94, 1.06, true, true, 3, 1250.0)
	_add_simple(lib, "coin_clink", &"Foley", 54, 80, ["coin_clink"], -8.0, 0.95, 1.06, true, true, 4, 1000.0)

	# ------------------------------------------------------------------
	# 9. Machinery One-Shots (Ducked -6 dB in Combat, Capped at 2 Voices)
	# ------------------------------------------------------------------
	_add_simple(lib, "winch_clack", &"Machinery", 24, 380, ["winch_clack"], -11.5, 0.93, 1.06, true, true, 2, 380.0)
	_add_simple(lib, "machinery_latch", &"Machinery", 24, 420, _seq("machinery_latch", 3), -11.5, 0.94, 1.06, true, true, 2, 380.0)
	_add_simple(lib, "piston_thud", &"Machinery", 26, 380, _seq("piston_thud", 2), -12.0, 0.93, 1.05, true, true, 2, 500.0)
	_add_simple(lib, "vent_flare", &"Machinery", 22, 420, _seq("vent_flare", 2), -13.0, 0.92, 1.06, true, true, 2, 500.0)
	_add_simple(lib, "coil_spark", &"Machinery", 22, 420, _seq("coil_spark", 2), -12.5, 0.93, 1.08, true, true, 2, 500.0)
	_add_simple(lib, "gate_slide", &"Machinery", 30, 360, ["gate_slide"], -11.5, 0.93, 1.05, true, true, 2, 500.0)

	# ------------------------------------------------------------------
	# 10. Focus, Heartbeat, Hero Apex Tech & Legacy Milestone WAVs
	# ------------------------------------------------------------------
	_add_simple(lib, "focus_in", &"UI", 88, 160, ["focus_in"], -8.5, 0.98, 1.02, false, false, 1, 0.0, [], 0.0, 0.0, 0.2, true)
	_add_simple(lib, "focus_out", &"UI", 86, 140, ["focus_out"], -9.0, 0.98, 1.02, false, false, 1, 0.0, [], 0.0, 0.0, 0.2, true)
	_add_simple(lib, "heartbeat", &"Hero_Combat", 68, 700, ["heartbeat"], -12.0, 0.98, 1.02, false, false, 1, 0.0, [], 0.0, 0.0, 0.2, true)
	_add_simple(lib, "brass_clutch", &"Hero_Combat", 88, 75, ["brass_clutch"], -5.5, 0.98, 1.02, false, false, 2, 1200.0, [], 0.0, 0.0, 0.2, true)
	_add_simple(lib, "tunnel_breach", &"Hero_Combat", 94, 120, ["tunnel_breach"], -4.0, 0.91, 1.03, true, false, 2, 1350.0)
	_add_simple(lib, "eclipse_chain", &"Hero_Combat", 88, 55, ["eclipse_chain"], -5.5, 0.98, 1.02, false, false, 3, 1200.0, [], 0.0, 0.0, 0.2, true)
	_add_simple(lib, "eclipse_veil", &"Hero_Combat", 90, 140, ["eclipse_veil"], -5.0, 0.96, 1.04, false, false, 2, 1200.0, [], 0.0, 0.0, 0.2, true)
	_add_simple(lib, "sky_catalysis", &"Hero_Combat", 94, 85, ["sky_catalysis"], -4.5, 0.96, 1.04, false, false, 2, 1300.0, [], 0.0, 0.0, 0.2, true)
	_add_simple(lib, "chronos_paradox", &"Hero_Combat", 96, 150, ["chronos_paradox"], -4.0, 0.91, 1.03, false, false, 2, 1350.0, [], 0.0, 0.0, 0.2, true)

	_add_simple(lib, "fanfare", &"Music", 90, 250, ["fanfare"], -5.0, 1.0, 1.0, false, false, 2, 0.0, [], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "challenge_complete", &"Music", 92, 250, ["challenge_complete"], -4.5, 1.0, 1.0, false, false, 2, 0.0, [], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "overseer_slain", &"Music", 96, 260, ["overseer_slain"], -4.0, 1.0, 1.0, false, false, 2, 0.0, [], 0.0, 0.0, 0.0, true)

	# ------------------------------------------------------------------
	# 11. UI Polish (Dry, Focus-Exempt, Pause-Exempt)
	# ------------------------------------------------------------------
	_add_simple(lib, "ui_click", &"UI", 82, 35, ["ui_click"], -7.5, 0.99, 1.01, false, false, 2, 0.0, [], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "ui_arm", &"UI", 84, 40, ["ui_arm"], -6.5, 0.99, 1.01, false, false, 2, 0.0, [], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "ui_error", &"UI", 86, 70, ["ui_error"], -7.0, 0.99, 1.01, false, false, 2, 0.0, [], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "ui_hover", &"UI", 70, 50, ["ui_hover"], -13.5, 0.98, 1.02, false, false, 1, 0.0, ["ui_click"], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "ui_confirm", &"UI", 85, 45, ["ui_confirm"], -6.5, 0.99, 1.01, false, false, 2, 0.0, ["ui_arm"], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "ui_cancel", &"UI", 82, 45, ["ui_cancel"], -8.0, 0.99, 1.01, false, false, 2, 0.0, ["ui_click"], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "ui_tab", &"UI", 78, 45, ["ui_tab"], -8.5, 0.98, 1.02, false, false, 2, 0.0, ["ui_click"], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "ui_slider", &"UI", 74, 45, ["ui_slider"], -10.0, 0.98, 1.02, false, false, 1, 0.0, ["ui_click"], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "ui_modal_open", &"UI", 82, 80, ["ui_modal_open"], -8.0, 1.0, 1.0, false, false, 1, 0.0, ["ui_arm"], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "ui_modal_close", &"UI", 80, 80, ["ui_modal_close"], -8.5, 1.0, 1.0, false, false, 1, 0.0, ["ui_click"], 0.0, 0.0, 0.0, true)
	_add_simple(lib, "ui_cd_ready", &"UI", 84, 120, ["ui_cd_ready"], -7.5, 1.0, 1.0, false, false, 2, 0.0, ["combo_chime"], 0.0, 0.0, 0.0, true)

	# ------------------------------------------------------------------
	# 12. Musical D-Minor Stingers (Resolved via `audio/stingers/*.ogg`)
	# ------------------------------------------------------------------
	var stinger_ids: Array[String] = [
		"overseer_slain",
		"exit_unsealed",
		"seal_lock_released",
		"challenge_complete",
		"floor_cleared",
		"crown_seized",
		"secret_discovered",
		"hero_death",
		"relic_found",
		"alert_spotted",
		"lockdown",
	]
	for sid in stinger_ids:
		var full_sid: String = "stinger_" + sid
		var full_v: Array[String] = [full_sid]
		var prio_s: int = 94 if sid != "alert_spotted" else 88
		_add_simple(lib, full_sid, &"Music", prio_s, 220, full_v, -2.0, 1.0, 1.0, false, false, 2, 0.0, [], 0.0, 0.0, 0.0, true)

	# ------------------------------------------------------------------
	# 13. Non-Verbal Hero Combat Efforts & Enemy Barks (Voice Bus)
	# ------------------------------------------------------------------
	_add_simple(lib, "eff_torv_atk", &"Voice", 68, 1200, _seq("eff_torv_atk", 3), -8.5, 0.94, 1.06, true, false, 1, 900.0)
	_add_simple(lib, "eff_torv_hvy", &"Voice", 74, 1200, _seq("eff_torv_hvy", 2), -7.0, 0.93, 1.04, true, false, 1, 950.0, _seq("eff_torv_atk", 3))
	_add_simple(lib, "eff_torv_hurt", &"Voice", 78, 1200, _seq("eff_torv_hurt", 2), -7.0, 0.94, 1.06, true, false, 1, 950.0)
	_add_simple(lib, "eff_nyx_atk", &"Voice", 66, 1200, _seq("eff_nyx_atk", 3), -9.5, 0.95, 1.07, true, false, 1, 850.0)
	_add_simple(lib, "eff_nyx_hurt", &"Voice", 76, 1200, _seq("eff_nyx_hurt", 2), -7.5, 0.95, 1.06, true, false, 1, 900.0)
	_add_simple(lib, "eff_vesp_atk", &"Voice", 66, 1200, _seq("eff_vesp_atk", 2), -9.0, 0.94, 1.06, true, false, 1, 900.0)
	_add_simple(lib, "eff_vesp_hurt", &"Voice", 76, 1200, _seq("eff_vesp_hurt", 2), -7.5, 0.94, 1.06, true, false, 1, 900.0)
	_add_simple(lib, "eff_sera_atk", &"Voice", 66, 1200, _seq("eff_sera_atk", 2), -9.5, 0.95, 1.06, true, false, 1, 900.0)
	_add_simple(lib, "eff_sera_hurt", &"Voice", 76, 1200, _seq("eff_sera_hurt", 2), -7.5, 0.95, 1.06, true, false, 1, 900.0)

	_add_simple(lib, "bark_goblin", &"Voice", 62, 2000, _seq("bark_goblin", 3), -8.0, 0.92, 1.09, true, true, 2, 1050.0)
	_add_simple(lib, "bark_brute", &"Voice", 72, 2200, _seq("bark_brute", 2), -6.0, 0.90, 1.04, true, true, 2, 1200.0)
	_add_simple(lib, "bark_guard", &"Voice", 66, 2000, _seq("bark_guard", 2), -7.0, 0.93, 1.06, true, true, 2, 1100.0)

	# ------------------------------------------------------------------
	# 14. Phase 8 Stylized Voice Emblems, Doppler Pass-Bys & Visceral Cues
	# ------------------------------------------------------------------
	_add_simple(lib, "emblem_torv", &"Voice", 80, 3000, _seq("emblem_torv", 3), -5.5, 0.96, 1.04, true, false, 1, 1050.0, [], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "emblem_nyx", &"Voice", 80, 3000, _seq("emblem_nyx", 3), -6.0, 0.96, 1.04, true, false, 1, 1050.0, [], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "emblem_vesp", &"Voice", 80, 3000, _seq("emblem_vesp", 3), -5.5, 0.96, 1.04, true, false, 1, 1050.0, [], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "emblem_sera", &"Voice", 80, 3000, _seq("emblem_sera", 3), -6.0, 0.96, 1.04, true, false, 1, 1050.0, [], 0.0, 0.0, 0.3, true)
	_add_simple(lib, "emblem_malakor", &"Voice", 88, 3500, _seq("emblem_malakor", 3), -4.0, 0.96, 1.04, false, false, 1, 1400.0, [], 0.0, 0.0, 0.2, true)
	_add_simple(lib, "emblem_kael", &"Voice", 88, 3500, _seq("emblem_kael", 3), -4.0, 0.96, 1.04, false, false, 1, 1400.0, _seq("emblem_malakor", 3), 0.0, 0.0, 0.2, true)
	_add_simple(lib, "kael_phase2_roar", &"Voice", 96, 500, ["kael_phase2_roar"], -3.0, 0.97, 1.03, false, false, 1, 0.0, ["brute_horn"], 0.0, 0.0, 0.2, true)
	_add_simple(lib, "kael_death_groan", &"Voice", 94, 500, ["kael_death_groan"], -3.5, 0.96, 1.04, false, false, 1, 0.0, ["bark_brute_0"], 0.0, 0.0, 0.2, true)

	_add_simple(lib, "passby_heavy", &"World_SFX", 76, 260, _seq("passby_heavy", 2), -4.5, 0.94, 1.06, true, false, 2, 950.0, ["wind"], 1.5, 0.04, 0.4)
	_add_simple(lib, "passby_bolt", &"World_SFX", 72, 180, _seq("passby_bolt", 2), -6.0, 0.94, 1.08, true, false, 3, 900.0, ["dash"], 1.0, 0.05, 0.4)
	_add_simple(lib, "dash_whip", &"Hero_Combat", 68, 90, _seq("dash_whip", 2), -6.5, 0.95, 1.07, false, false, 2, 0.0, ["dash"], 1.0, 0.04, 0.4)
	_add_simple(lib, "door_spill_open", &"World_SFX", 58, 180, ["door_spill_open"], -8.5, 0.96, 1.04, true, false, 2, 1050.0)
	_add_simple(lib, "door_spill_close", &"World_SFX", 58, 180, ["door_spill_close"], -9.0, 0.95, 1.04, true, false, 2, 1050.0)
	_add_simple(lib, "heartbeat_low_hp", &"Hero_Combat", 74, 550, ["heartbeat_low_hp"], -7.5, 0.98, 1.02, false, false, 1, 0.0, ["heartbeat"], 3.0, 0.04, 0.2, true)

	# Campaign A2: TVA Biological Breath & Micro-Exertion Cues
	_add_simple(lib, "breath_exert", &"Voice", 42, 650, _seq("breath_exert", 2), -10.5, 0.95, 1.06, true, false, 1, 900.0, [], 0.0, 0.0, 0.6, false)
	_add_simple(lib, "breath_recover", &"Voice", 38, 10000, _seq("breath_recover", 2), -11.5, 0.94, 1.04, false, false, 1, 0.0, [], 0.0, 0.0, 0.6, false)
	_add_simple(lib, "breath_lowhp", &"Voice", 56, 1800, _seq("breath_lowhp", 2), -10.5, 0.96, 1.04, false, false, 1, 0.0, [], 0.0, 0.0, 0.6, true)

	# ------------------------------------------------------------------
	# 15. Pre-Baked Real-World Convolution Tail Tagging (Phase 8)
	# ------------------------------------------------------------------
	_set_tail(lib, "boom", "blast", -1.5)
	_set_tail(lib, "thermal_cataclysm", "blast", 0.0)
	_set_tail(lib, "combo_anvil_drop", "blast", 0.0)
	_set_tail(lib, "combo_siege_breaker", "blast", -1.0)
	_set_tail(lib, "combo_shunt_punt", "blast", -3.0)
	_set_tail(lib, "combo_skyhook_dunk", "blast", 0.0)
	_set_tail(lib, "combo_skyhook_meteor", "blast", -0.5)
	_set_tail(lib, "combo_skyhook_overcast", "blast", -1.0)
	_set_tail(lib, "pillar_crumble", "blast", -2.0)
	_set_tail(lib, "chandelier_crash", "blast", -2.0)
	_set_tail(lib, "tunnel_breach", "blast", -0.5)
	_set_tail(lib, "bellows_overstoke", "blast", -2.0)
	_set_tail(lib, "casting_bed_quench_blast", "blast", -1.5)
	_set_tail(lib, "act3_crucible_breath", "blast", -2.0)

	_set_tail(lib, "combo_furnace_cyclone", "steel", -2.5)
	_set_tail(lib, "combo_skyhook_pop", "steel", -3.5)
	_set_tail(lib, "warplate_bell_toll", "steel", -2.0)
	_set_tail(lib, "ore_cart_crash", "steel", -2.0)
	_set_tail(lib, "crane_drop_slam", "steel", -1.5)
	_set_tail(lib, "kael_phase2_roar", "steel", -1.5)
	_set_tail(lib, "act2_overstoke_surge", "steel", -2.0)

	_set_tail(lib, "parry", "early", -7.5)
	_set_tail(lib, "parry_perfect", "early", -6.0)
	_set_tail(lib, "shield_shatter", "early", -6.5)
	_set_tail(lib, "enemy_kill", "early", -7.0)
	_set_tail(lib, "crit", "early", -7.5)
	_set_tail(lib, "land_heavy", "early", -8.0)
	_set_tail(lib, "land_grate", "early", -8.5)
	_set_tail(lib, "iron_land", "early", -8.5)

	_set_tail(lib, "brute_horn", "horn", -1.0)
	_set_tail(lib, "lockdown_alarm", "horn", -0.5)

	return lib
