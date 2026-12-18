extends RefCounted
class_name MapMakerStamps

## Kinetic Crucible — Reusable Contraption Stamp Library, Marquee Extraction,
## Lossless Rotation/Mirror Engine & Export-Safe `user://stamps/` Persistence.

const Schema = preload("res://scripts/MapSchema.gd")
const USER_STAMPS_DIR := "user://stamps"

# ------------------------------------------------------------------------------
# Built-In Rubric-v4.1-Verified Contraption Stamps (12)
# ------------------------------------------------------------------------------

static func get_builtin_stamps() -> Array[Dictionary]:
	return [
		_stamp_piston_gallop_3beat(),
		_stamp_saw_cross_flame(),
		_stamp_ore_shuttle_ferry(),
		_stamp_counterweight_hoist(),
		_stamp_oil_spillway_killbox(),
		_stamp_vitriol_quench_sump(),
		_stamp_prism_pylon_relay(),
		_stamp_overstoke_foundry_core(),
		_stamp_chandelier_ambush(),
		_stamp_framed_lockhouse_vault(),
		_stamp_double_tier_terrace(),
		_stamp_waterfall_flume_drop(),
	]

static func get_builtin_stamp_by_id(stamp_id: String) -> Dictionary:
	for st in get_builtin_stamps():
		if str(st.get("id", "")) == stamp_id:
			return st.duplicate(true)
	return {}

static func _empty_stamp(id_s: String, label_s: String, desc_s: String, w: int, h: int, chapters_in: Array, role_s: String = "Contraption") -> Dictionary:
	var chaps: Array[int] = []
	for c in chapters_in:
		chaps.append(int(c))
	var tiles: Array[Dictionary] = []
	var obs: Array[Dictionary] = []
	var props: Array[Dictionary] = []
	var mons: Array[Dictionary] = []
	var traps: Array[Dictionary] = []
	var chans: Array[Dictionary] = []
	var scenics: Array[Dictionary] = []
	var decors: Array[Dictionary] = []
	var scars: Array[Dictionary] = []
	var flumes: Array[Dictionary] = []
	return {
		"id": id_s,
		"label": label_s,
		"desc": desc_s,
		"w": w,
		"h": h,
		"chapters": chaps,
		"role": role_s,
		"tiles": tiles,
		"obstacles": obs,
		"props": props,
		"monsters": mons,
		"traps": traps,
		"chandeliers": chans,
		"scenic_landmarks": scenics,
		"decor_props": decors,
		"floor_scars": scars,
		"waterfall_flumes": flumes,
	}

static func _fill_tile_grid(w: int, h: int, default_elev: int = 1) -> Dictionary:
	var grid: Dictionary = {}
	for y in range(h):
		for x in range(w):
			var p := Vector2i(x, y)
			grid[p] = {"pos": p, "elev": default_elev}
	return grid

static func _grid_to_tiles(grid: Dictionary, w: int, h: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for y in range(h):
		for x in range(w):
			var p := Vector2i(x, y)
			if grid.has(p):
				out.append(grid[p] as Dictionary)
	return out

static func _make_obs(id_s: String, kind_s: String, pos: Vector2i, dir: Vector2i, length: int, period: float, active_dur: float, phase: float, damage: int, sw_pos: Vector2i = Vector2i(-1, -1), start_open: bool = false) -> Dictionary:
	return {
		"id": id_s,
		"kind": kind_s,
		"pos": pos,
		"dir": dir,
		"length": length,
		"period": period,
		"active_dur": active_dur,
		"phase": phase,
		"damage": damage,
		"linked_switch_pos": sw_pos,
		"start_open": start_open,
		"min_diff": 1,
		"max_diff": 3,
	}

static func _make_prop(id_s: String, kind_s: String, name_s: String, pos: Vector2i, orientation: String = "NE") -> Dictionary:
	return {
		"id": id_s,
		"prop_kind": kind_s,
		"name": name_s,
		"pos": pos,
		"orientation": orientation,
		"min_diff": 1,
		"max_diff": 3,
	}

static func _stamp_piston_gallop_3beat() -> Dictionary:
	# 7x3: 3 staggered FORGE_PISTONs (P=3.3s, phase=0.0/1.1/2.2) + jam BOULDER + steam grates
	var w := 7
	var h := 3
	var st: Dictionary = _empty_stamp(
		"piston_gallop_3beat",
		"Piston Gallop (3-Beat)",
		"Three staggered Forge Pistons (3.3s gallop, 0 / 1.1 / 2.2s) with a jam Boulder and steam grates.",
		w, h, [5, 6], "Hazard"
	)
	var g: Dictionary = _fill_tile_grid(w, h, 1)
	for wp in [Vector2i(2, 0), Vector2i(4, 0), Vector2i(2, 2), Vector2i(4, 2)]:
		(g[wp] as Dictionary)["wall"] = "SOLID_STONE"
	for gp in [Vector2i(2, 1), Vector2i(4, 1)]:
		(g[gp] as Dictionary)["grate"] = {"steam": true}
	st["tiles"] = _grid_to_tiles(g, w, h)
	var obs: Array[Dictionary] = [
		_make_obs("piston_1", "FORGE_PISTON", Vector2i(1, 1), Vector2i(0, 1), 1, 3.3, 0.68, 0.0, 12),
		_make_obs("piston_2", "FORGE_PISTON", Vector2i(3, 1), Vector2i(0, 1), 1, 3.3, 0.68, 1.1, 12),
		_make_obs("piston_3", "FORGE_PISTON", Vector2i(5, 1), Vector2i(0, 1), 1, 3.3, 0.68, 2.2, 12),
	]
	st["obstacles"] = obs
	var props: Array[Dictionary] = [
		_make_prop("jam_boulder", "BOULDER", "Jamming Ore Boulder", Vector2i(1, 0)),
	]
	st["props"] = props
	var scars: Array[Dictionary] = [
		{"pos": Vector2i(1, 1), "kind": "RUBBLE"},
		{"pos": Vector2i(3, 1), "kind": "RUBBLE"},
		{"pos": Vector2i(5, 1), "kind": "RUBBLE"},
	]
	st["floor_scars"] = scars
	return st

static func _stamp_saw_cross_flame() -> Dictionary:
	# 7x5: 4-tile chasm (x=1..4) + solid rims (x=0, x=5..6) + rideable SAW_TRACK (L=6, P=3.2s) + perpendicular FLAME_VENT
	var w := 7
	var h := 5
	var st: Dictionary = _empty_stamp(
		"saw_cross_flame",
		"Saw Cross-Flame Span",
		"4-tile chasm with solid rims, rideable Saw Track (L=6, P=3.2s Apex-fair), and perpendicular Flame Vent.",
		w, h, [5, 6], "Traversal"
	)
	var g: Dictionary = _fill_tile_grid(w, h, 1)
	for y in range(1, h):
		for x in range(1, 5):
			var td: Dictionary = g[Vector2i(x, y)]
			td["chasm"] = true
			td["elev"] = 0
	for wp in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(4, 0)]:
		(g[wp] as Dictionary)["wall"] = "SOLID_STONE"
	# (3, 0) stays open z=1 emitter deck flanked by walls so it never acts as a free walk bypass
	(g[Vector2i(3, 0)] as Dictionary)["grate"] = {"steam": true}
	st["tiles"] = _grid_to_tiles(g, w, h)
	var obs: Array[Dictionary] = [
		_make_obs("saw_span", "SAW_TRACK", Vector2i(0, 2), Vector2i(1, 0), 6, 3.2, 1.4, 0.0, 7),
		_make_obs("flame_cross", "FLAME_VENT", Vector2i(3, 0), Vector2i(0, 1), 4, 3.2, 0.95, 1.4, 6),
	]
	st["obstacles"] = obs
	var scars: Array[Dictionary] = [
		{"pos": Vector2i(3, 0), "kind": "SCORCH"},
	]
	st["floor_scars"] = scars
	return st

static func _stamp_ore_shuttle_ferry() -> Dictionary:
	# 7x4: 4-tile chasm (x=2..5) + solid rims (x=0..1, x=6) + RAIL_SHUTTLE (L=6, active=0.95s) + hold switch + OIL_CASK
	var w := 7
	var h := 4
	var st: Dictionary = _empty_stamp(
		"ore_shuttle_ferry",
		"Ore Shuttle Ferry",
		"4-tile chasm crossed by an Apex-fair Rail Shuttle (L=6, dwell 0.95s), linked hold switch, and cargo Oil Cask.",
		w, h, [1, 2, 3, 4, 5, 6], "Traversal"
	)
	var g: Dictionary = _fill_tile_grid(w, h, 1)
	for y in range(h):
		for x in range(2, 6):
			var td: Dictionary = g[Vector2i(x, y)]
			td["chasm"] = true
			td["elev"] = 0
	st["tiles"] = _grid_to_tiles(g, w, h)
	var obs: Array[Dictionary] = [
		_make_obs("ore_shuttle", "RAIL_SHUTTLE", Vector2i(1, 2), Vector2i(1, 0), 6, 5.0, 0.95, 0.0, 0, Vector2i(0, 2), false),
	]
	st["obstacles"] = obs
	var props: Array[Dictionary] = [
		_make_prop("shuttle_cask", "OIL_CASK", "Shuttle Cargo Cask", Vector2i(1, 1)),
	]
	st["props"] = props
	return st

static func _stamp_counterweight_hoist() -> Dictionary:
	# 5x5: z=3 upper balcony (y=0..1) + carved shaft FORGE_HOIST (2,2, active=1.0s) + z=1 lower landing (y=3..4)
	var w := 5
	var h := 5
	var st: Dictionary = _empty_stamp(
		"counterweight_hoist",
		"Counterweight Hoist",
		"Framed vertical Forge Hoist shaft linking a z=1 lower dock to a z=3 upper overlook (1.0s Apex-fair dwell).",
		w, h, [1, 2, 3, 4, 5, 6], "Vertical"
	)
	var g: Dictionary = _fill_tile_grid(w, h, 1)
	for y in range(0, 2):
		for x in range(w):
			(g[Vector2i(x, y)] as Dictionary)["elev"] = 3
	(g[Vector2i(0, 2)] as Dictionary)["elev"] = 3
	(g[Vector2i(4, 2)] as Dictionary)["elev"] = 3
	(g[Vector2i(1, 2)] as Dictionary)["wall"] = "SOLID_STONE"
	(g[Vector2i(3, 2)] as Dictionary)["wall"] = "SOLID_STONE"
	(g[Vector2i(2, 2)] as Dictionary)["elev"] = 1
	(g[Vector2i(2, 3)] as Dictionary)["grate"] = {"steam": true}
	st["tiles"] = _grid_to_tiles(g, w, h)
	var obs: Array[Dictionary] = [
		_make_obs("cw_hoist", "FORGE_HOIST", Vector2i(2, 2), Vector2i(0, -1), 2, 5.0, 1.0, 0.2, 0, Vector2i(1, 3), false),
	]
	st["obstacles"] = obs
	var scars: Array[Dictionary] = [
		{"pos": Vector2i(1, 3), "kind": "RUBBLE"},
		{"pos": Vector2i(3, 3), "kind": "RUBBLE"},
	]
	st["floor_scars"] = scars
	return st

static func _stamp_oil_spillway_killbox() -> Dictionary:
	# 7x6: z=2 lip + OIL_PIPE + downhill z=0 basin + BRAZIER + PRESSURE_PLATE -> WALL_FLAME_JET
	var w := 7
	var h := 6
	var st: Dictionary = _empty_stamp(
		"oil_spillway_killbox",
		"Oil Spillway Killbox",
		"Elevated z=2 Oil Pipe pouring into a sunken z=0 slick basin armed with a Pressure Plate Flame Jet and Brazier.",
		w, h, [2, 5, 6], "Synergy"
	)
	var g: Dictionary = _fill_tile_grid(w, h, 1)
	for x in range(w):
		(g[Vector2i(x, 0)] as Dictionary)["elev"] = 2
		(g[Vector2i(x, 1)] as Dictionary)["elev"] = 2
	(g[Vector2i(2, 0)] as Dictionary)["wall"] = "SOLID_STONE"
	(g[Vector2i(4, 0)] as Dictionary)["wall"] = "SOLID_STONE"
	(g[Vector2i(3, 0)] as Dictionary)["wall"] = "OIL_PIPE"
	(g[Vector2i(3, 0)] as Dictionary)["wall_hazard"] = {"kind": "OIL_PIPE", "flow_dir": Vector2i(0, 1)}
	# Side downhill ramps with flat thresholds (y=1 z=2 -> y=2 ramp z=1 -> y=3 z=1)
	(g[Vector2i(1, 2)] as Dictionary)["ramp"] = Vector2i(0, 1)
	(g[Vector2i(5, 2)] as Dictionary)["ramp"] = Vector2i(0, 1)
	# Sunken z=0 quench/oil basin
	for y in range(2, 5):
		for x in range(2, 5):
			(g[Vector2i(x, y)] as Dictionary)["elev"] = 0
	for op in [Vector2i(3, 2), Vector2i(3, 3), Vector2i(2, 3)]:
		var td: Dictionary = g[op]
		td["surface"] = "OIL"
		td["liquid_vol"] = 2
	(g[Vector2i(4, 3)] as Dictionary)["grate"] = {"steam": true}
	# Nozzle stub wall on south lip
	(g[Vector2i(3, 5)] as Dictionary)["wall"] = "SOLID_STONE"
	st["tiles"] = _grid_to_tiles(g, w, h)
	var props: Array[Dictionary] = [
		# Safely outside 3x3 of oil tiles so it never auto-ignites idle, within 6t LOS for Oil+Fire
		_make_prop("spill_brazier", "BRAZIER", "Spillway Ignition Brazier", Vector2i(0, 4)),
	]
	st["props"] = props
	var traps: Array[Dictionary] = [
		{
			"pos": Vector2i(3, 4),
			"kind": "PRESSURE_PLATE",
			"nozzle_pos": Vector2i(3, 5),
			"jet_dir": Vector2i(0, -1),
			"jet_kind": "WALL_FLAME_JET",
			"revealed": true,
			"min_diff": 1,
			"max_diff": 3,
		},
	]
	st["traps"] = traps
	var scars: Array[Dictionary] = [
		{"pos": Vector2i(3, 4), "kind": "SCORCH"},
		{"pos": Vector2i(2, 4), "kind": "SCORCH"},
	]
	st["floor_scars"] = scars
	return st

static func _stamp_vitriol_quench_sump() -> Dictionary:
	# 7x5: z=0 acid/water dual basin + WATER_GRATE + DRAWBRIDGE span + FORGE_ANVIL + floor grates
	var w := 7
	var h := 5
	var st: Dictionary = _empty_stamp(
		"vitriol_quench_sump",
		"Vitriol Quench Sump",
		"Dual sunken z=0 Water/Acid sump split by a Drawbridge drain trench, Water Grate, conductive Anvil, and grates.",
		w, h, [3, 5, 6], "Synergy"
	)
	var g: Dictionary = _fill_tile_grid(w, h, 1)
	for wp in [Vector2i(1, 0), Vector2i(3, 0), Vector2i(4, 0)]:
		(g[wp] as Dictionary)["wall"] = "SOLID_STONE"
	(g[Vector2i(2, 0)] as Dictionary)["wall"] = "WATER_GRATE"
	(g[Vector2i(2, 0)] as Dictionary)["wall_hazard"] = {"kind": "WATER_GRATE", "flow_dir": Vector2i(0, 1)}
	for y in range(1, h):
		for x in range(1, 6):
			(g[Vector2i(x, y)] as Dictionary)["elev"] = 0
		# Central narrow drain trench (except bridge deck at (3, 2))
		if y != 2:
			(g[Vector2i(3, y)] as Dictionary)["chasm"] = true
	(g[Vector2i(3, 2)] as Dictionary)["elev"] = 1
	for wp in [Vector2i(1, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(2, 2), Vector2i(1, 3), Vector2i(2, 3)]:
		var td_w: Dictionary = g[wp]
		td_w["surface"] = "WET"
		td_w["liquid_vol"] = 2
	for ap in [Vector2i(4, 1), Vector2i(5, 1), Vector2i(4, 2), Vector2i(5, 2), Vector2i(4, 3), Vector2i(5, 3)]:
		var td_a: Dictionary = g[ap]
		td_a["surface"] = "ACID"
		td_a["liquid_vol"] = 2
	for gp in [Vector2i(1, 4), Vector2i(2, 4), Vector2i(4, 4), Vector2i(5, 4)]:
		(g[gp] as Dictionary)["grate"] = {"steam": true}
	st["tiles"] = _grid_to_tiles(g, w, h)
	var obs: Array[Dictionary] = [
		_make_obs("sump_bridge", "DRAWBRIDGE", Vector2i(3, 2), Vector2i(1, 0), 1, 4.4, 2.2, 0.0, 0, Vector2i(0, 2), false),
	]
	st["obstacles"] = obs
	var props: Array[Dictionary] = [
		_make_prop("sump_anvil", "FORGE_ANVIL", "Conductive Quench Anvil", Vector2i(1, 2)),
	]
	st["props"] = props
	var scars: Array[Dictionary] = [
		{"pos": Vector2i(4, 4), "kind": "BONES"},
	]
	st["floor_scars"] = scars
	return st

static func _stamp_prism_pylon_relay() -> Dictionary:
	# 7x5: 2 aligned 90-deg PRISMs (SE/SW) + WET conductive strip + SHOCK_COIL (P=3.6s)
	var w := 7
	var h := 5
	var st: Dictionary = _empty_stamp(
		"prism_pylon_relay",
		"Prism Pylon Relay",
		"Twin aligned 90-deg Sapphire Prisms (SE/SW) over a recessed conductive Water channel and 3.6s Shock Coil.",
		w, h, [4, 5, 6], "Synergy"
	)
	var g: Dictionary = _fill_tile_grid(w, h, 1)
	for x in range(1, 6):
		var td: Dictionary = g[Vector2i(x, 3)]
		td["elev"] = 0
		td["surface"] = "WET"
		td["liquid_vol"] = 2
	(g[Vector2i(3, 1)] as Dictionary)["grate"] = {"steam": true}
	st["tiles"] = _grid_to_tiles(g, w, h)
	var obs: Array[Dictionary] = [
		_make_obs("relay_coil", "SHOCK_COIL", Vector2i(2, 2), Vector2i(1, 0), 3, 3.6, 0.95, 0.0, 6),
	]
	st["obstacles"] = obs
	var props: Array[Dictionary] = [
		_make_prop("relay_prism_w", "PRISM", "Relay Prism West", Vector2i(1, 1), "SE"),
		_make_prop("relay_prism_e", "PRISM", "Relay Prism East", Vector2i(5, 1), "SW"),
	]
	st["props"] = props
	return st

static func _stamp_overstoke_foundry_core() -> Dictionary:
	# 9x6: BLAST_FURNACE + BELLOWS_RIG + BELLOWS_DAMPER + SLAG_CHANNEL + CASTING_BED + SLAG_SEALED_GATE
	var w := 9
	var h := 6
	var st: Dictionary = _empty_stamp(
		"overstoke_foundry_core",
		"Over-Stoke Foundry Core",
		"Complete smelting cell: Bellows Rig, Blast Furnace, Over-Stoke Throttle, Slag Channels, Casting Bed & Slag Bulkhead.",
		w, h, [5, 6], "Setpiece"
	)
	var g: Dictionary = _fill_tile_grid(w, h, 1)
	for wp in [Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0), Vector2i(7, 1), Vector2i(7, 3)]:
		(g[wp] as Dictionary)["wall"] = "SOLID_STONE"
	(g[Vector2i(1, 3)] as Dictionary)["grate"] = {"steam": true}
	st["tiles"] = _grid_to_tiles(g, w, h)
	var obs: Array[Dictionary] = [
		_make_obs("core_damper", "BELLOWS_DAMPER", Vector2i(2, 1), Vector2i(1, 0), 4, 6.5, 1.6, 0.0, 0),
		_make_obs("core_slag_gate", "SLAG_SEALED_GATE", Vector2i(7, 2), Vector2i(1, 0), 1, 4.0, 2.0, 0.0, 0, Vector2i(-1, -1), false),
	]
	st["obstacles"] = obs
	var scenics: Array[Dictionary] = [
		{"kind": "BELLOWS_RIG", "pos": Vector2i(1, 0), "dir": Vector2i(1, 0), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
		{"kind": "BLAST_FURNACE", "pos": Vector2i(3, 0), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
		{"kind": "SLAG_CHANNEL", "pos": Vector2i(3, 1), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0, "length": 2},
		{"kind": "CASTING_BED", "pos": Vector2i(3, 2), "dir": Vector2i(0, 1), "color_kind": "GOLD", "axis": "Z", "scale": 1.0},
		{"kind": "SLAG_CHANNEL", "pos": Vector2i(4, 2), "dir": Vector2i(1, 0), "color_kind": "GOLD", "axis": "X", "scale": 1.0, "length": 3},
	]
	st["scenic_landmarks"] = scenics
	var scars: Array[Dictionary] = [
		{"pos": Vector2i(3, 2), "kind": "SCORCH"},
		{"pos": Vector2i(5, 2), "kind": "SCORCH"},
		{"pos": Vector2i(2, 3), "kind": "RUBBLE"},
	]
	st["floor_scars"] = scars
	return st

static func _stamp_chandelier_ambush() -> Dictionary:
	# 6x5: Chandelier + safe flanking winch_pos (3.0t >= 2.2t clear of patrol) + OIL_CASK + GOBLIN patrol loop
	var w := 6
	var h := 5
	var st: Dictionary = _empty_stamp(
		"chandelier_ambush",
		"Chandelier Ambush",
		"Suspended chandelier rigged to a safe flanking winch (3.0t stealth clearance) over an Oil Cask and sentry loop.",
		w, h, [1, 2, 3, 4, 6], "Setpiece"
	)
	var g: Dictionary = _fill_tile_grid(w, h, 1)
	for cp in [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2)]:
		(g[cp] as Dictionary)["carpet"] = true
	st["tiles"] = _grid_to_tiles(g, w, h)
	var chans: Array[Dictionary] = [
		{"id": "ambush_chan", "pos": Vector2i(3, 2), "winch_pos": Vector2i(0, 2), "min_diff": 1, "max_diff": 3},
	]
	st["chandeliers"] = chans
	var props: Array[Dictionary] = [
		_make_prop("ambush_cask", "OIL_CASK", "Ambush Pitch Cask", Vector2i(2, 2)),
	]
	st["props"] = props
	var mons: Array[Dictionary] = [
		{
			"id": "ambush_sentry",
			"name": "Lantern Sentry",
			"archetype": "GOBLIN",
			"pos": Vector2i(3, 1),
			"hp": 12,
			"atk": 4,
			"armor": 1,
			"is_overseer": false,
			"patrol_pts": [Vector2i(3, 1), Vector2i(4, 1), Vector2i(4, 3), Vector2i(3, 3)],
			"min_diff": 1,
			"max_diff": 3,
		},
	]
	st["monsters"] = mons
	return st

static func _stamp_framed_lockhouse_vault() -> Dictionary:
	# 7x5: Walled chamber + framed WINCH_GATE + counterweight switch + IRON door (east) + SEAL_LOCK valve
	var w := 7
	var h := 5
	var st: Dictionary = _empty_stamp(
		"framed_lockhouse_vault",
		"Framed Lockhouse Vault",
		"Walled security vault with framed Winch Gate, linked counterweight switch, Iron exit door, and Seal Lock Valve.",
		w, h, [1, 2, 3, 4, 5, 6], "Vault"
	)
	var g: Dictionary = _fill_tile_grid(w, h, 1)
	for x in range(2, w):
		(g[Vector2i(x, 0)] as Dictionary)["wall"] = "SOLID_STONE"
		(g[Vector2i(x, 4)] as Dictionary)["wall"] = "SOLID_STONE"
	for y in range(1, 4):
		if y != 2:
			(g[Vector2i(2, y)] as Dictionary)["wall"] = "SOLID_STONE"
			(g[Vector2i(6, y)] as Dictionary)["wall"] = "SOLID_STONE"
	(g[Vector2i(6, 2)] as Dictionary)["door"] = {"material": "IRON", "open": false, "barred": false, "min_diff": 1, "max_diff": 3}
	st["tiles"] = _grid_to_tiles(g, w, h)
	var obs: Array[Dictionary] = [
		_make_obs("vault_gate", "WINCH_GATE", Vector2i(2, 2), Vector2i(1, 0), 1, 5.0, 2.5, 0.0, 0, Vector2i(0, 1), false),
		_make_obs("vault_seal", "SEAL_LOCK", Vector2i(4, 2), Vector2i(0, 1), 1, 1.25, 1.25, 0.0, 0),
	]
	st["obstacles"] = obs
	var decors: Array[Dictionary] = [
		{"pos": Vector2i(5, 1), "kind": "WEAPON_RACK", "offset": Vector2(4.0, -4.0)},
	]
	st["decor_props"] = decors
	var scars: Array[Dictionary] = [
		{"pos": Vector2i(3, 3), "kind": "RUBBLE"},
	]
	st["floor_scars"] = scars
	return st

static func _stamp_double_tier_terrace() -> Dictionary:
	# 7x5: z=2 overlook + WEAK_LEDGE lip over z=0 drop + stone ramp with flat thresholds + BONES/RUBBLE scars
	var w := 7
	var h := 5
	var st: Dictionary = _empty_stamp(
		"double_tier_terrace",
		"Double-Tier Terrace",
		"Elevated z=2 overlook with Weak Ledge drop lips over a z=0 pit, flat-threshold ramp, and debris scars.",
		w, h, [1, 2, 3, 4, 5, 6], "Vertical"
	)
	var g: Dictionary = _fill_tile_grid(w, h, 1)
	for y in range(0, 3):
		for x in range(w):
			(g[Vector2i(x, y)] as Dictionary)["elev"] = 2
	for y in range(3, h):
		for x in range(0, 4):
			(g[Vector2i(x, y)] as Dictionary)["elev"] = 0
	for wlp in [Vector2i(1, 2), Vector2i(2, 2)]:
		(g[wlp] as Dictionary)["weak_ledge"] = true
	# Ramp at (5, 2): flat z=2 threshold (5,1), ramp z=1 (5,2) dir=(0,1), flat z=1 landing (5,3)
	(g[Vector2i(5, 2)] as Dictionary)["elev"] = 1
	(g[Vector2i(5, 2)] as Dictionary)["ramp"] = Vector2i(0, 1)
	st["tiles"] = _grid_to_tiles(g, w, h)
	var scars: Array[Dictionary] = [
		{"pos": Vector2i(2, 3), "kind": "BONES"},
		{"pos": Vector2i(1, 3), "kind": "RUBBLE"},
		{"pos": Vector2i(4, 3), "kind": "RUBBLE"},
	]
	st["floor_scars"] = scars
	return st

static func _stamp_waterfall_flume_drop() -> Dictionary:
	# 5x7: z=3 -> z=0 terraced drop + WATER_GRATE + SCENIC_WATERFALL + waterfall_flumes entry/landing
	var w := 5
	var h := 7
	var st: Dictionary = _empty_stamp(
		"waterfall_flume_drop",
		"Waterfall Flume Drop",
		"Terraced z=3 to z=0 aqueduct cascade with Water Grate, Scenic Waterfall, and rideable flume landing pool.",
		w, h, [1, 3, 5], "Vertical"
	)
	var g: Dictionary = _fill_tile_grid(w, h, 1)
	for y in range(h):
		var row_e: int = 3
		if y <= 2:
			row_e = 3
		elif y == 3:
			row_e = 2
		elif y == 4:
			row_e = 1
		else:
			row_e = 0
		for x in range(w):
			(g[Vector2i(x, y)] as Dictionary)["elev"] = row_e
	(g[Vector2i(1, 0)] as Dictionary)["wall"] = "SOLID_STONE"
	(g[Vector2i(3, 0)] as Dictionary)["wall"] = "SOLID_STONE"
	(g[Vector2i(2, 0)] as Dictionary)["wall"] = "WATER_GRATE"
	(g[Vector2i(2, 0)] as Dictionary)["wall_hazard"] = {"kind": "WATER_GRATE", "flow_dir": Vector2i(0, 1)}
	for wp in [Vector2i(2, 1), Vector2i(2, 2), Vector2i(1, 5), Vector2i(2, 5), Vector2i(3, 5), Vector2i(2, 6)]:
		var td: Dictionary = g[wp]
		td["surface"] = "WET"
		td["liquid_vol"] = 2
	st["tiles"] = _grid_to_tiles(g, w, h)
	var scenics: Array[Dictionary] = [
		{"kind": "SPILLWAY_GUTTER", "pos": Vector2i(2, 1), "dir": Vector2i(0, 1), "color_kind": "SAPPHIRE", "axis": "Z", "scale": 1.0, "length": 2},
		{"kind": "SCENIC_WATERFALL", "pos": Vector2i(2, 2), "dir": Vector2i(0, 1), "color_kind": "SAPPHIRE", "axis": "Z", "scale": 1.0},
	]
	st["scenic_landmarks"] = scenics
	var flumes: Array[Dictionary] = [
		{
			"id": "flume_drop",
			"source_hazard": Vector2i(2, 0),
			"entry_tiles": [Vector2i(2, 1), Vector2i(2, 2)],
			"waypoints": [Vector2i(2, 2), Vector2i(2, 3), Vector2i(2, 4), Vector2i(2, 5)],
			"landing_tile": Vector2i(2, 5),
		},
	]
	st["waterfall_flumes"] = flumes
	return st

# ------------------------------------------------------------------------------
# Marquee Region Extraction
# ------------------------------------------------------------------------------

static func _clamp_local(p: Vector2i, w: int, h: int) -> Vector2i:
	return Vector2i(clampi(p.x, 0, maxi(0, w - 1)), clampi(p.y, 0, maxi(0, h - 1)))

static func extract_region(doc: Dictionary, rect: Rect2i, label: String = "Selection") -> Dictionary:
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var r: Rect2i = Rect2i(0, 0, mw, mh).intersection(rect.abs())
	var chap: int = Schema.get_chapter_for_depth(int(doc.get("biome_depth", 1)))
	var clean_label: String = label.strip_edges() if label.strip_edges() != "" else "Selection"
	var slug_id: String = Schema.sanitize_slug(clean_label)
	if r.size.x <= 0 or r.size.y <= 0:
		return _empty_stamp(slug_id, clean_label, "Empty selection.", 0, 0, [chap], "Custom")

	var ox: int = r.position.x
	var oy: int = r.position.y
	var w: int = r.size.x
	var h: int = r.size.y
	var rel := Vector2i(ox, oy)
	var st: Dictionary = _empty_stamp(slug_id, clean_label, "Extracted %dx%d region." % [w, h], w, h, [chap], "Custom")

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
	var liquid_vol: Dictionary = doc.get("liquid_volume", {})
	var air_gases: Dictionary = doc.get("air_gases_init", {})

	var tiles: Array[Dictionary] = []
	for y in range(oy, oy + h):
		for x in range(ox, ox + w):
			var wp := Vector2i(x, y)
			var lp: Vector2i = wp - rel
			var td: Dictionary = {"pos": lp, "elev": int(elev.get(wp, 1))}
			if wall_hazards.has(wp):
				var wh0: Dictionary = (wall_hazards[wp] as Dictionary).duplicate(true)
				var wk: String = str(wh0.get("kind", "WATER_GRATE"))
				td["wall"] = wk
				td["wall_hazard"] = {"kind": wk, "flow_dir": wh0.get("flow_dir", Vector2i(0, 1)) as Vector2i}
			elif walls.has(wp):
				td["wall"] = str(walls[wp])
			if chasms.has(wp):
				td["chasm"] = true
			if bridges.has(wp):
				td["bridge"] = true
			if ramps.has(wp):
				td["ramp"] = ramps[wp] as Vector2i
			if weak_ledges.has(wp):
				td["weak_ledge"] = true
			if doors.has(wp):
				td["door"] = (doors[wp] as Dictionary).duplicate(true)
			if carpets.has(wp):
				td["carpet"] = true
			if floor_grates.has(wp):
				var gr0: Variant = floor_grates[wp]
				td["grate"] = (gr0 as Dictionary).duplicate(true) if gr0 is Dictionary else {"steam": true}
			if surfaces.has(wp):
				td["surface"] = str(surfaces[wp])
				td["liquid_vol"] = int(liquid_vol.get(wp, 2))
			if air_gases.has(wp):
				td["gas"] = int(air_gases[wp])
			tiles.append(td)
	st["tiles"] = tiles

	var obs_out: Array[Dictionary] = []
	for ob_raw in doc.get("obstacles", []):
		var ob0: Dictionary = ob_raw as Dictionary
		var op: Vector2i = ob0.get("pos", Vector2i(-1, -1))
		if not r.has_point(op):
			continue
		var ob_c: Dictionary = ob0.duplicate(true)
		ob_c["pos"] = op - rel
		var sw: Vector2i = ob0.get("linked_switch_pos", Vector2i(-1, -1))
		if sw != Vector2i(-1, -1) and r.has_point(sw):
			ob_c["linked_switch_pos"] = sw - rel
		else:
			ob_c["linked_switch_pos"] = Vector2i(-1, -1)
		obs_out.append(ob_c)
	st["obstacles"] = obs_out

	var props_out: Array[Dictionary] = []
	for pr_raw in doc.get("props", []):
		var pr0: Dictionary = pr_raw as Dictionary
		var pp: Vector2i = pr0.get("pos", Vector2i(-1, -1))
		if not r.has_point(pp):
			continue
		var pr_c: Dictionary = pr0.duplicate(true)
		pr_c["pos"] = pp - rel
		props_out.append(pr_c)
	st["props"] = props_out

	var mons_out: Array[Dictionary] = []
	for m_raw in doc.get("monsters", []):
		var m0: Dictionary = m_raw as Dictionary
		var mp: Vector2i = m0.get("pos", Vector2i(-1, -1))
		if not r.has_point(mp):
			continue
		var m_c: Dictionary = m0.duplicate(true)
		m_c["pos"] = mp - rel
		var ppts: Array = []
		for pt_raw in m0.get("patrol_pts", []):
			var pt: Vector2i = pt_raw as Vector2i
			if r.has_point(pt):
				ppts.append(pt - rel)
		m_c["patrol_pts"] = ppts
		mons_out.append(m_c)
	st["monsters"] = mons_out

	var traps_out: Array[Dictionary] = []
	for tr_raw in doc.get("traps", []):
		var tr0: Dictionary = tr_raw as Dictionary
		var tp: Vector2i = tr0.get("pos", Vector2i(-1, -1))
		if not r.has_point(tp):
			continue
		var tr_c: Dictionary = tr0.duplicate(true)
		tr_c["pos"] = tp - rel
		if tr0.has("nozzle_pos"):
			var noz: Vector2i = tr0.get("nozzle_pos", Vector2i(-1, -1))
			if noz != Vector2i(-1, -1) and r.has_point(noz):
				tr_c["nozzle_pos"] = noz - rel
			else:
				tr_c.erase("nozzle_pos")
				tr_c.erase("jet_dir")
				tr_c.erase("jet_kind")
		traps_out.append(tr_c)
	st["traps"] = traps_out

	var chans_out: Array[Dictionary] = []
	for ch_raw in doc.get("chandeliers", []):
		var ch0: Dictionary = ch_raw as Dictionary
		var cp: Vector2i = ch0.get("pos", Vector2i(-1, -1))
		if not r.has_point(cp):
			continue
		var ch_c: Dictionary = ch0.duplicate(true)
		ch_c["pos"] = cp - rel
		var wp_c: Vector2i = ch0.get("winch_pos", cp)
		if r.has_point(wp_c):
			ch_c["winch_pos"] = wp_c - rel
		else:
			ch_c["winch_pos"] = _clamp_local(wp_c - rel, w, h)
		chans_out.append(ch_c)
	st["chandeliers"] = chans_out

	var scen_out: Array[Dictionary] = []
	for sl_raw in doc.get("scenic_landmarks", []):
		var sl0: Dictionary = sl_raw as Dictionary
		var sp: Vector2i = sl0.get("pos", Vector2i(-1, -1))
		if not r.has_point(sp):
			continue
		var sl_c: Dictionary = sl0.duplicate(true)
		sl_c["pos"] = sp - rel
		scen_out.append(sl_c)
	st["scenic_landmarks"] = scen_out

	var dec_out: Array[Dictionary] = []
	for dp_raw in doc.get("decor_props", []):
		var dp0: Dictionary = dp_raw as Dictionary
		var dp: Vector2i = dp0.get("pos", Vector2i(-1, -1))
		if not r.has_point(dp):
			continue
		var dp_c: Dictionary = dp0.duplicate(true)
		dp_c["pos"] = dp - rel
		dec_out.append(dp_c)
	st["decor_props"] = dec_out

	var scar_out: Array[Dictionary] = []
	for sc_raw in doc.get("floor_scars", []):
		var sc0: Dictionary = sc_raw as Dictionary
		var scp: Vector2i = sc0.get("pos", Vector2i(-1, -1))
		if not r.has_point(scp):
			continue
		var sc_c: Dictionary = sc0.duplicate(true)
		sc_c["pos"] = scp - rel
		scar_out.append(sc_c)
	st["floor_scars"] = scar_out

	var flumes_out: Array[Dictionary] = []
	for fl_raw in doc.get("waterfall_flumes", []):
		var fl0: Dictionary = fl_raw as Dictionary
		var land0: Vector2i = fl0.get("landing_tile", Vector2i(-1, -1))
		var ent_in: Array = []
		for et_raw in fl0.get("entry_tiles", []):
			var et: Vector2i = et_raw as Vector2i
			if r.has_point(et):
				ent_in.append(et - rel)
		if ent_in.is_empty() and not r.has_point(land0):
			continue
		var fl_c: Dictionary = fl0.duplicate(true)
		var src_h: Vector2i = fl0.get("source_hazard", Vector2i(-1, -1))
		if src_h != Vector2i(-1, -1) and r.has_point(src_h):
			fl_c["source_hazard"] = src_h - rel
		else:
			fl_c["source_hazard"] = Vector2i(-1, -1)
		fl_c["entry_tiles"] = ent_in
		var wps_in: Array = []
		for wt_raw in fl0.get("waypoints", []):
			var wt: Vector2i = wt_raw as Vector2i
			if r.has_point(wt):
				wps_in.append(wt - rel)
		fl_c["waypoints"] = wps_in
		fl_c["landing_tile"] = (land0 - rel) if r.has_point(land0) else _clamp_local(land0 - rel, w, h)
		if fl0.has("secret_waypoints"):
			var swp_in: Array = []
			for swt_raw in fl0.get("secret_waypoints", []):
				var swt: Vector2i = swt_raw as Vector2i
				if r.has_point(swt):
					swp_in.append(swt - rel)
			fl_c["secret_waypoints"] = swp_in
		if fl0.has("secret_landing_tile"):
			var sland: Vector2i = fl0.get("secret_landing_tile", Vector2i(-1, -1))
			if sland != Vector2i(-1, -1) and r.has_point(sland):
				fl_c["secret_landing_tile"] = sland - rel
			else:
				fl_c["secret_landing_tile"] = Vector2i(-1, -1)
		if fl0.has("side_entry_tiles"):
			var se_in: Array = []
			for set_raw in fl0.get("side_entry_tiles", []):
				var setp: Vector2i = set_raw as Vector2i
				if r.has_point(setp):
					se_in.append(setp - rel)
			fl_c["side_entry_tiles"] = se_in
		flumes_out.append(fl_c)
	st["waterfall_flumes"] = flumes_out

	return st

# ------------------------------------------------------------------------------
# Exact Lossless Rotation (CW 90 deg) & Horizontal Mirror (flip_x)
# ------------------------------------------------------------------------------

static func _rot_cw_pt(p: Vector2i, _w: int, h: int, sz: int = 1) -> Vector2i:
	return Vector2i(h - sz - p.y, p.x)

static func _rot_cw_pt_sentinel(p: Vector2i, w: int, h: int, sz: int = 1) -> Vector2i:
	if p == Vector2i(-1, -1):
		return p
	return _rot_cw_pt(p, w, h, sz)

static func _flip_x_pt(p: Vector2i, w: int, sz: int = 1) -> Vector2i:
	return Vector2i(w - sz - p.x, p.y)

static func _flip_x_pt_sentinel(p: Vector2i, w: int, sz: int = 1) -> Vector2i:
	if p == Vector2i(-1, -1):
		return p
	return _flip_x_pt(p, w, sz)

static func _rot_cw_dir(d: Vector2i) -> Vector2i:
	return Vector2i(-d.y, d.x)

static func _flip_x_dir(d: Vector2i) -> Vector2i:
	return Vector2i(-d.x, d.y)

static func _rot_cw_prism(ori: String) -> String:
	match ori:
		"NE": return "SE"
		"SE": return "SW"
		"SW": return "NW"
		"NW": return "NE"
		_: return ori

static func _flip_x_prism(ori: String) -> String:
	match ori:
		"NE": return "NW"
		"NW": return "NE"
		"SE": return "SW"
		"SW": return "SE"
		_: return ori

static func _rot_cw_axis(ax: String) -> String:
	if ax == "X":
		return "Z"
	if ax == "Z":
		return "X"
	return ax

static func _entity_size_tiles(ent: Dictionary) -> int:
	if ent.has("size_tiles"):
		return maxi(1, int(ent.get("size_tiles", 1)))
	if str(ent.get("archetype", "")) == "BOSS":
		return 2
	return 1

static func _rotate_stamp_once_cw(st: Dictionary) -> Dictionary:
	var w: int = int(st.get("w", 0))
	var h: int = int(st.get("h", 0))
	var out: Dictionary = st.duplicate(true)
	out["w"] = h
	out["h"] = w

	for t_raw in out.get("tiles", []):
		var td: Dictionary = t_raw as Dictionary
		td["pos"] = _rot_cw_pt(td.get("pos", Vector2i.ZERO) as Vector2i, w, h)
		if td.has("ramp"):
			td["ramp"] = _rot_cw_dir(td["ramp"] as Vector2i)
		if td.has("wall_hazard"):
			var wh: Dictionary = td["wall_hazard"] as Dictionary
			if wh.has("flow_dir"):
				wh["flow_dir"] = _rot_cw_dir(wh["flow_dir"] as Vector2i)

	for ob_raw in out.get("obstacles", []):
		var ob: Dictionary = ob_raw as Dictionary
		ob["pos"] = _rot_cw_pt(ob.get("pos", Vector2i.ZERO) as Vector2i, w, h)
		if ob.has("dir"):
			ob["dir"] = _rot_cw_dir(ob["dir"] as Vector2i)
		if ob.has("linked_switch_pos"):
			ob["linked_switch_pos"] = _rot_cw_pt_sentinel(ob["linked_switch_pos"] as Vector2i, w, h)

	for pr_raw in out.get("props", []):
		var pr: Dictionary = pr_raw as Dictionary
		var sz_p: int = _entity_size_tiles(pr)
		pr["pos"] = _rot_cw_pt(pr.get("pos", Vector2i.ZERO) as Vector2i, w, h, sz_p)
		if str(pr.get("prop_kind", "")) == "PRISM" and pr.has("orientation"):
			pr["orientation"] = _rot_cw_prism(str(pr["orientation"]))

	for m_raw in out.get("monsters", []):
		var mon: Dictionary = m_raw as Dictionary
		var sz_m: int = _entity_size_tiles(mon)
		mon["pos"] = _rot_cw_pt(mon.get("pos", Vector2i.ZERO) as Vector2i, w, h, sz_m)
		if mon.has("patrol_pts"):
			var pts: Array = []
			for pt_raw in mon["patrol_pts"]:
				pts.append(_rot_cw_pt(pt_raw as Vector2i, w, h, sz_m))
			mon["patrol_pts"] = pts

	for tr_raw in out.get("traps", []):
		var tr: Dictionary = tr_raw as Dictionary
		tr["pos"] = _rot_cw_pt(tr.get("pos", Vector2i.ZERO) as Vector2i, w, h)
		if tr.has("nozzle_pos"):
			tr["nozzle_pos"] = _rot_cw_pt_sentinel(tr["nozzle_pos"] as Vector2i, w, h)
		if tr.has("jet_dir"):
			tr["jet_dir"] = _rot_cw_dir(tr["jet_dir"] as Vector2i)

	for ch_raw in out.get("chandeliers", []):
		var ch: Dictionary = ch_raw as Dictionary
		ch["pos"] = _rot_cw_pt(ch.get("pos", Vector2i.ZERO) as Vector2i, w, h)
		if ch.has("winch_pos"):
			ch["winch_pos"] = _rot_cw_pt_sentinel(ch["winch_pos"] as Vector2i, w, h)

	for sl_raw in out.get("scenic_landmarks", []):
		var sl: Dictionary = sl_raw as Dictionary
		sl["pos"] = _rot_cw_pt(sl.get("pos", Vector2i.ZERO) as Vector2i, w, h)
		if sl.has("dir"):
			sl["dir"] = _rot_cw_dir(sl["dir"] as Vector2i)
		if sl.has("axis"):
			sl["axis"] = _rot_cw_axis(str(sl["axis"]))

	for dp_raw in out.get("decor_props", []):
		var dp: Dictionary = dp_raw as Dictionary
		dp["pos"] = _rot_cw_pt(dp.get("pos", Vector2i.ZERO) as Vector2i, w, h)
		if dp.has("offset"):
			var off: Vector2 = dp["offset"] as Vector2
			dp["offset"] = Vector2(-off.y, off.x)

	for sc_raw in out.get("floor_scars", []):
		var sc: Dictionary = sc_raw as Dictionary
		sc["pos"] = _rot_cw_pt(sc.get("pos", Vector2i.ZERO) as Vector2i, w, h)

	for fl_raw in out.get("waterfall_flumes", []):
		var fl: Dictionary = fl_raw as Dictionary
		if fl.has("source_hazard"):
			fl["source_hazard"] = _rot_cw_pt_sentinel(fl["source_hazard"] as Vector2i, w, h)
		if fl.has("landing_tile"):
			fl["landing_tile"] = _rot_cw_pt_sentinel(fl["landing_tile"] as Vector2i, w, h)
		if fl.has("secret_landing_tile"):
			fl["secret_landing_tile"] = _rot_cw_pt_sentinel(fl["secret_landing_tile"] as Vector2i, w, h)
		for arr_k in ["entry_tiles", "waypoints", "secret_waypoints", "side_entry_tiles"]:
			if fl.has(arr_k):
				var arr_out: Array = []
				for pt_raw in fl[arr_k]:
					arr_out.append(_rot_cw_pt(pt_raw as Vector2i, w, h))
				fl[arr_k] = arr_out

	return out

static func _flip_stamp_x(st: Dictionary) -> Dictionary:
	var w: int = int(st.get("w", 0))
	var out: Dictionary = st.duplicate(true)

	for t_raw in out.get("tiles", []):
		var td: Dictionary = t_raw as Dictionary
		td["pos"] = _flip_x_pt(td.get("pos", Vector2i.ZERO) as Vector2i, w)
		if td.has("ramp"):
			td["ramp"] = _flip_x_dir(td["ramp"] as Vector2i)
		if td.has("wall_hazard"):
			var wh: Dictionary = td["wall_hazard"] as Dictionary
			if wh.has("flow_dir"):
				wh["flow_dir"] = _flip_x_dir(wh["flow_dir"] as Vector2i)

	for ob_raw in out.get("obstacles", []):
		var ob: Dictionary = ob_raw as Dictionary
		ob["pos"] = _flip_x_pt(ob.get("pos", Vector2i.ZERO) as Vector2i, w)
		if ob.has("dir"):
			ob["dir"] = _flip_x_dir(ob["dir"] as Vector2i)
		if ob.has("linked_switch_pos"):
			ob["linked_switch_pos"] = _flip_x_pt_sentinel(ob["linked_switch_pos"] as Vector2i, w)

	for pr_raw in out.get("props", []):
		var pr: Dictionary = pr_raw as Dictionary
		var sz_p: int = _entity_size_tiles(pr)
		pr["pos"] = _flip_x_pt(pr.get("pos", Vector2i.ZERO) as Vector2i, w, sz_p)
		if str(pr.get("prop_kind", "")) == "PRISM" and pr.has("orientation"):
			pr["orientation"] = _flip_x_prism(str(pr["orientation"]))

	for m_raw in out.get("monsters", []):
		var mon: Dictionary = m_raw as Dictionary
		var sz_m: int = _entity_size_tiles(mon)
		mon["pos"] = _flip_x_pt(mon.get("pos", Vector2i.ZERO) as Vector2i, w, sz_m)
		if mon.has("patrol_pts"):
			var pts: Array = []
			for pt_raw in mon["patrol_pts"]:
				pts.append(_flip_x_pt(pt_raw as Vector2i, w, sz_m))
			mon["patrol_pts"] = pts

	for tr_raw in out.get("traps", []):
		var tr: Dictionary = tr_raw as Dictionary
		tr["pos"] = _flip_x_pt(tr.get("pos", Vector2i.ZERO) as Vector2i, w)
		if tr.has("nozzle_pos"):
			tr["nozzle_pos"] = _flip_x_pt_sentinel(tr["nozzle_pos"] as Vector2i, w)
		if tr.has("jet_dir"):
			tr["jet_dir"] = _flip_x_dir(tr["jet_dir"] as Vector2i)

	for ch_raw in out.get("chandeliers", []):
		var ch: Dictionary = ch_raw as Dictionary
		ch["pos"] = _flip_x_pt(ch.get("pos", Vector2i.ZERO) as Vector2i, w)
		if ch.has("winch_pos"):
			ch["winch_pos"] = _flip_x_pt_sentinel(ch["winch_pos"] as Vector2i, w)

	for sl_raw in out.get("scenic_landmarks", []):
		var sl: Dictionary = sl_raw as Dictionary
		sl["pos"] = _flip_x_pt(sl.get("pos", Vector2i.ZERO) as Vector2i, w)
		if sl.has("dir"):
			sl["dir"] = _flip_x_dir(sl["dir"] as Vector2i)

	for dp_raw in out.get("decor_props", []):
		var dp: Dictionary = dp_raw as Dictionary
		dp["pos"] = _flip_x_pt(dp.get("pos", Vector2i.ZERO) as Vector2i, w)
		if dp.has("offset"):
			var off: Vector2 = dp["offset"] as Vector2
			dp["offset"] = Vector2(-off.x, off.y)

	for sc_raw in out.get("floor_scars", []):
		var sc: Dictionary = sc_raw as Dictionary
		sc["pos"] = _flip_x_pt(sc.get("pos", Vector2i.ZERO) as Vector2i, w)

	for fl_raw in out.get("waterfall_flumes", []):
		var fl: Dictionary = fl_raw as Dictionary
		if fl.has("source_hazard"):
			fl["source_hazard"] = _flip_x_pt_sentinel(fl["source_hazard"] as Vector2i, w)
		if fl.has("landing_tile"):
			fl["landing_tile"] = _flip_x_pt_sentinel(fl["landing_tile"] as Vector2i, w)
		if fl.has("secret_landing_tile"):
			fl["secret_landing_tile"] = _flip_x_pt_sentinel(fl["secret_landing_tile"] as Vector2i, w)
		for arr_k in ["entry_tiles", "waypoints", "secret_waypoints", "side_entry_tiles"]:
			if fl.has(arr_k):
				var arr_out: Array = []
				for pt_raw in fl[arr_k]:
					arr_out.append(_flip_x_pt(pt_raw as Vector2i, w))
				fl[arr_k] = arr_out

	return out

static func transform_stamp(stamp: Dictionary, rot_cw_90: int, flip_x: bool) -> Dictionary:
	var out: Dictionary = stamp.duplicate(true)
	var steps: int = posmod(rot_cw_90, 4)
	for _i in range(steps):
		out = _rotate_stamp_once_cw(out)
	if flip_x:
		out = _flip_stamp_x(out)
	return out

# ------------------------------------------------------------------------------
# Stamp Application onto Map Doc
# ------------------------------------------------------------------------------

static func _in_playable(p: Vector2i, mw: int, mh: int) -> bool:
	return p.x >= 2 and p.y >= 2 and p.x <= mw - 3 and p.y <= mh - 3

static func _in_wall_rim(p: Vector2i, mw: int, mh: int) -> bool:
	return p.x >= 1 and p.y >= 1 and p.x <= mw - 2 and p.y <= mh - 2

static func _ensure_doc_containers(doc: Dictionary) -> void:
	for dk in ["walls", "chasms", "wooden_bridges", "doors", "elevation", "ramps", "weak_ledges", "wall_hazards", "carpets", "floor_grates", "surfaces", "liquid_volume", "air_gases_init"]:
		if not doc.has(dk) or not (doc[dk] is Dictionary):
			doc[dk] = {}
	for ak in ["chandeliers", "traps", "obstacles", "props", "monsters", "floor_scars", "decor_props", "scenic_landmarks", "waterfall_flumes"]:
		if not doc.has(ak) or not (doc[ak] is Array):
			doc[ak] = []

static func _clear_tile_extras(doc: Dictionary, p: Vector2i) -> void:
	(doc["walls"] as Dictionary).erase(p)
	(doc["chasms"] as Dictionary).erase(p)
	(doc["wooden_bridges"] as Dictionary).erase(p)
	(doc["doors"] as Dictionary).erase(p)
	(doc["ramps"] as Dictionary).erase(p)
	(doc["weak_ledges"] as Dictionary).erase(p)
	(doc["wall_hazards"] as Dictionary).erase(p)
	(doc["carpets"] as Dictionary).erase(p)
	(doc["floor_grates"] as Dictionary).erase(p)
	(doc["surfaces"] as Dictionary).erase(p)
	(doc["liquid_volume"] as Dictionary).erase(p)
	(doc["air_gases_init"] as Dictionary).erase(p)

static func _erase_at_pos(arr: Array, p: Vector2i) -> void:
	for i in range(arr.size() - 1, -1, -1):
		var it: Dictionary = arr[i] as Dictionary
		if it.get("pos", Vector2i(-999, -999)) == p:
			arr.remove_at(i)

static func _erase_at_pos_diff(arr: Array, p: Vector2i, lo: int, hi: int) -> void:
	for i in range(arr.size() - 1, -1, -1):
		var it: Dictionary = arr[i] as Dictionary
		if it.get("pos", Vector2i(-999, -999)) == p:
			var ilo: int = int(it.get("min_diff", 1))
			var ihi: int = int(it.get("max_diff", 3))
			if ilo <= hi and ihi >= lo:
				arr.remove_at(i)

static func _next_unique_id(prefix: String, used: Dictionary, uid_ref: Array) -> String:
	var n: int = int(uid_ref[0])
	var cand: String = "st_%s_%d" % [prefix, n]
	while used.has(cand):
		n += 1
		cand = "st_%s_%d" % [prefix, n]
	uid_ref[0] = n + 1
	used[cand] = true
	return cand

static func _collect_ids(doc: Dictionary) -> Dictionary:
	var used: Dictionary = {}
	for ak in ["obstacles", "props", "monsters", "chandeliers", "waterfall_flumes"]:
		for raw in doc.get(ak, []):
			var d: Dictionary = raw as Dictionary
			var id_s: String = str(d.get("id", ""))
			if id_s != "":
				used[id_s] = true
	return used

static func _combine_diff(item: Dictionary, min_diff: int, max_diff: int) -> Vector2i:
	var d_lo: int = clampi(min_diff, 1, 3)
	var d_hi: int = clampi(maxi(d_lo, max_diff), 1, 3)
	if d_lo == 1 and d_hi == 3:
		var ilo: int = clampi(int(item.get("min_diff", 1)), 1, 3)
		var ihi: int = clampi(maxi(ilo, int(item.get("max_diff", 3))), 1, 3)
		return Vector2i(ilo, ihi)
	return Vector2i(d_lo, d_hi)

static func apply_stamp(doc: Dictionary, stamp: Dictionary, origin: Vector2i, uid_seed: int = 100, min_diff: int = 1, max_diff: int = 3) -> Dictionary:
	_ensure_doc_containers(doc)
	var mw: int = int(doc.get("map_w", 36))
	var mh: int = int(doc.get("map_h", 24))
	var dirty_set: Dictionary = {}
	var dirty_tiles: Array[Vector2i] = []
	var placed_count: int = 0
	var uid_ref: Array = [uid_seed]
	var used_ids: Dictionary = _collect_ids(doc)

	var mark_dirty := func(p: Vector2i) -> void:
		if not dirty_set.has(p):
			dirty_set[p] = true
			dirty_tiles.append(p)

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
	var liquid_vol: Dictionary = doc["liquid_volume"]
	var air_gases: Dictionary = doc["air_gases_init"]

	var obs_arr: Array = doc["obstacles"]
	var props_arr: Array = doc["props"]
	var mons_arr: Array = doc["monsters"]
	var traps_arr: Array = doc["traps"]
	var chans_arr: Array = doc["chandeliers"]
	var scen_arr: Array = doc["scenic_landmarks"]
	var dec_arr: Array = doc["decor_props"]
	var scar_arr: Array = doc["floor_scars"]
	var flumes_arr: Array = doc["waterfall_flumes"]

	# 1. Tiles
	for t_raw in stamp.get("tiles", []):
		var td: Dictionary = t_raw as Dictionary
		var wp: Vector2i = origin + (td.get("pos", Vector2i.ZERO) as Vector2i)
		var has_wh: bool = td.has("wall_hazard")
		var wall_k: String = str(td.get("wall", ""))
		var on_playable: bool = _in_playable(wp, mw, mh)
		if not on_playable:
			var allow_rim: bool = has_wh or wall_k == "PORTCULLIS_GATE"
			if not (allow_rim and _in_wall_rim(wp, mw, mh)):
				continue

		_clear_tile_extras(doc, wp)
		var ev: int = clampi(int(td.get("elev", 1)), 0, 4)
		elev[wp] = ev

		var became_blocked: bool = false
		if has_wh:
			var wh0: Dictionary = td["wall_hazard"] as Dictionary
			var wk: String = str(wh0.get("kind", wall_k if wall_k != "" else "WATER_GRATE"))
			walls[wp] = wk
			wall_hazards[wp] = {"kind": wk, "flow_dir": wh0.get("flow_dir", Vector2i(0, 1)) as Vector2i}
			became_blocked = true
		elif wall_k != "":
			walls[wp] = wall_k
			became_blocked = true
		elif bool(td.get("chasm", false)):
			chasms[wp] = true
			elev[wp] = 0
			became_blocked = true

		if not became_blocked:
			if bool(td.get("bridge", false)):
				bridges[wp] = true
			if td.has("ramp"):
				ramps[wp] = td["ramp"] as Vector2i
			if bool(td.get("weak_ledge", false)):
				weak_ledges[wp] = true
				elev[wp] = clampi(maxi(2, ev), 2, 4)
			if td.has("door"):
				var dd: Dictionary = (td["door"] as Dictionary).duplicate(true)
				var dr: Vector2i = _combine_diff(dd, min_diff, max_diff)
				dd["min_diff"] = dr.x
				dd["max_diff"] = dr.y
				dd["material"] = str(dd.get("material", "WOOD"))
				dd["open"] = bool(dd.get("open", false))
				dd["barred"] = bool(dd.get("barred", false))
				doors[wp] = dd
			if bool(td.get("carpet", false)):
				carpets[wp] = true
			if td.has("grate"):
				var gr0: Variant = td["grate"]
				floor_grates[wp] = (gr0 as Dictionary).duplicate(true) if gr0 is Dictionary else {"steam": true}
			if td.has("surface"):
				var sk: String = str(td["surface"])
				if sk != "":
					surfaces[wp] = sk
					liquid_vol[wp] = maxi(1, int(td.get("liquid_vol", 2)))
			if td.has("gas"):
				var gt: int = int(td["gas"])
				if gt > 0:
					air_gases[wp] = gt
		else:
			# Clear existing floor entities displaced by a newly stamped wall or chasm
			_erase_at_pos(props_arr, wp)
			_erase_at_pos(mons_arr, wp)
			_erase_at_pos(traps_arr, wp)
			_erase_at_pos(chans_arr, wp)
			_erase_at_pos(dec_arr, wp)
			_erase_at_pos(scar_arr, wp)

		mark_dirty.call(wp)
		placed_count += 1

	# 2. Obstacles
	for ob_raw in stamp.get("obstacles", []):
		var ob0: Dictionary = ob_raw as Dictionary
		var wp: Vector2i = origin + (ob0.get("pos", Vector2i.ZERO) as Vector2i)
		if not _in_playable(wp, mw, mh):
			continue
		var ok: String = str(ob0.get("kind", "FLAME_VENT"))
		var odef: Dictionary = Schema.get_obstacle_def(ok)
		var dr: Vector2i = _combine_diff(ob0, min_diff, max_diff)
		var sw_rel: Vector2i = ob0.get("linked_switch_pos", Vector2i(-1, -1)) as Vector2i
		var sw_world := Vector2i(-1, -1)
		if sw_rel != Vector2i(-1, -1):
			var sw_cand: Vector2i = origin + sw_rel
			if _in_playable(sw_cand, mw, mh):
				sw_world = sw_cand
		_erase_at_pos_diff(obs_arr, wp, dr.x, dr.y)
		var ob_new: Dictionary = {
			"id": _next_unique_id("obs", used_ids, uid_ref),
			"kind": ok,
			"pos": wp,
			"dir": ob0.get("dir", Vector2i(1, 0)) as Vector2i,
			"length": clampi(int(ob0.get("length", odef["default_length"])), 1, 8),
			"period": maxf(0.8, float(ob0.get("period", odef["default_period"]))),
			"active_dur": maxf(0.25, float(ob0.get("active_dur", odef["default_active"]))),
			"phase": float(ob0.get("phase", 0.0)),
			"damage": int(ob0.get("damage", odef["default_damage"])),
			"linked_switch_pos": sw_world,
			"start_open": bool(ob0.get("start_open", false)),
			"min_diff": dr.x,
			"max_diff": dr.y,
		}
		if ok == "CRUMBLING_SLAB" or ok == "DRAWBRIDGE":
			chasms.erase(wp)
			if int(elev.get(wp, 1)) <= 0:
				elev[wp] = 1
		obs_arr.append(ob_new)
		mark_dirty.call(wp)
		placed_count += 1

	# 3. Props
	for pr_raw in stamp.get("props", []):
		var pr0: Dictionary = pr_raw as Dictionary
		var wp: Vector2i = origin + (pr0.get("pos", Vector2i.ZERO) as Vector2i)
		if not _in_playable(wp, mw, mh):
			continue
		var dr: Vector2i = _combine_diff(pr0, min_diff, max_diff)
		_erase_at_pos_diff(props_arr, wp, dr.x, dr.y)
		var pr_new: Dictionary = {
			"id": _next_unique_id("prop", used_ids, uid_ref),
			"prop_kind": str(pr0.get("prop_kind", "OIL_CASK")),
			"name": str(pr0.get("name", "")),
			"pos": wp,
			"orientation": str(pr0.get("orientation", "NE")),
			"min_diff": dr.x,
			"max_diff": dr.y,
		}
		props_arr.append(pr_new)
		mark_dirty.call(wp)
		placed_count += 1

	# 4. Monsters
	for m_raw in stamp.get("monsters", []):
		var m0: Dictionary = m_raw as Dictionary
		var wp: Vector2i = origin + (m0.get("pos", Vector2i.ZERO) as Vector2i)
		var sz_m: int = _entity_size_tiles(m0)
		if not _in_playable(wp, mw, mh) or (sz_m > 1 and not _in_playable(wp + Vector2i(sz_m - 1, sz_m - 1), mw, mh)):
			continue
		var arch: String = str(m0.get("archetype", "GOBLIN"))
		var defs: Dictionary = Schema._default_monster_stats(arch)
		var dr: Vector2i = _combine_diff(m0, min_diff, max_diff)
		_erase_at_pos_diff(mons_arr, wp, dr.x, dr.y)
		var ppts: Array = []
		for pt_raw in m0.get("patrol_pts", []):
			var wpt: Vector2i = origin + (pt_raw as Vector2i)
			if _in_playable(wpt, mw, mh):
				ppts.append(wpt)
		var m_new: Dictionary = {
			"id": _next_unique_id("mon", used_ids, uid_ref),
			"name": str(m0.get("name", defs["name"])),
			"archetype": arch,
			"pos": wp,
			"hp": int(m0.get("hp", defs["hp"])),
			"atk": int(m0.get("atk", defs["atk"])),
			"armor": int(m0.get("armor", defs["armor"])),
			"is_overseer": bool(m0.get("is_overseer", false)),
			"patrol_pts": ppts,
			"min_diff": dr.x,
			"max_diff": dr.y,
		}
		if str(m0.get("caster_elem", "")) != "":
			m_new["caster_elem"] = str(m0["caster_elem"])
		mons_arr.append(m_new)
		mark_dirty.call(wp)
		placed_count += 1

	# 5. Traps
	for tr_raw in stamp.get("traps", []):
		var tr0: Dictionary = tr_raw as Dictionary
		var wp: Vector2i = origin + (tr0.get("pos", Vector2i.ZERO) as Vector2i)
		if not _in_playable(wp, mw, mh):
			continue
		var dr: Vector2i = _combine_diff(tr0, min_diff, max_diff)
		_erase_at_pos_diff(traps_arr, wp, dr.x, dr.y)
		var tr_new: Dictionary = {
			"pos": wp,
			"kind": str(tr0.get("kind", "PRESSURE_PLATE")),
			"revealed": bool(tr0.get("revealed", true)),
			"min_diff": dr.x,
			"max_diff": dr.y,
		}
		if tr0.has("nozzle_pos"):
			var noz_rel: Vector2i = tr0.get("nozzle_pos", Vector2i(-1, -1)) as Vector2i
			if noz_rel != Vector2i(-1, -1):
				var noz_w: Vector2i = origin + noz_rel
				if _in_wall_rim(noz_w, mw, mh):
					tr_new["nozzle_pos"] = noz_w
					tr_new["jet_dir"] = tr0.get("jet_dir", Vector2i(0, -1)) as Vector2i
					tr_new["jet_kind"] = str(tr0.get("jet_kind", "WALL_FLAME_JET"))
		traps_arr.append(tr_new)
		mark_dirty.call(wp)
		placed_count += 1

	# 6. Chandeliers
	for ch_raw in stamp.get("chandeliers", []):
		var ch0: Dictionary = ch_raw as Dictionary
		var wp: Vector2i = origin + (ch0.get("pos", Vector2i.ZERO) as Vector2i)
		if not _in_playable(wp, mw, mh):
			continue
		var dr: Vector2i = _combine_diff(ch0, min_diff, max_diff)
		var w_rel: Vector2i = ch0.get("winch_pos", ch0.get("pos", Vector2i.ZERO)) as Vector2i
		var winch_w: Vector2i = origin + w_rel
		winch_w = Vector2i(clampi(winch_w.x, 2, maxi(2, mw - 3)), clampi(winch_w.y, 2, maxi(2, mh - 3)))
		_erase_at_pos_diff(chans_arr, wp, dr.x, dr.y)
		chans_arr.append({
			"id": _next_unique_id("chan", used_ids, uid_ref),
			"pos": wp,
			"winch_pos": winch_w,
			"min_diff": dr.x,
			"max_diff": dr.y,
		})
		mark_dirty.call(wp)
		placed_count += 1

	# 7. Scenic Landmarks (allow 1..mw-2 so wall furnaces/windows/waterfalls mount on outer masonry)
	for sl_raw in stamp.get("scenic_landmarks", []):
		var sl0: Dictionary = sl_raw as Dictionary
		var wp: Vector2i = origin + (sl0.get("pos", Vector2i.ZERO) as Vector2i)
		if not _in_wall_rim(wp, mw, mh):
			continue
		_erase_at_pos(scen_arr, wp)
		var sl_new: Dictionary = {
			"kind": str(sl0.get("kind", "ROSE_WINDOW")),
			"pos": wp,
			"dir": sl0.get("dir", Vector2i(0, 1)) as Vector2i,
			"color_kind": str(sl0.get("color_kind", "GOLD")),
			"axis": str(sl0.get("axis", "Z")),
			"scale": float(sl0.get("scale", 1.0)),
		}
		if sl0.has("length"):
			sl_new["length"] = int(sl0.get("length", 1))
		scen_arr.append(sl_new)
		mark_dirty.call(wp)
		placed_count += 1

	# 8. Decor Props
	for dp_raw in stamp.get("decor_props", []):
		var dp0: Dictionary = dp_raw as Dictionary
		var wp: Vector2i = origin + (dp0.get("pos", Vector2i.ZERO) as Vector2i)
		if not _in_playable(wp, mw, mh):
			continue
		_erase_at_pos(dec_arr, wp)
		dec_arr.append({
			"pos": wp,
			"kind": str(dp0.get("kind", "CRATE_STACK")),
			"offset": dp0.get("offset", Vector2.ZERO) as Vector2,
		})
		mark_dirty.call(wp)
		placed_count += 1

	# 9. Floor Scars
	for sc_raw in stamp.get("floor_scars", []):
		var sc0: Dictionary = sc_raw as Dictionary
		var wp: Vector2i = origin + (sc0.get("pos", Vector2i.ZERO) as Vector2i)
		if not _in_playable(wp, mw, mh):
			continue
		_erase_at_pos(scar_arr, wp)
		scar_arr.append({
			"pos": wp,
			"kind": str(sc0.get("kind", "RUBBLE")),
		})
		mark_dirty.call(wp)
		placed_count += 1

	# 10. Waterfall Flumes
	for fl_raw in stamp.get("waterfall_flumes", []):
		var fl0: Dictionary = fl_raw as Dictionary
		var land_rel: Vector2i = fl0.get("landing_tile", Vector2i(-1, -1)) as Vector2i
		var land_w: Vector2i = origin + land_rel
		if land_rel == Vector2i(-1, -1) or not _in_playable(land_w, mw, mh):
			continue
		var ent_w: Array = []
		for et_raw in fl0.get("entry_tiles", []):
			var ew: Vector2i = origin + (et_raw as Vector2i)
			if _in_playable(ew, mw, mh):
				ent_w.append(ew)
		if ent_w.is_empty():
			continue
		var wp_w: Array = []
		for wt_raw in fl0.get("waypoints", []):
			var ww: Vector2i = origin + (wt_raw as Vector2i)
			if _in_playable(ww, mw, mh):
				wp_w.append(ww)
		var src_rel: Vector2i = fl0.get("source_hazard", Vector2i(-1, -1)) as Vector2i
		var src_w := Vector2i(-1, -1)
		if src_rel != Vector2i(-1, -1) and _in_wall_rim(origin + src_rel, mw, mh):
			src_w = origin + src_rel
		var fl_new: Dictionary = {
			"id": _next_unique_id("flume", used_ids, uid_ref),
			"source_hazard": src_w,
			"entry_tiles": ent_w,
			"waypoints": wp_w,
			"landing_tile": land_w,
		}
		if fl0.has("secret_window_u"):
			var swu: Array = []
			for u_v in fl0.get("secret_window_u", []):
				swu.append(float(u_v))
			fl_new["secret_window_u"] = swu
		if fl0.has("secret_waypoints"):
			var swp_w: Array = []
			for swt_raw in fl0.get("secret_waypoints", []):
				var sww: Vector2i = origin + (swt_raw as Vector2i)
				if _in_playable(sww, mw, mh):
					swp_w.append(sww)
			fl_new["secret_waypoints"] = swp_w
		if fl0.has("secret_landing_tile"):
			var sl_rel: Vector2i = fl0.get("secret_landing_tile", Vector2i(-1, -1)) as Vector2i
			if sl_rel != Vector2i(-1, -1) and _in_playable(origin + sl_rel, mw, mh):
				fl_new["secret_landing_tile"] = origin + sl_rel
			else:
				fl_new["secret_landing_tile"] = Vector2i(-1, -1)
		if fl0.has("secret_prompt"):
			fl_new["secret_prompt"] = str(fl0.get("secret_prompt", ""))
		if fl0.has("side_entry_tiles"):
			var se_w: Array = []
			for set_raw in fl0.get("side_entry_tiles", []):
				var sew: Vector2i = origin + (set_raw as Vector2i)
				if _in_playable(sew, mw, mh):
					se_w.append(sew)
			fl_new["side_entry_tiles"] = se_w
		flumes_arr.append(fl_new)
		mark_dirty.call(land_w)
		placed_count += 1

	return {
		"dirty_tiles": dirty_tiles,
		"placed_count": placed_count,
		"next_uid": int(uid_ref[0]),
		"tier": 3,
	}

# ------------------------------------------------------------------------------
# Custom Stamp JSON Persistence (`user://stamps/<slug>.json`)
# ------------------------------------------------------------------------------

static func _v2i_arr(v: Variant) -> Array:
	if v is Vector2i:
		var vi: Vector2i = v as Vector2i
		return [vi.x, vi.y]
	if v is Array and (v as Array).size() >= 2:
		var a: Array = v as Array
		return [int(a[0]), int(a[1])]
	return [0, 0]

static func _v2_arr(v: Variant) -> Array:
	if v is Vector2:
		var vf: Vector2 = v as Vector2
		return [vf.x, vf.y]
	if v is Array and (v as Array).size() >= 2:
		var a: Array = v as Array
		return [float(a[0]), float(a[1])]
	return [0.0, 0.0]

static func _arr_v2i(v: Variant, fallback: Vector2i = Vector2i.ZERO) -> Vector2i:
	if v is Vector2i:
		return v as Vector2i
	if v is Array and (v as Array).size() >= 2:
		var a: Array = v as Array
		return Vector2i(int(a[0]), int(a[1]))
	return fallback

static func _arr_v2(v: Variant, fallback: Vector2 = Vector2.ZERO) -> Vector2:
	if v is Vector2:
		return v as Vector2
	if v is Array and (v as Array).size() >= 2:
		var a: Array = v as Array
		return Vector2(float(a[0]), float(a[1]))
	return fallback

static func _serialize_stamp_dict(stamp: Dictionary) -> Dictionary:
	var tiles_j: Array = []
	for t_raw in stamp.get("tiles", []):
		var td: Dictionary = (t_raw as Dictionary).duplicate(true)
		td["pos"] = _v2i_arr(td.get("pos", Vector2i.ZERO))
		if td.has("ramp"):
			td["ramp"] = _v2i_arr(td["ramp"])
		if td.has("wall_hazard"):
			var wh: Dictionary = (td["wall_hazard"] as Dictionary).duplicate(true)
			wh["flow_dir"] = _v2i_arr(wh.get("flow_dir", Vector2i(0, 1)))
			td["wall_hazard"] = wh
		tiles_j.append(td)

	var obs_j: Array = []
	for ob_raw in stamp.get("obstacles", []):
		var ob: Dictionary = (ob_raw as Dictionary).duplicate(true)
		ob["pos"] = _v2i_arr(ob.get("pos", Vector2i.ZERO))
		ob["dir"] = _v2i_arr(ob.get("dir", Vector2i(1, 0)))
		ob["linked_switch_pos"] = _v2i_arr(ob.get("linked_switch_pos", Vector2i(-1, -1)))
		obs_j.append(ob)

	var props_j: Array = []
	for pr_raw in stamp.get("props", []):
		var pr: Dictionary = (pr_raw as Dictionary).duplicate(true)
		pr["pos"] = _v2i_arr(pr.get("pos", Vector2i.ZERO))
		props_j.append(pr)

	var mons_j: Array = []
	for m_raw in stamp.get("monsters", []):
		var mon: Dictionary = (m_raw as Dictionary).duplicate(true)
		mon["pos"] = _v2i_arr(mon.get("pos", Vector2i.ZERO))
		var pts_j: Array = []
		for pt in mon.get("patrol_pts", []):
			pts_j.append(_v2i_arr(pt))
		mon["patrol_pts"] = pts_j
		mons_j.append(mon)

	var traps_j: Array = []
	for tr_raw in stamp.get("traps", []):
		var tr: Dictionary = (tr_raw as Dictionary).duplicate(true)
		tr["pos"] = _v2i_arr(tr.get("pos", Vector2i.ZERO))
		if tr.has("nozzle_pos"):
			tr["nozzle_pos"] = _v2i_arr(tr["nozzle_pos"])
		if tr.has("jet_dir"):
			tr["jet_dir"] = _v2i_arr(tr["jet_dir"])
		traps_j.append(tr)

	var chans_j: Array = []
	for ch_raw in stamp.get("chandeliers", []):
		var ch: Dictionary = (ch_raw as Dictionary).duplicate(true)
		ch["pos"] = _v2i_arr(ch.get("pos", Vector2i.ZERO))
		ch["winch_pos"] = _v2i_arr(ch.get("winch_pos", Vector2i.ZERO))
		chans_j.append(ch)

	var scen_j: Array = []
	for sl_raw in stamp.get("scenic_landmarks", []):
		var sl: Dictionary = (sl_raw as Dictionary).duplicate(true)
		sl["pos"] = _v2i_arr(sl.get("pos", Vector2i.ZERO))
		sl["dir"] = _v2i_arr(sl.get("dir", Vector2i(0, 1)))
		scen_j.append(sl)

	var dec_j: Array = []
	for dp_raw in stamp.get("decor_props", []):
		var dp: Dictionary = (dp_raw as Dictionary).duplicate(true)
		dp["pos"] = _v2i_arr(dp.get("pos", Vector2i.ZERO))
		dp["offset"] = _v2_arr(dp.get("offset", Vector2.ZERO))
		dec_j.append(dp)

	var scar_j: Array = []
	for sc_raw in stamp.get("floor_scars", []):
		var sc: Dictionary = (sc_raw as Dictionary).duplicate(true)
		sc["pos"] = _v2i_arr(sc.get("pos", Vector2i.ZERO))
		scar_j.append(sc)

	var fl_j: Array = []
	for fl_raw in stamp.get("waterfall_flumes", []):
		var fl: Dictionary = (fl_raw as Dictionary).duplicate(true)
		fl["source_hazard"] = _v2i_arr(fl.get("source_hazard", Vector2i(-1, -1)))
		fl["landing_tile"] = _v2i_arr(fl.get("landing_tile", Vector2i.ZERO))
		if fl.has("secret_landing_tile"):
			fl["secret_landing_tile"] = _v2i_arr(fl["secret_landing_tile"])
		for ak in ["entry_tiles", "waypoints", "secret_waypoints", "side_entry_tiles"]:
			if fl.has(ak):
				var aj: Array = []
				for pt in fl[ak]:
					aj.append(_v2i_arr(pt))
				fl[ak] = aj
		fl_j.append(fl)

	var chaps_j: Array = []
	for c in stamp.get("chapters", [1, 2, 3, 4, 5, 6]):
		chaps_j.append(int(c))

	return {
		"id": str(stamp.get("id", "custom_stamp")),
		"label": str(stamp.get("label", "Custom Stamp")),
		"desc": str(stamp.get("desc", "")),
		"w": int(stamp.get("w", 0)),
		"h": int(stamp.get("h", 0)),
		"chapters": chaps_j,
		"role": str(stamp.get("role", "Custom")),
		"tiles": tiles_j,
		"obstacles": obs_j,
		"props": props_j,
		"monsters": mons_j,
		"traps": traps_j,
		"chandeliers": chans_j,
		"scenic_landmarks": scen_j,
		"decor_props": dec_j,
		"floor_scars": scar_j,
		"waterfall_flumes": fl_j,
	}

static func _deserialize_stamp_dict(j: Dictionary, fallback_slug: String = "custom_stamp") -> Dictionary:
	var id_s: String = str(j.get("id", fallback_slug))
	var label_s: String = str(j.get("label", id_s))
	var desc_s: String = str(j.get("desc", ""))
	var w: int = maxi(0, int(j.get("w", 0)))
	var h: int = maxi(0, int(j.get("h", 0)))
	var chaps: Array = j.get("chapters", [1, 2, 3, 4, 5, 6]) as Array
	var st: Dictionary = _empty_stamp(id_s, label_s, desc_s, w, h, chaps, str(j.get("role", "Custom")))

	var tiles: Array[Dictionary] = []
	for t_raw in j.get("tiles", []):
		if not (t_raw is Dictionary):
			continue
		var td: Dictionary = (t_raw as Dictionary).duplicate(true)
		td["pos"] = _arr_v2i(td.get("pos", [0, 0]))
		if td.has("elev"):
			td["elev"] = int(td["elev"])
		if td.has("liquid_vol"):
			td["liquid_vol"] = int(td["liquid_vol"])
		if td.has("gas"):
			td["gas"] = int(td["gas"])
		if td.has("ramp"):
			td["ramp"] = _arr_v2i(td["ramp"], Vector2i(1, 0))
		if td.has("wall_hazard") and td["wall_hazard"] is Dictionary:
			var wh: Dictionary = (td["wall_hazard"] as Dictionary).duplicate(true)
			wh["flow_dir"] = _arr_v2i(wh.get("flow_dir", [0, 1]), Vector2i(0, 1))
			td["wall_hazard"] = wh
		if td.has("door") and td["door"] is Dictionary:
			var dd: Dictionary = td["door"] as Dictionary
			dd["min_diff"] = int(dd.get("min_diff", 1))
			dd["max_diff"] = int(dd.get("max_diff", 3))
		tiles.append(td)
	st["tiles"] = tiles

	var obs: Array[Dictionary] = []
	for ob_raw in j.get("obstacles", []):
		if not (ob_raw is Dictionary):
			continue
		var ob: Dictionary = (ob_raw as Dictionary).duplicate(true)
		ob["pos"] = _arr_v2i(ob.get("pos", [0, 0]))
		ob["dir"] = _arr_v2i(ob.get("dir", [1, 0]), Vector2i(1, 0))
		ob["linked_switch_pos"] = _arr_v2i(ob.get("linked_switch_pos", [-1, -1]), Vector2i(-1, -1))
		ob["length"] = int(ob.get("length", 1))
		ob["period"] = float(ob.get("period", 3.4))
		ob["active_dur"] = float(ob.get("active_dur", 1.0))
		ob["phase"] = float(ob.get("phase", 0.0))
		ob["damage"] = int(ob.get("damage", 0))
		ob["min_diff"] = int(ob.get("min_diff", 1))
		ob["max_diff"] = int(ob.get("max_diff", 3))
		obs.append(ob)
	st["obstacles"] = obs

	var props: Array[Dictionary] = []
	for pr_raw in j.get("props", []):
		if not (pr_raw is Dictionary):
			continue
		var pr: Dictionary = (pr_raw as Dictionary).duplicate(true)
		pr["pos"] = _arr_v2i(pr.get("pos", [0, 0]))
		pr["min_diff"] = int(pr.get("min_diff", 1))
		pr["max_diff"] = int(pr.get("max_diff", 3))
		props.append(pr)
	st["props"] = props

	var mons: Array[Dictionary] = []
	for m_raw in j.get("monsters", []):
		if not (m_raw is Dictionary):
			continue
		var mon: Dictionary = (m_raw as Dictionary).duplicate(true)
		mon["pos"] = _arr_v2i(mon.get("pos", [0, 0]))
		var pts: Array = []
		for pt in mon.get("patrol_pts", []):
			pts.append(_arr_v2i(pt))
		mon["patrol_pts"] = pts
		mon["hp"] = int(mon.get("hp", 12))
		mon["atk"] = int(mon.get("atk", 4))
		mon["armor"] = int(mon.get("armor", 1))
		mon["min_diff"] = int(mon.get("min_diff", 1))
		mon["max_diff"] = int(mon.get("max_diff", 3))
		mons.append(mon)
	st["monsters"] = mons

	var traps: Array[Dictionary] = []
	for tr_raw in j.get("traps", []):
		if not (tr_raw is Dictionary):
			continue
		var tr: Dictionary = (tr_raw as Dictionary).duplicate(true)
		tr["pos"] = _arr_v2i(tr.get("pos", [0, 0]))
		if tr.has("nozzle_pos"):
			tr["nozzle_pos"] = _arr_v2i(tr["nozzle_pos"], Vector2i(-1, -1))
		if tr.has("jet_dir"):
			tr["jet_dir"] = _arr_v2i(tr["jet_dir"], Vector2i(0, -1))
		tr["min_diff"] = int(tr.get("min_diff", 1))
		tr["max_diff"] = int(tr.get("max_diff", 3))
		traps.append(tr)
	st["traps"] = traps

	var chans: Array[Dictionary] = []
	for ch_raw in j.get("chandeliers", []):
		if not (ch_raw is Dictionary):
			continue
		var ch: Dictionary = (ch_raw as Dictionary).duplicate(true)
		ch["pos"] = _arr_v2i(ch.get("pos", [0, 0]))
		ch["winch_pos"] = _arr_v2i(ch.get("winch_pos", [0, 0]))
		ch["min_diff"] = int(ch.get("min_diff", 1))
		ch["max_diff"] = int(ch.get("max_diff", 3))
		chans.append(ch)
	st["chandeliers"] = chans

	var scen: Array[Dictionary] = []
	for sl_raw in j.get("scenic_landmarks", []):
		if not (sl_raw is Dictionary):
			continue
		var sl: Dictionary = (sl_raw as Dictionary).duplicate(true)
		sl["pos"] = _arr_v2i(sl.get("pos", [0, 0]))
		sl["dir"] = _arr_v2i(sl.get("dir", [0, 1]), Vector2i(0, 1))
		sl["scale"] = float(sl.get("scale", 1.0))
		if sl.has("length"):
			sl["length"] = int(sl["length"])
		scen.append(sl)
	st["scenic_landmarks"] = scen

	var dec: Array[Dictionary] = []
	for dp_raw in j.get("decor_props", []):
		if not (dp_raw is Dictionary):
			continue
		var dp: Dictionary = (dp_raw as Dictionary).duplicate(true)
		dp["pos"] = _arr_v2i(dp.get("pos", [0, 0]))
		dp["offset"] = _arr_v2(dp.get("offset", [0.0, 0.0]))
		dec.append(dp)
	st["decor_props"] = dec

	var scars: Array[Dictionary] = []
	for sc_raw in j.get("floor_scars", []):
		if not (sc_raw is Dictionary):
			continue
		var sc: Dictionary = (sc_raw as Dictionary).duplicate(true)
		sc["pos"] = _arr_v2i(sc.get("pos", [0, 0]))
		scars.append(sc)
	st["floor_scars"] = scars

	var flumes: Array[Dictionary] = []
	for fl_raw in j.get("waterfall_flumes", []):
		if not (fl_raw is Dictionary):
			continue
		var fl: Dictionary = (fl_raw as Dictionary).duplicate(true)
		fl["source_hazard"] = _arr_v2i(fl.get("source_hazard", [-1, -1]), Vector2i(-1, -1))
		fl["landing_tile"] = _arr_v2i(fl.get("landing_tile", [0, 0]))
		if fl.has("secret_landing_tile"):
			fl["secret_landing_tile"] = _arr_v2i(fl["secret_landing_tile"], Vector2i(-1, -1))
		if fl.has("secret_window_u"):
			var swu: Array = []
			for uv in fl["secret_window_u"]:
				swu.append(float(uv))
			fl["secret_window_u"] = swu
		for ak in ["entry_tiles", "waypoints", "secret_waypoints", "side_entry_tiles"]:
			if fl.has(ak):
				var av: Array = []
				for pt in fl[ak]:
					av.append(_arr_v2i(pt))
				fl[ak] = av
		flumes.append(fl)
	st["waterfall_flumes"] = flumes

	return st

static func save_custom_stamp(stamp: Dictionary, slug: String = "") -> Dictionary:
	var raw_name: String = slug if slug.strip_edges() != "" else str(stamp.get("id", stamp.get("label", "custom_stamp")))
	var use_slug: String = Schema.sanitize_slug(raw_name)
	var abs_dir: String = ProjectSettings.globalize_path(USER_STAMPS_DIR)
	var mk_err: int = DirAccess.make_dir_recursive_absolute(abs_dir)
	if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
		return {"ok": false, "slug": use_slug, "error": "Failed to create stamps directory: %s" % abs_dir}
	var payload: Dictionary = _serialize_stamp_dict(stamp)
	payload["id"] = use_slug
	var abs_path: String = abs_dir.path_join("%s.json" % use_slug)
	var fa := FileAccess.open(abs_path, FileAccess.WRITE)
	if fa == null:
		return {"ok": false, "slug": use_slug, "path": abs_path, "error": "Failed to open stamp file for writing."}
	fa.store_string(JSON.stringify(payload, "\t"))
	fa.close()
	return {
		"ok": true,
		"slug": use_slug,
		"path": abs_path,
		"user_path": "%s/%s.json" % [USER_STAMPS_DIR, use_slug],
	}

static func list_custom_stamps() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var abs_dir: String = ProjectSettings.globalize_path(USER_STAMPS_DIR)
	var da := DirAccess.open(abs_dir)
	if da == null:
		return out
	da.list_dir_begin()
	var fn: String = da.get_next()
	while fn != "":
		if not da.current_is_dir() and fn.ends_with(".json"):
			var slug: String = fn.get_basename()
			var full_p: String = abs_dir.path_join(fn)
			var fa := FileAccess.open(full_p, FileAccess.READ)
			if fa != null:
				var txt: String = fa.get_as_text()
				fa.close()
				var parsed: Variant = JSON.parse_string(txt)
				if parsed is Dictionary:
					var st: Dictionary = _deserialize_stamp_dict(parsed as Dictionary, slug)
					st["slug"] = slug
					st["custom"] = true
					st["user_path"] = "%s/%s" % [USER_STAMPS_DIR, fn]
					out.append(st)
		fn = da.get_next()
	da.list_dir_end()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("slug", "")) < str(b.get("slug", "")))
	return out

static func delete_custom_stamp(slug: String) -> bool:
	var use_slug: String = Schema.sanitize_slug(slug)
	if use_slug == "":
		return false
	var abs_dir: String = ProjectSettings.globalize_path(USER_STAMPS_DIR)
	var abs_path: String = abs_dir.path_join("%s.json" % use_slug)
	if not FileAccess.file_exists(abs_path):
		return false
	return DirAccess.remove_absolute(abs_path) == OK
