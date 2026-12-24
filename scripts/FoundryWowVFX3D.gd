class_name FoundryWowVFX3D
extends Node3D

## Pooled 3D VFX & O(1) MultiMesh mutator module for Ch. V Foundry "Wow-Factor" (All 24).
## Strictly 0 OmniLight3Ds, <= 2 permanent MeshInstance3Ds (hidden until triggered),
## 0 preload of Main.gd, 0 hint_screen_texture usage, and all dynamic pools hidden when idle.

const TILE_SIZE: float = 48.0
const TILE_3D: float = 2.0
const SCALE_2D_TO_3D: float = 2.0 / 48.0
const DEFAULT_ABYSS_Y: float = -18.5
const ELEV_STEP_Y: float = 1.15
const ZERO_BASIS: Basis = Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)

const MAX_CRITTERS: int = 12
const MOTH_COUNT: int = 6
const MAX_MICRO_DRIPS: int = 12
const MAX_CHASM_BATS: int = 8
const SHUDDER_DURATION_SEC: float = 0.85
const MAX_DEBRIS: int = 96
const MAX_PINGS: int = 32
const MAX_RIPPLES: int = 40
const MAX_PUFFS: int = 144
const MAX_AMBIENT_ASH_CINEMATIC: int = 48
const MAX_AMBIENT_ASH_PERF: int = 20
const SMOKESTACK_ACTIVE_RANGE: float = 36.0
const MAX_OVERSTOKE_STEAM_JETS: int = 4

const CRITTER_IDLE: int = 0
const CRITTER_SCATTER: int = 1
const CRITTER_HIDDEN: int = 2
const CRITTER_EMERGE_TIME: float = 12.0

const RIPPLE_PUDDLE: float = 0.0
const RIPPLE_BELL: float = 1.0
const RIPPLE_MAGMA: float = 2.0

const PUFF_SOFT: float = 0.0
const PUFF_SPARK: float = 1.0

const CROWN_GLB_PATH: String = "res://models/gear/overseer_crown.glb"
const COLOSSUS_GLB_PATH: String = "res://models/foundry/colossus_bust.glb"
const STALKER_GLB_PATH: String = "res://models/foundry/stalker_silhouette.glb"
const GROUNDED_PBR_SHADER_PATH: String = "res://shaders/diorama_3d_grounded_pbr.gdshader"
const TRIM_ALBEDO_PATH: String = "res://art/pbr3d/foundry_trim_albedo.png"
const TRIM_NORMAL_PATH: String = "res://art/pbr3d/foundry_trim_normal.png"
const TRIM_ORM_PATH: String = "res://art/pbr3d/foundry_trim_orm.png"
const TRIM_EMIT_PATH: String = "res://art/pbr3d/foundry_trim_emit.png"

static var _glb_mesh_cache: Dictionary = {}
static var _shared_critter_shader: Shader = null
static var _shared_debris_shader: Shader = null
static var _shared_ping_shader: Shader = null
static var _shared_ripple_shader: Shader = null
static var _shared_puff_shader: Shader = null
static var _shared_ambient_ash_shader: Shader = null
static var _shared_drip_shader: Shader = null
static var _shared_bat_shader: Shader = null
static var _shared_critter_mesh: ArrayMesh = null
static var _shared_debris_mesh: ArrayMesh = null
static var _shared_flat_quad: QuadMesh = null
static var _shared_billboard_quad: QuadMesh = null

var _renderer: Node3D = null
var _m: Node2D = null
var _is_foundry: bool = false
var _is_perf_mode: bool = false
var _abyss_y: float = DEFAULT_ABYSS_Y
var _time: float = 0.0
var _map_aabb: AABB = AABB(Vector3(-16.0, -24.0, -16.0), Vector3(128.0, 44.0, 104.0))
var _rng := RandomNumberGenerator.new()

# Builder-provided MMI handles (cleared on reset so stale floor refs are never retained)
var _decor_mmi_entries: Dictionary = {}
var _decor_kind_by_tile: Dictionary = {}
var _ore_cart_entries: Dictionary = {}
var _quench_bucket_entries: Array = []
var _banner_mmi_entries: Array = []
var _chain_mmi_entries: Array = []

# Per-floor persistent & transient mutation tracking
var _hidden_decor_tiles: Dictionary = {}
var _hidden_ore_carts: Dictionary = {}
var _ore_cart_last_pos: Dictionary = {}
var _ore_cart_spark_dist: Dictionary = {}
var _tipped_buckets: Dictionary = {}
var _burning_banners: Dictionary = {}
var _hidden_banners: Dictionary = {}
var _chain_sway: Dictionary = {}
var _banner_sway: Dictionary = {}

# Permanent scene nodes: 8 MMIs (0 MIs) + 2 MIs (hidden until triggered)
var _pools_ready: bool = false
var _critters_mmi: MultiMeshInstance3D = null
var _debris_mmi: MultiMeshInstance3D = null
var _pings_mmi: MultiMeshInstance3D = null
var _ripples_mmi: MultiMeshInstance3D = null
var _puffs_mmi: MultiMeshInstance3D = null
var _ambient_ash_mmi: MultiMeshInstance3D = null
var _micro_drips_mmi: MultiMeshInstance3D = null
var _chasm_bats_mmi: MultiMeshInstance3D = null
var _ambient_ash_mat: ShaderMaterial = null
var _ambient_ash_last_count: int = -1
var _crown_mi: MeshInstance3D = null
var _colossus_mi: MeshInstance3D = null

var _crown_mesh_ready: bool = false
var _colossus_mesh_ready: bool = false
var _colossus_mats: Array[ShaderMaterial] = []
var _stalker_mi: MeshInstance3D = null
var _stalker_mats: Array[Material] = []
var _pbr_tex_cache: Dictionary = {}

# Simulation pools
var _critters: Array = []
var _debris: Array = []
var _debris_dirty: bool = false
var _debris_seq: int = 0
var _active_debris_count: int = 0
var _has_moving_debris: bool = false

var _ping_positions: Array = []
var _ripples: Array = []
var _active_ripple_count: int = 0
var _puffs: Array = []
var _active_puff_count: int = 0

# Overseer crown 2-bounce animation
var _crown_anim: Dictionary = {
	"active": false,
	"t": 0.0,
	"dur": 1.15,
	"start": Vector3.ZERO,
	"mid1": Vector3.ZERO,
	"mid2": Vector3.ZERO,
	"land": Vector3.ZERO,
	"b1_done": false,
	"b2_done": false,
	"spin_vel": Vector3.ZERO,
	"final_yaw": 0.0,
}

# Colossus bust 0.7 s rise animation
var _bust_anim: Dictionary = {
	"active": false,
	"t": 0.0,
	"dur": 0.70,
	"start_y": 0.0,
	"end_y": 0.0,
	"burst_stage": 0,
}

# Victory ember draft, smokestack tips & tempered maul emitter state
var _victory_draft_active: bool = false
var _victory_exit_pos: Vector3 = Vector3.ZERO
var _victory_emit_accum: float = 0.0
var _crown_glint_accum: float = 0.0
var _smokestack_tips: Array[Vector3] = []
var _smokestack_emit_accum: float = 0.0
var _smokestack_cursor: int = 0
var _tempered_maul_active: bool = false
var _tempered_maul_pos: Vector3 = Vector3.ZERO
var _tempered_maul_accum: float = 0.0

# Living Crucible (Campaign 2): Act II overstoke steam jets, ash boost & Kael cinders
var _overstoke_steam_jets: Array[Dictionary] = []
var _steam_jet_emit_accum: float = 0.0
var _steam_jet_cursor: int = 0
var _act2_ash_boost: bool = false
var _ash_sim_time: float = 0.0
var _kael_cinder_last_t: float = -10.0
var _kael_cinder_last_p2: bool = false

# Campaign 4 ("The Awakening Colossus"): micro-drips, chasm bats, shaft swirl & structural shudder
var _micro_drip_anchors: Array[Dictionary] = []
var _micro_drip_cursor: int = 0
var _micro_drip_emit_accum: float = 0.0
var _micro_drip_sfx_cd: float = 0.0
var _drips: Array = []
var _active_drip_count: int = 0
var _bats: Array = []
var _active_bat_count: int = 0
var _shaft_positions_all: Array[Vector3] = []
var _last_shaft_focus: Vector3 = Vector3(1e9, 1e9, 1e9)
var _shudder_t: float = 0.0
var _shudder_dur: float = SHUDDER_DURATION_SEC
var _shudder_strength: float = 0.0
var _shudder_phase: float = 0.0
var _shudder_offset: float = 0.0


func _init() -> void:
	name = "FoundryWowVFX3D"
	_rng.randomize()


func _ready() -> void:
	_ensure_pools()


func _exit_tree() -> void:
	for cm in _colossus_mats:
		if is_instance_valid(cm):
			cm.set_shader_parameter("gi_tex", null)
			cm.set_shader_parameter("gi_strength", 0.0)
			cm.set_shader_parameter("albedo_tex", null)
			cm.set_shader_parameter("normal_tex", null)
			cm.set_shader_parameter("rough_tex", null)
			cm.set_shader_parameter("metal_tex", null)
			cm.set_shader_parameter("ao_tex", null)
			cm.set_shader_parameter("emission_tex", null)
	_colossus_mats.clear()
	_pbr_tex_cache.clear()
	if is_instance_valid(_colossus_mi) and _colossus_mi.mesh != null:
		for si in range(_colossus_mi.mesh.get_surface_count()):
			_colossus_mi.set_surface_override_material(si, null)
	if is_instance_valid(_crown_mi) and _crown_mi.mesh != null:
		for si in range(_crown_mi.mesh.get_surface_count()):
			_crown_mi.set_surface_override_material(si, null)
	_free_stalker_mi()
	clear_all()
	_renderer = null
	_m = null


# ==============================================================================
# Public API (CONTRACT.md Section 3)
# ==============================================================================

func setup(renderer: Node3D, m: Node2D, wow_data: Dictionary, is_foundry: bool) -> void:
	_ensure_pools()
	clear_all()

	_renderer = renderer
	_m = m
	_is_foundry = is_foundry
	_time = 0.0

	if is_instance_valid(_renderer):
		var preset_v: Variant = _renderer.get("atmosphere_preset")
		if preset_v is String:
			_is_perf_mode = (str(preset_v) == "PERFORMANCE")

	var ay_v: Variant = wow_data.get("abyss_y", DEFAULT_ABYSS_Y)
	if ay_v is float or ay_v is int:
		var ay_f: float = float(ay_v)
		_abyss_y = ay_f if is_finite(ay_f) else DEFAULT_ABYSS_Y
	else:
		_abyss_y = DEFAULT_ABYSS_Y

	var span_x: float = 96.0
	var span_z: float = 72.0
	if is_instance_valid(_m):
		var mw_v: Variant = _m.get("map_w")
		var mh_v: Variant = _m.get("map_h")
		if mw_v is int or mw_v is float:
			span_x = maxf(float(mw_v) * TILE_3D, 64.0)
		if mh_v is int or mh_v is float:
			span_z = maxf(float(mh_v) * TILE_3D, 48.0)
	var min_y: float = minf(_abyss_y - 4.0, -24.0)
	_map_aabb = AABB(Vector3(-16.0, min_y, -16.0), Vector3(span_x + 32.0, 22.0 - min_y, span_z + 32.0))
	_apply_map_aabb()

	var dme: Variant = wow_data.get("decor_mmi_entries", {})
	_decor_mmi_entries = dme as Dictionary if dme is Dictionary else {}
	var dkt: Variant = wow_data.get("decor_kind_by_tile", {})
	_decor_kind_by_tile = dkt as Dictionary if dkt is Dictionary else {}
	var oce: Variant = wow_data.get("ore_cart_entries", {})
	_ore_cart_entries = oce as Dictionary if oce is Dictionary else {}
	var qbe: Variant = wow_data.get("quench_bucket_entries", [])
	_quench_bucket_entries = qbe as Array if qbe is Array else []
	var bme: Variant = wow_data.get("banner_mmi_entries", [])
	_banner_mmi_entries = bme as Array if bme is Array else []
	var cme: Variant = wow_data.get("chain_mmi_entries", [])
	_chain_mmi_entries = cme as Array if cme is Array else []

	if _is_foundry:
		_collect_shaft_positions()
		_init_critters()
		_sync_critters_mm()
		_init_micro_drips()
		var init_focus := Vector3(span_x * 0.25, 2.0, span_z * 0.25)
		if is_instance_valid(_m):
			var pe_v: Variant = _m.get("player_ent")
			if pe_v is Dictionary:
				var pp_v: Variant = (pe_v as Dictionary).get("pos", Vector2i(-1, -1))
				if pp_v is Vector2i and (pp_v as Vector2i).x >= 0:
					init_focus = _tile_to_world_3d(pp_v as Vector2i)
		_sync_ambient_ash(init_focus)
	else:
		_hide_mmi(_ambient_ash_mmi)
		_hide_mmi(_micro_drips_mmi)
		_hide_mmi(_chasm_bats_mmi)
		_ambient_ash_last_count = 0


func clear_all() -> void:
	_decor_mmi_entries = {}
	_decor_kind_by_tile = {}
	_ore_cart_entries = {}
	_quench_bucket_entries = []
	_banner_mmi_entries = []
	_chain_mmi_entries = []

	_hidden_decor_tiles.clear()
	_hidden_ore_carts.clear()
	_ore_cart_last_pos.clear()
	_ore_cart_spark_dist.clear()
	_tipped_buckets.clear()
	_burning_banners.clear()
	_hidden_banners.clear()
	_chain_sway.clear()
	_banner_sway.clear()

	_critters.clear()
	_debris.clear()
	_debris_dirty = false
	_debris_seq = 0
	_active_debris_count = 0
	_has_moving_debris = false

	_ping_positions.clear()
	_ripples.clear()
	_active_ripple_count = 0
	_puffs.clear()
	_active_puff_count = 0

	_crown_anim["active"] = false
	_bust_anim["active"] = false
	_victory_draft_active = false
	_victory_emit_accum = 0.0
	_crown_glint_accum = 0.0
	_smokestack_tips.clear()
	_smokestack_emit_accum = 0.0
	_smokestack_cursor = 0
	_tempered_maul_active = false
	_tempered_maul_pos = Vector3.ZERO
	_tempered_maul_accum = 0.0
	_overstoke_steam_jets.clear()
	_steam_jet_emit_accum = 0.0
	_steam_jet_cursor = 0
	_act2_ash_boost = false
	_ash_sim_time = 0.0
	_kael_cinder_last_t = -10.0
	_kael_cinder_last_p2 = false
	_micro_drip_anchors.clear()
	_micro_drip_cursor = 0
	_micro_drip_emit_accum = 0.0
	_micro_drip_sfx_cd = 0.0
	_drips.clear()
	_active_drip_count = 0
	_bats.clear()
	_active_bat_count = 0
	_shaft_positions_all.clear()
	_last_shaft_focus = Vector3(1e9, 1e9, 1e9)
	_shudder_t = 0.0
	_shudder_dur = SHUDDER_DURATION_SEC
	_shudder_strength = 0.0
	_shudder_phase = 0.0
	_shudder_offset = 0.0
	if _ambient_ash_mat != null:
		_ambient_ash_mat.set_shader_parameter("ash_boost", 0.0)
		_ambient_ash_mat.set_shader_parameter("ash_time", 0.0)
		_ambient_ash_mat.set_shader_parameter("bellows_phase", 0.0)
		for szi in range(4):
			_ambient_ash_mat.set_shader_parameter("shaft_zone_%d" % szi, Vector4.ZERO)
	_ambient_ash_last_count = -1

	_hide_mmi(_critters_mmi)
	_hide_mmi(_debris_mmi)
	_hide_mmi(_pings_mmi)
	_hide_mmi(_ripples_mmi)
	_hide_mmi(_puffs_mmi)
	_hide_mmi(_ambient_ash_mmi)
	_hide_mmi(_micro_drips_mmi)
	_hide_mmi(_chasm_bats_mmi)

	if is_instance_valid(_crown_mi):
		_crown_mi.visible = false
	if is_instance_valid(_colossus_mi):
		_colossus_mi.visible = false
	_free_stalker_mi()


func step(dt: float, player_world_3d: Vector3, player_fast: bool, is_perf_mode: bool) -> void:
	_is_perf_mode = is_perf_mode
	if dt <= 0.0:
		return
	var step_dt: float = clampf(dt, 0.0, 0.1)
	_time += step_dt

	if not _pools_ready:
		return

	var crown_resting: bool = (not bool(_crown_anim["active"]) and is_instance_valid(_crown_mi) and _crown_mi.visible)
	var stalker_vis: bool = (is_instance_valid(_stalker_mi) and _stalker_mi.visible)
	if not _is_foundry and _critters.is_empty() and _active_debris_count == 0 and _ping_positions.is_empty() and _active_ripple_count == 0 and _active_puff_count == 0 and _active_drip_count == 0 and _active_bat_count == 0 and _shudder_strength <= 0.001 and _chain_sway.is_empty() and _banner_sway.is_empty() and _burning_banners.is_empty() and not bool(_crown_anim["active"]) and not crown_resting and not bool(_bust_anim["active"]) and not _victory_draft_active and not _tempered_maul_active and not stalker_vis:
		if _ambient_ash_last_count != 0:
			_hide_mmi(_ambient_ash_mmi)
			_ambient_ash_last_count = 0
		return

	if _is_foundry:
		_ash_sim_time += step_dt * (1.65 if _act2_ash_boost else 1.0)
		_sync_ambient_ash(player_world_3d)
	elif _ambient_ash_last_count != 0:
		_hide_mmi(_ambient_ash_mmi)
		_ambient_ash_last_count = 0

	if _shudder_strength > 0.001:
		_step_structural_shudder(step_dt)

	if not _critters.is_empty():
		_step_critters(step_dt, player_world_3d, player_fast)

	if _is_foundry and not _is_perf_mode:
		_step_micro_drips(step_dt, player_world_3d)
	elif _active_drip_count > 0 or (is_instance_valid(_micro_drips_mmi) and _micro_drips_mmi.visible):
		_drips.clear()
		_active_drip_count = 0
		_hide_mmi(_micro_drips_mmi)

	if _active_bat_count > 0:
		if _is_foundry and not _is_perf_mode:
			_step_chasm_bats(step_dt)
		else:
			_bats.clear()
			_active_bat_count = 0
			_hide_mmi(_chasm_bats_mmi)

	if not _burning_banners.is_empty():
		_step_burning_banners(step_dt)

	if not _chain_sway.is_empty() or not _banner_sway.is_empty():
		_step_sway(step_dt)

	if _has_moving_debris or _debris_dirty:
		_step_debris(step_dt)

	if not _ping_positions.is_empty():
		_step_pings()

	if _active_ripple_count > 0:
		_step_ripples(step_dt)

	if _victory_draft_active and _is_foundry:
		_step_victory_draft(step_dt, player_world_3d)

	if _is_foundry and not _smokestack_tips.is_empty():
		_step_smokestacks(step_dt, player_world_3d)

	if _is_foundry and not _overstoke_steam_jets.is_empty():
		_step_overstoke_steam_jets(step_dt, player_world_3d)

	if _tempered_maul_active:
		_step_tempered_maul(step_dt)

	if bool(_crown_anim["active"]):
		_step_crown_anim(step_dt)
	elif crown_resting:
		_step_crown_glint(step_dt)

	if bool(_bust_anim["active"]):
		_step_bust_anim(step_dt)

	if _active_puff_count > 0:
		_step_puffs(step_dt)


func hide_decor_tile(tile: Vector2i, kind: String, impact_dir: Vector3 = Vector3.ZERO) -> void:
	_ensure_pools()
	if _hidden_decor_tiles.has(tile):
		return
	_hidden_decor_tiles[tile] = true

	var pos_sum := Vector3.ZERO
	var pos_cnt: int = 0
	var resolved_kind: String = kind
	if resolved_kind == "" and _decor_kind_by_tile.has(tile):
		resolved_kind = str(_decor_kind_by_tile[tile])

	var entries_v: Variant = _decor_mmi_entries.get(tile, null)
	if entries_v is Array:
		for raw_e in entries_v as Array:
			if not (raw_e is Dictionary):
				continue
			var e := raw_e as Dictionary
			if resolved_kind == "":
				resolved_kind = str(e.get("kind", ""))
			var bxf_v: Variant = e.get("base_xf", Transform3D.IDENTITY)
			var bxf: Transform3D = bxf_v as Transform3D if bxf_v is Transform3D else Transform3D.IDENTITY
			_safe_set_mmi_xform(e.get("mmi", null), int(e.get("idx", -1)), Transform3D(ZERO_BASIS, bxf.origin))
			pos_sum += bxf.origin
			pos_cnt += 1

	var center: Vector3 = (pos_sum / float(pos_cnt)) if pos_cnt > 0 else _tile_to_world_3d(tile)
	center.y += 0.36
	var bias := Vector3(impact_dir.x, 0.0, impact_dir.z)
	if bias.length_squared() > 0.0001:
		bias = bias.normalized() * 2.8
	else:
		bias = Vector3.ZERO

	var pf: float = 0.7 if _is_perf_mode else 1.0
	match resolved_kind:
		"SUPPLY_BARRELS":
			_emit_debris_batch(center, int(round(7.0 * pf)), "STAVE", bias, false)
			_emit_debris_batch(center, 3, "IRON", bias, false)
			_emit_dust_burst(center, int(round(4.0 * pf)), Color(0.36, 0.30, 0.24, 0.36), 0.75)
		"WEAPON_RACK":
			_emit_debris_batch(center, int(round(6.0 * pf)), "STEEL", bias, false)
			_emit_debris_batch(center, 4, "IRON", bias, false)
			spawn_spark_burst(center + Vector3(0.0, 0.25, 0.0), bias + Vector3.UP, 10, Color(0.95, 0.88, 0.65))
		"WARPLATE_STAGING":
			var upper_c := center + Vector3(0.0, 0.62, 0.0)
			var mid_c := center + Vector3(0.0, 0.36, 0.0)
			_emit_debris_batch(mid_c, maxi(1, int(round(2.0 * pf))), "ARMOR_CUIRASS", bias * 0.95, false)
			_emit_debris_batch(upper_c, maxi(2, int(round(3.0 * pf))), "ARMOR_PAULDRON", bias * 1.15, false)
			_emit_debris_batch(mid_c, maxi(3, int(round(6.0 * pf))), "BRASS_TRIM", bias * 1.25, false)
			_emit_debris_batch(mid_c, int(round(4.0 * pf)), "STEEL", bias, false)
			_emit_debris_batch(center, int(round(3.0 * pf)), "WOOD", bias * 0.65, false)
			spawn_spark_burst(upper_c, bias + Vector3(0.0, 1.8, 0.0), 16, Color(1.0, 0.82, 0.42))
			_emit_dust_burst(center, int(round(3.0 * pf)), Color(0.10, 0.09, 0.10, 0.44), 0.95)
		"ORE_CART":
			_emit_debris_batch(center, int(round(6.0 * pf)), "ORE", bias, false)
			_emit_debris_batch(center, 4, "IRON", bias, false)
			_emit_debris_batch(center, 3, "WOOD", bias, false)
			spawn_spark_burst(center + Vector3(0.0, 0.20, 0.0), bias + Vector3.UP, 8, Color(0.96, 0.62, 0.18))
		_:
			# CRATE_STACK & fallback
			_emit_debris_batch(center, int(round(8.0 * pf)), "WOOD", bias, false)
			_emit_debris_batch(center, 2, "IRON", bias, false)
			_emit_dust_burst(center, int(round(4.0 * pf)), Color(0.38, 0.28, 0.18, 0.36), 0.85)


func update_ore_cart(origin_tile: Vector2i, world_pos: Vector3, yaw: float, pitch_wobble: float = 0.0) -> void:
	if _hidden_ore_carts.has(origin_tile):
		return
	var entry_v: Variant = _ore_cart_entries.get(origin_tile, null)
	if not (entry_v is Dictionary):
		return
	var entry := entry_v as Dictionary
	var bxf_v: Variant = entry.get("base_xf", Transform3D.IDENTITY)
	var bxf: Transform3D = bxf_v as Transform3D if bxf_v is Transform3D else Transform3D.IDENTITY
	var sc: Vector3 = bxf.basis.get_scale()
	if sc.length_squared() < 0.0001:
		sc = Vector3.ONE
	# ore_cart.glb rolls along local +X -> fore/aft pitch around Z, slight rail rattle around X.
	var rot_b := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, pitch_wobble) * Basis(Vector3.RIGHT, pitch_wobble * 0.35)
	_safe_set_mmi_xform(entry.get("mmi", null), int(entry.get("idx", -1)), Transform3D(rot_b.scaled_local(sc), world_pos))

	# Dual-wheel rail sparks while actively moving (distance-throttled, fires reliably mid-roll)
	var prev_p: Vector3 = bxf.origin
	if _ore_cart_last_pos.has(origin_tile):
		var prev_v: Variant = _ore_cart_last_pos[origin_tile]
		if prev_v is Vector3:
			prev_p = prev_v as Vector3
	var moved: float = world_pos.distance_to(prev_p)
	if moved > 0.02 and moved < 8.0:
		var acc: float = float(_ore_cart_spark_dist.get(origin_tile, 0.36)) + moved
		var stride: float = 0.65 if _is_perf_mode else 0.38
		var move_dir: Vector3 = (world_pos - prev_p).normalized()
		var side_dir: Vector3 = Vector3.UP.cross(move_dir)
		if side_dir.length_squared() < 0.0001:
			side_dir = Vector3.BACK
		else:
			side_dir = side_dir.normalized()
		var bursts: int = 0
		while acc >= stride and bursts < 3:
			acc -= stride
			bursts += 1
			for sgn in [-1.0, 1.0]:
				var wheel_p: Vector3 = world_pos + Vector3(0.0, 0.14, 0.0) - move_dir * _rng.randf_range(0.18, 0.44) + side_dir * (float(sgn) * 0.38)
				_spawn_puff(
					wheel_p,
					-move_dir * _rng.randf_range(2.4, 5.2) + side_dir * (float(sgn) * _rng.randf_range(0.4, 1.5)) + Vector3(0.0, _rng.randf_range(1.6, 3.6), 0.0),
					10.0, _rng.randf_range(0.36, 0.58), _rng.randf_range(0.28, 0.40), 0.09,
					Color(1.0, 0.62, 0.12, 0.96), Color(0.86, 0.22, 0.03, 0.0),
					PUFF_SPARK, 0.96
				)
			if not _is_perf_mode and _rng.randf() < 0.45:
				_spawn_puff(
					world_pos + Vector3(0.0, 0.22, 0.0) - move_dir * 0.52,
					-move_dir * _rng.randf_range(0.8, 1.8) + Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(0.6, 1.2), _rng.randf_range(-0.5, 0.5)),
					0.3, _rng.randf_range(0.40, 0.62), 0.34, 0.86,
					Color(0.36, 0.30, 0.24, 0.30), Color(0.22, 0.18, 0.16, 0.0),
					PUFF_SOFT, 0.12
				)
		_ore_cart_spark_dist[origin_tile] = acc
	_ore_cart_last_pos[origin_tile] = world_pos


func hide_ore_cart(origin_tile: Vector2i, crash_world_pos: Vector3, dir: Vector3) -> void:
	_ensure_pools()
	if _hidden_ore_carts.has(origin_tile):
		return
	_hidden_ore_carts[origin_tile] = true
	_ore_cart_last_pos.erase(origin_tile)
	_ore_cart_spark_dist.erase(origin_tile)

	var entry_v: Variant = _ore_cart_entries.get(origin_tile, null)
	if entry_v is Dictionary:
		var entry := entry_v as Dictionary
		var bxf_v: Variant = entry.get("base_xf", Transform3D.IDENTITY)
		var bxf: Transform3D = bxf_v as Transform3D if bxf_v is Transform3D else Transform3D.IDENTITY
		_safe_set_mmi_xform(entry.get("mmi", null), int(entry.get("idx", -1)), Transform3D(ZERO_BASIS, bxf.origin))

	# Also hide fallback decor entries on the origin tile if ORE_CART had no bespoke GLB entry
	var dec_v: Variant = _decor_mmi_entries.get(origin_tile, null)
	if dec_v is Array:
		for raw_e in dec_v as Array:
			if raw_e is Dictionary:
				var e := raw_e as Dictionary
				if str(e.get("kind", "")) == "ORE_CART":
					var bxf2_v: Variant = e.get("base_xf", Transform3D.IDENTITY)
					var bxf2: Transform3D = bxf2_v as Transform3D if bxf2_v is Transform3D else Transform3D.IDENTITY
					_safe_set_mmi_xform(e.get("mmi", null), int(e.get("idx", -1)), Transform3D(ZERO_BASIS, bxf2.origin))

	var bias := Vector3(dir.x, 0.0, dir.z)
	if bias.length_squared() > 0.0001:
		bias = bias.normalized() * 3.8
	else:
		bias = Vector3.ZERO
	var burst_p := crash_world_pos + Vector3(0.0, 0.42, 0.0)
	var pf: float = 0.7 if _is_perf_mode else 1.0
	_emit_debris_batch(burst_p, int(round(10.0 * pf)), "ORE", bias, false)
	_emit_debris_batch(burst_p, int(round(7.0 * pf)), "IRON", bias * 0.75, false)
	_emit_debris_batch(burst_p, 3, "WOOD", bias * 0.5, false)
	spawn_spark_burst(burst_p + Vector3(0.0, 0.16, 0.0), bias + Vector3(0.0, 1.5, 0.0), 14, Color(0.98, 0.68, 0.22))
	_emit_dust_burst(burst_p, int(round(5.0 * pf)), Color(0.36, 0.28, 0.22, 0.40), 1.15)
	_spawn_ripple(crash_world_pos + Vector3(0.0, 0.06, 0.0), 0.5, 2.8, 0.55, 0.0, Color(0.62, 0.50, 0.36, 0.40), RIPPLE_PUDDLE, 0.35)


func spawn_ore_scatter(world_pos: Vector3, count: int = 8) -> void:
	_ensure_pools()
	var n: int = clampi(count, 1, 24)
	var p := world_pos + Vector3(0.0, 0.32, 0.0)
	_emit_debris_batch(p, n, "ORE", Vector3.ZERO, false)
	_emit_dust_burst(p, 2, Color(0.34, 0.24, 0.16, 0.30), 0.65)
	spawn_spark_burst(p, Vector3.UP, mini(5, n), Color(0.92, 0.58, 0.16))


func spawn_ingot_scatter(tile: Vector2i, world_pos: Vector3, count: int = 5) -> void:
	_ensure_pools()
	var n: int = clampi(count, 1, 16)
	var p := world_pos + Vector3(0.0, 0.28, 0.0)
	_emit_debris_batch(p, n, "INGOT", Vector3.ZERO, true, tile)
	spawn_spark_burst(p + Vector3(0.0, 0.12, 0.0), Vector3.UP, 7, Color(0.98, 0.78, 0.30))


func pull_ingots_toward(target_world_3d: Vector3, radius_3d: float = 14.0) -> int:
	if _debris.is_empty():
		return 0
	var r_sq: float = maxf(0.5, radius_3d) * maxf(0.5, radius_3d)
	var aim_pos := target_world_3d + Vector3(0.0, 0.85, 0.0)
	var pulled: int = 0
	var spark_budget: int = 8 if _is_perf_mode else 14
	for raw_d in _debris:
		var d := raw_d as Dictionary
		if not bool(d["active"]) or not bool(d["is_ingot"]):
			continue
		var dp: Vector3 = d["pos"] as Vector3
		var dx: float = dp.x - target_world_3d.x
		var dz: float = dp.z - target_world_3d.z
		var dy: float = dp.y - target_world_3d.y
		if (dx * dx + dz * dz) > r_sq or absf(dy) > maxf(6.5, radius_3d * 0.65):
			continue
		if bool(d["pulling"]):
			d["pull_target"] = aim_pos
			continue
		d["pulling"] = true
		d["pull_target"] = aim_pos
		d["pull_t"] = 0.0
		d["settled"] = false
		var to_t: Vector3 = (aim_pos - dp)
		var dir_t: Vector3 = to_t.normalized() if to_t.length_squared() > 0.001 else Vector3.UP
		d["vel"] = dir_t * 9.5 + Vector3(0.0, _rng.randf_range(2.6, 4.2), 0.0)
		d["avel"] = Vector3(_rng.randf_range(-14.0, 14.0), _rng.randf_range(-16.0, 16.0), _rng.randf_range(-14.0, 14.0))
		pulled += 1
		if spark_budget > 0:
			spark_budget -= 1
			_spawn_puff(
				dp + Vector3(0.0, 0.10, 0.0),
				dir_t * 3.2 + Vector3(_rng.randf_range(-0.8, 0.8), 1.6, _rng.randf_range(-0.8, 0.8)),
				6.0, 0.28, 0.22, 0.06,
				Color(0.95, 0.82, 0.36, 0.92), Color(0.55, 0.78, 0.96, 0.0),
				PUFF_SPARK, 0.95
			)
	if pulled > 0:
		_has_moving_debris = true
		_debris_dirty = true
	return pulled


func ignite_banner(banner_idx: int) -> void:
	_ensure_pools()
	if banner_idx < 0 or banner_idx >= _banner_mmi_entries.size():
		return
	if _hidden_banners.has(banner_idx):
		return
	var bpos: Vector3 = _get_banner_pos(banner_idx)
	_burning_banners[banner_idx] = {
		"t": 0.0,
		"emit_accum": 0.0,
		"max_dur": 3.5,
		"pos": bpos,
	}
	# Dark charred-soot backing puffs for crisp chiaroscuro contrast behind the burning banner flames
	var soot_cnt: int = 4 if _is_perf_mode else 7
	for _s in range(soot_cnt):
		var off_s := Vector3(_rng.randf_range(-0.48, 0.48), _rng.randf_range(-1.65, 0.05), _rng.randf_range(0.18, 0.36))
		_spawn_puff(
			bpos + off_s,
			Vector3(_rng.randf_range(-0.42, 0.42), _rng.randf_range(1.2, 2.5), _rng.randf_range(0.08, 0.30)),
			-0.55, _rng.randf_range(0.80, 1.28), _rng.randf_range(0.68, 0.98), _rng.randf_range(1.38, 1.85),
			Color(0.04, 0.035, 0.038, 0.58), Color(0.025, 0.022, 0.026, 0.0),
			PUFF_SOFT, 0.0
		)
	var cnt: int = 7 if _is_perf_mode else 12
	for _i in range(cnt):
		var off := Vector3(_rng.randf_range(-0.42, 0.42), _rng.randf_range(-1.80, -0.15), _rng.randf_range(0.28, 0.48))
		_spawn_puff(
			bpos + off,
			Vector3(_rng.randf_range(-0.45, 0.45), _rng.randf_range(1.8, 3.8), _rng.randf_range(0.14, 0.45)),
			-0.8, _rng.randf_range(0.48, 0.85), _rng.randf_range(0.55, 0.78), _rng.randf_range(0.88, 1.20),
			Color(0.94, 0.34, 0.04, 0.60), Color(0.36, 0.06, 0.02, 0.0),
			PUFF_SOFT, 0.74
		)


func extinguish_hide_banner(banner_idx: int) -> void:
	_ensure_pools()
	if banner_idx < 0 or banner_idx >= _banner_mmi_entries.size():
		return
	_burning_banners.erase(banner_idx)
	_banner_sway.erase(banner_idx)
	if _hidden_banners.has(banner_idx):
		return
	_hidden_banners[banner_idx] = true

	var raw_e: Variant = _banner_mmi_entries[banner_idx]
	var bpos: Vector3 = Vector3.ZERO
	if raw_e is Dictionary:
		var e := raw_e as Dictionary
		var bxf_v: Variant = e.get("base_xf", Transform3D.IDENTITY)
		var bxf: Transform3D = bxf_v as Transform3D if bxf_v is Transform3D else Transform3D.IDENTITY
		bpos = e.get("pos", bxf.origin) as Vector3 if e.get("pos", null) is Vector3 else bxf.origin
		_safe_set_mmi_xform(e.get("mmi", null), int(e.get("idx", -1)), Transform3D(ZERO_BASIS, bxf.origin))

	for i in range(6):
		var is_ember: bool = (i < 4)
		var off := Vector3(_rng.randf_range(-0.40, 0.40), _rng.randf_range(-1.35, -0.18), 0.14)
		_spawn_puff(
			bpos + off,
			Vector3(_rng.randf_range(-0.7, 0.7), _rng.randf_range(1.2, 2.8), _rng.randf_range(0.15, 0.55)),
			-0.4 if is_ember else -0.8,
			_rng.randf_range(0.55, 0.95),
			0.16 if is_ember else 0.42,
			0.05 if is_ember else 1.05,
			Color(0.92, 0.34, 0.05, 0.85) if is_ember else Color(0.16, 0.12, 0.12, 0.36),
			Color(0.35, 0.06, 0.02, 0.0) if is_ember else Color(0.10, 0.09, 0.10, 0.0),
			PUFF_SPARK if is_ember else PUFF_SOFT,
			0.92 if is_ember else 0.05
		)


func tip_quench_bucket(bucket_idx: int, tip_dir: Vector3) -> void:
	_ensure_pools()
	if bucket_idx < 0 or bucket_idx >= _quench_bucket_entries.size():
		return
	if _tipped_buckets.has(bucket_idx):
		return
	_tipped_buckets[bucket_idx] = true

	var raw_e: Variant = _quench_bucket_entries[bucket_idx]
	if not (raw_e is Dictionary):
		return
	var e := raw_e as Dictionary
	var bxf_v: Variant = e.get("base_xf", Transform3D.IDENTITY)
	var bxf: Transform3D = bxf_v as Transform3D if bxf_v is Transform3D else Transform3D.IDENTITY

	var dir_xz := Vector3(tip_dir.x, 0.0, tip_dir.z)
	if dir_xz.length_squared() < 0.0001:
		dir_xz = Vector3(0.88, 0.0, 0.47).normalized()
	else:
		dir_xz = dir_xz.normalized()

	# Rotate +Y rim ~86 deg toward dir_xz and rest neatly on its side at y + 0.16 m
	var axis: Vector3 = Vector3.UP.cross(dir_xz).normalized()
	var tipped_basis: Basis = Basis(axis, deg_to_rad(86.0)) * bxf.basis
	var tipped_origin: Vector3 = bxf.origin + Vector3(0.0, 0.16, 0.0) + dir_xz * 0.12
	_safe_set_mmi_xform(e.get("mmi", null), int(e.get("idx", -1)), Transform3D(tipped_basis, tipped_origin))

	# Cool steam & splash spill along dir_xz (softened aerated-water contrast)
	var spill_p := bxf.origin + dir_xz * 0.48 + Vector3(0.0, 0.06, 0.0)
	_spawn_ripple(spill_p, 0.35, 1.95, 0.90, 0.0, Color(0.26, 0.50, 0.64, 0.22), RIPPLE_PUDDLE, 0.34)
	_spawn_ripple(spill_p + dir_xz * 0.55, 0.28, 1.55, 0.85, 0.14, Color(0.24, 0.48, 0.62, 0.17), RIPPLE_PUDDLE, 0.30)

	var steam_n: int = 4 if _is_perf_mode else 6
	for _i in range(steam_n):
		_spawn_puff(
			spill_p + Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf_range(0.08, 0.26), _rng.randf_range(-0.35, 0.35)),
			dir_xz * _rng.randf_range(0.5, 1.3) + Vector3(_rng.randf_range(-0.4, 0.4), _rng.randf_range(0.95, 1.85), _rng.randf_range(-0.4, 0.4)),
			-0.35, _rng.randf_range(0.65, 1.05), _rng.randf_range(0.34, 0.52), _rng.randf_range(0.95, 1.45),
			Color(0.66, 0.80, 0.88, 0.36), Color(0.55, 0.68, 0.78, 0.0),
			PUFF_SOFT, 0.22
		)
	var drop_n: int = 4 if _is_perf_mode else 6
	for _j in range(drop_n):
		_spawn_puff(
			bxf.origin + Vector3(0.0, 0.24, 0.0),
			dir_xz * _rng.randf_range(1.8, 3.8) + Vector3(_rng.randf_range(-1.1, 1.1), _rng.randf_range(1.4, 2.8), _rng.randf_range(-1.1, 1.1)),
			11.5, _rng.randf_range(0.30, 0.48), 0.14, 0.05,
			Color(0.68, 0.88, 0.98, 0.82), Color(0.45, 0.72, 0.92, 0.0),
			PUFF_SPARK, 0.65
		)


func trigger_chain_sway(origin_world_3d: Vector3, strength: float = 1.0) -> void:
	var str_c: float = clampf(strength, 0.15, 2.5)
	var max_r: float = 18.0 + str_c * 3.0

	for i in range(_chain_mmi_entries.size()):
		var raw_e: Variant = _chain_mmi_entries[i]
		if not (raw_e is Dictionary):
			continue
		var e := raw_e as Dictionary
		var pos: Vector3 = _entry_pos(e)
		var dx: float = pos.x - origin_world_3d.x
		var dz: float = pos.z - origin_world_3d.z
		var dist: float = sqrt(dx * dx + dz * dz)
		if dist > max_r:
			continue
		var fall: float = (1.0 - dist / max_r)
		var imp: float = fall * fall * 0.28 * str_c
		if imp <= 0.005:
			continue
		var pdir := Vector3(dx, 0.0, dz)
		pdir = pdir.normalized() if pdir.length_squared() > 0.001 else Vector3(0.92, 0.0, 0.39)
		_add_sway_impulse(_chain_sway, i, imp, pdir, dist * 0.016, 3.6 + fmod(float(i) * 0.73, 1.3), 1.30, 0.42)

	for bi in range(_banner_mmi_entries.size()):
		if _hidden_banners.has(bi) or _burning_banners.has(bi):
			continue
		var raw_b: Variant = _banner_mmi_entries[bi]
		if not (raw_b is Dictionary):
			continue
		var b := raw_b as Dictionary
		var bpos: Vector3 = _entry_pos(b)
		var dx: float = bpos.x - origin_world_3d.x
		var dz: float = bpos.z - origin_world_3d.z
		var dist: float = sqrt(dx * dx + dz * dz)
		if dist > max_r:
			continue
		var fall: float = (1.0 - dist / max_r)
		var imp: float = fall * fall * 0.20 * str_c
		if imp <= 0.005:
			continue
		var pdir := Vector3(dx, 0.0, maxf(dz, 0.35))
		pdir = pdir.normalized()
		_add_sway_impulse(_banner_sway, bi, imp, pdir, dist * 0.016, 3.1 + fmod(float(bi) * 0.89, 1.1), 1.45, 0.30)


func trigger_abyss_splash(world_xz: Vector3, abyss_y: float, is_volatile: bool) -> void:
	_ensure_pools()
	var sy: float = abyss_y if is_finite(abyss_y) else _abyss_y
	var ring_pos := Vector3(world_xz.x, sy + 0.20, world_xz.z)

	# 3 staggered expanding molten magma rings at y = -18.3 m (fog_disabled, 5-9+ m radius)
	var r_mult: float = 1.48 if is_volatile else 1.0
	var d_mult: float = 1.24 if is_volatile else 1.0
	_spawn_ripple(ring_pos, 1.1, 6.2 * r_mult, 1.32 * d_mult, 0.0, Color(0.94, 0.34, 0.04, 0.58), RIPPLE_MAGMA, 0.86)
	_spawn_ripple(ring_pos + Vector3(0.0, 0.04, 0.0), 0.9, 8.2 * r_mult, 1.58 * d_mult, 0.18, Color(0.88, 0.22, 0.02, 0.48), RIPPLE_MAGMA, 0.80)
	_spawn_ripple(ring_pos + Vector3(0.0, 0.08, 0.0), 0.7, 5.0 * r_mult, 1.15 * d_mult, 0.34, Color(0.96, 0.52, 0.09, 0.44), RIPPLE_MAGMA, 0.88)

	var pf: float = 0.65 if _is_perf_mode else 1.0
	var core_n: int = int(round((18.0 if is_volatile else 11.0) * pf))
	var smoke_n: int = int(round((14.0 if is_volatile else 9.0) * pf))

	# Billowing dark charred-soot smoke spawned first to frame the molten core in crisp chiaroscuro
	for j in range(smoke_n):
		var ang_s: float = _rng.randf_range(0.0, TAU)
		var rad_s: float = _rng.randf_range(0.8, 3.0 if is_volatile else 2.0)
		var p_s := Vector3(world_xz.x + cos(ang_s) * rad_s, sy + 2.0 + _rng.randf_range(0.0, 4.2), world_xz.z + sin(ang_s) * rad_s)
		var sc0_s: float = _rng.randf_range(3.0, 4.8) * (1.26 if is_volatile else 1.0)
		_spawn_puff(
			p_s,
			Vector3(cos(ang_s) * 2.35, _rng.randf_range(14.5, 23.5 if is_volatile else 19.0), sin(ang_s) * 2.35),
			7.4, _rng.randf_range(1.65, 2.35) * d_mult, sc0_s, sc0_s * 1.78,
			Color(0.04, 0.035, 0.038, 0.66), Color(0.025, 0.022, 0.026, 0.0),
			PUFF_SOFT, 0.0
		)

	# Tall dramatic rising molten orange-gold plume breaching y = -4..0 m past chasm rims (0% blown white!)
	for i in range(core_n):
		var frac: float = float(i) / float(maxi(1, core_n - 1))
		var ang: float = _rng.randf_range(0.0, TAU)
		var rad: float = _rng.randf_range(0.35, 1.85 if is_volatile else 1.25)
		var rise_spd: float = lerpf(16.0, 28.0 if is_volatile else 23.0, frac)
		var p_start := Vector3(world_xz.x + cos(ang) * rad, sy + 1.2 + frac * 3.0, world_xz.z + sin(ang) * rad)
		var sc0: float = _rng.randf_range(2.2, 3.6) * (1.28 if is_volatile else 1.0)
		var sc1: float = sc0 * _rng.randf_range(1.45, 1.95)
		_spawn_puff(
			p_start,
			Vector3(cos(ang) * rad * 1.45, rise_spd, sin(ang) * rad * 1.45),
			10.5, _rng.randf_range(1.30, 1.85) * d_mult, sc0, sc1,
			Color(0.92, 0.28, 0.025, 0.48), Color(0.32, 0.04, 0.012, 0.0),
			PUFF_SOFT, 0.64
		)

	# Soaring molten ember sparks climbing past the chasm lip
	var em_n: int = int(round((12.0 if is_volatile else 7.0) * pf))
	for _e in range(em_n):
		var ang_e: float = _rng.randf_range(0.0, TAU)
		_spawn_puff(
			Vector3(world_xz.x + cos(ang_e) * _rng.randf_range(0.2, 1.4), sy + 3.0, world_xz.z + sin(ang_e) * _rng.randf_range(0.2, 1.4)),
			Vector3(cos(ang_e) * _rng.randf_range(2.0, 6.2), _rng.randf_range(20.0, 28.0 if is_volatile else 25.0), sin(ang_e) * _rng.randf_range(2.0, 6.2)),
			11.5, _rng.randf_range(1.35, 2.0), 0.50, 0.18,
			Color(0.96, 0.50, 0.09, 0.92), Color(0.76, 0.16, 0.02, 0.0),
			PUFF_SPARK, 0.94
		)

	if is_volatile:
		# Volatile OIL_CASK / POWDER_BEARER fireball "WHUMP!" crown surging up past the chasm rim
		var fb_n: int = int(round(10.0 * pf))
		for k in range(fb_n):
			var ang_f: float = (TAU * float(k)) / float(maxi(1, fb_n)) + _rng.randf_range(-0.2, 0.2)
			var p_f := Vector3(world_xz.x + cos(ang_f) * 1.8, sy + 6.5, world_xz.z + sin(ang_f) * 1.8)
			_spawn_puff(
				p_f,
				Vector3(cos(ang_f) * 5.2, _rng.randf_range(16.0, 24.0), sin(ang_f) * 5.2),
				10.0, _rng.randf_range(1.25, 1.75), 3.2, 5.6,
				Color(0.94, 0.40, 0.05, 0.48), Color(0.54, 0.08, 0.015, 0.0),
				PUFF_SOFT, 0.72
			)


func launch_overseer_crown(start_world_3d: Vector3, land_world_3d: Vector3) -> void:
	_ensure_pools()
	_ensure_crown_mesh()
	if not is_instance_valid(_crown_mi):
		return

	var rest_y: float = land_world_3d.y + 0.10
	var mid1 := Vector3(lerpf(start_world_3d.x, land_world_3d.x, 0.72), rest_y, lerpf(start_world_3d.z, land_world_3d.z, 0.72))
	var mid2 := Vector3(lerpf(start_world_3d.x, land_world_3d.x, 0.92), rest_y, lerpf(start_world_3d.z, land_world_3d.z, 0.92))
	var land_p := Vector3(land_world_3d.x, rest_y, land_world_3d.z)

	_crown_anim["active"] = true
	_crown_anim["t"] = 0.0
	_crown_anim["dur"] = 1.15
	_crown_anim["start"] = start_world_3d
	_crown_anim["mid1"] = mid1
	_crown_anim["mid2"] = mid2
	_crown_anim["land"] = land_p
	_crown_anim["b1_done"] = false
	_crown_anim["b2_done"] = false
	_crown_anim["spin_vel"] = Vector3(_rng.randf_range(6.0, 9.5), _rng.randf_range(9.0, 14.0), _rng.randf_range(-8.0, -5.0))
	_crown_anim["final_yaw"] = _rng.randf_range(-PI, PI)

	_crown_mi.position = start_world_3d
	_crown_mi.rotation = Vector3.ZERO
	_crown_mi.scale = Vector3(0.96, 0.96, 0.96)
	_crown_mi.visible = true
	_crown_glint_accum = 0.0
	spawn_spark_burst(start_world_3d, Vector3.UP, 6, Color(0.98, 0.78, 0.28))


func reveal_colossus_bust(world_pos_3d: Vector3) -> void:
	_ensure_pools()
	_ensure_colossus_mesh()
	if not is_instance_valid(_colossus_mi):
		return

	var end_y: float = world_pos_3d.y + 0.14
	var start_y: float = world_pos_3d.y - 1.65
	var yaw: float = _find_colossus_mold_yaw()

	_colossus_mi.position = Vector3(world_pos_3d.x, start_y, world_pos_3d.z)
	_colossus_mi.rotation = Vector3(0.0, yaw, 0.0)
	_colossus_mi.scale = Vector3.ONE
	_colossus_mi.visible = true

	_bust_anim["active"] = true
	_bust_anim["t"] = 0.0
	_bust_anim["dur"] = 0.70
	_bust_anim["start_y"] = start_y
	_bust_anim["end_y"] = end_y
	_bust_anim["burst_stage"] = 0

	# Triumphant Masterwork Cast gold ember & ring eruption
	_spawn_ripple(world_pos_3d + Vector3(0.0, 0.26, 0.0), 0.8, 4.6, 1.05, 0.0, Color(0.98, 0.72, 0.18, 0.62), RIPPLE_BELL, 0.88)
	_spawn_ripple(world_pos_3d + Vector3(0.0, 0.30, 0.0), 0.6, 3.6, 0.95, 0.20, Color(0.98, 0.44, 0.08, 0.54), RIPPLE_MAGMA, 0.85)
	_emit_colossus_ember_burst(world_pos_3d + Vector3(0.0, 0.45, 0.0), 16, 6)


func set_survey_pings(world_positions: Array) -> void:
	_ensure_pools()
	_ping_positions.clear()
	for raw_p in world_positions:
		if raw_p is Vector3:
			_ping_positions.append(raw_p as Vector3)
			if _ping_positions.size() >= MAX_PINGS:
				break
	if _ping_positions.is_empty():
		_hide_mmi(_pings_mmi)
	else:
		_step_pings()


func spawn_puddle_ripples(world_positions: Array, origin_3d: Vector3) -> void:
	_ensure_pools()
	var cap: int = 10 if _is_perf_mode else 16
	var spawned: int = 0
	for raw_p in world_positions:
		if not (raw_p is Vector3):
			continue
		var wp := raw_p as Vector3
		var dist: float = Vector2(wp.x - origin_3d.x, wp.z - origin_3d.z).length()
		var delay: float = clampf(dist * 0.045, 0.0, 0.36) + _rng.randf_range(0.0, 0.18)
		var r_jitter: float = _rng.randf_range(0.68, 1.35)
		var r0: float = 0.38 * lerpf(0.76, 1.18, (r_jitter - 0.68) / 0.67)
		var r1: float = 1.90 * r_jitter
		var jitter_xz := Vector3(_rng.randf_range(-0.18, 0.18), 0.055, _rng.randf_range(-0.18, 0.18))
		_spawn_ripple(
			wp + jitter_xz,
			r0, r1, _rng.randf_range(0.78, 1.18),
			delay, Color(0.26, 0.50, 0.64, _rng.randf_range(0.13, 0.19)), RIPPLE_PUDDLE, _rng.randf_range(0.22, 0.34)
		)
		spawned += 1
		if spawned >= cap:
			break


func spawn_cloak_steam_puff(world_pos_3d: Vector3) -> void:
	_ensure_pools()
	var cnt: int = 1 if _is_perf_mode else 2
	for _i in range(cnt):
		var off := Vector3(_rng.randf_range(-0.26, 0.26), _rng.randf_range(0.08, 0.52), _rng.randf_range(-0.24, 0.24))
		_spawn_puff(
			world_pos_3d + off,
			Vector3(_rng.randf_range(-0.22, 0.22), _rng.randf_range(0.85, 1.40), _rng.randf_range(-0.22, 0.22)),
			-0.25, _rng.randf_range(0.62, 0.95), _rng.randf_range(0.28, 0.42), _rng.randf_range(0.76, 1.12),
			Color(0.72, 0.78, 0.84, 0.30), Color(0.62, 0.68, 0.76, 0.0),
			PUFF_SOFT, 0.18
		)


func spawn_bell_ring(world_pos_3d: Vector3, color: Color = Color(1.0, 0.85, 0.45, 0.85)) -> void:
	_ensure_pools()
	var lin_raw: Color = color.srgb_to_linear()
	var lin_c := Color(
		clampf(lin_raw.r * 0.94, 0.0, 0.94),
		clampf(lin_raw.g * 0.92, 0.0, 0.88),
		clampf(lin_raw.b * 0.90, 0.0, 0.86),
		clampf(color.a * 0.54, 0.12, 0.46)
	)
	_spawn_ripple(world_pos_3d + Vector3(0.0, 0.30, 0.0), 0.72, 5.2, 0.88, 0.0, lin_c, RIPPLE_BELL, 0.78)
	# Restrained, wider-staggered trailing fracture echo so Kael's etched brass dread ring stays the hero focal ring
	var inner_c := Color(lin_c.r * 0.96, lin_c.g * 0.86, lin_c.b * 0.78, lin_c.a * 0.52)
	_spawn_ripple(world_pos_3d + Vector3(0.0, 0.34, 0.0), 0.85, 4.1, 0.70, 0.20, inner_c, RIPPLE_BELL, 0.72)
	spawn_spark_burst(world_pos_3d + Vector3(0.0, 0.65, 0.0), Vector3.UP, 6, color)


func spawn_furnace_cone(origin_3d: Vector3, dir_xz: Vector3, length_3d: float) -> void:
	_ensure_pools()
	var fwd := Vector3(dir_xz.x, 0.0, dir_xz.z)
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3(0.0, 0.0, 1.0)
	var right: Vector3 = Vector3.UP.cross(fwd).normalized()
	var cone_len: float = clampf(length_3d, 2.0, 18.0)

	var pf: float = 0.65 if _is_perf_mode else 1.0
	# Rich dark charred-soot billowing puffs behind the flame cone for Diablo IV chiaroscuro contrast
	var soot_n: int = int(round(12.0 * pf))
	for si in range(soot_n):
		var s_frac: float = float(si) / float(maxi(1, soot_n - 1))
		var s_spread: float = _rng.randf_range(-1.0, 1.0) * (0.58 + s_frac * cone_len * 0.42)
		var sp0 := origin_3d + fwd * (0.48 + s_frac * cone_len * 0.45) + right * (s_spread * 0.50) + Vector3(0.0, _rng.randf_range(-0.10, 0.58) + s_frac * 0.40, 0.0)
		var s_spd: float = cone_len * lerpf(1.02, 1.68, s_frac)
		var s_vel: Vector3 = fwd * s_spd + right * (s_spread * 1.55) + Vector3(0.0, _rng.randf_range(0.85, 2.15), 0.0)
		_spawn_puff(
			sp0, s_vel, -0.95, _rng.randf_range(0.72, 1.22),
			lerpf(1.18, 1.85, s_frac), lerpf(2.25, 3.85, s_frac),
			Color(0.02, 0.018, 0.022, 0.78), Color(0.014, 0.012, 0.016, 0.0),
			PUFF_SOFT, 0.0
		)

	var fire_n: int = int(round(10.0 * pf))
	for i in range(fire_n):
		var frac: float = float(i) / float(maxi(1, fire_n - 1))
		var spread: float = _rng.randf_range(-1.0, 1.0) * (0.24 + frac * cone_len * 0.21)
		var v_off: float = _rng.randf_range(-0.16, 0.44) + frac * 0.26
		var p0 := origin_3d + fwd * (0.45 + frac * cone_len * 0.35) + right * (spread * 0.32) + Vector3(0.0, v_off, 0.0)
		var spd: float = cone_len * lerpf(1.45, 2.25, frac)
		var vel: Vector3 = fwd * spd + right * (spread * 1.50) + Vector3(0.0, _rng.randf_range(0.4, 1.5), 0.0)
		var is_tip: bool = (frac > 0.68)
		var c0: Color = Color(0.46, 0.065, 0.012, 0.38) if is_tip else Color(0.92, 0.28, 0.025, 0.46)
		var c1: Color = Color(0.03, 0.016, 0.018, 0.0) if is_tip else Color(0.38, 0.04, 0.01, 0.0)
		var sc0: float = lerpf(0.58, 0.98, frac)
		var sc1: float = lerpf(1.08, 2.05, frac)
		_spawn_puff(p0, vel, -0.5, _rng.randf_range(0.38, 0.70), sc0, sc1, c0, c1, PUFF_SOFT, 0.14 if is_tip else 0.62)

	var emb_n: int = int(round(8.0 * pf))
	for _e in range(emb_n):
		var lat: float = _rng.randf_range(-1.0, 1.0) * cone_len * 0.32
		_spawn_puff(
			origin_3d + fwd * 0.6 + Vector3(0.0, _rng.randf_range(0.4, 1.1), 0.0),
			fwd * _rng.randf_range(cone_len * 1.6, cone_len * 2.5) + right * lat + Vector3(0.0, _rng.randf_range(0.8, 2.6), 0.0),
			4.5, _rng.randf_range(0.38, 0.68), 0.24, 0.08,
			Color(1.0, 0.66, 0.16, 0.94), Color(0.85, 0.22, 0.03, 0.0),
			PUFF_SPARK, 0.96
		)


func spawn_bellows_gust(origin_3d: Vector3, dir_xz: Vector3, length_3d: float) -> void:
	_ensure_pools()
	var fwd := Vector3(dir_xz.x, 0.0, dir_xz.z)
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3(0.0, 0.0, 1.0)
	var right: Vector3 = Vector3.UP.cross(fwd).normalized()
	var gust_len: float = clampf(length_3d, 2.0, 18.0)

	var pf: float = 0.65 if _is_perf_mode else 1.0
	var wind_n: int = int(round(20.0 * pf))
	for i in range(wind_n):
		var frac: float = float(i) / float(maxi(1, wind_n - 1))
		var lat: float = _rng.randf_range(-1.0, 1.0) * (0.28 + frac * gust_len * 0.30)
		var p0 := origin_3d + fwd * (0.35 + frac * gust_len * 0.38) + right * (lat * 0.32) + Vector3(0.0, _rng.randf_range(-0.15, 0.60), 0.0)
		var vel: Vector3 = fwd * (gust_len * _rng.randf_range(1.60, 2.45)) + right * (lat * 1.45) + Vector3(0.0, _rng.randf_range(0.10, 0.90), 0.0)
		_spawn_puff(
			p0, vel, -0.2, _rng.randf_range(0.45, 0.78),
			lerpf(0.75, 1.28, frac), lerpf(1.70, 3.15, frac),
			Color(0.76, 0.68, 0.56, 0.48), Color(0.44, 0.38, 0.36, 0.0),
			PUFF_SOFT, 0.30
		)

	var sp_n: int = int(round(18.0 * pf))
	for _s in range(sp_n):
		var lat_s: float = _rng.randf_range(-1.0, 1.0) * gust_len * 0.38
		_spawn_puff(
			origin_3d + fwd * 0.50 + Vector3(0.0, _rng.randf_range(-0.10, 0.72), 0.0),
			fwd * _rng.randf_range(gust_len * 1.85, gust_len * 2.95) + right * lat_s + Vector3(0.0, _rng.randf_range(0.4, 2.2), 0.0),
			5.0, _rng.randf_range(0.42, 0.72), _rng.randf_range(0.30, 0.44), 0.10,
			Color(1.0, 0.60, 0.12, 0.96), Color(0.84, 0.22, 0.03, 0.0),
			PUFF_SPARK, 0.96
		)


func spawn_spark_burst(world_pos_3d: Vector3, dir: Vector3, count: int = 12, color: Color = Color(1.0, 0.88, 0.55)) -> void:
	_ensure_pools()
	var pf: float = 0.65 if _is_perf_mode else 1.0
	var n: int = clampi(int(round(float(count) * 1.75 * pf)), 1, 36)
	var bias: Vector3 = dir.normalized() * 3.0 if dir.length_squared() > 0.0001 else Vector3(0.0, 2.0, 0.0)
	var lin_raw: Color = color.srgb_to_linear()
	var c0 := Color(
		clampf(lin_raw.r * 0.96, 0.0, 0.94),
		clampf(lin_raw.g * 0.96, 0.0, 0.92),
		clampf(lin_raw.b * 0.96, 0.0, 0.92),
		0.96
	)
	var c1 := Color(c0.r * 0.72, c0.g * 0.42, c0.b * 0.36, 0.0)
	for _i in range(n):
		var ang: float = _rng.randf_range(0.0, TAU)
		var spd: float = _rng.randf_range(2.2, 6.2)
		var vel := bias + Vector3(cos(ang) * spd, _rng.randf_range(1.6, 5.2), sin(ang) * spd)
		_spawn_puff(
			world_pos_3d + Vector3(_rng.randf_range(-0.12, 0.12), _rng.randf_range(-0.06, 0.14), _rng.randf_range(-0.12, 0.12)),
			vel, 11.0, _rng.randf_range(0.34, 0.62), _rng.randf_range(0.24, 0.42), 0.08,
			c0, c1, PUFF_SPARK, 0.96
		)


func scatter_critters_near(world_pos_3d: Vector3, radius_3d: float = 7.0) -> void:
	if _critters.is_empty():
		return
	var r_sq: float = maxf(0.5, radius_3d) * maxf(0.5, radius_3d)
	for raw_c in _critters:
		var c := raw_c as Dictionary
		var st: int = int(c["state"])
		if st == CRITTER_HIDDEN:
			continue
		var cp: Vector3 = c["pos"] as Vector3
		var dx: float = cp.x - world_pos_3d.x
		var dz: float = cp.z - world_pos_3d.z
		if (dx * dx + dz * dz) <= r_sq:
			_trigger_critter_scatter(c, world_pos_3d)


func set_victory_ember_draft(active: bool, exit_world_3d: Vector3) -> void:
	_victory_draft_active = active
	_victory_exit_pos = exit_world_3d
	_victory_emit_accum = 0.0


func set_smokestack_tips(world_positions: Array) -> void:
	var next_tips: Array[Vector3] = []
	for raw_p in world_positions:
		if raw_p is Vector3:
			var wp := raw_p as Vector3
			if wp.is_finite():
				next_tips.append(wp)
	var same: bool = (next_tips.size() == _smokestack_tips.size())
	if same:
		for i in range(next_tips.size()):
			if next_tips[i].distance_squared_to(_smokestack_tips[i]) > 0.0004:
				same = false
				break
	if not same:
		_smokestack_tips = next_tips
		if _smokestack_tips.is_empty():
			_smokestack_emit_accum = 0.0
			_smokestack_cursor = 0
		else:
			_smokestack_cursor = _smokestack_cursor % _smokestack_tips.size()


func set_tempered_maul_emitter(active: bool, world_pos: Vector3) -> void:
	if active and world_pos.is_finite():
		if not _tempered_maul_active:
			_tempered_maul_accum = 0.08
		_tempered_maul_active = true
		_tempered_maul_pos = world_pos
	else:
		_tempered_maul_active = false
		_tempered_maul_accum = 0.0


func set_stalker_reveal_pose(active: bool, world_pos: Vector3 = Vector3.ZERO, yaw: float = 0.0, scale_v: Vector3 = Vector3.ONE) -> void:
	if not active:
		_free_stalker_mi()
		return
	_ensure_pools()
	_ensure_stalker_mi()
	if not is_instance_valid(_stalker_mi):
		return
	_stalker_mi.position = world_pos
	_stalker_mi.rotation = Vector3(0.0, yaw, 0.0)
	_stalker_mi.scale = scale_v
	_stalker_mi.visible = true


func spawn_stalker_claw_scrape(world_pos_3d: Vector3, dir_xz: Vector3 = Vector3(0.0, 0.0, 1.0), progress_01: float = 0.5) -> void:
	_ensure_pools()
	if not world_pos_3d.is_finite():
		return
	var fwd := Vector3(dir_xz.x, 0.0, dir_xz.z)
	fwd = fwd.normalized() if fwd.length_squared() > 0.0001 else Vector3(0.0, 0.0, 1.0)
	var right: Vector3 = Vector3.UP.cross(fwd).normalized()
	var pf: float = 0.65 if _is_perf_mode else 1.0
	var sp_n: int = clampi(int(round(9.0 * pf)), 3, 14)
	var lat_off: float = lerpf(-0.34, 0.34, clampf(progress_01, 0.0, 1.0))
	var scrape_p: Vector3 = world_pos_3d + right * lat_off + Vector3(0.0, 0.14, 0.0)
	for _i in range(sp_n):
		var ang: float = _rng.randf_range(0.0, TAU)
		var vel := Vector3(
			cos(ang) * _rng.randf_range(1.2, 3.2) + fwd.x * 1.1,
			_rng.randf_range(2.8, 6.2),
			sin(ang) * _rng.randf_range(1.2, 3.2) + fwd.z * 1.1
		)
		_spawn_puff(
			scrape_p + Vector3(_rng.randf_range(-0.22, 0.22), _rng.randf_range(-0.08, 0.12), _rng.randf_range(-0.22, 0.22)),
			vel, 10.5, _rng.randf_range(0.32, 0.58), _rng.randf_range(0.22, 0.38), 0.08,
			Color(1.0, 0.64, 0.14, 0.96), Color(0.84, 0.20, 0.03, 0.0),
			PUFF_SPARK, 0.95
		)
	if not _is_perf_mode:
		for _s in range(2):
			_spawn_puff(
				scrape_p + Vector3(_rng.randf_range(-0.28, 0.28), 0.06, _rng.randf_range(-0.28, 0.28)),
				Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf_range(1.1, 2.2), _rng.randf_range(-0.35, 0.35)),
				-0.3, _rng.randf_range(0.55, 0.90), 0.42, 0.92,
				Color(0.03, 0.025, 0.03, 0.62), Color(0.02, 0.018, 0.022, 0.0),
				PUFF_SOFT, 0.0
			)


func spawn_stalker_fire_erupt(world_pos_3d: Vector3) -> void:
	_ensure_pools()
	if not world_pos_3d.is_finite():
		return
	var pf: float = 0.65 if _is_perf_mode else 1.0
	var flame_n: int = clampi(int(round(6.0 * pf)), 2, 10)
	for _i in range(flame_n):
		var ang: float = _rng.randf_range(0.0, TAU)
		var rad: float = _rng.randf_range(0.15, 0.72)
		var off := Vector3(cos(ang) * rad, _rng.randf_range(0.05, 0.45), sin(ang) * rad)
		_spawn_puff(
			world_pos_3d + off,
			Vector3(cos(ang) * 0.45, _rng.randf_range(2.2, 4.4), sin(ang) * 0.45),
			-0.9, _rng.randf_range(0.45, 0.80), _rng.randf_range(0.55, 0.88), _rng.randf_range(1.05, 1.55),
			Color(0.92, 0.32, 0.03, 0.56), Color(0.32, 0.05, 0.015, 0.0),
			PUFF_SOFT, 0.70
		)
	var emb_n: int = clampi(int(round(4.0 * pf)), 2, 6)
	for _e in range(emb_n):
		_spawn_puff(
			world_pos_3d + Vector3(_rng.randf_range(-0.45, 0.45), _rng.randf_range(0.1, 0.6), _rng.randf_range(-0.45, 0.45)),
			Vector3(_rng.randf_range(-0.8, 0.8), _rng.randf_range(2.5, 4.8), _rng.randf_range(-0.8, 0.8)),
			2.8, _rng.randf_range(0.38, 0.65), _rng.randf_range(0.20, 0.32), 0.08,
			Color(0.98, 0.56, 0.12, 0.94), Color(0.82, 0.18, 0.02, 0.0),
			PUFF_SPARK, 0.94
		)


func _free_stalker_mi() -> void:
	for sm in _stalker_mats:
		if is_instance_valid(sm) and sm is ShaderMaterial:
			(sm as ShaderMaterial).set_shader_parameter("gi_tex", null)
			(sm as ShaderMaterial).set_shader_parameter("gi_strength", 0.0)
	_stalker_mats.clear()
	if is_instance_valid(_stalker_mi):
		if _stalker_mi.mesh != null:
			for si in range(_stalker_mi.mesh.get_surface_count()):
				_stalker_mi.set_surface_override_material(si, null)
		if _stalker_mi.get_parent() != null:
			_stalker_mi.get_parent().remove_child(_stalker_mi)
		_stalker_mi.queue_free()
	_stalker_mi = null


func _ensure_stalker_mi() -> void:
	if is_instance_valid(_stalker_mi):
		return
	var mi := MeshInstance3D.new()
	mi.name = "FoundryWowStalkerMI"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 1
	mi.visible = false
	var mesh: Mesh = _load_glb_mesh_safe(STALKER_GLB_PATH)
	var use_vcol: bool = (mesh != null)
	if mesh == null:
		mesh = _build_fallback_stalker_mesh()
	mi.mesh = mesh
	mi.material_override = null

	var mat_soot: Material = _make_stalker_soot_mat(use_vcol)
	var mat_coal: Material = _make_stalker_coal_mat(use_vcol)
	_stalker_mats = [mat_soot, mat_coal]

	for si in range(mesh.get_surface_count()):
		var sname: String = mesh.surface_get_name(si).strip_edges().to_lower()
		var orig_m: Material = mesh.surface_get_material(si)
		if sname == "" and orig_m != null:
			sname = orig_m.resource_name.strip_edges().to_lower()
		var chosen: Material = mat_coal if (sname.contains("coal") or sname.contains("seam") or sname.contains("ember") or si == 1) else mat_soot
		mi.set_surface_override_material(si, chosen)
	add_child(mi)
	_stalker_mi = mi


func _make_stalker_soot_mat(use_vcol: bool = true) -> Material:
	var sh: Shader = _load_grounded_pbr_shader()
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("has_albedo_tex", false)
		sm.set_shader_parameter("has_normal_tex", false)
		sm.set_shader_parameter("has_rough_tex", false)
		sm.set_shader_parameter("has_metal_tex", false)
		sm.set_shader_parameter("use_ao_tex", false)
		sm.set_shader_parameter("albedo_color", Color(0.032, 0.030, 0.036, 1.0))
		sm.set_shader_parameter("roughness_val", 0.58)
		sm.set_shader_parameter("metallic_val", 0.56)
		sm.set_shader_parameter("has_vcol_wear", use_vcol)
		sm.set_shader_parameter("edge_wear_strength", 0.24)
		sm.set_shader_parameter("grime_strength", 0.42)
		sm.set_shader_parameter("dust_strength", 0.08)
		sm.set_shader_parameter("contact_ao_boost", 0.60)
		sm.set_shader_parameter("use_world_base_y", false)
		sm.set_shader_parameter("rim_strength", 0.22)
		sm.set_shader_parameter("rim_color", Color(0.95, 0.36, 0.08))
		sm.set_shader_parameter("gi_strength", 0.0)
		return sm
	var std := StandardMaterial3D.new()
	std.albedo_color = Color(0.032, 0.030, 0.036)
	std.metallic = 0.56
	std.roughness = 0.58
	std.vertex_color_use_as_albedo = false
	return std


func _make_stalker_coal_mat(use_vcol: bool = true) -> Material:
	var std := StandardMaterial3D.new()
	std.albedo_color = Color(0.06, 0.015, 0.004)
	std.roughness = 0.54
	std.metallic = 0.10
	std.emission_enabled = true
	std.emission = Color(0.96, 0.26, 0.025)
	std.emission_energy_multiplier = 1.25
	std.vertex_color_use_as_albedo = false
	if use_vcol:
		std.rim_enabled = true
		std.rim = 0.15
	return std


func _build_fallback_stalker_mesh() -> ArrayMesh:
	var st_s := SurfaceTool.new()
	st_s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var torso := BoxMesh.new()
	torso.size = Vector3(0.46, 0.92, 0.36)
	st_s.append_from(torso, 0, Transform3D(Basis(Vector3.RIGHT, 0.35), Vector3(0.0, 1.15, 0.12)))
	var cowl := BoxMesh.new()
	cowl.size = Vector3(0.32, 0.30, 0.42)
	st_s.append_from(cowl, 0, Transform3D(Basis(Vector3.RIGHT, 0.25), Vector3(0.0, 1.62, 0.58)))
	for sgn in [-1.0, 1.0]:
		var arm := BoxMesh.new()
		arm.size = Vector3(0.10, 0.12, 0.78)
		st_s.append_from(arm, 0, Transform3D(Basis(Vector3.RIGHT, 0.30), Vector3(float(sgn) * 0.32, 1.08, 0.62)))
	var st_c := SurfaceTool.new()
	st_c.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seam := BoxMesh.new()
	seam.size = Vector3(0.10, 0.48, 0.10)
	st_c.append_from(seam, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.20, 0.24)))
	var am := ArrayMesh.new()
	am = st_s.commit(am)
	am.surface_set_name(0, "stalker_soot_iron")
	am = st_c.commit(am)
	am.surface_set_name(1, "stalker_coal_seam")
	return am


func set_overstoke_steam_jets(origins: Array, dirs: Array) -> void:
	var was_empty: bool = _overstoke_steam_jets.is_empty()
	_overstoke_steam_jets.clear()
	var n: int = origins.size()
	for i in range(n):
		var raw_o: Variant = origins[i]
		if not (raw_o is Vector3):
			continue
		var o := raw_o as Vector3
		if not o.is_finite():
			continue
		var d := Vector3.UP
		if i < dirs.size() and dirs[i] is Vector3:
			var raw_d := dirs[i] as Vector3
			if raw_d.is_finite() and raw_d.length_squared() > 0.0001:
				d = raw_d.normalized()
		_overstoke_steam_jets.append({
			"origin": o,
			"dir": d,
			"phase": float(_overstoke_steam_jets.size()) * 0.55,
		})
		if _overstoke_steam_jets.size() >= MAX_OVERSTOKE_STEAM_JETS:
			break
	if _overstoke_steam_jets.is_empty():
		_steam_jet_emit_accum = 0.0
		_steam_jet_cursor = 0
	else:
		_steam_jet_cursor = _steam_jet_cursor % _overstoke_steam_jets.size()
		if was_empty:
			_steam_jet_emit_accum = 0.065


func set_act2_ash_boost(active: bool) -> void:
	_act2_ash_boost = active
	if _ambient_ash_mat != null:
		_ambient_ash_mat.set_shader_parameter("ash_boost", 1.0 if _act2_ash_boost else 0.0)


func emit_kael_cinders(world_pos: Vector3, phase2: bool) -> void:
	if not world_pos.is_finite():
		return
	var min_interval: float = (0.15 if _is_perf_mode else 0.09) if phase2 else (0.24 if _is_perf_mode else 0.16)
	var escalating: bool = phase2 and not _kael_cinder_last_p2
	if not escalating and (_time - _kael_cinder_last_t) < min_interval:
		return
	_ensure_pools()
	if _active_puff_count >= MAX_PUFFS - 10:
		return
	_kael_cinder_last_t = _time
	_kael_cinder_last_p2 = phase2
	var cnt: int = (2 if _is_perf_mode else _rng.randi_range(2, 3)) if phase2 else (1 if _is_perf_mode else _rng.randi_range(1, 2))
	var rad_xz: float = 0.56 if phase2 else 0.42
	var y_lo: float = 0.25 if phase2 else 0.35
	var y_hi: float = 1.95 if phase2 else 1.65
	var lat_spd: float = 1.05 if phase2 else 0.55
	var c0: Color = Color(0.98, 0.62, 0.12, 0.95) if phase2 else Color(0.96, 0.42, 0.05, 0.90)
	var c1: Color = Color(0.86, 0.14, 0.02, 0.0) if phase2 else Color(0.68, 0.10, 0.015, 0.0)
	var add_m: float = 0.95 if phase2 else 0.92
	var grav: float = -0.55 if phase2 else -0.35
	for _i in range(cnt):
		var ang: float = _rng.randf_range(0.0, TAU)
		var r: float = sqrt(_rng.randf()) * rad_xz
		var off := Vector3(cos(ang) * r, _rng.randf_range(y_lo, y_hi), sin(ang) * r)
		var vel := Vector3(
			_rng.randf_range(-lat_spd, lat_spd),
			_rng.randf_range(1.9, 3.6) if phase2 else _rng.randf_range(1.1, 2.3),
			_rng.randf_range(-lat_spd, lat_spd)
		)
		var dur: float = _rng.randf_range(0.56, 0.98) if phase2 else _rng.randf_range(0.48, 0.85)
		var sc0: float = _rng.randf_range(0.20, 0.32) if phase2 else _rng.randf_range(0.14, 0.22)
		var sc1: float = _rng.randf_range(0.07, 0.11) if phase2 else _rng.randf_range(0.05, 0.08)
		_spawn_puff(world_pos + off, vel, grav, dur, sc0, sc1, c0, c1, PUFF_SPARK, add_m)


func trigger_chasm_bats(origin_3d: Vector3 = Vector3.ZERO) -> void:
	_ensure_pools()
	if not _is_foundry or _is_perf_mode or not is_instance_valid(_chasm_bats_mmi):
		return
	var launch_pos: Vector3 = origin_3d
	if not launch_pos.is_finite() or launch_pos == Vector3.ZERO:
		launch_pos = _pick_default_chasm_origin()
	_bats.clear()
	for i in range(MAX_CHASM_BATS):
		var ang: float = (TAU * float(i)) / float(MAX_CHASM_BATS) + _rng.randf_range(-0.28, 0.28)
		var rad: float = _rng.randf_range(0.6, 2.8)
		var sp_pos := launch_pos + Vector3(cos(ang) * rad, _rng.randf_range(-1.2, 1.4), sin(ang) * rad)
		var out_spd: float = _rng.randf_range(2.2, 4.6)
		_bats.append({
			"active": true,
			"pos": sp_pos,
			"vel": Vector3(cos(ang) * out_spd, _rng.randf_range(5.2, 8.8), sin(ang) * out_spd),
			"t": 0.0,
			"dur": _rng.randf_range(2.4, 3.8),
			"phase": float(i) * 1.13 + _rng.randf_range(0.0, TAU),
			"swirl": _rng.randf_range(1.6, 3.2) * (1.0 if (i % 2 == 0) else -1.0),
			"scale": _rng.randf_range(1.15, 1.65),
			"yaw": ang,
		})
	_active_bat_count = _bats.size()
	_step_chasm_bats(0.0)


func trigger_structural_shudder(origin_3d: Vector3, strength: float = 1.0) -> void:
	if not _is_foundry:
		return
	var str_c: float = clampf(strength if is_finite(strength) else 1.0, 0.15, 2.5)
	_shudder_strength = maxf(_shudder_strength, str_c)
	_shudder_t = 0.0
	_shudder_dur = SHUDDER_DURATION_SEC
	_shudder_offset = sin(_shudder_phase + 0.65) * _shudder_strength * 0.16
	if origin_3d.is_finite():
		trigger_chain_sway(origin_3d, str_c)
		scatter_critters_near(origin_3d, 8.5 * clampf(str_c, 0.8, 1.5))
		if not _is_perf_mode and _active_puff_count < MAX_PUFFS - 6:
			var speck_n: int = _rng.randi_range(2, 3)
			for _si in range(speck_n):
				var off := Vector3(_rng.randf_range(-1.8, 1.8), _rng.randf_range(3.6, 4.6), _rng.randf_range(-1.8, 1.8))
				_spawn_puff(
					origin_3d + off,
					Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf_range(-1.4, -0.5), _rng.randf_range(-0.35, 0.35)),
					1.6, _rng.randf_range(0.85, 1.35), _rng.randf_range(0.14, 0.24), _rng.randf_range(0.28, 0.42),
					Color(0.28, 0.24, 0.22, 0.34), Color(0.16, 0.14, 0.14, 0.0),
					PUFF_SOFT, 0.0
				)


func get_structural_shudder_offset() -> float:
	if not _is_foundry or _shudder_strength <= 0.001:
		return 0.0
	return _shudder_offset


func get_active_stats() -> Dictionary:
	var mi_cnt: int = 0
	for ch in get_children():
		if is_instance_valid(ch) and ch is MeshInstance3D:
			mi_cnt += 1
	var crit_cnt: int = 0
	for raw_c in _critters:
		if int((raw_c as Dictionary)["state"]) != CRITTER_HIDDEN:
			crit_cnt += 1
	return {
		"debris": _active_debris_count,
		"critters": crit_cnt,
		"pings": _ping_positions.size(),
		"ripples": _active_ripple_count,
		"crown_vis": is_instance_valid(_crown_mi) and _crown_mi.visible,
		"bust_vis": is_instance_valid(_colossus_mi) and _colossus_mi.visible,
		"mi_count": mi_cnt,
	}


# ==============================================================================
# Pool Initialization (5 MMIs + 2 hidden MIs, 0 OmniLight3Ds)
# ==============================================================================

func _ensure_pools() -> void:
	if _pools_ready:
		return
	_pools_ready = true

	if _shared_flat_quad == null:
		var fq := QuadMesh.new()
		fq.size = Vector2(1.0, 1.0)
		fq.orientation = PlaneMesh.FACE_Y
		_shared_flat_quad = fq

	if _shared_billboard_quad == null:
		var bq := QuadMesh.new()
		bq.size = Vector2(1.0, 1.0)
		bq.orientation = PlaneMesh.FACE_Z
		_shared_billboard_quad = bq

	# 1. FoundryCrittersMM3D (6 cinder-moths + 6 soot-rats)
	var crit_mat := ShaderMaterial.new()
	crit_mat.shader = _get_critter_shader()
	_critters_mmi = _create_pool_mmi("FoundryCrittersMM3D", _get_critter_mesh(), MAX_CRITTERS, true, crit_mat, 2, 0)

	# 2. FoundryWowDebrisMM3D (splinters, steel, iron, amber ore, ingots)
	var deb_mat := ShaderMaterial.new()
	deb_mat.shader = _get_debris_shader()
	_debris_mmi = _create_pool_mmi("FoundryWowDebrisMM3D", _get_debris_mesh(), MAX_DEBRIS, true, deb_mat, 2, 0)

	# 3. FoundryWowPingsMM3D (Saboteur blueprint golden concentric survey rings)
	var ping_mat := ShaderMaterial.new()
	ping_mat.shader = _get_ping_shader()
	ping_mat.render_priority = 5
	_pings_mmi = _create_pool_mmi("FoundryWowPingsMM3D", _shared_flat_quad, MAX_PINGS, true, ping_mat, 2, 0)

	# 4. FoundryWowRipplesMM3D (puddle ripples, warplate bell rings, abyss magma splash rings)
	var rip_mat := ShaderMaterial.new()
	rip_mat.shader = _get_ripple_shader()
	rip_mat.render_priority = 5
	_ripples_mmi = _create_pool_mmi("FoundryWowRipplesMM3D", _shared_flat_quad, MAX_RIPPLES, true, rip_mat, 2, 0)

	# 5. FoundryWowPuffsMM3D (premul-alpha billboards: lava plume, smoke, steam, embers, fire cone, sparks)
	var puff_mat := ShaderMaterial.new()
	puff_mat.shader = _get_puff_shader()
	puff_mat.render_priority = 6
	_puffs_mmi = _create_pool_mmi("FoundryWowPuffsMM3D", _shared_billboard_quad, MAX_PUFFS, true, puff_mat, 2, 0)

	# 6. FoundryAmbientAshMM3D (GPU-animated slow-drifting cooling cinders & charred ash flakes)
	_ambient_ash_mat = ShaderMaterial.new()
	_ambient_ash_mat.shader = _get_ambient_ash_shader()
	_ambient_ash_mat.render_priority = 4
	_ambient_ash_mat.set_shader_parameter("focus_world_pos", Vector3(16.0, 2.0, 12.0))
	_ambient_ash_mat.set_shader_parameter("ash_boost", 1.0 if _act2_ash_boost else 0.0)
	_ambient_ash_mat.set_shader_parameter("ash_time", _ash_sim_time)
	_ambient_ash_mat.set_shader_parameter("bellows_phase", 0.0)
	for szi in range(4):
		_ambient_ash_mat.set_shader_parameter("shaft_zone_%d" % szi, Vector4.ZERO)
	_ambient_ash_mmi = _create_pool_mmi("FoundryAmbientAshMM3D", _shared_billboard_quad, MAX_AMBIENT_ASH_CINEMATIC, true, _ambient_ash_mat, 2, 0)
	_populate_ambient_ash_instances()

	# 7. FoundryMicroDripsMM3D (periodic single overhead aqueduct/pipe droplets, pooled)
	var drip_mat := ShaderMaterial.new()
	drip_mat.shader = _get_drip_shader()
	drip_mat.render_priority = 4
	_micro_drips_mmi = _create_pool_mmi("FoundryMicroDripsMM3D", _shared_billboard_quad, MAX_MICRO_DRIPS, true, drip_mat, 2, 0)

	# 8. FoundryChasmBatsMM3D (dark winged abyss silhouettes, hidden until triggered)
	var bat_mat := ShaderMaterial.new()
	bat_mat.shader = _get_bat_shader()
	_chasm_bats_mmi = _create_pool_mmi("FoundryChasmBatsMM3D", _get_critter_mesh(), MAX_CHASM_BATS, true, bat_mat, 2, 0)

	# 9. FoundryWowCrownMI (1 permanent MI, hidden until launch_overseer_crown)
	_crown_mi = MeshInstance3D.new()
	_crown_mi.name = "FoundryWowCrownMI"
	_crown_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_crown_mi.layers = 1
	_crown_mi.visible = false
	add_child(_crown_mi)

	# 7. FoundryWowColossusMI (1 permanent MI, hidden until reveal_colossus_bust)
	_colossus_mi = MeshInstance3D.new()
	_colossus_mi.name = "FoundryWowColossusMI"
	_colossus_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_colossus_mi.layers = 1
	_colossus_mi.visible = false
	add_child(_colossus_mi)

	_apply_map_aabb()


func _create_pool_mmi(
	node_name: String,
	mesh: Mesh,
	capacity: int,
	use_custom: bool,
	mat_override: Material,
	layer_mask: int,
	init_vis_count: int
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = use_custom
	mm.mesh = mesh
	mm.instance_count = capacity
	mm.visible_instance_count = init_vis_count
	for i in range(capacity):
		mm.set_instance_transform(i, Transform3D(ZERO_BASIS, Vector3.ZERO))
		mm.set_instance_color(i, Color.WHITE)
		if use_custom:
			mm.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat_override
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.layers = layer_mask
	mmi.visibility_range_end = 0.0
	mmi.custom_aabb = _map_aabb
	mmi.visible = (init_vis_count > 0)
	add_child(mmi)
	return mmi


func _apply_map_aabb() -> void:
	for mmi in [_critters_mmi, _debris_mmi, _pings_mmi, _ripples_mmi, _puffs_mmi, _ambient_ash_mmi, _micro_drips_mmi, _chasm_bats_mmi]:
		if is_instance_valid(mmi):
			(mmi as MultiMeshInstance3D).custom_aabb = _map_aabb


func _hide_mmi(mmi: MultiMeshInstance3D) -> void:
	if is_instance_valid(mmi):
		if mmi.multimesh != null:
			mmi.multimesh.visible_instance_count = 0
		mmi.visible = false


# ==============================================================================
# Critters (6 Cinder-Moths + 6 Soot-Rats)
# ==============================================================================

func _is_brazier_dict_lit(e: Dictionary) -> bool:
	if e.is_empty():
		return false
	if int(e.get("hp", 1)) <= 0 or bool(e.get("dead_handled", false)):
		return false
	if str(e.get("prop_kind", "")) != "BRAZIER":
		return false
	if bool(e.get("snuffed", false)) or bool(e.get("tipped", false)) or not bool(e.get("lit", true)):
		return false
	return true


func _collect_moth_anchor_dicts(exclude_ent: Dictionary = {}) -> Dictionary:
	var braziers: Array[Dictionary] = []
	var furnaces: Array[Dictionary] = []
	var sconces: Array[Dictionary] = []
	if is_instance_valid(_m):
		var ents_v: Variant = _m.get("entities")
		if ents_v is Array:
			for raw_e in ents_v as Array:
				if not (raw_e is Dictionary):
					continue
				var e := raw_e as Dictionary
				if not exclude_ent.is_empty() and is_same(e, exclude_ent):
					continue
				if str(e.get("kind", "")) == "PROP" and _is_brazier_dict_lit(e):
					var ep_v: Variant = e.get("pos", Vector2i(-1, -1))
					if ep_v is Vector2i and (ep_v as Vector2i).x >= 0:
						braziers.append({"ent": e, "kind": "brazier", "pos": _tile_to_world_3d(ep_v as Vector2i)})

		var lms_v: Variant = _m.get("scenic_landmarks")
		if lms_v is Array:
			for raw_lm in lms_v as Array:
				if not (raw_lm is Dictionary):
					continue
				var lm := raw_lm as Dictionary
				if str(lm.get("kind", "")) == "BLAST_FURNACE":
					var lp_v: Variant = lm.get("pos", Vector2i(-1, -1))
					if lp_v is Vector2i and (lp_v as Vector2i).x >= 0:
						var lp := lp_v as Vector2i
						var ldir_v: Variant = lm.get("dir", Vector2i(0, 1))
						var ldir: Vector2i = ldir_v as Vector2i if ldir_v is Vector2i else Vector2i(0, 1)
						furnaces.append({"ent": {}, "kind": "furnace", "pos": _tile_to_world_3d(lp + ldir)})

		if braziers.is_empty() and furnaces.is_empty():
			var sc_v: Variant = _m.get("wall_sconces")
			if sc_v is Array:
				for raw_s in sc_v as Array:
					if raw_s is Dictionary:
						var sp_v: Variant = (raw_s as Dictionary).get("pos", Vector2i(-1, -1))
						if sp_v is Vector2i and (sp_v as Vector2i).x >= 0:
							sconces.append({"ent": {}, "kind": "sconce", "pos": _tile_to_world_3d((sp_v as Vector2i) + Vector2i(0, 1))})
							if sconces.size() >= 6:
								break
	return {"braziers": braziers, "furnaces": furnaces, "sconces": sconces}


func _find_nearest_lit_moth_anchor(from_pos: Vector3, dead_ent: Dictionary) -> Dictionary:
	var pool_d: Dictionary = _collect_moth_anchor_dicts(dead_ent)
	var braziers: Array = pool_d["braziers"] as Array
	var furnaces: Array = pool_d["furnaces"] as Array
	var sconces: Array = pool_d["sconces"] as Array
	var candidates: Array = braziers if not braziers.is_empty() else (furnaces if not furnaces.is_empty() else sconces)
	if candidates.is_empty():
		return {}
	var best: Dictionary = {}
	var best_d2: float = 1e12
	for raw_a in candidates:
		var ad := raw_a as Dictionary
		var ap: Vector3 = ad["pos"] as Vector3
		var d2: float = Vector2(ap.x - from_pos.x, ap.z - from_pos.z).length_squared()
		if d2 < best_d2:
			best_d2 = d2
			best = ad
	return best


func _relocate_moth_from_dead_light(c: Dictionary) -> void:
	var dead_ent: Dictionary = c.get("anchor_ent", {}) as Dictionary
	var cp: Vector3 = c["pos"] as Vector3
	var next_a: Dictionary = _find_nearest_lit_moth_anchor(cp, dead_ent)
	var hover_y: float = float(c.get("hover_y", 1.45))
	if not next_a.is_empty():
		var np: Vector3 = next_a["pos"] as Vector3
		c["anchor_ent"] = next_a["ent"]
		c["anchor_kind"] = str(next_a["kind"])
		c["home"] = Vector3(np.x, np.y + hover_y, np.z)
	else:
		c["anchor_ent"] = {}
		c["anchor_kind"] = "fallback"
	if int(c["state"]) == CRITTER_IDLE:
		var ang: float = _rng.randf_range(0.0, TAU)
		c["state"] = CRITTER_SCATTER
		c["state_t"] = 0.0
		c["target"] = cp + Vector3(cos(ang) * _rng.randf_range(1.4, 2.6), _rng.randf_range(1.8, 3.2), sin(ang) * _rng.randf_range(1.4, 2.6))


func _is_player_swinging_or_slamming() -> bool:
	if not is_instance_valid(_m):
		return false
	var sh_v: Variant = _m.get("shake_strength")
	if (sh_v is float or sh_v is int) and float(sh_v) >= 0.25:
		return true
	var pe_v: Variant = _m.get("player_ent")
	if pe_v is Dictionary:
		var pe := pe_v as Dictionary
		if bool(pe.get("attacking", false)):
			return true
		for tk in ["attack_timer", "swing_timer", "slam_timer", "dash_timer", "action_timer"]:
			var tv: Variant = pe.get(tk, 0.0)
			if (tv is float or tv is int) and float(tv) > 0.01:
				return true
	return false


func _init_critters() -> void:
	_critters.clear()
	var pool_d: Dictionary = _collect_moth_anchor_dicts()
	var b_anchors: Array = pool_d["braziers"] as Array
	var f_anchors: Array = pool_d["furnaces"] as Array
	var s_anchors: Array = pool_d["sconces"] as Array
	var moth_anchors: Array = b_anchors if not b_anchors.is_empty() else (f_anchors if not f_anchors.is_empty() else s_anchors)
	var rat_anchors: Array = []

	# Prefer floor_grate_tiles as soot-rat homes so disturbed rats bolt straight into grate slots
	if is_instance_valid(_m):
		var grates_v: Variant = _m.get("floor_grate_tiles")
		if grates_v is Dictionary:
			for gk in (grates_v as Dictionary).keys():
				if gk is Vector2i:
					rat_anchors.append({"pos": _tile_to_world_3d(gk as Vector2i), "is_grate": true})

	if rat_anchors.size() < 6:
		for tk in _decor_kind_by_tile.keys():
			if not (tk is Vector2i):
				continue
			if str(_decor_kind_by_tile[tk]) == "CRATE_STACK":
				rat_anchors.append({"pos": _tile_to_world_3d(tk as Vector2i), "is_grate": false})
	if rat_anchors.size() < 6:
		for tk2 in _decor_kind_by_tile.keys():
			if not (tk2 is Vector2i):
				continue
			if str(_decor_kind_by_tile[tk2]) == "SUPPLY_BARRELS":
				rat_anchors.append({"pos": _tile_to_world_3d(tk2 as Vector2i), "is_grate": false})
				if rat_anchors.size() >= 8:
					break

	if moth_anchors.is_empty():
		moth_anchors.append({"ent": {}, "kind": "fallback", "pos": Vector3(14.0, 1.15, 10.0)})
	if rat_anchors.is_empty():
		rat_anchors.append({"pos": Vector3(10.0, 1.15, 12.0), "is_grate": false})

	# Spawn 6 light-reactive cinder-moths
	for mi in range(MOTH_COUNT):
		var a_idx: int = mi % moth_anchors.size()
		var ad := moth_anchors[a_idx] as Dictionary
		var base_p: Vector3 = ad["pos"] as Vector3
		var hover_y: float = _rng.randf_range(1.10, 1.95)
		var home := Vector3(base_p.x, base_p.y + hover_y, base_p.z)
		var orbit_r: float = _rng.randf_range(0.55, 1.18)
		var ph: float = float(mi) * 1.17 + _rng.randf_range(0.0, TAU)
		var col := Color(
			_rng.randf_range(0.78, 0.94),
			_rng.randf_range(0.11, 0.22),
			_rng.randf_range(0.008, 0.025),
			1.0
		)
		_critters.append({
			"is_moth": true,
			"anchor_ent": ad["ent"],
			"anchor_kind": str(ad["kind"]),
			"hover_y": hover_y,
			"home": home,
			"pos": home + Vector3(cos(ph) * orbit_r, 0.0, sin(ph) * orbit_r),
			"target": home,
			"yaw": ph + PI * 0.5,
			"phase": ph,
			"orbit_r": orbit_r,
			"speed": _rng.randf_range(1.45, 2.25) * (1.0 if (mi % 2 == 0) else -1.0),
			"pause_t": 0.0,
			"state": CRITTER_IDLE,
			"state_t": 0.0,
			"hide_t": 0.0,
			"emerge_t": 1.0,
			"scale": _rng.randf_range(0.42, 0.60),
			"col": col,
		})

	# Spawn 6 grate-darting soot-rats
	for ri in range(MAX_CRITTERS - MOTH_COUNT):
		var r_idx: int = ri % rat_anchors.size()
		var rd := rat_anchors[r_idx] as Dictionary
		var r_base: Vector3 = rd["pos"] as Vector3
		var is_grate: bool = bool(rd["is_grate"])
		var r_home := Vector3(r_base.x, r_base.y + 0.05, r_base.z)
		var r_ph: float = float(ri) * 1.63 + _rng.randf_range(0.0, TAU)
		var r_off := Vector3(cos(r_ph) * 0.55, 0.0, sin(r_ph) * 0.55)
		var shade: float = _rng.randf_range(0.08, 0.13)
		_critters.append({
			"is_moth": false,
			"is_grate": is_grate,
			"grate_pos": r_base,
			"home": r_home,
			"pos": r_home + r_off,
			"target": r_home + r_off,
			"yaw": r_ph,
			"phase": r_ph,
			"orbit_r": _rng.randf_range(0.45, 1.25),
			"speed": _rng.randf_range(1.85, 2.75),
			"pause_t": _rng.randf_range(0.4, 2.2),
			"state": CRITTER_IDLE,
			"state_t": 0.0,
			"hide_t": 0.0,
			"emerge_t": 1.0,
			"scale": _rng.randf_range(0.84, 1.14),
			"col": Color(shade, shade * 0.94, shade * 1.08, 1.0),
		})


func _trigger_critter_scatter(c: Dictionary, threat_pos: Vector3) -> void:
	var is_moth: bool = bool(c["is_moth"])
	var cp: Vector3 = c["pos"] as Vector3
	var escape: Vector3
	if not is_moth and bool(c.get("is_grate", false)):
		escape = (c.get("grate_pos", c["home"]) as Vector3) + Vector3(0.0, -0.08, 0.0)
	else:
		escape = _find_nearest_wall_escape(cp, threat_pos)
		if is_moth:
			escape.y = cp.y + _rng.randf_range(1.6, 2.8)
		else:
			escape.y = cp.y
	c["state"] = CRITTER_SCATTER
	c["state_t"] = 0.0
	c["target"] = escape


func _find_nearest_wall_escape(from_pos: Vector3, threat_pos: Vector3) -> Vector3:
	var away := Vector3(from_pos.x - threat_pos.x, 0.0, from_pos.z - threat_pos.z)
	away = away.normalized() if away.length_squared() > 0.001 else Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0)).normalized()
	if is_instance_valid(_m):
		var walls_v: Variant = _m.get("walls")
		if walls_v is Dictionary:
			var walls := walls_v as Dictionary
			var gx: int = int(floor(from_pos.x / TILE_3D))
			var gz: int = int(floor(from_pos.z / TILE_3D))
			var best_score: float = 1e9
			var best_p := Vector3.ZERO
			var found: bool = false
			for dz in range(-5, 6):
				for dx in range(-5, 6):
					if dx == 0 and dz == 0:
						continue
					var tp := Vector2i(gx + dx, gz + dz)
					if not walls.has(tp):
						continue
					var wp := Vector3((float(tp.x) + 0.5) * TILE_3D, from_pos.y, (float(tp.y) + 0.5) * TILE_3D)
					var to_w := Vector3(wp.x - from_pos.x, 0.0, wp.z - from_pos.z)
					var d: float = to_w.length()
					if d < 0.2:
						continue
					var align: float = to_w.normalized().dot(away)
					var score: float = d * (1.35 - align * 0.45)
					if score < best_score:
						best_score = score
						best_p = wp - to_w.normalized() * 0.82
						found = true
			if found:
				return best_p
	return from_pos + away * 4.2


func _step_critters(dt: float, player_pos: Vector3, player_fast: bool) -> void:
	var scatter_r_sq: float = 49.0 # 7.0 m (3.5 t)
	var safe_r_sq: float = 56.25 # 7.5 m before emerging timer counts
	var startled: bool = player_fast or _is_player_swinging_or_slamming()
	for raw_c in _critters:
		var c := raw_c as Dictionary
		var st: int = int(c["state"])
		var is_moth: bool = bool(c["is_moth"])
		if is_moth and str(c.get("anchor_kind", "")) == "brazier":
			if not _is_brazier_dict_lit(c.get("anchor_ent", {}) as Dictionary):
				_relocate_moth_from_dead_light(c)
				st = int(c["state"])
		var home: Vector3 = c["home"] as Vector3
		var pos: Vector3 = c["pos"] as Vector3
		var ph: float = float(c["phase"])

		if st == CRITTER_HIDDEN:
			var hdx: float = home.x - player_pos.x
			var hdz: float = home.z - player_pos.z
			if (hdx * hdx + hdz * hdz) > safe_r_sq:
				var ht: float = float(c["hide_t"]) + dt
				c["hide_t"] = ht
				if ht >= CRITTER_EMERGE_TIME:
					c["state"] = CRITTER_IDLE
					c["hide_t"] = 0.0
					c["emerge_t"] = 0.0
					c["pos"] = home + Vector3(_rng.randf_range(-0.35, 0.35), 0.0, _rng.randf_range(-0.35, 0.35))
					c["target"] = home
					c["pause_t"] = _rng.randf_range(0.4, 1.4)
			continue

		if startled and st == CRITTER_IDLE:
			var pdx: float = pos.x - player_pos.x
			var pdz: float = pos.z - player_pos.z
			if (pdx * pdx + pdz * pdz) <= scatter_r_sq:
				_trigger_critter_scatter(c, player_pos)
				st = CRITTER_SCATTER

		var em_t: float = minf(1.0, float(c["emerge_t"]) + dt * 1.6)
		c["emerge_t"] = em_t

		if st == CRITTER_IDLE:
			if is_moth:
				var spd: float = float(c["speed"])
				var ang: float = ph + _time * spd
				var r: float = float(c["orbit_r"]) + sin(_time * 1.9 + ph) * 0.16
				var nx: float = home.x + cos(ang) * r
				var nz: float = home.z + sin(ang) * r
				var ny: float = home.y + sin(_time * 3.1 + ph * 1.7) * 0.24
				var move_v := Vector3(nx - pos.x, 0.0, nz - pos.z)
				if move_v.length_squared() > 0.00001:
					c["yaw"] = atan2(move_v.x, move_v.z)
				c["pos"] = Vector3(nx, ny, nz)
			else:
				var pt: float = float(c["pause_t"])
				if pt > 0.0:
					c["pause_t"] = pt - dt
					if pt - dt <= 0.0:
						var a_new: float = _rng.randf_range(0.0, TAU)
						var d_new: float = _rng.randf_range(0.25, float(c["orbit_r"]))
						var cand := Vector3(home.x + cos(a_new) * d_new, home.y, home.z + sin(a_new) * d_new)
						if not _is_blocked_tile(cand):
							c["target"] = cand
				else:
					var tgt: Vector3 = c["target"] as Vector3
					var to_t := Vector3(tgt.x - pos.x, 0.0, tgt.z - pos.z)
					var dist: float = to_t.length()
					if dist <= 0.08:
						c["pause_t"] = _rng.randf_range(0.65, 2.45)
					else:
						var dir_n: Vector3 = to_t / dist
						var move_step: float = minf(dist, float(c["speed"]) * dt)
						var next_p := Vector3(pos.x + dir_n.x * move_step, home.y, pos.z + dir_n.z * move_step)
						c["pos"] = next_p
						c["yaw"] = atan2(dir_n.x, dir_n.z)
		elif st == CRITTER_SCATTER:
			var sc_t: float = float(c["state_t"]) + dt
			c["state_t"] = sc_t
			var esc: Vector3 = c["target"] as Vector3
			var to_e: Vector3 = esc - pos
			var dist_e: float = to_e.length()
			var esc_spd: float = 6.4 if is_moth else 7.6
			if dist_e > 0.05:
				var dn: Vector3 = to_e / dist_e
				pos += dn * minf(dist_e, esc_spd * dt)
				c["pos"] = pos
				if Vector2(dn.x, dn.z).length_squared() > 0.001:
					c["yaw"] = atan2(dn.x, dn.z)
			if dist_e <= 0.22 or sc_t >= 0.85:
				c["state"] = CRITTER_HIDDEN
				c["hide_t"] = 0.0

	_sync_critters_mm()


func _sync_critters_mm() -> void:
	if not is_instance_valid(_critters_mmi) or _critters_mmi.multimesh == null:
		return
	var mm: MultiMesh = _critters_mmi.multimesh
	var vis_n: int = 0
	for raw_c in _critters:
		var c := raw_c as Dictionary
		var st: int = int(c["state"])
		if st == CRITTER_HIDDEN:
			continue
		var is_moth: bool = bool(c["is_moth"])
		var pos: Vector3 = c["pos"] as Vector3
		var yaw: float = float(c["yaw"])
		var sc: float = float(c["scale"]) * float(c["emerge_t"])
		if st == CRITTER_SCATTER:
			if not is_moth and bool(c.get("is_grate", false)):
				sc *= clampf(1.0 - float(c["state_t"]) * 2.2, 0.0, 1.0)
			else:
				sc *= clampf(1.0 - float(c["state_t"]) * 1.1, 0.15, 1.0)
		var b_sc: Vector3 = Vector3(sc * 1.05, sc * 0.85, sc * 0.92) if is_moth else Vector3(sc * 0.92, sc * 0.88, sc * 1.38)
		var pitch: float = (sin(_time * 8.0 + float(c["phase"])) * 0.14) if is_moth else 0.0
		var b := (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)).scaled_local(b_sc)
		mm.set_instance_transform(vis_n, Transform3D(b, pos))
		mm.set_instance_color(vis_n, c["col"] as Color)
		mm.set_instance_custom_data(vis_n, Color(1.0 if is_moth else 0.0, float(c["phase"]), 1.0 if st == CRITTER_SCATTER else 0.0, 0.0))
		vis_n += 1
		if vis_n >= MAX_CRITTERS:
			break
	mm.visible_instance_count = vis_n
	_critters_mmi.visible = (vis_n > 0)


# ==============================================================================
# Debris Pool (Wood, Barrel Staves, Steel, Iron, Amber Ore, Gleaming Ingots)
# ==============================================================================

func _emit_debris_batch(origin: Vector3, count: int, style: String, bias: Vector3, is_ingot: bool, src_tile: Vector2i = Vector2i(-1, -1)) -> void:
	for _i in range(count):
		var ang: float = _rng.randf_range(0.0, TAU)
		var spd: float = _rng.randf_range(1.6, 4.4)
		var vel := bias + Vector3(cos(ang) * spd, _rng.randf_range(2.8, 5.8), sin(ang) * spd)
		var sc: Vector3
		var col: Color
		var metal: float = 0.08
		var rough: float = 0.82
		var emit: float = 0.0
		var bounce: float = 0.34
		match style:
			"WOOD":
				sc = Vector3(_rng.randf_range(0.08, 0.14), _rng.randf_range(0.032, 0.055), _rng.randf_range(0.32, 0.56))
				var warm: float = _rng.randf_range(0.85, 1.25)
				col = Color(0.24 * warm, 0.13 * warm, 0.06 * warm, 1.0)
				metal = 0.02
				rough = 0.86
			"STAVE":
				sc = Vector3(_rng.randf_range(0.10, 0.16), _rng.randf_range(0.035, 0.058), _rng.randf_range(0.30, 0.50))
				var sw: float = _rng.randf_range(0.80, 1.18)
				col = Color(0.17 * sw, 0.10 * sw, 0.055 * sw, 1.0)
				metal = 0.04
				rough = 0.84
			"STEEL":
				sc = Vector3(_rng.randf_range(0.055, 0.095), _rng.randf_range(0.022, 0.036), _rng.randf_range(0.38, 0.64))
				var st_b: float = _rng.randf_range(0.85, 1.15)
				col = Color(0.46 * st_b, 0.50 * st_b, 0.58 * st_b, 1.0)
				metal = 0.90
				rough = 0.24
				emit = 0.10
				bounce = 0.42
			"ORE":
				var o_s: float = _rng.randf_range(0.80, 1.28)
				sc = Vector3(0.22 * o_s, 0.15 * o_s, 0.20 * o_s)
				var hot_ore: bool = (_rng.randf() < 0.68)
				col = Color(0.62, 0.26, 0.05, 1.0) if hot_ore else Color(0.28, 0.13, 0.06, 1.0)
				metal = 0.52
				rough = 0.40
				emit = 0.30 if hot_ore else 0.08
				bounce = 0.32
			"INGOT":
				sc = Vector3(0.14, 0.095, 0.32)
				var ig_v: float = _rng.randf_range(0.88, 1.10)
				col = Color(0.36 * ig_v, 0.22 * ig_v, 0.055 * ig_v, 1.0)
				metal = 0.94
				rough = 0.24
				emit = 0.04
				bounce = 0.44
			"ARMOR_CUIRASS":
				sc = Vector3(_rng.randf_range(0.34, 0.46), _rng.randf_range(0.065, 0.095), _rng.randf_range(0.38, 0.52))
				var ac_v: float = _rng.randf_range(0.86, 1.14)
				col = Color(0.11 * ac_v, 0.125 * ac_v, 0.16 * ac_v, 1.0)
				metal = 0.88
				rough = 0.28
				emit = 0.04
				bounce = 0.44
			"ARMOR_PAULDRON":
				sc = Vector3(_rng.randf_range(0.24, 0.34), _rng.randf_range(0.12, 0.19), _rng.randf_range(0.24, 0.34))
				var ap_v: float = _rng.randf_range(0.86, 1.16)
				col = Color(0.13 * ap_v, 0.145 * ap_v, 0.18 * ap_v, 1.0)
				metal = 0.86
				rough = 0.30
				emit = 0.05
				bounce = 0.48
			"BRASS_TRIM":
				sc = Vector3(_rng.randf_range(0.09, 0.16), _rng.randf_range(0.025, 0.045), _rng.randf_range(0.16, 0.28))
				var bt_v: float = _rng.randf_range(0.88, 1.12)
				col = Color(0.56 * bt_v, 0.38 * bt_v, 0.11 * bt_v, 1.0)
				metal = 0.94
				rough = 0.22
				emit = 0.14
				bounce = 0.46
			_:
				# IRON
				sc = Vector3(_rng.randf_range(0.11, 0.20), _rng.randf_range(0.04, 0.075), _rng.randf_range(0.14, 0.28))
				col = Color(0.14, 0.15, 0.18, 1.0)
				metal = 0.78
				rough = 0.44
				bounce = 0.38

		var p0 := origin + Vector3(_rng.randf_range(-0.22, 0.22), _rng.randf_range(0.0, 0.20), _rng.randf_range(-0.22, 0.22))
		var entry := {
			"active": true,
			"seq": _debris_seq,
			"is_ingot": is_ingot,
			"tile": src_tile,
			"pos": p0,
			"vel": vel,
			"rot": Vector3(_rng.randf_range(0.0, TAU), _rng.randf_range(0.0, TAU), _rng.randf_range(0.0, TAU)),
			"avel": Vector3(_rng.randf_range(-9.0, 9.0), _rng.randf_range(-10.0, 10.0), _rng.randf_range(-9.0, 9.0)),
			"scale": sc,
			"col": col,
			"custom": Color(metal, rough, emit, 0.0),
			"bounce": bounce,
			"bounces": 0,
			"settled": false,
			"pulling": false,
			"pull_target": Vector3.ZERO,
			"pull_t": 0.0,
		}
		_debris_seq += 1
		_insert_debris(entry)

	_has_moving_debris = true
	_sync_debris_mm()
	_debris_dirty = false


func _insert_debris(entry: Dictionary) -> void:
	# Reuse an inactive slot first
	for i in range(_debris.size()):
		if not bool((_debris[i] as Dictionary)["active"]):
			_debris[i] = entry
			return
	if _debris.size() < MAX_DEBRIS:
		_debris.append(entry)
		return
	# Pool full: recycle oldest non-ingot (preferring settled non-ingot), fallback oldest overall
	var best_idx: int = 0
	var best_rank: int = 99
	var best_seq: int = 2147483647
	for i in range(_debris.size()):
		var d := _debris[i] as Dictionary
		var rank: int = 0 if (not bool(d["is_ingot"]) and bool(d["settled"])) else (1 if not bool(d["is_ingot"]) else 2)
		var sq: int = int(d["seq"])
		if rank < best_rank or (rank == best_rank and sq < best_seq):
			best_rank = rank
			best_seq = sq
			best_idx = i
	_debris[best_idx] = entry


func _step_debris(dt: float) -> void:
	var any_moving: bool = false
	for raw_d in _debris:
		var d := raw_d as Dictionary
		if not bool(d["active"]):
			continue
		if bool(d["pulling"]):
			any_moving = true
			var pt: float = float(d["pull_t"]) + dt
			d["pull_t"] = pt
			var pos: Vector3 = d["pos"] as Vector3
			var tgt: Vector3 = d["pull_target"] as Vector3
			var to_t: Vector3 = tgt - pos
			var dist: float = to_t.length()
			if dist <= 0.65 or pt >= 0.95:
				d["active"] = false
				_spawn_puff(
					tgt, Vector3(_rng.randf_range(-1.2, 1.2), 1.8, _rng.randf_range(-1.2, 1.2)),
					8.0, 0.24, 0.26, 0.06,
					Color(0.98, 0.82, 0.34, 0.94), Color(0.82, 0.44, 0.08, 0.0),
					PUFF_SPARK, 0.96
				)
				_debris_dirty = true
				continue
			var dir_n: Vector3 = to_t / dist
			var vel: Vector3 = d["vel"] as Vector3
			vel = vel.lerp(dir_n * (18.0 + pt * 18.0), clampf(dt * 12.0, 0.0, 1.0))
			d["vel"] = vel
			d["pos"] = pos + vel * dt
			d["rot"] = (d["rot"] as Vector3) + (d["avel"] as Vector3) * dt
			_debris_dirty = true
		elif not bool(d["settled"]):
			any_moving = true
			var pos: Vector3 = d["pos"] as Vector3
			var vel: Vector3 = d["vel"] as Vector3
			vel.y -= 17.5 * dt
			pos += vel * dt
			var sc: Vector3 = d["scale"] as Vector3
			var floor_y: float = _sample_floor_y(pos.x, pos.z, pos.y)
			var rest_y: float = floor_y + sc.y * 0.52
			if pos.y <= rest_y:
				if floor_y <= _abyss_y + 1.0:
					d["active"] = false
					_debris_dirty = true
					continue
				pos.y = rest_y
				var bounces: int = int(d["bounces"]) + 1
				d["bounces"] = bounces
				vel.x *= 0.56
				vel.z *= 0.56
				vel.y = absf(vel.y) * float(d["bounce"])
				d["avel"] = (d["avel"] as Vector3) * 0.48
				if bounces >= 3 or (absf(vel.y) < 0.72 and Vector2(vel.x, vel.z).length() < 0.55):
					vel = Vector3.ZERO
					d["settled"] = true
					var r_cur: Vector3 = d["rot"] as Vector3
					d["rot"] = Vector3(0.0, r_cur.y, 0.0)
			d["pos"] = pos
			d["vel"] = vel
			if not bool(d["settled"]):
				d["rot"] = (d["rot"] as Vector3) + (d["avel"] as Vector3) * dt
			_debris_dirty = true

	_has_moving_debris = any_moving
	if _debris_dirty:
		_sync_debris_mm()
		_debris_dirty = false


func _sync_debris_mm() -> void:
	if not is_instance_valid(_debris_mmi) or _debris_mmi.multimesh == null:
		return
	var mm: MultiMesh = _debris_mmi.multimesh
	var vis_n: int = 0
	for raw_d in _debris:
		var d := raw_d as Dictionary
		if not bool(d["active"]):
			continue
		var r: Vector3 = d["rot"] as Vector3
		var b := Basis.from_euler(r).scaled_local(d["scale"] as Vector3)
		mm.set_instance_transform(vis_n, Transform3D(b, d["pos"] as Vector3))
		mm.set_instance_color(vis_n, d["col"] as Color)
		mm.set_instance_custom_data(vis_n, d["custom"] as Color)
		vis_n += 1
		if vis_n >= MAX_DEBRIS:
			break
	mm.visible_instance_count = vis_n
	_active_debris_count = vis_n
	_debris_mmi.visible = (vis_n > 0)


# ==============================================================================
# Burning Banners & Damped Chain/Banner Sway
# ==============================================================================

func _get_banner_pos(idx: int) -> Vector3:
	var raw_e: Variant = _banner_mmi_entries[idx]
	if raw_e is Dictionary:
		return _entry_pos(raw_e as Dictionary)
	return Vector3.ZERO


func _entry_pos(e: Dictionary) -> Vector3:
	var pv: Variant = e.get("pos", null)
	if pv is Vector3:
		return pv as Vector3
	var bxf_v: Variant = e.get("base_xf", Transform3D.IDENTITY)
	if bxf_v is Transform3D:
		return (bxf_v as Transform3D).origin
	return Vector3.ZERO


func _step_burning_banners(dt: float) -> void:
	var done_keys: Array = []
	var emit_interval: float = 0.07 if _is_perf_mode else 0.04
	for bk in _burning_banners.keys():
		var idx: int = int(bk)
		if _hidden_banners.has(idx) or idx < 0 or idx >= _banner_mmi_entries.size():
			done_keys.append(bk)
			continue
		var st := _burning_banners[bk] as Dictionary
		var t: float = float(st["t"]) + dt
		st["t"] = t
		if t >= float(st["max_dur"]):
			done_keys.append(bk)
			continue

		var bpos: Vector3 = st["pos"] as Vector3
		var burn_u: float = clampf(t / 1.5, 0.0, 1.0)

		# Char-shrink banner cloth linearly upward along -Y with frantic heat flutter
		var raw_e: Variant = _banner_mmi_entries[idx]
		if raw_e is Dictionary:
			var e := raw_e as Dictionary
			var bxf_v: Variant = e.get("base_xf", Transform3D.IDENTITY)
			if bxf_v is Transform3D:
				var bxf := bxf_v as Transform3D
				var base_sc: Vector3 = bxf.basis.get_scale()
				var y_sc: float = lerpf(1.0, 0.12, burn_u)
				var flutter: float = sin(_time * 18.0 + float(idx) * 2.1) * 0.11
				var out_tilt: float = -0.14 - absf(sin(_time * 13.0 + float(idx))) * 0.10
				var rot_b := Basis(Vector3.RIGHT, out_tilt) * Basis(Vector3.BACK, flutter)
				var new_b := (rot_b * bxf.basis.orthonormalized()).scaled_local(Vector3(base_sc.x, base_sc.y * y_sc, base_sc.z))
				_safe_set_mmi_xform(e.get("mmi", null), int(e.get("idx", -1)), Transform3D(new_b, bxf.origin))

		var acc: float = float(st["emit_accum"]) + dt
		var emitted: int = 0
		var hem_y: float = lerpf(-1.80, -0.25, burn_u)
		while acc >= emit_interval and emitted < 3:
			acc -= emit_interval
			emitted += 1
			if _rng.randf() < (0.35 if _is_perf_mode else 0.55):
				var off_s := Vector3(_rng.randf_range(-0.42, 0.42), _rng.randf_range(-1.25, 0.05), _rng.randf_range(0.18, 0.36))
				_spawn_puff(
					bpos + off_s,
					Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf_range(1.3, 2.5), _rng.randf_range(0.08, 0.30)),
					-0.55, _rng.randf_range(0.82, 1.28), 0.62, _rng.randf_range(1.35, 1.78),
					Color(0.04, 0.035, 0.038, 0.56), Color(0.025, 0.022, 0.026, 0.0),
					PUFF_SOFT, 0.0
				)
			var off := Vector3(_rng.randf_range(-0.44, 0.44), _rng.randf_range(hem_y, -0.10), _rng.randf_range(0.28, 0.48))
			_spawn_puff(
				bpos + off,
				Vector3(_rng.randf_range(-0.45, 0.45), _rng.randf_range(1.8, 3.6), _rng.randf_range(0.14, 0.42)),
				-0.8, _rng.randf_range(0.45, 0.80),
				_rng.randf_range(0.55, 0.78), _rng.randf_range(0.82, 1.08),
				Color(0.94, 0.34, 0.04, 0.58), Color(0.40, 0.06, 0.02, 0.0),
				PUFF_SOFT, 0.72
			)
			if _rng.randf() < 0.65:
				var off_e := Vector3(_rng.randf_range(-0.42, 0.42), _rng.randf_range(hem_y, -0.12), _rng.randf_range(0.30, 0.50))
				_spawn_puff(
					bpos + off_e,
					Vector3(_rng.randf_range(-0.65, 0.65), _rng.randf_range(2.4, 4.6), _rng.randf_range(0.16, 0.48)),
					-0.6, _rng.randf_range(0.50, 0.88), 0.24, 0.08,
					Color(0.98, 0.52, 0.09, 0.94), Color(0.72, 0.14, 0.02, 0.0),
					PUFF_SPARK, 0.95
				)
		st["emit_accum"] = acc

	for dk in done_keys:
		_burning_banners.erase(dk)


func _add_sway_impulse(map: Dictionary, idx: int, imp: float, dir: Vector3, delay: float, freq: float, damp: float, max_amp: float) -> void:
	if map.has(idx):
		var cur := map[idx] as Dictionary
		cur["amp"] = minf(max_amp, float(cur["amp"]) + imp * 0.75)
		cur["dir"] = ((cur["dir"] as Vector3) + dir).normalized()
		cur["delay"] = minf(float(cur["delay"]), delay)
	else:
		map[idx] = {
			"amp": minf(max_amp, imp),
			"dir": dir,
			"delay": delay,
			"phase": 0.0,
			"freq": freq,
			"damp": damp,
		}


func _step_sway(dt: float) -> void:
	_step_sway_dict(_chain_sway, _chain_mmi_entries, dt, false)
	_step_sway_dict(_banner_sway, _banner_mmi_entries, dt, true)


func _step_sway_dict(map: Dictionary, entries: Array, dt: float, is_banner: bool) -> void:
	var finished: Array = []
	for k in map.keys():
		var idx: int = int(k)
		if idx < 0 or idx >= entries.size() or (is_banner and (_hidden_banners.has(idx) or _burning_banners.has(idx))):
			finished.append(k)
			continue
		var s := map[k] as Dictionary
		var dly: float = float(s["delay"])
		if dly > 0.0:
			s["delay"] = dly - dt
			continue
		var ph: float = float(s["phase"]) + dt * float(s["freq"])
		var amp: float = float(s["amp"]) * maxf(0.0, 1.0 - float(s["damp"]) * dt)
		s["phase"] = ph
		s["amp"] = amp

		var raw_e: Variant = entries[idx]
		if not (raw_e is Dictionary):
			finished.append(k)
			continue
		var e := raw_e as Dictionary
		var bxf_v: Variant = e.get("base_xf", Transform3D.IDENTITY)
		if not (bxf_v is Transform3D):
			finished.append(k)
			continue
		var bxf := bxf_v as Transform3D

		if amp <= 0.005:
			_safe_set_mmi_xform(e.get("mmi", null), int(e.get("idx", -1)), bxf)
			finished.append(k)
			continue

		var angle: float = sin(ph) * amp
		if is_banner:
			# Hanging north-wall cloth billows outward (+Z = negative angle around +X), avoid clipping into stone wall
			angle = maxf(angle, -0.025)
		var pdir: Vector3 = s["dir"] as Vector3
		var axis: Vector3 = Vector3.UP.cross(pdir)
		if axis.length_squared() < 0.0001:
			axis = Vector3.RIGHT
		else:
			axis = axis.normalized()
		var swung_b: Basis = Basis(axis, -angle) * bxf.basis
		_safe_set_mmi_xform(e.get("mmi", null), int(e.get("idx", -1)), Transform3D(swung_b, bxf.origin))

	for fk in finished:
		map.erase(fk)


# ==============================================================================
# Survey Pings, Ripples, Puffs & Victory Ember Draft
# ==============================================================================

func _step_pings() -> void:
	if not is_instance_valid(_pings_mmi) or _pings_mmi.multimesh == null:
		return
	var mm: MultiMesh = _pings_mmi.multimesh
	var n: int = mini(_ping_positions.size(), MAX_PINGS)
	for i in range(n):
		var bp: Vector3 = _ping_positions[i] as Vector3
		var ph: float = float(i) * 0.67
		var bob: float = sin(_time * 2.4 + ph) * 0.06
		var pulse_sc: float = 2.05 + sin(_time * 2.0 + ph) * 0.20
		var b := Basis.from_scale(Vector3(pulse_sc, 1.0, pulse_sc))
		mm.set_instance_transform(i, Transform3D(b, bp + Vector3(0.0, 0.12 + bob, 0.0)))
		mm.set_instance_color(i, Color(0.96, 0.68, 0.14, 0.72))
		mm.set_instance_custom_data(i, Color(ph, 0.0, 0.0, 0.0))
	mm.visible_instance_count = n
	_pings_mmi.visible = (n > 0)


func _spawn_ripple(pos: Vector3, r0: float, r1: float, dur: float, delay: float, col: Color, mode: float, add_mix: float) -> void:
	var entry := {
		"active": true,
		"pos": pos,
		"r0": r0,
		"r1": r1,
		"t": -maxf(0.0, delay),
		"dur": maxf(0.15, dur),
		"col": col,
		"mode": mode,
		"phase": _rng.randf_range(0.0, TAU),
		"add_mix": add_mix,
	}
	var slot: int = -1
	for i in range(_ripples.size()):
		if not bool((_ripples[i] as Dictionary)["active"]):
			slot = i
			break
	if slot >= 0:
		_ripples[slot] = entry
	elif _ripples.size() < MAX_RIPPLES:
		_ripples.append(entry)
	else:
		# Overwrite the ripple furthest along its lifetime
		var oldest_i: int = 0
		var best_u: float = -10.0
		for i in range(_ripples.size()):
			var r := _ripples[i] as Dictionary
			var u: float = float(r["t"]) / float(r["dur"])
			if u > best_u:
				best_u = u
				oldest_i = i
		_ripples[oldest_i] = entry
	_active_ripple_count = mini(_active_ripple_count + 1, MAX_RIPPLES)
	_step_ripples(0.0)


func _step_ripples(dt: float) -> void:
	if not is_instance_valid(_ripples_mmi) or _ripples_mmi.multimesh == null:
		return
	var mm: MultiMesh = _ripples_mmi.multimesh
	var vis_n: int = 0
	var live_n: int = 0
	for raw_r in _ripples:
		var r := raw_r as Dictionary
		if not bool(r["active"]):
			continue
		var t: float = float(r["t"]) + dt
		var dur: float = float(r["dur"])
		if t >= dur:
			r["active"] = false
			continue
		r["t"] = t
		live_n += 1
		if t < 0.0:
			continue
		var u: float = clampf(t / dur, 0.0, 1.0)
		var ease_u: float = 1.0 - (1.0 - u) * (1.0 - u)
		var diam: float = lerpf(float(r["r0"]), float(r["r1"]), ease_u) * 2.0
		var b := Basis.from_scale(Vector3(diam, 1.0, diam))
		mm.set_instance_transform(vis_n, Transform3D(b, r["pos"] as Vector3))
		mm.set_instance_color(vis_n, r["col"] as Color)
		mm.set_instance_custom_data(vis_n, Color(u, float(r["mode"]), float(r["phase"]), float(r["add_mix"])))
		vis_n += 1
		if vis_n >= MAX_RIPPLES:
			break
	mm.visible_instance_count = vis_n
	_active_ripple_count = live_n
	_ripples_mmi.visible = (vis_n > 0)


func _spawn_puff(
	pos: Vector3,
	vel: Vector3,
	grav: float,
	dur: float,
	sc0: float,
	sc1: float,
	c0: Color,
	c1: Color,
	style: float,
	add_mix: float
) -> void:
	var entry := {
		"active": true,
		"pos": pos,
		"vel": vel,
		"grav": grav,
		"t": 0.0,
		"dur": maxf(0.10, dur),
		"sc0": sc0,
		"sc1": sc1,
		"c0": c0,
		"c1": c1,
		"style": style,
		"spin": _rng.randf_range(0.0, TAU),
		"spin_v": _rng.randf_range(-1.8, 1.8) if style < 0.5 else 0.0,
		"add_mix": add_mix,
	}
	var slot: int = -1
	for i in range(_puffs.size()):
		if not bool((_puffs[i] as Dictionary)["active"]):
			slot = i
			break
	if slot >= 0:
		_puffs[slot] = entry
	elif _puffs.size() < MAX_PUFFS:
		_puffs.append(entry)
	else:
		var oldest_i: int = 0
		var best_u: float = -1.0
		for i in range(_puffs.size()):
			var p := _puffs[i] as Dictionary
			var u: float = float(p["t"]) / float(p["dur"])
			if u > best_u:
				best_u = u
				oldest_i = i
		_puffs[oldest_i] = entry
	_active_puff_count = mini(_active_puff_count + 1, MAX_PUFFS)
	_step_puffs(0.0)


func _step_puffs(dt: float) -> void:
	if not is_instance_valid(_puffs_mmi) or _puffs_mmi.multimesh == null:
		return
	var mm: MultiMesh = _puffs_mmi.multimesh
	var vis_n: int = 0
	for raw_p in _puffs:
		var p := raw_p as Dictionary
		if not bool(p["active"]):
			continue
		var t: float = float(p["t"]) + dt
		var dur: float = float(p["dur"])
		if t >= dur:
			p["active"] = false
			continue
		p["t"] = t
		var pos: Vector3 = p["pos"] as Vector3
		var vel: Vector3 = p["vel"] as Vector3
		vel.y -= float(p["grav"]) * dt
		if float(p["style"]) < 0.5:
			vel.x *= maxf(0.0, 1.0 - 1.15 * dt)
			vel.z *= maxf(0.0, 1.0 - 1.15 * dt)
		pos += vel * dt
		p["pos"] = pos
		p["vel"] = vel
		var spin: float = float(p["spin"]) + float(p["spin_v"]) * dt
		p["spin"] = spin

		var u: float = clampf(t / dur, 0.0, 1.0)
		var sc: float = lerpf(float(p["sc0"]), float(p["sc1"]), 1.0 - (1.0 - u) * (1.0 - u))
		var c0: Color = p["c0"] as Color
		var c1: Color = p["c1"] as Color
		var col: Color = c0.lerp(c1, u)
		# Smooth fade-in and fade-out envelope so puffs never pop in or clip
		var style_f: float = float(p["style"])
		var fade_in: float = lerpf(0.55 if style_f >= 0.5 else 0.25, 1.0, smoothstep(0.0, 0.12, u))
		var env: float = fade_in * (1.0 - smoothstep(0.58, 1.0, u))
		var add_mix_f: float = float(p["add_mix"])
		var max_a: float = 0.96 if style_f >= 0.5 else (0.80 if add_mix_f < 0.05 else 0.72)
		col.a = clampf(col.a * env, 0.0, max_a)
		var b: Basis
		if style_f >= 0.5:
			# Encode 3D velocity direction in basis.y (scaled by speed-dependent streak length)
			# so the puff vertex shader projects the spark streak onto its screen-space travel vector!
			var spd: float = vel.length()
			var stretch: float = clampf(1.15 + spd * 0.34, 1.15, 3.60)
			var width_sc: float = sc * clampf(lerpf(0.92, 0.52, clampf(spd / 8.0, 0.0, 1.0)), 0.52, 0.92)
			var len_sc: float = sc * stretch
			var vdir: Vector3 = (vel / spd) if spd > 0.05 else Vector3.UP
			var ref_a: Vector3 = Vector3.RIGHT if absf(vdir.y) > 0.92 else Vector3.UP
			var side_a: Vector3 = ref_a.cross(vdir).normalized()
			var side_b: Vector3 = vdir.cross(side_a).normalized()
			b = Basis(side_a * width_sc, vdir * len_sc, side_b * width_sc)
		else:
			b = Basis.from_scale(Vector3(sc, sc, sc))
		mm.set_instance_transform(vis_n, Transform3D(b, pos))
		mm.set_instance_color(vis_n, col)
		mm.set_instance_custom_data(vis_n, Color(u, style_f, spin, float(p["add_mix"])))
		vis_n += 1
		if vis_n >= MAX_PUFFS:
			break
	mm.visible_instance_count = vis_n
	_active_puff_count = vis_n
	_puffs_mmi.visible = (vis_n > 0)


func _emit_dust_burst(center: Vector3, count: int, col: Color, spread: float) -> void:
	var n: int = maxi(1, count)
	for _i in range(n):
		var ang: float = _rng.randf_range(0.0, TAU)
		var spd: float = _rng.randf_range(0.6, 1.8) * spread
		_spawn_puff(
			center + Vector3(_rng.randf_range(-0.22, 0.22), _rng.randf_range(-0.08, 0.18), _rng.randf_range(-0.22, 0.22)),
			Vector3(cos(ang) * spd, _rng.randf_range(0.55, 1.45), sin(ang) * spd),
			0.4, _rng.randf_range(0.45, 0.78), 0.36 * spread, 1.05 * spread,
			col, Color(col.r * 0.7, col.g * 0.7, col.b * 0.7, 0.0),
			PUFF_SOFT, 0.08
		)


func _step_victory_draft(dt: float, player_pos: Vector3) -> void:
	_victory_emit_accum += dt
	var interval: float = 0.12 if _is_perf_mode else 0.065
	if _victory_emit_accum < interval:
		return
	var ticks: int = 0
	var per_tick: int = 1 if _is_perf_mode else 2
	while _victory_emit_accum >= interval and ticks < 2:
		_victory_emit_accum -= interval
		ticks += 1
		# Leave headroom in puff pool for active combat bursts
		if _active_puff_count >= MAX_PUFFS - 18:
			break
		for _k in range(per_tick):
			var spawn_p := player_pos + Vector3(_rng.randf_range(-8.5, 8.5), _rng.randf_range(0.45, 3.0), _rng.randf_range(-7.5, 7.5))
			var to_exit := Vector3(_victory_exit_pos.x - spawn_p.x, 0.0, _victory_exit_pos.z - spawn_p.z)
			var drift_dir: Vector3 = to_exit.normalized() if to_exit.length_squared() > 0.25 else Vector3(0.0, 0.0, -1.0)
			var vel: Vector3 = drift_dir * _rng.randf_range(2.6, 4.4) + Vector3(_rng.randf_range(-0.45, 0.45), _rng.randf_range(0.65, 1.55), _rng.randf_range(-0.45, 0.45))
			_spawn_puff(
				spawn_p, vel, -0.25, _rng.randf_range(1.60, 2.55),
				_rng.randf_range(0.24, 0.40), _rng.randf_range(0.12, 0.20),
				Color(0.98, 0.64, 0.14, 0.90), Color(0.88, 0.28, 0.04, 0.0),
				PUFF_SPARK, 0.96
			)


func _populate_ambient_ash_instances() -> void:
	if not is_instance_valid(_ambient_ash_mmi) or _ambient_ash_mmi.multimesh == null:
		return
	var mm: MultiMesh = _ambient_ash_mmi.multimesh
	for i in range(MAX_AMBIENT_ASH_CINEMATIC):
		# Balance cinders (~58%) and dark fluttering ash flakes (~42%) across the first 20 slots too
		var is_ash: float = 1.0 if ((i % 5) == 2 or (i % 5) == 4) else 0.0
		var seed_v: float = float(i) * 2.13 + _rng.randf_range(0.0, 1.9)
		var rad_u: float = sqrt((float(i) + 0.5) / float(MAX_AMBIENT_ASH_CINEMATIC))
		var h_phase: float = fmod(float(i) * 0.618034 + _rng.randf_range(0.0, 0.15), 1.0)
		var sz_m: float = _rng.randf_range(0.075, 0.145) if is_ash > 0.5 else _rng.randf_range(0.062, 0.122)
		var orbit_spd: float = _rng.randf_range(0.28, 0.68) * (1.0 if (i % 2 == 0) else -1.0)
		var rise_spd: float = _rng.randf_range(0.045, 0.095)
		var ang_ph: float = float(i) * 2.39996 + _rng.randf_range(-0.25, 0.25)
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_color(i, Color(sz_m, orbit_spd, rise_spd, ang_ph))
		mm.set_instance_custom_data(i, Color(seed_v, rad_u, h_phase, is_ash))


func _sync_ambient_ash(focus_pos: Vector3) -> void:
	if not is_instance_valid(_ambient_ash_mmi) or _ambient_ash_mmi.multimesh == null:
		return
	var target_cnt: int = MAX_AMBIENT_ASH_PERF if _is_perf_mode else MAX_AMBIENT_ASH_CINEMATIC
	if target_cnt != _ambient_ash_last_count:
		_ambient_ash_mmi.multimesh.visible_instance_count = target_cnt
		_ambient_ash_mmi.visible = (target_cnt > 0)
		_ambient_ash_last_count = target_cnt
	if _ambient_ash_mat != null:
		if focus_pos.is_finite():
			_ambient_ash_mat.set_shader_parameter("focus_world_pos", focus_pos)
			if _last_shaft_focus.distance_squared_to(focus_pos) > 36.0:
				_update_shaft_zone_uniforms(focus_pos)
		var bp: float = 0.0
		if is_instance_valid(_renderer):
			var bp_v: Variant = _renderer.get("_bellows_pulse")
			if bp_v is float or bp_v is int:
				bp = clampf(float(bp_v), 0.0, 1.0)
		_ambient_ash_mat.set_shader_parameter("bellows_phase", bp)
		_ambient_ash_mat.set_shader_parameter("ash_boost", 1.0 if _act2_ash_boost else 0.0)
		_ambient_ash_mat.set_shader_parameter("ash_time", _ash_sim_time)


func _collect_shaft_positions() -> void:
	_shaft_positions_all.clear()
	_last_shaft_focus = Vector3(1e9, 1e9, 1e9)
	if not is_instance_valid(_m):
		return
	var cl_v: Variant = _m.get("clerestory_nodes")
	if cl_v is Array:
		for item in cl_v as Array:
			if item is Dictionary:
				var p_v: Variant = (item as Dictionary).get("pos", Vector2i(-1, -1))
				if p_v is Vector2i and (p_v as Vector2i).x >= 0:
					_shaft_positions_all.append(_tile_to_world_3d(p_v as Vector2i))


func _update_shaft_zone_uniforms(focus_pos: Vector3) -> void:
	_last_shaft_focus = focus_pos
	if _ambient_ash_mat == null:
		return
	var best_p: Array[Vector3] = []
	var best_d2: Array[float] = []
	for sp in _shaft_positions_all:
		var d2: float = Vector2(sp.x - focus_pos.x, sp.z - focus_pos.z).length_squared()
		if d2 > 900.0:
			continue
		var inserted: bool = false
		for bi in range(best_d2.size()):
			if d2 < best_d2[bi]:
				best_d2.insert(bi, d2)
				best_p.insert(bi, sp)
				inserted = true
				break
		if not inserted and best_d2.size() < 4:
			best_d2.append(d2)
			best_p.append(sp)
		if best_d2.size() > 4:
			best_d2.resize(4)
			best_p.resize(4)
	for szi in range(4):
		if szi < best_p.size():
			var p: Vector3 = best_p[szi]
			_ambient_ash_mat.set_shader_parameter("shaft_zone_%d" % szi, Vector4(p.x, p.y, p.z, 3.8))
		else:
			_ambient_ash_mat.set_shader_parameter("shaft_zone_%d" % szi, Vector4.ZERO)


# ==============================================================================
# Campaign 4: Overhead Pipe Micro-Drips, Chasm Bats & Structural Shudder
# ==============================================================================

func _init_micro_drips() -> void:
	_micro_drip_anchors.clear()
	_drips.clear()
	_active_drip_count = 0
	_micro_drip_cursor = 0
	_micro_drip_emit_accum = 0.0
	_hide_mmi(_micro_drips_mmi)
	if not is_instance_valid(_m):
		return
	var wh_v: Variant = _m.get("wall_hazards")
	if wh_v is Dictionary:
		for wk in (wh_v as Dictionary).keys():
			var wh_raw: Variant = (wh_v as Dictionary)[wk]
			if not (wh_raw is Dictionary):
				continue
			var wh := wh_raw as Dictionary
			if str(wh.get("kind", "")).to_upper() == "WATER_GRATE":
				if bool(wh.get("continuous_flow", false)) or bool(wh.get("ruptured", false)):
					continue
				var wp: Vector2i = wk as Vector2i if wk is Vector2i else Vector2i(-1, -1)
				if wp.x < 0:
					continue
				var fd_v: Variant = wh.get("flow_dir", Vector2i(0, 1))
				var fd: Vector2i = fd_v as Vector2i if fd_v is Vector2i else Vector2i(0, 1)
				var dst: Vector2i = wp + fd
				var p3: Vector3 = _tile_to_world_3d(dst)
				_micro_drip_anchors.append({"pos": p3, "is_hot": false})
	var gr_v: Variant = _m.get("floor_grate_tiles")
	if gr_v is Dictionary:
		for gk in (gr_v as Dictionary).keys():
			if gk is Vector2i:
				_micro_drip_anchors.append({"pos": _tile_to_world_3d(gk as Vector2i), "is_hot": true})
				if _micro_drip_anchors.size() >= 18:
					break
	if _micro_drip_anchors.size() < 2:
		var ch_v: Variant = _m.get("chasms")
		var w_v: Variant = _m.get("walls")
		if ch_v is Dictionary and w_v is Dictionary:
			var ch_d := ch_v as Dictionary
			var w_d := w_v as Dictionary
			for cp in ch_d.keys():
				if not (cp is Vector2i):
					continue
				for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var np: Vector2i = (cp as Vector2i) + off
					if not ch_d.has(np) and not w_d.has(np):
						_micro_drip_anchors.append({"pos": _tile_to_world_3d(np), "is_hot": true})
						break
				if _micro_drip_anchors.size() >= 6:
					break


func _step_micro_drips(dt: float, player_pos: Vector3) -> void:
	if not is_instance_valid(_micro_drips_mmi) or _micro_drips_mmi.multimesh == null:
		return
	if _micro_drip_sfx_cd > 0.0:
		_micro_drip_sfx_cd = maxf(0.0, _micro_drip_sfx_cd - dt)
	if not _micro_drip_anchors.is_empty():
		_micro_drip_emit_accum += dt
		var spawn_interval: float = 0.85
		if _micro_drip_emit_accum >= spawn_interval:
			_micro_drip_emit_accum -= spawn_interval
			var n_anc: int = _micro_drip_anchors.size()
			for _chk in range(n_anc):
				var anc: Dictionary = _micro_drip_anchors[_micro_drip_cursor]
				_micro_drip_cursor = (_micro_drip_cursor + 1) % n_anc
				var ap: Vector3 = anc["pos"] as Vector3
				var dx: float = ap.x - player_pos.x
				var dz: float = ap.z - player_pos.z
				if (dx * dx + dz * dz) <= 900.0:
					_spawn_micro_drip(ap, bool(anc["is_hot"]))
					break

	if _drips.is_empty():
		_active_drip_count = 0
		_hide_mmi(_micro_drips_mmi)
		return

	var mm: MultiMesh = _micro_drips_mmi.multimesh
	var vis_n: int = 0
	for raw_d in _drips:
		var d := raw_d as Dictionary
		if not bool(d["active"]):
			continue
		var pos: Vector3 = d["pos"] as Vector3
		var vy: float = float(d["vel_y"]) - 12.8 * dt
		pos.y += vy * dt
		d["vel_y"] = vy
		d["pos"] = pos
		var tgt_y: float = float(d["target_y"])
		if pos.y <= tgt_y:
			d["active"] = false
			var hit_p := Vector3(pos.x, tgt_y + 0.04, pos.z)
			if _active_puff_count < MAX_PUFFS - 8:
				var is_hot: bool = bool(d["is_hot"])
				_spawn_puff(
					hit_p,
					Vector3(_rng.randf_range(-0.18, 0.18), _rng.randf_range(0.65, 1.15), _rng.randf_range(-0.18, 0.18)),
					-0.25, _rng.randf_range(0.45, 0.72), 0.16, 0.48 if is_hot else 0.34,
					Color(0.72, 0.80, 0.88, 0.28 if is_hot else 0.20), Color(0.54, 0.64, 0.74, 0.0),
					PUFF_SOFT, 0.12
				)
			if bool(d["is_hot"]) and _micro_drip_sfx_cd <= 0.0:
				var pdx: float = hit_p.x - player_pos.x
				var pdz: float = hit_p.z - player_pos.z
				if (pdx * pdx + pdz * pdz) <= 324.0:
					_play_drip_hiss_at(hit_p)
			continue
		var stretch: float = clampf(0.08 + absf(vy) * 0.014, 0.08, 0.18)
		var b := Basis.from_scale(Vector3(0.024, stretch, 0.024))
		mm.set_instance_transform(vis_n, Transform3D(b, pos))
		mm.set_instance_color(vis_n, Color(0.42, 0.58, 0.68, 0.42))
		mm.set_instance_custom_data(vis_n, Color(float(d["seed"]), 0.0, 0.0, 0.0))
		vis_n += 1
		if vis_n >= MAX_MICRO_DRIPS:
			break
	mm.visible_instance_count = vis_n
	_active_drip_count = vis_n
	_micro_drips_mmi.visible = (vis_n > 0)


func _spawn_micro_drip(ground_pos: Vector3, is_hot: bool) -> void:
	var jitter := Vector3(_rng.randf_range(-0.32, 0.32), 0.0, _rng.randf_range(-0.32, 0.32))
	var entry := {
		"active": true,
		"pos": ground_pos + jitter + Vector3(0.0, _rng.randf_range(4.2, 5.1), 0.0),
		"vel_y": -0.6,
		"target_y": ground_pos.y + 0.04,
		"is_hot": is_hot,
		"seed": _rng.randf_range(0.0, 10.0),
	}
	for i in range(_drips.size()):
		if not bool((_drips[i] as Dictionary)["active"]):
			_drips[i] = entry
			return
	if _drips.size() < MAX_MICRO_DRIPS:
		_drips.append(entry)


func _play_drip_hiss_at(world_pos_3d: Vector3) -> void:
	if not is_instance_valid(_m):
		return
	var sfx_v: Variant = _m.get("sfx")
	if is_instance_valid(sfx_v) and sfx_v is Node and (sfx_v as Node).has_method("play_machinery_at"):
		var w2 := Vector2(world_pos_3d.x / SCALE_2D_TO_3D, world_pos_3d.z / SCALE_2D_TO_3D)
		if bool((sfx_v as Node).call("play_machinery_at", "amb_detail_steam_far", w2, -24.0, _rng.randf_range(0.96, 1.18), false)):
			_micro_drip_sfx_cd = 3.2


func _pick_default_chasm_origin() -> Vector3:
	if is_instance_valid(_m):
		var ch_v: Variant = _m.get("chasms")
		if ch_v is Dictionary and not (ch_v as Dictionary).is_empty():
			var first_k: Variant = (ch_v as Dictionary).keys()[0]
			if first_k is Vector2i:
				var cp: Vector2i = first_k as Vector2i
				return Vector3((float(cp.x) + 0.5) * TILE_3D, _abyss_y + 4.5, (float(cp.y) + 0.5) * TILE_3D)
	var ctr: Vector3 = _map_aabb.get_center()
	return Vector3(ctr.x, _abyss_y + 4.5, ctr.z)


func _step_chasm_bats(dt: float) -> void:
	if not is_instance_valid(_chasm_bats_mmi) or _chasm_bats_mmi.multimesh == null:
		return
	var mm: MultiMesh = _chasm_bats_mmi.multimesh
	var vis_n: int = 0
	for raw_b in _bats:
		var bt := raw_b as Dictionary
		if not bool(bt["active"]):
			continue
		var t: float = float(bt["t"]) + dt
		var dur: float = float(bt["dur"])
		if t >= dur:
			bt["active"] = false
			continue
		bt["t"] = t
		var ph: float = float(bt["phase"])
		var sw: float = float(bt["swirl"])
		var vel: Vector3 = bt["vel"] as Vector3
		var pos: Vector3 = bt["pos"] as Vector3
		var swirl_v := Vector3(cos(t * sw + ph) * 2.4, 0.0, sin(t * sw + ph) * 2.4)
		pos += (vel + swirl_v) * dt
		bt["pos"] = pos
		var travel := Vector2(vel.x + swirl_v.x, vel.z + swirl_v.z)
		var yaw: float = atan2(travel.x, travel.y) if travel.length_squared() > 0.01 else float(bt["yaw"])
		bt["yaw"] = yaw
		var u: float = clampf(t / dur, 0.0, 1.0)
		var fade_sc: float = smoothstep(0.0, 0.14, u) * (1.0 - smoothstep(0.68, 1.0, u))
		var sc: float = float(bt["scale"]) * fade_sc
		var b := (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -0.22)).scaled_local(Vector3(sc * 1.45, sc * 0.72, sc * 0.92))
		mm.set_instance_transform(vis_n, Transform3D(b, pos))
		mm.set_instance_color(vis_n, Color(0.055, 0.048, 0.062, 1.0))
		mm.set_instance_custom_data(vis_n, Color(ph, u, 0.0, 0.0))
		vis_n += 1
		if vis_n >= MAX_CHASM_BATS:
			break
	mm.visible_instance_count = vis_n
	_active_bat_count = vis_n
	_chasm_bats_mmi.visible = (vis_n > 0)


func _step_structural_shudder(dt: float) -> void:
	_shudder_t += dt
	_shudder_phase += dt * 34.0
	if _shudder_t >= _shudder_dur:
		_shudder_strength = 0.0
		_shudder_offset = 0.0
		return
	var u: float = clampf(_shudder_t / maxf(0.01, _shudder_dur), 0.0, 1.0)
	var env: float = (1.0 - u) * (1.0 - u)
	_shudder_offset = sin(_shudder_phase) * env * _shudder_strength * 0.16


func _step_smokestacks(dt: float, player_pos: Vector3) -> void:
	_smokestack_emit_accum += dt
	var interval: float = 0.58 if _is_perf_mode else 0.26
	if _smokestack_emit_accum < interval:
		return
	var range_sq: float = SMOKESTACK_ACTIVE_RANGE * SMOKESTACK_ACTIVE_RANGE
	var n_tips: int = _smokestack_tips.size()
	var ticks: int = 0
	var per_tick: int = 1 if _is_perf_mode else mini(2, n_tips)
	while _smokestack_emit_accum >= interval and ticks < 2:
		_smokestack_emit_accum -= interval
		ticks += 1
		if _active_puff_count >= MAX_PUFFS - 26:
			break
		var spawned_this_tick: int = 0
		var checked: int = 0
		while checked < n_tips and spawned_this_tick < per_tick:
			var tip: Vector3 = _smokestack_tips[_smokestack_cursor]
			_smokestack_cursor = (_smokestack_cursor + 1) % n_tips
			checked += 1
			var dx: float = tip.x - player_pos.x
			var dz: float = tip.z - player_pos.z
			if (dx * dx + dz * dz) > range_sq:
				continue
			var off := Vector3(_rng.randf_range(-0.18, 0.18), _rng.randf_range(0.0, 0.14), _rng.randf_range(-0.18, 0.18))
			var vel := Vector3(_rng.randf_range(0.45, 0.95), _rng.randf_range(1.35, 2.25), _rng.randf_range(-0.35, 0.15))
			_spawn_puff(
				tip + off, vel, -0.22, _rng.randf_range(2.4, 3.8),
				_rng.randf_range(0.72, 1.05), _rng.randf_range(2.35, 3.45),
				Color(0.045, 0.040, 0.044, 0.44), Color(0.025, 0.022, 0.026, 0.0),
				PUFF_SOFT, 0.0
			)
			spawned_this_tick += 1
			if _active_puff_count >= MAX_PUFFS - 26:
				break


func _step_overstoke_steam_jets(dt: float, player_pos: Vector3) -> void:
	_steam_jet_emit_accum += dt
	var interval: float = 0.12 if _is_perf_mode else 0.065
	if _steam_jet_emit_accum < interval:
		return
	var range_sq: float = SMOKESTACK_ACTIVE_RANGE * SMOKESTACK_ACTIVE_RANGE
	var n_jets: int = _overstoke_steam_jets.size()
	var ticks: int = 0
	while _steam_jet_emit_accum >= interval and ticks < 2:
		_steam_jet_emit_accum -= interval
		ticks += 1
		if _active_puff_count >= MAX_PUFFS - 20:
			break
		var active_jets: Array[Dictionary] = []
		for i in range(n_jets):
			var idx: int = (_steam_jet_cursor + i) % n_jets
			var jet: Dictionary = _overstoke_steam_jets[idx]
			var origin: Vector3 = jet["origin"] as Vector3
			var dx: float = origin.x - player_pos.x
			var dz: float = origin.z - player_pos.z
			if (dx * dx + dz * dz) > range_sq:
				continue
			# Staggered intermittent hiss cycle (1.25 s active hiss / 0.95 s off, 2.20 s period).
			var phase: float = float(jet["phase"])
			var cycle: float = fposmod(_time + phase, 2.20)
			if cycle >= 1.25:
				continue
			active_jets.append({"jet": jet, "cycle": cycle})
		if active_jets.is_empty():
			continue
		var burst_n: int = 1 if _is_perf_mode else _rng.randi_range(2, 3)
		for b_i in range(burst_n):
			if _active_puff_count >= MAX_PUFFS - 20:
				break
			var pick: Dictionary = active_jets[b_i % active_jets.size()]
			var jet: Dictionary = pick["jet"] as Dictionary
			var cycle: float = float(pick["cycle"])
			var origin: Vector3 = jet["origin"] as Vector3
			var hiss_env: float = sin((cycle / 1.25) * PI)
			var dir: Vector3 = jet["dir"] as Vector3
			var ref_a: Vector3 = Vector3.RIGHT if absf(dir.y) > 0.90 else Vector3.UP
			var side_a: Vector3 = ref_a.cross(dir).normalized()
			var side_b: Vector3 = dir.cross(side_a).normalized()
			var spd: float = _rng.randf_range(3.8, 6.4) * lerpf(0.78, 1.08, hiss_env)
			var cone: float = _rng.randf_range(0.03, 0.28)
			var c_ang: float = _rng.randf_range(0.0, TAU)
			var vel: Vector3 = (dir + (side_a * cos(c_ang) + side_b * sin(c_ang)) * cone).normalized() * spd + Vector3(0.0, _rng.randf_range(0.30, 0.85), 0.0)
			var off: Vector3 = dir * _rng.randf_range(0.04, 0.22) + (side_a * cos(c_ang) + side_b * sin(c_ang)) * 0.07
			var alpha0: float = _rng.randf_range(0.50, 0.66) * lerpf(0.72, 1.0, hiss_env)
			_spawn_puff(
				origin + off, vel, -0.95, _rng.randf_range(0.56, 0.94),
				_rng.randf_range(0.24, 0.38), _rng.randf_range(1.22, 1.82),
				Color(0.68, 0.71, 0.74, alpha0), Color(0.46, 0.50, 0.54, 0.0),
				PUFF_SOFT, 0.0
			)
		_steam_jet_cursor = (_steam_jet_cursor + 1) % n_jets


func _step_tempered_maul(dt: float) -> void:
	_tempered_maul_accum += dt
	var interval: float = 0.18 if _is_perf_mode else 0.085
	if _tempered_maul_accum < interval:
		return
	var ticks: int = 0
	while _tempered_maul_accum >= interval and ticks < 2:
		_tempered_maul_accum -= interval
		ticks += 1
		if _active_puff_count >= MAX_PUFFS - 12:
			break
		var off := Vector3(_rng.randf_range(-0.16, 0.16), _rng.randf_range(-0.10, 0.16), _rng.randf_range(-0.16, 0.16))
		var vel := Vector3(_rng.randf_range(-0.35, 0.35), _rng.randf_range(1.35, 2.65), _rng.randf_range(-0.35, 0.35))
		_spawn_puff(
			_tempered_maul_pos + off, vel, -0.45, _rng.randf_range(0.42, 0.78),
			_rng.randf_range(0.14, 0.22), _rng.randf_range(0.05, 0.09),
			Color(1.0, 0.44, 0.06, 0.94), Color(0.82, 0.10, 0.015, 0.0),
			PUFF_SPARK, 0.94
		)


# ==============================================================================
# Crown & Colossus Bust Animations + Safe GLB Loading / Fallbacks
# ==============================================================================

func _step_crown_anim(dt: float) -> void:
	if not is_instance_valid(_crown_mi):
		_crown_anim["active"] = false
		return
	var t: float = float(_crown_anim["t"]) + dt
	var dur: float = float(_crown_anim["dur"])
	_crown_anim["t"] = t
	var u: float = clampf(t / dur, 0.0, 1.0)

	var p_start: Vector3 = _crown_anim["start"] as Vector3
	var p_mid1: Vector3 = _crown_anim["mid1"] as Vector3
	var p_mid2: Vector3 = _crown_anim["mid2"] as Vector3
	var p_land: Vector3 = _crown_anim["land"] as Vector3
	var final_yaw: float = float(_crown_anim["final_yaw"])

	var pos: Vector3
	if u < 0.62:
		var s: float = u / 0.62
		var apex: float = maxf(p_start.y, p_mid1.y) + 1.45
		pos = _parabola_pos(p_start, p_mid1, apex, s)
	elif u < 0.88:
		if not bool(_crown_anim["b1_done"]):
			_crown_anim["b1_done"] = true
			spawn_spark_burst(p_mid1 + Vector3(0.0, 0.08, 0.0), Vector3.UP, 6, Color(0.98, 0.80, 0.30))
			_spawn_ripple(p_mid1 + Vector3(0.0, 0.02, 0.0), 0.18, 0.95, 0.38, 0.0, Color(0.96, 0.74, 0.24, 0.42), RIPPLE_BELL, 0.85)
		var s2: float = (u - 0.62) / 0.26
		pos = _parabola_pos(p_mid1, p_mid2, p_land.y + 0.54, s2)
	else:
		if not bool(_crown_anim["b2_done"]):
			_crown_anim["b2_done"] = true
			spawn_spark_burst(p_mid2 + Vector3(0.0, 0.06, 0.0), Vector3.UP, 4, Color(0.98, 0.82, 0.34))
		var s3: float = (u - 0.88) / 0.12
		pos = _parabola_pos(p_mid2, p_land, p_land.y + 0.11, s3)

	_crown_mi.position = pos
	if u >= 1.0:
		_crown_mi.position = p_land
		_crown_mi.rotation = Vector3(deg_to_rad(16.0), final_yaw, deg_to_rad(-11.0))
		_crown_anim["active"] = false
		_crown_glint_accum = 0.85
	else:
		var sv: Vector3 = _crown_anim["spin_vel"] as Vector3
		var spin_rot: Vector3 = sv * t
		var rest_rot := Vector3(deg_to_rad(16.0), final_yaw, deg_to_rad(-11.0))
		var blend: float = smoothstep(0.76, 1.0, u)
		_crown_mi.rotation = Vector3(
			lerp_angle(spin_rot.x, rest_rot.x, blend),
			lerp_angle(spin_rot.y, rest_rot.y, blend),
			lerp_angle(spin_rot.z, rest_rot.z, blend)
		)


func _step_crown_glint(dt: float) -> void:
	_crown_glint_accum += dt
	var interval: float = 1.85 if _is_perf_mode else 1.15
	if _crown_glint_accum < interval:
		return
	_crown_glint_accum -= interval
	if _active_puff_count >= MAX_PUFFS - 8:
		return
	var cp: Vector3 = _crown_mi.position + Vector3(_rng.randf_range(-0.18, 0.18), _rng.randf_range(0.08, 0.24), _rng.randf_range(-0.18, 0.18))
	_spawn_puff(
		cp, Vector3(_rng.randf_range(-0.08, 0.08), _rng.randf_range(0.14, 0.28), _rng.randf_range(-0.08, 0.08)),
		0.0, 0.58, 0.18, 0.32,
		Color(0.95, 0.66, 0.16, 0.78), Color(0.86, 0.44, 0.08, 0.0),
		PUFF_SPARK, 0.96
	)


func _parabola_pos(a: Vector3, b: Vector3, apex_y: float, u: float) -> Vector3:
	var lin: Vector3 = a.lerp(b, u)
	var arc: float = 4.0 * u * (1.0 - u)
	var base_mid: float = 0.5 * (a.y + b.y)
	lin.y += maxf(0.0, apex_y - base_mid) * arc
	return lin


func _step_bust_anim(dt: float) -> void:
	if not is_instance_valid(_colossus_mi):
		_bust_anim["active"] = false
		return
	var t: float = float(_bust_anim["t"]) + dt
	var dur: float = float(_bust_anim["dur"])
	_bust_anim["t"] = t
	var u: float = clampf(t / dur, 0.0, 1.0)
	var ease_u: float = 1.0 - pow(1.0 - u, 3.0)
	var cur_p: Vector3 = _colossus_mi.position
	cur_p.y = lerpf(float(_bust_anim["start_y"]), float(_bust_anim["end_y"]), ease_u)
	_colossus_mi.position = cur_p

	var stage: int = int(_bust_anim["burst_stage"])
	if stage == 0 and u >= 0.35:
		_bust_anim["burst_stage"] = 1
		_emit_colossus_ember_burst(Vector3(cur_p.x, float(_bust_anim["end_y"]) + 0.55, cur_p.z), 10, 3)
	elif stage == 1 and u >= 0.78:
		_bust_anim["burst_stage"] = 2
		_emit_colossus_ember_burst(Vector3(cur_p.x, float(_bust_anim["end_y"]) + 1.05, cur_p.z), 8, 2)

	if u >= 1.0:
		cur_p.y = float(_bust_anim["end_y"])
		_colossus_mi.position = cur_p
		_bust_anim["active"] = false


func _emit_colossus_ember_burst(center: Vector3, spark_n: int, puff_n: int) -> void:
	spawn_spark_burst(center, Vector3(0.0, 2.2, 0.0), spark_n, Color(1.0, 0.76, 0.22))
	var pn: int = maxi(1, int(round(float(puff_n) * (0.65 if _is_perf_mode else 1.0))))
	for _i in range(pn):
		var ang: float = _rng.randf_range(0.0, TAU)
		var rad: float = _rng.randf_range(0.35, 1.15)
		_spawn_puff(
			center + Vector3(cos(ang) * rad, _rng.randf_range(-0.15, 0.35), sin(ang) * rad),
			Vector3(cos(ang) * 0.9, _rng.randf_range(1.6, 3.4), sin(ang) * 0.9),
			-0.6, _rng.randf_range(0.65, 1.15), 0.55, 1.35,
			Color(0.96, 0.56, 0.12, 0.48), Color(0.54, 0.16, 0.04, 0.0),
			PUFF_SOFT, 0.68
		)


func _ensure_crown_mesh() -> void:
	if _crown_mesh_ready or not is_instance_valid(_crown_mi):
		return
	_crown_mesh_ready = true
	var mesh: Mesh = _load_glb_mesh_safe(CROWN_GLB_PATH)
	if mesh != null:
		_crown_mi.mesh = mesh
		_crown_mi.material_override = null
		for si in range(mesh.get_surface_count()):
			var sm: Material = mesh.surface_get_material(si)
			if sm == null:
				_crown_mi.set_surface_override_material(si, _make_gilded_fallback_mat())
			elif sm is StandardMaterial3D and (sm as StandardMaterial3D).vertex_color_use_as_albedo:
				var dup := (sm as StandardMaterial3D).duplicate() as StandardMaterial3D
				dup.vertex_color_use_as_albedo = false
				_crown_mi.set_surface_override_material(si, dup)
	else:
		_crown_mi.mesh = _build_fallback_crown_mesh()
		_crown_mi.material_override = null


func _ensure_colossus_mesh() -> void:
	if _colossus_mesh_ready or not is_instance_valid(_colossus_mi):
		return
	_colossus_mesh_ready = true
	var mesh: Mesh = _load_glb_mesh_safe(COLOSSUS_GLB_PATH)
	var use_vcol: bool = (mesh != null)
	var mat_obsidian: Material = _make_colossus_obsidian_mat(use_vcol)
	var mat_brass: Material = _make_colossus_brass_mat(use_vcol)
	var mat_molten: Material = _make_colossus_molten_mat(use_vcol)
	if mesh != null:
		_colossus_mi.mesh = mesh
		_colossus_mi.material_override = null
		var slot_map := {
			"obsidian": mat_obsidian,
			"iron": mat_obsidian,
			"stone": mat_obsidian,
			"dark": mat_obsidian,
			"armor": mat_obsidian,
			"body": mat_obsidian,
			"steel": mat_obsidian,
			"brass": mat_brass,
			"gold": mat_brass,
			"trim": mat_brass,
			"gild": mat_brass,
			"bronze": mat_brass,
			"molten": mat_molten,
			"vein": mat_molten,
			"ember": mat_molten,
			"glow": mat_molten,
			"lava": mat_molten,
			"eye": mat_molten,
		}
		var fallbacks: Array = [mat_obsidian, mat_brass, mat_molten]
		for si in range(mesh.get_surface_count()):
			var sname: String = mesh.surface_get_name(si).strip_edges().to_lower()
			var orig_m: Material = mesh.surface_get_material(si)
			if sname == "" and orig_m != null:
				sname = orig_m.resource_name.strip_edges().to_lower()
			var chosen: Material = null
			if sname != "" and slot_map.has(sname):
				chosen = slot_map[sname] as Material
			elif sname != "":
				for sk in slot_map.keys():
					if sname.contains(str(sk)):
						chosen = slot_map[sk] as Material
						break
			if chosen == null:
				chosen = fallbacks[si % fallbacks.size()] as Material
			if chosen is StandardMaterial3D:
				(chosen as StandardMaterial3D).vertex_color_use_as_albedo = false
			_colossus_mi.set_surface_override_material(si, chosen)
	else:
		_colossus_mi.mesh = _build_fallback_colossus_mesh(mat_obsidian, mat_brass, mat_molten)
		_colossus_mi.material_override = null


func _load_glb_mesh_safe(path: String) -> Mesh:
	if _glb_mesh_cache.has(path):
		var cached: Variant = _glb_mesh_cache[path]
		return cached as Mesh if cached is Mesh else null
	if is_instance_valid(_renderer) and _renderer.has_method("_load_foundry_glb_mesh") and path.begins_with("res://models/foundry/"):
		var rm: Variant = _renderer.call("_load_foundry_glb_mesh", path)
		if rm is Mesh:
			_glb_mesh_cache[path] = rm
			return rm as Mesh
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = ResourceLoader.load(path)
	if not (res is PackedScene):
		return null
	var inst: Node = (res as PackedScene).instantiate()
	if not is_instance_valid(inst):
		return null
	var found: Mesh = _find_first_mesh_recursive(inst)
	inst.free()
	if found != null:
		_glb_mesh_cache[path] = found
	return found


func _find_first_mesh_recursive(n: Node) -> Mesh:
	if is_instance_valid(n) and n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			return mi.mesh
	for ch in n.get_children():
		if is_instance_valid(ch) and ch is Node:
			var fm: Mesh = _find_first_mesh_recursive(ch as Node)
			if fm != null:
				return fm
	return null


func _get_renderer_mats() -> Dictionary:
	if is_instance_valid(_renderer):
		var mv: Variant = _renderer.get("_mats")
		if mv is Dictionary:
			return mv as Dictionary
	return {}


func _load_grounded_pbr_shader() -> Shader:
	var rmats: Dictionary = _get_renderer_mats()
	var sv: Variant = rmats.get("_sh_grounded_pbr", null)
	if sv is Shader:
		return sv as Shader
	if is_instance_valid(_renderer):
		var rsv: Variant = _renderer.get("_grounded_pbr_shader")
		if rsv is Shader:
			return rsv as Shader
	if ResourceLoader.exists(GROUNDED_PBR_SHADER_PATH):
		var loaded: Resource = ResourceLoader.load(GROUNDED_PBR_SHADER_PATH)
		if loaded is Shader:
			return loaded as Shader
	return null


func _load_pbr_tex_safe(path: String, is_srgb: bool) -> Texture2D:
	if _pbr_tex_cache.has(path):
		var cv: Variant = _pbr_tex_cache[path]
		return cv as Texture2D if cv is Texture2D else null
	if not (ResourceLoader.exists(path) or FileAccess.file_exists(path)):
		return null
	var tex: Texture2D = null
	if is_instance_valid(_renderer) and _renderer.has_method("_load_pbr_tex"):
		var rv: Variant = _renderer.call("_load_pbr_tex", path, is_srgb)
		if rv is Texture2D:
			tex = rv as Texture2D
	if tex == null and ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	if tex != null:
		_pbr_tex_cache[path] = tex
	return tex


func _bind_trim_pbr(sm: ShaderMaterial, nrm_scale: float = 0.95) -> bool:
	var alb: Texture2D = _load_pbr_tex_safe(TRIM_ALBEDO_PATH, true)
	var nrm: Texture2D = _load_pbr_tex_safe(TRIM_NORMAL_PATH, false)
	var orm: Texture2D = _load_pbr_tex_safe(TRIM_ORM_PATH, false)
	if alb != null:
		sm.set_shader_parameter("albedo_tex", alb)
		sm.set_shader_parameter("has_albedo_tex", true)
	if nrm != null:
		sm.set_shader_parameter("normal_tex", nrm)
		sm.set_shader_parameter("has_normal_tex", true)
		sm.set_shader_parameter("normal_scale", nrm_scale)
	if orm != null:
		sm.set_shader_parameter("ao_tex", orm)
		sm.set_shader_parameter("use_ao_tex", true)
		sm.set_shader_parameter("ao_strength", 0.85)
		sm.set_shader_parameter("rough_tex", orm)
		sm.set_shader_parameter("has_rough_tex", true)
		sm.set_shader_parameter("metal_tex", orm)
		sm.set_shader_parameter("has_metal_tex", true)
	return alb != null


func _make_colossus_obsidian_mat(use_vcol: bool = true) -> Material:
	var sh: Shader = _load_grounded_pbr_shader()
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("has_albedo_tex", false)
		sm.set_shader_parameter("has_normal_tex", false)
		sm.set_shader_parameter("has_rough_tex", false)
		sm.set_shader_parameter("has_metal_tex", false)
		sm.set_shader_parameter("use_ao_tex", false)
		var has_trim: bool = use_vcol and _bind_trim_pbr(sm, 0.95)
		if has_trim:
			sm.set_shader_parameter("albedo_color", Color(1.0, 1.0, 1.0, 1.0))
			sm.set_shader_parameter("roughness_val", 1.0)
			sm.set_shader_parameter("metallic_val", 1.0)
			sm.set_shader_parameter("edge_wear_strength", 0.28)
			sm.set_shader_parameter("grime_strength", 0.30)
			sm.set_shader_parameter("rim_strength", 0.20)
		else:
			sm.set_shader_parameter("albedo_color", Color(0.12, 0.12, 0.15, 1.0))
			sm.set_shader_parameter("roughness_val", 0.34)
			sm.set_shader_parameter("metallic_val", 0.84)
			sm.set_shader_parameter("edge_wear_strength", 0.38)
			sm.set_shader_parameter("grime_strength", 0.34)
			sm.set_shader_parameter("rim_strength", 0.26)
		sm.set_shader_parameter("has_vcol_wear", use_vcol)
		sm.set_shader_parameter("dust_strength", 0.16)
		sm.set_shader_parameter("dust_tint", Color(0.28, 0.22, 0.18))
		sm.set_shader_parameter("grime_tint", Color(0.05, 0.04, 0.045))
		sm.set_shader_parameter("contact_ao_boost", 0.55)
		sm.set_shader_parameter("use_world_base_y", false)
		sm.set_shader_parameter("rim_color", Color(1.0, 0.56, 0.20))
		sm.set_shader_parameter("gi_strength", 0.0)
		_colossus_mats.append(sm)
		return sm
	var std := StandardMaterial3D.new()
	std.albedo_color = Color(0.14, 0.14, 0.17)
	std.metallic = 0.84
	std.roughness = 0.34
	std.vertex_color_use_as_albedo = false
	return std


func _make_colossus_brass_mat(use_vcol: bool = true) -> Material:
	var sh: Shader = _load_grounded_pbr_shader()
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("has_albedo_tex", false)
		sm.set_shader_parameter("has_normal_tex", false)
		sm.set_shader_parameter("has_rough_tex", false)
		sm.set_shader_parameter("has_metal_tex", false)
		sm.set_shader_parameter("use_ao_tex", false)
		var has_trim: bool = use_vcol and _bind_trim_pbr(sm, 0.95)
		if has_trim:
			sm.set_shader_parameter("albedo_color", Color(1.0, 1.0, 1.0, 1.0))
			sm.set_shader_parameter("roughness_val", 1.0)
			sm.set_shader_parameter("metallic_val", 1.0)
			sm.set_shader_parameter("edge_wear_strength", 0.14)
			sm.set_shader_parameter("grime_strength", 0.20)
			sm.set_shader_parameter("rim_strength", 0.12)
		else:
			sm.set_shader_parameter("albedo_color", Color(0.86, 0.66, 0.28, 1.0))
			sm.set_shader_parameter("roughness_val", 0.26)
			sm.set_shader_parameter("metallic_val", 0.92)
			sm.set_shader_parameter("edge_wear_strength", 0.34)
			sm.set_shader_parameter("grime_strength", 0.22)
			sm.set_shader_parameter("rim_strength", 0.28)
		sm.set_shader_parameter("has_vcol_wear", use_vcol)
		sm.set_shader_parameter("dust_strength", 0.12)
		sm.set_shader_parameter("contact_ao_boost", 0.55)
		sm.set_shader_parameter("use_world_base_y", false)
		sm.set_shader_parameter("rim_color", Color(0.82, 0.60, 0.26))
		sm.set_shader_parameter("gi_strength", 0.0)
		_colossus_mats.append(sm)
		return sm
	return _make_gilded_fallback_mat()


func _make_colossus_molten_mat(use_vcol: bool = true) -> Material:
	var sh: Shader = _load_grounded_pbr_shader()
	if sh != null and use_vcol:
		var emit_tex: Texture2D = _load_pbr_tex_safe(TRIM_EMIT_PATH, false)
		if emit_tex != null:
			var sm := ShaderMaterial.new()
			sm.shader = sh
			sm.set_shader_parameter("has_albedo_tex", false)
			sm.set_shader_parameter("has_normal_tex", false)
			sm.set_shader_parameter("has_rough_tex", false)
			sm.set_shader_parameter("has_metal_tex", false)
			sm.set_shader_parameter("use_ao_tex", false)
			_bind_trim_pbr(sm, 0.95)
			sm.set_shader_parameter("albedo_color", Color(1.0, 1.0, 1.0, 1.0))
			sm.set_shader_parameter("roughness_val", 1.0)
			sm.set_shader_parameter("metallic_val", 1.0)
			sm.set_shader_parameter("has_vcol_wear", true)
			sm.set_shader_parameter("edge_wear_strength", 0.20)
			sm.set_shader_parameter("dust_strength", 0.10)
			sm.set_shader_parameter("grime_strength", 0.20)
			sm.set_shader_parameter("contact_ao_boost", 0.35)
			sm.set_shader_parameter("use_world_base_y", false)
			sm.set_shader_parameter("rim_strength", 0.14)
			sm.set_shader_parameter("rim_color", Color(0.96, 0.44, 0.12))
			sm.set_shader_parameter("emission_tex", emit_tex)
			sm.set_shader_parameter("has_emission_tex", true)
			sm.set_shader_parameter("emission_blackbody", true)
			sm.set_shader_parameter("emission_energy", 1.25)
			sm.set_shader_parameter("emission_pulse_speed", 1.8)
			sm.set_shader_parameter("emission_pulse_amp", 0.14)
			sm.set_shader_parameter("gi_strength", 0.0)
			_colossus_mats.append(sm)
			return sm
	var rmats: Dictionary = _get_renderer_mats()
	var raw_mh: Variant = rmats.get("molten_hearth_core", null)
	if raw_mh is ShaderMaterial:
		var dup := (raw_mh as ShaderMaterial).duplicate() as ShaderMaterial
		dup.set_shader_parameter("mode", 0)
		dup.set_shader_parameter("cool_blend", 0.18)
		dup.set_shader_parameter("bellows_pulse", 0.85)
		return dup
	var std := StandardMaterial3D.new()
	std.albedo_color = Color(0.24, 0.08, 0.03)
	std.roughness = 0.42
	std.metallic = 0.20
	std.emission_enabled = true
	std.emission = Color(1.0, 0.44, 0.08)
	std.emission_energy_multiplier = 1.95
	std.vertex_color_use_as_albedo = false
	return std


func _make_gilded_fallback_mat() -> StandardMaterial3D:
	var std := StandardMaterial3D.new()
	std.albedo_color = Color(0.86, 0.66, 0.28)
	std.metallic = 0.90
	std.roughness = 0.26
	std.vertex_color_use_as_albedo = false
	return std


func _find_colossus_mold_yaw() -> float:
	if is_instance_valid(_m):
		var lms_v: Variant = _m.get("scenic_landmarks")
		if lms_v is Array:
			for raw_lm in lms_v as Array:
				if raw_lm is Dictionary and str((raw_lm as Dictionary).get("kind", "")) == "COLOSSUS_MOLD":
					var dv: Variant = (raw_lm as Dictionary).get("dir", Vector2i.ZERO)
					if dv is Vector2i and (dv as Vector2i) != Vector2i.ZERO:
						var d := dv as Vector2i
						return atan2(float(d.x), float(d.y))
	return 0.0


# ==============================================================================
# Procedural Geometry (Critter ~34 tris, Debris 16 tris, Fallbacks)
# ==============================================================================

static func _get_critter_mesh() -> ArrayMesh:
	if _shared_critter_mesh != null:
		return _shared_critter_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 34-tri dual-use silhouette: +Z nose, -Z tail, ±X outstretched wings (tucked in shader for soot-rats)
	var nose := Vector3(0.0, 0.005, 0.14)
	var tail := Vector3(0.0, -0.01, -0.20)
	var top_f := Vector3(0.0, 0.055, 0.05)
	var top_b := Vector3(0.0, 0.045, -0.06)
	var bot_f := Vector3(0.0, -0.035, 0.04)
	var bot_b := Vector3(0.0, -0.030, -0.06)
	var lf := Vector3(-0.055, 0.005, 0.045)
	var rf := Vector3(0.055, 0.005, 0.045)
	var lb := Vector3(-0.048, 0.005, -0.06)
	var rb := Vector3(0.048, 0.005, -0.06)

	# Head cone (4 tris, outward CW winding)
	_st_tri(st, nose, top_f, rf)
	_st_tri(st, nose, lf, top_f)
	_st_tri(st, nose, bot_f, lf)
	_st_tri(st, nose, rf, bot_f)

	# Mid torso (8 tris, outward CW winding)
	_st_quad(st, top_f, top_b, rb, rf)
	_st_quad(st, top_f, lf, lb, top_b)
	_st_quad(st, bot_f, bot_b, lb, lf)
	_st_quad(st, bot_f, rf, rb, bot_b)

	# Tail taper (4 tris, outward CW winding)
	_st_tri(st, tail, rb, top_b)
	_st_tri(st, tail, top_b, lb)
	_st_tri(st, tail, lb, bot_b)
	_st_tri(st, tail, bot_b, rb)

	# Twin 2-lobe moth wings (9 tris each? 6 tris each = 12 tris + 2 ear/crest = 30..34 tris total)
	for sgn in [-1.0, 1.0]:
		var sx: float = float(sgn)
		var root_f := Vector3(sx * 0.05, 0.028, 0.04)
		var root_m := Vector3(sx * 0.048, 0.025, -0.02)
		var root_b := Vector3(sx * 0.042, 0.018, -0.08)
		var mid_f := Vector3(sx * 0.16, 0.045, 0.09)
		var tip_f := Vector3(sx * 0.25, 0.032, 0.04)
		var mid_m := Vector3(sx * 0.17, 0.022, -0.04)
		var tip_b := Vector3(sx * 0.14, 0.010, -0.13)
		if sx > 0.0:
			_st_tri(st, root_f, mid_f, root_m)
			_st_tri(st, mid_f, tip_f, mid_m)
			_st_tri(st, root_m, mid_f, mid_m)
			_st_tri(st, root_m, mid_m, root_b)
			_st_tri(st, root_b, mid_m, tip_b)
			# Forewing accent chevron (1 extra tri -> 6 per wing = 12)
			var crest := Vector3(sx * 0.11, 0.052, 0.11)
			_st_tri(st, root_f, crest, mid_f)
		else:
			_st_tri(st, root_f, root_m, mid_f)
			_st_tri(st, mid_f, mid_m, tip_f)
			_st_tri(st, root_m, mid_m, mid_f)
			_st_tri(st, root_m, root_b, mid_m)
			_st_tri(st, root_b, tip_b, mid_m)
			var crest_l := Vector3(sx * 0.11, 0.052, 0.11)
			_st_tri(st, root_f, mid_f, crest_l)
		# Tiny antenna / ear spike (2 tris each -> 32 total)
		var ear0 := Vector3(sx * 0.022, 0.045, 0.08)
		var ear1 := Vector3(sx * 0.042, 0.040, 0.06)
		var ear_t := Vector3(sx * 0.052, 0.088, 0.11)
		if sx > 0.0:
			_st_tri(st, ear0, ear1, ear_t)
		else:
			_st_tri(st, ear0, ear_t, ear1)

	st.generate_normals()
	_shared_critter_mesh = st.commit()
	return _shared_critter_mesh


static func _get_debris_mesh() -> ArrayMesh:
	if _shared_debris_mesh != null:
		return _shared_debris_mesh
	# Slightly tapered chamfered trapezoidal ingot/splinter/chunk bar (12 tris, crisp flat-shaded facets)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var b0 := Vector3(-0.50, -0.50, -0.50)
	var b1 := Vector3(0.50, -0.50, -0.50)
	var b2 := Vector3(0.50, -0.50, 0.50)
	var b3 := Vector3(-0.50, -0.50, 0.50)
	var t0 := Vector3(-0.38, 0.50, -0.44)
	var t1 := Vector3(0.38, 0.50, -0.44)
	var t2 := Vector3(0.38, 0.50, 0.44)
	var t3 := Vector3(-0.38, 0.50, 0.44)
	# Top & bottom
	_st_quad(st, t0, t1, t2, t3)
	_st_quad(st, b3, b2, b1, b0)
	# Sides
	_st_quad(st, b0, b1, t1, t0)
	_st_quad(st, b1, b2, t2, t1)
	_st_quad(st, b2, b3, t3, t2)
	_st_quad(st, b3, b0, t0, t3)
	st.generate_normals()
	_shared_debris_mesh = st.commit()
	return _shared_debris_mesh


func _build_fallback_crown_mesh() -> ArrayMesh:
	var st_gold := SurfaceTool.new(); st_gold.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_ruby := SurfaceTool.new(); st_ruby.begin(Mesh.PRIMITIVE_TRIANGLES)
	var band := CylinderMesh.new()
	band.top_radius = 0.27; band.bottom_radius = 0.24; band.height = 0.12; band.radial_segments = 12; band.rings = 1
	st_gold.append_from(band, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.06, 0.0)))
	var rim := TorusMesh.new()
	rim.inner_radius = 0.22; rim.outer_radius = 0.28; rim.rings = 14; rim.ring_segments = 6
	st_gold.append_from(rim, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.11, 0.0)))
	for i in range(6):
		var a: float = (TAU * float(i)) / 6.0
		var h: float = 0.26 if i == 0 else (0.19 if (i % 2 == 0) else 0.14)
		var sp := CylinderMesh.new()
		sp.top_radius = 0.012; sp.bottom_radius = 0.052; sp.height = h; sp.radial_segments = 6; sp.rings = 1
		var p := Vector3(sin(a) * 0.23, 0.11 + h * 0.44, cos(a) * 0.23)
		st_gold.append_from(sp, 0, Transform3D(Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.14), p))
	var gem := SphereMesh.new()
	gem.radius = 0.052; gem.height = 0.104; gem.radial_segments = 8; gem.rings = 5
	st_ruby.append_from(gem, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.09, 0.26)))

	var am := ArrayMesh.new()
	am = st_gold.commit(am)
	am.surface_set_material(0, _make_gilded_fallback_mat())
	var m_ruby := StandardMaterial3D.new()
	m_ruby.albedo_color = Color(0.68, 0.06, 0.09)
	m_ruby.roughness = 0.14
	m_ruby.emission_enabled = true
	m_ruby.emission = Color(0.85, 0.10, 0.12)
	m_ruby.emission_energy_multiplier = 0.65
	am = st_ruby.commit(am)
	am.surface_set_material(1, m_ruby)
	return am


func _build_fallback_colossus_mesh(mat_obs: Material, mat_brass: Material, mat_molten: Material) -> ArrayMesh:
	var st_o := SurfaceTool.new(); st_o.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_m := SurfaceTool.new(); st_m.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Plinth / cuirass chest
	var plinth := BoxMesh.new(); plinth.size = Vector3(1.56, 0.26, 1.08)
	st_o.append_from(plinth, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.13, 0.0)))
	var chest := BoxMesh.new(); chest.size = Vector3(1.24, 0.68, 0.82)
	st_o.append_from(chest, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.56, 0.0)))
	# Pauldrons
	for sx in [-1.0, 1.0]:
		var s: float = float(sx)
		var pa := BoxMesh.new(); pa.size = Vector3(0.48, 0.46, 0.78)
		st_o.append_from(pa, 0, Transform3D(Basis(Vector3.BACK, s * 0.26), Vector3(s * 0.70, 0.72, 0.0)))
		var ptr := BoxMesh.new(); ptr.size = Vector3(0.52, 0.09, 0.84)
		st_b.append_from(ptr, 0, Transform3D(Basis(Vector3.BACK, s * 0.26), Vector3(s * 0.72, 0.94, 0.0)))
	# Gorget brass collar
	var gor := CylinderMesh.new(); gor.top_radius = 0.42; gor.bottom_radius = 0.48; gor.height = 0.18; gor.radial_segments = 10; gor.rings = 1
	st_b.append_from(gor, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.98, 0.04)))
	# War-helm skull
	var helm := CylinderMesh.new(); helm.top_radius = 0.30; helm.bottom_radius = 0.38; helm.height = 0.72; helm.radial_segments = 8; helm.rings = 1
	st_o.append_from(helm, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.38, 0.06)))
	# Brass crown ridge
	var crest := BoxMesh.new(); crest.size = Vector3(0.11, 0.56, 0.56)
	st_b.append_from(crest, 0, Transform3D(Basis(Vector3.RIGHT, -0.18), Vector3(0.0, 1.62, 0.08)))
	# Sweeping twin horns
	for sx in [-1.0, 1.0]:
		var s: float = float(sx)
		var h1 := CylinderMesh.new(); h1.top_radius = 0.06; h1.bottom_radius = 0.12; h1.height = 0.52; h1.radial_segments = 7; h1.rings = 1
		st_o.append_from(h1, 0, Transform3D(Basis(Vector3.BACK, s * -0.92), Vector3(s * 0.46, 1.56, 0.02)))
		var h2 := CylinderMesh.new(); h2.top_radius = 0.02; h2.bottom_radius = 0.06; h2.height = 0.44; h2.radial_segments = 7; h2.rings = 1
		st_b.append_from(h2, 0, Transform3D(Basis(Vector3.BACK, s * -0.34), Vector3(s * 0.72, 1.82, 0.08)))
	# Molten visor slit & chest furnace rune
	var visor := BoxMesh.new(); visor.size = Vector3(0.46, 0.09, 0.14)
	st_m.append_from(visor, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.38, 0.36)))
	var rune := BoxMesh.new(); rune.size = Vector3(0.30, 0.38, 0.12)
	st_m.append_from(rune, 0, Transform3D(Basis(Vector3.BACK, PI * 0.25), Vector3(0.0, 0.56, 0.40)))

	var am := ArrayMesh.new()
	am = st_o.commit(am); am.surface_set_name(0, "obsidian"); am.surface_set_material(0, mat_obs)
	am = st_b.commit(am); am.surface_set_name(1, "brass"); am.surface_set_material(1, mat_brass)
	am = st_m.commit(am); am.surface_set_name(2, "molten"); am.surface_set_material(2, mat_molten)
	return am


static func _st_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.set_color(Color.WHITE)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _st_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_st_tri(st, a, b, c)
	_st_tri(st, a, c, d)


# ==============================================================================
# Inline Shaders (0 hint_screen_texture, 0 discard in early-Z, 0 pow/exp in light)
# ==============================================================================

static func _get_critter_shader() -> Shader:
	if _shared_critter_shader != null:
		return _shared_critter_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

varying vec4 v_col;
varying vec4 v_custom;
varying vec3 v_local_pos;

void vertex() {
	v_col = COLOR;
	v_custom = INSTANCE_CUSTOM;
	vec3 p = VERTEX;
	v_local_pos = p;
	float is_moth = v_custom.x;
	float ph = v_custom.y;
	float fast = v_custom.z;
	float ax = abs(p.x);
	if (is_moth > 0.5) {
		float wing = max(0.0, ax - 0.048);
		float spd = mix(28.0, 46.0, fast);
		p.y += wing * sin(TIME * spd + ph * 6.0) * 1.15;
	} else {
		if (ax > 0.056) {
			p.x *= 0.24;
			p.y = min(p.y, 0.025) - 0.025;
			p.z += 0.03;
		}
		float spd_r = mix(14.0, 30.0, fast);
		p.x += sin(TIME * spd_r + ph * 5.0) * max(0.0, -p.z) * 0.24;
	}
	VERTEX = p;
}

void fragment() {
	float is_moth = v_custom.x;
	float tip = smoothstep(0.03, 0.20, abs(v_local_pos.x));
	vec3 moth_alb = mix(vec3(0.12, 0.025, 0.008), v_col.rgb, 0.30 + tip * 0.70);
	ALBEDO = mix(v_col.rgb, moth_alb, is_moth);
	ROUGHNESS = mix(0.84, 0.48, is_moth);
	METALLIC = mix(0.08, 0.10, is_moth);
	float ndv = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float rim = (1.0 - ndv) * (1.0 - ndv);
	vec3 moth_emit = v_col.rgb * (0.42 + tip * 0.56 + rim * 0.28);
	float eye_z = smoothstep(0.045, 0.068, v_local_pos.z) * (1.0 - smoothstep(0.098, 0.122, v_local_pos.z));
	float eye_y = smoothstep(0.004, 0.020, v_local_pos.y);
	float eye_x = 1.0 - smoothstep(0.006, 0.018, abs(abs(v_local_pos.x) - 0.024));
	float eye = eye_z * eye_y * eye_x;
	vec3 rat_rim = vec3(0.42, 0.20, 0.06) * rim * 0.85 + vec3(0.95, 0.42, 0.06) * eye * 0.90;
	EMISSION = mix(rat_rim, moth_emit, is_moth);
}
"""
	_shared_critter_shader = sh
	return sh


static func _get_debris_shader() -> Shader:
	if _shared_debris_shader != null:
		return _shared_debris_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

varying vec4 v_col;
varying vec4 v_custom;

void vertex() {
	v_col = COLOR;
	v_custom = INSTANCE_CUSTOM;
}

void fragment() {
	ALBEDO = v_col.rgb;
	METALLIC = clamp(v_custom.x, 0.0, 1.0);
	ROUGHNESS = clamp(v_custom.y, 0.14, 0.96);
	float ndv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = (1.0 - ndv) * (1.0 - ndv);
	EMISSION = v_col.rgb * (v_custom.z * (0.85 + rim * 0.65));
}
"""
	_shared_debris_shader = sh
	return sh


static func _get_ping_shader() -> Shader:
	if _shared_ping_shader != null:
		return _shared_ping_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled;

varying vec4 v_col;
varying vec4 v_custom;

float smooth_band(float r, float rad, float hw) {
	float u = clamp(1.0 - abs(r - rad) / hw, 0.0, 1.0);
	return u * u * (3.0 - 2.0 * u);
}

void vertex() {
	v_col = COLOR;
	v_custom = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ph = v_custom.x;
	float p0 = fract(TIME * 0.55 + ph * 0.17);
	float p1 = fract(p0 + 0.5);
	float rad0 = mix(0.18, 0.88, 1.0 - (1.0 - p0) * (1.0 - p0));
	float rad1 = mix(0.18, 0.88, 1.0 - (1.0 - p1) * (1.0 - p1));
	float env0 = smoothstep(0.0, 0.20, p0) * (1.0 - smoothstep(0.55, 1.0, p0));
	float env1 = smoothstep(0.0, 0.20, p1) * (1.0 - smoothstep(0.55, 1.0, p1));
	float rings = smooth_band(r, rad0, 0.075) * env0 + smooth_band(r, rad1, 0.075) * env1;
	float anchor = smooth_band(r, 0.34, 0.048) * (0.42 + 0.18 * sin(TIME * 3.0 + ph));
	float center = (1.0 - smoothstep(0.04, 0.22, r)) * 0.24;
	float edge = 1.0 - smoothstep(0.76, 0.98, r);
	float a = clamp((rings * 0.82 + anchor + center) * edge * v_col.a, 0.0, 0.72);
	ALBEDO = min(v_col.rgb, vec3(0.95, 0.72, 0.20));
	ALPHA = a;
}
"""
	_shared_ping_shader = sh
	return sh


static func _get_ripple_shader() -> Shader:
	if _shared_ripple_shader != null:
		return _shared_ripple_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, unshaded, fog_disabled;

varying vec4 v_col;
varying vec4 v_custom;

float ring_band(float rw, float rad, float hw) {
	float u = clamp(1.0 - abs(rw - rad) / max(hw, 0.001), 0.0, 1.0);
	return u * u * (3.0 - 2.0 * u);
}

float rip_hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float rip_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(rip_hash21(i), rip_hash21(i + vec2(1.0, 0.0)), u.x),
		mix(rip_hash21(i + vec2(0.0, 1.0)), rip_hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void vertex() {
	v_col = COLOR;
	v_custom = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	vec2 dir = p / max(r, 0.0001);
	float ang = atan(p.y, p.x + 0.00001);
	float prog = clamp(v_custom.x, 0.0, 1.0);
	float mode = v_custom.y;
	float ph = v_custom.z;
	float add_mix = clamp(v_custom.w, 0.0, 1.0);

	vec3 out_rgb = vec3(0.0);
	float out_a = 0.0;

	if (mode < 0.5) {
		// 0.0 RIPPLE_PUDDLE: organic disturbed-water caustic shimmer (no closed cyan wire hoops)
		float t = TIME * 1.15;
		float wob_scale = mix(0.038, 0.072, smoothstep(0.10, 0.85, r));
		float wob_a = (
			sin(ang * 2.0 + ph + t * 1.45) * 0.40
			+ cos(ang * 3.0 - ph * 1.37 - t * 1.10) * 0.28
			+ sin(ang * 5.0 + ph * 2.13 + t * 1.85 + r * 3.0) * 0.20
			+ cos(ang * 7.0 - ph * 0.81 - t * 1.35) * 0.12
		) * wob_scale;
		float wob_b = (
			cos(ang * 2.0 - ph * 1.15 - t * 1.20) * 0.38
			+ sin(ang * 4.0 + ph * 1.71 + t * 1.55) * 0.34
			+ cos(ang * 6.0 - ph * 0.93 - t * 1.75 + r * 2.6) * 0.28
		) * (wob_scale * 0.92);

		float outer_w = mix(0.155, 0.105, prog);
		float b0 = ring_band(max(0.0, r + wob_a), 0.78, outer_w);
		b0 *= b0;
		float b1 = ring_band(max(0.0, r + wob_b), 0.52, outer_w * 0.92);
		b1 *= b1 * 0.20;

		// Crossed trig caustic filaments & broken integer-harmonic arc segments (zero seam)
		vec2 q = p * 4.4 + vec2(ph * 0.7, -ph * 0.5);
		float c1 = sin(q.x * 1.30 + cos(q.y * 1.50 - t * 1.9)) * cos(q.y * 1.20 - sin(q.x * 1.40 + t * 1.6));
		float c2 = sin((q.x + q.y) * 1.10 - t * 2.3 + ang * 2.0);
		float caustic = smoothstep(-0.32, 0.78, c1 * 0.62 + c2 * 0.38);
		float arc0 = smoothstep(-0.38, 0.62, sin(ang * 3.0 + ph * 1.4 + t * 0.9) * 0.56 + cos(ang * 5.0 - ph * 1.9 - t * 1.2) * 0.44);
		float arc1 = smoothstep(-0.35, 0.68, cos(ang * 3.0 - ph * 1.7 + 1.5) * 0.54 + sin(ang * 6.0 + ph * 1.1 + t * 1.1) * 0.46);
		float brk0 = mix(0.16, 1.0, arc0) * (0.38 + 0.62 * caustic);
		float brk1 = mix(0.12, 0.88, arc1) * (0.34 + 0.66 * caustic);

		float inner_churn = (1.0 - smoothstep(0.06, 0.48, r + wob_a * 0.6)) * mix(0.03, 0.09, caustic) * (1.0 - prog);
		float edge_fade = 1.0 - smoothstep(0.58, 0.96, r);
		float env = smoothstep(0.0, 0.22, prog) * (1.0 - smoothstep(0.40, 1.0, prog));

		float a = clamp((b0 * brk0 + b1 * brk1 + inner_churn) * edge_fade * env * v_col.a, 0.0, 0.32);
		vec3 deep_c = v_col.rgb * vec3(0.56, 0.70, 0.80);
		vec3 crest_c = min(v_col.rgb * vec3(0.86, 0.92, 0.96), vec3(0.68, 0.80, 0.86));
		vec3 col = mix(deep_c, crest_c, clamp((b0 + b1) * 0.68 + caustic * 0.32, 0.0, 1.0));
		out_rgb = min(col * a, vec3(0.48, 0.60, 0.66));
		out_a = a * (1.0 - add_mix) * smoothstep(0.0, 0.012, a);
	} else if (mode < 1.5) {
		// 1.0 RIPPLE_BELL: jagged cracked-ember pressure-front arcs + broken fracture segments + smoky dust wake
		float rad = 0.78;
		float jag_harm = (
			sin(ang * 3.0 + ph * 1.13) * 0.40
			+ cos(ang * 5.0 - ph * 1.71 + prog * 1.4) * 0.30
			+ sin(ang * 9.0 + ph * 2.37 - prog * 2.2) * 0.18
			+ cos(ang * 13.0 - ph * 0.91) * 0.12
		);
		float n_lo = rip_vnoise(dir * 4.2 + vec2(ph, prog * 0.85)) - 0.5;
		float n_hi = rip_vnoise(dir * 12.5 + vec2(-ph * 1.3, r * 6.4 - prog * 2.6)) - 0.5;
		float jag_amp = mix(0.070, 0.112, prog);
		float rw = max(0.0, r + (jag_harm * 0.56 + n_lo * 0.64 + n_hi * 0.34) * jag_amp);

		// Discontinuous broken angular arc mask (~40% perimeter gaps -> no flat target hoop)
		float seg_harm = sin(ang * 4.0 + ph * 0.83) * 0.42 + cos(ang * 7.0 - ph * 1.47) * 0.33 + sin(ang * 2.0 + ph * 2.11) * 0.25;
		float seg_n = rip_vnoise(dir * 5.4 + vec2(ph * 0.65, -prog * 0.48));
		float arc_mask = smoothstep(0.30, 0.76, seg_n * 0.68 + (seg_harm * 0.5 + 0.5) * 0.42);
		float crack_ridge = 1.0 - abs(rip_vnoise(dir * 15.0 + vec2(r * 10.5 - prog * 3.4, ph * 1.9)) * 2.0 - 1.0);
		float c2 = crack_ridge * crack_ridge;
		float c4 = c2 * c2;

		// Primary serrated cracked-ember pressure front (single broken front, no inner concentric echo)
		float hw = mix(0.056, 0.028, prog);
		float d_front = abs(rw - rad);
		float crest = smoothstep(hw * 1.45, 0.0, d_front) * arc_mask * (0.62 + 0.52 * (n_hi + 0.5));
		float razor = smoothstep(hw * 0.38, 0.0, d_front) * arc_mask * (0.45 + 0.55 * crack_ridge);

		// Broken angular fracture segments just behind the leading edge (staggered, heavily gapped)
		float frag_gate = smoothstep(0.56, 0.86, rip_vnoise(dir * 6.8 + vec2(-ph * 1.1, prog * 0.35))) * smoothstep(0.18, 0.72, arc_mask + 0.22);
		float rw_frag = max(0.0, r - (jag_harm * 0.38 - n_hi * 0.45) * 0.085);
		float frag_band = ring_band(rw_frag, rad - mix(0.11, 0.16, prog), hw * 0.58) * frag_gate * (0.38 + 0.62 * c2) * 0.58;

		// Subtle radial splinter streaks skidding across and slightly ahead of the front
		float spl_env = smoothstep(rad - 0.14, rad - 0.01, r) * (1.0 - smoothstep(rad + 0.01, rad + 0.095, r));
		float spl_gate = smoothstep(0.52, 0.88, rip_vnoise(dir * 21.0 + vec2(ph * 1.4, prog * 1.7)));
		float splinters = c4 * spl_env * spl_gate * (0.35 + 0.65 * arc_mask) * 0.92;

		// Faint warm smoky dust wake trailing behind the fractured arcs (chiaroscuro premul darkening)
		float wake_env = smoothstep(rad - 0.28, rad - 0.02, rw) * (1.0 - smoothstep(rad - 0.005, rad + 0.03, rw));
		float wake_wisp = smoothstep(0.28, 0.82, rip_vnoise(p * 6.8 - dir * (prog * 3.1) + vec2(ph, -ph * 0.7)));
		float wake_a = wake_env * wake_wisp * (0.22 + 0.78 * arc_mask) * 0.46;

		float edge_fade = 1.0 - smoothstep(0.84, 0.99, r);
		float env = smoothstep(0.0, 0.10, prog) * (1.0 - smoothstep(0.34, 1.0, prog)) * edge_fade;

		float ember_w = clamp((crest * 0.88 + frag_band + splinters) * env * v_col.a, 0.0, 0.58);
		float smoke_a = clamp(wake_a * env * v_col.a, 0.0, 0.28);

		vec3 base_c = v_col.rgb;
		vec3 hot_c = mix(base_c, vec3(0.98, 0.72, 0.30), 0.44);
		vec3 ember_c = mix(base_c * 0.48, base_c, smoothstep(0.06, 0.58, crest + frag_band));
		ember_c = mix(ember_c, hot_c, clamp(razor * 0.58 + splinters * 0.80, 0.0, 0.82));
		vec3 smoke_c = vec3(0.055, 0.032, 0.022) + base_c * 0.10;

		vec3 raw_rgb = smoke_c * smoke_a + ember_c * ember_w * 1.12;
		out_rgb = min(raw_rgb, vec3(0.92, 0.72, 0.42));
		out_a = clamp(smoke_a + ember_w * (1.0 - add_mix), 0.0, 0.68);
	} else {
		// 2.0 RIPPLE_MAGMA: heavy fractured molten shock surge
		float jag = (
			sin(ang * 3.0 + ph * 1.2) * 0.42
			+ cos(ang * 5.0 - ph * 1.6 - TIME * 1.1) * 0.32
			+ sin(ang * 8.0 + ph * 2.1 + TIME * 1.5) * 0.26
		) * 0.062;
		float n_m = rip_vnoise(dir * 5.0 + vec2(ph, -prog * 0.9)) - 0.5;
		float rw = max(0.0, r + jag + n_m * 0.048);
		float arc_m = smoothstep(0.20, 0.76, rip_vnoise(dir * 4.6 + vec2(-ph * 0.8, prog * 0.6)) * 0.72 + 0.28 * (0.5 + 0.5 * sin(ang * 5.0 + ph)));
		float outer_w = mix(0.145, 0.082, prog);
		float b_out = ring_band(rw, 0.80, outer_w) * (0.24 + 0.76 * arc_m);
		float wake = smoothstep(0.44, 0.78, rw) * (1.0 - smoothstep(0.78, 0.88, rw)) * smoothstep(0.32, 0.84, rip_vnoise(p * 6.0 + vec2(ph))) * 0.38 * arc_m;
		float inner_glow = (1.0 - smoothstep(0.05, 0.44, rw)) * 0.24 * (1.0 - prog);
		float edge_fade = 1.0 - smoothstep(0.78, 0.98, r);
		float env = smoothstep(0.0, 0.14, prog) * (1.0 - smoothstep(0.42, 1.0, prog));

		float a = clamp((b_out + wake + inner_glow) * edge_fade * env * v_col.a, 0.0, 0.64);
		vec3 col = mix(v_col.rgb, vec3(0.98, 0.62, 0.16), clamp(b_out * 0.45 * (1.0 - prog), 0.0, 0.5));
		out_rgb = min(col * a, vec3(0.94, 0.72, 0.32));
		out_a = a * (1.0 - add_mix);
	}

	ALBEDO = out_rgb;
	ALPHA = out_a;
}
"""
	_shared_ripple_shader = sh
	return sh


static func _get_puff_shader() -> Shader:
	if _shared_puff_shader != null:
		return _shared_puff_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, unshaded, fog_disabled;

varying vec4 v_col;
varying vec4 v_custom;

void vertex() {
	v_col = COLOR;
	v_custom = INSTANCE_CUSTOM;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	if (v_custom.y >= 0.5) {
		// Project world-space velocity vector (encoded in MODEL_MATRIX[1].xyz) into view XY plane
		vec3 vel_w = MODEL_MATRIX[1].xyz;
		vec3 vel_v = (VIEW_MATRIX * vec4(vel_w, 0.0)).xyz;
		vec2 dir_2d = vel_v.xy;
		float proj_len = length(dir_2d);
		vec2 up_2d = (proj_len > 0.0005) ? (dir_2d / proj_len) : vec2(0.0, 1.0);
		vec2 right_2d = vec2(up_2d.y, -up_2d.x);
		float foreshorten = clamp(proj_len / max(sy, 0.0005), 0.35, 1.0);
		float eff_len = mix(sx, sy, foreshorten);
		vec3 cam_r = INV_VIEW_MATRIX[0].xyz * right_2d.x + INV_VIEW_MATRIX[1].xyz * right_2d.y;
		vec3 cam_u = INV_VIEW_MATRIX[0].xyz * up_2d.x + INV_VIEW_MATRIX[1].xyz * up_2d.y;
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(cam_r * sx, 0.0),
			vec4(cam_u * eff_len, 0.0),
			vec4(INV_VIEW_MATRIX[2].xyz * max(sx, eff_len), 0.0),
			MODEL_MATRIX[3]
		);
	} else {
		float spin = v_custom.z;
		float cs = cos(spin);
		float sn = sin(spin);
		vec2 rot_xy = vec2(VERTEX.x * cs - VERTEX.y * sn, VERTEX.x * sn + VERTEX.y * cs);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(INV_VIEW_MATRIX[0].xyz * sx, 0.0),
			vec4(INV_VIEW_MATRIX[1].xyz * sy, 0.0),
			vec4(INV_VIEW_MATRIX[2].xyz * max(sx, sy), 0.0),
			MODEL_MATRIX[3]
		);
		VERTEX = vec3(rot_xy, 0.0);
	}
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float prog = clamp(v_custom.x, 0.0, 1.0);
	float style = v_custom.y;
	float seed = v_custom.z;
	float add_mix = clamp(v_custom.w, 0.0, 1.0);

	float mask;
	if (style >= 0.5) {
		// Tapered velocity-aligned spark streak (p.y = -1 is leading +Y head, +1 is trailing tail)
		float tail_t = clamp((p.y + 0.38) * 0.72, 0.0, 1.0);
		float x_pinch = mix(0.88, 1.95, tail_t);
		float sr = length(vec2(p.x * x_pinch * 1.15, (p.y + 0.22) * 0.96));
		float core = 1.0 - smoothstep(0.0, 0.36, length(vec2(p.x * 1.45, (p.y + 0.32) * 1.18)));
		float halo = 1.0 - smoothstep(0.08, 0.94, sr);
		mask = core * 0.88 + halo * halo * 0.58;
	} else {
		// Soft organic billowing radial puff (no lattice noise, no hard quad edge)
		float ang = atan(p.y, p.x + 0.00001);
		float lobe = (
			sin(ang * 3.0 + seed) * 0.55
			+ cos(ang * 2.0 - seed * 1.4) * 0.45
			+ sin(ang * 5.0 + seed * 2.1) * 0.20
		) * 0.095;
		float rw = max(0.0, r + lobe * (0.45 + 0.55 * prog));
		float soft = 1.0 - smoothstep(0.06, 0.94, rw);
		float billow = 0.86 + 0.14 * sin(p.x * 2.8 + seed) * cos(p.y * 2.8 - seed * 0.8);
		mask = soft * soft * mix(1.0, billow, 1.0 - add_mix);
	}

	float max_pa = (style < 0.5 && add_mix < 0.05) ? 0.80 : 0.72;
	float a = clamp(mask * v_col.a, 0.0, max_pa);
	float out_add = mix(add_mix, 0.0, prog * 0.65 * (1.0 - style));
	vec3 rgb = v_col.rgb * a;
	// Clamp emission/output so overlapping puffs stay rich and never blow to pure white
	ALBEDO = min(rgb, vec3(0.94, 0.90, 0.90));
	ALPHA = a * (1.0 - out_add);
}
"""
	_shared_puff_shader = sh
	return sh


static func _get_ambient_ash_shader() -> Shader:
	if _shared_ambient_ash_shader != null:
		return _shared_ambient_ash_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform vec3 focus_world_pos = vec3(16.0, 2.0, 12.0);
uniform float ash_boost : hint_range(0.0, 1.0) = 0.0;
uniform float ash_time = 0.0;
uniform float bellows_phase : hint_range(0.0, 1.0) = 0.0;
uniform vec4 shaft_zone_0 = vec4(0.0);
uniform vec4 shaft_zone_1 = vec4(0.0);
uniform vec4 shaft_zone_2 = vec4(0.0);
uniform vec4 shaft_zone_3 = vec4(0.0);

varying vec4 v_ash_data; // x=life_u, y=seed, z=ash_only, w=edge_fade

void vertex() {
	float seed = INSTANCE_CUSTOM.x;
	float rad_u = INSTANCE_CUSTOM.y;
	float h_phase = INSTANCE_CUSTOM.z;
	float ash_only = INSTANCE_CUSTOM.w;

	float sz = COLOR.r;
	float orbit_spd = COLOR.g;
	float rise_spd = COLOR.b;
	float ang0 = COLOR.a;

	float t_ash = ash_time;
	float life_u = fract(h_phase + t_ash * rise_spd);
	float span = 30.0;
	vec2 swirl = vec2(
		t_ash * 0.42 + sin(t_ash * orbit_spd + seed) * 1.65,
		t_ash * -0.28 + cos(t_ash * orbit_spd * 0.83 + seed * 1.7) * 1.45
	);
	vec2 world_base = vec2(cos(ang0), sin(ang0)) * (rad_u * 14.5) + swirl;
	vec2 rel_xz = mod(world_base - focus_world_pos.xz + span * 0.5, span) - span * 0.5;
	float edge_r = max(abs(rel_xz.x), abs(rel_xz.y)) / (span * 0.5);
	float edge_fade = 1.0 - smoothstep(0.76, 0.98, edge_r);

	float rel_y = mix(-1.2, 7.6, life_u) + sin(t_ash * 1.35 + seed * 2.3) * 0.25;
	vec3 wp = vec3(focus_world_pos.x + rel_xz.x, focus_world_pos.y + rel_y, focus_world_pos.z + rel_xz.y);
	// Clerestory Shaft Air-Draft Swirl: helical updraft when motes cross overhead light shafts
	vec4 szones[4];
	szones[0] = shaft_zone_0;
	szones[1] = shaft_zone_1;
	szones[2] = shaft_zone_2;
	szones[3] = shaft_zone_3;
	for (int si = 0; si < 4; si++) {
		float sr = szones[si].w;
		if (sr > 0.1) {
			vec2 dv = wp.xz - szones[si].xz;
			float dl = length(dv);
			if (dl < sr) {
				float wf = 1.0 - dl / sr;
				wf *= wf;
				vec2 tang = (dl > 0.01) ? vec2(-dv.y, dv.x) / dl : vec2(1.0, 0.0);
				wp.xz += tang * (wf * sin(t_ash * 2.2 + seed) * 0.55);
				wp.y += wf * (0.45 + 0.35 * sin(t_ash * 1.8 + seed * 1.3));
			}
		}
	}
	edge_fade *= smoothstep(2.8, 6.5, distance(wp, CAMERA_POSITION_WORLD));
	float eff_sz = sz * step(0.005, edge_fade);

	float spin = seed * 6.28318 + t_ash * (1.8 + fract(seed * 0.37) * 3.4);
	float flutter = 0.30 + 0.70 * abs(sin(t_ash * (3.8 + fract(seed * 0.71) * 5.2) + seed * 19.0));
	float ca = cos(spin);
	float sa = sin(spin);
	vec3 rx = INV_VIEW_MATRIX[0].xyz * ca + INV_VIEW_MATRIX[1].xyz * sa;
	vec3 ry = -INV_VIEW_MATRIX[0].xyz * sa + INV_VIEW_MATRIX[1].xyz * ca;

	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(rx * eff_sz * flutter, 0.0),
		vec4(ry * eff_sz, 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * eff_sz, 0.0),
		vec4(wp, 1.0)
	);
	v_ash_data = vec4(life_u, seed, ash_only, edge_fade);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float life_u = v_ash_data.x;
	float seed = v_ash_data.y;
	float ash_only = v_ash_data.z;
	float edge_fade = v_ash_data.w;

	float ang = atan(p.y, p.x + 0.00001);
	float jag = 0.72 + 0.24 * sin(ang * 3.0 + seed * 5.3) + 0.14 * cos(ang * 5.0 - seed * 9.1);
	float d = length(p * vec2(1.30, 0.84)) / max(0.35, jag);
	if (d >= 0.98) {
		discard;
	}

	float core = 1.0 - smoothstep(0.28, 0.94, d);
	float fade = smoothstep(0.0, 0.14, life_u) * (1.0 - smoothstep(0.70, 1.0, life_u)) * edge_fade;

	float s_wink = abs(sin(TIME * (5.4 + fract(seed * 0.53) * 6.4) + seed * 23.0));
	float wink = 0.46 + 0.54 * (s_wink * sqrt(max(s_wink, 0.0)));
	float temp_base = clamp((1.0 - life_u) * (0.72 + 0.40 * wink) * (1.0 - ash_only), 0.0, 1.0);
	float bellows_breathe = 0.88 + 0.24 * clamp(bellows_phase, 0.0, 1.0);
	float temp = mix(temp_base, clamp(temp_base * 1.18 + 0.06 * (1.0 - ash_only), 0.0, 0.94), ash_boost);
	temp = clamp(temp * bellows_breathe, 0.0, 0.98);

	vec3 c_soot = mix(vec3(0.028, 0.025, 0.030), vec3(0.055, 0.029, 0.018), ash_boost);
	vec3 c_cherry = mix(vec3(0.95, 0.085, 0.008), vec3(1.16, 0.14, 0.010), ash_boost);
	vec3 c_orange = mix(vec3(2.15, 0.54, 0.038), vec3(2.05, 0.46, 0.028), ash_boost);
	vec3 c_gold = mix(vec3(2.20, 1.15, 0.22), vec3(1.92, 0.76, 0.10), ash_boost);

	vec3 col = mix(c_soot, c_cherry, smoothstep(0.10, 0.42, temp));
	col = mix(col, c_orange, smoothstep(0.40, 0.74, temp));
	col = mix(col, c_gold, smoothstep(0.74, 0.98, temp) * (1.0 - smoothstep(0.0, 0.60, d)));
	vec3 cool_fill = mix(vec3(0.075, 0.080, 0.095), vec3(0.12, 0.055, 0.022), ash_boost);
	col += cool_fill * (1.0 - smoothstep(0.05, 0.35, temp)) * (1.0 - d * 0.45);
	col = min(col, mix(vec3(2.25, 1.20, 0.25), vec3(2.05, 0.86, 0.15), ash_boost));

	float alpha = clamp(core * fade * mix(0.72, 0.92, smoothstep(0.10, 0.50, temp)), 0.0, 0.92);
	if (alpha < 0.02) {
		discard;
	}
	ALBEDO = col;
	ALPHA = alpha;
}
"""
	_shared_ambient_ash_shader = sh
	return sh


static func _get_drip_shader() -> Shader:
	if _shared_drip_shader != null:
		return _shared_drip_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

varying vec4 v_col;

void vertex() {
	v_col = COLOR;
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * sx, 0.0),
		vec4(vec3(0.0, sy, 0.0), 0.0),
		vec4(INV_VIEW_MATRIX[2].xyz * sx, 0.0),
		MODEL_MATRIX[3]
	);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float pinch = mix(0.62, 1.85, clamp((0.5 - p.y * 0.5), 0.0, 1.0));
	float r = length(vec2(p.x * pinch, p.y));
	float mask = 1.0 - smoothstep(0.18, 0.96, r);
	float glint = (1.0 - smoothstep(0.0, 0.46, length(vec2(p.x + 0.16, p.y + 0.25)))) * 0.28;
	ALBEDO = min(v_col.rgb + vec3(glint * 0.65, glint * 0.85, glint), vec3(0.90, 0.94, 0.96));
	ALPHA = clamp(mask * v_col.a, 0.0, 0.72);
}
"""
	_shared_drip_shader = sh
	return sh


static func _get_bat_shader() -> Shader:
	if _shared_bat_shader != null:
		return _shared_bat_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded, fog_disabled;

varying vec4 v_col;
varying float v_wing;

void vertex() {
	v_col = COLOR;
	float ph = INSTANCE_CUSTOM.x;
	vec3 p = VERTEX;
	float wing = max(0.0, abs(p.x) - 0.042);
	p.y += wing * sin(TIME * 22.0 + ph * 4.0) * 1.65;
	v_wing = clamp(wing * 4.0, 0.0, 1.0);
	VERTEX = p;
}

void fragment() {
	vec3 under_rim = vec3(0.32, 0.11, 0.03) * (0.35 + 0.65 * v_wing);
	ALBEDO = min(v_col.rgb + under_rim, vec3(0.42, 0.20, 0.12));
	ALPHA = 1.0;
}
"""
	_shared_bat_shader = sh
	return sh


# ==============================================================================
# Spatial & Safety Helpers
# ==============================================================================

func _safe_set_mmi_xform(mmi_v: Variant, idx: int, xf: Transform3D) -> bool:
	if not (is_instance_valid(mmi_v) and mmi_v is MultiMeshInstance3D):
		return false
	var mmi := mmi_v as MultiMeshInstance3D
	var mm: MultiMesh = mmi.multimesh
	if mm == null or idx < 0 or idx >= mm.instance_count:
		return false
	mm.set_instance_transform(idx, xf)
	return true


func _tile_to_world_3d(tile: Vector2i) -> Vector3:
	if is_instance_valid(_renderer) and _renderer.has_method("tile_to_world_3d"):
		var rv: Variant = _renderer.call("tile_to_world_3d", tile)
		if rv is Vector3:
			return rv as Vector3
	var ev: int = 1
	if is_instance_valid(_m):
		var ev_d: Variant = _m.get("elevation")
		if ev_d is Dictionary:
			ev = int((ev_d as Dictionary).get(tile, 1))
	return Vector3((float(tile.x) + 0.5) * TILE_3D, _elev_to_y(ev), (float(tile.y) + 0.5) * TILE_3D)


func _elev_to_y(elev: int) -> float:
	if elev <= 0:
		return 0.0
	return float(clampi(elev, 0, 4)) * ELEV_STEP_Y


func _sample_floor_y(wx: float, wz: float, fallback_y: float) -> float:
	if is_instance_valid(_m):
		var tp := Vector2i(int(floor(wx / TILE_3D)), int(floor(wz / TILE_3D)))
		var ch_v: Variant = _m.get("chasms")
		if ch_v is Dictionary and (ch_v as Dictionary).has(tp):
			var br_v: Variant = _m.get("wooden_bridges")
			if not (br_v is Dictionary and (br_v as Dictionary).has(tp)):
				return _abyss_y
		if is_instance_valid(_renderer) and _renderer.has_method("sample_height_3d"):
			var hv: Variant = _renderer.call("sample_height_3d", Vector2(wx / SCALE_2D_TO_3D, wz / SCALE_2D_TO_3D))
			if hv is float or hv is int:
				return float(hv)
		var ev_v: Variant = _m.get("elevation")
		if ev_v is Dictionary:
			return _elev_to_y(int((ev_v as Dictionary).get(tp, 1)))
	return minf(fallback_y, 0.0)


func _is_blocked_tile(wp: Vector3) -> bool:
	if not is_instance_valid(_m):
		return false
	var tp := Vector2i(int(floor(wp.x / TILE_3D)), int(floor(wp.z / TILE_3D)))
	var w_v: Variant = _m.get("walls")
	if w_v is Dictionary and (w_v as Dictionary).has(tp):
		return true
	var c_v: Variant = _m.get("chasms")
	if c_v is Dictionary and (c_v as Dictionary).has(tp):
		return true
	return false
