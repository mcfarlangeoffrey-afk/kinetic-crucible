extends Node3D
class_name Diorama3DRenderer

## Kinetic Crucible — True 3D Angled Painterly Diorama Renderer (Godot 4.7 / Vulkan Forward+ Iris Xe Tuned)
## Renders the entire 44x28 compound, multi-tier elevations, chasms, real-time soft shadows, SSAO, Volumetric Fog,
## pooled dynamic torchlights, live 3D articulated actors & interactive props, animated 3D elemental surfaces &
## waterfalls, volumetric gas miasma & flipbook VFX, and diegetic 3D floor aiming over the exact 60 FPS simulation!

const Builder = preload("res://scripts/Diorama3DBuilder.gd")
const IconBank = preload("res://scripts/IconBank.gd")
const TILE_SIZE := 48.0
const TILE_3D := 2.0
const SCALE_2D_TO_3D := TILE_3D / TILE_SIZE
const OMNI_POOL_SIZE := 8
const ATMOSPHERE_PRESETS := ["CINEMATIC", "CRISP", "PERFORMANCE"]

var atmosphere_preset: String = "CINEMATIC"
var _shared_sky: Sky = null
var _shared_sky_mat: Material = null

var m: Node2D = null
var active: bool = true

# Core 3D Stage Nodes
var cam3d: Camera3D = null
var key_light: DirectionalLight3D = null
var fill_light: DirectionalLight3D = null
var hero_lantern: OmniLight3D = null
var hero_rim_light: OmniLight3D = null
var _omni_pool: Array[OmniLight3D] = []
var _flash_lights: Array = [] # Array of { pos: Vector3, col: Color, energy: float, ttl: float, max_ttl: float }
var _env_3d: Environment = null

var level_root: Node3D = null
var clutter_root: Node3D = null
var chandeliers_root: Node3D = null
var obstacles_root: Node3D = null
var wall_wear_root: Node3D = null
var actors_root: Node3D = null
var props_root: Node3D = null
var surfaces_root: Node3D = null
var vfx_root: Node3D = null
var reticle_root: Node3D = null
var apex_fx_root: Node3D = null

# Shared Painterly PBR Materials & Texture Cache
var _tex_cache: Dictionary = {}
var _mats: Dictionary = {}
var _arch_meshes: Dictionary = {}
var _world_shader_mats: Array[ShaderMaterial] = []
var _cutaway_shader_mats: Array[ShaderMaterial] = []
var _fov_shader_mats: Array[ShaderMaterial] = []
var _liquid_shader_mats: Array[ShaderMaterial] = []
var _gas_shader_mats: Array[ShaderMaterial] = []
var _noise_lut_tex: Texture2D = null
var _omni_pool_state: Array = [] # Smooth 0.18s interpolation targets for the 8 pooled OmniLight3Ds (0 extra lights!)
var _last_pan_reveal: float = -1.0
var _last_surface_hash: int = -1
var _static_fov_vis_dirty: bool = true
var _last_intro_pan_vis: bool = false
var _gas_collar_mesh: QuadMesh = null
var _gas_puff_mesh: QuadMesh = null
var _acid_fume_mesh: QuadMesh = null
var _flipbook_shader: Shader = null
var _slash_shader: Shader = null
var _kick_ribbon_shader: Shader = null
var _shockwave_shader: Shader = null
var _grounded_pbr_shader: Shader = null
var _explosion_core_shader: Shader = null
var _fireball_shader: Shader = null
var _blast_smoke_shader: Shader = null
var _ember_ash_shader: Shader = null
var _heat_haze_shader: Shader = null
var _scorch_decal_shader: Shader = null
var _explosion_core_mesh: SphereMesh = null
var _fireball_mesh: SphereMesh = null
var _ember_quad_mesh: QuadMesh = null
var _scorch_quad_mesh: QuadMesh = null
var _slash_ribbon_mesh: ArrayMesh = null
var _spark_mesh: BoxMesh = null
var _debris_wood_mesh: BoxMesh = null
var _debris_stone_mesh: PrismMesh = null
var _debris_wood_mat: StandardMaterial3D = null
var _debris_stone_mat: StandardMaterial3D = null
var _debris_charred_wood_mat: StandardMaterial3D = null
var _debris_charred_stone_mat: StandardMaterial3D = null
var _debris_iron_mat: StandardMaterial3D = null
var _debris_crystal_mat: StandardMaterial3D = null
var _debris_ceramic_mat: StandardMaterial3D = null
var _wall_wear_mesh: BoxMesh = null
var _wall_wear_shader: Shader = null
var _wall_wear_nodes: Dictionary = {} # Vector2i -> MeshInstance3D
var _flipbook_tex_cache: Dictionary = {}

# Real-time 44x28 Fog-of-War, Hitman Blueprint & Organic Liquid-Density GPU Textures
var _fov_img: Image = null
var _fov_tex: ImageTexture = null
var _fov_w: int = 1
var _fov_h: int = 1
var _liquid_img: Image = null
var _liquid_tex: ImageTexture = null
var _liquid_extra_img: Image = null
var _liquid_extra_tex: ImageTexture = null
var _carpet_burn_img: Image = null
var _carpet_burn_tex: ImageTexture = null

# Real-Time GPU 2D Shallow-Water Navier-Stokes PDE Ping-Pong Solver (256x256 RGBA16F Camera-Centered 24m Window = 4x faster PDE!)
const WATER_NS_W := 256
const WATER_NS_H := 256
const WATER_NS_SPAN_M := 24.0
var _ns_water_shader: Shader = null
var _ns_vp_a: SubViewport = null
var _ns_vp_b: SubViewport = null
var _ns_mat_a: ShaderMaterial = null
var _ns_mat_b: ShaderMaterial = null
var _ns_flip: bool = false
var _ns_reset_frames: int = 2
var _ns_origin_xz: Vector2 = Vector2.ZERO
var _ns_origin_inited: bool = false
var _ns_pending_impulses: Array = [] # Array of { world_xz: Vector2, rad_m: float, foam: float, vel: Vector2, h_push: float, r_push: float }
var _ns_prev_actor_pos: Dictionary = {} # String eid -> Vector2 sim_wpos
var _ns_elec_tween: Tween = null

# Dynamic Built Level Handles
var _level_data: Dictionary = {}
var _mounted_actors: Dictionary = {}  # String entity_id -> Dictionary { mount, rig3d, shadow_disc, orig_scale }
var _mounted_props: Dictionary = {}   # String entity_id -> Dictionary { mount, prop_rig3d }
var _chandelier_3d: Array = []        # Array of { idx, root, chain, winch, rope, dropped, drop_y }
var _proj_3d: Dictionary = {}         # int obj_id -> MeshInstance3D
var _surface_meshes: Dictionary = {}  # String kind -> MeshInstance3D
var _fire_cluster_nodes: Dictionary = {} # Vector2i -> Node3D
var _fire_cluster_sigs: Dictionary = {}  # Vector2i -> String
const MAX_ACID_FUME_WISPS := 6
var _fire_haze_nodes: Array[MeshInstance3D] = []
var _gas_cloud_nodes: Dictionary = {}    # Vector2i -> Node3D
var _gas_cloud_kinds: Dictionary = {}    # Vector2i -> String
var _acid_fume_nodes: Array[MeshInstance3D] = [] # Pooled sparse rising corrosive acid vapor wisps (cap <= 6)
var _waterfall_3d_nodes: Dictionary = {} # String wf_k -> Node3D
var _water_tile_xz: Array[Vector2] = []  # Cached world XZ of active NS fluid cells (Water/Oil/Acid) for camera-window culling
var _last_surface_sig: String = ""
var _last_wf_sig: String = ""
var _gas_part_strength: float = 0.0
var _gas_part_vel_xz: Vector2 = Vector2.ZERO
var _gas_warm_pos: Vector3 = Vector3(0.0, -50.0, 0.0)
var _gas_warm_col: Color = Color(1.32, 0.72, 0.24)
var _gas_warm_radius: float = 6.5
var _gas_warm_energy: float = 0.0
var _gas_warm_inited: bool = false
var _gas_birth_puff_frame: int = -1
var _gas_birth_puff_count: int = 0
var _suppress_gas_birth_puffs: bool = false

# 3D Tactical Floor Overlays (Engraved Brass Aim Reticle + Animated Force-Chevron Kick Ribbon + Arcane Spell Ring)
var _aim_ring_3d: MeshInstance3D = null
var _aim_dot_3d: MeshInstance3D = null
var _reticle_mat: ShaderMaterial = null
var _kick_beam_3d: MeshInstance3D = null
var _kick_bounce_beam_3d: MeshInstance3D = null
var _kick_tip_3d: MeshInstance3D = null
var _kick_mat: StandardMaterial3D = null
var _kick_ribbon_mat: ShaderMaterial = null
var _kick_bounce_ribbon_mat: ShaderMaterial = null
var _kick_tip_mat: ShaderMaterial = null
var _kick_chain_rings_3d: Array[MeshInstance3D] = []
var _kick_chain_mats: Array[ShaderMaterial] = []
var _kick_col: Color = Color(1.0, 0.78, 0.28)
var _spell_ring_3d: MeshInstance3D = null
var _spell_mat: StandardMaterial3D = null
var _spell_ring_mat: ShaderMaterial = null
var _danger_ring_nodes: Dictionary = {} # String key -> MeshInstance3D
var _stasis_arrows_3d: Dictionary = {}  # String eid -> Dictionary { root, shaft, head, aura, mat, aura_mat }
var _stasis_shaft_mesh: CylinderMesh = null
var _stasis_head_mesh: CylinderMesh = null
var _active_sparks: Array = []          # Array of { node, vel, t, dur, mat, floor_y, is_fire }
var _active_fire_embers: Array = []     # Array of { node, vel, t, dur, phase, base_sc }
var _ember_spawn_accum: float = 0.0
var _active_scorch_decals: Array = []   # Array of { node, mat, heat, t }
var _active_napalm_globs: Array = []    # Array of { node, vel, floor_y, t, dur }
var _active_debris: Array = []          # Array of { node, vel, ang_vel, floor_y, bounces, t, dur, base_sc }
var _active_skid_dust: Array = []       # Array of { node, vel, t, dur, base_sc, mat }
var _skid_dust_mesh: QuadMesh = null
var _slash_combo_flip: int = 0

# Pooled Diegetic 3D Hero Apex Timing Halos, Flask Tethers & Convergence Lines (Zero per-frame allocs!)
const APEX_RING_POOL_CAP := 16
const APEX_TETHER_POOL_CAP := 8
const APEX_LINE_POOL_CAP := 8
var _apex_ring_mesh: TorusMesh = null
var _apex_tether_mesh: CylinderMesh = null
var _apex_line_mesh: BoxMesh = null
var _apex_ring_pool: Array = []   # Array of { node: MeshInstance3D, mat: StandardMaterial3D }
var _apex_tether_pool: Array = [] # Array of { node: MeshInstance3D, mat: StandardMaterial3D }
var _apex_line_pool: Array = []   # Array of { node: MeshInstance3D, mat: StandardMaterial3D }

# World-to-Screen 2D Tactical Overlay (forged HP bars + damage-drain trails, alerts, elastic popups, [E] prompt!)
var _overlay_layer: CanvasLayer = null
var _overlay_ctrl: Control = null
var _popups_3d: Array = [] # Array of { pos3: Vector3, text: String, col: Color, t: float, dur: float }
var _enemy_hp_trails: Dictionary = {} # String eid -> float trail_ratio

# Pre-allocated unit polygons for AAA dark-fantasy overhead enemy bars (zero per-frame allocs!)
static var _SHIELD_POLY: PackedVector2Array = PackedVector2Array([
	Vector2(-5.5, -6.2),
	Vector2(5.5, -6.2),
	Vector2(5.3, -0.4),
	Vector2(3.2, 3.8),
	Vector2(0.0, 6.5),
	Vector2(-3.2, 3.8),
	Vector2(-5.3, -0.4),
])
static var _SHIELD_HI_POLY: PackedVector2Array = PackedVector2Array([
	Vector2(-4.4, -5.2),
	Vector2(0.0, -5.2),
	Vector2(0.0, 0.8),
	Vector2(-4.3, -0.2),
])
static var _SHIELD_RIM_POLY: PackedVector2Array = PackedVector2Array([
	Vector2(-5.5, -6.2),
	Vector2(5.5, -6.2),
	Vector2(5.3, -0.4),
	Vector2(3.2, 3.8),
	Vector2(0.0, 6.5),
	Vector2(-3.2, 3.8),
	Vector2(-5.3, -0.4),
	Vector2(-5.5, -6.2),
])
static var _ALERT_DIAMOND_POLY: PackedVector2Array = PackedVector2Array([
	Vector2(0.0, -5.8),
	Vector2(5.4, 0.0),
	Vector2(0.0, 5.8),
	Vector2(-5.4, 0.0),
])
static var _ALERT_DIAMOND_RIM: PackedVector2Array = PackedVector2Array([
	Vector2(0.0, -5.8),
	Vector2(5.4, 0.0),
	Vector2(0.0, 5.8),
	Vector2(-5.4, 0.0),
	Vector2(0.0, -5.8),
])

# Smooth Camera & Dynamic Light Tracking State
var _cam_focus_3d: Vector3 = Vector3(16.0, 1.15, 14.0)
var _cam_lookahead_3d: Vector3 = Vector3.ZERO
var _cam_punch_3d: Vector3 = Vector3.ZERO
var _hero_wet_level: float = 0.0
var _hero_oil_level: float = 0.0
var _hero_gas_level: float = 0.0
var _hero_fire_glow: float = 0.0
var _hero_soot_level: float = 0.0
var _hero_floor_soot: float = 0.0
var _hero_floor_grime: float = 0.0
var _portrait_light_dict: Dictionary = {
	"fire_dir": Vector3(-0.7, 0.18, 0.45),
	"fire_amt": 0.0,
	"bounce_col": Color(0.0, 0.0, 0.0),
	"key_tint": Color(1.0, 0.96, 0.90),
	"fill_tint": Color(0.48, 0.58, 0.86),
	"ambient_dim": 1.0,
	"lantern_on": true,
	"key_dir_local": Vector3(0.55, 0.72, 0.42),
	"accent_dir": Vector3(-0.6, 0.25, -0.7),
	"accent_col": Color(0.0, 0.0, 0.0),
	"accent_amt": 0.0,
	"yaw_vel": 0.0,
	"fwd_speed": 0.0,
	"lat_speed": 0.0,
	"vert_vel": 0.0,
	"land_impulse": 0.0,
	"dash_ratio": 0.0,
	"rear_threat": 0.0,
	"stealth_conceal": 0.0,
	"rack_focus": 0.0,
	"danger_dir_x": 0.0,
	"danger_amt": 0.0,
	"oil_coat": 0.0,
	"gas_haze": 0.0,
	"hero_readiness": 0.0,
	"vesper_reagent": "",
}
var _hero_wind_world: Vector3 = Vector3.ZERO
var _hero_prev_wpos_3d: Vector3 = Vector3.ZERO
var _hero_prev_wpos_valid: bool = false
var _cam_dist: float = 21.0
var _cam_pitch_deg: float = 39.5
var _cam_breath_dist: float = 0.0
var _cam_breath_pitch: float = 0.0
var _time: float = 0.0
var _light_sort_accum: float = 0.0
const MOTE_COUNT := 96
const CASCADE_SPARK_SLOTS := 16
var _ambient_motes_3d: Node3D = null
var _mote_mmi: MultiMeshInstance3D = null
var _mote_entries: Array = []
var _mote_plume_anchors: Array[Vector3] = []
var _mote_cascade_impacts: Array[Vector3] = []

# Batched Entity Contact Shadows & Brazier Flame/Smoke MultiMeshes (~60 individual MIs -> 3 draw calls!)
const ENTITY_SHADOW_CAP := 128
const BRAZIER_FLAME_CAP := 48
const BRAZIER_SMOKE_CAP := 24
var _entity_shadow_mmi: MultiMeshInstance3D = null
var _brazier_flame_mmi: MultiMeshInstance3D = null
var _brazier_smoke_mmi: MultiMeshInstance3D = null
var _oil_cask_merged_mesh: ArrayMesh = null
var _oil_cask_merged_mat: Material = null
var _oil_cask_merged_chap_foundry: bool = false

# Coalesced Dirty Architecture Chunk & Carpet-Burn Sync (eliminates 540..1,810 ms wall-shatter hitches!)
var _dirty_arch_tiles: Dictionary = {} # Vector2i -> true
var _carpet_burn_dirty: bool = false
var _builder_has_chunk_rebuild: int = -1 # -1 = unchecked, 0 = legacy full build, 1 = incremental 16x16 chunk rebuild

# One-Shot Vulkan Combat VFX PSO Warmup State (eliminates 438..500 ms first-explosion & 107..123 ms first-wall-wear stalls!)
var _pso_warmup_done: bool = false
var _pso_warmup_root: Node3D = null
var _pso_warmup_frames: int = 0

# Batched GPU MultiMesh VFX Pools (replaces 65..85 per-explosion MeshInstance3D/Material allocs -> 4 static draw calls!)
const VFX_SPARKS_CAP := 128
const VFX_EMBERS_CAP := 128
const VFX_DEBRIS_CAP := 64
var _vfx_sparks_mmi: MultiMeshInstance3D = null
var _vfx_embers_mmi: MultiMeshInstance3D = null
var _vfx_debris_stone_mmi: MultiMeshInstance3D = null
var _vfx_debris_wood_mmi: MultiMeshInstance3D = null
var _vfx_unit_quad: QuadMesh = null

# Per-Element Surface Dirty Hashes (spreading BURNING only rebuilds fire_bed + changed fire clusters!)
var _surf_hash_water: int = -1
var _surf_hash_oil: int = -1
var _surf_hash_slick: int = -1
var _surf_hash_ice: int = -1
var _surf_hash_acid: int = -1
var _surf_hash_fire: int = -1
var _surf_hash_gas: int = -1
var _surf_hash_liquid_tex: int = -1
var _surf_hash_extra_tex: int = -1

# Reusable CPU Hot-Path Scratch Buffers & Scan Throttles (zero per-frame dict/array allocs!)
var _live_ids_scratch: Dictionary = {}
var _stale_eids_scratch: Array[String] = []
var _hero_env_scan_accum: float = 1.0
var _hero_env_cached_fire: float = 0.0
var _hero_prev_gp: Vector2i = Vector2i(-999, -999)
var _portrait_scan_accum: float = 1.0
var _surface_hash_accum: float = 1.0
var _last_surface_quick_sig: int = -1
var _mote_plume_anchors_dirty: bool = true
var _mote_last_chap: int = -1

# Masterpiece 2.0 Foundry Hero Light, Ember & Overlook Camera State (populated by Diorama3DBuilder on floor build!)
var _foundry_furnace_positions: Array[Vector3] = []
var _foundry_cascade_positions: Array[Vector3] = []
var _foundry_chasm_anchor_positions: Array[Vector3] = []
var _bellows_pulse: float = 0.0
var _cam_overlook_blend: float = 0.0
var _cam_overlook_dist: float = 0.0
var _cam_overlook_pitch: float = 0.0
var _cam_overlook_look_z: float = 0.0
var _intro_focus_y: float = 1.25
var _intro_focus_y_init: bool = false
var _overstoke_fx_timer: float = 0.0
var _foundry_emergency_surge: bool = false
var _bellows_phase_accum: float = 0.0
var _active_foundry_fx: Array = [] # Transient WOW spectacle meshes (chimney plumes, thermal shockwave/dome, flume foam, catch glint — 0 lights!)
const BRUTE_CHARGE_POOL_CAP := 3
var _brute_charge_lanes: Array = [] # Pooled reusable 3D Brute charge-lane corridor telegraphs under vfx_root (0 lights!)

# Live 96x96 Out-of-Focus 3D Dungeon Portrait Backdrop Camera (shares World3D, excludes Layer 2 hero & reticles!)
var _portrait_bg_vp: SubViewport = null
var _portrait_bg_cam: Camera3D = null
var _portrait_bg_env: Environment = null
var _portrait_bg_accum: float = 0.0
var _portrait_bg_prev_pos: Vector3 = Vector3(1e9, 0.0, 0.0)
var _portrait_bg_yaw: float = 0.0
var _portrait_bg_yaw_vel: float = 0.0
var _portrait_bg_yaw_init: bool = false
var _portrait_bg_turn_active: bool = false
var _portrait_bg_fast: bool = false
var _portrait_rear_glance_cd: float = 0.0
var _portrait_affordance_cd: float = 0.0
var _chem_stepped_this_call: bool = false
var _portrait_prev_vy: float = 0.0
var _portrait_land_impulse: float = 0.0
var _portrait_bg_target_y: float = 0.82
var _portrait_bg_bound: bool = false

func _exit_tree() -> void:
	if m != null and is_instance_valid(m):
		var we := m.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we != null and we.environment != null:
			we.environment.sky = null
			we.environment.adjustment_color_correction = null
	_tex_cache.clear()
	_flipbook_tex_cache.clear()
	_arch_meshes.clear()
	_mats.clear()
	_world_shader_mats.clear()
	_cutaway_shader_mats.clear()
	_fov_shader_mats.clear()
	_liquid_shader_mats.clear()
	_gas_shader_mats.clear()
	_noise_lut_tex = null
	_omni_pool_state.clear()
	_mote_plume_anchors.clear()
	_mote_cascade_impacts.clear()
	_entity_shadow_mmi = null
	_brazier_flame_mmi = null
	_brazier_smoke_mmi = null
	_vfx_sparks_mmi = null
	_vfx_embers_mmi = null
	_vfx_debris_stone_mmi = null
	_vfx_debris_wood_mmi = null
	_vfx_unit_quad = null
	_dirty_arch_tiles.clear()
	_carpet_burn_dirty = false
	if _pso_warmup_root != null and is_instance_valid(_pso_warmup_root):
		if _pso_warmup_root.get_parent() != null:
			_pso_warmup_root.get_parent().remove_child(_pso_warmup_root)
		_pso_warmup_root.queue_free()
	_pso_warmup_root = null
	_pso_warmup_done = false
	_pso_warmup_frames = 0
	_oil_cask_merged_mesh = null
	_oil_cask_merged_mat = null
	_live_ids_scratch.clear()
	_stale_eids_scratch.clear()
	_gas_collar_mesh = null
	_gas_puff_mesh = null
	_acid_fume_mesh = null
	_gas_cloud_kinds.clear()
	_acid_fume_nodes.clear()
	_gas_warm_inited = false
	_gas_part_strength = 0.0
	_gas_part_vel_xz = Vector2.ZERO
	_gas_warm_energy = 0.0
	_fov_tex = null
	_fov_img = null
	_liquid_tex = null
	_liquid_img = null
	_liquid_extra_tex = null
	_liquid_extra_img = null
	_carpet_burn_tex = null
	_carpet_burn_img = null
	_ns_water_shader = null
	_ns_vp_a = null
	_ns_vp_b = null
	_ns_mat_a = null
	_ns_mat_b = null
	_ns_pending_impulses.clear()
	_ns_prev_actor_pos.clear()
	_ns_elec_tween = null
	_reticle_mat = null
	_kick_ribbon_mat = null
	_kick_bounce_ribbon_mat = null
	_kick_tip_mat = null
	_kick_chain_rings_3d.clear()
	_kick_chain_mats.clear()
	_spell_ring_mat = null
	_slash_shader = null
	_kick_ribbon_shader = null
	_shockwave_shader = null
	_grounded_pbr_shader = null
	_explosion_core_shader = null
	_fireball_shader = null
	_blast_smoke_shader = null
	_ember_ash_shader = null
	_heat_haze_shader = null
	_scorch_decal_shader = null
	_explosion_core_mesh = null
	_fireball_mesh = null
	_ember_quad_mesh = null
	_scorch_quad_mesh = null
	_slash_ribbon_mesh = null
	_spark_mesh = null
	_debris_wood_mesh = null
	_debris_stone_mesh = null
	_debris_wood_mat = null
	_debris_stone_mat = null
	_debris_charred_wood_mat = null
	_debris_charred_stone_mat = null
	_debris_iron_mat = null
	_debris_crystal_mat = null
	_debris_ceramic_mat = null
	_wall_wear_mesh = null
	_wall_wear_shader = null
	_wall_wear_nodes.clear()
	_stasis_shaft_mesh = null
	_stasis_head_mesh = null
	_skid_dust_mesh = null
	_danger_ring_nodes.clear()
	_stasis_arrows_3d.clear()
	_active_sparks.clear()
	_active_fire_embers.clear()
	_active_scorch_decals.clear()
	_active_napalm_globs.clear()
	_fire_cluster_sigs.clear()
	_fire_haze_nodes.clear()
	_active_debris.clear()
	_active_skid_dust.clear()
	_apex_ring_pool.clear()
	_apex_tether_pool.clear()
	_apex_line_pool.clear()
	_apex_ring_mesh = null
	_apex_tether_mesh = null
	_apex_line_mesh = null
	_enemy_hp_trails.clear()
	_foundry_furnace_positions.clear()
	_foundry_cascade_positions.clear()
	_foundry_chasm_anchor_positions.clear()
	_active_foundry_fx.clear()
	_brute_charge_lanes.clear()
	_overstoke_fx_timer = 0.0
	_foundry_emergency_surge = false
	_bellows_phase_accum = 0.0
	_shared_sky = null
	_shared_sky_mat = null
	if _portrait_bg_cam != null and is_instance_valid(_portrait_bg_cam):
		_portrait_bg_cam.environment = null
	if _portrait_bg_vp != null and is_instance_valid(_portrait_bg_vp):
		_portrait_bg_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_portrait_bg_cam = null
	_portrait_bg_vp = null
	_portrait_bg_env = null
	_portrait_bg_bound = false

# ==============================================================================
# Lifecycle & Setup
# ==============================================================================

func setup(host: Node2D) -> void:
	# Run AFTER Main/RealTimeController (priority 0) moves entities, and STRICTLY BEFORE CharacterRig3D (priority 20)
	# solves world-space Foot-Lock IK so mount.position is 100% current-frame (ZERO 1-frame foot drag!).
	process_priority = 10
	m = host
	name = "Diorama3D"
	_init_fov_texture(44, 28)
	_init_materials()
	_build_stage_nodes()
	_build_3d_reticles()
	_set_visual_layers_recursive(reticle_root, 2)
	_set_visual_layers_recursive(apex_fx_root, 2)
	_set_visual_layers_recursive(_ambient_motes_3d, 2)
	_build_2d_overlay()

func _build_stage_nodes() -> void:
	# 1. Cinematic 3D Tilted Diorama Camera (low-FOV telephoto framing = tactile No Rest for the Wicked miniature feel!)
	cam3d = Camera3D.new()
	cam3d.name = "DioramaCamera3D"
	cam3d.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam3d.fov = 31.0
	cam3d.near = 0.6
	cam3d.far = 260.0
	cam3d.current = active
	add_child(cam3d)

	# 2. Primary Real-Time Soft Shadow-Casting Key Light (tight 25m ortho frustum = +131% texel density at 0.0ms GPU cost!)
	key_light = DirectionalLight3D.new()
	key_light.name = "KeyLight3D"
	key_light.light_color = Color(0.66, 0.78, 0.98)
	key_light.light_energy = 1.08
	key_light.light_volumetric_fog_energy = 0.42
	key_light.rotation_degrees = Vector3(-42.0, 32.0, 0.0)
	key_light.shadow_enabled = true
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 25.0
	key_light.shadow_bias = 0.016
	key_light.shadow_normal_bias = 0.28
	key_light.shadow_opacity = 0.90
	key_light.shadow_blur = 1.65
	# Keep main shadow-casting key_light on Layer bit 10 so _portrait_bg_cam skips redundant 2048x2048 shadow-map re-renders!
	key_light.layers = 1 << 10
	add_child(key_light)

	# 3. Subterranean Counter-Rim Bounce Light (subtle cool iron rim — never washes out dark shadows!)
	fill_light = DirectionalLight3D.new()
	fill_light.name = "SubterraneanFill3D"
	fill_light.light_color = Color(0.46, 0.58, 0.84)
	fill_light.light_energy = 0.14
	fill_light.light_volumetric_fog_energy = 0.0
	fill_light.rotation_degrees = Vector3(18.0, -142.0, 0.0)
	fill_light.shadow_enabled = false
	add_child(fill_light)

	# 4. Hero's Live [L]-Toggleable Crucible Hip Lantern (tight Diablo IV warm torch pool — zero stadium floodlight wash!)
	hero_lantern = OmniLight3D.new()
	hero_lantern.name = "HeroLantern3D"
	hero_lantern.light_color = Color(1.0, 0.62, 0.24)
	hero_lantern.light_energy = 3.25
	hero_lantern.omni_range = 12.0
	hero_lantern.omni_attenuation = 1.48
	hero_lantern.light_volumetric_fog_energy = 1.25
	hero_lantern.shadow_enabled = false
	add_child(hero_lantern)

	# 4b. Dedicated Cool Sapphire Hero Rim Kicker (separates hair, velvet shoulders & cloak crisply against dark stone!)
	hero_rim_light = OmniLight3D.new()
	hero_rim_light.name = "HeroRimKicker3D"
	hero_rim_light.light_color = Color(0.56, 0.80, 1.0)
	hero_rim_light.light_energy = 2.45
	hero_rim_light.omni_range = 5.2
	hero_rim_light.omni_attenuation = 1.30
	hero_rim_light.light_volumetric_fog_energy = 0.0
	hero_rim_light.shadow_enabled = false
	add_child(hero_rim_light)

	# 5. Pooled Dynamic 3D OmniLight3Ds (nearest 8 visible lit braziers, sconces, fires & spell flashes — smooth 0.18s lerp!)
	_omni_pool_state.clear()
	for i in range(OMNI_POOL_SIZE):
		var ol := OmniLight3D.new()
		ol.name = "DynamicPoolLight_%d" % i
		ol.light_color = Color(1.0, 0.50, 0.14)
		ol.light_energy = 0.0
		ol.omni_range = 11.0
		ol.omni_attenuation = 1.48
		ol.light_volumetric_fog_energy = 2.10
		ol.shadow_enabled = false
		ol.visible = false
		add_child(ol)
		_omni_pool.append(ol)
		_omni_pool_state.append({
			"active": false,
			"inited": false,
			"cur_pos": Vector3.ZERO,
			"tgt_pos": Vector3.ZERO,
			"cur_col": Color(1.0, 0.50, 0.14),
			"tgt_col": Color(1.0, 0.50, 0.14),
			"cur_e": 0.0,
			"tgt_e": 0.0,
			"cur_rng": 11.0,
			"tgt_rng": 11.0,
			"cur_vf": 1.6,
			"tgt_vf": 1.6,
		})

	# Scene Hierarchy Buckets
	level_root = Node3D.new(); level_root.name = "Level3D"; add_child(level_root)
	clutter_root = Node3D.new(); clutter_root.name = "Clutter3D"; add_child(clutter_root)
	chandeliers_root = Node3D.new(); chandeliers_root.name = "Chandeliers3D"; add_child(chandeliers_root)
	obstacles_root = Node3D.new(); obstacles_root.name = "Obstacles3D"; add_child(obstacles_root)
	wall_wear_root = Node3D.new(); wall_wear_root.name = "WallWear3D"; add_child(wall_wear_root)
	surfaces_root = Node3D.new(); surfaces_root.name = "Surfaces3D"; add_child(surfaces_root)
	actors_root = Node3D.new(); actors_root.name = "Actors3D"; add_child(actors_root)
	props_root = Node3D.new(); props_root.name = "Props3D"; add_child(props_root)
	vfx_root = Node3D.new(); vfx_root.name = "VFX3D"; add_child(vfx_root)
	reticle_root = Node3D.new(); reticle_root.name = "Reticle3D"; add_child(reticle_root)
	apex_fx_root = Node3D.new(); apex_fx_root.name = "ApexFX3D"; add_child(apex_fx_root)

	# 6. Crisp 64x64 Shared-World3D Portrait Backdrop Camera (f/2.0 optical hex bokeh: readable looming Bosses, monsters & flames at ~65% lower GPU cost!)
	_portrait_bg_vp = SubViewport.new()
	_portrait_bg_vp.name = "PortraitBackdropWorldVP"
	_portrait_bg_vp.size = Vector2i(64, 64)
	_portrait_bg_vp.own_world_3d = false
	_portrait_bg_vp.transparent_bg = false
	_portrait_bg_vp.msaa_3d = Viewport.MSAA_DISABLED
	_portrait_bg_vp.use_taa = false
	_portrait_bg_vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_portrait_bg_vp.use_debanding = false
	_portrait_bg_vp.mesh_lod_threshold = 8.0
	_portrait_bg_vp.positional_shadow_atlas_size = 0
	_portrait_bg_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_portrait_bg_vp)

	_portrait_bg_env = Environment.new()
	_portrait_bg_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_portrait_bg_env.tonemap_exposure = 1.44
	_portrait_bg_env.background_mode = Environment.BG_COLOR
	_portrait_bg_env.background_color = Color(0.032, 0.042, 0.068, 1.0)
	_portrait_bg_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_portrait_bg_env.ambient_light_color = Color(0.38, 0.44, 0.62, 1.0)
	_portrait_bg_env.ambient_light_energy = 1.12
	_portrait_bg_env.ssao_enabled = false
	_portrait_bg_env.volumetric_fog_enabled = false
	_portrait_bg_env.glow_enabled = false

	_portrait_bg_cam = Camera3D.new()
	_portrait_bg_cam.name = "PortraitBackdropCam3D"
	_portrait_bg_cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	_portrait_bg_cam.fov = 52.0
	_portrait_bg_cam.near = 0.18
	_portrait_bg_cam.far = 8.0
	# Exclude Visual Layer 2 (bit 1: Player doll, reticles, StaticContactAO3D, rubble, motes, micro-clutter) AND bit 10 (main 2048px directional shadow pass)!
	_portrait_bg_cam.cull_mask = (1048575 & ~(1 << 1)) & ~(1 << 10)
	_portrait_bg_cam.environment = _portrait_bg_env
	_portrait_bg_cam.current = true
	_portrait_bg_vp.add_child(_portrait_bg_cam)

	# Batched 3D Ambient Atmospheric Motes (96 multi-tone glowing embers / pale slag ash / sunlit dust in 1 single MultiMesh draw call!)
	_ambient_motes_3d = Node3D.new()
	_ambient_motes_3d.name = "AmbientMotes3D"
	add_child(_ambient_motes_3d)
	var m_mesh := QuadMesh.new()
	m_mesh.size = Vector2(0.16, 0.16)
	var m_mat := StandardMaterial3D.new()
	m_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m_mat.billboard_keep_scale = true
	m_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m_mat.vertex_color_use_as_albedo = true
	if m != null and m.light_tex != null:
		m_mat.albedo_texture = m.light_tex
	m_mat.albedo_color = Color(1.15, 0.90, 0.58, 0.68)
	_mats["mote"] = m_mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = m_mesh
	mm.instance_count = MOTE_COUNT
	_mote_mmi = MultiMeshInstance3D.new()
	_mote_mmi.name = "AmbientMotesBatch"
	_mote_mmi.multimesh = mm
	_mote_mmi.material_override = m_mat
	_mote_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mote_mmi.layers = 2
	_mote_mmi.custom_aabb = AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 80.0, 400.0))
	_ambient_motes_3d.add_child(_mote_mmi)
	_mote_entries.clear()
	for mi_idx in range(MOTE_COUNT):
		var base_sc: float = 0.54 + fmod(float(mi_idx) * 0.37, 0.94)
		mm.set_instance_transform(mi_idx, Transform3D(Basis.from_scale(Vector3(base_sc, base_sc, base_sc)), Vector3.ZERO))
		mm.set_instance_color(mi_idx, Color(1.0, 1.0, 1.0, 1.0))
		_mote_entries.append({
			"idx": mi_idx,
			"off": Vector3(
				sin(float(mi_idx) * 2.31) * 14.5,
				fmod(float(mi_idx) * 0.59, 6.4) + 0.25,
				cos(float(mi_idx) * 1.73) * 12.0
			),
			"phase": float(mi_idx) * 1.37,
			"speed": 0.38 + fmod(float(mi_idx) * 0.29, 0.78),
			"base_sc": base_sc,
			"kind": mi_idx % 3, # 0 = hot spark, 1 = mid ember / warm dust, 2 = pale slag ash / cool speck
		})

	# Batched Entity Contact Shadows MultiMesh (1 draw call for all actors & props, Layer 2 excluded from portrait backdrop!)
	var st_sh := SurfaceTool.new()
	st_sh.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_sh.set_normal(Vector3.UP)
	st_sh.set_uv(Vector2(0.0, 0.0)); st_sh.add_vertex(Vector3(-1.125, 0.0, -1.125))
	st_sh.set_uv(Vector2(1.0, 0.0)); st_sh.add_vertex(Vector3(1.125, 0.0, -1.125))
	st_sh.set_uv(Vector2(1.0, 1.0)); st_sh.add_vertex(Vector3(1.125, 0.0, 1.125))
	st_sh.set_uv(Vector2(0.0, 0.0)); st_sh.add_vertex(Vector3(-1.125, 0.0, -1.125))
	st_sh.set_uv(Vector2(1.0, 1.0)); st_sh.add_vertex(Vector3(1.125, 0.0, 1.125))
	st_sh.set_uv(Vector2(0.0, 1.0)); st_sh.add_vertex(Vector3(-1.125, 0.0, 1.125))
	var mm_sh := MultiMesh.new()
	mm_sh.transform_format = MultiMesh.TRANSFORM_3D
	mm_sh.mesh = st_sh.commit()
	mm_sh.instance_count = ENTITY_SHADOW_CAP
	mm_sh.visible_instance_count = 0
	_entity_shadow_mmi = MultiMeshInstance3D.new()
	_entity_shadow_mmi.name = "EntityContactShadowsMM3D"
	_entity_shadow_mmi.multimesh = mm_sh
	_entity_shadow_mmi.material_override = _mats.get("contact_shadow")
	_entity_shadow_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_entity_shadow_mmi.layers = 2
	_entity_shadow_mmi.custom_aabb = AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 80.0, 400.0))
	add_child(_entity_shadow_mmi)

	# Batched Brazier Flame & Rising Smoke MultiMeshes (18+ per-brazier flame/smoke quads -> 2 draw calls!)
	var bf_q := QuadMesh.new()
	bf_q.size = Vector2(1.0, 1.0)
	var mm_bf := MultiMesh.new()
	mm_bf.transform_format = MultiMesh.TRANSFORM_3D
	mm_bf.mesh = bf_q
	mm_bf.instance_count = BRAZIER_FLAME_CAP
	mm_bf.visible_instance_count = 0
	_brazier_flame_mmi = MultiMeshInstance3D.new()
	_brazier_flame_mmi.name = "BrazierFlamesMM3D"
	_brazier_flame_mmi.multimesh = mm_bf
	_brazier_flame_mmi.material_override = _mats.get("fire_brazier", _mats.get("fire"))
	_brazier_flame_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_brazier_flame_mmi.custom_aabb = AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 80.0, 400.0))
	add_child(_brazier_flame_mmi)

	var bs_q := QuadMesh.new()
	bs_q.size = Vector2(1.0, 1.0)
	var mm_bs := MultiMesh.new()
	mm_bs.transform_format = MultiMesh.TRANSFORM_3D
	mm_bs.mesh = bs_q
	mm_bs.instance_count = BRAZIER_SMOKE_CAP
	mm_bs.visible_instance_count = 0
	_brazier_smoke_mmi = MultiMeshInstance3D.new()
	_brazier_smoke_mmi.name = "BrazierSmokeMM3D"
	_brazier_smoke_mmi.multimesh = mm_bs
	_brazier_smoke_mmi.material_override = _mats.get("fire_smoke")
	_brazier_smoke_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_brazier_smoke_mmi.custom_aabb = AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 80.0, 400.0))
	add_child(_brazier_smoke_mmi)

	# Batched GPU MultiMesh VFX Pools (Sparks, Fire Embers/Blast Ash, Stone Debris & Wood Debris -> 4 static draw calls, Layer 2!)
	if _spark_mesh != null:
		var m_sp_pool := StandardMaterial3D.new()
		m_sp_pool.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m_sp_pool.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m_sp_pool.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m_sp_pool.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m_sp_pool.vertex_color_use_as_albedo = true
		m_sp_pool.render_priority = 7
		m_sp_pool.albedo_color = Color.WHITE
		_mats["vfx_spark_pool"] = m_sp_pool
		var mm_sp := MultiMesh.new()
		mm_sp.transform_format = MultiMesh.TRANSFORM_3D
		mm_sp.use_colors = true
		mm_sp.mesh = _spark_mesh
		mm_sp.instance_count = VFX_SPARKS_CAP
		mm_sp.visible_instance_count = 0
		_vfx_sparks_mmi = MultiMeshInstance3D.new()
		_vfx_sparks_mmi.name = "VfxSparksMM3D"
		_vfx_sparks_mmi.multimesh = mm_sp
		_vfx_sparks_mmi.material_override = m_sp_pool
		_vfx_sparks_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_vfx_sparks_mmi.layers = 2
		_vfx_sparks_mmi.custom_aabb = AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 80.0, 400.0))
		add_child(_vfx_sparks_mmi)

	if _ember_quad_mesh != null:
		var m_em_pool := StandardMaterial3D.new()
		m_em_pool.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m_em_pool.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m_em_pool.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m_em_pool.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m_em_pool.billboard_keep_scale = true
		m_em_pool.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m_em_pool.vertex_color_use_as_albedo = true
		m_em_pool.render_priority = 7
		if m != null and m.light_tex != null:
			m_em_pool.albedo_texture = m.light_tex
		m_em_pool.albedo_color = Color.WHITE
		_mats["vfx_ember_pool"] = m_em_pool
		var mm_em := MultiMesh.new()
		mm_em.transform_format = MultiMesh.TRANSFORM_3D
		mm_em.use_colors = true
		mm_em.mesh = _ember_quad_mesh
		mm_em.instance_count = VFX_EMBERS_CAP
		mm_em.visible_instance_count = 0
		_vfx_embers_mmi = MultiMeshInstance3D.new()
		_vfx_embers_mmi.name = "VfxEmbersMM3D"
		_vfx_embers_mmi.multimesh = mm_em
		_vfx_embers_mmi.material_override = m_em_pool
		_vfx_embers_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_vfx_embers_mmi.layers = 2
		_vfx_embers_mmi.custom_aabb = AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 80.0, 400.0))
		add_child(_vfx_embers_mmi)

	if _debris_stone_mesh != null:
		var m_ds_pool := StandardMaterial3D.new()
		m_ds_pool.albedo_texture = _load_pbr_tex("res://art/pbr3d/wall_cathedral_albedo.png", true)
		m_ds_pool.albedo_color = Color.WHITE
		m_ds_pool.vertex_color_use_as_albedo = true
		m_ds_pool.roughness = 0.88
		_mats["vfx_debris_stone_pool"] = m_ds_pool
		var mm_ds := MultiMesh.new()
		mm_ds.transform_format = MultiMesh.TRANSFORM_3D
		mm_ds.use_colors = true
		mm_ds.mesh = _debris_stone_mesh
		mm_ds.instance_count = VFX_DEBRIS_CAP
		mm_ds.visible_instance_count = 0
		_vfx_debris_stone_mmi = MultiMeshInstance3D.new()
		_vfx_debris_stone_mmi.name = "VfxDebrisStoneMM3D"
		_vfx_debris_stone_mmi.multimesh = mm_ds
		_vfx_debris_stone_mmi.material_override = m_ds_pool
		_vfx_debris_stone_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_vfx_debris_stone_mmi.layers = 2
		_vfx_debris_stone_mmi.custom_aabb = AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 80.0, 400.0))
		add_child(_vfx_debris_stone_mmi)

	if _debris_wood_mesh != null:
		var m_dw_pool := StandardMaterial3D.new()
		m_dw_pool.albedo_texture = _load_pbr_tex("res://art/pbr3d/wood_oak_albedo.png", true)
		m_dw_pool.albedo_color = Color.WHITE
		m_dw_pool.vertex_color_use_as_albedo = true
		m_dw_pool.roughness = 0.86
		_mats["vfx_debris_wood_pool"] = m_dw_pool
		var mm_dw := MultiMesh.new()
		mm_dw.transform_format = MultiMesh.TRANSFORM_3D
		mm_dw.use_colors = true
		mm_dw.mesh = _debris_wood_mesh
		mm_dw.instance_count = VFX_DEBRIS_CAP
		mm_dw.visible_instance_count = 0
		_vfx_debris_wood_mmi = MultiMeshInstance3D.new()
		_vfx_debris_wood_mmi.name = "VfxDebrisWoodMM3D"
		_vfx_debris_wood_mmi.multimesh = mm_dw
		_vfx_debris_wood_mmi.material_override = m_dw_pool
		_vfx_debris_wood_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_vfx_debris_wood_mmi.layers = 2
		_vfx_debris_wood_mmi.custom_aabb = AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 80.0, 400.0))
		add_child(_vfx_debris_wood_mmi)

func _build_3d_reticles() -> void:
	# 1. Diegetic Engraved Tarnished-Brass / Arcane Ground Reticle Quad (replaces stark white torus!)
	_aim_ring_3d = MeshInstance3D.new()
	var rq := QuadMesh.new()
	rq.size = Vector2(1.22, 1.22)
	_aim_ring_3d.mesh = rq
	_aim_ring_3d.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_aim_ring_3d.material_override = _mats.get("reticle")
	_aim_ring_3d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aim_ring_3d.sorting_offset = 1.2
	_aim_ring_3d.visible = false
	reticle_root.add_child(_aim_ring_3d)
	_aim_dot_3d = null

	# 2. Animated Directional Force-Chevron 3D Kick Trajectory Ribbon & Engraved Impact Rune!
	_kick_mat = StandardMaterial3D.new()
	_kick_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_kick_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_kick_mat.albedo_color = Color(1.0, 0.78, 0.28, 0.88)
	_kick_beam_3d = MeshInstance3D.new()
	var kq := QuadMesh.new()
	kq.size = Vector2(0.76, 1.0)
	_kick_beam_3d.mesh = kq
	_kick_beam_3d.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_kick_beam_3d.material_override = _kick_ribbon_mat if _kick_ribbon_mat != null else _kick_mat
	_kick_beam_3d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_kick_beam_3d.visible = false
	reticle_root.add_child(_kick_beam_3d)

	# 2b. Second Bank-Shot / Prism-Bounce Kick Ribbon Segment + 3 Chain Impact Target Rings!
	_kick_bounce_beam_3d = MeshInstance3D.new()
	var kbq := QuadMesh.new()
	kbq.size = Vector2(0.72, 1.0)
	_kick_bounce_beam_3d.mesh = kbq
	_kick_bounce_beam_3d.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_kick_bounce_beam_3d.material_override = _kick_bounce_ribbon_mat if _kick_bounce_ribbon_mat != null else _kick_mat
	_kick_bounce_beam_3d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_kick_bounce_beam_3d.visible = false
	reticle_root.add_child(_kick_bounce_beam_3d)

	_kick_chain_rings_3d.clear()
	_kick_chain_mats.clear()
	for _ci_r in range(3):
		var cr := MeshInstance3D.new()
		var crq := QuadMesh.new()
		crq.size = Vector2(1.56, 1.56)
		cr.mesh = crq
		cr.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		var cmat: ShaderMaterial = null
		if _kick_tip_mat != null:
			cmat = _kick_tip_mat.duplicate() as ShaderMaterial
			cmat.set_shader_parameter("reticle_alpha", 0.90)
			cmat.set_shader_parameter("spin_speed", 3.0)
			cr.material_override = cmat
		else:
			cr.material_override = _kick_mat
		cr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cr.visible = false
		reticle_root.add_child(cr)
		_kick_chain_rings_3d.append(cr)
		if cmat != null:
			_kick_chain_mats.append(cmat)

	_kick_tip_3d = MeshInstance3D.new()
	var ktq := QuadMesh.new()
	ktq.size = Vector2(1.42, 1.42)
	_kick_tip_3d.mesh = ktq
	_kick_tip_3d.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_kick_tip_3d.material_override = _kick_tip_mat if _kick_tip_mat != null else _kick_mat
	_kick_tip_3d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_kick_tip_3d.visible = false
	reticle_root.add_child(_kick_tip_3d)

	# 3. Armed Spell Engraved Arcane Target Ring in 3D!
	_spell_mat = StandardMaterial3D.new()
	_spell_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spell_mat.albedo_color = Color(0.42, 0.85, 1.0, 0.78)
	_spell_ring_3d = MeshInstance3D.new()
	var srq := QuadMesh.new()
	srq.size = Vector2(3.65, 3.65)
	_spell_ring_3d.mesh = srq
	_spell_ring_3d.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_spell_ring_3d.material_override = _spell_ring_mat if _spell_ring_mat != null else _spell_mat
	_spell_ring_3d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spell_ring_3d.visible = false
	reticle_root.add_child(_spell_ring_3d)

func _build_2d_overlay() -> void:
	# Dedicated lightweight screen-space CanvasLayer strictly below Main's HUD for unprojected HP bars, alerts & popups!
	_overlay_layer = CanvasLayer.new()
	_overlay_layer.name = "Diorama3DMicroHUD"
	_overlay_layer.layer = 0
	add_child(_overlay_layer)

	_overlay_ctrl = Control.new()
	_overlay_ctrl.name = "MicroHUDDraw"
	_overlay_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_ctrl.draw.connect(_draw_micro_hud)
	_overlay_layer.add_child(_overlay_ctrl)

# ==============================================================================
# Painterly PBR Texture Loading & Shared Material Setup
# ==============================================================================

func _get_noise_lut() -> Texture2D:
	if _noise_lut_tex != null:
		return _noise_lut_tex
	if ResourceLoader.exists("res://scripts/AAAVisualAssets.gd"):
		var aaa_cls: Variant = load("res://scripts/AAAVisualAssets.gd")
		if aaa_cls != null and aaa_cls.has_method("get_noise_lut"):
			_noise_lut_tex = aaa_cls.call("get_noise_lut") as Texture2D
	return _noise_lut_tex

func _get_chapter_lut(chap: int) -> Texture3D:
	if ResourceLoader.exists("res://scripts/AAAVisualAssets.gd"):
		var aaa_cls: Variant = load("res://scripts/AAAVisualAssets.gd")
		if aaa_cls != null and aaa_cls.has_method("get_chapter_lut"):
			return aaa_cls.call("get_chapter_lut", chap) as Texture3D
	return null

func _load_pbr_tex(path: String, is_srgb: bool = true) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	var tex: Texture2D = null
	# Prefer Godot's VRAM-compressed BC7/BC5 .ctex resource first (4x lower shared-LPDDR bandwidth on Intel Iris Xe!)
	if ResourceLoader.exists(path):
		tex = ResourceLoader.load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var img := Image.new()
		if img.load(ProjectSettings.globalize_path(path)) == OK:
			if img.get_format() != Image.FORMAT_RGBA8 and img.get_format() != Image.FORMAT_RGB8:
				img.convert(Image.FORMAT_RGBA8)
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	if tex == null:
		# Clean neutral fallback texture so headless/missing assets never error
		var fb := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		fb.fill(Color(0.5, 0.5, 1.0, 1.0) if not is_srgb else Color(0.45, 0.48, 0.54, 1.0))
		tex = ImageTexture.create_from_image(fb)
	_tex_cache[path] = tex
	return tex

func _make_world_mat(shader: Shader, base_name: String, uv_scale: float, is_wall: bool, is_cliff: bool, normal_depth: float, rough_bias: float = 0.0, use_mesh_uv: bool = false, parallax_depth: float = 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("albedo_tex", _load_pbr_tex("res://art/pbr3d/%s_albedo.png" % base_name, true))
	mat.set_shader_parameter("normal_tex", _load_pbr_tex("res://art/pbr3d/%s_normal.png" % base_name, false))
	mat.set_shader_parameter("orm_tex", _load_pbr_tex("res://art/pbr3d/%s_orm.png" % base_name, false))
	mat.set_shader_parameter("fov_tex", _fov_tex)
	var nlut: Texture2D = _get_noise_lut()
	if nlut != null:
		mat.set_shader_parameter("noise_lut", nlut)
	mat.set_shader_parameter("uv_scale", uv_scale)
	mat.set_shader_parameter("use_mesh_uv", use_mesh_uv)
	mat.set_shader_parameter("is_wall_surface", is_wall)
	mat.set_shader_parameter("is_cliff_surface", is_cliff)
	mat.set_shader_parameter("normal_depth", normal_depth)
	mat.set_shader_parameter("rough_bias", rough_bias)
	mat.set_shader_parameter("parallax_depth", parallax_depth)
	mat.set_shader_parameter("cutaway_enabled", 1.0 if is_wall else 0.0)
	_world_shader_mats.append(mat)
	if is_wall:
		_cutaway_shader_mats.append(mat)
	_fov_shader_mats.append(mat)
	return mat

func _extract_glb_mesh(path: String) -> Mesh:
	if not ResourceLoader.exists(path):
		return null
	var pk := load(path) as PackedScene
	if pk == null:
		return null
	var inst := pk.instantiate()
	if inst == null:
		return null
	var found: Mesh = _find_first_mesh(inst)
	inst.free()
	return found

func _find_first_mesh(n: Node) -> Mesh:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		return (n as MeshInstance3D).mesh
	for ch in n.get_children():
		var fm: Mesh = _find_first_mesh(ch)
		if fm != null:
			return fm
	return null

func _init_arch_meshes() -> void:
	_arch_meshes.clear()
	var arch_defs := {
		"pilaster": "res://models/arch/gothic_pilaster.glb",
		"archway": "res://models/arch/gothic_archway.glb",
		"sconce": "res://models/arch/gothic_sconce.glb",
		"corbel": "res://models/arch/gothic_corbel_buttress.glb",
		"coping": "res://models/arch/gothic_wall_coping.glb",
		"banner": "res://models/arch/gothic_banner.glb",
		"bridge": "res://models/arch/gothic_bridge_span.glb",
		"bridge_rail": "res://models/arch/gothic_bridge_rail.glb",
		"chain": "res://models/arch/gothic_chain.glb",
		"wall_arcade": "res://models/arch/gothic_wall_arcade.glb",
		"sarcophagus": "res://models/arch/gothic_sarcophagus.glb",
		"candle_shrine": "res://models/arch/gothic_candle_shrine.glb",
		"broken_column": "res://models/arch/gothic_broken_column.glb",
		"flagstone_relief": "res://models/arch/gothic_flagstone_relief.glb",
		"chasm_ruin_arch": "res://models/arch/chasm_ruin_arch.glb",
		"chasm_ruin_pillar": "res://models/arch/chasm_ruin_pillar.glb",
		"rubble": "res://models/props/moss_rubble_cc0.glb",
		"door_leaf": "res://models/props/castle_door_cc0.glb",
		"candelabra": "res://models/props/candelabra_cc0.glb",
		"bronze_urn": "res://models/props/bronze_urn_cc0.glb",
		"clay_pot": "res://models/props/clay_pot_cc0.glb",
		"wood_bucket": "res://models/props/wood_bucket_cc0.glb",
		"bookshelf": "res://models/props/bookshelf_cc0.glb",
		"gothic_altar": "res://models/props/gothic_altar_cc0.glb",
		"crate": "res://models/props/crate_cc0.glb",
		"chest": "res://models/props/chest_cc0.glb",
		"gothic_statue": "res://models/props/gothic_statue.glb",
	}
	for k in arch_defs.keys():
		var m_res: Mesh = _extract_glb_mesh(str(arch_defs[k]))
		if m_res != null:
			_arch_meshes[k] = m_res
	_mats["arch_meshes"] = _arch_meshes

func _init_materials() -> void:
	var sh_world := load("res://shaders/diorama_3d_world.gdshader") as Shader
	var sh_world_wall: Shader = load("res://shaders/diorama_3d_world_wall.gdshader") as Shader if ResourceLoader.exists("res://shaders/diorama_3d_world_wall.gdshader") else sh_world
	var sh_water := load("res://shaders/diorama_3d_water.gdshader") as Shader
	var sh_oil := load("res://shaders/diorama_3d_oil.gdshader") as Shader
	var sh_acid := load("res://shaders/diorama_3d_acid.gdshader") as Shader
	var sh_ice := load("res://shaders/diorama_3d_ice.gdshader") as Shader
	var sh_fire_bed := load("res://shaders/diorama_3d_fire_bed.gdshader") as Shader
	var sh_fire := load("res://shaders/diorama_3d_fire.gdshader") as Shader
	var sh_wf := load("res://shaders/diorama_3d_waterfall.gdshader") as Shader
	var sh_molten_wf: Shader = load("res://shaders/diorama_3d_molten_cascade.gdshader") as Shader if ResourceLoader.exists("res://shaders/diorama_3d_molten_cascade.gdshader") else null
	var sh_godray := load("res://shaders/diorama_3d_godray.gdshader") as Shader
	var sh_abyss := load("res://shaders/diorama_3d_abyss.gdshader") as Shader
	if ResourceLoader.exists("res://shaders/diorama_3d_flipbook.gdshader"):
		_flipbook_shader = load("res://shaders/diorama_3d_flipbook.gdshader") as Shader

	_mats["floor_mid"] = _make_world_mat(sh_world, "floor_mid", 0.19, false, false, 1.65, -0.04, false, 0.11)
	_mats["floor_high"] = _make_world_mat(sh_world, "floor_high", 0.165, false, false, 1.55, -0.06, false, 0.08)
	_mats["floor_sunken"] = _make_world_mat(sh_world, "floor_sunken", 0.24, false, false, 1.60, -0.06, false, 0.12)
	# Grounded Fractured Stone Floor Slab Shader (CRUMBLING_SLAB & Weak Fractured Ledges — real cracked dungeon stone!)
	var sh_frac: Shader = load("res://shaders/diorama_3d_fractured_floor.gdshader") as Shader if ResourceLoader.exists("res://shaders/diorama_3d_fractured_floor.gdshader") else null
	var nlut_init: Texture2D = _get_noise_lut()
	if sh_frac != null:
		for f_spec in [["fractured_floor", "floor_mid", 0.19], ["fractured_floor_high", "floor_high", 0.165]]:
			var mf := ShaderMaterial.new()
			mf.shader = sh_frac
			var tname: String = str(f_spec[1])
			mf.set_shader_parameter("albedo_tex", _load_pbr_tex("res://art/pbr3d/%s_albedo.png" % tname, true))
			mf.set_shader_parameter("normal_tex", _load_pbr_tex("res://art/pbr3d/%s_normal.png" % tname, false))
			mf.set_shader_parameter("orm_tex", _load_pbr_tex("res://art/pbr3d/%s_orm.png" % tname, false))
			mf.set_shader_parameter("fov_tex", _fov_tex)
			if nlut_init != null:
				mf.set_shader_parameter("noise_lut", nlut_init)
			mf.set_shader_parameter("map_size_3d", Vector2(float(_fov_w) * TILE_3D, float(_fov_h) * TILE_3D))
			mf.set_shader_parameter("uv_scale", float(f_spec[2]))
			mf.set_shader_parameter("normal_depth", 1.65)
			mf.set_shader_parameter("pan_reveal", 0.0)
			mf.set_shader_parameter("shake_heat", 0.0)
			_mats[str(f_spec[0])] = mf
			_fov_shader_mats.append(mf)
	else:
		_mats["fractured_floor"] = _mats["floor_mid"]
		_mats["fractured_floor_high"] = _mats["floor_high"]
	var m_wall_c: ShaderMaterial = _make_world_mat(sh_world_wall, "wall_cathedral", 0.22, true, false, 1.65, 0.02, false, 0.095)
	m_wall_c.set_shader_parameter("cutaway_rx", 4.8)
	m_wall_c.set_shader_parameter("cutaway_rz", 6.4)
	_mats["wall_cathedral"] = m_wall_c
	# Dead-matte dark obsidian cutaway wall top (cutaway_enabled=1.0 via sh_world_wall so foreground tier walls never leave floating black roof strips!)
	var m_wcap: ShaderMaterial = _make_world_mat(sh_world_wall, "cliff_basalt", 0.22, true, false, 1.15, 0.48, false, 0.0)
	m_wcap.set_shader_parameter("moss_amount", 0.0)
	m_wcap.set_shader_parameter("wet_sheen", 0.0)
	m_wcap.set_shader_parameter("cutaway_enabled", 1.0)
	m_wcap.set_shader_parameter("cutaway_rx", 4.8)
	m_wcap.set_shader_parameter("cutaway_rz", 6.4)
	_mats["wall_cap"] = m_wcap
	_mats["cliff_basalt"] = _make_world_mat(sh_world, "cliff_basalt", 0.20, false, true, 1.80, 0.04, false, 0.12)
	_mats["trim_stone"] = _make_world_mat(sh_world, "wall_cathedral", 0.26, false, false, 1.45, -0.02, false, 0.05)
	_mats["wood_oak"] = _make_world_mat(sh_world, "wood_oak", 0.35, false, false, 1.48, 0.0, true, 0.0)
	# Tier 1 Frayed, Tattered Woven Cathedral Rug Shader (ornate tarnished-gold border + frayed fringe + soft shadow)
	var sh_carpet: Shader = load("res://shaders/diorama_3d_carpet.gdshader") as Shader if ResourceLoader.exists("res://shaders/diorama_3d_carpet.gdshader") else null
	if sh_carpet != null:
		var m_carpet := ShaderMaterial.new()
		m_carpet.shader = sh_carpet
		m_carpet.set_shader_parameter("albedo_tex", _load_pbr_tex("res://art/pbr3d/carpet_royal_albedo.png", true))
		m_carpet.set_shader_parameter("normal_tex", _load_pbr_tex("res://art/pbr3d/carpet_royal_normal.png", false))
		m_carpet.set_shader_parameter("orm_tex", _load_pbr_tex("res://art/pbr3d/carpet_royal_orm.png", false))
		m_carpet.set_shader_parameter("fov_tex", _fov_tex)
		if _carpet_burn_tex != null:
			m_carpet.set_shader_parameter("carpet_burn_tex", _carpet_burn_tex)
		m_carpet.set_shader_parameter("map_size_3d", Vector2(float(_fov_w) * TILE_3D, float(_fov_h) * TILE_3D))
		m_carpet.set_shader_parameter("uv_scale", 0.28)
		m_carpet.set_shader_parameter("normal_depth", 1.35)
		m_carpet.set_shader_parameter("pan_reveal", 0.0)
		_mats["carpet_royal"] = m_carpet
		_fov_shader_mats.append(m_carpet)
	else:
		var m_carpet_fb: ShaderMaterial = _make_world_mat(sh_world, "carpet_royal", 0.28, false, false, 1.30, 0.0)
		m_carpet_fb.set_shader_parameter("moss_amount", 0.0)
		m_carpet_fb.set_shader_parameter("wet_sheen", 0.0)
		_mats["carpet_royal"] = m_carpet_fb

	# Forged Hammered-Iron & Tarnished Cathedral Bronze PBR Shaders (micro-normal relief + oxidized cavity roughness + 5-tier soot AO!)
	var sh_fmetal: Shader = load("res://shaders/diorama_3d_forged_metal.gdshader") as Shader if ResourceLoader.exists("res://shaders/diorama_3d_forged_metal.gdshader") else null
	if sh_fmetal != null:
		var m_iron := ShaderMaterial.new()
		m_iron.shader = sh_fmetal
		m_iron.set_shader_parameter("base_tint", Color(0.22, 0.24, 0.28))
		m_iron.set_shader_parameter("edge_tint", Color(0.56, 0.60, 0.68))
		m_iron.set_shader_parameter("soot_tint", Color(0.06, 0.065, 0.075))
		m_iron.set_shader_parameter("roughness_base", 0.36)
		m_iron.set_shader_parameter("metallic_val", 0.88)
		m_iron.set_shader_parameter("foundry_mode", 0.0)
		m_iron.set_shader_parameter("ao_floor_y", 0.0)
		if nlut_init != null:
			m_iron.set_shader_parameter("noise_lut", nlut_init)
		_mats["iron"] = m_iron

		var m_brass := ShaderMaterial.new()
		m_brass.shader = sh_fmetal
		m_brass.set_shader_parameter("base_tint", Color(0.52, 0.40, 0.21))
		m_brass.set_shader_parameter("edge_tint", Color(0.88, 0.74, 0.44))
		m_brass.set_shader_parameter("soot_tint", Color(0.08, 0.06, 0.05))
		m_brass.set_shader_parameter("roughness_base", 0.34)
		m_brass.set_shader_parameter("metallic_val", 0.82)
		m_brass.set_shader_parameter("foundry_mode", 0.0)
		m_brass.set_shader_parameter("ao_floor_y", 0.0)
		if nlut_init != null:
			m_brass.set_shader_parameter("noise_lut", nlut_init)
		_mats["brass"] = m_brass
	else:
		var m_iron_fb := StandardMaterial3D.new()
		m_iron_fb.albedo_color = Color(0.20, 0.22, 0.26)
		m_iron_fb.metallic = 0.85
		m_iron_fb.roughness = 0.38
		_mats["iron"] = m_iron_fb

		var m_brass_fb := StandardMaterial3D.new()
		m_brass_fb.albedo_color = Color(0.46, 0.36, 0.20)
		m_brass_fb.metallic = 0.76
		m_brass_fb.roughness = 0.42
		_mats["brass"] = m_brass_fb

	# Elemental 3D Surface Materials (Vulkan 1.3 Forward+ Unified Multi-Fluid 512x512 Navier-Stokes Optical Pipeline!)
	var water_ns_tex: Texture2D = _get_flipbook_tex("WATER_NS")
	var oil_visc_tex: Texture2D = _get_flipbook_tex("OIL_VISC")
	var acid_vitriol_tex: Texture2D = _get_flipbook_tex("ACID_VITRIOL")
	# Preload combat VFX flipbooks at boot so the first explosion never stalls on ~120 ms lazy PNG/CTEX loads!
	for fb_preload in ["BLAST_SMOKE", "SHOCK_DUST", "EXPLOSION", "FIRE_LOOP", "FIRE_FLUID"]:
		_get_flipbook_tex(fb_preload)
	if ResourceLoader.exists("res://shaders/diorama_3d_water_ns_sim.gdshader"):
		_ns_water_shader = load("res://shaders/diorama_3d_water_ns_sim.gdshader") as Shader

	var m_water := ShaderMaterial.new()
	m_water.shader = sh_water
	m_water.render_priority = 1
	m_water.set_shader_parameter("fov_tex", _fov_tex)
	m_water.set_shader_parameter("liquid_tex", _liquid_tex)
	if water_ns_tex != null:
		m_water.set_shader_parameter("water_ns_tex", water_ns_tex)
	m_water.set_shader_parameter("ns_sim_size", Vector2(WATER_NS_W, WATER_NS_H))
	m_water.set_shader_parameter("ns_span_m", WATER_NS_SPAN_M)
	m_water.set_shader_parameter("ns_sim_active", 0.0)
	_mats["water"] = m_water
	_fov_shader_mats.append(m_water)
	_liquid_shader_mats.append(m_water)
	_init_water_ns_sim()

	var m_acid := ShaderMaterial.new()
	m_acid.shader = sh_acid if sh_acid != null else sh_water
	m_acid.render_priority = 2
	m_acid.set_shader_parameter("fov_tex", _fov_tex)
	m_acid.set_shader_parameter("liquid_tex", _liquid_tex)
	if acid_vitriol_tex != null:
		m_acid.set_shader_parameter("acid_vitriol_tex", acid_vitriol_tex)
	m_acid.set_shader_parameter("has_acid_tex", 1.0 if acid_vitriol_tex != null else 0.0)
	m_acid.set_shader_parameter("ns_sim_size", Vector2(WATER_NS_W, WATER_NS_H))
	m_acid.set_shader_parameter("ns_span_m", WATER_NS_SPAN_M)
	m_acid.set_shader_parameter("ns_sim_active", 0.0)
	_mats["acid"] = m_acid
	_fov_shader_mats.append(m_acid)
	_liquid_shader_mats.append(m_acid)

	var m_oil := ShaderMaterial.new()
	m_oil.shader = sh_oil
	m_oil.render_priority = 2
	m_oil.set_shader_parameter("fov_tex", _fov_tex)
	m_oil.set_shader_parameter("liquid_tex", _liquid_tex)
	m_oil.set_shader_parameter("liquid_extra_tex", _liquid_extra_tex)
	m_oil.set_shader_parameter("is_slick_on_water", 0.0)
	if oil_visc_tex != null:
		m_oil.set_shader_parameter("oil_visc_tex", oil_visc_tex)
	m_oil.set_shader_parameter("has_oil_tex", 1.0 if oil_visc_tex != null else 0.0)
	m_oil.set_shader_parameter("ns_sim_size", Vector2(WATER_NS_W, WATER_NS_H))
	m_oil.set_shader_parameter("ns_span_m", WATER_NS_SPAN_M)
	m_oil.set_shader_parameter("ns_sim_active", 0.0)
	_mats["oil"] = m_oil
	_fov_shader_mats.append(m_oil)
	_liquid_shader_mats.append(m_oil)

	var m_oil_slick := ShaderMaterial.new()
	m_oil_slick.shader = sh_oil
	m_oil_slick.render_priority = 3
	m_oil_slick.set_shader_parameter("fov_tex", _fov_tex)
	m_oil_slick.set_shader_parameter("liquid_tex", _liquid_tex)
	m_oil_slick.set_shader_parameter("liquid_extra_tex", _liquid_extra_tex)
	m_oil_slick.set_shader_parameter("is_slick_on_water", 1.0)
	if oil_visc_tex != null:
		m_oil_slick.set_shader_parameter("oil_visc_tex", oil_visc_tex)
	m_oil_slick.set_shader_parameter("has_oil_tex", 1.0 if oil_visc_tex != null else 0.0)
	m_oil_slick.set_shader_parameter("ns_sim_size", Vector2(WATER_NS_W, WATER_NS_H))
	m_oil_slick.set_shader_parameter("ns_span_m", WATER_NS_SPAN_M)
	m_oil_slick.set_shader_parameter("ns_sim_active", 0.0)
	_mats["oil_slick"] = m_oil_slick
	_fov_shader_mats.append(m_oil_slick)
	_liquid_shader_mats.append(m_oil_slick)

	var m_ice := ShaderMaterial.new()
	m_ice.shader = sh_ice if sh_ice != null else sh_oil
	m_ice.render_priority = 2
	m_ice.set_shader_parameter("fov_tex", _fov_tex)
	m_ice.set_shader_parameter("liquid_tex", _liquid_tex)
	if nlut_init != null:
		m_ice.set_shader_parameter("noise_lut", nlut_init)
	_mats["ice"] = m_ice
	_fov_shader_mats.append(m_ice)
	_liquid_shader_mats.append(m_ice)

	var fire_fluid_tex: Texture2D = _get_flipbook_tex("FIRE_FLUID")

	var m_fire_bed := ShaderMaterial.new()
	m_fire_bed.shader = sh_fire_bed
	m_fire_bed.render_priority = 2
	m_fire_bed.set_shader_parameter("fov_tex", _fov_tex)
	m_fire_bed.set_shader_parameter("liquid_extra_tex", _liquid_extra_tex)
	if fire_fluid_tex != null:
		m_fire_bed.set_shader_parameter("fluid_tex", fire_fluid_tex)
	_mats["fire_bed"] = m_fire_bed
	_fov_shader_mats.append(m_fire_bed)
	_liquid_shader_mats.append(m_fire_bed)

	var m_fire := ShaderMaterial.new()
	m_fire.shader = sh_fire
	m_fire.render_priority = 5
	if fire_fluid_tex != null:
		m_fire.set_shader_parameter("fluid_tex", fire_fluid_tex)
	m_fire.set_shader_parameter("speed", 1.35)
	m_fire.set_shader_parameter("hdr_intensity", 0.90)
	m_fire.set_shader_parameter("soft_depth", 0.28)
	m_fire.set_shader_parameter("cam_tilt", 0.24)
	m_fire.set_shader_parameter("alpha_mult", 0.95)
	m_fire.set_shader_parameter("smoke_mode", 0.0)
	m_fire.set_shader_parameter("multi_tongue", 1.0)
	m_fire.set_shader_parameter("tint_color", Color(1.0, 0.95, 0.88))
	_mats["fire"] = m_fire

	var m_fire_oil := ShaderMaterial.new()
	m_fire_oil.shader = sh_fire
	m_fire_oil.render_priority = 5
	if fire_fluid_tex != null:
		m_fire_oil.set_shader_parameter("fluid_tex", fire_fluid_tex)
	m_fire_oil.set_shader_parameter("speed", 1.50)
	m_fire_oil.set_shader_parameter("hdr_intensity", 0.98)
	m_fire_oil.set_shader_parameter("soft_depth", 0.24)
	m_fire_oil.set_shader_parameter("cam_tilt", 0.24)
	m_fire_oil.set_shader_parameter("alpha_mult", 0.98)
	m_fire_oil.set_shader_parameter("smoke_mode", 0.0)
	m_fire_oil.set_shader_parameter("multi_tongue", 1.0)
	m_fire_oil.set_shader_parameter("tint_color", Color(1.0, 0.82, 0.66))
	_mats["fire_oil"] = m_fire_oil

	var m_fire_braz := ShaderMaterial.new()
	m_fire_braz.shader = sh_fire
	m_fire_braz.render_priority = 5
	if fire_fluid_tex != null:
		m_fire_braz.set_shader_parameter("fluid_tex", fire_fluid_tex)
	m_fire_braz.set_shader_parameter("speed", 1.18)
	m_fire_braz.set_shader_parameter("hdr_intensity", 0.94)
	m_fire_braz.set_shader_parameter("soft_depth", 0.16)
	m_fire_braz.set_shader_parameter("cam_tilt", 0.20)
	m_fire_braz.set_shader_parameter("alpha_mult", 1.0)
	m_fire_braz.set_shader_parameter("smoke_mode", 0.0)
	m_fire_braz.set_shader_parameter("multi_tongue", 0.35)
	m_fire_braz.set_shader_parameter("tint_color", Color(1.0, 0.94, 0.86))
	_mats["fire_brazier"] = m_fire_braz

	var m_fire_sc := ShaderMaterial.new()
	m_fire_sc.shader = sh_fire
	m_fire_sc.render_priority = 5
	if fire_fluid_tex != null:
		m_fire_sc.set_shader_parameter("fluid_tex", fire_fluid_tex)
	m_fire_sc.set_shader_parameter("speed", 1.42)
	m_fire_sc.set_shader_parameter("hdr_intensity", 0.92)
	m_fire_sc.set_shader_parameter("soft_depth", 0.10)
	m_fire_sc.set_shader_parameter("cam_tilt", 0.18)
	m_fire_sc.set_shader_parameter("alpha_mult", 0.98)
	m_fire_sc.set_shader_parameter("smoke_mode", 0.0)
	m_fire_sc.set_shader_parameter("multi_tongue", 0.25)
	m_fire_sc.set_shader_parameter("tint_color", Color(1.0, 0.94, 0.84))
	_mats["fire_sconce"] = m_fire_sc

	var m_fire_smk := ShaderMaterial.new()
	m_fire_smk.shader = sh_fire
	m_fire_smk.render_priority = 3
	if fire_fluid_tex != null:
		m_fire_smk.set_shader_parameter("fluid_tex", fire_fluid_tex)
	m_fire_smk.set_shader_parameter("speed", 0.78)
	m_fire_smk.set_shader_parameter("hdr_intensity", 1.0)
	m_fire_smk.set_shader_parameter("soft_depth", 0.45)
	m_fire_smk.set_shader_parameter("cam_tilt", 0.22)
	m_fire_smk.set_shader_parameter("alpha_mult", 0.88)
	m_fire_smk.set_shader_parameter("smoke_mode", 1.0)
	m_fire_smk.set_shader_parameter("tint_color", Color(1.0, 0.96, 0.92))
	_mats["fire_smoke"] = m_fire_smk

	if sh_wf != null or sh_molten_wf != null:
		for wf_spec in [["waterfall_water", 0, 2.6], ["waterfall_oil", 1, 2.0], ["waterfall_fire_oil", 2, 2.8], ["waterfall_molten", 3, 1.65]]:
			var wf_mode_i: int = int(wf_spec[1])
			var chosen_wf_sh: Shader = sh_molten_wf if (wf_mode_i >= 1 and sh_molten_wf != null) else sh_wf
			if chosen_wf_sh == null:
				continue
			var m_wfi := ShaderMaterial.new()
			m_wfi.shader = chosen_wf_sh
			m_wfi.render_priority = 4
			m_wfi.set_shader_parameter("fluid_mode", wf_mode_i)
			m_wfi.set_shader_parameter("fall_speed", float(wf_spec[2]))
			if water_ns_tex != null:
				m_wfi.set_shader_parameter("water_ns_tex", water_ns_tex)
			_mats[str(wf_spec[0])] = m_wfi
		if _mats.has("waterfall_molten"):
			_mats["molten_cascade"] = _mats["waterfall_molten"]

	var m_godray := ShaderMaterial.new()
	m_godray.shader = sh_godray
	_mats["godray"] = m_godray
	var m_godray_cool := ShaderMaterial.new()
	m_godray_cool.shader = sh_godray
	m_godray_cool.set_shader_parameter("ray_color", Color(0.62, 0.88, 1.0, 0.16))
	_mats["godray_cool"] = m_godray_cool
	var m_godray_crimson := ShaderMaterial.new()
	m_godray_crimson.shader = sh_godray
	m_godray_crimson.set_shader_parameter("ray_color", Color(1.0, 0.44, 0.34, 0.16))
	_mats["godray_crimson"] = m_godray_crimson
	var m_godray_slate := ShaderMaterial.new()
	m_godray_slate.shader = sh_godray
	m_godray_slate.set_shader_parameter("ray_color", Color(0.56, 0.72, 0.92, 0.16))
	_mats["godray_slate"] = m_godray_slate

	# Stained-Glass Rose Window & Projected Floor Light Mosaic Materials (3 Gothic jewel palettes, 0 OmniLights!)
	var sh_stained := load("res://shaders/diorama_3d_stained_glass.gdshader") as Shader
	if sh_stained != null:
		var sg_presets := [
			["gold", Vector3(1.0, 0.78, 0.28), Vector3(0.96, 0.42, 0.14)],
			["sapphire", Vector3(0.32, 0.76, 1.0), Vector3(0.56, 0.94, 1.0)],
			["crimson", Vector3(0.98, 0.26, 0.36), Vector3(1.0, 0.68, 0.22)],
		]
		for sgp in sg_presets:
			var nm_sg: String = str(sgp[0])
			var mw_sg := ShaderMaterial.new()
			mw_sg.shader = sh_stained
			mw_sg.render_priority = 5
			mw_sg.set_shader_parameter("primary_color", sgp[1])
			mw_sg.set_shader_parameter("accent_color", sgp[2])
			mw_sg.set_shader_parameter("intensity", 1.85)
			mw_sg.set_shader_parameter("projection_mode", 0)
			_mats["stained_win_" + nm_sg] = mw_sg
			var mp_sg := ShaderMaterial.new()
			mp_sg.shader = sh_stained
			mp_sg.render_priority = 3
			mp_sg.set_shader_parameter("primary_color", sgp[1])
			mp_sg.set_shader_parameter("accent_color", sgp[2])
			mp_sg.set_shader_parameter("intensity", 1.25)
			mp_sg.set_shader_parameter("projection_mode", 1)
			_mats["stained_proj_" + nm_sg] = mp_sg

	# Obsidian Foundry Molten Hearth, Hot Casting Bed & Bolted Iron Deck Plate Shaders (0 OmniLights!)
	var sh_molten: Shader = load("res://shaders/diorama_3d_molten_hearth.gdshader") as Shader if ResourceLoader.exists("res://shaders/diorama_3d_molten_hearth.gdshader") else null
	if sh_molten != null:
		var m_hearth := ShaderMaterial.new()
		m_hearth.shader = sh_molten
		m_hearth.set_shader_parameter("mode", 0)
		m_hearth.set_shader_parameter("cool_blend", 0.0)
		m_hearth.set_shader_parameter("bellows_pulse", 0.5)
		_mats["molten_hearth_core"] = m_hearth

		var m_cbed := ShaderMaterial.new()
		m_cbed.shader = sh_molten
		m_cbed.set_shader_parameter("mode", 1)
		m_cbed.set_shader_parameter("cool_blend", 0.0)
		m_cbed.set_shader_parameter("bellows_pulse", 0.0)
		_mats["casting_bed_hot"] = m_cbed

		var m_ideck := ShaderMaterial.new()
		m_ideck.shader = sh_molten
		m_ideck.set_shader_parameter("mode", 2)
		m_ideck.set_shader_parameter("cool_blend", 0.0)
		m_ideck.set_shader_parameter("bellows_pulse", 0.0)
		m_ideck.set_shader_parameter("fov_tex", _fov_tex)
		m_ideck.set_shader_parameter("map_size_3d", Vector2(float(_fov_w) * TILE_3D, float(_fov_h) * TILE_3D))
		m_ideck.set_shader_parameter("pan_reveal", 0.0)
		_mats["iron_deck_plate"] = m_ideck
		_fov_shader_mats.append(m_ideck)
	else:
		var m_hearth_fb := StandardMaterial3D.new()
		m_hearth_fb.albedo_color = Color(1.0, 0.54, 0.14)
		m_hearth_fb.emission_enabled = true
		m_hearth_fb.emission = Color(1.0, 0.48, 0.10)
		m_hearth_fb.emission_energy_multiplier = 3.0
		m_hearth_fb.roughness = 0.35
		_mats["molten_hearth_core"] = m_hearth_fb

		var m_cbed_fb := StandardMaterial3D.new()
		m_cbed_fb.albedo_color = Color(0.20, 0.13, 0.11)
		m_cbed_fb.emission_enabled = true
		m_cbed_fb.emission = Color(1.0, 0.40, 0.08)
		m_cbed_fb.emission_energy_multiplier = 2.0
		m_cbed_fb.roughness = 0.72
		_mats["casting_bed_hot"] = m_cbed_fb

		var m_ideck_fb := StandardMaterial3D.new()
		m_ideck_fb.albedo_color = Color(0.18, 0.20, 0.24)
		m_ideck_fb.metallic = 0.72
		m_ideck_fb.roughness = 0.48
		_mats["iron_deck_plate"] = m_ideck_fb

	var m_abyss := ShaderMaterial.new()
	m_abyss.shader = sh_abyss
	_mats["abyss"] = m_abyss

	# Soft Gaussian Contact Shadow Decal (rich occluded boot-contact core grounding every hero, enemy & prop!)
	var sh_cshad := load("res://shaders/diorama_3d_contact_shadow.gdshader") as Shader
	var m_cshad := ShaderMaterial.new()
	m_cshad.shader = sh_cshad
	m_cshad.set_shader_parameter("shadow_color", Vector3(0.004, 0.006, 0.014))
	m_cshad.set_shader_parameter("shadow_opacity", 0.88)
	m_cshad.set_shader_parameter("softness", 2.65)
	_mats["contact_shadow"] = m_cshad

	# Diegetic Engraved Tarnished-Brass / Arcane Ground Reticle + Pillar #4 Combat VFX Shaders!
	var sh_ret := load("res://shaders/diorama_3d_reticle.gdshader") as Shader
	_reticle_mat = ShaderMaterial.new()
	_reticle_mat.shader = sh_ret
	_reticle_mat.render_priority = 4
	_reticle_mat.set_shader_parameter("reticle_color", Vector3(0.96, 0.74, 0.34))
	_reticle_mat.set_shader_parameter("reticle_alpha", 0.76)
	_reticle_mat.set_shader_parameter("spin_speed", 0.65)
	_mats["reticle"] = _reticle_mat

	_slash_shader = load("res://shaders/diorama_3d_slash_arc.gdshader") as Shader
	_kick_ribbon_shader = load("res://shaders/diorama_3d_kick_ribbon.gdshader") as Shader
	_shockwave_shader = load("res://shaders/diorama_3d_shockwave.gdshader") as Shader
	_grounded_pbr_shader = load("res://shaders/diorama_3d_grounded_pbr.gdshader") as Shader
	if ResourceLoader.exists("res://shaders/diorama_3d_explosion_core.gdshader"):
		_explosion_core_shader = load("res://shaders/diorama_3d_explosion_core.gdshader") as Shader
	if ResourceLoader.exists("res://shaders/diorama_3d_fireball.gdshader"):
		_fireball_shader = load("res://shaders/diorama_3d_fireball.gdshader") as Shader
	if ResourceLoader.exists("res://shaders/diorama_3d_blast_smoke.gdshader"):
		_blast_smoke_shader = load("res://shaders/diorama_3d_blast_smoke.gdshader") as Shader
	if ResourceLoader.exists("res://shaders/diorama_3d_ember_ash.gdshader"):
		_ember_ash_shader = load("res://shaders/diorama_3d_ember_ash.gdshader") as Shader
	if ResourceLoader.exists("res://shaders/diorama_3d_heat_haze.gdshader"):
		_heat_haze_shader = load("res://shaders/diorama_3d_heat_haze.gdshader") as Shader
		var m_haze := ShaderMaterial.new()
		m_haze.shader = _heat_haze_shader
		m_haze.render_priority = 4
		m_haze.set_shader_parameter("strength", 0.0085)
		m_haze.set_shader_parameter("speed", 3.6)
		m_haze.set_shader_parameter("fade_alpha", 0.78)
		m_haze.set_shader_parameter("radial_ring_mode", 0.0)
		_mats["heat_haze"] = m_haze
	if ResourceLoader.exists("res://shaders/diorama_3d_scorch_decal.gdshader"):
		_scorch_decal_shader = load("res://shaders/diorama_3d_scorch_decal.gdshader") as Shader
	if ResourceLoader.exists("res://shaders/diorama_3d_wall_wear.gdshader"):
		_wall_wear_shader = load("res://shaders/diorama_3d_wall_wear.gdshader") as Shader
	_wall_wear_mesh = BoxMesh.new()
	_wall_wear_mesh.size = Vector3(TILE_3D + 0.05, 3.24, TILE_3D + 0.05)
	_vfx_unit_quad = QuadMesh.new()
	_vfx_unit_quad.size = Vector2(1.0, 1.0)
	_explosion_core_mesh = SphereMesh.new()
	_explosion_core_mesh.radius = 1.0
	_explosion_core_mesh.height = 2.0
	_explosion_core_mesh.radial_segments = 20
	_explosion_core_mesh.rings = 12
	_fireball_mesh = SphereMesh.new()
	_fireball_mesh.radius = 1.0
	_fireball_mesh.height = 2.0
	_fireball_mesh.radial_segments = 28
	_fireball_mesh.rings = 18
	_ember_quad_mesh = QuadMesh.new()
	_ember_quad_mesh.size = Vector2(0.11, 0.16)
	_scorch_quad_mesh = QuadMesh.new()
	_scorch_quad_mesh.size = Vector2(1.0, 1.0)
	var m_ember := StandardMaterial3D.new()
	m_ember.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_ember.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_ember.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m_ember.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m_ember.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m_ember.render_priority = 7
	if m != null and m.light_tex != null:
		m_ember.albedo_texture = m.light_tex
	m_ember.albedo_color = Color(2.8, 1.25, 0.24, 0.95)
	_mats["ember_spark"] = m_ember
	_slash_ribbon_mesh = _build_slash_ribbon_mesh()
	_spark_mesh = BoxMesh.new()
	_spark_mesh.size = Vector3(0.032, 0.032, 0.42)

	# Pooled Physical 3D Wood Splinter & Chiseled Limestone Debris Meshes + Materials!
	_debris_wood_mesh = BoxMesh.new()
	_debris_wood_mesh.size = Vector3(0.46, 0.065, 0.13)
	_debris_stone_mesh = PrismMesh.new()
	_debris_stone_mesh.size = Vector3(0.26, 0.22, 0.24)
	_debris_wood_mat = StandardMaterial3D.new()
	_debris_wood_mat.albedo_texture = _load_pbr_tex("res://art/pbr3d/wood_oak_albedo.png", true)
	_debris_wood_mat.albedo_color = Color(0.82, 0.64, 0.46)
	_debris_wood_mat.roughness = 0.84
	_debris_stone_mat = StandardMaterial3D.new()
	_debris_stone_mat.albedo_texture = _load_pbr_tex("res://art/pbr3d/wall_cathedral_albedo.png", true)
	_debris_stone_mat.albedo_color = Color(0.68, 0.66, 0.68)
	_debris_stone_mat.roughness = 0.88

	# Batched World-Space Storytelling Floor Decals (soot, cracks, damp moss, scuffs — 1 draw call!)
	var sh_fdecal := load("res://shaders/diorama_3d_floor_decal.gdshader") as Shader
	if sh_fdecal != null:
		var m_fdecal := ShaderMaterial.new()
		m_fdecal.shader = sh_fdecal
		m_fdecal.set_shader_parameter("fov_tex", _fov_tex)
		if nlut_init != null:
			m_fdecal.set_shader_parameter("noise_lut", nlut_init)
		m_fdecal.set_shader_parameter("map_size_3d", Vector2(float(_fov_w) * TILE_3D, float(_fov_h) * TILE_3D))
		m_fdecal.set_shader_parameter("pan_reveal", 0.0)
		_mats["floor_decal"] = m_fdecal
		_fov_shader_mats.append(m_fdecal)

	# Tier 1 Rising Wall-Sconce Soot Streaks (1 draw call, 0 lights!)
	if ResourceLoader.exists("res://shaders/diorama_3d_wall_soot.gdshader"):
		var sh_soot := load("res://shaders/diorama_3d_wall_soot.gdshader") as Shader
		if sh_soot != null:
			var m_soot := ShaderMaterial.new()
			m_soot.shader = sh_soot
			m_soot.set_shader_parameter("fov_tex", _fov_tex)
			m_soot.set_shader_parameter("map_size_3d", Vector2(float(_fov_w) * TILE_3D, float(_fov_h) * TILE_3D))
			m_soot.set_shader_parameter("pan_reveal", 0.0)
			_mats["wall_soot"] = m_soot
			_fov_shader_mats.append(m_soot)

	# Tier 1 Underlit Subterranean Floor-Grate Pit Glow (1 draw call, 0 lights!)
	if ResourceLoader.exists("res://shaders/diorama_3d_grate_glow.gdshader"):
		var sh_grate := load("res://shaders/diorama_3d_grate_glow.gdshader") as Shader
		if sh_grate != null:
			var m_grate := ShaderMaterial.new()
			m_grate.shader = sh_grate
			m_grate.set_shader_parameter("fov_tex", _fov_tex)
			m_grate.set_shader_parameter("map_size_3d", Vector2(float(_fov_w) * TILE_3D, float(_fov_h) * TILE_3D))
			m_grate.set_shader_parameter("pan_reveal", 0.0)
			_mats["grate_glow"] = m_grate
			_fov_shader_mats.append(m_grate)

	if _kick_ribbon_shader != null:
		_kick_ribbon_mat = ShaderMaterial.new()
		_kick_ribbon_mat.shader = _kick_ribbon_shader
		_kick_ribbon_mat.set_shader_parameter("ribbon_color", Vector3(1.0, 0.78, 0.28))
		_kick_ribbon_mat.set_shader_parameter("ribbon_len", 4.0)
		_kick_bounce_ribbon_mat = ShaderMaterial.new()
		_kick_bounce_ribbon_mat.shader = _kick_ribbon_shader
		_kick_bounce_ribbon_mat.set_shader_parameter("ribbon_color", Vector3(0.28, 0.84, 1.0))
		_kick_bounce_ribbon_mat.set_shader_parameter("ribbon_len", 3.5)

	# Shared 3D Chronos Stasis Arrow & Skid Dust Meshes
	_stasis_shaft_mesh = CylinderMesh.new()
	_stasis_shaft_mesh.top_radius = 0.085
	_stasis_shaft_mesh.bottom_radius = 0.085
	_stasis_shaft_mesh.height = 1.0
	_stasis_shaft_mesh.radial_segments = 10
	_stasis_head_mesh = CylinderMesh.new()
	_stasis_head_mesh.top_radius = 0.0
	_stasis_head_mesh.bottom_radius = 0.28
	_stasis_head_mesh.height = 0.62
	_stasis_head_mesh.radial_segments = 10
	_skid_dust_mesh = QuadMesh.new()
	_skid_dust_mesh.size = Vector2(0.92, 0.92)
	if sh_ret != null:
		_kick_tip_mat = ShaderMaterial.new()
		_kick_tip_mat.shader = sh_ret
		_kick_tip_mat.set_shader_parameter("reticle_color", Vector3(1.0, 0.78, 0.28))
		_kick_tip_mat.set_shader_parameter("reticle_alpha", 0.88)
		_kick_tip_mat.set_shader_parameter("spin_speed", 2.4)
		_spell_ring_mat = ShaderMaterial.new()
		_spell_ring_mat.shader = sh_ret
		_spell_ring_mat.set_shader_parameter("reticle_color", Vector3(0.36, 0.86, 1.0))
		_spell_ring_mat.set_shader_parameter("reticle_alpha", 0.74)
		_spell_ring_mat.set_shader_parameter("spin_speed", -1.4)

	# Mid-Depth Drifting Subterranean Chasm Mist Plane
	var sh_cmist := load("res://shaders/diorama_3d_chasm_mist.gdshader") as Shader
	var m_cmist := ShaderMaterial.new()
	m_cmist.shader = sh_cmist
	if nlut_init != null:
		m_cmist.set_shader_parameter("noise_lut", nlut_init)
	_mats["chasm_mist"] = m_cmist

	# Depth-Faded, 3D Cauliflower-Relit Volumetric Smoke / Brimstone Gas / Steam / Corrosive Mist Miasma
	# Tuned quad sizes (~35% less Iris Xe overdraw!) + bold Gothic cauliflower billow_scale (0.22..0.27) + true sRGB Color() uniforms!
	_gas_collar_mesh = QuadMesh.new()
	_gas_collar_mesh.size = Vector2(2.35, 2.35)
	_gas_puff_mesh = QuadMesh.new()
	_gas_puff_mesh.size = Vector2(2.35, 2.05)
	_acid_fume_mesh = QuadMesh.new()
	_acid_fume_mesh.size = Vector2(1.55, 1.95)

	var sh_gas := load("res://shaders/diorama_3d_gas.gdshader") as Shader
	var smoke_vol_tex: Texture2D = _get_flipbook_tex("SMOKE_VOL")
	_gas_shader_mats.clear()

	# Mode 0: Velvety Dark Gunmetal-Charcoal Concealing Smoke Veil (unmistakably distinct from pearlescent Steam!)
	_register_gas_preset(sh_gas, smoke_vol_tex, "gas_smoke", {
		"gas_mode": 0.0,
		"core_color": Color(0.24, 0.27, 0.34),
		"rim_color": Color(0.09, 0.11, 0.15),
		"shadow_color": Color(0.03, 0.04, 0.06),
		"moonlight_color": Color(0.54, 0.64, 0.80),
		"density": 0.48,
		"puff_density": 0.78,
		"glow_boost": 0.0,
		"swirl_speed": 0.36,
		"soft_depth": 0.55,
		"puff_soft_depth": 0.70,
		"billow_scale": 0.24,
		"rise_speed": 0.18,
		"render_priority": 4,
		"puff_render_priority": 5,
	})

	# Mode 1: Heavy Brooding Sulfurous Ochre-Amber Explosive Brimstone Gas
	_register_gas_preset(sh_gas, smoke_vol_tex, "gas_explosive", {
		"gas_mode": 1.0,
		"core_color": Color(0.78, 0.54, 0.12),
		"rim_color": Color(0.32, 0.19, 0.04),
		"shadow_color": Color(0.10, 0.06, 0.02),
		"moonlight_color": Color(0.68, 0.58, 0.36),
		"density": 0.48,
		"puff_density": 0.66,
		"glow_boost": 0.52,
		"swirl_speed": 0.46,
		"soft_depth": 0.52,
		"puff_soft_depth": 0.66,
		"billow_scale": 0.26,
		"rise_speed": 0.10,
		"render_priority": 4,
		"puff_render_priority": 5,
	})

	# Mode 2: Buoyant Pearlescent Silver Cathedral Steam / Scalding Steam
	_register_gas_preset(sh_gas, smoke_vol_tex, "gas_steam", {
		"gas_mode": 2.0,
		"core_color": Color(0.84, 0.90, 0.96),
		"rim_color": Color(0.48, 0.58, 0.70),
		"shadow_color": Color(0.24, 0.30, 0.40),
		"moonlight_color": Color(0.84, 0.92, 1.0),
		"density": 0.38,
		"puff_density": 0.48,
		"glow_boost": 0.14,
		"swirl_speed": 0.72,
		"soft_depth": 0.60,
		"puff_soft_depth": 0.76,
		"billow_scale": 0.22,
		"rise_speed": 0.46,
		"render_priority": 4,
		"puff_render_priority": 5,
	})

	# Mode 3: Brooding Dark-Emerald / Venomous Chartreuse Corrosive Mist & Acid Fumes
	_register_gas_preset(sh_gas, smoke_vol_tex, "gas_corrosive", {
		"gas_mode": 3.0,
		"core_color": Color(0.34, 0.78, 0.14),
		"rim_color": Color(0.08, 0.28, 0.06),
		"shadow_color": Color(0.03, 0.09, 0.03),
		"moonlight_color": Color(0.46, 0.74, 0.36),
		"density": 0.46,
		"puff_density": 0.56,
		"glow_boost": 0.54,
		"swirl_speed": 0.60,
		"soft_depth": 0.52,
		"puff_soft_depth": 0.66,
		"billow_scale": 0.27,
		"rise_speed": 0.28,
		"render_priority": 4,
		"puff_render_priority": 5,
	})

	var m_wf_mist: ShaderMaterial = _build_gas_shader_mat(sh_gas, smoke_vol_tex, {
		"gas_mode": 2.0,
		"core_color": Color(0.82, 0.91, 0.97),
		"rim_color": Color(0.36, 0.50, 0.62),
		"shadow_color": Color(0.20, 0.28, 0.38),
		"moonlight_color": Color(0.80, 0.90, 1.0),
		"density": 0.24,
		"glow_boost": 0.04,
		"swirl_speed": 1.65,
		"soft_depth": 0.48,
		"billow_scale": 0.34,
		"rise_speed": 0.55,
		"billboard_tilt": 0.0,
		"render_priority": 5,
	})
	_mats["waterfall_mist"] = m_wf_mist
	_gas_shader_mats.append(m_wf_mist)

	# Preload & cache all Pillar #2 sculpted Gothic architectural & CC0 dressing meshes for MultiMesh GPU instancing!
	_init_arch_meshes()

func _build_gas_shader_mat(sh_gas: Shader, smoke_vol_tex: Texture2D, cfg: Dictionary) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = sh_gas
	mat.render_priority = int(cfg.get("render_priority", 4))
	if smoke_vol_tex != null:
		mat.set_shader_parameter("smoke_vol_tex", smoke_vol_tex)
	mat.set_shader_parameter("has_smoke_tex", 1.0 if smoke_vol_tex != null else 0.0)
	mat.set_shader_parameter("core_color", cfg.get("core_color", Color(0.24, 0.27, 0.34)))
	mat.set_shader_parameter("rim_color", cfg.get("rim_color", Color(0.09, 0.11, 0.15)))
	mat.set_shader_parameter("shadow_color", cfg.get("shadow_color", Color(0.03, 0.04, 0.06)))
	mat.set_shader_parameter("moonlight_color", cfg.get("moonlight_color", Color(0.54, 0.64, 0.80)))
	mat.set_shader_parameter("density", float(cfg.get("density", 0.56)))
	mat.set_shader_parameter("glow_boost", float(cfg.get("glow_boost", 0.0)))
	mat.set_shader_parameter("swirl_speed", float(cfg.get("swirl_speed", 0.55)))
	mat.set_shader_parameter("soft_depth", float(cfg.get("soft_depth", 0.65)))
	mat.set_shader_parameter("billow_scale", float(cfg.get("billow_scale", 0.24)))
	mat.set_shader_parameter("rise_speed", float(cfg.get("rise_speed", 0.24)))
	mat.set_shader_parameter("gas_mode", float(cfg.get("gas_mode", 0.0)))
	mat.set_shader_parameter("billboard_tilt", float(cfg.get("billboard_tilt", 0.0)))
	mat.set_shader_parameter("warm_light_pos", Vector3(0.0, -50.0, 0.0))
	mat.set_shader_parameter("warm_light_col", Color(1.32, 0.72, 0.24))
	mat.set_shader_parameter("warm_light_radius", 6.5)
	mat.set_shader_parameter("warm_light_energy", 0.0)
	mat.set_shader_parameter("part_pos_xz", Vector2(-9999.0, -9999.0))
	mat.set_shader_parameter("part_vel_xz", Vector2.ZERO)
	mat.set_shader_parameter("part_radius", 1.45)
	mat.set_shader_parameter("part_strength", 0.0)
	return mat

func _register_gas_preset(sh_gas: Shader, smoke_vol_tex: Texture2D, base_key: String, cfg: Dictionary) -> void:
	var g_cfg: Dictionary = cfg.duplicate()
	g_cfg["billboard_tilt"] = 0.0
	var m_ground: ShaderMaterial = _build_gas_shader_mat(sh_gas, smoke_vol_tex, g_cfg)
	_mats[base_key] = m_ground
	_gas_shader_mats.append(m_ground)

	var p_cfg: Dictionary = cfg.duplicate()
	p_cfg["billboard_tilt"] = 1.0
	p_cfg["density"] = float(cfg.get("puff_density", cfg.get("density", 0.56)))
	p_cfg["soft_depth"] = float(cfg.get("puff_soft_depth", cfg.get("soft_depth", 0.68)))
	p_cfg["render_priority"] = int(cfg.get("puff_render_priority", int(cfg.get("render_priority", 4)) + 1))
	var m_puff: ShaderMaterial = _build_gas_shader_mat(sh_gas, smoke_vol_tex, p_cfg)
	_mats["%s_puff" % base_key] = m_puff
	_gas_shader_mats.append(m_puff)

# ==============================================================================
# Toggle & Environment Switching (Zero Test Regressions!)
# ==============================================================================

func set_enabled(on: bool) -> void:
	active = on
	visible = on
	if cam3d != null:
		cam3d.current = on
	if _overlay_layer != null:
		_overlay_layer.visible = on
	if m != null:
		var wl := m.get_node_or_null("WorldLayer") as Node2D
		if wl != null:
			wl.visible = not on
		_configure_world_environment(on)
		if on:
			_mount_all_entities_3d()
			_portrait_bg_bound = false
			_portrait_bg_yaw_init = false
			_portrait_bg_yaw_vel = 0.0
			_portrait_bg_turn_active = false
			if not _pso_warmup_done:
				_spawn_pso_warmup_quads()
		else:
			if _portrait_bg_vp != null and is_instance_valid(_portrait_bg_vp):
				_portrait_bg_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
			_portrait_bg_bound = false
			_portrait_bg_yaw_init = false
			_portrait_bg_yaw_vel = 0.0
			_portrait_bg_turn_active = false
			if m.ui != null and m.ui.has_method("set_portrait_world_backdrop"):
				m.ui.set_portrait_world_backdrop(null, 0.0)
			_hide_all_apex_indicators()
			_unmount_all_entities_to_2d()
			if m.has_method("_update_fov_visibility"):
				m.call("_update_fov_visibility")

func set_atmosphere_preset(preset: String) -> void:
	if preset not in ATMOSPHERE_PRESETS:
		preset = "CINEMATIC"
	atmosphere_preset = preset
	if active:
		_configure_world_environment(true)

func cycle_atmosphere_preset() -> String:
	var idx: int = ATMOSPHERE_PRESETS.find(atmosphere_preset)
	var next_p: String = ATMOSPHERE_PRESETS[(idx + 1) % ATMOSPHERE_PRESETS.size()]
	set_atmosphere_preset(next_p)
	return next_p

func _configure_world_environment(use_3d: bool) -> void:
	if m == null:
		return
	var we := m.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we == null or we.environment == null:
		return
	var env: Environment = we.environment
	# Preserve Hard Invariant: AgX filmic-grade HDR tonemapper + HDR glow always active!
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	var vp: Viewport = get_viewport() if is_inside_tree() else null
	if use_3d:
		if _shared_sky == null or _shared_sky_mat == null:
			_shared_sky = Sky.new()
			_shared_sky.process_mode = Sky.PROCESS_MODE_QUALITY
			if ResourceLoader.exists("res://shaders/diorama_3d_ibl_sky.gdshader"):
				var sm_ibl := ShaderMaterial.new()
				sm_ibl.shader = load("res://shaders/diorama_3d_ibl_sky.gdshader") as Shader
				_shared_sky_mat = sm_ibl
			elif ResourceLoader.exists("res://art/env/cathedral_hdri_1k.hdr"):
				var pmat := PanoramaSkyMaterial.new()
				pmat.panorama = load("res://art/env/cathedral_hdri_1k.hdr") as Texture2D
				pmat.energy_multiplier = 0.44
				_shared_sky_mat = pmat
			else:
				_shared_sky_mat = ProceduralSkyMaterial.new()
			_shared_sky.sky_material = _shared_sky_mat
		var b_amb: Color = m.current_biome.get("ambient", Color(0.46, 0.50, 0.62)) if not m.current_biome.is_empty() else Color(0.46, 0.50, 0.62)
		var b_mist: Color = m.current_biome.get("mist", Color(0.36, 0.48, 0.68)) if not m.current_biome.is_empty() else Color(0.36, 0.48, 0.68)
		var b_glow: Color = m.current_abyss_glow if (m.get("current_abyss_glow") is Color) else (m.current_biome.get("abyss_glow_tint", Color(0.10, 0.36, 0.48)) if not m.current_biome.is_empty() else Color(0.10, 0.36, 0.48))
		var chap: int = int(m.current_biome.get("chapter", 0)) if not m.current_biome.is_empty() else 0
		if chap <= 0:
			chap = int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1

		if _shared_sky_mat is ShaderMaterial:
			var ibl := _shared_sky_mat as ShaderMaterial
			var kd_sky: Vector3 = key_light.global_basis.z.normalized() if (key_light != null and key_light.is_inside_tree()) else Vector3(0.45, 0.72, 0.52).normalized()
			var kc_sky: Color = key_light.light_color if key_light != null else Color(0.76, 0.86, 1.0)
			match chap:
				5, 6: # Obsidian Foundry: cool smoky steel-slate skylight overhead + blazing molten-amber lower hemisphere bounce!
					ibl.set_shader_parameter("sky_top_color", Color(0.08, 0.10, 0.14))
					ibl.set_shader_parameter("sky_horizon_color", Color(0.22, 0.26, 0.34))
					ibl.set_shader_parameter("ground_horizon_color", Color(0.72, 0.25, 0.06))
					ibl.set_shader_parameter("ground_bottom_color", Color(0.28, 0.07, 0.02))
					ibl.set_shader_parameter("key_dir", kd_sky)
					ibl.set_shader_parameter("key_color", kc_sky)
					ibl.set_shader_parameter("key_energy", 1.15)
					ibl.set_shader_parameter("bounce_color", Color(1.0, 0.42, 0.10))
					ibl.set_shader_parameter("bounce_energy", 1.45)
				2: # Ember Crypts: warm smoky skylight + molten ember under-bounce
					ibl.set_shader_parameter("sky_top_color", Color(0.11, 0.09, 0.12))
					ibl.set_shader_parameter("sky_horizon_color", Color(0.32, 0.22, 0.17))
					ibl.set_shader_parameter("ground_horizon_color", Color(0.58, 0.22, 0.08))
					ibl.set_shader_parameter("ground_bottom_color", Color(0.18, 0.06, 0.03))
					ibl.set_shader_parameter("key_dir", kd_sky)
					ibl.set_shader_parameter("key_color", kc_sky)
					ibl.set_shader_parameter("key_energy", 1.12)
					ibl.set_shader_parameter("bounce_color", Color(1.0, 0.48, 0.18))
					ibl.set_shader_parameter("bounce_energy", 1.15)
				3: # Flooded Cisterns: cool moonlit cyan overhead + abyssal teal bounce
					ibl.set_shader_parameter("sky_top_color", Color(0.06, 0.12, 0.19))
					ibl.set_shader_parameter("sky_horizon_color", Color(0.18, 0.30, 0.40))
					ibl.set_shader_parameter("ground_horizon_color", Color(0.10, 0.34, 0.42))
					ibl.set_shader_parameter("ground_bottom_color", Color(0.02, 0.09, 0.14))
					ibl.set_shader_parameter("key_dir", kd_sky)
					ibl.set_shader_parameter("key_color", kc_sky)
					ibl.set_shader_parameter("key_energy", 1.18)
					ibl.set_shader_parameter("bounce_color", Color(0.24, 0.72, 0.86))
					ibl.set_shader_parameter("bounce_energy", 0.95)
				4: # Mirror Catacombs: regal twilight indigo + arcane violet bounce
					ibl.set_shader_parameter("sky_top_color", Color(0.09, 0.08, 0.19))
					ibl.set_shader_parameter("sky_horizon_color", Color(0.24, 0.22, 0.42))
					ibl.set_shader_parameter("ground_horizon_color", Color(0.28, 0.18, 0.46))
					ibl.set_shader_parameter("ground_bottom_color", Color(0.07, 0.04, 0.14))
					ibl.set_shader_parameter("key_dir", kd_sky)
					ibl.set_shader_parameter("key_color", kc_sky)
					ibl.set_shader_parameter("key_energy", 1.15)
					ibl.set_shader_parameter("bounce_color", Color(0.62, 0.42, 1.0))
					ibl.set_shader_parameter("bounce_energy", 1.05)
				_: # Ch. I Sunken Undercroft / Abbey: cool cathedral moonlight + warm subterranean torch bounce
					ibl.set_shader_parameter("sky_top_color", Color(0.08, 0.11, 0.20))
					ibl.set_shader_parameter("sky_horizon_color", Color(0.22, 0.28, 0.40))
					ibl.set_shader_parameter("ground_horizon_color", Color(0.38, 0.24, 0.14))
					ibl.set_shader_parameter("ground_bottom_color", Color(0.06, 0.05, 0.08))
					ibl.set_shader_parameter("key_dir", kd_sky)
					ibl.set_shader_parameter("key_color", kc_sky)
					ibl.set_shader_parameter("key_energy", 1.20)
					ibl.set_shader_parameter("bounce_color", Color(0.94, 0.58, 0.28))
					ibl.set_shader_parameter("bounce_energy", 0.92)
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color(b_amb.r * 0.05, b_amb.g * 0.06, b_amb.b * 0.11)
		elif _shared_sky_mat is ProceduralSkyMaterial:
			var psm := _shared_sky_mat as ProceduralSkyMaterial
			psm.sky_top_color = Color(b_amb.r * 0.08, b_amb.g * 0.10, b_amb.b * 0.18)
			psm.sky_horizon_color = Color(b_amb.r * 0.16, b_amb.g * 0.18, b_amb.b * 0.28)
			psm.ground_horizon_color = Color(b_glow.r * 0.34, b_glow.g * 0.28, b_glow.b * 0.32)
			psm.ground_bottom_color = Color(0.012, 0.015, 0.028)
			env.background_mode = Environment.BG_SKY
		else:
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color(b_amb.r * 0.05, b_amb.g * 0.06, b_amb.b * 0.11)
		env.sky = _shared_sky
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

		# Diablo IV Chiaroscuro Cathedral Ambient — deep velvety indigo-slate shadows so torches & fire blaze dramatically!
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(clampf(b_amb.r * 0.54, 0.12, 0.38), clampf(b_amb.g * 0.58, 0.14, 0.42), clampf(b_amb.b * 0.78, 0.18, 0.56))
		env.ambient_light_energy = 0.18
		env.ambient_light_sky_contribution = 0.20

		# Layered Exponential + Subterranean Height Fog pooling richly in sunken tiers & chasms
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_light_color = Color(b_mist.r * 0.16, b_mist.g * 0.19, b_mist.b * 0.30)
		env.fog_density = 0.011 if atmosphere_preset != "CINEMATIC" else 0.006
		env.fog_height = 1.35 if chap >= 5 else -0.55
		env.fog_height_density = 0.26 if chap >= 5 else 0.36
		env.fog_sky_affect = 0.50

		# Forward+ Real-Time Half-Res SSAO (broad contact crevices preserved; sub-pixel detail tap disabled for overhead camera!)
		var use_ssao: bool = (atmosphere_preset != "PERFORMANCE")
		env.ssao_enabled = use_ssao
		env.ssao_radius = 1.20
		env.ssao_intensity = 2.05
		env.ssao_power = 1.55
		env.ssao_detail = 0.0
		env.ssao_light_affect = 0.24

		# Forward+ Volumetric Fog (Ch. V-VI smoky ember-lit anisotropy=0.76; Abbey cool cathedral air!)
		var use_vfog: bool = (atmosphere_preset == "CINEMATIC")
		env.volumetric_fog_enabled = use_vfog
		env.volumetric_fog_density = 0.018 if chap >= 5 else (0.016 if chap in [2, 3] else 0.014)
		if chap >= 5:
			env.volumetric_fog_albedo = Color(0.56, 0.44, 0.36)
			env.volumetric_fog_emission = Color(0.24, 0.09, 0.02)
			env.volumetric_fog_emission_energy = 0.11
			env.volumetric_fog_anisotropy = 0.76
		else:
			env.volumetric_fog_albedo = Color(
				clampf(b_mist.r * 0.52 + 0.14, 0.22, 0.78),
				clampf(b_mist.g * 0.52 + 0.14, 0.22, 0.78),
				clampf(b_mist.b * 0.60 + 0.18, 0.26, 0.86)
			)
			env.volumetric_fog_emission = Color(b_glow.r * 0.04, b_glow.g * 0.04, b_glow.b * 0.06)
			env.volumetric_fog_emission_energy = 0.08
			env.volumetric_fog_anisotropy = 0.68
		env.volumetric_fog_length = 42.0
		env.volumetric_fog_temporal_reprojection_enabled = true
		env.volumetric_fog_temporal_reprojection_amount = 0.90

		# Modern AgX Filmic Exposure + Multi-Octave Cinema Bloom + Runtime 16^3 Chapter Filmic Color-Grade LUT (0.0ms extra!)
		env.tonemap_exposure = 1.18
		env.glow_normalized = true
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
		env.set_glow_level(0, 0.0)
		env.set_glow_level(1, 0.28)
		env.set_glow_level(2, 0.72)
		env.set_glow_level(3, 0.88)
		env.set_glow_level(4, 0.78)
		env.set_glow_level(5, 0.44)
		env.set_glow_level(6, 0.16)
		env.glow_intensity = 0.56
		env.glow_strength = 0.80
		env.glow_bloom = 0.20
		env.glow_hdr_threshold = 0.94
		env.glow_hdr_luminance_cap = 6.0

		var chap_lut: Texture3D = _get_chapter_lut(chap)
		env.adjustment_enabled = true
		env.adjustment_brightness = 1.02
		env.adjustment_contrast = 1.04 if chap_lut != null else 1.08
		env.adjustment_saturation = 1.03 if chap_lut != null else 1.04
		env.adjustment_color_correction = chap_lut

		# Native 100% 1280x720 + Crisp FXAA (measured -2.1ms FASTER than FSR 0.92 on Iris Xe + sharper fine iron/armor!)
		if vp != null:
			vp.positional_shadow_atlas_size = 0
			vp.mesh_lod_threshold = 3.5
			if atmosphere_preset == "CINEMATIC":
				vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				vp.scaling_3d_scale = 1.0
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			elif atmosphere_preset == "CRISP":
				vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				vp.scaling_3d_scale = 1.0
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			else:
				vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				vp.scaling_3d_scale = 1.0
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	else:
		env.background_mode = Environment.BG_CANVAS
		env.sky = null
		env.adjustment_color_correction = null
		env.fog_enabled = false
		env.ssao_enabled = false
		env.volumetric_fog_enabled = false
		env.tonemap_exposure = 1.04
		if vp != null:
			vp.mesh_lod_threshold = 1.0
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 1.0
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED

# ==============================================================================
# Floor Rebuild & Biome Application
# ==============================================================================

func rebuild_for_current_floor() -> void:
	if m == null:
		return
	_hero_oil_level = 0.0
	_hero_gas_level = 0.0
	_hero_soot_level = 0.0
	_hero_floor_soot = 0.0
	_hero_floor_grime = 0.0
	_portrait_bg_yaw_init = false
	_portrait_bg_yaw_vel = 0.0
	_portrait_bg_turn_active = false
	_portrait_bg_fast = false
	_portrait_rear_glance_cd = 0.0
	_portrait_affordance_cd = 0.0
	_chem_stepped_this_call = false
	_portrait_prev_vy = 0.0
	_portrait_land_impulse = 0.0
	_bellows_pulse = 0.0
	_cam_overlook_blend = 0.0
	_cam_overlook_dist = 0.0
	_cam_overlook_pitch = 0.0
	_cam_overlook_look_z = 0.0
	_intro_focus_y_init = false
	_overstoke_fx_timer = 0.0
	_foundry_emergency_surge = false
	_bellows_phase_accum = 0.0
	_last_pan_reveal = -1.0
	_last_surface_hash = -1
	_last_surface_quick_sig = -1
	_surface_hash_accum = 1.0
	_surf_hash_water = -1
	_surf_hash_oil = -1
	_surf_hash_slick = -1
	_surf_hash_ice = -1
	_surf_hash_acid = -1
	_surf_hash_fire = -1
	_surf_hash_gas = -1
	_surf_hash_liquid_tex = -1
	_surf_hash_extra_tex = -1
	_dirty_arch_tiles.clear()
	_carpet_burn_dirty = false
	_hero_env_scan_accum = 1.0
	_hero_prev_gp = Vector2i(-999, -999)
	_portrait_scan_accum = 1.0
	_oil_cask_merged_mat = null
	_static_fov_vis_dirty = true
	_mote_plume_anchors_dirty = true
	_mote_cascade_impacts.clear()
	for st_o in _omni_pool_state:
		st_o["inited"] = false
		st_o["active"] = false
		st_o["cur_e"] = 0.0
		st_o["tgt_e"] = 0.0
	_unmount_all_entities_to_2d()
	_clear_level_nodes()
	_init_fov_texture(maxi(1, m.map_w), maxi(1, m.map_h))
	var map_sz_3d := Vector2(float(m.map_w) * TILE_3D, float(m.map_h) * TILE_3D)
	for sm in _fov_shader_mats:
		sm.set_shader_parameter("fov_tex", _fov_tex)
		sm.set_shader_parameter("map_size_3d", map_sz_3d)
	for lm in _liquid_shader_mats:
		lm.set_shader_parameter("liquid_tex", _liquid_tex)
		lm.set_shader_parameter("liquid_extra_tex", _liquid_extra_tex)
	var m_carp_init: ShaderMaterial = _mats.get("carpet_royal") as ShaderMaterial
	if m_carp_init != null and _carpet_burn_tex != null:
		m_carp_init.set_shader_parameter("carpet_burn_tex", _carpet_burn_tex)
	if _ns_mat_a != null:
		_ns_mat_a.set_shader_parameter("liquid_tex", _liquid_tex)
		_ns_mat_a.set_shader_parameter("map_size_3d", map_sz_3d)
	if _ns_mat_b != null:
		_ns_mat_b.set_shader_parameter("liquid_tex", _liquid_tex)
		_ns_mat_b.set_shader_parameter("map_size_3d", map_sz_3d)
	_ns_reset_frames = 2
	_ns_origin_inited = false
	_ns_pending_impulses.clear()
	_ns_prev_actor_pos.clear()
	if _mats.has("water"):
		(_mats["water"] as ShaderMaterial).set_shader_parameter("electrified", 0.0)

	apply_biome(m.current_biome)
	_level_data = Builder.build_dungeon(m, level_root, _mats, true, clutter_root)
	_apply_4tone_godray_materials()
	_rebuild_cascade_impact_anchors()
	_sync_cascade_mist_warm_glow()
	# Apply unified bottom-up damp stone/soot grime grounding + Layer 2 / macro-only shadow hygiene to small CC0 room dressing!
	for dr_i in _level_data.get("dress_nodes", []):
		var dn: Variant = dr_i.get("node")
		if is_instance_valid(dn):
			var dn3 := dn as Node3D
			_apply_grounded_pbr_to_tree(dn3, Color.WHITE, 0.56, true, dn3.position.y, null)
			_disable_shadows_recursive(dn3)
			_set_visual_layers_recursive(dn3, 2)
	if m.destruct != null:
		m.destruct.register_3d_clutter(_level_data.get("dress_nodes", []))
	_build_chandeliers_3d()
	if m.obstacles_sys != null and obstacles_root != null:
		m.obstacles_sys.rebuild_3d_visuals(obstacles_root)
	_last_surface_sig = ""
	_last_surface_hash = -1
	_last_wf_sig = ""

	# Snap camera immediately to Hero home so there is zero frame-1 whip!
	var home_2d: Vector2 = m._get_hero_camera_home()
	var hx: float = home_2d.x * SCALE_2D_TO_3D
	var hz: float = home_2d.y * SCALE_2D_TO_3D
	var hy: float = sample_height_3d(m.player_ent.get("wpos", home_2d))
	_cam_focus_3d = Vector3(hx, hy, hz)
	_cam_dist = _zoom_to_cam_dist(m.cam.zoom.x if m.cam != null else 1.45)

	if active:
		_configure_world_environment(true)
		_mount_all_entities_3d()
		sync_fov_texture()
		sync_carpet_burn_texture()
		_suppress_gas_birth_puffs = true
		_sync_surfaces_3d()
		_suppress_gas_birth_puffs = false
		_sync_waterfalls_3d()
		_update_camera_3d(1.0)
		if not _pso_warmup_done:
			_spawn_pso_warmup_quads()

func mark_arch_tile_dirty(p: Vector2i) -> void:
	_dirty_arch_tiles[p] = true

func mark_carpet_burn_dirty() -> void:
	_carpet_burn_dirty = true
	# Mirror permanently burned carpet tiles into the CPU R8 mask immediately (O(burned_carpets) ~1us, 0 GPU upload!)
	# while coalescing the Vulkan _carpet_burn_tex.update() upload to once per frame in step()!
	if m != null and _carpet_burn_img != null and m.get("burned_carpets") is Dictionary:
		for bc in m.burned_carpets.keys():
			if bc is Vector2i:
				var gp_c: Vector2i = bc
				if gp_c.x >= 0 and gp_c.y >= 0 and gp_c.x < _fov_w and gp_c.y < _fov_h:
					_carpet_burn_img.set_pixel(gp_c.x, gp_c.y, Color(1.0, 0.0, 0.0, 1.0))

func flush_dirty_arch_chunks() -> void:
	if _dirty_arch_tiles.is_empty():
		return
	var tiles: Array[Vector2i] = []
	for k in _dirty_arch_tiles.keys():
		if k is Vector2i:
			tiles.append(k as Vector2i)
	_dirty_arch_tiles.clear()
	if not tiles.is_empty():
		rebuild_static_architecture_3d(tiles)

func _spawn_pso_warmup_quads() -> void:
	## One-shot 2-frame sub-pixel micro-cluster on Layer 2 in front of cam3d so Vulkan Forward+ compiles
	## all combat VFX & wall-wear PSOs during floor load instead of stalling 438..500 ms on first explosion!
	if _pso_warmup_done or not active or cam3d == null or not is_instance_valid(cam3d):
		return
	if DisplayServer.get_name() == "headless":
		_pso_warmup_done = true
		return
	_pso_warmup_done = true
	_pso_warmup_frames = 3
	if _pso_warmup_root != null and is_instance_valid(_pso_warmup_root):
		if _pso_warmup_root.get_parent() != null:
			_pso_warmup_root.get_parent().remove_child(_pso_warmup_root)
		_pso_warmup_root.queue_free()
	var wroot := Node3D.new()
	wroot.name = "PsoWarmupCluster3D"
	# Centered dead-ahead inside frustum at sub-pixel scale (0.002m @ 3.5m = <0.4px, Layer 2 excluded from portrait backdrop!)
	wroot.position = Vector3(0.0, 0.0, -3.5)
	wroot.scale = Vector3(0.002, 0.002, 0.002)
	cam3d.add_child(wroot)
	_pso_warmup_root = wroot

	var uq: QuadMesh = _vfx_unit_quad if _vfx_unit_quad != null else QuadMesh.new()
	var fluid_t: Texture2D = _get_flipbook_tex("FIRE_FLUID")
	var blast_t: Texture2D = _get_flipbook_tex("BLAST_SMOKE")
	var exp_t: Texture2D = _get_flipbook_tex("EXPLOSION")

	var add_warm_mi := func(mesh_w: Mesh, mat_w: Material) -> void:
		if mesh_w == null or mat_w == null:
			return
		var mi := MeshInstance3D.new()
		mi.mesh = mesh_w
		mi.material_override = mat_w
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 2
		mi.extra_cull_margin = 16.0
		wroot.add_child(mi)

	# 1. Explosion ignition core sphere
	if _explosion_core_shader != null and _explosion_core_mesh != null:
		var cm := ShaderMaterial.new()
		cm.shader = _explosion_core_shader
		cm.set_shader_parameter("progress", 0.5)
		add_warm_mi.call(_explosion_core_mesh, cm)

	# 2. Pyroclastic plasma fireball sphere
	if _fireball_shader != null and _fireball_mesh != null:
		var fm := ShaderMaterial.new()
		fm.shader = _fireball_shader
		if fluid_t != null:
			fm.set_shader_parameter("fluid_tex", fluid_t)
		fm.set_shader_parameter("progress", 0.5)
		add_warm_mi.call(_fireball_mesh, fm)

	# 3. Mantaflow blast smoke / shock-dust / wisp shader
	if _blast_smoke_shader != null:
		var bm := ShaderMaterial.new()
		bm.shader = _blast_smoke_shader
		if blast_t != null:
			bm.set_shader_parameter("smoke_sheet", blast_t)
		if fluid_t != null:
			bm.set_shader_parameter("fluid_tex", fluid_t)
		bm.set_shader_parameter("progress", 0.5)
		add_warm_mi.call(uq, bm)

	# 4. Shockwave ring shader
	if _shockwave_shader != null:
		var swm := ShaderMaterial.new()
		swm.shader = _shockwave_shader
		swm.set_shader_parameter("progress", 0.5)
		add_warm_mi.call(uq, swm)

	# 5. Heat-haze / thermal blast mirage shader
	if _heat_haze_shader != null:
		var hm := ShaderMaterial.new()
		hm.shader = _heat_haze_shader
		hm.set_shader_parameter("progress", 0.5)
		hm.set_shader_parameter("radial_ring_mode", 1.0)
		add_warm_mi.call(uq, hm)

	# 6. Scorch crater decal shader
	if _scorch_decal_shader != null and _scorch_quad_mesh != null:
		var scm := ShaderMaterial.new()
		scm.shader = _scorch_decal_shader
		scm.set_shader_parameter("heat", 0.5)
		add_warm_mi.call(_scorch_quad_mesh, scm)

	# 7. Combat flipbook shader (EXPLOSION / FIRE_LOOP / IMPACT)
	if _flipbook_shader != null:
		var flm := ShaderMaterial.new()
		flm.shader = _flipbook_shader
		if exp_t != null:
			flm.set_shader_parameter("flipbook_tex", exp_t)
		flm.set_shader_parameter("progress", 0.5)
		add_warm_mi.call(uq, flm)

	# 8. Procedural wall-wear fracture / acid / heat overlay shader (eliminates 107..123 ms first-wall-hit hitch!)
	if _wall_wear_shader != null and _wall_wear_mesh != null:
		var wwm := ShaderMaterial.new()
		wwm.shader = _wall_wear_shader
		wwm.set_shader_parameter("damage_frac", 0.5)
		add_warm_mi.call(_wall_wear_mesh, wwm)

	# 9. Melee slash ribbon & elemental fire / fire_bed shaders
	if _slash_shader != null and _slash_ribbon_mesh != null:
		var slm := ShaderMaterial.new()
		slm.shader = _slash_shader
		slm.set_shader_parameter("progress", 0.5)
		add_warm_mi.call(_slash_ribbon_mesh, slm)
	for mk_w in ["fire", "fire_bed", "fire_smoke"]:
		if _mats.has(mk_w):
			add_warm_mi.call(uq, _mats[mk_w] as Material)

	# 10. MultiMesh instanced VFX shader permutations (USE_MULTIMESH + COLOR_USED)
	for mmi_ref in [_vfx_sparks_mmi, _vfx_embers_mmi, _vfx_debris_stone_mmi, _vfx_debris_wood_mmi]:
		if mmi_ref != null and mmi_ref.multimesh != null and mmi_ref.multimesh.mesh != null and mmi_ref.material_override != null:
			var wmm := MultiMesh.new()
			wmm.transform_format = MultiMesh.TRANSFORM_3D
			wmm.use_colors = true
			wmm.mesh = mmi_ref.multimesh.mesh
			wmm.instance_count = 1
			wmm.visible_instance_count = 1
			wmm.set_instance_transform(0, Transform3D.IDENTITY)
			wmm.set_instance_color(0, Color.WHITE)
			var wmmi := MultiMeshInstance3D.new()
			wmmi.multimesh = wmm
			wmmi.material_override = mmi_ref.material_override
			wmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wmmi.layers = 2
			wmmi.extra_cull_margin = 16.0
			wroot.add_child(wmmi)

func _step_pso_warmup() -> void:
	if _pso_warmup_root == null:
		return
	if not is_instance_valid(_pso_warmup_root):
		_pso_warmup_root = null
		return
	_pso_warmup_frames -= 1
	if _pso_warmup_frames <= 0:
		if _pso_warmup_root.get_parent() != null:
			_pso_warmup_root.get_parent().remove_child(_pso_warmup_root)
		_pso_warmup_root.queue_free()
		_pso_warmup_root = null

func _has_builder_chunk_rebuild() -> bool:
	if _builder_has_chunk_rebuild == -1:
		_builder_has_chunk_rebuild = 0
		var b_script: Script = Builder as Script
		if b_script != null:
			for sm_info in b_script.get_script_method_list():
				if str(sm_info.get("name", "")) == "rebuild_arch_chunks_for_tiles":
					_builder_has_chunk_rebuild = 1
					break
	return _builder_has_chunk_rebuild == 1

func rebuild_static_architecture_3d(dirty_tiles: Array = []) -> void:
	## Fast incremental 16x16 chunk masonry rebuild when ANY solid wall / portcullis / rim wall is breached!
	## Preserves actors, props, clutter furniture, burning bookshelves, chandeliers, surfaces, VFX & camera!
	if m == null or level_root == null:
		return
	var use_chunked: bool = _has_builder_chunk_rebuild()
	if dirty_tiles.is_empty():
		_dirty_arch_tiles.clear()
	if use_chunked:
		var b_script: Script = Builder as Script
		b_script.call("rebuild_arch_chunks_for_tiles", m, level_root, _mats, _level_data, dirty_tiles)
		if dirty_tiles.is_empty():
			_apply_4tone_godray_materials()
	else:
		var saved_dress: Array = _level_data.get("dress_nodes", [])
		for ch in level_root.get_children():
			level_root.remove_child(ch)
			ch.queue_free()
		_level_data = Builder.build_dungeon(m, level_root, _mats, false, null)
		_level_data["dress_nodes"] = saved_dress
		_apply_4tone_godray_materials()
	_static_fov_vis_dirty = true
	sync_fov_texture()
	sync_carpet_burn_texture()
	_sync_dynamic_architecture_3d(0.0)
	# If any liquid/fire sits directly beside a breached wall, refresh its wall-hugging liquid density apron cleanly!
	if not m.surfaces.is_empty():
		var near_surf: bool = dirty_tiles.is_empty()
		if not near_surf:
			for dt_v in dirty_tiles:
				if not (dt_v is Vector2i):
					continue
				var dt_p: Vector2i = dt_v as Vector2i
				for nb_s in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if m.surfaces.has(dt_p + nb_s):
						near_surf = true
						break
				if near_surf:
					break
		if near_surf:
			_last_surface_hash = -1
			_surf_hash_liquid_tex = -1
			_surf_hash_extra_tex = -1
			_surf_hash_water = -1
			_surf_hash_oil = -1
			_surf_hash_slick = -1
			_surf_hash_ice = -1
			_surf_hash_acid = -1
			_surf_hash_fire = -1

func sync_wall_wear_3d(p: Vector2i, ws: Dictionary) -> void:
	if wall_wear_root == null or m == null or not m.walls.has(p):
		clear_wall_wear_3d(p)
		return
	var hp_now: int = int(ws.get("hp", 1))
	var max_h: int = maxi(1, int(ws.get("max_hp", 1)))
	var dmg_frac: float = clampf(1.0 - float(hp_now) / float(max_h), 0.0, 1.0)
	var is_acid: bool = bool(ws.get("acid_softened", false))
	var heat: int = int(ws.get("heat", 0))
	if dmg_frac <= 0.01 and not is_acid and heat <= 0:
		clear_wall_wear_3d(p)
		return
	if _wall_wear_mesh == null:
		_wall_wear_mesh = BoxMesh.new()
		_wall_wear_mesh.size = Vector3(TILE_3D + 0.05, 3.24, TILE_3D + 0.05)
	if _wall_wear_shader == null and ResourceLoader.exists("res://shaders/diorama_3d_wall_wear.gdshader"):
		_wall_wear_shader = load("res://shaders/diorama_3d_wall_wear.gdshader") as Shader
	var mi: MeshInstance3D = _wall_wear_nodes.get(p) as MeshInstance3D
	if mi == null or not is_instance_valid(mi):
		mi = MeshInstance3D.new()
		mi.mesh = _wall_wear_mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var max_adj_e: int = 1
		for nd in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			var np: Vector2i = p + nd
			if np.x >= 0 and np.y >= 0 and np.x < m.map_w and np.y < m.map_h and not m.walls.has(np):
				max_adj_e = maxi(max_adj_e, int(m.elevation.get(np, 1)))
		var by: float = Builder.elev_to_y(max_adj_e)
		mi.position = Vector3((float(p.x) + 0.5) * TILE_3D, by + 1.62, (float(p.y) + 0.5) * TILE_3D)
		if _wall_wear_shader != null:
			var sm := ShaderMaterial.new()
			sm.shader = _wall_wear_shader
			mi.material_override = sm
		else:
			var wm := StandardMaterial3D.new()
			wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			wm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			mi.material_override = wm
		wall_wear_root.add_child(mi)
		_wall_wear_nodes[p] = mi
	var wmode: int = 1 if is_acid else (2 if heat > 0 else 0)
	var wcol: Color = Color(0.56, 0.98, 0.20) if is_acid else (Color(1.0, 0.54, 0.16) if heat > 0 else Color(0.88, 0.72, 0.44))
	if mi.material_override is ShaderMaterial:
		var sm2 := mi.material_override as ShaderMaterial
		sm2.set_shader_parameter("wear_color", wcol)
		sm2.set_shader_parameter("damage_frac", maxf(dmg_frac, 0.35 if (is_acid or heat > 0) else dmg_frac))
		sm2.set_shader_parameter("wear_mode", wmode)
	elif mi.material_override is StandardMaterial3D:
		var mat := mi.material_override as StandardMaterial3D
		mat.albedo_color = Color(wcol.r, wcol.g, wcol.b, clampf(0.10 + dmg_frac * 0.24, 0.10, 0.32))
	mi.visible = m.intro_pan_active or m.is_tile_known(p)
	_static_fov_vis_dirty = true

func clear_wall_wear_3d(p: Vector2i) -> void:
	if _wall_wear_nodes.has(p):
		var wn: Variant = _wall_wear_nodes[p]
		if is_instance_valid(wn):
			(wn as Node).queue_free()
		_wall_wear_nodes.erase(p)
		_static_fov_vis_dirty = true

func _clear_level_nodes() -> void:
	for parent_n in [level_root, clutter_root, chandeliers_root, obstacles_root, wall_wear_root, surfaces_root, vfx_root, apex_fx_root]:
		if parent_n != null:
			for ch in parent_n.get_children():
				ch.queue_free()
	_apex_ring_pool.clear()
	_apex_tether_pool.clear()
	_apex_line_pool.clear()
	_wall_wear_nodes.clear()
	for ch_d in _chandelier_3d:
		var rn: Variant = ch_d.get("root")
		if is_instance_valid(rn):
			(rn as Node).queue_free()
	_chandelier_3d.clear()
	for pid in _proj_3d.keys():
		var pn: Variant = _proj_3d[pid]
		if is_instance_valid(pn):
			(pn as Node).queue_free()
	_proj_3d.clear()
	_surface_meshes.clear()
	_fire_cluster_nodes.clear()
	_gas_cloud_nodes.clear()
	_gas_cloud_kinds.clear()
	_acid_fume_nodes.clear()
	_gas_warm_inited = false
	_gas_part_strength = 0.0
	_gas_part_vel_xz = Vector2.ZERO
	_gas_warm_energy = 0.0
	_waterfall_3d_nodes.clear()
	_popups_3d.clear()
	_flash_lights.clear()
	for k_sa in _stasis_arrows_3d.keys():
		var sa_d: Dictionary = _stasis_arrows_3d[k_sa]
		var sa_r: Variant = sa_d.get("root")
		if is_instance_valid(sa_r):
			(sa_r as Node).queue_free()
	_stasis_arrows_3d.clear()
	_danger_ring_nodes.clear()
	_active_sparks.clear()
	_active_fire_embers.clear()
	_active_scorch_decals.clear()
	_active_napalm_globs.clear()
	_fire_cluster_sigs.clear()
	_fire_haze_nodes.clear()
	_active_debris.clear()
	_active_skid_dust.clear()
	if _vfx_sparks_mmi != null and _vfx_sparks_mmi.multimesh != null:
		_vfx_sparks_mmi.multimesh.visible_instance_count = 0
	if _vfx_embers_mmi != null and _vfx_embers_mmi.multimesh != null:
		_vfx_embers_mmi.multimesh.visible_instance_count = 0
	if _vfx_debris_stone_mmi != null and _vfx_debris_stone_mmi.multimesh != null:
		_vfx_debris_stone_mmi.multimesh.visible_instance_count = 0
	if _vfx_debris_wood_mmi != null and _vfx_debris_wood_mmi.multimesh != null:
		_vfx_debris_wood_mmi.multimesh.visible_instance_count = 0
	_dirty_arch_tiles.clear()
	_carpet_burn_dirty = false
	_surf_hash_water = -1
	_surf_hash_oil = -1
	_surf_hash_slick = -1
	_surf_hash_ice = -1
	_surf_hash_acid = -1
	_surf_hash_fire = -1
	_surf_hash_gas = -1
	_surf_hash_liquid_tex = -1
	_surf_hash_extra_tex = -1
	_cam_punch_3d = Vector3.ZERO
	_enemy_hp_trails.clear()
	_foundry_furnace_positions.clear()
	_foundry_cascade_positions.clear()
	_foundry_chasm_anchor_positions.clear()
	_active_foundry_fx.clear()
	_brute_charge_lanes.clear()
	_overstoke_fx_timer = 0.0
	_foundry_emergency_surge = false
	_bellows_phase_accum = 0.0
	_level_data.clear()

func _apply_4tone_godray_materials() -> void:
	if m == null:
		return
	var chap_g: int = int(m.current_biome.get("chapter", 0)) if not m.current_biome.is_empty() else 0
	if chap_g <= 0:
		chap_g = int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1
	if chap_g < 5:
		return
	var cl_col_map: Dictionary = {}
	for cl_item in m.clerestory_nodes:
		if cl_item.has("pos"):
			cl_col_map[cl_item["pos"] as Vector2i] = cl_item.get("color", Color(1.0, 0.72, 0.42, 0.25)) as Color
	var hot_pts: Array[Vector2i] = []
	for bf_g in _level_data.get("blast_furnaces", []):
		if bf_g.has("pos"):
			hot_pts.append(bf_g["pos"] as Vector2i)
	for cb_g in _level_data.get("casting_beds", []):
		if cb_g.has("pos"):
			hot_pts.append(cb_g["pos"] as Vector2i)
	for gr_i in _level_data.get("godray_nodes", []):
		var gn: Variant = gr_i.get("node")
		if not is_instance_valid(gn) or not (gn is MeshInstance3D):
			continue
		var gp: Vector2i = gr_i.get("pos", Vector2i(-1, -1))
		var rcol: Color = cl_col_map.get(gp, Color(1.0, 0.72, 0.42, 0.25)) as Color
		var ev_g: int = int(m.elevation.get(gp, 1))
		var chosen: Material = _mats.get("godray") as Material
		if rcol.b >= rcol.r + 0.08 and rcol.g >= 0.72 and _mats.has("godray_cool"):
			chosen = _mats["godray_cool"] as Material
		elif ((rcol.b > rcol.r + 0.02) or (ev_g >= 4 and rcol.r < 0.98)) and _mats.has("godray_slate"):
			chosen = _mats["godray_slate"] as Material
		else:
			var is_crimson: bool = (rcol.r >= 0.88 and rcol.g <= 0.62)
			if not is_crimson:
				var near_exit: bool = (m.stairs_pos.x >= 0 and (absi(gp.x - m.stairs_pos.x) + absi(gp.y - m.stairs_pos.y)) <= 6)
				if not near_exit:
					for hp_g in hot_pts:
						if absi(gp.x - hp_g.x) + absi(gp.y - hp_g.y) <= 5:
							is_crimson = true
							break
			if is_crimson and _mats.has("godray_crimson"):
				chosen = _mats["godray_crimson"] as Material
		if chosen != null:
			(gn as MeshInstance3D).material_override = chosen

func apply_biome(biome: Dictionary) -> void:
	var st_c: Color = biome.get("stone_tint", Color(0.94, 0.96, 1.04))
	var ms_c: Color = biome.get("moss_tint", Color(0.18, 0.36, 0.24))
	var ms_a: float = float(biome.get("moss_amount", 0.36))
	var wet_s: float = float(biome.get("wet_sheen", 0.16))
	var ab_mist: Color = biome.get("mist", Color(0.14, 0.28, 0.42))
	var ab_glow: Color = m.current_abyss_glow if (m != null and m.get("current_abyss_glow") is Color) else biome.get("abyss_glow_tint", Color(0.10, 0.40, 0.52))
	var cl_c: Color = biome.get("clerestory_tint", Color(0.84, 0.90, 1.0, 0.26))
	var mote_c: Color = biome.get("mote_color", Color(0.95, 0.85, 0.65, 0.55))

	var chap: int = int(biome.get("chapter", 0))
	if chap <= 0 and m != null:
		chap = int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1
	elif chap <= 0:
		chap = 1
	var f_mode: float = 1.0 if chap >= 5 else 0.0

	var m_carp: ShaderMaterial = _mats.get("carpet_royal") as ShaderMaterial
	var m_oak: ShaderMaterial = _mats.get("wood_oak") as ShaderMaterial
	var m_wcap_b: ShaderMaterial = _mats.get("wall_cap") as ShaderMaterial
	if m_carp != null:
		m_carp.set_shader_parameter("biome_tint", Vector3(lerpf(1.0, st_c.r, 0.35), lerpf(1.0, st_c.g, 0.35), lerpf(1.0, st_c.b, 0.35)))
	for fk_b in ["fractured_floor", "fractured_floor_high"]:
		var m_fr: ShaderMaterial = _mats.get(fk_b) as ShaderMaterial
		if m_fr != null:
			m_fr.set_shader_parameter("biome_tint", Vector3(st_c.r, st_c.g, st_c.b))
	for sm in _world_shader_mats:
		sm.set_shader_parameter("foundry_mode", f_mode)
		if f_mode < 0.5:
			sm.set_shader_parameter("bellows_pulse", 0.0)
		if sm == m_carp:
			sm.set_shader_parameter("moss_tint", Vector3(ms_c.r, ms_c.g, ms_c.b))
			sm.set_shader_parameter("moss_amount", 0.0)
			sm.set_shader_parameter("wet_sheen", 0.0)
		elif sm == m_wcap_b:
			sm.set_shader_parameter("biome_tint", Vector3(st_c.r * 0.72, st_c.g * 0.74, st_c.b * 0.80))
			sm.set_shader_parameter("moss_tint", Vector3(ms_c.r, ms_c.g, ms_c.b))
			sm.set_shader_parameter("moss_amount", 0.0)
			sm.set_shader_parameter("wet_sheen", 0.0)
		elif sm == m_oak:
			sm.set_shader_parameter("biome_tint", Vector3(st_c.r, st_c.g, st_c.b))
			sm.set_shader_parameter("moss_tint", Vector3(ms_c.r, ms_c.g, ms_c.b))
			sm.set_shader_parameter("moss_amount", ms_a * 0.25)
			sm.set_shader_parameter("wet_sheen", wet_s * 0.35)
		else:
			sm.set_shader_parameter("biome_tint", Vector3(st_c.r, st_c.g, st_c.b))
			sm.set_shader_parameter("moss_tint", Vector3(ms_c.r, ms_c.g, ms_c.b))
			sm.set_shader_parameter("moss_amount", ms_a)
			sm.set_shader_parameter("wet_sheen", wet_s)

	if _mats.has("abyss"):
		var am: ShaderMaterial = _mats["abyss"]
		am.set_shader_parameter("abyss_mist", Vector3(ab_mist.r * 0.48, ab_mist.g * 0.48, ab_mist.b * 0.58))
		am.set_shader_parameter("abyss_glow", Vector3(ab_glow.r * 1.25, ab_glow.g * 1.25, ab_glow.b * 1.25))
		am.set_shader_parameter("foundry_mode", f_mode)

	if _mats.has("chasm_mist"):
		var cm: ShaderMaterial = _mats["chasm_mist"]
		cm.set_shader_parameter("mist_color", Vector3(ab_mist.r * 0.34, ab_mist.g * 0.36, ab_mist.b * 0.48))
		cm.set_shader_parameter("mist_glow", Vector3(ab_glow.r * 0.85, ab_glow.g * 0.85, ab_glow.b * 0.90))
		cm.set_shader_parameter("foundry_mode", f_mode)

	if _mats.has("godray"):
		var gm: ShaderMaterial = _mats["godray"]
		if chap >= 5:
			gm.set_shader_parameter("ray_color", Color(1.0, 0.72, 0.42, 0.16))
		else:
			gm.set_shader_parameter("ray_color", Color(cl_c.r, cl_c.g, cl_c.b, clampf(cl_c.a * 0.62, 0.10, 0.18)))
	if _mats.has("godray_cool"):
		var gmc: ShaderMaterial = _mats["godray_cool"]
		gmc.set_shader_parameter("ray_color", Color(0.62, 0.88, 1.0, 0.16))
	if _mats.has("godray_crimson"):
		var gmcr: ShaderMaterial = _mats["godray_crimson"]
		gmcr.set_shader_parameter("ray_color", Color(1.0, 0.44, 0.34, 0.16))
	if _mats.has("godray_slate"):
		var gmsl: ShaderMaterial = _mats["godray_slate"]
		gmsl.set_shader_parameter("ray_color", Color(0.56, 0.72, 0.92, 0.16))

	if _mats.has("grate_glow"):
		var ggm: ShaderMaterial = _mats["grate_glow"] as ShaderMaterial
		ggm.set_shader_parameter("pit_glow_color", Vector3(ab_glow.r * 1.15, ab_glow.g * 1.15, ab_glow.b * 1.25))
		ggm.set_shader_parameter("ember_mix", 0.78 if chap in [2, 5, 6] else 0.16)
	if _mats.has("iron") and _mats["iron"] is ShaderMaterial:
		var m_ir := _mats["iron"] as ShaderMaterial
		m_ir.set_shader_parameter("foundry_mode", f_mode)
		m_ir.set_shader_parameter("soot_tint", Color(0.036, 0.032, 0.034) if chap >= 5 else Color(0.060, 0.068, 0.078))
		m_ir.set_shader_parameter("edge_tint", Color(0.68, 0.52, 0.42) if chap >= 5 else Color(0.56, 0.60, 0.68))
	if _mats.has("brass") and _mats["brass"] is ShaderMaterial:
		var m_br := _mats["brass"] as ShaderMaterial
		m_br.set_shader_parameter("foundry_mode", f_mode)
		m_br.set_shader_parameter("soot_tint", Color(0.048, 0.036, 0.030) if chap >= 5 else Color(0.080, 0.068, 0.055))
		m_br.set_shader_parameter("edge_tint", Color(0.96, 0.78, 0.44) if chap >= 5 else Color(0.86, 0.74, 0.48))

	if _mats.has("mote"):
		if chap >= 5:
			(_mats["mote"] as StandardMaterial3D).albedo_color = Color(1.90, 0.74, 0.18, 0.90)
		else:
			var hdr_boost: float = 1.45 if chap == 2 else 1.15
			(_mats["mote"] as StandardMaterial3D).albedo_color = Color(mote_c.r * hdr_boost, mote_c.g * hdr_boost, mote_c.b * hdr_boost, clampf(mote_c.a * 1.15, 0.40, 0.88))
	_refresh_mote_instance_colors(chap)

	# Tune Directional Key & Counter-Rim Fill lights for rich dark-fantasy contrast WITH crisp surroundings readability!
	if key_light != null and fill_light != null:
		match chap:
			2: # Ember Crypts: warm smoky skylight + molten under-rim!
				key_light.light_color = Color(1.0, 0.82, 0.68)
				key_light.light_energy = 1.05
				fill_light.light_color = Color(1.0, 0.50, 0.22)
				fill_light.light_energy = 0.38
			5, 6: # Obsidian Foundry & Crucible Sanctum: cool smoky steel-slate skylight clashing against fierce molten-orange under-rim!
				key_light.light_color = Color(0.78, 0.85, 0.96)
				key_light.light_energy = 1.12
				fill_light.light_color = Color(1.0, 0.44, 0.12)
				fill_light.light_energy = 0.46
			3: # Flooded Cisterns: crisp moonlit cyan-blue skylight + abyssal teal bounce!
				key_light.light_color = Color(0.72, 0.90, 1.0)
				key_light.light_energy = 1.12
				fill_light.light_color = Color(0.24, 0.68, 0.84)
				fill_light.light_energy = 0.42
			4: # Mirror Catacombs: regal twilight indigo moonlight + arcane violet rim!
				key_light.light_color = Color(0.82, 0.80, 1.0)
				key_light.light_energy = 1.10
				fill_light.light_color = Color(0.62, 0.44, 1.0)
				fill_light.light_energy = 0.42
			_: # Sunken Undercroft: crisp cool cathedral moonlight + warm foundry counter-rim!
				key_light.light_color = Color(0.76, 0.86, 1.0)
				key_light.light_energy = 1.16
				fill_light.light_color = Color(ab_glow.r * 1.10, ab_glow.g * 0.92, ab_glow.b * 0.92) if ab_glow.r > 0.45 else Color(0.96, 0.62, 0.34)
				fill_light.light_energy = 0.44 if ab_glow.r > 0.45 else 0.42

	if key_light != null:
		var kc_g: Color = key_light.light_color
		var smoke_moon := Color(lerpf(0.54, kc_g.r * 0.72, 0.24), lerpf(0.64, kc_g.g * 0.76, 0.24), lerpf(0.80, kc_g.b * 0.86, 0.24))
		var steam_moon := Color(lerpf(0.84, kc_g.r * 0.94, 0.20), lerpf(0.92, kc_g.g * 0.96, 0.20), lerpf(1.0, kc_g.b, 0.20))
		for gk_s in ["gas_smoke", "gas_smoke_puff"]:
			if _mats.has(gk_s):
				(_mats[gk_s] as ShaderMaterial).set_shader_parameter("moonlight_color", smoke_moon)
		for gk_t in ["gas_steam", "gas_steam_puff", "waterfall_mist"]:
			if _mats.has(gk_t):
				(_mats[gk_t] as ShaderMaterial).set_shader_parameter("moonlight_color", steam_moon)

	if active:
		_configure_world_environment(true)

# ==============================================================================
# Real-Time Smooth 44x28 FOV & Blueprint Memory GPU Texture
# ==============================================================================

func _init_fov_texture(w: int, h: int) -> void:
	_fov_w = maxi(1, w)
	_fov_h = maxi(1, h)
	_fov_img = Image.create(_fov_w, _fov_h, false, Image.FORMAT_RGB8)
	_fov_img.fill(Color(0.0, 0.0, 0.0))
	_fov_tex = ImageTexture.create_from_image(_fov_img)
	_liquid_img = Image.create(_fov_w, _fov_h, false, Image.FORMAT_RGBA8)
	_liquid_img.fill(Color(0.0, 0.0, 0.0, 0.0))
	_liquid_tex = ImageTexture.create_from_image(_liquid_img)
	_liquid_extra_img = Image.create(_fov_w, _fov_h, false, Image.FORMAT_RGBA8)
	_liquid_extra_img.fill(Color(0.0, 0.0, 0.0, 0.0))
	_liquid_extra_tex = ImageTexture.create_from_image(_liquid_extra_img)
	_carpet_burn_img = Image.create(_fov_w, _fov_h, false, Image.FORMAT_R8)
	_carpet_burn_img.fill(Color(0.0, 0.0, 0.0, 1.0))
	_carpet_burn_tex = ImageTexture.create_from_image(_carpet_burn_img)

func has_door_runner_at(p: Vector2i) -> bool:
	var drt: Variant = _level_data.get("door_runner_tiles")
	if drt is Dictionary:
		return (drt as Dictionary).has(p)
	return false

func sync_carpet_burn_texture() -> void:
	_carpet_burn_dirty = false
	if m == null or _carpet_burn_img == null or _carpet_burn_tex == null:
		return
	if m.map_w != _fov_w or m.map_h != _fov_h:
		_init_fov_texture(m.map_w, m.map_h)
		for sm in _fov_shader_mats:
			sm.set_shader_parameter("fov_tex", _fov_tex)
		for lm in _liquid_shader_mats:
			lm.set_shader_parameter("liquid_tex", _liquid_tex)
			lm.set_shader_parameter("liquid_extra_tex", _liquid_extra_tex)
	_carpet_burn_img.fill(Color(0.0, 0.0, 0.0, 1.0))
	# Actively burning carpet / doorway-runner tiles char to 0.50; burned-out tiles lock permanently at 1.0!
	for bp in m.surfaces.keys():
		if str(m.surfaces.get(bp, "")) == "BURNING":
			var gp_b: Vector2i = bp
			if gp_b.x >= 0 and gp_b.y >= 0 and gp_b.x < _fov_w and gp_b.y < _fov_h:
				if m.carpet_nodes.has(gp_b) or has_door_runner_at(gp_b):
					_carpet_burn_img.set_pixel(gp_b.x, gp_b.y, Color(0.52, 0.0, 0.0, 1.0))
	if m.get("burned_carpets") is Dictionary:
		for bc in m.burned_carpets.keys():
			var gp_c: Vector2i = bc
			if gp_c.x >= 0 and gp_c.y >= 0 and gp_c.x < _fov_w and gp_c.y < _fov_h:
				_carpet_burn_img.set_pixel(gp_c.x, gp_c.y, Color(1.0, 0.0, 0.0, 1.0))
	_carpet_burn_tex.update(_carpet_burn_img)
	var m_carp: ShaderMaterial = _mats.get("carpet_royal") as ShaderMaterial
	if m_carp != null:
		m_carp.set_shader_parameter("carpet_burn_tex", _carpet_burn_tex)

func sync_fov_texture() -> void:
	if m == null or _fov_img == null or _fov_tex == null:
		return
	if m.map_w != _fov_w or m.map_h != _fov_h:
		_init_fov_texture(m.map_w, m.map_h)
		for sm in _fov_shader_mats:
			sm.set_shader_parameter("fov_tex", _fov_tex)
		for lm in _liquid_shader_mats:
			lm.set_shader_parameter("liquid_tex", _liquid_tex)
			lm.set_shader_parameter("liquid_extra_tex", _liquid_extra_tex)
		var m_carp_r: ShaderMaterial = _mats.get("carpet_royal") as ShaderMaterial
		if m_carp_r != null and _carpet_burn_tex != null:
			m_carp_r.set_shader_parameter("carpet_burn_tex", _carpet_burn_tex)
	_fov_img.fill(Color(0.0, 0.0, 0.0))
	for p in m.blueprint_tiles.keys():
		var gp: Vector2i = p
		if gp.x >= 0 and gp.y >= 0 and gp.x < _fov_w and gp.y < _fov_h:
			_fov_img.set_pixel(gp.x, gp.y, Color(0.0, 0.0, 1.0))
	for p in m.explored_tiles.keys():
		var gp: Vector2i = p
		if gp.x >= 0 and gp.y >= 0 and gp.x < _fov_w and gp.y < _fov_h:
			var cur := _fov_img.get_pixel(gp.x, gp.y)
			_fov_img.set_pixel(gp.x, gp.y, Color(cur.r, 1.0, cur.b))
	for p in m.visible_tiles.keys():
		var gp: Vector2i = p
		if gp.x >= 0 and gp.y >= 0 and gp.x < _fov_w and gp.y < _fov_h:
			var cur := _fov_img.get_pixel(gp.x, gp.y)
			_fov_img.set_pixel(gp.x, gp.y, Color(1.0, 1.0, cur.b))
	# Bleed visibility 1 tile outward into solid perimeter wall collars so room walls illuminate smoothly!
	for y in range(_fov_h):
		for x in range(_fov_w):
			var p := Vector2i(x, y)
			if not m.walls.has(p):
				continue
			var max_r: float = _fov_img.get_pixel(x, y).r
			var max_g: float = _fov_img.get_pixel(x, y).g
			var max_b: float = _fov_img.get_pixel(x, y).b
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var nx: int = x + dx
					var ny: int = y + dy
					if nx >= 0 and ny >= 0 and nx < _fov_w and ny < _fov_h:
						var np := Vector2i(nx, ny)
						if not m.walls.has(np):
							if m.visible_tiles.has(np):
								max_r = 1.0
								max_g = 1.0
							if m.explored_tiles.has(np):
								max_g = 1.0
							if m.blueprint_tiles.has(np):
								max_b = 1.0
			if max_r > 0.0 or max_g > 0.0 or max_b > 0.0:
				_fov_img.set_pixel(x, y, Color(max_r, max_g, max_b))
	_fov_tex.update(_fov_img)
	_static_fov_vis_dirty = true

# ==============================================================================
# Exact 3D Surface Height Interpolation & Mouse Raycast!
# ==============================================================================

func sample_height_3d(sim_wpos: Vector2) -> float:
	if m == null:
		return 1.15
	var gx: int = clampi(int(floor(sim_wpos.x / TILE_SIZE)), 0, maxi(0, m.map_w - 1))
	var gy: int = clampi(int(floor(sim_wpos.y / TILE_SIZE)), 0, maxi(0, m.map_h - 1))
	var p := Vector2i(gx, gy)
	var ev: int = int(m.elevation.get(p, 1))
	if m.ramps.has(p):
		var dd: Vector2i = m.ramps[p]
		var hi_p: Vector2i = p - dd
		var lo_p: Vector2i = p + dd
		var y_hi: float = Builder.elev_to_y(maxi(ev, int(m.elevation.get(hi_p, ev))))
		var y_lo: float = Builder.elev_to_y(mini(ev, int(m.elevation.get(lo_p, ev - 1))))
		if absf(y_hi - y_lo) < 0.2:
			y_hi = Builder.elev_to_y(mini(4, ev + 1))
			y_lo = Builder.elev_to_y(ev)
		var fx: float = clampf((sim_wpos.x / TILE_SIZE) - float(gx), 0.0, 1.0)
		var fy: float = clampf((sim_wpos.y / TILE_SIZE) - float(gy), 0.0, 1.0)
		var t: float = 0.5
		if dd.y > 0:
			t = fy
		elif dd.y < 0:
			t = 1.0 - fy
		elif dd.x > 0:
			t = fx
		elif dd.x < 0:
			t = 1.0 - fx
		return lerpf(y_hi, y_lo, t)
	return Builder.elev_to_y(ev)

func sample_height_and_normal_3d(world_xz: Vector2) -> Dictionary:
	## Fast O(1) 3D floor height, analytical 6-riser ramp slope normal, surface kind,
	## and chasm-edge proximity query for AnalyticalIKSolver & PhysicalPoseSprings (zero raycasts!).
	if m == null:
		return {"height": 1.15, "normal": Vector3.UP, "surface": "", "near_chasm": false, "chasm_dir": Vector2.ZERO}
	var sim_w: Vector2 = world_xz / SCALE_2D_TO_3D
	var h: float = sample_height_3d(sim_w)
	var gx: int = clampi(int(floor(sim_w.x / TILE_SIZE)), 0, maxi(0, m.map_w - 1))
	var gy: int = clampi(int(floor(sim_w.y / TILE_SIZE)), 0, maxi(0, m.map_h - 1))
	var p := Vector2i(gx, gy)
	var norm: Vector3 = Vector3.UP

	if m.ramps.has(p):
		var dd: Vector2i = m.ramps[p]
		var ev: int = int(m.elevation.get(p, 1))
		var y_hi: float = Builder.elev_to_y(maxi(ev, int(m.elevation.get(p - dd, ev))))
		var y_lo: float = Builder.elev_to_y(mini(ev, int(m.elevation.get(p + dd, ev - 1))))
		if absf(y_hi - y_lo) < 0.2:
			y_hi = Builder.elev_to_y(mini(4, ev + 1))
			y_lo = Builder.elev_to_y(ev)
		var slope: float = (y_hi - y_lo) / TILE_3D
		# Normal tilts toward the downhill direction (dd) by atan(slope)
		norm = Vector3(float(dd.x) * slope, 1.0, float(dd.y) * slope).normalized()
	else:
		# Smooth normal blend right at ramp entrances/exits via 0.22m finite difference
		var eps_w: float = 0.22 / SCALE_2D_TO_3D
		var hx: float = sample_height_3d(sim_w + Vector2(eps_w, 0.0)) - sample_height_3d(sim_w - Vector2(eps_w, 0.0))
		var hz: float = sample_height_3d(sim_w + Vector2(0.0, eps_w)) - sample_height_3d(sim_w - Vector2(0.0, eps_w))
		if absf(hx) < 0.45 and absf(hz) < 0.45 and (absf(hx) > 0.01 or absf(hz) > 0.01):
			norm = Vector3(-hx / 0.44, 1.0, -hz / 0.44).normalized()

	var surf: String = str(m.surfaces.get(p, ""))
	var near_chasm: bool = false
	var chasm_dir: Vector2 = Vector2.ZERO
	var best_cd2: float = 1.15 * 1.15
	for cd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var np: Vector2i = p + cd
		if m.chasms.has(np):
			var c_center := Vector2((float(np.x) + 0.5) * TILE_3D, (float(np.y) + 0.5) * TILE_3D)
			var delta_c: Vector2 = c_center - world_xz
			# Distance to chasm tile edge (tile half-extent = 1.0m)
			var edge_d: float = maxf(0.0, delta_c.length() - 1.0)
			if edge_d < 0.92 and delta_c.length_squared() < best_cd2 + 1.5:
				best_cd2 = delta_c.length_squared()
				near_chasm = true
				chasm_dir = delta_c.normalized()
	return {
		"height": h,
		"normal": norm,
		"surface": surf,
		"near_chasm": near_chasm,
		"chasm_dir": chasm_dir,
	}

func _get_moving_platform_deck_3d(ob: Dictionary) -> Dictionary:
	## Exact live 3D deck center XZ, top Y & forgiving half-extent (+0.18m margin) for RAIL_SHUTTLE, SAW_TRACK & FORGE_HOIST.
	var ok: String = str(ob.get("kind", ""))
	if not (ok in ["RAIL_SHUTTLE", "SAW_TRACK", "FORGE_HOIST"]) or bool(ob.get("destroyed", false)):
		return {}
	var op: Vector2i = ob.get("pos", Vector2i.ZERO)
	var def_w := Vector2((float(op.x) + 0.5) * TILE_SIZE, (float(op.y) + 0.5) * TILE_SIZE)
	var pw: Vector2 = ob.get("plat_wpos", ob.get("saw_wpos", def_w)) as Vector2
	var base_y: float = float(ob.get("plat_base_y3", Builder.elev_to_y(int(ob.get("base_elev", int(m.elevation.get(op, 1)) if m != null else 1)))))
	var deck_z: float = 0.16
	var phys_half_m: float = 0.88
	if ok == "SAW_TRACK":
		deck_z = float(ob.get("plat_deck_z", 0.42))
		phys_half_m = 0.72
	elif ok == "RAIL_SHUTTLE":
		deck_z = float(ob.get("plat_deck_z", 0.16))
		phys_half_m = 0.88
	elif ok == "FORGE_HOIST":
		if ob.has("elev_lo") and ob.has("elev_hi") and ob.has("hoist_t"):
			base_y = lerpf(
				Builder.elev_to_y(int(ob["elev_lo"])),
				Builder.elev_to_y(int(ob["elev_hi"])),
				clampf(float(ob["hoist_t"]), 0.0, 1.0)
			)
		deck_z = float(ob.get("plat_deck_z", 0.08))
		phys_half_m = 0.90
	var prad_m: float = float(ob.get("plat_radius", 24.0)) * SCALE_2D_TO_3D
	var half_m: float = maxf(phys_half_m + 0.18, prad_m)
	return {
		"center_xz": Vector2(pw.x * SCALE_2D_TO_3D, pw.y * SCALE_2D_TO_3D),
		"y": base_y + deck_z,
		"half_m": half_m,
		"kind": ok,
	}

func _is_tile_open_bridge_or_deck(gp: Vector2i) -> bool:
	if m == null:
		return false
	if m.wooden_bridges.has(gp):
		var wb: Variant = m.wooden_bridges[gp]
		if not (wb is Dictionary) or not bool((wb as Dictionary).get("collapsed", false)):
			return true
	if m.get("obstacles") is Array:
		for ob_v in m.obstacles:
			if not (ob_v is Dictionary):
				continue
			var ob: Dictionary = ob_v as Dictionary
			if bool(ob.get("destroyed", false)):
				continue
			if str(ob.get("kind", "")) == "DRAWBRIDGE" and (ob.get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
				var ofr: float = float(ob.get("open_frac", 1.0 if bool(ob.get("is_open", false)) else 0.0))
				if ofr > 0.5 or bool(ob.get("is_open", false)):
					return true
	return false

func _sample_rideable_platform_3d(sim_wpos: Vector2) -> Dictionary:
	## Queries live moving platforms (RAIL_SHUTTLE, SAW_TRACK, FORGE_HOIST), open DRAWBRIDGEs & intact wooden_bridges.
	if m == null:
		return {"hit": false, "y": 0.0, "kind": "", "is_moving": false}
	var p3_xz := Vector2(sim_wpos.x * SCALE_2D_TO_3D, sim_wpos.y * SCALE_2D_TO_3D)
	var best_hit: bool = false
	var best_y: float = -1e9
	var best_kind: String = ""
	if m.get("obstacles") is Array:
		for ob_v in m.obstacles:
			if not (ob_v is Dictionary):
				continue
			var info: Dictionary = _get_moving_platform_deck_3d(ob_v as Dictionary)
			if info.is_empty():
				continue
			var c_xz: Vector2 = info["center_xz"]
			var hm: float = float(info["half_m"])
			if absf(p3_xz.x - c_xz.x) <= hm and absf(p3_xz.y - c_xz.y) <= hm:
				var py: float = float(info["y"])
				if not best_hit or py > best_y:
					best_hit = true
					best_y = py
					best_kind = str(info["kind"])
	if best_hit:
		return {"hit": true, "y": best_y, "kind": best_kind, "is_moving": true}

	# Static bridges & open drawbridges spanning chasms
	var gx: int = clampi(int(floor(sim_wpos.x / TILE_SIZE)), 0, maxi(0, m.map_w - 1))
	var gy: int = clampi(int(floor(sim_wpos.y / TILE_SIZE)), 0, maxi(0, m.map_h - 1))
	var gp := Vector2i(gx, gy)
	if m.get("obstacles") is Array:
		for ob_v2 in m.obstacles:
			if not (ob_v2 is Dictionary):
				continue
			var ob2: Dictionary = ob_v2 as Dictionary
			if bool(ob2.get("destroyed", false)):
				continue
			if str(ob2.get("kind", "")) == "DRAWBRIDGE" and (ob2.get("pos", Vector2i(-99, -99)) as Vector2i) == gp:
				var ofr2: float = float(ob2.get("open_frac", 1.0 if bool(ob2.get("is_open", false)) else 0.0))
				if ofr2 > 0.5 or bool(ob2.get("is_open", false)):
					return {"hit": true, "y": Builder.elev_to_y(int(m.elevation.get(gp, 1))), "kind": "DRAWBRIDGE", "is_moving": false}
	if m.wooden_bridges.has(gp):
		var wb2: Variant = m.wooden_bridges[gp]
		if not (wb2 is Dictionary) or not bool((wb2 as Dictionary).get("collapsed", false)):
			return {"hit": true, "y": Builder.elev_to_y(int(m.elevation.get(gp, 1))), "kind": "WOODEN_BRIDGE", "is_moving": false}
	return {"hit": false, "y": 0.0, "kind": "", "is_moving": false}

func _is_tile_open_chasm_3d(gp: Vector2i) -> bool:
	## True when tile gp is an open abyssal chasm or dynamic chasm (closed DRAWBRIDGE / collapsed CRUMBLING_SLAB)
	## with NO intact wooden bridge or open drawbridge spanning it.
	if m == null:
		return false
	if _is_tile_open_bridge_or_deck(gp):
		return false
	return m.chasms.has(gp) or (m.obstacles_sys != null and m.obstacles_sys.is_tile_dynamic_chasm(gp))

func _is_wpos_over_chasm_3d(w2: Vector2, tile_gp: Vector2i) -> bool:
	if m == null:
		return false
	var w2_gp := Vector2i(
		clampi(int(floor(w2.x / TILE_SIZE)), 0, maxi(0, m.map_w - 1)),
		clampi(int(floor(w2.y / TILE_SIZE)), 0, maxi(0, m.map_h - 1))
	)
	return _is_tile_open_chasm_3d(w2_gp) or _is_tile_open_chasm_3d(tile_gp)

func _get_hero_live_y_3d() -> float:
	## Hero's live 3D standing/riding/jumping elevation (never returns 0.0m pit floor when jumping or riding over a chasm!).
	if m == null or m.player_ent.is_empty():
		return 1.15
	var hero_w: Vector2 = m.player_ent.get("wpos", Vector2(144.0, 144.0))
	var hy: float = sample_height_3d(hero_w)
	var pid: String = str(m.player_ent.get("platform_id", ""))
	if pid != "":
		var live_base: float = float(m.player_ent.get("platform_base_y3", hy))
		var live_deck: float = float(m.player_ent.get("platform_deck_z", 0.0))
		if m.obstacles_sys != null and m.obstacles_sys.has_method("get_platform_by_id"):
			var pob: Dictionary = m.obstacles_sys.get_platform_by_id(pid)
			if not pob.is_empty():
				var pinfo: Dictionary = _get_moving_platform_deck_3d(pob)
				if not pinfo.is_empty():
					return float(pinfo["y"])
		return live_base + live_deck
	var hero_gp: Vector2i = m.player_ent.get("pos", Vector2i(-1, -1))
	var hero_air: bool = bool(m.player_ent.get("platform_jump_active", false)) or (m.realtime != null and m.realtime.is_player_airborne())
	if hero_air and _is_wpos_over_chasm_3d(hero_w, hero_gp):
		return float(m.player_ent.get("platform_jump_y3", hy))
	var plat_h: Dictionary = _sample_rideable_platform_3d(hero_w)
	if bool(plat_h.get("hit", false)):
		return float(plat_h["y"])
	return hy

func screen_to_sim_world(mouse_vp: Vector2, include_hero_elev_offset: bool = false) -> Vector2:
	if cam3d == null or m == null or not cam3d.is_inside_tree():
		return m.get_global_mouse_position() if m != null else Vector2.ZERO
	var orig: Vector3 = cam3d.project_ray_origin(mouse_vp)
	var dir: Vector3 = cam3d.project_ray_normal(mouse_vp)
	if absf(dir.y) < 0.001:
		return m.player_ent.get("wpos", Vector2(200.0, 200.0))

	var hit_xz := Vector2.ZERO
	var found: bool = false
	var best_t: float = 1e12

	# Pass 1: Live Moving/Rideable Platform Decks FIRST (RAIL_SHUTTLE, SAW_TRACK, FORGE_HOIST with +0.18m margin)!
	if m.get("obstacles") is Array and not m.obstacles.is_empty():
		for ob_v in m.obstacles:
			if not (ob_v is Dictionary):
				continue
			var pinfo: Dictionary = _get_moving_platform_deck_3d(ob_v as Dictionary)
			if pinfo.is_empty():
				continue
			var py: float = float(pinfo["y"])
			var t_p: float = (py - orig.y) / dir.y
			if t_p <= 0.0 or t_p >= best_t:
				continue
			var hp_p: Vector3 = orig + dir * t_p
			var c_xz: Vector2 = pinfo["center_xz"]
			var hm: float = float(pinfo["half_m"])
			if absf(hp_p.x - c_xz.x) <= hm and absf(hp_p.z - c_xz.y) <= hm:
				best_t = t_p
				hit_xz = Vector2(hp_p.x, hp_p.z)
				found = true

	# Pass 2: Static Floors, Intact Wooden Bridges & Open Drawbridges top-down (z=4 -> z=0)
	# Also honors closer foreground balconies (t < best_t) while elevated platform decks (deck_z > 0) always win over their own floor!
	for test_elev in [4, 3, 2, 1, 0]:
		var plane_y: float = Builder.elev_to_y(test_elev)
		var t: float = (plane_y - orig.y) / dir.y
		if t <= 0.0 or t >= best_t:
			continue
		var hp: Vector3 = orig + dir * t
		var gx: int = int(floor(hp.x / TILE_3D))
		var gy: int = int(floor(hp.z / TILE_3D))
		if gx >= 0 and gy >= 0 and gx < m.map_w and gy < m.map_h:
			var gp := Vector2i(gx, gy)
			if m.walls.has(gp) or int(m.elevation.get(gp, 1)) != test_elev:
				continue
			var open_bridge: bool = _is_tile_open_bridge_or_deck(gp)
			var dyn_chasm: bool = (m.obstacles_sys != null and m.obstacles_sys.is_tile_dynamic_chasm(gp))
			if open_bridge or (not m.chasms.has(gp) and not dyn_chasm):
				best_t = t
				hit_xz = Vector2(hp.x, hp.z)
				found = true
				break

	# Pass 3: Empty Pit / Chasm Fallback at Hero's LIVE elevation (accounts for riding platforms over chasms!)
	if not found:
		var fallback_y: float = _get_hero_live_y_3d()
		var tf: float = (fallback_y - orig.y) / dir.y
		var hp_f: Vector3 = orig + dir * maxf(0.1, tf)
		hit_xz = Vector2(hp_f.x, hp_f.z)

	var sim_pos := Vector2(hit_xz.x / SCALE_2D_TO_3D, hit_xz.y / SCALE_2D_TO_3D)
	if include_hero_elev_offset and not m.player_ent.is_empty():
		sim_pos.y += float(m.player_ent.get("visual_elev_y", 0.0))
	return sim_pos

func screen_to_editor_tile(mouse_vp: Vector2) -> Vector2i:
	## Accurate 3D grid tile picker for Map Maker (hits walls, chasms, elevated daises & sunken basins cleanly!).
	if cam3d == null or m == null or not cam3d.is_inside_tree():
		var w2: Vector2 = m.get_global_mouse_position() if m != null else Vector2.ZERO
		return Vector2i(int(floor(w2.x / TILE_SIZE)), int(floor(w2.y / TILE_SIZE)))
	var orig: Vector3 = cam3d.project_ray_origin(mouse_vp)
	var dir: Vector3 = cam3d.project_ray_normal(mouse_vp)
	if absf(dir.y) < 0.001:
		return Vector2i(-1, -1)
	# Check elevated tiers top-down (z=4..2), then z=1 main floor & walls, then z=0 sunken/chasm
	for test_elev in [4, 3, 2, 1, 0]:
		var plane_y: float = Builder.elev_to_y(test_elev)
		var t: float = (plane_y - orig.y) / dir.y
		if t <= 0.0:
			continue
		var hp: Vector3 = orig + dir * t
		var gx: int = int(floor(hp.x / TILE_3D))
		var gy: int = int(floor(hp.z / TILE_3D))
		if gx >= 0 and gy >= 0 and gx < m.map_w and gy < m.map_h:
			var gp := Vector2i(gx, gy)
			if test_elev >= 2 and not m.walls.has(gp) and not m.chasms.has(gp) and int(m.elevation.get(gp, 1)) == test_elev:
				return gp
			if test_elev == 1 and (m.walls.has(gp) or (not m.chasms.has(gp) and int(m.elevation.get(gp, 1)) == 1)):
				return gp
			if test_elev == 0 and (m.chasms.has(gp) or int(m.elevation.get(gp, 1)) <= 0):
				return gp
	# Fallback intersect main z=1 floor plane
	var tf: float = (Builder.elev_to_y(1) - orig.y) / dir.y
	if tf <= 0.0:
		return Vector2i(-1, -1)
	var hp_f: Vector3 = orig + dir * tf
	return Vector2i(int(floor(hp_f.x / TILE_3D)), int(floor(hp_f.z / TILE_3D)))

# ==============================================================================
# Actor & Interactive Prop Mounting (Zero Duplicate Rigs, Zero 2D SubViewport Cost!)
# ==============================================================================

func _current_chapter() -> int:
	if m == null:
		return 1
	var chap_c: int = int(m.current_biome.get("chapter", 0)) if not m.current_biome.is_empty() else 0
	if chap_c <= 0:
		chap_c = int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1
	return chap_c

func _disable_shadows_recursive(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch in node.get_children():
		_disable_shadows_recursive(ch)

func _set_lod_bias_recursive(node: Node, bias: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).lod_bias = bias
	for ch in node.get_children():
		_set_lod_bias_recursive(ch, bias)

func _collect_mesh_xfs_recursive(node: Node, parent_xf: Transform3D, out: Array) -> void:
	var cur_xf: Transform3D = parent_xf
	if node is Node3D:
		cur_xf = parent_xf * (node as Node3D).transform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			out.append({"mi": mi, "xf": cur_xf})
	for ch in node.get_children():
		_collect_mesh_xfs_recursive(ch, cur_xf, out)

func _consolidate_oil_cask_prop(prop_root_n: Node3D, tint: Color, grime_str: float) -> bool:
	# oil_cask.glb ships as 4 child MeshInstance3Ds all sharing the exact same single wine_barrel_01 material!
	# Consolidating once into 1 cached single-surface ArrayMesh + 1 shared grounded PBR ShaderMaterial cuts 28 -> 7 draws!
	var entries: Array = []
	for ch in prop_root_n.get_children():
		_collect_mesh_xfs_recursive(ch, Transform3D.IDENTITY, entries)
	if entries.size() < 2:
		return false
	var first_std: StandardMaterial3D = null
	var shared_tex: Texture2D = null
	for ent_m in entries:
		var mi: MeshInstance3D = ent_m["mi"] as MeshInstance3D
		for si in range(mi.mesh.get_surface_count()):
			var mat: Material = mi.get_active_material(si)
			if mat is StandardMaterial3D:
				var sm := mat as StandardMaterial3D
				if sm.emission_enabled or sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					return false
				if first_std == null:
					first_std = sm
					shared_tex = sm.albedo_texture
				elif sm.albedo_texture != shared_tex:
					return false
			else:
				return false
	if first_std == null or shared_tex == null:
		return false
	if _oil_cask_merged_mesh == null:
		var st_oc := SurfaceTool.new()
		st_oc.begin(Mesh.PRIMITIVE_TRIANGLES)
		for ent_m in entries:
			var mi: MeshInstance3D = ent_m["mi"] as MeshInstance3D
			var xf: Transform3D = ent_m["xf"] as Transform3D
			for si in range(mi.mesh.get_surface_count()):
				st_oc.append_from(mi.mesh, si, xf)
		_oil_cask_merged_mesh = st_oc.commit()
	var is_f_oc: bool = _current_chapter() >= 5
	if _oil_cask_merged_mat == null or _oil_cask_merged_chap_foundry != is_f_oc:
		_oil_cask_merged_chap_foundry = is_f_oc
		if _grounded_pbr_shader != null:
			_oil_cask_merged_mat = _make_grounded_shader_mat(first_std, tint, grime_str, false, 0.0)
		else:
			var dup_oc := first_std.duplicate() as StandardMaterial3D
			dup_oc.albedo_color = Color(dup_oc.albedo_color.r * tint.r, dup_oc.albedo_color.g * tint.g, dup_oc.albedo_color.b * tint.b, 1.0)
			_oil_cask_merged_mat = dup_oc
	for old_ch in prop_root_n.get_children():
		prop_root_n.remove_child(old_ch)
		old_ch.queue_free()
	var merged_mi := MeshInstance3D.new()
	merged_mi.name = "OilCaskConsolidatedMesh"
	merged_mi.mesh = _oil_cask_merged_mesh
	merged_mi.material_override = _oil_cask_merged_mat
	merged_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	merged_mi.lod_bias = 0.45
	prop_root_n.add_child(merged_mi)
	return true

func _set_subviewport_lights_visible(vp: SubViewport, vis: bool) -> void:
	if vp == null or not is_instance_valid(vp):
		return
	for ch in vp.get_children():
		if ch is DirectionalLight3D:
			(ch as DirectionalLight3D).visible = vis

func _append_prim_to_st(st: SurfaceTool, prim_mesh: Mesh, xform: Transform3D) -> void:
	if prim_mesh == null or prim_mesh.get_surface_count() <= 0:
		return
	st.append_from(prim_mesh, 0, xform)

func _commit_multi_surface(pairs: Array) -> ArrayMesh:
	var out := ArrayMesh.new()
	for pair in pairs:
		var st_p: SurfaceTool = pair[0] as SurfaceTool
		var mat_p: Material = pair[1] as Material
		var tmp: ArrayMesh = st_p.commit()
		if tmp != null and tmp.get_surface_count() > 0:
			var s_idx: int = out.get_surface_count()
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tmp.surface_get_arrays(0))
			if mat_p != null:
				out.surface_set_material(s_idx, mat_p)
	return out

func _refresh_mote_instance_colors(chap: int) -> void:
	if _mote_mmi == null or _mote_mmi.multimesh == null or not _mote_mmi.multimesh.use_colors:
		return
	_mote_last_chap = chap
	var mm: MultiMesh = _mote_mmi.multimesh
	var is_foundry_c: bool = chap >= 5
	for md in _mote_entries:
		var idx: int = int(md["idx"])
		var kind_m: int = int(md.get("kind", idx % 3))
		var col_m: Color
		if is_foundry_c:
			# Multiplied against _mats["mote"].albedo_color (1.90, 0.74, 0.18, 0.90):
			# First CASCADE_SPARK_SLOTS (0..15) = blazing white-gold ballistic cascade wheel sparks!
			if idx < CASCADE_SPARK_SLOTS or kind_m == 0:
				col_m = Color(1.28, 1.44, 1.56, 1.0)
			elif kind_m == 1:
				col_m = Color(1.00, 0.78, 0.42, 0.94)
			else:
				col_m = Color(0.36, 0.72, 1.85, 0.52)
		else:
			if kind_m == 0:
				col_m = Color(1.12, 1.04, 0.90, 0.92)
			elif kind_m == 1:
				col_m = Color(0.92, 0.95, 1.04, 0.78)
			else:
				col_m = Color(0.76, 0.86, 1.06, 0.62)
		mm.set_instance_color(idx, col_m)

func _resolve_cascade_impact_pos(mc_pos: Vector3) -> Vector3:
	var best_pos: Vector3 = mc_pos - Vector3(0.0, 3.2, 0.0)
	var best_d2: float = 56.25 # <= 7.5m XZ pairing to a chasm Foundry Wheel!
	for fw_i in _level_data.get("foundry_wheels", []):
		var wr_n: Variant = fw_i.get("root")
		if is_instance_valid(wr_n):
			var wp3: Vector3 = (wr_n as Node3D).position
			var dx_w: float = wp3.x - mc_pos.x
			var dz_w: float = wp3.z - mc_pos.z
			var d2_w: float = dx_w * dx_w + dz_w * dz_w
			if d2_w < best_d2:
				best_d2 = d2_w
				best_pos = Vector3(wp3.x, wp3.y + 2.25, wp3.z + 0.25)
	return best_pos

func _rebuild_cascade_impact_anchors() -> void:
	_mote_cascade_impacts.clear()
	for mc_a in _foundry_cascade_positions:
		_mote_cascade_impacts.append(_resolve_cascade_impact_pos(mc_a))

func _sync_cascade_mist_warm_glow() -> void:
	if _current_chapter() < 5 or not _mats.has("waterfall_mist"):
		return
	var wm_mat := _mats["waterfall_mist"] as ShaderMaterial
	if wm_mat == null:
		return
	if _mote_cascade_impacts.is_empty() and not _foundry_cascade_positions.is_empty():
		_rebuild_cascade_impact_anchors()
	if _mote_cascade_impacts.is_empty():
		return
	var best_imp: Vector3 = _mote_cascade_impacts[0]
	var best_d2: float = best_imp.distance_squared_to(_cam_focus_3d)
	for imp_p in _mote_cascade_impacts:
		var d2_i: float = imp_p.distance_squared_to(_cam_focus_3d)
		if d2_i < best_d2:
			best_d2 = d2_i
			best_imp = imp_p
	wm_mat.set_shader_parameter("warm_light_pos", best_imp)
	wm_mat.set_shader_parameter("warm_light_col", Color(1.45, 0.62, 0.16))
	wm_mat.set_shader_parameter("warm_light_radius", 7.5)
	wm_mat.set_shader_parameter("warm_light_energy", 2.4)

func _mount_all_entities_3d() -> void:
	if m == null:
		return
	for e in m.entities:
		_ensure_entity_mounted(e)

func _ensure_entity_mounted(e: Dictionary) -> void:
	var eid: String = str(e.get("id", ""))
	if eid == "":
		return
	# 1. Articulated 3D Character / Monster / Boss Rig
	var raw_rig: Variant = e.get("rig3d")
	if is_instance_valid(raw_rig):
		var rig: SubViewport = raw_rig as SubViewport
		if not _mounted_actors.has(eid):
			var rr: Variant = rig.get("rig_root")
			if is_instance_valid(rr):
				var rig_root_n: Node3D = rr as Node3D
				var mount := Node3D.new()
				mount.name = "Actor_%s" % eid
				actors_root.add_child(mount)

				# Batched radial contact shadow rendered via shared EntityContactShadowsMM3D (Layer 2, 1 draw call for all actors & props!)
				var is_boss: bool = (int(e.get("size_tiles", 1)) >= 2)
				var sh_rad: float = 1.56 if is_boss else 0.86

				var orig_sc: Vector3 = rig_root_n.scale
				var orig_vp_sz: Vector2i = rig.size
				rig_root_n.reparent(mount, false)
				rig_root_n.position = Vector3.ZERO
				var sc_f: float = 1.54 if is_boss else (1.16 if e.get("kind") == "PLAYER" else 1.10)
				rig_root_n.scale = orig_sc * sc_f
				# Mute duplicate point-blank SubViewport lantern OmniLight3D & orphan 2D DirectionalLight3Ds in 3D mode!
				if "suppress_local_lantern_light" in rig:
					rig.set("suppress_local_lantern_light", true)
				var sub_lo: Variant = rig.get("lantern_omni")
				if is_instance_valid(sub_lo):
					(sub_lo as OmniLight3D).visible = false
					(sub_lo as OmniLight3D).light_energy = 0.0
				_set_subviewport_lights_visible(rig, false)
				# Keep player's 256x256 SubViewport contract intact for legacy checks; shrink & disable all monster 2D SubViewports!
				if e.get("kind") != "PLAYER":
					rig.render_target_update_mode = SubViewport.UPDATE_DISABLED
					if rig.size.x > 2 or rig.size.y > 2:
						rig.size = Vector2i(2, 2)
				else:
					# Isolate Player doll on Visual Layer 2 so live portrait backdrop cam never clips or sees hero's own back!
					_set_visual_layers_recursive(mount, 2)
				# Bind O(1) 3D ramp/surface/chasm terrain sampler for Analytical 2-Bone Foot IK & Micro-Agency!
				if rig.has_method("set_terrain_sampler"):
					rig.call("set_terrain_sampler", Callable(self, "sample_height_and_normal_3d"))
				_mounted_actors[eid] = {
					"mount": mount,
					"rig3d": rig,
					"rig_root": rig_root_n,
					"shadow_disc": null,
					"shadow_radius": sh_rad,
					"orig_scale": orig_sc,
					"orig_vp_size": orig_vp_sz,
				}
	# 2. Sculpted 3D Interactive Prop (Boulder, Oil Cask, Brazier, Anvil, Pillar, Prism, Pylon)
	var raw_prig: Variant = e.get("prop_rig3d")
	if is_instance_valid(raw_prig):
		var prig: SubViewport = raw_prig as SubViewport
		if not _mounted_props.has(eid):
			var pr: Variant = prig.get("prop_root")
			if is_instance_valid(pr):
				var prop_root_n: Node3D = pr as Node3D
				var mount_p := Node3D.new()
				mount_p.name = "Prop_%s" % eid
				props_root.add_child(mount_p)
				var orig_psc: Vector3 = prop_root_n.scale
				prop_root_n.reparent(mount_p, false)
				prop_root_n.position = Vector3.ZERO
				var pkind: String = str(e.get("prop_kind", ""))
				var psc: float = 1.24 if pkind == "CRUMBLING_PILLAR" else (1.04 if pkind == "BRAZIER" else 0.96)
				prop_root_n.scale = orig_psc * psc
				# Batched radial contact shadow rendered via shared EntityContactShadowsMM3D (Layer 2, 0 extra MIs!)
				var p_sh_r: float = 0.95 if pkind == "CRUMBLING_PILLAR" else (0.78 if pkind in ["BOULDER", "BRAZIER", "ANVIL"] else 0.66)
				# Apply unified dark-fantasy grounded PBR shader (bottom-up damp grime + cohesive rim)
				# calibrated directly to cathedral masonry exposure, while preserving crystal_mesh interactive hooks!
				var skip_c: Variant = prig.get("crystal_mesh")
				var skip_n: Node = (skip_c as Node) if is_instance_valid(skip_c) else null
				var p_tint := Color(0.84, 0.82, 0.84)
				var p_grime: float = 0.54
				var consolidated_cask: bool = false
				if pkind == "OIL_CASK":
					p_tint = Color(1.14, 1.04, 0.95)
					p_grime = 0.56
					consolidated_cask = _consolidate_oil_cask_prop(prop_root_n, p_tint, p_grime)
				elif pkind == "BOULDER":
					p_tint = Color(1.06, 1.06, 1.10)
					p_grime = 0.0 # Rolling spherical boulder -> unified rim only, no frozen bottom stripe!
				elif pkind == "CRUMBLING_PILLAR":
					p_tint = Color(0.56, 0.55, 0.59) # Matches weathered dark cathedral pilasters & ashlar walls!
					p_grime = 0.64
				elif pkind == "FORGE_ANVIL":
					p_tint = Color(0.76, 0.74, 0.78)
					p_grime = 0.58
				elif pkind in ["PRISM", "ARC_PYLON"]:
					p_tint = Color(0.72, 0.70, 0.74)
					p_grime = 0.56
					# Tune Gothic Prism sapphire mirror crystal so AgX exposure preserves deep royal sapphire facets (zero washed-out silver glare!)
					if pkind == "PRISM" and skip_n != null:
						_tune_prism_mirror_material(skip_n)
				if not consolidated_cask:
					_apply_grounded_pbr_to_tree(prop_root_n, p_tint, p_grime, false, 0.0, skip_n)
				# Activate Godot LOD1/LOD2 on high-poly sculpted props for massive main+shadow triangle savings!
				if pkind in ["CRUMBLING_PILLAR", "BRAZIER", "OIL_CASK", "PRISM", "BOULDER"]:
					_set_lod_bias_recursive(prop_root_n, 0.45)
				# Macro-only shadow hygiene: keep shadows strictly on tall/heavy silhouettes (Pillar & Boulder); small grounded props use contact_shadow!
				if pkind not in ["CRUMBLING_PILLAR", "BOULDER"]:
					_disable_shadows_recursive(prop_root_n)
				if prig.has_method("set_mounted_in_3d"):
					prig.call("set_mounted_in_3d", true)
				else:
					prig.render_target_update_mode = SubViewport.UPDATE_DISABLED
					_set_subviewport_lights_visible(prig, false)
				_mounted_props[eid] = {
					"mount": mount_p,
					"prop_rig3d": prig,
					"prop_root": prop_root_n,
					"shadow_disc": null,
					"shadow_radius": p_sh_r,
					"orig_scale": orig_psc,
					"braz_flame": null,
					"is_brazier": (pkind == "BRAZIER"),
				}
	elif e.get("kind") == "PROP" and str(e.get("prop_kind", "")) in ["SHRINE", "CROWN"] and not _mounted_props.has(eid):
		# 3. Sculpted Multi-Tier Gothic Reliquary Leyline Shrine & Ornate Gilded Victory Crown (batched 2-draw silhouette!)
		var pk_sp: String = str(e.get("prop_kind", ""))
		var mount_s := Node3D.new()
		mount_s.name = "Prop_%s" % eid
		props_root.add_child(mount_s)
		var sh_rad_s: float = 0.92 if pk_sp == "SHRINE" else 0.78
		var body_s := Node3D.new()
		mount_s.add_child(body_s)
		# Multi-tier Gothic reliquary plinth + chamfered waist + carved chalice basin + brass filigree collar (1 draw call!)
		var st_ped_s := SurfaceTool.new(); st_ped_s.begin(Mesh.PRIMITIVE_TRIANGLES)
		var st_ped_b := SurfaceTool.new(); st_ped_b.begin(Mesh.PRIMITIVE_TRIANGLES)
		var pl_bot := CylinderMesh.new(); pl_bot.top_radius = 0.70; pl_bot.bottom_radius = 0.78; pl_bot.height = 0.18; pl_bot.radial_segments = 12; pl_bot.rings = 1
		_append_prim_to_st(st_ped_s, pl_bot, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.09, 0.0)))
		var pl_waist := CylinderMesh.new(); pl_waist.top_radius = 0.44; pl_waist.bottom_radius = 0.56; pl_waist.height = 0.54; pl_waist.radial_segments = 12; pl_waist.rings = 1
		_append_prim_to_st(st_ped_s, pl_waist, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.45, 0.0)))
		var pl_cup := CylinderMesh.new(); pl_cup.top_radius = 0.64; pl_cup.bottom_radius = 0.42; pl_cup.height = 0.24; pl_cup.radial_segments = 12; pl_cup.rings = 1
		_append_prim_to_st(st_ped_s, pl_cup, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.84, 0.0)))
		var pl_ring := TorusMesh.new(); pl_ring.inner_radius = 0.56; pl_ring.outer_radius = 0.66; pl_ring.rings = 16; pl_ring.ring_segments = 8
		_append_prim_to_st(st_ped_b, pl_ring, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.95, 0.0)))
		var pl_rib := BoxMesh.new(); pl_rib.size = Vector3(0.09, 0.52, 0.14)
		for ri_s in range(4):
			var r_ang: float = float(ri_s) * PI * 0.5 + PI * 0.25
			var r_pos := Vector3(cos(r_ang) * 0.50, 0.46, sin(r_ang) * 0.50)
			_append_prim_to_st(st_ped_b, pl_rib, Transform3D(Basis(Vector3.UP, -r_ang), r_pos))
		var ped_s := MeshInstance3D.new()
		ped_s.mesh = _commit_multi_surface([[st_ped_s, _mats.get("trim_stone")], [st_ped_b, _mats.get("brass")]])
		ped_s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body_s.add_child(ped_s)
		# Floating Faceted Leyline Crystal / Multi-Prong Ornate Golden Crown centerpiece (dims when SHRINE is claimed!)
		var orb_mi := MeshInstance3D.new()
		var orb_mat := StandardMaterial3D.new()
		if pk_sp == "SHRINE":
			var st_cry := SurfaceTool.new(); st_cry.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_halo := SurfaceTool.new(); st_halo.begin(Mesh.PRIMITIVE_TRIANGLES)
			var c_top := CylinderMesh.new(); c_top.top_radius = 0.0; c_top.bottom_radius = 0.26; c_top.height = 0.44; c_top.radial_segments = 8; c_top.rings = 1
			var c_bot := CylinderMesh.new(); c_bot.top_radius = 0.26; c_bot.bottom_radius = 0.0; c_bot.height = 0.38; c_bot.radial_segments = 8; c_bot.rings = 1
			var c_halo := TorusMesh.new(); c_halo.inner_radius = 0.34; c_halo.outer_radius = 0.38; c_halo.rings = 18; c_halo.ring_segments = 8
			_append_prim_to_st(st_cry, c_top, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.22, 0.0)))
			_append_prim_to_st(st_cry, c_bot, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.19, 0.0)))
			_append_prim_to_st(st_halo, c_halo, Transform3D(Basis(Vector3.RIGHT, 0.42), Vector3.ZERO))
			orb_mat.albedo_color = Color(0.36, 0.14, 0.72)
			orb_mat.emission_enabled = true
			orb_mat.emission = Color(0.42, 0.12, 0.88)
			orb_mat.emission_energy_multiplier = 1.30
			orb_mat.roughness = 0.18
			orb_mat.metallic = 0.22
			# 2-surface reliquary crystal (surface 0 = deep jewel amethyst, surface 1 = tarnished-brass gimbal ring — 0 extra MIs!)
			orb_mi.mesh = _commit_multi_surface([[st_cry, orb_mat], [st_halo, _mats.get("brass")]])
			orb_mi.position.y = 1.44
		else:
			var st_crn := SurfaceTool.new(); st_crn.begin(Mesh.PRIMITIVE_TRIANGLES)
			var cr_band := TorusMesh.new(); cr_band.inner_radius = 0.26; cr_band.outer_radius = 0.36; cr_band.rings = 20; cr_band.ring_segments = 8
			_append_prim_to_st(st_crn, cr_band, Transform3D(Basis.IDENTITY, Vector3.ZERO))
			var cr_spire := CylinderMesh.new(); cr_spire.top_radius = 0.01; cr_spire.bottom_radius = 0.065; cr_spire.height = 0.28; cr_spire.radial_segments = 6; cr_spire.rings = 1
			for si_c in range(6):
				var ca: float = float(si_c) * TAU / 6.0
				_append_prim_to_st(st_crn, cr_spire, Transform3D(Basis.IDENTITY, Vector3(cos(ca) * 0.31, 0.15, sin(ca) * 0.31)))
			orb_mi.mesh = st_crn.commit()
			orb_mi.position.y = 1.36
			orb_mat.albedo_color = Color(1.0, 0.84, 0.26)
			orb_mat.emission_enabled = true
			orb_mat.emission = Color(1.0, 0.76, 0.18)
			orb_mat.emission_energy_multiplier = 2.8
			orb_mat.metallic = 0.90
			orb_mat.roughness = 0.20
			orb_mi.material_override = orb_mat
		orb_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body_s.add_child(orb_mi)
		_mounted_props[eid] = {
			"mount": mount_s,
			"prop_rig3d": null,
			"prop_root": body_s,
			"shadow_disc": null,
			"shadow_radius": sh_rad_s,
			"orig_scale": Vector3.ONE,
			"braz_flame": null,
			"is_brazier": false,
			"shrine_orb": orb_mi,
			"shrine_mat": orb_mat,
		}

func _unmount_all_entities_to_2d() -> void:
	for eid in _mounted_actors.keys():
		var d: Dictionary = _mounted_actors[eid]
		var rig: Variant = d.get("rig3d")
		var rr: Variant = d.get("rig_root")
		var mount: Variant = d.get("mount")
		if is_instance_valid(rig) and is_instance_valid(rr):
			var rig_vp := rig as SubViewport
			_set_visual_layers_recursive(rr as Node3D, 1)
			(rr as Node3D).reparent(rig_vp, false)
			(rr as Node3D).position = Vector3.ZERO
			(rr as Node3D).scale = d.get("orig_scale", Vector3.ONE)
			var orig_sz: Vector2i = d.get("orig_vp_size", Vector2i(256, 256) if eid == "player" else Vector2i(192, 192))
			if orig_sz.x > 2 and orig_sz.y > 2:
				rig_vp.size = orig_sz
			_set_subviewport_lights_visible(rig_vp, true)
			rig_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if eid == "player" else SubViewport.UPDATE_ONCE
			if "suppress_local_lantern_light" in rig:
				rig.set("suppress_local_lantern_light", false)
			if rig.has_method("set_lantern_lit"):
				rig.call("set_lantern_lit", m.lantern_lit if m != null else true)
		if is_instance_valid(mount):
			(mount as Node).queue_free()
	_mounted_actors.clear()

	for eid in _mounted_props.keys():
		var d: Dictionary = _mounted_props[eid]
		var prig: Variant = d.get("prop_rig3d")
		var pr: Variant = d.get("prop_root")
		var mount_p: Variant = d.get("mount")
		if is_instance_valid(prig) and is_instance_valid(pr):
			(pr as Node3D).reparent(prig as SubViewport, false)
			(pr as Node3D).position = Vector3.ZERO
			(pr as Node3D).scale = d.get("orig_scale", Vector3.ONE)
			if prig.has_method("set_mounted_in_3d"):
				prig.call("set_mounted_in_3d", false)
			else:
				_set_subviewport_lights_visible(prig as SubViewport, true)
				(prig as SubViewport).render_target_update_mode = SubViewport.UPDATE_ONCE
		if is_instance_valid(mount_p):
			(mount_p as Node).queue_free()
	_mounted_props.clear()
	if _entity_shadow_mmi != null and _entity_shadow_mmi.multimesh != null:
		_entity_shadow_mmi.multimesh.visible_instance_count = 0
	if _brazier_flame_mmi != null and _brazier_flame_mmi.multimesh != null:
		_brazier_flame_mmi.multimesh.visible_instance_count = 0
	if _brazier_smoke_mmi != null and _brazier_smoke_mmi.multimesh != null:
		_brazier_smoke_mmi.multimesh.visible_instance_count = 0
	if _vfx_sparks_mmi != null and _vfx_sparks_mmi.multimesh != null:
		_vfx_sparks_mmi.multimesh.visible_instance_count = 0
	if _vfx_embers_mmi != null and _vfx_embers_mmi.multimesh != null:
		_vfx_embers_mmi.multimesh.visible_instance_count = 0
	if _vfx_debris_stone_mmi != null and _vfx_debris_stone_mmi.multimesh != null:
		_vfx_debris_stone_mmi.multimesh.visible_instance_count = 0
	if _vfx_debris_wood_mmi != null and _vfx_debris_wood_mmi.multimesh != null:
		_vfx_debris_wood_mmi.multimesh.visible_instance_count = 0

func _build_chandeliers_3d() -> void:
	if m == null:
		return
	var is_foundry_ch: bool = _current_chapter() >= 5
	# Shared cached chandelier/ladle sub-materials (zero per-chandelier StandardMaterial3D.new() allocations!)
	if not _mats.has("ladle_firebrick"):
		var brick_m := StandardMaterial3D.new()
		brick_m.albedo_color = Color(0.28, 0.13, 0.09)
		brick_m.roughness = 0.88
		_mats["ladle_firebrick"] = brick_m
	if not _mats.has("ladle_molten"):
		var mol_m := StandardMaterial3D.new()
		mol_m.albedo_color = Color(1.0, 0.88, 0.52)
		mol_m.emission_enabled = true
		mol_m.emission = Color(1.0, 0.52, 0.12)
		mol_m.emission_energy_multiplier = 3.2
		mol_m.roughness = 0.24
		_mats["ladle_molten"] = mol_m
	if not _mats.has("chandelier_candle"):
		var cnd_m := StandardMaterial3D.new()
		cnd_m.albedo_color = Color(1.0, 0.84, 0.42)
		cnd_m.emission_enabled = true
		cnd_m.emission = Color(1.0, 0.65, 0.18)
		cnd_m.emission_energy_multiplier = 3.2
		_mats["chandelier_candle"] = cnd_m

	for ci in range(m.chandeliers.size()):
		var ch: Dictionary = m.chandeliers[ci]
		var cp: Vector2i = ch["pos"]
		var wp: Vector2i = ch["winch_pos"]
		var cy: float = Builder.elev_to_y(int(m.elevation.get(cp, 1)))
		var wy: float = Builder.elev_to_y(int(m.elevation.get(wp, 1)))
		var root := Node3D.new()
		root.name = ("MoltenLadle3D_%d" % ci) if is_foundry_ch else ("Chandelier3D_%d" % ci)
		if chandeliers_root != null:
			chandeliers_root.add_child(root)
		else:
			level_root.add_child(root)

		var pivot_pos := Vector3((float(cp.x) + 0.5) * TILE_3D, cy + 5.6, (float(cp.y) + 0.5) * TILE_3D)
		var winch_pos_3d := Vector3((float(wp.x) + 0.5) * TILE_3D, wy, (float(wp.y) + 0.5) * TILE_3D)
		var pivot := Node3D.new()
		pivot.position = pivot_pos
		root.add_child(pivot)

		var chain: Node3D = null
		var ring_node := Node3D.new()
		ring_node.position = Vector3(0.0, -1.65, 0.0)
		pivot.add_child(ring_node)
		var candle_nodes: Array = []

		if is_foundry_ch:
			# 1. Batched Static Overhead Gantry Trolley + Floor Crane-Brake Lever Stand (1 single multi-surface draw call, Layer 2!)
			var st_stat_i := SurfaceTool.new(); st_stat_i.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_stat_b := SurfaceTool.new(); st_stat_b.begin(Mesh.PRIMITIVE_TRIANGLES)
			var tr_bm := BoxMesh.new(); tr_bm.size = Vector3(1.74, 0.28, 0.62)
			_append_prim_to_st(st_stat_i, tr_bm, Transform3D(Basis.IDENTITY, pivot_pos + Vector3(0.0, 0.14, 0.0)))
			var tr_fm := BoxMesh.new(); tr_fm.size = Vector3(1.86, 0.10, 0.74)
			_append_prim_to_st(st_stat_i, tr_fm, Transform3D(Basis.IDENTITY, pivot_pos + Vector3(0.0, 0.30, 0.0)))
			var tr_dm := CylinderMesh.new(); tr_dm.top_radius = 0.16; tr_dm.bottom_radius = 0.16; tr_dm.height = 1.60; tr_dm.radial_segments = 10; tr_dm.rings = 1
			_append_prim_to_st(st_stat_b, tr_dm, Transform3D(Basis(Vector3.BACK, PI * 0.5), pivot_pos + Vector3(0.0, 0.02, 0.0)))
			var fbm := BoxMesh.new(); fbm.size = Vector3(0.62, 0.18, 0.62)
			_append_prim_to_st(st_stat_i, fbm, Transform3D(Basis.IDENTITY, winch_pos_3d + Vector3(0.0, 0.09, 0.0)))
			var fhm := BoxMesh.new(); fhm.size = Vector3(0.42, 0.74, 0.36)
			_append_prim_to_st(st_stat_i, fhm, Transform3D(Basis.IDENTITY, winch_pos_3d + Vector3(0.0, 0.54, 0.0)))
			var flm := CylinderMesh.new(); flm.top_radius = 0.04; flm.bottom_radius = 0.048; flm.height = 0.84; flm.radial_segments = 8; flm.rings = 1
			_append_prim_to_st(st_stat_i, flm, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(26.0)), winch_pos_3d + Vector3(0.0, 0.96, 0.16)))
			var frm := CylinderMesh.new(); frm.top_radius = 0.24; frm.bottom_radius = 0.24; frm.height = 0.08; frm.radial_segments = 12; frm.rings = 1
			_append_prim_to_st(st_stat_b, frm, Transform3D(Basis(Vector3.BACK, PI * 0.5), winch_pos_3d + Vector3(0.22, 0.74, 0.0)))
			var fkm := SphereMesh.new(); fkm.radius = 0.09; fkm.height = 0.18; fkm.radial_segments = 8; fkm.rings = 6
			_append_prim_to_st(st_stat_b, fkm, Transform3D(Basis.IDENTITY, winch_pos_3d + Vector3(0.0, 1.33, 0.34)))
			var static_rig_mi := MeshInstance3D.new()
			static_rig_mi.name = "LadleStaticRig"
			static_rig_mi.mesh = _commit_multi_surface([[st_stat_i, _mats["iron"]], [st_stat_b, _mats["brass"]]])
			static_rig_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			static_rig_mi.layers = 2
			root.add_child(static_rig_mi)

			# 2. Batched Twin Steel Hoist Chains + Brass Shackles (1 multi-surface MI -> hides cleanly on drop!)
			var st_ch_i := SurfaceTool.new(); st_ch_i.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_ch_b := SurfaceTool.new(); st_ch_b.begin(Mesh.PRIMITIVE_TRIANGLES)
			var hcmesh := CylinderMesh.new(); hcmesh.top_radius = 0.042; hcmesh.bottom_radius = 0.042; hcmesh.height = 1.48; hcmesh.radial_segments = 8; hcmesh.rings = 1
			var shackle_m := BoxMesh.new(); shackle_m.size = Vector3(0.12, 0.16, 0.14)
			for side_x in [-0.76, 0.76]:
				_append_prim_to_st(st_ch_i, hcmesh, Transform3D(Basis.IDENTITY, Vector3(side_x, -0.74, 0.0)))
				_append_prim_to_st(st_ch_b, shackle_m, Transform3D(Basis.IDENTITY, Vector3(side_x, -1.42, 0.0)))
			var chain_mi := MeshInstance3D.new()
			chain_mi.name = "LadleChains"
			chain_mi.mesh = _commit_multi_surface([[st_ch_i, _mats["iron"]], [st_ch_b, _mats["brass"]]])
			chain_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(chain_mi)
			chain = chain_mi

			# 3. Batched Hammered-Iron Firebrick-Lined Smelter Ladle Pot + Brass Lip + Molten Surface (1 multi-surface MI!)
			var st_pot_i := SurfaceTool.new(); st_pot_i.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_pot_br := SurfaceTool.new(); st_pot_br.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_pot_b := SurfaceTool.new(); st_pot_b.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_pot_m := SurfaceTool.new(); st_pot_m.begin(Mesh.PRIMITIVE_TRIANGLES)
			var pot_cm := CylinderMesh.new(); pot_cm.top_radius = 0.68; pot_cm.bottom_radius = 0.50; pot_cm.height = 0.92; pot_cm.radial_segments = 16; pot_cm.rings = 1
			_append_prim_to_st(st_pot_i, pot_cm, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.28, 0.0)))
			var band_cm := CylinderMesh.new(); band_cm.top_radius = 0.65; band_cm.bottom_radius = 0.63; band_cm.height = 0.16; band_cm.radial_segments = 16; band_cm.rings = 1
			_append_prim_to_st(st_pot_i, band_cm, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.30, 0.0)))
			var trun_bm := BoxMesh.new(); trun_bm.size = Vector3(1.68, 0.16, 0.16)
			_append_prim_to_st(st_pot_i, trun_bm, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.32, 0.0)))
			var brick_cm := CylinderMesh.new(); brick_cm.top_radius = 0.59; brick_cm.bottom_radius = 0.54; brick_cm.height = 0.16; brick_cm.radial_segments = 14; brick_cm.rings = 1
			_append_prim_to_st(st_pot_br, brick_cm, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.68, 0.0)))
			var lip_tm := TorusMesh.new(); lip_tm.inner_radius = 0.58; lip_tm.outer_radius = 0.72; lip_tm.rings = 16; lip_tm.ring_segments = 8
			_append_prim_to_st(st_pot_b, lip_tm, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.72, 0.0)))
			var spout_bm := BoxMesh.new(); spout_bm.size = Vector3(0.32, 0.16, 0.34)
			_append_prim_to_st(st_pot_b, spout_bm, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(14.0)), Vector3(0.0, 0.70, 0.66)))
			var pool_cm := CylinderMesh.new(); pool_cm.top_radius = 0.56; pool_cm.bottom_radius = 0.54; pool_cm.height = 0.06; pool_cm.radial_segments = 14; pool_cm.rings = 1
			_append_prim_to_st(st_pot_m, pool_cm, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.73, 0.0)))
			var ladle_mi := MeshInstance3D.new()
			ladle_mi.name = "LadlePotBody"
			ladle_mi.mesh = _commit_multi_surface([
				[st_pot_i, _mats["iron"]],
				[st_pot_br, _mats["ladle_firebrick"]],
				[st_pot_b, _mats["brass"]],
				[st_pot_m, _mats["ladle_molten"]],
			])
			ladle_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring_node.add_child(ladle_mi)

			# 4. Batched 4 Glowing Slag Drip Embers (1 single MI stored in candle_nodes -> hides cleanly when dropped!)
			var st_drp := SurfaceTool.new(); st_drp.begin(Mesh.PRIMITIVE_TRIANGLES)
			var sm_drip := SphereMesh.new(); sm_drip.radius = 0.075; sm_drip.height = 0.24; sm_drip.radial_segments = 8; sm_drip.rings = 6
			for dp_off in [
				Vector3(0.0, 0.44, 0.78),
				Vector3(0.46, 0.02, 0.22),
				Vector3(-0.44, -0.06, 0.26),
				Vector3(0.14, -0.18, -0.40),
			]:
				_append_prim_to_st(st_drp, sm_drip, Transform3D(Basis.IDENTITY, dp_off))
			var drips_mi := MeshInstance3D.new()
			drips_mi.name = "LadleSlagDrips"
			drips_mi.mesh = st_drp.commit()
			drips_mi.material_override = _mats["ladle_molten"]
			drips_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring_node.add_child(drips_mi)
			candle_nodes.append(drips_mi)
		else:
			# Ch. I-IV Baroque Cathedral Chandelier (100% preserved silhouette, batched candles + winch!)
			var ch_mi := MeshInstance3D.new()
			var cmesh := CylinderMesh.new()
			cmesh.top_radius = 0.04; cmesh.bottom_radius = 0.04; cmesh.height = 1.65; cmesh.radial_segments = 8; cmesh.rings = 1
			ch_mi.mesh = cmesh
			ch_mi.position = Vector3(0.0, -0.82, 0.0)
			ch_mi.material_override = _mats["iron"]
			ch_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pivot.add_child(ch_mi)
			chain = ch_mi

			var ch_glb_loaded: bool = false
			if ResourceLoader.exists("res://models/props/chandelier_body.glb"):
				var ch_pk := load("res://models/props/chandelier_body.glb") as PackedScene
				if ch_pk != null:
					var ch_inst := ch_pk.instantiate() as Node3D
					if ch_inst != null:
						ch_inst.position = Vector3(0.0, -2.06, 0.0)
						ch_inst.scale = Vector3(1.18, 1.18, 1.18)
						_disable_shadows_recursive(ch_inst)
						ring_node.add_child(ch_inst)
						ch_glb_loaded = true
			if not ch_glb_loaded:
				var ring_mi := MeshInstance3D.new()
				var tm := TorusMesh.new()
				tm.inner_radius = 0.88; tm.outer_radius = 1.02; tm.rings = 16; tm.ring_segments = 8
				ring_mi.mesh = tm
				ring_mi.material_override = _mats["iron"]
				ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				ring_node.add_child(ring_mi)

			# Batched 6 glowing cathedral candle flames (1 single MI stored in candle_nodes!)
			var st_cnd := SurfaceTool.new(); st_cnd.begin(Mesh.PRIMITIVE_TRIANGLES)
			var sm_candle := SphereMesh.new(); sm_candle.radius = 0.095; sm_candle.height = 0.24; sm_candle.radial_segments = 8; sm_candle.rings = 6
			var c_rad: float = 0.34 if ch_glb_loaded else 0.94
			var c_y: float = -1.24 if ch_glb_loaded else 0.22
			for k in range(6):
				var ang: float = float(k) * TAU / 6.0
				_append_prim_to_st(st_cnd, sm_candle, Transform3D(Basis.IDENTITY, Vector3(cos(ang) * c_rad, c_y, sin(ang) * c_rad)))
			var candles_mi := MeshInstance3D.new()
			candles_mi.mesh = st_cnd.commit()
			candles_mi.material_override = _mats["chandelier_candle"]
			candles_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring_node.add_child(candles_mi)
			candle_nodes.append(candles_mi)

			# Batched Floor Winch Stand (1 single multi-surface MI, Layer 2, non-shadow-casting!)
			var st_w_oak := SurfaceTool.new(); st_w_oak.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_w_brs := SurfaceTool.new(); st_w_brs.begin(Mesh.PRIMITIVE_TRIANGLES)
			var wm := BoxMesh.new(); wm.size = Vector3(0.48, 0.82, 0.48)
			_append_prim_to_st(st_w_oak, wm, Transform3D(Basis.IDENTITY, winch_pos_3d + Vector3(0.0, 0.41, 0.0)))
			var wt := TorusMesh.new(); wt.inner_radius = 0.22; wt.outer_radius = 0.30; wt.rings = 14; wt.ring_segments = 8
			_append_prim_to_st(st_w_brs, wt, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), winch_pos_3d + Vector3(0.0, 0.72, 0.28)))
			var winch_mi := MeshInstance3D.new()
			winch_mi.mesh = _commit_multi_surface([[st_w_oak, _mats["wood_oak"]], [st_w_brs, _mats["brass"]]])
			winch_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			winch_mi.layers = 2
			root.add_child(winch_mi)

		_chandelier_3d.append({
			"idx": ci,
			"root": root,
			"pivot": pivot,
			"ring": ring_node,
			"chain": chain,
			"candles": candle_nodes,
			"base_y": cy,
			"dropped": bool(ch.get("dropped", false)),
			"drop_t": 1.0 if bool(ch.get("dropped", false)) else 0.0,
		})

# ==============================================================================
# Per-Frame 60 FPS Sync Loop (Camera, Actors, Props, Surfaces, Lights & Micro-HUD)
# ==============================================================================

func step(delta: float) -> void:
	if not active or m == null:
		return
	_time += delta
	if _overstoke_fx_timer > 0.0:
		_overstoke_fx_timer = maxf(0.0, _overstoke_fx_timer - delta)
	# 0. Coalesced Architecture Chunk Rebuilds, Carpet Burn Texture & One-Shot PSO Warmup Cleanup!
	if not _dirty_arch_tiles.is_empty():
		flush_dirty_arch_chunks()
	if _carpet_burn_dirty:
		_carpet_burn_dirty = false
		sync_carpet_burn_texture()
	if _pso_warmup_root != null:
		_step_pso_warmup()

	# 1. Update global world shader uniforms (Hero cutaway position + Establishing Pan reveal!)
	var hero_w2: Vector2 = m.player_ent.get("wpos", Vector2(144.0, 144.0))
	var hero_y3: float = sample_height_3d(hero_w2)
	var hero_air_s: bool = bool(m.player_ent.get("platform_jump_active", false)) or (m.realtime != null and m.realtime.is_player_airborne())
	if str(m.player_ent.get("platform_id", "")) != "":
		hero_y3 = float(m.player_ent.get("platform_base_y3", hero_y3))
	elif hero_air_s and _is_wpos_over_chasm_3d(hero_w2, m.player_ent.get("pos", Vector2i(-1, -1))):
		hero_y3 = float(m.player_ent.get("platform_jump_y3", hero_y3))
	var hero_3d := Vector3(hero_w2.x * SCALE_2D_TO_3D, hero_y3, hero_w2.y * SCALE_2D_TO_3D)
	var pan_val: float = 1.0 if (m.intro_pan_active or (m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing)) else 0.0
	if m.intro_pan_active != _last_intro_pan_vis:
		_last_intro_pan_vis = m.intro_pan_active
		_static_fov_vis_dirty = true
	for sm in _cutaway_shader_mats:
		sm.set_shader_parameter("hero_world_pos", hero_3d)
	if absf(pan_val - _last_pan_reveal) > 0.001:
		_last_pan_reveal = pan_val
		for fm in _fov_shader_mats:
			fm.set_shader_parameter("pan_reveal", pan_val)

	# 2. Smooth 3D Camera Tracking (follows gameplay, Establishing Pan, Boss Spotlight, Shake & Focus Zoom!)
	_update_camera_3d(delta)

	# 3. Sync Actors, Interactive Props, Doors, Bridges, Cracked Walls, Hazards, Chandeliers & Projectiles
	_sync_entities_3d(delta)
	_sync_dynamic_architecture_3d(delta)
	_sync_projectiles_3d()

	# 4. Sync Elemental 3D Surfaces (Water, Oil, Ice, Acid, Fire, Air Clouds), Waterfalls & Live GPU Navier-Stokes Solver!
	_sync_surfaces_3d(delta)
	_sync_waterfalls_3d()
	_step_water_ns_sim(delta)
	if _mats.has("water") and (_mats["water"] is ShaderMaterial):
		var wmat_live := _mats["water"] as ShaderMaterial
		if not m.electrified_water_timers.is_empty():
			var max_et: float = 0.0
			for et_v in m.electrified_water_timers.values():
				max_et = maxf(max_et, float(et_v))
			var elec_amp: float = clampf(max_et / 0.45, 0.35, 1.0) * (0.78 + 0.22 * sin(_time * 24.0))
			wmat_live.set_shader_parameter("electrified", elec_amp)
		elif _ns_elec_tween == null or not is_instance_valid(_ns_elec_tween) or not _ns_elec_tween.is_running():
			wmat_live.set_shader_parameter("electrified", 0.0)

	# 5. Update Hero Lantern + 8-Slot Dynamic OmniLight3D Pool + Volumetric Gas Atmosphere + Atmospheric Motes + Live Portrait Dungeon Bokeh Feed
	_update_lights_3d(delta, hero_3d)
	_update_gas_atmosphere_3d(delta, hero_3d)
	_update_motes_3d(delta)
	_update_portrait_backdrop_cam_3d(hero_3d, delta)

	# 6. Update 3D Floor Aim Reticle, Kick Force-Chevron Ribbon, Stasis Vector Arrows, Danger Rings, Sparks, Debris & Dust
	_update_reticles_3d(delta)
	_sync_stasis_arrows_3d(delta)
	_sync_danger_telegraphs_3d()
	_sync_brute_charge_telegraphs_3d(delta)
	_update_sparks_3d(delta)
	_update_fire_embers_3d(delta)
	_update_scorch_decals_3d(delta)
	_update_napalm_globs_3d(delta)
	_update_debris_3d(delta)
	_update_skid_dust_3d(delta)
	_update_foundry_fx_3d(delta)
	_update_popups_3d(delta)
	if _overlay_ctrl != null and is_instance_valid(_overlay_ctrl):
		_overlay_ctrl.queue_redraw()

func _channel_vec(ch: int) -> Vector4:
	match ch:
		BaseMaterial3D.TEXTURE_CHANNEL_RED: return Vector4(1.0, 0.0, 0.0, 0.0)
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN: return Vector4(0.0, 1.0, 0.0, 0.0)
		BaseMaterial3D.TEXTURE_CHANNEL_BLUE: return Vector4(0.0, 0.0, 1.0, 0.0)
		BaseMaterial3D.TEXTURE_CHANNEL_ALPHA: return Vector4(0.0, 0.0, 0.0, 1.0)
	return Vector4(0.0, 1.0, 0.0, 0.0)

func _make_grounded_shader_mat(src: StandardMaterial3D, tint: Color, grime_str: float, use_world_y: bool, base_y: float) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = _grounded_pbr_shader
	var c := Color(src.albedo_color.r * tint.r, src.albedo_color.g * tint.g, src.albedo_color.b * tint.b, 1.0)
	sm.set_shader_parameter("albedo_color", c)
	if src.albedo_texture != null:
		sm.set_shader_parameter("albedo_tex", src.albedo_texture)
		sm.set_shader_parameter("has_albedo_tex", true)
	if src.normal_enabled and src.normal_texture != null:
		sm.set_shader_parameter("normal_tex", src.normal_texture)
		sm.set_shader_parameter("has_normal_tex", true)
		sm.set_shader_parameter("normal_scale", src.normal_scale)
	sm.set_shader_parameter("roughness_val", clampf(src.roughness, 0.14, 0.98))
	if src.roughness_texture != null:
		sm.set_shader_parameter("rough_tex", src.roughness_texture)
		sm.set_shader_parameter("has_rough_tex", true)
		sm.set_shader_parameter("rough_channel", _channel_vec(src.roughness_texture_channel))
	sm.set_shader_parameter("metallic_val", clampf(src.metallic, 0.0, 1.0))
	if src.metallic_texture != null:
		sm.set_shader_parameter("metal_tex", src.metallic_texture)
		sm.set_shader_parameter("has_metal_tex", true)
		sm.set_shader_parameter("metal_channel", _channel_vec(src.metallic_texture_channel))
	if src.ao_texture != null:
		sm.set_shader_parameter("use_ao_tex", true)
		sm.set_shader_parameter("ao_tex", src.ao_texture)
		sm.set_shader_parameter("ao_channel", _channel_vec(src.ao_texture_channel))
		sm.set_shader_parameter("ao_strength", clampf(src.ao_light_affect if src.ao_light_affect > 0.01 else 0.85, 0.25, 1.0))
	if src.emission_enabled:
		sm.set_shader_parameter("emission_color", Vector3(src.emission.r, src.emission.g, src.emission.b))
		sm.set_shader_parameter("emission_energy", src.emission_energy_multiplier)
		if src.emission_texture != null:
			sm.set_shader_parameter("emission_tex", src.emission_texture)
			sm.set_shader_parameter("has_emission_tex", true)
	var is_foundry_g: bool = _current_chapter() >= 5
	sm.set_shader_parameter("grime_tint", Color(0.042, 0.038, 0.040) if is_foundry_g else Color(0.075, 0.088, 0.078))
	sm.set_shader_parameter("grime_strength", grime_str)
	sm.set_shader_parameter("use_world_base_y", use_world_y)
	sm.set_shader_parameter("base_world_y", base_y)
	sm.set_shader_parameter("rim_strength", 0.16 if is_foundry_g else 0.13)
	sm.set_shader_parameter("rim_color", Color(0.96, 0.54, 0.22) if is_foundry_g else Color(0.74, 0.64, 0.52))
	sm.set_meta("_d3_grounded", true)
	return sm

func _tune_prism_mirror_material(node: Node) -> void:
	# Preserves deep faceted dark-sapphire crystal & blackened Gothic bezel under Forward+ AgX exposure
	# while keeping StandardMaterial3D intact for PropRig3D.set_powered()!
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(si)
				if mat is StandardMaterial3D:
					var dup: StandardMaterial3D = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup.albedo_color = Color(0.56, 0.64, 0.80)
					dup.roughness = maxf(dup.roughness, 0.28)
					if dup.emission_enabled:
						dup.emission = Color(0.18, 0.62, 0.98)
						dup.emission_energy_multiplier = 0.55
					mi.set_surface_override_material(si, dup)
	for ch in node.get_children():
		_tune_prism_mirror_material(ch)

func _apply_grounded_pbr_to_tree(node: Node, tint: Color, grime_str: float, use_world_y: bool, base_y: float, skip_node: Node = null) -> void:
	if node == null or node == skip_node:
		return
	if _grounded_pbr_shader == null:
		_tint_prop_3d_materials(node, tint)
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.material_override is StandardMaterial3D:
			var sm_o := mi.material_override as StandardMaterial3D
			if sm_o.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and sm_o.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
				mi.material_override = _make_grounded_shader_mat(sm_o, tint, grime_str, use_world_y, base_y)
		elif mi.material_override == null and mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(si)
				if mat is StandardMaterial3D:
					var sm2 := mat as StandardMaterial3D
					if sm2.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and sm2.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
						mi.set_surface_override_material(si, _make_grounded_shader_mat(sm2, tint, grime_str, use_world_y, base_y))
	for ch in node.get_children():
		_apply_grounded_pbr_to_tree(ch, tint, grime_str, use_world_y, base_y, skip_node)

func _tint_prop_3d_materials(node: Node, tint: Color) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.material_override is StandardMaterial3D:
			var sm: StandardMaterial3D = mi.material_override as StandardMaterial3D
			if not sm.get_meta("_d3_tinted", false):
				sm.albedo_color = Color(sm.albedo_color.r * tint.r, sm.albedo_color.g * tint.g, sm.albedo_color.b * tint.b, sm.albedo_color.a)
				sm.roughness = maxf(sm.roughness, 0.68)
				sm.set_meta("_d3_tinted", true)
		elif mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(si)
				if mat is StandardMaterial3D:
					var sm2: StandardMaterial3D = mat as StandardMaterial3D
					if not sm2.get_meta("_d3_tinted", false):
						var dup: StandardMaterial3D = sm2.duplicate() as StandardMaterial3D
						dup.albedo_color = Color(dup.albedo_color.r * tint.r, dup.albedo_color.g * tint.g, dup.albedo_color.b * tint.b, dup.albedo_color.a)
						dup.roughness = maxf(dup.roughness, 0.68)
						dup.set_meta("_d3_tinted", true)
						mi.set_surface_override_material(si, dup)
	for ch in node.get_children():
		_tint_prop_3d_materials(ch, tint)

func _zoom_to_cam_dist(zoom_val: float) -> float:
	# Maps Main's 2D zoom (0.42 editor overview .. 0.84 wide pan .. 1.45 gameplay .. 1.65 boss close-up) to 3D dolly distance!
	var is_mm_ed: bool = (m != null and m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing)
	var z: float = clampf(zoom_val, 0.34 if is_mm_ed else 0.55, 2.2)
	return clampf(30.8 / z, 15.5, 96.0 if is_mm_ed else 48.0)

func add_camera_punch_3d(dir_2d: Vector2, strength: float = 0.30) -> void:
	if not active:
		return
	var d2: Vector2 = dir_2d.normalized() if dir_2d.length_squared() > 0.0001 else Vector2(0.0, 1.0)
	var imp := Vector3(d2.x * strength, -strength * 0.22, d2.y * strength)
	_cam_punch_3d = (_cam_punch_3d + imp).limit_length(0.95)

func _update_camera_3d(delta: float) -> void:
	if cam3d == null or m == null or m.cam == null:
		return
	var is_mm_edit: bool = (m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing)
	var target_2d: Vector2 = m.cam.position if is_mm_edit else (m.cam.position + m.cam.offset)
	# Undo 2D elevation pixel bias so 3D target stays cleanly locked on actual (X, Z) floor!
	var focus_y: float = 1.15
	if not is_mm_edit and not m.intro_pan_active and not m.player_ent.is_empty():
		var pw: Vector2 = m.player_ent.get("wpos", target_2d)
		var pey: float = float(m.player_ent.get("visual_elev_y", 0.0))
		target_2d.y -= pey
		var cam_hy: float = sample_height_3d(pw)
		var cam_air: bool = bool(m.player_ent.get("platform_jump_active", false)) or (m.realtime != null and m.realtime.is_player_airborne())
		if str(m.player_ent.get("platform_id", "")) != "":
			cam_hy = float(m.player_ent.get("platform_base_y3", cam_hy)) + float(m.player_ent.get("platform_deck_z", 0.0))
		elif cam_air and _is_wpos_over_chasm_3d(pw, m.player_ent.get("pos", Vector2i(-1, -1))):
			cam_hy = float(m.player_ent.get("platform_jump_y3", cam_hy))
		focus_y = cam_hy + 0.85
		_intro_focus_y_init = false
	elif is_mm_edit:
		focus_y = clampf(sample_height_3d(target_2d) + 0.55, 1.15, 5.15)
		_intro_focus_y_init = false
	else:
		var pan_target_y: float = sample_height_3d(target_2d) + 0.65
		if not _intro_focus_y_init:
			_intro_focus_y = pan_target_y
			_intro_focus_y_init = true
		else:
			_intro_focus_y = lerpf(_intro_focus_y, pan_target_y, minf(1.0, delta * 5.5))
		focus_y = _intro_focus_y

	var goal_lookahead := Vector3.ZERO
	var goal_breath_dist: float = 0.0
	var goal_breath_pitch: float = 0.0
	var goal_overlook: float = 0.0
	var modal_up: bool = (m.modal_overlay != null and m.modal_overlay.visible)
	if not is_mm_edit and not m.intro_pan_active and not modal_up and not m.player_ent.is_empty():
		var hp_ov: Vector2i = m.player_ent.get("pos", Vector2i(-1, -1))
		if hp_ov.x >= 0 and hp_ov.y >= 0 and not m.chasms.has(hp_ov):
			var h_ev: int = int(m.elevation.get(hp_ov, 1))
			if h_ev >= 2:
				var blocked_s: bool = false
				const OVERLOOK_W := [0.0, 1.0, 0.80, 0.56, 0.38]
				for sy_off in [1, 2, 3, 4]:
					var sp_ov := Vector2i(hp_ov.x, hp_ov.y + sy_off)
					if sp_ov.y >= m.map_h or m.walls.has(sp_ov):
						blocked_s = true
						break
					if m.chasms.has(sp_ov):
						goal_overlook = OVERLOOK_W[sy_off]
						break
					var s_ev: int = int(m.elevation.get(sp_ov, h_ev))
					if h_ev - s_ev >= 2:
						goal_overlook = OVERLOOK_W[sy_off]
						break
				if goal_overlook <= 0.0 and not blocked_s:
					for dx_ov in [-1, 1]:
						var dp_ov := Vector2i(hp_ov.x + dx_ov, hp_ov.y + 1)
						if dp_ov.x >= 0 and dp_ov.x < m.map_w and dp_ov.y < m.map_h and not m.walls.has(dp_ov):
							if m.chasms.has(dp_ov) or (h_ev - int(m.elevation.get(dp_ov, h_ev))) >= 2:
								goal_overlook = 0.65
								break
	_cam_overlook_blend = lerpf(_cam_overlook_blend, goal_overlook, minf(1.0, delta * 3.2))
	_cam_overlook_dist = _cam_overlook_blend * 2.6
	_cam_overlook_pitch = -_cam_overlook_blend * 2.8
	_cam_overlook_look_z = _cam_overlook_blend * 0.8

	if not is_mm_edit and not m.intro_pan_active and not modal_up and not m.player_ent.is_empty() and m.realtime != null:
		var rt_c = m.realtime
		var ad_c: Vector2 = rt_c.aim_dir
		var pv_c: Vector2 = m.player_ent.get("vel", Vector2.ZERO)
		var lead_2d: Vector2 = ad_c * 0.65 + (pv_c * 0.0024).limit_length(0.55)
		lead_2d = lead_2d.limit_length(1.10)
		goal_lookahead = Vector3(lead_2d.x, 0.0, lead_2d.y + _cam_overlook_look_z)
		if rt_c.focus_active:
			goal_breath_dist = -1.45
			goal_breath_pitch = -2.0
		elif rt_c.is_player_airborne():
			goal_breath_dist = 0.30
			goal_breath_pitch = 0.35
	else:
		goal_lookahead.z += _cam_overlook_look_z
	_cam_lookahead_3d = _cam_lookahead_3d.lerp(goal_lookahead, minf(1.0, delta * 4.6))
	_cam_breath_dist = lerpf(_cam_breath_dist, goal_breath_dist, minf(1.0, delta * 6.5))
	_cam_breath_pitch = lerpf(_cam_breath_pitch, goal_breath_pitch, minf(1.0, delta * 6.5))

	var goal_3d := Vector3(target_2d.x * SCALE_2D_TO_3D, focus_y, target_2d.y * SCALE_2D_TO_3D) + _cam_lookahead_3d
	var lerp_rate: float = minf(1.0, delta * (14.0 if not m.intro_pan_active else 9.0))
	_cam_focus_3d = _cam_focus_3d.lerp(goal_3d, lerp_rate)
	_cam_punch_3d = _cam_punch_3d.lerp(Vector3.ZERO, minf(1.0, delta * 14.0))

	var goal_dist: float = _zoom_to_cam_dist(m.cam.zoom.x) + _cam_breath_dist + _cam_overlook_dist
	_cam_dist = lerpf(_cam_dist, goal_dist, minf(1.0, delta * 8.5))

	# Heroic angled 3D diorama camera pitch (39.5° gameplay + subtle Overlook Vista tilt & Chronos Focus breath!)
	var goal_pitch: float = (39.5 + _cam_breath_pitch + _cam_overlook_pitch) if not m.intro_pan_active else lerpf(45.5, 34.0, clampf((m.cam.zoom.x - 0.85) / 0.75, 0.0, 1.0))
	if is_mm_edit:
		goal_pitch = lerpf(58.0, 44.0, clampf((m.cam.zoom.x - 0.45) / 1.05, 0.0, 1.0))
	_cam_pitch_deg = lerpf(_cam_pitch_deg, goal_pitch, minf(1.0, delta * 5.0))

	var pitch_rad: float = deg_to_rad(_cam_pitch_deg)
	var cam_off := Vector3(0.0, sin(pitch_rad) * _cam_dist, cos(pitch_rad) * _cam_dist)
	cam3d.look_at_from_position(_cam_focus_3d + cam_off + _cam_punch_3d, _cam_focus_3d + _cam_punch_3d * 0.45, Vector3.UP)

	# Keep orthogonal real-time shadow frustum centered right around the camera focus for razor-crisp shadows!
	if key_light != null:
		key_light.position = _cam_focus_3d + Vector3(12.0, 22.0, 14.0)

func _sync_entities_3d(_delta: float) -> void:
	_live_ids_scratch.clear()
	var mm_sh: MultiMesh = _entity_shadow_mmi.multimesh if (_entity_shadow_mmi != null and is_instance_valid(_entity_shadow_mmi)) else null
	var mm_bf: MultiMesh = _brazier_flame_mmi.multimesh if (_brazier_flame_mmi != null and is_instance_valid(_brazier_flame_mmi)) else null
	var mm_bs: MultiMesh = _brazier_smoke_mmi.multimesh if (_brazier_smoke_mmi != null and is_instance_valid(_brazier_smoke_mmi)) else null
	var sh_idx: int = 0
	var bf_idx: int = 0
	var bs_idx: int = 0
	var p_w2_cached: Vector2 = m.player_ent.get("wpos", Vector2.ZERO) if not m.player_ent.is_empty() else Vector2.ZERO
	var has_p_w2: bool = not m.player_ent.is_empty()
	for e in m.entities:
		var eid: String = str(e.get("id", ""))
		if eid == "":
			continue
		_live_ids_scratch[eid] = true
		_ensure_entity_mounted(e)

		var alive: bool = int(e.get("hp", 1)) > 0
		var e_kind: Variant = e.get("kind")
		var is_vis: bool = m.intro_pan_active or m.is_entity_in_fov(e)
		if e_kind == "PROP" and not is_vis:
			is_vis = m.is_tile_known(e["pos"])
		if e_kind == "PLAYER":
			is_vis = true

		var sz_t: int = int(e.get("size_tiles", 1))
		var w2: Vector2 = e.get("wpos", m._grid_to_world(e["pos"]) + Vector2(float(sz_t - 1) * TILE_SIZE * 0.5, float(sz_t - 1) * TILE_SIZE * 0.5))
		var y3: float = sample_height_3d(w2)
		var over_chasm: bool = _is_wpos_over_chasm_3d(w2, e["pos"])
		var on_plat: bool = (str(e.get("platform_id", "")) != "")
		var plat_jump: bool = bool(e.get("platform_jump_active", false))
		var is_player_air: bool = (e_kind == "PLAYER") and (m.realtime != null and m.realtime.is_player_airborne())
		if on_plat:
			y3 = float(e.get("platform_base_y3", y3))
		elif (plat_jump or is_player_air) and over_chasm:
			y3 = float(e.get("platform_jump_y3", y3))
		else:
			# Add jump/vault/tumble vertical lift from 2D vis_root offset if dashing across a chasm or bouncing!
			var raw_vr: Variant = e.get("vis_root")
			if is_instance_valid(raw_vr):
				var vr_y: float = (raw_vr as Node2D).position.y
				var base_ey: float = float(e.get("visual_elev_y", m._elev_y_offset(m._get_elev(e["pos"]))))
				var extra_lift: float = clampf(-(vr_y - base_ey) * SCALE_2D_TO_3D * 1.15, -0.5, 2.2)
				y3 += extra_lift
		var pos3 := Vector3(w2.x * SCALE_2D_TO_3D, y3, w2.y * SCALE_2D_TO_3D)
		var hz_3d: float = maxf(0.0, float(e.get("height_z", 0.0)))
		var plat_deck_z: float = maxf(0.0, float(e.get("platform_deck_z", 0.0)))
		var air_z_ctx: float = maxf(0.0, float(e.get("air_above_deck_z", maxf(0.0, hz_3d - plat_deck_z)))) if on_plat else hz_3d
		var t_pitch: float = float(e.get("tumble_pitch", 0.0))
		var t_roll: float = float(e.get("tumble_roll", 0.0))

		if _mounted_actors.has(eid):
			var md: Dictionary = _mounted_actors[eid]
			var mount: Node3D = md["mount"] as Node3D
			var vis_alive: bool = alive and is_vis
			if is_instance_valid(mount):
				mount.visible = vis_alive
				mount.position = pos3
			var rig_v: Variant = md.get("rig3d")
			var rig_c: CharacterRig3D = (rig_v as CharacterRig3D) if (rig_v is CharacterRig3D and is_instance_valid(rig_v)) else null
			var rr_n: Variant = md.get("rig_root")
			if is_instance_valid(rr_n):
				var rn3 := rr_n as Node3D
				var mf_act: bool = (rig_c != null and rig_c.is_motion_foundation_active())
				var live_bank: float = rig_c.get_live_bank_rad() if (not mf_act and rig_c != null) else 0.0
				var live_lean: float = rig_c.get_live_lean_rad() if (not mf_act and rig_c != null) else 0.0
				rn3.position.y = hz_3d
				rn3.rotation.x = t_pitch + live_lean * 0.28
				rn3.rotation.z = t_roll * 0.55 + live_bank
			if vis_alive and mm_sh != null and sh_idx < ENTITY_SHADOW_CAP and (on_plat or not over_chasm):
				var sh_y: float = (pos3.y + plat_deck_z + 0.025) if on_plat else (pos3.y + 0.012)
				var ssc_a: float = clampf(1.0 - (air_z_ctx if on_plat else hz_3d) * 0.24, 0.42, 1.0)
				var rad_a: float = float(md.get("shadow_radius", 0.86)) * ssc_a
				mm_sh.set_instance_transform(sh_idx, Transform3D(Basis.from_scale(Vector3(rad_a, 1.0, rad_a)), Vector3(pos3.x, sh_y, pos3.z)))
				sh_idx += 1
			if rig_c != null:
				var is_player_e: bool = (e_kind == "PLAYER")
				var should_sleep: bool = (not is_player_e) and (not vis_alive)
				rig_c.set_rig_sleeping(should_sleep)
				if alive:
					rig_c.set_vitality_ratio(float(e.get("hp", 1)) / maxf(1.0, float(e.get("max_hp", 1))))
					if not should_sleep:
						var e_gp: Vector2i = e.get("pos", Vector2i.ZERO)
						var e_surf: String = str(m.surfaces.get(e_gp, ""))
						var lod_t: int = 0
						if not is_player_e:
							var dist_m: float = w2.distance_to(p_w2_cached if has_p_w2 else w2) * SCALE_2D_TO_3D
							lod_t = 1 if dist_m < 14.0 else 2
						var is_grnd: bool = (air_z_ctx <= 0.04) and ((not over_chasm) or on_plat)
						rig_c.set_world_motion_context(pos3, e_surf, lod_t, is_grnd)
				# Keep ALL hidden 2D-mode actor SubViewports disabled while 3D world renders rig_root directly!
				rig_c.render_target_update_mode = SubViewport.UPDATE_DISABLED
				if is_player_e:
					_update_hero_env_coupling_3d(rig_c, e, pos3, _delta)
		elif _mounted_props.has(eid):
			var pd: Dictionary = _mounted_props[eid]
			var mount_p: Node3D = pd["mount"] as Node3D
			var vis_alive_p: bool = alive and is_vis
			if is_instance_valid(mount_p):
				mount_p.visible = vis_alive_p
				mount_p.position = pos3
			var pk_p: String = str(e.get("prop_kind", ""))
			var pr_n: Variant = pd.get("prop_root")
			if is_instance_valid(pr_n):
				var pn3 := pr_n as Node3D
				var tip_dy: float = float(e.get("tipped_drop_y", 0.0)) if bool(e.get("tipped", false)) else 0.0
				pn3.position.y = hz_3d + tip_dy
				if pk_p != "BOULDER":
					pn3.rotation.x = t_pitch
					pn3.rotation.z = t_roll
			if vis_alive_p and mm_sh != null and sh_idx < ENTITY_SHADOW_CAP and (on_plat or not over_chasm):
				var psh_y: float = (pos3.y + plat_deck_z + 0.025) if on_plat else (pos3.y + 0.015)
				var pssc_p: float = clampf(1.0 - (air_z_ctx if on_plat else hz_3d) * 0.24, 0.42, 1.0)
				var prad_p: float = float(pd.get("shadow_radius", 0.66)) * pssc_p
				mm_sh.set_instance_transform(sh_idx, Transform3D(Basis.from_scale(Vector3(prad_p, 1.0, prad_p)), Vector3(pos3.x, psh_y, pos3.z)))
				sh_idx += 1
			if bool(pd.get("is_brazier", false)) and vis_alive_p and bool(e.get("lit", true)) and not bool(e.get("tipped", false)):
				var bfp := Vector3(pos3.x, pos3.y + 0.78 + hz_3d, pos3.z)
				if mm_bf != null and bf_idx + 1 < BRAZIER_FLAME_CAP:
					mm_bf.set_instance_transform(bf_idx, Transform3D(Basis.from_scale(Vector3(1.08, 1.38, 1.0)), bfp))
					bf_idx += 1
					mm_bf.set_instance_transform(bf_idx, Transform3D(Basis.from_scale(Vector3(0.8424, 1.1316, 1.0)), bfp + Vector3(0.1512, -0.0966, 0.09)))
					bf_idx += 1
				if mm_bs != null and bs_idx < BRAZIER_SMOKE_CAP:
					mm_bs.set_instance_transform(bs_idx, Transform3D(Basis.from_scale(Vector3(1.2096, 1.449, 1.0)), bfp + Vector3(-0.054, 0.7728, -0.06)))
					bs_idx += 1
			var sorb: Variant = pd.get("shrine_orb")
			var smat_o: StandardMaterial3D = pd.get("shrine_mat") as StandardMaterial3D
			if is_instance_valid(sorb) and smat_o != null:
				var is_used_sh: bool = bool(e.get("used", false))
				var orb_n := sorb as Node3D
				if is_used_sh:
					orb_n.position.y = 1.16
					smat_o.albedo_color = Color(0.24, 0.25, 0.30)
					smat_o.emission_enabled = false
				else:
					orb_n.position.y = (1.42 if pk_p == "SHRINE" else 1.32) + sin(_time * 2.4) * 0.08
					orb_n.rotation.y += _delta * 1.15
					smat_o.emission_enabled = true
			var prig: Variant = pd.get("prop_rig3d")
			if is_instance_valid(prig):
				var prig_vp := prig as SubViewport
				prig_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
				if not vis_alive_p:
					prig_vp.set_process(false)
				elif pk_p == "PRISM" or pk_p == "ARC_PYLON":
					prig_vp.set_process(true)

	if mm_sh != null:
		mm_sh.visible_instance_count = sh_idx
	if mm_bf != null:
		mm_bf.visible_instance_count = bf_idx
	if mm_bs != null:
		mm_bs.visible_instance_count = bs_idx

	# Clean up mounts for dead / removed entities (zero per-frame Array allocations on steady frames!)
	_stale_eids_scratch.clear()
	for eid in _mounted_actors.keys():
		if not _live_ids_scratch.has(eid):
			_stale_eids_scratch.append(str(eid))
	for seid in _stale_eids_scratch:
		var md: Dictionary = _mounted_actors[seid]
		if is_instance_valid(md.get("mount")):
			(md["mount"] as Node).queue_free()
		_mounted_actors.erase(seid)
	_stale_eids_scratch.clear()
	for eid in _mounted_props.keys():
		if not _live_ids_scratch.has(eid):
			_stale_eids_scratch.append(str(eid))
	for seid in _stale_eids_scratch:
		var pd: Dictionary = _mounted_props[seid]
		if is_instance_valid(pd.get("mount")):
			(pd["mount"] as Node).queue_free()
		_mounted_props.erase(seid)

func _update_hero_env_coupling_3d(rig: CharacterRig3D, ent: Dictionary, pos3: Vector3, delta: float) -> void:
	if rig == null or not is_instance_valid(rig) or m == null or not rig.has_method("set_env_coupling"):
		return
	var dt: float = maxf(0.004, delta)
	var gp: Vector2i = ent.get("pos", Vector2i.ZERO)
	# 1. Live Wet Boot/Hem + Living Chemistry Hazard Coupling (Oil Coat & Explosive Gas Haze!)
	var in_water: bool = (str(m.surfaces.get(gp, "")) == "WET") or m.wet_film.has(gp)
	if in_water:
		_hero_wet_level = minf(1.0, _hero_wet_level + dt * 2.8)
	else:
		_hero_wet_level = maxf(0.0, _hero_wet_level - dt * 0.28)
	var in_oil: bool = (str(m.surfaces.get(gp, "")) == "OIL") or m.oil_slick.has(gp) or m.oil_film.has(gp)
	if in_oil:
		_hero_oil_level = minf(1.0, _hero_oil_level + dt * 3.0)
	elif in_water:
		_hero_oil_level = maxf(0.0, _hero_oil_level - dt * 3.2)
	else:
		_hero_oil_level = maxf(0.0, _hero_oil_level - dt * 0.18)
	var in_gas: bool = false
	if m.air_gases.has(gp):
		var ag_c: Variant = m.air_gases[gp]
		if ag_c is Dictionary:
			var gk_d: String = str((ag_c as Dictionary).get("kind", ""))
			in_gas = (gk_d != "" and gk_d != "SMOKE")
		else:
			var gk_s: String = str(ag_c)
			in_gas = (gk_s != "" and gk_s != "SMOKE")
	if in_gas:
		_hero_gas_level = minf(1.0, _hero_gas_level + dt * 3.5)
	else:
		_hero_gas_level = maxf(0.0, _hero_gas_level - dt * 2.5)

	# 2. Live Firelight Grazing Rim Coupling (20 Hz tile/brazier/furnace scan + smooth 60 Hz lerp!)
	var gp_changed: bool = (gp != _hero_prev_gp)
	_hero_env_scan_accum += dt
	if _hero_env_scan_accum >= 0.05 or gp_changed:
		_hero_env_scan_accum = 0.0
		var target_fire: float = 0.0
		if not m.surfaces.is_empty() or not m.burning_oil_water.is_empty():
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var np := gp + Vector2i(dx, dy)
					if m.surfaces.get(np) == "BURNING" or m.burning_oil_water.has(np):
						var d2: float = float(dx * dx + dy * dy)
						target_fire = maxf(target_fire, clampf(1.0 - d2 / 7.5, 0.25, 1.0))
		if target_fire < 0.75:
			for bz in m.entities:
				if bz.get("kind") == "PROP" and str(bz.get("prop_kind", "")) == "BRAZIER" and bool(bz.get("lit", true)) and not bool(bz.get("tipped", false)):
					var bpos: Vector2i = bz.get("pos", Vector2i(-99, -99))
					var bd2: float = float((bpos.x - gp.x) * (bpos.x - gp.x) + (bpos.y - gp.y) * (bpos.y - gp.y))
					if bd2 <= 6.5:
						target_fire = maxf(target_fire, clampf(0.85 - bd2 / 9.0, 0.20, 0.85))
		# Include nearby Foundry Blast Furnaces & unquenched Molten Casting Beds so forge firelight rims the hero's armor/cloak!
		if target_fire < 0.95 and not _foundry_furnace_positions.is_empty():
			var bp_boost_c: float = lerpf(0.82, 1.12, _bellows_pulse)
			for fpos_c in _foundry_furnace_positions:
				var fdx_c: float = fpos_c.x - pos3.x
				var fdz_c: float = fpos_c.z - pos3.z
				var fd2_c: float = fdx_c * fdx_c + fdz_c * fdz_c
				if fd2_c <= 42.25: # <= 6.5m
					target_fire = maxf(target_fire, clampf((1.0 - fd2_c / 44.0) * 0.95 * bp_boost_c, 0.18, 1.0))
		if target_fire < 0.90:
			for cb_c in _level_data.get("casting_beds", []):
				var cool_c: float = float(cb_c.get("cool_t", 0.0))
				if cool_c >= 0.70:
					continue
				var cbp_c: Vector2i = cb_c.get("pos", Vector2i(-99, -99))
				var cdx_c: float = (float(cbp_c.x) + 0.5) * TILE_3D - pos3.x
				var cdz_c: float = (float(cbp_c.y) + 0.5) * TILE_3D - pos3.z
				var cd2_c: float = cdx_c * cdx_c + cdz_c * cdz_c
				if cd2_c <= 30.25: # <= 5.5m
					var heat_c: float = clampf(1.0 - cool_c, 0.0, 1.0)
					target_fire = maxf(target_fire, clampf((1.0 - cd2_c / 32.0) * 0.86 * heat_c, 0.15, 0.92))
		_hero_env_cached_fire = target_fire
	_hero_fire_glow = lerpf(_hero_fire_glow, _hero_env_cached_fire, clampf(dt * 6.5, 0.0, 1.0))

	# 3. Blast Soot Decay, Persistent Per-Floor Weathering (washes smoothly off in Water!) & Gale Wind Cloth/Hair Shear
	_hero_soot_level = maxf(0.0, _hero_soot_level - dt * 0.14)
	if in_water:
		_hero_floor_soot = maxf(0.0, _hero_floor_soot - 1.4 * dt)
		_hero_floor_grime = maxf(0.0, _hero_floor_grime - 1.4 * dt)
	else:
		if _hero_soot_level > 0.05:
			_hero_floor_soot = minf(0.68, _hero_floor_soot + _hero_soot_level * 0.22 * dt)
		var sf_here: Variant = m.surfaces.get(gp, "")
		if _hero_fire_glow > 0.25 or sf_here == "OIL" or sf_here == "ACID" or sf_here == "SMOKE":
			_hero_floor_grime = minf(0.60, _hero_floor_grime + 0.045 * dt)
	_hero_wind_world = _hero_wind_world.lerp(Vector3.ZERO, clampf(dt * 4.5, 0.0, 1.0))

	# 4. Hero Local-Space Velocity, 360-Degree Reverse Portrait Steadicam Spring & Wind Vectors
	var vel_world := Vector3.ZERO
	var teleported: bool = false
	if _hero_prev_wpos_valid:
		var dp: Vector3 = pos3 - _hero_prev_wpos_3d
		if dp.length() < 4.0:
			vel_world = dp / dt
		else:
			teleported = true
	_hero_prev_wpos_3d = pos3
	_hero_prev_wpos_valid = true
	var inv_yaw := Basis(Vector3.UP, -rig.current_yaw)
	var vel_local: Vector3 = (inv_yaw * Vector3(vel_world.x, 0.0, vel_world.z)) * 0.32
	if vel_local.length() > 2.4:
		vel_local = vel_local.normalized() * 2.4
	var wind_local: Vector3 = inv_yaw * _hero_wind_world
	var combined_soot: float = clampf(maxf(_hero_soot_level, maxf(_hero_floor_soot, _hero_floor_grime * 0.55)), 0.0, 1.0)
	rig.set_env_coupling(_hero_wet_level, _hero_fire_glow, combined_soot, pos3.y, vel_local, wind_local)

	# Advance 360-degree reverse portrait camera yaw BEFORE world lighting & backdrop camera update (0-frame desync!)
	_step_portrait_bg_yaw_spring(rig.current_yaw, dt, teleported)
	if _portrait_prev_vy < -1.8 and vel_world.y > -0.35:
		_portrait_land_impulse = clampf(-_portrait_prev_vy * 0.24, 0.0, 1.0)
	else:
		_portrait_land_impulse = maxf(0.0, _portrait_land_impulse - dt * 4.5)
	_portrait_prev_vy = vel_world.y
	if _portrait_rear_glance_cd > 0.0:
		_portrait_rear_glance_cd = maxf(0.0, _portrait_rear_glance_cd - dt)
	if _portrait_affordance_cd > 0.0:
		_portrait_affordance_cd = maxf(0.0, _portrait_affordance_cd - dt)

	if m.ui != null:
		var vit_r: float = clampf(float(ent.get("hp", 1)) / maxf(1.0, float(ent.get("max_hp", 1))), 0.0, 1.0)
		var slow_r: float = clampf(m.realtime.focus_blend, 0.0, 1.0) if m.realtime != null else 0.0
		# Hero-Relative Vestibulo-Ocular Aim Lead (eyes & head lead into turns, then settle back onto the 105mm lens!)
		var aim_y: float = 0.0
		var aim_p: float = 0.0
		if m.realtime != null:
			var ad: Vector2 = m.realtime.aim_dir
			if ad.length_squared() > 0.001:
				var aim_yaw: float = atan2(ad.x, ad.y)
				var rel_yaw: float = wrapf(aim_yaw - _portrait_bg_yaw, -PI, PI)
				aim_y = clampf(rel_yaw / 1.15 + _portrait_bg_yaw_vel * 0.065, -1.0, 1.0)
				aim_p = clampf(vel_world.y * 0.055, -0.45, 0.45)
		else:
			aim_y = clampf(_portrait_bg_yaw_vel * 0.065, -0.65, 0.65)
		var cold_b: float = 0.0
		var b_name: String = str(m.biome).to_upper() if m.get("biome") != null else ""
		if b_name.contains("RIME") or b_name.contains("FROST") or b_name.contains("GLAC") or b_name.contains("ICE") or b_name.contains("CISTERN"):
			cold_b = 0.52
		if ent.get("status", {}).has("CHILLED") or ent.get("status", {}).has("FROZEN"):
			cold_b = 0.92
		var comb_int: float = clampf(float(m.combo.chain_count) / 5.0, 0.0, 1.0) if m.combo != null else 0.0
		m.ui.sync_portrait_state(vit_r, _hero_fire_glow, _hero_wet_level, combined_soot, slow_r, aim_y, aim_p, cold_b, comb_int)
		if m.ui.has_method("sync_portrait_world_lighting"):
			_portrait_scan_accum += dt
			if _portrait_scan_accum >= 0.05 or gp_changed or teleported or _portrait_bg_turn_active:
				var scan_dt: float = _portrait_scan_accum
				_portrait_scan_accum = 0.0
				_chem_stepped_this_call = true
				_sample_portrait_world_lighting_3d(ent, pos3, vel_world, scan_dt)
			else:
				_portrait_light_dict["yaw_vel"] = _portrait_bg_yaw_vel
				_portrait_light_dict["land_impulse"] = _portrait_land_impulse
			m.ui.sync_portrait_world_lighting(_portrait_light_dict)
			rig.set_doll_diegetic_state(
				float(_portrait_light_dict.get("hero_readiness", 0.0)),
				str(_portrait_light_dict.get("vesper_reagent", "")),
				float(_portrait_light_dict.get("stealth_conceal", 0.0))
			)
	_hero_prev_gp = gp


static func project_world_dir_to_portrait(world_dir: Vector3, bg_yaw: float) -> Vector3:
	# Maps any world direction into Hero-Local Portrait Space:
	#   +Z = in front of hero's face, -Z = behind hero's back, +X = viewer's right (hero's left shoulder), +Y = up.
	var p: Vector3 = Basis(Vector3.UP, -bg_yaw) * world_dir
	return p.normalized() if p.length_squared() > 1e-6 else Vector3(0.0, 0.0, 1.0)


func snap_portrait_backdrop_yaw(yaw_rad: float) -> void:
	_portrait_bg_yaw = wrapf(yaw_rad, -PI, PI)
	_portrait_bg_yaw_vel = 0.0
	_portrait_bg_yaw_init = true
	_portrait_bg_turn_active = false


func _step_portrait_bg_yaw_spring(target_yaw: float, dt: float, snap_now: bool = false) -> void:
	var dt_c: float = clampf(dt, 0.001, 0.05)
	if snap_now or not _portrait_bg_yaw_init:
		_portrait_bg_yaw = wrapf(target_yaw, -PI, PI)
		_portrait_bg_yaw_vel = 0.0
		_portrait_bg_yaw_init = true
		_portrait_bg_turn_active = false
		return
	var err: float = wrapf(target_yaw - _portrait_bg_yaw, -PI, PI)
	# 0.03 rad (~1.7 deg) micro-deadband absorbs subtle mouse micro-twitches so idle backdrop stays rock-steady
	if absf(err) < 0.03 and absf(_portrait_bg_yaw_vel) < 0.08:
		_portrait_bg_yaw_vel *= exp(-dt_c * 28.0)
		if absf(_portrait_bg_yaw_vel) < 0.01:
			_portrait_bg_yaw_vel = 0.0
		_portrait_bg_turn_active = false
		return
	# Unconditionally stable implicit critically-damped Steadicam spring (~75ms silky cinema follow, zero +/-PI wrap bugs!)
	var omega: float = 16.5
	var zeta: float = 0.92
	var f: float = 1.0 + 2.0 * dt_c * zeta * omega
	var oo: float = omega * omega
	var hoo: float = dt_c * oo
	var hhoo: float = dt_c * hoo
	var det_inv: float = 1.0 / (f + hhoo)
	var step_ang: float = (err * hhoo + dt_c * _portrait_bg_yaw_vel) * det_inv
	_portrait_bg_yaw_vel = clampf((_portrait_bg_yaw_vel + err * hoo) * det_inv, -22.0, 22.0)
	_portrait_bg_yaw = wrapf(_portrait_bg_yaw + step_ang, -PI, PI)
	_portrait_bg_turn_active = (absf(_portrait_bg_yaw_vel) > 0.04 or absf(err) > 0.025)


func compute_portrait_wall_clearance(hero_3d: Vector3, fwd: Vector3) -> float:
	if m == null:
		return 0.10
	var p_front: Vector3 = hero_3d + fwd * 0.58
	var fx: int = int(floor(p_front.x / TILE_3D))
	var fz: int = int(floor(p_front.z / TILE_3D))
	if m.walls.has(Vector2i(fx, fz)):
		return 0.04
	var p_back: Vector3 = hero_3d - fwd * 0.72
	var bx: int = int(floor(p_back.x / TILE_3D))
	var bz: int = int(floor(p_back.z / TILE_3D))
	if m.walls.has(Vector2i(bx, bz)):
		return 0.14
	return 0.10


func _sample_portrait_world_lighting_3d(ent: Dictionary, pos3: Vector3, vel_world: Vector3, dt: float) -> Dictionary:
	var gp: Vector2i = ent.get("pos", Vector2i.ZERO)
	var sin_y: float = sin(_portrait_bg_yaw)
	var cos_y: float = cos(_portrait_bg_yaw)
	var surfs: Dictionary = m.surfaces
	var burn_ow: Dictionary = m.burning_oil_water
	var wet_f: Dictionary = m.wet_film
	var gases: Dictionary = m.air_gases
	var ents: Array = m.entities
	var rt = m.realtime
	var ui_node = m.ui
	if _chem_stepped_this_call:
		_chem_stepped_this_call = false
	else:
		# Direct-call fallback (e.g. headless verification calling _sample_portrait_world_lighting_3d directly)
		var dt_fb: float = maxf(0.004, dt)
		var sf_gp_fb: Variant = surfs.get(gp)
		var in_w_fb: bool = (sf_gp_fb == "WET") or wet_f.has(gp)
		var in_o_fb: bool = (sf_gp_fb == "OIL") or m.oil_slick.has(gp) or m.oil_film.has(gp)
		if in_o_fb:
			_hero_oil_level = minf(1.0, _hero_oil_level + dt_fb * 3.0)
		elif in_w_fb:
			_hero_oil_level = maxf(0.0, _hero_oil_level - dt_fb * 3.2)
		else:
			_hero_oil_level = maxf(0.0, _hero_oil_level - dt_fb * 0.18)
		var in_g_fb: bool = false
		if gases.has(gp):
			var ag_fb: Variant = gases[gp]
			if ag_fb is Dictionary:
				var gkd_fb: Variant = (ag_fb as Dictionary).get("kind", "")
				in_g_fb = (gkd_fb != "" and gkd_fb != "SMOKE")
			else:
				in_g_fb = (ag_fb != "" and ag_fb != "SMOKE")
		if in_g_fb:
			_hero_gas_level = minf(1.0, _hero_gas_level + dt_fb * 3.5)
		else:
			_hero_gas_level = maxf(0.0, _hero_gas_level - dt_fb * 2.5)
		if _portrait_rear_glance_cd > 0.0:
			_portrait_rear_glance_cd = maxf(0.0, _portrait_rear_glance_cd - dt_fb)
		if _portrait_affordance_cd > 0.0:
			_portrait_affordance_cd = maxf(0.0, _portrait_affordance_cd - dt_fb)

	# 1. True 360-Degree Directional Fire + Brazier + Lit Wall Sconce Vector (world space -> Hero-Local Portrait Space!)
	var sum_wx: float = 0.0
	var sum_wy: float = 0.0
	var sum_wz: float = 0.0
	var w_sum: float = 0.0
	var max_fire: float = 0.0
	var has_surfs: bool = not surfs.is_empty()
	var has_burn_ow: bool = not burn_ow.is_empty()
	if has_surfs or has_burn_ow:
		for dy in range(-3, 4):
			var dy2: int = dy * dy
			var ny: int = gp.y + dy
			for dx in range(-3, 4):
				var d2_i: int = dx * dx + dy2
				if d2_i > 10:
					continue
				var np := Vector2i(gp.x + dx, ny)
				var is_burn: bool = (has_surfs and surfs.get(np) == "BURNING") or (has_burn_ow and burn_ow.has(np))
				if not is_burn:
					continue
				var d2: float = float(d2_i)
				var w: float = clampf(1.0 - d2 / 11.5, 0.14, 1.0)
				if d2_i == 0:
					sum_wx += sin_y * 0.75 * w
					sum_wy += 0.35 * w
					sum_wz += cos_y * 0.75 * w
				else:
					var inv_d: float = 1.0 / sqrt(d2)
					sum_wx += float(dx) * inv_d * w
					sum_wy += 0.14 * w
					sum_wz += float(dy) * inv_d * w
				w_sum += w
				if w > max_fire:
					max_fire = w

	# Lit Wall Sconces within 6.5m sweep gentle warm corridor torchlight across the hero's face & hair as they pass/turn!
	if _level_data.has("sconce_nodes"):
		var sconces: Array = _level_data["sconce_nodes"] as Array
		for sc_entry in sconces:
			if not (sc_entry is Dictionary):
				continue
			var sd := sc_entry as Dictionary
			if not bool(sd.get("is_lit", true)):
				continue
			var swp: Vector3 = sd.get("world_3d", Vector3.ZERO)
			var sc_dx: float = swp.x - pos3.x
			var sc_dz: float = swp.z - pos3.z
			var d2_sc: float = sc_dx * sc_dx + sc_dz * sc_dz
			if d2_sc > 42.25 or d2_sc < 0.04:
				continue
			var sw: float = clampf((1.0 - d2_sc / 44.0) * 0.56, 0.0, 0.56)
			var inv_ds: float = 1.0 / sqrt(d2_sc)
			sum_wx += sc_dx * inv_ds * sw
			sum_wy += clampf((swp.y - (pos3.y + 1.4)) * 0.25, -0.1, 0.45) * sw
			sum_wz += sc_dz * inv_ds * sw
			w_sum += sw * 0.72
			if sw > max_fire:
				max_fire = sw

	# 1b & 1c. Unified Single-Pass Entity Scan: Braziers, Prisms/Pylons, MONSTER Rear-View Threat, Rack-Focus,
	# All-Direction Windup Danger, Stealth Spot, Unwary Crit, Stasis Count & Calm Kill-Prop Affordances!
	var acc_wx: float = 0.0
	var acc_wy: float = 0.0
	var acc_wz: float = 0.0
	var acc_r: float = 0.0
	var acc_g: float = 0.0
	var acc_b: float = 0.0
	var acc_w: float = 0.0
	if _level_data.has("exit_portal"):
		var ep_d: Dictionary = _level_data["exit_portal"] as Dictionary
		var ep_root: Variant = ep_d.get("root")
		if ep_root is Node3D and is_instance_valid(ep_root):
			var ep_pos: Vector3 = (ep_root as Node3D).global_position
			var ep_dx: float = ep_pos.x - pos3.x
			var ep_dz: float = ep_pos.z - pos3.z
			var d2_ep: float = ep_dx * ep_dx + ep_dz * ep_dz
			if d2_ep < 49.0 and d2_ep > 0.04:
				var ew: float = clampf((1.0 - d2_ep / 50.0) * 0.85, 0.0, 0.85)
				var inv_de: float = 1.0 / sqrt(d2_ep)
				acc_wx += ep_dx * inv_de * ew
				acc_wy += 0.30 * ew
				acc_wz += ep_dz * inv_de * ew
				acc_r += 0.34 * ew; acc_g += 0.80 * ew; acc_b += 1.00 * ew
				acc_w += ew

	var rear_threat: float = 0.0
	var tgt_rack_focus: float = 0.0
	var tgt_danger_dir_x: float = 0.0
	var tgt_danger_amt: float = 0.0
	var closest_rear_dist: float = 99.0
	var closest_rear_side: float = 0.0
	var rear_urgent: bool = false
	var urgent_windup: bool = false
	var urgent_windup_dist: float = 99.0
	var urgent_windup_side: float = 0.0
	var urgent_windup_rear: bool = false
	var spotted_close: bool = false
	var unwary_near: bool = false
	var stasis_cnt: int = 0
	var hero_id: String = str(ent.get("hero_id", ""))
	if hero_id == "":
		var raw_hd: Variant = m.get("hero_data")
		if raw_hd is Dictionary:
			hero_id = str((raw_hd as Dictionary).get("id", ""))
	if hero_id == "":
		var raw_sh: Variant = m.get("selected_hero")
		if raw_sh is Dictionary:
			hero_id = str((raw_sh as Dictionary).get("id", ""))
	var need_stasis: bool = (hero_id == "rime_court")
	var need_unwary: bool = (hero_id == "night_veil")
	var want_aff: bool = (_portrait_affordance_cd <= 0.0)
	var best_aff_dist: float = 99.0
	var best_aff_lx: float = 0.0
	var px3: float = pos3.x
	var pz3: float = pos3.z

	for e_raw in ents:
		var ed: Dictionary = e_raw
		var ek: Variant = ed.get("kind")
		if ek == "PROP":
			var p_hp: int = int(ed.get("hp", 1))
			if need_stasis and p_hp > 0 and float(ed.get("stasis_timer", 0.0)) > 0.0:
				stasis_cnt += 1
			var pk: Variant = ed.get("prop_kind")
			if pk == "BRAZIER":
				if bool(ed.get("lit", true)):
					var bpos: Vector2i = ed.get("pos", Vector2i(-99, -99))
					var bdx: int = bpos.x - gp.x
					var bdy: int = bpos.y - gp.y
					var bd2_i: int = bdx * bdx + bdy * bdy
					if bd2_i <= 10:
						var bd2: float = float(bd2_i)
						var bw: float = clampf(0.92 - bd2 / 12.0, 0.16, 0.92)
						if bd2_i > 0:
							var inv_bd: float = 1.0 / sqrt(bd2)
							sum_wx += float(bdx) * inv_bd * bw
							sum_wy += 0.28 * bw
							sum_wz += float(bdy) * inv_bd * bw
						else:
							sum_wx += sin_y * 0.70 * bw
							sum_wy += 0.28 * bw
							sum_wz += cos_y * 0.70 * bw
						w_sum += bw
						if bw > max_fire:
							max_fire = bw
			elif pk == "PRISM" or pk == "ARC_PYLON":
				var pp_g: Vector2i = ed.get("pos", Vector2i(-99, -99))
				var pdx: float = (float(pp_g.x) + 0.5) * TILE_3D - px3
				var pdz: float = (float(pp_g.y) + 0.5) * TILE_3D - pz3
				var pd2: float = pdx * pdx + pdz * pdz
				if pd2 < 36.0 and pd2 > 0.04:
					var pw: float = clampf((1.0 - pd2 / 38.0) * 0.65, 0.0, 0.65)
					var inv_dp: float = 1.0 / sqrt(pd2)
					acc_wx += pdx * inv_dp * pw
					acc_wy += 0.26 * pw
					acc_wz += pdz * inv_dp * pw
					acc_r += 0.28 * pw; acc_g += 0.72 * pw; acc_b += 1.00 * pw
					acc_w += pw
			elif want_aff and p_hp > 0 and (pk == "OIL_CASK" or pk == "CHANDELIER" or pk == "WINCH"):
				var ax3: float = 0.0
				var az3: float = 0.0
				if ed.has("wpos"):
					var aw2: Vector2 = ed["wpos"]
					ax3 = aw2.x * SCALE_2D_TO_3D
					az3 = aw2.y * SCALE_2D_TO_3D
				else:
					var ap_g: Vector2i = ed.get("pos", Vector2i(-99, -99))
					ax3 = (float(ap_g.x) + 0.5) * TILE_3D
					az3 = (float(ap_g.y) + 0.5) * TILE_3D
				var adx: float = ax3 - px3
				var adz: float = az3 - pz3
				var ad2: float = adx * adx + adz * adz
				if ad2 >= 0.16 and ad2 <= 12.96:
					var ad: float = sqrt(ad2)
					var inv_ad: float = 1.0 / ad
					var ux_a: float = adx * inv_ad
					var uz_a: float = adz * inv_ad
					var lz_a: float = ux_a * sin_y + uz_a * cos_y
					if lz_a > -0.2 and ad < best_aff_dist:
						best_aff_dist = ad
						best_aff_lx = ux_a * cos_y - uz_a * sin_y
			continue
		if ek != "MONSTER" and ek != "ENEMY":
			continue
		if int(ed.get("hp", 0)) <= 0:
			continue
		if need_stasis and float(ed.get("stasis_timer", 0.0)) > 0.0:
			stasis_cnt += 1
		var edx: float = 0.0
		var edz: float = 0.0
		if ed.has("wpos"):
			var ew2: Vector2 = ed["wpos"]
			edx = ew2.x * SCALE_2D_TO_3D - px3
			edz = ew2.y * SCALE_2D_TO_3D - pz3
		else:
			var ep_g: Vector2i = ed.get("pos", Vector2i(-99, -99))
			edx = (float(ep_g.x) + 0.5) * TILE_3D - px3
			edz = (float(ep_g.y) + 0.5) * TILE_3D - pz3
		var de2: float = edx * edx + edz * edz
		if de2 > 72.25: # > 8.5m
			continue
		if de2 <= 30.25 and ((not spotted_close and de2 <= 20.25) or (need_unwary and not unwary_near)):
			var e_alert: Variant = ed.get("alert")
			if de2 <= 20.25 and e_alert == "HOSTILE":
				spotted_close = true
			elif need_unwary and e_alert == "UNWARY":
				unwary_near = true
		if de2 < 0.0625: # < 0.25m
			continue
		var de: float = sqrt(de2)
		var inv_de_m: float = 1.0 / de
		var ux_m: float = edx * inv_de_m
		var uz_m: float = edz * inv_de_m
		var le_x: float = ux_m * cos_y - uz_m * sin_y
		var le_z: float = ux_m * sin_y + uz_m * cos_y
		var is_wind: bool = (bool(ed.get("windup_active", false)) or float(ed.get("windup_timer", 0.0)) > 0.01 or float(ed.get("telegraph_t", 0.0)) > 0.01)
		# Rear-view cone (le_z < -0.35, de < 6.5m): drives rear_threat & live backdrop rack-focus!
		if le_z < -0.35 and de < 6.5:
			var tw_r: float = clampf(1.0 - de / 6.5, 0.0, 1.0)
			var rf_r: float = clampf(tw_r * 1.15 + (0.35 if is_wind else 0.0), 0.0, 1.0)
			if rf_r > tgt_rack_focus:
				tgt_rack_focus = rf_r
			var rt_w: float = clampf(tw_r + (0.35 if is_wind else 0.0), 0.0, 1.0)
			if rt_w > rear_threat:
				rear_threat = rt_w
			if (de < 4.2 or is_wind) and de < closest_rear_dist:
				closest_rear_dist = de
				closest_rear_side = le_x
				rear_urgent = true
			if de < 4.2 or is_wind:
				var d_rear: float = clampf(0.55 + tw_r * 0.45, 0.55, 1.0)
				if d_rear > tgt_danger_amt:
					tgt_danger_amt = d_rear
					tgt_danger_dir_x = clampf(le_x * 1.35, -1.0, 1.0)
		# All-direction urgent windup (de < 8.5m, is_wind): drives directional danger rim + instant glance!
		if is_wind and de < 8.5:
			var d_wind: float = clampf(0.55 + (1.0 - de / 8.5) * 0.45, 0.55, 1.0)
			if d_wind > tgt_danger_amt:
				tgt_danger_amt = d_wind
				tgt_danger_dir_x = clampf(le_x * 1.35, -1.0, 1.0)
			if de < urgent_windup_dist:
				urgent_windup_dist = de
				urgent_windup_side = le_x
				urgent_windup_rear = (le_z < -0.35)
				urgent_windup = true

	var prev_fdir: Vector3 = _portrait_light_dict["fire_dir"]
	var tgt_fdir: Vector3 = prev_fdir
	if w_sum > 0.001:
		var fd_l2: float = sum_wx * sum_wx + sum_wy * sum_wy + sum_wz * sum_wz
		if fd_l2 > 0.0001:
			var inv_fd: float = 1.0 / sqrt(fd_l2)
			tgt_fdir = Vector3((sum_wx * cos_y - sum_wz * sin_y) * inv_fd, sum_wy * inv_fd, (sum_wx * sin_y + sum_wz * cos_y) * inv_fd)
	var tgt_fire_amt: float = clampf(maxf(max_fire, _hero_fire_glow), 0.0, 1.0)

	var tgt_key_dir_local := Vector3(0.55, 0.72, 0.42).normalized()
	if key_light != null and is_instance_valid(key_light) and key_light.is_inside_tree():
		var kd_w: Vector3 = key_light.global_basis.z
		var kd_l2: float = kd_w.length_squared()
		if kd_l2 > 0.0001:
			var inv_kd: float = 1.0 / sqrt(kd_l2)
			tgt_key_dir_local = Vector3((kd_w.x * cos_y - kd_w.z * sin_y) * inv_kd, kd_w.y * inv_kd, (kd_w.x * sin_y + kd_w.z * cos_y) * inv_kd)

	var tgt_accent_dir: Vector3 = _portrait_light_dict["accent_dir"]
	var tgt_accent_col := Color(0.0, 0.0, 0.0)
	var tgt_accent_amt: float = 0.0
	if acc_w > 0.01:
		var ac_l2: float = acc_wx * acc_wx + acc_wy * acc_wy + acc_wz * acc_wz
		if ac_l2 > 0.0001:
			var inv_ac: float = 1.0 / sqrt(ac_l2)
			tgt_accent_dir = Vector3((acc_wx * cos_y - acc_wz * sin_y) * inv_ac, acc_wy * inv_ac, (acc_wx * sin_y + acc_wz * cos_y) * inv_ac)
		tgt_accent_col = Color(clampf(acc_r / acc_w, 0.0, 1.0), clampf(acc_g / acc_w, 0.0, 1.0), clampf(acc_b / acc_w, 0.0, 1.0))
		tgt_accent_amt = clampf(acc_w, 0.0, 1.0)

	if (urgent_windup or rear_urgent) and _portrait_rear_glance_cd <= 0.0 and ui_node != null and ui_node.has_method("glance_portrait_toward"):
		if urgent_windup:
			var glance_wx: float = clampf(urgent_windup_side * 1.45, -1.0, 1.0)
			if urgent_windup_rear and absf(glance_wx) < 0.28:
				glance_wx = 0.68 if urgent_windup_side >= 0.0 else -0.68
			ui_node.glance_portrait_toward(glance_wx, 0.04, 0.42)
			_portrait_rear_glance_cd = 1.8
		else:
			var glance_x: float = clampf(closest_rear_side * 1.45, -1.0, 1.0)
			if absf(glance_x) < 0.28:
				glance_x = 0.68 if closest_rear_side >= 0.0 else -0.68
			ui_node.glance_portrait_toward(glance_x, 0.04, 0.38)
			_portrait_rear_glance_cd = 2.4
	elif want_aff and rear_threat < 0.05 and tgt_danger_amt < 0.05 and ui_node != null and ui_node.has_method("glance_portrait_toward"):
		# Calm Environmental Affordance Glance: spot nearby chandeliers, wall hazards, or cracked walls!
		var ch_list: Variant = m.get("chandeliers")
		if ch_list is Array and not (ch_list as Array).is_empty():
			for ch_raw in (ch_list as Array):
				if not (ch_raw is Dictionary):
					continue
				var ch_d := ch_raw as Dictionary
				if bool(ch_d.get("dropped", false)):
					continue
				if ch_d.has("winch_pos"):
					var wp_c: Vector2i = ch_d["winch_pos"]
					var wdx: float = (float(wp_c.x) + 0.5) * TILE_3D - px3
					var wdz: float = (float(wp_c.y) + 0.5) * TILE_3D - pz3
					var wd2: float = wdx * wdx + wdz * wdz
					if wd2 >= 0.16 and wd2 <= 12.96:
						var wd: float = sqrt(wd2)
						var inv_wd: float = 1.0 / wd
						var uwx: float = wdx * inv_wd
						var uwz: float = wdz * inv_wd
						if (uwx * sin_y + uwz * cos_y) > -0.2 and wd < best_aff_dist:
							best_aff_dist = wd
							best_aff_lx = uwx * cos_y - uwz * sin_y
				if ch_d.has("pos"):
					var cp_c: Vector2i = ch_d["pos"]
					var cdx: float = (float(cp_c.x) + 0.5) * TILE_3D - px3
					var cdz: float = (float(cp_c.y) + 0.5) * TILE_3D - pz3
					var cd2: float = cdx * cdx + cdz * cdz
					if cd2 >= 0.16 and cd2 <= 12.96:
						var cd: float = sqrt(cd2)
						var inv_cd: float = 1.0 / cd
						var ucx: float = cdx * inv_cd
						var ucz: float = cdz * inv_cd
						if (ucx * sin_y + ucz * cos_y) > -0.2 and cd < best_aff_dist:
							best_aff_dist = cd
							best_aff_lx = ucx * cos_y - ucz * sin_y
		var whaz_d: Dictionary = m.wall_hazards
		var walls_d: Dictionary = m.walls
		var has_whaz: bool = not whaz_d.is_empty()
		var has_walls: bool = not walls_d.is_empty()
		if has_whaz or has_walls:
			for wdy in range(-2, 3):
				var wny: int = gp.y + wdy
				for wdx_i in range(-2, 3):
					if wdx_i == 0 and wdy == 0:
						continue
					var wnp := Vector2i(gp.x + wdx_i, wny)
					var is_wall_aff: bool = false
					if has_whaz and whaz_d.has(wnp):
						var wh_v: Variant = whaz_d[wnp]
						if wh_v is Dictionary and not bool((wh_v as Dictionary).get("ruptured", false)):
							var wh_k: Variant = (wh_v as Dictionary).get("kind")
							if wh_k == "WATER_GRATE" or wh_k == "OIL_PIPE":
								is_wall_aff = true
					elif has_walls and walls_d.get(wnp) == "CRACKED_WALL":
						is_wall_aff = true
					if is_wall_aff:
						var hdx: float = (float(wnp.x) + 0.5) * TILE_3D - px3
						var hdz: float = (float(wnp.y) + 0.5) * TILE_3D - pz3
						var hd2: float = hdx * hdx + hdz * hdz
						if hd2 >= 0.16 and hd2 <= 16.2:
							var hd: float = sqrt(hd2)
							var inv_hd: float = 1.0 / hd
							var uhx: float = hdx * inv_hd
							var uhz: float = hdz * inv_hd
							if (uhx * sin_y + uhz * cos_y) > -0.2 and hd < best_aff_dist:
								best_aff_dist = hd
								best_aff_lx = uhx * cos_y - uhz * sin_y
		if best_aff_dist < 90.0:
			ui_node.glance_portrait_toward(clampf(best_aff_lx, -0.75, 0.75), 0.08, 0.36)
			_portrait_affordance_cd = 5.5
		else:
			_portrait_affordance_cd = 0.35

	# 2. Under-chin ground bounce color (-1..+1 scan around hero: Acid vitriol green, Fire molten amber, Water/Ice cool aqua!)
	var br: float = 0.0
	var bg: float = 0.0
	var bb: float = 0.0
	var b_wt: float = 0.0
	var has_wet_f: bool = not wet_f.is_empty()
	if has_surfs or has_burn_ow or has_wet_f:
		for by in range(-1, 2):
			var bny: int = gp.y + by
			for bx in range(-1, 2):
				var bp := Vector2i(gp.x + bx, bny)
				var tw: float = 1.0 if (bx == 0 and by == 0) else (0.48 if (bx == 0 or by == 0) else 0.26)
				var sf_b: Variant = surfs.get(bp) if has_surfs else null
				if (has_burn_ow and burn_ow.has(bp)) or sf_b == "BURNING":
					br += 0.48 * tw
					bg += 0.20 * tw
					bb += 0.04 * tw
					b_wt += tw
				elif sf_b != null:
					if sf_b == "ACID":
						br += 0.08 * tw
						bg += 0.24 * tw
						bb += 0.05 * tw
						b_wt += tw
					elif sf_b == "WET" or sf_b == "ICE":
						br += 0.06 * tw
						bg += 0.16 * tw
						bb += 0.24 * tw
						b_wt += tw
				elif has_wet_f and wet_f.has(bp):
					br += 0.06 * tw * 0.65
					bg += 0.16 * tw * 0.65
					bb += 0.24 * tw * 0.65
					b_wt += tw * 0.65
	var tgt_bounce := Color(0.0, 0.0, 0.0)
	if b_wt > 0.01:
		var b_div: float = maxf(1.0, b_wt * 0.72)
		tgt_bounce = Color(clampf(br / b_div, 0.0, 0.65), clampf(bg / b_div, 0.0, 0.65), clampf(bb / b_div, 0.0, 0.65))

	# 3. Chapter key/fill colors + [L] Hero Lantern & Ash Smoke ambient dimming (strict 0.45 readability floor!)
	var key_col: Color = key_light.light_color if key_light != null else Color(1.0, 0.96, 0.90)
	if tgt_fire_amt > 0.15:
		key_col = key_col.lerp(Color(1.0, 0.70, 0.38), tgt_fire_amt * 0.55)
	var fill_col: Color = fill_light.light_color if fill_light != null else Color(0.48, 0.58, 0.86)
	var lantern_on: bool = true
	var raw_ll: Variant = m.get("lantern_lit")
	if raw_ll != null:
		lantern_on = bool(raw_ll)
	else:
		var raw_hl: Variant = m.get("hero_lantern_on")
		if raw_hl != null:
			lantern_on = bool(raw_hl)
		elif hero_lantern != null:
			lantern_on = hero_lantern.visible and hero_lantern.light_energy > 2.0
	var in_smoke: bool = (has_surfs and surfs.get(gp) == "SMOKE")
	if not in_smoke and gases.has(gp):
		var ag_val: Variant = gases[gp]
		if ag_val is Dictionary:
			in_smoke = ((ag_val as Dictionary).get("kind", "") == "SMOKE")
		else:
			in_smoke = (ag_val == "SMOKE")
	var tgt_dim: float = 1.0
	if not lantern_on:
		tgt_dim *= 0.58
	if in_smoke:
		tgt_dim *= 0.66
	if tgt_fire_amt > 0.15:
		tgt_dim = lerpf(tgt_dim, 1.0, tgt_fire_amt * 0.55)
	tgt_dim = clampf(tgt_dim, 0.45, 1.10)

	# 4. Hero-Local Locomotion, Dash, Stealth Light-Gem & 4-Hero Diegetic Readiness Telemetry
	var vel_px: float = vel_world.x * cos_y - vel_world.z * sin_y
	var vel_pz: float = vel_world.x * sin_y + vel_world.z * cos_y
	var dash_r: float = 0.0
	if rt != null and float(rt.player_arc_height_z) > 0.05:
		dash_r = clampf(float(rt.player_arc_height_z) / 0.78, 0.0, 1.0) * 0.45

	var nyx_shroud: bool = false
	var nyx_eclipse: bool = false
	if rt != null:
		var apex_obj: Variant = rt.get("apex")
		if apex_obj != null:
			var nyx_tech: Variant = apex_obj.get("nyx")
			if nyx_tech != null:
				var gst_v: Variant = nyx_tech.get("ghost_shroud_timer")
				if gst_v != null and float(gst_v) > 0.0:
					nyx_shroud = true
				var ecl_v: Variant = nyx_tech.get("eclipse_window")
				if ecl_v != null and float(ecl_v) > 0.0:
					nyx_eclipse = true
	var raw_conceal: float = 0.0
	if (not lantern_on or in_smoke or nyx_shroud) and not spotted_close:
		if in_smoke or nyx_shroud:
			raw_conceal = 1.0
		else:
			raw_conceal = clampf(1.0 - tgt_fire_amt * 1.85, 0.0, 1.0)

	var tgt_readiness: float = 0.0
	var vesper_reag: String = ""
	match hero_id:
		"crag_forge":
			if rt != null:
				tgt_readiness = clampf((float(rt.torvald_momentum) - 45.0) / 55.0, 0.0, 1.0)
		"night_veil":
			if nyx_eclipse or nyx_shroud:
				tgt_readiness = 1.0
			elif raw_conceal > 0.55 and unwary_near:
				tgt_readiness = 0.78
		"cinder_pact":
			tgt_readiness = clampf(float(rt.focus_blend), 0.0, 1.0) if rt != null else 0.0
		"rime_court":
			var fb_r: float = float(rt.focus_blend) if rt != null else 0.0
			tgt_readiness = clampf(maxf(float(stasis_cnt) * 0.55, fb_r * 0.85), 0.0, 1.0)

	# Smooth in-place update on cached dictionary (zero per-frame allocations! Fast directional follow during turns!)
	var dir_spd: float = 22.0 if _portrait_bg_turn_active else 9.5
	var sm_dir: float = clampf(dt * dir_spd, 0.0, 1.0)
	var sm_a: float = clampf(dt * 8.5, 0.0, 1.0)
	var sm_fdir: Vector3 = prev_fdir.lerp(tgt_fdir, sm_dir)
	_portrait_light_dict["fire_dir"] = sm_fdir.normalized() if sm_fdir.length_squared() > 0.0001 else tgt_fdir
	_portrait_light_dict["fire_amt"] = lerpf(float(_portrait_light_dict["fire_amt"]), tgt_fire_amt, sm_a)
	_portrait_light_dict["bounce_col"] = (_portrait_light_dict["bounce_col"] as Color).lerp(tgt_bounce, sm_a)
	_portrait_light_dict["key_tint"] = key_col
	_portrait_light_dict["fill_tint"] = fill_col
	_portrait_light_dict["ambient_dim"] = lerpf(float(_portrait_light_dict["ambient_dim"]), tgt_dim, clampf(dt * 6.5, 0.0, 1.0))
	_portrait_light_dict["lantern_on"] = lantern_on
	var prev_kdl: Vector3 = _portrait_light_dict["key_dir_local"]
	var sm_kdl: Vector3 = prev_kdl.lerp(tgt_key_dir_local, sm_dir)
	_portrait_light_dict["key_dir_local"] = sm_kdl.normalized() if sm_kdl.length_squared() > 0.0001 else tgt_key_dir_local
	var prev_acd: Vector3 = _portrait_light_dict["accent_dir"]
	var sm_acd: Vector3 = prev_acd.lerp(tgt_accent_dir, sm_dir)
	_portrait_light_dict["accent_dir"] = sm_acd.normalized() if sm_acd.length_squared() > 0.0001 else tgt_accent_dir
	_portrait_light_dict["accent_col"] = (_portrait_light_dict["accent_col"] as Color).lerp(tgt_accent_col, sm_a)
	_portrait_light_dict["accent_amt"] = lerpf(float(_portrait_light_dict["accent_amt"]), tgt_accent_amt, sm_a)
	_portrait_light_dict["yaw_vel"] = _portrait_bg_yaw_vel
	_portrait_light_dict["fwd_speed"] = vel_pz
	_portrait_light_dict["lat_speed"] = vel_px
	_portrait_light_dict["vert_vel"] = vel_world.y
	_portrait_light_dict["land_impulse"] = _portrait_land_impulse
	_portrait_light_dict["dash_ratio"] = dash_r
	_portrait_light_dict["rear_threat"] = lerpf(float(_portrait_light_dict["rear_threat"]), rear_threat, clampf(dt * 6.0, 0.0, 1.0))
	var prev_conceal: float = float(_portrait_light_dict["stealth_conceal"])
	var conceal_spd: float = 12.0 if raw_conceal < prev_conceal else 5.0
	_portrait_light_dict["stealth_conceal"] = lerpf(prev_conceal, raw_conceal, clampf(dt * conceal_spd, 0.0, 1.0))
	_portrait_light_dict["rack_focus"] = lerpf(float(_portrait_light_dict["rack_focus"]), tgt_rack_focus, clampf(dt * 8.0, 0.0, 1.0))
	_portrait_light_dict["danger_amt"] = lerpf(float(_portrait_light_dict["danger_amt"]), tgt_danger_amt, clampf(dt * 10.0, 0.0, 1.0))
	if tgt_danger_amt > 0.05:
		_portrait_light_dict["danger_dir_x"] = lerpf(float(_portrait_light_dict["danger_dir_x"]), tgt_danger_dir_x, clampf(dt * 14.0, 0.0, 1.0))
	else:
		_portrait_light_dict["danger_dir_x"] = lerpf(float(_portrait_light_dict["danger_dir_x"]), 0.0, clampf(dt * 6.0, 0.0, 1.0))
	_portrait_light_dict["oil_coat"] = lerpf(float(_portrait_light_dict["oil_coat"]), _hero_oil_level, sm_a)
	_portrait_light_dict["gas_haze"] = lerpf(float(_portrait_light_dict["gas_haze"]), _hero_gas_level, clampf(dt * 10.0, 0.0, 1.0))
	_portrait_light_dict["hero_readiness"] = lerpf(float(_portrait_light_dict["hero_readiness"]), tgt_readiness, clampf(dt * 8.0, 0.0, 1.0))
	_portrait_light_dict["vesper_reagent"] = vesper_reag
	_portrait_bg_fast = (float(_portrait_light_dict["rack_focus"]) > 0.05) or (float(_portrait_light_dict["danger_amt"]) > 0.15)
	return _portrait_light_dict

func _set_visual_layers_recursive(node: Node, layer_mask: int) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = layer_mask
	for ch in node.get_children():
		_set_visual_layers_recursive(ch, layer_mask)

func _update_portrait_backdrop_cam_3d(hero_3d: Vector3, delta: float) -> void:
	if not active or m == null or _portrait_bg_vp == null or _portrait_bg_cam == null:
		return
	if not is_instance_valid(_portrait_bg_vp) or not is_instance_valid(_portrait_bg_cam):
		return
	var ui_ok: bool = (m.ui != null and m.ui.has_method("set_portrait_world_backdrop"))
	if not ui_ok:
		return
	var force_first: bool = not _portrait_bg_bound
	if not _portrait_bg_bound:
		m.ui.set_portrait_world_backdrop(_portrait_bg_vp.get_texture(), 1.0)
		_portrait_bg_bound = true

	# Tint fallback sky color cleanly to current chapter tone so open chasm horizons match the room
	if _portrait_bg_env != null and key_light != null:
		var kc: Color = key_light.light_color
		_portrait_bg_env.background_color = Color(kc.r * 0.048, kc.g * 0.056, kc.b * 0.082, 1.0)
		_portrait_bg_env.ambient_light_color = Color(
			clampf(kc.r * 0.44, 0.16, 0.65),
			clampf(kc.g * 0.46, 0.18, 0.68),
			clampf(kc.b * 0.56, 0.22, 0.78),
			1.0
		)

	# Portrait v10 — True 360-Degree Hero-Locked Reverse Cinema Camera (0-frame lag vs world lighting!):
	# Tracks the hero's actual 3D facing (`_portrait_bg_yaw` updated via critically-damped Steadicam spring in step 3),
	# always looking strictly BEHIND the hero's shoulders (`-fwd`) with O(1) wall-clearance guard so turning 360 deg
	# smoothly orbits the real 3D dungeon walls, braziers, flames, arches & lurking enemies behind the bust!
	var hero_moved: bool = force_first or (hero_3d.distance_squared_to(_portrait_bg_prev_pos) > 1e-5)
	_portrait_bg_prev_pos = hero_3d
	_portrait_bg_target_y = hero_3d.y + 0.72

	var fwd_bg := Vector3(sin(_portrait_bg_yaw), 0.0, cos(_portrait_bg_yaw))
	var fwd_off: float = compute_portrait_wall_clearance(hero_3d, fwd_bg)
	var cam_pos: Vector3 = hero_3d + Vector3(0.0, 1.56, 0.0) + fwd_bg * fwd_off
	var look_pos: Vector3 = hero_3d + Vector3(0.0, 0.72, 0.0) - fwd_bg * 4.8
	_portrait_bg_cam.fov = 52.0
	_portrait_bg_cam.look_at_from_position(cam_pos, look_pos, Vector3.UP)

	# Combat Diet Cadence: 15 Hz max during hero movement/turns, 5 Hz stationary idle (silky behind f/2.0 hex bokeh, saves ~1.5-2.5ms Iris Xe GPU in combat!)
	var dt_c: float = minf(delta, 0.05)
	var active_motion: bool = force_first or hero_moved or _portrait_bg_turn_active or _portrait_bg_fast
	var bg_step: float = (1.0 / 15.0) if active_motion else (1.0 / 5.0)
	_portrait_bg_accum += dt_c
	var rendered_bg_now: bool = false
	if force_first or _portrait_bg_accum >= bg_step:
		_portrait_bg_accum = 0.0
		_portrait_bg_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		rendered_bg_now = true
	if m.ui != null and m.ui.has_method("set_portrait_world_backdrop_sync"):
		m.ui.set_portrait_world_backdrop_sync(rendered_bg_now, active_motion)

func _sync_dynamic_architecture_3d(delta: float) -> void:
	# 1. Hinged 3D Doors (smooth real-time 88° swing on open/close, shatter hide when destroyed!)
	var door_nodes: Dictionary = _level_data.get("door_nodes", {})
	for dp in door_nodes.keys():
		var dd: Dictionary = door_nodes[dp]
		var root_n: Node3D = dd["root"]
		if not is_instance_valid(root_n):
			continue
		var vis_d: bool = m.intro_pan_active or m.is_tile_known(dp)
		root_n.visible = vis_d
		var pivot: Node3D = dd["pivot"]
		if not m.doors.has(dp):
			# Door was bashed or burned down! Keep stone arch frame, hide door leaf!
			pivot.visible = false
			continue
		pivot.visible = true
		var is_open: bool = bool(m.doors[dp].get("open", false))
		var target_ang: float = -1.52 if is_open else 0.0
		dd["angle"] = lerpf(float(dd["angle"]), target_ang, minf(1.0, delta * 11.0))
		pivot.rotation.y = float(dd["angle"])
		var gmat: StandardMaterial3D = dd.get("glow_mat") as StandardMaterial3D
		if gmat != null:
			var pulse_d: float = 0.88 + 0.12 * sin(_time * 3.4 + float(dp.x + dp.y))
			gmat.emission = Color(1.0, 0.86, 0.56) if is_open else Color(1.0, 0.64, 0.22)
			gmat.emission_energy_multiplier = (2.35 if is_open else 1.85) * pulse_d

	# 2. 3D Wooden Bridges (burning flames + collapse!)
	var br_nodes: Dictionary = _level_data.get("bridge_nodes", {})
	for bp in br_nodes.keys():
		var bd: Dictionary = br_nodes[bp]
		var root_b: Node3D = bd["root"]
		if not is_instance_valid(root_b):
			continue
		var binfo: Dictionary = m.wooden_bridges.get(bp, {})
		var collapsed: bool = binfo.is_empty() or bool(binfo.get("collapsed", false))
		root_b.visible = (not collapsed) and (m.intro_pan_active or m.is_tile_known(bp))
		var fl: Node3D = bd["flames"]
		if is_instance_valid(fl):
			fl.visible = (not collapsed) and (int(binfo.get("burning", 0)) > 0)

	# 3. 3D Cracked Breachable Walls
	var cw_nodes: Dictionary = _level_data.get("cracked_wall_nodes", {})
	for cp in cw_nodes.keys():
		var cn: Node3D = cw_nodes[cp]
		if is_instance_valid(cn):
			cn.visible = m.walls.has(cp) and (m.intro_pan_active or m.is_tile_known(cp))

	# 4. 3D Wall Hazards (Water Grates & Oil Pipes + spinning Brass Valve Wheels!)
	var wh_nodes: Dictionary = _level_data.get("wall_hazard_nodes", {})
	for wp in wh_nodes.keys():
		var whd: Dictionary = wh_nodes[wp]
		var rwh: Node3D = whd["root"]
		if is_instance_valid(rwh):
			rwh.visible = m.intro_pan_active or m.is_tile_known(wp)
			var is_rup_w: bool = m.wall_hazards.has(wp) and bool(m.wall_hazards[wp].get("ruptured", false))
			var strm: Node3D = whd["stream_node"]
			if is_instance_valid(strm):
				strm.visible = is_rup_w
			var vwheel: Node3D = whd.get("valve_wheel") as Node3D
			if is_instance_valid(vwheel):
				var tgt_spin: float = TAU * 1.75 if is_rup_w else 0.0
				whd["spin_ang"] = lerpf(float(whd.get("spin_ang", 0.0)), tgt_spin, minf(1.0, delta * 7.5))
				vwheel.rotation.z = float(whd["spin_ang"])

	# 5. Weak Fractured Ledges
	var wl_nodes: Dictionary = _level_data.get("weak_ledge_nodes", {})
	for lp in wl_nodes.keys():
		var ln: Node3D = wl_nodes[lp]
		if is_instance_valid(ln):
			ln.visible = m.weak_ledges.has(lp) and (m.intro_pan_active or m.is_tile_known(lp))

	# 6. Traps (revealed caltrops & brass tripwire bells)
	var tr_nodes: Dictionary = _level_data.get("trap_nodes", {})
	for tp in tr_nodes.keys():
		var tn: Node3D = tr_nodes[tp]
		if is_instance_valid(tn):
			var ti: Dictionary = m.traps.get(tp, {})
			tn.visible = (not ti.is_empty()) and bool(ti.get("revealed", false)) and not bool(ti.get("disarmed", false)) and (m.intro_pan_active or m.visible_tiles.has(tp))

	# 7. Hanging 3D Chandeliers (gentle ceiling pendulum sway + dramatic drop slam!)
	for ch_d in _chandelier_3d:
		var ci: int = int(ch_d["idx"])
		if ci >= m.chandeliers.size():
			continue
		var ch_m: Dictionary = m.chandeliers[ci]
		var piv: Node3D = ch_d["pivot"]
		var rng_n: Node3D = ch_d["ring"]
		var chn: Node3D = ch_d["chain"]
		var is_dropped: bool = bool(ch_m.get("dropped", false))
		var vis_ch: bool = m.intro_pan_active or m.is_tile_known(ch_m["pos"])
		(ch_d["root"] as Node3D).visible = vis_ch
		if not is_dropped:
			var sw_ang: Vector2 = ch_m.get("swing_ang", Vector2.ZERO)
			piv.rotation.z = sin(_time * 1.85 + float(ci) * 1.7) * 0.055 - sw_ang.x * 0.95
			piv.rotation.x = cos(_time * 1.45 + float(ci) * 1.1) * 0.032 + sw_ang.y * 0.95
		else:
			ch_d["drop_t"] = minf(1.0, float(ch_d["drop_t"]) + delta * 3.8)
			var dt: float = float(ch_d["drop_t"])
			var ease_d: float = dt * dt
			var orig_p: Vector2i = ch_m["pos"]
			var tgt_p: Vector2i = ch_m.get("drop_target_pos", orig_p)
			var lat_x: float = float(tgt_p.x - orig_p.x) * TILE_3D
			var lat_z: float = float(tgt_p.y - orig_p.y) * TILE_3D
			rng_n.position = Vector3(lat_x * dt, lerpf(-1.65, -5.45, ease_d), lat_z * dt)
			piv.rotation.z = lerpf(piv.rotation.z, 0.22, delta * 6.0)
			piv.rotation.x = lerpf(piv.rotation.x, 0.0, delta * 6.0)
			if is_instance_valid(chn):
				chn.visible = false
			if dt >= 0.80:
				for cfl in ch_d.get("candles", []):
					if is_instance_valid(cfl):
						(cfl as Node3D).visible = false

	# 8. Swaying Abyss Chains, Slow-Turning Chasm Foundry Wheels, Swaying Crucible Cauldrons, Dynamic Seal Conduits & God-Ray Visibility
	for ch_c in _level_data.get("chain_nodes", []):
		var cn_c: Variant = ch_c.get("node")
		if is_instance_valid(cn_c):
			var ph: float = float(ch_c.get("phase", 0.0))
			(cn_c as Node3D).rotation.z = sin(_time * 1.15 + ph) * 0.055

	for fw_i in _level_data.get("foundry_wheels", []):
		var wh_n: Variant = fw_i.get("wheel")
		if is_instance_valid(wh_n):
			(wh_n as Node3D).rotation.x += float(fw_i.get("speed", 0.34)) * delta

	for cc_i in _level_data.get("crucible_cauldrons", []):
		var cpiv: Variant = cc_i.get("pivot")
		if is_instance_valid(cpiv):
			var cph: float = float(cc_i.get("phase", 0.0))
			(cpiv as Node3D).rotation.z = sin(_time * 1.02 + cph) * 0.055
			(cpiv as Node3D).rotation.x = cos(_time * 0.76 + cph) * 0.032

	# 8b. Live Obsidian Foundry Animations: Pumping Mechanical Bellows, Blast Furnace Combustion Flare & Quenched Casting Beds!
	var chap_dyn: int = (int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1) if m != null else 1
	var is_overstoking: bool = (_overstoke_fx_timer > 0.0)
	var is_surge_now: bool = (_foundry_emergency_surge and chap_dyn >= 5)
	var bellows_rate: float = 3.0 if is_overstoking else (1.7 if is_surge_now else 1.0)
	_bellows_phase_accum += delta * bellows_rate
	for br_i in _level_data.get("bellows_rigs", []):
		var ph_b: float = float(br_i.get("phase", 0.0))
		var cyc_b: float = fposmod(_bellows_phase_accum + ph_b, 2.6)
		var open_f: float = 0.0
		if cyc_b < 1.75:
			var u_in: float = cyc_b / 1.75
			open_f = u_in * u_in * (3.0 - 2.0 * u_in)
		else:
			var u_ex: float = (cyc_b - 1.75) / 0.85
			open_f = pow(1.0 - u_ex, 2.2)
		var tb_n: Variant = br_i.get("top_board")
		if is_instance_valid(tb_n):
			(tb_n as Node3D).rotation.x = lerpf(0.08, 0.34, open_f)
		var pl_n: Variant = br_i.get("pleats")
		if is_instance_valid(pl_n):
			(pl_n as Node3D).scale.y = lerpf(0.68, 1.18, open_f)

	var max_flare_bf: float = -1.0
	for bf_i in _level_data.get("blast_furnaces", []):
		var hmat_bf: Variant = bf_i.get("hearth_mat")
		var ph_bf: float = float(bf_i.get("phase", 0.0))
		var cyc_bf: float = fposmod(_bellows_phase_accum + ph_bf, 2.6)
		var flare_bf: float = 0.0
		if cyc_bf >= 1.75:
			var u_bf: float = clampf((cyc_bf - 1.75) / 0.85, 0.0, 1.0)
			flare_bf = sin(pow(u_bf, 0.75) * PI)
		max_flare_bf = maxf(max_flare_bf, flare_bf)
		if hmat_bf is ShaderMaterial:
			var pulse_bf: float = lerpf(1.05, 1.48, flare_bf) if is_overstoking else lerpf(0.35, 1.25, flare_bf)
			(hmat_bf as ShaderMaterial).set_shader_parameter("bellows_pulse", pulse_bf)

	if chap_dyn >= 5:
		if max_flare_bf < 0.0:
			var cyc_g: float = fposmod(_bellows_phase_accum, 2.6)
			max_flare_bf = sin(pow(clampf((cyc_g - 1.75) / 0.85, 0.0, 1.0), 0.75) * PI) if cyc_g >= 1.75 else 0.0
		if is_overstoking:
			_bellows_pulse = clampf(lerpf(0.75, 1.0, max_flare_bf), 0.75, 1.0)
		elif is_surge_now:
			_bellows_pulse = clampf(lerpf(0.32, 1.0, max_flare_bf), 0.0, 1.0)
		else:
			_bellows_pulse = clampf(lerpf(0.18, 1.0, max_flare_bf), 0.0, 1.0)
		var m_carp_dyn: Variant = _mats.get("carpet_royal")
		for sm_bp in _world_shader_mats:
			if sm_bp != m_carp_dyn:
				sm_bp.set_shader_parameter("bellows_pulse", _bellows_pulse)
		var m_ideck_bp: Variant = _mats.get("iron_deck_plate")
		if m_ideck_bp is ShaderMaterial:
			(m_ideck_bp as ShaderMaterial).set_shader_parameter("bellows_pulse", _bellows_pulse)
	else:
		_bellows_pulse = 0.0

	var q_beds: Variant = m.get("quenched_casting_beds")
	var has_q_beds: bool = (q_beds is Dictionary)
	for cb_i in _level_data.get("casting_beds", []):
		var cb_pos: Vector2i = cb_i.get("pos", Vector2i(-1, -1))
		var is_quenched: bool = has_q_beds and (q_beds as Dictionary).has(cb_pos)
		var tgt_cool: float = 1.0 if is_quenched else 0.0
		var prev_cool: float = float(cb_i.get("cool_t", tgt_cool if delta <= 0.0 else 0.0))
		var cool_t: float = lerpf(prev_cool, tgt_cool, minf(1.0, delta * 2.2))
		if (prev_cool < 0.75) != (cool_t < 0.75):
			_mote_plume_anchors_dirty = true
		cb_i["cool_t"] = cool_t
		var cb_mat: Variant = cb_i.get("mat")
		if cb_mat is ShaderMaterial:
			(cb_mat as ShaderMaterial).set_shader_parameter("cool_blend", cool_t)
		var haze_n: Variant = cb_i.get("haze_node")
		if is_instance_valid(haze_n):
			(haze_n as Node3D).visible = (cool_t < 0.65)

	# Static FOV-driven visibility updates (only re-evaluated when sync_fov_texture() / intro_pan / wall_wear changes!)
	if _static_fov_vis_dirty:
		_static_fov_vis_dirty = false
		# Keep authored scenic landmarks visible once near/explored (generous 2-tile halo so chasm wheels & cascades appear as you step up to the overlook!)
		for sl_n in _level_data.get("scenic_landmark_nodes", []):
			var sn_3d: Variant = sl_n.get("node")
			if is_instance_valid(sn_3d):
				var sp_3d: Vector2i = sl_n.get("pos", Vector2i(-1, -1))
				var sl_vis: bool = m.intro_pan_active or m.is_tile_known(sp_3d)
				if not sl_vis:
					for sd_v in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
						if m.is_tile_known(sp_3d + sd_v):
							sl_vis = true
							break
				(sn_3d as Node3D).visible = sl_vis

		for gr_i in _level_data.get("godray_nodes", []):
			var gn: Variant = gr_i.get("node")
			if is_instance_valid(gn):
				var gp: Vector2i = gr_i["pos"]
				(gn as Node3D).visible = m.intro_pan_active or m.visible_tiles.has(gp)

		# Cull unexplored perimeter CC0 dressing props cleanly until discovered!
		for dr_i in _level_data.get("dress_nodes", []):
			var dn: Variant = dr_i.get("node")
			if is_instance_valid(dn):
				var dp_dr: Vector2i = dr_i["pos"]
				(dn as Node3D).visible = m.intro_pan_active or m.is_tile_known(dp_dr)

		# Keep damaged wall fracture/acid/heat wear shells synced with FOV!
		for wp_w in _wall_wear_nodes.keys().duplicate():
			var wmi: Variant = _wall_wear_nodes[wp_w]
			if not is_instance_valid(wmi) or not m.walls.has(wp_w):
				if is_instance_valid(wmi):
					(wmi as Node).queue_free()
				_wall_wear_nodes.erase(wp_w)
			else:
				(wmi as Node3D).visible = m.intro_pan_active or m.is_tile_known(wp_w)

	# Dynamic Seal-Lock Leyline Conduits + Exit Portal Keystone Beacons (shift molten-crimson -> radiant liberated cyan-gold on unlock!)
	var seal_open_map: Dictionary = {}
	for ob_sl_d in m.obstacles:
		if str(ob_sl_d.get("kind", "")) == "SEAL_LOCK":
			seal_open_map[str(ob_sl_d.get("id", ""))] = bool(ob_sl_d.get("is_open", false))
	for sc_d in _level_data.get("seal_conduits", []):
		var sc_root: Variant = sc_d.get("root")
		var sc_mat: StandardMaterial3D = sc_d.get("mat") as StandardMaterial3D
		if not is_instance_valid(sc_root) or sc_mat == null:
			continue
		var is_sl_open: bool = bool(seal_open_map.get(str(sc_d.get("obs_id", "")), false))
		var sc_pos: Vector2i = sc_d.get("pos", Vector2i(-1, -1))
		(sc_root as Node3D).visible = m.intro_pan_active or m.is_tile_known(sc_pos) or m.is_tile_known(m.stairs_pos)
		var pulse_sl: float = 0.85 + 0.15 * sin(_time * (4.6 if is_sl_open else 2.6) + float(int(sc_d.get("idx", 0))) * 1.4)
		if is_sl_open:
			sc_mat.albedo_color = Color(0.32, 0.98, 0.90)
			sc_mat.emission = Color(0.24, 0.94, 0.86)
			sc_mat.emission_energy_multiplier = 3.35 * pulse_sl
		else:
			sc_mat.albedo_color = Color(1.0, 0.36, 0.18)
			sc_mat.emission = Color(1.0, 0.26, 0.12)
			sc_mat.emission_energy_multiplier = 1.65 * pulse_sl
		var bgem: Variant = sc_d.get("beacon_gem")
		if is_instance_valid(bgem):
			var bg3: Node3D = bgem as Node3D
			bg3.rotation.y += delta * (2.4 if is_sl_open else 0.65)
			bg3.position.y = (1.04 if is_sl_open else 0.92) + sin(_time * 3.0 + float(int(sc_d.get("idx", 0)))) * 0.055

	# 9. Grand Exit Portal Pulse (crimson while Overseers live -> amber-teal while Seal Locks remain -> radiant cyan when unsealed!)
	var ep_d: Dictionary = _level_data.get("exit_portal", {})
	if not ep_d.is_empty():
		var e_root: Variant = ep_d.get("root")
		if is_instance_valid(e_root):
			(e_root as Node3D).visible = m.intro_pan_active or m.is_tile_known(m.stairs_pos)
			var has_ov_p: bool = _has_living_overseer()
			var has_locks_p: bool = (not m.get_locked_seal_locks().is_empty()) if m.has_method("get_locked_seal_locks") else false
			var sealed: bool = (has_ov_p or has_locks_p) and not bool(m.get("has_crown")) and not bool(m.get("is_puzzle_mode"))
			var rmat: StandardMaterial3D = ep_d["ring_mat"]
			var ring_n: Node3D = ep_d["ring"]
			var beam_n: Node3D = ep_d["beam"]
			var surge_ep: bool = (_foundry_emergency_surge and chap_dyn >= 5)
			ring_n.rotation.y += delta * (0.4 if sealed else 1.4) * (1.7 if surge_ep else 1.0)
			var pulse: float = 0.85 + 0.15 * sin(_time * (6.4 if surge_ep else 3.8))
			var surge_mult: float = 1.45 if surge_ep else 1.0
			if has_ov_p and sealed:
				rmat.albedo_color = Color(0.85, 0.22, 0.18)
				rmat.emission = Color(0.95, 0.20, 0.14)
				rmat.emission_energy_multiplier = 1.6 * pulse * surge_mult
				beam_n.visible = false
			elif has_locks_p and sealed:
				rmat.albedo_color = Color(0.88, 0.62, 0.22)
				rmat.emission = Color(0.24, 0.82, 0.74)
				rmat.emission_energy_multiplier = 1.9 * pulse * surge_mult
				beam_n.visible = false
			else:
				rmat.albedo_color = Color(0.38, 0.90, 1.0)
				rmat.emission = Color(0.32, 0.86, 1.0)
				rmat.emission_energy_multiplier = 2.8 * pulse * surge_mult
				beam_n.visible = true

func _has_living_overseer() -> bool:
	if m == null or m.overseer_ids.is_empty():
		return false
	for oid in m.overseer_ids:
		for e in m.entities:
			if str(e.get("id", "")) == str(oid) and int(e.get("hp", 0)) > 0:
				return true
	return false

# ==============================================================================
# Live 3D Elemental Surfaces (Batched ArrayMeshes) & 3D Vertical Waterfalls
# ==============================================================================

func _compute_surface_sig() -> String:
	return "%d|%d|%d|%d|%d|%d|%d" % [
		m.surfaces.size(), m.oil_slick.size(), m.burning_oil_water.size(),
		m.air_gases.size(), m.wet_film.size(), m.oil_film.size(), m.fluid_sim_tick
	]

func _emit_organic_surface_mesh(st: SurfaceTool, active_cells: Dictionary, y_bias: float, subdiv_2x2: bool = false) -> void:
	if active_cells.is_empty():
		return
	# Emit each active cell + its same-elevation non-wall/non-chasm dry perimeter apron strictly ONCE
	# so organic metaball shorelines feather cleanly with ZERO overlapping transparent double-blends
	# and NEVER float off cliff drop-offs or chasm edges!
	var emitted: Dictionary = {} # Vector2i -> float y_height
	for k in active_cells.keys():
		var gp: Vector2i = k
		var cell_h: float = float(active_cells[gp])
		var elev: int = int(m.elevation.get(gp, 1))
		emitted[gp] = cell_h
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var nb := Vector2i(gp.x + dx, gp.y + dy)
				if nb.x <= 0 or nb.y <= 0 or nb.x >= m.map_w - 1 or nb.y >= m.map_h - 1:
					continue
				if active_cells.has(nb) or emitted.has(nb):
					continue
				if m.walls.has(nb) or m.chasms.has(nb):
					continue
				if int(m.elevation.get(nb, 1)) != elev:
					continue
				emitted[nb] = cell_h

	for ck in emitted.keys():
		var gp: Vector2i = ck
		var py: float = float(emitted[gp])
		var x0: float = float(gp.x) * TILE_3D
		var x1: float = x0 + TILE_3D
		var z0: float = float(gp.y) * TILE_3D
		var z1: float = z0 + TILE_3D
		if subdiv_2x2:
			var xm: float = (x0 + x1) * 0.5
			var zm: float = (z0 + z1) * 0.5
			Builder._add_quad(st, Vector3(x0, py, z0), Vector3(xm, py, z0), Vector3(xm, py, zm), Vector3(x0, py, zm), Vector3.UP)
			Builder._add_quad(st, Vector3(xm, py, z0), Vector3(x1, py, z0), Vector3(x1, py, zm), Vector3(xm, py, zm), Vector3.UP)
			Builder._add_quad(st, Vector3(x0, py, zm), Vector3(xm, py, zm), Vector3(xm, py, z1), Vector3(x0, py, z1), Vector3.UP)
			Builder._add_quad(st, Vector3(xm, py, zm), Vector3(x1, py, zm), Vector3(x1, py, z1), Vector3(xm, py, z1), Vector3.UP)
		else:
			Builder._add_quad(st, Vector3(x0, py, z0), Vector3(x1, py, z0), Vector3(x1, py, z1), Vector3(x0, py, z1), Vector3.UP)

func _sync_surfaces_3d(delta: float = 0.0) -> void:
	if m == null or surfaces_root == null:
		return
	# O(1) quick signature + 15 Hz idle full-hash gate (immediate whenever any surface count or fluid tick changes!)
	var quick_sig: int = (
		m.surfaces.size() * 31
		+ m.oil_slick.size() * 131
		+ m.burning_oil_water.size() * 521
		+ m.air_gases.size() * 2053
		+ m.wet_film.size() * 8209
		+ m.oil_film.size() * 32771
		+ m.fluid_sim_tick * 131071
	)
	if delta > 0.0:
		_surface_hash_accum += delta
		if _last_surface_sig != "" and quick_sig == _last_surface_quick_sig and _surface_hash_accum < 0.065:
			return
	_surface_hash_accum = 0.0
	_last_surface_quick_sig = quick_sig
	# Zero-allocation 64-bit per-element rolling hashes so static frames cost ~0.005 ms
	# AND fire-spread ticks ONLY rebuild fire_bed + changed fire clusters (never Water/Oil/Ice/Acid)!
	var h_water: int = 1469598103934665603
	var h_oil: int = 1469598103934665603
	var h_slick: int = 1469598103934665603
	var h_ice: int = 1469598103934665603
	var h_acid: int = 1469598103934665603
	var h_fire: int = 1469598103934665603
	var h_gas: int = 1469598103934665603
	for p in m.surfaces.keys():
		var gp: Vector2i = p
		var sk_h: String = str(m.surfaces[p])
		var pos_h: int = (gp.x * 73856093) ^ (gp.y * 19349663)
		match sk_h:
			"WET":
				var vol_w: int = int(m.liquid_volume.get(p, 2))
				h_water = ((h_water * 16777619) ^ pos_h ^ (vol_w * 2654435761)) & 0x7FFFFFFFFFFFFFFF
				if m.oil_slick.has(p):
					h_slick = ((h_slick * 16777619) ^ pos_h ^ 0x51) & 0x7FFFFFFFFFFFFFFF
				if m.burning_oil_water.has(p):
					h_fire = ((h_fire * 16777619) ^ pos_h ^ 0x11) & 0x7FFFFFFFFFFFFFFF
			"OIL":
				var vol_o: int = int(m.liquid_volume.get(p, 2))
				h_oil = ((h_oil * 16777619) ^ pos_h ^ (vol_o * 2654435761)) & 0x7FFFFFFFFFFFFFFF
			"ICE":
				h_ice = ((h_ice * 16777619) ^ pos_h ^ 0x44) & 0x7FFFFFFFFFFFFFFF
			"ACID":
				var vol_a: int = int(m.liquid_volume.get(p, 2))
				h_acid = ((h_acid * 16777619) ^ pos_h ^ (vol_a * 2654435761)) & 0x7FFFFFFFFFFFFFFF
			"BURNING":
				h_fire = ((h_fire * 16777619) ^ pos_h ^ 0x77) & 0x7FFFFFFFFFFFFFFF
			"STEAM", "SCALDING_STEAM", "SMOKE", "CORROSIVE_MIST", "ACID_MIST":
				h_gas = ((h_gas * 16777619) ^ pos_h ^ hash(sk_h)) & 0x7FFFFFFFFFFFFFFF
	for p_wf in m.wet_film.keys():
		var gp_wf: Vector2i = p_wf
		h_water = ((h_water * 16777619) ^ ((gp_wf.x * 41234567) ^ (gp_wf.y * 91827364) ^ 0x22)) & 0x7FFFFFFFFFFFFFFF
	for p_of in m.oil_film.keys():
		var gp_of: Vector2i = p_of
		h_oil = ((h_oil * 16777619) ^ ((gp_of.x * 61234567) ^ (gp_of.y * 71827364) ^ 0x33)) & 0x7FFFFFFFFFFFFFFF
	for p_ag in m.air_gases.keys():
		var gp_a: Vector2i = p_ag
		var ag_v: Variant = m.air_gases[p_ag]
		var ag_kh: int = hash((ag_v as Dictionary).get("kind", "")) if (ag_v is Dictionary) else hash(ag_v)
		h_gas = ((h_gas * 16777619) ^ ((gp_a.x * 15485863) ^ (gp_a.y * 32452843) ^ ag_kh)) & 0x7FFFFFFFFFFFFFFF

	var h_liq1: int = ((((h_water * 31) ^ (h_oil * 131)) ^ (h_ice * 521)) ^ (h_acid * 2053)) & 0x7FFFFFFFFFFFFFFF
	var h_liq2: int = ((h_fire * 31) ^ (h_slick * 131)) & 0x7FFFFFFFFFFFFFFF
	var h_sig: int = ((h_liq1 * 16777619) ^ (h_liq2 * 131071) ^ (h_gas * 8209)) & 0x7FFFFFFFFFFFFFFF
	var map_resized: bool = (_liquid_img == null or _liquid_tex == null or _fov_w != m.map_w or _fov_h != m.map_h)
	if not map_resized and _last_surface_sig != "" and h_sig == _last_surface_hash:
		return
	_last_surface_hash = h_sig
	_last_surface_sig = str(h_sig)

	if map_resized:
		_init_fov_texture(maxi(1, m.map_w), maxi(1, m.map_h))
		for lm in _liquid_shader_mats:
			lm.set_shader_parameter("liquid_tex", _liquid_tex)
			lm.set_shader_parameter("liquid_extra_tex", _liquid_extra_tex)
		var m_carp_r: ShaderMaterial = _mats.get("carpet_royal") as ShaderMaterial
		if m_carp_r != null and _carpet_burn_tex != null:
			m_carp_r.set_shader_parameter("carpet_burn_tex", _carpet_burn_tex)
		_surf_hash_water = -1
		_surf_hash_oil = -1
		_surf_hash_slick = -1
		_surf_hash_ice = -1
		_surf_hash_acid = -1
		_surf_hash_fire = -1
		_surf_hash_gas = -1
		_surf_hash_liquid_tex = -1
		_surf_hash_extra_tex = -1

	var water_dirty: bool = (h_water != _surf_hash_water)
	var oil_dirty: bool = (h_oil != _surf_hash_oil)
	var slick_dirty: bool = (h_slick != _surf_hash_slick)
	var ice_dirty: bool = (h_ice != _surf_hash_ice)
	var acid_dirty: bool = (h_acid != _surf_hash_acid)
	var fire_dirty: bool = (h_fire != _surf_hash_fire)
	var gas_dirty: bool = (h_gas != _surf_hash_gas)
	var liq1_dirty: bool = (h_liq1 != _surf_hash_liquid_tex) or water_dirty or oil_dirty or ice_dirty or acid_dirty
	var liq2_dirty: bool = (h_liq2 != _surf_hash_extra_tex) or fire_dirty or slick_dirty

	_surf_hash_water = h_water
	_surf_hash_oil = h_oil
	_surf_hash_slick = h_slick
	_surf_hash_ice = h_ice
	_surf_hash_acid = h_acid
	_surf_hash_fire = h_fire
	_surf_hash_gas = h_gas
	_surf_hash_liquid_tex = h_liq1
	_surf_hash_extra_tex = h_liq2

	var water_cells: Dictionary = {}
	var oil_cells: Dictionary = {}
	var slick_cells: Dictionary = {}
	var acid_cells: Dictionary = {}
	var ice_cells: Dictionary = {}
	var fire_bed_cells: Dictionary = {}
	var wanted_fires: Dictionary = {}

	var adj_walls_1: Dictionary = {}
	var adj_walls_2: Dictionary = {}
	var rebuild_fluid_xz: bool = (water_dirty or oil_dirty or acid_dirty)
	if rebuild_fluid_xz:
		_water_tile_xz.clear()

	if liq1_dirty:
		_liquid_img.fill(Color(0.0, 0.0, 0.0, 0.0))
	if liq2_dirty:
		_liquid_extra_img.fill(Color(0.0, 0.0, 0.0, 0.0))

	if liq1_dirty or liq2_dirty:
		for p in m.surfaces.keys():
			var gp: Vector2i = p
			if m.chasms.has(gp) or m.walls.has(gp):
				continue
			if gp.x < 0 or gp.y < 0 or gp.x >= _fov_w or gp.y >= _fov_h:
				continue
			var sk: String = str(m.surfaces[p])
			var fy: float = Builder.elev_to_y(int(m.elevation.get(gp, 1)))
			match sk:
				"WET":
					if liq1_dirty:
						var vol_w2: int = int(m.liquid_volume.get(gp, 2))
						var dens_w: float = 1.0 if vol_w2 >= 3 else (0.88 if vol_w2 == 2 else 0.74)
						var c1w: Color = _liquid_img.get_pixel(gp.x, gp.y)
						c1w.r = maxf(c1w.r, dens_w)
						_liquid_img.set_pixel(gp.x, gp.y, c1w)
						if water_dirty:
							water_cells[gp] = fy + 0.095
						if rebuild_fluid_xz:
							_water_tile_xz.append(Vector2((float(gp.x) + 0.5) * TILE_3D, (float(gp.y) + 0.5) * TILE_3D))
						for off_w1 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
							var nw1: Vector2i = gp + off_w1
							if m.walls.has(nw1):
								adj_walls_1[nw1] = true
					if liq2_dirty:
						var has_sl: bool = m.oil_slick.has(gp)
						var has_bow: bool = m.burning_oil_water.has(gp)
						if has_sl or has_bow:
							var c2w: Color = _liquid_extra_img.get_pixel(gp.x, gp.y)
							if has_sl:
								c2w.g = maxf(c2w.g, 0.94)
								if slick_dirty:
									slick_cells[gp] = fy + 0.112
							if has_bow:
								c2w.r = maxf(c2w.r, 0.94)
								if fire_dirty:
									fire_bed_cells[gp] = fy + 0.118
									wanted_fires[gp] = fy + 0.110
							_liquid_extra_img.set_pixel(gp.x, gp.y, c2w)
							for off_w2 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
								var nw2: Vector2i = gp + off_w2
								if m.walls.has(nw2):
									adj_walls_2[nw2] = true
				"OIL":
					if liq1_dirty:
						var vol_o2: int = int(m.liquid_volume.get(gp, 2))
						var dens_o: float = 1.0 if vol_o2 >= 3 else (0.88 if vol_o2 == 2 else 0.74)
						var c1o: Color = _liquid_img.get_pixel(gp.x, gp.y)
						c1o.g = maxf(c1o.g, dens_o)
						_liquid_img.set_pixel(gp.x, gp.y, c1o)
						if oil_dirty:
							oil_cells[gp] = fy + 0.052
						if rebuild_fluid_xz:
							_water_tile_xz.append(Vector2((float(gp.x) + 0.5) * TILE_3D, (float(gp.y) + 0.5) * TILE_3D))
						for off_o1 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
							var no1: Vector2i = gp + off_o1
							if m.walls.has(no1):
								adj_walls_1[no1] = true
				"ICE":
					if liq1_dirty:
						var c1i: Color = _liquid_img.get_pixel(gp.x, gp.y)
						c1i.a = maxf(c1i.a, 0.96)
						_liquid_img.set_pixel(gp.x, gp.y, c1i)
						if ice_dirty:
							ice_cells[gp] = fy + 0.050
						for off_i1 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
							var ni1: Vector2i = gp + off_i1
							if m.walls.has(ni1):
								adj_walls_1[ni1] = true
				"ACID":
					if liq1_dirty:
						var c1a: Color = _liquid_img.get_pixel(gp.x, gp.y)
						c1a.b = maxf(c1a.b, 0.96)
						_liquid_img.set_pixel(gp.x, gp.y, c1a)
						if acid_dirty:
							acid_cells[gp] = fy + 0.068
						if rebuild_fluid_xz:
							_water_tile_xz.append(Vector2((float(gp.x) + 0.5) * TILE_3D, (float(gp.y) + 0.5) * TILE_3D))
						for off_a1 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
							var na1: Vector2i = gp + off_a1
							if m.walls.has(na1):
								adj_walls_1[na1] = true
				"BURNING":
					if liq2_dirty:
						var c2f: Color = _liquid_extra_img.get_pixel(gp.x, gp.y)
						c2f.r = maxf(c2f.r, 0.98)
						_liquid_extra_img.set_pixel(gp.x, gp.y, c2f)
						if fire_dirty:
							fire_bed_cells[gp] = fy + 0.044
							wanted_fires[gp] = fy + 0.036
						for off_f2 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
							var nf2: Vector2i = gp + off_f2
							if m.walls.has(nf2):
								adj_walls_2[nf2] = true

	# Thin glistening Wet Films & flammable Oil Residue Films (only when liq1 changed!)
	if liq1_dirty:
		for wf_p in m.wet_film.keys():
			var gp_w: Vector2i = wf_p
			if m.surfaces.has(gp_w) or m.chasms.has(gp_w) or m.walls.has(gp_w):
				continue
			if gp_w.x >= 0 and gp_w.y >= 0 and gp_w.x < _fov_w and gp_w.y < _fov_h:
				var cw: Color = _liquid_img.get_pixel(gp_w.x, gp_w.y)
				cw.r = maxf(cw.r, 0.56)
				_liquid_img.set_pixel(gp_w.x, gp_w.y, cw)
				if water_dirty:
					water_cells[gp_w] = Builder.elev_to_y(int(m.elevation.get(gp_w, 1))) + 0.095
				if rebuild_fluid_xz:
					_water_tile_xz.append(Vector2((float(gp_w.x) + 0.5) * TILE_3D, (float(gp_w.y) + 0.5) * TILE_3D))
				for off_wf in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nwf: Vector2i = gp_w + off_wf
					if m.walls.has(nwf):
						adj_walls_1[nwf] = true
		for of_p in m.oil_film.keys():
			var gp_o: Vector2i = of_p
			if m.surfaces.has(gp_o) or m.chasms.has(gp_o) or m.walls.has(gp_o):
				continue
			if gp_o.x >= 0 and gp_o.y >= 0 and gp_o.x < _fov_w and gp_o.y < _fov_h:
				var co: Color = _liquid_img.get_pixel(gp_o.x, gp_o.y)
				co.g = maxf(co.g, 0.58)
				_liquid_img.set_pixel(gp_o.x, gp_o.y, co)
				if oil_dirty:
					oil_cells[gp_o] = Builder.elev_to_y(int(m.elevation.get(gp_o, 1))) + 0.052
				if rebuild_fluid_xz:
					_water_tile_xz.append(Vector2((float(gp_o.x) + 0.5) * TILE_3D, (float(gp_o.y) + 0.5) * TILE_3D))
				for off_of in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nof: Vector2i = gp_o + off_of
					if m.walls.has(nof):
						adj_walls_1[nof] = true

		# O(active) Wall-Hugging Density Propagation for _liquid_img (visits ~15 adjacent walls instead of 800+!)
		for wp1 in adj_walls_1.keys():
			var wgp1: Vector2i = wp1
			if wgp1.x < 0 or wgp1.y < 0 or wgp1.x >= _fov_w or wgp1.y >= _fov_h:
				continue
			var mr: float = 0.0
			var mg: float = 0.0
			var mb: float = 0.0
			var ma_c: float = 0.0
			for off4 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var np4: Vector2i = wgp1 + off4
				if np4.x < 0 or np4.y < 0 or np4.x >= _fov_w or np4.y >= _fov_h or m.walls.has(np4) or m.chasms.has(np4):
					continue
				var nc1: Color = _liquid_img.get_pixel(np4.x, np4.y)
				mr = maxf(mr, nc1.r)
				mg = maxf(mg, nc1.g)
				mb = maxf(mb, nc1.b)
				ma_c = maxf(ma_c, nc1.a)
			if mr > 0.01 or mg > 0.01 or mb > 0.01 or ma_c > 0.01:
				_liquid_img.set_pixel(wgp1.x, wgp1.y, Color(mr * 0.98, mg * 0.98, mb * 0.98, ma_c * 0.98))
		_liquid_tex.update(_liquid_img)

	if liq2_dirty:
		# O(active) Wall-Hugging Density Propagation for _liquid_extra_img (fire_bed & oil_slick only!)
		for wp2 in adj_walls_2.keys():
			var wgp2: Vector2i = wp2
			if wgp2.x < 0 or wgp2.y < 0 or wgp2.x >= _fov_w or wgp2.y >= _fov_h:
				continue
			var mfr: float = 0.0
			var mfg: float = 0.0
			for off4 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var np4: Vector2i = wgp2 + off4
				if np4.x < 0 or np4.y < 0 or np4.x >= _fov_w or np4.y >= _fov_h or m.walls.has(np4) or m.chasms.has(np4):
					continue
				var nc2: Color = _liquid_extra_img.get_pixel(np4.x, np4.y)
				mfr = maxf(mfr, nc2.r)
				mfg = maxf(mfg, nc2.g)
			if mfr > 0.01 or mfg > 0.01:
				_liquid_extra_img.set_pixel(wgp2.x, wgp2.y, Color(mfr * 0.98, mfg * 0.98, 0.0, 0.0))
		_liquid_extra_tex.update(_liquid_extra_img)

	# Helper to rebuild ONLY a dirty surface mesh (1 draw call per active element, zero redundant rebuilds!)
	var commit_surf_mesh := func(k_s: String, cells_s: Dictionary, y_bias_s: float, sub_s: bool, mat_s: Material) -> void:
		var mi_s: MeshInstance3D = _surface_meshes.get(k_s) as MeshInstance3D
		if cells_s.is_empty():
			if mi_s != null and is_instance_valid(mi_s):
				mi_s.visible = false
			return
		var st_s := SurfaceTool.new()
		st_s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_emit_organic_surface_mesh(st_s, cells_s, y_bias_s, sub_s)
		var mesh_s: ArrayMesh = st_s.commit()
		if mesh_s != null and mesh_s.get_surface_count() > 0:
			if mi_s == null or not is_instance_valid(mi_s):
				mi_s = MeshInstance3D.new()
				mi_s.name = "Surface3D_%s" % k_s
				mi_s.material_override = mat_s
				mi_s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				surfaces_root.add_child(mi_s)
				_surface_meshes[k_s] = mi_s
			mi_s.mesh = mesh_s
			mi_s.visible = true
		elif mi_s != null and is_instance_valid(mi_s):
			mi_s.visible = false

	if water_dirty:
		commit_surf_mesh.call("water", water_cells, 0.095, true, _mats["water"])
	if oil_dirty:
		commit_surf_mesh.call("oil", oil_cells, 0.052, false, _mats["oil"])
	if slick_dirty:
		commit_surf_mesh.call("oil_slick", slick_cells, 0.112, false, _mats["oil_slick"])
	if ice_dirty:
		commit_surf_mesh.call("ice", ice_cells, 0.050, false, _mats["ice"])
	if acid_dirty:
		commit_surf_mesh.call("acid", acid_cells, 0.068, false, _mats["acid"])

	if fire_dirty:
		# Unify fire-bed plane height across connected same-elevation fire patches (eliminates 7cm tile-step seams!)
		if not fire_bed_cells.is_empty():
			var fb_seen: Dictionary = {}
			for fb_k in fire_bed_cells.keys():
				var seed_fb: Vector2i = fb_k
				if fb_seen.has(seed_fb):
					continue
				var seed_el: int = int(m.elevation.get(seed_fb, 1))
				var comp: Array[Vector2i] = []
				var q_fb: Array[Vector2i] = [seed_fb]
				fb_seen[seed_fb] = true
				var max_h: float = float(fire_bed_cells[seed_fb])
				var head_fb: int = 0
				while head_fb < q_fb.size():
					var cur_fb: Vector2i = q_fb[head_fb]
					head_fb += 1
					comp.append(cur_fb)
					max_h = maxf(max_h, float(fire_bed_cells[cur_fb]))
					for d_fb in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var n_fb: Vector2i = cur_fb + d_fb
						if fire_bed_cells.has(n_fb) and not fb_seen.has(n_fb) and int(m.elevation.get(n_fb, 1)) == seed_el:
							fb_seen[n_fb] = true
							q_fb.append(n_fb)
				for c_fb in comp:
					fire_bed_cells[c_fb] = max_h
		commit_surf_mesh.call("fire_bed", fire_bed_cells, 0.044, false, _mats["fire_bed"])

		# Incrementally Sync Continuous Edge-Bridging 3D Mantaflow Fire Clusters on Burning Tiles!
		for fp in _fire_cluster_nodes.keys().duplicate():
			if not wanted_fires.has(fp):
				var fn: Variant = _fire_cluster_nodes[fp]
				if is_instance_valid(fn):
					(fn as Node).queue_free()
				_fire_cluster_nodes.erase(fp)
				_fire_cluster_sigs.erase(fp)
		for fp in wanted_fires.keys():
			var gp_f: Vector2i = fp
			var adj_e: bool = wanted_fires.has(gp_f + Vector2i(1, 0))
			var adj_s: bool = wanted_fires.has(gp_f + Vector2i(0, 1))
			var is_oil_w: bool = m.burning_oil_water.has(gp_f)
			var fsig: String = "%d%d%d" % [1 if adj_e else 0, 1 if adj_s else 0, 1 if is_oil_w else 0]
			if not _fire_cluster_nodes.has(fp) or str(_fire_cluster_sigs.get(fp, "")) != fsig:
				if _fire_cluster_nodes.has(fp):
					var old_fn: Variant = _fire_cluster_nodes[fp]
					if is_instance_valid(old_fn):
						(old_fn as Node).queue_free()
				var f_mat: Material = _mats.get("fire_oil", _mats["fire"]) if is_oil_w else _mats["fire"]
				var fn_new := Builder._make_3d_ground_fire_cluster(gp_f, f_mat, adj_e, adj_s, is_oil_w, _mats.get("fire_smoke"))
				fn_new.position = Vector3((float(gp_f.x) + 0.5) * TILE_3D, float(wanted_fires[fp]), (float(gp_f.y) + 0.5) * TILE_3D)
				surfaces_root.add_child(fn_new)
				_fire_cluster_nodes[fp] = fn_new
				_fire_cluster_sigs[fp] = fsig

		# Sync Pooled Thermal Heat-Haze Shimmer Cards above active fire patches (reuses up to 5 pooled MIs + shared unit quad!)
		for hi_p in range(_fire_haze_nodes.size() - 1, -1, -1):
			if not is_instance_valid(_fire_haze_nodes[hi_p]):
				_fire_haze_nodes.remove_at(hi_p)
		var haze_used: int = 0
		if _mats.has("heat_haze") and not wanted_fires.is_empty():
			var visited_h: Dictionary = {}
			var haze_q: QuadMesh = _vfx_unit_quad if _vfx_unit_quad != null else QuadMesh.new()
			for fp_h in wanted_fires.keys():
				if haze_used >= 5:
					break
				var seed_gp: Vector2i = fp_h
				if visited_h.has(seed_gp):
					continue
				var q_h: Array[Vector2i] = [seed_gp]
				visited_h[seed_gp] = true
				var sum_pos := Vector3.ZERO
				var cnt_h: int = 0
				var head_h: int = 0
				while head_h < q_h.size() and cnt_h < 24:
					var cur_h: Vector2i = q_h[head_h]
					head_h += 1
					sum_pos += Vector3((float(cur_h.x) + 0.5) * TILE_3D, float(wanted_fires[cur_h]), (float(cur_h.y) + 0.5) * TILE_3D)
					cnt_h += 1
					for dh in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var nh: Vector2i = cur_h + dh
						if wanted_fires.has(nh) and not visited_h.has(nh):
							visited_h[nh] = true
							q_h.append(nh)
				if cnt_h > 0:
					var cent_h: Vector3 = sum_pos / float(cnt_h)
					var h_span: float = clampf(1.9 + sqrt(float(cnt_h)) * 1.35, 2.2, 6.2)
					var h_tall: float = clampf(h_span * 0.72, 2.0, 4.2)
					var h_mi: MeshInstance3D = null
					if haze_used < _fire_haze_nodes.size():
						h_mi = _fire_haze_nodes[haze_used]
					else:
						h_mi = MeshInstance3D.new()
						h_mi.name = "FireHeatHaze_%d" % haze_used
						h_mi.mesh = haze_q
						h_mi.material_override = _mats["heat_haze"]
						h_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						h_mi.layers = 2
						surfaces_root.add_child(h_mi)
						_fire_haze_nodes.append(h_mi)
					h_mi.position = cent_h + Vector3(0.0, h_tall * 0.52, 0.0)
					h_mi.scale = Vector3(h_span, h_tall, 1.0)
					h_mi.visible = true
					haze_used += 1
		for hi_off in range(haze_used, _fire_haze_nodes.size()):
			_fire_haze_nodes[hi_off].visible = false

	if gas_dirty:
		# Sync Depth-Faded, 3D Cauliflower-Relit Volumetric Air Clouds (Smoke, Explosive Brimstone Gas, Steam, Corrosive Mist)
		var wanted_gas: Dictionary = {}
		for gp_s in m.surfaces.keys():
			var sv: String = str(m.surfaces[gp_s])
			if sv in ["STEAM", "SCALDING_STEAM", "SMOKE", "CORROSIVE_MIST", "ACID_MIST"]:
				wanted_gas[gp_s] = sv
		for gp_g in m.air_gases.keys():
			var ag_raw: Variant = m.air_gases[gp_g]
			var ag_k: String = str((ag_raw as Dictionary).get("kind", "STEAM")) if (ag_raw is Dictionary) else str(ag_raw)
			if ag_k != "":
				wanted_gas[gp_g] = ag_k
		for gp_k in _gas_cloud_nodes.keys().duplicate():
			if not wanted_gas.has(gp_k) or str(_gas_cloud_kinds.get(gp_k, "")) != str(wanted_gas[gp_k]):
				var gn: Variant = _gas_cloud_nodes[gp_k]
				if is_instance_valid(gn):
					(gn as Node).queue_free()
				_gas_cloud_nodes.erase(gp_k)
				_gas_cloud_kinds.erase(gp_k)
		for gp_k in wanted_gas.keys():
			if not _gas_cloud_nodes.has(gp_k):
				var gkind: String = str(wanted_gas[gp_k])
				var mat_keys: PackedStringArray = _resolve_gas_mat_keys(gkind)
				var gmat_ground: Material = _mats.get(mat_keys[0], _mats.get("gas_steam")) as Material
				var gmat_puff: Material = _mats.get(mat_keys[1], gmat_ground) as Material
				var gp_v: Vector2i = gp_k
				var gy: float = Builder.elev_to_y(int(m.elevation.get(gp_v, 1)))

				var h1: float = fposmod(sin(float(gp_v.x) * 12.9898 + float(gp_v.y) * 78.233) * 43758.5453, 1.0)
				var h2: float = fposmod(sin(float(gp_v.x) * 39.346 + float(gp_v.y) * 11.135) * 24634.6345, 1.0)
				var h3: float = fposmod(sin(float(gp_v.x) * 93.989 + float(gp_v.y) * 67.345) * 19532.1357, 1.0)

				var nb_cnt: int = 0
				for nb_d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if str(wanted_gas.get(gp_v + nb_d, "")) == gkind:
						nb_cnt += 1
				var dome_lift: float = 0.22 if nb_cnt >= 3 else (-0.10 if nb_cnt <= 1 else 0.04)
				var dome_sc: float = 1.10 if nb_cnt >= 3 else (0.88 if nb_cnt <= 1 else 0.98)

				var collar_y: float = 0.20 if gkind == "EXPLOSIVE_GAS" else (0.24 if gkind in ["CORROSIVE_MIST", "ACID_MIST"] else 0.26)
				var puff1_y: float = (0.58 if gkind == "EXPLOSIVE_GAS" else (0.76 if gkind in ["CORROSIVE_MIST", "ACID_MIST"] else (0.82 if gkind == "SMOKE" else 0.90))) + dome_lift * 0.55
				var puff2_y: float = (0.94 if gkind == "EXPLOSIVE_GAS" else (1.28 if gkind in ["CORROSIVE_MIST", "ACID_MIST"] else (1.44 if gkind == "SMOKE" else 1.54))) + dome_lift
				var w_mult: float = (1.06 if gkind == "EXPLOSIVE_GAS" else (1.04 if gkind == "SMOKE" else 0.98)) * dome_sc
				var h_mult: float = (0.84 if gkind == "EXPLOSIVE_GAS" else (1.08 if gkind == "SMOKE" else 1.04)) * dome_sc

				var cn := Node3D.new()
				var m_h := MeshInstance3D.new()
				m_h.mesh = _gas_collar_mesh if _gas_collar_mesh != null else QuadMesh.new()
				m_h.rotation_degrees = Vector3(-90.0, h1 * 360.0, 0.0)
				m_h.position = Vector3((h2 - 0.5) * 0.56, collar_y, (h3 - 0.5) * 0.56)
				var sc_col: float = lerpf(0.84, 1.12, h1) * w_mult
				m_h.scale = Vector3(sc_col, sc_col, 1.0)
				m_h.material_override = gmat_ground
				m_h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				cn.add_child(m_h)

				var m_p0 := MeshInstance3D.new()
				m_p0.mesh = _gas_puff_mesh if _gas_puff_mesh != null else QuadMesh.new()
				m_p0.position = Vector3((h1 - 0.5) * 0.92, puff1_y + (h2 - 0.5) * 0.34, (h3 - 0.5) * 0.84)
				var sc0: float = lerpf(0.84, 1.18, h2)
				m_p0.scale = Vector3(sc0 * w_mult, sc0 * h_mult, sc0)
				m_p0.material_override = gmat_puff
				m_p0.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				cn.add_child(m_p0)

				var m_p1 := MeshInstance3D.new()
				m_p1.mesh = _gas_puff_mesh if _gas_puff_mesh != null else QuadMesh.new()
				m_p1.position = Vector3(-(h1 - 0.5) * 0.86 + (h3 - 0.5) * 0.38, puff2_y + (h1 - 0.5) * 0.42, -(h3 - 0.5) * 0.82 + (h2 - 0.5) * 0.38)
				var sc1: float = lerpf(0.74, 1.12, h3)
				m_p1.scale = Vector3(sc1 * w_mult, sc1 * h_mult, sc1)
				m_p1.material_override = gmat_puff
				m_p1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				cn.add_child(m_p1)

				cn.position = Vector3((float(gp_v.x) + 0.5) * TILE_3D, gy, (float(gp_v.y) + 0.5) * TILE_3D)
				surfaces_root.add_child(cn)
				_gas_cloud_nodes[gp_k] = cn
				_gas_cloud_kinds[gp_k] = gkind

				if not _suppress_gas_birth_puffs and cn.is_inside_tree():
					cn.scale = Vector3(0.24, 0.18, 0.24)
					var gtw := cn.create_tween()
					gtw.tween_property(cn, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
					if gkind in ["SMOKE", "EXPLOSIVE_GAS"]:
						_spawn_gas_birth_puff_3d(cn.position, gkind)

	# Sync Sparse Pooled Rising 3D Acid Fumes ONLY when acid surfaces changed!
	if acid_dirty:
		_sync_acid_fume_wisps_3d(acid_cells)

func _resolve_gas_mat_keys(gkind: String) -> PackedStringArray:
	match gkind:
		"EXPLOSIVE_GAS":
			return PackedStringArray(["gas_explosive", "gas_explosive_puff"])
		"SMOKE":
			return PackedStringArray(["gas_smoke", "gas_smoke_puff"])
		"CORROSIVE_MIST", "ACID_MIST":
			return PackedStringArray(["gas_corrosive", "gas_corrosive_puff"])
		_:
			return PackedStringArray(["gas_steam", "gas_steam_puff"])

func _spawn_gas_birth_puff_3d(base_p3: Vector3, gkind: String) -> void:
	if not active or vfx_root == null or _blast_smoke_shader == null or DisplayServer.get_name() == "headless":
		return
	var cur_fr: int = Engine.get_process_frames()
	if cur_fr != _gas_birth_puff_frame:
		_gas_birth_puff_frame = cur_fr
		_gas_birth_puff_count = 0
	if _gas_birth_puff_count >= 3:
		return
	var blast_sheet: Texture2D = _get_flipbook_tex("BLAST_SMOKE")
	if blast_sheet == null:
		return
	_gas_birth_puff_count += 1

	var is_exp: bool = (gkind == "EXPLOSIVE_GAS")
	var fluid_tex: Texture2D = _get_flipbook_tex("FIRE_FLUID")
	var p_mi := MeshInstance3D.new()
	p_mi.mesh = _vfx_unit_quad if _vfx_unit_quad != null else QuadMesh.new()
	var p0: Vector3 = base_p3 + Vector3(0.0, 0.85 if is_exp else 1.05, 0.0)
	p_mi.position = p0
	var p_sz: float = 3.15
	p_mi.scale = Vector3(0.62 * p_sz, 0.62 * p_sz, 1.0)
	p_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var smat := ShaderMaterial.new()
	smat.shader = _blast_smoke_shader
	smat.render_priority = 5
	smat.set_shader_parameter("smoke_sheet", blast_sheet)
	if fluid_tex != null:
		smat.set_shader_parameter("fluid_tex", fluid_tex)
	smat.set_shader_parameter("grid_n", 6.0)
	smat.set_shader_parameter("progress", 0.0)
	smat.set_shader_parameter("max_opacity", 0.62 if is_exp else 0.68)
	smat.set_shader_parameter("soft_depth", 0.62)
	smat.set_shader_parameter("smoke_mode", 0.0)
	smat.set_shader_parameter("flip_x", 1.0 if randf() > 0.5 else 0.0)
	smat.set_shader_parameter("ember_heat", 0.24 if is_exp else 0.08)
	smat.set_shader_parameter("smoke_dark", Color(0.085, 0.058, 0.018) if is_exp else Color(0.022, 0.025, 0.034))
	smat.set_shader_parameter("smoke_lit", Color(0.68, 0.54, 0.20) if is_exp else Color(0.34, 0.37, 0.44))
	smat.set_shader_parameter("ember_col", Color(1.35, 0.85, 0.22) if is_exp else Color(1.10, 0.52, 0.16))
	p_mi.material_override = smat
	vfx_root.add_child(p_mi)
	if not p_mi.is_inside_tree():
		p_mi.queue_free()
		return
	var tw := p_mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(p_mi, "position", p0 + Vector3(0.0, 0.32 if is_exp else 0.52, 0.0), 0.85).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(p_mi, "scale", Vector3(1.18 * p_sz, 1.18 * p_sz, 1.0), 0.85).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(v: float):
		if is_instance_valid(p_mi) and p_mi.material_override == smat:
			smat.set_shader_parameter("progress", v)
	, 0.0, 1.0, 0.85)
	tw.chain().tween_callback(p_mi.queue_free)

func _sync_acid_fume_wisps_3d(acid_cells: Dictionary) -> void:
	# Prune invalid pool slots defensively
	for i in range(_acid_fume_nodes.size() - 1, -1, -1):
		if not is_instance_valid(_acid_fume_nodes[i]):
			_acid_fume_nodes.remove_at(i)
	var fume_mat: Material = _mats.get("gas_corrosive_puff", _mats.get("gas_corrosive")) as Material
	var used_cnt: int = 0
	if not acid_cells.is_empty() and surfaces_root != null and fume_mat != null:
		var visited_a: Dictionary = {}
		for ak in acid_cells.keys():
			if used_cnt >= MAX_ACID_FUME_WISPS:
				break
			var seed_a: Vector2i = ak
			if visited_a.has(seed_a):
				continue
			var q_a: Array[Vector2i] = [seed_a]
			visited_a[seed_a] = true
			var sum_p := Vector3.ZERO
			var cnt_a: int = 0
			var head_a: int = 0
			while head_a < q_a.size() and cnt_a < 28:
				var cur_a: Vector2i = q_a[head_a]
				head_a += 1
				sum_p += Vector3((float(cur_a.x) + 0.5) * TILE_3D, float(acid_cells[cur_a]), (float(cur_a.y) + 0.5) * TILE_3D)
				cnt_a += 1
				for da in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var na: Vector2i = cur_a + da
					if acid_cells.has(na) and not visited_a.has(na):
						visited_a[na] = true
						q_a.append(na)
			if cnt_a > 0:
				var cent_a: Vector3 = sum_p / float(cnt_a)
				var mi_f: MeshInstance3D = null
				if used_cnt < _acid_fume_nodes.size():
					mi_f = _acid_fume_nodes[used_cnt]
				else:
					mi_f = MeshInstance3D.new()
					mi_f.name = "AcidFumeWisp_%d" % used_cnt
					mi_f.mesh = _acid_fume_mesh if _acid_fume_mesh != null else QuadMesh.new()
					mi_f.material_override = fume_mat
					mi_f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					surfaces_root.add_child(mi_f)
					_acid_fume_nodes.append(mi_f)
				var sc_f: float = clampf(0.84 + sqrt(float(cnt_a)) * 0.16, 0.84, 1.38)
				mi_f.position = cent_a + Vector3(0.0, 0.92 * sc_f, 0.0)
				mi_f.scale = Vector3(sc_f, sc_f, sc_f)
				mi_f.visible = true
				used_cnt += 1
	for hi in range(used_cnt, _acid_fume_nodes.size()):
		if is_instance_valid(_acid_fume_nodes[hi]):
			_acid_fume_nodes[hi].visible = false

func _update_gas_atmosphere_3d(delta: float, hero_3d_opt: Vector3 = Vector3(1e9, 0.0, 0.0)) -> void:
	if m == null or _gas_shader_mats.is_empty():
		return
	# Zero-gas early-out: skip full entity/sconce scan + 72 Vulkan uniform uploads when zero gas/fume/waterfall clouds exist!
	var has_any_gas_vis: bool = (not _gas_cloud_nodes.is_empty()) or (not _waterfall_3d_nodes.is_empty())
	if not has_any_gas_vis:
		for af_n in _acid_fume_nodes:
			if is_instance_valid(af_n) and af_n.visible:
				has_any_gas_vis = true
				break
	if not has_any_gas_vis:
		return
	var dt: float = clampf(delta, 0.004, 0.05)
	var hero_3d: Vector3 = hero_3d_opt
	if hero_3d.x > 1e8:
		var hw2: Vector2 = m.player_ent.get("wpos", Vector2(144.0, 144.0)) if not m.player_ent.is_empty() else Vector2(144.0, 144.0)
		hero_3d = Vector3(hw2.x * SCALE_2D_TO_3D, sample_height_3d(hw2), hw2.y * SCALE_2D_TO_3D)

	# 1. Interactive Hero Smoke/Gas Parting (smoothly ramped on walk/sprint/dash so parting feels physical!)
	var h_xz := Vector2(hero_3d.x, hero_3d.z)
	var pv_2d: Vector2 = m.player_ent.get("vel", Vector2.ZERO) if not m.player_ent.is_empty() else Vector2.ZERO
	var pv_3d_xz := Vector2(pv_2d.x * SCALE_2D_TO_3D, pv_2d.y * SCALE_2D_TO_3D)
	var spd_m: float = pv_3d_xz.length()
	var is_airborne_g: bool = (m.realtime != null and m.realtime.is_player_airborne())
	var target_part: float = clampf(0.36 + (spd_m / 8.0) * 0.95 + (0.45 if is_airborne_g else 0.0), 0.36, 1.88)
	var part_rate: float = 11.0 if target_part > _gas_part_strength else 4.2
	_gas_part_strength = lerpf(_gas_part_strength, target_part, clampf(dt * part_rate, 0.0, 1.0))
	var target_vel_uv: Vector2 = (pv_3d_xz * 0.45).limit_length(3.5)
	_gas_part_vel_xz = _gas_part_vel_xz.lerp(target_vel_uv, clampf(dt * 8.5, 0.0, 1.0))

	# 2. Dominant Warm Under-Glow Light (nearest active Fire / Lit Brazier / Sconce / Flash OR Hero Lantern when lit!)
	var anchor_3d: Vector3 = hero_3d
	if not _gas_cloud_nodes.is_empty():
		var best_g_d2: float = 1e12
		for gnode_v in _gas_cloud_nodes.values():
			if is_instance_valid(gnode_v):
				var gn3 := gnode_v as Node3D
				var gd2: float = gn3.position.distance_squared_to(_cam_focus_3d)
				if gd2 < best_g_d2:
					best_g_d2 = gd2
					anchor_3d = gn3.position

	var best_score: float = 0.0
	var tgt_pos := Vector3(anchor_3d.x, -50.0, anchor_3d.z)
	var tgt_col := Color(1.32, 0.72, 0.24)
	var tgt_rad: float = 6.5
	var tgt_energy: float = 0.0
	var flk_f: float = 0.92 + 0.08 * sin(_time * 9.3) + 0.04 * cos(_time * 15.1)

	# 2a. Transient explosion / spell flashes (highest priority)
	for fd in _flash_lights:
		var fpos: Vector3 = fd["pos"]
		var d2_fl: float = fpos.distance_squared_to(anchor_3d)
		var frad: float = clampf(float(fd.get("range", 12.0)) * 0.85, 4.0, 15.0)
		if d2_fl <= (frad + 4.0) * (frad + 4.0):
			var ratio_fl: float = clampf(float(fd["ttl"]) / maxf(0.05, float(fd["max_ttl"])), 0.0, 1.0)
			var eng_fl: float = clampf(float(fd["energy"]) * 0.26 * ratio_fl, 0.0, 2.8)
			var sc_fl: float = eng_fl * 2.5 / (1.0 + d2_fl / (frad * frad))
			if sc_fl > best_score:
				best_score = sc_fl
				var fc_l: Color = fd["col"]
				tgt_pos = fpos
				tgt_col = Color(fc_l.r * 1.32, fc_l.g * 1.12, fc_l.b * 0.96)
				tgt_rad = frad
				tgt_energy = eng_fl

	# 2b. Active burning floor fire clusters (~2.4x priority over small hip lantern so roaring fire always bathes nearby smoke!)
	var checked_f: int = 0
	for fn_v in _fire_cluster_nodes.values():
		if checked_f >= 24:
			break
		checked_f += 1
		if not is_instance_valid(fn_v):
			continue
		var f3: Vector3 = (fn_v as Node3D).position + Vector3(0.0, 0.55, 0.0)
		var d2_f: float = f3.distance_squared_to(anchor_3d)
		if d2_f <= 121.0: # <= 11m
			var rad_f: float = 9.0
			var eng_f: float = 2.05 * flk_f
			var sc_f: float = eng_f * 2.4 / (1.0 + d2_f / (rad_f * rad_f))
			if sc_f > best_score:
				best_score = sc_f
				tgt_pos = f3
				tgt_col = Color(1.36, 0.70, 0.20)
				tgt_rad = rad_f
				tgt_energy = eng_f

	# 2c. Lit Braziers (~2.2x priority over small hip lantern so nearby braziers cast unmistakable molten-amber under-glow!)
	for e in m.entities:
		if e.get("kind") != "PROP" or int(e.get("hp", 0)) <= 0:
			continue
		if str(e.get("prop_kind", "")) == "BRAZIER" and bool(e.get("lit", true)) and not bool(e.get("tipped", false)):
			var b3: Vector3
			if e.has("wpos"):
				var bw2: Vector2 = e["wpos"]
				b3 = Vector3(bw2.x * SCALE_2D_TO_3D, sample_height_3d(bw2) + 1.15, bw2.y * SCALE_2D_TO_3D)
			else:
				var bp: Vector2i = e.get("pos", Vector2i(-99, -99))
				b3 = Vector3((float(bp.x) + 0.5) * TILE_3D, Builder.elev_to_y(int(m.elevation.get(bp, 1))) + 1.15, (float(bp.y) + 0.5) * TILE_3D)
			var d2_b: float = b3.distance_squared_to(anchor_3d)
			if d2_b <= 121.0: # <= 11m
				var rad_b: float = 8.8
				var eng_b: float = 1.85 * flk_f
				var sc_b: float = eng_b * 2.2 / (1.0 + d2_b / (rad_b * rad_b))
				if sc_b > best_score:
					best_score = sc_b
					tgt_pos = b3
					tgt_col = Color(1.32, 0.72, 0.24)
					tgt_rad = rad_b
					tgt_energy = eng_b

	# 2d. Lit Wall Sconces within warm under-glow reach
	if _level_data.has("sconce_nodes"):
		for sc_entry in (_level_data["sconce_nodes"] as Array):
			if not (sc_entry is Dictionary) or not bool((sc_entry as Dictionary).get("is_lit", true)):
				continue
			var s3: Vector3 = (sc_entry as Dictionary).get("world_3d", Vector3.ZERO)
			var d2_s: float = s3.distance_squared_to(anchor_3d)
			if d2_s <= 81.0: # <= 9m
				var rad_s: float = 7.0
				var eng_s: float = 1.15 * flk_f
				var sc_s: float = eng_s * 1.35 / (1.0 + d2_s / (rad_s * rad_s))
				if sc_s > best_score:
					best_score = sc_s
					tgt_pos = s3
					tgt_col = Color(1.22, 0.68, 0.24)
					tgt_rad = rad_s
					tgt_energy = eng_s

	# 2e. Hero Hip Lantern (ONLY when lit! Extinguishing with [L] stealth dims warm under-glow cleanly!)
	var lantern_on: bool = true
	var raw_ll: Variant = m.get("lantern_lit")
	if raw_ll != null:
		lantern_on = bool(raw_ll)
	elif hero_lantern != null:
		lantern_on = hero_lantern.visible and hero_lantern.light_energy > 2.0
	if lantern_on:
		var l3: Vector3 = hero_3d + Vector3(0.35, 1.35, 0.35)
		var d2_l: float = l3.distance_squared_to(anchor_3d)
		var rad_l: float = 6.5
		var eng_l: float = 1.25 * flk_f
		var sc_l: float = eng_l / (1.0 + d2_l / (rad_l * rad_l))
		if sc_l > best_score:
			best_score = sc_l
			tgt_pos = l3
			tgt_col = Color(1.18, 0.72, 0.30)
			tgt_rad = rad_l
			tgt_energy = eng_l

	if not _gas_warm_inited or (_gas_warm_energy < 0.06 and tgt_energy > 0.06):
		_gas_warm_pos = tgt_pos
		_gas_warm_col = tgt_col
		_gas_warm_radius = tgt_rad
		_gas_warm_inited = true
	else:
		var w_lerp: float = clampf(dt * 9.0, 0.0, 1.0)
		if tgt_energy > 0.02:
			_gas_warm_pos = _gas_warm_pos.lerp(tgt_pos, w_lerp)
			_gas_warm_col = _gas_warm_col.lerp(tgt_col, w_lerp)
			_gas_warm_radius = lerpf(_gas_warm_radius, tgt_rad, w_lerp)
	_gas_warm_energy = lerpf(_gas_warm_energy, tgt_energy, clampf(dt * 8.0, 0.0, 1.0))

	for gmat in _gas_shader_mats:
		if is_instance_valid(gmat):
			gmat.set_shader_parameter("part_pos_xz", h_xz)
			gmat.set_shader_parameter("part_vel_xz", _gas_part_vel_xz)
			gmat.set_shader_parameter("part_radius", 1.45)
			gmat.set_shader_parameter("part_strength", _gas_part_strength)
			gmat.set_shader_parameter("warm_light_pos", _gas_warm_pos)
			gmat.set_shader_parameter("warm_light_col", _gas_warm_col)
			gmat.set_shader_parameter("warm_light_radius", _gas_warm_radius)
			gmat.set_shader_parameter("warm_light_energy", _gas_warm_energy)

func _sync_waterfalls_3d() -> void:
	if m == null or surfaces_root == null:
		return
	var wkeys: Array = m.waterfall_nodes.keys()
	var wsig: String = str(wkeys.size()) + "|" + ",".join(PackedStringArray(wkeys))
	if wsig == _last_wf_sig:
		return
	_last_wf_sig = wsig

	for k in _waterfall_3d_nodes.keys().duplicate():
		if not m.waterfall_nodes.has(k):
			var wn: Variant = _waterfall_3d_nodes[k]
			if is_instance_valid(wn):
				(wn as Node).queue_free()
			_waterfall_3d_nodes.erase(k)

	for k in m.waterfall_nodes.keys():
		if _waterfall_3d_nodes.has(k):
			continue
		var wf_d: Dictionary = m.waterfall_nodes[k]
		var hp: Vector2i = wf_d.get("high_p", Vector2i.ZERO)
		var lp: Vector2i = wf_d.get("low_p", Vector2i.ZERO)
		var kind: String = str(wf_d.get("kind", "WATER"))
		var to_chasm: bool = bool(wf_d.get("to_chasm", false))
		var y_hi: float = Builder.elev_to_y(int(m.elevation.get(hp, 1)))
		var y_lo: float = -6.5 if to_chasm else Builder.elev_to_y(int(m.elevation.get(lp, 0)))
		var fall_h: float = maxf(0.8, y_hi - y_lo)

		var edge_x: float = (float(hp.x + lp.x) * 0.5 + 0.5) * TILE_3D
		var edge_z: float = (float(hp.y + lp.y) * 0.5 + 0.5) * TILE_3D
		var dir_x: float = float(lp.x - hp.x)
		var dir_z: float = float(lp.y - hp.y)
		var yaw: float = atan2(dir_x, dir_z)

		# Curved parabolic cascading waterfall sheet (arcs organically off the stone lip instead of a flat BoxMesh slab!)
		var wf_root := Node3D.new()
		wf_root.position = Vector3(edge_x, y_hi + 0.05, edge_z)
		wf_root.rotation.y = yaw

		var st_wf := SurfaceTool.new()
		st_wf.begin(Mesh.PRIMITIVE_TRIANGLES)
		var wf_w: float = 1.62
		var wf_segs: int = 10
		var arc_out: float = clampf(0.36 + fall_h * 0.055, 0.36, 0.54)
		for si in range(wf_segs):
			var v0: float = float(si) / float(wf_segs)
			var v1: float = float(si + 1) / float(wf_segs)
			var z_a: float = sin(v0 * PI * 0.5) * arc_out
			var z_b: float = sin(v1 * PI * 0.5) * arc_out
			var y_a: float = -v0 * v0 * fall_h
			var y_b: float = -v1 * v1 * fall_h
			var hw0: float = wf_w * 0.5 * (0.94 + v0 * 0.22)
			var hw1: float = wf_w * 0.5 * (0.94 + v1 * 0.22)
			var p00 := Vector3(-hw0, y_a, z_a)
			var p10 := Vector3(hw0, y_a, z_a)
			var p11 := Vector3(hw1, y_b, z_b)
			var p01 := Vector3(-hw1, y_b, z_b)
			st_wf.set_normal(Vector3(0.0, 0.28, 1.0).normalized())
			st_wf.set_uv(Vector2(0.0, v0)); st_wf.add_vertex(p00)
			st_wf.set_uv(Vector2(1.0, v0)); st_wf.add_vertex(p10)
			st_wf.set_uv(Vector2(1.0, v1)); st_wf.add_vertex(p11)
			st_wf.set_uv(Vector2(0.0, v0)); st_wf.add_vertex(p00)
			st_wf.set_uv(Vector2(1.0, v1)); st_wf.add_vertex(p11)
			st_wf.set_uv(Vector2(0.0, v1)); st_wf.add_vertex(p01)
		var wf_mat_key: String = "waterfall_oil" if kind == "OIL" else ("waterfall_fire_oil" if kind == "FIRE_OIL" else "waterfall_water")
		var wf_mat: Material = _mats.get(wf_mat_key, _mats["water"]) as Material
		var fall_mi := MeshInstance3D.new()
		fall_mi.mesh = st_wf.commit()
		fall_mi.material_override = wf_mat
		fall_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wf_root.add_child(fall_mi)

		# Sparkling aerated foam crest lip + dramatic multi-layer plunge spray mist (scales with multi-floor drop height!)
		var is_water_wf: bool = kind in ["WET", "WATER"]
		if is_water_wf:
			var mist_mat: Material = _mats.get("waterfall_mist", _mats.get("gas_steam")) as Material
			if mist_mat != null:
				# White-water crest curl along the upper stone lip
				var crest_mi := MeshInstance3D.new()
				var cr_q := QuadMesh.new()
				cr_q.size = Vector2(wf_w * 1.06, 0.56)
				crest_mi.mesh = cr_q
				crest_mi.position = Vector3(0.0, 0.04, 0.14)
				crest_mi.rotation_degrees = Vector3(-68.0, 0.0, 0.0)
				crest_mi.material_override = mist_mat
				crest_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				wf_root.add_child(crest_mi)
				if not to_chasm:
					var tall_boost: float = clampf(fall_h / 2.2, 0.95, 1.55)
					# Wide churning horizontal foam plume at impact line
					var sp_mi := MeshInstance3D.new()
					var sp_q := QuadMesh.new()
					sp_q.size = Vector2(2.28 * tall_boost, 1.32 * tall_boost)
					sp_mi.mesh = sp_q
					sp_mi.position = Vector3(0.0, -fall_h + 0.28, arc_out + 0.16)
					sp_mi.rotation_degrees = Vector3(-56.0, 0.0, 0.0)
					sp_mi.material_override = mist_mat
					sp_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					wf_root.add_child(sp_mi)
					# Rising billowing spray veil catching clerestory god-rays on tall multi-floor waterfalls!
					var sp_up := MeshInstance3D.new()
					var sp_uq := QuadMesh.new()
					sp_uq.size = Vector2(1.92 * tall_boost, 1.18 * tall_boost)
					sp_up.mesh = sp_uq
					sp_up.position = Vector3(0.0, -fall_h + 0.56 * tall_boost, arc_out + 0.26)
					sp_up.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
					sp_up.material_override = mist_mat
					sp_up.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					wf_root.add_child(sp_up)

		surfaces_root.add_child(wf_root)
		_waterfall_3d_nodes[k] = wf_root

func _init_water_ns_sim() -> void:
	if _ns_water_shader == null or DisplayServer.get_name() == "headless":
		return
	if _ns_vp_a != null and is_instance_valid(_ns_vp_a):
		return
	var vps: Array[SubViewport] = []
	var mats: Array[ShaderMaterial] = []
	for idx in range(2):
		var vp := SubViewport.new()
		vp.name = "WaterNSSimVP_%d" % idx
		vp.size = Vector2i(WATER_NS_W, WATER_NS_H)
		vp.use_hdr_2d = true
		vp.disable_3d = true
		vp.transparent_bg = true
		vp.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var sm := ShaderMaterial.new()
		sm.shader = _ns_water_shader
		sm.set_shader_parameter("sim_size", Vector2(WATER_NS_W, WATER_NS_H))
		sm.set_shader_parameter("ns_span_m", WATER_NS_SPAN_M)
		if _liquid_tex != null:
			sm.set_shader_parameter("liquid_tex", _liquid_tex)
		sm.set_shader_parameter("reset_sim", 1.0)
		sm.set_shader_parameter("impulse_count", 0)
		var cr := ColorRect.new()
		cr.name = "WaterNSSimQuad"
		cr.position = Vector2.ZERO
		cr.size = Vector2(WATER_NS_W, WATER_NS_H)
		cr.color = Color.WHITE
		cr.material = sm
		vp.add_child(cr)
		add_child(vp)
		vps.append(vp)
		mats.append(sm)
	_ns_vp_a = vps[0]
	_ns_vp_b = vps[1]
	_ns_mat_a = mats[0]
	_ns_mat_b = mats[1]
	_ns_reset_frames = 2
	_ns_origin_inited = false

func inject_water_impulse_3d(sim_wpos: Vector2, radius_m: float = 1.2, height_push: float = -0.32, radial_push: float = 0.28, foam_inject: float = 0.34, vel_2d: Vector2 = Vector2.ZERO) -> void:
	if m == null:
		return
	var world_xz := Vector2(sim_wpos.x * SCALE_2D_TO_3D, sim_wpos.y * SCALE_2D_TO_3D)
	if _ns_pending_impulses.size() >= 32:
		_ns_pending_impulses.pop_front()
	_ns_pending_impulses.append({
		"world_xz": world_xz,
		"rad_m": clampf(radius_m, 0.16, 4.5),
		"foam": clampf(foam_inject, 0.0, 1.0),
		"vel": vel_2d,
		"h_push": clampf(height_push, -0.85, 0.85),
		"r_push": clampf(radial_push, -0.85, 0.85),
	})

func spawn_water_splash_3d(sim_wpos: Vector2, big: bool = false) -> void:
	if not active or m == null:
		return
	inject_water_impulse_3d(
		sim_wpos,
		1.45 if big else 0.34,
		-0.36 if big else -0.16,
		0.32 if big else 0.14,
		0.38 if big else 0.03,
		Vector2.ZERO
	)
	if big and vfx_root != null and _flipbook_shader != null:
		var sz_3d: float = randf_range(2.45, 2.95)
		var base_y: float = sample_height_3d(sim_wpos)
		var pos3 := Vector3(sim_wpos.x * SCALE_2D_TO_3D, base_y + sz_3d * 0.30, sim_wpos.y * SCALE_2D_TO_3D)
		_spawn_flipbook_at_pos3("SPLASH", pos3, sz_3d, 0.52, Color(0.92, 0.97, 1.0, 0.96), 1.30, randf_range(-0.18, 0.18), 0.24, 0.0, 6)
		_spawn_flipbook_at_pos3("SPLASH", pos3 + Vector3(randf_range(-0.22, 0.22), -0.08, randf_range(-0.22, 0.22)), sz_3d * 0.72, 0.44, Color(0.86, 0.95, 1.0, 0.86), 1.22, randf_range(-0.4, 0.4), 0.32, 0.04, 6)
		spawn_water_droplets_3d(Vector3(pos3.x, base_y + 0.18, pos3.z), base_y + 0.08, 16)

func pulse_water_electrified_3d(dur: float = 0.85, origin_grid: Vector2i = Vector2i(-1, -1)) -> void:
	if not active or not _mats.has("water"):
		return
	var wmat := _mats["water"] as ShaderMaterial
	if wmat == null:
		return
	if _ns_elec_tween != null and is_instance_valid(_ns_elec_tween):
		_ns_elec_tween.kill()
	wmat.set_shader_parameter("electrified", 1.0)
	_ns_elec_tween = create_tween()
	_ns_elec_tween.tween_method(func(v: float):
		if is_instance_valid(wmat):
			wmat.set_shader_parameter("electrified", v)
	, 1.0, 0.0, maxf(0.2, dur)).set_ease(Tween.EASE_OUT)
	if origin_grid.x >= 0 and m != null:
		var ow: Vector2 = m._grid_to_world(origin_grid)
		inject_water_impulse_3d(ow, 1.9, -0.36, 0.34, 0.24)

func _step_water_ns_sim(delta: float) -> void:
	if m == null or _ns_vp_a == null or _ns_vp_b == null or _ns_mat_a == null or _ns_mat_b == null:
		_ns_pending_impulses.clear()
		return
	if not is_instance_valid(_ns_vp_a) or not is_instance_valid(_ns_vp_b):
		_ns_pending_impulses.clear()
		return
	var has_water: bool = not m.waterfall_nodes.is_empty() or not _ns_pending_impulses.is_empty()
	if not has_water:
		for fkey in ["water", "oil", "oil_slick", "acid"]:
			var f_mi: MeshInstance3D = _surface_meshes.get(fkey) as MeshInstance3D
			if f_mi != null and is_instance_valid(f_mi) and f_mi.visible:
				has_water = true
				break
	# Skip 512x512 RGBA16F fluid PDE step when zero Water/Oil/Acid tiles or waterfalls lie inside the 28m camera sim window!
	if has_water and _ns_pending_impulses.is_empty() and _ns_reset_frames <= 0:
		var half_check: float = WATER_NS_SPAN_M * 0.5 + 2.0
		var near_water: bool = false
		for w_xz in _water_tile_xz:
			if absf(w_xz.x - _cam_focus_3d.x) <= half_check and absf(w_xz.y - _cam_focus_3d.z) <= half_check:
				near_water = true
				break
		if not near_water:
			for wf_k2 in m.waterfall_nodes.keys():
				var wfd2: Dictionary = m.waterfall_nodes[wf_k2]
				var wfk2: String = str(wfd2.get("kind", "WET"))
				if not (wfk2 in ["WET", "WATER"]) or bool(wfd2.get("to_chasm", false)):
					continue
				var lp2: Vector2i = wfd2.get("low_p", Vector2i.ZERO)
				var wx2: float = (float(lp2.x) + 0.5) * TILE_3D
				var wz2: float = (float(lp2.y) + 0.5) * TILE_3D
				if absf(wx2 - _cam_focus_3d.x) <= half_check and absf(wz2 - _cam_focus_3d.z) <= half_check:
					near_water = true
					break
		if not near_water:
			has_water = false
			_ns_origin_inited = false
	if not has_water and _ns_reset_frames <= 0:
		_ns_vp_a.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_ns_vp_b.render_target_update_mode = SubViewport.UPDATE_DISABLED
		for fkey in ["water", "oil", "oil_slick", "acid"]:
			if _mats.has(fkey):
				(_mats[fkey] as ShaderMaterial).set_shader_parameter("ns_sim_active", 0.0)
		return

	# Snap the 28m x 28m simulation window around _cam_focus_3d to exact integer texels (ZERO scroll blur!)
	var texel_m: float = WATER_NS_SPAN_M / float(WATER_NS_W)
	var half_span: float = WATER_NS_SPAN_M * 0.5
	var target_origin := Vector2(
		floor((_cam_focus_3d.x - half_span) / texel_m) * texel_m,
		floor((_cam_focus_3d.z - half_span) / texel_m) * texel_m
	)
	var scroll_delta_uv := Vector2.ZERO
	if not _ns_origin_inited:
		_ns_origin_xz = target_origin
		_ns_origin_inited = true
	else:
		var d_orig: Vector2 = target_origin - _ns_origin_xz
		if d_orig.length() > half_span * 0.85:
			# Camera teleported across dungeon -> clean reset instead of smearing stale waves
			_ns_origin_xz = target_origin
			_ns_reset_frames = maxi(_ns_reset_frames, 2)
		else:
			scroll_delta_uv = d_orig / WATER_NS_SPAN_M
			_ns_origin_xz = target_origin

	var map_sz_3d := Vector2(float(m.map_w) * TILE_3D, float(m.map_h) * TILE_3D)
	var pos_rad: Array[Vector4] = []
	var vel_amp: Array[Vector4] = []
	pos_rad.resize(16)
	vel_amp.resize(16)
	for zi in range(16):
		pos_rad[zi] = Vector4.ZERO
		vel_amp[zi] = Vector4.ZERO
	var imp_cnt: int = 0

	# 1. Drain one-shot impulses (splashes, explosions, Gale blasts, Tidepool waves, lightning shocks!)
	while imp_cnt < 10 and not _ns_pending_impulses.is_empty():
		var im: Dictionary = _ns_pending_impulses.pop_front()
		var wxz: Vector2 = im["world_xz"]
		var luv: Vector2 = (wxz - _ns_origin_xz) / WATER_NS_SPAN_M
		if luv.x < 0.02 or luv.x > 0.98 or luv.y < 0.02 or luv.y > 0.98:
			continue
		var iv: Vector2 = im["vel"]
		var rad_uv: float = clampf(float(im["rad_m"]) / WATER_NS_SPAN_M, 0.006, 0.16)
		pos_rad[imp_cnt] = Vector4(luv.x, luv.y, rad_uv, float(im["foam"]))
		vel_amp[imp_cnt] = Vector4(iv.x, iv.y, float(im["h_push"]), float(im["r_push"]))
		imp_cnt += 1

	# 2. Continuous Waterfall Plunge Currents, Concentric Ripples & Localized Lacy Whitewater Foam!
	var wf_idx: int = 0
	for wf_k in m.waterfall_nodes.keys():
		if imp_cnt >= 16:
			break
		var wfd: Dictionary = m.waterfall_nodes[wf_k]
		var wfk: String = str(wfd.get("kind", "WET"))
		if not (wfk in ["WET", "WATER"]) or bool(wfd.get("to_chasm", false)):
			continue
		var hp_w: Vector2i = wfd.get("high_p", Vector2i.ZERO)
		var lp_w: Vector2i = wfd.get("low_p", Vector2i.ZERO)
		var fdir := Vector2(float(lp_w.x - hp_w.x), float(lp_w.y - hp_w.y))
		if fdir.length_squared() > 0.001:
			fdir = fdir.normalized()
		# Chaotic multi-frequency waterfall turbulence (breaks up regular geometric bullseye rings into organic churning rapids!)
		var ph: float = float(wf_idx) * 2.71
		var perp_wf := Vector2(-fdir.y, fdir.x)
		var sway_lat: float = sin(_time * 8.7 + ph) * 0.34 + cos(_time * 15.3 - ph * 1.4) * 0.16
		var sway_fwd: float = cos(_time * 11.9 + ph * 0.8) * 0.22 + sin(_time * 19.1 + ph) * 0.10
		var p_world := Vector2((float(lp_w.x) + 0.5 - fdir.x * 0.18) * TILE_3D, (float(lp_w.y) + 0.5 - fdir.y * 0.18) * TILE_3D) + perp_wf * sway_lat + fdir * sway_fwd
		var puv_w: Vector2 = (p_world - _ns_origin_xz) / WATER_NS_SPAN_M
		if puv_w.x < 0.02 or puv_w.x > 0.98 or puv_w.y < 0.02 or puv_w.y > 0.98:
			wf_idx += 1
			continue
		var chaos_h: float = -0.036 + 0.028 * sin(_time * 13.1 + ph) * cos(_time * 21.7 - ph)
		var r_uv_w: float = clampf((0.64 + 0.16 * sin(_time * 9.4 + ph)) / WATER_NS_SPAN_M, 0.012, 0.050)
		pos_rad[imp_cnt] = Vector4(puv_w.x, puv_w.y, r_uv_w, 0.072)
		vel_amp[imp_cnt] = Vector4(fdir.x * 0.15 + perp_wf.x * sway_lat * 0.12, fdir.y * 0.15 + perp_wf.y * sway_lat * 0.12, chaos_h, 0.075)
		imp_cnt += 1
		wf_idx += 1

	# 3. Boot-Scale Alternating Wading Ripples behind Heroes, Enemies & sliding Kinetic Props!
	var wake_sources: Array = []
	for e in m.entities:
		if e.has("wpos") and (int(e.get("hp", 1)) > 0 or bool(e.get("is_prop", false))):
			wake_sources.append(e)
	var seen_ids: Dictionary = {}
	for ws in wake_sources:
		var eid: String = str(ws.get("id", ""))
		if eid == "":
			continue
		seen_ids[eid] = true
		var cur_w: Vector2 = ws["wpos"]
		var prev_w: Vector2 = _ns_prev_actor_pos.get(eid, cur_w)
		_ns_prev_actor_pos[eid] = cur_w
		if imp_cnt >= 16:
			continue
		var dp: Vector2 = cur_w - prev_w
		var dist_px: float = dp.length()
		if dist_px < 0.40:
			continue
		var gp_a: Vector2i = m._world_to_grid(cur_w)
		var surf_a: String = str(m.surfaces.get(gp_a, ""))
		var in_fluid_a: bool = (surf_a in ["WET", "OIL", "ACID"]) or m.wet_film.has(gp_a) or m.oil_film.has(gp_a)
		if not in_fluid_a:
			continue
		var spd_k: float = clampf(dist_px / maxf(0.008, delta) / 210.0, 0.20, 1.25)
		var wdir: Vector2 = dp / maxf(0.001, dist_px)
		var perp := Vector2(-wdir.y, wdir.x)
		var is_prop: bool = bool(ws.get("is_prop", false))
		# Realistic alternating left/right boot offset for wading characters; centered bow wave for props!
		var foot_lat: float = 0.0 if is_prop else sin(_time * 11.5) * 0.16
		var aworld := Vector2(cur_w.x * SCALE_2D_TO_3D, cur_w.y * SCALE_2D_TO_3D) + perp * foot_lat
		var auv: Vector2 = (aworld - _ns_origin_xz) / WATER_NS_SPAN_M
		if auv.x < 0.03 or auv.x > 0.97 or auv.y < 0.03 or auv.y > 0.97:
			continue
		var rad_m: float = 0.60 if is_prop else 0.42
		var foam_inj: float = 0.042 * spd_k
		var vel_k: float = 0.22 * spd_k
		var h_push_k: float = -0.22 * spd_k
		var r_push_k: float = 0.22 * spd_k
		if surf_a == "OIL" or (surf_a == "" and not m.wet_film.has(gp_a) and m.oil_film.has(gp_a)):
			# Heavy syrupy obsidian tar wake (zero foam, wider viscous bow displacement!)
			rad_m = 0.68 if is_prop else 0.52
			foam_inj = 0.0
			vel_k = 0.16 * spd_k
			h_push_k = -0.28 * spd_k
			r_push_k = 0.18 * spd_k
		elif surf_a == "ACID":
			# Brisk reactive vitriol wake (sizzling chartreuse ankle fizz!)
			rad_m = 0.60 if is_prop else 0.44
			foam_inj = 0.16 * spd_k
			vel_k = 0.24 * spd_k
			h_push_k = -0.25 * spd_k
			r_push_k = 0.24 * spd_k
		var r_uv_a: float = clampf(rad_m / WATER_NS_SPAN_M, 0.010, 0.040)
		pos_rad[imp_cnt] = Vector4(auv.x, auv.y, r_uv_a, foam_inj)
		vel_amp[imp_cnt] = Vector4(wdir.x * vel_k, wdir.y * vel_k, h_push_k, r_push_k)
		imp_cnt += 1

	# Prune stale actor tracking keys
	if _ns_prev_actor_pos.size() > seen_ids.size() + 12:
		for ok in _ns_prev_actor_pos.keys().duplicate():
			if not seen_ids.has(ok):
				_ns_prev_actor_pos.erase(ok)

	# 4. Ping-Pong Step (zero Vulkan read/write texture aliasing!)
	_ns_flip = not _ns_flip
	var src_vp: SubViewport = _ns_vp_a if _ns_flip else _ns_vp_b
	var dst_vp: SubViewport = _ns_vp_b if _ns_flip else _ns_vp_a
	var dst_mat: ShaderMaterial = _ns_mat_b if _ns_flip else _ns_mat_a

	dst_mat.set_shader_parameter("prev_sim_tex", src_vp.get_texture())
	if _liquid_tex != null:
		dst_mat.set_shader_parameter("liquid_tex", _liquid_tex)
	dst_mat.set_shader_parameter("ns_origin_xz", _ns_origin_xz)
	dst_mat.set_shader_parameter("ns_span_m", WATER_NS_SPAN_M)
	dst_mat.set_shader_parameter("map_size_3d", map_sz_3d)
	dst_mat.set_shader_parameter("scroll_delta_uv", scroll_delta_uv)
	dst_mat.set_shader_parameter("dt", clampf(delta, 0.004, 0.020))
	dst_mat.set_shader_parameter("reset_sim", 1.0 if _ns_reset_frames > 0 else 0.0)
	dst_mat.set_shader_parameter("impulse_count", imp_cnt)
	dst_mat.set_shader_parameter("impulse_pos_rad", pos_rad)
	dst_mat.set_shader_parameter("impulse_vel_amp", vel_amp)
	if _ns_reset_frames > 0:
		_ns_reset_frames -= 1

	src_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	dst_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var ns_dst_tex: Texture2D = dst_vp.get_texture()
	for fkey in ["water", "oil", "oil_slick", "acid"]:
		if _mats.has(fkey):
			var fmat := _mats[fkey] as ShaderMaterial
			if fmat != null:
				fmat.set_shader_parameter("ns_sim_tex", ns_dst_tex)
				fmat.set_shader_parameter("ns_origin_xz", _ns_origin_xz)
				fmat.set_shader_parameter("ns_span_m", WATER_NS_SPAN_M)
				fmat.set_shader_parameter("ns_sim_active", 1.0)

func _sync_projectiles_3d() -> void:
	if m == null or m.realtime == null or vfx_root == null:
		return
	var seen: Dictionary = {}
	for pr in m.realtime.projectiles:
		var pid: int = pr.get_instance_id() if pr is Object else hash(pr.get("node", pr))
		if pr.has("node") and is_instance_valid(pr["node"]):
			pid = (pr["node"] as Node).get_instance_id()
		seen[pid] = true
		var mi: Node3D = _proj_3d.get(pid) as Node3D
		if mi == null or not is_instance_valid(mi):
			var holder_p := Node3D.new()
			var core_mi := MeshInstance3D.new()
			var pkind: String = str(pr.get("kind", "BOLT"))
			var pmat := StandardMaterial3D.new()
			pmat.emission_enabled = true
			var tail_col := Color(1.0, 0.62, 0.18, 0.75)
			var tail_len: float = 0.95
			if pkind == "LURE_COIN":
				var cm := CylinderMesh.new(); cm.top_radius = 0.16; cm.bottom_radius = 0.16; cm.height = 0.05; cm.radial_segments = 12; cm.rings = 1
				core_mi.mesh = cm
				pmat.albedo_color = Color(1.0, 0.88, 0.34)
				pmat.emission = Color(1.0, 0.78, 0.22)
				pmat.emission_energy_multiplier = 2.8
				tail_len = 0.0
			elif pkind == "ARC_ORB":
				var sm := SphereMesh.new(); sm.radius = 0.20; sm.height = 0.40; sm.radial_segments = 14; sm.rings = 8
				core_mi.mesh = sm
				pmat.albedo_color = Color(0.58, 0.94, 1.0)
				pmat.emission = Color(0.32, 0.86, 1.0)
				pmat.emission_energy_multiplier = 3.6
				tail_col = Color(0.30, 0.86, 1.0, 0.82)
				tail_len = 1.15
			elif pkind == "PYRE_ORB":
				var sm2 := SphereMesh.new(); sm2.radius = 0.24; sm2.height = 0.48; sm2.radial_segments = 14; sm2.rings = 8
				core_mi.mesh = sm2
				pmat.albedo_color = Color(1.0, 0.86, 0.44)
				pmat.emission = Color(1.0, 0.52, 0.10)
				pmat.emission_energy_multiplier = 4.2
				tail_col = Color(1.0, 0.54, 0.12, 0.86)
				tail_len = 1.35
			else:
				var cyl_b := CylinderMesh.new(); cyl_b.top_radius = 0.015; cyl_b.bottom_radius = 0.068; cyl_b.height = 0.72; cyl_b.radial_segments = 6
				core_mi.mesh = cyl_b
				core_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				pmat.albedo_color = Color(1.0, 0.84, 0.48)
				pmat.emission = Color(1.0, 0.52, 0.16)
				pmat.emission_energy_multiplier = 3.0
				tail_col = Color(1.0, 0.46, 0.14, 0.78)
				tail_len = 1.05
			core_mi.material_override = pmat
			core_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder_p.add_child(core_mi)
			if tail_len > 0.05:
				var tmat := StandardMaterial3D.new()
				tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				tmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
				tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
				tmat.albedo_color = tail_col
				var tmesh := CylinderMesh.new()
				tmesh.top_radius = 0.11; tmesh.bottom_radius = 0.004; tmesh.height = tail_len; tmesh.radial_segments = 6
				var tail_mi := MeshInstance3D.new()
				tail_mi.mesh = tmesh
				tail_mi.position = Vector3(0.0, 0.0, -tail_len * 0.55)
				tail_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
				tail_mi.material_override = tmat
				tail_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				holder_p.add_child(tail_mi)
			vfx_root.add_child(holder_p)
			_proj_3d[pid] = holder_p
			mi = holder_p
		var w2: Vector2 = pr.get("wpos", Vector2.ZERO)
		var y_base: float = sample_height_3d(w2) + 0.95
		if str(pr.get("kind", "")) == "LURE_COIN":
			var arc_t: float = clampf(float(pr.get("t", 0.0)) / maxf(0.1, float(pr.get("dur", 0.45))), 0.0, 1.0)
			y_base = sample_height_3d(w2) + 0.30 + sin(arc_t * PI) * 1.85
			mi.rotation.x += 0.25
		else:
			var vel: Vector2 = pr.get("vel", Vector2(1, 0))
			if vel.length_squared() > 1.0:
				mi.rotation.y = atan2(vel.x, vel.y)
		mi.position = Vector3(w2.x * SCALE_2D_TO_3D, y_base, w2.y * SCALE_2D_TO_3D)

	for pid in _proj_3d.keys().duplicate():
		if not seen.has(pid):
			var pn: Variant = _proj_3d[pid]
			if is_instance_valid(pn):
				(pn as Node).queue_free()
			_proj_3d.erase(pid)

# ==============================================================================
# Dynamic 8-Slot OmniLight3D Pool & Ambient Atmospheric Motes
# ==============================================================================

func _update_lights_3d(delta: float, hero_3d: Vector3) -> void:
	# 1. Hero Hip Lantern (toggled with [L], tight Diablo IV Rembrandt torch pool + crisp cool rim kicker!)
	if hero_lantern != null:
		hero_lantern.visible = true
		if m.lantern_lit:
			var flk: float = 1.0 + sin(_time * 8.4) * 0.075 + cos(_time * 13.7) * 0.042
			hero_lantern.position = hero_3d + Vector3(1.05, 2.55, 1.45)
			hero_lantern.light_color = Color(1.0, 0.64, 0.26)
			hero_lantern.light_energy = 3.65 * flk
			hero_lantern.omni_range = 12.2
			hero_lantern.omni_attenuation = 1.48
			hero_lantern.light_volumetric_fog_energy = 1.25
		else:
			# Stealth mode: lantern extinguished — tight cool moonlight aura around hero!
			hero_lantern.position = hero_3d + Vector3(0.95, 2.45, 1.30)
			hero_lantern.light_color = Color(0.56, 0.74, 1.0)
			hero_lantern.light_energy = 1.35
			hero_lantern.omni_range = 8.5
			hero_lantern.omni_attenuation = 1.40
			hero_lantern.light_volumetric_fog_energy = 0.0
	if hero_rim_light != null:
		hero_rim_light.visible = true
		hero_rim_light.position = hero_3d + Vector3(-1.15, 2.55, -1.35)
		var is_foundry_rim: bool = _current_chapter() >= 5
		# Strictly cool steel-silver silhouette kicker (never turns orange into warm foundry floors -> crisp figure-ground contrast!)
		var rim_c_lit: Color = Color(0.68, 0.84, 1.0) if is_foundry_rim else Color(0.60, 0.82, 1.0)
		hero_rim_light.light_color = rim_c_lit if m.lantern_lit else Color(0.46, 0.70, 1.0)
		hero_rim_light.light_energy = 3.20 if m.lantern_lit else 1.75
		hero_rim_light.omni_range = 4.5
		hero_rim_light.omni_attenuation = 1.65

	# Decay transient spell / explosion flash lights
	for fi in range(_flash_lights.size() - 1, -1, -1):
		var fd: Dictionary = _flash_lights[fi]
		fd["ttl"] = float(fd["ttl"]) - delta
		if float(fd["ttl"]) <= 0.0:
			_flash_lights.remove_at(fi)

	# 2. Re-assign 8 pooled OmniLight3Ds to nearest active fires, braziers, sconces & spell flashes (~15 Hz sort)
	#    with smooth 0.18s position/color/energy interpolation so room transitions have ZERO light pop-in!
	_light_sort_accum += delta
	var resort_now: bool = (_light_sort_accum >= 0.065) or (not _flash_lights.is_empty())
	if not resort_now:
		_step_omni_pool_lerp(delta)
		return
	_light_sort_accum = 0.0

	var cands: Array = []
	# Priority 1: Live spell/explosion flashes (intense violent transient illumination!)
	for fd in _flash_lights:
		var ratio: float = clampf(float(fd["ttl"]) / maxf(0.05, float(fd["max_ttl"])), 0.0, 1.0)
		var curve: float = pow(ratio, 1.55)
		cands.append({
			"pos": fd["pos"],
			"col": fd["col"],
			"energy": float(fd["energy"]) * 1.25 * curve,
			"range": float(fd.get("range", 16.0)),
			"vf_e": 3.4,
			"score": -20.0, # Highest priority!
		})

	# Priority 2A: Clustered Active Burning Inferno Patches (merged patch centroids with dancing warm firelight!)
	var seen_fl: Dictionary = {}
	var fire_patches: int = 0
	for fp in _fire_cluster_nodes.keys():
		if fire_patches >= 3:
			break
		var gp_f: Vector2i = fp
		if seen_fl.has(gp_f) or not (m.intro_pan_active or m.visible_tiles.has(gp_f)):
			continue
		var fn: Node3D = _fire_cluster_nodes[fp]
		if not is_instance_valid(fn):
			continue
		var q_fl: Array[Vector2i] = [gp_f]
		seen_fl[gp_f] = true
		var sum_p := Vector3.ZERO
		var cnt_fl: int = 0
		var head_fl: int = 0
		while head_fl < q_fl.size() and cnt_fl < 18:
			var cur_fl: Vector2i = q_fl[head_fl]
			head_fl += 1
			var fn_c: Node3D = _fire_cluster_nodes.get(cur_fl) as Node3D
			if is_instance_valid(fn_c):
				sum_p += fn_c.position
				cnt_fl += 1
			for d_fl in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nf: Vector2i = cur_fl + d_fl
				if _fire_cluster_nodes.has(nf) and not seen_fl.has(nf):
					seen_fl[nf] = true
					q_fl.append(nf)
		if cnt_fl > 0:
			var jitter_p := Vector3(sin(_time * 13.5 + float(fire_patches) * 3.1) * 0.14, 1.15 + cos(_time * 17.2 + float(fire_patches)) * 0.08, cos(_time * 11.8 - float(fire_patches) * 2.3) * 0.14)
			var p3: Vector3 = (sum_p / float(cnt_fl)) + jitter_p
			var f_eng: float = clampf(6.6 + sqrt(float(cnt_fl)) * 1.65, 6.6, 11.2)
			var f_rng: float = clampf(11.5 + sqrt(float(cnt_fl)) * 1.65, 11.5, 17.0)
			cands.append({"pos": p3, "col": Color(1.0, 0.44, 0.10), "energy": f_eng, "range": f_rng, "vf_e": 2.9, "score": p3.distance_squared_to(_cam_focus_3d) - 4.0})
			fire_patches += 1

	# Priority 2B: Lit Braziers & Powered Arc Pylons
	for e in m.entities:
		if int(e.get("hp", 0)) <= 0 or e.get("kind") != "PROP":
			continue
		var pk: String = str(e.get("prop_kind", ""))
		if pk == "BRAZIER" and bool(e.get("lit", true)) and not bool(e.get("tipped", false)):
			var bp: Vector2i = e["pos"]
			if m.intro_pan_active or m.visible_tiles.has(bp):
				var p3 := Builder.grid_to_3d_center(bp, int(m.elevation.get(bp, 1))) + Vector3(0.0, 1.45, 0.0)
				cands.append({"pos": p3, "col": Color(1.0, 0.50, 0.14), "energy": 7.4, "range": 13.5, "vf_e": 2.3, "score": p3.distance_squared_to(_cam_focus_3d)})
		elif pk == "ARC_PYLON" and bool(e.get("powered", false)):
			var pp: Vector2i = e["pos"]
			if m.intro_pan_active or m.visible_tiles.has(pp):
				var p3 := Builder.grid_to_3d_center(pp, int(m.elevation.get(pp, 1))) + Vector3(0.0, 1.65, 0.0)
				cands.append({"pos": p3, "col": Color(0.32, 0.88, 1.0), "energy": 4.8, "range": 12.0, "vf_e": 1.8, "score": p3.distance_squared_to(_cam_focus_3d)})

	# Priority 2C: Hero Foundry Blast Furnaces, Unquenched Casting Beds & Molten Cascades (0 extra OmniLights — beats sconces & door lanterns!)
	var furnace_l_pts: Array[Vector3] = _foundry_furnace_positions
	if furnace_l_pts.is_empty():
		var fb_bf: Array[Vector3] = []
		for bf_l in _level_data.get("blast_furnaces", []):
			var bfr_l: Variant = bf_l.get("root")
			if is_instance_valid(bfr_l):
				fb_bf.append((bfr_l as Node3D).position + Vector3(0.0, 1.45, 0.75))
		furnace_l_pts = fb_bf
	var bf_pulse_mult: float = lerpf(0.50, 1.35, _bellows_pulse)
	for fp_bf in furnace_l_pts:
		var bf_gp := Vector2i(int(floor(fp_bf.x / TILE_3D)), int(floor(fp_bf.z / TILE_3D)))
		var bf_vis: bool = (
			m.intro_pan_active
			or m.visible_tiles.has(bf_gp)
			or m.visible_tiles.has(bf_gp + Vector2i(0, 1))
			or m.visible_tiles.has(bf_gp + Vector2i(0, 2))
		)
		if not bf_vis:
			continue
		var dsq_bf: float = fp_bf.distance_squared_to(_cam_focus_3d)
		if dsq_bf <= 360.0:
			cands.append({
				"pos": fp_bf,
				"col": Color(1.0, 0.44, 0.12),
				"energy": 5.8 * bf_pulse_mult,
				"range": 10.5,
				"vf_e": 2.4 * bf_pulse_mult,
				"score": dsq_bf + 1.5,
			})

	for cb_l in _level_data.get("casting_beds", []):
		var cool_l: float = float(cb_l.get("cool_t", 0.0))
		var heat_l: float = clampf(1.0 - cool_l, 0.0, 1.0)
		if heat_l <= 0.05:
			continue
		var cb_gp: Vector2i = cb_l.get("pos", Vector2i(-1, -1))
		if not (m.intro_pan_active or m.visible_tiles.has(cb_gp)):
			continue
		var cb_p3 := Builder.grid_to_3d_center(cb_gp, int(m.elevation.get(cb_gp, 1))) + Vector3(0.0, 0.95, 0.0)
		var dsq_cb: float = cb_p3.distance_squared_to(_cam_focus_3d)
		if dsq_cb <= 324.0:
			cands.append({
				"pos": cb_p3,
				"col": Color(1.0, 0.42, 0.10),
				"energy": 5.2 * heat_l,
				"range": 8.5 * lerpf(0.45, 1.0, heat_l),
				"vf_e": 1.9 * heat_l,
				"score": dsq_cb + 2.5,
			})

	for mc_p3 in _foundry_cascade_positions:
		var mc_gp := Vector2i(int(floor(mc_p3.x / TILE_3D)), int(floor(mc_p3.z / TILE_3D)))
		var mc_vis: bool = (
			m.intro_pan_active
			or m.visible_tiles.has(mc_gp)
			or m.visible_tiles.has(mc_gp + Vector2i(0, 1))
			or m.visible_tiles.has(mc_gp + Vector2i(0, -1))
		)
		if not mc_vis:
			continue
		# Snap cascade pooled light onto the paired Foundry Wheel strike zone so chasm machinery gleams with molten firelight (0 extra OmniLights!)
		var light_mc_p3: Vector3 = mc_p3
		var mc_eng: float = 5.6 * 0.95
		var mc_rng: float = 9.0
		var best_wd2: float = 56.25
		for fw_l in _level_data.get("foundry_wheels", []):
			var wr_l: Variant = fw_l.get("root")
			if is_instance_valid(wr_l):
				var wp_l: Vector3 = (wr_l as Node3D).position
				var dx_wl: float = wp_l.x - mc_p3.x
				var dz_wl: float = wp_l.z - mc_p3.z
				var d2_wl: float = dx_wl * dx_wl + dz_wl * dz_wl
				if d2_wl < best_wd2:
					best_wd2 = d2_wl
					light_mc_p3 = Vector3(wp_l.x, wp_l.y + 2.15, wp_l.z + 0.35)
					mc_eng = 6.8
					mc_rng = 10.5
		var dsq_mc: float = light_mc_p3.distance_squared_to(_cam_focus_3d)
		if dsq_mc <= 360.0:
			cands.append({
				"pos": light_mc_p3,
				"col": Color(1.0, 0.48, 0.14),
				"energy": mc_eng,
				"range": mc_rng,
				"vf_e": 2.35,
				"score": dsq_mc + 3.0,
			})
	_sync_cascade_mist_warm_glow()

	# Priority 3: Wall Torch Sconces (check ALL 4 cardinal floor neighbors so E/W/N/S wall torches ALL cast live light!)
	for sc in _level_data.get("sconce_nodes", []):
		if not bool(sc.get("is_lit", true)):
			continue
		var sp: Vector2i = sc["pos"]
		var sc_vis: bool = (
			m.intro_pan_active
			or m.visible_tiles.has(sp)
			or m.visible_tiles.has(sp + Vector2i(0, 1))
			or m.visible_tiles.has(sp + Vector2i(0, -1))
			or m.visible_tiles.has(sp + Vector2i(1, 0))
			or m.visible_tiles.has(sp + Vector2i(-1, 0))
		)
		if not sc_vis:
			continue
		var p3: Vector3 = sc["world_3d"]
		cands.append({"pos": p3, "col": Color(1.0, 0.54, 0.16), "energy": 6.0, "range": 12.5, "vf_e": 1.8, "score": p3.distance_squared_to(_cam_focus_3d) + 6.0})

	# Priority 4b: Visible Doorway Keystone Lanterns (warm candlelight pool illuminating every nearby doorway carpet!)
	var d_nodes_l: Dictionary = _level_data.get("door_nodes", {})
	for dp_l in d_nodes_l.keys():
		var dd_l: Dictionary = d_nodes_l[dp_l]
		var dl_vis: bool = (
			m.intro_pan_active
			or m.visible_tiles.has(dp_l)
			or m.visible_tiles.has(dp_l + Vector2i(0, 1))
			or m.visible_tiles.has(dp_l + Vector2i(0, -1))
			or m.visible_tiles.has(dp_l + Vector2i(1, 0))
			or m.visible_tiles.has(dp_l + Vector2i(-1, 0))
		)
		if not dl_vis:
			continue
		var lp3: Vector3 = dd_l.get("lantern_world_3d", Vector3.ZERO)
		if lp3 == Vector3.ZERO:
			continue
		var dsq_l: float = lp3.distance_squared_to(_cam_focus_3d)
		if dsq_l <= 256.0:
			cands.append({"pos": lp3, "col": Color(1.0, 0.72, 0.30), "energy": 3.4, "range": 9.0, "vf_e": 1.15, "score": dsq_l + 9.0})

	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) < float(b["score"]))
	var top_n: int = mini(OMNI_POOL_SIZE, cands.size())
	var assigned_slot: Array[int] = []
	assigned_slot.resize(top_n)
	for ci_init in range(top_n):
		assigned_slot[ci_init] = -1
	var slot_used: Array[bool] = []
	slot_used.resize(OMNI_POOL_SIZE)
	for si_u in range(OMNI_POOL_SIZE):
		slot_used[si_u] = false

	# Hysteresis slot matching: keep each continuing torch/furnace in its existing slot so interpolation never crosses rooms!
	for ci_m in range(top_n):
		var cp_m: Vector3 = cands[ci_m]["pos"]
		var best_si: int = -1
		var best_d2: float = 9.0 # <= 3.0m match window
		for si_m in range(OMNI_POOL_SIZE):
			if slot_used[si_m] or si_m >= _omni_pool_state.size():
				continue
			var st_m: Dictionary = _omni_pool_state[si_m]
			if not bool(st_m["inited"]) or not bool(st_m["active"]):
				continue
			var d2_m: float = (st_m["tgt_pos"] as Vector3).distance_squared_to(cp_m)
			if d2_m < best_d2:
				best_d2 = d2_m
				best_si = si_m
		if best_si >= 0:
			assigned_slot[ci_m] = best_si
			slot_used[best_si] = true

	for ci_f in range(top_n):
		if assigned_slot[ci_f] >= 0:
			continue
		for si_f in range(OMNI_POOL_SIZE):
			if not slot_used[si_f]:
				assigned_slot[ci_f] = si_f
				slot_used[si_f] = true
				break

	var slot_cand: Array = []
	slot_cand.resize(OMNI_POOL_SIZE)
	for si_c in range(OMNI_POOL_SIZE):
		slot_cand[si_c] = null
	for ci_a in range(top_n):
		var sl_i: int = assigned_slot[ci_a]
		if sl_i >= 0 and sl_i < OMNI_POOL_SIZE:
			slot_cand[sl_i] = cands[ci_a]

	for i in range(OMNI_POOL_SIZE):
		if i >= _omni_pool_state.size():
			continue
		var st_i: Dictionary = _omni_pool_state[i]
		var ol: OmniLight3D = _omni_pool[i]
		var c_raw: Variant = slot_cand[i]
		if c_raw != null:
			var c: Dictionary = c_raw as Dictionary
			var was_active: bool = bool(st_i["active"]) and bool(st_i["inited"])
			var tgt_p: Vector3 = c["pos"]
			var tgt_c: Color = c["col"]
			var tgt_e: float = float(c["energy"])
			var tgt_r: float = float(c["range"])
			var tgt_vf: float = float(c.get("vf_e", 1.6))
			var is_flash: bool = float(c.get("score", 0.0)) < -10.0
			if not was_active or is_flash or (st_i["cur_pos"] as Vector3).distance_squared_to(tgt_p) > 49.0:
				# Fresh slot or violent spell flash: snap position immediately & smoothly ramp energy from 0 (or full for flash)!
				st_i["cur_pos"] = tgt_p
				st_i["cur_col"] = tgt_c
				st_i["cur_rng"] = tgt_r
				st_i["cur_vf"] = tgt_vf
				st_i["cur_e"] = tgt_e if (is_flash or delta <= 0.0) else minf(float(st_i["cur_e"]), tgt_e * 0.25)
				st_i["inited"] = true
			st_i["active"] = true
			st_i["tgt_pos"] = tgt_p
			st_i["tgt_col"] = tgt_c
			st_i["tgt_e"] = tgt_e
			st_i["tgt_rng"] = tgt_r
			st_i["tgt_vf"] = tgt_vf
			ol.set_meta("base_e", tgt_e)
		else:
			st_i["active"] = false
			st_i["tgt_e"] = 0.0
			st_i["tgt_vf"] = 0.0
	_step_omni_pool_lerp(delta)

func _step_omni_pool_lerp(delta: float) -> void:
	# Smooth 0.18s light interpolation across the 8-slot OmniLight3D pool (zero extra lights, zero pop-in!)
	var k_lerp: float = 1.0 if delta <= 0.0 else clampf(delta / 0.18, 0.0, 1.0)
	for i in range(mini(_omni_pool.size(), _omni_pool_state.size())):
		var ol: OmniLight3D = _omni_pool[i]
		var st_i: Dictionary = _omni_pool_state[i]
		if not bool(st_i["inited"]):
			ol.visible = false
			continue
		var cur_p: Vector3 = (st_i["cur_pos"] as Vector3).lerp(st_i["tgt_pos"] as Vector3, k_lerp)
		var cur_c: Color = (st_i["cur_col"] as Color).lerp(st_i["tgt_col"] as Color, k_lerp)
		var cur_e: float = lerpf(float(st_i["cur_e"]), float(st_i["tgt_e"]), k_lerp)
		var cur_r: float = lerpf(float(st_i["cur_rng"]), float(st_i["tgt_rng"]), k_lerp)
		var cur_vf: float = lerpf(float(st_i["cur_vf"]), float(st_i["tgt_vf"]), k_lerp)
		st_i["cur_pos"] = cur_p
		st_i["cur_col"] = cur_c
		st_i["cur_e"] = cur_e
		st_i["cur_rng"] = cur_r
		st_i["cur_vf"] = cur_vf
		if not bool(st_i["active"]) and cur_e <= 0.05:
			st_i["cur_e"] = 0.0
			ol.visible = false
			ol.light_energy = 0.0
		else:
			ol.visible = true
			ol.position = cur_p
			ol.light_color = cur_c
			ol.omni_range = cur_r
			ol.light_volumetric_fog_energy = cur_vf
			ol.light_energy = cur_e * (0.91 + 0.11 * sin(_time * 7.8 + float(i) * 2.1))

func _update_motes_3d(delta: float) -> void:
	if _mote_mmi == null or _mote_mmi.multimesh == null:
		return
	var mm: MultiMesh = _mote_mmi.multimesh
	var chap_m: int = _current_chapter()
	if chap_m != _mote_last_chap:
		_refresh_mote_instance_colors(chap_m)
		_mote_plume_anchors_dirty = true
	var is_foundry_mote: bool = chap_m >= 5
	var surge_mote: bool = is_foundry_mote and _foundry_emergency_surge
	var vel_y: float = (0.68 * (1.65 if surge_mote else 1.0)) if is_foundry_mote else (-float(m.current_biome.get("mote_vel_y", -8.0)) * 0.025)
	var turb_freq: float = (1.45 * (1.25 if surge_mote else 1.0)) if is_foundry_mote else 1.0
	var turb_amp: float = (0.72 * (1.15 if surge_mote else 1.0)) if is_foundry_mote else 0.52

	# Cache Ch. V-VI furnace / hot casting bed / chasm plume & wheel-strike impact anchors (0 per-frame Array allocs!)
	if is_foundry_mote and _mote_plume_anchors_dirty:
		_mote_plume_anchors.clear()
		_rebuild_cascade_impact_anchors()
		for fp_a in _foundry_furnace_positions:
			_mote_plume_anchors.append(fp_a)
		if _mote_plume_anchors.is_empty():
			for bf_a in _level_data.get("blast_furnaces", []):
				var bfr_a: Variant = bf_a.get("root")
				if is_instance_valid(bfr_a):
					_mote_plume_anchors.append((bfr_a as Node3D).position + Vector3(0.0, 0.8, 0.6))
		for cb_a in _level_data.get("casting_beds", []):
			if float(cb_a.get("cool_t", 0.0)) < 0.75:
				var cbp_a: Vector2i = cb_a.get("pos", Vector2i(-1, -1))
				if cbp_a.x >= 0:
					_mote_plume_anchors.append(Builder.grid_to_3d_center(cbp_a, int(m.elevation.get(cbp_a, 1))))
		for ch_a in _foundry_chasm_anchor_positions:
			_mote_plume_anchors.append(ch_a)
		for mc_imp in _mote_cascade_impacts:
			_mote_plume_anchors.append(mc_imp)
		_mote_plume_anchors_dirty = false
	var has_cascade_sparks: bool = is_foundry_mote and not _mote_cascade_impacts.is_empty()
	var anchored_half: int = (_mote_entries.size() >> 1) if (is_foundry_mote and not _mote_plume_anchors.is_empty()) else 0

	for md in _mote_entries:
		var idx: int = int(md["idx"])
		var off: Vector3 = md["off"]
		var ph: float = float(md["phase"])
		var spd: float = float(md["speed"])
		var base_sc: float = float(md.get("base_sc", 1.0))
		var kind_m: int = int(md.get("kind", idx % 3))
		# Pale slag ash drifts lazily; hot white-gold sparks rise briskly!
		var vy_kind: float = (1.18 if kind_m == 0 else (0.95 if kind_m == 1 else 0.56)) if is_foundry_mote else 1.0
		if has_cascade_sparks and idx < CASCADE_SPARK_SLOTS:
			# Dedicated 16-spark ballistic molten fountain erupting right off the spinning Foundry Wheel strike zone (0 extra draws!)
			var imp: Vector3 = _mote_cascade_impacts[idx % _mote_cascade_impacts.size()]
			var rate_s: float = (0.85 + spd * 0.65) * (1.35 if surge_mote else 1.0)
			var t_cyc: float = _time * rate_s + ph
			var burst_id: float = floor(t_cyc)
			var u_s: float = t_cyc - burst_id
			var ang_s: float = ph * 2.93 + burst_id * 1.618
			var reach_s: float = 0.95 + fmod(ph * 1.7 + burst_id * 0.37, 1.35)
			var arc_r: float = 0.22 + u_s * reach_s
			var arc_y: float = imp.y + u_s * (2.35 + fmod(ph, 0.85)) - u_s * u_s * 3.10
			var env_s: float = sin(clampf(u_s, 0.0, 1.0) * PI)
			var sc_s: float = maxf(0.05, base_sc * 1.30 * env_s)
			var pos_s := Vector3(
				imp.x + cos(ang_s) * arc_r,
				arc_y,
				imp.z + sin(ang_s) * arc_r
			)
			mm.set_instance_transform(idx, Transform3D(Basis.from_scale(Vector3(sc_s, sc_s, sc_s)), pos_s))
		elif is_foundry_mote and idx < anchored_half:
			var anc: Vector3 = _mote_plume_anchors[idx % _mote_plume_anchors.size()]
			off.y = fposmod(off.y + vel_y * vy_kind * 1.35 * spd * delta, 7.6)
			md["off"] = off
			var env_a: float = sin(clampf(off.y / 7.6, 0.0, 1.0) * PI)
			var sc_a: float = maxf(0.05, base_sc * (1.18 if kind_m == 0 else 1.06) * env_a)
			var rise_y: float = (-1.8 + off.y) if anc.y <= 0.5 else (anc.y - 0.5 + off.y * 0.82)
			var pos_a := Vector3(
				anc.x + sin(ph * 1.73) * 1.65 + sin(_time * spd * turb_freq + ph) * turb_amp,
				rise_y,
				anc.z + cos(ph * 2.17) * 1.65 + cos(_time * spd * (0.8 * turb_freq) + ph) * turb_amp
			)
			mm.set_instance_transform(idx, Transform3D(Basis.from_scale(Vector3(sc_a, sc_a, sc_a)), pos_a))
		else:
			off.y = fposmod(off.y + vel_y * vy_kind * spd * delta, 6.4)
			md["off"] = off
			var env_fade: float = sin(clampf(off.y / 6.4, 0.0, 1.0) * PI)
			var sc_now: float = maxf(0.05, base_sc * env_fade)
			var pos_m := Vector3(
				_cam_focus_3d.x + off.x + sin(_time * spd * turb_freq + ph) * turb_amp,
				maxf(0.25, _cam_focus_3d.y - 1.0 + off.y),
				_cam_focus_3d.z + off.z + cos(_time * spd * (0.8 * turb_freq) + ph) * turb_amp
			)
			mm.set_instance_transform(idx, Transform3D(Basis.from_scale(Vector3(sc_now, sc_now, sc_now)), pos_m))

# ==============================================================================
# 3D Tactical Floor Overlays & World-to-Screen 2D Micro-HUD
# ==============================================================================

func _update_reticles_3d(delta: float) -> void:
	if m == null or m.realtime == null or m.intro_pan_active or (m.modal_overlay != null and m.modal_overlay.visible) or (m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing):
		if _aim_ring_3d != null: _aim_ring_3d.visible = false
		if _aim_dot_3d != null: _aim_dot_3d.visible = false
		if _kick_beam_3d != null: _kick_beam_3d.visible = false
		if _kick_bounce_beam_3d != null: _kick_bounce_beam_3d.visible = false
		if _kick_tip_3d != null: _kick_tip_3d.visible = false
		for cr_h in _kick_chain_rings_3d:
			if is_instance_valid(cr_h): cr_h.visible = false
		if _spell_ring_3d != null: _spell_ring_3d.visible = false
		return

	var rt = m.realtime
	var aw: Vector2 = rt.aim_world
	var plat_hit: Dictionary = _sample_rideable_platform_3d(aw)
	var is_moving_plat: bool = bool(plat_hit.get("hit", false)) and bool(plat_hit.get("is_moving", false))
	var is_static_bridge: bool = bool(plat_hit.get("hit", false)) and not is_moving_plat
	var aim_gx: int = clampi(int(floor(aw.x / TILE_SIZE)), 0, maxi(0, m.map_w - 1))
	var aim_gy: int = clampi(int(floor(aw.y / TILE_SIZE)), 0, maxi(0, m.map_h - 1))
	var aim_gp := Vector2i(aim_gx, aim_gy)
	var aim_dyn_chasm: bool = (m.obstacles_sys != null and m.obstacles_sys.is_tile_dynamic_chasm(aim_gp))
	var is_over_pit: bool = (not is_moving_plat) and (not is_static_bridge) and (m.chasms.has(aim_gp) or aim_dyn_chasm)
	var ay: float = sample_height_3d(aw) + 0.04
	var ret_alpha: float = 0.76
	if is_moving_plat:
		ay = float(plat_hit["y"]) + 0.06
		ret_alpha = 0.90
	elif is_static_bridge:
		ay = float(plat_hit["y"]) + 0.04
		ret_alpha = 0.76
	elif is_over_pit:
		ay = _get_hero_live_y_3d() + 0.06
		ret_alpha = 0.88
	var aim_3d := Vector3(aw.x * SCALE_2D_TO_3D, ay, aw.y * SCALE_2D_TO_3D)
	if _aim_ring_3d != null:
		_aim_ring_3d.visible = true
		_aim_ring_3d.position = aim_3d
		if _reticle_mat != null:
			var hover_hostile: bool = false
			for e_h in m.entities:
				if int(e_h.get("hp", 0)) > 0 and e_h.get("kind") == "MONSTER" and m.is_entity_in_fov(e_h):
					var ew: Vector2 = e_h.get("wpos", m._grid_to_world(e_h["pos"]))
					if ew.distance_squared_to(aw) < 1296.0:
						hover_hostile = true
						break
			_aim_ring_3d.scale = Vector3.ONE
			_reticle_mat.set_shader_parameter("reticle_alpha", ret_alpha)
			if rt.focus_active:
				_reticle_mat.set_shader_parameter("reticle_color", Vector3(0.36, 0.88, 1.0))
				_reticle_mat.set_shader_parameter("spin_speed", 2.2)
			elif hover_hostile:
				_reticle_mat.set_shader_parameter("reticle_color", Vector3(1.0, 0.34, 0.22))
				_reticle_mat.set_shader_parameter("spin_speed", 1.5)
			elif is_moving_plat:
				# Crisp luminous emerald-teal "LAND HERE!" cue on moving platform decks!
				_reticle_mat.set_shader_parameter("reticle_color", Vector3(0.30, 0.98, 0.72))
				_reticle_mat.set_shader_parameter("spin_speed", 1.65)
			else:
				_reticle_mat.set_shader_parameter("reticle_color", Vector3(0.96, 0.74, 0.34))
				_reticle_mat.set_shader_parameter("spin_speed", 0.65)
	if _aim_dot_3d != null:
		_aim_dot_3d.visible = false

	# Animated Multi-Leg Force-Chevron Kick Preview Ribbon (Leg 1 + Bank-Shot/Prism Leg 2 + Chain Impact Rings!)
	var k_vis: bool = is_instance_valid(rt.kick_preview_line) and rt.kick_preview_line.visible and rt.kick_preview_line.points.size() >= 2
	var pv_info: Dictionary = rt.last_kick_preview if not rt.last_kick_preview.is_empty() else {}
	var raw_pts_3d: Array = pv_info.get("points", [])
	if raw_pts_3d.size() < 2 and k_vis:
		raw_pts_3d = [rt.kick_preview_line.points[0], rt.kick_preview_line.points[1]]
	if k_vis and raw_pts_3d.size() >= 2 and _kick_beam_3d != null and _kick_tip_3d != null:
		var p0_2d: Vector2 = raw_pts_3d[0]
		var p1_2d: Vector2 = raw_pts_3d[1]
		var kcol: Color = pv_info.get("col", rt.kick_preview_line.default_color)
		_kick_col = kcol
		var ky: float = _get_hero_live_y_3d() + 0.11
		var a3 := Vector3(p0_2d.x * SCALE_2D_TO_3D, ky, p0_2d.y * SCALE_2D_TO_3D)
		var b3 := Vector3(p1_2d.x * SCALE_2D_TO_3D, ky, p1_2d.y * SCALE_2D_TO_3D)
		var seg: Vector3 = b3 - a3
		var seg_len: float = maxf(0.25, seg.length())
		if _kick_mat != null:
			_kick_mat.albedo_color = Color(kcol.r, kcol.g, kcol.b, 0.86)
		if _kick_ribbon_mat != null:
			_kick_ribbon_mat.set_shader_parameter("ribbon_color", Vector3(kcol.r, kcol.g, kcol.b))
			_kick_ribbon_mat.set_shader_parameter("ribbon_len", seg_len)
		if _kick_tip_mat != null:
			_kick_tip_mat.set_shader_parameter("reticle_color", Vector3(kcol.r, kcol.g, kcol.b))
		var k_pow: float = clampf(float(pv_info.get("power_frac", 0.35)), 0.0, 1.0)
		_kick_beam_3d.visible = true
		_kick_beam_3d.position = (a3 + b3) * 0.5
		_kick_beam_3d.scale = Vector3(lerpf(0.92, 1.42, k_pow), seg_len, 1.0)
		_kick_beam_3d.rotation = Vector3(-PI * 0.5, atan2(-seg.x, -seg.z), 0.0)

		var tip_2d: Vector2 = raw_pts_3d[raw_pts_3d.size() - 1]
		if raw_pts_3d.size() >= 3 and _kick_bounce_beam_3d != null:
			var p2_2d: Vector2 = raw_pts_3d[2]
			var c3 := Vector3(p2_2d.x * SCALE_2D_TO_3D, ky, p2_2d.y * SCALE_2D_TO_3D)
			var seg2: Vector3 = c3 - b3
			var seg2_len: float = seg2.length()
			if seg2_len > 0.20:
				var bcol := Color(0.26, 0.88, 1.0)
				if _kick_bounce_ribbon_mat != null:
					_kick_bounce_ribbon_mat.set_shader_parameter("ribbon_color", Vector3(bcol.r, bcol.g, bcol.b))
					_kick_bounce_ribbon_mat.set_shader_parameter("ribbon_len", seg2_len)
				_kick_bounce_beam_3d.visible = true
				_kick_bounce_beam_3d.position = (b3 + c3) * 0.5
				_kick_bounce_beam_3d.scale = Vector3(1.0, seg2_len, 1.0)
				_kick_bounce_beam_3d.rotation = Vector3(-PI * 0.5, atan2(-seg2.x, -seg2.z), 0.0)
			else:
				_kick_bounce_beam_3d.visible = false
		elif _kick_bounce_beam_3d != null:
			_kick_bounce_beam_3d.visible = false

		_kick_tip_3d.visible = true
		var tip_plat: Dictionary = _sample_rideable_platform_3d(tip_2d)
		var tip_gx: int = clampi(int(floor(tip_2d.x / TILE_SIZE)), 0, maxi(0, m.map_w - 1))
		var tip_gy: int = clampi(int(floor(tip_2d.y / TILE_SIZE)), 0, maxi(0, m.map_h - 1))
		var tip_gp := Vector2i(tip_gx, tip_gy)
		var tip_y: float = sample_height_3d(tip_2d) + 0.06
		if bool(tip_plat.get("hit", false)):
			tip_y = float(tip_plat["y"]) + 0.06
		elif m.chasms.has(tip_gp) or (m.obstacles_sys != null and m.obstacles_sys.is_tile_dynamic_chasm(tip_gp)):
			tip_y = ky - 0.05
		_kick_tip_3d.position = Vector3(tip_2d.x * SCALE_2D_TO_3D, tip_y, tip_2d.y * SCALE_2D_TO_3D)

		# Glowing Chain Target Highlight Rings along downstream hits!
		var ch_hits: Array = pv_info.get("chain_hits", [])
		for ci_h in range(_kick_chain_rings_3d.size()):
			var cr_n: MeshInstance3D = _kick_chain_rings_3d[ci_h]
			if ci_h < ch_hits.size():
				var ch_d: Dictionary = ch_hits[ci_h]
				var cw_h: Vector2 = ch_d["wpos"]
				var cc_h: Color = ch_d.get("col", Color("#fde047"))
				cr_n.visible = true
				cr_n.position = Vector3(cw_h.x * SCALE_2D_TO_3D, sample_height_3d(cw_h) + 0.08, cw_h.y * SCALE_2D_TO_3D)
				if ci_h < _kick_chain_mats.size() and _kick_chain_mats[ci_h] != null:
					_kick_chain_mats[ci_h].set_shader_parameter("reticle_color", Vector3(cc_h.r, cc_h.g, cc_h.b))
			else:
				cr_n.visible = false
	else:
		if _kick_beam_3d != null: _kick_beam_3d.visible = false
		if _kick_bounce_beam_3d != null: _kick_bounce_beam_3d.visible = false
		if _kick_tip_3d != null: _kick_tip_3d.visible = false
		for cr_h2 in _kick_chain_rings_3d:
			if is_instance_valid(cr_h2): cr_h2.visible = false

	# Armed / Active-Preview RMB Spell Engraved Arcane Target Ring in True 3D!
	if _spell_ring_3d != null:
		var pv_rmb: bool = (not rt.rmb_ability.is_empty()) and (rt.rmb_preview_timer > 0.0 or rt.focus_active)
		var has_armed: bool = (not rt.armed_ability.is_empty()) or pv_rmb
		_spell_ring_3d.visible = has_armed
		if has_armed:
			_spell_ring_3d.position = aim_3d + Vector3(0.0, 0.05, 0.0)
			var pv_ab3: Dictionary = rt.armed_ability if not rt.armed_ability.is_empty() else rt.rmb_ability
			var scol: Color = pv_ab3.get("color", Color("#38bdf8"))
			if _spell_ring_mat != null:
				_spell_ring_mat.set_shader_parameter("reticle_color", Vector3(scol.r, scol.g, scol.b))

func _update_popups_3d(delta: float) -> void:
	for i in range(_popups_3d.size() - 1, -1, -1):
		var pd: Dictionary = _popups_3d[i]
		pd["t"] = float(pd["t"]) + delta
		pd["pos3"] = (pd["pos3"] as Vector3) + Vector3(0.0, delta * 1.45, 0.0)
		if float(pd["t"]) >= float(pd["dur"]):
			_popups_3d.remove_at(i)

func _draw_micro_hud() -> void:
	if not active or m == null or cam3d == null or not cam3d.is_inside_tree():
		return
	var font: Font = m.fantasy_font if m.fantasy_font != null else ThemeDB.fallback_font
	var disp_font: Font = m.fantasy_display_font if ("fantasy_display_font" in m and m.fantasy_display_font != null) else font
	if font == null:
		return

	# 1. AAA Forged Dark-Bronze Enemy HP Bars, Delayed Damage-Drain Trails, Vector Shield Crests & Overseer Plates!
	var crown_tex: Texture2D = IconBank.get_icon("ui_crown")
	var ov_lbl_w: float = disp_font.get_string_size("OVERSEER", HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	var excl_w: float = disp_font.get_string_size("!", HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	var quest_w: float = disp_font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	var ov_pulse: float = 0.5 + 0.5 * sin(_time * 6.5)
	for e in m.entities:
		var hp: int = int(e.get("hp", 0))
		var max_hp: int = maxi(1, int(e.get("max_hp", 1)))
		if hp <= 0:
			continue
		var kind: String = str(e.get("kind", ""))
		if kind != "MONSTER" and kind != "ALLY":
			continue
		if str(e.get("archetype", "")) == "BOSS":
			continue # Boss already displays the grand top-center Gothic Boss Health Bar!
		if not (m.intro_pan_active or m.is_entity_in_fov(e)):
			continue
		var sz_t: int = int(e.get("size_tiles", 1))
		var w2: Vector2 = e["wpos"] if e.has("wpos") else m._grid_to_world(e.get("pos", Vector2i.ZERO))
		var top_h: float = (3.45 if sz_t >= 2 else 2.38) + maxf(0.0, float(e.get("height_z", 0.0)))
		var p3 := Vector3(w2.x * SCALE_2D_TO_3D, sample_height_3d(w2) + top_h, w2.y * SCALE_2D_TO_3D)
		if cam3d.is_position_behind(p3):
			continue
		var sp: Vector2 = cam3d.unproject_position(p3)
		var is_ov: bool = bool(e.get("is_overseer", false))
		var bar_w: float = 64.0 if sz_t >= 2 else (46.0 if is_ov else 38.0)
		var bar_h: float = 7.0 if sz_t >= 2 else 5.5
		var ratio: float = clampf(float(hp) / float(max_hp), 0.0, 1.0)
		var eid_s: String = str(e.get("id", ""))
		var prev_tr: float = float(_enemy_hp_trails.get(eid_s, ratio))
		if prev_tr < ratio:
			prev_tr = ratio
		else:
			prev_tr = lerpf(prev_tr, ratio, 0.14)
		_enemy_hp_trails[eid_s] = prev_tr

		var bx: float = sp.x - bar_w * 0.5
		var by: float = sp.y - 9.0
		var rim_col: Color = Color(0.86, 0.68, 0.28, 0.94) if (is_ov or sz_t >= 2) else Color(0.50, 0.41, 0.31, 0.90)
		# 2-pass soft drop shadow separating bars cleanly from both obsidian stone and furnace glare
		_overlay_ctrl.draw_rect(Rect2(bx - 3.5, by - 2.0, bar_w + 7.0, bar_h + 7.5), Color(0.0, 0.0, 0.0, 0.26))
		_overlay_ctrl.draw_rect(Rect2(bx - 2.5, by - 1.0, bar_w + 5.0, bar_h + 5.5), Color(0.01, 0.01, 0.02, 0.48))
		# Dark forged bezel + recessed obsidian trough
		_overlay_ctrl.draw_rect(Rect2(bx - 2.0, by - 2.0, bar_w + 4.0, bar_h + 4.0), Color(0.04, 0.032, 0.045, 0.95))
		_overlay_ctrl.draw_rect(Rect2(bx, by, bar_w, bar_h), Color(0.08, 0.045, 0.055, 0.96))
		# Directional metallic bronze bevel (bright top edge, shaded bottom edge, tarnished flanks)
		_overlay_ctrl.draw_line(Vector2(bx - 1.2, by - 1.2), Vector2(bx - 1.2, by + bar_h + 1.2), rim_col.darkened(0.12), 1.1)
		_overlay_ctrl.draw_line(Vector2(bx + bar_w + 1.2, by - 1.2), Vector2(bx + bar_w + 1.2, by + bar_h + 1.2), rim_col.darkened(0.24), 1.1)
		_overlay_ctrl.draw_line(Vector2(bx - 1.5, by - 1.3), Vector2(bx + bar_w + 1.5, by - 1.3), rim_col.lightened(0.28), 1.15)
		_overlay_ctrl.draw_line(Vector2(bx - 1.5, by + bar_h + 1.3), Vector2(bx + bar_w + 1.5, by + bar_h + 1.3), rim_col.darkened(0.38), 1.15)
		if is_ov or sz_t >= 2:
			var riv_c: Color = rim_col.lightened(0.36)
			_overlay_ctrl.draw_rect(Rect2(bx - 2.4, by - 2.4, 2.0, 2.0), riv_c)
			_overlay_ctrl.draw_rect(Rect2(bx + bar_w + 0.4, by - 2.4, 2.0, 2.0), riv_c)
			_overlay_ctrl.draw_rect(Rect2(bx - 2.4, by + bar_h + 0.4, 2.0, 2.0), riv_c.darkened(0.22))
			_overlay_ctrl.draw_rect(Rect2(bx + bar_w + 0.4, by + bar_h + 0.4, 2.0, 2.0), riv_c.darkened(0.22))
		# Delayed warm-white damage-drain trail
		if prev_tr > ratio + 0.005:
			_overlay_ctrl.draw_rect(Rect2(bx, by, bar_w * prev_tr, bar_h), Color(1.0, 0.92, 0.72, 0.88))
		# Live health fill + upper glass specular highlight + lower enamel shadow volume
		var fill_c: Color = Color(0.20, 0.82, 0.50) if kind == "ALLY" else (Color(0.95, 0.54, 0.14) if sz_t >= 2 else Color(0.88, 0.18, 0.20))
		var fill_w: float = bar_w * ratio
		if fill_w > 0.5:
			_overlay_ctrl.draw_rect(Rect2(bx, by, fill_w, bar_h), fill_c)
			if fill_w > 2.0:
				_overlay_ctrl.draw_rect(Rect2(bx, by, fill_w, 1.6), fill_c.lightened(0.38))
				_overlay_ctrl.draw_rect(Rect2(bx, by + bar_h - 1.5, fill_w, 1.5), fill_c.darkened(0.42))
		# Faint 1px vertical 10-HP notch ticks (capped at 5 ticks)
		if max_hp > 10:
			var hp_step: float = 10.0 if max_hp <= 60 else (float(max_hp) / 6.0)
			var inv_max_hp: float = 1.0 / float(max_hp)
			var t_hp: float = hp_step
			var ticks_drawn: int = 0
			while t_hp < float(max_hp) - 0.5 and ticks_drawn < 5:
				var tx: float = bx + bar_w * (t_hp * inv_max_hp)
				_overlay_ctrl.draw_line(Vector2(tx, by + 0.5), Vector2(tx, by + bar_h - 0.5), Color(0.03, 0.02, 0.03, 0.42), 1.0)
				t_hp += hp_step
				ticks_drawn += 1

		# Crisp hand-painted elemental status icons right beside HP bar (zero per-frame array alloc!)
		var st_x: float = bx + bar_w + 5.0
		var is_brittle: bool = int(e.get("brittle_turns", 0)) > 0
		if is_brittle:
			var t_br := IconBank.get_status_icon("brittle")
			if t_br != null:
				_overlay_ctrl.draw_texture_rect(t_br, Rect2(st_x, by - 4.0, 14.0, 14.0), false)
				st_x += 15.0
		if int(e.get("burn_turns", 0)) > 0:
			var t_bu := IconBank.get_status_icon("burn")
			if t_bu != null:
				_overlay_ctrl.draw_texture_rect(t_bu, Rect2(st_x, by - 4.0, 14.0, 14.0), false)
				st_x += 15.0
		if int(e.get("shock_turns", 0)) > 0:
			var t_sh := IconBank.get_status_icon("shock")
			if t_sh != null:
				_overlay_ctrl.draw_texture_rect(t_sh, Rect2(st_x, by - 4.0, 14.0, 14.0), false)
				st_x += 15.0
		if int(e.get("acid_turns", 0)) > 0:
			var t_ac := IconBank.get_status_icon("acid")
			if t_ac != null:
				_overlay_ctrl.draw_texture_rect(t_ac, Rect2(st_x, by - 4.0, 14.0, 14.0), false)
				st_x += 15.0
		# Forged vector heater-shield crest (replaces raw "SHD" text; fractures amber during armor crack!)
		if e.has("shield_dir") and not is_brittle:
			var sh_cracked: bool = float(e.get("armor_crack_timer", 0.0)) > 0.0
			var sh_pos := Vector2(st_x + 6.5, by + bar_h * 0.5)
			_overlay_ctrl.draw_set_transform(sh_pos + Vector2(1.0, 1.5))
			_overlay_ctrl.draw_colored_polygon(_SHIELD_POLY, Color(0.0, 0.0, 0.0, 0.54))
			_overlay_ctrl.draw_set_transform(sh_pos)
			if sh_cracked:
				_overlay_ctrl.draw_colored_polygon(_SHIELD_POLY, Color(0.82, 0.40, 0.12, 0.96))
				_overlay_ctrl.draw_colored_polygon(_SHIELD_HI_POLY, Color(1.0, 0.76, 0.34, 0.82))
				_overlay_ctrl.draw_line(Vector2(-3.8, -4.4), Vector2(0.5, 0.2), Color(0.14, 0.04, 0.02, 0.96), 1.45)
				_overlay_ctrl.draw_line(Vector2(0.5, 0.2), Vector2(3.5, 3.4), Color(0.14, 0.04, 0.02, 0.96), 1.35)
				_overlay_ctrl.draw_line(Vector2(-3.3, -4.7), Vector2(0.9, -0.1), Color(1.0, 0.92, 0.64, 0.88), 0.9)
				_overlay_ctrl.draw_polyline(_SHIELD_RIM_POLY, Color(1.0, 0.64, 0.22, 0.98), 1.25, true)
			else:
				_overlay_ctrl.draw_colored_polygon(_SHIELD_POLY, Color(0.28, 0.42, 0.58, 0.96))
				_overlay_ctrl.draw_colored_polygon(_SHIELD_HI_POLY, Color(0.56, 0.74, 0.90, 0.72))
				_overlay_ctrl.draw_line(Vector2(0.0, -5.2), Vector2(0.0, 5.2), Color(0.76, 0.86, 0.96, 0.55), 1.0)
				_overlay_ctrl.draw_polyline(_SHIELD_RIM_POLY, Color(0.84, 0.68, 0.36, 0.96), 1.25, true)
			_overlay_ctrl.draw_set_transform(Vector2.ZERO)

		# Stealth Alert 4-pt Diamond Pip (? / !) & Gilded Dark-Obsidian OVERSEER Crest Plate
		var alert_s: String = str(e.get("alert", "UNWARY"))
		var alert_mode: int = 2 if alert_s == "HOSTILE" else (1 if (alert_s == "ALERT" or alert_s == "INVESTIGATING") else 0)
		var pill_x: float = sp.x
		var pill_y: float = by - 19.0
		var pill_w: float = 0.0
		var pill_h: float = 15.0
		if is_ov:
			pill_w = (15.0 if crown_tex != null else 0.0) + ov_lbl_w + 10.0
			pill_x = sp.x - pill_w * 0.5
			var ov_rim: Color = Color(0.86, 0.68, 0.28, 0.95).lerp(Color(0.98, 0.30, 0.22, 0.98), ov_pulse * 0.55) if alert_mode == 2 else Color(0.86, 0.68, 0.28, 0.95)
			_overlay_ctrl.draw_rect(Rect2(pill_x - 1.5, pill_y - 0.5, pill_w + 3.0, pill_h + 3.0), Color(0.0, 0.0, 0.0, 0.46))
			_overlay_ctrl.draw_rect(Rect2(pill_x, pill_y, pill_w, pill_h), Color(0.055, 0.045, 0.068, 0.94))
			_overlay_ctrl.draw_rect(Rect2(pill_x, pill_y, pill_w, pill_h), ov_rim, false, 1.0)
			_overlay_ctrl.draw_line(Vector2(pill_x + 1.0, pill_y + 1.0), Vector2(pill_x + pill_w - 1.0, pill_y + 1.0), Color(ov_rim.r, ov_rim.g, ov_rim.b, 0.45), 1.0)
			var sx: float = pill_x + 5.0
			if crown_tex != null:
				_overlay_ctrl.draw_texture_rect(crown_tex, Rect2(sx, pill_y + 1.0, 13.0, 13.0), false)
				sx += 15.0
			_overlay_ctrl.draw_string(disp_font, Vector2(sx + 1.0, pill_y + 12.0), "OVERSEER", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.0, 0.0, 0.0, 0.95))
			_overlay_ctrl.draw_string(disp_font, Vector2(sx, pill_y + 11.0), "OVERSEER", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.99, 0.90, 0.60, 0.98))
		if alert_mode > 0:
			var pip_pos: Vector2 = Vector2(pill_x + pill_w + 6.0, pill_y + pill_h * 0.5) if is_ov else Vector2(sp.x, by - 10.5)
			var pip_bg: Color = Color(0.58, 0.09, 0.10, 0.96) if alert_mode == 2 else Color(0.52, 0.36, 0.08, 0.96)
			var pip_rim: Color = Color(1.0, 0.38, 0.28, 0.98) if alert_mode == 2 else Color(1.0, 0.84, 0.32, 0.98)
			var pip_glyph: String = "!" if alert_mode == 2 else "?"
			var pip_glyph_col: Color = Color(1.0, 0.94, 0.88, 0.98) if alert_mode == 2 else Color(1.0, 0.96, 0.72, 0.98)
			_overlay_ctrl.draw_set_transform(pip_pos + Vector2(1.0, 1.4))
			_overlay_ctrl.draw_colored_polygon(_ALERT_DIAMOND_POLY, Color(0.0, 0.0, 0.0, 0.55))
			_overlay_ctrl.draw_set_transform(pip_pos)
			_overlay_ctrl.draw_colored_polygon(_ALERT_DIAMOND_POLY, pip_bg)
			_overlay_ctrl.draw_polyline(_ALERT_DIAMOND_RIM, pip_rim, 1.2, true)
			_overlay_ctrl.draw_set_transform(Vector2.ZERO)
			var gw: float = excl_w if alert_mode == 2 else quest_w
			_overlay_ctrl.draw_string(disp_font, Vector2(pip_pos.x - gw * 0.5 + 0.8, pip_pos.y + 4.0), pip_glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.0, 0.0, 0.0, 0.92))
			_overlay_ctrl.draw_string(disp_font, Vector2(pip_pos.x - gw * 0.5, pip_pos.y + 3.2), pip_glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, pip_glyph_col)

	# 2. Forged Gothic [E] Context Interact Prompt Pill
	if m.realtime != null and is_instance_valid(m.realtime.interact_prompt) and m.realtime.interact_prompt.visible and not m.intro_pan_active:
		var ip_txt: String = m.realtime.interact_prompt.text
		var pw: Vector2 = m.player_ent.get("wpos", Vector2.ZERO)
		var pp3 := Vector3(pw.x * SCALE_2D_TO_3D, _get_hero_live_y_3d() + 2.65, pw.y * SCALE_2D_TO_3D)
		if not cam3d.is_position_behind(pp3):
			var sp_e: Vector2 = cam3d.unproject_position(pp3)
			var tw_e: float = font.get_string_size(ip_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			var er := Rect2(sp_e.x - tw_e * 0.5 - 10.0, sp_e.y - 17.0, tw_e + 20.0, 24.0)
			_overlay_ctrl.draw_rect(er, Color(0.055, 0.048, 0.060, 0.92))
			_overlay_ctrl.draw_rect(er, Color(0.84, 0.64, 0.26, 0.92), false, 1.5)
			_overlay_ctrl.draw_string(font, Vector2(sp_e.x - tw_e * 0.5 + 1.0, sp_e.y + 1.0), ip_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0, 0, 0, 0.9))
			_overlay_ctrl.draw_string(font, Vector2(sp_e.x - tw_e * 0.5, sp_e.y), ip_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.93, 0.68))

	# 3. Forged Kick Preview Callout Pill (DOMINO SLAM! / CHASM KILL! / WALL SHATTER!)
	if m.realtime != null and is_instance_valid(m.realtime.kick_preview_lbl) and m.realtime.kick_preview_lbl.visible and _kick_tip_3d != null and _kick_tip_3d.visible:
		var ktxt: String = m.realtime.kick_preview_lbl.text
		var kp3: Vector3 = _kick_tip_3d.position + Vector3(0.0, 0.95, 0.0)
		if not cam3d.is_position_behind(kp3):
			var sp_k: Vector2 = cam3d.unproject_position(kp3)
			var ktw: float = font.get_string_size(ktxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			var kr := Rect2(sp_k.x - ktw * 0.5 - 8.0, sp_k.y - 15.0, ktw + 16.0, 21.0)
			_overlay_ctrl.draw_rect(kr, Color(0.06, 0.045, 0.035, 0.88))
			_overlay_ctrl.draw_rect(kr, Color(_kick_col.r, _kick_col.g, _kick_col.b, 0.86), false, 1.3)
			_overlay_ctrl.draw_string(font, Vector2(sp_k.x - ktw * 0.5 + 1.0, sp_k.y + 1.0), ktxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0, 0, 0, 0.95))
			_overlay_ctrl.draw_string(font, Vector2(sp_k.x - ktw * 0.5, sp_k.y), ktxt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, _kick_col.lightened(0.22))

	# 4. Elastic Spring Floating Combat Popups (CRIT!, PARRIED!, DOMINO SLAM!, Damage & Combos!)
	for pd in _popups_3d:
		var p3: Vector3 = pd["pos3"]
		if cam3d.is_position_behind(p3):
			continue
		var sp_p: Vector2 = cam3d.unproject_position(p3)
		var t_p: float = float(pd["t"])
		var dur_p: float = maxf(0.1, float(pd["dur"]))
		var alpha_p: float = 1.0 - smoothstep(0.58, 1.0, t_p / dur_p)
		var pc: Color = pd["col"]
		var txt_p: String = str(pd["text"])
		var is_big: bool = txt_p.contains("!") or txt_p.contains("CRIT") or txt_p.contains("PARR") or txt_p.contains("RIPOSTE")
		var pop_font: Font = disp_font if is_big else font
		var pop_boost: float = 1.0 + (1.0 - smoothstep(0.0, 0.16, t_p)) * (0.42 if is_big else 0.24)
		var fsz: int = clampi(int(round((17.0 if is_big else 15.0) * pop_boost)), 14, 24)
		var tw_p: float = pop_font.get_string_size(txt_p, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz).x
		var draw_p := Vector2(sp_p.x - tw_p * 0.5, sp_p.y)
		# Crisp 4-way dark outline + bright vibrant popup fill
		var sh_c := Color(0.0, 0.0, 0.0, alpha_p * 0.94)
		_overlay_ctrl.draw_string(pop_font, draw_p + Vector2(1.5, 1.5), txt_p, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, sh_c)
		_overlay_ctrl.draw_string(pop_font, draw_p + Vector2(-1.0, 1.0), txt_p, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, sh_c)
		_overlay_ctrl.draw_string(pop_font, draw_p, txt_p, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, Color(pc.r, pc.g, pc.b, alpha_p))

	# 4. Curated Map Maker Live 3D Overlays (Grid, Brush Footprint, Wire Links, Patrol Splines, Physics Rulers & Validator Pins!)
	if m.is_map_maker_mode and m.map_maker != null and m.map_maker.has_method("draw_3d_overlay"):
		m.map_maker.draw_3d_overlay(_overlay_ctrl, cam3d, font, disp_font)

# ==============================================================================
# Live 3D VFX Bridge (Volumetric Flipbooks, Beams, Shockwaves, Slash Arcs, Popups)
# ==============================================================================

func _get_flipbook_tex(kind: String) -> Texture2D:
	if _flipbook_tex_cache.has(kind):
		return _flipbook_tex_cache[kind] as Texture2D
	var fname: String = ""
	match kind:
		"EXPLOSION": fname = "res://art/vfx/vfx_explosion_6x6.png"
		"FIRE_FLUID": fname = "res://art/vfx/vfx_fire_fluid_512.png"
		"SMOKE_VOL": fname = "res://art/vfx/vfx_smoke_vol_512.png"
		"BLAST_SMOKE": fname = "res://art/vfx/vfx_blast_smoke_6x6.png"
		"SHOCK_DUST": fname = "res://art/vfx/vfx_shock_dust_4x4.png"
		"WATER_NS": fname = "res://art/vfx/vfx_water_ns_512.png"
		"OIL_VISC": fname = "res://art/vfx/vfx_oil_viscous_512.png"
		"ACID_VITRIOL": fname = "res://art/vfx/vfx_acid_vitriol_512.png"
		"FIRE_LOOP": fname = "res://art/vfx/vfx_fire_loop_6x6.png"
		"SMOKE": fname = "res://art/vfx/vfx_smoke_plume_4x4.png"
		"SPLASH": fname = "res://art/vfx/vfx_splash_4x4.png"
		"ACID": fname = "res://art/vfx/vfx_acid_4x4.png"
		"IMPACT": fname = "res://art/vfx/vfx_impact_4x4.png"
	if kind == "EXPLOSION" and not FileAccess.file_exists(fname):
		fname = "res://art/vfx/vfx_explosion_4x4.png"
	var tex: Texture2D = null
	if fname != "":
		# Prefer Godot's VRAM-compressed BC7 .ctex resource first (4x lower shared-LPDDR bandwidth on Iris Xe!)
		if ResourceLoader.exists(fname):
			tex = ResourceLoader.load(fname) as Texture2D
		if tex == null:
			var gpath: String = ProjectSettings.globalize_path(fname)
			if FileAccess.file_exists(fname) or FileAccess.file_exists(gpath):
				var img: Image = Image.load_from_file(gpath)
				if img != null and not img.is_empty():
					if img.get_format() != Image.FORMAT_RGBA8:
						img.convert(Image.FORMAT_RGBA8)
					img.generate_mipmaps()
					tex = ImageTexture.create_from_image(img)
	_flipbook_tex_cache[kind] = tex
	return tex

func _spawn_flipbook_at_pos3(kind: String, pos3: Vector3, sz_3d: float, duration: float, tint: Color = Color.WHITE, hdr: float = 1.85, spin_rad: float = 0.0, rise_y: float = 0.0, delay: float = 0.0, render_prio: int = 6) -> void:
	if not active or vfx_root == null or _flipbook_shader == null:
		return
	var tex: Texture2D = _get_flipbook_tex(kind)
	if tex == null:
		return
	var is_6x6: bool = (kind in ["EXPLOSION", "FIRE_LOOP"]) and tex.get_width() >= 1000
	var grid_n: float = 6.0 if is_6x6 else 4.0
	var mi := MeshInstance3D.new()
	mi.mesh = _vfx_unit_quad if _vfx_unit_quad != null else QuadMesh.new()
	mi.position = pos3
	mi.scale = Vector3(sz_3d, sz_3d, 1.0)
	mi.visible = (delay <= 0.001)
	var fmat := ShaderMaterial.new()
	fmat.shader = _flipbook_shader
	fmat.render_priority = render_prio
	fmat.set_shader_parameter("flipbook_tex", tex)
	fmat.set_shader_parameter("grid_cols", grid_n)
	fmat.set_shader_parameter("grid_rows", grid_n)
	fmat.set_shader_parameter("progress", 0.0)
	fmat.set_shader_parameter("hdr_boost", hdr)
	fmat.set_shader_parameter("soft_depth", clampf(sz_3d * 0.10, 0.24, 0.72))
	fmat.set_shader_parameter("spin_rad", spin_rad)
	fmat.set_shader_parameter("fire_bloom_mode", 1.0 if kind in ["EXPLOSION", "FIRE_LOOP"] else 0.0)
	fmat.set_shader_parameter("water_splash_mode", 1.0 if kind == "SPLASH" else 0.0)
	fmat.set_shader_parameter("tint", tint)
	mi.material_override = fmat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(mi)

	var tw := mi.create_tween()
	if delay > 0.001:
		tw.tween_interval(delay)
		tw.tween_callback(func():
			if is_instance_valid(mi):
				mi.visible = true
		)
	tw.set_parallel(true)
	tw.tween_method(func(v: float):
		if is_instance_valid(mi) and mi.material_override == fmat:
			fmat.set_shader_parameter("progress", v)
	, 0.0, 1.0, duration)
	if absf(rise_y) > 0.01:
		tw.tween_property(mi, "position:y", pos3.y + rise_y, duration).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(mi.queue_free)

func spawn_flipbook_3d(kind: String, sim_wpos: Vector2, size_px: float = 112.0, duration: float = 0.56, tint: Color = Color.WHITE, hdr: float = 1.35) -> void:
	if not active or vfx_root == null or _flipbook_shader == null:
		return
	var sz_3d: float = clampf(size_px * SCALE_2D_TO_3D * 0.88, 1.3, 6.8)
	var pos3 := Vector3(sim_wpos.x * SCALE_2D_TO_3D, sample_height_3d(sim_wpos) + sz_3d * 0.40, sim_wpos.y * SCALE_2D_TO_3D)
	var eff_hdr: float = maxf(hdr, 2.15) if kind == "EXPLOSION" else hdr
	_spawn_flipbook_at_pos3(kind, pos3, sz_3d, duration, tint, eff_hdr, randf_range(-0.22, 0.22), 0.55 if kind == "EXPLOSION" else 0.15, 0.0, 6)
	if kind == "SPLASH":
		inject_water_impulse_3d(sim_wpos, 2.25, -0.46, 0.42, 0.58)
	if kind in ["EXPLOSION", "IMPACT"]:
		spawn_flash_light_3d(pos3 + Vector3(0.0, 0.6, 0.0), Color(1.0, 0.60, 0.18) if kind == "EXPLOSION" else tint, 7.5 if kind == "EXPLOSION" else 3.2, 0.34)

func spawn_flash_light_3d(pos3: Vector3, col: Color, energy: float = 4.0, dur: float = 0.28, light_range: float = 16.0) -> void:
	if not active:
		return
	_flash_lights.append({"pos": pos3, "col": col, "energy": energy, "ttl": dur, "max_ttl": dur, "range": light_range})

# ==============================================================================
# Foundry "WOW" Moments Visual Spectacle FX (0 Extra OmniLight3Ds!)
# ==============================================================================

func _push_foundry_fx_entry(entry: Dictionary) -> void:
	while _active_foundry_fx.size() >= 64:
		var old_fx: Dictionary = _active_foundry_fx.pop_front()
		var old_n: Variant = old_fx.get("node")
		if is_instance_valid(old_n):
			(old_n as Node).queue_free()
	_active_foundry_fx.append(entry)

func _update_foundry_fx_3d(delta: float) -> void:
	if _active_foundry_fx.is_empty():
		return
	for i in range(_active_foundry_fx.size() - 1, -1, -1):
		var fx: Dictionary = _active_foundry_fx[i]
		var nd: Variant = fx.get("node")
		fx["t"] = float(fx.get("t", 0.0)) + delta
		var t: float = float(fx["t"])
		var dur: float = maxf(0.05, float(fx.get("dur", 0.55)))
		if not is_instance_valid(nd) or t >= dur:
			if is_instance_valid(nd):
				(nd as Node).queue_free()
			_active_foundry_fx.remove_at(i)
			continue
		var u: float = clampf(t / dur, 0.0, 1.0)
		var n3 := nd as Node3D
		var kind: String = str(fx.get("kind", "FOAM"))
		var vel: Vector3 = fx.get("vel", Vector3.ZERO)
		if kind == "FOAM":
			vel.y -= 3.6 * delta
			fx["vel"] = vel
		n3.position += vel * delta
		var bsc: Vector3 = fx.get("base_sc", Vector3.ONE)
		var esc: Vector3 = fx.get("end_sc", Vector3.ONE)
		var ease_u: float = 1.0 - pow(1.0 - u, 2.0)
		var sc_cur: Vector3 = bsc.lerp(esc, ease_u)
		if kind == "PLUME":
			var flk_p: float = 0.90 + 0.14 * sin(_time * 18.0 + float(i) * 1.9)
			sc_cur.x *= flk_p
			sc_cur.z *= flk_p
			sc_cur.y *= (0.94 + 0.10 * cos(_time * 14.0 + float(i) * 2.3))
		elif kind == "GLINT":
			var gl_p: float = 0.90 + 0.16 * sin(_time * 26.0 + float(i) * 2.1)
			sc_cur.x *= gl_p
			sc_cur.z *= gl_p
		n3.scale = sc_cur
		var mat: Variant = fx.get("mat")
		if mat is StandardMaterial3D:
			var sm := mat as StandardMaterial3D
			var ba: float = float(fx.get("base_alpha", 0.85))
			var alpha_env: float = (sin(minf(u / 0.14, 1.0) * PI * 0.5) * pow(1.0 - u, 1.35)) if kind == "PLUME" else ((sin(minf(u / 0.12, 1.0) * PI * 0.5) * pow(1.0 - u, 1.15)) if kind == "GLINT" else (1.0 - u * u))
			var c_now: Color = sm.albedo_color
			c_now.a = clampf(ba * alpha_env, 0.0, 1.0)
			sm.albedo_color = c_now

func trigger_furnace_overstoke_fx_3d(world_2d_pos: Vector2) -> void:
	_overstoke_fx_timer = 6.5
	var orig_y3: float = sample_height_3d(world_2d_pos)
	var orig_3d := Vector3(world_2d_pos.x * SCALE_2D_TO_3D, orig_y3 + 1.6, world_2d_pos.y * SCALE_2D_TO_3D)
	spawn_flash_light_3d(orig_3d, Color(1.0, 0.72, 0.26), 9.5, 0.75, 18.0)
	if vfx_root == null:
		return

	var plume_pts: Array[Vector3] = []
	for fp_o in _foundry_furnace_positions:
		var fp_gp := Vector2i(int(floor(fp_o.x / TILE_3D)), int(floor(fp_o.z / TILE_3D)))
		if m == null or m.intro_pan_active or m.is_tile_known(fp_gp) or m.is_tile_known(fp_gp + Vector2i(0, 1)) or m.is_tile_known(fp_gp + Vector2i(0, 2)):
			plume_pts.append(fp_o)
	if plume_pts.is_empty():
		for bf_o in _level_data.get("blast_furnaces", []):
			var bfr_o: Variant = bf_o.get("root")
			if is_instance_valid(bfr_o):
				plume_pts.append((bfr_o as Node3D).position + Vector3(0.0, 1.4, 0.0))
	if plume_pts.is_empty():
		plume_pts.append(orig_3d)

	var outer_mesh := CylinderMesh.new()
	outer_mesh.top_radius = 0.24
	outer_mesh.bottom_radius = 1.08
	outer_mesh.height = 6.0
	outer_mesh.radial_segments = 12
	outer_mesh.rings = 1
	var core_mesh := CylinderMesh.new()
	core_mesh.top_radius = 0.12
	core_mesh.bottom_radius = 0.56
	core_mesh.height = 5.4
	core_mesh.radial_segments = 10
	core_mesh.rings = 1

	var first_f_flash: bool = false
	for fp_p in plume_pts:
		if not first_f_flash:
			spawn_flash_light_3d(fp_p + Vector3(0.0, 2.2, 0.4), Color(1.0, 0.62, 0.18), 10.5, 0.90, 20.0)
			first_f_flash = true
		var omat := StandardMaterial3D.new()
		omat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		omat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		omat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		omat.cull_mode = BaseMaterial3D.CULL_DISABLED
		omat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		omat.albedo_color = Color(2.35, 1.12, 0.26, 0.86)
		var omi := MeshInstance3D.new()
		omi.mesh = outer_mesh
		omi.position = fp_p + Vector3(0.0, 3.25, -0.25)
		omi.material_override = omat
		omi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vfx_root.add_child(omi)
		_push_foundry_fx_entry({
			"node": omi, "mat": omat, "vel": Vector3(0.0, 0.42, 0.0),
			"t": 0.0, "dur": 3.5, "kind": "PLUME",
			"base_sc": Vector3(0.55, 0.35, 0.55), "end_sc": Vector3(1.38, 1.25, 1.38), "base_alpha": 0.86,
		})

		var cmat := StandardMaterial3D.new()
		cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		cmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		cmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		cmat.albedo_color = Color(3.2, 2.35, 1.05, 0.92)
		var cmi := MeshInstance3D.new()
		cmi.mesh = core_mesh
		cmi.position = fp_p + Vector3(0.0, 2.95, -0.25)
		cmi.material_override = cmat
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vfx_root.add_child(cmi)
		_push_foundry_fx_entry({
			"node": cmi, "mat": cmat, "vel": Vector3(0.0, 0.55, 0.0),
			"t": 0.0, "dur": 3.5, "kind": "PLUME",
			"base_sc": Vector3(0.45, 0.30, 0.45), "end_sc": Vector3(1.18, 1.20, 1.18), "base_alpha": 0.92,
		})
		if active:
			spawn_explosion_sparks_3d(fp_p + Vector3(0.0, 2.4, 0.2), fp_p.y, 12, 1.35)

func trigger_thermal_shock_fx_3d(world_2d_pos: Vector2) -> void:
	_overstoke_fx_timer = maxf(_overstoke_fx_timer, 3.5)
	var base_y3: float = sample_height_3d(world_2d_pos)
	var center3 := Vector3(world_2d_pos.x * SCALE_2D_TO_3D, base_y3 + 0.26, world_2d_pos.y * SCALE_2D_TO_3D)
	spawn_flash_light_3d(center3 + Vector3(0.0, 1.8, 0.0), Color(0.72, 0.96, 1.0), 11.0, 0.85, 22.0)
	if vfx_root == null:
		return

	# 1. Colossal expanding white-cyan pressure-steam shockwave ring (expands to radius 10m over 1.4s!)
	var rmesh := TorusMesh.new()
	rmesh.inner_radius = 0.78
	rmesh.outer_radius = 1.0
	rmesh.rings = 24
	rmesh.ring_segments = 10
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	rmat.albedo_color = Color(1.45, 2.25, 2.60, 0.92)
	var rmi := MeshInstance3D.new()
	rmi.mesh = rmesh
	rmi.position = center3
	rmi.material_override = rmat
	rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(rmi)
	_push_foundry_fx_entry({
		"node": rmi, "mat": rmat, "vel": Vector3(0.0, 0.35, 0.0),
		"t": 0.0, "dur": 1.4, "kind": "SHOCK_RING",
		"base_sc": Vector3(0.8, 0.6, 0.8), "end_sc": Vector3(10.0, 1.8, 10.0), "base_alpha": 0.92,
	})

	# 2. Billowing 5x5 pressure-steam dome + 4 expanding outer vapor lobes (auto-freed over 1.4s, 0 lights!)
	var dmesh := SphereMesh.new()
	dmesh.radius = 1.0
	dmesh.height = 1.55
	dmesh.radial_segments = 16
	dmesh.rings = 10
	var dmat := StandardMaterial3D.new()
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	dmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	dmat.albedo_color = Color(0.86, 0.96, 1.0, 0.56)
	var dmi := MeshInstance3D.new()
	dmi.mesh = dmesh
	dmi.position = center3 + Vector3(0.0, 0.55, 0.0)
	dmi.material_override = dmat
	dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(dmi)
	_push_foundry_fx_entry({
		"node": dmi, "mat": dmat, "vel": Vector3(0.0, 0.95, 0.0),
		"t": 0.0, "dur": 1.4, "kind": "STEAM_DOME",
		"base_sc": Vector3(1.2, 0.8, 1.2), "end_sc": Vector3(6.2, 4.4, 6.2), "base_alpha": 0.56,
	})

	var lobe_dirs := [Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, -1.0)]
	for ld in lobe_dirs:
		var lmat := StandardMaterial3D.new()
		lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		lmat.albedo_color = Color(0.82, 0.94, 1.0, 0.48)
		var lmi := MeshInstance3D.new()
		lmi.mesh = dmesh
		lmi.position = center3 + Vector3(ld.x * 1.1, 0.45, ld.y * 1.1)
		lmi.material_override = lmat
		lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vfx_root.add_child(lmi)
		_push_foundry_fx_entry({
			"node": lmi, "mat": lmat, "vel": Vector3(ld.x * 2.2, 1.35, ld.y * 2.2),
			"t": 0.0, "dur": 1.4, "kind": "STEAM_DOME",
			"base_sc": Vector3(0.9, 0.7, 0.9), "end_sc": Vector3(3.6, 2.8, 3.6), "base_alpha": 0.48,
		})

func set_foundry_emergency_surge(on: bool) -> void:
	_foundry_emergency_surge = on
	if _mats.has("mote") and (_mats["mote"] is StandardMaterial3D):
		var chap_s: int = (int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1) if m != null else 1
		if chap_s >= 5:
			(_mats["mote"] as StandardMaterial3D).albedo_color = Color(2.45, 0.86, 0.22, 0.96) if on else Color(1.90, 0.74, 0.18, 0.90)

func spawn_flume_foam_burst_3d(world_2d_pos: Vector2, elev_y3: float = -99.0) -> void:
	if vfx_root == null:
		return
	var y3: float = elev_y3 if elev_y3 > -90.0 else sample_height_3d(world_2d_pos)
	var origin3 := Vector3(world_2d_pos.x * SCALE_2D_TO_3D, y3 + 0.18, world_2d_pos.y * SCALE_2D_TO_3D)
	var fmesh := SphereMesh.new()
	fmesh.radius = 0.18
	fmesh.height = 0.32
	fmesh.radial_segments = 8
	fmesh.rings = 6
	for k in range(5):
		var ang: float = float(k) * (TAU / 5.0) + randf() * 0.5
		var rad_spd: float = randf_range(0.85, 2.10)
		var fmat := StandardMaterial3D.new()
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		fmat.albedo_color = Color(0.84, 0.97, 1.0, 0.78)
		var fmi := MeshInstance3D.new()
		fmi.mesh = fmesh
		fmi.position = origin3 + Vector3(cos(ang) * 0.24, randf_range(0.0, 0.18), sin(ang) * 0.24)
		fmi.material_override = fmat
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vfx_root.add_child(fmi)
		_push_foundry_fx_entry({
			"node": fmi, "mat": fmat, "vel": Vector3(cos(ang) * rad_spd, randf_range(1.25, 2.25), sin(ang) * rad_spd),
			"t": 0.0, "dur": 0.55, "kind": "FOAM",
			"base_sc": Vector3(0.65, 0.65, 0.65), "end_sc": Vector3(1.85, 1.45, 1.85), "base_alpha": 0.78,
		})

func spawn_flume_catch_glint_3d(world_2d_pos: Vector2, elev_y3: float = -99.0) -> void:
	var y3: float = elev_y3 if elev_y3 >= -50.0 else sample_height_3d(world_2d_pos)
	var center3 := Vector3(world_2d_pos.x * SCALE_2D_TO_3D, y3 + 0.20, world_2d_pos.y * SCALE_2D_TO_3D)
	spawn_flash_light_3d(center3 + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.88, 0.42), 5.2, 0.42, 11.0)
	if vfx_root == null:
		return

	# 1. Outer radiant cyan catch ring
	var or_mesh := TorusMesh.new()
	or_mesh.inner_radius = 0.86
	or_mesh.outer_radius = 1.02
	or_mesh.rings = 20
	or_mesh.ring_segments = 8
	var or_mat := StandardMaterial3D.new()
	or_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	or_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	or_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	or_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	or_mat.albedo_color = Color(0.55, 2.15, 2.40, 0.94)
	var or_mi := MeshInstance3D.new()
	or_mi.mesh = or_mesh
	or_mi.position = center3
	or_mi.material_override = or_mat
	or_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(or_mi)
	_push_foundry_fx_entry({
		"node": or_mi, "mat": or_mat, "vel": Vector3(0.0, 0.22, 0.0),
		"t": 0.0, "dur": 0.60, "kind": "GLINT",
		"base_sc": Vector3(0.45, 0.8, 0.45), "end_sc": Vector3(2.35, 1.0, 2.35), "base_alpha": 0.94,
	})

	# 2. Inner concentric gold catch ring
	var ir_mesh := TorusMesh.new()
	ir_mesh.inner_radius = 0.48
	ir_mesh.outer_radius = 0.62
	ir_mesh.rings = 18
	ir_mesh.ring_segments = 8
	var ir_mat := StandardMaterial3D.new()
	ir_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ir_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ir_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ir_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	ir_mat.albedo_color = Color(2.60, 2.05, 0.58, 0.96)
	var ir_mi := MeshInstance3D.new()
	ir_mi.mesh = ir_mesh
	ir_mi.position = center3 + Vector3(0.0, 0.08, 0.0)
	ir_mi.material_override = ir_mat
	ir_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(ir_mi)
	_push_foundry_fx_entry({
		"node": ir_mi, "mat": ir_mat, "vel": Vector3(0.0, 0.30, 0.0),
		"t": 0.0, "dur": 0.60, "kind": "GLINT",
		"base_sc": Vector3(0.35, 0.9, 0.35), "end_sc": Vector3(1.65, 1.1, 1.65), "base_alpha": 0.96,
	})

	# 3. Vertical brass glint beam marking the Hidden Grotto ledge!
	var bm_mesh := CylinderMesh.new()
	bm_mesh.top_radius = 0.08
	bm_mesh.bottom_radius = 0.34
	bm_mesh.height = 4.6
	bm_mesh.radial_segments = 10
	bm_mesh.rings = 1
	var bm_mat := StandardMaterial3D.new()
	bm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	bm_mat.albedo_color = Color(2.50, 1.92, 0.64, 0.88)
	var bm_mi := MeshInstance3D.new()
	bm_mi.mesh = bm_mesh
	bm_mi.position = center3 + Vector3(0.0, 2.15, 0.0)
	bm_mi.material_override = bm_mat
	bm_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(bm_mi)
	_push_foundry_fx_entry({
		"node": bm_mi, "mat": bm_mat, "vel": Vector3(0.0, 0.45, 0.0),
		"t": 0.0, "dur": 0.60, "kind": "GLINT",
		"base_sc": Vector3(0.65, 0.40, 0.65), "end_sc": Vector3(1.40, 1.25, 1.40), "base_alpha": 0.88,
	})

func _ensure_brute_charge_lane(idx: int) -> Dictionary:
	while _brute_charge_lanes.size() <= idx:
		var lane_i: int = _brute_charge_lanes.size()
		var l_root := Node3D.new()
		l_root.name = "BruteChargeLane_%d" % lane_i
		l_root.visible = false
		vfx_root.add_child(l_root)

		var r_mat := StandardMaterial3D.new()
		r_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		r_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		r_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		r_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		r_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		r_mat.render_priority = 6
		r_mat.albedo_color = Color(1.45, 0.24, 0.08, 0.34)
		var rib := MeshInstance3D.new()
		var rq := QuadMesh.new()
		rq.size = Vector2(1.55, 1.0)
		rib.mesh = rq
		rib.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		rib.material_override = r_mat
		rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l_root.add_child(rib)

		var rail_mat := StandardMaterial3D.new()
		rail_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rail_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rail_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		rail_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		rail_mat.render_priority = 6
		rail_mat.albedo_color = Color(2.40, 0.52, 0.14, 0.86)
		var rail_bm := BoxMesh.new()
		rail_bm.size = Vector3(0.09, 0.04, 1.0)
		var rail_l := MeshInstance3D.new()
		rail_l.mesh = rail_bm
		rail_l.material_override = rail_mat
		rail_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l_root.add_child(rail_l)
		var rail_r := MeshInstance3D.new()
		rail_r.mesh = rail_bm
		rail_r.material_override = rail_mat
		rail_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l_root.add_child(rail_r)

		var chev_mat := StandardMaterial3D.new()
		chev_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		chev_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		chev_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		chev_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		chev_mat.render_priority = 6
		chev_mat.albedo_color = Color(2.60, 0.92, 0.20, 0.88)
		var cwing_bm := BoxMesh.new()
		cwing_bm.size = Vector3(0.74, 0.03, 0.14)
		var chevrons: Array = []
		for ci in range(3):
			var ch_n := Node3D.new()
			ch_n.name = "Chevron_%d" % ci
			var cw_r := MeshInstance3D.new()
			cw_r.mesh = cwing_bm
			cw_r.position = Vector3(0.28, 0.025, -0.14)
			cw_r.rotation_degrees = Vector3(0.0, 36.0, 0.0)
			cw_r.material_override = chev_mat
			cw_r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ch_n.add_child(cw_r)
			var cw_l := MeshInstance3D.new()
			cw_l.mesh = cwing_bm
			cw_l.position = Vector3(-0.28, 0.025, -0.14)
			cw_l.rotation_degrees = Vector3(0.0, -36.0, 0.0)
			cw_l.material_override = chev_mat
			cw_l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ch_n.add_child(cw_l)
			l_root.add_child(ch_n)
			chevrons.append(ch_n)

		_brute_charge_lanes.append({
			"root": l_root,
			"ribbon": rib,
			"rail_l": rail_l,
			"rail_r": rail_r,
			"chevrons": chevrons,
			"ribbon_mat": r_mat,
			"rail_mat": rail_mat,
			"chev_mat": chev_mat,
		})
	return _brute_charge_lanes[idx]

func _sync_brute_charge_telegraphs_3d(_delta: float) -> void:
	if not active or m == null or vfx_root == null:
		for ln_h in _brute_charge_lanes:
			var rn_h: Variant = ln_h.get("root")
			if is_instance_valid(rn_h):
				(rn_h as Node3D).visible = false
		return

	var used_lanes: int = 0
	for e in m.entities:
		if used_lanes >= BRUTE_CHARGE_POOL_CAP:
			break
		if str(e.get("kind", "")) != "MONSTER" or int(e.get("hp", 0)) <= 0:
			continue
		if str(e.get("windup_kind", "")) != "BRUTE_CHARGE":
			continue
		var wt: float = float(e.get("windup_timer", 0.0))
		if wt <= 0.0:
			continue
		if not (m.intro_pan_active or m.is_entity_in_fov(e)):
			continue

		var ew: Vector2 = e.get("wpos", m._grid_to_world(e.get("pos", Vector2i.ZERO)))
		var wdir: Vector2 = e.get("windup_dir", Vector2.RIGHT)
		if wdir.length_squared() < 0.0001:
			wdir = Vector2.RIGHT
		else:
			wdir = wdir.normalized()

		# Trace up to 8.5 * TILE_SIZE (408 px), clamping cleanly at first wall or closed door!
		var max_px: float = 8.5 * TILE_SIZE
		var clamped_px: float = max_px
		var step_px: float = 12.0
		var d_px: float = step_px
		while d_px <= max_px + 0.01:
			var pt_w: Vector2 = ew + wdir * d_px
			var tp := Vector2i(int(floor(pt_w.x / TILE_SIZE)), int(floor(pt_w.y / TILE_SIZE)))
			if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h or m.walls.has(tp):
				clamped_px = maxf(20.0, d_px - 6.0)
				break
			if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
				clamped_px = maxf(20.0, d_px - 6.0)
				break
			d_px += step_px

		var len_m: float = maxf(0.85, clamped_px * SCALE_2D_TO_3D)
		var lane: Dictionary = _ensure_brute_charge_lane(used_lanes)
		var l_root: Node3D = lane["root"] as Node3D
		if not is_instance_valid(l_root):
			continue
		l_root.visible = true
		l_root.position = Vector3(ew.x * SCALE_2D_TO_3D, sample_height_3d(ew) + 0.06, ew.y * SCALE_2D_TO_3D)
		l_root.rotation = Vector3(0.0, atan2(wdir.x, wdir.y), 0.0)

		var rib: MeshInstance3D = lane["ribbon"] as MeshInstance3D
		rib.position = Vector3(0.0, 0.0, len_m * 0.5)
		rib.scale = Vector3(1.0, len_m, 1.0)

		var rail_l: MeshInstance3D = lane["rail_l"] as MeshInstance3D
		var rail_r: MeshInstance3D = lane["rail_r"] as MeshInstance3D
		rail_l.position = Vector3(-0.775, 0.02, len_m * 0.5)
		rail_l.scale = Vector3(1.0, 1.0, len_m)
		rail_r.position = Vector3(0.775, 0.02, len_m * 0.5)
		rail_r.scale = Vector3(1.0, 1.0, len_m)

		var wtot: float = maxf(0.1, float(e.get("windup_total", 1.10)))
		var urgency: float = clampf(1.0 - (wt / wtot), 0.0, 1.0)
		var strobe: float = 0.82 + 0.28 * sin(_time * lerpf(10.0, 28.0, urgency))
		var r_mat: StandardMaterial3D = lane["ribbon_mat"] as StandardMaterial3D
		var rail_mat: StandardMaterial3D = lane["rail_mat"] as StandardMaterial3D
		var chev_mat: StandardMaterial3D = lane["chev_mat"] as StandardMaterial3D
		r_mat.albedo_color = Color(lerpf(1.25, 2.25, urgency), lerpf(0.24, 0.42, urgency), lerpf(0.08, 0.12, urgency), clampf(lerpf(0.24, 0.54, urgency) * strobe, 0.0, 1.0))
		rail_mat.albedo_color = Color(lerpf(1.85, 3.10, urgency), lerpf(0.42, 0.82, urgency), lerpf(0.10, 0.18, urgency), clampf(lerpf(0.62, 0.98, urgency) * strobe, 0.0, 1.0))
		chev_mat.albedo_color = Color(lerpf(2.10, 3.40, urgency), lerpf(0.68, 1.35, urgency), lerpf(0.14, 0.34, urgency), clampf(lerpf(0.70, 1.0, urgency) * strobe, 0.0, 1.0))

		var chev_spd: float = lerpf(1.15, 2.45, urgency)
		var chevs: Array = lane["chevrons"]
		for ci in range(chevs.size()):
			var cn: Node3D = chevs[ci] as Node3D
			var frac: float = fposmod(_time * chev_spd + float(ci) / 3.0, 1.0)
			cn.position = Vector3(0.0, 0.0, lerpf(0.45, maxf(0.60, len_m - 0.25), frac))
			var c_sc: float = 0.78 + 0.30 * sin(frac * PI)
			cn.scale = Vector3(c_sc, 1.0, c_sc)

		used_lanes += 1

	for hi in range(used_lanes, _brute_charge_lanes.size()):
		var rn_u: Variant = _brute_charge_lanes[hi].get("root")
		if is_instance_valid(rn_u):
			(rn_u as Node3D).visible = false

func spawn_shockwave_3d(grid_pos: Vector2i, radius_px: float = 140.0, col: Color = Color(1.0, 0.80, 0.44), implode: bool = false, dur: float = 0.36, dust_wave: bool = false) -> void:
	if not active or vfx_root == null:
		return
	var p3 := Builder.grid_to_3d_center(grid_pos, int(m.elevation.get(grid_pos, 1))) + Vector3(0.0, 0.16, 0.0)
	var max_d: float = clampf(radius_px * SCALE_2D_TO_3D * 1.46, 2.8, 11.4)
	var ring := MeshInstance3D.new()
	ring.mesh = _vfx_unit_quad if _vfx_unit_quad != null else QuadMesh.new()
	ring.position = p3
	ring.scale = Vector3(max_d, max_d, 1.0)
	ring.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not dust_wave:
		spawn_flash_light_3d(p3 + Vector3(0.0, 0.85, 0.0), col, 4.8, 0.28)
	if _shockwave_shader != null:
		var smat := ShaderMaterial.new()
		smat.shader = _shockwave_shader
		smat.render_priority = 6
		smat.set_shader_parameter("ring_color", Vector3(col.r, col.g, col.b))
		smat.set_shader_parameter("progress", 0.0)
		smat.set_shader_parameter("hdr_boost", 0.92 if dust_wave else 1.72)
		smat.set_shader_parameter("implode_mode", 1.0 if implode else 0.0)
		smat.set_shader_parameter("dust_wave_mode", 1.0 if dust_wave else 0.0)
		ring.material_override = smat
		vfx_root.add_child(ring)
		var tw := ring.create_tween()
		tw.tween_method(func(v: float):
			if is_instance_valid(ring) and ring.material_override == smat:
				smat.set_shader_parameter("progress", v)
		, 0.0, 1.0, dur)
		tw.tween_callback(ring.queue_free)
	else:
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		rmat.albedo_color = Color(col.r, col.g, col.b, 0.92)
		ring.material_override = rmat
		vfx_root.add_child(ring)
		var tw2 := ring.create_tween()
		tw2.tween_property(ring, "scale", Vector3(1.2 * max_d, 1.2 * max_d, 1.0), 0.34).from(Vector3(0.2 * max_d, 0.2 * max_d, 1.0))
		tw2.tween_callback(ring.queue_free)

func spawn_scorch_3d(grid_pos: Vector2i, radius_scale: float = 1.0, initial_heat: float = 0.85) -> void:
	if not active or vfx_root == null or _scorch_decal_shader == null or _scorch_quad_mesh == null or m == null:
		return
	# Cap persistent 3D scorch craters at 36 with clean FIFO recycling (locked 60 FPS, zero memory creep!)
	if _active_scorch_decals.size() >= 36:
		var old_d: Dictionary = _active_scorch_decals.pop_front()
		var old_n: Variant = old_d.get("node")
		if is_instance_valid(old_n):
			(old_n as Node).queue_free()
	var elev_y: float = Builder.elev_to_y(int(m.elevation.get(grid_pos, 1)))
	var p3 := Vector3((float(grid_pos.x) + 0.5) * TILE_3D + randf_range(-0.18, 0.18), elev_y + 0.036, (float(grid_pos.y) + 0.5) * TILE_3D + randf_range(-0.18, 0.18))
	var mi := MeshInstance3D.new()
	mi.mesh = _scorch_quad_mesh
	var sc_sz: float = clampf(2.45 * radius_scale * randf_range(0.88, 1.18), 1.6, 6.4)
	mi.scale = Vector3(sc_sz, sc_sz, 1.0)
	mi.position = p3
	mi.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var smat := ShaderMaterial.new()
	smat.shader = _scorch_decal_shader
	smat.render_priority = 1
	smat.set_shader_parameter("heat", clampf(initial_heat, 0.0, 1.0))
	smat.set_shader_parameter("opacity", randf_range(0.72, 0.84))
	smat.set_shader_parameter("seed_val", randf_range(0.5, 95.0))
	mi.material_override = smat
	vfx_root.add_child(mi)
	_active_scorch_decals.append({"node": mi, "mat": smat, "heat": clampf(initial_heat, 0.0, 1.0), "t": 0.0})

func _spawn_explosion_core_sphere(pos3: Vector3, max_radius: float, core_col: Color, rim_col: Color, dur: float = 0.22, delay: float = 0.0) -> void:
	if not active or vfx_root == null or _explosion_core_shader == null or _explosion_core_mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _explosion_core_mesh
	mi.position = pos3
	mi.scale = Vector3(0.18, 0.18, 0.18)
	mi.visible = (delay <= 0.001)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cmat := ShaderMaterial.new()
	cmat.shader = _explosion_core_shader
	cmat.render_priority = 7
	cmat.set_shader_parameter("progress", 0.0)
	cmat.set_shader_parameter("core_color", core_col)
	cmat.set_shader_parameter("rim_color", rim_col)
	cmat.set_shader_parameter("hdr_energy", 3.6)
	mi.material_override = cmat
	vfx_root.add_child(mi)
	var tw := mi.create_tween()
	if delay > 0.001:
		tw.tween_interval(delay)
		tw.tween_callback(func():
			if is_instance_valid(mi):
				mi.visible = true
		)
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(max_radius, max_radius * 0.92, max_radius), dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tw.tween_method(func(v: float):
		if is_instance_valid(mi) and mi.material_override == cmat:
			cmat.set_shader_parameter("progress", v)
	, 0.0, 1.0, dur)
	tw.chain().tween_callback(mi.queue_free)

func _spawn_refraction_wave_3d(pos3: Vector3, max_d: float, dur: float = 0.36, delay: float = 0.0) -> void:
	if not active or vfx_root == null or _heat_haze_shader == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _vfx_unit_quad if _vfx_unit_quad != null else QuadMesh.new()
	mi.position = pos3 + Vector3(0.0, 0.24, 0.0)
	mi.scale = Vector3(max_d, max_d, 1.0)
	mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	mi.visible = (delay <= 0.001)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 2
	var hmat := ShaderMaterial.new()
	hmat.shader = _heat_haze_shader
	hmat.render_priority = 4
	hmat.set_shader_parameter("strength", 0.022)
	hmat.set_shader_parameter("fade_alpha", 0.92)
	hmat.set_shader_parameter("radial_ring_mode", 1.0)
	hmat.set_shader_parameter("progress", 0.0)
	mi.material_override = hmat
	vfx_root.add_child(mi)
	var tw := mi.create_tween()
	if delay > 0.001:
		tw.tween_interval(delay)
		tw.tween_callback(func():
			if is_instance_valid(mi):
				mi.visible = true
		)
	tw.tween_method(func(v: float):
		if is_instance_valid(mi) and mi.material_override == hmat:
			hmat.set_shader_parameter("progress", v)
	, 0.0, 1.0, dur)
	tw.tween_callback(mi.queue_free)

func _spawn_pyroclastic_lobe_3d(pos3: Vector3, start_r: float, end_r: float, dur: float, delay: float = 0.0, rise_y: float = 1.1, drift_xz: Vector2 = Vector2.ZERO, plasma_tint: Color = Color(1.0, 0.96, 0.88), smoke_tint: Color = Color(0.08, 0.072, 0.084), hdr_e: float = 3.5) -> void:
	if not active or vfx_root == null or _fireball_shader == null or _fireball_mesh == null:
		return
	var fluid_tex: Texture2D = _get_flipbook_tex("FIRE_FLUID")
	var mi := MeshInstance3D.new()
	mi.mesh = _fireball_mesh
	mi.position = pos3
	mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	mi.scale = Vector3(start_r, start_r, start_r)
	mi.visible = (delay <= 0.001)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fmat := ShaderMaterial.new()
	fmat.shader = _fireball_shader
	fmat.render_priority = 6
	if fluid_tex != null:
		fmat.set_shader_parameter("fluid_tex", fluid_tex)
	fmat.set_shader_parameter("progress", 0.0)
	fmat.set_shader_parameter("seed_val", randf_range(0.5, 95.0))
	fmat.set_shader_parameter("hdr_energy", hdr_e)
	fmat.set_shader_parameter("disp_strength", randf_range(0.28, 0.42))
	fmat.set_shader_parameter("soft_depth", clampf(end_r * 0.32, 0.28, 0.65))
	fmat.set_shader_parameter("plasma_tint", plasma_tint)
	fmat.set_shader_parameter("smoke_tint", smoke_tint)
	mi.material_override = fmat
	vfx_root.add_child(mi)

	var end_pos := pos3 + Vector3(drift_xz.x, rise_y, drift_xz.y)
	var tw := mi.create_tween()
	if delay > 0.001:
		tw.tween_interval(delay)
		tw.tween_callback(func():
			if is_instance_valid(mi):
				mi.visible = true
		)
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(end_r, end_r * 0.94, end_r), dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_EXPO)
	tw.tween_property(mi, "position", end_pos, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(mi, "rotation:y", mi.rotation.y + randf_range(-1.1, 1.1), dur)
	tw.tween_method(func(v: float):
		if is_instance_valid(mi) and mi.material_override == fmat:
			fmat.set_shader_parameter("progress", v)
	, 0.0, 1.0, dur)
	tw.chain().tween_callback(mi.queue_free)

func _spawn_blast_smoke_aftermath_3d(base_p3: Vector3, burst_p3: Vector3, r_mult: float, det_delay: float, is_oil_cask: bool, is_gas: bool) -> void:
	if not active or vfx_root == null or _blast_smoke_shader == null:
		return
	var fluid_tex: Texture2D = _get_flipbook_tex("FIRE_FLUID")
	var blast_sheet: Texture2D = _get_flipbook_tex("BLAST_SMOKE")
	var dust_sheet: Texture2D = _get_flipbook_tex("SHOCK_DUST")

	# Physically-calibrated cathedral relighting palettes for 3-channel raytraced Mantaflow sheets!
	var dark_c := Color(0.018, 0.019, 0.024) if is_oil_cask else (Color(0.026, 0.030, 0.042) if is_gas else Color(0.022, 0.023, 0.030))
	var lit_c := Color(0.320, 0.326, 0.365) if is_oil_cask else (Color(0.350, 0.380, 0.440) if is_gas else Color(0.340, 0.344, 0.375))
	var dust_dark := Color(0.045, 0.042, 0.042)
	var dust_lit := Color(0.410, 0.375, 0.335) # Warm kicked-up cathedral limestone floor dust!
	var hearth_c := Color(1.75, 0.62, 0.11) if not is_gas else Color(0.82, 0.56, 0.24)
	var draft_xz := Vector2(randf_range(0.28, 0.62), randf_range(-0.22, 0.16))
	var sc_clamped: float = clampf(r_mult * 0.86, 0.90, 1.52)

	# STRATUM 1: Real 3D Mantaflow Radial Ground Shock-Dust Torus (4x4 relightable sheet @ exact 39.5-deg angle!)
	var uq_smoke: QuadMesh = _vfx_unit_quad if _vfx_unit_quad != null else QuadMesh.new()
	if dust_sheet != null:
		var d_mi := MeshInstance3D.new()
		var d_sz: float = 5.8 * sc_clamped
		d_mi.mesh = uq_smoke
		d_mi.position = base_p3 + Vector3(0.0, 0.68, 0.0)
		d_mi.scale = Vector3(0.74 * d_sz, 0.74 * d_sz, 1.0)
		d_mi.visible = false
		d_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dmat := ShaderMaterial.new()
		dmat.shader = _blast_smoke_shader
		dmat.render_priority = 4
		dmat.set_shader_parameter("smoke_sheet", dust_sheet)
		if fluid_tex != null:
			dmat.set_shader_parameter("fluid_tex", fluid_tex)
		dmat.set_shader_parameter("grid_n", 4.0)
		dmat.set_shader_parameter("progress", 0.0)
		dmat.set_shader_parameter("max_opacity", 0.78 if is_oil_cask else 0.68)
		dmat.set_shader_parameter("soft_depth", 0.52)
		dmat.set_shader_parameter("smoke_mode", 1.0)
		dmat.set_shader_parameter("flip_x", 1.0 if randf() > 0.5 else 0.0)
		dmat.set_shader_parameter("ember_heat", 0.92)
		dmat.set_shader_parameter("smoke_dark", dust_dark)
		dmat.set_shader_parameter("smoke_lit", dust_lit)
		dmat.set_shader_parameter("ember_col", hearth_c)
		d_mi.material_override = dmat
		vfx_root.add_child(d_mi)
		var d_dur: float = 1.55
		var dtw := d_mi.create_tween()
		dtw.tween_interval(det_delay + 0.06)
		dtw.tween_callback(func():
			if is_instance_valid(d_mi):
				d_mi.visible = true
		)
		dtw.set_parallel(true)
		dtw.tween_property(d_mi, "scale", Vector3(1.26 * d_sz, 1.26 * d_sz, 1.0), d_dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		dtw.tween_property(d_mi, "position", d_mi.position + Vector3(draft_xz.x * 0.35, 0.25, draft_xz.y * 0.35), d_dur).set_ease(Tween.EASE_OUT)
		dtw.tween_method(func(v: float):
			if is_instance_valid(d_mi) and d_mi.material_override == dmat:
				dmat.set_shader_parameter("progress", v)
		, 0.0, 1.0, d_dur)
		dtw.chain().tween_callback(d_mi.queue_free)

	# STRATUM 2: 2 Layered Real 3D Mantaflow Rising Volumetric Smoke Plumes (6x6 = 36 smooth frame-blended frames!)
	if blast_sheet != null:
		var primary_flip: float = 1.0 if randf() > 0.5 else 0.0
		var plume_specs: Array = [
			# [offset_xz, y_off, size_mult, op_mult, dur, delay, flip, ember_h, tint_shift]
			[Vector2(0.0, 0.0), 1.48, 5.15, 0.94, 2.75, 0.06, primary_flip, 1.15, 0.0],
			[Vector2(randf_range(-0.55, 0.55), randf_range(-0.42, 0.42)), 1.22, 3.85, 0.72, 2.25, 0.14, 1.0 - primary_flip, 0.85, 0.25],
		]
		for pi in range(plume_specs.size()):
			var ps: Array = plume_specs[pi]
			var off2: Vector2 = ps[0]
			var y_off: float = float(ps[1]) * sc_clamped
			var sz_p: float = float(ps[2]) * sc_clamped
			var op_p: float = float(ps[3]) * (1.0 if is_oil_cask else 0.86)
			var dur_p: float = float(ps[4])
			var del_p: float = det_delay + float(ps[5])
			var flp_p: float = float(ps[6])
			var eh_p: float = float(ps[7])
			var tsh: float = float(ps[8])

			var s_mi := MeshInstance3D.new()
			s_mi.mesh = uq_smoke
			var p0 := base_p3 + Vector3(off2.x * sc_clamped, y_off, off2.y * sc_clamped)
			s_mi.position = p0
			s_mi.scale = Vector3(0.76 * sz_p, 0.76 * sz_p, 1.0)
			s_mi.visible = false
			s_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var smat := ShaderMaterial.new()
			smat.shader = _blast_smoke_shader
			smat.render_priority = 5 if pi == 0 else 4
			smat.set_shader_parameter("smoke_sheet", blast_sheet)
			if fluid_tex != null:
				smat.set_shader_parameter("fluid_tex", fluid_tex)
			smat.set_shader_parameter("grid_n", 6.0)
			smat.set_shader_parameter("progress", 0.0)
			smat.set_shader_parameter("max_opacity", op_p)
			smat.set_shader_parameter("soft_depth", 0.72)
			smat.set_shader_parameter("smoke_mode", 0.0)
			smat.set_shader_parameter("flip_x", flp_p)
			smat.set_shader_parameter("ember_heat", eh_p)
			smat.set_shader_parameter("smoke_dark", dark_c.lerp(dust_dark, tsh))
			smat.set_shader_parameter("smoke_lit", lit_c.lerp(dust_lit, tsh))
			smat.set_shader_parameter("ember_col", hearth_c)
			s_mi.material_override = smat
			vfx_root.add_child(s_mi)

			var p1 := p0 + Vector3(draft_xz.x * (0.85 if pi == 0 else 1.15), 0.58 * sc_clamped, draft_xz.y * (0.85 if pi == 0 else 1.15))
			var stw := s_mi.create_tween()
			stw.tween_interval(del_p)
			stw.tween_callback(func():
				if is_instance_valid(s_mi):
					s_mi.visible = true
			)
			stw.set_parallel(true)
			stw.tween_property(s_mi, "position", p1, dur_p).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			stw.tween_property(s_mi, "scale", Vector3(1.18 * sz_p, 1.18 * sz_p, 1.0), dur_p).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			stw.tween_method(func(v: float):
				if is_instance_valid(s_mi) and s_mi.material_override == smat:
					smat.set_shader_parameter("progress", v)
			, 0.0, 1.0, dur_p)
			stw.chain().tween_callback(s_mi.queue_free)

	# STRATUM 3: 2 silky lingering smoldering smoke wisps curling lazily off the scorched flagstones for ~3.4s!
	for wi in range(2):
		var wang: float = (TAU * float(wi) / 2.0) + randf_range(-0.6, 0.6)
		var wr: float = randf_range(0.10, 0.48) * r_mult
		var w_mi := MeshInstance3D.new()
		var w_w: float = randf_range(0.85, 1.18) * sc_clamped
		var w_h: float = randf_range(1.90, 2.50) * sc_clamped
		w_mi.mesh = uq_smoke
		w_mi.scale = Vector3(w_w, w_h, 1.0)
		w_mi.position = base_p3 + Vector3(cos(wang) * wr, w_h * 0.44 + 0.05, sin(wang) * wr)
		w_mi.visible = false
		w_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var wmat := ShaderMaterial.new()
		wmat.shader = _blast_smoke_shader
		wmat.render_priority = 4
		if blast_sheet != null:
			wmat.set_shader_parameter("smoke_sheet", blast_sheet)
		if fluid_tex != null:
			wmat.set_shader_parameter("fluid_tex", fluid_tex)
		wmat.set_shader_parameter("progress", 0.0)
		wmat.set_shader_parameter("seed_val", randf_range(0.5, 95.0))
		wmat.set_shader_parameter("max_opacity", randf_range(0.32, 0.44))
		wmat.set_shader_parameter("soft_depth", 0.45)
		wmat.set_shader_parameter("smoke_mode", 2.0)
		wmat.set_shader_parameter("smoke_dark", Color(0.060, 0.064, 0.074))
		wmat.set_shader_parameter("smoke_lit", Color(0.32, 0.33, 0.36))
		w_mi.material_override = wmat
		vfx_root.add_child(w_mi)
		var w_dur: float = randf_range(2.85, 3.65)
		var wtw := w_mi.create_tween()
		wtw.tween_interval(det_delay + 0.42 + float(wi) * 0.16)
		wtw.tween_callback(func():
			if is_instance_valid(w_mi):
				w_mi.visible = true
		)
		wtw.tween_method(func(v: float):
			if is_instance_valid(w_mi) and w_mi.material_override == wmat:
				wmat.set_shader_parameter("progress", v)
		, 0.0, 1.0, w_dur)
		wtw.tween_callback(w_mi.queue_free)

	# STRATUM 4: Pooled GPU MultiMesh blackbody-cooling cinders & smoldering ash flakes (0 MeshInstance3D / 0 ShaderMaterial allocs!)
	if _vfx_embers_mmi != null:
		var c_cnt: int = clampi(int(round(18.0 * r_mult)), 14, 24)
		for ci in range(c_cnt):
			if _active_fire_embers.size() >= VFX_EMBERS_CAP:
				_active_fire_embers.pop_front()
			var ca: float = randf() * TAU
			var cr: float = randf_range(0.12, 1.55) * r_mult
			var is_ash_only: bool = (ci % 3 == 0)
			var bsc: float = randf_range(0.95, 1.55) if is_ash_only else randf_range(0.55, 1.05)
			_active_fire_embers.append({
				"pos": base_p3 + Vector3(cos(ca) * cr, randf_range(0.18, 1.05), sin(ca) * cr),
				"vel": Vector3(cos(ca) * randf_range(0.25, 1.15) + draft_xz.x * 0.35, randf_range(0.45, 1.35), sin(ca) * randf_range(0.25, 1.15) + draft_xz.y * 0.35),
				"t": 0.0,
				"dur": randf_range(1.65, 2.85),
				"phase": randf() * TAU,
				"base_sc": bsc,
				"kind": 2 if is_ash_only else 1,
				"drag": 1.35,
			})

func spawn_explosion_3d(center_grid: Vector2i, radius_tiles: int = 1, style: String = "OIL_CASK") -> void:
	# AAA 5-Layer Choreographed 3D Volumetric Pyroclastic Explosion + Atmospheric Aftermath Pipeline!
	# Styles: "OIL_CASK", "FIRE_BLAST", "THERMOBARIC_GAS", "NAPALM_AIRBURST"
	if not active or vfx_root == null or m == null:
		return
	var elev_y: float = Builder.elev_to_y(int(m.elevation.get(center_grid, 1)))
	var base_p3 := Vector3((float(center_grid.x) + 0.5) * TILE_3D, elev_y, (float(center_grid.y) + 0.5) * TILE_3D)
	var r_mult: float = clampf(0.88 + float(radius_tiles) * 0.42, 1.05, 2.35)
	var is_gas: bool = (style == "THERMOBARIC_GAS")
	var is_napalm: bool = (style == "NAPALM_AIRBURST")
	var det_delay: float = 0.09 if is_gas else 0.0
	var burst_y: float = 1.95 if is_napalm else 0.56
	var burst_p3 := base_p3 + Vector3(0.0, burst_y, 0.0)

	# Camera shock punch away from blast epicenter
	var to_hero := Vector2(base_p3.x - _cam_focus_3d.x, base_p3.z - _cam_focus_3d.z)
	add_camera_punch_3d(-to_hero if to_hero.length_squared() > 0.01 else Vector2(0.0, 1.0), 0.34 if radius_tiles <= 1 else 0.52)

	# STYLE BEAT 0 (Thermobaric Gas): Iconic Inward Cyan-Amber Vacuum Implosion Snap!
	if is_gas:
		spawn_shockwave_3d(center_grid, 178.0 * r_mult, Color(0.28, 0.82, 1.0), true, 0.16)
		_spawn_explosion_core_sphere(base_p3 + Vector3(0.0, 0.88, 0.0), 0.95 * r_mult, Color(0.76, 0.96, 1.0), Color(0.18, 0.68, 1.0), 0.12, 0.0)
		spawn_flash_light_3d(base_p3 + Vector3(0.0, 1.2, 0.0), Color(0.38, 0.84, 1.0), 13.0, 0.15, 19.0)

	# LAYER 1: Razor-Fast Solar-Gold Ignition Flash Core (snaps violently on frames 1-3 without flat whiteout!)
	var core_c := Color(0.92, 0.96, 1.0) if is_gas else Color(1.0, 0.86, 0.54)
	var rim_c := Color(1.0, 0.44, 0.06) if is_gas else Color(1.0, 0.22, 0.015)
	_spawn_explosion_core_sphere(burst_p3, 0.82 * r_mult, core_c, rim_c, 0.10, det_delay)
	spawn_flash_light_3d(burst_p3 + Vector3(0.0, 0.70, 0.0), Color(1.0, 0.50, 0.12), 14.5 * r_mult, 0.38, 20.0)

	# LAYER 2: Fast-Eroding 3D Pyroclastic Plasma Eruption (0.00..0.44s -> tears apart cleanly into wispy smoke!)
	var p_tint := Color(1.0, 0.92, 0.82) if is_gas else (Color(1.0, 0.82, 0.60) if is_napalm else Color(1.0, 0.88, 0.72))
	var s_tint := Color(0.034, 0.038, 0.052) if is_gas else Color(0.028, 0.030, 0.040)
	var main_dur: float = 0.38 if radius_tiles <= 1 else 0.45
	_spawn_pyroclastic_lobe_3d(burst_p3 + Vector3(0.0, 0.04, 0.0), 0.24 * r_mult, 1.12 * r_mult, main_dur, det_delay, 0.48 * r_mult, Vector2.ZERO, p_tint, s_tint, 1.56)
	var lobe_cnt: int = 4 if radius_tiles <= 1 else 5
	for li in range(lobe_cnt):
		var ang_l: float = (TAU * float(li) / float(lobe_cnt)) + randf_range(-0.30, 0.30)
		var dist0: float = randf_range(0.24, 0.44) * r_mult
		var drift_d: float = randf_range(0.55, 0.98) * r_mult
		var l_pos := burst_p3 + Vector3(cos(ang_l) * dist0, randf_range(-0.14, 0.18), sin(ang_l) * dist0)
		var end_rad: float = randf_range(0.62, 0.90) * r_mult
		_spawn_pyroclastic_lobe_3d(
			l_pos,
			0.18 * r_mult,
			end_rad,
			main_dur * randf_range(0.84, 1.06),
			det_delay + 0.012 + float(li) * 0.016,
			randf_range(0.22, 0.52) * r_mult,
			Vector2(cos(ang_l) * drift_d, sin(ang_l) * drift_d),
			p_tint,
			s_tint,
			randf_range(1.42, 1.72)
		)
	_spawn_pyroclastic_lobe_3d(burst_p3 + Vector3(0.0, 0.24 * r_mult, 0.0), 0.20 * r_mult, 0.84 * r_mult, main_dur * 1.10, det_delay + 0.035, 0.78 * r_mult, Vector2(randf_range(-0.18, 0.18), randf_range(-0.18, 0.18)), p_tint, s_tint, 1.48)

	# Whipping curl-advected fiery blast tongues leaping OUT of the detonation silhouette (reuses shared unit quad)!
	if _mats.has("fire"):
		var uq_fire: QuadMesh = _vfx_unit_quad if _vfx_unit_quad != null else QuadMesh.new()
		var fw_t: float = 1.45 * r_mult
		var fh_t: float = 1.95 * r_mult
		for fi_b in range(3):
			var fang: float = (TAU * float(fi_b) / 3.0) + randf_range(-0.4, 0.4)
			var f_mi := MeshInstance3D.new()
			f_mi.mesh = uq_fire
			f_mi.position = burst_p3 + Vector3(cos(fang) * 0.35 * r_mult, 0.25, sin(fang) * 0.35 * r_mult)
			f_mi.material_override = _mats["fire"]
			f_mi.scale = Vector3(0.35 * fw_t, 0.35 * fh_t, 1.0)
			f_mi.visible = (det_delay <= 0.001)
			f_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vfx_root.add_child(f_mi)
			var ftw := f_mi.create_tween()
			if det_delay > 0.001:
				ftw.tween_interval(det_delay)
				ftw.tween_callback(func():
					if is_instance_valid(f_mi):
						f_mi.visible = true
				)
			ftw.set_parallel(true)
			ftw.tween_property(f_mi, "scale", Vector3(1.22 * fw_t, 1.32 * fh_t, 1.0), 0.14).set_ease(Tween.EASE_OUT)
			ftw.tween_property(f_mi, "position", f_mi.position + Vector3(cos(fang) * 0.68 * r_mult, 0.85 * r_mult, sin(fang) * 0.68 * r_mult), 0.32).set_ease(Tween.EASE_OUT)
			ftw.chain().tween_property(f_mi, "scale", Vector3(0.04 * fw_t, 0.08 * fh_t, 1.0), 0.18).set_ease(Tween.EASE_IN)
			ftw.tween_callback(f_mi.queue_free)

	# LAYER 3: Realistic Atmospheric Compressed-Air & Limestone Dust Shock Front + Screen-Space Thermal Refraction + Navier-Stokes Blast Surge!
	var use_dust_sw: bool = not is_gas
	spawn_shockwave_3d(center_grid, 148.0 * r_mult, Color(0.95, 0.62, 0.34) if use_dust_sw else Color(1.0, 0.62, 0.16), false, 0.28 if use_dust_sw else 0.32, use_dust_sw)
	_spawn_refraction_wave_3d(base_p3, 6.4 * r_mult, 0.36, det_delay)
	inject_water_impulse_3d(m._grid_to_world(center_grid), 4.4 * r_mult, -0.82, 0.78, 0.90)
	var hero_gp_e: Vector2i = m.player_ent.get("pos", Vector2i(-99, -99))
	if hero_gp_e.distance_to(center_grid) <= 5.5:
		_hero_soot_level = maxf(_hero_soot_level, 0.72)
		_hero_floor_soot = minf(0.68, _hero_floor_soot + 0.18)
		_hero_floor_grime = minf(0.60, _hero_floor_grime + 0.14)
		var push_e := Vector3(float(hero_gp_e.x - center_grid.x), 0.0, float(hero_gp_e.y - center_grid.y))
		if push_e.length_squared() > 0.01:
			_hero_wind_world = push_e.normalized() * 2.2
		if m.ui != null:
			m.ui.trigger_portrait_expression("FLINCH", 0.95, 0.0)
			if m.ui.has_method("trigger_portrait_hair_gust"):
				m.ui.trigger_portrait_hair_gust(1.55, signf(push_e.x) if absf(push_e.x) > 0.05 else 0.7)
			if m.ui.has_method("glance_portrait_toward"):
				m.ui.glance_portrait_toward(clampf(-push_e.x, -1.0, 1.0), 0.0, 0.45)

	# LAYER 4: High-Velocity Razor Incandescent Sparks + Real Physical Tumbling Charred Debris Chunks!
	spawn_explosion_sparks_3d(burst_p3, elev_y + 0.08, int(round(32.0 * r_mult)), 1.05 if not is_gas else 1.28)
	spawn_debris_3d(center_grid, "CHARRED_WOOD" if style == "OIL_CASK" else "CHARRED_STONE", 9 if radius_tiles <= 1 else 13)

	# LAYER 5: 3-Stratum World-Lit Volumetric Smoke Column, Rolling Limestone Shock-Dust, Smoldering Floor Wisps, Cooling Ash & Blast-Streaked Soot!
	_spawn_blast_smoke_aftermath_3d(base_p3, burst_p3, r_mult, det_delay, style == "OIL_CASK", is_gas)
	spawn_scorch_3d(center_grid, 1.32 * r_mult, 0.88)

	# STYLE BONUS (Vesper Napalm Airburst): Rain 10 arcing blazing napalm globules across the 5x5 footprint!
	if is_napalm:
		for ni in range(10):
			var ang_n: float = (TAU * float(ni) / 10.0) + randf_range(-0.24, 0.24)
			var spd_n: float = randf_range(3.2, 6.8)
			var g_mi := MeshInstance3D.new()
			g_mi.mesh = _ember_quad_mesh
			g_mi.position = burst_p3 + Vector3(randf_range(-0.35, 0.35), randf_range(-0.2, 0.35), randf_range(-0.35, 0.35))
			g_mi.scale = Vector3(3.2, 3.6, 3.2)
			g_mi.material_override = _mats.get("ember_spark")
			g_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vfx_root.add_child(g_mi)
			_active_napalm_globs.append({
				"node": g_mi,
				"vel": Vector3(cos(ang_n) * spd_n, randf_range(0.8, 2.8), sin(ang_n) * spd_n),
				"floor_y": elev_y + 0.08,
				"t": 0.0,
				"dur": randf_range(0.42, 0.72),
			})

func spawn_fire_engulf_3d(grid_pos: Vector2i, intensity: int = 1) -> void:
	if not active or vfx_root == null or m == null:
		return
	var elev_y: float = Builder.elev_to_y(int(m.elevation.get(grid_pos, 1)))
	var p3 := Vector3((float(grid_pos.x) + 0.5) * TILE_3D, elev_y + 0.95, (float(grid_pos.y) + 0.5) * TILE_3D)
	var inten: int = clampi(intensity, 1, 3)
	_spawn_flipbook_at_pos3("EXPLOSION", p3, 1.85 + float(inten) * 0.45, 0.52, Color(1.0, 0.94, 0.84, 0.95), 2.35, randf_range(-0.25, 0.25), 0.65, 0.0, 6)
	spawn_explosion_sparks_3d(p3, elev_y + 0.08, 8 + inten * 5, 0.78)
	spawn_flash_light_3d(p3 + Vector3(0.0, 0.4, 0.0), Color(1.0, 0.58, 0.16), 5.2 + float(inten) * 1.4, 0.26, 12.0)

func pulse_flames_wind_3d(wind_dir: Vector2i) -> void:
	# Push a real directional Gale wave surge across nearby water pools in the live Navier-Stokes solver!
	if m != null:
		var hero_w: Vector2 = m.player_ent.get("wpos", Vector2.ZERO)
		var wd := Vector2(float(wind_dir.x), float(wind_dir.y))
		if wd.length_squared() > 0.001:
			wd = wd.normalized()
			inject_water_impulse_3d(hero_w + wd * TILE_SIZE * 2.2, 4.8, -0.34, 0.24, 0.45, wd * 0.72)
			_hero_wind_world = Vector3(wd.x, 0.0, wd.y) * 2.4
	var lean_val: float = clampf(float(wind_dir.x) * 1.15 + (0.45 if wind_dir.x == 0 else 0.0), -1.25, 1.25)
	var fmats: Array[ShaderMaterial] = []
	for fk in ["fire", "fire_oil", "fire_brazier", "fire_sconce", "fire_smoke"]:
		var sm: ShaderMaterial = _mats.get(fk) as ShaderMaterial
		if sm != null:
			fmats.append(sm)
	if fmats.is_empty():
		return
	var tw := create_tween()
	tw.tween_method(func(v: float):
		for sm in fmats:
			if is_instance_valid(sm):
				sm.set_shader_parameter("wind_lean", v)
	, 0.0, lean_val, 0.10).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float):
		for sm in fmats:
			if is_instance_valid(sm):
				sm.set_shader_parameter("wind_lean", v)
	, lean_val, 0.0, 0.60).set_ease(Tween.EASE_OUT)

func spawn_explosion_sparks_3d(origin3: Vector3, floor_y: float, count: int = 28, speed_mult: float = 1.0) -> void:
	if not active or _vfx_sparks_mmi == null:
		return
	var n_sp: int = clampi(count, 6, 42)
	for _i in range(n_sp):
		if _active_sparks.size() >= VFX_SPARKS_CAP:
			_active_sparks.pop_front()
		var ang: float = randf() * TAU
		var spd: float = randf_range(4.2, 12.8) * speed_mult
		_active_sparks.append({
			"pos": origin3 + Vector3(randf_range(-0.35, 0.35), randf_range(-0.20, 0.45), randf_range(-0.35, 0.35)),
			"vel": Vector3(cos(ang) * spd, randf_range(3.2, 9.6) * speed_mult, sin(ang) * spd),
			"t": 0.0,
			"dur": randf_range(0.42, 0.95),
			"col": Color(1.0, 0.72, 0.24),
			"hdr_mult": 1.0,
			"floor_y": floor_y,
			"is_fire": true,
			"is_water": false,
			"grav_mult": 1.0,
			"scale_mult": 1.0,
			"len_mult": 1.0,
		})

func spawn_beam_3d(grid_path: Array, col: Color) -> void:
	if not active or vfx_root == null or grid_path.size() < 2:
		return
	var holder := Node3D.new()
	vfx_root.add_child(holder)
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat.albedo_color = Color(col.r * 1.4, col.g * 1.4, col.b * 1.4, 0.96)

	for i in range(grid_path.size() - 1):
		var pa: Vector2i = grid_path[i]
		var pb: Vector2i = grid_path[i + 1]
		var a3 := Builder.grid_to_3d_center(pa, int(m.elevation.get(pa, 1))) + Vector3(0.0, 1.05, 0.0)
		var b3 := Builder.grid_to_3d_center(pb, int(m.elevation.get(pb, 1))) + Vector3(0.0, 1.05, 0.0)
		var diff: Vector3 = b3 - a3
		var dlen: float = maxf(0.1, diff.length())
		var seg := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.16, 0.16, dlen)
		seg.mesh = bm
		seg.position = (a3 + b3) * 0.5
		seg.look_at_from_position(seg.position, b3, Vector3.UP)
		seg.material_override = bmat
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(seg)

	var end_p: Vector2i = grid_path[grid_path.size() - 1]
	spawn_flash_light_3d(Builder.grid_to_3d_center(end_p, int(m.elevation.get(end_p, 1))) + Vector3(0.0, 1.2, 0.0), col, 4.5, 0.28)

	var tw := holder.create_tween()
	tw.tween_method(func(a: float):
		if is_instance_valid(holder):
			bmat.albedo_color = Color(col.r * 1.4, col.g * 1.4, col.b * 1.4, a)
	, 0.96, 0.0, 0.34)
	tw.tween_callback(holder.queue_free)

func _build_slash_ribbon_mesh() -> ArrayMesh:
	# Builds a curved 155-degree tapered horizontal crescent blade-ribbon mesh centered on +Z forward!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 20
	var span_rad: float = deg_to_rad(164.0)
	var r_in: float = 0.46
	var r_out: float = 2.04
	for i in range(segs):
		var u0: float = float(i) / float(segs)
		var u1: float = float(i + 1) / float(segs)
		var a0: float = (u0 - 0.5) * span_rad
		var a1: float = (u1 - 0.5) * span_rad
		var w0: float = 0.42 + 0.58 * sin(u0 * PI)
		var w1: float = 0.42 + 0.58 * sin(u1 * PI)
		var ri0: float = lerpf(r_out, r_in, w0)
		var ri1: float = lerpf(r_out, r_in, w1)
		var p_in0 := Vector3(sin(a0) * ri0, 0.0, cos(a0) * ri0)
		var p_out0 := Vector3(sin(a0) * r_out, 0.04 * sin(u0 * PI), cos(a0) * r_out)
		var p_in1 := Vector3(sin(a1) * ri1, 0.0, cos(a1) * ri1)
		var p_out1 := Vector3(sin(a1) * r_out, 0.04 * sin(u1 * PI), cos(a1) * r_out)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p_in0)
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(p_out0)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p_out1)
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(p_in0)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(p_out1)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(p_in1)
	return st.commit()

func spawn_melee_slash_3d(sim_wpos: Vector2, aim_dir: Vector2, col: Color = Color("#fde047"), reach_mult: float = 1.0) -> void:
	if not active or vfx_root == null or _slash_ribbon_mesh == null:
		return
	var pos3 := Vector3(sim_wpos.x * SCALE_2D_TO_3D, sample_height_3d(sim_wpos) + 1.12, sim_wpos.y * SCALE_2D_TO_3D)
	var arc := MeshInstance3D.new()
	arc.mesh = _slash_ribbon_mesh
	arc.position = pos3
	var yaw: float = atan2(aim_dir.x, aim_dir.y) if aim_dir.length_squared() > 0.001 else 0.0
	_slash_combo_flip = (_slash_combo_flip + 1) % 3
	var roll_deg: float = -18.0 if _slash_combo_flip == 0 else (18.0 if _slash_combo_flip == 1 else 0.0)
	var flip_x: float = -1.0 if _slash_combo_flip == 1 else 1.0
	arc.rotation = Vector3(deg_to_rad(6.0), yaw, deg_to_rad(roll_deg))
	var sc: float = clampf(reach_mult * 1.15, 0.85, 2.2)
	arc.scale = Vector3(sc * flip_x, sc, sc)
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if _slash_shader != null:
		var smat := ShaderMaterial.new()
		smat.shader = _slash_shader
		smat.set_shader_parameter("slash_color", Vector3(col.r, col.g, col.b))
		smat.set_shader_parameter("core_color", Vector3(minf(1.0, col.r + 0.35), minf(1.0, col.g + 0.35), minf(1.0, col.b + 0.35)))
		smat.set_shader_parameter("progress", 0.0)
		smat.set_shader_parameter("hdr_boost", 2.40)
		arc.material_override = smat
		vfx_root.add_child(arc)
		var tw := arc.create_tween()
		tw.tween_method(func(v: float):
			if is_instance_valid(arc) and arc.material_override == smat:
				smat.set_shader_parameter("progress", v)
		, 0.0, 1.0, 0.32)
		tw.tween_callback(arc.queue_free)
	else:
		var fallback_m := StandardMaterial3D.new()
		fallback_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fallback_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fallback_m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		fallback_m.cull_mode = BaseMaterial3D.CULL_DISABLED
		fallback_m.albedo_color = Color(col.r, col.g, col.b, 0.85)
		arc.material_override = fallback_m
		vfx_root.add_child(arc)
		var twf := arc.create_tween()
		twf.tween_interval(0.18)
		twf.tween_callback(arc.queue_free)
	spawn_flash_light_3d(pos3 + Vector3(sin(yaw) * 1.1, 0.25, cos(yaw) * 1.1), col, 2.8, 0.16)

func spawn_slash_arc_3d(grid_pos: Vector2i, col: Color) -> void:
	if not active or m == null:
		return
	var target_w2: Vector2 = m._grid_to_world(grid_pos)
	var hero_w2: Vector2 = m.player_ent.get("wpos", target_w2 - Vector2(0.0, 24.0))
	var d2: Vector2 = target_w2 - hero_w2
	if d2.length_squared() < 4.0:
		d2 = Vector2(1.0, 0.0)
	spawn_melee_slash_3d(hero_w2.lerp(target_w2, 0.42), d2.normalized(), col, 1.05)

func spawn_dash_trail_3d(from_w2: Vector2, dir_2d: Vector2, col: Color = Color(0.45, 0.88, 1.0)) -> void:
	if not active or vfx_root == null:
		return
	var dnorm: Vector2 = dir_2d.normalized() if dir_2d.length_squared() > 0.001 else Vector2(0.0, 1.0)
	var yaw: float = atan2(-dnorm.x, -dnorm.y)
	var fwd3 := Vector3(dnorm.x, 0.0, dnorm.y)
	var side3 := Vector3(-dnorm.y, 0.0, dnorm.x)
	var base_y: float = sample_height_3d(from_w2) + 0.58
	# Spawn 3 animated elemental slipstream ribbons along the dash vector!
	for si in range(3):
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(0.46 - float(si) * 0.07, 2.75 + float(si) * 0.35)
		mi.mesh = qm
		var side_off: float = (float(si) - 1.0) * 0.36
		var p3 := Vector3(from_w2.x * SCALE_2D_TO_3D, base_y + float(si) * 0.16, from_w2.y * SCALE_2D_TO_3D) + side3 * side_off + fwd3 * 0.85
		mi.position = p3
		mi.rotation = Vector3(-PI * 0.5 + deg_to_rad(10.0 * (float(si) - 1.0)), yaw, 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vfx_root.add_child(mi)
		var tw := mi.create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "position", p3 + fwd3 * 1.45 + Vector3(0.0, 0.18, 0.0), 0.34).set_ease(Tween.EASE_OUT)
		if _kick_ribbon_shader != null:
			var smat := ShaderMaterial.new()
			smat.shader = _kick_ribbon_shader
			smat.set_shader_parameter("ribbon_color", Vector3(col.r, col.g, col.b))
			smat.set_shader_parameter("ribbon_len", 2.8)
			smat.set_shader_parameter("scroll_speed", 6.5)
			smat.set_shader_parameter("alpha_mult", 0.95)
			mi.material_override = smat
			tw.tween_method(func(a: float):
				if is_instance_valid(mi) and mi.material_override == smat:
					smat.set_shader_parameter("alpha_mult", a)
			, 0.95, 0.0, 0.36)
		else:
			var dmat := StandardMaterial3D.new()
			dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			dmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			dmat.cull_mode = BaseMaterial3D.CULL_DISABLED
			dmat.albedo_color = Color(col.r * 1.35, col.g * 1.35, col.b * 1.35, 0.72)
			mi.material_override = dmat
			tw.tween_method(func(a: float):
				if is_instance_valid(mi):
					dmat.albedo_color = Color(col.r * 1.35, col.g * 1.35, col.b * 1.35, a)
			, 0.72, 0.0, 0.36)
		tw.chain().tween_callback(mi.queue_free)
	spawn_flash_light_3d(Vector3(from_w2.x * SCALE_2D_TO_3D, base_y + 0.5, from_w2.y * SCALE_2D_TO_3D), col, 3.0, 0.24)

func spawn_hit_sparks_3d(grid_pos: Vector2i, col: Color = Color("#fde047"), count: int = 10) -> void:
	if not active or _vfx_sparks_mmi == null or m == null:
		return
	var p3 := Builder.grid_to_3d_center(grid_pos, int(m.elevation.get(grid_pos, 1))) + Vector3(0.0, 1.15, 0.0)
	var n_sp: int = clampi(count, 4, 18)
	for _i in range(n_sp):
		if _active_sparks.size() >= VFX_SPARKS_CAP:
			_active_sparks.pop_front()
		var ang: float = randf() * TAU
		var spd: float = randf_range(3.6, 9.2)
		_active_sparks.append({
			"pos": p3 + Vector3(randf_range(-0.22, 0.22), randf_range(-0.15, 0.28), randf_range(-0.22, 0.22)),
			"vel": Vector3(cos(ang) * spd, randf_range(3.0, 6.8), sin(ang) * spd),
			"t": 0.0,
			"dur": randf_range(0.34, 0.56),
			"col": col,
			"hdr_mult": 2.40,
			"is_fire": false,
			"is_water": false,
			"grav_mult": 1.0,
			"scale_mult": 1.0,
			"len_mult": 1.0,
		})
	spawn_flash_light_3d(p3, col, 3.6, 0.20)

func spawn_water_droplets_3d(origin3: Vector3, floor_y: float, count: int = 14) -> void:
	if not active or _vfx_sparks_mmi == null:
		return
	var n_dr: int = clampi(count, 4, 24)
	for _i in range(n_dr):
		if _active_sparks.size() >= VFX_SPARKS_CAP:
			_active_sparks.pop_front()
		var ang: float = randf() * TAU
		var spd: float = randf_range(1.6, 4.4)
		_active_sparks.append({
			"pos": origin3 + Vector3(randf_range(-0.28, 0.28), randf_range(0.0, 0.20), randf_range(-0.28, 0.28)),
			"vel": Vector3(cos(ang) * spd, randf_range(2.8, 5.8), sin(ang) * spd),
			"floor_y": floor_y,
			"col": Color(0.84, 0.94, 1.0),
			"hdr_mult": 1.0,
			"is_fire": false,
			"is_water": true,
			"grav_mult": 1.0,
			"scale_mult": 1.0,
			"len_mult": 1.0,
			"t": 0.0,
			"dur": randf_range(0.32, 0.56),
		})

func _update_sparks_3d(delta: float) -> void:
	var mm_sp: MultiMesh = _vfx_sparks_mmi.multimesh if (_vfx_sparks_mmi != null and is_instance_valid(_vfx_sparks_mmi)) else null
	if mm_sp == null:
		_active_sparks.clear()
		return
	if _active_sparks.is_empty():
		if mm_sp.visible_instance_count != 0:
			mm_sp.visible_instance_count = 0
		return
	var out_i: int = 0
	for i in range(_active_sparks.size() - 1, -1, -1):
		var sd: Dictionary = _active_sparks[i]
		var t_now: float = float(sd["t"]) + delta
		sd["t"] = t_now
		var dur: float = maxf(0.05, float(sd["dur"]))
		if t_now >= dur:
			_active_sparks.remove_at(i)
			continue
		var pos: Vector3 = sd["pos"]
		var vel: Vector3 = sd["vel"]
		vel.y -= 15.5 * float(sd.get("grav_mult", 1.0)) * delta
		pos += vel * delta
		if sd.has("floor_y"):
			var fy: float = float(sd["floor_y"])
			if pos.y < fy and vel.y < 0.0:
				if bool(sd.get("is_water", false)):
					_active_sparks.remove_at(i)
					continue
				pos.y = fy
				vel.y = absf(vel.y) * 0.44
				vel.x *= 0.72
				vel.z *= 0.72
		sd["pos"] = pos
		sd["vel"] = vel
		if out_i >= VFX_SPARKS_CAP:
			continue
		var u: float = clampf(t_now / dur, 0.0, 1.0)
		var fade: float = 1.0 - u
		var v_len2: float = vel.length_squared()
		var spd_len: float = clampf(sqrt(v_len2) * 0.14, 0.35, 1.85)
		var rot_b: Basis = Basis.IDENTITY
		if v_len2 > 0.04:
			var vdir: Vector3 = vel / sqrt(v_len2)
			if absf(vdir.y) < 0.98:
				rot_b = Basis.looking_at(vdir, Vector3.UP)
		var sc_v: Vector3
		var inst_c: Color
		if bool(sd.get("is_water", false)):
			sc_v = Vector3(maxf(0.35, fade * 0.95), maxf(0.35, fade * 0.95), maxf(0.45, fade * spd_len * 0.85))
			inst_c = Color(0.84, 0.94, 1.0, fade * 0.92)
		else:
			var sm_s: float = float(sd.get("scale_mult", 1.0))
			var sl_s: float = float(sd.get("len_mult", 1.0))
			sc_v = Vector3(maxf(0.18, fade * 0.85 * sm_s), maxf(0.18, fade * 0.85 * sm_s), maxf(0.28, fade * spd_len * sl_s))
			if bool(sd.get("is_fire", false)):
				# Blackbody cooling: blinding white-gold -> molten orange -> deep crimson ember!
				inst_c = Color(lerpf(3.6, 1.35, u), lerpf(2.5, 0.22, pow(u, 0.78)), lerpf(0.85, 0.02, pow(u, 0.45)), fade)
			else:
				var base_c: Color = sd.get("col", Color(1.0, 0.86, 0.34))
				var hm_c: float = float(sd.get("hdr_mult", 2.40))
				inst_c = Color(base_c.r * hm_c, base_c.g * hm_c, base_c.b * hm_c, fade)
		mm_sp.set_instance_transform(out_i, Transform3D(rot_b.scaled_local(sc_v), pos))
		mm_sp.set_instance_color(out_i, inst_c)
		out_i += 1
	mm_sp.visible_instance_count = out_i

func _update_fire_embers_3d(delta: float) -> void:
	if not active:
		return
	var mm_em: MultiMesh = _vfx_embers_mmi.multimesh if (_vfx_embers_mmi != null and is_instance_valid(_vfx_embers_mmi)) else null
	if mm_em == null:
		_active_fire_embers.clear()
		return
	# 1. Advance existing rising fire embers & explosion blast cinders into VfxEmbersMM3D (0 node / 0 material allocs!)
	var out_i: int = 0
	for i in range(_active_fire_embers.size() - 1, -1, -1):
		var ed: Dictionary = _active_fire_embers[i]
		var t_e: float = float(ed["t"]) + delta
		ed["t"] = t_e
		var dur: float = maxf(0.1, float(ed["dur"]))
		if t_e >= dur:
			_active_fire_embers.remove_at(i)
			continue
		var pos_e: Vector3 = ed["pos"]
		var vel: Vector3 = ed["vel"]
		var ph: float = float(ed["phase"])
		var u: float = clampf(t_e / dur, 0.0, 1.0)
		var drag_v: float = float(ed.get("drag", 0.0))
		if drag_v > 0.0:
			var damp: float = maxf(0.0, 1.0 - drag_v * delta)
			vel.x *= damp
			vel.z *= damp
			ed["vel"] = vel
		var curl_x: float = sin(_time * 4.4 + ph + u * 6.0) * 0.62
		var curl_z: float = cos(_time * 3.8 - ph + u * 5.2) * 0.62
		pos_e += Vector3(vel.x + curl_x, vel.y, vel.z + curl_z) * delta
		ed["pos"] = pos_e
		if out_i >= VFX_EMBERS_CAP:
			continue
		var kind_e: int = int(ed.get("kind", 0))
		var bsc_e: float = float(ed["base_sc"])
		var sc_vec: Vector3
		var col_e: Color
		if kind_e == 1:
			# Blackbody-cooling blast cinder: solar gold -> molten orange -> glowing crimson ember!
			var sc_a: float = maxf(0.08, bsc_e * (0.75 + 0.35 * sin(u * PI)))
			sc_vec = Vector3(sc_a, sc_a, sc_a)
			var fade_e: float = 1.0 - u
			col_e = Color(lerpf(3.4, 0.75, u), lerpf(1.9, 0.14, pow(u, 0.75)), lerpf(0.45, 0.02, pow(u, 0.45)), fade_e * 0.95)
		elif kind_e == 2:
			# Dim fluttering smoldering blast ash flake
			var sc_f: float = maxf(0.08, bsc_e * (0.75 + 0.35 * sin(u * PI)))
			sc_vec = Vector3(sc_f, sc_f * 0.85, sc_f)
			var fade_f: float = 1.0 - u
			col_e = Color(lerpf(0.62, 0.14, u), lerpf(0.30, 0.09, u), lerpf(0.14, 0.07, u), fade_f * 0.62)
		else:
			# Continuous rising fire / brazier glowing spark
			var sc_s: float = maxf(0.05, bsc_e * sin(u * PI))
			sc_vec = Vector3(sc_s, sc_s * 1.25, sc_s)
			col_e = Color(2.8, 1.25, 0.24, 0.95)
		mm_em.set_instance_transform(out_i, Transform3D(Basis.from_scale(sc_vec), pos_e))
		mm_em.set_instance_color(out_i, col_e)
		out_i += 1
	mm_em.visible_instance_count = out_i

	# 2. Continuously spawn glowing upward-drifting sparks from visible fires & lit braziers (capped at 64!)
	_ember_spawn_accum += delta
	if _ember_spawn_accum < 0.045 or _active_fire_embers.size() >= 64:
		return
	_ember_spawn_accum = 0.0

	var sources: Array[Vector3] = []
	for fp in _fire_cluster_nodes.keys():
		if sources.size() >= 18:
			break
		var fn: Node3D = _fire_cluster_nodes[fp] as Node3D
		if is_instance_valid(fn) and (m.intro_pan_active or m.visible_tiles.has(fp)):
			sources.append(fn.position + Vector3(randf_range(-0.75, 0.75), randf_range(0.18, 0.55), randf_range(-0.75, 0.75)))
	if _brazier_flame_mmi != null and is_instance_valid(_brazier_flame_mmi) and _brazier_flame_mmi.multimesh != null:
		var mm_bf_e: MultiMesh = _brazier_flame_mmi.multimesh
		var bf_vis: int = mm_bf_e.visible_instance_count
		for bi in range(0, bf_vis, 2):
			var b_pos: Vector3 = mm_bf_e.get_instance_transform(bi).origin
			sources.append(b_pos + Vector3(randf_range(-0.28, 0.28), randf_range(-0.15, 0.25), randf_range(-0.28, 0.28)))
	if sources.is_empty():
		return

	var spawn_cnt: int = mini(3, maxi(1, sources.size() / 4))
	for _si in range(spawn_cnt):
		if _active_fire_embers.size() >= 64:
			break
		var src_p: Vector3 = sources[randi() % sources.size()]
		var bsc: float = randf_range(0.55, 1.35)
		_active_fire_embers.append({
			"pos": src_p,
			"vel": Vector3(randf_range(-0.45, 0.45), randf_range(1.65, 3.40), randf_range(-0.45, 0.45)),
			"t": 0.0,
			"dur": randf_range(0.85, 1.65),
			"phase": randf() * TAU,
			"base_sc": bsc,
			"kind": 0,
			"drag": 0.0,
		})

func _update_scorch_decals_3d(delta: float) -> void:
	for i in range(_active_scorch_decals.size() - 1, -1, -1):
		var sd: Dictionary = _active_scorch_decals[i]
		var nd: Variant = sd.get("node")
		if not is_instance_valid(nd):
			_active_scorch_decals.remove_at(i)
			continue
		var cur_h: float = float(sd.get("heat", 0.0))
		if cur_h > 0.002:
			cur_h = maxf(0.0, cur_h - delta * 0.34)
			sd["heat"] = cur_h
			var smat: ShaderMaterial = sd.get("mat") as ShaderMaterial
			if smat != null:
				smat.set_shader_parameter("heat", cur_h)

func _update_napalm_globs_3d(delta: float) -> void:
	for i in range(_active_napalm_globs.size() - 1, -1, -1):
		var gd: Dictionary = _active_napalm_globs[i]
		var nd: Variant = gd.get("node")
		gd["t"] = float(gd["t"]) + delta
		if not is_instance_valid(nd) or float(gd["t"]) >= float(gd["dur"]):
			if is_instance_valid(nd):
				(nd as Node).queue_free()
			_active_napalm_globs.remove_at(i)
			continue
		var gmi := nd as MeshInstance3D
		var vel: Vector3 = gd["vel"]
		vel.y -= 14.8 * delta
		gd["vel"] = vel
		gmi.position += vel * delta
		var fy: float = float(gd["floor_y"])
		if gmi.position.y <= fy:
			# Napalm glob splash!
			spawn_explosion_sparks_3d(Vector3(gmi.position.x, fy + 0.15, gmi.position.z), fy, 5, 0.55)
			gmi.queue_free()
			_active_napalm_globs.remove_at(i)

func spawn_debris_3d(grid_pos: Vector2i, kind: String = "STONE", count: int = 10, dir_bias: Vector2 = Vector2.ZERO) -> void:
	if not active or (_vfx_debris_stone_mmi == null and _vfx_debris_wood_mmi == null):
		return
	var ku: String = kind.to_upper()
	var is_wood: bool = (ku == "WOOD" or ku == "CHARRED_WOOD")
	var dcol: Color = Color(0.68, 0.66, 0.68)
	match ku:
		"WOOD":
			dcol = Color(0.82, 0.64, 0.46)
		"CHARRED_WOOD":
			dcol = Color(0.14, 0.11, 0.095)
		"CHARRED_STONE":
			dcol = Color(0.24, 0.23, 0.25)
		"IRON":
			dcol = Color(0.34, 0.37, 0.42)
		"CRYSTAL":
			dcol = Color(0.55, 1.15, 1.35)
		"CERAMIC":
			dcol = Color(0.72, 0.44, 0.28)
	var floor_y: float = Builder.elev_to_y(int(m.elevation.get(grid_pos, 1))) if m != null else 0.0
	var base_p3 := Builder.grid_to_3d_center(grid_pos, int(m.elevation.get(grid_pos, 1)) if m != null else 1)
	var bias_3d := Vector3(dir_bias.x, 0.0, dir_bias.y).normalized() if dir_bias.length_squared() > 0.01 else Vector3.ZERO
	var n_deb: int = clampi(count, 4, 18)
	for _i in range(n_deb):
		if _active_debris.size() >= VFX_DEBRIS_CAP:
			_active_debris.pop_front()
		var bsc := Vector3(randf_range(0.70, 1.35), randf_range(0.75, 1.25), randf_range(0.75, 1.30)) if is_wood else Vector3(randf_range(0.65, 1.45), randf_range(0.65, 1.35), randf_range(0.65, 1.45))
		var ang: float = randf() * TAU
		var spd: float = randf_range(2.2, 6.2)
		var vel := Vector3(cos(ang) * spd, randf_range(3.2, 7.0), sin(ang) * spd) + bias_3d * randf_range(1.8, 3.8)
		var ang_vel := Vector3(randf_range(-10.0, 10.0), randf_range(-9.0, 9.0), randf_range(-10.0, 10.0))
		_active_debris.append({
			"pos": base_p3 + Vector3(randf_range(-0.48, 0.48), randf_range(0.35, 1.25), randf_range(-0.48, 0.48)),
			"rot": Vector3(randf() * TAU, randf() * TAU, randf() * TAU),
			"vel": vel,
			"ang_vel": ang_vel,
			"floor_y": floor_y + 0.08,
			"bounces": 0,
			"t": 0.0,
			"dur": randf_range(1.20, 1.68),
			"base_sc": bsc,
			"is_wood": is_wood,
			"col": dcol,
		})

func spawn_skid_dust_3d(world_2d: Vector2, count: int = 2, intensity: float = 1.0) -> void:
	if not active or vfx_root == null or _skid_dust_mesh == null:
		return
	var k: float = clampf(intensity, 0.1, 1.0)
	var base_y: float = sample_height_3d(world_2d) + 0.14 * lerpf(0.55, 1.0, k)
	var p3 := Vector3(world_2d.x * SCALE_2D_TO_3D, base_y, world_2d.y * SCALE_2D_TO_3D)
	for _i in range(clampi(count, 1, 6)):
		if _active_skid_dust.size() >= 28:
			var old_d: Dictionary = _active_skid_dust.pop_front()
			var odn: Variant = old_d.get("node")
			if is_instance_valid(odn):
				(odn as Node).queue_free()
		var mi := MeshInstance3D.new()
		mi.mesh = _skid_dust_mesh
		var dmat := StandardMaterial3D.new()
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		dmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		if m != null and m.light_tex != null:
			dmat.albedo_texture = m.light_tex
		dmat.albedo_color = Color(0.74, 0.68, 0.58, 0.42 * k)
		mi.material_override = dmat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var spread: float = 0.34 * lerpf(0.45, 1.0, k)
		mi.position = p3 + Vector3(randf_range(-spread, spread), randf_range(0.04, 0.22 * k + 0.02), randf_range(-spread, spread))
		var bsc: float = randf_range(0.75, 1.32) * lerpf(0.45, 1.0, k)
		mi.scale = Vector3(bsc, bsc, bsc)
		vfx_root.add_child(mi)
		var vk: float = lerpf(0.4, 1.0, k)
		_active_skid_dust.append({
			"node": mi,
			"mat": dmat,
			"vel": Vector3(randf_range(-0.65, 0.65) * vk, randf_range(0.55, 1.25) * vk, randf_range(-0.65, 0.65) * vk),
			"t": 0.0,
			"dur": randf_range(0.34, 0.52) * lerpf(0.7, 1.0, k),
			"base_sc": bsc,
			"a0": 0.44 * k,
		})

func _update_skid_dust_3d(delta: float) -> void:
	for i in range(_active_skid_dust.size() - 1, -1, -1):
		var sd: Dictionary = _active_skid_dust[i]
		var nd: Variant = sd.get("node")
		sd["t"] = float(sd["t"]) + delta
		var dur: float = maxf(0.08, float(sd["dur"]))
		if not is_instance_valid(nd) or float(sd["t"]) >= dur:
			if is_instance_valid(nd):
				(nd as Node).queue_free()
			_active_skid_dust.remove_at(i)
			continue
		var mi := nd as MeshInstance3D
		mi.position += (sd["vel"] as Vector3) * delta
		var frac: float = clampf(float(sd["t"]) / dur, 0.0, 1.0)
		var sc: float = float(sd["base_sc"]) * (1.0 + frac * 1.45)
		mi.scale = Vector3(sc, sc * 0.72, sc)
		var dmat: StandardMaterial3D = sd["mat"] as StandardMaterial3D
		if dmat != null:
			dmat.albedo_color.a = float(sd.get("a0", 0.44)) * (1.0 - frac)

func _spawn_callout_ring_3d(pos3: Vector3, max_d: float, col: Color, dur: float, hdr_boost: float = 2.0, dust_wave: bool = false, delay: float = 0.0) -> void:
	if not active or vfx_root == null or not is_instance_valid(vfx_root) or not vfx_root.is_inside_tree():
		return
	var ring := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(max_d, max_d)
	ring.mesh = qm
	ring.position = pos3
	ring.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visible = (delay <= 0.001)
	if _shockwave_shader != null:
		var smat := ShaderMaterial.new()
		smat.shader = _shockwave_shader
		smat.render_priority = 7
		smat.set_shader_parameter("ring_color", Vector3(col.r, col.g, col.b))
		smat.set_shader_parameter("progress", 0.0)
		smat.set_shader_parameter("hdr_boost", hdr_boost)
		smat.set_shader_parameter("implode_mode", 0.0)
		smat.set_shader_parameter("dust_wave_mode", 1.0 if dust_wave else 0.0)
		ring.material_override = smat
		vfx_root.add_child(ring)
		var tw := ring.create_tween()
		if delay > 0.001:
			tw.tween_interval(delay)
			tw.tween_callback(func():
				if is_instance_valid(ring):
					ring.visible = true
			)
		tw.tween_method(func(v: float):
			if is_instance_valid(ring) and ring.material_override == smat:
				smat.set_shader_parameter("progress", v)
		, 0.0, 1.0, dur)
		tw.tween_callback(ring.queue_free)
	else:
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		rmat.albedo_color = Color(col.r, col.g, col.b, 0.90)
		ring.material_override = rmat
		vfx_root.add_child(ring)
		var tw2 := ring.create_tween()
		if delay > 0.001:
			tw2.tween_interval(delay)
			tw2.tween_callback(func():
				if is_instance_valid(ring):
					ring.visible = true
			)
		tw2.tween_property(ring, "scale", Vector3(1.15, 1.15, 1.15), dur).from(Vector3(0.18, 0.18, 0.18))
		tw2.tween_callback(ring.queue_free)

func _spawn_callout_ribbon_3d(pos3: Vector3, dir_2d: Vector2, width_m: float, len_m: float, travel_m: float, col: Color, alpha_start: float, dur: float, scroll_spd: float = 7.2, tilt_rad: float = 0.0) -> void:
	if not active or vfx_root == null or not is_instance_valid(vfx_root) or not vfx_root.is_inside_tree():
		return
	var dnorm: Vector2 = dir_2d.normalized() if dir_2d.length_squared() > 0.0001 else Vector2.RIGHT
	var yaw: float = atan2(-dnorm.x, -dnorm.y)
	var fwd3 := Vector3(dnorm.x, 0.0, dnorm.y)
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(width_m, len_m)
	mi.mesh = qm
	mi.position = pos3
	mi.rotation = Vector3(-PI * 0.5 + tilt_rad, yaw, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vfx_root.add_child(mi)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "position", pos3 + fwd3 * travel_m, dur).set_ease(Tween.EASE_OUT)
	if _kick_ribbon_shader != null:
		var smat := ShaderMaterial.new()
		smat.shader = _kick_ribbon_shader
		smat.render_priority = 7
		smat.set_shader_parameter("ribbon_color", Vector3(col.r, col.g, col.b))
		smat.set_shader_parameter("ribbon_len", clampf(len_m, 1.2, 6.0))
		smat.set_shader_parameter("scroll_speed", scroll_spd)
		smat.set_shader_parameter("alpha_mult", alpha_start)
		mi.material_override = smat
		tw.tween_method(func(a: float):
			if is_instance_valid(mi) and mi.material_override == smat:
				smat.set_shader_parameter("alpha_mult", a)
		, alpha_start, 0.0, dur)
	else:
		var dmat := StandardMaterial3D.new()
		dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		dmat.cull_mode = BaseMaterial3D.CULL_DISABLED
		dmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		dmat.albedo_color = Color(col.r * 1.4, col.g * 1.4, col.b * 1.4, alpha_start * 0.78)
		mi.material_override = dmat
		tw.tween_method(func(a: float):
			if is_instance_valid(mi) and mi.material_override == dmat:
				dmat.albedo_color = Color(col.r * 1.4, col.g * 1.4, col.b * 1.4, a)
		, alpha_start * 0.78, 0.0, dur)
	tw.chain().tween_callback(mi.queue_free)

func _spawn_callout_sparks_3d(origin3: Vector3, floor_y: float, count: int, col_primary: Color, col_accent: Color, radial: bool, dir_2d: Vector2, cone_rad: float, spd_lo: float, spd_hi: float, vy_lo: float, vy_hi: float, dur_lo: float, dur_hi: float, grav_mult: float = 1.0, scale_mult: float = 1.0, len_mult: float = 1.25, hdr_mult: float = 2.65) -> void:
	if not active or _vfx_sparks_mmi == null:
		return
	var n_sp: int = clampi(count, 2, 18)
	var base_ang: float = atan2(dir_2d.y, dir_2d.x) if dir_2d.length_squared() > 0.0001 else 0.0
	for i in range(n_sp):
		if _active_sparks.size() >= VFX_SPARKS_CAP:
			_active_sparks.pop_front()
		var use_accent: bool = (i % 3 == 1)
		var ang: float = (float(i) / float(n_sp)) * TAU + randf_range(-0.16, 0.16) if radial else (base_ang + randf_range(-cone_rad, cone_rad))
		var spd: float = randf_range(spd_lo, spd_hi)
		_active_sparks.append({
			"pos": origin3 + Vector3(randf_range(-0.14, 0.14), randf_range(-0.10, 0.14), randf_range(-0.14, 0.14)),
			"vel": Vector3(cos(ang) * spd, randf_range(vy_lo, vy_hi), sin(ang) * spd),
			"t": 0.0,
			"dur": randf_range(dur_lo, dur_hi),
			"col": col_accent if use_accent else col_primary,
			"hdr_mult": hdr_mult,
			"floor_y": floor_y + 0.06,
			"is_fire": false,
			"is_water": false,
			"grav_mult": grav_mult,
			"scale_mult": scale_mult,
			"len_mult": len_mult,
		})

func spawn_combat_callout_fx_3d(world_pos_2d: Vector2, kind: String, dir_2d: Vector2 = Vector2.RIGHT) -> void:
	## Crisp, zero-steady-state-GPU-cost 3D combat callout bursts reusing existing shockwave, ribbon, spark & dust primitives.
	## Supported kinds: "PERFECT_PARRY", "COUNTER", "PUNISH", "VOLLEY_SPIKE", "MOMENTUM".
	if not active or vfx_root == null or not is_instance_valid(vfx_root) or not vfx_root.is_inside_tree():
		return
	var k: String = kind.strip_edges().to_upper()
	var d2: Vector2 = dir_2d.normalized() if dir_2d.length_squared() > 0.0001 else Vector2.RIGHT
	var floor_y: float = sample_height_3d(world_pos_2d)
	var base3 := Vector3(world_pos_2d.x * SCALE_2D_TO_3D, floor_y, world_pos_2d.y * SCALE_2D_TO_3D)
	var fwd3 := Vector3(d2.x, 0.0, d2.y)
	var side3 := Vector3(-d2.y, 0.0, d2.x)

	match k:
		"PERFECT_PARRY":
			# SF3 / Ultrakill instant warm-gold shockwave ring + tight white-gold radial spark starburst!
			_spawn_callout_ring_3d(base3 + Vector3(0.0, 0.34, 0.0), 4.5, Color(1.0, 0.86, 0.34), 0.24, 2.35, false, 0.0)
			_spawn_callout_ring_3d(base3 + Vector3(0.0, 0.96, 0.0), 2.55, Color(1.0, 0.97, 0.80), 0.14, 2.85, false, 0.0)
			_spawn_callout_sparks_3d(
				base3 + Vector3(0.0, 1.05, 0.0), floor_y, 14,
				Color(1.0, 0.92, 0.56), Color(1.0, 0.99, 0.88),
				true, d2, PI, 6.2, 11.4, 1.2, 4.6, 0.18, 0.28,
				0.48, 1.05, 1.50, 2.85
			)
			spawn_flash_light_3d(base3 + Vector3(0.0, 1.05, 0.0), Color(1.0, 0.90, 0.48), 5.4, 0.18, 12.0)

		"COUNTER":
			# Sharp directional amber-orange impact flash + tight spark spray along dir_2d!
			_spawn_callout_ring_3d(base3 + Vector3(0.0, 0.24, 0.0), 3.15, Color(1.0, 0.54, 0.12), 0.20, 2.05, false, 0.0)
			_spawn_callout_ribbon_3d(
				base3 + Vector3(0.0, 0.96, 0.0) + fwd3 * 0.55, d2,
				0.58, 2.25, 1.45, Color(1.0, 0.58, 0.14), 1.05, 0.18, 7.6, 0.0
			)
			_spawn_callout_sparks_3d(
				base3 + Vector3(0.0, 1.02, 0.0) + fwd3 * 0.22, floor_y, 10,
				Color(1.0, 0.60, 0.14), Color(1.0, 0.86, 0.42),
				false, d2, 0.48, 6.4, 11.8, 1.8, 5.2, 0.20, 0.34,
				0.95, 0.95, 1.40, 2.65
			)
			spawn_flash_light_3d(base3 + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.56, 0.14), 4.2, 0.16, 10.5)

		"PUNISH":
			# Heavier crimson-gold double-beat impact ring + directional armor-crack spark spray along dir_2d!
			_spawn_callout_ring_3d(base3 + Vector3(0.0, 0.20, 0.0), 4.95, Color(0.98, 0.20, 0.16), 0.30, 2.15, false, 0.0)
			_spawn_callout_ring_3d(base3 + Vector3(0.0, 0.32, 0.0), 3.85, Color(1.0, 0.80, 0.26), 0.25, 2.45, false, 0.055)
			_spawn_callout_ribbon_3d(
				base3 + Vector3(0.0, 0.98, 0.0) + fwd3 * 0.68, d2,
				0.72, 2.75, 1.85, Color(1.0, 0.34, 0.18), 1.10, 0.22, 7.2, 0.0
			)
			_spawn_callout_sparks_3d(
				base3 + Vector3(0.0, 1.04, 0.0) + fwd3 * 0.24, floor_y, 14,
				Color(1.0, 0.28, 0.18), Color(1.0, 0.84, 0.34),
				false, d2, 0.66, 5.8, 12.2, 2.2, 6.2, 0.26, 0.44,
				1.05, 1.20, 1.35, 2.75
			)
			spawn_flash_light_3d(base3 + Vector3(0.0, 1.05, 0.0), Color(1.0, 0.34, 0.16), 5.2, 0.24, 13.0)

		"VOLLEY_SPIKE":
			# Bright cyan-gold directional billiard launch burst + stretched velocity flash along dir_2d!
			_spawn_callout_ring_3d(base3 + Vector3(0.0, 0.26, 0.0), 4.35, Color(0.24, 0.94, 1.0), 0.24, 2.35, false, 0.0)
			_spawn_callout_ribbon_3d(
				base3 + Vector3(0.0, 0.92, 0.0) + fwd3 * 0.95, d2,
				0.56, 3.55, 2.35, Color(0.28, 0.95, 1.0), 1.12, 0.22, 8.0, 0.0
			)
			_spawn_callout_ribbon_3d(
				base3 + Vector3(0.0, 1.02, 0.0) + fwd3 * 0.85 + side3 * 0.24, d2,
				0.32, 3.05, 2.15, Color(1.0, 0.88, 0.36), 0.88, 0.20, 8.0, deg_to_rad(10.0)
			)
			_spawn_callout_sparks_3d(
				base3 + Vector3(0.0, 0.98, 0.0) + fwd3 * 0.25, floor_y, 12,
				Color(0.32, 0.96, 1.0), Color(1.0, 0.90, 0.42),
				false, d2, 0.38, 8.4, 14.4, 1.0, 3.8, 0.18, 0.30,
				0.36, 0.95, 1.95, 2.80
			)
			spawn_flash_light_3d(base3 + fwd3 * 0.75 + Vector3(0.0, 0.95, 0.0), Color(0.32, 0.95, 1.0), 4.8, 0.20, 12.0)

		"MOMENTUM":
			# Subtle low ground-level wind-wake gust burst along -dir_2d (tasteful athletic slipstream, never dusty clutter!)
			var wake_dir2: Vector2 = -d2
			var wake3: Vector3 = -fwd3
			_spawn_callout_ribbon_3d(
				base3 + Vector3(0.0, 0.20, 0.0) + wake3 * 0.35 + side3 * 0.28, wake_dir2,
				0.28, 1.72, 1.15, Color(0.84, 0.90, 0.96), 0.54, 0.22, 6.2, deg_to_rad(6.0)
			)
			_spawn_callout_ribbon_3d(
				base3 + Vector3(0.0, 0.20, 0.0) + wake3 * 0.35 - side3 * 0.28, wake_dir2,
				0.28, 1.72, 1.15, Color(0.84, 0.90, 0.96), 0.54, 0.22, 6.2, deg_to_rad(-6.0)
			)
			if _skid_dust_mesh != null:
				for wi in range(3):
					if _active_skid_dust.size() >= 28:
						var old_d: Dictionary = _active_skid_dust.pop_front()
						var odn: Variant = old_d.get("node")
						if is_instance_valid(odn):
							(odn as Node).queue_free()
					var mi := MeshInstance3D.new()
					mi.mesh = _skid_dust_mesh
					var dmat := StandardMaterial3D.new()
					dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					dmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
					dmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
					if m != null and m.light_tex != null:
						dmat.albedo_texture = m.light_tex
					dmat.albedo_color = Color(0.82, 0.86, 0.90, 0.26)
					mi.material_override = dmat
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					var lat_off: float = (float(wi) - 1.0) * 0.32
					mi.position = base3 + Vector3(0.0, randf_range(0.10, 0.18), 0.0) + side3 * lat_off + wake3 * randf_range(0.08, 0.26)
					var bsc: float = randf_range(0.46, 0.68)
					mi.scale = Vector3(bsc, bsc * 0.72, bsc)
					vfx_root.add_child(mi)
					_active_skid_dust.append({
						"node": mi,
						"mat": dmat,
						"vel": wake3 * randf_range(1.9, 3.2) + side3 * (lat_off * 0.65) + Vector3(0.0, randf_range(0.16, 0.34), 0.0),
						"t": 0.0,
						"dur": randf_range(0.22, 0.30),
						"base_sc": bsc,
						"a0": 0.26,
					})

func _sync_stasis_arrows_3d(_delta: float) -> void:
	if m == null or reticle_root == null or _stasis_shaft_mesh == null or _stasis_head_mesh == null:
		return
	var wanted: Dictionary = {}
	for e in m.entities:
		if int(e.get("hp", 0)) <= 0 or float(e.get("stasis_timer", 0.0)) <= 0.0:
			continue
		if not (m.intro_pan_active or m.is_entity_in_fov(e)):
			continue
		var eid: String = str(e.get("id", ""))
		if eid != "":
			wanted[eid] = e
	if m.realtime != null:
		for pr_st in m.realtime.projectiles:
			if float(pr_st.get("stasis_timer", 0.0)) > 0.0:
				var pid_st: String = "proj_%d" % (hash(pr_st.get("node", pr_st)))
				wanted[pid_st] = pr_st

	for eid_k in _stasis_arrows_3d.keys().duplicate():
		if not wanted.has(eid_k):
			var sd: Dictionary = _stasis_arrows_3d[eid_k]
			var rn: Variant = sd.get("root")
			if is_instance_valid(rn):
				(rn as Node).queue_free()
			_stasis_arrows_3d.erase(eid_k)

	for eid_k in wanted.keys():
		var e: Dictionary = wanted[eid_k]
		if not _stasis_arrows_3d.has(eid_k):
			var root := Node3D.new()
			root.name = "StasisArrow3D_%s" % eid_k
			var am := StandardMaterial3D.new()
			am.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			am.metallic = 0.35
			am.roughness = 0.24
			am.albedo_color = Color("#fbbf24")
			am.emission_enabled = true
			am.emission = Color("#fbbf24")
			am.emission_energy_multiplier = 2.0

			var arrow_piv := Node3D.new()
			arrow_piv.name = "ArrowPivot"
			root.add_child(arrow_piv)

			var shaft := MeshInstance3D.new()
			shaft.mesh = _stasis_shaft_mesh
			shaft.material_override = am
			shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shaft.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			arrow_piv.add_child(shaft)

			var head := MeshInstance3D.new()
			head.mesh = _stasis_head_mesh
			head.material_override = am
			head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			head.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			arrow_piv.add_child(head)

			var aura := MeshInstance3D.new()
			var aq := QuadMesh.new()
			aq.size = Vector2(2.15, 2.15)
			aura.mesh = aq
			aura.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			var amat: ShaderMaterial = null
			if _mats.get("reticle") != null:
				amat = (_mats["reticle"] as ShaderMaterial).duplicate() as ShaderMaterial
				amat.set_shader_parameter("reticle_color", Vector3(0.98, 0.78, 0.18))
				amat.set_shader_parameter("reticle_alpha", 0.90)
				amat.set_shader_parameter("spin_speed", 3.2)
				aura.material_override = amat
			else:
				aura.material_override = am
			aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(aura)

			reticle_root.add_child(root)
			_stasis_arrows_3d[eid_k] = {
				"root": root,
				"pivot": arrow_piv,
				"shaft": shaft,
				"head": head,
				"aura": aura,
				"mat": am,
				"aura_mat": amat,
			}

		var sd: Dictionary = _stasis_arrows_3d[eid_k]
		var root_n: Node3D = sd["root"] as Node3D
		var piv_n: Node3D = sd["pivot"] as Node3D
		var shaft_n: MeshInstance3D = sd["shaft"] as MeshInstance3D
		var head_n: MeshInstance3D = sd["head"] as MeshInstance3D
		var aura_n: MeshInstance3D = sd["aura"] as MeshInstance3D
		var am_n: StandardMaterial3D = sd["mat"] as StandardMaterial3D
		var amat_n: ShaderMaterial = sd["aura_mat"] as ShaderMaterial

		var w2: Vector2 = e["wpos"] if e.has("wpos") else m._grid_to_world(e.get("pos", Vector2i.ZERO))
		var gy: float = sample_height_3d(w2)
		var hz_s: float = maxf(0.0, float(e.get("height_z", 0.0)))
		root_n.position = Vector3(w2.x * SCALE_2D_TO_3D, gy, w2.y * SCALE_2D_TO_3D)
		aura_n.position = Vector3(0.0, 0.08, 0.0)

		var st_rem: float = float(e.get("stasis_timer", 0.0))
		var hits: int = int(e.get("stasis_hits", 0))
		var stored: Vector2 = e.get("stasis_stored_vel", Vector2.ZERO)
		var col_s: Color = Color("#fbbf24") if hits <= 1 else (Color("#f97316") if hits == 2 else Color("#ef4444"))
		var pulse_f: float = 0.70 + 0.30 * sin(_time * (26.0 if st_rem < 0.7 else 11.0))
		am_n.albedo_color = col_s.lightened(0.18 * pulse_f)
		am_n.emission = col_s
		am_n.emission_energy_multiplier = (1.65 + float(mini(hits, 3)) * 0.42) * pulse_f
		if amat_n != null:
			amat_n.set_shader_parameter("reticle_color", Vector3(col_s.r, col_s.g, col_s.b))
			amat_n.set_shader_parameter("spin_speed", 2.8 + float(hits) * 1.4)

		if stored.length() >= 10.0:
			piv_n.visible = true
			var dir2: Vector2 = stored.normalized()
			var shaft_len: float = clampf(stored.length() * 0.0036, 0.85, 3.35)
			piv_n.position = Vector3(0.0, 1.32 + hz_s, 0.0)
			piv_n.rotation = Vector3(0.0, atan2(dir2.x, dir2.y), 0.0)
			shaft_n.scale = Vector3(1.0 + float(mini(hits, 3)) * 0.14, shaft_len, 1.0 + float(mini(hits, 3)) * 0.14)
			shaft_n.position = Vector3(0.0, 0.0, shaft_len * 0.5 + 0.25)
			head_n.position = Vector3(0.0, 0.0, shaft_len + 0.55)
			var hsc: float = 1.0 + float(mini(hits, 3)) * 0.16
			head_n.scale = Vector3(hsc, hsc, hsc)
		else:
			piv_n.visible = false

func _update_debris_3d(delta: float) -> void:
	var mm_st: MultiMesh = _vfx_debris_stone_mmi.multimesh if (_vfx_debris_stone_mmi != null and is_instance_valid(_vfx_debris_stone_mmi)) else null
	var mm_wd: MultiMesh = _vfx_debris_wood_mmi.multimesh if (_vfx_debris_wood_mmi != null and is_instance_valid(_vfx_debris_wood_mmi)) else null
	if mm_st == null and mm_wd == null:
		_active_debris.clear()
		return
	if _active_debris.is_empty():
		if mm_st != null and mm_st.visible_instance_count != 0:
			mm_st.visible_instance_count = 0
		if mm_wd != null and mm_wd.visible_instance_count != 0:
			mm_wd.visible_instance_count = 0
		return
	var st_i: int = 0
	var wd_i: int = 0
	for i in range(_active_debris.size() - 1, -1, -1):
		var dd: Dictionary = _active_debris[i]
		var t_d: float = float(dd["t"]) + delta
		dd["t"] = t_d
		var dur: float = maxf(0.1, float(dd["dur"]))
		if t_d >= dur:
			_active_debris.remove_at(i)
			continue
		var pos: Vector3 = dd["pos"]
		var rot: Vector3 = dd["rot"]
		var vel: Vector3 = dd["vel"]
		var av: Vector3 = dd["ang_vel"]
		var fy: float = float(dd["floor_y"])
		vel.y -= 16.5 * delta
		pos += vel * delta
		if pos.y <= fy:
			pos.y = fy
			if int(dd["bounces"]) < 2 and absf(vel.y) > 0.9:
				vel.y = absf(vel.y) * 0.34
				vel.x *= 0.62
				vel.z *= 0.62
				av *= 0.55
				dd["bounces"] = int(dd["bounces"]) + 1
			else:
				vel = Vector3(vel.x * maxf(0.0, 1.0 - delta * 8.0), 0.0, vel.z * maxf(0.0, 1.0 - delta * 8.0))
				av *= maxf(0.0, 1.0 - delta * 10.0)
		rot += av * delta
		dd["pos"] = pos
		dd["rot"] = rot
		dd["vel"] = vel
		dd["ang_vel"] = av
		var frac: float = t_d / dur
		var sc: Vector3 = dd["base_sc"] as Vector3
		if frac > 0.68:
			sc *= clampf(1.0 - (frac - 0.68) / 0.32, 0.01, 1.0)
		var is_w: bool = bool(dd.get("is_wood", false))
		var dcol: Color = dd.get("col", Color.WHITE)
		if is_w:
			if mm_wd != null and wd_i < VFX_DEBRIS_CAP:
				mm_wd.set_instance_transform(wd_i, Transform3D(Basis.from_euler(rot).scaled_local(sc), pos))
				mm_wd.set_instance_color(wd_i, dcol)
				wd_i += 1
		else:
			if mm_st != null and st_i < VFX_DEBRIS_CAP:
				mm_st.set_instance_transform(st_i, Transform3D(Basis.from_euler(rot).scaled_local(sc), pos))
				mm_st.set_instance_color(st_i, dcol)
				st_i += 1
	if mm_st != null:
		mm_st.visible_instance_count = st_i
	if mm_wd != null:
		mm_wd.visible_instance_count = wd_i

func _sync_danger_telegraphs_3d() -> void:
	if not active or m == null or reticle_root == null or _mats.get("reticle") == null:
		return
	var wanted: Dictionary = {}
	for e in m.entities:
		if int(e.get("hp", 0)) <= 0 or not m.is_entity_in_fov(e):
			continue
		# Burning Oil Cask fuse blast-zone danger ring!
		if str(e.get("prop_kind", "")) == "OIL_CASK" and (int(e.get("fuse_turns", 0)) > 0 or bool(e.get("fuse_lit", false))):
			var gp: Vector2i = e["pos"]
			var k: String = "fuse_%s" % str(e.get("id", gp))
			wanted[k] = {"pos": gp, "sz": 5.6, "col": Vector3(1.0, 0.28, 0.12)}
	for k in _danger_ring_nodes.keys().duplicate():
		if not wanted.has(k):
			var dn: Variant = _danger_ring_nodes[k]
			if is_instance_valid(dn):
				(dn as Node).queue_free()
			_danger_ring_nodes.erase(k)
	for k in wanted.keys():
		var wd: Dictionary = wanted[k]
		var gp: Vector2i = wd["pos"]
		var p3 := Builder.grid_to_3d_center(gp, int(m.elevation.get(gp, 1))) + Vector3(0.0, 0.07, 0.0)
		if not _danger_ring_nodes.has(k):
			var dr := MeshInstance3D.new()
			var dq := QuadMesh.new()
			var sz_d: float = float(wd["sz"])
			dq.size = Vector2(sz_d, sz_d)
			dr.mesh = dq
			dr.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			var dmat := (_mats["reticle"] as ShaderMaterial).duplicate() as ShaderMaterial
			dmat.set_shader_parameter("reticle_color", wd["col"])
			dmat.set_shader_parameter("reticle_alpha", 0.85)
			dmat.set_shader_parameter("spin_speed", 3.2)
			dr.material_override = dmat
			dr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			reticle_root.add_child(dr)
			_danger_ring_nodes[k] = dr
		var node_d: MeshInstance3D = _danger_ring_nodes[k] as MeshInstance3D
		if is_instance_valid(node_d):
			node_d.position = p3

func spawn_popup_3d(grid_pos: Vector2i, text: String, col: Color) -> void:
	if not active or m == null:
		return
	var p3 := Builder.grid_to_3d_center(grid_pos, int(m.elevation.get(grid_pos, 1))) + Vector3(randf_range(-0.35, 0.35), 2.15, randf_range(-0.25, 0.25))
	_popups_3d.append({"pos3": p3, "text": text, "col": col, "t": 0.0, "dur": 0.96})

# ==============================================================================
# Hero Apex Diegetic 3D Timing Halos, Flask Tethers, Convergence Lines & VFX
# ==============================================================================

func _make_apex_unshaded_mat() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	return mat

func _hide_all_apex_indicators() -> void:
	for entry in _apex_ring_pool:
		var rn: Variant = entry.get("node")
		if is_instance_valid(rn):
			(rn as Node3D).visible = false
	for entry in _apex_tether_pool:
		var tn: Variant = entry.get("node")
		if is_instance_valid(tn):
			(tn as Node3D).visible = false
	for entry in _apex_line_pool:
		var ln: Variant = entry.get("node")
		if is_instance_valid(ln):
			(ln as Node3D).visible = false

func _acquire_apex_pool_slot(pool: Array, idx: int, shared_mesh: Mesh, node_prefix: String) -> Dictionary:
	while pool.size() <= idx:
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d" % [node_prefix, pool.size()]
		mi.mesh = shared_mesh
		var mat: StandardMaterial3D = _make_apex_unshaded_mat()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		apex_fx_root.add_child(mi)
		pool.append({"node": mi, "mat": mat})
	var entry: Dictionary = pool[idx]
	var existing: Variant = entry.get("node")
	if not is_instance_valid(existing):
		var mi2 := MeshInstance3D.new()
		mi2.name = "%s_%d" % [node_prefix, idx]
		mi2.mesh = shared_mesh
		var mat2: StandardMaterial3D = _make_apex_unshaded_mat()
		mi2.material_override = mat2
		mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi2.visible = false
		apex_fx_root.add_child(mi2)
		entry["node"] = mi2
		entry["mat"] = mat2
	return entry

func sync_apex_indicators_3d(indicators: Array) -> void:
	if not is_instance_valid(apex_fx_root):
		return
	if not active or indicators.is_empty():
		_hide_all_apex_indicators()
		return

	if _apex_ring_mesh == null:
		_apex_ring_mesh = TorusMesh.new()
		_apex_ring_mesh.inner_radius = 0.84
		_apex_ring_mesh.outer_radius = 1.0
		_apex_ring_mesh.rings = 28
		_apex_ring_mesh.ring_segments = 10
	if _apex_tether_mesh == null:
		_apex_tether_mesh = CylinderMesh.new()
		_apex_tether_mesh.top_radius = 0.045
		_apex_tether_mesh.bottom_radius = 0.045
		_apex_tether_mesh.height = 1.0
		_apex_tether_mesh.radial_segments = 8
	if _apex_line_mesh == null:
		_apex_line_mesh = BoxMesh.new()
		_apex_line_mesh.size = Vector3(0.11, 0.038, 1.0)

	var used_rings: int = 0
	var used_tethers: int = 0
	var used_lines: int = 0

	for raw_ind in indicators:
		if not (raw_ind is Dictionary):
			continue
		var ind: Dictionary = raw_ind
		var kind: String = str(ind.get("kind", "")).to_upper()
		if kind == "RING":
			if used_rings >= APEX_RING_POOL_CAP:
				continue
			var slot_r: Dictionary = _acquire_apex_pool_slot(_apex_ring_pool, used_rings, _apex_ring_mesh, "ApexRing3D")
			var mi_r: MeshInstance3D = slot_r["node"] as MeshInstance3D
			var mat_r: StandardMaterial3D = slot_r["mat"] as StandardMaterial3D
			var wpos_r: Vector2 = ind.get("wpos", Vector2.ZERO)
			var hz_r: float = maxf(0.0, float(ind.get("height_z", 0.0)))
			var rad_px: float = maxf(6.0, float(ind.get("radius_px", 36.0)))
			var col_r: Color = ind.get("color", Color("#fbbf24"))
			var alpha_r: float = clampf(float(ind.get("alpha", 0.85)), 0.0, 1.0)
			var pulse_r: float = clampf(float(ind.get("pulse", 0.0)), 0.0, 2.0)
			var p_sin: float = sin(_time * 8.5)
			var r3d: float = rad_px * SCALE_2D_TO_3D * (1.0 + pulse_r * 0.055 * p_sin)
			var hdr_r: float = 1.55 + pulse_r * 0.65 * (0.5 + 0.5 * p_sin)
			mi_r.position = Vector3(wpos_r.x * SCALE_2D_TO_3D, sample_height_3d(wpos_r) + hz_r + 0.08, wpos_r.y * SCALE_2D_TO_3D)
			mi_r.rotation = Vector3.ZERO
			mi_r.scale = Vector3(r3d, 0.22, r3d)
			mat_r.albedo_color = Color(col_r.r * hdr_r, col_r.g * hdr_r, col_r.b * hdr_r, alpha_r)
			mi_r.visible = alpha_r > 0.01
			used_rings += 1
		elif kind == "TETHER":
			if used_tethers >= APEX_TETHER_POOL_CAP:
				continue
			var slot_t: Dictionary = _acquire_apex_pool_slot(_apex_tether_pool, used_tethers, _apex_tether_mesh, "ApexTether3D")
			var mi_t: MeshInstance3D = slot_t["node"] as MeshInstance3D
			var mat_t: StandardMaterial3D = slot_t["mat"] as StandardMaterial3D
			var wpos_t: Vector2 = ind.get("wpos", Vector2.ZERO)
			var hz_t: float = maxf(0.05, float(ind.get("height_z", 1.0)))
			var col_t: Color = ind.get("color", Color("#38bdf8"))
			var alpha_t: float = clampf(float(ind.get("alpha", 0.78)), 0.0, 1.0)
			var y_bot: float = sample_height_3d(wpos_t) + 0.04
			var span_t: float = maxf(0.06, hz_t - 0.04)
			mi_t.position = Vector3(wpos_t.x * SCALE_2D_TO_3D, y_bot + span_t * 0.5, wpos_t.y * SCALE_2D_TO_3D)
			mi_t.rotation = Vector3.ZERO
			mi_t.scale = Vector3(1.0, span_t, 1.0)
			mat_t.albedo_color = Color(col_t.r * 1.65, col_t.g * 1.65, col_t.b * 1.65, alpha_t)
			mi_t.visible = alpha_t > 0.01
			used_tethers += 1
		elif kind == "LINE":
			if used_lines >= APEX_LINE_POOL_CAP:
				continue
			var slot_l: Dictionary = _acquire_apex_pool_slot(_apex_line_pool, used_lines, _apex_line_mesh, "ApexLine3D")
			var mi_l: MeshInstance3D = slot_l["node"] as MeshInstance3D
			var mat_l: StandardMaterial3D = slot_l["mat"] as StandardMaterial3D
			var from_w: Vector2 = ind.get("from_w", Vector2.ZERO)
			var to_w: Vector2 = ind.get("to_w", Vector2.ZERO)
			var col_l: Color = ind.get("color", Color("#38bdf8"))
			var alpha_l: float = clampf(float(ind.get("alpha", 0.85)), 0.0, 1.0)
			var a3 := Vector3(from_w.x * SCALE_2D_TO_3D, sample_height_3d(from_w) + 0.35, from_w.y * SCALE_2D_TO_3D)
			var b3 := Vector3(to_w.x * SCALE_2D_TO_3D, sample_height_3d(to_w) + 0.35, to_w.y * SCALE_2D_TO_3D)
			var diff_l: Vector3 = b3 - a3
			var dlen_l: float = diff_l.length()
			if dlen_l < 0.05 or alpha_l <= 0.01:
				mi_l.visible = false
			else:
				var mid3 := (a3 + b3) * 0.5
				var horiz_sq: float = diff_l.x * diff_l.x + diff_l.z * diff_l.z
				if horiz_sq > 0.0004:
					mi_l.look_at_from_position(mid3, b3, Vector3.UP)
				else:
					mi_l.position = mid3
					mi_l.rotation = Vector3.ZERO
				mi_l.scale = Vector3(1.0, 1.0, dlen_l)
				mat_l.albedo_color = Color(col_l.r * 1.75, col_l.g * 1.75, col_l.b * 1.75, alpha_l)
				mi_l.visible = true
			used_lines += 1

	for ri in range(used_rings, _apex_ring_pool.size()):
		var rn: Variant = _apex_ring_pool[ri].get("node")
		if is_instance_valid(rn):
			(rn as Node3D).visible = false
	for ti in range(used_tethers, _apex_tether_pool.size()):
		var tn: Variant = _apex_tether_pool[ti].get("node")
		if is_instance_valid(tn):
			(tn as Node3D).visible = false
	for li in range(used_lines, _apex_line_pool.size()):
		var ln: Variant = _apex_line_pool[li].get("node")
		if is_instance_valid(ln):
			(ln as Node3D).visible = false

func spawn_paradox_implosion_3d(grid_pos: Vector2i) -> void:
	if not active or vfx_root == null or m == null:
		return
	var p3 := Builder.grid_to_3d_center(grid_pos, int(m.elevation.get(grid_pos, 1))) + Vector3(0.0, 0.24, 0.0)
	var holder := Node3D.new()
	holder.name = "ParadoxImplosion3D"
	holder.position = p3
	vfx_root.add_child(holder)

	# Stage 1: Outer sapphire torus + inner gold-cyan chronometer ring rapidly contracting inward (0.20s)
	var outer_mesh := TorusMesh.new()
	outer_mesh.inner_radius = 0.80
	outer_mesh.outer_radius = 1.0
	outer_mesh.rings = 28
	outer_mesh.ring_segments = 10

	var outer_mat: StandardMaterial3D = _make_apex_unshaded_mat()
	outer_mat.albedo_color = Color(0.45, 1.45, 2.30, 0.96)
	var outer_ring := MeshInstance3D.new()
	outer_ring.mesh = outer_mesh
	outer_ring.material_override = outer_mat
	outer_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outer_ring.scale = Vector3(4.2, 0.36, 4.2)
	holder.add_child(outer_ring)

	var inner_mat: StandardMaterial3D = _make_apex_unshaded_mat()
	inner_mat.albedo_color = Color(2.10, 1.85, 0.65, 0.92)
	var inner_ring := MeshInstance3D.new()
	inner_ring.mesh = outer_mesh
	inner_ring.material_override = inner_mat
	inner_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inner_ring.position = Vector3(0.0, 0.28, 0.0)
	inner_ring.scale = Vector3(2.6, 0.26, 2.6)
	holder.add_child(inner_ring)

	# Stage 2 core burst sphere (revealed at exact 0.20s collapse!)
	var core_sphere := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.85
	sm.height = 1.70
	sm.radial_segments = 16
	sm.rings = 8
	core_sphere.mesh = sm
	var core_mat: StandardMaterial3D = _make_apex_unshaded_mat()
	core_mat.albedo_color = Color(1.65, 2.25, 2.45, 0.95)
	core_sphere.material_override = core_mat
	core_sphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core_sphere.position = Vector3(0.0, 0.65, 0.0)
	core_sphere.scale = Vector3(0.18, 0.18, 0.18)
	core_sphere.visible = false
	holder.add_child(core_sphere)

	spawn_flash_light_3d(p3 + Vector3(0.0, 0.90, 0.0), Color("#38bdf8"), 4.6, 0.22)

	var tw := holder.create_tween()
	tw.set_parallel(true)
	tw.tween_property(outer_ring, "scale", Vector3(0.16, 0.92, 0.16), 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(outer_ring, "rotation:y", PI * 0.85, 0.20)
	tw.tween_property(inner_ring, "scale", Vector3(0.10, 0.72, 0.10), 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(inner_ring, "rotation:y", -PI * 1.25, 0.20)

	tw.chain().tween_callback(func() -> void:
		if is_instance_valid(outer_ring):
			outer_ring.visible = false
		if is_instance_valid(inner_ring):
			inner_ring.visible = false
		if is_instance_valid(core_sphere):
			core_sphere.visible = true
		if is_instance_valid(self) and active and is_instance_valid(vfx_root):
			spawn_shockwave_3d(grid_pos, 195.0, Color("#38bdf8"))
			spawn_shockwave_3d(grid_pos, 128.0, Color("#fde047"))
			spawn_flash_light_3d(p3 + Vector3(0.0, 1.15, 0.0), Color("#7dd3fc"), 6.8, 0.36)
			spawn_hit_sparks_3d(grid_pos, Color("#38bdf8"), 14)
			spawn_hit_sparks_3d(grid_pos, Color("#fde047"), 8)
	)
	tw.chain().tween_property(core_sphere, "scale", Vector3(2.15, 1.45, 2.15), 0.20).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(a: float) -> void:
		if is_instance_valid(core_sphere):
			core_mat.albedo_color = Color(1.65, 2.25, 2.45, a)
	, 0.95, 0.0, 0.22)
	tw.chain().tween_callback(holder.queue_free)

func spawn_atomizer_cone_3d(origin_w: Vector2, dir: Vector2, col: Color, length_px: float = 288.0) -> void:
	if not active or vfx_root == null:
		return
	var d2: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	var base_y: float = sample_height_3d(origin_w) + 0.56
	var orig3 := Vector3(origin_w.x * SCALE_2D_TO_3D, base_y, origin_w.y * SCALE_2D_TO_3D)
	var len_3d: float = clampf(length_px * SCALE_2D_TO_3D, 2.2, 16.0)
	var yaw: float = atan2(d2.x, d2.y)

	var holder := Node3D.new()
	holder.name = "AtomizerCone3D"
	holder.position = orig3
	holder.rotation = Vector3(0.0, yaw, 0.0)
	vfx_root.add_child(holder)

	var fwd3 := Vector3(d2.x, 0.0, d2.y)
	spawn_flash_light_3d(orig3 + fwd3 * (len_3d * 0.35) + Vector3(0.0, 0.65, 0.0), col, 4.6, 0.32)

	var tw := holder.create_tween()
	tw.set_parallel(true)

	# 3 layered pressurized translucent mist/deluge fan cones sweeping outward over 0.36s!
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 1.65
	cone_mesh.bottom_radius = 0.14
	cone_mesh.height = 1.0
	cone_mesh.radial_segments = 14
	cone_mesh.cap_top = false
	cone_mesh.cap_bottom = false

	var layer_y: Array[float] = [-0.08, 0.18, 0.44]
	var layer_yaw_deg: Array[float] = [0.0, -11.0, 11.0]
	var layer_w_scale: Array[float] = [1.05, 1.28, 1.28]
	var layer_alpha: Array[float] = [0.68, 0.50, 0.44]
	var layer_len_mult: Array[float] = [1.0, 0.92, 0.84]

	for li in range(3):
		var c_mi := MeshInstance3D.new()
		c_mi.mesh = cone_mesh
		var c_mat: StandardMaterial3D = _make_apex_unshaded_mat()
		var hdr_c: float = 1.65 if li == 0 else 1.35
		c_mat.albedo_color = Color(col.r * hdr_c, col.g * hdr_c, col.b * hdr_c, layer_alpha[li])
		c_mi.material_override = c_mat
		c_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c_mi.rotation_degrees = Vector3(90.0, layer_yaw_deg[li], 0.0)
		var l_target: float = len_3d * layer_len_mult[li]
		var w_target: float = layer_w_scale[li] * clampf(len_3d / 7.5, 0.72, 1.65)
		var lay_rad: float = deg_to_rad(layer_yaw_deg[li])
		var lay_dir := Vector3(sin(lay_rad), 0.0, cos(lay_rad))
		c_mi.position = lay_dir * 0.35 + Vector3(0.0, layer_y[li], 0.0)
		c_mi.scale = Vector3(w_target * 0.35, 0.60, 0.24)
		holder.add_child(c_mi)

		var a0: float = layer_alpha[li]
		tw.tween_property(c_mi, "position", lay_dir * (l_target * 0.50) + Vector3(0.0, layer_y[li] + 0.16, 0.0), 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(c_mi, "scale", Vector3(w_target, l_target, 0.34), 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_method(func(a: float) -> void:
			if is_instance_valid(c_mi):
				c_mat.albedo_color = Color(col.r * hdr_c, col.g * hdr_c, col.b * hdr_c, a)
		, a0, 0.0, 0.36)

	# Rising glowing mist/droplet particles distributed across the pressurized 38-deg cone!
	var drop_mesh := QuadMesh.new()
	drop_mesh.size = Vector2(0.46, 0.46)
	var drop_mat: StandardMaterial3D = _make_apex_unshaded_mat()
	drop_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	if m != null and m.light_tex != null:
		drop_mat.albedo_texture = m.light_tex
	drop_mat.albedo_color = Color(col.r * 1.80, col.g * 1.80, col.b * 1.80, 0.85)
	tw.tween_method(func(a: float) -> void:
		drop_mat.albedo_color = Color(col.r * 1.80, col.g * 1.80, col.b * 1.80, a)
	, 0.85, 0.0, 0.36)

	for pi in range(10):
		var p_mi := MeshInstance3D.new()
		p_mi.mesh = drop_mesh
		p_mi.material_override = drop_mat
		p_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cone_ang: float = deg_to_rad(randf_range(-34.0, 34.0))
		var dist_start: float = randf_range(0.35, len_3d * 0.32)
		var dist_end: float = randf_range(len_3d * 0.55, len_3d * 1.04)
		var p_start := Vector3(sin(cone_ang) * dist_start, randf_range(-0.10, 0.35), cos(cone_ang) * dist_start)
		var p_end := Vector3(sin(cone_ang) * dist_end, randf_range(0.55, 1.38), cos(cone_ang) * dist_end)
		var sc0: float = randf_range(0.65, 1.15)
		p_mi.position = p_start
		p_mi.scale = Vector3(sc0, sc0, sc0)
		holder.add_child(p_mi)
		tw.tween_property(p_mi, "position", p_end, 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(p_mi, "scale", Vector3(sc0 * 1.75, sc0 * 1.75, sc0 * 1.75), 0.36)

	tw.chain().tween_callback(holder.queue_free)

func spawn_combo_weapon_glint_3d(world_pos_2d: Vector2, height_z: float, col: Color, is_finisher: bool) -> void:
	## Zero-OmniLight3D 3D weapon glint & finisher spark burst using pooled MultiMesh sparks + unshaded HDR callout ring.
	if not active or vfx_root == null or not is_instance_valid(vfx_root):
		return
	var floor_y: float = sample_height_3d(world_pos_2d)
	var pos3 := Vector3(world_pos_2d.x * SCALE_2D_TO_3D, floor_y + maxf(0.25, height_z), world_pos_2d.y * SCALE_2D_TO_3D)
	if vfx_root.is_inside_tree():
		_spawn_callout_ring_3d(pos3, 2.55 if is_finisher else 1.55, col, 0.28 if is_finisher else 0.22, 2.85 if is_finisher else 2.45)
	_spawn_callout_sparks_3d(
		pos3, floor_y,
		16 if is_finisher else 8,
		col, Color("#ffffff"),
		true, Vector2.RIGHT, 0.0,
		2.4, 5.2 if is_finisher else 3.8,
		1.4, 3.4,
		0.22, 0.38,
		0.85, 1.15 if is_finisher else 0.95, 1.35, 2.85
	)
