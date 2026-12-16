extends RefCounted
class_name DungeonGen

## Modular Organic Eroded Physics Gauntlet Generator for Kinetic Crucible (Godot 4)
## Scales naturally as you descend:
##   - Depth 1-2 : 3 Chambers (Entry -> 1 Challenge -> Exit Vault)
##   - Depth 3-5 : 4 Chambers (Entry -> 2 Challenges -> Exit Vault)
##   - Depth 6+  : 5 Chambers (Entry -> 3 Challenges -> Exit Vault)
## Features organic perimeter erosion, stepped promontories, jagged bending chasm fissures,
## Crumbling Pillars, Weak Cliff Lips, Rupturable Wall Aqueduct Grates/Oil Pipes,
## Stone Pressure Plates wired to Wall Flame Jets / Gale Vents, and BFS connectivity guarantees!

const CHAMBER_W := 12 # Width of each stitched chamber (11 interior + 1 dividing wall)

static func generate_floor(depth: int, rng: RandomNumberGenerator) -> Dictionary:
	var mid_count: int = 1 if depth <= 2 else (2 if depth <= 5 else 3)
	var total_chambers: int = 2 + mid_count # Entry + middle challenges + Exit Vault
	var map_w: int = 4 + total_chambers * CHAMBER_W
	var map_h: int = 15 # Expanded organic vertical canvas (y=0..14, interior y=2..12, alcove carve band y=1 / y=13)

	var walls: Dictionary = {}
	var chasms: Dictionary = {}
	var doors: Dictionary = {}
	var elevation: Dictionary = {}
	var ramps: Dictionary = {}
	var surfaces: Dictionary = {}
	var carpets: Dictionary = {}
	var weak_ledges: Dictionary = {}
	var wall_hazards: Dictionary = {}
	var floor_scars: Array = []
	var traps: Array = []
	var props: Array = []
	var monsters: Array = []
	var room_meta: Array = []
	var protected: Dictionary = {}

	var flip_y: bool = (depth % 2 == 0)
	var fy := func(y: int) -> int:
		return (map_h - 1 - y) if flip_y else y

	# 1) Carve outer stone hull (y=0 & y=14 permanent rock boundary; y=1 & y=13 base perimeter available for alcove erosion!)
	for y in range(map_h):
		for x in range(map_w):
			var p := Vector2i(x, y)
			if x <= 1 or x >= map_w - 2 or y <= 1 or y >= map_h - 2:
				walls[p] = "SOLID_STONE"
			else:
				elevation[p] = 1

	var ctx: Dictionary = {
		"depth": depth,
		"rng": rng,
		"map_w": map_w,
		"map_h": map_h,
		"flip_y": flip_y,
		"fy": fy,
		"walls": walls,
		"chasms": chasms,
		"doors": doors,
		"elevation": elevation,
		"ramps": ramps,
		"surfaces": surfaces,
		"carpets": carpets,
		"weak_ledges": weak_ledges,
		"wall_hazards": wall_hazards,
		"floor_scars": floor_scars,
		"traps": traps,
		"props": props,
		"monsters": monsters,
		"room_meta": room_meta,
		"protected": protected,
		"total_chambers": total_chambers,
	}

	var chamber_origins: Array[int] = []

	# 2) Stamp Chamber 1: Entry Barricade & Fractured Promontory (ox = 2)
	var ox: int = 2
	chamber_origins.append(ox)
	_stamp_entry_barricade(ctx, ox, 1)
	ox += CHAMBER_W

	# 3) Stamp 1..3 Shuffled Middle Challenge Chambers!
	var pool: Array[String] = ["CHASM_PYLON", "OIL_SPILLWAY", "PRISM_GALLERY"]
	if depth > 1:
		for i in range(pool.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var tmp: String = pool[i]
			pool[i] = pool[j]
			pool[j] = tmp

	for m_i in range(mid_count):
		var ctype: String = pool[m_i % pool.size()]
		var c_num: int = m_i + 2
		chamber_origins.append(ox)
		match ctype:
			"CHASM_PYLON":
				_stamp_chasm_pylon(ctx, ox, c_num)
			"OIL_SPILLWAY":
				_stamp_oil_spillway(ctx, ox, c_num)
			_:
				_stamp_prism_gallery(ctx, ox, c_num)
		ox += CHAMBER_W

	# 4) Stamp Final Chamber: Asymmetrical Ruined Exit Vault
	chamber_origins.append(ox)
	var stairs_pos: Vector2i = _stamp_exit_vault(ctx, ox, total_chambers)
	var player_pos := Vector2i(3, 3)

	# 5) Populate protected anchors + run Organic Perimeter Erosion & Cave-In Pass with BFS connectivity guarantee!
	_register_protected_anchors(ctx, player_pos, stairs_pos)
	_erode_dungeon_chambers(ctx, chamber_origins, player_pos, stairs_pos, rng)

	return {
		"map_w": map_w,
		"map_h": map_h,
		"walls": walls,
		"chasms": chasms,
		"doors": doors,
		"elevation": elevation,
		"ramps": ramps,
		"carpets": carpets,
		"weak_ledges": weak_ledges,
		"wall_hazards": wall_hazards,
		"floor_scars": floor_scars,
		"room_meta": room_meta,
		"rooms": [],
		"surfaces": surfaces,
		"traps": traps,
		"props": props,
		"monsters": monsters,
		"player_pos": player_pos,
		"stairs_pos": stairs_pos,
	}

static func _stamp_entry_barricade(ctx: Dictionary, ox: int, c_num: int) -> void:
	var depth: int = int(ctx["depth"])
	var map_h: int = int(ctx["map_h"])
	var walls: Dictionary = ctx["walls"]
	var doors: Dictionary = ctx["doors"]
	var elevation: Dictionary = ctx["elevation"]
	var carpets: Dictionary = ctx["carpets"]
	var weak_ledges: Dictionary = ctx["weak_ledges"]
	var wall_hazards: Dictionary = ctx["wall_hazards"]
	var floor_scars: Array = ctx["floor_scars"]
	var props: Array = ctx["props"]
	var monsters: Array = ctx["monsters"]
	var room_meta: Array = ctx["room_meta"]
	var protected: Dictionary = ctx["protected"]
	var tot: int = int(ctx["total_chambers"])

	var wall_x: int = ox + 11
	for y in range(2, map_h - 2):
		walls[Vector2i(wall_x, y)] = "SOLID_STONE"

	var cw_y: int = 3
	walls[Vector2i(wall_x, cw_y)] = "CRACKED_WALL"

	var bd_y: int = 9
	walls.erase(Vector2i(wall_x, bd_y))
	doors[Vector2i(wall_x, bd_y)] = {"pos": Vector2i(wall_x, bd_y), "material": "WOOD", "open": false, "barred": true}

	# ORGANIC STEPPED HIGH PROMONTORY (z=2) — irregular rocky cliff silhouette stepping 5 -> 3 -> 4!
	for x in range(ox, ox + 11):
		var lip_y: int = 4
		if x >= ox + 1 and x <= ox + 3:
			lip_y = 5 # Protruding western cliff overlook!
		elif x >= ox + 5 and x <= ox + 7:
			lip_y = 3 # Recessed central cove!
		for y in range(2, lip_y + 1):
			elevation[Vector2i(x, y)] = 2

	# 2 Collapsible Weak Cliff Lips overlooking the lower goblin ambush!
	weak_ledges[Vector2i(ox + 3, 5)] = true
	weak_ledges[Vector2i(ox + 6, 3)] = true

	# Rupturable Wall Aqueduct Grate embedded in North Wall above the terrace!
	var grate_pos := Vector2i(ox + 6, 1)
	walls[grate_pos] = "WATER_GRATE"
	wall_hazards[grate_pos] = {"kind": "WATER_GRATE", "ruptured": false, "flow_dir": Vector2i(0, 1)}

	# Organic irregular Sunken Drainage Basin (z=0) in the south-west (12 tiles, holds 20+ conserved liquid cleanly!)
	for x in range(ox + 2, ox + 7):
		elevation[Vector2i(x, 10)] = 0
		elevation[Vector2i(x, 11)] = 0
	elevation[Vector2i(ox + 3, 9)] = 0
	elevation[Vector2i(ox + 4, 9)] = 0

	# Protect Chamber 1 fluid drainage chute from (ox+4, 3) down into the z=0 basin
	for py in range(2, 12):
		for px in range(ox + 3, ox + 7):
			protected[Vector2i(px, py)] = true

	# Horizontal weathered runner carpet approaching the barred oak door
	for x in range(ox + 8, wall_x + 1):
		carpets[Vector2i(x, bd_y)] = true

	props.append(_make_anvil("anvil_%d" % depth, Vector2i(ox + 2, 2)))
	props.append(_make_boulder("boulder_c1_%d" % depth, Vector2i(ox + 5, 3)))
	props.append(_make_pillar("pillar_c1_%d" % depth, Vector2i(ox + 7, 6)))
	# On Level 1, stage the Oil Cask cleanly clear of the Marksman's firing row & Brazier to avoid accidental room-wide chain-nukes!
	var cask_pos := Vector2i(ox + 9, 7) if depth == 1 else Vector2i(ox + 8, 8)
	props.append(_make_oil_cask("cask_c1_%d" % depth, cask_pos))
	props.append(_make_brazier("braz_c1_%d" % depth, "Lit Brazier", Vector2i(ox + 5, 9)))

	if depth == 1:
		# Level 1 Room 1 eases players into kinetic physics with a clean Goblin Skirmisher + telegraphed Marksman (no surprise suicide-keg in Room 1!)
		monsters.append(_make_monster("m_c1_a_%d" % depth, "Foundry Skirmisher", "GOBLIN", Vector2i(ox + 6, 7), 10, 4, 0))
		monsters.append(_make_monster("m_c1_b_%d" % depth, "Foundry Marksman", "MARKSMAN", Vector2i(ox + 9, bd_y), 11, 5, 1))
	else:
		monsters.append(_make_monster("m_c1_a_%d" % depth, "Powder-Bearer", "POWDER_BEARER", Vector2i(ox + 6, 7), 10 + depth * 2, 4 + depth, 0))
		monsters.append(_make_monster("m_c1_b_%d" % depth, "Foundry Marksman", "MARKSMAN", Vector2i(ox + 9, bd_y), 11 + depth * 2, 5 + depth, 1))

	# Pre-existing dungeon battle scars & environmental storytelling!
	floor_scars.append({"pos": Vector2i(ox + 4, 7), "kind": "SCORCH"})
	floor_scars.append({"pos": Vector2i(ox + 2, 8), "kind": "RUBBLE"})
	floor_scars.append({"pos": Vector2i(ox + 9, 5), "kind": "RUBBLE"})
	floor_scars.append({"pos": Vector2i(ox + 6, 10), "kind": "BONES"})

	room_meta.append({"name": "Chamber %d/%d · Barricade Ambush" % [c_num, tot], "rect": Rect2i(ox, 2, 11, 11), "shape": "ORGANIC"})

static func _stamp_chasm_pylon(ctx: Dictionary, ox: int, c_num: int) -> void:
	var depth: int = int(ctx["depth"])
	var map_h: int = int(ctx["map_h"])
	var flip_y: bool = bool(ctx["flip_y"])
	var fy: Callable = ctx["fy"]
	var walls: Dictionary = ctx["walls"]
	var chasms: Dictionary = ctx["chasms"]
	var doors: Dictionary = ctx["doors"]
	var elevation: Dictionary = ctx["elevation"]
	var surfaces: Dictionary = ctx["surfaces"]
	var carpets: Dictionary = ctx["carpets"]
	var wall_hazards: Dictionary = ctx["wall_hazards"]
	var floor_scars: Array = ctx["floor_scars"]
	var traps: Array = ctx["traps"]
	var props: Array = ctx["props"]
	var monsters: Array = ctx["monsters"]
	var room_meta: Array = ctx["room_meta"]
	var protected: Dictionary = ctx["protected"]
	var tot: int = int(ctx["total_chambers"])

	# JAGGED DOG-LEG ABYSSAL FISSURE (4-connected sealed rift stepping East as it descends!)
	for y in range(2, map_h - 2):
		if y <= 4:
			chasms[Vector2i(ox + 5, y)] = true
			if y == 4:
				chasms[Vector2i(ox + 6, y)] = true # Seals diagonal corner step!
		elif y <= 8:
			chasms[Vector2i(ox + 6, y)] = true
		else:
			if y == 9:
				chasms[Vector2i(ox + 6, y)] = true # Seals diagonal corner step!
			chasms[Vector2i(ox + 7, y)] = true

	var prism_y: int = fy.call(3)
	var pylon_y: int = fy.call(9)
	# Natural stone outcrop shielding direct horizontal bolt to Pylon (keeps doorways completely open!)
	walls[Vector2i(ox + 4, pylon_y)] = "SOLID_STONE"

	# Organic Sunken Water Cistern (z=0) tucked into the West bank
	for x in range(ox + 1, ox + 5):
		for y_off in [8, 9, 10, 11]:
			var sy: int = fy.call(y_off)
			var cp := Vector2i(x, sy)
			if not walls.has(cp) and not chasms.has(cp):
				elevation[cp] = 0
	surfaces[Vector2i(ox + 2, fy.call(9))] = "WET"
	surfaces[Vector2i(ox + 3, fy.call(9))] = "WET"
	surfaces[Vector2i(ox + 3, fy.call(8))] = "WET"

	# Rupturable Wall Aqueduct Grate in North masonry feeding the West bank
	var grate_pos := Vector2i(ox + 3, 1)
	walls[grate_pos] = "WATER_GRATE"
	wall_hazards[grate_pos] = {"kind": "WATER_GRATE", "ruptured": false, "flow_dir": Vector2i(0, 1)}

	# Dividing wall & Barred Vault Door exiting this chamber at center y=7
	var wall_x: int = ox + 11
	for y in range(2, map_h - 2):
		walls[Vector2i(wall_x, y)] = "SOLID_STONE"
	walls.erase(Vector2i(wall_x, 7))
	doors[Vector2i(wall_x, 7)] = {"pos": Vector2i(wall_x, 7), "material": "WOOD", "open": false, "barred": true}
	for x in range(ox + 8, wall_x + 1):
		carpets[Vector2i(x, 7)] = true

	# Protect Prism horizontal sightline across the chasm AND vertical Prism -> Pylon sightline!
	for sx in range(ox + 1, ox + 9):
		protected[Vector2i(sx, prism_y)] = true
	var min_py: int = mini(prism_y, pylon_y)
	var max_py: int = maxi(prism_y, pylon_y)
	for sy2 in range(min_py, max_py + 1):
		protected[Vector2i(ox + 8, sy2)] = true
	# Protect bridge approach tiles on both sides of the chasm
	for by in [6, 7, 8]:
		protected[Vector2i(ox + 5, by)] = true
		protected[Vector2i(ox + 6, by)] = true
		protected[Vector2i(ox + 7, by)] = true

	props.append(_make_brazier("braz_cp_%d_%d" % [depth, c_num], "Lit Brazier", Vector2i(ox + 1, fy.call(4))))
	props.append(_make_oil_cask("cask_cp_%d_%d" % [depth, c_num], Vector2i(ox + 3, fy.call(5))))
	props.append(_make_pillar("pillar_cp_%d_%d" % [depth, c_num], Vector2i(ox + 4, fy.call(5))))
	props.append(_make_brazier("braz_cpe_%d_%d" % [depth, c_num], "Lit Brazier", Vector2i(ox + 9, fy.call(4))))
	props.append({
		"id": "prism_cp_%d_%d" % [depth, c_num],
		"name": "Ancient 90° Prism",
		"kind": "PROP",
		"prop_kind": "PRISM",
		"orientation": "NE" if flip_y else "SE",
		"pos": Vector2i(ox + 8, prism_y),
		"hp": 24,
		"max_hp": 24,
		"light_color": Color("#38bdf8"),
		"light_energy": 1.4,
		"light_scale": 2.4,
	})
	props.append({
		"id": "pylon_cp_%d_%d" % [depth, c_num],
		"name": "Arcane Bridge Pylon",
		"kind": "PROP",
		"prop_kind": "ARC_PYLON",
		"powered": false,
		"bridge_tiles": [Vector2i(ox + 6, 6), Vector2i(ox + 6, 7), Vector2i(ox + 6, 8)],
		"pos": Vector2i(ox + 8, pylon_y),
		"hp": 36,
		"max_hp": 36,
		"light_color": Color("#22d3ee"),
		"light_energy": 1.6,
		"light_scale": 2.8,
	})

	monsters.append(_make_monster("m_cp_orc_%d_%d" % [depth, c_num], "Iron Shield-Warden", "SHIELD_WARDEN", Vector2i(ox + 4, 7), 18 + depth * 3, 6 + depth, 4))
	monsters.append(_make_monster("m_cp_gob_%d_%d" % [depth, c_num], "Crucible Arc Zealot", "ARC_ZEALOT", Vector2i(ox + 2, fy.call(9)), 12 + depth * 2, 5 + depth, 1))
	# On Level 1, Caltrops start visible beside the warning bones so new players see & learn traps instead of eating invisible doorway damage!
	traps.append({"pos": Vector2i(ox + 2, 7), "kind": "CALTROPS", "revealed": depth <= 1, "disarmed": false, "node": null})

	# Diegetic bones clue warning right beside the hidden Caltrops & chasm ambush!
	floor_scars.append({"pos": Vector2i(ox + 1, 7), "kind": "BONES"})
	floor_scars.append({"pos": Vector2i(ox + 9, 8), "kind": "RUBBLE"})

	room_meta.append({"name": "Chamber %d/%d · Chasm Pylon" % [c_num, tot], "rect": Rect2i(ox, 2, 11, 11), "shape": "ORGANIC"})

static func _stamp_oil_spillway(ctx: Dictionary, ox: int, c_num: int) -> void:
	# Asymmetric Stepped Amphitheater Oil Spillway with Wall Oil Pipe, Weak Cliff Lips & Flame-Jet Pressure Plate!
	var depth: int = int(ctx["depth"])
	var map_h: int = int(ctx["map_h"])
	var walls: Dictionary = ctx["walls"]
	var doors: Dictionary = ctx["doors"]
	var elevation: Dictionary = ctx["elevation"]
	var surfaces: Dictionary = ctx["surfaces"]
	var weak_ledges: Dictionary = ctx["weak_ledges"]
	var wall_hazards: Dictionary = ctx["wall_hazards"]
	var floor_scars: Array = ctx["floor_scars"]
	var traps: Array = ctx["traps"]
	var props: Array = ctx["props"]
	var monsters: Array = ctx["monsters"]
	var room_meta: Array = ctx["room_meta"]
	var protected: Dictionary = ctx["protected"]
	var tot: int = int(ctx["total_chambers"])

	# Asymmetric 3-tier amphitheater: North z=2 wings jutting south at flanks, central z=1 chute, deep curved z=0 pit!
	for x in range(ox, ox + 11):
		elevation[Vector2i(x, 2)] = 2
		elevation[Vector2i(x, 3)] = 2
		if x <= ox + 3 or x >= ox + 8:
			elevation[Vector2i(x, 4)] = 2 # Protruding rocky amphitheater flanks!
	for x in range(ox + 1, ox + 10):
		for y in range(8, 12):
			elevation[Vector2i(x, y)] = 0
	for x in range(ox + 4, ox + 7):
		elevation[Vector2i(x, 7)] = 0 # Recessed northern tongue of the sunken pit

	# 2 Collapsible Weak Cliff Lips overlooking the spillway & pit!
	weak_ledges[Vector2i(ox + 3, 4)] = true
	weak_ledges[Vector2i(ox + 8, 4)] = true

	# Pre-placed dormant Oil perched right at the central chute lip (drains cleanly into z=0 pit!)
	surfaces[Vector2i(ox + 4, 3)] = "OIL"
	surfaces[Vector2i(ox + 5, 3)] = "OIL"

	# Rupturable Foundry Oil Pipe embedded in the North wall!
	var pipe_pos := Vector2i(ox + 7, 1)
	walls[pipe_pos] = "OIL_PIPE"
	wall_hazards[pipe_pos] = {"kind": "OIL_PIPE", "ruptured": false, "flow_dir": Vector2i(0, 1)}

	# Stone Pressure Plate wired to a North Wall Flame Jet (sweeps directly across the Oil Spillway!)
	var plate_pos := Vector2i(ox + 4, 5)
	var nozzle_pos := Vector2i(ox + 4, 1)
	traps.append(_make_pressure_plate(plate_pos, nozzle_pos, Vector2i(0, 1), "WALL_FLAME_JET"))
	for jy in range(2, 8):
		protected[Vector2i(ox + 4, jy)] = true
		protected[Vector2i(ox + 5, jy)] = true

	var wall_x: int = ox + 11
	for y in range(2, map_h - 2):
		walls[Vector2i(wall_x, y)] = "SOLID_STONE"
	walls[Vector2i(wall_x, 3)] = "CRACKED_WALL"
	walls.erase(Vector2i(wall_x, 7))
	doors[Vector2i(wall_x, 7)] = {"pos": Vector2i(wall_x, 7), "material": "WOOD", "open": false, "barred": false}

	props.append(_make_oil_cask("cask_sp1_%d_%d" % [depth, c_num], Vector2i(ox + 2, 5)))
	props.append(_make_oil_cask("cask_sp2_%d_%d" % [depth, c_num], Vector2i(ox + 8, 6)))
	props.append(_make_brazier("braz_sp_%d_%d" % [depth, c_num], "Lit Brazier", Vector2i(ox + 2, 10)))
	props.append(_make_boulder("bould_sp_%d_%d" % [depth, c_num], Vector2i(ox + 8, 3)))
	props.append(_make_pillar("pillar_sp_%d_%d" % [depth, c_num], Vector2i(ox + 7, 9)))

	monsters.append(_make_monster("m_sp_a_%d_%d" % [depth, c_num], "Foundry Brute", "FOUNDRY_BRUTE", Vector2i(ox + 6, 6), 21 + depth * 3, 7 + depth, 3))
	monsters.append(_make_monster("m_sp_b_%d_%d" % [depth, c_num], "Spillway Powder-Bearer", "POWDER_BEARER", Vector2i(ox + 8, 9), 11 + depth * 2, 5 + depth, 0))

	# Diegetic floor clues near the Flame-Jet Pressure Plate!
	floor_scars.append({"pos": Vector2i(ox + 4, 6), "kind": "SCORCH"})
	floor_scars.append({"pos": Vector2i(ox + 3, 5), "kind": "BONES"})
	floor_scars.append({"pos": Vector2i(ox + 6, 10), "kind": "RUBBLE"})

	room_meta.append({"name": "Chamber %d/%d · Oil Spillway" % [c_num, tot], "rect": Rect2i(ox, 2, 11, 11), "shape": "ORGANIC"})

static func _stamp_prism_gallery(ctx: Dictionary, ox: int, c_num: int) -> void:
	# Collapsed Asymmetric Colonnade Gallery with Crumbling Pillars, Ice Runway & Gale-Vent Pressure Plate!
	var depth: int = int(ctx["depth"])
	var map_h: int = int(ctx["map_h"])
	var fy: Callable = ctx["fy"]
	var walls: Dictionary = ctx["walls"]
	var doors: Dictionary = ctx["doors"]
	var surfaces: Dictionary = ctx["surfaces"]
	var floor_scars: Array = ctx["floor_scars"]
	var traps: Array = ctx["traps"]
	var props: Array = ctx["props"]
	var monsters: Array = ctx["monsters"]
	var room_meta: Array = ctx["room_meta"]
	var protected: Dictionary = ctx["protected"]
	var tot: int = int(ctx["total_chambers"])

	# One asymmetric weathered masonry outcrop + 3 destructible Crumbling Pillars (no symmetrical 4-box grid!)
	walls[Vector2i(ox + 8, fy.call(10))] = "SOLID_STONE"
	props.append(_make_pillar("pillar_pg1_%d_%d" % [depth, c_num], Vector2i(ox + 4, 4)))
	props.append(_make_pillar("pillar_pg2_%d_%d" % [depth, c_num], Vector2i(ox + 8, 5)))
	props.append(_make_pillar("pillar_pg3_%d_%d" % [depth, c_num], Vector2i(ox + 5, 10)))

	# Frozen Ice center runway along y=7 (with Boulder staged at West entry to bowl straight onto the Gale Plate!)
	for x in range(ox + 2, ox + 9):
		surfaces[Vector2i(x, 7)] = "ICE"
		protected[Vector2i(x, 7)] = true

	# Stone Pressure Plate right on the Ice Runway wired to a North Wall Gale Vent (90° mid-flight boulder redirect!)
	var plate_pos := Vector2i(ox + 5, 7)
	var nozzle_pos := Vector2i(ox + 5, 1)
	traps.append(_make_pressure_plate(plate_pos, nozzle_pos, Vector2i(0, 1), "WALL_GALE_VENT"))
	for gy in range(2, 11):
		protected[Vector2i(ox + 5, gy)] = true

	var wall_x: int = ox + 11
	for y in range(2, map_h - 2):
		walls[Vector2i(wall_x, y)] = "SOLID_STONE"
	walls.erase(Vector2i(wall_x, 7))
	doors[Vector2i(wall_x, 7)] = {"pos": Vector2i(wall_x, 7), "material": "WOOD", "open": false, "barred": false}

	props.append(_make_boulder("bould_pg_%d_%d" % [depth, c_num], Vector2i(ox + 2, 7)))
	props.append(_make_prism("prism_pg1_%d_%d" % [depth, c_num], Vector2i(ox + 3, fy.call(3))))
	props.append(_make_prism("prism_pg2_%d_%d" % [depth, c_num], Vector2i(ox + 7, fy.call(10))))
	props.append(_make_brazier("braz_pg_%d_%d" % [depth, c_num], "Lit Brazier", Vector2i(ox + 6, 3)))
	props.append(_make_oil_cask("cask_pg_%d_%d" % [depth, c_num], Vector2i(ox + 7, 7)))

	monsters.append(_make_monster("m_pg_a_%d_%d" % [depth, c_num], "Gallery Shield-Warden", "SHIELD_WARDEN", Vector2i(ox + 9, 7), 20 + depth * 3, 6 + depth, 4))
	monsters.append(_make_monster("m_pg_b_%d_%d" % [depth, c_num], "Prism Arc Zealot", "ARC_ZEALOT", Vector2i(ox + 5, 9), 12 + depth * 2, 5 + depth, 1))

	floor_scars.append({"pos": Vector2i(ox + 6, 9), "kind": "RUBBLE"})
	floor_scars.append({"pos": Vector2i(ox + 4, 8), "kind": "BONES"})

	room_meta.append({"name": "Chamber %d/%d · Prism Gallery" % [c_num, tot], "rect": Rect2i(ox, 2, 11, 11), "shape": "ORGANIC"})

static func _stamp_exit_vault(ctx: Dictionary, ox: int, c_num: int) -> Vector2i:
	var depth: int = int(ctx["depth"])
	var fy: Callable = ctx["fy"]
	var walls: Dictionary = ctx["walls"]
	var elevation: Dictionary = ctx["elevation"]
	var carpets: Dictionary = ctx["carpets"]
	var weak_ledges: Dictionary = ctx["weak_ledges"]
	var wall_hazards: Dictionary = ctx["wall_hazards"]
	var floor_scars: Array = ctx["floor_scars"]
	var props: Array = ctx["props"]
	var monsters: Array = ctx["monsters"]
	var room_meta: Array = ctx["room_meta"]
	var tot: int = int(ctx["total_chambers"])

	# ASYMMETRICAL TIERED RUINED SANCTUM DAIS (z=2) with recessed flanking side-aisles!
	for y in range(3, 12):
		for x in range(ox + 5, ox + 11):
			elevation[Vector2i(x, y)] = 2
	for y in range(5, 10):
		elevation[Vector2i(ox + 4, y)] = 2 # Protruding central altar prow!

	# 2 Weak Cliff Lips on the protruding dais shoulders!
	weak_ledges[Vector2i(ox + 4, 5)] = true
	weak_ledges[Vector2i(ox + 4, 9)] = true

	# Rupturable Foundry Oil Pipe in the North sanctum wall overlooking the Boss dais!
	var pipe_pos := Vector2i(ox + 7, 1)
	walls[pipe_pos] = "OIL_PIPE"
	wall_hazards[pipe_pos] = {"kind": "OIL_PIPE", "ruptured": false, "flow_dir": Vector2i(0, 1)}

	var stairs_pos := Vector2i(ox + 10, 7)
	for x in range(ox + 8, ox + 11):
		carpets[Vector2i(x, 7)] = true

	props.append(_make_brazier("braz_v1_%d" % depth, "Vault Brazier", Vector2i(ox + 2, 3)))
	props.append(_make_brazier("braz_v2_%d" % depth, "Vault Brazier", Vector2i(ox + 2, 11)))
	props.append(_make_boulder("bould_v_%d" % depth, Vector2i(ox + 2, 4)))
	props.append(_make_pillar("pillar_v1_%d" % depth, Vector2i(ox + 4, 4)))
	props.append(_make_pillar("pillar_v2_%d" % depth, Vector2i(ox + 6, 9)))
	props.append(_make_oil_cask("cask_v1_%d" % depth, Vector2i(ox + 4, 6)))
	props.append(_make_oil_cask("cask_v2_%d" % depth, Vector2i(ox + 4, 8)))

	if depth >= 12:
		props.append(_make_crown("crown_%d" % depth, Vector2i(ox + 9, 7)))

	if depth % 3 == 0:
		monsters.append({
			"id": "boss_warden_%d" % depth,
			"kind": "MONSTER",
			"archetype": "BOSS",
			"size_tiles": 2,
			"name": "The Crucible Warden",
			"pos": Vector2i(ox + 6, 6),
			"hp": 42 + depth * 5,
			"max_hp": 42 + depth * 5,
			"atk": 8 + depth,
			"eva": 2,
			"armor": 3,
			"xp": 120,
			"alert": "UNWARY",
			"light_color": Color("#f97316"),
			"light_energy": 1.65,
			"light_scale": 3.2,
			"embers": true,
		})
	else:
		monsters.append(_make_monster("m_v_warlord_%d" % depth, "Vault Juggernaut", "FOUNDRY_BRUTE", Vector2i(ox + 6, 7), 24 + depth * 3, 7 + depth, 3))
		monsters.append(_make_monster("m_v_flank_%d" % depth, "Sanctum Marksman", "MARKSMAN", Vector2i(ox + 7, fy.call(4)), 12 + depth * 2, 5 + depth, 1))

	floor_scars.append({"pos": Vector2i(ox + 3, 7), "kind": "SCORCH"})
	floor_scars.append({"pos": Vector2i(ox + 8, 5), "kind": "RUBBLE"})
	floor_scars.append({"pos": Vector2i(ox + 3, 9), "kind": "BONES"})

	room_meta.append({"name": "Chamber %d/%d · Exit Vault" % [c_num, tot], "rect": Rect2i(ox, 2, 12, 11), "shape": "ORGANIC"})
	return stairs_pos

static func _register_protected_anchors(ctx: Dictionary, player_pos: Vector2i, stairs_pos: Vector2i) -> void:
	var protected: Dictionary = ctx["protected"]
	var walls: Dictionary = ctx["walls"]
	var doors: Dictionary = ctx["doors"]
	var props: Array = ctx["props"]
	var monsters: Array = ctx["monsters"]
	var traps: Array = ctx["traps"]
	var carpets: Dictionary = ctx["carpets"]
	var ramps: Dictionary = ctx["ramps"]
	var surfaces: Dictionary = ctx["surfaces"]
	var chasms: Dictionary = ctx["chasms"]
	var weak_ledges: Dictionary = ctx["weak_ledges"]
	var wall_hazards: Dictionary = ctx["wall_hazards"]

	# Protect 3x3 around player & stairs
	for anchor in [player_pos, stairs_pos]:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				protected[anchor + Vector2i(dx, dy)] = true

	# Protect all doors + 2-tile approaches on both sides
	for dp in doors.keys():
		for dx in range(-2, 3):
			for dy in range(-1, 2):
				protected[dp + Vector2i(dx, dy)] = true

	# Protect cracked walls + flanking tiles
	for wp in walls.keys():
		if str(walls[wp]) == "CRACKED_WALL":
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					protected[wp + Vector2i(dx, dy)] = true

	# Protect wall hazards + 2 tiles directly below/in front of them
	for hp in wall_hazards.keys():
		var fdir: Vector2i = wall_hazards[hp].get("flow_dir", Vector2i(0, 1))
		protected[hp] = true
		protected[hp + Vector2i(-1, 0)] = true
		protected[hp + Vector2i(1, 0)] = true
		protected[hp + fdir] = true
		protected[hp + fdir * 2] = true

	# Protect props (plus 1-tile clearance around Boulders, Pillars & Prisms!)
	for pr in props:
		var pp: Vector2i = pr["pos"]
		protected[pp] = true
		for d4 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			protected[pp + d4] = true
		if pr.has("bridge_tiles"):
			for bt in pr["bridge_tiles"]:
				protected[bt] = true
				protected[bt + Vector2i(-1, 0)] = true
				protected[bt + Vector2i(1, 0)] = true

	# Protect monsters (including 2x2 Boss footprint + 1-tile maneuvering ring)
	for m in monsters:
		var mp: Vector2i = m["pos"]
		var sz: int = int(m.get("size_tiles", 1))
		for dy in range(-1, sz + 1):
			for dx in range(-1, sz + 1):
				protected[mp + Vector2i(dx, dy)] = true

	for tr in traps:
		protected[tr["pos"]] = true
		if tr.has("nozzle_pos"):
			var np: Vector2i = tr["nozzle_pos"]
			protected[np] = true
			protected[np + Vector2i(-1, 0)] = true
			protected[np + Vector2i(1, 0)] = true

	for k in carpets.keys(): protected[k] = true
	for k in ramps.keys(): protected[k] = true
	for k in surfaces.keys(): protected[k] = true
	for k in chasms.keys(): protected[k] = true
	for k in weak_ledges.keys():
		protected[k] = true
		protected[k + Vector2i(0, 1)] = true

static func _erode_dungeon_chambers(ctx: Dictionary, chamber_origins: Array[int], player_pos: Vector2i, stairs_pos: Vector2i, rng: RandomNumberGenerator) -> void:
	var walls: Dictionary = ctx["walls"]
	var chasms: Dictionary = ctx["chasms"]
	var doors: Dictionary = ctx["doors"]
	var elevation: Dictionary = ctx["elevation"]
	var protected: Dictionary = ctx["protected"]
	var floor_scars: Array = ctx["floor_scars"]
	var map_w: int = int(ctx["map_w"])
	var map_h: int = int(ctx["map_h"])

	# Collect bridge tiles so BFS verification knows chasms are crossable via the bridge!
	var bridge_set: Dictionary = {}
	for pr in ctx["props"]:
		if pr.has("bridge_tiles"):
			for bt in pr["bridge_tiles"]:
				bridge_set[bt] = true

	# Collect key anchor goals that must remain BFS-reachable from player_pos
	var must_reach: Array[Vector2i] = [stairs_pos]
	for m in ctx["monsters"]:
		must_reach.append(m["pos"])
	for dp in doors.keys():
		must_reach.append(dp)

	var try_add_cavein := func(p: Vector2i) -> bool:
		if p.x <= 1 or p.x >= map_w - 2 or p.y <= 1 or p.y >= map_h - 2:
			return false
		if protected.has(p) or walls.has(p) or chasms.has(p) or doors.has(p):
			return false
		var prev_elev: int = int(elevation.get(p, 1))
		walls[p] = "SOLID_STONE"
		elevation.erase(p)
		if _verify_bfs_connected(player_pos, must_reach, walls, chasms, bridge_set, map_w, map_h):
			return true
		# Roll back immediately if this rockfall would disconnect ANY target!
		walls.erase(p)
		elevation[p] = prev_elev
		return false

	for ci in range(chamber_origins.size()):
		var ox: int = chamber_origins[ci]
		var x_end: int = ox + 10

		# 1) Collapsed Corner Cave-Ins (organic ragged L-wedges breaking up 90° rectangular corners!)
		var corners: Array = [
			[Vector2i(ox, 2), Vector2i(ox + 1, 2), Vector2i(ox, 3)],
			[Vector2i(x_end, 2), Vector2i(x_end - 1, 2), Vector2i(x_end, 3)],
			[Vector2i(ox, 12), Vector2i(ox + 1, 12), Vector2i(ox, 11)],
			[Vector2i(x_end, 12), Vector2i(x_end - 1, 12), Vector2i(x_end, 11)],
		]
		for c_idx in range(corners.size()):
			# Guarantee at least 2 eroded corners per chamber so rooms never look like clean boxes!
			if (c_idx + ci) % 2 == 0 or rng.randf() < 0.62:
				var wedge: Array = corners[c_idx]
				var placed_any: bool = false
				var max_tiles: int = rng.randi_range(2, 3)
				for wi in range(mini(max_tiles, wedge.size())):
					if try_add_cavein.call(wedge[wi]):
						placed_any = true
				# Scatter rubble right beside the collapsed rockfall!
				if placed_any:
					var base_c: Vector2i = wedge[0]
					var inward := Vector2i(1 if base_c.x == ox else -1, 1 if base_c.y == 2 else -1)
					var scar_p: Vector2i = base_c + inward
					if not walls.has(scar_p) and not chasms.has(scar_p):
						floor_scars.append({"pos": scar_p, "kind": "RUBBLE"})

		# 2) Asymmetric Inward Masonry Buttresses / Rock Spurs along north & south walls!
		for _spur in range(2):
			var sx: int = rng.randi_range(ox + 2, x_end - 2)
			var sy: int = 2 if rng.randf() < 0.45 else 12
			var sp := Vector2i(sx, sy)
			if try_add_cavein.call(sp):
				# Occasionally thicken spur horizontally by 1 tile for organic cavern undulations
				if rng.randf() < 0.50:
					try_add_cavein.call(sp + Vector2i(1 if rng.randf() < 0.5 else -1, 0))

		# 3) Recessed Outward Wall Alcoves carved into y=1 (North) or y=13 (South) — undulates the outer dungeon silhouette!
		for alcove_side in [0, 1]:
			if rng.randf() < 0.72:
				var ay: int = 1 if alcove_side == 0 else 13
				var inside_y: int = 2 if alcove_side == 0 else 12
				var ax_start: int = rng.randi_range(ox + 2, x_end - 4)
				var alen: int = rng.randi_range(2, 3)
				var can_carve: bool = true
				for dx in range(alen):
					var ap := Vector2i(ax_start + dx, ay)
					var inside_p := Vector2i(ax_start + dx, inside_y)
					if protected.has(ap) or walls.has(inside_p) or chasms.has(inside_p):
						can_carve = false
						break
					# Skip north alcoves on z=2 terraces so the -20px elevated floor never tucks under the y=0 wall face!
					if ay == 1 and int(elevation.get(inside_p, 1)) >= 2:
						can_carve = false
						break
					# Keep solid masonry framing around any wall hazard or pressure plate nozzle!
					if ctx["wall_hazards"].has(ap) or ctx["wall_hazards"].has(ap + Vector2i(-1, 0)) or ctx["wall_hazards"].has(ap + Vector2i(1, 0)):
						can_carve = false
						break
				if can_carve:
					for dx in range(alen):
						var ap2 := Vector2i(ax_start + dx, ay)
						var inside_p2 := Vector2i(ax_start + dx, inside_y)
						walls.erase(ap2)
						elevation[ap2] = int(elevation.get(inside_p2, 1))

static func _verify_bfs_connected(start: Vector2i, targets: Array[Vector2i], walls: Dictionary, chasms: Dictionary, bridge_set: Dictionary, map_w: int, map_h: int) -> bool:
	if walls.has(start):
		return false
	var visited: Dictionary = {start: true}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for d4 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nxt: Vector2i = cur + d4
			if nxt.x < 1 or nxt.y < 1 or nxt.x >= map_w - 1 or nxt.y >= map_h - 1:
				continue
			if visited.has(nxt):
				continue
			if walls.has(nxt):
				continue
			if chasms.has(nxt) and not bridge_set.has(nxt):
				continue
			visited[nxt] = true
			queue.append(nxt)
	for t in targets:
		if not visited.has(t):
			return false
	return true

static func _make_monster(id: String, nm: String, arch: String, pos: Vector2i, hp: int, atk: int, armor: int) -> Dictionary:
	var spec := {
		"id": id,
		"kind": "MONSTER",
		"archetype": arch,
		"name": nm,
		"pos": pos,
		"hp": hp,
		"max_hp": hp,
		"atk": atk,
		"eva": 3 if arch in ["GOBLIN", "POWDER_BEARER", "MARKSMAN"] else 2,
		"armor": armor,
		"xp": 18 if arch in ["GOBLIN", "POWDER_BEARER", "MARKSMAN"] else 28,
		"alert": "UNWARY",
		"intent": {},
	}
	match arch:
		"POWDER_BEARER":
			spec["volatile_keg"] = true
			spec["oil_dribbles"] = 3
			spec["role_icon"] = "💣"
			spec["role_desc"] = "Volatile Powder Keg: explodes on wall slam, cliff fall, fire, or death!"
		"SHIELD_WARDEN":
			spec["poise_armor"] = true
			spec["metal_conductor"] = true
			spec["shield_dir"] = Vector2i(-1, 0)
			spec["role_icon"] = "🛡"
			spec["role_desc"] = "Iron Bulwark blocks frontal shoves & basic melee. Flank sideways, Acid-melt, freeze Brittle, or Shock!"
		"MARKSMAN":
			spec["ranged_lane"] = true
			spec["role_icon"] = "🎯"
			spec["role_desc"] = "Locks a piercing aim lane for next turn. Sidestep to trigger friendly fire, shatter Pillars, or rupture Pipes!"
		"FOUNDRY_BRUTE":
			spec["poise_armor"] = true
			spec["heavy_mass"] = true
			spec["metal_conductor"] = true
			spec["role_icon"] = "🐂"
			spec["role_desc"] = "Heavy Iron Colossus: telegraphs Bull Charge; shove onto Ice/ramps as a Billiard wrecking ball!"
		"ARC_ZEALOT":
			spec["stack_caster"] = true
			spec["caster_elem"] = "FIRE" if (pos.x % 2 == 0) else "LIGHTNING"
			spec["role_icon"] = "⚡"
			spec["role_desc"] = "Pushes elemental spells onto the LIFO Kinetic Stack! Counter-react or drop a 90° Prism!"
	return spec

static func compute_fov(origin: Vector2i, radius: int, walls: Dictionary, map_w: int, map_h: int, closed_doors: Dictionary = {}) -> Dictionary:
	var vis: Dictionary = {origin: true}
	var rays: int = 136
	for i in range(rays):
		var angle: float = (TAU * float(i)) / float(rays)
		var dx: float = cos(angle)
		var dy: float = sin(angle)
		var cx: float = float(origin.x) + 0.5
		var cy: float = float(origin.y) + 0.5
		for _step in range(radius * 2):
			cx += dx * 0.5
			cy += dy * 0.5
			var gp := Vector2i(int(floor(cx)), int(floor(cy)))
			if gp.x < 0 or gp.y < 0 or gp.x >= map_w or gp.y >= map_h:
				break
			vis[gp] = true
			if walls.has(gp) or closed_doors.has(gp):
				break
	return vis

static func _make_brazier(id: String, nm: String, pos: Vector2i) -> Dictionary:
	return {
		"id": id,
		"kind": "PROP",
		"prop_kind": "BRAZIER",
		"name": nm,
		"pos": pos,
		"hp": 14,
		"max_hp": 14,
		"light_color": Color("#fb923c"),
		"light_energy": 1.8,
		"light_scale": 2.9,
		"embers": true,
	}

static func _make_oil_cask(id: String, pos: Vector2i) -> Dictionary:
	return {"id": id, "kind": "PROP", "prop_kind": "OIL_CASK", "name": "Oil Cask", "pos": pos, "hp": 4, "max_hp": 4}

static func _make_boulder(id: String, pos: Vector2i) -> Dictionary:
	return {"id": id, "kind": "PROP", "prop_kind": "BOULDER", "name": "Rolling Stone Boulder", "pos": pos, "hp": 40, "max_hp": 40}

static func _make_pillar(id: String, pos: Vector2i) -> Dictionary:
	return {"id": id, "kind": "PROP", "prop_kind": "CRUMBLING_PILLAR", "name": "Crumbling Stone Pillar", "pos": pos, "hp": 14, "max_hp": 14}

static func _make_pressure_plate(pos: Vector2i, nozzle_pos: Vector2i, jet_dir: Vector2i, jet_kind: String) -> Dictionary:
	return {
		"pos": pos,
		"kind": "PRESSURE_PLATE",
		"revealed": true,
		"disarmed": false,
		"nozzle_pos": nozzle_pos,
		"jet_dir": jet_dir,
		"jet_kind": jet_kind,
		"node": null,
	}

static func _make_anvil(id: String, pos: Vector2i) -> Dictionary:
	return {"id": id, "kind": "PROP", "prop_kind": "FORGE_ANVIL", "name": "Heavy Iron Anvil", "pos": pos, "hp": 75, "max_hp": 75, "light_color": Color("#f59e0b"), "light_energy": 1.15, "light_scale": 1.8}

static func _make_prism(id: String, pos: Vector2i) -> Dictionary:
	return {"id": id, "kind": "PROP", "prop_kind": "PRISM", "name": "90° Arcane Prism", "orientation": "NE", "pos": pos, "hp": 20, "max_hp": 20, "light_color": Color("#38bdf8"), "light_energy": 1.05, "light_scale": 1.7}

static func _make_shrine(id: String, pos: Vector2i) -> Dictionary:
	return {"id": id, "kind": "PROP", "prop_kind": "SHRINE", "name": "Leyline Shrine", "used": false, "pos": pos, "hp": 48, "max_hp": 48, "light_color": Color("#c084fc"), "light_energy": 1.35, "light_scale": 2.1}

static func _make_crown(id: String, pos: Vector2i) -> Dictionary:
	return {"id": id, "kind": "PROP", "prop_kind": "CROWN", "name": "Crown of the Crucible", "pos": pos, "hp": 120, "max_hp": 120, "light_color": Color("#fde047"), "light_energy": 1.9, "light_scale": 2.8, "embers": true}
