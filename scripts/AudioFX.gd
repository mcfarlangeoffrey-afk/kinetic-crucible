extends Node
class_name AudioFX

const AudioSynth = preload("res://scripts/AudioSynth.gd")
const AudioCueScript = preload("res://scripts/AudioCue.gd")
const SaveManagerScript = preload("res://scripts/SaveManager.gd")

## Kinetic Crucible AAA Native Audio Engine (Godot 4.7.2)
## - 15-bus mixing hierarchy (Master, Music, Ambience, SFX, World_SFX/Mid/Far/Occ1/Occ2,
##   Foley, Machinery, Hero_Combat, Voice, Telegraphs, UI) at clean 0.0 dB nominal headroom.
## - Open full-band idle LPFs (18 kHz SFX / 16 kHz Ambience / 18 kHz Music) swept dynamically
##   for Crucible Focus and pause muffling; Telegraphs & UI remain Focus-exempt.
## - Smooth programmatic ducking envelopes (combat machinery/ambience, voice duck, heavy-hit
##   music dip, 8 ms attack / 140 ms release hit-stop vacuum, telegraph dip).
## - 48-voice pool (16 non-spatial + 24 spatial + 8 continuous loop slots) with smart
##   priority voice stealing (lowest priority -> quietest -> oldest, never steal higher)
##   and a zero-timer scheduled-layer queue for micro-delayed multi-layer AudioCues.
## - True shuffle-bag round-robin (excludes last 2 plays for pools of >= 4).
## - Unified spatialization (no double attenuation) with distance & wall-occlusion sub-buses,
##   6-chapter per-biome reverb profiles, prime-length dual-deck stereo ambience beds,
##   aperiodic 3D room details, and export-safe ResourceLoader loading.

const MACHINERY_CULL_RADIUS_PX := 500.0
const LATCH_CULL_RADIUS_PX := 380.0
const WORLD_SFX_CULL_RADIUS_PX := 1150.0
const WATERFALL_AUDIBLE_RADIUS_PX := 480.0
const MAX_MACHINERY_VOICES := 2

const NON_SPATIAL_POOL_SIZE := 16
const SPATIAL_POOL_SIZE := 24
const LOOP_POOL_SIZE := 8
const TAIL_POOL_SIZE := 4
const LOOP_STALE_TIMEOUT_SEC := 0.30
const MAX_SCHEDULED_LAYERS := 64
const EFFORT_COOLDOWN_MS := 1200
const EMBLEM_COOLDOWN_MS := 1800

const SFX_BUS_TRIM_DB := 0.0
const MUSIC_BUS_TRIM_DB := 0.0
const WORLD_OCC1_TRIM_DB := -3.5
const WORLD_OCC2_TRIM_DB := -8.0
const WORLD_OCC1_BASE_LPF_HZ := 3600.0
const WORLD_OCC2_BASE_LPF_HZ := 1400.0
const DOOR_SPILL_DURATION_SEC := 0.28
const BUS_MUTE_THRESHOLD_DB := -39.9

const COCHLEAR_RESET_DELAY_MS := 6.0
const VACUUM_ATTACK_TAU_SEC := 0.004
const VACUUM_RELEASE_TAU_SEC := 0.135
const VACUUM_DUCK_DB := -7.0

const FATIGUE_TAU_UP_SEC := 45.0
const FATIGUE_TAU_DOWN_SEC := 25.0
const SFX_EQ_BAND4_BASE_DB := 0.4
const SFX_EQ_BAND5_BASE_DB := 0.8
const FATIGUE_BAND4_MAX_CUT_DB := -2.4
const FATIGUE_BAND5_MAX_CUT_DB := -1.2

const PERSPECTIVE_SHIFT_TAU_SEC := 0.040
const OVERLOOK_SWELL_ATTACK_TAU_SEC := 0.22
const OVERLOOK_SWELL_RELEASE_TAU_SEC := 0.35
const OVERLOOK_SWELL_MAX_DB := 4.0
const OVERLOOK_SWELL_BUS_DB := 3.5
const OVERLOOK_TRUE_PEAK_CEIL_DB := -1.5
const PROWL_STEP_GAIN_DB := -4.5
const PROWL_STEP_LPF_HZ := 4200.0
const PROWL_STEP_LPF_DUR_SEC := 0.16
const VOICE_MANIFEST_PATH := "res://data/voice_manifest.json"

const DISTANT_SIEGE_KEYS := {
	"siege_horn_distant": true,
	"siege_clash_distant": true,
	"siege_trebuchet_thud": true,
	"siege_arrow_volley": true,
	"colossus_core_pulse": true,
	"deep_shaft_scrape": true,
	"bridge_groan_telegraph": true,
	"brute_horn": true,
}

const BUS_SPEC: Array = [
	["Master", ""],
	["Music", "Master"],
	["Ambience", "Master"],
	["SFX", "Master"],
	["World_SFX", "SFX"],
	["World_Mid", "SFX"],
	["World_Far", "SFX"],
	["World_Occ1", "SFX"],
	["World_Occ2", "SFX"],
	["Foley", "SFX"],
	["Machinery", "SFX"],
	["Hero_Combat", "SFX"],
	["Tail_Reverb", "SFX"],
	["Voice", "Master"],
	["Telegraphs", "Master"],
	["UI", "Master"],
]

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
	"boom": -4.0,
	"fire": -5.5,
	"prism": -6.0,
	"elec_arc": -5.5,
	"crit": -3.5,
	"forge": -5.5,
	"fanfare": -4.5,
	"steam": -7.0,
	"hurt": -5.0,
	"parry": -3.5,
	"kick": -3.5,
	"slash": -5.0,
	"chandelier_crash": -4.2,
	"pillar_crumble": -4.5,
	"gas_implode": -4.2,
	"stasis_release": -5.0,
	"challenge_complete": -4.0,
	"overseer_slain": -3.5,
	"ui_click": -6.5,
	"ui_arm": -5.5,
	"ui_error": -6.0,
	"iron_land": -6.0,
	"step_metal": -10.0,
	"winch_clack": -11.0,
	"machinery_latch": -11.0,
	"piston_thud": -11.5,
	"vent_flare": -12.5,
	"coil_spark": -12.0,
	"gate_slide": -11.0,
	"brute_horn": -3.5,
	"cask_shatter": -5.2,
	"heartbeat": -11.5,
	"brass_clutch": -5.0,
	"tunnel_breach": -3.8,
	"eclipse_chain": -5.0,
	"eclipse_veil": -4.5,
	"sky_catalysis": -4.2,
	"chronos_paradox": -3.8,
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
	"combo_glint_pause": true,
	"combo_glint_air": true,
	"combo_perfect_ring": true,
	"lockdown_alarm": true,
	"flume_secret_glint": true,
	"ledge_teeter": true,
	"thermal_cataclysm": true,
	"bellows_overstoke": true,
	"shield_shatter": true,
	"enemy_kill": true,
	"parry_perfect": true,
	"glint_nyx": true,
	"glint_vesper": true,
	"glint_seraphina": true,
	"pour_valve_telegraph": true,
	"bridge_groan_telegraph": true,
	"powder_flask_prime": true,
	"stack_counter_snap": true,
	"kael_phase2_roar": true,
	"kael_death_groan": true,
	"act2_overstoke_surge": true,
	"act3_crucible_breath": true,
	"ore_cart_crash": true,
	"casting_bed_quench_blast": true,
}

const COMBAT_PULSE_KEYS := {
	"slash": true,
	"kick": true,
	"kick_heavy": true,
	"parry": true,
	"parry_perfect": true,
	"crit": true,
	"hurt": true,
	"boom": true,
	"elec_arc": true,
	"cask_shatter": true,
	"pillar_crumble": true,
	"chandelier_crash": true,
	"gas_implode": true,
	"brute_horn": true,
	"shield_shatter": true,
	"enemy_kill": true,
	"thermal_cataclysm": true,
	"oil_ignite": true,
	"ice_shatter": true,
	"bellows_overstoke": true,
}

const NON_FOCUS_PITCH_KEYS := {
	"focus_in": true,
	"focus_out": true,
	"ui_click": true,
	"ui_arm": true,
	"ui_error": true,
	"ui_hover": true,
	"ui_confirm": true,
	"ui_cancel": true,
	"ui_tab": true,
	"ui_slider": true,
	"ui_modal_open": true,
	"ui_modal_close": true,
	"ui_cd_ready": true,
	"heartbeat": true,
	"heartbeat_low_hp": true,
	"challenge_complete": true,
	"overseer_slain": true,
	"brass_clutch": true,
	"eclipse_chain": true,
	"sky_catalysis": true,
	"chronos_paradox": true,
	"combo_chime": true,
	"chime_d5": true,
	"chime_f5": true,
	"chime_g5": true,
	"chime_a5": true,
	"chime_c6": true,
	"chime_d6": true,
	"combo_glint_pause": true,
	"combo_glint_air": true,
	"combo_perfect_ring": true,
	"flume_secret_glint": true,
	"ledge_teeter": true,
	"lockdown_alarm": true,
	"brute_horn": true,
	"test_tone": true,
	"glint_nyx": true,
	"glint_vesper": true,
	"glint_seraphina": true,
	"pour_valve_telegraph": true,
	"bridge_groan_telegraph": true,
	"powder_flask_prime": true,
	"stack_push_lock": true,
	"stack_counter_snap": true,
	"stack_spell_fizzle": true,
	"kael_phase2_roar": true,
	"kael_death_groan": true,
	"act2_overstoke_surge": true,
	"act3_crucible_breath": true,
}

const TUNED_CHIME_KEYS: Array[String] = [
	"chime_d5", "chime_f5", "chime_g5", "chime_a5", "chime_c6", "chime_d6"
]
const COMBO_PITCH_STEPS: Array[float] = [1.0, 1.060, 1.122, 1.189, 1.250]
const PARRY_CHAIN_PITCH_STEPS: Array[float] = [1.06, 1.14, 1.22, 1.28]
const CALLOUT_COOLDOWN_MS := {
	"PERFECT_PARRY": 45,
	"COUNTER": 55,
	"PUNISH": 55,
	"VOLLEY_SPIKE": 55,
	"MOMENTUM": 110,
}

# Plan Section 3: 6-Chapter Acoustic Space Reverb & Slapback Early-Reflection Profiles
const BIOME_REVERB_PRESETS := {
	1: {"size": 0.42, "damp": 0.68}, # Sunken Undercroft
	2: {"size": 0.36, "damp": 0.78}, # Ember Crypts
	3: {"size": 0.68, "damp": 0.34}, # Flooded Cisterns
	4: {"size": 0.62, "damp": 0.28}, # Mirror Catacombs
	5: {"size": 0.72, "damp": 0.58}, # Obsidian Foundry
	6: {"size": 0.80, "damp": 0.42}, # Crucible Sanctum
}

const BIOME_SLAPBACK_PRESETS := {
	1: {"t1": 20.0, "t2": 36.0}, # Medium damp stone
	2: {"t1": 14.0, "t2": 26.0}, # Tight dry scorched
	3: {"t1": 26.0, "t2": 46.0}, # Wide wet cistern
	4: {"t1": 20.0, "t2": 36.0}, # Medium shimmering hall
	5: {"t1": 32.0, "t2": 54.0}, # Grand obsidian foundry
	6: {"t1": 32.0, "t2": 54.0}, # Grand cathedral sanctum
}

# A9 sub-room acoustic zone presets (wet_scale multiplies each tier bus's base wet)
const ACOUSTIC_ZONE_PRESETS := {
	"CATHEDRAL_NAVE": {"size": 0.78, "damp": 0.48, "wet_scale": 1.10, "t1": 34.0, "t2": 58.0},
	"TIGHT_GROTTO": {"size": 0.34, "damp": 0.52, "wet_scale": 0.90, "t1": 12.0, "t2": 22.0},
	"WET_CISTERN": {"size": 0.68, "damp": 0.30, "wet_scale": 1.15, "t1": 24.0, "t2": 44.0},
	"OPEN_CALDERA": {"size": 0.24, "damp": 0.86, "wet_scale": 0.38, "t1": 46.0, "t2": 82.0},
	"STONE_CHAMBER": {"size": 0.50, "damp": 0.60, "wet_scale": 1.00, "t1": 22.0, "t2": 40.0},
	"OPEN_PARAPET": {"size": 0.30, "damp": 0.80, "wet_scale": 0.45, "t1": 42.0, "t2": 74.0},
	"BLAST_KILN": {"size": 0.58, "damp": 0.62, "wet_scale": 1.05, "t1": 24.0, "t2": 42.0},
	"SLAG_VAULT": {"size": 0.74, "damp": 0.44, "wet_scale": 1.18, "t1": 30.0, "t2": 52.0},
}

const BIOME_DETAIL_KEYS := {
	1: ["amb_detail_creak_0", "amb_detail_creak_1", "amb_detail_drip_0", "amb_detail_drip_1", "amb_detail_pebble_0"],
	2: ["amb_detail_ember_0", "amb_detail_ember_1", "amb_detail_coal", "amb_detail_creak_0", "amb_detail_pebble_1"],
	3: ["amb_detail_drip_0", "amb_detail_drip_1", "amb_detail_drip_2", "amb_detail_pebble_0", "amb_detail_steam_far_0"],
	4: ["amb_detail_glass_0", "amb_detail_glass_1", "amb_detail_pebble_0", "amb_detail_pebble_1", "amb_detail_drip_2"],
	5: ["amb_detail_iron_tick_0", "amb_detail_iron_tick_1", "amb_detail_iron_tick_2", "amb_detail_coal", "amb_detail_steam_far_0", "amb_detail_steam_far_1", "amb_detail_chain_0", "amb_detail_chain_1"],
	6: ["amb_detail_banner", "amb_detail_ember_0", "amb_detail_ember_1", "amb_detail_chain_0", "amb_detail_glass_0"],
}

const STINGER_FALLBACKS := {
	"overseer_slain": "overseer_slain",
	"challenge_complete": "challenge_complete",
	"alert_spotted": "alert_spotted",
	"lockdown": "lockdown_alarm",
	"exit_unsealed": "fanfare",
	"seal_lock_released": "valve_complete",
	"floor_cleared": "fanfare",
	"crown_seized": "overseer_slain",
	"secret_discovered": "combo_chime",
	"hero_death": "hurt",
	"relic_found": "fanfare",
}

# ------------------------------------------------------------------
# Public Settings & Telemetry State
# ------------------------------------------------------------------
var enabled: bool = true
var music_enabled: bool = true
var ambience_enabled: bool = true
var efforts_enabled: bool = true
var dialogue_enabled: bool = false
var master_volume_db: float = 0.0
var sfx_volume_db: float = 0.0
var music_volume_db: float = 0.0
var ambience_volume_db: float = 0.0
var voice_volume_db: float = 0.0
var dynamic_range_preset: String = "STANDARD"
var mono_downmix: bool = false
var glint_boost_enabled: bool = false
var emblems_enabled: bool = true
var beat_sync_machinery: bool = true

var waterfall_audible_active: bool = false
var machinery_culled_count: int = 0
var machinery_played_count: int = 0
var max_concurrent_machinery_observed: int = 0
var voice_steal_count: int = 0
var used_raw_file_fallback_count: int = 0
var last_played_key: String = ""
var last_voice_line_id: String = ""
var voice_line_history: Array[String] = []

var music_director: Node = null

# Legacy player aliases (kept pointing at active ambience deck A for compatibility)
var _music_player: AudioStreamPlayer = null
var _biome_layer_player: AudioStreamPlayer = null

# ------------------------------------------------------------------
# Internal Pools, Cues, Streams & DSP Handles
# ------------------------------------------------------------------
var _bus_idx: Dictionary = {}
var _applied_bus_db: Dictionary = {}

var _master_comp: AudioEffectCompressor = null
var _master_stereo: AudioEffectStereoEnhance = null
var _sfx_eq: AudioEffectEQ = null
var _sfx_lp: AudioEffectLowPassFilter = null
var _sfx_reverb: AudioEffectReverb = null
var _music_lp: AudioEffectLowPassFilter = null
var _music_eq: AudioEffectEQ = null
var _amb_lp: AudioEffectLowPassFilter = null
var _world_sfx_eq: AudioEffectEQ = null
var _world_far_delay: AudioEffectDelay = null
var _occ1_lp: AudioEffectLowPassFilter = null
var _occ2_lp: AudioEffectLowPassFilter = null
var _foley_lp: AudioEffectLowPassFilter = null
var _biome_reverbs: Array[AudioEffectReverb] = []
var _biome_reverb_base_wet: PackedFloat32Array = PackedFloat32Array()

# 16 non-spatial + 24 spatial voice pools (parallel typed arrays for zero-alloc lookup)
var _players: Array[AudioStreamPlayer] = []
var _p_prio: PackedInt32Array = PackedInt32Array()
var _p_start_ms: PackedInt64Array = PackedInt64Array()
var _p_last_db: PackedFloat32Array = PackedFloat32Array()
var _p_base_pitch: PackedFloat32Array = PackedFloat32Array()
var _p_warp_exempt: PackedByteArray = PackedByteArray()
var _p_cue_id: Array[String] = []
var _p_is_primary: PackedByteArray = PackedByteArray()

var _players_2d: Array[AudioStreamPlayer2D] = []
var _p2d_prio: PackedInt32Array = PackedInt32Array()
var _p2d_start_ms: PackedInt64Array = PackedInt64Array()
var _p2d_last_db: PackedFloat32Array = PackedFloat32Array()
var _p2d_base_pitch: PackedFloat32Array = PackedFloat32Array()
var _p2d_warp_exempt: PackedByteArray = PackedByteArray()
var _p2d_is_machinery: Array[bool] = []
var _p2d_cue_id: Array[String] = []
var _p2d_is_primary: PackedByteArray = PackedByteArray()

# 4 dedicated stereo players for pre-baked real-world convolution tails
var _tail_players: Array[AudioStreamPlayer] = []
var _next_tail_p: int = 0
var _tail_streams: Dictionary = {}

# 8 pooled continuous loop slots (each switches between spatial 2D and stereo 1D)
var _loop_slots: Array[Dictionary] = []

# 2 dual-deck stereo ambience pairs (4 players on Ambience bus)
var _amb_decks: Array[Dictionary] = []
var _active_amb_deck: int = 0
var _amb_xfade_rate: float = 0.9

# Lightweight scheduled delayed-layer queue
var _sched: Array[Dictionary] = []

# Asset caches & shuffle bags
var _cues: Dictionary = {}
var _streams: Dictionary = {}
var _aux_synth_streams: Dictionary = {}
var _loop_streams: Dictionary = {}
var _stinger_streams: Dictionary = {}
var _biome_bed_cache: Dictionary = {}
var _last_play_ms: Dictionary = {}
var _last_effort_ms: int = -99999
var _last_emblem_ms: int = -99999
var _last_tail_ms: Dictionary = {}
var _shuffle_bags: Dictionary = {}
var _recent_variants: Dictionary = {}
var _detail_scratch: Array[String] = []

# Live mix/filter/ducking envelopes
var _focus_blend: float = 0.0
var _paused_muffled: bool = false
var _pause_blend: float = 0.0
var _active_biome_chap: int = -1
var _acoustic_zone: String = ""
var _cur_rev_size: float = 0.42
var _cur_rev_damp: float = 0.68
var _cur_rev_wet_scale: float = 1.0
var _target_rev_size: float = 0.42
var _target_rev_damp: float = 0.68
var _target_rev_wet_scale: float = 1.0
var _cur_slap_t1: float = 20.0
var _cur_slap_t2: float = 36.0
var _target_slap_t1: float = 20.0
var _target_slap_t2: float = 36.0

var _combat_duck_timer: float = 0.0
var _voice_duck_timer: float = 0.0
var _heavy_hit_duck_timer: float = 0.0
var _telegraph_duck_timer: float = 0.0
var _vacuum_hold_timer: float = 0.0
var _spectral_duck_timer: float = 0.0

var _combat_env: float = 0.0
var _voice_env: float = 0.0
var _heavy_env: float = 0.0
var _telegraph_env: float = 0.0
var _vacuum_env: float = 0.0
var _spectral_env: float = 0.0
var _applied_spec_db: float = -9999.0

var _fatigue_level: float = 0.0
var _applied_fatigue_b4_db: float = SFX_EQ_BAND4_BASE_DB
var _applied_fatigue_b5_db: float = SFX_EQ_BAND5_BASE_DB

var _sustained_combat_sec: float = 0.0
var _last_recover_breath_ms: int = -99999
var _lowhp_breath_beat_ctr: int = 0

var _low_hp_blend: float = 0.0
var _heartbeat_cd: float = 0.0
var _prev_beat_phase: float = 0.0

var _time_warp_active: bool = false
var _time_warp_t: float = 0.0
var _time_warp_dur: float = 0.55
var _time_warp_target_lp: float = 650.0
var _time_warp_env: float = 0.0
var _time_warp_pitch_scale: float = 1.0
var _applied_warp_pitch: float = 1.0

var _door_spill_t: float = 0.0
var _door_spill_env: float = 0.0

var _perspective_target: float = 0.0
var _perspective_env: float = 0.0
var _applied_persp_spatial: float = -1.0
var _overlook_swell_target: float = 0.0
var _overlook_swell_env: float = 0.0
var _prowl_quiet_mode: bool = false
var _prowl_step_lpf_timer: float = 0.0
var _prowl_step_lpf_env: float = 0.0
var _stream_peak_cache: Dictionary = {}
var _voice_manifest_cache: Dictionary = {}
var _voice_manifest_loaded: bool = false

var _amb_duck_db: float = 0.0
var _mach_duck_db: float = 0.0
var _music_duck_db: float = 0.0
var _world_duck_db: float = 0.0

# Spatial listener, occlusion & adaptive music tracking
var _listener_2d: AudioListener2D = null
var _listener_wpos: Vector2 = Vector2.ZERO
var _has_listener_wpos: bool = false
var _waterfall_dist_px: float = 99999.0
var _waterfall_wpos: Vector2 = Vector2.INF
var _occlusion_fn: Callable = Callable()
var _detail_timer: float = 16.0
var _music_state: String = "EXPLORE"
var _music_intensity: float = 0.0
var _boss_music_id: String = ""
var _was_in_combat: bool = false

# ------------------------------------------------------------------
# Lifecycle
# ------------------------------------------------------------------
func _enter_tree() -> void:
	_ensure_listener_2d()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_audio_buses()
	_cues = AudioCueScript.build_default_library()
	_init_voice_pools()
	_ensure_listener_2d()
	_init_ambience_decks()
	_build_streams()
	_init_music_director()

	set_dynamic_range(dynamic_range_preset)
	set_mono_downmix(mono_downmix)
	_apply_filter_envelopes()
	_apply_bus_volumes(true)
	set_biome_chapter(1)

	if _should_auto_load_settings():
		load_settings()

	set_process(true)

func _ensure_listener_2d() -> void:
	if _listener_2d == null or not is_instance_valid(_listener_2d):
		_listener_2d = AudioListener2D.new()
		_listener_2d.name = "AudioListener2D"
		add_child(_listener_2d)
	if is_inside_tree() and _listener_2d.is_inside_tree():
		_listener_2d.make_current()

func _should_auto_load_settings() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if OS.has_feature("headless"):
		return false
	if AudioServer.get_driver_name() == "Dummy":
		return false
	return true

func _init_voice_pools() -> void:
	var sfx_bus: StringName = _safe_bus(&"SFX")
	var world_bus: StringName = _safe_bus(&"World_SFX")
	var amb_bus: StringName = _safe_bus(&"Ambience")

	_p_prio.resize(NON_SPATIAL_POOL_SIZE)
	_p_start_ms.resize(NON_SPATIAL_POOL_SIZE)
	_p_last_db.resize(NON_SPATIAL_POOL_SIZE)
	_p_base_pitch.resize(NON_SPATIAL_POOL_SIZE)
	_p_warp_exempt.resize(NON_SPATIAL_POOL_SIZE)
	_p_is_primary.resize(NON_SPATIAL_POOL_SIZE)
	for i in range(NON_SPATIAL_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = sfx_bus
		p.volume_db = -10.0
		add_child(p)
		_players.append(p)
		_p_prio[i] = 0
		_p_start_ms[i] = 0
		_p_last_db[i] = -60.0
		_p_base_pitch[i] = 1.0
		_p_warp_exempt[i] = 0
		_p_is_primary[i] = 0
		_p_cue_id.append("")

	_p2d_prio.resize(SPATIAL_POOL_SIZE)
	_p2d_start_ms.resize(SPATIAL_POOL_SIZE)
	_p2d_last_db.resize(SPATIAL_POOL_SIZE)
	_p2d_base_pitch.resize(SPATIAL_POOL_SIZE)
	_p2d_warp_exempt.resize(SPATIAL_POOL_SIZE)
	_p2d_is_primary.resize(SPATIAL_POOL_SIZE)
	for j in range(SPATIAL_POOL_SIZE):
		var p2 := AudioStreamPlayer2D.new()
		p2.bus = world_bus
		p2.volume_db = -10.0
		p2.max_distance = 1350.0
		p2.attenuation = 1.15
		p2.panning_strength = 0.90
		add_child(p2)
		_players_2d.append(p2)
		_p2d_prio[j] = 0
		_p2d_start_ms[j] = 0
		_p2d_last_db[j] = -60.0
		_p2d_base_pitch[j] = 1.0
		_p2d_warp_exempt[j] = 0
		_p2d_is_machinery.append(false)
		_p2d_is_primary[j] = 0
		_p2d_cue_id.append("")

	var tail_bus: StringName = _safe_bus(&"Tail_Reverb")
	for _t in range(TAIL_POOL_SIZE):
		var tp := AudioStreamPlayer.new()
		tp.bus = tail_bus
		tp.volume_db = -6.0
		add_child(tp)
		_tail_players.append(tp)

	for _k in range(LOOP_POOL_SIZE):
		var lp2 := AudioStreamPlayer2D.new()
		lp2.bus = amb_bus
		lp2.volume_db = -60.0
		lp2.max_distance = 1350.0
		lp2.attenuation = 1.15
		lp2.panning_strength = 0.90
		add_child(lp2)

		var lp1 := AudioStreamPlayer.new()
		lp1.bus = amb_bus
		lp1.volume_db = -60.0
		add_child(lp1)

		_loop_slots.append({
			"slot_id": "",
			"loop_key": "",
			"spatial": true,
			"active": false,
			"stopping": false,
			"target_db": -60.0,
			"current_db": -60.0,
			"pitch": 1.0,
			"bus": amb_bus,
			"world_pos": Vector2.ZERO,
			"stale_timer": 0.0,
			"fade_rate": 160.0,
			"start_ms": 0,
			"p2d": lp2,
			"p1d": lp1,
		})

func _init_ambience_decks() -> void:
	var amb_bus: StringName = _safe_bus(&"Ambience")
	for _d in range(2):
		var pa := AudioStreamPlayer.new()
		pa.bus = amb_bus
		pa.volume_db = -60.0
		add_child(pa)

		var pb := AudioStreamPlayer.new()
		pb.bus = amb_bus
		pb.volume_db = -60.0
		add_child(pb)

		_amb_decks.append({
			"a": pa,
			"b": pb,
			"weight": 0.0,
			"has_b": false,
		})
	_music_player = _amb_decks[0]["a"] as AudioStreamPlayer
	_biome_layer_player = _amb_decks[0]["a"] as AudioStreamPlayer

func _init_music_director() -> void:
	var md_path: String = "res://scripts/MusicDirector.gd"
	if not ResourceLoader.exists(md_path):
		return
	var md_script := ResourceLoader.load(md_path) as Script
	if md_script == null or not md_script.can_instantiate():
		return
	var inst = md_script.new()
	if not (inst is Node):
		return
	music_director = inst as Node
	music_director.name = "MusicDirector"
	add_child(music_director)
	if music_director.has_method("setup"):
		music_director.call("setup", _safe_bus(&"Music"))
	if music_director.has_method("set_enabled"):
		music_director.call("set_enabled", music_enabled)
	if music_director.has_method("set_focus_blend"):
		music_director.call("set_focus_blend", _focus_blend)

func _exit_tree() -> void:
	if music_director != null and is_instance_valid(music_director):
		if music_director.has_method("set_enabled"):
			music_director.call("set_enabled", false)
	for p in _players:
		if p != null and is_instance_valid(p):
			p.stop()
			p.stream = null
	for p2 in _players_2d:
		if p2 != null and is_instance_valid(p2):
			p2.stop()
			p2.stream = null
	for slot in _loop_slots:
		var lp2: AudioStreamPlayer2D = slot["p2d"] as AudioStreamPlayer2D
		var lp1: AudioStreamPlayer = slot["p1d"] as AudioStreamPlayer
		if lp2 != null and is_instance_valid(lp2):
			lp2.stop()
			lp2.stream = null
		if lp1 != null and is_instance_valid(lp1):
			lp1.stop()
			lp1.stream = null
	for deck in _amb_decks:
		var pa: AudioStreamPlayer = deck["a"] as AudioStreamPlayer
		var pb: AudioStreamPlayer = deck["b"] as AudioStreamPlayer
		if pa != null and is_instance_valid(pa):
			pa.stop()
			pa.stream = null
		if pb != null and is_instance_valid(pb):
			pb.stop()
			pb.stream = null
	for tp in _tail_players:
		if tp != null and is_instance_valid(tp):
			tp.stop()
			tp.stream = null
	if _listener_2d != null and is_instance_valid(_listener_2d):
		if _listener_2d.is_inside_tree() and _listener_2d.is_current():
			_listener_2d.clear_current()
		_listener_2d.queue_free()
	_listener_2d = null
	_acoustic_zone = ""
	_boss_music_id = ""
	_cur_rev_wet_scale = 1.0
	_target_rev_wet_scale = 1.0
	_fatigue_level = 0.0
	_applied_fatigue_b4_db = SFX_EQ_BAND4_BASE_DB
	_applied_fatigue_b5_db = SFX_EQ_BAND5_BASE_DB
	_sustained_combat_sec = 0.0
	_last_recover_breath_ms = -99999
	_lowhp_breath_beat_ctr = 0
	_perspective_target = 0.0
	_perspective_env = 0.0
	_applied_persp_spatial = -1.0
	_overlook_swell_target = 0.0
	_overlook_swell_env = 0.0
	_prowl_quiet_mode = false
	_prowl_step_lpf_timer = 0.0
	_prowl_step_lpf_env = 0.0
	_foley_lp = null
	_stream_peak_cache.clear()
	_voice_manifest_cache.clear()
	_voice_manifest_loaded = false
	last_voice_line_id = ""
	voice_line_history.clear()
	_music_player = null
	_biome_layer_player = null
	_occlusion_fn = Callable()
	_cues.clear()
	_biome_reverbs.clear()
	_biome_reverb_base_wet.clear()
	_tail_streams.clear()
	_last_tail_ms.clear()
	_bus_idx.clear()
	_applied_bus_db.clear()
	_sched.clear()
	_biome_bed_cache.clear()
	_streams.clear()
	_loop_streams.clear()
	_stinger_streams.clear()
	_shuffle_bags.clear()
	_recent_variants.clear()

# ------------------------------------------------------------------
# 15-Bus Mixing Hierarchy & DSP Setup
# ------------------------------------------------------------------
func _safe_bus(bus_name: StringName) -> StringName:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return bus_name
	return &"Master"

func _setup_audio_buses() -> void:
	for i in range(BUS_SPEC.size()):
		var bname: String = str(BUS_SPEC[i][0])
		var send_to: String = str(BUS_SPEC[i][1])
		var idx: int = AudioServer.get_bus_index(bname)
		if idx < 0:
			AudioServer.add_bus()
			idx = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bname)
		if not send_to.is_empty():
			var parent_idx: int = AudioServer.get_bus_index(send_to)
			if parent_idx > idx:
				AudioServer.move_bus(parent_idx, idx)
				idx = AudioServer.get_bus_index(bname)
			AudioServer.set_bus_send(idx, send_to)

	_bus_idx.clear()
	for entry in BUS_SPEC:
		var bn: String = str(entry[0])
		_bus_idx[bn] = AudioServer.get_bus_index(bn)

	# 1. Master (idx 0): HPF 28 Hz -> Glue Compressor -> StereoEnhance -> HardLimiter (-1.0 dB)
	var master_idx: int = int(_bus_idx.get("Master", 0))
	if master_idx >= 0:
		var m_hpf := _ensure_bus_effect(master_idx, "AudioEffectHighPassFilter") as AudioEffectHighPassFilter
		if m_hpf != null:
			m_hpf.cutoff_hz = 28.0
			m_hpf.resonance = 0.5
		var m_comp := _ensure_bus_effect(master_idx, "AudioEffectCompressor") as AudioEffectCompressor
		if m_comp != null:
			m_comp.attack_us = 200.0
			m_comp.release_ms = 180.0
			m_comp.mix = 1.0
		_master_comp = m_comp
		var m_stereo := _ensure_bus_effect(master_idx, "AudioEffectStereoEnhance") as AudioEffectStereoEnhance
		if m_stereo != null:
			m_stereo.pan_pullout = 1.0
			m_stereo.surround = 0.0
			m_stereo.time_pullout_ms = 0.0
		_master_stereo = m_stereo
		var m_lim: AudioEffect = _find_bus_effect(master_idx, "AudioEffectHardLimiter")
		if m_lim == null:
			m_lim = _find_bus_effect(master_idx, "AudioEffectLimiter")
		if m_lim == null:
			if ClassDB.class_exists(&"AudioEffectHardLimiter"):
				m_lim = ClassDB.instantiate(&"AudioEffectHardLimiter") as AudioEffect
				if m_lim != null:
					m_lim.set(&"ceiling_db", -1.0)
					m_lim.set(&"pre_gain_db", 0.0)
					m_lim.set(&"release", 0.1)
			elif ClassDB.class_exists(&"AudioEffectLimiter"):
				m_lim = ClassDB.instantiate(&"AudioEffectLimiter") as AudioEffect
				if m_lim != null:
					m_lim.set(&"ceiling_db", -1.0)
					m_lim.set(&"threshold_db", -1.5)
					m_lim.set(&"soft_clip_db", 1.0)
			if m_lim != null:
				AudioServer.add_bus_effect(master_idx, m_lim)
		else:
			m_lim.set(&"ceiling_db", -1.0)

	# 2. Music -> Master (18 kHz idle LPF + EQ6 for pseudo-spectral 1-4 kHz sidechain)
	var mus_idx: int = int(_bus_idx.get("Music", -1))
	if mus_idx >= 0:
		var lp_mus := _ensure_bus_effect(mus_idx, "AudioEffectLowPassFilter") as AudioEffectLowPassFilter
		if lp_mus != null:
			lp_mus.cutoff_hz = 18000.0
			lp_mus.resonance = 0.40
		_music_lp = lp_mus
		var eq_mus := _ensure_bus_effect(mus_idx, "AudioEffectEQ6") as AudioEffectEQ
		if eq_mus != null:
			for bi in range(eq_mus.get_band_count()):
				eq_mus.set_band_gain_db(bi, 0.0)
		_music_eq = eq_mus

	# 3. Ambience -> Master (16 kHz idle LPF)
	var amb_idx: int = int(_bus_idx.get("Ambience", -1))
	if amb_idx >= 0:
		var lp_amb := _ensure_bus_effect(amb_idx, "AudioEffectLowPassFilter") as AudioEffectLowPassFilter
		if lp_amb != null:
			lp_amb.cutoff_hz = 16000.0
			lp_amb.resonance = 0.40
		_amb_lp = lp_amb

	# 4. SFX -> Master (gentle EQ6 <= +-1.2 dB, 18 kHz idle LPF, tight base reverb wet=0.04)
	var sfx_idx: int = int(_bus_idx.get("SFX", -1))
	if sfx_idx >= 0:
		var eq_sfx := _ensure_bus_effect(sfx_idx, "AudioEffectEQ6") as AudioEffectEQ
		if eq_sfx != null and eq_sfx.get_band_count() >= 6:
			eq_sfx.set_band_gain_db(0, -0.8)  # 32 Hz sub tidy
			eq_sfx.set_band_gain_db(1, -0.6)  # 100 Hz light low-mud polish
			eq_sfx.set_band_gain_db(2, -1.0)  # 320 Hz gentle de-box
			eq_sfx.set_band_gain_db(3, -0.5)  # 1000 Hz light midrange clarity
			eq_sfx.set_band_gain_db(4, SFX_EQ_BAND4_BASE_DB)   # 3200 Hz presence touch
			eq_sfx.set_band_gain_db(5, SFX_EQ_BAND5_BASE_DB)   # 10000 Hz open air polish
		_sfx_eq = eq_sfx
		var lp_sfx := _ensure_bus_effect(sfx_idx, "AudioEffectLowPassFilter") as AudioEffectLowPassFilter
		if lp_sfx != null:
			lp_sfx.cutoff_hz = 18000.0
			lp_sfx.resonance = 0.40
		_sfx_lp = lp_sfx
		var rev_sfx := _ensure_bus_effect(sfx_idx, "AudioEffectReverb") as AudioEffectReverb
		if rev_sfx != null:
			rev_sfx.room_size = 0.28
			rev_sfx.damping = 0.80
			rev_sfx.spread = 0.60
			rev_sfx.hipass = 0.38
			rev_sfx.dry = 1.0
			rev_sfx.wet = 0.04
		_sfx_reverb = rev_sfx

	# 5. World_SFX -> SFX (EQ6 for pseudo-spectral 1-4 kHz sidechain ducking)
	var wsfx_idx: int = int(_bus_idx.get("World_SFX", -1))
	if wsfx_idx >= 0:
		var eq_ws := _ensure_bus_effect(wsfx_idx, "AudioEffectEQ6") as AudioEffectEQ
		if eq_ws != null:
			for bi in range(eq_ws.get_band_count()):
				eq_ws.set_band_gain_db(bi, 0.0)
		_world_sfx_eq = eq_ws

	# 6-10. Spatial distance / occlusion & Foley biome-reverb sub-buses
	_biome_reverbs.clear()
	_biome_reverb_base_wet.clear()
	_occ1_lp = null
	_occ2_lp = null
	_foley_lp = null
	_setup_tier_bus("World_Mid", 9500.0, 0.14, 0.96, 0.36)
	_setup_tier_bus("World_Far", 4600.0, 0.24, 0.88, 0.38)
	_setup_tier_bus("World_Occ1", WORLD_OCC1_BASE_LPF_HZ, 0.18, 0.92, 0.36)
	_setup_tier_bus("World_Occ2", WORLD_OCC2_BASE_LPF_HZ, 0.26, 0.84, 0.34)
	_setup_tier_bus("Foley", 18000.0, 0.08, 1.0, 0.38)

	# Slapback early reflections on World_Far (morphed per chapter)
	var wfar_idx: int = int(_bus_idx.get("World_Far", -1))
	if wfar_idx >= 0:
		var dly := _ensure_bus_effect(wfar_idx, "AudioEffectDelay") as AudioEffectDelay
		if dly != null:
			dly.dry = 1.0
			dly.tap1_active = true
			dly.tap1_delay_ms = _cur_slap_t1
			dly.tap1_level_db = -14.0
			dly.tap1_pan = -0.35
			dly.tap2_active = true
			dly.tap2_delay_ms = _cur_slap_t2
			dly.tap2_level_db = -16.0
			dly.tap2_pan = 0.35
			dly.feedback_active = false
		_world_far_delay = dly

	# 13. Voice -> Master (HPF 90 Hz, gentle EQ6, compressor)
	var voice_idx: int = int(_bus_idx.get("Voice", -1))
	if voice_idx >= 0:
		var v_hpf := _ensure_bus_effect(voice_idx, "AudioEffectHighPassFilter") as AudioEffectHighPassFilter
		if v_hpf != null:
			v_hpf.cutoff_hz = 90.0
			v_hpf.resonance = 0.5
		var v_eq := _ensure_bus_effect(voice_idx, "AudioEffectEQ6") as AudioEffectEQ
		if v_eq != null and v_eq.get_band_count() >= 6:
			v_eq.set_band_gain_db(0, -1.2)
			v_eq.set_band_gain_db(1, -0.8)
			v_eq.set_band_gain_db(2, -0.6)
			v_eq.set_band_gain_db(3, 0.4)
			v_eq.set_band_gain_db(4, 1.2)
			v_eq.set_band_gain_db(5, 0.5)
		var v_comp := _ensure_bus_effect(voice_idx, "AudioEffectCompressor") as AudioEffectCompressor
		if v_comp != null:
			v_comp.threshold = -14.0
			v_comp.ratio = 3.0
			v_comp.gain = 1.5
			v_comp.attack_us = 180.0
			v_comp.release_ms = 160.0
			v_comp.mix = 1.0

func _setup_tier_bus(bname: String, lpf_hz: float, wet: float, dry: float, hipass: float) -> void:
	var idx: int = int(_bus_idx.get(bname, -1))
	if idx < 0:
		return
	if lpf_hz > 0.0:
		var lp := _ensure_bus_effect(idx, "AudioEffectLowPassFilter") as AudioEffectLowPassFilter
		if lp != null:
			lp.cutoff_hz = lpf_hz
			lp.resonance = 0.42
			if bname == "World_Occ1":
				_occ1_lp = lp
			elif bname == "World_Occ2":
				_occ2_lp = lp
			elif bname == "Foley":
				_foley_lp = lp
	var rev := _ensure_bus_effect(idx, "AudioEffectReverb") as AudioEffectReverb
	if rev != null:
		rev.room_size = _cur_rev_size
		rev.damping = _cur_rev_damp
		rev.spread = 0.72
		rev.hipass = hipass
		rev.dry = dry
		# Record literal tier base wet (never rev.wet) so repeated zone morphs never double-scale.
		rev.wet = clampf(wet * _cur_rev_wet_scale, 0.0, 1.0)
		_biome_reverbs.append(rev)
		_biome_reverb_base_wet.append(wet)

func _find_bus_effect(bus_idx: int, effect_cls: String) -> AudioEffect:
	if bus_idx < 0:
		return null
	var cnt: int = AudioServer.get_bus_effect_count(bus_idx)
	for i in range(cnt):
		var eff: AudioEffect = AudioServer.get_bus_effect(bus_idx, i)
		if eff != null and eff.get_class() == effect_cls:
			return eff
	return null

func _ensure_bus_effect(bus_idx: int, effect_cls: String) -> AudioEffect:
	var existing: AudioEffect = _find_bus_effect(bus_idx, effect_cls)
	if existing != null:
		return existing
	if not ClassDB.class_exists(effect_cls):
		return null
	var eff := ClassDB.instantiate(effect_cls) as AudioEffect
	if eff != null:
		AudioServer.add_bus_effect(bus_idx, eff)
	return eff

# ------------------------------------------------------------------
# Export-Safe Stream Loading
# ------------------------------------------------------------------
static func _apply_loop_flag(stream: AudioStream, looping: bool) -> AudioStream:
	if stream == null or not looping:
		return stream
	if stream is AudioStreamOggVorbis:
		var ogg_copy := stream.duplicate() as AudioStreamOggVorbis
		if ogg_copy != null:
			ogg_copy.loop = true
			return ogg_copy
		(stream as AudioStreamOggVorbis).loop = true
		return stream
	if stream is AudioStreamWAV:
		var wav_copy := stream.duplicate() as AudioStreamWAV
		var target: AudioStreamWAV = wav_copy if wav_copy != null else (stream as AudioStreamWAV)
		target.loop_mode = AudioStreamWAV.LOOP_FORWARD
		target.loop_begin = 0
		if target.format == AudioStreamWAV.FORMAT_8_BITS or target.format == AudioStreamWAV.FORMAT_16_BITS:
			var bps: int = 2 if target.format == AudioStreamWAV.FORMAT_16_BITS else 1
			var ch: int = 2 if target.stereo else 1
			target.loop_end = int(target.data.size() / maxi(1, bps * ch))
		else:
			target.loop_end = int(round(target.get_length() * float(target.mix_rate)))
		return target
	return stream

func _load_audio_stream(res_path: String, looping: bool = false) -> AudioStream:
	if ResourceLoader.exists(res_path):
		var loaded := ResourceLoader.load(res_path) as AudioStream
		if loaded != null:
			return _apply_loop_flag(loaded, looping)
	return _load_unimported_fallback(res_path, looping)

# editor/unimported fallback — never invoked once assets are imported into the PCK
func _load_unimported_fallback(res_path: String, looping: bool = false) -> AudioStream:
	if res_path.ends_with(".ogg"):
		if FileAccess.file_exists(res_path):
			var ogg: AudioStreamOggVorbis = AudioStreamOggVorbis.load_from_file(res_path)
			if ogg != null:
				used_raw_file_fallback_count += 1
				if looping:
					ogg.loop = true
				return ogg
		return null
	if res_path.ends_with(".wav"):
		if FileAccess.file_exists(res_path):
			var wav: AudioStreamWAV = _load_raw_pcm_wav(res_path, looping)
			if wav != null:
				used_raw_file_fallback_count += 1
				return wav
	return null

# editor/unimported fallback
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
	var loaded := _load_audio_stream(res_path, looping) as AudioStreamWAV
	if loaded != null:
		return loaded
	if fallback.is_valid():
		var gen := fallback.call() as AudioStreamWAV
		if gen != null:
			return _apply_loop_flag(gen, looping) as AudioStreamWAV
	return null

func _reg_sfx(key: String, fallback: Callable = Callable()) -> void:
	if _streams.has(key):
		return
	var w: AudioStreamWAV = _load_foley_wav("res://audio/sfx/%s.wav" % key, fallback, false)
	if w != null:
		_streams[key] = w

func _reg_aux_synth(key: String, gen: Callable) -> void:
	if _aux_synth_streams.has(key) or not gen.is_valid():
		return
	var w := gen.call() as AudioStreamWAV
	if w != null:
		_aux_synth_streams[key] = w

func _resolve_stream(key: String) -> AudioStream:
	if _streams.has(key):
		return _streams[key] as AudioStream
	if _aux_synth_streams.has(key):
		return _aux_synth_streams[key] as AudioStream
	return null

func _reg_opt_seq(prefix: String, count: int, start_idx: int = 0) -> void:
	for i in range(start_idx, start_idx + count):
		_reg_sfx("%s_%d" % [prefix, i])

func _build_streams() -> void:
	# 1) Legacy 117 SFX WAVs (with AudioSynth fallback ONLY if missing on disk)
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
	_reg_aux_synth("siege_horn_distant", Callable(AudioSynth, "gen_siege_horn_distant"))
	_reg_aux_synth("siege_clash_distant", Callable(AudioSynth, "gen_siege_clash_distant"))
	_reg_aux_synth("siege_trebuchet_thud", Callable(AudioSynth, "gen_siege_trebuchet_thud"))
	_reg_aux_synth("siege_arrow_volley", Callable(AudioSynth, "gen_siege_arrow_volley"))
	_reg_aux_synth("siege_battle_bed", Callable(AudioSynth, "gen_siege_battle_bed"))
	_reg_aux_synth("colossus_core_pulse", Callable(AudioSynth, "gen_colossus_core_pulse"))
	_reg_aux_synth("deep_shaft_scrape", Callable(AudioSynth, "gen_deep_shaft_scrape"))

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

	_reg_sfx("brass_clutch", Callable(AudioSynth, "gen_brass_clutch"))
	_reg_sfx("tunnel_breach", Callable(AudioSynth, "gen_tunnel_breach"))
	_reg_sfx("eclipse_chain", Callable(AudioSynth, "gen_eclipse_chain"))
	_reg_sfx("eclipse_veil", Callable(AudioSynth, "gen_eclipse_veil"))
	_reg_sfx("sky_catalysis", Callable(AudioSynth, "gen_sky_catalysis"))
	_reg_sfx("chronos_paradox", Callable(AudioSynth, "gen_chronos_paradox"))

	# 2) Tuned D-minor chimes & combo glints (Contract 4E)
	for tk in TUNED_CHIME_KEYS:
		_reg_sfx(tk)
	_reg_sfx("combo_glint_pause")
	_reg_sfx("combo_glint_air")
	_reg_sfx("combo_perfect_ring")

	# 3) New AAA Foley WAVs (Contract 4F — silent skip if not yet generated)
	_reg_sfx("step_5")
	_reg_sfx("step_6")
	_reg_opt_seq("step_wood", 2, 4)
	_reg_opt_seq("step_ice", 2, 3)
	_reg_opt_seq("step_metal", 2, 4)
	_reg_opt_seq("step_water", 6)
	_reg_opt_seq("step_oil", 4)
	_reg_opt_seq("step_rubble", 4)
	_reg_opt_seq("gear_plate", 4)
	_reg_opt_seq("gear_cloth", 4)
	_reg_opt_seq("gear_vials", 4)
	_reg_opt_seq("gear_silk", 4)
	_reg_opt_seq("jump_takeoff", 3)
	_reg_opt_seq("land_soft", 3)
	_reg_opt_seq("land_heavy", 3)
	_reg_opt_seq("land_stone", 3)
	_reg_opt_seq("land_wood", 3)
	_reg_opt_seq("land_water", 3)
	_reg_opt_seq("sprint_skid", 3)
	_reg_opt_seq("step_brute", 4)

	_reg_opt_seq("whoosh_maul", 4)
	_reg_opt_seq("whoosh_dirk", 4)
	_reg_opt_seq("whoosh_bellows", 4)
	_reg_opt_seq("whoosh_staff", 4)

	_reg_opt_seq("hit_flesh", 6)
	_reg_opt_seq("hit_armor", 6)
	_reg_opt_seq("hit_wood", 5)
	_reg_opt_seq("hit_stone", 5)
	_reg_opt_seq("hit_iron", 5)
	_reg_opt_seq("hit_ice", 4)

	_reg_opt_seq("body_maul", 3)
	_reg_opt_seq("body_dirk", 3)
	_reg_opt_seq("body_bellows", 3)
	_reg_opt_seq("body_staff", 3)
	_reg_opt_seq("sub_punch", 3)

	_reg_opt_seq("enemy_kill", 3)
	_reg_opt_seq("enemy_death", 3)
	_reg_opt_seq("shield_shatter", 2)
	_reg_sfx("backstab_sting")
	_reg_sfx("air_exec_sting")
	_reg_sfx("high_ground_hit")
	_reg_opt_seq("footing_slip", 2)
	_reg_opt_seq("chasm_fall", 2)
	_reg_sfx("chasm_splash")
	_reg_sfx("ledge_teeter")
	_reg_sfx("combo_early_miss")
	_reg_opt_seq("kick_heavy", 3)
	_reg_opt_seq("parry_perfect", 2)

	_reg_sfx("exit_sealed_rattle")
	_reg_opt_seq("boulder_spark", 3)
	_reg_opt_seq("iron_wall_clank", 3)
	_reg_opt_seq("pillar_chip", 2)
	_reg_sfx("brazier_flip")
	_reg_sfx("relic_equip")
	_reg_sfx("upgrade_anvil")
	_reg_sfx("punish_crush")
	_reg_sfx("test_tone")

	for ck in [
		"combo_shunt_punt", "combo_anvil_drop", "combo_siege_breaker", "combo_furnace_cyclone",
		"combo_skyhook_pop", "combo_skyhook_dunk", "combo_skyhook_meteor", "combo_skyhook_overcast",
	]:
		_reg_sfx(ck)

	for sk in [
		"bellows_overstoke", "thermal_cataclysm", "aqueduct_open", "flume_plunge",
		"flume_secret_enter", "flume_secret_glint", "valve_complete", "hatch_complete",
		"lockdown_alarm", "amb_detail_banner",
	]:
		_reg_sfx(sk)
	_reg_opt_seq("amb_detail_drip", 3)
	_reg_opt_seq("amb_detail_iron_tick", 3)
	_reg_opt_seq("amb_detail_steam_far", 2)
	_reg_opt_seq("amb_detail_chain", 2)
	_reg_opt_seq("amb_detail_ember", 2)
	_reg_opt_seq("amb_detail_pebble", 2)
	_reg_opt_seq("amb_detail_glass", 2)

	_reg_sfx("crossbow_draw")
	_reg_sfx("mage_charge")
	_reg_opt_seq("melee_windup", 3)
	_reg_sfx("shield_raise")
	_reg_sfx("steam_xl")
	_reg_opt_seq("ice_shatter", 2)
	_reg_opt_seq("oil_ignite", 2)
	_reg_opt_seq("prism_bounce", 3)

	for uk in [
		"ui_hover", "ui_confirm", "ui_cancel", "ui_tab",
		"ui_slider", "ui_modal_open", "ui_modal_close", "ui_cd_ready",
	]:
		_reg_sfx(uk)

	_reg_opt_seq("eff_torv_atk", 3)
	_reg_opt_seq("eff_torv_hvy", 2)
	_reg_opt_seq("eff_torv_hurt", 2)
	_reg_opt_seq("eff_nyx_atk", 3)
	_reg_opt_seq("eff_nyx_hurt", 2)
	_reg_opt_seq("eff_vesp_atk", 2)
	_reg_opt_seq("eff_sera_atk", 2)
	_reg_opt_seq("bark_goblin", 3)
	_reg_opt_seq("bark_brute", 2)
	_reg_opt_seq("bark_guard", 2)

	# 4) Phase 8 SFX (voice emblems, pass-bys, dash whip, door spill, low-HP heartbeat)
	_reg_opt_seq("emblem_torv", 3)
	_reg_opt_seq("emblem_nyx", 3)
	_reg_opt_seq("emblem_vesp", 3)
	_reg_opt_seq("emblem_sera", 3)
	_reg_opt_seq("emblem_malakor", 3)
	_reg_opt_seq("passby_heavy", 2)
	_reg_opt_seq("passby_bolt", 2)
	_reg_opt_seq("dash_whip", 2)
	_reg_sfx("door_spill_open")
	_reg_sfx("door_spill_close")
	_reg_sfx("heartbeat_low_hp")

	# 5) A9 Crucible Acoustics & Orchestration SFX (91 new optional WAVs)
	_reg_sfx("glint_nyx")
	_reg_sfx("glint_vesper")
	_reg_sfx("glint_seraphina")

	_reg_opt_seq("scatter_gore", 4)
	_reg_opt_seq("scatter_plate_sparks", 4)
	_reg_opt_seq("scatter_stone_chips", 4)
	_reg_opt_seq("scatter_wood_splinters", 4)
	_reg_opt_seq("scatter_ice_shards", 3)

	_reg_opt_seq("step_grate", 6)
	_reg_opt_seq("land_grate", 3)

	for spk in [
		"spell_spark_snap", "spell_riptide_surge", "spell_gale_thrust", "spell_arc_conduit",
		"spell_seismic_stomp", "spell_lodestone_surge", "spell_phase_swap", "spell_kinetic_tether",
		"spell_catalyst_boil", "spell_vacuum_implosion", "spell_glacial_runway", "spell_ricochet_ward",
		"stack_push_lock", "stack_counter_snap", "stack_spell_fizzle",
	]:
		_reg_sfx(spk)

	_reg_opt_seq("thrall_shovel", 2)
	_reg_opt_seq("thrall_hammer", 2)
	_reg_sfx("thrall_haul_0")
	_reg_sfx("thrall_sweep_0")
	_reg_sfx("stockade_chain_rattle")
	_reg_sfx("stockade_chain_snap")
	_reg_opt_seq("thrall_gasp", 2)
	_reg_opt_seq("thrall_relief", 2)
	_reg_sfx("pour_valve_telegraph")
	_reg_sfx("slag_encase_lock")
	_reg_sfx("bridge_groan_telegraph")
	_reg_opt_seq("bridge_plank_snap", 2)
	_reg_sfx("crane_hook_latch")
	_reg_sfx("crane_swing_arc")
	_reg_sfx("crane_drop_slam")
	_reg_sfx("zipline_pulley_whine")
	_reg_sfx("ore_cart_crash")
	_reg_sfx("warplate_bell_toll")
	_reg_sfx("warplate_topple_crash")
	_reg_sfx("ingot_stack_scatter")
	_reg_sfx("ingot_magnet_zip")
	_reg_sfx("casting_bed_quench_blast")
	_reg_sfx("quench_crack_shatter")
	_reg_opt_seq("kael_crown_bounce", 3)
	_reg_sfx("act2_overstoke_surge")
	_reg_sfx("act3_crucible_breath")
	_reg_sfx("guard_gauge_tap")
	_reg_sfx("guard_keg_heft")

	_reg_opt_seq("eff_vesp_hurt", 2)
	_reg_opt_seq("eff_sera_hurt", 2)
	_reg_opt_seq("emblem_kael", 3)
	_reg_sfx("kael_phase2_roar")
	_reg_sfx("kael_death_groan")
	_reg_sfx("powder_flask_prime")

	# 6) A2 TVA biological breath & micro-exertion cues (6 optional WAVs)
	_reg_opt_seq("breath_exert", 2)
	_reg_opt_seq("breath_recover", 2)
	_reg_opt_seq("breath_lowhp", 2)

func _get_or_load_loop(loop_key: String) -> AudioStream:
	if _loop_streams.has(loop_key):
		return _loop_streams[loop_key] as AudioStream
	var ogg_path: String = "res://audio/loops/%s.ogg" % loop_key
	var st: AudioStream = _load_audio_stream(ogg_path, true)
	if st == null and loop_key == "loop_waterfall":
		st = _load_audio_stream("res://audio/ambience/amb_waterfall_rush.wav", true)
	elif st == null and loop_key.begins_with("loop_boulder_") and loop_key != "loop_boulder_roll":
		st = _load_audio_stream("res://audio/loops/loop_boulder_roll.ogg", true)
	if st != null:
		_loop_streams[loop_key] = st
	return st

func _get_or_load_tail(family: String, chapter: int) -> AudioStream:
	var fam: String = family.strip_edges().to_lower()
	if fam != "blast" and fam != "steel" and fam != "horn" and fam != "early":
		return null
	var ch: int = clampi(chapter, 1, 6)
	var cache_key: String = "%s_ch%d" % [fam, ch]
	if _tail_streams.has(cache_key):
		return _tail_streams[cache_key] as AudioStream
	var ogg_path: String = "res://audio/tails/tail_%s_ch%d.ogg" % [fam, ch]
	var st: AudioStream = _load_audio_stream(ogg_path, false)
	if st != null:
		_tail_streams[cache_key] = st
	return st

func _get_or_load_stinger(clean_id: String) -> AudioStream:
	if _stinger_streams.has(clean_id):
		return _stinger_streams[clean_id] as AudioStream
	var ogg_path: String = "res://audio/stingers/stinger_%s.ogg" % clean_id
	var st: AudioStream = _load_audio_stream(ogg_path, false)
	if st != null:
		_stinger_streams[clean_id] = st
	return st

func _legacy_biome_amb_path(ch_id: int) -> String:
	match ch_id:
		1, 2: return "res://audio/ambience/amb_abbey_hearth.wav"
		3: return "res://audio/ambience/amb_cistern_water.wav"
		4: return "res://audio/ambience/amb_catacomb_air.wav"
		_: return "res://audio/ambience/amb_foundry_hearth.wav"

func _load_biome_pair(ch_id: int) -> Dictionary:
	if _biome_bed_cache.has(ch_id):
		return _biome_bed_cache[ch_id] as Dictionary
	var st_a: AudioStream = _load_audio_stream("res://audio/ambience/amb_ch%d_a.ogg" % ch_id, true)
	var st_b: AudioStream = _load_audio_stream("res://audio/ambience/amb_ch%d_b.ogg" % ch_id, true)
	if st_a == null:
		st_a = _load_audio_stream(_legacy_biome_amb_path(ch_id), true)
	if st_a == null:
		st_a = _load_audio_stream("res://audio/ambience/amb_cavern_air.wav", true)
	if st_a == null:
		st_a = _apply_loop_flag(AudioSynth.gen_biome_layer(ch_id), true)
	var pair: Dictionary = {"a": st_a, "b": st_b}
	_biome_bed_cache[ch_id] = pair
	return pair

# ------------------------------------------------------------------
# Per-Frame DSP, Ducking, Loop Pool & Scheduled-Layer Tick
# ------------------------------------------------------------------
func _process(delta: float) -> void:
	if delta <= 0.0:
		return

	# 1. Tick scheduled delayed cue layers (zero-alloc when empty)
	if not _sched.is_empty():
		var si: int = _sched.size() - 1
		while si >= 0:
			var item: Dictionary = _sched[si]
			var rem: float = float(item["delay_s"]) - delta
			if rem <= 0.0:
				var last_idx: int = _sched.size() - 1
				if si != last_idx:
					_sched[si] = _sched[last_idx]
				_sched.pop_back()
				_fire_scheduled_layer(item)
			else:
				item["delay_s"] = rem
			si -= 1

	# 2. Smooth pause muffle, time-warp & door-spill ramps
	var filters_dirty: bool = false
	var pause_tgt: float = 1.0 if _paused_muffled else 0.0
	if absf(_pause_blend - pause_tgt) > 0.001:
		var p_step: float = minf(1.0, delta * 10.0)
		_pause_blend = lerpf(_pause_blend, pause_tgt, p_step)
		if absf(_pause_blend - pause_tgt) <= 0.002:
			_pause_blend = pause_tgt
		filters_dirty = true

	if _time_warp_active:
		_time_warp_t += delta
		var u_tw: float = clampf(_time_warp_t / maxf(0.12, _time_warp_dur), 0.0, 1.0)
		if u_tw >= 1.0:
			_time_warp_active = false
			_time_warp_env = 0.0
		elif u_tw < 0.30:
			_time_warp_env = sin((u_tw / 0.30) * PI * 0.5)
		else:
			_time_warp_env = 0.5 * (1.0 + cos(((u_tw - 0.30) / 0.70) * PI))
		_time_warp_pitch_scale = lerpf(1.0, 0.72, _time_warp_env)
		filters_dirty = true
	if absf(_time_warp_pitch_scale - _applied_warp_pitch) >= 0.002:
		_applied_warp_pitch = _time_warp_pitch_scale
		_apply_time_warp_pitches()

	if _door_spill_t > 0.0:
		_door_spill_t = maxf(0.0, _door_spill_t - delta)
		_door_spill_env = sin(clampf(_door_spill_t / DOOR_SPILL_DURATION_SEC, 0.0, 1.0) * PI * 0.5) if _door_spill_t > 0.0 else 0.0
		filters_dirty = true
	elif _door_spill_env > 0.0:
		_door_spill_env = 0.0
		filters_dirty = true

	if _prowl_step_lpf_timer > 0.0:
		_prowl_step_lpf_timer = maxf(0.0, _prowl_step_lpf_timer - delta)
		var next_prowl_env: float = clampf(_prowl_step_lpf_timer / PROWL_STEP_LPF_DUR_SEC, 0.0, 1.0)
		if absf(next_prowl_env - _prowl_step_lpf_env) > 0.002:
			_prowl_step_lpf_env = next_prowl_env
			filters_dirty = true
	elif _prowl_step_lpf_env > 0.0:
		_prowl_step_lpf_env = 0.0
		filters_dirty = true

	var prev_persp_env: float = _perspective_env
	_perspective_env = _step_env(_perspective_env, _perspective_target, delta, PERSPECTIVE_SHIFT_TAU_SEC, PERSPECTIVE_SHIFT_TAU_SEC)
	var persp_changed: bool = absf(_perspective_env - prev_persp_env) > 0.0002
	if persp_changed:
		filters_dirty = true
		_apply_perspective_spatial_scale()

	_overlook_swell_env = _step_env(_overlook_swell_env, _overlook_swell_target, delta, OVERLOOK_SWELL_ATTACK_TAU_SEC, OVERLOOK_SWELL_RELEASE_TAU_SEC)

	if filters_dirty:
		_apply_filter_envelopes()

	# 3. Ducking, pseudo-spectral 1-4 kHz sidechain & hit-stop vacuum envelopes
	if _combat_duck_timer > 0.0:
		_sustained_combat_sec += delta
		_combat_duck_timer = maxf(0.0, _combat_duck_timer - delta)
	elif _sustained_combat_sec >= 6.0:
		_sustained_combat_sec = 0.0
		if enabled and efforts_enabled and not _paused_muffled:
			var now_ms_br: int = Time.get_ticks_msec()
			if now_ms_br - _last_recover_breath_ms >= 12000:
				_last_recover_breath_ms = now_ms_br
				play_cue("breath_recover", Vector2.ZERO, {"spatial": false, "bus": &"Voice"})
	else:
		_sustained_combat_sec = 0.0
	if _voice_duck_timer > 0.0:
		_voice_duck_timer = maxf(0.0, _voice_duck_timer - delta)
	if _heavy_hit_duck_timer > 0.0:
		_heavy_hit_duck_timer = maxf(0.0, _heavy_hit_duck_timer - delta)
	if _telegraph_duck_timer > 0.0:
		_telegraph_duck_timer = maxf(0.0, _telegraph_duck_timer - delta)
	if _vacuum_hold_timer > 0.0:
		_vacuum_hold_timer = maxf(0.0, _vacuum_hold_timer - delta)
	if _spectral_duck_timer > 0.0:
		_spectral_duck_timer = maxf(0.0, _spectral_duck_timer - delta)

	_combat_env = _step_env(_combat_env, 1.0 if _combat_duck_timer > 0.0 else 0.0, delta, 0.14, 0.65)
	_voice_env = _step_env(_voice_env, 1.0 if _voice_duck_timer > 0.0 else 0.0, delta, 0.035, 0.28)
	_heavy_env = _step_env(_heavy_env, 1.0 if _heavy_hit_duck_timer > 0.0 else 0.0, delta, 0.015, 0.22)
	_telegraph_env = _step_env(_telegraph_env, 1.0 if _telegraph_duck_timer > 0.0 else 0.0, delta, 0.012, 0.18)
	_vacuum_env = _step_env(_vacuum_env, 1.0 if _vacuum_hold_timer > 0.0 else 0.0, delta, VACUUM_ATTACK_TAU_SEC, VACUUM_RELEASE_TAU_SEC)
	_fatigue_level = _step_env(_fatigue_level, 1.0 if _combat_env > 0.35 else 0.0, delta, FATIGUE_TAU_UP_SEC, FATIGUE_TAU_DOWN_SEC)
	var b4_db: float = SFX_EQ_BAND4_BASE_DB + FATIGUE_BAND4_MAX_CUT_DB * _fatigue_level
	var b5_db: float = SFX_EQ_BAND5_BASE_DB + FATIGUE_BAND5_MAX_CUT_DB * _fatigue_level
	if _sfx_eq != null and _sfx_eq.get_band_count() >= 6 and (absf(b4_db - _applied_fatigue_b4_db) >= 0.03 or absf(b5_db - _applied_fatigue_b5_db) >= 0.03):
		_applied_fatigue_b4_db = b4_db
		_applied_fatigue_b5_db = b5_db
		_sfx_eq.set_band_gain_db(4, b4_db)
		_sfx_eq.set_band_gain_db(5, b5_db)
	var spec_tgt: float = 1.0 if (_spectral_duck_timer > 0.0 or _telegraph_duck_timer > 0.0 or _voice_duck_timer > 0.0) else 0.0
	_spectral_env = _step_env(_spectral_env, spec_tgt, delta, 0.015, 0.18)
	var spec_db: float = -4.5 * _spectral_env
	if absf(spec_db - _applied_spec_db) >= 0.02:
		_applied_spec_db = spec_db
		if _music_eq != null:
			_music_eq.set_band_gain_db(3, spec_db) # 1000 Hz
			_music_eq.set_band_gain_db(4, spec_db) # 3200 Hz
		if _world_sfx_eq != null:
			_world_sfx_eq.set_band_gain_db(3, spec_db) # 1000 Hz
			_world_sfx_eq.set_band_gain_db(4, spec_db) # 3200 Hz

	_mach_duck_db = -6.0 * _combat_env + OVERLOOK_SWELL_BUS_DB * _overlook_swell_env
	_amb_duck_db = -4.5 * _combat_env - 3.5 * _voice_env - 2.5 * _vacuum_env + 1.5 * _door_spill_env - 1.2 * _perspective_env
	_music_duck_db = -2.5 * _voice_env - 1.8 * _telegraph_env + minf(-2.0 * _heavy_env, VACUUM_DUCK_DB * _vacuum_env)
	_world_duck_db = minf(VACUUM_DUCK_DB * _vacuum_env, -2.5 * _telegraph_env) - 2.5 * _voice_env
	_apply_bus_volumes(false)

	# 4. Smooth biome reverb, acoustic perspective & World_Far slapback delay morph
	var rev_dirty: bool = persp_changed or absf(_cur_rev_size - _target_rev_size) > 0.001 or absf(_cur_rev_damp - _target_rev_damp) > 0.001 or absf(_cur_rev_wet_scale - _target_rev_wet_scale) > 0.001
	if rev_dirty:
		var rt: float = minf(1.0, delta * 1.4)
		_cur_rev_size = lerpf(_cur_rev_size, _target_rev_size, rt)
		_cur_rev_damp = lerpf(_cur_rev_damp, _target_rev_damp, rt)
		_cur_rev_wet_scale = lerpf(_cur_rev_wet_scale, _target_rev_wet_scale, rt)
		if absf(_cur_rev_size - _target_rev_size) <= 0.001:
			_cur_rev_size = _target_rev_size
		if absf(_cur_rev_damp - _target_rev_damp) <= 0.001:
			_cur_rev_damp = _target_rev_damp
		if absf(_cur_rev_wet_scale - _target_rev_wet_scale) <= 0.001:
			_cur_rev_wet_scale = _target_rev_wet_scale
		var persp_wet_mult: float = lerpf(1.0, 0.68, _perspective_env)
		var persp_size_off: float = lerpf(0.0, -0.10, _perspective_env)
		for ri in range(_biome_reverbs.size()):
			var rev: AudioEffectReverb = _biome_reverbs[ri]
			rev.room_size = clampf(_cur_rev_size + persp_size_off, 0.08, 0.98)
			rev.damping = _cur_rev_damp
			if ri < _biome_reverb_base_wet.size():
				rev.wet = clampf(_biome_reverb_base_wet[ri] * _cur_rev_wet_scale * persp_wet_mult, 0.0, 1.0)
	if _world_far_delay != null and (absf(_cur_slap_t1 - _target_slap_t1) > 0.05 or absf(_cur_slap_t2 - _target_slap_t2) > 0.05):
		var st_m: float = minf(1.0, delta * 1.6)
		_cur_slap_t1 = lerpf(_cur_slap_t1, _target_slap_t1, st_m)
		_cur_slap_t2 = lerpf(_cur_slap_t2, _target_slap_t2, st_m)
		_world_far_delay.tap1_delay_ms = _cur_slap_t1
		_world_far_delay.tap2_delay_ms = _cur_slap_t2

	# 5. Dual-deck stereo ambience crossfade
	var inside: bool = is_inside_tree()
	for di in range(_amb_decks.size()):
		var deck: Dictionary = _amb_decks[di]
		var w_cur: float = float(deck["weight"])
		var w_tgt: float = 1.0 if (di == _active_amb_deck and ambience_enabled) else 0.0
		if absf(w_cur - w_tgt) > 0.002:
			w_cur = move_toward(w_cur, w_tgt, delta * _amb_xfade_rate)
			deck["weight"] = w_cur
			var pa: AudioStreamPlayer = deck["a"] as AudioStreamPlayer
			var pb: AudioStreamPlayer = deck["b"] as AudioStreamPlayer
			var has_b: bool = bool(deck["has_b"])
			if w_cur <= 0.002:
				if pa.playing:
					pa.stop()
				if pb.playing:
					pb.stop()
				pa.volume_db = -60.0
				pb.volume_db = -60.0
			else:
				var gain_lin: float = sqrt(clampf(w_cur, 0.0, 1.0))
				var base_db: float = linear_to_db(maxf(0.0008, gain_lin))
				pa.volume_db = base_db + (-2.0 if has_b else 0.0)
				pb.volume_db = base_db - 3.5
				if inside and pa.stream != null and not pa.playing:
					pa.play()
				if inside and has_b and pb.stream != null and not pb.playing:
					pb.play()

	# 6. Spatialized waterfall loop (strictly active for < WATERFALL_AUDIBLE_RADIUS_PX)
	if enabled and ambience_enabled and _waterfall_dist_px < WATERFALL_AUDIBLE_RADIUS_PX:
		var prox: float = clampf(1.0 - (_waterfall_dist_px / WATERFALL_AUDIBLE_RADIUS_PX), 0.0, 1.0)
		var wf_gain: float = lerpf(-26.0, -6.5, sqrt(prox))
		var use_spatial: bool = _waterfall_wpos.is_finite()
		upsert_loop(
			"_waterfall",
			"loop_waterfall",
			_waterfall_wpos if use_spatial else Vector2.ZERO,
			wf_gain,
			1.0,
			use_spatial,
			"Ambience"
		)
		waterfall_audible_active = true
	else:
		if waterfall_audible_active:
			stop_loop("_waterfall", 0.25)
			waterfall_audible_active = false

	# 7. Continuous pooled loop slots (stale timeout + smooth fade)
	for slot in _loop_slots:
		if str(slot["slot_id"]).is_empty():
			continue
		var lp2: AudioStreamPlayer2D = slot["p2d"] as AudioStreamPlayer2D
		var lp1: AudioStreamPlayer = slot["p1d"] as AudioStreamPlayer
		var is_sp: bool = bool(slot["spatial"])
		if not enabled:
			slot["stopping"] = true
			slot["active"] = false
			slot["target_db"] = -60.0
		elif bool(slot["active"]) and not bool(slot["stopping"]):
			var st_t: float = float(slot["stale_timer"]) + delta
			slot["stale_timer"] = st_t
			if st_t >= LOOP_STALE_TIMEOUT_SEC:
				slot["stopping"] = true
				slot["active"] = false
				slot["target_db"] = -60.0
				slot["fade_rate"] = 180.0
		var c_db: float = float(slot["current_db"])
		var t_db: float = float(slot["target_db"])
		if absf(c_db - t_db) > 0.05:
			c_db = move_toward(c_db, t_db, delta * float(slot["fade_rate"]))
			slot["current_db"] = c_db
			if is_sp:
				lp2.volume_db = c_db
			else:
				lp1.volume_db = c_db
		if bool(slot["stopping"]) and c_db <= -54.0:
			if lp2.playing:
				lp2.stop()
			if lp1.playing:
				lp1.stop()
			slot["slot_id"] = ""
			slot["loop_key"] = ""
			slot["active"] = false
			slot["stopping"] = false

	# 8. Low-HP beat-synced visceral heartbeat pulse
	if _heartbeat_cd > 0.0:
		_heartbeat_cd = maxf(0.0, _heartbeat_cd - delta)
	if enabled and _low_hp_blend > 0.05 and not _paused_muffled:
		var fire_hb: bool = false
		if music_director != null and music_director.has_method("get_beat_phase") and music_director.has_method("is_playing") and bool(music_director.call("is_playing")):
			var phase: float = float(music_director.call("get_beat_phase"))
			if _heartbeat_cd <= 0.0 and (phase < _prev_beat_phase or phase < 0.08):
				fire_hb = true
			_prev_beat_phase = phase
		elif _heartbeat_cd <= 0.0:
			fire_hb = true
		if fire_hb:
			_heartbeat_cd = maxf(0.58, lerpf(0.92, 0.58, _low_hp_blend))
			play_cue("heartbeat_low_hp", Vector2.ZERO, {
				"spatial": false,
				"gain_db": lerpf(-9.0, 0.0, _low_hp_blend),
				"intensity": _low_hp_blend,
				"force": true,
				"focus_exempt": true,
			})
			_lowhp_breath_beat_ctr += 1
			if _low_hp_blend >= 0.42 and efforts_enabled and (_lowhp_breath_beat_ctr % 3) == 0:
				play_cue("breath_lowhp", Vector2.ZERO, {
					"spatial": false,
					"bus": &"Voice",
					"focus_exempt": true,
				})

	# 9. Chapter-specific aperiodic 3D detail one-shots (out-of-combat only, 14-26s)
	if enabled and ambience_enabled and _combat_duck_timer <= 0.0 and _has_listener_wpos:
		_detail_timer -= delta
		if _detail_timer <= 0.0:
			_detail_timer = randf_range(14.0, 26.0)
			_play_aperiodic_biome_detail()

static func _step_env(cur: float, tgt: float, delta: float, attack_tau: float, release_tau: float) -> float:
	if absf(cur - tgt) <= 0.0005:
		return tgt
	var tau: float = attack_tau if tgt > cur else release_tau
	var alpha: float = 1.0 - exp(-delta / maxf(0.001, tau))
	var nxt: float = lerpf(cur, tgt, alpha)
	return tgt if absf(nxt - tgt) <= 0.0005 else nxt

func _set_bus_db_cached(bname: String, db: float, force: bool) -> void:
	var idx: int = int(_bus_idx.get(bname, -1))
	if idx < 0:
		return
	var prev: float = float(_applied_bus_db.get(bname, -9999.0))
	if force or absf(prev - db) >= 0.01:
		AudioServer.set_bus_volume_db(idx, db)
		_applied_bus_db[bname] = db

func _apply_bus_volumes(force: bool) -> void:
	_set_bus_db_cached("Master", master_volume_db, force)
	_set_bus_db_cached("Music", music_volume_db + MUSIC_BUS_TRIM_DB + _music_duck_db, force)
	_set_bus_db_cached("Ambience", ambience_volume_db + _amb_duck_db, force)
	_set_bus_db_cached("SFX", sfx_volume_db + SFX_BUS_TRIM_DB, force)
	_set_bus_db_cached("World_SFX", _world_duck_db, force)
	_set_bus_db_cached("World_Mid", _world_duck_db, force)
	_set_bus_db_cached("World_Far", _world_duck_db + OVERLOOK_SWELL_BUS_DB * _overlook_swell_env - 1.0 * _perspective_env, force)
	_set_bus_db_cached("World_Occ1", WORLD_OCC1_TRIM_DB + _world_duck_db + 2.0 * _door_spill_env, force)
	_set_bus_db_cached("World_Occ2", WORLD_OCC2_TRIM_DB + _world_duck_db + 3.5 * _door_spill_env, force)
	_set_bus_db_cached("Foley", 1.5 * _perspective_env - 2.0 * _voice_env, force)
	_set_bus_db_cached("Machinery", _mach_duck_db, force)
	_set_bus_db_cached("Hero_Combat", 1.0 * _perspective_env - 1.5 * _telegraph_env - 1.5 * _voice_env, force)
	_set_bus_db_cached("Tail_Reverb", -1.2 * _perspective_env, force)
	_set_bus_db_cached("Voice", voice_volume_db - 1.0 * _telegraph_env, force)
	_set_bus_db_cached("Telegraphs", -3.0 * _pause_blend, force)
	_set_bus_db_cached("UI", 0.0, force)

	if force:
		_sync_bus_mutes()

func _sync_bus_mutes() -> void:
	var m_i: int = int(_bus_idx.get("Master", -1))
	if m_i >= 0:
		AudioServer.set_bus_mute(m_i, master_volume_db <= BUS_MUTE_THRESHOLD_DB)
	var mus_i: int = int(_bus_idx.get("Music", -1))
	if mus_i >= 0:
		AudioServer.set_bus_mute(mus_i, (not music_enabled) or music_volume_db <= BUS_MUTE_THRESHOLD_DB)
	var amb_i: int = int(_bus_idx.get("Ambience", -1))
	if amb_i >= 0:
		AudioServer.set_bus_mute(amb_i, (not ambience_enabled) or ambience_volume_db <= BUS_MUTE_THRESHOLD_DB)
	var sfx_i: int = int(_bus_idx.get("SFX", -1))
	if sfx_i >= 0:
		AudioServer.set_bus_mute(sfx_i, (not enabled) or sfx_volume_db <= BUS_MUTE_THRESHOLD_DB)
	var v_i: int = int(_bus_idx.get("Voice", -1))
	if v_i >= 0:
		AudioServer.set_bus_mute(v_i, voice_volume_db <= BUS_MUTE_THRESHOLD_DB)

func _apply_filter_envelopes() -> void:
	if _sfx_lp != null:
		var f_sfx: float = lerpf(18000.0, 1180.0, _focus_blend)
		var p_sfx: float = lerpf(18000.0, 2200.0, _pause_blend)
		var hp_sfx: float = lerpf(18000.0, 4800.0, _low_hp_blend)
		var tw_sfx: float = lerpf(18000.0, _time_warp_target_lp, _time_warp_env)
		_sfx_lp.cutoff_hz = minf(minf(f_sfx, p_sfx), minf(hp_sfx, tw_sfx))
	if _sfx_reverb != null:
		_sfx_reverb.wet = lerpf(lerpf(0.04, 0.025, _perspective_env), 0.26, _focus_blend)
	if _amb_lp != null:
		var f_amb: float = lerpf(16000.0, 950.0, _focus_blend)
		var p_amb: float = lerpf(16000.0, 2000.0, _pause_blend)
		var tw_amb: float = lerpf(16000.0, _time_warp_target_lp, _time_warp_env)
		_amb_lp.cutoff_hz = minf(minf(f_amb, p_amb), tw_amb)
	if _music_lp != null:
		var f_mus: float = lerpf(18000.0, 920.0, _focus_blend)
		var p_mus: float = lerpf(18000.0, 1800.0, _pause_blend)
		var tw_mus: float = lerpf(18000.0, _time_warp_target_lp, _time_warp_env)
		_music_lp.cutoff_hz = minf(minf(f_mus, p_mus), tw_mus)
	if _occ1_lp != null:
		_occ1_lp.cutoff_hz = WORLD_OCC1_BASE_LPF_HZ + 4200.0 * _door_spill_env
	if _occ2_lp != null:
		_occ2_lp.cutoff_hz = WORLD_OCC2_BASE_LPF_HZ + 3800.0 * _door_spill_env
	if _foley_lp != null:
		_foley_lp.cutoff_hz = lerpf(18000.0, PROWL_STEP_LPF_HZ, _prowl_step_lpf_env)

func _apply_perspective_spatial_scale() -> void:
	if absf(_perspective_env - _applied_persp_spatial) < 0.005:
		return
	_applied_persp_spatial = _perspective_env
	var pan_str: float = lerpf(0.90, 1.15, _perspective_env)
	var max_dist: float = lerpf(1350.0, 1120.0, _perspective_env)
	for p2 in _players_2d:
		if p2 != null and is_instance_valid(p2):
			p2.panning_strength = pan_str
			p2.max_distance = max_dist
	for slot in _loop_slots:
		var lp2: AudioStreamPlayer2D = slot.get("p2d") as AudioStreamPlayer2D
		if lp2 != null and is_instance_valid(lp2):
			lp2.panning_strength = pan_str
			lp2.max_distance = max_dist

func _apply_time_warp_pitches() -> void:
	for i in range(_players.size()):
		if _p_warp_exempt[i] == 0 and _players[i].playing:
			_players[i].pitch_scale = clampf(_p_base_pitch[i] * _time_warp_pitch_scale, 0.45, 1.8)
	for j in range(_players_2d.size()):
		if _p2d_warp_exempt[j] == 0 and _players_2d[j].playing:
			_players_2d[j].pitch_scale = clampf(_p2d_base_pitch[j] * _time_warp_pitch_scale, 0.45, 1.8)

func _sync_music_focus() -> void:
	if music_director != null and music_director.has_method("set_focus_blend"):
		var combined: float = clampf(maxf(_focus_blend, _low_hp_blend * 0.65), 0.0, 1.0)
		music_director.call("set_focus_blend", combined)

func _play_aperiodic_biome_detail() -> void:
	var ch: int = clampi(_active_biome_chap, 1, 6)
	var raw_list: Array = BIOME_DETAIL_KEYS.get(ch, []) as Array
	_detail_scratch.clear()
	for k in raw_list:
		var ks: String = str(k)
		if _streams.has(ks):
			_detail_scratch.append(ks)
	if _detail_scratch.is_empty():
		for fb in ["amb_detail_creak_0", "amb_detail_creak_1", "amb_detail_coal"]:
			if _streams.has(fb):
				_detail_scratch.append(fb)
	if _detail_scratch.is_empty():
		return
	var pick_i: int = _pick_shuffle_bag("_biome_detail_%d" % ch, _detail_scratch.size())
	var dk: String = _detail_scratch[pick_i]
	var ang: float = randf() * TAU
	var off_pos: Vector2 = _listener_wpos + Vector2(cos(ang), sin(ang)) * randf_range(160.0, 360.0)
	var bus_name: StringName = _resolve_spatial_bus(&"Ambience", off_pos, false, -1, -1.0)
	_play_stream_spatial(_streams[dk] as AudioStream, dk, off_pos, -22.5, randf_range(0.88, 1.10), 14, bus_name, false, true)

# ------------------------------------------------------------------
# Listener Context, Ducking Triggers, Focus, Pause & Biome Control
# ------------------------------------------------------------------
func update_listener_context(
	listener_wpos: Vector2,
	waterfall_dist_px: float = 99999.0,
	in_combat: bool = false,
	threat_intensity: float = 0.0,
	is_apex: bool = false,
	waterfall_wpos: Vector2 = Vector2.INF,
	cam_yaw_deg: float = 0.0,
	acoustic_zone: String = ""
) -> void:
	_listener_wpos = listener_wpos
	_has_listener_wpos = true
	if _listener_2d != null and is_instance_valid(_listener_2d):
		if _listener_2d.global_position != listener_wpos:
			_listener_2d.global_position = listener_wpos
		var tgt_rot: float = -deg_to_rad(cam_yaw_deg)
		if absf(_listener_2d.global_rotation - tgt_rot) > 0.0001:
			_listener_2d.global_rotation = tgt_rot
	if acoustic_zone != _acoustic_zone:
		set_acoustic_zone(acoustic_zone)
	_waterfall_dist_px = waterfall_dist_px
	_waterfall_wpos = waterfall_wpos
	var inten: float = clampf(threat_intensity, 0.0, 1.0)
	if in_combat or is_apex:
		_combat_duck_timer = maxf(_combat_duck_timer, 1.8)
	_was_in_combat = in_combat

	if _boss_music_id == "kael":
		if absf(inten - _music_intensity) > 0.02:
			_music_intensity = inten
			if music_director != null and music_director.has_method("set_intensity"):
				music_director.call("set_intensity", _music_intensity)
	elif _music_state != "TITLE" and _music_state != "SILENT":
		var tgt_state: String = "EXPLORE"
		var tgt_inten: float = inten
		if is_apex:
			tgt_state = "APEX"
			tgt_inten = maxf(0.5, inten)
		elif in_combat:
			tgt_state = "COMBAT"
		elif inten >= 0.25:
			tgt_state = "TENSION"
		if tgt_state != _music_state:
			set_music_state(tgt_state, tgt_inten)
		elif absf(tgt_inten - _music_intensity) > 0.02:
			_music_intensity = tgt_inten
			if music_director != null and music_director.has_method("set_intensity"):
				music_director.call("set_intensity", _music_intensity)

func set_acoustic_zone(zone_name: String) -> void:
	var norm: String = zone_name.strip_edges().to_upper().replace(" ", "_")
	if not norm.is_empty() and not ACOUSTIC_ZONE_PRESETS.has(norm):
		norm = ""
	if norm == _acoustic_zone:
		return
	_acoustic_zone = norm
	if norm.is_empty():
		var ch_id: int = clampi(_active_biome_chap if _active_biome_chap >= 1 else 1, 1, 6)
		var preset: Dictionary = BIOME_REVERB_PRESETS.get(ch_id, BIOME_REVERB_PRESETS[1]) as Dictionary
		var slap: Dictionary = BIOME_SLAPBACK_PRESETS.get(ch_id, BIOME_SLAPBACK_PRESETS[1]) as Dictionary
		_target_rev_size = float(preset["size"])
		_target_rev_damp = float(preset["damp"])
		_target_rev_wet_scale = 1.0
		_target_slap_t1 = float(slap["t1"])
		_target_slap_t2 = float(slap["t2"])
		return
	var zp: Dictionary = ACOUSTIC_ZONE_PRESETS[norm] as Dictionary
	_target_rev_size = float(zp["size"])
	_target_rev_damp = float(zp["damp"])
	_target_rev_wet_scale = float(zp["wet_scale"])
	_target_slap_t1 = float(zp["t1"])
	_target_slap_t2 = float(zp["t2"])

func get_acoustic_zone() -> String:
	return _acoustic_zone

func get_listener_2d() -> AudioListener2D:
	return _listener_2d

func notify_combat_pulse() -> void:
	_combat_duck_timer = maxf(_combat_duck_timer, 2.2)

func notify_voice_pulse(duration_sec: float = 1.6) -> void:
	var d: float = maxf(0.1, duration_sec)
	_voice_duck_timer = maxf(_voice_duck_timer, d)
	_spectral_duck_timer = maxf(_spectral_duck_timer, maxf(0.20, d))

func notify_telegraph_pulse(duration_sec: float = 0.22) -> void:
	var d: float = maxf(0.08, duration_sec)
	_telegraph_duck_timer = maxf(_telegraph_duck_timer, d)
	_spectral_duck_timer = maxf(_spectral_duck_timer, maxf(0.20, d))

func notify_heavy_hit_pulse(duration_sec: float = 0.28) -> void:
	_heavy_hit_duck_timer = maxf(_heavy_hit_duck_timer, maxf(0.08, duration_sec))
	_fatigue_level = clampf(_fatigue_level + 0.012, 0.0, 1.0)

func get_acoustic_fatigue_level() -> float:
	return _fatigue_level

func get_fatigue_eq_cut_db() -> float:
	return FATIGUE_BAND4_MAX_CUT_DB * _fatigue_level

func trigger_hitstop_vacuum(duration_sec: float = 0.045) -> void:
	_vacuum_hold_timer = maxf(_vacuum_hold_timer, maxf(0.015, duration_sec))
	notify_combat_pulse()

func set_paused_muffle(paused: bool) -> void:
	_paused_muffled = paused

func set_occlusion_callable(fn: Callable) -> void:
	_occlusion_fn = fn

func set_focus_blend(blend: float) -> void:
	_focus_blend = clampf(blend, 0.0, 1.0)
	_apply_filter_envelopes()
	_sync_music_focus()

func set_low_hp_blend(blend: float) -> void:
	var clamped: float = clampf(blend, 0.0, 1.0)
	if absf(clamped - _low_hp_blend) <= 0.0005:
		return
	_low_hp_blend = clamped
	if _low_hp_blend <= 0.05:
		_heartbeat_cd = 0.0
	_apply_filter_envelopes()
	_sync_music_focus()

func trigger_time_warp(duration_sec: float = 0.55, target_lp_hz: float = 650.0) -> void:
	_time_warp_dur = maxf(0.12, duration_sec)
	_time_warp_t = 0.0
	_time_warp_target_lp = clampf(target_lp_hz, 220.0, 8000.0)
	_time_warp_active = true
	_apply_filter_envelopes()

func trigger_door_spill(world_pos: Vector2, opening: bool = true) -> void:
	if enabled:
		play_cue("door_spill_open" if opening else "door_spill_close", world_pos, {
			"spatial": world_pos != Vector2.ZERO,
		})
		if opening and world_pos != Vector2.ZERO:
			var dist_px: float = get_listener_distance(world_pos) if _has_listener_wpos else 0.0
			play_tail_preview("early", -1, -9.5 + compute_tail_dr_gain_db("early", dist_px))
	_door_spill_t = DOOR_SPILL_DURATION_SEC
	_door_spill_env = 1.0
	_apply_filter_envelopes()
	_apply_bus_volumes(false)

func set_camera_perspective_blend(action_view_01: float) -> void:
	_perspective_target = clampf(action_view_01, 0.0, 1.0)

func get_camera_perspective_blend() -> float:
	return _perspective_env

func set_overlook_swell(weight_01: float) -> void:
	_overlook_swell_target = clampf(weight_01, 0.0, 1.0)

func get_overlook_swell() -> float:
	return _overlook_swell_env

func set_prowl_quiet_mode(quiet_on: bool) -> void:
	_prowl_quiet_mode = quiet_on
	if not _prowl_quiet_mode:
		_prowl_step_lpf_timer = 0.0
		_prowl_step_lpf_env = 0.0
		_apply_filter_envelopes()

func is_prowl_quiet_mode() -> bool:
	return _prowl_quiet_mode

func set_music_state(state_name: String, intensity: float = 0.0) -> void:
	var st: String = state_name.strip_edges().to_upper()
	if st.is_empty():
		return
	if st == "TITLE" or st == "SILENT":
		_boss_music_id = ""
		if music_director != null and music_director.has_method("set_boss_mode"):
			music_director.call("set_boss_mode", "", 0)
	_music_state = st
	_music_intensity = clampf(intensity, 0.0, 1.0)
	if music_director != null and music_director.has_method("set_state"):
		music_director.call("set_state", _music_state, _music_intensity)

func set_boss_music(boss_id: String, phase: int = 1) -> void:
	var norm: String = boss_id.strip_edges().to_lower()
	if norm.is_empty():
		_boss_music_id = ""
		if music_director != null and music_director.has_method("set_boss_mode"):
			music_director.call("set_boss_mode", "", 0)
		if _music_state == "BOSS_KAEL":
			var fallback_st: String = "COMBAT" if _was_in_combat else ("TENSION" if _music_intensity >= 0.25 else "EXPLORE")
			set_music_state(fallback_st, _music_intensity)
		return
	if norm.find("kael") >= 0:
		norm = "kael"
	_boss_music_id = norm
	if music_director != null and music_director.has_method("set_boss_mode"):
		music_director.call("set_boss_mode", norm, maxi(1, phase))
	if norm == "kael":
		_music_state = "BOSS_KAEL"
	if phase >= 2:
		trigger_hitstop_vacuum(0.065)
		if music_director != null and music_director.has_method("trigger_combat_accent"):
			music_director.call("trigger_combat_accent", "BOSS_PHASE")

func set_biome_chapter(chapter: int) -> void:
	var ch_id: int = clampi(chapter, 1, 6)
	var preset: Dictionary = BIOME_REVERB_PRESETS.get(ch_id, BIOME_REVERB_PRESETS[1]) as Dictionary
	var slap: Dictionary = BIOME_SLAPBACK_PRESETS.get(ch_id, BIOME_SLAPBACK_PRESETS[1]) as Dictionary
	var first_init: bool = (_active_biome_chap < 0)
	_acoustic_zone = ""
	_target_rev_size = float(preset["size"])
	_target_rev_damp = float(preset["damp"])
	_target_rev_wet_scale = 1.0
	_target_slap_t1 = float(slap["t1"])
	_target_slap_t2 = float(slap["t2"])
	if first_init:
		_cur_rev_size = _target_rev_size
		_cur_rev_damp = _target_rev_damp
		_cur_rev_wet_scale = 1.0
		for ri in range(_biome_reverbs.size()):
			var rev: AudioEffectReverb = _biome_reverbs[ri]
			rev.room_size = _cur_rev_size
			rev.damping = _cur_rev_damp
			if ri < _biome_reverb_base_wet.size():
				rev.wet = _biome_reverb_base_wet[ri]
		_cur_slap_t1 = _target_slap_t1
		_cur_slap_t2 = _target_slap_t2
		if _world_far_delay != null:
			_world_far_delay.tap1_delay_ms = _cur_slap_t1
			_world_far_delay.tap2_delay_ms = _cur_slap_t2

	var cur_deck: Dictionary = _amb_decks[_active_amb_deck]
	var cur_a: AudioStreamPlayer = cur_deck["a"] as AudioStreamPlayer
	if _active_biome_chap == ch_id and cur_a != null and cur_a.stream != null:
		if ambience_enabled and is_inside_tree():
			if not cur_a.playing:
				cur_a.play()
			var cur_b: AudioStreamPlayer = cur_deck["b"] as AudioStreamPlayer
			if bool(cur_deck["has_b"]) and cur_b != null and cur_b.stream != null and not cur_b.playing:
				cur_b.play()
		return

	_active_biome_chap = ch_id
	if music_director != null and music_director.has_method("set_biome_chapter"):
		music_director.call("set_biome_chapter", ch_id)
	var pair: Dictionary = _load_biome_pair(ch_id)
	var st_a: AudioStream = pair.get("a", null) as AudioStream
	var st_b: AudioStream = pair.get("b", null) as AudioStream
	var next_idx: int = 0 if first_init else (1 - _active_amb_deck)
	var next_deck: Dictionary = _amb_decks[next_idx]
	var na: AudioStreamPlayer = next_deck["a"] as AudioStreamPlayer
	var nb: AudioStreamPlayer = next_deck["b"] as AudioStreamPlayer
	var has_b: bool = (st_b != null)
	na.stream = st_a
	nb.stream = st_b
	next_deck["has_b"] = has_b
	_active_amb_deck = next_idx
	_music_player = na
	_biome_layer_player = na

	if first_init or not is_inside_tree():
		var w0: float = 1.0 if ambience_enabled else 0.0
		next_deck["weight"] = w0
		na.volume_db = (-2.0 if has_b else 0.0) if ambience_enabled else -60.0
		nb.volume_db = -3.5 if ambience_enabled else -60.0
		if ambience_enabled and is_inside_tree():
			if st_a != null:
				na.play()
			if has_b:
				nb.play()
	else:
		next_deck["weight"] = 0.0
		na.volume_db = -60.0
		nb.volume_db = -60.0
		if ambience_enabled:
			if st_a != null:
				na.play()
			if has_b:
				nb.play()

func get_biome_layer_stream(chapter: int) -> AudioStream:
	set_biome_chapter(chapter)
	return _biome_layer_player.stream if _biome_layer_player != null else null

func get_music_stream() -> AudioStream:
	return _music_player.stream if _music_player != null else null

func get_listener_distance(world_pos: Vector2) -> float:
	if _has_listener_wpos:
		return _listener_wpos.distance_to(world_pos)
	var vp := get_viewport()
	if vp != null:
		var cam2d := vp.get_camera_2d()
		if cam2d != null:
			return cam2d.get_screen_center_position().distance_to(world_pos)
	return 0.0

func _resolve_spatial_bus(
	base_bus: StringName,
	world_pos: Vector2,
	occludable: bool,
	occlusion_override: int,
	distance_override: float,
	elev_delta: int = 0
) -> StringName:
	if base_bus != &"World_SFX" and base_bus != &"SFX":
		return _safe_bus(base_bus)
	var walls: int = occlusion_override
	if walls < 0 and occludable and _occlusion_fn.is_valid() and _has_listener_wpos:
		walls = int(_occlusion_fn.call(_listener_wpos, world_pos))
	if walls >= 2:
		return _safe_bus(&"World_Occ2")
	if walls == 1:
		return _safe_bus(&"World_Occ1")
	var dist: float = distance_override if distance_override >= 0.0 else (get_listener_distance(world_pos) if _has_listener_wpos else 0.0)
	if dist > 800.0:
		return _safe_bus(&"World_Far")
	if dist >= 360.0 or absi(elev_delta) >= 2:
		return _safe_bus(&"World_Mid")
	return _safe_bus(&"World_SFX")

# ------------------------------------------------------------------
# Settings, Toggles, Device & Persistence
# ------------------------------------------------------------------
func set_enabled(val: bool) -> void:
	enabled = val
	if not enabled:
		_sched.clear()
		for p in _players:
			if p != null and p.playing:
				p.stop()
		for i in range(_players_2d.size()):
			var p2: AudioStreamPlayer2D = _players_2d[i]
			if p2 != null and p2.playing:
				p2.stop()
			_p2d_is_machinery[i] = false
		for tp in _tail_players:
			if tp != null and tp.playing:
				tp.stop()
		stop_all_loops(0.0)
		waterfall_audible_active = false
		_fatigue_level = 0.0
		_applied_fatigue_b4_db = SFX_EQ_BAND4_BASE_DB
		_applied_fatigue_b5_db = SFX_EQ_BAND5_BASE_DB
		if _sfx_eq != null and _sfx_eq.get_band_count() >= 6:
			_sfx_eq.set_band_gain_db(4, SFX_EQ_BAND4_BASE_DB)
			_sfx_eq.set_band_gain_db(5, SFX_EQ_BAND5_BASE_DB)
		_sustained_combat_sec = 0.0
		_last_recover_breath_ms = -99999
		_lowhp_breath_beat_ctr = 0
		_prowl_step_lpf_timer = 0.0
		_prowl_step_lpf_env = 0.0
		_apply_filter_envelopes()
	_sync_bus_mutes()

func toggle_music() -> bool:
	music_enabled = not music_enabled
	if music_director != null and music_director.has_method("set_enabled"):
		music_director.call("set_enabled", music_enabled)
	_sync_bus_mutes()
	return music_enabled

func toggle_ambience() -> bool:
	set_ambience_enabled(not ambience_enabled)
	return ambience_enabled

func set_ambience_enabled(val: bool) -> void:
	ambience_enabled = val
	if not ambience_enabled:
		for deck in _amb_decks:
			var pa: AudioStreamPlayer = deck["a"] as AudioStreamPlayer
			var pb: AudioStreamPlayer = deck["b"] as AudioStreamPlayer
			if pa != null and pa.playing:
				pa.stop()
			if pb != null and pb.playing:
				pb.stop()
			deck["weight"] = 0.0
		stop_loop("_waterfall", 0.08)
		waterfall_audible_active = false
	elif is_inside_tree() and _active_amb_deck >= 0 and _active_amb_deck < _amb_decks.size():
		var deck: Dictionary = _amb_decks[_active_amb_deck]
		var pa: AudioStreamPlayer = deck["a"] as AudioStreamPlayer
		var pb: AudioStreamPlayer = deck["b"] as AudioStreamPlayer
		if pa != null and pa.stream != null and not pa.playing:
			pa.play()
		if bool(deck["has_b"]) and pb != null and pb.stream != null and not pb.playing:
			pb.play()
	_sync_bus_mutes()

func set_master_volume_db(db: float) -> void:
	master_volume_db = clampf(db, -80.0, 6.0)
	_apply_bus_volumes(true)

func set_sfx_volume_db(db: float) -> void:
	sfx_volume_db = clampf(db, -80.0, 6.0)
	_apply_bus_volumes(true)

func set_music_volume_db(db: float) -> void:
	music_volume_db = clampf(db, -80.0, 6.0)
	_apply_bus_volumes(true)

func set_ambience_volume_db(db: float) -> void:
	ambience_volume_db = clampf(db, -80.0, 6.0)
	_apply_bus_volumes(true)

func set_voice_volume_db(db: float) -> void:
	voice_volume_db = clampf(db, -80.0, 6.0)
	_apply_bus_volumes(true)

func set_efforts_enabled(val: bool) -> void:
	efforts_enabled = val

func set_dialogue_enabled(val: bool) -> void:
	dialogue_enabled = val

func set_dynamic_range(preset: String) -> void:
	var norm: String = preset.strip_edges().to_upper().replace(" ", "_")
	if norm == "NIGHT_MODE":
		norm = "NIGHT"
	if norm != "CINEMA" and norm != "STANDARD" and norm != "NIGHT":
		norm = "STANDARD"
	dynamic_range_preset = norm
	if _master_comp == null:
		return
	match norm:
		"CINEMA":
			_master_comp.threshold = -10.0
			_master_comp.ratio = 1.8
			_master_comp.gain = 0.0
		"NIGHT":
			_master_comp.threshold = -22.0
			_master_comp.ratio = 4.5
			_master_comp.gain = 3.5
		_:
			_master_comp.threshold = -14.0
			_master_comp.ratio = 2.5
			_master_comp.gain = 0.0

func set_mono_downmix(val: bool) -> void:
	mono_downmix = val
	if _master_stereo != null:
		_master_stereo.pan_pullout = 0.0 if mono_downmix else 1.0
		_master_stereo.surround = 0.0
		_master_stereo.time_pullout_ms = 0.0

func set_glint_boost(val: bool) -> void:
	glint_boost_enabled = val

func set_emblems_enabled(on: bool) -> void:
	emblems_enabled = on

func set_beat_sync_machinery(on: bool) -> void:
	beat_sync_machinery = on

func save_settings() -> bool:
	var payload: Dictionary = {
		"enabled": enabled,
		"music_enabled": music_enabled,
		"ambience_enabled": ambience_enabled,
		"efforts_enabled": efforts_enabled,
		"dialogue_enabled": dialogue_enabled,
		"master_volume_db": master_volume_db,
		"sfx_volume_db": sfx_volume_db,
		"music_volume_db": music_volume_db,
		"ambience_volume_db": ambience_volume_db,
		"voice_volume_db": voice_volume_db,
		"dynamic_range_preset": dynamic_range_preset,
		"mono_downmix": mono_downmix,
		"glint_boost_enabled": glint_boost_enabled,
		"emblems_enabled": emblems_enabled,
		"beat_sync_machinery": beat_sync_machinery,
		"output_device": get_output_device(),
	}
	return SaveManagerScript.save_audio_settings(payload)

func load_settings() -> bool:
	var data: Dictionary = SaveManagerScript.load_audio_settings()
	if data.is_empty():
		return false
	if data.has("master_volume_db"):
		set_master_volume_db(float(data["master_volume_db"]))
	if data.has("sfx_volume_db"):
		set_sfx_volume_db(float(data["sfx_volume_db"]))
	if data.has("music_volume_db"):
		set_music_volume_db(float(data["music_volume_db"]))
	if data.has("ambience_volume_db"):
		set_ambience_volume_db(float(data["ambience_volume_db"]))
	if data.has("voice_volume_db"):
		set_voice_volume_db(float(data["voice_volume_db"]))
	if data.has("enabled"):
		set_enabled(bool(data["enabled"]))
	if data.has("music_enabled"):
		music_enabled = bool(data["music_enabled"])
		if music_director != null and music_director.has_method("set_enabled"):
			music_director.call("set_enabled", music_enabled)
		_sync_bus_mutes()
	if data.has("ambience_enabled"):
		set_ambience_enabled(bool(data["ambience_enabled"]))
	if data.has("efforts_enabled"):
		set_efforts_enabled(bool(data["efforts_enabled"]))
	if data.has("dialogue_enabled"):
		set_dialogue_enabled(bool(data["dialogue_enabled"]))
	if data.has("dynamic_range_preset"):
		set_dynamic_range(str(data["dynamic_range_preset"]))
	if data.has("mono_downmix"):
		set_mono_downmix(bool(data["mono_downmix"]))
	if data.has("glint_boost_enabled"):
		set_glint_boost(bool(data["glint_boost_enabled"]))
	if data.has("emblems_enabled"):
		set_emblems_enabled(bool(data["emblems_enabled"]))
	if data.has("beat_sync_machinery"):
		set_beat_sync_machinery(bool(data["beat_sync_machinery"]))
	if data.has("output_device"):
		set_output_device(str(data["output_device"]))
	return true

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

# ------------------------------------------------------------------
# Continuous Pooled Loops (8 Slots)
# ------------------------------------------------------------------
func upsert_loop(
	slot_id: String,
	loop_key: String,
	world_pos: Vector2,
	gain_db: float = -12.0,
	pitch: float = 1.0,
	spatial: bool = true,
	bus_name: String = "Ambience"
) -> void:
	if not enabled or slot_id.is_empty() or loop_key.is_empty():
		return
	var st: AudioStream = _get_or_load_loop(loop_key)
	if st == null:
		return
	var slot_idx: int = -1
	var free_idx: int = -1
	var steal_idx: int = -1
	var steal_stopping: bool = false
	var steal_db: float = 999.0
	var steal_ms: int = 9223372036854775807

	for i in range(_loop_slots.size()):
		var s: Dictionary = _loop_slots[i]
		var sid: String = str(s["slot_id"])
		if sid == slot_id:
			slot_idx = i
			break
		if sid.is_empty() and free_idx < 0:
			free_idx = i
		else:
			var is_stop: bool = bool(s["stopping"])
			var s_db: float = float(s["current_db"])
			var s_ms: int = int(s["start_ms"])
			if steal_idx < 0 \
				or (is_stop and not steal_stopping) \
				or (is_stop == steal_stopping and s_db < steal_db) \
				or (is_stop == steal_stopping and is_equal_approx(s_db, steal_db) and s_ms < steal_ms):
				steal_idx = i
				steal_stopping = is_stop
				steal_db = s_db
				steal_ms = s_ms

	var is_new: bool = false
	if slot_idx < 0:
		if free_idx >= 0:
			slot_idx = free_idx
		elif steal_idx >= 0:
			slot_idx = steal_idx
			if not steal_stopping:
				voice_steal_count += 1
		else:
			return
		is_new = true

	var slot: Dictionary = _loop_slots[slot_idx]
	var lp2: AudioStreamPlayer2D = slot["p2d"] as AudioStreamPlayer2D
	var lp1: AudioStreamPlayer = slot["p1d"] as AudioStreamPlayer
	var base_bus: StringName = StringName(bus_name)
	var routed_bus: StringName = _resolve_spatial_bus(base_bus, world_pos, true, -1, -1.0) if spatial else _safe_bus(base_bus)
	var prev_key: String = str(slot["loop_key"])
	var prev_sp: bool = bool(slot["spatial"])
	var clamped_pitch: float = clampf(pitch, 0.5, 2.0)

	slot["slot_id"] = slot_id
	slot["loop_key"] = loop_key
	slot["spatial"] = spatial
	slot["active"] = true
	slot["stopping"] = false
	slot["target_db"] = clampf(gain_db, -54.0, 0.0)
	slot["pitch"] = clamped_pitch
	slot["bus"] = routed_bus
	slot["world_pos"] = world_pos
	slot["stale_timer"] = 0.0
	slot["fade_rate"] = 180.0
	if is_new:
		slot["start_ms"] = Time.get_ticks_msec()
		slot["current_db"] = -42.0

	if spatial:
		if lp1.playing:
			lp1.stop()
		lp2.bus = routed_bus
		lp2.global_position = world_pos
		lp2.pitch_scale = clamped_pitch
		if is_new or prev_key != loop_key or not prev_sp:
			lp2.stream = st
			lp2.volume_db = float(slot["current_db"])
		if is_inside_tree() and not lp2.playing:
			lp2.play()
	else:
		if lp2.playing:
			lp2.stop()
		lp1.bus = routed_bus
		lp1.pitch_scale = clamped_pitch
		if is_new or prev_key != loop_key or prev_sp:
			lp1.stream = st
			lp1.volume_db = float(slot["current_db"])
		if is_inside_tree() and not lp1.playing:
			lp1.play()

func stop_loop(slot_id: String, fade_sec: float = 0.18) -> void:
	for slot in _loop_slots:
		if str(slot["slot_id"]) != slot_id:
			continue
		if fade_sec <= 0.01:
			var lp2: AudioStreamPlayer2D = slot["p2d"] as AudioStreamPlayer2D
			var lp1: AudioStreamPlayer = slot["p1d"] as AudioStreamPlayer
			if lp2.playing:
				lp2.stop()
			if lp1.playing:
				lp1.stop()
			slot["slot_id"] = ""
			slot["loop_key"] = ""
			slot["active"] = false
			slot["stopping"] = false
			slot["current_db"] = -60.0
		else:
			slot["stopping"] = true
			slot["active"] = false
			slot["target_db"] = -60.0
			slot["fade_rate"] = maxf(60.0, 56.0 / fade_sec)
		return

func stop_all_loops(fade_sec: float = 0.12) -> void:
	for slot in _loop_slots:
		var sid: String = str(slot["slot_id"])
		if not sid.is_empty():
			stop_loop(sid, fade_sec)

# ------------------------------------------------------------------
# Smart Priority Voice Stealing & Shuffle-Bag Round-Robin
# ------------------------------------------------------------------
func _pick_player_index(priority: int) -> int:
	for i in range(_players.size()):
		if not _players[i].playing:
			return i
	var best_i: int = -1
	var best_prio: int = 999
	var best_db: float = 999.0
	var best_ms: int = 9223372036854775807
	for i in range(_players.size()):
		var pr: int = _p_prio[i]
		var db: float = _p_last_db[i]
		var ms: int = _p_start_ms[i]
		if best_i < 0 \
			or pr < best_prio \
			or (pr == best_prio and db < best_db) \
			or (pr == best_prio and is_equal_approx(db, best_db) and ms < best_ms):
			best_i = i
			best_prio = pr
			best_db = db
			best_ms = ms
	if best_i < 0 or best_prio > priority:
		return -1
	voice_steal_count += 1
	return best_i

func _pick_player_2d_index(priority: int) -> int:
	for i in range(_players_2d.size()):
		if not _players_2d[i].playing:
			_p2d_is_machinery[i] = false
			return i
	var best_i: int = -1
	var best_prio: int = 999
	var best_db: float = 999.0
	var best_ms: int = 9223372036854775807
	for i in range(_players_2d.size()):
		var pr: int = _p2d_prio[i]
		var db: float = _p2d_last_db[i]
		var ms: int = _p2d_start_ms[i]
		if best_i < 0 \
			or pr < best_prio \
			or (pr == best_prio and db < best_db) \
			or (pr == best_prio and is_equal_approx(db, best_db) and ms < best_ms):
			best_i = i
			best_prio = pr
			best_db = db
			best_ms = ms
	if best_i < 0 or best_prio > priority:
		return -1
	voice_steal_count += 1
	return best_i

func _count_cue_instances(cue_id: String) -> int:
	var cnt: int = 0
	for i in range(_players.size()):
		if _p_is_primary[i] == 1 and _players[i].playing and _p_cue_id[i] == cue_id:
			cnt += 1
	for j in range(_players_2d.size()):
		if _p2d_is_primary[j] == 1 and _players_2d[j].playing and _p2d_cue_id[j] == cue_id:
			cnt += 1
	return cnt

func _evict_oldest_cue_instance(cue_id: String) -> void:
	var best_is_2d: bool = false
	var best_i: int = -1
	var best_ms: int = 9223372036854775807
	for i in range(_players.size()):
		if _p_is_primary[i] == 1 and _players[i].playing and _p_cue_id[i] == cue_id:
			if _p_start_ms[i] < best_ms:
				best_ms = _p_start_ms[i]
				best_i = i
				best_is_2d = false
	for j in range(_players_2d.size()):
		if _p2d_is_primary[j] == 1 and _players_2d[j].playing and _p2d_cue_id[j] == cue_id:
			if _p2d_start_ms[j] < best_ms:
				best_ms = _p2d_start_ms[j]
				best_i = j
				best_is_2d = true
	if best_i >= 0:
		if best_is_2d:
			_players_2d[best_i].stop()
			_p2d_is_machinery[best_i] = false
		else:
			_players[best_i].stop()
		voice_steal_count += 1

func _pick_shuffle_bag(group: String, count: int) -> int:
	if count <= 1:
		return 0
	var bag: Array = _shuffle_bags.get(group, []) as Array
	var recent: Array = _recent_variants.get(group, []) as Array
	# Guard against pool size changes
	var needs_refill: bool = bag.is_empty()
	if not needs_refill:
		for v in bag:
			if int(v) >= count:
				needs_refill = true
				break
	if needs_refill:
		bag = []
		for i in range(count):
			bag.append(i)
		for i in range(count - 1, 0, -1):
			var j: int = randi() % (i + 1)
			var tmp: int = int(bag[i])
			bag[i] = bag[j]
			bag[j] = tmp
		_shuffle_bags[group] = bag

	var avoid_n: int = 2 if count >= 4 else 1
	var last_pos: int = bag.size() - 1
	var chosen_pos: int = last_pos
	for k in range(last_pos, -1, -1):
		var cand: int = int(bag[k])
		var blocked: bool = false
		var r_start: int = maxi(0, recent.size() - avoid_n)
		for r in range(r_start, recent.size()):
			if int(recent[r]) == cand:
				blocked = true
				break
		if not blocked:
			chosen_pos = k
			break
	if chosen_pos != last_pos:
		var swap_v: int = int(bag[last_pos])
		bag[last_pos] = bag[chosen_pos]
		bag[chosen_pos] = swap_v
	var picked: int = int(bag.pop_back())
	recent.append(picked)
	if recent.size() > 2:
		recent.pop_front()
	_recent_variants[group] = recent
	return picked

func _pick_round_robin(group: String, options: Array) -> String:
	if options.is_empty():
		return group
	var avail: Array[String] = []
	for o in options:
		var ks: String = str(o)
		if _streams.has(ks):
			avail.append(ks)
	if avail.is_empty():
		return str(options[0])
	if avail.size() == 1:
		return avail[0]
	return avail[_pick_shuffle_bag(group, avail.size())]

func _play_stream_non_spatial(
	stream: AudioStream,
	cue_id: String,
	final_db: float,
	final_pitch: float,
	priority: int,
	bus_name: StringName,
	is_primary: bool
) -> bool:
	if _players.is_empty() or stream == null:
		return false
	var idx: int = _pick_player_index(priority)
	if idx < 0:
		return false
	var p: AudioStreamPlayer = _players[idx]
	var safe_b: StringName = _safe_bus(bus_name)
	var warp_ex: bool = (safe_b == &"UI" or safe_b == &"Telegraphs" or cue_id == "heartbeat_low_hp" or cue_id.begins_with("stinger_"))
	p.bus = safe_b
	p.stream = stream
	p.volume_db = final_db
	p.pitch_scale = final_pitch if warp_ex else clampf(final_pitch * _time_warp_pitch_scale, 0.45, 1.8)
	p.play()
	_p_prio[idx] = priority
	_p_start_ms[idx] = Time.get_ticks_msec()
	_p_last_db[idx] = final_db
	_p_base_pitch[idx] = final_pitch
	_p_warp_exempt[idx] = 1 if warp_ex else 0
	_p_cue_id[idx] = cue_id
	_p_is_primary[idx] = 1 if is_primary else 0
	return true

func _play_stream_spatial(
	stream: AudioStream,
	cue_id: String,
	world_pos: Vector2,
	final_db: float,
	final_pitch: float,
	priority: int,
	bus_name: StringName,
	is_machinery: bool,
	is_primary: bool,
	skip_mach_count: bool = false
) -> bool:
	if _players_2d.is_empty() or stream == null:
		return false
	var idx: int = _pick_player_2d_index(priority)
	if idx < 0:
		return false
	var p2: AudioStreamPlayer2D = _players_2d[idx]
	var safe_b: StringName = _safe_bus(bus_name)
	var warp_ex: bool = (safe_b == &"UI" or safe_b == &"Telegraphs")
	p2.bus = safe_b
	p2.global_position = world_pos
	p2.stream = stream
	p2.volume_db = final_db
	p2.pitch_scale = final_pitch if warp_ex else clampf(final_pitch * _time_warp_pitch_scale, 0.45, 1.8)
	p2.play()
	_p2d_prio[idx] = priority
	_p2d_start_ms[idx] = Time.get_ticks_msec()
	_p2d_last_db[idx] = final_db
	_p2d_base_pitch[idx] = final_pitch
	_p2d_warp_exempt[idx] = 1 if warp_ex else 0
	_p2d_is_machinery[idx] = is_machinery
	_p2d_cue_id[idx] = cue_id
	_p2d_is_primary[idx] = 1 if is_primary else 0
	if is_machinery:
		if not skip_mach_count:
			machinery_played_count += 1
		max_concurrent_machinery_observed = maxi(max_concurrent_machinery_observed, active_machinery_voice_count())
	return true

func _fire_scheduled_layer(item: Dictionary) -> void:
	if not enabled:
		return
	if bool(item.get("is_tail", false)):
		play_tail_preview(str(item.get("tail_fam", "")), -1, float(item.get("db", 0.0)))
		return
	var st: AudioStream = item["stream"] as AudioStream
	var cid: String = str(item["cue_id"])
	var fdb: float = float(item["db"])
	var fp: float = float(item["pitch"])
	var prio: int = int(item["prio"])
	var bname: StringName = item["bus"] as StringName
	var is_prim: bool = bool(item["is_primary"])
	if bool(item["spatial"]):
		_play_stream_spatial(st, cid, item["pos"] as Vector2, fdb, fp, prio, bname, bool(item["is_mach"]), is_prim, bool(item.get("mach_counted", false)))
	else:
		_play_stream_non_spatial(st, cid, fdb, fp, prio, bname, is_prim)

func _should_throttle(logical_key: String, now_ms: int, cd_override: int = -1) -> bool:
	var cd: int = cd_override if cd_override >= 0 else get_cooldown_ms(logical_key)
	if cd <= 0:
		_last_play_ms[logical_key] = now_ms
		return false
	var prev: int = int(_last_play_ms.get(logical_key, -99999))
	if now_ms - prev < cd:
		return true
	_last_play_ms[logical_key] = now_ms
	return false

func _compute_pitch(key: String, p_lo: float, p_hi: float, pitch_mult: float, focus_exempt: bool = false) -> float:
	var exempt: bool = focus_exempt or NON_FOCUS_PITCH_KEYS.has(key)
	var focus_scale: float = 1.0 if exempt else lerpf(1.0, 0.78, _focus_blend)
	var base_p: float = p_lo if is_equal_approx(p_lo, p_hi) else randf_range(p_lo, p_hi)
	return clampf(base_p * pitch_mult * focus_scale, 0.55, 1.65)

func _pick_layer_stream(group_key: String, layer: Dictionary) -> AudioStream:
	var variants: Array = layer.get("variants", []) as Array
	if not variants.is_empty():
		var chosen: String = _pick_round_robin(group_key, variants)
		if _streams.has(chosen):
			return _streams[chosen] as AudioStream
	var fallbacks: Array = layer.get("fallback_variants", []) as Array
	if not fallbacks.is_empty():
		var fb_chosen: String = _pick_round_robin(group_key + "_fb", fallbacks)
		if _streams.has(fb_chosen):
			return _streams[fb_chosen] as AudioStream
	return null

func _trigger_bus_pulses(bus_name: StringName, cue_id: String, intensity: float) -> void:
	if bus_name == &"Telegraphs":
		notify_telegraph_pulse(0.22)
	elif bus_name == &"Voice":
		notify_voice_pulse(0.45)
	if COMBAT_PULSE_KEYS.has(cue_id) or (bus_name == &"Hero_Combat" and cue_id != "heartbeat" and cue_id != "heartbeat_low_hp" and cue_id != "combo_early_miss" and cue_id != "dash_whip"):
		notify_combat_pulse()
		if bus_name == &"Hero_Combat" and intensity >= 0.78 and cue_id != "heartbeat" and cue_id != "heartbeat_low_hp" and cue_id != "combo_early_miss" and cue_id != "dash_whip":
			notify_heavy_hit_pulse(0.26)

static func _elev_pitch_mult(elev_delta: int) -> float:
	if elev_delta == 0:
		return 1.0
	return 1.0 + clampf(float(elev_delta) * 0.025, -0.06, 0.06)

static func compute_tail_dr_gain_db(family: String, dist_px: float) -> float:
	var d: float = maxf(0.0, dist_px)
	var d_norm: float = clampf(d / 1200.0, 0.0, 1.0)
	if family == "early":
		return -5.5 * d_norm * d_norm
	var prox_dry: float = -2.2 * (1.0 - clampf(d / 260.0, 0.0, 1.0))
	var bloom: float = 1.2 * sin(PI * d_norm)
	return prox_dry + bloom - 1.8 * d_norm

static func compute_tail_predelay_ms(family: String, dist_px: float) -> float:
	if family == "early":
		return 0.0
	return lerpf(18.0, 2.0, clampf(maxf(0.0, dist_px) / 900.0, 0.0, 1.0))

func _trigger_cue_tail(cue_id: String, is_spatial: bool, world_pos: Vector2, gain_offset_db: float = 0.0) -> void:
	var cue: AudioCueScript = _cues.get(cue_id, null) as AudioCueScript
	if cue == null or cue.tail_family.is_empty():
		return
	var fam: String = cue.tail_family
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - int(_last_tail_ms.get(fam, -99999)) < 65:
		return
	var dist_px: float = get_listener_distance(world_pos) if (is_spatial and _has_listener_wpos) else 0.0
	var dist_att: float = compute_tail_dr_gain_db(fam, dist_px)
	var pre_ms: float = compute_tail_predelay_ms(fam, dist_px)
	if pre_ms >= 3.0 and _sched.size() < MAX_SCHEDULED_LAYERS:
		_sched.append({
			"delay_s": pre_ms * 0.001,
			"is_tail": true,
			"tail_fam": fam,
			"db": cue.tail_gain_db + gain_offset_db + dist_att,
			"stream": null,
			"cue_id": "",
			"pitch": 1.0,
			"prio": 0,
			"bus": &"Tail_Reverb",
			"spatial": false,
			"pos": Vector2.ZERO,
			"is_mach": false,
			"is_primary": false,
		})
		_last_tail_ms[fam] = now_ms
	elif play_tail_preview(fam, -1, cue.tail_gain_db + gain_offset_db + dist_att):
		_last_tail_ms[fam] = now_ms

# ------------------------------------------------------------------
# Core Cue Playback & High-Level AAA Helpers (Contract Section 5)
# ------------------------------------------------------------------
func play_cue(cue_id: String, world_pos: Vector2 = Vector2.ZERO, opts: Dictionary = {}) -> bool:
	if not enabled or cue_id.is_empty():
		return false
	if cue_id.begins_with("stinger_"):
		return play_stinger(cue_id, float(opts.get("vol_db", opts.get("gain_db", 0.0))))

	var cue: AudioCueScript = _cues.get(cue_id, null) as AudioCueScript
	if cue == null:
		var use_sp_fb: bool = bool(opts.get("spatial", world_pos != Vector2.ZERO))
		var v_fb: float = float(opts.get("vol_db", opts.get("gain_db", -6.5)))
		var p_fb: float = float(opts.get("pitch_mult", opts.get("pitch", 1.0)))
		var f_fb: bool = bool(opts.get("force", false))
		return play_at(cue_id, world_pos, v_fb, p_fb, f_fb, opts) if use_sp_fb else play(cue_id, v_fb, p_fb, f_fb)

	var force: bool = bool(opts.get("force", false))
	var prio: int = clampi(int(opts.get("priority", cue.priority)), 0, 100)
	var default_sp: bool = cue.spatial_default and (world_pos != Vector2.ZERO or _has_listener_wpos)
	var is_spatial: bool = bool(opts.get("spatial", default_sp))
	var dist_override: float = float(opts.get("distance_override_px", -1.0))
	var occ_override: int = int(opts.get("occlusion_walls", -1))
	var elev_delta: int = int(opts.get("elev_delta", 0))

	if is_spatial and cue.cull_radius_px > 0.0 and not force and prio < 90:
		var dist: float = dist_override if dist_override >= 0.0 else (get_listener_distance(world_pos) if _has_listener_wpos else 0.0)
		if (_has_listener_wpos or dist_override >= 0.0) and dist > cue.cull_radius_px:
			return false

	var now_ms: int = Time.get_ticks_msec()
	if force:
		_last_play_ms[cue_id] = now_ms
	elif _should_throttle(cue_id, now_ms, cue.cooldown_ms):
		return false

	if cue.max_instances > 0:
		var active_inst: int = _count_cue_instances(cue_id)
		if active_inst >= cue.max_instances:
			if force:
				_evict_oldest_cue_instance(cue_id)
			else:
				return false

	var intensity: float = clampf(float(opts.get("intensity", 0.5)), 0.0, 1.0)
	var gain_off: float = float(opts.get("gain_db", opts.get("vol_db", 0.0)))
	var pitch_mult: float = float(opts.get("pitch_mult", opts.get("pitch", 1.0)))
	var occludable: bool = bool(opts.get("occludable", cue.occludable))
	var is_mach: bool = bool(opts.get("is_machinery", cue.bus == &"Machinery"))
	var base_bus: StringName = StringName(str(opts.get("bus", cue.bus)))
	var opt_exempt: bool = bool(opts.get("focus_exempt", false))
	var pre_impact_delay_ms: float = maxf(0.0, float(opts.get("pre_impact_delay_ms", 0.0)))

	var any_fired: bool = false
	var primary_assigned: bool = false

	for li in range(cue.layers.size()):
		var layer: Dictionary = cue.layers[li]
		if intensity < float(layer.get("min_intensity", 0.0)):
			continue
		var st: AudioStream = _pick_layer_stream("%s_L%d" % [cue_id, li], layer)
		if st == null:
			continue
		var l_bus: StringName = layer.get("bus_override", &"") as StringName
		var chosen_base_bus: StringName = l_bus if not String(l_bus).is_empty() else base_bus
		var routed_bus: StringName = _resolve_spatial_bus(chosen_base_bus, world_pos, occludable, occ_override, dist_override, elev_delta) if is_spatial else _safe_bus(chosen_base_bus)
		var l_exempt: bool = opt_exempt or bool(layer.get("focus_exempt", false)) or chosen_base_bus == &"UI" or chosen_base_bus == &"Telegraphs"
		var jit: float = float(layer.get("jitter_db", 0.0))
		var jit_val: float = randf_range(-jit, jit * 0.75) if jit > 0.001 else 0.0
		var l_db: float = clampf(
			float(layer.get("gain_db", -6.0)) + float(layer.get("rtpc_gain_db", 0.0)) * intensity + gain_off + jit_val,
			-42.0,
			0.0
		)
		var p_lo: float = float(layer.get("pitch_lo", 1.0))
		var p_hi: float = float(layer.get("pitch_hi", 1.0))
		var rtpc_p: float = 1.0 + float(layer.get("rtpc_pitch", 0.0)) * intensity
		var l_pitch: float = _compute_pitch(cue_id, p_lo, p_hi, pitch_mult * rtpc_p * _elev_pitch_mult(elev_delta), l_exempt)
		var delay_ms: float = float(layer.get("delay_ms", 0.0)) + pre_impact_delay_ms
		var is_prim: bool = not primary_assigned
		if is_prim:
			primary_assigned = true

		if delay_ms > 0.5 and _sched.size() < MAX_SCHEDULED_LAYERS:
			_sched.append({
				"delay_s": delay_ms * 0.001,
				"stream": st,
				"cue_id": cue_id,
				"db": l_db,
				"pitch": l_pitch,
				"prio": prio,
				"bus": routed_bus,
				"spatial": is_spatial,
				"pos": world_pos,
				"is_mach": is_mach,
				"is_primary": is_prim,
			})
			any_fired = true
		else:
			var ok: bool = _play_stream_spatial(st, cue_id, world_pos, l_db, l_pitch, prio, routed_bus, is_mach, is_prim) if is_spatial else _play_stream_non_spatial(st, cue_id, l_db, l_pitch, prio, routed_bus, is_prim)
			any_fired = any_fired or ok

	if any_fired:
		last_played_key = cue_id
		_trigger_bus_pulses(base_bus, cue_id, intensity)
		_trigger_cue_tail(cue_id, is_spatial, world_pos, minf(0.0, gain_off))
	return any_fired

static func _norm_weapon_cat(weapon_cat: String) -> String:
	var w: String = weapon_cat.strip_edges().to_upper()
	match w:
		"DIRK", "DAGGER", "BLADE", "TWIN_DIRKS": return "dirk"
		"BELLOWS": return "bellows"
		"STAFF", "POLEARM", "SPEAR": return "staff"
		"MAUL", "AXE_MACE", "HAMMER", "MACE": return "maul"
	if w.find("DAGGER") >= 0 or w.find("DIRK") >= 0:
		return "dirk"
	if w.find("BELLOW") >= 0:
		return "bellows"
	if w.find("STAFF") >= 0 or w.find("POLE") >= 0 or w.find("SPEAR") >= 0:
		return "staff"
	return "maul"

static func _norm_material(material: String) -> String:
	var m: String = material.strip_edges().to_upper()
	match m:
		"ARMOR", "ARMOR_PLATE", "PLATE", "METAL": return "armor"
		"WOOD", "WOOD_SHIELD", "TIMBER": return "wood"
		"STONE", "ROCK", "GRANITE": return "stone"
		"IRON", "STEEL": return "iron"
		"ICE", "GLASS_ICE", "GLASS", "CRYSTAL": return "ice"
	return "flesh"

static func _norm_surface(surface: String) -> String:
	var s: String = surface.strip_edges().to_upper()
	match s:
		"METAL", "METAL_DECK", "IRON": return "metal"
		"GRATE", "FLOOR_GRATE", "SLAG_GRATE": return "grate"
		"WOOD", "TIMBER", "PLANK": return "wood"
		"ICE", "FROST": return "ice"
		"WATER", "WET", "WATER_WADE": return "water"
		"OIL", "OIL_SQUELCH": return "oil"
		"STEAM", "STEAM_VENT", "QUENCH": return "steam"
		"SCORCHED", "ASH", "EMBER", "BURNING", "CHARRED": return "scorched"
		"RUBBLE", "GRAVEL": return "rubble"
	return "stone"

static func _norm_hero_key(hero_id: String) -> String:
	var h: String = hero_id.strip_edges().to_lower()
	if h.find("night") >= 0 or h.find("nyx") >= 0 or h.find("dimir") >= 0:
		return "nyx"
	if h.find("cinder") >= 0 or h.find("vesp") >= 0 or h.find("rakdos") >= 0:
		return "vesp"
	if h.find("rime") >= 0 or h.find("sera") >= 0 or h.find("azorius") >= 0:
		return "sera"
	return "torv"

func play_weapon_whoosh(weapon_cat: String, world_pos: Vector2 = Vector2.ZERO, intensity: float = 0.6) -> bool:
	var cat: String = _norm_weapon_cat(weapon_cat)
	return play_cue("whoosh_" + cat, world_pos, {
		"intensity": clampf(intensity, 0.0, 1.0),
		"spatial": world_pos != Vector2.ZERO,
	})

func play_weapon_hit(weapon_cat: String, material: String, world_pos: Vector2, opts: Dictionary = {}) -> bool:
	if not enabled:
		return false
	var cat: String = _norm_weapon_cat(weapon_cat)
	var mat: String = _norm_material(material)
	var intensity: float = clampf(float(opts.get("intensity", 0.65)), 0.0, 1.0)
	var is_crit: bool = bool(opts.get("is_crit", false))
	var is_kill: bool = bool(opts.get("is_kill", false))
	var is_backstab: bool = bool(opts.get("is_backstab", false))
	var is_air: bool = bool(opts.get("is_air", false))
	var is_high_ground: bool = bool(opts.get("is_high_ground", false))
	var off_balance: bool = bool(opts.get("off_balance", false))
	var is_player: bool = bool(opts.get("is_player", true))
	var hit_bus: StringName = &"Hero_Combat" if is_player else &"World_SFX"
	var persp_boost: float = 0.8 * _perspective_env if is_player else 0.0
	var mat_gain_off: float = 0.0
	var mat_pitch: float = 1.0
	match mat:
		"iron", "armor":
			mat_gain_off = 0.4
			mat_pitch = 1.03
		"stone":
			mat_gain_off = 0.2
			mat_pitch = 0.96
		"wood":
			mat_gain_off = 0.0
			mat_pitch = 1.02
		"flesh":
			mat_gain_off = 0.2
			mat_pitch = 0.99
	var hit_gain_db: float = (0.0 if is_player else -2.5) + persp_boost + mat_gain_off

	var played: bool = play_cue("weapon_hit_%s_%s" % [cat, mat], world_pos, {
		"intensity": intensity,
		"bus": hit_bus,
		"spatial": world_pos != Vector2.ZERO,
		"force": is_crit or is_kill,
		"gain_db": hit_gain_db,
		"pitch_mult": mat_pitch,
	})
	if is_crit:
		played = play_cue("crit", world_pos, {"force": true, "gain_db": -1.5, "bus": hit_bus, "spatial": world_pos != Vector2.ZERO}) or played
	if is_kill:
		played = play_cue("enemy_kill", world_pos, {"force": true, "gain_db": -1.0, "spatial": world_pos != Vector2.ZERO}) or played
	if is_backstab:
		played = play_cue("backstab_sting", world_pos, {"force": true, "spatial": false}) or played
	if is_air:
		played = play_cue("air_exec_sting", world_pos, {"force": true, "spatial": false}) or played
	if is_high_ground:
		play_cue("high_ground_hit", world_pos, {"spatial": false})
	if off_balance:
		play_cue("footing_slip", world_pos, {"gain_db": -2.5, "spatial": world_pos != Vector2.ZERO})
	if played:
		notify_combat_pulse()
		if intensity >= 0.68 or is_crit or is_kill:
			var now_ms: int = Time.get_ticks_msec()
			var use_steel_tail: bool = ((mat == "iron" or mat == "armor") and intensity >= 0.72)
			var tail_fam: String = "steel" if use_steel_tail else "early"
			var tail_cd_key: String = tail_fam
			if now_ms - int(_last_tail_ms.get(tail_cd_key, -99999)) >= 65:
				var dist_px: float = get_listener_distance(world_pos) if (world_pos != Vector2.ZERO and _has_listener_wpos) else 0.0
				var dist_att: float = compute_tail_dr_gain_db(tail_fam, dist_px)
				var base_tail_db: float = -11.0 if use_steel_tail else -10.0
				if play_tail_preview(tail_fam, -1, base_tail_db + minf(0.0, hit_gain_db) + dist_att):
					_last_tail_ms[tail_cd_key] = now_ms
		if is_player and (is_kill or (is_crit and intensity >= 0.85)):
			trigger_hitstop_vacuum(0.030)
		if is_player and (intensity >= 0.72 or is_crit or is_kill):
			notify_heavy_hit_pulse(0.28)
	return played

func play_footstep(surface: String, hero_id: String, speed_norm: float, world_pos: Vector2 = Vector2.ZERO, is_player: bool = true) -> bool:
	if not enabled:
		return false
	var surf: String = _norm_surface(surface)
	var sp: float = clampf(speed_norm, 0.2, 1.0)
	var prowl_active: bool = (is_player and _prowl_quiet_mode)
	var persp_step_db: float = 0.7 * _perspective_env if is_player else 0.0
	var prowl_gain_db: float = PROWL_STEP_GAIN_DB if prowl_active else 0.0
	var prowl_pitch: float = 0.93 if prowl_active else 1.0
	var step_cue: String = "step_" + surf
	if surf == "steam":
		step_cue = "step_water"
	elif surf == "scorched":
		step_cue = "step_rubble"
	if prowl_active:
		_prowl_step_lpf_timer = PROWL_STEP_LPF_DUR_SEC
		_prowl_step_lpf_env = 1.0
		_apply_filter_envelopes()
	var ok: bool = play_cue(step_cue, world_pos, {
		"intensity": sp,
		"spatial": world_pos != Vector2.ZERO,
		"gain_db": (0.0 if is_player else -3.5) + persp_step_db + prowl_gain_db,
		"pitch_mult": prowl_pitch,
		"priority": 30 if is_player else 18,
	})
	if ok and surf == "steam":
		play_cue("steam_s", world_pos, {
			"intensity": sp * 0.65,
			"spatial": world_pos != Vector2.ZERO,
			"bus": &"Foley",
			"gain_db": -4.0 + prowl_gain_db,
			"pitch_mult": 1.06 if not prowl_active else 0.96,
		})
	elif ok and surf == "scorched" and _streams.has("amb_detail_coal"):
		_play_stream_spatial(_streams["amb_detail_coal"] as AudioStream, "step_scorched_coal", world_pos, -16.5 + prowl_gain_db, randf_range(0.92, 1.08) * prowl_pitch, 22, _safe_bus(&"Foley"), false, false) if world_pos != Vector2.ZERO else _play_stream_non_spatial(_streams["amb_detail_coal"] as AudioStream, "step_scorched_coal", -16.5 + prowl_gain_db, randf_range(0.92, 1.08) * prowl_pitch, 22, _safe_bus(&"Foley"), false)
	if ok and is_player and sp >= 0.35:
		var hk: String = _norm_hero_key(hero_id)
		var gear_cue: String = "gear_plate"
		match hk:
			"nyx": gear_cue = "gear_cloth"
			"vesp": gear_cue = "gear_vials"
			"sera": gear_cue = "gear_silk"
		var gear_prowl_db: float = (PROWL_STEP_GAIN_DB - 1.0) if (prowl_active and gear_cue == "gear_plate") else prowl_gain_db
		play_cue(gear_cue, world_pos, {
			"intensity": sp,
			"spatial": world_pos != Vector2.ZERO,
			"gain_db": persp_step_db + gear_prowl_db,
			"pitch_mult": prowl_pitch,
		})
	return ok

func play_landing(surface: String, hero_id: String, fall_height: float, world_pos: Vector2 = Vector2.ZERO) -> bool:
	if not enabled:
		return false
	var surf: String = _norm_surface(surface)
	var norm_h: float = (fall_height / 120.0) if fall_height > 8.0 else (fall_height / 3.0)
	var inten: float = clampf(norm_h, 0.2, 1.0)
	var land_cue: String = "land_heavy" if inten >= 0.65 else "land_soft"
	match surf:
		"water": land_cue = "land_water"
		"wood": land_cue = "land_wood"
		"metal": land_cue = "iron_land"
		"grate": land_cue = "land_grate"
		"stone", "rubble": land_cue = "land_heavy" if inten >= 0.72 else "land_stone"
	var ok: bool = play_cue(land_cue, world_pos, {
		"intensity": inten,
		"spatial": world_pos != Vector2.ZERO,
		"force": inten >= 0.65,
	})
	if inten >= 0.70 and land_cue != "land_heavy":
		play_cue("land_heavy", world_pos, {"intensity": inten, "gain_db": -3.0, "spatial": world_pos != Vector2.ZERO})
	var hk: String = _norm_hero_key(hero_id)
	var gear_cue: String = "gear_plate"
	match hk:
		"nyx": gear_cue = "gear_cloth"
		"vesp": gear_cue = "gear_vials"
		"sera": gear_cue = "gear_silk"
	play_cue(gear_cue, world_pos, {"intensity": inten, "gain_db": 2.0, "spatial": world_pos != Vector2.ZERO})
	return ok

func play_kick(speed_norm: float, strength: float = 3.0, world_pos: Vector2 = Vector2.ZERO, is_heavy: bool = false) -> bool:
	var str_norm: float = clampf((strength - 1.0) / 6.0, 0.0, 1.0)
	var inten: float = clampf(clampf(speed_norm, 0.0, 1.0) * 0.72 + str_norm * 0.28, 0.15, 1.0)
	var heavy: bool = is_heavy or inten >= 0.72
	var ok: bool = play_cue("kick_heavy" if heavy else "kick", world_pos, {
		"intensity": inten,
		"spatial": world_pos != Vector2.ZERO,
		"force": heavy,
	})
	if ok:
		notify_combat_pulse()
		if heavy:
			notify_heavy_hit_pulse(0.24)
			if efforts_enabled:
				play_cue("breath_exert", world_pos, {
					"spatial": world_pos != Vector2.ZERO,
					"bus": &"Voice",
				})
	return ok

func play_combo_glint(is_air: bool, hero_id: String = "") -> bool:
	var cid: String = "combo_glint_air" if is_air else "combo_glint_pause"
	var boost: float = 3.0 if glint_boost_enabled else 0.0
	var hero_cue: String = ""
	if not hero_id.is_empty():
		match _norm_hero_key(hero_id):
			"nyx": hero_cue = "glint_nyx"
			"vesp": hero_cue = "glint_vesper"
			"sera": hero_cue = "glint_seraphina"
	var ok: bool = false
	if not hero_cue.is_empty() and _streams.has(hero_cue):
		var ok_base: bool = play_cue(cid, Vector2.ZERO, {
			"spatial": false,
			"force": true,
			"bus": &"Telegraphs",
			"focus_exempt": true,
			"gain_db": -7.5 + boost,
		})
		var ok_hero: bool = play_cue(hero_cue, Vector2.ZERO, {
			"spatial": false,
			"force": true,
			"bus": &"Telegraphs",
			"focus_exempt": true,
			"pitch_mult": 1.12 if is_air else 1.0,
			"gain_db": boost,
		})
		ok = ok_hero or ok_base
	else:
		ok = play_cue(cid, Vector2.ZERO, {
			"spatial": false,
			"force": true,
			"bus": &"Telegraphs",
			"focus_exempt": true,
			"gain_db": boost,
		})
	if music_director != null and is_instance_valid(music_director) and music_director.has_method("is_playing") and bool(music_director.call("is_playing")):
		var harm_key: String = _resolve_harmonic_chime_key(3 if is_air else 1)
		if _streams.has(harm_key):
			play_cue(harm_key, Vector2.ZERO, {
				"pitch_mult": 1.0,
				"spatial": false,
				"bus": &"Telegraphs",
				"focus_exempt": true,
				"force": false,
				"gain_db": -11.0 + boost,
			})
	return ok

static func _resolve_spell_cue(ability_id: String) -> String:
	var key_u: String = ability_id.strip_edges().to_upper()
	match key_u:
		"ELEM_FIRE", "IGNITE_TILE", "SPARK_SNAP": return "spell_spark_snap"
		"ELEM_WATER", "COAT_WET", "RIPTIDE_SURGE": return "spell_riptide_surge"
		"ELEM_AIR", "PUSH_TARGET", "GALE_THRUST": return "spell_gale_thrust"
		"ELEM_ELEC", "BEAM_LIGHTNING", "ARC_CONDUIT": return "spell_arc_conduit"
		"H_TORV_2", "RADIAL_PUSH", "SEISMIC_STOMP": return "spell_seismic_stomp"
		"H_TORV_3", "MAGNET_PULSE", "LODESTONE_SURGE": return "spell_lodestone_surge"
		"H_NYX_2", "PHASE_SWAP": return "spell_phase_swap"
		"H_NYX_TETHER", "KINETIC_TETHER": return "spell_kinetic_tether"
		"H_VESP_BOIL", "CATALYST_BOIL": return "spell_catalyst_boil"
		"H_VESP_VAC", "VACUUM_IMPLOSION": return "spell_vacuum_implosion"
		"H_SERA_3", "FREEZE_LINE", "GLACIAL_RUNWAY": return "spell_glacial_runway"
		"H_SERA_WARD", "RICOCHET_WARD": return "spell_ricochet_ward"
	var key_l: String = key_u.to_lower()
	if key_l.begins_with("spell_"):
		return key_l
	return "cast"

func play_spell_cast(ability_id: String, world_pos: Vector2 = Vector2.ZERO, is_stack_response: bool = false, stack_depth: int = 0) -> bool:
	if not enabled:
		return false
	var cue_id: String = _resolve_spell_cue(ability_id)
	if not _cues.has(cue_id):
		cue_id = "cast"
	var ok: bool = play_cue(cue_id, world_pos, {
		"spatial": world_pos != Vector2.ZERO,
		"bus": &"Hero_Combat",
	})
	var stack_pitch: float = 1.0 + clampf(float(stack_depth), 0.0, 5.0) * 0.04
	if is_stack_response:
		ok = play_cue("stack_counter_snap", Vector2.ZERO, {
			"spatial": false,
			"bus": &"Telegraphs",
			"focus_exempt": true,
			"pitch_mult": stack_pitch,
			"force": true,
		}) or ok
	elif stack_depth > 0:
		ok = play_cue("stack_push_lock", Vector2.ZERO, {
			"spatial": false,
			"bus": &"Hero_Combat",
			"focus_exempt": true,
			"pitch_mult": stack_pitch,
		}) or ok
	return ok

func play_combo_finisher(combo_id: String, grade: String, world_pos: Vector2 = Vector2.ZERO, spell_id: String = "") -> bool:
	if not enabled:
		return false
	var cid_u: String = combo_id.strip_edges().to_upper()
	var cue_id: String = cid_u.to_lower()
	if not _cues.has(cue_id):
		cue_id = "combo_shunt_punt"
	var is_perf: bool = (grade.strip_edges().to_upper() == "PERFECT")
	var use_pre_vacuum: bool = (is_perf or cid_u == "COMBO_ANVIL_DROP" or cid_u == "COMBO_SIEGE_BREAKER" or cid_u == "COMBO_SKYHOOK_DUNK" or cid_u == "COMBO_SKYHOOK_METEOR" or cid_u == "COMBO_FURNACE_CYCLONE")
	trigger_hitstop_vacuum(0.055 if is_perf else 0.036)
	var cue_opts: Dictionary = {
		"force": true,
		"intensity": 1.0 if is_perf else 0.72,
		"gain_db": 1.5 if is_perf else 0.0,
		"pitch_mult": 1.0 if is_perf else 0.96,
		"spatial": world_pos != Vector2.ZERO and (cue_id != "combo_anvil_drop" and cue_id != "combo_skyhook_dunk"),
	}
	if use_pre_vacuum:
		cue_opts["pre_impact_delay_ms"] = COCHLEAR_RESET_DELAY_MS
	var ok: bool = play_cue(cue_id, world_pos, cue_opts)
	if is_perf:
		play_cue("combo_perfect_ring", Vector2.ZERO, {
			"force": true,
			"spatial": false,
			"bus": &"Telegraphs",
			"focus_exempt": true,
			"gain_db": 2.0 if glint_boost_enabled else 0.0,
		})
	if efforts_enabled:
		play_cue("breath_exert", world_pos, {
			"spatial": world_pos != Vector2.ZERO,
			"bus": &"Voice",
		})
	if cid_u == "COMBO_SHUNT_PUNT" and not spell_id.is_empty():
		var tail_key: String = _spell_to_element_tail(spell_id)
		if not tail_key.is_empty() and _streams.has(tail_key) and _sched.size() < MAX_SCHEDULED_LAYERS:
			_sched.append({
				"delay_s": 0.035,
				"stream": _streams[tail_key] as AudioStream,
				"cue_id": "shunt_tail_" + tail_key,
				"db": -5.5,
				"pitch": randf_range(0.96, 1.06),
				"prio": 88,
				"bus": _safe_bus(&"Hero_Combat"),
				"spatial": world_pos != Vector2.ZERO,
				"pos": world_pos,
				"is_mach": false,
				"is_primary": false,
			})
	notify_combat_pulse()
	notify_heavy_hit_pulse(0.32)
	return ok

static func _spell_to_element_tail(spell_id: String) -> String:
	var s: String = spell_id.strip_edges().to_upper()
	if s.find("FIRE") >= 0 or s.find("FLAME") >= 0 or s.find("PYRO") >= 0 or s.find("IGNITE") >= 0 or s.find("EMBER") >= 0:
		return "fire"
	if s.find("ICE") >= 0 or s.find("FROST") >= 0 or s.find("RIME") >= 0 or s.find("FREEZE") >= 0:
		return "ice"
	if s.find("ELEC") >= 0 or s.find("ARC") >= 0 or s.find("SHOCK") >= 0 or s.find("SPARK") >= 0 or s.find("VOLT") >= 0:
		return "elec_arc_0"
	if s.find("WIND") >= 0 or s.find("AIR") >= 0 or s.find("GUST") >= 0 or s.find("GALE") >= 0 or s.find("VACUUM") >= 0:
		return "wind"
	if s.find("OIL") >= 0 or s.find("TAR") >= 0 or s.find("PITCH") >= 0:
		return "oil"
	if s.find("ACID") >= 0:
		return "acid_sizzle"
	if s.find("WATER") >= 0 or s.find("SPLASH") >= 0 or s.find("TIDAL") >= 0:
		return "splash_0"
	if s.find("GAS") >= 0 or s.find("FUME") >= 0:
		return "gas_vent"
	if s.find("SMOKE") >= 0:
		return "smoke_poof"
	return ""

func play_combo_early_miss() -> bool:
	return play_cue("combo_early_miss", Vector2.ZERO, {
		"spatial": false,
		"force": false,
		"focus_exempt": true,
	})

func play_stinger(stinger_id: String, vol_db: float = 0.0) -> bool:
	if not enabled:
		return false
	var clean_id: String = stinger_id.strip_edges().to_lower()
	if clean_id.begins_with("stinger_"):
		clean_id = clean_id.substr(8)
	if clean_id.is_empty():
		return false
	var full_key: String = "stinger_" + clean_id
	var now_ms: int = Time.get_ticks_msec()
	if _should_throttle(full_key, now_ms, 220):
		return false
	var st: AudioStream = _get_or_load_stinger(clean_id)
	if st != null:
		if not music_enabled:
			return false
		var prio: int = 94 if clean_id != "alert_spotted" else 88
		var fdb: float = clampf(-2.0 + vol_db, -36.0, 0.0)
		var ok: bool = _play_stream_non_spatial(st, full_key, fdb, 1.0, prio, _safe_bus(&"Music"), true)
		if ok:
			last_played_key = full_key
		return ok
	var fb_cue: String = str(STINGER_FALLBACKS.get(clean_id, ""))
	if not fb_cue.is_empty():
		return play_cue(fb_cue, Vector2.ZERO, {"spatial": false, "gain_db": vol_db, "force": true})
	return false

func play_effort(hero_id: String, kind: String, world_pos: Vector2 = Vector2.ZERO) -> bool:
	if not enabled or not efforts_enabled:
		return false
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_effort_ms < EFFORT_COOLDOWN_MS:
		return false
	var hk: String = _norm_hero_key(hero_id)
	var kk: String = kind.strip_edges().to_lower()
	var cid: String = ""
	if kk == "exert" or kk == "dash":
		cid = "breath_exert"
	elif kk == "recover":
		cid = "breath_recover"
	else:
		if kk.begins_with("h"):
			kk = "hurt" if kk.find("hurt") >= 0 or kk.find("dmg") >= 0 else "hvy"
		elif kk == "atk" or kk == "attack" or kk == "swing" or kk == "kick":
			kk = "atk"
		else:
			kk = "atk"
		cid = "eff_%s_%s" % [hk, kk]
		if not _cues.has(cid):
			cid = "eff_%s_atk" % hk
	var ok: bool = play_cue(cid, world_pos, {
		"spatial": world_pos != Vector2.ZERO and cid != "breath_recover",
		"bus": &"Voice",
		"force": true,
	})
	if ok:
		_last_effort_ms = now_ms
	return ok

func play_enemy_bark(archetype: String, _kind: String, world_pos: Vector2) -> bool:
	if not enabled:
		return false
	var a: String = archetype.strip_edges().to_upper()
	var cid: String = "bark_goblin"
	if a.find("BRUTE") >= 0 or a.find("OGRE") >= 0 or a.find("OVERSEER") >= 0 or a.find("BOSS") >= 0 or a.find("ORC") >= 0:
		cid = "bark_brute"
	elif a.find("GUARD") >= 0 or a.find("KNIGHT") >= 0 or a.find("WARDEN") >= 0 or a.find("SOLDIER") >= 0:
		cid = "bark_guard"
	return play_cue(cid, world_pos, {
		"spatial": world_pos != Vector2.ZERO,
		"bus": &"Voice",
	})

func _resolve_harmonic_chime_key(step_1based: int) -> String:
	if music_director != null and is_instance_valid(music_director) and music_director.has_method("get_harmonic_chime_key") and music_director.has_method("is_playing") and bool(music_director.call("is_playing")):
		var hk: String = str(music_director.call("get_harmonic_chime_key", step_1based))
		if _streams.has(hk):
			return hk
	return TUNED_CHIME_KEYS[clampi(step_1based - 1, 0, TUNED_CHIME_KEYS.size() - 1)]

func play_combo_chime(chain_count: int) -> bool:
	if not enabled or chain_count < 2:
		return false
	var note_key: String = _resolve_harmonic_chime_key(chain_count - 1)
	if _streams.has(note_key):
		return play_cue(note_key, Vector2.ZERO, {
			"pitch_mult": 1.0,
			"spatial": false,
			"gain_db": -1.5,
			"focus_exempt": true,
		})
	var step_idx: int = clampi(chain_count - 2, 0, COMBO_PITCH_STEPS.size() - 1)
	return play("combo_chime", -7.5, COMBO_PITCH_STEPS[step_idx], false)

func play_test_tone() -> bool:
	return play_cue("test_tone", Vector2.ZERO, {
		"spatial": false,
		"force": true,
		"bus": &"UI",
		"focus_exempt": true,
	})

func play_voice_emblem(speaker_id: String, world_pos: Vector2 = Vector2.ZERO, force: bool = false) -> bool:
	if not enabled or not emblems_enabled:
		return false
	var now_ms: int = Time.get_ticks_msec()
	if not force and now_ms - _last_emblem_ms < EMBLEM_COOLDOWN_MS:
		return false
	var sp: String = speaker_id.strip_edges().to_lower()
	var cid: String = ""
	if sp.find("kael") >= 0:
		cid = "emblem_kael"
	elif sp.find("gideon") >= 0:
		cid = "emblem_sera"
	elif sp.find("malakor") >= 0 or sp == "boss" or sp.find("overseer") >= 0:
		cid = "emblem_malakor"
	elif sp.find("smith") >= 0 or sp.find("bram") >= 0:
		cid = "emblem_torv"
	else:
		cid = "emblem_" + _norm_hero_key(sp)
	var ok: bool = play_cue(cid, world_pos, {
		"spatial": world_pos != Vector2.ZERO and cid != "emblem_malakor" and cid != "emblem_kael",
		"bus": &"Voice",
		"focus_exempt": true,
		"force": force,
	})
	if ok:
		_last_emblem_ms = now_ms
		notify_voice_pulse(0.65)
	return ok

func _ensure_voice_manifest_loaded() -> void:
	if _voice_manifest_loaded:
		return
	_voice_manifest_loaded = true
	if not FileAccess.file_exists(VOICE_MANIFEST_PATH):
		return
	var raw: String = FileAccess.get_file_as_string(VOICE_MANIFEST_PATH)
	if raw.is_empty():
		return
	var parsed: Variant = JSON.parse_string(raw)
	if parsed is Dictionary:
		_voice_manifest_cache = parsed as Dictionary

func _record_voice_line(resolved_id: String) -> void:
	last_voice_line_id = resolved_id
	voice_line_history.append(resolved_id)
	if voice_line_history.size() > 24:
		voice_line_history.pop_front()

func play_voice_line(line_id: String, world_pos: Vector2 = Vector2.ZERO, opts: Dictionary = {}) -> Dictionary:
	_ensure_voice_manifest_loaded()
	var raw_id: String = line_id.strip_edges()
	var lines_dict: Dictionary = _voice_manifest_cache.get("lines", {}) as Dictionary
	var aliases_dict: Dictionary = _voice_manifest_cache.get("aliases", {}) as Dictionary
	var resolved_id: String = raw_id
	if not lines_dict.has(resolved_id) and aliases_dict.has(resolved_id):
		resolved_id = str(aliases_dict[resolved_id])
	var entry_v: Variant = lines_dict.get(resolved_id, null)
	if not (entry_v is Dictionary):
		return {"played_audio": false, "fallback_emblem": false, "line": {}}
	var entry: Dictionary = entry_v as Dictionary
	if not enabled:
		return {"played_audio": false, "fallback_emblem": false, "line": entry}
	var speaker: String = str(entry.get("speaker", "torvald"))
	var dur: float = clampf(float(entry.get("duration_sec", 2.4)), 0.4, 10.0)
	var prio: int = clampi(int(opts.get("priority", entry.get("priority", 86))), 0, 100)
	var bus_name: StringName = StringName(str(opts.get("bus", entry.get("bus", "Voice"))))
	var use_spatial: bool = bool(opts.get("spatial", entry.get("spatial", false))) and world_pos != Vector2.ZERO
	var force_play: bool = bool(opts.get("force", false))
	var ogg_path: String = str(entry.get("ogg_path", entry.get("path", "")))
	if not ogg_path.is_empty() and ResourceLoader.exists(ogg_path):
		var st := ResourceLoader.load(ogg_path) as AudioStream
		if st != null:
			var db: float = clampf(float(opts.get("gain_db", -2.5)), -36.0, 0.0)
			var ok: bool = _play_stream_spatial(st, resolved_id, world_pos, db, 1.0, prio, _safe_bus(bus_name), false, true) if use_spatial else _play_stream_non_spatial(st, resolved_id, db, 1.0, prio, _safe_bus(bus_name), true)
			if ok:
				_record_voice_line(resolved_id)
				last_played_key = resolved_id
				notify_voice_pulse(dur)
				return {"played_audio": true, "fallback_emblem": false, "line": entry}
	var emblem_ok: bool = play_voice_emblem(speaker, world_pos, force_play)
	_record_voice_line(resolved_id)
	last_played_key = resolved_id
	notify_voice_pulse(dur)
	return {"played_audio": false, "fallback_emblem": emblem_ok, "line": entry}

func _clamp_swell_db_for_headroom(base_db: float, boost_db: float, st: AudioStream, cache_key: String = "") -> float:
	var peak_lin: float = 0.85
	if st is AudioStreamWAV:
		if not cache_key.is_empty() and _stream_peak_cache.has(cache_key):
			peak_lin = float(_stream_peak_cache[cache_key])
		else:
			peak_lin = clampf(measure_stream_peak(st as AudioStreamWAV), 0.05, 1.0)
			if not cache_key.is_empty():
				_stream_peak_cache[cache_key] = peak_lin
	var ceil_lin: float = db_to_linear(OVERLOOK_TRUE_PEAK_CEIL_DB)
	var target_lin: float = db_to_linear(base_db + boost_db)
	var max_bus_lin: float = ceil_lin / maxf(0.05, peak_lin)
	var clamped_lin: float = clampf(target_lin, 0.0001, minf(ceil_lin, max_bus_lin))
	return clampf(linear_to_db(clamped_lin), -42.0, OVERLOOK_TRUE_PEAK_CEIL_DB)

func play_distant_siege_cue(cue_or_key: String, world_pos: Vector2 = Vector2.ZERO, opts: Dictionary = {}) -> bool:
	if not enabled or cue_or_key.is_empty():
		return false
	var base_db: float = float(opts.get("gain_db", opts.get("vol_db", -12.0)))
	var pitch_mult: float = float(opts.get("pitch_mult", opts.get("pitch", 1.0)))
	var force_play: bool = bool(opts.get("force", _overlook_swell_env > 0.05))
	var swell_boost: float = OVERLOOK_SWELL_MAX_DB * _overlook_swell_env
	var rv: Dictionary = _resolve_variant(cue_or_key)
	var actual_name: String = str(rv["key"])
	var st_siege: AudioStream = _resolve_stream(actual_name)
	if st_siege == null:
		return false
	var now_ms: int = Time.get_ticks_msec()
	if force_play:
		_last_play_ms[cue_or_key] = now_ms
	elif _should_throttle(cue_or_key, now_ms):
		return false
	var final_db: float = _clamp_swell_db_for_headroom(base_db, swell_boost, st_siege, actual_name)
	var final_pitch: float = _compute_pitch(cue_or_key, float(rv["lo"]), float(rv["hi"]), pitch_mult, true)
	var prio: int = clampi(int(opts.get("priority", 76)), 0, 100)
	var ok: bool = false
	if world_pos != Vector2.ZERO and not _players_2d.is_empty():
		ok = _play_stream_spatial(st_siege, cue_or_key, world_pos, final_db, final_pitch, prio, _safe_bus(&"World_SFX"), false, true)
	else:
		ok = _play_stream_non_spatial(st_siege, cue_or_key, final_db, final_pitch, prio, _safe_bus(&"World_SFX"), true)
	if ok:
		last_played_key = cue_or_key
	return ok

func play_chain_escalation(chain_count: int, world_pos: Vector2 = Vector2.ZERO, energy_norm: float = 0.5) -> bool:
	if not enabled or chain_count < 2:
		return false
	var en: float = clampf(energy_norm, 0.0, 1.0)
	var note_key: String = _resolve_harmonic_chime_key(chain_count - 1)
	var played: bool = false
	if _streams.has(note_key):
		played = play_cue(note_key, Vector2.ZERO, {
			"pitch_mult": 1.0,
			"spatial": false,
			"gain_db": lerpf(-4.5, 0.0, en),
			"force": chain_count >= 5,
			"focus_exempt": true,
		})
	else:
		var step_idx: int = clampi(chain_count - 2, 0, COMBO_PITCH_STEPS.size() - 1)
		played = play("combo_chime", lerpf(-8.5, -4.5, en), COMBO_PITCH_STEPS[step_idx], chain_count >= 5)
	if en >= 0.45:
		played = play_cue("sub_punch", world_pos, {
			"spatial": world_pos != Vector2.ZERO,
			"gain_db": lerpf(-8.0, -2.5, en),
			"intensity": en,
			"bus": &"World_SFX",
		}) or played
	if chain_count >= 5 and en >= 0.70:
		play_tail_preview("steel", -1, -6.0)
	return played

func play_tail_preview(family: String, chapter: int = -1, gain_db: float = 0.0) -> bool:
	if not enabled or _tail_players.is_empty():
		return false
	var ch: int = clampi(chapter if chapter >= 1 else (_active_biome_chap if _active_biome_chap >= 1 else 1), 1, 6)
	var st: AudioStream = _get_or_load_tail(family, ch)
	if st == null:
		return false
	var chosen: AudioStreamPlayer = null
	for tp in _tail_players:
		if not tp.playing:
			chosen = tp
			break
	if chosen == null:
		chosen = _tail_players[_next_tail_p]
		_next_tail_p = (_next_tail_p + 1) % _tail_players.size()
	chosen.bus = _safe_bus(&"Tail_Reverb")
	chosen.stream = st
	chosen.volume_db = clampf(gain_db, -36.0, 3.0)
	chosen.pitch_scale = 1.0 if chapter >= 1 else randf_range(0.97, 1.03)
	chosen.play()
	return true

# ------------------------------------------------------------------
# Backwards-Compatible Legacy API
# ------------------------------------------------------------------
func _resolve_variant(sfx_name: String) -> Dictionary:
	var cue: AudioCueScript = _cues.get(sfx_name, null) as AudioCueScript
	if cue != null and not cue.layers.is_empty():
		var l0: Dictionary = cue.layers[0]
		var vars: Array = l0.get("variants", []) as Array
		var chosen: String = _pick_round_robin(sfx_name, vars) if not vars.is_empty() else sfx_name
		if not _streams.has(chosen):
			var fbs: Array = l0.get("fallback_variants", []) as Array
			if not fbs.is_empty():
				chosen = _pick_round_robin(sfx_name + "_fb", fbs)
		if not _streams.has(chosen) and _streams.has(sfx_name):
			chosen = sfx_name
		return {
			"key": chosen,
			"lo": float(l0.get("pitch_lo", 0.94)),
			"hi": float(l0.get("pitch_hi", 1.06)),
			"bus": cue.bus,
			"prio": cue.priority,
			"occludable": cue.occludable,
			"focus_exempt": bool(l0.get("focus_exempt", false)) or cue.bus == &"UI" or cue.bus == &"Telegraphs",
		}
	return {
		"key": sfx_name,
		"lo": 0.94,
		"hi": 1.06,
		"bus": &"UI" if sfx_name.begins_with("ui_") else &"World_SFX",
		"prio": 75 if PRIORITY_KEYS.has(sfx_name) else 50,
		"occludable": not sfx_name.begins_with("ui_"),
		"focus_exempt": sfx_name.begins_with("ui_"),
	}

func play(sfx_name: String, vol_db: float = -6.5, pitch_mult: float = 1.0, force: bool = false) -> bool:
	if not enabled or _players.is_empty():
		return false
	var rv: Dictionary = _resolve_variant(sfx_name)
	var actual_name: String = str(rv["key"])
	var st_play: AudioStream = _resolve_stream(actual_name)
	if st_play == null:
		return false
	var now_ms: int = Time.get_ticks_msec()
	if force:
		_last_play_ms[sfx_name] = now_ms
	elif _should_throttle(sfx_name, now_ms):
		return false
	var base_bus: StringName = rv["bus"] as StringName
	var prio: int = int(rv["prio"])
	var max_db: float = float(MAX_VOL_DB.get(sfx_name, -3.5))
	var jitter_db: float = randf_range(-0.6, 0.5) if not sfx_name.begins_with("ui_") else 0.0
	var final_db: float = clampf(minf(vol_db + jitter_db, max_db), -38.0, max_db)
	if DISTANT_SIEGE_KEYS.has(sfx_name) and _overlook_swell_env > 0.001:
		final_db = _clamp_swell_db_for_headroom(vol_db + jitter_db, OVERLOOK_SWELL_MAX_DB * _overlook_swell_env, st_play, actual_name)
	var final_pitch: float = _compute_pitch(sfx_name, float(rv["lo"]), float(rv["hi"]), pitch_mult, bool(rv["focus_exempt"]))
	var ok: bool = _play_stream_non_spatial(st_play, sfx_name, final_db, final_pitch, prio, _safe_bus(base_bus), true)
	if ok:
		last_played_key = sfx_name
		_trigger_bus_pulses(base_bus, sfx_name, 0.65)
		_trigger_cue_tail(sfx_name, false, Vector2.ZERO)
	return ok

func _play_spatial_direct(
	actual_name: String,
	world_pos: Vector2,
	final_db: float,
	final_pitch: float,
	is_machinery: bool,
	priority: int = 50,
	bus_name: StringName = &"World_SFX",
	cue_id: String = ""
) -> bool:
	var st_dir: AudioStream = _resolve_stream(actual_name)
	if _players_2d.is_empty() or st_dir == null:
		return false
	var logical: String = actual_name if cue_id.is_empty() else cue_id
	return _play_stream_spatial(st_dir, logical, world_pos, final_db, final_pitch, priority, bus_name, is_machinery, true)

func play_at(sfx_name: String, world_pos: Vector2, vol_db: float = -6.5, pitch_mult: float = 1.0, force: bool = false, opts: Dictionary = {}) -> bool:
	if not enabled or _players_2d.is_empty():
		return false
	if _has_listener_wpos and not force and not PRIORITY_KEYS.has(sfx_name):
		if _listener_wpos.distance_to(world_pos) > WORLD_SFX_CULL_RADIUS_PX:
			return false
	var rv: Dictionary = _resolve_variant(sfx_name)
	var actual_name: String = str(rv["key"])
	var st_at: AudioStream = _resolve_stream(actual_name)
	if st_at == null:
		return false
	var now_ms: int = Time.get_ticks_msec()
	if force:
		_last_play_ms[sfx_name] = now_ms
	elif _should_throttle(sfx_name, now_ms):
		return false
	var base_bus: StringName = rv["bus"] as StringName
	var prio: int = int(rv["prio"])
	var elev_delta: int = int(opts.get("elev_delta", 0))
	var routed_bus: StringName = _resolve_spatial_bus(base_bus, world_pos, bool(rv["occludable"]), -1, -1.0, elev_delta)
	var max_db: float = float(MAX_VOL_DB.get(sfx_name, -3.5))
	var jitter_db: float = randf_range(-0.6, 0.5)
	# Unified spatialization: AudioStreamPlayer2D handles distance rolloff (no manual -8*d^2!)
	var final_db: float = clampf(minf(vol_db + jitter_db, max_db), -38.0, max_db)
	if DISTANT_SIEGE_KEYS.has(sfx_name) and _overlook_swell_env > 0.001:
		final_db = _clamp_swell_db_for_headroom(vol_db + jitter_db, OVERLOOK_SWELL_MAX_DB * _overlook_swell_env, st_at, actual_name)
	var final_pitch: float = _compute_pitch(sfx_name, float(rv["lo"]), float(rv["hi"]), pitch_mult * _elev_pitch_mult(elev_delta), bool(rv["focus_exempt"]))
	var ok: bool = _play_stream_spatial(st_at, sfx_name, world_pos, final_db, final_pitch, prio, routed_bus, base_bus == &"Machinery", true)
	if ok:
		last_played_key = sfx_name
		_trigger_bus_pulses(base_bus, sfx_name, 0.65)
		_trigger_cue_tail(sfx_name, true, world_pos)
	return ok

func play_machinery_at(sfx_name: String, world_pos: Vector2, vol_db: float = -17.5, pitch_mult: float = 1.0, rider_boost: bool = false) -> bool:
	## Isometric Screen-Edge Spatial Culling ("Cone of Attention"):
	## - Hard voice-culls 100% of background machinery outside 500px (380px for dock latches)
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
	var max_db: float = float(MAX_VOL_DB.get(sfx_name, -11.0))
	var final_db: float = clampf(minf(vol_db + 3.0 + boost_db + atten_db, max_db), -40.0, max_db)
	var final_pitch: float = _compute_pitch(sfx_name, float(rv["lo"]), float(rv["hi"]), pitch_mult, false)
	var prio: int = 38 if rider_boost else 24
	var mach_bus: StringName = _safe_bus(&"Machinery")
	if beat_sync_machinery and not rider_boost and not is_latch \
		and (sfx_name == "piston_thud" or sfx_name == "vent_flare" or sfx_name == "coil_spark") \
		and music_enabled and music_director != null \
		and music_director.has_method("is_playing") and bool(music_director.call("is_playing")) \
		and music_director.has_method("get_delay_to_next_subdivision") \
		and _sched.size() < MAX_SCHEDULED_LAYERS:
		var nudge: float = float(music_director.call("get_delay_to_next_subdivision", 0.5, 0.12))
		if nudge > 0.008:
			_sched.append({
				"delay_s": nudge,
				"stream": _streams[actual_name] as AudioStream,
				"cue_id": sfx_name,
				"db": final_db,
				"pitch": final_pitch,
				"prio": prio,
				"bus": mach_bus,
				"spatial": true,
				"pos": world_pos,
				"is_mach": true,
				"mach_counted": true,
				"is_primary": true,
			})
			machinery_played_count += 1
			last_played_key = sfx_name
			return true
	var ok: bool = _play_stream_spatial(_streams[actual_name] as AudioStream, sfx_name, world_pos, final_db, final_pitch, prio, mach_bus, true, true)
	if ok:
		last_played_key = sfx_name
	return ok

func _play_callout_layer(sfx_name: String, vol_db: float, pitch_val: float, spatial: bool, world_pos: Vector2, focus_exempt: bool = false, bus_name: StringName = &"Hero_Combat") -> bool:
	var rv: Dictionary = _resolve_variant(sfx_name)
	var actual_name: String = str(rv["key"])
	if not _streams.has(actual_name):
		return false
	var final_pitch: float = _compute_pitch(sfx_name, 1.0, 1.0, pitch_val, focus_exempt)
	var final_db: float = clampf(vol_db, -36.0, -2.0)
	if spatial and world_pos != Vector2.ZERO and not _players_2d.is_empty():
		return _play_stream_spatial(_streams[actual_name] as AudioStream, sfx_name, world_pos, final_db, final_pitch, 92, _safe_bus(bus_name), false, false)
	return _play_stream_non_spatial(_streams[actual_name] as AudioStream, sfx_name, final_db, final_pitch, 92, _safe_bus(bus_name), false)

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
			var p_step: float = 1.0 + float(clampi(chain_idx - 1, 0, 4)) * 0.025
			played = _play_callout_layer("parry_perfect", -4.0, p_step, true, world_pos, true, &"Hero_Combat") or played
			var harm_key: String = _resolve_harmonic_chime_key(chain_idx)
			if _streams.has(harm_key):
				played = _play_callout_layer(harm_key, -6.5, 1.0, false, world_pos, true, &"Telegraphs") or played
			else:
				played = _play_callout_layer("combo_chime", -8.5, p_step, false, world_pos, true, &"Telegraphs") or played
			notify_telegraph_pulse(0.18)
			if music_director != null and music_director.has_method("trigger_combat_accent"):
				music_director.call("trigger_combat_accent", k)
		"COUNTER":
			played = _play_callout_layer("hitstop_thump", -5.5, 1.08, true, world_pos, false, &"Hero_Combat") or played
			played = _play_callout_layer("crit", -6.5, 1.06, true, world_pos, true, &"Hero_Combat") or played
		"PUNISH":
			trigger_hitstop_vacuum(0.038)
			played = _play_callout_layer("hitstop_thump", -5.0, 0.88, true, world_pos, false, &"Hero_Combat") or played
			played = _play_callout_layer("punish_crush", -5.5, 0.94, true, world_pos, true, &"Hero_Combat") or played
			played = _play_callout_layer("shield_block", -9.0, 1.05, true, world_pos, false, &"Hero_Combat") or played
			notify_heavy_hit_pulse(0.26)
			if music_director != null and music_director.has_method("trigger_combat_accent"):
				music_director.call("trigger_combat_accent", k)
		"VOLLEY_SPIKE":
			played = _play_callout_layer("domino", -5.5, 1.14, true, world_pos, true, &"Hero_Combat") or played
			played = _play_callout_layer("kick", -5.0, 1.08, true, world_pos, false, &"Hero_Combat") or played
		"MOMENTUM":
			played = _play_callout_layer("wind", -10.0, 1.14, true, world_pos, false, &"Hero_Combat") or played
			played = _play_callout_layer("dash", -11.0, 1.08, true, world_pos, false, &"Hero_Combat") or played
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
	var vol: float = -12.5
	var p_lo: float = 0.96
	var p_hi: float = 1.06
	if tile_count >= 8 and _streams.has("steam_xl"):
		key = "steam_xl"
		vol = -6.0
		p_lo = 0.84
		p_hi = 0.95
	elif tile_count >= 5:
		key = "steam_l"
		vol = clampf(-9.0 + float(tile_count - 5) * 0.35, -9.0, -7.2)
		p_lo = 0.84
		p_hi = 0.94
	elif tile_count >= 2:
		key = "steam_m"
		vol = lerpf(-11.5, -9.5, float(tile_count - 2) / 2.0)
		p_lo = 0.90
		p_hi = 1.00
	if not _streams.has(key):
		return false
	var final_pitch: float = _compute_pitch("steam", p_lo, p_hi, 1.0, false)
	if world_pos != Vector2.ZERO and not _players_2d.is_empty():
		var routed: StringName = _resolve_spatial_bus(&"World_SFX", world_pos, true, -1, -1.0)
		return _play_stream_spatial(_streams[key] as AudioStream, "steam", world_pos, vol, final_pitch, 62, routed, false, true)
	return _play_stream_non_spatial(_streams[key] as AudioStream, "steam", vol, final_pitch, 62, _safe_bus(&"World_SFX"), true)

# ------------------------------------------------------------------
# Inspection & Telemetry Helpers
# ------------------------------------------------------------------
func has_stream(sfx_name: String) -> bool:
	if _streams.has(sfx_name) or _streams.has(sfx_name + "_0") or _aux_synth_streams.has(sfx_name):
		return true
	if sfx_name == "steam":
		return _streams.has("steam_s")
	if _loop_streams.has(sfx_name):
		return true
	var cue: AudioCueScript = _cues.get(sfx_name, null) as AudioCueScript
	if cue != null:
		for layer in cue.layers:
			for v in (layer.get("variants", []) as Array):
				if _streams.has(str(v)):
					return true
	return false

func get_stream(sfx_name: String) -> AudioStreamWAV:
	return _streams.get(sfx_name, _aux_synth_streams.get(sfx_name, null)) as AudioStreamWAV

func get_all_stream_keys() -> Array:
	return _streams.keys()

func get_all_cue_ids() -> Array:
	return _cues.keys()

func get_cooldown_ms(sfx_name: String) -> int:
	if COOLDOWN_MS.has(sfx_name):
		return int(COOLDOWN_MS[sfx_name])
	var cue: AudioCueScript = _cues.get(sfx_name, null) as AudioCueScript
	if cue != null:
		return cue.cooldown_ms
	return 55

func reset_culling_telemetry() -> void:
	machinery_culled_count = 0
	machinery_played_count = 0
	max_concurrent_machinery_observed = 0

func active_machinery_voice_count() -> int:
	var cnt: int = 0
	for i in range(_players_2d.size()):
		if _players_2d[i].playing and _p2d_is_machinery[i]:
			cnt += 1
		elif not _players_2d[i].playing:
			_p2d_is_machinery[i] = false
	for item in _sched:
		if bool(item.get("is_mach", false)):
			cnt += 1
	return cnt

func get_active_voice_stats() -> Dictionary:
	var ns_cnt: int = 0
	var sp_cnt: int = 0
	var lp_cnt: int = 0
	var mach_cnt: int = 0
	var active_cues: Array[String] = []
	for i in range(_players.size()):
		if _players[i].playing:
			ns_cnt += 1
			if _p_is_primary[i] == 1 and not _p_cue_id[i].is_empty():
				active_cues.append(_p_cue_id[i])
	for j in range(_players_2d.size()):
		if _players_2d[j].playing:
			sp_cnt += 1
			if _p2d_is_machinery[j]:
				mach_cnt += 1
			if _p2d_is_primary[j] == 1 and not _p2d_cue_id[j].is_empty():
				active_cues.append(_p2d_cue_id[j])
		else:
			_p2d_is_machinery[j] = false
	for slot in _loop_slots:
		if not str(slot["slot_id"]).is_empty():
			lp_cnt += 1
	var cur_mus_state: String = _music_state
	if music_director != null and music_director.has_method("get_current_state"):
		cur_mus_state = str(music_director.call("get_current_state"))
	var tail_cnt: int = 0
	for tp in _tail_players:
		if tp != null and tp.playing:
			tail_cnt += 1
	return {
		"non_spatial": ns_cnt,
		"non_spatial_cap": NON_SPATIAL_POOL_SIZE,
		"spatial": sp_cnt,
		"spatial_cap": SPATIAL_POOL_SIZE,
		"loops": lp_cnt,
		"loops_cap": LOOP_POOL_SIZE,
		"tails": tail_cnt,
		"tails_cap": TAIL_POOL_SIZE,
		"total": ns_cnt + sp_cnt + lp_cnt,
		"total_cap": NON_SPATIAL_POOL_SIZE + SPATIAL_POOL_SIZE + LOOP_POOL_SIZE,
		"bus_count": AudioServer.bus_count,
		"machinery": mach_cnt,
		"scheduled": _sched.size(),
		"voice_steal_count": voice_steal_count,
		"raw_file_fallback_count": used_raw_file_fallback_count,
		"music_state": cur_mus_state,
		"boss_music_id": _boss_music_id,
		"acoustic_zone": _acoustic_zone,
		"dynamic_range": dynamic_range_preset,
		"biome_chapter": _active_biome_chap,
		"low_hp_blend": _low_hp_blend,
		"time_warp_active": _time_warp_active,
		"active_cues": active_cues,
	}

static func measure_stream_peak(wav: AudioStreamWAV) -> float:
	if wav == null or wav.data.size() < 2:
		return 0.0
	if wav.format != AudioStreamWAV.FORMAT_8_BITS and wav.format != AudioStreamWAV.FORMAT_16_BITS:
		var pb: AudioStreamPlayback = wav.instantiate_playback()
		if pb == null:
			return 0.0
		pb.start(0.0)
		var mix_rate: float = maxf(22050.0, float(AudioServer.get_mix_rate()))
		var remaining: int = int(ceil(maxf(0.0, wav.get_length()) * mix_rate)) + 64
		if remaining <= 64:
			remaining = 4096
		var peak_f: float = 0.0
		while remaining > 0 and pb.is_playing():
			var chunk: int = mini(2048, remaining)
			var frames: PackedVector2Array = pb.mix_audio(1.0, chunk)
			if frames.is_empty():
				break
			for fi in range(frames.size()):
				var v: Vector2 = frames[fi]
				var ax: float = absf(v.x)
				var ay: float = absf(v.y)
				if ax > peak_f:
					peak_f = ax
				if ay > peak_f:
					peak_f = ay
			remaining -= frames.size()
		pb.stop()
		return peak_f
	var d: PackedByteArray = wav.data
	if wav.format == AudioStreamWAV.FORMAT_8_BITS:
		var peak8: int = 0
		for i in range(d.size()):
			var v8: int = d[i]
			if v8 >= 128:
				v8 -= 256
			peak8 = maxi(peak8, absi(v8))
		return float(peak8) / 127.0
	var peak: int = 0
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
