extends Node
class_name AudioFX

const AudioSynth = preload("res://scripts/AudioSynth.gd")

## AAA Real-Foley Spatial Audio, De-Boxed Room DSP & Isometric Viewport Culling Engine (Godot 4.7)
## - Loads mastered 44.1 kHz 16-bit CC0/Royalty-Free physical Foley WAVs (zero runtime synthesis stalls!)
## - Eliminates pitched ambient sine drones & 8s loops in favor of quiet non-tonal room/hearth/waterfall beds
## - Enforces 500px isometric screen-edge voice culling & 2-voice cap on background Foundry machinery
## - De-boxed SFX EQ (-3.5 dB @ 320 Hz, -3.0 dB @ 1 kHz) + tight damped stone-room early reflection
## - Priority mix hierarchy shielding foreground player agency from polyphony ducking

const MACHINERY_CULL_RADIUS_PX := 500.0
const LATCH_CULL_RADIUS_PX := 380.0
const WORLD_SFX_CULL_RADIUS_PX := 1150.0
const WATERFALL_AUDIBLE_RADIUS_PX := 480.0
const MAX_MACHINERY_VOICES := 2

const COOLDOWN_MS := {
	"boom": 125,
	"fire": 95,
	"prism": 80,
	"elec_arc": 85,
	"domino": 65,
	"splash": 70,
	"steam": 145,
	"ice": 80,
	"oil": 85,
	"cask_shatter": 85,
	"wind": 85,
	"slash": 60,
	"hurt": 110,
	"crit": 90,
	"forge": 85,
	"cast": 70,
	"roll": 75,
	"step": 55,
	"step_wood": 55,
	"step_ice": 55,
	"step_metal": 60,
	"fanfare": 250,
	"parry": 75,
	"kick": 70,
	"shield_block": 75,
	"dash": 85,
	"crossbow_lock": 90,
	"crossbow_shot": 70,
	"coin_clink": 85,
	"wood_crack": 75,
	"wood_collapse": 130,
	"rope_snap": 80,
	"chandelier_crash": 140,
	"pillar_crumble": 140,
	"alert_huh": 160,
	"alert_spotted": 220,
	"hitstop_thump": 85,
	"focus_in": 160,
	"focus_out": 140,
	"stasis_lock": 95,
	"stasis_tick": 55,
	"stasis_release": 110,
	"acid_sizzle": 95,
	"gas_vent": 95,
	"gas_implode": 130,
	"smoke_poof": 95,
	"magnet_pulse": 110,
	"void_snuff": 100,
	"flask_shatter": 75,
	"combo_chime": 70,
	"challenge_complete": 250,
	"overseer_slain": 260,
	"heartbeat": 700,
	"ui_click": 40,
	"ui_arm": 45,
	"ui_error": 75,
	"iron_land": 75,
	"winch_clack": 380,
	"machinery_latch": 420,
	"piston_thud": 380,
	"vent_flare": 420,
	"coil_spark": 420,
	"gate_slide": 360,
	"brute_horn": 240,
	"brass_clutch": 80,
	"tunnel_breach": 130,
	"eclipse_chain": 60,
	"eclipse_veil": 150,
	"sky_catalysis": 90,
	"chronos_paradox": 160,
}

const MAX_VOL_DB := {
	"boom": -5.0,
	"fire": -6.5,
	"prism": -7.5,
	"elec_arc": -6.0,
	"crit": -4.8,
	"forge": -6.0,
	"fanfare": -6.5,
	"steam": -8.5,
	"hurt": -5.8,
	"parry": -4.5,
	"kick": -4.5,
	"slash": -5.0,
	"chandelier_crash": -5.2,
	"pillar_crumble": -5.5,
	"gas_implode": -5.0,
	"stasis_release": -5.5,
	"challenge_complete": -5.2,
	"overseer_slain": -5.0,
	"ui_click": -7.5,
	"ui_arm": -6.5,
	"ui_error": -7.0,
	"iron_land": -6.5,
	"step_metal": -12.5,
	"winch_clack": -12.0,
	"machinery_latch": -12.0,
	"piston_thud": -12.5,
	"vent_flare": -14.0,
	"coil_spark": -13.5,
	"gate_slide": -12.0,
	"brute_horn": -4.8,
	"cask_shatter": -5.8,
	"heartbeat": -12.5,
	"brass_clutch": -6.0,
	"tunnel_breach": -4.8,
	"eclipse_chain": -6.0,
	"eclipse_veil": -5.5,
	"sky_catalysis": -5.2,
	"chronos_paradox": -4.8,
}

const PRIORITY_KEYS := {
	"slash": true,
	"kick": true,
	"parry": true,
	"crit": true,
	"hurt": true,
	"hitstop_thump": true,
	"combo_chime": true,
	"brute_horn": true,
	"challenge_complete": true,
	"overseer_slain": true,
	"tunnel_breach": true,
	"chronos_paradox": true,
	"sky_catalysis": true,
	"eclipse_veil": true,
}

const COMBAT_PULSE_KEYS := {
	"slash": true,
	"kick": true,
	"parry": true,
	"crit": true,
	"hurt": true,
	"boom": true,
	"elec_arc": true,
	"cask_shatter": true,
	"pillar_crumble": true,
	"chandelier_crash": true,
	"gas_implode": true,
	"brute_horn": true,
}

const NON_FOCUS_PITCH_KEYS := {
	"focus_in": true,
	"focus_out": true,
	"ui_click": true,
	"ui_arm": true,
	"ui_error": true,
	"heartbeat": true,
	"challenge_complete": true,
	"overseer_slain": true,
	"brass_clutch": true,
	"eclipse_chain": true,
	"sky_catalysis": true,
	"chronos_paradox": true,
}

# Warm, natural D-minor pentatonic intervals for chain escalation (capped <= 1.28!)
const COMBO_PITCH_STEPS: Array[float] = [1.0, 1.060, 1.122, 1.189, 1.250]
const PARRY_CHAIN_PITCH_STEPS: Array[float] = [1.06, 1.14, 1.22, 1.28]
const CALLOUT_COOLDOWN_MS := {
	"PERFECT_PARRY": 45,
	"COUNTER": 55,
	"PUNISH": 55,
	"VOLLEY_SPIKE": 55,
	"MOMENTUM": 110,
}

const SFX_BUS_TRIM_DB := 6.0
const MUSIC_BUS_TRIM_DB := 9.0

var enabled: bool = true
var music_enabled: bool = true
var sfx_volume_db: float = 0.0
var music_volume_db: float = -17.5
var _players: Array[AudioStreamPlayer] = []
var _players_2d: Array[AudioStreamPlayer2D] = []
var _p2d_is_machinery: Array[bool] = []
var _music_player: AudioStreamPlayer = null
var _biome_layer_player: AudioStreamPlayer = null
var _waterfall_player: AudioStreamPlayer = null
var _biome_bed_cache: Dictionary = {}
var _active_biome_chap: int = -1
var _streams: Dictionary = {}
var _next_p: int = 0
var _next_p2d: int = 0
var _last_play_ms: Dictionary = {}
var _last_variant_idx: Dictionary = {}

# Live Crucible Focus DSP bus effect handles
var _sfx_lp: AudioEffectLowPassFilter = null
var _sfx_reverb: AudioEffectReverb = null
var _sfx_eq: AudioEffectEQ = null
var _music_lp: AudioEffectLowPassFilter = null
var _focus_blend: float = 0.0

# Spatial listener & dynamic ambience state
var _listener_wpos: Vector2 = Vector2.ZERO
var _has_listener_wpos: bool = false
var _waterfall_dist_px: float = 99999.0
var waterfall_audible_active: bool = false
var _combat_duck_timer: float = 0.0
var _amb_duck_db: float = 0.0
var _detail_timer: float = 18.0

# Telemetry counters for automated spatial-culling audits
var machinery_culled_count: int = 0
var machinery_played_count: int = 0
var max_concurrent_machinery_observed: int = 0
var last_played_key: String = ""

func _ready() -> void:
	_setup_audio_buses()
	var sfx_bus: StringName = &"SFX" if AudioServer.get_bus_index("SFX") >= 0 else &"Master"
	var music_bus: StringName = &"Music" if AudioServer.get_bus_index("Music") >= 0 else &"Master"

	for _i in range(10):
		var p := AudioStreamPlayer.new()
		p.bus = sfx_bus
		p.volume_db = -10.0
		add_child(p)
		_players.append(p)

	for _j in range(12):
		var p2 := AudioStreamPlayer2D.new()
		p2.bus = sfx_bus
		p2.volume_db = -10.0
		p2.max_distance = 2400.0
		p2.attenuation = 0.85
		p2.panning_strength = 1.15
		add_child(p2)
		_players_2d.append(p2)
		_p2d_is_machinery.append(false)

	_music_player = AudioStreamPlayer.new()
	_music_player.bus = music_bus
	_music_player.volume_db = music_volume_db
	add_child(_music_player)
	var bgm: AudioStreamWAV = _load_foley_wav("res://audio/ambience/amb_cavern_air.wav", Callable(AudioSynth, "gen_dark_dungeon_ambience"), true)
	_music_player.stream = bgm
	if music_enabled:
		_music_player.play()

	_biome_layer_player = AudioStreamPlayer.new()
	_biome_layer_player.bus = music_bus
	_biome_layer_player.volume_db = music_volume_db - 2.0
	add_child(_biome_layer_player)

	_waterfall_player = AudioStreamPlayer.new()
	_waterfall_player.bus = music_bus
	_waterfall_player.volume_db = -60.0
	var wf_wav: AudioStreamWAV = _load_foley_wav("res://audio/ambience/amb_waterfall_rush.wav", Callable(), true)
	if wf_wav != null:
		_waterfall_player.stream = wf_wav
	add_child(_waterfall_player)

	_build_streams()
	set_process(true)

static func _load_raw_pcm_wav(res_path: String, looping: bool = false) -> AudioStreamWAV:
	if not FileAccess.file_exists(res_path):
		return null
	var f := FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return null
	var total_len: int = int(f.get_length())
	if total_len < 44:
		return null
	var riff: String = f.get_buffer(4).get_string_from_ascii()
	f.get_32()
	var wave_id: String = f.get_buffer(4).get_string_from_ascii()
	if riff != "RIFF" or wave_id != "WAVE":
		return null
	var sample_rate: int = 44100
	var channels: int = 1
	var bits: int = 16
	var pcm_data := PackedByteArray()
	while f.get_position() + 8 <= total_len:
		var cid: String = f.get_buffer(4).get_string_from_ascii()
		var csz: int = int(f.get_32())
		var chunk_start: int = int(f.get_position())
		var next_pos: int = chunk_start + csz + (csz & 1)
		if cid == "fmt " and csz >= 16:
			var fmt_tag: int = int(f.get_16())
			channels = int(f.get_16())
			sample_rate = int(f.get_32())
			f.get_32()
			f.get_16()
			bits = int(f.get_16())
			if fmt_tag != 1 or bits != 16:
				return null
		elif cid == "data" and csz > 0:
			var avail: int = mini(csz, total_len - int(f.get_position()))
			pcm_data = f.get_buffer(avail)
			break
		if next_pos <= chunk_start or next_pos > total_len:
			break
		f.seek(next_pos)
	if pcm_data.size() < 4:
		return null
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = (channels == 2)
	wav.data = pcm_data
	if looping:
		var bytes_per_frame: int = maxi(2, channels * 2)
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(pcm_data.size() / bytes_per_frame)
	return wav

func _load_foley_wav(res_path: String, fallback: Callable, looping: bool = false) -> AudioStreamWAV:
	var loaded: AudioStreamWAV = _load_raw_pcm_wav(res_path, looping)
	if loaded != null:
		return loaded
	if fallback.is_valid():
		var gen: AudioStreamWAV = fallback.call() as AudioStreamWAV
		if gen != null and looping:
			gen.loop_mode = AudioStreamWAV.LOOP_FORWARD
			gen.loop_begin = 0
			gen.loop_end = int(gen.data.size() / 2)
		return gen
	return null

func _reg_sfx(key: String, fallback: Callable) -> void:
	var w: AudioStreamWAV = _load_foley_wav("res://audio/sfx/%s.wav" % key, fallback, false)
	if w != null:
		_streams[key] = w

func _build_streams() -> void:
	# 1) Foundational & Expanded Round-Robin Surface Footsteps / Slashes (Real 44.1 kHz CC0 Foley)
	_reg_sfx("step", func(): return AudioSynth.gen_stone_step(0.058, 0.26, 101))
	_reg_sfx("step_1", func(): return AudioSynth.gen_stone_step(0.062, 0.25, 107))
	_reg_sfx("step_2", func(): return AudioSynth.gen_stone_step(0.055, 0.27, 113))
	_reg_sfx("step_3", func(): return AudioSynth.gen_stone_step(0.060, 0.26, 127))
	_reg_sfx("step_4", func(): return AudioSynth.gen_stone_step(0.057, 0.25, 139))
	_reg_sfx("step_wood_0", func(): return AudioSynth.gen_wood_step(0.078, 0.28, 149))
	_reg_sfx("step_wood_1", func(): return AudioSynth.gen_wood_step(0.072, 0.27, 157))
	_reg_sfx("step_wood_2", func(): return AudioSynth.gen_wood_step(0.075, 0.27, 167))
	_reg_sfx("step_wood_3", func(): return AudioSynth.gen_wood_step(0.070, 0.28, 179))
	_reg_sfx("step_ice_0", func(): return AudioSynth.gen_ice_step(0.075, 0.26, 163))
	_reg_sfx("step_ice_1", func(): return AudioSynth.gen_ice_step(0.070, 0.25, 173))
	_reg_sfx("step_ice_2", func(): return AudioSynth.gen_ice_step(0.073, 0.25, 181))
	_reg_sfx("step_metal_0", func(): return AudioSynth.gen_stone_step(0.064, 0.24, 191))
	_reg_sfx("step_metal_1", func(): return AudioSynth.gen_stone_step(0.068, 0.24, 197))
	_reg_sfx("step_metal_2", func(): return AudioSynth.gen_stone_step(0.062, 0.25, 199))
	_reg_sfx("step_metal_3", func(): return AudioSynth.gen_stone_step(0.066, 0.24, 211))

	_reg_sfx("roll", func(): return AudioSynth.gen_stone_roll(0.125, 0.36, 131))
	_reg_sfx("slash", func(): return AudioSynth.gen_blade_whoosh(0.115, 0.36, 202))
	_reg_sfx("slash_1", func(): return AudioSynth.gen_blade_whoosh(0.120, 0.35, 211))
	_reg_sfx("slash_2", func(): return AudioSynth.gen_blade_whoosh(0.110, 0.37, 223))
	_reg_sfx("slash_3", func(): return AudioSynth.gen_blade_whoosh(0.118, 0.36, 229))
	_reg_sfx("hurt", func(): return AudioSynth.gen_hurt_thud(0.135, 0.38, 277))
	_reg_sfx("crit", func(): return AudioSynth.gen_hurt_thud(0.18, 0.44, 283))
	_reg_sfx("cast", func(): return AudioSynth.gen_arcane_cast(0.16, 0.34, 241))
	_reg_sfx("boom", func(): return AudioSynth.gen_warm_explosion(0.42, 0.46))
	_reg_sfx("boom_1", func(): return AudioSynth.gen_warm_explosion(0.45, 0.48))
	_reg_sfx("boom_2", func(): return AudioSynth.gen_warm_explosion(0.40, 0.45))
	_reg_sfx("fire", func(): return AudioSynth.gen_flame_whoosh(0.24, 0.38, 317))
	_reg_sfx("ice", func(): return AudioSynth.gen_frost_chime(0.19, 0.32, 353))
	_reg_sfx("oil", func(): return AudioSynth.gen_oil_slosh(0.19, 0.38, 389))
	_reg_sfx("oil_1", func(): return AudioSynth.gen_oil_slosh(0.20, 0.37, 397))
	_reg_sfx("wind", func(): return AudioSynth.gen_wind_gust(0.24, 0.36, 419))
	_reg_sfx("splash_0", func(): return AudioSynth.gen_water_splash(0.16, 0.40, 401, 275.0))
	_reg_sfx("splash_1", func(): return AudioSynth.gen_water_splash(0.19, 0.42, 509, 315.0))
	_reg_sfx("splash_2", func(): return AudioSynth.gen_water_splash(0.15, 0.38, 617, 245.0))
	_reg_sfx("splash_3", func(): return AudioSynth.gen_water_splash(0.17, 0.40, 631, 260.0))
	_reg_sfx("steam_s", func(): return AudioSynth.gen_steam_hiss(0.24, 0.28, 701))
	_reg_sfx("steam_m", func(): return AudioSynth.gen_steam_hiss(0.44, 0.34, 809))
	_reg_sfx("steam_l", func(): return AudioSynth.gen_steam_hiss(0.68, 0.40, 919))
	_reg_sfx("forge", func(): return AudioSynth.gen_hurt_thud(0.18, 0.42, 811))
	_reg_sfx("forge_1", func(): return AudioSynth.gen_hurt_thud(0.19, 0.42, 823))
	_reg_sfx("forge_2", func(): return AudioSynth.gen_hurt_thud(0.17, 0.42, 829))
	_reg_sfx("prism", func(): return AudioSynth.gen_arcane_cast(0.18, 0.32, 839))
	_reg_sfx("elec_arc_0", func(): return AudioSynth.gen_steam_hiss(0.22, 0.34, 853))
	_reg_sfx("elec_arc_1", func(): return AudioSynth.gen_steam_hiss(0.24, 0.34, 859))
	_reg_sfx("elec_arc_2", func(): return AudioSynth.gen_steam_hiss(0.20, 0.34, 863))
	_reg_sfx("fanfare", func(): return AudioSynth.gen_warm_resonance(0.44, [146.83, 220.0], 0.36, 1.9))
	_reg_sfx("domino", func(): return AudioSynth.gen_stone_roll(0.15, 0.38, 521))
	_reg_sfx("domino_1", func(): return AudioSynth.gen_stone_roll(0.16, 0.38, 541))
	_reg_sfx("domino_2", func(): return AudioSynth.gen_stone_roll(0.14, 0.38, 557))

	# 2) Combat, Set-Piece Destruction & Material Foley
	_reg_sfx("focus_in", Callable(AudioSynth, "gen_focus_in"))
	_reg_sfx("focus_out", Callable(AudioSynth, "gen_focus_out"))
	_reg_sfx("parry_0", func(): return AudioSynth.gen_parry(1151))
	_reg_sfx("parry_1", func(): return AudioSynth.gen_parry(1163))
	_reg_sfx("parry_2", func(): return AudioSynth.gen_parry(1171))
	_reg_sfx("kick_0", func(): return AudioSynth.gen_kick(1181))
	_reg_sfx("kick_1", func(): return AudioSynth.gen_kick(1193))
	_reg_sfx("kick_2", func(): return AudioSynth.gen_kick(1201))
	_reg_sfx("shield_block", Callable(AudioSynth, "gen_shield_block"))
	_reg_sfx("shield_block_1", Callable(AudioSynth, "gen_shield_block"))
	_reg_sfx("dash", Callable(AudioSynth, "gen_dash"))
	_reg_sfx("crossbow_lock", Callable(AudioSynth, "gen_crossbow_lock"))
	_reg_sfx("crossbow_shot", Callable(AudioSynth, "gen_crossbow_shot"))
	_reg_sfx("coin_clink", Callable(AudioSynth, "gen_coin_clink"))
	_reg_sfx("wood_crack", Callable(AudioSynth, "gen_wood_crack"))
	_reg_sfx("wood_crack_1", Callable(AudioSynth, "gen_wood_crack"))
	_reg_sfx("wood_collapse", Callable(AudioSynth, "gen_wood_collapse"))
	_reg_sfx("rope_snap", Callable(AudioSynth, "gen_rope_snap"))
	_reg_sfx("chandelier_crash", Callable(AudioSynth, "gen_chandelier_crash"))
	_reg_sfx("pillar_crumble", Callable(AudioSynth, "gen_pillar_crumble"))
	_reg_sfx("pillar_crumble_1", Callable(AudioSynth, "gen_pillar_crumble"))
	_reg_sfx("alert_huh", Callable(AudioSynth, "gen_alert_huh"))
	_reg_sfx("alert_spotted", Callable(AudioSynth, "gen_alert_spotted"))
	_reg_sfx("hitstop_thump", Callable(AudioSynth, "gen_hitstop_thump"))
	_reg_sfx("cask_shatter_0", Callable(AudioSynth, "gen_flask_shatter"))
	_reg_sfx("cask_shatter_1", Callable(AudioSynth, "gen_flask_shatter"))
	_reg_sfx("brute_horn", func(): return AudioSynth.gen_hurt_thud(0.28, 0.44, 1307))

	# 3) Spell Identity & Milestones
	_reg_sfx("stasis_lock", Callable(AudioSynth, "gen_stasis_lock"))
	_reg_sfx("stasis_tick", Callable(AudioSynth, "gen_stasis_tick"))
	_reg_sfx("stasis_release", Callable(AudioSynth, "gen_stasis_release"))
	_reg_sfx("acid_sizzle", Callable(AudioSynth, "gen_acid_sizzle"))
	_reg_sfx("gas_vent", Callable(AudioSynth, "gen_gas_vent"))
	_reg_sfx("gas_implode", Callable(AudioSynth, "gen_gas_implode"))
	_reg_sfx("smoke_poof", Callable(AudioSynth, "gen_smoke_poof"))
	_reg_sfx("magnet_pulse", Callable(AudioSynth, "gen_magnet_pulse"))
	_reg_sfx("void_snuff", Callable(AudioSynth, "gen_void_snuff"))
	_reg_sfx("flask_shatter", Callable(AudioSynth, "gen_flask_shatter"))
	_reg_sfx("combo_chime", func(): return AudioSynth.gen_warm_resonance(0.26, [146.83, 220.0], 0.34, 2.2))
	_reg_sfx("challenge_complete", Callable(AudioSynth, "gen_challenge_complete"))
	_reg_sfx("overseer_slain", Callable(AudioSynth, "gen_overseer_slain"))

	# 4) UI, Low-HP Heartbeat & Damped Viewport-Culled Foundry Machinery
	_reg_sfx("heartbeat", Callable(AudioSynth, "gen_heartbeat"))
	_reg_sfx("ui_click", Callable(AudioSynth, "gen_ui_click"))
	_reg_sfx("ui_arm", Callable(AudioSynth, "gen_ui_arm"))
	_reg_sfx("ui_error", Callable(AudioSynth, "gen_ui_error"))
	_reg_sfx("iron_land", func(): return AudioSynth.gen_iron_land(1327))
	_reg_sfx("iron_land_1", func(): return AudioSynth.gen_iron_land(1339))
	_reg_sfx("iron_land_2", func(): return AudioSynth.gen_iron_land(1349))
	_reg_sfx("winch_clack", func(): return AudioSynth.gen_winch_clack(1361))
	_reg_sfx("machinery_latch_0", func(): return AudioSynth.gen_wood_step(0.12, 0.26, 1367))
	_reg_sfx("machinery_latch_1", func(): return AudioSynth.gen_wood_step(0.12, 0.26, 1373))
	_reg_sfx("machinery_latch_2", func(): return AudioSynth.gen_wood_step(0.12, 0.26, 1381))
	_reg_sfx("piston_thud_0", func(): return AudioSynth.gen_hurt_thud(0.18, 0.34, 1399))
	_reg_sfx("piston_thud_1", func(): return AudioSynth.gen_hurt_thud(0.18, 0.34, 1409))
	_reg_sfx("vent_flare_0", func(): return AudioSynth.gen_flame_whoosh(0.22, 0.30, 1423))
	_reg_sfx("vent_flare_1", func(): return AudioSynth.gen_flame_whoosh(0.22, 0.30, 1429))
	_reg_sfx("coil_spark_0", func(): return AudioSynth.gen_steam_hiss(0.12, 0.26, 1433))
	_reg_sfx("coil_spark_1", func(): return AudioSynth.gen_steam_hiss(0.12, 0.26, 1439))
	_reg_sfx("gate_slide", func(): return AudioSynth.gen_stone_roll(0.24, 0.32, 1447))
	_reg_sfx("amb_detail_creak_0", func(): return AudioSynth.gen_wood_step(0.22, 0.22, 1451))
	_reg_sfx("amb_detail_creak_1", func(): return AudioSynth.gen_wood_step(0.22, 0.22, 1453))
	_reg_sfx("amb_detail_coal", func(): return AudioSynth.gen_stone_step(0.18, 0.20, 1459))

	# 5) Hero Apex Tech Cues
	_reg_sfx("brass_clutch", Callable(AudioSynth, "gen_brass_clutch"))
	_reg_sfx("tunnel_breach", Callable(AudioSynth, "gen_tunnel_breach"))
	_reg_sfx("eclipse_chain", Callable(AudioSynth, "gen_eclipse_chain"))
	_reg_sfx("eclipse_veil", Callable(AudioSynth, "gen_eclipse_veil"))
	_reg_sfx("sky_catalysis", Callable(AudioSynth, "gen_sky_catalysis"))
	_reg_sfx("chronos_paradox", Callable(AudioSynth, "gen_chronos_paradox"))

func _setup_audio_buses() -> void:
	var master_idx: int = AudioServer.get_bus_index("Master")
	if master_idx >= 0 and _find_bus_effect(master_idx, "AudioEffectLimiter") == null:
		var lim := AudioEffectLimiter.new()
		lim.ceiling_db = -2.0
		lim.threshold_db = -6.0
		lim.soft_clip_db = 2.0
		lim.soft_clip_ratio = 10.0
		AudioServer.add_bus_effect(master_idx, lim)

	var sfx_idx: int = AudioServer.get_bus_index("SFX")
	if sfx_idx < 0:
		AudioServer.add_bus()
		sfx_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(sfx_idx, "SFX")
		AudioServer.set_bus_send(sfx_idx, "Master")
	AudioServer.set_bus_volume_db(sfx_idx, sfx_volume_db + SFX_BUS_TRIM_DB)

	# Surgical 6-Band De-Pot / Anti-Fatigue EQ on SFX bus (carves 320 Hz boxiness, 1 kHz clang & 3.2 kHz harshness)
	var eq_sfx := _find_bus_effect(sfx_idx, "AudioEffectEQ6") as AudioEffectEQ
	if eq_sfx == null:
		eq_sfx = AudioEffectEQ6.new()
		if eq_sfx.get_band_count() >= 5:
			eq_sfx.set_band_gain_db(1, -2.2) # 100 Hz low-mud control
			eq_sfx.set_band_gain_db(2, -3.5) # 320 Hz hollow-pot / boxy zone
			eq_sfx.set_band_gain_db(3, -3.0) # 1000 Hz tinny midrange buildup
			eq_sfx.set_band_gain_db(4, -2.2) # 3200 Hz ear-fatigue zone
		AudioServer.add_bus_effect(sfx_idx, eq_sfx)
	_sfx_eq = eq_sfx

	var lp_sfx := _find_bus_effect(sfx_idx, "AudioEffectLowPassFilter") as AudioEffectLowPassFilter
	if lp_sfx == null:
		lp_sfx = AudioEffectLowPassFilter.new()
		lp_sfx.cutoff_hz = 5350.0
		lp_sfx.resonance = 0.38
		AudioServer.add_bus_effect(sfx_idx, lp_sfx)
	else:
		lp_sfx.cutoff_hz = 5350.0
		lp_sfx.resonance = 0.38
	_sfx_lp = lp_sfx

	# Tight, dry, heavily damped stone-room early reflection (eliminates metallic reverb wash!)
	var rev_sfx := _find_bus_effect(sfx_idx, "AudioEffectReverb") as AudioEffectReverb
	if rev_sfx == null:
		rev_sfx = AudioEffectReverb.new()
		AudioServer.add_bus_effect(sfx_idx, rev_sfx)
	rev_sfx.room_size = 0.24
	rev_sfx.damping = 0.86
	rev_sfx.spread = 0.58
	rev_sfx.hipass = 0.42
	rev_sfx.dry = 1.0
	rev_sfx.wet = 0.065
	_sfx_reverb = rev_sfx

	var mus_idx: int = AudioServer.get_bus_index("Music")
	if mus_idx < 0:
		AudioServer.add_bus()
		mus_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(mus_idx, "Music")
		AudioServer.set_bus_send(mus_idx, "Master")
	AudioServer.set_bus_volume_db(mus_idx, MUSIC_BUS_TRIM_DB)
	var lp_mus := _find_bus_effect(mus_idx, "AudioEffectLowPassFilter") as AudioEffectLowPassFilter
	if lp_mus == null:
		lp_mus = AudioEffectLowPassFilter.new()
		lp_mus.cutoff_hz = 2400.0
		lp_mus.resonance = 0.42
		AudioServer.add_bus_effect(mus_idx, lp_mus)
	_music_lp = lp_mus

	var voice_idx: int = AudioServer.get_bus_index("Voice")
	if voice_idx < 0:
		AudioServer.add_bus()
		voice_idx = AudioServer.bus_count - 1
		AudioServer.set_bus_name(voice_idx, "Voice")
		AudioServer.set_bus_send(voice_idx, "Master")
	if _find_bus_effect(voice_idx, "AudioEffectLowPassFilter") == null:
		var lp_v := AudioEffectLowPassFilter.new()
		lp_v.cutoff_hz = 5600.0
		lp_v.resonance = 0.45
		AudioServer.add_bus_effect(voice_idx, lp_v)

func _find_bus_effect(bus_idx: int, effect_cls: String) -> AudioEffect:
	var cnt: int = AudioServer.get_bus_effect_count(bus_idx)
	for i in range(cnt):
		var eff: AudioEffect = AudioServer.get_bus_effect(bus_idx, i)
		if eff != null and eff.get_class() == effect_cls:
			return eff
	return null

func update_listener_context(listener_wpos: Vector2, waterfall_dist_px: float = 99999.0, in_combat: bool = false) -> void:
	_listener_wpos = listener_wpos
	_has_listener_wpos = true
	_waterfall_dist_px = waterfall_dist_px
	if in_combat:
		_combat_duck_timer = maxf(_combat_duck_timer, 1.8)

func notify_combat_pulse() -> void:
	_combat_duck_timer = maxf(_combat_duck_timer, 2.2)

func get_listener_distance(world_pos: Vector2) -> float:
	if _has_listener_wpos:
		return _listener_wpos.distance_to(world_pos)
	var vp := get_viewport()
	if vp != null:
		var cam2d := vp.get_camera_2d()
		if cam2d != null:
			return cam2d.get_screen_center_position().distance_to(world_pos)
	return 0.0

func _process(delta: float) -> void:
	if _combat_duck_timer > 0.0:
		_combat_duck_timer = maxf(0.0, _combat_duck_timer - delta)
	var tgt_duck: float = -4.5 if _combat_duck_timer > 0.0 else 0.0
	if absf(_amb_duck_db - tgt_duck) > 0.02:
		_amb_duck_db = lerpf(_amb_duck_db, tgt_duck, minf(1.0, delta * 3.5))
		if _music_player != null:
			_music_player.volume_db = music_volume_db + _amb_duck_db
		if _biome_layer_player != null:
			_biome_layer_player.volume_db = (music_volume_db - 2.0) + _amb_duck_db

	# Proximity Spatial Waterfall Layer (audible solely within 480px / ~10 tiles of Foundry Waterfall!)
	if _waterfall_player != null and _waterfall_player.stream != null:
		if not music_enabled or not enabled or _waterfall_dist_px >= WATERFALL_AUDIBLE_RADIUS_PX:
			if waterfall_audible_active or _waterfall_player.playing:
				_waterfall_player.volume_db = lerpf(_waterfall_player.volume_db, -56.0, minf(1.0, delta * 4.0))
				if _waterfall_player.volume_db <= -52.0:
					if _waterfall_player.playing:
						_waterfall_player.stop()
					waterfall_audible_active = false
		else:
			var prox: float = clampf(1.0 - (_waterfall_dist_px / WATERFALL_AUDIBLE_RADIUS_PX), 0.0, 1.0)
			var wf_tgt: float = lerpf(-38.0, music_volume_db - 1.5, sqrt(prox)) + _amb_duck_db * 0.6
			if not waterfall_audible_active:
				_waterfall_player.volume_db = -42.0
				waterfall_audible_active = true
			if is_inside_tree() and not _waterfall_player.playing:
				_waterfall_player.play()
			_waterfall_player.volume_db = lerpf(_waterfall_player.volume_db, wf_tgt, minf(1.0, delta * 4.5))

	# Sparse aperiodic out-of-combat room detail (every 16-28s, NEVER on a repeating loop, silent in combat!)
	if enabled and music_enabled and _combat_duck_timer <= 0.0 and _has_listener_wpos:
		_detail_timer -= delta
		if _detail_timer <= 0.0:
			_detail_timer = randf_range(16.0, 28.0)
			var d_keys: Array[String] = ["amb_detail_creak_0", "amb_detail_creak_1", "amb_detail_coal"]
			var dk: String = d_keys[randi() % d_keys.size()]
			if _streams.has(dk):
				var ang: float = randf() * TAU
				var off_pos: Vector2 = _listener_wpos + Vector2(cos(ang), sin(ang)) * randf_range(140.0, 320.0)
				_play_spatial_direct(dk, off_pos, -25.5, randf_range(0.88, 1.08), false)

func set_focus_blend(blend: float) -> void:
	_focus_blend = clampf(blend, 0.0, 1.0)
	if _sfx_lp != null:
		_sfx_lp.cutoff_hz = lerpf(5350.0, 1180.0, _focus_blend)
	if _sfx_reverb != null:
		_sfx_reverb.wet = lerpf(0.065, 0.25, _focus_blend)
	if _music_lp != null:
		_music_lp.cutoff_hz = lerpf(2400.0, 920.0, _focus_blend)

func _biome_amb_path(group_key: int) -> String:
	match group_key:
		1: return "res://audio/ambience/amb_abbey_hearth.wav"
		3: return "res://audio/ambience/amb_cistern_water.wav"
		4: return "res://audio/ambience/amb_catacomb_air.wav"
		_: return "res://audio/ambience/amb_foundry_hearth.wav"

func set_biome_chapter(chapter: int) -> void:
	var ch_id: int = clampi(chapter, 1, 6)
	var group_key: int = 1 if ch_id <= 2 else (3 if ch_id == 3 else (4 if ch_id == 4 else 5))
	if _active_biome_chap == group_key and _biome_layer_player != null and _biome_layer_player.stream != null:
		if music_enabled and not _biome_layer_player.playing:
			_biome_layer_player.play()
		return
	_active_biome_chap = group_key
	var wav: AudioStreamWAV = _biome_bed_cache.get(group_key, null)
	if wav == null:
		wav = _load_foley_wav(_biome_amb_path(group_key), func(): return AudioSynth.gen_biome_layer(ch_id), true)
		_biome_bed_cache[group_key] = wav
	if _biome_layer_player != null:
		_biome_layer_player.stream = wav
		var target_db: float = (music_volume_db - 2.0) + _amb_duck_db
		if music_enabled:
			_biome_layer_player.volume_db = -36.0
			_biome_layer_player.play()
			if is_inside_tree():
				var tw := create_tween()
				tw.tween_property(_biome_layer_player, "volume_db", target_db, 0.75)
			else:
				_biome_layer_player.volume_db = target_db
		else:
			_biome_layer_player.volume_db = target_db

func get_biome_layer_stream(chapter: int) -> AudioStreamWAV:
	set_biome_chapter(chapter)
	return _biome_layer_player.stream as AudioStreamWAV if _biome_layer_player != null else null

func set_enabled(val: bool) -> void:
	enabled = val
	if not enabled:
		for p in _players:
			if p != null and p.playing:
				p.stop()
		for p2 in _players_2d:
			if p2 != null and p2.playing:
				p2.stop()
		if _waterfall_player != null and _waterfall_player.playing:
			_waterfall_player.stop()
		waterfall_audible_active = false

func toggle_music() -> bool:
	music_enabled = not music_enabled
	if _music_player != null:
		if music_enabled:
			if not _music_player.playing:
				_music_player.play()
		else:
			_music_player.stop()
	if _biome_layer_player != null:
		if music_enabled and _biome_layer_player.stream != null:
			if not _biome_layer_player.playing:
				_biome_layer_player.play()
		else:
			_biome_layer_player.stop()
	if not music_enabled and _waterfall_player != null:
		if _waterfall_player.playing:
			_waterfall_player.stop()
		waterfall_audible_active = false
	return music_enabled

func set_sfx_volume_db(db: float) -> void:
	sfx_volume_db = clampf(db, -30.0, 6.0)
	var sfx_bi: int = AudioServer.get_bus_index("SFX")
	if sfx_bi >= 0:
		AudioServer.set_bus_volume_db(sfx_bi, sfx_volume_db + SFX_BUS_TRIM_DB)

func set_music_volume_db(db: float) -> void:
	music_volume_db = clampf(db, -36.0, 0.0)
	_amb_duck_db = 0.0
	_combat_duck_timer = 0.0
	var mus_bi: int = AudioServer.get_bus_index("Music")
	if mus_bi >= 0:
		AudioServer.set_bus_volume_db(mus_bi, MUSIC_BUS_TRIM_DB)
	if _music_player != null:
		_music_player.volume_db = music_volume_db
	if _biome_layer_player != null:
		_biome_layer_player.volume_db = music_volume_db - 2.0

func get_output_devices() -> PackedStringArray:
	return AudioServer.get_output_device_list()

func get_output_device() -> String:
	return AudioServer.output_device

func set_output_device(dev_name: String) -> void:
	if dev_name.is_empty():
		return
	var devs: PackedStringArray = AudioServer.get_output_device_list()
	if devs.has(dev_name):
		AudioServer.output_device = dev_name

func play_test_tone() -> bool:
	return play("forge", -4.5, 1.0, true)

func has_stream(sfx_name: String) -> bool:
	match sfx_name:
		"splash": return _streams.has("splash_0")
		"steam": return _streams.has("steam_s")
		"parry": return _streams.has("parry_0")
		"kick": return _streams.has("kick_0")
		"step_wood": return _streams.has("step_wood_0")
		"step_ice": return _streams.has("step_ice_0")
		"step_metal": return _streams.has("step_metal_0")
		"elec_arc": return _streams.has("elec_arc_0")
		"cask_shatter": return _streams.has("cask_shatter_0")
		"piston_thud": return _streams.has("piston_thud_0")
		"vent_flare": return _streams.has("vent_flare_0")
		"coil_spark": return _streams.has("coil_spark_0")
		"machinery_latch": return _streams.has("machinery_latch_0")
	return _streams.has(sfx_name)

func get_stream(sfx_name: String) -> AudioStreamWAV:
	return _streams.get(sfx_name, null)

func get_all_stream_keys() -> Array:
	return _streams.keys()

func get_music_stream() -> AudioStreamWAV:
	return _music_player.stream as AudioStreamWAV if _music_player != null else null

func get_cooldown_ms(sfx_name: String) -> int:
	return int(COOLDOWN_MS.get(sfx_name, 55))

func reset_culling_telemetry() -> void:
	machinery_culled_count = 0
	machinery_played_count = 0
	max_concurrent_machinery_observed = 0

func _exit_tree() -> void:
	if _music_player != null and is_instance_valid(_music_player):
		_music_player.stop()
		_music_player.stream = null
	if _biome_layer_player != null and is_instance_valid(_biome_layer_player):
		_biome_layer_player.stop()
		_biome_layer_player.stream = null
	if _waterfall_player != null and is_instance_valid(_waterfall_player):
		_waterfall_player.stop()
		_waterfall_player.stream = null
	_biome_bed_cache.clear()
	_streams.clear()

static func measure_stream_peak(wav: AudioStreamWAV) -> float:
	if wav == null or wav.data.size() < 2:
		return 0.0
	var peak: int = 0
	var d: PackedByteArray = wav.data
	var total: int = int(d.size() / 2)
	for i in range(total):
		var lo: int = d[i * 2]
		var hi: int = d[i * 2 + 1]
		var val: int = lo | (hi << 8)
		if val >= 32768:
			val -= 65536
		var av: int = absi(val)
		if av > peak:
			peak = av
	return float(peak) / 32767.0

func _pick_player() -> AudioStreamPlayer:
	for p in _players:
		if not p.playing:
			return p
	var p_reuse: AudioStreamPlayer = _players[_next_p]
	_next_p = (_next_p + 1) % _players.size()
	return p_reuse

func _pick_player_2d_index() -> int:
	for i in range(_players_2d.size()):
		if not _players_2d[i].playing:
			_p2d_is_machinery[i] = false
			return i
	var reuse_i: int = _next_p2d
	_next_p2d = (_next_p2d + 1) % _players_2d.size()
	return reuse_i

func _active_voice_count() -> int:
	var cnt: int = 0
	for p in _players:
		if p.playing:
			cnt += 1
	for i in range(_players_2d.size()):
		if _players_2d[i].playing:
			cnt += 1
		else:
			_p2d_is_machinery[i] = false
	return cnt

func active_machinery_voice_count() -> int:
	var cnt: int = 0
	for i in range(_players_2d.size()):
		if _players_2d[i].playing and _p2d_is_machinery[i]:
			cnt += 1
		elif not _players_2d[i].playing:
			_p2d_is_machinery[i] = false
	return cnt

func _should_throttle(logical_key: String, now_ms: int) -> bool:
	var cd: int = get_cooldown_ms(logical_key)
	var prev: int = int(_last_play_ms.get(logical_key, -99999))
	if now_ms - prev < cd:
		return true
	_last_play_ms[logical_key] = now_ms
	return false

func _pick_round_robin(group: String, options: Array[String]) -> String:
	if options.size() <= 1:
		return options[0] if not options.is_empty() else group
	var prev: int = int(_last_variant_idx.get(group, -1))
	var idx: int = randi() % options.size()
	if idx == prev:
		idx = (idx + 1) % options.size()
	_last_variant_idx[group] = idx
	return options[idx]

func _resolve_variant(sfx_name: String) -> Dictionary:
	var actual: String = sfx_name
	var p_lo: float = 0.94
	var p_hi: float = 1.06
	match sfx_name:
		"splash":
			actual = _pick_round_robin("splash", ["splash_0", "splash_1", "splash_2", "splash_3"])
			p_lo = 0.90
			p_hi = 1.10
		"step":
			actual = _pick_round_robin("step", ["step", "step_1", "step_2", "step_3", "step_4"])
			p_lo = 0.91
			p_hi = 1.09
		"step_wood":
			actual = _pick_round_robin("step_wood", ["step_wood_0", "step_wood_1", "step_wood_2", "step_wood_3"])
			p_lo = 0.92
			p_hi = 1.08
		"step_ice":
			actual = _pick_round_robin("step_ice", ["step_ice_0", "step_ice_1", "step_ice_2"])
			p_lo = 0.92
			p_hi = 1.08
		"step_metal":
			actual = _pick_round_robin("step_metal", ["step_metal_0", "step_metal_1", "step_metal_2", "step_metal_3"])
			p_lo = 0.93
			p_hi = 1.07
		"iron_land":
			actual = _pick_round_robin("iron_land", ["iron_land", "iron_land_1", "iron_land_2"])
			p_lo = 0.93
			p_hi = 1.06
		"slash":
			actual = _pick_round_robin("slash", ["slash", "slash_1", "slash_2", "slash_3"])
			p_lo = 0.91
			p_hi = 1.09
		"parry":
			actual = _pick_round_robin("parry", ["parry_0", "parry_1", "parry_2"])
			p_lo = 0.94
			p_hi = 1.06
		"kick":
			actual = _pick_round_robin("kick", ["kick_0", "kick_1", "kick_2"])
			p_lo = 0.93
			p_hi = 1.06
		"shield_block":
			actual = _pick_round_robin("shield_block", ["shield_block", "shield_block_1"])
			p_lo = 0.93
			p_hi = 1.06
		"forge":
			actual = _pick_round_robin("forge", ["forge", "forge_1", "forge_2"])
			p_lo = 0.92
			p_hi = 1.06
		"domino":
			actual = _pick_round_robin("domino", ["domino", "domino_1", "domino_2"])
			p_lo = 0.92
			p_hi = 1.07
		"boom":
			actual = _pick_round_robin("boom", ["boom", "boom_1", "boom_2"])
			p_lo = 0.90
			p_hi = 1.04
		"pillar_crumble":
			actual = _pick_round_robin("pillar_crumble", ["pillar_crumble", "pillar_crumble_1"])
			p_lo = 0.91
			p_hi = 1.04
		"wood_crack":
			actual = _pick_round_robin("wood_crack", ["wood_crack", "wood_crack_1"])
			p_lo = 0.92
			p_hi = 1.08
		"oil":
			actual = _pick_round_robin("oil", ["oil", "oil_1"])
			p_lo = 0.92
			p_hi = 1.08
		"cask_shatter":
			actual = _pick_round_robin("cask_shatter", ["cask_shatter_0", "cask_shatter_1"])
			p_lo = 0.93
			p_hi = 1.07
		"elec_arc":
			actual = _pick_round_robin("elec_arc", ["elec_arc_0", "elec_arc_1", "elec_arc_2"])
			p_lo = 0.92
			p_hi = 1.08
		"piston_thud":
			actual = _pick_round_robin("piston_thud", ["piston_thud_0", "piston_thud_1"])
			p_lo = 0.93
			p_hi = 1.05
		"vent_flare":
			actual = _pick_round_robin("vent_flare", ["vent_flare_0", "vent_flare_1"])
			p_lo = 0.92
			p_hi = 1.06
		"coil_spark":
			actual = _pick_round_robin("coil_spark", ["coil_spark_0", "coil_spark_1"])
			p_lo = 0.93
			p_hi = 1.08
		"machinery_latch":
			actual = _pick_round_robin("machinery_latch", ["machinery_latch_0", "machinery_latch_1", "machinery_latch_2"])
			p_lo = 0.94
			p_hi = 1.06
		"steam":
			actual = "steam_s"
			p_lo = 0.96
			p_hi = 1.06
		"combo_chime", "stasis_tick", "brass_clutch", "eclipse_chain":
			p_lo = 0.98
			p_hi = 1.02
		"gas_implode", "chandelier_crash", "tunnel_breach", "chronos_paradox":
			p_lo = 0.91
			p_hi = 1.03
	if not _streams.has(actual) and _streams.has(sfx_name):
		actual = sfx_name
	return {"key": actual, "lo": p_lo, "hi": p_hi}

func _compute_pitch(sfx_name: String, p_lo: float, p_hi: float, pitch_mult: float) -> float:
	var focus_scale: float = 1.0 if NON_FOCUS_PITCH_KEYS.has(sfx_name) else lerpf(1.0, 0.78, _focus_blend)
	return clampf(randf_range(p_lo, p_hi) * pitch_mult * focus_scale, 0.65, 1.32)

func _compute_duck_db(sfx_name: String, active: int) -> float:
	if PRIORITY_KEYS.has(sfx_name):
		return clampf(-0.55 * float(maxi(0, active - 1)), -2.5, 0.0)
	return clampf(-1.35 * float(maxi(0, active - 1)), -7.5, 0.0)

func play(sfx_name: String, vol_db: float = -6.5, pitch_mult: float = 1.0, force: bool = false) -> bool:
	if not enabled or _players.is_empty():
		return false
	var rv: Dictionary = _resolve_variant(sfx_name)
	var actual_name: String = str(rv["key"])
	if not _streams.has(actual_name):
		return false
	var now_ms: int = Time.get_ticks_msec()
	if force:
		_last_play_ms[sfx_name] = now_ms
	elif _should_throttle(sfx_name, now_ms):
		return false
	if COMBAT_PULSE_KEYS.has(sfx_name):
		notify_combat_pulse()
	var active: int = _active_voice_count()
	var duck_db: float = _compute_duck_db(sfx_name, active)
	var max_db: float = float(MAX_VOL_DB.get(sfx_name, -5.5))
	var bus_off: float = 0.0 if AudioServer.get_bus_index("SFX") >= 0 else sfx_volume_db
	var jitter_db: float = randf_range(-0.8, 0.6) if not sfx_name.begins_with("ui_") else 0.0
	var final_db: float = clampf(minf(vol_db + jitter_db, max_db) + duck_db + bus_off, -34.0, max_db)

	var p: AudioStreamPlayer = _pick_player()
	p.stream = _streams[actual_name]
	p.volume_db = final_db
	p.pitch_scale = _compute_pitch(sfx_name, float(rv["lo"]), float(rv["hi"]), pitch_mult)
	p.play()
	last_played_key = sfx_name
	return true

func _play_spatial_direct(actual_name: String, world_pos: Vector2, final_db: float, final_pitch: float, is_machinery: bool) -> bool:
	if _players_2d.is_empty() or not _streams.has(actual_name):
		return false
	var idx: int = _pick_player_2d_index()
	var p2: AudioStreamPlayer2D = _players_2d[idx]
	_p2d_is_machinery[idx] = is_machinery
	p2.global_position = world_pos
	p2.stream = _streams[actual_name]
	p2.volume_db = final_db
	p2.pitch_scale = final_pitch
	p2.play()
	if is_machinery:
		machinery_played_count += 1
		max_concurrent_machinery_observed = maxi(max_concurrent_machinery_observed, active_machinery_voice_count())
	return true

func play_at(sfx_name: String, world_pos: Vector2, vol_db: float = -6.5, pitch_mult: float = 1.0, force: bool = false) -> bool:
	if not enabled or _players_2d.is_empty():
		return false
	if _has_listener_wpos and not force and not PRIORITY_KEYS.has(sfx_name):
		if _listener_wpos.distance_to(world_pos) > WORLD_SFX_CULL_RADIUS_PX:
			return false
	var rv: Dictionary = _resolve_variant(sfx_name)
	var actual_name: String = str(rv["key"])
	if not _streams.has(actual_name):
		return false
	var now_ms: int = Time.get_ticks_msec()
	if force:
		_last_play_ms[sfx_name] = now_ms
	elif _should_throttle(sfx_name, now_ms):
		return false
	if COMBAT_PULSE_KEYS.has(sfx_name):
		notify_combat_pulse()
	var active: int = _active_voice_count()
	var duck_db: float = _compute_duck_db(sfx_name, active)
	var max_db: float = float(MAX_VOL_DB.get(sfx_name, -5.5))
	var bus_off: float = 0.0 if AudioServer.get_bus_index("SFX") >= 0 else sfx_volume_db
	var dist_trim: float = 0.0
	if _has_listener_wpos:
		var d_norm: float = clampf(_listener_wpos.distance_to(world_pos) / WORLD_SFX_CULL_RADIUS_PX, 0.0, 1.0)
		dist_trim = -8.0 * (d_norm * d_norm)
	var final_db: float = clampf(minf(vol_db + 4.5 + dist_trim, max_db) + duck_db + bus_off, -34.0, max_db)
	var final_pitch: float = _compute_pitch(sfx_name, float(rv["lo"]), float(rv["hi"]), pitch_mult)
	last_played_key = sfx_name
	return _play_spatial_direct(actual_name, world_pos, final_db, final_pitch, false)

func play_machinery_at(sfx_name: String, world_pos: Vector2, vol_db: float = -17.5, pitch_mult: float = 1.0, rider_boost: bool = false) -> bool:
	## Isometric Screen-Edge Spatial Culling ("Cone of Attention"):
	## - Hard voice-culls 100% of background machinery outside 500px (~10.4 tiles; 380px for dock latches)
	## - Enforces MAX_MACHINERY_VOICES (2) and steep quadratic distance rolloff on-screen
	if not enabled or _players_2d.is_empty():
		return false
	var is_latch: bool = (sfx_name == "machinery_latch" or sfx_name == "winch_clack")
	var max_r: float = LATCH_CULL_RADIUS_PX if (is_latch and not rider_boost) else MACHINERY_CULL_RADIUS_PX
	var dist: float = get_listener_distance(world_pos)
	if dist > max_r:
		machinery_culled_count += 1
		return false
	if not rider_boost and active_machinery_voice_count() >= MAX_MACHINERY_VOICES:
		machinery_culled_count += 1
		return false
	var rv: Dictionary = _resolve_variant(sfx_name)
	var actual_name: String = str(rv["key"])
	if not _streams.has(actual_name):
		return false
	var now_ms: int = Time.get_ticks_msec()
	if not rider_boost and _should_throttle(sfx_name, now_ms):
		return false
	if rider_boost:
		_last_play_ms[sfx_name] = now_ms
	var u: float = clampf(dist / maxf(1.0, max_r), 0.0, 1.0)
	var atten_db: float = -18.0 * (u * u)
	var boost_db: float = 5.5 if rider_boost else 0.0
	var max_db: float = float(MAX_VOL_DB.get(sfx_name, -11.5))
	var bus_off: float = 0.0 if AudioServer.get_bus_index("SFX") >= 0 else sfx_volume_db
	var final_db: float = clampf(minf(vol_db + 3.0 + boost_db + atten_db, max_db) + bus_off, -38.0, max_db)
	var final_pitch: float = _compute_pitch(sfx_name, float(rv["lo"]), float(rv["hi"]), pitch_mult)
	last_played_key = sfx_name
	return _play_spatial_direct(actual_name, world_pos, final_db, final_pitch, true)

func play_combo_chime(chain_count: int) -> bool:
	if chain_count < 2:
		return false
	var idx: int = clampi(chain_count - 2, 0, COMBO_PITCH_STEPS.size() - 1)
	return play("combo_chime", -7.5, COMBO_PITCH_STEPS[idx], false)

func _play_callout_layer(sfx_name: String, vol_db: float, pitch_val: float, spatial: bool, world_pos: Vector2, focus_exempt: bool = false) -> bool:
	var rv: Dictionary = _resolve_variant(sfx_name)
	var actual_name: String = str(rv["key"])
	if not _streams.has(actual_name):
		return false
	var active: int = _active_voice_count()
	var duck_db: float = _compute_duck_db(sfx_name, active)
	var max_db: float = float(MAX_VOL_DB.get(sfx_name, -5.5))
	var bus_off: float = 0.0 if AudioServer.get_bus_index("SFX") >= 0 else sfx_volume_db
	var focus_scale: float = 1.0 if (focus_exempt or NON_FOCUS_PITCH_KEYS.has(sfx_name)) else lerpf(1.0, 0.78, _focus_blend)
	var final_pitch: float = clampf(pitch_val * focus_scale, 0.65, 1.35)
	if spatial and world_pos != Vector2.ZERO and not _players_2d.is_empty():
		var f_db2: float = clampf(minf(vol_db + 4.5, max_db) + duck_db + bus_off, -34.0, max_db)
		return _play_spatial_direct(actual_name, world_pos, f_db2, final_pitch, false)
	if _players.is_empty():
		return false
	var p: AudioStreamPlayer = _pick_player()
	p.stream = _streams[actual_name]
	p.volume_db = clampf(minf(vol_db, max_db) + duck_db + bus_off, -34.0, max_db)
	p.pitch_scale = final_pitch
	p.play()
	return true

func play_combat_callout(kind: String, world_pos: Vector2 = Vector2.ZERO, chain_idx: int = 1) -> bool:
	if not enabled or (_players.is_empty() and _players_2d.is_empty()):
		return false
	var k: String = kind.strip_edges().to_upper()
	if not CALLOUT_COOLDOWN_MS.has(k):
		return false
	var now_ms: int = Time.get_ticks_msec()
	var cd_key: String = "callout_" + k
	var cd_ms: int = int(CALLOUT_COOLDOWN_MS[k])
	var prev_ms: int = int(_last_play_ms.get(cd_key, -99999))
	if now_ms - prev_ms < cd_ms:
		return false
	_last_play_ms[cd_key] = now_ms
	notify_combat_pulse()

	var played: bool = false
	match k:
		"PERFECT_PARRY":
			var p_idx: int = clampi(chain_idx - 1, 0, PARRY_CHAIN_PITCH_STEPS.size() - 1)
			var p_step: float = PARRY_CHAIN_PITCH_STEPS[p_idx]
			played = _play_callout_layer("parry", -5.5, p_step, true, world_pos, true) or played
			played = _play_callout_layer("combo_chime", -9.0, p_step, false, world_pos, true) or played
		"COUNTER":
			played = _play_callout_layer("hitstop_thump", -6.0, 1.08, true, world_pos, false) or played
			played = _play_callout_layer("crit", -7.5, 1.06, true, world_pos, true) or played
		"PUNISH":
			played = _play_callout_layer("hitstop_thump", -5.5, 0.88, true, world_pos, false) or played
			played = _play_callout_layer("forge", -7.0, 0.94, true, world_pos, true) or played
			played = _play_callout_layer("shield_block", -9.5, 1.05, true, world_pos, false) or played
		"VOLLEY_SPIKE":
			played = _play_callout_layer("domino", -6.0, 1.14, true, world_pos, true) or played
			played = _play_callout_layer("kick", -5.8, 1.08, true, world_pos, false) or played
		"MOMENTUM":
			played = _play_callout_layer("wind", -10.5, 1.14, true, world_pos, false) or played
			played = _play_callout_layer("dash", -11.5, 1.08, true, world_pos, false) or played
	return played

func play_steam(tile_count: int, world_pos: Vector2 = Vector2.ZERO) -> bool:
	if not enabled or tile_count <= 0 or _players.is_empty():
		return false
	if world_pos != Vector2.ZERO and _has_listener_wpos and _listener_wpos.distance_to(world_pos) > WORLD_SFX_CULL_RADIUS_PX:
		return false
	var now_ms: int = Time.get_ticks_msec()
	if _should_throttle("steam", now_ms):
		return false
	var key: String = "steam_s"
	var vol: float = -14.0
	var p_lo: float = 0.96
	var p_hi: float = 1.06
	if tile_count >= 5:
		key = "steam_l"
		vol = clampf(-10.0 + float(tile_count - 5) * 0.35, -10.0, -8.5)
		p_lo = 0.84
		p_hi = 0.94
	elif tile_count >= 2:
		key = "steam_m"
		vol = lerpf(-12.5, -10.5, float(tile_count - 2) / 2.0)
		p_lo = 0.90
		p_hi = 1.00
	if not _streams.has(key):
		return false
	var active: int = _active_voice_count()
	var duck_db: float = clampf(-1.35 * float(maxi(0, active - 1)), -6.0, 0.0)
	var bus_off: float = 0.0 if AudioServer.get_bus_index("SFX") >= 0 else sfx_volume_db
	var final_pitch: float = _compute_pitch("steam", p_lo, p_hi, 1.0)
	if world_pos != Vector2.ZERO and not _players_2d.is_empty():
		var f_db2: float = clampf(vol + 3.5 + duck_db + bus_off, -34.0, -8.5)
		return _play_spatial_direct(key, world_pos, f_db2, final_pitch, false)
	var p: AudioStreamPlayer = _pick_player()
	p.stream = _streams[key]
	p.volume_db = clampf(vol + duck_db + bus_off, -34.0, -8.5)
	p.pitch_scale = final_pitch
	p.play()
	return true
