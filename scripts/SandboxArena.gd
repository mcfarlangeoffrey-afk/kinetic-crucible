extends RefCounted
class_name SandboxArena

## The Crucible Proving Grounds — Handcrafted 44x28 6-Bay Physics Sandbox & Combo Lab
## Reuses DioramaLibrary._parse_layout() so Diorama3DBuilder renders full Vulkan 1.3 Forward+
## Gothic architecture, chiaroscuro lighting, organic fluids, carpets, and wall hazards!

const DioramaLib = preload("res://scripts/DioramaLibrary.gd")

const BAYS: Array[Dictionary] = [
	{
		"id": "bay_hub",
		"idx": 1,
		"hotkey": "F1",
		"name": "Central Stasis Plinth",
		"short": "1 · Stasis Hub",
		"subtitle": "Chronos Stasis ×3, Prism rotations & quick kit warmups",
		"teleport_pos": Vector2i(20, 14),
		"bounds": Rect2i(15, 12, 14, 6),
	},
	{
		"id": "bay_bankshot",
		"idx": 2,
		"hotkey": "F2",
		"name": "Bank-Shot & Billiards Alley",
		"short": "2 · Bank-Shots",
		"subtitle": "Glancing wall ricochets, 90° Prisms, Anvil Crush Pins & mass billiards",
		"teleport_pos": Vector2i(4, 8),
		"bounds": Rect2i(2, 2, 13, 11),
	},
	{
		"id": "bay_ravine",
		"idx": 3,
		"hotkey": "F3",
		"name": "Abyssal Ravine & Juggle Deck",
		"short": "3 · Ravine/Air",
		"subtitle": "Ravine Lobs over chasms, Heavy Teeter balance, Ledge Dive & Air-Intercepts",
		"teleport_pos": Vector2i(5, 17),
		"bounds": Rect2i(2, 13, 14, 13),
	},
	{
		"id": "bay_blast",
		"idx": 4,
		"hotkey": "F4",
		"name": "Blast-Wave & Counterplay Range",
		"short": "4 · Blast/Cover",
		"subtitle": "Boulder/Pillar Cover, Phantom Dash Blast-Surf, Bracing, Door Blast & Parry",
		"teleport_pos": Vector2i(32, 7),
		"bounds": Rect2i(29, 2, 13, 11),
	},
	{
		"id": "bay_aqueduct",
		"idx": 5,
		"hotkey": "F5",
		"name": "Aqueduct & Alchemy Basin",
		"short": "5 · Aqueduct",
		"subtitle": "Rushing Grate/Pipe Floods, z=2->0 Waterfalls, Acid/Ice/Oil & Anvil Conduction",
		"teleport_pos": Vector2i(30, 18),
		"bounds": Rect2i(27, 13, 15, 13),
	},
	{
		"id": "bay_pendulum",
		"idx": 6,
		"hotkey": "F6",
		"name": "Pendulum & Slingshot Nave",
		"short": "6 · Pendulum",
		"subtitle": "Gale-swung Chandelier Pendulum Crashes & Grapple Slingshot Whips",
		"teleport_pos": Vector2i(17, 7),
		"bounds": Rect2i(15, 2, 14, 10),
	},
]

static func get_bay_by_id(bay_id: String) -> Dictionary:
	for b in BAYS:
		if str(b["id"]) == bay_id:
			return b
	return BAYS[0]

static func get_bay_by_pos(p: Vector2i) -> Dictionary:
	for b in BAYS:
		var r: Rect2i = b["bounds"]
		if r.has_point(p):
			return b
	return BAYS[0]

static func generate_arena() -> Dictionary:
	# Strictly 44 chars wide x 28 rows tall!
	# Legend:
	#   # SOLID_STONE   C CRACKED_WALL   G PORTCULLIS_GATE
	#   2 High Dais     W Weak Ledge     . Floor (z=1)    0 Sunken Basin (z=0)
	#   X Chasm         B Wood Bridge    ~ Floor Grate    r Crimson Carpet
	#   > < ^ v Ramps   d Wood Door      I Iron Door
	var rows: Array[String] = [
		"############################################", # 00
		"############################################", # 01
		"#######G#############G###############G######", # 02
		"##............#.............#.........#...##", # 03 (Bay2:2..13 | Bay6:15..27 | Bay4:29..37 + door alcove 39..41)
		"##............#.............#.........d...##", # 04 (Wood Door d at 38,4 for Blast Blow-Open!)
		"##............C.............#.........#...##", # 05 (Cracked Wall C at 14,5)
		"##......##..................#.............##", # 06 (Rebound buttress 8..9,6 in Bay2; open archways!)
		"##........................................##", # 07 (Open E-W sightline across Bays 2-6-4!)
		"##........................................##", # 08
		"##........................................##", # 09
		"##............#.............#.............##", # 10
		"##............#....rrrrr....#.............##", # 11
		"##....####....#.............#....####.....##", # 12 (Dividing piers between North & South wings)
		"##222.........#.............#.............##", # 13 (Bay3 High Dais z=2 at 2..4,13..17)
		"##222.........r....rrrrr....r.......222222##", # 14 (Bay1 Central Hub; Bay5 High Spillway z=2 at 36..41,14..16)
		"##222..X...........rrrrr...........<222222##", # 15 (Bay3 1-tile chasm x=7; Bay5 Ramp < at 35,15; Water Grate at 42,15)
		"##222>.X...........rrrrr............222222##", # 16 (Bay3 Ramp > at 5,16)
		"##222..X......r.............r.......WW2222##", # 17 (Bay5 Weak Ledges W at 36..37,17)
		"##.....B......#.............#.............##", # 18 (Bay3 Wooden Bridge B at 7,18..19)
		"##.....B......#.............#.............##", # 19 (Bay5 Ice Runway along y=19)
		"##.....X......#.............#......000000.##", # 20 (Bay5 Sunken Basin z=0 at 35..40,20..24)
		"##.....XX.....#....rrrrr....#......000000.##", # 21 (Bay3 2-tile wide chasm x=7..8, y=21..24)
		"##.....XX.....#.............#......00~000.##", # 22 (Bay5 Drain Grate ~ at 37,22)
		"##.....XX.....#.............#......000000.##", # 23
		"##.....XX...................#......000000.##", # 24 (South archway linking Bay3 <-> Center)
		"############################################", # 25 (Bay5 Oil Pipe at 32,25)
		"############################################", # 26
		"############################################", # 27
	]

	var g: Dictionary = DioramaLib._parse_layout(rows)
	g["diorama_id"] = "proving_grounds_sandbox"
	g["diorama_title"] = "The Crucible Proving Grounds"
	g["abyss_glow_override"] = Color(0.10, 0.42, 0.56, 1.0)
	g["entry_pos"] = Vector2i(-1, -1)
	g["player_pos"] = Vector2i(20, 14)
	g["stairs_pos"] = Vector2i(21, 24)
	g["room_meta"] = []
	for b in BAYS:
		g["room_meta"].append({"name": str(b["name"]), "rect": b["bounds"]})

	# Wall Water Grate (Bay 5 East Wall -> flows West across z=2 spillway!)
	var wg_p := Vector2i(42, 15)
	g["walls"][wg_p] = "WATER_GRATE"
	g["wall_hazards"][wg_p] = {"pos": wg_p, "kind": "WATER_GRATE", "ruptured": false, "flow_dir": Vector2i(-1, 0)}

	# Wall Oil Pipe (Bay 5 South Wall -> flows North into Alchemy Basin!)
	var op_p := Vector2i(32, 25)
	g["walls"][op_p] = "OIL_PIPE"
	g["wall_hazards"][op_p] = {"pos": op_p, "kind": "OIL_PIPE", "ruptured": false, "flow_dir": Vector2i(0, -1)}

	# Populate all 6 bays' initial surfaces, chandeliers, props, and training dummies!
	for b in BAYS:
		var bs: Dictionary = get_bay_blueprint(str(b["id"]))
		for sp in bs["surfaces"].keys():
			g["surfaces"][sp] = bs["surfaces"][sp]
		for lvp in bs["liquid_volume"].keys():
			g["liquid_volume"][lvp] = bs["liquid_volume"][lvp]
		for gp in bs["air_gases"].keys():
			g["air_gases_init"][gp] = bs["air_gases"][gp]
		for ch in bs["chandeliers"]:
			g["chandeliers"].append(ch)
		for pr in bs["props"]:
			g["props"].append(pr)
		for mo in bs["monsters"]:
			g["monsters"].append(mo)

	# Atmospheric storytelling scars & clerestory light shafts
	g["floor_scars"] = [
		{"pos": Vector2i(9, 4), "kind": "RUBBLE"},
		{"pos": Vector2i(12, 9), "kind": "RUBBLE"},
		{"pos": Vector2i(36, 6), "kind": "SCORCH"},
		{"pos": Vector2i(21, 5), "kind": "SCORCH"},
		{"pos": Vector2i(36, 22), "kind": "BONES"},
	]
	g["clerestory_spots"] = [
		{"pos": Vector2i(21, 14), "color": Color(0.95, 0.88, 0.72, 0.28)},
		{"pos": Vector2i(7, 5), "color": Color(0.84, 0.90, 1.0, 0.24)},
		{"pos": Vector2i(10, 17), "color": Color(0.74, 0.92, 1.0, 0.24)},
		{"pos": Vector2i(35, 7), "color": Color(1.0, 0.80, 0.56, 0.26)},
		{"pos": Vector2i(37, 21), "color": Color(0.66, 0.92, 1.0, 0.26)},
		{"pos": Vector2i(21, 6), "color": Color(0.98, 0.88, 0.64, 0.28)},
	]
	g["crucible_condition"] = {"id": "SANDBOX", "name": "Proving Grounds", "icon": "", "desc": "All physics systems live — press [Tab] for Sandbox Controls."}
	return g

static func get_bay_blueprint(bay_id: String) -> Dictionary:
	var surfaces: Dictionary = {}
	var liquid_volume: Dictionary = {}
	var air_gases: Dictionary = {}
	var chandeliers: Array = []
	var props: Array = []
	var monsters: Array = []

	match bay_id:
		"bay_hub":
			# Bay 1: Central Stasis & Kit Plinth
			props.append(_tag(DungeonGen._make_oil_cask("sb_hub_cask1", Vector2i(22, 13)), bay_id))
			props.append(_tag(DungeonGen._make_oil_cask("sb_hub_cask2", Vector2i(23, 15)), bay_id))
			props.append(_tag(DungeonGen._make_boulder("sb_hub_boulder", Vector2i(18, 15)), bay_id))
			props.append(_tag(DungeonGen._make_brazier("sb_hub_braz", "Plinth Brazier", Vector2i(25, 13)), bay_id))
			var p_hub: Dictionary = DungeonGen._make_prism("sb_hub_prism", Vector2i(17, 13))
			p_hub["orientation"] = "SE"
			props.append(_tag(p_hub, bay_id))
			monsters.append(_tag(DungeonGen._make_monster("sb_hub_gob", "Plinth Dummy", "GOBLIN", Vector2i(25, 15), 24, 4, 0), bay_id))

		"bay_bankshot":
			# Bay 2: Bank-Shot & Billiards Alley (NW)
			# 1) Diagonal North-Wall Bank-Shot Boulder aimed NE -> bounces SE into Goblin at (10,5)!
			props.append(_tag(DungeonGen._make_boulder("sb_bank_b1", Vector2i(5, 6)), bay_id))
			monsters.append(_tag(DungeonGen._make_monster("sb_bank_gob1", "Corner Dummy", "GOBLIN", Vector2i(10, 5), 24, 4, 0), bay_id))
			# 2) Forge Anvil Crush Pin lane: Boulder (7,9) -> Goblin (11,9) -> Forge Anvil (12,9) against wall!
			props.append(_tag(DungeonGen._make_boulder("sb_bank_b2", Vector2i(7, 9)), bay_id))
			monsters.append(_tag(DungeonGen._make_monster("sb_bank_gob_pin", "Anvil Dummy", "GOBLIN", Vector2i(11, 9), 26, 4, 0), bay_id))
			props.append(_tag(DungeonGen._make_anvil("sb_bank_anvil", Vector2i(12, 9)), bay_id))
			# 3) 90-deg Arcane Prisms + Mass Billiards lane (Light Goblin vs Heavy Brute)
			var pr1: Dictionary = DungeonGen._make_prism("sb_bank_prism1", Vector2i(5, 4))
			pr1["orientation"] = "NE"
			props.append(_tag(pr1, bay_id))
			var pr2: Dictionary = DungeonGen._make_prism("sb_bank_prism2", Vector2i(11, 4))
			pr2["orientation"] = "NW"
			props.append(_tag(pr2, bay_id))
			monsters.append(_tag(DungeonGen._make_monster("sb_bank_light", "Billiard Goblin", "GOBLIN", Vector2i(5, 11), 24, 4, 0), bay_id))
			monsters.append(_tag(DungeonGen._make_monster("sb_bank_brute", "Billiard Brute", "FOUNDRY_BRUTE", Vector2i(9, 11), 40, 6, 1), bay_id))
			props.append(_tag(DungeonGen._make_brazier("sb_bank_braz", "Alley Brazier", Vector2i(3, 4)), bay_id))

		"bay_ravine":
			# Bay 3: Abyssal Ravine & Air-Juggle Deck (SW)
			# 1) Ravine Lob Oil Casks primed on west lip of 1-tile chasm (x=7) toward far Brazier & Dummy!
			props.append(_tag(DungeonGen._make_oil_cask("sb_rav_cask1", Vector2i(6, 15)), bay_id))
			props.append(_tag(DungeonGen._make_oil_cask("sb_rav_cask2", Vector2i(6, 16)), bay_id))
			props.append(_tag(DungeonGen._make_brazier("sb_rav_braz_far", "Far Ledge Brazier", Vector2i(11, 15)), bay_id))
			monsters.append(_tag(DungeonGen._make_monster("sb_rav_gob_far", "Far Ledge Dummy", "GOBLIN", Vector2i(10, 16), 22, 4, 0), bay_id))
			# 2) Heavy Rim Teetering dummies beside 2-tile chasm (x=7..8, y=21..24)!
			monsters.append(_tag(DungeonGen._make_monster("sb_rav_brute_rim", "Rim Brute (Teeter)", "FOUNDRY_BRUTE", Vector2i(6, 22), 38, 6, 1), bay_id))
			var sw_rim: Dictionary = DungeonGen._make_monster("sb_rav_warden_rim", "Rim Warden (Teeter)", "SHIELD_WARDEN", Vector2i(6, 23), 30, 5, 2)
			sw_rim["shield_dir"] = Vector2i(-1, 0)
			monsters.append(_tag(sw_rim, bay_id))
			# 3) Air-Juggle & Ledge Dive dummies on open east landing
			monsters.append(_tag(DungeonGen._make_monster("sb_rav_juggle1", "Juggle Goblin", "GOBLIN", Vector2i(11, 19), 28, 4, 0), bay_id))
			monsters.append(_tag(DungeonGen._make_monster("sb_rav_juggle2", "Juggle Goblin II", "GOBLIN", Vector2i(12, 21), 28, 4, 0), bay_id))
			props.append(_tag(DungeonGen._make_boulder("sb_rav_boulder", Vector2i(3, 16)), bay_id))
			props.append(_tag(DungeonGen._make_brazier("sb_rav_braz_w", "Ravine Brazier", Vector2i(3, 22)), bay_id))

		"bay_blast":
			# Bay 4: Blast-Wave & Counterplay Firing Range (NE)
			# 1) Oil Casks + Brazier + Boulder/Pillar physical cover wall (COVERED!) + Blast-Surf lane
			props.append(_tag(DungeonGen._make_oil_cask("sb_bl_cask1", Vector2i(36, 6)), bay_id))
			props.append(_tag(DungeonGen._make_oil_cask("sb_bl_cask2", Vector2i(36, 8)), bay_id))
			props.append(_tag(DungeonGen._make_brazier("sb_bl_braz", "Range Brazier", Vector2i(38, 7)), bay_id))
			props.append(_tag(DungeonGen._make_boulder("sb_bl_cover_b", Vector2i(34, 6)), bay_id))
			props.append(_tag(DungeonGen._make_pillar("sb_bl_cover_pil", Vector2i(34, 8)), bay_id))
			# 2) Conserved splash puddles beside blast zone & Explosive Gas cloud
			surfaces[Vector2i(35, 5)] = "WET"
			liquid_volume[Vector2i(35, 5)] = 4
			surfaces[Vector2i(37, 5)] = "OIL"
			liquid_volume[Vector2i(37, 5)] = 3
			air_gases[Vector2i(36, 10)] = 8
			# 3) Live Parry/Graze Marksman & Powder-Bearer
			monsters.append(_tag(DungeonGen._make_monster("sb_bl_marks", "Range Marksman", "MARKSMAN", Vector2i(40, 8), 22, 6, 0), bay_id))
			monsters.append(_tag(DungeonGen._make_monster("sb_bl_powder", "Powder-Bearer", "POWDER_BEARER", Vector2i(39, 10), 20, 5, 0), bay_id))

		"bay_aqueduct":
			# Bay 5: Aqueduct Spillway & Alchemy Basin (SE)
			# 1) Flood-chute targets directly downstream of Water Grate (42,15) & Oil Pipe (32,25)
			monsters.append(_tag(DungeonGen._make_monster("sb_aq_gob_top", "Spillway Dummy", "GOBLIN", Vector2i(39, 15), 22, 4, 0), bay_id))
			props.append(_tag(DungeonGen._make_oil_cask("sb_aq_cask_top", Vector2i(38, 16)), bay_id))
			monsters.append(_tag(DungeonGen._make_monster("sb_aq_gob_oil", "Pipe Dummy", "GOBLIN", Vector2i(32, 23), 22, 4, 0), bay_id))
			# 2) Sunken Basin z=0 Water + Conductive Anvil + Prism + Elemental Surface Showcase
			for wp_aq in [Vector2i(36, 21), Vector2i(37, 21), Vector2i(38, 21), Vector2i(36, 22), Vector2i(37, 22), Vector2i(38, 22)]:
				surfaces[wp_aq] = "WET"
				liquid_volume[wp_aq] = 3
			surfaces[Vector2i(32, 24)] = "OIL"
			liquid_volume[Vector2i(32, 24)] = 3
			surfaces[Vector2i(29, 22)] = "ACID"
			liquid_volume[Vector2i(29, 22)] = 3
			surfaces[Vector2i(30, 22)] = "ACID"
			liquid_volume[Vector2i(30, 22)] = 2
			for ix in range(29, 34):
				surfaces[Vector2i(ix, 19)] = "ICE"
			props.append(_tag(DungeonGen._make_anvil("sb_aq_anvil", Vector2i(37, 22)), bay_id))
			var pr_aq: Dictionary = DungeonGen._make_prism("sb_aq_prism", Vector2i(32, 21))
			pr_aq["orientation"] = "NE"
			props.append(_tag(pr_aq, bay_id))
			props.append(_tag(DungeonGen._make_brazier("sb_aq_braz", "Basin Brazier", Vector2i(30, 20)), bay_id))
			monsters.append(_tag(DungeonGen._make_monster("sb_aq_warden", "Conductive Warden", "SHIELD_WARDEN", Vector2i(38, 23), 32, 5, 2), bay_id))

		"bay_pendulum":
			# Bay 6: Pendulum & Slingshot Nave (North-Center)
			# 1) Two Hanging Iron Chandeliers + reachable Brass Winches with open flanks for Pendulum Crash!
			chandeliers.append({
				"id": "sb_chan_1",
				"bay_id": bay_id,
				"pos": Vector2i(21, 5),
				"winch_pos": Vector2i(18, 4),
				"dropped": false,
				"node": null,
			})
			chandeliers.append({
				"id": "sb_chan_2",
				"bay_id": bay_id,
				"pos": Vector2i(24, 8),
				"winch_pos": Vector2i(22, 9),
				"dropped": false,
				"node": null,
			})
			monsters.append(_tag(DungeonGen._make_monster("sb_pend_gob1", "Pendulum Target", "GOBLIN", Vector2i(23, 5), 24, 4, 0), bay_id))
			props.append(_tag(DungeonGen._make_oil_cask("sb_pend_cask", Vector2i(22, 6)), bay_id))
			var sw_p: Dictionary = DungeonGen._make_monster("sb_pend_warden", "Nave Warden", "SHIELD_WARDEN", Vector2i(26, 8), 30, 5, 2)
			sw_p["shield_dir"] = Vector2i(-1, 0)
			monsters.append(_tag(sw_p, bay_id))
			# 2) Slingshot Grapple Whip lane along y=10 (Brazier at 16,10 <- Hero at 19,10 <- Goblin at 25,10!)
			props.append(_tag(DungeonGen._make_brazier("sb_whip_braz", "Slingshot Brazier", Vector2i(16, 10)), bay_id))
			monsters.append(_tag(DungeonGen._make_monster("sb_whip_gob", "Whip Dummy", "GOBLIN", Vector2i(25, 10), 24, 4, 0), bay_id))

	return {
		"surfaces": surfaces,
		"liquid_volume": liquid_volume,
		"air_gases": air_gases,
		"chandeliers": chandeliers,
		"props": props,
		"monsters": monsters,
	}

static func _tag(spec: Dictionary, bay_id: String) -> Dictionary:
	spec["sandbox_bay"] = bay_id
	spec["sandbox_home_pos"] = spec["pos"]
	spec["sandbox_template"] = spec.duplicate(true)
	return spec
