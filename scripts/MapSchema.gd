extends RefCounted
class_name MapSchema

## Kinetic Crucible — Canonical Curated Map Schema, JSON Persistence, Difficulty Compiler & Validator
## Decouples handcrafted dioramas from GDScript into readable JSON files (`res://data/maps/*.json`)
## with variable map dimensions, per-entity Difficulty Layers (Standard / Hard / Apex),
## Clockwork Foundry Obstacles, built-in DioramaLibrary importing, and automated design validation.

const DungeonGenScript = preload("res://scripts/DungeonGen.gd")
const DioramaLibScript = preload("res://scripts/DioramaLibrary.gd")
const RubricV5Script = preload("res://scripts/MapRubricV5.gd")

const SCHEMA_VERSION := 1
const RUBRIC_VERSION := "6.0"
const MAPS_DIR := "res://data/maps"
const USER_MAPS_DIR := "user://maps"
const USER_STAMPS_DIR := "user://stamps"
const SHARE_CODE_PREFIX := "KC1:"
const SHARE_CODE_MAX_BYTES := 524288

const MIN_MAP_W := 18
const MAX_MAP_W := 72
const MIN_MAP_H := 14
const MAX_MAP_H := 52

const SIZE_PRESETS: Array[Dictionary] = [
	{"id": "COMPACT", "label": "Compact (28x20)", "w": 28, "h": 20, "desc": "Tight skill gauntlet, duel chamber, or obstacle course."},
	{"id": "GAUNTLET", "label": "Gauntlet (36x24)", "w": 36, "h": 24, "desc": "Medium multi-route arena balancing traversal & stealth."},
	{"id": "STANDARD", "label": "Compound (44x28)", "w": 44, "h": 28, "desc": "Full Hitman subterranean wing matching Wing I compounds."},
	{"id": "GRAND", "label": "Grand Wing (56x36)", "w": 56, "h": 36, "desc": "Sprawling multi-floor fortress wing across 5 elevation tiers."},
	{"id": "CITADEL", "label": "Citadel (64x44)", "w": 64, "h": 44, "desc": "Colossal multi-wing citadel with stacked terraces & deep chasms."},
]

const DIFFICULTY_TIERS: Array[Dictionary] = [
	{
		"level": 1,
		"id": "STANDARD",
		"name": "Standard",
		"subtitle": "Initiate",
		"color": Color("#4ade80"),
		"obstacle_speed_mult": 1.00,
		"crumble_time_mult": 1.00,
		"enemy_vision_mult": 1.00,
		"sparks": 3,
	},
	{
		"level": 2,
		"id": "HARD",
		"name": "Hard",
		"subtitle": "Artificer",
		"color": Color("#f59e0b"),
		"obstacle_speed_mult": 1.28,
		"crumble_time_mult": 0.78,
		"enemy_vision_mult": 1.12,
		"sparks": 2,
	},
	{
		"level": 3,
		"id": "APEX",
		"name": "Apex",
		"subtitle": "Grandmaster",
		"color": Color("#f43f5e"),
		"obstacle_speed_mult": 1.55,
		"crumble_time_mult": 0.62,
		"enemy_vision_mult": 1.24,
		"sparks": 1,
	},
]

const OBSTACLE_CATALOG: Array[Dictionary] = [
	{
		"kind": "FLAME_VENT",
		"label": "Flame Vent",
		"short": "FLAME",
		"color": Color("#fb923c"),
		"desc": "Rhythmic low fire jet. Jump over (Space), quench with Water/Ice, or ignite Oil/Gas & foes.",
		"industrial_role": "Pitch-vapor pressure-relief purge nozzle (Ch. II Ember Crypts) or blast-furnace slag exhaust port (Ch. V-VI Obsidian Foundry / Sanctum); also rigged in Ch. I oil spillways.",
		"lore_chapters": [1, 2, 5, 6],
		"default_length": 3,
		"default_period": 3.4,
		"default_active": 1.1,
		"default_damage": 6,
		"needs_dir": true,
		"can_link_switch": true,
	},
	{
		"kind": "SHOCK_COIL",
		"label": "Shock Coil",
		"short": "SHOCK",
		"color": Color("#38bdf8"),
		"desc": "Rhythmic arc lane. Jump over (Space), shatter with Seismic/Blasts, or flood with Water to conduct!",
		"industrial_role": "Astral leyline capacitor pylon powering Severin's anti-extraction prism barrier (Ch. IV Mirror Catacombs) and deep kiln ignition relays (Ch. V-VI).",
		"lore_chapters": [4, 5, 6],
		"default_length": 3,
		"default_period": 3.6,
		"default_active": 0.95,
		"default_damage": 6,
		"needs_dir": true,
		"can_link_switch": true,
	},
	{
		"kind": "FORGE_PISTON",
		"label": "Forge Piston",
		"short": "PISTON",
		"color": Color("#eab308"),
		"desc": "Heavy overhead crusher. Time sprint, JAM open by kicking a Boulder/Anvil beneath, or crush armored foes!",
		"industrial_role": "Hydraulic ore-crushing and siege-plate stamping drop-hammer forged inside the volcanic war-kilns (Ch. V Obsidian Foundry & Ch. VI Sanctum).",
		"lore_chapters": [5, 6],
		"default_length": 1,
		"default_period": 3.2,
		"default_active": 0.75,
		"default_damage": 14,
		"needs_dir": false,
		"can_link_switch": true,
	},
	{
		"kind": "CRUMBLING_SLAB",
		"label": "Crumbling Slab",
		"short": "CRUMBLE",
		"color": Color("#a8a29e"),
		"desc": "Fractured chasm catwalk. Drops 0.62s after grounded step—sprint-jump across or drop patrols into the abyss!",
		"industrial_role": "Age-fractured abbey masonry, groundwater-rotted spillway span, or kiln-cracked obsidian catwalk rigged to drop marching regiments (All Strata).",
		"lore_chapters": [1, 2, 3, 4, 5, 6],
		"default_length": 1,
		"default_period": 5.5,
		"default_active": 0.62,
		"default_damage": 0,
		"needs_dir": false,
		"can_link_switch": false,
	},
	{
		"kind": "SAW_TRACK",
		"label": "Foundry Saw",
		"short": "SAW",
		"color": Color("#ef4444"),
		"desc": "Sliding floor blade along a rail. Jump cleanly over (Space), LMB Parry to reverse it, or kick foes into its path!",
		"industrial_role": "Steam-driven iron-plate shearing and siege-timber cutting blade riding recessed foundry floor rails (Ch. V Obsidian Foundry & Ch. VI Sanctum).",
		"lore_chapters": [5, 6],
		"default_length": 4,
		"default_period": 3.2,
		"default_active": 1.6,
		"default_damage": 7,
		"needs_dir": true,
		"can_link_switch": false,
	},
	{
		"kind": "DRAWBRIDGE",
		"label": "Iron Drawbridge",
		"short": "BRIDGE",
		"color": Color("#c084fc"),
		"desc": "Retractable chasm catwalk. Runs on a timer OR extends while a linked Floor Switch holds weight (Player/Boulder)!",
		"industrial_role": "Counterweighted cargo, sluice-inspection, or slag-pit gantry retracted during fortress lockdown to strand invading troops (Ch. I, II-VI).",
		"lore_chapters": [1, 2, 3, 4, 5, 6],
		"default_length": 1,
		"default_period": 4.4,
		"default_active": 2.2,
		"default_damage": 0,
		"needs_dir": false,
		"can_link_switch": true,
	},
	{
		"kind": "WINCH_GATE",
		"label": "Winch Portcullis",
		"short": "GATE",
		"color": Color("#94a3b8"),
		"desc": "See-through iron gate (bolts & beams pass through!). Opens via linked Floor Switch (Boulder/Actor) or timer. Slams shut during Garrison Lockdown!",
		"industrial_role": "Heavy lockhouse portcullis, oil firebreak shutter, floodgate bulkhead, or warded vault seal compartmentalizing subterranean wings (All Strata).",
		"lore_chapters": [1, 2, 3, 4, 5, 6],
		"default_length": 1,
		"default_period": 5.0,
		"default_active": 2.5,
		"default_damage": 0,
		"needs_dir": false,
		"can_link_switch": true,
	},
	{
		"kind": "SEAL_LOCK",
		"label": "Seal Lock Valve",
		"short": "VALVE",
		"color": Color("#2dd4bf"),
		"desc": "Pressurized descent-shaft interlock placed in a facility wing. Requires a deliberate 1.25s [E] crank (interrupted by damage/movement) to release!",
		"industrial_role": "Pressurized shaft interlock (Aqueduct Valve, Pitch Wheel, Ward Relay, or Kiln Lock) preventing lone intruders from sprinting straight down the exit shaft (All Strata).",
		"lore_chapters": [1, 2, 3, 4, 5, 6],
		"default_length": 1,
		"default_period": 1.25,
		"default_active": 1.25,
		"default_damage": 0,
		"needs_dir": false,
		"can_link_switch": false,
	},
	{
		"kind": "RAIL_SHUTTLE",
		"label": "Ore Shuttle",
		"short": "SHUTTLE",
		"color": Color("#f59e0b"),
		"desc": "Reciprocating iron ore-cart shuttle spanning a chasm. Step on at either rim (carries heroes, boulders & casks!) or kick foes off into the abyss!",
		"industrial_role": "Counterweighted narrow-gauge ore shuttle ferrying basalt charges, crucibles, and siege-smiths across molten slag pits and aqueduct canyons (All Strata).",
		"lore_chapters": [1, 2, 3, 4, 5, 6],
		"default_length": 5,
		"default_period": 5.0,
		"default_active": 0.95,
		"default_damage": 0,
		"needs_dir": true,
		"can_link_switch": true,
	},
	{
		"kind": "FORGE_HOIST",
		"label": "Forge Hoist",
		"short": "HOIST",
		"color": Color("#38bdf8"),
		"desc": "Vertical counterweight cargo elevator cycling cleanly between lower and upper floor tiers (elev_lo <-> elev_hi). Step on when docked or [E]/Hit latch for an express snap!",
		"industrial_role": "Chain-driven counterweight forge hoist lifting pig-iron ingots, ore baskets, and armored patrols vertically between sunken pits and upper mezzanines (All Strata).",
		"lore_chapters": [1, 2, 3, 4, 5, 6],
		"default_length": 2,
		"default_period": 5.0,
		"default_active": 1.0,
		"default_damage": 0,
		"needs_dir": false,
		"can_link_switch": true,
	},
	{
		"kind": "BELLOWS_DAMPER",
		"label": "Blast Furnace Throttle",
		"short": "THROTTLE",
		"color": Color("#f97316"),
		"desc": "Giant Blast Furnace Over-Stoke Throttle: [E] / Kick / Strike / Fire / Gale blasts a 380 px/s Thermal Gale, melts Slag-Welded Bulkheads open, re-melts Casting Beds & triggers Thermal Shock Cataclysm when paired with the Endless Aqueduct!",
		"industrial_role": "Brass-valved blast-air throttle wheel regulating furnace tuyere over-pressure across war-foundry manifolds (Ch. V–VI Obsidian Foundry & Sanctum).",
		"lore_chapters": [5, 6],
		"default_length": 4,
		"default_period": 6.5,
		"default_active": 1.6,
		"default_damage": 0,
		"needs_dir": true,
		"can_link_switch": true,
	},
	{
		"kind": "SLAG_SLUICE",
		"label": "Slag-Sluice Valve",
		"short": "SLUICE",
		"color": Color("#ef4444"),
		"desc": "Interactive molten launder diverter: [E] or Strike/Bolt to pour live molten iron down a recessed floor channel (5.5s) — flashes Oil or combines with Water into a huge Quench Steam curtain!",
		"industrial_role": "Iron ladle diverter gate channeling white-hot slag along sunken foundry gutters into casting bays and quench sumps (Ch. V–VI Obsidian Foundry & Sanctum).",
		"lore_chapters": [5, 6],
		"default_length": 4,
		"default_period": 5.5,
		"default_active": 5.5,
		"default_damage": 0,
		"needs_dir": true,
		"can_link_switch": true,
	},
	{
		"kind": "SLAG_SEALED_GATE",
		"label": "Slag-Welded Bulkhead",
		"short": "SLAGGATE",
		"color": Color("#dc2626"),
		"desc": "Heavy armored bulkhead welded shut by cooled iron slag (impassable to weapons & [E]). Over-Stoke the Blast Furnace Throttle or trigger Thermal Shock to melt it wide open!",
		"industrial_role": "Slag-encrusted iron express vault door connecting central pouring bays to the Dispatch Lockhouse (Ch. V–VI Obsidian Foundry & Sanctum).",
		"lore_chapters": [5, 6],
		"default_length": 1,
		"default_period": 4.0,
		"default_active": 2.0,
		"default_damage": 0,
		"needs_dir": false,
		"can_link_switch": false,
	},
	{
		"kind": "SABOTEUR_PULLEY",
		"label": "Escape Pulley Winch",
		"short": "PULLEY",
		"color": Color("#38bdf8"),
		"desc": "One-way hidden escape winch & diagonal zipline cable: [E] zips the hero from a sunken grotto straight up onto the linked rim landing tile for a high-ground ambush!",
		"industrial_role": "Improvised brass escape hoist & steel cable rigged by a rogue foundry engineer inside abyssal drainage grottos (Ch. V–VI Obsidian Foundry & Sanctum).",
		"lore_chapters": [5, 6],
		"default_length": 1,
		"default_period": 2.0,
		"default_active": 1.0,
		"default_damage": 0,
		"needs_dir": false,
		"can_link_switch": true,
	},
]

## Canonical 6-Strata Industrial Pipeline (`docs/LORE_BIBLE.md` Sections 2 & 5)
## Defines what each subterranean chapter actually makes, refines, pumps, wards, or guards,
## plus which working machinery is NATIVE vs SECONDARY vs ANACHRONISTIC to that stratum!
const CHAPTER_INDUSTRIAL_PROFILES: Array[Dictionary] = [
	{
		"chapter": 1,
		"depths": "1-3",
		"name": "Sunken Undercroft",
		"boss": "The Crucible Warden",
		"facility_role": "Outer Gatehouse, Cargo Intake & Anti-Army Kill-Boxes",
		"what_is_processed": "Controls mountain aqueduct intake, abbey cargo hoists, and bottleneck kill-boxes built to bottle up and slaughter royal regiments four abreast.",
		"native_obstacles": ["DRAWBRIDGE", "WINCH_GATE", "CRUMBLING_SLAB", "SEAL_LOCK", "RAIL_SHUTTLE", "FORGE_HOIST"],
		"secondary_obstacles": ["FLAME_VENT"],
		"native_props": "Water Grates, Oil Casks, Chandeliers, Wood Bridges, Boulders, Braziers, Portcullis Locks",
	},
	{
		"chapter": 2,
		"depths": "4-6",
		"name": "Ember Crypts",
		"boss": "Deacon Maren",
		"facility_role": "Pitch-Oil Refining Vaults & Gravity Kiln Fuel Manifolds",
		"what_is_processed": "Royal tombs gutted into pressurized pitch-oil storage, tar-boiling vats, and gravity fuel conduits (plumbed by Vesper) feeding the deep kilns below.",
		"native_obstacles": ["FLAME_VENT", "WINCH_GATE", "CRUMBLING_SLAB", "SEAL_LOCK", "RAIL_SHUTTLE", "FORGE_HOIST"],
		"secondary_obstacles": ["DRAWBRIDGE"],
		"native_props": "Oil Pipes, Oil Casks, Methane Gas, Braziers, Censer Chandeliers, Crypt Pillars, Royal Carpets",
	},
	{
		"chapter": 3,
		"depths": "7-9",
		"name": "Flooded Cisterns",
		"boss": "Captain Garrick",
		"facility_role": "Hydro-Cooling Reservoirs & Vitriol Acid-Etching Vats",
		"what_is_processed": "Captures mountain water to quench the deep kilns while Vesper's caustic vitriol acid vats pickle raw siege iron and dissolve captured armor.",
		"native_obstacles": ["DRAWBRIDGE", "WINCH_GATE", "CRUMBLING_SLAB", "SEAL_LOCK", "RAIL_SHUTTLE", "FORGE_HOIST"],
		"secondary_obstacles": [],
		"native_props": "Water Grates, Sunken Basins, Vitriol Acid Pools, Floor Drains, Forge Anvils, Floodgate Doors",
	},
	{
		"chapter": 4,
		"depths": "10-12",
		"name": "Mirror Catacombs",
		"boss": "High-Cantor Orlov",
		"facility_role": "Astral Prism-Ward Relays & Leyline Power Grid",
		"what_is_processed": "Channels deep leyline charge through 90-degree sapphire prisms and arc capacitors to sustain the anti-extraction ward blocking Gideon's surface rift.",
		"native_obstacles": ["SHOCK_COIL", "WINCH_GATE", "DRAWBRIDGE", "CRUMBLING_SLAB", "SEAL_LOCK", "RAIL_SHUTTLE", "FORGE_HOIST"],
		"secondary_obstacles": [],
		"native_props": "90-Deg Sapphire Prisms, Leyline Shrines, Conductive Water/Ice Mirrors, Warded Vault Doors",
	},
	{
		"chapter": 5,
		"depths": "13-15",
		"name": "Obsidian Foundry",
		"boss": "Iron-Smith Hagan",
		"facility_role": "Volcanic War-Kilns, Stamp Mills & Plate-Shearing Bays",
		"what_is_processed": "Captive royal siege-smiths smelt volcanic ore, stamp siege-plate under hydraulic drop-hammers, shear iron sheets on rail saws, and assemble furnace automatons.",
		"native_obstacles": ["FORGE_PISTON", "SAW_TRACK", "FLAME_VENT", "DRAWBRIDGE", "WINCH_GATE", "CRUMBLING_SLAB", "SEAL_LOCK", "RAIL_SHUTTLE", "FORGE_HOIST", "BELLOWS_DAMPER", "SLAG_SLUICE", "SLAG_SEALED_GATE", "SABOTEUR_PULLEY"],
		"secondary_obstacles": ["SHOCK_COIL"],
		"native_props": "Forge Anvils, Basalt Counterweight Boulders, Slag Quench Troughs, Kiln Pipes, Iron Bulkheads",
	},
	{
		"chapter": 6,
		"depths": "16-18",
		"name": "Crucible & Throne Sanctum",
		"boss": "Lord-Marshal Severin",
		"facility_role": "Volcanic Crown Re-Tempering Altar (All-Strata Convergence)",
		"what_is_processed": "Volcanic convergence chamber uniting pitch-oil fuel (Ch. II), quench/vitriol cooling (Ch. III), astral prism-arcs (Ch. IV), and forge drop-stamps (Ch. V) to awaken the Crown.",
		"native_obstacles": ["FLAME_VENT", "SHOCK_COIL", "FORGE_PISTON", "SAW_TRACK", "CRUMBLING_SLAB", "DRAWBRIDGE", "WINCH_GATE", "SEAL_LOCK", "RAIL_SHUTTLE", "FORGE_HOIST", "BELLOWS_DAMPER", "SLAG_SLUICE", "SLAG_SEALED_GATE", "SABOTEUR_PULLEY"],
		"secondary_obstacles": [],
		"native_props": "All Feeder Streams: Fuel Pipes, Quench Basins, Sapphire Prisms, Forge Anvils, Royal Chandeliers",
	},
]

static func get_chapter_for_depth(depth: int) -> int:
	return clampi(int((maxi(1, depth) - 1) / 3) + 1, 1, 6)

static func get_chapter_industrial_profile(depth: int) -> Dictionary:
	var chap: int = get_chapter_for_depth(depth)
	for prof in CHAPTER_INDUSTRIAL_PROFILES:
		if int(prof["chapter"]) == chap:
			return prof
	return CHAPTER_INDUSTRIAL_PROFILES[0]

static func is_obstacle_native_to_chapter(obs_kind: String, depth: int) -> String:
	var prof: Dictionary = get_chapter_industrial_profile(depth)
	if (prof.get("native_obstacles", []) as Array).has(obs_kind):
		return "NATIVE"
	if (prof.get("secondary_obstacles", []) as Array).has(obs_kind):
		return "SECONDARY"
	return "ANACHRONISTIC"

static func get_difficulty_cfg(level: int) -> Dictionary:
	var cl: int = clampi(level, 1, 3)
	for d in DIFFICULTY_TIERS:
		if int(d["level"]) == cl:
			return d
	return DIFFICULTY_TIERS[0]

static func get_obstacle_def(kind: String) -> Dictionary:
	for od in OBSTACLE_CATALOG:
		if str(od["kind"]) == kind:
			return od
	return OBSTACLE_CATALOG[0]

static func sanitize_slug(raw: String) -> String:
	var s: String = raw.strip_edges().to_lower()
	var out: String = ""
	for i in range(s.length()):
		var c: String = s.substr(i, 1)
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") or c == "_" or c == "-":
			out += c
		elif c == " ":
			if not out.ends_with("_") and out != "":
				out += "_"
	out = out.strip_edges()
	while out.ends_with("_"):
		out = out.substr(0, out.length() - 1)
	return out if out != "" else "untitled_map"

static func _vec2i_to_arr(v: Vector2i) -> Array:
	return [v.x, v.y]

static func _arr_to_vec2i(a: Variant, fallback: Vector2i = Vector2i.ZERO) -> Vector2i:
	if a is Vector2i:
		return a as Vector2i
	if a is Array and (a as Array).size() >= 2:
		var ar: Array = a as Array
		return Vector2i(int(ar[0]), int(ar[1]))
	return fallback

static func _color_to_hex(c: Color) -> String:
	return "#%s" % c.to_html(true)

static func _hex_to_color(raw: Variant, fallback: Color) -> Color:
	if raw is Color:
		return raw as Color
	if raw is String and str(raw) != "":
		return Color.from_string(str(raw), fallback)
	return fallback

# ------------------------------------------------------------------------------
# Blank Map & Resize Helpers
# ------------------------------------------------------------------------------

static func create_blank_map(w: int = 36, h: int = 24, title: String = "Untitled Crucible", biome_depth: int = 1) -> Dictionary:
	var mw: int = clampi(w, MIN_MAP_W, MAX_MAP_W)
	var mh: int = clampi(h, MIN_MAP_H, MAX_MAP_H)
	var walls: Dictionary = {}
	var elevation: Dictionary = {}
	for y in range(mh):
		for x in range(mw):
			var p := Vector2i(x, y)
			elevation[p] = 1
			if x < 2 or y < 2 or x >= mw - 2 or y >= mh - 2:
				walls[p] = "SOLID_STONE"

	var mid_y: int = int(mh / 2)
	var entry_p := Vector2i(3, maxi(3, mid_y - 2))
	var spawn_p := Vector2i(4, mid_y)
	var exit_p := Vector2i(mw - 4, mid_y)

	# Small raised entry landing alcove on West edge for immediate Hitman vantage feel
	for y in range(maxi(3, mid_y - 3), mini(mh - 3, mid_y + 4)):
		for x in range(2, mini(7, mw - 4)):
			elevation[Vector2i(x, y)] = 2
	var ramps: Dictionary = {}
	ramps[Vector2i(6, mid_y)] = Vector2i(1, 0)
	elevation[Vector2i(6, mid_y)] = 1

	var empty_vdiffs: Array[int] = []
	var empty_tags: Array[String] = []
	return {
		"version": SCHEMA_VERSION,
		"id": sanitize_slug(title),
		"title": title,
		"author": "Crucible Architect",
		"notes": "",
		"industrial_purpose": "",
		"biome_depth": clampi(biome_depth, 1, 18),
		"abyss_glow": "",
		"map_w": mw,
		"map_h": mh,
		"entry_pos": entry_p,
		"player_pos": spawn_p,
		"stairs_pos": exit_p,
		"walls": walls,
		"chasms": {},
		"wooden_bridges": {},
		"doors": {},
		"elevation": elevation,
		"ramps": ramps,
		"weak_ledges": {},
		"wall_hazards": {},
		"carpets": {},
		"floor_grates": {},
		"surfaces": {},
		"liquid_volume": {},
		"air_gases_init": {},
		"chandeliers": [],
		"traps": [],
		"obstacles": [],
		"props": [
			{"id": "p_braz_entry", "prop_kind": "BRAZIER", "name": "Entry Brazier", "pos": Vector2i(3, mini(mh - 4, mid_y + 2)), "min_diff": 1, "max_diff": 3},
			{"id": "p_braz_exit", "prop_kind": "BRAZIER", "name": "Exit Brazier", "pos": Vector2i(mw - 5, maxi(3, mid_y - 2)), "min_diff": 1, "max_diff": 3},
		],
		"monsters": [],
		"floor_scars": [],
		"decor_props": [],
		"clerestory_spots": [
			{"pos": spawn_p, "color": Color(0.84, 0.90, 1.0, 0.25)},
			{"pos": exit_p, "color": Color(1.0, 0.88, 0.62, 0.28)},
		],
		"scenic_landmarks": [],
		"room_meta": [],
		"accident_challenges": [],
		"difficulty_conditions": {"1": "CLEAR", "2": "CLEAR", "3": "OIL_SEEP"},
		"verified_diffs": empty_vdiffs,
		"verified_hash": "",
		"sim_verified_hash": "",
		"campaign_chapter": 0,
		"tags": empty_tags,
	}

static func resize_map(doc: Dictionary, new_w: int, new_h: int) -> Dictionary:
	var mw: int = clampi(new_w, MIN_MAP_W, MAX_MAP_W)
	var mh: int = clampi(new_h, MIN_MAP_H, MAX_MAP_H)
	var out: Dictionary = doc.duplicate(true)
	var old_w: int = int(doc.get("map_w", 36))
	var old_h: int = int(doc.get("map_h", 24))
	out["map_w"] = mw
	out["map_h"] = mh

	var new_walls: Dictionary = {}
	var new_elev: Dictionary = {}
	var old_walls: Dictionary = doc.get("walls", {})
	var old_elev: Dictionary = doc.get("elevation", {})

	for y in range(mh):
		for x in range(mw):
			var p := Vector2i(x, y)
			var is_rim: bool = (x < 2 or y < 2 or x >= mw - 2 or y >= mh - 2)
			if is_rim:
				new_walls[p] = "SOLID_STONE"
				new_elev[p] = 1
			elif x < old_w - 2 and y < old_h - 2 and x >= 2 and y >= 2:
				new_elev[p] = int(old_elev.get(p, 1))
				if old_walls.has(p):
					new_walls[p] = str(old_walls[p])
			else:
				new_elev[p] = 1

	out["walls"] = new_walls
	out["elevation"] = new_elev

	for dict_key in ["chasms", "wooden_bridges", "doors", "ramps", "weak_ledges", "wall_hazards", "carpets", "floor_grates", "surfaces", "liquid_volume", "air_gases_init"]:
		var src: Dictionary = doc.get(dict_key, {})
		var dst: Dictionary = {}
		for k in src.keys():
			var p: Vector2i = k as Vector2i
			if p.x >= 2 and p.y >= 2 and p.x < mw - 2 and p.y < mh - 2:
				if dict_key == "wall_hazards" or not new_walls.has(p):
					dst[p] = src[k]
		out[dict_key] = dst

	var clamp_pt := func(pt: Vector2i) -> Vector2i:
		return Vector2i(clampi(pt.x, 2, mw - 3), clampi(pt.y, 2, mh - 3))
	out["player_pos"] = clamp_pt.call(out.get("player_pos", Vector2i(4, int(mh / 2))))
	out["stairs_pos"] = clamp_pt.call(out.get("stairs_pos", Vector2i(mw - 4, int(mh / 2))))
	var ep: Vector2i = out.get("entry_pos", Vector2i(-1, -1))
	if ep != Vector2i(-1, -1):
		out["entry_pos"] = clamp_pt.call(ep)
	new_walls.erase(out["player_pos"])
	new_walls.erase(out["stairs_pos"])

	for arr_key in ["props", "monsters", "chandeliers", "traps", "obstacles", "floor_scars", "decor_props", "clerestory_spots", "scenic_landmarks"]:
		var filtered: Array = []
		for item in doc.get(arr_key, []):
			var d: Dictionary = (item as Dictionary).duplicate(true)
			var p: Vector2i = d.get("pos", Vector2i(-1, -1))
			if p.x >= 1 and p.y >= 1 and p.x < mw - 1 and p.y < mh - 1:
				filtered.append(d)
		out[arr_key] = filtered
	if doc.has("waterfall_flumes"):
		out["waterfall_flumes"] = (doc["waterfall_flumes"] as Array).duplicate(true)

	return out

# ------------------------------------------------------------------------------
# Import Existing DioramaLibrary Floor -> Canonical Map Maker Document
# ------------------------------------------------------------------------------

static func from_diorama_dict(raw: Dictionary, slug: String = "", biome_depth: int = 1) -> Dictionary:
	var mw: int = int(raw.get("map_w", 44))
	var mh: int = int(raw.get("map_h", 28))
	var title: String = str(raw.get("diorama_title", "Imported Diorama"))
	var did: String = str(raw.get("diorama_id", ""))
	var auto_purpose: String = str(get_chapter_industrial_profile(biome_depth).get("what_is_processed", ""))
	if did == "cistern_overlook":
		auto_purpose = "Outer abbey gatehouse & aqueduct intake routing mountain water runoff, boiling-oil choke points, and cargo lockhouses."
	elif did == "smelting_gallery":
		auto_purpose = "Upper supply & slag-smelting gallery moving ore carts, fuel conduits, and molten runoff down toward the deep foundry shafts."
	elif did == "crucible_spillway":
		auto_purpose = "Sunken cathedral-dam & twin abyssal spillway locks built to bottle up invading royal regiments before The Crucible Warden's furnace gate."
	var empty_vdiffs_d: Array[int] = []
	var empty_tags_d: Array[String] = []
	var doc: Dictionary = {
		"version": SCHEMA_VERSION,
		"id": sanitize_slug(slug if slug != "" else str(raw.get("diorama_id", title))),
		"title": title,
		"author": "Crucible Architect",
		"notes": "Imported from DioramaLibrary",
		"industrial_purpose": auto_purpose,
		"biome_depth": clampi(biome_depth, 1, 18),
		"abyss_glow": _color_to_hex(raw["abyss_glow_override"]) if raw.has("abyss_glow_override") and raw["abyss_glow_override"] is Color else "",
		"map_w": mw,
		"map_h": mh,
		"entry_pos": raw.get("entry_pos", Vector2i(-1, -1)),
		"player_pos": raw.get("player_pos", Vector2i(4, 9)),
		"stairs_pos": raw.get("stairs_pos", Vector2i(mw - 4, int(mh / 2))),
		"walls": (raw.get("walls", {}) as Dictionary).duplicate(true),
		"chasms": (raw.get("chasms", {}) as Dictionary).duplicate(true),
		"wooden_bridges": {},
		"doors": {},
		"elevation": (raw.get("elevation", {}) as Dictionary).duplicate(true),
		"ramps": (raw.get("ramps", {}) as Dictionary).duplicate(true),
		"weak_ledges": (raw.get("weak_ledges", {}) as Dictionary).duplicate(true),
		"wall_hazards": {},
		"carpets": (raw.get("carpets", {}) as Dictionary).duplicate(true),
		"floor_grates": (raw.get("floor_grates", {}) as Dictionary).duplicate(true),
		"surfaces": (raw.get("surfaces", {}) as Dictionary).duplicate(true),
		"liquid_volume": (raw.get("liquid_volume", {}) as Dictionary).duplicate(true),
		"air_gases_init": (raw.get("air_gases_init", {}) as Dictionary).duplicate(true),
		"chandeliers": [],
		"traps": [],
		"obstacles": [],
		"props": [],
		"monsters": [],
		"floor_scars": (raw.get("floor_scars", []) as Array).duplicate(true),
		"decor_props": (raw.get("decor_props", []) as Array).duplicate(true),
		"clerestory_spots": (raw.get("clerestory_spots", []) as Array).duplicate(true),
		"scenic_landmarks": (raw.get("scenic_landmarks", []) as Array).duplicate(true),
		"room_meta": (raw.get("room_meta", []) as Array).duplicate(true),
		"accident_challenges": (raw.get("accident_challenges", []) as Array).duplicate(true),
		"difficulty_conditions": {"1": "CLEAR", "2": "OIL_SEEP", "3": "VOLATILE_AIR"},
		"verified_diffs": empty_vdiffs_d,
		"verified_hash": "",
		"sim_verified_hash": "",
		"campaign_chapter": 0,
		"tags": empty_tags_d,
	}

	for bp in (raw.get("wooden_bridges", {}) as Dictionary).keys():
		doc["wooden_bridges"][bp] = true
	for dp in (raw.get("doors", {}) as Dictionary).keys():
		var d0: Dictionary = raw["doors"][dp]
		doc["doors"][dp] = {
			"material": str(d0.get("material", "WOOD")),
			"barred": bool(d0.get("barred", false)),
			"open": bool(d0.get("open", false)),
			"min_diff": 1,
			"max_diff": 3,
		}
	for whp in (raw.get("wall_hazards", {}) as Dictionary).keys():
		var wh0: Dictionary = raw["wall_hazards"][whp]
		doc["wall_hazards"][whp] = {
			"kind": str(wh0.get("kind", "WATER_GRATE")),
			"flow_dir": wh0.get("flow_dir", Vector2i(0, 1)),
			"continuous_flow": bool(wh0.get("continuous_flow", false)),
		}
	for ch0 in raw.get("chandeliers", []):
		doc["chandeliers"].append({
			"id": str(ch0.get("id", "chan_%d" % doc["chandeliers"].size())),
			"pos": ch0.get("pos", Vector2i(10, 10)),
			"winch_pos": ch0.get("winch_pos", Vector2i(8, 10)),
			"min_diff": int(ch0.get("min_diff", 1)),
			"max_diff": int(ch0.get("max_diff", 3)),
		})
	for tr0 in raw.get("traps", []):
		var td: Dictionary = {
			"pos": tr0.get("pos", Vector2i(10, 10)),
			"kind": str(tr0.get("kind", "PRESSURE_PLATE")),
			"revealed": bool(tr0.get("revealed", true)),
			"min_diff": int(tr0.get("min_diff", 1)),
			"max_diff": int(tr0.get("max_diff", 3)),
		}
		if tr0.has("nozzle_pos"):
			td["nozzle_pos"] = tr0["nozzle_pos"]
			td["jet_dir"] = tr0.get("jet_dir", Vector2i(0, -1))
			td["jet_kind"] = str(tr0.get("jet_kind", "WALL_FLAME_JET"))
		doc["traps"].append(td)
	for ob0 in raw.get("obstacles", []):
		doc["obstacles"].append((ob0 as Dictionary).duplicate(true))
	for pr0 in raw.get("props", []):
		doc["props"].append({
			"id": str(pr0.get("id", "prop_%d" % doc["props"].size())),
			"prop_kind": str(pr0.get("prop_kind", "OIL_CASK")),
			"name": str(pr0.get("name", "")),
			"pos": pr0.get("pos", Vector2i(6, 6)),
			"orientation": str(pr0.get("orientation", "NE")),
			"min_diff": int(pr0.get("min_diff", 1)),
			"max_diff": int(pr0.get("max_diff", 3)),
		})
	for mon0 in raw.get("monsters", []):
		var pts: Array = []
		for wp in mon0.get("patrol_pts", []):
			pts.append(wp as Vector2i)
		var md_imp: Dictionary = {
			"id": str(mon0.get("id", "mon_%d" % doc["monsters"].size())),
			"name": str(mon0.get("name", "Guard")),
			"archetype": str(mon0.get("archetype", "GOBLIN")),
			"pos": mon0.get("pos", Vector2i(10, 10)),
			"hp": int(mon0.get("hp", 14)),
			"atk": int(mon0.get("atk", 4)),
			"armor": int(mon0.get("armor", 1)),
			"is_overseer": bool(mon0.get("is_overseer", false)),
			"patrol_pts": pts,
			"min_diff": int(mon0.get("min_diff", 1)),
			"max_diff": int(mon0.get("max_diff", 3)),
		}
		var celem_imp: String = str(mon0.get("caster_elem", "")).strip_edges().to_upper()
		if celem_imp != "":
			md_imp["caster_elem"] = celem_imp
		doc["monsters"].append(md_imp)
	return doc

# ------------------------------------------------------------------------------
# Compile Canonical Map Doc -> Main._generate_and_build_floor() Dictionary
# ------------------------------------------------------------------------------

static func _passes_diff(item: Dictionary, difficulty: int) -> bool:
	var lo: int = int(item.get("min_diff", 1))
	var hi: int = int(item.get("max_diff", 3))
	return difficulty >= lo and difficulty <= hi

static func _make_prop_from_spec(spec: Dictionary, idx: int) -> Dictionary:
	var pid: String = str(spec.get("id", "mm_prop_%d" % idx))
	var pk: String = str(spec.get("prop_kind", "OIL_CASK"))
	var pos: Vector2i = spec.get("pos", Vector2i(5, 5))
	var nm: String = str(spec.get("name", ""))
	var out: Dictionary
	match pk:
		"BRAZIER": out = DungeonGenScript._make_brazier(pid, nm if nm != "" else "Forge Brazier", pos)
		"BOULDER": out = DungeonGenScript._make_boulder(pid, pos)
		"CRUMBLING_PILLAR": out = DungeonGenScript._make_pillar(pid, pos)
		"FORGE_ANVIL": out = DungeonGenScript._make_anvil(pid, pos)
		"PRISM":
			out = DungeonGenScript._make_prism(pid, pos)
			if spec.has("orientation"):
				out["orientation"] = str(spec["orientation"])
		"SHRINE": out = DungeonGenScript._make_shrine(pid, pos)
		"CROWN": out = DungeonGenScript._make_crown(pid, pos)
		_: out = DungeonGenScript._make_oil_cask(pid, pos)
	if nm != "":
		out["name"] = nm
	return out

static func _default_monster_stats(arch: String) -> Dictionary:
	match arch:
		"SHIELD_WARDEN": return {"name": "Iron Shield-Warden", "hp": 22, "atk": 5, "armor": 3}
		"FOUNDRY_BRUTE": return {"name": "Foundry Brute", "hp": 28, "atk": 6, "armor": 2}
		"MARKSMAN": return {"name": "Crucible Marksman", "hp": 13, "atk": 5, "armor": 1}
		"POWDER_BEARER": return {"name": "Powder-Bearer", "hp": 12, "atk": 4, "armor": 0}
		"ARC_ZEALOT": return {"name": "Arc Zealot", "hp": 15, "atk": 5, "armor": 1}
		"BOSS": return {"name": "Crucible Warden", "hp": 68, "atk": 7, "armor": 3}
		_: return {"name": "Foundry Skirmisher", "hp": 12, "atk": 4, "armor": 1}

static func compile_to_floor_gen(doc: Dictionary, difficulty: int = 1, rng: RandomNumberGenerator = null) -> Dictionary:
	var diff: int = clampi(difficulty, 1, 3)
	var diff_cfg: Dictionary = get_difficulty_cfg(diff)
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))

	var walls: Dictionary = (doc.get("walls", {}) as Dictionary).duplicate(true)
	var chasms: Dictionary = (doc.get("chasms", {}) as Dictionary).duplicate(true)
	var elevation: Dictionary = {}
	var raw_elev: Dictionary = doc.get("elevation", {})
	for y in range(mh):
		for x in range(mw):
			var p := Vector2i(x, y)
			elevation[p] = int(raw_elev.get(p, 1))
	var ramps: Dictionary = (doc.get("ramps", {}) as Dictionary).duplicate(true)
	var weak_ledges: Dictionary = (doc.get("weak_ledges", {}) as Dictionary).duplicate(true)
	var carpets: Dictionary = (doc.get("carpets", {}) as Dictionary).duplicate(true)
	var floor_grates: Dictionary = (doc.get("floor_grates", {}) as Dictionary).duplicate(true)
	var surfaces: Dictionary = (doc.get("surfaces", {}) as Dictionary).duplicate(true)
	var liquid_volume: Dictionary = (doc.get("liquid_volume", {}) as Dictionary).duplicate(true)
	var air_gases_init: Dictionary = (doc.get("air_gases_init", {}) as Dictionary).duplicate(true)

	var wooden_bridges: Dictionary = {}
	for bp in (doc.get("wooden_bridges", {}) as Dictionary).keys():
		var hp_b: int = 6 if diff == 1 else (4 if diff == 2 else 3)
		wooden_bridges[bp] = {"pos": bp, "hp": hp_b, "max_hp": hp_b, "burning": 0, "collapsed": false, "node": null}
		elevation[bp] = maxi(1, int(raw_elev.get(bp, 1)))
		chasms.erase(bp)

	var doors: Dictionary = {}
	for dp in (doc.get("doors", {}) as Dictionary).keys():
		var d0: Dictionary = doc["doors"][dp]
		if not _passes_diff(d0, diff):
			continue
		doors[dp] = {
			"pos": dp,
			"material": str(d0.get("material", "WOOD")),
			"open": bool(d0.get("open", false)),
			"barred": bool(d0.get("barred", false)),
			"node": null,
		}

	var wall_hazards: Dictionary = {}
	for whp in (doc.get("wall_hazards", {}) as Dictionary).keys():
		var wh0: Dictionary = doc["wall_hazards"][whp]
		var wkind: String = str(wh0.get("kind", "WATER_GRATE"))
		walls[whp] = wkind
		wall_hazards[whp] = {
			"pos": whp,
			"kind": wkind,
			"ruptured": false,
			"flow_dir": wh0.get("flow_dir", Vector2i(0, 1)),
			"continuous_flow": bool(wh0.get("continuous_flow", false)),
		}

	var chandeliers: Array = []
	for ch0 in doc.get("chandeliers", []):
		if not _passes_diff(ch0, diff):
			continue
		chandeliers.append({
			"id": str(ch0.get("id", "chan_%d" % chandeliers.size())),
			"pos": ch0.get("pos", Vector2i(10, 10)),
			"winch_pos": ch0.get("winch_pos", Vector2i(8, 10)),
			"dropped": false,
			"node": null,
		})

	var traps: Array = []
	for tr0 in doc.get("traps", []):
		if not _passes_diff(tr0, diff):
			continue
		var tk: String = str(tr0.get("kind", "PRESSURE_PLATE"))
		if tk == "PRESSURE_PLATE":
			traps.append(DungeonGenScript._make_pressure_plate(
				tr0.get("pos", Vector2i(10, 10)),
				tr0.get("nozzle_pos", tr0.get("pos", Vector2i(10, 10)) + Vector2i(0, 2)),
				tr0.get("jet_dir", Vector2i(0, -1)),
				str(tr0.get("jet_kind", "WALL_FLAME_JET"))
			))
		else:
			traps.append({
				"pos": tr0.get("pos", Vector2i(10, 10)),
				"kind": tk,
				"revealed": bool(tr0.get("revealed", true)),
				"disarmed": false,
				"node": null,
			})

	# Clockwork Foundry Obstacles (scaled by difficulty speed multiplier!)
	var obstacles: Array = []
	var spd_mult: float = float(diff_cfg.get("obstacle_speed_mult", 1.0))
	var crm_mult: float = float(diff_cfg.get("crumble_time_mult", 1.0))
	for ob_idx in range((doc.get("obstacles", []) as Array).size()):
		var ob0: Dictionary = doc["obstacles"][ob_idx]
		if not _passes_diff(ob0, diff):
			continue
		var okind: String = str(ob0.get("kind", "FLAME_VENT"))
		var odef: Dictionary = get_obstacle_def(okind)
		var base_period: float = maxf(0.8, float(ob0.get("period", odef["default_period"])))
		var base_active: float = maxf(0.25, float(ob0.get("active_dur", odef["default_active"])))
		var eff_period: float = base_period / spd_mult
		var eff_active: float = (base_active * crm_mult) if okind == "CRUMBLING_SLAB" else (base_active / spd_mult)
		var ob_rt: Dictionary = {
			"id": str(ob0.get("id", "obs_%d" % ob_idx)),
			"kind": okind,
			"pos": ob0.get("pos", Vector2i(10, 10)),
			"dir": ob0.get("dir", Vector2i(1, 0)),
			"length": clampi(int(ob0.get("length", odef["default_length"])), 1, 8),
			"period": maxf(0.75, eff_period),
			"active_dur": maxf(0.22, eff_active),
			"phase": float(ob0.get("phase", 0.0)),
			"damage": int(ob0.get("damage", odef["default_damage"])),
			"linked_switch_pos": ob0.get("linked_switch_pos", Vector2i(-1, -1)),
			"start_open": bool(ob0.get("start_open", false)),
			"difficulty": diff,
		}
		# Crumbling slabs and drawbridges sit on chasm elevation=1 decks; ensure base tile isn't a raw chasm!
		if okind == "CRUMBLING_SLAB" or okind == "DRAWBRIDGE":
			var op_c: Vector2i = ob_rt["pos"]
			chasms.erase(op_c)
			elevation[op_c] = int(raw_elev.get(op_c, 1))
			if int(elevation[op_c]) <= 0:
				elevation[op_c] = 1
		obstacles.append(ob_rt)

	var props: Array = []
	for p_i in range((doc.get("props", []) as Array).size()):
		var pr0: Dictionary = doc["props"][p_i]
		if not _passes_diff(pr0, diff):
			continue
		props.append(_make_prop_from_spec(pr0, p_i))

	var monsters: Array = []
	var overseer_ids: Array = []
	for m_i in range((doc.get("monsters", []) as Array).size()):
		var mon0: Dictionary = doc["monsters"][m_i]
		if not _passes_diff(mon0, diff):
			continue
		var arch: String = str(mon0.get("archetype", "GOBLIN"))
		var defs: Dictionary = _default_monster_stats(arch)
		var m_hp: int = int(mon0.get("hp", defs["hp"]))
		var m_atk: int = int(mon0.get("atk", defs["atk"]))
		var m_arm: int = int(mon0.get("armor", defs["armor"]))
		var mid: String = str(mon0.get("id", "mm_mon_%d" % m_i))
		var mnm: String = str(mon0.get("name", defs["name"]))
		var md: Dictionary = DungeonGenScript._make_monster(mid, mnm, arch, mon0.get("pos", Vector2i(10, 10)), m_hp, m_atk, m_arm)
		if bool(mon0.get("is_overseer", false)):
			md["is_overseer"] = true
			overseer_ids.append(mid)
		var celem_c: String = str(mon0.get("caster_elem", "")).strip_edges().to_upper()
		if celem_c != "":
			md["caster_elem"] = celem_c
		var ppts: Array = []
		for wp in mon0.get("patrol_pts", []):
			ppts.append(wp as Vector2i)
		if not ppts.is_empty():
			md["patrol_pts"] = ppts
		md["vision_mult"] = float(diff_cfg.get("enemy_vision_mult", 1.0))
		monsters.append(md)

	# Difficulty Crucible Condition lookup
	var cond_map: Dictionary = doc.get("difficulty_conditions", {})
	var cond_id: String = str(cond_map.get(str(diff), "CLEAR"))
	var active_cond: Dictionary = DioramaLibScript.CONDITIONS[0].duplicate(true)
	for c_def in DioramaLibScript.CONDITIONS:
		if str(c_def.get("id", "")) == cond_id:
			active_cond = c_def.duplicate(true)
			break

	var out: Dictionary = {
		"diorama_id": str(doc.get("id", "custom_map")),
		"diorama_title": "%s [%s]" % [str(doc.get("title", "Custom Map")), str(diff_cfg["name"])],
		"biome_depth": clampi(int(doc.get("biome_depth", 1)), 1, 18),
		"map_difficulty": diff,
		"map_w": mw,
		"map_h": mh,
		"walls": walls,
		"chasms": chasms,
		"wooden_bridges": wooden_bridges,
		"chandeliers": chandeliers,
		"doors": doors,
		"elevation": elevation,
		"ramps": ramps,
		"weak_ledges": weak_ledges,
		"wall_hazards": wall_hazards,
		"surfaces": surfaces,
		"liquid_volume": liquid_volume,
		"dormant_fluids": {},
		"air_gases_init": air_gases_init,
		"carpets": carpets,
		"floor_grates": floor_grates,
		"battle_scars": {},
		"floor_scars": (doc.get("floor_scars", []) as Array).duplicate(true),
		"decor_props": (doc.get("decor_props", []) as Array).duplicate(true),
		"clerestory_spots": (doc.get("clerestory_spots", []) as Array).duplicate(true),
		"scenic_landmarks": (doc.get("scenic_landmarks", []) as Array).duplicate(true),
		"waterfall_flumes": (doc.get("waterfall_flumes", []) as Array).duplicate(true),
		"entry_pos": doc.get("entry_pos", Vector2i(-1, -1)),
		"traps": traps,
		"obstacles": obstacles,
		"props": props,
		"monsters": monsters,
		"room_meta": (doc.get("room_meta", []) as Array).duplicate(true),
		"accident_challenges": (doc.get("accident_challenges", []) as Array).duplicate(true),
		"overseer_ids": overseer_ids,
		"player_pos": doc.get("player_pos", Vector2i(4, int(mh / 2))),
		"stairs_pos": doc.get("stairs_pos", Vector2i(mw - 4, int(mh / 2))),
		"crucible_condition": active_cond,
	}
	var ag_hex: String = str(doc.get("abyss_glow", ""))
	if ag_hex != "":
		out["abyss_glow_override"] = _hex_to_color(ag_hex, Color(0.09, 0.38, 0.48, 1.0))

	if cond_id != "CLEAR":
		var use_rng: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
		if rng == null:
			use_rng.seed = hash(str(doc.get("id", "map")) + "_" + str(diff))
		DioramaLibScript._apply_crucible_condition(out, active_cond, use_rng)

	return out

# ------------------------------------------------------------------------------
# Lossless Human-Readable JSON Serialization & Disk Persistence (`res://data/maps/`)
# ------------------------------------------------------------------------------

static func serialize_to_json_dict(doc: Dictionary) -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	var bridges: Dictionary = doc.get("wooden_bridges", {})
	var elev: Dictionary = doc.get("elevation", {})
	var ramps: Dictionary = doc.get("ramps", {})
	var weak_l: Dictionary = doc.get("weak_ledges", {})
	var carpets: Dictionary = doc.get("carpets", {})
	var grates: Dictionary = doc.get("floor_grates", {})

	var rows: Array = []
	for y in range(mh):
		var line: String = ""
		for x in range(mw):
			var p := Vector2i(x, y)
			var ch: String = "."
			if walls.has(p):
				var wk: String = str(walls[p])
				if wk == "CRACKED_WALL": ch = "C"
				elif wk == "PORTCULLIS_GATE": ch = "G"
				else: ch = "#"
			elif chasms.has(p):
				ch = "X"
			elif bridges.has(p):
				ch = "B"
			elif ramps.has(p):
				var rd: Vector2i = ramps[p]
				if rd == Vector2i(1, 0): ch = ">"
				elif rd == Vector2i(-1, 0): ch = "<"
				elif rd == Vector2i(0, 1): ch = "v"
				else: ch = "^"
			elif weak_l.has(p):
				ch = "W"
			elif grates.has(p):
				ch = "~"
			elif carpets.has(p):
				ch = "r"
			else:
				var e_i: int = int(elev.get(p, 1))
				if e_i >= 4: ch = "4"
				elif e_i == 3: ch = "3"
				elif e_i == 2: ch = "2"
				elif e_i <= 0: ch = "0"
				else: ch = "."
			line += ch
		rows.append(line)

	var doors_arr: Array = []
	for dp in (doc.get("doors", {}) as Dictionary).keys():
		var d0: Dictionary = doc["doors"][dp]
		doors_arr.append({
			"pos": _vec2i_to_arr(dp),
			"material": str(d0.get("material", "WOOD")),
			"barred": bool(d0.get("barred", false)),
			"open": bool(d0.get("open", false)),
			"min_diff": int(d0.get("min_diff", 1)),
			"max_diff": int(d0.get("max_diff", 3)),
		})

	var wh_arr: Array = []
	for whp in (doc.get("wall_hazards", {}) as Dictionary).keys():
		var wh0: Dictionary = doc["wall_hazards"][whp]
		var wh_out: Dictionary = {
			"pos": _vec2i_to_arr(whp),
			"kind": str(wh0.get("kind", "WATER_GRATE")),
			"flow_dir": _vec2i_to_arr(wh0.get("flow_dir", Vector2i(0, 1))),
		}
		if bool(wh0.get("continuous_flow", false)):
			wh_out["continuous_flow"] = true
		wh_arr.append(wh_out)

	var surf_arr: Array = []
	var lv: Dictionary = doc.get("liquid_volume", {})
	for sp in (doc.get("surfaces", {}) as Dictionary).keys():
		surf_arr.append({
			"pos": _vec2i_to_arr(sp),
			"kind": str(doc["surfaces"][sp]),
			"vol": int(lv.get(sp, 2)),
		})

	var gas_arr: Array = []
	for gp in (doc.get("air_gases_init", {}) as Dictionary).keys():
		gas_arr.append({"pos": _vec2i_to_arr(gp), "turns": int(doc["air_gases_init"][gp])})

	var chans_arr: Array = []
	for ch0 in doc.get("chandeliers", []):
		chans_arr.append({
			"id": str(ch0.get("id", "chan")),
			"pos": _vec2i_to_arr(ch0.get("pos", Vector2i.ZERO)),
			"winch_pos": _vec2i_to_arr(ch0.get("winch_pos", Vector2i.ZERO)),
			"min_diff": int(ch0.get("min_diff", 1)),
			"max_diff": int(ch0.get("max_diff", 3)),
		})

	var traps_arr: Array = []
	for tr0 in doc.get("traps", []):
		var td: Dictionary = {
			"pos": _vec2i_to_arr(tr0.get("pos", Vector2i.ZERO)),
			"kind": str(tr0.get("kind", "PRESSURE_PLATE")),
			"revealed": bool(tr0.get("revealed", true)),
			"min_diff": int(tr0.get("min_diff", 1)),
			"max_diff": int(tr0.get("max_diff", 3)),
		}
		if tr0.has("nozzle_pos"):
			td["nozzle_pos"] = _vec2i_to_arr(tr0["nozzle_pos"])
			td["jet_dir"] = _vec2i_to_arr(tr0.get("jet_dir", Vector2i(0, -1)))
			td["jet_kind"] = str(tr0.get("jet_kind", "WALL_FLAME_JET"))
		traps_arr.append(td)

	var obs_arr: Array = []
	for ob0 in doc.get("obstacles", []):
		obs_arr.append({
			"id": str(ob0.get("id", "obs")),
			"kind": str(ob0.get("kind", "FLAME_VENT")),
			"pos": _vec2i_to_arr(ob0.get("pos", Vector2i.ZERO)),
			"dir": _vec2i_to_arr(ob0.get("dir", Vector2i(1, 0))),
			"length": int(ob0.get("length", 3)),
			"period": float(ob0.get("period", 3.4)),
			"active_dur": float(ob0.get("active_dur", 1.1)),
			"phase": float(ob0.get("phase", 0.0)),
			"damage": int(ob0.get("damage", 6)),
			"linked_switch_pos": _vec2i_to_arr(ob0.get("linked_switch_pos", Vector2i(-1, -1))),
			"start_open": bool(ob0.get("start_open", false)),
			"min_diff": int(ob0.get("min_diff", 1)),
			"max_diff": int(ob0.get("max_diff", 3)),
		})

	var props_arr: Array = []
	for pr0 in doc.get("props", []):
		props_arr.append({
			"id": str(pr0.get("id", "prop")),
			"prop_kind": str(pr0.get("prop_kind", "OIL_CASK")),
			"name": str(pr0.get("name", "")),
			"pos": _vec2i_to_arr(pr0.get("pos", Vector2i.ZERO)),
			"orientation": str(pr0.get("orientation", "NE")),
			"min_diff": int(pr0.get("min_diff", 1)),
			"max_diff": int(pr0.get("max_diff", 3)),
		})

	var mons_arr: Array = []
	for mon0 in doc.get("monsters", []):
		var pts_j: Array = []
		for wp in mon0.get("patrol_pts", []):
			pts_j.append(_vec2i_to_arr(wp))
		var md_j: Dictionary = {
			"id": str(mon0.get("id", "mon")),
			"name": str(mon0.get("name", "Guard")),
			"archetype": str(mon0.get("archetype", "GOBLIN")),
			"pos": _vec2i_to_arr(mon0.get("pos", Vector2i.ZERO)),
			"hp": int(mon0.get("hp", 14)),
			"atk": int(mon0.get("atk", 4)),
			"armor": int(mon0.get("armor", 1)),
			"is_overseer": bool(mon0.get("is_overseer", false)),
			"patrol_pts": pts_j,
			"min_diff": int(mon0.get("min_diff", 1)),
			"max_diff": int(mon0.get("max_diff", 3)),
		}
		var celem_j: String = str(mon0.get("caster_elem", "")).strip_edges().to_upper()
		if celem_j != "":
			md_j["caster_elem"] = celem_j
		mons_arr.append(md_j)

	var clere_arr: Array = []
	for cl0 in doc.get("clerestory_spots", []):
		clere_arr.append({
			"pos": _vec2i_to_arr(cl0.get("pos", Vector2i.ZERO)),
			"color": _color_to_hex(cl0.get("color", Color(0.84, 0.90, 1.0, 0.25))),
		})

	var scars_arr: Array = []
	for sc0 in doc.get("floor_scars", []):
		scars_arr.append({"pos": _vec2i_to_arr(sc0.get("pos", Vector2i.ZERO)), "kind": str(sc0.get("kind", "RUBBLE"))})

	var decor_arr: Array = []
	for dp0 in doc.get("decor_props", []):
		var off0: Vector2 = dp0.get("offset", Vector2.ZERO)
		decor_arr.append({"pos": _vec2i_to_arr(dp0.get("pos", Vector2i.ZERO)), "kind": str(dp0.get("kind", "CRATE_STACK")), "offset": [off0.x, off0.y]})

	var scenic_arr: Array = []
	for sl0 in doc.get("scenic_landmarks", []):
		var sl_out: Dictionary = {
			"kind": str(sl0.get("kind", "ROSE_WINDOW")),
			"pos": _vec2i_to_arr(sl0.get("pos", Vector2i.ZERO)),
			"dir": _vec2i_to_arr(sl0.get("dir", Vector2i(0, 1))),
			"color_kind": str(sl0.get("color_kind", "GOLD")),
			"axis": str(sl0.get("axis", "Z")),
			"scale": float(sl0.get("scale", 1.0)),
		}
		if sl0.has("length"):
			sl_out["length"] = int(sl0.get("length", 1))
		scenic_arr.append(sl_out)

	var rmeta_arr: Array = []
	for rm0 in doc.get("room_meta", []):
		var rr: Rect2i = rm0.get("rect", Rect2i(0, 0, 4, 4))
		rmeta_arr.append({"name": str(rm0.get("name", "Room")), "rect": [rr.position.x, rr.position.y, rr.size.x, rr.size.y]})

	var elev_overrides: Array = []
	var doors_d: Dictionary = doc.get("doors", {})
	for p_e in elev.keys():
		var ep: Vector2i = p_e as Vector2i
		var ev: int = int(elev[ep])
		var is_special_d1: bool = carpets.has(ep) or grates.has(ep) or doors_d.has(ep) or ramps.has(ep) or bridges.has(ep)
		var is_special_wl: bool = weak_l.has(ep) and ev != 2
		if (ev != 1 and is_special_d1) or is_special_wl:
			elev_overrides.append({"pos": _vec2i_to_arr(ep), "elev": ev})

	var flumes_arr: Array = []
	for fl0 in doc.get("waterfall_flumes", []):
		var ent_j: Array = []
		for et0 in fl0.get("entry_tiles", []):
			ent_j.append(_vec2i_to_arr(et0))
		var wp_j: Array = []
		for wt0 in fl0.get("waypoints", []):
			wp_j.append(_vec2i_to_arr(wt0))
		var fl_out: Dictionary = {
			"id": str(fl0.get("id", "flume")),
			"source_hazard": _vec2i_to_arr(fl0.get("source_hazard", Vector2i(-1, -1))),
			"entry_tiles": ent_j,
			"waypoints": wp_j,
			"landing_tile": _vec2i_to_arr(fl0.get("landing_tile", Vector2i(0, 0))),
		}
		if fl0.has("secret_window_u"):
			var swu_in: Array = fl0.get("secret_window_u", [])
			var swu_j: Array = []
			for uv in swu_in:
				swu_j.append(float(uv))
			fl_out["secret_window_u"] = swu_j
		if fl0.has("secret_waypoints"):
			var swp_j: Array = []
			for swt0 in fl0.get("secret_waypoints", []):
				swp_j.append(_vec2i_to_arr(swt0))
			fl_out["secret_waypoints"] = swp_j
		if fl0.has("secret_landing_tile"):
			fl_out["secret_landing_tile"] = _vec2i_to_arr(fl0.get("secret_landing_tile", Vector2i(-1, -1)))
		if fl0.has("secret_prompt"):
			fl_out["secret_prompt"] = str(fl0.get("secret_prompt", ""))
		if fl0.has("side_entry_tiles"):
			var se_j: Array = []
			for set0 in fl0.get("side_entry_tiles", []):
				se_j.append(_vec2i_to_arr(set0))
			fl_out["side_entry_tiles"] = se_j
		flumes_arr.append(fl_out)

	var out_j: Dictionary = {
		"version": SCHEMA_VERSION,
		"id": str(doc.get("id", "untitled_map")),
		"title": str(doc.get("title", "Untitled Crucible")),
		"author": str(doc.get("author", "Crucible Architect")),
		"notes": str(doc.get("notes", "")),
		"industrial_purpose": str(doc.get("industrial_purpose", "")),
		"biome_depth": int(doc.get("biome_depth", 1)),
		"abyss_glow": str(doc.get("abyss_glow", "")),
		"map_w": mw,
		"map_h": mh,
		"entry_pos": _vec2i_to_arr(doc.get("entry_pos", Vector2i(-1, -1))),
		"player_pos": _vec2i_to_arr(doc.get("player_pos", Vector2i(4, int(mh / 2)))),
		"stairs_pos": _vec2i_to_arr(doc.get("stairs_pos", Vector2i(mw - 4, int(mh / 2)))),
		"terrain_rows": rows,
		"elev_overrides": elev_overrides,
		"doors": doors_arr,
		"wall_hazards": wh_arr,
		"surfaces": surf_arr,
		"air_gases": gas_arr,
		"chandeliers": chans_arr,
		"traps": traps_arr,
		"obstacles": obs_arr,
		"props": props_arr,
		"monsters": mons_arr,
		"clerestory_spots": clere_arr,
		"scenic_landmarks": scenic_arr,
		"waterfall_flumes": flumes_arr,
		"floor_scars": scars_arr,
		"decor_props": decor_arr,
		"room_meta": rmeta_arr,
		"accident_challenges": doc.get("accident_challenges", []),
		"difficulty_conditions": doc.get("difficulty_conditions", {"1": "CLEAR", "2": "CLEAR", "3": "OIL_SEEP"}),
	}
	var vdiffs_j: Array[int] = []
	var raw_vd_j: Variant = doc.get("verified_diffs", [])
	if raw_vd_j is Array:
		for vd in (raw_vd_j as Array):
			var vdi: int = int(vd)
			if vdi >= 1 and vdi <= 3 and not vdiffs_j.has(vdi):
				vdiffs_j.append(vdi)
		vdiffs_j.sort()
	if not vdiffs_j.is_empty():
		out_j["verified_diffs"] = vdiffs_j
	var vhash_j: String = str(doc.get("verified_hash", "")).strip_edges()
	if vhash_j != "":
		out_j["verified_hash"] = vhash_j
	var svhash_j: String = str(doc.get("sim_verified_hash", "")).strip_edges()
	if svhash_j != "":
		out_j["sim_verified_hash"] = svhash_j
	var cchap_j: int = clampi(int(doc.get("campaign_chapter", 0)), 0, 6)
	if cchap_j > 0:
		out_j["campaign_chapter"] = cchap_j
	var tags_j: Array[String] = []
	var raw_tg_j: Variant = doc.get("tags", [])
	if raw_tg_j is Array:
		for tg in (raw_tg_j as Array):
			var tgs: String = str(tg).strip_edges()
			if tgs != "" and not tags_j.has(tgs):
				tags_j.append(tgs)
	if not tags_j.is_empty():
		out_j["tags"] = tags_j
	return out_j

static func deserialize_from_json_dict(j: Dictionary) -> Dictionary:
	var rows: Array = j.get("terrain_rows", [])
	var mh: int = maxi(MIN_MAP_H, rows.size()) if not rows.is_empty() else int(j.get("map_h", 24))
	var mw: int = maxi(MIN_MAP_W, str(rows[0]).length()) if not rows.is_empty() else int(j.get("map_w", 36))

	var walls: Dictionary = {}
	var chasms: Dictionary = {}
	var bridges: Dictionary = {}
	var elevation: Dictionary = {}
	var ramps: Dictionary = {}
	var weak_ledges: Dictionary = {}
	var carpets: Dictionary = {}
	var floor_grates: Dictionary = {}

	for y in range(mh):
		var line: String = str(rows[y]) if y < rows.size() else ""
		for x in range(mw):
			var p := Vector2i(x, y)
			var ch: String = line.substr(x, 1) if x < line.length() else "#"
			elevation[p] = 1
			match ch:
				"#": walls[p] = "SOLID_STONE"
				"C": walls[p] = "CRACKED_WALL"
				"G": walls[p] = "PORTCULLIS_GATE"
				"4": elevation[p] = 4
				"3": elevation[p] = 3
				"2": elevation[p] = 2
				"W":
					elevation[p] = 2
					weak_ledges[p] = true
				"0": elevation[p] = 0
				"X":
					chasms[p] = true
					elevation[p] = 0
				"B":
					bridges[p] = true
					elevation[p] = 1
				">": ramps[p] = Vector2i(1, 0)
				"<": ramps[p] = Vector2i(-1, 0)
				"v": ramps[p] = Vector2i(0, 1)
				"^": ramps[p] = Vector2i(0, -1)
				"~": floor_grates[p] = {"steam": true}
				"r": carpets[p] = true

	for eo in j.get("elev_overrides", []):
		elevation[_arr_to_vec2i(eo.get("pos", [0, 0]))] = int(eo.get("elev", 1))

	var doors: Dictionary = {}
	for d0 in j.get("doors", []):
		var dp: Vector2i = _arr_to_vec2i(d0.get("pos", [0, 0]))
		doors[dp] = {
			"material": str(d0.get("material", "WOOD")),
			"barred": bool(d0.get("barred", false)),
			"open": bool(d0.get("open", false)),
			"min_diff": int(d0.get("min_diff", 1)),
			"max_diff": int(d0.get("max_diff", 3)),
		}

	var wall_hazards: Dictionary = {}
	for wh0 in j.get("wall_hazards", []):
		var wp: Vector2i = _arr_to_vec2i(wh0.get("pos", [0, 0]))
		var wk: String = str(wh0.get("kind", "WATER_GRATE"))
		walls[wp] = wk
		wall_hazards[wp] = {
			"kind": wk,
			"flow_dir": _arr_to_vec2i(wh0.get("flow_dir", [0, 1]), Vector2i(0, 1)),
			"continuous_flow": bool(wh0.get("continuous_flow", false)),
		}

	var surfaces: Dictionary = {}
	var liquid_volume: Dictionary = {}
	for s0 in j.get("surfaces", []):
		var sp: Vector2i = _arr_to_vec2i(s0.get("pos", [0, 0]))
		surfaces[sp] = str(s0.get("kind", "WET"))
		liquid_volume[sp] = int(s0.get("vol", 2))

	var air_gases: Dictionary = {}
	for g0 in j.get("air_gases", []):
		air_gases[_arr_to_vec2i(g0.get("pos", [0, 0]))] = int(g0.get("turns", 6))

	var chans: Array = []
	for ch0 in j.get("chandeliers", []):
		chans.append({
			"id": str(ch0.get("id", "chan_%d" % chans.size())),
			"pos": _arr_to_vec2i(ch0.get("pos", [6, 6])),
			"winch_pos": _arr_to_vec2i(ch0.get("winch_pos", [4, 6])),
			"min_diff": int(ch0.get("min_diff", 1)),
			"max_diff": int(ch0.get("max_diff", 3)),
		})

	var traps: Array = []
	for tr0 in j.get("traps", []):
		var td: Dictionary = {
			"pos": _arr_to_vec2i(tr0.get("pos", [6, 6])),
			"kind": str(tr0.get("kind", "PRESSURE_PLATE")),
			"revealed": bool(tr0.get("revealed", true)),
			"min_diff": int(tr0.get("min_diff", 1)),
			"max_diff": int(tr0.get("max_diff", 3)),
		}
		if tr0.has("nozzle_pos"):
			td["nozzle_pos"] = _arr_to_vec2i(tr0["nozzle_pos"])
			td["jet_dir"] = _arr_to_vec2i(tr0.get("jet_dir", [0, -1]), Vector2i(0, -1))
			td["jet_kind"] = str(tr0.get("jet_kind", "WALL_FLAME_JET"))
		traps.append(td)

	var obstacles: Array = []
	for ob0 in j.get("obstacles", []):
		var ok: String = str(ob0.get("kind", "FLAME_VENT"))
		var odef: Dictionary = get_obstacle_def(ok)
		obstacles.append({
			"id": str(ob0.get("id", "obs_%d" % obstacles.size())),
			"kind": ok,
			"pos": _arr_to_vec2i(ob0.get("pos", [6, 6])),
			"dir": _arr_to_vec2i(ob0.get("dir", [1, 0]), Vector2i(1, 0)),
			"length": int(ob0.get("length", odef["default_length"])),
			"period": float(ob0.get("period", odef["default_period"])),
			"active_dur": float(ob0.get("active_dur", odef["default_active"])),
			"phase": float(ob0.get("phase", 0.0)),
			"damage": int(ob0.get("damage", odef["default_damage"])),
			"linked_switch_pos": _arr_to_vec2i(ob0.get("linked_switch_pos", [-1, -1]), Vector2i(-1, -1)),
			"start_open": bool(ob0.get("start_open", false)),
			"min_diff": int(ob0.get("min_diff", 1)),
			"max_diff": int(ob0.get("max_diff", 3)),
		})

	var props: Array = []
	for pr0 in j.get("props", []):
		props.append({
			"id": str(pr0.get("id", "prop_%d" % props.size())),
			"prop_kind": str(pr0.get("prop_kind", "OIL_CASK")),
			"name": str(pr0.get("name", "")),
			"pos": _arr_to_vec2i(pr0.get("pos", [6, 6])),
			"orientation": str(pr0.get("orientation", "NE")),
			"min_diff": int(pr0.get("min_diff", 1)),
			"max_diff": int(pr0.get("max_diff", 3)),
		})

	var mons: Array = []
	for mon0 in j.get("monsters", []):
		var ppts: Array = []
		for wp in mon0.get("patrol_pts", []):
			ppts.append(_arr_to_vec2i(wp))
		var md_d: Dictionary = {
			"id": str(mon0.get("id", "mon_%d" % mons.size())),
			"name": str(mon0.get("name", "Guard")),
			"archetype": str(mon0.get("archetype", "GOBLIN")),
			"pos": _arr_to_vec2i(mon0.get("pos", [10, 10])),
			"hp": int(mon0.get("hp", 14)),
			"atk": int(mon0.get("atk", 4)),
			"armor": int(mon0.get("armor", 1)),
			"is_overseer": bool(mon0.get("is_overseer", false)),
			"patrol_pts": ppts,
			"min_diff": int(mon0.get("min_diff", 1)),
			"max_diff": int(mon0.get("max_diff", 3)),
		}
		var celem_d: String = str(mon0.get("caster_elem", "")).strip_edges().to_upper()
		if celem_d != "":
			md_d["caster_elem"] = celem_d
		mons.append(md_d)

	var clere: Array = []
	for cl0 in j.get("clerestory_spots", []):
		clere.append({
			"pos": _arr_to_vec2i(cl0.get("pos", [6, 6])),
			"color": _hex_to_color(cl0.get("color", ""), Color(0.84, 0.90, 1.0, 0.25)),
		})

	var scars: Array = []
	for sc0 in j.get("floor_scars", []):
		scars.append({"pos": _arr_to_vec2i(sc0.get("pos", [6, 6])), "kind": str(sc0.get("kind", "RUBBLE"))})

	var decor_d: Array = []
	for dp0 in j.get("decor_props", []):
		var off_a: Variant = dp0.get("offset", [0.0, 0.0])
		var off_v := Vector2.ZERO
		if off_a is Array and (off_a as Array).size() >= 2:
			off_v = Vector2(float((off_a as Array)[0]), float((off_a as Array)[1]))
		decor_d.append({"pos": _arr_to_vec2i(dp0.get("pos", [2, 2])), "kind": str(dp0.get("kind", "CRATE_STACK")), "offset": off_v})

	var scenic_d: Array = []
	for sl0 in j.get("scenic_landmarks", []):
		var sl_in: Dictionary = {
			"kind": str(sl0.get("kind", "ROSE_WINDOW")),
			"pos": _arr_to_vec2i(sl0.get("pos", [6, 6])),
			"dir": _arr_to_vec2i(sl0.get("dir", [0, 1]), Vector2i(0, 1)),
			"color_kind": str(sl0.get("color_kind", "GOLD")),
			"axis": str(sl0.get("axis", "Z")),
			"scale": float(sl0.get("scale", 1.0)),
		}
		if sl0.has("length"):
			sl_in["length"] = int(sl0.get("length", 1))
		scenic_d.append(sl_in)

	var flumes_d: Array = []
	for fl0 in j.get("waterfall_flumes", []):
		var ent_v: Array = []
		for et0 in fl0.get("entry_tiles", []):
			ent_v.append(_arr_to_vec2i(et0))
		var wp_v: Array = []
		for wt0 in fl0.get("waypoints", []):
			wp_v.append(_arr_to_vec2i(wt0))
		var fl_in: Dictionary = {
			"id": str(fl0.get("id", "flume")),
			"source_hazard": _arr_to_vec2i(fl0.get("source_hazard", [-1, -1]), Vector2i(-1, -1)),
			"entry_tiles": ent_v,
			"waypoints": wp_v,
			"landing_tile": _arr_to_vec2i(fl0.get("landing_tile", [0, 0])),
		}
		if fl0.has("secret_window_u"):
			var swu_v: Array = []
			for uv in fl0.get("secret_window_u", []):
				swu_v.append(float(uv))
			fl_in["secret_window_u"] = swu_v
		if fl0.has("secret_waypoints"):
			var swp_v: Array = []
			for swt0 in fl0.get("secret_waypoints", []):
				swp_v.append(_arr_to_vec2i(swt0))
			fl_in["secret_waypoints"] = swp_v
		if fl0.has("secret_landing_tile"):
			fl_in["secret_landing_tile"] = _arr_to_vec2i(fl0.get("secret_landing_tile", [-1, -1]), Vector2i(-1, -1))
		if fl0.has("secret_prompt"):
			fl_in["secret_prompt"] = str(fl0.get("secret_prompt", ""))
		if fl0.has("side_entry_tiles"):
			var se_v: Array = []
			for set0 in fl0.get("side_entry_tiles", []):
				se_v.append(_arr_to_vec2i(set0))
			fl_in["side_entry_tiles"] = se_v
		flumes_d.append(fl_in)

	var rmeta_d: Array = []
	for rm0 in j.get("room_meta", []):
		var ra: Variant = rm0.get("rect", [2, 2, 4, 4])
		var rv := Rect2i(2, 2, 4, 4)
		if ra is Array and (ra as Array).size() >= 4:
			rv = Rect2i(int((ra as Array)[0]), int((ra as Array)[1]), int((ra as Array)[2]), int((ra as Array)[3]))
		rmeta_d.append({"name": str(rm0.get("name", "Room")), "rect": rv})

	var vdiffs_d: Array[int] = []
	var raw_vd_d: Variant = j.get("verified_diffs", [])
	if raw_vd_d is Array:
		for vd in (raw_vd_d as Array):
			var vdi: int = int(vd)
			if vdi >= 1 and vdi <= 3 and not vdiffs_d.has(vdi):
				vdiffs_d.append(vdi)
		vdiffs_d.sort()
	var tags_d: Array[String] = []
	var raw_tg_d: Variant = j.get("tags", [])
	if raw_tg_d is Array:
		for tg in (raw_tg_d as Array):
			var tgs: String = str(tg).strip_edges()
			if tgs != "" and not tags_d.has(tgs):
				tags_d.append(tgs)

	return {
		"version": int(j.get("version", SCHEMA_VERSION)),
		"id": str(j.get("id", "untitled_map")),
		"title": str(j.get("title", "Untitled Crucible")),
		"author": str(j.get("author", "Crucible Architect")),
		"notes": str(j.get("notes", "")),
		"industrial_purpose": str(j.get("industrial_purpose", "")),
		"biome_depth": clampi(int(j.get("biome_depth", 1)), 1, 18),
		"abyss_glow": str(j.get("abyss_glow", "")),
		"map_w": mw,
		"map_h": mh,
		"entry_pos": _arr_to_vec2i(j.get("entry_pos", [-1, -1]), Vector2i(-1, -1)),
		"player_pos": _arr_to_vec2i(j.get("player_pos", [4, int(mh / 2)]), Vector2i(4, int(mh / 2))),
		"stairs_pos": _arr_to_vec2i(j.get("stairs_pos", [mw - 4, int(mh / 2)]), Vector2i(mw - 4, int(mh / 2))),
		"walls": walls,
		"chasms": chasms,
		"wooden_bridges": bridges,
		"doors": doors,
		"elevation": elevation,
		"ramps": ramps,
		"weak_ledges": weak_ledges,
		"wall_hazards": wall_hazards,
		"carpets": carpets,
		"floor_grates": floor_grates,
		"surfaces": surfaces,
		"liquid_volume": liquid_volume,
		"air_gases_init": air_gases,
		"chandeliers": chans,
		"traps": traps,
		"obstacles": obstacles,
		"props": props,
		"monsters": mons,
		"floor_scars": scars,
		"decor_props": decor_d,
		"clerestory_spots": clere,
		"scenic_landmarks": scenic_d,
		"waterfall_flumes": flumes_d,
		"room_meta": rmeta_d,
		"accident_challenges": j.get("accident_challenges", []),
		"difficulty_conditions": j.get("difficulty_conditions", {"1": "CLEAR", "2": "CLEAR", "3": "OIL_SEEP"}),
		"verified_diffs": vdiffs_d,
		"verified_hash": str(j.get("verified_hash", "")).strip_edges(),
		"sim_verified_hash": str(j.get("sim_verified_hash", "")).strip_edges(),
		"campaign_chapter": clampi(int(j.get("campaign_chapter", 0)), 0, 6),
		"tags": tags_d,
	}

static func compute_blueprint_hash(doc: Dictionary) -> String:
	var ser: Dictionary = serialize_to_json_dict(doc)
	for strip_k in ["title", "author", "notes", "room_meta", "floor_scars", "decor_props", "verified_diffs", "verified_hash", "sim_verified_hash", "tags", "campaign_chapter"]:
		ser.erase(strip_k)
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(JSON.stringify(ser, "", true).to_utf8_buffer())
	return ctx.finish().hex_encode().substr(0, 16)

static func is_clear_verified_valid(doc: Dictionary) -> bool:
	var raw_vd: Variant = doc.get("verified_diffs", [])
	if not (raw_vd is Array) or (raw_vd as Array).is_empty():
		return false
	var vhash: String = str(doc.get("verified_hash", "")).strip_edges()
	if vhash == "":
		return false
	return vhash == compute_blueprint_hash(doc)

static func is_sim_verified_valid(doc: Dictionary) -> bool:
	var svhash: String = str(doc.get("sim_verified_hash", "")).strip_edges()
	if svhash == "":
		return false
	return svhash == compute_blueprint_hash(doc)

static func _is_res_maps_writable() -> bool:
	var abs_dir: String = ProjectSettings.globalize_path(MAPS_DIR)
	if abs_dir == "" or abs_dir.begins_with("res://"):
		return false
	if OS.has_feature("template") and not DirAccess.dir_exists_absolute(abs_dir):
		return false
	if not DirAccess.dir_exists_absolute(abs_dir):
		if DirAccess.make_dir_recursive_absolute(abs_dir) != OK:
			return false
	var probe_path: String = abs_dir.path_join(".kc_write_probe_%d_%d.tmp" % [OS.get_process_id(), Time.get_ticks_usec()])
	var fa := FileAccess.open(probe_path, FileAccess.WRITE)
	if fa == null:
		return false
	fa.close()
	DirAccess.remove_absolute(probe_path)
	return true

static func _resolve_existing_map_path(uri_or_path: String) -> String:
	if uri_or_path == "":
		return ""
	var abs_p: String = ProjectSettings.globalize_path(uri_or_path) if (uri_or_path.begins_with("res://") or uri_or_path.begins_with("user://")) else uri_or_path
	if FileAccess.file_exists(abs_p):
		return abs_p
	if FileAccess.file_exists(uri_or_path):
		return uri_or_path
	return ""

static func save_map_json(doc: Dictionary, slug: String = "", scope: String = "auto") -> Dictionary:
	var use_slug: String = sanitize_slug(slug if slug != "" else str(doc.get("id", doc.get("title", "untitled_map"))))
	doc["id"] = use_slug
	var use_user: bool = false
	match scope:
		"user":
			use_user = true
		"builtin":
			use_user = false
		_:
			use_user = not _is_res_maps_writable()
	var base_uri: String = USER_MAPS_DIR if use_user else MAPS_DIR
	var source_tag: String = "user" if use_user else "builtin"
	var abs_dir: String = ProjectSettings.globalize_path(base_uri)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var abs_path: String = abs_dir.path_join("%s.json" % use_slug)
	var payload: Dictionary = serialize_to_json_dict(doc)
	var txt: String = JSON.stringify(payload, "\t")
	var fa := FileAccess.open(abs_path, FileAccess.WRITE)
	if fa == null and scope == "auto" and not use_user:
		use_user = true
		base_uri = USER_MAPS_DIR
		source_tag = "user"
		abs_dir = ProjectSettings.globalize_path(base_uri)
		DirAccess.make_dir_recursive_absolute(abs_dir)
		abs_path = abs_dir.path_join("%s.json" % use_slug)
		fa = FileAccess.open(abs_path, FileAccess.WRITE)
	if fa == null:
		return {
			"ok": false,
			"path": abs_path,
			"res_path": "%s/%s.json" % [base_uri, use_slug],
			"slug": use_slug,
			"source": source_tag,
			"error": "Failed to open file for writing: %s" % abs_path,
		}
	fa.store_string(txt)
	fa.close()
	return {
		"ok": true,
		"path": abs_path,
		"res_path": "%s/%s.json" % [base_uri, use_slug],
		"slug": use_slug,
		"source": source_tag,
	}

static func load_map_json(path_or_slug: String) -> Dictionary:
	var raw_arg: String = path_or_slug.strip_edges()
	if raw_arg == "":
		return {}
	var resolved: String = ""
	if raw_arg.ends_with(".json"):
		resolved = _resolve_existing_map_path(raw_arg)
	else:
		var sl: String = sanitize_slug(raw_arg)
		resolved = _resolve_existing_map_path("%s/%s.json" % [USER_MAPS_DIR, sl])
		if resolved == "":
			resolved = _resolve_existing_map_path("%s/%s.json" % [MAPS_DIR, sl])
	if resolved == "":
		return {}
	var fa := FileAccess.open(resolved, FileAccess.READ)
	if fa == null:
		return {}
	var raw_txt: String = fa.get_as_text()
	fa.close()
	var parsed: Variant = JSON.parse_string(raw_txt)
	if not (parsed is Dictionary):
		return {}
	return deserialize_from_json_dict(parsed as Dictionary)

static func _scan_maps_dir(base_uri: String, source_tag: String, by_slug: Dictionary) -> void:
	var abs_dir: String = ProjectSettings.globalize_path(base_uri)
	var da := DirAccess.open(abs_dir)
	var use_abs: bool = (da != null)
	if da == null:
		da = DirAccess.open(base_uri)
	if da == null:
		return
	da.list_dir_begin()
	var fn: String = da.get_next()
	while fn != "":
		if not da.current_is_dir() and fn.ends_with(".json"):
			var full_p: String = abs_dir.path_join(fn) if use_abs else ("%s/%s" % [base_uri, fn])
			var fa := FileAccess.open(full_p, FileAccess.READ)
			var slug_s: String = fn.get_basename()
			var title_s: String = slug_s
			var mw_i: int = 0
			var mh_i: int = 0
			var sz_s: String = "?"
			var obs_n: int = 0
			var mon_n: int = 0
			var bdepth: int = 1
			var vdiffs: Array[int] = []
			var vhash: String = ""
			var svhash: String = ""
			var cchap: int = 0
			if fa != null:
				var p: Variant = JSON.parse_string(fa.get_as_text())
				fa.close()
				if p is Dictionary:
					var pd: Dictionary = p as Dictionary
					title_s = str(pd.get("title", title_s))
					mw_i = int(pd.get("map_w", 0))
					mh_i = int(pd.get("map_h", 0))
					sz_s = "%dx%d" % [mw_i, mh_i]
					var raw_obs: Variant = pd.get("obstacles", [])
					if raw_obs is Array:
						obs_n = (raw_obs as Array).size()
					var raw_mon: Variant = pd.get("monsters", [])
					if raw_mon is Array:
						mon_n = (raw_mon as Array).size()
					bdepth = clampi(int(pd.get("biome_depth", 1)), 1, 18)
					var raw_vd: Variant = pd.get("verified_diffs", [])
					if raw_vd is Array:
						for vd in (raw_vd as Array):
							var vdi: int = int(vd)
							if vdi >= 1 and vdi <= 3 and not vdiffs.has(vdi):
								vdiffs.append(vdi)
						vdiffs.sort()
					vhash = str(pd.get("verified_hash", "")).strip_edges()
					svhash = str(pd.get("sim_verified_hash", "")).strip_edges()
					cchap = clampi(int(pd.get("campaign_chapter", 0)), 0, 6)
			by_slug[slug_s] = {
				"slug": slug_s,
				"title": title_s,
				"size": sz_s,
				"map_w": mw_i,
				"map_h": mh_i,
				"obstacles": obs_n,
				"monsters": mon_n,
				"path": "%s/%s" % [base_uri, fn],
				"source": source_tag,
				"biome_depth": bdepth,
				"chapter": get_chapter_for_depth(bdepth),
				"verified_diffs": vdiffs,
				"verified_hash": vhash,
				"sim_verified_hash": svhash,
				"campaign_chapter": cchap,
			}
		fn = da.get_next()
	da.list_dir_end()

const ACTIVE_BUILTIN_MAP_SLUGS: Array[String] = ["crucible_foundry_grand_01"]

static func list_saved_maps(include_archived: bool = false) -> Array[Dictionary]:
	var by_slug: Dictionary = {}
	_scan_maps_dir(MAPS_DIR, "builtin", by_slug)
	if not include_archived:
		for bk in by_slug.keys():
			if not ACTIVE_BUILTIN_MAP_SLUGS.has(str(bk)):
				by_slug.erase(bk)
	_scan_maps_dir(USER_MAPS_DIR, "user", by_slug)
	var out: Array[Dictionary] = []
	for k in by_slug.keys():
		out.append(by_slug[k] as Dictionary)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["slug"]) < str(b["slug"]))
	return out

static func delete_user_map(slug: String) -> bool:
	var raw_s: String = slug.strip_edges()
	if raw_s == "" or raw_s.begins_with("res://") or raw_s.contains("..") or raw_s.contains("/") or raw_s.contains("\\"):
		return false
	var base_s: String = raw_s.get_basename() if raw_s.ends_with(".json") else raw_s
	var sl: String = sanitize_slug(base_s)
	var abs_dir: String = ProjectSettings.globalize_path(USER_MAPS_DIR)
	var abs_path: String = abs_dir.path_join("%s.json" % sl)
	if not abs_path.begins_with(abs_dir):
		return false
	if not FileAccess.file_exists(abs_path):
		return false
	return DirAccess.remove_absolute(abs_path) == OK

static func duplicate_map(src_slug: String, new_slug: String, new_title: String = "", scope: String = "auto") -> Dictionary:
	var src_doc: Dictionary = load_map_json(src_slug)
	if src_doc.is_empty():
		return {"ok": false, "error": "Source map not found: %s" % src_slug}
	var dst_slug: String = sanitize_slug(new_slug if new_slug.strip_edges() != "" else (str(src_doc.get("id", "map")) + "_copy"))
	var dup_doc: Dictionary = src_doc.duplicate(true)
	dup_doc["id"] = dst_slug
	var clean_title: String = new_title.strip_edges()
	dup_doc["title"] = clean_title if clean_title != "" else ("%s (Copy)" % str(src_doc.get("title", "Untitled Crucible")))
	var empty_vd: Array[int] = []
	dup_doc["verified_diffs"] = empty_vd
	dup_doc["verified_hash"] = ""
	dup_doc["sim_verified_hash"] = ""
	return save_map_json(dup_doc, dst_slug, scope)

static func encode_share_code(doc: Dictionary) -> String:
	var raw_json: PackedByteArray = JSON.stringify(serialize_to_json_dict(doc)).to_utf8_buffer()
	var comp: PackedByteArray = raw_json.compress(FileAccess.COMPRESSION_DEFLATE)
	if comp.is_empty():
		return ""
	return SHARE_CODE_PREFIX + Marshalls.raw_to_base64(comp)

static func decode_share_code(raw: String) -> Dictionary:
	var cleaned: String = raw.strip_edges().replace(" ", "").replace("\t", "").replace("\r", "").replace("\n", "")
	if not cleaned.begins_with(SHARE_CODE_PREFIX):
		return {}
	var b64: String = cleaned.substr(SHARE_CODE_PREFIX.length())
	if b64.is_empty() or b64.length() > SHARE_CODE_MAX_BYTES * 2:
		return {}
	var comp: PackedByteArray = Marshalls.base64_to_raw(b64)
	if comp.is_empty():
		return {}
	var decomp: PackedByteArray = comp.decompress_dynamic(SHARE_CODE_MAX_BYTES, FileAccess.COMPRESSION_DEFLATE)
	if decomp.is_empty() or decomp.size() > SHARE_CODE_MAX_BYTES:
		return {}
	var txt: String = decomp.get_string_from_utf8()
	if txt.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return {}
	var d: Dictionary = (parsed as Dictionary).duplicate(false)
	var raw_rows: Variant = d.get("terrain_rows", [])
	if not (raw_rows is Array):
		return {}
	var rows_arr: Array = raw_rows as Array
	var mh: int = rows_arr.size() if not rows_arr.is_empty() else int(d.get("map_h", 0))
	var mw: int = str(rows_arr[0]).length() if not rows_arr.is_empty() else int(d.get("map_w", 0))
	if mw < MIN_MAP_W or mw > MAX_MAP_W or mh < MIN_MAP_H or mh > MAX_MAP_H:
		return {}
	if d.has("map_w"):
		var jw: int = int(d.get("map_w", mw))
		if jw < MIN_MAP_W or jw > MAX_MAP_W:
			return {}
	if d.has("map_h"):
		var jh: int = int(d.get("map_h", mh))
		if jh < MIN_MAP_H or jh > MAX_MAP_H:
			return {}
	d["map_w"] = clampi(mw, MIN_MAP_W, MAX_MAP_W)
	d["map_h"] = clampi(mh, MIN_MAP_H, MAX_MAP_H)
	return deserialize_from_json_dict(d)

# ------------------------------------------------------------------------------
# Automated Curated Map Validator (Soft-Locks, Spawn Safety, Links, Jump Gaps)
# ------------------------------------------------------------------------------

static func _has_tile_los(walls: Dictionary, doors: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	var steps: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
	if steps <= 1:
		return true
	for i in range(1, steps):
		var t: float = float(i) / float(steps)
		var p := Vector2i(int(round(lerpf(float(a.x), float(b.x), t))), int(round(lerpf(float(a.y), float(b.y), t))))
		if walls.has(p):
			return false
		if doors.has(p) and not bool(doors[p].get("open", false)):
			return false
	return true

static func _can_reach_exit(doc: Dictionary, difficulty: int, allow_wood_bridges: bool, allow_1tile_jump: bool) -> bool:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	var bridges: Dictionary = doc.get("wooden_bridges", {})
	var elev: Dictionary = doc.get("elevation", {})
	var ramps: Dictionary = doc.get("ramps", {})
	var start_p: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var goal_p: Vector2i = doc.get("stairs_pos", Vector2i(mw - 4, 4))
	if walls.has(start_p) or walls.has(goal_p):
		return false

	# Drawbridges, Crumbling Slabs, Rail Shuttles, Saw-Carriages & Forge Hoists act as walkable connectors for routing;
	# closed SLAG_SEALED_GATE bulkheads act as solid barriers (optional Over-Stoke bonus shortcuts, never required for main reachability!).
	var obs_walk: Dictionary = {}
	var obs_elev: Dictionary = {}
	var hoist_tiles: Dictionary = {}
	var slag_blocked: Dictionary = {}
	for ob0 in doc.get("obstacles", []):
		if not _passes_diff(ob0, difficulty):
			continue
		var ok: String = str(ob0.get("kind", ""))
		var op: Vector2i = ob0.get("pos", Vector2i(-1, -1))
		if ok == "DRAWBRIDGE" or ok == "CRUMBLING_SLAB":
			obs_walk[op] = true
		elif ok == "RAIL_SHUTTLE" or ok == "SAW_TRACK":
			var deck_e: int = int(elev.get(op, 1))
			for ltp_s in _trace_obs_lane_static(doc, ob0):
				obs_walk[ltp_s] = true
				obs_elev[ltp_s] = deck_e
		elif ok == "FORGE_HOIST":
			obs_walk[op] = true
			hoist_tiles[op] = true
		elif ok == "SLAG_SEALED_GATE" and not bool(ob0.get("start_open", false)):
			slag_blocked[op] = true

	var visited: Dictionary = {start_p: true}
	var queue: Array[Vector2i] = [start_p]
	var head: int = 0
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur == goal_p:
			return true
		var ce: int = int(obs_elev.get(cur, elev.get(cur, 1)))
		for d in dirs:
			var np: Vector2i = cur + d
			if np.x <= 0 or np.y <= 0 or np.x >= mw - 1 or np.y >= mh - 1:
				continue
			if walls.has(np) or slag_blocked.has(np):
				continue
			var is_chasm_tile: bool = chasms.has(np) and not obs_walk.has(np)
			if not allow_wood_bridges and bridges.has(np):
				is_chasm_tile = true
			if is_chasm_tile:
				if allow_1tile_jump:
					var land: Vector2i = cur + d * 2
					if land.x > 0 and land.y > 0 and land.x < mw - 1 and land.y < mh - 1:
						if not visited.has(land) and not walls.has(land) and (not chasms.has(land) or obs_walk.has(land)):
							if (int(obs_elev.get(land, elev.get(land, 1))) - ce) <= 1:
								visited[land] = true
								queue.append(land)
				continue
			if visited.has(np):
				continue
			var ne: int = int(obs_elev.get(np, elev.get(np, 1)))
			if (ne - ce) >= 2 and not (ramps.has(cur) or ramps.has(np) or hoist_tiles.has(cur) or hoist_tiles.has(np)):
				continue
			visited[np] = true
			queue.append(np)
	return false

static func validate_map(doc: Dictionary, difficulty: int = 1) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	var doors: Dictionary = doc.get("doors", {})
	var pp: Vector2i = doc.get("player_pos", Vector2i(-1, -1))
	var sp: Vector2i = doc.get("stairs_pos", Vector2i(-1, -1))

	if pp.x < 1 or pp.y < 1 or pp.x >= mw - 1 or pp.y >= mh - 1 or walls.has(pp) or chasms.has(pp):
		issues.append({"sev": "ERROR", "pos": pp, "msg": "Player Spawn is inside a wall, chasm, or out of bounds."})
	if sp.x < 1 or sp.y < 1 or sp.x >= mw - 1 or sp.y >= mh - 1 or walls.has(sp) or chasms.has(sp):
		issues.append({"sev": "ERROR", "pos": sp, "msg": "Exit Stairs is inside a wall, chasm, or out of bounds."})

	# Safe opening vantage check (Hitman Beat 1: zero instant spawn aggro!)
	var overseers: int = 0
	var active_mons: int = 0
	for mon0 in doc.get("monsters", []):
		if not _passes_diff(mon0, difficulty):
			continue
		active_mons += 1
		if bool(mon0.get("is_overseer", false)):
			overseers += 1
		var mp: Vector2i = mon0.get("pos", Vector2i(-1, -1))
		if walls.has(mp) or chasms.has(mp):
			issues.append({"sev": "ERROR", "pos": mp, "msg": "Guard '%s' placed on wall/chasm." % str(mon0.get("name", "Guard"))})
		elif (mp - pp).length() <= 6.5 and _has_tile_los(walls, doors, pp, mp):
			issues.append({"sev": "WARN", "pos": mp, "msg": "Safe Vantage: '%s' has direct close LOS to Player Spawn (%.1ft)." % [str(mon0.get("name", "Guard")), (mp - pp).length()]})

	if active_mons > 0 and overseers == 0:
		issues.append({"sev": "INFO", "pos": sp, "msg": "No Overseer VIP tagged (Exit stays unsealed from start)."})

	# Reachability + Bridge Soft-Lock audit
	if not _can_reach_exit(doc, difficulty, true, true):
		issues.append({"sev": "ERROR", "pos": sp, "msg": "Exit Stairs unreachable from Spawn (even with bridges & 1-tile jumps)!"})
	elif not _can_reach_exit(doc, difficulty, false, true):
		issues.append({"sev": "WARN", "pos": sp, "msg": "Bridge Soft-Lock Risk: burning all Wood Bridges cuts off the Exit with no alternate route/jump."})

	# Chandelier winch & Obstacle switch links
	for ch0 in doc.get("chandeliers", []):
		if not _passes_diff(ch0, difficulty):
			continue
		var wp: Vector2i = ch0.get("winch_pos", Vector2i(-1, -1))
		if wp.x < 1 or wp.y < 1 or walls.has(wp) or chasms.has(wp):
			issues.append({"sev": "WARN", "pos": ch0.get("pos", pp), "msg": "Chandelier winch at %s is blocked or on a chasm." % str(wp)})
	for ob0 in doc.get("obstacles", []):
		if not _passes_diff(ob0, difficulty):
			continue
		var ok_v: String = str(ob0.get("kind", "OBS"))
		var op_v: Vector2i = ob0.get("pos", Vector2i(-1, -1))
		if (ok_v == "RAIL_SHUTTLE" or ok_v == "FORGE_HOIST") and walls.has(op_v):
			issues.append({"sev": "ERROR", "pos": op_v, "msg": "Moving platform '%s' origin at %s is buried inside a solid wall." % [ok_v, str(op_v)]})
		var swp: Vector2i = ob0.get("linked_switch_pos", Vector2i(-1, -1))
		if swp != Vector2i(-1, -1) and (walls.has(swp) or chasms.has(swp)):
			issues.append({"sev": "WARN", "pos": swp, "msg": "Obstacle '%s' linked switch is on a wall/chasm." % ok_v})

	if issues.is_empty():
		issues.append({"sev": "OK", "pos": pp, "msg": "All curated checks passed for %s!" % str(get_difficulty_cfg(difficulty)["name"])})
	return issues

# ------------------------------------------------------------------------------
# Handcrafted Flagship Curated Map: "Obsidian Stamping Floor" (36x24, Ch.V)
# S-Tier Rubric v2.2 showcase: 3 structurally divided wings, Chapter V Obsidian
# Foundry industrial workflow, 2 wing-distributed Seal Lock Valves, framed
# Lockdown Winch Portcullis, fair Apex Crumble timing, 5 Standard guard roles,
# 7 LOS-verified synergy clusters, 0 dead sectors & 3-Tier Difficulty Escalation!
# ------------------------------------------------------------------------------

static func build_showcase_gauntlet_doc() -> Dictionary:
	var rows: Array[String] = [
		"####################################", # 00
		"####################################", # 01
		"####################################", # 02 (Water Grate 12,2 — solid masonry, no bricked-up gates!)
		"##222222#.................#.......##", # 03 North Plate-Shearing & Quench Bench (x=9..25, y=3..6)
		"##222222d..rrr...rrrrrr...I.......##", # 04 Wood Door (8,4); Iron Lockhouse Door (26,4); Stone gap (14..16,4) insulates fg_shock_north until flooded!
		"##222222#.................#.......##", # 05
		"##222222#...0000000.......#.......##", # 06 Sunken Quench Trough (12..18,6) + Anvil (14,6) + Shock Arc-Igniter!
		"##222222#####d#######d#####.......##", # 07 Structural Wall Divider (North <-> Center); Doors (13,7) & (21,7)
		"##222222C.................#.......##", # 08 Cracked Wall (8,8) breach into Central Drop-Stamping Nave
		"##222222#.....XXX.........#..rrr..##", # 09 Solid wall (26,9) frames Portcullis; Chasm (14..16, 9..13)
		"##22222>......X.X............rrr..##", # 10 Ramp > (7,10); Crumbling Slab (15,10) 0.88s; WINCH_GATE framed at (26,10)!
		"##222222#.....BBB.........#..rrr..##", # 11 Timber Bridge (14..16,11) under Forge Piston (18,11); Solid wall (26,11)
		"##222222#.....XXX.........#.......##", # 12 Floor Switch (24,12) linked to Lockdown Portcullis (26,10)
		"##22W2v2#.....X.X.........#.......##", # 13 Weak ledge W (4,13); Ramp v (6,13); Drawbridge (15,13) linked to (12,13)
		"##......#####d#######d#####.......##", # 14 Structural Wall Divider (Center <-> South); Doors (13,14) & (21,14)
		"##......d.................#.......##", # 15 Wood Door (8,15); Twin Domino Pillars (16,15) & (19,15)
		"##......#...~~~...........#.......##", # 16 Steam Floor Grates (12..14,16) + Staggered Flame Exhaust Vents!
		"##......#.................#.......##", # 17 South Blast-Exhaust & Slag Gallery (x=9..25, y=15..20)
		"##......#.....0XXX0.......I.......##", # 18 Sunken Slag Gorge (15..17,18) spanned by Ore-Shuttle + Iron Lockhouse Door (26,18)
		"##......#.....00000.......#.......##", # 19 South Slag-Pressure Seal Lock Valve at (23,19)!
		"##......#.................#.......##", # 20 Oil Seep (17,20) beside Oil Pipe (17,21)
		"####################################", # 21 (Oil Pipe 17,21; Flame Jet nozzle 19,21)
		"####################################", # 22
		"####################################", # 23
	]
	var mw: int = rows[0].length()
	var mh: int = rows.size()
	var walls: Dictionary = {}
	var chasms: Dictionary = {}
	var bridges: Dictionary = {}
	var doors: Dictionary = {}
	var elevation: Dictionary = {}
	var ramps: Dictionary = {}
	var weak_ledges: Dictionary = {}
	var carpets: Dictionary = {}
	var floor_grates: Dictionary = {}

	for y in range(mh):
		var line: String = rows[y]
		for x in range(mw):
			var p := Vector2i(x, y)
			var ch: String = line.substr(x, 1)
			elevation[p] = 1
			match ch:
				"#": walls[p] = "SOLID_STONE"
				"C": walls[p] = "CRACKED_WALL"
				"G": walls[p] = "PORTCULLIS_GATE"
				"4": elevation[p] = 4
				"3": elevation[p] = 3
				"2": elevation[p] = 2
				"W":
					elevation[p] = 2
					weak_ledges[p] = true
				"0": elevation[p] = 0
				"X":
					chasms[p] = true
					elevation[p] = 0
				"B":
					bridges[p] = true
					elevation[p] = 1
				">": ramps[p] = Vector2i(1, 0)
				"v": ramps[p] = Vector2i(0, 1)
				"~": floor_grates[p] = {"steam": true}
				"r": carpets[p] = true
				"d": doors[p] = {"material": "WOOD", "open": false, "barred": false, "min_diff": 1, "max_diff": 3}
				"I": doors[p] = {"material": "IRON", "open": false, "barred": false, "min_diff": 1, "max_diff": 3}

	# Clear chasm under Crumbling Slab (15,10) & Drawbridge (15,13) so 1-tile jumps / bridges connect cleanly
	chasms.erase(Vector2i(15, 10))
	chasms.erase(Vector2i(15, 13))
	elevation[Vector2i(15, 10)] = 1
	elevation[Vector2i(15, 13)] = 1

	var wall_hazards: Dictionary = {
		Vector2i(12, 2): {"kind": "WATER_GRATE", "flow_dir": Vector2i(0, 1)},
		Vector2i(5, 21): {"kind": "OIL_PIPE", "flow_dir": Vector2i(0, -1)},
		Vector2i(17, 21): {"kind": "OIL_PIPE", "flow_dir": Vector2i(0, -1)},
	}
	walls[Vector2i(12, 2)] = "WATER_GRATE"
	walls[Vector2i(5, 21)] = "OIL_PIPE"
	walls[Vector2i(17, 21)] = "OIL_PIPE"

	return {
		"version": SCHEMA_VERSION,
		"id": "foundry_gauntlet_01",
		"title": "Obsidian Stamping Floor",
		"author": "Crucible Architect",
		"notes": "Flagship Ch.V Obsidian Foundry wing: 3 structurally separated wings, 2 wing Seal Lock Valves, framed Lockdown Portcullis, fair Apex timing, 4-Hero parity & 3-tier escalation.",
		"industrial_purpose": "Obsidian Foundry Armor-Plate Stamping & Shearing Bay: basalt ore drops from the west loading overlook, sheets are sheared and quenched in the North Bench, breastplates are drop-stamped in the Central Nave, and blast-kiln slag vents exhaust through the South Gallery before shipment through the East Lockhouse.",
		"biome_depth": 13,
		"abyss_glow": "#b84414",
		"map_w": mw,
		"map_h": mh,
		"entry_pos": Vector2i(3, 5),
		"player_pos": Vector2i(4, 10),
		"stairs_pos": Vector2i(32, 10),
		"walls": walls,
		"chasms": chasms,
		"wooden_bridges": bridges,
		"doors": doors,
		"elevation": elevation,
		"ramps": ramps,
		"weak_ledges": weak_ledges,
		"wall_hazards": wall_hazards,
		"carpets": carpets,
		"floor_grates": floor_grates,
		"surfaces": {
			Vector2i(13, 6): "WET", Vector2i(14, 6): "WET", Vector2i(15, 6): "WET",
			Vector2i(17, 20): "OIL",
		},
		"liquid_volume": {
			Vector2i(13, 6): 2, Vector2i(14, 6): 2, Vector2i(15, 6): 2,
			Vector2i(17, 20): 2,
		},
		"air_gases_init": {},
		"chandeliers": [
			{"id": "fg_chan_1", "pos": Vector2i(21, 11), "winch_pos": Vector2i(19, 8), "min_diff": 1, "max_diff": 3},
		],
		"traps": [
			{"pos": Vector2i(19, 17), "kind": "PRESSURE_PLATE", "nozzle_pos": Vector2i(19, 21), "jet_dir": Vector2i(0, -1), "jet_kind": "WALL_FLAME_JET", "revealed": true, "min_diff": 1, "max_diff": 3},
		],
		"obstacles": [
			# 1. Foundry Plate-Shearing Rail Saw in North Bench (Jump over with Space OR LMB Parry to reverse!)
			{"id": "fg_saw_north", "kind": "SAW_TRACK", "pos": Vector2i(11, 4), "dir": Vector2i(1, 0), "length": 6, "period": 3.4, "active_dur": 1.7, "phase": 0.0, "damage": 7, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			# 2. Kiln Arc-Igniter Coil pulsing down to the rim of North sunken wet quench trough (flood with Water Grate or Tidepool to conduct!)
			{"id": "fg_shock_north", "kind": "SHOCK_COIL", "pos": Vector2i(15, 3), "dir": Vector2i(0, 1), "length": 3, "period": 3.8, "active_dur": 0.95, "phase": 0.8, "damage": 6, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			# 3. Heat-Cracked Crumbling Slab across North-Central slag pit (0.88s base -> 0.55s Apex >= 0.50s fair jump floor!)
			{"id": "fg_crumble_1", "kind": "CRUMBLING_SLAB", "pos": Vector2i(15, 10), "dir": Vector2i(1, 0), "length": 1, "period": 5.5, "active_dur": 0.88, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			# 4. Hydraulic Armor-Stamping Drop Hammer just past Timber Bridge (Jam with West Boulder OR crush Foreman!)
			{"id": "fg_piston_mid", "kind": "FORGE_PISTON", "pos": Vector2i(18, 11), "dir": Vector2i(0, 1), "length": 1, "period": 3.4, "active_dur": 0.78, "phase": 0.3, "damage": 14, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			# 5. Counterweighted Slag-Pit Drawbridge controlled by Switch Plate at (12,13)
			{"id": "fg_drawbridge_s", "kind": "DRAWBRIDGE", "pos": Vector2i(15, 13), "dir": Vector2i(1, 0), "length": 1, "period": 4.4, "active_dur": 2.2, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(12, 13), "start_open": false, "min_diff": 1, "max_diff": 3},
			# 5b. Chasm Ore-Shuttle crossing South Slag Gorge at y=18 (distinct chasm from Central Bridge — zero redundancy!)
			{"id": "fg_shuttle_pit", "kind": "RAIL_SHUTTLE", "pos": Vector2i(14, 18), "dir": Vector2i(1, 0), "length": 5, "period": 4.8, "active_dur": 0.95, "phase": 0.2, "damage": 0, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			# 6. Blast-Furnace Slag Exhaust Vent in South Gallery (Jumpable + ignites Oil Pipe!)
			{"id": "fg_flame_s1", "kind": "FLAME_VENT", "pos": Vector2i(12, 16), "dir": Vector2i(1, 0), "length": 3, "period": 3.2, "active_dur": 1.0, "phase": 0.0, "damage": 6, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			# 7. Wall-Framed Lockhouse Winch Portcullis at (26,10) — Standard starts OPEN (slams SHUT on Garrison Lockdown unless switch weighted!)
			{"id": "fg_gate_exit_std", "kind": "WINCH_GATE", "pos": Vector2i(26, 10), "dir": Vector2i(0, 1), "length": 1, "period": 5.0, "active_dur": 2.5, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(24, 12), "start_open": true, "min_diff": 1, "max_diff": 1},
			# 8. North Quench-Bench Pressurized Seal Lock Valve (requires deliberate 1.25s [E] crank!)
			{"id": "fg_seal_north", "kind": "SEAL_LOCK", "pos": Vector2i(22, 4), "dir": Vector2i(1, 0), "length": 1, "period": 1.25, "active_dur": 1.25, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			# 9. South Slag-Gallery Pressurized Seal Lock Valve (requires deliberate 1.25s [E] crank!)
			{"id": "fg_seal_south", "kind": "SEAL_LOCK", "pos": Vector2i(23, 19), "dir": Vector2i(1, 0), "length": 1, "period": 1.25, "active_dur": 1.25, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			# 10. Hard/Apex: Lockhouse Portcullis at (26,10) starts SEALED (must weight Floor Switch 24,12 or breach/flank Iron Doors!)
			{"id": "fg_gate_exit_hard", "kind": "WINCH_GATE", "pos": Vector2i(26, 10), "dir": Vector2i(0, 1), "length": 1, "period": 5.0, "active_dur": 2.5, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(24, 12), "start_open": false, "min_diff": 2, "max_diff": 3},
			# 11. Hard/Apex: Counter-Phase South Exhaust Flame Vent (creates wave rhythm with fg_flame_s1!)
			{"id": "fg_flame_s2", "kind": "FLAME_VENT", "pos": Vector2i(22, 18), "dir": Vector2i(-1, 0), "length": 3, "period": 3.2, "active_dur": 1.0, "phase": 1.6, "damage": 6, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 2, "max_diff": 3},
			# 12. Hard/Apex: North Drop-Stamp Hammer guarding the Quench-Bench Seal Valve approach!
			{"id": "fg_piston_north", "kind": "FORGE_PISTON", "pos": Vector2i(19, 4), "dir": Vector2i(0, 1), "length": 1, "period": 3.0, "active_dur": 0.72, "phase": 1.4, "damage": 14, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 2, "max_diff": 3},
			# 13. Apex: Extra Vertical Plate-Shearing Rail Saw sweeping the Central Lockhouse Switch lane!
			{"id": "fg_saw_apex", "kind": "SAW_TRACK", "pos": Vector2i(23, 8), "dir": Vector2i(0, 1), "length": 5, "period": 2.8, "active_dur": 1.4, "phase": 0.5, "damage": 8, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 3, "max_diff": 3},
		],
		"props": [
			{"id": "fg_boulder_ramp", "prop_kind": "BOULDER", "name": "Basalt Ore Counterweight", "pos": Vector2i(6, 10), "min_diff": 1, "max_diff": 3},
			{"id": "fg_cask_west", "prop_kind": "OIL_CASK", "name": "Pitch Oil Cask", "pos": Vector2i(6, 8), "min_diff": 1, "max_diff": 2},
			{"id": "fg_braz_nw", "prop_kind": "BRAZIER", "name": "Overlook Brazier", "pos": Vector2i(4, 5), "min_diff": 1, "max_diff": 3},
			{"id": "fg_braz_entry", "prop_kind": "BRAZIER", "name": "Gatehouse Brazier", "pos": Vector2i(3, 12), "min_diff": 1, "max_diff": 3},
			{"id": "fg_boulder_sw", "prop_kind": "BOULDER", "name": "Loading Alcove Boulder", "pos": Vector2i(5, 18), "min_diff": 1, "max_diff": 3},
			{"id": "fg_boulder_south", "prop_kind": "BOULDER", "name": "Gantry Counterweight", "pos": Vector2i(10, 13), "min_diff": 1, "max_diff": 3},
			{"id": "fg_braz_mid", "prop_kind": "BRAZIER", "name": "Stamping Hearth", "pos": Vector2i(22, 11), "min_diff": 1, "max_diff": 3},
			{"id": "fg_anvil_north", "prop_kind": "FORGE_ANVIL", "name": "Quench-Bench Anvil", "pos": Vector2i(14, 6), "min_diff": 1, "max_diff": 3},
			{"id": "fg_prism_north", "prop_kind": "PRISM", "name": "90° Optical Prism", "pos": Vector2i(20, 6), "orientation": "NW", "min_diff": 1, "max_diff": 2},
			{"id": "fg_pillar_1", "prop_kind": "CRUMBLING_PILLAR", "name": "Slag Domino Pillar W", "pos": Vector2i(16, 15), "min_diff": 1, "max_diff": 3},
			{"id": "fg_pillar_2", "prop_kind": "CRUMBLING_PILLAR", "name": "Slag Domino Pillar E", "pos": Vector2i(19, 15), "min_diff": 1, "max_diff": 3},
			{"id": "fg_shrine_s", "prop_kind": "SHRINE", "name": "Foundry Leyline Shrine", "pos": Vector2i(29, 17), "min_diff": 1, "max_diff": 3},
			{"id": "fg_braz_lock_se", "prop_kind": "BRAZIER", "name": "Lockhouse Brazier", "pos": Vector2i(32, 18), "min_diff": 1, "max_diff": 3},
		],
		"monsters": [
			{
				"id": "fg_overseer", "name": "Foundry Warden-Foreman", "archetype": "SHIELD_WARDEN",
				"pos": Vector2i(21, 11), "hp": 26, "atk": 5, "armor": 3, "is_overseer": true,
				"patrol_pts": [Vector2i(21, 11), Vector2i(19, 11), Vector2i(19, 10), Vector2i(22, 10)],
				"min_diff": 1, "max_diff": 3,
			},
			{
				"id": "fg_north_guard", "name": "Shearing-Bench Sentry", "archetype": "GOBLIN",
				"pos": Vector2i(23, 5), "hp": 13, "atk": 4, "armor": 1, "is_overseer": false,
				"patrol_pts": [Vector2i(23, 5), Vector2i(12, 5)],
				"min_diff": 1, "max_diff": 1,
			},
			{
				"id": "fg_north_warden_h", "name": "Quench Shield-Warden", "archetype": "SHIELD_WARDEN",
				"pos": Vector2i(23, 5), "hp": 22, "atk": 5, "armor": 3, "is_overseer": false,
				"patrol_pts": [Vector2i(23, 5), Vector2i(12, 5)],
				"min_diff": 2, "max_diff": 3,
			},
			{
				"id": "fg_south_brute", "name": "Kiln Slag-Crusher", "archetype": "FOUNDRY_BRUTE",
				"pos": Vector2i(15, 16), "hp": 26, "atk": 6, "armor": 2, "is_overseer": false,
				"patrol_pts": [Vector2i(15, 16), Vector2i(22, 16)],
				"min_diff": 1, "max_diff": 3,
			},
			{
				"id": "fg_south_sapper", "name": "Slag Powder-Bearer", "archetype": "POWDER_BEARER",
				"pos": Vector2i(15, 20), "hp": 13, "atk": 4, "armor": 0, "is_overseer": false,
				"patrol_pts": [Vector2i(15, 20), Vector2i(24, 20), Vector2i(24, 19), Vector2i(20, 19)],
				"min_diff": 1, "max_diff": 3,
			},
			{
				"id": "fg_sanctum_marksman", "name": "Lockhouse Marksman", "archetype": "MARKSMAN",
				"pos": Vector2i(29, 6), "hp": 14, "atk": 5, "armor": 1, "is_overseer": false,
				"patrol_pts": [Vector2i(29, 6), Vector2i(32, 6), Vector2i(32, 16), Vector2i(29, 16)],
				"min_diff": 1, "max_diff": 3,
			},
			{
				"id": "fg_apex_zealot", "name": "Apex Kiln Inquisitor", "archetype": "ARC_ZEALOT",
				"pos": Vector2i(25, 13), "hp": 18, "atk": 6, "armor": 2, "is_overseer": true,
				"patrol_pts": [Vector2i(25, 13), Vector2i(25, 8)],
				"min_diff": 3, "max_diff": 3,
			},
		],
		"floor_scars": [
			{"pos": Vector2i(18, 11), "kind": "RUBBLE"},
			{"pos": Vector2i(14, 16), "kind": "SCORCH"},
			{"pos": Vector2i(21, 11), "kind": "SCORCH"},
			{"pos": Vector2i(14, 4), "kind": "SCORCH"},
			{"pos": Vector2i(19, 15), "kind": "RUBBLE"},
		],
		"decor_props": [
			{"pos": Vector2i(2, 3), "kind": "CRATE_STACK", "offset": Vector2(-6.0, 2.0)},
			{"pos": Vector2i(2, 19), "kind": "ORE_CART", "offset": Vector2(-6.0, 2.0)},
			{"pos": Vector2i(9, 3), "kind": "WEAPON_RACK", "offset": Vector2(-6.0, 2.0)},
			{"pos": Vector2i(33, 3), "kind": "WEAPON_RACK", "offset": Vector2(6.0, 2.0)},
			{"pos": Vector2i(28, 20), "kind": "SUPPLY_BARRELS", "offset": Vector2(-6.0, 4.0)},
			{"pos": Vector2i(33, 20), "kind": "CRATE_STACK", "offset": Vector2(6.0, 4.0)},
		],
		"clerestory_spots": [
			{"pos": Vector2i(4, 9), "color": Color(0.96, 0.74, 0.50, 0.25)},
			{"pos": Vector2i(16, 5), "color": Color(0.74, 0.88, 1.0, 0.25)},
			{"pos": Vector2i(18, 11), "color": Color(1.0, 0.74, 0.44, 0.26)},
			{"pos": Vector2i(32, 10), "color": Color(1.0, 0.86, 0.54, 0.28)},
		],
		"scenic_landmarks": [
			{"kind": "BLAST_FURNACE", "pos": Vector2i(18, 2), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "BELLOWS_RIG", "pos": Vector2i(16, 2), "dir": Vector2i(1, 0), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "CASTING_BED", "pos": Vector2i(18, 3), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "GANTRY_CRANE", "pos": Vector2i(15, 11), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "MOLTEN_CASCADE", "pos": Vector2i(14, 8), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "FOUNDRY_WHEEL", "pos": Vector2i(15, 12), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 0.92},
			{"kind": "CRUCIBLE_CAULDRON", "pos": Vector2i(15, 9), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 0.95},
			{"kind": "INGOT_STACK", "pos": Vector2i(29, 4), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
		],
		"room_meta": [
			{"name": "West Ore-Loading Overlook", "rect": Rect2i(2, 3, 6, 11)},
			{"name": "North Plate-Shearing & Quench Bench", "rect": Rect2i(9, 3, 17, 4)},
			{"name": "Central Drop-Stamping Nave", "rect": Rect2i(9, 8, 17, 6)},
			{"name": "South Blast-Exhaust & Slag Gallery", "rect": Rect2i(9, 15, 17, 6)},
			{"name": "East Vaulted Lockhouse", "rect": Rect2i(27, 3, 7, 18)},
		],
		"accident_challenges": [
			{"id": "piston_crush", "title": "Forge Stamped", "desc": "Crush a foe beneath an Obsidian Forge Drop-Hammer", "reward_slag": 60, "done": false},
			{"id": "saw_or_crumble", "title": "Plate Sheared", "desc": "Drop a foe via Crumbling Slab or knock them into a Rail Saw", "reward_slag": 60, "done": false},
		],
		"difficulty_conditions": {"1": "CLEAR", "2": "OIL_SEEP", "3": "VOLATILE_AIR"},
	}

# ------------------------------------------------------------------------------
# Handcrafted Flagship Grand Multi-Floor Curated Map — MASTERPIECE 2.0:
# "The Terraced Crucible Works" (50x32, Chapter V Obsidian Foundry, z = 0..4)
# Dense (~880-940 playable tiles, 10 D1 guards), chamfered non-boxy industrial
# powerhouse with Frame-1 multi-tier z=4 Charging Parapet Overlook, zero dead
# commuter gutters, distinct chasm crossings (Upper Saw-Carriage Gap, Wide 5-Tile
# Molten Abyss w/ Switch-Braked Ore-Shuttle & Mid-Abyss Prism Pier + separate
# Southern Brute Timber Bridge, South Slag Rift w/ Crumbling Slab & Drawbridge),
# Bellows Draft Damper, Slag-Sluice Diverter, Exposed Cliffside Forge Hoist,
# Wall-to-Wall 3-Beat Drop-Forge Press Gallery, Open z=3 Iron Sniper Catwalk &
# Contested Lockhouse Finale!
# ------------------------------------------------------------------------------

static func build_grand_foundry_doc() -> Dictionary:
	var canon_path: String = "%s/crucible_foundry_grand_01.json" % MAPS_DIR
	if FileAccess.file_exists(canon_path):
		var fa_g := FileAccess.open(canon_path, FileAccess.READ)
		if fa_g != null:
			var raw_g: String = fa_g.get_as_text()
			fa_g.close()
			var parsed_g: Variant = JSON.parse_string(raw_g)
			if parsed_g is Dictionary:
				var pd_g: Dictionary = parsed_g as Dictionary
				var tr_g: Variant = pd_g.get("terrain_rows", [])
				if tr_g is Array and not (tr_g as Array).is_empty():
					return deserialize_from_json_dict(pd_g)
	var rows: Array[String] = [
		"##################################################", # 00
		"##################################################", # 01
		"##################################################", # 02 Furnaces(15,2)&(21,2), Water Grate(16,2), Bellows(19,2)
		"#####4444444444434444444444XXX4444444##3333333####", # 03 Chamfered NW/NE; Ore Rail(6..14,3)->Furnace(15,2); Spillway Trough(16,3..8) z=3; Upper Gap(27..29)
		"###444444444444434444444444XXX4444444##333333333##", # 04 Zone 1 z=4 Charging Deck | Seal Lock #1(33,4) | z=3 Catwalk
		"##44444444444rrrrrr44444444XXX444444>3I333333333##", # 05 Spawn(6,5) z=4; Damper(20,5); Saw-Carriage(26..30,5); Ramp(36,5)->I(38,5)
		"##44444444444444344444#4444XXX4444444##333333333##", # 06 Furnace Baffle #(22,6); Flame Vent(22,3..5) wall-to-wall!
		"##44444444444444344444C4444XXX4444444#2333333333##", # 07 Boulder(11,7); Cracked Wall #1 C(22,7); Open z=3 west overlook(39,7..9)
		"##444444444W4444344444#4444XXX2222v2222333333333##", # 08 OPEN z=4 CHARGING PARAPET! Unrailed Weak Ledge W(11,8); Upper Gap sealed down to y=8; East Stair v(34,8) z=3!
		"##22v22222222###.22###XX#######22222222333333333##", # 09 West Ramp v(4,9) z=3; Furn#1(13,9)+Bel#1(15,9); Sluice(16,9); Cascade Lip #(20,9); Retaining Wall #(24..30,9) seals Upper Gap from Abyss; Furn#2(28,9)+Bel#2(30,9)
		"###23>2222222222.22XXXXX22222222222222#XXXXXXv22##", # 10 West Land(4,10)->Ramp>(5,10); Wide 5-Tile Abyss(19..23,10..18)! Catwalk Chasm(39..44,10) + Ramp v(45,10)!
		"###2222222222222.22XXXXX22222222222222#222222222##", # 11 Wide 5-Tile Molten Abyss(19..23,10..18)! Active Casting Beds(13,11)&(28,11); Lockhouse Winch(39,11)
		"###2222222222222.22XXXXX222222222222222222222222##", # 12 Switch-Braked Ore-Shuttle(18..24,12) [Switch 17,12 + Cask 17,11]; Slag-Welded Bulkhead(38,12); Casting Bed(42,12)
		"###2222222222222.2XXXXXXX2222222222222#222222222##", # 13 Wide 7-Tile Molten Abyss(18..24,13..18)! West Brute(7..14,12..17) | Overseer Kael(26..31,13..16)
		"###2222222222222.2XXXXXXX222222222#####222rrrr22##", # 14 2-tile Abyss moat north of Hidden Grotto; Press Tunnel North Wall #(34..38,14); Gantry Ladles(28,14)&(42,14)
		"###2222222222222.2XX000XXrrrrr222222222222rrrr22##", # 15 HIDDEN SABOTEUR'S GROTTO(20..22,15..16) z=0 behind Waterfall Curtain(18,15)! 3-Beat Press Gallery(34..38,15) -> Exit(45,15)!
		"###2222222222222.2XX000XX222222222#2###222rrrr22##", # 16 Grotto Workbench(20,16), Cask(21,16), Escape Pulley(22,16->25,16)! Press South Wall #(34,16),#(36..38,16); Flame Wave(35,16->15)
		"###2222222222222.2XXXXXXX2222222222222#222222222##", # 17 2-tile Abyss moat south of Hidden Grotto; Slag-Sluice Valve(25,17->21); Hoist Top Approach(35..37,17..22)
		"###2222222222rrr.2XXXXXXX2222222222222#222222222##", # 18 Open glowing lava channel south of Hidden Grotto!
		"####22v###222222.22BBBBB22222222222222C222222222##", # 19 Separate Southern Brute Timber Bridge(19..23,19) [7t from Shuttle!]; Open z=2 Overlook(10..37); West Ramp v(6,19); Cracked Bulkhead #2 C(38,19)!
		"#####..#0000000.0.0000000000000000#222#222222222##", # 20 z=0 Sunken Quench Vault(x=8..33); Spillway curbs .(15/17,20..21) channel col 16 straight to Casting Bed & Shock Coil! Hoist Shelf(35..37,20..22) z=2!
		"#####..#0000000.0.00000000000000000222#####v######", # 21 Open cliff north of Hoist(34,21) z=0; Lockhouse->Shrine Ramp v(43,21) z=1!
		"#####>0d000000000000000XXX000000000222#.........##", # 22 Ramp>(5,22)->Landing(6,22)->Wood Door d(7,22) z=0; Casting Bed(16,22); EXPOSED HOIST(34,22) z=0<->2!
		"######.#000000000000000X.X00000000000##.........##", # 23 Shock Coil(15..18,23); Crumbling Slab(24,23) z=1; Boulder(32,23) at Hoist dock!
		"######.#000000000000000XXX00000000000##.........##", # 24 Conductive Anvil(14,24); South Slag Rift(23..25,22..26); Shrine Sapper(40..44,24)
		"#######0000000000000000XXX000000000>~I..........##", # 25 Ramp>(35,25)->Steam Grate ~(36,25)->Iron Door I(37,25) z=1!
		"#######0000000000000000X.X0000000000##..........##", # 26 2-Prism Z-Bend(14,26)&(21,26); Drawbridge(24,26) z=1 [Switch 21,25]; SE Shrine(44,26)
		"#######000000000~~~00000C0000000000###........####", # 27 Seal Lock #2(10,27) z=0; Steam Grates(16..18,27); Pressure Plate(19,27); Cracked Buttress #3 C(24,27)!
		"#########000000000000000#00000000#################", # 28 Slag Buttress #(24,28) seals south of Rift! Chamfered SW/SE outer bedrock!
		"##################################################", # 29 Oil Pipe(20,29) & Flame Jet Nozzle(19,29)
		"##################################################", # 30
		"##################################################", # 31
	]
	var mw: int = rows[0].length()
	var mh: int = rows.size()
	var walls: Dictionary = {}
	var chasms: Dictionary = {}
	var bridges: Dictionary = {}
	var doors: Dictionary = {}
	var elevation: Dictionary = {}
	var ramps: Dictionary = {}
	var weak_ledges: Dictionary = {}
	var carpets: Dictionary = {}
	var floor_grates: Dictionary = {}

	for y in range(mh):
		var line: String = rows[y]
		for x in range(mw):
			var p := Vector2i(x, y)
			var ch: String = line.substr(x, 1)
			elevation[p] = 1
			match ch:
				"#": walls[p] = "SOLID_STONE"
				"C": walls[p] = "CRACKED_WALL"
				"G": walls[p] = "PORTCULLIS_GATE"
				"4": elevation[p] = 4
				"3": elevation[p] = 3
				"2": elevation[p] = 2
				"W":
					elevation[p] = 4
					weak_ledges[p] = true
				"0": elevation[p] = 0
				"X":
					chasms[p] = true
					elevation[p] = 0
				"B":
					bridges[p] = true
					elevation[p] = 2
				">": ramps[p] = Vector2i(1, 0)
				"<": ramps[p] = Vector2i(-1, 0)
				"v": ramps[p] = Vector2i(0, 1)
				"^": ramps[p] = Vector2i(0, -1)
				"~":
					floor_grates[p] = {"steam": true}
					elevation[p] = 0
				"r":
					carpets[p] = true
					elevation[p] = 4 if y <= 8 else 2
				"d": doors[p] = {"material": "WOOD", "open": false, "barred": false, "min_diff": 1, "max_diff": 3}
				"I": doors[p] = {"material": "IRON", "open": false, "barred": false, "min_diff": 1, "max_diff": 3}

	# Exact multi-floor elevations for every staircase ramp, spillway grate & doorway across z=0..4 (every door has a 1-tile flat landing!)
	elevation[Vector2i(16, 5)] = 3
	elevation[Vector2i(36, 5)] = 3
	elevation[Vector2i(38, 5)] = 3
	elevation[Vector2i(4, 9)] = 3
	elevation[Vector2i(5, 10)] = 2
	elevation[Vector2i(34, 8)] = 3
	elevation[Vector2i(45, 10)] = 2
	elevation[Vector2i(6, 19)] = 1
	elevation[Vector2i(43, 21)] = 1
	elevation[Vector2i(5, 22)] = 0
	elevation[Vector2i(7, 22)] = 0
	elevation[Vector2i(35, 25)] = 0
	elevation[Vector2i(36, 25)] = 1
	elevation[Vector2i(37, 25)] = 1

	# Crumbling Slab (24,23) & Switch Drawbridge (24,26) span the z=0 South Slag Rift cleanly at z=1!
	chasms.erase(Vector2i(24, 23))
	chasms.erase(Vector2i(24, 26))
	elevation[Vector2i(24, 23)] = 1
	elevation[Vector2i(24, 26)] = 1

	var wall_hazards: Dictionary = {
		Vector2i(16, 2): {"kind": "WATER_GRATE", "flow_dir": Vector2i(0, 1)},
		Vector2i(20, 29): {"kind": "OIL_PIPE", "flow_dir": Vector2i(0, -1)},
	}
	walls[Vector2i(16, 2)] = "WATER_GRATE"
	walls[Vector2i(20, 29)] = "OIL_PIPE"

	return {
		"version": SCHEMA_VERSION,
		"id": "crucible_foundry_grand_01",
		"title": "The Terraced Crucible Works",
		"author": "Crucible Architect",
		"notes": "Masterpiece 2.0 50x32 5-tier Ch.V Obsidian Foundry (z=0..4): Frame-1 open z=4 Charging Parapet Overlook, 4-tile Bowling Drop-Chute, Bellows Draft Damper, exclusive Upper Saw-Carriage Gap, Wide 5-Tile Central Molten Abyss w/ Switch-Braked Ore-Shuttle & Mid-Abyss Prism Pier + separate Southern Brute Timber Bridge, Slag-Sluice Diverter, Exposed Cliffside Forge Hoist, Wall-to-Wall 3-Beat Drop-Forge Press Gallery, Open z=3 Iron Sniper Catwalk & Contested Lockhouse Finale.",
		"industrial_purpose": "5-Stage Obsidian War-Foundry: raw ore rides narrow-gauge rails across the open z=4 Charging Parapet into the upper blast-furnace hopper, pours from twin bellows-fed Blast Furnaces along recessed Slag Channels onto live z=2 Sand-Casting Beds flanking the 5-tile Molten Abyss, plunges via triple-tier Aqueduct Spillway into the z=0 Sunken Quench Vault & Cliffside Counterweight Hoist, and passes through the 3-Beat Drop-Forge Press Gallery into the Finishing & Dispatch Lockhouse.",
		"biome_depth": 13,
		"abyss_glow": "#b84414",
		"map_w": mw,
		"map_h": mh,
		"entry_pos": Vector2i(5, 3),
		"player_pos": Vector2i(6, 5),
		"stairs_pos": Vector2i(45, 15),
		"walls": walls,
		"chasms": chasms,
		"wooden_bridges": bridges,
		"doors": doors,
		"elevation": elevation,
		"ramps": ramps,
		"weak_ledges": weak_ledges,
		"wall_hazards": wall_hazards,
		"carpets": carpets,
		"floor_grates": floor_grates,
		"surfaces": {
			# Pre-placed Sunken Quench Water Pool (stopped at x=12, safely 3 tiles clear of Shock Coil at x=15!)
			Vector2i(10, 22): "WET", Vector2i(11, 22): "WET", Vector2i(12, 22): "WET",
			Vector2i(10, 23): "WET", Vector2i(11, 23): "WET", Vector2i(12, 23): "WET",
			Vector2i(10, 24): "WET", Vector2i(11, 24): "WET", Vector2i(12, 24): "WET",
			# Pre-placed Slag Oil Seep directly in Plate Flame Jet lane (x=19..20) beside Oil Pipe (20,29), clear of idle fire!
			Vector2i(19, 28): "OIL", Vector2i(20, 27): "OIL", Vector2i(20, 28): "OIL",
		},
		"liquid_volume": {
			Vector2i(10, 22): 2, Vector2i(11, 22): 2, Vector2i(12, 22): 2,
			Vector2i(10, 23): 2, Vector2i(11, 23): 3, Vector2i(12, 23): 2,
			Vector2i(10, 24): 2, Vector2i(11, 24): 2, Vector2i(12, 24): 2,
			Vector2i(19, 28): 2, Vector2i(20, 27): 2, Vector2i(20, 28): 2,
		},
		"air_gases_init": {},
		"chandeliers": [
			{"id": "chan_nave", "pos": Vector2i(28, 14), "winch_pos": Vector2i(26, 10), "min_diff": 1, "max_diff": 3},
			{"id": "chan_lockhouse", "pos": Vector2i(42, 14), "winch_pos": Vector2i(39, 11), "min_diff": 1, "max_diff": 3},
		],
		"traps": [
			{"pos": Vector2i(19, 27), "kind": "PRESSURE_PLATE", "nozzle_pos": Vector2i(19, 29), "jet_dir": Vector2i(0, -1), "jet_kind": "WALL_FLAME_JET", "revealed": true, "min_diff": 1, "max_diff": 3},
		],
		"waterfall_flumes": [
			{
				"id": "aqueduct_grotto_flume",
				"source_hazard": Vector2i(16, 2),
				"entry_tiles": [
					Vector2i(16, 3), Vector2i(16, 4), Vector2i(16, 5), Vector2i(16, 6), Vector2i(16, 7), Vector2i(16, 8),
				],
				"waypoints": [Vector2i(16, 8), Vector2i(16, 14), Vector2i(16, 19), Vector2i(16, 21)],
				"landing_tile": Vector2i(16, 21),
				"secret_window_u": [0.34, 0.64],
				"secret_waypoints": [Vector2i(18, 15), Vector2i(20, 15)],
				"secret_landing_tile": Vector2i(20, 15),
				"secret_prompt": "⚡ [E] CATCH GROTTO LEDGE!",
				"side_entry_tiles": [Vector2i(16, 15), Vector2i(17, 15)],
			},
		],
		"obstacles": [
			# Zone 1 (z=4 Open Charging Parapet & Upper Smelter Gap): Over-Stoke Blast Furnace Throttle, Wall-to-Wall Flame Vent, Exclusive Saw-Carriage + Cross-Flame & Seal Lock #1
			{"id": "bellows_damper_upper", "kind": "BELLOWS_DAMPER", "pos": Vector2i(20, 5), "dir": Vector2i(1, 0), "length": 4, "period": 6.5, "active_dur": 1.6, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "flame_summit", "kind": "FLAME_VENT", "pos": Vector2i(22, 3), "dir": Vector2i(0, 1), "length": 3, "period": 3.2, "active_dur": 1.05, "phase": 0.9, "damage": 6, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "saw_chasm_ride", "kind": "SAW_TRACK", "pos": Vector2i(26, 5), "dir": Vector2i(1, 0), "length": 5, "period": 4.6, "active_dur": 1.5, "phase": 0.0, "damage": 7, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "flame_chasm_cross", "kind": "FLAME_VENT", "pos": Vector2i(28, 3), "dir": Vector2i(0, 1), "length": 3, "period": 3.4, "active_dur": 0.85, "phase": 1.5, "damage": 6, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "saw_summit_apex", "kind": "SAW_TRACK", "pos": Vector2i(17, 7), "dir": Vector2i(-1, 0), "length": 4, "period": 3.0, "active_dur": 1.1, "phase": 1.7, "damage": 8, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 3, "max_diff": 3},
			{"id": "seal_summit", "kind": "SEAL_LOCK", "pos": Vector2i(33, 4), "dir": Vector2i(0, 1), "length": 1, "period": 1.25, "active_dur": 1.25, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			# Zone 2 (z=2 Asymmetric Central Crucible & Wide 5-Tile Molten Abyss): Switch-Braked Ore-Shuttle, Slag-Sluice Diverter & Baffled 3-Beat Drop-Forge Press Gallery
			{"id": "shuttle_chasm", "kind": "RAIL_SHUTTLE", "pos": Vector2i(18, 12), "dir": Vector2i(1, 0), "length": 7, "period": 5.2, "active_dur": 0.95, "phase": 0.4, "damage": 0, "linked_switch_pos": Vector2i(17, 12), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "slag_vault_gate", "kind": "SLAG_SEALED_GATE", "pos": Vector2i(38, 12), "dir": Vector2i(1, 0), "length": 1, "period": 4.0, "active_dur": 2.0, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "pulley_grotto_escape", "kind": "SABOTEUR_PULLEY", "pos": Vector2i(22, 16), "dir": Vector2i(1, 0), "length": 1, "period": 2.0, "active_dur": 1.0, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(25, 16), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "slag_sluice_main", "kind": "SLAG_SLUICE", "pos": Vector2i(25, 17), "dir": Vector2i(0, 1), "length": 5, "period": 5.5, "active_dur": 5.5, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "flame_nave_hard", "kind": "FLAME_VENT", "pos": Vector2i(6, 18), "dir": Vector2i(1, 0), "length": 3, "period": 3.0, "active_dur": 0.95, "phase": 2.0, "damage": 6, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 2, "max_diff": 3},
			{"id": "piston_nave", "kind": "FORGE_PISTON", "pos": Vector2i(34, 15), "dir": Vector2i(0, 1), "length": 1, "period": 3.3, "active_dur": 0.62, "phase": 0.0, "damage": 12, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "piston_nave_2", "kind": "FORGE_PISTON", "pos": Vector2i(36, 15), "dir": Vector2i(0, 1), "length": 1, "period": 3.3, "active_dur": 0.62, "phase": 1.1, "damage": 12, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "flame_nave_wave", "kind": "FLAME_VENT", "pos": Vector2i(35, 16), "dir": Vector2i(0, -1), "length": 2, "period": 3.3, "active_dur": 0.85, "phase": 2.2, "damage": 6, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 2, "max_diff": 3},
			{"id": "gate_lockhouse_std", "kind": "WINCH_GATE", "pos": Vector2i(38, 15), "dir": Vector2i(0, 1), "length": 1, "period": 4.0, "active_dur": 2.0, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(33, 16), "start_open": true, "min_diff": 1, "max_diff": 1},
			{"id": "gate_lockhouse_hard", "kind": "WINCH_GATE", "pos": Vector2i(38, 15), "dir": Vector2i(0, 1), "length": 1, "period": 4.0, "active_dur": 2.0, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(33, 16), "start_open": false, "min_diff": 2, "max_diff": 3},
			# Zone 3 (z=0 Sunken Quench Vault & South Slag Rift): Voltaic Shock Coil, Crumbling Slab, Switch Drawbridge, Exposed Cliffside Hoist & Seal Lock #2
			{"id": "shock_pit", "kind": "SHOCK_COIL", "pos": Vector2i(15, 23), "dir": Vector2i(1, 0), "length": 4, "period": 3.6, "active_dur": 1.0, "phase": 0.5, "damage": 6, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "crumble_chasm", "kind": "CRUMBLING_SLAB", "pos": Vector2i(24, 23), "dir": Vector2i(1, 0), "length": 1, "period": 4.2, "active_dur": 0.92, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "drawbridge_chasm", "kind": "DRAWBRIDGE", "pos": Vector2i(24, 26), "dir": Vector2i(1, 0), "length": 1, "period": 4.0, "active_dur": 2.0, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(21, 25), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "flame_pit_std", "kind": "FLAME_VENT", "pos": Vector2i(24, 20), "dir": Vector2i(0, 1), "length": 2, "period": 3.1, "active_dur": 0.95, "phase": 1.9, "damage": 6, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "flame_pit_hard", "kind": "FLAME_VENT", "pos": Vector2i(26, 27), "dir": Vector2i(1, 0), "length": 3, "period": 2.9, "active_dur": 0.95, "phase": 2.6, "damage": 7, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 2, "max_diff": 3},
			{"id": "hoist_quench_mez", "kind": "FORGE_HOIST", "pos": Vector2i(34, 22), "dir": Vector2i(0, -1), "length": 2, "period": 5.0, "active_dur": 1.0, "phase": 0.2, "damage": 0, "linked_switch_pos": Vector2i(33, 22), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "seal_pit", "kind": "SEAL_LOCK", "pos": Vector2i(10, 27), "dir": Vector2i(0, -1), "length": 1, "period": 1.25, "active_dur": 1.25, "phase": 0.0, "damage": 0, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			# Zone 4 (z=2 Contested Lockhouse Finale): Active D1 Drop-Hammer & Apex Cross-Saw!
			{"id": "piston_lock_std", "kind": "FORGE_PISTON", "pos": Vector2i(42, 15), "dir": Vector2i(0, 1), "length": 1, "period": 3.4, "active_dur": 0.68, "phase": 0.6, "damage": 12, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 1, "max_diff": 3},
			{"id": "saw_lock_apex", "kind": "SAW_TRACK", "pos": Vector2i(41, 19), "dir": Vector2i(1, 0), "length": 4, "period": 2.8, "active_dur": 1.0, "phase": 2.1, "damage": 8, "linked_switch_pos": Vector2i(-1, -1), "start_open": false, "min_diff": 3, "max_diff": 3},
		],
		"props": [
			# Zone 1 (z=4 Charging Parapet): Bowling Runway Boulder + Summit Cask & Braziers
			{"id": "boulder_cliff", "prop_kind": "BOULDER", "name": "Drop-Chute Ore Boulder", "pos": Vector2i(11, 7), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "braz_summit_w", "prop_kind": "BRAZIER", "name": "Parapet Hearth", "pos": Vector2i(9, 4), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "pillar_summit", "prop_kind": "CRUMBLING_PILLAR", "name": "Charging Column", "pos": Vector2i(25, 7), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "cask_summit", "prop_kind": "OIL_CASK", "name": "Upper Pitch Cask", "pos": Vector2i(24, 6), "orientation": "NE", "min_diff": 1, "max_diff": 2},
			{"id": "braz_summit_e", "prop_kind": "BRAZIER", "name": "Valve Hearth", "pos": Vector2i(32, 7), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			# Zone 2 (z=2 Central Crucible Heart): Shuttle Dock Cask, Mid-Abyss Island Prism, Casting Bed Casks & Domino Pillars
			{"id": "boulder_wmez", "prop_kind": "BOULDER", "name": "Stamping Boulder", "pos": Vector2i(6, 15), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "cask_wmez", "prop_kind": "OIL_CASK", "name": "Casting Pitch Cask", "pos": Vector2i(15, 11), "orientation": "NE", "min_diff": 1, "max_diff": 2},
			{"id": "cask_shuttle_dock", "prop_kind": "OIL_CASK", "name": "Shuttle Cargo Cask", "pos": Vector2i(17, 11), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "braz_nave_w", "prop_kind": "BRAZIER", "name": "West Pouring Hearth", "pos": Vector2i(6, 16), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			# Hidden Behind-the-Waterfall Saboteur's Grotto (20..22, 15..16, z=0): Secret Shrine, Stolen Cask & Optical Prism!
			{"id": "shrine_saboteur", "prop_kind": "SHRINE", "name": "Saboteur's Secret Shrine", "pos": Vector2i(21, 15), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "cask_grotto", "prop_kind": "OIL_CASK", "name": "Saboteur's Stolen Pitch Cask", "pos": Vector2i(21, 16), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "prism_abyss", "prop_kind": "PRISM", "name": "Grotto 90° Prism", "pos": Vector2i(22, 15), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "cask_nave", "prop_kind": "OIL_CASK", "name": "Foreman Pitch Cask", "pos": Vector2i(31, 11), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "pillar_nave_a", "prop_kind": "CRUMBLING_PILLAR", "name": "Crucible Column A", "pos": Vector2i(28, 17), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "pillar_nave_b", "prop_kind": "CRUMBLING_PILLAR", "name": "Crucible Column B", "pos": Vector2i(31, 17), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "braz_nave_e", "prop_kind": "BRAZIER", "name": "Foreman Hearth", "pos": Vector2i(33, 13), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			# Zone 3 (z=0 Sunken Quench Vault & Exposed Hoist Dock): Conductive Anvil, 2-Prism Z-Bend, Hoist Jamming Boulder & Domino Pillars
			{"id": "anvil_pit", "prop_kind": "FORGE_ANVIL", "name": "Conductive Forge Anvil", "pos": Vector2i(14, 24), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "prism_pit_a", "prop_kind": "PRISM", "name": "Quench Optical Prism W", "pos": Vector2i(14, 26), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "prism_pit_b", "prop_kind": "PRISM", "name": "Quench Optical Prism E", "pos": Vector2i(21, 26), "orientation": "NW", "min_diff": 1, "max_diff": 3},
			{"id": "braz_pit", "prop_kind": "BRAZIER", "name": "Quench Vault Brazier", "pos": Vector2i(17, 26), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "pillar_pit_a", "prop_kind": "CRUMBLING_PILLAR", "name": "Hoist Pit Support A", "pos": Vector2i(28, 24), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "pillar_pit_b", "prop_kind": "CRUMBLING_PILLAR", "name": "Hoist Pit Support B", "pos": Vector2i(31, 24), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "boulder_hoist", "prop_kind": "BOULDER", "name": "Hoist Counterweight Boulder", "pos": Vector2i(32, 23), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			# Zone 4 (z=3 Sniper Catwalk + z=2 Contested Lockhouse + z=1 SE Shrine)
			{"id": "pillar_gallery", "prop_kind": "CRUMBLING_PILLAR", "name": "Catwalk Cover Column", "pos": Vector2i(43, 6), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "cask_lockhouse", "prop_kind": "OIL_CASK", "name": "Lockhouse Pitch Cask", "pos": Vector2i(44, 12), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "braz_lockhouse", "prop_kind": "BRAZIER", "name": "Dispatch Hearth", "pos": Vector2i(45, 18), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "cask_shrine", "prop_kind": "OIL_CASK", "name": "Tempering Oil Cask", "pos": Vector2i(41, 26), "orientation": "NE", "min_diff": 1, "max_diff": 3},
			{"id": "shrine_se", "prop_kind": "SHRINE", "name": "Crucible Leyline Shrine", "pos": Vector2i(44, 26), "orientation": "NE", "min_diff": 1, "max_diff": 3},
		],
		"monsters": [
			# Zone 1 (z=4 Charging Deck — 2 D1 guards, safely >9t from Spawn (6,5)!)
			{
				"id": "summit_skirm", "name": "Charging-Deck Skirmisher", "archetype": "GOBLIN",
				"pos": Vector2i(16, 4), "hp": 14, "atk": 4, "armor": 1, "is_overseer": false,
				"patrol_pts": [Vector2i(16, 4), Vector2i(20, 4), Vector2i(20, 6), Vector2i(16, 6)],
				"min_diff": 1, "max_diff": 1,
			},
			{
				"id": "summit_warden_swap", "name": "Charging-Deck Bulwark", "archetype": "SHIELD_WARDEN",
				"pos": Vector2i(16, 4), "hp": 22, "atk": 5, "armor": 3, "is_overseer": false,
				"patrol_pts": [Vector2i(16, 4), Vector2i(20, 4), Vector2i(20, 6), Vector2i(16, 6)],
				"min_diff": 2, "max_diff": 3,
			},
			{
				"id": "summit_valve_guard", "name": "Upper Valve Warden", "archetype": "SHIELD_WARDEN",
				"pos": Vector2i(31, 3), "hp": 20, "atk": 5, "armor": 2, "is_overseer": false,
				"patrol_pts": [Vector2i(31, 3), Vector2i(35, 3), Vector2i(35, 6), Vector2i(31, 6)],
				"min_diff": 1, "max_diff": 3,
			},
			{
				"id": "summit_marksman_hard", "name": "Gantry Arbalest", "archetype": "MARKSMAN",
				"pos": Vector2i(24, 4), "hp": 14, "atk": 6, "armor": 1, "is_overseer": false,
				"patrol_pts": [Vector2i(24, 4), Vector2i(24, 6)],
				"min_diff": 2, "max_diff": 3,
			},
			# Zone 2 (z=2 Central Crucible Heart — 2 D1 guards: Brute under Bowling Drop-Chute & Overseer Kael under Gantry Ladle!)
			{
				"id": "nave_brute", "name": "Pouring-Floor Brute", "archetype": "FOUNDRY_BRUTE",
				"pos": Vector2i(7, 12), "hp": 26, "atk": 6, "armor": 2, "is_overseer": false,
				"patrol_pts": [Vector2i(7, 12), Vector2i(14, 12), Vector2i(14, 17), Vector2i(7, 17)],
				"min_diff": 1, "max_diff": 3,
			},
			{
				"id": "overseer_vip", "name": "Iron-Kiln Overseer Kael", "archetype": "SHIELD_WARDEN",
				"pos": Vector2i(26, 13), "hp": 28, "atk": 6, "armor": 3, "is_overseer": true,
				"patrol_pts": [Vector2i(26, 13), Vector2i(31, 13), Vector2i(31, 16), Vector2i(26, 16)],
				"min_diff": 1, "max_diff": 3,
			},
			{
				"id": "nave_zealot_apex", "name": "Crucible Arc-Zealot", "archetype": "ARC_ZEALOT",
				"pos": Vector2i(10, 18), "hp": 16, "atk": 6, "armor": 1, "is_overseer": false,
				"patrol_pts": [Vector2i(10, 18), Vector2i(15, 18)],
				"min_diff": 3, "max_diff": 3,
			},
			# Zone 3 (z=0 Sunken Quench Vault & East Hoist Pit — 3 D1 guards)
			{
				"id": "pit_warden", "name": "Quench-Vault Warden", "archetype": "SHIELD_WARDEN",
				"pos": Vector2i(10, 22), "hp": 20, "atk": 5, "armor": 2, "is_overseer": false,
				"patrol_pts": [Vector2i(10, 22), Vector2i(10, 25), Vector2i(13, 25), Vector2i(13, 22)],
				"min_diff": 1, "max_diff": 3,
			},
			{
				"id": "pit_skirm", "name": "Slag-Trench Runner", "archetype": "GOBLIN",
				"pos": Vector2i(19, 25), "hp": 14, "atk": 4, "armor": 1, "is_overseer": false,
				"patrol_pts": [Vector2i(19, 25), Vector2i(21, 25), Vector2i(21, 27), Vector2i(19, 27)],
				"min_diff": 1, "max_diff": 3,
			},
			{
				"id": "pit_zealot", "name": "Hoist-Pit Arc-Zealot", "archetype": "ARC_ZEALOT",
				"pos": Vector2i(27, 22), "hp": 16, "atk": 5, "armor": 1, "is_overseer": false,
				"patrol_pts": [Vector2i(27, 22), Vector2i(30, 22), Vector2i(30, 26), Vector2i(27, 26)],
				"min_diff": 1, "max_diff": 3,
			},
			# Zone 4 (z=3 Open Sniper Catwalk + z=2 Contested Lockhouse + z=1 SE Shrine — 3 D1 guards)
			{
				"id": "gallery_marksman", "name": "Catwalk Sniper", "archetype": "MARKSMAN",
				"pos": Vector2i(40, 4), "hp": 15, "atk": 6, "armor": 1, "is_overseer": false,
				"patrol_pts": [Vector2i(40, 4), Vector2i(45, 4), Vector2i(45, 8), Vector2i(40, 8)],
				"min_diff": 1, "max_diff": 3,
			},
			{
				"id": "lockhouse_warden", "name": "Lockhouse Gate-Warden", "archetype": "SHIELD_WARDEN",
				"pos": Vector2i(41, 14), "hp": 22, "atk": 6, "armor": 3, "is_overseer": false,
				"patrol_pts": [Vector2i(41, 14), Vector2i(44, 14), Vector2i(44, 17), Vector2i(41, 17)],
				"min_diff": 1, "max_diff": 3,
			},
			{
				"id": "shrine_guard", "name": "Tempering-Vault Sapper", "archetype": "POWDER_BEARER",
				"pos": Vector2i(39, 24), "hp": 15, "atk": 5, "armor": 1, "is_overseer": false,
				"patrol_pts": [Vector2i(39, 24), Vector2i(44, 24)],
				"min_diff": 1, "max_diff": 3,
			},
			{
				"id": "gallery_apex_marksman", "name": "Citadel Deadeye", "archetype": "MARKSMAN",
				"pos": Vector2i(41, 7), "hp": 16, "atk": 7, "armor": 1, "is_overseer": false,
				"patrol_pts": [Vector2i(41, 7), Vector2i(45, 7)],
				"min_diff": 3, "max_diff": 3,
			},
		],
		"floor_scars": [
			{"pos": Vector2i(14, 5), "kind": "SCORCH"},
			{"pos": Vector2i(22, 4), "kind": "RUBBLE"},
			{"pos": Vector2i(13, 12), "kind": "SCORCH"},
			{"pos": Vector2i(28, 12), "kind": "SCORCH"},
			{"pos": Vector2i(34, 15), "kind": "RUBBLE"},
			{"pos": Vector2i(36, 15), "kind": "RUBBLE"},
			{"pos": Vector2i(19, 26), "kind": "SCORCH"},
			{"pos": Vector2i(14, 24), "kind": "RUBBLE"},
			{"pos": Vector2i(42, 15), "kind": "SCORCH"},
			{"pos": Vector2i(42, 13), "kind": "SCORCH"},
		],
		"decor_props": [
			{"pos": Vector2i(4, 4), "kind": "CRATE_STACK", "offset": Vector2(-6.0, 2.0)},
			{"pos": Vector2i(3, 12), "kind": "SUPPLY_BARRELS", "offset": Vector2(-6.0, 2.0)},
			{"pos": Vector2i(32, 3), "kind": "WEAPON_RACK", "offset": Vector2(6.0, 2.0)},
			{"pos": Vector2i(46, 4), "kind": "WEAPON_RACK", "offset": Vector2(6.0, 2.0)},
			{"pos": Vector2i(46, 12), "kind": "CRATE_STACK", "offset": Vector2(6.0, 2.0)},
			{"pos": Vector2i(46, 20), "kind": "SUPPLY_BARRELS", "offset": Vector2(6.0, 2.0)},
			{"pos": Vector2i(9, 28), "kind": "CRATE_STACK", "offset": Vector2(-6.0, 4.0)},
			{"pos": Vector2i(45, 27), "kind": "SUPPLY_BARRELS", "offset": Vector2(6.0, 4.0)},
		],
		"clerestory_spots": [
			# 4-Zone Color-Temperature Storytelling: Slate-Blue z=4 Intake | Silver-Cyan Quench | Searing Crimson Smelter Heart | Burnished Gold Climax!
			{"pos": Vector2i(6, 5), "color": Color(0.56, 0.72, 0.92, 0.25)},
			{"pos": Vector2i(14, 5), "color": Color(0.56, 0.72, 0.92, 0.24)},
			{"pos": Vector2i(16, 4), "color": Color(0.64, 0.88, 1.0, 0.28)},
			{"pos": Vector2i(13, 13), "color": Color(1.0, 0.42, 0.20, 0.28)},
			{"pos": Vector2i(21, 14), "color": Color(1.0, 0.44, 0.18, 0.30)},
			{"pos": Vector2i(28, 13), "color": Color(1.0, 0.42, 0.20, 0.28)},
			{"pos": Vector2i(16, 22), "color": Color(0.64, 0.88, 1.0, 0.28)},
			{"pos": Vector2i(41, 10), "color": Color(0.66, 0.88, 1.0, 0.26)},
			{"pos": Vector2i(45, 15), "color": Color(1.0, 0.82, 0.44, 0.28)},
			{"pos": Vector2i(44, 26), "color": Color(1.0, 0.80, 0.46, 0.26)},
		],
		"scenic_landmarks": [
			# Zone 1 (z=4 Charging Parapet): Narrow-Gauge Ore Rail -> Beat 1 Derailed Cart(13,3) beside Aqueduct Wheel(16,2) -> Upper Blast Furnace & Spillway Gutter!
			{"kind": "ORE_RAIL", "pos": Vector2i(6, 3), "dir": Vector2i(1, 0), "color_kind": "CART", "axis": "X", "scale": 1.0},
			{"kind": "ORE_RAIL", "pos": Vector2i(8, 3), "dir": Vector2i(1, 0), "color_kind": "GOLD", "axis": "X", "scale": 1.0},
			{"kind": "ORE_RAIL", "pos": Vector2i(10, 3), "dir": Vector2i(1, 0), "color_kind": "GOLD", "axis": "X", "scale": 1.0},
			{"kind": "ORE_RAIL", "pos": Vector2i(12, 3), "dir": Vector2i(1, 0), "color_kind": "GOLD", "axis": "X", "scale": 1.0},
			{"kind": "DERAILED_CART", "pos": Vector2i(13, 3), "dir": Vector2i(1, 0), "color_kind": "GOLD", "axis": "X", "scale": 1.0},
			{"kind": "BLAST_FURNACE", "pos": Vector2i(15, 2), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "SPILLWAY_GUTTER", "pos": Vector2i(16, 3), "dir": Vector2i(0, 1), "color_kind": "SAPPHIRE", "axis": "Z", "scale": 1.0, "length": 6},
			{"kind": "BELLOWS_RIG", "pos": Vector2i(19, 2), "dir": Vector2i(1, 0), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "BLAST_FURNACE", "pos": Vector2i(21, 2), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			# Zone 2 (z=2 Asymmetric Central Crucible Heart): Twin Aligned Furnaces+Bellows, Beat 2 Colossus Dread-Knight Mold(28,11) -> Slag Launder -> Slag-Welded Bulkhead(38,12), Beat 3 Hidden Saboteur's Grotto(20,16) behind Waterfall Curtain(18,15)!
			{"kind": "BLAST_FURNACE", "pos": Vector2i(13, 9), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "BELLOWS_RIG", "pos": Vector2i(15, 9), "dir": Vector2i(-1, 0), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "SLAG_CHANNEL", "pos": Vector2i(13, 10), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0, "length": 2},
			{"kind": "CASTING_BED", "pos": Vector2i(13, 11), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "SPILLWAY_GUTTER", "pos": Vector2i(16, 9), "dir": Vector2i(0, 1), "color_kind": "SAPPHIRE", "axis": "Z", "scale": 1.0, "length": 11},
			{"kind": "SPILLWAY_GUTTER", "pos": Vector2i(16, 15), "dir": Vector2i(1, 0), "color_kind": "SAPPHIRE", "axis": "X", "scale": 1.0, "length": 2},
			{"kind": "SCENIC_WATERFALL", "pos": Vector2i(18, 15), "dir": Vector2i(1, 0), "color_kind": "SAPPHIRE", "axis": "X", "scale": 1.0},
			{"kind": "SABOTEUR_WORKBENCH", "pos": Vector2i(20, 16), "dir": Vector2i(1, 0), "color_kind": "SAPPHIRE", "axis": "X", "scale": 1.0},
			{"kind": "MOLTEN_CASCADE", "pos": Vector2i(20, 9), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "FOUNDRY_WHEEL", "pos": Vector2i(21, 11), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.05},
			{"kind": "CRUCIBLE_CAULDRON", "pos": Vector2i(21, 18), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "BLAST_FURNACE", "pos": Vector2i(28, 9), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "BELLOWS_RIG", "pos": Vector2i(30, 9), "dir": Vector2i(-1, 0), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "SLAG_CHANNEL", "pos": Vector2i(28, 10), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0, "length": 2},
			{"kind": "COLOSSUS_MOLD", "pos": Vector2i(28, 11), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "SLAG_CHANNEL", "pos": Vector2i(29, 12), "dir": Vector2i(1, 0), "color_kind": "GOLD", "axis": "X", "scale": 1.0, "length": 9},
			{"kind": "SLAG_CHANNEL", "pos": Vector2i(39, 12), "dir": Vector2i(1, 0), "color_kind": "GOLD", "axis": "X", "scale": 1.0, "length": 3},
			{"kind": "GANTRY_CRANE", "pos": Vector2i(28, 14), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "SLAG_CHANNEL", "pos": Vector2i(25, 17), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0, "length": 5},
			# Zone 3 (z=0 Sunken Quench Vault & Slag Pit): Triple Waterfall Quench Casting Bed + Cooling Ingot Stacks!
			{"kind": "SPILLWAY_GUTTER", "pos": Vector2i(16, 20), "dir": Vector2i(0, 1), "color_kind": "SAPPHIRE", "axis": "Z", "scale": 1.0, "length": 3},
			{"kind": "CASTING_BED", "pos": Vector2i(16, 22), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "INGOT_STACK", "pos": Vector2i(11, 28), "dir": Vector2i(1, 0), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "INGOT_STACK", "pos": Vector2i(30, 27), "dir": Vector2i(-1, 0), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			# Zone 4 (z=3 Open Catwalk + z=2 Lockhouse Finale): Cooling Waterfall, Crane over Ladle, Beat 4 Warplate Legion Staging(45,12)&(45,18) & Dispatch Stacks!
			{"kind": "SCENIC_WATERFALL", "pos": Vector2i(41, 9), "dir": Vector2i(0, 1), "color_kind": "SAPPHIRE", "axis": "Z", "scale": 1.0},
			{"kind": "CASTING_BED", "pos": Vector2i(42, 12), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "GANTRY_CRANE", "pos": Vector2i(42, 14), "dir": Vector2i(1, 0), "color_kind": "GOLD", "axis": "X", "scale": 1.0},
			{"kind": "WARPLATE_STAGING", "pos": Vector2i(45, 12), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "WARPLATE_STAGING", "pos": Vector2i(45, 18), "dir": Vector2i(0, -1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "INGOT_STACK", "pos": Vector2i(40, 19), "dir": Vector2i(1, 0), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
			{"kind": "INGOT_STACK", "pos": Vector2i(46, 19), "dir": Vector2i(-1, 0), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
		],
		"room_meta": [
			{"name": "Open Ore-Charging Parapet (z=4)", "rect": Rect2i(2, 3, 24, 6)},
			{"name": "Upper Smelter Gap & Valve Deck (z=4)", "rect": Rect2i(27, 3, 10, 6)},
			{"name": "Central Crucible Pouring Heart (z=2)", "rect": Rect2i(3, 10, 31, 10)},
			{"name": "Sunken Quench Vault & Cliffside Hoist (z=0)", "rect": Rect2i(8, 20, 27, 9)},
			{"name": "Foreman's Iron Sniper Catwalk (z=3)", "rect": Rect2i(39, 3, 9, 7)},
			{"name": "3-Beat Press & Dispatch Lockhouse (z=2)", "rect": Rect2i(34, 11, 14, 10)},
			{"name": "SE Leyline Tempering Shrine (z=1)", "rect": Rect2i(38, 22, 10, 6)},
		],
		"accident_challenges": [
			{"id": "gravity_drop", "title": "Two-Floor Plunge", "desc": "Bowl a boulder or drop a foe from the z=4 Charging Parapet onto the z=2 Crucible Floor", "reward_slag": 75, "done": false},
			{"id": "piston_crush", "title": "Forge Stamped", "desc": "Crush a foe beneath an Obsidian Forge Drop-Hammer or Overhead Molten Ladle", "reward_slag": 75, "done": false},
			{"id": "express_delivery", "title": "Express Delivery", "desc": "Ship an Oil Cask across the 5-tile Molten Abyss on the Ore-Shuttle or hurl a Ravine Lob to blast a foe", "reward_slag": 75, "done": false},
			{"id": "thermal_shock", "title": "Thermal Shock", "desc": "Trigger Quench Steam or Molten Flash on a live Casting Bed or Slag-Sluice channel", "reward_slag": 75, "done": false},
		],
		"difficulty_conditions": {"1": "CLEAR", "2": "OIL_SEEP", "3": "VOLATILE_AIR"},
	}

# ------------------------------------------------------------------------------
# 8-Pillar 100-Point Curated Map Scoring Engine (`docs/MAP_DESIGN_RUBRIC.md`)
# Computes objective topology, obstacle overlap, synergy density, enemy choreography,
# 4-Hero affordance, 3-tier difficulty escalation, pacing/fairness, & written critique!
# ------------------------------------------------------------------------------

static func _bfs_route_path(doc: Dictionary, difficulty: int, allow_wood_bridges: bool, allow_1tile_jump: bool, blocked_extra: Dictionary = {}) -> Array[Vector2i]:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	var bridges: Dictionary = doc.get("wooden_bridges", {})
	var elev: Dictionary = doc.get("elevation", {})
	var ramps: Dictionary = doc.get("ramps", {})
	var start_p: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var goal_p: Vector2i = doc.get("stairs_pos", Vector2i(mw - 4, 4))
	var empty_res: Array[Vector2i] = []
	if walls.has(start_p) or walls.has(goal_p):
		return empty_res

	var obs_walk: Dictionary = {}
	var obs_elev: Dictionary = {}
	var hoist_tiles: Dictionary = {}
	var slag_blocked: Dictionary = {}
	for ob0 in doc.get("obstacles", []):
		if not _passes_diff(ob0, difficulty):
			continue
		var ok: String = str(ob0.get("kind", ""))
		var op: Vector2i = ob0.get("pos", Vector2i(-1, -1))
		if ok == "DRAWBRIDGE" or ok == "CRUMBLING_SLAB":
			obs_walk[op] = true
		elif ok == "RAIL_SHUTTLE" or ok == "SAW_TRACK":
			var deck_e: int = int(elev.get(op, 1))
			for ltp_s in _trace_obs_lane_static(doc, ob0):
				obs_walk[ltp_s] = true
				obs_elev[ltp_s] = deck_e
		elif ok == "FORGE_HOIST":
			obs_walk[op] = true
			hoist_tiles[op] = true
		elif ok == "SLAG_SEALED_GATE" and not bool(ob0.get("start_open", false)):
			slag_blocked[op] = true

	var came_from: Dictionary = {start_p: start_p}
	var queue: Array[Vector2i] = [start_p]
	var head: int = 0
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur == goal_p:
			var path: Array[Vector2i] = []
			var step_p: Vector2i = goal_p
			while step_p != start_p:
				path.append(step_p)
				step_p = came_from[step_p]
			path.append(start_p)
			path.reverse()
			return path
		var ce: int = int(obs_elev.get(cur, elev.get(cur, 1)))
		for d in dirs:
			var np: Vector2i = cur + d
			if np.x <= 0 or np.y <= 0 or np.x >= mw - 1 or np.y >= mh - 1:
				continue
			if walls.has(np) or blocked_extra.has(np) or slag_blocked.has(np):
				continue
			var is_chasm_tile: bool = chasms.has(np) and not obs_walk.has(np)
			if not allow_wood_bridges and bridges.has(np):
				is_chasm_tile = true
			if is_chasm_tile:
				if allow_1tile_jump:
					var land: Vector2i = cur + d * 2
					if land.x > 0 and land.y > 0 and land.x < mw - 1 and land.y < mh - 1:
						if not came_from.has(land) and not walls.has(land) and not blocked_extra.has(land) and (not chasms.has(land) or obs_walk.has(land)):
							if (int(obs_elev.get(land, elev.get(land, 1))) - ce) <= 1:
								came_from[land] = cur
								queue.append(land)
				continue
			if came_from.has(np):
				continue
			var ne: int = int(obs_elev.get(np, elev.get(np, 1)))
			if (ne - ce) >= 2 and not (ramps.has(cur) or ramps.has(np) or hoist_tiles.has(cur) or hoist_tiles.has(np)):
				continue
			came_from[np] = cur
			queue.append(np)
	return empty_res

static func _has_structural_divider(walls: Dictionary, chasms: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	var steps: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
	if steps <= 1:
		return false
	for i in range(1, steps):
		var t: float = float(i) / float(steps)
		var p := Vector2i(int(round(lerpf(float(a.x), float(b.x), t))), int(round(lerpf(float(a.y), float(b.y), t))))
		if walls.has(p) or chasms.has(p):
			return true
	return false

static func _count_distinct_routes(doc: Dictionary, difficulty: int, out_paths: Array = [], capture_paths: bool = false) -> int:
	var start_p: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var goal_p: Vector2i = doc.get("stairs_pos", Vector2i(10, 4))
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	var blocked: Dictionary = {}
	var route_samples: Array = [] # Array of Array[Vector2i] (30%, 50%, 70% corridor checkpoints)
	for _attempt in range(5):
		var path: Array[Vector2i] = _bfs_route_path(doc, difficulty, true, true, blocked)
		if path.is_empty():
			break
		var n_p: int = path.size()
		var cur_samps: Array[Vector2i] = [
			path[clampi(int(n_p * 0.30), 0, n_p - 1)],
			path[clampi(int(n_p * 0.50), 0, n_p - 1)],
			path[clampi(int(n_p * 0.70), 0, n_p - 1)],
		]
		var truly_separated: bool = route_samples.is_empty()
		if not truly_separated:
			# Route counts as genuinely distinct ONLY if a real wall or chasm separates it from every prior route
			# across at least one corridor checkpoint (so an empty open box ALWAYS scores 1 undivided room!).
			truly_separated = true
			for prev_samps in route_samples:
				var separated_from_prev: bool = false
				for si in range(3):
					if _has_structural_divider(walls, chasms, (prev_samps as Array)[si] as Vector2i, cur_samps[si]):
						separated_from_prev = true
						break
				if not separated_from_prev:
					truly_separated = false
					break
		if truly_separated:
			route_samples.append(cur_samps)
			if capture_paths and out_paths.size() < 4:
				var p_copy: Array[Vector2i] = []
				p_copy.assign(path)
				out_paths.append(p_copy)
		# Mask out a 2-tile band around the interior corridor of this route (keeping Spawn/Exit vestibules open)
		var i0: int = maxi(1, int(path.size() * 0.20))
		var i1: int = mini(path.size() - 2, int(path.size() * 0.80))
		var masked_any: bool = false
		for i in range(i0, i1 + 1):
			var pt: Vector2i = path[i]
			if (pt - start_p).length() <= 4.0 or (pt - goal_p).length() <= 4.0:
				continue
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var mp := Vector2i(pt.x + dx, pt.y + dy)
					if (mp - start_p).length() > 3.5 and (mp - goal_p).length() > 3.5:
						blocked[mp] = true
						masked_any = true
		if not masked_any:
			break
	return route_samples.size()

static func _min_dist_to_any(p: Vector2i, pts: Array) -> float:
	var best: float = 999.0
	for q in pts:
		var qv: Vector2i = q as Vector2i
		var d: float = (p - qv).length()
		if d < best:
			best = d
	return best

static func _grade_for_score(total: int, penalty_total: int = 0, sim_verified: bool = false) -> Dictionary:
	return RubricV5Script.grade_for_score(total, penalty_total, sim_verified)

static func _has_wall_only_los(walls: Dictionary, a: Vector2i, b: Vector2i) -> bool:
	var steps: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
	if steps <= 1:
		return true
	for i in range(1, steps):
		var t: float = float(i) / float(steps)
		var p := Vector2i(int(round(lerpf(float(a.x), float(b.x), t))), int(round(lerpf(float(a.y), float(b.y), t))))
		if walls.has(p):
			return false
	return true

static func _min_dist_with_los(walls: Dictionary, p: Vector2i, pts: Array, max_d: float) -> float:
	var best: float = 999.0
	for q in pts:
		var qv: Vector2i = q as Vector2i
		var d: float = (p - qv).length()
		if d < best and d <= max_d and _has_wall_only_los(walls, p, qv):
			best = d
	return best

static func _trace_obs_lane_static(doc: Dictionary, ob0: Dictionary) -> Array[Vector2i]:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var doors: Dictionary = doc.get("doors", {})
	var ok: String = str(ob0.get("kind", ""))
	var op: Vector2i = ob0.get("pos", Vector2i(0, 0))
	var out: Array[Vector2i] = []
	if not (ok in ["FLAME_VENT", "SHOCK_COIL", "SAW_TRACK", "RAIL_SHUTTLE", "BELLOWS_DAMPER", "SLAG_SLUICE"]):
		out.append(op)
		return out
	var odir: Vector2i = ob0.get("dir", Vector2i(1, 0))
	if odir == Vector2i.ZERO:
		odir = Vector2i(1, 0)
	var olen: int = clampi(int(ob0.get("length", 3)), 1, 8)
	for i in range(olen):
		var tp: Vector2i = op + odir * i
		if tp.x <= 0 or tp.y <= 0 or tp.x >= mw - 1 or tp.y >= mh - 1:
			break
		if i > 0 and (walls.has(tp) or (doors.has(tp) and not bool(doors[tp].get("open", false)))):
			break
		out.append(tp)
	return out

static func _is_choke_framed(walls: Dictionary, chasms: Dictionary, gate_or_door_set: Dictionary, p: Vector2i) -> bool:
	var is_solid := func(q: Vector2i) -> bool:
		return walls.has(q) or chasms.has(q) or gate_or_door_set.has(q)
	var ns_framed: bool = is_solid.call(p + Vector2i(0, -1)) and is_solid.call(p + Vector2i(0, 1))
	var ew_framed: bool = is_solid.call(p + Vector2i(-1, 0)) and is_solid.call(p + Vector2i(1, 0))
	return ns_framed or ew_framed

static func _compute_min_route_resistance(doc: Dictionary, difficulty: int, out_path: Array[Vector2i] = [], capture_path: bool = false) -> int:
	## Adversarial Anti-Bypass Dijkstra: computes the LOWEST possible mechanical/combat resistance
	## a player must face to walk/jump from Spawn to Exit. Cost 0 = Free-Walk Bypass Highway cheese!
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	var bridges: Dictionary = doc.get("wooden_bridges", {})
	var doors: Dictionary = doc.get("doors", {})
	var elev: Dictionary = doc.get("elevation", {})
	var ramps: Dictionary = doc.get("ramps", {})
	var start_p: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var goal_p: Vector2i = doc.get("stairs_pos", Vector2i(mw - 4, 4))
	if walls.has(start_p) or walls.has(goal_p):
		return -1

	var tile_cost: Dictionary = {}
	var obs_walk: Dictionary = {}
	var obs_elev: Dictionary = {}
	var hoist_tiles: Dictionary = {}
	var slag_blocked: Dictionary = {}
	for ob0 in doc.get("obstacles", []):
		if not _passes_diff(ob0, difficulty):
			continue
		var ok: String = str(ob0.get("kind", ""))
		var op: Vector2i = ob0.get("pos", Vector2i(-1, -1))
		var lane: Array[Vector2i] = _trace_obs_lane_static(doc, ob0)
		if ok == "DRAWBRIDGE" or ok == "CRUMBLING_SLAB":
			obs_walk[op] = true
		elif ok == "RAIL_SHUTTLE" or ok == "SAW_TRACK":
			var deck_e: int = int(elev.get(op, 1))
			for ltp_s in lane:
				obs_walk[ltp_s] = true
				obs_elev[ltp_s] = deck_e
		elif ok == "FORGE_HOIST":
			obs_walk[op] = true
			hoist_tiles[op] = true
		elif ok == "SLAG_SEALED_GATE" and not bool(ob0.get("start_open", false)):
			slag_blocked[op] = true
		var add_c: int = 3 if (ok == "RAIL_SHUTTLE" or ok == "FORGE_HOIST") else 4
		for ltp in lane:
			tile_cost[ltp] = int(tile_cost.get(ltp, 0)) + add_c
	for tr0 in doc.get("traps", []):
		if _passes_diff(tr0, difficulty):
			var tp_t: Vector2i = tr0.get("pos", Vector2i(-1, -1))
			tile_cost[tp_t] = int(tile_cost.get(tp_t, 0)) + 2
	for dp in doors.keys():
		if _passes_diff(doors[dp], difficulty):
			var mat_d: String = str(doors[dp].get("material", "WOOD"))
			if mat_d == "IRON" or bool(doors[dp].get("barred", false)):
				tile_cost[dp] = int(tile_cost.get(dp, 0)) + 2
	for bp in bridges.keys():
		tile_cost[bp] = int(tile_cost.get(bp, 0)) + 3

	# Guard threat zone (within 2.5 tiles with clear wall LOS of any guard patrol tile)
	var guard_pts: Array[Vector2i] = []
	for mon0 in doc.get("monsters", []):
		if not _passes_diff(mon0, difficulty):
			continue
		guard_pts.append(mon0.get("pos", Vector2i(-1, -1)))
		for wp in mon0.get("patrol_pts", []):
			guard_pts.append(wp as Vector2i)
	for gp_m in guard_pts:
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var np := Vector2i(gp_m.x + dx, gp_m.y + dy)
				if np.x <= 0 or np.y <= 0 or np.x >= mw - 1 or np.y >= mh - 1 or walls.has(np):
					continue
				if (np - gp_m).length() <= 2.5 and _has_wall_only_los(walls, gp_m, np):
					tile_cost[np] = maxi(int(tile_cost.get(np, 0)), 4)

	var dist_map: Dictionary = {start_p: 0}
	var came_from: Dictionary = {}
	var open_pts: Array[Vector2i] = [start_p]
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var iters: int = 0
	while not open_pts.is_empty() and iters < 12000:
		iters += 1
		var best_i: int = 0
		var best_c: int = int(dist_map.get(open_pts[0], 99999))
		for i in range(1, open_pts.size()):
			var c_i: int = int(dist_map.get(open_pts[i], 99999))
			if c_i < best_c:
				best_c = c_i
				best_i = i
		var cur: Vector2i = open_pts[best_i]
		open_pts.remove_at(best_i)
		if cur == goal_p:
			if capture_path:
				out_path.clear()
				var rev: Array[Vector2i] = []
				var trace: Vector2i = goal_p
				var guard: int = 0
				while guard < 12000:
					guard += 1
					rev.append(trace)
					if trace == start_p or not came_from.has(trace):
						break
					trace = came_from[trace] as Vector2i
				rev.reverse()
				out_path.assign(rev)
			return best_c
		var ce: int = int(obs_elev.get(cur, elev.get(cur, 1)))
		for d in dirs:
			var np: Vector2i = cur + d
			if np.x <= 0 or np.y <= 0 or np.x >= mw - 1 or np.y >= mh - 1 or walls.has(np) or slag_blocked.has(np):
				continue
			var is_ch: bool = chasms.has(np) and not obs_walk.has(np)
			if is_ch:
				var land: Vector2i = cur + d * 2
				if land.x > 0 and land.y > 0 and land.x < mw - 1 and land.y < mh - 1 and not walls.has(land) and (not chasms.has(land) or obs_walk.has(land)):
					if (int(obs_elev.get(land, elev.get(land, 1))) - ce) <= 1:
						var nc_j: int = best_c + 3 + int(tile_cost.get(land, 0))
						if nc_j < int(dist_map.get(land, 99999)):
							dist_map[land] = nc_j
							if capture_path:
								came_from[land] = cur
							open_pts.append(land)
				continue
			var ne: int = int(obs_elev.get(np, elev.get(np, 1)))
			if (ne - ce) >= 2 and not (ramps.has(cur) or ramps.has(np) or hoist_tiles.has(cur) or hoist_tiles.has(np)):
				continue
			var nc: int = best_c + int(tile_cost.get(np, 0))
			if nc < int(dist_map.get(np, 99999)):
				dist_map[np] = nc
				if capture_path:
					came_from[np] = cur
				open_pts.append(np)
	return -1

static func _compute_post_overseer_mech_resistance(doc: Dictionary, difficulty: int) -> int:
	## Anti-Rush Audit: computes lowest PURE MECHANICAL resistance between the closest Overseer
	## patrol tile and the Exit Stairs (ignoring walk-pastable normal guards & unlocked wood doors!).
	## Catches "snipe the Overseer and sprint straight past everything to the Exit" cheese!
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	var bridges: Dictionary = doc.get("wooden_bridges", {})
	var doors: Dictionary = doc.get("doors", {})
	var elev: Dictionary = doc.get("elevation", {})
	var ramps: Dictionary = doc.get("ramps", {})
	var goal_p: Vector2i = doc.get("stairs_pos", Vector2i(mw - 4, 4))
	if walls.has(goal_p):
		return -1

	var start_pts: Array[Vector2i] = []
	for mon0 in doc.get("monsters", []):
		if not _passes_diff(mon0, difficulty) or not bool(mon0.get("is_overseer", false)):
			continue
		var mp: Vector2i = mon0.get("pos", Vector2i(-1, -1))
		if mp.x > 0 and mp.y > 0 and not walls.has(mp):
			start_pts.append(mp)
		for wp in mon0.get("patrol_pts", []):
			var wpv: Vector2i = wp as Vector2i
			if wpv.x > 0 and wpv.y > 0 and not walls.has(wpv):
				start_pts.append(wpv)
	if start_pts.is_empty():
		return -1

	var gate_door_set: Dictionary = {}
	for dp_f in doors.keys():
		if _passes_diff(doors[dp_f], difficulty):
			gate_door_set[dp_f] = true
	for ob_f in doc.get("obstacles", []):
		if _passes_diff(ob_f, difficulty) and str(ob_f.get("kind", "")) == "WINCH_GATE":
			gate_door_set[ob_f["pos"]] = true

	var tile_cost: Dictionary = {}
	var obs_walk: Dictionary = {}
	var obs_elev: Dictionary = {}
	var hoist_tiles: Dictionary = {}
	var slag_blocked: Dictionary = {}
	for ob0 in doc.get("obstacles", []):
		if not _passes_diff(ob0, difficulty):
			continue
		var ok: String = str(ob0.get("kind", ""))
		var op: Vector2i = ob0.get("pos", Vector2i(-1, -1))
		if ok == "SEAL_LOCK":
			continue
		if ok == "SLAG_SEALED_GATE" and not bool(ob0.get("start_open", false)):
			slag_blocked[op] = true
			continue
		if ok == "DRAWBRIDGE" or ok == "CRUMBLING_SLAB":
			obs_walk[op] = true
			tile_cost[op] = int(tile_cost.get(op, 0)) + 3
		elif ok == "RAIL_SHUTTLE" or ok == "SAW_TRACK":
			var deck_e: int = int(elev.get(op, 1))
			var ride_cost: int = 3 if ok == "RAIL_SHUTTLE" else 4
			for ltp_s in _trace_obs_lane_static(doc, ob0):
				obs_walk[ltp_s] = true
				obs_elev[ltp_s] = deck_e
				tile_cost[ltp_s] = int(tile_cost.get(ltp_s, 0)) + ride_cost
		elif ok == "FORGE_HOIST":
			obs_walk[op] = true
			hoist_tiles[op] = true
			tile_cost[op] = int(tile_cost.get(op, 0)) + 3
		elif ok == "WINCH_GATE":
			if _is_choke_framed(walls, chasms, gate_door_set, op):
				tile_cost[op] = int(tile_cost.get(op, 0)) + 4
		else:
			for ltp in _trace_obs_lane_static(doc, ob0):
				tile_cost[ltp] = int(tile_cost.get(ltp, 0)) + 4
	for tr0 in doc.get("traps", []):
		if _passes_diff(tr0, difficulty):
			var tp_t: Vector2i = tr0.get("pos", Vector2i(-1, -1))
			tile_cost[tp_t] = int(tile_cost.get(tp_t, 0)) + 2
	for dp in doors.keys():
		if _passes_diff(doors[dp], difficulty):
			var mat_d: String = str(doors[dp].get("material", "WOOD"))
			if (mat_d == "IRON" or bool(doors[dp].get("barred", false))) and _is_choke_framed(walls, chasms, gate_door_set, dp as Vector2i):
				tile_cost[dp] = int(tile_cost.get(dp, 0)) + 3
	for bp in bridges.keys():
		tile_cost[bp] = int(tile_cost.get(bp, 0)) + 3

	var dist_map: Dictionary = {}
	var open_pts: Array[Vector2i] = []
	for sp_s in start_pts:
		if not dist_map.has(sp_s):
			dist_map[sp_s] = 0
			open_pts.append(sp_s)
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var iters: int = 0
	while not open_pts.is_empty() and iters < 12000:
		iters += 1
		var best_i: int = 0
		var best_c: int = int(dist_map.get(open_pts[0], 99999))
		for i in range(1, open_pts.size()):
			var c_i: int = int(dist_map.get(open_pts[i], 99999))
			if c_i < best_c:
				best_c = c_i
				best_i = i
		var cur: Vector2i = open_pts[best_i]
		open_pts.remove_at(best_i)
		if cur == goal_p:
			return best_c
		var ce: int = int(obs_elev.get(cur, elev.get(cur, 1)))
		for d in dirs:
			var np: Vector2i = cur + d
			if np.x <= 0 or np.y <= 0 or np.x >= mw - 1 or np.y >= mh - 1 or walls.has(np) or slag_blocked.has(np):
				continue
			var is_ch: bool = chasms.has(np) and not obs_walk.has(np)
			if is_ch:
				var land: Vector2i = cur + d * 2
				if land.x > 0 and land.y > 0 and land.x < mw - 1 and land.y < mh - 1 and not walls.has(land) and (not chasms.has(land) or obs_walk.has(land)):
					if (int(obs_elev.get(land, elev.get(land, 1))) - ce) <= 1:
						var nc_j: int = best_c + 3 + int(tile_cost.get(land, 0))
						if nc_j < int(dist_map.get(land, 99999)):
							dist_map[land] = nc_j
							open_pts.append(land)
				continue
			var ne: int = int(obs_elev.get(np, elev.get(np, 1)))
			if (ne - ce) >= 2 and not (ramps.has(cur) or ramps.has(np) or hoist_tiles.has(cur) or hoist_tiles.has(np)):
				continue
			var nc: int = best_c + int(tile_cost.get(np, 0))
			if nc < int(dist_map.get(np, 99999)):
				dist_map[np] = nc
				open_pts.append(np)
	return -1

static func _expand_patrol_segment_tiles(mon0: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var seen: Dictionary = {}
	var add_p := func(q: Vector2i) -> void:
		if not seen.has(q):
			seen[q] = true
			out.append(q)
	var mp: Vector2i = mon0.get("pos", Vector2i(-1, -1))
	if mp.x >= 0 and mp.y >= 0:
		add_p.call(mp)
	var ppts: Array = mon0.get("patrol_pts", [])
	for i in range(ppts.size()):
		var a: Vector2i = ppts[i] as Vector2i
		add_p.call(a)
		if ppts.size() >= 2:
			var b: Vector2i = ppts[(i + 1) % ppts.size()] as Vector2i
			var steps: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
			for s in range(1, steps):
				var t: float = float(s) / float(steps)
				add_p.call(Vector2i(int(round(lerpf(float(a.x), float(b.x), t))), int(round(lerpf(float(a.y), float(b.y), t)))))
	return out

static func _bfs_point_to_point(doc: Dictionary, difficulty: int, start_p: Vector2i, goal_p: Vector2i, blocked_extra: Dictionary = {}, allow_chasm_jumps: bool = true) -> Array[Vector2i]:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var chasms: Dictionary = doc.get("chasms", {})
	var elev: Dictionary = doc.get("elevation", {})
	var ramps: Dictionary = doc.get("ramps", {})
	var empty_res: Array[Vector2i] = []
	if walls.has(start_p) or walls.has(goal_p) or blocked_extra.has(start_p) or blocked_extra.has(goal_p):
		return empty_res
	var obs_walk: Dictionary = {}
	var obs_elev: Dictionary = {}
	var hoist_tiles: Dictionary = {}
	var slag_blocked: Dictionary = {}
	for ob0 in doc.get("obstacles", []):
		if not _passes_diff(ob0, difficulty):
			continue
		var ok: String = str(ob0.get("kind", ""))
		var op: Vector2i = ob0.get("pos", Vector2i(-1, -1))
		if ok == "DRAWBRIDGE" or ok == "CRUMBLING_SLAB":
			obs_walk[op] = true
		elif ok == "RAIL_SHUTTLE" or ok == "SAW_TRACK":
			var deck_e: int = int(elev.get(op, 1))
			for ltp_s in _trace_obs_lane_static(doc, ob0):
				obs_walk[ltp_s] = true
				obs_elev[ltp_s] = deck_e
		elif ok == "FORGE_HOIST":
			obs_walk[op] = true
			hoist_tiles[op] = true
		elif ok == "SLAG_SEALED_GATE" and not bool(ob0.get("start_open", false)):
			slag_blocked[op] = true
	var came_from: Dictionary = {start_p: start_p}
	var queue: Array[Vector2i] = [start_p]
	var head: int = 0
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur == goal_p:
			var path: Array[Vector2i] = []
			var step_p: Vector2i = goal_p
			while step_p != start_p:
				path.append(step_p)
				step_p = came_from[step_p]
			path.append(start_p)
			path.reverse()
			return path
		var ce: int = int(obs_elev.get(cur, elev.get(cur, 1)))
		for d in dirs:
			var np: Vector2i = cur + d
			if np.x <= 0 or np.y <= 0 or np.x >= mw - 1 or np.y >= mh - 1:
				continue
			if walls.has(np) or blocked_extra.has(np) or slag_blocked.has(np):
				continue
			var is_chasm_tile: bool = chasms.has(np) and not obs_walk.has(np)
			if is_chasm_tile:
				if allow_chasm_jumps:
					var land: Vector2i = cur + d * 2
					if land.x > 0 and land.y > 0 and land.x < mw - 1 and land.y < mh - 1:
						if not came_from.has(land) and not walls.has(land) and not blocked_extra.has(land) and (not chasms.has(land) or obs_walk.has(land)):
							if (int(obs_elev.get(land, elev.get(land, 1))) - ce) <= 1:
								came_from[land] = cur
								queue.append(land)
				continue
			if came_from.has(np):
				continue
			var ne: int = int(obs_elev.get(np, elev.get(np, 1)))
			if (ne - ce) >= 2 and not (ramps.has(cur) or ramps.has(np) or hoist_tiles.has(cur) or hoist_tiles.has(np)):
				continue
			came_from[np] = cur
			queue.append(np)
	return empty_res

static func _prism_has_cardinal_target(doc: Dictionary, prp: Vector2i, patrol_tile_set: Dictionary, target_prop_set: Dictionary) -> bool:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var surfaces: Dictionary = doc.get("surfaces", {})
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		for step in range(1, 15):
			var tp: Vector2i = prp + d * step
			if tp.x <= 0 or tp.y <= 0 or tp.x >= mw - 1 or tp.y >= mh - 1 or walls.has(tp):
				break
			if patrol_tile_set.has(tp) or target_prop_set.has(tp) or str(surfaces.get(tp, "")) in ["WET", "OIL"]:
				return true
	return false

static func _plate_jet_hits_target(doc: Dictionary, tr0: Dictionary, patrol_tile_set: Dictionary, flammable_set: Dictionary, prop_set: Dictionary) -> bool:
	if not tr0.has("nozzle_pos"):
		return true
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var walls: Dictionary = doc.get("walls", {})
	var bridges: Dictionary = doc.get("wooden_bridges", {})
	var noz: Vector2i = tr0["nozzle_pos"]
	var jdir: Vector2i = tr0.get("jet_dir", Vector2i(0, -1))
	if jdir == Vector2i.ZERO:
		jdir = Vector2i(0, -1)
	for step in range(1, 11):
		var tp: Vector2i = noz + jdir * step
		if tp.x <= 0 or tp.y <= 0 or tp.x >= mw - 1 or tp.y >= mh - 1 or walls.has(tp):
			break
		if patrol_tile_set.has(tp) or flammable_set.has(tp) or bridges.has(tp) or prop_set.has(tp):
			return true
	return false

# ------------------------------------------------------------------------------
# Pure Static Obstacle Cycle Evaluator (Mirrors ObstacleSystem.gd + DIFFICULTY_TIERS)
# ------------------------------------------------------------------------------

static func evaluate_obstacle_cycle(ob: Dictionary, t: float, difficulty: int = 1) -> Dictionary:
	var diff: int = clampi(difficulty, 1, 3)
	var diff_cfg: Dictionary = get_difficulty_cfg(diff)
	var spd_mult: float = float(diff_cfg.get("obstacle_speed_mult", 1.0))
	var crm_mult: float = float(diff_cfg.get("crumble_time_mult", 1.0))
	var kind: String = str(ob.get("kind", "FLAME_VENT"))
	var odef: Dictionary = get_obstacle_def(kind)
	var base_period: float = maxf(0.8, float(ob.get("period", odef["default_period"])))
	var base_active: float = maxf(0.25, float(ob.get("active_dur", odef["default_active"])))
	var eff_period: float = maxf(0.75, base_period / spd_mult)
	var eff_active: float = maxf(0.22, (base_active * crm_mult) if kind == "CRUMBLING_SLAB" else (base_active / spd_mult))
	var period: float = maxf(0.75, eff_period)
	var act_d: float = clampf(eff_active, 0.22, period * 0.85)
	var phase: float = fposmod(float(ob.get("phase", 0.0)), period)

	match kind:
		"FLAME_VENT", "SHOCK_COIL", "FORGE_PISTON":
			var clk: float = fposmod(phase + t, period)
			var tele_cap: float = 0.65 if kind == "FLAME_VENT" else (0.70 if kind == "SHOCK_COIL" else 0.62)
			var tele_win: float = minf(tele_cap, (period - act_d) * 0.55)
			if clk < act_d:
				return {"active": true, "telegraph": false, "u": 1.0, "docked": -1, "period": period, "active_dur": act_d, "cycle_t": clk, "state": "ACTIVE"}
			elif clk >= period - tele_win:
				var tu: float = clampf((clk - (period - tele_win)) / maxf(0.001, tele_win), 0.0, 1.0)
				return {"active": false, "telegraph": true, "u": tu, "docked": -1, "period": period, "active_dur": act_d, "cycle_t": clk, "state": "TELEGRAPH"}
			return {"active": false, "telegraph": false, "u": 0.0, "docked": -1, "period": period, "active_dur": act_d, "cycle_t": clk, "state": "IDLE"}
		"SAW_TRACK":
			var p_saw: float = maxf(1.0, period)
			var saw_t0: float = fposmod(phase / maxf(0.5, period), 1.0)
			var raw_u: float = fposmod(saw_t0 + (2.0 / p_saw) * t, 2.0)
			var u_saw: float = raw_u if raw_u <= 1.0 else (2.0 - raw_u)
			var dock_s: int = 0 if u_saw <= 0.001 else (1 if u_saw >= 0.999 else -1)
			return {"active": true, "telegraph": false, "u": u_saw, "docked": dock_s, "period": p_saw, "active_dur": act_d, "cycle_t": fposmod(phase + t, p_saw), "state": "ACTIVE"}
		"RAIL_SHUTTLE", "FORGE_HOIST":
			var p_eff: float = maxf(1.0, period)
			var d_eff: float = clampf(act_d, 0.15, p_eff * 0.42)
			var travel: float = maxf(0.16, (p_eff - 2.0 * d_eff) * 0.5)
			var c: float = fposmod(phase + t, p_eff)
			if c < d_eff:
				return {"active": false, "telegraph": false, "u": 0.0, "docked": 0, "period": p_eff, "active_dur": d_eff, "cycle_t": c, "state": "IDLE"}
			elif c < d_eff + travel:
				var u1: float = clampf((c - d_eff) / travel, 0.0, 1.0)
				return {"active": true, "telegraph": false, "u": 0.5 - 0.5 * cos(u1 * PI), "docked": -1, "period": p_eff, "active_dur": d_eff, "cycle_t": c, "state": "ACTIVE"}
			elif c < 2.0 * d_eff + travel:
				return {"active": false, "telegraph": false, "u": 1.0, "docked": 1, "period": p_eff, "active_dur": d_eff, "cycle_t": c, "state": "IDLE"}
			else:
				var u2: float = clampf((c - (2.0 * d_eff + travel)) / travel, 0.0, 1.0)
				return {"active": true, "telegraph": false, "u": 0.5 + 0.5 * cos(u2 * PI), "docked": -1, "period": p_eff, "active_dur": d_eff, "cycle_t": c, "state": "ACTIVE"}
		"DRAWBRIDGE", "WINCH_GATE":
			var sw_pos: Vector2i = _arr_to_vec2i(ob.get("linked_switch_pos", Vector2i(-1, -1)), Vector2i(-1, -1))
			var has_sw: bool = (sw_pos != Vector2i(-1, -1))
			var want_open: bool = bool(ob.get("start_open", false))
			var clk_t: float = 0.0
			if not has_sw:
				clk_t = fposmod(phase + t, period)
				want_open = (clk_t < act_d)
			return {"active": want_open, "telegraph": false, "u": 1.0 if want_open else 0.0, "docked": 1 if want_open else 0, "period": period, "active_dur": act_d, "cycle_t": clk_t, "state": "OPEN" if want_open else "CLOSED"}
		"CRUMBLING_SLAB":
			return {"active": false, "telegraph": false, "u": 0.0, "docked": 0, "period": period, "active_dur": act_d, "cycle_t": 0.0, "state": "INTACT"}
		"BELLOWS_DAMPER":
			return {"active": false, "telegraph": false, "u": 0.0, "docked": -1, "period": period, "active_dur": act_d, "cycle_t": 0.0, "state": "IDLE"}
		"SLAG_SLUICE":
			var sl_dur: float = maxf(4.0, period)
			return {"active": false, "telegraph": false, "u": 0.0, "docked": -1, "period": sl_dur, "active_dur": sl_dur, "cycle_t": 0.0, "state": "IDLE"}
		"SEAL_LOCK", "SLAG_SEALED_GATE":
			return {"active": false, "telegraph": false, "u": 0.0, "docked": 0, "period": period, "active_dur": act_d, "cycle_t": 0.0, "state": "CLOSED"}
		_:
			return {"active": false, "telegraph": false, "u": 0.0, "docked": -1, "period": period, "active_dur": act_d, "cycle_t": 0.0, "state": "IDLE"}

static func _nearest_with_los_pt(walls: Dictionary, src: Vector2i, candidates: Array, max_d: float) -> Vector2i:
	var best_p := Vector2i(-999, -999)
	var best_d: float = max_d + 0.001
	for c_v in candidates:
		var cp: Vector2i = c_v as Vector2i
		if cp == src:
			continue
		var d: float = (cp - src).length()
		if d <= max_d and d < best_d and _has_wall_only_los(walls, src, cp):
			best_d = d
			best_p = cp
	return best_p

static func _add_synergy_edge(edges: Array[Dictionary], seen: Dictionary, a: Vector2i, b: Vector2i, kind: String, cap: int = 96) -> void:
	if edges.size() >= cap or a == b or a.x < 0 or b.x < 0:
		return
	var key: String = "%s|%d,%d|%d,%d" % [kind, a.x, a.y, b.x, b.y]
	var rev_key: String = "%s|%d,%d|%d,%d" % [kind, b.x, b.y, a.x, a.y]
	if seen.has(key) or seen.has(rev_key):
		return
	seen[key] = true
	edges.append({"a": a, "b": b, "kind": kind})

static func _build_spatial_telemetry(
	mw: int,
	mh: int,
	pp: Vector2i,
	spawn_valid: bool,
	walls: Dictionary,
	chasms: Dictionary,
	doors: Dictionary,
	surfaces: Dictionary,
	bridges: Dictionary,
	wall_hazards: Dictionary,
	chandeliers: Array,
	obstacles: Array,
	props: Array,
	prop_by_kind: Dictionary,
	oil_sources: Array,
	fire_sources: Array,
	wet_sources: Array,
	shock_sources: Array,
	boulder_pts: Array,
	pillar_pts: Array,
	ramp_list: Array,
	piston_or_sw: Array,
	prism_target_props: Dictionary,
	patrol_pts_all: Array,
	patrol_tile_set_all: Dictionary,
	bypass_path_arr: Array[Vector2i],
	min_resist: int,
	distinct_paths_arr: Array,
	dead_sector_rects: Array[Rect2i]
) -> Dictionary:
	var spawn_vis_tiles: Array[Vector2i] = []
	if spawn_valid:
		for dy_sv in range(-10, 11):
			for dx_sv in range(-10, 11):
				if dx_sv * dx_sv + dy_sv * dy_sv > 100:
					continue
				var tv_sv := pp + Vector2i(dx_sv, dy_sv)
				if tv_sv.x <= 0 or tv_sv.y <= 0 or tv_sv.x >= mw - 1 or tv_sv.y >= mh - 1 or walls.has(tv_sv):
					continue
				if _has_tile_los(walls, doors, pp, tv_sv):
					spawn_vis_tiles.append(tv_sv)

	var syn_edges: Array[Dictionary] = []
	var seen_edges: Dictionary = {}
	# Oil + Fire (anchor on casks/pipes first, then nearest oil tile per fire source to avoid pool clutter)
	var oil_anchors: Array = (prop_by_kind.get("OIL_CASK", []) as Array).duplicate()
	for whp_s in wall_hazards.keys():
		if str(wall_hazards[whp_s].get("kind", "")) == "OIL_PIPE":
			oil_anchors.append((whp_s as Vector2i) + (wall_hazards[whp_s].get("flow_dir", Vector2i(0, 1)) as Vector2i))
	for oa in oil_anchors:
		var oap: Vector2i = oa as Vector2i
		var fp_hit: Vector2i = _nearest_with_los_pt(walls, oap, fire_sources, 6.0)
		_add_synergy_edge(syn_edges, seen_edges, oap, fp_hit, "OIL_FIRE")
	for fs in fire_sources:
		var fsp: Vector2i = fs as Vector2i
		var op_hit: Vector2i = _nearest_with_los_pt(walls, fsp, oil_sources, 6.0)
		_add_synergy_edge(syn_edges, seen_edges, op_hit, fsp, "OIL_FIRE")

	# Water + Shock/Anvil (nearest wet per shock source, plus water grates -> shock)
	for ss in shock_sources:
		var ssp: Vector2i = ss as Vector2i
		var wp_hit: Vector2i = _nearest_with_los_pt(walls, ssp, wet_sources, 5.5)
		_add_synergy_edge(syn_edges, seen_edges, wp_hit, ssp, "WATER_SHOCK")
	for whp_w in wall_hazards.keys():
		if str(wall_hazards[whp_w].get("kind", "")) == "WATER_GRATE":
			var wgp: Vector2i = (whp_w as Vector2i) + (wall_hazards[whp_w].get("flow_dir", Vector2i(0, 1)) as Vector2i)
			var sh_hit: Vector2i = _nearest_with_los_pt(walls, wgp, shock_sources, 5.5)
			_add_synergy_edge(syn_edges, seen_edges, wgp, sh_hit, "WATER_SHOCK")

	# Optical Prism cardinal targets
	for pr_i in props:
		if str(pr_i.get("prop_kind", "")) != "PRISM":
			continue
		var prp: Vector2i = pr_i["pos"]
		for d_pr in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			for step_pr in range(1, 15):
				var tp_pr: Vector2i = prp + d_pr * step_pr
				if tp_pr.x <= 0 or tp_pr.y <= 0 or tp_pr.x >= mw - 1 or tp_pr.y >= mh - 1 or walls.has(tp_pr):
					break
				if patrol_tile_set_all.has(tp_pr) or prism_target_props.has(tp_pr) or str(surfaces.get(tp_pr, "")) in ["WET", "OIL"]:
					_add_synergy_edge(syn_edges, seen_edges, prp, tp_pr, "PRISM")
					break

	# Boulder -> Ramp / Piston / Switch
	for bp_i in boulder_pts:
		var bpv: Vector2i = bp_i as Vector2i
		var r_hit: Vector2i = _nearest_with_los_pt(walls, bpv, ramp_list, 3.5)
		_add_synergy_edge(syn_edges, seen_edges, bpv, r_hit, "BOULDER_JAM")
		var p_hit: Vector2i = _nearest_with_los_pt(walls, bpv, piston_or_sw, 6.0)
		_add_synergy_edge(syn_edges, seen_edges, bpv, p_hit, "BOULDER_JAM")

	# Chandelier drop -> patrol / fire
	for ch0 in chandeliers:
		var chp: Vector2i = ch0["pos"]
		var pat_hit: Vector2i = _nearest_with_los_pt(walls, chp, patrol_pts_all, 3.5)
		_add_synergy_edge(syn_edges, seen_edges, chp, pat_hit, "CHANDELIER")
		var cf_hit: Vector2i = _nearest_with_los_pt(walls, chp, fire_sources, 3.0)
		_add_synergy_edge(syn_edges, seen_edges, chp, cf_hit, "CHANDELIER")

	# Crumbling Pillar domino pairs
	for pi_a in range(pillar_pts.size()):
		for pi_b in range(pi_a + 1, pillar_pts.size()):
			var pa: Vector2i = pillar_pts[pi_a] as Vector2i
			var pb: Vector2i = pillar_pts[pi_b] as Vector2i
			if (pa - pb).length() <= 4.2 and _has_wall_only_los(walls, pa, pb):
				_add_synergy_edge(syn_edges, seen_edges, pa, pb, "DOMINO")

	# Bridge drop -> nearest patrol per bridge tile (deduped)
	var br_list: Array = bridges.keys()
	for pp_m in patrol_pts_all:
		var pmv: Vector2i = pp_m as Vector2i
		var br_hit: Vector2i = _nearest_with_los_pt(walls, pmv, br_list, 4.0)
		_add_synergy_edge(syn_edges, seen_edges, br_hit, pmv, "BRIDGE_DROP")

	# Over-stoke Bellows -> Slag-Sealed Gate / Slag Sluice
	var slag_targets: Array[Vector2i] = []
	for ob_st in obstacles:
		if str(ob_st.get("kind", "")) in ["SLAG_SEALED_GATE", "SLAG_SLUICE"]:
			slag_targets.append(ob_st["pos"] as Vector2i)
	if not slag_targets.is_empty():
		for ob_bd in obstacles:
			if str(ob_bd.get("kind", "")) == "BELLOWS_DAMPER":
				var bdp: Vector2i = ob_bd["pos"] as Vector2i
				for stp in slag_targets:
					if (stp - bdp).length() <= 16.0:
						_add_synergy_edge(syn_edges, seen_edges, bdp, stp, "OVERSTOKE")

	# Chasm gap spans (min horizontal/vertical contiguous chasm width between open rims, 1..6)
	var chasm_gaps: Dictionary = {}
	for ch_k in chasms.keys():
		var cp: Vector2i = ch_k as Vector2i
		var lx: int = cp.x
		while chasms.has(Vector2i(lx - 1, cp.y)):
			lx -= 1
		var rx: int = cp.x
		while chasms.has(Vector2i(rx + 1, cp.y)):
			rx += 1
		var span_h: int = 99
		if lx - 1 > 0 and rx + 1 < mw - 1 and not walls.has(Vector2i(lx - 1, cp.y)) and not walls.has(Vector2i(rx + 1, cp.y)):
			span_h = rx - lx + 1
		var ty: int = cp.y
		while chasms.has(Vector2i(cp.x, ty - 1)):
			ty -= 1
		var by: int = cp.y
		while chasms.has(Vector2i(cp.x, by + 1)):
			by += 1
		var span_v: int = 99
		if ty - 1 > 0 and by + 1 < mh - 1 and not walls.has(Vector2i(cp.x, ty - 1)) and not walls.has(Vector2i(cp.x, by + 1)):
			span_v = by - ty + 1
		var min_span: int = mini(span_h, span_v)
		if min_span >= 1 and min_span <= 6:
			chasm_gaps[cp] = min_span

	return {
		"bypass_path": bypass_path_arr,
		"bypass_cost": min_resist,
		"distinct_paths": distinct_paths_arr,
		"dead_sectors": dead_sector_rects,
		"spawn_visible": spawn_vis_tiles,
		"synergy_edges": syn_edges,
		"chasm_gaps": chasm_gaps,
	}

static func score_map(doc: Dictionary, include_spatial: bool = false) -> Dictionary:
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
	var challenges: Array = doc.get("accident_challenges", [])
	var biome_depth: int = clampi(int(doc.get("biome_depth", 1)), 1, 18)
	var pp: Vector2i = doc.get("player_pos", Vector2i(4, 4))
	var sp: Vector2i = doc.get("stairs_pos", Vector2i(mw - 4, 4))

	var val_d1: Array[Dictionary] = validate_map(doc, 1)
	var val_d2: Array[Dictionary] = validate_map(doc, 2)
	var val_d3: Array[Dictionary] = validate_map(doc, 3)
	var err_d1: int = 0
	var warn_d1: int = 0
	var err_all: int = 0
	var spawn_aggro_warn: bool = false
	for i1 in val_d1:
		var sv: String = str(i1.get("sev", ""))
		if sv == "ERROR": err_d1 += 1; err_all += 1
		elif sv == "WARN":
			warn_d1 += 1
			if str(i1.get("msg", "")).contains("Safe Vantage"):
				spawn_aggro_warn = true
	for i2 in val_d2:
		if str(i2.get("sev", "")) == "ERROR": err_all += 1
	for i3 in val_d3:
		if str(i3.get("sev", "")) == "ERROR": err_all += 1

	# Collect entity point registries (plus expanded patrol corridor segments for Rubric v3.0 ray/trap/winch checks!)
	var patrol_pts_all: Array = []
	var patrol_tile_set_d1: Dictionary = {}
	var patrol_tile_set_all: Dictionary = {}
	var overseer_pts: Array = []
	var ranged_pts: Array = []
	var mon_archs: Dictionary = {}
	var patrolling_mons: int = 0
	var overseer_count: int = 0
	var armored_mons: int = 0
	for mon0 in monsters:
		var mp: Vector2i = mon0.get("pos", Vector2i(-1, -1))
		patrol_pts_all.append(mp)
		var seg_tiles: Array[Vector2i] = _expand_patrol_segment_tiles(mon0)
		var is_d1_m: bool = _passes_diff(mon0, 1)
		for st_p in seg_tiles:
			patrol_tile_set_all[st_p] = true
			if is_d1_m:
				patrol_tile_set_d1[st_p] = true
		var arch: String = str(mon0.get("archetype", "GOBLIN"))
		mon_archs[arch] = true
		if arch in ["MARKSMAN", "ARC_ZEALOT"]:
			ranged_pts.append(mp)
		if int(mon0.get("armor", 0)) >= 2 or arch in ["SHIELD_WARDEN", "FOUNDRY_BRUTE", "BOSS"]:
			armored_mons += 1
		var ppts: Array = mon0.get("patrol_pts", [])
		if ppts.size() >= 2:
			patrolling_mons += 1
		for wp in ppts:
			patrol_pts_all.append(wp as Vector2i)
		if bool(mon0.get("is_overseer", false)):
			overseer_count += 1
			overseer_pts.append(mp)
			for wp2 in ppts:
				overseer_pts.append(wp2 as Vector2i)

	var prop_by_kind: Dictionary = {}
	for pr0 in props:
		var pk: String = str(pr0.get("prop_kind", "OIL_CASK"))
		if not prop_by_kind.has(pk):
			prop_by_kind[pk] = []
		(prop_by_kind[pk] as Array).append(pr0.get("pos", Vector2i(-1, -1)))

	var cracked_walls: Array = []
	var interior_walls: int = 0
	var playable_tiles: int = 0
	var sunken_tiles: int = 0
	var tight_choke_tiles: int = 0
	var open_arena_tiles: int = 0
	for y in range(2, mh - 2):
		for x in range(2, mw - 2):
			var tp := Vector2i(x, y)
			if walls.has(tp):
				interior_walls += 1
				if str(walls[tp]) == "CRACKED_WALL":
					cracked_walls.append(tp)
			elif not chasms.has(tp):
				playable_tiles += 1
				if int(elev.get(tp, 1)) <= 0:
					sunken_tiles += 1
				var w_nb: int = 0
				for dy_n in range(-1, 2):
					for dx_n in range(-1, 2):
						if dx_n == 0 and dy_n == 0: continue
						if not walls.has(Vector2i(x + dx_n, y + dy_n)) and not chasms.has(Vector2i(x + dx_n, y + dy_n)):
							w_nb += 1
				if w_nb <= 4:
					tight_choke_tiles += 1
				elif w_nb >= 8:
					open_arena_tiles += 1

	var pillars: Array[Dictionary] = []
	var strengths: Array[String] = []
	var improvements: Array[String] = []
	var penalties: Array[Dictionary] = [] # {id, pts, pos, msg}

	# ------------------------------------------------------------------
	# PILLAR 1: Opening Beat, Sightlines & Spatial Readability (10 pts)
	# ------------------------------------------------------------------
	var p1: int = 0
	var p1_notes: Array[String] = []
	var spawn_valid: bool = (pp.x >= 1 and pp.y >= 1 and pp.x < mw - 1 and pp.y < mh - 1 and not walls.has(pp) and not chasms.has(pp))
	if spawn_valid and not spawn_aggro_warn:
		p1 += 3
		p1_notes.append("safe spawn")
	elif spawn_aggro_warn:
		improvements.append("Opening Vantage: move guards out of direct close LOS of Player Spawn so players get 3-8s to scout.")
	var spawn_elev: int = int(elev.get(pp, 1))
	var spawn_has_entry: bool = (doc.get("entry_pos", Vector2i(-1, -1)) != Vector2i(-1, -1))
	if spawn_elev >= 2 and interior_walls >= 8:
		p1 += 2
		p1_notes.append("z=%d overlook" % spawn_elev)
	elif spawn_elev >= 2 or spawn_has_entry:
		p1 += 1
		p1_notes.append("alcove start")
	else:
		improvements.append("Elevate arrival (z=2 dais) or frame it behind a gatehouse door for a stronger opening vantage.")
	var sight_preview: bool = false
	for ob0 in obstacles:
		if _has_tile_los(walls, doors, pp, ob0["pos"]) and ((ob0["pos"] as Vector2i) - pp).length() <= 14.0:
			sight_preview = true; break
	if not sight_preview:
		for chp_s in chasms.keys():
			if _has_tile_los(walls, doors, pp, chp_s as Vector2i) and ((chp_s as Vector2i) - pp).length() <= 12.0:
				sight_preview = true; break
	if sight_preview:
		p1 += 2
		p1_notes.append("live preview")
	else:
		improvements.append("Sightline Hook: open a balcony/archway sightline from Spawn so players immediately see a moving obstacle, chasm, or patrol loop.")
	var braz_cnt: int = (prop_by_kind.get("BRAZIER", []) as Array).size()
	var visual_marks: int = (1 if clere.size() >= 3 else 0) + (1 if braz_cnt >= 3 else 0) + (1 if (scars.size() >= 3 and carpets.size() >= 4) else 0)
	p1 += visual_marks
	if visual_marks < 3:
		improvements.append("Visual Signposting: pair 3+ clerestory light shafts, 3+ braziers, and battle scars/carpets to guide the player's eye.")
	p1 = clampi(p1, 0, 10)
	pillars.append({"id": "opening", "name": "Opening Vantage & Readability", "score": p1, "max": 10, "detail": ", ".join(PackedStringArray(p1_notes)) if not p1_notes.is_empty() else "needs framing"})

	# ------------------------------------------------------------------
	# PILLAR 2: Routing Topology & Anti-Bypass Resistance (14 pts)
	# ------------------------------------------------------------------
	var p2: int = 0
	var can_reach: bool = _can_reach_exit(doc, 1, true, true)
	var no_softlock: bool = _can_reach_exit(doc, 1, false, true)
	var distinct_paths_arr: Array = []
	var bypass_path_arr: Array[Vector2i] = []
	var distinct_routes: int = _count_distinct_routes(doc, 1, distinct_paths_arr, true) if can_reach else 0
	var min_resist: int = _compute_min_route_resistance(doc, 1, bypass_path_arr, true) if can_reach else -1
	if can_reach:
		p2 += 3
	else:
		improvements.append("CRITICAL: Exit Stairs is unreachable from Spawn!")
	if no_softlock and can_reach:
		p2 += 2
	elif can_reach:
		improvements.append("Soft-Lock Risk: add a solid bypass or 1-tile jump gap so burning all Wooden Bridges never traps the player.")
	if distinct_routes >= 3:
		p2 += 4
		strengths.append("%d structurally divided wings/routes from Spawn to Exit with zero bridge soft-locks." % distinct_routes)
	elif distinct_routes == 2:
		p2 += 2
		improvements.append("Routing: %d structurally divided routes; walling off a 3rd independent flanking wing deepens stealth & replayability." % distinct_routes)
	elif distinct_routes == 1:
		p2 += 1
		improvements.append("Linear Topology: only 1 structurally separated corridor reaches the Exit — carve parallel stealth/obstacle wings divided by walls or chasms.")

	if min_resist >= 4:
		p2 += 2
	elif min_resist >= 2:
		p2 += 1
	elif can_reach and min_resist == 0:
		penalties.append({"id": "free_walk_bypass", "pts": 8, "pos": sp, "msg": "Free-Walk Bypass (-8): an unguarded path reaches Exit encountering 0 guards, 0 obstacles, 0 chasms & 0 iron chokes!"})

	# Anti-Rush Audit: Prevent "Kill Overseer -> Sprint Past Everything -> Win" cheese!
	var total_seal_locks: int = 0
	var distributed_seal_locks: int = 0
	for ob_sl_sc in obstacles:
		if _passes_diff(ob_sl_sc, 1) and str(ob_sl_sc.get("kind", "")) == "SEAL_LOCK":
			total_seal_locks += 1
			var slp_s: Vector2i = ob_sl_sc.get("pos", pp)
			if Vector2(slp_s - sp).length() >= 7.0 and Vector2(slp_s - pp).length() >= 5.5:
				distributed_seal_locks += 1
	var post_ov_mech_resist: int = _compute_post_overseer_mech_resistance(doc, 1) if (can_reach and overseer_count >= 1) else -1
	if overseer_count >= 1 and can_reach and distributed_seal_locks == 0 and post_ov_mech_resist >= 0 and post_ov_mech_resist < 4:
		var lock_hint: String = " (%d Seal Lock(s) clustered too close to Spawn/Exit!)" % total_seal_locks if total_seal_locks > 0 else ""
		penalties.append({
			"id": "overseer_sprint_cheese",
			"pts": 7,
			"pos": sp,
			"msg": "Overseer-Sprint Cheese (-7): Killing the Overseer leaves an unobstructed dash to Exit (mech resist %d < 4, 0 distributed wing Seal Locks%s) — add 1-2 wing Seal Lock Valves or a framed Switch Portcullis/Drawbridge!" % [post_ov_mech_resist, lock_hint],
		})
	elif distributed_seal_locks >= 2:
		strengths.append("Multi-wing objective pull (%d distributed Seal Lock Valves) forces strategic exploration and eliminates Overseer-snipe & sprint cheese." % distributed_seal_locks)

	var spine_count: int = 0
	if doors.size() >= 2: spine_count += 1
	if not chasms.is_empty() or not obstacles.is_empty(): spine_count += 1
	if not cracked_walls.is_empty() or interior_walls >= 12: spine_count += 1
	if not wall_hazards.is_empty() or not chandeliers.is_empty() or not traps.is_empty(): spine_count += 1
	p2 += mini(3, spine_count)
	p2 = clampi(p2, 0, 14)
	pillars.append({"id": "routing", "name": "Routing & Anti-Bypass Depth", "score": p2, "max": 14, "detail": "%d routes · resist %d · %d/4 spines" % [distinct_routes, maxi(0, min_resist), spine_count]})

	# ------------------------------------------------------------------
	# PILLAR 3: Mechanical Mastery & Focused Obstacles (12 pts)
	# ------------------------------------------------------------------
	var p3: int = 0
	var obs_kinds: Dictionary = {}
	var double_duty_obs: int = 0
	var has_jump_hazard: bool = false
	var has_jumpable_chasm: bool = false
	var has_momentum_gap: bool = false
	var has_sabotage_mech: bool = false
	var distinct_phases: Dictionary = {}
	var has_linked_sw: bool = false

	# Build gate+door lookup for choke-framing adversarial checks
	var gate_door_set: Dictionary = {}
	for dp_f in doors.keys():
		gate_door_set[dp_f] = true
	for ob_f in obstacles:
		if str(ob_f.get("kind", "")) in ["WINCH_GATE", "SLAG_SEALED_GATE"]:
			gate_door_set[ob_f["pos"]] = true

	var floating_gate_flagged: bool = false
	var floating_door_flagged: bool = false
	var unfair_crumble_flagged: bool = false
	var stub_obs_flagged: bool = false

	for dp_c in doors.keys():
		if not floating_door_flagged and not _is_choke_framed(walls, chasms, gate_door_set, dp_c as Vector2i):
			floating_door_flagged = true
			penalties.append({"id": "floating_door", "pts": 5, "pos": dp_c, "msg": "Floating Door (-5): Door at %s is not framed by walls/chasms on opposite sides (walkable around!)." % str(dp_c)})

	for tr_j in traps:
		if str(tr_j.get("jet_kind", "")) in ["WALL_FLAME_JET", "WALL_GALE_VENT"]:
			has_jump_hazard = true
	for ch_j in chasms.keys():
		var cp_j: Vector2i = ch_j as Vector2i
		var ew_j: bool = (not walls.has(cp_j + Vector2i(-1, 0)) and not chasms.has(cp_j + Vector2i(-1, 0)) and not walls.has(cp_j + Vector2i(1, 0)) and not chasms.has(cp_j + Vector2i(1, 0)))
		var ns_j: bool = (not walls.has(cp_j + Vector2i(0, -1)) and not chasms.has(cp_j + Vector2i(0, -1)) and not walls.has(cp_j + Vector2i(0, 1)) and not chasms.has(cp_j + Vector2i(0, 1)))
		if ew_j or ns_j:
			has_jumpable_chasm = true
			break

	for ob0 in obstacles:
		var ok: String = str(ob0.get("kind", ""))
		var op: Vector2i = ob0.get("pos", Vector2i(-1, -1))
		obs_kinds[ok] = true
		distinct_phases[int(round(float(ob0.get("phase", 0.0)) * 10.0))] = true
		if (ob0.get("linked_switch_pos", Vector2i(-1, -1)) as Vector2i) != Vector2i(-1, -1):
			has_linked_sw = true
		if ok in ["FLAME_VENT", "SHOCK_COIL", "SAW_TRACK", "RAIL_SHUTTLE", "BELLOWS_DAMPER", "SLAG_SLUICE"]:
			if ok in ["FLAME_VENT", "SHOCK_COIL", "SAW_TRACK"]:
				has_jump_hazard = true
			var lane_t: Array[Vector2i] = _trace_obs_lane_static(doc, ob0)
			if lane_t.size() < 2 and not stub_obs_flagged:
				stub_obs_flagged = true
				penalties.append({"id": "dead_wall_stub", "pts": 6, "pos": op, "msg": "Dead-Wall Obstacle Stub (-6): %s at %s hits a wall immediately (lane < 2 tiles)!" % [ok, str(op)]})
		if ok in ["CRUMBLING_SLAB", "DRAWBRIDGE", "RAIL_SHUTTLE", "FORGE_HOIST"]:
			has_momentum_gap = true
		if ok in ["FORGE_PISTON", "SHOCK_COIL", "RAIL_SHUTTLE", "FORGE_HOIST", "BELLOWS_DAMPER", "SLAG_SLUICE", "SLAG_SEALED_GATE", "SABOTEUR_PULLEY"] or (ob0.get("linked_switch_pos", Vector2i(-1, -1)) != Vector2i(-1, -1)):
			has_sabotage_mech = true

		# Adversarial Check A: Floating Winch Portcullis in open space!
		if ok == "WINCH_GATE" and not floating_gate_flagged:
			if not _is_choke_framed(walls, chasms, gate_door_set, op):
				floating_gate_flagged = true
				penalties.append({"id": "floating_gate", "pts": 10, "pos": op, "msg": "Floating Winch Portcullis (-10): Gate at %s has open floor on both flanks — players can literally walk around it!" % str(op)})

		# Adversarial Check B: Chasm-isolated Crumbling Slab vs grounded jump_cd (0.35s + 0.10s settle = 0.50s floor!)
		if ok == "CRUMBLING_SLAB" and not unfair_crumble_flagged:
			var adj_ch: int = 0
			for d_c in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if chasms.has(op + d_c):
					adj_ch += 1
			if adj_ch >= 2:
				var max_d_ob: int = clampi(int(ob0.get("max_diff", 3)), 1, 3)
				var crm_mult_max: float = float(get_difficulty_cfg(max_d_ob).get("crumble_time_mult", 1.0))
				var min_eff_t: float = float(ob0.get("active_dur", 0.62)) * crm_mult_max
				if min_eff_t < 0.50:
					unfair_crumble_flagged = true
					penalties.append({"id": "unfair_crumble", "pts": 8, "pos": op, "msg": "Unfair Crumble Timer (-8): Chasm slab at %s collapses in %.2fs on Diff %d (< 0.50s vs 0.35s jump_cd + settle; raise active_dur >= 0.82s!)." % [str(op), min_eff_t, max_d_ob]})

		# LOS-Verified Double-Duty Check (never counts through solid stone walls!)
		var obs_lane_pts: Array[Vector2i] = _trace_obs_lane_static(doc, ob0)
		var linked_combat: bool = false
		for lpt in obs_lane_pts:
			if _min_dist_with_los(walls, lpt, patrol_pts_all, 3.8) <= 3.8:
				linked_combat = true; break
		if linked_combat:
			double_duty_obs += 1

	if not chasms.is_empty():
		has_momentum_gap = true

	# Focused Motif Mastery: 3-5 intentional obstacle kinds ALREADY earns full 3/3 variety (anti-kitchen-sink!)
	var ok_cnt: int = obs_kinds.size()
	if ok_cnt >= 6 and playable_tiles < 360:
		penalties.append({"id": "kitchen_sink", "pts": 4, "pos": pp, "msg": "Kitchen-Sink Overcrowding (-4): %d obstacle types crammed into %d playable tiles — focus on 2-4 signature motifs!" % [ok_cnt, playable_tiles]})
	p3 += mini(3, ok_cnt)
	if ok_cnt == 0:
		improvements.append("Stratum Machinery: no working machinery obstacles placed — add 2-4 chapter-native machines (e.g., Drawbridge+Portcullis+Crumble in Ch.I/III, or Pistons+Saws+Vents in Ch.V).")
	elif ok_cnt < 2:
		improvements.append("Obstacle Motif Depth: pair a 2nd chapter-native machine so traversal & combat interact.")
	else:
		strengths.append("Focused %d-type working machinery suite (%d LOS-verified combat-linked)." % [ok_cnt, double_duty_obs])

	p3 += mini(3, double_duty_obs)
	if ok_cnt > 0 and double_duty_obs < 3:
		improvements.append("Double-Duty Rule: align more machinery lanes with clear LOS to guard patrols (not separated by solid walls).")
	if has_jump_hazard: p3 += 2
	elif has_jumpable_chasm: p3 += 1
	if has_momentum_gap: p3 += 1
	if has_sabotage_mech: p3 += 1
	if has_linked_sw: p3 += 1
	if distinct_phases.size() >= 3:
		p3 += 1
	elif obstacles.size() >= 2:
		improvements.append("Rhythm Choreography: stagger machinery phase offsets (3+ distinct phases) so cycles create readable waves.")
	p3 = clampi(p3, 0, 12)
	pillars.append({"id": "obstacles", "name": "Mechanical Mastery & Obstacles", "score": p3, "max": 12, "detail": "%d kinds · %d LOS-linked · %d phases" % [ok_cnt, double_duty_obs, distinct_phases.size()]})

	# ------------------------------------------------------------------
	# PILLAR 4: Physics & Elemental Synergy Quality (12 pts, LOS-Verified!)
	# ------------------------------------------------------------------
	var p4: int = 0
	var syn_tags: Array[String] = []
	var fire_sources: Array = (prop_by_kind.get("BRAZIER", []) as Array).duplicate()
	var oil_sources: Array = (prop_by_kind.get("OIL_CASK", []) as Array).duplicate()
	var wet_sources: Array = []
	var shock_sources: Array = (prop_by_kind.get("FORGE_ANVIL", []) as Array).duplicate()
	var prism_pts: Array = (prop_by_kind.get("PRISM", []) as Array).duplicate()
	var boulder_pts: Array = (prop_by_kind.get("BOULDER", []) as Array).duplicate()
	var pillar_pts: Array = (prop_by_kind.get("CRUMBLING_PILLAR", []) as Array).duplicate()
	var has_acid: bool = false

	for whp in wall_hazards.keys():
		var wk: String = str(wall_hazards[whp].get("kind", ""))
		var fdir: Vector2i = wall_hazards[whp].get("flow_dir", Vector2i(0, 1))
		var spout_p: Vector2i = (whp as Vector2i) + fdir
		if wk == "OIL_PIPE": oil_sources.append(spout_p)
		elif wk == "WATER_GRATE": wet_sources.append(spout_p)
	for sp_k in surfaces.keys():
		var sk: String = str(surfaces[sp_k])
		if sk == "OIL": oil_sources.append(sp_k as Vector2i)
		elif sk == "WET": wet_sources.append(sp_k as Vector2i)
		elif sk == "ACID": has_acid = true
	for tr0 in traps:
		if str(tr0.get("jet_kind", "")) == "WALL_FLAME_JET":
			fire_sources.append(tr0.get("pos", Vector2i(-1, -1)))
	for ob0 in obstacles:
		var ok2: String = str(ob0.get("kind", ""))
		if ok2 == "FLAME_VENT": fire_sources.append(ob0["pos"])
		elif ok2 == "SHOCK_COIL": shock_sources.append(ob0["pos"])

	# LOS-verified synergy clusters (never counting props separated by a solid stone wall!)
	var has_pyro_chain: bool = false
	for op_i in oil_sources:
		if _min_dist_with_los(walls, op_i as Vector2i, fire_sources, 6.0) <= 6.0:
			has_pyro_chain = true; break
	if has_pyro_chain: syn_tags.append("Oil+Fire")

	var has_hydro_shock: bool = false
	for wp_i in wet_sources:
		if _min_dist_with_los(walls, wp_i as Vector2i, shock_sources, 5.5) <= 5.5:
			has_hydro_shock = true; break
	if has_hydro_shock: syn_tags.append("Water+Shock/Anvil")

	var has_prism_line: bool = false
	var prism_target_props: Dictionary = {}
	for pr_pt in props:
		var pk_pt: String = str(pr_pt.get("prop_kind", ""))
		if pk_pt in ["FORGE_ANVIL", "OIL_CASK", "BRAZIER", "CRUMBLING_PILLAR"]:
			prism_target_props[pr_pt["pos"]] = true
	for ob_pt in obstacles:
		if str(ob_pt.get("kind", "")) in ["SHOCK_COIL", "FORGE_PISTON", "FLAME_VENT"]:
			prism_target_props[ob_pt["pos"]] = true
	var dead_prism_flagged: bool = false
	for pr_i in props:
		if str(pr_i.get("prop_kind", "")) != "PRISM":
			continue
		var pp_i: Vector2i = pr_i["pos"]
		var hit_ok: bool = _prism_has_cardinal_target(doc, pp_i, patrol_tile_set_all, prism_target_props)
		if hit_ok:
			has_prism_line = true
		elif _passes_diff(pr_i, 1) and not dead_prism_flagged:
			dead_prism_flagged = true
			penalties.append({"id": "dead_prism_alignment", "pts": 4, "pos": pp_i, "msg": "Dead Prism Alignment (-4): Optical Prism at %s hits 0 guards, anvils, casks, or conductive pools on any cardinal ray!" % str(pp_i)})
	if has_prism_line: syn_tags.append("Prism Optical")

	var has_boulder_ramp_or_jam: bool = false
	var ramp_list: Array = ramps.keys()
	var piston_or_sw: Array = []
	for ob0 in obstacles:
		if str(ob0.get("kind", "")) == "FORGE_PISTON": piston_or_sw.append(ob0["pos"])
		if ob0.get("linked_switch_pos", Vector2i(-1, -1)) != Vector2i(-1, -1): piston_or_sw.append(ob0["linked_switch_pos"])
	for bp_i in boulder_pts:
		if _min_dist_with_los(walls, bp_i as Vector2i, ramp_list, 3.5) <= 3.5 or _min_dist_with_los(walls, bp_i as Vector2i, piston_or_sw, 6.0) <= 6.0:
			has_boulder_ramp_or_jam = true; break
	if has_boulder_ramp_or_jam: syn_tags.append("Boulder Ramp/Jam")

	var has_chan_drop: bool = false
	for ch0 in chandeliers:
		if _min_dist_with_los(walls, ch0["pos"], patrol_pts_all, 3.5) <= 3.5 or _min_dist_with_los(walls, ch0["pos"], fire_sources, 3.0) <= 3.0:
			has_chan_drop = true; break
	if has_chan_drop: syn_tags.append("Chandelier Drop")

	var has_domino_chain: bool = false
	if pillar_pts.size() >= 2:
		for pi_a in range(pillar_pts.size()):
			for pi_b in range(pi_a + 1, pillar_pts.size()):
				var pa: Vector2i = pillar_pts[pi_a]
				var pb: Vector2i = pillar_pts[pi_b]
				if (pa - pb).length() <= 4.2 and _has_wall_only_los(walls, pa, pb):
					has_domino_chain = true; break
	if has_domino_chain:
		syn_tags.append("Domino Chain")
	elif not pillar_pts.is_empty():
		improvements.append("Domino Chain: pair a 2nd Crumbling Pillar within 3-4 tiles with clear LOS to unlock a multi-pillar domino collapse!")

	var has_bridge_drop: bool = false
	for bp_b in bridges.keys():
		if _min_dist_with_los(walls, bp_b as Vector2i, patrol_pts_all, 4.0) <= 4.0:
			has_bridge_drop = true; break
	if has_bridge_drop:
		syn_tags.append("Bridge Collapse")

	# Adversarial Check C: Anti-Freebie Economy Discipline
	var std_mons_cnt: int = 0
	var std_archs: Dictionary = {}
	for mon_s in monsters:
		if _passes_diff(mon_s, 1):
			std_mons_cnt += 1
			std_archs[str(mon_s.get("archetype", "GOBLIN"))] = true
	var shrine_cnt: int = (prop_by_kind.get("SHRINE", []) as Array).size()
	var cask_cnt: int = (prop_by_kind.get("OIL_CASK", []) as Array).size()
	if shrine_cnt > 2 or (cask_cnt > maxi(4, std_mons_cnt + 2)):
		penalties.append({"id": "freebie_spam", "pts": 6, "pos": pp, "msg": "Freebie Spam (-6): %d Shrines / %d Oil Casks vs %d Standard guards trivializes resource discipline!" % [shrine_cnt, cask_cnt, std_mons_cnt]})

	p4 += mini(8, int(round(float(syn_tags.size()) * 1.45)))
	p4 += mini(4, int(prop_by_kind.size() / 2) + (1 if prop_by_kind.size() >= 5 else 0))
	p4 = clampi(p4, 0, 12)
	if syn_tags.size() >= 5:
		strengths.append("Dense LOS-verified physics & elemental chain-reaction web (%s)." % ", ".join(PackedStringArray(syn_tags)))
	else:
		improvements.append("Synergy Density: pair interactive machines within 4-5 tiles with clear LOS (Oil+Fire, Water+Shock/Anvil, Boulder+Ramp/Piston, 2+ Domino Pillars).")
	pillars.append({"id": "synergy", "name": "Physics & Elemental Synergies", "score": p4, "max": 12, "detail": "%d LOS clusters (%s)" % [syn_tags.size(), ", ".join(PackedStringArray(syn_tags.slice(0, 3)))]})

	# ------------------------------------------------------------------
	# PILLAR 5: Enemy Choreography, Cover & Living Roles (11 pts)
	# ------------------------------------------------------------------
	var p5: int = 0
	var role_pts: int = mini(3, std_archs.size()) + (1 if (mon_archs.size() >= 5 and std_mons_cnt >= 5) else 0)
	p5 += role_pts
	if std_mons_cnt > 0 and std_mons_cnt < 5 and playable_tiles >= 380:
		improvements.append("Standard Encounter Density: only %d Standard guards across %d playable tiles — add a Foundry Brute or patrol guard to an under-defended wing." % [std_mons_cnt, playable_tiles])
	if not mon_archs.has("FOUNDRY_BRUTE") and monsters.size() >= 3:
		improvements.append("Archetype Variety: adding a Foundry Brute (bull-charge smashing pillars/bridges) deepens puzzle combat.")

	var pat_ratio: float = float(patrolling_mons) / float(maxi(1, monsters.size()))
	if monsters.size() >= 4 and pat_ratio >= 0.80:
		p5 += 2
	elif monsters.size() >= 2 and pat_ratio >= 0.50:
		p5 += 1
	elif monsters.size() > 0:
		improvements.append("Enemy Choreography: give guards multi-waypoint patrol loops intersecting traps, chandeliers, or obstacle lanes.")
	else:
		improvements.append("No Enemies placed — add complementary guard roles (Shield Warden, Marksman, Powder-Bearer, Brute/Zealot).")

	# Ranged Cover Check: Marksmen/Zealots should have nearby cover (pillar/boulder/wall corner within 2-5t)
	var cover_pts: Array = boulder_pts.duplicate()
	for pp_c in pillar_pts: cover_pts.append(pp_c)
	var ranged_has_cover: bool = ranged_pts.is_empty()
	if not ranged_pts.is_empty():
		var covered_r: int = 0
		for rp_m in ranged_pts:
			var has_c: bool = (_min_dist_with_los(walls, rp_m as Vector2i, cover_pts, 5.5) <= 5.5)
			if not has_c:
				# Wall corner/doorway flanking within 4 tiles also provides honest LOS cover!
				for dp_cv in doors.keys():
					if ((dp_cv as Vector2i) - (rp_m as Vector2i)).length() <= 5.0:
						has_c = true; break
			if has_c:
				covered_r += 1
		ranged_has_cover = (covered_r == ranged_pts.size())
	if ranged_has_cover and not monsters.is_empty():
		p5 += 1
	elif not ranged_pts.is_empty():
		improvements.append("Ranged Cover: add a Pillar, Boulder, or corner doorway within 5 tiles of Marksman/Zealot lanes for COVERED! play.")

	# Overseer VIP LOS-verified hazard exposure count
	var ov_hazards: int = 0
	if overseer_count >= 1:
		p5 += 2
		var haz_pts: Array = []
		for ch0 in chandeliers: haz_pts.append({"tag": "chan", "pos": ch0["pos"]})
		for bp_k in bridges.keys(): haz_pts.append({"tag": "bridge", "pos": bp_k})
		for ob0 in obstacles: haz_pts.append({"tag": "obs_" + str(ob0["kind"]), "pos": ob0["pos"]})
		for fi_p in fire_sources: haz_pts.append({"tag": "fire", "pos": fi_p})
		var hit_tags: Dictionary = {}
		for hp_d in haz_pts:
			if _min_dist_with_los(walls, hp_d["pos"], overseer_pts, 3.2) <= 3.2:
				hit_tags[str(hp_d["tag"])] = true
		ov_hazards = hit_tags.size()
		p5 += 2 if ov_hazards >= 3 else (1 if ov_hazards >= 1 else 0)
		if ov_hazards >= 3:
			strengths.append("Anchored Overseer VIP patrol threads through %d LOS-verified environmental accident setups." % ov_hazards)
		else:
			improvements.append("Overseer Route: route the Overseer VIP past at least 3 LOS-accessible accident hooks (Chandelier, Bridge, Piston, Oil/Fire).")
	else:
		improvements.append("VIP Anchor: mark 1-2 key guards as Overseer VIP to create a Hitman assassination anchor sealing the Exit.")
	p5 = clampi(p5, 0, 11)
	pillars.append({"id": "enemies", "name": "Enemy Choreography & Cover", "score": p5, "max": 11, "detail": "%d std/%d roles · %d/%d patrol · %d VIP" % [std_archs.size(), mon_archs.size(), patrolling_mons, monsters.size(), overseer_count]})

	# ------------------------------------------------------------------
	# PILLAR 6: 4-Hero Parity & Counterplay Breadth (9 pts)
	# ------------------------------------------------------------------
	var h_torv: float = (1.0 if not boulder_pts.is_empty() else 0.0) + (0.75 if (has_domino_chain or not cracked_walls.is_empty()) else 0.0) + (0.75 if armored_mons >= 1 else 0.0)
	var h_nyx: float = (1.0 if doors.size() >= 3 else (0.5 if doors.size() >= 1 else 0.0)) + (0.75 if braz_cnt >= 2 else 0.0) + (0.75 if (has_jump_hazard and distinct_routes >= 2) else (0.35 if has_jump_hazard or distinct_routes >= 2 else 0.0))
	var h_vesp: float = (1.0 if not oil_sources.is_empty() else 0.0) + (0.75 if (has_pyro_chain or not air_gases.is_empty()) else 0.0) + (0.75 if armored_mons >= 1 else 0.0)
	var h_sera: float = (1.0 if not wet_sources.is_empty() else 0.0) + (0.75 if (has_hydro_shock or has_prism_line) else 0.0) + (0.75 if (obstacles.size() >= 2 and not chasms.is_empty()) else (0.35 if obstacles.size() >= 1 or not chasms.is_empty() else 0.0))
	var p6: int = clampi(int(round((minf(2.5, h_torv) + minf(2.5, h_nyx) + minf(2.5, h_vesp) + minf(2.5, h_sera)) * 0.9)), 0, 9)
	var weak_heroes: Array[String] = []
	if h_torv < 1.75: weak_heroes.append("Torvald (Boulders/Domino/Cracked Walls)")
	if h_nyx < 1.75: weak_heroes.append("Nyx (3+ Doors/2+ Braziers/Stealth Flanks)")
	if h_vesp < 1.75: weak_heroes.append("Vesper (LOS Oil+Fire/Armored Melt)")
	if h_sera < 1.75: weak_heroes.append("Seraphina (LOS Water+Shock/Prisms/Bullet-Time Obstacles)")
	if not weak_heroes.is_empty():
		improvements.append("Hero Parity: enrich signature loops for %s." % "; ".join(PackedStringArray(weak_heroes)))
	else:
		strengths.append("Balanced 4-Hero roster parity — Torvald, Nyx, Vesper, and Seraphina all have signature counterplay loops.")
	pillars.append({"id": "heroes", "name": "4-Hero Parity & Breadth", "score": p6, "max": 9, "detail": "T:%.1f N:%.1f V:%.1f S:%.1f" % [h_torv, h_nyx, h_vesp, h_sera]})

	# ------------------------------------------------------------------
	# PILLAR 7: Difficulty Escalation Integrity (9 pts)
	# ------------------------------------------------------------------
	var p7: int = 0
	var g1: Dictionary = compile_to_floor_gen(doc, 1)
	var g2: Dictionary = compile_to_floor_gen(doc, 2)
	var g3: Dictionary = compile_to_floor_gen(doc, 3)
	var o1: int = (g1["obstacles"] as Array).size()
	var o2: int = (g2["obstacles"] as Array).size()
	var o3: int = (g3["obstacles"] as Array).size()
	var obs_delta_score: int = (1 if o2 > o1 else 0) + (1 if o3 > o2 else 0)
	if obs_delta_score == 0 and o1 > 0:
		obs_delta_score = 1
	p7 += obs_delta_score

	var sig1: String = _monster_roster_sig(g1["monsters"])
	var sig2: String = _monster_roster_sig(g2["monsters"])
	var sig3: String = _monster_roster_sig(g3["monsters"])
	var guard_delta_score: int = (1 if sig2 != sig1 else 0) + (1 if sig3 != sig2 else 0)
	p7 += guard_delta_score

	# Freebie tightening: removing a free Prism/Cask/Shrine on Hard or Apex earns +2!
	var pr1: int = (g1["props"] as Array).size()
	var pr3: int = (g3["props"] as Array).size()
	var tightened_freebies: bool = (pr3 < pr1)
	if tightened_freebies:
		p7 += 2
	elif pr1 >= 4:
		improvements.append("Apex Resource Tightening: set max_diff=2 on 1-2 freebie Oil Casks or Prisms so Apex rewards real mastery instead of free handouts.")

	var cond_map: Dictionary = doc.get("difficulty_conditions", {})
	var c1: String = str(cond_map.get("1", "CLEAR"))
	var c2: String = str(cond_map.get("2", "CLEAR"))
	var c3: String = str(cond_map.get("3", "CLEAR"))
	var cond_distinct: Dictionary = {c1: true, c2: true, c3: true}
	if cond_distinct.size() >= 3:
		p7 += 2
	elif cond_distinct.size() == 2:
		p7 += 1

	if err_all == 0:
		p7 += 1
	else:
		improvements.append("Difficulty Integrity: %d total validator ERROR(s) detected across Standard/Hard/Apex builds." % err_all)
	if obs_delta_score + guard_delta_score < 4:
		improvements.append("Difficulty Layers: tag extra Hard+ / Apex machinery and tactical guard swaps (e.g. Skirmisher -> Shield Warden or extra Zealot).")
	else:
		strengths.append("True mechanical difficulty escalation across Standard (%d obs) -> Hard (%d obs + swaps) -> Apex (%d obs, %s%s)." % [o1, o2, o3, c3, ", leaner props" if tightened_freebies else ""])
	p7 = clampi(p7, 0, 9)
	pillars.append({"id": "difficulty", "name": "Difficulty Escalation (1->2->3)", "score": p7, "max": 9, "detail": "Obs %d->%d->%d · Props %d->%d · Conds %d/3" % [o1, o2, o3, pr1, pr3, cond_distinct.size()]})

	# ------------------------------------------------------------------
	# PILLAR 8: Pacing, Spatial Contrast & Dead-Zone Discipline (7 pts)
	# ------------------------------------------------------------------
	var p8: int = 0
	# 8x8 True Gameplay Sector Activity Audit (Rubric v4.0: requires a guard/patrol, obstacle lane, wall hazard,
	# chandelier, trap, seal lock, shrine, or spawn/exit — NOT a lone stray door, carpet, or crate!)
	var active_sectors: Dictionary = {}
	var mark_sec := func(pt: Vector2i) -> void:
		active_sectors[Vector2i(int(pt.x / 8), int(pt.y / 8))] = true
	mark_sec.call(pp)
	mark_sec.call(sp)
	var ep_sec: Vector2i = doc.get("entry_pos", Vector2i(-1, -1))
	if ep_sec.x >= 0 and ep_sec.y >= 0:
		mark_sec.call(ep_sec)
	for mon_a in monsters:
		for seg_m in _expand_patrol_segment_tiles(mon_a):
			mark_sec.call(seg_m)
	for ob_a in obstacles:
		for lpt_a in _trace_obs_lane_static(doc, ob_a):
			mark_sec.call(lpt_a)
	for pr_a in props:
		if str(pr_a.get("prop_kind", "")) == "SHRINE":
			mark_sec.call(pr_a["pos"])
	for tr_a in traps:
		mark_sec.call(tr_a["pos"])
	for ch_a in chandeliers:
		mark_sec.call(ch_a["pos"])
		mark_sec.call(ch_a["winch_pos"])
	for wh_a in wall_hazards.keys():
		mark_sec.call(wh_a as Vector2i)

	var sec_walk_counts: Dictionary = {}
	for sy in range(2, mh - 2):
		for sx in range(2, mw - 2):
			var sp_t := Vector2i(sx, sy)
			if not walls.has(sp_t) and not chasms.has(sp_t):
				var sk_v := Vector2i(int(sx / 8), int(sy / 8))
				sec_walk_counts[sk_v] = int(sec_walk_counts.get(sk_v, 0)) + 1
	var total_sec: int = 0
	var dead_sec: int = 0
	var first_dead_pos: Vector2i = pp
	var dead_sector_rects: Array[Rect2i] = []
	for sk_v in sec_walk_counts.keys():
		if int(sec_walk_counts[sk_v]) >= 10:
			total_sec += 1
			if not active_sectors.has(sk_v):
				dead_sec += 1
				var sv2: Vector2i = sk_v as Vector2i
				first_dead_pos = Vector2i(clampi(sv2.x * 8 + 4, 2, mw - 3), clampi(sv2.y * 8 + 4, 2, mh - 3))
				if include_spatial:
					var rx0: int = maxi(2, sv2.x * 8)
					var ry0: int = maxi(2, sv2.y * 8)
					var rx1: int = mini(mw - 2, (sv2.x + 1) * 8)
					var ry1: int = mini(mh - 2, (sv2.y + 1) * 8)
					dead_sector_rects.append(Rect2i(rx0, ry0, maxi(1, rx1 - rx0), maxi(1, ry1 - ry0)))
	var dead_ratio: float = float(dead_sec) / float(maxi(1, total_sec))
	if dead_ratio == 0.0 and playable_tiles >= 140:
		p8 += 2
	elif dead_ratio <= 0.20 and playable_tiles >= 100:
		p8 += 1
	if dead_ratio > 0.20:
		penalties.append({"id": "dead_sectors", "pts": 5, "pos": first_dead_pos, "msg": "Ghost-Town Dead Sectors (-5): %d/%d playable 8x8 sectors (%.0f%% > 20%%) contain zero guards, obstacles, traps, wall hazards, or shrines!" % [dead_sec, total_sec, dead_ratio * 100.0]})

	# Spatial Contrast (tight chokes + open footsie arenas)
	var has_chokes: bool = (tight_choke_tiles >= 10)
	var has_open_arenas: bool = (open_arena_tiles >= 25)
	if has_chokes and has_open_arenas:
		p8 += 2
	elif has_chokes or has_open_arenas:
		p8 += 1
		improvements.append("Spatial Rhythm Contrast: balance tight 2-tile tactical chokes with open 3-5 tile footsie chambers.")

	if challenges.size() >= 2:
		p8 += 2
	elif challenges.size() == 1:
		p8 += 1
		improvements.append("Author a 2nd room-specific Accident Challenge to reward mastery replays.")
	else:
		improvements.append("Author 2 room-specific Accident Challenges (e.g., Forge Stamped, Timber!, Lights Out).")

	if err_d1 == 0 and warn_d1 <= 1:
		p8 += 1
	p8 = clampi(p8, 0, 7)
	pillars.append({"id": "pacing", "name": "Pacing, Contrast & Dead-Zones", "score": p8, "max": 7, "detail": "%d/%d dead sec · %d chokes/%d open · %d chal" % [dead_sec, total_sec, tight_choke_tiles, open_arena_tiles, challenges.size()]})

	# ------------------------------------------------------------------
	# PILLAR 9: Diegetic World-Function & Stratum Coherence (8 pts)
	# Grounds machinery in the Crucible's 6-strata industrial pipeline (`LORE_BIBLE.md`)!
	# ------------------------------------------------------------------
	var p9: int = 0
	var chap_prof: Dictionary = get_chapter_industrial_profile(biome_depth)
	var chap_i: int = int(chap_prof.get("chapter", 1))
	var chap_name: String = str(chap_prof.get("name", "Sunken Undercroft"))
	var ind_purp: String = str(doc.get("industrial_purpose", "")).strip_edges()
	var ind_purp_ok: bool = (ind_purp.length() >= 18)
	if ind_purp_ok:
		p9 += 2
	elif ind_purp.length() >= 6:
		p9 += 1
		improvements.append("Industrial Purpose: expand Map -> Industrial Purpose to state clearly what is made, pumped, refined, cut, or warded here.")
	else:
		improvements.append("Industrial Purpose: declare what this floor actually does/processes in Map -> Industrial Purpose (see LORE_BIBLE.md).")

	var native_obs_cnt: int = 0
	var sec_obs_cnt: int = 0
	var anach_kinds: Dictionary = {}
	var first_anach_pos: Vector2i = pp
	for ob_l in obstacles:
		var ok_l: String = str(ob_l.get("kind", ""))
		var fit_s: String = is_obstacle_native_to_chapter(ok_l, biome_depth)
		if fit_s == "NATIVE":
			native_obs_cnt += 1
		elif fit_s == "SECONDARY":
			sec_obs_cnt += 1
		else:
			if anach_kinds.is_empty():
				first_anach_pos = ob_l.get("pos", pp)
			anach_kinds[ok_l] = true

	var anach_list: Array[String] = []
	for ak in anach_kinds.keys():
		anach_list.append(str(ak))
	anach_list.sort()

	if anach_list.is_empty():
		if native_obs_cnt + sec_obs_cnt >= 1:
			p9 += 3
			strengths.append("Lore-coherent Ch.%d (%s) industrial layout — 100%% chapter-native working machinery." % [chap_i, chap_name])
		elif not wall_hazards.is_empty() or not props.is_empty():
			p9 += 2
	else:
		var anach_pen: int = 6 if anach_list.size() >= 2 else 4
		if anach_list.size() == 1:
			p9 += 1
		penalties.append({
			"id": "stratum_anachronism",
			"pts": anach_pen,
			"pos": first_anach_pos,
			"msg": "Stratum Machinery Anachronism (-%d): Ch.%d (%s) uses out-of-stratum machinery (%s) — swap for chapter-native machines or move to Ch.IV/Ch.V/Ch.VI!" % [anach_pen, chap_i, chap_name, ", ".join(PackedStringArray(anach_list))],
		})

	# Physical Facility Infrastructure (Plumbing/Drainage + Stratum Signature + Lived Supervision)
	var has_plumbing: bool = (not floor_grates.is_empty() or not wall_hazards.is_empty() or sunken_tiles >= 3)
	if has_plumbing:
		p9 += 1
	else:
		improvements.append("Industrial Infrastructure: add Floor Grates, Sunken Basins (z=0), or Wall Pipes/Sluices so water, oil, or slag visibly flows through the facility.")

	var has_chap_sig: bool = false
	match chap_i:
		1:
			has_chap_sig = ((not wet_sources.is_empty() or not oil_sources.is_empty()) and (not doors.is_empty() or not bridges.is_empty() or obs_kinds.has("DRAWBRIDGE") or obs_kinds.has("WINCH_GATE")))
		2:
			has_chap_sig = (not oil_sources.is_empty() and not fire_sources.is_empty())
		3:
			has_chap_sig = (not wet_sources.is_empty() and (has_acid or not floor_grates.is_empty() or sunken_tiles >= 4))
		4:
			has_chap_sig = (not prism_pts.is_empty() or obs_kinds.has("SHOCK_COIL") or shrine_cnt >= 1)
		5:
			has_chap_sig = ((obs_kinds.has("FORGE_PISTON") or obs_kinds.has("SAW_TRACK") or not (prop_by_kind.get("FORGE_ANVIL", []) as Array).is_empty()) and (not fire_sources.is_empty() or not boulder_pts.is_empty()))
		_:
			var conv_streams: int = (1 if (not oil_sources.is_empty() or not fire_sources.is_empty()) else 0) + (1 if not wet_sources.is_empty() else 0) + (1 if (not shock_sources.is_empty() or not prism_pts.is_empty()) else 0) + (1 if (obs_kinds.has("FORGE_PISTON") or obs_kinds.has("SAW_TRACK")) else 0)
			has_chap_sig = (conv_streams >= 3)
	if has_chap_sig:
		p9 += 1
	else:
		improvements.append("Stratum Signature: reflect Ch.%d (%s)'s real process (%s)." % [chap_i, chap_name, str(chap_prof.get("native_props", ""))])

	var has_lived_facility: bool = ((room_meta.size() >= 2 or decor_props.size() >= 2 or scars.size() >= 3) and overseer_count >= 1)
	if has_lived_facility:
		p9 += 1
	p9 = clampi(p9, 0, 8)
	var fit_lbl: String = "0 anach" if anach_list.is_empty() else ("%d off-stratum!" % anach_list.size())
	pillars.append({"id": "world_function", "name": "Diegetic World-Function & Lore", "score": p9, "max": 8, "detail": "Ch.%d %s · %s · purpose %s" % [chap_i, chap_name.split(" ")[0], fit_lbl, "OK" if ind_purp_ok else "MISSING"]})

	# ------------------------------------------------------------------
	# PILLAR 10: Visual Grandeur, Landmarks & Scenic Beauty (v3.2, 8 pts)
	# Measures breathtaking verticality, signature kinetic spectacles (waterfalls/chasms),
	# dual-temperature volumetric lighting contrast, and architectural framing!
	# ------------------------------------------------------------------
	var p10: int = 0
	var tier_counts: Dictionary = {}
	for ey_b in range(2, mh - 2):
		for ex_b in range(2, mw - 2):
			var ep_b := Vector2i(ex_b, ey_b)
			if not walls.has(ep_b) and not chasms.has(ep_b):
				var ev_b: int = int(elev.get(ep_b, 1))
				tier_counts[ev_b] = int(tier_counts.get(ev_b, 0)) + 1
	var active_elev_tiers: int = 0
	for tc_k in tier_counts.keys():
		if int(tier_counts[tc_k]) >= 10:
			active_elev_tiers += 1
	if active_elev_tiers >= 3:
		p10 += 2
	elif active_elev_tiers == 2:
		p10 += 1
	else:
		improvements.append("Scenic Verticality: carve 3+ elevation tiers (sunken basins z=0, main decks z=1-2, high overlooks z=3-4) for breathtaking depth.")

	var scenic_lms: Array = doc.get("scenic_landmarks", [])
	var landmark_spectacles: int = 0
	var has_chasm_vista: bool = (chasms.size() >= 6 and (not bridges.is_empty() or obs_kinds.has("DRAWBRIDGE") or obs_kinds.has("CRUMBLING_SLAB")))
	if has_chasm_vista: landmark_spectacles += 1
	var has_waterfall_spectacle: bool = false
	for whp_b in wall_hazards.keys():
		if str(wall_hazards[whp_b].get("kind", "")) == "WATER_GRATE":
			var wh_out: Vector2i = (whp_b as Vector2i) + (wall_hazards[whp_b].get("flow_dir", Vector2i(0, 1)) as Vector2i)
			if int(elev.get(wh_out, 1)) >= 2 or sunken_tiles >= 6:
				has_waterfall_spectacle = true
				break
	for sl_b in scenic_lms:
		if str(sl_b.get("kind", "")) in ["SCENIC_WATERFALL", "MOLTEN_CASCADE"]:
			has_waterfall_spectacle = true
			break
	if has_waterfall_spectacle: landmark_spectacles += 1
	if not chandeliers.is_empty() or not weak_ledges.is_empty() or shrine_cnt >= 1 or scenic_lms.size() >= 2:
		landmark_spectacles += 1
	p10 += mini(2, landmark_spectacles)
	if landmark_spectacles < 2:
		improvements.append("Signature Landmarks: add jaw-dropping focal setpieces (bridged abyssal chasm, multi-tier aqueduct waterfall, suspended chandelier, or shrine vista).")

	var has_warm_clere: bool = false
	var has_cool_clere: bool = false
	for cl_b in clere:
		var cc: Color = cl_b.get("color", Color(0.84, 0.90, 1.0, 0.25)) as Color
		if cc.r >= cc.b + 0.08: has_warm_clere = true
		if cc.b >= cc.r + 0.06: has_cool_clere = true
	var light_drama_pts: int = 0
	if clere.size() >= 4 and braz_cnt >= 3:
		light_drama_pts += 1
	if (has_warm_clere and has_cool_clere) or (str(doc.get("abyss_glow", "")) != "" and clere.size() >= 4 and braz_cnt >= 4):
		light_drama_pts += 1
	p10 += light_drama_pts
	if light_drama_pts < 2:
		improvements.append("Atmospheric Lighting Beauty: blend 4+ warm molten & cool azure clerestory god-rays with glowing braziers and abyssal underglow.")

	var craft_hits: int = (1 if carpets.size() >= 6 else 0) + (1 if scars.size() >= 4 else 0) + (1 if decor_props.size() >= 5 else 0) + (1 if room_meta.size() >= 4 else 0)
	if craft_hits >= 4:
		p10 += 2
	elif craft_hits >= 2:
		p10 += 1
	else:
		improvements.append("Architectural Framing: layer axial royal carpets (6+), battle scars (4+), zone decor props (5+), and named wings (4+) so every view feels handcrafted.")
	p10 = clampi(p10, 0, 8)
	if p10 >= 7:
		strengths.append("Breathtaking scenic grandeur: %d elevation tiers, %d landmark spectacles, dual-tone %s light shafts & rich architectural framing." % [active_elev_tiers, landmark_spectacles, "furnace/quench" if biome_depth >= 13 else "cathedral"])
	var lm_det: String = "%d scenic" % scenic_lms.size() if not scenic_lms.is_empty() else ("%d landmarks" % landmark_spectacles)
	pillars.append({"id": "scenic_grandeur", "name": "Visual Grandeur & Beauty", "score": p10, "max": 8, "detail": "%d tiers · %s · %d shafts" % [active_elev_tiers, lm_det, clere.size()]})

	# ------------------------------------------------------------------
	# RUBRIC v3.0 ADVERSARIAL PRECISION AUDITORS (6 New Deep Checks!)
	# ------------------------------------------------------------------
	# 1. Door-on-Ramp Seam (-4): Hinged doors flush on staircase risers clip in 3D & lack a 1-tile flat landing!
	var door_ramp_flagged: bool = false
	for dp_r in doors.keys():
		var dpv: Vector2i = dp_r as Vector2i
		for rp_r in ramps.keys():
			var rpv: Vector2i = rp_r as Vector2i
			var rdir_v: Vector2i = ramps[rpv]
			if dpv == rpv + rdir_v or dpv == rpv - rdir_v:
				if not door_ramp_flagged:
					door_ramp_flagged = true
					penalties.append({"id": "door_on_ramp_seam", "pts": 4, "pos": dpv, "msg": "Door-on-Ramp Seam (-4): Door at %s sits flush on staircase %s without a 1-tile flat threshold landing!" % [str(dpv), str(rpv)]})
				break

	# 2. Misaligned Pressure-Plate Wall Jet (-4): Plate jets must intersect a patrol corridor, flammable, bridge, or prop!
	var flammable_set_v3: Dictionary = {}
	for op_f3 in oil_sources:
		flammable_set_v3[op_f3] = true
	for gp_f3 in air_gases.keys():
		flammable_set_v3[gp_f3] = true
	var prop_all_set_v3: Dictionary = {}
	for pr_f3 in props:
		prop_all_set_v3[pr_f3["pos"]] = true
	var bad_jet_flagged: bool = false
	for tr_v3 in traps:
		if _passes_diff(tr_v3, 1) and str(tr_v3.get("kind", "")) == "PRESSURE_PLATE" and tr_v3.has("nozzle_pos"):
			if not _plate_jet_hits_target(doc, tr_v3, patrol_tile_set_d1, flammable_set_v3, prop_all_set_v3):
				if not bad_jet_flagged:
					bad_jet_flagged = true
					penalties.append({"id": "misaligned_plate_jet", "pts": 4, "pos": tr_v3["pos"], "msg": "Misaligned Plate Jet (-4): Pressure-Plate Wall Jet at %s fires a dead lane hitting 0 patrols, oil slicks, or props!" % str(tr_v3["pos"])})

	# 3. Unsafe / Dead Chandelier Winch (-4): Winch must be >= 1.8t from guards & drop zone must cover a patrol or hazard!
	var bad_winch_flagged: bool = false
	for ch_v3 in chandeliers:
		if not _passes_diff(ch_v3, 1) or bad_winch_flagged:
			continue
		var c_pos: Vector2i = ch_v3["pos"]
		var w_pos: Vector2i = ch_v3["winch_pos"]
		var min_wg: float = 99.0
		for pt_g in patrol_tile_set_d1.keys():
			min_wg = minf(min_wg, (w_pos - (pt_g as Vector2i)).length())
		var drop_hits_any: bool = false
		for dy_c in range(-1, 2):
			for dx_c in range(-1, 2):
				var dp_c3 := c_pos + Vector2i(dx_c, dy_c)
				if patrol_tile_set_d1.has(dp_c3) or flammable_set_v3.has(dp_c3) or prop_all_set_v3.has(dp_c3):
					drop_hits_any = true
					break
		if min_wg < 1.8 or not drop_hits_any:
			bad_winch_flagged = true
			var w_why: String = ("winch is %.1ft from a guard patrol (< 1.8t stealth clearance)" % min_wg) if min_wg < 1.8 else "3x3 drop zone misses all patrols & flammables"
			penalties.append({"id": "unsafe_winch_placement", "pts": 4, "pos": w_pos, "msg": "Unsafe Chandelier Winch (-4): Chandelier '%s' %s — pull winch back onto a flanking alcove/overlook!" % [str(ch_v3.get("id", "chan")), w_why]})

	# 4. Cosmetic Cracked Wall Shortcuts (-4): Destructible shortcuts on large/multi-breach maps must save > 6 tiles OR bypass a hazard choke!
	var best_cw_saving: int = 0
	if cracked_walls.size() >= 2 or (playable_tiles >= 550 and cracked_walls.size() >= 1):
		var cw_bypasses_hazard: bool = false
		var first_cw_pos: Vector2i = cracked_walls[0]
		var hz_lane_cw: Dictionary = {}
		for ob_cw in obstacles:
			if _passes_diff(ob_cw, 1) and str(ob_cw.get("kind", "")) in ["SAW_TRACK", "FLAME_VENT", "SHOCK_COIL", "FORGE_PISTON"]:
				for lpt_cw in _trace_obs_lane_static(doc, ob_cw):
					hz_lane_cw[lpt_cw] = true
		for cw_raw in cracked_walls:
			var cwp: Vector2i = cw_raw as Vector2i
			var side_pairs: Array = [
				[cwp + Vector2i(-1, 0), cwp + Vector2i(1, 0)],
				[cwp + Vector2i(0, -1), cwp + Vector2i(0, 1)],
			]
			for sp_pair in side_pairs:
				var sa: Vector2i = sp_pair[0]
				var sb: Vector2i = sp_pair[1]
				if not walls.has(sa) and not walls.has(sb) and not chasms.has(sa) and not chasms.has(sb):
					var det_p: Array[Vector2i] = _bfs_point_to_point(doc, 1, sa, sb)
					var save_t: int = (det_p.size() - 3) if not det_p.is_empty() else 20
					best_cw_saving = maxi(best_cw_saving, save_t)
					for dpt in det_p:
						if hz_lane_cw.has(dpt):
							cw_bypasses_hazard = true
							break
		if best_cw_saving <= 6 and not cw_bypasses_hazard:
			penalties.append({"id": "cosmetic_cracked_wall", "pts": 4, "pos": first_cw_pos, "msg": "Cosmetic Cracked Walls (-4): Every Cracked Wall sits beside an open door/arch (best shortcut saves only %d tiles <= 6) — make breaches bypass real bulkheads or hazards!" % best_cw_saving})

	# 5. Zero-Machine Objective Bypass (-7): On Grand/Multi-Floor maps (>=550 playable tiles), the full objective loop
	#    (Spawn -> Seal Locks -> Overseer -> Exit) MUST force at least 1 real hazard lane, trap, or chasm crossing!
	var zero_machine_bypass_hit: bool = false
	var periodic_d1_cnt: int = 0
	var avoid_mach_set: Dictionary = {}
	for ob_m in obstacles:
		if not _passes_diff(ob_m, 1):
			continue
		var ok_m: String = str(ob_m.get("kind", ""))
		if ok_m in ["SAW_TRACK", "FLAME_VENT", "SHOCK_COIL", "FORGE_PISTON"]:
			periodic_d1_cnt += 1
			for lpt_m in _trace_obs_lane_static(doc, ob_m):
				avoid_mach_set[lpt_m] = true
		elif ok_m == "RAIL_SHUTTLE":
			for lpt_rs in _trace_obs_lane_static(doc, ob_m):
				avoid_mach_set[lpt_rs] = true
		elif ok_m in ["CRUMBLING_SLAB", "DRAWBRIDGE", "WINCH_GATE", "FORGE_HOIST"]:
			avoid_mach_set[ob_m["pos"]] = true
	for tr_m in traps:
		if _passes_diff(tr_m, 1):
			avoid_mach_set[tr_m["pos"]] = true
	for bp_m in bridges.keys():
		avoid_mach_set[bp_m] = true
	if playable_tiles >= 550 and periodic_d1_cnt >= 3 and can_reach:
		var obj_stops: Array[Vector2i] = []
		for ob_sl_m in obstacles:
			if _passes_diff(ob_sl_m, 1) and str(ob_sl_m.get("kind", "")) == "SEAL_LOCK":
				obj_stops.append(ob_sl_m["pos"])
		var ov_stop := Vector2i(-1, -1)
		for mon_ov in monsters:
			if _passes_diff(mon_ov, 1) and bool(mon_ov.get("is_overseer", false)):
				ov_stop = mon_ov["pos"]
				break
		if ov_stop != Vector2i(-1, -1):
			obj_stops.append(ov_stop)
		obj_stops.append(sp)
		var cur_o: Vector2i = pp
		var all_legs_bypassed: bool = true
		for nxt_o in obj_stops:
			if _bfs_point_to_point(doc, 1, cur_o, nxt_o, avoid_mach_set, false).is_empty():
				all_legs_bypassed = false
				break
			cur_o = nxt_o
		if all_legs_bypassed:
			zero_machine_bypass_hit = true
			penalties.append({"id": "zero_machine_objective_bypass", "pts": 7, "pos": pp, "msg": "Zero-Machine Objective Bypass (-7): Full Spawn->Objectives->Exit loop can be sprinted touching 0 hazard lanes, 0 chasms & 0 Winch Gates — baffle wings wall-to-wall or cross-locate Seal Locks!"})

	# 6. Blind Elevated Sniper Gallery (-4): High-ground ranged units (z>=3) need >= 3 open cliff/chasm overlook rim tiles (not a walled box with only a stair hole)!
	var blind_gallery_flagged: bool = false
	for mon_g3 in monsters:
		if not _passes_diff(mon_g3, 1) or blind_gallery_flagged:
			continue
		if not (str(mon_g3.get("archetype", "")) in ["MARKSMAN", "ARC_ZEALOT"]):
			continue
		var g3_p: Vector2i = mon_g3["pos"]
		var g3_e: int = int(elev.get(g3_p, 1))
		if g3_e >= 3:
			var rim_tiles: Dictionary = {}
			var check_pts: Array[Vector2i] = _expand_patrol_segment_tiles(mon_g3)
			for cp_g3 in check_pts:
				for dy_g3 in range(-5, 6):
					for dx_g3 in range(-5, 6):
						var ft := cp_g3 + Vector2i(dx_g3, dy_g3)
						if rim_tiles.has(ft) or ft.x <= 1 or ft.y <= 1 or ft.x >= mw - 2 or ft.y >= mh - 2:
							continue
						if walls.has(ft) or chasms.has(ft) or ramps.has(ft) or int(elev.get(ft, 1)) < g3_e:
							continue
						var faces_drop: bool = false
						for d_o in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
							var nb_o: Vector2i = ft + d_o
							if nb_o.x <= 0 or nb_o.y <= 0 or nb_o.x >= mw - 1 or nb_o.y >= mh - 1:
								continue
							if walls.has(nb_o) or ramps.has(nb_o):
								continue
							if chasms.has(nb_o) or int(elev.get(nb_o, 1)) <= g3_e - 1:
								faces_drop = true
								break
						if faces_drop and _has_wall_only_los(walls, cp_g3, ft):
							rim_tiles[ft] = true
			if rim_tiles.size() < 3:
				blind_gallery_flagged = true
				penalties.append({"id": "blind_elevated_gallery", "pts": 4, "pos": g3_p, "msg": "Blind Elevated Gallery (-4): High-ground %s at %s (z=%d) has only %d open overlook rim tile(s) (< 3) — replace solid front walls with open cliff/chasm parapets!" % [str(mon_g3.get("archetype", "Ranged")), str(g3_p), g3_e, rim_tiles.size()]})

	# 7. Redundant or Dead-End Doors (v3.1, -4): Doors must bridge two distinct walkable spaces with a real detour (> 8 steps),
	#    and PORTCULLIS_GATE ('G') tiles must not sit bricked flush into solid bedrock looking like a door going nowhere!
	var dead_door_flagged: bool = false
	for dp_d31 in doors.keys():
		if dead_door_flagged:
			break
		var dpv31: Vector2i = dp_d31 as Vector2i
		var ew_pass: bool = (not walls.has(dpv31 + Vector2i(-1, 0)) and not chasms.has(dpv31 + Vector2i(-1, 0)) and not walls.has(dpv31 + Vector2i(1, 0)) and not chasms.has(dpv31 + Vector2i(1, 0)))
		var ns_pass: bool = (not walls.has(dpv31 + Vector2i(0, -1)) and not chasms.has(dpv31 + Vector2i(0, -1)) and not walls.has(dpv31 + Vector2i(0, 1)) and not chasms.has(dpv31 + Vector2i(0, 1)))
		if not ew_pass and not ns_pass:
			dead_door_flagged = true
			penalties.append({"id": "redundant_or_dead_door", "pts": 4, "pos": dpv31, "msg": "Dead-End Door (-4): Door at %s opens into a wall or chasm instead of connecting two walkable rooms!" % str(dpv31)})
			continue
		var side_a: Vector2i = (dpv31 + Vector2i(-1, 0)) if ew_pass else (dpv31 + Vector2i(0, -1))
		var side_b: Vector2i = (dpv31 + Vector2i(1, 0)) if ew_pass else (dpv31 + Vector2i(0, 1))
		var det_door: Array[Vector2i] = _bfs_point_to_point(doc, 1, side_a, side_b, {dpv31: true}, false)
		if not det_door.is_empty() and det_door.size() <= 9:
			dead_door_flagged = true
			penalties.append({"id": "redundant_or_dead_door", "pts": 4, "pos": dpv31, "msg": "Redundant Door (-4): Door at %s sits within %d steps of an open archway or duplicate doorway into the same room!" % [str(dpv31), det_door.size() - 1]})
	if not dead_door_flagged:
		for wp_g31 in walls.keys():
			if str(walls[wp_g31]) != "PORTCULLIS_GATE":
				continue
			var gpv31: Vector2i = wp_g31 as Vector2i
			var open_sides_g: int = 0
			var has_vista_behind: bool = false
			for dg31 in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
				var nb_g: Vector2i = gpv31 + dg31
				if nb_g.x > 0 and nb_g.y > 0 and nb_g.x < mw - 1 and nb_g.y < mh - 1 and not walls.has(nb_g):
					open_sides_g += 1
					if chasms.has(nb_g):
						has_vista_behind = true
			if open_sides_g <= 1 and not has_vista_behind:
				dead_door_flagged = true
				penalties.append({"id": "redundant_or_dead_door", "pts": 4, "pos": gpv31, "msg": "Bricked-Up Portcullis (-4): Portcullis gate at %s backs flush into solid bedrock (looks like a door going nowhere)!" % str(gpv31)})
				break

	# 8. Theme / Landmark Architectural Clash (v3.2 -> v4.1, -4): Cathedral stained-glass Rose Windows & medieval
	#    dungeon CALTROPS traps do not belong inside a Chapter V-VI (biome_depth >= 13) volcanic war-foundry!
	if biome_depth >= 13:
		var rose_clash_cnt: int = 0
		var caltrops_clash_cnt: int = 0
		var first_clash_pos: Vector2i = pp
		for sl_c32 in scenic_lms:
			if str((sl_c32 as Dictionary).get("kind", "")) == "ROSE_WINDOW":
				if rose_clash_cnt == 0 and caltrops_clash_cnt == 0:
					first_clash_pos = (sl_c32 as Dictionary).get("pos", pp)
				rose_clash_cnt += 1
		for tr_c41 in traps:
			if str((tr_c41 as Dictionary).get("kind", "")) == "CALTROPS":
				if rose_clash_cnt == 0 and caltrops_clash_cnt == 0:
					first_clash_pos = (tr_c41 as Dictionary).get("pos", pp)
				caltrops_clash_cnt += 1
		if rose_clash_cnt > 0 or caltrops_clash_cnt > 0:
			var clash_parts: Array[String] = []
			if rose_clash_cnt > 0:
				clash_parts.append("%d cathedral ROSE_WINDOW landmark(s)" % rose_clash_cnt)
			if caltrops_clash_cnt > 0:
				clash_parts.append("%d medieval CALTROPS trap(s)" % caltrops_clash_cnt)
			penalties.append({
				"id": "theme_landmark_clash",
				"pts": 4,
				"pos": first_clash_pos,
				"msg": "Theme / Landmark Clash (-4): %s placed inside a Ch.%d (%s) heavy war-foundry — replace with industrial Steam Grates, Blast Furnaces, Casting Beds & foundry machinery!" % [" & ".join(PackedStringArray(clash_parts)), chap_i, chap_name],
			})

	# 9. Unfair Moving-Platform Timing / Missing Boarding Landings (v3.3, -6):
	#    Every RAIL_SHUTTLE, FORGE_HOIST, and chasm-spanning rideable SAW_TRACK must guarantee readable Apex timing
	#    and solid non-wall/non-chasm boarding landings at both ends (so riders never face impossible pixel leaps)!
	var unfair_plat_flagged: bool = false
	var is_solid_landing := func(q: Vector2i) -> bool:
		return q.x > 0 and q.y > 0 and q.x < mw - 1 and q.y < mh - 1 and not walls.has(q) and not chasms.has(q)
	for ob_p33 in obstacles:
		if unfair_plat_flagged:
			break
		var ok_p33: String = str(ob_p33.get("kind", ""))
		var op_p33: Vector2i = ob_p33.get("pos", Vector2i(-1, -1))
		if ok_p33 == "RAIL_SHUTTLE":
			var eff_dwell_rs: float = float(ob_p33.get("active_dur", 0.95)) * 0.64
			var lane_rs: Array[Vector2i] = _trace_obs_lane_static(doc, ob_p33)
			var start_ok_rs: bool = false
			var end_ok_rs: bool = false
			if lane_rs.size() >= 2:
				var rs_a: Vector2i = lane_rs[0]
				var rs_b: Vector2i = lane_rs[lane_rs.size() - 1]
				start_ok_rs = is_solid_landing.call(rs_a)
				end_ok_rs = is_solid_landing.call(rs_b)
				if not start_ok_rs:
					for d4_rs in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						if is_solid_landing.call(rs_a + d4_rs):
							start_ok_rs = true
							break
				if not end_ok_rs:
					for d4_rs2 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						if is_solid_landing.call(rs_b + d4_rs2):
							end_ok_rs = true
							break
			if eff_dwell_rs < 0.55 or not start_ok_rs or not end_ok_rs:
				unfair_plat_flagged = true
				var rs_why: String = ("Apex dwell %.2fs < 0.55s (raise active_dur >= 0.86s)" % eff_dwell_rs) if eff_dwell_rs < 0.55 else "missing solid non-chasm boarding landing at one or both ends"
				penalties.append({
					"id": "unfair_platform_timing",
					"pts": 6,
					"pos": op_p33,
					"msg": "Unfair Platform Timing (-6): RAIL_SHUTTLE '%s' at %s fails fairness audit (%s)!" % [str(ob_p33.get("id", "shuttle")), str(op_p33), rs_why],
				})
		elif ok_p33 == "FORGE_HOIST":
			var eff_dwell_fh: float = float(ob_p33.get("active_dur", 1.0)) * 0.64
			var adj_landings_fh: int = 0
			for d4_fh in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if is_solid_landing.call(op_p33 + d4_fh):
					adj_landings_fh += 1
			if eff_dwell_fh < 0.55 or adj_landings_fh < 2:
				unfair_plat_flagged = true
				var fh_why: String = ("Apex dwell %.2fs < 0.55s (raise active_dur >= 0.86s)" % eff_dwell_fh) if eff_dwell_fh < 0.55 else ("only %d walkable adjacent landing(s) (< 2)" % adj_landings_fh)
				penalties.append({
					"id": "unfair_platform_timing",
					"pts": 6,
					"pos": op_p33,
					"msg": "Unfair Platform Timing (-6): FORGE_HOIST '%s' at %s fails fairness audit (%s)!" % [str(ob_p33.get("id", "hoist")), str(op_p33), fh_why],
				})
		elif ok_p33 == "SAW_TRACK":
			var lane_sw: Array[Vector2i] = _trace_obs_lane_static(doc, ob_p33)
			var spans_chasm_sw: bool = false
			for ltp_sw in lane_sw:
				if chasms.has(ltp_sw):
					spans_chasm_sw = true
					break
			if spans_chasm_sw:
				var eff_period_sw: float = float(ob_p33.get("period", 3.2)) * 0.64
				var pad_a_ok: bool = (lane_sw.size() >= 2 and is_solid_landing.call(lane_sw[0]))
				var pad_b_ok: bool = (lane_sw.size() >= 2 and is_solid_landing.call(lane_sw[lane_sw.size() - 1]))
				if eff_period_sw < 1.8 or not pad_a_ok or not pad_b_ok:
					unfair_plat_flagged = true
					var sw_why: String = ("Apex period %.2fs < 1.80s (raise period >= 2.82s)" % eff_period_sw) if eff_period_sw < 1.8 else "missing solid boarding pads at lane[0] / lane[-1]"
					penalties.append({
						"id": "unfair_platform_timing",
						"pts": 6,
						"pos": op_p33,
						"msg": "Unfair Platform Timing (-6): Chasm-spanning SAW_TRACK '%s' at %s fails fairness audit (%s)!" % [str(ob_p33.get("id", "saw")), str(op_p33), sw_why],
					})

	# ------------------------------------------------------------------
	# RUBRIC v4.0 MASTERPIECE ANTI-BLOAT & SCARCITY AUDITORS (4 New Checks!)
	# ------------------------------------------------------------------
	# 10. Chasm Crossing Redundancy (v4.0, -5): Prevent cramming >=4 crossings into 6 tiles of the same chasm,
	#     OR putting a free unconditional static WOOD_BRIDGE within <=3 Manhattan tiles of a moving SAW_TRACK/RAIL_SHUTTLE
	#     spanning the same contiguous chasm component!
	var chasm_fp: Dictionary = {}
	for ch_c4 in chasms.keys():
		chasm_fp[ch_c4] = true
	for br_c4 in bridges.keys():
		chasm_fp[br_c4] = true
	for ob_c4 in obstacles:
		var ok_c4: String = str(ob_c4.get("kind", ""))
		if ok_c4 in ["CRUMBLING_SLAB", "DRAWBRIDGE"]:
			var opc4: Vector2i = ob_c4.get("pos", Vector2i(-1, -1))
			for d4_c in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if chasms.has(opc4 + d4_c):
					chasm_fp[opc4] = true
					break
	var chasm_comp_of: Dictionary = {}
	var next_c_id: int = 0
	for fp_k in chasm_fp.keys():
		if chasm_comp_of.has(fp_k):
			continue
		var cq: Array[Vector2i] = [fp_k as Vector2i]
		chasm_comp_of[fp_k] = next_c_id
		var ch_hd: int = 0
		while ch_hd < cq.size():
			var cur_c: Vector2i = cq[ch_hd]
			ch_hd += 1
			for d4_c2 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nb_c: Vector2i = cur_c + d4_c2
				if chasm_fp.has(nb_c) and not chasm_comp_of.has(nb_c):
					chasm_comp_of[nb_c] = next_c_id
					cq.append(nb_c)
		next_c_id += 1
	# Gather crossings per contiguous chasm component
	var comp_crossings: Dictionary = {} # comp_id -> Array[{kind, tiles: Array[Vector2i], anchor: Vector2i}]
	var seen_br_c4: Dictionary = {}
	for br_k in bridges.keys():
		var br_v: Vector2i = br_k as Vector2i
		if seen_br_c4.has(br_v) or not chasm_comp_of.has(br_v):
			continue
		var bq: Array[Vector2i] = [br_v]
		seen_br_c4[br_v] = true
		var b_hd: int = 0
		while b_hd < bq.size():
			var cb: Vector2i = bq[b_hd]
			b_hd += 1
			for d4_b in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nbb: Vector2i = cb + d4_b
				if bridges.has(nbb) and not seen_br_c4.has(nbb):
					seen_br_c4[nbb] = true
					bq.append(nbb)
		var cid_b: int = int(chasm_comp_of[br_v])
		if not comp_crossings.has(cid_b):
			comp_crossings[cid_b] = []
		(comp_crossings[cid_b] as Array).append({"kind": "WOOD_BRIDGE", "tiles": bq, "anchor": bq[int(bq.size() / 2)]})
	for ob_x4 in obstacles:
		if not _passes_diff(ob_x4, 1):
			continue
		var ok_x4: String = str(ob_x4.get("kind", ""))
		if ok_x4 in ["CRUMBLING_SLAB", "DRAWBRIDGE"]:
			var px4: Vector2i = ob_x4["pos"]
			if chasm_comp_of.has(px4):
				var cid_o: int = int(chasm_comp_of[px4])
				if not comp_crossings.has(cid_o):
					comp_crossings[cid_o] = []
				(comp_crossings[cid_o] as Array).append({"kind": ok_x4, "tiles": [px4], "anchor": px4})
		elif ok_x4 in ["SAW_TRACK", "RAIL_SHUTTLE"]:
			var lane_x4: Array[Vector2i] = _trace_obs_lane_static(doc, ob_x4)
			var hit_tiles_x4: Array[Vector2i] = []
			var cid_m: int = -1
			for lt_x4 in lane_x4:
				if chasms.has(lt_x4) and chasm_comp_of.has(lt_x4):
					hit_tiles_x4.append(lt_x4)
					cid_m = int(chasm_comp_of[lt_x4])
			if cid_m >= 0 and not hit_tiles_x4.is_empty():
				if not comp_crossings.has(cid_m):
					comp_crossings[cid_m] = []
				(comp_crossings[cid_m] as Array).append({"kind": ok_x4, "tiles": hit_tiles_x4, "anchor": hit_tiles_x4[int(hit_tiles_x4.size() / 2)]})
	var crossing_red_flagged: bool = false
	for cid_k in comp_crossings.keys():
		if crossing_red_flagged:
			break
		var xlist: Array = comp_crossings[cid_k]
		# Check A: Free static WOOD_BRIDGE within <=3 Manhattan tiles of a moving SAW_TRACK/RAIL_SHUTTLE on same chasm!
		for xa in xlist:
			if crossing_red_flagged:
				break
			if str(xa["kind"]) != "WOOD_BRIDGE":
				continue
			for xb in xlist:
				if not (str(xb["kind"]) in ["SAW_TRACK", "RAIL_SHUTTLE"]):
					continue
				var min_md: int = 999
				for ta in (xa["tiles"] as Array):
					for tb in (xb["tiles"] as Array):
						var md_ab: int = absi((ta as Vector2i).x - (tb as Vector2i).x) + absi((ta as Vector2i).y - (tb as Vector2i).y)
						if md_ab < min_md:
							min_md = md_ab
				if min_md <= 3:
					crossing_red_flagged = true
					penalties.append({
						"id": "crossing_redundancy",
						"pts": 5,
						"pos": xb["anchor"],
						"msg": "Crossing Redundancy (-5): Static WOOD_BRIDGE sits %d tile(s) (<= 3) from moving %s on the same chasm — separate crossings across distinct chasms/throats so platforming feels earned!" % [min_md, str(xb["kind"])],
					})
					break
		# Check B: >=4 parallel crossings crammed within 6 Manhattan tiles on the same chasm!
		if not crossing_red_flagged and xlist.size() >= 4:
			for xi in range(xlist.size()):
				var near_cnt: int = 0
				var anc_i: Vector2i = xlist[xi]["anchor"]
				for xj in range(xlist.size()):
					var anc_j: Vector2i = xlist[xj]["anchor"]
					if absi(anc_i.x - anc_j.x) + absi(anc_i.y - anc_j.y) <= 6:
						near_cnt += 1
				if near_cnt >= 4:
					crossing_red_flagged = true
					penalties.append({
						"id": "crossing_redundancy",
						"pts": 5,
						"pos": anc_i,
						"msg": "Crossing Redundancy (-5): %d parallel crossings crammed within 6 tiles on the same chasm near %s — spread crossings onto distinct chasms!" % [near_cnt, str(anc_i)],
					})
					break

	# 11. Blind Spawn Closet (v4.0, -5): Multi-tier curated maps (>=3 tiers, >=500 playable tiles) must open onto
	#     a real overlook vista (>=28 visible non-wall tiles in radius 6 AND seeing a lower elevation or chasm from Spawn or within 2 steps)!
	if active_elev_tiers >= 3 and playable_tiles >= 500 and spawn_valid:
		var vis_open_cnt: int = 0
		var sees_lower_or_chasm: bool = false
		var spawn_probe_pts: Array[Vector2i] = [pp]
		for dy_sp in range(-2, 3):
			for dx_sp in range(-2, 3):
				if absi(dx_sp) + absi(dy_sp) <= 2 and (dx_sp != 0 or dy_sp != 0):
					var q_sp := pp + Vector2i(dx_sp, dy_sp)
					if q_sp.x > 0 and q_sp.y > 0 and q_sp.x < mw - 1 and q_sp.y < mh - 1 and not walls.has(q_sp) and not chasms.has(q_sp):
						if _has_wall_only_los(walls, pp, q_sp):
							spawn_probe_pts.append(q_sp)
		for dy_v in range(-6, 7):
			for dx_v in range(-6, 7):
				if dx_v * dx_v + dy_v * dy_v > 36:
					continue
				var tv := pp + Vector2i(dx_v, dy_v)
				if tv.x <= 0 or tv.y <= 0 or tv.x >= mw - 1 or tv.y >= mh - 1 or walls.has(tv):
					continue
				if _has_wall_only_los(walls, pp, tv):
					vis_open_cnt += 1
					if chasms.has(tv) or int(elev.get(tv, 1)) < spawn_elev:
						sees_lower_or_chasm = true
		if not sees_lower_or_chasm:
			for sp_p in spawn_probe_pts:
				if sees_lower_or_chasm:
					break
				for dy_v2 in range(-6, 7):
					for dx_v2 in range(-6, 7):
						if dx_v2 * dx_v2 + dy_v2 * dy_v2 > 36:
							continue
						var tv2 := sp_p + Vector2i(dx_v2, dy_v2)
						if tv2.x <= 0 or tv2.y <= 0 or tv2.x >= mw - 1 or tv2.y >= mh - 1 or walls.has(tv2):
							continue
						if (chasms.has(tv2) or int(elev.get(tv2, 1)) < spawn_elev) and _has_wall_only_los(walls, sp_p, tv2):
							sees_lower_or_chasm = true
							break
		if vis_open_cnt < 28 or not sees_lower_or_chasm:
			var sc_why: String = ("only %d visible open tiles (< 28)" % vis_open_cnt) if vis_open_cnt < 28 else "0 lower-tier or chasm vista tiles visible within 2 steps of Spawn"
			penalties.append({
				"id": "blind_spawn_closet",
				"pts": 5,
				"pos": pp,
				"msg": "Blind Spawn Closet (-5): Multi-tier map spawns hero inside a walled box (%s) — open an iron-railed cliff parapet overlooking lower tiers!" % sc_why,
			})

	# 12. Climax-Zone Tension Vacuum (v4.0, -4): Grand maps (>=550 playable tiles) must stage >=1 active Diff-1
	#     obstacle (excl. SEAL_LOCK), chandelier drop, or trap ambush within 8 tiles of stairs_pos!
	if playable_tiles >= 550:
		var has_climax_mech: bool = false
		for ob_clx in obstacles:
			if not _passes_diff(ob_clx, 1) or str(ob_clx.get("kind", "")) == "SEAL_LOCK":
				continue
			for lpt_clx in _trace_obs_lane_static(doc, ob_clx):
				if Vector2(lpt_clx - sp).length() <= 8.0:
					has_climax_mech = true
					break
			if has_climax_mech:
				break
		if not has_climax_mech:
			for ch_clx in chandeliers:
				if _passes_diff(ch_clx, 1) and Vector2((ch_clx["pos"] as Vector2i) - sp).length() <= 8.0:
					has_climax_mech = true
					break
		if not has_climax_mech:
			for tr_clx in traps:
				if _passes_diff(tr_clx, 1) and Vector2((tr_clx["pos"] as Vector2i) - sp).length() <= 8.0:
					has_climax_mech = true
					break
		if not has_climax_mech:
			penalties.append({
				"id": "climax_vacuum",
				"pts": 4,
				"pos": sp,
				"msg": "Climax-Zone Vacuum (-4): Zero Diff-1 active machinery, chandeliers, or traps within 8 tiles of Exit Stairs %s — escalate tension at the finale!" % str(sp),
			})

	# 13. Diluted Dead Space / Encounter Density Guardrail (v4.0, -4): Grand maps (>=550 playable tiles) must stay
	#     punchy & tightly authored (playable_tiles / max(1, d1_guards) <= 115.0)!
	var tiles_per_guard: float = float(playable_tiles) / float(maxi(1, std_mons_cnt))
	if playable_tiles >= 550 and tiles_per_guard > 115.0:
		penalties.append({
			"id": "diluted_dead_space",
			"pts": 4,
			"pos": pp,
			"msg": "Diluted Dead Space (-4): %d playable tiles across %d Standard guards (%.1f tiles/guard > 115.0) — trim empty commuter hallways so every wing feels dense!" % [playable_tiles, std_mons_cnt, tiles_per_guard],
		})

	# Final Score = Rubric v6.0 (12 smooth-scaled pillars = 100, 46 direct Beauty/Layout/Spectacle)
	#               minus 36 Adversarial Exploit Penalties (Hard Cap <= 39/F on Soft-Lock or Spawn Aggro!)
	var v5_ctx: Dictionary = {
		"can_reach": can_reach,
		"spawn_aggro_warn": spawn_aggro_warn,
		"spawn_valid": spawn_valid,
		"playable_tiles": playable_tiles,
		"active_elev_tiers": active_elev_tiers,
		"distinct_routes": distinct_routes,
		"min_resist": min_resist,
		"distributed_seal_locks": distributed_seal_locks,
		"post_ov_mech_resist": post_ov_mech_resist,
		"distinct_paths": distinct_paths_arr,
		"bypass_path": bypass_path_arr,
		"dead_sec": dead_sec,
		"total_sec": total_sec,
		"dead_ratio": dead_ratio,
		"ok_cnt": ok_cnt,
		"double_duty_obs": double_duty_obs,
		"distinct_phases_cnt": distinct_phases.size(),
		"syn_tags": syn_tags,
		"std_mons_cnt": std_mons_cnt,
		"mon_archs_cnt": mon_archs.size(),
		"patrolling_mons": patrolling_mons,
		"overseer_count": overseer_count,
		"ov_hazards": ov_hazards,
		"h_torv": h_torv,
		"h_nyx": h_nyx,
		"h_vesp": h_vesp,
		"h_sera": h_sera,
		"o1": o1,
		"o2": o2,
		"o3": o3,
		"pr1": pr1,
		"pr3": pr3,
		"cond_distinct_cnt": cond_distinct.size(),
		"err_all": err_all,
		"ind_purp_ok": ind_purp_ok,
		"anach_list": anach_list,
		"chap_i": chap_i,
		"chap_name": chap_name,
		"fit_lbl": fit_lbl,
		"spine_count": spine_count,
		"sim_verified": is_sim_verified_valid(doc),
		"v4_p2": p2,
		"v4_p3": p3,
		"v4_p4": p4,
		"v4_p5": p5,
		"v4_p7": p7,
		"best_cw_saving": best_cw_saving,
		"v4_penalties": penalties,
	}
	var v5: Dictionary = RubricV5Script.evaluate(doc, v5_ctx)
	var report: Dictionary = {
		"rubric_version": str(v5.get("rubric_version", RUBRIC_VERSION)),
		"total": int(v5["total"]),
		"base_total": int(v5["base_total"]),
		"penalty_total": int(v5["penalty_total"]),
		"max": 100,
		"beauty_layout_score": int(v5.get("beauty_layout_score", 0)),
		"beauty_layout_max": int(v5.get("beauty_layout_max", RubricV5Script.BEAUTY_LAYOUT_MAX)),
		"sim_verified": bool(v5.get("sim_verified", false)),
		"grade": str(v5["grade"]),
		"grade_title": str(v5["grade_title"]),
		"grade_color": v5["grade_color"],
		"pillars": v5["pillars"],
		"penalties": v5["penalties"],
		"strengths": v5["strengths"],
		"improvements": v5["improvements"],
		"narrative": str(v5["narrative"]),
		"metrics": {
			"chapter": chap_i,
			"chapter_name": chap_name,
			"industrial_purpose_ok": ind_purp_ok,
			"anachronistic_obstacles": anach_list,
			"playable_tiles": playable_tiles,
			"distinct_routes": distinct_routes,
			"min_route_resistance": min_resist,
			"post_overseer_mech_resist": post_ov_mech_resist,
			"seal_locks": total_seal_locks,
			"distributed_seal_locks": distributed_seal_locks,
			"obstacle_kinds": ok_cnt,
			"double_duty_obs": double_duty_obs,
			"synergy_clusters": syn_tags,
			"archetypes": mon_archs.size(),
			"overseers": overseer_count,
			"overseer_hazards": ov_hazards,
			"dead_sector_ratio": dead_ratio,
			"zero_machine_objective_bypass": zero_machine_bypass_hit,
			"hero_scores": {"torvald": h_torv, "nyx": h_nyx, "vesper": h_vesp, "seraphina": h_sera},
			"obs_by_diff": [o1, o2, o3],
			"errors_all_diffs": err_all,
		},
	}
	var extra_m: Variant = v5.get("extra_metrics", {})
	if extra_m is Dictionary:
		var rep_m: Dictionary = report["metrics"] as Dictionary
		for ek in (extra_m as Dictionary).keys():
			rep_m[ek] = (extra_m as Dictionary)[ek]
	if include_spatial:
		report["spatial"] = _build_spatial_telemetry(
			mw, mh, pp, spawn_valid, walls, chasms, doors, surfaces, bridges,
			wall_hazards, chandeliers, obstacles, props, prop_by_kind,
			oil_sources, fire_sources, wet_sources, shock_sources,
			boulder_pts, pillar_pts, ramp_list, piston_or_sw, prism_target_props,
			patrol_pts_all, patrol_tile_set_all,
			bypass_path_arr, min_resist, distinct_paths_arr, dead_sector_rects
		)
	return report

static func _monster_roster_sig(mons: Array) -> String:
	var parts: Array[String] = []
	for m0 in mons:
		parts.append("%s:%s:%s" % [str(m0.get("archetype", "")), str(m0.get("pos", "")), "V" if bool(m0.get("is_overseer", false)) else "g"])
	parts.sort()
	return "|".join(PackedStringArray(parts))

static func format_score_report(rep: Dictionary) -> String:
	var lines: Array[String] = []
	var pt: int = int(rep.get("penalty_total", 0))
	var bt: int = int(rep.get("base_total", int(rep["total"])))
	var ver: String = str(rep.get("rubric_version", RUBRIC_VERSION))
	var sim_tag: String = " [SIM ✓]" if bool(rep.get("sim_verified", false)) else ""
	lines.append("=== MAP RUBRIC v%s SCORE: %d / 100  [%s — %s]%s  (Base %d, Penalties -%d) ===" % [ver, int(rep["total"]), str(rep["grade"]), str(rep["grade_title"]), sim_tag, bt, pt])
	lines.append("  Beauty & Layout: %d / %d" % [int(rep.get("beauty_layout_score", 0)), int(rep.get("beauty_layout_max", RubricV5Script.BEAUTY_LAYOUT_MAX))])
	var rep_met: Dictionary = rep.get("metrics", {}) as Dictionary
	if rep_met.has("empty_4x4_ratio"):
		lines.append("  Metrics: 4×4 dead %.0f%% · squads %d (%d mixed) · surf %.1f%% · decor %.1f/100t" % [
			float(rep_met.get("empty_4x4_ratio", 0.0)) * 100.0,
			int(rep_met.get("squad_count", 0)),
			int(rep_met.get("mixed_squad_count", 0)),
			float(rep_met.get("surface_pct", 0.0)) * 100.0,
			float(rep_met.get("decor_scar_per_100", 0.0)),
		])
	for p in rep.get("pillars", []):
		var grp_mark: String = "✦ " if str((p as Dictionary).get("group", "")) == "beauty" else "  "
		lines.append("  - %s%-30s %2d / %2d  (%s)" % [grp_mark, str(p["name"]), int(p["score"]), int(p["max"]), str(p["detail"])])
	if not (rep.get("penalties", []) as Array).is_empty():
		lines.append("ADVERSARIAL EXPLOIT PENALTIES:")
		for pen in rep["penalties"]:
			lines.append("  [!] %s" % str(pen["msg"]))
	lines.append("Summary: %s" % str(rep.get("narrative", "")))
	if not (rep.get("strengths", []) as Array).is_empty():
		lines.append("Strengths:")
		for st in rep["strengths"]:
			lines.append("  + %s" % str(st))
	if not (rep.get("improvements", []) as Array).is_empty():
		lines.append("Improvements:")
		for im in rep["improvements"]:
			lines.append("  * %s" % str(im))
	return "\n".join(PackedStringArray(lines))

