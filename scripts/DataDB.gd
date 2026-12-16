extends Node

## Global Hero Roster Registry for Kinetic Crucible (4 Asymmetrical Crucible Order Heroes)
## Loaded directly from res://data/heroes.json.

var heroes_by_id: Dictionary = {}
var all_heroes: Array = []

func _ready() -> void:
	_load_heroes()
	print("[DataDB] Loaded %d Crucible Order heroes." % all_heroes.size())

func _read_json(res_path: String) -> Variant:
	if not FileAccess.file_exists(res_path):
		push_error("[DataDB] Missing data file: " + res_path)
		return null
	var f := FileAccess.open(res_path, FileAccess.READ)
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if parsed == null:
		push_error("[DataDB] Invalid JSON in: " + res_path)
	return parsed

func _load_heroes() -> void:
	all_heroes.clear()
	heroes_by_id.clear()
	var data = _read_json("res://data/heroes.json")
	if data is Dictionary and data.has("heroes"):
		all_heroes = data["heroes"]
		for h in all_heroes:
			heroes_by_id[str(h.get("id", ""))] = h

func get_hero_by_id(hero_id: String) -> Dictionary:
	return heroes_by_id.get(hero_id, {})
