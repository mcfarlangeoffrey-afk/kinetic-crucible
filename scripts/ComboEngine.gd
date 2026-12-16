extends RefCounted
class_name ComboEngine

const KineticPhys = preload("res://scripts/KineticPhysics.gd")

## Rube Goldberg Chain-Reaction Engine for Kinetic Crucible (Godot 4.7)
## - Tracks multi-turn & multi-step domino chains (Slide -> Gravity Drop -> Domino -> Ignite -> Chasm)
## - Computes Wet-tile flood-fill Chain Lightning conduction
## - Predicts live turn-segmented Shove/Roll/Ice/Domino trajectories (Turn 1, 2, 3...) BEFORE clicking!

var chain_count: int = 0
var chain_events: Array[String] = []
var suppress_credit: int = 0

func reset_chain() -> void:
	chain_count = 0
	chain_events.clear()

func begin_suppress_credit() -> void:
	suppress_credit += 1

func end_suppress_credit() -> void:
	suppress_credit = maxi(0, suppress_credit - 1)

func register_link(label: String) -> int:
	if suppress_credit > 0:
		return 0
	chain_count += 1
	chain_events.append(label)
	return chain_count

func get_bonus_xp() -> int:
	if chain_count < 2:
		return 0
	return chain_count * 10

func get_chain_rewards() -> Dictionary:
	# Escalating physics-combo rewards: cooldown acceleration, defensive Ward & bonus XP!
	return {
		"cd_shave": 2 if chain_count >= 3 else (1 if chain_count >= 2 else 0),
		"bonus_ward": 5 if chain_count >= 4 else 0,
		"xp": get_bonus_xp(),
	}

func get_banner_title() -> String:
	if chain_count >= 5:
		return "👑 %d× RUBE GOLDBERG MASTERPIECE!" % chain_count
	elif chain_count >= 4:
		return "🔥 %d× CRUCIBLE CATACLYSM!" % chain_count
	elif chain_count >= 3:
		return "⚡ %d× DOMINO CHAIN!" % chain_count
	elif chain_count == 2:
		return "✨ 2× CHAIN REACTION!"
	return ""

func get_in_motion_label() -> String:
	if chain_count <= 0:
		return "⛓ PHYSICS IN MOTION…"
	var recent: Array[String] = []
	var start_i: int = maxi(0, chain_events.size() - 3)
	for i in range(start_i, chain_events.size()):
		recent.append(chain_events[i])
	return "⛓ CHAIN IN MOTION · %d×  (%s)" % [chain_count, " → ".join(PackedStringArray(recent))]

static func get_connected_wet_tiles(start: Vector2i, surfaces: Dictionary) -> Array[Vector2i]:
	if str(surfaces.get(start, "")) != "WET":
		return []
	var out: Array[Vector2i] = []
	var visited: Dictionary = {start: true}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		out.append(cur)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var np: Vector2i = cur + d
			if not visited.has(np) and str(surfaces.get(np, "")) == "WET":
				visited[np] = true
				queue.append(np)
	return out

static func predict_shove_path(
	start: Vector2i,
	dir: Vector2i,
	steps: int,
	walls: Dictionary,
	chasms: Dictionary,
	surfaces: Dictionary,
	entities: Array,
	moving_ent: Dictionary,
	doors: Dictionary = {},
	elevation: Dictionary = {},
	ramps: Dictionary = {},
	liquid_volume: Dictionary = {},
	base_force: int = 3,
	weak_ledges: Dictionary = {}
) -> Dictionary:
	# Multi-turn deterministic trajectory preview using exact KineticPhysics step budgets (2 flat / 3 downhill or Ice)!
	var is_b: bool = (str(moving_ent.get("prop_kind", "")) == "BOULDER")
	var init_k: Dictionary = KineticPhys.create_momentum(dir, steps, base_force, is_b)
	return KineticPhys.predict_turn_segmented_path(
		start, init_k, walls, chasms, surfaces, entities, moving_ent, doors, elevation, ramps, liquid_volume, weak_ledges
	)
