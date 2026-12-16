extends RefCounted
class_name RelicSystem

## Stackable Physics-Bending Crucible Relics for Kinetic Crucible (Godot 4)
## Zero inventory clutter — every Relic permanently stacks & bends dungeon physics!

static func get_all_relics() -> Array:
	return [
		{
			"id": "RELIC_MOLTEN_BOULDER",
			"icon": "🌋",
			"name": "Molten Core",
			"color": Color("#f97316"),
			"desc": "Boulders ignite Oil & burst into Fire wherever they slam walls or crush foes!",
		},
		{
			"id": "RELIC_SCALDING_STEAM",
			"icon": "☁",
			"name": "Scalding Kettle",
			"color": Color("#e2e8f0"),
			"desc": "Steam clouds scald enemies for 4 DMG when created (Tidepool on Fire or Heat on Water)!",
		},
		{
			"id": "RELIC_TESLA_COIL",
			"icon": "⚡",
			"name": "Tesla Coil",
			"color": Color("#38bdf8"),
			"desc": "Wet Conduction & Arc Conduit deal +4 bonus Electricity damage!",
		},
		{
			"id": "RELIC_LODESTONE",
			"icon": "🧲",
			"name": "Impact Resonator",
			"color": Color("#60a5fa"),
			"desc": "Wall & Cliff Slams emit a shockwave dealing 3 DMG to all foes adjacent to the impact!",
		},
		{
			"id": "RELIC_NAPALM_PITCH",
			"icon": "🔥",
			"name": "Napalm Pitch",
			"color": Color("#fb923c"),
			"desc": "Oil flows +1 tile farther downhill & ground Fires burn +3 turns longer!",
		},
		{
			"id": "RELIC_RIME_CLEATS",
			"icon": "❄",
			"name": "Rime Cleats",
			"color": Color("#67e8f9"),
			"desc": "Foes shoved onto Ice take +3 Shatter damage when slamming walls!",
		},
		{
			"id": "RELIC_VACUUM_GALE",
			"icon": "💨",
			"name": "Gale Dynamo",
			"color": Color("#a7f3d0"),
			"desc": "Casting Gale Thrust shaves -1.0s (-1t) off all other active ability cooldowns!",
		},
		{
			"id": "RELIC_AEGIS_WARD",
			"icon": "🛡",
			"name": "Aegis Ward",
			"color": Color("#93c5fd"),
			"desc": "Start every new floor with +8 Ward (absorbs enemy hits & self-damage first)!",
		},
		{
			"id": "RELIC_BLAST_POWDER",
			"icon": "💥",
			"name": "Blast Powder",
			"color": Color("#ef4444"),
			"desc": "All Fire Explosions & Ignited Oil pools deal +4 bonus damage!",
		},
		{
			"id": "RELIC_PRISM_LENS",
			"icon": "◇",
			"name": "Prism Lens",
			"color": Color("#7dd3fc"),
			"desc": "Bouncing Arc Conduit off a Prism deals +5 DMG, resets its cooldown & grants +1 max Pocket Prism!",
		},
		{
			"id": "RELIC_TITAN_KNUCKLES",
			"icon": "🪨",
			"name": "Titan Knuckles",
			"color": Color("#fbbf24"),
			"desc": "+2 Impact Force & +2 Max Shove tiles — smash Cracked Walls & Stone with ease!",
		},
		{
			"id": "RELIC_HOURGLASS",
			"icon": "⏳",
			"name": "Hourglass Shard",
			"color": Color("#c084fc"),
			"desc": "Reduces all active ability cooldowns by -25% (-1t turn-based, min 0.6s)!",
		},
	]

static func roll_draft_choices(owned_ids: Dictionary, rng: RandomNumberGenerator, count: int = 3) -> Array:
	var pool: Array = []
	for r in get_all_relics():
		if not owned_ids.has(str(r["id"])):
			pool.append(r)
	if pool.is_empty():
		pool = get_all_relics().duplicate()
	# Fisher-Yates shuffle
	for i in range(pool.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Dictionary = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var out: Array = []
	for k in range(mini(count, pool.size())):
		out.append(pool[k])
	return out
