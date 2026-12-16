extends RefCounted
class_name IconBank

## Kinetic Crucible — Bespoke Hand-Painted Dark-Fantasy Icon Bank (32x 64x64 RGBA8 PNGs)
## Replaces Windows system emoji across HUD chrome, hotbar medallions, flasks & overhead world badges.

const ALL_ICON_IDS: Array[String] = [
	"verb_cleave", "verb_kick", "verb_lure", "verb_act",
	"elem_fire", "elem_water", "elem_air", "elem_elec",
	"spell_prism", "spell_grapple", "spell_oil", "spell_swap",
	"spell_boulder", "spell_stomp", "spell_frost", "spell_stasis",
	"spell_fume", "spell_acid", "spell_magnet", "spell_smoke",
	"spell_snuff", "belt_oil", "belt_acid", "belt_smoke",
	"ui_lantern", "ui_lantern_off", "ui_sound", "ui_sound_off",
	"ui_music", "ui_help", "ui_crown", "ui_skull",
]

static var _cache: Dictionary = {} # String icon_id -> Texture2D
static var _portrait_cache: Dictionary = {} # String hero_id -> Texture2D

static func get_hero_portrait(hero_id: String) -> Texture2D:
	if hero_id == "":
		return null
	if _portrait_cache.has(hero_id):
		return _portrait_cache[hero_id] as Texture2D
	var res_path: String = "res://art/portraits/%s.png" % hero_id
	var tex: Texture2D = null
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(res_path) or FileAccess.file_exists(abs_path):
		var img := Image.new()
		if img.load(abs_path) == OK:
			if img.get_format() != Image.FORMAT_RGBA8:
				img.convert(Image.FORMAT_RGBA8)
			tex = ImageTexture.create_from_image(img)
	if tex == null and ResourceLoader.exists(res_path):
		tex = load(res_path) as Texture2D
	_portrait_cache[hero_id] = tex
	return tex

static func get_icon(icon_id: String) -> Texture2D:
	if icon_id == "":
		return null
	if _cache.has(icon_id):
		return _cache[icon_id] as Texture2D
	var res_path: String = "res://art/icons/%s.png" % icon_id
	var tex: Texture2D = null
	# Load directly from raw PNG first when unimported (CLI/headless/standalone safe!), falling back to ResourceLoader
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(res_path) or FileAccess.file_exists(abs_path):
		var img := Image.new()
		if img.load(abs_path) == OK:
			if img.get_format() != Image.FORMAT_RGBA8:
				img.convert(Image.FORMAT_RGBA8)
			tex = ImageTexture.create_from_image(img)
	if tex == null and ResourceLoader.exists(res_path):
		tex = load(res_path) as Texture2D
	_cache[icon_id] = tex
	return tex

static func get_verb_icon(verb_key: String) -> Texture2D:
	match verb_key:
		"melee", "cleave": return get_icon("verb_cleave")
		"kick": return get_icon("verb_kick")
		"lure": return get_icon("verb_lure")
		"act", "interact": return get_icon("verb_act")
	return get_icon("verb_cleave")

static func get_ability_icon_id(ab: Dictionary) -> String:
	var aid: String = str(ab.get("id", ""))
	match aid:
		"belt_siege_stone": return "spell_boulder"
		"belt_pocket_prism": return "spell_prism"
		"belt_fume_canister": return "spell_fume"
		"belt_blackout_dust": return "spell_snuff"
		"belt_oil_flask": return "belt_oil"
		"belt_acid_vial": return "belt_acid"
		"belt_smoke_pellet": return "belt_smoke"
		"elem_fire": return "elem_fire"
		"elem_water": return "elem_water"
		"elem_air": return "elem_air"
		"elem_elec": return "elem_elec"
	var kind: String = str(ab.get("kinetic_kind", ""))
	match kind:
		"IGNITE_TILE": return "elem_fire"
		"COAT_WET": return "elem_water"
		"PUSH_TARGET": return "elem_air"
		"BEAM_LIGHTNING": return "elem_elec"
		"CONJURE_PRISM": return "spell_prism"
		"PULL_TARGET": return "spell_grapple"
		"KINETIC_TETHER": return "spell_grapple"
		"CATALYST_BOIL": return "elem_fire"
		"VACUUM_IMPLOSION": return "spell_fume"
		"RICOCHET_WARD": return "spell_prism"
		"COAT_OIL": return "spell_oil"
		"PHASE_SWAP": return "spell_swap"
		"CONJURE_BOULDER": return "spell_boulder"
		"RADIAL_PUSH": return "spell_stomp"
		"FREEZE_LINE": return "spell_frost"
		"STASIS_LOCK": return "spell_stasis"
		"EXPLOSIVE_GAS_VENT": return "spell_fume"
		"COAT_ACID": return "spell_acid"
		"MAGNET_PULSE": return "spell_magnet"
		"SMOKE_VEIL": return "spell_smoke"
		"SNUFF_ECLIPSE": return "spell_snuff"
	return "elem_fire"

static func get_ability_icon(ab: Dictionary) -> Texture2D:
	return get_icon(get_ability_icon_id(ab))

static func get_passive_icon(passive_id: String) -> Texture2D:
	match passive_id:
		"TECTONIC_BILLIARDS": return get_icon("spell_boulder")
		"SHADOW_RIME": return get_icon("spell_smoke")
		"PRISM_DUELIST": return get_icon("spell_prism")
		"CHRONOS_SAVANT": return get_icon("spell_stasis")
		"PYRO_ALCHEMIST": return get_icon("elem_fire")
		"LODESTONE_BULWARK": return get_icon("spell_magnet")
		"ECLIPSE_WARDEN": return get_icon("spell_snuff")
		"STORM_AMPLIFIER": return get_icon("elem_elec")
		"CORROSIVE_GRIT": return get_icon("spell_acid")
		"SIEGE_ENGINEER": return get_icon("spell_frost")
	return get_icon("spell_prism")

static func get_status_icon(status_key: String) -> Texture2D:
	match status_key:
		"burn", "FIRE": return get_icon("elem_fire")
		"wet", "WET": return get_icon("elem_water")
		"brittle", "frost", "ICE": return get_icon("spell_frost")
		"shock", "ELEC": return get_icon("elem_elec")
		"acid", "ACID": return get_icon("spell_acid")
		"oil", "OIL": return get_icon("spell_oil")
		"crown", "overseer": return get_icon("ui_crown")
		"skull", "boss": return get_icon("ui_skull")
	return null

static func clear_cache() -> void:
	_cache.clear()
	_portrait_cache.clear()
