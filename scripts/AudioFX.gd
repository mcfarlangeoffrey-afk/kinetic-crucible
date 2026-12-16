extends Node
class_name AudioFX

const AudioSynth = preload("res://scripts/AudioSynth.gd")

## AAA Spatial Procedural Audio, Cathedral Reverb & Bullet-Time DSP Engine for Kinetic Crucible (Godot 4.7)
## - Programmatic AudioServer Master Limiter + warm LowPass + Cathedral Reverb SFX bus
## - 12x pooled AudioStreamPlayer2D spatial stereo voices (play_at) + 10x non-spatial UI/Hero voices (play)
## - Live Crucible Focus (Shift 0.2x Bullet-Time) DSP: LP sweep 4600->1180 Hz, wet reverb boost, pitch slow
## - Lazy-cached seamless Biome Acoustic Layer crossfading + Low-HP Heartbeat pulse
## - Strict cooldown throttling & polyphony ducking so chaotic chains NEVER clip!

const COOLDOWN_MS := {
	"boom": 125,
	"fire": 95,
	"prism": 80,
	"domino": 65,
	"splash": 70,
	"steam": 145,
	"ice": 80,
	"oil": 85,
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
	"iron_land": 70,
	"winch_clack": 95,
	"brass_clutch": 80,
	"tunnel_breach": 130,
	"eclipse_chain": 60,
	"eclipse_veil": 150,
	"sky_catalysis": 90,
	"chronos_paradox": 160,
}

const MAX_VOL_DB := {
	"boom": -6.5,
	"fire": -6.5,
	"prism": -7.0,
	"crit": -6.0,
	"forge": -6.5,
	"fanfare": -6.5,
	"steam": -8.5,
	"hurt": -6.5,
	"parry": -5.0,
	"kick": -5.5,
	"chandelier_crash": -5.5,
	"pillar_crumble": -5.8,
	"gas_implode": -5.5,
	"stasis_release": -5.8,
	"challenge_complete": -5.5,
	"overseer_slain": -5.5,
	"ui_click": -5.5,
	"ui_arm": -5.0,
	"ui_error": -5.5,
	"iron_land": -6.0,
	"winch_clack": -7.5,
	"heartbeat": -12.5,
	"brass_clutch": -5.5,
	"tunnel_breach": -5.0,
	"eclipse_chain": -6.0,
	"eclipse_veil": -5.5,
	"sky_catalysis": -5.5,
	"chronos_paradox": -5.0,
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

# D-minor pentatonic pitch ratios for escalating Combo Chain harmonic chimes (capped <= 1.28!)
const COMBO_PITCH_STEPS: Array[float] = [1.0, 1.059, 1.122, 1.189, 1.260]
# Escalating musical pitch steps for Perfect Parry chains (1.08 -> 1.18 -> 1.28 -> 1.38)
const PARRY_CHAIN_PITCH_STEPS: Array[float] = [1.08, 1.18, 1.28, 1.38]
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
var _music_player: AudioStreamPlayer = null
var _biome_layer_player: AudioStreamPlayer = null
var _biome_bed_cache: Dictionary = {}
var _active_biome_chap: int = -1
var _streams: Dictionary = {}
var _next_p: int = 0
var _next_p2d: int = 0
var _last_play_ms: Dictionary = {}

# Live Crucible Focus DSP bus effect handles
var _sfx_lp: AudioEffectLowPassFilter = null
var _sfx_reverb: AudioEffectReverb = null
var _music_lp: AudioEffectLowPassFilter = null
var _focus_blend: float = 0.0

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

	_music_player = AudioStreamPlayer.new()
	_music_player.bus = music_bus
	_music_player.volume_db = music_volume_db
	add_child(_music_player)
	var bgm: AudioStreamWAV = AudioSynth.gen_dark_dungeon_ambience()
	bgm.loop_mode = AudioStreamWAV.LOOP_FORWARD
	bgm.loop_begin = 0
	bgm.loop_end = int(bgm.data.size() / 2)
	_music_player.stream = bgm
	if music_enabled:
		_music_player.play()

	_biome_layer_player = AudioStreamPlayer.new()
	_biome_layer_player.bus = music_bus
	_biome_layer_player.volume_db = music_volume_db - 2.0
	add_child(_biome_layer_player)

	_build_streams()

func _build_streams() -> void:
	# 1) Foundational & Round-Robin Surface Footsteps / Slashes
	_streams["step"] = AudioSynth.gen_stone_step(0.058, 0.26, 101)
	_streams["step_1"] = AudioSynth.gen_stone_step(0.062, 0.25, 107)
	_streams["step_2"] = AudioSynth.gen_stone_step(0.055, 0.27, 113)
	_streams["step_wood_0"] = AudioSynth.gen_wood_step(0.078, 0.28, 149)
	_streams["step_wood_1"] = AudioSynth.gen_wood_step(0.072, 0.27, 157)
	_streams["step_ice_0"] = AudioSynth.gen_ice_step(0.075, 0.26, 163)
	_streams["step_ice_1"] = AudioSynth.gen_ice_step(0.070, 0.25, 173)
	_streams["roll"] = AudioSynth.gen_stone_roll(0.125, 0.36, 131)
	_streams["slash"] = AudioSynth.gen_blade_whoosh(0.115, 0.36, 202)
	_streams["slash_1"] = AudioSynth.gen_blade_whoosh(0.120, 0.35, 211)
	_streams["slash_2"] = AudioSynth.gen_blade_whoosh(0.110, 0.37, 223)
	_streams["hurt"] = AudioSynth.gen_hurt_thud(0.135, 0.38, 277)
	_streams["crit"] = AudioSynth.gen_warm_resonance(0.26, [293.66, 440.0, 587.33], 0.40, 2.2)
	_streams["cast"] = AudioSynth.gen_arcane_cast(0.16, 0.34, 241)
	_streams["boom"] = AudioSynth.gen_warm_explosion(0.42, 0.46)
	_streams["fire"] = AudioSynth.gen_flame_whoosh(0.24, 0.38, 317)
	_streams["ice"] = AudioSynth.gen_frost_chime(0.19, 0.32, 353)
	_streams["oil"] = AudioSynth.gen_oil_slosh(0.19, 0.38, 389)
	_streams["wind"] = AudioSynth.gen_wind_gust(0.24, 0.36, 419)
	_streams["splash_0"] = AudioSynth.gen_water_splash(0.16, 0.40, 401, 275.0)
	_streams["splash_1"] = AudioSynth.gen_water_splash(0.19, 0.42, 509, 315.0)
	_streams["splash_2"] = AudioSynth.gen_water_splash(0.15, 0.38, 617, 245.0)
	_streams["steam_s"] = AudioSynth.gen_steam_hiss(0.24, 0.28, 701)
	_streams["steam_m"] = AudioSynth.gen_steam_hiss(0.44, 0.34, 809)
	_streams["steam_l"] = AudioSynth.gen_steam_hiss(0.68, 0.40, 919)
	_streams["forge"] = AudioSynth.gen_warm_resonance(0.34, [220.0, 329.63, 440.0, 659.25], 0.38, 2.0)
	_streams["prism"] = AudioSynth.gen_warm_resonance(0.22, [329.63, 493.88, 659.25], 0.32, 2.4)
	_streams["fanfare"] = AudioSynth.gen_warm_resonance(0.44, [293.66, 349.23, 440.0, 587.33], 0.38, 1.7)
	_streams["domino"] = AudioSynth.gen_domino_clack(0.145, 0.34, 521)

	# 2) Wave 1-2: Focus DSP Stings, Signature Combat & Set-Piece Foley
	_streams["focus_in"] = AudioSynth.gen_focus_in()
	_streams["focus_out"] = AudioSynth.gen_focus_out()
	_streams["parry_0"] = AudioSynth.gen_parry(1151)
	_streams["parry_1"] = AudioSynth.gen_parry(1163)
	_streams["kick_0"] = AudioSynth.gen_kick(1181)
	_streams["kick_1"] = AudioSynth.gen_kick(1193)
	_streams["shield_block"] = AudioSynth.gen_shield_block()
	_streams["dash"] = AudioSynth.gen_dash()
	_streams["crossbow_lock"] = AudioSynth.gen_crossbow_lock()
	_streams["crossbow_shot"] = AudioSynth.gen_crossbow_shot()
	_streams["coin_clink"] = AudioSynth.gen_coin_clink()
	_streams["wood_crack"] = AudioSynth.gen_wood_crack()
	_streams["wood_collapse"] = AudioSynth.gen_wood_collapse()
	_streams["rope_snap"] = AudioSynth.gen_rope_snap()
	_streams["chandelier_crash"] = AudioSynth.gen_chandelier_crash()
	_streams["pillar_crumble"] = AudioSynth.gen_pillar_crumble()
	_streams["alert_huh"] = AudioSynth.gen_alert_huh()
	_streams["alert_spotted"] = AudioSynth.gen_alert_spotted()
	_streams["hitstop_thump"] = AudioSynth.gen_hitstop_thump()

	# 3) Wave 3: 13-Verb Spell Identity & Combo/Victory Celebrations
	_streams["stasis_lock"] = AudioSynth.gen_stasis_lock()
	_streams["stasis_tick"] = AudioSynth.gen_stasis_tick()
	_streams["stasis_release"] = AudioSynth.gen_stasis_release()
	_streams["acid_sizzle"] = AudioSynth.gen_acid_sizzle()
	_streams["gas_vent"] = AudioSynth.gen_gas_vent()
	_streams["gas_implode"] = AudioSynth.gen_gas_implode()
	_streams["smoke_poof"] = AudioSynth.gen_smoke_poof()
	_streams["magnet_pulse"] = AudioSynth.gen_magnet_pulse()
	_streams["void_snuff"] = AudioSynth.gen_void_snuff()
	_streams["flask_shatter"] = AudioSynth.gen_flask_shatter()
	_streams["combo_chime"] = AudioSynth.gen_warm_resonance(0.28, [293.66, 440.0, 587.33], 0.36, 2.0)
	_streams["challenge_complete"] = AudioSynth.gen_challenge_complete()
	_streams["overseer_slain"] = AudioSynth.gen_overseer_slain()

	# 4) Wave 4: Low-HP Heartbeat, Forged-Metal UI Foley & Foundry Moving-Platform Cues
	_streams["heartbeat"] = AudioSynth.gen_heartbeat()
	_streams["ui_click"] = AudioSynth.gen_ui_click()
	_streams["ui_arm"] = AudioSynth.gen_ui_arm()
	_streams["ui_error"] = AudioSynth.gen_ui_error()
	_streams["iron_land"] = AudioSynth.gen_iron_land(1327)
	_streams["winch_clack"] = AudioSynth.gen_winch_clack(1361)

	# 5) Wave 5: Bespoke Hero Apex Tech Cues (Torvald, Nyx, Vesper, Seraphina)
	_streams["brass_clutch"] = AudioSynth.gen_brass_clutch()
	_streams["tunnel_breach"] = AudioSynth.gen_tunnel_breach()
	_streams["eclipse_chain"] = AudioSynth.gen_eclipse_chain()
	_streams["eclipse_veil"] = AudioSynth.gen_eclipse_veil()
	_streams["sky_catalysis"] = AudioSynth.gen_sky_catalysis()
	_streams["chronos_paradox"] = AudioSynth.gen_chronos_paradox()

func _setup_audio_buses() -> void:
	# Clean Master limiter + warm LowPass + subtle Cathedral Reverb on SFX bus (idempotent across tests!)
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
	var lp_sfx := _find_bus_effect(sfx_idx, "AudioEffectLowPassFilter") as AudioEffectLowPassFilter
	if lp_sfx == null:
		lp_sfx = AudioEffectLowPassFilter.new()
		lp_sfx.cutoff_hz = 4600.0
		lp_sfx.resonance = 0.5
		AudioServer.add_bus_effect(sfx_idx, lp_sfx)
	_sfx_lp = lp_sfx

	var rev_sfx := _find_bus_effect(sfx_idx, "AudioEffectReverb") as AudioEffectReverb
	if rev_sfx == null:
		rev_sfx = AudioEffectReverb.new()
		rev_sfx.room_size = 0.44
		rev_sfx.damping = 0.68
		rev_sfx.spread = 0.72
		rev_sfx.hipass = 0.18
		rev_sfx.dry = 1.0
		rev_sfx.wet = 0.14
		AudioServer.add_bus_effect(sfx_idx, rev_sfx)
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
		lp_mus.resonance = 0.5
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
		lp_v.resonance = 0.5
		AudioServer.add_bus_effect(voice_idx, lp_v)

func _find_bus_effect(bus_idx: int, effect_cls: String) -> AudioEffect:
	var cnt: int = AudioServer.get_bus_effect_count(bus_idx)
	for i in range(cnt):
		var eff: AudioEffect = AudioServer.get_bus_effect(bus_idx, i)
		if eff != null and eff.get_class() == effect_cls:
			return eff
	return null

func set_focus_blend(blend: float) -> void:
	# Max Payne Crucible Focus DSP: silky underwater LP sweep + deeper cathedral reverb during 0.2x Bullet-Time!
	_focus_blend = clampf(blend, 0.0, 1.0)
	if _sfx_lp != null:
		_sfx_lp.cutoff_hz = lerpf(4600.0, 1180.0, _focus_blend)
	if _sfx_reverb != null:
		_sfx_reverb.wet = lerpf(0.14, 0.27, _focus_blend)
	if _music_lp != null:
		_music_lp.cutoff_hz = lerpf(2400.0, 920.0, _focus_blend)

func set_biome_chapter(chapter: int) -> void:
	# Lazily synthesize & smoothly crossfade chapter-specific acoustic bed beneath base cavern ambience!
	var ch_id: int = clampi(chapter, 1, 6)
	var group_key: int = 1 if ch_id <= 2 else (3 if ch_id == 3 else (4 if ch_id == 4 else 5))
	if _active_biome_chap == group_key and _biome_layer_player != null and _biome_layer_player.stream != null:
		if music_enabled and not _biome_layer_player.playing:
			_biome_layer_player.play()
		return
	_active_biome_chap = group_key
	var wav: AudioStreamWAV = _biome_bed_cache.get(group_key, null)
	if wav == null:
		wav = AudioSynth.gen_biome_layer(ch_id)
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.data.size() / 2)
		_biome_bed_cache[group_key] = wav
	if _biome_layer_player != null:
		_biome_layer_player.stream = wav
		var target_db: float = music_volume_db - 2.0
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
	return music_enabled

func set_sfx_volume_db(db: float) -> void:
	sfx_volume_db = clampf(db, -30.0, 6.0)
	var sfx_bi: int = AudioServer.get_bus_index("SFX")
	if sfx_bi >= 0:
		AudioServer.set_bus_volume_db(sfx_bi, sfx_volume_db + SFX_BUS_TRIM_DB)

func set_music_volume_db(db: float) -> void:
	music_volume_db = clampf(db, -36.0, 0.0)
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
	return play("forge", -4.0, 1.0, true)

func has_stream(sfx_name: String) -> bool:
	match sfx_name:
		"splash": return _streams.has("splash_0")
		"steam": return _streams.has("steam_s")
		"parry": return _streams.has("parry_0")
		"kick": return _streams.has("kick_0")
		"step_wood": return _streams.has("step_wood_0")
		"step_ice": return _streams.has("step_ice_0")
	return _streams.has(sfx_name)

func get_stream(sfx_name: String) -> AudioStreamWAV:
	return _streams.get(sfx_name, null)

func get_all_stream_keys() -> Array:
	return _streams.keys()

func get_music_stream() -> AudioStreamWAV:
	return _music_player.stream as AudioStreamWAV if _music_player != null else null

func get_cooldown_ms(sfx_name: String) -> int:
	return int(COOLDOWN_MS.get(sfx_name, 55))

func _exit_tree() -> void:
	if _music_player != null and is_instance_valid(_music_player):
		_music_player.stop()
		_music_player.stream = null
	if _biome_layer_player != null and is_instance_valid(_biome_layer_player):
		_biome_layer_player.stop()
		_biome_layer_player.stream = null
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

func _pick_player_2d() -> AudioStreamPlayer2D:
	for p2 in _players_2d:
		if not p2.playing:
			return p2
	var p_reuse: AudioStreamPlayer2D = _players_2d[_next_p2d]
	_next_p2d = (_next_p2d + 1) % _players_2d.size()
	return p_reuse

func _active_voice_count() -> int:
	var cnt: int = 0
	for p in _players:
		if p.playing:
			cnt += 1
	for p2 in _players_2d:
		if p2.playing:
			cnt += 1
	return cnt

func _should_throttle(logical_key: String, now_ms: int) -> bool:
	var cd: int = get_cooldown_ms(logical_key)
	var prev: int = int(_last_play_ms.get(logical_key, -99999))
	if now_ms - prev < cd:
		return true
	_last_play_ms[logical_key] = now_ms
	return false

func _resolve_variant(sfx_name: String) -> Dictionary:
	var actual: String = sfx_name
	var p_lo: float = 0.95
	var p_hi: float = 1.05
	match sfx_name:
		"splash":
			actual = "splash_%d" % (randi() % 3)
			p_lo = 0.88
			p_hi = 1.12
		"step":
			var sr: int = randi() % 3
			actual = "step" if sr == 0 else ("step_%d" % sr)
			p_lo = 0.90
			p_hi = 1.10
		"step_wood":
			actual = "step_wood_%d" % (randi() % 2)
			p_lo = 0.92
			p_hi = 1.08
		"step_ice":
			actual = "step_ice_%d" % (randi() % 2)
			p_lo = 0.92
			p_hi = 1.08
		"slash":
			var slr: int = randi() % 3
			actual = "slash" if slr == 0 else ("slash_%d" % slr)
			p_lo = 0.92
			p_hi = 1.08
		"parry":
			actual = "parry_%d" % (randi() % 2)
			p_lo = 0.95
			p_hi = 1.06
		"kick":
			actual = "kick_%d" % (randi() % 2)
			p_lo = 0.93
			p_hi = 1.05
		"steam":
			actual = "steam_s"
			p_lo = 0.98
			p_hi = 1.08
		"iron_land":
			p_lo = 0.94
			p_hi = 1.06
		"winch_clack":
			p_lo = 0.95
			p_hi = 1.05
		"domino", "combo_chime", "stasis_tick", "brass_clutch", "eclipse_chain":
			p_lo = 0.99
			p_hi = 1.01
		"boom", "gas_implode", "chandelier_crash", "pillar_crumble", "tunnel_breach", "chronos_paradox":
			p_lo = 0.90
			p_hi = 1.02
	return {"key": actual, "lo": p_lo, "hi": p_hi}

func _compute_pitch(sfx_name: String, p_lo: float, p_hi: float, pitch_mult: float) -> float:
	var focus_scale: float = 1.0 if NON_FOCUS_PITCH_KEYS.has(sfx_name) else lerpf(1.0, 0.78, _focus_blend)
	return clampf(randf_range(p_lo, p_hi) * pitch_mult * focus_scale, 0.65, 1.32)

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
	var active: int = _active_voice_count()
	var duck_db: float = clampf(-1.5 * float(maxi(0, active - 1)), -8.0, 0.0)
	var max_db: float = float(MAX_VOL_DB.get(sfx_name, -5.5))
	var bus_off: float = 0.0 if AudioServer.get_bus_index("SFX") >= 0 else sfx_volume_db
	var final_db: float = clampf(minf(vol_db, max_db) + duck_db + bus_off, -32.0, max_db)

	var p: AudioStreamPlayer = _pick_player()
	p.stream = _streams[actual_name]
	p.volume_db = final_db
	p.pitch_scale = _compute_pitch(sfx_name, float(rv["lo"]), float(rv["hi"]), pitch_mult)
	p.play()
	return true

func play_at(sfx_name: String, world_pos: Vector2, vol_db: float = -6.5, pitch_mult: float = 1.0, force: bool = false) -> bool:
	# Spatial 2D stereo playback (auto left/right panning + distance roll-off relative to Camera2D AudioListener2D!)
	if not enabled or _players_2d.is_empty():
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
	var active: int = _active_voice_count()
	var duck_db: float = clampf(-1.5 * float(maxi(0, active - 1)), -8.0, 0.0)
	var max_db: float = float(MAX_VOL_DB.get(sfx_name, -5.5))
	var bus_off: float = 0.0 if AudioServer.get_bus_index("SFX") >= 0 else sfx_volume_db
	# +4.5 dB center-pan compensation for Godot 4 AudioStreamPlayer2D stereo law (strictly capped by MAX_VOL_DB!)
	var final_db: float = clampf(minf(vol_db + 4.5, max_db) + duck_db + bus_off, -32.0, max_db)

	var p2: AudioStreamPlayer2D = _pick_player_2d()
	p2.global_position = world_pos
	p2.stream = _streams[actual_name]
	p2.volume_db = final_db
	p2.pitch_scale = _compute_pitch(sfx_name, float(rv["lo"]), float(rv["hi"]), pitch_mult)
	p2.play()
	return true

func play_combo_chime(chain_count: int) -> bool:
	if chain_count < 2:
		return false
	var idx: int = clampi(chain_count - 2, 0, COMBO_PITCH_STEPS.size() - 1)
	return play("combo_chime", -8.0, COMBO_PITCH_STEPS[idx], false)

func _play_callout_layer(sfx_name: String, vol_db: float, pitch_val: float, spatial: bool, world_pos: Vector2, focus_exempt: bool = false) -> bool:
	var rv: Dictionary = _resolve_variant(sfx_name)
	var actual_name: String = str(rv["key"])
	if not _streams.has(actual_name):
		return false
	var active: int = _active_voice_count()
	var duck_db: float = clampf(-1.5 * float(maxi(0, active - 1)), -8.0, 0.0)
	var max_db: float = float(MAX_VOL_DB.get(sfx_name, -5.5))
	var bus_off: float = 0.0 if AudioServer.get_bus_index("SFX") >= 0 else sfx_volume_db
	var focus_scale: float = 1.0 if (focus_exempt or NON_FOCUS_PITCH_KEYS.has(sfx_name)) else lerpf(1.0, 0.78, _focus_blend)
	var final_pitch: float = clampf(pitch_val * focus_scale, 0.65, 1.40)
	if spatial and world_pos != Vector2.ZERO and not _players_2d.is_empty():
		var p2: AudioStreamPlayer2D = _pick_player_2d()
		p2.global_position = world_pos
		p2.stream = _streams[actual_name]
		p2.volume_db = clampf(minf(vol_db + 4.5, max_db) + duck_db + bus_off, -32.0, max_db)
		p2.pitch_scale = final_pitch
		p2.play()
		return true
	if _players.is_empty():
		return false
	var p: AudioStreamPlayer = _pick_player()
	p.stream = _streams[actual_name]
	p.volume_db = clampf(minf(vol_db, max_db) + duck_db + bus_off, -32.0, max_db)
	p.pitch_scale = final_pitch
	p.play()
	return true

func play_combat_callout(kind: String, world_pos: Vector2 = Vector2.ZERO, chain_idx: int = 1) -> bool:
	## Layered musical audio feedback for SC2/SF combat callouts using existing peak-safe WAV streams (zero clipping risk!).
	## Supported kinds: "PERFECT_PARRY", "COUNTER", "PUNISH", "VOLLEY_SPIKE", "MOMENTUM".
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

	var played: bool = false
	match k:
		"PERFECT_PARRY":
			var p_idx: int = clampi(chain_idx - 1, 0, PARRY_CHAIN_PITCH_STEPS.size() - 1)
			var p_step: float = PARRY_CHAIN_PITCH_STEPS[p_idx]
			played = _play_callout_layer("parry", -5.5, p_step, true, world_pos, true) or played
			played = _play_callout_layer("combo_chime", -7.5, p_step, false, world_pos, true) or played
			if chain_idx >= 3:
				played = _play_callout_layer("prism", -10.5, minf(1.38, p_step * 1.04), false, world_pos, true) or played
		"COUNTER":
			played = _play_callout_layer("hitstop_thump", -6.5, 1.14, true, world_pos, false) or played
			played = _play_callout_layer("crit", -7.8, 1.12, true, world_pos, true) or played
		"PUNISH":
			played = _play_callout_layer("hitstop_thump", -5.5, 0.86, true, world_pos, false) or played
			played = _play_callout_layer("forge", -7.0, 0.94, true, world_pos, true) or played
			played = _play_callout_layer("shield_block", -9.5, 1.18, true, world_pos, false) or played
		"VOLLEY_SPIKE":
			played = _play_callout_layer("domino", -6.0, 1.24, true, world_pos, true) or played
			played = _play_callout_layer("kick", -6.0, 1.16, true, world_pos, false) or played
			played = _play_callout_layer("prism", -9.5, 1.22, false, world_pos, true) or played
		"MOMENTUM":
			played = _play_callout_layer("wind", -10.5, 1.22, true, world_pos, false) or played
			played = _play_callout_layer("dash", -11.5, 1.16, true, world_pos, false) or played
	return played

func play_steam(tile_count: int) -> bool:
	if not enabled or tile_count <= 0 or _players.is_empty():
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
		p_lo = 0.82
		p_hi = 0.92
	elif tile_count >= 2:
		key = "steam_m"
		vol = lerpf(-12.5, -10.5, float(tile_count - 2) / 2.0)
		p_lo = 0.90
		p_hi = 1.00
	if not _streams.has(key):
		return false
	var active: int = _active_voice_count()
	var duck_db: float = clampf(-1.5 * float(maxi(0, active - 1)), -6.0, 0.0)
	var bus_off: float = 0.0 if AudioServer.get_bus_index("SFX") >= 0 else sfx_volume_db
	var p: AudioStreamPlayer = _pick_player()
	p.stream = _streams[key]
	p.volume_db = clampf(vol + duck_db + bus_off, -32.0, -8.5)
	p.pitch_scale = _compute_pitch("steam", p_lo, p_hi, 1.0)
	p.play()
	return true
