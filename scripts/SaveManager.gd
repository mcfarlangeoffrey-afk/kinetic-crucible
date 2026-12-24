extends RefCounted
class_name SaveManager

## Persistent JSON Run Save / Load Manager for Kinetic Crucible (Godot 4)
## Saves to user://kinetic_crucible_save.json

const SAVE_PATH := "user://kinetic_crucible_save.json"
const AUDIO_SETTINGS_PATH := "user://audio_settings.cfg"
const VISUAL_SETTINGS_PATH := "user://visual_settings.cfg"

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

static func save_audio_settings(settings: Dictionary) -> bool:
	var cfg := ConfigFile.new()
	for k in settings.keys():
		cfg.set_value("audio", str(k), settings[k])
	return cfg.save(AUDIO_SETTINGS_PATH) == OK

static func load_audio_settings() -> Dictionary:
	if not FileAccess.file_exists(AUDIO_SETTINGS_PATH):
		return {}
	var cfg := ConfigFile.new()
	if cfg.load(AUDIO_SETTINGS_PATH) != OK:
		return {}
	if not cfg.has_section("audio"):
		return {}
	var out: Dictionary = {}
	for k in cfg.get_section_keys("audio"):
		out[str(k)] = cfg.get_value("audio", k)
	return out

static func save_visual_settings(settings: Dictionary) -> bool:
	var cfg := ConfigFile.new()
	for k in settings.keys():
		cfg.set_value("visual", str(k), settings[k])
	return cfg.save(VISUAL_SETTINGS_PATH) == OK

static func load_visual_settings() -> Dictionary:
	if not FileAccess.file_exists(VISUAL_SETTINGS_PATH):
		return {}
	var cfg := ConfigFile.new()
	if cfg.load(VISUAL_SETTINGS_PATH) != OK:
		return {}
	if not cfg.has_section("visual"):
		return {}
	var out: Dictionary = {}
	for k in cfg.get_section_keys("visual"):
		out[str(k)] = cfg.get_value("visual", k)
	if not out.has("smart_zoom_enabled"):
		out["smart_zoom_enabled"] = true
	if not out.has("painted_portraits_enabled"):
		out["painted_portraits_enabled"] = true
	if not out.has("atmosphere_preset"):
		out["atmosphere_preset"] = "CINEMATIC"
	else:
		var ap_norm: String = str(out["atmosphere_preset"]).strip_edges().to_upper()
		if not (ap_norm in ["ULTRA", "CINEMATIC", "CRISP", "PERFORMANCE"]):
			ap_norm = "CINEMATIC"
		out["atmosphere_preset"] = ap_norm
	return out
