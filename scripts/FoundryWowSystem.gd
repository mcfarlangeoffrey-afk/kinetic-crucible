extends RefCounted
class_name FoundryWowSystem

## Foundry "Wow-Factor" Emergent Gameplay System (All 24 interactions).
## Owns per-floor stateful toys, timers (stepped deterministically in step(dt),
## zero SceneTreeTimers), destructible decor tracking, runaway ore carts,
## delayed abyss lava splashes, reactive barks, and hover payoff previews.
## Zero preload of Main.gd or sibling scripts to avoid circular dependencies.

const TILE_SIZE: float = 48.0
const TILE_3D: float = 2.0
const SCALE_2D_TO_3D: float = 2.0 / 48.0
const DEFAULT_ABYSS_Y: float = -18.5
const ENV_GATE_PX: float = 520.0

const FURNACE_LINK_MAX_TILES: int = 6
const BELLOWS_COOLDOWN_SEC: float = 1.8
const TEMPERED_DURATION_SEC: float = 10.0
const ABYSS_SPLASH_DELAY_SEC: float = 0.85
const BANNER_BURN_DURATION_SEC: float = 1.5
const CLOAK_STEAM_DURATION_SEC: float = 2.0
const CLOAK_STEAM_PUFF_INTERVAL_SEC: float = 0.22
const CLOAK_STEAM_SFX_CD_SEC: float = 4.0
const WHEEL_OVERDRIVE_SEC: float = 5.0
const WHEEL_STALL_SEC: float = 6.0
const WHEEL_EMBER_INTERVAL_SEC: float = 0.72
const WHEEL_TRIGGER_RADIUS_TILES: float = 2.5
const SAW_GRIND_CD_SEC: float = 0.45
const WARPLATE_CLANG_CD_SEC: float = 0.65
const WARPLATE_LURE_RADIUS_TILES: float = 7.0
const BARK_GLOBAL_CD_SEC: float = 1.05
const BARK_SPEAKER_CD_SEC: float = 3.2
const BARK_DURATION_SEC: float = 2.2
const MAX_LOOSE_ORE_CHUNKS: int = 24
const MAX_LOOSE_INGOTS: int = 45

const DIRS4: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]

const FOUNDRY_LANDMARK_SENTINELS: Array[String] = [
	"BLAST_FURNACE",
	"BELLOWS_RIG",
	"COLOSSUS_MOLD",
	"FOUNDRY_WHEEL",
	"SABOTEUR_WORKBENCH",
	"WARPLATE_STAGING",
]

var m: Node2D = null

var _is_active: bool = false
var _wow_data_is_foundry: bool = false
var _has_foundry_landmarks: bool = false
var _abyss_y: float = DEFAULT_ABYSS_Y
var _sim_time: float = 0.0

# #1 Furnaces & linked overhead pipe graph
var _furnaces: Dictionary = {}       # Vector2i -> { pos, dir, front }
var _furnace_links: Dictionary = {}  # Vector2i -> Array[Vector2i]

# #2 Manual bellows rigs
var _bellows: Dictionary = {}              # Vector2i -> { pos, dir, front, cd }
var _bellows_front_to_pos: Dictionary = {} # Vector2i -> Vector2i

# #3 Saboteur's workbench & survey pings
var _workbench_tiles: Array[Vector2i] = []
var _workbench_inspected: bool = false
var _survey_pings_active: bool = false
var _cached_survey_pings: Array = [] # Array[Vector3]

# #4 Runaway ore carts, rails, derailed carts, loose kickable ore chunks
var _ore_rails: Dictionary = {}      # Vector2i -> true
var _derailed_carts: Dictionary = {} # Vector2i -> { pos, scattered }
var _active_ore_carts: Array = []    # Array[Dictionary]
var _ore_cart_audio_seq: int = 0
var _active_ore_cart_loops: Dictionary = {} # String slot_id -> true
var _loose_ore_chunks: Array = []    # Array[Dictionary]

# #5 Saw grindstone cooldowns
var _saw_grind_cds: Dictionary = {}  # String -> float

# #6 Hollow warplate staging
var _warplates: Dictionary = {}      # Vector2i -> { pos, toppled, cd }

# #7 Forge-tempered strike
var _tempered_charges: int = 0
var _tempered_timer: float = 0.0

# #8 Foundry wheel overdrive / stall
var _wheel_tiles: Array[Vector2i] = []
var _wheel_mode: String = "NORMAL"   # "NORMAL" | "OVERDRIVE" | "STALLED"
var _wheel_timer: float = 0.0
var _wheel_ember_acc: float = 0.0
var _wheel_ember_seq: int = 0

# #10 Masterwork cast (Colossus mold)
var _colossus_mold_tile: Vector2i = Vector2i(-1, -1)
var _colossus_mold_pos: Vector3 = Vector3.ZERO
var _masterwork_overstoke_done: bool = false
var _masterwork_ladle_done: bool = false
var _masterwork_cast_done: bool = false

# #11 Delayed abyss lava splashes
var _pending_splashes: Array = []    # Array[Dictionary]

# #12 Kael's clattering crown
var _crown_dropped: bool = false
var _crown_land_tile: Vector2i = Vector2i(-1, -1)
var _last_overseer_solid_tile: Vector2i = Vector2i(-1, -1)
var _pending_crown_ticks: Array = [] # Array[Dictionary]

# #13 Smashable decor props
var _decor_by_tile: Dictionary = {}  # Vector2i -> String
var _smashed_decor: Dictionary = {}  # Vector2i -> String (original kind)

# #14 Flammable banners
var _banners: Array = []             # Array[{ idx, tile, state, timer, pos3 }]

# #15 Tip-over quench buckets
var _quench_buckets: Array = []      # Array[{ idx, anvil_tile, tile, tipped }]

# #16 Critter sprint scatter cooldown
var _critter_sprint_cd: float = 0.0

# #17 Cloak steam
var _cloak_steam_timer: float = 0.0
var _cloak_steam_puff_acc: float = 0.0
var _cloak_steam_sfx_cd: float = 0.0
var _was_flume_riding: bool = false
var _was_wet_player: bool = false

# #18 Ingot stacks & loose ingots
var _ingot_stacks: Dictionary = {}   # Vector2i -> { pos, scattered }
var _loose_ingots: Array = []        # Array[{ tile, wpos, pos3 }]

# #19 Pressure plate depress state
var _plate_states: Dictionary = {}   # Vector2i -> bool

# #20 Reactive barks & Kael tracking
var _bark_global_cd: float = 0.0
var _bark_speaker_cds: Dictionary = {} # String -> float
var _bark_once_flags: Dictionary = {}  # String -> true
var _kael_ladle_hit: bool = false
var _kael_swung: bool = false

# #21 Ledge teeter active entity IDs
var _teetering_ids: Dictionary = {}  # String -> true

# #23 Victory-state world shift
var _victory_shift_active: bool = false

# Re-entrancy guards
var _in_fire_hook: bool = false
var _in_explosion_hook: bool = false

# Telemetry / debug counters
var _debug_counters: Dictionary = {}


# ==============================================================================
# Lifecycle
# ==============================================================================

func _init(host: Node2D) -> void:
	m = host
	_init_debug_counters()


func _init_debug_counters() -> void:
	_debug_counters = {
		"furnace_slams": 0,
		"backdrafts": 0,
		"bellows_blasts": 0,
		"workbench_inspects": 0,
		"survey_pings": 0,
		"carts_launched": 0,
		"cart_hits": 0,
		"carts_crashed": 0,
		"derailed_scatters": 0,
		"ore_bumps": 0,
		"saw_cask_splits": 0,
		"saw_grindstones": 0,
		"warplate_clangs": 0,
		"warplate_topples": 0,
		"tempered_procs": 0,
		"quench_cracks": 0,
		"wheel_overdrives": 0,
		"wheel_stalls": 0,
		"piston_steam": 0,
		"piston_oil": 0,
		"piston_prism": 0,
		"puddle_ripples": 0,
		"masterwork_cast": 0,
		"abyss_splashes": 0,
		"crown_drops": 0,
		"decor_smashed": 0,
		"banners_ignited": 0,
		"banners_burned": 0,
		"buckets_tipped": 0,
		"ingot_scatters": 0,
		"ingots_pulled": 0,
		"barks_shown": 0,
		"victory_shifts": 0,
		"grotto_punches": 0,
		"critter_scatters": 0,
	}


func reset_floor(wow_data: Dictionary = {}) -> void:
	_is_active = false
	_wow_data_is_foundry = false
	_has_foundry_landmarks = false
	_abyss_y = DEFAULT_ABYSS_Y
	_sim_time = 0.0

	_furnaces.clear()
	_furnace_links.clear()
	_bellows.clear()
	_bellows_front_to_pos.clear()
	_workbench_tiles.clear()
	_workbench_inspected = false
	_survey_pings_active = false
	_cached_survey_pings.clear()
	_stop_all_ore_cart_loops(0.10)
	_ore_rails.clear()
	_derailed_carts.clear()
	_active_ore_carts.clear()
	_ore_cart_audio_seq = 0
	_loose_ore_chunks.clear()
	_saw_grind_cds.clear()
	_warplates.clear()

	_tempered_charges = 0
	_tempered_timer = 0.0
	_set_player_tempered_visual(false)

	_wheel_tiles.clear()
	_wheel_mode = "NORMAL"
	_wheel_timer = 0.0
	_wheel_ember_acc = 0.0
	_wheel_ember_seq = 0

	_colossus_mold_tile = Vector2i(-1, -1)
	_colossus_mold_pos = Vector3.ZERO
	_masterwork_overstoke_done = false
	_masterwork_ladle_done = false
	_masterwork_cast_done = false

	_pending_splashes.clear()
	_crown_dropped = false
	_crown_land_tile = Vector2i(-1, -1)
	_last_overseer_solid_tile = Vector2i(-1, -1)
	_pending_crown_ticks.clear()

	_decor_by_tile.clear()
	_smashed_decor.clear()
	_banners.clear()
	_quench_buckets.clear()
	_critter_sprint_cd = 0.0

	_cloak_steam_timer = 0.0
	_cloak_steam_puff_acc = 0.0
	_cloak_steam_sfx_cd = 0.0
	_was_flume_riding = false
	_was_wet_player = false

	_ingot_stacks.clear()
	_loose_ingots.clear()
	_plate_states.clear()

	_bark_global_cd = 0.0
	_bark_speaker_cds.clear()
	_bark_once_flags.clear()
	_kael_ladle_hit = false
	_kael_swung = false
	_teetering_ids.clear()
	_victory_shift_active = false
	_in_fire_hook = false
	_in_explosion_hook = false
	_init_debug_counters()

	var ui_n: Control = _get_wow_ui()
	if ui_n != null and ui_n.has_method("reset_floor"):
		ui_n.call("reset_floor")

	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("clear_all"):
		vfx_n.call("clear_all")

	if m == null or not is_instance_valid(m):
		return

	_scan_host_floor()
	if not wow_data.is_empty():
		_ingest_wow_data(wow_data, false)
	_build_furnace_link_graph()
	_ensure_fallback_quench_buckets()
	_recompute_active_flag()
	if _is_active:
		_sync_pressure_plates(true)
		_record_overseer_solid_tile()


func on_diorama_built(wow_data: Dictionary) -> void:
	if m == null or not is_instance_valid(m):
		return
	if _furnaces.is_empty() and _bellows.is_empty() and _workbench_tiles.is_empty():
		_scan_host_floor()
	if not wow_data.is_empty():
		_ingest_wow_data(wow_data, true)
	_build_furnace_link_graph()
	_ensure_fallback_quench_buckets()
	_recompute_active_flag()
	if not _is_active:
		return

	# Re-apply persistent floor scars / reveals onto freshly rebuilt 3D diorama
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null:
		for sk in _smashed_decor.keys():
			if sk is Vector2i:
				var sk_t: Vector2i = sk as Vector2i
				var sk_kind: String = str(_smashed_decor[sk_t])
				if sk_kind == "ORE_CART":
					if vfx_n.has_method("hide_ore_cart"):
						vfx_n.call("hide_ore_cart", sk_t, _tile_to_3d(sk_t, 0.2), Vector3.ZERO)
				elif vfx_n.has_method("hide_decor_tile"):
					vfx_n.call("hide_decor_tile", sk_t, sk_kind, Vector3.ZERO)
				if m != null and m.diorama_3d != null and m.diorama_3d.has_method("remove_solid_decor_at_tile"):
					m.diorama_3d.call("remove_solid_decor_at_tile", sk_t)
		for wk in _warplates.keys():
			var wd: Dictionary = _warplates[wk] as Dictionary
			if bool(wd.get("toppled", false)) and vfx_n.has_method("hide_decor_tile"):
				vfx_n.call("hide_decor_tile", wd["pos"] as Vector2i, "WARPLATE_STAGING", Vector3.ZERO)
				if m != null and m.diorama_3d != null and m.diorama_3d.has_method("remove_solid_decor_at_tile"):
					m.diorama_3d.call("remove_solid_decor_at_tile", wd["pos"] as Vector2i)
		for bk_v in _quench_buckets:
			var bk: Dictionary = bk_v as Dictionary
			if bool(bk.get("tipped", false)) and vfx_n.has_method("tip_quench_bucket"):
				vfx_n.call("tip_quench_bucket", int(bk["idx"]), Vector3(-0.85, 0.0, 0.52))
		for bn_v in _banners:
			var bn: Dictionary = bn_v as Dictionary
			var bst: String = str(bn.get("state", "INTACT"))
			if bst == "BURNED" and vfx_n.has_method("extinguish_hide_banner"):
				vfx_n.call("extinguish_hide_banner", int(bn["idx"]))
			elif bst == "BURNING" and vfx_n.has_method("ignite_banner"):
				vfx_n.call("ignite_banner", int(bn["idx"]))
		if _survey_pings_active and not _cached_survey_pings.is_empty() and vfx_n.has_method("set_survey_pings"):
			vfx_n.call("set_survey_pings", _cached_survey_pings)
		if _masterwork_cast_done and _colossus_mold_tile != Vector2i(-1, -1) and vfx_n.has_method("reveal_colossus_bust"):
			var mp3: Vector3 = _colossus_mold_pos if _colossus_mold_pos != Vector3.ZERO else _tile_to_3d(_colossus_mold_tile, 0.0)
			vfx_n.call("reveal_colossus_bust", mp3)
		if _victory_shift_active and vfx_n.has_method("set_victory_ember_draft"):
			vfx_n.call("set_victory_ember_draft", true, _tile_to_3d(_as_vec2i(m.get("stairs_pos")), 0.8))

	var d3: Node3D = _get_diorama()
	if d3 != null:
		if _victory_shift_active and d3.has_method("set_victory_world_shift"):
			d3.call("set_victory_world_shift", true)
		if _wheel_mode == "OVERDRIVE" and d3.has_method("set_foundry_wheel_speed_mult"):
			d3.call("set_foundry_wheel_speed_mult", 3.0)
		elif _wheel_mode == "STALLED" and d3.has_method("set_foundry_wheel_speed_mult"):
			d3.call("set_foundry_wheel_speed_mult", 0.0)
		if d3.has_method("set_pressure_plate_depressed"):
			for pp_k in _plate_states.keys():
				if pp_k is Vector2i and bool(_plate_states[pp_k]):
					d3.call("set_pressure_plate_depressed", pp_k as Vector2i, true)
	if _tempered_charges > 0 and _tempered_timer > 0.0:
		_set_player_tempered_visual(true)


func is_active_foundry() -> bool:
	if m == null or not is_instance_valid(m):
		return false
	return _is_active or _host_is_foundry_chapter()


func _host_is_foundry_chapter() -> bool:
	if m == null or not is_instance_valid(m):
		return false
	if m.has_method("is_foundry_chapter"):
		return bool(m.call("is_foundry_chapter"))
	var raw_depth: Variant = m.get("depth")
	if raw_depth != null:
		var d_i: int = maxi(1, int(raw_depth))
		return (int(floor(float(d_i - 1) / 3.0)) + 1) >= 5
	return false


func _recompute_active_flag() -> void:
	_is_active = _host_is_foundry_chapter() or _wow_data_is_foundry or _has_foundry_landmarks


func step(dt: float) -> void:
	if dt <= 0.0 or is_nan(dt) or is_inf(dt):
		return
	if not is_active_foundry():
		return

	_sim_time += dt

	# Cooldown ticks
	if _bark_global_cd > 0.0:
		_bark_global_cd = maxf(0.0, _bark_global_cd - dt)
	if not _bark_speaker_cds.is_empty():
		var expired_spk: Array[String] = []
		for sk_v in _bark_speaker_cds.keys():
			var sk: String = str(sk_v)
			var rem: float = float(_bark_speaker_cds[sk]) - dt
			if rem <= 0.0:
				expired_spk.append(sk)
			else:
				_bark_speaker_cds[sk] = rem
		for sk_e in expired_spk:
			_bark_speaker_cds.erase(sk_e)

	for bk_v in _bellows.keys():
		var bd: Dictionary = _bellows[bk_v] as Dictionary
		var bcd: float = float(bd.get("cd", 0.0))
		if bcd > 0.0:
			bd["cd"] = maxf(0.0, bcd - dt)

	for wk_v in _warplates.keys():
		var wd: Dictionary = _warplates[wk_v] as Dictionary
		var wcd: float = float(wd.get("cd", 0.0))
		if wcd > 0.0:
			wd["cd"] = maxf(0.0, wcd - dt)

	if not _saw_grind_cds.is_empty():
		var expired_sg: Array[String] = []
		for sgk_v in _saw_grind_cds.keys():
			var sgk: String = str(sgk_v)
			var srem: float = float(_saw_grind_cds[sgk]) - dt
			if srem <= 0.0:
				expired_sg.append(sgk)
			else:
				_saw_grind_cds[sgk] = srem
		for sgk_e in expired_sg:
			_saw_grind_cds.erase(sgk_e)

	if _critter_sprint_cd > 0.0:
		_critter_sprint_cd = maxf(0.0, _critter_sprint_cd - dt)
	if _cloak_steam_sfx_cd > 0.0:
		_cloak_steam_sfx_cd = maxf(0.0, _cloak_steam_sfx_cd - dt)

	# #7 Tempered strike expiry
	if _tempered_timer > 0.0:
		_tempered_timer -= dt
		if _tempered_timer <= 0.0:
			_tempered_timer = 0.0
			_tempered_charges = 0
			_set_player_tempered_visual(false)

	# #4 Active runaway ore carts
	if not _active_ore_carts.is_empty():
		_step_ore_carts(dt)

	# #8 Foundry wheel overdrive / stall
	if _wheel_mode != "NORMAL":
		_step_wheel(dt)

	# #11 Delayed abyss lava splashes
	if not _pending_splashes.is_empty():
		_step_pending_splashes(dt)

	# #12 Crown bounce ticks
	if not _pending_crown_ticks.is_empty():
		_step_pending_crown_ticks(dt)

	# #14 Burning banners
	if not _banners.is_empty():
		_step_banners(dt)

	# #16 Critter sprint scatter & #17 Flume exit / cloak steam
	_step_player_micro_reactivity(dt)

	# #19 Pressure plate depress sync
	_sync_pressure_plates(false)

	# #12 / #20 Track Kael solid cliff tile & swing state quietly
	_record_overseer_solid_tile()


# ==============================================================================
# Public Gameplay Hooks (CONTRACT.md Section 6)
# ==============================================================================

func on_wall_slam(ent: Dictionary, hit_tile: Vector2i, dir: Vector2i, from_player: bool = true) -> bool:
	if not is_active_foundry() or ent.is_empty():
		return false
	var sdir: Vector2i = _cardinal_dir(dir)

	# #1 Blast Furnace slam & linked-pipe BACKDRAFT!
	if _furnaces.has(hit_tile):
		if _is_volatile_ent(ent):
			_trigger_furnace_backdraft(ent, hit_tile, from_player)
			return true
		if str(ent.get("kind", "")) == "MONSTER" and int(ent.get("hp", 0)) > 0:
			_trigger_furnace_kiln_slam(ent, hit_tile, from_player)
			return true

	# #2 Manual Bellows Blast!
	var bpos: Vector2i = _resolve_bellows_pos(hit_tile)
	if bpos != Vector2i(-1, -1):
		if _trigger_bellows_blast(bpos, from_player, ent):
			return true

	# #6 Warplate clang if slammed onto/into it
	if _warplates.has(hit_tile):
		_trigger_warplate_clang(hit_tile, sdir, from_player)

	# #13 Kicked entity slamming into decor on its landing tile
	var ep: Vector2i = _as_vec2i(ent.get("pos", hit_tile))
	if not _is_player_ent(ent):
		_try_smash_decor_at(ep, Vector3(float(sdir.x), 0.25, float(sdir.y)), from_player)

	return false


func on_chasm_drop(ent: Dictionary, drop_tile: Vector2i, last_solid_tile: Vector2i) -> bool:
	if not is_active_foundry():
		return false
	if ent.is_empty():
		return true

	# #12 Remember overseer cliff-rim tile if Kael drops into a chasm
	if _is_overseer_ent(ent) and last_solid_tile != Vector2i(-1, -1):
		_last_overseer_solid_tile = last_solid_tile

	# #8 Waterwheel overdrive / stall when volatile cask or boulder drops near wheel/cascade
	_check_wheel_interaction(ent, drop_tile, true)

	# Deduplicate if both RealTimeController and Main._damage_entity call on_chasm_drop
	if bool(ent.get("_wow_chasm_queued", false)):
		return true
	ent["_wow_chasm_queued"] = true

	var raw_w: Variant = ent.get("wpos", _grid_to_world(drop_tile))
	var wpos: Vector2 = (raw_w as Vector2) if (raw_w is Vector2) else _grid_to_world(drop_tile)
	var pos3: Vector3 = _wpos_to_3d(wpos, _abyss_y)
	pos3.y = _abyss_y
	_pending_splashes.append({
		"timer": ABYSS_SPLASH_DELAY_SEC,
		"tile": drop_tile,
		"wpos": wpos,
		"pos3": pos3,
		"is_volatile": _is_volatile_ent(ent),
	})
	return true


func on_interact_tile(tile: Vector2i) -> bool:
	if not is_active_foundry():
		return false
	var is_wb: bool = _workbench_tiles.has(tile)
	if not is_wb:
		var raw_lms: Variant = m.get("scenic_landmarks")
		if raw_lms is Array:
			for lm_v in raw_lms as Array:
				if lm_v is Dictionary and str((lm_v as Dictionary).get("kind", "")) == "SABOTEUR_WORKBENCH":
					if _as_vec2i((lm_v as Dictionary).get("pos", Vector2i(-1, -1))) == tile:
						is_wb = true
						_workbench_tiles.append(tile)
						break
	if not is_wb:
		return false

	# #3 Interactive Saboteur's Workbench
	var ui_n: Control = _get_wow_ui()
	if ui_n != null and ui_n.has_method("open_blueprint"):
		ui_n.call("open_blueprint", 2.5)

	_play_sfx("ui_modal_open", -6.0)
	_play_sfx("flume_secret_glint", -4.5)

	var pings: Array = _compute_survey_ping_positions()
	_cached_survey_pings = pings
	_survey_pings_active = true
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("set_survey_pings"):
		vfx_n.call("set_survey_pings", pings)

	_debug_counters["workbench_inspects"] = int(_debug_counters.get("workbench_inspects", 0)) + 1
	_debug_counters["survey_pings"] = pings.size()

	if not _workbench_inspected:
		_workbench_inspected = true
		_play_stinger("secret_discovered", -1.5)
		_register_combo("BLUEPRINT SURVEY!")
		_spawn_popup(tile, "SURVEY PINGED (%d)!" % pings.size(), Color("#fde047"))
		var pe: Dictionary = _get_player_ent()
		if not pe.is_empty():
			var hid_wb: String = ""
			if m != null and is_instance_valid(m):
				var hd_wb: Variant = m.get("hero_data")
				if hd_wb is Dictionary:
					hid_wb = str((hd_wb as Dictionary).get("id", "")).strip_edges().to_lower()
			var wb_line: String = "Now I see how they built it."
			match hid_wb:
				"crag_forge", "torvald":
					wb_line = "Bram's smith-mark… he rigged the quench valves before Kael hauled him down."
				"night_veil", "nyx", "wren":
					wb_line = "Someone inside mapped every guard shift… and fled in a hurry."
				"cinder_pact", "vesper":
					wb_line = "Severin bypassed my safety sluices—he's overstoking the deep rift."
				"rime_court", "seraphina", "kiyomi":
					wb_line = "Prism-ward schematics under the kilns… the Council lied about the depth."
			_try_show_bark(pe, wb_line, "hero", "workbench_inspect", true)
	else:
		_spawn_popup(tile, "BLUEPRINT OPENED", Color("#fde047"))
	return true


func on_melee_swing(attacker: Dictionary, target_tiles: Array, aim_dir: Vector2) -> void:
	if not is_active_foundry() or attacker.is_empty():
		return
	var is_player: bool = _is_player_ent(attacker)
	var ap: Vector2i = _as_vec2i(attacker.get("pos", Vector2i(-1, -1)))
	var adir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector2.RIGHT
	var adir_i: Vector2i = _cardinal_dir(Vector2i(int(round(adir.x)), int(round(adir.y))))
	var imp3 := Vector3(adir.x, 0.28, adir.y)

	# #7 Swinging while standing on an active casting bed tempers hero's weapon
	if is_player and _is_hot_casting_bed(ap):
		_grant_tempered_strike(ap)

	for raw_t in target_tiles:
		var tp: Vector2i = _as_vec2i(raw_t)
		if not _is_in_bounds(tp):
			continue
		# #7 Swinging at FORGE_ANVIL
		if is_player:
			var e_at: Dictionary = _get_entity_at(tp)
			if not e_at.is_empty() and str(e_at.get("prop_kind", "")) == "FORGE_ANVIL":
				_grant_tempered_strike(tp)
				_try_tip_bucket_at(tp, adir)
		# #2 Bellows rig slam
		if is_player:
			var bpos: Vector2i = _resolve_bellows_pos(tp)
			if bpos != Vector2i(-1, -1):
				_trigger_bellows_blast(bpos, true, attacker)
		# #4 Derailed cart scatter & loose ore bump
		if _derailed_carts.has(tp):
			_scatter_derailed_cart(tp, adir_i)
		_try_bump_loose_ore(tp, adir_i)
		# #6 Warplate bell-lure clang
		if _warplates.has(tp):
			_trigger_warplate_clang(tp, adir_i, is_player)
		# #13 Smashable decor (crates, barrels, weapon racks)
		_try_smash_decor_at(tp, imp3, is_player)
		# #15 Quench bucket tip-over
		_try_tip_bucket_at(tp, adir)


func consume_tempered_strike(attacker: Dictionary, target: Dictionary, base_dmg: int) -> Dictionary:
	var no_proc: Dictionary = {
		"triggered": false,
		"bonus_dmg": 0,
		"total_dmg": base_dmg,
		"quench_crack": false,
		"ignited": false,
		"label": "",
	}
	if not is_active_foundry():
		return no_proc
	if not _is_player_ent(attacker):
		return no_proc
	if _tempered_charges <= 0 or _tempered_timer <= 0.0:
		return no_proc
	if target.is_empty() or str(target.get("kind", "")) != "MONSTER" or int(target.get("hp", 0)) <= 0:
		return no_proc

	_tempered_charges = 0
	_tempered_timer = 0.0
	_set_player_tempered_visual(false)
	_debug_counters["tempered_procs"] = int(_debug_counters.get("tempered_procs", 0)) + 1

	var tp: Vector2i = _as_vec2i(target.get("pos", Vector2i(-1, -1)))
	var bonus: int = maxi(2, int(round(float(base_dmg) * 0.50)))
	var is_wet: bool = _is_tile_wet(tp)
	var quench_crack: bool = false
	var ignited: bool = false
	var lbl: String = "TEMPERED STRIKE!"
	var vfx_n: Node3D = _get_wow_vfx()
	var wpos: Vector2 = _grid_to_world(tp)

	if is_wet:
		quench_crack = true
		bonus += 4
		lbl = "QUENCH CRACK!"
		_debug_counters["quench_cracks"] = int(_debug_counters.get("quench_cracks", 0)) + 1
		if target.has("shield_dir"):
			target.erase("shield_dir")
		target["armor"] = maxi(0, int(target.get("armor", 0)) - 1)
		target["armor_crack_timer"] = maxf(float(target.get("armor_crack_timer", 0.0)), 5.0)
		target["temp_armor_shred"] = maxi(int(target.get("temp_armor_shred", 0)), 3)
		_set_surface_safe(tp, "STEAM", 0)
		_play_cue_at("quench_crack_shatter", wpos, {"spatial": true, "force": true, "elev_delta": _elev_delta_from_player(tp)})
		if vfx_n != null:
			if vfx_n.has_method("spawn_spark_burst"):
				vfx_n.call("spawn_spark_burst", _tile_to_3d(tp, 1.0), Vector3.UP, 18, Color(0.76, 0.94, 1.0))
			if vfx_n.has_method("spawn_cloak_steam_puff"):
				vfx_n.call("spawn_cloak_steam_puff", _tile_to_3d(tp, 0.9))
		_register_combo("QUENCH CRACK!")
		_spawn_popup(tp, "QUENCH CRACK! (-ARM)", Color("#67e8f9"))
		var qc_ap: Vector2i = _as_vec2i(attacker.get("pos", tp))
		var qc_dir := Vector2(float(tp.x - qc_ap.x), float(tp.y - qc_ap.y))
		qc_dir = qc_dir.normalized() if qc_dir.length_squared() > 0.001 else Vector2(0.0, 1.0)
		_trigger_hitstop(0.040)
		_add_camera_nudge(qc_dir, 4.8)
		var d3_qc: Node3D = _get_diorama()
		if d3_qc != null:
			if d3_qc.has_method("stamp_history_wet"):
				d3_qc.call("stamp_history_wet", wpos, 1.10, 0.75)
			if d3_qc.has_method("stamp_history_scorch"):
				d3_qc.call("stamp_history_scorch", wpos, 0.80, 0.80, 0.45)
	else:
		ignited = true
		target["burning_turns"] = maxi(int(target.get("burning_turns", 0)), 2)
		_ignite_tile(tp, 10, false, {})
		_play_sfx_at("forge", wpos, -4.5, 1.15)
		_play_sfx_at("oil_ignite", wpos, -6.0)
		if vfx_n != null and vfx_n.has_method("spawn_spark_burst"):
			vfx_n.call("spawn_spark_burst", _tile_to_3d(tp, 1.0), Vector3(0.0, 0.9, 0.0), 16, Color(1.0, 0.62, 0.18))
		_register_combo("TEMPERED STRIKE!")
		_spawn_popup(tp, "TEMPERED STRIKE!", Color("#fb923c"))

	return {
		"triggered": true,
		"bonus_dmg": bonus,
		"total_dmg": base_dmg + bonus,
		"quench_crack": quench_crack,
		"ignited": ignited,
		"label": lbl,
	}


func on_dash_or_step(ent: Dictionary, from_tile: Vector2i, to_tile: Vector2i, is_dash: bool) -> void:
	# Note: m.living.on_entity_step_tile is dispatched directly from RealTimeController.gd (and Main.gd turn-based) to avoid double-firing.
	if not is_active_foundry() or ent.is_empty():
		return
	var is_player: bool = _is_player_ent(ent)
	var delta_i: Vector2i = to_tile - from_tile
	var mv2 := Vector2(float(delta_i.x), float(delta_i.y))
	var mv3 := Vector3(mv2.x, 0.25, mv2.y)

	if is_dash:
		_try_smash_decor_at(to_tile, mv3, is_player)
		if is_player:
			_scatter_critters(_tile_to_3d(to_tile), 7.5)
	elif str(ent.get("kind", "")) == "MONSTER" and bool(ent.get("kicked_active", false)):
		_try_smash_decor_at(to_tile, mv3, true)

	if is_player or is_dash:
		_try_tip_bucket_at(to_tile, mv2)
		if is_dash:
			_try_bump_loose_ore(to_tile, _cardinal_dir(delta_i))

	if is_player:
		var wet_now: bool = _is_player_wet_at(to_tile)
		if wet_now:
			_was_wet_player = true
		if _was_wet_player and _is_near_heat_source(to_tile, 2):
			_start_cloak_steam(to_tile)
		elif not wet_now and _cloak_steam_timer <= 0.0 and _get_int("wet_boot_steps", 0) <= 0:
			_was_wet_player = false
		_sync_pressure_plates(false)
	elif bool(ent.get("kicked_active", false)):
		_check_wheel_interaction(ent, to_tile, false)


func on_kick_tile(kicker: Dictionary, tile: Vector2i, dir: Vector2i) -> bool:
	if not is_active_foundry():
		return false
	var from_player: bool = _is_player_ent(kicker)
	var kdir: Vector2i = _cardinal_dir(dir)
	if kdir == Vector2i.ZERO:
		kdir = Vector2i(1, 0)

	# #4 Runaway Ore Cart launch
	if _decor_by_tile.has(tile) and str(_decor_by_tile[tile]) == "ORE_CART" and not _smashed_decor.has(tile):
		_launch_ore_cart(tile, kdir, from_player)
		return true

	# #2 Manual Bellows Blast
	var bpos: Vector2i = _resolve_bellows_pos(tile)
	if bpos != Vector2i(-1, -1):
		if _trigger_bellows_blast(bpos, from_player, kicker):
			return true

	# #6 Hollow Warplate Staging clang
	if _warplates.has(tile):
		if _trigger_warplate_clang(tile, kdir, from_player):
			return true

	# #4 Derailed cart scatter
	if _derailed_carts.has(tile):
		if _scatter_derailed_cart(tile, kdir):
			return true

	# #4 Kick loose ore chunks
	if _try_bump_loose_ore(tile, kdir):
		return true

	# #15 Tip quench bucket
	if _try_tip_bucket_at(tile, Vector2(float(kdir.x), float(kdir.y))):
		return true

	# #13 Smashable decor
	if _try_smash_decor_at(tile, Vector3(float(kdir.x), 0.25, float(kdir.y)), from_player):
		return true

	return false


func on_explosion_or_blast(center: Vector2i, radius: int, is_fire: bool = true, is_heavy: bool = true) -> void:
	if not is_active_foundry() or _in_explosion_hook:
		return
	_in_explosion_hook = true
	var r: int = maxi(1, radius)
	var r_sq: int = r * r + 1
	var from_player: bool = _get_int("_autonomous_env_depth", 0) <= 0
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy > r_sq:
				continue
			var tp: Vector2i = center + Vector2i(dx, dy)
			if not _is_in_bounds(tp):
				continue
			var imp3 := Vector3(float(dx), 0.4, float(dy))
			var imp2 := Vector2(float(dx), float(dy))
			if _decor_by_tile.has(tp) and str(_decor_by_tile[tp]) == "ORE_CART" and not _smashed_decor.has(tp):
				_smash_ore_cart_in_place(tp, imp3)
			else:
				_try_smash_decor_at(tp, imp3, from_player)
			if _derailed_carts.has(tp):
				_scatter_derailed_cart(tp, _cardinal_dir(Vector2i(dx, dy)))
			_try_tip_bucket_at(tp, imp2)
			if is_fire:
				_ignite_banners_near(tp)
			if is_heavy and _ingot_stacks.has(tp):
				_scatter_ingot_stack(tp)

	var c3: Vector3 = _tile_to_3d(center, 1.0)
	_trigger_chain_sway(c3, 1.0 if is_heavy else 0.65)
	_scatter_critters(c3, 9.0)
	var lv_ex: Object = _get_living()
	if lv_ex != null and lv_ex.has_method("on_explosion_or_blast"):
		lv_ex.call("on_explosion_or_blast", center, radius, is_fire, is_heavy)
	_in_explosion_hook = false


func on_fire_at_tile(tile: Vector2i) -> void:
	if not is_active_foundry() or _in_fire_hook:
		return
	_in_fire_hook = true
	_ignite_banners_near(tile)
	var lv_fi: Object = _get_living()
	if lv_fi != null and lv_fi.has_method("on_fire_at_tile"):
		lv_fi.call("on_fire_at_tile", tile)
	_in_fire_hook = false


func on_magnet_pulse(origin_tile: Vector2i, radius: int = 6) -> void:
	if not is_active_foundry():
		return
	var rad_f: float = float(maxi(1, radius))
	var vfx_n: Node3D = _get_wow_vfx()
	var origin3: Vector3 = _tile_to_3d(origin_tile, 0.6)
	var origin_w: Vector2 = _grid_to_world(origin_tile)

	# #6 Yank standing warplate crashing toward origin
	for wk_v in _warplates.keys():
		var wd: Dictionary = _warplates[wk_v] as Dictionary
		if bool(wd.get("toppled", false)):
			continue
		var wt: Vector2i = wd["pos"] as Vector2i
		if Vector2(float(wt.x - origin_tile.x), float(wt.y - origin_tile.y)).length() > rad_f:
			continue
		wd["toppled"] = true
		_debug_counters["warplate_topples"] = int(_debug_counters.get("warplate_topples", 0)) + 1
		var pdir: Vector2i = _cardinal_dir(origin_tile - wt)
		var wt3: Vector3 = _tile_to_3d(wt, 0.7)
		var wt_w: Vector2 = _grid_to_world(wt)
		if vfx_n != null:
			if vfx_n.has_method("hide_decor_tile"):
				vfx_n.call("hide_decor_tile", wt, "WARPLATE_STAGING", Vector3(float(pdir.x), 0.2, float(pdir.y)))
			if m != null and m.diorama_3d != null and m.diorama_3d.has_method("remove_solid_decor_at_tile"):
				m.diorama_3d.call("remove_solid_decor_at_tile", wt)
			if vfx_n.has_method("spawn_bell_ring"):
				vfx_n.call("spawn_bell_ring", wt3, Color(1.0, 0.85, 0.45, 0.85))
			if vfx_n.has_method("spawn_spark_burst"):
				vfx_n.call("spawn_spark_burst", wt3, Vector3(float(pdir.x), 0.3, float(pdir.y)), 12, Color(0.68, 0.86, 1.0))
		_play_cue_at("warplate_topple_crash", wt_w, {"spatial": true, "elev_delta": _elev_delta_from_player(wt)})
		_spawn_popup(wt, "WARPLATE YANKED!", Color("#60a5fa"))
		_register_combo("WARPLATE CRASH!")
		var hit_wp: Dictionary = {}
		for step_i in range(0, 3):
			var ct: Vector2i = wt + pdir * step_i
			if not _is_in_bounds(ct):
				break
			var vic: Dictionary = _get_entity_at(ct)
			if not vic.is_empty() and str(vic.get("kind", "")) == "MONSTER" and int(vic.get("hp", 0)) > 0:
				var vid: String = _ent_uid(vic)
				if not hit_wp.has(vid):
					hit_wp[vid] = true
					_damage_entity(vic, 5, Color("#60a5fa"), "ARMOR CRASH -5!", true)
					if pdir != Vector2i.ZERO:
						_push_entity(vic, pdir, 260.0, 1, 3)

	# #18 Pull loose ingots inward (+2 chip dmg to foes in path)
	if vfx_n != null and vfx_n.has_method("pull_ingots_toward"):
		vfx_n.call("pull_ingots_toward", origin3, rad_f * TILE_3D)

	var pulled_cnt: int = 0
	var per_foe_hits: Dictionary = {}
	var ents: Array = _get_entities()
	for ing_v in _loose_ingots:
		var ing: Dictionary = ing_v as Dictionary
		var it: Vector2i = ing["tile"] as Vector2i
		var seg_a := Vector2(float(it.x), float(it.y))
		var seg_b := Vector2(float(origin_tile.x), float(origin_tile.y))
		var dist_i: float = seg_a.distance_to(seg_b)
		if dist_i > rad_f or dist_i < 0.05:
			continue
		pulled_cnt += 1
		for e_v in ents:
			if not (e_v is Dictionary):
				continue
			var e: Dictionary = e_v as Dictionary
			if str(e.get("kind", "")) != "MONSTER" or int(e.get("hp", 0)) <= 0:
				continue
			var ep: Vector2i = _as_vec2i(e.get("pos", Vector2i(-99, -99)))
			var pt := Vector2(float(ep.x), float(ep.y))
			var closest: Vector2 = Geometry2D.get_closest_point_to_segment(pt, seg_a, seg_b)
			if pt.distance_to(closest) <= 0.85:
				var eid: String = _ent_uid(e)
				var cnt_f: int = int(per_foe_hits.get(eid, 0))
				if cnt_f < 3:
					per_foe_hits[eid] = cnt_f + 1
					_damage_entity(e, 2, Color("#93c5fd"), "INGOT ZIP -2!", true)
		ing["tile"] = origin_tile
		ing["wpos"] = origin_w
		ing["pos3"] = origin3

	if pulled_cnt > 0:
		_debug_counters["ingots_pulled"] = int(_debug_counters.get("ingots_pulled", 0)) + pulled_cnt
		_play_cue_at("ingot_magnet_zip", origin_w, {"spatial": true, "elev_delta": _elev_delta_from_player(origin_tile)})
		_play_sfx_at("magnet_pulse", origin_w, -6.0)
		if vfx_n != null and vfx_n.has_method("spawn_spark_burst"):
			vfx_n.call("spawn_spark_burst", origin3, Vector3.UP, 14, Color(0.65, 0.85, 1.0))


func on_piston_slam(ob: Dictionary, from_env: bool) -> void:
	if not is_active_foundry() or ob.is_empty():
		return
	var op: Vector2i = _as_vec2i(ob.get("pos", Vector2i(-1, -1)))
	if not _is_in_bounds(op):
		return
	var op_w: Vector2 = _grid_to_world(op)
	var op3: Vector3 = _tile_to_3d(op, 0.05)
	var near_p: bool = _is_near_player_env(op_w, from_env)

	# #17 Puddle ripples on WET tiles within 5 t
	if near_p:
		var ripple_pts: Array = []
		for dy in range(-5, 6):
			for dx in range(-5, 6):
				if dx * dx + dy * dy > 25:
					continue
				var rp: Vector2i = op + Vector2i(dx, dy)
				if _is_in_bounds(rp) and _is_tile_wet(rp):
					ripple_pts.append(_tile_to_3d(rp, 0.04))
		if not ripple_pts.is_empty():
			var vfx_r: Node3D = _get_wow_vfx()
			if vfx_r != null and vfx_r.has_method("spawn_puddle_ripples"):
				vfx_r.call("spawn_puddle_ripples", ripple_pts, op3)
			_debug_counters["puddle_ripples"] = int(_debug_counters.get("puddle_ripples", 0)) + ripple_pts.size()
		_scatter_critters(op3, 7.5)
		_trigger_chain_sway(op3, 0.50)

	# #9 Elemental multipliers — skip autonomous idle slams unless player acted or altered this tile
	var altered_d: Dictionary = _get_dict("player_altered_tiles")
	if from_env and not _player_acted() and not altered_d.has(op):
		return

	# #9a WET -> STEAM PRESS! 3x3
	if _is_tile_wet(op):
		_trigger_piston_steam_press(op, op_w, from_env, near_p)

	# #9b OIL_CASK -> OIL GEYSER! 5x5 cross / #9c PRISM -> PRISM SHATTER! 4-way starburst
	var ents_copy: Array = _get_entities().duplicate()
	for e_v in ents_copy:
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v as Dictionary
		if int(e.get("hp", 0)) <= 0 or str(e.get("kind", "")) != "PROP":
			continue
		var ep: Vector2i = _as_vec2i(e.get("pos", Vector2i(-99, -99)))
		var ew: Vector2 = _ent_wpos(e)
		if ep != op and ew.distance_squared_to(op_w) > 32.0 * 32.0:
			continue
		var pk: String = str(e.get("prop_kind", ""))
		if pk == "OIL_CASK" and not bool(e.get("ruptured", false)):
			_trigger_piston_oil_geyser(e, op, op_w, from_env, near_p)
		elif pk == "PRISM" and not bool(e.get("dead_handled", false)):
			_trigger_piston_prism_shatter(e, op, op_w, from_env, near_p)


func on_piston_jammed(ob: Dictionary) -> void:
	if not is_active_foundry() or ob.is_empty():
		return
	var op: Vector2i = _as_vec2i(ob.get("pos", Vector2i(-1, -1)))
	if not _is_in_bounds(op):
		return
	if not _player_acted():
		return
	var guard: Dictionary = _find_nearest_guard(op, 9.0, false)
	if not guard.is_empty():
		_try_show_bark(guard, "The press is jammed!", "guard", "guard_piston_jam", false)


func on_saw_contact(ob: Dictionary, ent: Dictionary, blade_tile: Vector2i, move_dir: Vector2i) -> bool:
	if not is_active_foundry() or ent.is_empty():
		return false
	# Never break player riding on saw_chasm_ride or any entity riding this saw platform!
	if _is_player_ent(ent):
		return false
	var oid: String = str(ob.get("id", ""))
	if oid != "" and str(ent.get("platform_id", "")) == oid:
		return false

	var pk: String = str(ent.get("prop_kind", ""))
	var sdir: Vector2i = _cardinal_dir(move_dir)
	if sdir == Vector2i.ZERO:
		sdir = Vector2i(1, 0)
	var bw: Vector2 = _grid_to_world(blade_tile)
	var b3: Vector3 = _tile_to_3d(blade_tile, 0.45)

	# #5a OIL_CASK -> SAWN IN HALF! 6-tile directional oil spray (skip raw explosion)
	if pk == "OIL_CASK":
		if bool(ent.get("ruptured", false)):
			return true
		_consume_prop_silently(ent)
		var ignite_seed: Vector2i = Vector2i(-1, -1)
		var oil_slick_d: Dictionary = _get_dict("oil_slick")
		var surfaces_d: Dictionary = _get_dict("surfaces")
		for step_i in range(0, 6):
			var tp: Vector2i = blade_tile + sdir * step_i
			if not _is_in_bounds(tp):
				break
			if _is_wall(tp) or _is_closed_door(tp):
				break
			if _is_chasm(tp):
				continue
			var cur_s: String = str(surfaces_d.get(tp, ""))
			var e_at: Dictionary = _get_entity_at(tp)
			if cur_s == "BURNING" or _get_dict("burning_oil_water").has(tp) or (not e_at.is_empty() and str(e_at.get("prop_kind", "")) == "BRAZIER"):
				ignite_seed = tp
			if cur_s == "WET":
				oil_slick_d[tp] = int(oil_slick_d.get(tp, 0)) + 2
				_set_surface_safe(tp, "WET", int(_get_dict("liquid_volume").get(tp, 2)))
			else:
				_set_surface_safe(tp, "OIL", 2)
		if ignite_seed != Vector2i(-1, -1) and m.has_method("_ignite_connected_oil"):
			m.call("_ignite_connected_oil", ignite_seed, 13)
		_register_combo("SAWN IN HALF!")
		_spawn_popup(blade_tile, "SAWN IN HALF!", Color("#a855f7"))
		_play_sfx_at("cask_shatter", bw, -5.0)
		_play_sfx_at("oil", bw, -5.5)
		var vfx_s: Node3D = _get_wow_vfx()
		if vfx_s != null and vfx_s.has_method("spawn_spark_burst"):
			vfx_s.call("spawn_spark_burst", b3, Vector3(float(sdir.x), 0.35, float(sdir.y)), 12, Color(0.68, 0.38, 0.85))
		_debug_counters["saw_cask_splits"] = int(_debug_counters.get("saw_cask_splits", 0)) + 1
		return true

	# #5b BOULDER / FORGE_ANVIL -> GRINDSTONE! sparks igniting adjacent oil/gas
	if pk in ["BOULDER", "FORGE_ANVIL"]:
		var cd_key: String = "%s_%s" % [oid, _ent_uid(ent)]
		if float(_saw_grind_cds.get(cd_key, 0.0)) > 0.0:
			return false
		_saw_grind_cds[cd_key] = SAW_GRIND_CD_SEC
		var from_env: bool = float(ent.get("player_touched_t", 0.0)) <= 0.0 and not _player_acted()
		var near_p: bool = _is_near_player_env(bw, from_env)
		var vfx_g: Node3D = _get_wow_vfx()
		if vfx_g != null and vfx_g.has_method("spawn_spark_burst"):
			vfx_g.call("spawn_spark_burst", b3, Vector3(float(sdir.x), 0.65, float(sdir.y)), 18, Color(1.0, 0.94, 0.70))
		var check_tiles: Array[Vector2i] = [blade_tile]
		for d4 in DIRS4:
			check_tiles.append(blade_tile + d4)
		var air_gases_d: Dictionary = _get_dict("air_gases")
		var surfaces_g: Dictionary = _get_dict("surfaces")
		var oil_sl_g: Dictionary = _get_dict("oil_slick")
		var oil_fl_g: Dictionary = _get_dict("oil_film")
		for ct in check_tiles:
			if not _is_in_bounds(ct):
				continue
			if air_gases_d.has(ct) and m.has_method("_detonate_explosive_gas"):
				m.call("_detonate_explosive_gas", ct, 12)
			elif str(surfaces_g.get(ct, "")) == "OIL" or oil_sl_g.has(ct) or oil_fl_g.has(ct):
				if m.has_method("_ignite_connected_oil"):
					m.call("_ignite_connected_oil", ct, 12)
		if near_p:
			if not from_env:
				_register_combo("GRINDSTONE!")
			_spawn_popup(blade_tile, "GRINDSTONE!", Color("#fde047"))
			_play_sfx_at("boulder_spark", bw, -5.0)
			_play_sfx_at("parry", bw, -7.5, 1.18)
		_debug_counters["saw_grindstones"] = int(_debug_counters.get("saw_grindstones", 0)) + 1
		return false

	return false


func on_bellows_overstoke(ob: Dictionary) -> void:
	if not is_active_foundry():
		return
	var op: Vector2i = _as_vec2i(ob.get("pos", Vector2i.ZERO))
	_trigger_chain_sway(_tile_to_3d(op, 1.5), 1.0)
	_masterwork_overstoke_done = true
	_try_complete_masterwork_cast()
	if not _bark_once_flags.has("thermal_shock_lore"):
		_bark_once_flags["thermal_shock_lore"] = true
		var ui_ts: Control = _get_wow_ui()
		if ui_ts != null and ui_ts.has_method("show_overlook_whisper"):
			ui_ts.call("show_overlook_whisper", "Cold quench shatters superheated volcanic obsidian faster than steel ever could.")

	# #20 Kael Over-Stoke pre-alert bark
	var kael: Dictionary = _find_living_overseer()
	if not kael.is_empty() and str(kael.get("alert", "UNWARY")) == "UNWARY":
		_try_show_bark(kael, "Who touched the upper damper?! My Colossus—!", "kael", "kael_overstoke", true)


func on_saboteur_pulley(ob: Dictionary) -> void:
	if not is_active_foundry():
		return
	var op: Vector2i = _as_vec2i(ob.get("pos", Vector2i.ZERO))
	_trigger_chain_sway(_tile_to_3d(op, 1.0), 0.55)
	# #20 Kael grotto-flank bark
	var kael: Dictionary = _find_living_overseer()
	if not kael.is_empty():
		_try_show_bark(kael, "How—?! The sluice drop?!", "kael", "kael_grotto", true)


func on_ladle_dropped(center: Vector2i, chand_id: String = "") -> void:
	if not is_active_foundry():
		return
	var _unused_id: String = chand_id
	_trigger_chain_sway(_tile_to_3d(center, 1.4), 0.95)
	_scatter_critters(_tile_to_3d(center, 0.5), 9.0)

	# #10 Masterwork Cast half-trigger when ladle drops within 4.5 t of COLOSSUS_MOLD
	if _colossus_mold_tile != Vector2i(-1, -1):
		var dist_m: float = Vector2(float(center.x - _colossus_mold_tile.x), float(center.y - _colossus_mold_tile.y)).length()
		if dist_m <= 4.5:
			_masterwork_ladle_done = true
			if _get_bool("furnace_overstoked", false) or _get_bool("thermal_shock_triggered", false):
				_masterwork_overstoke_done = true
			_try_complete_masterwork_cast()

	# #20 Check if Kael was struck by the ladle drop and survived
	var kael: Dictionary = _find_living_overseer()
	if not kael.is_empty():
		var kp: Vector2i = _as_vec2i(kael.get("pos", Vector2i(-99, -99)))
		if Vector2(float(kp.x - center.x), float(kp.y - center.y)).length() <= 2.2:
			_kael_ladle_hit = true
			_try_show_bark(kael, "You spilled my *best* pour!", "kael", "kael_ladle_hit", true)


func on_thermal_shock(tile: Vector2i) -> void:
	if not is_active_foundry():
		return
	_trigger_chain_sway(_tile_to_3d(tile, 1.2), 0.85)
	_masterwork_overstoke_done = true
	_try_complete_masterwork_cast()
	if not _bark_once_flags.has("thermal_shock_lore"):
		_bark_once_flags["thermal_shock_lore"] = true
		var ui_ts: Control = _get_wow_ui()
		if ui_ts != null and ui_ts.has_method("show_overlook_whisper"):
			ui_ts.call("show_overlook_whisper", "Cold quench shatters superheated volcanic obsidian faster than steel ever could.")

	# #20 lockhouse_warden bark if slag vault gate melted behind their back
	var warden: Dictionary = _find_living_entity_by_id("lockhouse_warden")
	if not warden.is_empty():
		_try_show_bark(warden, "Wait—where's the gate?!", "guard", "warden_gate", true)
	var lv_ts: Object = _get_living()
	if lv_ts != null and lv_ts.has_method("on_thermal_shock"):
		lv_ts.call("on_thermal_shock", tile)


func on_seal_lock_released(ob: Dictionary, remaining_locks: int) -> void:
	if not is_active_foundry():
		return
	var op: Vector2i = _as_vec2i(ob.get("pos", Vector2i.ZERO))
	_trigger_chain_sway(_tile_to_3d(op, 1.0), 0.70)

	# #23 Victory-state world shift on final seal lock released
	if remaining_locks <= 0 and not _victory_shift_active:
		_victory_shift_active = true
		_debug_counters["victory_shifts"] = int(_debug_counters.get("victory_shifts", 0)) + 1
		var d3: Node3D = _get_diorama()
		if d3 != null and d3.has_method("set_victory_world_shift"):
			d3.call("set_victory_world_shift", true)
		var exit_t: Vector2i = _as_vec2i(m.get("stairs_pos"))
		var exit3: Vector3 = _tile_to_3d(exit_t, 0.8)
		var vfx_n: Node3D = _get_wow_vfx()
		if vfx_n != null and vfx_n.has_method("set_victory_ember_draft"):
			vfx_n.call("set_victory_ember_draft", true, exit3)
		_play_sfx("bellows_overstoke", -5.0, 0.88)
		_play_sfx("winch_clack", -5.5, 0.90)
		if not _get_bool("exit_unsealed_announced", false):
			var living_ov: Array = m.call("get_living_overseers") as Array if m.has_method("get_living_overseers") else []
			_play_stinger("exit_unsealed" if living_ov.is_empty() else "seal_lock_released", -1.5)
		_add_shake(6.5)
		_trigger_chain_sway(exit3, 1.0)


func on_overseer_slain(ent: Dictionary, cause: String = "", last_solid_tile: Vector2i = Vector2i(-1, -1)) -> void:
	if not is_active_foundry() or ent.is_empty():
		return
	if not _is_overseer_ent(ent):
		return

	# #12 Hide head crown on rig
	_set_rig_hook(ent, "set_crown_visible", false)
	var lv_ov: Object = _get_living()
	if lv_ov != null and lv_ov.has_method("on_overseer_slain"):
		lv_ov.call("on_overseer_slain", ent)

	# #20 Kael ladle / clean / no-swing kill bark + FORGEMASTER'S IRONY!
	var cause_u: String = cause.to_upper()
	var is_ladle: bool = cause_u.contains("LADLE") or cause_u.contains("CHANDELIER") or bool(ent.get("_last_hit_by_ladle", false)) or _kael_ladle_hit
	var clean_kill: bool = not bool(ent.get("damaged_by_player_weapon", false))
	var ep: Vector2i = _as_vec2i(ent.get("pos", Vector2i.ZERO))
	if bool(ent.get("_has_swung", false)):
		_kael_swung = true
	if is_ladle or clean_kill or not _kael_swung:
		_try_show_bark(ent, "…not the… mold…", "kael", "kael_death_irony", true)
		_register_combo("FORGEMASTER'S IRONY!")
		_spawn_popup(ep, "FORGEMASTER'S IRONY!", Color("#fde047"))
	else:
		_try_show_bark(ent, "Don't… unlatch… the lower lift…", "kael", "kael_death_warn", true)

	# #12 Launch clattering crown (once per floor)
	if not _crown_dropped:
		_crown_dropped = true
		_debug_counters["crown_drops"] = int(_debug_counters.get("crown_drops", 0)) + 1
		var solid_t: Vector2i = last_solid_tile
		if solid_t == Vector2i(-1, -1):
			solid_t = _last_overseer_solid_tile
		if not _is_solid_floor_tile(solid_t):
			if _is_solid_floor_tile(ep):
				solid_t = ep
			else:
				solid_t = _find_nearest_solid_floor(ep, 6)
		if solid_t == Vector2i(-1, -1):
			solid_t = ep
		_crown_land_tile = solid_t
		_spawn_popup(solid_t, "🔑 KAEL'S BULKHEAD SIGNET DROPPED!", Color("#fde047"))

		var start3: Vector3 = _tile_to_3d(ep, 1.9)
		var land3: Vector3 = _tile_to_3d(solid_t, 0.04)
		if _is_chasm(ep) and solid_t != ep:
			start3 = land3.lerp(start3, 0.35) + Vector3(0.0, 1.4, 0.0)

		var vfx_n: Node3D = _get_wow_vfx()
		if vfx_n != null and vfx_n.has_method("launch_overseer_crown"):
			vfx_n.call("launch_overseer_crown", start3, land3)

		var land_w: Vector2 = _grid_to_world(solid_t)
		_pending_crown_ticks.append({
			"timer": 0.42,
			"wpos": land_w,
			"pitch": 1.28,
			"pos3": land3,
			"first": true,
		})
		_pending_crown_ticks.append({
			"timer": 0.74,
			"wpos": land_w,
			"pitch": 1.38,
			"pos3": land3,
			"first": false,
		})


func on_entity_damaged(ent: Dictionary, dmg: int, label_txt: String) -> void:
	if not is_active_foundry() or ent.is_empty() or dmg <= 0:
		return
	var lbl_u: String = label_txt.to_upper()
	var is_alive: bool = int(ent.get("hp", 0)) > 0

	# #20 Kael survives ladle drop
	if _is_overseer_ent(ent) and (lbl_u.contains("LADLE") or lbl_u.contains("CHANDELIER")):
		_kael_ladle_hit = true
		if is_alive:
			_try_show_bark(ent, "You spilled my *best* pour!", "kael", "kael_ladle_hit", true)
		return

	# #20 POWDER_BEARER panic when burning/lit
	if is_alive and (str(ent.get("archetype", "")) == "POWDER_BEARER" or bool(ent.get("volatile_keg", false))):
		if lbl_u.contains("FIRE") or lbl_u.contains("BURN") or lbl_u.contains("SCORCH") or lbl_u.contains("KILN") or int(ent.get("fuse_turns", 0)) > 0:
			var from_env: bool = _get_int("_autonomous_env_depth", 0) > 0
			if not from_env or _is_near_player_env(_ent_wpos(ent), true):
				_try_show_bark(ent, "No, no, NO—!", "panic", "", false)


func on_entity_sliding(ent: Dictionary, next_tile: Vector2i, dir: Vector2i) -> void:
	if not is_active_foundry() or ent.is_empty():
		return
	var sdir: Vector2i = _cardinal_dir(dir)
	var imp3 := Vector3(float(sdir.x), 0.25, float(sdir.y))
	var imp2 := Vector2(float(sdir.x), float(sdir.y))
	var is_monster: bool = str(ent.get("kind", "")) == "MONSTER"
	var pk: String = str(ent.get("prop_kind", ""))

	# #13 Kicked foe or boulder smashes decor along slide
	if is_monster or pk == "BOULDER":
		if _is_in_bounds(next_tile):
			_try_smash_decor_at(next_tile, imp3, true)
			_try_tip_bucket_at(next_tile, imp2)
			if _derailed_carts.has(next_tile):
				_scatter_derailed_cart(next_tile, sdir)

	# #8 Sliding volatile cask or boulder near waterwheel
	if _is_volatile_ent(ent) or pk == "BOULDER":
		_check_wheel_interaction(ent, next_tile, false)

	# #20 POWDER_BEARER sliding panic toward fire / chasm / furnace
	if is_monster and (str(ent.get("archetype", "")) == "POWDER_BEARER" or bool(ent.get("volatile_keg", false))):
		var danger_ahead: bool = int(ent.get("fuse_turns", 0)) > 0
		if not danger_ahead:
			var probes: Array[Vector2i] = [next_tile, next_tile + sdir]
			var surfaces_d: Dictionary = _get_dict("surfaces")
			for pr in probes:
				if not _is_in_bounds(pr):
					continue
				if _is_chasm(pr) or _furnaces.has(pr) or str(surfaces_d.get(pr, "")) == "BURNING" or _is_hot_casting_bed(pr):
					danger_ahead = true
					break
		if danger_ahead:
			_try_show_bark(ent, "No, no, NO—!", "panic", "", false)


func on_grotto_catch(hero: Dictionary) -> void:
	if not is_active_foundry():
		return
	_debug_counters["grotto_punches"] = int(_debug_counters.get("grotto_punches", 0)) + 1
	var d3: Node3D = _get_diorama()
	if d3 != null and d3.has_method("trigger_grotto_catch_punch"):
		d3.call("trigger_grotto_catch_punch")
	if m.has_method("trigger_impact_flash"):
		m.call("trigger_impact_flash", 0.75, 0.14)
	_play_sfx("flume_secret_enter", -4.5)
	_play_sfx("flume_secret_glint", -4.0)

	var pe: Dictionary = hero if not hero.is_empty() else _get_player_ent()
	var hp_t: Vector2i = _as_vec2i(pe.get("pos", Vector2i(-1, -1)))
	var is_wet: bool = _was_wet_player or _was_flume_riding or _is_player_wet_at(hp_t)
	if is_wet:
		_was_wet_player = true
		_start_cloak_steam(hp_t)


func on_anvil_shattered(tile: Vector2i) -> void:
	if not is_active_foundry():
		return
	# #18 Scatter nearby ingot stacks within 3 t
	for ik_v in _ingot_stacks.keys():
		if ik_v is Vector2i:
			var it: Vector2i = ik_v as Vector2i
			if Vector2(float(it.x - tile.x), float(it.y - tile.y)).length() <= 3.0:
				_scatter_ingot_stack(it)
	_trigger_chain_sway(_tile_to_3d(tile, 0.8), 0.90)

	# #20 Nearby guard bark
	var guard: Dictionary = _find_nearest_guard(tile, 10.0, false)
	if not guard.is_empty():
		_try_show_bark(guard, "He *broke* the anvil?!", "guard", "guard_anvil", true)


func on_brazier_snuffed(tile: Vector2i) -> void:
	if not is_active_foundry():
		return
	# #20 Hitman ? curiosity glance
	_notify_nearby_guard_curiosity(tile, 6.0)


func on_ledge_teeter(ent: Dictionary, active: bool) -> void:
	if not is_active_foundry() or ent.is_empty():
		return
	_set_rig_hook(ent, "set_ledge_teeter", active)
	var eid: String = _ent_uid(ent)
	if active:
		if not _teetering_ids.has(eid):
			_teetering_ids[eid] = true
			var wpos: Vector2 = _ent_wpos(ent)
			var arch: String = str(ent.get("archetype", ""))
			_play_sfx_at("ledge_teeter", wpos, -5.5)
			if arch in ["GOBLIN", "POWDER_BEARER", "MARKSMAN"]:
				_play_sfx_at("bark_goblin", wpos, -7.0)
	else:
		_teetering_ids.erase(eid)


func is_hot_casting_bed(tile: Vector2i) -> bool:
	if not _is_in_bounds(tile):
		return false
	return _is_hot_casting_bed(tile)


func add_temp_casting_bed(tile: Vector2i, duration: float) -> void:
	if m == null or not is_instance_valid(m) or not _is_in_bounds(tile) or duration <= 0.0:
		return
	var qcb: Dictionary = _get_dict("quenched_casting_beds")
	var hcb: Dictionary = _get_dict("hot_casting_beds")
	var lmt: Dictionary = _get_dict("ladle_molten_timers")
	qcb.erase(tile)
	hcb[tile] = true
	var is_perm: bool = m.has_method("is_permanent_casting_bed") and bool(m.call("is_permanent_casting_bed", tile))
	if not is_perm:
		lmt[tile] = maxf(float(lmt.get(tile, 0.0)), duration)


func get_conductive_warplate_tiles() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not is_active_foundry():
		return out
	for wk_v in _warplates.keys():
		var wd: Dictionary = _warplates[wk_v] as Dictionary
		if not bool(wd.get("toppled", false)):
			out.append(wd["pos"] as Vector2i)
	return out


func preview_kick_payoff(target: Dictionary, start_tile: Vector2i, end_tile: Vector2i, dir: Vector2i, path_tiles: Array) -> Dictionary:
	if not is_active_foundry():
		return {}
	var kdir: Vector2i = _cardinal_dir(dir)
	var pk: String = str(target.get("prop_kind", ""))
	var is_vol: bool = _is_volatile_ent(target)
	var is_monster: bool = str(target.get("kind", "")) == "MONSTER"
	var is_heavy_metal: bool = pk in ["BOULDER", "FORGE_ANVIL"]

	# 1) Direct kick on an ORE_CART
	if (target.is_empty() or pk == "") and _decor_by_tile.has(start_tile) and str(_decor_by_tile[start_tile]) == "ORE_CART" and not _smashed_decor.has(start_tile):
		return {"label": "RUNAWAY CART!", "color": Color("#fbbf24")}

	# 2) BLAST_FURNACE impact
	var f_hit: Vector2i = Vector2i(-1, -1)
	if _furnaces.has(end_tile):
		f_hit = end_tile
	elif kdir != Vector2i.ZERO and _furnaces.has(end_tile + kdir):
		f_hit = end_tile + kdir
	if f_hit != Vector2i(-1, -1):
		if is_vol:
			return {"label": "PIPE BACKDRAFT!", "color": Color("#f97316")}
		if is_monster:
			return {"label": "INTO THE KILN!", "color": Color("#fb923c")}

	# 3) BELLOWS_RIG slam
	if _resolve_bellows_pos(end_tile) != Vector2i(-1, -1) or (kdir != Vector2i.ZERO and _resolve_bellows_pos(end_tile + kdir) != Vector2i(-1, -1)):
		return {"label": "STOKE BLAST!", "color": Color("#7dd3fc")}
	if target.is_empty() and _resolve_bellows_pos(start_tile) != Vector2i(-1, -1):
		return {"label": "STOKE BLAST!", "color": Color("#7dd3fc")}

	# 4) SAW_TRACK contact along path
	if pk == "OIL_CASK" or is_heavy_metal:
		var saw_tiles: Dictionary = _collect_saw_lane_tiles()
		if not saw_tiles.is_empty():
			var hit_saw: bool = saw_tiles.has(end_tile)
			if not hit_saw:
				for raw_pt in path_tiles:
					if saw_tiles.has(_as_vec2i(raw_pt)):
						hit_saw = true
						break
			if hit_saw:
				if pk == "OIL_CASK":
					return {"label": "OIL SPLIT!", "color": Color("#a855f7")}
				return {"label": "GRINDSTONE!", "color": Color("#fde047")}

	# 5) Chasm -> LAVA PLUNGE!
	if not target.is_empty() and _is_in_bounds(end_tile) and _is_chasm(end_tile):
		return {"label": "LAVA PLUNGE!", "color": Color("#f97316")}

	return {}


func get_debug_state() -> Dictionary:
	var burned_count: int = 0
	var burning_count: int = 0
	for bn_v in _banners:
		var bst: String = str((bn_v as Dictionary).get("state", "INTACT"))
		if bst == "BURNED":
			burned_count += 1
		elif bst == "BURNING":
			burning_count += 1
	var tipped_buckets: int = 0
	for bk_v in _quench_buckets:
		if bool((bk_v as Dictionary).get("tipped", false)):
			tipped_buckets += 1
	var toppled_warplates: int = 0
	for wk_v in _warplates.keys():
		if bool((_warplates[wk_v] as Dictionary).get("toppled", false)):
			toppled_warplates += 1
	var links_copy: Dictionary = {}
	for fk_v in _furnace_links.keys():
		links_copy[fk_v] = (_furnace_links[fk_v] as Array[Vector2i]).duplicate()
	return {
		"is_active": is_active_foundry(),
		"abyss_y": _abyss_y,
		"furnace_count": _furnaces.size(),
		"furnace_links": links_copy,
		"bellows_count": _bellows.size(),
		"workbench_inspected": _workbench_inspected,
		"survey_pings_active": _survey_pings_active,
		"survey_ping_count": _cached_survey_pings.size(),
		"decor_remaining": _decor_by_tile.size(),
		"decor_smashed_count": _smashed_decor.size(),
		"active_ore_carts": _active_ore_carts.size(),
		"loose_ore_chunks": _loose_ore_chunks.size(),
		"warplate_count": _warplates.size(),
		"warplate_toppled": toppled_warplates,
		"tempered_charges": _tempered_charges,
		"tempered_timer": _tempered_timer,
		"wheel_mode": _wheel_mode,
		"wheel_timer": _wheel_timer,
		"colossus_mold_tile": _colossus_mold_tile,
		"masterwork_overstoke_done": _masterwork_overstoke_done,
		"masterwork_ladle_done": _masterwork_ladle_done,
		"masterwork_cast_done": _masterwork_cast_done,
		"pending_splashes": _pending_splashes.size(),
		"pending_crown_ticks": _pending_crown_ticks.size(),
		"crown_dropped": _crown_dropped,
		"crown_land_tile": _crown_land_tile,
		"banner_count": _banners.size(),
		"banners_burning": burning_count,
		"banners_burned": burned_count,
		"bucket_count": _quench_buckets.size(),
		"buckets_tipped": tipped_buckets,
		"cloak_steam_timer": _cloak_steam_timer,
		"ingot_stack_count": _ingot_stacks.size(),
		"loose_ingot_count": _loose_ingots.size(),
		"plate_states": _plate_states.duplicate(),
		"victory_shift_active": _victory_shift_active,
		"counters": _debug_counters.duplicate(),
	}


# ==============================================================================
# Floor Scan & wow_data Ingestion
# ==============================================================================

func _scan_host_floor() -> void:
	var raw_lms: Variant = m.get("scenic_landmarks")
	if raw_lms is Array:
		for lm_v in raw_lms as Array:
			if not (lm_v is Dictionary):
				continue
			var lm: Dictionary = lm_v as Dictionary
			var kind: String = str(lm.get("kind", ""))
			var pos: Vector2i = _as_vec2i(lm.get("pos", Vector2i(-1, -1)))
			if pos == Vector2i(-1, -1):
				continue
			if FOUNDRY_LANDMARK_SENTINELS.has(kind):
				_has_foundry_landmarks = true
			match kind:
				"BLAST_FURNACE":
					var fdir: Vector2i = _cardinal_dir(_as_vec2i(lm.get("dir", Vector2i(0, 1)), Vector2i(0, 1)))
					if fdir == Vector2i.ZERO:
						fdir = Vector2i(0, 1)
					_furnaces[pos] = {"pos": pos, "dir": fdir, "front": pos + fdir}
				"BELLOWS_RIG":
					var bdir: Vector2i = _cardinal_dir(_as_vec2i(lm.get("dir", Vector2i(0, 1)), Vector2i(0, 1)))
					if bdir == Vector2i.ZERO:
						bdir = Vector2i(0, 1)
					var front_p: Vector2i = (pos + Vector2i(0, 1)) if _is_wall(pos) else pos
					_bellows[pos] = {"pos": pos, "dir": bdir, "front": front_p, "cd": 0.0}
					if front_p != pos:
						_bellows_front_to_pos[front_p] = pos
				"SABOTEUR_WORKBENCH":
					if not _workbench_tiles.has(pos):
						_workbench_tiles.append(pos)
				"ORE_RAIL":
					_ore_rails[pos] = true
				"DERAILED_CART":
					if not _derailed_carts.has(pos):
						_derailed_carts[pos] = {"pos": pos, "scattered": false}
				"WARPLATE_STAGING":
					if not _warplates.has(pos):
						_warplates[pos] = {"pos": pos, "toppled": false, "cd": 0.0}
				"INGOT_STACK":
					if not _ingot_stacks.has(pos):
						_ingot_stacks[pos] = {"pos": pos, "scattered": false}
				"FOUNDRY_WHEEL", "MOLTEN_CASCADE":
					if not _wheel_tiles.has(pos):
						_wheel_tiles.append(pos)
				"COLOSSUS_MOLD":
					_colossus_mold_tile = pos
					if _colossus_mold_pos == Vector3.ZERO:
						_colossus_mold_pos = _tile_to_3d(pos, 0.0)

	var raw_obs: Variant = m.get("obstacles")
	if raw_obs is Array:
		for ob_v in raw_obs as Array:
			if ob_v is Dictionary and str((ob_v as Dictionary).get("kind", "")) == "FORGE_PISTON":
				_has_foundry_landmarks = true
				break

	# Scan 2D floor_nodes sprites and optional direct m.decor_props array as headless fallback
	var art_obj: Variant = m.get("art")
	var t_crate: Variant = art_obj.get("decor_crate_tex") if art_obj != null else null
	var t_barrels: Variant = art_obj.get("decor_barrels_tex") if art_obj != null else null
	var t_rack: Variant = art_obj.get("decor_rack_tex") if art_obj != null else null
	var t_ocart: Variant = art_obj.get("decor_ore_cart_tex") if art_obj != null else null
	var raw_fn: Variant = m.get("floor_nodes")
	if raw_fn is Dictionary and art_obj != null:
		for fp_v in (raw_fn as Dictionary).keys():
			if not (fp_v is Vector2i):
				continue
			var fp: Vector2i = fp_v as Vector2i
			if _smashed_decor.has(fp) or _decor_by_tile.has(fp):
				continue
			var arr_v: Variant = (raw_fn as Dictionary)[fp]
			if not (arr_v is Array):
				continue
			for item in arr_v as Array:
				if is_instance_valid(item) and item is Sprite2D:
					var sp_tex: Texture2D = (item as Sprite2D).texture
					if sp_tex == null:
						continue
					if t_ocart != null and sp_tex == t_ocart:
						_decor_by_tile[fp] = "ORE_CART"
					elif t_crate != null and sp_tex == t_crate:
						_decor_by_tile[fp] = "CRATE_STACK"
					elif t_barrels != null and sp_tex == t_barrels:
						_decor_by_tile[fp] = "SUPPLY_BARRELS"
					elif t_rack != null and sp_tex == t_rack:
						_decor_by_tile[fp] = "WEAPON_RACK"

	var raw_dp: Variant = m.get("decor_props")
	if raw_dp is Array:
		for dp_v in raw_dp as Array:
			if dp_v is Dictionary:
				var dp: Dictionary = dp_v as Dictionary
				var dpos: Vector2i = _as_vec2i(dp.get("pos", Vector2i(-1, -1)))
				var dkind: String = str(dp.get("kind", ""))
				if dpos != Vector2i(-1, -1) and dkind != "" and not _smashed_decor.has(dpos):
					_decor_by_tile[dpos] = dkind


func _ingest_wow_data(wow_data: Dictionary, preserve_state: bool) -> void:
	if wow_data.has("is_foundry"):
		_wow_data_is_foundry = bool(wow_data["is_foundry"])
	if wow_data.has("abyss_y"):
		_abyss_y = float(wow_data["abyss_y"])

	var raw_dkt: Variant = wow_data.get("decor_kind_by_tile")
	if raw_dkt is Dictionary and not (raw_dkt as Dictionary).is_empty():
		_decor_by_tile.clear()
		for tk_v in (raw_dkt as Dictionary).keys():
			var tp: Vector2i = _as_vec2i(tk_v)
			if tp != Vector2i(-1, -1) and not _smashed_decor.has(tp):
				_decor_by_tile[tp] = str((raw_dkt as Dictionary)[tk_v])

	var raw_oce: Variant = wow_data.get("ore_cart_entries")
	if raw_oce is Dictionary:
		for ok_v in (raw_oce as Dictionary).keys():
			var op: Vector2i = _as_vec2i(ok_v)
			if op != Vector2i(-1, -1) and not _smashed_decor.has(op):
				_decor_by_tile[op] = "ORE_CART"

	var raw_wp: Variant = wow_data.get("warplate_tiles")
	if raw_wp is Array:
		for wv in raw_wp as Array:
			var wp: Vector2i = _as_vec2i(wv)
			if wp != Vector2i(-1, -1) and not _warplates.has(wp):
				_warplates[wp] = {"pos": wp, "toppled": false, "cd": 0.0}

	var raw_is: Variant = wow_data.get("ingot_stack_tiles")
	if raw_is is Array:
		for iv in raw_is as Array:
			var ip: Vector2i = _as_vec2i(iv)
			if ip != Vector2i(-1, -1) and not _ingot_stacks.has(ip):
				_ingot_stacks[ip] = {"pos": ip, "scattered": false}

	var raw_dc: Variant = wow_data.get("derailed_cart_tiles")
	if raw_dc is Array:
		for dv in raw_dc as Array:
			var dp: Vector2i = _as_vec2i(dv)
			if dp != Vector2i(-1, -1) and not _derailed_carts.has(dp):
				_derailed_carts[dp] = {"pos": dp, "scattered": false}

	if wow_data.has("colossus_mold_tile"):
		var cmt: Vector2i = _as_vec2i(wow_data["colossus_mold_tile"])
		if cmt != Vector2i(-1, -1):
			_colossus_mold_tile = cmt
	if wow_data.has("colossus_mold_pos") and wow_data["colossus_mold_pos"] is Vector3:
		var cmp: Vector3 = wow_data["colossus_mold_pos"] as Vector3
		if cmp != Vector3.ZERO:
			_colossus_mold_pos = cmp

	var raw_qb: Variant = wow_data.get("quench_bucket_entries")
	if raw_qb is Array and not (raw_qb as Array).is_empty():
		var prev_tipped: Dictionary = {}
		if preserve_state:
			for old_b_v in _quench_buckets:
				var old_b: Dictionary = old_b_v as Dictionary
				if bool(old_b.get("tipped", false)):
					prev_tipped[old_b["anvil_tile"] as Vector2i] = true
		_quench_buckets.clear()
		var qb_arr: Array = raw_qb as Array
		for qi in range(qb_arr.size()):
			if not (qb_arr[qi] is Dictionary):
				continue
			var qd: Dictionary = qb_arr[qi] as Dictionary
			var at: Vector2i = _as_vec2i(qd.get("anvil_tile", Vector2i(-1, -1)))
			var bt: Vector2i = _as_vec2i(qd.get("tile", at))
			_quench_buckets.append({
				"idx": qi,
				"anvil_tile": at,
				"tile": bt,
				"tipped": prev_tipped.has(at),
			})

	var raw_bn: Variant = wow_data.get("banner_mmi_entries")
	if raw_bn is Array and not (raw_bn as Array).is_empty():
		var prev_bstate: Dictionary = {}
		var prev_btimer: Dictionary = {}
		if preserve_state:
			for old_bn_v in _banners:
				var old_bn: Dictionary = old_bn_v as Dictionary
				var obt: Vector2i = old_bn["tile"] as Vector2i
				prev_bstate[obt] = str(old_bn.get("state", "INTACT"))
				prev_btimer[obt] = float(old_bn.get("timer", 0.0))
		_banners.clear()
		var bn_arr: Array = raw_bn as Array
		for bi in range(bn_arr.size()):
			if not (bn_arr[bi] is Dictionary):
				continue
			var bd: Dictionary = bn_arr[bi] as Dictionary
			var btile: Vector2i = _as_vec2i(bd.get("tile", Vector2i(-1, -1)))
			var bpos3: Vector3 = (bd["pos"] as Vector3) if (bd.get("pos") is Vector3) else _tile_to_3d(btile, 1.8)
			_banners.append({
				"idx": bi,
				"tile": btile,
				"state": str(prev_bstate.get(btile, "INTACT")),
				"timer": float(prev_btimer.get(btile, 0.0)),
				"pos3": bpos3,
			})


func _ensure_fallback_quench_buckets() -> void:
	if not _quench_buckets.is_empty():
		return
	var idx: int = 0
	for e_v in _get_entities():
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v as Dictionary
		if str(e.get("kind", "")) != "PROP" or str(e.get("prop_kind", "")) != "FORGE_ANVIL":
			continue
		var ap: Vector2i = _as_vec2i(e.get("pos", Vector2i(-1, -1)))
		if ap == Vector2i(-1, -1) or _get_elev(ap) < 1:
			continue
		var bt: Vector2i = ap + Vector2i(-1, 0)
		if not _is_in_bounds(bt) or _is_wall(bt) or _is_chasm(bt):
			bt = ap
		_quench_buckets.append({
			"idx": idx,
			"anvil_tile": ap,
			"tile": bt,
			"tipped": false,
		})
		idx += 1


func _build_furnace_link_graph() -> void:
	_furnace_links.clear()
	var keys: Array[Vector2i] = []
	for fk_v in _furnaces.keys():
		if fk_v is Vector2i:
			var fk: Vector2i = fk_v as Vector2i
			keys.append(fk)
			var empty_arr: Array[Vector2i] = []
			_furnace_links[fk] = empty_arr
	var n: int = keys.size()
	for i in range(n):
		var a: Vector2i = keys[i]
		for j in range(i + 1, n):
			var b: Vector2i = keys[j]
			var aligned_x: bool = (a.x == b.x and absi(a.y - b.y) <= FURNACE_LINK_MAX_TILES)
			var aligned_y: bool = (a.y == b.y and absi(a.x - b.x) <= FURNACE_LINK_MAX_TILES)
			if aligned_x or aligned_y:
				(_furnace_links[a] as Array[Vector2i]).append(b)
				(_furnace_links[b] as Array[Vector2i]).append(a)


# ==============================================================================
# Feature Helpers
# ==============================================================================

func _trigger_furnace_kiln_slam(ent: Dictionary, furnace_tile: Vector2i, _from_player: bool) -> void:
	var fd: Dictionary = _furnaces[furnace_tile] as Dictionary
	var fdir: Vector2i = fd["dir"] as Vector2i
	var front: Vector2i = fd["front"] as Vector2i
	var front_w: Vector2 = _grid_to_world(front)
	_register_combo("INTO THE KILN!")
	_debug_counters["furnace_slams"] = int(_debug_counters.get("furnace_slams", 0)) + 1

	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null:
		if vfx_n.has_method("spawn_furnace_cone"):
			vfx_n.call("spawn_furnace_cone", _tile_to_3d(front, 0.9), Vector3(float(fdir.x), 0.0, float(fdir.y)), 2.5 * TILE_3D)
		if vfx_n.has_method("spawn_spark_burst"):
			vfx_n.call("spawn_spark_burst", _tile_to_3d(front, 0.8), Vector3(float(fdir.x), 0.5, float(fdir.y)), 16, Color(1.0, 0.58, 0.16))
	var d3: Node3D = _get_diorama()
	if d3 != null and d3.has_method("spawn_fire_engulf_3d"):
		d3.call("spawn_fire_engulf_3d", front, 2)

	ent["burning_turns"] = maxi(int(ent.get("burning_turns", 0)), 2)
	var ep: Vector2i = _as_vec2i(ent.get("pos", front))
	_damage_entity(ent, 6, Color("#fb923c"), "INTO THE KILN! -6", true)
	_ignite_tile(ep if _is_in_bounds(ep) else front, 8, false, {})
	_play_sfx_at("bellows_overstoke", front_w, -5.5)
	_play_sfx_at("oil_ignite", front_w, -6.5)
	_add_shake(5.4)
	_trigger_hitstop(0.036)
	var kiln_dir := Vector2(float(fdir.x), float(fdir.y))
	_add_camera_nudge(kiln_dir.normalized() if kiln_dir.length_squared() > 0.001 else Vector2(0.0, 1.0), 4.5)
	if d3 != null and d3.has_method("stamp_history_scorch"):
		d3.call("stamp_history_scorch", front_w, 0.95, 0.85, 0.85)


func _trigger_furnace_backdraft(ent: Dictionary, furnace_tile: Vector2i, from_player: bool) -> void:
	_register_combo("BACKDRAFT!")
	_debug_counters["backdrafts"] = int(_debug_counters.get("backdrafts", 0)) + 1

	# Prevent recursive cask/keg detonation before firing blast
	ent["ruptured"] = true
	ent["keg_detonated"] = true
	if str(ent.get("prop_kind", "")) == "OIL_CASK":
		_consume_prop_silently(ent)

	var safe_tiles: Dictionary = _safe_tiles_for_player() if from_player else {}

	# BFS connected component across overhead steam pipes
	var component: Array[Vector2i] = []
	var visited: Dictionary = {furnace_tile: true}
	var queue: Array[Vector2i] = [furnace_tile]
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		component.append(cur)
		if _furnace_links.has(cur):
			var nbrs: Array[Vector2i] = _furnace_links[cur] as Array[Vector2i]
			for nb in nbrs:
				if not visited.has(nb):
					visited[nb] = true
					queue.append(nb)

	var vfx_n: Node3D = _get_wow_vfx()
	var d3_bd: Node3D = _get_diorama()
	var is_linked: bool = component.size() > 1
	var cone_hit_ids: Dictionary = {}
	var bd_nudge_dir := Vector2(0.0, 1.0)
	if _furnaces.has(furnace_tile):
		var orig_fd: Vector2i = (_furnaces[furnace_tile] as Dictionary)["dir"] as Vector2i
		if orig_fd != Vector2i.ZERO:
			bd_nudge_dir = Vector2(float(orig_fd.x), float(orig_fd.y)).normalized()

	for ft in component:
		var fd: Dictionary = _furnaces[ft] as Dictionary
		var fdir: Vector2i = fd["dir"] as Vector2i
		var front: Vector2i = fd["front"] as Vector2i
		var perp := Vector2i(-fdir.y, fdir.x)
		var front_w: Vector2 = _grid_to_world(front)
		var front3: Vector3 = _tile_to_3d(front, 0.9)

		if vfx_n != null and vfx_n.has_method("spawn_furnace_cone"):
			vfx_n.call("spawn_furnace_cone", front3, Vector3(float(fdir.x), 0.0, float(fdir.y)), 4.0 * TILE_3D)
		var fwd_tp: Vector2i = front + fdir
		var blast_center: Vector2i = fwd_tp if (_is_in_bounds(fwd_tp) and not _is_wall(fwd_tp) and not _is_chasm(fwd_tp)) else front
		if _is_in_bounds(blast_center) and not _is_wall(blast_center) and not _is_chasm(blast_center) and m.has_method("_trigger_fire_explosion"):
			var blast_safe: Dictionary = safe_tiles.duplicate()
			for bdy in range(-1, 2):
				for bdx in range(-1, 2):
					var bwt: Vector2i = blast_center + Vector2i(bdx, bdy)
					if not _is_wall(bwt):
						continue
					var behind_front: bool = ((bwt.x - front.x) * fdir.x + (bwt.y - front.y) * fdir.y) < 0
					var adj_furnace: bool = absi(bwt.x - ft.x) <= 1 and absi(bwt.y - ft.y) <= 1
					if _furnaces.has(bwt) or behind_front or adj_furnace:
						blast_safe[bwt] = true
			m.call("_trigger_fire_explosion", blast_center, 1, 8, 1, blast_safe)

		for step_i in range(0, 4):
			var c_tp: Vector2i = front + fdir * step_i
			if not _is_in_bounds(c_tp) or _is_wall(c_tp) or _is_closed_door(c_tp):
				break
			var spread: int = 0 if step_i == 0 else 1
			for side in range(-spread, spread + 1):
				var tp: Vector2i = c_tp + perp * side
				if not _is_in_bounds(tp) or _is_wall(tp) or _is_chasm(tp) or _is_closed_door(tp):
					continue
				if safe_tiles.has(tp):
					continue
				_ignite_tile(tp, 10, false, safe_tiles)
				var outside_blast: bool = absi(tp.x - blast_center.x) > 1 or absi(tp.y - blast_center.y) > 1
				if outside_blast:
					var vic: Dictionary = _get_entity_at(tp)
					if not vic.is_empty() and str(vic.get("kind", "")) == "MONSTER" and int(vic.get("hp", 0)) > 0:
						if from_player and _is_player_ent(vic):
							continue
						var vid: String = _ent_uid(vic)
						if not cone_hit_ids.has(vid):
							cone_hit_ids[vid] = true
							vic["burning_turns"] = maxi(int(vic.get("burning_turns", 0)), 2)
							_damage_entity(vic, 8, Color("#fb923c"), "BACKDRAFT -8!", true)

		_spawn_popup(front, "PIPE BACKDRAFT!" if is_linked else "BACKDRAFT!", Color("#f97316"))
		_play_sfx_at("bellows_overstoke", front_w, -4.0)
		_play_sfx_at("oil_ignite", front_w, -5.0)
		_play_sfx_at("boom", front_w, -5.5)
		_trigger_chain_sway(front3, 1.0)
		_scatter_critters(front3, 9.0)
		if d3_bd != null and d3_bd.has_method("stamp_history_scorch"):
			d3_bd.call("stamp_history_scorch", front_w + Vector2(float(fdir.x), float(fdir.y)) * (TILE_SIZE * 0.65), 1.35 if is_linked else 1.15, 0.92, 0.95)

	_add_shake(7.2)
	_trigger_hitstop(0.048 if is_linked else 0.040)
	_add_camera_nudge(bd_nudge_dir, 6.5 if is_linked else 5.2)

	# Finish consuming the volatile entity if it wasn't already cleared by the blast
	if int(ent.get("hp", 0)) > 0 and not bool(ent.get("dead_handled", false)):
		_damage_entity(ent, 999, Color("#f97316"), "BACKDRAFT!")


func _resolve_bellows_pos(tile: Vector2i) -> Vector2i:
	if _bellows.has(tile):
		return tile
	if _bellows_front_to_pos.has(tile):
		return _bellows_front_to_pos[tile] as Vector2i
	return Vector2i(-1, -1)


func _trigger_bellows_blast(bpos: Vector2i, from_player: bool, _trigger_ent: Dictionary = {}) -> bool:
	var rpos: Vector2i = _resolve_bellows_pos(bpos)
	if rpos == Vector2i(-1, -1):
		return false
	var bd: Dictionary = _bellows[rpos] as Dictionary
	if float(bd.get("cd", 0.0)) > 0.0:
		return false
	bd["cd"] = BELLOWS_COOLDOWN_SEC

	var origin: Vector2i = bd["front"] as Vector2i
	var gdir: Vector2i = bd["dir"] as Vector2i
	if gdir == Vector2i.ZERO or _is_wall(origin + gdir):
		var fallbacks: Array[Vector2i] = [Vector2i(0, 1), -gdir, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]
		for fb in fallbacks:
			if fb != Vector2i.ZERO and _is_in_bounds(origin + fb) and not _is_wall(origin + fb):
				gdir = fb
				break
	if gdir == Vector2i.ZERO:
		gdir = Vector2i(0, 1)

	var origin_w: Vector2 = _grid_to_world(origin)
	var origin3: Vector3 = _tile_to_3d(origin, 0.7)
	var d3: Node3D = _get_diorama()
	if d3 != null and d3.has_method("trigger_bellows_slam"):
		d3.call("trigger_bellows_slam", rpos)
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null:
		if vfx_n.has_method("spawn_bellows_gust"):
			vfx_n.call("spawn_bellows_gust", origin3, Vector3(float(gdir.x), 0.0, float(gdir.y)), 4.0 * TILE_3D)
		if vfx_n.has_method("spawn_spark_burst"):
			vfx_n.call("spawn_spark_burst", origin3, Vector3(float(gdir.x), 0.3, float(gdir.y)), 12, Color(0.86, 0.94, 1.0))

	_play_sfx_at("whoosh_bellows", origin_w, -4.5)
	_play_sfx_at("wind", origin_w, -6.0)
	_register_combo("STOKE BLAST!")
	_spawn_popup(origin, "STOKE BLAST!", Color("#7dd3fc"))
	_debug_counters["bellows_blasts"] = int(_debug_counters.get("bellows_blasts", 0)) + 1

	var safe_tiles: Dictionary = _safe_tiles_for_player() if from_player else {}
	var perp := Vector2i(-gdir.y, gdir.x)
	var elem: Variant = m.get("elemental")
	var surfaces_d: Dictionary = _get_dict("surfaces")
	var air_gases_d: Dictionary = _get_dict("air_gases")
	var burn_ow_d: Dictionary = _get_dict("burning_oil_water")
	var pushed_ids: Dictionary = {}
	var fan_targets: Array[Vector2i] = []

	for step_i in range(0, 4):
		var tp: Vector2i = origin + gdir * step_i
		if not _is_in_bounds(tp) or _is_wall(tp) or _is_closed_door(tp):
			break
		if air_gases_d.has(tp) and elem != null and elem.has_method("push_air_gases_in_dir"):
			elem.call("push_air_gases_in_dir", tp, gdir, 0)
		var cs: String = str(surfaces_d.get(tp, ""))
		if cs == "OIL" and elem != null and elem.has_method("displace_liquid_outward"):
			var disp_res: Variant = elem.call("displace_liquid_outward", tp, gdir, "OIL")
			if disp_res is Dictionary and bool((disp_res as Dictionary).get("ignited", false)):
				var dp_i: Vector2i = _as_vec2i((disp_res as Dictionary).get("pos", tp + gdir))
				if m.has_method("_ignite_connected_oil"):
					m.call("_ignite_connected_oil", dp_i, 12)
		if cs == "BURNING" or burn_ow_d.has(tp):
			fan_targets.append(tp + gdir)
			fan_targets.append(tp + perp)
			fan_targets.append(tp - perp)

		var sweep_tiles: Array[Vector2i] = [tp]
		if step_i >= 2:
			sweep_tiles.append(tp + perp)
			sweep_tiles.append(tp - perp)
		for st in sweep_tiles:
			if not _is_in_bounds(st) or _is_wall(st) or safe_tiles.has(st):
				continue
			var vic: Dictionary = _get_entity_at(st)
			if vic.is_empty() or int(vic.get("hp", 0)) <= 0:
				continue
			if from_player and _is_player_ent(vic):
				continue
			var vk: String = str(vic.get("kind", ""))
			if vk == "PROP":
				var vpk: String = str(vic.get("prop_kind", ""))
				if vpk in ["STATUE", "FORGE_ANVIL", "SHRINE"] or bool(vic.get("immovable", false)):
					continue
			elif vk != "MONSTER":
				continue
			var vid: String = _ent_uid(vic)
			if not pushed_ids.has(vid):
				pushed_ids[vid] = true
				_push_entity(vic, gdir, 340.0, 2, 3)

	# Super-fan any fire found in front
	for ft in fan_targets:
		if _is_in_bounds(ft) and not _is_wall(ft) and not _is_chasm(ft) and not _is_closed_door(ft) and not safe_tiles.has(ft):
			_ignite_tile(ft, 8, false, safe_tiles)

	_trigger_chain_sway(origin3, 0.70)
	_scatter_critters(origin3, 8.0)
	return true


func _compute_survey_ping_positions() -> Array:
	var seen: Dictionary = {}
	var out: Array = []
	var walls_d: Dictionary = _get_dict("walls")
	for wp_v in walls_d.keys():
		if wp_v is Vector2i and str(walls_d[wp_v]) == "CRACKED_WALL":
			var wp: Vector2i = wp_v as Vector2i
			if not seen.has(wp):
				seen[wp] = true
				out.append(_tile_to_3d(wp, 0.14))

	var raw_obs: Variant = m.get("obstacles")
	if raw_obs is Array:
		for ob_v in raw_obs as Array:
			if not (ob_v is Dictionary):
				continue
			var ob: Dictionary = ob_v as Dictionary
			if bool(ob.get("destroyed", false)):
				continue
			var ok: String = str(ob.get("kind", ""))
			if (ok == "SLAG_SEALED_GATE" and not bool(ob.get("is_open", false))) or ok == "BELLOWS_DAMPER":
				var op: Vector2i = _as_vec2i(ob.get("pos", Vector2i(-1, -1)))
				if op != Vector2i(-1, -1) and not seen.has(op):
					seen[op] = true
					out.append(_tile_to_3d(op, 0.12))

	var raw_ch: Variant = m.get("chandeliers")
	if raw_ch is Array:
		for ch_v in raw_ch as Array:
			if not (ch_v is Dictionary):
				continue
			var ch: Dictionary = ch_v as Dictionary
			if bool(ch.get("dropped", false)):
				continue
			var wnp: Vector2i = _as_vec2i(ch.get("winch_pos", Vector2i(-1, -1)))
			if wnp != Vector2i(-1, -1) and not seen.has(wnp):
				seen[wnp] = true
				out.append(_tile_to_3d(wnp, 0.10))

	var traps_d: Dictionary = _get_dict("traps")
	for tp_v in traps_d.keys():
		if not (tp_v is Vector2i) or not (traps_d[tp_v] is Dictionary):
			continue
		var tr: Dictionary = traps_d[tp_v] as Dictionary
		if str(tr.get("kind", "")) == "PRESSURE_PLATE" and not bool(tr.get("disarmed", false)):
			var pp: Vector2i = tp_v as Vector2i
			if not seen.has(pp):
				seen[pp] = true
				out.append(_tile_to_3d(pp, 0.08))

	return out


func _launch_ore_cart(tile: Vector2i, rdir: Vector2i, from_player: bool) -> void:
	_decor_by_tile.erase(tile)
	_smashed_decor[tile] = "ORE_CART"
	_hide_2d_decor_sprites(tile, "ORE_CART")

	var on_rail: bool = _ore_rails.has(tile) or _ore_rails.has(tile + rdir) or _ore_rails.has(tile - rdir)
	var cart_slot: String = "_ore_cart_%d" % _ore_cart_audio_seq
	_ore_cart_audio_seq += 1
	var cart: Dictionary = {
		"origin_tile": tile,
		"cur_tile": tile,
		"dir": rdir,
		"from_player": from_player,
		"on_rail": on_rail,
		"steps_taken": 0,
		"max_steps": 8 if on_rail else 4,
		"off_rail_rem": 3,
		"frac": 0.0,
		"speed_tps": 9.5 if on_rail else 7.2,
		"hit_ids": {},
		"loop_slot": cart_slot,
	}
	_active_ore_carts.append(cart)
	_debug_counters["carts_launched"] = int(_debug_counters.get("carts_launched", 0)) + 1
	_register_combo("RUNAWAY CART!")
	_spawn_popup(tile, "RUNAWAY CART!", Color("#fbbf24"))
	var tw: Vector2 = _grid_to_world(tile)
	_play_cue_at("crane_hook_latch", tw, {"spatial": true, "gain_db": -2.5, "pitch_mult": 0.90, "elev_delta": _elev_delta_from_player(tile)})
	var sfx_oc: Node = _get_sfx()
	if sfx_oc != null and sfx_oc.has_method("upsert_loop"):
		sfx_oc.call("upsert_loop", cart_slot, "loop_ore_cart_rail", tw, -7.5, 1.0 if on_rail else 0.88, true, "World_SFX")
		_active_ore_cart_loops[cart_slot] = true
	_scatter_critters(_tile_to_3d(tile), 8.0)


func _step_ore_carts(dt: float) -> void:
	var vfx_n: Node3D = _get_wow_vfx()
	var traps_d: Dictionary = _get_dict("traps")
	for i in range(_active_ore_carts.size() - 1, -1, -1):
		var cart: Dictionary = _active_ore_carts[i] as Dictionary
		var rdir: Vector2i = cart["dir"] as Vector2i
		var cur_t: Vector2i = cart["cur_tile"] as Vector2i
		var frac: float = float(cart["frac"]) + float(cart["speed_tps"]) * dt
		var crashed: bool = false
		var crash_tile: Vector2i = cur_t
		var into_chasm: bool = false

		while frac >= 1.0 and not crashed:
			var nt: Vector2i = cur_t + rdir
			if not _is_in_bounds(nt) or _is_wall(nt) or _is_closed_door(nt):
				crashed = true
				crash_tile = cur_t
				break
			if _is_chasm(nt):
				crashed = true
				crash_tile = nt
				into_chasm = true
				break
			if _get_elev(nt) > _get_elev(cur_t) and not _has_ramp_between(cur_t, nt):
				crashed = true
				crash_tile = cur_t
				break

			# Check collision with DERAILED_CART
			if _derailed_carts.has(nt):
				cur_t = nt
				_scatter_derailed_cart(nt, rdir)
				crashed = true
				crash_tile = nt
				break

			# Check entity collisions on nt
			var occ: Dictionary = _get_entity_at(nt)
			if not occ.is_empty() and int(occ.get("hp", 0)) > 0:
				var ok: String = str(occ.get("kind", ""))
				if ok == "MONSTER":
					var oid: String = _ent_uid(occ)
					var hids: Dictionary = cart["hit_ids"] as Dictionary
					if not hids.has(oid):
						hids[oid] = true
						_damage_entity(occ, 6, Color("#fbbf24"), "ORE CART -6!", true)
						_push_entity(occ, rdir, 360.0, 2, 4)
						_play_sfx_at("iron_wall_clank", _grid_to_world(nt), -5.0)
						_debug_counters["cart_hits"] = int(_debug_counters.get("cart_hits", 0)) + 1
				elif ok == "PROP":
					var opk: String = str(occ.get("prop_kind", ""))
					if opk == "OIL_CASK":
						if m.has_method("_rupture_oil_cask_at"):
							m.call("_rupture_oil_cask_at", occ, nt, false)
						crashed = true
						crash_tile = cur_t
						break
					elif opk == "BOULDER":
						_push_entity(occ, rdir, 320.0, 2, 4)
						crashed = true
						crash_tile = cur_t
						break
					else:
						crashed = true
						crash_tile = cur_t
						break

			# Advance tile
			cur_t = nt
			frac -= 1.0
			cart["cur_tile"] = cur_t
			cart["steps_taken"] = int(cart["steps_taken"]) + 1

			# Smash non-cart decor along path
			_try_smash_decor_at(cur_t, Vector3(float(rdir.x), 0.25, float(rdir.y)), bool(cart["from_player"]))
			_try_tip_bucket_at(cur_t, Vector2(float(rdir.x), float(rdir.y)))

			# Trip PRESSURE_PLATE
			if traps_d.has(cur_t) and traps_d[cur_t] is Dictionary:
				var tr: Dictionary = traps_d[cur_t] as Dictionary
				if str(tr.get("kind", "")) == "PRESSURE_PLATE" and not bool(tr.get("disarmed", false)):
					if m.has_method("_check_trap_trigger"):
						m.call("_check_trap_trigger", cur_t, {"kind": "PROP", "prop_kind": "BOULDER", "pos": cur_t, "hp": 10})
					var d3_p: Node3D = _get_diorama()
					if d3_p != null and d3_p.has_method("set_pressure_plate_depressed"):
						d3_p.call("set_pressure_plate_depressed", cur_t, true)
					_plate_states[cur_t] = true

			if bool(cart["on_rail"]) and not _ore_rails.has(cur_t) and not _derailed_carts.has(cur_t + rdir):
				cart["off_rail_rem"] = int(cart["off_rail_rem"]) - 1
				if int(cart["off_rail_rem"]) <= 0:
					crashed = true
					crash_tile = cur_t
					break

			if int(cart["steps_taken"]) >= int(cart["max_steps"]):
				crashed = true
				crash_tile = cur_t
				break

		if crashed:
			_crash_ore_cart(cart, crash_tile, into_chasm)
			_active_ore_carts.remove_at(i)
		else:
			cart["frac"] = frac
			var c_slot: String = str(cart.get("loop_slot", "_ore_cart_%d" % i))
			var nt_snd: Vector2i = cur_t + rdir
			var cw_a: Vector2 = _grid_to_world(cur_t)
			var cw_b: Vector2 = _grid_to_world(nt_snd) if (_is_in_bounds(nt_snd) and not _is_wall(nt_snd)) else cw_a
			var cw_now: Vector2 = cw_a.lerp(cw_b, clampf(frac, 0.0, 1.0))
			var sfx_ocs: Node = _get_sfx()
			if sfx_ocs != null and sfx_ocs.has_method("upsert_loop"):
				var on_r_s: bool = bool(cart.get("on_rail", false))
				sfx_ocs.call("upsert_loop", c_slot, "loop_ore_cart_rail", cw_now, -7.5, 1.02 if on_r_s else 0.88, true, "World_SFX")
				_active_ore_cart_loops[c_slot] = true
			if vfx_n != null and vfx_n.has_method("update_ore_cart"):
				var nt_vis: Vector2i = cur_t + rdir
				var p_a: Vector3 = _tile_to_3d(cur_t, 0.0)
				var p_b: Vector3 = _tile_to_3d(nt_vis, 0.0) if (_is_in_bounds(nt_vis) and not _is_wall(nt_vis)) else p_a
				var p3: Vector3 = p_a.lerp(p_b, clampf(frac, 0.0, 1.0))
				var yaw: float = atan2(-float(rdir.y), float(rdir.x))
				var wobble: float = sin(_sim_time * 32.0 + float(i)) * 0.045
				vfx_n.call("update_ore_cart", cart["origin_tile"] as Vector2i, p3, yaw, wobble)


func _crash_ore_cart(cart: Dictionary, crash_tile: Vector2i, into_chasm: bool) -> void:
	var c_slot: String = str(cart.get("loop_slot", ""))
	if not c_slot.is_empty():
		var sfx_occ: Node = _get_sfx()
		if sfx_occ != null and sfx_occ.has_method("stop_loop"):
			sfx_occ.call("stop_loop", c_slot, 0.10)
		_active_ore_cart_loops.erase(c_slot)
	var rdir: Vector2i = cart["dir"] as Vector2i
	var c3: Vector3 = _tile_to_3d(crash_tile, 0.25)
	var cw: Vector2 = _grid_to_world(crash_tile)
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("hide_ore_cart"):
		vfx_n.call("hide_ore_cart", cart["origin_tile"] as Vector2i, c3, Vector3(float(rdir.x), 0.3, float(rdir.y)))
	_debug_counters["carts_crashed"] = int(_debug_counters.get("carts_crashed", 0)) + 1

	if into_chasm:
		var pos_ab: Vector3 = _wpos_to_3d(cw, _abyss_y)
		pos_ab.y = _abyss_y
		_pending_splashes.append({
			"timer": ABYSS_SPLASH_DELAY_SEC,
			"tile": crash_tile,
			"wpos": cw,
			"pos3": pos_ab,
			"is_volatile": false,
		})
	else:
		_play_cue_at("ore_cart_crash", cw, {"spatial": true, "force": true, "elev_delta": _elev_delta_from_player(crash_tile)})
		_play_sfx_at("pillar_crumble", cw, -9.5)
		_add_shake(4.2)
		_register_loose_ore_chunks(crash_tile, 3)

	_trigger_chain_sway(c3, 0.65)
	_scatter_critters(c3, 8.0)


func _smash_ore_cart_in_place(tile: Vector2i, imp3: Vector3) -> void:
	_decor_by_tile.erase(tile)
	_smashed_decor[tile] = "ORE_CART"
	_hide_2d_decor_sprites(tile, "ORE_CART")
	var c3: Vector3 = _tile_to_3d(tile, 0.25)
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("hide_ore_cart"):
		vfx_n.call("hide_ore_cart", tile, c3, imp3)
	_play_sfx_at("wood_collapse", _grid_to_world(tile), -5.5)
	_register_loose_ore_chunks(tile, 3)
	_debug_counters["decor_smashed"] = int(_debug_counters.get("decor_smashed", 0)) + 1


func _scatter_derailed_cart(tile: Vector2i, _dir: Vector2i) -> bool:
	if not _derailed_carts.has(tile):
		return false
	var dc: Dictionary = _derailed_carts[tile] as Dictionary
	if bool(dc.get("scattered", false)):
		return false
	dc["scattered"] = true
	_debug_counters["derailed_scatters"] = int(_debug_counters.get("derailed_scatters", 0)) + 1
	var p3: Vector3 = _tile_to_3d(tile, 0.35)
	var pw: Vector2 = _grid_to_world(tile)
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("spawn_ore_scatter"):
		vfx_n.call("spawn_ore_scatter", p3, 10)
	_play_sfx_at("iron_wall_clank", pw, -5.0)
	_play_sfx_at("pillar_crumble", pw, -6.0)
	_spawn_popup(tile, "ORE SCATTERED!", Color("#fbbf24"))
	_register_loose_ore_chunks(tile, 4)
	_scatter_critters(p3, 7.0)
	return true


func _register_loose_ore_chunks(center: Vector2i, count: int) -> void:
	var offsets: Array[Vector2i] = [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var added: int = 0
	for off in offsets:
		if added >= count:
			break
		var tp: Vector2i = center + off
		if not _is_solid_floor_tile(tp):
			continue
		if _loose_ore_chunks.size() >= MAX_LOOSE_ORE_CHUNKS:
			_loose_ore_chunks.remove_at(0)
		_loose_ore_chunks.append({
			"tile": tp,
			"wpos": _grid_to_world(tp),
			"pos3": _tile_to_3d(tp, 0.14),
		})
		added += 1


func _try_bump_loose_ore(tile: Vector2i, dir: Vector2i) -> bool:
	var bdir: Vector2i = _cardinal_dir(dir)
	if bdir == Vector2i.ZERO:
		bdir = Vector2i(1, 0)
	var bumped: bool = false
	var dst_tile: Vector2i = tile
	for chunk_v in _loose_ore_chunks:
		var chunk: Dictionary = chunk_v as Dictionary
		if (chunk["tile"] as Vector2i) == tile:
			var nt: Vector2i = tile + bdir
			if _is_solid_floor_tile(nt):
				chunk["tile"] = nt
				chunk["wpos"] = _grid_to_world(nt)
				chunk["pos3"] = _tile_to_3d(nt, 0.14)
				dst_tile = nt
			bumped = true
	if bumped:
		_debug_counters["ore_bumps"] = int(_debug_counters.get("ore_bumps", 0)) + 1
		var p3: Vector3 = _tile_to_3d(dst_tile, 0.25)
		var vfx_n: Node3D = _get_wow_vfx()
		if vfx_n != null:
			if vfx_n.has_method("spawn_spark_burst"):
				vfx_n.call("spawn_spark_burst", p3, Vector3(float(bdir.x), 0.35, float(bdir.y)), 6, Color(1.0, 0.80, 0.36))
			if vfx_n.has_method("spawn_ore_scatter"):
				vfx_n.call("spawn_ore_scatter", p3, 2)
		_play_sfx_at("boulder_spark", _grid_to_world(dst_tile), -7.5, 1.15)
	return bumped


func _trigger_warplate_clang(tile: Vector2i, hit_dir: Vector2i, from_player: bool) -> bool:
	if not _warplates.has(tile):
		return false
	var wd: Dictionary = _warplates[tile] as Dictionary
	if bool(wd.get("toppled", false)) or float(wd.get("cd", 0.0)) > 0.0:
		return false
	wd["cd"] = WARPLATE_CLANG_CD_SEC
	_debug_counters["warplate_clangs"] = int(_debug_counters.get("warplate_clangs", 0)) + 1
	var p3: Vector3 = _tile_to_3d(tile, 0.85)
	var pw: Vector2 = _grid_to_world(tile)
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null:
		if vfx_n.has_method("spawn_bell_ring"):
			vfx_n.call("spawn_bell_ring", p3, Color(1.0, 0.85, 0.45, 0.85))
		if vfx_n.has_method("spawn_spark_burst"):
			vfx_n.call("spawn_spark_burst", p3, Vector3(float(hit_dir.x), 0.3, float(hit_dir.y)), 8, Color(0.95, 0.86, 0.58))
	_play_cue_at("warplate_bell_toll", pw, {"spatial": true, "force": true, "elev_delta": _elev_delta_from_player(tile)})
	_spawn_popup(tile, "HOLLOW CLANG!", Color("#fde047"))

	if from_player or _player_acted():
		var cands: Array = []
		var has_acoustic: bool = m.has_method("compute_acoustic_distance")
		for e_v in _get_entities():
			if not (e_v is Dictionary):
				continue
			var e: Dictionary = e_v as Dictionary
			if str(e.get("kind", "")) != "MONSTER" or int(e.get("hp", 0)) <= 0:
				continue
			if not (str(e.get("alert", "UNWARY")) in ["UNWARY", "INVESTIGATING"]):
				continue
			var ep: Vector2i = _as_vec2i(e.get("pos", Vector2i(-99, -99)))
			var dist_t: float = float(m.call("compute_acoustic_distance", tile, ep, WARPLATE_LURE_RADIUS_TILES + 0.5)) if has_acoustic else Vector2(float(ep.x - tile.x), float(ep.y - tile.y)).length()
			if dist_t <= WARPLATE_LURE_RADIUS_TILES:
				cands.append({"d": dist_t, "ent": e})
		cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d"]) < float(b["d"]))
		var lure_max: int = mini(3, cands.size())
		for li in range(lure_max):
			_lure_guard_to((cands[li] as Dictionary)["ent"] as Dictionary, tile, li == 0)
	return true


func _grant_tempered_strike(source_tile: Vector2i) -> void:
	_tempered_charges = 1
	_tempered_timer = TEMPERED_DURATION_SEC
	_set_player_tempered_visual(true)
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("spawn_spark_burst"):
		vfx_n.call("spawn_spark_burst", _tile_to_3d(source_tile, 0.8), Vector3.UP, 14, Color(1.0, 0.68, 0.22))
	var sw: Vector2 = _grid_to_world(source_tile)
	_play_sfx_at("upgrade_anvil", sw, -5.0)
	_play_sfx_at("forge", sw, -6.0, 1.12)
	var pe: Dictionary = _get_player_ent()
	_spawn_popup(_as_vec2i(pe.get("pos", source_tile), source_tile), "FORGE-TEMPERED!", Color("#fb923c"))


func _set_player_tempered_visual(active: bool) -> void:
	var pe: Dictionary = _get_player_ent()
	if not pe.is_empty():
		_set_rig_hook(pe, "set_tempered_weapon", active)


func _check_wheel_interaction(ent: Dictionary, tile: Vector2i, is_drop: bool) -> bool:
	if _wheel_tiles.is_empty() or ent.is_empty():
		return false
	var is_vol: bool = _is_volatile_ent(ent)
	var is_boulder: bool = str(ent.get("prop_kind", "")) == "BOULDER"
	if not is_vol and not is_boulder:
		return false
	if not is_drop:
		var vel_v: Variant = ent.get("vel", Vector2.ZERO)
		var spd: float = (vel_v as Vector2).length() if (vel_v is Vector2) else 0.0
		if spd < 80.0 and not bool(ent.get("kicked_active", false)) and float(ent.get("player_touched_t", 0.0)) <= 0.0:
			return false

	var hit_wt: Vector2i = Vector2i(-1, -1)
	for wt in _wheel_tiles:
		if Vector2(float(tile.x - wt.x), float(tile.y - wt.y)).length() <= WHEEL_TRIGGER_RADIUS_TILES:
			hit_wt = wt
			break
	if hit_wt == Vector2i(-1, -1):
		return false

	var d3: Node3D = _get_diorama()
	var vfx_n: Node3D = _get_wow_vfx()
	var ww: Vector2 = _grid_to_world(hit_wt)
	var w3: Vector3 = _tile_to_3d(hit_wt, 0.5)

	if is_vol:
		if _wheel_mode == "OVERDRIVE" and _wheel_timer > WHEEL_OVERDRIVE_SEC - 0.25:
			return true
		_wheel_mode = "OVERDRIVE"
		_wheel_timer = WHEEL_OVERDRIVE_SEC
		_wheel_ember_acc = 0.25
		_debug_counters["wheel_overdrives"] = int(_debug_counters.get("wheel_overdrives", 0)) + 1
		if d3 != null and d3.has_method("set_foundry_wheel_speed_mult"):
			d3.call("set_foundry_wheel_speed_mult", 3.0)
		_register_combo("RUNAWAY WHEEL!")
		_spawn_popup(hit_wt, "RUNAWAY WHEEL! 3x", Color("#fb923c"))
		_play_sfx_at("brass_clutch", ww, -4.5, 1.15)
		_play_sfx_at("vent_flare", ww, -5.0)
		if vfx_n != null and vfx_n.has_method("spawn_spark_burst"):
			vfx_n.call("spawn_spark_burst", w3, Vector3(-1.0, 0.8, 0.5), 20, Color(1.0, 0.55, 0.15))
		return true

	if _wheel_mode == "STALLED" and _wheel_timer > WHEEL_STALL_SEC - 0.25:
		return true
	_wheel_mode = "STALLED"
	_wheel_timer = WHEEL_STALL_SEC
	_debug_counters["wheel_stalls"] = int(_debug_counters.get("wheel_stalls", 0)) + 1
	if d3 != null and d3.has_method("set_foundry_wheel_speed_mult"):
		d3.call("set_foundry_wheel_speed_mult", 0.0)
	_register_combo("WHEEL STALLED!")
	_spawn_popup(hit_wt, "WHEEL STALLED!", Color("#94a3b8"))
	_play_sfx_at("machinery_latch", ww, -4.0, 0.72)
	_play_sfx_at("iron_wall_clank", ww, -4.0, 0.76)
	if vfx_n != null and vfx_n.has_method("spawn_spark_burst"):
		vfx_n.call("spawn_spark_burst", w3, Vector3(-0.6, 0.9, 0.4), 16, Color(1.0, 0.92, 0.65))
	return true


func _step_wheel(dt: float) -> void:
	_wheel_timer -= dt
	if _wheel_mode == "OVERDRIVE" and _wheel_timer > 0.0 and not _wheel_tiles.is_empty():
		_wheel_ember_acc -= dt
		var safety_iters: int = 0
		while _wheel_ember_acc <= 0.0 and safety_iters < 6:
			_wheel_ember_acc += WHEEL_EMBER_INTERVAL_SEC
			safety_iters += 1
			_fling_wheel_ember()
	if _wheel_timer <= 0.0:
		_wheel_mode = "NORMAL"
		_wheel_timer = 0.0
		var d3: Node3D = _get_diorama()
		if d3 != null and d3.has_method("set_foundry_wheel_speed_mult"):
			d3.call("set_foundry_wheel_speed_mult", 1.0)


func _fling_wheel_ember() -> void:
	var anchor: Vector2i = _wheel_tiles[0]
	var offsets: Array[Vector2i] = [
		Vector2i(-4, 2), Vector2i(-5, 4), Vector2i(-3, 3),
		Vector2i(-6, 3), Vector2i(-4, 5), Vector2i(-3, 1),
		Vector2i(-5, 2), Vector2i(-6, 5),
	]
	var safe_tiles: Dictionary = _safe_tiles_for_player()
	var target_t: Vector2i = Vector2i(-1, -1)
	for tries in range(offsets.size()):
		var cand: Vector2i = anchor + offsets[(_wheel_ember_seq + tries) % offsets.size()]
		if _is_solid_floor_tile(cand) and not safe_tiles.has(cand):
			target_t = cand
			break
	_wheel_ember_seq += 1
	if target_t == Vector2i(-1, -1):
		return
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("spawn_spark_burst"):
		vfx_n.call("spawn_spark_burst", _tile_to_3d(target_t, 0.35), Vector3.UP, 10, Color(1.0, 0.56, 0.16))
	_ignite_tile(target_t, 8, false, safe_tiles)
	var vic: Dictionary = _get_entity_at(target_t)
	if not vic.is_empty() and str(vic.get("kind", "")) == "MONSTER" and int(vic.get("hp", 0)) > 0:
		_damage_entity(vic, 4, Color("#fb923c"), "MOLTEN EMBER -4!")


func _trigger_piston_steam_press(op: Vector2i, op_w: Vector2, from_env: bool, near_p: bool) -> void:
	_debug_counters["piston_steam"] = int(_debug_counters.get("piston_steam", 0)) + 1
	if from_env:
		_begin_env_autonomous()
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var tp: Vector2i = op + Vector2i(dx, dy)
			if not _is_in_bounds(tp) or _is_wall(tp) or _is_chasm(tp) or _is_closed_door(tp):
				continue
			_set_surface_safe(tp, "SCALDING_STEAM", 0)
			var vic: Dictionary = _get_entity_at(tp)
			if not vic.is_empty() and str(vic.get("kind", "")) == "MONSTER" and int(vic.get("hp", 0)) > 0:
				_damage_entity(vic, 5, Color("#cbd5e1"), "STEAM PRESS -5!")
	if from_env:
		_end_env_autonomous()
	if near_p:
		if not from_env:
			_register_combo("STEAM PRESS!")
		_spawn_popup(op, "STEAM PRESS!", Color("#cbd5e1"))
		_play_sfx_at("steam_xl" if not from_env else "steam_l", op_w, -5.0 if not from_env else -10.5)
		_add_shake(5.2 if not from_env else 2.8)


func _trigger_piston_oil_geyser(cask: Dictionary, op: Vector2i, op_w: Vector2, from_env: bool, near_p: bool) -> void:
	_consume_prop_silently(cask)
	_debug_counters["piston_oil"] = int(_debug_counters.get("piston_oil", 0)) + 1
	var surfaces_d: Dictionary = _get_dict("surfaces")
	var oil_sl_d: Dictionary = _get_dict("oil_slick")
	var cross_tiles: Array[Vector2i] = [op]
	for d4 in DIRS4:
		for step_i in range(1, 3):
			var tp: Vector2i = op + d4 * step_i
			if not _is_in_bounds(tp) or _is_wall(tp) or _is_closed_door(tp) or _is_chasm(tp):
				break
			cross_tiles.append(tp)
	for ct in cross_tiles:
		if str(surfaces_d.get(ct, "")) == "WET":
			oil_sl_d[ct] = int(oil_sl_d.get(ct, 0)) + 2
			_set_surface_safe(ct, "WET", int(_get_dict("liquid_volume").get(ct, 2)))
		else:
			_set_surface_safe(ct, "OIL", 2)
	if near_p:
		if not from_env:
			_register_combo("OIL GEYSER!")
		_spawn_popup(op, "OIL GEYSER!", Color("#a855f7"))
		_play_sfx_at("oil", op_w, -4.5 if not from_env else -9.5)
		_play_sfx_at("cask_shatter", op_w, -5.0 if not from_env else -10.0)
		_add_shake(5.8 if not from_env else 3.0)


func _trigger_piston_prism_shatter(prism: Dictionary, op: Vector2i, op_w: Vector2, from_env: bool, near_p: bool) -> void:
	_consume_prop_silently(prism)
	_debug_counters["piston_prism"] = int(_debug_counters.get("piston_prism", 0)) + 1
	var conducted: Dictionary = {}
	var discharged: Dictionary = {}
	var hit_ids: Dictionary = {}
	var elem: Variant = m.get("elemental")
	if from_env:
		_begin_env_autonomous()
	for d4 in DIRS4:
		var path: Array = [op]
		for step_i in range(1, 7):
			var tp: Vector2i = op + d4 * step_i
			if not _is_in_bounds(tp) or _is_wall(tp) or _is_closed_door(tp):
				break
			path.append(tp)
			var vic: Dictionary = _get_entity_at(tp)
			if not vic.is_empty() and str(vic.get("kind", "")) == "MONSTER" and int(vic.get("hp", 0)) > 0:
				var vid: String = _ent_uid(vic)
				if not hit_ids.has(vid):
					hit_ids[vid] = true
					_damage_entity(vic, 7, Color("#38bdf8"), "PRISM SHOCK -7!", true)
			if _is_tile_wet(tp) and elem != null and elem.has_method("trigger_wet_conduction"):
				elem.call("trigger_wet_conduction", tp, 6, conducted, discharged, true, from_env)
		if near_p and path.size() >= 2 and m.has_method("_spawn_beam_vfx"):
			m.call("_spawn_beam_vfx", path, Color("#38bdf8"))
	if from_env:
		_end_env_autonomous()
	if near_p:
		if not from_env:
			_register_combo("PRISM SHATTER!")
		_spawn_popup(op, "PRISM SHATTER!", Color("#38bdf8"))
		_play_sfx_at("prism_bounce", op_w, -4.0 if not from_env else -9.5)
		_play_sfx_at("elec_arc", op_w, -4.5 if not from_env else -10.0)
		if m.has_method("_spawn_prism_starburst"):
			m.call("_spawn_prism_starburst", op_w, Color("#38bdf8"))
		_add_shake(6.2 if not from_env else 3.2)


func _try_complete_masterwork_cast() -> void:
	if _masterwork_cast_done:
		return
	if not _masterwork_overstoke_done or not _masterwork_ladle_done:
		return
	if _colossus_mold_tile == Vector2i(-1, -1):
		return

	_masterwork_cast_done = true
	_debug_counters["masterwork_cast"] = int(_debug_counters.get("masterwork_cast", 0)) + 1
	var mp3: Vector3 = _colossus_mold_pos if _colossus_mold_pos != Vector3.ZERO else _tile_to_3d(_colossus_mold_tile, 0.0)
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null:
		if vfx_n.has_method("reveal_colossus_bust"):
			vfx_n.call("reveal_colossus_bust", mp3)
		if vfx_n.has_method("spawn_spark_burst"):
			vfx_n.call("spawn_spark_burst", mp3 + Vector3(0.0, 1.1, 0.0), Vector3.UP, 28, Color(1.0, 0.84, 0.30))

	_register_combo("MASTERWORK CAST!")
	_spawn_popup(_colossus_mold_tile, "MASTERWORK CAST! (+15 HP, +100 SLAG)", Color("#fde047"))
	_play_sfx_at("thermal_cataclysm", _grid_to_world(_colossus_mold_tile), -3.5)
	_play_sfx("brute_horn", -4.5, 0.82)
	_play_sfx("upgrade_anvil", -4.0, 0.90)
	_play_stinger("challenge_complete", -1.0)
	_add_shake(8.5)
	_trigger_hitstop(0.052)
	_add_camera_nudge(Vector2(0.0, 1.0), 7.5)
	var d3_mc: Node3D = _get_diorama()
	if d3_mc != null and d3_mc.has_method("stamp_history_scorch"):
		d3_mc.call("stamp_history_scorch", _grid_to_world(_colossus_mold_tile), 1.65, 0.90, 0.95)

	# Heal hero +15 HP and award +100 Crucible Slag (xp_total)
	var pe: Dictionary = _get_player_ent()
	if not pe.is_empty():
		var max_hp: int = maxi(1, int(pe.get("max_hp", int(pe.get("hp", 20)))))
		pe["hp"] = mini(max_hp, int(pe.get("hp", 0)) + 15)
	var cur_xp: int = _get_int("xp_total", 0)
	if "xp_total" in m:
		m.set("xp_total", cur_xp + 100)
	if m.has_method("_refresh_hud"):
		m.call("_refresh_hud")
	if m.has_method("_log"):
		m.call("_log", "MASTERWORK CAST! The Colossus mold hardened in obsidian and gold (+15 HP, +100 Slag)!")

	_trigger_chain_sway(mp3, 1.0)
	_scatter_critters(mp3, 10.0)

	var kael: Dictionary = _find_living_overseer()
	if not kael.is_empty():
		_try_show_bark(kael, "Impossible... a flawless Colossus cast?!", "kael", "kael_masterwork", true)


func _step_pending_splashes(dt: float) -> void:
	var vfx_n: Node3D = _get_wow_vfx()
	for i in range(_pending_splashes.size() - 1, -1, -1):
		var sp: Dictionary = _pending_splashes[i] as Dictionary
		var rem: float = float(sp["timer"]) - dt
		if rem > 0.0:
			sp["timer"] = rem
			continue
		_pending_splashes.remove_at(i)
		var pos3: Vector3 = sp["pos3"] as Vector3
		var wpos: Vector2 = sp["wpos"] as Vector2
		var tile: Vector2i = sp["tile"] as Vector2i
		var is_vol: bool = bool(sp["is_volatile"])
		if vfx_n != null and vfx_n.has_method("trigger_abyss_splash"):
			vfx_n.call("trigger_abyss_splash", Vector3(pos3.x, _abyss_y, pos3.z), _abyss_y, is_vol)
		_play_sfx_at("chasm_splash", wpos, -7.5, 0.90)
		_play_sfx_at("steam_l", wpos, -10.0, 0.88)
		if is_vol:
			_play_sfx_at("boom", wpos, -9.5, 0.68)
			_spawn_popup(tile, "WHUMP!", Color("#fb923c"))
			if _dist_to_player_px(wpos) < ENV_GATE_PX:
				_add_shake(3.8)
		_debug_counters["abyss_splashes"] = int(_debug_counters.get("abyss_splashes", 0)) + 1


func _step_pending_crown_ticks(dt: float) -> void:
	var vfx_n: Node3D = _get_wow_vfx()
	for i in range(_pending_crown_ticks.size() - 1, -1, -1):
		var tk: Dictionary = _pending_crown_ticks[i] as Dictionary
		var rem: float = float(tk["timer"]) - dt
		if rem > 0.0:
			tk["timer"] = rem
			continue
		_pending_crown_ticks.remove_at(i)
		var wpos: Vector2 = tk["wpos"] as Vector2
		var pitch: float = float(tk["pitch"])
		_play_cue_at("kael_crown_bounce", wpos, {"spatial": true, "pitch_mult": pitch, "force": bool(tk.get("first", false))})
		if vfx_n != null and vfx_n.has_method("spawn_spark_burst"):
			vfx_n.call("spawn_spark_burst", tk["pos3"] as Vector3, Vector3.UP, 6, Color(1.0, 0.86, 0.36))


func _try_smash_decor_at(tile: Vector2i, impact_dir: Vector3, from_player: bool) -> bool:
	if not _decor_by_tile.has(tile) or _smashed_decor.has(tile):
		return false
	var kind: String = str(_decor_by_tile[tile])
	if kind == "ORE_CART":
		return false
	_smashed_decor[tile] = kind
	_decor_by_tile.erase(tile)
	_debug_counters["decor_smashed"] = int(_debug_counters.get("decor_smashed", 0)) + 1

	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("hide_decor_tile"):
		vfx_n.call("hide_decor_tile", tile, kind, impact_dir)
	if m != null and m.diorama_3d != null and m.diorama_3d.has_method("remove_solid_decor_at_tile"):
		m.diorama_3d.call("remove_solid_decor_at_tile", tile)
	_hide_2d_decor_sprites(tile, kind)

	var wpos: Vector2 = _grid_to_world(tile)
	match kind:
		"CRATE_STACK":
			_play_sfx_at("wood_crack", wpos, -5.5)
			if m.has_method("_spawn_wood_splinters"):
				m.call("_spawn_wood_splinters", tile)
		"SUPPLY_BARRELS":
			_play_sfx_at("cask_shatter", wpos, -5.5)
			if m.has_method("_spawn_wood_splinters"):
				m.call("_spawn_wood_splinters", tile)
			# Deterministic ~25% spill (12.5% WET, 12.5% OIL) from tile coordinate hash
			var h: int = absi((tile.x * 73856093) ^ (tile.y * 19349663)) % 8
			if h == 0:
				_set_surface_safe(tile, "WET", 2)
				_play_sfx_at("splash", wpos, -6.5)
			elif h == 1:
				_set_surface_safe(tile, "OIL", 2)
				_play_sfx_at("oil", wpos, -6.5)
		"WEAPON_RACK":
			_play_sfx_at("hit_iron", wpos, -5.5)
			_play_sfx_at("wood_crack", wpos, -7.0)

	_scatter_critters(_tile_to_3d(tile, 0.35), 7.0)
	if from_player and kind in ["CRATE_STACK", "SUPPLY_BARRELS"]:
		_notify_nearby_guard_curiosity(tile, 5.0)
	return true


func _ignite_banners_near(tile: Vector2i) -> void:
	if _banners.is_empty():
		return
	var vfx_n: Node3D = _get_wow_vfx()
	for bn_v in _banners:
		var bn: Dictionary = bn_v as Dictionary
		if str(bn.get("state", "INTACT")) != "INTACT":
			continue
		var bt: Vector2i = bn["tile"] as Vector2i
		if Vector2(float(bt.x - tile.x), float(bt.y - tile.y)).length() <= 1.15:
			bn["state"] = "BURNING"
			bn["timer"] = BANNER_BURN_DURATION_SEC
			_debug_counters["banners_ignited"] = int(_debug_counters.get("banners_ignited", 0)) + 1
			if vfx_n != null and vfx_n.has_method("ignite_banner"):
				vfx_n.call("ignite_banner", int(bn["idx"]))
			var bw: Vector2 = _grid_to_world(bt)
			_play_sfx_at("oil_ignite", bw, -6.0)
			_play_sfx_at("fire", bw, -7.0)


func _step_banners(dt: float) -> void:
	var vfx_n: Node3D = _get_wow_vfx()
	for bn_v in _banners:
		var bn: Dictionary = bn_v as Dictionary
		if str(bn.get("state", "INTACT")) != "BURNING":
			continue
		var rem: float = float(bn["timer"]) - dt
		if rem > 0.0:
			bn["timer"] = rem
			continue
		bn["state"] = "BURNED"
		bn["timer"] = 0.0
		_debug_counters["banners_burned"] = int(_debug_counters.get("banners_burned", 0)) + 1
		if vfx_n != null and vfx_n.has_method("extinguish_hide_banner"):
			vfx_n.call("extinguish_hide_banner", int(bn["idx"]))
		_play_sfx_at("smoke_poof", _grid_to_world(bn["tile"] as Vector2i), -7.5)


func _try_tip_bucket_at(tile: Vector2i, tip_dir_2d: Vector2) -> bool:
	for bk_v in _quench_buckets:
		var bk: Dictionary = bk_v as Dictionary
		if bool(bk.get("tipped", false)):
			continue
		var bt: Vector2i = bk["tile"] as Vector2i
		var at: Vector2i = bk["anvil_tile"] as Vector2i
		var matches: bool = (tile == bt) or (tile == at) or (at != Vector2i(-1, -1) and tile == at + Vector2i(-1, 0))
		if not matches:
			continue
		bk["tipped"] = true
		_debug_counters["buckets_tipped"] = int(_debug_counters.get("buckets_tipped", 0)) + 1
		var tdir2: Vector2 = tip_dir_2d.normalized() if tip_dir_2d.length_squared() > 0.01 else Vector2(-0.85, 0.52)
		var vfx_n: Node3D = _get_wow_vfx()
		var spill_a: Vector2i = bt if _is_solid_floor_tile(bt) else at
		if vfx_n != null:
			if vfx_n.has_method("tip_quench_bucket"):
				vfx_n.call("tip_quench_bucket", int(bk["idx"]), Vector3(tdir2.x, 0.0, tdir2.y))
			if vfx_n.has_method("spawn_cloak_steam_puff"):
				vfx_n.call("spawn_cloak_steam_puff", _tile_to_3d(spill_a, 0.5))
		_set_surface_safe(spill_a, "WET", 2)
		var pref_d: Vector2i = _cardinal_dir(Vector2i(int(round(tdir2.x)), int(round(tdir2.y))))
		var spill_b: Vector2i = spill_a + pref_d
		if pref_d == Vector2i.ZERO or not _is_solid_floor_tile(spill_b):
			for d4 in DIRS4:
				if _is_solid_floor_tile(spill_a + d4):
					spill_b = spill_a + d4
					break
		if spill_b != spill_a and _is_solid_floor_tile(spill_b):
			_set_surface_safe(spill_b, "WET", 2)
		var sw: Vector2 = _grid_to_world(spill_a)
		_play_sfx_at("hit_iron", sw, -5.5)
		_play_sfx_at("land_water", sw, -5.5)
		_play_sfx_at("steam_m", sw, -6.5)
		_spawn_popup(spill_a, "QUENCH SPILLED!", Color("#38bdf8"))
		_trigger_hitstop(0.018)
		_add_camera_nudge(tdir2, 2.2)
		var d3_qb: Node3D = _get_diorama()
		if d3_qb != null and d3_qb.has_method("stamp_history_wet"):
			d3_qb.call("stamp_history_wet", sw, 0.85, 0.85)
			if spill_b != spill_a and _is_solid_floor_tile(spill_b):
				d3_qb.call("stamp_history_wet", _grid_to_world(spill_b), 0.78, 0.80)
		return true
	return false


func _scatter_ingot_stack(tile: Vector2i) -> bool:
	if not _ingot_stacks.has(tile):
		return false
	var st: Dictionary = _ingot_stacks[tile] as Dictionary
	if bool(st.get("scattered", false)):
		return false
	st["scattered"] = true
	_debug_counters["ingot_scatters"] = int(_debug_counters.get("ingot_scatters", 0)) + 1
	var p3: Vector3 = _tile_to_3d(tile, 0.4)
	var pw: Vector2 = _grid_to_world(tile)
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("spawn_ingot_scatter"):
		vfx_n.call("spawn_ingot_scatter", tile, p3, 5)
	_play_cue_at("ingot_stack_scatter", pw, {"spatial": true, "elev_delta": _elev_delta_from_player(tile)})
	var offsets: Array[Vector2i] = [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for off in offsets:
		var it: Vector2i = tile + off
		if not _is_solid_floor_tile(it):
			it = tile
		if _loose_ingots.size() >= MAX_LOOSE_INGOTS:
			_loose_ingots.remove_at(0)
		_loose_ingots.append({
			"tile": it,
			"wpos": _grid_to_world(it),
			"pos3": _tile_to_3d(it, 0.12),
		})
	return true


func _start_cloak_steam(tile: Vector2i) -> void:
	var was_active: bool = _cloak_steam_timer > 0.0
	_cloak_steam_timer = CLOAK_STEAM_DURATION_SEC
	if not was_active:
		_cloak_steam_puff_acc = 0.0
	if _cloak_steam_sfx_cd <= 0.0:
		_cloak_steam_sfx_cd = CLOAK_STEAM_SFX_CD_SEC
		_play_sfx_at("steam_s", _grid_to_world(tile), -11.0)


func _step_player_micro_reactivity(dt: float) -> void:
	var pe: Dictionary = _get_player_ent()
	if pe.is_empty():
		return
	var rt: Variant = m.get("realtime")
	var flume_now: bool = (rt != null and _obj_get_bool(rt, "flume_ride_active", false))
	var pp: Vector2i = _as_vec2i(pe.get("pos", Vector2i(-1, -1)))
	if _was_flume_riding and not flume_now and pp != Vector2i(-1, -1):
		_was_wet_player = true
		_start_cloak_steam(pp)
	_was_flume_riding = flume_now

	# #16 Fast sprint scatter
	if _critter_sprint_cd <= 0.0:
		var vel_v: Variant = pe.get("vel", Vector2.ZERO)
		if vel_v is Vector2 and (vel_v as Vector2).length() > 220.0:
			_critter_sprint_cd = 0.50
			_scatter_critters(_ent_pos3(pe, 0.2), 7.0)

	# #17 Cloak steam puffs
	if _cloak_steam_timer > 0.0:
		_cloak_steam_timer -= dt
		_cloak_steam_puff_acc -= dt
		if _cloak_steam_puff_acc <= 0.0:
			_cloak_steam_puff_acc = CLOAK_STEAM_PUFF_INTERVAL_SEC
			var vfx_n: Node3D = _get_wow_vfx()
			if vfx_n != null and vfx_n.has_method("spawn_cloak_steam_puff"):
				vfx_n.call("spawn_cloak_steam_puff", _ent_pos3(pe, 1.05))
		if _cloak_steam_timer <= 0.0:
			_cloak_steam_timer = 0.0


func _sync_pressure_plates(silent: bool) -> void:
	var traps_d: Dictionary = _get_dict("traps")
	if traps_d.is_empty():
		return
	var d3: Node3D = _get_diorama()
	for pp_v in traps_d.keys():
		if not (pp_v is Vector2i) or not (traps_d[pp_v] is Dictionary):
			continue
		var tr: Dictionary = traps_d[pp_v] as Dictionary
		if str(tr.get("kind", "")) != "PRESSURE_PLATE" or bool(tr.get("disarmed", false)):
			continue
		var pp: Vector2i = pp_v as Vector2i
		var occupied: bool = false
		var e_at: Dictionary = _get_entity_at(pp)
		if not e_at.is_empty() and int(e_at.get("hp", 0)) > 0:
			var ek: String = str(e_at.get("kind", ""))
			if ek in ["PLAYER", "MONSTER", "ALLY"] or str(e_at.get("prop_kind", "")) in ["BOULDER", "OIL_CASK", "FORGE_ANVIL"]:
				occupied = true
		if not occupied:
			for c_v in _active_ore_carts:
				if ((c_v as Dictionary)["cur_tile"] as Vector2i) == pp:
					occupied = true
					break
		var had_prev: bool = _plate_states.has(pp)
		var prev: bool = bool(_plate_states.get(pp, false))
		if not had_prev or occupied != prev:
			_plate_states[pp] = occupied
			if d3 != null and d3.has_method("set_pressure_plate_depressed"):
				d3.call("set_pressure_plate_depressed", pp, occupied)
			if not silent and had_prev:
				var pw: Vector2 = _grid_to_world(pp)
				if _dist_to_player_px(pw) < 380.0:
					_play_machinery_at("machinery_latch", pw, -14.0, 0.96 if occupied else 1.08)


func _trigger_chain_sway(origin3: Vector3, strength: float = 1.0) -> void:
	var d3: Node3D = _get_diorama()
	if d3 != null and d3.has_method("trigger_chain_sway"):
		d3.call("trigger_chain_sway", origin3, strength)
		return
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("trigger_chain_sway"):
		vfx_n.call("trigger_chain_sway", origin3, strength)


func _scatter_critters(origin3: Vector3, radius_3d: float = 7.0) -> void:
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("scatter_critters_near"):
		vfx_n.call("scatter_critters_near", origin3, radius_3d)
	_debug_counters["critter_scatters"] = int(_debug_counters.get("critter_scatters", 0)) + 1


func _lure_guard_to(guard: Dictionary, target_tile: Vector2i, show_curious_bark: bool) -> bool:
	if guard.is_empty() or str(guard.get("kind", "")) != "MONSTER" or int(guard.get("hp", 0)) <= 0:
		return false
	if not (str(guard.get("alert", "UNWARY")) in ["UNWARY", "INVESTIGATING"]):
		return false
	guard["alert"] = "INVESTIGATING"
	guard["ai_state"] = "INVESTIGATE"
	guard["idle_activity"] = ""
	guard["investigate_pos"] = _grid_to_world(target_tile)
	guard["investigate_wait"] = 1.8
	guard["investigate_timeout"] = 6.5
	guard["nav_path"] = []
	guard["nav_repath_timer"] = 0.0
	if m.has_method("_update_alert_badge"):
		m.call("_update_alert_badge", guard)
	_play_sfx_at("alert_huh", _ent_wpos(guard), -9.0)
	if show_curious_bark:
		_try_show_bark(guard, "Hmm?", "curious", "", false)
	return true


func _notify_nearby_guard_curiosity(tile: Vector2i, radius_tiles: float) -> void:
	var best: Dictionary = {}
	var best_d: float = radius_tiles + 0.01
	var has_acoustic: bool = m.has_method("compute_acoustic_distance")
	for e_v in _get_entities():
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v as Dictionary
		if str(e.get("kind", "")) != "MONSTER" or int(e.get("hp", 0)) <= 0:
			continue
		if str(e.get("alert", "UNWARY")) != "UNWARY":
			continue
		var ep: Vector2i = _as_vec2i(e.get("pos", Vector2i(-99, -99)))
		var d: float = float(m.call("compute_acoustic_distance", tile, ep, radius_tiles + 0.5)) if has_acoustic else Vector2(float(ep.x - tile.x), float(ep.y - tile.y)).length()
		if d < best_d:
			best_d = d
			best = e
	if not best.is_empty():
		_lure_guard_to(best, tile, true)


func _try_show_bark(ent: Dictionary, text: String, tone: String, once_key: String = "", priority: bool = false) -> bool:
	if ent.is_empty() or text.is_empty():
		return false
	if once_key != "" and _bark_once_flags.has(once_key):
		return false
	var speaker_id: String = _ent_uid(ent)
	if not priority:
		if _bark_global_cd > 0.0:
			return false
		if float(_bark_speaker_cds.get(speaker_id, 0.0)) > 0.0:
			return false

	if once_key != "":
		_bark_once_flags[once_key] = true
	_bark_global_cd = BARK_GLOBAL_CD_SEC
	_bark_speaker_cds[speaker_id] = BARK_SPEAKER_CD_SEC
	_debug_counters["barks_shown"] = int(_debug_counters.get("barks_shown", 0)) + 1

	var wpos2: Vector2 = _ent_wpos(ent)
	var pos3: Vector3 = _ent_pos3(ent, 2.15)
	var ui_n: Control = _get_wow_ui()
	if ui_n != null and ui_n.has_method("show_bark"):
		ui_n.call("show_bark", speaker_id, text, wpos2, pos3, tone, BARK_DURATION_SEC, ent)

	match tone:
		"kael":
			var sfx_kb: Node = _get_sfx()
			if sfx_kb != null and sfx_kb.has_method("play_voice_emblem"):
				sfx_kb.call("play_voice_emblem", "kael", wpos2)
			else:
				_play_sfx_at("emblem_kael", wpos2, -5.5, 1.0, true)
		"panic":
			_play_sfx_at("bark_goblin", wpos2, -6.5, 1.08)
		"guard":
			_play_sfx_at("bark_guard", wpos2, -7.0)
		"curious":
			_play_sfx_at("alert_huh", wpos2, -9.0)
	return true


func _record_overseer_solid_tile() -> void:
	var kael: Dictionary = _find_living_overseer()
	if kael.is_empty():
		return
	var kp: Vector2i = _as_vec2i(kael.get("pos", Vector2i(-1, -1)))
	if _is_solid_floor_tile(kp):
		_last_overseer_solid_tile = kp
	var ai_st: String = str(kael.get("ai_state", ""))
	if bool(kael.get("_has_swung", false)) or (ai_st in ["ATTACK", "SWING", "RECOVERY", "WINDUP"] and str(kael.get("alert", "UNWARY")) == "HOSTILE"):
		_kael_swung = true


# ==============================================================================
# Safe Host / Subsystem / Math Helpers
# ==============================================================================

func _get_diorama() -> Node3D:
	if m == null or not is_instance_valid(m):
		return null
	var raw_d: Variant = m.get("diorama_3d")
	if is_instance_valid(raw_d) and raw_d is Node3D:
		return raw_d as Node3D
	return null


func _get_wow_vfx() -> Node3D:
	var d3: Node3D = _get_diorama()
	if d3 == null:
		return null
	var raw_v: Variant = d3.call("get_wow_vfx") if d3.has_method("get_wow_vfx") else d3.get("wow_vfx")
	if is_instance_valid(raw_v) and raw_v is Node3D:
		return raw_v as Node3D
	return null


func _get_wow_ui() -> Control:
	if m == null or not is_instance_valid(m):
		return null
	var raw_u: Variant = m.get("wow_ui")
	if is_instance_valid(raw_u) and raw_u is Control:
		return raw_u as Control
	return null


func _get_living() -> Object:
	if m == null or not is_instance_valid(m):
		return null
	var raw_lv: Variant = m.get("living")
	if raw_lv != null and (raw_lv is Object) and is_instance_valid(raw_lv):
		return raw_lv as Object
	return null


func _get_sfx() -> Node:
	if m == null or not is_instance_valid(m):
		return null
	var raw_s: Variant = m.get("sfx")
	if is_instance_valid(raw_s) and raw_s is Node:
		return raw_s as Node
	return null


func _get_int(prop: String, default_val: int = 0) -> int:
	if m == null or not is_instance_valid(m):
		return default_val
	var raw: Variant = m.get(prop)
	return default_val if raw == null else int(raw)


func _get_float(prop: String, default_val: float = 0.0) -> float:
	if m == null or not is_instance_valid(m):
		return default_val
	var raw: Variant = m.get(prop)
	return default_val if raw == null else float(raw)


func _get_bool(prop: String, default_val: bool = false) -> bool:
	if m == null or not is_instance_valid(m):
		return default_val
	var raw: Variant = m.get(prop)
	return default_val if raw == null else bool(raw)


func _obj_get_bool(obj: Variant, prop: String, default_val: bool = false) -> bool:
	if not is_instance_valid(obj) or not (obj is Object):
		return default_val
	var raw: Variant = (obj as Object).get(prop)
	return default_val if raw == null else bool(raw)


func _get_dict(prop: String) -> Dictionary:
	if m == null or not is_instance_valid(m):
		return {}
	var raw: Variant = m.get(prop)
	if raw is Dictionary:
		return raw as Dictionary
	return {}


func _get_entities() -> Array:
	if m == null or not is_instance_valid(m):
		return []
	var raw: Variant = m.get("entities")
	if raw is Array:
		return raw as Array
	return []


func _get_player_ent() -> Dictionary:
	return _get_dict("player_ent")


func _get_entity_at(p: Vector2i) -> Dictionary:
	if m != null and is_instance_valid(m) and m.has_method("_get_entity_at"):
		var res: Variant = m.call("_get_entity_at", p)
		if res is Dictionary:
			return res as Dictionary
	for e_v in _get_entities():
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v as Dictionary
		if int(e.get("hp", 0)) <= 0:
			continue
		var ep: Vector2i = _as_vec2i(e.get("pos", Vector2i(-99, -99)))
		var sz_t: int = int(e.get("size_tiles", 1))
		if p.x >= ep.x and p.x < ep.x + sz_t and p.y >= ep.y and p.y < ep.y + sz_t:
			return e
	return {}


func _is_player_ent(ent: Dictionary) -> bool:
	if ent.is_empty():
		return false
	if str(ent.get("kind", "")) == "PLAYER":
		return true
	var pe: Dictionary = _get_player_ent()
	return not pe.is_empty() and ent == pe


func _is_overseer_ent(ent: Dictionary) -> bool:
	if ent.is_empty():
		return false
	return bool(ent.get("is_overseer", false)) or str(ent.get("id", "")) == "overseer_vip"


func _is_volatile_ent(ent: Dictionary) -> bool:
	if ent.is_empty():
		return false
	return str(ent.get("prop_kind", "")) == "OIL_CASK" or str(ent.get("archetype", "")) == "POWDER_BEARER" or bool(ent.get("volatile_keg", false))


func _find_living_overseer() -> Dictionary:
	for e_v in _get_entities():
		if e_v is Dictionary:
			var e: Dictionary = e_v as Dictionary
			if _is_overseer_ent(e) and int(e.get("hp", 0)) > 0:
				return e
	return {}


func _find_living_entity_by_id(eid: String) -> Dictionary:
	for e_v in _get_entities():
		if e_v is Dictionary:
			var e: Dictionary = e_v as Dictionary
			if str(e.get("id", "")) == eid and int(e.get("hp", 0)) > 0:
				return e
	return {}


func _find_nearest_guard(origin: Vector2i, max_tiles: float, include_overseer: bool) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = max_tiles + 0.01
	for e_v in _get_entities():
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v as Dictionary
		if str(e.get("kind", "")) != "MONSTER" or int(e.get("hp", 0)) <= 0:
			continue
		if not include_overseer and _is_overseer_ent(e):
			continue
		var ep: Vector2i = _as_vec2i(e.get("pos", Vector2i(-99, -99)))
		var d: float = Vector2(float(ep.x - origin.x), float(ep.y - origin.y)).length()
		if d < best_d:
			best_d = d
			best = e
	return best


func _ent_uid(ent: Dictionary) -> String:
	var eid: String = str(ent.get("id", ""))
	if eid != "":
		return eid
	return "%s_%s" % [str(ent.get("kind", "E")), str(ent.get("pos", Vector2i.ZERO))]


func _ent_wpos(ent: Dictionary) -> Vector2:
	var raw_w: Variant = ent.get("wpos")
	if raw_w is Vector2:
		return raw_w as Vector2
	return _grid_to_world(_as_vec2i(ent.get("pos", Vector2i.ZERO)))


func _ent_pos3(ent: Dictionary, y_offset: float = 0.0) -> Vector3:
	var wp: Vector2 = _ent_wpos(ent)
	var tp: Vector2i = _as_vec2i(ent.get("pos", _world_to_grid(wp)))
	return _wpos_to_3d(wp, _elev_to_y(_get_elev(tp)), y_offset)


func _is_in_bounds(p: Vector2i) -> bool:
	if m == null or not is_instance_valid(m):
		return false
	var mw: int = _get_int("map_w", 0)
	var mh: int = _get_int("map_h", 0)
	return p.x >= 0 and p.y >= 0 and p.x < mw and p.y < mh


func _is_wall(p: Vector2i) -> bool:
	return _get_dict("walls").has(p)


func _is_chasm(p: Vector2i) -> bool:
	return _get_dict("chasms").has(p)


func _is_closed_door(p: Vector2i) -> bool:
	var doors_d: Dictionary = _get_dict("doors")
	if doors_d.has(p) and doors_d[p] is Dictionary:
		return not bool((doors_d[p] as Dictionary).get("open", false))
	return false


func _is_solid_floor_tile(p: Vector2i) -> bool:
	return _is_in_bounds(p) and not _is_wall(p) and not _is_chasm(p) and not _is_closed_door(p)


func _find_nearest_solid_floor(origin: Vector2i, max_radius: int) -> Vector2i:
	for r in range(1, max_radius + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var cand: Vector2i = origin + Vector2i(dx, dy)
				if _is_solid_floor_tile(cand):
					return cand
	return Vector2i(-1, -1)


func _has_ramp_between(a: Vector2i, b: Vector2i) -> bool:
	var ramps_d: Dictionary = _get_dict("ramps")
	var d: Vector2i = b - a
	if ramps_d.has(a) and _as_vec2i(ramps_d[a]) == -d:
		return true
	if ramps_d.has(b) and _as_vec2i(ramps_d[b]) == -d:
		return true
	return false


func _get_elev(p: Vector2i) -> int:
	return int(_get_dict("elevation").get(p, 1))


func _elev_to_y(elev: int) -> float:
	if elev <= 0:
		return 0.0
	return float(clampi(elev, 0, 4)) * 1.15


func _grid_to_world(p: Vector2i) -> Vector2:
	return Vector2((float(p.x) + 0.5) * TILE_SIZE, (float(p.y) + 0.5) * TILE_SIZE)


func _world_to_grid(wpos: Vector2) -> Vector2i:
	return Vector2i(int(floor(wpos.x / TILE_SIZE)), int(floor(wpos.y / TILE_SIZE)))


func _tile_to_3d(tile: Vector2i, y_offset: float = 0.0) -> Vector3:
	var d3: Node3D = _get_diorama()
	if d3 != null and d3.has_method("tile_to_world_3d"):
		var raw_p: Variant = d3.call("tile_to_world_3d", tile)
		if raw_p is Vector3:
			return (raw_p as Vector3) + Vector3(0.0, y_offset, 0.0)
	return Vector3((float(tile.x) + 0.5) * TILE_3D, _elev_to_y(_get_elev(tile)) + y_offset, (float(tile.y) + 0.5) * TILE_3D)


func _wpos_to_3d(wpos: Vector2, elev_y: float = 0.0, y_offset: float = 0.0) -> Vector3:
	var d3: Node3D = _get_diorama()
	if d3 != null and d3.has_method("wpos_to_world_3d"):
		var raw_p: Variant = d3.call("wpos_to_world_3d", wpos, elev_y)
		if raw_p is Vector3:
			return (raw_p as Vector3) + Vector3(0.0, y_offset, 0.0)
	return Vector3(wpos.x * SCALE_2D_TO_3D, elev_y + y_offset, wpos.y * SCALE_2D_TO_3D)


func _as_vec2i(v: Variant, fallback: Vector2i = Vector2i(-1, -1)) -> Vector2i:
	if v is Vector2i:
		return v as Vector2i
	if v is Vector2:
		var v2: Vector2 = v as Vector2
		return Vector2i(int(round(v2.x)), int(round(v2.y)))
	if v is Array:
		var arr: Array = v as Array
		if arr.size() >= 2:
			return Vector2i(int(arr[0]), int(arr[1]))
	return fallback


func _cardinal_dir(d: Vector2i) -> Vector2i:
	if d == Vector2i.ZERO:
		return Vector2i.ZERO
	if absi(d.x) >= absi(d.y):
		return Vector2i(signi(d.x), 0)
	return Vector2i(0, signi(d.y))


func _dist_to_player_px(wpos: Vector2) -> float:
	var pe: Dictionary = _get_player_ent()
	if pe.is_empty():
		return INF
	return wpos.distance_to(_ent_wpos(pe))


func _is_near_player_env(wpos: Vector2, from_env: bool) -> bool:
	if not from_env:
		return true
	return _dist_to_player_px(wpos) < ENV_GATE_PX


func _player_acted() -> bool:
	return _get_bool("player_acted_on_floor", false)


func _safe_tiles_for_player() -> Dictionary:
	var pe: Dictionary = _get_player_ent()
	if pe.is_empty():
		return {}
	var pp: Vector2i = _as_vec2i(pe.get("pos", Vector2i(-1, -1)))
	if pp == Vector2i(-1, -1):
		return {}
	return {pp: true}


func _is_tile_wet(p: Vector2i) -> bool:
	return str(_get_dict("surfaces").get(p, "")) == "WET" or _get_dict("wet_film").has(p)


func _is_player_wet_at(p: Vector2i) -> bool:
	return _is_tile_wet(p) or _get_int("wet_boot_steps", 0) > 0


func _is_hot_casting_bed(p: Vector2i) -> bool:
	return _get_dict("hot_casting_beds").has(p) and not _get_dict("quenched_casting_beds").has(p)


func _is_near_heat_source(p: Vector2i, radius_tiles: int) -> bool:
	var r_f: float = float(radius_tiles)
	for fk_v in _furnaces.keys():
		if fk_v is Vector2i:
			var fk: Vector2i = fk_v as Vector2i
			if Vector2(float(p.x - fk.x), float(p.y - fk.y)).length() <= r_f:
				return true
			var front: Vector2i = (_furnaces[fk] as Dictionary)["front"] as Vector2i
			if Vector2(float(p.x - front.x), float(p.y - front.y)).length() <= r_f:
				return true
	var hcb: Dictionary = _get_dict("hot_casting_beds")
	var qcb: Dictionary = _get_dict("quenched_casting_beds")
	for ck_v in hcb.keys():
		if ck_v is Vector2i and not qcb.has(ck_v):
			var ck: Vector2i = ck_v as Vector2i
			if Vector2(float(p.x - ck.x), float(p.y - ck.y)).length() <= r_f:
				return true
	return false


func _collect_saw_lane_tiles() -> Dictionary:
	var out: Dictionary = {}
	var raw_obs: Variant = m.get("obstacles")
	var obs_sys: Variant = m.get("obstacles_sys")
	if not (raw_obs is Array):
		return out
	for ob_v in raw_obs as Array:
		if not (ob_v is Dictionary):
			continue
		var ob: Dictionary = ob_v as Dictionary
		if bool(ob.get("destroyed", false)) or str(ob.get("kind", "")) != "SAW_TRACK":
			continue
		if obs_sys != null and obs_sys.has_method("get_obstacle_lane_tiles"):
			var lane_v: Variant = obs_sys.call("get_obstacle_lane_tiles", ob)
			if lane_v is Array:
				for lt in lane_v as Array:
					out[_as_vec2i(lt)] = true
				continue
		var origin: Vector2i = _as_vec2i(ob.get("pos", Vector2i(-1, -1)))
		var odir: Vector2i = _as_vec2i(ob.get("dir", Vector2i(1, 0)), Vector2i(1, 0))
		var olen: int = maxi(1, int(ob.get("length", 1)))
		for si in range(olen):
			out[origin + odir * si] = true
	return out


func _set_surface_safe(p: Vector2i, kind: String, vol: int = 2) -> void:
	if not _is_in_bounds(p) or _is_wall(p) or _is_chasm(p) or _is_closed_door(p):
		return
	if kind in ["WET", "OIL"] and vol > 0:
		var lv: Dictionary = _get_dict("liquid_volume")
		lv[p] = maxi(vol, int(lv.get(p, 0)))
	elif kind in ["STEAM", "SCALDING_STEAM"]:
		var st_d: Dictionary = _get_dict("steam_timers")
		st_d[p] = maxi(2, int(st_d.get(p, 0)))
	if m.has_method("_set_surface"):
		m.call("_set_surface", p, kind)
	else:
		var elem: Variant = m.get("elemental")
		if elem != null and elem.has_method("set_surface"):
			elem.call("set_surface", p, kind)
		else:
			_get_dict("surfaces")[p] = kind


func _ignite_tile(p: Vector2i, dmg: int, from_env: bool, safe_tiles: Dictionary) -> void:
	if not _is_in_bounds(p) or _is_wall(p) or _is_chasm(p) or _is_closed_door(p):
		return
	if safe_tiles.has(p):
		return
	if from_env:
		_begin_env_autonomous()
	var air_gases_d: Dictionary = _get_dict("air_gases")
	var surfaces_d: Dictionary = _get_dict("surfaces")
	if air_gases_d.has(p) and m.has_method("_detonate_explosive_gas"):
		m.call("_detonate_explosive_gas", p, dmg)
	elif str(surfaces_d.get(p, "")) == "OIL" or _get_dict("oil_slick").has(p) or _get_dict("oil_film").has(p):
		if m.has_method("_ignite_connected_oil"):
			m.call("_ignite_connected_oil", p, dmg)
	else:
		var elem: Variant = m.get("elemental")
		if elem != null and elem.has_method("apply_thermal_to_tile"):
			elem.call("apply_thermal_to_tile", p, 2, true)
		else:
			_set_surface_safe(p, "BURNING", 0)
	_ignite_banners_near(p)
	if from_env:
		_end_env_autonomous()


func _consume_prop_silently(ent: Dictionary) -> void:
	ent["ruptured"] = true
	ent["dead_handled"] = true
	ent["hp"] = 0
	var raw_node: Variant = ent.get("node")
	if is_instance_valid(raw_node) and raw_node is Node:
		(raw_node as Node).queue_free()
	ent["node"] = null
	var ents: Array = _get_entities()
	ents.erase(ent)
	if m.has_method("mark_nav_dirty"):
		m.call("mark_nav_dirty")


func _hide_2d_decor_sprites(tile: Vector2i, kind: String) -> void:
	var art_obj: Variant = m.get("art")
	if art_obj == null:
		return
	var target_tex: Variant = null
	match kind:
		"CRATE_STACK": target_tex = art_obj.get("decor_crate_tex")
		"SUPPLY_BARRELS": target_tex = art_obj.get("decor_barrels_tex")
		"WEAPON_RACK": target_tex = art_obj.get("decor_rack_tex")
		"ORE_CART": target_tex = art_obj.get("decor_ore_cart_tex")
	if target_tex == null:
		return
	var fn_d: Dictionary = _get_dict("floor_nodes")
	if not fn_d.has(tile) or not (fn_d[tile] is Array):
		return
	for item in fn_d[tile] as Array:
		if is_instance_valid(item) and item is Sprite2D:
			var sp: Sprite2D = item as Sprite2D
			if sp.texture == target_tex:
				sp.visible = false


func _set_rig_hook(ent: Dictionary, method_name: String, arg: Variant) -> void:
	var raw_rig: Variant = ent.get("rig3d")
	if is_instance_valid(raw_rig) and raw_rig is Node and (raw_rig as Node).has_method(method_name):
		(raw_rig as Node).call(method_name, arg)


func _damage_entity(ent: Dictionary, dmg: int, color: Color, label_txt: String, is_kinetic: bool = false) -> void:
	if m != null and is_instance_valid(m) and m.has_method("_damage_entity"):
		m.call("_damage_entity", ent, dmg, color, label_txt, is_kinetic)
	else:
		ent["hp"] = int(ent.get("hp", 0)) - dmg


func _push_entity(ent: Dictionary, dir: Vector2i, speed_px: float, steps_tb: int, force_lvl: int = 3) -> void:
	if ent.is_empty() or dir == Vector2i.ZERO:
		return
	var rt: Variant = m.get("realtime")
	if _get_bool("realtime_mode", false) and rt != null and rt.has_method("apply_impulse"):
		var dv := Vector2(float(dir.x), float(dir.y)).normalized()
		rt.call("apply_impulse", ent, dv * speed_px, force_lvl)
	elif m.has_method("_slide_entity"):
		m.call("_slide_entity", ent, dir, steps_tb, 0, force_lvl)


func _spawn_popup(tile: Vector2i, text: String, color: Color) -> void:
	if m != null and is_instance_valid(m) and m.has_method("_spawn_popup"):
		m.call("_spawn_popup", tile, text, color)


func _register_combo(label: String) -> void:
	if m == null or not is_instance_valid(m):
		return
	if _get_int("_autonomous_env_depth", 0) > 0:
		return
	var combo_obj: Variant = m.get("combo")
	if combo_obj != null and combo_obj.has_method("register_link"):
		combo_obj.call("register_link", label)


func _add_shake(strength: float) -> void:
	if m == null or not is_instance_valid(m):
		return
	var cur: float = _get_float("shake_strength", 0.0)
	if strength > cur and "shake_strength" in m:
		m.set("shake_strength", strength)


func _trigger_hitstop(duration_sec: float) -> void:
	if m == null or not is_instance_valid(m) or _get_int("_autonomous_env_depth", 0) > 0:
		return
	if m.has_method("trigger_hitstop"):
		m.call("trigger_hitstop", duration_sec)


func _add_camera_nudge(dir_2d: Vector2, strength_px: float) -> void:
	if _get_int("_autonomous_env_depth", 0) > 0:
		return
	var d3: Node3D = _get_diorama()
	if d3 != null and d3.has_method("add_camera_nudge"):
		d3.call("add_camera_nudge", dir_2d, strength_px)


func _begin_env_autonomous() -> void:
	if m != null and is_instance_valid(m) and m.has_method("begin_env_autonomous"):
		m.call("begin_env_autonomous")


func _end_env_autonomous() -> void:
	if m != null and is_instance_valid(m) and m.has_method("end_env_autonomous"):
		m.call("end_env_autonomous")


func _play_sfx(cue_id: String, vol_db: float = -6.5, pitch: float = 1.0, force: bool = false) -> void:
	var sfx_n: Node = _get_sfx()
	if sfx_n != null and sfx_n.has_method("play"):
		sfx_n.call("play", cue_id, vol_db, pitch, force)


func _play_sfx_at(cue_id: String, wpos: Vector2, vol_db: float = -6.5, pitch: float = 1.0, force: bool = false) -> void:
	var sfx_n: Node = _get_sfx()
	if sfx_n != null and sfx_n.has_method("play_at"):
		sfx_n.call("play_at", cue_id, wpos, vol_db, pitch, force)


func _play_machinery_at(cue_id: String, wpos: Vector2, vol_db: float = -16.0, pitch: float = 1.0) -> void:
	var sfx_n: Node = _get_sfx()
	if sfx_n != null and sfx_n.has_method("play_machinery_at"):
		sfx_n.call("play_machinery_at", cue_id, wpos, vol_db, pitch, false)


func _play_stinger(stinger_id: String, vol_db: float = 0.0) -> void:
	var sfx_n: Node = _get_sfx()
	if sfx_n != null and sfx_n.has_method("play_stinger"):
		sfx_n.call("play_stinger", stinger_id, vol_db)


func _play_cue_at(cue_id: String, wpos: Vector2, opts: Dictionary = {}) -> void:
	var sfx_n: Node = _get_sfx()
	if sfx_n != null and sfx_n.has_method("play_cue"):
		sfx_n.call("play_cue", cue_id, wpos, opts)


func _stop_all_ore_cart_loops(fade_sec: float = 0.14) -> void:
	if _active_ore_cart_loops.is_empty():
		return
	var sfx_n: Node = _get_sfx()
	if sfx_n != null and sfx_n.has_method("stop_loop"):
		for sid_v in _active_ore_cart_loops.keys():
			sfx_n.call("stop_loop", str(sid_v), fade_sec)
	_active_ore_cart_loops.clear()


func _elev_delta_from_player(tile: Vector2i) -> int:
	var pe: Dictionary = _get_player_ent()
	if pe.is_empty():
		return 0
	return _get_elev(tile) - _get_elev(_as_vec2i(pe.get("pos", tile)))
