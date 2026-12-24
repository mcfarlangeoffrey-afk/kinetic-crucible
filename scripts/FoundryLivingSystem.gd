extends RefCounted
class_name FoundryLivingSystem

## Campaign 2: "Living Crucible" — Core Foundry Reactivity & World-Life System.
## Owns per-floor swinging crane hooks, collapsible furnace bridge spans with
## staggered domino collapse, controlled molten ladle pours (with intercept root),
## 6 neutral pressed forge-hands / iron-thralls (NEVER inserted into m.entities),
## 3-act world escalation & guard choreography, Overseer Kael boss drama
## (spectacle-only Phase 2), molten footprints, and distant chasm chain audio.
## Zero preload of Main.gd or sibling scripts. Zero SceneTreeTimers.

enum ActState { ACT_1_SMELTING = 1, ACT_2_OVERSTOKE = 2, ACT_3_UNSEALED = 3 }

const TILE_SIZE: float = 48.0
const TILE_3D: float = 2.0
const SCALE_2D_TO_3D: float = 2.0 / 48.0

const MAX_CRANE_HOOKS: int = 3
const HOOK_MIN_RANGE_TILES: float = 1.5
const HOOK_MAX_RANGE_TILES: float = 4.5
const HOOK_COOLDOWN_SEC: float = 3.0
const HOOK_PIVOT_HEIGHT_3D: float = 10.5
const HOOK_DROP_LEN_3D: float = 7.7
const HOOK_IDLE_CLEARANCE_3D: float = 2.8
const HOOK_CHAND_OFFSET_X_3D: float = -1.30
const SWING_DURATION_SEC: float = 0.48
const SWING_ARC_BASE_Y_3D: float = 0.55
const SWING_ARC_DIP_Y_3D: float = 0.30
const SWING_SLAM_RADIUS_TILES: float = 2.0
const SWING_SLAM_DMG: int = 4
const SWING_SLAM_HITSTOP_SEC: float = 0.036

const BRIDGE_MAX_HP: int = 2
const BRIDGE_WOBBLE_SEC: float = 0.55
const BRIDGE_SNAP_STAGGER_SEC: float = 0.09
const BRIDGE_COLLAPSE_HITSTOP_SEC: float = 0.042

const POUR_MAX_CHARGES: int = 2
const POUR_COOLDOWN_SEC: float = 4.5
const POUR_TELEGRAPH_SEC: float = 0.30
const POUR_DURATION_SEC: float = 1.40
const POUR_TEMP_BED_SEC: float = 6.0
const POUR_BASE_DMG: int = 8
const POUR_INTERCEPT_DMG: int = 16
const POUR_INTERCEPT_VEL_PX: float = 110.0
const POUR_ROOT_SEC: float = 1.5
const POUR_INTERCEPT_HITSTOP_SEC: float = 0.048

const WORKER_THRALL_COUNT: int = 4
const STOCKADE_COUNT: int = 2
const THRALL_FLEE_SPEED_TILES: float = 3.8
const THRALL_RETURN_SPEED_TILES: float = 1.8
const THRALL_COWER_HOLD_SEC: float = 5.5
const THRALL_GUARD_CROUCH_TILES: float = 4.0
const THRALL_BARK_GLOBAL_CD_SEC: float = 6.0
const STOCKADE_HEAL_HP: int = 10

const ACT1_AMBIENT_MIN_SEC: float = 3.5
const ACT1_AMBIENT_MAX_SEC: float = 6.0
const ACT3_SLOWMO_SEC: float = 0.18
const ACT3_SLOWMO_SCALE: float = 0.65

const KAEL_BANNER_DUR_SEC: float = 2.0
const KAEL_PHASE2_HITSTOP_SEC: float = 0.045
const KAEL_CINDER_INTERVAL_P1: float = 0.32
const KAEL_CINDER_INTERVAL_P2: float = 0.14

const MOLTEN_BOOT_STEPS_GRANT: int = 3
const CHAIN_SFX_MIN_SEC: float = 9.0
const CHAIN_SFX_MAX_SEC: float = 14.0
const MAX_STEAM_JETS: int = 4

const DIRS4: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]

const WORKER_ROLES: Array[String] = ["shovel", "hammer", "haul", "sweep"]

const THRALL_FLEE_LINES: Array[String] = [
	"Keep your heads down!",
	"Cover! Out of the lane!",
	"Stay clear of the crucibles!",
	"By the anvil—get back!",
]

const THRALL_FREED_LINES: Array[String] = [
	"Bram bought us time at the locks—Kael dragged him toward the Deep Smelters!",
	"They dropped two troublemakers down Ore-Chute 4 last night… nobody heard them hit bottom.",
]

const THRALL_FREED_OFFSET_M: float = 0.70

const THRALL_EXCLUDED_LANDMARKS: Array[String] = [
	"SLAG_CHANNEL",
	"SPILLWAY_GUTTER",
	"ORE_RAIL",
	"DERAILED_CART",
	"CASTING_BED",
	"COLOSSUS_MOLD",
	"MOLTEN_CASCADE",
	"SCENIC_WATERFALL",
	"BLAST_FURNACE",
	"BELLOWS_RIG",
	"FOUNDRY_WHEEL",
	"SABOTEUR_WORKBENCH",
	"WARPLATE_STAGING",
	"INGOT_STACK",
	"GANTRY_CRANE",
]

const THRALL_EXCLUDED_DECOR_KINDS: Array[String] = [
	"ORE_CART",
	"WEAPON_RACK",
	"CRATE",
	"CRATE_STACK",
	"ANVIL",
	"FORGE_ANVIL",
	"BARREL",
	"BARREL_STACK",
	"SUPPLY_BARRELS",
	"BRAZIER",
	"TOOL_BENCH",
	"ARMOR_STAND",
	"WARPLATE",
	"INGOT_STACK",
]

var m: Node2D = null

var _is_active: bool = false
var _living_data_is_foundry: bool = false
var _sim_time: float = 0.0
var _act: int = ActState.ACT_1_SMELTING
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _diorama_merged: bool = false

# 1. Swinging crane hooks
var _hooks: Array[Dictionary] = []
var _swing_state: Dictionary = {}

# 2. Collapsible furnace bridges
var _bridges: Array[Dictionary] = []
var _bridge_tile_to_idx: Dictionary = {}  # Vector2i -> int

# 3. Controlled molten metal pours & slag root
var _pour_valves: Array[Dictionary] = []
var _active_pours: Array[Dictionary] = []
var _pour_audio_seq: int = 0
var _active_pour_loops: Dictionary = {}   # String slot_id -> true
var _temp_casting_beds: Dictionary = {}   # Vector2i -> float remaining sec
var _rooted_ents: Dictionary = {}         # String uid -> float remaining sec
var _rooted_ent_refs: Dictionary = {}     # String uid -> Dictionary ent ref

# 4. Neutral thralls & stockades (NEVER inserted into m.entities)
var _thralls: Array[Dictionary] = []
var _stockades: Array[Dictionary] = []
var _thrall_bark_cd: float = 0.0
var _thrall_work_sfx_cd: float = 1.8
var _stockade_rattle_cd: float = 9.0
var _thrall_gasp_sfx_cd: float = 0.0
var _thrall_cheer_sfx_played: bool = false
var _thrall_hush_voice_played: bool = false
var _overlook_swell_cur: float = 0.0

# 5. 3-Act escalation, steam jets & guard choreography
var _steam_jet_origins: Array[Vector3] = []
var _steam_jet_dirs: Array[Vector3] = []
var _steam_jets_active: bool = false
var _ambient_anim_timer: float = 4.2
var _slowmo_active: bool = false
var _slowmo_timer: float = 0.0
var _slowmo_start_usec: int = 0

# 6. Overseer Kael drama & Clean Accident mastery
var _overseer_seen_on_floor: bool = false
var _kael_banner_shown: bool = false
var _kael_phase2: bool = false
var _kael_slain: bool = false
var _kael_cinder_acc: float = 0.0
var _kael_crust_voice_played: bool = false
var _kael_damaged_by_weapon: bool = false
var _gideon_act2_voice_played: bool = false
var clean_accident_awarded: bool = false
var _chains_triggered: int = 0
var _epitaphs: Array[String] = []
var _accident_stamps: Array[String] = []

# 7. Molten footprints, distant chain clinks & overlook vista whisper
var _molten_boot_steps: Dictionary = {}   # String uid -> int remaining steps
var _chain_sfx_timer: float = 10.5
var _overlook_whisper_played: bool = false
var _arrival_whisper_played: bool = false
var _arrival_whisper_timer: float = 1.20

# Re-entrancy guards
var _in_blast_hook: bool = false
var _in_fire_hook: bool = false
var _syncing_act: bool = false


# ==============================================================================
# Lifecycle
# ==============================================================================

func _init(host: Node2D = null) -> void:
	m = host
	_rng.seed = 0x4C495631


func reset_floor(living_data: Dictionary = {}) -> void:
	_restore_slowmo_if_active()

	_is_active = false
	_living_data_is_foundry = bool(living_data.get("is_foundry", false))
	_sim_time = 0.0
	_act = ActState.ACT_1_SMELTING
	_diorama_merged = false

	_hooks.clear()
	_swing_state.clear()
	_bridges.clear()
	_bridge_tile_to_idx.clear()
	_stop_all_pour_loops(0.10)
	_pour_valves.clear()
	_active_pours.clear()
	_pour_audio_seq = 0
	_temp_casting_beds.clear()
	_rooted_ents.clear()
	_rooted_ent_refs.clear()
	_thralls.clear()
	_stockades.clear()
	_thrall_bark_cd = 0.0
	_thrall_work_sfx_cd = 1.8
	_stockade_rattle_cd = 9.0
	_thrall_gasp_sfx_cd = 0.0
	_thrall_cheer_sfx_played = false
	_thrall_hush_voice_played = false
	_overlook_swell_cur = 0.0

	_steam_jet_origins.clear()
	_steam_jet_dirs.clear()
	_steam_jets_active = false

	_overseer_seen_on_floor = false
	_kael_banner_shown = false
	_kael_phase2 = false
	_kael_slain = false
	_kael_cinder_acc = 0.0
	_kael_crust_voice_played = false
	_kael_damaged_by_weapon = false
	_gideon_act2_voice_played = false
	clean_accident_awarded = false
	_chains_triggered = 0
	_epitaphs.clear()
	_accident_stamps.clear()
	var sfx_rst: Node = _get_sfx()
	if sfx_rst != null and sfx_rst.has_method("set_overlook_swell"):
		sfx_rst.call("set_overlook_swell", 0.0)

	_molten_boot_steps.clear()
	_overlook_whisper_played = false
	_arrival_whisper_played = false
	_arrival_whisper_timer = 1.20
	_in_blast_hook = false
	_in_fire_hook = false
	_syncing_act = false

	var depth_seed: int = maxi(1, _get_int("depth", 1))
	_rng.seed = 0x4C495631 ^ (depth_seed * 2654435761)
	_ambient_anim_timer = _rng.randf_range(ACT1_AMBIENT_MIN_SEC, ACT1_AMBIENT_MAX_SEC)
	_chain_sfx_timer = _rng.randf_range(CHAIN_SFX_MIN_SEC, CHAIN_SFX_MAX_SEC)
	_stockade_rattle_cd = _rng.randf_range(8.0, 14.0)

	_clear_presentation_state()

	if m == null or not is_instance_valid(m):
		return

	_is_active = _compute_foundry_active()
	if not is_active_foundry():
		return

	_scan_host_floor(living_data, false)
	if not living_data.is_empty():
		_diorama_merged = true
	_sync_living_vfx()
	_sync_act_to_director_and_hud(ActState.ACT_1_SMELTING, "reset")


func cleanup() -> void:
	_restore_slowmo_if_active()
	_stop_all_pour_loops(0.05)
	_overlook_swell_cur = 0.0
	var sfx_cl: Node = _get_sfx()
	if sfx_cl != null and sfx_cl.has_method("set_overlook_swell"):
		sfx_cl.call("set_overlook_swell", 0.0)
	_clear_presentation_state()
	_syncing_act = false
	Engine.time_scale = 1.0


func on_diorama_built(living_data: Dictionary) -> void:
	if m == null or not is_instance_valid(m):
		return
	if living_data.has("is_foundry"):
		_living_data_is_foundry = bool(living_data["is_foundry"])
	_is_active = _compute_foundry_active()
	if not is_active_foundry():
		_clear_living_vfx()
		return

	_scan_host_floor(living_data, true)
	_diorama_merged = true
	_reapply_persistent_3d_state()
	_sync_living_vfx()


func is_active_foundry() -> bool:
	if m == null or not is_instance_valid(m):
		return false
	var slug_ok: bool = (str(m.get("active_campaign_map_slug")) == "crucible_foundry_grand_01")
	if not slug_ok and not _living_data_is_foundry:
		var cb_v: Variant = m.get("current_biome")
		if cb_v is Dictionary:
			var cb_d: Dictionary = cb_v as Dictionary
			var cb_chap: int = int(cb_d.get("chapter", 0))
			var cb_id: String = str(cb_d.get("id", "")).strip_edges().to_upper()
			if cb_chap in [1, 2, 3, 4] and cb_id != "FOUNDRY":
				return false
		elif cb_v is String:
			var cb_s: String = str(cb_v).strip_edges().to_upper()
			if not cb_s.is_empty() and cb_s != "FOUNDRY":
				return false
		if m.has_method("is_foundry_chapter") and not bool(m.call("is_foundry_chapter")):
			return false
	var wow_v: Variant = m.get("wow")
	if wow_v != null and (wow_v is Object) and is_instance_valid(wow_v):
		var wow_obj: Object = wow_v as Object
		if wow_obj.has_method("is_active_foundry"):
			return bool(wow_obj.call("is_active_foundry"))
	return _is_active or _host_is_foundry_chapter()


func has_managed_bridge_tile(tile: Vector2i) -> bool:
	return is_active_foundry() and _bridge_tile_to_idx.has(tile)


func _compute_foundry_active() -> bool:
	if m == null or not is_instance_valid(m):
		return false
	var slug_ok: bool = (str(m.get("active_campaign_map_slug")) == "crucible_foundry_grand_01")
	if not slug_ok and not _living_data_is_foundry:
		var cb_v: Variant = m.get("current_biome")
		if cb_v is Dictionary:
			var cb_d: Dictionary = cb_v as Dictionary
			var cb_chap: int = int(cb_d.get("chapter", 0))
			var cb_id: String = str(cb_d.get("id", "")).strip_edges().to_upper()
			if cb_chap in [1, 2, 3, 4] and cb_id != "FOUNDRY":
				return false
		elif cb_v is String:
			var cb_s: String = str(cb_v).strip_edges().to_upper()
			if not cb_s.is_empty() and cb_s != "FOUNDRY":
				return false
	var wow_v: Variant = m.get("wow")
	if wow_v != null and (wow_v is Object) and is_instance_valid(wow_v):
		var wow_obj: Object = wow_v as Object
		if wow_obj.has_method("is_active_foundry"):
			return bool(wow_obj.call("is_active_foundry"))
	return _host_is_foundry_chapter() or _living_data_is_foundry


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


func step(dt: float) -> void:
	# Always safeguard Act III micro slow-mo restoration using unscaled dt / wall time
	if _slowmo_active:
		if _get_bool("reduced_motion_enabled", false) or _act != ActState.ACT_3_UNSEALED or not is_active_foundry():
			_restore_slowmo_if_active()
		else:
			_step_slowmo(dt)

	if dt <= 0.0 or is_nan(dt) or is_inf(dt):
		return
	if not is_active_foundry():
		return

	_sim_time += dt

	if not _arrival_whisper_played:
		_arrival_whisper_timer -= dt
		if _arrival_whisper_timer <= 0.0:
			_arrival_whisper_played = true
			_trigger_depth1_arrival_whisper()

	if _thrall_bark_cd > 0.0:
		_thrall_bark_cd = maxf(0.0, _thrall_bark_cd - dt)
	if _thrall_gasp_sfx_cd > 0.0:
		_thrall_gasp_sfx_cd = maxf(0.0, _thrall_gasp_sfx_cd - dt)

	_step_hooks(dt)
	if not _swing_state.is_empty():
		_step_crane_swing(dt)

	if not _bridges.is_empty():
		_step_bridges(dt)

	_step_pours(dt)
	_step_temp_casting_beds(dt)
	_step_rooted_entities(dt)

	if not _thralls.is_empty():
		_step_thralls(dt)

	_step_kael_drama(dt)
	_step_act_choreography(dt)
	_step_chasm_chain_audio(dt)
	_step_overlook_swell(dt)
	_sync_living_vfx()


# ==============================================================================
# Public Interactable & Gameplay Hooks (CONTRACT.md Section 4)
# ==============================================================================

func get_interactables() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not is_active_foundry():
		return out

	var pe: Dictionary = _get_player_ent()
	var has_player: bool = not pe.is_empty() and int(pe.get("hp", 0)) > 0
	var p_tile: Vector2i = _as_vec2i(pe.get("pos", Vector2i(-1, -1))) if has_player else Vector2i(-1, -1)
	var p_wpos: Vector2 = _ent_wpos(pe) if has_player else Vector2.ZERO
	var p_swinging: bool = has_player and is_crane_swing_active(pe)

	# Stockades ([E] Cut Chains)
	for st: Dictionary in _stockades:
		if not bool(st.get("active", false)) or bool(st.get("freed", false)):
			continue
		var st_tile: Vector2i = st["tile"] as Vector2i
		out.append({
			"kind": "stockade",
			"id": str(st["id"]),
			"tile": st_tile,
			"world_2d": st["world_2d"] as Vector2,
			"label": "[E] Cut Chains",
			"range_tiles": 1.85,
			"min_range_tiles": 0.0,
			"priority": 90,
		})

	# Controlled Molten Pour valves
	for pv: Dictionary in _pour_valves:
		if not bool(pv.get("active", false)) or bool(pv.get("pouring", false)):
			continue
		var left: int = int(pv.get("pours_left", 0))
		if left <= 0 or float(pv.get("cd", 0.0)) > 0.0:
			continue
		out.append({
			"kind": "pour_valve",
			"id": str(pv["id"]),
			"tile": pv["tile"] as Vector2i,
			"world_2d": pv["world_2d"] as Vector2,
			"label": "[E] Pour Molten Iron (%d/%d)" % [left, int(pv.get("max_pours", POUR_MAX_CHARGES))],
			"range_tiles": 1.85,
			"min_range_tiles": 0.0,
			"priority": 80,
		})

	# Bridge anchor pins (both ends of each intact span)
	for br: Dictionary in _bridges:
		if str(br.get("state", "INTACT")) != "INTACT":
			continue
		var ends_v: Variant = br.get("end_tiles", [])
		if not (ends_v is Array):
			continue
		var ends: Array = ends_v as Array
		var br_idx: int = int(br["idx"])
		for ei in range(ends.size()):
			var et: Vector2i = ends[ei] as Vector2i
			if ei > 0 and et == (ends[0] as Vector2i):
				continue
			out.append({
				"kind": "bridge_pin",
				"id": "bridge_pin_%d_%d" % [br_idx, ei],
				"tile": et,
				"world_2d": _grid_to_world(et),
				"label": "[E] Sever Bridge Pin",
				"range_tiles": 1.85,
				"min_range_tiles": 0.0,
				"priority": 65,
			})

	# Overhead crane hooks (1.5..4.5 t, off cooldown, valid opposite-side landing tile)
	if not p_swinging:
		for hk: Dictionary in _hooks:
			if not bool(hk.get("active", false)) or not bool(hk.get("available", false)):
				continue
			if bool(hk.get("riding", false)) or float(hk.get("cd", 0.0)) > 0.0:
				continue
			var ht: Vector2i = _get_hook_live_tile(hk)
			var hw: Vector2 = _grid_to_world(ht)
			if has_player:
				var dist_t: float = p_wpos.distance_to(hw) / TILE_SIZE
				if dist_t < HOOK_MIN_RANGE_TILES or dist_t > HOOK_MAX_RANGE_TILES:
					continue
				if _find_swing_landing_tile(p_tile, ht) == Vector2i(-1, -1):
					continue
			out.append({
				"kind": "crane_hook",
				"id": str(hk["id"]),
				"tile": ht,
				"world_2d": hw,
				"label": "[E] Swing Crane Hook",
				"range_tiles": HOOK_MAX_RANGE_TILES,
				"min_range_tiles": HOOK_MIN_RANGE_TILES,
				"priority": 50,
			})

	return out


func try_interact_by_id(kind: String, id: String, actor: Dictionary = {}) -> bool:
	if not is_active_foundry():
		return false
	var act_ent: Dictionary = actor if not actor.is_empty() else _get_player_ent()

	match kind:
		"stockade":
			for si in range(_stockades.size()):
				var st: Dictionary = _stockades[si]
				if str(st["id"]) == id or str(st.get("lock_id", "")) == id:
					return _free_stockade(si)
			return false
		"pour_valve":
			for vi in range(_pour_valves.size()):
				var pv: Dictionary = _pour_valves[vi]
				if str(pv["id"]) == id or str(pv.get("chand_id", "")) == id:
					return _trigger_pour(vi)
			return false
		"bridge_pin":
			for bi in range(_bridges.size()):
				var br: Dictionary = _bridges[bi]
				var bid: String = str(br["id"])
				var pin_prefix: String = "bridge_pin_%d" % bi
				if id == bid or id == pin_prefix or id.begins_with(pin_prefix + "_"):
					if str(br.get("state", "INTACT")) != "INTACT":
						return false
					var impact: Vector2i = br["mid_tile"] as Vector2i
					var ends_v: Variant = br.get("end_tiles", [])
					if ends_v is Array and not (ends_v as Array).is_empty():
						var ends: Array = ends_v as Array
						if id.ends_with("_0"):
							impact = ends[0] as Vector2i
						elif id.ends_with("_1") and ends.size() > 1:
							impact = ends[1] as Vector2i
						elif not act_ent.is_empty():
							var ap: Vector2i = _as_vec2i(act_ent.get("pos", impact))
							impact = ends[0] as Vector2i if ap.distance_squared_to(ends[0] as Vector2i) <= ap.distance_squared_to(ends[-1] as Vector2i) else ends[-1] as Vector2i
					_damage_bridge_span(bi, BRIDGE_MAX_HP, impact, "PIN_SEVER")
					if _is_player_ent(act_ent):
						_mark_player_acted(impact, 1)
					return true
			return false
		"crane_hook":
			if act_ent.is_empty():
				return false
			for hi in range(_hooks.size()):
				var hk: Dictionary = _hooks[hi]
				if str(hk["id"]) == id or str(hk.get("chand_id", "")) == id:
					return _start_crane_swing(hi, act_ent)
			return false
	return false


func on_interact_tile(tile: Vector2i, actor: Dictionary = {}) -> bool:
	if not is_active_foundry() or not _is_in_bounds(tile):
		return false
	var act_ent: Dictionary = actor if not actor.is_empty() else _get_player_ent()

	for si in range(_stockades.size()):
		var st: Dictionary = _stockades[si]
		if bool(st.get("active", false)) and not bool(st.get("freed", false)) and (st["tile"] as Vector2i) == tile:
			return _free_stockade(si)

	for vi in range(_pour_valves.size()):
		var pv: Dictionary = _pour_valves[vi]
		if bool(pv.get("active", false)) and (pv["tile"] as Vector2i) == tile:
			if _trigger_pour(vi):
				return true

	if _bridge_tile_to_idx.has(tile):
		var bi: int = int(_bridge_tile_to_idx[tile])
		if bi >= 0 and bi < _bridges.size() and str(_bridges[bi].get("state", "INTACT")) == "INTACT":
			_damage_bridge_span(bi, BRIDGE_MAX_HP, tile, "PIN_SEVER")
			if _is_player_ent(act_ent):
				_mark_player_acted(tile, 1)
			return true

	if not act_ent.is_empty():
		for hi in range(_hooks.size()):
			var hk: Dictionary = _hooks[hi]
			if bool(hk.get("active", false)) and bool(hk.get("available", false)) and _get_hook_live_tile(hk) == tile:
				if _start_crane_swing(hi, act_ent):
					return true

	return false


func is_crane_swing_active(actor: Dictionary = {}) -> bool:
	if _swing_state.is_empty():
		return false
	if actor.is_empty():
		return true
	var uid: String = _ent_uid(actor)
	if uid != "" and uid == str(_swing_state.get("actor_uid", "")):
		return true
	return _is_player_ent(actor) and bool(_swing_state.get("is_player", false))


func is_entity_slag_rooted(ent: Dictionary) -> bool:
	if not is_active_foundry() or ent.is_empty():
		return false
	return float(_rooted_ents.get(_ent_uid(ent), 0.0)) > 0.0


func on_kick_tile(kicker: Dictionary, tile: Vector2i, _dir: Vector2i) -> bool:
	if not is_active_foundry() or not _is_in_bounds(tile):
		return false

	# Kick a stockade to shatter chains
	for si in range(_stockades.size()):
		var st: Dictionary = _stockades[si]
		if bool(st.get("active", false)) and not bool(st.get("freed", false)) and (st["tile"] as Vector2i) == tile:
			return _free_stockade(si)

	# Kick a molten pour valve
	for vi in range(_pour_valves.size()):
		var pv: Dictionary = _pour_valves[vi]
		if bool(pv.get("active", false)) and (pv["tile"] as Vector2i) == tile:
			if _trigger_pour(vi):
				return true

	# Kick a collapsible wooden bridge (1 dmg)
	if _bridge_tile_to_idx.has(tile):
		var bi: int = int(_bridge_tile_to_idx[tile])
		if bi >= 0 and bi < _bridges.size() and str(_bridges[bi].get("state", "INTACT")) == "INTACT":
			_damage_bridge_span(bi, 1, tile, "KICK")
			if _is_player_ent(kicker):
				_mark_player_acted(tile, 1)
			return true

	return false


func on_melee_swing(attacker: Dictionary, target_tiles: Array) -> void:
	if not is_active_foundry() or target_tiles.is_empty():
		return
	var hit_spans: Dictionary = {}
	var is_player: bool = _is_player_ent(attacker)
	for raw_t in target_tiles:
		var tp: Vector2i = _as_vec2i(raw_t)
		if not _is_in_bounds(tp):
			continue
		if _bridge_tile_to_idx.has(tp):
			var bi: int = int(_bridge_tile_to_idx[tp])
			if not hit_spans.has(bi):
				hit_spans[bi] = true
				_damage_bridge_span(bi, 1, tp, "MELEE")
				if is_player:
					_mark_player_acted(tp, 1)


func on_explosion_or_blast(center: Vector2i, radius: int, is_fire: bool = true, is_heavy: bool = true) -> void:
	if not is_active_foundry() or _in_blast_hook:
		return
	_in_blast_hook = true
	var r: int = maxi(1, radius)
	var r_sq: int = r * r + 1
	var hit_spans: Dictionary = {}
	var dmg: int = BRIDGE_MAX_HP if (is_heavy or is_fire) else 1
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy > r_sq:
				continue
			var tp: Vector2i = center + Vector2i(dx, dy)
			if _bridge_tile_to_idx.has(tp):
				var bi: int = int(_bridge_tile_to_idx[tp])
				if not hit_spans.has(bi):
					hit_spans[bi] = true
					_damage_bridge_span(bi, dmg, tp, "BLAST")
	notify_combat_noise(center, maxf(9.0, float(r) * 3.0))
	_in_blast_hook = false


func on_fire_at_tile(tile: Vector2i) -> void:
	if not is_active_foundry() or _in_fire_hook or not _is_in_bounds(tile):
		return
	_in_fire_hook = true
	if _bridge_tile_to_idx.has(tile):
		var bi: int = int(_bridge_tile_to_idx[tile])
		_damage_bridge_span(bi, BRIDGE_MAX_HP, tile, "FIRE")
	_in_fire_hook = false


func on_boulder_or_heavy_hit_tile(tile: Vector2i) -> void:
	if not is_active_foundry() or not _is_in_bounds(tile):
		return
	if _bridge_tile_to_idx.has(tile):
		var bi: int = int(_bridge_tile_to_idx[tile])
		_damage_bridge_span(bi, BRIDGE_MAX_HP, tile, "HEAVY")


func on_entity_damaged(ent: Dictionary, dmg: int, _label_txt: String) -> void:
	if not is_active_foundry() or ent.is_empty() or dmg <= 0:
		return
	var ep: Vector2i = _as_vec2i(ent.get("pos", Vector2i(-1, -1)))
	if _is_overseer_ent(ent):
		_overseer_seen_on_floor = true
		if bool(ent.get("damaged_by_player_weapon", false)):
			_kael_damaged_by_weapon = true
		var hp: int = int(ent.get("hp", 0))
		var max_hp_k: int = maxi(1, int(ent.get("max_hp", 20)))
		var armor_broken: bool = _label_txt.contains("SHATTER") or _label_txt.contains("CRACK") or _label_txt.contains("CRUSH") or int(ent.get("armor", 0)) <= 0 or (hp > 0 and float(hp) <= float(max_hp_k) * 0.72)
		if hp > 0 and armor_broken and not _kael_crust_voice_played:
			_kael_crust_voice_played = true
			_play_living_voice_line("kael_crust_shatter_01", {"speaker": "kael", "pos": _ent_wpos(ent)})
		if hp > 0:
			_check_kael_phase2(ent)
		else:
			on_overseer_slain(ent)
	if ep != Vector2i(-1, -1) and _get_int("_autonomous_env_depth", 0) <= 0:
		notify_combat_noise(ep, 7.5)


func on_entity_step_tile(ent: Dictionary, from_tile: Vector2i, to_tile: Vector2i) -> void:
	if not is_active_foundry() or ent.is_empty() or from_tile == to_tile:
		return
	if int(ent.get("hp", 0)) <= 0 or bool(ent.get("dead_handled", false)):
		return
	var kind_s: String = str(ent.get("kind", ""))
	if kind_s == "PROP" or kind_s == "":
		return
	if is_crane_swing_active(ent):
		return

	var uid: String = _ent_uid(ent)
	var from_hot: bool = _is_hot_casting_bed_tile(from_tile)
	var to_hot: bool = _is_hot_casting_bed_tile(to_tile)

	if from_hot and not to_hot:
		_molten_boot_steps[uid] = MOLTEN_BOOT_STEPS_GRANT
	elif to_hot:
		return

	var rem: int = int(_molten_boot_steps.get(uid, 0))
	if rem > 0 and _is_solid_floor_tile(to_tile):
		var w2: Vector2 = _grid_to_world(to_tile)
		var d3: Node3D = _get_diorama()
		if d3 != null and d3.has_method("stamp_history_scorch"):
			d3.call("stamp_history_scorch", w2, 0.36, 0.55, 0.90)
		if _is_tile_wet(to_tile) or _is_actor_wet(ent):
			_play_sfx_at("steam_s", w2, -10.0)
			var vfx_n: Node3D = _get_wow_vfx()
			if vfx_n != null and vfx_n.has_method("spawn_cloak_steam_puff"):
				vfx_n.call("spawn_cloak_steam_puff", _tile_to_3d(to_tile, 0.16))
		rem -= 1
		if rem <= 0:
			_molten_boot_steps.erase(uid)
		else:
			_molten_boot_steps[uid] = rem


func on_overseer_aggro(ent: Dictionary) -> void:
	if not is_active_foundry() or _kael_banner_shown or ent.is_empty():
		return
	if not _is_overseer_ent(ent) or int(ent.get("hp", 0)) <= 0:
		return
	_overseer_seen_on_floor = true
	_kael_banner_shown = true

	var ui_n: Control = _get_wow_ui()
	if ui_n != null:
		if ui_n.has_method("show_boss_banner"):
			ui_n.call("show_boss_banner", "OVERSEER KAEL", "MASTER OF THE KILN", KAEL_BANNER_DUR_SEC)
		if ui_n.has_method("show_bark"):
			ui_n.call("show_bark", _ent_uid(ent), "Another High Circle rat past the wards? Shovel what's left into the kiln!", _ent_wpos(ent), _ent_pos3(ent, 3.55), "kael", 3.0, ent)

	var kp: Vector2i = _as_vec2i(ent.get("pos", Vector2i.ZERO))
	var kw: Vector2 = _ent_wpos(ent)
	var k3: Vector3 = _ent_pos3(ent, 0.4)
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("spawn_bell_ring"):
		vfx_n.call("spawn_bell_ring", k3, Color(1.0, 0.62, 0.18, 0.92))
	var d3: Node3D = _get_diorama()
	if d3 != null and d3.has_method("spawn_shockwave_3d"):
		d3.call("spawn_shockwave_3d", kp, 150.0, Color(1.0, 0.62, 0.18))
	_play_sfx_at("brute_horn", kw, -3.5, 0.92, true)
	var sfx_ka: Node = _get_sfx()
	if sfx_ka != null:
		if sfx_ka.has_method("play_voice_emblem"):
			sfx_ka.call("play_voice_emblem", "kael", kw)
		if sfx_ka.has_method("set_boss_music"):
			sfx_ka.call("set_boss_music", "kael", 1)
	_play_living_voice_line("kael_aggro_01", {"speaker": "kael", "pos": kw})
	_add_camera_nudge(Vector2(0.0, 1.0), 4.0)


func on_overseer_slain(ent: Dictionary) -> void:
	if not is_active_foundry():
		return
	if not ent.is_empty() and not _is_overseer_ent(ent):
		return
	if _kael_slain:
		return
	_kael_slain = true
	_overseer_seen_on_floor = true

	if not ent.is_empty():
		if bool(ent.get("damaged_by_player_weapon", false)):
			_kael_damaged_by_weapon = true
		var rig: Node = _get_entity_rig3d(ent)
		if rig != null and rig.has_method("set_boss_phase2_glow"):
			rig.call("set_boss_phase2_glow", false)

	var lv: Node3D = _get_living_vfx()
	if lv != null and lv.has_method("set_kael_dread_ring"):
		lv.call("set_kael_dread_ring", false, Vector3.ZERO, false, _sim_time)

	var kw_slain: Vector2 = _ent_wpos(ent) if not ent.is_empty() else Vector2.ZERO
	if not ent.is_empty():
		_play_cue_at("kael_death_groan", kw_slain, {"force": true})
		_play_living_voice_line("kael_slain_01", {"speaker": "kael", "pos": kw_slain})
	else:
		_play_living_voice_line("kael_slain_01", {"speaker": "kael"})
	var sfx_ks: Node = _get_sfx()
	if sfx_ks != null and sfx_ks.has_method("set_boss_music"):
		sfx_ks.call("set_boss_music", "")

	var is_clean_accident: bool = (not ent.is_empty() and not bool(ent.get("damaged_by_player_weapon", false))) or (ent.is_empty() and not _kael_damaged_by_weapon)
	if is_clean_accident:
		_award_clean_accident_mastery(kw_slain)

	_check_act3_unsealed()
	if not _thrall_cheer_sfx_played:
		_shift_thralls_to_cheer()


func _award_clean_accident_mastery(world_pos: Vector2) -> void:
	clean_accident_awarded = true
	var exalted_epi: String = "CRUCIBLE MASTER — CLEAN ACCIDENT"
	if not _epitaphs.has(exalted_epi):
		_epitaphs.append(exalted_epi)
	if not _accident_stamps.has(exalted_epi):
		_accident_stamps.append(exalted_epi)

	if m != null and is_instance_valid(m):
		m.set_meta("clean_accident_awarded", true)
		m.set_meta("foundry_epitaph", exalted_epi)
		if "clean_accident_awarded" in m:
			m.set("clean_accident_awarded", true)
		var ec_v: Variant = m.get("emergent_chains")
		if ec_v != null and (ec_v is Object) and is_instance_valid(ec_v):
			var ec_obj: Object = ec_v as Object
			if str(ec_obj.get("last_epitaph_stamp")).strip_edges().is_empty():
				ec_obj.set("last_epitaph_stamp", exalted_epi)
		var sd_v: Variant = m.get("slice_director")
		if sd_v != null and (sd_v is Object) and is_instance_valid(sd_v):
			var sd_obj: Object = sd_v as Object
			sd_obj.set_meta("clean_accident_awarded", true)
			if sd_obj.has_method("on_foundry_trigger"):
				sd_obj.call("on_foundry_trigger", "clean_accident", {
					"clean_accident_awarded": true,
					"epitaph": exalted_epi,
				})

	var gideon_played: bool = _get_bool("_voice_clean_acc_played_floor", false)
	if not gideon_played:
		if m != null and is_instance_valid(m) and ("_voice_clean_acc_played_floor" in m):
			m.set("_voice_clean_acc_played_floor", true)
		var hid_ca: String = "crag_forge"
		if m != null and is_instance_valid(m) and m.get("hero_data") is Dictionary:
			hid_ca = str((m.get("hero_data") as Dictionary).get("id", "crag_forge"))
		_play_living_voice_line("gideon_clean_accident_01", {
			"speaker": "gideon",
			"hero_id": hid_ca,
			"depth": _get_int("depth", 13),
			"pos": world_pos,
		})
		var ui_ca: Control = _get_wow_ui()
		if ui_ca != null and ui_ca.has_method("show_tether_whisper"):
			ui_ca.call("show_tether_whisper", "A tragic structural failure. Nothing you did at all.", 4.6)

	var torvald_played: bool = _get_bool("_voice_clean_kill_played_floor", false)
	if not torvald_played:
		var hid_tk: String = "crag_forge"
		if m != null and is_instance_valid(m) and m.get("hero_data") is Dictionary:
			hid_tk = str((m.get("hero_data") as Dictionary).get("id", "crag_forge"))
		if hid_tk == "crag_forge" or hid_tk == "torvald" or hid_tk.is_empty():
			if m != null and is_instance_valid(m) and ("_voice_clean_kill_played_floor" in m):
				m.set("_voice_clean_kill_played_floor", true)
			_play_living_voice_line("torvald_clean_kill_01", {"hero_id": "crag_forge", "pos": world_pos})


func on_overstoke() -> void:
	if not is_active_foundry():
		return
	_advance_to_act2()


func on_thermal_shock(_tile: Vector2i) -> void:
	if not is_active_foundry():
		return
	_advance_to_act2()


func get_foundry_act() -> int:
	return _act


func get_foundry_act_heat() -> float:
	if not is_active_foundry():
		return 0.0
	if _act >= ActState.ACT_3_UNSEALED:
		return 1.0
	if _act == ActState.ACT_2_OVERSTOKE:
		return 0.55
	return 0.0


func set_act(act_idx: int, reason: String = "living") -> void:
	if not is_active_foundry() and not _living_data_is_foundry:
		return
	var clamped: int = clampi(act_idx, ActState.ACT_1_SMELTING, ActState.ACT_3_UNSEALED)
	if clamped == ActState.ACT_2_OVERSTOKE:
		_advance_to_act2()
	elif clamped == ActState.ACT_3_UNSEALED:
		if _act < ActState.ACT_2_OVERSTOKE:
			_advance_to_act2()
		_enter_act3_unsealed()
	elif clamped == ActState.ACT_1_SMELTING:
		_restore_slowmo_if_active()
		_act = ActState.ACT_1_SMELTING
		var d3: Node3D = _get_diorama()
		if d3 != null:
			if d3.has_method("set_foundry_act"):
				d3.call("set_foundry_act", ActState.ACT_1_SMELTING)
			var lr1: Variant = d3.get("lighting_rig")
			if lr1 != null and (lr1 as Object).has_method("set_foundry_act_heat"):
				(lr1 as Object).call("set_foundry_act_heat", ActState.ACT_1_SMELTING)
		_sync_act_to_director_and_hud(ActState.ACT_1_SMELTING, reason if not reason.is_empty() else "act_1")


func sync_foundry_act_from_director(act_idx: int, _trigger_id: String = "") -> void:
	if _syncing_act:
		return
	if not is_active_foundry() and not _living_data_is_foundry:
		return
	_syncing_act = true
	var clamped: int = clampi(act_idx, ActState.ACT_1_SMELTING, ActState.ACT_3_UNSEALED)
	if clamped == ActState.ACT_2_OVERSTOKE:
		if _act < ActState.ACT_2_OVERSTOKE:
			_advance_to_act2()
	elif clamped == ActState.ACT_3_UNSEALED:
		if _act < ActState.ACT_2_OVERSTOKE:
			_advance_to_act2()
		_enter_act3_unsealed()
	elif clamped == ActState.ACT_1_SMELTING and _act != ActState.ACT_1_SMELTING:
		_restore_slowmo_if_active()
		_act = ActState.ACT_1_SMELTING
		var d3: Node3D = _get_diorama()
		if d3 != null:
			if d3.has_method("set_foundry_act"):
				d3.call("set_foundry_act", ActState.ACT_1_SMELTING)
			var lr1_d: Variant = d3.get("lighting_rig")
			if lr1_d != null and (lr1_d as Object).has_method("set_foundry_act_heat"):
				(lr1_d as Object).call("set_foundry_act_heat", ActState.ACT_1_SMELTING)
	_syncing_act = false


func on_overlook_vista_enter(hero_id: String, world_pos: Vector3) -> bool:
	if not is_active_foundry() or _overlook_whisper_played:
		return false
	_overlook_whisper_played = true

	var line: String = "The foundry remembers what sleeps below."
	match hero_id.strip_edges().to_lower():
		"crag_forge", "torvald":
			line = "Gods… its barred furnace chest is already blazing, and those mooring chains are straining to snap. Hold on, Bram."
		"night_veil", "nyx", "wren":
			line = "The royal army is bleeding on that bridge with no idea a chained iron giant—sword in hand, furnace heart burning—is one surge from breaking loose."
		"cinder_pact", "vesper":
			line = "My sluices are feeding that iron furnace… they haven't even finished hoisting its left pauldron and it's already waking in the slag!"
		"rime_court", "seraphina", "kiyomi":
			line = "Look behind those iron chest bars—that fire isn't ordinary coal, and those mooring chains won't hold much longer."

	var sfx_n: Node = _get_sfx()
	if sfx_n != null and sfx_n.has_method("play_machinery_at"):
		var w2 := Vector2(world_pos.x / SCALE_2D_TO_3D, world_pos.z / SCALE_2D_TO_3D)
		sfx_n.call("play_machinery_at", "bridge_groan_telegraph", w2, -16.5, 0.78, false)

	var ui_n: Control = _get_wow_ui()
	if ui_n != null and ui_n.has_method("show_overlook_whisper"):
		ui_n.call("show_overlook_whisper", line)
	var hid_norm: String = hero_id.strip_edges().to_lower()
	if hid_norm in ["crag_forge", "torvald"]:
		_play_living_voice_line("torvald_overlook_01", {"hero_id": "crag_forge", "pos": Vector2(world_pos.x / SCALE_2D_TO_3D, world_pos.z / SCALE_2D_TO_3D)})
	_play_living_voice_line("gideon_overlook_01", {"speaker": "gideon", "pos": Vector2(world_pos.x / SCALE_2D_TO_3D, world_pos.z / SCALE_2D_TO_3D)})
	return true


func on_seal_lock_released(ob: Dictionary, remaining_locks: int) -> void:
	if not is_active_foundry():
		return
	var lock_id: String = str(ob.get("id", "")) if not ob.is_empty() else ""
	var lock_pos: Vector2i = _as_vec2i(ob.get("pos", Vector2i(-1, -1))) if not ob.is_empty() else Vector2i(-1, -1)

	var matched_idx: int = -1
	if lock_id != "":
		for si in range(_stockades.size()):
			var st: Dictionary = _stockades[si]
			if not bool(st.get("freed", false)) and str(st.get("lock_id", "")) == lock_id:
				matched_idx = si
				break
	if matched_idx < 0 and lock_pos != Vector2i(-1, -1):
		var best_d: float = 5.5
		for si in range(_stockades.size()):
			var st: Dictionary = _stockades[si]
			if bool(st.get("freed", false)):
				continue
			var st_t: Vector2i = st["tile"] as Vector2i
			var d: float = Vector2(float(st_t.x - lock_pos.x), float(st_t.y - lock_pos.y)).length()
			if d <= best_d:
				best_d = d
				matched_idx = si
	if matched_idx >= 0:
		_free_stockade(matched_idx)

	if remaining_locks <= 0:
		_check_act3_unsealed(true)


func on_chandelier_dropped(chand_id: String, chand_tile: Vector2i) -> bool:
	if not is_active_foundry():
		return true

	# Disable matching chandelier crane hook
	for hi in range(_hooks.size()):
		var hk: Dictionary = _hooks[hi]
		if str(hk.get("source", "")) != "chandelier":
			continue
		var id_match: bool = (chand_id != "" and str(hk.get("chand_id", "")) == chand_id)
		var ht: Vector2i = hk["tile"] as Vector2i
		var pos_match: bool = (ht == chand_tile or Vector2(float(ht.x - chand_tile.x), float(ht.y - chand_tile.y)).length() <= 2.5)
		if id_match or pos_match:
			hk["available"] = false
			hk["active"] = false
			hk["riding"] = false
			if not _swing_state.is_empty() and int(_swing_state.get("hook_idx", -1)) == hi:
				_abort_crane_swing_safely()

	# Disable matching pour valve & return whether ladle still held molten iron
	var had_molten: bool = true
	var matched_vi: int = -1
	for vi in range(_pour_valves.size()):
		var pv: Dictionary = _pour_valves[vi]
		if chand_id != "" and str(pv.get("chand_id", "")) == chand_id:
			matched_vi = vi
			break
	if matched_vi < 0:
		for vi in range(_pour_valves.size()):
			var pv: Dictionary = _pour_valves[vi]
			var ct: Vector2i = pv["chand_tile"] as Vector2i
			if ct == chand_tile or Vector2(float(ct.x - chand_tile.x), float(ct.y - chand_tile.y)).length() <= 2.5:
				matched_vi = vi
				break

	if matched_vi >= 0:
		var pv_m: Dictionary = _pour_valves[matched_vi]
		had_molten = int(pv_m.get("pours_left", 0)) >= 1
		pv_m["active"] = false
		pv_m["pouring"] = false
		for pi in range(_active_pours.size() - 1, -1, -1):
			if int(_active_pours[pi].get("valve_idx", -1)) == matched_vi:
				_active_pours.remove_at(pi)

	_sync_living_vfx()
	return had_molten


func notify_combat_noise(origin_tile: Vector2i, radius_tiles: float = 9.0, bark_hint: String = "") -> void:
	if not is_active_foundry() or _thralls.is_empty():
		return
	var r: float = maxf(0.5, radius_tiles)
	var nearest_idx: int = -1
	var nearest_d: float = r + 0.01

	for ti in range(_thralls.size()):
		var th: Dictionary = _thralls[ti]
		if not bool(th.get("active", false)):
			continue
		if bool(th.get("shackled", false)):
			continue
		var st_s: String = str(th.get("state", "WORK"))
		if st_s == "CHEER":
			continue
		var tw: Vector2 = th["wpos"] as Vector2
		var ow: Vector2 = _grid_to_world(origin_tile)
		var d_t: float = tw.distance_to(ow) / TILE_SIZE
		if d_t > r:
			continue
		if d_t < nearest_d:
			nearest_d = d_t
			nearest_idx = ti
		th["cower_timer"] = THRALL_COWER_HOLD_SEC
		th["returning"] = false
		var corner: Vector2i = th["safe_corner"] as Vector2i
		var cur_t: Vector2i = _world_to_grid(tw)
		if cur_t == corner and tw.distance_to(_grid_to_world(corner)) <= 8.0:
			th["state"] = "COWER"
			th["crouched"] = true
		else:
			th["state"] = "FLEE"
			th["crouched"] = false
			th["path"] = _compute_thrall_path(cur_t, corner, int(th.get("elev", 1)))
			th["path_idx"] = 0

	if nearest_idx >= 0:
		var line: String = bark_hint.strip_edges()
		if line.is_empty():
			line = THRALL_FLEE_LINES[_rng.randi() % THRALL_FLEE_LINES.size()]
		_try_thrall_bark(_thralls[nearest_idx], line)


func get_debug_state() -> Dictionary:
	var hooks_out: Array[Dictionary] = []
	for hk: Dictionary in _hooks:
		hooks_out.append({
			"id": str(hk["id"]),
			"source": str(hk["source"]),
			"chand_id": str(hk.get("chand_id", "")),
			"tile": hk["tile"] as Vector2i,
			"permanent": bool(hk.get("permanent", false)),
			"active": bool(hk.get("active", false)),
			"available": bool(hk.get("available", false)),
			"riding": bool(hk.get("riding", false)),
			"cd": float(hk.get("cd", 0.0)),
		})
	var bridges_out: Array[Dictionary] = []
	for br: Dictionary in _bridges:
		bridges_out.append({
			"id": str(br["id"]),
			"tiles": (br["tiles"] as Array[Vector2i]).duplicate(),
			"mid_tile": br["mid_tile"] as Vector2i,
			"hp": int(br["hp"]),
			"max_hp": int(br["max_hp"]),
			"state": str(br["state"]),
			"wobble_01": float(br.get("wobble_01", 0.0)),
			"snapped_count": (br["snapped_tiles"] as Array[Vector2i]).size(),
		})
	var valves_out: Array[Dictionary] = []
	for pv: Dictionary in _pour_valves:
		valves_out.append({
			"id": str(pv["id"]),
			"chand_id": str(pv["chand_id"]),
			"chand_tile": pv["chand_tile"] as Vector2i,
			"tile": pv["tile"] as Vector2i,
			"pours_left": int(pv["pours_left"]),
			"cd": float(pv["cd"]),
			"active": bool(pv["active"]),
			"pouring": bool(pv["pouring"]),
		})
	var thralls_out: Array[Dictionary] = []
	for th: Dictionary in _thralls:
		thralls_out.append({
			"id": str(th["id"]),
			"role": str(th["role"]),
			"state": str(th["state"]),
			"shackled": bool(th.get("shackled", false)),
			"crouched": bool(th.get("crouched", false)),
			"tile": _world_to_grid(th["wpos"] as Vector2),
			"home_tile": th["home_tile"] as Vector2i,
			"safe_corner": th["safe_corner"] as Vector2i,
			"active": bool(th.get("active", false)),
		})
	var stockades_out: Array[Dictionary] = []
	for st: Dictionary in _stockades:
		stockades_out.append({
			"id": str(st["id"]),
			"lock_id": str(st.get("lock_id", "")),
			"tile": st["tile"] as Vector2i,
			"freed": bool(st.get("freed", false)),
			"active": bool(st.get("active", false)),
			"heal_granted": bool(st.get("heal_granted", false)),
		})
	return {
		"active_foundry": is_active_foundry(),
		"act": _act,
		"hooks": hooks_out,
		"bridges": bridges_out,
		"pour_valves": valves_out,
		"thralls": thralls_out,
		"stockades": stockades_out,
		"kael_banner_shown": _kael_banner_shown,
		"kael_phase2": _kael_phase2,
		"clean_accident_awarded": clean_accident_awarded,
		"swing_active": not _swing_state.is_empty(),
		"rooted_count": _rooted_ents.size(),
		"molten_boot_actors": _molten_boot_steps.duplicate(),
		"steam_jets_active": _steam_jets_active,
	}


func is_clean_accident_awarded() -> bool:
	return clean_accident_awarded


func get_thralls_freed_count() -> int:
	var cnt: int = 0
	for st: Dictionary in _stockades:
		if bool(st.get("freed", false)):
			cnt += 1
	return cnt


func get_epitaphs() -> Array[String]:
	var out: Array[String] = _epitaphs.duplicate()
	var ec_v: Variant = m.get("emergent_chains") if (m != null and is_instance_valid(m)) else null
	if ec_v != null and (ec_v is Object) and is_instance_valid(ec_v):
		var ec_obj: Object = ec_v as Object
		if ec_obj.has_method("get_last_epitaph_stamp"):
			var stp: String = str(ec_obj.call("get_last_epitaph_stamp")).strip_edges()
			if not stp.is_empty() and not out.has(stp):
				out.append(stp)
	return out


func get_accident_stamps() -> Array[String]:
	var out: Array[String] = _accident_stamps.duplicate()
	var ec_v: Variant = m.get("emergent_chains") if (m != null and is_instance_valid(m)) else null
	if ec_v != null and (ec_v is Object) and is_instance_valid(ec_v):
		var ec_obj: Object = ec_v as Object
		if ec_obj.has_method("get_discovered_ids"):
			var ids_v: Variant = ec_obj.call("get_discovered_ids")
			if ids_v is Array:
				for aid_v in ids_v as Array:
					var aid: String = str(aid_v).strip_edges()
					if not aid.is_empty() and not out.has(aid):
						out.append(aid)
	return out


func get_mastery_stats() -> Dictionary:
	var chains_cnt: int = _chains_triggered
	var sparks: int = _get_int("xp_total", 0)
	if m != null and is_instance_valid(m):
		var raw_sp: Variant = m.get("sparks_earned")
		if raw_sp != null:
			sparks = maxi(sparks, int(raw_sp))
		var ec_v: Variant = m.get("emergent_chains")
		if ec_v != null and (ec_v is Object) and is_instance_valid(ec_v):
			var ec_obj: Object = ec_v as Object
			var tk: int = int(ec_obj.get("_total_chain_kills"))
			var dc: int = int(ec_obj.call("get_discovered_count")) if ec_obj.has_method("get_discovered_count") else 0
			chains_cnt = maxi(chains_cnt, maxi(tk, dc))
	return {
		"chains_triggered": chains_cnt,
		"clean_accident": clean_accident_awarded,
		"epitaphs": get_epitaphs(),
		"accident_stamps": get_accident_stamps(),
		"sparks_earned": sparks,
		"thralls_freed": get_thralls_freed_count(),
	}


# ==============================================================================
# Floor Scanning & living_data Ingestion
# ==============================================================================

func _scan_host_floor(living_data: Dictionary, preserve_state: bool) -> void:
	# Steam jet vents (up to 4)
	var raw_orig: Variant = living_data.get("steam_jet_origins")
	var raw_dirs: Variant = living_data.get("steam_jet_dirs")
	if raw_orig is Array and raw_dirs is Array:
		var o_arr: Array = raw_orig as Array
		var d_arr: Array = raw_dirs as Array
		var cnt: int = mini(MAX_STEAM_JETS, mini(o_arr.size(), d_arr.size()))
		if cnt > 0:
			_steam_jet_origins.clear()
			_steam_jet_dirs.clear()
			for i in range(cnt):
				if o_arr[i] is Vector3 and d_arr[i] is Vector3:
					_steam_jet_origins.append(o_arr[i] as Vector3)
					var dv: Vector3 = d_arr[i] as Vector3
					_steam_jet_dirs.append(dv.normalized() if dv.length_squared() > 0.0001 else Vector3.UP)

	# Valve placement hints from Diorama3DBuilder
	var valve_hints: Dictionary = {}  # String chand_id -> Vector2i
	var raw_hints: Variant = living_data.get("pour_valve_tiles")
	if raw_hints is Array:
		for hv in raw_hints as Array:
			if hv is Dictionary:
				var hd: Dictionary = hv as Dictionary
				var cid_h: String = str(hd.get("chand_id", ""))
				var ht_h: Vector2i = _as_vec2i(hd.get("tile", Vector2i(-1, -1)))
				if cid_h != "" and ht_h != Vector2i(-1, -1):
					valve_hints[cid_h] = ht_h

	# 1. Bridges (flood-fill m.wooden_bridges + living_data bridge_tiles)
	if not preserve_state or _bridges.is_empty():
		_scan_bridges(living_data)

	# 2. Chandeliers -> crane hooks + pour valves
	_scan_chandeliers(valve_hints, preserve_state)

	# 3. Permanent bridge midpoint crane hooks (up to MAX_CRANE_HOOKS total)
	_ensure_bridge_hooks()

	# 4. Stockades + 6 neutral thralls (only once per floor once map bounds/obstacles exist)
	if not preserve_state or _thralls.is_empty():
		if _get_int("map_w", 0) > 0 and _get_int("map_h", 0) > 0:
			_build_stockades_and_thralls()

	# 5. Track if an overseer exists on this floor
	if not _find_living_overseer().is_empty():
		_overseer_seen_on_floor = true


func _scan_bridges(living_data: Dictionary) -> void:
	var pool: Dictionary = {}  # Vector2i -> true
	var wb_d: Dictionary = _get_dict("wooden_bridges")
	for k_v in wb_d.keys():
		var bp: Vector2i = _as_vec2i(k_v)
		if bp != Vector2i(-1, -1):
			var info: Variant = wb_d[k_v]
			if info is Dictionary and bool((info as Dictionary).get("collapsed", false)):
				continue
			pool[bp] = true
	var raw_bt: Variant = living_data.get("bridge_tiles")
	if raw_bt is Array:
		for bt_v in raw_bt as Array:
			var bp2: Vector2i = _as_vec2i(bt_v)
			if bp2 != Vector2i(-1, -1) and not _is_chasm(bp2):
				pool[bp2] = true

	var visited: Dictionary = {}
	var sorted_keys: Array[Vector2i] = []
	for pk_v in pool.keys():
		sorted_keys.append(pk_v as Vector2i)
	sorted_keys.sort_custom(_cmp_vec2i_yx)

	for start_p: Vector2i in sorted_keys:
		if visited.has(start_p) or _bridge_tile_to_idx.has(start_p):
			continue
		var comp: Array[Vector2i] = []
		var q: Array[Vector2i] = [start_p]
		var head: int = 0
		visited[start_p] = true
		while head < q.size():
			var cur: Vector2i = q[head]
			head += 1
			comp.append(cur)
			for d4: Vector2i in DIRS4:
				var np: Vector2i = cur + d4
				if pool.has(np) and not visited.has(np):
					visited[np] = true
					q.append(np)
		comp.sort_custom(_cmp_vec2i_yx)
		var mid_idx: int = int(floor(float(comp.size()) * 0.5))
		var mid_t: Vector2i = comp[mid_idx]
		var base_elev: int = _get_elev(mid_t)
		for ct: Vector2i in comp:
			base_elev = maxi(base_elev, _get_elev(ct))
		var ends: Array[Vector2i] = [comp[0], comp[comp.size() - 1]]
		var span_idx: int = _bridges.size()
		var snapped: Array[Vector2i] = []
		var snap_q: Array[Vector2i] = []
		_bridges.append({
			"id": "bridge_%d" % span_idx,
			"idx": span_idx,
			"tiles": comp,
			"mid_tile": mid_t,
			"end_tiles": ends,
			"base_elev": base_elev,
			"hp": BRIDGE_MAX_HP,
			"max_hp": BRIDGE_MAX_HP,
			"state": "INTACT",
			"wobble_t": 0.0,
			"wobble_01": 0.0,
			"impact_tile": mid_t,
			"snap_queue": snap_q,
			"snap_timer": 0.0,
			"snapped_tiles": snapped,
		})
		for ct: Vector2i in comp:
			_bridge_tile_to_idx[ct] = span_idx


func _scan_chandeliers(valve_hints: Dictionary, preserve_state: bool) -> void:
	var raw_ch: Variant = m.get("chandeliers")
	if not (raw_ch is Array):
		return
	var ch_list: Array = raw_ch as Array
	if ch_list.is_empty():
		return

	var reserved: Dictionary = _collect_reserved_tiles()
	for ci in range(ch_list.size()):
		if not (ch_list[ci] is Dictionary):
			continue
		var ch: Dictionary = ch_list[ci] as Dictionary
		var wp: Vector2i = _as_vec2i(ch.get("winch_pos", Vector2i(-1, -1)))
		if wp != Vector2i(-1, -1):
			reserved[wp] = true
		var cp_r: Vector2i = _as_vec2i(ch.get("pos", Vector2i(-1, -1)))
		if cp_r != Vector2i(-1, -1):
			reserved[cp_r] = true

	for pv_ex: Dictionary in _pour_valves:
		reserved[pv_ex["tile"] as Vector2i] = true

	for ci in range(ch_list.size()):
		if not (ch_list[ci] is Dictionary):
			continue
		var ch: Dictionary = ch_list[ci] as Dictionary
		var cid: String = str(ch.get("id", "chan_%d" % ci))
		if cid == "":
			cid = "chan_%d" % ci
		var cp: Vector2i = _as_vec2i(ch.get("pos", Vector2i(-1, -1)))
		if cp == Vector2i(-1, -1):
			continue
		var dropped: bool = bool(ch.get("dropped", false))

		# Check if valve already exists for this chandelier
		var existing_vi: int = -1
		for vi in range(_pour_valves.size()):
			if str(_pour_valves[vi].get("chand_id", "")) == cid:
				existing_vi = vi
				break

		if existing_vi >= 0:
			var pv_cur: Dictionary = _pour_valves[existing_vi]
			if dropped:
				pv_cur["active"] = false
				pv_cur["pouring"] = false
			elif preserve_state and not _diorama_merged and _sim_time < 0.05 and valve_hints.has(cid):
				var hint_t: Vector2i = valve_hints[cid] as Vector2i
				if _is_valid_valve_tile(hint_t, reserved):
					reserved.erase(pv_cur["tile"] as Vector2i)
					pv_cur["tile"] = hint_t
					pv_cur["world_2d"] = _grid_to_world(hint_t)
					reserved[hint_t] = true
		elif not dropped:
			var vt: Vector2i = _pick_pour_valve_tile(cid, cp, valve_hints, reserved)
			if vt != Vector2i(-1, -1):
				reserved[vt] = true
				_pour_valves.append({
					"id": "valve_%s" % cid,
					"chand_id": cid,
					"chand_idx": ci,
					"chand_tile": cp,
					"tile": vt,
					"world_2d": _grid_to_world(vt),
					"pours_left": POUR_MAX_CHARGES,
					"max_pours": POUR_MAX_CHARGES,
					"cd": 0.0,
					"active": true,
					"pouring": false,
				})

		# Chandelier crane hook (up to 2 chandelier hooks, leaving room for bridge midpoint hook)
		var existing_hi: int = -1
		for hi in range(_hooks.size()):
			if str(_hooks[hi].get("chand_id", "")) == cid:
				existing_hi = hi
				break
		if existing_hi >= 0:
			if dropped:
				_hooks[existing_hi]["available"] = false
				_hooks[existing_hi]["active"] = false
		elif not dropped and _count_hooks_by_source("chandelier") < 2 and _hooks.size() < MAX_CRANE_HOOKS:
			var base_elev: int = _get_elev(cp)
			_hooks.append({
				"id": "hook_%s" % cid,
				"source": "chandelier",
				"chand_id": cid,
				"chand_idx": ci,
				"bridge_idx": -1,
				"tile": cp,
				"base_elev": base_elev,
				"base_y3": _elev_to_y(base_elev),
				"pivot_height": HOOK_PIVOT_HEIGHT_3D,
				"drop_len": HOOK_DROP_LEN_3D,
				"permanent": false,
				"active": true,
				"available": true,
				"riding": false,
				"cd": 0.0,
				"swing_dir_xz": Vector3(1.0, 0.0, 0.0),
				"swing_angle": 0.0,
				"swing_vel": 0.0,
				"rider_3d": Vector3.ZERO,
			})


func _ensure_bridge_hooks() -> void:
	for br: Dictionary in _bridges:
		if _hooks.size() >= MAX_CRANE_HOOKS:
			break
		var bi: int = int(br["idx"])
		var hid: String = "bridge_hook_%d" % bi
		var exists: bool = false
		for hk: Dictionary in _hooks:
			if str(hk["id"]) == hid:
				exists = true
				break
		if exists:
			continue
		var mid_t: Vector2i = br["mid_tile"] as Vector2i
		var base_elev: int = int(br["base_elev"])
		_hooks.append({
			"id": hid,
			"source": "bridge",
			"chand_id": "",
			"chand_idx": -1,
			"bridge_idx": bi,
			"tile": mid_t,
			"base_elev": base_elev,
			"base_y3": _elev_to_y(base_elev),
			"pivot_height": HOOK_PIVOT_HEIGHT_3D,
			"drop_len": HOOK_DROP_LEN_3D,
			"permanent": true,
			"active": true,
			"available": true,
			"riding": false,
			"cd": 0.0,
			"swing_dir_xz": Vector3(1.0, 0.0, 0.0),
			"swing_angle": 0.0,
			"swing_vel": 0.0,
			"rider_3d": Vector3.ZERO,
		})


func _pick_pour_valve_tile(cid: String, cp: Vector2i, valve_hints: Dictionary, reserved: Dictionary) -> Vector2i:
	var prefs: Array[Vector2i] = []
	if valve_hints.has(cid):
		prefs.append(valve_hints[cid] as Vector2i)
	if cid == "chan_nave":
		prefs.append(Vector2i(27, 13))
		prefs.append(Vector2i(27, 14))
	elif cid == "chan_lockhouse":
		prefs.append(Vector2i(38, 14))
		prefs.append(Vector2i(38, 13))

	for pr: Vector2i in prefs:
		if _is_valid_valve_tile(pr, reserved):
			return pr

	# Generic BFS fallback: prefer radius 2..3 at same elevation, then 1..4 any elevation
	var cp_elev: int = _get_elev(cp)
	var fallback_any: Vector2i = Vector2i(-1, -1)
	var visited: Dictionary = {cp: true}
	var q: Array[Vector2i] = [cp]
	var head: int = 0
	while head < q.size():
		var cur: Vector2i = q[head]
		head += 1
		var dist: int = absi(cur.x - cp.x) + absi(cur.y - cp.y)
		if dist >= 1 and dist <= 4 and _is_valid_valve_tile(cur, reserved):
			var eu: float = Vector2(float(cur.x - cp.x), float(cur.y - cp.y)).length()
			if eu >= 1.8 and eu <= 3.2 and _get_elev(cur) == cp_elev:
				return cur
			if fallback_any == Vector2i(-1, -1):
				fallback_any = cur
		if dist >= 4:
			continue
		for d4: Vector2i in DIRS4:
			var np: Vector2i = cur + d4
			if _is_in_bounds(np) and not visited.has(np):
				visited[np] = true
				q.append(np)
	return fallback_any


func _is_valid_valve_tile(p: Vector2i, reserved: Dictionary) -> bool:
	if not _is_solid_floor_tile(p):
		return false
	if reserved.has(p):
		return false
	if _bridge_tile_to_idx.has(p) or _get_dict("wooden_bridges").has(p):
		return false
	if _is_hot_casting_bed_tile(p):
		return false
	if _get_dict("traps").has(p):
		return false
	var surf: String = str(_get_dict("surfaces").get(p, ""))
	if surf == "BURNING":
		return false
	return true


func _build_stockades_and_thralls() -> void:
	_stockades.clear()
	_thralls.clear()

	var reserved: Dictionary = _collect_reserved_tiles()
	for pv: Dictionary in _pour_valves:
		reserved[pv["tile"] as Vector2i] = true
	for bk_v in _get_dict("wooden_bridges").keys():
		reserved[_as_vec2i(bk_v)] = true
	for br: Dictionary in _bridges:
		for bt: Vector2i in br["tiles"] as Array[Vector2i]:
			reserved[bt] = true
	var excluded_lm: Dictionary = _collect_thrall_excluded_tiles()
	for ex_k in excluded_lm.keys():
		reserved[ex_k] = true

	var spawn_tiles: Array[Vector2i] = _collect_actor_spawn_tiles()

	# Gather SEAL_LOCK obstacles (prefer seal_pit and seal_summit)
	var locks: Array[Dictionary] = []
	var raw_obs: Variant = m.get("obstacles")
	if raw_obs is Array:
		var other_locks: Array[Dictionary] = []
		for ob_v in raw_obs as Array:
			if not (ob_v is Dictionary):
				continue
			var ob: Dictionary = ob_v as Dictionary
			if bool(ob.get("destroyed", false)) or str(ob.get("kind", "")) != "SEAL_LOCK":
				continue
			var oid: String = str(ob.get("id", ""))
			if oid == "seal_pit" or oid == "seal_summit":
				locks.append(ob)
			else:
				other_locks.append(ob)
		for ol: Dictionary in other_locks:
			locks.append(ol)

	# Place up to 2 stockades beside SEAL_LOCKs (with landmark fallback)
	var lock_anchors: Array[Dictionary] = []
	for li in range(mini(STOCKADE_COUNT, locks.size())):
		var lob: Dictionary = locks[li]
		lock_anchors.append({
			"lock_id": str(lob.get("id", "seal_%d" % li)),
			"pos": _as_vec2i(lob.get("pos", Vector2i(-1, -1))),
			"is_open": bool(lob.get("is_open", false)),
		})
	if lock_anchors.size() < STOCKADE_COUNT:
		var fb_anchors: Array[Vector2i] = _collect_landmark_tiles(["COLOSSUS_MOLD", "CASTING_BED", "BLAST_FURNACE"])
		var stairs_t: Vector2i = _as_vec2i(m.get("stairs_pos"))
		if stairs_t != Vector2i(-1, -1):
			fb_anchors.append(stairs_t)
		for fbp: Vector2i in fb_anchors:
			if lock_anchors.size() >= STOCKADE_COUNT:
				break
			lock_anchors.append({
				"lock_id": "stockade_anchor_%d" % lock_anchors.size(),
				"pos": fbp,
				"is_open": false,
			})

	for si in range(mini(STOCKADE_COUNT, lock_anchors.size())):
		var anc: Dictionary = lock_anchors[si]
		var apos: Vector2i = anc["pos"] as Vector2i
		if apos == Vector2i(-1, -1):
			continue
		var st_tile: Vector2i = _find_safe_thrall_tile(apos, 5, reserved, spawn_tiles, 2.0)
		if st_tile == Vector2i(-1, -1):
			st_tile = _find_safe_thrall_tile(apos, 6, reserved, spawn_tiles, 1.0)
		if st_tile == Vector2i(-1, -1):
			continue
		reserved[st_tile] = true
		var elev_s: int = _get_elev(st_tile)
		var yaw_s: float = _pick_open_facing_yaw(st_tile, apos)
		var is_freed: bool = bool(anc.get("is_open", false))
		var th_idx: int = _thralls.size()
		var corner_s: Vector2i = _find_safe_corner(st_tile, elev_s, reserved)
		var st_w: Vector2 = _grid_to_world(st_tile)
		var init_w: Vector2 = _compute_freed_step_aside_wpos(st_tile, st_w, yaw_s, elev_s) if is_freed else st_w
		var empty_path: Array[Vector2i] = []
		_thralls.append({
			"id": "thrall_shackled_%d" % si,
			"role": "sweep" if is_freed else "shackled",
			"state": "COWER" if not is_freed else "WORK",
			"shackled": not is_freed,
			"crouched": not is_freed,
			"home_tile": st_tile,
			"safe_corner": corner_s,
			"wpos": init_w,
			"work_wpos": init_w,
			"elev": elev_s,
			"yaw": yaw_s,
			"work_yaw": yaw_s,
			"phase": float(th_idx) * 1.37,
			"cower_timer": 0.0,
			"returning": false,
			"path": empty_path,
			"path_idx": 0,
			"active": true,
		})
		_stockades.append({
			"id": "stockade_%s" % str(anc["lock_id"]),
			"lock_id": str(anc["lock_id"]),
			"tile": st_tile,
			"world_2d": _grid_to_world(st_tile),
			"world_3d": _tile_to_3d(st_tile, 0.0),
			"yaw": yaw_s,
			"freed": is_freed,
			"active": true,
			"thrall_idx": th_idx,
			"heal_granted": is_freed,
		})

	# Place 4 active worker thralls distributed across Foundry work stations
	var worker_anchors: Array[Vector2i] = _collect_landmark_tiles([
		"ORE_RAIL",
		"CASTING_BED",
		"SABOTEUR_WORKBENCH",
		"INGOT_STACK",
		"DERAILED_CART",
		"WARPLATE_STAGING",
		"BLAST_FURNACE",
		"COLOSSUS_MOLD",
	])
	var placed_workers: Array[Vector2i] = []
	for wi in range(WORKER_THRALL_COUNT):
		var chosen: Vector2i = Vector2i(-1, -1)
		var face_target: Vector2i = Vector2i(-1, -1)
		# Pick an anchor well-separated from previously placed workers
		var best_anc_score: float = -1.0
		var best_anc: Vector2i = Vector2i(-1, -1)
		for wa: Vector2i in worker_anchors:
			var min_d: float = 999.0
			for pw: Vector2i in placed_workers:
				min_d = minf(min_d, Vector2(float(wa.x - pw.x), float(wa.y - pw.y)).length())
			if min_d > best_anc_score:
				var cand: Vector2i = _find_safe_thrall_tile(wa, 4, reserved, spawn_tiles, 2.0)
				if cand != Vector2i(-1, -1):
					best_anc_score = min_d
					best_anc = wa
					chosen = cand
		if chosen != Vector2i(-1, -1):
			face_target = best_anc
		else:
			# Whole-map fallback maximizing spread
			chosen = _find_any_safe_thrall_tile(reserved, spawn_tiles, placed_workers)
		if chosen == Vector2i(-1, -1):
			break
		reserved[chosen] = true
		placed_workers.append(chosen)
		var elev_w: int = _get_elev(chosen)
		var yaw_w: float = _pick_open_facing_yaw(chosen, face_target)
		var corner_w: Vector2i = _find_safe_corner(chosen, elev_w, reserved)
		var th_idx_w: int = _thralls.size()
		var empty_path_w: Array[Vector2i] = []
		_thralls.append({
			"id": "thrall_worker_%d" % wi,
			"role": WORKER_ROLES[wi % WORKER_ROLES.size()],
			"state": "WORK",
			"shackled": false,
			"crouched": false,
			"home_tile": chosen,
			"safe_corner": corner_w,
			"wpos": _grid_to_world(chosen),
			"elev": elev_w,
			"yaw": yaw_w,
			"work_yaw": yaw_w,
			"phase": float(th_idx_w) * 1.13,
			"cower_timer": 0.0,
			"returning": false,
			"path": empty_path_w,
			"path_idx": 0,
			"active": true,
		})


func _reapply_persistent_3d_state() -> void:
	var d3: Node3D = _get_diorama()
	if d3 != null:
		for br: Dictionary in _bridges:
			var bst: String = str(br.get("state", "INTACT"))
			if bst == "WOBBLING" and d3.has_method("set_bridge_tile_wobble"):
				var w01: float = float(br.get("wobble_01", 0.0))
				for bt: Vector2i in br["tiles"] as Array[Vector2i]:
					d3.call("set_bridge_tile_wobble", bt, w01)
			elif (bst == "COLLAPSING" or bst == "COLLAPSED") and d3.has_method("hide_bridge_tile"):
				for st_t: Vector2i in br["snapped_tiles"] as Array[Vector2i]:
					d3.call("hide_bridge_tile", st_t)
		if _act >= ActState.ACT_2_OVERSTOKE and d3.has_method("set_foundry_act"):
			d3.call("set_foundry_act", _act)

	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and _act >= ActState.ACT_2_OVERSTOKE:
		if vfx_n.has_method("set_act2_ash_boost"):
			vfx_n.call("set_act2_ash_boost", true)
		_ensure_steam_jet_fallback()
		if not _steam_jet_origins.is_empty() and vfx_n.has_method("set_overstoke_steam_jets"):
			_steam_jets_active = true
			vfx_n.call("set_overstoke_steam_jets", _steam_jet_origins, _steam_jet_dirs)

	if _kael_phase2 and not _kael_slain:
		var kael: Dictionary = _find_living_overseer()
		if not kael.is_empty():
			var rig: Node = _get_entity_rig3d(kael)
			if rig != null and rig.has_method("set_boss_phase2_glow"):
				rig.call("set_boss_phase2_glow", true)


func _clear_presentation_state() -> void:
	_clear_living_vfx()
	var ui_n: Control = _get_wow_ui()
	if ui_n != null and ui_n.has_method("hide_boss_banner"):
		ui_n.call("hide_boss_banner")
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null:
		if vfx_n.has_method("set_act2_ash_boost"):
			vfx_n.call("set_act2_ash_boost", false)
		if vfx_n.has_method("set_overstoke_steam_jets"):
			vfx_n.call("set_overstoke_steam_jets", [], [])


func _clear_living_vfx() -> void:
	var lv: Node3D = _get_living_vfx()
	if lv != null and lv.has_method("clear_all"):
		lv.call("clear_all")


# ==============================================================================
# Feature 1: Swinging Grapple / Overhead Crane Ride
# ==============================================================================

func _step_hooks(dt: float) -> void:
	var raw_ch: Variant = m.get("chandeliers")
	var ch_list: Array = (raw_ch as Array) if (raw_ch is Array) else []
	for hi in range(_hooks.size()):
		var hk: Dictionary = _hooks[hi]
		if str(hk.get("source", "")) == "chandelier" and bool(hk.get("active", false)):
			var ci: int = int(hk.get("chand_idx", -1))
			if ci >= 0 and ci < ch_list.size() and ch_list[ci] is Dictionary:
				var ch: Dictionary = ch_list[ci] as Dictionary
				if bool(ch.get("dropped", false)):
					hk["active"] = false
					hk["available"] = false
					hk["riding"] = false
					continue
				hk["tile"] = _as_vec2i(ch.get("pos", hk["tile"]))

		var cd_v: float = float(hk.get("cd", 0.0))
		if cd_v > 0.0:
			hk["cd"] = maxf(0.0, cd_v - dt)

		if not bool(hk.get("riding", false)):
			# Damped pendulum settle after a ride
			var ang: float = float(hk.get("swing_angle", 0.0))
			var vel: float = float(hk.get("swing_vel", 0.0))
			if absf(ang) > 0.002 or absf(vel) > 0.002:
				vel += (-18.0 * ang - 3.6 * vel) * dt
				ang += vel * dt
				hk["swing_angle"] = ang
				hk["swing_vel"] = vel
			else:
				hk["swing_angle"] = 0.0
				hk["swing_vel"] = 0.0


func _start_crane_swing(hook_idx: int, actor: Dictionary) -> bool:
	if hook_idx < 0 or hook_idx >= _hooks.size() or actor.is_empty():
		return false
	if not _swing_state.is_empty():
		return false
	if int(actor.get("hp", 0)) <= 0:
		return false
	var hk: Dictionary = _hooks[hook_idx]
	if not bool(hk.get("active", false)) or not bool(hk.get("available", false)):
		return false
	if bool(hk.get("riding", false)) or float(hk.get("cd", 0.0)) > 0.0:
		return false

	var ht: Vector2i = _get_hook_live_tile(hk)
	var hw: Vector2 = _grid_to_world(ht)
	var start_tile: Vector2i = _as_vec2i(actor.get("pos", Vector2i(-1, -1)))
	var start_wpos: Vector2 = _ent_wpos(actor)
	var dist_t: float = start_wpos.distance_to(hw) / TILE_SIZE
	if dist_t < HOOK_MIN_RANGE_TILES - 0.05 or dist_t > HOOK_MAX_RANGE_TILES + 0.05:
		return false

	var land_tile: Vector2i = _find_swing_landing_tile(start_tile, ht)
	if land_tile == Vector2i(-1, -1):
		return false
	var land_wpos: Vector2 = _grid_to_world(land_tile)
	var start_y3: float = _elev_to_y(_get_elev(start_tile))
	var end_y3: float = _elev_to_y(_get_elev(land_tile))
	var dir2: Vector2 = (land_wpos - start_wpos).normalized() if land_wpos.distance_squared_to(start_wpos) > 0.01 else Vector2.RIGHT

	hk["riding"] = true
	hk["swing_dir_xz"] = Vector3(dir2.x, 0.0, dir2.y)
	hk["swing_angle"] = -0.32
	hk["swing_vel"] = 0.0
	hk["rider_3d"] = Vector3(start_wpos.x * SCALE_2D_TO_3D, start_y3 + SWING_ARC_BASE_Y_3D, start_wpos.y * SCALE_2D_TO_3D)

	var is_player: bool = _is_player_ent(actor)
	_swing_state = {
		"hook_idx": hook_idx,
		"actor": actor,
		"actor_uid": _ent_uid(actor),
		"is_player": is_player,
		"hook_tile": ht,
		"start_tile": start_tile,
		"land_tile": land_tile,
		"start_wpos": start_wpos,
		"land_wpos": land_wpos,
		"start_y3": start_y3,
		"end_y3": end_y3,
		"dir2": dir2,
		"t": 0.0,
		"dur": SWING_DURATION_SEC,
	}

	actor["platform_id"] = ""
	actor["platform_jump_active"] = true
	actor["platform_jump_y3"] = start_y3
	actor["platform_base_y3"] = start_y3
	actor["height_z"] = SWING_ARC_BASE_Y_3D

	var rt: Variant = _get_realtime()
	if is_player and rt != null and (rt as Object).has_method("on_zipline_ride_started"):
		(rt as Object).call("on_zipline_ride_started", SWING_DURATION_SEC)
	if m.has_method("play_entity_foundry_action"):
		m.call("play_entity_foundry_action", actor, "Zipline_Hang", 0.06, SWING_DURATION_SEC)

	_play_cue_at("crane_hook_latch", hw, {"spatial": true, "force": is_player})
	_play_cue_at("crane_swing_arc", hw, {"spatial": false, "force": is_player})
	if is_player:
		_mark_player_acted(land_tile, 2)
	return true


func _step_crane_swing(dt: float) -> void:
	var hi: int = int(_swing_state.get("hook_idx", -1))
	var actor: Dictionary = _swing_state.get("actor", {}) as Dictionary
	if actor.is_empty() or int(actor.get("hp", 0)) <= 0:
		_abort_crane_swing_safely()
		return

	var dur: float = maxf(0.05, float(_swing_state.get("dur", SWING_DURATION_SEC)))
	var t_now: float = float(_swing_state.get("t", 0.0)) + dt
	_swing_state["t"] = t_now
	var u: float = clampf(t_now / dur, 0.0, 1.0)
	var s: float = u * u * (3.0 - 2.0 * u)

	var start_w: Vector2 = _swing_state["start_wpos"] as Vector2
	var land_w: Vector2 = _swing_state["land_wpos"] as Vector2
	var start_y3: float = float(_swing_state["start_y3"])
	var end_y3: float = float(_swing_state["end_y3"])
	var dir2: Vector2 = _swing_state["dir2"] as Vector2
	var is_player: bool = bool(_swing_state.get("is_player", false))

	var cur_w: Vector2 = start_w.lerp(land_w, s)
	var cur_tile: Vector2i = _world_to_grid(cur_w)
	var base_y3: float = lerpf(start_y3, end_y3, s)
	var arc_y: float = SWING_ARC_BASE_Y_3D - sin(u * PI) * SWING_ARC_DIP_Y_3D
	var over_chasm: bool = _is_chasm(cur_tile)
	var floor_y: float = base_y3 if over_chasm else _elev_to_y(_get_elev(cur_tile))
	var hz: float = maxf(0.0, (base_y3 + arc_y) - floor_y)
	var feet_y3: float = floor_y + hz

	actor["wpos"] = cur_w
	actor["pos"] = cur_tile
	actor["vel"] = (land_w - start_w) / dur
	actor["platform_id"] = ""
	actor["platform_jump_active"] = true
	actor["platform_jump_y3"] = base_y3
	actor["platform_base_y3"] = base_y3
	actor["height_z"] = hz

	var rt: Variant = _get_realtime()
	if is_player and rt != null and (rt is Object):
		var rt_obj: Object = rt as Object
		if "player_arc_height_z" in rt_obj:
			rt_obj.set("player_arc_height_z", maxf(0.18, hz))
		if "player_arc_vel_z" in rt_obj:
			rt_obj.set("player_arc_vel_z", 0.0)
		if rt_obj.has_method("_sync_entity_visual"):
			rt_obj.call("_sync_entity_visual", actor, 1.0)

	var rig: Node = _get_entity_rig3d(actor)
	if rig != null and rig.has_method("face_vector") and dir2.length_squared() > 0.01:
		rig.call("face_vector", dir2)

	if hi >= 0 and hi < _hooks.size():
		var hk: Dictionary = _hooks[hi]
		hk["riding"] = true
		hk["swing_dir_xz"] = Vector3(dir2.x, 0.0, dir2.y)
		hk["swing_angle"] = lerpf(-0.32, 0.32, s)
		# Pass actor feet world Y; FoundryThralls3D adds RIDER_GRIP_HEIGHT once.
		hk["rider_3d"] = Vector3(cur_w.x * SCALE_2D_TO_3D, feet_y3, cur_w.y * SCALE_2D_TO_3D)

	if u >= 1.0:
		_finish_crane_swing()


func _finish_crane_swing() -> void:
	var hi: int = int(_swing_state.get("hook_idx", -1))
	var actor: Dictionary = _swing_state.get("actor", {}) as Dictionary
	var land_tile: Vector2i = _swing_state["land_tile"] as Vector2i
	var land_w: Vector2 = _swing_state["land_wpos"] as Vector2
	var end_y3: float = float(_swing_state["end_y3"])
	var dir2: Vector2 = _swing_state["dir2"] as Vector2
	var is_player: bool = bool(_swing_state.get("is_player", false))
	_swing_state.clear()

	if hi >= 0 and hi < _hooks.size():
		var hk: Dictionary = _hooks[hi]
		hk["riding"] = false
		hk["cd"] = HOOK_COOLDOWN_SEC
		hk["rider_3d"] = Vector3.ZERO
		hk["swing_vel"] = 1.2

	if not actor.is_empty():
		actor["pos"] = land_tile
		actor["wpos"] = land_w
		actor["vel"] = Vector2.ZERO
		actor["platform_jump_active"] = false
		actor["platform_base_y3"] = end_y3
		actor["height_z"] = 0.0
		actor["last_solid_tile"] = land_tile
		actor["_last_solid_tile"] = land_tile
		actor["last_solid_wpos"] = land_w

		var rt: Variant = _get_realtime()
		if is_player and rt != null and (rt is Object):
			var rt_obj: Object = rt as Object
			for k_zero: String in ["player_arc_height_z", "player_arc_vel_z", "_zipline_anim_t"]:
				if k_zero in rt_obj:
					rt_obj.set(k_zero, 0.0)
			for k_false: String in ["jump_active", "_zipline_anim_active"]:
				if k_false in rt_obj:
					rt_obj.set(k_false, false)
			if "jump_last_safe_tile" in rt_obj:
				rt_obj.set("jump_last_safe_tile", land_tile)
			if "jump_last_safe_pos" in rt_obj:
				rt_obj.set("jump_last_safe_pos", land_w)
			if rt_obj.has_method("_sync_entity_visual"):
				rt_obj.call("_sync_entity_visual", actor, 1.0)

		if m.has_method("clear_entity_foundry_action"):
			m.call("clear_entity_foundry_action", actor)
		var rig: Node = _get_entity_rig3d(actor)
		if rig != null and rig.has_method("play_land"):
			rig.call("play_land", 0.95)

	# CRANE DROP SLAM! radial 4 dmg + knockback within 2.0 t
	var fallback_dir_i: Vector2i = _cardinal_dir(Vector2i(int(round(dir2.x)), int(round(dir2.y))))
	if fallback_dir_i == Vector2i.ZERO:
		fallback_dir_i = Vector2i(1, 0)
	var ents_copy: Array = _get_entities().duplicate()
	var slam_rad_px: float = SWING_SLAM_RADIUS_TILES * TILE_SIZE + 8.0
	for e_v in ents_copy:
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v as Dictionary
		if str(e.get("kind", "")) != "MONSTER" or int(e.get("hp", 0)) <= 0 or bool(e.get("dead_handled", false)):
			continue
		var ep: Vector2i = _as_vec2i(e.get("pos", Vector2i(-99, -99)))
		var ew: Vector2 = _ent_wpos(e)
		if ew.distance_to(land_w) > slam_rad_px:
			continue
		_damage_entity(e, SWING_SLAM_DMG, Color("#fde047"), "-%d" % SWING_SLAM_DMG, true)
		if int(e.get("hp", 0)) > 0 and not is_entity_slag_rooted(e):
			var kb_dir: Vector2i = _cardinal_dir(ep - land_tile)
			if kb_dir == Vector2i.ZERO:
				kb_dir = fallback_dir_i
			_push_entity(e, kb_dir, 290.0, 2, 3)

	var land3: Vector3 = _tile_to_3d(land_tile, 0.25)
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null:
		if vfx_n.has_method("spawn_bell_ring"):
			vfx_n.call("spawn_bell_ring", land3, Color(1.0, 0.86, 0.42, 0.90))
		if vfx_n.has_method("spawn_spark_burst"):
			vfx_n.call("spawn_spark_burst", land3 + Vector3(0.0, 0.15, 0.0), Vector3.UP, 20, Color(1.0, 0.78, 0.30))
	var d3: Node3D = _get_diorama()
	if d3 != null and d3.has_method("spawn_shockwave_3d"):
		d3.call("spawn_shockwave_3d", land_tile, 120.0, Color(1.0, 0.82, 0.38))

	_play_cue_at("crane_drop_slam", land_w, {"spatial": true, "force": is_player, "elev_delta": _elev_delta_from_player(land_tile)})
	_trigger_hitstop(SWING_SLAM_HITSTOP_SEC)
	_add_camera_nudge(dir2, 5.5)
	_register_combo("CRANE DROP SLAM!")
	_spawn_popup(land_tile, "CRANE DROP SLAM!", Color("#fde047"))
	notify_combat_noise(land_tile, 9.0)


func _abort_crane_swing_safely() -> void:
	if _swing_state.is_empty():
		return
	var hi: int = int(_swing_state.get("hook_idx", -1))
	var actor: Dictionary = _swing_state.get("actor", {}) as Dictionary
	var safe_t: Vector2i = _as_vec2i(_swing_state.get("start_tile", Vector2i(-1, -1)))
	var is_player: bool = bool(_swing_state.get("is_player", false))
	_swing_state.clear()

	if hi >= 0 and hi < _hooks.size():
		_hooks[hi]["riding"] = false
		_hooks[hi]["rider_3d"] = Vector3.ZERO
		_hooks[hi]["cd"] = HOOK_COOLDOWN_SEC

	if not actor.is_empty():
		var cur_t: Vector2i = _as_vec2i(actor.get("pos", safe_t))
		var land_t: Vector2i = cur_t if _is_solid_floor_tile(cur_t) else (safe_t if _is_solid_floor_tile(safe_t) else _find_nearest_solid_floor(cur_t, 6))
		if land_t != Vector2i(-1, -1):
			actor["pos"] = land_t
			actor["wpos"] = _grid_to_world(land_t)
		actor["vel"] = Vector2.ZERO
		actor["platform_jump_active"] = false
		actor["height_z"] = 0.0
		var rt: Variant = _get_realtime()
		if is_player and rt != null and (rt is Object):
			var rt_obj: Object = rt as Object
			if "player_arc_height_z" in rt_obj:
				rt_obj.set("player_arc_height_z", 0.0)
			if "jump_active" in rt_obj:
				rt_obj.set("jump_active", false)
			if "_zipline_anim_active" in rt_obj:
				rt_obj.set("_zipline_anim_active", false)
		if m.has_method("clear_entity_foundry_action"):
			m.call("clear_entity_foundry_action", actor)


func _find_swing_landing_tile(actor_tile: Vector2i, hook_tile: Vector2i) -> Vector2i:
	var raw_d := Vector2(float(hook_tile.x - actor_tile.x), float(hook_tile.y - actor_tile.y))
	if raw_d.length_squared() < 0.01:
		return Vector2i(-1, -1)
	var base_dir: Vector2 = raw_d.normalized()
	var angles: Array[float] = [0.0, deg_to_rad(22.5), deg_to_rad(-22.5), deg_to_rad(45.0), deg_to_rad(-45.0)]
	var dists: Array[int] = [4, 5, 6, 3, 7]
	var hazard_fallback: Vector2i = Vector2i(-1, -1)

	for dist_i: int in dists:
		for ang: float in angles:
			var dvec: Vector2 = base_dir.rotated(ang)
			var cand := Vector2i(
				hook_tile.x + int(round(dvec.x * float(dist_i))),
				hook_tile.y + int(round(dvec.y * float(dist_i)))
			)
			if not _is_solid_floor_tile(cand):
				continue
			if _is_tile_blocked_by_obstacle(cand):
				continue
			if _is_hot_casting_bed_tile(cand):
				if hazard_fallback == Vector2i(-1, -1):
					hazard_fallback = cand
				continue
			return cand
	return hazard_fallback


func _get_hook_live_tile(hk: Dictionary) -> Vector2i:
	if str(hk.get("source", "")) == "chandelier":
		var ci: int = int(hk.get("chand_idx", -1))
		var raw_ch: Variant = m.get("chandeliers")
		if raw_ch is Array and ci >= 0 and ci < (raw_ch as Array).size():
			var ch_v: Variant = (raw_ch as Array)[ci]
			if ch_v is Dictionary:
				return _as_vec2i((ch_v as Dictionary).get("pos", hk["tile"]))
	return hk["tile"] as Vector2i


func _count_hooks_by_source(src: String) -> int:
	var c: int = 0
	for hk: Dictionary in _hooks:
		if str(hk.get("source", "")) == src:
			c += 1
	return c


# ==============================================================================
# Feature 2: Collapsible Furnace Bridge
# ==============================================================================

func _damage_bridge_span(span_idx: int, dmg: int, impact_tile: Vector2i, _reason: String) -> void:
	if span_idx < 0 or span_idx >= _bridges.size() or dmg <= 0:
		return
	var br: Dictionary = _bridges[span_idx]
	if str(br.get("state", "INTACT")) != "INTACT":
		return

	var new_hp: int = maxi(0, int(br.get("hp", BRIDGE_MAX_HP)) - dmg)
	br["hp"] = new_hp
	var imp_w: Vector2 = _grid_to_world(impact_tile)
	var imp3: Vector3 = _tile_to_3d(impact_tile, 0.35)

	if new_hp > 0:
		_play_sfx_at("wood_crack", imp_w, -5.0)
		if m.has_method("_spawn_wood_splinters"):
			m.call("_spawn_wood_splinters", impact_tile)
		_spawn_popup(impact_tile, "BRIDGE CRACKED! (%d/%d)" % [new_hp, int(br["max_hp"])], Color("#fbbf24"))
		return

	# hp <= 0 -> 0.55 s groaning wobble + "JUMP!" telegraph
	br["state"] = "WOBBLING"
	br["wobble_t"] = 0.0
	br["wobble_01"] = 0.0
	br["impact_tile"] = impact_tile

	_play_sfx_at("rope_snap", imp_w, -4.0)
	_play_cue_at("bridge_groan_telegraph", imp_w, {"spatial": true, "force": true, "elev_delta": _elev_delta_from_player(impact_tile)})
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("spawn_spark_burst"):
		vfx_n.call("spawn_spark_burst", imp3, Vector3.UP, 14, Color(1.0, 0.78, 0.32))
	_trigger_chain_sway(imp3, 0.70)

	# Telegraph "JUMP!" if player is currently on the span
	var pe: Dictionary = _get_player_ent()
	if not pe.is_empty() and int(pe.get("hp", 0)) > 0 and not is_crane_swing_active(pe):
		var pp: Vector2i = _as_vec2i(pe.get("pos", Vector2i(-99, -99)))
		var on_span: bool = false
		for bt: Vector2i in br["tiles"] as Array[Vector2i]:
			if bt == pp:
				on_span = true
				break
		if on_span:
			var ui_n: Control = _get_wow_ui()
			if ui_n != null and ui_n.has_method("show_bark"):
				ui_n.call("show_bark", _ent_uid(pe), "JUMP!", _ent_wpos(pe), _ent_pos3(pe, 2.2), "hero", 1.2, pe)

	# Nearby thrall bark
	var near_th: Dictionary = _find_nearest_thrall(impact_tile, 20.0)
	if not near_th.is_empty():
		_try_thrall_bark(near_th, "The bridge! It's going!")
	notify_combat_noise(impact_tile, 10.0, "The bridge! It's going!")


func _step_bridges(dt: float) -> void:
	var d3: Node3D = _get_diorama()
	var wb_d: Dictionary = _get_dict("wooden_bridges")

	for br: Dictionary in _bridges:
		var bst: String = str(br.get("state", "INTACT"))
		if bst == "INTACT":
			# Sync if an external call already collapsed every tile in this span
			var any_left: bool = false
			for bt: Vector2i in br["tiles"] as Array[Vector2i]:
				if wb_d.has(bt):
					any_left = true
					break
			if not any_left and not (br["tiles"] as Array[Vector2i]).is_empty() and _sim_time > 0.1:
				var all_chasm: bool = true
				for bt2: Vector2i in br["tiles"] as Array[Vector2i]:
					if not _is_chasm(bt2):
						all_chasm = false
						break
				if all_chasm:
					br["state"] = "COLLAPSED"
					br["snapped_tiles"] = (br["tiles"] as Array[Vector2i]).duplicate()
			continue

		if bst == "WOBBLING":
			var wt: float = float(br.get("wobble_t", 0.0)) + dt
			br["wobble_t"] = wt
			var w01: float = clampf(wt / BRIDGE_WOBBLE_SEC, 0.0, 1.0)
			br["wobble_01"] = w01
			if d3 != null and d3.has_method("set_bridge_tile_wobble"):
				for bt: Vector2i in br["tiles"] as Array[Vector2i]:
					d3.call("set_bridge_tile_wobble", bt, w01)
			if wt >= BRIDGE_WOBBLE_SEC:
				br["state"] = "COLLAPSING"
				var imp_t: Vector2i = br["impact_tile"] as Vector2i
				var ordered: Array[Vector2i] = (br["tiles"] as Array[Vector2i]).duplicate()
				ordered.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
					var da: int = absi(a.x - imp_t.x) + absi(a.y - imp_t.y)
					var db: int = absi(b.x - imp_t.x) + absi(b.y - imp_t.y)
					if da != db:
						return da < db
					return _cmp_vec2i_yx(a, b)
				)
				br["snap_queue"] = ordered
				br["snap_timer"] = 0.0

				var imp_w: Vector2 = _grid_to_world(imp_t)
				_play_sfx_at("wood_collapse", imp_w, -4.0)
				_play_sfx_at("pillar_crumble", imp_w, -5.0)
				_register_combo("BRIDGE COLLAPSED!")
				_spawn_popup(imp_t, "BRIDGE COLLAPSED!", Color("#fde047"))
				_trigger_hitstop(BRIDGE_COLLAPSE_HITSTOP_SEC)
				_add_camera_nudge(Vector2(0.0, 1.0), 7.0)
				_add_shake(7.0)
				if d3 != null and d3.has_method("spawn_shockwave_3d"):
					d3.call("spawn_shockwave_3d", imp_t, 150.0, Color(0.86, 0.62, 0.34))
			continue

		if bst == "COLLAPSING":
			var sq: Array[Vector2i] = br["snap_queue"] as Array[Vector2i]
			var stmr: float = float(br.get("snap_timer", 0.0)) - dt
			while stmr <= 0.0 and not sq.is_empty():
				var bp: Vector2i = sq.pop_front()
				_snap_bridge_tile(br, bp)
				stmr += BRIDGE_SNAP_STAGGER_SEC
			br["snap_timer"] = stmr
			if d3 != null and d3.has_method("set_bridge_tile_wobble"):
				for rem_t: Vector2i in sq:
					d3.call("set_bridge_tile_wobble", rem_t, 1.0)
			if sq.is_empty():
				br["state"] = "COLLAPSED"
				if m.has_method("mark_fluid_geom_dirty"):
					m.call("mark_fluid_geom_dirty")
				if m.has_method("mark_nav_dirty"):
					m.call("mark_nav_dirty")
				if m.has_method("mark_fov_dirty"):
					m.call("mark_fov_dirty")
				if m.has_method("queue_noise_alert"):
					m.call("queue_noise_alert", br["mid_tile"] as Vector2i, 9.5)


func _snap_bridge_tile(br: Dictionary, bp: Vector2i) -> void:
	var snapped: Array[Vector2i] = br["snapped_tiles"] as Array[Vector2i]
	if snapped.has(bp):
		return
	snapped.append(bp)

	var wb_d: Dictionary = _get_dict("wooden_bridges")
	if wb_d.has(bp):
		var b_v: Variant = wb_d[bp]
		if b_v is Dictionary:
			var b_info: Dictionary = b_v as Dictionary
			b_info["collapsed"] = true
			var raw_n: Variant = b_info.get("node")
			if is_instance_valid(raw_n) and raw_n is Node:
				(raw_n as Node).queue_free()
			b_info["node"] = null
		wb_d.erase(bp)

	if m.has_method("_clear_surface_at"):
		m.call("_clear_surface_at", bp)
	else:
		_get_dict("surfaces").erase(bp)

	var chasms_d: Dictionary = _get_dict("chasms")
	var elev_d: Dictionary = _get_dict("elevation")
	var prev_elev: int = int(br.get("base_elev", int(elev_d.get(bp, 1))))
	chasms_d[bp] = true
	elev_d[bp] = 0

	# 2D chasm sprite matching ArchitectureSystem.collapse_wooden_bridge
	var raw_sl: Variant = m.get("surface_layer")
	var surf_nodes: Dictionary = _get_dict("surface_nodes")
	var art_obj: Variant = m.get("art")
	if is_instance_valid(raw_sl) and raw_sl is Node and not surf_nodes.has(bp) and art_obj != null:
		var ch_tex: Variant = art_obj.get("chasm_tex")
		if ch_tex is Texture2D:
			var ch_spr := Sprite2D.new()
			ch_spr.texture = ch_tex as Texture2D
			ch_spr.scale = Vector2(0.5, 0.5)
			ch_spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			var ch_mat: Variant = m.get("chasm_mat")
			if ch_mat != null and m.has_method("get_chasm_rim_material"):
				var rim_m: Variant = m.call("get_chasm_rim_material", bp)
				if rim_m is Material:
					ch_spr.material = rim_m as Material
			ch_spr.position = _grid_to_world(bp)
			(raw_sl as Node).add_child(ch_spr)
			surf_nodes[bp] = ch_spr

	if m.has_method("_spawn_wood_splinters"):
		m.call("_spawn_wood_splinters", bp)

	var d3: Node3D = _get_diorama()
	if d3 != null and d3.has_method("hide_bridge_tile"):
		d3.call("hide_bridge_tile", bp)

	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("spawn_spark_burst"):
		var bp3 := Vector3((float(bp.x) + 0.5) * TILE_3D, _elev_to_y(prev_elev) + 0.15, (float(bp.y) + 0.5) * TILE_3D)
		vfx_n.call("spawn_spark_burst", bp3, Vector3(0.0, 0.6, 0.0), 8, Color(0.82, 0.62, 0.36))

	if snapped.size() > 1:
		_play_cue_at("bridge_plank_snap", _grid_to_world(bp), {"spatial": true, "pitch_mult": 0.92 + float(snapped.size()) * 0.04, "elev_delta": _elev_delta_from_player(bp)})

	# Dump standing entities on bp
	var candidates: Array = _get_entities().duplicate()
	var pe: Dictionary = _get_player_ent()
	if not pe.is_empty() and not candidates.has(pe):
		candidates.append(pe)

	var wow_v: Variant = m.get("wow")
	var rt: Variant = _get_realtime()
	for e_v in candidates:
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v as Dictionary
		if int(e.get("hp", 0)) <= 0 or bool(e.get("dead_handled", false)) or bool(e.get("_living_bridge_plunged", false)):
			continue
		var ep: Vector2i = _as_vec2i(e.get("pos", Vector2i(-99, -99)))
		var sz_t: int = maxi(1, int(e.get("size_tiles", 1)))
		if not (bp.x >= ep.x and bp.x < ep.x + sz_t and bp.y >= ep.y and bp.y < ep.y + sz_t):
			continue
		var ek: String = str(e.get("kind", ""))
		if ek == "PLAYER" or _is_player_ent(e):
			if is_crane_swing_active(e):
				continue
			if rt != null and (rt is Object):
				var rt_obj: Object = rt as Object
				if rt_obj.has_method("is_player_airborne") and bool(rt_obj.call("is_player_airborne")):
					continue
				if rt_obj.has_method("is_player_invulnerable") and bool(rt_obj.call("is_player_invulnerable")):
					continue
			# Scramble-rescue onto nearest safe solid floor tile matching ArchitectureSystem
			var safe_p: Vector2i = _find_nearest_solid_nonbridge_floor(bp, 6)
			if safe_p != Vector2i(-1, -1):
				e["pos"] = safe_p
				e["wpos"] = _grid_to_world(safe_p)
				e["vel"] = Vector2.ZERO
				if rt != null and (rt is Object) and (rt as Object).has_method("_sync_entity_visual"):
					(rt as Object).call("_sync_entity_visual", e, 1.0)
			if m.has_method("_damage_player_hazard"):
				m.call("_damage_player_hazard", 5, Color("#fb923c"), "SCRAMBLED CLEAR -%d!")
			else:
				e["hp"] = maxi(0, int(e.get("hp", 0)) - 5)
		elif ek == "MONSTER":
			if float(e.get("height_z", 0.0)) > 0.25:
				continue
			e["_living_bridge_plunged"] = true
			if wow_v != null and (wow_v is Object) and is_instance_valid(wow_v) and (wow_v as Object).has_method("on_chasm_drop"):
				var raw_ls: Variant = e.get("_last_solid_tile", e.get("last_solid_tile", bp))
				var ls_t: Vector2i = (raw_ls as Vector2i) if (raw_ls is Vector2i) else bp
				(wow_v as Object).call("on_chasm_drop", e, bp, ls_t)
			_register_combo("BRIDGE PLUNGE")
			if rt != null and (rt is Object) and (rt as Object).has_method("refund_focus"):
				(rt as Object).call("refund_focus", 22.0)
			_damage_entity(e, 999, Color("#c084fc"), "BRIDGE PLUNGE!", true)
			if m.has_method("complete_accident_challenge"):
				m.call("complete_accident_challenge", "bridge_kill")
		else:
			e["_living_bridge_plunged"] = true
			if wow_v != null and (wow_v is Object) and is_instance_valid(wow_v) and (wow_v as Object).has_method("on_chasm_drop"):
				(wow_v as Object).call("on_chasm_drop", e, bp, bp)
			_damage_entity(e, 999, Color("#c084fc"), "PLUNGED!", true)


# ==============================================================================
# Feature 3: Controlled Molten Metal Pour
# ==============================================================================

func _trigger_pour(valve_idx: int) -> bool:
	if valve_idx < 0 or valve_idx >= _pour_valves.size():
		return false
	var pv: Dictionary = _pour_valves[valve_idx]
	if not bool(pv.get("active", false)) or bool(pv.get("pouring", false)):
		return false
	if int(pv.get("pours_left", 0)) <= 0 or float(pv.get("cd", 0.0)) > 0.0:
		return false

	# Resolve live chandelier tile
	var ci: int = int(pv.get("chand_idx", -1))
	var cp: Vector2i = pv["chand_tile"] as Vector2i
	var raw_ch: Variant = m.get("chandeliers")
	if raw_ch is Array and ci >= 0 and ci < (raw_ch as Array).size() and (raw_ch as Array)[ci] is Dictionary:
		var ch: Dictionary = (raw_ch as Array)[ci] as Dictionary
		if bool(ch.get("dropped", false)):
			pv["active"] = false
			return false
		cp = _as_vec2i(ch.get("pos", cp))
		pv["chand_tile"] = cp

	pv["pours_left"] = int(pv["pours_left"]) - 1
	pv["pouring"] = true

	var vt: Vector2i = pv["tile"] as Vector2i
	var to_ladle: Vector2i = _cardinal_dir(cp - vt)
	if to_ladle == Vector2i.ZERO:
		to_ladle = Vector2i(1, 0)
	var perp := Vector2i(-to_ladle.y, to_ladle.x)
	var strip: Array[Vector2i] = []
	for cand: Vector2i in [cp, cp + perp, cp - perp]:
		if _is_in_bounds(cand) and not _is_wall(cand) and not _is_closed_door(cand):
			strip.append(cand)
	if strip.size() < 3:
		for cand2: Vector2i in [cp + to_ladle, cp - to_ladle]:
			if strip.size() >= 3:
				break
			if _is_in_bounds(cand2) and not _is_wall(cand2) and not _is_closed_door(cand2) and not strip.has(cand2):
				strip.append(cand2)
	if strip.is_empty():
		strip.append(cp)

	var pour_slot: String = "_molten_pour_%d" % _pour_audio_seq
	_pour_audio_seq += 1
	_active_pours.append({
		"valve_idx": valve_idx,
		"chand_idx": ci,
		"chand_id": str(pv["chand_id"]),
		"center_tile": cp,
		"strip_tiles": strip,
		"phase": "TELEGRAPH",
		"t": 0.0,
		"hit_ids": {},
		"loop_slot": pour_slot,
	})

	var vw: Vector2 = pv["world_2d"] as Vector2
	_play_sfx_at("machinery_latch", vw, -4.5)
	_play_sfx_at("brass_clutch", vw, -5.0)
	_play_cue_at("pour_valve_telegraph", _grid_to_world(cp), {"spatial": true, "force": true, "elev_delta": _elev_delta_from_player(cp)})
	_mark_player_acted(cp, 2)
	notify_combat_noise(cp, 9.0)
	return true


func _step_pours(dt: float) -> void:
	for pv: Dictionary in _pour_valves:
		var cd_v: float = float(pv.get("cd", 0.0))
		if cd_v > 0.0 and not bool(pv.get("pouring", false)):
			pv["cd"] = maxf(0.0, cd_v - dt)

	var d3: Node3D = _get_diorama()
	var vfx_n: Node3D = _get_wow_vfx()

	for pi in range(_active_pours.size() - 1, -1, -1):
		var pr: Dictionary = _active_pours[pi]
		var phase: String = str(pr["phase"])
		var t_now: float = float(pr["t"]) + dt
		pr["t"] = t_now
		var cp: Vector2i = pr["center_tile"] as Vector2i
		var cw: Vector2 = _grid_to_world(cp)

		var p_slot: String = str(pr.get("loop_slot", "_molten_pour_%d" % pi))
		if phase == "TELEGRAPH":
			if t_now >= POUR_TELEGRAPH_SEC:
				pr["phase"] = "POURING"
				pr["t"] = 0.0
				if d3 != null and d3.has_method("trigger_ladle_tilt"):
					d3.call("trigger_ladle_tilt", int(pr["chand_idx"]), POUR_DURATION_SEC)
				_play_sfx_at("bellows_overstoke", cw, -4.0)
				_play_sfx_at("acid_sizzle", cw, -5.0)
				_play_sfx_at("steam_l", cw, -5.5)
				var sfx_ps: Node = _get_sfx()
				if sfx_ps != null and sfx_ps.has_method("upsert_loop"):
					sfx_ps.call("upsert_loop", p_slot, "loop_molten_pour", cw, -9.5, 1.0, true, "World_SFX")
					_active_pour_loops[p_slot] = true
				_spawn_pour_casting_beds(pr["strip_tiles"] as Array[Vector2i])
				_trigger_chain_sway(_tile_to_3d(cp, 1.5), 0.65)
				_add_shake(4.2)
			continue

		# POURING phase: keep spatial molten-pour loop alive and hit each enemy in strip once per pour
		var sfx_pr: Node = _get_sfx()
		if sfx_pr != null and sfx_pr.has_method("upsert_loop"):
			sfx_pr.call("upsert_loop", p_slot, "loop_molten_pour", cw, -9.5, 1.0, true, "World_SFX")
			_active_pour_loops[p_slot] = true
		var strip: Array[Vector2i] = pr["strip_tiles"] as Array[Vector2i]
		var hit_ids: Dictionary = pr["hit_ids"] as Dictionary
		var ents_copy: Array = _get_entities().duplicate()
		for e_v in ents_copy:
			if not (e_v is Dictionary):
				continue
			var e: Dictionary = e_v as Dictionary
			if str(e.get("kind", "")) != "MONSTER" or int(e.get("hp", 0)) <= 0 or bool(e.get("dead_handled", false)):
				continue
			var uid: String = _ent_uid(e)
			if hit_ids.has(uid):
				continue
			if not _entity_in_tile_list(e, strip):
				continue
			hit_ids[uid] = true
			_apply_pour_hit(e, cw, vfx_n)

		if t_now >= POUR_DURATION_SEC:
			if sfx_pr != null and sfx_pr.has_method("stop_loop"):
				sfx_pr.call("stop_loop", p_slot, 0.16)
			_active_pour_loops.erase(p_slot)
			var vi: int = int(pr["valve_idx"])
			if vi >= 0 and vi < _pour_valves.size():
				_pour_valves[vi]["pouring"] = false
				_pour_valves[vi]["cd"] = POUR_COOLDOWN_SEC
			_active_pours.remove_at(pi)


func _spawn_pour_casting_beds(strip: Array[Vector2i]) -> void:
	var wow_v: Variant = m.get("wow")
	var has_wow_add: bool = wow_v != null and (wow_v is Object) and is_instance_valid(wow_v) and (wow_v as Object).has_method("add_temp_casting_bed")
	var hcb: Dictionary = _get_dict("hot_casting_beds")
	var qcb: Dictionary = _get_dict("quenched_casting_beds")
	var lmt: Dictionary = _get_dict("ladle_molten_timers")
	var d3: Node3D = _get_diorama()
	var vfx_n: Node3D = _get_wow_vfx()
	var surfaces_d: Dictionary = _get_dict("surfaces")
	var oil_sl: Dictionary = _get_dict("oil_slick")
	var oil_fl: Dictionary = _get_dict("oil_film")

	for st: Vector2i in strip:
		if not _is_solid_floor_tile(st):
			continue
		var cur_s: String = str(surfaces_d.get(st, ""))
		if cur_s == "OIL" or oil_sl.has(st) or oil_fl.has(st):
			if m.has_method("_ignite_connected_oil"):
				m.call("_ignite_connected_oil", st, 10)
		elif cur_s == "WET":
			if vfx_n != null and vfx_n.has_method("spawn_cloak_steam_puff"):
				vfx_n.call("spawn_cloak_steam_puff", _tile_to_3d(st, 0.45))

		_temp_casting_beds[st] = POUR_TEMP_BED_SEC
		if has_wow_add:
			(wow_v as Object).call("add_temp_casting_bed", st, POUR_TEMP_BED_SEC)
		else:
			qcb.erase(st)
			hcb[st] = true
			if not _is_permanent_casting_bed(st):
				lmt[st] = maxf(float(lmt.get(st, 0.0)), POUR_TEMP_BED_SEC)

		if d3 != null and d3.has_method("stamp_history_scorch"):
			d3.call("stamp_history_scorch", _grid_to_world(st), 0.72, 0.85, 0.90)


func _apply_pour_hit(e: Dictionary, center_w: Vector2, vfx_n: Node3D) -> void:
	var ep: Vector2i = _as_vec2i(e.get("pos", Vector2i.ZERO))
	var ew: Vector2 = _ent_wpos(e)
	var e3: Vector3 = _ent_pos3(e, 0.0)
	var uid: String = _ent_uid(e)

	# Apply BURNING status and brief cast_bed_cd so pour damage isn't doubled on the same tick
	e["burning_turns"] = maxi(int(e.get("burning_turns", 0)), 3)
	e["burning"] = true
	e["cast_bed_cd"] = maxf(float(e.get("cast_bed_cd", 0.0)), 0.72)
	if m.has_method("_play_fire_engulf_fx"):
		m.call("_play_fire_engulf_fx", e, 2)
	if _is_solid_floor_tile(ep):
		_set_surface_safe(ep, "BURNING")

	var vel_v: Variant = e.get("vel", Vector2.ZERO)
	var spd: float = (vel_v as Vector2).length() if (vel_v is Vector2) else 0.0
	var is_intercept: bool = (
		spd > POUR_INTERCEPT_VEL_PX
		or bool(e.get("charge_active", false))
		or bool(e.get("sliding", false))
		or bool(e.get("kicked_active", false))
		or float(e.get("dash_timer", 0.0)) > 0.0
	)

	if is_intercept:
		# 2x damage + 1.5 s slag-encased root + "CAST IN IRON!"
		_rooted_ents[uid] = POUR_ROOT_SEC
		_rooted_ent_refs[uid] = e
		e["vel"] = Vector2.ZERO
		e["charge_active"] = false
		e["kicked_active"] = false
		e["sliding"] = false
		e["slag_rooted"] = true
		e["slag_root_timer"] = POUR_ROOT_SEC

		_damage_entity(e, POUR_INTERCEPT_DMG, Color("#fde047"), "-%d" % POUR_INTERCEPT_DMG, true)
		_register_combo("CAST IN IRON!")
		_spawn_popup(ep, "CAST IN IRON!", Color("#fde047"))
		_trigger_hitstop(POUR_INTERCEPT_HITSTOP_SEC)
		var nudge_d: Vector2 = (ew - center_w).normalized() if ew.distance_squared_to(center_w) > 1.0 else Vector2(0.0, 1.0)
		_add_camera_nudge(nudge_d, 6.5)
		if vfx_n != null:
			if vfx_n.has_method("spawn_spark_burst"):
				vfx_n.call("spawn_spark_burst", e3 + Vector3(0.0, 0.85, 0.0), Vector3.UP, 24, Color(1.0, 0.72, 0.22))
			if vfx_n.has_method("spawn_bell_ring"):
				vfx_n.call("spawn_bell_ring", e3 + Vector3(0.0, 0.30, 0.0), Color(1.0, 0.52, 0.14, 0.92))
		_play_cue_at("slag_encase_lock", ew, {"spatial": true, "force": true, "elev_delta": _elev_delta_from_player(ep)})

		var kael: Dictionary = _find_living_overseer()
		if not kael.is_empty():
			var k_line: String = "Argh! My own iron—!" if _is_overseer_ent(e) else "Fool! Cast in my own slag!"
			var ui_n: Control = _get_wow_ui()
			if ui_n != null and ui_n.has_method("show_bark"):
				ui_n.call("show_bark", _ent_uid(kael), k_line, _ent_wpos(kael), _ent_pos3(kael, 3.55), "kael", 2.4, kael)
	else:
		_damage_entity(e, POUR_BASE_DMG, Color("#fb923c"), "-%d" % POUR_BASE_DMG, false)
		_spawn_popup(ep, "MOLTEN POUR! -%d" % POUR_BASE_DMG, Color("#fb923c"))
		if vfx_n != null and vfx_n.has_method("spawn_spark_burst"):
			vfx_n.call("spawn_spark_burst", e3 + Vector3(0.0, 0.80, 0.0), Vector3.UP, 14, Color(1.0, 0.58, 0.16))


func _step_temp_casting_beds(dt: float) -> void:
	if _temp_casting_beds.is_empty():
		return
	var hcb: Dictionary = _get_dict("hot_casting_beds")
	var qcb: Dictionary = _get_dict("quenched_casting_beds")
	var lmt: Dictionary = _get_dict("ladle_molten_timers")
	var expired: Array[Vector2i] = []
	for tk_v in _temp_casting_beds.keys():
		var tp: Vector2i = tk_v as Vector2i
		var rem: float = float(_temp_casting_beds[tp]) - dt
		if rem <= 0.0:
			expired.append(tp)
		else:
			_temp_casting_beds[tp] = rem
	for tp_e: Vector2i in expired:
		_temp_casting_beds.erase(tp_e)
		var ext_rem: float = float(lmt.get(tp_e, 0.0))
		if ext_rem <= 0.0 and not _is_permanent_casting_bed(tp_e):
			hcb.erase(tp_e)
			qcb.erase(tp_e)


func _step_rooted_entities(dt: float) -> void:
	if _rooted_ents.is_empty():
		return
	var expired: Array[String] = []
	for uid_v in _rooted_ents.keys():
		var uid: String = str(uid_v)
		var rem: float = float(_rooted_ents[uid]) - dt
		var e_ref: Dictionary = (_rooted_ent_refs.get(uid, {}) as Dictionary)
		var dead: bool = e_ref.is_empty() or int(e_ref.get("hp", 0)) <= 0 or bool(e_ref.get("dead_handled", false))
		if rem <= 0.0 or dead:
			expired.append(uid)
			if not e_ref.is_empty():
				e_ref["slag_rooted"] = false
				e_ref["slag_root_timer"] = 0.0
		else:
			_rooted_ents[uid] = rem
			e_ref["vel"] = Vector2.ZERO
			e_ref["charge_active"] = false
			e_ref["slag_rooted"] = true
			e_ref["slag_root_timer"] = rem
	for uid_e: String in expired:
		_rooted_ents.erase(uid_e)
		_rooted_ent_refs.erase(uid_e)


# ==============================================================================
# Feature 4: Neutral Pressed Forge-Hands / Iron-Thralls & Stockades
# ==============================================================================

func get_stockade_colliders() -> Array:
	var out: Array = []
	if _stockades.is_empty():
		return out
	for st: Dictionary in _stockades:
		if not bool(st.get("active", false)):
			continue
		var st_tile: Vector2i = st["tile"] as Vector2i
		out.append({
			"wpos": _grid_to_world(st_tile),
			"radius": 18.0,
			"tile": st_tile,
		})
	return out


func _free_stockade(stockade_idx: int) -> bool:
	if stockade_idx < 0 or stockade_idx >= _stockades.size():
		return false
	var st: Dictionary = _stockades[stockade_idx]
	if not bool(st.get("active", false)) or bool(st.get("freed", false)):
		return false

	st["freed"] = true
	var st_tile: Vector2i = st["tile"] as Vector2i
	var st_w: Vector2 = st["world_2d"] as Vector2
	var st_3: Vector3 = st["world_3d"] as Vector3

	_play_cue_at("stockade_chain_snap", st_w, {"spatial": true, "force": true, "elev_delta": _elev_delta_from_player(st_tile)})
	_play_cue_at("thrall_relief", st_w, {"spatial": true, "elev_delta": _elev_delta_from_player(st_tile)})
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("spawn_spark_burst"):
		vfx_n.call("spawn_spark_burst", st_3 + Vector3(0.0, 0.9, 0.0), Vector3.UP, 18, Color(1.0, 0.86, 0.40))

	var ti: int = int(st.get("thrall_idx", -1))
	if ti >= 0 and ti < _thralls.size():
		var th: Dictionary = _thralls[ti]
		th["shackled"] = false
		th["role"] = WORKER_ROLES[ti % WORKER_ROLES.size()]
		th["returning"] = false
		var elev_f: int = int(th.get("elev", _get_elev(st_tile)))
		var yaw_st: float = float(st.get("yaw", th.get("yaw", 0.0)))
		var aside_w: Vector2 = _compute_freed_step_aside_wpos(st_tile, st_w, yaw_st, elev_f)
		th["wpos"] = aside_w
		th["work_wpos"] = aside_w
		if _kael_slain or _act == ActState.ACT_3_UNSEALED:
			th["state"] = "CHEER"
			th["crouched"] = false
			th["yaw"] = _yaw_toward_tile(_world_to_grid(aside_w), _as_vec2i(m.get("stairs_pos"), st_tile))
		else:
			th["state"] = "FLEE"
			th["crouched"] = false
			th["cower_timer"] = THRALL_COWER_HOLD_SEC
			var cur_t: Vector2i = _world_to_grid(aside_w)
			th["path"] = _compute_thrall_path(cur_t, th["safe_corner"] as Vector2i, elev_f)
			th["path_idx"] = 0
		var freed_line: String = THRALL_FREED_LINES[stockade_idx % THRALL_FREED_LINES.size()]
		_thrall_gasp_sfx_cd = maxf(_thrall_gasp_sfx_cd, 2.0)
		_try_thrall_bark(th, freed_line)
		_play_living_voice_line("smith_freed_01", {"speaker": "smith", "pos": aside_w})

	if not bool(st.get("heal_granted", false)):
		st["heal_granted"] = true
		var pe: Dictionary = _get_player_ent()
		if not pe.is_empty():
			var max_hp: int = maxi(1, int(pe.get("max_hp", int(pe.get("hp", 20)))))
			pe["hp"] = mini(max_hp, int(pe.get("hp", 0)) + STOCKADE_HEAL_HP)
		if m.has_method("_refresh_hud"):
			m.call("_refresh_hud")

	_spawn_popup(st_tile, "FREED! +%d HP" % STOCKADE_HEAL_HP, Color("#4ade80"))
	_mark_player_acted(st_tile, 1)
	_sync_living_vfx()
	return true


func _step_thralls(dt: float) -> void:
	# Gather living enemy 2D world positions once per frame
	var enemy_wpos: Array[Vector2] = []
	var any_hostile: bool = false
	for e_v in _get_entities():
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v as Dictionary
		if str(e.get("kind", "")) == "MONSTER" and int(e.get("hp", 0)) > 0 and not bool(e.get("dead_handled", false)):
			enemy_wpos.append(_ent_wpos(e))
			if str(e.get("alert", "UNWARY")) == "HOSTILE":
				any_hostile = true

	var pe_th: Dictionary = _get_player_ent()
	var has_pl_th: bool = not pe_th.is_empty() and int(pe_th.get("hp", 0)) > 0
	var pw_th: Vector2 = _ent_wpos(pe_th) if has_pl_th else Vector2.ZERO
	_thrall_work_sfx_cd -= dt
	_stockade_rattle_cd -= dt
	var want_work_sfx: bool = has_pl_th and not any_hostile and _thrall_work_sfx_cd <= 0.0
	var want_rattle_sfx: bool = has_pl_th and not any_hostile and _stockade_rattle_cd <= 0.0
	var best_work_cue: String = ""
	var best_work_w: Vector2 = Vector2.ZERO
	var best_work_d2: float = 420.0 * 420.0
	var found_shack: bool = false
	var best_shack_w: Vector2 = Vector2.ZERO
	var best_shack_d2: float = 360.0 * 360.0

	var crouch_px_sq: float = (THRALL_GUARD_CROUCH_TILES * TILE_SIZE) * (THRALL_GUARD_CROUCH_TILES * TILE_SIZE)
	var stairs_t: Vector2i = _as_vec2i(m.get("stairs_pos"))
	var victory: bool = _kael_slain or _act == ActState.ACT_3_UNSEALED

	for th: Dictionary in _thralls:
		if not bool(th.get("active", false)):
			continue
		var tw: Vector2 = th["wpos"] as Vector2
		var guard_near: bool = false
		for ew: Vector2 in enemy_wpos:
			if tw.distance_squared_to(ew) <= crouch_px_sq:
				guard_near = true
				break

		if bool(th.get("shackled", false)):
			th["crouched"] = true
			th["state"] = "COWER"
			if want_rattle_sfx:
				var sd2: float = tw.distance_squared_to(pw_th)
				if sd2 < best_shack_d2:
					best_shack_d2 = sd2
					best_shack_w = tw
					found_shack = true
			continue

		if victory:
			th["state"] = "CHEER"
			th["crouched"] = false
			th["returning"] = false
			if stairs_t != Vector2i(-1, -1):
				th["yaw"] = _yaw_toward_tile(_world_to_grid(tw), stairs_t)
			continue

		var st_s: String = str(th.get("state", "WORK"))
		if st_s == "FLEE":
			var spd_px: float = (THRALL_RETURN_SPEED_TILES if bool(th.get("returning", false)) else THRALL_FLEE_SPEED_TILES) * TILE_SIZE
			var reached: bool = _advance_thrall_along_path(th, spd_px * dt)
			th["crouched"] = guard_near
			if reached:
				if bool(th.get("returning", false)):
					th["returning"] = false
					th["state"] = "WORK"
					th["yaw"] = float(th.get("work_yaw", 0.0))
					th["crouched"] = guard_near
					if th.has("work_wpos") and th["work_wpos"] is Vector2:
						th["wpos"] = th["work_wpos"] as Vector2
				else:
					th["state"] = "COWER"
					th["crouched"] = true
					th["cower_timer"] = THRALL_COWER_HOLD_SEC
		elif st_s == "COWER":
			th["crouched"] = true
			var ct: float = float(th.get("cower_timer", 0.0)) - dt
			if guard_near:
				ct = maxf(ct, 1.0)
			th["cower_timer"] = ct
			if ct <= 0.0:
				var cur_t: Vector2i = _world_to_grid(th["wpos"] as Vector2)
				var home_t: Vector2i = th["home_tile"] as Vector2i
				if cur_t == home_t:
					th["state"] = "WORK"
					th["yaw"] = float(th.get("work_yaw", 0.0))
					th["crouched"] = guard_near
				else:
					th["returning"] = true
					th["state"] = "FLEE"
					th["path"] = _compute_thrall_path(cur_t, home_t, int(th.get("elev", 1)))
					th["path_idx"] = 0
		else:
			# WORK
			th["crouched"] = guard_near
			if guard_near and not _thrall_hush_voice_played:
				_thrall_hush_voice_played = true
				_play_living_voice_line("smith_hush_01", {"speaker": "smith", "pos": tw})
				_try_thrall_bark(th, "Hush—keep low, Overseer boots on the catwalk!")
			if want_work_sfx and not guard_near:
				var wd2: float = tw.distance_squared_to(pw_th)
				if wd2 < best_work_d2:
					var role_s: String = str(th.get("role", ""))
					var w_cue: String = ""
					match role_s:
						"shovel": w_cue = "thrall_shovel"
						"hammer": w_cue = "thrall_hammer"
						"haul": w_cue = "thrall_haul"
						"sweep": w_cue = "thrall_sweep"
					if not w_cue.is_empty():
						best_work_d2 = wd2
						best_work_w = tw
						best_work_cue = w_cue

	if found_shack:
		_stockade_rattle_cd = _rng.randf_range(8.0, 14.0)
		_play_cue_at("stockade_chain_rattle", best_shack_w, {"spatial": true, "bus": &"Foley", "gain_db": -6.0})
	elif want_rattle_sfx:
		_stockade_rattle_cd = 1.0
	if not best_work_cue.is_empty():
		_thrall_work_sfx_cd = _rng.randf_range(2.2, 3.6)
		_play_cue_at(best_work_cue, best_work_w, {"spatial": true, "bus": &"Foley", "gain_db": -4.0})
	elif want_work_sfx:
		_thrall_work_sfx_cd = 0.5

	# Lightweight separation between active non-shackled thralls and living player/monsters
	var sep_blend: float = clampf(dt * 8.0, 0.0, 1.0)
	if sep_blend > 0.0:
		var sep_indices: Array[int] = []
		var sep_pushes: Array[Vector2] = []
		for ti_s in range(_thralls.size()):
			var th_s: Dictionary = _thralls[ti_s]
			if bool(th_s.get("active", false)) and not bool(th_s.get("shackled", false)):
				sep_indices.append(ti_s)
				sep_pushes.append(Vector2.ZERO)
		var min_d: float = 26.0
		var min_d_sq: float = min_d * min_d
		var sep_n: int = sep_indices.size()
		for i in range(sep_n):
			var wi: Vector2 = _thralls[sep_indices[i]]["wpos"] as Vector2
			for j in range(i + 1, sep_n):
				var wj: Vector2 = _thralls[sep_indices[j]]["wpos"] as Vector2
				var diff_t: Vector2 = wi - wj
				var d2_t: float = diff_t.length_squared()
				if d2_t < min_d_sq:
					var d_t: float = sqrt(d2_t)
					var nrm_t: Vector2 = (diff_t / d_t) if d_t > 0.001 else Vector2(cos(float(i + 1) * 1.618), sin(float(i + 1) * 1.618))
					var half_ov: float = (min_d - d_t) * 0.5
					sep_pushes[i] += nrm_t * half_ov
					sep_pushes[j] -= nrm_t * half_ov
			for ew_s: Vector2 in enemy_wpos:
				var diff_e: Vector2 = wi - ew_s
				var d2_e: float = diff_e.length_squared()
				if d2_e < min_d_sq:
					var d_e: float = sqrt(d2_e)
					var nrm_e: Vector2 = (diff_e / d_e) if d_e > 0.001 else Vector2(cos(float(i + 1) * 2.399), sin(float(i + 1) * 2.399))
					sep_pushes[i] += nrm_e * (min_d - d_e)
			if has_pl_th:
				var diff_p: Vector2 = wi - pw_th
				var d2_p: float = diff_p.length_squared()
				if d2_p < min_d_sq:
					var d_p: float = sqrt(d2_p)
					var nrm_p: Vector2 = (diff_p / d_p) if d_p > 0.001 else Vector2(cos(float(i + 1) * 2.399), sin(float(i + 1) * 2.399))
					sep_pushes[i] += nrm_p * (min_d - d_p)
		for i in range(sep_n):
			var push_v: Vector2 = sep_pushes[i] * sep_blend
			if push_v.length_squared() < 0.0001:
				continue
			var th_u: Dictionary = _thralls[sep_indices[i]]
			var cur_u: Vector2 = th_u["wpos"] as Vector2
			var cand_full: Vector2 = cur_u + push_v
			var ct_full: Vector2i = _world_to_grid(cand_full)
			if _is_in_bounds(ct_full) and not _is_wall(ct_full) and not _is_chasm(ct_full):
				th_u["wpos"] = cand_full
			else:
				var cand_x := Vector2(cur_u.x + push_v.x, cur_u.y)
				var ct_x: Vector2i = _world_to_grid(cand_x)
				var cand_y := Vector2(cur_u.x, cur_u.y + push_v.y)
				var ct_y: Vector2i = _world_to_grid(cand_y)
				if absf(push_v.x) > 0.01 and _is_in_bounds(ct_x) and not _is_wall(ct_x) and not _is_chasm(ct_x):
					th_u["wpos"] = cand_x
				elif absf(push_v.y) > 0.01 and _is_in_bounds(ct_y) and not _is_wall(ct_y) and not _is_chasm(ct_y):
					th_u["wpos"] = cand_y


func _advance_thrall_along_path(th: Dictionary, step_px: float) -> bool:
	var path: Array[Vector2i] = th["path"] as Array[Vector2i]
	var pidx: int = int(th.get("path_idx", 0))
	if path.is_empty() or pidx >= path.size():
		return true
	var cur_w: Vector2 = th["wpos"] as Vector2
	var rem: float = step_px
	while rem > 0.0 and pidx < path.size():
		var target_t: Vector2i = path[pidx]
		var target_w: Vector2 = _grid_to_world(target_t)
		var delta: Vector2 = target_w - cur_w
		var dist: float = delta.length()
		if dist <= 0.01:
			pidx += 1
			continue
		if dist <= rem:
			cur_w = target_w
			rem -= dist
			th["yaw"] = atan2(delta.x, delta.y)
			pidx += 1
		else:
			var step_v: Vector2 = delta * (rem / dist)
			cur_w += step_v
			th["yaw"] = atan2(delta.x, delta.y)
			rem = 0.0
	th["wpos"] = cur_w
	th["path_idx"] = pidx
	return pidx >= path.size()


func _shift_thralls_to_cheer() -> void:
	var stairs_t: Vector2i = _as_vec2i(m.get("stairs_pos"))
	var cheer_w: Vector2 = Vector2.ZERO
	var has_cheer: bool = false
	for th: Dictionary in _thralls:
		if not bool(th.get("active", false)) or bool(th.get("shackled", false)):
			continue
		th["state"] = "CHEER"
		th["crouched"] = false
		th["returning"] = false
		var tw_c: Vector2 = th["wpos"] as Vector2
		if not has_cheer:
			cheer_w = tw_c
			has_cheer = true
		if stairs_t != Vector2i(-1, -1):
			th["yaw"] = _yaw_toward_tile(_world_to_grid(tw_c), stairs_t)
	if has_cheer and not _thrall_cheer_sfx_played:
		_thrall_cheer_sfx_played = true
		_play_cue_at("thrall_relief", cheer_w, {"spatial": true})
		_play_living_voice_line("smith_cheer_01", {"speaker": "smith", "pos": cheer_w})


func _try_thrall_bark(th: Dictionary, text: String) -> bool:
	if _thrall_bark_cd > 0.0 or text.is_empty():
		return false
	_thrall_bark_cd = THRALL_BARK_GLOBAL_CD_SEC
	var ui_n: Control = _get_wow_ui()
	var tw: Vector2 = th["wpos"] as Vector2
	if ui_n != null and ui_n.has_method("show_bark"):
		var t3: Vector3 = _wpos_to_3d(tw, _elev_to_y(int(th.get("elev", 1))), 1.75)
		ui_n.call("show_bark", str(th["id"]), text, tw, t3, "thrall", 2.2, {})
	if str(th.get("state", "")) == "FLEE" and not bool(th.get("returning", false)) and _thrall_gasp_sfx_cd <= 0.0:
		_thrall_gasp_sfx_cd = 2.8
		_play_cue_at("thrall_gasp", tw, {"spatial": true, "gain_db": -2.5})
	return true


func _find_nearest_thrall(origin: Vector2i, max_tiles: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = max_tiles + 0.01
	var ow: Vector2 = _grid_to_world(origin)
	for th: Dictionary in _thralls:
		if not bool(th.get("active", false)):
			continue
		var d: float = (th["wpos"] as Vector2).distance_to(ow) / TILE_SIZE
		if d < best_d:
			best_d = d
			best = th
	return best


# ==============================================================================
# Feature 5 & 6: 3-Act Escalation, Guard Choreography & Kael Boss Drama
# ==============================================================================

func _sync_act_to_director_and_hud(act_idx: int, trigger_id: String) -> void:
	if m == null or not is_instance_valid(m):
		return
	var ui_ref: Variant = m.get("ui")
	if ui_ref != null and is_instance_valid(ui_ref):
		var fhud: Variant = (ui_ref as Object).get("foundry_hud")
		if fhud != null and (fhud as Object).has_method("sync_phase4_chain_panel"):
			(fhud as Object).call("sync_phase4_chain_panel")
	if _syncing_act:
		return
	var sd: Variant = m.get("slice_director")
	if sd != null and (sd as Object).has_method("on_foundry_trigger") and not bool((sd as Object).get("_syncing_act")):
		_syncing_act = true
		(sd as Object).call("on_foundry_trigger", trigger_id, {"act": act_idx, "source": "living"})
		_syncing_act = false


func _advance_to_act2() -> void:
	var entering: bool = (_act == ActState.ACT_1_SMELTING)
	if entering:
		_act = ActState.ACT_2_OVERSTOKE
	var d3: Node3D = _get_diorama()
	if entering:
		_play_cue_at("act2_overstoke_surge", Vector2.ZERO, {"spatial": false, "force": true})
		if d3 != null:
			if d3.has_method("set_foundry_act"):
				d3.call("set_foundry_act", ActState.ACT_2_OVERSTOKE)
			var lr2: Variant = d3.get("lighting_rig")
			if lr2 != null:
				if (lr2 as Object).has_method("set_foundry_act_heat"):
					(lr2 as Object).call("set_foundry_act_heat", ActState.ACT_2_OVERSTOKE)
				elif (DisplayServer.get_name() == "headless" or _get_bool("reduced_motion_enabled", false)) and (lr2 as Object).has_method("apply_living_env_mood"):
					(lr2 as Object).call("apply_living_env_mood", 0.0)
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null:
		if vfx_n.has_method("set_act2_ash_boost"):
			vfx_n.call("set_act2_ash_boost", true)
		_ensure_steam_jet_fallback()
		if not _steam_jet_origins.is_empty() and vfx_n.has_method("set_overstoke_steam_jets"):
			_steam_jets_active = true
			vfx_n.call("set_overstoke_steam_jets", _steam_jet_origins, _steam_jet_dirs)
	if entering:
		_sync_act_to_director_and_hud(ActState.ACT_2_OVERSTOKE, "act_2")
		if not _gideon_act2_voice_played:
			_gideon_act2_voice_played = true
			_play_living_voice_line("gideon_act2_01", {"speaker": "gideon"})
		var ui_a2: Control = _get_wow_ui()
		if ui_a2 != null and ui_a2.has_method("show_tether_whisper"):
			ui_a2.call("show_tether_whisper", "The overstoke works in our favor—press through the heat toward the lower lift.", 4.6)


func _check_act3_unsealed(force_no_locks: bool = false) -> void:
	if _act >= ActState.ACT_3_UNSEALED:
		return
	var kael_dead: bool = _kael_slain
	if not kael_dead and _overseer_seen_on_floor and _find_living_overseer().is_empty():
		kael_dead = true
		_kael_slain = true
	if not kael_dead:
		return
	var rem_locks: int = 0 if force_no_locks else _count_locked_seal_locks()
	if rem_locks > 0:
		return
	_enter_act3_unsealed()


func _hush_thrall_chatter() -> void:
	_thrall_bark_cd = maxf(_thrall_bark_cd, THRALL_BARK_GLOBAL_CD_SEC)
	_thrall_work_sfx_cd = maxf(_thrall_work_sfx_cd, 4.0)
	_stockade_rattle_cd = maxf(_stockade_rattle_cd, 4.0)
	var ui_n: Control = _get_wow_ui()
	if ui_n != null and ui_n.has_method("_clear_bark_slot"):
		var raw_slots: Variant = ui_n.get("_bark_slots")
		if raw_slots is Array:
			for slot_v in raw_slots as Array:
				if slot_v != null and (slot_v is Object) and bool((slot_v as Object).get("active")):
					var spk: String = str((slot_v as Object).get("speaker_id"))
					var tone: String = str((slot_v as Object).get("tone"))
					if tone == "thrall" or spk.begins_with("thrall_"):
						ui_n.call("_clear_bark_slot", slot_v)


func _enter_act3_unsealed() -> void:
	if _act >= ActState.ACT_3_UNSEALED:
		return
	_act = ActState.ACT_3_UNSEALED
	_hush_thrall_chatter()
	var d3: Node3D = _get_diorama()
	if d3 != null:
		if d3.has_method("set_foundry_act"):
			d3.call("set_foundry_act", ActState.ACT_3_UNSEALED)
		if d3.has_method("trigger_act3_breath"):
			d3.call("trigger_act3_breath")
		var lr3: Variant = d3.get("lighting_rig")
		if lr3 != null:
			if (lr3 as Object).has_method("set_foundry_act_heat"):
				(lr3 as Object).call("set_foundry_act_heat", ActState.ACT_3_UNSEALED)
			elif (DisplayServer.get_name() == "headless" or _get_bool("reduced_motion_enabled", false)) and (lr3 as Object).has_method("apply_living_env_mood"):
				(lr3 as Object).call("apply_living_env_mood", 0.0)
	_play_cue_at("act3_crucible_breath", Vector2.ZERO, {"spatial": false, "force": true, "gain_db": 1.0})

	if DisplayServer.get_name() != "headless" and not _get_bool("reduced_motion_enabled", false):
		_slowmo_active = true
		_slowmo_timer = ACT3_SLOWMO_SEC
		_slowmo_start_usec = Time.get_ticks_usec()
		Engine.time_scale = ACT3_SLOWMO_SCALE

	var sd_b: Variant = m.get("slice_director") if (m != null and is_instance_valid(m)) else null
	if sd_b != null and (sd_b as Object).has_method("trigger_stalker_bulkhead_reveal"):
		(sd_b as Object).call("trigger_stalker_bulkhead_reveal")
	else:
		_trigger_act3_exit_hatch_dread_beat()
	_shift_thralls_to_cheer()
	_sync_act_to_director_and_hud(ActState.ACT_3_UNSEALED, "act_3")


func _trigger_depth1_arrival_whisper() -> void:
	if m == null or not is_instance_valid(m):
		return
	if bool(m.get("is_map_maker_mode")) and m.get("map_maker") != null and bool(m.get("map_maker").get("is_editing")):
		return
	var ui_n: Control = _get_wow_ui()
	if ui_n != null and ui_n.has_method("show_tether_whisper"):
		ui_n.call("show_tether_whisper", "Breach held. The third assault has Severin's legion pinned on the bridge—take his Control Crown, and leave the lower shafts welded shut.", 5.2)
	_play_living_voice_line("gideon_arrival_01", {"speaker": "gideon"})
	var hd_v: Variant = m.get("hero_data")
	var hid_a: String = str((hd_v as Dictionary).get("id", "")) if hd_v is Dictionary else ""
	if hid_a == "crag_forge":
		_play_living_voice_line("torvald_entry_01", {"hero_id": "crag_forge"})
	var lp: Variant = m.get("live_portrait")
	if lp != null and is_instance_valid(lp) and lp.has_method("trigger_spell_flash"):
		lp.call("trigger_spell_flash", Color(0.62, 0.36, 1.0), 0.0, 0.85)


func _trigger_act3_exit_hatch_dread_beat() -> void:
	if m == null or not is_instance_valid(m):
		return
	var exit_t: Vector2i = _as_vec2i(m.get("stairs_pos"))
	var exit_w: Vector2 = _grid_to_world(exit_t) if exit_t != Vector2i(-1, -1) else Vector2.ZERO
	_play_sfx_at("deep_shaft_scrape", exit_w, -4.5, 0.96, true)
	var lp: Variant = m.get("live_portrait")
	if lp != null and is_instance_valid(lp):
		if lp.has_method("trigger_expression"):
			lp.call("trigger_expression", "DREAD", 0.95, 0.0)
		if lp.has_method("set_aim_look"):
			lp.call("set_aim_look", 0.0, -0.78)
	var ui_n: Control = _get_wow_ui()
	if ui_n != null and ui_n.has_method("show_tether_whisper"):
		ui_n.call("show_tether_whisper", "Just slag-pressure venting from the lower kilns. Keep moving—Severin's Crown won't wait.", 5.2)
	_play_living_voice_line("gideon_act3_coverup_01", {"speaker": "gideon"})


func _step_slowmo(dt: float) -> void:
	var cur_ts: float = maxf(0.05, Engine.time_scale)
	var unscaled_dt: float = clampf(maxf(0.0, dt) / cur_ts, 0.0, 0.25)
	_slowmo_timer -= unscaled_dt
	var wall_elapsed: float = float(Time.get_ticks_usec() - _slowmo_start_usec) * 0.000001
	if _slowmo_timer <= 0.0 or wall_elapsed >= ACT3_SLOWMO_SEC + 0.05:
		_restore_slowmo_if_active()


func _restore_slowmo_if_active() -> void:
	if _slowmo_active:
		_slowmo_active = false
		_slowmo_timer = 0.0
		Engine.time_scale = 1.0


func _step_act_choreography(dt: float) -> void:
	if _act != ActState.ACT_1_SMELTING:
		return
	_ambient_anim_timer -= dt
	if _ambient_anim_timer > 0.0:
		return
	_ambient_anim_timer = _rng.randf_range(ACT1_AMBIENT_MIN_SEC, ACT1_AMBIENT_MAX_SEC)

	var cands: Array[Dictionary] = []
	for e_v in _get_entities():
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v as Dictionary
		if str(e.get("kind", "")) != "MONSTER" or int(e.get("hp", 0)) <= 0 or bool(e.get("dead_handled", false)):
			continue
		if str(e.get("alert", "UNWARY")) != "UNWARY":
			continue
		if is_entity_slag_rooted(e):
			continue
		var vel_v: Variant = e.get("vel", Vector2.ZERO)
		if vel_v is Vector2 and (vel_v as Vector2).length_squared() > 64.0:
			continue
		cands.append(e)

	if cands.is_empty():
		return
	var pick: Dictionary = cands[_rng.randi() % cands.size()]
	var clip: String = "Guard_Check_Gauge"
	if _is_overseer_ent(pick):
		clip = "Boss_Forge_Inspect"
	elif str(pick.get("archetype", "")) == "POWDER_BEARER":
		clip = "Guard_Heft_Keg"

	if m.has_method("play_entity_foundry_action"):
		m.call("play_entity_foundry_action", pick, clip, 0.14, 2.4)
	else:
		var rig: Node = _get_entity_rig3d(pick)
		if rig != null and rig.has_method("play_foundry_action"):
			rig.call("play_foundry_action", clip, 0.14, 2.4)
	var pe_ch: Dictionary = _get_player_ent()
	if not pe_ch.is_empty() and int(pe_ch.get("hp", 0)) > 0:
		var pick_w: Vector2 = _ent_wpos(pick)
		if pick_w.distance_squared_to(_ent_wpos(pe_ch)) < 340.0 * 340.0:
			var pick_p: Vector2i = _as_vec2i(pick.get("pos", Vector2i.ZERO))
			if clip == "Guard_Check_Gauge":
				_play_cue_at("guard_gauge_tap", pick_w, {"spatial": true, "bus": &"Foley", "elev_delta": _elev_delta_from_player(pick_p)})
			elif clip == "Guard_Heft_Keg":
				_play_cue_at("guard_keg_heft", pick_w, {"spatial": true, "bus": &"Foley", "elev_delta": _elev_delta_from_player(pick_p)})


func _step_kael_drama(dt: float) -> void:
	var kael: Dictionary = _find_living_overseer()
	if kael.is_empty():
		if _overseer_seen_on_floor and not _kael_slain:
			on_overseer_slain({})
		return
	_overseer_seen_on_floor = true

	if not _kael_banner_shown:
		var alert_s: String = str(kael.get("alert", "UNWARY"))
		if alert_s in ["HOSTILE", "ALERTED", "COMBAT"]:
			on_overseer_aggro(kael)

	if not _kael_phase2:
		_check_kael_phase2(kael)

	var interval: float = KAEL_CINDER_INTERVAL_P2 if _kael_phase2 else KAEL_CINDER_INTERVAL_P1
	_kael_cinder_acc -= dt
	if _kael_cinder_acc <= 0.0:
		_kael_cinder_acc = interval
		var vfx_n: Node3D = _get_wow_vfx()
		if vfx_n != null and vfx_n.has_method("emit_kael_cinders"):
			vfx_n.call("emit_kael_cinders", _ent_pos3(kael, 1.0), _kael_phase2)


func _check_kael_phase2(kael: Dictionary) -> void:
	if _kael_phase2:
		return
	var hp: int = int(kael.get("hp", 0))
	var max_hp: int = maxi(1, int(kael.get("max_hp", hp)))
	var half_hp: int = int(floor(float(max_hp) * 0.5))
	if hp <= 0 or (hp * 2 >= max_hp and hp > half_hp):
		return

	_kael_phase2 = true
	kael["phase"] = 2
	kael["overstoked"] = true
	kael["hyper_armor"] = true

	var rig: Node = _get_entity_rig3d(kael)
	var played_shatter: bool = false
	if m.has_method("play_entity_foundry_action"):
		played_shatter = bool(m.call("play_entity_foundry_action", kael, "Kael_Armor_Shatter_P2", 0.08))
		if not played_shatter:
			played_shatter = bool(m.call("play_entity_foundry_action", kael, "Boss_Armor_Shatter_Roar", 0.08))
	if rig != null:
		if not played_shatter and rig.has_method("play_foundry_action"):
			if not bool(rig.call("play_foundry_action", "Kael_Armor_Shatter_P2", 0.08)):
				rig.call("play_foundry_action", "Boss_Armor_Shatter_Roar", 0.08)
		if rig.has_method("set_boss_phase2_glow"):
			rig.call("set_boss_phase2_glow", true)

	set_act(ActState.ACT_2_OVERSTOKE, "kael_phase2")

	var kp: Vector2i = _as_vec2i(kael.get("pos", Vector2i.ZERO))
	var kw: Vector2 = _ent_wpos(kael)
	var k3: Vector3 = _ent_pos3(kael, 0.0)
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null:
		if vfx_n.has_method("spawn_spark_burst"):
			vfx_n.call("spawn_spark_burst", k3 + Vector3(0.0, 1.3, 0.0), Vector3.UP, 26, Color(1.0, 0.52, 0.14))
		if vfx_n.has_method("spawn_bell_ring"):
			vfx_n.call("spawn_bell_ring", k3 + Vector3(0.0, 0.5, 0.0), Color(1.0, 0.32, 0.12, 0.95))
	var d3: Node3D = _get_diorama()
	if d3 != null:
		if d3.has_method("spawn_shockwave_3d"):
			d3.call("spawn_shockwave_3d", kp, 180.0, Color(1.0, 0.35, 0.12))
		var lr_p2: Variant = d3.get("lighting_rig")
		if lr_p2 != null and (lr_p2 as Object).has_method("set_foundry_act_heat"):
			(lr_p2 as Object).call("set_foundry_act_heat", ActState.ACT_2_OVERSTOKE)

	_trigger_hitstop(KAEL_PHASE2_HITSTOP_SEC)
	_play_sfx_at("shield_shatter", kw, -3.0, 0.85, true)
	_play_cue_at("kael_phase2_roar", kw, {"force": true})
	var sfx_p2: Node = _get_sfx()
	if sfx_p2 != null and sfx_p2.has_method("set_boss_music"):
		sfx_p2.call("set_boss_music", "kael", 2)
	_add_camera_nudge(Vector2(0.0, 1.0), 6.0)
	_add_shake(6.5)

	# Use canonical "kael" bark tone in FoundryWowUI (falls back from unknown tones)
	var ui_n: Control = _get_wow_ui()
	if ui_n != null:
		if ui_n.has_method("show_boss_banner"):
			ui_n.call("show_boss_banner", "OVERSEER KAEL — OVERSTOKED CRUCIBLE", "HYPER-ARMOR ENGAGED", KAEL_BANNER_DUR_SEC)
		if ui_n.has_method("show_bark"):
			ui_n.call("show_bark", _ent_uid(kael), "You fools don't know what holds this mountain down! Keep the seals shut or we ALL burn!", kw, k3 + Vector3(0.0, 3.55, 0.0), "kael", 3.2, kael)
	_play_living_voice_line("kael_phase2_01", {"speaker": "kael", "pos": kw})
	if not _gideon_act2_voice_played:
		_gideon_act2_voice_played = true
		_play_living_voice_line("gideon_act2_01", {"speaker": "gideon"})

func get_overlook_swell() -> float:
	return _overlook_swell_cur

func _step_overlook_swell(dt: float) -> void:
	if m == null or not is_instance_valid(m):
		return
	var goal_swell: float = 0.0
	var blocked: bool = (_get_bool("is_map_maker_mode", false) and m.get("map_maker") != null and bool(m.get("map_maker").get("is_editing")))
	var sd_o: Variant = m.get("slice_director")
	if not blocked and sd_o != null and (sd_o as Object).has_method("is_title_vista_active") and bool((sd_o as Object).call("is_title_vista_active")):
		blocked = true
	if not blocked and is_active_foundry():
		var d3_o: Node3D = _get_diorama()
		var lean_01: float = clampf(float(d3_o.get("_overlook_lean_01")), 0.0, 1.0) if d3_o != null else 0.0
		var prox_01: float = 0.0
		var pe_o: Dictionary = _get_player_ent()
		if not pe_o.is_empty():
			var pt_o: Vector2i = _as_vec2i(pe_o.get("pos", Vector2i(-1, -1)))
			if pt_o.x >= 0:
				var min_d: float = 99.0
				var rail_tiles_v: Variant = d3_o.get("_overlook_rail_tiles") if d3_o != null else null
				if rail_tiles_v is Array and not (rail_tiles_v as Array).is_empty():
					for rt_v in rail_tiles_v as Array:
						if rt_v is Vector2i:
							min_d = minf(min_d, Vector2(pt_o - (rt_v as Vector2i)).length())
				elif pt_o.y <= 9:
					min_d = maxf(0.0, float(pt_o.y - 3))
				if min_d < 90.0:
					prox_01 = clampf(1.0 - maxf(0.0, min_d - 1.5) / 7.5, 0.0, 1.0)
		goal_swell = clampf(maxf(lean_01, prox_01), 0.0, 1.0)
	_overlook_swell_cur = lerpf(_overlook_swell_cur, goal_swell, minf(1.0, maxf(0.0, dt) * 4.5))
	if absf(_overlook_swell_cur - goal_swell) < 0.005:
		_overlook_swell_cur = goal_swell
	var sfx_sw: Node = _get_sfx()
	if sfx_sw != null and sfx_sw.has_method("set_overlook_swell"):
		sfx_sw.call("set_overlook_swell", _overlook_swell_cur)

func _play_living_voice_line(line_id: String, ctx: Dictionary = {}) -> void:
	if m == null or not is_instance_valid(m):
		return
	if _get_int("_autonomous_env_depth", 0) > 0:
		return
	if line_id.begins_with("gideon_") and bool(m.get("has_crown")):
		return
	if _get_bool("is_sandbox_mode", false) and m.get("sandbox") != null and bool(m.get("sandbox").call("is_demo_active")):
		return
	if _get_bool("is_map_maker_mode", false) and m.get("map_maker") != null and bool(m.get("map_maker").get("is_editing")):
		return
	var sd_v: Variant = m.get("slice_director")
	if sd_v != null and (sd_v as Object).has_method("is_title_vista_active") and bool((sd_v as Object).call("is_title_vista_active")):
		return
	var sfx_v: Node = _get_sfx()
	if sfx_v != null and sfx_v.has_method("play_voice_line"):
		var vp: Vector2 = ctx.get("pos", Vector2.ZERO) as Vector2 if ctx.get("pos") is Vector2 else Vector2.ZERO
		sfx_v.call("play_voice_line", line_id, vp, ctx)


func _ensure_steam_jet_fallback() -> void:
	if not _steam_jet_origins.is_empty():
		return
	var raw_lms: Variant = m.get("scenic_landmarks")
	if raw_lms is Array:
		for lm_v in raw_lms as Array:
			if _steam_jet_origins.size() >= MAX_STEAM_JETS:
				break
			if not (lm_v is Dictionary):
				continue
			var lm: Dictionary = lm_v as Dictionary
			var kind_s: String = str(lm.get("kind", ""))
			if kind_s != "BLAST_FURNACE" and kind_s != "BELLOWS_RIG":
				continue
			var pos: Vector2i = _as_vec2i(lm.get("pos", Vector2i(-1, -1)))
			if pos == Vector2i(-1, -1):
				continue
			var ldir: Vector2i = _cardinal_dir(_as_vec2i(lm.get("dir", Vector2i(0, 1)), Vector2i(0, 1)))
			if ldir == Vector2i.ZERO:
				ldir = Vector2i(0, 1)
			_steam_jet_origins.append(_tile_to_3d(pos, 1.85))
			_steam_jet_dirs.append(Vector3(float(ldir.x), 0.15, float(ldir.y)).normalized())


# ==============================================================================
# Feature 7: Distant Chasm Chain Audio
# ==============================================================================

func _step_chasm_chain_audio(dt: float) -> void:
	_chain_sfx_timer -= dt
	if _chain_sfx_timer > 0.0:
		return
	_chain_sfx_timer = _rng.randf_range(CHAIN_SFX_MIN_SEC, CHAIN_SFX_MAX_SEC)

	var pe: Dictionary = _get_player_ent()
	if pe.is_empty() or int(pe.get("hp", 0)) <= 0:
		return
	var pp: Vector2i = _as_vec2i(pe.get("pos", Vector2i(-99, -99)))
	var chasms_d: Dictionary = _get_dict("chasms")
	if chasms_d.is_empty():
		return
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if dx == 0 and dy == 0:
				continue
			var cp: Vector2i = pp + Vector2i(dx, dy)
			if chasms_d.has(cp):
				_play_sfx_at("amb_detail_chain", _grid_to_world(cp), -16.0, _rng.randf_range(0.90, 1.08))
				return


# ==============================================================================
# 3D Presentation Sync (FoundryThralls3D)
# ==============================================================================

func _sync_living_vfx() -> void:
	var lv: Node3D = _get_living_vfx()
	if lv == null:
		return
	var d3: Node3D = _get_diorama()

	if lv.has_method("sync_thralls"):
		var t_arr: Array[Dictionary] = []
		for th: Dictionary in _thralls:
			var tw: Vector2 = th["wpos"] as Vector2
			var w3: Vector3 = _wpos_to_3d(tw, _elev_to_y(int(th.get("elev", 1))), 0.0)
			t_arr.append({
				"world_3d": w3,
				"yaw": float(th.get("yaw", 0.0)),
				"role": str(th.get("role", "shovel")),
				"state": str(th.get("state", "WORK")),
				"phase": float(th.get("phase", 0.0)),
				"crouched": bool(th.get("crouched", false)),
				"active": bool(th.get("active", false)),
			})
		lv.call("sync_thralls", t_arr, _sim_time)

	if lv.has_method("sync_stockades"):
		var s_arr: Array[Dictionary] = []
		for st: Dictionary in _stockades:
			s_arr.append({
				"world_3d": st["world_3d"] as Vector3,
				"yaw": float(st.get("yaw", 0.0)),
				"freed": bool(st.get("freed", false)),
				"active": bool(st.get("active", false)),
			})
		lv.call("sync_stockades", s_arr)

	if lv.has_method("sync_crane_hooks"):
		var h_arr: Array[Dictionary] = []
		var has_carriage_fn: bool = d3 != null and d3.has_method("get_ladle_carriage_world_pos")
		for hi in range(_hooks.size()):
			var hk: Dictionary = _hooks[hi]
			var ht: Vector2i = hk["tile"] as Vector2i
			var base_y3_h: float = float(hk.get("base_y3", _elev_to_y(int(hk.get("base_elev", 1)))))
			var piv_h: float = float(hk.get("pivot_height", HOOK_PIVOT_HEIGHT_3D))
			var piv3 := Vector3((float(ht.x) + 0.5) * TILE_3D, base_y3_h + piv_h, (float(ht.y) + 0.5) * TILE_3D)
			var drop_l: float = float(hk.get("drop_len", HOOK_DROP_LEN_3D))
			if str(hk.get("source", "")) == "chandelier":
				var c_idx: int = int(hk.get("chand_idx", -1))
				if has_carriage_fn and c_idx >= 0:
					var raw_cp3: Variant = d3.call("get_ladle_carriage_world_pos", c_idx)
					if raw_cp3 is Vector3:
						var cp3: Vector3 = raw_cp3 as Vector3
						if cp3 != Vector3.INF and cp3.is_finite():
							piv3.x = cp3.x
							piv3.z = cp3.z
							piv3.y = maxf(base_y3_h + HOOK_PIVOT_HEIGHT_3D, cp3.y)
							drop_l = piv3.y - (base_y3_h + HOOK_IDLE_CLEARANCE_3D)
				piv3.x += HOOK_CHAND_OFFSET_X_3D
			var riding: bool = bool(hk.get("riding", false))
			var idle_sway: float = sin(_sim_time * 1.55 + float(hi) * 2.1) * 0.020 if not riding else 0.0
			var avail: bool = bool(hk.get("available", false)) and float(hk.get("cd", 0.0)) <= 0.0
			h_arr.append({
				"pivot_3d": piv3,
				"swing_dir_xz": hk.get("swing_dir_xz", Vector3(1.0, 0.0, 0.0)) as Vector3,
				"swing_angle": float(hk.get("swing_angle", 0.0)) + idle_sway,
				"drop_len": drop_l,
				"available": avail,
				"active": bool(hk.get("active", false)),
				"riding": riding,
				"rider_3d": hk.get("rider_3d", Vector3.ZERO) as Vector3,
			})
		lv.call("sync_crane_hooks", h_arr, _sim_time)

	if lv.has_method("sync_pour_fx"):
		var telegraphs: Array[Dictionary] = []
		var pours: Array[Dictionary] = []
		var roots: Array[Dictionary] = []
		for pr: Dictionary in _active_pours:
			var cp: Vector2i = pr["center_tile"] as Vector2i
			var phase: String = str(pr["phase"])
			var t_now: float = float(pr["t"])
			if phase == "TELEGRAPH":
				telegraphs.append({
					"world_3d": _tile_to_3d(cp, 0.06),
					"progress_01": clampf(t_now / POUR_TELEGRAPH_SEC, 0.0, 1.0),
					"radius_3d": 2.2,
				})
			else:
				var bot3: Vector3 = _tile_to_3d(cp, 0.05)
				var top3: Vector3 = _tile_to_3d(cp, 4.15) + Vector3(0.0, 0.0, 0.55)
				var p_cidx: int = int(pr.get("chand_idx", -1))
				if d3 != null and p_cidx >= 0 and d3.has_method("get_ladle_spout_world_pos"):
					var raw_sp3: Variant = d3.call("get_ladle_spout_world_pos", p_cidx)
					if raw_sp3 is Vector3:
						var sp3: Vector3 = raw_sp3 as Vector3
						if sp3 != Vector3.INF and sp3.is_finite():
							top3 = sp3
				var offs: Array[Vector3] = []
				for st_t: Vector2i in pr["strip_tiles"] as Array[Vector2i]:
					offs.append(_tile_to_3d(st_t, 0.05) - bot3)
				pours.append({
					"top_3d": top3,
					"bottom_3d": bot3,
					"progress_01": clampf(t_now / POUR_DURATION_SEC, 0.0, 1.0),
					"strip_offsets_3d": offs,
				})
		for uid_v in _rooted_ents.keys():
			var uid: String = str(uid_v)
			var rem: float = float(_rooted_ents[uid])
			var e_ref: Dictionary = (_rooted_ent_refs.get(uid, {}) as Dictionary)
			if not e_ref.is_empty() and int(e_ref.get("hp", 0)) > 0:
				roots.append({
					"world_3d": _ent_pos3(e_ref, 0.06),
					"progress_01": clampf(1.0 - rem / POUR_ROOT_SEC, 0.0, 1.0),
				})
		lv.call("sync_pour_fx", telegraphs, pours, roots, _sim_time)

	if lv.has_method("set_kael_dread_ring"):
		var kael: Dictionary = _find_living_overseer() if not _kael_slain else {}
		if not kael.is_empty():
			lv.call("set_kael_dread_ring", true, _ent_pos3(kael, 0.0), _kael_phase2, _sim_time)
		else:
			lv.call("set_kael_dread_ring", false, Vector3.ZERO, false, _sim_time)


# ==============================================================================
# Placement & Pathfinding Helpers
# ==============================================================================

func _collect_reserved_tiles() -> Dictionary:
	var out: Dictionary = {}
	var stairs_t: Vector2i = _as_vec2i(m.get("stairs_pos"))
	if stairs_t != Vector2i(-1, -1):
		out[stairs_t] = true
	var entry_t: Vector2i = _as_vec2i(m.get("entry_pos"))
	if entry_t != Vector2i(-1, -1):
		out[entry_t] = true
	var raw_obs: Variant = m.get("obstacles")
	if raw_obs is Array:
		for ob_v in raw_obs as Array:
			if ob_v is Dictionary:
				var ob: Dictionary = ob_v as Dictionary
				var op: Vector2i = _as_vec2i(ob.get("pos", Vector2i(-1, -1)))
				if op != Vector2i(-1, -1):
					out[op] = true
					var odir: Vector2i = _as_vec2i(ob.get("dir", Vector2i.ZERO), Vector2i.ZERO)
					var olen: int = clampi(int(ob.get("length", 1)), 1, 8)
					if odir != Vector2i.ZERO and olen > 1 and str(ob.get("kind", "")) in ["SAW_TRACK", "RAIL_SHUTTLE"]:
						for si in range(olen):
							out[op + odir * si] = true
				var lsw: Vector2i = _as_vec2i(ob.get("linked_switch_pos", Vector2i(-1, -1)))
				if lsw != Vector2i(-1, -1):
					out[lsw] = true
	for ch_v in _get_array("chandeliers"):
		if ch_v is Dictionary:
			var ch: Dictionary = ch_v as Dictionary
			var wp: Vector2i = _as_vec2i(ch.get("winch_pos", Vector2i(-1, -1)))
			if wp != Vector2i(-1, -1):
				out[wp] = true
			var cp: Vector2i = _as_vec2i(ch.get("pos", Vector2i(-1, -1)))
			if cp != Vector2i(-1, -1):
				out[cp] = true
	for e_v in _get_entities():
		if e_v is Dictionary and str((e_v as Dictionary).get("kind", "")) == "PROP":
			var ep: Vector2i = _as_vec2i((e_v as Dictionary).get("pos", Vector2i(-1, -1)))
			if ep != Vector2i(-1, -1):
				out[ep] = true
	return out


func _collect_actor_spawn_tiles() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var pe: Dictionary = _get_player_ent()
	if not pe.is_empty():
		var pp: Vector2i = _as_vec2i(pe.get("pos", Vector2i(-1, -1)))
		if pp != Vector2i(-1, -1):
			out.append(pp)
	for e_v in _get_entities():
		if e_v is Dictionary:
			var e: Dictionary = e_v as Dictionary
			var ek: String = str(e.get("kind", ""))
			if ek == "MONSTER" or ek == "PLAYER":
				var ep: Vector2i = _as_vec2i(e.get("pos", Vector2i(-1, -1)))
				if ep != Vector2i(-1, -1) and not out.has(ep):
					out.append(ep)
	return out


func _collect_landmark_tiles(kinds: Array[String]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for lm_v in _get_array("scenic_landmarks"):
		if lm_v is Dictionary:
			var lm: Dictionary = lm_v as Dictionary
			if kinds.has(str(lm.get("kind", ""))):
				var lp: Vector2i = _as_vec2i(lm.get("pos", Vector2i(-1, -1)))
				if lp != Vector2i(-1, -1) and not out.has(lp):
					out.append(lp)
	return out


func _is_safe_thrall_tile(p: Vector2i, reserved: Dictionary, spawn_tiles: Array[Vector2i], min_spawn_dist: float) -> bool:
	if not _is_solid_floor_tile(p) or reserved.has(p):
		return false
	if _is_hot_casting_bed_tile(p) or _get_dict("traps").has(p):
		return false
	var surf: String = str(_get_dict("surfaces").get(p, ""))
	if surf in ["BURNING", "OIL", "SCALDING_STEAM"]:
		return false
	var min_sq: float = min_spawn_dist * min_spawn_dist - 0.01
	for sp: Vector2i in spawn_tiles:
		var dx: float = float(p.x - sp.x)
		var dy: float = float(p.y - sp.y)
		if dx * dx + dy * dy < min_sq:
			return false
	return true


func _collect_thrall_excluded_tiles() -> Dictionary:
	var out: Dictionary = {}
	for lm_v in _get_array("scenic_landmarks"):
		if not (lm_v is Dictionary):
			continue
		var lm: Dictionary = lm_v as Dictionary
		var kind_s: String = str(lm.get("kind", ""))
		if not THRALL_EXCLUDED_LANDMARKS.has(kind_s):
			continue
		var lp: Vector2i = _as_vec2i(lm.get("pos", Vector2i(-1, -1)))
		if lp == Vector2i(-1, -1):
			continue
		out[lp] = true
		if kind_s in ["SLAG_CHANNEL", "SPILLWAY_GUTTER", "ORE_RAIL"]:
			var ldir: Vector2i = _cardinal_dir(_as_vec2i(lm.get("dir", Vector2i.ZERO), Vector2i.ZERO))
			var llen: int = clampi(int(lm.get("length", 1)), 1, 16)
			if ldir != Vector2i.ZERO and llen > 1:
				for k in range(1, llen):
					out[lp + ldir * k] = true

	# Mirror Diorama3DBuilder._build_seal_conduit_3d (3-tile conduit toward stairs_pos)
	var stairs_t: Vector2i = _as_vec2i(m.get("stairs_pos"))
	if stairs_t != Vector2i(-1, -1):
		for ob_v in _get_array("obstacles"):
			if not (ob_v is Dictionary):
				continue
			var ob: Dictionary = ob_v as Dictionary
			if bool(ob.get("destroyed", false)) or str(ob.get("kind", "")) != "SEAL_LOCK":
				continue
			var sl_p: Vector2i = _as_vec2i(ob.get("pos", Vector2i(-1, -1)))
			if sl_p == Vector2i(-1, -1):
				continue
			var to_exit := Vector2(float(stairs_t.x - sl_p.x), float(stairs_t.y - sl_p.y))
			var step_dir: Vector2i = Vector2i(signi(int(round(to_exit.x))), 0) if absf(to_exit.x) >= absf(to_exit.y) else Vector2i(0, signi(int(round(to_exit.y))))
			if step_dir == Vector2i.ZERO:
				step_dir = Vector2i(1, 0)
			var base_ev: int = _get_elev(sl_p)
			for k in range(3):
				var tp: Vector2i = sl_p + step_dir * k
				if not _is_in_bounds(tp) or _is_wall(tp) or _is_chasm(tp) or _get_elev(tp) != base_ev:
					break
				out[tp] = true

	# Bulky static decor_props (m.decor_props if stored, m.wow._decor_by_tile, and m.floor_nodes Sprite2D fallback)
	var raw_dp: Variant = m.get("decor_props")
	if raw_dp is Array:
		for dp_v in raw_dp as Array:
			if not (dp_v is Dictionary):
				continue
			var dp: Dictionary = dp_v as Dictionary
			var dk: String = str(dp.get("kind", "")).to_upper()
			if THRALL_EXCLUDED_DECOR_KINDS.has(dk):
				var dpos: Vector2i = _as_vec2i(dp.get("pos", Vector2i(-1, -1)))
				if dpos != Vector2i(-1, -1):
					out[dpos] = true

	var wow_v: Variant = m.get("wow")
	if wow_v != null and (wow_v is Object) and is_instance_valid(wow_v):
		var wow_obj: Object = wow_v as Object
		for dict_prop: String in ["_decor_by_tile", "decor_kind_by_tile"]:
			var raw_wd: Variant = wow_obj.get(dict_prop)
			if raw_wd is Dictionary:
				var wd: Dictionary = raw_wd as Dictionary
				for wdk_v in wd.keys():
					if THRALL_EXCLUDED_DECOR_KINDS.has(str(wd[wdk_v]).to_upper()):
						var wd_p: Vector2i = _as_vec2i(wdk_v)
						if wd_p != Vector2i(-1, -1):
							out[wd_p] = true

	var art_obj: Variant = m.get("art")
	var raw_fn: Variant = m.get("floor_nodes")
	if raw_fn is Dictionary and art_obj != null and (art_obj is Object) and is_instance_valid(art_obj):
		var art_o: Object = art_obj as Object
		var t_crate: Variant = art_o.get("decor_crate_tex")
		var t_barrels: Variant = art_o.get("decor_barrels_tex")
		var t_rack: Variant = art_o.get("decor_rack_tex")
		var t_ocart: Variant = art_o.get("decor_ore_cart_tex")
		var fn_d: Dictionary = raw_fn as Dictionary
		for fp_v in fn_d.keys():
			if not (fp_v is Vector2i) or not (fn_d[fp_v] is Array):
				continue
			for item in fn_d[fp_v] as Array:
				if is_instance_valid(item) and item is Sprite2D:
					var sp_tex: Texture2D = (item as Sprite2D).texture
					if sp_tex != null and ((t_ocart != null and sp_tex == t_ocart) or (t_crate != null and sp_tex == t_crate) or (t_barrels != null and sp_tex == t_barrels) or (t_rack != null and sp_tex == t_rack)):
						out[fp_v as Vector2i] = true
						break
	return out


func _compute_freed_step_aside_wpos(st_tile: Vector2i, st_w: Vector2, yaw_s: float, elev_s: int) -> Vector2:
	var offset_px: float = THRALL_FREED_OFFSET_M / SCALE_2D_TO_3D
	var fwd := Vector2(sin(yaw_s), cos(yaw_s))
	if fwd.length_squared() < 0.0001:
		fwd = Vector2(0.0, 1.0)
	else:
		fwd = fwd.normalized()
	var dirs: Array[Vector2] = [
		fwd,
		Vector2(fwd.y, -fwd.x),
		Vector2(-fwd.y, fwd.x),
		-fwd,
		Vector2(1.0, 0.0),
		Vector2(-1.0, 0.0),
		Vector2(0.0, 1.0),
		Vector2(0.0, -1.0),
	]
	for d: Vector2 in dirs:
		var cand_w: Vector2 = st_w + d * offset_px
		var probe_t: Vector2i = st_tile + _cardinal_dir(Vector2i(int(round(d.x)), int(round(d.y))))
		if _is_solid_floor_tile(probe_t) and _get_elev(probe_t) == elev_s and not _is_hot_casting_bed_tile(probe_t):
			return cand_w
	return st_w + fwd * minf(offset_px, 14.0)


func _find_safe_thrall_tile(origin: Vector2i, max_radius: int, reserved: Dictionary, spawn_tiles: Array[Vector2i], min_spawn_dist: float) -> Vector2i:
	if not _is_in_bounds(origin):
		return Vector2i(-1, -1)
	var visited: Dictionary = {origin: true}
	var q: Array[Vector2i] = [origin]
	var head: int = 0
	var orig_elev: int = _get_elev(origin)
	var fallback_south_wall: Vector2i = Vector2i(-1, -1)
	var fallback_any: Vector2i = Vector2i(-1, -1)
	while head < q.size():
		var cur: Vector2i = q[head]
		head += 1
		var d_m: int = absi(cur.x - origin.x) + absi(cur.y - origin.y)
		if d_m >= 1 and d_m <= max_radius and _is_safe_thrall_tile(cur, reserved, spawn_tiles, min_spawn_dist):
			if _get_elev(cur) == orig_elev:
				if not _is_wall(cur + Vector2i(0, 1)):
					return cur
				if fallback_south_wall == Vector2i(-1, -1):
					fallback_south_wall = cur
			elif fallback_any == Vector2i(-1, -1):
				fallback_any = cur
		if d_m >= max_radius:
			continue
		for d4: Vector2i in DIRS4:
			var np: Vector2i = cur + d4
			if _is_in_bounds(np) and not visited.has(np):
				visited[np] = true
				q.append(np)
	if fallback_south_wall != Vector2i(-1, -1):
		return fallback_south_wall
	return fallback_any


func _find_any_safe_thrall_tile(reserved: Dictionary, spawn_tiles: Array[Vector2i], existing: Array[Vector2i]) -> Vector2i:
	var mw: int = _get_int("map_w", 0)
	var mh: int = _get_int("map_h", 0)
	var best: Vector2i = Vector2i(-1, -1)
	var best_score: float = -1.0
	for y in range(1, maxi(1, mh - 1)):
		for x in range(1, maxi(1, mw - 1)):
			var p := Vector2i(x, y)
			if not _is_safe_thrall_tile(p, reserved, spawn_tiles, 2.0):
				continue
			var min_d: float = 999.0
			for ex: Vector2i in existing:
				min_d = minf(min_d, Vector2(float(p.x - ex.x), float(p.y - ex.y)).length())
			if min_d > best_score:
				best_score = min_d
				best = p
	return best


func _find_safe_corner(home: Vector2i, elev: int, reserved: Dictionary) -> Vector2i:
	var best_wall: Vector2i = home
	var best_wall_score: int = -1
	var best_open: Vector2i = home
	var best_open_score: int = -1

	for pass_i in range(2):
		var ignore_reserved: bool = (pass_i == 1)
		if ignore_reserved and (best_wall != home or best_open != home):
			break
		var visited: Dictionary = {home: true}
		var q: Array[Vector2i] = [home]
		var dist_map: Dictionary = {home: 0}
		var head: int = 0
		while head < q.size():
			var cur: Vector2i = q[head]
			head += 1
			var d: int = int(dist_map[cur])
			if d >= 1 and d <= 6:
				var walls_adj: int = 0
				var edge_adj: int = 0
				for d4: Vector2i in DIRS4:
					var adj: Vector2i = cur + d4
					if _is_wall(adj):
						walls_adj += 1
					elif _is_chasm(adj) or _get_elev(adj) != elev:
						edge_adj += 1
				if d >= 2 and d <= 5 and walls_adj > 0:
					var sc: int = walls_adj * 10 + d
					if sc > best_wall_score:
						best_wall_score = sc
						best_wall = cur
				else:
					var in_band: int = 12 if (d >= 2 and d <= 5) else 0
					var osc: int = in_band + edge_adj * 3 + d
					if osc > best_open_score:
						best_open_score = osc
						best_open = cur
			if d >= 6:
				continue
			for d4: Vector2i in DIRS4:
				var np: Vector2i = cur + d4
				if visited.has(np) or not _is_solid_floor_tile(np):
					continue
				if _get_elev(np) != elev or _is_hot_casting_bed_tile(np):
					continue
				if _bridge_tile_to_idx.has(np) or _get_dict("wooden_bridges").has(np):
					continue
				if not ignore_reserved and reserved.has(np) and np != home:
					continue
				visited[np] = true
				dist_map[np] = d + 1
				q.append(np)

	if best_wall != home:
		return best_wall
	return best_open


func _compute_thrall_path(start_t: Vector2i, goal_t: Vector2i, elev: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if start_t == goal_t or not _is_in_bounds(goal_t):
		return out
	var parent: Dictionary = {start_t: start_t}
	var q: Array[Vector2i] = [start_t]
	var head: int = 0
	var found: bool = false
	var expansions: int = 0
	while head < q.size() and expansions < 160:
		var cur: Vector2i = q[head]
		head += 1
		expansions += 1
		if cur == goal_t:
			found = true
			break
		for d4: Vector2i in DIRS4:
			var np: Vector2i = cur + d4
			if parent.has(np) or not _is_solid_floor_tile(np):
				continue
			if _get_elev(np) != elev:
				continue
			if _is_hot_casting_bed_tile(np) and np != goal_t:
				continue
			parent[np] = cur
			q.append(np)
	if not found:
		return out
	var step_t: Vector2i = goal_t
	while step_t != start_t:
		out.append(step_t)
		step_t = parent[step_t] as Vector2i
	out.reverse()
	return out


func _pick_open_facing_yaw(tile: Vector2i, toward: Vector2i) -> float:
	if toward != Vector2i(-1, -1) and toward != tile:
		return _yaw_toward_tile(tile, toward)
	for d4: Vector2i in DIRS4:
		if _is_solid_floor_tile(tile + d4):
			return atan2(float(d4.x), float(d4.y))
	return 0.0


func _yaw_toward_tile(from_t: Vector2i, to_t: Vector2i) -> float:
	var dx: float = float(to_t.x - from_t.x)
	var dy: float = float(to_t.y - from_t.y)
	if dx * dx + dy * dy < 0.0001:
		return 0.0
	return atan2(dx, dy)


func _entity_in_tile_list(e: Dictionary, tiles: Array[Vector2i]) -> bool:
	var ep: Vector2i = _as_vec2i(e.get("pos", Vector2i(-99, -99)))
	var sz_t: int = maxi(1, int(e.get("size_tiles", 1)))
	var ew: Vector2 = _ent_wpos(e)
	var tol_sq: float = (0.85 * TILE_SIZE) * (0.85 * TILE_SIZE)
	for tp: Vector2i in tiles:
		if tp.x >= ep.x and tp.x < ep.x + sz_t and tp.y >= ep.y and tp.y < ep.y + sz_t:
			return true
		if ew.distance_squared_to(_grid_to_world(tp)) <= tol_sq:
			return true
	return false


func _cmp_vec2i_yx(a: Vector2i, b: Vector2i) -> bool:
	if a.y != b.y:
		return a.y < b.y
	return a.x < b.x


# ==============================================================================
# Safe Host / Subsystem / Math Helpers (mirrors FoundryWowSystem conventions)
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


func _get_living_vfx() -> Node3D:
	var d3: Node3D = _get_diorama()
	if d3 == null:
		return null
	var raw_v: Variant = d3.call("get_living_vfx") if d3.has_method("get_living_vfx") else d3.get_node_or_null("FoundryThralls3D")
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


func _get_sfx() -> Node:
	if m == null or not is_instance_valid(m):
		return null
	var raw_s: Variant = m.get("sfx")
	if is_instance_valid(raw_s) and raw_s is Node:
		return raw_s as Node
	return null


func _get_realtime() -> Variant:
	if m == null or not is_instance_valid(m):
		return null
	var rt: Variant = m.get("realtime")
	if rt != null and (rt is Object) and is_instance_valid(rt):
		return rt
	var rt2: Variant = m.get("rt_ctrl")
	if rt2 != null and (rt2 is Object) and is_instance_valid(rt2):
		return rt2
	return null


func _get_entity_rig3d(ent: Dictionary) -> Node:
	if ent.is_empty():
		return null
	if m != null and is_instance_valid(m) and m.has_method("get_entity_rig3d"):
		var raw_mr: Variant = m.call("get_entity_rig3d", ent)
		if is_instance_valid(raw_mr) and raw_mr is Node:
			return raw_mr as Node
	var raw_r: Variant = ent.get("rig3d")
	if is_instance_valid(raw_r) and raw_r is Node:
		return raw_r as Node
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


func _get_dict(prop: String) -> Dictionary:
	if m == null or not is_instance_valid(m):
		return {}
	var raw: Variant = m.get(prop)
	if raw is Dictionary:
		return raw as Dictionary
	return {}


func _get_array(prop: String) -> Array:
	if m == null or not is_instance_valid(m):
		return []
	var raw: Variant = m.get(prop)
	if raw is Array:
		return raw as Array
	return []


func _get_entities() -> Array:
	return _get_array("entities")


func _get_player_ent() -> Dictionary:
	return _get_dict("player_ent")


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
	if bool(ent.get("is_overseer", false)) or bool(ent.get("is_vip", false)) or bool(ent.get("is_boss", false)):
		return true
	if str(ent.get("id", "")) == "overseer_vip":
		return true
	return str(ent.get("name", "")).contains("Kael")


func _find_living_overseer() -> Dictionary:
	for e_v in _get_entities():
		if e_v is Dictionary:
			var e: Dictionary = e_v as Dictionary
			if _is_overseer_ent(e) and int(e.get("hp", 0)) > 0 and not bool(e.get("dead_handled", false)):
				return e
	return {}


func _count_locked_seal_locks() -> int:
	if m != null and is_instance_valid(m) and m.has_method("get_locked_seal_locks"):
		var raw_l: Variant = m.call("get_locked_seal_locks")
		if raw_l is Array:
			return (raw_l as Array).size()
	var cnt: int = 0
	for ob_v in _get_array("obstacles"):
		if ob_v is Dictionary:
			var ob: Dictionary = ob_v as Dictionary
			if str(ob.get("kind", "")) == "SEAL_LOCK" and not bool(ob.get("destroyed", false)) and not bool(ob.get("is_open", false)):
				cnt += 1
	return cnt


func _ent_uid(ent: Dictionary) -> String:
	var eid: String = str(ent.get("id", ""))
	if eid != "":
		return eid
	if str(ent.get("kind", "")) == "PLAYER":
		return "player"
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


func _is_tile_blocked_by_obstacle(p: Vector2i) -> bool:
	for ob_v in _get_array("obstacles"):
		if not (ob_v is Dictionary):
			continue
		var ob: Dictionary = ob_v as Dictionary
		if bool(ob.get("destroyed", false)):
			continue
		if _as_vec2i(ob.get("pos", Vector2i(-99, -99))) != p:
			continue
		var ok: String = str(ob.get("kind", ""))
		if ok in ["WINCH_GATE", "SLAG_SEALED_GATE"] and not bool(ob.get("is_open", false)):
			return true
		if ok in ["FORGE_PISTON", "BELLOWS_DAMPER"]:
			return true
	return false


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


func _find_nearest_solid_nonbridge_floor(origin: Vector2i, max_radius: int) -> Vector2i:
	var wb_d: Dictionary = _get_dict("wooden_bridges")
	for r in range(1, max_radius + 1):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dy) != r:
					continue
				var cand: Vector2i = origin + Vector2i(dx, dy)
				if _is_solid_floor_tile(cand) and not wb_d.has(cand) and not _bridge_tile_to_idx.has(cand):
					return cand
	return _find_nearest_solid_floor(origin, max_radius)


func _is_hot_casting_bed_tile(p: Vector2i) -> bool:
	if _temp_casting_beds.has(p) and float(_temp_casting_beds[p]) > 0.0:
		return true
	var wow_v: Variant = m.get("wow")
	if wow_v != null and (wow_v is Object) and is_instance_valid(wow_v) and (wow_v as Object).has_method("is_hot_casting_bed"):
		if bool((wow_v as Object).call("is_hot_casting_bed", p)):
			return true
	return _get_dict("hot_casting_beds").has(p) and not _get_dict("quenched_casting_beds").has(p)


func _is_permanent_casting_bed(p: Vector2i) -> bool:
	if m != null and is_instance_valid(m) and m.has_method("is_permanent_casting_bed"):
		return bool(m.call("is_permanent_casting_bed", p))
	return false


func _is_tile_wet(p: Vector2i) -> bool:
	return str(_get_dict("surfaces").get(p, "")) == "WET" or _get_dict("wet_film").has(p)


func _is_actor_wet(ent: Dictionary) -> bool:
	if bool(ent.get("wet", false)):
		return true
	if _is_player_ent(ent) and _get_int("wet_boot_steps", 0) > 0:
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


func _set_surface_safe(p: Vector2i, kind: String) -> void:
	if not _is_solid_floor_tile(p):
		return
	if m.has_method("_set_surface"):
		m.call("_set_surface", p, kind)
	else:
		_get_dict("surfaces")[p] = kind


func _damage_entity(ent: Dictionary, dmg: int, color: Color, label_txt: String, is_kinetic: bool = false) -> void:
	if m != null and is_instance_valid(m) and m.has_method("_damage_entity"):
		m.call("_damage_entity", ent, dmg, color, label_txt, is_kinetic)
	else:
		ent["hp"] = int(ent.get("hp", 0)) - dmg


func _push_entity(ent: Dictionary, dir: Vector2i, speed_px: float, steps_tb: int, force_lvl: int = 3) -> void:
	if ent.is_empty() or dir == Vector2i.ZERO:
		return
	var rt: Variant = _get_realtime()
	if _get_bool("realtime_mode", false) and rt != null and (rt is Object) and (rt as Object).has_method("apply_impulse"):
		var dv := Vector2(float(dir.x), float(dir.y)).normalized()
		(rt as Object).call("apply_impulse", ent, dv * speed_px, force_lvl)
	elif m.has_method("_slide_entity"):
		m.call("_slide_entity", ent, dir, steps_tb, 0, force_lvl)


func _spawn_popup(tile: Vector2i, text: String, color: Color) -> void:
	if m != null and is_instance_valid(m) and m.has_method("_spawn_popup"):
		m.call("_spawn_popup", tile, text, color)


func _register_combo(label: String) -> void:
	if m == null or not is_instance_valid(m) or _get_int("_autonomous_env_depth", 0) > 0:
		return
	_chains_triggered += 1
	var combo_obj: Variant = m.get("combo")
	if combo_obj != null and (combo_obj is Object) and is_instance_valid(combo_obj) and (combo_obj as Object).has_method("register_link"):
		(combo_obj as Object).call("register_link", label)


func _trigger_hitstop(duration_sec: float) -> void:
	if m != null and is_instance_valid(m) and m.has_method("trigger_hitstop"):
		m.call("trigger_hitstop", duration_sec)


func _add_camera_nudge(dir_2d: Vector2, strength_px: float) -> void:
	var d3: Node3D = _get_diorama()
	if d3 != null and d3.has_method("add_camera_nudge"):
		d3.call("add_camera_nudge", dir_2d, strength_px)


func _add_shake(strength: float) -> void:
	if m == null or not is_instance_valid(m):
		return
	var cur: float = _get_float("shake_strength", 0.0)
	if strength > cur and "shake_strength" in m:
		m.set("shake_strength", strength)


func _trigger_chain_sway(origin3: Vector3, strength: float = 1.0) -> void:
	var d3: Node3D = _get_diorama()
	if d3 != null and d3.has_method("trigger_chain_sway"):
		d3.call("trigger_chain_sway", origin3, strength)
		return
	var vfx_n: Node3D = _get_wow_vfx()
	if vfx_n != null and vfx_n.has_method("trigger_chain_sway"):
		vfx_n.call("trigger_chain_sway", origin3, strength)


func _mark_player_acted(tile: Vector2i, radius: int) -> void:
	if m != null and is_instance_valid(m) and m.has_method("mark_player_acted"):
		m.call("mark_player_acted", tile, radius)


func _play_sfx(cue_id: String, vol_db: float = -6.5, pitch: float = 1.0, force: bool = false) -> void:
	var sfx_n: Node = _get_sfx()
	if sfx_n != null and sfx_n.has_method("play"):
		sfx_n.call("play", cue_id, vol_db, pitch, force)


func _play_sfx_at(cue_id: String, wpos: Vector2, vol_db: float = -6.5, pitch: float = 1.0, force: bool = false) -> void:
	var sfx_n: Node = _get_sfx()
	if sfx_n != null and sfx_n.has_method("play_at"):
		sfx_n.call("play_at", cue_id, wpos, vol_db, pitch, force)


func _play_cue_at(cue_id: String, wpos: Vector2, opts: Dictionary = {}) -> void:
	var sfx_n: Node = _get_sfx()
	if sfx_n != null and sfx_n.has_method("play_cue"):
		sfx_n.call("play_cue", cue_id, wpos, opts)


func _stop_all_pour_loops(fade_sec: float = 0.14) -> void:
	if _active_pour_loops.is_empty():
		return
	var sfx_n: Node = _get_sfx()
	if sfx_n != null and sfx_n.has_method("stop_loop"):
		for sid_v in _active_pour_loops.keys():
			sfx_n.call("stop_loop", str(sid_v), fade_sec)
	_active_pour_loops.clear()


func _elev_delta_from_player(tile: Vector2i) -> int:
	var pe: Dictionary = _get_player_ent()
	if pe.is_empty():
		return 0
	return _get_elev(tile) - _get_elev(_as_vec2i(pe.get("pos", tile)))
