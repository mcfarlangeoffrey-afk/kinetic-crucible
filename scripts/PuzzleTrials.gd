extends RefCounted
class_name PuzzleTrials

## Hand-Crafted Zero-Creature Physics Puzzle Rooms ("Crucible Trials")
## Pure Rube Goldberg crossing puzzles — zero enemies, pure physics & spatial wit!

static func generate_trial(trial_num: int = 1) -> Dictionary:
	match trial_num:
		_:
			return _build_trial_1_crucible_crossing()

static func _build_trial_1_crucible_crossing() -> Dictionary:
	# Trial I: "The Crucible Crossing"
	# Zero creatures. Cross from West (4,7) to the Sealed Vault Stairs at (16,7)!
	# - Barrier 1 (x=7): Smash the Cracked Wall (7,5) with the Boulder (5,5) OR burn the Barred Wood Door (7,9)!
	# - Barrier 2 (x=12): Bottomless Chasm! Power the Arcane Pylon at (14,7) around the Pillar (11,7)
	#   by bouncing Arc Conduit off a Conjured 90° Prism at (10,4) -> Ancient Prism (SE) at (14,4) -> Pylon (14,7)!
	# - Barrier 3 (x=15): Barred Wooden Vault Door at (15,7) — ignite the Crimson Carpet or gale the Brazier!
	var map_w: int = 21
	var map_h: int = 15
	var walls: Dictionary = {}
	var chasms: Dictionary = {}
	var doors: Dictionary = {}
	var elevation: Dictionary = {}
	var ramps: Dictionary = {}
	var surfaces: Dictionary = {}
	var carpets: Dictionary = {}

	# Fill perimeter and outer margin with solid stone
	for y in range(map_h):
		for x in range(map_w):
			var p := Vector2i(x, y)
			if x <= 2 or x >= 18 or y <= 2 or y >= 12:
				walls[p] = "SOLID_STONE"
			else:
				elevation[p] = 1

	# --- BARRIER 1: Dividing Wall at x = 7 ---
	for y in range(3, 12):
		walls[Vector2i(7, y)] = "SOLID_STONE"
	# Breachable Cracked Wall at (7, 5) directly East of the Boulder at (5, 5)
	walls[Vector2i(7, 5)] = "CRACKED_WALL"
	# Barred Wooden Door at (7, 9) — cannot be opened by hand, must be burned down!
	walls.erase(Vector2i(7, 9))
	doors[Vector2i(7, 9)] = {
		"pos": Vector2i(7, 9),
		"material": "WOOD",
		"open": false,
		"barred": true,
	}

	# Elevated High Dais (z=2) on the West-North side with Ramp for Boulder launch
	for x in range(4, 7):
		elevation[Vector2i(x, 4)] = 2
		elevation[Vector2i(x, 5)] = 2
	ramps[Vector2i(4, 6)] = Vector2i(0, 1)
	ramps[Vector2i(6, 6)] = Vector2i(0, 1)

	# Crimson Carpet fuse leading from West room right up to Barred Door (7, 9)
	for x in range(4, 8):
		carpets[Vector2i(x, 9)] = true

	# --- BARRIER 2: Bottomless Chasm at x = 12 ---
	for y in range(3, 12):
		chasms[Vector2i(12, y)] = true

	# Solid Stone Pillar at (11, 8) blocking a direct straight shot at the Arcane Pylon (14, 8)
	walls[Vector2i(11, 8)] = "SOLID_STONE"

	# Subtle decorative sunken basin under the optics sightline (z=0)
	for x in range(9, 12):
		elevation[Vector2i(x, 9)] = 0
		elevation[Vector2i(x, 10)] = 0
	surfaces[Vector2i(10, 9)] = "WET"
	surfaces[Vector2i(10, 10)] = "WET"

	# --- BARRIER 3: Vault Wall at x = 15 with Barred Wooden Vault Door at (15, 7) ---
	for y in range(3, 12):
		walls[Vector2i(15, y)] = "SOLID_STONE"
	walls.erase(Vector2i(15, 7))
	doors[Vector2i(15, 7)] = {
		"pos": Vector2i(15, 7),
		"material": "WOOD",
		"open": false,
		"barred": true,
	}

	# Crimson Carpet fuse across the East landing straight into the Vault Door (15, 7)
	for x in range(13, 16):
		carpets[Vector2i(x, 7)] = true

	# Props — ZERO monsters!
	var props: Array = [
		# West Chamber: Boulder lined up with Cracked Wall (7, 5)
		{
			"id": "trial_boulder_1",
			"name": "Siege Boulder",
			"kind": "PROP",
			"prop_kind": "BOULDER",
			"pos": Vector2i(5, 5),
			"hp": 30,
			"max_hp": 30,
		},
		# West Chamber: Lit Brazier + Oil Cask for burning the Barred Door (7, 9)
		{
			"id": "trial_brazier_w",
			"name": "Lit Brazier",
			"kind": "PROP",
			"prop_kind": "BRAZIER",
			"pos": Vector2i(4, 10),
			"hp": 99,
			"max_hp": 99,
			"light_color": Color("#ff9d2e"),
			"light_energy": 1.85,
			"light_scale": 3.4,
			"embers": true,
		},
		{
			"id": "trial_oil_w",
			"name": "Oil Cask",
			"kind": "PROP",
			"prop_kind": "OIL_CASK",
			"pos": Vector2i(5, 10),
			"hp": 1,
			"max_hp": 1,
		},
		# Center Chamber: Warm torchlight brazier
		{
			"id": "trial_brazier_c",
			"name": "Lit Brazier",
			"kind": "PROP",
			"prop_kind": "BRAZIER",
			"pos": Vector2i(9, 6),
			"hp": 99,
			"max_hp": 99,
			"light_color": Color("#ff9d2e"),
			"light_energy": 1.85,
			"light_scale": 3.4,
			"embers": true,
		},
		# Across the Chasm: Pre-placed Ancient 90° Prism (SE = '\' mirror: East -> South!)
		{
			"id": "trial_prism_east",
			"name": "Ancient 90° Prism",
			"kind": "PROP",
			"prop_kind": "PRISM",
			"orientation": "SE",
			"pos": Vector2i(14, 4),
			"hp": 25,
			"max_hp": 25,
			"light_color": Color("#38bdf8"),
			"light_energy": 1.4,
			"light_scale": 2.4,
		},
		# Across the Chasm: Dormant Arcane Pylon — Zap with Arc Conduit to raise Bridge at (12, 6..8)!
		{
			"id": "trial_pylon_1",
			"name": "Arcane Bridge Pylon",
			"kind": "PROP",
			"prop_kind": "ARC_PYLON",
			"powered": false,
			"bridge_tiles": [Vector2i(12, 6), Vector2i(12, 7), Vector2i(12, 8)],
			"pos": Vector2i(14, 8),
			"hp": 99,
			"max_hp": 99,
			"light_color": Color("#22d3ee"),
			"light_energy": 1.6,
			"light_scale": 2.8,
		},
		# East Landing: Lit Brazier near the final Carpet & Barred Vault Door
		{
			"id": "trial_brazier_e",
			"name": "Lit Brazier",
			"kind": "PROP",
			"prop_kind": "BRAZIER",
			"pos": Vector2i(13, 5),
			"hp": 99,
			"max_hp": 99,
			"light_color": Color("#ff9d2e"),
			"light_energy": 1.8,
			"light_scale": 3.2,
			"embers": true,
		},
	]

	var room_meta: Array = [
		{
			"name": "Trial I: The Crucible Crossing",
			"rect": Rect2i(3, 3, 15, 9),
			"shape": "TRIAL",
		}
	]

	return {
		"map_w": map_w,
		"map_h": map_h,
		"walls": walls,
		"chasms": chasms,
		"doors": doors,
		"elevation": elevation,
		"ramps": ramps,
		"carpets": carpets,
		"room_meta": room_meta,
		"surfaces": surfaces,
		"traps": [],
		"props": props,
		"monsters": [],
		"player_pos": Vector2i(4, 7),
		"stairs_pos": Vector2i(16, 7),
		"is_trial": true,
		"trial_title": "Trial I: The Crucible Crossing",
		"trial_goal": "Cross the chamber and reach the Golden Exit Stairs (zero enemies!).",
	}
