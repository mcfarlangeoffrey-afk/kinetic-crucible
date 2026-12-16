extends RefCounted
class_name DioramaLibrary

## Kinetic Crucible v2.2 — Handcrafted Hitman-Style 44x28 Multi-Room Subterranean Compound Engine
## Transforms every floor into an asymmetrical, interconnected multi-room subterranean fortress wing:
##   - Carved non-rectangular bedrock silhouettes with Iron Portcullis vistas into the wider fortress
##   - Arrival Gatehouse stairs (entry_pos), 3-5 closed Wood/Iron Doors for Hitman room-by-room stealth
##   - 3+ interconnected flanking routes (never soft-locked even if ALL Wooden Bridges collapse!)
##   - Destructible Wooden Bridges over deep Parallax Chasms, Hanging Chandeliers + Winch Anchors,
##     Directional Toppling Domino Pillars, Wall Water Grates & Oil Pipes, Pressure Plates, Boulders,
##     Flammable Carpet Runners, Battle Scars, Iron Floor Grates, Corner Clutter & Clerestory Light Shafts!
##   - 5-Layer "Random Fun" Remix Layer: Horizontal Mirroring, Authored Physics Sockets,
##     Crucible Conditions (Floor Mutators), Escort Squad Swaps, and Hitman Accident Challenges!

const CONDITIONS: Array[Dictionary] = [
	{"id": "CLEAR", "name": "Nominal Crucible", "icon": "⚙", "desc": "Standard foundry conditions — all machines primed."},
	{"id": "PRESSURIZED", "name": "Pressurized Aqueducts", "icon": "💧", "desc": "Leaking cisterns pre-flood lower drainage channels with conductive Water."},
	{"id": "OIL_SEEP", "name": "Leaking Oil Conduits", "icon": "🛢", "desc": "Fresh flammable Oil slicks coat key walkways & bridge approaches."},
	{"id": "VOLATILE_AIR", "name": "Methane Venting", "icon": "☢", "desc": "Drifting pockets of Explosive Gas hover above key choke points."},
	{"id": "RIME_DRAFT", "name": "Rime Draft", "icon": "❄", "desc": "Sub-zero drafts glaze stone walkways in zero-friction Ice."},
]

static func generate_diorama_floor(depth: int, rng: RandomNumberGenerator) -> Dictionary:
	# Cycle handcrafted Wing I compounds (Depths 1, 2, 3), remixing via Mirroring + Sockets + Conditions on Depth 4+!
	var idx: int = ((depth - 1) % 3) + 1
	var mirror_x: bool = (depth >= 4 and rng.randf() < 0.65)
	var cond: Dictionary = CONDITIONS[0]
	if depth >= 2:
		cond = CONDITIONS[1 + (rng.randi() % (CONDITIONS.size() - 1))]

	var raw: Dictionary
	match idx:
		1: raw = _build_cistern_overlook(depth, rng)
		2: raw = _build_smelting_gallery(depth, rng)
		_: raw = _build_crucible_spillway(depth, rng)

	if mirror_x:
		raw = _apply_mirror_x(raw)
		raw["diorama_title"] = "%s (Mirrored)" % str(raw.get("diorama_title", "Crucible Compound"))

	raw["crucible_condition"] = cond.duplicate(true)
	_apply_crucible_condition(raw, cond, rng)
	return raw

# ------------------------------------------------------------------------------
# ASCII Grid Parser Helper
# Legend:
#   # = SOLID_STONE wall   C = CRACKED_WALL        G = PORTCULLIS_GATE (outer vista)
#   2 = High Dais (z=2)    W = Fractured Weak Cliff Lip (z=2)
#   . = Main Floor (z=1)   0 = Sunken Basin (z=0)  X = Abyssal Chasm
#   B = Destructible Wooden Bridge over Chasm      ~ = Iron Floor Drain Grate (z=1)
#   r = Flammable Runner Carpet (z=1)
#   > < ^ v = Stone Ramp (downhill direction E/W/N/S)
#   d = Wood Door (closed) I = Iron Door (closed)
# ------------------------------------------------------------------------------

static func _parse_layout(rows: Array[String]) -> Dictionary:
	var map_h: int = rows.size()
	var map_w: int = rows[0].length()
	var walls: Dictionary = {}
	var chasms: Dictionary = {}
	var wooden_bridges: Dictionary = {}
	var doors: Dictionary = {}
	var elevation: Dictionary = {}
	var ramps: Dictionary = {}
	var weak_ledges: Dictionary = {}
	var surfaces: Dictionary = {}
	var liquid_volume: Dictionary = {}
	var dormant_fluids: Dictionary = {}
	var carpets: Dictionary = {}
	var floor_grates: Dictionary = {}
	var wall_hazards: Dictionary = {}
	var battle_scars: Dictionary = {}

	for y in range(map_h):
		var line: String = rows[y]
		for x in range(map_w):
			var ch: String = line.substr(x, 1) if x < line.length() else "#"
			var p := Vector2i(x, y)
			elevation[p] = 1
			match ch:
				"#":
					walls[p] = "SOLID_STONE"
				"C":
					walls[p] = "CRACKED_WALL"
				"G":
					walls[p] = "PORTCULLIS_GATE"
				"2":
					elevation[p] = 2
				"W":
					elevation[p] = 2
					weak_ledges[p] = true
				"0":
					elevation[p] = 0
				"X":
					chasms[p] = true
					elevation[p] = 0
				"B":
					wooden_bridges[p] = {"pos": p, "hp": 6, "max_hp": 6, "burning": 0, "collapsed": false, "node": null}
					elevation[p] = 1
				">":
					ramps[p] = Vector2i(1, 0)
					elevation[p] = 1
				"<":
					ramps[p] = Vector2i(-1, 0)
					elevation[p] = 1
				"v":
					ramps[p] = Vector2i(0, 1)
					elevation[p] = 1
				"^":
					ramps[p] = Vector2i(0, -1)
					elevation[p] = 1
				"d":
					doors[p] = {"pos": p, "material": "WOOD", "open": false, "barred": false, "node": null}
				"I":
					doors[p] = {"pos": p, "material": "IRON", "open": false, "barred": false, "node": null}
				"~":
					floor_grates[p] = {"steam": true}
					elevation[p] = 1
				"r":
					carpets[p] = true
					elevation[p] = 1

	return {
		"map_w": map_w,
		"map_h": map_h,
		"walls": walls,
		"chasms": chasms,
		"wooden_bridges": wooden_bridges,
		"chandeliers": [],
		"doors": doors,
		"elevation": elevation,
		"ramps": ramps,
		"weak_ledges": weak_ledges,
		"wall_hazards": wall_hazards,
		"surfaces": surfaces,
		"liquid_volume": liquid_volume,
		"dormant_fluids": dormant_fluids,
		"air_gases_init": {},
		"carpets": carpets,
		"floor_grates": floor_grates,
		"battle_scars": battle_scars,
		"floor_scars": [],
		"decor_props": [],
		"clerestory_spots": [],
		"entry_pos": Vector2i(-1, -1),
		"traps": [],
		"props": [],
		"monsters": [],
		"room_meta": [],
		"accident_challenges": [],
		"overseer_ids": [],
		"player_pos": Vector2i(4, 9),
		"stairs_pos": Vector2i(map_w - 4, int(map_h / 2)),
	}

# ------------------------------------------------------------------------------
# DIORAMA 1 (Depth 1) — "The Cistern Gatehouse & Aqueduct" (44x28)
# Carved asymmetrical subterranean fortress wing with 6 distinct rooms:
#   - West Arrival Gatehouse (z=2, ascending arrival stair, Ramp Boulder, Cracked Wall, Oak Door)
#   - North Guardhouse & Barracks (sealed behind 3 Oak Doors, crimson carpet, Barracks Sentry)
#   - North Domino Colonnade (Twin Domino Pillars + Water Grate overlook)
#   - Central Aqueduct Chasm & Chandelier Courtyard (Timber Bridge, Chandelier + Brazier, Foreman VIP)
#   - South Flooded Pump-Gallery (Sunken z=0 Basin, Iron Floor Grates, Anvil + Prism, Flame Jet, Oil Pipe)
#   - East Vaulted Lockhouse (behind Iron & Oak Doors, Carpeted Exit Stairs, Vault Guard & Shrine)
# ------------------------------------------------------------------------------

static func _build_cistern_overlook(depth: int, rng: RandomNumberGenerator) -> Dictionary:
	var rows: Array[String] = [
		"############################################", # 00
		"############################################", # 01
		"##################G#########################", # 02 (G at 18,2 -> Barracks)
		"###########...............##################", # 03 (Barracks x=11..25, y=3..8)
		"###########..rrrrrrrrrrr..######G###########", # 04 (G at 32,4 -> East Alcove; Water Grate at 29,4)
		"#####G#####...............#.......##########", # 05 (G at 5,5 -> Gatehouse; East Alcove x=27..33)
		"##22222222#...............d.......####G#####", # 06 (Oak Door d 26,6; G at 38,6 -> Lockhouse)
		"##22222222d...............#.......#.......##", # 07 (Oak Door d 10,7; Lockhouse x=35..41, y=7..20)
		"##22222222#...............#.......#.......##", # 08
		"##22222222##########d######.......d.......##", # 09 (Oak Doors d 20,9 & 34,9)
		"##22222222C.......................#.......##", # 10 (Cracked Wall C 10,10; North Domino Colonnade)
		"##22222222#.......................#.......##", # 11
		"##22222222#....XXX................#.......##", # 12 (Central Aqueduct Chasm x=15..17, y=12..21)
		"##22222222#....XXX................#.......##", # 13
		"##2222222>.....BBB................I..rrrr.##", # 14 (Ramp > 9,14; Bridge BBB 15..17; Iron Door I 34,14)
		"##22222222#....BBB................#..rrrr.##", # 15 (Bridge BBB 15..17; Lockhouse Carpet)
		"##22222222#....XXX................#.......##", # 16
		"##22W2v2W2#....XXX.......0000000..#.......##", # 17 (Ramp v 6,17; Weak Ledges W 4,17 & 8,17; Sunken Basin z=0 x=25..31, y=17..21)
		"##....~...#....XXX.......0000000..#.......##", # 18 (Floor Grate ~ 6,18)
		"##........#....XXX.......0000000..#.......##", # 19
		"##........#....XXX.......0000000..#.......##", # 20
		"######....~....XXX.......0000000..##########", # 21 (SW/SE bedrock cutouts; Floor Grate ~ 10,21)
		"######............................##########", # 22 (South Pump-Gallery solid bypass y=22..24)
		"######.........~.........~........##########", # 23 (Floor Grates ~ 15,23 & 25,23)
		"#########.........................##########", # 24 (Stepped SW bedrock cutout)
		"############################################", # 25 (Oil Pipe 20,25; Flame Jet nozzle 16,25)
		"############################################", # 26
		"############################################", # 27
	]
	var g: Dictionary = _parse_layout(rows)
	g["diorama_id"] = "cistern_overlook"
	g["diorama_title"] = "The Cistern Gatehouse & Aqueduct"
	g["abyss_glow_override"] = Color(0.08, 0.38, 0.48, 1.0)
	g["entry_pos"] = Vector2i(4, 6)
	g["player_pos"] = Vector2i(4, 9)
	g["stairs_pos"] = Vector2i(40, 14)
	g["room_meta"] = [
		{"name": "West Arrival Gatehouse", "rect": Rect2i(2, 6, 8, 12)},
		{"name": "North Guardhouse & Barracks", "rect": Rect2i(11, 3, 15, 6)},
		{"name": "North Domino Colonnade", "rect": Rect2i(11, 10, 23, 3)},
		{"name": "Central Aqueduct & Courtyard", "rect": Rect2i(11, 13, 23, 7)},
		{"name": "South Flooded Pump-Gallery", "rect": Rect2i(6, 20, 28, 5)},
		{"name": "East Vaulted Lockhouse", "rect": Rect2i(35, 7, 7, 14)},
	]

	# Sunken Cistern Basin drainage grate overlay
	g["floor_grates"][Vector2i(29, 19)] = {"steam": false}

	# Wall Water Grate (North of East Alcove) & Seeping Oil Pipe (South Pump-Gallery wall)
	var wg_p := Vector2i(29, 4)
	g["walls"][wg_p] = "WATER_GRATE"
	g["wall_hazards"][wg_p] = {"pos": wg_p, "kind": "WATER_GRATE", "ruptured": false, "flow_dir": Vector2i(0, 1)}
	var op_p := Vector2i(20, 25)
	g["walls"][op_p] = "OIL_PIPE"
	g["wall_hazards"][op_p] = {"pos": op_p, "kind": "OIL_PIPE", "ruptured": false, "flow_dir": Vector2i(0, -1)}

	# Pre-placed storytelling puddles (dormant water shimmer in sunken cistern & oil seepage beside pipe)
	for bp in [Vector2i(27, 19), Vector2i(28, 19), Vector2i(29, 19), Vector2i(28, 20)]:
		g["surfaces"][bp] = "WET"
		g["liquid_volume"][bp] = 2
	g["surfaces"][Vector2i(20, 24)] = "OIL"
	g["liquid_volume"][Vector2i(20, 24)] = 2

	# Hanging Iron Chandelier over the Central Courtyard (winch reachable from flank or snipeable!)
	g["chandeliers"].append({
		"id": "chan_d1_1",
		"pos": Vector2i(24, 15),
		"winch_pos": Vector2i(20, 13),
		"dropped": false,
		"node": null,
	})

	# Interactive Physics Props + Authored Sockets!
	var props: Array = g["props"]
	# Gatehouse Rolling Boulder primed right behind Stone Ramp (>) aimed straight across the Wooden Bridge!
	props.append(DungeonGen._make_boulder("d1_boulder_ramp", Vector2i(7, 14)))
	# Gatehouse Oil Cask (kick through Cracked Wall or down ramp!)
	props.append(DungeonGen._make_oil_cask("d1_cask_balcony", Vector2i(8, 10)))
	# Two Directional Toppling Domino Pillars lining the North Colonnade (chains straight into Colonnade Sentry!)
	props.append(DungeonGen._make_pillar("d1_pillar_1", Vector2i(15, 11)))
	props.append(DungeonGen._make_pillar("d1_pillar_2", Vector2i(18, 11)))
	# Courtyard Brazier right beside the Chandelier drop zone (Foreman pauses here to warm his hands!)
	props.append(DungeonGen._make_brazier("d1_braz_court", "Courtyard Brazier", Vector2i(25, 15)))
	props.append(DungeonGen._make_oil_cask("d1_cask_court", Vector2i(23, 12)))
	# Barracks Hearth Brazier inside North Guardhouse
	props.append(DungeonGen._make_brazier("d1_braz_barracks", "Barracks Hearth", Vector2i(23, 6)))
	# Conduit Socket in the Sunken Basin (Iron Anvil + Prism for 360° Arc Conduit!)
	props.append(DungeonGen._make_anvil("d1_anvil_basin", Vector2i(28, 19)))
	props.append(DungeonGen._make_prism("d1_prism_1", Vector2i(22, 19)))
	# Gatehouse & Lockhouse Braziers for rich chiaroscuro framing
	props.append(DungeonGen._make_brazier("d1_braz_entry", "Gatehouse Brazier", Vector2i(3, 14)))
	props.append(DungeonGen._make_brazier("d1_braz_exit", "Lockhouse Brazier", Vector2i(39, 11)))
	# Bonus Oil Cask near South Pump-Gallery approach
	props.append(DungeonGen._make_oil_cask("d1_cask_south", Vector2i(12, 22)))
	# Socket variation: Shrine placement + optional Explosive Gas pocket
	if rng.randf() < 0.5:
		props.append(DungeonGen._make_shrine("d1_shrine", Vector2i(38, 19)))
	else:
		g["air_gases_init"][Vector2i(21, 22)] = 6
		props.append(DungeonGen._make_shrine("d1_shrine", Vector2i(32, 6)))

	# Pressure Plate on South Pump-Gallery triggering a Wall Flame Jet!
	g["traps"].append(DungeonGen._make_pressure_plate(Vector2i(16, 23), Vector2i(16, 25), Vector2i(0, -1), "WALL_FLAME_JET"))

	# Diegetic Storytelling Battle Scars (visual clues hinting at traps, domino paths & hazards!)
	g["floor_scars"] = [
		{"pos": Vector2i(16, 22), "kind": "SCORCH"},
		{"pos": Vector2i(20, 23), "kind": "BONES"},
		{"pos": Vector2i(24, 16), "kind": "SCORCH"},
		{"pos": Vector2i(19, 11), "kind": "RUBBLE"},
		{"pos": Vector2i(11, 10), "kind": "RUBBLE"},
	]

	# Lived-In Non-Blocking Corner Clutter Props (ground each room in real-world function!)
	g["decor_props"] = [
		{"pos": Vector2i(2, 6), "kind": "CRATE_STACK", "offset": Vector2(-6.0, 12.0)},
		{"pos": Vector2i(12, 3), "kind": "WEAPON_RACK", "offset": Vector2(-6.0, 2.0)},
		{"pos": Vector2i(24, 3), "kind": "CRATE_STACK", "offset": Vector2(8.0, 2.0)},
		{"pos": Vector2i(27, 5), "kind": "SUPPLY_BARRELS", "offset": Vector2(-8.0, 2.0)},
		{"pos": Vector2i(7, 23), "kind": "SUPPLY_BARRELS", "offset": Vector2(-8.0, 6.0)},
		{"pos": Vector2i(40, 8), "kind": "WEAPON_RACK", "offset": Vector2(6.0, 2.0)},
	]

	# Overhead Cathedral Clerestory Light Shafts
	g["clerestory_spots"] = [
		{"pos": Vector2i(4, 8), "color": Color(0.84, 0.90, 1.0, 0.25)},
		{"pos": Vector2i(18, 5), "color": Color(0.82, 0.88, 0.98, 0.22)},
		{"pos": Vector2i(24, 15), "color": Color(0.95, 0.88, 0.72, 0.24)},
		{"pos": Vector2i(28, 19), "color": Color(0.72, 0.90, 1.0, 0.22)},
	]

	# Clockwork Patrol Monsters (ALL start UNWARY — cleanly distributed across distinct rooms!)
	var monsters: Array = g["monsters"]
	# VIP OVERSEER: Aqueduct Foreman patrols straight across the Timber Bridge & warms hands under the Chandelier!
	var foreman: Dictionary = DungeonGen._make_monster("d1_overseer_foreman", "Aqueduct Foreman", "SHIELD_WARDEN", Vector2i(24, 15), 22 + depth * 2, 5, 3)
	foreman["is_overseer"] = true
	foreman["patrol_pts"] = [Vector2i(24, 15), Vector2i(19, 14), Vector2i(12, 14), Vector2i(12, 15), Vector2i(19, 15)]
	monsters.append(foreman)
	g["overseer_ids"].append(foreman["id"])

	# Sealed North Guardhouse Barracks Sentry (behind closed Oak Doors — Hitman infiltration!)
	var b_guard: Dictionary = DungeonGen._make_monster("d1_barracks_guard", "Barracks Sentry", "GOBLIN", Vector2i(14, 6), 11 + depth, 4, 1)
	b_guard["patrol_pts"] = [Vector2i(14, 6), Vector2i(22, 6), Vector2i(22, 4), Vector2i(14, 4)]
	monsters.append(b_guard)

	# North Colonnade Guard (right in the Domino Pillar collapse lane!)
	var north_arch: String = "POWDER_BEARER" if (depth >= 2 or rng.randf() < 0.55) else "GOBLIN"
	var north_nm: String = "Sapper Runner" if north_arch == "POWDER_BEARER" else "Colonnade Sentry"
	var g_north: Dictionary = DungeonGen._make_monster("d1_north_guard", north_nm, north_arch, Vector2i(21, 11), 12 + depth, 4, 1)
	g_north["patrol_pts"] = [Vector2i(21, 11), Vector2i(28, 11), Vector2i(28, 10), Vector2i(21, 10)]
	monsters.append(g_north)

	# Cistern Marksman patrolling East Courtyard overlooking the Chandelier Winch
	var mk1: Dictionary = DungeonGen._make_monster("d1_marksman", "Cistern Marksman", "MARKSMAN", Vector2i(30, 12), 12 + depth, 5, 1)
	mk1["patrol_pts"] = [Vector2i(30, 12), Vector2i(30, 15), Vector2i(28, 15), Vector2i(28, 12)]
	monsters.append(mk1)

	# South Sunken Basin Guard (prime target for Flooded Anvil or Pressure-Plate Flame Jet!)
	var g_south: Dictionary = DungeonGen._make_monster("d1_south_guard", "Basin Skirmisher", "GOBLIN", Vector2i(19, 22), 11 + depth, 4, 1)
	g_south["patrol_pts"] = [Vector2i(19, 22), Vector2i(26, 22), Vector2i(26, 24), Vector2i(19, 24)]
	monsters.append(g_south)

	# East Vaulted Lockhouse Guard (sealed behind Iron & Oak Doors!)
	var g_vault: Dictionary = DungeonGen._make_monster("d1_vault_guard", "Lockhouse Guard", "GOBLIN", Vector2i(36, 11), 11 + depth, 4, 1)
	g_vault["patrol_pts"] = [Vector2i(36, 11), Vector2i(36, 17), Vector2i(38, 17), Vector2i(38, 11)]
	monsters.append(g_vault)

	g["accident_challenges"] = [
		{"id": "bridge_kill", "title": "🌉 Timber!", "desc": "Drop a foe through a Destructible Wooden Bridge", "reward_slag": 50, "done": false},
		{"id": "chandelier_kill", "title": "🕯 Lights Out", "desc": "Crush a foe with a Hanging Chandelier", "reward_slag": 50, "done": false},
	]
	return g

# ------------------------------------------------------------------------------
# DIORAMA 2 (Depth 2) — "The Smelting Works & Crucible Hall" (44x28)
# Stepped subterranean industrial foundry with glowing molten chasm depths:
#   - NW Foreman's Catwalk (z=2 arrival stairs, Ramp Boulder, Cracked Wall, Oak Door)
#   - North Supervisor's Office (sealed Oak Doors, carpet runner, Foundry Guard)
#   - South Slag Annex (Iron & Oak Doors, Ore Carts, Oil Cache, Leyline Shrine)
#   - Twin Foundry Bridges over Molten Abyss + Lower Furnace Bypass (zero soft-locks!)
#   - East Casting Hall (2 Chandeliers, 2 Domino Pillars, Oil Pipe, Water Grate, Anvil + Prism, 2 Overseers)
#   - East Crucible Exit Vault (behind Iron Door, carpeted exit approach)
# ------------------------------------------------------------------------------

static func _build_smelting_gallery(depth: int, rng: RandomNumberGenerator) -> Dictionary:
	var rows: Array[String] = [
		"############################################", # 00
		"############################################", # 01
		"##################G#########################", # 02 (G at 18,2 -> Supervisor's Office)
		"######G######...........####################", # 03 (G at 6,3 -> Catwalk; Office x=13..23, y=3..6)
		"##2222222222#..rrrrrrr..####################", # 04 (Catwalk z=2 x=2..11, y=4..10; Office Carpet)
		"##2222222222d...........########G###########", # 05 (Oak Door d 12,5; G at 32,5; Oil Pipe at 28,5)
		"##2222222222#...........#..........#########", # 06 (East Casting North Bay x=25..34)
		"##2222222222######d######..........#########", # 07 (Oak Door d 18,7)
		"##2222222222C......................####G####", # 08 (Cracked Wall C 12,8 -> Open North Terrace; G at 39,8 -> Exit Vault)
		"##222222222>.....BBB...............#......##", # 09 (Ramp > 11,9; North Bridge BBB 17..19 aligned with Boulder; Vault x=36..41)
		"##2222v2222W#....BBB...............#......##", # 10 (Ramp v 6,10; Weak Ledge W 11,10; North Bridge BBB)
		"##....~.....#....XXX...............#......##", # 11 (Floor Grate ~ 6,11)
		"##..........#....XXX...............#......##", # 12
		"##...............XXX...............#......##", # 13 (Open archway West Yard -> Central Foundry)
		"##....0000.......XXX.......00000...I..rrr.##", # 14 (West & East Quench Troughs; Iron Door I 35,14; Carpet)
		"##....0000.......XXX.......00000...#..rrr.##", # 15 (Anvil 29,15; Prism 23,15; Stairs 40,14)
		"##....0000.......XXX.......00000...#......##", # 16
		"#####d#######....BBB...............#......##", # 17 (Oak Door d 5,17 -> Slag Annex; South Bridge BBB)
		"###.........#....XXX...............#......##", # 18 (South Slag Annex x=3..11, y=18..23)
		"###..~......#....XXX...............#......##", # 19 (Floor Grate ~ 5,19)
		"###.........I....XXX...............#########", # 20 (Iron Door I 12,20; SE bedrock cutout x=35..43, y=20..27)
		"###.........#.....~........~.......#########", # 21 (Floor Grates ~ 18,21 & 27,21)
		"###.........#......................#########", # 22 (Lower Furnace Bypass y=21..24)
		"###.........#......................#########", # 23 (Pressure Plate 19,23)
		"#############......................#########", # 24 (SW bedrock cutout)
		"############################################", # 25 (Water Grate 29,25; Gale Vent nozzle 19,25)
		"############################################", # 26
		"############################################", # 27
	]
	var g: Dictionary = _parse_layout(rows)
	g["diorama_id"] = "smelting_gallery"
	g["diorama_title"] = "The Smelting Works & Crucible Hall"
	g["abyss_glow_override"] = Color(0.76, 0.25, 0.06, 1.0)
	g["entry_pos"] = Vector2i(4, 4)
	g["player_pos"] = Vector2i(4, 7)
	g["stairs_pos"] = Vector2i(40, 14)
	g["room_meta"] = [
		{"name": "Foreman's Smelting Catwalk", "rect": Rect2i(2, 4, 10, 7)},
		{"name": "North Supervisor's Office", "rect": Rect2i(13, 3, 11, 4)},
		{"name": "South Slag Annex", "rect": Rect2i(3, 18, 9, 6)},
		{"name": "Twin Foundry Bridges", "rect": Rect2i(13, 8, 9, 13)},
		{"name": "East Casting Hall", "rect": Rect2i(22, 6, 13, 18)},
		{"name": "Crucible Furnace Exit", "rect": Rect2i(36, 9, 6, 11)},
	]

	var op1 := Vector2i(28, 5)
	g["walls"][op1] = "OIL_PIPE"
	g["wall_hazards"][op1] = {"pos": op1, "kind": "OIL_PIPE", "ruptured": false, "flow_dir": Vector2i(0, 1)}
	var wg1 := Vector2i(29, 25)
	g["walls"][wg1] = "WATER_GRATE"
	g["wall_hazards"][wg1] = {"pos": wg1, "kind": "WATER_GRATE", "ruptured": false, "flow_dir": Vector2i(0, -1)}

	for p_oil in [Vector2i(26, 9), Vector2i(27, 9), Vector2i(28, 9)]:
		g["surfaces"][p_oil] = "OIL"
		g["liquid_volume"][p_oil] = 2
	for p_wet in [Vector2i(28, 15), Vector2i(29, 15), Vector2i(30, 15)]:
		g["surfaces"][p_wet] = "WET"
		g["liquid_volume"][p_wet] = 3
	g["air_gases_init"][Vector2i(29, 9)] = 7

	g["chandeliers"].append({"id": "chan_d2_n", "pos": Vector2i(27, 10), "winch_pos": Vector2i(23, 8), "dropped": false, "node": null})
	g["chandeliers"].append({"id": "chan_d2_s", "pos": Vector2i(27, 19), "winch_pos": Vector2i(23, 21), "dropped": false, "node": null})

	var props: Array = g["props"]
	props.append(DungeonGen._make_boulder("d2_boulder_cat", Vector2i(9, 9)))
	props.append(DungeonGen._make_pillar("d2_pil_1", Vector2i(24, 13)))
	props.append(DungeonGen._make_pillar("d2_pil_2", Vector2i(27, 13)))
	props.append(DungeonGen._make_oil_cask("d2_cask_1", Vector2i(15, 8)))
	props.append(DungeonGen._make_oil_cask("d2_cask_2", Vector2i(25, 19)))
	props.append(DungeonGen._make_oil_cask("d2_cask_annex", Vector2i(9, 20)))
	props.append(DungeonGen._make_brazier("d2_braz_1", "Smelting Brazier", Vector2i(28, 10)))
	props.append(DungeonGen._make_brazier("d2_braz_2", "Casting Brazier", Vector2i(28, 19)))
	props.append(DungeonGen._make_brazier("d2_braz_yard", "Slag Yard Brazier", Vector2i(11, 14)))
	props.append(DungeonGen._make_brazier("d2_braz_exit", "Furnace Brazier", Vector2i(39, 11)))
	props.append(DungeonGen._make_anvil("d2_anvil", Vector2i(29, 15)))
	props.append(DungeonGen._make_prism("d2_prism_1", Vector2i(23, 15)))
	props.append(DungeonGen._make_shrine("d2_shrine", Vector2i(5, 22)))

	g["traps"].append(DungeonGen._make_pressure_plate(Vector2i(19, 23), Vector2i(19, 25), Vector2i(0, -1), "WALL_GALE_VENT"))

	g["floor_scars"] = [
		{"pos": Vector2i(28, 7), "kind": "SCORCH"},
		{"pos": Vector2i(26, 11), "kind": "BONES"},
		{"pos": Vector2i(19, 22), "kind": "RUBBLE"},
		{"pos": Vector2i(25, 13), "kind": "RUBBLE"},
		{"pos": Vector2i(28, 20), "kind": "SCORCH"},
	]

	g["decor_props"] = [
		{"pos": Vector2i(14, 3), "kind": "CRATE_STACK", "offset": Vector2(-8.0, 2.0)},
		{"pos": Vector2i(22, 3), "kind": "WEAPON_RACK", "offset": Vector2(7.0, 2.0)},
		{"pos": Vector2i(4, 18), "kind": "ORE_CART", "offset": Vector2(-6.0, 2.0)},
		{"pos": Vector2i(10, 23), "kind": "SUPPLY_BARRELS", "offset": Vector2(6.0, 6.0)},
		{"pos": Vector2i(33, 6), "kind": "ORE_CART", "offset": Vector2(6.0, 2.0)},
		{"pos": Vector2i(37, 18), "kind": "CRATE_STACK", "offset": Vector2(-6.0, 7.0)},
	]

	g["clerestory_spots"] = [
		{"pos": Vector2i(4, 6), "color": Color(1.0, 0.78, 0.50, 0.24)},
		{"pos": Vector2i(27, 10), "color": Color(1.0, 0.72, 0.42, 0.26)},
		{"pos": Vector2i(29, 15), "color": Color(0.95, 0.74, 0.48, 0.22)},
		{"pos": Vector2i(27, 19), "color": Color(1.0, 0.68, 0.38, 0.24)},
	]

	var monsters: Array = g["monsters"]
	var captain: Dictionary = DungeonGen._make_monster("d2_overseer_brute", "Smelting Captain", "FOUNDRY_BRUTE", Vector2i(27, 10), 28 + depth * 3, 6, 3)
	captain["is_overseer"] = true
	captain["patrol_pts"] = [Vector2i(27, 10), Vector2i(21, 10), Vector2i(14, 10), Vector2i(21, 10)]
	monsters.append(captain)
	g["overseer_ids"].append(captain["id"])

	var zealot: Dictionary = DungeonGen._make_monster("d2_overseer_zealot", "Pyre Inquisitor", "ARC_ZEALOT", Vector2i(27, 19), 16 + depth * 2, 5, 1)
	zealot["is_overseer"] = true
	zealot["patrol_pts"] = [Vector2i(27, 19), Vector2i(27, 22), Vector2i(31, 22), Vector2i(31, 19)]
	monsters.append(zealot)
	g["overseer_ids"].append(zealot["id"])

	var clerk: Dictionary = DungeonGen._make_monster("d2_office_clerk", "Supervisor Guard", "GOBLIN", Vector2i(15, 5), 12 + depth, 4, 1)
	clerk["patrol_pts"] = [Vector2i(15, 5), Vector2i(21, 5), Vector2i(21, 3), Vector2i(15, 3)]
	monsters.append(clerk)

	var sapper: Dictionary = DungeonGen._make_monster("d2_sapper", "Foundry Sapper", "POWDER_BEARER", Vector2i(21, 17), 13 + depth, 4, 1)
	sapper["patrol_pts"] = [Vector2i(21, 17), Vector2i(14, 17), Vector2i(14, 22), Vector2i(21, 22)]
	monsters.append(sapper)

	var marks: Dictionary = DungeonGen._make_monster("d2_marks", "Gallery Marksman", "MARKSMAN", Vector2i(33, 10), 13 + depth, 5, 1)
	marks["patrol_pts"] = [Vector2i(33, 10), Vector2i(33, 17), Vector2i(32, 17), Vector2i(32, 10)]
	monsters.append(marks)

	g["accident_challenges"] = [
		{"id": "clean_overseer", "title": "☠ Clean Accident", "desc": "Eliminate an Overseer with zero weapon hits", "reward_slag": 65, "done": false},
		{"id": "domino_kill", "title": "🏛 Domino Effect", "desc": "Crush a foe with a Toppling Domino Pillar", "reward_slag": 50, "done": false},
	]
	if rng.randf() < 0.45:
		g["surfaces"][Vector2i(15, 15)] = "OIL"
		g["liquid_volume"][Vector2i(15, 15)] = 2
	return g

# ------------------------------------------------------------------------------
# DIORAMA 3 (Depth 3) — "The Sunken Spillway Cathedral" (44x28 Wing I Boss Compound)
# Cross-shaped subterranean cathedral-dam with NW/SW Siege Ramps, vaulted North & South
# Side-Aisles behind Oak Doors, Twin Abyssal Spillways & Bridges, monumental Central Sunken
# Nave housing The Crucible Warden (2x2 Boss), 2 Chandeliers, 4 Domino Pillars, 2 Prisms,
# Conductive Font Anvil, & Carpeted Eastern Apse Exit Vault behind an Iron Door!
# ------------------------------------------------------------------------------

static func _build_crucible_spillway(depth: int, _rng: RandomNumberGenerator) -> Dictionary:
	var rows: Array[String] = [
		"############################################", # 00
		"############################################", # 01
		"#################G#######G##################", # 02 (G 17,2 & 25,2; Water Grate 21,2)
		"##########.......................###########", # 03 (North Side-Aisle x=10..32, y=3..5)
		"##########..rrrrrrrrrrrrrrrrrrr..###########", # 04 (North Carpet)
		"##########.......................###########", # 05
		"##########d##########d##########d###########", # 06 (Oak Doors d 10,6 / 21,6 / 32,6)
		"#####G####..##................##..####G#####", # 07 (G 5,7 & 38,7; West Walk 10..11, Nave 14..29, East Walk 32..33)
		"##222222>...XX................XX..#.......##", # 08 (NW Siege Ramp > 8,8; Spillways 12..13 & 30..31; Apse x=35..41)
		"##2222222#..XX................XX..#.......##", # 09 (West Cloister z=2 x=2..8)
		"##222222W...XX................XX..#.......##", # 10 (Weak Ledge W 8,10 overlooking West Walk)
		"##2222222#..BB....0000000.....BB..#.......##", # 11 (Twin North Bridges BB; Sunken Font z=0 x=18..24, y=11..16)
		"##2222222#..XX....0000000.....XX..#.......##", # 12
		"##222222>d..XX....0000000.....XX..I..rrrr.##", # 13 (Cloister Ramp > 8,13 + Oak Door d 9,13; Iron Door I 34,13; Apse Carpet)
		"##2222222#..XX....0000000.....XX..#..rrrr.##", # 14 (Stairs 40,13)
		"##2222222#..XX....0000000.....XX..#.......##", # 15
		"##2222222#..BB....0000000.....BB..#.......##", # 16 (Twin South Bridges BB)
		"##222222W...XX................XX..#.......##", # 17 (Weak Ledge W 8,17 overlooking West Walk)
		"##2222222#..XX................XX..#.......##", # 18
		"##222222>...XX................XX..#.......##", # 19 (SW Siege Ramp > 8,19)
		"##########..##................##..##########", # 20 (Cathedral stepped south corners)
		"##########d##########d##########d###########", # 21 (Oak Doors d 10,21 / 21,21 / 32,21)
		"##########.......................###########", # 22 (South Side-Aisle x=10..32, y=22..24)
		"##########..~........~........~..###########", # 23 (Floor Grates ~ 12,23 / 21,23 / 30,23)
		"##########.......................###########", # 24
		"############################################", # 25 (Oil Pipe 21,25; Flame Jet nozzle 16,25)
		"############################################", # 26
		"############################################", # 27
	]
	var g: Dictionary = _parse_layout(rows)
	g["diorama_id"] = "crucible_spillway"
	g["diorama_title"] = "The Sunken Spillway Cathedral"
	g["abyss_glow_override"] = Color(0.14, 0.36, 0.52, 1.0)
	g["entry_pos"] = Vector2i(3, 8)
	g["player_pos"] = Vector2i(5, 13)
	g["stairs_pos"] = Vector2i(40, 13)
	g["room_meta"] = [
		{"name": "West Arrival Cloister", "rect": Rect2i(2, 8, 7, 12)},
		{"name": "North Cathedral Side-Aisle", "rect": Rect2i(10, 3, 23, 3)},
		{"name": "South Undercroft Side-Aisle", "rect": Rect2i(10, 22, 23, 3)},
		{"name": "Warden's Sunken Nave", "rect": Rect2i(14, 7, 16, 14)},
		{"name": "Eastern Apse Sanctuary", "rect": Rect2i(35, 8, 7, 12)},
	]

	g["floor_grates"][Vector2i(19, 13)] = {"steam": false}

	var wg_n := Vector2i(21, 2)
	g["walls"][wg_n] = "WATER_GRATE"
	g["wall_hazards"][wg_n] = {"pos": wg_n, "kind": "WATER_GRATE", "ruptured": false, "flow_dir": Vector2i(0, 1)}
	var op_s := Vector2i(21, 25)
	g["walls"][op_s] = "OIL_PIPE"
	g["wall_hazards"][op_s] = {"pos": op_s, "kind": "OIL_PIPE", "ruptured": false, "flow_dir": Vector2i(0, -1)}

	for p_w in [Vector2i(20, 13), Vector2i(21, 13), Vector2i(22, 13), Vector2i(21, 14)]:
		g["surfaces"][p_w] = "WET"
		g["liquid_volume"][p_w] = 3

	g["chandeliers"].append({"id": "chan_d3_n", "pos": Vector2i(21, 10), "winch_pos": Vector2i(17, 8), "dropped": false, "node": null})
	g["chandeliers"].append({"id": "chan_d3_s", "pos": Vector2i(21, 17), "winch_pos": Vector2i(26, 19), "dropped": false, "node": null})

	var props: Array = g["props"]
	props.append(DungeonGen._make_boulder("d3_boulder_nw", Vector2i(6, 8)))
	props.append(DungeonGen._make_boulder("d3_boulder_sw", Vector2i(6, 19)))
	props.append(DungeonGen._make_pillar("d3_pil_1", Vector2i(16, 10)))
	props.append(DungeonGen._make_pillar("d3_pil_2", Vector2i(16, 17)))
	props.append(DungeonGen._make_pillar("d3_pil_3", Vector2i(25, 10)))
	props.append(DungeonGen._make_pillar("d3_pil_4", Vector2i(25, 17)))
	props.append(DungeonGen._make_oil_cask("d3_cask_1", Vector2i(15, 12)))
	props.append(DungeonGen._make_oil_cask("d3_cask_2", Vector2i(29, 10)))
	props.append(DungeonGen._make_brazier("d3_braz_1", "Nave Brazier", Vector2i(15, 14)))
	props.append(DungeonGen._make_brazier("d3_braz_2", "Nave Brazier", Vector2i(29, 14)))
	props.append(DungeonGen._make_brazier("d3_braz_cloister", "Cloister Brazier", Vector2i(3, 10)))
	props.append(DungeonGen._make_brazier("d3_braz_apse", "Apse Brazier", Vector2i(39, 16)))
	props.append(DungeonGen._make_anvil("d3_anvil", Vector2i(21, 13)))
	props.append(DungeonGen._make_prism("d3_prism_1", Vector2i(17, 13)))
	props.append(DungeonGen._make_prism("d3_prism_2", Vector2i(25, 13)))
	props.append(DungeonGen._make_shrine("d3_shrine", Vector2i(39, 9)))

	g["traps"].append(DungeonGen._make_pressure_plate(Vector2i(16, 23), Vector2i(16, 25), Vector2i(0, -1), "WALL_FLAME_JET"))

	g["floor_scars"] = [
		{"pos": Vector2i(21, 11), "kind": "SCORCH"},
		{"pos": Vector2i(21, 16), "kind": "SCORCH"},
		{"pos": Vector2i(17, 10), "kind": "RUBBLE"},
		{"pos": Vector2i(26, 17), "kind": "RUBBLE"},
		{"pos": Vector2i(16, 22), "kind": "BONES"},
	]

	g["decor_props"] = [
		{"pos": Vector2i(2, 18), "kind": "CRATE_STACK", "offset": Vector2(-6.0, 8.0)},
		{"pos": Vector2i(11, 3), "kind": "WEAPON_RACK", "offset": Vector2(-7.0, 2.0)},
		{"pos": Vector2i(31, 3), "kind": "WEAPON_RACK", "offset": Vector2(7.0, 2.0)},
		{"pos": Vector2i(11, 24), "kind": "SUPPLY_BARRELS", "offset": Vector2(-7.0, 8.0)},
		{"pos": Vector2i(31, 24), "kind": "CRATE_STACK", "offset": Vector2(7.0, 8.0)},
		{"pos": Vector2i(40, 18), "kind": "SUPPLY_BARRELS", "offset": Vector2(7.0, 8.0)},
	]

	g["clerestory_spots"] = [
		{"pos": Vector2i(4, 13), "color": Color(0.86, 0.92, 1.0, 0.25)},
		{"pos": Vector2i(21, 10), "color": Color(0.88, 0.94, 1.0, 0.28)},
		{"pos": Vector2i(21, 17), "color": Color(0.88, 0.94, 1.0, 0.28)},
		{"pos": Vector2i(39, 13), "color": Color(1.0, 0.90, 0.56, 0.28)},
	]

	var monsters: Array = g["monsters"]
	var boss := {
		"id": "d3_boss_warden",
		"kind": "MONSTER",
		"archetype": "BOSS",
		"name": "The Crucible Warden",
		"pos": Vector2i(20, 9),
		"size_tiles": 2,
		"hp": 64 + depth * 6,
		"max_hp": 64 + depth * 6,
		"atk": 7,
		"eva": 2,
		"armor": 3,
		"xp": 160,
		"alert": "UNWARY",
		"is_overseer": true,
		"poise_armor": true,
		"heavy_mass": true,
		"metal_conductor": true,
		"light_color": Color("#f97316"),
		"light_energy": 1.6,
		"light_scale": 3.0,
		"role_icon": "👑",
		"role_desc": "Wing Boss — Crush with Chandeliers, Domino Pillars, Boulders, or Flooded Anvil Conduction!",
		"patrol_pts": [Vector2i(20, 9), Vector2i(18, 9), Vector2i(18, 17), Vector2i(22, 17), Vector2i(22, 9)],
		"intent": {},
	}
	monsters.append(boss)
	g["overseer_ids"].append(boss["id"])

	var n_guard: Dictionary = DungeonGen._make_monster("d3_north_guard", "Cloister Sentry", "GOBLIN", Vector2i(14, 5), 13 + depth, 4, 1)
	n_guard["patrol_pts"] = [Vector2i(14, 5), Vector2i(28, 5), Vector2i(28, 3), Vector2i(14, 3)]
	monsters.append(n_guard)

	var mk_e: Dictionary = DungeonGen._make_monster("d3_mk_e", "Nave Marksman", "MARKSMAN", Vector2i(27, 9), 14, 5, 1)
	mk_e["patrol_pts"] = [Vector2i(27, 9), Vector2i(27, 18), Vector2i(26, 18), Vector2i(26, 9)]
	monsters.append(mk_e)

	var sap_s: Dictionary = DungeonGen._make_monster("d3_sap_s", "Crucible Sapper", "POWDER_BEARER", Vector2i(14, 22), 14, 4, 1)
	sap_s["patrol_pts"] = [Vector2i(14, 22), Vector2i(28, 22), Vector2i(28, 24), Vector2i(14, 24)]
	monsters.append(sap_s)

	var apse_g: Dictionary = DungeonGen._make_monster("d3_apse_guard", "Apse Warden", "SHIELD_WARDEN", Vector2i(36, 10), 18 + depth, 5, 2)
	apse_g["patrol_pts"] = [Vector2i(36, 10), Vector2i(36, 16), Vector2i(38, 16), Vector2i(38, 10)]
	monsters.append(apse_g)

	g["accident_challenges"] = [
		{"id": "chandelier_kill", "title": "🕯 Bring Down the Roof", "desc": "Drop a Hanging Chandelier onto the Warden or a guard", "reward_slag": 75, "done": false},
		{"id": "friendly_fire", "title": "🎯 Et Tu?", "desc": "Trigger Friendly Fire or a Chain Detonation", "reward_slag": 60, "done": false},
	]
	return g

# ------------------------------------------------------------------------------
# Random Fun Remix Layer: Horizontal Mirroring & Crucible Conditions
# ------------------------------------------------------------------------------

static func _flip_p(p: Vector2i, mw: int) -> Vector2i:
	return Vector2i((mw - 1) - p.x, p.y)

static func _apply_mirror_x(g: Dictionary) -> Dictionary:
	var mw: int = int(g["map_w"])
	for dkey in ["walls", "chasms", "elevation", "weak_ledges", "surfaces", "liquid_volume", "dormant_fluids", "air_gases_init", "carpets", "floor_grates", "battle_scars"]:
		if not g.has(dkey):
			continue
		var old_d: Dictionary = g[dkey]
		var new_d: Dictionary = {}
		for k in old_d.keys():
			new_d[_flip_p(k, mw)] = old_d[k]
		g[dkey] = new_d

	var new_bridges: Dictionary = {}
	for k in (g["wooden_bridges"] as Dictionary).keys():
		var b: Dictionary = g["wooden_bridges"][k]
		var np: Vector2i = _flip_p(k, mw)
		b["pos"] = np
		new_bridges[np] = b
	g["wooden_bridges"] = new_bridges

	var new_doors: Dictionary = {}
	for k in (g["doors"] as Dictionary).keys():
		var d: Dictionary = g["doors"][k]
		var np: Vector2i = _flip_p(k, mw)
		d["pos"] = np
		new_doors[np] = d
	g["doors"] = new_doors

	var new_ramps: Dictionary = {}
	for k in (g["ramps"] as Dictionary).keys():
		var rd: Vector2i = g["ramps"][k]
		new_ramps[_flip_p(k, mw)] = Vector2i(-rd.x, rd.y)
	g["ramps"] = new_ramps

	var new_wh: Dictionary = {}
	for k in (g["wall_hazards"] as Dictionary).keys():
		var wh: Dictionary = g["wall_hazards"][k]
		var np: Vector2i = _flip_p(k, mw)
		wh["pos"] = np
		var fd: Vector2i = wh.get("flow_dir", Vector2i(0, 1))
		wh["flow_dir"] = Vector2i(-fd.x, fd.y)
		new_wh[np] = wh
	g["wall_hazards"] = new_wh

	for ch in g["chandeliers"]:
		ch["pos"] = _flip_p(ch["pos"], mw)
		ch["winch_pos"] = _flip_p(ch["winch_pos"], mw)
	for tr in g["traps"]:
		tr["pos"] = _flip_p(tr["pos"], mw)
		if tr.has("nozzle_pos"):
			tr["nozzle_pos"] = _flip_p(tr["nozzle_pos"], mw)
		if tr.has("jet_dir"):
			var jd: Vector2i = tr["jet_dir"]
			tr["jet_dir"] = Vector2i(-jd.x, jd.y)
	for sc in g.get("floor_scars", []):
		sc["pos"] = _flip_p(sc["pos"], mw)
	for dp in g.get("decor_props", []):
		dp["pos"] = _flip_p(dp["pos"], mw)
		if dp.has("offset"):
			var dof: Vector2 = dp["offset"]
			dp["offset"] = Vector2(-dof.x, dof.y)
	for cl in g.get("clerestory_spots", []):
		cl["pos"] = _flip_p(cl["pos"], mw)
	for pr in g["props"]:
		var sz_p: int = int(pr.get("size_tiles", 1))
		var op: Vector2i = pr["pos"]
		pr["pos"] = Vector2i((mw - sz_p) - op.x, op.y)
		if str(pr.get("prop_kind", "")) == "PRISM" and pr.has("orientation"):
			match str(pr["orientation"]):
				"NE": pr["orientation"] = "NW"
				"NW": pr["orientation"] = "NE"
				"SE": pr["orientation"] = "SW"
				"SW": pr["orientation"] = "SE"
	for mon in g["monsters"]:
		var sz_m: int = int(mon.get("size_tiles", 1))
		var om: Vector2i = mon["pos"]
		mon["pos"] = Vector2i((mw - sz_m) - om.x, om.y)
		if mon.has("patrol_pts"):
			var fp_arr: Array[Vector2i] = []
			for pt in mon["patrol_pts"]:
				fp_arr.append(Vector2i((mw - sz_m) - (pt as Vector2i).x, (pt as Vector2i).y))
			mon["patrol_pts"] = fp_arr
	g["player_pos"] = _flip_p(g["player_pos"], mw)
	g["stairs_pos"] = _flip_p(g["stairs_pos"], mw)
	var ep_raw: Vector2i = g.get("entry_pos", Vector2i(-1, -1))
	if ep_raw != Vector2i(-1, -1):
		g["entry_pos"] = _flip_p(ep_raw, mw)
	for rm in g["room_meta"]:
		var r: Rect2i = rm["rect"]
		rm["rect"] = Rect2i(mw - (r.position.x + r.size.x), r.position.y, r.size.x, r.size.y)
		var rname: String = str(rm.get("name", ""))
		if rname != "":
			rname = rname.replace("Western", "__E_ERN__").replace("Eastern", "Western").replace("__E_ERN__", "Eastern")
			rname = rname.replace("West", "__E_DIR__").replace("East", "West").replace("__E_DIR__", "East")
			rm["name"] = rname
	return g

static func _apply_crucible_condition(g: Dictionary, cond: Dictionary, rng: RandomNumberGenerator) -> void:
	var cid: String = str(cond.get("id", "CLEAR"))
	if cid == "CLEAR":
		return
	var mw: int = int(g["map_w"])
	var mh: int = int(g["map_h"])
	var brazier_tiles: Dictionary = {}
	var hazard_avoid_tiles: Dictionary = {}
	for pr_c in g.get("props", []):
		var pk_c: String = str(pr_c.get("prop_kind", ""))
		var pp_c: Vector2i = pr_c["pos"]
		if pk_c == "BRAZIER":
			brazier_tiles[pp_c] = true
			for dy_b in range(-1, 2):
				for dx_b in range(-1, 2):
					hazard_avoid_tiles[pp_c + Vector2i(dx_b, dy_b)] = true
		elif pk_c == "OIL_CASK":
			hazard_avoid_tiles[pp_c] = true
	var placed: int = 0
	for _tries in range(80):
		if placed >= 6:
			break
		var p := Vector2i(rng.randi_range(3, mw - 4), rng.randi_range(3, mh - 4))
		if g["walls"].has(p) or g["chasms"].has(p) or g["wooden_bridges"].has(p) or g["doors"].has(p) or p == g["player_pos"] or brazier_tiles.has(p):
			continue
		if (cid == "OIL_SEEP" or cid == "VOLATILE_AIR") and hazard_avoid_tiles.has(p):
			continue
		if g["surfaces"].has(p):
			continue
		match cid:
			"PRESSURIZED":
				if int(g["elevation"].get(p, 1)) <= 1:
					g["surfaces"][p] = "WET"
					g["liquid_volume"][p] = 2
					placed += 1
			"OIL_SEEP":
				g["surfaces"][p] = "OIL"
				g["liquid_volume"][p] = 2
				placed += 1
			"VOLATILE_AIR":
				g["air_gases_init"][p] = 7
				placed += 1
			"RIME_DRAFT":
				if int(g["elevation"].get(p, 1)) == 1:
					g["surfaces"][p] = "ICE"
					placed += 1
