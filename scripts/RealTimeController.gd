extends RefCounted
class_name RealTimeController

const HeroApexSystemScript = preload("res://scripts/HeroApexSystem.gd")
const CombatFootsiesScript = preload("res://scripts/CombatFootsies.gd")
const MartialComboSystemScript = preload("res://scripts/MartialComboSystem.gd")
const CombatMathScript = preload("res://scripts/CombatMath.gd")
const ProgressionSys = preload("res://scripts/ProgressionSystem.gd")

## Kinetic Crucible v2.0 — 60 FPS Real-Time Action-Physics Engine
## Dark Messiah × Hitman × Noita × Max Payne:
##   - WASD continuous 60 FPS movement with corner-slide doorway assist, ramps & cliff collision
##   - Space Universal Momentum Jump (straight up when standing, parabolic momentum arc when moving; zero i-frames)
##   - LMB Quick Melee Cleave + Projectile Parry-Deflect
##   - RMB "Dark Messiah" Kinetic Kick launching foes, Oil Casks, Boulders & Braziers with continuous vel
##   - 1-8 Instant Cursor-Cast Elemental Spells (real-time cooldowns, mid-flight Bullet-Time combos!)
##   - Q Hitman Slag Coin Lure (pulls UNWARY patrols to investigate any trap/puddle/ledge!)
##   - E Smart Interact & Universal Kick (kick Boulders, overturn/kick Oil Casks & Braziers, open Doors, use Shrines/Winches, kick foes)
##   - Hold Shift Crucible Focus: 0.2x Bullet-Time Slow-Mo + Hitman Instinct room-link overlay

const TILE_SIZE := 48.0
const PLAYER_SPEED := 200.0
const JUMP_COOLDOWN := 0.35
const MELEE_COOLDOWN := 0.30
const MELEE_REACH := 72.0
const KICK_COOLDOWN := 0.38
const KICK_REACH := 82.0
const LURE_COOLDOWN := 1.60
const INTERACT_REACH := 78.0
const KINETIC_MAX_SUBSTEP_PX: float = 12.0
const KINETIC_MAX_SUBSTEPS: int = 24
const MAX_KINETIC_BOUNCES: int = 6

var m: Node2D

# Crucible Focus (0.2x Bullet-Time + Hitman Instinct)
var focus_energy: float = 100.0
var focus_max: float = 100.0
var focus_active: bool = false
var _was_focus_active: bool = false
var focus_blend: float = 0.0
var time_scale: float = 1.0

# Player Action Timers & Universal Momentum Jump State
var jump_cd: float = 0.0
var jump_land_settle_t: float = 0.0
var jump_active: bool = false
var jump_from_standstill: bool = false
var jump_launch_speed: float = 0.0
var jump_crossed_chasm: bool = false
var jump_last_safe_pos: Vector2 = Vector2.ZERO
var jump_last_safe_tile: Vector2i = Vector2i.ZERO
var _jump_aim_locked_dir: Vector2 = Vector2.ZERO
var iframe_timer: float = 0.0
var graze_slow_timer: float = 0.0
var adrenaline_slow_timer: float = 0.0
var adrenaline_target_scale: float = 0.42
var graze_cd: float = 0.0
var melee_cd: float = 0.0
var kick_cd: float = 0.0
var lure_cd: float = 0.0
var ability_cd_sec: Dictionary = {} # ability_id -> float seconds

# Aim & World Prompts
var aim_world: Vector2 = Vector2.ZERO
var aim_dir: Vector2 = Vector2.RIGHT
var _mouse_aim_locked_until_move: bool = false
var _spawn_mouse_screen: Vector2 = Vector2.ZERO
var _spawn_default_aim_world: Vector2 = Vector2.ZERO
var aim_reticle: Node2D = null
var interact_prompt: Label = null
var kick_preview_line: Line2D = null
var kick_preview_lbl: Label = null
var armed_ability: Dictionary = {}
var armed_is_belt: bool = false
var rmb_ability: Dictionary = {}
var rmb_is_belt: bool = false
var rmb_preview_timer: float = 0.0
var spell_preview_line: Line2D = null
var spell_preview_lbl: Label = null

# Simulation Accumulators
var sim_time: float = 0.0
var _fluid_micro_wake_cd: float = 0.0
var _pending_fluid_micro_wake: bool = false
var _pending_fluid_micro_origin: Vector2i = Vector2i(-1, -1)
var fluid_accum: float = 0.0
var aqueduct_flow_accum: float = 0.0
var fire_accum: float = 0.0
var hazard_accum: float = 0.0
var flume_ride_active: bool = false
var flume_ride_t: float = 0.0
var flume_ride_dur: float = 1.95
var flume_ride_points: Array[Vector2] = []
var flume_ride_elevs: Array[float] = []
var flume_ride_landing: Vector2i = Vector2i.ZERO
var flume_ride_data: Dictionary = {}
var flume_glint_emitted: bool = false
var flume_catch_window_active: bool = false
var flume_catch_prompt: String = ""
var flume_diverted_secret: bool = false
var flume_foam_accum: float = 0.0
var flume_ride_cd: float = 0.0
var entity_flume_rides: Array[Dictionary] = [] # Active prop/guard rides down Endless Waterfall Flumes!
var aim_high_ground_tiers: int = 0
var aim_high_ground_label: String = ""
var combo_idle_timer: float = 0.0
var last_combo_count: int = 0
var fov_last_tile: Vector2i = Vector2i(-999, -999)
var step_sfx_accum: float = 0.0
var step_dust_count: int = 0
var _audio_env_accum: float = 0.12
var _alert_stinger_cd: float = 0.0
var _flume_loop_active: bool = false
var _channel_loop_active: bool = false
var _fire_loop_active: bool = false
var _boulder_loop_active: bool = false
var _jump_peak_z: float = 0.0
var _passby_bolt_cd: float = 0.0
var _passby_heavy_cd: float = 0.0
var hud_sync_accum: float = 0.0
var instinct_refresh_accum: float = 0.0
var _preview_refresh_accum: float = 0.0
var _hover_refresh_accum: float = 0.0
var _last_hover_mouse_w: Vector2 = Vector2(-99999.0, -99999.0)

# Active Real-Time Projectiles & Dynamic Overlays
var projectiles: Array[Dictionary] = []
var telegraph_nodes: Array[Node] = []
var instinct_nodes: Array[Node] = []
var pair_hit_cd: Dictionary = {} # "idA|idB" -> float seconds remaining
var nav_version: int = 1
var last_kick_preview: Dictionary = {}
var _precision_jump_preview: Dictionary = {"active": false}
var _near_platform_or_chasm: bool = false
var _prec_preview_accum: float = 0.0
var active_flood_currents: Array[Dictionary] = []

# Deliberate Strategic Action Channeling (Seal Lock Valve 1.25s & Descent Hatch Unlatch 1.45s)
const SEAL_LOCK_CRANK_DUR := 1.25
const EXIT_HATCH_UNLATCH_DUR := 1.45
var active_channel_kind: String = "" # "" | "SEAL_LOCK" | "EXIT_HATCH"
var active_channel_t: float = 0.0
var active_channel_dur: float = 1.25
var active_channel_pos: Vector2i = Vector2i(-1, -1)
var active_channel_obs_id: String = ""

# 4-Hero Core Mechanics & Resource State
var torvald_momentum: float = 0.0        # 0..100% Physical Inertia mirror (synced from footsies)
var lmb_held: bool = false
var lmb_charging: bool = false
var lmb_charge_t: float = 0.0
var guard_active: bool = false
var guard_hold_t: float = 0.0
var parry_window_t: float = 0.0
var parry_cd: float = 0.0
var guard_lockout_t: float = 0.0
var warcry_brace_t: float = 0.0
var warcry_parry_bonus_s: float = 0.0
var _pending_aftershocks: Array = []     # Deterministic delayed tremor entries (zero SceneTreeTimers!)
var _ram_active_t: float = 0.0
var _ram_dir: Vector2 = Vector2.ZERO
var _ram_hit_ids: Dictionary = {}
var _ram_morph: String = ""
var _ram_supercharged: bool = false
var _last_parry_riposte_t: float = 0.0
var _ram_cleave_prime_t: float = 0.0
var _lmb_sweet_glint_emitted: bool = false
var _lmb_sweet_glint_cleared: bool = false
var _inertia_super_glint_emitted: bool = false
var _inertia_trail_cd: float = 0.0
var _charge_coil_loop_active: bool = false
var _fp_swing_t: float = 0.0
var _fp_swing_dur: float = 0.24
var _fp_swing_dir: float = 1.0
var _fp_swing_heavy: bool = false
var _fp_parry_flash_t: float = 0.0
var player_arc_height_z: float = 0.0     # 3D parabolic jump height (Universal Jump & Nyx Vault-Kick)
var player_arc_vel_z: float = 0.0
var jump_takeoff_deck_z: float = 0.0     # Deck elevation (m) at Space Jump takeoff (0.0 from floor, 0.42 from SAW_TRACK)
var player_move_hold_t: float = 0.0      # Continuous WASD hold duration for composed 2-gear step-to-sprint takeoff curve
var _prev_move_dir: Vector2 = Vector2.ZERO
var _player_was_moving_input: bool = false
var _cut_plant_cd: float = 0.0           # Cooldown between high-speed 180-deg sprint cut-plant impulses
var _kick_runup_vel: Vector2 = Vector2.ZERO          # True realized approach velocity for Running Kicks (blocks wall-grinding cheese)
var _kick_runup_t: float = 0.0                       # 0.20s foot-plant grace window so tapping [E] right on arrival keeps full sprint speed
var _last_stepped_player_vel: Vector2 = Vector2.ZERO
var _has_stepped_player_move: bool = false
var _zipline_anim_active: bool = false
var _zipline_anim_t: float = 0.0
var apex = null                          # Modular HeroApexSystem (TorvaldTech, NyxTech, VesperTech, SeraphinaTech)
var footsies = null                      # Balanced SC2 + Street Fighter CombatFootsies module (exposed for inspection/tests)
var martial_combos = null                # Universal 4-button / 5-pattern MartialComboSystem (enabled for Torvald first)
var _active_swing_lock_t: float = 0.0    # Brief post-attack commitment window shaved on hit-confirm / SC2 move-cancel
var _last_swing_verb: String = ""        # "MELEE" | "KICK" | ""
var _draining_input_buffer: bool = false # Re-entrancy guard while draining 115ms input buffer
var active_tethers: Array = []           # [{"a_id": String, "b_id": String, "ttl": float, "line": Line2D}]
var ricochet_wards: Array = []           # [{"pos": Vector2i, "wpos": Vector2, "ttl": float, "node": Node2D}]
var _tether_propagating: bool = false
var _wasd_latch_timer: float = 0.0
var _wasd_latch_world_vec: Vector2 = Vector2.ZERO
var _wasd_latch_raw_key: Vector2 = Vector2.ZERO
var _last_step_world_move_vec: Vector2 = Vector2.ZERO
var _last_step_raw_move_key: Vector2 = Vector2.ZERO
var _fp_magnet_deg: float = 0.0
var _fp_magnet_target: Dictionary = {}
var _fp_chasm_edge_warn: float = 0.0
var _fp_chasm_edge_sfx_cd: float = 0.0
var _voice_slam_cd: float = 0.0
var _voice_parry_cd: float = 0.0
var _last_prowl_quiet_sfx: int = -1
const _NAV_DIRS_8: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
]
const _NAV_DIRS_4: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
]
const _NAV_REPATH_BUDGET_PER_FRAME := 2
var _frame_repath_budget: int = _NAV_REPATH_BUDGET_PER_FRAME

# Flat PackedByteArray A* nav-grid constants & reusable scratch buffers (eliminates Dictionary hashing in A*!)
const _NF_HARD_BLOCK := 1
const _NF_CLOSED_DOOR := 2
const _NF_IMMOV_PROP := 4
const _NF_MOV_PROP := 8
const _NF_BURNING := 16
const _NF_ACID := 32
const _NF_AIR_GAS := 64
const _NF_CHASM_ADJ := 128

var _nav_static_sig: String = ""
var _nav_static_flags: PackedByteArray = PackedByteArray()
var _nav_static_elev_ramp: PackedByteArray = PackedByteArray()
var _astar_closed: PackedByteArray = PackedByteArray()
var _astar_g: PackedFloat32Array = PackedFloat32Array()
var _astar_parent: PackedInt32Array = PackedInt32Array()

func _init(host: Node2D) -> void:
	m = host
	apex = HeroApexSystemScript.new(self, m)
	footsies = CombatFootsiesScript.new()
	martial_combos = MartialComboSystemScript.new(self, m)

func cleanup() -> void:
	_stop_charge_coil_loop()
	sim_time = 0.0
	_fluid_micro_wake_cd = 0.0
	_pending_fluid_micro_wake = false
	_pending_fluid_micro_origin = Vector2i(-1, -1)
	adrenaline_slow_timer = 0.0
	graze_slow_timer = 0.0
	adrenaline_target_scale = 0.42
	time_scale = 1.0
	Engine.time_scale = 1.0
	_zipline_anim_active = false
	_zipline_anim_t = 0.0
	_clear_tethers_and_wards()
	if apex != null and apex.has_method("cleanup"):
		apex.cleanup()
	apex = null
	if martial_combos != null and martial_combos.has_method("cleanup"):
		martial_combos.cleanup()
	martial_combos = null
	if footsies != null and footsies.has_method("reset_floor_state"):
		footsies.reset_floor_state()
	footsies = null
	m = null

func mark_nav_dirty() -> void:
	nav_version += 1

func is_player_invulnerable() -> bool:
	return iframe_timer > 0.0

func is_player_airborne() -> bool:
	if m != null and m.living != null and not m.player_ent.is_empty() and m.living.is_crane_swing_active(m.player_ent):
		return true
	return jump_active or player_arc_height_z > 0.0001 or player_arc_vel_z > 0.0

func get_precision_jump_preview() -> Dictionary:
	return _precision_jump_preview

func is_near_moving_platform_or_chasm() -> bool:
	return _near_platform_or_chasm

func get_fp_weapon_state() -> Dictionary:
	var ch01: float = clampf((lmb_charge_t - 0.16) / 0.26, 0.0, 1.0) if lmb_charging else 0.0
	var is_sw: bool = (lmb_charging and lmb_charge_t >= 0.42 and lmb_charge_t <= 0.62)
	var move01: float = 0.0
	if m != null and not m.player_ent.is_empty() and not is_player_airborne():
		var pvel: Vector2 = m.player_ent.get("vel", Vector2.ZERO)
		move01 = clampf(pvel.length() / maxf(PLAYER_SPEED, 1.0), 0.0, 1.0)
	return {
		"hero_id": _get_active_hero_id(),
		"swing_t": _fp_swing_t,
		"swing_dur": _fp_swing_dur,
		"swing_dir": _fp_swing_dir,
		"swing_heavy": _fp_swing_heavy,
		"charge_01": ch01,
		"sweet_spot": is_sw,
		"guard_active": guard_active,
		"parry_flash_t": _fp_parry_flash_t,
		"move_01": move01,
	}

func is_crosshair_on_target() -> bool:
	if m == null or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return false
	var pw: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
	var pe: int = m._get_elev(m.player_ent["pos"])
	var aim_n: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	var m_reach: float = float(_pstat("melee_reach", MELEE_REACH)) + 16.0
	for ent in m.entities:
		if ent == m.player_ent or int(ent.get("hp", 0)) <= 0 or ent.get("kind") != "MONSTER":
			continue
		if absi(pe - m._get_elev(ent["pos"])) >= 2:
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var er: float = _get_body_radius(ent)
		var d_p: float = ew.distance_to(pw)
		if d_p > m_reach + er:
			continue
		var to_e: Vector2 = ew - pw
		var aligned: bool = (d_p < 18.0 or (to_e / maxf(d_p, 0.001)).dot(aim_n) >= 0.72)
		var near_aim: bool = (ew.distance_to(aim_world) <= er + 28.0)
		if (aligned or near_aim) and _has_world_los(pw, ew):
			return true
	var inter: Dictionary = _find_nearest_interactable()
	if not inter.is_empty():
		var iw: Vector2 = inter.get("wpos", _tile_center(inter.get("pos", Vector2i.ZERO)))
		var di: float = iw.distance_to(pw)
		if di <= 28.0 or iw.distance_to(aim_world) <= 44.0 or ((iw - pw) / maxf(di, 0.001)).dot(aim_n) >= 0.55:
			return true
	return false

func _get_zoom_precision_factor() -> float:
	if m != null and m.has_method("get_zoom_precision_factor"):
		return clampf(float(m.call("get_zoom_precision_factor")), 0.0, 1.0)
	return 0.0

static func _elev_to_y3(elev: int) -> float:
	if elev <= 0:
		return 0.0
	return float(clampi(elev, 0, 4)) * 1.15

func _get_entity_y3(ent: Dictionary) -> float:
	if ent.is_empty():
		return 0.0
	if ent.has("y3_override"):
		return float(ent["y3_override"])
	var base_y3: float
	if str(ent.get("platform_id", "")) != "":
		base_y3 = float(ent.get("platform_base_y3", _elev_to_y3(m._get_elev(ent.get("pos", Vector2i.ZERO))) if m != null else 0.0))
	elif bool(ent.get("platform_jump_active", false)) and ent.has("platform_jump_y3"):
		base_y3 = float(ent.get("platform_jump_y3", 0.0))
	else:
		var ep: Vector2i = ent.get("pos", Vector2i.ZERO)
		var el: int = m._get_elev(ep) if m != null else 1
		if m != null and m.chasms.has(ep) and ent.has("last_solid_tile"):
			el = m._get_elev(ent["last_solid_tile"])
		base_y3 = _elev_to_y3(el)
	return base_y3 + float(ent.get("height_z", 0.0))

func is_player_clearing_floor() -> bool:
	if m != null and m.living != null and not m.player_ent.is_empty() and m.living.is_crane_swing_active(m.player_ent):
		return true
	return maxf(0.0, player_arc_height_z - jump_takeoff_deck_z) > float(CombatFootsiesScript.BALANCE["jump_floor_clear_z"])

func trigger_adrenaline_beat(duration_sec: float = 0.28, target_scale: float = 0.42) -> bool:
	if m == null or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return false
	if bool(m.get("reduced_motion_enabled")):
		return false
	var dur_c: float = clampf(duration_sec, 0.25, 0.35)
	var scale_c: float = clampf(target_scale, 0.25, 0.75)
	if adrenaline_slow_timer > 0.0:
		adrenaline_target_scale = minf(adrenaline_target_scale, scale_c)
	else:
		adrenaline_target_scale = scale_c
	adrenaline_slow_timer = maxf(adrenaline_slow_timer, dur_c)
	graze_slow_timer = maxf(graze_slow_timer, dur_c)
	return true

func trigger_fluid_micro_wake(origin: Vector2i = Vector2i(-1, -1)) -> void:
	if m == null:
		return
	if _fluid_micro_wake_cd > 0.0:
		return
	_pending_fluid_micro_wake = true
	_pending_fluid_micro_origin = origin

func trigger_phantom_graze(source_w: Vector2 = Vector2.ZERO) -> bool:
	if graze_cd > 0.0 or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return false
	graze_cd = 0.32
	trigger_adrenaline_beat(0.30, 0.34)
	refund_focus(35.0)
	m.combo.register_link("PHANTOM GRAZE")
	var pp: Vector2i = m.player_ent["pos"]
	var pw: Vector2 = m.player_ent.get("wpos", _tile_center(pp))
	if m.sfx != null:
		m.sfx.play_at("parry", source_w if source_w != Vector2.ZERO else pw, -7.5, 1.28, true)
		m.sfx.play_cue("dash_whip", pw, {"spatial": false, "intensity": 0.90})
	m._spawn_shockwave(pp, 130.0, Color(0.28, 0.88, 1.0, 0.62), 0.016)
	m._spawn_hit_sparks(pp, Color("#67e8f9"), 10)
	m._spawn_popup(pp, "⚡ PHANTOM GRAZE!", Color("#67e8f9"))
	if m.ui != null and m.ui.has_method("trigger_portrait_expression"):
		m.ui.trigger_portrait_expression("GRAZE", 1.0)
	if apex != null and apex.nyx != null:
		apex.nyx.on_phantom_graze()
	return true

func get_ability_cd_sec(aid: String) -> float:
	return float(ability_cd_sec.get(aid, 0.0))

func refund_focus(amt: float) -> void:
	focus_energy = minf(focus_max, focus_energy + amt)

func shave_cooldowns(sec: float) -> void:
	for k in ability_cd_sec.keys().duplicate():
		var nr: float = float(ability_cd_sec[k]) - sec
		if nr <= 0.01:
			ability_cd_sec.erase(k)
		else:
			ability_cd_sec[k] = nr

func shave_active_rmb_cooldown(sec: float) -> void:
	if sec <= 0.0:
		return
	ensure_valid_rmb_binding(true)
	if rmb_ability.is_empty() or rmb_is_belt:
		return
	var aid: String = str(rmb_ability.get("id", ""))
	if aid == "" or not ability_cd_sec.has(aid):
		return
	var nr: float = float(ability_cd_sec[aid]) - sec
	if nr <= 0.02:
		ability_cd_sec.erase(aid)
	else:
		ability_cd_sec[aid] = nr

func discount_spell_cooldown_fraction(spell_id: String, frac: float) -> void:
	if spell_id == "" or frac <= 0.0 or not ability_cd_sec.has(spell_id):
		return
	var cur_cd: float = float(ability_cd_sec[spell_id])
	var nr: float = cur_cd * clampf(1.0 - frac, 0.10, 1.0)
	if nr <= 0.04:
		ability_cd_sec.erase(spell_id)
	else:
		ability_cd_sec[spell_id] = nr

func _pstat(key: String, fallback: Variant) -> Variant:
	if m != null and not m.hero_profile.is_empty() and m.hero_profile.has(key):
		return m.hero_profile[key]
	return fallback

func _get_active_hero_id() -> String:
	if m != null:
		if not m.hero_data.is_empty() and str(m.hero_data.get("id", "")) != "":
			return str(m.hero_data["id"])
		if not m.hero_profile.is_empty() and str(m.hero_profile.get("id", "")) != "":
			return str(m.hero_profile["id"])
	var qid: String = str(_pstat("quirk_id", ""))
	match qid:
		"EARTHBREAKER": return "crag_forge"
		"VEIL_STEP": return "night_veil"
		"ALCHEMIST_SAPPER": return "cinder_pact"
		"CHRONOS_ARCHITECT": return "rime_court"
	return ""

func _get_player_weapon_cat() -> String:
	if m != null and not m.hero_data.is_empty():
		for eq_v in m.hero_data.get("equipment", []):
			if eq_v is Dictionary and str(eq_v.get("slot", "")) == "WEAPON":
				match str(eq_v.get("weaponCategory", "")).to_upper():
					"AXE_MACE", "MAUL": return "MAUL"
					"DAGGER", "DIRK": return "DIRK"
					"BELLOWS": return "BELLOWS"
					"POLEARM", "STAFF": return "STAFF"
	match _get_active_hero_id():
		"crag_forge": return "MAUL"
		"night_veil": return "DIRK"
		"cinder_pact": return "BELLOWS"
		"rime_court": return "STAFF"
	return "MAUL"

func _get_entity_hit_material(ent: Dictionary) -> String:
	if ent.is_empty():
		return "FLESH"
	if int(ent.get("brittle_turns", 0)) > 0 or bool(ent.get("frozen", false)):
		return "ICE"
	if int(ent.get("armor", 0)) >= 2 or bool(ent.get("metal_conductor", false)):
		return "ARMOR"
	var pk_m: String = str(ent.get("prop_kind", ""))
	if pk_m in ["BOULDER", "CRUMBLING_PILLAR"]:
		return "STONE"
	if pk_m == "FORGE_ANVIL":
		return "IRON"
	if pk_m in ["OIL_CASK", "BARREL", "CRATE", "WOOD"] or str(ent.get("material", "")).to_upper() == "WOOD":
		return "WOOD"
	return "FLESH"

func _elev_delta_from_player(tp: Vector2i) -> int:
	if m == null or m.player_ent.is_empty():
		return 0
	return m._get_elev(tp) - m._get_elev(m.player_ent.get("pos", Vector2i.ZERO))

func _try_play_chain_escalation(mass: float, speed: float, pos_w: Vector2) -> void:
	if m == null or m.sfx == null or m.combo == null:
		return
	var cc: int = int(m.combo.chain_count)
	if cc >= 2:
		var energy_norm: float = clampf(mass * speed / 520.0, 0.25, 1.0)
		m.sfx.play_chain_escalation(cc, pos_w, energy_norm)

func _resolve_audio_surface(tile: Vector2i, raw_surf: String, on_metal: bool, on_platform: bool = false) -> String:
	if on_platform and raw_surf != "WET":
		return "METAL"
	if raw_surf == "WET":
		return "WATER"
	if raw_surf != "ICE" and raw_surf != "OIL" and m != null and m.is_foundry_floor_grate_at(tile):
		return "GRATE"
	if on_metal:
		return "METAL"
	if m != null and m.wooden_bridges.has(tile):
		return "WOOD"
	if raw_surf == "ICE":
		return "ICE"
	if raw_surf == "OIL":
		return "OIL"
	return "STONE"

var _rig_recoil_arity_cache: Dictionary = {}

func _sim_wpos_to_3d(sim_wpos: Vector2, y_offset: float = 0.0) -> Vector3:
	var scale_3d: float = 2.0 / float(TILE_SIZE)
	var y3: float = 0.0
	if m != null and m.diorama_3d != null and m.diorama_3d.has_method("sample_height_3d"):
		y3 = float(m.diorama_3d.sample_height_3d(sim_wpos))
	return Vector3(sim_wpos.x * scale_3d, y3 + y_offset, sim_wpos.y * scale_3d)

func _get_combat_vfx_3d() -> Variant:
	if m == null or m.diorama_3d == null or not m.diorama_3d.active:
		return null
	return m.diorama_3d.get("combat_vfx")

func _spawn_impact_flash_55ms_at(sim_wpos: Vector2, energy: float = 3.2, y_offset: float = 0.85) -> void:
	var cvfx: Variant = _get_combat_vfx_3d()
	if cvfx != null and cvfx.has_method("spawn_impact_flash_55ms"):
		cvfx.call("spawn_impact_flash_55ms", _sim_wpos_to_3d(sim_wpos, y_offset), energy)

func _spawn_directional_spark_fan_at(sim_wpos: Vector2, impact_dir: Vector2, count: int = 16, molten: bool = true, y_offset: float = 0.92) -> void:
	var cvfx: Variant = _get_combat_vfx_3d()
	if cvfx != null and cvfx.has_method("spawn_directional_spark_fan"):
		cvfx.call("spawn_directional_spark_fan", _sim_wpos_to_3d(sim_wpos, y_offset), impact_dir, count, molten)

func _spawn_maul_scrape_sparks_trace(start_w2: Vector2, end_w2: Vector2, count: int = 12) -> void:
	var cvfx: Variant = _get_combat_vfx_3d()
	if cvfx != null and cvfx.has_method("spawn_maul_scrape_sparks"):
		cvfx.call("spawn_maul_scrape_sparks", _sim_wpos_to_3d(start_w2, 0.08), _sim_wpos_to_3d(end_w2, 0.08), count)

func _is_iron_deck_surface_at(sim_wpos: Vector2) -> bool:
	if m == null:
		return false
	var tp: Vector2i = _world_to_tile(sim_wpos)
	if m.has_method("is_foundry_metal_plate_at") and bool(m.is_foundry_metal_plate_at(tp)):
		return true
	if m.has_method("is_foundry_floor_grate_at") and bool(m.is_foundry_floor_grate_at(tp)):
		return true
	return false

func _trigger_rig_impact_recoil(rig_v: Variant, impact_dir: Vector2, strength: float = 1.0) -> void:
	if rig_v == null or not is_instance_valid(rig_v) or not rig_v.has_method("trigger_impact_recoil"):
		return
	var dir_n: Vector2 = impact_dir.normalized() if impact_dir.length_squared() > 0.0001 else Vector2.RIGHT
	var sc_key: Variant = rig_v.get_script()
	var key_id: int = sc_key.get_instance_id() if sc_key != null else rig_v.get_instance_id()
	var arg_cnt: int = int(_rig_recoil_arity_cache.get(key_id, -1))
	if arg_cnt < 0:
		arg_cnt = 1
		for m_info in rig_v.get_method_list():
			if str(m_info.get("name", "")) == "trigger_impact_recoil":
				var args_arr: Array = m_info.get("args", [])
				arg_cnt = args_arr.size()
				break
		_rig_recoil_arity_cache[key_id] = arg_cnt
	if arg_cnt >= 2:
		rig_v.call("trigger_impact_recoil", dir_n, strength)
	else:
		rig_v.call("trigger_impact_recoil", strength)

func _sync_rig_combat_grime(rig_v: Variant, soot_amt: float, ember_amt: float) -> void:
	if rig_v == null or not is_instance_valid(rig_v):
		return
	if rig_v.has_method("set_combat_grime"):
		rig_v.call("set_combat_grime", clampf(soot_amt, 0.0, 1.0), clampf(ember_amt, 0.0, 1.0))

func _update_entity_combat_grime(ent: Dictionary, sim_dt: float, is_player: bool = false) -> void:
	if ent.is_empty() or not is_instance_valid(ent.get("rig3d")):
		return
	var rig_v: Variant = ent.get("rig3d")
	var gp: Vector2i = ent.get("pos", Vector2i.ZERO)
	var surf_s: String = str(m.surfaces.get(gp, "")) if m != null else ""
	var in_water: bool = (surf_s == "WET") or (m != null and m.wet_film.has(gp))
	var in_fire: bool = (surf_s == "BURNING") or (m != null and m.burning_oil_water.has(gp)) or int(ent.get("burn_turns", 0)) > 0
	var in_soot_surf: bool = (surf_s in ["SMOKE", "OIL", "SCORCHED"])
	var soot_amt: float = float(ent.get("combat_soot", 0.0))
	var ember_amt: float = float(ent.get("combat_ember_grime", 0.0))
	if in_water:
		soot_amt = maxf(0.0, soot_amt - sim_dt * 1.4)
		ember_amt = maxf(0.0, ember_amt - sim_dt * 2.4)
	else:
		if in_fire:
			soot_amt = minf(1.0, maxf(soot_amt, 0.55) + sim_dt * 0.45)
			ember_amt = minf(1.0, maxf(ember_amt, 0.65) + sim_dt * 0.60)
		else:
			ember_amt = maxf(0.0, ember_amt - sim_dt * 0.14)
		if in_soot_surf:
			soot_amt = minf(0.85, soot_amt + sim_dt * 0.25)
		else:
			soot_amt = maxf(0.0, soot_amt - sim_dt * 0.04)
	if is_player and m != null and m.diorama_3d != null:
		var d3_soot: float = clampf(maxf(float(m.diorama_3d.get("_hero_soot_level")), float(m.diorama_3d.get("_hero_floor_soot"))), 0.0, 1.0)
		var d3_fire: float = clampf(float(m.diorama_3d.get("_hero_fire_glow")), 0.0, 1.0)
		soot_amt = maxf(soot_amt, d3_soot)
		if not in_water and d3_fire > 0.28:
			ember_amt = maxf(ember_amt, clampf((d3_fire - 0.28) * 0.65, 0.0, 0.55))
	elif not is_player:
		if (_is_overseer_kael(ent) or bool(ent.get("is_boss", false))) and (is_kael_phase2(ent) or (m != null and m.living != null and m.living.has_method("is_kael_phase2") and bool(m.living.call("is_kael_phase2")))):
			ember_amt = maxf(ember_amt, 0.85)
			soot_amt = maxf(soot_amt, 0.45)
		elif float(ent.get("armor_crack_timer", 0.0)) > 0.0:
			soot_amt = maxf(soot_amt, 0.35)
			ember_amt = maxf(ember_amt, 0.30)
	ent["combat_soot"] = soot_amt
	ent["combat_ember_grime"] = ember_amt
	_sync_rig_combat_grime(rig_v, soot_amt, ember_amt)

func _stop_rt_audio_loops(fade_sec: float = 0.12) -> void:
	if m != null and m.sfx != null:
		if _flume_loop_active:
			m.sfx.stop_loop("_flume_ride", fade_sec)
		if _channel_loop_active:
			m.sfx.stop_loop("_channel", fade_sec)
		if _fire_loop_active:
			m.sfx.stop_loop("_fire_bed", fade_sec)
		if _boulder_loop_active:
			m.sfx.stop_loop("_boulder_roll", fade_sec)
	_flume_loop_active = false
	_channel_loop_active = false
	_fire_loop_active = false
	_boulder_loop_active = false

func _damage_player_rt(raw_dmg: int, col: Color, label_fmt: String, is_fire: bool = false, already_mitigated: bool = false, is_collateral: bool = true) -> void:
	if m == null:
		return
	var eff_dmg: int = raw_dmg
	if not already_mitigated and raw_dmg > 0 and not m.player_ent.is_empty():
		var mit_h: Dictionary = CombatMathScript.roll_player_damage_mitigation(m.rng, _get_hero_data(), m.player_ent, raw_dmg, false, true, false)
		eff_dmg = int(mit_h.get("final_dmg", raw_dmg))
	var hp_before: int = int(m.player_ent.get("hp", 0)) if not m.player_ent.is_empty() else 0
	if m.get_method_argument_count(&"_damage_player_hazard") >= 5:
		m._damage_player_hazard(eff_dmg, col, label_fmt, is_fire, is_collateral)
	else:
		m._damage_player_hazard(eff_dmg, col, label_fmt, is_fire)
	if not m.player_ent.is_empty() and int(m.player_ent.get("hp", 0)) < hp_before and m.sfx != null:
		var pw_h: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent.get("pos", Vector2i.ZERO)))
		m.sfx.play_effort(_get_active_hero_id(), "hurt", pw_h)

func _get_hero_data() -> Dictionary:
	if m != null:
		var hd_v: Variant = m.get("hero_data")
		if hd_v is Dictionary:
			return hd_v as Dictionary
	return {}

func _get_hero_level() -> int:
	if m != null:
		var lv_v: Variant = m.get("hero_level")
		if lv_v != null:
			return maxi(1, int(lv_v))
	return 1

func _has_morph(aid: String, morph_id: String) -> bool:
	if m == null or aid == "" or morph_id == "":
		return false
	if m.has_method("has_ability_morph"):
		return bool(m.has_ability_morph(aid, morph_id))
	var map_v: Variant = m.get("ability_morphs")
	if map_v is Dictionary:
		return str((map_v as Dictionary).get(aid, "")) == morph_id
	return false

func _sync_hero_inertia_config() -> void:
	if footsies == null or not footsies.has_method("configure_hero_inertia"):
		return
	var base_cap: float = float(_pstat("inertia_cap", 100.0))
	var bonus_cap: float = float(m.player_ent.get("inertia_cap_bonus", 0.0)) if (m != null and not m.player_ent.is_empty()) else 0.0
	var mass_m: float = float(_pstat("inertia_mass_mult", 1.0))
	footsies.configure_hero_inertia(base_cap + bonus_cap, mass_m)

func _mirror_inertia() -> void:
	if footsies != null and footsies.has_method("get_physical_inertia"):
		torvald_momentum = float(footsies.get_physical_inertia())

func _add_inertia_burst(amount: float, carry_sec: float = 0.65) -> float:
	if footsies == null or not footsies.has_method("add_inertia_burst"):
		torvald_momentum = clampf(torvald_momentum + amount, 0.0, 100.0)
		return torvald_momentum
	var val: float = float(footsies.add_inertia_burst(amount, carry_sec))
	torvald_momentum = val
	return val

func _is_overseer_kael(ent: Dictionary) -> bool:
	if ent.is_empty():
		return false
	if bool(ent.get("is_overseer", false)) or str(ent.get("id", "")) == "overseer_vip":
		return true
	if bool(ent.get("is_boss", false)):
		var arch_u: String = str(ent.get("archetype", "")).to_upper()
		if arch_u in ["KAEL", "OVERSEER"] or str(ent.get("name", "")).to_lower().contains("kael"):
			return true
	return false

func is_kael_phase2(kael: Dictionary) -> bool:
	if not _is_overseer_kael(kael):
		return false
	if int(kael.get("phase", 1)) >= 2 or bool(kael.get("overstoked", false)):
		return true
	var hp_k: int = int(kael.get("hp", 0))
	var max_hp_k: int = maxi(1, int(kael.get("max_hp", hp_k)))
	return hp_k > 0 and hp_k * 2 < max_hp_k

func is_kael_clean_accident_kill(kael: Dictionary) -> bool:
	if kael.is_empty() or not _is_overseer_kael(kael):
		return false
	return int(kael.get("hp", 0)) <= 0 and not bool(kael.get("damaged_by_player_weapon", false))

func _sync_kael_phase_state(kael: Dictionary) -> void:
	if not _is_overseer_kael(kael) or int(kael.get("hp", 0)) <= 0:
		return
	if float(kael.get("poise_max", 0.0)) < 40.0:
		kael["poise_max"] = 40.0
		if not kael.has("poise") or float(kael.get("poise", 0.0)) <= 0.0:
			kael["poise"] = 40.0
	if is_kael_phase2(kael) and not bool(kael.get("_kael_p2_engaged", false)):
		kael["_kael_p2_engaged"] = true
		kael["phase"] = 2
		kael["overstoked"] = true
		kael["hyper_armor"] = true
		kael["_crust_shattered"] = false
		kael["_p2_init_ts"] = bool(m.thermal_shock_triggered) if m != null else false
		kael["_p2_entry_dmg_label"] = str(kael.get("_last_dmg_label", ""))
		if is_instance_valid(kael.get("rig3d")):
			var rig_p2: Variant = kael.get("rig3d")
			if rig_p2.has_method("set_boss_phase2_glow"):
				rig_p2.call("set_boss_phase2_glow", true)
			if rig_p2.has_method("play_foundry_action"):
				rig_p2.call("play_foundry_action", "Boss_Armor_Shatter_Roar", 0.08)
		if m != null:
			var kp2: Vector2i = kael.get("pos", Vector2i.ZERO)
			m._spawn_popup(kp2, "🔥 OVERSTOKED CRUCIBLE!", Color("#fb923c"))
			m._spawn_shockwave(kp2, 160.0, Color(1.0, 0.38, 0.14, 0.65), 0.020)

func shatter_kael_crust(kael: Dictionary, source_tag: String = "THERMAL_SHOCK") -> bool:
	if kael.is_empty() or not _is_overseer_kael(kael) or int(kael.get("hp", 0)) <= 0:
		return false
	if not bool(kael.get("hyper_armor", false)) and bool(kael.get("_crust_shattered", false)):
		return false
	kael["hyper_armor"] = false
	kael["_crust_shattered"] = true
	kael["stagger_timer"] = 3.2
	kael["armor_crack_timer"] = 3.2
	kael["temp_armor_shred"] = maxi(2, int(kael.get("temp_armor_shred", 2)))
	kael["poise"] = 0.0
	kael["poise_regen_delay"] = 3.2
	kael["windup_timer"] = 0.0
	kael["windup_kind"] = ""
	kael["charge_active"] = false
	kael["combat_phase"] = "RECOVERY"
	kael["recovery_timer"] = 3.2
	if kael.has("intent"):
		kael["intent"] = {}
	if kael.has("shield_dir"):
		kael["_saved_shield_dir"] = kael["shield_dir"]
		kael.erase("shield_dir")
	if is_instance_valid(kael.get("rig3d")):
		var r3_sh: Variant = kael.get("rig3d")
		if r3_sh.has_method("stop_windup"):
			r3_sh.call("stop_windup")
	var kp_sh: Vector2i = kael.get("pos", Vector2i.ZERO)
	var kw_sh: Vector2 = kael.get("wpos", _tile_center(kp_sh))
	var sh_dir: Vector2 = (kael.get("facing_dir", Vector2.RIGHT) as Vector2)
	if sh_dir.length_squared() < 0.001:
		sh_dir = Vector2.RIGHT
	else:
		sh_dir = sh_dir.normalized()
	if m != null:
		if m.has_method("_update_enemy_poise_bar"):
			m._update_enemy_poise_bar(kael)
		m._spawn_popup(kp_sh, "CRUST SHATTERED!", Color("#67e8f9"))
		m._spawn_hit_sparks(kp_sh, Color("#67e8f9"), 22)
		m._spawn_shockwave(kp_sh, 155.0, Color("#67e8f9"), 0.022)
		if m.combo != null:
			m.combo.register_link("CRUST SHATTERED!")
		m.trigger_hitstop(0.050)
		m.shake_strength = maxf(m.shake_strength, 6.8)
		_spawn_impact_flash_55ms_at(kw_sh, 4.2, 1.05)
		_spawn_directional_spark_fan_at(kw_sh, sh_dir, 22, true, 1.05)
		var played_anim: bool = false
		if m.has_method("play_entity_foundry_action"):
			played_anim = bool(m.call("play_entity_foundry_action", kael, "Kael_Armor_Shatter_P2", 0.08))
			if not played_anim:
				played_anim = bool(m.call("play_entity_foundry_action", kael, "Enemy_Poise_Break_Fall", 0.08))
		if not played_anim and is_instance_valid(kael.get("rig3d")):
			var r3_a: Variant = kael.get("rig3d")
			if r3_a.has_method("play_foundry_action"):
				played_anim = bool(r3_a.call("play_foundry_action", "Kael_Armor_Shatter_P2", 0.08))
				if not played_anim:
					r3_a.call("play_foundry_action", "Enemy_Poise_Break_Fall", 0.08)
		if m.sfx != null:
			m.sfx.play_at("shield_shatter", kw_sh, -3.5, 0.90, true)
			if m.sfx.has_method("play_voice_line"):
				m.sfx.play_voice_line("kael_crust_shatter_01", kw_sh, {"speaker": "kael", "force": true, "source_tag": source_tag})
	return true

func _check_kael_auto_shatter(kael: Dictionary) -> bool:
	if m == null or kael.is_empty() or not _is_overseer_kael(kael) or int(kael.get("hp", 0)) <= 0:
		return false
	if not bool(kael.get("hyper_armor", false)):
		return false
	var kp: Vector2i = kael.get("pos", Vector2i.ZERO)
	var sz_t: int = maxi(1, int(kael.get("size_tiles", 1)))
	# 1) Water / Steam / Thermal Shock quench on Kael's tile(s)
	for dy in range(sz_t):
		for dx in range(sz_t):
			var tp := Vector2i(kp.x + dx, kp.y + dy)
			var sf: String = str(m.surfaces.get(tp, ""))
			if sf in ["WET", "STEAM", "SCALDING_STEAM"] or m.wet_film.has(tp):
				return shatter_kael_crust(kael, "THERMAL_SHOCK")
	if bool(m.thermal_shock_triggered) and not bool(kael.get("_p2_init_ts", false)):
		kael["_p2_init_ts"] = true
		return shatter_kael_crust(kael, "THERMAL_SHOCK")
	# 2) Furnace Pour slag root or Ladle drop
	if bool(kael.get("slag_rooted", false)) or float(kael.get("slag_root_timer", 0.0)) > 0.0:
		return shatter_kael_crust(kael, "FURNACE_POUR")
	if bool(kael.get("_last_hit_by_ladle", false)):
		return shatter_kael_crust(kael, "CHANDELIER")
	if m.living != null:
		var uid_k: String = str(kael.get("id", ""))
		var pours_v: Variant = m.living.get("_active_pours")
		if pours_v is Array:
			for pr_v in pours_v as Array:
				if pr_v is Dictionary:
					var hids_v: Variant = (pr_v as Dictionary).get("hit_ids")
					if hids_v is Dictionary and (hids_v as Dictionary).has(uid_k):
						return shatter_kael_crust(kael, "FURNACE_POUR")
	# 3) Heavy Industrial Mass or Quench/Thermal damage label updates while in Phase 2
	var cur_lbl: String = str(kael.get("_last_dmg_label", ""))
	var entry_lbl: String = str(kael.get("_p2_entry_dmg_label", ""))
	if cur_lbl != "" and cur_lbl != entry_lbl:
		var up_l: String = cur_lbl.to_upper()
		if up_l.contains("THERMAL") or up_l.contains("QUENCH") or up_l.contains("STEAM"):
			return shatter_kael_crust(kael, "THERMAL_SHOCK")
		if up_l.contains("ORE CART") or up_l.contains("LADLE") or up_l.contains("CHANDELIER") or up_l.contains("CRUSH") or up_l.contains("BOULDER") or up_l.contains("MOLTEN POUR") or up_l.contains("CAST IN IRON") or up_l.contains("PILLAR") or up_l.contains("DOMINO") or up_l.contains("PISTON"):
			return shatter_kael_crust(kael, "HEAVY_INDUSTRIAL_MASS")
	return false

func _get_archetype_poise_max(ent: Dictionary) -> float:
	if _is_overseer_kael(ent) or bool(ent.get("is_boss", false)) or int(ent.get("size_tiles", 1)) >= 2:
		return 40.0
	var arch_p: String = str(ent.get("archetype", "GOBLIN")).to_upper()
	match arch_p:
		"BOSS":
			return 40.0
		"FOUNDRY_BRUTE":
			return 28.0
		"SHIELD_WARDEN":
			return 22.0
		"ORC", "ARC_ZEALOT", "ZEALOT":
			return 16.0
		_:
			return 10.0

func is_windup_unblockable(wkind: String) -> bool:
	return wkind in ["BRUTE_CHARGE", "SHIELD_BASH", "HEAVY_SLAM", "MOLTEN_SLAG_SWEEP", "SEISMIC_ANVIL_SLAM"]

func apply_poise_damage(ent: Dictionary, amount: float, src_dir: Vector2 = Vector2.ZERO) -> bool:
	if ent.is_empty() or ent.get("kind") != "MONSTER" or int(ent.get("hp", 0)) <= 0 or amount <= 0.0:
		return false
	if _is_overseer_kael(ent) and bool(ent.get("hyper_armor", false)):
		return false
	var pmax: float = float(ent.get("poise_max", 0.0))
	if pmax <= 0.0:
		pmax = _get_archetype_poise_max(ent)
		ent["poise_max"] = pmax
		if not ent.has("poise"):
			ent["poise"] = pmax
	var now_clk: float = footsies.get_clock_t() if (footsies != null and footsies.has_method("get_clock_t")) else sim_time
	ent["poise_regen_delay"] = 2.8
	if float(ent.get("stagger_timer", 0.0)) > 0.0:
		return false
	if now_clk < float(ent.get("stagger_dr_until", 0.0)):
		ent["poise"] = maxf(1.0, float(ent.get("poise", pmax)) - amount * 0.35)
		if m != null and m.has_method("_update_enemy_poise_bar"):
			m._update_enemy_poise_bar(ent)
		return false
	var next_poise: float = maxf(0.0, float(ent.get("poise", pmax)) - amount)
	ent["poise"] = next_poise
	if next_poise > 0.0:
		if m != null and m.has_method("_update_enemy_poise_bar"):
			m._update_enemy_poise_bar(ent)
		return false
	# Poise break -> STAGGERED / PUNISH!
	ent["poise"] = 0.0
	ent["stagger_timer"] = 1.6
	ent["windup_timer"] = 0.0
	ent["windup_kind"] = ""
	ent["charge_active"] = false
	ent["combat_phase"] = "RECOVERY"
	ent["recovery_timer"] = 1.6
	if ent.has("shield_dir"):
		ent["_saved_shield_dir"] = ent["shield_dir"]
		ent.erase("shield_dir")
	var is_boss_p: bool = bool(ent.get("is_boss", false)) or str(ent.get("archetype", "")) == "BOSS" or int(ent.get("size_tiles", 1)) >= 2
	if is_boss_p:
		ent["stagger_dr_until"] = now_clk + 3.5
	if is_instance_valid(ent.get("rig3d")):
		(ent["rig3d"] as CharacterRig3D).stop_windup()
	if m != null:
		if m.has_method("_update_enemy_poise_bar"):
			m._update_enemy_poise_bar(ent)
		var ep_st: Vector2i = ent.get("pos", Vector2i.ZERO)
		var ew_st: Vector2 = ent.get("wpos", _tile_center(ep_st))
		m._spawn_hit_sparks(ep_st, Color("#fef08a"), 16)
		m._spawn_popup(ep_st, "STAGGERED!", Color("#fef08a"))
		m.combo.register_link("POISE BREAK!")
		m.trigger_hitstop(0.045)
		var pb_dir: Vector2 = src_dir.normalized() if src_dir.length_squared() > 0.001 else aim_dir
		_spawn_impact_flash_55ms_at(ew_st, 3.6, 0.95)
		_spawn_directional_spark_fan_at(ew_st, pb_dir, 16, true, 0.95)
		_trigger_rig_impact_recoil(ent.get("rig3d"), pb_dir, 1.30)
		if src_dir.length_squared() > 0.001:
			m.trigger_directional_camera_impulse(src_dir.normalized(), 4.2)
		if m.sfx != null:
			m.sfx.play_at("boom", ew_st, -6.5, 1.25)
		if m.has_method("add_xp"):
			m.add_xp(4, "Poise Break")
	return true

func _resolve_player_incoming_hit(
	attacker: Dictionary,
	raw_dmg: int,
	wkind: String,
	hit_dir: Vector2,
	col: Color,
	label_fmt: String,
	kb_speed: float,
	is_fire: bool = false,
	is_proj: bool = false,
	proj_ref: Dictionary = {}
) -> String:
	if m == null or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return "IGNORED"
	var p: Dictionary = m.player_ent
	var pp: Vector2i = p["pos"]
	var pw: Vector2 = p.get("wpos", _tile_center(pp))
	var atk_w: Vector2 = attacker.get("wpos", pw - hit_dir * 48.0) if not attacker.is_empty() else (pw - hit_dir * 48.0)
	if is_player_invulnerable():
		if not trigger_phantom_graze(atk_w):
			m._spawn_popup(pp, "⚡ DODGED!", Color("#38bdf8"))
		return "DODGED"
	var is_unblockable: bool = is_windup_unblockable(wkind)
	var hdir_n: Vector2 = hit_dir.normalized() if hit_dir.length_squared() > 0.001 else -aim_dir
	var aim_n: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	var is_frontal: bool = ((-hdir_n).dot(aim_n) >= -0.15)
	# 1) Timed Parry-Clash against Amber attacks & enemy projectiles!
	if parry_window_t > 0.0 and not is_unblockable and is_frontal:
		parry_window_t = 0.0
		_last_parry_riposte_t = 1.8
		_fp_parry_flash_t = 0.28
		var p_inertia: float = _add_inertia_burst(55.0, 0.85)
		refund_focus(16.0)
		m.combo.register_link("TIMED PARRY!")
		m.trigger_hitstop(0.048)
		m.trigger_directional_camera_impulse(-hdir_n, 4.6)
		m._spawn_hit_sparks(pp, Color("#fef08a"), 18)
		m._spawn_popup(pp, "PARRY! (+%d INERTIA)" % int(round(p_inertia)), Color("#fef08a"))
		_emit_combat_callout_fx(pw, "PERFECT_PARRY", -hdir_n, 1)
		_spawn_impact_flash_55ms_at(pw + (-hdir_n) * 14.0, 3.6, 0.95)
		_spawn_directional_spark_fan_at(pw + (-hdir_n) * 18.0, -hdir_n, 16, true, 0.95)
		_trigger_rig_impact_recoil(p.get("rig3d"), hdir_n, 1.05)
		p["combat_soot"] = minf(1.0, float(p.get("combat_soot", 0.0)) + 0.12)
		p["combat_ember_grime"] = minf(1.0, float(p.get("combat_ember_grime", 0.0)) + 0.16)
		trigger_adrenaline_beat(0.28, 0.42)
		if m.has_method("record_chain_event"):
			m.record_chain_event("PARRY_OR_DEFLECT", {"kind": "TIMED_PARRY", "pos": pp, "is_proj": is_proj, "attacker": attacker})
		if m.sfx != null:
			m.sfx.play_at("parry", pw, -4.5, 1.12, true)
			_play_torvald_combat_voice("torvald_parry_01", pw)
		if m.ui != null and m.ui.has_method("trigger_portrait_expression"):
			m.ui.trigger_portrait_expression("PARRY", 1.20, -hdir_n.x)
		if is_proj and not proj_ref.is_empty():
			var pvel: Vector2 = proj_ref.get("vel", hdir_n * 380.0)
			var pspd: float = maxf(pvel.length(), 360.0)
			proj_ref["owner_kind"] = "PLAYER"
			proj_ref["src_elev"] = m._get_elev(pp)
			proj_ref["vel"] = -pvel.normalized() * (pspd * 1.50)
			proj_ref["dmg"] = int(proj_ref.get("dmg", 6)) + 4
			proj_ref["life"] = 2.0
			proj_ref["perfect_parried"] = true
		elif not attacker.is_empty() and attacker.get("kind") == "MONSTER":
			_trigger_rig_impact_recoil(attacker.get("rig3d"), -hdir_n, 1.10)
			apply_poise_damage(attacker, 18.0, -hdir_n)
			if int(attacker.get("hp", 0)) > 0:
				apply_impulse(attacker, -hdir_n * 180.0, 3)
		return "PARRIED"
	# 2) CombatMath Armor Dice + Guard Hold / Unblockable Guard Break
	var mit: Dictionary = CombatMathScript.roll_player_damage_mitigation(m.rng, _get_hero_data(), p, raw_dmg, guard_active, is_unblockable, is_frontal)
	var final_dmg: int = int(mit.get("final_dmg", raw_dmg))
	if bool(mit.get("guard_broken", false)):
		guard_active = false
		guard_hold_t = 0.0
		parry_window_t = 0.0
		guard_lockout_t = 0.35
		m._spawn_hit_sparks(pp, Color("#ef4444"), 16)
		m._spawn_popup(pp, "GUARD BROKEN! -%d" % final_dmg, Color("#ef4444"))
		_spawn_impact_flash_55ms_at(pw, 3.4, 0.95)
		_spawn_directional_spark_fan_at(pw, hdir_n, 16, true, 0.92)
		_trigger_rig_impact_recoil(p.get("rig3d"), hdir_n, 1.25)
		if m.sfx != null:
			m.sfx.play_at("shield_block", pw, -3.5, 0.72)
		if m.ui != null:
			if m.ui.has_method("trigger_portrait_expression"):
				m.ui.trigger_portrait_expression("HEAVY_HIT", 1.25, hdir_n.x)
			if m.ui.has_method("trigger_portrait_spell_flash"):
				m.ui.trigger_portrait_spell_flash(Color("#ef4444"), hdir_n.x, 1.1)
		if final_dmg > 0:
			_damage_player_rt(final_dmg, Color("#ef4444"), "GUARD BROKEN -%d!", is_fire, true, false)
		p["vel"] = hdir_n * (kb_speed * 1.15)
		return "GUARD_BROKEN"
	if bool(mit.get("guarded", false)):
		m._spawn_hit_sparks(pp, Color("#fbbf24"), 10)
		if m.sfx != null:
			m.sfx.play_at("shield_block", pw, -5.5, 1.0)
		if m.ui != null and m.ui.has_method("trigger_portrait_expression"):
			m.ui.trigger_portrait_expression("GUARD_BRACE", 0.95, hdir_n.x)
		if final_dmg > 0:
			_damage_player_rt(final_dmg, Color("#fbbf24"), "🛡 GUARD -%d", is_fire, true, false)
		else:
			m._spawn_popup(pp, "🛡 BLOCKED!", Color("#fbbf24"))
		p["vel"] = hdir_n * (kb_speed * 0.35)
		return "GUARDED"
	if final_dmg > 0:
		_damage_player_rt(final_dmg, col, label_fmt, is_fire, true, false)
	p["vel"] = hdir_n * (kb_speed * (0.25 if _ram_active_t > 0.0 else 1.0))
	return "HIT"

func _emit_combat_callout_fx(world_pos: Vector2, kind: String, dir_2d: Vector2 = Vector2.RIGHT, chain_idx: int = 1) -> void:
	if m == null:
		return
	var d_norm: Vector2 = dir_2d.normalized() if dir_2d.length_squared() > 0.0001 else Vector2.RIGHT
	if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("spawn_combat_callout_fx_3d"):
		m.diorama_3d.spawn_combat_callout_fx_3d(world_pos, kind, d_norm)
	if m.sfx != null and m.sfx.has_method("play_combat_callout"):
		m.sfx.play_combat_callout(kind, world_pos, chain_idx)

func _get_effective_enemy_armor(ent: Dictionary) -> int:
	var base_arm: int = int(ent.get("armor", 0))
	if float(ent.get("armor_crack_timer", 0.0)) > 0.0:
		var shred: int = maxi(1, int(ent.get("temp_armor_shred", 1)))
		return maxi(0, base_arm - shred)
	return maxi(0, base_arm)

func _apply_footsies_hit_state(attacker_verb: String, ent: Dictionary, hit_dir: Vector2) -> Dictionary:
	if footsies == null or ent.is_empty() or ent.get("kind") != "MONSTER":
		return {
			"grade": "", "impulse_mult": 1.0, "bonus_dmg": 0, "hitstop_sec": 0.0,
			"focus_refund": 0.0, "armor_crack_sec": 0.0, "interrupt_windup": false,
			"set_punish_dr_until": 0.0, "dr_blocked": false,
		}
	var hs: Dictionary = footsies.evaluate_hit_state(attacker_verb, ent)
	var grade: String = str(hs.get("grade", ""))
	if grade == "":
		return hs
	var ew_hs: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
	var dir_hs: Vector2 = hit_dir.normalized() if hit_dir.length_squared() > 0.001 else aim_dir
	var dr_until: float = float(hs.get("set_punish_dr_until", 0.0))
	if dr_until > 0.0:
		ent["punish_dr_until"] = dr_until
	var ac_sec: float = float(hs.get("armor_crack_sec", 0.0))
	if ac_sec > 0.0:
		ent["armor_crack_timer"] = maxf(float(ent.get("armor_crack_timer", 0.0)), ac_sec)
	if grade == "COUNTER":
		if bool(hs.get("interrupt_windup", false)):
			ent["windup_timer"] = 0.0
			ent["windup_kind"] = ""
			ent["combat_phase"] = "IDLE"
			if is_instance_valid(ent.get("rig3d")):
				(ent["rig3d"] as CharacterRig3D).stop_windup()
		m.combo.register_link("COUNTER!")
		m._spawn_popup(ent["pos"], "⚡ COUNTER!", Color("#fbbf24"))
		if m.ui != null and m.ui.has_method("trigger_portrait_expression"):
			m.ui.trigger_portrait_expression("SMIRK", 1.05, dir_hs.x)
	elif grade == "PUNISH":
		ent["recovery_timer"] = 0.0
		ent["combat_phase"] = "IDLE"
		m.combo.register_link("PUNISH!")
		var p_lbl: String = "💥 PUNISH! (-1 ARM)" if (ac_sec > 0.0 and int(ent.get("armor", 0)) > 0) else "💥 PUNISH!"
		m._spawn_popup(ent["pos"], p_lbl, Color("#f43f5e"))
		if m.ui != null and m.ui.has_method("trigger_portrait_expression"):
			m.ui.trigger_portrait_expression("BATTLE_ROAR", 1.15, dir_hs.x)
	var hs_sec: float = float(hs.get("hitstop_sec", 0.0))
	if hs_sec > 0.0:
		m.trigger_hitstop(hs_sec)
	var f_ref: float = float(hs.get("focus_refund", 0.0))
	if f_ref > 0.0:
		refund_focus(f_ref)
	_emit_combat_callout_fx(ew_hs, grade, dir_hs, 1)
	m.trigger_directional_camera_impulse(dir_hs, 4.8 if grade == "PUNISH" else 3.0)
	return hs

func _drain_buffered_input() -> void:
	if footsies == null or _draining_input_buffer or m == null:
		return
	if m.hitstop_timer > 0.0001:
		return
	var buf: Dictionary = footsies.peek_buffered_input()
	if buf.is_empty():
		return
	var act: String = str(buf.get("action", "")).to_upper()
	var payload: Dictionary = buf.get("payload", {})
	var ready: bool = false
	match act:
		"JUMP":
			ready = (not is_player_airborne()) and ((jump_cd <= 0.0) or (footsies.can_hit_cancel_into("JUMP") and jump_cd <= 0.10))
		"MELEE":
			ready = (melee_cd <= 0.0)
		"KICK":
			ready = (kick_cd <= 0.0) or (footsies.can_hit_cancel_into("KICK") and kick_cd <= 0.22)
		"SPELL", "BELT":
			var ab_b: Dictionary = payload.get("ab", {})
			var is_b: bool = bool(payload.get("is_belt", act == "BELT"))
			if ab_b.is_empty():
				footsies.clear_input_buffer()
				return
			if is_b:
				ready = true
			else:
				var aid_b: String = str(ab_b.get("id", ""))
				var rem_b: float = float(ability_cd_sec.get(aid_b, 0.0))
				var unl_b: bool = m.is_puzzle_mode or (m.is_sandbox_mode and m.sandbox != null and m.sandbox.unlimited_cd)
				ready = unl_b or (rem_b <= 0.05) or (footsies.can_hit_cancel_into("SPELL") and rem_b <= 0.22)
		_:
			footsies.clear_input_buffer()
			return
	if not ready:
		return
	footsies.consume_buffered_input()
	_draining_input_buffer = true
	match act:
		"JUMP":
			trigger_jump()
		"MELEE":
			trigger_melee()
		"KICK":
			trigger_kick()
		"SPELL", "BELT":
			var ab_exec: Dictionary = payload.get("ab", {})
			var is_b_exec: bool = bool(payload.get("is_belt", act == "BELT"))
			if not ab_exec.is_empty():
				cast_ability_instant(ab_exec, is_b_exec)
	_draining_input_buffer = false

func reset_floor_state() -> void:
	m.hitstop_timer = 0.0
	focus_max = float(_pstat("focus_max", 100.0))
	focus_energy = focus_max
	focus_active = false
	_was_focus_active = false
	focus_blend = 0.0
	if m.sfx != null:
		m.sfx.set_focus_blend(0.0)
		m.sfx.set_low_hp_blend(0.0)
	_stop_rt_audio_loops(0.10)
	_audio_env_accum = 0.12
	_alert_stinger_cd = 0.0
	_jump_peak_z = 0.0
	_passby_bolt_cd = 0.0
	_passby_heavy_cd = 0.0
	time_scale = 1.0
	Engine.time_scale = 1.0
	_zipline_anim_active = false
	_zipline_anim_t = 0.0
	if m != null and m.has_method("clear_entity_foundry_action") and not m.player_ent.is_empty():
		m.clear_entity_foundry_action(m.player_ent)
	jump_cd = 0.0
	jump_land_settle_t = 0.0
	jump_active = false
	jump_from_standstill = false
	jump_launch_speed = 0.0
	jump_crossed_chasm = false
	jump_last_safe_pos = Vector2.ZERO
	jump_last_safe_tile = Vector2i.ZERO
	_jump_aim_locked_dir = Vector2.ZERO
	iframe_timer = 0.0
	graze_slow_timer = 0.0
	adrenaline_slow_timer = 0.0
	adrenaline_target_scale = 0.42
	graze_cd = 0.0
	melee_cd = 0.0
	kick_cd = 0.0
	lure_cd = 0.0
	ability_cd_sec.clear()
	sim_time = 0.0
	_fluid_micro_wake_cd = 0.0
	_pending_fluid_micro_wake = false
	_pending_fluid_micro_origin = Vector2i(-1, -1)
	fluid_accum = 0.0
	fire_accum = 0.0
	hazard_accum = 0.0
	combo_idle_timer = 0.0
	last_combo_count = 0
	fov_last_tile = Vector2i(-999, -999)
	pair_hit_cd.clear()
	last_kick_preview = {}
	_precision_jump_preview = {"active": false}
	_near_platform_or_chasm = false
	_prec_preview_accum = 0.033
	active_flood_currents.clear()
	active_channel_kind = ""
	active_channel_t = 0.0
	active_channel_dur = 1.25
	active_channel_pos = Vector2i(-1, -1)
	active_channel_obs_id = ""
	torvald_momentum = 0.0
	lmb_held = false
	lmb_charging = false
	lmb_charge_t = 0.0
	guard_active = false
	guard_hold_t = 0.0
	parry_window_t = 0.0
	parry_cd = 0.0
	guard_lockout_t = 0.0
	warcry_brace_t = 0.0
	warcry_parry_bonus_s = 0.0
	_pending_aftershocks.clear()
	_ram_active_t = 0.0
	_ram_dir = Vector2.ZERO
	_ram_hit_ids.clear()
	_ram_morph = ""
	_ram_supercharged = false
	_last_parry_riposte_t = 0.0
	_ram_cleave_prime_t = 0.0
	_stop_charge_coil_loop()
	_lmb_sweet_glint_emitted = false
	_inertia_super_glint_emitted = false
	_inertia_trail_cd = 0.0
	_fp_swing_t = 0.0
	_fp_swing_dur = 0.24
	_fp_swing_dir = 1.0
	_fp_swing_heavy = false
	_fp_parry_flash_t = 0.0
	player_arc_height_z = 0.0
	player_arc_vel_z = 0.0
	jump_takeoff_deck_z = 0.0
	player_move_hold_t = 0.0
	_prev_move_dir = Vector2.ZERO
	_player_was_moving_input = false
	_cut_plant_cd = 0.0
	_kick_runup_vel = Vector2.ZERO
	_kick_runup_t = 0.0
	_last_stepped_player_vel = Vector2.ZERO
	_has_stepped_player_move = false
	_wasd_latch_timer = 0.0
	_wasd_latch_world_vec = Vector2.ZERO
	_wasd_latch_raw_key = Vector2.ZERO
	_last_step_world_move_vec = Vector2.ZERO
	_last_step_raw_move_key = Vector2.ZERO
	_fp_magnet_deg = 0.0
	_fp_magnet_target = {}
	_fp_chasm_edge_warn = 0.0
	_fp_chasm_edge_sfx_cd = 0.0
	_voice_slam_cd = 0.0
	_voice_parry_cd = 0.0
	_last_prowl_quiet_sfx = -1
	_active_swing_lock_t = 0.0
	_last_swing_verb = ""
	_draining_input_buffer = false
	aqueduct_flow_accum = 0.0
	flume_ride_active = false
	flume_ride_t = 0.0
	flume_ride_dur = 1.95
	flume_ride_points.clear()
	flume_ride_elevs.clear()
	flume_ride_landing = Vector2i.ZERO
	flume_ride_data = {}
	flume_glint_emitted = false
	flume_catch_window_active = false
	flume_catch_prompt = ""
	flume_diverted_secret = false
	flume_foam_accum = 0.0
	flume_ride_cd = 0.0
	entity_flume_rides.clear()
	aim_high_ground_tiers = 0
	aim_high_ground_label = ""
	if apex != null:
		apex.reset_floor_state()
	if martial_combos != null:
		martial_combos.reset_state(true)
	if footsies == null:
		footsies = CombatFootsiesScript.new()
	footsies.reset_floor_state()
	_sync_hero_inertia_config()
	nav_version += 1
	_clear_projectiles()
	_clear_tethers_and_wards()
	_clear_telegraphs()
	_clear_instinct_nodes()
	aim_reticle = null
	interact_prompt = null
	kick_preview_line = null
	kick_preview_lbl = null
	armed_ability = {}
	armed_is_belt = false
	rmb_preview_timer = 0.0
	if m != null and m.ui != null and m.ui.has_method("set_portrait_anticipation"):
		m.ui.set_portrait_anticipation(0.0)
	ensure_valid_rmb_binding(true)
	spell_preview_line = null
	spell_preview_lbl = null

	for e in m.entities:
		init_entity(e, true)
	if not m.player_ent.is_empty():
		init_entity(m.player_ent, true)
		var p_tile_init: Vector2i = m.player_ent["pos"]
		var pw: Vector2 = m.player_ent.get("wpos", _tile_center(p_tile_init))
		m.cam.position = pw + Vector2(0.0, m._elev_y_offset(m._get_elev(p_tile_init)))
		# Initialize aim & hero rig facing inward into the arrival room until the player actually moves the mouse!
		aim_dir = Vector2(-0.92, 0.39).normalized() if p_tile_init.x > int(m.map_w / 2) else Vector2(0.92, 0.39).normalized()
		aim_world = pw + aim_dir * 120.0
		_spawn_default_aim_world = aim_world
		m.last_move_dir = Vector2i(signi(int(round(aim_dir.x))), signi(int(round(aim_dir.y))))
		if is_instance_valid(m.player_ent.get("rig3d")):
			(m.player_ent["rig3d"] as CharacterRig3D).snap_facing_vector(aim_dir)
		_mouse_aim_locked_until_move = true
		_spawn_mouse_screen = Vector2(-99999.0, -99999.0)
		if m.is_inside_tree() and m.get_viewport() != null:
			var vp_sz_init: Vector2 = m.get_viewport_rect().size
			var init_ms: Vector2 = m.get_viewport().get_mouse_position()
			if init_ms.x >= 0.0 and init_ms.y >= 0.0 and init_ms.x <= vp_sz_init.x and init_ms.y <= vp_sz_init.y:
				_spawn_mouse_screen = init_ms
	_ensure_world_overlays()

func init_entity(ent: Dictionary, force_pos: bool = false) -> void:
	if ent.is_empty():
		return
	var sz_t: int = int(ent.get("size_tiles", 1))
	var gp: Vector2i = ent.get("pos", Vector2i.ZERO)
	var base_w: Vector2 = _entity_ground_center(gp, sz_t)
	if force_pos or not ent.has("wpos"):
		ent["wpos"] = base_w
	if force_pos or not ent.has("vel"):
		ent["vel"] = Vector2.ZERO
	var pk: String = str(ent.get("prop_kind", ""))
	if sz_t >= 2:
		ent["radius"] = 32.0
	elif ent.get("kind") == "PLAYER":
		ent["radius"] = 11.0
	elif pk == "BOULDER" or str(ent.get("archetype", "")) in ["FOUNDRY_BRUTE", "BOSS"]:
		ent["radius"] = 17.0
	else:
		ent["radius"] = 13.0
	var el: int = m._get_elev(gp)
	ent["visual_elev_y"] = m._elev_y_offset(el)
	ent["elev_jump_z"] = 0.0
	ent["elev_jump_vz"] = 0.0
	ent["kinetic_force"] = int(ent.get("kinetic_force", 3))
	ent["oil_drip_accum"] = 0.0
	if force_pos or not ent.has("height_z"):
		ent["height_z"] = 0.0
	if force_pos or not ent.has("vel_z"):
		ent["vel_z"] = 0.0
	if force_pos or not ent.has("tumble_pitch"):
		ent["tumble_pitch"] = 0.0
	if force_pos or not ent.has("tumble_roll"):
		ent["tumble_roll"] = 0.0
	if force_pos or not ent.has("knockdown_timer"):
		ent["knockdown_timer"] = 0.0
	if force_pos or not ent.has("teeter_timer"):
		ent["teeter_timer"] = 0.0
	if force_pos or not ent.has("teeter_dir"):
		ent["teeter_dir"] = Vector2.ZERO
	if force_pos or not ent.has("air_combo_count"):
		ent["air_combo_count"] = 0
	if force_pos or not ent.has("bounce_count"):
		ent["bounce_count"] = 0
	if force_pos or not ent.has("skid_dust_accum"):
		ent["skid_dust_accum"] = 0.0
	if force_pos or not ent.has("grapple_whip_timer"):
		ent["grapple_whip_timer"] = 0.0
	if force_pos or not ent.has("grapple_origin_w"):
		ent["grapple_origin_w"] = Vector2.ZERO
	if force_pos or not ent.has("launched_over_chasm"):
		ent["launched_over_chasm"] = false
	if force_pos or not ent.has("stasis_launched"):
		ent["stasis_launched"] = false
	if force_pos or not ent.has("platform_id"):
		ent["platform_id"] = ""
	if force_pos or not ent.has("platform_base_y3"):
		ent["platform_base_y3"] = _elev_to_y3(el)
	if force_pos or not ent.has("platform_deck_z"):
		ent["platform_deck_z"] = 0.0
	if force_pos or not ent.has("air_above_deck_z"):
		ent["air_above_deck_z"] = 0.0
	if force_pos or not ent.has("platform_jump_active"):
		ent["platform_jump_active"] = false
	if force_pos or not ent.has("platform_jump_y3"):
		ent["platform_jump_y3"] = _elev_to_y3(el)
	if force_pos or not ent.has("launch_source"):
		ent["launch_source"] = ""
	if force_pos or not ent.has("volley_spike_count"):
		ent["volley_spike_count"] = 0
	if force_pos or not ent.has("volley_rest_t"):
		ent["volley_rest_t"] = 0.0
	if force_pos or not ent.has("is_rolling"):
		ent["is_rolling"] = false
	if force_pos or not ent.has("pending_cliff_fall"):
		ent["pending_cliff_fall"] = false
		ent.erase("cliff_fall_from_elev")
	if force_pos or not ent.has("elem_state"):
		ent["elem_state"] = ""
		ent["elem_trail_ttl"] = 0.0
	if not m.chasms.has(gp):
		ent["last_solid_tile"] = gp
		ent["_last_solid_tile"] = gp
		ent["last_solid_wpos"] = ent["wpos"]
	ent["burn_grace"] = 0.0
	ent["_needs_anti_jam"] = true
	if ent.get("kind") == "MONSTER":
		if not ent.has("ai_state"):
			ent["ai_state"] = "PATROL" if str(ent.get("alert", "UNWARY")) == "UNWARY" else "CHASE"
		ent["windup_timer"] = 0.0
		ent["windup_total"] = 0.0
		ent["windup_kind"] = ""
		ent["windup_dir"] = Vector2.LEFT
		ent["windup_target"] = base_w
		ent["charge_active"] = false
		ent["charge_timer"] = 0.0
		ent["charge_speed"] = 600.0
		ent["charge_hit_player"] = false
		ent["combat_phase"] = "IDLE"
		ent["recovery_timer"] = 0.0
		ent["armor_crack_timer"] = 0.0
		ent["punish_dr_until"] = 0.0
		var pmax_init: float = _get_archetype_poise_max(ent)
		ent["poise_max"] = pmax_init
		ent["poise"] = pmax_init
		ent["stagger_timer"] = 0.0
		ent["stagger_dr_until"] = 0.0
		ent["poise_regen_delay"] = 0.0
		ent.erase("_saved_shield_dir")
		ent["attack_cd"] = m.rng.randf_range(0.35, 0.85)
		ent["investigate_pos"] = Vector2.ZERO
		ent["investigate_wait"] = 0.0
		ent["investigate_timeout"] = -999.0
		ent["patrol_wait"] = m.rng.randf_range(0.4, 1.4)
		ent["patrol_idx"] = 0
		ent["nav_path"] = []
		ent["nav_idx"] = 0
		ent["nav_goal"] = Vector2i(-999, -999)
		ent["nav_repath_timer"] = m.rng.randf_range(0.08, 0.42)
		ent["nav_ver"] = nav_version
		ent["nav_reached"] = true
		ent["nav_alt_cd"] = m.rng.randf_range(0.10, 0.45)
		ent["nav_alt_step"] = 1
		ent["stuck_timer"] = 0.0
		ent["kite_goal"] = Vector2i(-999, -999)
		ent["kite_cd"] = 0.0
		if not ent.has("patrol_pts") or (ent["patrol_pts"] as Array).is_empty():
			ent["patrol_pts"] = _build_auto_patrol_loop(gp, sz_t)
		if not ent.has("facing_dir"):
			var fpts: Array = ent.get("patrol_pts", [])
			if fpts.size() >= 2:
				var fv := Vector2((fpts[1] as Vector2i) - (fpts[0] as Vector2i))
				ent["facing_dir"] = fv.normalized() if fv.length_squared() > 0.01 else Vector2(-1.0, 0.0)
			else:
				ent["facing_dir"] = Vector2(-1.0, 0.0)
		if force_pos or not ent.has("damaged_by_player_weapon"):
			ent["damaged_by_player_weapon"] = false
		if _is_overseer_kael(ent):
			if force_pos or not ent.has("phase"):
				ent["phase"] = 1
			if force_pos or not ent.has("overstoked"):
				ent["overstoked"] = false
			if force_pos or not ent.has("hyper_armor"):
				ent["hyper_armor"] = false
			if force_pos or not ent.has("_kael_p2_engaged"):
				ent["_kael_p2_engaged"] = false
			if force_pos or not ent.has("_crust_shattered"):
				ent["_crust_shattered"] = false
			if force_pos or not ent.has("kael_rallied"):
				ent["kael_rallied"] = false
			if force_pos or not ent.has("kael_p2_combo_idx"):
				ent["kael_p2_combo_idx"] = 0
			ent["poise_max"] = 40.0
			if force_pos or not ent.has("poise"):
				ent["poise"] = 40.0
	_sync_entity_visual(ent, 1.0)

func get_entity_mass(ent: Dictionary) -> float:
	if ent.is_empty():
		return 1.4
	if ent.get("kind") == "PLAYER":
		return 1.4
	var pk: String = str(ent.get("prop_kind", ""))
	if pk == "BOULDER":
		return 3.6
	if pk == "OIL_CASK" or pk == "PRISM":
		return 1.0
	if pk == "BRAZIER":
		return 1.5
	if pk in ["FORGE_ANVIL", "CRUMBLING_PILLAR", "SHRINE", "ARC_PYLON"]:
		return 999.0
	var arch: String = str(ent.get("archetype", ""))
	if arch == "BOSS" or int(ent.get("size_tiles", 1)) >= 2:
		return 5.2
	if arch == "FOUNDRY_BRUTE" or bool(ent.get("heavy_mass", false)):
		return 2.8
	if arch == "SHIELD_WARDEN":
		return 1.9
	if arch in ["GOBLIN", "MARKSMAN", "ZEALOT"]:
		return 1.0
	return 1.4

func _build_auto_patrol_loop(origin: Vector2i, sz_t: int) -> Array[Vector2i]:
	var pts: Array[Vector2i] = [origin]
	if sz_t >= 2:
		return pts
	var orig_e: int = m._get_elev(origin)
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
	var cur: Vector2i = origin
	for _step in range(3):
		var best: Vector2i = cur
		for try_i in range(4):
			var d: Vector2i = dirs[(try_i + absi(origin.x * 3 + origin.y * 5 + _step)) % 4]
			var cand: Vector2i = cur + d * 2
			var mid: Vector2i = cur + d
			if _is_tile_patrol_safe(mid, orig_e) and _is_tile_patrol_safe(cand, orig_e) and not pts.has(cand):
				best = cand
				break
		if best != cur:
			pts.append(best)
			cur = best
	# Ensure the closing leg from pts[-1] back to origin is unobstructed; otherwise retrace cleanly (ping-pong loop)!
	if pts.size() >= 3:
		var last_p: Vector2i = pts[pts.size() - 1]
		if not _is_patrol_segment_clear(last_p, origin, orig_e):
			for bi in range(pts.size() - 2, 0, -1):
				pts.append(pts[bi])
	return pts

func _is_patrol_segment_clear(a: Vector2i, b: Vector2i, elev_match: int) -> bool:
	var steps: int = maxi(1, maxi(absi(b.x - a.x), absi(b.y - a.y)) * 2)
	for i in range(1, steps):
		var t: float = float(i) / float(steps)
		var sp := Vector2i(int(round(lerpf(float(a.x), float(b.x), t))), int(round(lerpf(float(a.y), float(b.y), t))))
		if not _is_tile_patrol_safe(sp, elev_match):
			return false
	return true

func _is_tile_patrol_safe(p: Vector2i, elev_match: int) -> bool:
	if p.x <= 1 or p.y <= 1 or p.x >= m.map_w - 2 or p.y >= m.map_h - 2:
		return false
	if m.walls.has(p) or m.chasms.has(p):
		return false
	if m.doors.has(p) and not bool(m.doors[p].get("open", false)):
		return false
	if m._get_elev(p) != elev_match:
		return false
	if str(m.surfaces.get(p, "")) in ["BURNING", "ACID"]:
		return false
	for prop_e in m.entities:
		if prop_e.get("kind") == "PROP" and int(prop_e.get("hp", 0)) > 0 and (prop_e.get("pos", Vector2i(-99, -99)) as Vector2i) == p:
			return false
	return true

func _tile_center(p: Vector2i) -> Vector2:
	return Vector2((float(p.x) + 0.5) * TILE_SIZE, (float(p.y) + 0.5) * TILE_SIZE)

func _entity_ground_center(p: Vector2i, sz_t: int = 1) -> Vector2:
	var half: float = float(sz_t) * TILE_SIZE * 0.5
	return Vector2(float(p.x) * TILE_SIZE + half, float(p.y) * TILE_SIZE + half)

func _world_to_tile(w: Vector2) -> Vector2i:
	return Vector2i(
		clampi(floori(w.x / TILE_SIZE), 0, maxi(0, m.map_w - 1)),
		clampi(floori(w.y / TILE_SIZE), 0, maxi(0, m.map_h - 1))
	)

func _world_to_entity_tile(w: Vector2, sz_t: int = 1) -> Vector2i:
	if sz_t <= 1:
		return _world_to_tile(w)
	var half_span: float = float(sz_t) * 0.5
	return Vector2i(
		clampi(int(round(w.x / TILE_SIZE - half_span)), 0, maxi(0, m.map_w - sz_t)),
		clampi(int(round(w.y / TILE_SIZE - half_span)), 0, maxi(0, m.map_h - sz_t))
	)

func _ensure_world_overlays() -> void:
	if m.fx_layer == null or not is_instance_valid(m.fx_layer):
		return
	if aim_reticle == null or not is_instance_valid(aim_reticle):
		aim_reticle = Node2D.new()
		aim_reticle.z_index = 46
		var ring := Line2D.new()
		ring.width = 1.8
		ring.closed = true
		ring.default_color = Color(0.98, 0.84, 0.36, 0.78)
		if m.unshaded_mat != null:
			ring.material = m.unshaded_mat
		var rpts := PackedVector2Array()
		for i in range(20):
			var a: float = TAU * float(i) / 20.0
			rpts.append(Vector2(cos(a) * 11.0, sin(a) * 11.0))
		ring.points = rpts
		aim_reticle.add_child(ring)
		var dot := Polygon2D.new()
		dot.polygon = PackedVector2Array([Vector2(-2, -2), Vector2(2, -2), Vector2(2, 2), Vector2(-2, 2)])
		dot.color = Color("#fef08a")
		if m.unshaded_mat != null:
			dot.material = m.unshaded_mat
		aim_reticle.add_child(dot)
		m.fx_layer.add_child(aim_reticle)

	if kick_preview_line == null or not is_instance_valid(kick_preview_line):
		kick_preview_line = Line2D.new()
		kick_preview_line.width = 4.0
		kick_preview_line.z_index = 44
		kick_preview_line.default_color = Color("#fb923c")
		kick_preview_line.visible = false
		if m.unshaded_mat != null:
			kick_preview_line.material = m.unshaded_mat
		m.fx_layer.add_child(kick_preview_line)

	if kick_preview_lbl == null or not is_instance_valid(kick_preview_lbl):
		kick_preview_lbl = Label.new()
		kick_preview_lbl.z_index = 48
		kick_preview_lbl.add_theme_font_size_override("font_size", 11)
		kick_preview_lbl.add_theme_color_override("font_color", Color("#fef08a"))
		m._style_outlined_label(kick_preview_lbl, 3)
		kick_preview_lbl.visible = false
		m.fx_layer.add_child(kick_preview_lbl)

	if interact_prompt == null or not is_instance_valid(interact_prompt):
		interact_prompt = Label.new()
		interact_prompt.z_index = 49
		interact_prompt.add_theme_font_size_override("font_size", 12)
		interact_prompt.add_theme_color_override("font_color", Color("#fef08a"))
		m._style_outlined_label(interact_prompt, 4)
		interact_prompt.visible = false
		m.fx_layer.add_child(interact_prompt)

	if spell_preview_line == null or not is_instance_valid(spell_preview_line):
		spell_preview_line = Line2D.new()
		spell_preview_line.width = 4.5
		spell_preview_line.z_index = 45
		spell_preview_line.default_color = Color("#38bdf8")
		spell_preview_line.visible = false
		if m.unshaded_mat != null:
			spell_preview_line.material = m.unshaded_mat
		m.fx_layer.add_child(spell_preview_line)

	if spell_preview_lbl == null or not is_instance_valid(spell_preview_lbl):
		spell_preview_lbl = Label.new()
		spell_preview_lbl.z_index = 49
		spell_preview_lbl.add_theme_font_size_override("font_size", 12)
		spell_preview_lbl.add_theme_color_override("font_color", Color("#7dd3fc"))
		m._style_outlined_label(spell_preview_lbl, 4)
		spell_preview_lbl.visible = false
		m.fx_layer.add_child(spell_preview_lbl)

# ------------------------------------------------------------------------------
# Main 60 FPS Real-Time Step
# ------------------------------------------------------------------------------

func step(real_dt: float) -> void:
	if m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		focus_active = false
		_was_focus_active = false
		focus_blend = lerpf(focus_blend, 0.0, minf(1.0, real_dt * 10.0))
		time_scale = 1.0
		if m.vig_mat != null:
			m.vig_mat.set_shader_parameter("focus_pulse", focus_blend)
		if m.sfx != null:
			m.sfx.set_focus_blend(focus_blend)
			m.sfx.set_low_hp_blend(0.0)
		_stop_rt_audio_loops(0.12)
		if martial_combos != null and str(martial_combos.state) != "IDLE":
			martial_combos.reset_state(true)
		return
	if m.modal_overlay != null and m.modal_overlay.visible:
		focus_active = false
		if _was_focus_active or focus_blend > 0.01:
			_was_focus_active = false
			focus_blend = 0.0
			if m.sfx != null:
				m.sfx.set_focus_blend(0.0)
		return
	if m.intro_pan_active:
		return

	_ensure_world_overlays()

	# 0) Persistent RMB spell preview timer & armed-spell portrait anticipation
	if rmb_preview_timer > 0.0:
		rmb_preview_timer = maxf(0.0, rmb_preview_timer - real_dt)
	if m.ui != null and m.ui.has_method("set_portrait_anticipation"):
		var combo_coiling: bool = (martial_combos != null and martial_combos.is_active_for_hero() and str(martial_combos.state) != "IDLE")
		if not combo_coiling and not lmb_charging:
			m.ui.set_portrait_anticipation(0.42 if not armed_ability.is_empty() else 0.0)

	# 1) Crucible Focus (Hold Shift -> 0.2x Bullet-Time + Hitman Instinct room links + Underwater DSP!)
	var demo_on: bool = (m.is_sandbox_mode and m.sandbox != null and m.sandbox.is_demo_active())
	var shift_pressed: bool = m.sandbox.is_demo_focus_held() if demo_on else Input.is_key_pressed(KEY_SHIFT)
	var want_focus: bool = shift_pressed and (focus_energy > (2.0 if focus_active else 10.0))
	var f_drain: float = float(_pstat("focus_drain_rate", 26.0))
	if want_focus:
		focus_active = true
		focus_energy = maxf(0.0, focus_energy - f_drain * real_dt)
		if focus_energy <= 0.1:
			focus_active = false
	else:
		focus_active = false
		focus_energy = minf(focus_max, focus_energy + 22.0 * real_dt)

	var prev_focus_active: bool = _was_focus_active
	if focus_active and not _was_focus_active:
		if m.sfx != null:
			m.sfx.play("focus_in", -7.5, 1.0, true)
	elif not focus_active and _was_focus_active:
		if m.sfx != null:
			m.sfx.play("focus_out", -8.5, 1.0, true)
	_was_focus_active = focus_active

	var hero_f_ts: float = float(_pstat("focus_time_scale", 0.24))
	var has_adrenaline: bool = (adrenaline_slow_timer > 0.0 or graze_slow_timer > 0.0) and not bool(m.get("reduced_motion_enabled"))
	var adren_ts: float = adrenaline_target_scale if adrenaline_slow_timer > 0.0 else 0.34
	var target_ts: float = hero_f_ts if focus_active else (adren_ts if has_adrenaline else 1.0)
	if apex != null:
		var apex_ts: float = float(apex.get_active_time_scale_override())
		if apex_ts > 0.0:
			target_ts = minf(target_ts, apex_ts)
	time_scale = lerpf(time_scale, target_ts, minf(1.0, real_dt * 14.0))
	var eff_focus_b: float = 1.0 if focus_active else (0.45 if (has_adrenaline or target_ts < 0.5) else 0.0)
	focus_blend = lerpf(focus_blend, eff_focus_b, minf(1.0, real_dt * 12.0))
	if m.vig_mat != null:
		m.vig_mat.set_shader_parameter("focus_pulse", focus_blend)
	if _alert_stinger_cd > 0.0:
		_alert_stinger_cd = maxf(0.0, _alert_stinger_cd - real_dt)
	if _passby_bolt_cd > 0.0:
		_passby_bolt_cd = maxf(0.0, _passby_bolt_cd - real_dt)
	if _passby_heavy_cd > 0.0:
		_passby_heavy_cd = maxf(0.0, _passby_heavy_cd - real_dt)
	if m.sfx != null:
		m.sfx.set_focus_blend(focus_blend)
		_sync_audio_listener_context(real_dt)

	var sim_dt: float = clampf(real_dt * time_scale, 0.0, 0.05)
	var step_quirk: String = str(_pstat("quirk_id", ""))
	var focus_player_rate: float = 0.58 if step_quirk == "CHRONOS_ARCHITECT" else 0.48
	var player_dt: float = clampf(real_dt * (focus_player_rate if focus_active else 1.0), 0.0, 0.05)
	if m.hitstop_timer > 0.0001:
		m.hitstop_timer = maxf(0.0, m.hitstop_timer - real_dt)
		if m.hitstop_timer <= 0.0001:
			m.hitstop_timer = 0.0
		sim_dt = 0.0
		player_dt = 0.0
	sim_time += sim_dt
	if _fluid_micro_wake_cd > 0.0:
		_fluid_micro_wake_cd = maxf(0.0, _fluid_micro_wake_cd - sim_dt)
	if _voice_slam_cd > 0.0:
		_voice_slam_cd = maxf(0.0, _voice_slam_cd - real_dt)
	if _voice_parry_cd > 0.0:
		_voice_parry_cd = maxf(0.0, _voice_parry_cd - real_dt)
	if _fp_chasm_edge_sfx_cd > 0.0:
		_fp_chasm_edge_sfx_cd = maxf(0.0, _fp_chasm_edge_sfx_cd - real_dt)
	var quiet_prowl_i: int = 1 if (m != null and not m.lantern_lit) else 0
	if quiet_prowl_i != _last_prowl_quiet_sfx:
		_last_prowl_quiet_sfx = quiet_prowl_i
		if m != null and m.sfx != null and m.sfx.has_method("set_prowl_quiet_mode"):
			m.sfx.call("set_prowl_quiet_mode", quiet_prowl_i == 1)
	if apex != null:
		apex.step(real_dt, sim_dt, focus_active, prev_focus_active)
	if martial_combos != null:
		martial_combos.step(real_dt, sim_dt)
	if footsies != null:
		footsies.step_timers(real_dt, player_dt)
	if _active_swing_lock_t > 0.0:
		_active_swing_lock_t = maxf(0.0, _active_swing_lock_t - player_dt)
		if _active_swing_lock_t <= 0.0:
			_last_swing_verb = ""
	# Skill-based input timers (LMB charge, RMB Guard/Parry, Warcry Brace, riposte & ram prime)
	if lmb_held:
		lmb_charge_t += real_dt
		var pw_ch: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"])) if not m.player_ent.is_empty() else Vector2.ZERO
		var hz_ch: float = float(m.player_ent.get("height_z", 0.0)) if not m.player_ent.is_empty() else 0.0
		if not lmb_charging and lmb_charge_t >= 0.16:
			lmb_charging = true
			_lmb_sweet_glint_emitted = false
			_lmb_sweet_glint_cleared = false
			if not m.player_ent.is_empty() and is_instance_valid(m.player_ent.get("rig3d")):
				(m.player_ent["rig3d"] as CharacterRig3D).play_windup("HEAVY_CHARGE", 0.90, aim_dir)
			if m.sfx != null and not m.player_ent.is_empty():
				m.sfx.upsert_loop("_charge_coil", "loop_combo_coil", pw_ch, -17.0, 0.88, false, "Hero_Combat")
				_charge_coil_loop_active = true
			if m.ui != null and m.ui.has_method("set_portrait_anticipation"):
				m.ui.set_portrait_anticipation(0.68)
		elif lmb_charging and lmb_charge_t < 0.42:
			if not m.player_ent.is_empty() and is_instance_valid(m.player_ent.get("rig3d")):
				(m.player_ent["rig3d"] as CharacterRig3D).face_vector(aim_dir)
			if m.sfx != null and _charge_coil_loop_active:
				var u_ch: float = clampf((lmb_charge_t - 0.16) / 0.26, 0.0, 1.0)
				m.sfx.upsert_loop("_charge_coil", "loop_combo_coil", pw_ch, -17.0, lerpf(0.88, 1.26, u_ch), false, "Hero_Combat")
		elif lmb_charging and lmb_charge_t >= 0.42 and lmb_charge_t <= 0.62:
			if not m.player_ent.is_empty() and is_instance_valid(m.player_ent.get("rig3d")):
				(m.player_ent["rig3d"] as CharacterRig3D).face_vector(aim_dir)
			if not _lmb_sweet_glint_emitted:
				_lmb_sweet_glint_emitted = true
				_stop_charge_coil_loop()
				if m.sfx != null:
					m.sfx.play_combo_glint(false, _get_active_hero_id())
				if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("spawn_combo_weapon_glint_3d"):
					m.diorama_3d.spawn_combo_weapon_glint_3d(pw_ch + aim_dir * 22.0, hz_ch + 0.55, Color("#fef08a"), true)
				if m.ui != null and m.ui.has_method("notify_combo_beat"):
					m.ui.notify_combo_beat("GLINT_OPEN", "SWEET-SPOT HEAVY", "", Color("#fef08a"), aim_dir)
			if m.ui != null and m.ui.has_method("set_portrait_anticipation"):
				m.ui.set_portrait_anticipation(1.0)
		elif lmb_charging and lmb_charge_t > 0.62:
			_stop_charge_coil_loop()
			if not _lmb_sweet_glint_cleared:
				_lmb_sweet_glint_cleared = true
				if m.ui != null:
					if m.ui.has_method("set_portrait_anticipation"):
						m.ui.set_portrait_anticipation(0.52)
					if m.ui.has_method("get_portrait_combo_phase") and str(m.ui.get_portrait_combo_phase()) == "GLINT_OPEN" and m.ui.has_method("clear_combo_glint_border"):
						m.ui.clear_combo_glint_border()
	if guard_active:
		guard_hold_t += real_dt
	if parry_window_t > 0.0:
		parry_window_t = maxf(0.0, parry_window_t - real_dt)
	if parry_cd > 0.0:
		parry_cd = maxf(0.0, parry_cd - real_dt)
	if guard_lockout_t > 0.0:
		guard_lockout_t = maxf(0.0, guard_lockout_t - real_dt)
	if warcry_brace_t > 0.0:
		warcry_brace_t = maxf(0.0, warcry_brace_t - real_dt)
		if warcry_brace_t <= 0.0:
			warcry_parry_bonus_s = 0.0
	if _last_parry_riposte_t > 0.0:
		_last_parry_riposte_t = maxf(0.0, _last_parry_riposte_t - real_dt)
	if _ram_cleave_prime_t > 0.0:
		_ram_cleave_prime_t = maxf(0.0, _ram_cleave_prime_t - real_dt)
	if _fp_swing_t > 0.0:
		_fp_swing_t = maxf(0.0, _fp_swing_t - real_dt)
	if _fp_parry_flash_t > 0.0:
		_fp_parry_flash_t = maxf(0.0, _fp_parry_flash_t - real_dt)

	# 2) Cooldowns & pair-collision debounce timers (jump_cd ticks only while grounded -> zero bunnyhop!)
	if not is_player_airborne():
		jump_cd = maxf(0.0, jump_cd - real_dt)
	iframe_timer = maxf(0.0, iframe_timer - real_dt)
	graze_slow_timer = maxf(0.0, graze_slow_timer - real_dt)
	adrenaline_slow_timer = maxf(0.0, adrenaline_slow_timer - real_dt)
	if adrenaline_slow_timer <= 0.0:
		adrenaline_target_scale = 0.42
	graze_cd = maxf(0.0, graze_cd - real_dt)
	melee_cd = maxf(0.0, melee_cd - real_dt)
	kick_cd = maxf(0.0, kick_cd - real_dt)
	lure_cd = maxf(0.0, lure_cd - real_dt)
	for aid in ability_cd_sec.keys().duplicate():
		var rem: float = float(ability_cd_sec[aid]) - real_dt
		if rem <= 0.01:
			ability_cd_sec.erase(aid)
		else:
			ability_cd_sec[aid] = rem
	for pk_cd in pair_hit_cd.keys().duplicate():
		var pr: float = float(pair_hit_cd[pk_cd]) - sim_dt
		if pr <= 0.0:
			pair_hit_cd.erase(pk_cd)
		else:
			pair_hit_cd[pk_cd] = pr

	# 2b) Drain 115ms Input Buffer on the exact first legal frame after cooldown/hitstop clears!
	_drain_buffered_input()

	# 3) Mouse Aim Vector (preserve clean inward spawn facing on fresh floor load until cursor actually moves inside viewport!)
	if m.is_inside_tree() and not demo_on:
		var p_wpos: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
		var p_ey: float = float(m.player_ent.get("visual_elev_y", 0.0))
		var vp_sz_rt: Vector2 = m.get_viewport_rect().size
		var cur_ms: Vector2 = m.get_viewport().get_mouse_position() if m.get_viewport() != null else Vector2(-99999.0, -99999.0)
		var mouse_in_vp: bool = (vp_sz_rt.x > 1.0 and vp_sz_rt.y > 1.0 and cur_ms.x >= 0.0 and cur_ms.y >= 0.0 and cur_ms.x <= vp_sz_rt.x and cur_ms.y <= vp_sz_rt.y)
		if _mouse_aim_locked_until_move and mouse_in_vp:
			if _spawn_mouse_screen.x < -1000.0:
				_spawn_mouse_screen = cur_ms
			elif cur_ms.distance_squared_to(_spawn_mouse_screen) > 9.0:
				_mouse_aim_locked_until_move = false
		var ots_cap_aim: bool = (m.diorama_3d != null and m.diorama_3d.active and bool(m.diorama_3d.get("_cam_ots_mouse_captured")))
		if not ots_cap_aim:
			_fp_magnet_deg = 0.0
			_fp_magnet_target = {}
		if ots_cap_aim:
			var yr_ca: float = deg_to_rad(float(m.diorama_3d.get("_cam_yaw_deg")))
			aim_dir = _apply_fp_reticle_magnetism(p_wpos, Vector2(-sin(yr_ca), -cos(yr_ca)))
			var hit_w_ca: Vector2 = p_wpos + aim_dir * 160.0
			if not _fp_magnet_target.is_empty() and _fp_magnet_target.has("wpos"):
				hit_w_ca = _fp_magnet_target["wpos"]
			elif m.diorama_3d.cam3d != null and m.diorama_3d.cam3d.is_inside_tree():
				var ray_hit_ca: Vector2 = m.diorama_3d.screen_to_sim_world(vp_sz_rt * 0.5, false)
				if ray_hit_ca.is_finite():
					var to_hit_ca: Vector2 = ray_hit_ca - p_wpos
					if to_hit_ca.dot(aim_dir) > 16.0:
						var hit_d_ca: float = to_hit_ca.length()
						var clamped_d_ca: float = clampf(hit_d_ca, 40.0, 420.0)
						hit_w_ca = p_wpos + (to_hit_ca / maxf(hit_d_ca, 0.001)) * clamped_d_ca
			aim_world = hit_w_ca
			m.last_move_dir = Vector2i(signi(int(round(aim_dir.x))), signi(int(round(aim_dir.y))))
			if is_instance_valid(aim_reticle):
				aim_reticle.visible = false
		elif not _mouse_aim_locked_until_move and mouse_in_vp:
			var mouse_w: Vector2 = m.get_aim_mouse_world(true)
			aim_world = mouse_w - Vector2(0.0, p_ey)
			var dv: Vector2 = aim_world - p_wpos
			if dv.length_squared() > 4.0:
				aim_dir = dv.normalized()
				m.last_move_dir = Vector2i(signi(int(round(aim_dir.x))), signi(int(round(aim_dir.y))))
			if is_instance_valid(aim_reticle):
				aim_reticle.visible = true
				aim_reticle.position = mouse_w
				aim_reticle.rotation += real_dt * (2.6 if focus_active else 0.9)
		else:
			aim_world = p_wpos + aim_dir * 120.0
			if is_instance_valid(aim_reticle):
				aim_reticle.visible = false

	# 4) Player WASD Continuous Movement & Universal Momentum Jump
	_step_player_movement(player_dt, real_dt, sim_dt)

	# 5) Continuous Kinetic Physics, Flood Currents, Pendulums, Tethers, Wards & Clockwork Obstacles
	_step_flood_currents(sim_dt)
	_step_pendulums(sim_dt)
	_step_kinetic_bodies(sim_dt)
	_step_tethers_and_wards(sim_dt)
	if m.obstacles_sys != null:
		m.obstacles_sys.step(sim_dt, real_dt)

	# 6) Real-Time Projectiles (Marksman Bolts, Zealot Orbs, Slag Coin Lures)
	_step_projectiles(sim_dt)

	# 7) Real-Time Hitman-Style Enemy AI & Live Windup Telegraphs
	_step_enemies(sim_dt)
	_resolve_all_actor_overlaps()
	_rebuild_rt_telegraphs()

	# 8) Conserved Real-Time Fluid, Fire, Gas & Hazard Heartbeat
	_step_pending_aftershocks(sim_dt)
	_step_world_chemistry(sim_dt)
	_step_action_channel(real_dt)

	# 9) Smooth Camera Follow (Hero + subtle cursor lead; lock directly onto hero in Band-3 OTS so pivot never orbits!)
	var pw_cam: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
	var pe_cam: float = float(m.player_ent.get("visual_elev_y", 0.0))
	var ots_cam_on: bool = (m.diorama_3d != null and m.diorama_3d.active and bool(m.diorama_3d.get("_cam_ots_snap_active")))
	if ots_cam_on:
		m.cam.position = pw_cam + Vector2(0.0, pe_cam)
	else:
		var lead: Vector2 = (aim_world - pw_cam).limit_length(46.0) * 0.45
		var cam_target: Vector2 = pw_cam + Vector2(0.0, pe_cam) + lead
		m.cam.position = m.cam.position.lerp(cam_target, minf(1.0, real_dt * 10.5))

	# 10) Update Kick Preview, Context [E] Prompt, & Crucible Focus Instinct Links
	_update_rt_previews(real_dt)

	# 11) Periodic HUD refresh for Focus bar, Dash pip, and real-time spell cooldown counters
	hud_sync_accum += real_dt
	if hud_sync_accum >= 0.10:
		hud_sync_accum = 0.0
		m.ui.sync_realtime_hud()

# ------------------------------------------------------------------------------
# Player WASD Continuous Movement & Universal Momentum Jump
# ------------------------------------------------------------------------------

func get_high_ground_modifiers(attacker_elev: int, defender_elev: int) -> Dictionary:
	var diff: int = attacker_elev - defender_elev
	if diff <= 0:
		return {"tiers": 0, "dmg_mult": 1.0, "kb_mult": 1.0, "label": ""}
	if diff == 1:
		return {"tiers": 1, "dmg_mult": 1.25, "kb_mult": 1.20, "label": "▲ HIGH GROUND +25%"}
	return {"tiers": diff, "dmg_mult": 1.50, "kb_mult": 1.20, "label": "▲▲ PLUNGE +50%"}

func get_footing_modifiers(ent: Dictionary) -> Dictionary:
	var solid: Dictionary = {
		"grade": "SOLID",
		"surf": "",
		"atk_mult": 1.0,
		"kick_mult": 1.0,
		"kb_taken_mult": 1.0,
		"dmg_taken_mult": 1.0,
		"rec_mult": 1.0,
		"recoil_px": 0.0,
		"hud_label": "",
		"hud_col": Color.WHITE,
	}
	if ent.is_empty() or m == null:
		return solid
	if float(ent.get("height_z", 0.0)) > 0.14 or str(ent.get("platform_id", "")) != "":
		return solid
	if m.living != null and m.living.is_crane_swing_active(ent):
		return solid
	if ent == m.player_ent and (flume_ride_active or is_player_clearing_floor()):
		return solid
	var tp: Vector2i = ent.get("pos", Vector2i(-1, -1))
	var sf: String = str(m.surfaces.get(tp, ""))
	if sf == "WET":
		return {
			"grade": "WET",
			"surf": "WET",
			"atk_mult": 0.85,
			"kick_mult": 0.85,
			"kb_taken_mult": 1.15,
			"dmg_taken_mult": 1.00,
			"rec_mult": 1.10,
			"recoil_px": 0.0,
			"hud_label": "💧 HEAVY FOOTING (-15%)",
			"hud_col": Color("#38bdf8"),
		}
	if sf == "OIL":
		return {
			"grade": "OIL",
			"surf": "OIL",
			"atk_mult": 0.75,
			"kick_mult": 0.75,
			"kb_taken_mult": 1.35,
			"dmg_taken_mult": 1.15,
			"rec_mult": 1.20,
			"recoil_px": 55.0,
			"hud_label": "🛢 POOR FOOTING (-25%)",
			"hud_col": Color("#c084fc"),
		}
	if sf == "ICE":
		if ent == m.player_ent and str(_pstat("quirk_id", "")) == "EARTHBREAKER":
			return {
				"grade": "ICE_CLEATED",
				"surf": "ICE",
				"atk_mult": 0.825,
				"kick_mult": 0.825,
				"kb_taken_mult": 1.30,
				"dmg_taken_mult": 1.12,
				"rec_mult": 1.15,
				"recoil_px": 45.0,
				"hud_label": "🧊 CLEATED ICE (-17%)",
				"hud_col": Color("#67e8f9"),
			}
		return {
			"grade": "ICE",
			"surf": "ICE",
			"atk_mult": 0.65,
			"kick_mult": 0.65,
			"kb_taken_mult": 1.60,
			"dmg_taken_mult": 1.25,
			"rec_mult": 1.30,
			"recoil_px": 125.0,
			"hud_label": "🧊 NO TRACTION (-35%)",
			"hud_col": Color("#67e8f9"),
		}
	return solid

func _fire_bellows_overstoke(ob: Dictionary) -> bool:
	if ob.is_empty() or m == null or m.obstacles_sys == null or not m.obstacles_sys.has_method("trigger_bellows_overstoke"):
		return false
	m.furnace_overstoked = true
	var fired: bool = m.obstacles_sys.trigger_bellows_overstoke(ob)
	if fired and m.has_method("check_thermal_shock_cataclysm"):
		m.check_thermal_shock_cataclysm(ob.get("pos", Vector2i(-1, -1)))
	return fired

func _sync_audio_listener_context(real_dt: float = 0.0) -> void:
	if m == null or m.sfx == null or m.player_ent.is_empty():
		return
	var pw_a: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent.get("pos", Vector2i.ZERO))) as Vector2
	var best_wf_d2: float = 999999999.0
	var best_wf_wpos: Vector2 = Vector2.INF
	if not m.waterfall_flumes.is_empty():
		for fl_v in m.waterfall_flumes:
			var fl: Dictionary = fl_v as Dictionary
			var src_hp: Vector2i = fl.get("source_hazard", Vector2i(-1, -1))
			if m.wall_hazards.has(src_hp):
				var wh_f: Dictionary = m.wall_hazards[src_hp]
				if not (bool(wh_f.get("continuous_flow", false)) or bool(wh_f.get("ruptured", false))):
					continue
			for wp_v in fl.get("waypoints", []):
				var wp_w: Vector2 = _tile_center(wp_v as Vector2i)
				var d2: float = pw_a.distance_squared_to(wp_w)
				if d2 < best_wf_d2:
					best_wf_d2 = d2
					best_wf_wpos = wp_w
	var wf_dist: float = sqrt(best_wf_d2) if best_wf_d2 < 99999999.0 else 99999.0

	var combat_count: int = 0
	var boss_engaged: bool = false
	var closest_d2: float = 999999999.0
	var combat_rad_sq: float = 900.0 * 900.0
	for e_v in m.entities:
		if str(e_v.get("kind", "")) != "MONSTER" or int(e_v.get("hp", 0)) <= 0:
			continue
		var ew_c: Vector2 = e_v.get("wpos", _tile_center(e_v.get("pos", Vector2i.ZERO))) as Vector2
		var ed2: float = pw_a.distance_squared_to(ew_c)
		if ed2 > combat_rad_sq:
			continue
		var e_alert: String = str(e_v.get("alert", "UNWARY"))
		var e_ai: String = str(e_v.get("ai_state", ""))
		var e_phase: String = str(e_v.get("combat_phase", ""))
		if e_alert == "HOSTILE" or e_ai in ["CHASE", "ATTACK", "WINDUP"] or e_phase == "WINDUP":
			combat_count += 1
			if ed2 < closest_d2:
				closest_d2 = ed2
			if bool(e_v.get("is_boss", false)) or bool(e_v.get("is_overseer", false)) or str(e_v.get("archetype", "")) == "BOSS":
				boss_engaged = true
	var lockdown_on: bool = bool(m.garrison_lockdown)
	var overstoked_on: bool = bool(m.furnace_overstoked)
	var crown_on: bool = bool(m.has_crown)
	var in_combat: bool = (combat_count > 0 or lockdown_on or overstoked_on or crown_on)
	var threat_intensity: float = 0.0
	if in_combat:
		var prox_bonus: float = clampf(1.0 - sqrt(closest_d2) / 900.0, 0.0, 1.0) * 0.25 if combat_count > 0 else 0.0
		threat_intensity = clampf(float(combat_count) * 0.22 + prox_bonus + (0.25 if lockdown_on else 0.0) + (0.30 if overstoked_on else 0.0) + (0.35 if boss_engaged else 0.0) + (0.40 if crown_on else 0.0), 0.0, 1.0)
	var is_apex: bool = (boss_engaged or overstoked_on or crown_on or (lockdown_on and combat_count >= 3))
	var list_wpos: Vector2 = pw_a
	var cam_yaw_a: float = 0.0
	if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("get_audio_listener_focus_2d_and_yaw"):
		var lf: Dictionary = m.diorama_3d.get_audio_listener_focus_2d_and_yaw()
		if bool(lf.get("active", false)):
			list_wpos = lf.get("wpos", pw_a) as Vector2
			cam_yaw_a = float(lf.get("yaw_deg", 0.0))
	var zone_a: String = m.resolve_audio_acoustic_zone(_world_to_tile(list_wpos)) if m.has_method("resolve_audio_acoustic_zone") else ""
	m.sfx.update_listener_context(list_wpos, wf_dist, in_combat, threat_intensity, is_apex, best_wf_wpos, cam_yaw_a, zone_a)

	var p_hp_a: int = int(m.player_ent.get("hp", 0))
	var p_max_hp_a: int = int(m.player_ent.get("max_hp", 0))
	var invuln_mode_a: bool = (
		(m.is_sandbox_mode and m.sandbox != null and (str(m.sandbox.health_mode) == "INVINCIBLE" or m.sandbox.is_demo_active()))
		or (m.is_map_maker_mode and m.map_maker != null and (bool(m.map_maker.is_editing) or bool(m.map_maker.god_mode)))
	)
	var low_blend: float = 0.0
	if p_hp_a > 0 and p_max_hp_a > 0 and not invuln_mode_a:
		var hp_ratio_a: float = float(p_hp_a) / float(p_max_hp_a)
		low_blend = clampf((0.28 - hp_ratio_a) / 0.18, 0.0, 1.0)
	m.sfx.set_low_hp_blend(low_blend)

	# Throttled pooled continuous loops (burning fire centroid & fastest rolling boulder) — every 0.12s!
	if real_dt > 0.0:
		_audio_env_accum += real_dt
		if _audio_env_accum < 0.12:
			return
		_audio_env_accum = 0.0
	var fire_rad: float = 480.0
	var fire_rad_sq: float = fire_rad * fire_rad
	var fire_cnt: int = 0
	var fire_w_sum: float = 0.0
	var fire_pos_sum := Vector2.ZERO
	if not m.surfaces.is_empty():
		if m.surfaces.size() <= 400:
			for stp_v in m.surfaces:
				if str(m.surfaces[stp_v]) != "BURNING":
					continue
				var tw_f: Vector2 = _tile_center(stp_v as Vector2i)
				var fd2: float = pw_a.distance_squared_to(tw_f)
				if fd2 <= fire_rad_sq:
					var fw: float = clampf(1.0 - sqrt(fd2) / fire_rad, 0.15, 1.0)
					fire_pos_sum += tw_f * fw
					fire_w_sum += fw
					fire_cnt += 1
		else:
			var pt_f: Vector2i = m.player_ent.get("pos", _world_to_tile(pw_a)) as Vector2i
			for dy_f in range(-10, 11):
				for dx_f in range(-10, 11):
					var stp_l := Vector2i(pt_f.x + dx_f, pt_f.y + dy_f)
					if str(m.surfaces.get(stp_l, "")) != "BURNING":
						continue
					var tw_l: Vector2 = _tile_center(stp_l)
					var fd2_l: float = pw_a.distance_squared_to(tw_l)
					if fd2_l <= fire_rad_sq:
						var fw_l: float = clampf(1.0 - sqrt(fd2_l) / fire_rad, 0.15, 1.0)
						fire_pos_sum += tw_l * fw_l
						fire_w_sum += fw_l
						fire_cnt += 1
	if not m.burning_oil_water.is_empty():
		for bow_v in m.burning_oil_water:
			var tw_b: Vector2 = _tile_center(bow_v as Vector2i)
			var bd2_f: float = pw_a.distance_squared_to(tw_b)
			if bd2_f <= fire_rad_sq:
				var fw_b: float = clampf(1.0 - sqrt(bd2_f) / fire_rad, 0.15, 1.0)
				fire_pos_sum += tw_b * fw_b
				fire_w_sum += fw_b
				fire_cnt += 1
	if fire_cnt > 0:
		var fire_centroid: Vector2 = fire_pos_sum / maxf(fire_w_sum, 0.001)
		var fire_db: float = clampf(-20.0 + float(mini(fire_cnt, 16)) * 0.75, -20.0, -8.0)
		m.sfx.upsert_loop("_fire_bed", "loop_fire_burn", fire_centroid, fire_db, 1.0, true, "Ambience")
		_fire_loop_active = true
	elif _fire_loop_active:
		m.sfx.stop_loop("_fire_bed", 0.25)
		_fire_loop_active = false

	var boulder_rad_sq: float = 700.0 * 700.0
	var best_b_score: float = 0.0
	var best_b_spd: float = 0.0
	var best_b_mass: float = 1.0
	var best_b_wpos := Vector2.ZERO
	var best_b_vel := Vector2.ZERO
	var best_b_tile := Vector2i.ZERO
	var best_b_on_plat: bool = false
	var found_boulder: bool = false
	for ent_b in m.entities:
		if str(ent_b.get("prop_kind", "")) != "BOULDER" or int(ent_b.get("hp", 0)) <= 0 or float(ent_b.get("height_z", 0.0)) > 0.18:
			continue
		var bv: Vector2 = ent_b.get("vel", Vector2.ZERO) as Vector2
		var b_spd_sq: float = bv.length_squared()
		if b_spd_sq <= 45.0 * 45.0:
			continue
		var bw_r: Vector2 = ent_b.get("wpos", _tile_center(ent_b.get("pos", Vector2i.ZERO))) as Vector2
		if pw_a.distance_squared_to(bw_r) > boulder_rad_sq:
			continue
		var b_spd: float = sqrt(b_spd_sq)
		var b_mass: float = get_entity_mass(ent_b)
		var b_score: float = b_mass * b_spd
		if b_score > best_b_score:
			best_b_score = b_score
			best_b_spd = b_spd
			best_b_mass = b_mass
			best_b_wpos = bw_r
			best_b_vel = bv
			best_b_tile = ent_b.get("pos", Vector2i.ZERO) as Vector2i
			best_b_on_plat = (str(ent_b.get("platform_id", "")) != "")
			found_boulder = true
	if found_boulder:
		var b_raw_surf: String = "" if best_b_on_plat else str(m.surfaces.get(best_b_tile, ""))
		var b_surf_a: String = _resolve_audio_surface(best_b_tile, b_raw_surf, m.is_foundry_metal_plate_at(best_b_tile), best_b_on_plat)
		var b_loop_key: String = "loop_boulder_stone"
		if b_surf_a == "ICE":
			b_loop_key = "loop_boulder_ice"
		elif b_surf_a == "METAL" or b_surf_a == "GRATE":
			b_loop_key = "loop_boulder_metal"
		elif b_surf_a == "WATER":
			b_loop_key = "loop_boulder_water"
		var b_energy: float = clampf((best_b_mass * best_b_spd - 100.0) / 1400.0, 0.0, 1.0)
		var b_db: float = lerpf(-18.5, -6.5, b_energy)
		var b_base_pitch: float = lerpf(0.84, 1.24, b_energy)
		var to_p_b: Vector2 = pw_a - best_b_wpos
		var d_b: float = to_p_b.length()
		var radial_v: float = (best_b_vel.dot(to_p_b) / d_b) if d_b > 1.0 else 0.0
		var doppler_mult: float = 1.0 + clampf(radial_v / 600.0, -1.0, 1.0) * 0.08
		m.sfx.upsert_loop("_boulder_roll", b_loop_key, best_b_wpos, b_db, clampf(b_base_pitch * doppler_mult, 0.72, 1.40), true, "World_SFX")
		_boulder_loop_active = true
	elif _boulder_loop_active:
		m.sfx.stop_loop("_boulder_roll", 0.16)
		_boulder_loop_active = false

func _is_flume_side_entry(fl: Dictionary, tp: Vector2i) -> bool:
	for st_v in fl.get("side_entry_tiles", []):
		if (st_v as Vector2i) == tp:
			return true
	return false

func _find_active_flume_for_tile(tp: Vector2i, include_side_entries: bool = false) -> Dictionary:
	if m == null or m.waterfall_flumes.is_empty():
		return {}
	for fl_v in m.waterfall_flumes:
		var fl: Dictionary = fl_v as Dictionary
		var src_hp: Vector2i = fl.get("source_hazard", Vector2i(-1, -1))
		if not m.wall_hazards.has(src_hp):
			continue
		var wh_f: Dictionary = m.wall_hazards[src_hp]
		if not (bool(wh_f.get("continuous_flow", false)) or bool(wh_f.get("ruptured", false))):
			continue
		for et_v in fl.get("entry_tiles", []):
			if (et_v as Vector2i) == tp:
				return fl
		if include_side_entries and _is_flume_side_entry(fl, tp):
			return fl
	return {}

func _build_flume_curve(start_w: Vector2, start_tp: Vector2i, fl: Dictionary, use_secret: bool = false, start_y3_override: float = -99.0) -> Dictionary:
	var pts: Array[Vector2] = [start_w]
	var y0: float = start_y3_override if start_y3_override > -50.0 else _elev_to_y3(m._get_elev(start_tp))
	var els: Array[float] = [y0]
	var sec_land_v: Vector2i = fl.get("secret_landing_tile", Vector2i(-1, -1))
	var has_secret: bool = (sec_land_v != Vector2i(-1, -1))
	var eff_secret: bool = use_secret and has_secret
	var raw_wps: Array = fl.get("secret_waypoints", []) if eff_secret else fl.get("waypoints", [])
	var landing: Vector2i = sec_land_v if eff_secret else fl.get("landing_tile", start_tp)
	var start_idx: int = 0
	if not eff_secret:
		var best_wp_d: float = 999999.0
		for i in range(raw_wps.size()):
			var wpi: Vector2i = raw_wps[i] as Vector2i
			var di: float = Vector2(wpi - start_tp).length()
			if di < best_wp_d:
				best_wp_d = di
				start_idx = i
	for i in range(start_idx, raw_wps.size()):
		var wpi: Vector2i = raw_wps[i] as Vector2i
		if wpi == start_tp and i == start_idx:
			continue
		var wp_w: Vector2 = _tile_center(wpi)
		if wp_w.distance_to(pts[pts.size() - 1]) < 4.0:
			continue
		pts.append(wp_w)
		var y3_w: float = _elev_to_y3(m._get_elev(wpi))
		if m.chasms.has(wpi) and i >= 0:
			y3_w = maxf(0.55, els[els.size() - 1] * 0.65)
		els.append(y3_w)
	var land_w: Vector2 = _tile_center(landing)
	if pts[pts.size() - 1].distance_to(land_w) > 4.0:
		pts.append(land_w)
		els.append(_elev_to_y3(m._get_elev(landing)))
	var dur: float = 0.65 if eff_secret else float(fl.get("dur", 1.95))
	if not eff_secret and has_secret:
		dur = maxf(dur, 1.85)
		var sw_u: Array = fl.get("secret_window_u", [])
		if sw_u.size() >= 2:
			var span_u: float = maxf(0.0, float(sw_u[1]) - float(sw_u[0]))
			if span_u > 0.05 and span_u * dur < 0.55:
				dur = clampf(0.58 / span_u, 1.85, 2.25)
	return {"points": pts, "elevs": els, "landing": landing, "dur": dur}

func _sample_flume_curve(pts: Array[Vector2], els: Array[float], u: float) -> Dictionary:
	if pts.size() <= 1:
		return {"wpos": pts[0] if not pts.is_empty() else Vector2.ZERO, "y3": els[0] if not els.is_empty() else 0.0, "dir": Vector2.DOWN}
	var seg_lens: Array[float] = []
	var tot_len: float = 0.0
	for i in range(pts.size() - 1):
		var sl: float = maxf(1.0, pts[i].distance_to(pts[i + 1]))
		seg_lens.append(sl)
		tot_len += sl
	var target_d: float = clampf(u, 0.0, 1.0) * tot_len
	var acc: float = 0.0
	for i in range(seg_lens.size()):
		var sl: float = seg_lens[i]
		if target_d <= acc + sl or i == seg_lens.size() - 1:
			var st: float = clampf((target_d - acc) / sl, 0.0, 1.0)
			var w_out: Vector2 = pts[i].lerp(pts[i + 1], st)
			var y_out: float = lerpf(els[i], els[i + 1], st)
			# Parabolic splash arc when vaulting over the waterfall abyss!
			var mid_tp: Vector2i = _world_to_tile(pts[i].lerp(pts[i + 1], 0.5))
			if m.chasms.has(mid_tp):
				y_out += sin(st * PI) * 0.55
			var d_out: Vector2 = (pts[i + 1] - pts[i]).normalized()
			return {"wpos": w_out, "y3": y_out, "dir": d_out}
		acc += sl
	return {"wpos": pts[pts.size() - 1], "y3": els[els.size() - 1], "dir": Vector2.RIGHT}

func start_hero_flume_ride(fl: Dictionary) -> bool:
	if fl.is_empty() or m == null or m.player_ent.is_empty():
		return false
	var p: Dictionary = m.player_ent
	var pw: Vector2 = p.get("wpos", _tile_center(p["pos"]))
	var curve: Dictionary = _build_flume_curve(pw, p["pos"], fl, false)
	flume_ride_active = true
	flume_ride_t = 0.0
	flume_ride_dur = float(curve["dur"])
	flume_ride_points = curve["points"]
	flume_ride_elevs = curve["elevs"]
	flume_ride_landing = curve["landing"]
	flume_ride_data = fl
	flume_glint_emitted = false
	flume_catch_window_active = false
	flume_catch_prompt = ""
	flume_diverted_secret = false
	flume_foam_accum = 0.0
	p["platform_id"] = ""
	p["platform_deck_z"] = 0.0
	p["air_above_deck_z"] = 0.0
	p["platform_jump_active"] = true
	p["platform_jump_y3"] = float(flume_ride_elevs[0])
	p["platform_base_y3"] = float(flume_ride_elevs[0])
	jump_active = false
	player_arc_height_z = 0.0
	player_arc_vel_z = 0.0
	interrupt_action_channel("")
	if m.combo != null:
		m.combo.register_link("WATERFALL FLUME!")
	if m.sfx != null:
		m.sfx.play_at("splash", pw, -5.0, 1.08)
		m.sfx.upsert_loop("_flume_ride", "loop_flume_ride", pw, -8.5, 0.96, false, "Hero_Combat")
		_flume_loop_active = true
	m._spawn_popup(p["pos"], "🌊 RIDING THE WATERFALL!", Color("#38bdf8"))
	if m.diorama_3d != null and m.diorama_3d.has_method("spawn_flume_foam_burst_3d"):
		m.diorama_3d.spawn_flume_foam_burst_3d(pw, float(flume_ride_elevs[0]))
	if m.has_method("play_entity_foundry_action"):
		m.play_entity_foundry_action(p, "Flume_Slide", 0.10)
	return true

func launch_entity_down_flume(ent: Dictionary, fl: Dictionary, via_side: bool = false, popup_text: String = "🌊 SWEPT DOWN FLUME!") -> bool:
	if m == null or ent.is_empty() or fl.is_empty():
		return false
	if int(ent.get("hp", 0)) <= 0 or ent == m.player_ent or str(ent.get("kind", "")) == "PLAYER" or m._is_immovable(ent):
		return false
	var eid: String = str(ent.get("id", ""))
	for fr_ex in entity_flume_rides:
		var fe_ex: Dictionary = fr_ex.get("ent", {})
		if (eid != "" and str(fe_ex.get("id", "")) == eid) or fe_ex == ent:
			return false
	if not ent.has("wpos"):
		init_entity(ent)
	var start_tp: Vector2i = ent.get("pos", Vector2i.ZERO)
	var ec: Dictionary = _build_flume_curve(ent["wpos"] as Vector2, start_tp, fl, via_side)
	entity_flume_rides.append({
		"ent": ent, "t": 0.0, "dur": float(ec["dur"]),
		"points": ec["points"], "elevs": ec["elevs"], "landing": ec["landing"],
		"foam_acc": 0.0,
	})
	ent["platform_id"] = ""
	ent["platform_jump_active"] = true
	ent["pending_cliff_fall"] = false
	ent.erase("cliff_fall_from_elev")
	m._spawn_popup(start_tp, popup_text, Color("#38bdf8"))
	if m.has_method("record_chain_event"):
		m.record_chain_event("CARRIER_TRANSPORT", {"kind": "FLUME", "entity": ent, "pos": start_tp, "landing": ec["landing"]})
	return true

func divert_flume_to_secret() -> bool:
	if not flume_ride_active or not flume_catch_window_active or flume_diverted_secret or flume_ride_data.is_empty():
		return false
	if m == null or m.player_ent.is_empty():
		return false
	var sec_land: Vector2i = flume_ride_data.get("secret_landing_tile", Vector2i(-1, -1))
	if sec_land == Vector2i(-1, -1):
		return false
	var p: Dictionary = m.player_ent
	var pw: Vector2 = p.get("wpos", _tile_center(p["pos"]))
	var cur_y3: float = float(p.get("platform_jump_y3", _elev_to_y3(m._get_elev(p["pos"]))))
	var curve: Dictionary = _build_flume_curve(pw, p["pos"], flume_ride_data, true, cur_y3)
	flume_ride_points = curve["points"]
	flume_ride_elevs = curve["elevs"]
	flume_ride_landing = sec_land
	flume_ride_t = 0.0
	flume_ride_dur = 0.65
	flume_diverted_secret = true
	flume_catch_window_active = false
	flume_catch_prompt = ""
	refund_focus(16.0)
	if m.combo != null:
		m.combo.register_link("HIDDEN GROTTO CATCH!")
	var wow_grotto_active: bool = (m.wow != null and m.wow.is_active_foundry())
	if m.sfx != null and not wow_grotto_active:
		m.sfx.play("flume_secret_enter", -5.0)
	m._spawn_hit_sparks(p["pos"], Color("#fde047"), 14)
	m._spawn_popup(p["pos"], "✦ HIDDEN GROTTO CATCH!", Color("#fde047"))
	if m.wow != null:
		m.wow.on_grotto_catch(p)
	if m.diorama_3d != null and m.diorama_3d.has_method("spawn_flume_foam_burst_3d"):
		m.diorama_3d.spawn_flume_foam_burst_3d(pw, cur_y3)
	if m.has_method("play_entity_foundry_action"):
		m.play_entity_foundry_action(p, "Flume_Catch_Vault", 0.06)
	if DisplayServer.get_name() != "headless" and m.is_inside_tree() and m.vfx != null and m.vfx.has_method("do_hitstop"):
		m.vfx.do_hitstop(0.08, 0.45)
	if m.ui != null and m.ui.has_method("sync_realtime_hud"):
		m.ui.sync_realtime_hud()
	return true

func on_zipline_ride_started(min_dur: float = 0.45) -> void:
	_zipline_anim_active = true
	_zipline_anim_t = maxf(0.20, min_dur)
	if m != null and not m.player_ent.is_empty():
		var p_z: Dictionary = m.player_ent
		var hz_z: float = maxf(player_arc_height_z, float(p_z.get("height_z", 0.48)))
		player_arc_height_z = hz_z
		player_arc_vel_z = maxf(player_arc_vel_z, float(p_z.get("vel_z", 2.6)))
		_jump_peak_z = maxf(_jump_peak_z, hz_z)
		var tp_z: Vector2i = p_z.get("pos", Vector2i.ZERO)
		jump_last_safe_tile = tp_z
		jump_last_safe_pos = p_z.get("wpos", _tile_center(tp_z)) as Vector2
		if m.has_method("play_entity_foundry_action"):
			m.play_entity_foundry_action(p_z, "Zipline_Hang", 0.08)
		var is_crane_z: bool = (m.living != null and m.living.has_method("is_crane_swing_active") and bool(m.living.is_crane_swing_active(p_z)))
		if not is_crane_z and m.sfx != null:
			m.sfx.play_cue("zipline_pulley_whine", jump_last_safe_pos, {"spatial": true})

func _step_player_movement(player_dt: float, real_dt: float, sim_dt_in: float = -1.0, move_in_override: Vector2 = Vector2.ZERO) -> void:
	var p: Dictionary = m.player_ent
	var wpos: Vector2 = p.get("wpos", _tile_center(p["pos"]))
	var vel: Vector2 = p.get("vel", Vector2.ZERO)
	var old_tile: Vector2i = p["pos"]

	flume_ride_cd = maxf(0.0, flume_ride_cd - real_dt)
	if _zipline_anim_t > 0.0:
		_zipline_anim_t = maxf(0.0, _zipline_anim_t - real_dt)
	if flume_ride_active:
		var fl_dt: float = sim_dt_in if sim_dt_in >= 0.0 else clampf(real_dt * time_scale, 0.0, 0.05)
		flume_ride_t += fl_dt
		var u_fl: float = clampf(flume_ride_t / maxf(0.1, flume_ride_dur), 0.0, 1.0)
		var samp: Dictionary = _sample_flume_curve(flume_ride_points, flume_ride_elevs, u_fl)
		var new_fw: Vector2 = samp["wpos"]
		var new_fy3: float = float(samp["y3"])
		var fdir_v: Vector2 = samp["dir"]
		p["wpos"] = new_fw
		p["pos"] = _world_to_tile(new_fw)
		p["vel"] = fdir_v * 240.0
		p["platform_id"] = ""
		p["platform_jump_active"] = true
		p["platform_jump_y3"] = new_fy3
		p["platform_base_y3"] = new_fy3
		p["visual_elev_y"] = -new_fy3 * 18.0
		p["height_z"] = 0.0
		if is_instance_valid(p.get("rig3d")) and fdir_v.length_squared() > 0.01:
			(p["rig3d"] as CharacterRig3D).face_vector(fdir_v)
		if u_fl < 1.0 and m.sfx != null:
			var fl_pitch: float = lerpf(0.94, 1.22, u_fl) + (0.10 if flume_diverted_secret else 0.0)
			m.sfx.upsert_loop("_flume_ride", "loop_flume_ride", new_fw, -8.5, fl_pitch, false, "Hero_Combat")
			_flume_loop_active = true
		# Flash [E] Secret Hidden-Grotto Catch Window!
		if not flume_diverted_secret and not flume_ride_data.is_empty():
			var sw_u: Array = flume_ride_data.get("secret_window_u", [])
			var sec_land_w: Vector2i = flume_ride_data.get("secret_landing_tile", Vector2i(-1, -1))
			if sw_u.size() >= 2 and sec_land_w != Vector2i(-1, -1):
				var in_win: bool = (u_fl >= float(sw_u[0]) and u_fl <= float(sw_u[1]))
				if in_win:
					if not flume_catch_window_active:
						flume_catch_window_active = true
						flume_catch_prompt = str(flume_ride_data.get("secret_prompt", "⚡ [E] CATCH GROTTO LEDGE!"))
						if not flume_glint_emitted:
							flume_glint_emitted = true
							if m.sfx != null:
								m.sfx.play_cue("flume_secret_glint", new_fw)
							var sec_wps: Array = flume_ride_data.get("secret_waypoints", [])
							var glint_tp: Vector2i = (sec_wps[0] as Vector2i) if not sec_wps.is_empty() else sec_land_w
							var glint_z: int = m._get_elev(sec_land_w) if m.chasms.has(glint_tp) else m._get_elev(glint_tp)
							if m.diorama_3d != null and m.diorama_3d.has_method("spawn_flume_catch_glint_3d"):
								m.diorama_3d.spawn_flume_catch_glint_3d(_tile_center(glint_tp), _elev_to_y3(glint_z))
							m._spawn_popup(p["pos"], flume_catch_prompt, Color("#fde047"))
						if m.ui != null and m.ui.has_method("sync_realtime_hud"):
							m.ui.sync_realtime_hud()
				elif flume_catch_window_active:
					flume_catch_window_active = false
					flume_catch_prompt = ""
					if m.ui != null and m.ui.has_method("sync_realtime_hud"):
						m.ui.sync_realtime_hud()
		flume_foam_accum += fl_dt
		if flume_foam_accum >= 0.14:
			flume_foam_accum = 0.0
			if m.diorama_3d != null and m.diorama_3d.has_method("spawn_flume_foam_burst_3d"):
				m.diorama_3d.spawn_flume_foam_burst_3d(new_fw, new_fy3)
		if u_fl >= 1.0:
			var was_secret_land: bool = flume_diverted_secret
			flume_ride_active = false
			flume_catch_window_active = false
			flume_catch_prompt = ""
			flume_glint_emitted = false
			flume_ride_data = {}
			flume_ride_cd = 1.20
			var land_p: Vector2i = flume_ride_landing
			var land_w: Vector2 = _tile_center(land_p)
			var land_y3: float = _elev_to_y3(m._get_elev(land_p))
			p["pos"] = land_p
			p["wpos"] = land_w
			p["vel"] = Vector2.ZERO
			p["platform_jump_active"] = false
			p["platform_base_y3"] = land_y3
			p["visual_elev_y"] = m._elev_y_offset(m._get_elev(land_p))
			p["wet"] = true
			m.wet_boot_steps = maxi(m.wet_boot_steps, 4)
			jump_last_safe_pos = land_w
			jump_last_safe_tile = land_p
			if not m.chasms.has(land_p):
				p["last_solid_tile"] = land_p
				p["_last_solid_tile"] = land_p
			if m.diorama_3d != null and m.diorama_3d.has_method("spawn_flume_foam_burst_3d"):
				m.diorama_3d.spawn_flume_foam_burst_3d(land_w, land_y3)
			if m.sfx != null:
				if _flume_loop_active:
					m.sfx.stop_loop("_flume_ride", 0.14)
					_flume_loop_active = false
				m.sfx.play_at("flume_plunge", land_w, -4.0)
			m._spawn_hit_sparks(land_p, Color("#67e8f9"), 16)
			if was_secret_land:
				m._spawn_popup(land_p, "✦ SECRET SABOTEUR'S GROTTO!", Color("#67e8f9"))
				m._log("🌊 Caught the waterfall ledge and splashed into the Hidden Saboteur's Grotto!")
			else:
				if m.has_method("clear_entity_foundry_action"):
					m.clear_entity_foundry_action(p)
				m._spawn_popup(land_p, "🌊 WATERFALL SPLASHDOWN!", Color("#38bdf8"))
				m._log("🌊 Plunged 3 tiers down the Endless Aqueduct Waterfall into the Quench Vault!")
			m._recompute_fov_and_minimap()
			fov_last_tile = land_p
			if m.ui != null and m.ui.has_method("sync_realtime_hud"):
				m.ui.sync_realtime_hud()
		_sync_entity_visual(p, real_dt)
		return
	elif m.living != null and m.living.is_crane_swing_active(p):
		_sync_entity_visual(p, real_dt)
		return
	elif flume_ride_cd <= 0.0 and not m.waterfall_flumes.is_empty():
		var fl_crest_hit: Dictionary = _find_active_flume_for_tile(old_tile)
		if not fl_crest_hit.is_empty():
			var fl_entries: Array = fl_crest_hit.get("entry_tiles", [])
			var crest_tp: Vector2i = (fl_entries[fl_entries.size() - 1] as Vector2i) if not fl_entries.is_empty() else Vector2i(-999, -999)
			if old_tile == crest_tp and not is_player_airborne():
				start_hero_flume_ride(fl_crest_hit)
				_sync_entity_visual(p, real_dt)
				return

	var move_in := Vector2.ZERO
	if move_in_override.length_squared() > 0.001:
		move_in = move_in_override
	elif m.is_sandbox_mode and m.sandbox != null and m.sandbox.is_demo_active():
		move_in = m.sandbox.get_demo_move_input()
	else:
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			move_in.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			move_in.y += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			move_in.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			move_in.x += 1.0
	var raw_move_in := move_in.normalized() if move_in.length_squared() > 0.001 else Vector2.ZERO
	var used_wasd_latch: bool = false
	if _wasd_latch_timer > 0.0:
		_wasd_latch_timer = maxf(0.0, _wasd_latch_timer - player_dt)
		if raw_move_in.length_squared() <= 0.001 or _wasd_latch_raw_key.length_squared() <= 0.001 or raw_move_in.dot(_wasd_latch_raw_key) < 0.85:
			clear_wasd_latch()
		else:
			move_in = _wasd_latch_world_vec
			used_wasd_latch = true
	if not used_wasd_latch and move_in.length_squared() > 0.001:
		move_in = move_in.normalized()
		if move_in_override.length_squared() <= 0.001 and not (m.is_sandbox_mode and m.sandbox != null and m.sandbox.is_demo_active()):
			if m.diorama_3d != null and m.diorama_3d.active:
				var cam_yaw_mv: float = float(m.diorama_3d.get("_cam_yaw_deg"))
				if absf(cam_yaw_mv) > 0.05:
					var yr_mv: float = deg_to_rad(cam_yaw_mv)
					var cy_mv: float = cos(yr_mv)
					var sy_mv: float = sin(yr_mv)
					move_in = Vector2(move_in.x * cy_mv + move_in.y * sy_mv, -move_in.x * sy_mv + move_in.y * cy_mv)
	_last_step_raw_move_key = raw_move_in
	_last_step_world_move_vec = move_in.normalized() if move_in.length_squared() > 0.001 else Vector2.ZERO

	var active_plat_id: String = str(p.get("platform_id", ""))
	var active_plat: Dictionary = {}
	if active_plat_id != "" and not is_player_airborne() and m.obstacles_sys != null and m.obstacles_sys.has_method("get_platform_by_id"):
		active_plat = m.obstacles_sys.get_platform_by_id(active_plat_id)
		if active_plat.is_empty() or bool(active_plat.get("destroyed", false)):
			active_plat = {}
			active_plat_id = ""
			p["platform_id"] = ""
			p["platform_deck_z"] = 0.0
			p["air_above_deck_z"] = 0.0
		else:
			var plat_delta: Vector2 = active_plat.get("plat_delta_wpos", Vector2.ZERO)
			if plat_delta.length_squared() > 0.000001:
				wpos = _move_body_with_tile_collision(p, wpos, plat_delta, true)
				p["wpos"] = wpos
				old_tile = _world_to_tile(wpos)
				p["pos"] = old_tile
			p["platform_base_y3"] = float(active_plat.get("plat_base_y3", p.get("platform_base_y3", _elev_to_y3(m._get_elev(old_tile)))))
			p["platform_deck_z"] = float(active_plat.get("plat_deck_z", 0.0))
			p["air_above_deck_z"] = 0.0
			p["height_z"] = float(p["platform_deck_z"])

	var surf: String = "" if active_plat_id != "" else str(m.surfaces.get(old_tile, ""))
	var desired_vel := Vector2.ZERO

	var base_spd: float = float(_pstat("move_speed", PLAYER_SPEED))
	var mv_quirk: String = str(_pstat("quirk_id", ""))
	var ice_proof: bool = (mv_quirk == "EARTHBREAKER")

	jump_land_settle_t = maxf(0.0, jump_land_settle_t - player_dt)
	_cut_plant_cd = maxf(0.0, _cut_plant_cd - player_dt)

	# Controlled Bull-Charge Ram rush (Unflinching Poise shoulder charge!)
	var ram_active_now: bool = false
	if _ram_active_t > 0.0:
		ram_active_now = true
		_ram_active_t = maxf(0.0, _ram_active_t - player_dt)
		var rdir_n: Vector2 = _ram_dir.normalized() if _ram_dir.length_squared() > 0.001 else aim_dir
		var r_spd: float = 520.0 if _ram_supercharged else 430.0
		vel = rdir_n * r_spd
		desired_vel = vel

	var was_airborne: bool = is_player_airborne()
	if not was_airborne and not m.chasms.has(old_tile) and not m.walls.has(old_tile):
		jump_last_safe_pos = wpos
		jump_last_safe_tile = old_tile
		if active_plat_id == "":
			p["platform_jump_y3"] = _elev_to_y3(m._get_elev(old_tile))

	# Integrate 3D parabolic vertical jump arc (locked in step with horizontal momentum!)
	var prev_arc_z: float = player_arc_height_z
	if was_airborne:
		var jump_grav: float = float(CombatFootsiesScript.BALANCE["jump_gravity"])
		player_arc_height_z += player_arc_vel_z * real_dt
		player_arc_vel_z -= jump_grav * real_dt
		_jump_peak_z = maxf(_jump_peak_z, player_arc_height_z)
		p["air_above_deck_z"] = maxf(0.0, player_arc_height_z - jump_takeoff_deck_z)

	var has_move_in: bool = move_in.length_squared() > 0.001
	var cur_momentum_stride: float = footsies.get_momentum_stride() if footsies != null else 0.0
	var move_cancel_accel_boost: float = 1.0

	if was_airborne:
		# Airborne Universal Jump: carry takeoff momentum cleanly with minimal air steering & ZERO speed boost!
		if footsies != null:
			var air_dir_res: Dictionary = footsies.compute_directional_speed_mult(
				move_in, aim_dir, _get_active_hero_id(), player_move_hold_t,
				player_dt, true, vel.length(), base_spd
			)
			cur_momentum_stride = float(air_dir_res.get("momentum_stride", cur_momentum_stride))
		var air_accel: float = float(CombatFootsiesScript.BALANCE["jump_air_steer_accel"])
		if jump_from_standstill:
			var stand_cap: float = float(CombatFootsiesScript.BALANCE["jump_stand_air_cap_px"])
			if has_move_in:
				desired_vel = move_in * stand_cap
				vel = vel.lerp(desired_vel, minf(1.0, player_dt * air_accel))
				if vel.length() > stand_cap:
					vel = vel.normalized() * stand_cap
			else:
				desired_vel = Vector2.ZERO
				vel = Vector2.ZERO
		else:
			var air_cap: float = maxf(jump_launch_speed, base_spd * float(CombatFootsiesScript.BALANCE["jump_stand_tap_speed_ratio"]))
			if has_move_in:
				var air_dir_tgt: Vector2 = move_in
				if _jump_aim_locked_dir.length_squared() > 0.01:
					if move_in.dot(_jump_aim_locked_dir) >= 0.45:
						air_dir_tgt = _jump_aim_locked_dir
					else:
						_jump_aim_locked_dir = Vector2.ZERO
				desired_vel = air_dir_tgt * air_cap
				vel = vel.lerp(desired_vel, minf(1.0, player_dt * air_accel))
			else:
				desired_vel = vel
				vel = vel.lerp(Vector2.ZERO, minf(1.0, player_dt * 0.45))
			if vel.length() > air_cap:
				vel = vel.normalized() * air_cap
	else:
		if not jump_active:
			_jump_aim_locked_dir = Vector2.ZERO
		if has_move_in:
			player_move_hold_t = minf(1.5, player_move_hold_t + player_dt)
			_prev_move_dir = move_in
		else:
			player_move_hold_t = maxf(0.0, player_move_hold_t - player_dt * 3.8)
		_player_was_moving_input = has_move_in
		var spd: float = base_spd
		if surf == "WET":
			spd *= 0.84
		elif surf == "OIL":
			spd *= 0.86
		elif surf == "ICE":
			spd *= 1.18
		# Composed 2-Gear Athletic Step-to-Sprint Curve:
		# Gear 1 (<= 0.14s single-tap micro-step): crisp, snappy adjustment stride (0.66 -> 0.86) — never molasses!
		# Gear 2 (0.14s..0.28s held key): smooth C2 cubic ease into full athletic sprint (0.86 -> 1.00)
		var takeoff_ease: float
		if player_move_hold_t <= 0.14:
			takeoff_ease = lerpf(0.66, 0.86, clampf(player_move_hold_t / 0.14, 0.0, 1.0))
		else:
			var t2: float = clampf((player_move_hold_t - 0.14) / 0.14, 0.0, 1.0)
			var ease2: float = t2 * t2 * (3.0 - 2.0 * t2)
			takeoff_ease = lerpf(0.86, 1.0, ease2)
		# Gear 3 Directional Speed Split + Uniform Hero Momentum Stride (1.10x Forward; 0.91x Strafe; 0.78x Backpedal)
		var dir_speed_mult: float = 1.0
		if footsies != null:
			var dir_res: Dictionary = footsies.compute_directional_speed_mult(
				move_in, aim_dir, _get_active_hero_id(), player_move_hold_t,
				player_dt, false, vel.length(), base_spd
			)
			dir_speed_mult = float(dir_res.get("speed_mult", 1.0))
			cur_momentum_stride = float(dir_res.get("momentum_stride", 0.0))
		# SC2 Late-Swing Move-Cancel: instant crisp walk-out on hit-confirm; honest commitment drag on whiff
		if footsies != null and has_move_in and footsies.is_move_cancel_active():
			footsies.consume_move_cancel()
			_active_swing_lock_t = 0.0
			_last_swing_verb = ""
			move_cancel_accel_boost = 1.15
		var whiff_drag: float = 0.72 if (_active_swing_lock_t > 0.0) else 1.0
		var settle_drag: float = float(CombatFootsiesScript.BALANCE["jump_land_settle_mult"]) if jump_land_settle_t > 0.0 else 1.0
		var charge_drag: float = 0.68 if (lmb_charging and not ram_active_now) else 1.0
		var guard_drag: float = 0.65 if (guard_active and not ram_active_now) else 1.0
		var quiet_prowl_gait: bool = (not m.lantern_lit) and (not lmb_charging) and (not ram_active_now)
		var prowl_drag: float = 0.84 if quiet_prowl_gait else 1.0
		if not ram_active_now:
			desired_vel = move_in * (spd * takeoff_ease * dir_speed_mult * whiff_drag * settle_drag * charge_drag * guard_drag * prowl_drag)

		# High-Speed 180-deg Cut-Plant Trigger (grounded only — evaluated before steering lerp)
		if move_in.length_squared() > 0.25 and _cut_plant_cd <= 0.0:
			var vel_len_cp: float = vel.length()
			if vel_len_cp > base_spd * 0.65:
				var vel_dir_cp: Vector2 = vel / vel_len_cp
				if move_in.dot(vel_dir_cp) < -0.45:
					_cut_plant_cd = 0.34
					if m.sfx != null:
						m.sfx.play("sprint_skid", -10.5)
					var cp_ratio: float = clampf(vel_len_cp / maxf(base_spd, 1.0), 0.7, 1.2)
					if footsies != null:
						footsies.notify_cut_plant(vel_dir_cp, cp_ratio)
					if is_instance_valid(p.get("rig3d")):
						var rig_cp: Node = p["rig3d"]
						if rig_cp.has_method("trigger_cut_plant"):
							rig_cp.call("trigger_cut_plant", vel_dir_cp, cp_ratio)
					if surf != "ICE" and surf != "OIL" and m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("spawn_skid_dust_3d"):
						m.diorama_3d.spawn_skid_dust_3d(wpos, 1, 0.35)

		# Blend input steering smoothly with knockback/ice momentum (crisp tap launch/plant + Cut-Plant pivot accel!)
		var accel_move: float = 20.0 if player_move_hold_t < 0.16 else 14.5
		var accel_stop: float = 16.5 if player_move_hold_t < 0.22 else 13.0
		var pivot_accel_mult: float = footsies.get_pivot_accel_mult() if footsies != null else 1.0
		var accel: float = (accel_move * pivot_accel_mult * move_cancel_accel_boost) if has_move_in else accel_stop
		if surf == "ICE" and not ice_proof:
			accel = 2.6
		elif surf == "OIL":
			accel = 6.5
		if vel.length() > base_spd * 1.15:
			# Being knocked back: allow slight slide control while external friction decays
			vel = vel.lerp(desired_vel, minf(1.0, player_dt * 4.0))
		else:
			vel = vel.lerp(desired_vel, minf(1.0, player_dt * accel))
		if move_in == Vector2.ZERO and vel.length() < 5.0:
			vel = Vector2.ZERO

	if m.living != null and m.living.is_entity_slag_rooted(p):
		vel = Vector2.ZERO
		desired_vel = Vector2.ZERO
	elif ram_active_now:
		var rdir_n2: Vector2 = _ram_dir.normalized() if _ram_dir.length_squared() > 0.001 else aim_dir
		vel = rdir_n2 * (520.0 if _ram_supercharged else 430.0)
		desired_vel = vel

	# Swept X/Y tile collision with corner-slide doorway assist!
	# Airborne jumps (full arc through touchdown) and active moving-platform riders can cross chasm tiles, NEVER auto-bash doors & NEVER phase through enemies!
	var allow_chasm_now: bool = was_airborne or (active_plat_id != "")
	var step_delta: Vector2 = vel * player_dt
	var new_wpos: Vector2 = _move_body_with_tile_collision(p, wpos, step_delta, allow_chasm_now)
	p["wpos"] = new_wpos
	p["vel"] = vel
	# Track true realized approach velocity for Running Kicks (0.20s foot-plant carry; nose-grinding walls/boulders gives 0!)
	var realized_vel: Vector2 = ((new_wpos - wpos) / player_dt) if player_dt > 0.0001 else Vector2.ZERO
	var vel_lim_ru: float = maxf(vel.length(), base_spd * 1.25)
	if realized_vel.length() > vel_lim_ru:
		realized_vel = realized_vel.normalized() * vel_lim_ru
	var r_spd_ru: float = realized_vel.length()
	if r_spd_ru >= 30.0:
		var prev_r_spd: float = _kick_runup_vel.length()
		var sharp_turn_ru: bool = (prev_r_spd >= 30.0 and realized_vel.normalized().dot(_kick_runup_vel / prev_r_spd) < 0.35)
		if _kick_runup_t <= 0.0 or r_spd_ru >= prev_r_spd * 0.88 or sharp_turn_ru:
			_kick_runup_vel = realized_vel
			_kick_runup_t = 0.20
		else:
			_kick_runup_t = maxf(0.0, _kick_runup_t - player_dt)
			if _kick_runup_t <= 0.0:
				_kick_runup_vel = realized_vel
	else:
		_kick_runup_t = maxf(0.0, _kick_runup_t - player_dt)
		if _kick_runup_t <= 0.0:
			_kick_runup_vel = Vector2.ZERO
	_last_stepped_player_vel = vel
	_has_stepped_player_move = true
	var new_tile: Vector2i = _world_to_tile(new_wpos)
	var prev_elev: int = m._get_elev(old_tile)
	var next_elev: int = m._get_elev(new_tile)
	p["pos"] = new_tile
	if ram_active_now:
		_step_bull_ram_collisions(new_wpos, new_tile)
	# Universal Physical Inertia step (uses realized velocity so idle/wall-grinding/backpedal/guard yield 0 gain!)
	var on_ice_pi: bool = (str(m.surfaces.get(new_tile, "")) == "ICE") and (active_plat_id == "")
	var ahead_tp_pi: Vector2i = _world_to_tile(new_wpos + (move_in * 34.0 if has_move_in else Vector2.ZERO))
	var is_downhill_pi: bool = has_move_in and (ahead_tp_pi != new_tile) and (m._get_elev(new_tile) > m._get_elev(ahead_tp_pi))
	if footsies != null and footsies.has_method("step_physical_inertia"):
		footsies.step_physical_inertia(move_in, aim_dir, realized_vel.length(), base_spd, player_dt, was_airborne, guard_active, on_ice_pi, is_downhill_pi)
		_mirror_inertia()
	if _inertia_trail_cd > 0.0:
		_inertia_trail_cd = maxf(0.0, _inertia_trail_cd - player_dt)
	if torvald_momentum >= 65.0 and not _inertia_super_glint_emitted:
		_inertia_super_glint_emitted = true
		var hz_in: float = float(p.get("height_z", 0.0))
		if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("spawn_combo_weapon_glint_3d"):
			m.diorama_3d.spawn_combo_weapon_glint_3d(new_wpos + aim_dir * 18.0, hz_in + 0.55, Color("#fef08a"), false)
		if m.sfx != null:
			m.sfx.play_combo_glint(false, _get_active_hero_id())
	elif torvald_momentum < 45.0:
		_inertia_super_glint_emitted = false
	if torvald_momentum >= 55.0 and realized_vel.length() > 110.0 and _inertia_trail_cd <= 0.0:
		_inertia_trail_cd = 0.24
		if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("spawn_dash_trail_3d"):
			m.diorama_3d.spawn_dash_trail_3d(new_wpos, realized_vel.normalized(), Color("#fef08a") if torvald_momentum >= 65.0 else Color("#fb923c"))

	var tile_is_chasm_air: bool = m.chasms.has(new_tile) or (m.obstacles_sys != null and m.obstacles_sys.is_tile_dynamic_chasm(new_tile))
	if was_airborne and tile_is_chasm_air:
		jump_crossed_chasm = true

	# Jump Touchdown & Moving-Platform Boarding / Disembark Resolution!
	var landed_this_frame: bool = false
	if was_airborne:
		var landed_on_plat: Dictionary = {}
		if player_arc_vel_z <= 0.65 and m.obstacles_sys != null and m.obstacles_sys.has_method("get_rideable_platform_under"):
			var z_prec_lp: float = _get_zoom_precision_factor()
			var extra_rim_lp: float = z_prec_lp * 7.5
			var ref_base_y3: float
			if bool(p.get("platform_jump_active", false)):
				ref_base_y3 = float(p.get("platform_jump_y3", _elev_to_y3(m._get_elev(jump_last_safe_tile))))
			elif tile_is_chasm_air:
				ref_base_y3 = _elev_to_y3(m._get_elev(jump_last_safe_tile))
			else:
				ref_base_y3 = _elev_to_y3(next_elev)
			var sweep_z: float = maxf(player_arc_height_z, prev_arc_z) if player_arc_vel_z <= 0.0 else player_arc_height_z
			var cand_lp: Dictionary = m.obstacles_sys.get_rideable_platform_under(new_wpos, ref_base_y3, sweep_z, player_arc_vel_z, "", false, extra_rim_lp)
			if cand_lp.is_empty() and not bool(p.get("platform_jump_active", false)) and not tile_is_chasm_air and jump_last_safe_tile != new_tile:
				var safe_y3_lp: float = _elev_to_y3(m._get_elev(jump_last_safe_tile))
				if absf(safe_y3_lp - ref_base_y3) > 0.1:
					cand_lp = m.obstacles_sys.get_rideable_platform_under(new_wpos, safe_y3_lp, sweep_z, player_arc_vel_z, "", false, extra_rim_lp)
			if not cand_lp.is_empty() and player_arc_height_z <= float(cand_lp.get("plat_deck_z", 0.0)) + (0.05 + z_prec_lp * 0.04):
				landed_on_plat = cand_lp
		if not landed_on_plat.is_empty():
			landed_this_frame = true
			var l_deck_z: float = float(landed_on_plat.get("plat_deck_z", 0.0))
			var l_kind: String = str(landed_on_plat.get("kind", ""))
			p["platform_id"] = str(landed_on_plat["id"])
			p["platform_base_y3"] = float(landed_on_plat.get("plat_base_y3", _elev_to_y3(next_elev)))
			p["platform_jump_y3"] = float(p["platform_base_y3"])
			p["platform_deck_z"] = l_deck_z
			p["air_above_deck_z"] = 0.0
			p["height_z"] = l_deck_z
			p["platform_jump_active"] = false
			player_arc_height_z = 0.0
			player_arc_vel_z = 0.0
			jump_takeoff_deck_z = 0.0
			jump_active = false
			jump_from_standstill = false
			jump_launch_speed = 0.0
			jump_crossed_chasm = false
			_jump_aim_locked_dir = Vector2.ZERO
			jump_land_settle_t = float(CombatFootsiesScript.BALANCE["jump_land_settle_sec"])
			vel *= 0.80
			p["vel"] = vel
			if _zipline_anim_active:
				_zipline_anim_active = false
				_zipline_anim_t = 0.0
				if m.has_method("clear_entity_foundry_action"):
					m.clear_entity_foundry_action(p)
			if is_instance_valid(p.get("rig3d")):
				(p["rig3d"] as CharacterRig3D).play_land(0.84)
			if m.diorama_3d != null and m.diorama_3d.active:
				m.diorama_3d.spawn_skid_dust_3d(new_wpos, 1, 0.42)
			else:
				m._spawn_footstep_dust(new_wpos + Vector2(0.0, 10.0 + float(p.get("visual_elev_y", 0.0))))
			var plat_fall_h: float = maxf(_jump_peak_z - l_deck_z, 0.30)
			_jump_peak_z = 0.0
			if m.sfx != null:
				m.sfx.play_landing("METAL", _get_active_hero_id(), plat_fall_h, new_wpos)
			if martial_combos != null:
				martial_combos.on_jump_touchdown()
			if l_kind == "SAW_TRACK" and not bool(landed_on_plat.get("ride_popup_shown", false)):
				landed_on_plat["ride_popup_shown"] = true
				m._spawn_hit_sparks(new_tile, Color("#fde047"), 8)
				m._spawn_popup(new_tile, "SAW RIDE!", Color("#fde047"))
			elif l_kind == "RAIL_SHUTTLE" and tile_is_chasm_air and not bool(landed_on_plat.get("ride_popup_shown", false)):
				landed_on_plat["ride_popup_shown"] = true
				m._spawn_popup(new_tile, "BOARDED!", Color("#f59e0b"))
		elif player_arc_height_z <= 0.0:
			landed_this_frame = true
			player_arc_height_z = 0.0
			player_arc_vel_z = 0.0
			jump_takeoff_deck_z = 0.0
			p["height_z"] = 0.0
			p["air_above_deck_z"] = 0.0
			p["platform_jump_active"] = false
			var was_space_jump: bool = jump_active
			jump_active = false
			jump_from_standstill = false
			jump_launch_speed = 0.0
			_jump_aim_locked_dir = Vector2.ZERO
			if tile_is_chasm_air:
				jump_crossed_chasm = false
				_jump_peak_z = 0.0
				var rescue_w: Vector2 = jump_last_safe_pos
				var rescue_t: Vector2i = jump_last_safe_tile
				if rescue_w == Vector2.ZERO or m.chasms.has(rescue_t) or m.walls.has(rescue_t):
					rescue_t = m.arch._find_nearest_safe_floor(new_tile)
					if rescue_t != Vector2i(-1, -1):
						rescue_w = _tile_center(rescue_t)
				if rescue_w != Vector2.ZERO and rescue_t != Vector2i(-1, -1):
					new_wpos = rescue_w
					new_tile = rescue_t
					p["wpos"] = new_wpos
					p["pos"] = new_tile
					p["vel"] = Vector2.ZERO
					vel = Vector2.ZERO
					_kick_runup_vel = Vector2.ZERO
					_kick_runup_t = 0.0
					_last_stepped_player_vel = Vector2.ZERO
					_damage_player_rt(3, Color("#fb923c"), "⚠ PIT SCRAMBLE -%d!")
			else:
				jump_land_settle_t = float(CombatFootsiesScript.BALANCE["jump_land_settle_sec"])
				vel *= 0.80
				p["vel"] = vel
				var land_s: float = 0.92 if (was_space_jump and jump_crossed_chasm) else 0.78
				if was_space_jump and jump_crossed_chasm:
					jump_crossed_chasm = false
					m._spawn_popup(new_tile, "CHASM LEAP!", Color("#7dd3fc"))
				if _zipline_anim_active:
					_zipline_anim_active = false
					_zipline_anim_t = 0.0
					if m.has_method("clear_entity_foundry_action"):
						m.clear_entity_foundry_action(p)
				if is_instance_valid(p.get("rig3d")):
					(p["rig3d"] as CharacterRig3D).play_land(land_s)
				var land_surf: String = str(m.surfaces.get(new_tile, ""))
				var l_on_plat: bool = (str(p.get("platform_id", "")) != "")
				var l_surf_a: String = _resolve_audio_surface(new_tile, land_surf, m.is_foundry_metal_plate_at(new_tile), l_on_plat)
				if land_surf == "WET":
					m._spawn_water_splash(new_wpos, true, false)
				elif l_surf_a != "GRATE":
					if m.diorama_3d != null and m.diorama_3d.active and land_surf != "ICE" and land_surf != "OIL":
						m.diorama_3d.spawn_skid_dust_3d(new_wpos, 1, 0.45)
					else:
						m._spawn_footstep_dust(new_wpos + Vector2(0.0, 10.0 + float(p.get("visual_elev_y", 0.0))))
				var l_fall_h: float = maxf(_jump_peak_z, maxf(prev_arc_z, 0.35)) + maxf(0.0, float(m._get_elev(jump_last_safe_tile) - next_elev))
				_jump_peak_z = 0.0
				var drop_tiers_pi: int = m._get_elev(jump_last_safe_tile) - next_elev
				if drop_tiers_pi >= 1:
					_add_inertia_burst(45.0, 0.75)
					m._spawn_popup(new_tile, "⚡ DROP INERTIA!", Color("#fde047"))
				if m.sfx != null:
					m.sfx.play_landing(l_surf_a, _get_active_hero_id(), l_fall_h, new_wpos)
				if martial_combos != null:
					martial_combos.on_jump_touchdown()
				# Landing directly onto an active Endless Waterfall Flume entry launches the 3-tier waterfall plunge!
				if flume_ride_cd <= 0.0 and not m.waterfall_flumes.is_empty():
					var fl_land: Dictionary = _find_active_flume_for_tile(new_tile)
					if not fl_land.is_empty():
						start_hero_flume_ride(fl_land)
						_sync_entity_visual(p, real_dt)
						return
				# Landing directly onto an armed floor trap triggers it on touchdown!
				if m.traps.has(new_tile) and not bool(m.traps[new_tile].get("disarmed", false)):
					m.arch.check_trap_trigger(new_tile, p)
		else:
			p["height_z"] = player_arc_height_z
			p["air_above_deck_z"] = maxf(0.0, player_arc_height_z - jump_takeoff_deck_z)
	else:
		# Grounded Step-On / Step-Off Detection for Moving Platforms (RAIL_SHUTTLE / FORGE_HOIST / active SAW_TRACK)
		# Use prev_elev when unmounted so stepping from a z=2 rim onto a z=2 chasm shuttle or docked z=2 hoist matches deck Y!
		var cur_base_y3_g: float = float(p.get("platform_base_y3", _elev_to_y3(prev_elev))) if active_plat_id != "" else _elev_to_y3(prev_elev)
		var cand_plat: Dictionary = {}
		if m.obstacles_sys != null and m.obstacles_sys.has_method("get_rideable_platform_under"):
			var extra_rim_g: float = _get_zoom_precision_factor() * 7.5
			cand_plat = m.obstacles_sys.get_rideable_platform_under(new_wpos, cur_base_y3_g, 0.0, 0.0, active_plat_id, true, extra_rim_g)
			if cand_plat.is_empty() and active_plat_id == "" and next_elev != prev_elev and not tile_is_chasm_air:
				cand_plat = m.obstacles_sys.get_rideable_platform_under(new_wpos, _elev_to_y3(next_elev), 0.0, 0.0, "", true, extra_rim_g)
		if not cand_plat.is_empty():
			var newly_boarded: bool = (active_plat_id == "")
			p["platform_id"] = str(cand_plat["id"])
			p["platform_base_y3"] = float(cand_plat.get("plat_base_y3", cur_base_y3_g))
			p["platform_deck_z"] = float(cand_plat.get("plat_deck_z", 0.0))
			p["air_above_deck_z"] = 0.0
			p["height_z"] = float(p["platform_deck_z"])
			p["platform_jump_active"] = false
			if newly_boarded and m.sfx != null:
				m.sfx.play_landing("METAL", _get_active_hero_id(), 0.18, new_wpos)
		elif active_plat_id != "":
			var prev_deck_z: float = float(p.get("platform_deck_z", 0.0))
			var prev_base_y3: float = float(p.get("platform_base_y3", cur_base_y3_g))
			p["platform_id"] = ""
			p["platform_deck_z"] = 0.0
			p["air_above_deck_z"] = 0.0
			if tile_is_chasm_air:
				# Stepped off a moving platform over empty chasm -> crisp gravity drop into PIT SCRAMBLE -3!
				p["platform_jump_active"] = true
				p["platform_jump_y3"] = prev_base_y3
				jump_takeoff_deck_z = 0.0
				player_arc_height_z = maxf(0.05, prev_deck_z)
				player_arc_vel_z = -1.5
				p["height_z"] = player_arc_height_z
				jump_active = false
			else:
				p["height_z"] = 0.0
				p["platform_base_y3"] = _elev_to_y3(next_elev)
		else:
			if _zipline_anim_active and _zipline_anim_t <= 0.0:
				_zipline_anim_active = false
				if m.has_method("clear_entity_foundry_action"):
					m.clear_entity_foundry_action(p)
			if float(p.get("height_z", 0.0)) > 0.0:
				p["height_z"] = 0.0
			p["air_above_deck_z"] = 0.0
			p["platform_base_y3"] = _elev_to_y3(next_elev)
			# Stepping off the active spillway crest (last entry tile, e.g. (16,8)) plunges cleanly down the waterfall!
			if flume_ride_cd <= 0.0 and not m.waterfall_flumes.is_empty():
				var fl_step: Dictionary = _find_active_flume_for_tile(new_tile)
				if not fl_step.is_empty():
					var fl_ent_s: Array = fl_step.get("entry_tiles", [])
					var crest_s: Vector2i = (fl_ent_s[fl_ent_s.size() - 1] as Vector2i) if not fl_ent_s.is_empty() else Vector2i(-999, -999)
					if new_tile == crest_s:
						start_hero_flume_ride(fl_step)
						_sync_entity_visual(p, real_dt)
						return

	var is_airborne_now: bool = is_player_airborne()
	var clearing_floor_now: bool = is_player_clearing_floor()

	# Tick grace timers & auto-reclaim intact player-deployed Pocket Prisms when walking closely over them!
	if not is_airborne_now and not m.entities.is_empty():
		for pe_w in m.entities.duplicate():
			if str(pe_w.get("prop_kind", "")) != "PRISM" or not bool(pe_w.get("player_deployed_prism", false)):
				continue
			var g_rem: float = float(pe_w.get("deploy_grace", 0.0))
			if g_rem > 0.0:
				pe_w["deploy_grace"] = maxf(0.0, g_rem - real_dt)
				continue
			var pew: Vector2 = pe_w.get("wpos", _tile_center(pe_w["pos"]))
			if pew.distance_to(new_wpos) <= 22.0:
				reclaim_pocket_prism(pe_w, true)

	# Smooth 3D Character facing, planted-feet idle gaze deadzone (no whip-spin on release!) & natural directional gait!
	if is_instance_valid(p.get("rig3d")):
		var r3: CharacterRig3D = p["rig3d"]
		var ots_on_bf: bool = (m.diorama_3d != null and m.diorama_3d.active and bool(m.diorama_3d.get("_cam_ots_snap_active")))
		var ots_cap_bf: bool = (ots_on_bf and bool(m.diorama_3d.get("_cam_ots_mouse_captured")))
		r3.ots_snappy_turn = ots_cap_bf
		if move_in != Vector2.ZERO and not is_airborne_now:
			var body_face: Vector2 = aim_dir
			if ots_cap_bf:
				var yr_cb: float = deg_to_rad(float(m.diorama_3d.get("_cam_yaw_deg")))
				body_face = Vector2(-sin(yr_cb), -cos(yr_cb))
			elif ots_on_bf and not focus_active and _active_swing_lock_t <= 0.0:
				var yr_bf: float = deg_to_rad(float(m.diorama_3d.get("_cam_yaw_deg")))
				var cam_fwd_bf := Vector2(-sin(yr_bf), -cos(yr_bf))
				body_face = cam_fwd_bf if move_in.normalized().dot(cam_fwd_bf) < -0.25 else move_in
			else:
				var ma_dot: float = move_in.normalized().dot(aim_dir.normalized()) if aim_dir.length_squared() > 0.001 else 1.0
				# Short single-tap sidesteps (< 0.16s): stay squared toward aim_dir with subtle 15% hip open (boxer footwork,
				# never awkwardly twisting 63 deg sideways on a single A/D tap!). Sustained runs turn smoothly into travel path.
				if ma_dot >= -0.15:
					var run_turn_w: float = clampf((player_move_hold_t - 0.10) / 0.14, 0.0, 1.0)
					var full_run_face: Vector2 = move_in.lerp(aim_dir, 0.34)
					var tap_face: Vector2 = aim_dir.lerp(move_in, 0.18) if aim_dir.length_squared() > 0.001 else move_in
					body_face = tap_face.lerp(full_run_face, run_turn_w)
				else:
					body_face = aim_dir
			r3.face_vector(body_face)
		elif aim_dir.length_squared() > 0.001 and not is_airborne_now:
			# Planted-feet deadzone in iso view; instant body turn when freelooking behind the shoulder!
			var aim_yaw_i: float = atan2(aim_dir.x, aim_dir.y)
			var yaw_delta_i: float = absf(wrapf(aim_yaw_i - r3.current_yaw, -PI, PI))
			if ots_cap_bf or yaw_delta_i > deg_to_rad(52.0):
				r3.face_vector(aim_dir)
		r3.set_locomotion(vel, aim_dir, base_spd, desired_vel, surf, player_move_hold_t, (player_move_hold_t < 0.18 and not is_airborne_now))
		if r3.has_method("set_momentum_stride"):
			r3.set_momentum_stride(cur_momentum_stride)
		_update_entity_combat_grime(p, player_dt, true)

	# Footsteps, bootprints, sprint-brake scuffs & water splashes synced directly to exact L/R mocap boot coordinates (grounded only!)
	var used_mocap_steps: bool = false
	if is_instance_valid(p.get("rig3d")) and not is_airborne_now:
		var r3_st: CharacterRig3D = p["rig3d"]
		if r3_st.has_method("is_motion_foundation_active") and bool(r3_st.call("is_motion_foundation_active")):
			used_mocap_steps = true
			var is_3d_act: bool = (m.diorama_3d != null and m.diorama_3d.active)
			var hid_s: String = _get_active_hero_id()
			var step_evts: Array = r3_st.call("consume_foot_planted_events") as Array
			for _se in step_evts:
				if vel.length() <= 18.0:
					continue
				var wp3: Vector3 = _se.get("world_pos", Vector3.ZERO) as Vector3
				var foot_w_m: Vector2 = Vector2(wp3.x * 24.0, wp3.z * 24.0) if (is_3d_act and wp3.length_squared() > 0.01) else (new_wpos if is_3d_act else (new_wpos + Vector2(0.0, 12.0 + float(p.get("visual_elev_y", 0.0)))))
				# Subtle footstep dust: suppressed during quiet prowl gait ([L] dimmed lantern).
				var prowl_quiet_on: bool = not m.lantern_lit
				step_dust_count += 1
				var dust_every: int = 2 if hid_s == "crag_forge" else 3
				var dust_now: bool = (not prowl_quiet_on) and ((step_dust_count % dust_every) == 0)
				var dust_k: float = 0.42 if hid_s == "crag_forge" else 0.32
				var on_plat_m: bool = (str(p.get("platform_id", "")) != "")
				var step_surf_m: String = _resolve_audio_surface(new_tile, surf, m.is_foundry_metal_plate_at(new_tile), on_plat_m)
				if step_surf_m == "WATER":
					m._spawn_water_splash(foot_w_m, false, false)
				elif step_surf_m == "WOOD" and dust_now:
					if is_3d_act:
						m.diorama_3d.spawn_skid_dust_3d(foot_w_m, 1, dust_k * 0.8)
					else:
						m._spawn_footstep_dust(foot_w_m)
				elif step_surf_m == "STONE" and dust_now:
					if is_3d_act:
						m.diorama_3d.spawn_skid_dust_3d(foot_w_m, 1, dust_k)
					else:
						m._spawn_footstep_dust(foot_w_m)
				if m.sfx != null:
					var pace_m: float = clampf(vel.length() / maxf(base_spd, 1.0), 0.15, 1.25) * (0.55 if prowl_quiet_on else 1.0)
					m.sfx.play_footstep(step_surf_m, hid_s, pace_m, foot_w_m, true)

			# Crisp Sprint-Brake & 180-deg Hairpin Cut Scuff Dust + Scuff SFX right under lead braking boot!
			if r3_st.has_method("consume_brake_scuff_events"):
				var scuff_evts: Array = r3_st.call("consume_brake_scuff_events") as Array
				var prowl_quiet_sc: bool = not m.lantern_lit
				for _sc in scuff_evts:
					var sw3: Vector3 = _sc.get("world_pos", Vector3.ZERO) as Vector3
					var sc_w: Vector2 = Vector2(sw3.x * 24.0, sw3.z * 24.0) if (is_3d_act and sw3.length_squared() > 0.01) else new_wpos
					var is_cut: bool = bool(_sc.get("is_cut", false))
					var sc_surf_a: String = _resolve_audio_surface(new_tile, surf, m.is_foundry_metal_plate_at(new_tile), str(p.get("platform_id", "")) != "")
					if surf == "WET":
						m._spawn_water_splash(sc_w, is_cut, false)
					elif not prowl_quiet_sc and surf != "ICE" and surf != "OIL" and sc_surf_a != "GRATE":
						if is_3d_act:
							m.diorama_3d.spawn_skid_dust_3d(sc_w, 2 if is_cut else 1, 0.6)
						else:
							m._spawn_footstep_dust(sc_w)
					if m.sfx != null:
						var pace_sc: float = clampf(vel.length() / maxf(base_spd, 1.0), 0.35, 1.15) * (0.55 if prowl_quiet_sc else 1.0)
						m.sfx.play_footstep(sc_surf_a, hid_s, pace_sc, sc_w, true)
	if not used_mocap_steps and vel.length() > 28.0 and not is_airborne_now:
		step_sfx_accum += player_dt
		var prowl_quiet_f: bool = not m.lantern_lit
		var step_int: float = clampf(54.0 / maxf(vel.length(), 40.0), 0.22, 0.44) * (1.45 if prowl_quiet_f else 1.0)
		if step_sfx_accum >= step_int:
			step_sfx_accum = 0.0
			var foot_w: Vector2 = new_wpos if (m.diorama_3d != null and m.diorama_3d.active) else (new_wpos + Vector2(0.0, 12.0 + float(p.get("visual_elev_y", 0.0))))
			var step_surf_f: String = _resolve_audio_surface(new_tile, surf, m.is_foundry_metal_plate_at(new_tile), str(p.get("platform_id", "")) != "")
			if step_surf_f == "WATER":
				m._spawn_water_splash(foot_w, false)
			elif not prowl_quiet_f and step_surf_f != "METAL" and step_surf_f != "GRATE":
				m._spawn_footstep_dust(foot_w)
			if m.sfx != null:
				var pace_f: float = clampf(vel.length() / maxf(base_spd, 1.0), 0.15, 1.25) * (0.55 if prowl_quiet_f else 1.0)
				m.sfx.play_footstep(step_surf_f, _get_active_hero_id(), pace_f, foot_w, true)

	_update_fp_chasm_edge_warning(new_wpos, new_tile, is_airborne_now, active_plat_id, player_dt)

	if new_tile != old_tile:
		if not tile_is_chasm_air and not m.chasms.has(new_tile):
			p["last_solid_tile"] = new_tile
			p["_last_solid_tile"] = new_tile
		if m.wow != null and str(p.get("platform_id", "")) == "":
			var is_dash_step: bool = (jump_active and not jump_from_standstill) or iframe_timer > 0.0 or (landed_this_frame and vel.length() >= 180.0) or vel.length() > maxf(235.0, base_spd * 1.18)
			if not clearing_floor_now or is_dash_step:
				m.wow.on_dash_or_step(p, old_tile, new_tile, is_dash_step)
		if not clearing_floor_now and str(p.get("platform_id", "")) == "":
			if m.living != null and m.living.is_active_foundry():
				m.living.on_entity_step_tile(p, old_tile, new_tile)
			if str(m.surfaces.get(old_tile, "")) == "WET":
				m.wet_boot_steps = 3
			elif str(m.surfaces.get(new_tile, "")) == "WET":
				m.wet_boot_steps = 3
			elif m.wet_boot_steps > 0 and str(m.surfaces.get(new_tile, "")) == "":
				m._spawn_bootprint(new_tile, new_tile - old_tile, float(m.wet_boot_steps) / 3.0)
				m.wet_boot_steps -= 1
			if next_elev != prev_elev and not m.ramps.has(new_tile) and not is_airborne_now:
				p["elev_jump_vz"] = 145.0 if next_elev < prev_elev else 115.0
				if is_instance_valid(p.get("rig3d")):
					(p["rig3d"] as CharacterRig3D).play_jump(new_tile - old_tile)
			# Trigger traps & pressure plates immediately on grounded footstep (skipped if jumping above floor!)
			if not landed_this_frame and m.traps.has(new_tile) and not bool(m.traps[new_tile].get("disarmed", false)):
				m.arch.check_trap_trigger(new_tile, p)
		# Update room banner
		for rm in m.room_meta:
			var rct: Rect2i = rm["rect"]
			if rct.has_point(new_tile):
				var rname: String = str(rm.get("name", ""))
				if rname != "" and rname != m.current_room_name:
					m.current_room_name = rname
					m._spawn_popup(new_tile, "✦ %s" % rname, Color("#fde047"))
				break
		if new_tile == m.stairs_pos:
			m._spawn_popup(new_tile, "🪜 PRESS [E] TO DESCEND", Color("#fde047"))

	if new_tile != fov_last_tile:
		fov_last_tile = new_tile
		m._recompute_fov_and_minimap()

	_sync_entity_visual(p, real_dt)

func _is_tile_chasm_or_dyn(tp: Vector2i) -> bool:
	if m.chasms.has(tp):
		return true
	return m.obstacles_sys != null and m.obstacles_sys.is_tile_dynamic_chasm(tp)

func _is_tile_open_for_funnel(src_elev: int, src_tile: Vector2i, tp: Vector2i, allow_chasm: bool, allow_open_door: bool) -> bool:
	if tp.x <= 0 or tp.y <= 0 or tp.x >= m.map_w - 1 or tp.y >= m.map_h - 1:
		return false
	if m.walls.has(tp) or (m.obstacles_sys != null and m.obstacles_sys.is_tile_blocked_by_obstacle(tp)):
		return false
	if (m.chasms.has(tp) or (m.obstacles_sys != null and m.obstacles_sys.is_tile_dynamic_chasm(tp))) and not allow_chasm:
		return false
	if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
		if not (allow_open_door and not bool(m.doors[tp].get("barred", false))):
			return false
	if (m._get_elev(tp) - src_elev) >= 2 and not (m.ramps.has(src_tile) or m.ramps.has(tp)):
		return false
	return true

func _move_body_with_tile_collision(ent: Dictionary, pos: Vector2, delta_v: Vector2, allow_chasm_cross: bool = false) -> Vector2:
	var rad: float = float(ent.get("radius", 14.0))
	var cur: Vector2 = pos
	var is_player: bool = (ent.get("kind") == "PLAYER")
	var is_monster: bool = (ent.get("kind") == "MONSTER")
	# Hitman Door Stealth: Player normal WASD and Jumps stop at closed doors (quiet [E] open, or Kick/Maul to bash!).
	# Alerted monsters (HOSTILE/INVESTIGATING) can still open unbarred doors while chasing, whereas UNWARY guards stay in their rooms!
	var allow_open_door: bool = (is_monster and str(ent.get("alert", "UNWARY")) != "UNWARY")
	var sz_t: int = int(ent.get("size_tiles", 1))

	# X axis
	if absf(delta_v.x) > 0.0001:
		var cand_x := Vector2(cur.x + delta_v.x, cur.y)
		if not _collides_world(ent, cur, cand_x, rad, allow_chasm_cross, allow_open_door):
			cur = cand_x
		elif is_player and not allow_chasm_cross and not is_player_airborne() and absf(delta_v.y) <= absf(delta_v.x) * 0.72:
			# Zelda/Hades 1-tile Doorway, Archway & Ramp Auto-Funnel!
			# NEVER run while airborne or when facing a chasm/dynamic chasm directly ahead (prevents sideways shoving at pit rims!).
			var cur_tx: Vector2i = _world_to_tile(cur)
			var sx: int = 1 if delta_v.x > 0.0 else -1
			var ahead_0x := Vector2i(cur_tx.x + sx, cur_tx.y)
			if not _is_tile_chasm_or_dyn(ahead_0x):
				var src_ex: int = m._get_elev(cur_tx)
				var best_ty: float = cur.y
				var best_dy: float = 36.5
				for dy_f in [0, -1, 1]:
					var side_t := Vector2i(cur_tx.x, cur_tx.y + dy_f)
					var ahead_t := Vector2i(cur_tx.x + sx, cur_tx.y + dy_f)
					if dy_f != 0 and not _is_tile_open_for_funnel(src_ex, cur_tx, side_t, allow_chasm_cross, false):
						continue
					if _is_tile_open_for_funnel(src_ex, side_t, ahead_t, allow_chasm_cross, allow_open_door):
						var tgt_y: float = (float(ahead_t.y) + 0.5) * TILE_SIZE
						var dist_y: float = absf(tgt_y - cur.y)
						if dist_y < best_dy:
							best_dy = dist_y
							best_ty = tgt_y
				if best_dy < 36.0 and best_dy > 0.4:
					var f_ny: float = 1.0 if best_ty > cur.y else -1.0
					var step_y_f: float = minf(best_dy, absf(delta_v.x) * 1.05)
					var diag_x := Vector2(cur.x + delta_v.x * 0.55, cur.y + f_ny * step_y_f)
					if not _collides_world(ent, cur, diag_x, rad, allow_chasm_cross, allow_open_door):
						cur = diag_x
					else:
						var align_p_y := Vector2(cur.x, cur.y + f_ny * step_y_f)
						if not _collides_world(ent, cur, align_p_y, rad, allow_chasm_cross, false):
							cur = align_p_y
		elif is_monster:
			# Corner-slide doorway & 1-tile bridge assist (auto-centers onto narrow planks/ramps!)
			var center_y: float = (roundf(cur.y / TILE_SIZE) * TILE_SIZE) if sz_t >= 2 else ((floorf(cur.y / TILE_SIZE) + 0.5) * TILE_SIZE)
			var pref_ny: float = -1.0 if cur.y > center_y else 1.0
			var nudged_x: bool = false
			for nudge_y in [pref_ny, -pref_ny]:
				var slide_c := Vector2(cur.x + delta_v.x * 0.65, cur.y + nudge_y * absf(delta_v.x) * 0.90)
				if not _collides_world(ent, cur, slide_c, rad, allow_chasm_cross, false):
					cur = slide_c
					nudged_x = true
					break
			if not nudged_x and absf(cur.y - center_y) > 1.0:
				var align_y := Vector2(cur.x, cur.y + pref_ny * minf(absf(cur.y - center_y), absf(delta_v.x) * 0.95))
				if not _collides_world(ent, cur, align_y, rad, allow_chasm_cross, false):
					cur = align_y
	# Y axis
	if absf(delta_v.y) > 0.0001:
		var cand_y := Vector2(cur.x, cur.y + delta_v.y)
		if not _collides_world(ent, cur, cand_y, rad, allow_chasm_cross, allow_open_door):
			cur = cand_y
		elif is_player and not allow_chasm_cross and not is_player_airborne() and absf(delta_v.x) <= absf(delta_v.y) * 0.72:
			var cur_ty: Vector2i = _world_to_tile(cur)
			var sy: int = 1 if delta_v.y > 0.0 else -1
			var ahead_0y := Vector2i(cur_ty.x, cur_ty.y + sy)
			if not _is_tile_chasm_or_dyn(ahead_0y):
				var src_ey: int = m._get_elev(cur_ty)
				var best_tx: float = cur.x
				var best_dx: float = 36.5
				for dx_f in [0, -1, 1]:
					var side_t := Vector2i(cur_ty.x + dx_f, cur_ty.y)
					var ahead_t := Vector2i(cur_ty.x + dx_f, cur_ty.y + sy)
					if dx_f != 0 and not _is_tile_open_for_funnel(src_ey, cur_ty, side_t, allow_chasm_cross, false):
						continue
					if _is_tile_open_for_funnel(src_ey, side_t, ahead_t, allow_chasm_cross, allow_open_door):
						var tgt_x: float = (float(ahead_t.x) + 0.5) * TILE_SIZE
						var dist_x: float = absf(tgt_x - cur.x)
						if dist_x < best_dx:
							best_dx = dist_x
							best_tx = tgt_x
				if best_dx < 36.0 and best_dx > 0.4:
					var f_nx: float = 1.0 if best_tx > cur.x else -1.0
					var step_x_f: float = minf(best_dx, absf(delta_v.y) * 1.05)
					var diag_y := Vector2(cur.x + f_nx * step_x_f, cur.y + delta_v.y * 0.55)
					if not _collides_world(ent, cur, diag_y, rad, allow_chasm_cross, allow_open_door):
						cur = diag_y
					else:
						var align_p_x := Vector2(cur.x + f_nx * step_x_f, cur.y)
						if not _collides_world(ent, cur, align_p_x, rad, allow_chasm_cross, false):
							cur = align_p_x
		elif is_monster:
			var center_x: float = (roundf(cur.x / TILE_SIZE) * TILE_SIZE) if sz_t >= 2 else ((floorf(cur.x / TILE_SIZE) + 0.5) * TILE_SIZE)
			var pref_nx: float = -1.0 if cur.x > center_x else 1.0
			var nudged_y: bool = false
			for nudge_x in [pref_nx, -pref_nx]:
				var slide_c := Vector2(cur.x + nudge_x * absf(delta_v.y) * 0.90, cur.y + delta_v.y * 0.65)
				if not _collides_world(ent, cur, slide_c, rad, allow_chasm_cross, false):
					cur = slide_c
					nudged_y = true
					break
			if not nudged_y and absf(cur.x - center_x) > 1.0:
				var align_x := Vector2(cur.x + pref_nx * minf(absf(cur.x - center_x), absf(delta_v.y) * 0.95), cur.y)
				if not _collides_world(ent, cur, align_x, rad, allow_chasm_cross, false):
					cur = align_x

	# 2-pass hard separation against solid props, living actors & solid 3D decor (jumping does NOT phase through solid enemy torsos!)
	if (is_player or is_monster) and not bool(ent.get("overpenetrate", false)) and not bool(ent.get("charge_active", false)):
		var self_body_r: float = _get_body_radius(ent)
		var ey3_m: float = _get_entity_y3(ent)
		var decor_cols: Array = []
		if not allow_chasm_cross and m.diorama_3d != null and m.diorama_3d.has_method("get_solid_decor_colliders"):
			decor_cols = m.diorama_3d.get_solid_decor_colliders()
		for _sep_pass in range(2):
			for other in m.entities:
				if other == ent or int(other.get("hp", 0)) <= 0:
					continue
				if bool(other.get("overpenetrate", false)) or bool(other.get("charge_active", false)):
					continue
				if absf(ey3_m - _get_entity_y3(other)) > 1.15:
					continue
				var okind: String = str(other.get("kind", ""))
				if not (okind in ["PLAYER", "MONSTER", "PROP"]):
					continue
				var ow: Vector2 = other.get("wpos", _tile_center(other["pos"]))
				if absf(cur.x - ow.x) > 72.0 or absf(cur.y - ow.y) > 72.0:
					continue
				var min_d: float = self_body_r + _get_body_radius(other) - (2.0 if (is_monster and okind == "MONSTER") else 0.0)
				var diff: Vector2 = cur - ow
				var d_sq: float = diff.length_squared()
				if d_sq < min_d * min_d:
					if _share_moving_platform(ent, cur, other, ow):
						continue
					var d: float = sqrt(d_sq)
					var dir_sep: Vector2 = (diff / d) if d > 0.1 else Vector2(1.0, 0.0)
					cur = _try_push_clear(ent, cur, dir_sep * (min_d - d), rad, allow_chasm_cross)
			if not decor_cols.is_empty():
				var ent_elev_dc: int = m._get_elev(ent.get("pos", _world_to_tile(cur)))
				for dc_v in decor_cols:
					var dc: Dictionary = dc_v
					var dc_ev: int = int(dc.get("elev", -1))
					if dc_ev >= 0 and absi(ent_elev_dc - dc_ev) >= 1:
						continue
					var dc_w: Vector2 = dc["wpos"]
					if absf(cur.x - dc_w.x) >= 60.0 or absf(cur.y - dc_w.y) >= 60.0:
						continue
					var min_dc: float = self_body_r + float(dc.get("radius", 12.0))
					var ddiff: Vector2 = cur - dc_w
					var dd_sq: float = ddiff.length_squared()
					if dd_sq < min_dc * min_dc:
						var dd: float = sqrt(dd_sq)
						var ddir: Vector2 = (ddiff / dd) if dd > 0.1 else Vector2(1.0, 0.0)
						cur = _try_push_clear(ent, cur, ddir * (min_dc - dd), rad, allow_chasm_cross)
	return cur

func _get_body_radius(ent: Dictionary) -> float:
	if int(ent.get("size_tiles", 1)) >= 2:
		return 32.0
	var kind_r: String = str(ent.get("kind", ""))
	if kind_r == "PLAYER":
		return 15.0
	if kind_r == "MONSTER":
		return 18.5 if str(ent.get("archetype", "")) in ["FOUNDRY_BRUTE", "BOSS"] else 15.0
	if kind_r == "PROP":
		match str(ent.get("prop_kind", "")):
			"SHRINE", "CRUMBLING_PILLAR":
				return 19.0
			"BOULDER":
				return 18.0
			"FORGE_ANVIL":
				return 17.0
			"BRAZIER", "OIL_CASK", "PRISM", "ARC_PYLON":
				return 15.5
			_:
				return 14.5
	return float(ent.get("radius", 14.5))

func _share_moving_platform(a: Dictionary, aw: Vector2, b: Dictionary, bw: Vector2) -> bool:
	var ap: String = str(a.get("platform_id", ""))
	var bp: String = str(b.get("platform_id", ""))
	if ap != "" and ap == bp:
		return true
	if m != null and m.obstacles_sys != null and m.obstacles_sys.has_method("get_rideable_platform_under"):
		var a_y3: float = float(a.get("platform_base_y3", _elev_to_y3(m._get_elev(a.get("pos", _world_to_tile(aw))))))
		var b_y3: float = float(b.get("platform_base_y3", _elev_to_y3(m._get_elev(b.get("pos", _world_to_tile(bw))))))
		var pa: Dictionary = m.obstacles_sys.get_rideable_platform_under(aw, a_y3, 0.0, 0.0, ap, true)
		if not pa.is_empty() and str(pa.get("kind", "")) in ["RAIL_SHUTTLE", "FORGE_HOIST"]:
			var pb: Dictionary = m.obstacles_sys.get_rideable_platform_under(bw, b_y3, 0.0, 0.0, bp, true)
			if not pb.is_empty() and str(pb.get("id", "")) == str(pa.get("id", "")):
				return true
	return false

func _is_push_tile_safe(ent: Dictionary, cur: Vector2, cand: Vector2, allow_chasm_cross: bool) -> bool:
	if allow_chasm_cross:
		return true
	var ctp: Vector2i = _world_to_tile(cand)
	if not _is_tile_chasm_or_dyn(ctp):
		return true
	if m.obstacles_sys != null and m.obstacles_sys.has_method("is_point_on_rideable_platform"):
		var cur_pid: String = str(ent.get("platform_id", ""))
		var cur_y3: float = _elev_to_y3(m._get_elev(_world_to_tile(cur)))
		if cur_pid != "" and m.obstacles_sys.has_method("get_platform_by_id"):
			var ep: Dictionary = m.obstacles_sys.get_platform_by_id(cur_pid)
			if not ep.is_empty():
				cur_y3 = float(ep.get("plat_base_y3", cur_y3))
		if m.obstacles_sys.is_point_on_rideable_platform(cand, cur_y3, false):
			return true
	return false

func _try_push_clear(ent: Dictionary, cur: Vector2, push_out: Vector2, rad: float, allow_chasm_cross: bool) -> Vector2:
	if push_out.length_squared() < 0.0001:
		return cur
	var cands: Array[Vector2] = [
		cur + push_out,
		Vector2(cur.x + push_out.x, cur.y),
		Vector2(cur.x, cur.y + push_out.y),
	]
	for cand in cands:
		if cand.distance_squared_to(cur) < 0.0001:
			continue
		if _is_push_tile_safe(ent, cur, cand, allow_chasm_cross) and not _collides_world(ent, cur, cand, rad, allow_chasm_cross, false):
			return cand
	return cur

func _resolve_all_actor_overlaps() -> void:
	if m == null:
		return
	var actors: Array[Dictionary] = []
	for e in m.entities:
		if int(e.get("hp", 0)) <= 0:
			continue
		var ek: String = str(e.get("kind", ""))
		if ek != "PLAYER" and ek != "MONSTER":
			continue
		if bool(e.get("charge_active", false)) or bool(e.get("overpenetrate", false)):
			continue
		if float(e.get("height_z", 0.0)) > 0.6:
			continue
		if ek == "PLAYER" and flume_ride_active:
			continue
		actors.append(e)
	var n: int = actors.size()
	if n < 2:
		return
	for _iter in range(2):
		for i in range(n):
			var a: Dictionary = actors[i]
			var aw: Vector2 = a.get("wpos", _tile_center(a["pos"]))
			var ea: int = m._get_elev(a["pos"])
			var ra_body: float = _get_body_radius(a)
			var ra_wall: float = float(a.get("radius", 14.0))
			var a_is_mon: bool = (str(a.get("kind", "")) == "MONSTER")
			for j in range(i + 1, n):
				var b: Dictionary = actors[j]
				var bw: Vector2 = b.get("wpos", _tile_center(b["pos"]))
				if absf(aw.x - bw.x) > 72.0 or absf(aw.y - bw.y) > 72.0:
					continue
				if absi(ea - m._get_elev(b["pos"])) >= 2:
					continue
				var b_is_mon: bool = (str(b.get("kind", "")) == "MONSTER")
				var min_d: float = ra_body + _get_body_radius(b) - (2.0 if (a_is_mon and b_is_mon) else 0.0)
				var diff: Vector2 = bw - aw
				var d_sq: float = diff.length_squared()
				if d_sq >= min_d * min_d:
					continue
				if _share_moving_platform(a, aw, b, bw):
					continue
				var d: float = sqrt(d_sq)
				var dir_ab: Vector2
				if d > 0.1:
					dir_ab = diff / d
				else:
					var ang: float = float((i * 7 + j * 13) % 8) * (PI * 0.25)
					dir_ab = Vector2(cos(ang), sin(ang))
				var overlap: float = min_d - d
				var half_push: Vector2 = dir_ab * (overlap * 0.5)
				var rb_wall: float = float(b.get("radius", 14.0))
				var na: Vector2 = _try_push_clear(a, aw, -half_push, ra_wall, false)
				var nb: Vector2 = _try_push_clear(b, bw, half_push, rb_wall, false)
				var moved_a: float = na.distance_to(aw)
				var moved_b: float = nb.distance_to(bw)
				if moved_a < 0.01 and moved_b < overlap - 0.1:
					nb = _try_push_clear(b, bw, dir_ab * overlap, rb_wall, false)
				elif moved_b < 0.01 and moved_a < overlap - 0.1:
					na = _try_push_clear(a, aw, -dir_ab * overlap, ra_wall, false)
				else:
					var rem_d: float = nb.distance_to(na)
					if rem_d < min_d - 0.1:
						var rem: float = min_d - rem_d
						if moved_a < overlap * 0.45:
							nb = _try_push_clear(b, nb, dir_ab * rem, rb_wall, false)
						elif moved_b < overlap * 0.45:
							na = _try_push_clear(a, na, -dir_ab * rem, ra_wall, false)
				if na.distance_squared_to(aw) >= 0.0001:
					a["wpos"] = na
					var nat: Vector2i = _world_to_tile(na)
					if nat != a["pos"] and _is_push_tile_safe(a, aw, na, false):
						a["pos"] = nat
					aw = na
					ea = m._get_elev(a["pos"])
				if nb.distance_squared_to(bw) >= 0.0001:
					b["wpos"] = nb
					var nbt: Vector2i = _world_to_tile(nb)
					if nbt != b["pos"] and _is_push_tile_safe(b, bw, nb, false):
						b["pos"] = nbt

func nudge_actors_from_door(door_tile: Vector2i) -> void:
	if m == null:
		return
	var dc: Vector2 = _tile_center(door_tile)
	var wall_x: int = int(m.walls.has(door_tile + Vector2i(-1, 0))) + int(m.walls.has(door_tile + Vector2i(1, 0)))
	var wall_y: int = int(m.walls.has(door_tile + Vector2i(0, -1))) + int(m.walls.has(door_tile + Vector2i(0, 1)))
	var perp: Vector2 = Vector2(0.0, 1.0) if wall_x >= wall_y else Vector2(1.0, 0.0)
	for ent in m.entities:
		if int(ent.get("hp", 0)) <= 0 or not (str(ent.get("kind", "")) in ["PLAYER", "MONSTER"]):
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var diff: Vector2 = ew - dc
		if diff.length_squared() > 22.0 * 22.0:
			continue
		var sgn: float = 1.0 if diff.dot(perp) >= 0.0 else -1.0
		var rad: float = float(ent.get("radius", 14.0))
		var cand: Vector2 = _try_push_clear(ent, ew, perp * (sgn * 14.0), rad, false)
		if cand.distance_squared_to(ew) < 0.01:
			cand = _try_push_clear(ent, ew, perp * (-sgn * 14.0), rad, false)
		if cand.distance_squared_to(ew) >= 0.01:
			ent["wpos"] = cand
			var nt: Vector2i = _world_to_tile(cand)
			if nt != ent["pos"] and _is_push_tile_safe(ent, ew, cand, false):
				ent["pos"] = nt

func _dist_sq_point_to_tile(pt: Vector2, tp: Vector2i) -> float:
	var rx0: float = float(tp.x) * TILE_SIZE
	var ry0: float = float(tp.y) * TILE_SIZE
	var cx: float = clampf(pt.x, rx0, rx0 + TILE_SIZE)
	var cy: float = clampf(pt.y, ry0, ry0 + TILE_SIZE)
	var dx: float = pt.x - cx
	var dy: float = pt.y - cy
	return dx * dx + dy * dy

func _has_world_los(from_w: Vector2, to_w: Vector2, allow_end_blocker: bool = false) -> bool:
	var diff: Vector2 = to_w - from_w
	var dist: float = diff.length()
	if dist < 4.0:
		return true
	var from_t: Vector2i = _world_to_tile(from_w)
	var to_t: Vector2i = _world_to_tile(to_w)
	var steps: int = maxi(2, int(ceil(dist / 12.0)))
	for i in range(1, steps + 1):
		var frac: float = float(i) / float(steps)
		var pt: Vector2 = from_w + diff * frac
		var tp: Vector2i = _world_to_tile(pt)
		if tp == from_t:
			continue
		if allow_end_blocker and tp == to_t:
			continue
		if m.walls.has(tp):
			return false
		if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
			return false
	return true

func _collides_world(ent: Dictionary, from_w: Vector2, to_w: Vector2, rad: float, allow_chasm: bool, auto_open_door: bool) -> bool:
	var src_tile: Vector2i = _world_to_tile(from_w)
	var src_elev: int = m._get_elev(src_tile)
	var rad_sq: float = rad * rad
	var move_v: Vector2 = to_w - from_w
	var move_dir_n: Vector2 = move_v.normalized() if move_v.length_squared() > 0.0001 else Vector2.ZERO
	var is_player_c: bool = (ent.get("kind") == "PLAYER")
	var ent_pid_c: String = str(ent.get("platform_id", ""))
	var ent_on_hoist_c: bool = false
	var ent_plat_y3_c: float = _elev_to_y3(src_elev)
	var use_y3_elev_c: bool = false
	if ent_pid_c != "" and m.obstacles_sys != null and m.obstacles_sys.has_method("get_platform_by_id"):
		var ep_c: Dictionary = m.obstacles_sys.get_platform_by_id(ent_pid_c)
		if not ep_c.is_empty():
			ent_plat_y3_c = float(ep_c.get("plat_base_y3", ent_plat_y3_c))
			ent_on_hoist_c = (str(ep_c.get("kind", "")) == "FORGE_HOIST")
			use_y3_elev_c = true
	elif is_player_c and is_player_airborne() and (bool(ent.get("platform_jump_active", false)) or _is_tile_chasm_or_dyn(src_tile)):
		ent_plat_y3_c = float(ent.get("platform_jump_y3", _elev_to_y3(m._get_elev(jump_last_safe_tile))))
		use_y3_elev_c = true
	var to_on_plat_c: bool = (not allow_chasm and m.obstacles_sys != null and m.obstacles_sys.has_method("is_point_on_rideable_platform") and m.obstacles_sys.is_point_on_rideable_platform(to_w, ent_plat_y3_c, false))
	var door_open_cands: Array[Vector2i] = []
	var min_x: int = floori((to_w.x - rad) / TILE_SIZE)
	var max_x: int = floori((to_w.x + rad) / TILE_SIZE)
	var min_y: int = floori((to_w.y - (rad + (10.0 if src_elev >= 2 else 0.0))) / TILE_SIZE)
	var max_y: int = floori((to_w.y + rad) / TILE_SIZE)
	for ty in range(min_y, max_y + 1):
		for tx in range(min_x, max_x + 1):
			var tp := Vector2i(tx, ty)
			if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
				return true
			var d2_to: float = _dist_sq_point_to_tile(to_w, tp)
			var is_direct_n_wall: bool = (src_elev >= 2 and tp.y < src_tile.y and tp.x == src_tile.x and m.walls.has(tp) and is_player_c)
			var pre_lim: float = (rad + 9.0) * (rad + 9.0) if is_direct_n_wall else rad_sq
			if d2_to >= pre_lim:
				continue
			var blocked: bool = false
			var eff_rad_sq: float = rad_sq
			if m.walls.has(tp) or (m.obstacles_sys != null and m.obstacles_sys.is_tile_blocked_by_obstacle(tp, ent)):
				blocked = true
				# On elevated z=2 High Dais tiles, keep feet cleanly below the overhanging directly-North wall brick face
				# (strictly tp.x == src_tile.x so diagonal doorway jambs NEVER strangle 1-tile North doors!)
				if is_direct_n_wall:
					var nr: float = rad + 9.0
					eff_rad_sq = nr * nr
			elif (m.chasms.has(tp) or (m.obstacles_sys != null and m.obstacles_sys.is_tile_dynamic_chasm(tp))) and not allow_chasm and not to_on_plat_c:
				blocked = true
			elif m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
				var can_bash_this: bool = auto_open_door and not bool(m.doors[tp].get("barred", false))
				if can_bash_this and is_player_c:
					# Require intentional head-on dash into the door face using tile contact normal (never bash on a parallel corner graze!)
					var rx0_d: float = float(tp.x) * TILE_SIZE
					var ry0_d: float = float(tp.y) * TILE_SIZE
					var hit_pt_d := Vector2(clampf(from_w.x, rx0_d, rx0_d + TILE_SIZE), clampf(from_w.y, ry0_d, ry0_d + TILE_SIZE))
					var to_door: Vector2 = hit_pt_d - from_w
					if to_door.length_squared() < 1.0:
						to_door = _tile_center(tp) - from_w
					var intend_dir: Vector2 = move_dir_n
					if to_door.length_squared() > 1.0 and intend_dir.length_squared() > 0.01:
						if intend_dir.normalized().dot(to_door.normalized()) < 0.65:
							can_bash_this = false
				if can_bash_this:
					if not door_open_cands.has(tp):
						door_open_cands.append(tp)
				else:
					blocked = true
			elif tp != src_tile and ent_on_hoist_c:
				# Hoist Exit Guard: block stepping off a FORGE_HOIST onto a ledge differing by > 0.72m unless jumping!
				if not (is_player_c and is_player_airborne()):
					var tp_y3_h: float = _elev_to_y3(m._get_elev(tp))
					if absf(tp_y3_h - ent_plat_y3_c) > 0.72:
						blocked = true
			elif tp != src_tile and use_y3_elev_c:
				# Riding a z=2 chasm saw/shuttle or leaping across a z=2 chasm uses platform base elevation instead of chasm z=0!
				var tp_y3_p: float = _elev_to_y3(m._get_elev(tp))
				if (tp_y3_p - ent_plat_y3_c) >= 2.0:
					var has_ramp_p: bool = m.ramps.has(src_tile) or m.ramps.has(tp)
					if not has_ramp_p:
						blocked = true
			elif tp != src_tile and (m._get_elev(tp) - src_elev) >= 2:
				# Walking units can hop 1-tier steps freely, and are only blocked by 2-tier sheer cliffs (z=0 -> z=2) without a ramp!
				var has_ramp: bool = m.ramps.has(src_tile) or m.ramps.has(tp)
				if not has_ramp:
					blocked = true
			if blocked:
				if d2_to >= eff_rad_sq:
					continue
				# Anti-stuck guarantee: if already overlapping a blocking tile (e.g. just dropped off a sheer cliff),
				# ALWAYS allow moving AWAY from or parallel to it instead of gluing the character in place!
				var d2_from: float = _dist_sq_point_to_tile(from_w, tp)
				if d2_from < eff_rad_sq and d2_to >= d2_from - 0.01:
					continue
				return true
	# Only commit door bashing/opening AFTER confirming the move is not blocked by any wall/chasm/barred door!
	for dtp in door_open_cands:
		if is_player_c:
			m.arch.bash_door(dtp, "DASH")
		else:
			m._toggle_door(dtp, true, false)
	return false

# ------------------------------------------------------------------------------
# Continuous 60 FPS Kinetic Physics (Kicked Barrels, Rolling Boulders, Billiards)
# ------------------------------------------------------------------------------

func apply_impulse(ent: Dictionary, impulse_vel: Vector2, force_level: int = 3) -> void:
	if ent.is_empty() or m._is_immovable(ent) or int(ent.get("hp", 0)) <= 0:
		return
	if _is_overseer_kael(ent) and bool(ent.get("hyper_armor", false)) and force_level < 5:
		return
	if not ent.has("wpos"):
		init_entity(ent)
	var foot_imp: Dictionary = get_footing_modifiers(ent)
	var kb_mult_f: float = 1.0 if bool(ent.get("charge_active", false)) else float(foot_imp.get("kb_taken_mult", 1.0))
	var eff_impulse: Vector2 = impulse_vel * kb_mult_f
	# CHRONOS STASIS (BotW-style): While frozen in stasis, accumulate & supercharge kinetic impulse instead of moving!
	if float(ent.get("stasis_timer", 0.0)) > 0.0:
		var stored: Vector2 = ent.get("stasis_stored_vel", Vector2.ZERO)
		stored += eff_impulse * 0.85
		if stored.length() > 920.0:
			stored = stored.normalized() * 920.0
		ent["stasis_stored_vel"] = stored
		var sh: int = int(ent.get("stasis_hits", 0)) + 1
		ent["stasis_hits"] = sh
		ent["stasis_force"] = maxi(int(ent.get("stasis_force", 3)), force_level) + 1
		m.combo.register_link("STASIS CHARGE ×%d" % sh)
		m.sfx.play_at("stasis_tick", ent["wpos"], -6.0, minf(1.30, 0.92 + float(sh) * 0.11), true)
		m._spawn_hit_sparks(ent["pos"], Color("#fbbf24") if sh == 1 else (Color("#f97316") if sh == 2 else Color("#ef4444")), 12)
		m._spawn_popup(ent["pos"], "STASIS CHARGE ×%d!" % sh, Color("#fbbf24") if sh < 3 else Color("#ef4444"))
		_sync_stasis_arrow(ent)
		return
	var cur_v: Vector2 = ent.get("vel", Vector2.ZERO)
	if cur_v.length() < 45.0:
		ent["bounce_count"] = 0
		ent["launched_over_chasm"] = false
	ent["vel"] = cur_v * 0.25 + eff_impulse
	ent["kinetic_force"] = maxi(int(ent.get("kinetic_force", 3)), force_level)
	ent["kicked_active"] = true
	ent["_needs_anti_jam"] = true
	if not m.is_env_autonomous():
		ent["player_touched_t"] = maxf(float(ent.get("player_touched_t", 0.0)), 6.0)
		m.mark_player_acted(ent.get("pos", Vector2i(-1, -1)), 2)
	if ent.get("kind") == "MONSTER":
		ent["alert"] = "HOSTILE"
		ent["ai_state"] = "CHASE"
		ent["idle_activity"] = ""
		var keep_poised_windup: bool = (
			float(ent.get("windup_timer", 0.0)) > 0.0
			and (bool(ent.get("is_boss", false)) or str(ent.get("archetype", "")) == "BOSS" or bool(ent.get("hyper_armor", false)))
		)
		if not keep_poised_windup:
			ent["windup_timer"] = 0.0
			ent["windup_kind"] = ""
			if str(ent.get("combat_phase", "IDLE")) == "WINDUP":
				ent["combat_phase"] = "IDLE"
		m._update_alert_badge(ent)
	if not _tether_propagating and eff_impulse.length() >= 170.0:
		_propagate_tether_impulse(ent, eff_impulse, force_level)

func _clear_tethers_and_wards() -> void:
	for t_d in active_tethers:
		var ln: Variant = (t_d as Dictionary).get("line")
		if is_instance_valid(ln):
			(ln as Node).queue_free()
	active_tethers.clear()
	for w_d in ricochet_wards:
		var nd: Variant = (w_d as Dictionary).get("node")
		if is_instance_valid(nd):
			(nd as Node).queue_free()
	ricochet_wards.clear()
	_tether_propagating = false

func _find_entity_by_id(eid: String) -> Dictionary:
	if m == null or eid == "":
		return {}
	for e in m.entities:
		if str(e.get("id", "")) == eid and int(e.get("hp", 0)) > 0:
			return e
	return {}

func cast_kinetic_tether(gp: Vector2i) -> void:
	var best_a: Dictionary = {}
	var best_ad: float = 1.65 * float(TILE_SIZE)
	var gp_w: Vector2 = aim_world if aim_world.length_squared() > 1.0 else _tile_center(gp)
	for e in m.entities:
		if e == m.player_ent or int(e.get("hp", 0)) <= 0 or m._is_immovable(e):
			continue
		var ew: Vector2 = e.get("wpos", _tile_center(e["pos"]))
		var da: float = ew.distance_to(gp_w)
		if e["pos"] == gp:
			da = minf(da, 8.0)
		if da < best_ad:
			best_ad = da
			best_a = e
	if best_a.is_empty():
		m._log("Kinetic Tether: Aim at a movable Foe or Prop to link it with its nearest neighbor!")
		return
	var aw: Vector2 = best_a.get("wpos", _tile_center(best_a["pos"]))
	var best_b: Dictionary = {}
	var best_bd: float = 3.4 * float(TILE_SIZE)
	for e2 in m.entities:
		if e2 == m.player_ent or e2 == best_a or int(e2.get("hp", 0)) <= 0 or m._is_immovable(e2):
			continue
		var bw: Vector2 = e2.get("wpos", _tile_center(e2["pos"]))
		var db: float = bw.distance_to(aw)
		if db < best_bd:
			best_bd = db
			best_b = e2
	if best_b.is_empty():
		# Bare single-enemy room floor: short elastic tug toward caster so it's never a dead button!
		var pw_t: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
		var tug_v: Vector2 = (pw_t - aw).normalized() * 280.0
		m.combo.register_link("KINETIC TETHER")
		apply_impulse(best_a, tug_v, 3)
		m.sfx.play("wind", -6.5, 1.25)
		m._spawn_beam_vfx([m.player_ent["pos"], best_a["pos"]], Color("#c084fc"))
		m._spawn_popup(best_a["pos"], "⛓ TETHER TUG!", Color("#c084fc"))
		return
	if active_tethers.size() >= 2:
		var old_t: Dictionary = active_tethers.pop_front()
		if is_instance_valid(old_t.get("line")):
			(old_t["line"] as Node).queue_free()
	var cord := Line2D.new()
	cord.width = 4.5
	cord.z_index = 41
	cord.default_color = Color("#d946ef")
	if m.unshaded_mat != null:
		cord.material = m.unshaded_mat
	var bw_f: Vector2 = best_b.get("wpos", _tile_center(best_b["pos"]))
	cord.points = PackedVector2Array([aw, bw_f])
	if m.fx_layer != null and is_instance_valid(m.fx_layer):
		m.fx_layer.add_child(cord)
	active_tethers.append({
		"a_id": str(best_a.get("id", "")),
		"b_id": str(best_b.get("id", "")),
		"ttl": 5.0,
		"line": cord,
	})
	m.combo.register_link("KINETIC TETHER")
	if m.is_sandbox_mode and m.sandbox != null:
		m.sandbox.record_physics_event("KINETIC_TETHER", 1.0, "Tethered Pair")
	m.sfx.play("prism", -6.0, 1.22)
	m._spawn_hit_sparks(best_a["pos"], Color("#c084fc"), 10)
	m._spawn_hit_sparks(best_b["pos"], Color("#38bdf8"), 10)
	m._spawn_popup(best_a["pos"], "⛓ TETHERED!", Color("#c084fc"))

func _propagate_tether_impulse(src_ent: Dictionary, impulse_vel: Vector2, force_level: int) -> void:
	if active_tethers.is_empty():
		return
	var sid: String = str(src_ent.get("id", ""))
	if sid == "":
		return
	for i in range(active_tethers.size() - 1, -1, -1):
		var td: Dictionary = active_tethers[i]
		var partner_id: String = ""
		if str(td.get("a_id", "")) == sid:
			partner_id = str(td.get("b_id", ""))
		elif str(td.get("b_id", "")) == sid:
			partner_id = str(td.get("a_id", ""))
		if partner_id == "":
			continue
		var partner: Dictionary = _find_entity_by_id(partner_id)
		if is_instance_valid(td.get("line")):
			(td["line"] as Node).queue_free()
		active_tethers.remove_at(i)
		if not partner.is_empty():
			_tether_propagating = true
			apply_impulse(partner, impulse_vel, maxi(4, force_level))
			_tether_propagating = false
			m.combo.register_link("TETHER SNAP!")
			m.sfx.play("wind", -5.0, 1.38)
			m._spawn_hit_sparks(partner["pos"], Color("#d946ef"), 14)
			m._spawn_popup(partner["pos"], "⛓ TETHER SNAP!", Color("#e879f9"))

func _propagate_tether_chasm_drop(fallen_ent: Dictionary, chasm_tp: Vector2i) -> void:
	if active_tethers.is_empty():
		return
	var fid: String = str(fallen_ent.get("id", ""))
	var chasm_w: Vector2 = _tile_center(chasm_tp)
	for i in range(active_tethers.size() - 1, -1, -1):
		var td: Dictionary = active_tethers[i]
		var partner_id: String = ""
		if str(td.get("a_id", "")) == fid:
			partner_id = str(td.get("b_id", ""))
		elif str(td.get("b_id", "")) == fid:
			partner_id = str(td.get("a_id", ""))
		if partner_id == "":
			continue
		var partner: Dictionary = _find_entity_by_id(partner_id)
		if is_instance_valid(td.get("line")):
			(td["line"] as Node).queue_free()
		active_tethers.remove_at(i)
		if not partner.is_empty():
			var pw_p: Vector2 = partner.get("wpos", _tile_center(partner["pos"]))
			var yank_d: Vector2 = (chasm_w - pw_p).normalized()
			if yank_d.length_squared() < 0.01:
				yank_d = Vector2.RIGHT
			partner["drop_kicked"] = true
			_tether_propagating = true
			apply_impulse(partner, yank_d * 520.0, 5)
			_tether_propagating = false
			m.combo.register_link("TETHER CHASM DRAG!")
			m.sfx.play("wind", -4.5, 1.45)
			m._spawn_popup(partner["pos"], "⛓ DRAGGED DOWN!", Color("#c084fc"))

func cast_ricochet_ward(gp: Vector2i) -> void:
	if gp.x < 0 or gp.y < 0 or gp.x >= m.map_w or gp.y >= m.map_h or m.chasms.has(gp):
		m._log("Ricochet Ward: Place on any wall, pillar, or solid floor tile!")
		return
	# Replace existing ward on same tile or cap at 2 active wards!
	for i in range(ricochet_wards.size() - 1, -1, -1):
		if (ricochet_wards[i] as Dictionary).get("pos") == gp:
			if is_instance_valid(ricochet_wards[i].get("node")):
				(ricochet_wards[i]["node"] as Node).queue_free()
			ricochet_wards.remove_at(i)
	if ricochet_wards.size() >= 2:
		var old_w: Dictionary = ricochet_wards.pop_front()
		if is_instance_valid(old_w.get("node")):
			(old_w["node"] as Node).queue_free()
	var ww: Vector2 = _tile_center(gp)
	var wey: float = m._elev_y_offset(m._get_elev(gp))
	var wnode := Node2D.new()
	wnode.z_index = 40
	wnode.position = ww + Vector2(0.0, wey - 6.0)
	var ring := Polygon2D.new()
	ring.polygon = PackedVector2Array([
		Vector2(0, -18), Vector2(13, -13), Vector2(18, 0), Vector2(13, 13),
		Vector2(0, 18), Vector2(-13, 13), Vector2(-18, 0), Vector2(-13, -13),
	])
	ring.color = Color(0.22, 0.78, 1.0, 0.42)
	if m.unshaded_mat != null:
		ring.material = m.unshaded_mat
	wnode.add_child(ring)
	var core := Polygon2D.new()
	core.polygon = PackedVector2Array([Vector2(0, -9), Vector2(9, 0), Vector2(0, 9), Vector2(-9, 0)])
	core.color = Color(0.88, 0.98, 1.0, 0.90)
	if m.unshaded_mat != null:
		core.material = m.unshaded_mat
	wnode.add_child(core)
	if m.fx_layer != null and is_instance_valid(m.fx_layer):
		m.fx_layer.add_child(wnode)
	ricochet_wards.append({
		"pos": gp,
		"wpos": ww,
		"ttl": 6.0,
		"node": wnode,
	})
	m.combo.register_link("RICOCHET WARD")
	m.sfx.play("prism", -5.5, 1.32)
	m._spawn_shockwave(gp, 95.0, Color("#38bdf8"), 0.015)
	m._spawn_popup(gp, "◈ RICOCHET WARD (6s)!", Color("#38bdf8"))

func find_ricochet_ward_at(tp: Vector2i) -> Dictionary:
	for wd in ricochet_wards:
		if (wd as Dictionary).get("pos") == tp:
			return wd as Dictionary
	return {}

func _compute_ward_ricochet_dir(from_w: Vector2, fallback_dir: Vector2) -> Vector2:
	var best_e: Dictionary = {}
	var best_d: float = 6.5 * float(TILE_SIZE)
	for e in m.entities:
		if e == m.player_ent or e.get("kind") != "MONSTER" or int(e.get("hp", 0)) <= 0:
			continue
		var ew: Vector2 = e.get("wpos", _tile_center(e["pos"]))
		var d_e: float = ew.distance_to(from_w)
		if d_e > 18.0 and d_e < best_d:
			best_d = d_e
			best_e = e
	if not best_e.is_empty():
		var tw: Vector2 = best_e.get("wpos", _tile_center(best_e["pos"]))
		return (tw - from_w).normalized()
	return (-fallback_dir).normalized() if fallback_dir.length_squared() > 0.01 else Vector2.RIGHT

func _step_tethers_and_wards(sim_dt: float) -> void:
	for i in range(active_tethers.size() - 1, -1, -1):
		var td: Dictionary = active_tethers[i]
		td["ttl"] = float(td.get("ttl", 0.0)) - sim_dt
		var ea: Dictionary = _find_entity_by_id(str(td.get("a_id", "")))
		var eb: Dictionary = _find_entity_by_id(str(td.get("b_id", "")))
		if float(td["ttl"]) <= 0.0 or ea.is_empty() or eb.is_empty():
			if is_instance_valid(td.get("line")):
				(td["line"] as Node).queue_free()
			active_tethers.remove_at(i)
			continue
		if is_instance_valid(td.get("line")):
			var aw_t: Vector2 = ea.get("wpos", _tile_center(ea["pos"])) + Vector2(0.0, float(ea.get("visual_elev_y", 0.0)) - 10.0)
			var bw_t: Vector2 = eb.get("wpos", _tile_center(eb["pos"])) + Vector2(0.0, float(eb.get("visual_elev_y", 0.0)) - 10.0)
			(td["line"] as Line2D).points = PackedVector2Array([aw_t, bw_t])

	for j in range(ricochet_wards.size() - 1, -1, -1):
		var wd: Dictionary = ricochet_wards[j]
		wd["ttl"] = float(wd.get("ttl", 0.0)) - sim_dt
		if float(wd["ttl"]) <= 0.0:
			if is_instance_valid(wd.get("node")):
				(wd["node"] as Node).queue_free()
			ricochet_wards.remove_at(j)
			continue
		if is_instance_valid(wd.get("node")):
			var wn: Node2D = wd["node"]
			wn.rotation += sim_dt * 2.4
			wn.modulate.a = clampf(float(wd["ttl"]) / 1.2, 0.25, 1.0)
		# Floor-placed Ricochet Ward acts as a 1.8x kinetic pinball bumper on passing fast bodies!
		var wtp: Vector2i = wd["pos"]
		if not m.walls.has(wtp):
			var ww_f: Vector2 = wd["wpos"]
			for ent_w in m.entities:
				if ent_w == m.player_ent or int(ent_w.get("hp", 0)) <= 0 or m._is_immovable(ent_w):
					continue
				var ev_w: Vector2 = ent_w.get("vel", Vector2.ZERO)
				if ev_w.length() < 110.0:
					continue
				if float(ent_w.get("ward_bump_cd", 0.0)) > 0.0:
					continue
				var ew_w: Vector2 = ent_w.get("wpos", _tile_center(ent_w["pos"]))
				if ew_w.distance_to(ww_f) <= 28.0:
					var bdir: Vector2 = _compute_ward_ricochet_dir(ww_f, ev_w.normalized())
					var cur_bc_fw: int = int(ent_w.get("bounce_count", 0))
					var can_boost_fw: bool = cur_bc_fw < MAX_KINETIC_BOUNCES
					if can_boost_fw:
						ent_w["bounce_count"] = cur_bc_fw + 1
						ent_w["vel"] = bdir * clampf(ev_w.length() * 1.8, 460.0, 920.0)
						m.combo.register_link("WARD REBOUND 1.8×!")
						m.sfx.play_at("prism", ww_f, -5.0, 1.35)
						m._spawn_hit_sparks(wtp, Color("#38bdf8"), 14)
						m._spawn_popup(wtp, "◈ WARD REBOUND 1.8×!", Color("#38bdf8"))
						if m.has_method("record_chain_event"):
							m.record_chain_event("PARRY_OR_DEFLECT", {"kind": "RICOCHET_WARD", "pos": wtp, "entity": ent_w})
					else:
						ent_w["vel"] = bdir * (ev_w.length() * 0.45)
					ent_w["ward_bump_cd"] = 0.28

func cast_stasis_lock(gp: Vector2i) -> void:
	var best_e: Dictionary = {}
	var best_d: float = 48.0
	for e in m.entities:
		if e == m.player_ent or int(e.get("hp", 0)) <= 0 or m._is_immovable(e):
			continue
		var ew: Vector2 = e.get("wpos", _tile_center(e["pos"]))
		var d_w: float = ew.distance_to(aim_world)
		if d_w < best_d or e["pos"] == gp:
			best_d = d_w
			best_e = e
	if best_e.is_empty():
		m._log("Chronos Stasis: Target a Barrel, Boulder, Prism, or Foe to freeze & store kinetic energy!")
		return
	# Re-casting Stasis on an already-frozen target detonates & releases stored momentum immediately!
	if float(best_e.get("stasis_timer", 0.0)) > 0.0:
		release_stasis(best_e)
		return
	m.combo.register_link("CHRONOS STASIS")
	best_e["stasis_timer"] = 2.5
	best_e["stasis_stored_vel"] = best_e.get("vel", Vector2.ZERO)
	best_e["stasis_hits"] = 1 if (best_e.get("vel", Vector2.ZERO) as Vector2).length() > 40.0 else 0
	best_e["stasis_force"] = maxi(3, int(best_e.get("kinetic_force", 3)))
	best_e["vel"] = Vector2.ZERO
	best_e["windup_timer"] = 0.0
	best_e["windup_kind"] = ""
	if str(best_e.get("combat_phase", "IDLE")) == "WINDUP":
		best_e["combat_phase"] = "IDLE"
	if is_instance_valid(best_e.get("sprite")):
		(best_e["sprite"] as CanvasItem).modulate = Color(1.35, 1.15, 0.42, 1.0)
	_sync_stasis_arrow(best_e)
	m.sfx.play_at("stasis_lock", best_e.get("wpos", _tile_center(best_e["pos"])), -6.0, 1.0, true)
	m._spawn_shockwave(best_e["pos"], 95.0, Color(0.98, 0.78, 0.18, 0.52), 0.012)
	m._spawn_popup(best_e["pos"], "STASIS LOCK! (STRIKE TO CHARGE)", Color("#fbbf24"))

func release_stasis(ent: Dictionary) -> void:
	ent["stasis_timer"] = 0.0
	var stored: Vector2 = ent.get("stasis_stored_vel", Vector2.ZERO)
	var hits: int = int(ent.get("stasis_hits", 0))
	var s_force: int = int(ent.get("stasis_force", 4))
	ent["stasis_stored_vel"] = Vector2.ZERO
	ent["stasis_hits"] = 0
	var raw_arr: Variant = ent.get("stasis_arrow")
	if is_instance_valid(raw_arr):
		(raw_arr as Node).queue_free()
	ent.erase("stasis_arrow")
	if is_instance_valid(ent.get("sprite")):
		(ent["sprite"] as CanvasItem).modulate = Color.WHITE
	if stored.length() > 25.0:
		m.combo.register_link("STASIS LAUNCH!")
		m.sfx.play_at("stasis_release", ent.get("wpos", _tile_center(ent["pos"])), -5.8, 1.0, true)
		m.shake_strength = maxf(m.shake_strength, 5.2)
		m._spawn_shockwave(ent["pos"], 130.0, Color(1.0, 0.55, 0.15, 0.55), 0.016)
		m._spawn_popup(ent["pos"], "STASIS RELEASE (×%d)!" % maxi(1, hits), Color("#f97316"))
		ent["stasis_launched"] = true
		ent["launch_source"] = "STASIS"
		if hits >= 2:
			var is_b_st: bool = (str(ent.get("prop_kind", "")) == "BOULDER")
			ent["vel_z"] = maxf(float(ent.get("vel_z", 0.0)), 3.4 if is_b_st else 6.2)
			ent["height_z"] = maxf(float(ent.get("height_z", 0.0)), 0.16 if is_b_st else 0.24)
		if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("add_camera_punch_3d"):
			m.diorama_3d.add_camera_punch_3d(stored.normalized(), 0.36)
		if m.is_sandbox_mode and m.sandbox != null:
			m.sandbox.record_physics_event("STASIS_LAUNCH", stored.length(), "Stasis ×%d" % maxi(1, hits))
		apply_impulse(ent, stored, maxi(5, s_force))
	else:
		m.sfx.play("prism", -8.0, 0.85)
		m._spawn_popup(ent["pos"], "STASIS ENDED", Color("#fde68a"))

func _sync_stasis_arrow(ent: Dictionary) -> void:
	if m.fx_layer == null or not is_instance_valid(m.fx_layer):
		return
	var raw_arr: Variant = ent.get("stasis_arrow")
	var ln: Line2D = null
	if is_instance_valid(raw_arr) and raw_arr is Line2D:
		ln = raw_arr as Line2D
	else:
		ln = Line2D.new()
		ln.width = 5.5
		ln.z_index = 48
		if m.unshaded_mat != null:
			ln.material = m.unshaded_mat
		m.fx_layer.add_child(ln)
		ent["stasis_arrow"] = ln
	var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
	var ey: float = float(ent.get("visual_elev_y", 0.0))
	var stored: Vector2 = ent.get("stasis_stored_vel", Vector2.ZERO)
	var hits: int = int(ent.get("stasis_hits", 0))
	if stored.length() < 10.0:
		ln.visible = false
		return
	ln.visible = true
	var arrow_len: float = clampf(stored.length() * 0.14, 34.0, 118.0)
	var dir_a: Vector2 = stored.normalized()
	var p0: Vector2 = ew + Vector2(0.0, ey - 8.0)
	var p1: Vector2 = p0 + dir_a * arrow_len
	var perp: Vector2 = Vector2(-dir_a.y, dir_a.x) * 10.0
	ln.points = PackedVector2Array([p0, p1, p1 - dir_a * 12.0 + perp, p1, p1 - dir_a * 12.0 - perp])
	ln.default_color = Color("#fbbf24") if hits <= 1 else (Color("#f97316") if hits == 2 else Color("#ef4444"))

func trigger_air_intercept(ent: Dictionary, source: String = "MELEE") -> bool:
	if ent.is_empty() or ent.get("kind") != "MONSTER" or int(ent.get("hp", 0)) <= 0:
		return false
	if float(ent.get("height_z", 0.0)) <= 0.18:
		return false
	if float(ent.get("air_intercept_cd", 0.0)) > 0.0:
		return false
	ent["air_intercept_cd"] = 0.14
	var ac: int = int(ent.get("air_combo_count", 0)) + 1
	ent["air_combo_count"] = ac
	ent["vel_z"] = maxf(float(ent.get("vel_z", 0.0)), 3.8)
	ent["height_z"] = maxf(float(ent.get("height_z", 0.0)), 0.24)
	ent["tumble_pitch"] = clampf(float(ent.get("tumble_pitch", 0.0)) + 0.55, -1.55, 1.55)
	m.combo.register_link("AIR INTERCEPT!")
	refund_focus(20.0)
	m.trigger_hitstop(0.042)
	m.sfx.play_at("crit", ent.get("wpos", _tile_center(ent["pos"])), -5.5, minf(1.38, 1.12 + float(ac) * 0.08), true)
	m._spawn_hit_sparks(ent["pos"], Color("#38bdf8"), 14)
	m._damage_entity(ent, 4, Color("#38bdf8"), "AIR INTERCEPT -4! (×%d)" % ac if ac > 1 else "AIR INTERCEPT -4!", true)
	if m.is_sandbox_mode and m.sandbox != null:
		m.sandbox.record_physics_event("AIR_INTERCEPT", 4.0, "Combo ×%d" % ac)
	return true

func _nudge_rested_prop_overlaps(ent: Dictionary) -> void:
	if m == null or ent.is_empty() or int(ent.get("hp", 0)) <= 0 or m._is_immovable(ent):
		if not ent.is_empty():
			ent["_needs_anti_jam"] = false
		return
	if str(ent.get("kind", "")) != "PROP":
		ent["_needs_anti_jam"] = false
		return
	if float(ent.get("height_z", 0.0)) > 0.14 or str(ent.get("platform_id", "")) != "":
		return
	var ew: Vector2 = ent.get("wpos", _tile_center(ent.get("pos", Vector2i.ZERO)))
	var erad: float = float(ent.get("radius", 14.0))
	var ey3: float = _get_entity_y3(ent)
	for other in m.entities:
		if other == ent or int(other.get("hp", 0)) <= 0:
			continue
		if absf(ey3 - _get_entity_y3(other)) > 1.15:
			continue
		var ow: Vector2 = other.get("wpos", _tile_center(other.get("pos", Vector2i.ZERO)))
		if _share_moving_platform(ent, ew, other, ow):
			continue
		var orad: float = float(other.get("radius", 14.0))
		var min_d: float = erad + orad
		var diff: Vector2 = ew - ow
		var d2: float = diff.length_squared()
		if d2 >= min_d * min_d:
			continue
		var d: float = sqrt(d2)
		var push_n: Vector2 = (diff / d) if d > 0.01 else Vector2(1.0, 0.0)
		var ov: float = minf(min_d - d, 6.0)
		var e_cand: Vector2 = _try_push_clear(ent, ew, push_n * ov, erad, false)
		if e_cand.distance_squared_to(ew) >= 0.0001:
			ent["wpos"] = e_cand
			var nt: Vector2i = _world_to_entity_tile(e_cand, int(ent.get("size_tiles", 1)))
			if nt != ent["pos"] and _is_push_tile_safe(ent, ew, e_cand, false):
				ent["pos"] = nt
			ent["_needs_anti_jam"] = true
			return
		if not m._is_immovable(other) and other.get("kind") != "PLAYER":
			var o_cand: Vector2 = _try_push_clear(other, ow, -push_n * ov, orad, false)
			if o_cand.distance_squared_to(ow) >= 0.0001:
				other["wpos"] = o_cand
				var ont: Vector2i = _world_to_entity_tile(o_cand, int(other.get("size_tiles", 1)))
				if ont != other["pos"] and _is_push_tile_safe(other, ow, o_cand, false):
					other["pos"] = ont
				ent["_needs_anti_jam"] = true
				return
	ent["_needs_anti_jam"] = false

func _apply_kinetic_surface_carry(ent: Dictionary, tile: Vector2i, is_boulder: bool, spd: float) -> void:
	if m == null or ent.is_empty() or int(ent.get("hp", 0)) <= 0:
		return
	var sf_t: String = str(m.surfaces.get(tile, ""))
	var is_fire_tile: bool = (sf_t == "BURNING") or m.burning_oil_water.has(tile)
	var is_oil_tile: bool = (sf_t == "OIL") or m.oil_slick.has(tile) or m.oil_film.has(tile)
	var is_wet_tile: bool = (sf_t == "WET") or m.wet_film.has(tile)
	if is_fire_tile:
		if str(ent.get("elem_state", "")) == "WET" and not is_boulder:
			ent["elem_state"] = ""
			m._set_surface(tile, "STEAM")
			m.steam_timers[tile] = 3
			m._spawn_hit_sparks(tile, Color("#e2e8f0"), 6)
			if m.has_method("record_chain_event"):
				m.record_chain_event("STEAM_ERUPTION", {"pos": tile, "source": "CARRIER_QUENCH"})
		elif str(ent.get("elem_state", "")) == "OIL":
			ent["elem_state"] = "FIRE"
			ent["elem_trail_ttl"] = 3.5
			m._ignite_connected_oil(tile, 12)
			if m.has_method("record_chain_event"):
				m.record_chain_event("IGNITE_OIL", {"pos": tile, "source": "OIL_CARRIER"})
		elif is_boulder and str(ent.get("elem_state", "")) != "FIRE":
			ent["elem_state"] = "FIRE"
			ent["elem_trail_ttl"] = 3.5
			if m.sfx != null:
				m.sfx.play_at("fire", ent.get("wpos", _tile_center(tile)), -10.0, 1.15)
			m._spawn_popup(tile, "FLAMING ROLLER!", Color("#fb923c"))
	elif is_oil_tile:
		if str(ent.get("elem_state", "")) == "FIRE" or str(ent.get("kick_elem", "")) == "FIRE":
			m._ignite_connected_oil(tile, 12)
			if m.has_method("record_chain_event"):
				m.record_chain_event("IGNITE_OIL", {"pos": tile, "source": "FIRE_CARRIER"})
		elif is_boulder:
			ent["elem_state"] = "OIL"
			ent["elem_trail_ttl"] = 3.0
			ent["oil_trail_charges"] = maxi(int(ent.get("oil_trail_charges", 0)), 3)
	elif is_wet_tile:
		if str(ent.get("elem_state", "")) == "FIRE" or str(ent.get("kick_elem", "")) == "FIRE":
			ent["elem_state"] = "WET"
			ent["elem_trail_ttl"] = 2.5
			ent["kick_elem"] = ""
			m._spawn_hit_sparks(tile, Color("#e2e8f0"), 6)
			if m.has_method("record_chain_event"):
				m.record_chain_event("STEAM_ERUPTION", {"pos": tile, "source": "WET_QUENCH_CARRIER"})
		else:
			ent["elem_state"] = "WET"
			ent["elem_trail_ttl"] = 3.0
		if m.is_tile_electrified_water(tile) and m.elemental != null:
			m.elemental.trigger_wet_conduction(tile, 8, {}, {}, true, false)
	else:
		if is_boulder and spd >= 45.0 and float(ent.get("elem_trail_ttl", 0.0)) > 0.0 and not m.walls.has(tile) and not m.chasms.has(tile):
			var es_b: String = str(ent.get("elem_state", ""))
			if es_b == "FIRE":
				if m.air_gases.has(tile):
					m._detonate_explosive_gas(tile, 12)
				else:
					m._set_surface(tile, "BURNING")
					m.burn_timers[tile] = 2
					m._spawn_hit_sparks(tile, Color("#fb923c"), 4)
			elif es_b == "OIL" and int(ent.get("oil_trail_charges", 0)) > 0:
				ent["oil_trail_charges"] = int(ent["oil_trail_charges"]) - 1
				m.oil_film[tile] = 34
				if m.elemental != null:
					m.elemental.sync_film_visual(tile)
		if str(ent.get("elem_state", "")) == "WET" and m.is_tile_electrified_water(tile) and m.elemental != null:
			m.elemental.trigger_wet_conduction(tile, 8, {}, {}, true, false)

func _step_kinetic_bodies(sim_dt: float) -> void:
	if sim_dt <= 0.0:
		return
	# Double-Duty Prop & Knocked-Back Monster Flume Rides (oil casks, boulders & foes swept into the Hidden Grotto!)
	var riding_ent_ids: Dictionary = {}
	for fri in range(entity_flume_rides.size() - 1, -1, -1):
		var fr: Dictionary = entity_flume_rides[fri]
		var fent: Dictionary = fr.get("ent", {})
		if fent.is_empty() or int(fent.get("hp", 0)) <= 0:
			entity_flume_rides.remove_at(fri)
			continue
		riding_ent_ids[str(fent.get("id", ""))] = true
		fr["t"] = float(fr.get("t", 0.0)) + sim_dt
		var u_ef: float = clampf(float(fr["t"]) / maxf(0.1, float(fr.get("dur", 1.1))), 0.0, 1.0)
		var esamp: Dictionary = _sample_flume_curve(fr["points"], fr["elevs"], u_ef)
		var ef_w: Vector2 = esamp["wpos"]
		var ef_y3: float = float(esamp["y3"])
		fent["wpos"] = ef_w
		fent["pos"] = _world_to_tile(ef_w)
		fent["vel"] = (esamp["dir"] as Vector2) * 230.0
		fent["platform_id"] = ""
		fent["platform_jump_active"] = true
		fent["platform_jump_y3"] = ef_y3
		fent["platform_base_y3"] = ef_y3
		fent["visual_elev_y"] = -ef_y3 * 18.0
		fr["foam_acc"] = float(fr.get("foam_acc", 0.0)) + sim_dt
		if float(fr["foam_acc"]) >= 0.18:
			fr["foam_acc"] = 0.0
			if m.diorama_3d != null and m.diorama_3d.has_method("spawn_flume_foam_burst_3d"):
				m.diorama_3d.spawn_flume_foam_burst_3d(ef_w, ef_y3)
		if u_ef >= 1.0:
			var eland: Vector2i = fr["landing"]
			var eland_w: Vector2 = _tile_center(eland)
			var eland_y3: float = _elev_to_y3(m._get_elev(eland))
			fent["pos"] = eland
			fent["wpos"] = eland_w
			fent["vel"] = Vector2.ZERO
			fent["height_z"] = 0.0
			fent["vel_z"] = 0.0
			fent["platform_jump_active"] = false
			fent["platform_base_y3"] = eland_y3
			fent["visual_elev_y"] = m._elev_y_offset(m._get_elev(eland))
			fent["last_solid_tile"] = eland
			fent["_last_solid_tile"] = eland
			fent["last_solid_wpos"] = eland_w
			fent["flume_cd"] = 2.0
			fent["pending_cliff_fall"] = false
			fent.erase("cliff_fall_from_elev")
			if m.diorama_3d != null and m.diorama_3d.has_method("spawn_flume_foam_burst_3d"):
				m.diorama_3d.spawn_flume_foam_burst_3d(eland_w, eland_y3)
			if m.sfx != null:
				m.sfx.play_at("splash", eland_w, -6.0, 1.15)
			m._spawn_popup(eland, "🌊 FLUME DELIVERY!", Color("#67e8f9"))
			entity_flume_rides.remove_at(fri)
		_sync_entity_visual(fent, sim_dt)

	var has_pw_kb: bool = (m != null and not m.player_ent.is_empty())
	var pw_kb: Vector2 = (m.player_ent.get("wpos", _tile_center(m.player_ent.get("pos", Vector2i.ZERO))) as Vector2) if has_pw_kb else Vector2.ZERO
	for ent in m.entities.duplicate():
		if int(ent.get("hp", 0)) <= 0 or ent.get("kind") == "PLAYER":
			continue
		if riding_ent_ids.has(str(ent.get("id", ""))):
			continue
		if m.living != null and m.living.is_crane_swing_active(ent):
			_sync_entity_visual(ent, sim_dt)
			continue
		if float(ent.get("flume_cd", 0.0)) > 0.0:
			ent["flume_cd"] = maxf(0.0, float(ent["flume_cd"]) - sim_dt)
		if not ent.has("wpos"):
			init_entity(ent)
		# Sweep kicked movable props (Oil Casks, Boulders) or knocked-back monsters into active Endless Waterfall Flumes!
		if not m.waterfall_flumes.is_empty() and float(ent.get("flume_cd", 0.0)) <= 0.0 and not m._is_immovable(ent):
			var ek_f: String = str(ent.get("kind", ""))
			var epk_f: String = str(ent.get("prop_kind", ""))
			var e_spd_f: float = (ent.get("vel", Vector2.ZERO) as Vector2).length()
			if (ek_f == "PROP" and epk_f in ["OIL_CASK", "BOULDER"] and e_spd_f >= 45.0) or (ek_f == "MONSTER" and (e_spd_f >= 85.0 or bool(ent.get("drop_kicked", false)))):
				var efl: Dictionary = _find_active_flume_for_tile(ent["pos"], true)
				if not efl.is_empty():
					var via_side: bool = _is_flume_side_entry(efl, ent["pos"])
					if launch_entity_down_flume(ent, efl, via_side):
						continue
		if float(ent.get("air_intercept_cd", 0.0)) > 0.0:
			ent["air_intercept_cd"] = maxf(0.0, float(ent["air_intercept_cd"]) - sim_dt)
		if float(ent.get("ward_bump_cd", 0.0)) > 0.0:
			ent["ward_bump_cd"] = maxf(0.0, float(ent["ward_bump_cd"]) - sim_dt)
		CombatFootsiesScript.step_entity_volley_rest(ent, sim_dt)
		# Chronos Stasis countdown: hold body frozen while pulsing gold & drawing stored momentum vector!
		var st_rem: float = float(ent.get("stasis_timer", 0.0))
		if st_rem > 0.0:
			var pause_st: bool = (apex != null and apex.seraphina != null and apex.seraphina.should_pause_stasis_timers())
			if not pause_st:
				st_rem -= sim_dt
				ent["stasis_timer"] = st_rem
			_sync_stasis_arrow(ent)
			if is_instance_valid(ent.get("sprite")):
				var pulse_s: float = 0.5 + 0.5 * sin(st_rem * (24.0 if st_rem < 0.7 else 10.0))
				var st_hits: int = int(ent.get("stasis_hits", 0))
				var base_c: Color = Color(1.35, 1.10, 0.35) if st_hits < 2 else Color(1.50, 0.55, 0.25)
				(ent["sprite"] as CanvasItem).modulate = Color.WHITE.lerp(base_c, 0.55 + 0.45 * pulse_s)
			if st_rem <= 0.0:
				release_stasis(ent)
			else:
				_sync_entity_visual(ent, sim_dt)
				continue

		# Tick knockdown recovery & chasm-edge teetering timers!
		var kd_rem: float = float(ent.get("knockdown_timer", 0.0))
		if kd_rem > 0.0:
			kd_rem = maxf(0.0, kd_rem - sim_dt)
			ent["knockdown_timer"] = kd_rem
		var tt_rem: float = float(ent.get("teeter_timer", 0.0))
		if tt_rem > 0.0:
			tt_rem = maxf(0.0, tt_rem - sim_dt)
			ent["teeter_timer"] = tt_rem
			if tt_rem > 0.0:
				ent["tumble_pitch"] = lerpf(float(ent.get("tumble_pitch", 0.0)), 0.46, minf(1.0, sim_dt * 12.0))
				ent["tumble_roll"] = sin(sim_time * 22.0) * 0.22
			else:
				ent["teeter_dir"] = Vector2.ZERO
				if m.wow != null:
					m.wow.on_ledge_teeter(ent, false)
				m._spawn_popup(ent["pos"], "RECOVERED!", Color("#94a3b8"))

		var vel: Vector2 = ent.get("vel", Vector2.ZERO)
		var spd: float = vel.length()
		var pk: String = str(ent.get("prop_kind", ""))
		var is_boulder: bool = (pk == "BOULDER")
		var is_cask: bool = (pk == "OIL_CASK")
		var cur_tile: Vector2i = ent["pos"]
		var hz: float = float(ent.get("height_z", 0.0))
		var vz: float = float(ent.get("vel_z", 0.0))

		# Sustained Locomotive Drive for Matador Foundry Brute Bull-Charge (600 px/s for 0.72s = ~8-9 tiles!)
		var is_slag_rooted: bool = (m.living != null and m.living.is_entity_slag_rooted(ent))
		var is_charging_brute: bool = bool(ent.get("charge_active", false))
		if is_charging_brute:
			if kd_rem > 0.0 or float(ent.get("stasis_timer", 0.0)) > 0.0 or int(ent.get("brittle_turns", 0)) > 0 or is_slag_rooted:
				ent["charge_active"] = false
				is_charging_brute = false
			else:
				var c_rem: float = float(ent.get("charge_timer", 0.0)) - sim_dt
				ent["charge_timer"] = c_rem
				var c_dir: Vector2 = (ent.get("charge_dir", Vector2.RIGHT) as Vector2)
				if c_dir.length_squared() < 0.001:
					c_dir = vel.normalized() if spd > 1.0 else Vector2.RIGHT
				else:
					c_dir = c_dir.normalized()
				if c_rem <= 0.0:
					ent["charge_active"] = false
					is_charging_brute = false
					ent["combat_phase"] = "RECOVERY"
					ent["recovery_timer"] = 1.15
					vel = c_dir * minf(spd, 140.0)
					ent["vel"] = vel
					spd = vel.length()
					m._spawn_popup(cur_tile, "😮‍💨 WINDED!", Color("#94a3b8"))
				else:
					var c_spd: float = float(ent.get("charge_speed", 600.0))
					vel = c_dir * c_spd
					ent["vel"] = vel
					spd = c_spd
					ent["kinetic_force"] = maxi(int(ent.get("kinetic_force", 6)), 6)
					ent["facing_dir"] = c_dir
					if is_instance_valid(ent.get("rig3d")):
						(ent["rig3d"] as CharacterRig3D).face_vector(c_dir)
					if hz <= 0.14 and m.sfx != null:
						var bs_ct: float = float(ent.get("_brute_step_cd", 0.0)) - sim_dt
						if bs_ct <= 0.0:
							ent["_brute_step_cd"] = 0.36
							m.sfx.play_at("step_brute", ent.get("wpos", _tile_center(cur_tile)), -7.5, 1.04)
						else:
							ent["_brute_step_cd"] = bs_ct

		# Double-Duty Moving-Platform Coupling for Props (Oil Casks, Boulders, Braziers) & Grounded Monsters on RAIL_SHUTTLE / FORGE_HOIST!
		var e_pid: String = str(ent.get("platform_id", ""))
		var e_on_plat: Dictionary = {}
		if m.obstacles_sys != null and m.obstacles_sys.has_method("get_rideable_platform_under") and (ent.get("kind") == "MONSTER" or not m._is_immovable(ent)):
			var e_w0: Vector2 = ent.get("wpos", _tile_center(cur_tile))
			var e_base_y3: float
			if e_pid != "":
				e_base_y3 = float(ent.get("platform_base_y3", _elev_to_y3(m._get_elev(cur_tile))))
			elif m.chasms.has(cur_tile):
				e_base_y3 = _elev_to_y3(m._get_elev(ent.get("last_solid_tile", cur_tile)))
			else:
				e_base_y3 = _elev_to_y3(m._get_elev(cur_tile))
			if e_pid != "" and m.obstacles_sys.has_method("get_platform_by_id"):
				var prev_pe: Dictionary = m.obstacles_sys.get_platform_by_id(e_pid)
				if not prev_pe.is_empty() and str(prev_pe.get("kind", "")) in ["SAW_TRACK", "RAIL_SHUTTLE", "FORGE_HOIST"]:
					var p_delta_e: Vector2 = prev_pe.get("plat_delta_wpos", Vector2.ZERO)
					if p_delta_e.length_squared() > 0.000001:
						var carried_e: Vector2 = e_w0 + p_delta_e
						var c_tile_e: Vector2i = _world_to_tile(carried_e)
						if not m.walls.has(c_tile_e) and not (m.doors.has(c_tile_e) and not bool(m.doors[c_tile_e].get("open", false))):
							var prev_ct_e: Vector2i = ent.get("pos", cur_tile)
							e_w0 = carried_e
							ent["wpos"] = e_w0
							cur_tile = _world_to_entity_tile(e_w0, int(ent.get("size_tiles", 1)))
							ent["pos"] = cur_tile
							if cur_tile != prev_ct_e and m.has_method("record_chain_event"):
								m.record_chain_event("CARRIER_TRANSPORT", {"kind": str(prev_pe.get("kind", "PLATFORM")), "platform_id": e_pid, "entity": ent, "pos": cur_tile})
					e_base_y3 = float(prev_pe.get("plat_base_y3", e_base_y3))
			if (e_pid != "" and vz <= 0.15) or (vz <= 0.65 and hz <= 0.68):
				var allow_step_e: bool = (hz <= 0.24)
				var cand_pe: Dictionary = m.obstacles_sys.get_rideable_platform_under(e_w0, e_base_y3, hz, vz, e_pid, allow_step_e)
				if cand_pe.is_empty() and e_pid == "" and ent.has("last_solid_tile") and (ent["last_solid_tile"] as Vector2i) != cur_tile:
					var last_e_y3: float = _elev_to_y3(m._get_elev(ent["last_solid_tile"]))
					if absf(last_e_y3 - e_base_y3) > 0.1:
						cand_pe = m.obstacles_sys.get_rideable_platform_under(e_w0, last_e_y3, hz, vz, "", allow_step_e)
				if not cand_pe.is_empty() and str(cand_pe.get("kind", "")) in ["SAW_TRACK", "RAIL_SHUTTLE", "FORGE_HOIST"]:
					e_on_plat = cand_pe
			if not e_on_plat.is_empty():
				if e_pid == "" and m.has_method("record_chain_event"):
					m.record_chain_event("CARRIER_TRANSPORT", {"kind": str(e_on_plat.get("kind", "PLATFORM")), "platform_id": str(e_on_plat["id"]), "entity": ent, "pos": cur_tile})
				ent["platform_id"] = str(e_on_plat["id"])
				ent["platform_base_y3"] = float(e_on_plat.get("plat_base_y3", e_base_y3))
				ent["platform_deck_z"] = float(e_on_plat.get("plat_deck_z", 0.0))
				ent["air_above_deck_z"] = 0.0
				ent["pending_cliff_fall"] = false
				ent.erase("cliff_fall_from_elev")
				hz = float(ent["platform_deck_z"])
				vz = 0.0
				ent["height_z"] = hz
				ent["vel_z"] = 0.0
			elif e_pid != "":
				ent["platform_id"] = ""
				ent["platform_deck_z"] = 0.0
				ent["air_above_deck_z"] = 0.0
				if hz <= 0.24 and vz <= 0.05:
					hz = 0.0
					ent["height_z"] = 0.0

		var is_airborne: bool = e_on_plat.is_empty() and (hz > 0.005 or vz > 0.05)

		if not m.chasms.has(cur_tile) and hz <= 0.04:
			ent["last_solid_tile"] = cur_tile
			ent["_last_solid_tile"] = cur_tile
			ent["last_solid_wpos"] = ent["wpos"]

		# True 3D Airborne Parabolic Integration (height_z, vel_z, tumble pitch/roll & landing!)
		if is_airborne:
			hz += vz * sim_dt
			vz -= 21.0 * sim_dt
			ent["tumble_pitch"] = clampf(float(ent.get("tumble_pitch", 0.0)) + sim_dt * (5.2 if ent.get("kind") == "MONSTER" else 6.8), -1.45, 1.45)
			ent["tumble_roll"] = float(ent.get("tumble_roll", 0.0)) + sim_dt * (4.4 if ent.get("kind") == "MONSTER" else 6.2)
			if hz <= 0.0:
				var impact_vz: float = absf(vz)
				hz = 0.0
				vz = 0.0
				ent["height_z"] = 0.0
				ent["vel_z"] = 0.0
				ent["air_combo_count"] = 0
				is_airborne = false
				if m.chasms.has(cur_tile):
					var air_land_plat: Dictionary = {}
					if m.obstacles_sys != null and m.obstacles_sys.has_method("get_rideable_platform_under"):
						var ref_ly3: float = _elev_to_y3(m._get_elev(ent.get("last_solid_tile", cur_tile)))
						var cand_alp: Dictionary = m.obstacles_sys.get_rideable_platform_under(ent["wpos"], ref_ly3, 0.16, 0.0, "", true)
						if not cand_alp.is_empty() and str(cand_alp.get("kind", "")) in ["RAIL_SHUTTLE", "FORGE_HOIST"]:
							air_land_plat = cand_alp
					if not air_land_plat.is_empty():
						ent["platform_id"] = str(air_land_plat["id"])
						ent["platform_base_y3"] = float(air_land_plat.get("plat_base_y3", 0.0))
						ent["platform_deck_z"] = float(air_land_plat.get("plat_deck_z", 0.16))
						ent["air_above_deck_z"] = 0.0
						ent["height_z"] = float(ent["platform_deck_z"])
						ent["pending_cliff_fall"] = false
						ent.erase("cliff_fall_from_elev")
						e_on_plat = air_land_plat
					else:
						ent["pending_cliff_fall"] = false
						ent.erase("cliff_fall_from_elev")
						ent["wpos"] = _tile_center(cur_tile)
						ent["pos"] = cur_tile
						ent["vel"] = Vector2.ZERO
						if tt_rem > 0.0:
							ent["teeter_timer"] = 0.0
							if m.wow != null:
								m.wow.on_ledge_teeter(ent, false)
						if m.wow != null:
							var raw_ls_a: Variant = ent.get("_last_solid_tile", ent.get("last_solid_tile", Vector2i(-1, -1)))
							var ls_a: Vector2i = (raw_ls_a as Vector2i) if (raw_ls_a is Vector2i) else Vector2i(-1, -1)
							m.wow.on_chasm_drop(ent, cur_tile, ls_a)
						m.combo.register_link("CHASM DROP")
						refund_focus(16.0)
						m._damage_entity(ent, 999, Color("#c084fc"), "💀 CHASM DROP!")
						continue
				var had_pending_fall: bool = bool(ent.get("pending_cliff_fall", false))
				var cliff_from_elev: int = int(ent.get("cliff_fall_from_elev", m._get_elev(cur_tile)))
				ent["pending_cliff_fall"] = false
				ent.erase("cliff_fall_from_elev")
				if bool(ent.get("launched_over_chasm", false)):
					ent["launched_over_chasm"] = false
					m.combo.register_link("RAVINE LOB!")
					refund_focus(14.0)
					m._spawn_popup(cur_tile, "RAVINE LOB!", Color("#38bdf8"))
					if m.is_sandbox_mode and m.sandbox != null:
						m.sandbox.record_physics_event("RAVINE_LOB", 0.0, str(ent.get("name", "Prop")))
				if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("spawn_skid_dust_3d"):
					m.diorama_3d.spawn_skid_dust_3d(ent["wpos"], 4)
				if bool(ent.get("slag_meteor_active", false)):
					_detonate_slag_meteor_impact(ent, cur_tile)
					if int(ent.get("hp", 0)) <= 0:
						continue
				var lsurf: String = str(m.surfaces.get(cur_tile, ""))
				var lwv: int = int(m.liquid_volume.get(cur_tile, 0)) if lsurf == "WET" else 0
				if is_cask and (impact_vz >= 3.0 or had_pending_fall):
					if lsurf == "WET" and lwv >= 3:
						m._spawn_water_splash(ent["wpos"] + Vector2(0.0, 12.0 + m._elev_y_offset(m._get_elev(cur_tile))), true, true)
						m.combo.register_link("WATER SPLASHDOWN")
						m._sync_cask_buoyancy(ent)
						m._quench_oil_cask_fuse(ent)
						if m.has_method("record_chain_event"):
							m.record_chain_event("GROUND_TOUCHDOWN", {"pos": cur_tile, "entity": ent, "impact_vz": impact_vz, "water_cushioned": true})
					else:
						ent["vel"] = Vector2.ZERO
						m.combo.register_link("CLIFF SHATTER" if had_pending_fall else "AERIAL CASK SHATTER")
						if m.has_method("record_chain_event"):
							m.record_chain_event("GROUND_TOUCHDOWN", {"pos": cur_tile, "entity": ent, "impact_vz": impact_vz, "shattered": true})
						m._rupture_oil_cask_at(ent, cur_tile, false)
						continue
				elif is_boulder and had_pending_fall:
					var drop_tiers_b: int = maxi(1, cliff_from_elev - m._get_elev(cur_tile))
					var cur_bvel: Vector2 = ent.get("vel", Vector2.ZERO) as Vector2
					var bdir: Vector2 = cur_bvel.normalized() if cur_bvel.length_squared() > 0.01 else Vector2.RIGHT
					vel = bdir * maxf(cur_bvel.length() + 130.0 * float(drop_tiers_b), 420.0)
					ent["vel"] = vel
					spd = vel.length()
					ent["kinetic_force"] = int(ent.get("kinetic_force", 3)) + 2
					m.combo.register_link("GRAVITY ROLL")
					if m.sfx != null:
						m.sfx.play("boom", -9.0)
					m._spawn_popup(cur_tile, "🪨 GRAVITY DROP!", Color("#fde047"))
					m._spawn_shockwave(cur_tile, 120.0, Color(0.95, 0.82, 0.58, 0.45), 0.018)
					if m.has_method("record_chain_event"):
						m.record_chain_event("GROUND_TOUCHDOWN", {"pos": cur_tile, "entity": ent, "from_elev": cliff_from_elev, "to_elev": m._get_elev(cur_tile), "impact_vz": impact_vz, "is_boulder": true})
				elif pk == "BRAZIER" and (impact_vz >= 3.0 or had_pending_fall) and not bool(ent.get("tipped", false)):
					# Airborne kicked Brazier lands on its side, spills its burning coals & extinguishes!
					ent["tipped"] = true
					ent["lit"] = false
					ent["tipped_drop_y"] = -0.22
					var bv_dir: Vector2 = vel.normalized() if vel.length_squared() > 1.0 else Vector2.RIGHT
					ent["tumble_pitch"] = bv_dir.y * 1.32
					ent["tumble_roll"] = -bv_dir.x * 1.32
					m._snuff_brazier_silent(ent)
					ent["name"] = "Tipped Brazier"
					if str(m.surfaces.get(cur_tile, "")) == "OIL":
						m._ignite_connected_oil(cur_tile, 12)
					elif str(m.surfaces.get(cur_tile, "")) != "WET":
						m._set_surface(cur_tile, "BURNING")
						m._spawn_scorch_scar(cur_tile, 0.96)
						m.combo.register_link("SPILLED COALS")
						m._spawn_popup(cur_tile, "🔥 SPILLED COALS!", Color("#fb923c"))
					if m.has_method("record_chain_event"):
						m.record_chain_event("GROUND_TOUCHDOWN", {"pos": cur_tile, "entity": ent, "impact_vz": impact_vz})
				elif ent.get("kind") == "MONSTER" and (impact_vz >= 3.5 or had_pending_fall):
					if had_pending_fall:
						var drop_h_land: int = maxi(1, cliff_from_elev - m._get_elev(cur_tile))
						var fdmg: int = 6 * drop_h_land
						ent["knockdown_timer"] = maxf(float(ent.get("knockdown_timer", 0.0)), 0.55)
						m.combo.register_link("CLIFF FALL")
						if lsurf == "WET" and lwv >= 3:
							m._spawn_water_splash(ent["wpos"] + Vector2(0.0, 12.0 + m._elev_y_offset(m._get_elev(cur_tile))), true, true)
							m.combo.register_link("WATER SPLASHDOWN")
							fdmg = maxi(2, int(fdmg / 2))
						if m.has_method("record_chain_event"):
							m.record_chain_event("GROUND_TOUCHDOWN", {"pos": cur_tile, "entity": ent, "from_elev": cliff_from_elev, "to_elev": m._get_elev(cur_tile), "impact_vz": impact_vz})
						m._damage_entity(ent, fdmg, Color("#f43f5e"), "⬇ FALL -%d!" % fdmg, true)
						if bool(ent.get("volatile_keg", false)) and int(ent.get("hp", 0)) > 0:
							ent["vel"] = Vector2.ZERO
							m._detonate_powder_bearer(ent)
							continue
						if int(ent.get("hp", 0)) <= 0:
							continue
					else:
						ent["knockdown_timer"] = maxf(float(ent.get("knockdown_timer", 0.0)), 0.42)
						if m.has_method("record_chain_event"):
							m.record_chain_event("GROUND_TOUCHDOWN", {"pos": cur_tile, "entity": ent, "impact_vz": impact_vz})
						m._damage_entity(ent, 3, Color("#fb923c"), "HARD LANDING -3!", true)
						if int(ent.get("hp", 0)) <= 0:
							continue
				vel = ent.get("vel", Vector2.ZERO)
				spd = vel.length()
			else:
				ent["height_z"] = hz
				ent["vel_z"] = vz
		else:
			# Recover upright smoothly when grounded, not teetering & not permanently tipped over!
			if tt_rem <= 0.0 and not bool(ent.get("tipped", false)):
				var tgt_pitch: float = -1.18 if kd_rem > 0.0 else 0.0
				ent["tumble_pitch"] = lerpf(float(ent.get("tumble_pitch", 0.0)), tgt_pitch, minf(1.0, sim_dt * 11.0))
				ent["tumble_roll"] = lerpf(float(ent.get("tumble_roll", 0.0)), 0.0, minf(1.0, sim_dt * 10.0))

		# Slag-encased root: suppress horizontal velocity integration while keeping gravity/landing/death intact
		if is_slag_rooted:
			vel = Vector2.ZERO
			spd = 0.0
			ent["vel"] = Vector2.ZERO
			ent["kicked_active"] = false
			ent["drop_kicked"] = false
			ent["sliding"] = false
			ent["charge_active"] = false

		# Gravity slope acceleration on ramps for Boulders & sliding bodies!
		var on_ramp: bool = m.ramps.has(cur_tile) and hz <= 0.08
		if on_ramp and not is_slag_rooted and (is_boulder or spd > 35.0):
			var rdir: Vector2 = Vector2(m.ramps[cur_tile]).normalized()
			vel += rdir * (380.0 if is_boulder else 220.0) * sim_dt
			ent["vel"] = vel
			spd = vel.length()

		if spd >= 12.0:
			ent["_needs_anti_jam"] = true
		elif not is_airborne and e_on_plat.is_empty() and bool(ent.get("_needs_anti_jam", true)):
			_nudge_rested_prop_overlaps(ent)

		if spd < 6.0 and not (on_ramp and is_boulder and not is_slag_rooted) and not is_airborne and not (bool(ent.get("in_flood_current", false)) and not is_slag_rooted):
			if spd > 0.0:
				ent["vel"] = Vector2.ZERO
				ent["kicked_active"] = false
				ent["drop_kicked"] = false
				ent["stasis_launched"] = false
				ent["slid_ice"] = false
				ent["is_rolling"] = false
				ent["launch_source"] = ""
				ent["kick_elem"] = ""
			elif bool(ent.get("is_rolling", false)):
				ent["is_rolling"] = false
			_sync_entity_visual(ent, sim_dt)
			continue

		var rad: float = float(ent.get("radius", 14.0))
		var sz_k: int = int(ent.get("size_tiles", 1))
		var sub_steps: int = clampi(int(ceil((vel * sim_dt).length() / KINETIC_MAX_SUBSTEP_PX)), 1, KINETIC_MAX_SUBSTEPS)
		var sub_dt: float = sim_dt / float(sub_steps)
		var sub_destroyed: bool = false
		var sub_teetered: bool = false

		for _sub_i in range(sub_steps):
			var wpos: Vector2 = ent["wpos"]
			cur_tile = ent["pos"]
			vel = ent.get("vel", Vector2.ZERO)
			spd = vel.length()
			hz = float(ent.get("height_z", 0.0))
			if spd < 1.0 and not is_airborne:
				break
			# Grapple Slingshot Whip: if player sidestepped/dashed off the pull line as target passes shoulder, boost +22% past!
			var gw_rem: float = float(ent.get("grapple_whip_timer", 0.0))
			if gw_rem > 0.0:
				gw_rem = maxf(0.0, gw_rem - sub_dt)
				ent["grapple_whip_timer"] = gw_rem
				if not bool(ent.get("grapple_whip_done", false)) and spd >= 65.0 and not m.player_ent.is_empty():
					var g_orig: Vector2 = ent.get("grapple_origin_w", Vector2.ZERO)
					var cur_pw: Vector2 = m.player_ent.get("wpos", g_orig)
					if g_orig != Vector2.ZERO and wpos.distance_to(g_orig) <= 66.0 and cur_pw.distance_to(g_orig) >= 24.0:
						ent["grapple_whip_done"] = true
						ent["grapple_whip_timer"] = 0.0
						vel = vel.normalized() * maxf(spd * 1.22, 480.0)
						ent["vel"] = vel
						spd = vel.length()
						m.combo.register_link("SLINGSHOT WHIP!")
						refund_focus(16.0)
						m.sfx.play_at("wind", wpos, -5.0, 1.35, true)
						m._spawn_hit_sparks(ent["pos"], Color("#38bdf8"), 12)
						m._spawn_popup(ent["pos"], "SLINGSHOT WHIP!", Color("#38bdf8"))
						if m.is_sandbox_mode and m.sandbox != null:
							m.sandbox.record_physics_event("SLINGSHOT_WHIP", spd, str(ent.get("name", "Target")))

			var cur_elev: int = m._get_elev(cur_tile)
			var air_ref_elev: int = cur_elev
			if m.chasms.has(cur_tile) and (hz > 0.14 or bool(ent.get("launched_over_chasm", false))):
				var ls_t_k: Vector2i = ent.get("last_solid_tile", cur_tile)
				if not m.chasms.has(ls_t_k):
					air_ref_elev = maxi(cur_elev, m._get_elev(ls_t_k))
				if bool(ent.get("pending_cliff_fall", false)):
					air_ref_elev = maxi(air_ref_elev, int(ent.get("cliff_fall_from_elev", air_ref_elev)))
			var next_w: Vector2 = wpos + vel * sub_dt
			var next_tile: Vector2i = _world_to_entity_tile(next_w, sz_k)
			var center_tile: Vector2i = _world_to_tile(next_w)
			var cur_force: int = int(ent.get("kinetic_force", 3)) + (1 if spd >= 360.0 else 0) + (1 if is_boulder else 0)

			# 1) Check Wall / Closed Door / Uphill Cliff impact BEFORE Chasm Check!
			var eff_cur_elev: int = int(round(float(e_on_plat.get("plat_base_y3", _elev_to_y3(cur_elev))) / 1.15)) if not e_on_plat.is_empty() else air_ref_elev
			var hit_wall_p: Vector2i = _find_blocking_tile(wpos, next_w, rad, eff_cur_elev)
			if hit_wall_p != Vector2i(-1, -1):
				_handle_kinetic_obstacle_impact(ent, hit_wall_p, vel, cur_force, is_boulder, is_cask)
				if int(ent.get("hp", 0)) <= 0 or not m.entities.has(ent):
					sub_destroyed = true
					break
				vel = ent.get("vel", Vector2.ZERO)
				spd = vel.length()
				ent["pos"] = _world_to_entity_tile(ent["wpos"], sz_k)
			elif m.chasms.has(center_tile):
				# 2) Check Chasm Overflight vs. Moving-Platform Support vs. Heavy Ledge-Teetering vs. Chasm Drop!
				var ref_y3_k: float = float(e_on_plat.get("plat_base_y3", _elev_to_y3(cur_elev))) if not e_on_plat.is_empty() else _elev_to_y3(cur_elev)
				var plat_support_next: bool = (m.obstacles_sys != null and m.obstacles_sys.has_method("is_point_on_rideable_platform") and m.obstacles_sys.is_point_on_rideable_platform(next_w, ref_y3_k, false))
				if not plat_support_next and not e_on_plat.is_empty():
					ent["platform_id"] = ""
					ent["platform_deck_z"] = 0.0
					ent["air_above_deck_z"] = 0.0
					e_on_plat = {}
				if plat_support_next:
					ent["wpos"] = next_w
					ent["pos"] = next_tile
				elif hz > 0.14:
					ent["launched_over_chasm"] = true
					ent["wpos"] = next_w
					ent["pos"] = next_tile
				else:
					var is_heavy_m: bool = (ent.get("kind") == "MONSTER" and get_entity_mass(ent) >= 1.8)
					var prev_solid_t: Vector2i = ent.get("last_solid_tile", cur_tile)
					var bypass_teeter: bool = (
						is_charging_brute or
						bool(ent.get("drop_kicked", false)) or
						bool(ent.get("stasis_launched", false)) or
						int(ent.get("brittle_turns", 0)) > 0 or
						kd_rem > 0.0 or
						tt_rem > 0.0 or
						str(ent.get("launch_source", "")) in ["BOULDER", "BLAST", "GALE"] or
						str(m.surfaces.get(prev_solid_t, "")) == "ICE"
					)
					if is_heavy_m and not bypass_teeter:
						var safe_t: Vector2i = prev_solid_t if not m.chasms.has(prev_solid_t) else cur_tile
						var safe_w: Vector2 = ent.get("last_solid_wpos", _tile_center(safe_t))
						if m.chasms.has(_world_to_tile(safe_w)):
							safe_w = _tile_center(safe_t)
						ent["wpos"] = safe_w
						ent["pos"] = safe_t
						ent["vel"] = Vector2.ZERO
						ent["kicked_active"] = false
						ent["teeter_timer"] = 1.6
						ent["teeter_dir"] = vel.normalized() if spd > 0.01 else Vector2.RIGHT
						m.combo.register_link("LEDGE TEETER")
						var wow_teeter_active: bool = (m.wow != null and m.wow.is_active_foundry())
						if m.sfx != null and not wow_teeter_active:
							m.sfx.play_at("ledge_teeter", safe_w, -5.5, 1.0, true)
						if m.wow != null:
							m.wow.on_ledge_teeter(ent, true)
						m._spawn_popup(safe_t, "TEETERING! (STRIKE AGAIN)", Color("#f59e0b"))
						if m.is_sandbox_mode and m.sandbox != null:
							m.sandbox.record_physics_event("LEDGE_TEETER", 0.0, str(ent.get("name", "Heavy")))
						sub_teetered = true
						break
					ent["pending_cliff_fall"] = false
					ent.erase("cliff_fall_from_elev")
					ent["wpos"] = _tile_center(center_tile)
					ent["pos"] = center_tile
					ent["vel"] = Vector2.ZERO
					if tt_rem > 0.0:
						ent["teeter_timer"] = 0.0
						if m.wow != null:
							m.wow.on_ledge_teeter(ent, false)
					if m.wow != null:
						var raw_ls_c: Variant = ent.get("_last_solid_tile", ent.get("last_solid_tile", prev_solid_t))
						var ls_c: Vector2i = (raw_ls_c as Vector2i) if (raw_ls_c is Vector2i) else prev_solid_t
						m.wow.on_chasm_drop(ent, center_tile, ls_c)
					if is_charging_brute:
						ent["charge_active"] = false
						is_charging_brute = false
						m.combo.register_link("BULL-DROP!")
						refund_focus(16.0)
						_propagate_tether_chasm_drop(ent, center_tile)
						if m.is_sandbox_mode and m.sandbox != null:
							m.sandbox.record_physics_event("CHASM_DROP", 0.0, "Bull-Drop")
						m._damage_entity(ent, 999, Color("#fb923c"), "🐂 BULL-DROP!")
					else:
						m.combo.register_link("CHASM DROP")
						refund_focus(16.0)
						_propagate_tether_chasm_drop(ent, center_tile)
						if m.is_sandbox_mode and m.sandbox != null:
							m.sandbox.record_physics_event("CHASM_DROP", 0.0, str(ent.get("name", "Target")))
						m._damage_entity(ent, 999, Color("#c084fc"), "💀 CHASM DROP!")
					sub_destroyed = true
					break
			else:
				ent["wpos"] = next_w
				ent["pos"] = next_tile
				if (spd >= 110.0 or is_charging_brute or (is_boulder and spd >= 45.0)) and hz <= 0.24 and m.obstacles_sys != null and m.obstacles_sys.has_method("find_obstacle_at_or_near") and m.obstacles_sys.has_method("actuate_by_kinetic_impact"):
					var floor_ob: Dictionary = m.obstacles_sys.find_obstacle_at_or_near(center_tile, next_w)
					if not floor_ob.is_empty() and str(floor_ob.get("id", "")) != str(ent.get("platform_id", "")):
						var move_dir_fl: Vector2 = vel.normalized() if spd > 0.01 else Vector2.RIGHT
						m.obstacles_sys.actuate_by_kinetic_impact(floor_ob, move_dir_fl, spd, ent)
				if _passby_heavy_cd <= 0.0 and has_pw_kb and spd > 260.0 and (is_boulder or ent.get("kind") == "MONSTER") and m.sfx != null:
					var prev_dot_k: float = vel.dot(pw_kb - wpos)
					if prev_dot_k > 0.0 and vel.dot(pw_kb - next_w) <= 0.0:
						var closest_wk: Vector2 = wpos + vel * (prev_dot_k / (spd * spd))
						var d2_k: float = pw_kb.distance_squared_to(closest_wk)
						var direct_gore_k: bool = (is_charging_brute and d2_k <= (rad + 15.0) * (rad + 15.0) and float(m.player_ent.get("height_z", 0.0)) <= 0.60)
						if d2_k <= 95.0 * 95.0 and not direct_gore_k:
							_passby_heavy_cd = 0.28
							m.sfx.play_cue("passby_heavy", closest_wk, {"spatial": true, "elev_delta": _elev_delta_from_player(next_tile)})
				# Elevation drop check (High -> Low) — defers fall damage & aerial cask shatter until ground touchdown!
				var next_elev: int = m._get_elev(next_tile)
				if e_on_plat.is_empty() and next_elev < air_ref_elev and not m.ramps.has(next_tile) and not m.chasms.has(next_tile):
					var drop_h: int = air_ref_elev - next_elev
					ent["elev_jump_vz"] = 135.0
					ent["height_z"] = float(ent.get("height_z", 0.0)) + float(drop_h) * 1.15
					ent["vel_z"] = maxf(float(ent.get("vel_z", 0.0)), 1.6)
					hz = float(ent["height_z"])
					vz = float(ent["vel_z"])
					is_airborne = true
					if not bool(ent.get("pending_cliff_fall", false)):
						ent["cliff_fall_from_elev"] = air_ref_elev
					else:
						ent["cliff_fall_from_elev"] = maxi(int(ent.get("cliff_fall_from_elev", air_ref_elev)), air_ref_elev)
					ent["pending_cliff_fall"] = true

				if next_tile != cur_tile:
					if hz <= 0.14 and not m.chasms.has(next_tile):
						ent["last_solid_tile"] = next_tile
						ent["_last_solid_tile"] = next_tile
						ent["last_solid_wpos"] = next_w
					if m.wow != null and (hz <= 0.14 or (ent.get("kind") == "MONSTER" and bool(ent.get("kicked_active", false)))):
						var sl_dir: Vector2i = next_tile - cur_tile
						if sl_dir == Vector2i.ZERO and spd > 0.1:
							sl_dir = Vector2i(signi(int(round(vel.x))), signi(int(round(vel.y))))
						m.wow.on_entity_sliding(ent, next_tile, sl_dir)
						if int(ent.get("hp", 0)) <= 0 or not m.entities.has(ent):
							sub_destroyed = true
							break

				# Trigger Pressure Plates, Heavy Wooden Bridge Collapse, Burning Cask & Surface Carry on grounded tile entry
				if next_tile != cur_tile and hz <= 0.14:
					if m.living != null and m.living.is_active_foundry() and str(ent.get("kind", "")) != "PROP" and str(ent.get("platform_id", "")) == "":
						m.living.on_entity_step_tile(ent, cur_tile, next_tile)
					if m.wooden_bridges.has(next_tile) and ((is_boulder and spd >= 95.0) or ((bool(ent.get("heavy_mass", false)) or is_charging_brute) and spd >= 180.0)):
						if m.living != null and m.living.has_managed_bridge_tile(next_tile):
							m.living.on_boulder_or_heavy_hit_tile(next_tile)
						else:
							m.arch.damage_or_collapse_bridge(next_tile, "HEAVY_ROLL", true)
						if int(ent.get("hp", 0)) <= 0 or not m.entities.has(ent):
							sub_destroyed = true
							break
						if is_charging_brute and m.chasms.has(next_tile):
							ent["charge_active"] = false
							is_charging_brute = false
							ent["vel"] = Vector2.ZERO
							m.combo.register_link("BULL-DROP!")
							refund_focus(16.0)
							if m.wow != null:
								var raw_ls_b: Variant = ent.get("_last_solid_tile", ent.get("last_solid_tile", cur_tile))
								var ls_b: Vector2i = (raw_ls_b as Vector2i) if (raw_ls_b is Vector2i) else cur_tile
								m.wow.on_chasm_drop(ent, next_tile, ls_b)
							m._damage_entity(ent, 999, Color("#fb923c"), "🐂 BULL-DROP!")
							sub_destroyed = true
							break
					if m.traps.has(next_tile) and not bool(m.traps[next_tile].get("disarmed", false)):
						m.arch.check_trap_trigger(next_tile, ent)
					# Blazing Comet trail (Fire-boot Drop-Kick ignites Oil & Gas along its flight path!)
					var k_el: String = str(ent.get("kick_elem", ""))
					if k_el == "FIRE":
						if m.air_gases.has(next_tile):
							m._detonate_explosive_gas(next_tile, 12)
						else:
							var s_fl: String = str(m.surfaces.get(next_tile, ""))
							if s_fl == "OIL" or m.oil_slick.has(next_tile) or m.oil_film.has(next_tile):
								m._ignite_connected_oil(next_tile, 12)
					_apply_kinetic_surface_carry(ent, next_tile, is_boulder, spd)
					if int(ent.get("hp", 0)) <= 0 or not m.entities.has(ent):
						sub_destroyed = true
						break
					if is_cask:
						var sf_c: String = str(m.surfaces.get(next_tile, ""))
						if sf_c == "BURNING":
							ent["vel"] = Vector2.ZERO
							m._detonate_oil_cask(ent, 1, 14)
							sub_destroyed = true
							break
						elif sf_c == "WET":
							m._sync_cask_buoyancy(ent)
							m._quench_oil_cask_fuse(ent)

			# Direct Player Gore Impact during active Foundry Brute Bull-Charge (swept segment check!)
			if is_charging_brute and bool(ent.get("charge_active", false)) and not bool(ent.get("charge_hit_player", false)) and not m.player_ent.is_empty() and int(m.player_ent.get("hp", 0)) > 0:
				var pw_g: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
				var ew_g: Vector2 = ent["wpos"]
				var seg_closest_g: Vector2 = Geometry2D.get_closest_point_to_segment(pw_g, wpos, ew_g)
				var p_hz_g: float = float(m.player_ent.get("height_z", 0.0))
				var elev_diff_g: int = absi(m._get_elev(ent["pos"]) - m._get_elev(m.player_ent["pos"]))
				if seg_closest_g.distance_to(pw_g) <= rad + 15.0 and elev_diff_g <= 1 and p_hz_g <= 0.60:
					if is_player_invulnerable():
						if not trigger_phantom_graze(ew_g):
							m._spawn_popup(m.player_ent["pos"], "⚡ DODGED!", Color("#38bdf8"))
					else:
						var c_dir_g: Vector2 = (ent.get("charge_dir", vel.normalized() if vel.length_squared() > 0.01 else Vector2.RIGHT) as Vector2).normalized()
						ent["charge_hit_player"] = true
						ent["charge_active"] = false
						is_charging_brute = false
						ent["vel"] = c_dir_g * 110.0
						ent["combat_phase"] = "RECOVERY"
						ent["recovery_timer"] = 0.65
						var hg_cg: Dictionary = get_high_ground_modifiers(m._get_elev(ent["pos"]), m._get_elev(m.player_ent["pos"]))
						var pf_cg: Dictionary = get_footing_modifiers(m.player_ent)
						var base_cdmg: float = 16.0 if m.depth == 1 else 18.0
						var cdmg: int = maxi(1, int(round(base_cdmg * float(hg_cg["dmg_mult"]) * float(pf_cg["dmg_taken_mult"]))))
						if int(hg_cg["tiers"]) >= 1:
							m._spawn_popup(m.player_ent["pos"], str(hg_cg["label"]), Color("#fde047"))
						if float(pf_cg["dmg_taken_mult"]) > 1.01:
							m._spawn_popup(m.player_ent["pos"], "NO TRACTION!" if str(pf_cg["surf"]) == "ICE" else "OFF-BALANCE!", pf_cg["hud_col"])
						_resolve_player_incoming_hit(ent, cdmg, "BRUTE_CHARGE", c_dir_g, Color("#ef4444"), "🐂 GORE CHARGE -%d!", 520.0 * float(pf_cg["kb_taken_mult"]), false, false, {})
						m.trigger_hitstop(0.055)
						m.shake_strength = maxf(m.shake_strength, 7.0)
						if m.sfx != null:
							m.sfx.play_at("boom", pw_g, -4.5, 0.82)
						if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("add_camera_punch_3d"):
							m.diorama_3d.add_camera_punch_3d(c_dir_g, 0.55)

			# Entity-to-Entity Collisions (Billiards, Prism 90° Bounce, Cask+Brazier Blast, Boulder Crush!)
			var ent_still_alive: bool = _check_kinetic_entity_collisions(ent, cur_force, is_boulder, is_cask)
			if not ent_still_alive:
				sub_destroyed = true
				break
			ent["pos"] = _world_to_entity_tile(ent["wpos"], sz_k)

		if sub_destroyed:
			continue
		if sub_teetered:
			_sync_entity_visual(ent, sim_dt)
			continue

		if float(ent.get("elem_trail_ttl", 0.0)) > 0.0:
			var rem_et: float = maxf(0.0, float(ent.get("elem_trail_ttl", 0.0)) - sim_dt)
			ent["elem_trail_ttl"] = rem_et
			if rem_et <= 0.0:
				ent["elem_state"] = ""

		# Surface-dependent continuous friction (light aerodynamic drag airborne, low hydro-drift in floods & oil!)
		vel = ent.get("vel", Vector2.ZERO)
		var surf_now: String = str(m.surfaces.get(ent["pos"], ""))
		var in_flood_now: bool = bool(ent.get("in_flood_current", false))
		var drag: float = 5.4
		if hz > 0.14:
			drag = 0.45
		elif is_charging_brute:
			drag = 0.45
		elif float(ent.get("grapple_whip_timer", 0.0)) > 0.0:
			drag = 1.85
		elif in_flood_now:
			drag = 1.65
		elif surf_now == "ICE":
			drag = 0.42
			if vel.length() >= 55.0:
				ent["slid_ice"] = true
		elif surf_now == "OIL":
			drag = 1.15
		elif is_boulder:
			drag = 1.65 if surf_now != "WET" else 3.8
		elif is_cask:
			drag = 3.2
		elif surf_now == "WET":
			drag = 8.4
		vel = vel * exp(-drag * sim_dt)
		if vel.length() < 12.0 and not (m.ramps.has(ent["pos"]) and is_boulder) and hz <= 0.04 and not in_flood_now:
			vel = Vector2.ZERO
			ent["kicked_active"] = false
			ent["drop_kicked"] = false
			ent["stasis_launched"] = false
			ent["slid_ice"] = false
			ent["launch_source"] = ""
			ent["kick_elem"] = ""
		ent["vel"] = vel
		ent["is_rolling"] = (is_boulder and vel.length() >= 45.0)

		# Floor skid dust puffs during high-speed skids or knockdown tumbles!
		if hz <= 0.04 and not m.chasms.has(ent["pos"]) and (vel.length() >= 175.0 or (kd_rem > 0.0 and vel.length() >= 65.0)):
			var sda: float = float(ent.get("skid_dust_accum", 0.0)) + sim_dt
			if sda >= 0.065:
				sda = 0.0
				if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("spawn_skid_dust_3d"):
					m.diorama_3d.spawn_skid_dust_3d(ent["wpos"], 1)
				else:
					m._spawn_footstep_dust(ent["wpos"] + Vector2(0.0, 10.0 + float(ent.get("visual_elev_y", 0.0))))
			ent["skid_dust_accum"] = sda

		# Continuous 3D Boulder rotation!
		if is_boulder and is_instance_valid(ent.get("prop_rig3d")):
			ent["prop_rig3d"].set_continuous_roll(vel)

		_sync_entity_visual(ent, sim_dt)

func _find_blocking_tile(from_w: Vector2, to_w: Vector2, rad: float, src_elev: int) -> Vector2i:
	var src_tile: Vector2i = _world_to_tile(from_w)
	var rad_sq: float = rad * rad
	var move_v: Vector2 = to_w - from_w
	var min_x: int = floori((minf(from_w.x, to_w.x) - rad) / TILE_SIZE)
	var max_x: int = floori((maxf(from_w.x, to_w.x) + rad) / TILE_SIZE)
	var min_y: int = floori((minf(from_w.y, to_w.y) - rad) / TILE_SIZE)
	var max_y: int = floori((maxf(from_w.y, to_w.y) + rad) / TILE_SIZE)
	for ty in range(min_y, max_y + 1):
		for tx in range(min_x, max_x + 1):
			var tp := Vector2i(tx, ty)
			if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
				return tp
			var rx0: float = float(tp.x) * TILE_SIZE
			var ry0: float = float(tp.y) * TILE_SIZE
			var rx1: float = rx0 + TILE_SIZE
			var ry1: float = ry0 + TILE_SIZE
			var d2_to: float = _dist_sq_point_to_tile(to_w, tp)
			var swept_hit: bool = (d2_to < rad_sq)
			if not swept_hit and move_v.length_squared() > 0.0001:
				var rx0_s: float = rx0 - rad
				var rx1_s: float = rx1 + rad
				var ry0_s: float = ry0 - rad
				var ry1_s: float = ry1 + rad
				var tmin_s: float = 0.0
				var tmax_s: float = 1.0
				var box_ok: bool = true
				if absf(move_v.x) < 0.00001:
					if from_w.x < rx0_s or from_w.x > rx1_s:
						box_ok = false
				else:
					var tx1: float = (rx0_s - from_w.x) / move_v.x
					var tx2: float = (rx1_s - from_w.x) / move_v.x
					tmin_s = maxf(tmin_s, minf(tx1, tx2))
					tmax_s = minf(tmax_s, maxf(tx1, tx2))
				if box_ok:
					if absf(move_v.y) < 0.00001:
						if from_w.y < ry0_s or from_w.y > ry1_s:
							box_ok = false
					else:
						var ty1: float = (ry0_s - from_w.y) / move_v.y
						var ty2: float = (ry1_s - from_w.y) / move_v.y
						tmin_s = maxf(tmin_s, minf(ty1, ty2))
						tmax_s = minf(tmax_s, maxf(ty1, ty2))
				if box_ok and tmin_s <= tmax_s:
					var mid_t: float = clampf(0.5 * (tmin_s + tmax_s), 0.0, 1.0)
					if _dist_sq_point_to_tile(from_w + move_v * mid_t, tp) < rad_sq:
						swept_hit = true
			if not swept_hit:
				continue
			var blocked: bool = false
			if m.walls.has(tp):
				blocked = true
			elif m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
				blocked = true
			elif m.obstacles_sys != null and m.obstacles_sys.is_tile_blocked_by_obstacle(tp):
				blocked = true
			elif tp != src_tile and m._get_elev(tp) > src_elev:
				if not m.ramps.has(src_tile) and not m.ramps.has(tp):
					blocked = true
			if blocked:
				# Never slam into a cliff/wall behind a body: only skip when outside the tile and moving away (or parallel without closing).
				var d2_from: float = _dist_sq_point_to_tile(from_w, tp)
				var cx_f: float = clampf(from_w.x, rx0, rx1)
				var cy_f: float = clampf(from_w.y, ry0, ry1)
				var out_diff: Vector2 = from_w - Vector2(cx_f, cy_f)
				if out_diff.length_squared() > 0.0001 and move_v.length_squared() > 0.0001:
					var face_out_n: Vector2 = out_diff.normalized()
					var vn: float = move_v.dot(face_out_n)
					if vn > 0.0001:
						continue
					if absf(vn) <= 0.0001 and d2_to >= d2_from - 0.01:
						continue
				elif d2_to >= d2_from - 0.01:
					continue
				return tp
	return Vector2i(-1, -1)

func _compute_wall_normal(from_w: Vector2, hit_p: Vector2i, vel: Vector2) -> Vector2:
	var rx0: float = float(hit_p.x) * TILE_SIZE
	var ry0: float = float(hit_p.y) * TILE_SIZE
	var cx: float = clampf(from_w.x, rx0, rx0 + TILE_SIZE)
	var cy: float = clampf(from_w.y, ry0, ry0 + TILE_SIZE)
	var diff: Vector2 = from_w - Vector2(cx, cy)
	var n := Vector2.ZERO
	if diff.length_squared() > 0.01:
		if absf(diff.x) > absf(diff.y) * 1.15:
			n = Vector2(signf(diff.x), 0.0)
		elif absf(diff.y) > absf(diff.x) * 1.15:
			n = Vector2(0.0, signf(diff.y))
		else:
			# Corner graze: pick continuous wall face normal when neighboring tile is also solid!
			var sx: int = int(signf(diff.x))
			var sy: int = int(signf(diff.y))
			var vert_wall: bool = m.walls.has(hit_p + Vector2i(0, 1)) or m.walls.has(hit_p + Vector2i(0, -1))
			var horiz_wall: bool = m.walls.has(hit_p + Vector2i(1, 0)) or m.walls.has(hit_p + Vector2i(-1, 0))
			if vert_wall and not horiz_wall and sx != 0:
				n = Vector2(float(sx), 0.0)
			elif horiz_wall and not vert_wall and sy != 0:
				n = Vector2(0.0, float(sy))
			else:
				n = diff.normalized()
	if n.length_squared() < 0.01 or (vel.length_squared() > 0.01 and n.dot(vel) >= 0.0):
		if absf(vel.x) >= absf(vel.y):
			n = Vector2(-signf(vel.x) if absf(vel.x) > 0.001 else -1.0, 0.0)
		else:
			n = Vector2(0.0, -signf(vel.y) if absf(vel.y) > 0.001 else -1.0)
	return n.normalized()

func _is_pin_surface_at(tp: Vector2i, ref_elev: int) -> Dictionary:
	if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
		return {"pinned": true, "anvil": false}
	if m.walls.has(tp):
		return {"pinned": true, "anvil": false}
	if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
		return {"pinned": true, "anvil": false}
	if m._get_elev(tp) > ref_elev and not m.ramps.has(tp):
		return {"pinned": true, "anvil": false}
	var be: Dictionary = m._get_entity_at(tp)
	if not be.is_empty():
		var bpk: String = str(be.get("prop_kind", ""))
		if bpk == "FORGE_ANVIL":
			return {"pinned": true, "anvil": true}
		if bpk in ["CRUMBLING_PILLAR", "SHRINE", "ARC_PYLON"]:
			return {"pinned": true, "anvil": false}
	return {"pinned": false, "anvil": false}

func _handle_kinetic_obstacle_impact(ent: Dictionary, hit_p: Vector2i, vel: Vector2, cur_force: int, is_boulder: bool, is_cask: bool) -> void:
	var spd: float = vel.length()
	var ep: Vector2i = ent["pos"]
	var ew: Vector2 = ent.get("wpos", _tile_center(ep))
	var wall_n: Vector2 = _compute_wall_normal(ew, hit_p, vel)
	var surf_ep: String = str(m.surfaces.get(ep, ""))
	var wow_slam_dir := Vector2i(signi(int(round(vel.x))), signi(int(round(vel.y))))
	if wow_slam_dir == Vector2i.ZERO:
		wow_slam_dir = hit_p - ep
	var wow_wall_called: bool = false

	if bool(ent.get("slag_meteor_active", false)):
		_detonate_slag_meteor_impact(ent, ep)
		if int(ent.get("hp", 0)) <= 0:
			return

	# Matador Foundry Brute Bull-Charge Impact: Breaches CRACKED_WALLs; slams into solid walls/cliffs/doors for 1.6s Stun + 5s Armor Crack!
	if bool(ent.get("charge_active", false)):
		if m.walls.has(hit_p) and str(m.walls.get(hit_p, "SOLID_STONE")) == "CRACKED_WALL":
			m.combo.register_link("BULL WALL BREACH!")
			m._breach_cracked_wall(hit_p)
			refund_focus(15.0)
			m.shake_strength = maxf(m.shake_strength, 6.5)
			m._spawn_hit_sparks(hit_p, Color("#fb923c"), 18)
			m._spawn_popup(hit_p, "🐂 WALL BREACH!", Color("#fb923c"))
			_emit_combat_callout_fx(ew, "WALL_SLAM", -wall_n, 1)
			if m.has_method("record_chain_event"):
				m.record_chain_event("WALL_OR_OBSTACLE_HIT", {"pos": hit_p, "entity": ent, "speed": spd, "is_wall": true, "is_charge": true, "breached": true})
			var slow_v_c: Vector2 = vel * 0.70
			ent["vel"] = slow_v_c
			ent["charge_speed"] = maxf(240.0, slow_v_c.length())
			return
		if m.wall_hazards.has(hit_p) and not bool(m.wall_hazards[hit_p].get("ruptured", false)):
			m._rupture_wall_hazard(hit_p)
			trigger_fluid_micro_wake(hit_p)
			refund_focus(12.0)
			if m.has_method("record_chain_event"):
				m.record_chain_event("OBSTACLE_ACTUATED", {"kind": "WALL_HAZARD", "pos": hit_p, "entity": ent, "is_charge": true})
		if m.obstacles_sys != null and m.obstacles_sys.has_method("find_obstacle_at_or_near"):
			var ob_bc: Dictionary = m.obstacles_sys.find_obstacle_at_or_near(hit_p, ew)
			if not ob_bc.is_empty() and m.obstacles_sys.has_method("actuate_by_kinetic_impact"):
				m.obstacles_sys.actuate_by_kinetic_impact(ob_bc, vel.normalized(), spd, ent)
		ent["charge_active"] = false
		ent["charge_timer"] = 0.0
		ent["vel"] = Vector2.ZERO
		ent["knockdown_timer"] = maxf(float(ent.get("knockdown_timer", 0.0)), 1.60)
		ent["recovery_timer"] = maxf(float(ent.get("recovery_timer", 0.0)), 1.60)
		ent["combat_phase"] = "RECOVERY"
		ent["armor_crack_timer"] = maxf(float(ent.get("armor_crack_timer", 0.0)), 5.0)
		m.combo.register_link("MATADOR WALL CRASH!")
		refund_focus(16.0)
		m.shake_strength = maxf(m.shake_strength, 7.2)
		m.trigger_hitstop(0.050)
		if m.sfx != null:
			m.sfx.play_at("boom", ew, -4.5, 0.78)
		m._spawn_hit_sparks(hit_p, Color("#fde047"), 20)
		_emit_combat_callout_fx(ew, "WALL_SLAM", -wall_n, 1)
		if m.diorama_3d != null and m.diorama_3d.active:
			m.diorama_3d.spawn_debris_3d(hit_p, "STONE", 10, wall_n)
			if m.diorama_3d.has_method("add_camera_punch_3d"):
				m.diorama_3d.add_camera_punch_3d(-wall_n, 0.48)
		m._spawn_popup(ep, "💫 WALL CRASH STUN!", Color("#fde047"))
		_add_inertia_burst(30.0, 0.75)
		if m.wow != null and m.walls.has(hit_p):
			m.wow.on_wall_slam(ent, hit_p, wow_slam_dir, true)
		if m.has_method("record_chain_event"):
			m.record_chain_event("WALL_OR_OBSTACLE_HIT", {"pos": hit_p, "entity": ent, "speed": spd, "is_wall": m.walls.has(hit_p), "is_charge": true})
		return

	# Clockwork Obstacle Actuation on high-force impact (Valves, Winches, Bellows, Slag Sluices, Gates, Hoists, Coils)
	if m.obstacles_sys != null and m.obstacles_sys.has_method("find_obstacle_at_or_near"):
		var hit_ob_k: Dictionary = m.obstacles_sys.find_obstacle_at_or_near(hit_p, ew)
		if hit_ob_k.is_empty():
			hit_ob_k = m.obstacles_sys.find_obstacle_at_or_near(ep, ew)
		if not hit_ob_k.is_empty() and m.obstacles_sys.has_method("actuate_by_kinetic_impact"):
			if m.obstacles_sys.actuate_by_kinetic_impact(hit_ob_k, vel.normalized(), spd, ent):
				var hit_ok: String = str(hit_ob_k.get("kind", ""))
				if hit_ok in ["WINCH_GATE", "DRAWBRIDGE", "SEAL_LOCK"] and bool(hit_ob_k.get("is_open", false)):
					return

	# Closed Door Impact
	if m.doors.has(hit_p) and not bool(m.doors[hit_p].get("open", false)):
		var is_barred: bool = bool(m.doors[hit_p].get("barred", false))
		var is_wood: bool = (str(m.doors[hit_p].get("material", "WOOD")) == "WOOD")
		var door_actuated: bool = false
		if (str(ent.get("prop_kind", "")) == "BRAZIER" or str(ent.get("elem_state", "")) == "FIRE" or str(ent.get("kick_elem", "")) == "FIRE") and is_wood:
			m._set_surface(hit_p, "BURNING")
			m.burn_fuel_timers[hit_p] = 2
			m.combo.register_link("WOOD DOOR LIT")
		elif not is_barred:
			m._toggle_door(hit_p, true)
			m.combo.register_link("DOOR CRASH")
			door_actuated = true
		elif is_wood and is_boulder and cur_force >= 4:
			m.doors[hit_p]["barred"] = false
			m._toggle_door(hit_p, true)
			m.combo.register_link("BARRICADE SMASH")
			door_actuated = true
		elif m.destruct != null and spd >= 120.0:
			var d_imp_dmg: int = (14 if is_boulder else 6) + cur_force * 2
			m.destruct.damage_door_at(hit_p, d_imp_dmg, "HEAVY_KINETIC" if (is_boulder and spd >= 240.0) else "KINETIC", Vector2i(signi(int(round(vel.x))), signi(int(round(vel.y)))))
		if not is_wood:
			_emit_combat_callout_fx(ew, "CLANG", -wall_n, 1)
		if m.has_method("record_chain_event"):
			m.record_chain_event("WALL_OR_OBSTACLE_HIT", {"pos": hit_p, "entity": ent, "speed": spd, "is_door": true})
			if door_actuated:
				m.record_chain_event("OBSTACLE_ACTUATED", {"kind": "DOOR", "pos": hit_p, "entity": ent})
		ent["vel"] = Vector2.ZERO
		if is_cask and (is_barred or not is_wood or spd >= 180.0):
			m.combo.register_link("CASK SHATTER")
			refund_focus(10.0)
			m._rupture_oil_cask_at(ent, ep, false)
		elif spd >= 140.0:
			m._damage_entity(ent, 3, Color("#fb923c"), "🚪 CRASH -3", true)
		return

	# Wall or Uphill Cliff Impact
	if m.walls.has(hit_p):
		var wkind: String = str(m.walls.get(hit_p, "SOLID_STONE"))
		if wkind == "CRACKED_WALL" and (cur_force >= 3 or (is_boulder and spd >= 160.0)):
			m.combo.register_link("WALL BREACH")
			m._breach_cracked_wall(hit_p)
			refund_focus(15.0)
			if m.has_method("record_chain_event"):
				m.record_chain_event("WALL_OR_OBSTACLE_HIT", {"pos": hit_p, "entity": ent, "speed": spd, "is_wall": true, "breached": true})
			if is_boulder:
				ent["vel"] = vel * 0.55
				return
		elif m.wall_hazards.has(hit_p) and not bool(m.wall_hazards[hit_p].get("ruptured", false)):
			m._rupture_wall_hazard(hit_p)
			trigger_fluid_micro_wake(hit_p)
			refund_focus(12.0)
			if m.has_method("record_chain_event"):
				m.record_chain_event("OBSTACLE_ACTUATED", {"kind": "WALL_HAZARD", "pos": hit_p, "entity": ent})
		elif m.destruct != null and spd >= 145.0:
			var w_imp_dmg: int = (14 if is_boulder else 6) + cur_force * 2
			var w_imp_dir := Vector2i(signi(int(round(vel.x))), signi(int(round(vel.y))))
			var broke_w: bool = m.destruct.damage_wall_at(hit_p, w_imp_dmg, "HEAVY_KINETIC" if (is_boulder and spd >= 260.0) else "KINETIC", w_imp_dir)
			if broke_w and is_boulder:
				ent["vel"] = vel * 0.55
				return
	if m.destruct != null and spd >= 110.0:
		m.destruct.damage_clutter_at(ep, 10 if is_boulder else 6, "KINETIC")

	if m.wow != null and ((is_cask and spd >= 85.0) or (bool(ent.get("volatile_keg", false)) and spd >= 150.0) or (m.walls.has(hit_p) and spd >= 120.0)):
		wow_wall_called = true
		var wow_wh: bool = m.wow.on_wall_slam(ent, hit_p, wow_slam_dir, true)
		if int(ent.get("hp", 0)) <= 0 or not m.entities.has(ent):
			ent["vel"] = Vector2.ZERO
			return
		if wow_wh and (bool(ent.get("ruptured", false)) or bool(ent.get("keg_detonated", false))):
			ent["vel"] = Vector2.ZERO
			return
		if wow_wh:
			var post_vel: Vector2 = ent.get("vel", Vector2.ZERO) as Vector2
			if post_vel.dot(wall_n) > 80.0:
				return

	# OIL CASK smashing into a Wall or Uphill Cliff ALWAYS shatters (or DETONATES if launched with a Fire-Boot!)
	if is_cask and spd >= 85.0:
		ent["vel"] = Vector2.ZERO
		if str(ent.get("kick_elem", "")) == "FIRE":
			m.combo.register_link("FLAME COMET BLAST")
			refund_focus(16.0)
			m._detonate_oil_cask(ent, 1, 14)
			return
		m.combo.register_link("CASK SHATTER")
		refund_focus(10.0)
		m._rupture_oil_cask_at(ent, ep, false)
		return

	# Powder-Bearer smashing into a Wall or Cliff detonates its volatile keg!
	if bool(ent.get("volatile_keg", false)) and spd >= 150.0:
		ent["vel"] = Vector2.ZERO
		refund_focus(20.0)
		m._detonate_powder_bearer(ent)
		return

	# Ricochet Ward 1.8× Elastic Repulsor Bumper on wall/pillar!
	var hit_ward: Dictionary = find_ricochet_ward_at(hit_p)
	if hit_ward.is_empty():
		hit_ward = find_ricochet_ward_at(ep)
	if not hit_ward.is_empty() and spd >= 90.0 and float(ent.get("ward_bump_cd", 0.0)) <= 0.0:
		var w_out: Vector2 = vel.bounce(wall_n).normalized()
		if w_out.length_squared() < 0.01:
			w_out = wall_n
		var cur_bc_w: int = int(ent.get("bounce_count", 0))
		var can_boost_w: bool = cur_bc_w < MAX_KINETIC_BOUNCES
		if can_boost_w:
			ent["bounce_count"] = cur_bc_w + 1
			var boost_spd: float = clampf(spd * 1.8, 460.0, 940.0)
			ent["vel"] = w_out * boost_spd
			m.combo.register_link("WARD REBOUND 1.8×!")
			m.sfx.play_at("prism", ew, -4.8, 1.35)
			m.shake_strength = maxf(m.shake_strength, 4.0)
			m._spawn_hit_sparks(ep, Color("#38bdf8"), 14)
			m._spawn_popup(ep, "◈ WARD REBOUND 1.8×!", Color("#38bdf8"))
			refund_focus(14.0)
			if m.has_method("record_chain_event"):
				m.record_chain_event("PARRY_OR_DEFLECT", {"kind": "RICOCHET_WARD", "pos": ep, "entity": ent})
		else:
			ent["vel"] = w_out * (spd * 0.45)
		ent["ward_bump_cd"] = 0.28
		var erad_w: float = float(ent.get("radius", 14.0))
		var w_push: Vector2 = _try_push_clear(ent, ew, wall_n * 4.0, erad_w, false)
		if w_push.distance_squared_to(ew) >= 0.0001:
			ent["wpos"] = w_push
			var w_nt: Vector2i = _world_to_entity_tile(w_push, int(ent.get("size_tiles", 1)))
			if w_nt != ent["pos"] and _is_push_tile_safe(ent, ew, w_push, false):
				ent["pos"] = w_nt
		return

	# True Bank-Shot Wall Ricochet for glancing angles (abs(v_hat . n) <= 0.85, max 3 bounces per launch!)
	var bc: int = int(ent.get("bounce_count", 0))
	var v_dir: Vector2 = vel.normalized() if spd > 0.01 else Vector2.RIGHT
	var incidence: float = absf(v_dir.dot(wall_n))
	var is_high_bounce: bool = is_boulder or surf_ep == "ICE" or bool(ent.get("stasis_launched", false))
	if bc < 3 and spd >= 120.0 and incidence <= 0.85:
		var restit: float = 0.78 if is_high_bounce else 0.56
		var refl_v: Vector2 = vel.bounce(wall_n) * restit
		ent["bounce_count"] = bc + 1
		ent["vel"] = refl_v
		var erad_b: float = float(ent.get("radius", 14.0))
		var b_push: Vector2 = _try_push_clear(ent, ew, wall_n * 2.5, erad_b, false)
		if b_push.distance_squared_to(ew) >= 0.0001:
			ent["wpos"] = b_push
			var b_nt: Vector2i = _world_to_entity_tile(b_push, int(ent.get("size_tiles", 1)))
			if b_nt != ent["pos"] and _is_push_tile_safe(ent, ew, b_push, false):
				ent["pos"] = b_nt
		m.combo.register_link("BANK SHOT!")
		if m.is_sandbox_mode and m.sandbox != null:
			m.sandbox.record_physics_event("BANK_SHOT", refl_v.length(), "Bounce ×%d" % (bc + 1))
		if m.sfx != null:
			var bs_cue: String = "domino" if is_boulder else ("iron_wall_clank" if bool(ent.get("metal_conductor", false)) else "boulder_spark")
			m.sfx.play_at(bs_cue, ew, -6.5, 1.12 + float(bc) * 0.08)
		m.shake_strength = maxf(m.shake_strength, 3.2 if is_boulder else 2.2)
		m._spawn_hit_sparks(ep, Color("#38bdf8") if is_high_bounce else Color("#fb923c"), 10)
		if m.diorama_3d != null and m.diorama_3d.active:
			m.diorama_3d.spawn_debris_3d(ep, "STONE", 4, wall_n)
			if m.diorama_3d.has_method("add_camera_punch_3d"):
				m.diorama_3d.add_camera_punch_3d(wall_n, 0.24 if is_boulder else 0.16)
		if ent.get("kind") == "MONSTER" and spd >= 180.0:
			var graze_dmg: int = maxi(2, int((4 + int(int(m.player_ent.get("str_bonus", 3)) / 2)) / 2))
			m._damage_entity(ent, graze_dmg, Color("#38bdf8"), "BANK SHOT -%d!" % graze_dmg, true)
			refund_focus(8.0)
		else:
			m._spawn_popup(ep, "BANK SHOT!", Color("#38bdf8"))
		return

	# Standard Head-On Wall/Cliff Slam
	if spd >= 145.0:
		var is_cliff: bool = not m.walls.has(hit_p)
		var slam_dmg: int = 5 + int(int(m.player_ent.get("str_bonus", 3)) / 2)
		if is_boulder:
			slam_dmg = 4
		var rime_shatter: bool = (bool(ent.get("slid_ice", false)) or surf_ep == "ICE") and m._has_relic("RELIC_RIME_CLEATS")
		if rime_shatter and ent.get("kind") == "MONSTER":
			slam_dmg += 3
		m.combo.register_link("CLIFF SLAM" if is_cliff else "WALL SLAM")
		if m.wow != null and not wow_wall_called:
			m.wow.on_wall_slam(ent, hit_p, wow_slam_dir, true)
		m.sfx.play_at("boom", ent["wpos"], -8.0)
		m.shake_strength = maxf(m.shake_strength, 4.2)
		m.trigger_hitstop(0.038)
		m._spawn_hit_sparks(ep, Color("#67e8f9") if rime_shatter else Color("#fb923c"), 10)
		var is_metal_slam: bool = (int(ent.get("armor", 0)) >= 2 or bool(ent.get("metal_conductor", false)) or str(ent.get("archetype", "")) == "SHIELD_WARDEN")
		_emit_combat_callout_fx(ew, "CLANG" if is_metal_slam else "WALL_SLAM", -wall_n, 1)
		if m.has_method("record_chain_event"):
			m.record_chain_event("WALL_OR_OBSTACLE_HIT", {"pos": hit_p, "entity": ent, "speed": spd, "is_wall": m.walls.has(hit_p), "is_cliff": is_cliff})
		if m.diorama_3d != null and m.diorama_3d.active:
			m.diorama_3d.spawn_debris_3d(ep, "STONE", 5, wall_n)
			if m.diorama_3d.has_method("add_camera_punch_3d"):
				m.diorama_3d.add_camera_punch_3d(wall_n, 0.30)
		if ent.get("kind") == "MONSTER":
			if spd >= 240.0:
				ent["knockdown_timer"] = maxf(float(ent.get("knockdown_timer", 0.0)), 0.42)
			var sl_lbl: String = ("❄ ICE SHATTER -%d" if rime_shatter else ("⛰ CLIFF SLAM -%d" if is_cliff else "💥 WALL SLAM -%d")) % slam_dmg
			if int(ent.get("hp", 0)) > 0:
				m._damage_entity(ent, slam_dmg, Color("#67e8f9") if rime_shatter else Color("#fb923c"), sl_lbl, true)
			_add_inertia_burst(30.0, 0.75)
			refund_focus(10.0)
		elif is_boulder:
			m._spawn_shockwave(ep, 130.0, Color(0.95, 0.82, 0.58, 0.45), 0.018)
			if m._has_relic("RELIC_MOLTEN_BOULDER"):
				m._apply_thermal_to_tile(ep, 2, true)
				m._spawn_popup(ep, "🌋 MOLTEN SLAM!", Color("#f97316"))
		if m._has_relic("RELIC_LODESTONE"):
			var imp_rad: float = 1.35 * float(TILE_SIZE)
			for l_ent in m.entities.duplicate():
				if l_ent == ent or l_ent.get("kind") != "MONSTER" or int(l_ent.get("hp", 0)) <= 0:
					continue
				var lw: Vector2 = l_ent.get("wpos", _tile_center(l_ent["pos"]))
				if lw.distance_to(ew) <= imp_rad:
					m._damage_entity(l_ent, 3, Color("#60a5fa"), "🧲 SHOCKWAVE -3", true)
	# Gentle head-on rebound off wall
	ent["vel"] = vel.bounce(wall_n) * (0.28 if is_boulder else 0.14)

func _check_kinetic_entity_collisions(ent: Dictionary, cur_force: int, is_boulder: bool, is_cask: bool) -> bool:
	var vel: Vector2 = ent.get("vel", Vector2.ZERO)
	var spd: float = vel.length()
	if spd < 65.0:
		return true
	var ew: Vector2 = ent["wpos"]
	var erad: float = float(ent.get("radius", 14.0))
	var eid: String = str(ent.get("id", ""))
	var pk_e: String = str(ent.get("prop_kind", ""))
	var m1: float = get_entity_mass(ent)
	var ey3: float = _get_entity_y3(ent)

	for other in m.entities.duplicate():
		if other == ent or int(other.get("hp", 0)) <= 0:
			continue
		if absf(ey3 - _get_entity_y3(other)) > 1.15:
			continue
		if not other.has("wpos"):
			init_entity(other)
		var ow: Vector2 = other["wpos"]
		if other.get("kind") == "PLAYER":
			if (is_boulder or is_cask) and float(ent.get("height_z", 0.0)) <= 0.6 and float(other.get("height_z", 0.0)) <= 0.6:
				var min_dp: float = _get_body_radius(ent) + 15.0
				var dp_sq: float = ew.distance_squared_to(ow)
				if dp_sq < min_dp * min_dp and not _share_moving_platform(ent, ew, other, ow):
					var dp: float = sqrt(dp_sq)
					var n_pl: Vector2 = ((ow - ew) / dp) if dp > 0.1 else Vector2(1.0, 0.0)
					var p_rad_w: float = float(other.get("radius", 11.0))
					var p_new: Vector2 = _try_push_clear(other, ow, n_pl * (min_dp - dp), p_rad_w, false)
					if p_new.distance_squared_to(ow) >= 0.0001:
						other["wpos"] = p_new
						var pnt: Vector2i = _world_to_tile(p_new)
						if pnt != other["pos"] and _is_push_tile_safe(other, ow, p_new, false):
							other["pos"] = pnt
			continue
		var orad: float = float(other.get("radius", 14.0))
		var min_d: float = erad + orad
		var dist_sq: float = ew.distance_squared_to(ow)
		if dist_sq > min_d * min_d:
			continue

		var oid: String = str(other.get("id", ""))
		var pair_key: String = ("%s|%s" % [eid, oid]) if eid < oid else ("%s|%s" % [oid, eid])
		if pair_hit_cd.has(pair_key):
			if not bool(ent.get("overpenetrate", false)) and not bool(ent.get("charge_active", false)) and not bool(other.get("overpenetrate", false)) and not bool(other.get("charge_active", false)) and not (is_boulder and other.get("kind") == "MONSTER") and absf(float(ent.get("height_z", 0.0)) - float(other.get("height_z", 0.0))) <= 0.8:
				var sep_d: float = sqrt(dist_sq)
				var sep_n: Vector2 = ((ow - ew) / sep_d) if sep_d > 0.1 else Vector2(1.0, 0.0)
				var sep_ov: float = min_d - sep_d
				if sep_ov > 0.05:
					if m._is_immovable(other):
						var e_push: Vector2 = _try_push_clear(ent, ew, -sep_n * sep_ov, erad, false)
						if e_push.distance_squared_to(ew) >= 0.0001:
							ent["wpos"] = e_push
							var ent_nt: Vector2i = _world_to_entity_tile(e_push, int(ent.get("size_tiles", 1)))
							if ent_nt != ent["pos"] and _is_push_tile_safe(ent, ew, e_push, false):
								ent["pos"] = ent_nt
							ew = e_push
					else:
						var o_push: Vector2 = _try_push_clear(other, ow, sep_n * (sep_ov * 0.5), orad, false)
						var e_push2: Vector2 = _try_push_clear(ent, ew, -sep_n * (sep_ov * 0.5), erad, false)
						if o_push.distance_squared_to(ow) >= 0.0001:
							other["wpos"] = o_push
							var oth_nt: Vector2i = _world_to_entity_tile(o_push, int(other.get("size_tiles", 1)))
							if oth_nt != other["pos"] and _is_push_tile_safe(other, ow, o_push, false):
								other["pos"] = oth_nt
						if e_push2.distance_squared_to(ew) >= 0.0001:
							ent["wpos"] = e_push2
							var ent_nt2: Vector2i = _world_to_entity_tile(e_push2, int(ent.get("size_tiles", 1)))
							if ent_nt2 != ent["pos"] and _is_push_tile_safe(ent, ew, e_push2, false):
								ent["pos"] = ent_nt2
							ew = e_push2
			continue
		pair_hit_cd[pair_key] = 0.24

		if apex != null and apex.seraphina != null:
			apex.seraphina.on_orrery_entity_collision(ent, other)

		# Crucible Meteor Overpenetration: human cannonball bowls through grouped foes & detonates Slag shockwave!
		if bool(ent.get("overpenetrate", false)) and other.get("kind") == "MONSTER":
			var n_met: Vector2 = (ow - ew).normalized() if dist_sq > 1.0 else vel.normalized()
			var scatter_dir: Vector2 = (n_met * 0.72 + vel.normalized() * 0.28).normalized()
			other["drop_kicked"] = true
			other["knockdown_timer"] = maxf(float(other.get("knockdown_timer", 0.0)), 0.50)
			m.combo.register_link("METEOR BOWL!")
			_try_play_chain_escalation(m1, spd, ow)
			m._damage_entity(other, 9, Color("#fb923c"), "☄ METEOR -9!", true)
			if int(other.get("hp", 0)) > 0:
				apply_impulse(other, scatter_dir * 380.0, maxi(5, cur_force))
			if bool(ent.get("slag_meteor_active", false)):
				_detonate_slag_meteor_impact(ent, other["pos"])
			ent["vel"] = vel * 0.78
			vel = ent["vel"]
			spd = vel.length()
			continue

		var pk_h: String = str(other.get("prop_kind", ""))
		# 0) Matador Foundry Brute Bull-Charge: topples Crumbling Pillars, shatters Oil Casks & steamrolls fellow Monsters without stopping!
		if bool(ent.get("charge_active", false)):
			if pk_h == "CRUMBLING_PILLAR":
				var pdir_bc := Vector2i(signi(int(round(vel.x))), signi(int(round(vel.y))))
				m._collapse_pillar(other, pdir_bc if pdir_bc != Vector2i.ZERO else Vector2i(0, 1))
				refund_focus(18.0)
				_emit_combat_callout_fx(ow, "WALL_SLAM", vel.normalized(), 1)
				if m.has_method("record_chain_event"):
					m.record_chain_event("OBSTACLE_ACTUATED", {"kind": "CRUMBLING_PILLAR", "pos": other["pos"], "source_ent": ent, "is_charge": true})
					m.record_chain_event("WALL_OR_OBSTACLE_HIT", {"pos": other["pos"], "entity": ent, "other": other, "speed": spd, "is_charge": true})
				continue
			if pk_h == "OIL_CASK":
				m.combo.register_link("BULL CASK SMASH")
				refund_focus(10.0)
				m._rupture_oil_cask_at(other, other["pos"], false)
				continue
			if pk_h == "BRAZIER":
				var bdir_bc := Vector2i(signi(int(round(vel.x))), signi(int(round(vel.y))))
				m._tip_brazier_from(other["pos"], bdir_bc if bdir_bc != Vector2i.ZERO else Vector2i(1, 0))
				continue
			if other.get("kind") == "MONSTER":
				var n_sr: Vector2 = (ow - ew).normalized() if dist_sq > 1.0 else vel.normalized()
				var push_sr: Vector2 = (n_sr * 0.60 + vel.normalized() * 0.40).normalized()
				m.combo.register_link("BULL STEAMROLL!")
				m.complete_accident_challenge("friendly_fire")
				refund_focus(14.0)
				if m.sfx != null:
					m.sfx.play_cue("domino", ow, {"spatial": true, "pitch_mult": 0.88, "elev_delta": _elev_delta_from_player(other["pos"])})
				_try_play_chain_escalation(m1, spd, ow)
				m.shake_strength = maxf(m.shake_strength, 5.2)
				other["knockdown_timer"] = maxf(float(other.get("knockdown_timer", 0.0)), 0.55)
				m._damage_entity(other, 8, Color("#fb923c"), "🐂 STEAMROLLED -8!", true)
				if int(other.get("hp", 0)) > 0:
					apply_impulse(other, push_sr * 440.0, 5)
				continue
			if m._is_immovable(other):
				ent["charge_active"] = false
				ent["charge_timer"] = 0.0
				ent["vel"] = Vector2.ZERO
				ent["knockdown_timer"] = maxf(float(ent.get("knockdown_timer", 0.0)), 1.60)
				ent["recovery_timer"] = maxf(float(ent.get("recovery_timer", 0.0)), 1.60)
				ent["combat_phase"] = "RECOVERY"
				ent["armor_crack_timer"] = maxf(float(ent.get("armor_crack_timer", 0.0)), 5.0)
				m.combo.register_link("MATADOR WALL CRASH!")
				refund_focus(16.0)
				m.shake_strength = maxf(m.shake_strength, 7.2)
				m.trigger_hitstop(0.050)
				if m.sfx != null:
					m.sfx.play_cue("boom", ow, {"spatial": true, "pitch_mult": 0.78, "elev_delta": _elev_delta_from_player(other["pos"])})
				m._spawn_hit_sparks(other["pos"], Color("#fde047"), 20)
				m._spawn_popup(ent["pos"], "💫 WALL CRASH STUN!", Color("#fde047"))
				return true

		# 1) Oil Cask <-> Brazier OR Blazing Fire-Boot Cask impact = INSTANT CRUCIBLE BLAST!
		var ent_is_fire: bool = (str(ent.get("elem_state", "")) == "FIRE" or str(ent.get("kick_elem", "")) == "FIRE")
		var oth_is_fire: bool = (str(other.get("elem_state", "")) == "FIRE" or str(other.get("kick_elem", "")) == "FIRE")
		if (pk_e == "OIL_CASK" and (pk_h == "BRAZIER" or oth_is_fire)) or (pk_h == "OIL_CASK" and (pk_e == "BRAZIER" or ent_is_fire)) or (is_cask and ent_is_fire):
			ent["vel"] = Vector2.ZERO
			m.combo.register_link("FLAME COMET BLAST" if (is_cask and ent_is_fire) else "CRUCIBLE BLAST")
			refund_focus(20.0)
			if m.has_method("record_chain_event"):
				m.record_chain_event("IGNITE_OIL", {"pos": other["pos"], "source": "KINETIC_IMPACT"})
			var cask_e: Dictionary = ent if pk_e == "OIL_CASK" else other
			m._detonate_oil_cask(cask_e, 1, 14)
			return false

		# Elemental State Transfer on entity-prop/actor impact (Wet/Metal -> Arc/Anvil; Fire <-> Wet/Monster)
		var ent_is_wet: bool = (str(ent.get("elem_state", "")) == "WET")
		var ent_is_metal: bool = bool(ent.get("metal_conductor", false)) or int(ent.get("armor", 0)) >= 2
		if (ent_is_wet or ent_is_metal) and pk_h in ["FORGE_ANVIL", "ARC_PYLON"]:
			if pk_h == "FORGE_ANVIL":
				m._trigger_anvil_discharge(other, 8)
			else:
				m._activate_arc_pylon(other)
			if m.has_method("record_chain_event"):
				m.record_chain_event("WET_CONDUCTION", {"pos": other["pos"], "source": "CARRIER_IMPACT", "entity": ent, "other": other})
		if ent_is_fire and str(other.get("elem_state", "")) == "WET":
			ent["elem_state"] = ""
			other["elem_state"] = ""
			m._spawn_hit_sparks(other["pos"], Color("#e2e8f0"), 8)
			if m.has_method("record_chain_event"):
				m.record_chain_event("STEAM_ERUPTION", {"pos": other["pos"], "source": "CARRIER_STEAM"})
		elif ent_is_fire and other.get("kind") == "MONSTER":
			m._play_fire_engulf_fx(other, 1)
			m._damage_entity(other, 4, Color("#fb923c"), "SEAR -4", false)
		if pk_h == "FORGE_ANVIL" or str(other.get("archetype", "")) == "SHIELD_WARDEN" or int(other.get("armor", 0)) >= 2:
			_emit_combat_callout_fx(ow, "CLANG", vel.normalized(), 1)

		# 2) Arcane Prism 90° Bounce!
		if pk_h == "PRISM" and int(ent.get("size_tiles", 1)) == 1:
			var card_d := Vector2i(signi(int(round(vel.x))), 0) if absf(vel.x) >= absf(vel.y) else Vector2i(0, signi(int(round(vel.y))))
			var new_d: Vector2i = SpellStack.reflect_dir_through_prism(card_d, str(other.get("orientation", "NE")))
			var p_dir: Vector2 = Vector2(new_d).normalized()
			var cur_bc_p: int = int(ent.get("bounce_count", 0))
			var can_boost_p: bool = cur_bc_p < MAX_KINETIC_BOUNCES
			if can_boost_p:
				ent["bounce_count"] = cur_bc_p + 1
				ent["vel"] = p_dir * maxf(spd, 260.0)
				m.combo.register_link("90° PRISM BOUNCE")
				if m.sfx != null:
					m.sfx.play_at("prism_bounce", ow, -5.0, clampf(0.95 + float(cur_bc_p) * 0.12, 0.95, 1.48))
				m._spawn_hit_sparks(other["pos"], Color("#38bdf8"), 12)
				m._spawn_popup(other["pos"], "◇ 90° BOUNCE!", Color("#38bdf8"))
				refund_focus(12.0)
				if m.has_method("record_chain_event"):
					m.record_chain_event("PARRY_OR_DEFLECT", {"kind": "PRISM_BOUNCE", "pos": other["pos"], "entity": ent})
			else:
				ent["vel"] = p_dir * (spd * 0.45)
			var push_tgt: Vector2 = ow + p_dir * (min_d + 4.0)
			var p_cand: Vector2 = _try_push_clear(ent, ew, push_tgt - ew, erad, false)
			if p_cand.distance_squared_to(ew) >= 0.0001:
				ent["wpos"] = p_cand
				var p_nt: Vector2i = _world_to_entity_tile(p_cand, int(ent.get("size_tiles", 1)))
				if p_nt != ent["pos"] and _is_push_tile_safe(ent, ew, p_cand, false):
					ent["pos"] = p_nt
			return true

		# 3) Crumbling Pillar Collapse!
		if pk_h == "CRUMBLING_PILLAR":
			var pdir := Vector2i(signi(int(round(vel.x))), signi(int(round(vel.y))))
			ent["vel"] = -vel * 0.15
			if cur_force >= 3 or is_boulder or spd >= 240.0:
				m._collapse_pillar(other, pdir if pdir != Vector2i.ZERO else Vector2i(0, 1))
				_add_inertia_burst(30.0, 0.75)
				refund_focus(18.0)
				_emit_combat_callout_fx(ow, "WALL_SLAM", vel.normalized(), 1)
				if m.has_method("record_chain_event"):
					m.record_chain_event("OBSTACLE_ACTUATED", {"kind": "CRUMBLING_PILLAR", "pos": other["pos"], "source_ent": ent})
					m.record_chain_event("WALL_OR_OBSTACLE_HIT", {"pos": other["pos"], "entity": ent, "other": other, "speed": spd})
			else:
				m._damage_entity(other, 5, Color("#fde047"), "⛏ CRACK -5", true)
			if is_cask and not bool(ent.get("ruptured", false)):
				m.combo.register_link("CASK SHATTER")
				m._rupture_oil_cask_at(ent, ent["pos"], false)
				return false
			return true

		var n_col: Vector2 = (ow - ew).normalized() if dist_sq > 1.0 else vel.normalized()
		var m2: float = 999.0 if m._is_immovable(other) else get_entity_mass(other)

		# Wall-Pin / Forge-Anvil Crush Check (heavy or fast striker pinning a monster against solid stone/door/Anvil!)
		if other.get("kind") == "MONSTER" and (m1 >= 2.5 or spd >= 300.0 or is_boulder):
			var behind_w: Vector2 = ow + n_col * (orad + 26.0)
			var behind_tp: Vector2i = _world_to_tile(behind_w)
			var pin_info: Dictionary = _is_pin_surface_at(behind_tp, m._get_elev(other["pos"]))
			if bool(pin_info["pinned"]):
				var is_anvil_pin: bool = bool(pin_info["anvil"])
				var pin_dmg: int = 6 * (2 if int(other.get("brittle_turns", 0)) > 0 else 1)
				m.combo.register_link("ANVIL CRUSH!" if is_anvil_pin else "CRUSH PIN!")
				if m.is_sandbox_mode and m.sandbox != null:
					m.sandbox.record_physics_event("ANVIL_CRUSH" if is_anvil_pin else "CRUSH_PIN", float(pin_dmg), "-%d dmg" % pin_dmg)
				if m.sfx != null:
					m.sfx.play_cue("boom", ow, {"spatial": true, "pitch_mult": 0.88, "elev_delta": _elev_delta_from_player(other["pos"])})
				m.shake_strength = maxf(m.shake_strength, 6.2)
				m.trigger_hitstop(0.055)
				m._spawn_hit_sparks(other["pos"], Color("#f43f5e"), 16)
				if m.diorama_3d != null and m.diorama_3d.active:
					m.diorama_3d.spawn_debris_3d(other["pos"], "STONE", 8, n_col)
					if m.diorama_3d.has_method("add_camera_punch_3d"):
						m.diorama_3d.add_camera_punch_3d(n_col, 0.44)
				var was_brittle_pin: bool = int(other.get("brittle_turns", 0)) > 0
				other["knockdown_timer"] = maxf(float(other.get("knockdown_timer", 0.0)), 0.55)
				m._damage_entity(other, pin_dmg, Color("#f43f5e"), ("ANVIL CRUSH -%d!" if is_anvil_pin else "CRUSH PIN -%d!") % pin_dmg, true)
				if was_brittle_pin and int(other.get("brittle_turns", 0)) <= 0 and m.sfx != null:
					m.sfx.play_at("ice_shatter", ow, -4.5, 1.0, true)
				refund_focus(14.0)

		# 4) Rolling Boulder BOWLS STRAIGHT THROUGH monsters with mass-weighted scatter angles!
		if is_boulder and other.get("kind") == "MONSTER":
			if _is_overseer_kael(other) and bool(other.get("hyper_armor", false)):
				shatter_kael_crust(other, "BOULDER")
			if m.is_sandbox_mode and m.sandbox != null:
				m.sandbox.record_physics_event("DOMINO", spd, "Boulder Crush")
			if bool(ent.get("drop_kicked", false)):
				other["drop_kicked"] = true
			var crush_dmg: int = 8 + (4 if spd >= 340.0 else 0) + (4 if spd >= 620.0 else 0)
			m.combo.register_link("BOULDER CRUSH")
			if m.sfx != null:
				m.sfx.play_cue("domino", ow, {"spatial": true, "elev_delta": _elev_delta_from_player(other["pos"])})
			_try_play_chain_escalation(m1, spd, ow)
			m.shake_strength = maxf(m.shake_strength, 5.5)
			if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("add_camera_punch_3d"):
				m.diorama_3d.add_camera_punch_3d(n_col, 0.34)
			if int(other.get("hp", 0)) > 0:
				m._damage_entity(other, crush_dmg, Color("#fb923c"), "🪨 CRUSH -%d" % crush_dmg, true)
			if m._has_relic("RELIC_MOLTEN_BOULDER"):
				m._apply_thermal_to_tile(other["pos"], 2, true)
				m._spawn_popup(other["pos"], "🌋 MOLTEN CRUSH!", Color("#f97316"))
			refund_focus(15.0)
			var v2_b: Vector2 = other.get("vel", Vector2.ZERO)
			var vrel_b: float = maxf(0.0, (vel - v2_b).dot(n_col))
			var j_b: float = 1.86 * vrel_b / ((1.0 / m1) + (1.0 / maxf(0.5, m2)))
			if int(other.get("hp", 0)) > 0:
				var out_v2: Vector2 = v2_b + n_col * maxf(j_b / maxf(0.5, m2), 290.0 * clampf(m1 / m2, 0.65, 1.35))
				other["knockdown_timer"] = maxf(float(other.get("knockdown_timer", 0.0)), 0.45)
				other["launch_source"] = "BOULDER"
				apply_impulse(other, out_v2, cur_force)
			# Heavy Boulder keeps plowing forward (weighted by mass ratio)
			var plow_keep: float = clampf(1.0 - (j_b / m1) / maxf(spd, 1.0) * 0.65, 0.42, 0.84)
			ent["vel"] = vel * plow_keep
			vel = ent["vel"]
			spd = vel.length()
			continue

		# 5) Mass-Weighted 2D Billiards Momentum Transfer (preserves pool-table cut angles!)
		if bool(ent.get("drop_kicked", false)) and other.get("kind") == "MONSTER":
			other["drop_kicked"] = true
		var is_heavy: bool = bool(ent.get("heavy_mass", false)) or is_boulder or m1 >= 2.5
		var dom_dmg: int = (6 if is_heavy else 4) + (2 if spd >= 320.0 else 0) + (2 if spd >= 600.0 else 0)
		m.combo.register_link("WRECKING BALL" if is_heavy else "DOMINO IMPACT")
		if m.is_sandbox_mode and m.sandbox != null:
			m.sandbox.record_physics_event("DOMINO", spd, "Mass Transfer")
		if m.sfx != null:
			m.sfx.play_cue("domino", ow, {"spatial": true, "elev_delta": _elev_delta_from_player(other["pos"])})
		_try_play_chain_escalation(m1, spd, ow)
		m.shake_strength = maxf(m.shake_strength, 4.0)
		if (other.get("kind") != "PROP" or not m._is_immovable(other)) and int(other.get("hp", 0)) > 0:
			m._damage_entity(other, dom_dmg, Color("#fb923c"), "⚡ DOMINO -%d" % dom_dmg, true)
		elif other.get("kind") == "PROP" and m._is_immovable(other) and int(other.get("hp", 0)) > 0 and m.destruct != null:
			m.destruct.damage_prop(other, dom_dmg + (4 if is_boulder else 0), "HEAVY_KINETIC" if is_heavy else "KINETIC", Vector2i(signi(int(round(vel.x))), signi(int(round(vel.y)))))
		refund_focus(10.0)

		if is_cask and m._is_immovable(other) and not bool(ent.get("ruptured", false)):
			ent["vel"] = Vector2.ZERO
			m.combo.register_link("CASK SHATTER")
			m._rupture_oil_cask_at(ent, ent["pos"], false)
			return false

		if bool(ent.get("volatile_keg", false)) and int(ent.get("hp", 0)) > 0:
			ent["vel"] = Vector2.ZERO
			m._detonate_powder_bearer(ent)
			return false
		if bool(other.get("volatile_keg", false)) and int(other.get("hp", 0)) > 0:
			other["vel"] = Vector2.ZERO
			m._detonate_powder_bearer(other)
			ent["vel"] = -vel * 0.2
			return true

		# True 2D normal-impulse conservation preserving tangential cut velocity!
		var v2_cur: Vector2 = other.get("vel", Vector2.ZERO)
		var vrel_n: float = (vel - v2_cur).dot(n_col)
		if vrel_n > 0.0:
			var e_res: float = 0.84 if (is_boulder or is_cask) else 0.78
			var inv_m1: float = 1.0 / maxf(0.5, m1)
			var inv_m2: float = 0.0 if m._is_immovable(other) else (1.0 / maxf(0.5, m2))
			var j_imp: float = (1.0 + e_res) * vrel_n / (inv_m1 + inv_m2)
			var v1_new: Vector2 = vel - (j_imp * inv_m1) * n_col
			var is_primary_strike: bool = (int(ent.get("bounce_count", 0)) == 0 and int(other.get("bounce_count", 0)) == 0 and spd >= 180.0)
			if int(other.get("hp", 0)) > 0 and not m._is_immovable(other):
				var v2_new: Vector2 = v2_cur + (j_imp * inv_m2) * n_col
				var boost_domino_bounce: bool = false
				# Keep crisp domino feel strictly on primary strike; damp secondary/tertiary contacts naturally
				if is_primary_strike and m2 <= m1 * 1.45 and v2_new.length() < 245.0:
					v2_new = n_col * maxf(v2_new.length(), 245.0)
					boost_domino_bounce = true
				elif not is_primary_strike:
					v2_new *= 0.82
				if spd >= 260.0 and other.get("kind") == "MONSTER" and m1 >= m2 * 0.85:
					other["knockdown_timer"] = maxf(float(other.get("knockdown_timer", 0.0)), 0.36)
				apply_impulse(other, v2_new, cur_force)
				if boost_domino_bounce:
					other["bounce_count"] = maxi(int(other.get("bounce_count", 0)), 1)
			# Light striker bouncing off a much heavier Brute/Boss retains visible rebound; equal-mass retains tangential cut glide
			if m2 >= m1 * 1.8:
				ent["vel"] = v1_new * (0.88 if is_primary_strike else 0.72)
			else:
				ent["vel"] = v1_new * (0.72 if is_primary_strike else 0.59)
			# Validated position separation on BOTH bodies so overlapping bodies never lock or clip into walls/chasms
			var cur_d: float = sqrt(dist_sq)
			if cur_d < min_d and cur_d > 0.01:
				var overlap_sep: float = min_d - cur_d
				var ent_share: float = 1.0 if m._is_immovable(other) else 0.55
				var e_cand_s: Vector2 = _try_push_clear(ent, ew, -n_col * (overlap_sep * ent_share), erad, false)
				if e_cand_s.distance_squared_to(ew) >= 0.0001:
					ent["wpos"] = e_cand_s
					var e_nt_s: Vector2i = _world_to_entity_tile(e_cand_s, int(ent.get("size_tiles", 1)))
					if e_nt_s != ent["pos"] and _is_push_tile_safe(ent, ew, e_cand_s, false):
						ent["pos"] = e_nt_s
					ew = e_cand_s
				if not m._is_immovable(other):
					var o_cand_s: Vector2 = _try_push_clear(other, ow, n_col * (overlap_sep * 0.55), orad, false)
					if o_cand_s.distance_squared_to(ow) >= 0.0001:
						other["wpos"] = o_cand_s
						var o_nt_s: Vector2i = _world_to_entity_tile(o_cand_s, int(other.get("size_tiles", 1)))
						if o_nt_s != other["pos"] and _is_push_tile_safe(other, ow, o_cand_s, false):
							other["pos"] = o_nt_s
		else:
			ent["vel"] = vel * 0.22
		return true

	return true

func _has_blast_cover_between(center: Vector2i, target_p: Vector2i) -> bool:
	if target_p == center:
		return false
	if m.elemental != null and not m.elemental.has_blast_los(center, target_p):
		return true
	var c_w: Vector2 = _tile_center(center)
	var t_w: Vector2 = _tile_center(target_p)
	var diff: Vector2 = t_w - c_w
	var dist: float = diff.length()
	if dist < 24.0:
		return false
	# Check intermediate heavy cover props (Boulders, Pillars, Anvils) & closed doors strictly between center & target!
	var steps: int = maxi(2, int(ceil(dist / 20.0)))
	for si in range(1, steps):
		var sw: Vector2 = c_w + diff * (float(si) / float(steps))
		var tp: Vector2i = _world_to_tile(sw)
		if tp == center or tp == target_p:
			continue
		if m.walls.has(tp) and str(m.walls.get(tp, "")) != "CRACKED_WALL":
			return true
		if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
			return true
		var occ_e: Dictionary = m._get_entity_at(tp)
		if not occ_e.is_empty():
			var opk: String = str(occ_e.get("prop_kind", ""))
			if opk in ["BOULDER", "CRUMBLING_PILLAR", "FORGE_ANVIL"]:
				return true
	return false

func apply_blast_wave_3d(center: Vector2i, radius_tiles: float, strength: float, blast_ctx: Dictionary = {}, outward_monsters: bool = true) -> Dictionary:
	var res: Dictionary = {"flung_count": 0, "splashed_units": 0, "doors_opened": 0, "player_outcome": "OUT_OF_RANGE"}
	if m == null or not m.realtime_mode:
		return res
	var center_w: Vector2 = _tile_center(center)
	var max_px: float = maxf(TILE_SIZE, radius_tiles * TILE_SIZE)

	# 1) Swing overhead chandeliers & damage clockwork obstacles caught in the shockwave!
	if m.obstacles_sys != null:
		m.obstacles_sys.damage_obstacles_in_radius(center, maxi(1, int(ceil(radius_tiles))), maxi(14, int(round(strength * 0.06))), "EXPLOSION")
	for ch in m.chandeliers:
		if bool(ch.get("dropped", false)):
			continue
		var chw: Vector2 = _tile_center(ch["pos"])
		var d_ch: float = chw.distance_to(center_w)
		if d_ch <= max_px + TILE_SIZE * 1.5 and d_ch > 4.0:
			var ch_dir: Vector2 = (chw - center_w).normalized()
			var fall_ch: float = clampf(1.0 - d_ch / (max_px + TILE_SIZE * 1.5), 0.25, 1.0)
			impulse_chandelier(ch, ch_dir, 1.8 * fall_ch)

	# 2) Radially fling surviving movable entities & props (respecting cover & mass!)
	for ent in m.entities.duplicate():
		if ent == m.player_ent or int(ent.get("hp", 0)) <= 0 or m._is_immovable(ent):
			continue
		if not outward_monsters and ent.get("kind") == "MONSTER":
			continue
		if not ent.has("wpos"):
			init_entity(ent)
		var ew: Vector2 = ent["wpos"]
		var dist_px: float = ew.distance_to(center_w)
		if dist_px > max_px or dist_px < 1.0:
			continue
		if _has_blast_cover_between(center, ent["pos"]):
			continue
		var rdir: Vector2 = (ew - center_w).normalized()
		var falloff: float = clampf(1.0 - (dist_px / max_px) * 0.52, 0.35, 1.0)
		var emass: float = get_entity_mass(ent)
		var fling_spd: float = clampf((strength * falloff) / sqrt(maxf(0.8, emass)), 145.0, 540.0)
		ent["launch_source"] = "BLAST"
		ent["vel_z"] = maxf(float(ent.get("vel_z", 0.0)), clampf((2.6 + falloff * 1.6) / sqrt(maxf(0.8, emass)), 1.5, 4.2))
		ent["height_z"] = maxf(float(ent.get("height_z", 0.0)), 0.14 if emass <= 1.5 else 0.06)
		if ent.get("kind") == "MONSTER" and fling_spd >= 210.0:
			ent["knockdown_timer"] = maxf(float(ent.get("knockdown_timer", 0.0)), 0.42)
		apply_impulse(ent, rdir * fling_spd, 4)
		res["flung_count"] = int(res["flung_count"]) + 1

	# 3) Player-Dangerous Skill-Mitigated Shockwave (Cover / Phantom Dash Blast-Surf / Parry-Armor Brace!)
	if not m.player_ent.is_empty() and int(m.player_ent.get("hp", 0)) > 0 and not bool(blast_ctx.get("player_wave_done", false)):
		var pw: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
		var pp: Vector2i = m.player_ent["pos"]
		var p_dist: float = pw.distance_to(center_w)
		if p_dist <= max_px and p_dist > 2.0:
			blast_ctx["player_wave_done"] = true
			var rdir_p: Vector2 = (pw - center_w).normalized()
			var falloff_p: float = clampf(1.0 - (p_dist / max_px) * 0.45, 0.38, 1.0)
			if _has_blast_cover_between(center, pp):
				res["player_outcome"] = "COVERED"
				m._spawn_popup(pp, "COVERED!", Color("#94a3b8"))
				if m.is_sandbox_mode and m.sandbox != null:
					m.sandbox.record_physics_event("COVERED", 0.0, "0 dmg behind cover")
			elif is_player_invulnerable():
				res["player_outcome"] = "BLAST_SURF"
				trigger_phantom_graze(center_w)
				m.combo.register_link("BLAST SURF!")
				m._spawn_popup(pp, "BLAST SURF! (0 DMG)", Color("#38bdf8"))
				if m.is_sandbox_mode and m.sandbox != null:
					m.sandbox.record_physics_event("BLAST_SURF", 0.0, "0 dmg + Dash Reset")
			elif melee_cd > 0.12 or int(m.player_ent.get("armor", 0)) >= 3 or int(m.player_ent.get("ward", 0)) > 0:
				res["player_outcome"] = "BRACED"
				if m.is_sandbox_mode and m.sandbox != null:
					m.sandbox.record_physics_event("BRACED", 0.0, "-65% blast mitigation")
				var brace_kb: float = clampf(strength * 0.35 * falloff_p, 75.0, 165.0)
				m.player_ent["vel"] = (m.player_ent.get("vel", Vector2.ZERO) as Vector2) * 0.35 + rdir_p * brace_kb
				if not bool(blast_ctx.get("player_hit", false)):
					var b_dmg: int = maxi(1, int(round(4.0 * falloff_p * 0.35)))
					_damage_player_rt(b_dmg, Color("#60a5fa"), "BRACED -%d!", false, false, false)
				else:
					m._spawn_popup(pp, "BRACED!", Color("#60a5fa"))
				if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("add_camera_punch_3d"):
					m.diorama_3d.add_camera_punch_3d(rdir_p, 0.20)
			else:
				res["player_outcome"] = "HIT"
				var kb_spd: float = clampf(strength * 0.85 * falloff_p, 210.0, 440.0)
				m.player_ent["vel"] = (m.player_ent.get("vel", Vector2.ZERO) as Vector2) * 0.25 + rdir_p * kb_spd
				if not bool(blast_ctx.get("player_hit", false)):
					var sw_dmg: int = maxi(2, int(round(4.5 * falloff_p)))
					_damage_player_rt(sw_dmg, Color("#fb923c"), "SHOCKWAVE -%d!", false, false, true)
				if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("add_camera_punch_3d"):
					m.diorama_3d.add_camera_punch_3d(rdir_p, 0.44)

	# 4) Blow open unlocked wooden doors along blast perimeter, nudge gas clouds, & splash 1 conserved unit of liquid outward!
	var r_int: int = int(ceil(radius_tiles))
	var splash_moves: Array[Dictionary] = []
	var gas_moves: Array[Dictionary] = []
	for dy in range(-r_int, r_int + 1):
		for dx in range(-r_int, r_int + 1):
			if dx == 0 and dy == 0:
				continue
			if float(dx * dx + dy * dy) > radius_tiles * radius_tiles:
				continue
			var tp: Vector2i = center + Vector2i(dx, dy)
			if tp.x <= 0 or tp.y <= 0 or tp.x >= m.map_w - 1 or tp.y >= m.map_h - 1:
				continue
			if _has_blast_cover_between(center, tp):
				continue
			if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)) and not bool(m.doors[tp].get("barred", false)):
				if str(m.doors[tp].get("material", "WOOD")) == "WOOD":
					m._toggle_door(tp, true)
					m._spawn_popup(tp, "DOOR BLOWN OPEN!", Color("#fb923c"))
					res["doors_opened"] = int(res["doors_opened"]) + 1
			var out_step := Vector2i(signi(dx), signi(dy))
			var dst_p: Vector2i = tp + out_step
			if dst_p.x > 0 and dst_p.y > 0 and dst_p.x < m.map_w - 1 and dst_p.y < m.map_h - 1:
				if not m.walls.has(dst_p) and not m.chasms.has(dst_p) and not (m.doors.has(dst_p) and not bool(m.doors[dst_p].get("open", false))):
					if m.air_gases.has(tp) and not m.air_gases.has(dst_p):
						gas_moves.append({"from": tp, "to": dst_p})
					var sf_t: String = str(m.surfaces.get(tp, ""))
					if sf_t in ["WET", "OIL", "ACID"] and int(m.liquid_volume.get(tp, 0)) >= 2 and m._get_elev(dst_p) <= m._get_elev(tp):
						var dst_sf: String = str(m.surfaces.get(dst_p, ""))
						if dst_sf == "" or dst_sf == sf_t:
							splash_moves.append({"from": tp, "to": dst_p, "kind": sf_t})

	for gm in gas_moves:
		var gf: Vector2i = gm["from"]
		var gt: Vector2i = gm["to"]
		if m.air_gases.has(gf) and not m.air_gases.has(gt):
			var g_spec: Variant = m.air_gases[gf]
			m.elemental.clear_air_gas(gf)
			m.air_gases[gt] = g_spec
			if m.elemental.has_method("sync_air_gas_visual"):
				m.elemental.sync_air_gas_visual(gt)

	# Strict Mass-Conserved Fluid Splash (-1 at source, +1 at outward destination!)
	for sm in splash_moves:
		var sf_from: Vector2i = sm["from"]
		var sf_to: Vector2i = sm["to"]
		var sk: String = str(sm["kind"])
		var cur_vol: int = int(m.liquid_volume.get(sf_from, 0))
		if str(m.surfaces.get(sf_from, "")) != sk or cur_vol < 2:
			continue
		var dst_cur: String = str(m.surfaces.get(sf_to, ""))
		if dst_cur != "" and dst_cur != sk:
			continue
		m.liquid_volume[sf_from] = cur_vol - 1
		m.surfaces[sf_to] = sk
		m.liquid_volume[sf_to] = int(m.liquid_volume.get(sf_to, 0)) + 1
		m._set_surface(sf_from, sk)
		m._set_surface(sf_to, sk)
		m._refresh_surface_neighbors(sf_to)
		res["splashed_units"] = int(res["splashed_units"]) + 1

	return res

func register_flood_current(origin: Vector2i, flow_dir: Vector2i, length: int = 3, duration: float = 2.8, liquid_kind: String = "WET") -> void:
	if m == null or flow_dir == Vector2i.ZERO:
		return
	var tiles: Array[Vector2i] = []
	for step_i in range(maxi(1, length)):
		var tp: Vector2i = origin + flow_dir * step_i
		if tp.x <= 0 or tp.y <= 0 or tp.x >= m.map_w - 1 or tp.y >= m.map_h - 1:
			break
		if m.walls.has(tp) or (m.doors.has(tp) and not bool(m.doors[tp].get("open", false))):
			break
		tiles.append(tp)
		if m.chasms.has(tp):
			break
	if tiles.is_empty():
		return
	if active_flood_currents.size() >= 8:
		active_flood_currents.pop_front()
	active_flood_currents.append({
		"origin": origin,
		"dir_v": Vector2(float(flow_dir.x), float(flow_dir.y)).normalized(),
		"tiles": tiles,
		"timer": duration,
		"max_timer": duration,
		"kind": liquid_kind,
	})

func _step_flood_currents(sim_dt: float) -> void:
	if sim_dt <= 0.0:
		return
	# Collect active temporary rupture currents + permanent Waterfall landing currents!
	var live_streams: Array[Dictionary] = []
	for i in range(active_flood_currents.size() - 1, -1, -1):
		var fc: Dictionary = active_flood_currents[i]
		fc["timer"] = float(fc.get("timer", 0.0)) - sim_dt
		if float(fc["timer"]) <= 0.0:
			active_flood_currents.remove_at(i)
		else:
			live_streams.append(fc)
	for wf_k in m.waterfall_nodes.keys():
		var wf: Dictionary = m.waterfall_nodes[wf_k]
		var hp_w: Vector2i = wf.get("high_p", Vector2i.ZERO)
		var lp_w: Vector2i = wf.get("low_p", Vector2i.ZERO)
		if hp_w != lp_w:
			var wf_d: Vector2 = Vector2(float(lp_w.x - hp_w.x), float(lp_w.y - hp_w.y)).normalized()
			live_streams.append({"dir_v": wf_d, "tiles": [lp_w], "timer": 1.0, "max_timer": 1.0, "kind": str(wf.get("kind", "WET")), "waterfall": true})
	for ent in m.entities:
		ent["in_flood_current"] = false
	if live_streams.is_empty():
		return
	for ent in m.entities:
		if int(ent.get("hp", 0)) <= 0 or m._is_immovable(ent):
			continue
		if float(ent.get("stasis_timer", 0.0)) > 0.0 or float(ent.get("height_z", 0.0)) > 0.14:
			continue
		var ep: Vector2i = ent["pos"]
		var is_p: bool = (ent == m.player_ent)
		for st in live_streams:
			var st_tiles: Array = st["tiles"]
			if not st_tiles.has(ep):
				continue
			var dir_v: Vector2 = st["dir_v"]
			var decay_f: float = clampf(float(st["timer"]) / maxf(0.1, float(st["max_timer"])), 0.45, 1.0)
			var base_a: float = 135.0 if is_p else (260.0 if bool(st.get("waterfall", false)) else 460.0)
			var push_a: float = (base_a * decay_f) / maxf(0.85, get_entity_mass(ent))
			var cur_v: Vector2 = ent.get("vel", Vector2.ZERO)
			var new_v: Vector2 = cur_v + dir_v * push_a * sim_dt
			if new_v.length() > (155.0 if is_p else 255.0):
				new_v = new_v.normalized() * (155.0 if is_p else 255.0)
			ent["vel"] = new_v
			ent["in_flood_current"] = true
			if not is_p:
				ent["launch_source"] = "FLOOD"
			break

func impulse_chandelier(ch: Dictionary, dir_2d: Vector2, power: float = 1.8) -> void:
	if ch.is_empty() or bool(ch.get("dropped", false)) or dir_2d.length_squared() < 0.0001:
		return
	var d_n: Vector2 = dir_2d.normalized()
	var sv: Vector2 = ch.get("swing_vel", Vector2.ZERO)
	sv += d_n * power
	if sv.length() > 4.2:
		sv = sv.normalized() * 4.2
	ch["swing_vel"] = sv
	if not ch.has("swing_ang"):
		ch["swing_ang"] = Vector2.ZERO

func _step_pendulums(sim_dt: float) -> void:
	if sim_dt <= 0.0 or m.chandeliers.is_empty():
		return
	for ch in m.chandeliers:
		if bool(ch.get("dropped", false)):
			continue
		var ang: Vector2 = ch.get("swing_ang", Vector2.ZERO)
		var sv: Vector2 = ch.get("swing_vel", Vector2.ZERO)
		# Airborne launched bodies passing overhead physically clip & swing the hanging chandelier!
		var chw: Vector2 = _tile_center(ch["pos"])
		for ent in m.entities:
			if ent == m.player_ent or int(ent.get("hp", 0)) <= 0:
				continue
			if float(ent.get("height_z", 0.0)) > 0.25:
				var ew: Vector2 = ent.get("wpos", Vector2.ZERO)
				var ev: Vector2 = ent.get("vel", Vector2.ZERO)
				if ev.length() > 140.0 and ew.distance_to(chw) <= 34.0:
					sv += ev.normalized() * 1.45 * sim_dt * 10.0
		if ang.length_squared() > 0.00001 or sv.length_squared() > 0.00001:
			# Damped 2D harmonic spring pendulum (alpha = -9.2 * ang - 1.15 * vel)
			var acc: Vector2 = -9.2 * ang - 1.15 * sv
			sv += acc * sim_dt
			ang += sv * sim_dt
			if ang.length() > 0.72:
				ang = ang.normalized() * 0.72
				sv *= 0.65
			if ang.length() < 0.004 and sv.length() < 0.01:
				ang = Vector2.ZERO
				sv = Vector2.ZERO
			ch["swing_ang"] = ang
			ch["swing_vel"] = sv

func _sync_entity_visual(ent: Dictionary, dt: float) -> void:
	var raw_node: Variant = ent.get("node")
	if not is_instance_valid(raw_node):
		return
	var node: Node2D = raw_node
	var wpos: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
	var el: int = m._get_elev(ent["pos"])
	var target_ey: float = m._elev_y_offset(el)
	var cur_ey: float = float(ent.get("visual_elev_y", target_ey))
	cur_ey = lerpf(cur_ey, target_ey, minf(1.0, dt * 14.0))
	ent["visual_elev_y"] = cur_ey

	# Vertical jump arc on ledge drops (triggers tactile knee-bend compression on touchdown!)
	var jz: float = float(ent.get("elev_jump_z", 0.0))
	var jvz: float = float(ent.get("elev_jump_vz", 0.0))
	if jz > 0.0 or jvz > 0.0:
		jz += jvz * dt
		jvz -= 560.0 * dt
		if jz <= 0.0:
			jz = 0.0
			jvz = 0.0
			if is_instance_valid(ent.get("rig3d")):
				(ent["rig3d"] as CharacterRig3D).play_land(0.95)
		ent["elev_jump_z"] = jz
		ent["elev_jump_vz"] = jvz

	# Keep root node on pure ground plane for accurate Y-sorting in front of North walls,
	# while vis_root applies the vertical elevation lift & jump arc!
	var raw_vis: Variant = ent.get("vis_root")
	if is_instance_valid(raw_vis):
		node.position = wpos
		(raw_vis as Node2D).position = Vector2(0.0, cur_ey - jz)
	else:
		node.position = Vector2(wpos.x, wpos.y + cur_ey - jz)
	var depth_sc: float = 1.05 if el >= 2 else (0.94 if el <= 0 else 1.0)
	node.scale = node.scale.lerp(Vector2(depth_sc, depth_sc), minf(1.0, dt * 10.0))

# ------------------------------------------------------------------------------
# Player Active Combat Verbs: Universal Jump, Melee Cleave + Parry, Dark Messiah Kick, Lure, Interact, Instant Spells
# ------------------------------------------------------------------------------

func _get_hovered_platform_jump_dir(pw: Vector2, move_in: Vector2) -> Vector2:
	if m == null or m.obstacles.is_empty() or move_in.length_squared() <= 0.01:
		return Vector2.ZERO
	var to_aim: Vector2 = aim_world - pw
	var aim_d2: float = to_aim.length_squared()
	if aim_d2 < 24.0 * 24.0 or aim_d2 > 260.0 * 260.0:
		return Vector2.ZERO
	var z_prec: float = _get_zoom_precision_factor()
	var to_aim_n: Vector2 = to_aim / sqrt(aim_d2)
	if to_aim_n.dot(move_in) < lerpf(0.55, 0.38, z_prec):
		return Vector2.ZERO
	var cur_pid: String = str(m.player_ent.get("platform_id", ""))
	for ob_v in m.obstacles:
		if not (ob_v is Dictionary):
			continue
		var ob: Dictionary = ob_v as Dictionary
		if bool(ob.get("destroyed", false)):
			continue
		var ok: String = str(ob.get("kind", ""))
		if not (ok in ["RAIL_SHUTTLE", "SAW_TRACK", "FORGE_HOIST"]):
			continue
		if cur_pid != "" and str(ob.get("id", "")) == cur_pid:
			continue
		var plat_w: Vector2 = ob.get("plat_wpos", ob.get("saw_wpos", _tile_center(ob.get("pos", Vector2i.ZERO)))) as Vector2
		var half_px: float = maxf(float(ob.get("plat_radius", 24.0)), 22.0) + 5.0 + z_prec * 12.0
		if absf(aim_world.x - plat_w.x) <= half_px and absf(aim_world.y - plat_w.y) <= half_px:
			return to_aim_n
	return Vector2.ZERO

func trigger_jump(move_in_override: Vector2 = Vector2.ZERO) -> void:
	if m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return
	var buf_win_j: float = float(CombatFootsiesScript.BALANCE["input_buffer_ttl"])
	var in_hitstop_j: bool = (m.hitstop_timer > 0.0001)
	if is_player_airborne():
		# Never allow mid-air double-jumping; allow tight landing buffer only if about to touch down!
		if not _draining_input_buffer and footsies != null and player_arc_vel_z < 0.0 and player_arc_height_z <= 0.16:
			footsies.queue_input("JUMP")
		return
	if jump_cd > 0.0:
		if footsies != null and footsies.can_hit_cancel_into("JUMP") and jump_cd <= 0.10:
			footsies.consume_hit_cancel()
			jump_cd = 0.0
			_active_swing_lock_t = 0.0
			_last_swing_verb = ""
		else:
			if not _draining_input_buffer and footsies != null and (jump_cd <= buf_win_j or in_hitstop_j):
				footsies.queue_input("JUMP")
			return
	elif footsies != null and footsies.can_hit_cancel_into("JUMP"):
		footsies.consume_hit_cancel()
		_active_swing_lock_t = 0.0
		_last_swing_verb = ""

	var move_in := Vector2.ZERO
	if move_in_override.length_squared() > 0.001:
		move_in = move_in_override
	elif m.is_sandbox_mode and m.sandbox != null and m.sandbox.is_demo_active():
		move_in = m.sandbox.get_demo_move_input()
	else:
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): move_in.y -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): move_in.y += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): move_in.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): move_in.x += 1.0
	var raw_move_in_j := move_in.normalized() if move_in.length_squared() > 0.001 else Vector2.ZERO
	if is_wasd_latch_active() and raw_move_in_j.length_squared() > 0.001 and raw_move_in_j.dot(_wasd_latch_raw_key) >= 0.85:
		move_in = _wasd_latch_world_vec
	elif move_in.length_squared() > 0.001:
		move_in = move_in.normalized()
		if move_in_override.length_squared() <= 0.001 and not (m.is_sandbox_mode and m.sandbox != null and m.sandbox.is_demo_active()):
			if m.diorama_3d != null and m.diorama_3d.active:
				var cam_yaw_mv: float = float(m.diorama_3d.get("_cam_yaw_deg"))
				if absf(cam_yaw_mv) > 0.05:
					var yr_mv: float = deg_to_rad(cam_yaw_mv)
					var cy_mv: float = cos(yr_mv)
					var sy_mv: float = sin(yr_mv)
					move_in = Vector2(move_in.x * cy_mv + move_in.y * sy_mv, -move_in.x * sy_mv + move_in.y * cy_mv)

	var p: Dictionary = m.player_ent
	var pw: Vector2 = p.get("wpos", _tile_center(p["pos"]))
	var origin_tile: Vector2i = p["pos"]
	var vel: Vector2 = p.get("vel", Vector2.ZERO)
	var cur_spd: float = vel.length()
	var base_spd: float = float(_pstat("move_speed", PLAYER_SPEED))
	var stand_vz: float = float(CombatFootsiesScript.BALANCE["jump_vel_z_stand"])
	var run_vz: float = float(CombatFootsiesScript.BALANCE["jump_vel_z_run"])
	var max_stride_spd: float = base_spd * float(CombatFootsiesScript.BALANCE["momentum_stride_cap"])

	if not m.chasms.has(origin_tile) and not m.walls.has(origin_tile):
		jump_last_safe_pos = pw
		jump_last_safe_tile = origin_tile

	var jump_face_i := Vector2i.ZERO
	if cur_spd < 20.0 and move_in.length_squared() < 0.01:
		# Standing straight-up vertical jump (zero horizontal burst, zero i-frames!)
		jump_from_standstill = true
		jump_launch_speed = 0.0
		_jump_aim_locked_dir = Vector2.ZERO
		p["vel"] = Vector2.ZERO
		player_arc_vel_z = stand_vz
	else:
		# Momentum Jump: when WASD input is held, launch cleanly along move_in — OR along exact 360-deg cursor
		# direction (and lock air-steer onto that line!) whenever aiming at a live moving platform or chasm tile within ~56 deg!
		# When no directional input is held, keep current ground velocity cleanly.
		jump_from_standstill = false
		_jump_aim_locked_dir = Vector2.ZERO
		var tap_min_spd: float = base_spd * float(CombatFootsiesScript.BALANCE["jump_stand_tap_speed_ratio"])
		var launch_v: Vector2 = vel
		if move_in.length_squared() > 0.01:
			var launch_dir: Vector2 = move_in
			var aim_is_live: bool = (not _mouse_aim_locked_until_move) or (aim_world.distance_squared_to(_spawn_default_aim_world) >= 1.0)
			var to_aim: Vector2 = aim_world - pw
			var aim_d2: float = to_aim.length_squared()
			if aim_is_live and aim_d2 >= 24.0 * 24.0:
				var to_aim_n: Vector2 = to_aim / sqrt(aim_d2)
				var plat_aim_dir: Vector2 = _get_hovered_platform_jump_dir(pw, move_in)
				var aim_tp: Vector2i = _world_to_tile(aim_world)
				var aim_in_bounds: bool = (aim_tp.x >= 0 and aim_tp.y >= 0 and aim_tp.x < m.map_w and aim_tp.y < m.map_h)
				var aim_over_chasm: bool = aim_in_bounds and _is_tile_chasm_or_dyn(aim_tp) and to_aim_n.dot(move_in) >= 0.55
				if plat_aim_dir.length_squared() > 0.01 or aim_over_chasm:
					launch_dir = to_aim_n
					_jump_aim_locked_dir = launch_dir
			launch_v = launch_dir * maxf(cur_spd, tap_min_spd)
		var l_spd: float = launch_v.length()
		if l_spd > max_stride_spd:
			launch_v = launch_v.normalized() * max_stride_spd
			l_spd = max_stride_spd
		p["vel"] = launch_v
		jump_launch_speed = l_spd
		var spd_frac: float = clampf(l_spd / maxf(base_spd * 1.10, 1.0), 0.0, 1.0)
		player_arc_vel_z = lerpf(stand_vz, run_vz, spd_frac)
		if l_spd > 4.0:
			var l_dir: Vector2 = launch_v / l_spd
			jump_face_i = Vector2i(signi(int(round(l_dir.x))), signi(int(round(l_dir.y))))

	var active_pid_j: String = str(p.get("platform_id", ""))
	var takeoff_deck_z: float = float(p.get("platform_deck_z", 0.0)) if active_pid_j != "" else 0.0
	if active_pid_j != "":
		p["platform_jump_active"] = true
		p["platform_jump_y3"] = float(p.get("platform_base_y3", _elev_to_y3(m._get_elev(origin_tile))))
		p["platform_id"] = ""
		p["platform_deck_z"] = 0.0
	else:
		p["platform_jump_active"] = false
		p["platform_jump_y3"] = _elev_to_y3(m._get_elev(origin_tile))
	jump_takeoff_deck_z = takeoff_deck_z
	player_arc_height_z = takeoff_deck_z + 0.02
	_jump_peak_z = player_arc_height_z
	p["height_z"] = player_arc_height_z
	p["air_above_deck_z"] = 0.02
	jump_active = true
	jump_crossed_chasm = false
	jump_land_settle_t = 0.0
	jump_cd = float(_pstat("jump_cd", JUMP_COOLDOWN))
	_add_inertia_burst(22.0, 0.70)

	var orig_surf: String = "" if active_pid_j != "" else str(m.surfaces.get(origin_tile, ""))
	if orig_surf == "WET":
		m._spawn_water_splash(pw, false, false)
	else:
		if m.diorama_3d != null and m.diorama_3d.active and orig_surf != "ICE" and orig_surf != "OIL":
			m.diorama_3d.spawn_skid_dust_3d(pw, 1, 0.36)
		else:
			m._spawn_footstep_dust(pw + Vector2(0.0, 10.0 + float(p.get("visual_elev_y", 0.0))))
	if m.sfx != null:
		m.sfx.play("jump_takeoff", -9.0)
		if not jump_from_standstill and jump_launch_speed >= base_spd * 0.72:
			m.sfx.play_cue("dash_whip", pw, {"spatial": false, "intensity": clampf(jump_launch_speed / maxf(base_spd * 1.15, 1.0), 0.35, 1.0)})
		if orig_surf == "WET":
			m.sfx.play("step_water", -9.5, 1.14)

	if is_instance_valid(p.get("rig3d")):
		(p["rig3d"] as CharacterRig3D).play_jump(jump_face_i)
	if martial_combos != null:
		martial_combos.on_space_jump_launched()

func _stop_charge_coil_loop() -> void:
	if _charge_coil_loop_active and m != null and m.sfx != null:
		m.sfx.stop_loop("_charge_coil", 0.08)
	_charge_coil_loop_active = false

func append_combat_indicators(out: Array) -> void:
	if m == null or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return
	var pw: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
	var hz: float = float(m.player_ent.get("height_z", 0.0))
	var aim_n: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	if torvald_momentum >= 30.0:
		var frac: float = footsies.get_inertia_frac() if (footsies != null and footsies.has_method("get_inertia_frac")) else clampf(torvald_momentum / 100.0, 0.0, 1.0)
		var is_sup: bool = (torvald_momentum >= 65.0)
		out.append({
			"kind": "RING",
			"wpos": pw,
			"height_z": hz + 0.05,
			"radius_px": lerpf(24.0, 30.0, frac),
			"color": Color("#f59e0b") if is_sup else Color("#ea580c"),
			"alpha": 0.42 if is_sup else 0.34,
			"pulse": 0.85 if is_sup else 0.35,
		})
		if is_sup:
			out.append({
				"kind": "RING",
				"wpos": pw,
				"height_z": hz + 0.03,
				"radius_px": 46.0,
				"color": Color("#c2410c"),
				"alpha": 0.32,
				"pulse": 0.6,
			})
	if lmb_charging:
		if lmb_charge_t < 0.42:
			var u_c: float = clampf((lmb_charge_t - 0.16) / 0.26, 0.0, 1.0)
			out.append({
				"kind": "RING",
				"wpos": pw,
				"height_z": hz + 0.12,
				"radius_px": lerpf(58.0, 34.0, u_c),
				"color": Color("#f97316"),
				"alpha": 0.56,
				"pulse": 0.45,
			})
			out.append({
				"kind": "LINE",
				"from_w": pw,
				"to_w": pw + aim_n * 72.0,
				"color": Color("#fb923c"),
				"alpha": 0.52,
			})
		elif lmb_charge_t <= 0.62:
			out.append({
				"kind": "RING",
				"wpos": pw,
				"height_z": hz + 0.14,
				"radius_px": 38.0,
				"color": Color("#fef08a"),
				"alpha": 0.66,
				"pulse": 0.95,
			})
			out.append({
				"kind": "LINE",
				"from_w": pw,
				"to_w": pw + aim_n * 86.0,
				"color": Color("#fde047"),
				"alpha": 0.68,
			})
		else:
			out.append({
				"kind": "RING",
				"wpos": pw,
				"height_z": hz + 0.12,
				"radius_px": 40.0,
				"color": Color("#c2410c"),
				"alpha": 0.48,
				"pulse": 0.3,
			})

func on_lmb_pressed() -> void:
	if m == null or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return
	lmb_held = true
	lmb_charging = false
	lmb_charge_t = 0.0
	_lmb_sweet_glint_emitted = false

func on_lmb_released() -> void:
	if not lmb_held:
		return
	var held_t: float = lmb_charge_t
	var was_charging: bool = lmb_charging
	lmb_held = false
	lmb_charging = false
	lmb_charge_t = 0.0
	_lmb_sweet_glint_emitted = false
	_stop_charge_coil_loop()
	if was_charging and m != null and not m.player_ent.is_empty() and is_instance_valid(m.player_ent.get("rig3d")):
		(m.player_ent["rig3d"] as CharacterRig3D).stop_windup()
	if m != null and m.ui != null and m.ui.has_method("set_portrait_anticipation"):
		m.ui.set_portrait_anticipation(0.0)
	if m == null or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return
	if held_t < 0.16 and not was_charging:
		trigger_melee()
	else:
		var is_sweet: bool = (held_t >= 0.42 and held_t <= 0.62)
		trigger_charged_heavy(is_sweet)

func on_rmb_pressed() -> void:
	if m == null or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return
	if martial_combos != null and martial_combos.try_consume_rmb_press():
		return
	if guard_lockout_t > 0.0:
		if m.sfx != null:
			m.sfx.play("ui_error", -12.5)
		m._spawn_popup(m.player_ent["pos"], "GUARD LOCKED!", Color("#ef4444"))
		return
	guard_active = true
	guard_hold_t = 0.0
	if parry_cd <= 0.0:
		parry_window_t = 0.16 + warcry_parry_bonus_s
		parry_cd = 0.28
		if m.sfx != null:
			var pw_g: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
			m.sfx.play_at("shield_raise", pw_g, -10.5, 1.15)

func on_rmb_released() -> void:
	guard_active = false
	guard_hold_t = 0.0

func cast_direct_slot(slot_idx: int) -> bool:
	if m == null or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return false
	var bar_v: Variant = m.get("active_spell_bar")
	if not (bar_v is Array):
		return false
	var bar: Array = bar_v as Array
	if slot_idx < 0 or slot_idx >= bar.size():
		return false
	var entry_v: Variant = bar[slot_idx]
	if not (entry_v is Dictionary):
		return false
	var ab: Dictionary = entry_v as Dictionary
	if ab.is_empty():
		return false
	var prev_casts: int = int(m.spells_cast)
	cast_ability_instant(ab, false)
	return int(m.spells_cast) > prev_casts

func trigger_charged_heavy(is_sweet_spot: bool = false) -> void:
	if m == null or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return
	interrupt_action_channel("")
	var p: Dictionary = m.player_ent
	var pp: Vector2i = p["pos"]
	m.mark_player_acted(pp, 2)
	var pw: Vector2 = p.get("wpos", _tile_center(pp))
	var aim_n: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	var dir_i := Vector2i(signi(int(round(aim_n.x))), signi(int(round(aim_n.y))))
	var hero_m_cd: float = float(_pstat("melee_cd", MELEE_COOLDOWN))
	var hero_m_reach: float = float(_pstat("melee_reach", MELEE_REACH)) + (20.0 if is_sweet_spot else 12.0)
	var hero_m_dmg: int = int(_pstat("melee_dmg_bonus", 0)) + (4 if _ram_cleave_prime_t > 0.0 else 0)
	var hero_m_kb: float = float(_pstat("melee_knockback", 165.0)) * (1.58 if is_sweet_spot else 1.32)
	var hero_bs_mult: float = float(_pstat("backstab_mult", 2.0))
	var m_quirk: String = str(_pstat("quirk_id", ""))
	var atk_foot_h: Dictionary = get_footing_modifiers(p)
	var atk_mult_h: float = float(atk_foot_h.get("atk_mult", 1.0))
	var rec_mult_h: float = float(atk_foot_h.get("rec_mult", 1.0))
	melee_cd = hero_m_cd * (1.15 if is_sweet_spot else 1.28) * rec_mult_h
	_fp_swing_heavy = true
	_fp_swing_dur = 0.34
	_fp_swing_t = _fp_swing_dur

	# Consume Physical Inertia Burst for charged heavy lunge!
	var pi_res: Dictionary = {}
	var pi_triggered: bool = false
	var pi_frac: float = footsies.get_inertia_frac() if (footsies != null and footsies.has_method("get_inertia_frac")) else clampf(torvald_momentum / 100.0, 0.0, 1.0)
	var pi_dmg_bonus: int = 0
	var pi_kb_mult: float = 1.0
	var pi_poise_mult: float = 1.0
	var pi_force_bonus: int = 0
	if footsies != null and footsies.has_method("consume_physical_inertia"):
		pi_res = footsies.consume_physical_inertia()
		_mirror_inertia()
		pi_triggered = bool(pi_res.get("triggered", false))
		if pi_triggered:
			pi_frac = float(pi_res.get("frac", pi_frac))
			pi_dmg_bonus = int(pi_res.get("dmg_bonus", 0))
			pi_kb_mult = float(pi_res.get("kb_mult", 1.0))
			pi_poise_mult = float(pi_res.get("poise_mult", 1.0))
			pi_force_bonus = int(pi_res.get("force_bonus", 0))

	# Forward lunge step!
	var lunge_px: float = 34.0 if is_sweet_spot else 24.0
	var new_pw: Vector2 = _move_body_with_tile_collision(p, pw, aim_n * lunge_px, false)
	p["wpos"] = new_pw
	p["pos"] = _world_to_tile(new_pw)
	pw = new_pw
	pp = p["pos"]

	var pi_super_h: bool = pi_triggered and bool(pi_res.get("supercharged", false))
	var hcol: Color = Color("#fef08a") if is_sweet_spot else Color("#fb923c")
	if is_instance_valid(p.get("rig3d")):
		var r3_h: CharacterRig3D = p["rig3d"] as CharacterRig3D
		r3_h.stop_windup()
		r3_h.face_vector(aim_n)
		r3_h.play_heavy_attack(dir_i, is_sweet_spot)
	if m.ui != null and m.ui.has_method("trigger_portrait_expression"):
		m.ui.trigger_portrait_expression("HEAVY_ATTACK", 1.25 if is_sweet_spot else 1.05, aim_n.x)
	_spawn_cleave_arc_fx(pw + Vector2(0.0, float(p.get("visual_elev_y", 0.0))), aim_n, hcol, (hero_m_reach / 72.0) * 1.28)
	if m.diorama_3d != null and m.diorama_3d.active:
		if m.diorama_3d.has_method("spawn_heavy_slam_3d"):
			m.diorama_3d.spawn_heavy_slam_3d(pw, aim_n, is_sweet_spot, pi_super_h)
		else:
			m.diorama_3d.spawn_melee_slash_3d(pw, aim_n, hcol, (hero_m_reach / 72.0) * 1.28)
		if pi_triggered and m.diorama_3d.has_method("spawn_inertia_discharge_3d"):
			m.diorama_3d.spawn_inertia_discharge_3d(pw, aim_n, pi_super_h)
	m._spawn_hit_sparks(_world_to_tile(pw + aim_n * 42.0), hcol, 16 if is_sweet_spot else 10)
	if _get_player_weapon_cat() == "MAUL" and (_is_iron_deck_surface_at(pw) or _is_iron_deck_surface_at(pw + aim_n * 42.0)):
		_spawn_maul_scrape_sparks_trace(pw + aim_n * 10.0, pw + aim_n * 54.0, 14 if is_sweet_spot else 10)
	if is_sweet_spot:
		_spawn_impact_flash_55ms_at(pw + aim_n * 42.0, 3.8, 0.95)
		_spawn_directional_spark_fan_at(pw + aim_n * 42.0, aim_n, 18, true, 0.92)
		p["combat_soot"] = minf(1.0, float(p.get("combat_soot", 0.0)) + 0.14)
		p["combat_ember_grime"] = minf(1.0, float(p.get("combat_ember_grime", 0.0)) + 0.18)
	if pi_triggered:
		m._spawn_popup(pp, "⚡ SUPERCHARGED HEAVY!" if pi_super_h else "⚡ INERTIA HEAVY!", Color("#fef08a") if pi_super_h else Color("#fb923c"))
	m.trigger_directional_camera_impulse(aim_n, 2.2)
	if m.sfx != null:
		m.sfx.play_weapon_whoosh(_get_player_weapon_cat(), pw, 1.0 if is_sweet_spot else 0.85)
		m.sfx.play_effort(_get_active_hero_id(), "hvy", pw)

	var hit_any_h: bool = false
	var consumed_riposte: bool = false
	var base_poise_h: float = (22.0 if is_sweet_spot else 14.0) * pi_poise_mult
	var hero_data_h: Dictionary = _get_hero_data()
	var hero_lvl_h: int = _get_hero_level()
	for ent in m.entities.duplicate():
		if ent == p or int(ent.get("hp", 0)) <= 0:
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var to_e: Vector2 = ew - pw
		var dist: float = to_e.length()
		if dist > hero_m_reach + float(ent.get("radius", 14.0)):
			continue
		if dist > 18.0 and to_e.normalized().dot(aim_n) < 0.16:
			continue
		if absi(m._get_elev(pp) - m._get_elev(ent["pos"])) >= 2 or not _has_world_los(pw, ew):
			continue
		if ent.get("kind") == "MONSTER":
			hit_any_h = true
			# Charged Heavy cracks Shield-Warden frontal guard!
			var guard_cracked_h: bool = false
			if ent.has("shield_dir"):
				guard_cracked_h = true
				ent["_saved_shield_dir"] = ent["shield_dir"]
				ent.erase("shield_dir")
				ent["armor_crack_timer"] = maxf(float(ent.get("armor_crack_timer", 0.0)), 4.0)
				ent["temp_armor_shred"] = maxi(2, int(ent.get("temp_armor_shred", 1)))
				m._spawn_popup(ent["pos"], "🛡 GUARD CRACKED!", Color("#fbbf24"))
				if m.sfx != null:
					m.sfx.play_at("shield_block", ew, -4.5, 0.78)
			var m_hs_h: Dictionary = _apply_footsies_hit_state("HEAVY_MELEE", ent, aim_n)
			var hg_h: Dictionary = get_high_ground_modifiers(m._get_elev(pp), m._get_elev(ent["pos"]))
			var def_foot_h: Dictionary = get_footing_modifiers(ent)
			var dmg_scale_h: float = atk_mult_h * float(hg_h["dmg_mult"]) * float(def_foot_h["dmg_taken_mult"])
			var is_unwary_h: bool = str(ent.get("alert", "HOSTILE")) in ["UNWARY", "INVESTIGATING"]
			var is_stagger_h: bool = (float(ent.get("stagger_timer", 0.0)) > 0.0)
			var is_riposte_h: bool = (_last_parry_riposte_t > 0.0)
			var is_smoke_h: bool = (m._has_passive("SHADOW_RIME") and (str(m.surfaces.get(pp, "")) in ["SMOKE", "STEAM"] or str(m.surfaces.get(ent["pos"], "")) in ["SMOKE", "STEAM"]))
			var roll_h: Dictionary = CombatMathScript.roll_player_melee_damage(m.rng, hero_data_h, p, ent, {
				"melee_dmg_bonus": hero_m_dmg,
				"inertia_frac": pi_frac,
				"inertia_dmg_bonus": pi_dmg_bonus,
				"heavy_mult": 1.55 if is_sweet_spot else 1.28,
				"footsies_bonus_dmg": int(m_hs_h.get("bonus_dmg", 0)),
				"effective_armor": _get_effective_enemy_armor(ent),
				"dmg_scale": dmg_scale_h,
				"is_unwary": is_unwary_h,
				"is_sweet_spot": is_sweet_spot,
				"is_punish_stagger": is_stagger_h,
				"is_parry_riposte": is_riposte_h,
				"is_smoke_crit": is_smoke_h,
				"skill_crit_mult": hero_bs_mult,
				"hero_level": hero_lvl_h,
			})
			if is_riposte_h:
				consumed_riposte = true
			var armor_dented_h: bool = bool(roll_h.get("armor_dent", false))
			if armor_dented_h:
				ent["armor_crack_timer"] = maxf(float(ent.get("armor_crack_timer", 0.0)), 3.5)
				ent["temp_armor_shred"] = maxi(1, int(ent.get("temp_armor_shred", 1)))
			var hit_d_h: Vector2 = (ew - pw).normalized() if ew.distance_squared_to(pw) > 4.0 else aim_n
			if guard_cracked_h or armor_dented_h:
				_spawn_impact_flash_55ms_at(ew, 3.6 if guard_cracked_h else 3.2, 0.95)
				_spawn_directional_spark_fan_at(ew, hit_d_h, 18 if guard_cracked_h else 14, true, 0.95)
				ent["combat_soot"] = minf(1.0, float(ent.get("combat_soot", 0.0)) + 0.25)
				ent["combat_ember_grime"] = minf(1.0, float(ent.get("combat_ember_grime", 0.0)) + 0.32)
			elif is_sweet_spot:
				_spawn_directional_spark_fan_at(ew, hit_d_h, 16, true, 0.95)
			_trigger_rig_impact_recoil(ent.get("rig3d"), hit_d_h, 1.35 if is_sweet_spot else 1.10)
			var dmg_h: int = int(roll_h.get("damage", 1))
			var crit_h: bool = bool(roll_h.get("is_crit", false))
			var lbl_h: String = str(roll_h.get("label", "-%d" % dmg_h))
			if pi_triggered and is_sweet_spot:
				lbl_h = "⚡ " + lbl_h
			var kael_ha_h: bool = _is_overseer_kael(ent) and bool(ent.get("hyper_armor", false))
			if kael_ha_h and not is_sweet_spot:
				dmg_h = maxi(1, int(round(float(dmg_h) * 0.45)))
				lbl_h = "🛡 CRUST -%d" % dmg_h
			ent["alert"] = "HOSTILE"
			ent["ai_state"] = "CHASE"
			ent["idle_activity"] = ""
			ent["damaged_by_player_weapon"] = true
			m._update_alert_badge(ent)
			m._spawn_hit_sparks(ent["pos"], Color("#94a3b8") if kael_ha_h else hcol, 20 if is_sweet_spot else 12)
			m._damage_entity(ent, dmg_h, Color("#94a3b8") if kael_ha_h else (hcol if crit_h else Color("#fb923c")), lbl_h, not kael_ha_h)
			if int(ent.get("hp", 0)) > 0 and not kael_ha_h:
				var p_dmg_tot: float = base_poise_h + float(roll_h.get("poise_bonus", 0))
				apply_poise_damage(ent, p_dmg_tot, aim_n)
				trigger_air_intercept(ent, "MELEE")
				if int(ent.get("hp", 0)) > 0:
					var kb_v: Vector2 = aim_n * (hero_m_kb * atk_mult_h * float(hg_h["kb_mult"]) * float(m_hs_h.get("impulse_mult", 1.0)) * pi_kb_mult)
					apply_impulse(ent, kb_v, 4 + pi_force_bonus + (1 if is_sweet_spot else 0))
			elif int(ent.get("hp", 0)) <= 0:
				refund_focus(20.0)
		elif ent.get("kind") == "PROP":
			hit_any_h = true
			if str(ent.get("prop_kind", "")) == "CRUMBLING_PILLAR":
				m._collapse_pillar(ent, dir_i if dir_i != Vector2i.ZERO else Vector2i(1, 0))
				_add_inertia_burst(30.0, 0.75)
			elif m.destruct != null:
				m.destruct.damage_prop(ent, 18 if is_sweet_spot else 12, "HEAVY_KINETIC", dir_i)

	# Crack/breach walls & doors in front of heavy cleave!
	for d_chk in [38.0, 56.0]:
		var w_tp_h: Vector2i = _world_to_tile(pw + aim_n * d_chk)
		if m.walls.has(w_tp_h):
			hit_any_h = true
			if str(m.walls.get(w_tp_h, "")) == "CRACKED_WALL":
				m._breach_cracked_wall(w_tp_h)
				m.combo.register_link("HEAVY BREACH!")
			elif m.destruct != null:
				m.destruct.damage_wall_at(w_tp_h, 24 if is_sweet_spot else 14, "HEAVY_KINETIC", dir_i)
			break
		elif m.doors.has(w_tp_h) and not bool(m.doors[w_tp_h].get("open", false)):
			hit_any_h = true
			if is_sweet_spot or m_quirk == "EARTHBREAKER":
				m.doors[w_tp_h]["barred"] = false
				m._toggle_door(w_tp_h, true)
			elif m.destruct != null:
				m.destruct.damage_door_at(w_tp_h, 18, "HEAVY_KINETIC", dir_i)
			break

	if consumed_riposte:
		_last_parry_riposte_t = 0.0
	if _ram_cleave_prime_t > 0.0:
		_ram_cleave_prime_t = 0.0
	if hit_any_h:
		m.trigger_hitstop(0.050 if is_sweet_spot else 0.036)
		m.trigger_directional_camera_impulse(aim_n, 5.4 if is_sweet_spot else 4.0)
		m.combo.register_link("SWEET-SPOT HEAVY!" if is_sweet_spot else "CHARGED HEAVY!")
		if is_sweet_spot:
			_play_torvald_combat_voice("torvald_slam_01", pw)
		m.alert_noise_grid(pp, 7.0)
		_trigger_rig_impact_recoil(p.get("rig3d"), -aim_n, 1.35 if is_sweet_spot else 1.15)
		if footsies != null:
			footsies.open_hit_cancel("HEAVY_MELEE")
			footsies.open_move_cancel()
	else:
		_active_swing_lock_t = 0.24 * rec_mult_h
		_last_swing_verb = "HEAVY_MELEE"

func trigger_melee() -> void:
	if m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return
	interrupt_action_channel("")
	m.mark_player_acted(m.player_ent["pos"], 1)
	var buf_win_m: float = float(CombatFootsiesScript.BALANCE["input_buffer_ttl"])
	var in_hitstop_m: bool = (m.hitstop_timer > 0.0001)
	if martial_combos != null and martial_combos.can_bypass_melee_cd_for_finisher():
		if martial_combos.try_consume_melee_press():
			return
	if melee_cd > 0.0:
		# NEVER allow MELEE -> MELEE hit-cancel spam; buffer cleanly within 115ms or active hitstop!
		if not _draining_input_buffer and footsies != null and (melee_cd <= buf_win_m or in_hitstop_m):
			footsies.queue_input("MELEE")
		return
	if martial_combos != null and martial_combos.try_consume_melee_press():
		return
	var hero_m_cd: float = float(_pstat("melee_cd", MELEE_COOLDOWN))
	var hero_m_reach: float = float(_pstat("melee_reach", MELEE_REACH))
	var hero_m_dmg: int = int(_pstat("melee_dmg_bonus", 0))
	var hero_m_kb: float = float(_pstat("melee_knockback", 165.0))
	var hero_bs_mult: float = float(_pstat("backstab_mult", 2.0))
	var hero_parry_mult: float = float(_pstat("parry_reach_mult", 1.0))
	var hero_cleave_col: Color = _pstat("cleave_color", Color("#fde047"))
	var m_quirk: String = str(_pstat("quirk_id", ""))
	var pi_res_m: Dictionary = {}
	var pi_triggered_m: bool = false
	var pi_super_m: bool = false
	var pi_frac_m: float = footsies.get_inertia_frac() if (footsies != null and footsies.has_method("get_inertia_frac")) else clampf(torvald_momentum / 100.0, 0.0, 1.0)
	var pi_dmg_bonus_m: int = 0
	var pi_kb_mult_m: float = 1.0
	var pi_poise_mult_m: float = 1.0
	var pi_force_bonus_m: int = 0
	if footsies != null and footsies.has_method("consume_physical_inertia"):
		pi_res_m = footsies.consume_physical_inertia()
		_mirror_inertia()
		pi_triggered_m = bool(pi_res_m.get("triggered", false))
		if pi_triggered_m:
			pi_super_m = bool(pi_res_m.get("supercharged", false))
			pi_frac_m = float(pi_res_m.get("frac", pi_frac_m))
			pi_dmg_bonus_m = int(pi_res_m.get("dmg_bonus", 0))
			pi_kb_mult_m = float(pi_res_m.get("kb_mult", 1.0))
			pi_poise_mult_m = float(pi_res_m.get("poise_mult", 1.0))
			pi_force_bonus_m = int(pi_res_m.get("force_bonus", 0))
			hero_m_kb *= pi_kb_mult_m
	var p: Dictionary = m.player_ent
	var atk_foot_m: Dictionary = get_footing_modifiers(p)
	var atk_mult_m: float = float(atk_foot_m.get("atk_mult", 1.0))
	var rec_mult_m: float = float(atk_foot_m.get("rec_mult", 1.0))
	var recoil_px_m: float = float(atk_foot_m.get("recoil_px", 0.0))
	melee_cd = hero_m_cd * rec_mult_m
	_fp_swing_heavy = false
	_fp_swing_dir = -_fp_swing_dir
	_fp_swing_dur = 0.24
	_fp_swing_t = _fp_swing_dur
	var pw: Vector2 = p.get("wpos", _tile_center(p["pos"]))
	if recoil_px_m > 0.0:
		p["vel"] = (p.get("vel", Vector2.ZERO) as Vector2) - aim_dir * recoil_px_m
	var dir_i := Vector2i(signi(int(round(aim_dir.x))), signi(int(round(aim_dir.y))))
	if is_instance_valid(p.get("rig3d")):
		(p["rig3d"] as CharacterRig3D).face_vector(aim_dir)
		(p["rig3d"] as CharacterRig3D).play_attack(dir_i)
	if m.ui != null:
		m.ui.trigger_portrait_expression("HEAVY_ATTACK" if m_quirk == "EARTHBREAKER" else "ATTACK", 1.0, aim_dir.x)
	_spawn_cleave_arc_fx(pw + Vector2(0.0, float(p.get("visual_elev_y", 0.0))), aim_dir, hero_cleave_col, hero_m_reach / 72.0)
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_melee_slash_3d(pw, aim_dir, Color("#fef08a") if pi_super_m else hero_cleave_col, (hero_m_reach / 72.0) * (1.14 if pi_triggered_m else 1.0))
		if pi_triggered_m and m.diorama_3d.has_method("spawn_inertia_discharge_3d"):
			m.diorama_3d.spawn_inertia_discharge_3d(pw, aim_dir, pi_super_m)
	var wcat_m: String = _get_player_weapon_cat()
	if wcat_m == "MAUL" and (_is_iron_deck_surface_at(pw) or _is_iron_deck_surface_at(pw + aim_dir * 38.0)):
		var side_m := Vector2(-aim_dir.y, aim_dir.x)
		_spawn_maul_scrape_sparks_trace(pw + aim_dir * 24.0 - side_m * 24.0, pw + aim_dir * 38.0 + side_m * 24.0, 10)
	if pi_triggered_m:
		m._spawn_popup(p["pos"], "⚡ SUPERCHARGED!" if pi_super_m else "⚡ INERTIA CLEAVE!", Color("#fef08a") if pi_super_m else Color("#fb923c"))
		m.trigger_hitstop(0.016)
	var is_heavy_m_swing: bool = (m_quirk == "EARTHBREAKER")
	if m.sfx != null:
		m.sfx.play_weapon_whoosh(wcat_m, pw, 0.85 if is_heavy_m_swing else 0.60)
		m.sfx.play_effort(_get_active_hero_id(), "hvy" if is_heavy_m_swing else "atk", pw)
		if atk_mult_m < 0.9:
			m.sfx.play_at("footing_slip", pw, -9.5)

	# 1) PARRY / DEFLECT incoming enemy projectiles within cleave arc (Universal PERFECT PARRY! Chains + Normal Parry!)
	var parried_any: bool = false
	var perfect_parry_any: bool = false
	var perfect_parry_reset_cd: bool = false
	var parry_reach: float = (hero_m_reach + 16.0) * hero_parry_mult
	var parry_min_dot: float = -0.05 if hero_parry_mult >= 1.35 else 0.25
	for proj in projectiles:
		var pr_w: Vector2 = proj["wpos"]
		var to_pr: Vector2 = pr_w - pw
		var pr_dist: float = to_pr.length()
		if float(proj.get("stasis_timer", 0.0)) > 0.0:
			if pr_dist <= parry_reach and (pr_dist < 22.0 or to_pr.normalized().dot(aim_dir) >= parry_min_dot):
				var sh_p: int = int(proj.get("stasis_hits", 0)) + 1
				proj["stasis_hits"] = sh_p
				proj["stasis_stored_vel"] = aim_dir * clampf(540.0 + float(sh_p) * 140.0, 540.0, 960.0)
				proj["owner_kind"] = "PLAYER"
				_sync_projectile_stasis_arrow(proj)
				parried_any = true
				_fp_parry_flash_t = 0.28
				m.sfx.play_at("stasis_tick", pr_w, -6.5, minf(1.30, 1.0 + float(sh_p) * 0.10), true)
				m._spawn_hit_sparks(_world_to_tile(pr_w), Color("#fbbf24"), 12)
				m._spawn_popup(_world_to_tile(pr_w), "RAILGUN ×%d!" % sh_p, Color("#fbbf24"))
			continue
		if str(proj.get("owner_kind", "")) != "MONSTER":
			continue
		if pr_dist <= parry_reach and (pr_dist < 22.0 or to_pr.normalized().dot(aim_dir) >= parry_min_dot):
			var pr_vel_orig: Vector2 = proj.get("vel", Vector2.ZERO)
			var pr_speed: float = maxf(pr_vel_orig.length(), 1.0)
			var tti: float = pr_dist / pr_speed
			var pp_res: Dictionary = footsies.evaluate_perfect_parry("PROJECTILE", tti) if footsies != null else {}
			parried_any = true
			_fp_parry_flash_t = 0.28
			if bool(pp_res.get("is_perfect", false)):
				perfect_parry_any = true
				if bool(pp_res.get("reset_cd", false)):
					perfect_parry_reset_cd = true
				var chain_n: int = int(pp_res.get("chain_count", 1))
				var ret_dir: Vector2 = aim_dir
				var sid_p: String = str(proj.get("shooter_id", ""))
				if sid_p != "":
					var shooter_e: Dictionary = _find_entity_by_id(sid_p)
					if not shooter_e.is_empty():
						var sw_p: Vector2 = shooter_e.get("wpos", _tile_center(shooter_e["pos"]))
						var to_sh: Vector2 = sw_p - pr_w
						if to_sh.length_squared() > 4.0:
							ret_dir = to_sh.normalized()
				var spd_mult_pp: float = float(pp_res.get("bolt_speed_mult", 1.55))
				var dmg_mult_pp: float = float(pp_res.get("bolt_dmg_mult", 1.50))
				proj["owner_kind"] = "PLAYER"
				proj["src_elev"] = m._get_elev(p["pos"])
				proj["vel"] = ret_dir * maxf(pr_speed * spd_mult_pp, 520.0)
				var base_pdmg: int = int(proj.get("dmg", 7)) + 4
				proj["dmg"] = mini(28, maxi(base_pdmg + 2, int(round(float(base_pdmg) * dmg_mult_pp))))
				proj["life"] = 2.2
				proj["perfect_parried"] = true
				if m_quirk == "SOLAR_RIPOSTE":
					proj["kind"] = "PYRE_ORB"
					proj["dmg"] = mini(30, int(proj["dmg"]) + 3)
					p["ward"] = int(p.get("ward", 0)) + 2
				m.combo.register_link("PERFECT PARRY!")
				refund_focus(float(pp_res.get("focus_gain", 14.0)))
				m.trigger_hitstop(float(pp_res.get("hitstop_sec", 0.045)))
				m._spawn_hit_sparks(_world_to_tile(pr_w), Color("#fef08a"), 18)
				var pp_lbl: String = ("✨ PERFECT PARRY! x%d" % chain_n) if chain_n >= 2 else "✨ PERFECT PARRY!"
				m._spawn_popup(_world_to_tile(pr_w), pp_lbl, Color("#fef08a"))
				_emit_combat_callout_fx(pr_w, "PERFECT_PARRY", ret_dir, chain_n)
				_spawn_impact_flash_55ms_at(pr_w, 3.6, 0.95)
				_spawn_directional_spark_fan_at(pr_w, ret_dir, 16, true, 0.95)
				trigger_adrenaline_beat(0.28, 0.42)
				if m.has_method("record_chain_event"):
					m.record_chain_event("PARRY_OR_DEFLECT", {"kind": "PROJ_PERFECT_PARRY", "pos": _world_to_tile(pr_w), "proj": proj})
				if apex != null and apex.has_method("report_timing"):
					apex.report_timing("PERFECT", int(pp_res.get("delta_ms", 0)), "PARRY")
			else:
				proj["owner_kind"] = "PLAYER"
				proj["src_elev"] = m._get_elev(p["pos"])
				proj["vel"] = aim_dir * maxf(pr_speed * 1.25, 440.0)
				proj["dmg"] = int(proj.get("dmg", 7)) + 4
				proj["life"] = 2.0
				m.combo.register_link("SOLAR RIPOSTE" if m_quirk == "SOLAR_RIPOSTE" else "BLADE PARRY")
				refund_focus(34.0 if m_quirk == "SOLAR_RIPOSTE" else 24.0)
				if m_quirk == "SOLAR_RIPOSTE":
					proj["kind"] = "PYRE_ORB"
					proj["dmg"] = int(proj["dmg"]) + 3
					p["ward"] = int(p.get("ward", 0)) + 2
				m.sfx.play_at("parry", pr_w, -5.0, 1.0, true)
				m._spawn_hit_sparks(_world_to_tile(pr_w), Color("#fde047") if m_quirk == "SOLAR_RIPOSTE" else Color("#38bdf8"), 14)
				m._spawn_popup(_world_to_tile(pr_w), "☀ SOLAR RIPOSTE!" if m_quirk == "SOLAR_RIPOSTE" else "⚔ PARRIED!", Color("#fde047") if m_quirk == "SOLAR_RIPOSTE" else Color("#38bdf8"))
				_spawn_impact_flash_55ms_at(pr_w, 2.8, 0.95)
				_spawn_directional_spark_fan_at(pr_w, aim_dir, 12, false, 0.95)
				if m.has_method("record_chain_event"):
					m.record_chain_event("PARRY_OR_DEFLECT", {"kind": "PROJ_PARRY", "pos": _world_to_tile(pr_w), "proj": proj})
	if m.obstacles_sys != null and m.obstacles_sys.try_parry_saw(pw, aim_dir, hero_m_reach):
		parried_any = true
		_fp_parry_flash_t = 0.28
	# Melee strike on Foundry interactive levers (BELLOWS_DAMPER -> Over-Stoke, SLAG_SLUICE -> Pour, FORGE_HOIST -> Snap-Latch!)
	if m.obstacles_sys != null and m.obstacles_sys.has_method("find_interactive_obstacle_near"):
		var melee_ob: Dictionary = m.obstacles_sys.find_interactive_obstacle_near(pw + aim_dir * (hero_m_reach * 0.55), hero_m_reach * 0.72)
		if not melee_ob.is_empty():
			var mok: String = str(melee_ob.get("kind", ""))
			var msw_p: Vector2i = melee_ob.get("linked_switch_pos", Vector2i(-1, -1))
			var mop_w: Vector2 = _tile_center(melee_ob["pos"])
			if mok == "FORGE_HOIST" and msw_p != Vector2i(-1, -1) and _tile_center(msw_p).distance_to(pw) < mop_w.distance_to(pw):
				mop_w = _tile_center(msw_p)
			var to_mo: Vector2 = mop_w - pw
			if to_mo.length() <= hero_m_reach + 24.0 and (to_mo.length() < 20.0 or to_mo.normalized().dot(aim_dir) >= 0.25):
				if mok == "BELLOWS_DAMPER":
					if _fire_bellows_overstoke(melee_ob):
						parried_any = true
				elif mok == "SLAG_SLUICE" and m.obstacles_sys.has_method("trigger_slag_sluice"):
					if m.obstacles_sys.trigger_slag_sluice(melee_ob):
						parried_any = true
				elif mok == "FORGE_HOIST" and m.obstacles_sys.has_method("trigger_hoist_snap"):
					if m.obstacles_sys.trigger_hoist_snap(pw + aim_dir * 42.0, melee_ob):
						parried_any = true
	if parried_any:
		m.trigger_directional_camera_impulse(aim_dir, 4.8 if perfect_parry_any else 3.8)
		m.trigger_hitstop(0.045)
		_trigger_rig_impact_recoil(p.get("rig3d"), -aim_dir, 1.15)
		if apex != null and apex.nyx != null:
			apex.nyx.on_bolt_parry()
		if m.ui != null and m.ui.has_method("trigger_portrait_expression"):
			m.ui.trigger_portrait_expression("PARRY", 1.18 if perfect_parry_any else 1.05, aim_dir.x)

	# 2) Cleave monsters & breakable props in frontal cone (including Melee Clash Perfect Parry & COUNTER!/PUNISH!)
	var hit_any: bool = false
	var clash_parried_any: bool = false
	var mom_transfer_melee_used: bool = false
	var first_hit_ent: Dictionary = {}
	var best_hit_ent_score: float = -99999.0
	var is_heavy_melee_swing: bool = (m_quirk == "EARTHBREAKER")
	var melee_verb: String = "HEAVY_MELEE" if is_heavy_melee_swing else "MELEE"
	for ent in m.entities.duplicate():
		if ent == p or int(ent.get("hp", 0)) <= 0:
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var to_e: Vector2 = ew - pw
		var dist: float = to_e.length()
		var eff_reach: float = hero_m_reach + float(ent.get("radius", 14.0))
		if dist > eff_reach:
			continue
		if dist > 16.0 and to_e.normalized().dot(aim_dir) < 0.28:
			continue
		if absi(m._get_elev(p["pos"]) - m._get_elev(ent["pos"])) >= 2:
			continue
		if not _has_world_los(pw, ew):
			continue

		if ent["kind"] == "MONSTER":
			# Melee Clash Perfect Parry: clashing an enemy's imminent strike (<= 115ms windup remaining)!
			var w_phase_c: String = str(ent.get("combat_phase", "IDLE")).to_upper()
			var w_rem_c: float = float(ent.get("windup_timer", 0.0))
			if footsies != null and (w_phase_c == "WINDUP" or w_rem_c > 0.0) and w_rem_c > 0.0 and w_rem_c <= 0.115:
				var clash_res: Dictionary = footsies.evaluate_perfect_parry("MELEE", w_rem_c)
				if bool(clash_res.get("is_perfect", false)):
					hit_any = true
					clash_parried_any = true
					_fp_parry_flash_t = 0.28
					if bool(clash_res.get("reset_cd", false)):
						perfect_parry_reset_cd = true
					var c_chain: int = int(clash_res.get("chain_count", 1))
					ent["windup_timer"] = 0.0
					ent["windup_kind"] = ""
					ent["combat_phase"] = "RECOVERY"
					ent["recovery_timer"] = 0.65
					ent["attack_cd"] = maxf(float(ent.get("attack_cd", 0.0)), 1.0)
					ent["alert"] = "HOSTILE"
					ent["ai_state"] = "CHASE"
					ent["idle_activity"] = ""
					m._update_alert_badge(ent)
					if is_instance_valid(ent.get("rig3d")):
						(ent["rig3d"] as CharacterRig3D).stop_windup()
					apply_impulse(ent, aim_dir * maxf(hero_m_kb * 1.15, 220.0), 3)
					m.trigger_hitstop(float(clash_res.get("hitstop_sec", 0.045)))
					refund_focus(float(clash_res.get("focus_gain", 14.0)))
					m.combo.register_link("PERFECT CLASH!")
					m._spawn_hit_sparks(ent["pos"], Color("#fef08a"), 16)
					var cl_lbl: String = ("⚔ PERFECT CLASH! x%d" % c_chain) if c_chain >= 2 else "⚔ PERFECT CLASH!"
					m._spawn_popup(ent["pos"], cl_lbl, Color("#fef08a"))
					_emit_combat_callout_fx(ew, "PERFECT_PARRY", aim_dir, c_chain)
					_spawn_impact_flash_55ms_at(ew, 3.8, 0.95)
					_spawn_directional_spark_fan_at(pw.lerp(ew, 0.55), aim_dir, 18, true, 0.95)
					_trigger_rig_impact_recoil(ent.get("rig3d"), aim_dir, 1.25)
					trigger_adrenaline_beat(0.28, 0.42)
					if m.has_method("record_chain_event"):
						m.record_chain_event("PARRY_OR_DEFLECT", {"kind": "MELEE_CLASH_PARRY", "pos": ent["pos"], "attacker": ent})
					m.trigger_directional_camera_impulse(aim_dir, 4.4)
					_trigger_rig_impact_recoil(p.get("rig3d"), -aim_dir, 1.15)
					if m.ui != null and m.ui.has_method("trigger_portrait_expression"):
						m.ui.trigger_portrait_expression("PARRY", 1.15, aim_dir.x)
					if apex != null and apex.has_method("report_timing"):
						apex.report_timing("PERFECT", int(clash_res.get("delta_ms", 0)), "PARRY")
					continue
			hit_any = true
			var m_align_sc: float = (to_e.normalized().dot(aim_dir) if dist > 8.0 else 1.0) * 120.0 - dist + 40.0
			if m_align_sc > best_hit_ent_score:
				best_hit_ent_score = m_align_sc
				first_hit_ent = ent
			var is_unwary: bool = str(ent.get("alert", "HOSTILE")) in ["UNWARY", "INVESTIGATING"]
			var is_routed: bool = (str(ent.get("alert", "")) == "ROUTED")
			# Shield-Warden frontal deflection
			if ent.has("shield_dir") and int(ent.get("brittle_turns", 0)) <= 0:
				var sdir_v: Vector2 = Vector2(ent["shield_dir"]).normalized()
				if sdir_v.length_squared() > 0.01 and aim_dir.dot(sdir_v) < -0.35:
					m.sfx.play_at("shield_block", ew, -5.5)
					m._spawn_hit_sparks(ent["pos"], Color("#fbbf24"), 8)
					m._spawn_popup(ent["pos"], "🛡 BLOCKED! FLANK!", Color("#fbbf24"))
					_emit_combat_callout_fx(ew, "CLANG", aim_dir, 1)
					ent["alert"] = "HOSTILE"
					ent["ai_state"] = "CHASE"
					continue
			# Evaluate Street Fighter Frame-State COUNTER! / PUNISH! (applies Armor Crack before effective armor calc!)
			var m_hs: Dictionary = _apply_footsies_hit_state(melee_verb, ent, aim_dir)
			var m_hs_imp_mult: float = float(m_hs.get("impulse_mult", 1.0))
			var m_hs_bonus_dmg: int = int(m_hs.get("bonus_dmg", 0))
			# Orrin's Corrosive Edge melts -2 Armor permanently before calculating damage!
			if m_quirk == "CORROSIVE_EDGE" and int(ent.get("armor", 0)) > 0:
				ent["armor"] = maxi(0, int(ent["armor"]) - 2)
				m._spawn_popup(ent["pos"], "🧪 -2 ARMOR!", Color("#84cc16"))
			var arm: int = _get_effective_enemy_armor(ent)
			var hg_m: Dictionary = get_high_ground_modifiers(m._get_elev(p["pos"]), m._get_elev(ent["pos"]))
			var def_foot_m: Dictionary = get_footing_modifiers(ent)
			var dmg_scale_m: float = atk_mult_m * float(hg_m["dmg_mult"]) * float(def_foot_m["dmg_taken_mult"])
			var is_flanked: bool = false
			if m_quirk == "VEIL_STEP":
				var ef_v: Vector2 = (ent.get("facing_dir", Vector2(-1.0, 0.0)) as Vector2)
				if ef_v.length_squared() > 0.01 and aim_dir.dot(ef_v.normalized()) >= 0.30:
					is_flanked = true
			var is_air_prey: bool = (m_quirk == "VEIL_STEP" and float(ent.get("height_z", 0.0)) > 0.14)
			var is_smoke_crit_m: bool = (m._has_passive("SHADOW_RIME") and (str(m.surfaces.get(p["pos"], "")) in ["SMOKE", "STEAM"] or str(m.surfaces.get(ent["pos"], "")) in ["SMOKE", "STEAM"]))
			var is_punish_stagger_m: bool = (float(ent.get("stagger_timer", 0.0)) > 0.0)
			var is_parry_riposte_m: bool = (_last_parry_riposte_t > 0.0)
			var ram_prime_bonus_m: int = 4 if _ram_cleave_prime_t > 0.0 else 0
			var roll_m: Dictionary = CombatMathScript.roll_player_melee_damage(m.rng, _get_hero_data(), p, ent, {
				"melee_dmg_bonus": hero_m_dmg + ram_prime_bonus_m,
				"inertia_frac": pi_frac_m,
				"inertia_dmg_bonus": pi_dmg_bonus_m,
				"heavy_mult": 1.0,
				"footsies_bonus_dmg": m_hs_bonus_dmg,
				"effective_armor": arm,
				"dmg_scale": dmg_scale_m,
				"is_unwary": is_unwary,
				"is_flanked": is_flanked,
				"is_air_prey": is_air_prey,
				"is_sweet_spot": false,
				"is_punish_stagger": is_punish_stagger_m,
				"is_parry_riposte": is_parry_riposte_m,
				"is_smoke_crit": is_smoke_crit_m,
				"skill_crit_mult": hero_bs_mult,
				"hero_level": _get_hero_level(),
			})
			if is_parry_riposte_m:
				_last_parry_riposte_t = 0.0
			if _ram_cleave_prime_t > 0.0:
				_ram_cleave_prime_t = 0.0
			var armor_dented_m: bool = bool(roll_m.get("armor_dent", false))
			if armor_dented_m:
				ent["armor_crack_timer"] = maxf(float(ent.get("armor_crack_timer", 0.0)), 3.5)
				ent["temp_armor_shred"] = maxi(1, int(ent.get("temp_armor_shred", 1)))
			var dmg: int = int(roll_m.get("damage", 1))
			var is_crit: bool = bool(roll_m.get("is_crit", false))
			if is_crit and m.ui != null:
				m.ui.trigger_portrait_expression("CRIT", 1.1, aim_dir.x)
			if int(hg_m["tiers"]) >= 1:
				m._spawn_popup(ent["pos"], str(hg_m["label"]), Color("#fde047"))
			if float(def_foot_m["dmg_taken_mult"]) > 1.01:
				m._spawn_popup(ent["pos"], "NO TRACTION!" if str(def_foot_m["surf"]) == "ICE" else "OFF-BALANCE!", def_foot_m["hud_col"])
			ent["alert"] = "HOSTILE"
			ent["ai_state"] = "CHASE"
			ent["idle_activity"] = ""
			ent["damaged_by_player_weapon"] = true
			m._update_alert_badge(ent)
			m._spawn_hit_sparks(ent["pos"], Color("#fde047") if is_crit else hero_cleave_col, 14 if is_crit else 8)
			var was_brittle_m: bool = int(ent.get("brittle_turns", 0)) > 0
			var mat_m: String = _get_entity_hit_material(ent)
			var hit_d_m: Vector2 = (ew - pw).normalized() if ew.distance_squared_to(pw) > 4.0 else aim_dir
			if armor_dented_m:
				_spawn_impact_flash_55ms_at(ew, 3.2, 0.95)
				_spawn_directional_spark_fan_at(ew, hit_d_m, 16, true, 0.92)
				ent["combat_soot"] = minf(1.0, float(ent.get("combat_soot", 0.0)) + 0.20)
				ent["combat_ember_grime"] = minf(1.0, float(ent.get("combat_ember_grime", 0.0)) + 0.25)
			elif mat_m == "ARMOR" or mat_m == "IRON":
				_emit_combat_callout_fx(ew, "CLANG", aim_dir, 1)
				_spawn_directional_spark_fan_at(ew, hit_d_m, 12, true, 0.92)
			_trigger_rig_impact_recoil(ent.get("rig3d"), hit_d_m, 1.15 if is_crit else 0.85)
			var hit_col_m: Color = Color("#fde047") if is_crit else Color("#f87171")
			var hit_lbl_m: String = str(roll_m.get("label", "-%d" % dmg))
			if m.wow != null:
				var tmp_s: Dictionary = m.wow.consume_tempered_strike(p, ent, dmg)
				if bool(tmp_s.get("triggered", false)):
					dmg += int(tmp_s.get("bonus_dmg", 0))
					var tmp_lbl: String = str(tmp_s.get("label", ""))
					hit_lbl_m = ("%s -%d" % [tmp_lbl, dmg]) if tmp_lbl != "" else hit_lbl_m
					hit_col_m = Color("#67e8f9") if bool(tmp_s.get("quench_crack", false)) else Color("#fb923c")
			var kael_ha_m: bool = _is_overseer_kael(ent) and bool(ent.get("hyper_armor", false))
			if kael_ha_m:
				dmg = maxi(1, int(round(float(dmg) * 0.45)))
				hit_lbl_m = "🛡 CRUST -%d" % dmg
				hit_col_m = Color("#94a3b8")
			m._damage_entity(ent, dmg, hit_col_m, hit_lbl_m, (is_crit or was_brittle_m) and not kael_ha_m)
			if int(ent.get("hp", 0)) > 0 and not kael_ha_m:
				var poise_hit_m: float = ((6.0 if m_quirk == "EARTHBREAKER" else 4.0) * pi_poise_mult_m) + float(roll_m.get("poise_bonus", 0))
				apply_poise_damage(ent, poise_hit_m, aim_dir)
			if m.sfx != null:
				var is_kill_m: bool = int(ent.get("hp", 0)) <= 0
				m.sfx.play_weapon_hit(wcat_m, mat_m, ew, {
					"is_crit": is_crit,
					"is_kill": is_kill_m,
					"is_backstab": is_unwary or is_flanked,
					"is_air": is_air_prey,
					"is_high_ground": int(hg_m["tiers"]) >= 1,
					"off_balance": float(def_foot_m["dmg_taken_mult"]) > 1.01,
					"intensity": clampf(float(dmg) / 14.0, 0.35, 1.0),
					"is_player": true,
					"elev_delta": _elev_delta_from_player(ent["pos"]),
				})
				if is_kill_m and (is_unwary or is_flanked or is_air_prey):
					m.sfx.play_voice_emblem(_get_active_hero_id(), pw)
				if was_brittle_m and int(ent.get("brittle_turns", 0)) <= 0:
					m.sfx.play_cue("ice_shatter", ew, {"spatial": true, "force": true, "elev_delta": _elev_delta_from_player(ent["pos"])})
			# Nyx Phantom Eclipse Stealth/Flow Hook on Crits!
			if m_quirk == "VEIL_STEP":
				var nyx_in_smoke: bool = (str(m.surfaces.get(p["pos"], "")) in ["SMOKE", "STEAM"] or str(m.surfaces.get(ent["pos"], "")) in ["SMOKE", "STEAM"])
				if is_crit and int(ent.get("hp", 0)) <= 0:
					refund_focus(16.0)
					shave_cooldowns(0.6)
					if m.is_sandbox_mode and m.sandbox != null:
						m.sandbox.record_physics_event("BACKSTAB_KILL", 1.0, "Veil Crit Kill")
				if is_crit and apex != null and apex.nyx != null:
					apex.nyx.on_crit_hit(ent, is_unwary or nyx_in_smoke, is_air_prey, int(ent.get("hp", 0)) <= 0)
			# Hero Signature Melee Quirks on live target!
			var etp: Vector2i = ent["pos"]
			if m_quirk == "TEMPORAL_PALM":
				refund_focus(10.0)
				m._spawn_popup(p["pos"], "⏳ +10 FOCUS", Color("#7dd3fc"))
			elif m_quirk == "RIME_CLEAVE" and str(m.surfaces.get(etp, "")) == "WET":
				m._apply_thermal_to_tile(etp, -2, true)
			elif m_quirk == "STATIC_EDGE" and (m.is_tile_conductive_surface(etp) or bool(ent.get("metal_conductor", false))):
				m._play_electrocute_fx(ent, 1)
				if int(ent.get("hp", 0)) > 0:
					m._damage_entity(ent, 3, Color("#38bdf8"), "⚡ STATIC -3")
				if m.is_tile_conductive_surface(etp):
					m._trigger_wet_conduction(etp, 5)
			elif m_quirk == "CINDER_EDGE":
				var cs_m: String = str(m.surfaces.get(etp, ""))
				if cs_m == "OIL" or m.oil_slick.has(etp) or m.oil_film.has(etp):
					m._ignite_connected_oil(etp, 12)
				elif m.air_gases.has(etp):
					m._detonate_explosive_gas(etp, 12)
			if int(ent.get("hp", 0)) > 0 and not (_is_overseer_kael(ent) and bool(ent.get("hyper_armor", false))):
				trigger_air_intercept(ent, "MELEE")
			if int(ent.get("hp", 0)) > 0 and not (_is_overseer_kael(ent) and bool(ent.get("hyper_armor", false))):
				var push_v_m: Vector2 = aim_dir * hero_m_kb * atk_mult_m * float(hg_m["kb_mult"]) * m_hs_imp_mult
				var melee_force_lvl: int = (3 if m_quirk == "EARTHBREAKER" else 2) + pi_force_bonus_m
				var is_boss_m: bool = bool(ent.get("is_boss", false)) or (str(ent.get("archetype", "")) == "BOSS")
				if is_heavy_melee_swing and not is_boss_m and not m._is_immovable(ent) and not mom_transfer_melee_used and not pi_triggered_m and footsies != null:
					var mt_m: Dictionary = footsies.consume_momentum_transfer(push_v_m.length())
					if bool(mt_m.get("triggered", false)):
						mom_transfer_melee_used = true
						var mt_spd_m: float = minf(float(mt_m.get("boosted_impulse", push_v_m.length())), 720.0)
						push_v_m = aim_dir * mt_spd_m
						melee_force_lvl += int(mt_m.get("force_bonus", 0))
						var mt_tag_m: String = str(mt_m.get("tag", "MOMENTUM KICK!"))
						m._spawn_popup(ent["pos"], "💨 %s" % mt_tag_m, Color("#7dd3fc"))
						_emit_combat_callout_fx(ew, "MOMENTUM", aim_dir, 1)
				if float(ent.get("teeter_timer", 0.0)) > 0.0:
					var tdir_m: Vector2 = ent.get("teeter_dir", aim_dir)
					if tdir_m.length_squared() > 0.01 and push_v_m.dot(tdir_m) >= -0.25:
						push_v_m = tdir_m.normalized() * maxf(push_v_m.length(), 260.0)
				apply_impulse(ent, push_v_m, melee_force_lvl)
			else:
				refund_focus(18.0)
		elif ent["kind"] == "PROP":
			var pk: String = str(ent.get("prop_kind", ""))
			if float(ent.get("stasis_timer", 0.0)) > 0.0:
				hit_any = true
				apply_impulse(ent, aim_dir * maxf(hero_m_kb * 1.65, 320.0), 5)
				m._spawn_hit_sparks(ent["pos"], Color("#fbbf24"), 12)
				continue
			if pk == "CRUMBLING_PILLAR":
				hit_any = true
				if m_quirk == "EARTHBREAKER":
					m._collapse_pillar(ent, dir_i if dir_i != Vector2i.ZERO else Vector2i(1, 0))
				else:
					if m.sfx != null:
						m.sfx.play_at("pillar_chip", ew, -5.5)
					var chip_d: int = 7 + int(p.get("str_bonus", 3)) + hero_m_dmg
					m._damage_entity(ent, chip_d, Color("#fde047"), "⛏ CRACK -%d" % chip_d)
			elif pk == "OIL_CASK":
				hit_any = true
				if m_quirk == "CINDER_EDGE":
					m.combo.register_link("CINDER BLADE BLAST")
					m._detonate_oil_cask(ent, 1, 14)
				else:
					m.combo.register_link("CASK SLASH")
					m._rupture_oil_cask_at(ent, ent["pos"], false)
					if m.is_sandbox_mode and m.sandbox != null:
						m.sandbox.record_physics_event("CASK_SLASH", 1.0, "Ruptured Oil Cask")
			elif pk == "BRAZIER":
				hit_any = true
				m._tip_brazier_from(ent["pos"], dir_i if dir_i != Vector2i.ZERO else Vector2i(1, 0))
			elif pk == "BOULDER":
				# Boulders are heavy physics tools — plain LMB sparks off granite without shattering them (use [E] Kick / Combos to launch)!
				hit_any = true
				if m.sfx != null:
					m.sfx.play_at("boulder_spark", ew, -6.5)
				m._spawn_hit_sparks(ent["pos"], Color("#cbd5e1"), 6)
			elif m.destruct != null:
				hit_any = true
				var prop_m_dmg: int = 6 + int(p.get("str_bonus", 3)) + hero_m_dmg
				m.destruct.damage_prop(ent, prop_m_dmg, "HEAVY_KINETIC" if m_quirk == "EARTHBREAKER" else "MELEE", dir_i)

	# 2b) Smash / chop / ignite destructible 3D Cathedral Furniture & Statues in melee arc!
	var has_living_m: bool = (m.living != null and m.living.is_active_foundry())
	var living_swing_tiles: Array[Vector2i] = []
	if m.wow != null or has_living_m:
		var pp_m: Vector2i = p["pos"]
		var aim_n_m: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector2.RIGHT
		var aim_card_m := Vector2i(signi(int(round(aim_n_m.x))), 0) if absf(aim_n_m.x) >= absf(aim_n_m.y) else Vector2i(0, signi(int(round(aim_n_m.y))))
		var swing_tiles: Array[Vector2i] = []
		var must_tiles: Array[Vector2i] = [pp_m, pp_m + dir_i, pp_m + aim_card_m]
		for mt: Vector2i in must_tiles:
			if mt.x >= 0 and mt.y >= 0 and mt.x < m.map_w and mt.y < m.map_h and not swing_tiles.has(mt):
				swing_tiles.append(mt)
		for dy_m in range(-2, 3):
			for dx_m in range(-2, 3):
				var st_m: Vector2i = pp_m + Vector2i(dx_m, dy_m)
				if st_m.x < 0 or st_m.y < 0 or st_m.x >= m.map_w or st_m.y >= m.map_h or swing_tiles.has(st_m):
					continue
				var to_st: Vector2 = _tile_center(st_m) - pw
				var ds_m: float = to_st.length()
				if ds_m <= hero_m_reach + 18.0 and (ds_m <= 20.0 or to_st.normalized().dot(aim_n_m) >= 0.20):
					swing_tiles.append(st_m)
		if m.wow != null:
			m.wow.on_melee_swing(p, swing_tiles, aim_n_m)
		if has_living_m:
			living_swing_tiles = swing_tiles
			m.living.on_melee_swing(p, swing_tiles)
	if m.destruct != null:
		var cl_hits: int = m.destruct.damage_clutter_in_cone(pw, aim_dir, hero_m_reach, 0.22, 6 + hero_m_dmg, "HEAVY_KINETIC" if m_quirk == "EARTHBREAKER" else "MELEE")
		if cl_hits > 0:
			hit_any = true

	# 3) Rupture nearby Wall Grates / Oil Pipes, Chip/Crack Walls & Doors, Snap Chandelier Winches, Cinder-spark tiles, or Chop Wooden Bridges!
	var check_tp: Vector2i = _world_to_tile(pw + aim_dir * 42.0)
	if m.destruct != null:
		var m_dmg_struct: int = (10 if m_quirk == "EARTHBREAKER" else 5) + hero_m_dmg
		var m_dtype: String = "HEAVY_KINETIC" if m_quirk == "EARTHBREAKER" else "MELEE"
		if m.walls.has(check_tp):
			hit_any = true
			m.destruct.damage_wall_at(check_tp, m_dmg_struct, m_dtype, dir_i)
		elif m.doors.has(check_tp) and not bool(m.doors[check_tp].get("open", false)):
			hit_any = true
			m.destruct.damage_door_at(check_tp, m_dmg_struct, m_dtype, dir_i)
	if m_quirk == "CINDER_EDGE":
		var chk_s: String = str(m.surfaces.get(check_tp, ""))
		if chk_s == "OIL" or m.oil_slick.has(check_tp) or m.oil_film.has(check_tp):
			hit_any = true
			m._ignite_connected_oil(check_tp, 12)
		elif m.air_gases.has(check_tp):
			hit_any = true
			m._detonate_explosive_gas(check_tp, 12)
	if m.wall_hazards.has(check_tp) and not bool(m.wall_hazards[check_tp].get("ruptured", false)):
		hit_any = true
		m._rupture_wall_hazard(check_tp)
	for ch_m in m.chandeliers:
		if bool(ch_m.get("dropped", false)):
			continue
		var ww_m: Vector2 = _tile_center(ch_m["winch_pos"])
		var to_w: Vector2 = ww_m - pw
		if to_w.length() <= hero_m_reach + 18.0 and (to_w.length() < 18.0 or to_w.normalized().dot(aim_dir) >= 0.25) and _has_world_los(pw, ww_m):
			hit_any = true
			m.arch.drop_chandelier(ch_m, "MELEE")
	if m.wooden_bridges.has(check_tp) and _has_world_los(pw, _tile_center(check_tp)):
		hit_any = true
		if has_living_m:
			if not living_swing_tiles.has(check_tp):
				m.living.on_melee_swing(p, [check_tp])
		else:
			m.arch.damage_or_collapse_bridge(check_tp, "SLASH", false, 6 if m_quirk == "CORROSIVE_EDGE" else 3)

	if perfect_parry_reset_cd:
		melee_cd = minf(melee_cd, 0.06)

	if hit_any or parried_any or clash_parried_any:
		if parried_any or clash_parried_any:
			_play_torvald_combat_voice("torvald_parry_01", pw)
		if footsies != null:
			footsies.open_hit_cancel("PARRY" if (parried_any or clash_parried_any) else "MELEE")
			footsies.open_move_cancel()
		_active_swing_lock_t = 0.0
		_last_swing_verb = ""
	else:
		# Honest whiff commitment: NEVER opens hit-cancel or SC2 move-cancel!
		_active_swing_lock_t = 0.14 * rec_mult_m
		_last_swing_verb = "MELEE"

	if hit_any:
		m.trigger_directional_camera_impulse(aim_dir, 3.6 if m_quirk == "EARTHBREAKER" else 2.6)
		_trigger_rig_impact_recoil(p.get("rig3d"), -aim_dir, 1.20 if m_quirk == "EARTHBREAKER" else 0.78)
		m.alert_noise_grid(p["pos"], 5.5)
	if martial_combos != null:
		martial_combos.on_basic_melee_resolved(hit_any, false, first_hit_ent)

func _get_player_effective_str() -> int:
	var p: Dictionary = m.player_ent
	var prof_id: String = str(_pstat("id", ""))
	var prof_str: int = int(_pstat("base_str", 3))
	var hd_id: String = str(m.hero_data.get("id", ""))
	var base_s: int = prof_str
	if not p.is_empty() and p.has("str_bonus") and (prof_id == "" or hd_id == prof_id):
		base_s = int(p.get("str_bonus", prof_str))
	elif not p.is_empty() and p.has("str_bonus") and not m.hero_profile.has("base_str"):
		base_s = int(p.get("str_bonus", 3))
	return maxi(1, base_s + (2 if m._has_relic("RELIC_TITAN_KNUCKLES") else 0))

func get_kick_approach_vel() -> Vector2:
	var p: Dictionary = m.player_ent
	if p.is_empty():
		return Vector2.ZERO
	var p_vel: Vector2 = p.get("vel", Vector2.ZERO)
	if _has_stepped_player_move and (p_vel - _last_stepped_player_vel).length_squared() <= 25.0:
		return _kick_runup_vel if _kick_runup_t > 0.0 else Vector2.ZERO
	return p_vel

func compute_kick_kinematics(ent: Dictionary, k_dir: Vector2, app_vel_override: Variant = null) -> Dictionary:
	var norm_dir: Vector2 = k_dir.normalized() if k_dir.length_squared() > 0.0001 else Vector2.RIGHT
	var str_b: int = _get_player_effective_str()
	var k_mult: float = float(_pstat("kick_force_mult", 1.0))
	var base_spd: float = float(_pstat("move_speed", PLAYER_SPEED))
	var fwd_max_mult: float = 1.10
	if footsies != null:
		var hsp: Dictionary = footsies.get_hero_speed_profile(_get_active_hero_id())
		fwd_max_mult = maxf(1.0, float(hsp.get("forward_max", 1.10)))
	var max_run_spd: float = maxf(1.0, base_spd * fwd_max_mult)

	var app_vel: Vector2 = (app_vel_override as Vector2) if (app_vel_override is Vector2) else get_kick_approach_vel()
	var fwd_spd: float = maxf(0.0, app_vel.dot(norm_dir))
	var speed_frac: float = clampf(fwd_spd / max_run_spd, 0.0, 1.18)

	# Continuous run-up force transfer: 1.00x standing -> 1.55x at max forward sprint (up to 1.66x on ice)
	var runup_gain: float = 0.55 * pow(minf(speed_frac, 1.0), 1.15) + maxf(0.0, speed_frac - 1.0) * 0.62
	# Torvald's Momentum Juggernaut passive supercharges his running boots even further!
	var is_torvald: bool = (str(_pstat("quirk_id", "")) == "EARTHBREAKER")
	if is_torvald and speed_frac >= 0.15 and torvald_momentum > 0.0:
		runup_gain += 0.12 * clampf(torvald_momentum / 100.0, 0.0, 1.0)

	var is_boss_k: bool = bool(ent.get("is_boss", false)) or (str(ent.get("archetype", "")) == "BOSS")
	var runup_mult: float = 1.0 + (runup_gain * 0.45 if is_boss_k else runup_gain)

	var pk: String = str(ent.get("prop_kind", ""))
	var is_prop: bool = (ent.get("kind") == "PROP") or pk != ""
	var base_launch: float = (400.0 + float(str_b) * 26.0) * k_mult
	if pk == "BOULDER":
		base_launch = (300.0 + float(str_b) * 26.0) * k_mult
	elif pk == "OIL_CASK":
		base_launch = (430.0 + float(str_b) * 26.0) * k_mult
	elif bool(ent.get("heavy_mass", false)):
		base_launch = (315.0 + float(str_b) * 20.0) * k_mult

	var spd_cap: float = 1080.0 if is_prop else 920.0
	var k_foot: Dictionary = get_footing_modifiers(m.player_ent) if (m != null and not m.player_ent.is_empty()) else {"grade": "SOLID", "kick_mult": 1.0, "atk_mult": 1.0, "rec_mult": 1.0, "recoil_px": 0.0}
	var hg_k: Dictionary = {"tiers": 0, "dmg_mult": 1.0, "kb_mult": 1.0, "label": ""}
	if not ent.is_empty() and ent.has("pos") and m != null and not m.player_ent.is_empty():
		hg_k = get_high_ground_modifiers(m._get_elev(m.player_ent["pos"]), m._get_elev(ent["pos"]))
	var launch_spd: float = minf(base_launch * runup_mult * float(k_foot.get("kick_mult", 1.0)) * float(hg_k["kb_mult"]), spd_cap)

	var runup_force_bonus: int = 2 if speed_frac >= 0.88 else (1 if speed_frac >= 0.45 else 0)
	if is_boss_k:
		runup_force_bonus = mini(runup_force_bonus, 1)
	var str_force_base: int = maxi(2, 2 + int(round(float(str_b) * 0.65)))
	var force_lvl: int = str_force_base + runup_force_bonus

	# Oil Cask / Barrel lob arc height scales cleanly with hero strength & running speed!
	var lob_vel_z: float = clampf(4.8 + float(str_b) * 0.20 * k_mult, 4.8, 6.2) + speed_frac * 1.8
	var runup_dmg_bonus: int = (2 if speed_frac >= 0.90 else (1 if speed_frac >= 0.55 else 0)) + (1 if str_b >= 5 else 0)
	var power_frac: float = clampf((k_mult - 0.80) * 0.70 + minf(speed_frac, 1.0) * 0.65, 0.0, 1.0)

	return {
		"str_b": str_b,
		"k_mult": k_mult,
		"fwd_spd": fwd_spd,
		"max_run_spd": max_run_spd,
		"speed_frac": speed_frac,
		"runup_mult": runup_mult,
		"base_launch": base_launch,
		"launch_spd": launch_spd,
		"spd_cap": spd_cap,
		"force_lvl": force_lvl,
		"lob_vel_z": lob_vel_z,
		"runup_dmg_bonus": runup_dmg_bonus,
		"power_frac": power_frac,
		"is_prop": is_prop,
		"is_boss": is_boss_k,
		"is_max_speed": speed_frac >= 0.90,
		"is_running": speed_frac >= 0.40,
		"foot_grade": str(k_foot.get("grade", "SOLID")),
		"kick_mult": float(k_foot.get("kick_mult", 1.0)),
		"rec_mult": float(k_foot.get("rec_mult", 1.0)),
		"recoil_px": float(k_foot.get("recoil_px", 0.0)),
		"hg_tiers": int(hg_k["tiers"]),
		"hg_dmg_mult": float(hg_k["dmg_mult"]),
		"hg_kb_mult": float(hg_k["kb_mult"]),
		"hg_label": str(hg_k["label"]),
	}

func trigger_kick(dir_override: Vector2 = Vector2.ZERO) -> void:
	# UNIVERSAL KICK ([E]) — Scales continuously with Running Approach Speed & Hero Strength (Torvald kicks hardest!)
	if m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return
	interrupt_action_channel("")
	m.mark_player_acted(m.player_ent["pos"], 2)
	var buf_win_k: float = float(CombatFootsiesScript.BALANCE["input_buffer_ttl"])
	var in_hitstop_k: bool = (m.hitstop_timer > 0.0001)
	if dir_override == Vector2.ZERO and martial_combos != null and martial_combos.can_bypass_kick_cd_for_finisher():
		if martial_combos.try_consume_kick_press():
			return
	if kick_cd > 0.0:
		if footsies != null and footsies.can_hit_cancel_into("KICK") and kick_cd <= 0.22:
			footsies.consume_hit_cancel()
			kick_cd = 0.0
			_active_swing_lock_t = 0.0
			_last_swing_verb = ""
		else:
			if not _draining_input_buffer and footsies != null and (kick_cd <= buf_win_k or in_hitstop_k):
				footsies.queue_input("KICK")
			return
	elif footsies != null and footsies.can_hit_cancel_into("KICK"):
		footsies.consume_hit_cancel()
		_active_swing_lock_t = 0.0
		_last_swing_verb = ""
	if dir_override == Vector2.ZERO and martial_combos != null and martial_combos.try_consume_kick_press():
		return
	var k_dir: Vector2 = dir_override.normalized() if dir_override.length_squared() > 0.001 else (aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT)
	var p: Dictionary = m.player_ent
	var pw: Vector2 = p.get("wpos", _tile_center(p["pos"]))
	var k_foot_p: Dictionary = get_footing_modifiers(p)
	var k_rec_mult: float = float(k_foot_p.get("rec_mult", 1.0))
	var k_recoil_px: float = float(k_foot_p.get("recoil_px", 0.0))
	kick_cd = float(_pstat("kick_cd", KICK_COOLDOWN)) * k_rec_mult
	var dir_i := Vector2i(signi(int(round(k_dir.x))), signi(int(round(k_dir.y))))
	# Snapshot approach velocity once for all targets inside this kick cone
	var snap_app_vel: Vector2 = get_kick_approach_vel()
	var kick_runup_spd_norm: float = clampf(_kick_runup_vel.length() / 260.0, 0.0, 1.0)
	if float(k_foot_p.get("atk_mult", 1.0)) < 0.9 and m.sfx != null:
		m.sfx.play_at("footing_slip", pw, -9.5)
	if k_recoil_px > 0.0:
		p["vel"] = (p.get("vel", Vector2.ZERO) as Vector2) - k_dir * k_recoil_px
	var base_kin: Dictionary = compute_kick_kinematics({}, k_dir, snap_app_vel)
	var str_b: int = int(base_kin["str_b"])
	var k_mult: float = float(base_kin["k_mult"])
	var kick_pow_frac: float = float(base_kin["power_frac"])
	var kick_runup_mult: float = float(base_kin["runup_mult"])
	var kick_speed_frac: float = float(base_kin["speed_frac"])
	var struct_kick_dmg: int = maxi(5, int(round((5.0 + float(str_b) * 0.85) * k_mult * kick_runup_mult)))

	if is_instance_valid(p.get("rig3d")):
		(p["rig3d"] as CharacterRig3D).face_vector(k_dir)
		(p["rig3d"] as CharacterRig3D).play_kick(dir_i)
	if m.ui != null:
		m.ui.trigger_portrait_expression("ATTACK", 0.95 + kick_pow_frac * 0.25, k_dir.x)
	var cone_col: Color = Color(1.0, 0.86, 0.34, 0.94) if bool(base_kin["is_max_speed"]) else Color(1.0, 0.66, 0.24, 0.88)
	_spawn_kick_cone_fx(pw + Vector2(0.0, float(p.get("visual_elev_y", 0.0))), k_dir, lerpf(0.88, 1.48, kick_pow_frac), cone_col)

	var kicked_any: bool = false
	var kicked_ent: bool = false
	var kicked_heavy_prop: bool = false
	var first_kicked_monster: Dictionary = {}
	var mom_transfer_kick_used: bool = false
	var kick_target_w: Vector2 = pw + k_dir * 28.0
	var kick_hit_hg: bool = false
	# Direct Door Kick-Bash (when trigger_kick() is invoked directly on a closed door or barred door)
	var bashed_door_tp := Vector2i(-1, -1)
	var door_slammed_ids: Dictionary = {}
	for kd_dist in [32.0, 48.0, 62.0]:
		var cand_w: Vector2 = pw + k_dir * kd_dist
		var cand_dp: Vector2i = _world_to_tile(cand_w)
		if m.walls.has(cand_dp):
			break
		if m.doors.has(cand_dp) and not bool(m.doors[cand_dp].get("open", false)):
			if m.arch.bash_door(cand_dp, "KICK"):
				kicked_any = true
				kicked_ent = true
				bashed_door_tp = cand_dp
			elif m.destruct != null:
				kicked_any = true
				kicked_ent = true
				m.destruct.damage_door_at(cand_dp, struct_kick_dmg, "HEAVY_KINETIC" if (str_b >= 5 or bool(base_kin["is_max_speed"])) else "KINETIC", dir_i)
			break
	if bashed_door_tp != Vector2i(-1, -1):
		var dw_b: Vector2 = _tile_center(bashed_door_tp)
		var door_slam_spd: float = clampf(340.0 * k_mult * kick_runup_mult, 280.0, 620.0)
		for beh in m.entities.duplicate():
			if beh == p or beh.get("kind") != "MONSTER" or int(beh.get("hp", 0)) <= 0:
				continue
			var bw_e: Vector2 = beh.get("wpos", _tile_center(beh["pos"]))
			if bw_e.distance_to(dw_b) <= 68.0 and (bw_e - pw).normalized().dot(k_dir) >= 0.25 and _has_world_los(dw_b, bw_e):
				door_slammed_ids[str(beh.get("id", ""))] = true
				m._damage_entity(beh, 4, Color("#fde047"), "🚪 DOOR SLAM -4!", true)
				if int(beh.get("hp", 0)) > 0:
					apply_impulse(beh, k_dir * door_slam_spd, maxi(3, int(base_kin["force_lvl"])))
	# Kicking masonry chips/cracks walls cleanly across all 4 heroes (harder with Strength & Run-Up!)
	var kick_wall_tp: Vector2i = _world_to_tile(pw + k_dir * 46.0)
	if m.walls.has(kick_wall_tp) and _has_world_los(pw, _tile_center(kick_wall_tp), true):
		if m.destruct != null:
			kicked_any = true
			m.destruct.damage_wall_at(kick_wall_tp, struct_kick_dmg, "HEAVY_KINETIC" if (str_b >= 5 or bool(base_kin["is_max_speed"])) else "KINETIC", dir_i)
	if m.destruct != null:
		var cl_kh: int = m.destruct.damage_clutter_in_cone(pw, k_dir, KICK_REACH, 0.30, maxi(8, struct_kick_dmg + 2), "KINETIC")
		if cl_kh > 0:
			kicked_any = true
	# Kicking Foundry interactive levers: BELLOWS_DAMPER -> Over-Stoke Thermal Gale, SLAG_SLUICE -> Pour, FORGE_HOIST -> Express Snap-Latch!
	if m.obstacles_sys != null and m.obstacles_sys.has_method("find_interactive_obstacle_near"):
		var kick_ob: Dictionary = m.obstacles_sys.find_interactive_obstacle_near(pw + k_dir * 42.0, KICK_REACH)
		if not kick_ob.is_empty():
			var kok: String = str(kick_ob.get("kind", ""))
			var ksw_p: Vector2i = kick_ob.get("linked_switch_pos", Vector2i(-1, -1))
			var kop_w: Vector2 = _tile_center(kick_ob["pos"])
			if kok == "FORGE_HOIST" and ksw_p != Vector2i(-1, -1) and _tile_center(ksw_p).distance_to(pw) < kop_w.distance_to(pw):
				kop_w = _tile_center(ksw_p)
			var to_ko: Vector2 = kop_w - pw
			if to_ko.length() <= KICK_REACH + 26.0 and (to_ko.length() < 22.0 or to_ko.normalized().dot(k_dir) >= 0.25):
				if kok == "BELLOWS_DAMPER":
					if _fire_bellows_overstoke(kick_ob):
						kicked_any = true
						kicked_ent = true
				elif kok == "SLAG_SLUICE" and m.obstacles_sys.has_method("trigger_slag_sluice"):
					if m.obstacles_sys.trigger_slag_sluice(kick_ob):
						kicked_any = true
						kicked_ent = true
				elif kok == "FORGE_HOIST" and m.obstacles_sys.has_method("trigger_hoist_snap"):
					if m.obstacles_sys.trigger_hoist_snap(pw + k_dir * 42.0, kick_ob):
						kicked_any = true
						kicked_ent = true
	var base_kick_reach: float = KICK_REACH
	var min_kick_dot: float = 0.30
	for ent in m.entities.duplicate():
		if ent == p or int(ent.get("hp", 0)) <= 0:
			continue
		if door_slammed_ids.has(str(ent.get("id", ""))):
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var to_e: Vector2 = ew - pw
		var dist: float = to_e.length()
		var eff_reach: float = base_kick_reach + float(ent.get("radius", 14.0))
		if dist > eff_reach:
			continue
		if dist > 18.0 and to_e.normalized().dot(k_dir) < min_kick_dot:
			continue
		if absi(m._get_elev(p["pos"]) - m._get_elev(ent["pos"])) >= 2:
			continue
		if not _has_world_los(pw, ew):
			continue

		if m._is_immovable(ent):
			if m.sfx != null:
				var imp_pk: String = str(ent.get("prop_kind", ""))
				var imp_cue: String = "iron_wall_clank" if imp_pk == "FORGE_ANVIL" else ("pillar_chip" if imp_pk == "CRUMBLING_PILLAR" else "boulder_spark")
				m.sfx.play_at(imp_cue, ew, -6.0)
			if str(ent.get("prop_kind", "")) == "FORGE_ANVIL" or bool(ent.get("metal_conductor", false)):
				_emit_combat_callout_fx(ew, "CLANG", k_dir, 1)
			m._spawn_hit_sparks(ent["pos"], Color("#94a3b8"), 6)
			if m.destruct != null:
				kicked_any = true
				m.destruct.damage_prop(ent, maxi(5, struct_kick_dmg - 1), "KINETIC", dir_i)
			else:
				m._spawn_popup(ent["pos"], "⛔ IMMOVABLE!", Color("#94a3b8"))
			continue

		# Shield-Warden frontal kick deflection (flank, brittle, or stun to bypass!)
		if ent.has("shield_dir") and int(ent.get("brittle_turns", 0)) <= 0:
			var sdir_v: Vector2 = Vector2(ent["shield_dir"]).normalized()
			if sdir_v.length_squared() > 0.01 and k_dir.dot(sdir_v) < -0.35:
				m.sfx.play_at("shield_block", ew, -5.5)
				m._spawn_hit_sparks(ent["pos"], Color("#fbbf24"), 10)
				m._spawn_popup(ent["pos"], "SHIELD BLOCKED!", Color("#fbbf24"))
				_emit_combat_callout_fx(ew, "CLANG", k_dir, 1)
				ent["alert"] = "HOSTILE"
				ent["ai_state"] = "CHASE"
				ent["idle_activity"] = ""
				kicked_any = true
				kicked_ent = true
				continue

		if not kicked_any:
			kick_target_w = ew
		kicked_any = true
		kicked_ent = true
		if ent.get("kind") == "MONSTER" and first_kicked_monster.is_empty():
			first_kicked_monster = ent
		var pk: String = str(ent.get("prop_kind", ""))
		if pk in ["BOULDER", "OIL_CASK", "BRAZIER"]:
			kicked_heavy_prop = true
		# Mid-Air / Rolling VOLLEY SPIKE! (checked BEFORE normal kick impulse; strictly 2-spike capped & 460..680 px/s!)
		if footsies != null:
			var vs_res: Dictionary = footsies.evaluate_volley_spike(ent, k_dir)
			if bool(vs_res.get("is_spike", false)):
				var vs_vel: Vector2 = vs_res.get("new_vel", k_dir * 480.0)
				var vs_force: int = int(vs_res.get("force_level", 5))
				ent["volley_spike_count"] = int(vs_res.get("next_spike_count", int(ent.get("volley_spike_count", 0)) + 1))
				ent["volley_rest_t"] = 0.0
				ent["drop_kicked"] = true
				ent["launch_source"] = "VOLLEY_SPIKE"
				if float(ent.get("height_z", 0.0)) > 0.08:
					ent["vel_z"] = maxf(float(ent.get("vel_z", 0.0)), 3.2)
				if float(ent.get("stasis_timer", 0.0)) <= 0.0:
					ent["vel"] = Vector2.ZERO
				apply_impulse(ent, vs_vel, vs_force)
				var vs_hs: float = float(vs_res.get("hitstop_sec", 0.042))
				if vs_hs > 0.0:
					m.trigger_hitstop(vs_hs)
				refund_focus(float(vs_res.get("focus_gain", 8.0)))
				m.combo.register_link("VOLLEY SPIKE!")
				m._spawn_hit_sparks(ent["pos"], Color("#38bdf8"), 18)
				m._spawn_popup(ent["pos"], "⚡ VOLLEY SPIKE!", Color("#38bdf8"))
				_emit_combat_callout_fx(ew, "VOLLEY_SPIKE", k_dir, int(ent["volley_spike_count"]))
				if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("add_camera_punch_3d"):
					m.diorama_3d.add_camera_punch_3d(k_dir, 0.34)
				if apex != null and apex.has_method("report_timing"):
					apex.report_timing("PERFECT", 0, "VOLLEY_SPIKE")
				if ent["kind"] == "MONSTER":
					var vs_dmg: int = 2
					m._damage_entity(ent, vs_dmg, Color("#38bdf8"), "⚡ SPIKE -%d!" % vs_dmg, true)
				continue

		var kin: Dictionary = compute_kick_kinematics(ent, k_dir, snap_app_vel)
		var launch_spd: float = float(kin["launch_spd"])
		var force_lvl: int = int(kin["force_lvl"])
		var spd_cap_k: float = float(kin["spd_cap"])
		var spd_frac_k: float = float(kin["speed_frac"])
		var runup_mult_k: float = float(kin["runup_mult"])
		var is_boss_k: bool = bool(kin["is_boss"])

		# Street Fighter COUNTER! / PUNISH! evaluation on Monster kicks
		var k_hs_bonus_dmg: int = 0
		if ent["kind"] == "MONSTER":
			var k_hs: Dictionary = _apply_footsies_hit_state("KICK", ent, k_dir)
			launch_spd *= float(k_hs.get("impulse_mult", 1.0))
			k_hs_bonus_dmg = int(k_hs.get("bonus_dmg", 0))
		# Gear-3 Momentum Stride / Cut-Plant Momentum Transfer (never bypassing immovable or Boss gates!)
		if not is_boss_k and not mom_transfer_kick_used and footsies != null:
			var mt_k: Dictionary = footsies.consume_momentum_transfer(launch_spd)
			if bool(mt_k.get("triggered", false)):
				mom_transfer_kick_used = true
				launch_spd = minf(float(mt_k.get("boosted_impulse", launch_spd)), spd_cap_k)
				force_lvl += int(mt_k.get("force_bonus", 0))
				var mt_tag_k: String = str(mt_k.get("tag", "MOMENTUM KICK!"))
				m.combo.register_link(mt_tag_k)
				m._spawn_popup(ent["pos"], "💨 %s" % mt_tag_k, Color("#7dd3fc"))
				_emit_combat_callout_fx(ew, "MOMENTUM", k_dir, 1)
				if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("spawn_inertia_discharge_3d"):
					m.diorama_3d.spawn_inertia_discharge_3d(pw, k_dir, float(mt_k.get("impulse_mult", 1.0)) >= 1.20)
		launch_spd = minf(launch_spd, spd_cap_k)

		ent["launch_source"] = "KICK"
		if pk == "OIL_CASK":
			ent["drop_kicked"] = true
			ent["vel_z"] = maxf(float(ent.get("vel_z", 0.0)), float(kin["lob_vel_z"]))
			ent["height_z"] = maxf(float(ent.get("height_z", 0.0)), 0.22)
		elif (mom_transfer_kick_used or spd_frac_k >= 0.72) and pk in ["PRISM", "BRAZIER"]:
			ent["drop_kicked"] = true
			ent["vel_z"] = maxf(float(ent.get("vel_z", 0.0)), minf(float(kin["lob_vel_z"]), 6.6))
			ent["height_z"] = maxf(float(ent.get("height_z", 0.0)), 0.22)
		elif (mom_transfer_kick_used or spd_frac_k >= 0.75) and ent.get("kind") == "MONSTER" and get_entity_mass(ent) < 1.8:
			ent["vel_z"] = maxf(float(ent.get("vel_z", 0.0)), 3.8 + spd_frac_k * 0.8)
			ent["height_z"] = maxf(float(ent.get("height_z", 0.0)), 0.18)
		var kick_imp_v: Vector2 = k_dir * launch_spd
		if float(ent.get("teeter_timer", 0.0)) > 0.0:
			var tdir_k: Vector2 = ent.get("teeter_dir", k_dir)
			if tdir_k.length_squared() > 0.01 and k_dir.dot(tdir_k) >= -0.20:
				kick_imp_v = tdir_k.normalized() * launch_spd
		if ent.get("kind") == "MONSTER" and float(ent.get("height_z", 0.0)) > 0.18:
			trigger_air_intercept(ent, "KICK")
		ent["bounce_count"] = 0
		apply_impulse(ent, kick_imp_v, force_lvl)
		if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("add_camera_punch_3d"):
			m.diorama_3d.add_camera_punch_3d(k_dir, lerpf(0.18, 0.40, float(kin["power_frac"])))
		m.combo.register_link("KINETIC KICK")
		var spark_cnt: int = int(round(lerpf(10.0, 24.0, float(kin["power_frac"]))))
		var spark_col: Color = Color("#fde047") if bool(kin["is_max_speed"]) else Color("#fb923c")
		m._spawn_hit_sparks(ent["pos"], spark_col, spark_cnt)
		if not mom_transfer_kick_used:
			var k_pop_txt: String = "🥾 KICK!"
			var k_pop_col: Color = Color("#fb923c")
			if bool(kin["is_max_speed"]):
				k_pop_txt = "💥 TITAN CHARGE KICK!" if str_b >= 5 else ("⚡ MAX-SPEED KICK! (+%d%%)" % int(round((runup_mult_k - 1.0) * 100.0)))
				k_pop_col = Color("#fde047")
			elif bool(kin["is_running"]):
				k_pop_txt = "💨 RUN-UP KICK! (+%d%%)" % int(round((runup_mult_k - 1.0) * 100.0))
				k_pop_col = Color("#fdba74")
			elif str_b >= 5 and pk in ["BOULDER", "OIL_CASK", "BRAZIER"]:
				k_pop_txt = "🥾 TITAN KICK!"
				k_pop_col = Color("#f59e0b")
			m._spawn_popup(ent["pos"], k_pop_txt, k_pop_col)
		if int(kin.get("hg_tiers", 0)) >= 1:
			kick_hit_hg = true
			m._spawn_popup(ent["pos"], str(kin.get("hg_label", "▲ HIGH GROUND +25%")), Color("#fde047"))
		if ent["kind"] == "MONSTER":
			var k_def_foot: Dictionary = get_footing_modifiers(ent)
			var k_dmg_raw: int = 2 + k_hs_bonus_dmg + int(kin["runup_dmg_bonus"])
			var k_dmg_scale: float = float(k_foot_p.get("atk_mult", 1.0)) * float(kin.get("hg_dmg_mult", 1.0)) * float(k_def_foot.get("dmg_taken_mult", 1.0))
			var k_dmg: int = maxi(1, int(round(float(k_dmg_raw) * k_dmg_scale))) if absf(k_dmg_scale - 1.0) > 0.001 else k_dmg_raw
			if float(k_def_foot.get("dmg_taken_mult", 1.0)) > 1.01:
				m._spawn_popup(ent["pos"], "NO TRACTION!" if str(k_def_foot.get("surf", "")) == "ICE" else "OFF-BALANCE!", k_def_foot["hud_col"])
			var was_brittle_k: bool = int(ent.get("brittle_turns", 0)) > 0
			var kael_ha_k: bool = _is_overseer_kael(ent) and bool(ent.get("hyper_armor", false))
			if kael_ha_k:
				k_dmg = maxi(1, int(round(float(k_dmg) * 0.45)))
			if not _is_overseer_kael(ent):
				ent["damaged_by_player_weapon"] = true
			m._damage_entity(ent, k_dmg, Color("#94a3b8") if kael_ha_k else Color("#fb923c"), ("🛡 CRUST -%d" if kael_ha_k else "🥾 -%d") % k_dmg, not kael_ha_k)
			if was_brittle_k and int(ent.get("brittle_turns", 0)) <= 0 and m.sfx != null:
				m.sfx.play_at("ice_shatter", ew, -4.5, 1.0, true)

	var has_living_k: bool = (m.living != null and m.living.is_active_foundry())
	if (m.wow != null or has_living_k) and not kicked_ent:
		var hero_tile_k: Vector2i = p["pos"]
		var k_dir_card := Vector2i(signi(int(round(k_dir.x))), 0) if absf(k_dir.x) >= absf(k_dir.y) else Vector2i(0, signi(int(round(k_dir.y))))
		if k_dir_card == Vector2i.ZERO:
			k_dir_card = Vector2i(1, 0)
		var kick_cand_tiles: Array[Vector2i] = []
		var raw_kick_cands: Array[Vector2i] = [
			_world_to_tile(pw + k_dir * 44.0),
			hero_tile_k + k_dir_card,
			hero_tile_k + dir_i,
			_world_to_tile(pw + k_dir * 72.0),
			hero_tile_k,
		]
		for rkt: Vector2i in raw_kick_cands:
			if rkt.x < 0 or rkt.y < 0 or rkt.x >= m.map_w or rkt.y >= m.map_h:
				continue
			if not kick_cand_tiles.has(rkt):
				kick_cand_tiles.append(rkt)
		for kt: Vector2i in kick_cand_tiles:
			if kt != hero_tile_k and not _has_world_los(pw, _tile_center(kt), true):
				continue
			if (has_living_k and m.living.on_kick_tile(p, kt, k_dir_card)) or (m.wow != null and m.wow.on_kick_tile(p, kt, k_dir_card)):
				kicked_any = true
				kick_target_w = _tile_center(kt)
				break

	if kicked_any:
		# Transfer running momentum into the kick cleanly (prevents stale carry on an immediate standing follow-up)
		_kick_runup_vel = Vector2.ZERO
		_kick_runup_t = 0.0
		if footsies != null:
			footsies.open_hit_cancel("KICK")
			footsies.open_move_cancel()
		_active_swing_lock_t = 0.0
		_last_swing_verb = ""
		var is_heavy_kick: bool = (kick_runup_spd_norm >= 0.72)
		if m.sfx != null:
			m.sfx.play_kick(kick_runup_spd_norm, float(str_b), kick_target_w, is_heavy_kick)
			m.sfx.play_effort(_get_active_hero_id(), "hvy" if is_heavy_kick else "atk", pw)
			if kick_hit_hg:
				m.sfx.play_at("high_ground_hit", kick_target_w, -6.5)
		if kicked_heavy_prop and (bool(base_kin["is_max_speed"]) or str_b >= 5):
			if m.sfx != null:
				m.sfx.play_at("boom", pw + k_dir * 32.0, -9.5 + kick_pow_frac * 2.5, 0.86 if str_b >= 5 else 1.02)
			m.trigger_hitstop(0.032 if bool(base_kin["is_max_speed"]) else 0.020)
		m.trigger_directional_camera_impulse(k_dir, lerpf(3.8, 6.8, kick_pow_frac))
		m.alert_noise_grid(p["pos"], 5.5 + kick_pow_frac * 2.0)
	else:
		# Honest whiff commitment: NEVER opens hit-cancel or SC2 move-cancel!
		_active_swing_lock_t = 0.14 * k_rec_mult
		_last_swing_verb = "KICK"
		m.sfx.play("wind", -10.0, 0.92)
	if martial_combos != null:
		martial_combos.on_basic_kick_resolved(kicked_any, first_kicked_monster)

func trigger_lure() -> void:
	# HITMAN SLAG COIN LURE (Q) — Toss a gleaming metallic coin to pull UNWARY patrols into traps!
	if lure_cd > 0.0 or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return
	m.mark_player_acted()
	lure_cd = LURE_COOLDOWN
	var pw: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
	var to_tgt: Vector2 = aim_world - pw
	var throw_dir: Vector2 = to_tgt.normalized() if to_tgt.length() > 1.0 else aim_dir
	var dist: float = minf(to_tgt.length(), 6.0 * TILE_SIZE)
	# Raycast coin throw so coins bounce/stop cleanly in front of solid stone walls & closed doors (never phase into sealed rooms!)
	var dest_w: Vector2 = pw
	var ray_steps: int = maxi(1, int(ceil(dist / 12.0)))
	for ri_c in range(1, ray_steps + 1):
		var step_w: Vector2 = pw + throw_dir * (dist * float(ri_c) / float(ray_steps))
		var step_tp: Vector2i = _world_to_tile(step_w)
		if m.walls.has(step_tp) or (m.doors.has(step_tp) and not bool(m.doors[step_tp].get("open", false))):
			break
		dest_w = step_w
	if is_instance_valid(m.player_ent.get("rig3d")):
		var l_dir := Vector2i(signi(int(round(aim_dir.x))), signi(int(round(aim_dir.y))))
		(m.player_ent["rig3d"] as CharacterRig3D).face_vector(aim_dir)
		(m.player_ent["rig3d"] as CharacterRig3D).play_throw(l_dir)
	m.sfx.play("step", -10.0, 1.35)
	_spawn_coin_lure_projectile(pw, dest_w)

func trigger_interact() -> void:
	# [E] SMART INTERACT + UNIVERSAL KICK:
	# Interacts with Stairs/Shrines/Crown/Prisms/Winches/Pipes/Doors/Braziers;
	# kicks Boulders, overturns/kicks Oil Casks, and kicks enemies along aim!
	if m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return
	if flume_ride_active and flume_catch_window_active and not flume_diverted_secret:
		divert_flume_to_secret()
		return
	if m.living != null and m.living.is_crane_swing_active(m.player_ent):
		return
	var pp: Vector2i = m.player_ent["pos"]
	if pp == m.stairs_pos:
		if m.is_puzzle_mode:
			m._descend_stairs()
			return
		var alive_ov_i: Array = m.get_living_overseers()
		if not alive_ov_i.is_empty() and not m.has_crown:
			if m.sfx != null: m.sfx.play("exit_sealed_rattle", -6.5)
			m._spawn_popup(m.stairs_pos, "🔒 SEALED — SLAY OVERSEER!", Color("#f87171"))
			return
		var rem_l_i: Array = m.get_locked_seal_locks()
		if not rem_l_i.is_empty() and not m.has_crown:
			if m.sfx != null: m.sfx.play("exit_sealed_rattle", -6.5)
			m._spawn_popup(m.stairs_pos, "🔒 SEALED — RELEASE %d LOCK(S)!" % rem_l_i.size(), Color("#2dd4bf"))
			return
		if not m.get_contesting_exit_hostiles().is_empty():
			if m.sfx != null: m.sfx.play("exit_sealed_rattle", -6.5)
			m._spawn_popup(m.stairs_pos, "⚠ CONTESTED — CLEAR OR SEAL OUT PURSUERS!", Color("#f43f5e"))
			return
		if active_channel_kind != "EXIT_HATCH":
			active_channel_kind = "EXIT_HATCH"
			active_channel_t = 0.0
			active_channel_dur = EXIT_HATCH_UNLATCH_DUR
			active_channel_pos = m.stairs_pos
			active_channel_obs_id = ""
			if m.sfx != null: m.sfx.play("brass_clutch", -8.0, 0.92)
			m._spawn_popup(m.stairs_pos, "⚙ UNLATCHING HATCH...", Color("#fde047"))
		return
	var pw: Vector2 = m.player_ent.get("wpos", _tile_center(pp))
	var best: Dictionary = _find_nearest_interactable()
	var kick_tgt: Dictionary = _find_best_kick_target()
	if best.is_empty():
		trigger_kick()
		return
	var kind: String = str(best.get("ikind", ""))
	if kind in ["BOULDER", "OIL_CASK"]:
		# If cursor is actively aimed at ANY kick target (Enemy, Boulder, or Oil Cask), kick straight along aim_dir!
		if not kick_tgt.is_empty():
			trigger_kick()
			return
		# Otherwise (standing beside a Boulder/Barrel with cursor elsewhere), smart-kick it cleanly away from player!
		var pe_k: Dictionary = best["ent"]
		var pew_k: Vector2 = pe_k.get("wpos", _tile_center(pe_k["pos"]))
		var to_pk: Vector2 = pew_k - pw
		if to_pk.length() > 18.0:
			trigger_kick(to_pk.normalized())
		else:
			trigger_kick()
		return
	if kind == "BRAZIER":
		# Running straight into a Brazier launches it with full Run-Up Kick physics; standing [E] cleanly overturns it into 3x3 Fire!
		var be_run: Dictionary = best["ent"]
		var bw_run: Vector2 = be_run.get("wpos", _tile_center(be_run["pos"]))
		var to_braz_run: Vector2 = bw_run - pw
		var braz_dir: Vector2 = to_braz_run.normalized() if to_braz_run.length() > 8.0 else aim_dir
		var braz_kin: Dictionary = compute_kick_kinematics(be_run, braz_dir)
		if bool(braz_kin["is_running"]):
			if not kick_tgt.is_empty():
				trigger_kick()
			else:
				trigger_kick(braz_dir)
			return
	# Open door behind/beside player never steals [E] from an aimed Enemy, Boulder, or Oil Cask!
	if kind == "DOOR" and bool(m.doors[best["pos"]].get("open", false)) and not kick_tgt.is_empty():
		trigger_kick()
		return
	# Directly aimed enemy closer/better-aligned than an interactable gets kicked!
	if not kick_tgt.is_empty() and kick_tgt.get("kind") == "MONSTER":
		var kw_m: Vector2 = kick_tgt.get("wpos", _tile_center(kick_tgt["pos"]))
		var bw_i: Vector2 = best.get("wpos", _tile_center(best["pos"]))
		var k_dot: float = (kw_m - pw).normalized().dot(aim_dir) if kw_m.distance_to(pw) > 8.0 else 1.0
		var b_dot: float = (bw_i - pw).normalized().dot(aim_dir) if bw_i.distance_to(pw) > 8.0 else 1.0
		if k_dot >= 0.55 and (kw_m.distance_to(pw) < bw_i.distance_to(pw) or b_dot < 0.25):
			trigger_kick()
			return
	if kind != "crane_hook" and is_instance_valid(m.player_ent.get("rig3d")):
		var ip_t: Vector2i = best.get("pos", pp)
		(m.player_ent["rig3d"] as CharacterRig3D).play_interact(ip_t - pp)
	match kind:
		"SHRINE":
			m._use_leyline_shrine(best["ent"])
		"CROWN":
			m._seize_crown(best["ent"])
		"PRISM":
			var pe: Dictionary = best["ent"]
			if bool(pe.get("player_deployed_prism", false)):
				reclaim_pocket_prism(pe, false)
			else:
				var new_ori: String = SpellStack.rotate_prism_orientation(str(pe.get("orientation", "NE")))
				pe["orientation"] = new_ori
				if is_instance_valid(pe.get("ori_lbl")):
					(pe["ori_lbl"] as Label).text = "◇ %s" % new_ori
				if is_instance_valid(pe.get("prop_rig3d")):
					pe["prop_rig3d"].set_prism_orientation(new_ori)
				m.sfx.play("prism", -5.0)
				m._spawn_popup(pe["pos"], "◇ ROTATE %s" % new_ori, Color("#7dd3fc"))
		"BRAZIER":
			var be: Dictionary = best["ent"]
			var bw: Vector2 = be.get("wpos", _tile_center(be["pos"]))
			var away: Vector2 = (bw - pw).normalized()
			var tdir := Vector2i(signi(int(round(away.x))), signi(int(round(away.y))))
			m._tip_brazier_from(be["pos"], tdir if tdir != Vector2i.ZERO else Vector2i(1, 0))
		"WALL_HAZARD":
			m._rupture_wall_hazard(best["pos"], true)
		"CHANDELIER_WINCH":
			m.arch.drop_chandelier(best["chandelier"], "INTERACT")
		"DOOR":
			var dp: Vector2i = best["pos"]
			m._toggle_door(dp, not bool(m.doors[dp].get("open", false)))
		"ANVIL":
			if m.sfx != null:
				m.sfx.play_at("iron_wall_clank", _tile_center(best["pos"]), -6.0)
			m._spawn_popup(best["pos"], "⚒ CONDUCTIVE ANVIL (ZAP!)", Color("#fbbf24"))
		"SEAL_LOCK":
			var sl_ob: Dictionary = best.get("obstacle", {})
			if not sl_ob.is_empty() and not bool(sl_ob.get("is_open", false)):
				active_channel_kind = "SEAL_LOCK"
				active_channel_t = 0.0
				active_channel_dur = maxf(0.5, float(sl_ob.get("active_dur", SEAL_LOCK_CRANK_DUR)))
				active_channel_pos = sl_ob.get("pos", pp)
				active_channel_obs_id = str(sl_ob.get("id", ""))
				sl_ob["crank_frac"] = 0.02
				if m.has_method("play_entity_foundry_action"):
					m.play_entity_foundry_action(m.player_ent, "Wheel_Crank_Heavy", 0.08)
				if m.sfx != null:
					m.sfx.play("brass_clutch", -7.5, 0.96)
				m.alert_noise_grid(active_channel_pos, 4.0)
				m._spawn_popup(active_channel_pos, "⚙ CRANKING SEAL VALVE...", Color("#2dd4bf"))
		"BELLOWS_DAMPER":
			var bd_ob: Dictionary = best.get("obstacle", {})
			if not bd_ob.is_empty():
				_fire_bellows_overstoke(bd_ob)
		"SLAG_SLUICE":
			var ss_ob: Dictionary = best.get("obstacle", {})
			if not ss_ob.is_empty() and m.obstacles_sys != null and m.obstacles_sys.has_method("trigger_slag_sluice"):
				m.obstacles_sys.trigger_slag_sluice(ss_ob)
		"HOIST_SNAP":
			var hs_ob: Dictionary = best.get("obstacle", {})
			if not hs_ob.is_empty() and m.obstacles_sys != null and m.obstacles_sys.has_method("trigger_hoist_snap"):
				m.obstacles_sys.trigger_hoist_snap(pw, hs_ob)
		"SABOTEUR_PULLEY":
			var sp_ob: Dictionary = best.get("obstacle", {})
			if not sp_ob.is_empty() and m.obstacles_sys != null and m.obstacles_sys.has_method("trigger_saboteur_pulley"):
				m.obstacles_sys.trigger_saboteur_pulley(sp_ob)
		"SLAG_SEALED_GATE":
			if m.sfx != null:
				m.sfx.play_at("exit_sealed_rattle", _tile_center(best.get("pos", pp)), -6.0)
			m._spawn_popup(best.get("pos", pp), "🔥 WELDED BY SLAG — OVER-STOKE FURNACE!", Color("#fb923c"))
			m._log("🔥 Bulkhead is welded shut by cooled iron slag — Over-Stoke the Blast Furnace Throttle to melt it open!")
		"SABOTEUR_WORKBENCH":
			if m.wow != null:
				m.wow.on_interact_tile(best.get("pos", pp) as Vector2i)
		"crane_hook", "pour_valve", "stockade", "bridge_pin":
			if m.living != null:
				m.living.try_interact_by_id(kind, str(best.get("living_id", "")), m.player_ent)

func interrupt_action_channel(reason: String = "") -> void:
	if _channel_loop_active and m != null and m.sfx != null:
		m.sfx.stop_loop("_channel", 0.12)
	_channel_loop_active = false
	if active_channel_kind == "":
		return
	if active_channel_kind == "SEAL_LOCK" and m != null:
		if m.has_method("clear_entity_foundry_action") and not m.player_ent.is_empty():
			m.clear_entity_foundry_action(m.player_ent)
		for ob_c in m.obstacles:
			if str(ob_c.get("id", "")) == active_channel_obs_id and not bool(ob_c.get("is_open", false)):
				ob_c["crank_frac"] = 0.0
				ob_c["state"] = "CLOSED"
				break
	if reason != "" and m != null and not m.player_ent.is_empty():
		m._spawn_popup(m.player_ent["pos"], "⚠ %s" % reason, Color("#f43f5e"))
	active_channel_kind = ""
	active_channel_t = 0.0
	active_channel_obs_id = ""
	active_channel_pos = Vector2i(-1, -1)

func _step_action_channel(real_dt: float) -> void:
	if active_channel_kind == "" or m == null or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		if active_channel_kind != "":
			interrupt_action_channel("")
		elif _channel_loop_active and m != null and m.sfx != null:
			m.sfx.stop_loop("_channel", 0.12)
			_channel_loop_active = false
		return
	var pw: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
	var tgt_w: Vector2 = _tile_center(active_channel_pos)
	var max_reach: float = INTERACT_REACH + 10.0 if active_channel_kind == "SEAL_LOCK" else 44.0
	if pw.distance_to(tgt_w) > max_reach or is_player_airborne():
		interrupt_action_channel("")
		return
	if active_channel_kind == "EXIT_HATCH":
		if not m.get_contesting_exit_hostiles(5.5).is_empty():
			interrupt_action_channel("HATCH CONTESTED!")
			return
		active_channel_t += real_dt
		if active_channel_t >= active_channel_dur:
			active_channel_kind = ""
			active_channel_t = 0.0
			active_channel_obs_id = ""
			if m.sfx != null:
				if _channel_loop_active:
					m.sfx.stop_loop("_channel", 0.10)
					_channel_loop_active = false
				m.sfx.play_at("hatch_complete", tgt_w, -4.5, 1.0, true)
			m._descend_stairs()
		elif m.sfx != null:
			m.sfx.upsert_loop("_channel", "loop_hatch_crank", pw, -10.0, lerpf(0.90, 1.25, clampf(active_channel_t / maxf(0.1, active_channel_dur), 0.0, 1.0)), true, "Hero_Combat")
			_channel_loop_active = true
	elif active_channel_kind == "SEAL_LOCK":
		var target_ob: Dictionary = {}
		for ob_s in m.obstacles:
			if str(ob_s.get("id", "")) == active_channel_obs_id:
				target_ob = ob_s
				break
		if target_ob.is_empty() or bool(target_ob.get("is_open", false)):
			interrupt_action_channel("")
			return
		active_channel_t += real_dt
		target_ob["crank_frac"] = clampf(active_channel_t / maxf(0.25, active_channel_dur), 0.0, 1.0)
		if active_channel_t >= active_channel_dur:
			active_channel_kind = ""
			active_channel_t = 0.0
			active_channel_obs_id = ""
			if m.sfx != null:
				if _channel_loop_active:
					m.sfx.stop_loop("_channel", 0.10)
					_channel_loop_active = false
				m.sfx.play_at("valve_complete", tgt_w, -4.5, 1.0, true)
				m.sfx.play_stinger("seal_lock_released")
			if m.obstacles_sys != null:
				m.obstacles_sys.release_seal_lock(target_ob)
			if m.get_locked_seal_locks().is_empty() and m.has_method("_activate_foundry_emergency_surge"):
				m._activate_foundry_emergency_surge()
		elif m.sfx != null:
			m.sfx.upsert_loop("_channel", "loop_valve_crank", pw, -10.0, lerpf(0.90, 1.25, clampf(active_channel_t / maxf(0.1, active_channel_dur), 0.0, 1.0)), true, "Hero_Combat")
			_channel_loop_active = true

func ensure_valid_rmb_binding(auto_pick_first: bool = true) -> void:
	if m == null:
		return
	var cur_id: String = str(rmb_ability.get("id", ""))
	if cur_id != "":
		if rmb_is_belt:
			for bi in m.belt_items:
				if str((bi as Dictionary).get("id", "")) == cur_id:
					rmb_ability = bi
					var unlimited_b: bool = m.is_puzzle_mode or (m.is_sandbox_mode and m.sandbox != null and m.sandbox.unlimited_cd)
					if int(bi.get("charges", 0)) > 0 or unlimited_b:
						return
					break
		else:
			for sb in m.active_spell_bar:
				if str((sb as Dictionary).get("id", "")) == cur_id:
					rmb_ability = sb
					return
	rmb_ability = {}
	rmb_is_belt = false
	if auto_pick_first and not m.active_spell_bar.is_empty():
		rmb_ability = m.active_spell_bar[0]
		rmb_is_belt = false

func bind_rmb_ability(ab: Dictionary, is_belt: bool, allow_toggle_off: bool = false) -> void:
	if ab.is_empty() or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return
	var aid: String = str(ab.get("id", ""))
	var unlimited_sb: bool = m.is_sandbox_mode and m.sandbox != null and m.sandbox.unlimited_cd
	if is_belt and int(ab.get("charges", 0)) <= 0 and not m.is_puzzle_mode and not unlimited_sb:
		if m.sfx != null: m.sfx.play("ui_error", -13.5)
		m._log("Empty belt slot — loot more Flasks & Scrolls!")
		return
	if allow_toggle_off and not rmb_ability.is_empty() and str(rmb_ability.get("id", "")) == aid:
		rmb_ability = {}
		rmb_is_belt = false
		rmb_preview_timer = 0.0
		if m.sfx != null: m.sfx.play("ui_click", -14.0)
		m._log("RMB unbound — press [1–8] or click any spell/flask to assign Right-Click!")
		m._refresh_hud()
		return
	rmb_ability = ab
	rmb_is_belt = is_belt
	rmb_preview_timer = 1.65
	if m.sfx != null: m.sfx.play("ui_arm", -13.0)
	m._log("🎯 RMB BOUND: [%s %s] — Right-Click to cast at cursor!" % [str(ab.get("icon", "")), str(ab.get("name", "Ability"))])
	m._refresh_hud()

func fire_rmb_ability() -> bool:
	if m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return false
	if martial_combos != null and martial_combos.try_consume_rmb_press():
		return true
	if not rmb_ability.is_empty():
		ensure_valid_rmb_binding(false)
	if rmb_ability.is_empty():
		on_rmb_pressed()
		return true
	var ab_cast: Dictionary = rmb_ability
	var belt_cast: bool = rmb_is_belt
	var cast_id: String = str(ab_cast.get("id", ""))
	var prev_casts: int = m.spells_cast
	cast_ability_instant(ab_cast, belt_cast)
	if not belt_cast and m.spells_cast > prev_casts and martial_combos != null:
		martial_combos.on_rmb_cast_resolved(cast_id)
	var unlimited_b: bool = m.is_puzzle_mode or (m.is_sandbox_mode and m.sandbox != null and m.sandbox.unlimited_cd)
	if belt_cast and not unlimited_b and int(ab_cast.get("charges", 0)) <= 0:
		ensure_valid_rmb_binding(true)
		m._refresh_hud()
	return true

func arm_ability(ab: Dictionary, is_belt: bool) -> void:
	if ab.is_empty() or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return
	var aid: String = str(ab.get("id", ""))
	var unlimited_sb: bool = m.is_sandbox_mode and m.sandbox != null and m.sandbox.unlimited_cd
	if is_belt:
		if int(ab.get("charges", 0)) <= 0 and not m.is_puzzle_mode and not unlimited_sb:
			if m.sfx != null: m.sfx.play("ui_error", -13.5)
			m._log("Empty belt slot — loot more Flasks & Scrolls!")
			return
	else:
		var rem_cd: float = float(ability_cd_sec.get(aid, 0.0))
		if rem_cd > 0.05 and not m.is_puzzle_mode and not unlimited_sb:
			if m.sfx != null: m.sfx.play("ui_error", -13.5)
			m._spawn_popup(m.player_ent["pos"], "⏳ %.1fs" % rem_cd, Color("#94a3b8"))
			return
	# Clicking the same armed ability toggles it off; otherwise arms live 360° cursor aim!
	if not armed_ability.is_empty() and str(armed_ability.get("id", "")) == aid:
		if m.sfx != null: m.sfx.play("ui_click", -14.0)
		cancel_armed_ability()
		return
	armed_ability = ab
	armed_is_belt = is_belt
	if m.sfx != null: m.sfx.play("ui_arm", -13.0)
	m._log("🎯 AIMING [%s %s] — Move cursor to aim 360° & Left-Click to fire! (Right-Click / Esc to cancel)" % [str(ab.get("icon", "")), str(ab.get("name", "Ability"))])
	m._refresh_hud()

func cancel_armed_ability() -> void:
	armed_ability = {}
	armed_is_belt = false
	if is_instance_valid(spell_preview_line):
		spell_preview_line.visible = false
	if is_instance_valid(spell_preview_lbl):
		spell_preview_lbl.visible = false
	m._refresh_hud()

func fire_armed_ability() -> bool:
	if armed_ability.is_empty():
		return false
	var ab: Dictionary = armed_ability
	var ib: bool = armed_is_belt
	armed_ability = {}
	armed_is_belt = false
	if is_instance_valid(spell_preview_line):
		spell_preview_line.visible = false
	if is_instance_valid(spell_preview_lbl):
		spell_preview_lbl.visible = false
	cast_ability_instant(ab, ib)
	return true

func reclaim_pocket_prism(pe: Dictionary, via_walk: bool = false) -> bool:
	if pe.is_empty() or int(pe.get("hp", 0)) <= 0 or not bool(pe.get("player_deployed_prism", false)):
		return false
	if via_walk:
		var has_room: bool = false
		for bi_r in m.belt_items:
			var bid_r: Dictionary = bi_r as Dictionary
			if str(bid_r.get("id", "")) == "belt_pocket_prism":
				var mx_r: int = maxi(2, int(bid_r.get("max_charges", 2)))
				if int(bid_r.get("charges", 0)) < mx_r:
					has_room = true
				break
		if not has_room:
			return false
	var pp_r: Vector2i = pe.get("pos", Vector2i.ZERO)
	pe["hp"] = 0
	pe["dead_handled"] = true
	var raw_node: Variant = pe.get("node")
	if is_instance_valid(raw_node):
		(raw_node as Node).queue_free()
	var raw_rig: Variant = pe.get("prop_rig3d")
	if is_instance_valid(raw_rig):
		(raw_rig as Node).queue_free()
	var raw_arr: Variant = pe.get("stasis_arrow")
	if is_instance_valid(raw_arr):
		(raw_arr as Node).queue_free()
	m.entities.erase(pe)
	m.mark_nav_dirty()
	m.grant_or_refill_belt_item("belt_pocket_prism", 1, true)
	if m.sfx != null:
		m.sfx.play("prism", -6.5, 1.25)
	m._spawn_popup(pp_r, "◇ PRISM RECLAIMED!", Color("#7dd3fc"))
	m._refresh_hud()
	return true

func quick_cast_active_belt() -> bool:
	if m == null or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return false
	var bi: Dictionary = m.get_active_belt_item()
	if bi.is_empty():
		if m.sfx != null:
			m.sfx.play("ui_error", -13.5)
		m._log("No Belt tool equipped!")
		return false
	cast_ability_instant(bi, true)
	return true

func cast_ability_instant(ab: Dictionary, is_belt: bool) -> void:
	if ab.is_empty() or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		return
	m.mark_player_acted(_world_to_tile(aim_world), 3)
	var aid: String = str(ab.get("id", ""))
	var unlimited_sb: bool = m.is_sandbox_mode and m.sandbox != null and m.sandbox.unlimited_cd
	var verb_ab: String = "BELT" if is_belt else "SPELL"
	var buf_win_s: float = float(CombatFootsiesScript.BALANCE["input_buffer_ttl"])
	var in_hitstop_s: bool = (m.hitstop_timer > 0.0001)
	if is_belt:
		if int(ab.get("charges", 0)) <= 0 and not m.is_puzzle_mode and not unlimited_sb:
			if m.sfx != null: m.sfx.play("ui_error", -13.5)
			m._log("Empty belt slot — loot more Flasks & Scrolls!")
			return
	else:
		var rem_cd: float = float(ability_cd_sec.get(aid, 0.0))
		if rem_cd > 0.05 and not m.is_puzzle_mode and not unlimited_sb:
			if footsies != null and footsies.can_hit_cancel_into("SPELL") and rem_cd <= 0.22:
				footsies.consume_hit_cancel()
				ability_cd_sec.erase(aid)
				_active_swing_lock_t = 0.0
				_last_swing_verb = ""
			else:
				if not _draining_input_buffer and footsies != null and (rem_cd <= buf_win_s + 0.05 or in_hitstop_s):
					footsies.queue_input("SPELL", {"ab": ab, "is_belt": false})
				else:
					if m.sfx != null: m.sfx.play("ui_error", -13.5)
					m._spawn_popup(m.player_ent["pos"], "⏳ %.1fs" % rem_cd, Color("#94a3b8"))
				return
	if footsies != null and footsies.can_hit_cancel_into(verb_ab):
		footsies.consume_hit_cancel()
		_active_swing_lock_t = 0.0
		_last_swing_verb = ""

	# Resolve target tile — with generous mid-flight entity snap for Bullet-Time barrel/boulder combos!
	var pw: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
	var clamped_w: Vector2 = aim_world
	if (clamped_w - pw).length() > 7.5 * TILE_SIZE:
		clamped_w = pw + (clamped_w - pw).normalized() * 7.5 * TILE_SIZE
	var gp: Vector2i = _world_to_tile(clamped_w)

	# Snap cursor tile onto any moving Oil Cask / Boulder / Monster within 36 px of cursor!
	var best_snap_d: float = 36.0
	for ent in m.entities:
		if ent == m.player_ent or int(ent.get("hp", 0)) <= 0:
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var d_cur: float = ew.distance_to(clamped_w)
		if d_cur < best_snap_d:
			best_snap_d = d_cur
			gp = ent["pos"]

	if not m.is_puzzle_mode and not unlimited_sb:
		if is_belt:
			ab["charges"] = maxi(0, int(ab.get("charges", 1)) - 1)
		else:
			var cd_s: float
			if ab.has("cooldown_sec"):
				cd_s = maxf(0.60, float(ab["cooldown_sec"]) * float(_pstat("spell_cd_mult", 1.0)))
			else:
				var base_turns: int = int(ab.get("cooldown", 1))
				cd_s = maxf(0.60, float(base_turns) * 1.45 * float(_pstat("spell_cd_mult", 1.0)))
			if m._has_relic("RELIC_HOURGLASS"):
				cd_s = maxf(0.60, cd_s * 0.75)
			ability_cd_sec[aid] = cd_s
			if str(ab.get("kinetic_kind", "")) == "PUSH_TARGET" and m._has_relic("RELIC_VACUUM_GALE"):
				for other_aid in ability_cd_sec.keys().duplicate():
					if str(other_aid) != aid:
						var rem_v: float = float(ability_cd_sec[other_aid]) - 1.0
						if rem_v <= 0.05:
							ability_cd_sec.erase(other_aid)
						else:
							ability_cd_sec[other_aid] = rem_v

	m.spells_cast += 1
	var kkind: String = str(ab.get("kinetic_kind", ""))
	if m.sfx != null:
		var sp_key_rt: String = kkind if (is_belt and not kkind.is_empty()) else (aid if not aid.is_empty() else kkind)
		m.sfx.play_spell_cast(sp_key_rt, _tile_center(gp), false, 0)
	if is_instance_valid(m.player_ent.get("rig3d")):
		(m.player_ent["rig3d"] as CharacterRig3D).face_vector(aim_dir)
		(m.player_ent["rig3d"] as CharacterRig3D).play_cast()
	var acol: Color = ab.get("color", Color("#38bdf8"))
	m._spawn_spell_cast_flash(m.player_ent["pos"], acol)
	_trigger_spell_portrait_flash(kkind, acol)
	if kkind in ["COAT_WET", "COAT_OIL", "COAT_ACID", "EXPLOSIVE_GAS_VENT", "SMOKE_VEIL", "CONJURE_BOULDER", "IGNITE_TILE", "SNUFF_ECLIPSE", "CATALYST_BOIL", "VACUUM_IMPLOSION"]:
		var hand_w: Vector2 = pw + Vector2(0.0, float(m.player_ent.get("visual_elev_y", 0.0)) - 16.0) + aim_dir * 12.0
		var land_w: Vector2 = _tile_center(gp) + Vector2(0.0, m._elev_y_offset(m._get_elev(gp)))
		_spawn_lobbed_spell_arc_fx(hand_w, land_w, acol, kkind)
	if kkind == "BEAM_LIGHTNING":
		fire_arc_conduit_360(false)
	elif kkind == "PUSH_TARGET":
		var is_recoil_tgt: bool = ((clamped_w - pw).length() < 34.0) or ((gp - m.player_ent["pos"]).length() <= 2.3 and (m.walls.has(gp) or m.ramps.has(gp) or (m.doors.has(gp) and not bool(m.doors[gp].get("open", false))) or (not m._get_entity_at(gp).is_empty() and m._is_immovable(m._get_entity_at(gp)))))
		if is_recoil_tgt:
			m._run_kinetic_kind("PUSH_TARGET", gp)
		else:
			fire_gale_cone_360(pw, aim_dir)
	elif kkind == "RADIAL_PUSH":
		_cast_torvald_seismic_stomp(ab, gp)
	elif kkind == "CHAIN_YANK":
		_cast_torvald_chain_yank(ab, gp, clamped_w)
	elif kkind == "BULL_CHARGE_RAM":
		_cast_torvald_bull_ram(ab, gp)
	elif kkind == "SIEGE_WARCRY":
		_cast_torvald_siege_warcry(ab, gp)
	else:
		m._run_kinetic_kind(kkind, gp)
		# Fire / Catalyst Boil cast directly onto a Bellows Damper over-stokes the furnace!
		if kkind in ["IGNITE_TILE", "CATALYST_BOIL"] and m.obstacles_sys != null and m.obstacles_sys.has_method("find_interactive_obstacle_near"):
			var f_ob: Dictionary = m.obstacles_sys.find_interactive_obstacle_near(_tile_center(gp), 52.0)
			if not f_ob.is_empty() and str(f_ob.get("kind", "")) == "BELLOWS_DAMPER":
				_fire_bellows_overstoke(f_ob)
	m._refresh_hud()

func _trigger_spell_portrait_flash(kkind: String, fallback_col: Color) -> void:
	if m == null or m.ui == null or not m.ui.has_method("trigger_portrait_spell_flash"):
		return
	var col: Color = fallback_col
	var inten: float = 0.95
	match kkind:
		"BEAM_LIGHTNING":
			col = Color(0.76, 0.96, 1.0)
			inten = 1.35
		"IGNITE_TILE", "CATALYST_BOIL":
			col = Color(1.0, 0.50, 0.14)
			inten = 1.25
		"FREEZE_LINE", "RICOCHET_WARD", "CONJURE_PRISM":
			col = Color(0.28, 0.68, 1.0)
			inten = 1.15
		"COAT_WET", "VACUUM_IMPLOSION", "PUSH_TARGET":
			col = Color(0.68, 0.92, 0.98)
			inten = 1.05
		"COAT_ACID", "EXPLOSIVE_GAS_VENT":
			col = Color(0.46, 0.94, 0.24)
			inten = 1.10
		"SMOKE_VEIL", "SNUFF_ECLIPSE", "COAT_OIL":
			col = Color(0.48, 0.28, 0.72)
			inten = 0.78
		"PHASE_SWAP", "KINETIC_TETHER":
			col = Color(0.78, 0.42, 1.0)
			inten = 1.10
		"MAGNET_PULSE":
			col = Color(0.42, 0.70, 1.0)
			inten = 1.10
		"RADIAL_PUSH", "CONJURE_BOULDER", "CHAIN_YANK", "BULL_CHARGE_RAM", "SIEGE_WARCRY":
			col = Color(0.92, 0.68, 0.34)
			inten = 0.95
	m.ui.trigger_portrait_spell_flash(col, aim_dir.x, inten)

func _consume_inertia_for_active(min_thresh: float = 30.0) -> Dictionary:
	if footsies != null and footsies.has_method("consume_physical_inertia"):
		var res: Dictionary = footsies.consume_physical_inertia(min_thresh)
		_mirror_inertia()
		if bool(res.get("triggered", false)) and m != null and not m.player_ent.is_empty():
			var pw_a: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
			var is_sup_a: bool = bool(res.get("supercharged", false))
			if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("spawn_inertia_discharge_3d"):
				m.diorama_3d.spawn_inertia_discharge_3d(pw_a, aim_dir, is_sup_a)
			m._spawn_popup(m.player_ent["pos"], "⚡ SUPERCHARGED!" if is_sup_a else "⚡ INERTIA SURGE!", Color("#fef08a") if is_sup_a else Color("#fb923c"))
		return res
	return {"triggered": false, "frac": 0.0, "raw_inertia": torvald_momentum, "dmg_bonus": 0, "kb_mult": 1.0, "poise_mult": 1.0, "force_bonus": 0, "supercharged": false}

func _cast_torvald_seismic_stomp(ab: Dictionary, _gp: Vector2i) -> void:
	var p: Dictionary = m.player_ent
	var pp: Vector2i = p["pos"]
	var pw: Vector2 = p.get("wpos", _tile_center(pp))
	var aid: String = str(ab.get("id", "h_torv_stomp"))
	var has_shatter: bool = _has_morph(aid, "stomp_shatter")
	var has_aftershock: bool = _has_morph(aid, "stomp_aftershock")
	var pi_res: Dictionary = _consume_inertia_for_active(30.0)
	var supercharged: bool = bool(pi_res.get("supercharged", false))
	var rad_tiles: float = (2.6 if not has_shatter else 2.6 * 1.40) + (0.45 if supercharged else 0.0)
	var rad_px: float = rad_tiles * TILE_SIZE
	var kb_spd: float = (340.0 if not supercharged else 460.0) * float(pi_res.get("kb_mult", 1.0))
	var poise_hit: float = (18.0 if not supercharged else 26.0) * float(pi_res.get("poise_mult", 1.0))
	var dmg_base: int = (6 if not supercharged else 10) + int(pi_res.get("dmg_bonus", 0))
	var f_lvl: int = 5 + int(pi_res.get("force_bonus", 0))
	for ent in m.entities.duplicate():
		if ent == p or int(ent.get("hp", 0)) <= 0:
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var dist: float = ew.distance_to(pw)
		if dist > rad_px + float(ent.get("radius", 14.0)):
			continue
		var push_d: Vector2 = (ew - pw).normalized() if dist > 4.0 else aim_dir
		if ent.get("kind") == "MONSTER":
			if has_shatter:
				if ent.has("shield_dir"):
					ent["_saved_shield_dir"] = ent["shield_dir"]
					ent.erase("shield_dir")
				if int(ent.get("armor", 0)) > 0:
					ent["armor_crack_timer"] = maxf(float(ent.get("armor_crack_timer", 0.0)), 5.0)
					ent["temp_armor_shred"] = maxi(3, int(ent.get("temp_armor_shred", 1)))
				ent["brittle_turns"] = maxi(3, int(ent.get("brittle_turns", 0)))
			ent["vel_z"] = maxf(float(ent.get("vel_z", 0.0)), 4.2 if supercharged else 3.2)
			ent["height_z"] = maxf(float(ent.get("height_z", 0.0)), 0.16)
			m._damage_entity(ent, dmg_base, Color("#4ade80"), ("⚡ SHATTER-QUAKE -%d!" if has_shatter else "💥 STOMP -%d!") % dmg_base, true)
			if int(ent.get("hp", 0)) > 0:
				apply_poise_damage(ent, poise_hit, push_d)
				apply_impulse(ent, push_d * kb_spd, f_lvl)
		elif ent.get("kind") == "PROP":
			if str(ent.get("prop_kind", "")) == "CRUMBLING_PILLAR":
				var pdir := Vector2i(signi(int(round(push_d.x))), signi(int(round(push_d.y))))
				m._collapse_pillar(ent, pdir if pdir != Vector2i.ZERO else Vector2i(1, 0))
				_add_inertia_burst(30.0, 0.75)
			elif not m._is_immovable(ent):
				apply_impulse(ent, push_d * kb_spd, f_lvl)
	# Breach nearby cracked walls (and shatter 3x3 plates with stomp_shatter)
	var span_r: int = 1 if not has_shatter else 2
	for dy_s in range(-span_r, span_r + 1):
		for dx_s in range(-span_r, span_r + 1):
			var tp_s: Vector2i = pp + Vector2i(dx_s, dy_s)
			if m.walls.has(tp_s) and str(m.walls.get(tp_s, "")) == "CRACKED_WALL":
				m._breach_cracked_wall(tp_s)
			elif has_shatter and m.destruct != null and absi(dx_s) <= 1 and absi(dy_s) <= 1 and m.walls.has(tp_s):
				m.destruct.damage_wall_at(tp_s, 18, "HEAVY_KINETIC", Vector2i(dx_s, dy_s))
	if has_aftershock:
		_pending_aftershocks.append({
			"timer": 0.65,
			"center_tile": pp,
			"center_w": pw,
			"radius_px": rad_px * 1.15,
			"poise_dmg": poise_hit * 2.0,
			"dmg": maxi(4, int(round(float(dmg_base) * 0.75))),
			"supercharged": supercharged,
		})
		m._spawn_popup(pp, "AFTERSHOCK PRIMED!", Color("#fde047"))
	m._spawn_shockwave(pp, rad_px, Color("#4ade80") if not supercharged else Color("#fef08a"), 0.022)
	m._spawn_hit_sparks(pp, Color("#4ade80"), 18 if supercharged else 12)
	m._spawn_popup(pp, ("⚡ SUPER STOMP!" if supercharged else ("SHATTER-QUAKE!" if has_shatter else "SEISMIC STOMP!")), Color("#4ade80"))
	m.shake_strength = maxf(m.shake_strength, 6.2 if supercharged else 4.8)
	m.trigger_hitstop(0.045)
	m.alert_noise_grid(pp, 8.5)
	if m.wow != null:
		m.wow.on_explosion_or_blast(pp, 2, false, true)

func _step_pending_aftershocks(sim_dt: float) -> void:
	if _pending_aftershocks.is_empty():
		return
	for i in range(_pending_aftershocks.size() - 1, -1, -1):
		var item: Dictionary = _pending_aftershocks[i]
		var rem: float = float(item.get("timer", 0.0)) - maxf(0.0, sim_dt)
		item["timer"] = rem
		if rem > 0.0:
			continue
		_pending_aftershocks.remove_at(i)
		var c_tile: Vector2i = item.get("center_tile", Vector2i.ZERO)
		var c_w: Vector2 = item.get("center_w", _tile_center(c_tile))
		var r_px: float = float(item.get("radius_px", 140.0))
		var p_dmg: float = float(item.get("poise_dmg", 28.0))
		var dmg_a: int = int(item.get("dmg", 5))
		for ent in m.entities.duplicate():
			if ent == m.player_ent or int(ent.get("hp", 0)) <= 0 or ent.get("kind") != "MONSTER":
				continue
			var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
			var d: float = ew.distance_to(c_w)
			if d > r_px:
				continue
			var to_c: Vector2 = (c_w - ew).normalized() if d > 4.0 else Vector2.ZERO
			m._damage_entity(ent, dmg_a, Color("#fde047"), "AFTERSHOCK -%d!" % dmg_a, true)
			if int(ent.get("hp", 0)) > 0:
				var was_stag: bool = float(ent.get("stagger_timer", 0.0)) > 0.0
				apply_poise_damage(ent, p_dmg, to_c)
				if was_stag and to_c.length_squared() > 0.01:
					apply_impulse(ent, to_c * 320.0, 4)
		m._spawn_shockwave(c_tile, r_px, Color("#fde047"), 0.020)
		m._spawn_popup(c_tile, "AFTERSHOCK!", Color("#fde047"))
		m.shake_strength = maxf(m.shake_strength, 5.0)
		if m.sfx != null:
			m.sfx.play_at("boom", c_w, -6.0, 0.90)

func _cast_torvald_chain_yank(ab: Dictionary, _gp: Vector2i, clamped_w: Vector2) -> void:
	var p: Dictionary = m.player_ent
	var pp: Vector2i = p["pos"]
	var pw: Vector2 = p.get("wpos", _tile_center(pp))
	var aid: String = str(ab.get("id", "h_torv_chain"))
	var has_shackle: bool = _has_morph(aid, "chain_shackle")
	var has_anchor: bool = _has_morph(aid, "chain_anchor")
	var pi_res: Dictionary = _consume_inertia_for_active(30.0)
	var supercharged: bool = bool(pi_res.get("supercharged", false))
	var c_dir: Vector2 = (clamped_w - pw).normalized() if clamped_w.distance_squared_to(pw) > 16.0 else aim_dir.normalized()
	var max_range: float = 7.0 * TILE_SIZE
	var hit_ent: Dictionary = {}
	var best_proj: float = max_range + 1.0
	for ent in m.entities:
		if ent == p or int(ent.get("hp", 0)) <= 0:
			continue
		if ent.get("kind") != "MONSTER" and not (str(ent.get("prop_kind", "")) in ["OIL_CASK", "BOULDER", "BRAZIER", "PRISM"]):
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var to_e: Vector2 = ew - pw
		var proj_d: float = to_e.dot(c_dir)
		if proj_d <= 8.0 or proj_d > max_range:
			continue
		var perp_d: float = absf(to_e.cross(c_dir))
		if perp_d <= float(ent.get("radius", 14.0)) + 26.0 and proj_d < best_proj and _has_world_los(pw, ew):
			best_proj = proj_d
			hit_ent = ent
	if hit_ent.is_empty():
		if has_anchor:
			# Anchor-Reel onto wall/pillar vaults Torvald forward!
			var anchor_w: Vector2 = pw
			for s in range(1, 14):
				var test_w: Vector2 = pw + c_dir * (float(s) * 24.0)
				var tp_w: Vector2i = _world_to_tile(test_w)
				if m.walls.has(tp_w):
					break
				anchor_w = test_w
			var new_pw_a: Vector2 = _move_body_with_tile_collision(p, pw, anchor_w - pw, true)
			p["wpos"] = new_pw_a
			p["pos"] = _world_to_tile(new_pw_a)
			_add_inertia_burst(30.0, 0.70)
			m._spawn_popup(p["pos"], "⛓ ANCHOR VAULT!", Color("#60a5fa"))
			m._spawn_hit_sparks(p["pos"], Color("#60a5fa"), 12)
		else:
			m._spawn_popup(pp, "⛓ CHAIN WHIFF!", Color("#94a3b8"))
		return
	var target_w_orig: Vector2 = hit_ent.get("wpos", _tile_center(hit_ent["pos"]))
	var yank_dest: Vector2 = pw + c_dir * 52.0
	if has_shackle:
		# Find a second nearby target and collide both toward their midpoint!
		var second_ent: Dictionary = {}
		var best_d2: float = 3.2 * TILE_SIZE
		for ent2 in m.entities:
			if ent2 == p or ent2 == hit_ent or int(ent2.get("hp", 0)) <= 0:
				continue
			if ent2.get("kind") != "MONSTER" and not (str(ent2.get("prop_kind", "")) in ["OIL_CASK", "BOULDER", "BRAZIER"]):
				continue
			var d2: float = (ent2.get("wpos", _tile_center(ent2["pos"])) as Vector2).distance_to(target_w_orig)
			if d2 < best_d2:
				best_d2 = d2
				second_ent = ent2
		if not second_ent.is_empty():
			var w2: Vector2 = second_ent.get("wpos", _tile_center(second_ent["pos"]))
			var mid_w: Vector2 = (target_w_orig + w2) * 0.5
			var mid_tp: Vector2i = _world_to_tile(mid_w)
			if not m.walls.has(mid_tp) and not m.chasms.has(mid_tp):
				hit_ent["wpos"] = mid_w - (w2 - target_w_orig).normalized() * 14.0
				hit_ent["pos"] = _world_to_tile(hit_ent["wpos"])
				second_ent["wpos"] = mid_w + (w2 - target_w_orig).normalized() * 14.0
				second_ent["pos"] = _world_to_tile(second_ent["wpos"])
			for t_sh in [hit_ent, second_ent]:
				if t_sh.get("kind") == "MONSTER":
					m._damage_entity(t_sh, 6 + int(pi_res.get("dmg_bonus", 0)), Color("#60a5fa"), "⛓ TWIN-SHACKLE -%d!" % (6 + int(pi_res.get("dmg_bonus", 0))), true)
					apply_poise_damage(t_sh, 12.0 * float(pi_res.get("poise_mult", 1.0)), -c_dir)
			_add_inertia_burst(30.0, 0.75)
			if m.has_method("add_xp"):
				m.add_xp(3, "Twin-Shackle")
			m._spawn_popup(mid_tp, "⛓ TWIN-SHACKLE SLAM!", Color("#60a5fa"))
			m._spawn_hit_sparks(mid_tp, Color("#60a5fa"), 18)
			m.combo.register_link("TWIN-SHACKLE!")
			return
	var yd_tp: Vector2i = _world_to_tile(yank_dest)
	if not m.walls.has(yd_tp) and not m.chasms.has(yd_tp):
		hit_ent["wpos"] = yank_dest
		hit_ent["pos"] = yd_tp
	if hit_ent.get("kind") == "MONSTER":
		var broke_g: bool = hit_ent.has("shield_dir")
		if broke_g:
			hit_ent["_saved_shield_dir"] = hit_ent["shield_dir"]
			hit_ent.erase("shield_dir")
		var y_dmg: int = (6 if supercharged else 4) + int(pi_res.get("dmg_bonus", 0))
		m._damage_entity(hit_ent, y_dmg, Color("#60a5fa"), "⛓ YANK -%d!" % y_dmg, true)
		var y_poise: float = (20.0 if supercharged else 14.0) * float(pi_res.get("poise_mult", 1.0))
		if has_anchor and (int(hit_ent.get("armor", 0)) > 0 or broke_g or bool(hit_ent.get("heavy_mass", false))):
			y_poise = maxf(y_poise, float(hit_ent.get("poise_max", 28.0)) + 2.0)
		apply_poise_damage(hit_ent, y_poise, -c_dir)
	m._spawn_hit_sparks(hit_ent["pos"], Color("#60a5fa"), 14)
	m._spawn_popup(hit_ent["pos"], "⛓ ANCHOR-REEL!" if has_anchor else "⛓ CHAIN-YANK!", Color("#60a5fa"))
	m.combo.register_link("CHAIN-YANK!")
	m.trigger_hitstop(0.036)

func _cast_torvald_bull_ram(ab: Dictionary, _gp: Vector2i) -> void:
	var p: Dictionary = m.player_ent
	var aid: String = str(ab.get("id", "h_torv_ram"))
	var pi_res: Dictionary = _consume_inertia_for_active(30.0)
	_ram_active_t = 0.34
	_ram_dir = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	_ram_hit_ids.clear()
	_ram_morph = "ram_battering" if _has_morph(aid, "ram_battering") else ("ram_cleave" if _has_morph(aid, "ram_cleave") else "")
	_ram_supercharged = bool(pi_res.get("supercharged", false))
	if _ram_morph == "ram_cleave":
		_ram_cleave_prime_t = 2.0
	m._spawn_popup(p["pos"], "🐂 BATTERING RAM!" if _ram_morph == "ram_battering" else ("🐂 JUGGERNAUT CLEAVE!" if _ram_morph == "ram_cleave" else "🐂 BULL-CHARGE RAM!"), Color("#fb923c"))
	if m.sfx != null:
		m.sfx.play_at("roll", p.get("wpos", _tile_center(p["pos"])), -5.0, 0.92)

func _step_bull_ram_collisions(pw: Vector2, pp: Vector2i) -> void:
	var rdir: Vector2 = _ram_dir.normalized() if _ram_dir.length_squared() > 0.001 else aim_dir
	var dir_i := Vector2i(signi(int(round(rdir.x))), signi(int(round(rdir.y))))
	var is_bat: bool = (_ram_morph == "ram_battering")
	var is_clv: bool = (_ram_morph == "ram_cleave")
	var hit_rad: float = 64.0 if is_clv else 42.0
	for ent in m.entities.duplicate():
		if ent == m.player_ent or int(ent.get("hp", 0)) <= 0:
			continue
		var eid: String = str(ent.get("id", str(ent.get("pos", Vector2i.ZERO))))
		if _ram_hit_ids.has(eid):
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		if ew.distance_to(pw) > hit_rad + float(ent.get("radius", 14.0)):
			continue
		_ram_hit_ids[eid] = true
		if ent.get("kind") == "MONSTER":
			var r_dmg: int = (9 if _ram_supercharged else 6) + (2 if is_bat else 0)
			m._damage_entity(ent, r_dmg, Color("#fb923c"), "🐂 RAM -%d!" % r_dmg, true)
			if int(ent.get("hp", 0)) > 0:
				apply_poise_damage(ent, 16.0 if not is_bat else 24.0, rdir)
				apply_impulse(ent, rdir * (520.0 if is_bat else 380.0), 6 if is_bat else 4)
		elif ent.get("kind") == "PROP" and str(ent.get("prop_kind", "")) == "CRUMBLING_PILLAR" and is_bat:
			m._collapse_pillar(ent, dir_i if dir_i != Vector2i.ZERO else Vector2i(1, 0))
			_add_inertia_burst(30.0, 0.75)
	var front_tp: Vector2i = _world_to_tile(pw + rdir * 32.0)
	if m.doors.has(front_tp) and not bool(m.doors[front_tp].get("open", false)):
		m.doors[front_tp]["barred"] = false
		m._toggle_door(front_tp, true)
		m.combo.register_link("RAM DOOR BREACH!")
	elif is_bat and m.walls.has(front_tp) and str(m.walls.get(front_tp, "")) == "CRACKED_WALL":
		m._breach_cracked_wall(front_tp)
		_add_inertia_burst(30.0, 0.75)
		m.combo.register_link("RAM WALL BREACH!")

func _cast_torvald_siege_warcry(ab: Dictionary, _gp: Vector2i) -> void:
	var p: Dictionary = m.player_ent
	var pp: Vector2i = p["pos"]
	var pw: Vector2 = p.get("wpos", _tile_center(pp))
	var aid: String = str(ab.get("id", "h_torv_warcry"))
	var has_brace: bool = _has_morph(aid, "warcry_brace")
	var has_bellow: bool = _has_morph(aid, "warcry_bellow")
	var pi_res: Dictionary = _consume_inertia_for_active(30.0)
	var supercharged: bool = bool(pi_res.get("supercharged", false))
	if not bool(pi_res.get("triggered", false)):
		_add_inertia_burst(25.0, 0.75)
	var ward_gain: int = 8 if has_brace else 4
	p["ward"] = int(p.get("ward", 0)) + ward_gain
	if has_brace:
		warcry_brace_t = 4.0
		warcry_parry_bonus_s = 0.04
	var cone_px: float = (5.5 if has_bellow else 3.5) * TILE_SIZE + (0.6 * TILE_SIZE if supercharged else 0.0)
	var w_poise: float = (18.0 if has_bellow else 10.0) * float(pi_res.get("poise_mult", 1.0))
	var c_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	for ent in m.entities.duplicate():
		if ent == p or int(ent.get("hp", 0)) <= 0 or ent.get("kind") != "MONSTER":
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var to_e: Vector2 = ew - pw
		var d: float = to_e.length()
		if d > cone_px:
			continue
		if d > 20.0 and to_e.normalized().dot(c_dir) < (0.05 if not has_brace else -1.0):
			continue
		ent["alert"] = "HOSTILE"
		ent["ai_state"] = "CHASE"
		if float(ent.get("windup_timer", 0.0)) > 0.0:
			ent["windup_timer"] = 0.0
			ent["windup_kind"] = ""
			ent["combat_phase"] = "RECOVERY"
			ent["recovery_timer"] = 0.65
			if is_instance_valid(ent.get("rig3d")):
				(ent["rig3d"] as CharacterRig3D).stop_windup()
			m._spawn_popup(ent["pos"], "INTERRUPTED!", Color("#fbbf24"))
		apply_poise_damage(ent, w_poise, c_dir)
		if has_bellow and int(ent.get("hp", 0)) > 0:
			apply_impulse(ent, to_e.normalized() * (340.0 if supercharged else 260.0), 4)
	if has_bellow:
		for ch_w in m.chandeliers:
			if bool(ch_w.get("dropped", false)):
				continue
			var cw_pos: Vector2 = _tile_center(ch_w.get("pos", ch_w.get("winch_pos", pp)))
			if cw_pos.distance_to(pw) <= cone_px + 48.0:
				impulse_chandelier(ch_w, c_dir, 2.6)
	m._spawn_shockwave(pp, cone_px, Color("#fbbf24"), 0.018)
	var wc_lbl: String = ("🛡 TAUNT & BRACE (+%d WARD)" % ward_gain) if has_brace else ("📯 CONCUSSIVE BELLOW!" if has_bellow else "📯 SIEGE WARCRY!")
	m._spawn_popup(pp, wc_lbl, Color("#fbbf24"))
	m.alert_noise_grid(pp, 10.0)
	if m.sfx != null:
		m.sfx.play_effort(_get_active_hero_id(), "hvy", pw)

func fire_gale_cone_360(origin_w: Vector2, dir: Vector2) -> void:
	# TRUE 360° DIRECTIONAL WIND CONE (Air Fundamental):
	# Sweeps ALL foes, props, projectiles, flames, fluids & gas clouds in a wide 5.5-tile gust!
	var gdir: Vector2 = dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	var pdir_i := Vector2i(signi(int(round(gdir.x))), 0) if absf(gdir.x) >= absf(gdir.y) else Vector2i(0, signi(int(round(gdir.y))))
	if pdir_i == Vector2i.ZERO: pdir_i = Vector2i(1, 0)
	var cone_len: float = 5.5 * TILE_SIZE
	var cone_cos: float = cos(deg_to_rad(36.0))
	var ey_o: float = float(m.player_ent.get("visual_elev_y", 0.0))

	# Sweeping emerald-white wind gust visual ribbons
	if m.fx_layer != null and is_instance_valid(m.fx_layer):
		for ri in range(-2, 3):
			var r_ang: float = deg_to_rad(float(ri) * 14.0)
			var r_dir: Vector2 = gdir.rotated(r_ang)
			var wln := Line2D.new()
			wln.width = 5.5 - absf(float(ri)) * 0.9
			wln.z_index = 44
			wln.default_color = Color(0.68, 0.98, 0.86, 0.78)
			if m.unshaded_mat != null:
				wln.material = m.unshaded_mat
			var p_start: Vector2 = origin_w + Vector2(0.0, ey_o - 8.0) + r_dir * 22.0
			var p_mid: Vector2 = p_start + r_dir * (cone_len * 0.5) + Vector2(-r_dir.y, r_dir.x) * (float(ri) * 8.0)
			var p_end: Vector2 = origin_w + Vector2(0.0, ey_o - 8.0) + r_dir * cone_len
			wln.points = PackedVector2Array([p_start, p_mid, p_end])
			m.fx_layer.add_child(wln)
			var tw := m.create_tween()
			tw.tween_property(wln, "modulate:a", 0.0, 0.28).set_ease(Tween.EASE_OUT)
			tw.tween_callback(wln.queue_free)
	m.sfx.play("wind", -4.0, 1.08)

	# 1) Deflect ALL incoming enemy projectiles inside the wind cone straight back along gdir!
	var deflected_any: bool = false
	for prj in projectiles:
		if str(prj.get("owner_kind", "")) != "MONSTER":
			continue
		var pr_w: Vector2 = prj.get("wpos", Vector2.ZERO)
		var to_p: Vector2 = pr_w - origin_w
		var dp: float = to_p.length()
		if dp <= cone_len and (dp < 24.0 or to_p.normalized().dot(gdir) >= cone_cos) and _has_world_los(origin_w, pr_w):
			prj["owner_kind"] = "PLAYER"
			prj["vel"] = gdir * maxf((prj["vel"] as Vector2).length() * 1.25, 450.0)
			prj["dmg"] = int(prj.get("dmg", 7)) + 3
			prj["life"] = 2.0
			deflected_any = true
			m.combo.register_link("WIND DEFLECT")
			refund_focus(20.0)
			m._spawn_hit_sparks(_world_to_tile(pr_w), Color("#a7f3d0"), 12)
			m._spawn_popup(_world_to_tile(pr_w), "💨 WIND DEFLECT!", Color("#a7f3d0"))

	# 2) Push ALL movable Foes, Oil Casks, Boulders & Prisms inside the wind cone (respecting walls & closed doors!)
	var pushed_any: bool = false
	var gale_src_elev: int = m._get_elev(_world_to_tile(origin_w))
	for ent in m.entities.duplicate():
		if ent == m.player_ent or int(ent.get("hp", 0)) <= 0 or m._is_immovable(ent):
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var to_e: Vector2 = ew - origin_w
		var de: float = to_e.length()
		if de <= cone_len and (de < 28.0 or to_e.normalized().dot(gdir) >= cone_cos) and _has_world_los(origin_w, ew):
			var hg_gale: Dictionary = get_high_ground_modifiers(gale_src_elev, m._get_elev(ent["pos"]))
			var spd_g: float = (520.0 if de < 160.0 else 440.0) * float(hg_gale["kb_mult"])
			ent["launch_source"] = "GALE"
			if int(hg_gale["tiers"]) >= 1:
				m._spawn_popup(ent["pos"], str(hg_gale["label"]), Color("#fde047"))
			if ent.get("kind") == "MONSTER" and float(ent.get("height_z", 0.0)) > 0.18:
				trigger_air_intercept(ent, "GALE")
			elif get_entity_mass(ent) <= 1.4 and str(ent.get("prop_kind", "")) != "BOULDER":
				ent["vel_z"] = maxf(float(ent.get("vel_z", 0.0)), 4.2)
				ent["height_z"] = maxf(float(ent.get("height_z", 0.0)), 0.16)
			apply_impulse(ent, gdir * spd_g, 4)
			pushed_any = true
	if pushed_any:
		m.combo.register_link("GALE CONE")

	# 2b) Gale Thrust hitting any Bellows Damper over-stokes the furnace into a Thermal Gale!
	if m.obstacles_sys != null:
		for ob_gb in m.obstacles:
			if str(ob_gb.get("kind", "")) != "BELLOWS_DAMPER" or bool(ob_gb.get("destroyed", false)):
				continue
			var bdw: Vector2 = _tile_center(ob_gb["pos"])
			var to_bd: Vector2 = bdw - origin_w
			var dbd: float = to_bd.length()
			if dbd <= cone_len and (dbd < 28.0 or to_bd.normalized().dot(gdir) >= cone_cos) and _has_world_los(origin_w, bdw):
				_fire_bellows_overstoke(ob_gb)

	# 3) Sweep active flames, fluids, Explosive Gas, Smoke/Steam, Chandeliers & Wall Grates in the cone (rays stop at walls & closed doors!)
	var swept_fire: bool = false
	var swept_fluid: bool = false
	var swept_gas: bool = false
	var swept_cloud: bool = false
	var seen_cone: Dictionary = {}
	var swung_ch_ids: Dictionary = {}
	for ang_i in [-28.0, -14.0, 0.0, 14.0, 28.0]:
		var ray_dir_g: Vector2 = gdir.rotated(deg_to_rad(ang_i))
		for step_r in range(1, 14):
			var dist_s: float = float(step_r) * 26.0
			var sw: Vector2 = origin_w + ray_dir_g * dist_s
			var tp: Vector2i = _world_to_tile(sw)
			if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
				break
			if m.walls.has(tp):
				if m.wall_hazards.has(tp) and not bool(m.wall_hazards[tp].get("ruptured", false)):
					m._rupture_wall_hazard(tp)
				break
			if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
				break
			if seen_cone.has(tp) or tp == m.player_ent["pos"]:
				continue
			seen_cone[tp] = true
			var ch_d: Dictionary = m.arch.find_chandelier_at_drop(tp)
			if not ch_d.is_empty():
				var ch_id: String = str(ch_d.get("id", str(ch_d["pos"])))
				if not swung_ch_ids.has(ch_id):
					swung_ch_ids[ch_id] = true
					impulse_chandelier(ch_d, gdir, 2.35)
					m.combo.register_link("PENDULUM SWING")
					if m.is_sandbox_mode and m.sandbox != null:
						m.sandbox.record_physics_event("PENDULUM_SWING", 2.35, "Snap winch to crash!")
					m._spawn_popup(ch_d["pos"], "CHANDELIER SWINGING!", Color("#fde047"))
					pushed_any = true
			var te: Dictionary = m._get_entity_at(tp)
			var cs: String = str(m.surfaces.get(tp, ""))
			if not swept_fire and (cs == "BURNING" or m.burning_oil_water.has(tp) or (not te.is_empty() and str(te.get("prop_kind", "")) == "BRAZIER")):
				m._pulse_nearby_flames_wind(tp, pdir_i)
				m._trigger_firestorm_wave(tp, pdir_i)
				if not te.is_empty() and str(te.get("prop_kind", "")) == "BRAZIER":
					m._snuff_brazier_silent(te)
					m.surfaces[tp] = "STEAM"
					m.steam_timers[tp] = 4
					m._set_surface(tp, "STEAM")
					if apex != null and apex.nyx != null:
						apex.nyx.on_light_snuff()
					m._spawn_popup(tp, "💨 BRAZIER SNUFFED!", Color("#cbd5e1"))
				swept_fire = true
			elif not swept_fluid and cs in ["WET", "OIL"]:
				m._trigger_liquid_wave(tp, pdir_i, cs)
				swept_fluid = true
			if not swept_gas and m.air_gases.has(tp):
				var mg: int = m._push_air_gases_in_dir(tp, pdir_i, 1)
				if mg > 0:
					m.combo.register_link("GAS HERDING")
					m._spawn_popup(tp + pdir_i, "💨 GAS HERDED!", Color("#bef264"))
					swept_gas = true
			if not swept_cloud and cs in ["STEAM", "SMOKE", "SCALDING_STEAM"]:
				m._trigger_cloud_gust(tp, pdir_i, cs)
				swept_cloud = true
	if not pushed_any and not deflected_any and not swept_fire and not swept_fluid and not swept_gas and not swept_cloud:
		m._spawn_popup(_world_to_tile(origin_w + gdir * 96.0), "💨 GALE GUST", Color("#a7f3d0"))

func trace_arc_conduit_360(origin_w: Vector2, init_dir: Vector2) -> Dictionary:
	var cur_dir: Vector2 = init_dir.normalized() if init_dir.length_squared() > 0.001 else Vector2.RIGHT
	var cur_w: Vector2 = origin_w + cur_dir * 16.0
	var points_w: Array[Vector2] = [origin_w]
	var tiles: Array[Vector2i] = []
	var tile_seen: Dictionary = {}
	var bounced_prisms: Dictionary = {}
	var bounced: bool = false
	var hit_ent: Dictionary = {}
	var hit_wall := Vector2i(-1, -1)
	var hit_door := Vector2i(-1, -1)
	var max_steps: int = 96 # 96 * 8px = 768px (16 tiles)
	var step_px: float = 8.0

	for _s in range(max_steps):
		var tp: Vector2i = _world_to_tile(cur_w)
		if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
			break
		if not tile_seen.has(tp):
			tile_seen[tp] = true
			tiles.append(tp)
		# Ricochet Ward smart optical bounce (works on wall, pillar, OR floor wards!)
		var rw_a: Dictionary = find_ricochet_ward_at(tp)
		if not rw_a.is_empty() and not bounced_prisms.has("ward_%d_%d" % [tp.x, tp.y]):
			bounced_prisms["ward_%d_%d" % [tp.x, tp.y]] = true
			bounced = true
			var rww: Vector2 = rw_a["wpos"]
			points_w.append(rww)
			cur_dir = _compute_ward_ricochet_dir(rww, cur_dir)
			cur_w = rww + cur_dir * 26.0
			continue
		if m.walls.has(tp):
			hit_wall = tp
			break
		if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
			hit_door = tp
			break

		var stopped_ent: bool = false
		for ent in m.entities:
			if ent == m.player_ent or int(ent.get("hp", 0)) <= 0:
				continue
			var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
			var erad: float = float(ent.get("radius", 14.0)) + 8.0
			if cur_w.distance_squared_to(ew) <= erad * erad:
				var epk: String = str(ent.get("prop_kind", ""))
				if epk == "PRISM" and not bounced_prisms.has(ent["id"]):
					bounced_prisms[ent["id"]] = true
					bounced = true
					points_w.append(ew)
					var ori: String = str(ent.get("orientation", "NE"))
					if ori == "NE" or ori == "SW":
						cur_dir = Vector2(-cur_dir.y, -cur_dir.x).normalized()
					else:
						cur_dir = Vector2(cur_dir.y, cur_dir.x).normalized()
					cur_w = ew + cur_dir * (erad + 4.0)
					break
				elif epk != "PRISM":
					hit_ent = ent
					cur_w = ew
					stopped_ent = true
					break
		if stopped_ent:
			break
		cur_w += cur_dir * step_px

	points_w.append(cur_w)
	return {
		"points_w": points_w,
		"tiles": tiles,
		"hit_ent": hit_ent,
		"hit_wall": hit_wall,
		"hit_door": hit_door,
		"bounced": bounced,
	}

func fire_arc_conduit_360(play_cast_sfx: bool = true) -> void:
	var pw: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
	var pey: float = float(m.player_ent.get("visual_elev_y", 0.0))
	var tr: Dictionary = trace_arc_conduit_360(pw, aim_dir)
	var pts_w: Array = tr["points_w"]
	var tiles: Array = tr["tiles"]
	var bounced: bool = bool(tr["bounced"])

	# Render jagged shader lightning segments along exact 360° world path!
	if m.fx_layer != null and is_instance_valid(m.fx_layer) and pts_w.size() >= 2:
		for si in range(pts_w.size() - 1):
			var p0_w: Vector2 = (pts_w[si] as Vector2) + Vector2(0.0, pey - 12.0)
			var p1_w: Vector2 = (pts_w[si + 1] as Vector2) + Vector2(0.0, m._elev_y_offset(m._get_elev(_world_to_tile(pts_w[si + 1]))) - 12.0)
			var b_pts: PackedVector2Array = m._build_fractal_bolt(p0_w, p1_w, 4, 12.0)
			var ln: Line2D = m._make_lightning_line(b_pts, 11.0, Color("#38bdf8"), 1.50)
			m.fx_layer.add_child(ln)
			var tw := m.create_tween()
			tw.tween_method(func(v: float):
				if is_instance_valid(ln) and ln.material is ShaderMaterial:
					(ln.material as ShaderMaterial).set_shader_parameter("life", v)
			, 1.0, 0.0, 0.34).set_ease(Tween.EASE_IN)
			tw.tween_callback(ln.queue_free)
			if si > 0:
				m._spawn_prism_starburst(p0_w, Color("#38bdf8"))
		var end_v: Vector2 = (pts_w[pts_w.size() - 1] as Vector2) + Vector2(0.0, pey - 10.0)
		m._spawn_prism_starburst(end_v, Color("#38bdf8"))

	if m.sfx != null:
		if play_cast_sfx:
			m.sfx.play_cue("spell_arc_conduit", pw, {"spatial": true, "bus": &"Hero_Combat"})
		if bounced:
			m.sfx.play_at("prism_bounce", pw, -5.5, 1.04)
	if bounced:
		m.combo.register_link("90° PRISM SNIPE")
		refund_focus(25.0 if str(_pstat("quirk_id", "")) == "CHRONOS_ARCHITECT" else 16.0)
		if m.is_sandbox_mode and m.sandbox != null:
			m.sandbox.record_physics_event("PRISM_BOUNCE", 1.0, "90° Prism Conduit Bounce")

	# Conduct through ALL WET puddles, waterfalls, Chandeliers, and Explosive Gas touched along the 360° beam!
	var conducted_set: Dictionary = {}
	var discharged_anvils: Dictionary = {}
	for tp in tiles:
		var ch_hit: Dictionary = m.arch.find_chandelier_at_winch(tp)
		if ch_hit.is_empty():
			ch_hit = m.arch.find_chandelier_at_drop(tp)
		if not ch_hit.is_empty():
			m.arch.drop_chandelier(ch_hit, "ARC_CONDUIT")
		if m.air_gases.has(tp):
			m._detonate_explosive_gas(tp, 12)
		if m.is_tile_conductive_surface(tp) and not conducted_set.has(tp):
			m._trigger_wet_conduction(tp, 7, conducted_set, discharged_anvils)

	var hit_door_p: Vector2i = tr["hit_door"]
	if hit_door_p != Vector2i(-1, -1) and m.doors.has(hit_door_p):
		if str(m.doors[hit_door_p].get("material", "WOOD")) == "IRON":
			m.combo.register_link("IRON DOOR ARC")
			m._spawn_popup(hit_door_p, "⚡ IRON DOOR CONDUCTS!", Color("#38bdf8"))
			for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var ap: Vector2i = hit_door_p + dd
				if m.is_tile_conductive_surface(ap) and not conducted_set.has(ap):
					m._trigger_wet_conduction(ap, 7, conducted_set, discharged_anvils)
				var av: Dictionary = m._get_entity_at(ap)
				if not av.is_empty() and av["kind"] == "MONSTER":
					m._play_electrocute_fx(av, 1)
					m._damage_entity(av, 6, Color("#38bdf8"), "⚡ DOOR ARC -6")
			if m.destruct != null:
				m.destruct.damage_door_at(hit_door_p, 8, "LIGHTNING")
		else:
			m._spawn_hit_sparks(hit_door_p, Color("#fbbf24"), 8)
			if m.destruct != null:
				m.destruct.damage_door_at(hit_door_p, 7, "LIGHTNING")

	var hit_wall_p: Vector2i = tr["hit_wall"]
	if hit_wall_p != Vector2i(-1, -1):
		if m.wall_hazards.has(hit_wall_p) and not bool(m.wall_hazards[hit_wall_p].get("ruptured", false)):
			m._rupture_wall_hazard(hit_wall_p)
		if m.destruct != null:
			m.destruct.damage_wall_at(hit_wall_p, 6, "LIGHTNING", Vector2i.ZERO, true)
	if m.destruct != null:
		for tp_cl_rt in tiles:
			m.destruct.damage_clutter_at(tp_cl_rt, 6, "LIGHTNING")

	var he: Dictionary = tr["hit_ent"]
	if not he.is_empty():
		var hpk: String = str(he.get("prop_kind", ""))
		if hpk == "OIL_CASK":
			m.combo.register_link("CASK DETONATION")
			m._detonate_oil_cask(he, 1, 14)
		elif hpk == "ARC_PYLON":
			m._activate_arc_pylon(he)
			if m.destruct != null:
				m.destruct.damage_prop(he, 5, "LIGHTNING")
		elif hpk == "FORGE_ANVIL":
			m._trigger_anvil_discharge(he, 8, conducted_set, discharged_anvils)
			if m.destruct != null:
				m.destruct.damage_prop(he, 6, "LIGHTNING")
		elif hpk == "CRUMBLING_PILLAR":
			m._damage_entity(he, 7, Color("#38bdf8"), "⚡ FRACTURE -7")
		elif hpk in ["BOULDER", "STATUE", "SHRINE", "CROWN"]:
			m._spawn_hit_sparks(he["pos"], Color("#7dd3fc"), 10)
			if m.destruct != null:
				m.destruct.damage_prop(he, 4, "LIGHTNING")
			else:
				m._spawn_popup(he["pos"], "⚡ INSULATED!", Color("#94a3b8"))
		elif he.get("kind") == "MONSTER":
			var arc_bonus_rt: int = int(int(m.player_ent.get("arc", 3)) / 2)
			var prism_b_rt: int = 5 if (bounced and m._has_relic("RELIC_PRISM_LENS")) else 0
			var tesla_b_rt: int = 4 if m._has_relic("RELIC_TESLA_COIL") else 0
			var metal_b_rt: int = 4 if bool(he.get("metal_conductor", false)) else 0
			var arc_dmg: int = (10 if bounced else 7) + arc_bonus_rt + prism_b_rt + tesla_b_rt + metal_b_rt
			m._play_electrocute_fx(he, 2 if (bounced or metal_b_rt > 0) else 1)
			m._damage_entity(he, arc_dmg, Color("#38bdf8"), ("⚡ METAL ARC -%d" if metal_b_rt > 0 else "⚡ ARC -%d") % arc_dmg)
			if int(he.get("hp", 0)) > 0:
				trigger_air_intercept(he, "ARC")
			if bool(he.get("metal_conductor", false)):
				m._trigger_wet_conduction(he["pos"], 7, conducted_set, discharged_anvils)
			if bounced and m._has_relic("RELIC_PRISM_LENS"):
				ability_cd_sec.erase("elem_elec")
				m._spawn_popup(m.player_ent["pos"], "◇ PRISM RESET!", Color("#7dd3fc"))
			if int(he.get("hp", 0)) > 0:
				he["alert"] = "HOSTILE"
				he["ai_state"] = "CHASE"
				he["idle_activity"] = ""
				m._update_alert_badge(he)
			else:
				refund_focus(18.0)
				if bounced and str(_pstat("quirk_id", "")) == "CHRONOS_ARCHITECT":
					m.grant_or_refill_belt_item("belt_pocket_prism", 1, false)

# ------------------------------------------------------------------------------
# Real-Time Projectiles (Marksman Bolts, Zealot Orbs, Hitman Slag Coin Lures)
# ------------------------------------------------------------------------------

func spawn_projectile(origin_w: Vector2, dir: Vector2, speed: float, pkind: String, owner_kind: String, dmg: int, shooter_id: String = "") -> void:
	var vis := Node2D.new()
	vis.z_index = 42
	vis.position = origin_w
	var col: Color = Color("#f87171")
	if pkind == "LIGHTNING_ORB":
		col = Color("#38bdf8")
	elif pkind == "PYRE_ORB":
		col = Color("#fb923c")
	var bolt := Line2D.new()
	bolt.width = 4.0 if pkind == "BOLT" else 6.0
	bolt.default_color = col
	bolt.points = PackedVector2Array([-dir.normalized() * 14.0, dir.normalized() * 10.0])
	if m.unshaded_mat != null:
		bolt.material = m.unshaded_mat
	vis.add_child(bolt)
	var core := Polygon2D.new()
	core.polygon = PackedVector2Array([Vector2(-4, -4), Vector2(4, -4), Vector2(4, 4), Vector2(-4, 4)])
	core.color = Color.WHITE
	if m.unshaded_mat != null:
		core.material = m.unshaded_mat
	vis.add_child(core)
	m.fx_layer.add_child(vis)

	projectiles.append({
		"kind": pkind,
		"owner_kind": owner_kind,
		"shooter_id": shooter_id,
		"src_elev": m._get_elev(_world_to_tile(origin_w)),
		"wpos": origin_w,
		"vel": dir.normalized() * speed,
		"dmg": dmg,
		"life": 1.8,
		"node": vis,
		"bounced_prisms": {},
	})

func _spawn_coin_lure_projectile(from_w: Vector2, to_w: Vector2) -> void:
	var vis := Polygon2D.new()
	vis.z_index = 45
	vis.polygon = PackedVector2Array([Vector2(-4, -3), Vector2(4, -3), Vector2(5, 0), Vector2(4, 3), Vector2(-4, 3), Vector2(-5, 0)])
	vis.color = Color("#fde047")
	vis.position = from_w
	if m.unshaded_mat != null:
		vis.material = m.unshaded_mat
	m.fx_layer.add_child(vis)
	projectiles.append({
		"kind": "LURE_COIN",
		"owner_kind": "PLAYER",
		"from_w": from_w,
		"to_w": to_w,
		"wpos": from_w,
		"t": 0.0,
		"dur": clampf(from_w.distance_to(to_w) / 380.0, 0.22, 0.55),
		"node": vis,
	})

func _step_projectiles(sim_dt: float) -> void:
	if sim_dt <= 0.0 or projectiles.is_empty():
		return
	var has_pw_pr: bool = (m != null and not m.player_ent.is_empty())
	var pw_pr: Vector2 = (m.player_ent.get("wpos", _tile_center(m.player_ent.get("pos", Vector2i.ZERO))) as Vector2) if has_pw_pr else Vector2.ZERO
	for i in range(projectiles.size() - 1, -1, -1):
		var pr: Dictionary = projectiles[i]
		var pkind: String = str(pr.get("kind", "BOLT"))
		if pkind == "LURE_COIN":
			pr["t"] = float(pr["t"]) + sim_dt
			var frac: float = clampf(float(pr["t"]) / maxf(0.05, float(pr["dur"])), 0.0, 1.0)
			var fw: Vector2 = pr["from_w"]
			var tw: Vector2 = pr["to_w"]
			var cur_w: Vector2 = fw.lerp(tw, frac)
			var arc_y: float = sin(frac * PI) * 44.0
			pr["wpos"] = cur_w
			var raw_n: Variant = pr.get("node")
			if is_instance_valid(raw_n):
				var nd: Node2D = raw_n
				nd.position = cur_w + Vector2(0.0, m._elev_y_offset(m._get_elev(_world_to_tile(cur_w))) - arc_y)
				nd.rotation += sim_dt * 14.0
			if frac >= 1.0:
				if is_instance_valid(raw_n):
					(raw_n as Node).queue_free()
				projectiles.remove_at(i)
				_resolve_coin_lure_land(tw)
			continue

		# Seraphina Chronos Stasis on Mid-Air Projectiles!
		if float(pr.get("stasis_timer", 0.0)) > 0.0:
			var pause_pst: bool = (apex != null and apex.seraphina != null and apex.seraphina.should_pause_stasis_timers())
			if not pause_pst:
				pr["stasis_timer"] = float(pr["stasis_timer"]) - sim_dt
			var raw_sn: Variant = pr.get("node")
			if is_instance_valid(raw_sn):
				(raw_sn as CanvasItem).modulate = Color(1.45, 1.25, 0.35, 1.0)
			_sync_projectile_stasis_arrow(pr)
			if float(pr["stasis_timer"]) <= 0.0:
				_release_stasis_projectile(pr)
			continue

		pr["life"] = float(pr["life"]) - sim_dt
		var vel: Vector2 = pr["vel"]
		var prev_w_pr: Vector2 = pr["wpos"] as Vector2
		var next_w: Vector2 = prev_w_pr + vel * sim_dt
		pr["wpos"] = next_w
		var tp: Vector2i = _world_to_tile(next_w)
		var raw_vn: Variant = pr.get("node")
		if is_instance_valid(raw_vn):
			var vnd: Node2D = raw_vn
			vnd.position = next_w + Vector2(0.0, m._elev_y_offset(m._get_elev(tp)) - 10.0)

		var remove_me: bool = float(pr["life"]) <= 0.0
		# Air-layer Explosive Gas ignition on lightning/pyre orbs!
		if not remove_me and pkind in ["LIGHTNING_ORB", "PYRE_ORB"] and m.air_gases.has(tp):
			m._detonate_explosive_gas(tp, 12)
			remove_me = true

		# Chandelier Winch Rope Snap by any Marksman Bolt or Zealot Orb!
		if not remove_me:
			for ch_p in m.chandeliers:
				if bool(ch_p.get("dropped", false)):
					continue
				if next_w.distance_to(_tile_center(ch_p["winch_pos"])) <= 24.0:
					ch_p["rope_snapped"] = true
					m.combo.register_link("BAITED CHANDELIER SNAP")
					m.arch.drop_chandelier(ch_p, "PROJECTILE")
					if m.has_method("record_chain_event"):
						m.record_chain_event("OBSTACLE_ACTUATED", {"kind": "CHANDELIER", "pos": ch_p["winch_pos"], "rope_snapped": true})
					remove_me = true
					break

		# Trick-Shot Lever / Clockwork Obstacle Hit: Bolts/Orbs actuate Bellows, Slag Sluices, Hoists, Switches, Winches & Coils!
		if not remove_me and m.obstacles_sys != null:
			var pr_is_pl: bool = (str(pr.get("owner_kind", "")) == "PLAYER") or bool(pr.get("perfect_parried", false))
			var pr_ob: Dictionary = {}
			if m.obstacles_sys.has_method("find_interactive_obstacle_near"):
				pr_ob = m.obstacles_sys.find_interactive_obstacle_near(next_w, 28.0)
			if pr_ob.is_empty() and pr_is_pl and m.obstacles_sys.has_method("find_obstacle_at_or_near"):
				pr_ob = m.obstacles_sys.find_obstacle_at_or_near(tp, next_w)
			if not pr_ob.is_empty():
				var pok: String = str(pr_ob.get("kind", ""))
				var trig_ok: bool = false
				var p_src_pr: Dictionary = {
					"kind": "PROJECTILE",
					"prop_kind": pkind,
					"owner_kind": str(pr.get("owner_kind", "")),
					"parried": bool(pr.get("perfect_parried", false)),
					"kick_elem": "SLASH" if bool(pr.get("perfect_parried", false)) else "",
				}
				var p_dir_pr: Vector2 = vel.normalized() if vel.length_squared() > 0.0001 else Vector2.RIGHT
				var p_spd_pr: float = maxf(vel.length(), 260.0)
				if m.obstacles_sys.has_method("actuate_by_kinetic_impact") and pok in ["BELLOWS_DAMPER", "SLAG_SLUICE", "FORGE_HOIST", "SAW_TRACK", "RAIL_SHUTTLE", "DRAWBRIDGE", "WINCH_GATE", "SEAL_LOCK", "SHOCK_COIL", "CRUMBLING_SLAB"]:
					if pok == "BELLOWS_DAMPER":
						trig_ok = m.obstacles_sys.actuate_by_kinetic_impact(pr_ob, p_dir_pr, p_spd_pr, p_src_pr)
						if trig_ok and m.has_method("check_thermal_shock_cataclysm"):
							m.check_thermal_shock_cataclysm(pr_ob.get("pos", Vector2i(-1, -1)))
					elif pok in ["BELLOWS_DAMPER", "SLAG_SLUICE", "FORGE_HOIST"] or pr_is_pl:
						trig_ok = m.obstacles_sys.actuate_by_kinetic_impact(pr_ob, p_dir_pr, p_spd_pr, p_src_pr)
				if not trig_ok and pok == "BELLOWS_DAMPER":
					trig_ok = _fire_bellows_overstoke(pr_ob)
				elif not trig_ok and pok == "SLAG_SLUICE" and m.obstacles_sys.has_method("trigger_slag_sluice"):
					trig_ok = m.obstacles_sys.trigger_slag_sluice(pr_ob)
				elif not trig_ok and pok == "FORGE_HOIST" and m.obstacles_sys.has_method("trigger_hoist_snap"):
					trig_ok = m.obstacles_sys.trigger_hoist_snap(next_w, pr_ob)
				if trig_ok:
					m.combo.register_link("TRICK SHOT LEVER!")
					m._spawn_hit_sparks(tp, Color("#fde047"), 10)
					remove_me = true

		# Ricochet Ward smart-bounces incoming enemy bolts & orbs into nearby foes!
		if not remove_me:
			var rw_p: Dictionary = find_ricochet_ward_at(tp)
			if not rw_p.is_empty():
				var wkey_p: String = "ward_%d_%d" % [tp.x, tp.y]
				var bp_w: Dictionary = pr["bounced_prisms"]
				if not bp_w.has(wkey_p):
					bp_w[wkey_p] = true
					var rdir_p: Vector2 = _compute_ward_ricochet_dir(rw_p["wpos"], vel.normalized())
					pr["vel"] = rdir_p * maxf(vel.length() * 1.35, 480.0)
					pr["wpos"] = (rw_p["wpos"] as Vector2) + rdir_p * 26.0
					pr["owner_kind"] = "PLAYER"
					pr["dmg"] = int(pr.get("dmg", 7)) + 4
					pr["life"] = maxf(float(pr.get("life", 1.0)), 1.6)
					m.combo.register_link("WARD BOLT RICOCHET!")
					refund_focus(20.0)
					m.sfx.play_at("prism", rw_p["wpos"], -5.0, 1.38)
					m._spawn_hit_sparks(tp, Color("#38bdf8"), 12)
					m._spawn_popup(tp, "◈ WARD RICOCHET!", Color("#38bdf8"))
					if m.has_method("record_chain_event"):
						m.record_chain_event("PARRY_OR_DEFLECT", {"kind": "WARD_BOLT_RICOCHET", "pos": tp, "proj": pr})
					continue

		# Wall / Closed Door hit (even stray bolts & spells slowly chip/scorch walls & doors!)
		if not remove_me and (m.walls.has(tp) or (m.doors.has(tp) and not bool(m.doors[tp].get("open", false)))):
			if m.doors.has(tp) and bool(pr.get("perfect_parried", false)) and not bool(m.doors[tp].get("barred", false)):
				m._toggle_door(tp, true)
				m.combo.register_link("PARRIED DOOR BREACH!")
				if m.has_method("record_chain_event"):
					m.record_chain_event("OBSTACLE_ACTUATED", {"kind": "DOOR", "pos": tp, "source": "PARRIED_PROJECTILE"})
				m._spawn_hit_sparks(tp, Color("#fde047"), 8)
				remove_me = true
			if not remove_me and m.wall_hazards.has(tp) and not bool(m.wall_hazards[tp].get("ruptured", false)):
				m.combo.register_link("BAITED PIPE RUPTURE")
				m._rupture_wall_hazard(tp)
				trigger_fluid_micro_wake(tp)
				if m.has_method("record_chain_event"):
					m.record_chain_event("OBSTACLE_ACTUATED", {"kind": "WALL_HAZARD", "pos": tp, "source": "PROJECTILE"})
			if m.destruct != null:
				var p_dtype: String = "FIRE" if pkind == "PYRE_ORB" else ("LIGHTNING" if pkind == "LIGHTNING_ORB" else "KINETIC")
				var p_dmg_w: int = int(pr.get("dmg", 6))
				var p_hdir := Vector2i(signi(int(round(vel.x))), signi(int(round(vel.y))))
				if m.walls.has(tp):
					m.destruct.damage_wall_at(tp, p_dmg_w, p_dtype, p_hdir, true)
				elif m.doors.has(tp):
					m.destruct.damage_door_at(tp, p_dmg_w, p_dtype, p_hdir)
			m._spawn_hit_sparks(tp, Color("#f87171") if pkind == "BOLT" else Color("#38bdf8"), 6)
			remove_me = true

		# Entity hit check
		if not remove_me:
			for ent in m.entities.duplicate():
				if int(ent.get("hp", 0)) <= 0:
					continue
				if str(ent.get("id", "")) == str(pr.get("shooter_id", "")) and str(pr.get("owner_kind", "")) == "MONSTER":
					continue
				var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
				var erad: float = float(ent.get("radius", 14.0)) + 6.0
				if next_w.distance_squared_to(ew) > erad * erad:
					continue
				var epk: String = str(ent.get("prop_kind", ""))
				if epk == "PRISM":
					var bp: Dictionary = pr["bounced_prisms"]
					if not bp.has(ent["id"]):
						bp[ent["id"]] = true
						var card_d := Vector2i(signi(int(round(vel.x))), 0) if absf(vel.x) >= absf(vel.y) else Vector2i(0, signi(int(round(vel.y))))
						var new_d: Vector2i = SpellStack.reflect_dir_through_prism(card_d, str(ent.get("orientation", "NE")))
						pr["vel"] = Vector2(new_d).normalized() * vel.length()
						pr["wpos"] = ew + Vector2(new_d).normalized() * 20.0
						pr["owner_kind"] = "PLAYER"
						m.combo.register_link("90° PRISM REFLECT")
						refund_focus(16.0)
						if m.sfx != null:
							m.sfx.play_at("prism_bounce", ew, -5.0, clampf(0.95 + float(maxi(0, bp.size() - 1)) * 0.12, 0.95, 1.48))
						m._spawn_hit_sparks(ent["pos"], Color("#38bdf8"), 12)
						m._spawn_popup(ent["pos"], "◇ REFLECTED!", Color("#38bdf8"))
						if m.has_method("record_chain_event"):
							m.record_chain_event("PARRY_OR_DEFLECT", {"kind": "PRISM_REFLECT", "pos": ent["pos"], "proj": pr})
						break
				elif epk == "OIL_CASK":
					m.combo.register_link("SHOT DETONATION")
					m._detonate_oil_cask(ent, 1, 14)
					remove_me = true
					break
				elif epk == "CRUMBLING_PILLAR":
					m.combo.register_link("PILLAR SNAP")
					m._collapse_pillar(ent, Vector2i(signi(int(round(vel.x))), signi(int(round(vel.y)))))
					remove_me = true
					break
				elif epk == "BRAZIER":
					m._trigger_fire_explosion(ent["pos"], 1, 9)
					remove_me = true
					break
				elif epk == "FORGE_ANVIL" and pkind == "LIGHTNING_ORB":
					m._trigger_anvil_discharge(ent, 8)
					remove_me = true
					break
				elif ent["kind"] == "PLAYER":
					if str(pr.get("owner_kind", "")) == "PLAYER":
						continue
					if is_player_invulnerable():
						if not bool(pr.get("grazed", false)):
							pr["grazed"] = true
							if not trigger_phantom_graze(next_w):
								m._spawn_popup(ent["pos"], "⚡ DODGED!", Color("#38bdf8"))
						continue
					var hg_pp: Dictionary = get_high_ground_modifiers(int(pr.get("src_elev", m._get_elev(ent["pos"]))), m._get_elev(ent["pos"]))
					var pf_pp: Dictionary = get_footing_modifiers(ent)
					var dmg_p_raw: int = int(pr.get("dmg", 5))
					var dmg_p_scale: float = float(hg_pp["dmg_mult"]) * float(pf_pp["dmg_taken_mult"])
					var dmg_p: int = maxi(1, int(round(float(dmg_p_raw) * dmg_p_scale))) if absf(dmg_p_scale - 1.0) > 0.001 else dmg_p_raw
					if int(hg_pp["tiers"]) >= 1:
						m._spawn_popup(ent["pos"], str(hg_pp["label"]), Color("#fde047"))
					if float(pf_pp["dmg_taken_mult"]) > 1.01:
						m._spawn_popup(ent["pos"], "NO TRACTION!" if str(pf_pp["surf"]) == "ICE" else "OFF-BALANCE!", pf_pp["hud_col"])
					var pw_kind: String = "ZEALOT_ARC" if pkind == "LIGHTNING_ORB" else ("ZEALOT_PYRE" if pkind == "PYRE_ORB" else "MARKSMAN_SHOT")
					var p_col_hit: Color = Color("#38bdf8") if pkind == "LIGHTNING_ORB" else (Color("#fb923c") if pkind == "PYRE_ORB" else Color("#ef4444"))
					var p_lbl_hit: String = "⚡ ARC BOLT -%d!" if pkind == "LIGHTNING_ORB" else ("🔥 PYRE -%d!" if pkind == "PYRE_ORB" else "🎯 BOLT -%d!")
					var p_res_hit: String = _resolve_player_incoming_hit({}, dmg_p, pw_kind, vel.normalized(), p_col_hit, p_lbl_hit, 90.0 * float(pf_pp["kb_taken_mult"]), pkind == "PYRE_ORB", true, pr)
					if p_res_hit == "PARRIED":
						break
					if p_res_hit in ["HIT", "GUARDED"]:
						if pkind == "LIGHTNING_ORB":
							m._play_electrocute_fx(ent, 1)
						elif pkind == "PYRE_ORB":
							m._apply_thermal_to_tile(ent["pos"], 2, true)
					remove_me = true
					break
				elif ent["kind"] == "MONSTER":
					var is_ff: bool = (str(pr.get("owner_kind", "")) == "MONSTER")
					if is_ff:
						m.combo.register_link("FRIENDLY FIRE")
						m.complete_accident_challenge("friendly_fire")
						refund_focus(16.0)
					var hg_pm: Dictionary = get_high_ground_modifiers(int(pr.get("src_elev", m._get_elev(ent["pos"]))), m._get_elev(ent["pos"]))
					var mf_pm: Dictionary = get_footing_modifiers(ent)
					var dmg_m_raw: int = int(pr.get("dmg", 8)) + (2 if is_ff else 0)
					var dmg_m_scale: float = float(hg_pm["dmg_mult"]) * float(mf_pm["dmg_taken_mult"])
					var dmg_m: int = maxi(1, int(round(float(dmg_m_raw) * dmg_m_scale))) if absf(dmg_m_scale - 1.0) > 0.001 else dmg_m_raw
					var kael_ha_pr: bool = (not is_ff) and _is_overseer_kael(ent) and bool(ent.get("hyper_armor", false))
					if kael_ha_pr:
						dmg_m = maxi(1, int(round(float(dmg_m) * 0.45)))
					if int(hg_pm["tiers"]) >= 1:
						m._spawn_popup(ent["pos"], str(hg_pm["label"]), Color("#fde047"))
					if float(mf_pm["dmg_taken_mult"]) > 1.01:
						m._spawn_popup(ent["pos"], "NO TRACTION!" if str(mf_pm["surf"]) == "ICE" else "OFF-BALANCE!", mf_pm["hud_col"])
					m._damage_entity(ent, dmg_m, Color("#94a3b8") if kael_ha_pr else (Color("#fde047") if is_ff else Color("#38bdf8")), ("🛡 CRUST -%d" if kael_ha_pr else ("🎯 FRIENDLY FIRE -%d!" if is_ff else "⚡ HIT -%d!")) % dmg_m, not kael_ha_pr)
					if apex != null and apex.seraphina != null:
						apex.seraphina.on_orrery_entity_collision(pr, ent)
					if not is_ff and int(ent.get("hp", 0)) > 0:
						trigger_air_intercept(ent, "BOLT")
					if float(ent.get("teeter_timer", 0.0)) > 0.0 and int(ent.get("hp", 0)) > 0:
						var tdir_b: Vector2 = ent.get("teeter_dir", vel.normalized())
						apply_impulse(ent, tdir_b.normalized() * (260.0 * float(hg_pm["kb_mult"])), 3)
					if pkind == "LIGHTNING_ORB" and (m.is_tile_conductive_surface(ent["pos"]) or bool(ent.get("metal_conductor", false))):
						m._trigger_wet_conduction(ent["pos"], 7)
					elif pkind == "PYRE_ORB":
						m._apply_thermal_to_tile(ent["pos"], 2, true)
					if int(ent.get("hp", 0)) > 0:
						apply_impulse(ent, vel.normalized() * (180.0 * float(hg_pm["kb_mult"])), 2)
					remove_me = true
					break

		if remove_me:
			var raw_pa: Variant = pr.get("stasis_arrow")
			if is_instance_valid(raw_pa):
				(raw_pa as Node).queue_free()
			if is_instance_valid(raw_vn):
				(raw_vn as Node).queue_free()
			projectiles.remove_at(i)
		elif _passby_bolt_cd <= 0.0 and has_pw_pr and m.sfx != null:
			var vel_sq_pr: float = vel.length_squared()
			if vel_sq_pr > 360.0 * 360.0:
				var prev_dot_p: float = vel.dot(pw_pr - prev_w_pr)
				if prev_dot_p > 0.0 and vel.dot(pw_pr - next_w) <= 0.0:
					var closest_wp: Vector2 = prev_w_pr + vel * (prev_dot_p / vel_sq_pr)
					if pw_pr.distance_squared_to(closest_wp) <= 95.0 * 95.0:
						_passby_bolt_cd = 0.28
						m.sfx.play_cue("passby_bolt", closest_wp, {"spatial": true, "elev_delta": _elev_delta_from_player(tp)})

func _resolve_coin_lure_land(land_w: Vector2) -> void:
	var tp: Vector2i = _world_to_tile(land_w)
	m.sfx.play_at("coin_clink", land_w, -7.5, 1.0, true)
	m._spawn_shockwave(tp, 110.0, Color(0.98, 0.86, 0.32, 0.50), 0.012)
	m._spawn_popup(tp, "🪙 *CLINK!*", Color("#fde047"))
	# Pull nearest acoustically reachable UNWARY / INVESTIGATING monster within 5.5 tiles (closed doors block acoustics!)
	var best_e: Dictionary = {}
	var best_d: float = 5.6
	for e in m.entities:
		if e.get("kind") != "MONSTER" or int(e.get("hp", 0)) <= 0:
			continue
		if not (str(e.get("alert", "UNWARY")) in ["UNWARY", "INVESTIGATING"]):
			continue
		var ac_d: float = m.compute_acoustic_distance(tp, e["pos"], 5.8)
		if ac_d < best_d:
			best_d = ac_d
			best_e = e
	if not best_e.is_empty():
		best_e["alert"] = "INVESTIGATING"
		best_e["ai_state"] = "INVESTIGATE"
		best_e["idle_activity"] = ""
		best_e["investigate_pos"] = land_w
		best_e["investigate_wait"] = 1.8
		best_e["investigate_timeout"] = 6.5
		best_e["nav_path"] = []
		best_e["nav_repath_timer"] = 0.0
		m._update_alert_badge(best_e)
		m.sfx.play_at("alert_huh", best_e.get("wpos", _tile_center(best_e["pos"])), -9.5)
		m._spawn_popup(best_e["pos"], "❓ Huh?", Color("#fde047"))

# ------------------------------------------------------------------------------
# Projectile Stasis Helpers (retained for Stasis spells / future combos)
# ------------------------------------------------------------------------------

func _sync_projectile_stasis_arrow(pr: Dictionary) -> void:
	if m.fx_layer == null or not is_instance_valid(m.fx_layer):
		return
	var raw_arr: Variant = pr.get("stasis_arrow")
	var ln: Line2D = null
	if is_instance_valid(raw_arr) and raw_arr is Line2D:
		ln = raw_arr as Line2D
	else:
		ln = Line2D.new()
		ln.width = 4.5
		ln.z_index = 49
		if m.unshaded_mat != null:
			ln.material = m.unshaded_mat
		m.fx_layer.add_child(ln)
		pr["stasis_arrow"] = ln
	var pw_s: Vector2 = pr.get("wpos", Vector2.ZERO)
	var ey_s: float = m._elev_y_offset(m._get_elev(_world_to_tile(pw_s)))
	var sv: Vector2 = pr.get("stasis_stored_vel", Vector2.RIGHT * 640.0)
	var hits_s: int = int(pr.get("stasis_hits", 1))
	var d_a: Vector2 = sv.normalized() if sv.length_squared() > 1.0 else Vector2.RIGHT
	var p0: Vector2 = pw_s + Vector2(0.0, ey_s - 10.0)
	var p1: Vector2 = p0 + d_a * clampf(sv.length() * 0.10, 42.0, 96.0)
	var perp: Vector2 = Vector2(-d_a.y, d_a.x) * 8.0
	ln.points = PackedVector2Array([p0, p1, p1 - d_a * 10.0 + perp, p1, p1 - d_a * 10.0 - perp])
	ln.default_color = Color("#fbbf24") if hits_s <= 1 else (Color("#f97316") if hits_s == 2 else Color("#ef4444"))

func _release_stasis_projectile(pr: Dictionary) -> void:
	pr["stasis_timer"] = 0.0
	var raw_arr: Variant = pr.get("stasis_arrow")
	if is_instance_valid(raw_arr):
		(raw_arr as Node).queue_free()
	pr.erase("stasis_arrow")
	var sv: Vector2 = pr.get("stasis_stored_vel", Vector2.RIGHT * 660.0)
	var hits_p: int = maxi(1, int(pr.get("stasis_hits", 1)))
	pr["vel"] = sv.normalized() * clampf(sv.length(), 640.0, 960.0)
	pr["owner_kind"] = "PLAYER"
	pr["dmg"] = int(pr.get("dmg", 7)) + 5 + hits_p * 2
	pr["life"] = 2.4
	var raw_n: Variant = pr.get("node")
	if is_instance_valid(raw_n):
		(raw_n as CanvasItem).modulate = Color("#7dd3fc")
	var ptp: Vector2i = _world_to_tile(pr.get("wpos", Vector2.ZERO))
	m.combo.register_link("STASIS RAILGUN!")
	m.sfx.play_at("stasis_release", pr.get("wpos", Vector2.ZERO), -5.0, 1.32, true)
	m._spawn_shockwave(ptp, 110.0, Color(0.24, 0.86, 1.0, 0.62), 0.016)
	m._spawn_popup(ptp, "STASIS RAILGUN!", Color("#38bdf8"))
	if m.is_sandbox_mode and m.sandbox != null:
		m.sandbox.record_physics_event("STASIS_RAILGUN", sv.length(), "Reversed bolt ×%d" % hits_p)
		m.sandbox.record_physics_event("BOLT_RAILGUN", sv.length(), "Reversed bolt ×%d" % hits_p)

# ------------------------------------------------------------------------------
# Real-Time Weighted A* Grid Pathfinder, LOS Smoothing & Tactical Steering
# ------------------------------------------------------------------------------

func _ensure_static_nav_grids() -> void:
	var w: int = m.map_w
	var h: int = m.map_h
	var total: int = w * h
	if total <= 0:
		return
	var geom_rev: int = int(m.get("fluid_geom_rev")) if m.get("fluid_geom_rev") != null else 0
	var sig: String = "%d|%d|%d|%d|%d|%d|%d|%d" % [
		w, h, geom_rev, nav_version, m.walls.size(), m.chasms.size(), m.wooden_bridges.size(), m.ramps.size()
	]
	# Always rebuild on tiny unit-test arenas (<= 256 tiles) so direct dict mutations never go stale; cache on full dungeon maps!
	if total > 256 and sig == _nav_static_sig and _nav_static_flags.size() == total and _nav_static_elev_ramp.size() == total:
		return
	_nav_static_sig = sig
	_nav_static_flags.resize(total)
	_nav_static_flags.fill(0)
	_nav_static_elev_ramp.resize(total)
	_nav_static_elev_ramp.fill(1) # default elevation = 1, ramp bit = 0

	var m_walls: Dictionary = m.walls
	for wp_k in m_walls.keys():
		var wp: Vector2i = wp_k
		if wp.x >= 0 and wp.y >= 0 and wp.x < w and wp.y < h:
			_nav_static_flags[wp.y * w + wp.x] |= _NF_HARD_BLOCK
	var m_chasms: Dictionary = m.chasms
	var m_bridges: Dictionary = m.wooden_bridges
	for cp_k in m_chasms.keys():
		var cp: Vector2i = cp_k
		if cp.x >= 0 and cp.y >= 0 and cp.x < w and cp.y < h:
			_nav_static_flags[cp.y * w + cp.x] |= _NF_HARD_BLOCK
		for cd in _NAV_DIRS_4:
			var np_c: Vector2i = cp + cd
			if np_c.x >= 0 and np_c.y >= 0 and np_c.x < w and np_c.y < h:
				if not m_bridges.has(np_c):
					_nav_static_flags[np_c.y * w + np_c.x] |= _NF_CHASM_ADJ
	var m_elev: Dictionary = m.elevation
	for ep_k in m_elev.keys():
		var ep: Vector2i = ep_k
		if ep.x >= 0 and ep.y >= 0 and ep.x < w and ep.y < h:
			_nav_static_elev_ramp[ep.y * w + ep.x] = clampi(int(m_elev[ep_k]), 0, 15)
	var m_ramps: Dictionary = m.ramps
	for rp_k in m_ramps.keys():
		var rp: Vector2i = rp_k
		if rp.x >= 0 and rp.y >= 0 and rp.x < w and rp.y < h:
			_nav_static_elev_ramp[rp.y * w + rp.x] |= 16

func _build_nav_occupancy() -> Dictionary:
	_ensure_static_nav_grids()
	var w: int = m.map_w
	var h: int = m.map_h
	var total: int = w * h
	var nav_flags: PackedByteArray = _nav_static_flags.duplicate()
	var mons_mask := PackedByteArray()
	mons_mask.resize(total)
	mons_mask.fill(0)

	var immov: Dictionary = {}
	var mov: Dictionary = {}
	var mons: Dictionary = {}
	for oe in m.entities:
		if int(oe.get("hp", 0)) <= 0:
			continue
		var okind: String = str(oe.get("kind", ""))
		var op: Vector2i = oe.get("pos", Vector2i(-99, -99))
		var osz: int = int(oe.get("size_tiles", 1))
		if okind == "PROP":
			var is_immov: bool = m._is_immovable(oe)
			var moving_fast: bool = (oe.get("vel", Vector2.ZERO) as Vector2).length() >= 30.0
			for dy in range(osz):
				for dx in range(osz):
					var tp := Vector2i(op.x + dx, op.y + dy)
					if is_immov:
						immov[tp] = true
						if tp.x >= 0 and tp.y >= 0 and tp.x < w and tp.y < h:
							nav_flags[tp.y * w + tp.x] |= _NF_IMMOV_PROP
					elif not moving_fast:
						mov[tp] = true
						if tp.x >= 0 and tp.y >= 0 and tp.x < w and tp.y < h:
							nav_flags[tp.y * w + tp.x] |= _NF_MOV_PROP
		elif okind == "MONSTER":
			var oid: String = str(oe.get("id", ""))
			for dy in range(osz):
				for dx in range(osz):
					var mtp := Vector2i(op.x + dx, op.y + dy)
					mons[mtp] = oid
					if mtp.x >= 0 and mtp.y >= 0 and mtp.x < w and mtp.y < h:
						mons_mask[mtp.y * w + mtp.x] = 1

	# Stamp closed doors, dynamic blocked obstacles, burning/acid surfaces, and air gases in sparse O(K) loops!
	for dp_k in m.doors.keys():
		var d_info: Dictionary = m.doors[dp_k]
		if not bool(d_info.get("open", false)):
			var dp: Vector2i = dp_k
			if dp.x >= 0 and dp.y >= 0 and dp.x < w and dp.y < h:
				nav_flags[dp.y * w + dp.x] |= (_NF_HARD_BLOCK if bool(d_info.get("barred", false)) else _NF_CLOSED_DOOR)

	var obs_blocked: Dictionary = {}
	if m.obstacles_sys != null and not m.obstacles.is_empty():
		for ob in m.obstacles:
			var ok_o: String = str(ob.get("kind", ""))
			var obp: Vector2i = ob["pos"]
			var blk_o: bool = false
			if ok_o == "CRUMBLING_SLAB" and str(ob.get("state", "INTACT")) == "COLLAPSED":
				blk_o = true
			elif ok_o == "DRAWBRIDGE" and not bool(ob.get("is_open", false)):
				blk_o = true
			elif not bool(ob.get("destroyed", false)):
				if (ok_o == "WINCH_GATE" or ok_o == "SLAG_SEALED_GATE") and not bool(ob.get("is_open", false)):
					blk_o = true
				elif ok_o == "FORGE_PISTON" and str(ob.get("state", "")) == "ACTIVE":
					blk_o = true
			if blk_o:
				obs_blocked[obp] = true
				if obp.x >= 0 and obp.y >= 0 and obp.x < w and obp.y < h:
					nav_flags[obp.y * w + obp.x] |= _NF_HARD_BLOCK

	for sp_k in m.surfaces.keys():
		var sk: String = str(m.surfaces[sp_k])
		if sk == "BURNING" or sk == "ACID":
			var sp: Vector2i = sp_k
			if sp.x >= 0 and sp.y >= 0 and sp.x < w and sp.y < h:
				nav_flags[sp.y * w + sp.x] |= (_NF_BURNING if sk == "BURNING" else _NF_ACID)
	for gp_k in m.air_gases.keys():
		var gp_a: Vector2i = gp_k
		if gp_a.x >= 0 and gp_a.y >= 0 and gp_a.x < w and gp_a.y < h:
			nav_flags[gp_a.y * w + gp_a.x] |= _NF_AIR_GAS

	return {
		"immov": immov,
		"mov": mov,
		"mons": mons,
		"obs": obs_blocked,
		"flags": nav_flags,
		"elev_ramp": _nav_static_elev_ramp,
		"mons_mask": mons_mask,
		"w": w,
		"h": h,
	}

func _is_nav_footprint_clear(top_left: Vector2i, sz_t: int, immov_props: Dictionary, allow_start_tl: Vector2i = Vector2i(-999, -999), block_closed_doors: bool = false, obs_blocked: Variant = null) -> bool:
	if top_left.x < 0 or top_left.y < 0 or top_left.x + sz_t > m.map_w or top_left.y + sz_t > m.map_h:
		return false
	var m_walls: Dictionary = m.walls
	var m_chasms: Dictionary = m.chasms
	var m_doors: Dictionary = m.doors
	var has_obs_dict: bool = (obs_blocked is Dictionary)
	var obs_dict: Dictionary = obs_blocked if has_obs_dict else {}
	var has_obs_entries: bool = has_obs_dict and not obs_dict.is_empty()
	for dy in range(sz_t):
		for dx in range(sz_t):
			var tp := Vector2i(top_left.x + dx, top_left.y + dy)
			if m_walls.has(tp) or m_chasms.has(tp):
				return false
			if has_obs_dict:
				if has_obs_entries and obs_dict.has(tp):
					return false
			elif m.obstacles_sys != null and (m.obstacles_sys.is_tile_blocked_by_obstacle(tp) or m.obstacles_sys.is_tile_dynamic_chasm(tp)):
				return false
			if m_doors.has(tp) and not bool(m_doors[tp].get("open", false)):
				if block_closed_doors or bool(m_doors[tp].get("barred", false)):
					return false
			if immov_props.has(tp):
				var inside_start: bool = (
					allow_start_tl.x >= 0 and
					tp.x >= allow_start_tl.x and tp.x < allow_start_tl.x + sz_t and
					tp.y >= allow_start_tl.y and tp.y < allow_start_tl.y + sz_t
				)
				if not inside_start:
					return false
	return true

func _can_nav_step(from_tl: Vector2i, to_tl: Vector2i, sz_t: int, immov_props: Dictionary, start_tl: Vector2i, block_closed_doors: bool = false, obs_blocked: Variant = null) -> bool:
	if not _is_nav_footprint_clear(to_tl, sz_t, immov_props, start_tl, block_closed_doors, obs_blocked):
		return false
	# Block 2-tier sheer cliffs (z=0 -> z=2 without ramp) matching _collides_world()!
	var m_elev: Dictionary = m.elevation
	var m_ramps: Dictionary = m.ramps
	for dy in range(sz_t):
		for dx in range(sz_t):
			var src_p := Vector2i(from_tl.x + dx, from_tl.y + dy)
			var dst_p := Vector2i(to_tl.x + dx, to_tl.y + dy)
			if (int(m_elev.get(dst_p, 1)) - int(m_elev.get(src_p, 1))) >= 2 and not m_ramps.has(src_p) and not m_ramps.has(dst_p):
				return false
	# Strict corner-cutting prevention on diagonals so circular enemy hitboxes never clip walls, chasms, or props!
	var d: Vector2i = to_tl - from_tl
	if d.x != 0 and d.y != 0:
		var ox := Vector2i(from_tl.x + d.x, from_tl.y)
		var oy := Vector2i(from_tl.x, from_tl.y + d.y)
		if not _is_nav_footprint_clear(ox, sz_t, immov_props, start_tl, block_closed_doors, obs_blocked):
			return false
		if not _is_nav_footprint_clear(oy, sz_t, immov_props, start_tl, block_closed_doors, obs_blocked):
			return false
		var fe: int = int(m_elev.get(from_tl, 1))
		if (int(m_elev.get(ox, 1)) - fe) >= 2 and not m_ramps.has(from_tl) and not m_ramps.has(ox):
			return false
		if (int(m_elev.get(oy, 1)) - fe) >= 2 and not m_ramps.has(from_tl) and not m_ramps.has(oy):
			return false
	return true

func _nav_heuristic(a: Vector2i, b: Vector2i) -> float:
	var dx: int = absi(a.x - b.x)
	var dy: int = absi(a.y - b.y)
	return (float(maxi(dx, dy)) + 0.4142 * float(mini(dx, dy))) * 1.001

func _find_nearest_clear_tile(target_tl: Vector2i, ref_tl: Vector2i, sz_t: int, immov_props: Dictionary, block_closed_doors: bool = false, obs_blocked: Variant = null) -> Vector2i:
	if _is_nav_footprint_clear(target_tl, sz_t, immov_props, Vector2i(-999, -999), block_closed_doors, obs_blocked):
		return target_tl
	var best_p := Vector2i(-1, -1)
	var best_sc: float = 1e9
	for rad_t in range(1, 3):
		for dy in range(-rad_t, rad_t + 1):
			for dx in range(-rad_t, rad_t + 1):
				if maxi(absi(dx), absi(dy)) != rad_t:
					continue
				var cand := Vector2i(target_tl.x + dx, target_tl.y + dy)
				if not _is_nav_footprint_clear(cand, sz_t, immov_props, Vector2i(-999, -999), block_closed_doors, obs_blocked):
					continue
				var sc: float = float(dx * dx + dy * dy) * 4.0 + Vector2(cand - ref_tl).length() * 0.25
				if sc < best_sc:
					best_sc = sc
					best_p = cand
		if best_p != Vector2i(-1, -1):
			return best_p
	return target_tl

func find_enemy_path(ent: Dictionary, start_tl: Vector2i, raw_goal_tl: Vector2i, nav_occ: Dictionary = {}, max_nodes: int = 960) -> Dictionary:
	var occ: Dictionary = nav_occ if (not nav_occ.is_empty() and nav_occ.has("flags")) else _build_nav_occupancy()
	var immov_props: Dictionary = occ["immov"]
	var mons: Dictionary = occ["mons"]
	var obs_blocked: Variant = occ.get("obs", null)
	var nav_flags: PackedByteArray = occ["flags"]
	var elev_ramp: PackedByteArray = occ["elev_ramp"]
	var mons_mask: PackedByteArray = occ["mons_mask"]
	var w: int = int(occ["w"])
	var h: int = int(occ["h"])
	var total: int = w * h

	var sz_t: int = int(ent.get("size_tiles", 1))
	var eid: String = str(ent.get("id", ""))
	var block_closed_d: bool = (str(ent.get("alert", "HOSTILE")) == "UNWARY")
	var goal_tl: Vector2i = _find_nearest_clear_tile(raw_goal_tl, start_tl, sz_t, immov_props, block_closed_d, obs_blocked)
	var goal_clear: bool = _is_nav_footprint_clear(goal_tl, sz_t, immov_props, Vector2i(-999, -999), block_closed_d, obs_blocked)

	if start_tl == goal_tl or total <= 0 or start_tl.x < 0 or start_tl.y < 0 or start_tl.x >= w or start_tl.y >= h:
		var empty_p: Array[Vector2i] = []
		return {"path": empty_p, "reached": goal_clear, "target": start_tl}

	var chasm_edge_pen: float = 2.6 if get_entity_mass(ent) >= 1.8 else 1.5
	var block_mask: int = (_NF_HARD_BLOCK | _NF_CLOSED_DOOR) if block_closed_d else _NF_HARD_BLOCK
	var solid_mask: int = block_mask | _NF_IMMOV_PROP
	var max_x: int = w - sz_t
	var max_y: int = h - sz_t
	var sx: int = start_tl.x
	var sy: int = start_tl.y
	var gx: int = goal_tl.x
	var gy: int = goal_tl.y
	var start_idx: int = sy * w + sx
	var goal_idx: int = gy * w + gx

	# Reusable flat typed scratch arrays (C++ fill in ~2 microseconds, zero Dictionary hashing or Vector2i allocation!)
	if _astar_closed.size() != total:
		_astar_closed.resize(total)
		_astar_g.resize(total)
		_astar_parent.resize(total)
	_astar_closed.fill(0)
	_astar_g.fill(1e9)
	_astar_parent.fill(-1)

	var init_dx: int = absi(sx - gx)
	var init_dy: int = absi(sy - gy)
	var init_h: float = (float(init_dx if init_dx > init_dy else init_dy) + 0.4142 * float(init_dy if init_dx > init_dy else init_dx)) * 1.001
	var open_nodes: PackedInt32Array = PackedInt32Array([start_idx])
	var open_f: PackedFloat32Array = PackedFloat32Array([init_h])
	_astar_g[start_idx] = 0.0

	var best_fallback_idx: int = start_idx
	var best_fallback_h: float = init_h
	var reached: bool = false
	var expanded: int = 0
	var is_1x1: bool = (sz_t == 1)

	while not open_nodes.is_empty() and expanded < max_nodes:
		# Pop lowest-f index from binary min-heap
		var cur_idx: int = open_nodes[0]
		var last_idx: int = open_nodes.size() - 1
		if last_idx > 0:
			open_nodes[0] = open_nodes[last_idx]
			open_f[0] = open_f[last_idx]
			open_nodes.resize(last_idx)
			open_f.resize(last_idx)
			var hi: int = 0
			while true:
				var li: int = (hi << 1) + 1
				var ri: int = li + 1
				var sm: int = hi
				if li < last_idx and open_f[li] < open_f[sm]:
					sm = li
				if ri < last_idx and open_f[ri] < open_f[sm]:
					sm = ri
				if sm == hi:
					break
				var tn: int = open_nodes[hi]
				var tf: float = open_f[hi]
				open_nodes[hi] = open_nodes[sm]
				open_f[hi] = open_f[sm]
				open_nodes[sm] = tn
				open_f[sm] = tf
				hi = sm
		else:
			open_nodes.resize(0)
			open_f.resize(0)

		if _astar_closed[cur_idx] != 0:
			continue
		_astar_closed[cur_idx] = 1
		expanded += 1

		var cx: int = cur_idx % w
		var cy: int = int(cur_idx / w)
		var cdx: int = absi(cx - gx)
		var cdy: int = absi(cy - gy)
		var cur_h: float = (float(cdx if cdx > cdy else cdy) + 0.4142 * float(cdy if cdx > cdy else cdx)) * 1.001
		if cur_h < best_fallback_h - 0.001:
			best_fallback_h = cur_h
			best_fallback_idx = cur_idx

		if cur_idx == goal_idx:
			reached = true
			break
		if not goal_clear and cur_h <= 1.45:
			best_fallback_idx = cur_idx
			break

		var cur_g: float = _astar_g[cur_idx]
		var cur_er: int = elev_ramp[cur_idx]
		var cur_el: int = cur_er & 15
		var cur_is_ramp: bool = (cur_er & 16) != 0

		for di in range(8):
			var d: Vector2i = _NAV_DIRS_8[di]
			var nx: int = cx + d.x
			var ny: int = cy + d.y
			if nx < 0 or ny < 0 or nx > max_x or ny > max_y:
				continue
			var nidx: int = ny * w + nx
			if _astar_closed[nidx] != 0:
				continue

			var step_cost: float = 1.4142 if (d.x != 0 and d.y != 0) else 1.0
			if is_1x1:
				var nf: int = nav_flags[nidx]
				if (nf & solid_mask) != 0:
					continue
				var ner: int = elev_ramp[nidx]
				if ((ner & 15) - cur_el) >= 2 and not cur_is_ramp and (ner & 16) == 0:
					continue
				if d.x != 0 and d.y != 0:
					var ox_idx: int = cy * w + nx
					var oy_idx: int = ny * w + cx
					var oxf: int = nav_flags[ox_idx]
					if (oxf & block_mask) != 0 or ((oxf & _NF_IMMOV_PROP) != 0 and ox_idx != start_idx):
						continue
					var oyf: int = nav_flags[oy_idx]
					if (oyf & block_mask) != 0 or ((oyf & _NF_IMMOV_PROP) != 0 and oy_idx != start_idx):
						continue
					var ox_er: int = elev_ramp[ox_idx]
					if ((ox_er & 15) - cur_el) >= 2 and not cur_is_ramp and (ox_er & 16) == 0:
						continue
					var oy_er: int = elev_ramp[oy_idx]
					if ((oy_er & 15) - cur_el) >= 2 and not cur_is_ramp and (oy_er & 16) == 0:
						continue
				if (nf & _NF_BURNING) != 0:
					step_cost += 6.5
				elif (nf & _NF_ACID) != 0:
					step_cost += 5.5
				if (nf & _NF_AIR_GAS) != 0:
					step_cost += 2.2
				if (nf & _NF_MOV_PROP) != 0:
					step_cost += 6.5
				if (nf & _NF_CLOSED_DOOR) != 0:
					step_cost += 0.5
				if mons_mask[nidx] != 0 and nidx != goal_idx:
					if str(mons.get(Vector2i(nx, ny), "")) != eid:
						step_cost += 1.6
				if (nf & _NF_CHASM_ADJ) != 0 and nidx != goal_idx:
					step_cost += chasm_edge_pen
			else:
				# Multi-tile (2x2) flat-grid clearance, cliff & corner-cutting check!
				var step_ok: bool = true
				for fdy in range(sz_t):
					var row_src: int = (cy + fdy) * w + cx
					var row_dst: int = (ny + fdy) * w + nx
					for fdx in range(sz_t):
						var s_i: int = row_src + fdx
						var t_i: int = row_dst + fdx
						var tf_b: int = nav_flags[t_i]
						if (tf_b & block_mask) != 0:
							step_ok = false
							break
						if (tf_b & _NF_IMMOV_PROP) != 0:
							var tx: int = nx + fdx
							var ty: int = ny + fdy
							if not (tx >= sx and tx < sx + sz_t and ty >= sy and ty < sy + sz_t):
								step_ok = false
								break
						var ser_2: int = elev_ramp[s_i]
						var ter_2: int = elev_ramp[t_i]
						if ((ter_2 & 15) - (ser_2 & 15)) >= 2 and (ser_2 & 16) == 0 and (ter_2 & 16) == 0:
							step_ok = false
							break
					if not step_ok:
						break
				if not step_ok:
					continue
				if d.x != 0 and d.y != 0:
					# Corner clearance for ox=(nx, cy) and oy=(cx, ny)
					for corner_i in range(2):
						var c_x: int = nx if corner_i == 0 else cx
						var c_y: int = cy if corner_i == 0 else ny
						for fdy2 in range(sz_t):
							var row_c: int = (c_y + fdy2) * w + c_x
							for fdx2 in range(sz_t):
								var c_idx2: int = row_c + fdx2
								var cf_b: int = nav_flags[c_idx2]
								if (cf_b & block_mask) != 0:
									step_ok = false
									break
								if (cf_b & _NF_IMMOV_PROP) != 0:
									var ctx2: int = c_x + fdx2
									var cty2: int = c_y + fdy2
									if not (ctx2 >= sx and ctx2 < sx + sz_t and cty2 >= sy and cty2 < sy + sz_t):
										step_ok = false
										break
							if not step_ok:
								break
						if not step_ok:
							break
						var cer2: int = elev_ramp[c_y * w + c_x]
						if ((cer2 & 15) - cur_el) >= 2 and not cur_is_ramp and (cer2 & 16) == 0:
							step_ok = false
							break
					if not step_ok:
						continue
				for fdy3 in range(sz_t):
					var row_cost: int = (ny + fdy3) * w + nx
					for fdx3 in range(sz_t):
						var ci3: int = row_cost + fdx3
						var nf3: int = nav_flags[ci3]
						if (nf3 & _NF_BURNING) != 0:
							step_cost += 6.5
						elif (nf3 & _NF_ACID) != 0:
							step_cost += 5.5
						if (nf3 & _NF_AIR_GAS) != 0:
							step_cost += 2.2
						if (nf3 & _NF_MOV_PROP) != 0:
							step_cost += 6.5
						if (nf3 & _NF_CLOSED_DOOR) != 0:
							step_cost += 0.5
						if mons_mask[ci3] != 0 and nidx != goal_idx:
							if str(mons.get(Vector2i(nx + fdx3, ny + fdy3), "")) != eid:
								step_cost += 1.6
						if (nf3 & _NF_CHASM_ADJ) != 0 and nidx != goal_idx:
							step_cost += chasm_edge_pen

			var tent_g: float = cur_g + step_cost
			if tent_g < _astar_g[nidx]:
				_astar_parent[nidx] = cur_idx
				_astar_g[nidx] = tent_g
				var hdx: int = absi(nx - gx)
				var hdy: int = absi(ny - gy)
				var nf_val: float = tent_g + (float(hdx if hdx > hdy else hdy) + 0.4142 * float(hdy if hdx > hdy else hdx)) * 1.001
				open_nodes.append(nidx)
				open_f.append(nf_val)
				var ci: int = open_nodes.size() - 1
				while ci > 0:
					var pi: int = (ci - 1) >> 1
					if open_f[ci] < open_f[pi]:
						var sn: int = open_nodes[ci]
						var sfv: float = open_f[ci]
						open_nodes[ci] = open_nodes[pi]
						open_f[ci] = open_f[pi]
						open_nodes[pi] = sn
						open_f[pi] = sfv
						ci = pi
					else:
						break

	var end_idx: int = goal_idx if reached else best_fallback_idx
	var end_tl := Vector2i(end_idx % w, int(end_idx / w))
	var rev: Array[Vector2i] = []
	var walk_i: int = end_idx
	var guard_c: int = 0
	while walk_i != start_idx and walk_i >= 0 and guard_c < 512:
		var par_i: int = _astar_parent[walk_i]
		if par_i < 0:
			break
		rev.append(Vector2i(walk_i % w, int(walk_i / w)))
		walk_i = par_i
		guard_c += 1
	rev.reverse()
	return {"path": rev, "reached": reached, "target": end_tl, "expanded": expanded}

func _has_clear_walk_segment(from_w: Vector2, to_w: Vector2, rad: float, sz_t: int, immov_props: Dictionary, mov_props: Dictionary, block_closed_doors: bool = false, obs_blocked: Variant = null) -> bool:
	var diff: Vector2 = to_w - from_w
	var dist: float = diff.length()
	if dist < 6.0:
		return true
	var dir: Vector2 = diff / dist
	var perp := Vector2(-dir.y, dir.x)
	var lat_r: float = maxf(rad * 0.90, 12.0)
	var steps: int = maxi(2, int(ceil(dist / 14.0)))
	var prev_e: int = m._get_elev(_world_to_tile(from_w))
	var has_obs_dict: bool = (obs_blocked is Dictionary)
	var obs_dict: Dictionary = obs_blocked if has_obs_dict else {}
	var has_obs_entries: bool = has_obs_dict and not obs_dict.is_empty()
	for si in range(1, steps + 1):
		var frac: float = float(si) / float(steps)
		var base_p: Vector2 = from_w + diff * frac
		var c_tile: Vector2i = _world_to_tile(base_p)
		var ce: int = m._get_elev(c_tile)
		if (ce - prev_e) >= 2 and not m.ramps.has(c_tile):
			return false
		prev_e = ce
		for side in [-1.0, 0.0, 1.0]:
			var sp_w: Vector2 = base_p + perp * (side * lat_r)
			var tp: Vector2i = _world_to_tile(sp_w)
			if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
				return false
			if m.walls.has(tp) or m.chasms.has(tp):
				return false
			if has_obs_dict:
				if has_obs_entries and obs_dict.has(tp):
					return false
			elif m.obstacles_sys != null and (m.obstacles_sys.is_tile_blocked_by_obstacle(tp) or m.obstacles_sys.is_tile_dynamic_chasm(tp)):
				return false
			if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
				if block_closed_doors or bool(m.doors[tp].get("barred", false)):
					return false
			if immov_props.has(tp) or mov_props.has(tp):
				return false
			var sf: String = str(m.surfaces.get(tp, ""))
			if sf == "BURNING" or sf == "ACID":
				return false
			if sz_t >= 2:
				var tl_2: Vector2i = _world_to_entity_tile(base_p, sz_t)
				if not _is_nav_footprint_clear(tl_2, sz_t, immov_props, Vector2i(-999, -999), block_closed_doors, obs_blocked):
					return false
	return true

func _has_chasm_on_segment(from_w: Vector2, to_w: Vector2) -> bool:
	var diff: Vector2 = to_w - from_w
	var dist: float = diff.length()
	if dist < 8.0:
		return false
	var steps: int = maxi(2, int(ceil(dist / 16.0)))
	for si in range(1, steps + 1):
		var tp: Vector2i = _world_to_tile(from_w + diff * (float(si) / float(steps)))
		if m.chasms.has(tp):
			return true
	return false

func _pick_kite_goal_tile(e: Dictionary, ep: Vector2i, pp: Vector2i, away_dir: Vector2, nav_occ: Dictionary) -> Vector2i:
	var immov_props: Dictionary = nav_occ["immov"]
	var mov_props: Dictionary = nav_occ["mov"]
	var obs_blocked: Variant = nav_occ.get("obs", null)
	var sz_t: int = int(e.get("size_tiles", 1))
	var base_a: float = away_dir.angle()
	var best_t: Vector2i = ep
	var best_sc: float = -1e9
	for ang_off in [0.0, 0.55, -0.55, 1.15, -1.15, 1.65, -1.65]:
		var dvec := Vector2(cos(base_a + ang_off), sin(base_a + ang_off))
		for dist_t in [2.0, 3.0]:
			var cand := Vector2i(ep.x + int(round(dvec.x * dist_t)), ep.y + int(round(dvec.y * dist_t)))
			if cand == ep or not _is_nav_footprint_clear(cand, sz_t, immov_props, Vector2i(-999, -999), false, obs_blocked):
				continue
			if mov_props.has(cand):
				continue
			var sf: String = str(m.surfaces.get(cand, ""))
			if sf == "BURNING" or sf == "ACID":
				continue
			var d_to_p: float = Vector2(cand - pp).length()
			var sc: float = minf(d_to_p, 5.2) * 2.2 - Vector2(cand - ep).length() * 0.35
			if m.enemy_ai._has_clear_los(cand, pp):
				sc += 2.5
			# Avoid backing directly onto an abyssal chasm lip
			for c4 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if m.chasms.has(cand + c4):
					sc -= 1.2
					break
			if sc > best_sc:
				best_sc = sc
				best_t = cand
	return best_t

func _steer_enemy_along_path(e: Dictionary, ew: Vector2, ep: Vector2i, goal_tl: Vector2i, goal_exact_w: Vector2, use_exact_end: bool, sim_dt: float, nav_occ: Dictionary, repath_interval: float = 0.35, max_nodes: int = 512) -> Vector2:
	var sz_t: int = int(e.get("size_tiles", 1))
	var rad: float = float(e.get("radius", 13.0))
	var immov_props: Dictionary = nav_occ["immov"]
	var mov_props: Dictionary = nav_occ["mov"]
	var obs_blocked: Variant = nav_occ.get("obs", null)
	var block_closed_seg: bool = (str(e.get("alert", "HOSTILE")) == "UNWARY")
	var r_timer: float = float(e.get("nav_repath_timer", 0.0)) - sim_dt
	e["nav_repath_timer"] = r_timer
	var cur_path: Array = e.get("nav_path", [])
	var cur_idx: int = int(e.get("nav_idx", 0))
	var old_goal: Vector2i = e.get("nav_goal", Vector2i(-999, -999))
	var prev_ver: int = int(e.get("nav_ver", -1))
	var need_repath: bool = (
		prev_ver != nav_version or
		old_goal != goal_tl or
		r_timer <= 0.0 or
		(cur_path.is_empty() and ep != goal_tl and bool(e.get("nav_reached", true)))
	)
	if need_repath:
		# Strictly enforce per-frame A* repath budget (max 2/frame!) so nav_version bumps & fire spread NEVER cause thundering-herd spikes!
		if _frame_repath_budget > 0:
			_frame_repath_budget -= 1
			var res: Dictionary = find_enemy_path(e, ep, goal_tl, nav_occ, max_nodes)
			if int(res.get("expanded", 0)) >= 320:
				_frame_repath_budget = 0
			cur_path = res["path"]
			cur_idx = 0
			e["nav_path"] = cur_path
			e["nav_idx"] = 0
			e["nav_goal"] = goal_tl
			e["nav_ver"] = nav_version
			e["nav_reached"] = bool(res["reached"])
			var base_iv: float = repath_interval if bool(res["reached"]) else maxf(repath_interval, 1.35)
			e["nav_repath_timer"] = base_iv + m.rng.randf_range(0.04, 0.28)
		else:
			# Deferred to upcoming frame: keep following existing cur_path smoothly & stagger retry!
			e["nav_repath_timer"] = m.rng.randf_range(0.04, 0.14)

	if cur_path.is_empty():
		if use_exact_end and bool(e.get("nav_reached", false)):
			var to_ex: Vector2 = goal_exact_w - ew
			if to_ex.length() > 10.0 and _has_clear_walk_segment(ew, goal_exact_w, rad, sz_t, immov_props, mov_props, block_closed_seg, obs_blocked):
				return to_ex.normalized()
		return Vector2.ZERO

	# Advance arrived waypoints + string-pull smoothly across open tiles without clipping corners/hazards!
	while cur_idx < cur_path.size():
		var wp_tl: Vector2i = cur_path[cur_idx]
		var wp_w: Vector2 = _entity_ground_center(wp_tl, sz_t)
		var is_last: bool = (cur_idx == cur_path.size() - 1)
		if is_last and use_exact_end and bool(e.get("nav_reached", false)):
			wp_w = goal_exact_w
		var arrive_d: float = 10.0 if is_last else 15.0
		if ew.distance_to(wp_w) <= arrive_d:
			cur_idx += 1
			continue
		# Lookahead string-pulling up to 2 waypoints ahead if completely collision- & hazard-free
		var pulled: bool = false
		for look in [2, 1]:
			if cur_idx + look < cur_path.size():
				var ahead_tl: Vector2i = cur_path[cur_idx + look]
				var ahead_w: Vector2 = _entity_ground_center(ahead_tl, sz_t)
				if (cur_idx + look == cur_path.size() - 1) and use_exact_end and bool(e.get("nav_reached", false)):
					ahead_w = goal_exact_w
				if _has_clear_walk_segment(ew, ahead_w, rad, sz_t, immov_props, mov_props, block_closed_seg, obs_blocked):
					cur_idx += look
					pulled = true
					break
		if pulled:
			continue
		break

	e["nav_idx"] = cur_idx
	if cur_idx >= cur_path.size():
		return Vector2.ZERO
	var tgt_tl: Vector2i = cur_path[cur_idx]
	var tgt_w: Vector2 = _entity_ground_center(tgt_tl, sz_t)
	if (cur_idx == cur_path.size() - 1) and use_exact_end and bool(e.get("nav_reached", false)):
		tgt_w = goal_exact_w
	var to_t: Vector2 = tgt_w - ew
	return to_t.normalized() if to_t.length_squared() > 1.0 else Vector2.ZERO

# ------------------------------------------------------------------------------
# Real-Time Hitman-Style Enemy AI & Telegraphed Windups
# ------------------------------------------------------------------------------

func _step_enemies(sim_dt: float) -> void:
	if sim_dt <= 0.0:
		return
	if m.is_sandbox_mode and m.sandbox != null and m.sandbox.ai_mode != "COMBAT":
		return
	if m.is_map_maker_mode and m.map_maker != null and (m.map_maker.is_editing or m.map_maker.ai_frozen):
		return
	var pw: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
	var pp: Vector2i = m.player_ent["pos"]
	var p_in_smoke: bool = str(m.surfaces.get(pp, "")) in ["SMOKE", "STEAM"]
	var quiet_prowl_det: bool = not m.lantern_lit
	var detect_px: float = (2.65 if quiet_prowl_det else (3.0 if p_in_smoke else 6.0)) * TILE_SIZE
	var nav_occ: Dictionary = _build_nav_occupancy()
	_frame_repath_budget = _NAV_REPATH_BUDGET_PER_FRAME
	var hostile_live_cnt: int = 0
	var active_monsters: Array = []
	for e_hc in m.entities:
		if e_hc.get("kind") == "MONSTER" and int(e_hc.get("hp", 0)) > 0:
			active_monsters.append(e_hc)
			if str(e_hc.get("alert", "UNWARY")) == "HOSTILE":
				hostile_live_cnt += 1
	if hostile_live_cnt >= 2 and not m.garrison_lockdown:
		m.trigger_garrison_lockdown("Multiple guards alerted")
	# Prioritize nearest HOSTILE pursuers first for the per-frame A* budget, then INVESTIGATING/FLEEING, then nearby UNWARY patrols!
	if active_monsters.size() > 1:
		active_monsters.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var sa: String = str(a.get("alert", "UNWARY"))
			var sb: String = str(b.get("alert", "UNWARY"))
			var pa: int = 0 if sa == "HOSTILE" else (1 if sa != "UNWARY" else 2)
			var pb: int = 0 if sb == "HOSTILE" else (1 if sb != "UNWARY" else 2)
			if pa != pb:
				return pa < pb
			var aw: Vector2 = a.get("wpos", _tile_center(a.get("pos", Vector2i.ZERO)))
			var bw: Vector2 = b.get("wpos", _tile_center(b.get("pos", Vector2i.ZERO)))
			return aw.distance_squared_to(pw) < bw.distance_squared_to(pw)
		)

	for e in active_monsters:
		if int(e.get("hp", 0)) <= 0:
			continue
		if not e.has("wpos"):
			init_entity(e)
		_update_entity_combat_grime(e, sim_dt, false)
		if _is_overseer_kael(e):
			_sync_kael_phase_state(e)
			_check_kael_auto_shatter(e)
		# Tick Armor Crack debuff (from PUNISH! — reduces effective armor by 1 for 3.5s, floor 0)
		var ac_rem_e: float = float(e.get("armor_crack_timer", 0.0))
		if ac_rem_e > 0.0:
			e["armor_crack_timer"] = maxf(0.0, ac_rem_e - sim_dt)
		var pt_rem_e: float = float(e.get("player_touched_t", 0.0))
		if pt_rem_e > 0.0:
			e["player_touched_t"] = maxf(0.0, pt_rem_e - sim_dt)
		# Tick Enemy Poise / Stagger & slow regen after 2.8s delay
		var stag_rem_e: float = float(e.get("stagger_timer", 0.0))
		if stag_rem_e > 0.0:
			stag_rem_e = maxf(0.0, stag_rem_e - sim_dt)
			e["stagger_timer"] = stag_rem_e
			e["combat_phase"] = "RECOVERY"
			e["recovery_timer"] = maxf(float(e.get("recovery_timer", 0.0)), stag_rem_e)
			if stag_rem_e <= 0.0:
				var pm_rest: float = float(e.get("poise_max", _get_archetype_poise_max(e)))
				e["poise_max"] = pm_rest
				e["poise"] = pm_rest
				if e.has("_saved_shield_dir"):
					e["shield_dir"] = e["_saved_shield_dir"]
					e.erase("_saved_shield_dir")
				e["combat_phase"] = "IDLE"
			if m != null and m.has_method("_update_enemy_poise_bar"):
				m._update_enemy_poise_bar(e)
			continue
		else:
			var prd_e: float = float(e.get("poise_regen_delay", 0.0))
			if prd_e > 0.0:
				e["poise_regen_delay"] = maxf(0.0, prd_e - sim_dt)
			else:
				var pmax_e: float = float(e.get("poise_max", 0.0))
				if pmax_e <= 0.0:
					pmax_e = _get_archetype_poise_max(e)
					e["poise_max"] = pmax_e
					e["poise"] = pmax_e
				var pcur_e: float = float(e.get("poise", pmax_e))
				if pcur_e < pmax_e:
					e["poise"] = minf(pmax_e, pcur_e + maxf(2.0, pmax_e * 0.18) * sim_dt)
					if m != null and m.has_method("_update_enemy_poise_bar"):
						m._update_enemy_poise_bar(e)
		if bool(e.get("charge_active", false)):
			continue
		if m.living != null and m.living.is_crane_swing_active(e):
			continue
		# Skip AI control while frozen in Chronos Stasis, airborne, knocked down, teetering, sliding fast, or BRITTLE!
		# Respect Boss / hyper_armor poise during WINDUP against non-CC knockback!
		var vel: Vector2 = e.get("vel", Vector2.ZERO)
		var is_poised_w: bool = (
			float(e.get("windup_timer", 0.0)) > 0.0
			and (bool(e.get("is_boss", false)) or str(e.get("archetype", "")) == "BOSS" or bool(e.get("hyper_armor", false)))
		)
		var hard_cc: bool = (
			float(e.get("stasis_timer", 0.0)) > 0.0
			or float(e.get("knockdown_timer", 0.0)) > 0.0
			or float(e.get("teeter_timer", 0.0)) > 0.0
			or float(e.get("height_z", 0.0)) > 0.14
			or int(e.get("brittle_turns", 0)) > 0
		)
		if hard_cc or (vel.length() > 70.0 and not is_poised_w):
			if float(e.get("windup_timer", 0.0)) > 0.0:
				e["windup_timer"] = 0.0
				e["windup_kind"] = ""
				e["combat_phase"] = "IDLE"
				m._spawn_popup(e["pos"], "⚡ INTERRUPTED!", Color("#38bdf8"))
			var rec_cc: float = float(e.get("recovery_timer", 0.0))
			if rec_cc > 0.0:
				rec_cc = maxf(0.0, rec_cc - sim_dt)
				e["recovery_timer"] = rec_cc
				if rec_cc <= 0.0 and str(e.get("combat_phase", "IDLE")) == "RECOVERY":
					e["combat_phase"] = "IDLE"
			continue

		var sz_t: int = int(e.get("size_tiles", 1))
		var ew: Vector2 = e["wpos"]
		var ep: Vector2i = _world_to_entity_tile(ew, sz_t)
		e["pos"] = ep
		var arch: String = str(e.get("archetype", "GOBLIN"))
		var eff_pw: Vector2 = pw
		var eff_pp: Vector2i = pp
		var to_p: Vector2 = eff_pw - ew
		var dist_p: float = to_p.length()
		var fdir: Vector2 = (e.get("facing_dir", Vector2(-1.0, 0.0)) as Vector2)
		if fdir.length_squared() < 0.01:
			fdir = Vector2(-1.0, 0.0)
		else:
			fdir = fdir.normalized()
		# Hitman Directional Vision Cone (tightened when Torvald dims lantern for Quiet Prowl)
		var prox_tiles: float = 1.05 if quiet_prowl_det else 1.25
		var cone_dot_min: float = 0.74 if quiet_prowl_det else 0.62
		var in_prox: bool = (dist_p <= prox_tiles * TILE_SIZE)
		var eff_detect_px: float = detect_px * float(e.get("vision_mult", 1.0))
		var in_cone: bool = (dist_p <= eff_detect_px and dist_p > 1.0 and to_p.normalized().dot(fdir) >= cone_dot_min)
		var can_see_p: bool = (in_prox or in_cone) and m.visible_tiles.has(ep) and m.enemy_ai._has_clear_los(ep, pp)

		# Detection transition
		var alert_st: String = str(e.get("alert", "UNWARY"))
		if alert_st in ["UNWARY", "INVESTIGATING"] and can_see_p:
			e["alert"] = "HOSTILE"
			e["ai_state"] = "CHASE"
			e["idle_activity"] = ""
			e["attack_cd"] = maxf(float(e.get("attack_cd", 0.0)), 0.55)
			e["nav_path"] = []
			e["nav_repath_timer"] = 0.0
			e["stuck_timer"] = 0.0
			m._update_alert_badge(e)
			if m.sfx != null:
				m.sfx.play_cue("alert_spotted", ew, {"spatial": true, "elev_delta": _elev_delta_from_player(ep)})
				m.sfx.play_enemy_bark(arch, "alert", ew)
				if _alert_stinger_cd <= 0.0:
					m.sfx.play_stinger("alert_spotted", -6.0)
					_alert_stinger_cd = 6.0
			m._spawn_popup(ep, "❗ SPOTTED!", Color("#f87171"))
			alert_st = "HOSTILE"

		# Active Windup Telegraph Execution!
		var w_rem: float = float(e.get("windup_timer", 0.0))
		if w_rem > 0.0:
			e["combat_phase"] = "WINDUP"
			w_rem -= sim_dt
			e["windup_timer"] = w_rem
			if w_rem > 0.0 and w_rem <= 0.24 and str(e.get("windup_kind", "")) == "MARKSMAN_SHOT" and not bool(e.get("xbow_lock_played", false)):
				e["xbow_lock_played"] = true
				if m.sfx != null:
					m.sfx.play_cue("crossbow_lock", ew, {"spatial": true, "elev_delta": _elev_delta_from_player(ep)})
			if w_rem <= 0.0:
				_fire_enemy_windup(e)
			continue

		# Post-Attack RECOVERY window (0.45-0.58s, open for Street Fighter whiff-PUNISH! launchers)
		var rec_rem: float = float(e.get("recovery_timer", 0.0))
		if rec_rem > 0.0:
			rec_rem = maxf(0.0, rec_rem - sim_dt)
			e["recovery_timer"] = rec_rem
			if rec_rem <= 0.0:
				e["combat_phase"] = "IDLE"
			else:
				e["combat_phase"] = "RECOVERY"
				e["attack_cd"] = maxf(0.0, float(e.get("attack_cd", 0.0)) - sim_dt)
				e["kite_cd"] = maxf(0.0, float(e.get("kite_cd", 0.0)) - sim_dt)
				if is_instance_valid(e.get("rig3d")):
					var r3_rec: CharacterRig3D = e["rig3d"]
					r3_rec.set_locomotion(Vector2.ZERO, e.get("facing_dir", Vector2.DOWN) as Vector2, 125.0)
				continue
		elif str(e.get("combat_phase", "IDLE")) != "IDLE":
			e["combat_phase"] = "IDLE"

		e["attack_cd"] = maxf(0.0, float(e.get("attack_cd", 0.0)) - sim_dt)
		e["kite_cd"] = maxf(0.0, float(e.get("kite_cd", 0.0)) - sim_dt)

		# Powder-Bearer drips fresh Oil while sprinting!
		if bool(e.get("volatile_keg", false)) and alert_st == "HOSTILE":
			e["oil_drip_accum"] = float(e.get("oil_drip_accum", 0.0)) + sim_dt
			if float(e["oil_drip_accum"]) >= 1.15:
				e["oil_drip_accum"] = 0.0
				if str(m.surfaces.get(ep, "")) in ["", "OIL"] and not m.chasms.has(ep):
					m.surfaces[ep] = "OIL"
					m.liquid_volume[ep] = maxi(1, int(m.liquid_volume.get(ep, 0)) + 1)
					m._set_surface(ep, "OIL")

		# State movement
		var move_spd: float = 96.0
		if arch in ["SHIELD_WARDEN", "FOUNDRY_BRUTE"]:
			move_spd = 72.0
		elif arch == "POWDER_BEARER":
			move_spd = 112.0
		elif arch in ["MARKSMAN", "ARC_ZEALOT"]:
			move_spd = 78.0
		elif arch == "BOSS":
			move_spd = 68.0
		if alert_st != "HOSTILE":
			move_spd *= 0.56
		elif m.garrison_lockdown:
			move_spd *= 1.14

		var move_dir := Vector2.ZERO
		if alert_st == "UNWARY":
			var ppts: Array = e.get("patrol_pts", [])
			if ppts.size() >= 2:
				var pidx: int = int(e.get("patrol_idx", 0)) % ppts.size()
				var goal_pt: Vector2i = ppts[pidx]
				var goal_w: Vector2 = _entity_ground_center(goal_pt, sz_t)
				var to_g: Vector2 = goal_w - ew
				if to_g.length() < 11.0:
					_step_guard_idle_life(e, ep, ew, fdir, sim_dt)
					e["patrol_wait"] = float(e.get("patrol_wait", 0.0)) - sim_dt
					if float(e["patrol_wait"]) <= 0.0:
						e["patrol_idx"] = (pidx + 1) % ppts.size()
						e["patrol_wait"] = m.rng.randf_range(0.9, 1.8)
						e["idle_activity"] = ""
						e["idle_scan_t"] = 0.0
						e["nav_path"] = []
						e["nav_repath_timer"] = 0.0
				else:
					e["idle_activity"] = ""
					var prev_nav_ver: int = int(e.get("nav_ver", -1))
					move_dir = _steer_enemy_along_path(e, ew, ep, goal_pt, goal_w, true, sim_dt, nav_occ, 0.70, 280)
					# If a bridge collapsed or door sealed off this patrol waypoint, cleanly cycle to the next reachable point (throttled & staggered so marooned guards never spam A*!)
					if not bool(e.get("nav_reached", true)):
						var alt_cd: float = float(e.get("nav_alt_cd", 0.0)) - sim_dt
						if prev_nav_ver != nav_version:
							alt_cd = minf(alt_cd, m.rng.randf_range(0.15, 0.65))
						if alt_cd <= 0.0:
							if _frame_repath_budget > 0:
								_frame_repath_budget -= 1
								var alt_step: int = int(e.get("nav_alt_step", 1))
								if alt_step < 1 or alt_step >= ppts.size():
									alt_step = 1
								var aidx: int = (pidx + alt_step) % ppts.size()
								var ares: Dictionary = find_enemy_path(e, ep, ppts[aidx], nav_occ, 280)
								if bool(ares["reached"]):
									e["patrol_idx"] = aidx
									e["nav_path"] = ares["path"]
									e["nav_idx"] = 0
									e["nav_goal"] = ppts[aidx]
									e["nav_ver"] = nav_version
									e["nav_reached"] = true
									e["nav_alt_cd"] = 0.0
									e["nav_alt_step"] = 1
									e["nav_repath_timer"] = 0.70 + m.rng.randf_range(0.05, 0.25)
									move_dir = _steer_enemy_along_path(e, ew, ep, ppts[aidx], _entity_ground_center(ppts[aidx], sz_t), true, 0.0, nav_occ, 0.70, 280)
								else:
									e["nav_alt_step"] = (alt_step % maxi(1, ppts.size() - 1)) + 1
									e["nav_alt_cd"] = 2.0 + m.rng.randf_range(0.0, 0.45)
									e["nav_repath_timer"] = 2.0 + m.rng.randf_range(0.0, 0.45)
									move_dir = Vector2.ZERO
									e["patrol_wait"] = 1.4
									_step_guard_idle_life(e, ep, ew, fdir, sim_dt)
							else:
								e["nav_alt_cd"] = m.rng.randf_range(0.08, 0.24)
								move_dir = Vector2.ZERO
								_step_guard_idle_life(e, ep, ew, fdir, sim_dt)
						else:
							e["nav_alt_cd"] = alt_cd
							move_dir = Vector2.ZERO
							_step_guard_idle_life(e, ep, ew, fdir, sim_dt)
			else:
				_step_guard_idle_life(e, ep, ew, fdir, sim_dt)
		elif alert_st in ["INVESTIGATING", "ROUTED"]:
			var inv_w: Vector2 = e.get("investigate_pos", ew)
			var inv_t: Vector2i = _world_to_entity_tile(inv_w, sz_t)
			var inv_to: float = float(e.get("investigate_timeout", -999.0))
			if inv_to < -50.0:
				inv_to = 6.5
			inv_to -= sim_dt
			e["investigate_timeout"] = inv_to
			var to_inv: Vector2 = inv_w - ew
			var at_goal: bool = (to_inv.length() <= 16.0)
			if not at_goal and inv_to > 0.0:
				move_dir = _steer_enemy_along_path(e, ew, ep, inv_t, inv_w, true, sim_dt, nav_occ, 0.48, 384)
				if move_dir == Vector2.ZERO:
					# Reached closest accessible overlook (e.g., lure landed across chasm or on solid prop) -> inspect & finish!
					at_goal = true
			if at_goal or inv_to <= 0.0:
				if to_inv.length_squared() > 4.0:
					var look_d: Vector2 = to_inv.normalized()
					e["facing_dir"] = fdir.lerp(look_d, minf(1.0, sim_dt * 8.0)).normalized()
					if is_instance_valid(e.get("rig3d")):
						(e["rig3d"] as CharacterRig3D).face_vector(e["facing_dir"])
				e["investigate_wait"] = float(e.get("investigate_wait", 1.5)) - sim_dt
				if float(e["investigate_wait"]) <= 0.0 or inv_to <= -1.2:
					e["alert"] = "UNWARY"
					e["ai_state"] = "PATROL"
					e["investigate_timeout"] = -999.0
					e["nav_path"] = []
					e["nav_repath_timer"] = 0.0
					m._update_alert_badge(e)
		elif alert_st == "FLEEING":
			var flee_away: Vector2 = (-to_p).normalized() if dist_p > 1.0 else Vector2(1.0, 0.0)
			if float(e.get("kite_cd", 0.0)) <= 0.0 or (e.get("kite_goal", Vector2i(-999, -999)) as Vector2i) == ep:
				e["kite_goal"] = _pick_kite_goal_tile(e, ep, pp, flee_away, nav_occ)
				e["kite_cd"] = 0.65
			var fg: Vector2i = e.get("kite_goal", ep)
			move_dir = _steer_enemy_along_path(e, ew, ep, fg, _entity_ground_center(fg, sz_t), true, sim_dt, nav_occ, 0.38, 384)
		else:
			if _is_overseer_kael(e) and not is_kael_phase2(e) and not bool(e.get("kael_rallied", false)):
				_trigger_kael_garrison_rally(e)
			# HOSTILE: check windup attack triggers first!
			if float(e["attack_cd"]) <= 0.0 and dist_p > 1.0:
				var aim_to_p: Vector2 = to_p.normalized()
				if _is_overseer_kael(e) and absi(m._get_elev(ep) - m._get_elev(eff_pp)) < 2:
					if is_kael_phase2(e):
						var k_idx: int = int(e.get("kael_p2_combo_idx", 0))
						if k_idx % 2 == 0 and dist_p <= 145.0:
							e["kael_p2_combo_idx"] = k_idx + 1
							_begin_enemy_windup(e, "MOLTEN_SLAG_SWEEP", 0.86, aim_to_p, eff_pw)
							continue
						elif dist_p <= 156.0:
							e["kael_p2_combo_idx"] = k_idx + 1
							_begin_enemy_windup(e, "SEISMIC_ANVIL_SLAM", 1.04, aim_to_p, eff_pw)
							continue
					else:
						if dist_p <= (104.0 if sz_t >= 2 else 96.0):
							_begin_enemy_windup(e, "HEAVY_SLAM", 0.92, aim_to_p, eff_pw)
							continue
				if arch == "MARKSMAN" and dist_p <= 7.5 * TILE_SIZE and m.enemy_ai._has_clear_los(ep, eff_pp):
					_begin_enemy_windup(e, "MARKSMAN_SHOT", 0.72, aim_to_p, eff_pw)
					continue
				elif arch == "ARC_ZEALOT" and dist_p <= 6.8 * TILE_SIZE and m.enemy_ai._has_clear_los(ep, eff_pp):
					var z_kind: String = "ZEALOT_PYRE" if (str(m.surfaces.get(eff_pp, "")) == "OIL" or m.air_gases.has(eff_pp)) else "ZEALOT_ARC"
					_begin_enemy_windup(e, z_kind, 0.96, aim_to_p, eff_pw)
					continue
				elif arch == "FOUNDRY_BRUTE" and not (m.living != null and m.living.is_entity_slag_rooted(e)) and dist_p <= 8.5 * TILE_SIZE and dist_p >= 1.5 * TILE_SIZE and m.enemy_ai._has_clear_los(ep, eff_pp) and not _has_chasm_on_segment(ew, eff_pw):
					_begin_enemy_windup(e, "BRUTE_CHARGE", 1.10, aim_to_p, eff_pw)
					continue
				elif arch in ["FOUNDRY_BRUTE", "BOSS"] and dist_p <= (96.0 if sz_t >= 2 else 74.0) and absi(m._get_elev(ep) - m._get_elev(eff_pp)) < 2:
					_begin_enemy_windup(e, "HEAVY_SLAM", 0.92, aim_to_p, eff_pw)
					continue
				elif arch == "SHIELD_WARDEN" and dist_p <= 62.0:
					e["shield_dir"] = Vector2i(signi(int(round(aim_to_p.x))), signi(int(round(aim_to_p.y))))
					_begin_enemy_windup(e, "SHIELD_BASH", 0.70, aim_to_p, eff_pw)
					continue
				elif dist_p <= (72.0 if sz_t >= 2 else 54.0) and absi(m._get_elev(ep) - m._get_elev(eff_pp)) < 2:
					_begin_enemy_windup(e, "MELEE", 0.56, aim_to_p, eff_pw)
					continue

			# Chase / obstacle-aware tactical kite movement via Weighted A*!
			var chase_stop_px: float = 58.0 if sz_t >= 2 else 42.0
			if arch in ["MARKSMAN", "ARC_ZEALOT"] and dist_p < 3.2 * TILE_SIZE:
				var away_v: Vector2 = (-to_p).normalized() if dist_p > 1.0 else Vector2(1.0, 0.0)
				var kg: Vector2i = e.get("kite_goal", Vector2i(-999, -999))
				if float(e.get("kite_cd", 0.0)) <= 0.0 or kg == Vector2i(-999, -999) or kg == ep:
					kg = _pick_kite_goal_tile(e, ep, eff_pp, away_v, nav_occ)
					e["kite_goal"] = kg
					e["kite_cd"] = 0.65
				if kg != ep:
					move_dir = _steer_enemy_along_path(e, ew, ep, kg, _entity_ground_center(kg, sz_t), true, sim_dt, nav_occ, 0.38, 384)
			elif dist_p > chase_stop_px:
				var target_tl: Vector2i = _world_to_entity_tile(eff_pw, sz_t)
				var chase_nodes: int = 512 if dist_p <= 12.0 * TILE_SIZE else 320
				move_dir = _steer_enemy_along_path(e, ew, ep, target_tl, eff_pw, true, sim_dt, nav_occ, 0.35, chase_nodes)
				# If completely marooned on an isolated island, still face the player cleanly instead of pacing!
				if move_dir == Vector2.ZERO and dist_p > 1.0:
					var face_p: Vector2 = to_p.normalized()
					e["facing_dir"] = fdir.lerp(face_p, minf(1.0, sim_dt * 8.0)).normalized()
					if is_instance_valid(e.get("rig3d")):
						(e["rig3d"] as CharacterRig3D).face_vector(e["facing_dir"])

			# Soft enemy-to-enemy separation (suppressed on narrow bridges/chasm edges & when stationary unless deeply overlapping!)
			var near_chasm: bool = false
			for nc in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if m.chasms.has(ep + nc):
					near_chasm = true
					break
			var sep := Vector2.ZERO
			var sep_rad: float = 34.0 if move_dir.length_squared() > 0.01 else 22.0
			for other in m.entities:
				if other == e or other.get("kind") != "MONSTER" or int(other.get("hp", 0)) <= 0:
					continue
				var diff_s: Vector2 = ew - (other.get("wpos", _tile_center(other["pos"])) as Vector2)
				var d_s: float = diff_s.length()
				if d_s > 0.1 and d_s < sep_rad:
					var wt: float = 0.25 if near_chasm else 0.72
					sep += (diff_s / d_s) * ((sep_rad - d_s) / sep_rad) * wt
			if sep.length_squared() > 0.001 and (move_dir.length_squared() > 0.01 or sep.length() > 0.18):
				move_dir = (move_dir + sep).normalized()

		if m.living != null and m.living.is_entity_slag_rooted(e):
			move_dir = Vector2.ZERO
			e["vel"] = Vector2.ZERO
		if move_dir.length_squared() > 0.01:
			var step_v: Vector2 = move_dir * move_spd * sim_dt
			var next_ew: Vector2 = _move_body_with_tile_collision(e, ew, step_v, false)
			var old_tile: Vector2i = ep
			var new_tile: Vector2i = _world_to_entity_tile(next_ew, sz_t)
			# Unwary guards know their own floor's active machinery & pause safely outside live blades/pistons/vents!
			if alert_st == "UNWARY" and not m.is_monster_player_engaged(e) and new_tile != old_tile and m.obstacles_sys != null and m.obstacles_sys.is_tile_active_hazard(new_tile):
				next_ew = ew
				new_tile = old_tile
			var moved_px: float = next_ew.distance_to(ew)
			e["wpos"] = next_ew
			e["pos"] = new_tile

			if new_tile != old_tile:
				if not m.chasms.has(new_tile):
					e["last_solid_tile"] = new_tile
					e["_last_solid_tile"] = new_tile
				if m.wow != null and int(e.get("hp", 0)) > 0:
					m.wow.on_dash_or_step(e, old_tile, new_tile, bool(e.get("charge_active", false)))
				if m.living != null and m.living.is_active_foundry() and int(e.get("hp", 0)) > 0 and str(e.get("platform_id", "")) == "":
					m.living.on_entity_step_tile(e, old_tile, new_tile)

			# Trigger Pressure Plates only for alerted/lured/player-pushed enemies (UNWARY patrols know their own floor's plates!)
			if new_tile != old_tile and m.traps.has(new_tile) and not bool(m.traps[new_tile].get("disarmed", false)):
				if alert_st != "UNWARY" or m.is_monster_player_engaged(e):
					m.arch.check_trap_trigger(new_tile, e)

			# Stuck detection & recovery: repath or advance unreachable waypoint instead of grinding forever!
			if moved_px < move_spd * sim_dt * 0.18:
				var st_t: float = float(e.get("stuck_timer", 0.0)) + sim_dt
				e["stuck_timer"] = st_t
				if st_t >= 0.45:
					e["stuck_timer"] = 0.0
					e["nav_path"] = []
					e["nav_repath_timer"] = 0.0
					if alert_st == "UNWARY":
						var sppts: Array = e.get("patrol_pts", [])
						if sppts.size() >= 2:
							e["patrol_idx"] = (int(e.get("patrol_idx", 0)) + 1) % sppts.size()
					elif alert_st in ["INVESTIGATING", "ROUTED"]:
						e["investigate_timeout"] = -0.05
			else:
				e["stuck_timer"] = maxf(0.0, float(e.get("stuck_timer", 0.0)) - sim_dt * 2.0)

			var speed_px_s: float = moved_px / maxf(sim_dt, 0.0001)
			if arch == "FOUNDRY_BRUTE" and speed_px_s >= 28.0 and m.sfx != null:
				var bs_wt: float = float(e.get("_brute_step_cd", 0.0)) - sim_dt
				if bs_wt <= 0.0:
					e["_brute_step_cd"] = 0.36
					m.sfx.play_at("step_brute", next_ew, -10.5 if alert_st != "HOSTILE" else -8.5)
				else:
					e["_brute_step_cd"] = bs_wt
			var look_vec: Vector2 = (next_ew - ew).normalized() if speed_px_s >= 10.0 else move_dir.normalized()
			var cur_fd: Vector2 = (e.get("facing_dir", look_vec) as Vector2)
			e["facing_dir"] = cur_fd.lerp(look_vec, minf(1.0, sim_dt * 10.0)).normalized()
			if e.has("shield_dir") and alert_st == "HOSTILE":
				e["shield_dir"] = Vector2i(signi(int(round(look_vec.x))), signi(int(round(look_vec.y))))
			if is_instance_valid(e.get("rig3d")):
				var r3: CharacterRig3D = e["rig3d"]
				var actual_v: Vector2 = (next_ew - ew) / maxf(sim_dt, 0.0001)
				r3.face_vector(look_vec)
				# Continuous speed-matched gait: patrolling guards calmly walk (Walking_A), charging foes sprint (Running_A)!
				r3.set_locomotion(actual_v, look_vec, 125.0)
				if speed_px_s >= 10.0:
					r3.walk_timer = 0.22
			_sync_entity_visual(e, sim_dt)
		else:
			if is_instance_valid(e.get("rig3d")):
				var r3_idle: CharacterRig3D = e["rig3d"]
				var fd_i: Vector2 = e.get("facing_dir", Vector2.DOWN) as Vector2
				r3_idle.set_locomotion(Vector2.ZERO, fd_i, 125.0)

func _pick_guard_idle_focus(e: Dictionary, ep: Vector2i, ew: Vector2) -> Dictionary:
	# Contextual workplace life for UNWARY guards pausing between patrol legs:
	# 1) Lit Brazier within 1.9 tiles -> turn to warm hands (WARM_HANDS)
	# 2) Unruptured Wall Grate / Oil Pipe or Chandelier Winch within 1.9 tiles -> inspect mechanism (INSPECT)
	# 3) Abyssal Chasm Overlook within 2.2 tiles -> face outward & sweep vision cone ±34° (LOOKOUT)
	# 4) Default -> smooth Hitman sentry scan ±28° around patrol heading (SCAN)
	var reach_px: float = 1.95 * TILE_SIZE
	var best_braz_d: float = reach_px
	var best_braz_dir := Vector2.ZERO
	for pr in m.entities:
		if int(pr.get("hp", 0)) <= 0 or str(pr.get("prop_kind", "")) != "BRAZIER":
			continue
		var bw: Vector2 = pr.get("wpos", _tile_center(pr["pos"]))
		var d: float = ew.distance_to(bw)
		if d > 4.0 and d <= best_braz_d and m.enemy_ai._has_clear_los(ep, pr["pos"]):
			best_braz_d = d
			best_braz_dir = (bw - ew).normalized()
	if best_braz_dir != Vector2.ZERO:
		return {"activity": "WARM_HANDS", "base_dir": best_braz_dir, "sweep_deg": 7.0, "sweep_spd": 1.6}

	var best_mech_d: float = reach_px
	var best_mech_dir := Vector2.ZERO
	for wp in m.wall_hazards.keys():
		if bool(m.wall_hazards[wp].get("ruptured", false)):
			continue
		var ww: Vector2 = _tile_center(wp)
		var d: float = ew.distance_to(ww)
		var front_wp: Vector2i = (wp as Vector2i) + (m.wall_hazards[wp].get("flow_dir", Vector2i(0, 1)) as Vector2i)
		if d > 4.0 and d <= best_mech_d and m.enemy_ai._has_clear_los(ep, front_wp):
			best_mech_d = d
			best_mech_dir = (ww - ew).normalized()
	for ch in m.chandeliers:
		if bool(ch.get("dropped", false)):
			continue
		var wcw: Vector2 = _tile_center(ch["winch_pos"])
		var d: float = ew.distance_to(wcw)
		if d > 4.0 and d <= best_mech_d and m.enemy_ai._has_clear_los(ep, ch["winch_pos"]):
			best_mech_d = d
			best_mech_dir = (wcw - ew).normalized()
	if best_mech_dir != Vector2.ZERO:
		return {"activity": "INSPECT", "base_dir": best_mech_dir, "sweep_deg": 11.0, "sweep_spd": 1.75}

	var chasm_sum := Vector2.ZERO
	var chasm_cnt: int = 0
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if dx == 0 and dy == 0:
				continue
			var cp := ep + Vector2i(dx, dy)
			if m.chasms.has(cp) and m.enemy_ai._has_clear_los(ep, cp):
				var v := Vector2(float(dx), float(dy))
				chasm_sum += v / maxf(1.0, v.length())
				chasm_cnt += 1
	if chasm_cnt > 0 and chasm_sum.length_squared() > 0.01:
		return {"activity": "LOOKOUT", "base_dir": chasm_sum.normalized(), "sweep_deg": 34.0, "sweep_spd": 1.35}

	var base_fd: Vector2 = e.get("idle_base_dir", Vector2.ZERO)
	if base_fd.length_squared() < 0.01:
		base_fd = (e.get("facing_dir", Vector2(-1.0, 0.0)) as Vector2).normalized()
		if base_fd.length_squared() < 0.01:
			base_fd = Vector2(-1.0, 0.0)
	return {"activity": "SCAN", "base_dir": base_fd, "sweep_deg": 28.0, "sweep_spd": 1.45}

func _step_guard_idle_life(e: Dictionary, ep: Vector2i, ew: Vector2, cur_fdir: Vector2, sim_dt: float) -> void:
	var prev_act: String = str(e.get("idle_activity", ""))
	if prev_act == "":
		e["idle_base_dir"] = cur_fdir.normalized() if cur_fdir.length_squared() > 0.01 else Vector2(-1.0, 0.0)
		e["idle_scan_t"] = 0.0
	var focus: Dictionary = _pick_guard_idle_focus(e, ep, ew)
	e["idle_activity"] = str(focus["activity"])
	var scan_t: float = float(e.get("idle_scan_t", 0.0)) + sim_dt
	e["idle_scan_t"] = scan_t
	var base_dir: Vector2 = (focus["base_dir"] as Vector2).normalized()
	var sweep_rad: float = deg_to_rad(float(focus["sweep_deg"]))
	var sweep_spd: float = float(focus["sweep_spd"])
	var target_dir: Vector2 = base_dir.rotated(sin(scan_t * sweep_spd) * sweep_rad).normalized()
	var new_fdir: Vector2 = cur_fdir.lerp(target_dir, minf(1.0, sim_dt * 6.5)).normalized()
	e["facing_dir"] = new_fdir
	if is_instance_valid(e.get("rig3d")):
		(e["rig3d"] as CharacterRig3D).face_vector(new_fdir)

func _begin_enemy_windup(e: Dictionary, wkind: String, dur: float, wdir: Vector2, wtgt: Vector2) -> void:
	e["windup_kind"] = wkind
	e["windup_timer"] = dur
	e["windup_total"] = dur
	e["windup_dir"] = wdir.normalized()
	e["facing_dir"] = wdir.normalized()
	e["windup_target"] = wtgt
	e["combat_phase"] = "WINDUP"
	e["recovery_timer"] = 0.0
	if is_instance_valid(e.get("rig3d")):
		var r3_w: CharacterRig3D = e["rig3d"]
		r3_w.face_vector(wdir)
		r3_w.play_windup(wkind, dur, wdir)
	var ew_u: Vector2 = e.get("wpos", _tile_center(e["pos"]))
	e["xbow_lock_played"] = false
	if m.sfx != null:
		var ed_u: int = _elev_delta_from_player(e["pos"])
		if wkind == "MARKSMAN_SHOT":
			m.sfx.play_cue("crossbow_draw", ew_u, {"spatial": true, "elev_delta": ed_u})
		elif wkind == "BRUTE_CHARGE":
			m.sfx.play_cue("brute_horn", ew_u, {"spatial": true, "elev_delta": ed_u})
			m.sfx.play_enemy_bark("BRUTE", "charge", ew_u)
		elif wkind in ["HEAVY_SLAM", "SEISMIC_ANVIL_SLAM"]:
			m.sfx.play_cue("brute_horn", ew_u, {"spatial": true, "pitch_mult": 0.80, "elev_delta": ed_u})
			m.sfx.play_cue("melee_windup", ew_u, {"spatial": true, "pitch_mult": 0.75, "elev_delta": ed_u})
		elif wkind == "MOLTEN_SLAG_SWEEP":
			m.sfx.play_cue("melee_windup", ew_u, {"spatial": true, "pitch_mult": 0.82, "elev_delta": ed_u})
			m.sfx.play_at("fire", ew_u, -7.5)
		elif wkind in ["ZEALOT_ARC", "ZEALOT_PYRE"]:
			m.sfx.play_cue("mage_charge", ew_u, {"spatial": true, "pitch_mult": 0.96, "elev_delta": ed_u})
		elif wkind == "SHIELD_BASH":
			m.sfx.play_cue("shield_raise", ew_u, {"spatial": true, "elev_delta": ed_u})
		elif wkind == "MELEE":
			m.sfx.play_cue("melee_windup", ew_u, {"spatial": true, "elev_delta": ed_u})

func _fire_enemy_windup(e: Dictionary) -> void:
	var wkind: String = str(e.get("windup_kind", ""))
	var wdir: Vector2 = e.get("windup_dir", Vector2.LEFT)
	var ew: Vector2 = e.get("wpos", _tile_center(e["pos"]))
	var ep: Vector2i = e["pos"]
	var pw: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
	var dir_i := Vector2i(signi(int(round(wdir.x))), signi(int(round(wdir.y))))
	e["windup_kind"] = ""
	e["windup_timer"] = 0.0

	if is_instance_valid(e.get("rig3d")):
		var r3_f: CharacterRig3D = e["rig3d"]
		r3_f.stop_windup()
		if wkind == "MARKSMAN_SHOT":
			r3_f.play_ranged_shot(dir_i)
		elif wkind in ["ZEALOT_ARC", "ZEALOT_PYRE"]:
			r3_f.play_cast()
		else:
			r3_f.play_attack(dir_i)

	var hit_player_now: bool = false
	var ed_f: int = _elev_delta_from_player(ep)
	match wkind:
		"MARKSMAN_SHOT":
			e["attack_cd"] = 1.65
			if m.sfx != null:
				m.sfx.play_cue("crossbow_shot", ew, {"spatial": true, "elev_delta": ed_f})
			spawn_projectile(ew + wdir * 16.0, wdir, 410.0, "BOLT", "MONSTER", 5 if m.depth == 1 else 7, str(e.get("id", "")))
		"ZEALOT_ARC":
			e["attack_cd"] = 2.05
			if m.sfx != null:
				m.sfx.play_cue("prism", ew, {"spatial": true, "elev_delta": ed_f})
			spawn_projectile(ew + wdir * 16.0, wdir, 340.0, "LIGHTNING_ORB", "MONSTER", 5 if m.depth == 1 else 7, str(e.get("id", "")))
		"ZEALOT_PYRE":
			e["attack_cd"] = 2.15
			if m.sfx != null:
				m.sfx.play_cue("fire", ew, {"spatial": true, "gain_db": -2.0, "elev_delta": ed_f})
			spawn_projectile(ew + wdir * 16.0, wdir, 320.0, "PYRE_ORB", "MONSTER", 5 if m.depth == 1 else 7, str(e.get("id", "")))
		"BRUTE_CHARGE":
			var cdir_b: Vector2 = wdir.normalized() if wdir.length_squared() > 0.001 else Vector2.RIGHT
			e["charge_active"] = true
			e["charge_dir"] = cdir_b
			e["charge_speed"] = 600.0
			e["charge_timer"] = 0.72
			e["charge_hit_player"] = false
			e["attack_cd"] = 2.60
			e["kinetic_force"] = 6
			m.sfx.play_at("roll", ew, -6.5, 0.85)
			m._spawn_popup(ep, "🐂 BULL CHARGE!", Color("#fb923c"))
			if m.has_method("record_chain_event"):
				m.record_chain_event("ENEMY_CHARGE_COMMIT", {"entity": e, "wkind": "BRUTE_CHARGE", "pos": ep, "dir": cdir_b})
			apply_impulse(e, cdir_b * 600.0, 6)
		"HEAVY_SLAM":
			if m.has_method("record_chain_event"):
				m.record_chain_event("ENEMY_CHARGE_COMMIT", {"entity": e, "wkind": "HEAVY_SLAM", "pos": ep, "dir": wdir})
			e["_has_swung"] = true
			e["attack_cd"] = 2.15
			var slam_r: float = 116.0 if int(e.get("size_tiles", 1)) >= 2 else 96.0
			m._spawn_shockwave(ep, slam_r, Color("#ef4444"), 0.022)
			m.shake_strength = maxf(m.shake_strength, 6.0)
			if _is_iron_deck_surface_at(ew) or _is_iron_deck_surface_at(ew + wdir.normalized() * 36.0):
				_spawn_maul_scrape_sparks_trace(ew, ew + wdir.normalized() * 44.0, 12)
			if m.sfx != null:
				m.sfx.play_at("boom", ew, -5.5, 0.82)
			var p_hz_sl: float = float(m.player_ent.get("height_z", 0.0))
			if ew.distance_to(pw) <= slam_r and absi(m._get_elev(ep) - m._get_elev(m.player_ent["pos"])) <= 1 and p_hz_sl <= 0.50:
				var hg_sl: Dictionary = get_high_ground_modifiers(m._get_elev(ep), m._get_elev(m.player_ent["pos"]))
				var pf_sl: Dictionary = get_footing_modifiers(m.player_ent)
				var sl_base: float = 9.0 if m.depth == 1 else 12.0
				var sl_dmg: int = maxi(1, int(round(sl_base * float(hg_sl["dmg_mult"]) * float(pf_sl["dmg_taken_mult"]))))
				var sl_dir: Vector2 = (pw - ew).normalized() if ew.distance_squared_to(pw) > 4.0 else wdir
				var sl_res: String = _resolve_player_incoming_hit(e, sl_dmg, "HEAVY_SLAM", sl_dir, Color("#ef4444"), "💥 HEAVY SLAM -%d!", 360.0 * float(hg_sl["kb_mult"]) * float(pf_sl["kb_taken_mult"]), false, false, {})
				hit_player_now = (sl_res in ["HIT", "GUARD_BROKEN", "GUARDED"])
				if sl_res == "HIT":
					_trigger_rig_impact_recoil(m.player_ent.get("rig3d"), sl_dir, 1.10)
		"MOLTEN_SLAG_SWEEP":
			hit_player_now = _execute_kael_molten_slag_sweep(e, wdir)
		"SEISMIC_ANVIL_SLAM":
			hit_player_now = _execute_kael_seismic_anvil_slam(e, wdir)
		"SHIELD_BASH":
			if m.has_method("record_chain_event"):
				m.record_chain_event("ENEMY_CHARGE_COMMIT", {"entity": e, "wkind": "SHIELD_BASH", "pos": ep, "dir": wdir})
			e["_has_swung"] = true
			e["attack_cd"] = 1.45
			m.sfx.play_at("shield_block", ew, -6.5)
			if ew.distance_to(pw) <= 68.0 and (pw - ew).normalized().dot(wdir) >= 0.2:
				var hg_sb: Dictionary = get_high_ground_modifiers(m._get_elev(ep), m._get_elev(m.player_ent["pos"]))
				var pf_sb: Dictionary = get_footing_modifiers(m.player_ent)
				var sb_base: float = 5.0 if m.depth == 1 else 6.0
				var sb_dmg: int = maxi(1, int(round(sb_base * float(hg_sb["dmg_mult"]) * float(pf_sb["dmg_taken_mult"]))))
				if int(hg_sb["tiers"]) >= 1:
					m._spawn_popup(m.player_ent["pos"], str(hg_sb["label"]), Color("#fde047"))
				if float(pf_sb["dmg_taken_mult"]) > 1.01:
					m._spawn_popup(m.player_ent["pos"], "NO TRACTION!" if str(pf_sb["surf"]) == "ICE" else "OFF-BALANCE!", pf_sb["hud_col"])
				var sb_res: String = _resolve_player_incoming_hit(e, sb_dmg, "SHIELD_BASH", wdir, Color("#f43f5e"), "🛡 BASH -%d!", 320.0 * float(hg_sb["kb_mult"]) * float(pf_sb["kb_taken_mult"]), false, false, {})
				hit_player_now = (sb_res in ["HIT", "GUARD_BROKEN", "GUARDED"])
		"MELEE":
			e["_has_swung"] = true
			e["attack_cd"] = 1.25
			m.sfx.play_at("slash", ew, -8.0)
			_spawn_cleave_arc_fx(ew + Vector2(0.0, float(e.get("visual_elev_y", 0.0))), wdir, Color("#fbbf24"), 0.85)
			if ew.distance_to(pw) <= 62.0 and (pw - ew).normalized().dot(wdir) >= 0.15:
				var hg_em: Dictionary = get_high_ground_modifiers(m._get_elev(ep), m._get_elev(m.player_ent["pos"]))
				var pf_em: Dictionary = get_footing_modifiers(m.player_ent)
				var mdmg_base: int = mini(6, int(e.get("atk", 4)) + 1) if m.depth == 1 else (int(e.get("atk", 5)) + 2)
				var mdmg_scale: float = float(hg_em["dmg_mult"]) * float(pf_em["dmg_taken_mult"])
				var mdmg: int = maxi(1, int(round(float(mdmg_base) * mdmg_scale))) if absf(mdmg_scale - 1.0) > 0.001 else mdmg_base
				if int(hg_em["tiers"]) >= 1:
					m._spawn_popup(m.player_ent["pos"], str(hg_em["label"]), Color("#fde047"))
				if float(pf_em["dmg_taken_mult"]) > 1.01:
					m._spawn_popup(m.player_ent["pos"], "NO TRACTION!" if str(pf_em["surf"]) == "ICE" else "OFF-BALANCE!", pf_em["hud_col"])
				var em_res: String = _resolve_player_incoming_hit(e, mdmg, "MELEE", wdir, Color("#f87171"), "⚔ -%d!", 150.0 * float(hg_em["kb_mult"]) * float(pf_em["kb_taken_mult"]), false, false, {})
				hit_player_now = (em_res in ["HIT", "GUARDED"])
	# Transition into Street Fighter RECOVERY phase (or ACTIVE locomotive phase for BRUTE_CHARGE!)
	if wkind == "BRUTE_CHARGE":
		e["combat_phase"] = "ACTIVE"
		e["recovery_timer"] = 0.0
	else:
		var rec_dur: float = 0.46
		if wkind in ["MELEE", "SHIELD_BASH", "HEAVY_SLAM", "MOLTEN_SLAG_SWEEP", "SEISMIC_ANVIL_SLAM"]:
			rec_dur = 0.45 if hit_player_now else (0.76 if wkind in ["HEAVY_SLAM", "SEISMIC_ANVIL_SLAM"] else (0.64 if wkind == "MOLTEN_SLAG_SWEEP" else 0.56))
		e["combat_phase"] = "RECOVERY"
		e["recovery_timer"] = rec_dur

func _trigger_kael_garrison_rally(kael: Dictionary) -> void:
	if m == null or kael.is_empty() or bool(kael.get("kael_rallied", false)):
		return
	kael["kael_rallied"] = true
	var kp: Vector2i = kael.get("pos", Vector2i.ZERO)
	var kw: Vector2 = kael.get("wpos", _tile_center(kp))
	var rallied: int = 0
	for other in m.entities:
		if other == kael or str(other.get("kind", "")) != "MONSTER" or int(other.get("hp", 0)) <= 0:
			continue
		if str(other.get("alert", "UNWARY")) in ["UNWARY", "INVESTIGATING"]:
			var op: Vector2i = other.get("pos", Vector2i.ZERO)
			if Vector2(op - kp).length() <= 10.0:
				other["alert"] = "HOSTILE"
				other["ai_state"] = "CHASE"
				other["idle_activity"] = ""
				m._update_alert_badge(other)
				rallied += 1
	m._spawn_popup(kp, "📣 GARRISON RALLY!", Color("#fb923c"))
	if m.sfx != null:
		m.sfx.play_cue("brute_horn", kw, {"spatial": true, "pitch_mult": 0.92, "elev_delta": _elev_delta_from_player(kp)})

func _execute_kael_molten_slag_sweep(e: Dictionary, wdir: Vector2) -> bool:
	var ew: Vector2 = e.get("wpos", _tile_center(e["pos"]))
	var ep: Vector2i = e["pos"]
	var pw: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
	var aim_n: Vector2 = wdir.normalized() if wdir.length_squared() > 0.001 else Vector2.RIGHT
	e["_has_swung"] = true
	e["attack_cd"] = 1.95
	if m.has_method("record_chain_event"):
		m.record_chain_event("ENEMY_CHARGE_COMMIT", {"entity": e, "wkind": "MOLTEN_SLAG_SWEEP", "pos": ep, "dir": aim_n})
	if m.has_method("play_entity_foundry_action"):
		m.call("play_entity_foundry_action", e, "Kael_Heavy_Slam_Impact", 0.08)
	_spawn_cleave_arc_fx(ew + Vector2(0.0, float(e.get("visual_elev_y", 0.0))), aim_n, Color("#fb923c"), 1.85)
	var cvfx: Variant = _get_combat_vfx_3d()
	if cvfx != null and cvfx.has_method("spawn_molten_slag_sweep_3d"):
		cvfx.call("spawn_molten_slag_sweep_3d", ew, aim_n, 140.0)
	elif m.diorama_3d != null and m.diorama_3d.has_method("stamp_history_scorch"):
		for ang_deg in [-50.0, -25.0, 0.0, 25.0, 50.0]:
			m.diorama_3d.call("stamp_history_scorch", ew + aim_n.rotated(deg_to_rad(ang_deg)) * 82.0, 0.90, 0.82, 0.95)
	if m.sfx != null:
		m.sfx.play_at("fire", ew, -4.5, 0.92, true)
		m.sfx.play_at("slash", ew, -5.0, 0.78)
	m.shake_strength = maxf(m.shake_strength, 5.5)
	# Eject molten slag embers that ignite OIL tiles in the wide sweeping arc!
	var ignited_oil: Dictionary = {}
	var arc_r_tiles: int = 3
	for dy in range(-arc_r_tiles, arc_r_tiles + 1):
		for dx in range(-arc_r_tiles, arc_r_tiles + 1):
			var tp := ep + Vector2i(dx, dy)
			if tp.x <= 0 or tp.y <= 0 or tp.x >= m.map_w - 1 or tp.y >= m.map_h - 1:
				continue
			if m.walls.has(tp) or m.chasms.has(tp):
				continue
			var tw: Vector2 = _tile_center(tp)
			var to_t: Vector2 = tw - ew
			var d_t: float = to_t.length()
			if d_t > 144.0:
				continue
			if d_t > 28.0 and to_t.normalized().dot(aim_n) < 0.34:
				continue
			if not _has_world_los(ew, tw):
				continue
			if m.diorama_3d != null and m.diorama_3d.has_method("stamp_history_scorch"):
				m.diorama_3d.call("stamp_history_scorch", tw, 0.78, 0.75, 0.90)
			if m.air_gases.has(tp):
				m._detonate_explosive_gas(tp, 12)
			var sf_t: String = str(m.surfaces.get(tp, ""))
			if (sf_t == "OIL" or m.oil_slick.has(tp) or m.oil_film.has(tp)) and not ignited_oil.has(tp):
				ignited_oil[tp] = true
				if m.elemental != null and m.elemental.has_method("ignite_connected_oil"):
					m.elemental.ignite_connected_oil(tp, 12)
				else:
					m._ignite_connected_oil(tp, 12)
	# Damage player if caught in the molten slag sweep arc
	var to_p: Vector2 = pw - ew
	var dist_p: float = to_p.length()
	var p_hz: float = float(m.player_ent.get("height_z", 0.0))
	if dist_p <= 140.0 and (dist_p <= 36.0 or to_p.normalized().dot(aim_n) >= 0.34) and absi(m._get_elev(ep) - m._get_elev(m.player_ent["pos"])) <= 1 and p_hz <= 0.48:
		var hg: Dictionary = get_high_ground_modifiers(m._get_elev(ep), m._get_elev(m.player_ent["pos"]))
		var pf: Dictionary = get_footing_modifiers(m.player_ent)
		var base_d: float = 8.0 if m.depth == 1 else 10.0
		var dmg: int = maxi(1, int(round(base_d * float(hg["dmg_mult"]) * float(pf["dmg_taken_mult"]))))
		var hit_d: Vector2 = to_p.normalized() if dist_p > 4.0 else aim_n
		var res: String = _resolve_player_incoming_hit(e, dmg, "MOLTEN_SLAG_SWEEP", hit_d, Color("#fb923c"), "🔥 MOLTEN SLAG SWEEP -%d!", 310.0 * float(hg["kb_mult"]) * float(pf["kb_taken_mult"]), true, false, {})
		if res == "HIT":
			_trigger_rig_impact_recoil(m.player_ent.get("rig3d"), hit_d, 1.15)
		return res in ["HIT", "GUARD_BROKEN", "GUARDED"]
	return false

func _execute_kael_seismic_anvil_slam(e: Dictionary, wdir: Vector2) -> bool:
	var ew: Vector2 = e.get("wpos", _tile_center(e["pos"]))
	var ep: Vector2i = e["pos"]
	var pw: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
	var aim_n: Vector2 = wdir.normalized() if wdir.length_squared() > 0.001 else Vector2.RIGHT
	var dir_i := Vector2i(signi(int(round(aim_n.x))), signi(int(round(aim_n.y))))
	e["_has_swung"] = true
	e["attack_cd"] = 2.35
	if m.has_method("record_chain_event"):
		m.record_chain_event("ENEMY_CHARGE_COMMIT", {"entity": e, "wkind": "SEISMIC_ANVIL_SLAM", "pos": ep, "dir": aim_n})
	if m.has_method("play_entity_foundry_action"):
		m.call("play_entity_foundry_action", e, "Kael_Heavy_Slam_Impact", 0.08)
	var slam_r: float = 156.0
	var cvfx: Variant = _get_combat_vfx_3d()
	if cvfx != null and cvfx.has_method("spawn_seismic_anvil_slam_3d"):
		cvfx.call("spawn_seismic_anvil_slam_3d", ew, slam_r)
	m._spawn_shockwave(ep, slam_r, Color("#ef4444"), 0.025)
	m._spawn_hit_sparks(ep, Color("#fb923c"), 20)
	m._spawn_popup(ep, "⚒ SEISMIC ANVIL SLAM!", Color("#ef4444"))
	m.shake_strength = maxf(m.shake_strength, 8.2)
	if m.sfx != null:
		m.sfx.play_at("boom", ew, -4.0, 0.76, true)
	# Crack / damage nearby destructible pillars, props, ledges & decor safely!
	for ent_p in m.entities.duplicate():
		if ent_p == e or ent_p == m.player_ent or int(ent_p.get("hp", 0)) <= 0:
			continue
		if ent_p.get("kind") != "PROP":
			continue
		var pw_p: Vector2 = ent_p.get("wpos", _tile_center(ent_p["pos"]))
		if pw_p.distance_to(ew) > slam_r:
			continue
		var pk_p: String = str(ent_p.get("prop_kind", ""))
		var p_out: Vector2 = (pw_p - ew).normalized() if pw_p.distance_squared_to(ew) > 4.0 else aim_n
		var p_dir_i := Vector2i(signi(int(round(p_out.x))), signi(int(round(p_out.y))))
		if p_dir_i == Vector2i.ZERO:
			p_dir_i = Vector2i(0, 1)
		if pk_p == "CRUMBLING_PILLAR" and not bool(ent_p.get("collapsed", false)):
			if m.arch != null and m.arch.has_method("collapse_pillar"):
				m.arch.collapse_pillar(ent_p, p_dir_i)
			else:
				m._collapse_pillar(ent_p, p_dir_i)
		elif pk_p == "OIL_CASK" and not bool(ent_p.get("ruptured", false)):
			m._rupture_oil_cask_at(ent_p, ent_p["pos"], false)
		elif m.destruct != null and not (pk_p in ["FORGE_ANVIL", "SHRINE", "ARC_PYLON"]):
			m.destruct.damage_prop(ent_p, 16, "SEISMIC", p_dir_i)
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			if dx * dx + dy * dy > 6:
				continue
			var tp := ep + Vector2i(dx, dy)
			if tp.x <= 0 or tp.y <= 0 or tp.x >= m.map_w - 1 or tp.y >= m.map_h - 1:
				continue
			if m.arch != null:
				if m.weak_ledges.has(tp):
					m.arch.collapse_weak_ledge(tp)
				if m.wooden_bridges.has(tp):
					m.arch.damage_or_collapse_bridge(tp, "SEISMIC", false, 2)
				if m.walls.has(tp) and str(m.walls.get(tp, "")) == "CRACKED_WALL":
					m.arch.breach_cracked_wall(tp)
			if m.destruct != null:
				m.destruct.damage_clutter_at(tp, 14, "SEISMIC", dir_i)
			if m.diorama_3d != null and m.diorama_3d.has_method("remove_solid_decor_at_tile"):
				if m.wow == null or not m.wow.is_active_foundry():
					m.diorama_3d.call("remove_solid_decor_at_tile", tp)
	if m.wow != null:
		m.wow.on_explosion_or_blast(ep, 2, false, true)
	# Damage player in radial shockwave
	var p_hz_s: float = float(m.player_ent.get("height_z", 0.0))
	if ew.distance_to(pw) <= slam_r and absi(m._get_elev(ep) - m._get_elev(m.player_ent["pos"])) <= 1 and p_hz_s <= 0.55:
		var hg_s: Dictionary = get_high_ground_modifiers(m._get_elev(ep), m._get_elev(m.player_ent["pos"]))
		var pf_s: Dictionary = get_footing_modifiers(m.player_ent)
		var base_s: float = 10.0 if m.depth == 1 else 13.0
		var dmg_s: int = maxi(1, int(round(base_s * float(hg_s["dmg_mult"]) * float(pf_s["dmg_taken_mult"]))))
		var sl_dir: Vector2 = (pw - ew).normalized() if ew.distance_squared_to(pw) > 4.0 else aim_n
		var res_s: String = _resolve_player_incoming_hit(e, dmg_s, "SEISMIC_ANVIL_SLAM", sl_dir, Color("#ef4444"), "⚒ SEISMIC SLAM -%d!", 410.0 * float(hg_s["kb_mult"]) * float(pf_s["kb_taken_mult"]), false, false, {})
		if res_s == "HIT":
			_trigger_rig_impact_recoil(m.player_ent.get("rig3d"), sl_dir, 1.30)
		return res_s in ["HIT", "GUARD_BROKEN", "GUARDED"]
	return false

# ------------------------------------------------------------------------------
# Real-Time World Chemistry Heartbeat (Conserved Fluids, Racing Fire, Gas, Burn)
# ------------------------------------------------------------------------------

func _step_world_chemistry(sim_dt: float) -> void:
	if sim_dt <= 0.0:
		return
	# Deliberate, watchable real-time fluid flow: Water steps every 0.85s; viscous Oil steps every 2nd tick (~1.70s = half speed!)
	var suppress_idle_chem: bool = (not m.player_acted_on_floor)
	if m.aqueduct_flowing:
		aqueduct_flow_accum += sim_dt
		if aqueduct_flow_accum >= 1.65:
			aqueduct_flow_accum -= 1.65
			if m.elemental != null and m.elemental.has_method("step_continuous_aqueduct_sources"):
				m.elemental.step_continuous_aqueduct_sources()
	if _pending_fluid_micro_wake and _fluid_micro_wake_cd <= 0.0:
		var wake_orig: Vector2i = _pending_fluid_micro_origin
		_pending_fluid_micro_wake = false
		_pending_fluid_micro_origin = Vector2i(-1, -1)
		_fluid_micro_wake_cd = 0.06
		fluid_accum = 0.0
		m.turn_num += 1
		if suppress_idle_chem: m.begin_env_autonomous()
		m._simulate_gravity_liquids()
		if suppress_idle_chem: m.end_env_autonomous()
		if m.has_method("record_chain_event"):
			m.record_chain_event("FLUID_SPREAD", {"pos": wake_orig, "micro_wake": true})
	fluid_accum += sim_dt
	if fluid_accum >= 0.85:
		fluid_accum -= 0.85
		m.turn_num += 1
		if suppress_idle_chem: m.begin_env_autonomous()
		m._simulate_gravity_liquids()
		if suppress_idle_chem: m.end_env_autonomous()
		for pp_k in m.pressure_plate_cooldowns.keys().duplicate():
			var pr: int = int(m.pressure_plate_cooldowns[pp_k]) - 1
			if pr <= 0:
				m.pressure_plate_cooldowns.erase(pp_k)
			else:
				m.pressure_plate_cooldowns[pp_k] = pr

	# Snappy fire propagation, burning oil-on-water wavefronts, bridge burns & barrel fuses
	fire_accum += sim_dt
	if fire_accum >= 0.48:
		fire_accum -= 0.48
		if suppress_idle_chem: m.begin_env_autonomous()
		m._simulate_flammability_spread()
		if suppress_idle_chem: m.end_env_autonomous()

	hazard_accum += sim_dt
	# Continuous Live Electrified Water Hazard (every frame so stepping into sizzling blue water IMMEDIATELY zaps!)
	if not m.electrified_water_timers.is_empty():
		for ewp in m.electrified_water_timers.keys().duplicate():
			var ew_rem: float = float(m.electrified_water_timers[ewp]) - sim_dt
			if ew_rem <= 0.0 or not m.is_tile_conductive_surface(ewp):
				m.electrified_water_timers.erase(ewp)
			else:
				m.electrified_water_timers[ewp] = ew_rem
	for ent_ec in m.entities:
		var ec_v: float = float(ent_ec.get("elec_water_cd", 0.0))
		if ec_v > 0.0:
			ent_ec["elec_water_cd"] = maxf(0.0, ec_v - sim_dt)
	if not m.electrified_water_timers.is_empty():
		# 1) Player grounded in actively electrified water (honest Jump clearance!)
		if not m.player_ent.is_empty() and int(m.player_ent.get("hp", 0)) > 0 and float(m.player_ent.get("elec_water_cd", 0.0)) <= 0.0:
			var p_pos_e: Vector2i = m.player_ent["pos"]
			var p_wpos_e: Vector2 = m.player_ent.get("wpos", _tile_center(p_pos_e))
			var p_wtile_e := Vector2i(int(floor(p_wpos_e.x / TILE_SIZE)), int(floor(p_wpos_e.y / TILE_SIZE)))
			if (m.is_tile_electrified_water(p_pos_e) or m.is_tile_electrified_water(p_wtile_e)) and str(m.player_ent.get("platform_id", "")) == "" and not is_player_invulnerable() and not is_player_clearing_floor():
				m.player_ent["elec_water_cd"] = 0.65
				m._play_electrocute_fx(m.player_ent, 1)
				var p_on_metal_e: bool = (m.is_foundry_metal_plate_at(p_pos_e) or m.is_foundry_metal_plate_at(p_wtile_e)) and str(m.surfaces.get(p_pos_e, "")) != "WET"
				_damage_player_rt(4 if m.depth == 1 else 5, Color("#38bdf8"), "⚡ ELECTRIFIED METAL -%d!" if p_on_metal_e else "⚡ ELECTRIFIED WATER -%d!", false)
				m._log("⚡ Shocked by electrified iron decking!" if p_on_metal_e else "⚡ Shocked by electrified water!")
		# 2) Living Monsters walking into live electrified water
		for m_ec in m.entities.duplicate():
			if str(m_ec.get("kind", "")) != "MONSTER" or int(m_ec.get("hp", 0)) <= 0:
				continue
			if float(m_ec.get("elec_water_cd", 0.0)) > 0.0 or float(m_ec.get("height_z", 0.0)) > 0.14 or str(m_ec.get("platform_id", "")) != "":
				continue
			var mp_e: Vector2i = m_ec["pos"]
			var mw_e: Vector2 = m_ec.get("wpos", _tile_center(mp_e))
			var mwt_e := Vector2i(int(floor(mw_e.x / TILE_SIZE)), int(floor(mw_e.y / TILE_SIZE)))
			if m.is_tile_electrified_water(mp_e) or m.is_tile_electrified_water(mwt_e):
				m_ec["elec_water_cd"] = 0.72
				var p_eng_e: bool = m.is_monster_player_engaged(m_ec) or m.player_altered_tiles.has(mp_e) or m.player_altered_tiles.has(mwt_e)
				var is_met_e: bool = bool(m_ec.get("metal_conductor", false))
				var on_mp_e: bool = (m.is_foundry_metal_plate_at(mp_e) or m.is_foundry_metal_plate_at(mwt_e)) and str(m.surfaces.get(mp_e, "")) != "WET"
				var e_shock_dmg: int = 5 + (3 if is_met_e else 0) + (4 if m._has_relic("RELIC_TESLA_COIL") else 0)
				if not p_eng_e: m.begin_env_autonomous()
				m._play_electrocute_fx(m_ec, 1)
				var m_tick_lbl: String = "⚡ METAL ARC -%d" if is_met_e else ("⚡ METAL CONDUCTION -%d" if on_mp_e else "⚡ ELECTRIFIED -%d")
				m._damage_entity(m_ec, e_shock_dmg, Color("#38bdf8"), m_tick_lbl % e_shock_dmg)
				if not p_eng_e: m.end_env_autonomous()
	# Tick down temporary 8s Ch. V Molten Ladle splash pools so cooled splashes expire cleanly (permanent Casting Beds & Colossus Molds stay!)
	if not m.ladle_molten_timers.is_empty():
		for ltp in m.ladle_molten_timers.keys().duplicate():
			var l_rem: float = float(m.ladle_molten_timers[ltp]) - sim_dt
			if l_rem <= 0.0:
				m.ladle_molten_timers.erase(ltp)
				if not m.is_permanent_casting_bed(ltp):
					m.hot_casting_beds.erase(ltp)
					m.quenched_casting_beds.erase(ltp)
			else:
				m.ladle_molten_timers[ltp] = l_rem
	# Continuous Live Molten Casting Bed Hazard (honest Space Jump clearance; 0 damage once quenched!)
	for ent_cb in m.entities:
		var cb_v: float = float(ent_cb.get("cast_bed_cd", 0.0))
		if cb_v > 0.0:
			ent_cb["cast_bed_cd"] = maxf(0.0, cb_v - sim_dt)
	if not m.player_ent.is_empty() and not m.entities.has(m.player_ent):
		var pcb_v: float = float(m.player_ent.get("cast_bed_cd", 0.0))
		if pcb_v > 0.0:
			m.player_ent["cast_bed_cd"] = maxf(0.0, pcb_v - sim_dt)
	if not m.hot_casting_beds.is_empty():
		# 1) Player grounded on an unquenched hot Casting Bed (cleared physically while Space-jumping!)
		if not m.player_ent.is_empty() and int(m.player_ent.get("hp", 0)) > 0 and float(m.player_ent.get("cast_bed_cd", 0.0)) <= 0.0:
			var p_pos_cb: Vector2i = m.player_ent["pos"]
			var p_wpos_cb: Vector2 = m.player_ent.get("wpos", _tile_center(p_pos_cb))
			var p_wtile_cb := Vector2i(int(floor(p_wpos_cb.x / TILE_SIZE)), int(floor(p_wpos_cb.y / TILE_SIZE)))
			if (m.is_tile_hot_casting_bed(p_pos_cb) or m.is_tile_hot_casting_bed(p_wtile_cb)) and str(m.player_ent.get("platform_id", "")) == "" and not is_player_invulnerable() and not is_player_clearing_floor():
				m.player_ent["cast_bed_cd"] = 0.65
				m._play_fire_engulf_fx(m.player_ent, 1)
				_damage_player_rt(4, Color("#fb923c"), "MOLTEN CASTING BED -%d!", true)
				m._log("🔥 Scorched by a glowing molten Casting Bed — jump over or quench with Water!")
		# 2) Living Monsters grounded on an unquenched hot Casting Bed
		for m_cb in m.entities.duplicate():
			if str(m_cb.get("kind", "")) != "MONSTER" or int(m_cb.get("hp", 0)) <= 0:
				continue
			if float(m_cb.get("cast_bed_cd", 0.0)) > 0.0 or float(m_cb.get("height_z", 0.0)) > 0.14 or str(m_cb.get("platform_id", "")) != "":
				continue
			var mp_cb: Vector2i = m_cb["pos"]
			var mw_cb: Vector2 = m_cb.get("wpos", _tile_center(mp_cb))
			var mwt_cb := Vector2i(int(floor(mw_cb.x / TILE_SIZE)), int(floor(mw_cb.y / TILE_SIZE)))
			if m.is_tile_hot_casting_bed(mp_cb) or m.is_tile_hot_casting_bed(mwt_cb):
				m_cb["cast_bed_cd"] = 0.72
				var p_eng_cb: bool = m.is_monster_player_engaged(m_cb) or m.player_altered_tiles.has(mp_cb) or m.player_altered_tiles.has(mwt_cb)
				if not p_eng_cb: m.begin_env_autonomous()
				m._play_fire_engulf_fx(m_cb, 1)
				m._damage_entity(m_cb, 5, Color("#fb923c"), "SCORCHED -5")
				if not p_eng_cb: m.end_env_autonomous()
	if not m.rime_ice_timers.is_empty():
		for rtp in m.rime_ice_timers.keys().duplicate():
			var rt_rem: float = float(m.rime_ice_timers[rtp]) - sim_dt
			if rt_rem <= 0.0:
				m.rime_ice_timers.erase(rtp)
				if str(m.surfaces.get(rtp, "")) == "ICE":
					m.surfaces.erase(rtp)
					m._set_surface(rtp, "")
					m._refresh_surface_neighbors(rtp)
			else:
				m.rime_ice_timers[rtp] = rt_rem
	if hazard_accum >= 0.85:
		hazard_accum -= 0.85
		m._tick_steam_clouds()
		# Player standing in BURNING fire or burning Oil-on-Water (cleared physically while jumping above floor!)
		var pp: Vector2i = m.player_ent["pos"]
		if (str(m.surfaces.get(pp, "")) == "BURNING" or m.burning_oil_water.has(pp)) and str(m.player_ent.get("platform_id", "")) == "" and not is_player_invulnerable() and not is_player_clearing_floor():
			if int(m.burn_created_turn.get(pp, -999)) < m.turn_num:
				m._play_fire_engulf_fx(m.player_ent, 1)
				_damage_player_rt(3, Color("#fb923c"), "🔥 BURN -%d", true)

	# Combo chain live banner + auto-flush 2.4s after last physics link
	if m.combo.chain_count > 0:
		if m.combo.chain_count != last_combo_count:
			last_combo_count = m.combo.chain_count
			combo_idle_timer = 0.0
			if m.combo.chain_count >= 2 and m.sfx != null:
				m.sfx.play_combo_chime(m.combo.chain_count)
				if not m.player_ent.is_empty():
					_emit_combat_callout_fx(m.player_ent.get("wpos", _tile_center(m.player_ent["pos"])), "CHAIN_LINK", aim_dir, m.combo.chain_count)
				if m.ui != null:
					m.ui.trigger_portrait_expression("APEX" if m.combo.chain_count >= 4 else "COMBO", clampf(0.85 + float(m.combo.chain_count) * 0.1, 0.85, 1.2), 1.0)
			if m.combo.chain_count >= 2 and m._has_passive("CHRONOS_SAVANT"):
				refund_focus(35.0)
				ability_cd_sec.clear()
			if m.chain_status_panel != null and m.chain_status_label != null:
				m.chain_status_label.text = m.combo.get_in_motion_label()
				m.chain_status_panel.visible = true
		else:
			combo_idle_timer += sim_dt
			if combo_idle_timer >= 2.4:
				last_combo_count = 0
				combo_idle_timer = 0.0
				if m.combo.chain_count >= 2:
					refund_focus(25.0)
					shave_cooldowns(1.6)
				m._flush_combo_chain()

# ------------------------------------------------------------------------------
# Live Visual Feedback: Windup Telegraphs, Kick Preview, [E] Prompt & Focus Instinct
# ------------------------------------------------------------------------------

func _clear_telegraphs() -> void:
	for n in telegraph_nodes:
		if is_instance_valid(n):
			n.queue_free()
	telegraph_nodes.clear()

func _rebuild_rt_telegraphs() -> void:
	_clear_telegraphs()
	if m.surface_layer == null or not is_instance_valid(m.surface_layer):
		return
	var hv_on: bool = bool(m.get("high_vis_telegraphs_enabled"))
	var hv_k: float = 1.0 if hv_on else 0.0
	var t_ms: float = sim_time * 1000.0
	for e in m.entities:
		if e.get("kind") != "MONSTER" or int(e.get("hp", 0)) <= 0:
			continue
		var w_rem: float = float(e.get("windup_timer", 0.0))
		if w_rem <= 0.0:
			continue
		var w_tot: float = maxf(0.1, float(e.get("windup_total", 0.7)))
		var pct: float = clampf(1.0 - (w_rem / w_tot), 0.0, 1.0)
		var u_loom: float = pow(pct, 1.85)
		var snap: float = (0.5 + 0.5 * sin(t_ms * 0.06283185)) if pct >= 0.78 else 0.0
		var wkind: String = str(e.get("windup_kind", ""))
		var ew: Vector2 = e.get("wpos", _tile_center(e["pos"]))
		var ey: float = float(e.get("visual_elev_y", 0.0))
		var wdir: Vector2 = e.get("windup_dir", Vector2.LEFT)
		var base_p: Vector2 = ew + Vector2(0.0, ey)

		if wkind == "BRUTE_CHARGE":
			# Wide 8.5-tile Matador Bull-Charge danger corridor ribbon + pulsing rails + animated forward chevrons!
			var max_len_bc: float = 8.5 * float(TILE_SIZE)
			var end_p_bc: Vector2 = ew
			var steps_bc: int = int(max_len_bc / 16.0)
			for s in range(1, steps_bc + 1):
				var test_w_bc: Vector2 = ew + wdir * (float(s) * 16.0)
				var ttp_bc: Vector2i = _world_to_tile(test_w_bc)
				if m.walls.has(ttp_bc) or (m.doors.has(ttp_bc) and not bool(m.doors[ttp_bc].get("open", false))) or (m.obstacles_sys != null and m.obstacles_sys.is_tile_blocked_by_obstacle(ttp_bc)):
					break
				end_p_bc = test_w_bc
			var start_bc: Vector2 = base_p + Vector2(0.0, -4.0)
			var end_bc: Vector2 = end_p_bc + Vector2(0.0, ey - 4.0)
			var perp_bc: Vector2 = Vector2(-wdir.y, wdir.x) * (18.0 + 2.5 * hv_k)
			var lane_poly := Polygon2D.new()
			lane_poly.z_index = 5
			lane_poly.polygon = PackedVector2Array([start_bc - perp_bc, end_bc - perp_bc, end_bc + perp_bc, start_bc + perp_bc])
			lane_poly.color = Color(1.0, minf(0.26 + 0.14 * snap + 0.10 * hv_k, 0.90), 0.08 + 0.08 * hv_k, clampf(0.20 + u_loom * 0.34 + 0.08 * hv_k + 0.08 * snap, 0.0, 0.85))
			if m.add_blend_mat != null:
				lane_poly.material = m.add_blend_mat
			m.surface_layer.add_child(lane_poly)
			telegraph_nodes.append(lane_poly)
			for r_side in [-1.0, 1.0]:
				var rail := Line2D.new()
				rail.z_index = 6
				rail.width = lerpf(2.4, 4.6, u_loom) + 0.9 * hv_k + 0.5 * snap
				rail.default_color = Color("#ef4444")
				rail.points = PackedVector2Array([start_bc + perp_bc * r_side, end_bc + perp_bc * r_side])
				if m.vfx != null and m.vfx.has_method("apply_telegraph_mat"):
					m.vfx.apply_telegraph_mat(rail, Color(0.94, 0.27, 0.27, 0.95), 3.4, pct, 1.0, hv_on)
				elif m.unshaded_mat != null:
					rail.material = m.unshaded_mat
				m.surface_layer.add_child(rail)
				telegraph_nodes.append(rail)
			var lane_len_bc: float = start_bc.distance_to(end_bc)
			if lane_len_bc >= 28.0:
				var anim_u: float = fmod(pct * (1.8 + u_loom * 1.4), 1.0)
				for ci in range(3):
					var cu: float = fmod((float(ci) / 3.0) + anim_u * 0.33, 1.0)
					var c_pos: Vector2 = start_bc.lerp(end_bc, clampf(0.12 + cu * 0.78, 0.08, 0.92))
					var chev := Line2D.new()
					chev.z_index = 7
					chev.width = lerpf(2.4, 4.2, u_loom) + 0.8 * hv_k + 0.6 * snap
					chev.default_color = Color(1.0, minf(0.92 + 0.04 * hv_k, 0.98), minf(0.62 + 0.16 * hv_k + 0.08 * snap, 0.92), clampf(0.64 + u_loom * 0.34 + 0.08 * hv_k, 0.0, 1.0))
					chev.points = PackedVector2Array([
						c_pos - wdir * 10.0 - perp_bc * 0.68,
						c_pos + wdir * 8.0,
						c_pos - wdir * 10.0 + perp_bc * 0.68,
					])
					if m.unshaded_mat != null:
						chev.material = m.unshaded_mat
					m.surface_layer.add_child(chev)
					telegraph_nodes.append(chev)
		elif wkind in ["MARKSMAN_SHOT", "ZEALOT_ARC", "ZEALOT_PYRE"]:
			var max_len: float = 340.0
			var end_p: Vector2 = ew
			var steps_r: int = int(max_len / 16.0)
			for s in range(1, steps_r + 1):
				var test_w: Vector2 = ew + wdir * (float(s) * 16.0)
				var ttp: Vector2i = _world_to_tile(test_w)
				if m.walls.has(ttp) or (m.doors.has(ttp) and not bool(m.doors[ttp].get("open", false))):
					break
				end_p = test_w
			var start_v: Vector2 = base_p + Vector2(0.0, -8.0)
			var end_v: Vector2 = end_p + Vector2(0.0, ey - 8.0)
			var outer_a: float = clampf(0.32 + u_loom * 0.44 + 0.10 * hv_k + 0.08 * snap, 0.0, 0.95)
			var core_a: float = clampf(0.66 + u_loom * 0.32 + 0.08 * hv_k, 0.0, 1.0)
			var outer_col: Color = Color(1.0, minf(0.16 + 0.14 * hv_k + 0.10 * snap, 0.92), 0.22 + 0.14 * hv_k, outer_a)
			var core_col: Color = Color(1.0, minf(0.88 + 0.06 * hv_k, 0.96), minf(0.82 + 0.08 * hv_k, 0.94), core_a)
			if wkind == "ZEALOT_ARC":
				outer_col = Color(0.18 + 0.12 * hv_k, minf(0.74 + 0.10 * hv_k + 0.08 * snap, 0.96), 1.0, outer_a)
				core_col = Color(0.82, 0.95, 0.98, core_a)
			elif wkind in ["ZEALOT_PYRE", "BRUTE_CHARGE"]:
				outer_col = Color(1.0, minf(0.48 + 0.14 * hv_k + 0.12 * snap, 0.94), 0.12 + 0.14 * hv_k, outer_a)
				core_col = Color(1.0, 0.93, 0.72 + 0.12 * hv_k, core_a)

			# Double-coded parryable laser sight: wide glowing halo + razor inner core + pulsing diamond reticle!
			var ln_glow := Line2D.new()
			ln_glow.z_index = 6
			ln_glow.width = lerpf(4.6, 11.2, u_loom) + 1.8 * hv_k + 1.4 * snap
			ln_glow.default_color = outer_col
			ln_glow.points = PackedVector2Array([start_v, end_v])
			if m.vfx != null and m.vfx.has_method("apply_telegraph_mat"):
				m.vfx.apply_telegraph_mat(ln_glow, Color(0.98, 0.75, 0.14, 0.92), 2.8, pct, 0.0, hv_on)
			elif m.add_blend_mat != null:
				ln_glow.material = m.add_blend_mat
			m.surface_layer.add_child(ln_glow)
			telegraph_nodes.append(ln_glow)

			var ln_core := Line2D.new()
			ln_core.z_index = 7
			ln_core.width = lerpf(1.2, 2.7, u_loom) + 0.65 * hv_k + 0.45 * snap
			ln_core.default_color = core_col
			ln_core.points = PackedVector2Array([start_v, end_v])
			if m.unshaded_mat != null:
				ln_core.material = m.unshaded_mat
			m.surface_layer.add_child(ln_core)
			telegraph_nodes.append(ln_core)

			# Shimmering optical reticle impact diamond at beam endpoint
			var dot := Polygon2D.new()
			dot.z_index = 7
			dot.position = end_v
			var dr: float = lerpf(3.0, 6.0, u_loom) + 1.2 * hv_k + 1.3 * snap
			dot.polygon = PackedVector2Array([Vector2(-dr, 0), Vector2(0, -dr), Vector2(dr, 0), Vector2(0, dr)])
			dot.color = core_col
			if m.add_blend_mat != null:
				dot.material = m.add_blend_mat
			m.surface_layer.add_child(dot)
			telegraph_nodes.append(dot)
		elif wkind == "HEAVY_SLAM" or wkind == "SEISMIC_ANVIL_SLAM":
			# Full 360° Red Unblockable overhead slam ring (jump or step out!)
			var slam_r_t: float = 156.0 if wkind == "SEISMIC_ANVIL_SLAM" else (116.0 if int(e.get("size_tiles", 1)) >= 2 else 96.0)
			var cur_r_t: float = lerpf(28.0, slam_r_t, u_loom)
			var ring_full := Line2D.new()
			ring_full.z_index = 6
			ring_full.closed = true
			ring_full.width = lerpf(4.0, 9.0, u_loom) + 1.4 * hv_k + 1.0 * snap
			var rpts_f := PackedVector2Array()
			for kf in range(28):
				var af: float = TAU * float(kf) / 28.0
				rpts_f.append(base_p + Vector2(cos(af), sin(af)) * slam_r_t)
			ring_full.points = rpts_f
			ring_full.default_color = Color("#ef4444")
			if m.vfx != null and m.vfx.has_method("apply_telegraph_mat"):
				m.vfx.apply_telegraph_mat(ring_full, Color("#ef4444"), 3.2, pct, 1.0, hv_on)
			elif m.unshaded_mat != null:
				ring_full.material = m.unshaded_mat
			m.surface_layer.add_child(ring_full)
			telegraph_nodes.append(ring_full)
			var inner_fill := Line2D.new()
			inner_fill.z_index = 5
			inner_fill.closed = true
			inner_fill.width = lerpf(2.2, 5.2, u_loom)
			var ipts_f := PackedVector2Array()
			for ki in range(24):
				var ai: float = TAU * float(ki) / 24.0
				ipts_f.append(base_p + Vector2(cos(ai), sin(ai)) * cur_r_t)
			inner_fill.points = ipts_f
			inner_fill.default_color = Color(0.94, 0.27, 0.27, 0.72)
			if m.vfx != null and m.vfx.has_method("apply_telegraph_mat"):
				m.vfx.apply_telegraph_mat(inner_fill, Color(0.94, 0.27, 0.27, 0.85), 2.4, pct, 1.0, hv_on)
			elif m.unshaded_mat != null:
				inner_fill.material = m.unshaded_mat
			m.surface_layer.add_child(inner_fill)
			telegraph_nodes.append(inner_fill)
		else:
			# Melee (Amber #fbbf24, threat_kind=0.0 Guardable/Parryable) vs Shield Bash (Red #ef4444, threat_kind=1.0 Unblockable)
			var is_red_arc: bool = is_windup_unblockable(wkind)
			var arc_col: Color = Color("#ef4444") if is_red_arc else Color("#fbbf24")
			var threat_arc: float = 1.0 if is_red_arc else 0.0
			var ring := Line2D.new()
			ring.z_index = 6
			ring.width = lerpf(3.2, 7.6, u_loom) + 1.2 * hv_k + 0.9 * snap
			ring.default_color = arc_col
			var rpts := PackedVector2Array()
			var center_a: float = wdir.angle()
			var half_arc: float = 1.12 if wkind == "MOLTEN_SLAG_SWEEP" else 0.85
			var r_arc: float = (lerpf(36.0, 140.0, u_loom) if wkind == "MOLTEN_SLAG_SWEEP" else lerpf(26.0, 60.0, u_loom)) + 4.0 * hv_k
			for k in range(11):
				var a: float = center_a - half_arc + (half_arc * 2.0 * float(k) / 10.0)
				rpts.append(base_p + Vector2(cos(a), sin(a)) * r_arc)
			ring.points = rpts
			if m.vfx != null and m.vfx.has_method("apply_telegraph_mat"):
				m.vfx.apply_telegraph_mat(ring, arc_col, 3.0 if is_red_arc else 2.4, pct, threat_arc, hv_on)
			elif m.unshaded_mat != null:
				ring.material = m.unshaded_mat
			m.surface_layer.add_child(ring)
			telegraph_nodes.append(ring)

func _eval_shuttle_cycle_t(clk: float, period: float, dwell: float) -> float:
	var p_eff: float = maxf(0.75, period)
	var d_eff: float = clampf(dwell, 0.15, p_eff * 0.42)
	var travel: float = maxf(0.16, (p_eff - 2.0 * d_eff) * 0.5)
	var c: float = fposmod(clk, p_eff)
	if c < d_eff:
		return 0.0
	if c < d_eff + travel:
		var u1: float = clampf((c - d_eff) / travel, 0.0, 1.0)
		return 0.5 - 0.5 * cos(u1 * PI)
	if c < 2.0 * d_eff + travel:
		return 1.0
	var u2: float = clampf((c - (2.0 * d_eff + travel)) / travel, 0.0, 1.0)
	return 0.5 + 0.5 * cos(u2 * PI)

func _predict_platform_at(ob: Dictionary, t_dt: float) -> Dictionary:
	var ok: String = str(ob.get("kind", ""))
	var cur_pw: Vector2 = ob.get("plat_wpos", ob.get("saw_wpos", _tile_center(ob.get("pos", Vector2i.ZERO)))) as Vector2
	var cur_y3: float = float(ob.get("plat_base_y3", 0.0))
	if str(ob.get("state", "ACTIVE")) == "JAMMED":
		return {"wpos": cur_pw, "y3": cur_y3, "vel": Vector2.ZERO}
	var pv_var: Variant = ob.get("plat_vel", null)
	if pv_var is Vector2:
		var pv: Vector2 = pv_var as Vector2
		return {"wpos": cur_pw + pv * t_dt, "y3": cur_y3, "vel": pv}
	var swp_v: Variant = ob.get("linked_switch_pos", Vector2i(-1, -1))
	var swp: Vector2i = (swp_v as Vector2i) if (swp_v is Vector2i) else Vector2i(-1, -1)
	var sw_now: bool = (swp != Vector2i(-1, -1)) and bool(ob.get("switch_pressed", false))
	if ok == "FORGE_HOIST":
		var lo_y: float = _elev_to_y3(int(ob.get("elev_lo", 0)))
		var hi_y: float = _elev_to_y3(int(ob.get("elev_hi", 2)))
		var period_h: float = maxf(1.0, float(ob.get("period", 4.0)))
		var act_d_h: float = float(ob.get("active_dur", 1.0))
		var d_eff_h: float = clampf(act_d_h, 0.15, period_h * 0.42)
		var travel_h: float = maxf(0.16, (period_h - 2.0 * d_eff_h) * 0.5)
		var ht_fut: float = float(ob.get("hoist_t", 0.0))
		if float(ob.get("hoist_snap_t", 0.0)) > 0.0:
			var rem_s: float = maxf(0.0, float(ob["hoist_snap_t"]) - t_dt)
			var dur_s: float = maxf(0.05, float(ob.get("hoist_snap_dur", 0.45)))
			var u_s: float = clampf(1.0 - rem_s / dur_s, 0.0, 1.0)
			ht_fut = lerpf(float(ob.get("hoist_snap_from", ht_fut)), float(ob.get("hoist_snap_to", ht_fut)), 0.5 - 0.5 * cos(u_s * PI))
		elif sw_now:
			var sw_y3: float = _elev_to_y3(m._get_elev(swp)) if m != null else lo_y
			var tgt_t: float = 1.0 if absf(sw_y3 - hi_y) < absf(sw_y3 - lo_y) else 0.0
			ht_fut = move_toward(ht_fut, tgt_t, t_dt / travel_h)
		else:
			ht_fut = _eval_shuttle_cycle_t(float(ob.get("clock", 0.0)) + t_dt, period_h, act_d_h)
		return {"wpos": cur_pw, "y3": lerpf(lo_y, hi_y, ht_fut), "vel": Vector2.ZERO}
	var lane: Array[Vector2i] = []
	if m != null and m.obstacles_sys != null and m.obstacles_sys.has_method("get_obstacle_lane_tiles"):
		lane = m.obstacles_sys.get_obstacle_lane_tiles(ob)
	if lane.size() < 2:
		return {"wpos": cur_pw, "y3": cur_y3, "vel": Vector2.ZERO}
	var start_w: Vector2 = ob.get("_lane_start_w", _tile_center(lane[0])) as Vector2
	var end_w: Vector2 = ob.get("_lane_end_w", _tile_center(lane[lane.size() - 1])) as Vector2
	if ok == "SAW_TRACK":
		var period_s: float = maxf(1.0, float(ob.get("period", 4.0)))
		var speed_t: float = 2.0 / period_s
		var sgn: float = float(ob.get("saw_dir_sign", 1.0))
		var st_now: float = float(ob.get("saw_t", 0.0))
		var raw_t: float = fposmod(st_now + sgn * speed_t * t_dt, 2.0)
		var st_fut: float = (2.0 - raw_t) if raw_t > 1.0 else raw_t
		return {"wpos": start_w.lerp(end_w, st_fut), "y3": cur_y3, "vel": (end_w - start_w) * (sgn * speed_t)}
	if ok == "RAIL_SHUTTLE":
		if sw_now:
			return {"wpos": cur_pw, "y3": cur_y3, "vel": Vector2.ZERO}
		var period_r: float = maxf(1.0, float(ob.get("period", 4.0)))
		var act_d_r: float = float(ob.get("active_dur", 1.0))
		var clk_now: float = float(ob.get("clock", 0.0))
		var t0: float = _eval_shuttle_cycle_t(clk_now, period_r, act_d_r)
		var t1: float = _eval_shuttle_cycle_t(clk_now + 0.05, period_r, act_d_r)
		var t_fut: float = _eval_shuttle_cycle_t(clk_now + t_dt, period_r, act_d_r)
		return {"wpos": start_w.lerp(end_w, t_fut), "y3": cur_y3, "vel": (end_w - start_w) * ((t1 - t0) / 0.05)}
	return {"wpos": cur_pw, "y3": cur_y3, "vel": Vector2.ZERO}

func _update_precision_jump_preview(real_dt: float) -> void:
	_prec_preview_accum += real_dt
	if _prec_preview_accum < 0.033:
		return
	_prec_preview_accum = 0.0
	if m == null or m.player_ent.is_empty() or int(m.player_ent.get("hp", 0)) <= 0:
		_near_platform_or_chasm = false
		if bool(_precision_jump_preview.get("active", false)):
			_precision_jump_preview = {"active": false}
		return
	var p: Dictionary = m.player_ent
	var pw: Vector2 = p.get("wpos", _tile_center(p["pos"]))
	var origin_tile: Vector2i = p["pos"]
	var active_pid: String = str(p.get("platform_id", ""))
	var z_prec: float = _get_zoom_precision_factor()
	var airborne: bool = is_player_airborne()
	var want_preview: bool = (z_prec >= 0.12 or airborne)
	var near_rad: float = 5.5 * TILE_SIZE
	var near_rad_sq: float = near_rad * near_rad
	var has_near_plat: bool = false
	var near_any: bool = (active_pid != "")
	if not m.obstacles.is_empty():
		for ob_v in m.obstacles:
			if not (ob_v is Dictionary):
				continue
			var ob: Dictionary = ob_v as Dictionary
			var ok: String = str(ob.get("kind", ""))
			if ok == "SAW_TRACK" or ok == "RAIL_SHUTTLE" or ok == "FORGE_HOIST":
				if bool(ob.get("destroyed", false)):
					continue
				var pw_o: Vector2 = ob.get("plat_wpos", ob.get("saw_wpos", _tile_center(ob.get("pos", Vector2i.ZERO)))) as Vector2
				if pw.distance_squared_to(pw_o) <= near_rad_sq:
					has_near_plat = true
					near_any = true
					if not want_preview:
						break
			elif not near_any and ((ok == "CRUMBLING_SLAB" and str(ob.get("state", "INTACT")) == "COLLAPSED") or (ok == "DRAWBRIDGE" and not bool(ob.get("is_open", false)))):
				var dw_o: Vector2 = _tile_center(ob.get("pos", Vector2i.ZERO))
				if pw.distance_squared_to(dw_o) <= near_rad_sq:
					near_any = true
					if not want_preview:
						break
	if not near_any and not m.chasms.is_empty():
		for dy_c in range(-6, 7):
			var cy_c: int = origin_tile.y + dy_c
			if cy_c < 0 or cy_c >= m.map_h:
				continue
			for dx_c in range(-6, 7):
				var cx_c: int = origin_tile.x + dx_c
				if cx_c < 0 or cx_c >= m.map_w:
					continue
				var ctp := Vector2i(cx_c, cy_c)
				if m.chasms.has(ctp) and pw.distance_squared_to(_tile_center(ctp)) <= near_rad_sq:
					near_any = true
					break
			if near_any:
				break
	_near_platform_or_chasm = near_any
	if not near_any or not want_preview:
		if bool(_precision_jump_preview.get("active", false)):
			_precision_jump_preview = {"active": false}
		return

	var grav: float = float(CombatFootsiesScript.BALANCE["jump_gravity"])
	var vel_now: Vector2 = p.get("vel", Vector2.ZERO)
	var h0: float = 0.0
	var vz0: float = 0.0
	var launch_v: Vector2 = Vector2.ZERO
	var ref_y3: float = _elev_to_y3(m._get_elev(origin_tile))
	if airborne:
		h0 = maxf(0.0, player_arc_height_z)
		vz0 = player_arc_vel_z
		launch_v = vel_now
		if bool(p.get("platform_jump_active", false)):
			ref_y3 = float(p.get("platform_jump_y3", _elev_to_y3(m._get_elev(jump_last_safe_tile))))
		else:
			ref_y3 = _elev_to_y3(m._get_elev(jump_last_safe_tile))
	else:
		var move_in := Vector2.ZERO
		if m.is_sandbox_mode and m.sandbox != null and m.sandbox.is_demo_active():
			move_in = m.sandbox.get_demo_move_input()
		else:
			if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): move_in.y -= 1.0
			if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): move_in.y += 1.0
			if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): move_in.x -= 1.0
			if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): move_in.x += 1.0
		if move_in.length_squared() > 0.001:
			move_in = move_in.normalized()
		var cur_spd: float = vel_now.length()
		var base_spd: float = float(_pstat("move_speed", PLAYER_SPEED))
		var stand_vz: float = float(CombatFootsiesScript.BALANCE["jump_vel_z_stand"])
		var run_vz: float = float(CombatFootsiesScript.BALANCE["jump_vel_z_run"])
		var max_stride_spd: float = base_spd * float(CombatFootsiesScript.BALANCE["momentum_stride_cap"])
		var tap_min_spd: float = base_spd * float(CombatFootsiesScript.BALANCE["jump_stand_tap_speed_ratio"])
		if move_in.length_squared() > 0.01:
			var launch_dir: Vector2 = move_in
			var aim_is_live: bool = (not _mouse_aim_locked_until_move) or (aim_world.distance_squared_to(_spawn_default_aim_world) >= 1.0)
			var to_aim: Vector2 = aim_world - pw
			var aim_d2: float = to_aim.length_squared()
			if aim_is_live and aim_d2 >= 24.0 * 24.0:
				var to_aim_n: Vector2 = to_aim / sqrt(aim_d2)
				var plat_aim_dir: Vector2 = _get_hovered_platform_jump_dir(pw, move_in)
				var aim_tp: Vector2i = _world_to_tile(aim_world)
				var aim_in_bounds: bool = (aim_tp.x >= 0 and aim_tp.y >= 0 and aim_tp.x < m.map_w and aim_tp.y < m.map_h)
				var aim_over_chasm: bool = aim_in_bounds and _is_tile_chasm_or_dyn(aim_tp) and to_aim_n.dot(move_in) >= 0.55
				if plat_aim_dir.length_squared() > 0.01 or aim_over_chasm:
					launch_dir = to_aim_n
			launch_v = launch_dir * maxf(cur_spd, tap_min_spd)
		elif cur_spd >= 20.0:
			launch_v = vel_now
		else:
			var tap_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector2.RIGHT
			launch_v = tap_dir * tap_min_spd
		var l_spd: float = launch_v.length()
		if l_spd > max_stride_spd:
			launch_v = launch_v.normalized() * max_stride_spd
			l_spd = max_stride_spd
		var spd_frac: float = clampf(l_spd / maxf(base_spd * 1.10, 1.0), 0.0, 1.0)
		vz0 = lerpf(stand_vz, run_vz, spd_frac)
		var takeoff_deck_z: float = float(p.get("platform_deck_z", 0.0)) if active_pid != "" else 0.0
		h0 = takeoff_deck_z + 0.02
		ref_y3 = float(p.get("platform_base_y3", _elev_to_y3(m._get_elev(origin_tile)))) if active_pid != "" else _elev_to_y3(m._get_elev(origin_tile))

	var t_floor: float = maxf(0.0, (vz0 + sqrt(maxf(0.0, vz0 * vz0 + 2.0 * grav * h0))) / grav)
	var max_wx: float = maxf(4.0, float(m.map_w) * TILE_SIZE - 4.0)
	var max_wy: float = maxf(4.0, float(m.map_h) * TILE_SIZE - 4.0)
	var floor_land_w: Vector2 = pw + launch_v * t_floor
	floor_land_w = Vector2(clampf(floor_land_w.x, 4.0, max_wx), clampf(floor_land_w.y, 4.0, max_wy))
	var floor_land_tp: Vector2i = _world_to_tile(floor_land_w)
	var floor_is_chasm: bool = _is_tile_chasm_or_dyn(floor_land_tp)
	var land_ref_y3: float = _elev_to_y3(m._get_elev(floor_land_tp)) if (airborne and not bool(p.get("platform_jump_active", false)) and not floor_is_chasm) else ref_y3

	var best_d2: float = 1e12
	var best_hit: bool = false
	var best_land_w: Vector2 = floor_land_w
	var best_plat_w: Vector2 = Vector2.ZERO
	var best_plat_y3: float = 0.0
	var best_plat_vel: Vector2 = Vector2.ZERO
	var best_plat_kind: String = ""
	if has_near_plat:
		var rim_pad: float = clampf(z_prec * 7.5, 0.0, 10.0)
		var deck_grace: float = 0.05 + z_prec * 0.04
		var use_fallback_y3: bool = (airborne and not bool(p.get("platform_jump_active", false)) and not floor_is_chasm and absf(ref_y3 - land_ref_y3) > 0.1)
		for ob_v in m.obstacles:
			if not (ob_v is Dictionary):
				continue
			var ob: Dictionary = ob_v as Dictionary
			if bool(ob.get("destroyed", false)):
				continue
			var ok: String = str(ob.get("kind", ""))
			if ok != "SAW_TRACK" and ok != "RAIL_SHUTTLE" and ok != "FORGE_HOIST":
				continue
			var cur_pw: Vector2 = ob.get("plat_wpos", ob.get("saw_wpos", _tile_center(ob.get("pos", Vector2i.ZERO)))) as Vector2
			if pw.distance_squared_to(cur_pw) > near_rad_sq:
				continue
			var deck_z: float = float(ob.get("plat_deck_z", 0.0))
			if airborne and vz0 <= 0.0 and h0 < deck_z - deck_grace:
				continue
			var disc_p: float = vz0 * vz0 + 2.0 * grav * (h0 - deck_z)
			var t_plat: float = 0.0
			if disc_p >= 0.0:
				var raw_tp: float = (vz0 + sqrt(disc_p)) / grav
				if raw_tp < 0.0:
					if h0 < deck_z - deck_grace:
						continue
					t_plat = 0.0
				else:
					t_plat = raw_tp
			elif airborne and vz0 <= 0.65 and h0 >= deck_z - deck_grace:
				t_plat = 0.0
			else:
				continue
			var cand_w: Vector2 = pw + launch_v * t_plat
			cand_w = Vector2(clampf(cand_w.x, 4.0, max_wx), clampf(cand_w.y, 4.0, max_wy))
			var pred: Dictionary = _predict_platform_at(ob, t_plat)
			var pred_pw: Vector2 = pred["wpos"] as Vector2
			var pred_y3: float = float(pred["y3"])
			var catch_r: float = float(ob.get("plat_radius", 24.0)) + rim_pad
			var d2_p: float = cand_w.distance_squared_to(pred_pw)
			if d2_p > catch_r * catch_r:
				continue
			var y_ok: bool = (land_ref_y3 >= pred_y3 - 0.55) if ok == "FORGE_HOIST" else (absf(land_ref_y3 - pred_y3) <= 1.35)
			if not y_ok and use_fallback_y3:
				y_ok = (ref_y3 >= pred_y3 - 0.55) if ok == "FORGE_HOIST" else (absf(ref_y3 - pred_y3) <= 1.35)
			if y_ok and d2_p < best_d2:
				best_d2 = d2_p
				best_hit = true
				best_land_w = cand_w
				best_plat_w = pred_pw
				best_plat_y3 = pred_y3 + deck_z
				best_plat_vel = pred["vel"] as Vector2
				best_plat_kind = ok

	var status: String = "SAFE_LEAP"
	var final_land_w: Vector2 = floor_land_w
	var final_land_y3: float = _elev_to_y3(m._get_elev(floor_land_tp))
	if best_hit:
		status = "PLATFORM_LOCK"
		final_land_w = best_land_w
		final_land_y3 = best_plat_y3
	elif floor_is_chasm:
		status = "CHASM_WARN"
		final_land_y3 = ref_y3

	_precision_jump_preview = {
		"active": true,
		"land_wpos": final_land_w,
		"land_y3": final_land_y3,
		"status": status,
		"plat_wpos": best_plat_w if best_hit else Vector2.ZERO,
		"plat_y3": best_plat_y3 if best_hit else 0.0,
		"plat_vel": best_plat_vel if best_hit else Vector2.ZERO,
		"plat_kind": best_plat_kind if best_hit else "",
		"zoom_prec": z_prec,
	}

func _update_rt_previews(real_dt: float) -> void:
	if m.wow_ui != null and is_instance_valid(m.wow_ui) and m.wow_ui is Node and bool(m.wow_ui.is_blueprint_open()):
		if is_instance_valid(m.inspect_panel):
			m.inspect_panel.visible = false
		if is_instance_valid(kick_preview_line):
			kick_preview_line.visible = false
		if is_instance_valid(kick_preview_lbl):
			kick_preview_lbl.visible = false
		if is_instance_valid(interact_prompt):
			interact_prompt.visible = false
		if is_instance_valid(spell_preview_line):
			spell_preview_line.visible = false
		if is_instance_valid(spell_preview_lbl):
			spell_preview_lbl.visible = false
		last_kick_preview = {}
		_precision_jump_preview = {"active": false}
		_near_platform_or_chasm = false
		_preview_refresh_accum = 1.0
		_prec_preview_accum = 1.0
		_hover_refresh_accum = 1.0
		return
	var pw: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
	var pey: float = float(m.player_ent.get("visual_elev_y", 0.0))

	# Aimed High-Ground Tactical Readout (scans aimed living enemy within 8.0 tiles with LOS!)
	aim_high_ground_tiers = 0
	aim_high_ground_label = ""
	var p_elev_aim: int = m._get_elev(m.player_ent["pos"])
	var best_aim_e: Dictionary = {}
	var best_aim_score: float = 999999.0
	var max_hg_px: float = 8.0 * float(TILE_SIZE)
	for e_hg in m.entities:
		if e_hg.get("kind") != "MONSTER" or int(e_hg.get("hp", 0)) <= 0:
			continue
		var ew_hg: Vector2 = e_hg.get("wpos", _tile_center(e_hg["pos"]))
		var to_ehg: Vector2 = ew_hg - pw
		var d_hg: float = to_ehg.length()
		if d_hg > max_hg_px or d_hg < 1.0:
			continue
		var d_cur: float = ew_hg.distance_to(aim_world)
		var dot_hg: float = to_ehg.normalized().dot(aim_dir)
		if d_cur > 72.0 and dot_hg < 0.86:
			continue
		if not _has_world_los(pw, ew_hg):
			continue
		var sc_hg: float = d_cur if d_cur <= 72.0 else (72.0 + (1.0 - dot_hg) * 280.0 + d_hg * 0.15)
		if sc_hg < best_aim_score:
			best_aim_score = sc_hg
			best_aim_e = e_hg
	if not best_aim_e.is_empty():
		var hg_aim: Dictionary = get_high_ground_modifiers(p_elev_aim, m._get_elev(best_aim_e["pos"]))
		aim_high_ground_tiers = int(hg_aim["tiers"])
		aim_high_ground_label = str(hg_aim["label"])

	# 0) Armed / Newly-Toggled RMB Hotbar Spell 360° Aim Preview (visible when armed, briefly on RMB switch, or in Shift Focus!)
	if is_instance_valid(spell_preview_line) and is_instance_valid(spell_preview_lbl):
		var show_rmb_pv: bool = armed_ability.is_empty() and (not rmb_ability.is_empty()) and (rmb_preview_timer > 0.0 or focus_active)
		var pv_ab: Dictionary = armed_ability if not armed_ability.is_empty() else (rmb_ability if show_rmb_pv else {})
		var pv_btn: String = "RMB" if show_rmb_pv else "LMB"
		if not pv_ab.is_empty():
			var akk: String = str(pv_ab.get("kinetic_kind", ""))
			var acol: Color = pv_ab.get("color", Color("#38bdf8"))
			if akk == "BEAM_LIGHTNING":
				var tr_p: Dictionary = trace_arc_conduit_360(pw, aim_dir)
				var raw_pts: Array = tr_p["points_w"]
				var lpts := PackedVector2Array()
				for pt_w in raw_pts:
					var pv: Vector2 = pt_w
					lpts.append(pv + Vector2(0.0, m._elev_y_offset(m._get_elev(_world_to_tile(pv))) - 8.0))
				spell_preview_line.points = lpts
				spell_preview_line.default_color = Color("#38bdf8")
				spell_preview_line.visible = true
				var end_v: Vector2 = lpts[lpts.size() - 1]
				var hit_e: Dictionary = tr_p["hit_ent"]
				var lbl_t: String = "⚡ %s: FIRE ARC CONDUIT" % pv_btn
				if not hit_e.is_empty():
					var hpk: String = str(hit_e.get("prop_kind", ""))
					if hpk == "OIL_CASK": lbl_t = "💥 %s: DETONATE OIL CASK!" % pv_btn
					elif hpk == "FORGE_ANVIL": lbl_t = "⚡ %s: 3×3 ANVIL DISCHARGE!" % pv_btn
					elif hpk == "ARC_PYLON": lbl_t = "⚡ %s: ACTIVATE PYLON!" % pv_btn
					elif hit_e.get("kind") == "MONSTER": lbl_t = "⚡ %s: ZAP %s!" % [pv_btn, str(hit_e.get("name", "FOE")).to_upper()]
				elif bool(tr_p["bounced"]):
					lbl_t = "◇ %s: 90° PRISM SNIPE!" % pv_btn
				for tp_ch in tr_p["tiles"]:
					if not m.arch.find_chandelier_at_winch(tp_ch).is_empty() or not m.arch.find_chandelier_at_drop(tp_ch).is_empty():
						lbl_t = "🕯 %s: DROP CHANDELIER!" % pv_btn
						break
				spell_preview_lbl.text = lbl_t
				spell_preview_lbl.add_theme_color_override("font_color", Color("#7dd3fc"))
				spell_preview_lbl.position = end_v + Vector2(-64.0, -28.0)
				spell_preview_lbl.visible = true
			else:
				var end_w: Vector2 = aim_world
				if (end_w - pw).length() > 7.5 * TILE_SIZE:
					end_w = pw + (end_w - pw).normalized() * 7.5 * TILE_SIZE
				var end_tp: Vector2i = _world_to_tile(end_w)
				var end_ey: float = m._elev_y_offset(m._get_elev(end_tp))
				if akk == "PUSH_TARGET":
					# 360° Wind Cone preview triangle!
					var g_end: Vector2 = pw + aim_dir * (5.5 * TILE_SIZE)
					var g_left: Vector2 = pw + aim_dir.rotated(deg_to_rad(-32.0)) * (5.5 * TILE_SIZE)
					var g_right: Vector2 = pw + aim_dir.rotated(deg_to_rad(32.0)) * (5.5 * TILE_SIZE)
					var p0_g: Vector2 = pw + Vector2(0.0, pey - 6.0)
					spell_preview_line.points = PackedVector2Array([p0_g, g_left + Vector2(0.0, pey - 6.0), g_end + Vector2(0.0, pey - 6.0), g_right + Vector2(0.0, pey - 6.0), p0_g])
					spell_preview_line.default_color = Color("#a7f3d0")
					spell_preview_line.visible = true
					var is_rec_p: bool = ((end_w - pw).length() < 34.0) or ((end_tp - m.player_ent["pos"]).length() <= 2.3 and (m.walls.has(end_tp) or m.ramps.has(end_tp)))
					spell_preview_lbl.text = ("💨 %s: WIND RECOIL LEAP!" % pv_btn) if is_rec_p else ("💨 %s: 360° GALE WIND CONE!" % pv_btn)
					spell_preview_lbl.add_theme_color_override("font_color", Color("#a7f3d0"))
					spell_preview_lbl.position = (g_end if not is_rec_p else end_w) + Vector2(-72.0, pey - 30.0)
					spell_preview_lbl.visible = true
				elif akk == "FREEZE_LINE":
					var ice_end: Vector2 = end_w + aim_dir * (4.0 * TILE_SIZE)
					spell_preview_line.points = PackedVector2Array([end_w + Vector2(0.0, end_ey - 6.0), ice_end + Vector2(0.0, end_ey - 6.0)])
					spell_preview_line.default_color = Color("#67e8f9")
					spell_preview_line.visible = true
					spell_preview_lbl.text = "❄ %s: 5-TILE GLACIAL RUNWAY!" % pv_btn
					spell_preview_lbl.add_theme_color_override("font_color", Color("#67e8f9"))
					spell_preview_lbl.position = end_w + Vector2(-74.0, end_ey - 30.0)
					spell_preview_lbl.visible = true
				else:
					spell_preview_line.points = PackedVector2Array([pw + Vector2(0.0, pey - 6.0), end_w + Vector2(0.0, end_ey - 6.0)])
					spell_preview_line.default_color = acol
					spell_preview_line.visible = true
					var lbl_k: String = "%s %s: CAST %s" % [str(pv_ab.get("icon", "✦")), pv_btn, str(pv_ab.get("name", "SPELL")).to_upper()]
					if akk == "PULL_TARGET":
						var pt_e: Dictionary = m._get_entity_at(end_tp)
						if m.walls.has(end_tp) or (not pt_e.is_empty() and m._is_immovable(pt_e)):
							lbl_k = "⛓ %s: GRAPPLE-ZIP TO ANCHOR!" % pv_btn
						elif not pt_e.is_empty():
							lbl_k = "⛓ %s: YANK %s!" % [pv_btn, str(pt_e.get("name", "TARGET")).to_upper()]
					elif akk == "STASIS_LOCK":
						var st_e: Dictionary = m._get_entity_at(end_tp)
						lbl_k = ("🚀 %s: RELEASE STASIS NOW!" % pv_btn) if (not st_e.is_empty() and float(st_e.get("stasis_timer", 0.0)) > 0.0) else ("⏳ %s: CHRONOS STASIS LOCK!" % pv_btn)
					elif akk == "MAGNET_PULSE":
						lbl_k = "🧲 %s: LODESTONE MAGNET VORTEX!" % pv_btn
					elif akk == "COAT_ACID":
						lbl_k = "🧪 %s: VITRIOL SPLASH (MELTS ARMOR/WOOD)!" % pv_btn
					elif akk == "EXPLOSIVE_GAS_VENT":
						lbl_k = "☣ %s: FUME BOMB (SPARK TO DETONATE)!" % pv_btn
					elif akk == "SMOKE_VEIL":
						lbl_k = "🌫 %s: SILENT SMOKE (BREAKS VISION)!" % pv_btn
					elif akk == "CONJURE_BOULDER":
						lbl_k = "🪨 %s: DROP ROLLING BOULDER!" % pv_btn
					elif akk == "SNUFF_ECLIPSE":
						lbl_k = "🌑 %s: BLACKOUT PELLET (SNUFFS LIGHTS)!" % pv_btn
					elif akk == "KINETIC_TETHER":
						lbl_k = "⛓ %s: KINETIC TETHER (AUTO-LINKS PAIR)!" % pv_btn
					elif akk == "CATALYST_BOIL":
						lbl_k = "♨ %s: CATALYST BOIL (FLASHES FLUIDS / ARMOR)!" % pv_btn
					elif akk == "VACUUM_IMPLOSION":
						lbl_k = "🌀 %s: VACUUM IMPLOSION (INWARD COLLAPSE)!" % pv_btn
					elif akk == "RICOCHET_WARD":
						lbl_k = "◈ %s: RICOCHET WARD (1.8× BUMPER & BEAM REFLECT)!" % pv_btn
					spell_preview_lbl.text = lbl_k
					spell_preview_lbl.add_theme_color_override("font_color", acol.lightened(0.25))
					spell_preview_lbl.position = end_w + Vector2(-72.0, end_ey - 30.0)
					spell_preview_lbl.visible = true
		else:
			spell_preview_line.visible = false
			spell_preview_lbl.visible = false

	# 1) Kick Trajectory Preview & 2) Context [E] Prompt (smooth 30 Hz cadence saves ~1ms/frame CPU in combat!)
	_update_precision_jump_preview(real_dt)
	_preview_refresh_accum += real_dt
	var do_preview_scan: bool = (_preview_refresh_accum >= 0.033) or not armed_ability.is_empty()
	if do_preview_scan:
		_preview_refresh_accum = 0.0
		var kick_t: Dictionary = _find_best_kick_target()
		if is_instance_valid(kick_preview_line) and is_instance_valid(kick_preview_lbl):
			var shown_kick_pv: bool = false
			if not kick_t.is_empty():
				var tw: Vector2 = kick_t.get("wpos", _tile_center(kick_t["pos"]))
				if _is_kick_preview_intent_active(tw, pw):
					var tey: float = float(kick_t.get("visual_elev_y", 0.0))
					var hit_info: Dictionary = _trace_kick_preview(tw, aim_dir, kick_t)
					last_kick_preview = hit_info
					var pv_pts: PackedVector2Array = PackedVector2Array()
					var raw_ppts: Array = hit_info.get("points", [tw, hit_info["end_w"]])
					for rpt in raw_ppts:
						var pv_w: Vector2 = rpt
						pv_pts.append(pv_w + Vector2(0.0, tey))
					kick_preview_line.points = pv_pts
					kick_preview_line.width = lerpf(3.4, 6.2, float(hit_info.get("power_frac", 0.35)))
					kick_preview_line.default_color = hit_info["col"]
					kick_preview_line.visible = true
					kick_preview_lbl.text = str(hit_info["label"])
					kick_preview_lbl.add_theme_color_override("font_color", hit_info["col"])
					kick_preview_lbl.position = (hit_info["end_w"] as Vector2) + Vector2(-46.0, tey - 28.0)
					kick_preview_lbl.visible = true
					shown_kick_pv = true
			if not shown_kick_pv:
				var shown_wow_tile_pv: bool = false
				if m.wow != null and m.wow.is_active_foundry():
					var pp_pv: Vector2i = m.player_ent["pos"]
					var aim_n_pv: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.0001 else Vector2.RIGHT
					var pv_dir_i := Vector2i(signi(int(round(aim_n_pv.x))), 0) if absf(aim_n_pv.x) >= absf(aim_n_pv.y) else Vector2i(0, signi(int(round(aim_n_pv.y))))
					if pv_dir_i == Vector2i.ZERO:
						pv_dir_i = Vector2i(1, 0)
					var aim_tp_pv: Vector2i = _world_to_tile(aim_world)
					var pv_cands: Array[Vector2i] = []
					if _tile_center(aim_tp_pv).distance_to(pw) <= KICK_REACH + 28.0:
						pv_cands.append(aim_tp_pv)
					for extra_ct: Vector2i in [_world_to_tile(pw + aim_n_pv * 44.0), pp_pv + pv_dir_i, pp_pv]:
						if not pv_cands.has(extra_ct):
							pv_cands.append(extra_ct)
					for ct_pv: Vector2i in pv_cands:
						if ct_pv.x < 0 or ct_pv.y < 0 or ct_pv.x >= m.map_w or ct_pv.y >= m.map_h:
							continue
						if ct_pv != pp_pv and not _has_world_los(pw, _tile_center(ct_pv), true):
							continue
						var ctw: Vector2 = _tile_center(ct_pv)
						if not _is_kick_preview_intent_active(ctw, pw):
							continue
						var wpv_e: Dictionary = m.wow.preview_kick_payoff({}, ct_pv, ct_pv + pv_dir_i, pv_dir_i, [])
						if not wpv_e.is_empty():
							var ctey: float = m._elev_y_offset(m._get_elev(ct_pv))
							var wcol_v: Variant = wpv_e.get("color", Color("#fbbf24"))
							var wcol: Color = (wcol_v as Color) if (wcol_v is Color) else Color("#fbbf24")
							var wlbl: String = str(wpv_e.get("label", ""))
							var end_ct: Vector2 = ctw
							for step_l in [1, 2]:
								var lt: Vector2i = ct_pv + pv_dir_i * step_l
								if lt.x < 0 or lt.y < 0 or lt.x >= m.map_w or lt.y >= m.map_h or m.walls.has(lt):
									break
								end_ct = _tile_center(lt)
							var unoff_pts: Array[Vector2] = [ctw, end_ct]
							kick_preview_line.points = PackedVector2Array([ctw + Vector2(0.0, ctey), end_ct + Vector2(0.0, ctey)])
							kick_preview_line.width = 4.0
							kick_preview_line.default_color = wcol
							kick_preview_line.visible = (end_ct != ctw)
							kick_preview_lbl.text = wlbl
							kick_preview_lbl.add_theme_color_override("font_color", wcol)
							kick_preview_lbl.position = ctw + Vector2(-46.0, ctey - 34.0)
							kick_preview_lbl.visible = true
							last_kick_preview = {"end_w": end_ct, "points": unoff_pts, "col": wcol, "label": wlbl}
							shown_wow_tile_pv = true
							break
				if not shown_wow_tile_pv:
					last_kick_preview = {}
					kick_preview_line.visible = false
					kick_preview_lbl.visible = false

		# 2) Floating [E] Context Interact Prompt
		if is_instance_valid(interact_prompt):
			if active_channel_kind != "":
				var pct_ch: int = clampi(int(round((active_channel_t / maxf(0.1, active_channel_dur)) * 100.0)), 0, 100)
				interact_prompt.text = ("⚙ UNLATCHING HATCH... %d%%" % pct_ch) if active_channel_kind == "EXIT_HATCH" else ("⚙ CRANKING SEAL VALVE... %d%%" % pct_ch)
				interact_prompt.position = pw + Vector2(-82.0, pey - 56.0)
				interact_prompt.visible = true
			elif m.player_ent["pos"] == m.stairs_pos:
				var ov_left: Array = m.get_living_overseers()
				var lk_left: Array = m.get_locked_seal_locks()
				var ct_host: Array = m.get_contesting_exit_hostiles()
				if not ov_left.is_empty() and not m.is_puzzle_mode and not m.has_crown:
					interact_prompt.text = "🔒 Exit Sealed — Slay Overseer!"
				elif not lk_left.is_empty() and not m.is_puzzle_mode and not m.has_crown:
					interact_prompt.text = "🔒 Exit Sealed — Release %d Seal Lock(s)!" % lk_left.size()
				elif not ct_host.is_empty() and not m.is_puzzle_mode:
					interact_prompt.text = "⚠ Exit Contested — Clear or Seal Out Pursuers!"
				else:
					interact_prompt.text = "[E] Unlatch Descent Hatch (1.5s)" if not m.is_puzzle_mode else "[E] Descend Stairs"
				interact_prompt.position = pw + Vector2(-78.0, pey - 54.0)
				interact_prompt.visible = true
			else:
				var inter: Dictionary = _find_nearest_interactable()
				if not inter.is_empty():
					var iw: Vector2 = inter["wpos"]
					interact_prompt.text = str(inter["prompt"])
					interact_prompt.position = iw + Vector2(-52.0, m._elev_y_offset(m._get_elev(inter["pos"])) - 48.0)
					interact_prompt.visible = true
				else:
					interact_prompt.visible = false

	# 3) Crucible Focus (Hold Shift) Hitman Instinct Overlay!
	if focus_blend > 0.15:
		instinct_refresh_accum += real_dt
		if instinct_nodes.is_empty() or instinct_refresh_accum >= 0.12:
			instinct_refresh_accum = 0.0
			_rebuild_instinct_overlay()
	elif not instinct_nodes.is_empty():
		_clear_instinct_nodes()

	# 4) Live Real-Time World Hover Inspector Tooltip (update immediately on cursor move, or at 8 Hz when idle!)
	_hover_refresh_accum += real_dt
	var cur_mw: Vector2 = m.get_aim_mouse_world(false) if m.is_inside_tree() else _last_hover_mouse_w
	if cur_mw.distance_squared_to(_last_hover_mouse_w) > 4.0 or _hover_refresh_accum >= 0.12:
		_last_hover_mouse_w = cur_mw
		_hover_refresh_accum = 0.0
		_update_rt_hover_inspector()

func _update_rt_hover_inspector() -> void:
	if m.inspect_panel == null or not is_instance_valid(m.inspect_panel):
		return
	var bp_open: bool = (m.wow_ui != null and is_instance_valid(m.wow_ui) and m.wow_ui is Node and bool(m.wow_ui.is_blueprint_open()))
	if not m.is_inside_tree() or (m.modal_overlay != null and m.modal_overlay.visible) or bp_open:
		m.inspect_panel.visible = false
		return
	var mouse_w: Vector2 = m.get_aim_mouse_world(false)
	var is_3d_hover: bool = (m.diorama_3d != null and m.diorama_3d.active)
	var best_ent: Dictionary = {}
	var best_d: float = 34.0
	for e in m.entities:
		if int(e.get("hp", 0)) <= 0:
			continue
		var ep: Vector2i = e["pos"]
		if e.get("kind") == "MONSTER" and not m.visible_tiles.has(ep):
			continue
		if not m.is_tile_known(ep):
			continue
		var vis_p: Vector2 = e.get("wpos", _tile_center(ep))
		if not is_3d_hover:
			var raw_n: Variant = e.get("node")
			var raw_v: Variant = e.get("vis_root")
			vis_p = _tile_center(ep) + Vector2(0.0, m._elev_y_offset(m._get_elev(ep)))
			if is_instance_valid(raw_n):
				vis_p = (raw_n as Node2D).position + ((raw_v as Node2D).position if is_instance_valid(raw_v) else Vector2.ZERO)
		var d: float = mouse_w.distance_to(vis_p if is_3d_hover else (vis_p + Vector2(0.0, -8.0)))
		var hit_r: float = float(e.get("radius", 14.0)) + 16.0
		if d <= hit_r and d < best_d:
			best_d = d
			best_ent = e
	var gp: Vector2i = best_ent["pos"] if not best_ent.is_empty() else m._pick_world_target_grid(mouse_w)
	# Also allow hovering the overhead Hanging Chandelier ring directly!
	if best_ent.is_empty():
		for ch_h in m.chandeliers:
			if bool(ch_h.get("dropped", false)):
				continue
			var raw_rn: Variant = ch_h.get("ring_node")
			if is_instance_valid(raw_rn) and mouse_w.distance_to((raw_rn as Node2D).position) <= 28.0:
				gp = ch_h["pos"]
				break
			var raw_wn: Variant = ch_h.get("winch_node")
			if is_instance_valid(raw_wn) and mouse_w.distance_to((raw_wn as Node2D).position) <= 22.0:
				gp = ch_h["winch_pos"]
				break
	if gp.x < 0 or gp.y < 0 or gp.x >= m.map_w or gp.y >= m.map_h or not m.is_tile_known(gp):
		m.inspect_panel.visible = false
		return
	if best_ent.is_empty():
		best_ent = m._get_entity_at(gp)
	var surf: String = str(m.surfaces.get(gp, "")) if m.explored_tiles.has(gp) else ""
	m.ui.update_hover_inspector(gp, best_ent, surf)

func _is_kick_preview_intent_active(target_w: Vector2, pw_cur: Vector2) -> bool:
	if Input.is_key_pressed(KEY_E) or focus_active or kick_cd > 0.0:
		return true
	if _mouse_aim_locked_until_move:
		return false
	if aim_world.distance_to(target_w) <= KICK_REACH + 24.0:
		return true
	var pv_k: Vector2 = m.player_ent.get("vel", Vector2.ZERO) if (m != null and not m.player_ent.is_empty()) else Vector2.ZERO
	if pv_k.length_squared() > 100.0 and pv_k.normalized().dot((target_w - pw_cur).normalized()) > 0.35:
		return true
	var ots_cap_k: bool = (m != null and m.diorama_3d != null and m.diorama_3d.active and bool(m.diorama_3d.get("_cam_ots_mouse_captured")))
	if ots_cap_k and target_w.distance_to(pw_cur) <= KICK_REACH + 16.0 and (target_w - pw_cur).normalized().dot(aim_dir) >= 0.86:
		return true
	return false

func _find_best_kick_target() -> Dictionary:
	var pw: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
	var best: Dictionary = {}
	var best_score: float = 9999.0
	for ent in m.entities:
		if ent == m.player_ent or int(ent.get("hp", 0)) <= 0:
			continue
		if m._is_immovable(ent):
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var to_e: Vector2 = ew - pw
		var dist: float = to_e.length()
		if dist > KICK_REACH + float(ent.get("radius", 14.0)):
			continue
		if dist > 16.0 and to_e.normalized().dot(aim_dir) < 0.35:
			continue
		if not _has_world_los(pw, ew):
			continue
		if dist < best_score:
			best_score = dist
			best = ent
	return best

func _trace_kick_preview(start_w: Vector2, dir: Vector2, ent: Dictionary) -> Dictionary:
	var pk: String = str(ent.get("prop_kind", ""))
	var norm_dir: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	var kinfo: Dictionary = compute_kick_kinematics(ent, norm_dir)
	var pred_spd: float = float(kinfo["launch_spd"])
	var pred_runup: float = float(kinfo["runup_mult"])
	var pred_sf: float = float(kinfo["speed_frac"])
	var pred_pow: float = float(kinfo["power_frac"])
	var pred_force: int = int(kinfo["force_lvl"])
	var pred_str: int = int(kinfo["str_b"])
	var runup_suffix: String = ""
	if bool(kinfo["is_max_speed"]):
		runup_suffix = " · MAX ×%.2f" % pred_runup
	elif bool(kinfo["is_running"]):
		runup_suffix = " · RUN ×%.2f" % pred_runup

	var points: Array[Vector2] = [start_w]
	var start_tile_p: Vector2i = _world_to_tile(start_w)
	var path_tiles: Array[Vector2i] = [start_tile_p]
	var chain_hits: Array[Dictionary] = []
	var seen_ids: Dictionary = {str(ent.get("id", "")): true}
	var cur_w: Vector2 = start_w
	var cur_dir: Vector2 = norm_dir
	var col := Color("#fde047") if bool(kinfo["is_max_speed"]) else Color("#fb923c")
	var label := "[E] 🥾 TITAN KICK" if (pred_str >= 5 and pk in ["BOULDER", "OIL_CASK", "BRAZIER"]) else "[E] 🥾 KICK"
	var src_elev: int = m._get_elev(_world_to_tile(start_w))
	var ent_mass: float = get_entity_mass(ent)
	var can_air_lob: bool = (pk == "OIL_CASK") or (pred_sf >= 0.72 and pk in ["BRAZIER", "PRISM"]) or (float(ent.get("stasis_timer", 0.0)) > 0.0 and int(ent.get("stasis_hits", 0)) >= 1)
	var chasm_air_steps: int = 0
	var max_chasm_air_steps: int = clampi(int(round(5.0 + pred_sf * 3.0)), 5, 9)
	var vaulted_chasm_preview: bool = false
	var did_bounce: bool = false
	var step_px: float = 16.0
	# Scale preview distance smoothly from Hero Strength + Running Approach Speed!
	var est_dist_px: float
	if pk == "BOULDER":
		est_dist_px = pred_spd / 1.65
	elif pk == "OIL_CASK":
		var lob_vz_p: float = float(kinfo["lob_vel_z"])
		est_dist_px = pred_spd * (2.0 * lob_vz_p / 26.0) * 0.85
	else:
		est_dist_px = pred_spd * 0.44
	var max_steps: int = clampi(int(round(est_dist_px / step_px)), 10, 30)

	var make_res := func(end_w: Vector2, res_col: Color, res_lbl: String, res_bounced: bool, res_air_lob: bool) -> Dictionary:
		var out_col: Color = res_col
		var out_lbl: String = res_lbl
		if m.wow != null and not out_lbl.contains("TEETER"):
			var end_tp_p: Vector2i = _world_to_tile(end_w)
			var pv_dir_v: Vector2 = norm_dir
			if points.size() >= 2:
				var seg_d: Vector2 = points[points.size() - 1] - points[points.size() - 2]
				if seg_d.length_squared() > 0.01:
					pv_dir_v = seg_d.normalized()
			var pv_dir_i := Vector2i(signi(int(round(pv_dir_v.x))), 0) if absf(pv_dir_v.x) >= absf(pv_dir_v.y) else Vector2i(0, signi(int(round(pv_dir_v.y))))
			var wow_pv: Dictionary = m.wow.preview_kick_payoff(ent, start_tile_p, end_tp_p, pv_dir_i, path_tiles)
			if not wow_pv.is_empty():
				out_lbl = str(wow_pv.get("label", out_lbl))
				var raw_wc: Variant = wow_pv.get("color", out_col)
				if raw_wc is Color:
					out_col = raw_wc as Color
		return {
			"end_w": end_w,
			"points": points,
			"chain_hits": chain_hits,
			"bounced": res_bounced,
			"airborne_lob": res_air_lob,
			"col": out_col,
			"label": out_lbl + runup_suffix,
			"power_frac": pred_pow,
			"runup_mult": pred_runup,
			"speed_frac": pred_sf,
			"launch_spd": pred_spd,
			"force_lvl": pred_force,
		}

	var s: int = 0
	while s < max_steps:
		s += 1
		var prev_w: Vector2 = cur_w
		var test_w: Vector2 = cur_w + cur_dir * step_px
		var tp: Vector2i = _world_to_tile(test_w)
		if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
			cur_w = prev_w
			break
		if path_tiles.is_empty() or path_tiles[path_tiles.size() - 1] != tp:
			path_tiles.append(tp)

		if m.chasms.has(tp):
			if can_air_lob and chasm_air_steps < max_chasm_air_steps:
				chasm_air_steps += 1
				vaulted_chasm_preview = true
				cur_w = test_w
				continue
			points.append(test_w)
			var is_heavy_teeter: bool = (
				ent.get("kind") == "MONSTER" and ent_mass >= 1.8 and
				int(ent.get("brittle_turns", 0)) <= 0 and float(ent.get("knockdown_timer", 0.0)) <= 0.0 and
				float(ent.get("teeter_timer", 0.0)) <= 0.0
			)
			col = Color("#f59e0b") if is_heavy_teeter else Color("#c084fc")
			label = "⚠ CHASM TEETER!" if is_heavy_teeter else "💀 CHASM DROP!"
			return make_res.call(test_w, col, label, did_bounce, vaulted_chasm_preview)

		if vaulted_chasm_preview and not m.chasms.has(tp):
			label = "🌉 RAVINE LOB!"
			col = Color("#38bdf8")

		var hit_closed_door: bool = m.doors.has(tp) and not bool(m.doors[tp].get("open", false))
		var hit_cliff: bool = (m._get_elev(tp) > src_elev and not m.ramps.has(tp))
		if m.walls.has(tp) or hit_closed_door or hit_cliff:
			if pk == "OIL_CASK":
				points.append(test_w)
				return make_res.call(test_w, Color("#c084fc"), "🛢 SHATTER & SPILL OIL!", did_bounce, vaulted_chasm_preview)
			elif bool(ent.get("volatile_keg", false)):
				points.append(test_w)
				return make_res.call(test_w, Color("#f97316"), "💥 KEG DETONATION!", did_bounce, vaulted_chasm_preview)
			elif str(m.walls.get(tp, "")) == "CRACKED_WALL":
				points.append(test_w)
				return make_res.call(test_w, Color("#fde047"), "💥 BREACH WALL!", did_bounce, vaulted_chasm_preview)
			elif hit_closed_door:
				points.append(test_w)
				return make_res.call(test_w, Color("#fb923c"), "🚪 DOOR CRASH!", did_bounce, vaulted_chasm_preview)

			if m.wow != null and m.walls.has(tp):
				var w_dir_i := Vector2i(signi(int(round(cur_dir.x))), 0) if absf(cur_dir.x) >= absf(cur_dir.y) else Vector2i(0, signi(int(round(cur_dir.y))))
				var w_pv_hit: Dictionary = m.wow.preview_kick_payoff(ent, start_tile_p, tp, w_dir_i, [])
				if not w_pv_hit.is_empty():
					points.append(test_w)
					var w_hc: Variant = w_pv_hit.get("color", Color("#fb923c"))
					return make_res.call(test_w, (w_hc as Color) if (w_hc is Color) else Color("#fb923c"), str(w_pv_hit.get("label", "WALL SLAM!")), did_bounce, vaulted_chasm_preview)

			var wall_n: Vector2 = _compute_wall_normal(prev_w, tp, cur_dir * 320.0)
			if not did_bounce and absf(cur_dir.dot(wall_n)) <= 0.85:
				did_bounce = true
				points.append(prev_w)
				cur_dir = cur_dir.bounce(wall_n).normalized()
				cur_w = prev_w + wall_n * 3.0
				col = Color("#38bdf8")
				label = "⚡ BANK SHOT!"
				max_steps = mini(max_steps, s + 10)
				continue

			points.append(test_w)
			if not did_bounce:
				col = Color("#fb923c")
				label = "💥 WALL SLAM!"
			return make_res.call(test_w, col, label, did_bounce, vaulted_chasm_preview)

		var hit_other: Dictionary = {}
		for other in m.entities:
			if other == ent or other == m.player_ent or int(other.get("hp", 0)) <= 0:
				continue
			if seen_ids.has(str(other.get("id", ""))):
				continue
			var ow: Vector2 = other.get("wpos", _tile_center(other["pos"]))
			if test_w.distance_to(ow) <= 24.0:
				hit_other = other
				break

		if not hit_other.is_empty():
			var ow_h: Vector2 = hit_other.get("wpos", _tile_center(hit_other["pos"]))
			var opk: String = str(hit_other.get("prop_kind", ""))
			seen_ids[str(hit_other.get("id", ""))] = true

			if (pk == "OIL_CASK" and opk == "BRAZIER") or (pk == "BRAZIER" and opk == "OIL_CASK"):
				points.append(ow_h)
				chain_hits.append({"wpos": ow_h, "col": Color("#f97316"), "label": "CRUCIBLE BLAST!"})
				return make_res.call(ow_h, Color("#f97316"), "💥 CRUCIBLE BLAST!", did_bounce, vaulted_chasm_preview)

			if opk == "PRISM" and not did_bounce:
				did_bounce = true
				points.append(ow_h)
				chain_hits.append({"wpos": ow_h, "col": Color("#38bdf8"), "label": "90° BOUNCE!"})
				var card_p := Vector2i(signi(int(round(cur_dir.x))), 0) if absf(cur_dir.x) >= absf(cur_dir.y) else Vector2i(0, signi(int(round(cur_dir.y))))
				var refl_p: Vector2i = SpellStack.reflect_dir_through_prism(card_p, str(hit_other.get("orientation", "NE")))
				cur_dir = Vector2(refl_p).normalized()
				cur_w = ow_h + cur_dir * 26.0
				col = Color("#38bdf8")
				label = "◇ 90° BOUNCE!"
				max_steps = mini(max_steps, s + 10)
				continue

			if opk == "CRUMBLING_PILLAR":
				points.append(ow_h)
				chain_hits.append({"wpos": ow_h, "col": Color("#fde047"), "label": "COLLAPSE PILLAR!"})
				return make_res.call(ow_h, Color("#fde047"), "🏛 COLLAPSE PILLAR!", did_bounce, vaulted_chasm_preview)

			# Check Wall-Pin / Forge-Anvil Crush preview!
			var h_col := Color("#fde047")
			var h_lbl := "⚡ BANK DOMINO!" if did_bounce else "⚡ DOMINO SLAM!"
			if hit_other.get("kind") == "MONSTER" and (ent_mass >= 2.5 or pk == "BOULDER"):
				var n_p: Vector2 = (ow_h - prev_w).normalized() if ow_h.distance_squared_to(prev_w) > 1.0 else cur_dir
				var pin_chk: Dictionary = _is_pin_surface_at(_world_to_tile(ow_h + n_p * 40.0), m._get_elev(hit_other["pos"]))
				if bool(pin_chk["pinned"]):
					h_col = Color("#f43f5e")
					h_lbl = "⚒ ANVIL CRUSH!" if bool(pin_chk["anvil"]) else "💥 CRUSH PIN!"

			chain_hits.append({"wpos": ow_h, "col": h_col, "label": h_lbl})
			col = h_col
			label = h_lbl
			if pk == "BOULDER" and hit_other.get("kind") == "MONSTER" and chain_hits.size() < 3:
				cur_w = test_w
				continue
			points.append(ow_h)
			return make_res.call(ow_h, col, label, did_bounce, vaulted_chasm_preview)

		cur_w = test_w

	points.append(cur_w)
	return make_res.call(cur_w, col, label, did_bounce, vaulted_chasm_preview)

func _find_nearest_interactable() -> Dictionary:
	if m.living != null and m.living.is_crane_swing_active(m.player_ent):
		return {}
	var pw: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
	var best: Dictionary = {}
	var best_score: float = INTERACT_REACH + 1.0
	for ent in m.entities:
		if ent == m.player_ent or int(ent.get("hp", 0)) <= 0 or ent.get("kind") != "PROP":
			continue
		var pk: String = str(ent.get("prop_kind", ""))
		if not (pk in ["SHRINE", "CROWN", "PRISM", "BRAZIER", "BOULDER", "OIL_CASK"]):
			continue
		if pk == "SHRINE" and bool(ent.get("used", false)):
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var d: float = ew.distance_to(pw)
		var align_bonus: float = maxf(0.0, (ew - pw).normalized().dot(aim_dir)) * 18.0 if d > 8.0 else 0.0
		var score_d: float = d - align_bonus
		if d < INTERACT_REACH and score_d < best_score and _has_world_los(pw, ew):
			best_score = score_d
			var pr_txt: String = "[E] Interact"
			match pk:
				"SHRINE": pr_txt = "[E] Claim Shrine (+10 HP & Relic)"
				"CROWN": pr_txt = "[E] Seize Crown!"
				"PRISM": pr_txt = "[E] Reclaim Prism" if bool(ent.get("player_deployed_prism", false)) else ("[E] Rotate Prism (%s)" % str(ent.get("orientation", "NE")))
				"BRAZIER":
					var b_dir_p: Vector2 = (ew - pw).normalized() if d > 8.0 else aim_dir
					var b_kin_p: Dictionary = compute_kick_kinematics(ent, b_dir_p)
					pr_txt = ("[E] Running Kick Brazier (×%.2f!)" % float(b_kin_p["runup_mult"])) if bool(b_kin_p["is_running"]) else "[E] Overturn Brazier (3×3 Fire)"
				"BOULDER":
					var bld_dir_p: Vector2 = (ew - pw).normalized() if d > 8.0 else aim_dir
					var bld_kin_p: Dictionary = compute_kick_kinematics(ent, bld_dir_p)
					if bool(bld_kin_p["is_max_speed"]):
						pr_txt = "[E] MAX-SPEED Kick Boulder (×%.2f!)" % float(bld_kin_p["runup_mult"])
					elif bool(bld_kin_p["is_running"]):
						pr_txt = "[E] Running Kick Boulder (×%.2f)" % float(bld_kin_p["runup_mult"])
					else:
						pr_txt = "[E] Titan Kick Boulder" if int(bld_kin_p["str_b"]) >= 5 else "[E] Kick Boulder (Run up for more force!)"
				"OIL_CASK":
					var ck_dir_p: Vector2 = (ew - pw).normalized() if d > 8.0 else aim_dir
					var ck_kin_p: Dictionary = compute_kick_kinematics(ent, ck_dir_p)
					if bool(ck_kin_p["is_max_speed"]):
						pr_txt = "[E] MAX-SPEED Punt Oil Cask (×%.2f!)" % float(ck_kin_p["runup_mult"])
					elif bool(ck_kin_p["is_running"]):
						pr_txt = "[E] Running Kick Oil Cask (×%.2f)" % float(ck_kin_p["runup_mult"])
					else:
						pr_txt = "[E] Titan Punt Oil Cask" if int(ck_kin_p["str_b"]) >= 5 else "[E] Kick Oil Cask (Run up for more force!)"
				"FORGE_ANVIL": pr_txt = "[E] Inspect Conductive Anvil"
			best = {"ikind": "ANVIL" if pk == "FORGE_ANVIL" else pk, "ent": ent, "pos": ent["pos"], "wpos": ew, "prompt": pr_txt}
	var pp_t: Vector2i = m.player_ent["pos"]
	var wall_haz_reach: float = maxf(INTERACT_REACH, 98.0)
	for wp in m.wall_hazards.keys():
		if bool(m.wall_hazards[wp].get("ruptured", false)):
			continue
		var wh_info: Dictionary = m.wall_hazards[wp]
		var fdir_w: Vector2i = wh_info.get("flow_dir", Vector2i(0, 1))
		var ww: Vector2 = _tile_center(wp)
		var d: float = ww.distance_to(pw)
		var is_adj_w: bool = (absi(wp.x - pp_t.x) <= 1 and absi(wp.y - pp_t.y) <= 1)
		var in_front_w: bool = (pp_t == wp + fdir_w)
		var has_wh_los: bool = _has_world_los(pw, ww, true)
		if not has_wh_los and is_adj_w:
			if wp.x == pp_t.x or wp.y == pp_t.y:
				has_wh_los = true
			else:
				has_wh_los = (not m.walls.has(Vector2i(wp.x, pp_t.y))) or (not m.walls.has(Vector2i(pp_t.x, wp.y)))
		var score_w: float = d - (maxf(0.0, (ww - pw).normalized().dot(aim_dir)) * 20.0 if d > 8.0 else 0.0) - (22.0 if in_front_w else 0.0)
		if (d < wall_haz_reach or in_front_w) and (score_w < best_score or best.is_empty()) and has_wh_los:
			best_score = score_w
			var hk: String = str(wh_info.get("kind", "WATER_GRATE"))
			best = {"ikind": "WALL_HAZARD", "pos": wp, "wpos": ww, "prompt": "[E] Turn Oil Valve" if hk == "OIL_PIPE" else "[E] Turn Aqueduct Valve"}
	for ch_i in m.chandeliers:
		if bool(ch_i.get("dropped", false)):
			continue
		var wp_c: Vector2i = ch_i["winch_pos"]
		var ww_c: Vector2 = _tile_center(wp_c)
		var d_c: float = ww_c.distance_to(pw)
		var score_c: float = d_c - (maxf(0.0, (ww_c - pw).normalized().dot(aim_dir)) * 18.0 if d_c > 8.0 else 0.0)
		if d_c < INTERACT_REACH and score_c < best_score and _has_world_los(pw, ww_c):
			best_score = score_c
			best = {"ikind": "CHANDELIER_WINCH", "chandelier": ch_i, "pos": wp_c, "wpos": ww_c, "prompt": "[E] Release Chandelier Winch"}
	for ob_sl in m.obstacles:
		if str(ob_sl.get("kind", "")) != "SEAL_LOCK" or bool(ob_sl.get("is_open", false)) or bool(ob_sl.get("destroyed", false)):
			continue
		var slp: Vector2i = ob_sl["pos"]
		var slw: Vector2 = _tile_center(slp)
		var d_sl: float = slw.distance_to(pw)
		var score_sl: float = d_sl - (maxf(0.0, (slw - pw).normalized().dot(aim_dir)) * 20.0 if d_sl > 8.0 else 0.0)
		if d_sl < INTERACT_REACH and score_sl < best_score and _has_world_los(pw, slw):
			best_score = score_sl
			best = {"ikind": "SEAL_LOCK", "obstacle": ob_sl, "pos": slp, "wpos": slw, "prompt": "[E] Crank Seal Lock Valve (1.25s)"}
	# Interactive Foundry Levers: BELLOWS_DAMPER, SLAG_SLUICE & FORGE_HOIST Counterweight / Dock Snap-Latch!
	if m.obstacles_sys != null and m.obstacles_sys.has_method("find_interactive_obstacle_near"):
		var io_ob: Dictionary = m.obstacles_sys.find_interactive_obstacle_near(pw, INTERACT_REACH)
		if not io_ob.is_empty():
			var iok: String = str(io_ob.get("kind", ""))
			var iop: Vector2i = io_ob["pos"]
			var sw_io: Vector2i = io_ob.get("linked_switch_pos", Vector2i(-1, -1))
			var iow: Vector2 = _tile_center(sw_io) if (iok == "FORGE_HOIST" and sw_io != Vector2i(-1, -1) and _tile_center(sw_io).distance_to(pw) < _tile_center(iop).distance_to(pw)) else _tile_center(iop)
			var d_io: float = iow.distance_to(pw)
			var score_io: float = d_io - (maxf(0.0, (iow - pw).normalized().dot(aim_dir)) * 20.0 if d_io > 8.0 else 0.0) - 8.0
			if d_io < INTERACT_REACH and score_io < best_score and _has_world_los(pw, iow, true):
				best_score = score_io
				if iok == "BELLOWS_DAMPER":
					best = {"ikind": "BELLOWS_DAMPER", "obstacle": io_ob, "pos": iop, "wpos": iow, "prompt": "[E] OVER-STOKE BLAST FURNACE!"}
				elif iok == "SLAG_SLUICE":
					best = {"ikind": "SLAG_SLUICE", "obstacle": io_ob, "pos": iop, "wpos": iow, "prompt": "[E] Open Slag-Sluice Pour"}
				elif iok == "FORGE_HOIST":
					best = {"ikind": "HOIST_SNAP", "obstacle": io_ob, "pos": sw_io if sw_io != Vector2i(-1, -1) else iop, "wpos": iow, "prompt": "[E] Snap Hoist Latch"}
				elif iok == "SABOTEUR_PULLEY":
					best = {"ikind": "SABOTEUR_PULLEY", "obstacle": io_ob, "pos": iop, "wpos": iow, "prompt": "[E] Zip Up Escape Pulley -> Overseer Flank"}
				elif iok == "SLAG_SEALED_GATE" and not bool(io_ob.get("is_open", false)):
					best = {"ikind": "SLAG_SEALED_GATE", "obstacle": io_ob, "pos": iop, "wpos": iow, "prompt": "🔥 WELDED SHUT BY SLAG — OVER-STOKE FURNACE!"}
	var door_reach: float = maxf(INTERACT_REACH, 96.0)
	for dp in m.doors.keys():
		if bool(m.doors[dp].get("barred", false)):
			continue
		var dw: Vector2 = _tile_center(dp)
		var d: float = dw.distance_to(pw)
		var is_adj_d: bool = (absi(dp.x - pp_t.x) <= 1 and absi(dp.y - pp_t.y) <= 1)
		var has_door_los: bool = _has_world_los(pw, dw, true)
		if not has_door_los and is_adj_d:
			if dp.x == pp_t.x or dp.y == pp_t.y:
				has_door_los = true
			else:
				has_door_los = (not m.walls.has(Vector2i(dp.x, pp_t.y))) or (not m.walls.has(Vector2i(pp_t.x, dp.y)))
		var score_dr: float = d - (maxf(0.0, (dw - pw).normalized().dot(aim_dir)) * 18.0 if d > 8.0 else 0.0)
		if d < door_reach and (score_dr < best_score or best.is_empty()) and has_door_los:
			best_score = score_dr
			var is_open: bool = bool(m.doors[dp].get("open", false))
			best = {"ikind": "DOOR", "pos": dp, "wpos": dw, "prompt": "[E] Close Door" if is_open else "[E] Open Door"}
	if m.wow != null and m.wow.is_active_foundry():
		var wb_reach: float = maxf(INTERACT_REACH, 96.0)
		for lm_v in m.scenic_landmarks:
			if not (lm_v is Dictionary) or str((lm_v as Dictionary).get("kind", "")) != "SABOTEUR_WORKBENCH":
				continue
			var raw_wbp: Variant = (lm_v as Dictionary).get("pos", Vector2i(-1, -1))
			if not (raw_wbp is Vector2i):
				continue
			var wbp: Vector2i = raw_wbp as Vector2i
			var wbw: Vector2 = _tile_center(wbp)
			var d_wb: float = wbw.distance_to(pw)
			var is_adj_wb: bool = (absi(wbp.x - pp_t.x) <= 1 and absi(wbp.y - pp_t.y) <= 1)
			if (d_wb < wb_reach or is_adj_wb) and (is_adj_wb or _has_world_los(pw, wbw, true)):
				var score_wb: float = d_wb - 36.0
				if score_wb < best_score or best.is_empty():
					best_score = score_wb
					best = {"ikind": "SABOTEUR_WORKBENCH", "pos": wbp, "wpos": wbw, "prompt": "[E] Inspect Saboteur's Blueprint"}
	if m.living != null and m.living.is_active_foundry():
		var best_lv: Dictionary = {}
		var best_lv_prio: int = -1
		var best_lv_score: float = INF
		var lv_items: Array[Dictionary] = m.living.get_interactables()
		for lvi: Dictionary in lv_items:
			var lv_kind: String = str(lvi.get("kind", ""))
			if not (lv_kind in ["stockade", "pour_valve", "bridge_pin", "crane_hook"]):
				continue
			var lv_id: String = str(lvi.get("id", ""))
			var raw_lvt: Variant = lvi.get("tile", Vector2i(-1, -1))
			if not (raw_lvt is Vector2i):
				continue
			var lv_tile: Vector2i = raw_lvt as Vector2i
			var raw_lvw: Variant = lvi.get("world_2d", null)
			var lv_w: Vector2 = (raw_lvw as Vector2) if (raw_lvw is Vector2) else _tile_center(lv_tile)
			var d_lv: float = lv_w.distance_to(pw)
			var d_lv_t: float = d_lv / TILE_SIZE
			var min_rt: float = float(lvi.get("min_range_tiles", 0.0))
			var max_rt: float = float(lvi.get("range_tiles", 1.85))
			if lv_kind != "crane_hook":
				if d_lv_t < min_rt or d_lv_t > max_rt:
					continue
			elif d_lv_t < min_rt - 0.05 or d_lv_t > max_rt + 0.05:
				continue
			var is_adj_lv: bool = (lv_kind != "crane_hook" and absi(lv_tile.x - pp_t.x) <= 1 and absi(lv_tile.y - pp_t.y) <= 1)
			if not is_adj_lv and not _has_world_los(pw, lv_w, true):
				continue
			var prio_lv: int = int(lvi.get("priority", 50))
			var align_lv: float = maxf(0.0, (lv_w - pw).normalized().dot(aim_dir)) * 20.0 if d_lv > 8.0 else 0.0
			var score_lv: float = d_lv - align_lv
			if best_lv.is_empty() or prio_lv > best_lv_prio or (prio_lv == best_lv_prio and score_lv < best_lv_score):
				best_lv_prio = prio_lv
				best_lv_score = score_lv
				best_lv = {
					"ikind": lv_kind,
					"living_id": lv_id,
					"pos": lv_tile,
					"wpos": lv_w,
					"prompt": str(lvi.get("label", "[E] Interact")),
				}
		if not best_lv.is_empty():
			var merge_score_lv: float = best_lv_score - float(best_lv_prio - 50) * 1.15
			if best.is_empty() or merge_score_lv < best_score:
				best_score = merge_score_lv
				best = best_lv
	return best

func _clear_instinct_nodes() -> void:
	for n in instinct_nodes:
		if is_instance_valid(n):
			n.queue_free()
	instinct_nodes.clear()

func _rebuild_instinct_overlay() -> void:
	_clear_instinct_nodes()
	if m.surface_layer == null or not is_instance_valid(m.surface_layer):
		return
	# 1) Highlight interactive props & Oil Cask / Powder-Bearer 3x3 blast zones
	for ent in m.entities:
		if int(ent.get("hp", 0)) <= 0 or ent == m.player_ent:
			continue
		var ep: Vector2i = ent["pos"]
		if not m.visible_tiles.has(ep):
			continue
		var pk: String = str(ent.get("prop_kind", ""))
		var ew: Vector2 = ent.get("wpos", _tile_center(ep))
		var ey: float = float(ent.get("visual_elev_y", 0.0))
		if pk in ["OIL_CASK", "BOULDER", "BRAZIER", "PRISM", "FORGE_ANVIL", "CRUMBLING_PILLAR"] or bool(ent.get("volatile_keg", false)):
			var ring := Line2D.new()
			ring.z_index = 8
			ring.width = 2.4
			ring.closed = true
			ring.default_color = Color("#c084fc") if pk == "OIL_CASK" else (Color("#f97316") if (pk == "BRAZIER" or bool(ent.get("volatile_keg", false))) else Color("#38bdf8"))
			var rpts := PackedVector2Array()
			for i in range(18):
				var a: float = TAU * float(i) / 18.0
				rpts.append(ew + Vector2(cos(a) * 24.0, sin(a) * 14.0 + ey + 8.0))
			ring.points = rpts
			if m.unshaded_mat != null:
				ring.material = m.unshaded_mat
			m.surface_layer.add_child(ring)
			instinct_nodes.append(ring)
		# Show patrol loops & Directional Vision Cones for UNWARY / INVESTIGATING foes!
		if ent.get("kind") == "MONSTER" and str(ent.get("alert", "")) in ["UNWARY", "INVESTIGATING"]:
			var fdir_i: Vector2 = (ent.get("facing_dir", Vector2(-1.0, 0.0)) as Vector2).normalized()
			var p_in_smk: bool = str(m.surfaces.get(m.player_ent["pos"], "")) in ["SMOKE", "STEAM"]
			var quiet_prowl_ov: bool = not m.lantern_lit
			var cone_len: float = (2.65 if quiet_prowl_ov else (3.0 if p_in_smk else 6.0)) * TILE_SIZE
			var base_a: float = fdir_i.angle()
			var half_ang: float = acos(0.74 if quiet_prowl_ov else 0.62)
			var origin_v: Vector2 = ew + Vector2(0.0, ey)
			var cone_pts := PackedVector2Array([origin_v])
			for ray_i in range(11):
				var ra: float = base_a - half_ang + (half_ang * 2.0 * float(ray_i) / 10.0)
				var rdir := Vector2(cos(ra), sin(ra))
				var end_r: Vector2 = ew
				var steps_c: int = int(cone_len / 16.0)
				for sc in range(1, steps_c + 1):
					var tw_r: Vector2 = ew + rdir * (float(sc) * 16.0)
					var tp_r: Vector2i = _world_to_tile(tw_r)
					if m.walls.has(tp_r) or (m.doors.has(tp_r) and not bool(m.doors[tp_r].get("open", false))):
						break
					end_r = tw_r
				cone_pts.append(end_r + Vector2(0.0, ey))
			var vpoly := Polygon2D.new()
			vpoly.z_index = 6
			vpoly.polygon = cone_pts
			vpoly.color = Color(0.98, 0.72, 0.16, 0.19)
			if m.unshaded_mat != null:
				vpoly.material = m.unshaded_mat
			m.surface_layer.add_child(vpoly)
			instinct_nodes.append(vpoly)
			var vrim := Line2D.new()
			vrim.z_index = 7
			vrim.width = 1.6
			vrim.closed = true
			vrim.default_color = Color(0.98, 0.78, 0.24, 0.52)
			vrim.points = cone_pts
			if m.unshaded_mat != null:
				vrim.material = m.unshaded_mat
			m.surface_layer.add_child(vrim)
			instinct_nodes.append(vrim)

			var ppts: Array = ent.get("patrol_pts", [])
			if ppts.size() >= 2:
				var pln := Line2D.new()
				pln.z_index = 7
				pln.width = 2.0
				pln.closed = true
				pln.default_color = Color(0.98, 0.86, 0.32, 0.45)
				var lpts := PackedVector2Array()
				var ent_sz: int = int(ent.get("size_tiles", 1))
				for pt in ppts:
					lpts.append(_entity_ground_center(pt, ent_sz) + Vector2(0.0, m._elev_y_offset(m._get_elev(pt))))
				pln.points = lpts
				if m.unshaded_mat != null:
					pln.material = m.unshaded_mat
				m.surface_layer.add_child(pln)
				instinct_nodes.append(pln)

	# 2) Show Pressure Plate -> Wall Nozzle links!
	for tp in m.traps.keys():
		var tr: Dictionary = m.traps[tp]
		if str(tr.get("kind", "")) == "PRESSURE_PLATE" and m.is_tile_known(tp):
			var noz: Vector2i = tr.get("nozzle_pos", tp)
			var cln := Line2D.new()
			cln.z_index = 7
			cln.width = 2.5
			cln.default_color = Color(0.98, 0.56, 0.16, 0.72)
			cln.points = PackedVector2Array([
				_tile_center(tp) + Vector2(0.0, m._elev_y_offset(m._get_elev(tp))),
				_tile_center(noz) + Vector2(0.0, m._elev_y_offset(m._get_elev(noz))),
			])
			if m.unshaded_mat != null:
				cln.material = m.unshaded_mat
			m.surface_layer.add_child(cln)
			instinct_nodes.append(cln)

	# 3) Show Hanging Chandelier 3×3 Drop Zones & Winch Anchor Links!
	for ch_o in m.chandeliers:
		if bool(ch_o.get("dropped", false)):
			continue
		var cp_o: Vector2i = ch_o["pos"]
		var wp_o: Vector2i = ch_o["winch_pos"]
		if not m.is_tile_known(cp_o) and not m.is_tile_known(wp_o):
			continue
		var cw_o: Vector2 = _tile_center(cp_o) + Vector2(0.0, m._elev_y_offset(m._get_elev(cp_o)))
		var ww_o: Vector2 = _tile_center(wp_o) + Vector2(0.0, m._elev_y_offset(m._get_elev(wp_o)))
		var zbox := Line2D.new()
		zbox.z_index = 8
		zbox.width = 2.4
		zbox.closed = true
		zbox.default_color = Color(1.0, 0.78, 0.24, 0.78)
		var hr: float = TILE_SIZE * 1.48
		zbox.points = PackedVector2Array([
			cw_o + Vector2(-hr, -hr), cw_o + Vector2(hr, -hr),
			cw_o + Vector2(hr, hr), cw_o + Vector2(-hr, hr),
		])
		if m.unshaded_mat != null:
			zbox.material = m.unshaded_mat
		m.surface_layer.add_child(zbox)
		instinct_nodes.append(zbox)
		var wlink := Line2D.new()
		wlink.z_index = 8
		wlink.width = 2.5
		wlink.default_color = Color(1.0, 0.86, 0.36, 0.82)
		wlink.points = PackedVector2Array([ww_o, cw_o])
		if m.unshaded_mat != null:
			wlink.material = m.unshaded_mat
		m.surface_layer.add_child(wlink)
		instinct_nodes.append(wlink)

	# 4) Highlight Destructible Wooden Bridges!
	for bp_o in m.wooden_bridges.keys():
		if not m.is_tile_known(bp_o):
			continue
		var bw_o: Vector2 = _tile_center(bp_o) + Vector2(0.0, m._elev_y_offset(m._get_elev(bp_o)))
		var bhl := Line2D.new()
		bhl.z_index = 7
		bhl.width = 2.0
		bhl.closed = true
		bhl.default_color = Color(0.96, 0.62, 0.24, 0.70)
		bhl.points = PackedVector2Array([
			bw_o + Vector2(-22, -22), bw_o + Vector2(22, -22),
			bw_o + Vector2(22, 22), bw_o + Vector2(-22, 22),
		])
		if m.unshaded_mat != null:
			bhl.material = m.unshaded_mat
		m.surface_layer.add_child(bhl)
		instinct_nodes.append(bhl)

# ------------------------------------------------------------------------------
# Lightweight Action VFX (Slash Arc & Dash Afterimages)
# ------------------------------------------------------------------------------

func _spawn_cleave_arc_fx(origin_w: Vector2, dir: Vector2, col: Color, scale_mult: float = 1.0) -> void:
	# Hades-grade tapered luminous crescent blade smear ribbon + white-hot leading razor arc + directional sparks!
	if m.fx_layer == null or not is_instance_valid(m.fx_layer):
		return
	var ca: float = dir.angle()
	var outer_r: float = 46.0 * scale_mult
	var max_thick: float = 14.5 * scale_mult
	var segs: int = 14
	var outer_pts: Array[Vector2] = []
	var inner_pts: Array[Vector2] = []
	var core_pts := PackedVector2Array()
	for k in range(segs + 1):
		var t: float = float(k) / float(segs)
		var a: float = ca - 1.02 + 2.04 * t
		var taper: float = sin(t * PI) # Razor-pointed horns at tips, bold luminous belly at apex
		var r_out: float = outer_r * (0.94 + 0.08 * taper)
		var r_in: float = r_out - max_thick * pow(taper, 0.85)
		var nv := Vector2(cos(a), sin(a))
		outer_pts.append(origin_w + nv * r_out)
		inner_pts.append(origin_w + nv * r_in)
		core_pts.append(origin_w + nv * (r_out + 1.5))

	var poly_pts := PackedVector2Array()
	for p_o in outer_pts:
		poly_pts.append(p_o)
	for k2 in range(segs, -1, -1):
		poly_pts.append(inner_pts[k2])

	var ribbon := Polygon2D.new()
	ribbon.z_index = 45
	ribbon.polygon = poly_pts
	ribbon.color = Color(col.r, col.g, col.b, 0.64)
	if m.add_blend_mat != null:
		ribbon.material = m.add_blend_mat
	m.fx_layer.add_child(ribbon)

	var edge := Line2D.new()
	edge.z_index = 46
	edge.width = 2.8 * scale_mult
	edge.default_color = Color(1.0, 0.98, 0.90, 0.95)
	edge.points = core_pts
	if m.add_blend_mat != null:
		edge.material = m.add_blend_mat
	m.fx_layer.add_child(edge)

	# 5 tangential slash spark streaks flying off the blade rim
	for si in range(5):
		var st: float = 0.2 + float(si) * 0.15
		var sa: float = ca - 0.85 + 1.70 * st
		var s_base: Vector2 = origin_w + Vector2(cos(sa), sin(sa)) * outer_r
		var tangent := Vector2(-sin(sa), cos(sa)) * 18.0 + Vector2(cos(sa), sin(sa)) * 12.0
		var spk := Line2D.new()
		spk.z_index = 46
		spk.width = 1.8
		spk.default_color = Color(1.0, 0.96, 0.78, 0.88)
		spk.points = PackedVector2Array([s_base, s_base + tangent * 0.45])
		if m.add_blend_mat != null:
			spk.material = m.add_blend_mat
		m.fx_layer.add_child(spk)
		var stw := m.create_tween()
		stw.set_parallel(true)
		stw.tween_property(spk, "position", tangent * 0.8, 0.14).set_ease(Tween.EASE_OUT)
		stw.tween_property(spk, "modulate:a", 0.0, 0.14)
		stw.chain().tween_callback(spk.queue_free)

	var tw := m.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ribbon, "modulate:a", 0.0, 0.17).set_ease(Tween.EASE_OUT)
	tw.tween_property(edge, "modulate:a", 0.0, 0.14).set_ease(Tween.EASE_OUT)
	tw.tween_property(edge, "width", 0.6, 0.14)
	tw.chain().tween_callback(func():
		if is_instance_valid(ribbon): ribbon.queue_free()
		if is_instance_valid(edge): edge.queue_free()
	)

func _spawn_kick_cone_fx(origin_w: Vector2, dir: Vector2, scale_mult: float = 1.0, tint_col: Color = Color(1.0, 0.66, 0.24, 0.88)) -> void:
	# Dark Messiah Kick kinetic shock-cone: dual expanding shockwave chevrons (scaled up for Flying Drop-Kick!)
	if m.fx_layer == null or not is_instance_valid(m.fx_layer):
		return
	var ca: float = dir.angle()
	for wave_i in range(2):
		var arc := Line2D.new()
		arc.z_index = 45
		arc.width = (6.2 if wave_i == 0 else 3.6) * scale_mult
		arc.default_color = Color(tint_col.r, tint_col.g, tint_col.b, 0.90) if wave_i == 0 else Color(1.0, 0.96, 0.78, 0.86)
		if m.add_blend_mat != null:
			arc.material = m.add_blend_mat
		var pts := PackedVector2Array()
		var r0: float = (22.0 if wave_i == 0 else 14.0) * scale_mult
		for k in range(11):
			var t: float = float(k) / 10.0
			var a: float = ca - 0.72 + 1.44 * t
			pts.append(Vector2(cos(a), sin(a)) * r0)
		arc.points = pts
		arc.position = origin_w + Vector2(0.0, -4.0)
		m.fx_layer.add_child(arc)
		var push_v: Vector2 = dir * (44.0 if wave_i == 0 else 28.0) * scale_mult
		var tw := m.create_tween()
		tw.set_parallel(true)
		tw.tween_property(arc, "position", arc.position + push_v, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(arc, "scale", Vector2(1.55, 1.55), 0.16).set_ease(Tween.EASE_OUT)
		tw.tween_property(arc, "modulate:a", 0.0, 0.17).set_ease(Tween.EASE_OUT)
		tw.chain().tween_callback(arc.queue_free)

func _spawn_lobbed_spell_arc_fx(start_w: Vector2, end_w: Vector2, col: Color, kkind: String) -> void:
	# Crisp 0.13s parabolic lobbed flask / elemental orb / stone meteor arc + glowing ribbon trail + impact splash burst!
	if m.fx_layer == null or not is_instance_valid(m.fx_layer):
		return
	var dist: float = start_w.distance_to(end_w)
	var peak_h: float = clampf(dist * 0.26, 20.0, 62.0)
	var mid_w: Vector2 = (start_w + end_w) * 0.5 + Vector2(0.0, -peak_h)
	var dur: float = clampf(0.11 + dist / 2400.0, 0.11, 0.17)

	# Full luminous parabolic arc ribbon fading cleanly behind the lobbed flask/orb
	var trail := Line2D.new()
	trail.z_index = 44
	trail.width = 4.6 if kkind == "CONJURE_BOULDER" else 3.2
	trail.default_color = Color(col.r, col.g, col.b, 0.62)
	if m.add_blend_mat != null:
		trail.material = m.add_blend_mat
	var t_pts := PackedVector2Array()
	for i in range(13):
		var u: float = float(i) / 12.0
		var inv: float = 1.0 - u
		var pt: Vector2 = inv * inv * start_w + 2.0 * inv * u * mid_w + u * u * end_w
		t_pts.append(pt)
	trail.points = t_pts
	m.fx_layer.add_child(trail)

	# Glowing flying flask / meteor core racing along the quadratic Bezier!
	var orb := Node2D.new()
	orb.z_index = 46
	orb.position = start_w
	var core := Polygon2D.new()
	var cr: float = 7.5 if kkind == "CONJURE_BOULDER" else 5.0
	core.polygon = PackedVector2Array([Vector2(-cr, 0), Vector2(0, -cr), Vector2(cr, 0), Vector2(0, cr)])
	core.color = Color(1.0, 0.96, 0.88, 0.96) if kkind != "CONJURE_BOULDER" else Color("#a89b8a")
	if m.unshaded_mat != null:
		core.material = m.unshaded_mat
	orb.add_child(core)
	var halo := Sprite2D.new()
	halo.texture = m.light_tex
	halo.material = m.add_blend_mat
	halo.modulate = Color(col.r * 1.3, col.g * 1.3, col.b * 1.3, 0.72)
	halo.scale = Vector2(0.18, 0.18)
	orb.add_child(halo)
	m.fx_layer.add_child(orb)

	var tw := m.create_tween()
	tw.tween_method(func(u: float):
		if is_instance_valid(orb):
			var inv: float = 1.0 - u
			orb.position = inv * inv * start_w + 2.0 * inv * u * mid_w + u * u * end_w
			orb.rotation = u * TAU * 1.5
	, 0.0, 1.0, dur)
	tw.parallel().tween_property(trail, "modulate:a", 0.0, dur + 0.14).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func():
		if is_instance_valid(orb): orb.queue_free()
		if is_instance_valid(trail): trail.queue_free()
		if m.sfx != null and kkind in ["COAT_WET", "COAT_OIL", "COAT_ACID", "SMOKE_VEIL", "EXPLOSIVE_GAS_VENT"]:
			m.sfx.play_at("flask_shatter", end_w, -9.5)
		# Crisp expanding elemental splash ring at impact point!
		if m.fx_layer != null and is_instance_valid(m.fx_layer):
			var ring := Line2D.new()
			ring.z_index = 44
			ring.closed = true
			ring.width = 3.2
			ring.default_color = Color(col.r, col.g, col.b, 0.85)
			if m.add_blend_mat != null:
				ring.material = m.add_blend_mat
			var rpts := PackedVector2Array()
			for ri in range(14):
				var ra: float = TAU * float(ri) / 14.0
				rpts.append(Vector2(cos(ra) * 14.0, sin(ra) * 10.0))
			ring.points = rpts
			ring.position = end_w
			m.fx_layer.add_child(ring)
			var rtw := m.create_tween()
			rtw.set_parallel(true)
			rtw.tween_property(ring, "scale", Vector2(2.6, 2.4), 0.18).set_ease(Tween.EASE_OUT)
			rtw.tween_property(ring, "modulate:a", 0.0, 0.18).set_ease(Tween.EASE_OUT)
			rtw.chain().tween_callback(ring.queue_free)
	)

func _clear_projectiles() -> void:
	for pr in projectiles:
		var raw_pa: Variant = pr.get("stasis_arrow")
		if is_instance_valid(raw_pa):
			(raw_pa as Node).queue_free()
		var raw_n: Variant = pr.get("node")
		if is_instance_valid(raw_n):
			(raw_n as Node).queue_free()
	projectiles.clear()

# ==============================================================================
# Torvald Martial Combo Finishers (Universal 4-Button, 5-Pattern Payoffs)
# ==============================================================================

func _record_combo_event(event_tag: String, val: float, detail: String) -> void:
	if m != null and m.is_sandbox_mode and m.sandbox != null:
		m.sandbox.record_physics_event(event_tag, val, detail)

func _find_combo_target(pref_target: Dictionary, reach_px: float, min_dot: float = 0.15, allow_props: bool = true) -> Dictionary:
	var p: Dictionary = m.player_ent
	if p.is_empty():
		return {}
	var pw: Vector2 = p.get("wpos", _tile_center(p["pos"]))
	var k_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	if not pref_target.is_empty() and m.entities.has(pref_target) and int(pref_target.get("hp", 0)) > 0:
		var pw_t: Vector2 = pref_target.get("wpos", _tile_center(pref_target["pos"]))
		if pw.distance_to(pw_t) <= reach_px + 28.0:
			return pref_target
	var best: Dictionary = {}
	var best_score: float = -99999.0
	for ent in m.entities:
		if ent == p or int(ent.get("hp", 0)) <= 0:
			continue
		if not allow_props and ent.get("kind") != "MONSTER":
			continue
		if ent.get("kind") == "PROP" and m._is_immovable(ent):
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var to_e: Vector2 = ew - pw
		var dist: float = to_e.length()
		if dist > reach_px + float(ent.get("radius", 14.0)):
			continue
		var d_val: float = to_e.normalized().dot(k_dir) if dist > 14.0 else 1.0
		if d_val < min_dot:
			continue
		if absi(m._get_elev(p["pos"]) - m._get_elev(ent["pos"])) >= 2:
			continue
		if not _has_world_los(pw, ew):
			continue
		var sc: float = d_val * 120.0 - dist + (30.0 if ent.get("kind") == "MONSTER" else 0.0)
		if sc > best_score:
			best_score = sc
			best = ent
	return best

func execute_combo_shunt_punt(is_spell_infused: bool, spell_id: String) -> void:
	## Combo #1: FORGE SHUNT (LMB -> LMB -> E) / CATALYST PUNT (LMB -> RMB -> E)
	var p: Dictionary = m.player_ent
	if p.is_empty():
		return
	var pw: Vector2 = p.get("wpos", _tile_center(p["pos"]))
	var k_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	var dir_i := Vector2i(signi(int(round(k_dir.x))), signi(int(round(k_dir.y))))
	kick_cd = float(_pstat("kick_cd", KICK_COOLDOWN))
	if is_instance_valid(p.get("rig3d")):
		(p["rig3d"] as CharacterRig3D).face_vector(k_dir)
		(p["rig3d"] as CharacterRig3D).play_kick(dir_i)
	var fx_col: Color = Color("#38bdf8") if is_spell_infused else Color("#fbbf24")
	_spawn_kick_cone_fx(pw + Vector2(0.0, float(p.get("visual_elev_y", 0.0))), k_dir, 1.48, fx_col)
	var tgt: Dictionary = _find_combo_target({}, 136.0, 0.18, true)
	if tgt.is_empty():
		_active_swing_lock_t = 0.16
		if m.sfx != null:
			m.sfx.play_weapon_whoosh("MAUL", pw, 0.72)
		return
	var kin: Dictionary = compute_kick_kinematics(tgt, k_dir)
	var is_inertia_shunt: bool = is_spell_infused and (spell_id == "inertia_burst")
	var is_catalyst_punt: bool = is_spell_infused and not is_inertia_shunt
	var pi_shunt: Dictionary = _consume_inertia_for_active(30.0) if (is_inertia_shunt or not is_spell_infused) else {}
	var punt_spd: float = minf(maxf(float(kin["launch_spd"]) * 1.45 * float(pi_shunt.get("kb_mult", 1.0)), 560.0), float(kin["spd_cap"]))
	var punt_force: int = int(kin["force_lvl"]) + 1 + int(pi_shunt.get("force_bonus", 0))
	var pk: String = str(tgt.get("prop_kind", ""))
	tgt["launch_source"] = "INERTIA_SHUNT" if is_inertia_shunt else ("CATALYST_PUNT" if is_catalyst_punt else "FORGE_SHUNT")
	tgt["drop_kicked"] = true
	if pk == "OIL_CASK" or tgt.get("kind") == "MONSTER":
		tgt["vel_z"] = maxf(float(tgt.get("vel_z", 0.0)), 4.6)
		tgt["height_z"] = maxf(float(tgt.get("height_z", 0.0)), 0.20)
	if is_catalyst_punt and (spell_id.contains("fire") or str(m.surfaces.get(tgt["pos"], "")) in ["BURNING", "OIL"]):
		tgt["kick_elem"] = "FIRE"
	apply_impulse(tgt, k_dir * punt_spd, punt_force)
	var shunt_title: String = "INERTIA SHUNT" if is_inertia_shunt else ("CATALYST PUNT" if is_catalyst_punt else "FORGE SHUNT")
	var shunt_dmg: int = (6 if is_inertia_shunt else (5 if is_catalyst_punt else 4)) + int(pi_shunt.get("dmg_bonus", 0))
	if tgt.get("kind") == "MONSTER":
		var kael_ha_fs: bool = _is_overseer_kael(tgt) and bool(tgt.get("hyper_armor", false))
		if kael_ha_fs:
			shunt_dmg = maxi(1, int(round(float(shunt_dmg) * 0.45)))
		if not _is_overseer_kael(tgt):
			tgt["damaged_by_player_weapon"] = true
		m._damage_entity(tgt, shunt_dmg, fx_col, "%s -%d!" % [shunt_title, shunt_dmg], not kael_ha_fs)
		if int(tgt.get("hp", 0)) > 0 and not kael_ha_fs:
			apply_poise_damage(tgt, (14.0 if is_inertia_shunt else 10.0) * float(pi_shunt.get("poise_mult", 1.0)), k_dir)
	if not is_inertia_shunt:
		_add_inertia_burst(15.0, 0.70)
	shave_active_rmb_cooldown(0.65)
	var ev_tag: String = "INERTIA_SHUNT" if is_inertia_shunt else ("CATALYST_PUNT" if is_catalyst_punt else "FORGE_SHUNT")
	m.combo.register_link(shunt_title + "!")
	_record_combo_event(ev_tag, punt_spd, str(tgt.get("name", "Target")))
	if m.sfx != null:
		m.sfx.play_combo_finisher("COMBO_SHUNT_PUNT", "PERFECT" if is_spell_infused else "GOOD", pw + k_dir * 28.0, spell_id)
	m.trigger_hitstop(0.042)
	m.trigger_directional_camera_impulse(k_dir, 5.4)
	m._spawn_hit_sparks(tgt["pos"], fx_col, 18)
	m._spawn_popup(tgt["pos"], ("⚡ " if is_spell_infused else "💥 ") + shunt_title + "!", fx_col)

func arm_combo_anvil_drop_plunge(_grade: String) -> void:
	## Combo #2 (Mid-Air Commit): Space -> [Apex Flash] -> LMB accelerates Torvald downward Maul-first!
	var p: Dictionary = m.player_ent
	if p.is_empty():
		return
	player_arc_vel_z = minf(player_arc_vel_z, -9.4)
	melee_cd = float(_pstat("melee_cd", MELEE_COOLDOWN)) * 0.85
	var dir_i := Vector2i(signi(int(round(aim_dir.x))), signi(int(round(aim_dir.y))))
	if is_instance_valid(p.get("rig3d")):
		(p["rig3d"] as CharacterRig3D).face_vector(aim_dir)
		(p["rig3d"] as CharacterRig3D).play_attack(dir_i)
	if m.sfx != null:
		m.sfx.play_weapon_whoosh("MAUL", p.get("wpos", _tile_center(p["pos"])), 0.90)

func execute_combo_anvil_drop_touchdown(grade: String) -> void:
	## Combo #2 (Touchdown Payoff): 1.65-tile seismic stagger ring + conserved liquid splash / ember spark!
	var p: Dictionary = m.player_ent
	if p.is_empty():
		return
	var pp: Vector2i = p["pos"]
	var pw: Vector2 = p.get("wpos", _tile_center(pp))
	var is_perf: bool = (grade == "PERFECT")
	var rad_tiles: float = 1.80 if is_perf else 1.55
	var max_px: float = rad_tiles * TILE_SIZE
	var shock_dmg: int = 8 if is_perf else 6
	var hit_cnt: int = 0
	for ent in m.entities.duplicate():
		if ent == p or int(ent.get("hp", 0)) <= 0:
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var dist: float = ew.distance_to(pw)
		if dist > max_px:
			continue
		if _has_blast_cover_between(pp, ent["pos"]):
			continue
		var out_dir: Vector2 = (ew - pw).normalized() if dist > 4.0 else aim_dir
		if ent.get("kind") == "MONSTER":
			hit_cnt += 1
			ent["knockdown_timer"] = maxf(float(ent.get("knockdown_timer", 0.0)), 0.52 if is_perf else 0.36)
			var arm_a: int = _get_effective_enemy_armor(ent)
			var d_fin: int = maxi(2, shock_dmg - int(arm_a / 2))
			ent["damaged_by_player_weapon"] = true
			m._damage_entity(ent, d_fin, Color("#f59e0b"), "⚒ ANVIL DROP -%d!" % d_fin, is_perf)
			if int(ent.get("hp", 0)) > 0:
				apply_impulse(ent, out_dir * (310.0 if is_perf else 245.0), 4)
		elif ent.get("kind") == "PROP" and not m._is_immovable(ent):
			hit_cnt += 1
			apply_impulse(ent, out_dir * 290.0, 4)
	# Conserved center-tile liquid splash outward (1 unit per orthogonal neighbor while center retains >= 1)
	var center_surf: String = str(m.surfaces.get(pp, ""))
	if center_surf in ["WET", "OIL", "ACID"]:
		var c_vol: int = int(m.liquid_volume.get(pp, 0))
		for od in _NAV_DIRS_4:
			if c_vol < 2:
				break
			var np: Vector2i = pp + od
			if np.x <= 0 or np.y <= 0 or np.x >= m.map_w - 1 or np.y >= m.map_h - 1:
				continue
			if m.walls.has(np) or m.chasms.has(np) or (m.doors.has(np) and not bool(m.doors[np].get("open", false))):
				continue
			var n_surf: String = str(m.surfaces.get(np, ""))
			if n_surf == "" or n_surf == center_surf:
				c_vol -= 1
				m.liquid_volume[pp] = c_vol
				m.surfaces[np] = center_surf
				m.liquid_volume[np] = int(m.liquid_volume.get(np, 0)) + 1
				m._set_surface(pp, center_surf)
				m._set_surface(np, center_surf)
				m._refresh_surface_neighbors(np)
	apply_blast_wave_3d(pp, rad_tiles, 240.0, {"player_wave_done": true}, false)
	if is_perf:
		# PERFECT Anvil Drop strikes Forge Sparks that ignite Oil or Explosive Gas at impact!
		for dy_a in range(-1, 2):
			for dx_a in range(-1, 2):
				var sp_t: Vector2i = pp + Vector2i(dx_a, dy_a)
				if m.air_gases.has(sp_t):
					m._detonate_explosive_gas(sp_t, 12)
				elif str(m.surfaces.get(sp_t, "")) == "OIL" or m.oil_slick.has(sp_t) or m.oil_film.has(sp_t):
					m._ignite_connected_oil(sp_t, 12)
	_add_inertia_burst(18.0, 0.70)
	if hit_cnt > 0:
		shave_active_rmb_cooldown(0.55)
	m.combo.register_link("ANVIL DROP!")
	if m.wow != null:
		m.wow.on_explosion_or_blast(pp, 2, false, true)
	_record_combo_event("ANVIL_DROP", float(hit_cnt), grade)
	if m.sfx != null:
		m.sfx.play_combo_finisher("COMBO_ANVIL_DROP", grade, pw)
	m._spawn_shockwave(pp, 145.0, Color(0.98, 0.72, 0.22, 0.68), 0.018)
	m._spawn_hit_sparks(pp, Color("#fde047") if is_perf else Color("#f59e0b"), 20 if is_perf else 12)
	m._spawn_popup(pp, "⚒ ANVIL DROP! (★ PERFECT)" if is_perf else "⚒ ANVIL DROP!", Color("#fde047") if is_perf else Color("#f59e0b"))
	m.shake_strength = maxf(m.shake_strength, 6.2 if is_perf else 4.8)
	if is_perf and m.diorama_3d != null and m.diorama_3d.has_method("trigger_pre_impact_dip"):
		m.diorama_3d.call("trigger_pre_impact_dip", 0.016)
	m.trigger_hitstop(0.048 if is_perf else 0.032)
	m.alert_noise_grid(pp, 8.0)

func execute_combo_siege_breaker(grade: String) -> void:
	## Combo #3: SIEGE-BREAKER (E -> [Pause Flash] -> LMB) — Shatters Shield-Warden frontal guard, -3 Armor Crack, breaches Cracked Walls!
	var p: Dictionary = m.player_ent
	if p.is_empty():
		return
	var pp: Vector2i = p["pos"]
	var pw: Vector2 = p.get("wpos", _tile_center(pp))
	var is_perf: bool = (grade == "PERFECT")
	var k_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	var dir_i := Vector2i(signi(int(round(k_dir.x))), signi(int(round(k_dir.y))))
	var reach_sb: float = float(_pstat("melee_reach", MELEE_REACH)) + 16.0
	melee_cd = float(_pstat("melee_cd", MELEE_COOLDOWN))
	if is_instance_valid(p.get("rig3d")):
		(p["rig3d"] as CharacterRig3D).face_vector(k_dir)
		(p["rig3d"] as CharacterRig3D).play_attack(dir_i)
	_spawn_cleave_arc_fx(pw + Vector2(0.0, float(p.get("visual_elev_y", 0.0))), k_dir, Color("#f97316"), 1.45)
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_melee_slash_3d(pw, k_dir, Color("#f97316"), 1.45)
	var hit_any_sb: bool = false
	var base_raw: int = 5 + int(p.get("str_bonus", 6)) + int(_pstat("melee_dmg_bonus", 4))
	var mult_sb: float = 1.95 if is_perf else 1.60
	for ent in m.entities.duplicate():
		if ent == p or int(ent.get("hp", 0)) <= 0:
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var to_e: Vector2 = ew - pw
		var dist: float = to_e.length()
		if dist > reach_sb + float(ent.get("radius", 14.0)):
			continue
		if dist > 16.0 and to_e.normalized().dot(k_dir) < 0.24:
			continue
		if absi(m._get_elev(pp) - m._get_elev(ent["pos"])) >= 2 or not _has_world_los(pw, ew):
			continue
		if ent.get("kind") == "MONSTER":
			hit_any_sb = true
			var broke_guard: bool = ent.has("shield_dir")
			if broke_guard and m.sfx != null:
				m.sfx.play_cue("shield_shatter", ew, {"spatial": true, "force": true, "elev_delta": _elev_delta_from_player(ent["pos"])})
			# Apply 5.0s -3 Armor Crack BEFORE computing damage & bypass Shield-Warden frontal deflection!
			ent["armor_crack_timer"] = maxf(float(ent.get("armor_crack_timer", 0.0)), 5.0)
			ent["temp_armor_shred"] = 3
			ent["windup_timer"] = 0.0
			ent["combat_phase"] = "RECOVERY"
			ent["recovery_timer"] = maxf(float(ent.get("recovery_timer", 0.0)), 1.15 if broke_guard else 0.75)
			if is_instance_valid(ent.get("rig3d")):
				(ent["rig3d"] as CharacterRig3D).stop_windup()
			var eff_arm: int = _get_effective_enemy_armor(ent)
			var sb_dmg: int = maxi(3, int(round(float(base_raw) * mult_sb)) - eff_arm)
			var pop_lbl: String = ("🛡 GUARD SHATTER -%d! (-3 ARM)" if broke_guard else "🔨 SIEGE-BREAKER -%d! (-3 ARM)") % sb_dmg
			ent["damaged_by_player_weapon"] = true
			ent["combat_soot"] = minf(1.0, float(ent.get("combat_soot", 0.0)) + 0.30)
			ent["combat_ember_grime"] = minf(1.0, float(ent.get("combat_ember_grime", 0.0)) + 0.35)
			m._damage_entity(ent, sb_dmg, Color("#fde047") if is_perf else Color("#f97316"), pop_lbl, true)
			_trigger_rig_impact_recoil(ent.get("rig3d"), k_dir, 1.35 if is_perf else 1.15)
			if int(ent.get("hp", 0)) > 0:
				ent["knockdown_timer"] = maxf(float(ent.get("knockdown_timer", 0.0)), 0.55)
				apply_impulse(ent, k_dir * (340.0 if is_perf else 275.0), 5)
		elif ent.get("kind") == "PROP":
			hit_any_sb = true
			if str(ent.get("prop_kind", "")) == "CRUMBLING_PILLAR":
				m._collapse_pillar(ent, dir_i if dir_i != Vector2i.ZERO else Vector2i(1, 0))
			elif m.destruct != null:
				m.destruct.damage_prop(ent, 28, "HEAVY_KINETIC", dir_i)
	# Breach Cracked Walls or deal 60 heavy masonry damage to walls/barred doors in frontal cleave!
	for d_chk in [38.0, 56.0]:
		var w_tp: Vector2i = _world_to_tile(pw + k_dir * d_chk)
		if m.walls.has(w_tp):
			hit_any_sb = true
			if str(m.walls.get(w_tp, "")) == "CRACKED_WALL":
				m._breach_cracked_wall(w_tp)
				m.combo.register_link("SIEGE BREACH!")
			elif m.destruct != null:
				m.destruct.damage_wall_at(w_tp, 60, "HEAVY_KINETIC", dir_i)
			break
		elif m.doors.has(w_tp) and not bool(m.doors[w_tp].get("open", false)):
			hit_any_sb = true
			m.doors[w_tp]["barred"] = false
			m._toggle_door(w_tp, true)
			break
	if hit_any_sb:
		_add_inertia_burst(20.0, 0.70)
		shave_active_rmb_cooldown(1.0)
		m.combo.register_link("SIEGE-BREAKER!")
		_record_combo_event("SIEGE_BREAKER", 1.0, grade)
		m._spawn_hit_sparks(_world_to_tile(pw + k_dir * 38.0), Color("#fde047"), 22)
		_spawn_impact_flash_55ms_at(pw + k_dir * 38.0, 3.8, 0.95)
		_spawn_directional_spark_fan_at(pw + k_dir * 38.0, k_dir, 18, true, 0.95)
		if _get_player_weapon_cat() == "MAUL" and (_is_iron_deck_surface_at(pw) or _is_iron_deck_surface_at(pw + k_dir * 38.0)):
			_spawn_maul_scrape_sparks_trace(pw + k_dir * 12.0, pw + k_dir * 52.0, 12)
		_trigger_rig_impact_recoil(p.get("rig3d"), -k_dir, 1.30)
		m.trigger_directional_camera_impulse(k_dir, 6.4)
		if is_perf and m.diorama_3d != null and m.diorama_3d.has_method("trigger_pre_impact_dip"):
			m.diorama_3d.call("trigger_pre_impact_dip", 0.016)
		m.trigger_hitstop(0.052)
		m.alert_noise_grid(pp, 7.5)
	else:
		# Honest heavy whiff commitment (0.38s vulnerability window)
		_active_swing_lock_t = 0.38
		_last_swing_verb = "HEAVY_MELEE"

func execute_combo_furnace_cyclone(grade: String) -> void:
	## Combo #4: FURNACE CYCLONE (LMB -> LMB -> [Pause Flash] -> LMB) — 360° 92px cleave + 3-tile frontal boot-element spray!
	var p: Dictionary = m.player_ent
	if p.is_empty():
		return
	var pp: Vector2i = p["pos"]
	var pw: Vector2 = p.get("wpos", _tile_center(pp))
	var is_perf: bool = (grade == "PERFECT")
	var k_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	var dir_i := Vector2i(signi(int(round(k_dir.x))), signi(int(round(k_dir.y))))
	melee_cd = float(_pstat("melee_cd", MELEE_COOLDOWN)) * 1.05
	if is_instance_valid(p.get("rig3d")):
		(p["rig3d"] as CharacterRig3D).face_vector(k_dir)
		(p["rig3d"] as CharacterRig3D).play_attack(dir_i)
	# Spawn 360° dual-arc cleave visual
	_spawn_cleave_arc_fx(pw + Vector2(0.0, float(p.get("visual_elev_y", 0.0))), k_dir, Color("#fb923c"), 1.35)
	_spawn_cleave_arc_fx(pw + Vector2(0.0, float(p.get("visual_elev_y", 0.0))), -k_dir, Color("#fbbf24"), 1.30)
	if m.diorama_3d != null and m.diorama_3d.active:
		m.diorama_3d.spawn_melee_slash_3d(pw, k_dir, Color("#fb923c"), 1.35)
		m.diorama_3d.spawn_melee_slash_3d(pw, -k_dir, Color("#fbbf24"), 1.30)
	if _get_player_weapon_cat() == "MAUL" and (_is_iron_deck_surface_at(pw) or _is_iron_deck_surface_at(pw + k_dir * 36.0)):
		var side_c := Vector2(-k_dir.y, k_dir.x)
		_spawn_maul_scrape_sparks_trace(pw + k_dir * 26.0 - side_c * 26.0, pw - k_dir * 26.0 + side_c * 26.0, 12)
	var hit_cnt_c: int = 0
	var cyc_rad: float = 96.0 if is_perf else 88.0
	var base_c_dmg: int = 6 + int(p.get("str_bonus", 6)) + int(_pstat("melee_dmg_bonus", 4))
	for ent in m.entities.duplicate():
		if ent == p or int(ent.get("hp", 0)) <= 0:
			continue
		var ew: Vector2 = ent.get("wpos", _tile_center(ent["pos"]))
		var dist: float = ew.distance_to(pw)
		if dist > cyc_rad + float(ent.get("radius", 14.0)):
			continue
		if absi(m._get_elev(pp) - m._get_elev(ent["pos"])) >= 2 or not _has_world_los(pw, ew):
			continue
		var rad_dir: Vector2 = (ew - pw).normalized() if dist > 4.0 else k_dir
		if ent.get("kind") == "MONSTER":
			hit_cnt_c += 1
			var c_arm: int = _get_effective_enemy_armor(ent)
			var c_dmg: int = maxi(2, int(round(float(base_c_dmg) * (1.30 if is_perf else 1.10))) - c_arm)
			var kael_ha_fc: bool = _is_overseer_kael(ent) and bool(ent.get("hyper_armor", false))
			if kael_ha_fc:
				c_dmg = maxi(1, int(round(float(c_dmg) * 0.45)))
			ent["damaged_by_player_weapon"] = true
			m._damage_entity(ent, c_dmg, Color("#94a3b8") if kael_ha_fc else Color("#fb923c"), ("🛡 CRUST -%d" if kael_ha_fc else "🌪 CYCLONE -%d!") % c_dmg, is_perf and not kael_ha_fc)
			if int(ent.get("hp", 0)) > 0 and not kael_ha_fc:
				apply_impulse(ent, rad_dir * (315.0 if is_perf else 255.0), 4)
		elif ent.get("kind") == "PROP" and not m._is_immovable(ent):
			hit_cnt_c += 1
			apply_impulse(ent, rad_dir * 290.0, 4)
	# Centrifugal 3-tile frontal spray of Torvald's boot surface (OIL / WET / ACID / BURNING) or PERFECT Forge Embers!
	var boot_surf: String = str(m.surfaces.get(pp, ""))
	var surf_src_tile: Vector2i = pp
	if not (boot_surf in ["OIL", "WET", "ACID", "BURNING"]):
		for nd in _NAV_DIRS_4:
			var s_adj: String = str(m.surfaces.get(pp + nd, ""))
			if s_adj in ["OIL", "WET", "ACID", "BURNING"]:
				boot_surf = s_adj
				surf_src_tile = pp + nd
				break
	var perp := Vector2(-k_dir.y, k_dir.x)
	var arc_tiles: Array[Vector2i] = []
	for off_v in [k_dir * 52.0, k_dir * 50.0 + perp * 44.0, k_dir * 50.0 - perp * 44.0]:
		var atp: Vector2i = _world_to_tile(pw + off_v)
		if atp != pp and not arc_tiles.has(atp) and atp.x > 0 and atp.y > 0 and atp.x < m.map_w - 1 and atp.y < m.map_h - 1:
			if not m.walls.has(atp) and not m.chasms.has(atp) and not (m.doors.has(atp) and not bool(m.doors[atp].get("open", false))):
				arc_tiles.append(atp)
	var sprayed_any: bool = false
	if boot_surf in ["OIL", "WET", "ACID"]:
		for atp in arc_tiles:
			var cur_s: String = str(m.surfaces.get(atp, ""))
			if cur_s != "" and cur_s != boot_surf:
				continue
			var src_v: int = int(m.liquid_volume.get(surf_src_tile, 0))
			if src_v >= 2:
				m.liquid_volume[surf_src_tile] = src_v - 1
				m.surfaces[atp] = boot_surf
				m.liquid_volume[atp] = int(m.liquid_volume.get(atp, 0)) + 1
				m._set_surface(surf_src_tile, boot_surf)
				m._set_surface(atp, boot_surf)
				m._refresh_surface_neighbors(atp)
				sprayed_any = true
			elif boot_surf == "OIL":
				m.oil_film[atp] = maxi(int(m.oil_film.get(atp, 0)), 4)
				sprayed_any = true
			elif boot_surf == "WET":
				m.wet_film[atp] = maxi(int(m.wet_film.get(atp, 0)), 4)
				sprayed_any = true
		if is_perf and boot_surf == "OIL" and not arc_tiles.is_empty():
			m._ignite_connected_oil(arc_tiles[0], 12)
	elif boot_surf == "BURNING":
		for atp in arc_tiles:
			if str(m.surfaces.get(atp, "")) != "WET":
				m._set_surface(atp, "BURNING")
				m.burn_fuel_timers[atp] = maxi(int(m.burn_fuel_timers.get(atp, 0)), 2)
				sprayed_any = true
	elif is_perf:
		# Dry-ground PERFECT Cyclone scrapes Forge Sparks across the 3 frontal tiles to ignite Oil/Gas!
		for atp in arc_tiles:
			if m.air_gases.has(atp):
				m._detonate_explosive_gas(atp, 12)
				sprayed_any = true
			elif str(m.surfaces.get(atp, "")) == "OIL" or m.oil_slick.has(atp) or m.oil_film.has(atp):
				m._ignite_connected_oil(atp, 12)
				sprayed_any = true
	if hit_cnt_c > 0 or sprayed_any:
		_add_inertia_burst(22.0, 0.70)
		shave_active_rmb_cooldown(0.75)
		m.combo.register_link("FURNACE CYCLONE!")
		_record_combo_event("FURNACE_CYCLONE", float(hit_cnt_c), boot_surf if boot_surf != "" else grade)
		m._spawn_shockwave(pp, 128.0, Color(0.98, 0.56, 0.22, 0.62), 0.016)
		m._spawn_hit_sparks(pp, Color("#fb923c"), 18)
		m.shake_strength = maxf(m.shake_strength, 5.2)
		if is_perf and m.diorama_3d != null and m.diorama_3d.has_method("trigger_pre_impact_dip"):
			m.diorama_3d.call("trigger_pre_impact_dip", 0.016)
		m.trigger_hitstop(0.044)
	else:
		_active_swing_lock_t = 0.34
		_last_swing_verb = "HEAVY_MELEE"
	m.alert_noise_grid(pp, 7.5)

func execute_combo_skyhook_pop_kick(pref_target: Dictionary) -> Dictionary:
	## Combo #5 Step 3 (LMB -> E -> SPACE): Skyhook Chase pops the Slag-Branded target airborne into Torvald's jump arc!
	var p: Dictionary = m.player_ent
	if p.is_empty():
		return {}
	var tgt: Dictionary = _find_combo_target(pref_target, 168.0, -0.15, false)
	if tgt.is_empty():
		return {}
	var pw: Vector2 = p.get("wpos", _tile_center(p["pos"]))
	var ew: Vector2 = tgt.get("wpos", _tile_center(tgt["pos"]))
	var k_dir: Vector2 = (ew - pw).normalized() if ew.distance_to(pw) > 6.0 else aim_dir
	# Pull/hoist target into close aerial juggle window in front of Torvald so Apex Dunk/Meteor/Overcast always connects!
	if ew.distance_to(pw) > 68.0:
		var hoist_w: Vector2 = pw + k_dir * 54.0
		var hoist_tp: Vector2i = _world_to_tile(hoist_w)
		if not m.walls.has(hoist_tp) and not m.chasms.has(hoist_tp):
			tgt["wpos"] = hoist_w
			tgt["pos"] = hoist_tp
	if float(tgt.get("teeter_timer", 0.0)) > 0.0 and m.wow != null:
		m.wow.on_ledge_teeter(tgt, false)
	tgt["teeter_timer"] = 0.0
	tgt["vel"] = k_dir * 72.0
	tgt["vel_z"] = 6.6
	tgt["height_z"] = maxf(float(tgt.get("height_z", 0.0)), 0.32)
	tgt["slag_brand_timer"] = 3.0
	tgt["windup_timer"] = 0.0
	if is_instance_valid(tgt.get("rig3d")):
		(tgt["rig3d"] as CharacterRig3D).stop_windup()
	_add_inertia_burst(12.0, 0.70)
	m.combo.register_link("SKYHOOK LAUNCH!")
	if m.sfx != null:
		m.sfx.play_at("combo_skyhook_pop", tgt.get("wpos", ew), -4.5)
	m._spawn_hit_sparks(tgt["pos"], Color("#fde047"), 14)
	return tgt

func execute_combo_skyhook_dunk(pref_target: Dictionary, grade: String) -> void:
	## Combo #5 Branch A (Apex LMB): SKYHOOK DUNK — Spikes airborne foe into chasms/lower floors bypassing LEDGE TEETER!
	var p: Dictionary = m.player_ent
	if p.is_empty():
		return
	var pw: Vector2 = p.get("wpos", _tile_center(p["pos"]))
	var is_perf: bool = (grade == "PERFECT")
	var k_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	var dir_i := Vector2i(signi(int(round(k_dir.x))), signi(int(round(k_dir.y))))
	melee_cd = float(_pstat("melee_cd", MELEE_COOLDOWN))
	if is_instance_valid(p.get("rig3d")):
		(p["rig3d"] as CharacterRig3D).face_vector(k_dir)
		(p["rig3d"] as CharacterRig3D).play_attack(dir_i)
	var tgt: Dictionary = _find_combo_target(pref_target, 126.0, -0.10, true)
	if tgt.is_empty():
		return
	tgt["drop_kicked"] = true
	tgt["launch_source"] = "SKYHOOK_DUNK"
	tgt["vel_z"] = -10.5
	var dunk_spd: float = 540.0 if is_perf else 450.0
	apply_impulse(tgt, k_dir * dunk_spd, 6)
	if tgt.get("kind") == "MONSTER":
		var base_d: int = 8 + int(p.get("str_bonus", 6)) - int(_get_effective_enemy_armor(tgt) / 2)
		var dunk_dmg: int = maxi(4, int(round(float(base_d) * (1.40 if is_perf else 1.25))))
		tgt["damaged_by_player_weapon"] = true
		m._damage_entity(tgt, dunk_dmg, Color("#fde047"), "⬇ SKYHOOK DUNK -%d! (▲ HIGH GROUND)" % dunk_dmg, true)
	_add_inertia_burst(25.0, 0.70)
	shave_active_rmb_cooldown(0.85)
	m.combo.register_link("SKYHOOK DUNK!")
	if m.wow != null:
		m.wow.on_explosion_or_blast(tgt["pos"] as Vector2i, 2, false, true)
	_record_combo_event("SKYHOOK_DUNK", dunk_spd, grade)
	m._spawn_hit_sparks(tgt["pos"], Color("#fde047"), 22)
	if is_perf and m.diorama_3d != null and m.diorama_3d.has_method("trigger_pre_impact_dip"):
		m.diorama_3d.call("trigger_pre_impact_dip", 0.016)
	m.trigger_hitstop(0.052)
	m.trigger_directional_camera_impulse(k_dir, 6.2)

func execute_combo_skyhook_meteor(pref_target: Dictionary, grade: String) -> void:
	## Combo #5 Branch B (Apex E): CRUCIBLE METEOR — 780 px/s overpenetrating Slag-Brand human cannonball!
	var p: Dictionary = m.player_ent
	if p.is_empty():
		return
	var pw: Vector2 = p.get("wpos", _tile_center(p["pos"]))
	var is_perf: bool = (grade == "PERFECT")
	var k_dir: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	var dir_i := Vector2i(signi(int(round(k_dir.x))), signi(int(round(k_dir.y))))
	kick_cd = float(_pstat("kick_cd", KICK_COOLDOWN))
	if is_instance_valid(p.get("rig3d")):
		(p["rig3d"] as CharacterRig3D).face_vector(k_dir)
		(p["rig3d"] as CharacterRig3D).play_kick(dir_i)
	var tgt: Dictionary = _find_combo_target(pref_target, 126.0, -0.10, true)
	if tgt.is_empty():
		return
	var met_spd: float = 780.0 if is_perf else 660.0
	tgt["drop_kicked"] = true
	tgt["overpenetrate"] = true
	tgt["slag_meteor_active"] = true
	tgt["launch_source"] = "CRUCIBLE_METEOR"
	tgt["vel_z"] = maxf(float(tgt.get("vel_z", 0.0)), 2.2)
	if is_perf:
		tgt["kick_elem"] = "FIRE"
	apply_impulse(tgt, k_dir * met_spd, 7)
	if tgt.get("kind") == "MONSTER":
		if not _is_overseer_kael(tgt):
			tgt["damaged_by_player_weapon"] = true
		m._damage_entity(tgt, 6, Color("#f97316"), "☄ CRUCIBLE METEOR -6!", true)
	_add_inertia_burst(30.0, 0.75)
	shave_active_rmb_cooldown(0.85)
	m.combo.register_link("CRUCIBLE METEOR!")
	_record_combo_event("CRUCIBLE_METEOR", met_spd, grade)
	m._spawn_hit_sparks(tgt["pos"], Color("#f97316"), 24)
	if is_perf and m.diorama_3d != null and m.diorama_3d.has_method("trigger_pre_impact_dip"):
		m.diorama_3d.call("trigger_pre_impact_dip", 0.016)
	m.trigger_hitstop(0.055)
	m.trigger_directional_camera_impulse(k_dir, 6.6)

func _detonate_slag_meteor_impact(meteor_ent: Dictionary, impact_tile: Vector2i) -> void:
	meteor_ent["slag_meteor_active"] = false
	meteor_ent["overpenetrate"] = false
	var imp_w: Vector2 = _tile_center(impact_tile)
	var rad_px: float = 1.85 * TILE_SIZE
	for other in m.entities.duplicate():
		if other == m.player_ent or int(other.get("hp", 0)) <= 0:
			continue
		if other.get("kind") != "MONSTER":
			continue
		var ow: Vector2 = other.get("wpos", _tile_center(other["pos"]))
		if ow.distance_to(imp_w) <= rad_px:
			if not _is_overseer_kael(other):
				other["damaged_by_player_weapon"] = true
			m._damage_entity(other, 7, Color("#fb923c"), "💥 SLAG BLAST -7!", true)
	if m.air_gases.has(impact_tile):
		m._detonate_explosive_gas(impact_tile, 12)
	elif str(m.surfaces.get(impact_tile, "")) == "OIL" or m.oil_slick.has(impact_tile) or m.oil_film.has(impact_tile):
		m._ignite_connected_oil(impact_tile, 12)
	apply_blast_wave_3d(impact_tile, 1.85, 290.0, {"player_wave_done": true}, true)
	m.combo.register_link("SLAG METEOR BLAST!")
	if m.wow != null:
		m.wow.on_explosion_or_blast(impact_tile, 2, true, true)
	_record_combo_event("SLAG_METEOR_BLAST", 1.85, str(impact_tile))
	if m.sfx != null:
		m.sfx.play_cue("boom", imp_w, {"spatial": true, "pitch_mult": 0.84, "elev_delta": _elev_delta_from_player(impact_tile)})
	m._spawn_shockwave(impact_tile, 150.0, Color(1.0, 0.52, 0.16, 0.72), 0.018)
	m._spawn_hit_sparks(impact_tile, Color("#fde047"), 20)
	m.shake_strength = maxf(m.shake_strength, 6.2)

func execute_combo_skyhook_overcast(pref_target: Dictionary, grade: String) -> bool:
	## Combo #5 Branch C (Apex RMB): SKYHOOK OVERCAST — Aerial High-Ground spell cast (-45% CD, PERFECT punches <2.0s CD)!
	ensure_valid_rmb_binding(true)
	if rmb_ability.is_empty():
		return false
	var ab: Dictionary = rmb_ability
	var is_b: bool = rmb_is_belt
	var aid: String = str(ab.get("id", ""))
	var is_perf: bool = (grade == "PERFECT")
	if not is_b and ability_cd_sec.has(aid):
		var rem: float = float(ability_cd_sec[aid])
		if is_perf and rem <= 2.05:
			ability_cd_sec.erase(aid)
		elif rem > 0.05:
			return false
	var tgt: Dictionary = _find_combo_target(pref_target, 160.0, -0.25, true)
	if not tgt.is_empty():
		aim_world = tgt.get("wpos", _tile_center(tgt["pos"]))
		var pw: Vector2 = m.player_ent.get("wpos", _tile_center(m.player_ent["pos"]))
		if aim_world.distance_to(pw) > 4.0:
			aim_dir = (aim_world - pw).normalized()
	var prev_casts: int = m.spells_cast
	cast_ability_instant(ab, is_b)
	if m.spells_cast <= prev_casts and not is_b:
		return false
	if not is_b:
		discount_spell_cooldown_fraction(aid, 0.45)
	if not tgt.is_empty() and tgt.get("kind") == "MONSTER" and int(tgt.get("hp", 0)) > 0:
		var bonus_o: int = 6 if is_perf else 4
		if not _is_overseer_kael(tgt):
			tgt["damaged_by_player_weapon"] = true
		m._damage_entity(tgt, bonus_o, Color("#38bdf8"), "⚡ OVERCAST SURGE -%d! (▲ HIGH GROUND)" % bonus_o, true)
	_add_inertia_burst(20.0, 0.70)
	m.combo.register_link("SKYHOOK OVERCAST!")
	_record_combo_event("SKYHOOK_OVERCAST", 1.0, aid)
	m._spawn_popup(m.player_ent["pos"], "⚡ SKYHOOK OVERCAST! (-45% CD)", Color("#38bdf8"))
	return true

func engage_pullout_wasd_latch(override_world_vec: Vector2 = Vector2.ZERO, override_raw_key: Vector2 = Vector2.ZERO) -> void:
	var wv: Vector2 = override_world_vec if override_world_vec.length_squared() > 0.001 else _last_step_world_move_vec
	var rk: Vector2 = override_raw_key if override_raw_key.length_squared() > 0.001 else _last_step_raw_move_key
	if wv.length_squared() <= 0.001 or rk.length_squared() <= 0.001:
		clear_wasd_latch()
		return
	_wasd_latch_timer = 0.25
	_wasd_latch_world_vec = wv.normalized()
	_wasd_latch_raw_key = rk.normalized()

func clear_wasd_latch() -> void:
	_wasd_latch_timer = 0.0
	_wasd_latch_world_vec = Vector2.ZERO
	_wasd_latch_raw_key = Vector2.ZERO

func is_wasd_latch_active() -> bool:
	return _wasd_latch_timer > 0.0 and _wasd_latch_world_vec.length_squared() > 0.001

func get_wasd_latch_world_vec() -> Vector2:
	return _wasd_latch_world_vec if is_wasd_latch_active() else Vector2.ZERO

func get_fp_reticle_magnet_deg() -> float:
	return _fp_magnet_deg

func get_fp_magnet_target() -> Dictionary:
	return _fp_magnet_target

func get_fp_chasm_edge_warning() -> float:
	return _fp_chasm_edge_warn

func evaluate_fp_reticle_magnetism(p_wpos: Vector2, base_dir: Vector2, attunement_override: float = -1.0) -> Dictionary:
	var base_n: Vector2 = base_dir.normalized() if base_dir.length_squared() > 0.0001 else Vector2(0.0, -1.0)
	if m == null:
		return {"dir": base_n, "deg": 0.0, "target": {}}
	var att_u: float = attunement_override
	if att_u < 0.0:
		if m.diorama_3d != null and m.diorama_3d.has_method("get_view_attunement"):
			att_u = float(m.diorama_3d.call("get_view_attunement"))
		elif m.has_method("get_view_attunement"):
			att_u = float(m.call("get_view_attunement"))
		else:
			att_u = 1.0
	if att_u < 0.65:
		return {"dir": base_n, "deg": 0.0, "target": {}}
	var candidates: Array = []
	for ch_mg in m.chandeliers:
		if bool(ch_mg.get("dropped", false)):
			continue
		if ch_mg.has("winch_pos"):
			candidates.append({"kind": "RIGGING_WINCH", "pos": ch_mg["winch_pos"], "wpos": _tile_center(ch_mg["winch_pos"])})
		if ch_mg.has("pos"):
			candidates.append({"kind": "CHANDELIER_DROP", "pos": ch_mg["pos"], "wpos": _tile_center(ch_mg["pos"])})
	for wh_p in m.wall_hazards.keys():
		if not bool(m.wall_hazards[wh_p].get("ruptured", false)):
			candidates.append({"kind": "WALL_HAZARD", "pos": wh_p, "wpos": _tile_center(wh_p)})
	for ent_mg in m.entities:
		if int(ent_mg.get("hp", 0)) <= 0:
			continue
		var ek_mg: String = str(ent_mg.get("kind", ""))
		if ek_mg == "MONSTER":
			if not m.is_entity_in_fov(ent_mg):
				continue
			var ew_m: Vector2 = ent_mg["wpos"] if ent_mg.has("wpos") else _tile_center(ent_mg.get("pos", Vector2i.ZERO))
			candidates.append({"kind": "WEAKPOINT_MONSTER", "pos": ent_mg.get("pos", Vector2i.ZERO), "wpos": ew_m, "name": str(ent_mg.get("name", ""))})
		elif ek_mg == "PROP":
			var pk_mg: String = str(ent_mg.get("prop_kind", ""))
			if pk_mg in ["SHRINE", "BRAZIER", "OIL_CASK", "FORGE_ANVIL", "PRISM", "ARC_PYLON", "CROWN", "BARREL", "STEAM_VALVE"]:
				var ew_p: Vector2 = ent_mg["wpos"] if ent_mg.has("wpos") else _tile_center(ent_mg.get("pos", Vector2i.ZERO))
				candidates.append({"kind": "RIGGING_PROP", "prop_kind": pk_mg, "pos": ent_mg.get("pos", Vector2i.ZERO), "wpos": ew_p})
	const MAX_MAG_DEG: float = 4.5
	var cos_min: float = cos(deg_to_rad(MAX_MAG_DEG))
	var best_dot: float = cos_min
	var best_cand: Dictionary = {}
	var best_dir: Vector2 = base_n
	var p_tile_m: Vector2i = _world_to_tile(p_wpos)
	for cand in candidates:
		var cw: Vector2 = cand["wpos"]
		var to_c: Vector2 = cw - p_wpos
		var d_c: float = to_c.length()
		if d_c < 28.0 or d_c > 420.0:
			continue
		var cp_m: Vector2i = cand.get("pos", _world_to_tile(cw))
		if absi(m._get_elev(p_tile_m) - m._get_elev(cp_m)) >= 3:
			continue
		var cn: Vector2 = to_c / d_c
		var dp: float = clampf(cn.dot(base_n), -1.0, 1.0)
		if dp > best_dot:
			best_dot = dp
			best_cand = cand
			best_dir = cn
	if best_cand.is_empty():
		return {"dir": base_n, "deg": 0.0, "target": {}}
	var ang_rad: float = acos(clampf(best_dot, -1.0, 1.0))
	var ang_deg: float = rad_to_deg(ang_rad)
	if ang_deg > MAX_MAG_DEG or ang_deg < 0.02:
		return {"dir": base_n, "deg": 0.0, "target": {}}
	# Gentle reticle magnetism strictly clamped <= 4.5 deg
	var blend_u: float = clampf((att_u - 0.65) / 0.35, 0.0, 1.0)
	var steer_rad: float = minf(ang_rad * (0.45 + 0.30 * blend_u), deg_to_rad(MAX_MAG_DEG))
	var cross_z: float = base_n.x * best_dir.y - base_n.y * best_dir.x
	var sgn: float = 1.0 if cross_z >= 0.0 else -1.0
	var out_dir: Vector2 = base_n.rotated(sgn * steer_rad).normalized()
	var out_deg: float = rad_to_deg(acos(clampf(out_dir.dot(base_n), -1.0, 1.0)))
	return {"dir": out_dir, "deg": minf(out_deg, MAX_MAG_DEG), "target": best_cand}

func _apply_fp_reticle_magnetism(p_wpos: Vector2, base_dir: Vector2) -> Vector2:
	var in_fp_now: bool = (m != null and ((m.diorama_3d != null and m.diorama_3d.active and bool(m.diorama_3d.get("_cam_fp_active"))) or m.target_zoom >= 2.95))
	if not in_fp_now:
		_fp_magnet_deg = 0.0
		_fp_magnet_target = {}
		return base_dir.normalized() if base_dir.length_squared() > 0.0001 else Vector2(0.0, -1.0)
	var res: Dictionary = evaluate_fp_reticle_magnetism(p_wpos, base_dir)
	_fp_magnet_deg = float(res.get("deg", 0.0))
	_fp_magnet_target = res.get("target", {})
	return res.get("dir", base_dir)

func _update_fp_chasm_edge_warning(p_wpos: Vector2, p_tile: Vector2i, airborne_now: bool, active_plat_id: String, dt: float) -> void:
	var in_fp_chk: bool = (m != null and ((m.diorama_3d != null and m.diorama_3d.active and bool(m.diorama_3d.get("_cam_fp_active"))) or m.target_zoom >= 2.95))
	if not in_fp_chk or m == null or airborne_now or active_plat_id != "" or m.chasms.has(p_tile):
		_fp_chasm_edge_warn = maxf(0.0, _fp_chasm_edge_warn - dt * 5.5)
		return
	var best_w: float = 0.0
	for d in _NAV_DIRS_8:
		var nt: Vector2i = p_tile + d
		if not m.chasms.has(nt) or m.wooden_bridges.has(nt):
			continue
		var min_x: float = float(nt.x) * TILE_SIZE
		var max_x: float = min_x + TILE_SIZE
		var min_y: float = float(nt.y) * TILE_SIZE
		var max_y: float = min_y + TILE_SIZE
		var dx: float = maxf(min_x - p_wpos.x, maxf(0.0, p_wpos.x - max_x))
		var dy: float = maxf(min_y - p_wpos.y, maxf(0.0, p_wpos.y - max_y))
		var edge_d: float = sqrt(dx * dx + dy * dy)
		if edge_d < 30.0:
			best_w = maxf(best_w, clampf((30.0 - edge_d) / 24.0, 0.25, 1.0))
	var prev_w: float = _fp_chasm_edge_warn
	_fp_chasm_edge_warn = lerpf(_fp_chasm_edge_warn, best_w, minf(1.0, dt * 10.0))
	if best_w >= 0.45 and prev_w < 0.35 and _fp_chasm_edge_sfx_cd <= 0.0 and m.sfx != null:
		_fp_chasm_edge_sfx_cd = 1.10
		m.sfx.play_footstep("STONE", _get_active_hero_id(), 0.22, p_wpos, true)

func _play_torvald_combat_voice(line_id: String, pos_w: Vector2) -> void:
	if m == null or m.sfx == null or not m.sfx.has_method("play_voice_line"):
		return
	if _get_active_hero_id() != "crag_forge":
		return
	if m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing:
		return
	var sd_v: Variant = m.get("slice_director")
	if sd_v != null and sd_v.has_method("is_title_vista_active") and bool(sd_v.call("is_title_vista_active")):
		return
	if line_id == "torvald_slam_01":
		if _voice_slam_cd > 0.0:
			return
		_voice_slam_cd = 14.0
	elif line_id == "torvald_parry_01":
		if _voice_parry_cd > 0.0:
			return
		_voice_parry_cd = 14.0
	m.sfx.call("play_voice_line", line_id, pos_w, {"hero_id": "crag_forge"})
