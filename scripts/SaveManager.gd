extends RefCounted
class_name SaveManager

## Persistent JSON Run Save / Load Manager for Kinetic Crucible (Godot 4)
## Saves to user://kinetic_crucible_save.json

const SAVE_PATH := "user://kinetic_crucible_save.json"

static func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

static func save_run(payload: Dictionary) -> bool:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true

static func load_run() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if parsed is Dictionary:
		return parsed
	return {}

static func delete_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
