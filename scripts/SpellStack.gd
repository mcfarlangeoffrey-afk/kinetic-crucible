extends RefCounted
class_name SpellStack

## LIFO Spell Stack & 90-Degree Prism Beam Tracer for Kinetic Crucible (Godot 4)
## Supports Last-In, First-Out spell resolution, priority holding, and 90-degree Prism beam ricochets.

var items: Array = [] # Array of Dictionaries: { "card": Dictionary, "caster": String, "target_dir": Vector2i }
var auto_resolve: bool = false

func push_spell(card: Dictionary, caster: String, target_dir: Vector2i) -> void:
	items.append({
		"card": card,
		"caster": caster,
		"target_dir": target_dir,
	})

func is_empty() -> bool:
	return items.is_empty()

func size() -> int:
	return items.size()

func pop_top() -> Dictionary:
	if items.is_empty():
		return {}
	return items.pop_back()

func clear() -> void:
	items.clear()

static func rotate_prism_orientation(current: String) -> String:
	match current:
		"NE": return "SE"
		"SE": return "SW"
		"SW": return "NW"
		_: return "NE"

static func reflect_dir_through_prism(in_dir: Vector2i, orientation: String) -> Vector2i:
	# 90-degree mirror bounce based on prism orientation ("NE" = /, "SE" = \, etc.)
	if orientation == "NE" or orientation == "SW":
		# '/' mirror: (1,0)->(0,-1), (0,1)->(-1,0), (-1,0)->(0,1), (0,-1)->(1,0)
		return Vector2i(-in_dir.y, -in_dir.x)
	else:
		# '\' mirror: (1,0)->(0,1), (0,1)->(1,0), (-1,0)->(0,-1), (0,-1)->(-1,0)
		return Vector2i(in_dir.y, in_dir.x)

static func trace_beam(
	start: Vector2i,
	init_dir: Vector2i,
	max_steps: int,
	walls: Dictionary,
	entities: Array,
	closed_doors: Dictionary = {},
	can_hit_player: bool = false,
	ignore_ent: Dictionary = {}
) -> Dictionary:
	var path: Array[Vector2i] = [start]
	var hit_entities: Array = []
	var bounced: bool = false
	var hit_door := Vector2i(-1, -1)
	var hit_wall := Vector2i(-1, -1)
	var cur: Vector2i = start
	var dir: Vector2i = init_dir

	for _step in range(max_steps):
		var next_p: Vector2i = cur + dir
		if walls.has(next_p):
			hit_wall = next_p
			break
		if closed_doors.has(next_p):
			path.append(next_p)
			hit_door = next_p
			break
		cur = next_p
		path.append(cur)

		# Check entity at tile (supports 2x2 Bosses & multi-tile entities!)
		for e in entities:
			if int(e.get("hp", 0)) <= 0:
				continue
			if not ignore_ent.is_empty() and e == ignore_ent:
				continue
			var ep: Vector2i = e["pos"]
			var sz_t: int = int(e.get("size_tiles", 1))
			if cur.x >= ep.x and cur.x < ep.x + sz_t and cur.y >= ep.y and cur.y < ep.y + sz_t:
				if e.get("kind") == "PROP" and e.get("prop_kind") == "PRISM":
					dir = reflect_dir_through_prism(dir, str(e.get("orientation", "NE")))
					bounced = true
					break
				elif can_hit_player or e.get("kind") != "PLAYER":
					hit_entities.append(e)
					return {
						"path": path,
						"hits": hit_entities,
						"bounced": bounced,
						"hit_door": hit_door,
						"hit_wall": hit_wall,
						"end_pos": cur,
					}
	return {
		"path": path,
		"hits": hit_entities,
		"bounced": bounced,
		"hit_door": hit_door,
		"hit_wall": hit_wall,
		"end_pos": cur,
	}
