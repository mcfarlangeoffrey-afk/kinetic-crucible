extends Node
class_name MusicDirector

## Adaptive dark-fantasy D-minor musical score controller (Godot 4.7.2).
##
## Architecture:
## - Two equal-power crossfading AudioStreamPlayer decks ("A" and "B"), each backed
##   by an AudioStreamSynchronized stem stack so vertical layers stay sample-locked.
## - EXPLORE and TENSION share the same 92 BPM synchronized stack containing the bed,
##   all 6 per-biome motif stems (mus_explore_ch1..6.ogg, falling back to
##   mus_explore_motif.ogg if needed), and tension_pulse. Switching chapters or
##   EXPLORE <-> TENSION happens purely via smooth vertical stem crossfades with
##   zero deck restart or beat drift.
## - Beat-quantized transitions between distinct tempo groups (TITLE 92 BPM,
##   EXPLORE/TENSION 92 BPM, COMBAT 102 BPM, APEX 124 BPM), with a 5.0s combat-tail
##   cooldown before relaxing down from COMBAT/APEX back to EXPLORE/TENSION.
## - Dedicated one-shot transition player fires mus_trans_to_combat.ogg and
##   mus_trans_to_explore.ogg cleanly across calm <-> combat tempo changes.
## - Phase 8 beat-clock API (get_bpm, get_beat_phase, get_delay_to_next_subdivision)
##   drives low-HP heartbeat pulses and subconscious BPM-synced foundry machinery.
## - Export-safe loading: prefers ResourceLoader.load() with AudioStreamOggVorbis
##   load_from_file() fallback for unimported editor assets. Degrades silently with
##   zero errors when headless or when any optional stem is missing.

const VALID_STATES: Array[String] = ["TITLE", "EXPLORE", "TENSION", "COMBAT", "APEX", "BOSS_KAEL", "SILENT"]

# Matches tools/generate_adaptive_music.py pre_shift_ms = 10.0 so beat phase 0.0 hits bar downbeat.
const PRE_SHIFT_SEC := 0.010

const GROUP_CONFIG: Dictionary = {
	"TITLE": {
		"bpm": 92.0,
		"bars": 16,
		"stems": [
			{"key": "title", "path": "res://audio/music/mus_title.ogg"},
		],
	},
	"EXPLORE": {
		"bpm": 92.0,
		"bars": 16,
		"stems": [
			{"key": "explore_bed", "path": "res://audio/music/mus_explore_bed.ogg"},
			{"key": "explore_ch1", "path": "res://audio/music/mus_explore_ch1.ogg", "fallback": "res://audio/music/mus_explore_motif.ogg"},
			{"key": "explore_ch2", "path": "res://audio/music/mus_explore_ch2.ogg"},
			{"key": "explore_ch3", "path": "res://audio/music/mus_explore_ch3.ogg"},
			{"key": "explore_ch4", "path": "res://audio/music/mus_explore_ch4.ogg"},
			{"key": "explore_ch5", "path": "res://audio/music/mus_explore_ch5.ogg"},
			{"key": "explore_ch6", "path": "res://audio/music/mus_explore_ch6.ogg"},
			{"key": "tension_pulse", "path": "res://audio/music/mus_tension_pulse.ogg"},
		],
	},
	"COMBAT": {
		"bpm": 102.0,
		"bars": 16,
		"stems": [
			{"key": "combat_base", "path": "res://audio/music/mus_combat_base.ogg"},
			{"key": "combat_perc", "path": "res://audio/music/mus_combat_perc.ogg"},
			{"key": "combat_lead", "path": "res://audio/music/mus_combat_lead.ogg"},
			{"key": "combat_lead_b", "path": "res://audio/music/mus_combat_lead_b.ogg"},
			{"key": "combat_ch5", "path": "res://audio/music/mus_combat_ch5_foundry.ogg"},
		],
	},
	"APEX": {
		"bpm": 124.0,
		"bars": 16,
		"stems": [
			{"key": "apex_base", "path": "res://audio/music/mus_apex_base.ogg"},
			{"key": "apex_perc", "path": "res://audio/music/mus_apex_perc.ogg"},
			{"key": "apex_brass", "path": "res://audio/music/mus_apex_brass.ogg"},
			{"key": "apex_brass_b", "path": "res://audio/music/mus_apex_brass_b.ogg"},
		],
	},
	"BOSS_KAEL": {
		"bpm": 122.0,
		"bars": 16,
		"stems": [
			{"key": "boss_kael_base", "path": "res://audio/music/mus_boss_kael_base.ogg"},
			{"key": "boss_kael_perc", "path": "res://audio/music/mus_boss_kael_perc.ogg"},
			{"key": "boss_kael_p2_lead", "path": "res://audio/music/mus_boss_kael_p2_lead.ogg"},
			{"key": "boss_kael_p2_lead_b", "path": "res://audio/music/mus_boss_kael_p2_lead_b.ogg"},
		],
	},
}

const TRANS_TO_COMBAT_PATH := "res://audio/music/mus_trans_to_combat.ogg"
const TRANS_TO_EXPLORE_PATH := "res://audio/music/mus_trans_to_explore.ogg"
const TRANS_TO_COMBAT_DB := -1.5
const TRANS_TO_EXPLORE_DB := -2.0

const COMBAT_TAIL_COOLDOWN_SEC := 5.0
const STEM_FADE_TAU_SEC := 1.45
const MOTIF_FADE_TAU_SEC := 1.80
const ROTATION_SWAP_TAU_SEC := 0.22
const XFADE_UP_SEC := 1.15
const XFADE_DOWN_SEC := 2.40
const XFADE_SILENT_SEC := 0.90
const XFADE_TITLE_SEC := 1.60
const SILENT_DB := -60.0
const PLAYER_SILENT_DB := -80.0
const FOCUS_UPPER_DIP_DB := -3.5
const FOCUS_BASE_DIP_DB := -0.8
const ACCENT_DECAY_TAU_SEC := 0.08
const COMBAT_CHORD_CHART: Array[String] = ["DM", "DM9", "BBM7", "GM9", "DM", "BBM7", "GM9", "A7SB9", "DM", "DM9", "BBM7", "GM9", "EBM7", "C_E", "GM9", "A7SB9"]
const TITLE_CHORD_CHART: Array[String] = ["DM", "DM", "DM9", "DM9", "BBM7", "BBM7", "GM9", "GM9", "DM", "DM", "BBM7", "BBM7", "GM9", "GM9", "DM9", "DM"]
const EXPLORE_CHORD_CHART: Array[String] = ["DM", "DM9", "BBM7", "GM9", "DM", "DM9", "BBM7", "A7SUS", "DM", "DM9", "BBM7", "GM9", "DM", "DM9", "BBM7", "A7SUS"]
const TENSION_CHORD_CHART: Array[String] = ["DM", "DM9", "BBM7", "GM9", "DM", "DM9", "BBM7", "A7SUS", "DM", "DM9", "BBM7", "GM9", "DM", "DM9", "BBM7", "A7SUS"]
const APEX_CHORD_CHART: Array[String] = ["DM", "C", "BBM7", "A7SB9", "DM", "EBM7", "BBM7", "A7SB9", "GM9", "DM", "EBM7", "A7SB9", "DM", "C", "BBM7", "A7SB9"]
const BOSS_CHORD_CHART: Array[String] = ["DM", "EBM7", "GM9", "A7SB9", "BBM7", "EBM7", "C_E", "A7SB9", "DM", "DM9", "EBM7", "GM9", "BBM7", "EBM7", "C_E", "A7SB9"]
const CHORD_HARMONIC_CHIMES: Dictionary = {
	"DM": ["chime_d5", "chime_f5", "chime_a5", "chime_c6", "chime_d6", "chime_d6"],
	"DM9": ["chime_d5", "chime_f5", "chime_a5", "chime_c6", "chime_d6", "chime_d6"],
	"BBM7": ["chime_f5", "chime_a5", "chime_c6", "chime_d6", "chime_d6", "chime_d6"],
	"GM9": ["chime_g5", "chime_a5", "chime_c6", "chime_d6", "chime_d6", "chime_d6"],
	"A7SUS": ["chime_d5", "chime_g5", "chime_a5", "chime_d6", "chime_d6", "chime_d6"],
	"A7SB9": ["chime_g5", "chime_a5", "chime_d6", "chime_d6", "chime_d6", "chime_d6"],
	"EBM7": ["chime_d5", "chime_f5", "chime_g5", "chime_d6", "chime_d6", "chime_d6"],
	"C": ["chime_g5", "chime_a5", "chime_c6", "chime_d6", "chime_d6", "chime_d6"],
	"C_E": ["chime_g5", "chime_a5", "chime_c6", "chime_d6", "chime_d6", "chime_d6"],
}

var used_raw_file_fallback_count: int = 0

var _music_bus: StringName = &"Music"
var _enabled: bool = true
var _is_setup: bool = false
var _biome_chapter: int = 1

# _active_state is the musical state currently driving playback (may hold COMBAT/APEX
# during the 5s combat-tail cooldown after _requested_state drops to EXPLORE/TENSION).
var _requested_state: String = "SILENT"
var _active_state: String = "SILENT"
var _intensity: float = 0.0
var _focus_blend: float = 0.0
var _combat_tail_timer: float = 0.0
var _combat_lead_alt: bool = false
var _last_combat_pos_sec: float = 0.0
var _apex_lead_alt: bool = false
var _last_apex_pos_sec: float = 0.0
var _boss_lead_alt: bool = false
var _last_boss_pos_sec: float = 0.0
var _accent_duck_env: float = 0.0
var _boss_id: String = ""
var _boss_phase: int = 0

# Quantized pending group switch
var _pending_group: String = ""
var _pending_wait_sec: float = 0.0
var _pending_xfade_sec: float = XFADE_UP_SEC

# Cached AudioStreams (path -> AudioStream)
var _stream_cache: Dictionary = {}
var _loaded_stem_count: int = 0

# Dual crossfade decks + dedicated one-shot transition fill player
var _decks: Array[Dictionary] = []
var _active_deck_idx: int = -1
var _trans_player: AudioStreamPlayer = null
var _trans_to_combat: AudioStream = null
var _trans_to_explore: AudioStream = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not _is_setup:
		setup(_music_bus)
	_ensure_active_deck_started()


func _enter_tree() -> void:
	if _is_setup:
		_ensure_active_deck_started()


func setup(music_bus: StringName) -> void:
	_music_bus = music_bus
	process_mode = Node.PROCESS_MODE_ALWAYS
	var resolved_bus := _resolve_bus_name(_music_bus)
	if _decks.is_empty():
		for i in range(2):
			var p := AudioStreamPlayer.new()
			p.name = "MusicDeck_%d" % i
			p.bus = resolved_bus
			p.volume_db = PLAYER_SILENT_DB
			p.autoplay = false
			add_child(p)
			_decks.append({
				"player": p,
				"group": "",
				"sync": null,
				"keys": [], # Array[String]
				"gains": PackedFloat32Array(), # current linear stem gains (0..1)
				"deck_gain": 0.0,
				"target_gain": 0.0,
				"xfade_sec": XFADE_UP_SEC,
			})
	else:
		for d in _decks:
			var p: AudioStreamPlayer = d["player"]
			if is_instance_valid(p):
				p.bus = resolved_bus

	if not is_instance_valid(_trans_player):
		_trans_player = AudioStreamPlayer.new()
		_trans_player.name = "MusicTransitionFill"
		_trans_player.bus = resolved_bus
		_trans_player.autoplay = false
		add_child(_trans_player)
	else:
		_trans_player.bus = resolved_bus

	if not _is_setup:
		_preload_stems()
		_is_setup = true

	if _enabled and _active_state != "SILENT":
		var target_group := _state_to_group(_active_state)
		if _active_deck_idx < 0 or _decks[_active_deck_idx]["group"] != target_group:
			_start_group_crossfade(target_group, XFADE_TITLE_SEC)


func set_enabled(on: bool) -> void:
	if _enabled == on:
		return
	_enabled = on
	if not _enabled:
		_pending_group = ""
		_pending_wait_sec = 0.0
		_combat_tail_timer = 0.0
		_combat_lead_alt = false
		_last_combat_pos_sec = 0.0
		_apex_lead_alt = false
		_last_apex_pos_sec = 0.0
		_boss_lead_alt = false
		_last_boss_pos_sec = 0.0
		_accent_duck_env = 0.0
		if is_instance_valid(_trans_player) and _trans_player.playing:
			_trans_player.stop()
		for d in _decks:
			d["target_gain"] = 0.0
			d["xfade_sec"] = 0.35
			var p: AudioStreamPlayer = d["player"]
			if is_instance_valid(p) and not is_inside_tree():
				p.stop()
				d["deck_gain"] = 0.0
				p.volume_db = PLAYER_SILENT_DB
	else:
		_active_state = _requested_state
		if _active_state != "SILENT" and _is_setup:
			_start_group_crossfade(_state_to_group(_active_state), XFADE_TITLE_SEC)


func set_biome_chapter(chapter: int) -> void:
	var clamped := clampi(chapter, 1, 6)
	if _biome_chapter == clamped:
		return
	_biome_chapter = clamped
	# Active EXPLORE/TENSION deck already holds all loaded explore_ch1..6 stems inside
	# its AudioStreamSynchronized; _process smoothly crossfades the target motif over ~1.8s
	# with zero deck restart or beat drift.


func get_biome_chapter() -> int:
	return _biome_chapter


func set_boss_mode(boss_id: String, phase: int = 1) -> void:
	var norm_id := boss_id.strip_edges().to_lower()
	if norm_id.is_empty():
		var was_active := not _boss_id.is_empty()
		_boss_id = ""
		_boss_phase = 0
		if was_active and _requested_state == "BOSS_KAEL":
			set_state("EXPLORE", _intensity)
		return
	if norm_id.find("kael") >= 0:
		norm_id = "kael"
	_boss_id = norm_id
	_boss_phase = maxi(1, phase)
	if norm_id == "kael":
		# Phase >= 2 smoothly blooms boss_kael_p2_lead inside the already-running
		# synchronized deck without restarting playback.
		var target_inten := maxf(_intensity, 0.92 if _boss_phase >= 2 else 0.75)
		if _active_state != "BOSS_KAEL" or _requested_state != "BOSS_KAEL":
			set_state("BOSS_KAEL", target_inten)
		else:
			set_intensity(target_inten)


func get_boss_phase() -> int:
	return _boss_phase


func set_state(state_name: String, intensity: float = 0.0) -> void:
	var norm := state_name.strip_edges().to_upper()
	if not VALID_STATES.has(norm):
		return
	_intensity = clampf(intensity, 0.0, 1.0)
	_requested_state = norm

	if not _is_setup:
		_active_state = norm
		return

	if not _enabled:
		_active_state = norm
		return

	# Immediate silence / title exit cancels any combat tail cooldown.
	if norm == "SILENT" or norm == "TITLE":
		_boss_id = ""
		_boss_phase = 0
		_combat_tail_timer = 0.0
		_pending_group = ""
		_apply_active_state(norm, XFADE_SILENT_SEC if norm == "SILENT" else XFADE_TITLE_SEC, false)
		return

	# Escalating or staying in high-intensity states cancels combat tail cooldown immediately.
	if _is_combat_state(norm):
		_combat_tail_timer = 0.0
		var quantize := (_active_state != "SILENT" and _state_to_group(_active_state) != _state_to_group(norm))
		_apply_active_state(norm, XFADE_UP_SEC, quantize)
		return

	# Relaxing from COMBAT/APEX down to EXPLORE/TENSION waits through the 5s combat-tail cooldown.
	if _is_combat_state(_active_state) and (norm == "EXPLORE" or norm == "TENSION"):
		if _combat_tail_timer <= 0.0:
			_combat_tail_timer = COMBAT_TAIL_COOLDOWN_SEC
		return

	# Otherwise (EXPLORE <-> TENSION, TITLE -> EXPLORE, SILENT -> EXPLORE/TENSION).
	_combat_tail_timer = 0.0
	var same_group := (_state_to_group(_active_state) == _state_to_group(norm))
	_apply_active_state(norm, XFADE_DOWN_SEC if _active_state == "TITLE" else XFADE_UP_SEC, not same_group and _active_state != "SILENT")


func set_intensity(intensity: float) -> void:
	_intensity = clampf(intensity, 0.0, 1.0)


func set_focus_blend(blend: float) -> void:
	_focus_blend = clampf(blend, 0.0, 1.0)


func get_current_state() -> String:
	return _active_state


func get_requested_state() -> String:
	return _requested_state


func get_loaded_stem_count() -> int:
	return _loaded_stem_count


func get_state_bpm(state_name: String) -> float:
	var grp := _state_to_group(state_name.strip_edges().to_upper())
	if GROUP_CONFIG.has(grp):
		return float(GROUP_CONFIG[grp]["bpm"])
	return 92.0


func get_bpm() -> float:
	if _active_deck_idx >= 0 and _active_deck_idx < _decks.size():
		var grp := String(_decks[_active_deck_idx]["group"])
		if GROUP_CONFIG.has(grp):
			return float(GROUP_CONFIG[grp]["bpm"])
	return get_state_bpm(_active_state)


func get_beat_phase() -> float:
	var bpm := get_bpm()
	var beat_sec := 60.0 / maxf(bpm, 30.0)
	var pos := _get_active_musical_pos_sec()
	return clampf(fposmod(pos, beat_sec) / beat_sec, 0.0, 1.0)


func get_current_chord_root() -> String:
	if _enabled and _active_deck_idx >= 0 and _active_deck_idx < _decks.size():
		var d: Dictionary = _decks[_active_deck_idx]
		var p: AudioStreamPlayer = d["player"]
		if is_instance_valid(p) and p.playing:
			var grp := String(d["group"])
			var chart: Array[String] = []
			match grp:
				"TITLE":
					chart = TITLE_CHORD_CHART
				"EXPLORE":
					chart = TENSION_CHORD_CHART if _active_state == "TENSION" else EXPLORE_CHORD_CHART
				"COMBAT":
					chart = COMBAT_CHORD_CHART
				"APEX":
					chart = APEX_CHORD_CHART
				"BOSS_KAEL":
					chart = BOSS_CHORD_CHART
			if not chart.is_empty():
				var bar_sec := 240.0 / maxf(get_bpm(), 30.0)
				return chart[int(floor(_get_active_musical_pos_sec() / bar_sec)) % chart.size()]
	return "DM"


func get_harmonic_chime_key(step_idx: int = 1) -> String:
	var root := get_current_chord_root()
	if CHORD_HARMONIC_CHIMES.has(root):
		var chimes: Array = CHORD_HARMONIC_CHIMES[root] as Array
		if not chimes.is_empty():
			var idx := clampi(step_idx - 1, 0, mini(5, chimes.size() - 1))
			return String(chimes[idx])
	return "chime_d5"


func trigger_combat_accent(kind: String = "PERFECT_PARRY") -> void:
	if not _enabled or not is_playing():
		return
	match kind.strip_edges().to_upper():
		"PERFECT_PARRY", "BOSS_PHASE":
			_accent_duck_env = 1.0
		"PUNISH":
			_accent_duck_env = 0.75
		_:
			_accent_duck_env = 0.0


func get_delay_to_next_subdivision(subdiv: float = 0.5, max_nudge_sec: float = 0.14) -> float:
	if not is_playing() or max_nudge_sec <= 0.0:
		return 0.0
	var bpm := get_bpm()
	var beat_sec := 60.0 / maxf(bpm, 30.0)
	var sub_sec := maxf(0.02, beat_sec * maxf(0.0625, subdiv))
	var pos := _get_active_musical_pos_sec()
	var rem := sub_sec - fposmod(pos, sub_sec)
	if rem >= sub_sec - 0.005:
		rem = 0.0
	return clampf(rem, 0.0, max_nudge_sec)


func is_playing() -> bool:
	if not _enabled:
		return false
	for d in _decks:
		var p: AudioStreamPlayer = d["player"]
		if is_instance_valid(p) and p.playing and (float(d["deck_gain"]) > 0.005 or float(d["target_gain"]) > 0.005):
			return true
	return false


func _process(delta: float) -> void:
	if not _is_setup or delta <= 0.0:
		return
	var dt := minf(delta, 0.25)

	# 1. Tick 5-second combat-tail cooldown before relaxing back to EXPLORE/TENSION.
	if _enabled and _combat_tail_timer > 0.0:
		_combat_tail_timer -= dt
		if _combat_tail_timer <= 0.0:
			_combat_tail_timer = 0.0
			if _requested_state != _active_state:
				_apply_active_state(_requested_state, XFADE_DOWN_SEC, true)

	# 2. Tick beat-quantized pending crossfade.
	if _enabled and _pending_group != "":
		_pending_wait_sec -= dt
		if _pending_wait_sec <= 0.0:
			var grp := _pending_group
			var xf := _pending_xfade_sec
			_pending_group = ""
			_pending_wait_sec = 0.0
			_start_group_crossfade(grp, xf)

	# 2b. If a state was set before entering the SceneTree, start playback now that we're in the tree.
	_ensure_active_deck_started()

	# 2c. Seamless 32-bar anti-habituation lead rotation on COMBAT/APEX/BOSS_KAEL loop wrap.
	if _enabled and _active_deck_idx >= 0 and _active_deck_idx < _decks.size():
		var act_d: Dictionary = _decks[_active_deck_idx]
		var act_grp := String(act_d["group"])
		if act_grp == "COMBAT" or act_grp == "APEX" or act_grp == "BOSS_KAEL":
			var act_p: AudioStreamPlayer = act_d["player"]
			if is_instance_valid(act_p) and act_p.playing:
				var cur_pos := _get_active_musical_pos_sec()
				if act_grp == "COMBAT":
					if cur_pos + 1.0 < _last_combat_pos_sec:
						_combat_lead_alt = not _combat_lead_alt
					_last_combat_pos_sec = cur_pos
				elif act_grp == "APEX":
					if cur_pos + 1.0 < _last_apex_pos_sec:
						_apex_lead_alt = not _apex_lead_alt
					_last_apex_pos_sec = cur_pos
				else:
					if cur_pos + 1.0 < _last_boss_pos_sec:
						_boss_lead_alt = not _boss_lead_alt
					_last_boss_pos_sec = cur_pos

	# 2d. Decay micro-ITPRA combat accent ducking envelope.
	if _accent_duck_env > 0.0:
		_accent_duck_env *= exp(-dt / ACCENT_DECAY_TAU_SEC)
		if _accent_duck_env < 0.002:
			_accent_duck_env = 0.0

	# 3. Update dual-deck equal-power crossfade gains and vertical stem volumes.
	var resolved_bus := _resolve_bus_name(_music_bus)
	if is_instance_valid(_trans_player) and _trans_player.bus != resolved_bus:
		_trans_player.bus = resolved_bus

	var stem_alpha := 1.0 - exp(-dt / STEM_FADE_TAU_SEC)
	var motif_alpha := 1.0 - exp(-dt / MOTIF_FADE_TAU_SEC)
	var rot_alpha := 1.0 - exp(-dt / ROTATION_SWAP_TAU_SEC)

	for i in range(_decks.size()):
		var d: Dictionary = _decks[i]
		var p: AudioStreamPlayer = d["player"]
		if not is_instance_valid(p):
			continue
		if p.bus != resolved_bus:
			p.bus = resolved_bus

		var cur: float = float(d["deck_gain"])
		var tgt: float = float(d["target_gain"])
		var xf_sec: float = maxf(0.05, float(d["xfade_sec"]))
		if absf(cur - tgt) > 0.0005:
			var step := dt / xf_sec
			cur = move_toward(cur, tgt, step)
			d["deck_gain"] = cur
		else:
			cur = tgt
			d["deck_gain"] = cur

		if cur <= 0.0005 and tgt <= 0.0:
			if p.playing:
				p.stop()
			p.volume_db = PLAYER_SILENT_DB
			continue
		elif _enabled and tgt > 0.005 and not p.playing and p.stream != null and p.is_inside_tree():
			p.play(0.0)

		# Equal-power fade curve so combined RMS stays flat across deck switches.
		var eq_lin := sin(clampf(cur, 0.0, 1.0) * PI * 0.5)
		p.volume_db = clampf(linear_to_db(maxf(eq_lin, 0.0001)), PLAYER_SILENT_DB, 0.0)

		# Smooth vertical stem volumes inside the active AudioStreamSynchronized.
		var sync: AudioStreamSynchronized = d["sync"]
		if sync != null:
			var keys: Array = d["keys"]
			var gains: PackedFloat32Array = d["gains"]
			var is_primary := (i == _active_deck_idx)
			var deck_group := String(d["group"])
			var state_for_deck := _active_state if (is_primary and _state_to_group(_active_state) == deck_group) else _default_state_for_group(deck_group)
			var active_motif_key := _resolve_active_motif_key(keys)
			for s_idx in range(keys.size()):
				var stem_key := String(keys[s_idx])
				var target_lin := _compute_stem_target_linear(state_for_deck, stem_key, active_motif_key)
				var is_rot := (stem_key == "combat_lead" or stem_key == "combat_lead_b" or stem_key == "apex_brass" or stem_key == "apex_brass_b" or stem_key == "boss_kael_p2_lead" or stem_key == "boss_kael_p2_lead_b")
				var alpha := rot_alpha if is_rot else (motif_alpha if (stem_key.begins_with("explore_ch") or stem_key == "combat_ch5") else stem_alpha)
				var g_now := lerpf(gains[s_idx], target_lin, alpha)
				gains[s_idx] = g_now
				var db := SILENT_DB if g_now <= 0.0012 else clampf(linear_to_db(g_now), SILENT_DB, 6.0)
				sync.set_sync_stream_volume(s_idx, db)
			d["gains"] = gains


func _apply_active_state(norm_state: String, xfade_sec: float, quantize: bool) -> void:
	_active_state = norm_state
	if norm_state == "SILENT":
		_pending_group = ""
		_pending_wait_sec = 0.0
		for d in _decks:
			d["target_gain"] = 0.0
			d["xfade_sec"] = xfade_sec
		return

	var target_group := _state_to_group(norm_state)
	if _active_deck_idx >= 0 and String(_decks[_active_deck_idx]["group"]) == target_group:
		var p_act: AudioStreamPlayer = _decks[_active_deck_idx]["player"]
		if is_instance_valid(p_act) and p_act.playing:
			_decks[_active_deck_idx]["target_gain"] = 1.0
			_decks[_active_deck_idx]["xfade_sec"] = xfade_sec
			_pending_group = ""
			return

	if quantize and _active_deck_idx >= 0 and _decks[_active_deck_idx]["player"].playing:
		var wait_s := _time_to_next_quantize_boundary(norm_state)
		if wait_s > 0.03:
			_pending_group = target_group
			_pending_wait_sec = wait_s
			_pending_xfade_sec = xfade_sec
			return

	_start_group_crossfade(target_group, xfade_sec)


func _get_active_musical_pos_sec() -> float:
	if _active_deck_idx < 0 or _active_deck_idx >= _decks.size():
		return 0.0
	var p: AudioStreamPlayer = _decks[_active_deck_idx]["player"]
	if not is_instance_valid(p) or not p.playing:
		return 0.0
	return maxf(0.0, p.get_playback_position() - PRE_SHIFT_SEC)


func _time_to_next_quantize_boundary(next_state: String) -> float:
	if _active_deck_idx < 0:
		return 0.0
	var d: Dictionary = _decks[_active_deck_idx]
	var grp := String(d["group"])
	var p: AudioStreamPlayer = d["player"]
	if not GROUP_CONFIG.has(grp) or not is_instance_valid(p) or not p.playing:
		return 0.0
	var bpm := float(GROUP_CONFIG[grp]["bpm"])
	var beat_sec := 60.0 / maxf(bpm, 30.0)
	# Escalations snap on the next single beat (capped snappy); relaxations snap on next half-bar (2 beats).
	var urgent := _is_combat_state(next_state)
	var grid := beat_sec if urgent else beat_sec * 2.0
	var pos := maxf(0.0, p.get_playback_position() - PRE_SHIFT_SEC)
	var rem := grid - fposmod(pos, grid)
	if rem >= grid - 0.02:
		rem = 0.0
	return minf(rem, 0.55 if urgent else 1.05)


func _start_group_crossfade(group_name: String, xfade_sec: float) -> void:
	if not GROUP_CONFIG.has(group_name) or _decks.size() < 2:
		return
	var next_idx := 0 if _active_deck_idx != 0 else 1
	var prev_idx := _active_deck_idx
	var prev_group := String(_decks[prev_idx]["group"]) if prev_idx >= 0 else ""

	var pack := _build_sync_pack(group_name)
	var sync: AudioStreamSynchronized = pack["sync"]
	var keys: Array = pack["keys"]
	if sync == null or keys.is_empty():
		if prev_idx >= 0:
			_decks[prev_idx]["target_gain"] = 0.0
			_decks[prev_idx]["xfade_sec"] = xfade_sec
		return

	if group_name == "COMBAT":
		_combat_lead_alt = false
		_last_combat_pos_sec = 0.0
	elif group_name == "APEX":
		_apex_lead_alt = false
		_last_apex_pos_sec = 0.0
	elif group_name == "BOSS_KAEL":
		_boss_lead_alt = false
		_last_boss_pos_sec = 0.0

	var init_gains := PackedFloat32Array()
	init_gains.resize(keys.size())
	var active_motif_key := _resolve_active_motif_key(keys)
	for i in range(keys.size()):
		var g := _compute_stem_target_linear(_active_state, String(keys[i]), active_motif_key)
		init_gains[i] = g
		var db := SILENT_DB if g <= 0.0012 else clampf(linear_to_db(g), SILENT_DB, 6.0)
		sync.set_sync_stream_volume(i, db)

	var nd: Dictionary = _decks[next_idx]
	var np: AudioStreamPlayer = nd["player"]
	np.stop()
	np.bus = _resolve_bus_name(_music_bus)
	np.stream = sync
	var immediate := (prev_idx < 0 or float(_decks[prev_idx]["deck_gain"]) <= 0.01)
	nd["group"] = group_name
	nd["sync"] = sync
	nd["keys"] = keys
	nd["gains"] = init_gains
	nd["deck_gain"] = 0.08 if immediate else 0.0
	nd["target_gain"] = 1.0
	nd["xfade_sec"] = minf(xfade_sec, 0.65) if immediate else xfade_sec
	var eq_lin := sin(float(nd["deck_gain"]) * PI * 0.5)
	np.volume_db = clampf(linear_to_db(maxf(eq_lin, 0.0001)), PLAYER_SILENT_DB, 0.0)
	if np.is_inside_tree():
		np.play(0.0)

	# Fire one-shot musical transition fill when crossing calm <-> combat/apex boundaries.
	if not immediate and prev_group != "" and prev_group != group_name:
		_trigger_transition_fill(prev_group, group_name)

	if prev_idx >= 0:
		_decks[prev_idx]["target_gain"] = 0.0
		_decks[prev_idx]["xfade_sec"] = xfade_sec
	_active_deck_idx = next_idx


func _trigger_transition_fill(prev_group: String, next_group: String) -> void:
	if not _enabled or not is_instance_valid(_trans_player) or not _trans_player.is_inside_tree():
		return
	var was_combat := _is_combat_state(prev_group)
	var now_combat := _is_combat_state(next_group)
	if not was_combat and now_combat:
		if _trans_to_combat == null:
			_trans_to_combat = _load_music_stream(TRANS_TO_COMBAT_PATH, false)
		if _trans_to_combat != null:
			_trans_player.stop()
			_trans_player.stream = _trans_to_combat
			_trans_player.volume_db = TRANS_TO_COMBAT_DB
			_trans_player.play(0.0)
	elif was_combat and not now_combat and next_group == "EXPLORE":
		if _trans_to_explore == null:
			_trans_to_explore = _load_music_stream(TRANS_TO_EXPLORE_PATH, false)
		if _trans_to_explore != null:
			_trans_player.stop()
			_trans_player.stream = _trans_to_explore
			_trans_player.volume_db = TRANS_TO_EXPLORE_DB
			_trans_player.play(0.0)


func _build_sync_pack(group_name: String) -> Dictionary:
	var cfg: Dictionary = GROUP_CONFIG[group_name]
	var stem_defs: Array = cfg["stems"]
	var streams: Array[AudioStream] = []
	var keys: Array[String] = []
	for sd in stem_defs:
		var path := String(sd["path"])
		var s := _get_or_load_cached(path, true)
		if s == null and sd.has("fallback"):
			s = _get_or_load_cached(String(sd["fallback"]), true)
		if s != null:
			streams.append(s)
			keys.append(String(sd["key"]))
	if streams.is_empty():
		return {"sync": null, "keys": []}
	var sync := AudioStreamSynchronized.new()
	sync.stream_count = streams.size()
	for i in range(streams.size()):
		sync.set_sync_stream(i, streams[i])
		sync.set_sync_stream_volume(i, SILENT_DB)
	return {"sync": sync, "keys": keys}


func _get_or_load_cached(path: String, should_loop: bool) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path] as AudioStream
	var s := _load_music_stream(path, should_loop)
	if s != null:
		_stream_cache[path] = s
		_loaded_stem_count += 1
	return s


func _preload_stems() -> void:
	_loaded_stem_count = 0
	for grp in GROUP_CONFIG.keys():
		var stem_defs: Array = GROUP_CONFIG[grp]["stems"]
		for sd in stem_defs:
			var s := _get_or_load_cached(String(sd["path"]), true)
			if s == null and sd.has("fallback"):
				_get_or_load_cached(String(sd["fallback"]), true)
	_trans_to_combat = _load_music_stream(TRANS_TO_COMBAT_PATH, false)
	_trans_to_explore = _load_music_stream(TRANS_TO_EXPLORE_PATH, false)


func _load_music_stream(path: String, should_loop: bool) -> AudioStream:
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		var res := ResourceLoader.load(path)
		if res is AudioStream:
			stream = res as AudioStream
	else:
		stream = _load_unimported_ogg_fallback(path)
	if stream is AudioStreamOggVorbis:
		var ogg := stream as AudioStreamOggVorbis
		ogg.loop = should_loop
		ogg.loop_offset = 0.0
	return stream


# editor/unimported fallback (never runs once res://audio/music/*.ogg is imported)
func _load_unimported_ogg_fallback(path: String) -> AudioStream:
	if not FileAccess.file_exists(path):
		return null
	var ogg := AudioStreamOggVorbis.load_from_file(path)
	if ogg != null:
		used_raw_file_fallback_count += 1
	return ogg


func _resolve_active_motif_key(keys: Array) -> String:
	var want := "explore_ch%d" % _biome_chapter
	if keys.has(want):
		return want
	if keys.has("explore_ch1"):
		return "explore_ch1"
	for k in keys:
		var ks := String(k)
		if ks.begins_with("explore_ch"):
			return ks
	return ""


func _compute_stem_target_linear(state_name: String, stem_key: String, active_motif_key: String) -> float:
	var base := 0.0
	var is_upper := false
	var is_perc := false
	match state_name:
		"TITLE":
			base = 1.0 if stem_key == "title" else 0.0
		"EXPLORE":
			if stem_key == "explore_bed":
				base = 1.0
			elif stem_key == active_motif_key and active_motif_key != "":
				base = clampf(lerpf(0.80, 1.0, _intensity), 0.72, 1.0)
				is_upper = true
			elif stem_key == "tension_pulse":
				base = clampf((_intensity - 0.55) / 0.45, 0.0, 0.40)
				is_perc = true
		"TENSION":
			if stem_key == "explore_bed":
				base = 0.85
			elif stem_key == active_motif_key and active_motif_key != "":
				base = lerpf(0.55, 0.25, _intensity)
				is_upper = true
			elif stem_key == "tension_pulse":
				base = lerpf(0.70, 1.0, _intensity)
				is_perc = true
		"COMBAT":
			match stem_key:
				"combat_base":
					base = 1.0
				"combat_perc":
					base = lerpf(0.75, 1.0, clampf(_intensity * 1.35, 0.0, 1.0))
					is_perc = true
				"combat_lead":
					base = lerpf(0.58, 1.0, smoothstep(0.10, 0.78, _intensity)) if not _combat_lead_alt else 0.0
					is_upper = true
				"combat_lead_b":
					base = lerpf(0.58, 1.0, smoothstep(0.10, 0.78, _intensity)) if _combat_lead_alt else 0.0
					is_upper = true
				"combat_ch5":
					base = lerpf(0.80, 1.0, _intensity) if _biome_chapter == 5 else 0.0
					is_upper = true
		"APEX":
			match stem_key:
				"apex_base":
					base = 1.0
				"apex_perc":
					base = lerpf(0.88, 1.0, _intensity)
					is_perc = true
				"apex_brass":
					base = lerpf(0.62, 1.0, clampf(_intensity * 1.15, 0.0, 1.0)) if not _apex_lead_alt else 0.0
					is_upper = true
				"apex_brass_b":
					base = lerpf(0.62, 1.0, clampf(_intensity * 1.15, 0.0, 1.0)) if _apex_lead_alt else 0.0
					is_upper = true
		"BOSS_KAEL":
			match stem_key:
				"boss_kael_base":
					base = 1.0
				"boss_kael_perc":
					base = lerpf(0.86, 1.0, _intensity)
					is_perc = true
				"boss_kael_p2_lead":
					base = 1.0 if (_boss_phase >= 2 and not _boss_lead_alt) else 0.0
					is_upper = true
				"boss_kael_p2_lead_b":
					base = 1.0 if (_boss_phase >= 2 and _boss_lead_alt) else 0.0
					is_upper = true

	if base <= 0.0001:
		return 0.0

	if _focus_blend > 0.001:
		var dip_db := FOCUS_BASE_DIP_DB
		if is_upper:
			dip_db = FOCUS_UPPER_DIP_DB
		elif is_perc:
			dip_db = lerpf(FOCUS_BASE_DIP_DB, FOCUS_UPPER_DIP_DB, 0.45)
		base *= db_to_linear(dip_db * _focus_blend)

	if _accent_duck_env > 0.002:
		var accent_dip_db := 0.0
		if is_upper:
			accent_dip_db = -2.5 * _accent_duck_env
		elif is_perc:
			accent_dip_db = -0.8 * _accent_duck_env
		if accent_dip_db != 0.0:
			base *= db_to_linear(accent_dip_db)

	return clampf(base, 0.0, 1.0)


func _state_to_group(state_name: String) -> String:
	match state_name:
		"TITLE":
			return "TITLE"
		"EXPLORE", "TENSION":
			return "EXPLORE"
		"COMBAT":
			return "COMBAT"
		"APEX":
			return "APEX"
		"BOSS_KAEL":
			return "BOSS_KAEL"
		_:
			return ""


func _default_state_for_group(group_name: String) -> String:
	if group_name == "EXPLORE" and _requested_state == "TENSION":
		return "TENSION"
	return group_name


func _is_combat_state(state_name: String) -> bool:
	return state_name == "COMBAT" or state_name == "APEX" or state_name == "BOSS_KAEL"


func _resolve_bus_name(preferred: StringName) -> StringName:
	if AudioServer.get_bus_index(preferred) >= 0:
		return preferred
	return &"Master"


func _ensure_active_deck_started() -> void:
	if not _enabled or not is_inside_tree() or _active_deck_idx < 0:
		return
	var d: Dictionary = _decks[_active_deck_idx]
	var p: AudioStreamPlayer = d["player"]
	if is_instance_valid(p) and p.is_inside_tree() and p.stream != null and not p.playing and float(d["target_gain"]) > 0.005:
		p.play(0.0)


func _exit_tree() -> void:
	for d in _decks:
		var p: AudioStreamPlayer = d["player"]
		if is_instance_valid(p):
			p.stop()
			p.stream = null
		d["sync"] = null
	if is_instance_valid(_trans_player):
		_trans_player.stop()
		_trans_player.stream = null
	_trans_to_combat = null
	_trans_to_explore = null
	_stream_cache.clear()
	_loaded_stem_count = 0
	_boss_id = ""
	_boss_phase = 0
	_combat_lead_alt = false
	_last_combat_pos_sec = 0.0
	_apex_lead_alt = false
	_last_apex_pos_sec = 0.0
	_boss_lead_alt = false
	_last_boss_pos_sec = 0.0
	_accent_duck_env = 0.0
