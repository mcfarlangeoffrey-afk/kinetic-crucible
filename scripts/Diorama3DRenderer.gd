extends Node3D
class_name Diorama3DRenderer

## Kinetic Crucible — True 3D Angled Painterly Diorama Renderer (Godot 4.7 / Vulkan Forward+ Iris Xe Tuned)
## Renders the entire 44x28 compound, multi-tier elevations, chasms, real-time soft shadows, SSAO, Volumetric Fog,
## pooled dynamic torchlights, live 3D articulated actors & interactive props, animated 3D elemental surfaces &
## waterfalls, volumetric gas miasma & flipbook VFX, and diegetic 3D floor aiming over the exact 60 FPS simulation!

const Builder = preload("res://scripts/Diorama3DBuilder.gd")
const IconBank = preload("res://scripts/IconBank.gd")
const FoundryWowVFX3DScript = preload("res://scripts/FoundryWowVFX3D.gd")
const FoundryThralls3DScript = preload("res://scripts/FoundryThralls3D.gd")
const FoundryOuterSiege3DScript = preload("res://scripts/FoundryOuterSiege3D.gd")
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
var _attack_tele_shader: Shader = null
var _cinematic_use_taa: bool = false # Iris Xe A/B gate: TAA cost p50 +6.84 ms / min +7.28 ms (> +1.5 ms budget) -> FXAA + CAS 0.42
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
var _kick_mat: StandardMaterial3D = null
var _kick_ribbon_mat: ShaderMaterial = null
var _kick_bounce_ribbon_mat: ShaderMaterial = null
var _kick_tip_mat: ShaderMaterial = null
var _kick_col: Color = Color(1.0, 0.78, 0.28)
var _spell_mat: StandardMaterial3D = null
var _spell_ring_mat: ShaderMaterial = null
var _aux_reticles_mmi: MultiMeshInstance3D = null
var _aux_reticles_mat: ShaderMaterial = null
var _kick_tip_visible: bool = false
var _kick_tip_pos: Vector3 = Vector3.ZERO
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
	"steam_haze": 0.0,
	"dread_level": 0.0,
	"overhead_threat": 0.0,
	"guard_brace": 0.0,
	"hero_readiness": 0.0,
	"vesper_reagent": "",
}
var _hero_wind_world: Vector3 = Vector3.ZERO
var _hero_prev_wpos_3d: Vector3 = Vector3.ZERO
var _hero_prev_wpos_valid: bool = false
var _cam_dist: float = 21.0
var _cam_pitch_deg: float = 39.5
var editor_cam_mode: String = "SCULPT" # "SCULPT" | "GAMEPLAY" | "TOPDOWN"
var editor_cam_yaw_deg: float = 0.0
var _cam_yaw_deg: float = 0.0
var _cam_breath_dist: float = 0.0
var _cam_breath_pitch: float = 0.0
var _cam_ots_shoulder_x: float = 0.0
var _cam_ots_snap_active: bool = false
var _cam_ots_glide_settled: bool = false
var _cam_ots_snap_yaw_deg: float = 0.0
var _cam_ots_pitch_offset_deg: float = 0.0
var _cam_ots_mouse_captured: bool = false
var _cam_ots_capture_guard_t: float = 0.0
var _cam_ots_arm_dist: float = 3.45
var _cam_ots_reticle: Control = null
var _cam_fp_active: bool = false
var _cam_fp_blend: float = 0.0
var _cam_fp_hide_hero: bool = false
var _last_cutaway_enabled: float = 1.0
var _fp_weapon_root: Node3D = null
var _fp_weapon_pivot: Node3D = null
var _fp_weapon_hero_id: String = ""
var _fp_bob_phase: float = 0.0
var _fp_swing_vis_t: float = 0.0
var _fp_parry_vis_t: float = 0.0
var _fp_charge_mat: StandardMaterial3D = null
var _fp_charge_mat_base_albedo: Color = Color.WHITE
var _fp_charge_mat_base_em_on: bool = false
var _fp_charge_mat_base_em_col: Color = Color.BLACK
var _fp_charge_mat_base_em_e: float = 0.0
var _fp_weapon_shader_mat: ShaderMaterial = null
var _fp_gauntlet_mi: MeshInstance3D = null
var _fp_ceiling_root: Node3D = null
var _fp_sway_pos: Vector2 = Vector2.ZERO
var _fp_sway_target: Vector2 = Vector2.ZERO
var _fp_recoil_t: float = 0.0
var _fp_recoil_amt: float = 0.0
var _fp_env_base_valid: bool = false
var _fp_env_base_fog_density: float = 0.006
var _fp_env_base_fog_height: float = 1.35
var _fp_env_base_fog_h_density: float = 0.26
var _fp_env_base_fog_sky_affect: float = 0.50
var _fp_env_base_vfog_density: float = 0.018
var _fp_env_base_vfog_albedo: Color = Color(0.56, 0.44, 0.36)
var _fp_env_base_hero_vfog_en: float = 1.25
var _fp_env_base_ssao_detail: float = 0.0
var _fp_env_base_ssao_radius: float = 1.20
var _last_fp_vis_ots: float = -1.0
var _last_fp_vis_blend: float = -1.0
var _solid_decor_cache: Array = []
var _solid_decor_dirty: bool = true
var _last_cutaway_rz: float = 6.4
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
var _elec_water_mi: MeshInstance3D = null
var _elec_water_hash: int = -1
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
var _cam_platform_dist: float = 0.0
var _cam_platform_pitch: float = 0.0
var _prec_ring_pts: PackedVector2Array = PackedVector2Array()
var _intro_focus_y: float = 1.25
var _intro_focus_y_init: bool = false
var _overstoke_fx_timer: float = 0.0
var _foundry_emergency_surge: bool = false
var _bellows_phase_accum: float = 0.0
var _active_foundry_fx: Array = [] # Transient WOW spectacle meshes (chimney plumes, thermal shockwave/dome, flume foam, catch glint — 0 lights!)
const BRUTE_CHARGE_POOL_CAP := 3
var _brute_charge_lanes: Array = [] # Pooled reusable 3D Brute charge-lane corridor telegraphs under vfx_root (0 lights!)
const ATTACK_TELE_POOL_CAP := 6
var _attack_tele_slots: Array = [] # Pooled reusable 3D Amber MELEE / Red HEAVY_SLAM & SHIELD_BASH telegraphs (0 lights!)
var _tele_wedge_fill_mesh: ArrayMesh = null
var _tele_wedge_rim_mesh: ArrayMesh = null
var _tele_bash_fill_mesh: ArrayMesh = null
var _tele_bash_rim_mesh: ArrayMesh = null
var _tele_disc_fill_mesh: ArrayMesh = null
var _tele_ring_rim_mesh: ArrayMesh = null
const FLUME_FOAM_MAT_POOL_CAP := 24
var _flume_splash_mat_free: Array[ShaderMaterial] = []
var _flume_splash_mat_all: Array[ShaderMaterial] = []
var _flume_mist_mat_free: Array[ShaderMaterial] = []
var _flume_mist_mat_all: Array[ShaderMaterial] = []
var _flume_foam_fb_mat: StandardMaterial3D = null
var _flume_foam_fb_tex: GradientTexture2D = null
var _cam_peek_active: bool = false
var _cam_peek_target_3d: Vector3 = Vector3.ZERO
var _cam_peek_elapsed: float = 0.0
var _cam_peek_hold: float = 0.65
var _cam_peek_start_player_2d: Vector2 = Vector2.ZERO

# Foundry ABC: Sculpted GLB Cache, Living Mechanical Loops, Pooled FX & Establishing Crane-Glide (0 new OmniLight3Ds!)
const GROTTO_MOTE_COUNT := 28
const FOUNDRY_RING_MAT_POOL_CAP := 8
const CRANE_GLIDE_DUR := 2.5
var _foundry_glb_meshes: Dictionary = {} # String res_path -> Mesh (or null)
var _cached_bellows_paddles: Array = []  # Orphan BellowsPaddlePivot nodes not already in bellows_rigs: { node, phase }
var _cached_abyss_flywheels: Array = []  # { node: Node3D, speed: float }
var _cached_shrine_crystals: Array = []  # Array[Node3D] named ShrineCrystalPivot
var _cached_valve_wheels: Array = []     # { node, tile_pos, spin_axis, base_basis, cur_angle, start_angle, target_angle, t, dur, active }
var _cached_slag_crusts: Array = []      # { node: MeshInstance3D, parent: Node3D, tile_pos: Vector2i, base_y: float, base_scale: Vector3 }
var _cached_exit_bolt_l: Node3D = null
var _cached_exit_bolt_r: Node3D = null
var _exit_bolt_l_anim: Dictionary = {"retracted": false, "start_x": -0.54, "target_x": -0.54, "t": 0.0, "dur": 0.45, "active": false}
var _exit_bolt_r_anim: Dictionary = {"retracted": false, "start_x": 0.54, "target_x": 0.54, "t": 0.0, "dur": 0.45, "active": false}
var _active_slag_melts: Array = []       # { node, parent, mat, molten_si, base_y, base_scale, tile_pos, t, dur, fx_accum }
var _piston_pad_fov_mats: Array[ShaderMaterial] = []
var _slag_wave_pts: Array[Vector2] = []
var _slag_wave_t: float = 0.0
var _slag_wave_dur: float = 1.5
var _slag_wave_running: bool = false
var _heat_shimmer_shader: Shader = null
var _heat_shimmer_mat: ShaderMaterial = null
var _heat_shimmer_mmi: MultiMeshInstance3D = null
var _heat_shimmer_entries: Array = []    # { pos: Vector3, cb_pos: Vector2i, is_colossus: bool }
var _heat_shimmer_last_mask: int = -1
var _foundry_ring_mat_free: Array[ShaderMaterial] = []
var _foundry_ring_mat_all: Array[ShaderMaterial] = []
var _foundry_ring_fb_mat: StandardMaterial3D = null
var _foundry_ring_fb_tex: GradientTexture2D = null
var _grotto_mote_mmi: MultiMeshInstance3D = null
var _grotto_mote_mat: StandardMaterial3D = null
var _grotto_mote_anchors: Array[Vector3] = []
var _grotto_mote_entries: Array = []
var _flume_plunge_shader: Shader = null
var _flume_plunge_mmi: MultiMeshInstance3D = null
var _flume_plunge_mat: ShaderMaterial = null
var _flume_plunge_last_mask: int = -1
var _flume_plunge_rings: Array = []      # { xf: Transform3D, tile_pos: Vector2i }
var _flume_cliff_mist_mat: ShaderMaterial = null
var _flume_cliff_mist_mmi: MultiMeshInstance3D = null
var _flume_cliff_mists: Array = []       # { base_pos: Vector3, phase: float, tile_pos: Vector2i }
var _flume_glint_beacons: Array = []     # { node: MultiMeshInstance3D, mat: StandardMaterial3D, base_pos: Vector3, flume_id: String, win_lo: float, win_hi: float }
var _flume_glint_tex: GradientTexture2D = null
var _lingering_steam_timer: float = 0.0
var _lingering_steam_accum: float = 0.0
var _lingering_steam_center_3d: Vector3 = Vector3.ZERO
var _hero_high_rim_blend: float = 0.0
var _crane_glide_active: bool = false
var _crane_glide_done_for_floor: bool = false
var _crane_glide_t: float = 0.0
var _crane_glide_start_player_2d: Vector2 = Vector2.ZERO

# Foundry Wow-Factor (All 24): Pooled VFX3D bridge & living machinery hooks (0 new OmniLight3Ds, 0 new MIs!)
const WOW_PLATE_SINK_Y: float = -0.08
const WOW_BELLOWS_SLAM_DOWN_DUR: float = 0.10
const WOW_BELLOWS_SLAM_UP_DUR: float = 0.65
const WOW_BELLOWS_SLAM_TOTAL: float = 0.75
const WOW_BRAZIER_FLARE_DUR: float = 3.00
const WOW_BRAZIER_FLARE_RISE: float = 0.22
const WOW_BRAZIER_FLARE_HOLD: float = 1.10
const WOW_BRAZIER_FLARE_FALL: float = 1.68
var wow_vfx: FoundryWowVFX3DScript = null
var _wow_wheel_speed_mult: float = 1.0
var _wow_victory_active: bool = false
var _wow_brazier_flare_t: float = 0.0
var _wow_brazier_flare_dur: float = 0.0
var _wow_brazier_flare_applied: bool = false
var _wow_plate_sunk: Dictionary = {}           # Vector2i -> bool
var _wow_plate_offset: Dictionary = {}         # Vector2i -> float (meters, 0.0 .. -0.08)
var _wow_plate_base_y: Dictionary = {}         # Vector2i -> float (cached base Y of trap_nodes[tp])
var _wow_bellows_slams: Dictionary = {}        # Vector2i -> float (elapsed seconds while < WOW_BELLOWS_SLAM_TOTAL)
var _wow_bellows_slam_start_x: Dictionary = {} # Vector2i -> float (paddle rotation.x when triggered)

# Foundry Campaign 1: Cathedral of Iron (cathedral_data bridge, 8-blade exit iris hatch & cleanup — 0 new lights/MIs!)
var _cat_data: Dictionary = {}
var _exit_iris_open: float = 0.0
var _exit_iris_override: float = -1.0
var _exit_iris_applied: float = -1.0
var _cat_gantry_0: Vector4 = Vector4.ZERO
var _cat_gantry_1: Vector4 = Vector4.ZERO
var _exit_iris_open_sfx_played: bool = false

# Foundry Campaign 2: Living Crucible (FoundryThralls3D mount, ladle tilt, bridge wobble/hide, act mood, camera nudge & Act 3 breath — 0 new lights!)
const CAM_BASE_FOV_DEG: float = 31.0
const CAM_OTS_DIST_M: float = 3.45
const CAM_OTS_PITCH_DEG: float = 12.0
const CAM_OTS_FOV_DEG: float = 58.0
const CAM_OTS_FOCUS_Y_ADD: float = 1.52
const CAM_OTS_SHOULDER_MAX_M: float = 0.56
const CAM_FP_FOV_DEG: float = 72.0
const CAM_FP_EYE_H: float = 1.62
const CAM_FP_ZOOM_THRESH: float = 2.95
var _cam_base_fov_deg: float = CAM_BASE_FOV_DEG
const LADLE_TILT_MAX_RAD: float = 0.7330382858 # 42 deg
const ACT3_BREATH_DUR: float = 1.0
const ACT3_BREATH_FOV_DEG: float = 1.5
const ACT3_BREATH_EXP_ADD: float = 0.055
const LIVING_ZERO_BASIS: Basis = Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
var living_vfx: FoundryThralls3DScript = null
var _living_data: Dictionary = {}
var _living_is_foundry: bool = false
var _living_bridge_mmi: MultiMeshInstance3D = null
var _living_bridge_mmi_entries: Dictionary = {}       # Vector2i -> int
var _living_bridge_mmi_base_xforms: Dictionary = {}   # Vector2i -> Transform3D
var _living_bridge_mmi_vis: Dictionary = {}           # Vector2i -> bool (cached collapse + FoW visibility)
var _living_bridge_tile_nodes: Dictionary = {}        # Vector2i -> Node3D
var _living_bridge_node_base_xforms: Dictionary = {}  # Vector2i -> Transform3D
var _living_bridge_wobble: Dictionary = {}            # Vector2i -> float
var _living_bridge_hidden: Dictionary = {}            # Vector2i -> bool
var _living_ladle_tilts: Dictionary = {}              # int (chand_idx) -> Dictionary { t, dur, angle }
var _living_act_idx: int = 1
var _living_act_blend_2: float = 0.0
var _living_act_blend_3: float = 0.0
var _living_env_base_valid: bool = false
var _living_env_base_fog_col: Color = Color.BLACK
var _living_env_base_vfog_em: Color = Color.BLACK
var _living_env_base_vfog_en: float = 0.0
var _living_env_base_amb_col: Color = Color.BLACK
var _living_env_base_exp: float = 1.22
var _living_env_mood_applied: bool = false
var _cam_nudge_3d: Vector3 = Vector3.ZERO
var _act3_breath_t: float = 0.0
var _act3_breath_fov_applied: bool = false

# Foundry Campaign 4: The Awakening Colossus (vista banner, chasm omen, Siege-Titan pulse, Vista-Rail lean & shudder hooks — 0 new lights!)
const OVERLOOK_PAUSE_SEC: float = 0.55
const OVERLOOK_LOOKAHEAD_M: float = 2.2
const OVERLOOK_ZOOM_MULT: float = 0.88
const OVERLOOK_PITCH_DEG: float = 15.5
const OVERLOOK_MAX_YAW_DEG: float = 16.0
const OVERLOOK_MIN_CAM_HEIGHT_ABOVE_PLAYER_M: float = 2.6
const TITAN_PULSE_PERIOD_SEC: float = 11.5
const TITAN_BASE_POS_DEFAULT := Vector3(7.0, -19.4, -41.0)
var _overlook_vista_root: Node3D = null
var _outer_siege: Node3D = null
var _chasm_omen_mat: ShaderMaterial = null
var _abyss_vista_banner_mi: MeshInstance3D = null
var _overlook_rail_tiles: Array[Vector2i] = []
var _overlook_rail_set: Dictionary = {}
var _overlook_vista_center: Vector3 = Vector3.ZERO
var _abyss_titan_node: Node3D = null
var _abyss_titan_base_pos: Vector3 = TITAN_BASE_POS_DEFAULT
var _abyss_titan_molten_mat: StandardMaterial3D = null
var _abyss_titan_pulse_01: float = 0.0
var _abyss_titan_pulse_cd: float = 0.0
var _overlook_pause_t: float = 0.0
var _overlook_lean_01: float = 0.0
var _overlook_active: bool = false
var _overlook_last_player_2d: Vector2 = Vector2.ZERO
var _overlook_has_last_pos: bool = false
var _overlook_audio_ducked: bool = false
var _overlook_saved_mach_db: float = 0.0
var _overlook_whisper_fired_on_pause: bool = false
var _c4_is_foundry: bool = false
var _c4_in_build_snap: bool = false
var _c4_foundry_elapsed: float = 0.0
var _c4_last_fx_shudder_t: float = -10.0
var _c4_last_fx_bats_t: float = -10.0
var _c4_omen_awakening_01: float = 0.0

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

# Phase V2-V6: Wall-Occluded 2D GI, Persistent Battlefield History, Cached ReflectionProbe & Cinematic Framing
const GI_REBUILD_INTERVAL: float = 1.0 / 15.0
var diorama_gi = null
var diorama_history = null
var _gi_dirty: bool = false
var _gi_smooth_spill: bool = false
var _gi_rebuild_accum: float = GI_REBUILD_INTERVAL
var _last_bound_gi_tex: Texture2D = null
var _reflection_probe: ReflectionProbe = null
var _foundry_aqueduct_probe: ReflectionProbe = null
var _foundry_overlook_probe: ReflectionProbe = null
var _gobo_tex: Texture2D = null
var _gobo_tex_loaded: bool = false
var _env_hdr_cache: Dictionary = {}       # String path -> Texture2D
var _flipbook_is_6x6: Dictionary = {}     # String kind -> bool
var _flipbook_6way_cache: Dictionary = {} # String kind -> { "lpos": Texture2D, "lneg": Texture2D }
var _door_open_cache: Dictionary = {}     # Vector2i -> bool (tracks open/closed state for smooth door-spill GI!)
var _boulder_prev_wpos: Dictionary = {}   # String eid -> Vector2
var _hero_prev_wet_step_wpos: Vector2 = Vector2.ZERO
var _hero_prev_wet_step_valid: bool = false
var _foundry_pbr_bound: bool = false

var impact_flash_enabled: bool = true
var fore_frame_enabled: bool = true
var _impact_flash_t: float = 0.0
var _impact_flash_dur: float = 0.033
var _impact_flash_strength: float = 0.0
var _zoom_punch_t: float = 0.0
var _zoom_punch_dur: float = 0.160
var _zoom_punch_amt: float = 0.0
var _warp_pulse_t: float = 0.0
var _warp_pulse_dur: float = 0.55
var _cam_spring_pos_3d: Vector3 = Vector3.ZERO
var _cam_spring_vel_3d: Vector3 = Vector3.ZERO
var _pre_impact_dip_t: float = 0.0
var _pre_impact_dip_dur: float = 0.016
var _visual_fatigue: float = 0.0
var _last_flash_ms: int = -1
var _action_focus_env: float = 0.0
var _hero_uv_smooth: Vector2 = Vector2(0.5, 0.5)
var _threat_arc_dir_smooth: Vector2 = Vector2.ZERO
var _threat_arc_amt_smooth: float = 0.0
var _fore_frame_layer: CanvasLayer = null
var _fore_frame_ctrl: Control = null
var _fore_frame_rects: Array = []
var _fore_frame_textures: Array[Texture2D] = []

func _exit_tree() -> void:
	if _outer_siege != null and is_instance_valid(_outer_siege):
		if _outer_siege.has_method("cleanup"):
			_outer_siege.call("cleanup")
		_outer_siege = null
	if m != null and is_instance_valid(m):
		var we := m.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we != null and we.environment != null:
			we.environment.sky = null
			we.environment.adjustment_color_correction = null
	if _shared_sky_mat is ShaderMaterial:
		(_shared_sky_mat as ShaderMaterial).set_shader_parameter("env_panorama", null)
	if _shared_sky != null:
		_shared_sky.sky_material = null
	for sm_c in _world_shader_mats:
		if sm_c != null:
			sm_c.set_shader_parameter("gi_tex", null)
			sm_c.set_shader_parameter("history_tex", null)
			sm_c.set_shader_parameter("gobo_tex", null)
			sm_c.set_shader_parameter("detail_normal_tex", null)
	var m_peri_c: ShaderMaterial = _mats.get("_fmat_fp_perimeter_wall") as ShaderMaterial
	if m_peri_c != null:
		m_peri_c.set_shader_parameter("gi_tex", null)
		m_peri_c.set_shader_parameter("fov_tex", null)
		m_peri_c.set_shader_parameter("detail_normal_tex", null)
		m_peri_c.set_shader_parameter("gobo_tex", null)
		m_peri_c.set_shader_parameter("history_tex", null)
	var m_water_c: ShaderMaterial = _mats.get("water") as ShaderMaterial
	if m_water_c != null:
		m_water_c.set_shader_parameter("gi_tex", null)
	var m_abyss_c: ShaderMaterial = _mats.get("abyss") as ShaderMaterial
	if m_abyss_c != null:
		m_abyss_c.set_shader_parameter("jitter_lut", null)
		m_abyss_c.set_shader_parameter("has_jitter_lut", false)
	_elec_water_mi = null
	_elec_water_hash = -1
	if _oil_cask_merged_mat is ShaderMaterial:
		(_oil_cask_merged_mat as ShaderMaterial).set_shader_parameter("gi_tex", null)
	for mv_fc in _mats.values():
		if mv_fc is ShaderMaterial and (mv_fc as ShaderMaterial).has_meta("_d3_foundry_gi_str"):
			var sm_fc := mv_fc as ShaderMaterial
			sm_fc.set_shader_parameter("gi_tex", null)
			sm_fc.set_shader_parameter("gi_strength", 0.0)
	_rebind_gi_on_grounded_tree(clutter_root, null, Vector2(88.0, 56.0))
	_rebind_gi_on_grounded_tree(props_root, null, Vector2(88.0, 56.0))
	for eid_c in _mounted_actors.keys():
		var md_c: Dictionary = _mounted_actors[eid_c]
		var rr_c: Variant = md_c.get("rig_root")
		var rg_c: Variant = md_c.get("rig3d")
		if is_instance_valid(rg_c) and rg_c is Node:
			var hm_c: Variant = (rg_c as Node).get("_hero_shader_mats")
			if hm_c is Array:
				for mi_c in (hm_c as Array):
					if mi_c is Material:
						_apply_gi_to_character_mat(mi_c as Material, null, Vector2(88.0, 56.0))
		if rr_c is Node3D and is_instance_valid(rr_c):
			var stk_c: Array[Node] = [rr_c as Node]
			while not stk_c.is_empty():
				var cur_c: Node = stk_c.pop_back()
				if cur_c is MeshInstance3D:
					var m3_c := cur_c as MeshInstance3D
					if m3_c.material_override != null:
						_apply_gi_to_character_mat(m3_c.material_override, null, Vector2(88.0, 56.0))
					if m3_c.mesh != null:
						for si_c in range(m3_c.mesh.get_surface_count()):
							_apply_gi_to_character_mat(m3_c.get_active_material(si_c), null, Vector2(88.0, 56.0))
				for ch_c in cur_c.get_children():
					stk_c.append(ch_c)
	_tex_cache.clear()
	_flipbook_tex_cache.clear()
	_arch_meshes.clear()
	_reset_slag_channel_wave_state()
	_clear_cathedral_data()
	if is_instance_valid(wow_vfx) and wow_vfx is Node:
		wow_vfx.clear_all()
	wow_vfx = null
	_reset_wow_state()
	if is_instance_valid(living_vfx) and living_vfx is Node:
		living_vfx.clear_all()
	living_vfx = null
	_reset_living_state()
	_reset_campaign4_overlook_state()
	if is_instance_valid(_cam_ots_reticle):
		_cam_ots_reticle.queue_free()
		_cam_ots_reticle = null
	_mats.clear()
	_world_shader_mats.clear()
	_cutaway_shader_mats.clear()
	_last_cutaway_rz = 6.4
	for fm_fov in _fov_shader_mats:
		if fm_fov != null:
			fm_fov.set_shader_parameter("fov_tex", null)
	_fov_shader_mats.clear()
	_piston_pad_fov_mats.clear()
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
	_aux_reticles_mmi = null
	_aux_reticles_mat = null
	_kick_tip_visible = false
	_spell_ring_mat = null
	_slash_shader = null
	_kick_ribbon_shader = null
	_shockwave_shader = null
	_attack_tele_shader = null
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
	for fx_c in _active_foundry_fx:
		var fm_c: Variant = fx_c.get("mat")
		if fm_c is ShaderMaterial:
			(fm_c as ShaderMaterial).set_shader_parameter("gi_tex", null)
	_active_foundry_fx.clear()
	_release_all_flume_foam_mats()
	for fm_s in _flume_splash_mat_all:
		if fm_s != null:
			fm_s.set_shader_parameter("flipbook_tex", null)
	for fm_m in _flume_mist_mat_all:
		if fm_m != null:
			fm_m.set_shader_parameter("flipbook_tex", null)
			fm_m.set_shader_parameter("light_pos_tex", null)
			fm_m.set_shader_parameter("light_neg_tex", null)
			fm_m.set_shader_parameter("gi_tex", null)
	_flume_splash_mat_free.clear()
	_flume_splash_mat_all.clear()
	_flume_mist_mat_free.clear()
	_flume_mist_mat_all.clear()
	if _flume_foam_fb_mat != null:
		_flume_foam_fb_mat.albedo_texture = null
	_flume_foam_fb_mat = null
	_flume_foam_fb_tex = null
	_cam_peek_active = false
	_brute_charge_lanes.clear()
	_attack_tele_slots.clear()
	_tele_wedge_fill_mesh = null
	_tele_wedge_rim_mesh = null
	_tele_bash_fill_mesh = null
	_tele_bash_rim_mesh = null
	_tele_disc_fill_mesh = null
	_tele_ring_rim_mesh = null
	_overstoke_fx_timer = 0.0
	_foundry_emergency_surge = false
	_bellows_phase_accum = 0.0
	_reset_slag_channel_wave_state()
	for sm_melt in _active_slag_melts:
		var mm_melt: Variant = sm_melt.get("mat")
		if mm_melt is ShaderMaterial:
			(mm_melt as ShaderMaterial).set_shader_parameter("fov_tex", null)
	_active_slag_melts.clear()
	_foundry_glb_meshes.clear()
	_cached_bellows_paddles.clear()
	_cached_abyss_flywheels.clear()
	_cached_shrine_crystals.clear()
	_cached_valve_wheels.clear()
	_cached_slag_crusts.clear()
	_cached_exit_bolt_l = null
	_cached_exit_bolt_r = null
	_heat_shimmer_entries.clear()
	_heat_shimmer_mmi = null
	_heat_shimmer_mat = null
	_heat_shimmer_shader = null
	_heat_shimmer_last_mask = -1
	_foundry_ring_mat_free.clear()
	_foundry_ring_mat_all.clear()
	if _foundry_ring_fb_mat != null:
		_foundry_ring_fb_mat.albedo_texture = null
	_foundry_ring_fb_mat = null
	_foundry_ring_fb_tex = null
	if _grotto_mote_mat != null:
		_grotto_mote_mat.albedo_texture = null
	_grotto_mote_mat = null
	_grotto_mote_mmi = null
	_grotto_mote_anchors.clear()
	_grotto_mote_entries.clear()
	_flume_plunge_rings.clear()
	_flume_plunge_mmi = null
	_flume_plunge_mat = null
	_flume_plunge_shader = null
	_flume_plunge_last_mask = -1
	if _flume_cliff_mist_mat != null:
		_flume_cliff_mist_mat.set_shader_parameter("smoke_vol_tex", null)
	_flume_cliff_mist_mat = null
	_flume_cliff_mist_mmi = null
	_flume_cliff_mists.clear()
	for gb_c in _flume_glint_beacons:
		var gbm_c: Variant = gb_c.get("mat")
		if gbm_c is StandardMaterial3D:
			(gbm_c as StandardMaterial3D).albedo_texture = null
	_flume_glint_beacons.clear()
	_flume_glint_tex = null
	_lingering_steam_timer = 0.0
	_lingering_steam_accum = 0.0
	_hero_high_rim_blend = 0.0
	_crane_glide_active = false
	_crane_glide_done_for_floor = false
	_crane_glide_t = 0.0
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
	if diorama_gi != null:
		if diorama_gi.has_method("dispose"):
			diorama_gi.call("dispose")
		diorama_gi = null
	if diorama_history != null:
		if diorama_history.has_method("dispose"):
			diorama_history.call("dispose")
		diorama_history = null
	_last_bound_gi_tex = null
	_gi_dirty = false
	_gi_smooth_spill = false
	if _reflection_probe != null and is_instance_valid(_reflection_probe):
		_reflection_probe.visible = false
		if _reflection_probe.get_parent() != null:
			_reflection_probe.get_parent().remove_child(_reflection_probe)
		_reflection_probe.queue_free()
	_reflection_probe = null
	for rp_ex in [_foundry_aqueduct_probe, _foundry_overlook_probe]:
		if rp_ex != null and is_instance_valid(rp_ex):
			(rp_ex as ReflectionProbe).visible = false
			if (rp_ex as ReflectionProbe).get_parent() != null:
				(rp_ex as ReflectionProbe).get_parent().remove_child(rp_ex)
			(rp_ex as ReflectionProbe).queue_free()
	_foundry_aqueduct_probe = null
	_foundry_overlook_probe = null
	_gobo_tex = null
	_gobo_tex_loaded = false
	_env_hdr_cache.clear()
	_flipbook_is_6x6.clear()
	_flipbook_6way_cache.clear()
	_door_open_cache.clear()
	_boulder_prev_wpos.clear()
	_hero_prev_wet_step_valid = false
	_foundry_pbr_bound = false
	for fd_c in _fore_frame_rects:
		var tr_c: Variant = fd_c.get("ctrl")
		if tr_c is TextureRect and is_instance_valid(tr_c):
			(tr_c as TextureRect).texture = null
	_fore_frame_rects.clear()
	_fore_frame_textures.clear()
	_fore_frame_ctrl = null
	if _fore_frame_layer != null and is_instance_valid(_fore_frame_layer):
		if _fore_frame_layer.get_parent() != null:
			_fore_frame_layer.get_parent().remove_child(_fore_frame_layer)
		_fore_frame_layer.queue_free()
	_fore_frame_layer = null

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
	_init_gi_and_history()
	_init_materials()
	_build_stage_nodes()
	_build_3d_reticles()
	_set_visual_layers_recursive(reticle_root, 2)
	_set_visual_layers_recursive(apex_fx_root, 2)
	_set_visual_layers_recursive(_ambient_motes_3d, 2)
	_build_2d_overlay()
	_sync_world_visual_uniforms()
	_sync_vignette_static_uniforms()
	_update_fore_frame_visibility()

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
	key_light.directional_shadow_pancake_size = 18.0
	key_light.shadow_bias = 0.016
	key_light.shadow_normal_bias = 0.28
	key_light.shadow_opacity = 0.80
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
	_ensure_wow_vfx()
	_ensure_living_vfx()

	# 5b. Single Cached Floor ReflectionProbe (UPDATE_ONCE -> 0.00 ms/frame after floor bake; excludes Layer bit 1 player/reticles!)
	_reflection_probe = ReflectionProbe.new()
	_reflection_probe.name = "FloorReflectionProbe3D"
	_reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_reflection_probe.box_projection = true
	_reflection_probe.interior = true
	_reflection_probe.intensity = 0.36
	_reflection_probe.max_distance = 0.0
	_reflection_probe.cull_mask = 1048575 & ~(1 << 1)
	_reflection_probe.position = Vector3(44.0, 4.0, 28.0)
	_reflection_probe.size = Vector3(96.0, 20.0, 64.0)
	add_child(_reflection_probe)

	# 5c. Localized Foundry UPDATE_ONCE probes (0.00 ms/frame after bake; cold aqueduct vs moonlit overlook!)
	_foundry_aqueduct_probe = ReflectionProbe.new()
	_foundry_aqueduct_probe.name = "FoundryAqueductProbe3D"
	_foundry_aqueduct_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_foundry_aqueduct_probe.box_projection = true
	_foundry_aqueduct_probe.interior = true
	_foundry_aqueduct_probe.intensity = 0.44
	_foundry_aqueduct_probe.max_distance = 0.0
	_foundry_aqueduct_probe.cull_mask = 1048575 & ~(1 << 1)
	_foundry_aqueduct_probe.visible = false
	add_child(_foundry_aqueduct_probe)

	_foundry_overlook_probe = ReflectionProbe.new()
	_foundry_overlook_probe.name = "FoundryOverlookProbe3D"
	_foundry_overlook_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_foundry_overlook_probe.box_projection = true
	_foundry_overlook_probe.interior = false
	_foundry_overlook_probe.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
	_foundry_overlook_probe.intensity = 0.42
	_foundry_overlook_probe.max_distance = 0.0
	_foundry_overlook_probe.cull_mask = 1048575 & ~(1 << 1)
	_foundry_overlook_probe.visible = false
	add_child(_foundry_overlook_probe)

	# 6. Preset-Scaled Shared-World3D Portrait Backdrop Camera (64x64 PERFORMANCE / 128x128 CRISP & CINEMATIC; f/2.0 optical hex bokeh behind hero shoulders)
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
	_sync_portrait_backdrop_preset()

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

	# Secondary Ambient Motes Batch: Cool pale-cyan/gold drifting dust motes for secret grotto & aqueduct shafts (0 extra MeshInstance3Ds!)
	_grotto_mote_mat = StandardMaterial3D.new()
	_grotto_mote_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_grotto_mote_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_grotto_mote_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_grotto_mote_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_grotto_mote_mat.billboard_keep_scale = true
	_grotto_mote_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_grotto_mote_mat.vertex_color_use_as_albedo = true
	if m != null and m.light_tex != null:
		_grotto_mote_mat.albedo_texture = m.light_tex
	_grotto_mote_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.72)
	var mm_gm := MultiMesh.new()
	mm_gm.transform_format = MultiMesh.TRANSFORM_3D
	mm_gm.use_colors = true
	mm_gm.mesh = m_mesh
	mm_gm.instance_count = GROTTO_MOTE_COUNT
	mm_gm.visible_instance_count = 0
	_grotto_mote_mmi = MultiMeshInstance3D.new()
	_grotto_mote_mmi.name = "FoundryGrottoMotesMM3D"
	_grotto_mote_mmi.multimesh = mm_gm
	_grotto_mote_mmi.material_override = _grotto_mote_mat
	_grotto_mote_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grotto_mote_mmi.layers = 2
	_grotto_mote_mmi.visible = false
	_grotto_mote_mmi.custom_aabb = AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 80.0, 400.0))
	_ambient_motes_3d.add_child(_grotto_mote_mmi)
	_grotto_mote_entries.clear()
	for gi_idx in range(GROTTO_MOTE_COUNT):
		var g_sc: float = 0.42 + fmod(float(gi_idx) * 0.31, 0.68)
		var g_col: Color = Color(0.58, 0.90, 1.08, 0.70) if (gi_idx % 3 != 2) else Color(1.06, 0.92, 0.62, 0.62)
		mm_gm.set_instance_transform(gi_idx, Transform3D(Basis.from_scale(Vector3(g_sc, g_sc, g_sc)), Vector3.ZERO))
		mm_gm.set_instance_color(gi_idx, g_col)
		_grotto_mote_entries.append({
			"idx": gi_idx,
			"phase": float(gi_idx) * 1.71,
			"speed": 0.28 + fmod(float(gi_idx) * 0.23, 0.38),
			"base_sc": g_sc,
			"rx": 1.1 + fmod(float(gi_idx) * 0.53, 2.2),
			"rz": 1.0 + fmod(float(gi_idx) * 0.41, 2.0),
			"ry": 0.45 + fmod(float(gi_idx) * 0.37, 2.2),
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

	# 2b-3. Batched Auxiliary Reticles (3 chain impact rings [0..2], kick tip [3], armed spell ring [4]) -> 1 MultiMeshInstance3D (-5 MIs!)
	_spell_mat = StandardMaterial3D.new()
	_spell_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spell_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_spell_mat.albedo_color = Color(0.42, 0.85, 1.0, 0.78)
	_aux_reticles_mat = null
	if _kick_tip_mat != null and _kick_tip_mat.shader != null:
		_aux_reticles_mat = ShaderMaterial.new()
		_aux_reticles_mat.shader = _kick_tip_mat.shader
		_aux_reticles_mat.set_shader_parameter("use_instance_data", true)
	var aux_q := QuadMesh.new()
	aux_q.size = Vector2(1.0, 1.0)
	var aux_mm := MultiMesh.new()
	aux_mm.transform_format = MultiMesh.TRANSFORM_3D
	aux_mm.use_colors = true
	aux_mm.use_custom_data = true
	aux_mm.mesh = aux_q
	aux_mm.instance_count = 5
	var hide_ret_xf := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0.0, -999.0, 0.0))
	for ai_r in range(5):
		aux_mm.set_instance_transform(ai_r, hide_ret_xf)
		aux_mm.set_instance_color(ai_r, Color(0.0, 0.0, 0.0, 0.0))
		aux_mm.set_instance_custom_data(ai_r, Color(0.0, 0.0, 0.0, 0.0))
	_aux_reticles_mmi = MultiMeshInstance3D.new()
	_aux_reticles_mmi.name = "AuxReticlesMM3D"
	_aux_reticles_mmi.multimesh = aux_mm
	_aux_reticles_mmi.material_override = _aux_reticles_mat if _aux_reticles_mat != null else _kick_mat
	_aux_reticles_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aux_reticles_mmi.layers = 1
	_aux_reticles_mmi.visibility_range_end = 0.0
	_aux_reticles_mmi.extra_cull_margin = 64.0
	_aux_reticles_mmi.visible = false
	reticle_root.add_child(_aux_reticles_mmi)
	_kick_tip_visible = false
	_kick_tip_pos = Vector3.ZERO

func _build_2d_overlay() -> void:
	# Subtle Foreground Silhouette Parallax Framing (strictly outer top/bottom 8%, below MicroHUD, HUD & AudioAuditionUI!)
	_build_fore_frame()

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

func _load_foundry_glb_mesh(path: String) -> Mesh:
	if _foundry_glb_meshes.has(path):
		return _foundry_glb_meshes[path] as Mesh
	var mesh_res: Mesh = _extract_glb_mesh(path)
	_foundry_glb_meshes[path] = mesh_res
	return mesh_res

func _apply_foundry_slot_mats(mi: MeshInstance3D, slot_map: Dictionary, index_fallback: Array = []) -> void:
	if mi == null or mi.mesh == null:
		return
	mi.material_override = null
	var sc: int = mi.mesh.get_surface_count()
	for si in range(sc):
		var sname: String = mi.mesh.surface_get_name(si).strip_edges().to_lower()
		var orig_m: Material = mi.mesh.surface_get_material(si)
		if sname == "" and orig_m != null:
			sname = orig_m.resource_name.strip_edges().to_lower()
		var chosen: Material = null
		if sname != "" and slot_map.has(sname) and slot_map[sname] is Material:
			chosen = slot_map[sname] as Material
		elif sname != "":
			for sk in slot_map.keys():
				var sk_s: String = str(sk).to_lower()
				if sname.contains(sk_s) and slot_map[sk] is Material:
					chosen = slot_map[sk] as Material
					break
		if chosen == null and si < index_fallback.size() and index_fallback[si] is Material:
			chosen = index_fallback[si] as Material
		if chosen != null:
			if chosen is StandardMaterial3D:
				(chosen as StandardMaterial3D).vertex_color_use_as_albedo = false
			mi.set_surface_override_material(si, chosen)

func _get_foundry_basalt_mat() -> Material:
	if _mats.has("foundry_basalt_stone") and _mats["foundry_basalt_stone"] is Material:
		return _mats["foundry_basalt_stone"] as Material
	var mat_out: Material = null
	if _grounded_pbr_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = _grounded_pbr_shader
		sm.set_shader_parameter("albedo_color", Color(0.20, 0.18, 0.18, 1.0))
		sm.set_shader_parameter("has_albedo_tex", false)
		sm.set_shader_parameter("has_normal_tex", false)
		sm.set_shader_parameter("has_rough_tex", false)
		sm.set_shader_parameter("has_metal_tex", false)
		sm.set_shader_parameter("use_ao_tex", false)
		sm.set_shader_parameter("roughness_val", 0.88)
		sm.set_shader_parameter("metallic_val", 0.08)
		sm.set_shader_parameter("grime_tint", Color(0.04, 0.036, 0.038))
		sm.set_shader_parameter("grime_strength", 0.28)
		sm.set_shader_parameter("use_world_base_y", false)
		sm.set_shader_parameter("base_world_y", 0.0)
		sm.set_shader_parameter("rim_strength", 0.14)
		sm.set_shader_parameter("rim_color", Color(0.96, 0.54, 0.22))
		sm.set_shader_parameter("has_vcol_wear", true)
		sm.set_shader_parameter("gi_strength", 0.0)
		mat_out = sm
	else:
		var std := StandardMaterial3D.new()
		std.albedo_color = Color(0.20, 0.18, 0.18)
		std.roughness = 0.88
		std.metallic = 0.08
		std.vertex_color_use_as_albedo = false
		mat_out = std
	_mats["foundry_basalt_stone"] = mat_out
	return mat_out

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
	for fb_preload in ["BLAST_SMOKE", "SHOCK_DUST", "EXPLOSION", "FIRE_LOOP", "FIRE_FLUID", "SPLASH", "SMOKE"]:
		_get_flipbook_tex(fb_preload)
	_get_flipbook_6way_maps("BLAST_SMOKE")
	_get_flipbook_6way_maps("SHOCK_DUST")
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
	# Lightweight additive arc-only shader for ElectrifiedWater3D (NO screen_tex, NO depth_tex -> zero double-refraction!)
	var sh_water_elec := Shader.new()
	sh_water_elec.code = """shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, fog_disabled;

uniform sampler2D fov_tex : filter_linear, repeat_disable;
uniform sampler2D liquid_tex : filter_linear, repeat_disable;
uniform vec2 map_size_3d = vec2(88.0, 56.0);
uniform float pan_reveal : hint_range(0.0, 1.0) = 0.0;
uniform float electrified : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;

float hash11_e(float n) {
	return fract(sin(n * 127.1 + 311.7) * 43758.5453123);
}

float hash21_e(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

// True piecewise-linear 1D polyline (straight crisp segments joined at sharp angular lightning kinks, 0 pow/exp!)
float poly_jag(float x, float seed) {
	float i = floor(x);
	float f = fract(x);
	return mix(hash11_e(i + seed), hash11_e(i + 1.0 + seed), f) * 2.0 - 1.0;
}

float bolt_path(float u, float seed) {
	return poly_jag(u * 1.15, seed) * 0.56
	     + poly_jag(u * 2.85, seed + 37.3) * 0.27
	     + poly_jag(u * 6.40, seed + 91.7) * 0.12;
}

// Evaluates one sparse rotated layer of forked jagged lightning bolts in world-space meters.
// Returns vec2(core_intensity, halo_intensity).
vec2 eval_bolt_layer(vec2 p, vec2 dir, float spacing, float seg_len, float seed, float tk, float thresh, float width_k) {
	vec2 perp = vec2(-dir.y, dir.x);
	float u = dot(p, dir) + seed * 2.7;
	float v = dot(p, perp) - seed * 1.9;
	float lane = floor(v / spacing);
	float v_loc = (v - (lane + 0.5) * spacing);
	// Stagger segment phase per lane so arcs never align on parallel rows
	float u_off = u + hash11_e(lane * 13.7 + seed + tk * 0.37) * seg_len;
	float seg = floor(u_off / seg_len);
	float seg_u = u_off - seg * seg_len;
	float seg_f = seg_u / seg_len;

	float r_act = hash21_e(vec2(lane * 19.3 + seg * 5.7, tk * 1.31 + seed));
	if (r_act < thresh) {
		return vec2(0.0);
	}
	float active_amp = clamp((r_act - thresh) / max(1.0 - thresh, 0.08), 0.0, 1.0);
	float flick = (0.58 + 0.42 * active_amp) * (0.72 + 0.28 * hash21_e(vec2(tk * 3.7, lane + seg * 11.0 + seed)));

	// Smooth pointed start/end taper (no hard cell cuts)
	float taper = smoothstep(0.02, 0.20, seg_f) * (1.0 - smoothstep(0.80, 0.98, seg_f));
	float p_seed = lane * 53.1 + seg * 17.9 + seed * 7.3 + tk * 23.4;
	float max_amp = spacing * 0.26;
	float c_v = bolt_path(seg_u * 0.78, p_seed) * max_amp * (0.55 + 0.45 * taper);
	float d_main = abs(v_loc - c_v);

	float cw = (0.016 + 0.012 * taper) * width_k;
	float hw = (0.14 + 0.12 * taper) * width_k;
	float core_m = (1.0 - smoothstep(cw * 0.35, cw, d_main)) * taper;
	float hm = 1.0 - smoothstep(cw * 0.45, hw, d_main);
	float halo_m = (hm * hm * hm) * taper;
	float im = 1.0 - smoothstep(cw * 0.35, hw * 0.34, d_main);
	float inner_m = (im * im) * taper;

	// Primary forked side-branch sprouting cleanly off the main bolt spine
	float f1_pos = (0.24 + 0.32 * hash11_e(p_seed + 4.1)) * seg_len;
	float f1_len = (0.24 + 0.22 * hash11_e(p_seed + 8.7)) * seg_len;
	float f1_side = (hash11_e(p_seed + 12.3) > 0.5) ? 1.0 : -1.0;
	float du1 = seg_u - f1_pos;
	float b1_core = 0.0;
	float b1_halo = 0.0;
	if (du1 > 0.0 && du1 < f1_len) {
		float b1_f = du1 / f1_len;
		float b1_tap = smoothstep(0.0, 0.06, b1_f) * (1.0 - smoothstep(0.55, 1.0, b1_f));
		float f1_nf = f1_pos / seg_len;
		float f1_sp_tap = smoothstep(0.02, 0.20, f1_nf) * (1.0 - smoothstep(0.80, 0.98, f1_nf));
		float f1_base = bolt_path(f1_pos * 0.78, p_seed) * max_amp * (0.55 + 0.45 * f1_sp_tap);
		float b1_v = f1_base + f1_side * du1 * 0.58 + bolt_path(du1 * 1.45, p_seed + 61.2) * 0.22 * smoothstep(0.0, 0.16, b1_f);
		float b1_edge = 1.0 - smoothstep(spacing * 0.38, spacing * 0.47, abs(b1_v));
		float d_b1 = abs(v_loc - b1_v);
		float bcw = cw * 0.72 * (0.45 + 0.55 * b1_tap);
		float bhw = hw * 0.65 * (0.45 + 0.55 * b1_tap);
		b1_core = (1.0 - smoothstep(bcw * 0.3, bcw, d_b1)) * b1_tap * b1_edge * 0.85;
		float bh1 = 1.0 - smoothstep(bcw * 0.4, bhw, d_b1);
		b1_halo = (bh1 * bh1 * bh1) * b1_tap * b1_edge * 0.78;
	}

	// Secondary opposite micro-fork further along the bolt
	float f2_pos = (0.50 + 0.24 * hash11_e(p_seed + 19.5)) * seg_len;
	float f2_len = (0.16 + 0.16 * hash11_e(p_seed + 25.1)) * seg_len;
	float f2_side = -f1_side;
	float du2 = seg_u - f2_pos;
	float b2_core = 0.0;
	float b2_halo = 0.0;
	if (du2 > 0.0 && du2 < f2_len && hash11_e(p_seed + 31.4) > 0.32) {
		float b2_f = du2 / f2_len;
		float b2_tap = smoothstep(0.0, 0.06, b2_f) * (1.0 - smoothstep(0.50, 1.0, b2_f));
		float f2_nf = f2_pos / seg_len;
		float f2_sp_tap = smoothstep(0.02, 0.20, f2_nf) * (1.0 - smoothstep(0.80, 0.98, f2_nf));
		float f2_base = bolt_path(f2_pos * 0.78, p_seed) * max_amp * (0.55 + 0.45 * f2_sp_tap);
		float b2_v = f2_base + f2_side * du2 * 0.66 + bolt_path(du2 * 1.90, p_seed + 109.7) * 0.16 * smoothstep(0.0, 0.16, b2_f);
		float b2_edge = 1.0 - smoothstep(spacing * 0.38, spacing * 0.47, abs(b2_v));
		float d_b2 = abs(v_loc - b2_v);
		float bcw2 = cw * 0.56 * (0.45 + 0.55 * b2_tap);
		float bhw2 = hw * 0.50 * (0.45 + 0.55 * b2_tap);
		b2_core = (1.0 - smoothstep(bcw2 * 0.3, bcw2, d_b2)) * b2_tap * b2_edge * 0.72;
		float bh2 = 1.0 - smoothstep(bcw2 * 0.4, bhw2, d_b2);
		b2_halo = (bh2 * bh2 * bh2) * b2_tap * b2_edge * 0.62;
	}

	float core_out = max(core_m, max(b1_core, b2_core)) * flick;
	float halo_out = max(halo_m + inner_m * 0.65, max(b1_halo, b2_halo)) * flick;
	return vec2(core_out, halo_out);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (electrified <= 0.02) {
		discard;
	}
	vec2 grid_uv = clamp(v_world_pos.xz / max(map_size_3d, vec2(1.0)), vec2(0.001), vec2(0.999));
	vec3 fov = texture(fov_tex, grid_uv).rgb;
	float vis = max(fov.r, pan_reveal);
	float expl = max(fov.g, vis);
	if (expl < 0.04) {
		discard;
	}
	float liq = texture(liquid_tex, grid_uv).r;
	float water_mask = smoothstep(0.32, 0.52, liq);
	if (water_mask < 0.01) {
		discard;
	}

	vec2 p = v_world_pos.xz;
	float t = TIME;
	float tk1 = floor(t * 11.0);
	float tk2 = floor(t * 15.0 + 4.3);
	float tk3 = floor(t * 19.0 + 9.7);

	// 3 sparse non-orthogonal rotated bolt layers (~90% dark calm water untouched!)
	vec2 l1 = eval_bolt_layer(p, vec2(0.951, 0.309), 3.6, 5.2, 1.3, tk1, 0.44, 1.08);
	vec2 l2 = eval_bolt_layer(p, vec2(0.755, -0.656), 4.1, 4.6, 5.7, tk2, 0.52, 0.96);
	vec2 l3 = eval_bolt_layer(p, vec2(0.276, 0.961), 4.8, 3.8, 11.1, tk3, 0.62, 0.80);

	float core_sum = max(l1.x, max(l2.x * 0.92, l3.x * 0.78));
	float halo_sum = clamp(l1.y + l2.y * 0.90 + l3.y * 0.72, 0.0, 1.35);
	float cross_snap = clamp((l1.y * l2.y + l2.y * l3.y + l1.y * l3.y) * 2.4, 0.0, 1.0);

	// Sparse flickering pinpoint micro-crackles dancing near active arcs
	vec2 cp = vec2(p.x * 0.86 - p.y * 0.51, p.x * 0.51 + p.y * 0.86) * 2.1;
	vec2 ci = floor(cp);
	vec2 cf = fract(cp);
	float tk_p = floor(t * 24.0 + 2.1);
	vec2 pt = vec2(0.15 + 0.70 * hash21_e(ci + tk_p * 0.17), 0.15 + 0.70 * hash21_e(ci + tk_p * 0.31 + 7.4));
	float pop_on = step(0.89, hash21_e(ci + tk_p * 0.47 + 1.9));
	float pop_d = length(cf - pt);
	float pop = (1.0 - smoothstep(0.012, 0.055, pop_d)) * pop_on * (0.28 + 0.72 * clamp(halo_sum * 1.4, 0.0, 1.0));

	// Subtle flickering micro-sparks along wet shoreline edge
	float shore = smoothstep(0.32, 0.41, liq) * (1.0 - smoothstep(0.45, 0.56, liq));
	float sh_n = hash21_e(vec2(floor(p.x * 3.5 + p.y * 2.7), tk_p * 0.73));
	float sh_pin = 1.0 - smoothstep(0.02, 0.14, abs(poly_jag(p.x * 2.6 - p.y * 3.1, tk2 * 5.1)));
	float shore_snap = shore * sh_pin * step(0.76, sh_n) * 0.75;

	float vis_mult = mix(0.22, 1.0, smoothstep(0.05, 0.65, vis));
	vec3 col = vec3(0.008, 0.030, 0.095) * clamp(halo_sum * 0.65, 0.0, 1.0);
	col += vec3(0.08, 0.38, 1.0) * clamp(halo_sum * 1.15 + pop * 0.55 + shore_snap * 0.55, 0.0, 1.25);
	col += vec3(0.72, 0.95, 1.0) * clamp(core_sum * 0.92 + cross_snap * 0.55 + pop * 0.72 + shore_snap * 0.62, 0.0, 0.94);

	// Hue-preserving peak clamp so additive arcs stay vivid cobalt/cyan-white (0% blown white!)
	float peak = max(col.r, max(col.g, col.b));
	if (peak > 0.94) {
		col *= 0.94 / peak;
	}
	col *= clamp(electrified, 0.0, 1.0) * water_mask * vis_mult;
	if (max(col.r, max(col.g, col.b)) < 0.004) {
		discard;
	}
	ALBEDO = col;
	ALPHA = 1.0;
}
"""
	var m_water_elec := ShaderMaterial.new()
	m_water_elec.shader = sh_water_elec
	m_water_elec.render_priority = 3
	m_water_elec.set_shader_parameter("fov_tex", _fov_tex)
	m_water_elec.set_shader_parameter("liquid_tex", _liquid_tex)
	m_water_elec.set_shader_parameter("electrified", 0.0)
	_mats["water_electrified"] = m_water_elec
	_fov_shader_mats.append(m_water_elec)
	_liquid_shader_mats.append(m_water_elec)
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

	var m_fire_furn := ShaderMaterial.new()
	m_fire_furn.shader = sh_fire
	m_fire_furn.render_priority = 3
	if fire_fluid_tex != null:
		m_fire_furn.set_shader_parameter("fluid_tex", fire_fluid_tex)
	m_fire_furn.set_shader_parameter("speed", 1.44)
	m_fire_furn.set_shader_parameter("hdr_intensity", 0.96)
	m_fire_furn.set_shader_parameter("soft_depth", 0.08)
	m_fire_furn.set_shader_parameter("billboard_y", 0.0)
	m_fire_furn.set_shader_parameter("cam_tilt", 0.0)
	m_fire_furn.set_shader_parameter("alpha_mult", 1.04)
	m_fire_furn.set_shader_parameter("smoke_mode", 0.0)
	m_fire_furn.set_shader_parameter("multi_tongue", 1.0)
	m_fire_furn.set_shader_parameter("arch_clip", 1.0)
	m_fire_furn.set_shader_parameter("bellows_boost", 0.4)
	m_fire_furn.set_shader_parameter("tint_color", Color(1.0, 0.92, 0.80))
	_mats["fire_furnace"] = m_fire_furn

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
	m_godray_cool.set_shader_parameter("ray_color", Color(0.50, 0.80, 1.0, 0.18))
	_mats["godray_cool"] = m_godray_cool
	var m_godray_crimson := ShaderMaterial.new()
	m_godray_crimson.shader = sh_godray
	m_godray_crimson.set_shader_parameter("ray_color", Color(1.0, 0.44, 0.34, 0.16))
	_mats["godray_crimson"] = m_godray_crimson
	var m_godray_slate := ShaderMaterial.new()
	m_godray_slate.shader = sh_godray
	m_godray_slate.set_shader_parameter("ray_color", Color(0.46, 0.68, 0.94, 0.19))
	_mats["godray_slate"] = m_godray_slate
	var m_godray_amethyst: ShaderMaterial = m_godray.duplicate() as ShaderMaterial
	if m_godray_amethyst == null:
		m_godray_amethyst = ShaderMaterial.new()
		m_godray_amethyst.shader = sh_godray
	m_godray_amethyst.set_shader_parameter("ray_color", Color(0.56, 0.64, 0.88, 0.14))
	m_godray_amethyst.set_shader_parameter("ray_intensity", 0.72)
	m_godray_amethyst.set_shader_parameter("depth_softness", 1.35)
	_mats["godray_amethyst"] = m_godray_amethyst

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
	var jlut_init: Texture2D = AAAVisualAssets.get_voronoi_jitter_lut()
	if jlut_init != null:
		m_abyss.set_shader_parameter("jitter_lut", jlut_init)
		m_abyss.set_shader_parameter("has_jitter_lut", true)
	_mats["abyss"] = m_abyss

	# Soft Gaussian Contact Shadow Decal (rich occluded boot-contact core grounding every hero, enemy & prop!)
	var sh_cshad := load("res://shaders/diorama_3d_contact_shadow.gdshader") as Shader
	var m_cshad := ShaderMaterial.new()
	m_cshad.shader = sh_cshad
	m_cshad.set_shader_parameter("shadow_color", Vector3(0.004, 0.006, 0.014))
	m_cshad.set_shader_parameter("shadow_opacity", 0.92)
	m_cshad.set_shader_parameter("softness", 2.65)
	m_cshad.set_shader_parameter("core_strength", 0.70)
	m_cshad.set_shader_parameter("halo_strength", 0.38)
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
	if ResourceLoader.exists("res://shaders/diorama_3d_attack_telegraph.gdshader"):
		_attack_tele_shader = load("res://shaders/diorama_3d_attack_telegraph.gdshader") as Shader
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
	if ResourceLoader.exists("res://shaders/diorama_3d_heat_shimmer.gdshader"):
		_heat_shimmer_shader = load("res://shaders/diorama_3d_heat_shimmer.gdshader") as Shader
		if _heat_shimmer_shader != null:
			_heat_shimmer_mat = ShaderMaterial.new()
			_heat_shimmer_mat.shader = _heat_shimmer_shader
			_heat_shimmer_mat.render_priority = 5
			_heat_shimmer_mat.set_shader_parameter("intensity", 0.32)
			_heat_shimmer_mat.set_shader_parameter("billboard_mode", 1.0)
			_heat_shimmer_mat.set_shader_parameter("speed", 1.35)
			_heat_shimmer_mat.set_shader_parameter("warp_scale", 0.0045)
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
	_spark_mesh.size = Vector3(0.022, 0.022, 0.30)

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

	# Dedicated cool camera-facing wispy aerosol spray mist for non-molten SCENIC_WATERFALL plunges (max_alpha <= 0.34, zero opaque cotton balls!)
	var m_wf_mist_cool := ShaderMaterial.new()
	m_wf_mist_cool.shader = _get_waterfall_mist_shader()
	m_wf_mist_cool.render_priority = 5
	m_wf_mist_cool.set_shader_parameter("core_color", Color(0.66, 0.78, 0.86))
	m_wf_mist_cool.set_shader_parameter("rim_color", Color(0.32, 0.46, 0.58))
	m_wf_mist_cool.set_shader_parameter("shadow_color", Color(0.14, 0.22, 0.32))
	m_wf_mist_cool.set_shader_parameter("density", 0.22)
	m_wf_mist_cool.set_shader_parameter("max_alpha", 0.28)
	m_wf_mist_cool.set_shader_parameter("glow_boost", 0.02)
	m_wf_mist_cool.set_shader_parameter("soft_depth", 0.90)
	m_wf_mist_cool.set_shader_parameter("swirl_speed", 1.35)
	m_wf_mist_cool.set_shader_parameter("rise_speed", 0.52)
	m_wf_mist_cool.set_shader_parameter("billboard_tilt", 1.0)
	m_wf_mist_cool.set_shader_parameter("warm_light_energy", 0.0)
	_mats["waterfall_mist_cool"] = m_wf_mist_cool

	# Preload & cache all Pillar #2 sculpted Gothic architectural & CC0 dressing meshes for MultiMesh GPU instancing!
	_init_arch_meshes()

func _get_waterfall_mist_shader() -> Shader:
	if _mats.has("_sh_waterfall_mist_cool") and _mats["_sh_waterfall_mist_cool"] is Shader:
		return _mats["_sh_waterfall_mist_cool"] as Shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;
uniform vec4 core_color : source_color = vec4(0.66, 0.78, 0.86, 1.0);
uniform vec4 rim_color : source_color = vec4(0.32, 0.46, 0.58, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.14, 0.22, 0.32, 1.0);
uniform float density : hint_range(0.0, 1.0) = 0.22;
uniform float max_alpha : hint_range(0.0, 0.34) = 0.28;
uniform float glow_boost : hint_range(0.0, 1.0) = 0.02;
uniform float soft_depth : hint_range(0.05, 3.0) = 0.90;
uniform float swirl_speed : hint_range(0.0, 4.0) = 1.35;
uniform float rise_speed : hint_range(0.0, 3.0) = 0.52;
uniform float billboard_tilt : hint_range(0.0, 1.0) = 1.0;
uniform float warm_light_energy : hint_range(0.0, 4.0) = 0.0;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}
void vertex() {
	if (billboard_tilt > 0.5) {
		vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), max(0.001, length(MODEL_MATRIX[2].xyz)));
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(normalize(INV_VIEW_MATRIX[0].xyz) * sc.x, 0.0),
			vec4(normalize(INV_VIEW_MATRIX[1].xyz) * sc.y, 0.0),
			vec4(normalize(INV_VIEW_MATRIX[2].xyz) * sc.z, 0.0),
			MODEL_MATRIX[3]
		);
	}
}
void fragment() {
	vec2 p = UV * 2.0 - vec2(1.0);
	float rad = length(p * vec2(0.92, 1.08));
	float env_mask = smoothstep(1.0, 0.18, rad);
	float t = TIME * swirl_speed;
	vec2 q = UV * vec2(3.2, 2.6) + vec2(sin(t * 0.28) * 0.18, t * rise_speed * 0.55);
	float n1 = vnoise(q);
	float n2 = vnoise(q * 2.15 + vec2(n1 * 1.35 - t * 0.22, n1 * 0.85 + t * 0.36));
	float n3 = vnoise(q * 4.60 - vec2(n2 * 1.10, t * 0.64));
	float wisp = n1 * 0.44 + n2 * 0.34 + n3 * 0.22;
	float tendril = smoothstep(0.30, 0.86, wisp) * (0.55 + 0.45 * sin((UV.x * 5.4 + wisp * 3.2) + t * 0.6));
	float aerosol = env_mask * mix(smoothstep(0.24, 0.82, wisp), tendril, 0.52);

	float raw_d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 upos = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw_d, 1.0);
	float scene_z = -upos.z / max(0.0001, upos.w);
	float frag_z = -VERTEX.z;
	float depth_fade = clamp((scene_z - frag_z) / max(0.08, soft_depth), 0.0, 1.0);

	vec3 col = mix(shadow_color.rgb, rim_color.rgb, smoothstep(0.18, 0.62, wisp));
	col = mix(col, core_color.rgb, smoothstep(0.54, 0.94, wisp) * (1.0 - rad * 0.45));
	col += core_color.rgb * (glow_boost + warm_light_energy * 0.04);
	ALBEDO = clamp(col, vec3(0.0), vec3(0.88));
	ALPHA = min(aerosol * density * 1.35 * depth_fade, min(max_alpha, 0.34));
}
"""
	_mats["_sh_waterfall_mist_cool"] = sh
	return sh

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
	_update_fore_frame_visibility()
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

func _sync_portrait_backdrop_preset() -> void:
	if _portrait_bg_vp == null or not is_instance_valid(_portrait_bg_vp) or _portrait_bg_cam == null or not is_instance_valid(_portrait_bg_cam):
		return
	var target_sz := Vector2i(64, 64)
	var target_far: float = 8.0
	var target_lod: float = 8.0
	if atmosphere_preset == "CRISP":
		target_sz = Vector2i(128, 128)
		target_far = 12.0
		target_lod = 4.0
	elif atmosphere_preset == "CINEMATIC":
		target_sz = Vector2i(128, 128)
		target_far = 14.0
		target_lod = 4.0
	var changed: bool = (
		_portrait_bg_vp.size != target_sz
		or not is_equal_approx(_portrait_bg_cam.far, target_far)
		or not is_equal_approx(_portrait_bg_vp.mesh_lod_threshold, target_lod)
	)
	_portrait_bg_vp.size = target_sz
	_portrait_bg_vp.mesh_lod_threshold = target_lod
	_portrait_bg_cam.far = target_far
	if changed and active:
		_portrait_bg_bound = false
		_portrait_bg_accum = 0.0
		if m == null or not bool(m.get("painted_portraits_enabled")):
			_portrait_bg_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		else:
			_portrait_bg_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

func set_atmosphere_preset(preset: String) -> void:
	if preset not in ATMOSPHERE_PRESETS:
		preset = "CINEMATIC"
	atmosphere_preset = preset
	_sync_world_visual_uniforms()
	_sync_vignette_static_uniforms()
	_update_fore_frame_visibility()
	_sync_portrait_backdrop_preset()
	_heat_shimmer_last_mask = -1
	_sync_heat_shimmer_visibility()
	_sync_overlook_banner_visibility()
	if _outer_siege != null and is_instance_valid(_outer_siege) and _outer_siege.has_method("set_quality_flags"):
		var rm_f: bool = bool(m.get("reduced_motion_enabled")) if (m != null and is_instance_valid(m)) else false
		_outer_siege.call("set_quality_flags", atmosphere_preset == "PERFORMANCE", rm_f)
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
					ibl.set_shader_parameter("sky_top_color", Color(0.11, 0.14, 0.20))
					ibl.set_shader_parameter("sky_horizon_color", Color(0.28, 0.33, 0.42))
					ibl.set_shader_parameter("ground_horizon_color", Color(0.76, 0.29, 0.08))
					ibl.set_shader_parameter("ground_bottom_color", Color(0.32, 0.09, 0.03))
					ibl.set_shader_parameter("key_dir", kd_sky)
					ibl.set_shader_parameter("key_color", kc_sky)
					ibl.set_shader_parameter("key_energy", 1.20)
					ibl.set_shader_parameter("bounce_color", Color(1.0, 0.46, 0.14))
					ibl.set_shader_parameter("bounce_energy", 1.60)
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
			var hdr_tex: Texture2D = _get_chapter_env_hdr(chap)
			if hdr_tex != null:
				ibl.set_shader_parameter("env_panorama", hdr_tex)
				ibl.set_shader_parameter("env_pano_blend", 0.58)
				ibl.set_shader_parameter("env_pano_exposure", 0.96 if chap >= 5 else 0.85)
			else:
				ibl.set_shader_parameter("env_pano_blend", 0.0)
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

		# Diablo IV Chiaroscuro Cathedral Ambient — HDRI sky-driven architectural bounce with desaturated shadow floor (avoids black crush!)
		var amb_raw := Color(clampf(b_amb.r * 0.56, 0.16, 0.42), clampf(b_amb.g * 0.58, 0.16, 0.44), clampf(b_amb.b * 0.68, 0.18, 0.52))
		var amb_l: float = amb_raw.r * 0.2126 + amb_raw.g * 0.7152 + amb_raw.b * 0.0722
		var amb_base: Color = amb_raw.lerp(Color(amb_l, amb_l, amb_l), 0.58)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_color = amb_base.lerp(Color(0.24, 0.30, 0.42), 0.35) if chap >= 5 else amb_base
		env.ambient_light_energy = 0.33 if chap >= 5 else 0.34
		env.ambient_light_sky_contribution = 0.60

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
		env.ssao_intensity = 1.65
		env.ssao_power = 1.45
		env.ssao_detail = 0.0
		env.ssao_light_affect = 0.24

		# Forward+ Volumetric Fog (Ch. V-VI smoky ember-lit anisotropy=0.76; Abbey cool cathedral air!)
		var use_vfog: bool = (atmosphere_preset == "CINEMATIC")
		env.volumetric_fog_enabled = use_vfog
		env.volumetric_fog_density = 0.013 if chap >= 5 else (0.016 if chap in [2, 3] else 0.014)
		if chap >= 5:
			env.volumetric_fog_albedo = Color(0.36, 0.42, 0.52)
			env.volumetric_fog_emission = Color(0.24, 0.09, 0.02)
			env.volumetric_fog_emission_energy = 0.055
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
		env.tonemap_exposure = 1.20 if chap >= 5 else 1.22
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
		env.adjustment_brightness = 1.00 if chap >= 5 else 1.02
		env.adjustment_contrast = 1.08 if chap >= 5 else (1.03 if chap_lut != null else 1.06)
		env.adjustment_saturation = 0.88 if chap_lut != null else 0.90
		env.adjustment_color_correction = chap_lut

		# Native 100% 1280x720: TAA + CAS in CINEMATIC (benchmarked on Iris Xe), FXAA in CRISP, OFF in PERFORMANCE
		if vp != null:
			vp.positional_shadow_atlas_size = 0
			vp.mesh_lod_threshold = 3.5
			if atmosphere_preset == "CINEMATIC":
				vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				vp.scaling_3d_scale = 1.0
				vp.use_taa = _cinematic_use_taa
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if _cinematic_use_taa else Viewport.SCREEN_SPACE_AA_FXAA
			elif atmosphere_preset == "CRISP":
				vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				vp.scaling_3d_scale = 1.0
				vp.use_taa = false
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			else:
				vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				vp.scaling_3d_scale = 1.0
				vp.use_taa = false
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		_sync_vignette_static_uniforms()
		_living_env_base_fog_col = env.fog_light_color
		_living_env_base_vfog_em = env.volumetric_fog_emission
		_living_env_base_vfog_en = env.volumetric_fog_emission_energy
		_living_env_base_amb_col = env.ambient_light_color
		_living_env_base_exp = env.tonemap_exposure
		_living_env_base_valid = true
		_living_env_mood_applied = false
		_fp_env_base_fog_density = env.fog_density
		_fp_env_base_fog_height = env.fog_height
		_fp_env_base_fog_h_density = env.fog_height_density
		_fp_env_base_fog_sky_affect = env.fog_sky_affect
		_fp_env_base_vfog_density = env.volumetric_fog_density
		_fp_env_base_vfog_albedo = env.volumetric_fog_albedo
		_fp_env_base_hero_vfog_en = hero_lantern.light_volumetric_fog_energy if hero_lantern != null else 1.25
		_fp_env_base_ssao_detail = env.ssao_detail
		_fp_env_base_ssao_radius = env.ssao_radius
		_fp_env_base_valid = true
		_last_fp_vis_ots = -1.0
		_last_fp_vis_blend = -1.0
		if _living_act_idx != 1 or _living_act_blend_2 > 0.001 or _living_act_blend_3 > 0.001 or _act3_breath_t > 0.0:
			_apply_living_env_mood()
	else:
		_living_env_base_valid = false
		_living_env_mood_applied = false
		_fp_env_base_valid = false
		_last_fp_vis_ots = -1.0
		_last_fp_vis_blend = -1.0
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
	_cam_platform_dist = 0.0
	_cam_platform_pitch = 0.0
	_intro_focus_y_init = false
	_overstoke_fx_timer = 0.0
	_foundry_emergency_surge = false
	_bellows_phase_accum = 0.0
	_reset_slag_channel_wave_state()
	_lingering_steam_timer = 0.0
	_lingering_steam_accum = 0.0
	_crane_glide_active = false
	_crane_glide_done_for_floor = false
	_crane_glide_t = 0.0
	_last_pan_reveal = -1.0
	_last_surface_hash = -1
	_last_surface_quick_sig = -1
	_surface_hash_accum = 1.0
	_elec_water_hash = -1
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
	_init_gi_and_history()
	if diorama_history != null and diorama_history.has_method("clear"):
		diorama_history.call("clear")
	_door_open_cache.clear()
	_boulder_prev_wpos.clear()
	_hero_prev_wet_step_valid = false
	var map_sz_3d := Vector2(float(m.map_w) * TILE_3D, float(m.map_h) * TILE_3D)
	for sm in _fov_shader_mats:
		sm.set_shader_parameter("fov_tex", _fov_tex)
		sm.set_shader_parameter("map_size_3d", map_sz_3d)
	_sync_world_visual_uniforms()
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
	if _mats.has("water_electrified"):
		(_mats["water_electrified"] as ShaderMaterial).set_shader_parameter("electrified", 0.0)

	apply_biome(m.current_biome)
	_level_data = Builder.build_dungeon(m, level_root, _mats, true, clutter_root)
	_solid_decor_dirty = true
	_notify_wow_diorama_built()
	_ingest_cathedral_data()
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
	if _outer_siege != null and is_instance_valid(_outer_siege):
		if _outer_siege.has_method("cleanup"):
			_outer_siege.call("cleanup")
		if _outer_siege.get_parent() != null:
			_outer_siege.get_parent().remove_child(_outer_siege)
		_outer_siege.queue_free()
	_outer_siege = null
	if _is_flagship_foundry_map() and level_root != null and is_instance_valid(level_root):
		var os_n := FoundryOuterSiege3DScript.new()
		os_n.name = "FoundryOuterSiege3D"
		level_root.add_child(os_n)
		var rm_init: bool = bool(m.get("reduced_motion_enabled")) if (m != null and is_instance_valid(m)) else false
		os_n.setup(m, self, m.map_w, m.map_h, atmosphere_preset == "PERFORMANCE", rm_init)
		_outer_siege = os_n
	if m.obstacles_sys != null and obstacles_root != null:
		_seed_obstacle_pbr_mats()
		m.obstacles_sys.rebuild_3d_visuals(obstacles_root)
		Builder.refine_foundry_obstacles_3d(m, _mats)
	for molten_k in ["_cached_slag_channel_molten", "_cached_sluice_molten", "_cached_slag_weld_molten", "_fmat_foundry_medallions"]:
		var mm_v: Variant = _mats.get(molten_k)
		if mm_v is ShaderMaterial:
			var mm_s := mm_v as ShaderMaterial
			mm_s.set_shader_parameter("fov_tex", _fov_tex)
			mm_s.set_shader_parameter("map_size_3d", map_sz_3d)
			mm_s.set_shader_parameter("pan_reveal", _last_pan_reveal)
			if not _fov_shader_mats.has(mm_s):
				_fov_shader_mats.append(mm_s)
	_last_surface_sig = ""
	_last_surface_hash = -1
	_last_wf_sig = ""

	# Snap camera immediately to Hero home so there is zero frame-1 whip!
	var home_2d: Vector2 = m._get_hero_camera_home()
	var hx: float = home_2d.x * SCALE_2D_TO_3D
	var hz: float = home_2d.y * SCALE_2D_TO_3D
	var hy: float = sample_height_3d(m.player_ent.get("wpos", home_2d))
	_cam_focus_3d = Vector3(hx, hy, hz)
	_cam_dist = _zoom_to_cam_dist(m.cam.zoom.x if m.cam != null else 1.48)

	if active:
		_configure_world_environment(true)
		_mount_all_entities_3d()
		sync_fov_texture()
		sync_carpet_burn_texture()
		_suppress_gas_birth_puffs = true
		_sync_surfaces_3d()
		_suppress_gas_birth_puffs = false
		_sync_electrified_water_3d()
		_sync_waterfalls_3d()
		_c4_in_build_snap = true
		_update_camera_3d(1.0)
		_c4_in_build_snap = false
		if not _pso_warmup_done:
			_spawn_pso_warmup_quads()

	# Initial wall-occluded 2D GI solve & warm frame-0 furnace firebox sync + one-shot ReflectionProbe re-bake for the newly built floor
	var chap_gi: int = _current_chapter()
	if chap_gi >= 5:
		var bfs_init: Array = _level_data.get("blast_furnaces", [])
		var bf_ph0: float = float((bfs_init[0] as Dictionary).get("phase", 0.0)) if (not bfs_init.is_empty() and bfs_init[0] is Dictionary) else 0.0
		_bellows_phase_accum = fposmod(2.15 - bf_ph0, 2.6)
		_bellows_pulse = 0.78
	# Cache Foundry living mechanical refs (BellowsPaddlePivot, AbyssFlywheel_*, ShrineCrystalPivot, ValveWheelPivot, ExitBoltL/R, SlagCrustMesh, PistonPadMesh FoW) ONCE per rebuild!
	_reset_slag_channel_wave_state()
	_cache_foundry_living_nodes()
	_build_foundry_heat_shimmers()
	_build_foundry_flume_atmosphere()
	_rebuild_grotto_mote_anchors()
	_sync_dynamic_architecture_3d(0.0)
	if diorama_gi != null and diorama_gi.has_method("rebuild_from_main"):
		diorama_gi.call("rebuild_from_main", m, chap_gi, _bellows_pulse)
	_gi_dirty = false
	_gi_smooth_spill = false
	_gi_rebuild_accum = 0.0
	_sync_door_open_cache()
	_sync_world_visual_uniforms(chap_gi)
	_rebind_gi_on_mounted_actors_and_props(true)
	_update_floor_reflection_probe()
	_update_fore_frame_visibility()

func mark_arch_tile_dirty(p: Vector2i) -> void:
	_dirty_arch_tiles[p] = true
	mark_gi_dirty(true)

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

	# 9. Melee slash ribbon, diegetic telegraph & elemental fire / fire_bed shaders
	if _slash_shader != null and _slash_ribbon_mesh != null:
		var slm := ShaderMaterial.new()
		slm.shader = _slash_shader
		slm.set_shader_parameter("progress", 0.5)
		add_warm_mi.call(_slash_ribbon_mesh, slm)
	if _attack_tele_shader != null:
		var atm := ShaderMaterial.new()
		atm.shader = _attack_tele_shader
		atm.set_shader_parameter("urgency", 0.5)
		add_warm_mi.call(uq, atm)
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
			wmmi.name = "PsoWarmup_%s" % str(mmi_ref.name)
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
		_release_cathedral_vault_arch_gi()
		for ch in level_root.get_children():
			level_root.remove_child(ch)
			ch.queue_free()
		_level_data = Builder.build_dungeon(m, level_root, _mats, false, null)
		_level_data["dress_nodes"] = saved_dress
		_solid_decor_dirty = true
		_wow_plate_base_y.clear()
		_wow_plate_offset.clear()
		_wow_bellows_slams.clear()
		_wow_bellows_slam_start_x.clear()
		_notify_wow_diorama_built()
		_ingest_cathedral_data()
		_apply_4tone_godray_materials()
	_static_fov_vis_dirty = true
	sync_fov_texture()
	sync_carpet_burn_texture()
	if dirty_tiles.is_empty():
		_cache_foundry_living_nodes()
	_sync_dynamic_architecture_3d(0.0)
	mark_gi_dirty(true)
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
			_elec_water_hash = -1
			_surf_hash_water = -1
			_surf_hash_oil = -1
			_surf_hash_slick = -1
			_surf_hash_ice = -1
			_surf_hash_acid = -1
			_surf_hash_fire = -1

func invalidate_surface_cache() -> void:
	_last_surface_hash = -1
	_last_surface_quick_sig = -1
	_surface_hash_accum = 1.0
	_surf_hash_liquid_tex = -1
	_surf_hash_extra_tex = -1
	_elec_water_hash = -1
	_surf_hash_water = -1
	_surf_hash_oil = -1
	_surf_hash_slick = -1
	_surf_hash_ice = -1
	_surf_hash_acid = -1
	_surf_hash_fire = -1
	_surf_hash_gas = -1
	mark_gi_dirty(true)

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
	_clear_cathedral_data()
	if is_instance_valid(_fp_ceiling_root):
		_fp_ceiling_root.queue_free()
	_fp_ceiling_root = null
	_last_fp_vis_ots = -1.0
	_last_fp_vis_blend = -1.0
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
	_elec_water_mi = null
	_elec_water_hash = -1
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
	_elec_water_hash = -1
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
	_cam_platform_dist = 0.0
	_cam_platform_pitch = 0.0
	reset_visual_neuro_state()
	_enemy_hp_trails.clear()
	_foundry_furnace_positions.clear()
	_foundry_cascade_positions.clear()
	_foundry_chasm_anchor_positions.clear()
	for fx_c in _active_foundry_fx:
		var fm_c: Variant = fx_c.get("mat")
		if fm_c is ShaderMaterial:
			(fm_c as ShaderMaterial).set_shader_parameter("gi_tex", null)
	_active_foundry_fx.clear()
	_release_all_flume_foam_mats()
	_cam_peek_active = false
	_brute_charge_lanes.clear()
	_attack_tele_slots.clear()
	_overstoke_fx_timer = 0.0
	_foundry_emergency_surge = false
	_bellows_phase_accum = 0.0
	_reset_slag_channel_wave_state()
	for pm_old in _piston_pad_fov_mats:
		_fov_shader_mats.erase(pm_old)
	_piston_pad_fov_mats.clear()
	for sm_melt_c in _active_slag_melts:
		var mm_melt_c: Variant = sm_melt_c.get("mat")
		if mm_melt_c is ShaderMaterial:
			(mm_melt_c as ShaderMaterial).set_shader_parameter("fov_tex", null)
	_active_slag_melts.clear()
	_cached_bellows_paddles.clear()
	_cached_abyss_flywheels.clear()
	_cached_shrine_crystals.clear()
	_cached_valve_wheels.clear()
	_cached_slag_crusts.clear()
	_cached_exit_bolt_l = null
	_cached_exit_bolt_r = null
	_exit_bolt_l_anim = {"retracted": false, "start_x": -0.54, "target_x": -0.54, "t": 0.0, "dur": 0.45, "active": false}
	_exit_bolt_r_anim = {"retracted": false, "start_x": 0.54, "target_x": 0.54, "t": 0.0, "dur": 0.45, "active": false}
	_heat_shimmer_entries.clear()
	_heat_shimmer_mmi = null
	_heat_shimmer_last_mask = -1
	_release_all_foundry_ring_mats()
	_grotto_mote_anchors.clear()
	if _grotto_mote_mmi != null and _grotto_mote_mmi.multimesh != null:
		_grotto_mote_mmi.multimesh.visible_instance_count = 0
		_grotto_mote_mmi.visible = false
	_flume_plunge_rings.clear()
	_flume_plunge_mmi = null
	_flume_plunge_mat = null
	_flume_plunge_last_mask = -1
	if _flume_cliff_mist_mat != null:
		_flume_cliff_mist_mat.set_shader_parameter("smoke_vol_tex", null)
	_flume_cliff_mist_mat = null
	_flume_cliff_mist_mmi = null
	_flume_cliff_mists.clear()
	for gb_cl in _flume_glint_beacons:
		var gbm_cl: Variant = gb_cl.get("mat")
		if gbm_cl is StandardMaterial3D:
			(gbm_cl as StandardMaterial3D).albedo_texture = null
	_flume_glint_beacons.clear()
	_lingering_steam_timer = 0.0
	_lingering_steam_accum = 0.0
	_crane_glide_active = false
	_crane_glide_done_for_floor = false
	_crane_glide_t = 0.0
	if is_instance_valid(wow_vfx) and wow_vfx is Node:
		wow_vfx.clear_all()
	_reset_wow_state()
	if is_instance_valid(living_vfx) and living_vfx is Node:
		living_vfx.clear_all()
	_reset_living_state()
	_reset_campaign4_overlook_state()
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
	var amethyst_mat: Material = _mats.get("godray_amethyst") as Material
	var amethyst_rooms_v: Variant = _cat_data.get("amethyst_rooms", [])
	var amethyst_rooms: Array = (amethyst_rooms_v as Array) if (amethyst_rooms_v is Array) else []
	for gr_i in _level_data.get("godray_nodes", []):
		var gn: Variant = gr_i.get("node")
		if not is_instance_valid(gn) or not (gn is MeshInstance3D):
			continue
		var gn_mi := gn as MeshInstance3D
		var gp: Vector2i = gr_i.get("pos", Vector2i(-1, -1))
		if amethyst_mat != null:
			var is_amethyst: bool = (gn_mi.material_override == amethyst_mat)
			if not is_amethyst:
				for ar_v in amethyst_rooms:
					if ar_v is Rect2i and (ar_v as Rect2i).has_point(gp):
						is_amethyst = true
						break
			if is_amethyst:
				gn_mi.material_override = amethyst_mat
				continue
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
			gn_mi.material_override = chosen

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
	# Calm background stone saturation so shadows & floors sit in readable neutral charcoal/slate (heroes & VFX pop!)
	var st_l: float = st_c.r * 0.2126 + st_c.g * 0.7152 + st_c.b * 0.0722
	var desat_k: float = 0.74 if chap == 5 else (0.68 if chap in [3, 4] else 0.56)
	st_c = st_c.lerp(Color(st_l, st_l, st_l), desat_k)
	if chap == 5:
		var boost_5: float = maxf(1.0, 0.90 / maxf(0.15, st_l))
		st_c = Color(clampf(st_c.r * boost_5, 0.0, 1.04), clampf(st_c.g * boost_5, 0.0, 1.04), clampf(st_c.b * boost_5 * 1.04, 0.0, 1.08))

	var m_carp: ShaderMaterial = _mats.get("carpet_royal") as ShaderMaterial
	var m_oak: ShaderMaterial = _mats.get("wood_oak") as ShaderMaterial
	var m_wcap_b: ShaderMaterial = _mats.get("wall_cap") as ShaderMaterial
	var m_trim_st: ShaderMaterial = _mats.get("trim_stone") as ShaderMaterial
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
			if chap >= 5:
				sm.set_shader_parameter("biome_tint", Vector3(st_c.r * 1.12, st_c.g * 1.15, st_c.b * 1.22))
				sm.set_shader_parameter("rough_bias", 0.48)
				sm.set_shader_parameter("normal_depth", 0.90)
			else:
				sm.set_shader_parameter("biome_tint", Vector3(st_c.r * 0.88, st_c.g * 0.90, st_c.b * 0.96))
				sm.set_shader_parameter("rough_bias", 0.48)
				sm.set_shader_parameter("normal_depth", 1.15)
			sm.set_shader_parameter("moss_tint", Vector3(ms_c.r, ms_c.g, ms_c.b))
			sm.set_shader_parameter("moss_amount", 0.0)
			sm.set_shader_parameter("wet_sheen", 0.0)
		elif sm == m_oak:
			sm.set_shader_parameter("biome_tint", Vector3(st_c.r, st_c.g, st_c.b))
			sm.set_shader_parameter("moss_tint", Vector3(ms_c.r, ms_c.g, ms_c.b))
			sm.set_shader_parameter("moss_amount", ms_a * 0.25)
			sm.set_shader_parameter("wet_sheen", wet_s * 0.35)
		elif sm == m_trim_st and chap >= 5:
			sm.set_shader_parameter("biome_tint", Vector3(st_c.r * 0.72, st_c.g * 0.72, st_c.b * 0.72))
			sm.set_shader_parameter("moss_tint", Vector3(ms_c.r, ms_c.g, ms_c.b))
			sm.set_shader_parameter("moss_amount", ms_a)
			sm.set_shader_parameter("wet_sheen", wet_s)
		else:
			sm.set_shader_parameter("biome_tint", Vector3(st_c.r, st_c.g, st_c.b))
			sm.set_shader_parameter("moss_tint", Vector3(ms_c.r, ms_c.g, ms_c.b))
			sm.set_shader_parameter("moss_amount", ms_a)
			sm.set_shader_parameter("wet_sheen", wet_s)

	if _mats.has("abyss"):
		var am: ShaderMaterial = _mats["abyss"]
		var ab_glow_m: float = 1.48 if chap >= 5 else 1.25
		am.set_shader_parameter("abyss_mist", Vector3(ab_mist.r * 0.48, ab_mist.g * 0.48, ab_mist.b * 0.58))
		am.set_shader_parameter("abyss_glow", Vector3(ab_glow.r * ab_glow_m, ab_glow.g * ab_glow_m, ab_glow.b * ab_glow_m))
		am.set_shader_parameter("foundry_mode", f_mode)

	if _mats.has("chasm_mist"):
		var cm: ShaderMaterial = _mats["chasm_mist"]
		if chap >= 5:
			cm.set_shader_parameter("mist_color", Vector3(ab_mist.r * 0.46 + 0.06, ab_mist.g * 0.38 + 0.02, ab_mist.b * 0.44))
			cm.set_shader_parameter("mist_glow", Vector3(ab_glow.r * 1.14, ab_glow.g * 1.10, ab_glow.b * 1.04))
			# Keep stacked Ch. V-VI chasm haze airy so AbyssBackdrop3D arches/ribs/flywheels silhouette clearly below!
			cm.set_shader_parameter("mist_opacity", 0.24)
		else:
			cm.set_shader_parameter("mist_color", Vector3(ab_mist.r * 0.34, ab_mist.g * 0.36, ab_mist.b * 0.48))
			cm.set_shader_parameter("mist_glow", Vector3(ab_glow.r * 0.85, ab_glow.g * 0.85, ab_glow.b * 0.90))
			cm.set_shader_parameter("mist_opacity", 0.44)
		cm.set_shader_parameter("foundry_mode", f_mode)

	if _mats.has("godray"):
		var gm: ShaderMaterial = _mats["godray"]
		if chap >= 5:
			gm.set_shader_parameter("ray_color", Color(1.0, 0.72, 0.42, 0.16))
			gm.set_shader_parameter("ray_intensity", 0.94)
		else:
			gm.set_shader_parameter("ray_color", Color(cl_c.r, cl_c.g, cl_c.b, clampf(cl_c.a * 0.62, 0.10, 0.18)))
			gm.set_shader_parameter("ray_intensity", 0.78)
	if _mats.has("godray_cool"):
		var gmc: ShaderMaterial = _mats["godray_cool"]
		gmc.set_shader_parameter("ray_color", Color(0.50, 0.80, 1.0, 0.18))
		gmc.set_shader_parameter("ray_intensity", 0.92 if chap >= 5 else 0.78)
	if _mats.has("godray_crimson"):
		var gmcr: ShaderMaterial = _mats["godray_crimson"]
		gmcr.set_shader_parameter("ray_color", Color(1.0, 0.44, 0.34, 0.16))
		gmcr.set_shader_parameter("ray_intensity", 0.88 if chap >= 5 else 0.78)
	if _mats.has("godray_slate"):
		var gmsl: ShaderMaterial = _mats["godray_slate"]
		gmsl.set_shader_parameter("ray_color", Color(0.46, 0.68, 0.94, 0.19))
		gmsl.set_shader_parameter("ray_intensity", 0.90 if chap >= 5 else 0.78)
	if _mats.has("godray_amethyst"):
		var gmam: ShaderMaterial = _mats["godray_amethyst"] as ShaderMaterial
		if gmam != null:
			gmam.set_shader_parameter("ray_color", Color(0.56, 0.64, 0.88, 0.14))
			gmam.set_shader_parameter("ray_intensity", 0.72)
			gmam.set_shader_parameter("depth_softness", 1.35)

	if _mats.has("grate_glow"):
		var ggm: ShaderMaterial = _mats["grate_glow"] as ShaderMaterial
		ggm.set_shader_parameter("pit_glow_color", Vector3(ab_glow.r * 1.15, ab_glow.g * 1.15, ab_glow.b * 1.25))
		ggm.set_shader_parameter("ember_mix", 0.78 if chap in [2, 5, 6] else 0.16)
	if _mats.has("iron") and _mats["iron"] is ShaderMaterial:
		var m_ir := _mats["iron"] as ShaderMaterial
		m_ir.set_shader_parameter("foundry_mode", f_mode)
		m_ir.set_shader_parameter("base_tint", Color(0.18, 0.19, 0.22) if chap >= 5 else Color(0.22, 0.24, 0.28))
		m_ir.set_shader_parameter("soot_tint", Color(0.036, 0.032, 0.034) if chap >= 5 else Color(0.060, 0.068, 0.078))
		m_ir.set_shader_parameter("edge_tint", Color(0.46, 0.44, 0.42) if chap >= 5 else Color(0.56, 0.60, 0.68))
		m_ir.set_shader_parameter("roughness_base", 0.58 if chap >= 5 else 0.36)
		m_ir.set_shader_parameter("metallic_val", 0.60 if chap >= 5 else 0.88)
	if _mats.has("brass") and _mats["brass"] is ShaderMaterial:
		var m_br := _mats["brass"] as ShaderMaterial
		m_br.set_shader_parameter("foundry_mode", f_mode)
		m_br.set_shader_parameter("base_tint", Color(0.38, 0.28, 0.14) if chap >= 5 else Color(0.52, 0.40, 0.21))
		m_br.set_shader_parameter("soot_tint", Color(0.048, 0.036, 0.030) if chap >= 5 else Color(0.080, 0.068, 0.055))
		m_br.set_shader_parameter("edge_tint", Color(0.72, 0.58, 0.32) if chap >= 5 else Color(0.86, 0.74, 0.48))
		m_br.set_shader_parameter("roughness_base", 0.50 if chap >= 5 else 0.34)
		m_br.set_shader_parameter("metallic_val", 0.68 if chap >= 5 else 0.82)

	if _mats.has("mote"):
		if chap >= 5:
			(_mats["mote"] as StandardMaterial3D).albedo_color = Color(1.90, 0.74, 0.18, 0.90)
		else:
			var hdr_boost: float = 1.45 if chap == 2 else 1.15
			(_mats["mote"] as StandardMaterial3D).albedo_color = Color(mote_c.r * hdr_boost, mote_c.g * hdr_boost, mote_c.b * hdr_boost, clampf(mote_c.a * 1.15, 0.40, 0.88))
	_refresh_mote_instance_colors(chap)
	_sync_chapter_pbr_textures(chap)

	# Tune Directional Key & Counter-Rim Fill lights (gi_tex carries localized warm forge bounce; retire unshadowed orange wash!)
	if key_light != null and fill_light != null:
		match chap:
			2: # Ember Crypts: warm smoky skylight + subtle counter-fill
				key_light.light_color = Color(1.0, 0.82, 0.68)
				key_light.light_energy = 1.02
				fill_light.light_color = Color(0.55, 0.34, 0.24)
				fill_light.light_energy = 0.16
			5, 6: # Obsidian Foundry & Crucible Sanctum: cool smoky skylight + restrained iron silhouette fill (kills orange chain wash!)
				key_light.light_color = Color(0.76, 0.84, 0.96)
				key_light.light_energy = 1.06
				fill_light.light_color = Color(0.28, 0.34, 0.46)
				fill_light.light_energy = 0.14
			3: # Flooded Cisterns: crisp moonlit cyan-blue skylight + subtle teal silhouette fill
				key_light.light_color = Color(0.72, 0.90, 1.0)
				key_light.light_energy = 1.08
				fill_light.light_color = Color(0.18, 0.44, 0.56)
				fill_light.light_energy = 0.16
			4: # Mirror Catacombs: regal twilight indigo moonlight + subtle violet silhouette fill
				key_light.light_color = Color(0.82, 0.80, 1.0)
				key_light.light_energy = 1.06
				fill_light.light_color = Color(0.36, 0.28, 0.62)
				fill_light.light_energy = 0.16
			_: # Sunken Undercroft / Abbey: crisp cool cathedral moonlight + subtle cool counter-rim
				key_light.light_color = Color(0.76, 0.86, 1.0)
				key_light.light_energy = 1.12
				fill_light.light_color = Color(0.42, 0.46, 0.58)
				fill_light.light_energy = 0.14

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

	_sync_world_visual_uniforms(chap)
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

func has_floor_grate_at(p: Vector2i) -> bool:
	var gs: Variant = _level_data.get("grate_set")
	if gs is Dictionary and (gs as Dictionary).has(p):
		return true
	var gt: Variant = _level_data.get("grate_tiles")
	if gt is Dictionary and (gt as Dictionary).has(p):
		return true
	var am: Variant = _level_data.get("_arch_meta")
	if am is Dictionary:
		var am_gs: Variant = (am as Dictionary).get("grate_set")
		if am_gs is Dictionary and (am_gs as Dictionary).has(p):
			return true
	return false

func get_audio_listener_focus_2d_and_yaw() -> Dictionary:
	return {
		"wpos": Vector2(_cam_focus_3d.x, _cam_focus_3d.z) / SCALE_2D_TO_3D,
		"yaw_deg": _cam_yaw_deg,
		"active": active and is_instance_valid(cam3d),
	}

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

	var hit_xz := Vector2.ZERO
	var found: bool = false
	var best_t: float = 1e12

	if dir.y < -0.025:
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
				if t_p <= 0.0 or t_p >= best_t or t_p > 65.0:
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
			if t <= 0.0 or t >= best_t or t > 65.0:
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
	if not found and dir.y < -0.025:
		var fallback_y: float = _get_hero_live_y_3d()
		var tf: float = (fallback_y - orig.y) / dir.y
		if tf > 0.1 and tf <= 48.0:
			var hp_f: Vector3 = orig + dir * tf
			hit_xz = Vector2(hp_f.x, hp_f.z)
			found = true
	if not found:
		var hero_w2: Vector2 = m.player_ent.get("wpos", Vector2(200.0, 200.0))
		var hdir := Vector2(dir.x, dir.z)
		hdir = hdir.normalized() if hdir.length_squared() >= 1e-6 else Vector2(0.0, -1.0)
		hit_xz = hero_w2 * SCALE_2D_TO_3D + hdir * (8.5 * TILE_3D)

	var sim_pos := Vector2(hit_xz.x / SCALE_2D_TO_3D, hit_xz.y / SCALE_2D_TO_3D)
	if include_hero_elev_offset and not m.player_ent.is_empty():
		sim_pos.y += float(m.player_ent.get("visual_elev_y", 0.0))
	return sim_pos

func screen_to_editor_tile(mouse_vp: Vector2, lock_elev: int = -1) -> Vector2i:
	## Accurate 3D grid tile picker for Map Maker (hits walls, chasms, elevated daises & sunken basins cleanly!).
	if cam3d == null or m == null or not cam3d.is_inside_tree():
		var w2: Vector2 = m.get_global_mouse_position() if m != null else Vector2.ZERO
		return Vector2i(int(floor(w2.x / TILE_SIZE)), int(floor(w2.y / TILE_SIZE)))
	var orig: Vector3 = cam3d.project_ray_origin(mouse_vp)
	var dir: Vector3 = cam3d.project_ray_normal(mouse_vp)
	if absf(dir.y) < 0.001:
		return Vector2i(-1, -1)
	if lock_elev >= 0:
		var lock_y: float = Builder.elev_to_y(lock_elev)
		var tl: float = (lock_y - orig.y) / dir.y
		if tl <= 0.0:
			return Vector2i(-1, -1)
		var hp_l: Vector3 = orig + dir * tl
		return Vector2i(int(floor(hp_l.x / TILE_3D)), int(floor(hp_l.z / TILE_3D)))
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
			if test_elev >= 2 and not m.chasms.has(gp) and int(m.elevation.get(gp, 1)) == test_elev:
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
	var is_f_oc: bool = _current_chapter() >= 5
	if is_f_oc:
		# Ch. V+ Foundry swap: riveted dark-iron/charred-stave foundry_pitch_cask.glb (1 surf ["cask"], Ch. I-IV oil_cask.glb untouched!).
		var pitch_mesh: ArrayMesh = _mats.get("_mesh_foundry_oil_cask_prop") as ArrayMesh
		if pitch_mesh == null:
			pitch_mesh = Builder._load_foundry_glb_mesh("res://models/foundry/foundry_pitch_cask.glb")
			if pitch_mesh != null:
				_mats["_mesh_foundry_oil_cask_prop"] = pitch_mesh
		if pitch_mesh != null:
			if _oil_cask_merged_mat == null or not _oil_cask_merged_chap_foundry:
				_oil_cask_merged_chap_foundry = true
				_oil_cask_merged_mat = Builder._make_foundry_trim_mat(_mats, "_fmat_foundry_trim_oil_cask", 0.62, 0.44)
			for old_ch_f in prop_root_n.get_children():
				prop_root_n.remove_child(old_ch_f)
				old_ch_f.queue_free()
			var pitch_mi := MeshInstance3D.new()
			pitch_mi.name = "OilCaskConsolidatedMesh"
			pitch_mi.mesh = pitch_mesh
			pitch_mi.material_override = _oil_cask_merged_mat
			pitch_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pitch_mi.lod_bias = 0.45
			prop_root_n.add_child(pitch_mi)
			return true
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
	if _oil_cask_merged_mat == null or _oil_cask_merged_chap_foundry != false:
		_oil_cask_merged_chap_foundry = false
		if _grounded_pbr_shader != null:
			var oc_has_vc: bool = (_oil_cask_merged_mesh != null and _oil_cask_merged_mesh.get_surface_count() > 0 and (_oil_cask_merged_mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR) != 0)
			_oil_cask_merged_mat = _make_grounded_shader_mat(first_std, tint, grime_str, false, 0.0, oc_has_vc)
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
				_bind_character_gi_for_rig(rig, rig_root_n)
				var glint_mats: Array[ShaderMaterial] = []
				if e.get("kind") != "PLAYER":
					var hm_g: Variant = rig.get("_hero_shader_mats")
					if hm_g is Array:
						for gi_item in (hm_g as Array):
							if gi_item is ShaderMaterial:
								var g_sm := gi_item as ShaderMaterial
								if g_sm.shader != null and g_sm.shader.resource_path.contains("diorama_3d_character"):
									glint_mats.append(g_sm)
				_mounted_actors[eid] = {
					"mount": mount,
					"rig3d": rig,
					"rig_root": rig_root_n,
					"shadow_disc": null,
					"shadow_radius": sh_rad,
					"orig_scale": orig_sc,
					"orig_vp_size": orig_vp_sz,
					"glint_mats": glint_mats,
					"last_windup_glint": 0.0,
				}
	# 2. Sculpted 3D Interactive Prop (Boulder, Oil Cask, Brazier, Anvil, Pillar, Prism, Pylon)
	var raw_prig: Variant = e.get("prop_rig3d")
	if is_instance_valid(raw_prig):
		var prig: SubViewport = raw_prig as SubViewport
		if not _mounted_props.has(eid):
			var pkind_pre: String = str(e.get("prop_kind", ""))
			var braz_mesh_f: Mesh = _load_foundry_glb_mesh("res://models/foundry/foundry_brazier.glb") if (pkind_pre in ["BRAZIER", "SNUFFED_BRAZIER"] and _current_chapter() >= 5) else null
			if braz_mesh_f != null:
				# Ch. V+ Foundry brazier swap: sculpted forged-iron rib basket + blackbody coal bed (1 MI vs 2, preserves BrazierFlamesMM3D & 30s-3!).
				var mount_b := Node3D.new()
				mount_b.name = "Prop_%s" % eid
				props_root.add_child(mount_b)
				var body_b := Node3D.new()
				var bsc_f := Vector3(1.12, 1.15, 1.12)
				body_b.scale = bsc_f
				mount_b.add_child(body_b)
				var bz_mi := MeshInstance3D.new()
				bz_mi.name = "FoundryBrazierMesh"
				bz_mi.mesh = braz_mesh_f
				bz_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				bz_mi.layers = 2
				var bz_trim_m: Material = Builder._make_foundry_trim_mat(_mats, "_fmat_foundry_trim_prop", 0.62, 0.44)
				var bz_emit_m: Material = Builder._make_foundry_trim_emit_mat(_mats, "_fmat_foundry_trim_emit", 1.25, 0.45)
				var is_bz_lit: bool = (pkind_pre == "BRAZIER" and bool(e.get("lit", true)) and not bool(e.get("tipped", false)))
				_apply_foundry_slot_mats(bz_mi, {"iron": bz_trim_m, "ember": bz_emit_m if is_bz_lit else bz_trim_m}, [bz_trim_m, bz_emit_m if is_bz_lit else bz_trim_m])
				body_b.add_child(bz_mi)
				prig.render_target_update_mode = SubViewport.UPDATE_DISABLED
				_set_subviewport_lights_visible(prig, false)
				_mounted_props[eid] = {
					"mount": mount_b,
					"prop_rig3d": null,
					"prop_root": body_b,
					"shadow_disc": null,
					"shadow_radius": 0.78,
					"orig_scale": bsc_f,
					"braz_flame": null,
					"is_brazier": true,
					"foundry_brazier_mi": bz_mi,
					"foundry_brazier_lit": is_bz_lit,
				}
			else:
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
		# 3. Sculpted Multi-Tier Gothic Reliquary Leyline Shrine & Ornate Gilded Victory Crown (Ch. 5+ uses foundry_shrine.glb + foundry_shrine_crystal.glb!)
		var pk_sp: String = str(e.get("prop_kind", ""))
		var mount_s := Node3D.new()
		mount_s.name = "Prop_%s" % eid
		props_root.add_child(mount_s)
		var sh_rad_s: float = 0.92 if pk_sp == "SHRINE" else 0.78
		var body_s := Node3D.new()
		mount_s.add_child(body_s)
		var ped_s := MeshInstance3D.new()
		var orb_mi := MeshInstance3D.new()
		var orb_mat := StandardMaterial3D.new()
		orb_mat.vertex_color_use_as_albedo = false
		var is_foundry_shrine: bool = false
		var shrine_mesh_f: Mesh = _load_foundry_glb_mesh("res://models/foundry/foundry_shrine.glb") if (pk_sp == "SHRINE" and _current_chapter() >= 5) else null
		var crystal_mesh_f: Mesh = _load_foundry_glb_mesh("res://models/foundry/foundry_shrine_crystal.glb") if shrine_mesh_f != null else null
		if shrine_mesh_f != null and crystal_mesh_f != null:
			is_foundry_shrine = true
			var shrine_trim_m: Material = Builder._make_foundry_trim_mat(_mats, "_fmat_foundry_trim_prop", 0.62, 0.44)
			ped_s.name = "FoundryShrinePedestal"
			ped_s.mesh = shrine_mesh_f
			_apply_foundry_slot_mats(ped_s, {"stone": shrine_trim_m, "iron": shrine_trim_m, "brass": shrine_trim_m}, [shrine_trim_m, shrine_trim_m, shrine_trim_m])
			ped_s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body_s.add_child(ped_s)
			orb_mat.albedo_color = Color(0.28, 0.10, 0.38)
			orb_mat.emission_enabled = true
			orb_mat.emission = Color(0.36, 0.06, 0.72)
			orb_mat.emission_energy_multiplier = 0.38
			orb_mat.roughness = 0.18
			orb_mat.metallic = 0.35
			orb_mat.metallic_specular = 0.90
			orb_mat.clearcoat_enabled = true
			orb_mat.clearcoat = 0.65
			orb_mat.clearcoat_roughness = 0.12
			orb_mat.rim_enabled = true
			orb_mat.rim = 0.32
			orb_mat.rim_tint = 0.50
			orb_mat.backlight_enabled = false
			orb_mat.vertex_color_use_as_albedo = false
			orb_mi.name = "ShrineCrystalPivot"
			orb_mi.mesh = crystal_mesh_f
			_apply_foundry_slot_mats(orb_mi, {"crystal": orb_mat}, [orb_mat])
			orb_mi.position = Vector3(0.0, 1.25, 0.0)
			orb_mi.layers = 2
			if not _cached_shrine_crystals.has(orb_mi):
				_cached_shrine_crystals.append(orb_mi)
		else:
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
			ped_s.mesh = _commit_multi_surface([[st_ped_s, _mats.get("trim_stone")], [st_ped_b, _mats.get("brass")]])
			ped_s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body_s.add_child(ped_s)
			# Floating Faceted Leyline Crystal / Multi-Prong Ornate Golden Crown centerpiece (dims when SHRINE is claimed!)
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
				orb_mat.emission = Color(0.38, 0.14, 0.78)
				orb_mat.emission_energy_multiplier = 0.58
				orb_mat.roughness = 0.14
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
			"is_foundry_shrine": is_foundry_shrine,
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
	if _grotto_mote_mmi != null and _grotto_mote_mmi.multimesh != null:
		_grotto_mote_mmi.multimesh.visible_instance_count = 0
		_grotto_mote_mmi.visible = false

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
		var ch_parent: Node3D = chandeliers_root if chandeliers_root != null else level_root
		if ch_parent != null:
			_claim_child_name(ch_parent, root.name)
			ch_parent.add_child(root)

		var pivot_pos := Vector3((float(cp.x) + 0.5) * TILE_3D, cy + 5.6, (float(cp.y) + 0.5) * TILE_3D)
		var winch_pos_3d := Vector3((float(wp.x) + 0.5) * TILE_3D, wy, (float(wp.y) + 0.5) * TILE_3D)
		var carriage: Node3D = null
		var pivot := Node3D.new()
		pivot.position = pivot_pos
		if is_foundry_ch:
			carriage = Node3D.new()
			carriage.name = "LadleCarriage"
			carriage.position = pivot_pos
			root.add_child(carriage)
			pivot.position = Vector3(0.0, -0.26, 0.0)
			carriage.add_child(pivot)
		else:
			root.add_child(pivot)

		var chain: Node3D = null
		var ring_node := Node3D.new()
		ring_node.position = Vector3(0.0, -1.65, 0.0)
		pivot.add_child(ring_node)
		var candle_nodes: Array = []
		var ladle_pot_node: Node3D = null
		var drop_start_y: float = -1.65
		var drop_end_y: float = -5.45
		var is_sculpted_ladle: bool = false

		if is_foundry_ch:
			var ladle_rig_iron: Material = _mats["iron"] as Material
			var lr_key: String = "_cached_ladle_rig_iron_%d" % int(round(pivot_pos.y))
			if _mats.has(lr_key) and _mats[lr_key] is Material:
				ladle_rig_iron = _mats[lr_key] as Material
			elif _mats["iron"] is ShaderMaterial:
				var lr_dup := (_mats["iron"] as ShaderMaterial).duplicate() as ShaderMaterial
				lr_dup.set_shader_parameter("base_tint", Color(0.42, 0.46, 0.54))
				lr_dup.set_shader_parameter("edge_tint", Color(0.92, 0.72, 0.48))
				lr_dup.set_shader_parameter("roughness_base", 0.34)
				lr_dup.set_shader_parameter("metallic_val", 0.68)
				lr_dup.set_shader_parameter("ao_floor_y", pivot_pos.y - 1.05)
				_mats[lr_key] = lr_dup
				ladle_rig_iron = lr_dup
			var ladle_molten_mat: Material = _mats["ladle_molten"] as Material
			if _mats.has("_cached_ladle_molten") and _mats["_cached_ladle_molten"] is Material:
				ladle_molten_mat = _mats["_cached_ladle_molten"] as Material
			elif _mats.get("molten_hearth_core") is ShaderMaterial:
				var lm_dup := (_mats["molten_hearth_core"] as ShaderMaterial).duplicate() as ShaderMaterial
				lm_dup.set_shader_parameter("mode", 0)
				lm_dup.set_shader_parameter("cool_blend", 0.05)
				lm_dup.set_shader_parameter("bellows_pulse", 0.65)
				lm_dup.set_shader_parameter("slag_wave_active", 0.0)
				_mats["_cached_ladle_molten"] = lm_dup
				ladle_molten_mat = lm_dup
			var trolley_glb: Mesh = _load_foundry_glb_mesh("res://models/foundry/ladle_trolley.glb")
			var ladle_glb: Mesh = _load_foundry_glb_mesh("res://models/foundry/molten_ladle.glb")
			var basalt_m: Material = _get_foundry_basalt_mat()

			# 1. Grounded Floor Crane-Brake Lever Stand (keeps LadleStaticRig name; stays planted while trolley creeps!)
			var st_stat_i := SurfaceTool.new(); st_stat_i.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_stat_b := SurfaceTool.new(); st_stat_b.begin(Mesh.PRIMITIVE_TRIANGLES)
			if trolley_glb == null:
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
			static_rig_mi.mesh = _commit_multi_surface([[st_stat_i, ladle_rig_iron], [st_stat_b, _mats["brass"]]])
			static_rig_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			static_rig_mi.layers = 2
			root.add_child(static_rig_mi)

			# 1b. Sculpted Overhead Gantry Trolley (creeping child of LadleCarriage; 1 MI, 2 surfaces preserved for 30ae-2, unified foundry_trim PBR!)
			var ladle_trim_m: Material = Builder._make_foundry_trim_mat(_mats, "_fmat_foundry_trim_hang", 0.0, 0.44, 0.0, 0.38, 0.14, 0.22)
			if trolley_glb != null and carriage != null:
				var trolley_mi := MeshInstance3D.new()
				trolley_mi.name = "LadleTrolley"
				trolley_mi.mesh = trolley_glb
				_apply_foundry_slot_mats(trolley_mi, {"iron": ladle_trim_m, "brass": ladle_trim_m}, [ladle_trim_m, ladle_trim_m])
				trolley_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				trolley_mi.layers = 2
				carriage.add_child(trolley_mi)

			# 2. Batched Twin Steel Hoist Chains + Brass Shackles (1 multi-surface MI -> hides cleanly on drop!)
			var use_sculpted: bool = (ladle_glb != null)
			var chain_len: float = 0.86 if use_sculpted else 1.48
			if use_sculpted:
				drop_start_y = -0.86
				drop_end_y = -3.94
				ring_node.position = Vector3(0.0, drop_start_y, 0.0)
				is_sculpted_ladle = true
			var st_ch_i := SurfaceTool.new(); st_ch_i.begin(Mesh.PRIMITIVE_TRIANGLES)
			var st_ch_b := SurfaceTool.new(); st_ch_b.begin(Mesh.PRIMITIVE_TRIANGLES)
			var hcmesh := CylinderMesh.new(); hcmesh.top_radius = 0.042; hcmesh.bottom_radius = 0.042; hcmesh.height = chain_len; hcmesh.radial_segments = 8; hcmesh.rings = 1
			var shackle_m := BoxMesh.new(); shackle_m.size = Vector3(0.12, 0.16, 0.14)
			for side_x in [-0.74, 0.74]:
				_append_prim_to_st(st_ch_i, hcmesh, Transform3D(Basis.IDENTITY, Vector3(side_x, -chain_len * 0.5, 0.0)))
				_append_prim_to_st(st_ch_b, shackle_m, Transform3D(Basis.IDENTITY, Vector3(side_x, -chain_len + 0.06, 0.0)))
			var chain_mi := MeshInstance3D.new()
			chain_mi.name = "LadleChains"
			chain_mi.mesh = _commit_multi_surface([[st_ch_i, _mats["iron"]], [st_ch_b, _mats["brass"]]])
			chain_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			chain_mi.layers = 2
			pivot.add_child(chain_mi)
			chain = chain_mi

			# 3. Sculpted Molten Smelter Ladle (or procedural fallback if GLB missing; 1 MI, total 4 MIs/ladle <= 12!)
			var ladle_mi := MeshInstance3D.new()
			ladle_mi.name = "LadlePotBody"
			if use_sculpted:
				ladle_mi.mesh = ladle_glb
				_apply_foundry_slot_mats(
					ladle_mi,
					{"iron": ladle_trim_m, "stone": ladle_trim_m, "molten": ladle_molten_mat, "brass": ladle_trim_m},
					[ladle_trim_m, ladle_trim_m, ladle_molten_mat, ladle_trim_m]
				)
			else:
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
				_append_prim_to_st(st_pot_br, brick_cm, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.66, 0.0)))
				var lip_tm := TorusMesh.new(); lip_tm.inner_radius = 0.58; lip_tm.outer_radius = 0.72; lip_tm.rings = 16; lip_tm.ring_segments = 8
				_append_prim_to_st(st_pot_b, lip_tm, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.72, 0.0)))
				var spout_bm := BoxMesh.new(); spout_bm.size = Vector3(0.32, 0.16, 0.34)
				_append_prim_to_st(st_pot_b, spout_bm, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(14.0)), Vector3(0.0, 0.70, 0.66)))
				var pool_cm := CylinderMesh.new(); pool_cm.top_radius = 0.56; pool_cm.bottom_radius = 0.54; pool_cm.height = 0.08; pool_cm.radial_segments = 14; pool_cm.rings = 1
				_append_prim_to_st(st_pot_m, pool_cm, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.75, 0.0)))
				ladle_mi.mesh = _commit_multi_surface([
					[st_pot_i, _mats["iron"]],
					[st_pot_br, _mats["ladle_firebrick"]],
					[st_pot_b, _mats["brass"]],
					[st_pot_m, _mats["ladle_molten"]],
				])
			ladle_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ladle_mi.layers = 2
			ring_node.add_child(ladle_mi)
			ladle_pot_node = ladle_mi

			# 4. Sculpted ladles emit live pooled falling slag drips from the +Z spout instead of static placeholder spheres (keeps 4 MIs/ladle!)
			if not use_sculpted:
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
			"carriage": carriage,
			"pivot": pivot,
			"ring": ring_node,
			"chain": chain,
			"pot": ladle_pot_node,
			"candles": candle_nodes,
			"base_y": cy,
			"base_pivot_pos": pivot_pos,
			"creep_axis": Vector3(1.0, 0.0, 0.0),
			"phase": float(ci) * 2.13 + float(cp.x + cp.y) * 0.37,
			"is_foundry": is_foundry_ch,
			"is_sculpted": is_sculpted_ladle,
			"drop_start_y": drop_start_y,
			"drop_end_y": drop_end_y,
			"pend_ang": Vector2.ZERO,
			"pend_vel": Vector2.ZERO,
			"drip_accum": 0.9 + fmod(float(ci) * 0.73, 1.4),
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
	_step_wow_brazier_flare(delta)
	_step_living_fx(delta)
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
	for gk_hw in ["godray", "godray_cool", "godray_crimson", "godray_slate", "godray_amethyst"]:
		var gm_hw: ShaderMaterial = _mats.get(gk_hw) as ShaderMaterial
		if gm_hw != null and is_instance_valid(gm_hw):
			gm_hw.set_shader_parameter("hero_world_pos", hero_3d)
	var va_mats_step_v: Variant = _cat_data.get("vault_arch_mats")
	if va_mats_step_v is Array:
		for vam_step_v in va_mats_step_v as Array:
			if vam_step_v is ShaderMaterial and is_instance_valid(vam_step_v):
				(vam_step_v as ShaderMaterial).set_shader_parameter("hero_world_pos", hero_3d)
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
	# Keep global _mats["water"] strictly calm (electrified = 0.0); render electrified arcs ONLY on active tiles via ElectrifiedWater3D!
	if _mats.has("water") and (_mats["water"] is ShaderMaterial):
		(_mats["water"] as ShaderMaterial).set_shader_parameter("electrified", 0.0)
	_sync_electrified_water_3d()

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
	_sync_attack_telegraphs_3d(delta)
	_update_sparks_3d(delta)
	_update_fire_embers_3d(delta)
	_update_scorch_decals_3d(delta)
	_update_napalm_globs_3d(delta)
	_update_debris_3d(delta)
	_update_skid_dust_3d(delta)
	_update_foundry_fx_3d(delta)
	_step_wow_vfx_3d(delta, hero_3d)
	_update_popups_3d(delta)
	_step_gi_and_history(delta)
	_step_cinematic_fx(delta)
	if _overlay_ctrl != null and is_instance_valid(_overlay_ctrl):
		_overlay_ctrl.queue_redraw()

func _channel_vec(ch: int) -> Vector4:
	match ch:
		BaseMaterial3D.TEXTURE_CHANNEL_RED: return Vector4(1.0, 0.0, 0.0, 0.0)
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN: return Vector4(0.0, 1.0, 0.0, 0.0)
		BaseMaterial3D.TEXTURE_CHANNEL_BLUE: return Vector4(0.0, 0.0, 1.0, 0.0)
		BaseMaterial3D.TEXTURE_CHANNEL_ALPHA: return Vector4(0.0, 0.0, 0.0, 1.0)
	return Vector4(0.0, 1.0, 0.0, 0.0)

func _make_grounded_shader_mat(src: StandardMaterial3D, tint: Color, grime_str: float, use_world_y: bool, base_y: float, has_vcol: bool = false) -> ShaderMaterial:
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
	sm.set_shader_parameter("has_vcol_wear", has_vcol)
	sm.set_shader_parameter("map_size_3d", Vector2(float(_fov_w) * TILE_3D, float(_fov_h) * TILE_3D))
	var gi_t_g: Texture2D = _get_gi_texture()
	if gi_t_g != null:
		sm.set_shader_parameter("gi_tex", gi_t_g)
		sm.set_shader_parameter("gi_strength", 0.85)
	else:
		sm.set_shader_parameter("gi_strength", 0.0)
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
				var has_vc_o: bool = (mi.mesh != null and mi.mesh.get_surface_count() > 0 and (mi.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR) != 0)
				mi.material_override = _make_grounded_shader_mat(sm_o, tint, grime_str, use_world_y, base_y, has_vc_o)
		elif mi.material_override == null and mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(si)
				if mat is StandardMaterial3D:
					var sm2 := mat as StandardMaterial3D
					if sm2.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and sm2.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
						var has_vc_s: bool = ((mi.mesh.surface_get_format(si) & Mesh.ARRAY_FORMAT_COLOR) != 0)
						mi.set_surface_override_material(si, _make_grounded_shader_mat(sm2, tint, grime_str, use_world_y, base_y, has_vc_s))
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
	# Maps Main's 2D zoom (0.42 editor overview .. 1.48 gameplay .. 1.96 precision .. 2.65 Heroic OTS .. 3.20 First-Person) to 3D dolly distance!
	var is_mm_ed: bool = (m != null and m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing)
	if is_mm_ed:
		var z_ed: float = clampf(zoom_val, 0.34, 2.2)
		return clampf(30.8 / z_ed, 15.5, 96.0)
	if zoom_val <= 1.96:
		var z: float = clampf(zoom_val, 0.55, 1.96)
		return clampf(30.8 / z, 13.8, 48.0)
	if zoom_val <= 2.65:
		var u: float = clampf((zoom_val - 1.96) / (2.65 - 1.96), 0.0, 1.0)
		var s: float = u * u * (3.0 - 2.0 * u)
		return lerpf(30.8 / 1.96, CAM_OTS_DIST_M, s)
	var u_fp: float = clampf((zoom_val - 2.65) / (3.20 - 2.65), 0.0, 1.0)
	var s_fp: float = u_fp * u_fp * (3.0 - 2.0 * u_fp)
	return lerpf(CAM_OTS_DIST_M, 0.0, s_fp)

func add_camera_punch_3d(dir_2d: Vector2, strength: float = 0.30) -> void:
	if not active:
		return
	var d2: Vector2 = dir_2d.normalized() if dir_2d.length_squared() > 0.0001 else Vector2(0.0, 1.0)
	var imp := Vector3(d2.x * strength, -strength * 0.22, d2.y * strength)
	_cam_punch_3d = (_cam_punch_3d + imp).limit_length(0.95)
	if _cam_fp_hide_hero:
		_fp_recoil_t = 0.16
		_fp_recoil_amt = maxf(_fp_recoil_amt, clampf(strength, 0.15, 0.65))

func trigger_directional_punch_3d(dir_2d: Vector2, mag: float) -> void:
	if not dir_2d.is_finite() or not is_finite(mag):
		return
	var d2: Vector2 = dir_2d.normalized() if dir_2d.length_squared() > 0.0001 else Vector2.RIGHT
	var rm_k: float = 0.25 if (m != null and bool(m.get("reduced_motion_enabled"))) else 1.0
	var impulse_spd: float = 0.065 * clampf(mag, 0.5, 16.0) * rm_k * 14.0
	_cam_spring_vel_3d = (_cam_spring_vel_3d + Vector3(d2.x * impulse_spd, 0.0, d2.y * impulse_spd)).limit_length(12.0)

func request_brief_camera_peek(world_2d_pos: Vector2, hold_sec: float = 0.65) -> void:
	if not active or m == null or not world_2d_pos.is_finite():
		return
	var is_mm_edit: bool = (bool(m.get("is_map_maker_mode")) and m.get("map_maker") != null and bool(m.map_maker.is_editing))
	if is_mm_edit or bool(m.get("clip_mode")) or bool(m.get("intro_pan_active")):
		return
	var max_x: float = maxf(TILE_3D, float(maxi(2, int(m.get("map_w"))) - 1) * TILE_3D)
	var max_z: float = maxf(TILE_3D, float(maxi(2, int(m.get("map_h"))) - 1) * TILE_3D)
	var px: float = clampf(world_2d_pos.x * SCALE_2D_TO_3D, TILE_3D, max_x)
	var pz: float = clampf(world_2d_pos.y * SCALE_2D_TO_3D, TILE_3D, max_z)
	var py: float = sample_height_3d(world_2d_pos) + 0.85
	_cam_peek_target_3d = Vector3(px, py, pz)
	_cam_peek_hold = clampf(hold_sec, 0.10, 2.50)
	_cam_peek_elapsed = 0.0
	_cam_peek_start_player_2d = m.player_ent.get("wpos", world_2d_pos) if not m.player_ent.is_empty() else world_2d_pos
	_cam_peek_active = true

func _is_flagship_foundry_map() -> bool:
	if m == null or _current_chapter() < 5:
		return false
	if m.map_maker != null:
		var doc_v: Variant = m.map_maker.get("doc")
		if doc_v is Dictionary and str((doc_v as Dictionary).get("id", "")) == "crucible_foundry_grand_01":
			return true
	var did_v: Variant = m.get("diorama_id")
	if did_v != null and str(did_v) == "crucible_foundry_grand_01":
		return true
	return false

func _cancel_crane_glide(also_skip_intro: bool = false) -> void:
	if not _crane_glide_active:
		return
	_crane_glide_active = false
	_crane_glide_done_for_floor = true
	if also_skip_intro and m != null and is_instance_valid(m) and bool(m.get("intro_pan_active")) and m.has_method("skip_floor_intro_pan"):
		m.call("skip_floor_intro_pan")

func _sync_ots_reticle(show_pip: bool) -> void:
	if not show_pip:
		if is_instance_valid(_cam_ots_reticle):
			_cam_ots_reticle.visible = false
		return
	if m == null or m.hud == null or not is_instance_valid(m.hud):
		return
	if not is_instance_valid(_cam_ots_reticle):
		var ctr := Control.new()
		ctr.name = "OtsAimReticle"
		ctr.set_anchors_preset(Control.PRESET_CENTER)
		ctr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bg := ColorRect.new()
		bg.color = Color(0.04, 0.04, 0.06, 0.72)
		bg.size = Vector2(6.0, 6.0)
		bg.position = Vector2(-3.0, -3.0)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ctr.add_child(bg)
		var dot := ColorRect.new()
		dot.name = "Dot"
		dot.color = Color(0.98, 0.92, 0.78, 0.92)
		dot.size = Vector2(4.0, 4.0)
		dot.position = Vector2(-2.0, -2.0)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ctr.add_child(dot)
		m.hud.add_child(ctr)
		_cam_ots_reticle = ctr
	_cam_ots_reticle.visible = true
	_update_ots_reticle_tint()

func _update_ots_reticle_tint() -> void:
	if not is_instance_valid(_cam_ots_reticle) or not _cam_ots_reticle.visible:
		return
	var dot: ColorRect = _cam_ots_reticle.get_node_or_null("Dot") as ColorRect
	if dot == null:
		return
	var on_tgt: bool = false
	if m != null and m.realtime != null:
		if m.realtime.has_method("is_crosshair_on_target"):
			on_tgt = bool(m.realtime.call("is_crosshair_on_target"))
		else:
			var aw_r: Vector2 = m.realtime.aim_world
			for e_r in m.entities:
				if int(e_r.get("hp", 0)) <= 0:
					continue
				var ek_r: String = str(e_r.get("kind", ""))
				if ek_r == "MONSTER":
					if not m.is_entity_in_fov(e_r):
						continue
				elif ek_r == "PROP":
					var pk_r: String = str(e_r.get("prop_kind", ""))
					if pk_r not in ["SHRINE", "BRAZIER", "OIL_CASK", "FORGE_ANVIL", "PRISM", "ARC_PYLON", "CROWN"]:
						continue
				else:
					continue
				var ew_r: Vector2 = e_r["wpos"] if e_r.has("wpos") else m._grid_to_world(e_r.get("pos", Vector2i.ZERO))
				if ew_r.distance_squared_to(aw_r) < 1296.0:
					on_tgt = true
					break
	dot.color = Color(0.99, 0.88, 0.28, 0.96) if on_tgt else Color(0.98, 0.92, 0.78, 0.92)

func _set_ots_mouse_captured(want: bool) -> void:
	if want == _cam_ots_mouse_captured:
		return
	if want and DisplayServer.get_name() == "headless":
		return
	_cam_ots_mouse_captured = want
	if want:
		_cam_ots_capture_guard_t = 0.08
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if want else Input.MOUSE_MODE_VISIBLE
	_sync_ots_reticle(want)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_set_ots_mouse_captured(false)

func _input(event: InputEvent) -> void:
	if _cam_ots_mouse_captured and _cam_ots_snap_active and event is InputEventMouseMotion:
		if _cam_ots_capture_guard_t <= 0.0:
			var mm := event as InputEventMouseMotion
			var rel: Vector2 = mm.relative.limit_length(220.0)
			const OTS_SENS_X: float = 0.18
			const OTS_SENS_Y: float = 0.14
			_cam_ots_snap_yaw_deg = rad_to_deg(wrapf(deg_to_rad(_cam_ots_snap_yaw_deg - rel.x * OTS_SENS_X), -PI, PI))
			var p_off_min: float = -45.0 if _cam_fp_active else -28.0
			var p_off_max: float = 55.0 if _cam_fp_active else 28.0
			_cam_ots_pitch_offset_deg = clampf(_cam_ots_pitch_offset_deg + rel.y * OTS_SENS_Y, p_off_min, p_off_max)
			if _cam_fp_hide_hero:
				_fp_sway_target = (_fp_sway_target + Vector2(-rel.x * 0.0007, rel.y * 0.0006)).limit_length(0.035)
			# 1:1 zero-lag mouselook once entry glide finishes!
			var ots_settled: bool = _cam_ots_glide_settled
			if ots_settled:
				_cam_yaw_deg = _cam_ots_snap_yaw_deg
				var base_p_in: float = 0.0 if _cam_fp_active else CAM_OTS_PITCH_DEG
				var p_min_in: float = -45.0 if _cam_fp_active else -16.0
				var p_max_in: float = 55.0 if _cam_fp_active else 40.0
				_cam_pitch_deg = clampf(base_p_in + _cam_ots_pitch_offset_deg, p_min_in, p_max_in)
	if not _crane_glide_active:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			_cancel_crane_glide(true)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_cancel_crane_glide(true)

func _update_camera_3d(delta: float) -> void:
	if cam3d == null or m == null or m.cam == null:
		return
	if _cam_ots_capture_guard_t > 0.0:
		_cam_ots_capture_guard_t = maxf(0.0, _cam_ots_capture_guard_t - maxf(0.0, delta))
	var is_mm_edit: bool = (m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing)
	var rm_on: bool = bool(m.get("reduced_motion_enabled"))
	var dt_cam: float = clampf(delta, 0.0, 0.10)
	var ots_u: float = clampf((m.cam.zoom.x - 1.96) / (2.65 - 1.96), 0.0, 1.0)
	var ots_t: float = 0.0 if (is_mm_edit or m.intro_pan_active) else (ots_u * ots_u * (3.0 - 2.0 * ots_u))
	var want_ots_mode: bool = (m.target_zoom >= 2.25 and not is_mm_edit and not m.intro_pan_active and not _crane_glide_active and not m.player_ent.is_empty())
	var want_fp_mode: bool = (want_ots_mode and m.target_zoom >= CAM_FP_ZOOM_THRESH)
	_cam_fp_active = want_fp_mode
	var fp_u: float = clampf((m.cam.zoom.x - 2.65) / (3.20 - 2.65), 0.0, 1.0)
	var fp_s: float = fp_u * fp_u * (3.0 - 2.0 * fp_u)
	var fp_goal: float = 0.0
	if want_fp_mode:
		fp_goal = fp_s
	elif want_ots_mode and _cam_fp_blend > 0.001 and m.cam.zoom.x > 2.76:
		fp_goal = fp_s
	var fp_alpha: float = 1.0 - exp(-(22.0 if rm_on else 12.0) * dt_cam)
	_cam_fp_blend = lerpf(_cam_fp_blend, fp_goal, fp_alpha)
	if not want_fp_mode and _cam_fp_blend < 0.004:
		_cam_fp_blend = 0.0
	elif want_fp_mode and _cam_fp_blend > 0.996:
		_cam_fp_blend = 1.0
	if want_ots_mode:
		var ots_modal_open: bool = (m.modal_overlay != null and m.modal_overlay.visible)
		var ots_ctx_open: bool = (m.ctx_menu != null and m.ctx_menu.visible)
		var ots_demo_on: bool = (m.is_sandbox_mode and m.sandbox != null and m.sandbox.is_demo_active())
		var ots_win_focused: bool = (is_inside_tree() and get_window() != null and get_window().has_focus())
		if not _cam_ots_snap_active:
			var ots_face := Vector2(0.0, -1.0)
			if m.realtime != null and m.realtime.aim_dir.length_squared() > 0.001:
				ots_face = m.realtime.aim_dir.normalized()
			elif m.player_ent.has("facing_dir"):
				var ots_fd: Vector2 = m.player_ent["facing_dir"]
				if ots_fd.length_squared() > 0.001:
					ots_face = ots_fd.normalized()
			_cam_ots_snap_yaw_deg = rad_to_deg(atan2(-ots_face.x, -ots_face.y))
			_cam_ots_pitch_offset_deg = 0.0
			_cam_ots_arm_dist = maxf(_cam_dist, CAM_OTS_DIST_M)
			_cam_ots_snap_active = true
			_cam_ots_glide_settled = false
		var want_cap: bool = (
			m.realtime_mode
			and not ots_modal_open
			and not ots_ctx_open
			and not ots_demo_on
			and not bool(m.get("clip_mode"))
			and not Input.is_key_pressed(KEY_ALT)
			and ots_win_focused
			and DisplayServer.get_name() != "headless"
		)
		_set_ots_mouse_captured(want_cap)
		if not _cam_ots_mouse_captured and not ots_modal_open:
			# Fallback chase-cam follow when cursor isn't captured (headless, unfocused, turn-based, demo)
			var ots_dt: float = clampf(delta, 0.0, 0.05)
			var ots_typing: bool = false
			if is_inside_tree() and get_viewport() != null:
				var ots_fo: Control = get_viewport().gui_get_focus_owner()
				ots_typing = (ots_fo is LineEdit or ots_fo is TextEdit)
			var ots_raw_x: float = 0.0
			var ots_raw_y: float = 0.0
			if not ots_typing and not ots_demo_on:
				if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
					ots_raw_x += 1.0
				if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
					ots_raw_x -= 1.0
				if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
					ots_raw_y += 1.0
				if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
					ots_raw_y -= 1.0
			if absf(ots_raw_x) > 0.01 and ots_raw_y <= 0.1:
				var ots_turn_dps: float = 95.0 if ots_raw_y < -0.1 else 78.0
				_cam_ots_snap_yaw_deg = rad_to_deg(wrapf(deg_to_rad(_cam_ots_snap_yaw_deg - ots_raw_x * ots_turn_dps * ots_dt), -PI, PI))
			elif ots_raw_x == 0.0 and ots_raw_y == 0.0:
				var pv_ots: Vector2 = m.player_ent.get("vel", Vector2.ZERO)
				if pv_ots.length_squared() > 900.0:
					var vel_yaw_rad: float = atan2(-pv_ots.x, -pv_ots.y)
					_cam_ots_snap_yaw_deg = rad_to_deg(lerp_angle(deg_to_rad(_cam_ots_snap_yaw_deg), vel_yaw_rad, minf(1.0, ots_dt * 3.5)))
	else:
		_cam_ots_snap_active = false
		_cam_ots_glide_settled = false
		_cam_ots_pitch_offset_deg = 0.0
		_set_ots_mouse_captured(false)
	var cam_off_2d: Vector2 = m.cam.offset
	var sp2_v: Variant = m.get("_cam_spring_pos")
	if sp2_v is Vector2:
		cam_off_2d -= sp2_v as Vector2
	var target_2d: Vector2 = m.cam.position if is_mm_edit else (m.cam.position + cam_off_2d)
	# Undo 2D elevation pixel bias so 3D target stays cleanly locked on actual (X, Z) floor!
	var hero_ground_y: float = 1.15
	var focus_y: float = 1.15
	if not is_mm_edit and not m.intro_pan_active and not m.player_ent.is_empty():
		var pw: Vector2 = m.player_ent.get("wpos", target_2d)
		var pey: float = float(m.player_ent.get("visual_elev_y", 0.0))
		target_2d.y -= pey
		if ots_t > 0.001:
			# Anchor pivot directly onto hero wpos in Band-3 OTS so 2D parallax & lead never cause orbit wobble!
			target_2d = target_2d.lerp(pw, ots_t)
		var cam_hy: float = sample_height_3d(pw)
		var cam_air: bool = bool(m.player_ent.get("platform_jump_active", false)) or (m.realtime != null and m.realtime.is_player_airborne())
		if str(m.player_ent.get("platform_id", "")) != "":
			cam_hy = float(m.player_ent.get("platform_base_y3", cam_hy)) + float(m.player_ent.get("platform_deck_z", 0.0))
		elif cam_air and _is_wpos_over_chasm_3d(pw, m.player_ent.get("pos", Vector2i(-1, -1))):
			cam_hy = float(m.player_ent.get("platform_jump_y3", cam_hy))
		hero_ground_y = cam_hy
		var hz_p: float = maxf(0.0, float(m.player_ent.get("height_z", 0.0)))
		var p_spd_fp: float = (m.player_ent.get("vel", Vector2.ZERO) as Vector2).length()
		var move_ratio_fp: float = clampf(p_spd_fp / 180.0, 0.0, 1.0) if (hz_p <= 0.05) else 0.0
		if move_ratio_fp > 0.05 and not rm_on:
			_fp_bob_phase += delta * 10.5
		var bob_y: float = (sin(_fp_bob_phase) * 0.024 * move_ratio_fp * _cam_fp_blend) if not rm_on else 0.0
		focus_y = cam_hy + lerpf(lerpf(0.85, CAM_OTS_FOCUS_Y_ADD, ots_t), CAM_FP_EYE_H, _cam_fp_blend) + hz_p * _cam_fp_blend + bob_y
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

	var z_prec: float = clampf(float(m.call("get_zoom_precision_factor")), 0.0, 1.0) if m.has_method("get_zoom_precision_factor") else 0.0
	var goal_plat_dist: float = 0.0
	var goal_plat_pitch: float = 0.0
	var smart_zoom_v: Variant = m.get("smart_zoom_enabled")
	var smart_zoom_on: bool = (smart_zoom_v != null and bool(smart_zoom_v))
	if smart_zoom_on and not rm_on and not is_mm_edit and not m.intro_pan_active and not modal_up and not m.player_ent.is_empty():
		var near_plat_or_chasm: bool = (str(m.player_ent.get("platform_id", "")) != "")
		if not near_plat_or_chasm and m.realtime != null and m.realtime.has_method("is_near_moving_platform_or_chasm"):
			near_plat_or_chasm = bool(m.realtime.call("is_near_moving_platform_or_chasm"))
		if near_plat_or_chasm:
			goal_plat_dist = -1.8
			goal_plat_pitch = -1.5
		elif goal_overlook <= 0.1:
			var pw_sz: Vector2 = m.player_ent.get("wpos", target_2d)
			const ENGAGE_R2: float = (4.5 * TILE_SIZE) * (4.5 * TILE_SIZE) # 216 px
			var has_eng_fn: bool = m.has_method("is_monster_player_engaged")
			for e_sz in m.entities:
				if str(e_sz.get("kind", "")) != "MONSTER" or int(e_sz.get("hp", 0)) <= 0:
					continue
				var is_vip_sz: bool = (str(e_sz.get("archetype", "")) == "BOSS" or bool(e_sz.get("is_boss", false)) or bool(e_sz.get("is_overseer", false)))
				if not is_vip_sz:
					continue
				var is_eng_sz: bool = (str(e_sz.get("alert", "")) == "HOSTILE")
				if not is_eng_sz and has_eng_fn:
					is_eng_sz = bool(m.call("is_monster_player_engaged", e_sz))
				if not is_eng_sz:
					continue
				var ew_sz: Vector2 = e_sz["wpos"] if e_sz.has("wpos") else m._grid_to_world(e_sz.get("pos", Vector2i.ZERO))
				if ew_sz.distance_squared_to(pw_sz) <= ENGAGE_R2:
					goal_plat_dist = -0.8
					goal_plat_pitch = -0.8
					break
	_cam_platform_dist = lerpf(_cam_platform_dist, goal_plat_dist, minf(1.0, delta * 2.8))
	_cam_platform_pitch = lerpf(_cam_platform_pitch, goal_plat_pitch, minf(1.0, delta * 2.8))

	if not is_mm_edit and not m.intro_pan_active and not modal_up and not m.player_ent.is_empty() and m.realtime != null:
		var rt_c = m.realtime
		var ad_c: Vector2 = rt_c.aim_dir
		var pv_c: Vector2 = m.player_ent.get("vel", Vector2.ZERO)
		var rm_la: float = 0.55 if rm_on else 1.0
		var aim_reach: float = lerpf(0.65, 1.45, z_prec) * rm_la
		var lead_cap: float = lerpf(1.10, 1.95, z_prec) * rm_la
		var lead_2d: Vector2 = ad_c * aim_reach + (pv_c * 0.0024).limit_length(0.55)
		if ots_t > 0.001:
			lead_2d.x *= lerpf(1.0, 0.45, ots_t)
			if lead_2d.y > 0.0:
				lead_2d.y *= lerpf(1.0, 0.35, ots_t)
		lead_2d = lead_2d.limit_length(lead_cap)
		if _cam_ots_snap_active:
			goal_lookahead = Vector3.ZERO
		else:
			goal_lookahead = Vector3(lead_2d.x, 0.0, lead_2d.y + _cam_overlook_look_z)
		if rt_c.focus_active:
			goal_breath_dist = -1.45
			goal_breath_pitch = -2.0
		elif rt_c.is_player_airborne():
			goal_breath_dist = 0.30
			goal_breath_pitch = 0.35
	else:
		goal_lookahead.z += _cam_overlook_look_z
	_cam_lookahead_3d = _cam_lookahead_3d.lerp(goal_lookahead, minf(1.0, delta * (14.0 if _cam_ots_snap_active else 4.6)))
	_cam_breath_dist = lerpf(_cam_breath_dist, goal_breath_dist, minf(1.0, delta * 6.5))
	_cam_breath_pitch = lerpf(_cam_breath_pitch, goal_breath_pitch, minf(1.0, delta * 6.5))

	if rm_on:
		_cam_ots_shoulder_x = 0.0
	else:
		var goal_shoulder_x: float = 0.0
		if not is_mm_edit and not m.intro_pan_active and not modal_up and not m.player_ent.is_empty():
			goal_shoulder_x = (CAM_OTS_SHOULDER_MAX_M * ots_t * (1.0 - _cam_fp_blend)) if _cam_ots_snap_active else 0.0
		_cam_ots_shoulder_x = lerpf(_cam_ots_shoulder_x, goal_shoulder_x, 1.0 - exp(-(18.0 if rm_on else 7.5) * dt_cam))

	var ots_right_yr: float = deg_to_rad(_cam_yaw_deg)
	var ots_right_3d := Vector3(cos(ots_right_yr), 0.0, -sin(ots_right_yr))
	var goal_3d := Vector3(target_2d.x * SCALE_2D_TO_3D, focus_y, target_2d.y * SCALE_2D_TO_3D) + ots_right_3d * _cam_ots_shoulder_x + _cam_lookahead_3d
	var lerp_rate: float = minf(1.0, delta * (14.0 if not m.intro_pan_active else 9.0))
	var crane_override: bool = false
	var crane_eu: float = 0.0
	var allow_crane: bool = (active and not is_mm_edit and not bool(m.get("clip_mode")) and bool(m.intro_pan_active) and _is_flagship_foundry_map())
	var crane_just_started: bool = false
	if allow_crane and not _crane_glide_active and not _crane_glide_done_for_floor:
		_crane_glide_active = true
		_crane_glide_t = 0.0
		_crane_glide_start_player_2d = m.player_ent.get("wpos", Vector2.ZERO) if not m.player_ent.is_empty() else Vector2.ZERO
		crane_just_started = true
	if _crane_glide_active:
		var cancel_cg: bool = not allow_crane
		if not cancel_cg and not m.player_ent.is_empty():
			var cur_pw_cg: Vector2 = m.player_ent.get("wpos", _crane_glide_start_player_2d)
			if cur_pw_cg.distance_squared_to(_crane_glide_start_player_2d) > 16.0:
				cancel_cg = true
		if cancel_cg:
			_cancel_crane_glide(allow_crane)
		else:
			if not crane_just_started:
				_crane_glide_t += clampf(delta, 0.0, 0.10)
			var u_cg: float = clampf(_crane_glide_t / CRANE_GLIDE_DUR, 0.0, 1.0)
			crane_eu = (4.0 * u_cg * u_cg * u_cg) if u_cg < 0.5 else (1.0 - pow(-2.0 * u_cg + 2.0, 3.0) * 0.5)
			var tp_mold := Vector2i(28, 11)
			var tp_fall := Vector2i(15, 6)
			var tp_hero: Vector2i = m.player_ent.get("pos", Vector2i(13, 5)) if not m.player_ent.is_empty() else Vector2i(13, 5)
			var p0_cg := Vector3((float(tp_mold.x) + 0.5) * TILE_3D, Builder.elev_to_y(int(m.elevation.get(tp_mold, 2))) + 1.0, (float(tp_mold.y) + 0.5) * TILE_3D)
			var p1_cg := Vector3((float(tp_fall.x) + 0.5) * TILE_3D, Builder.elev_to_y(int(m.elevation.get(tp_fall, 4))) + 1.25, (float(tp_fall.y) + 0.5) * TILE_3D)
			var p2_cg := Vector3((float(tp_hero.x) + 0.5) * TILE_3D, Builder.elev_to_y(int(m.elevation.get(tp_hero, 4))) + 0.85, (float(tp_hero.y) + 0.5) * TILE_3D)
			var ctrl_cg: Vector3 = p1_cg * 2.0 - (p0_cg + p2_cg) * 0.5
			var inv_eu: float = 1.0 - crane_eu
			goal_3d = p0_cg * (inv_eu * inv_eu) + ctrl_cg * (2.0 * inv_eu * crane_eu) + p2_cg * (crane_eu * crane_eu)
			lerp_rate = 1.0
			crane_override = true
			if u_cg >= 1.0:
				_crane_glide_active = false
				_crane_glide_done_for_floor = true
				if m.has_method("finish_floor_intro_pan"):
					m.call("finish_floor_intro_pan", false)
	if _cam_peek_active:
		var cancel_peek: bool = is_mm_edit or bool(m.get("clip_mode")) or bool(m.get("intro_pan_active"))
		if not cancel_peek and not m.player_ent.is_empty():
			var cur_pw: Vector2 = m.player_ent.get("wpos", _cam_peek_start_player_2d)
			if cur_pw.distance_squared_to(_cam_peek_start_player_2d) > (24.0 * 24.0):
				cancel_peek = true
		_cam_peek_elapsed += delta
		if cancel_peek or _cam_peek_elapsed >= _cam_peek_hold:
			_cam_peek_active = false
		else:
			var ramp_t: float = minf(0.22, _cam_peek_hold * 0.45)
			var u_in: float = clampf(_cam_peek_elapsed / maxf(0.02, ramp_t), 0.0, 1.0)
			var ease_in: float = u_in * u_in * (3.0 - 2.0 * u_in)
			var peek_off: Vector3 = _cam_peek_target_3d - goal_3d
			var peek_xz := Vector2(peek_off.x, peek_off.z).limit_length(12.0 * TILE_3D)
			var clamped_peek := Vector3(goal_3d.x + peek_xz.x, clampf(_cam_peek_target_3d.y, goal_3d.y - 4.0, goal_3d.y + 4.0), goal_3d.z + peek_xz.y)
			goal_3d = goal_3d.lerp(clamped_peek, ease_in * 0.82)
			lerp_rate = minf(1.0, delta * 7.5)
	_step_overlook_rail_lean(delta, is_mm_edit, modal_up or _cam_ots_snap_active, rm_on, crane_override, focus_y)
	if _overlook_lean_01 > 0.001 and not _cam_ots_snap_active and not crane_override and not is_mm_edit:
		var dir_ov := Vector3(_overlook_vista_center.x - goal_3d.x, 0.0, _overlook_vista_center.z - goal_3d.z)
		dir_ov = dir_ov.normalized() if dir_ov.length_squared() > 0.01 else Vector3(0.0, 0.0, -1.0)
		goal_3d += dir_ov * (OVERLOOK_LOOKAHEAD_M * _overlook_lean_01)
	if _cam_ots_snap_active and not crane_override and not is_mm_edit:
		# Crisp hero tracking in OTS: tight XZ lock so hero never drifts off-shoulder, smooth Y for stairs/jumps!
		var xz_r: float = minf(1.0, delta * 34.0)
		var y_r: float = minf(1.0, delta * 16.0)
		_cam_focus_3d = Vector3(lerpf(_cam_focus_3d.x, goal_3d.x, xz_r), lerpf(_cam_focus_3d.y, goal_3d.y, y_r), lerpf(_cam_focus_3d.z, goal_3d.z, xz_r))
	else:
		_cam_focus_3d = _cam_focus_3d.lerp(goal_3d, lerp_rate)
	_cam_punch_3d = _cam_punch_3d.lerp(Vector3.ZERO, minf(1.0, delta * 14.0))
	const CAM_SPRING_3D_OMEGA: float = 22.0
	if not _cam_spring_pos_3d.is_finite() or not _cam_spring_vel_3d.is_finite():
		_cam_spring_pos_3d = Vector3.ZERO
		_cam_spring_vel_3d = Vector3.ZERO
	var sp3_dt: float = clampf(delta, 0.0, 0.10)
	if sp3_dt > 0.0 and (_cam_spring_pos_3d.length_squared() > 0.0 or _cam_spring_vel_3d.length_squared() > 0.0):
		var sp3_e: float = exp(-CAM_SPRING_3D_OMEGA * sp3_dt)
		var sp3_j: Vector3 = _cam_spring_vel_3d + _cam_spring_pos_3d * CAM_SPRING_3D_OMEGA
		_cam_spring_pos_3d = ((_cam_spring_pos_3d + sp3_j * sp3_dt) * sp3_e).limit_length(0.35)
		_cam_spring_vel_3d = ((_cam_spring_vel_3d - sp3_j * (CAM_SPRING_3D_OMEGA * sp3_dt)) * sp3_e).limit_length(12.0)
	if _cam_spring_pos_3d.length_squared() < 1e-6 and _cam_spring_vel_3d.length_squared() < 1e-4:
		_cam_spring_pos_3d = Vector3.ZERO
		_cam_spring_vel_3d = Vector3.ZERO
	if _cam_nudge_3d.length_squared() > 1e-8:
		_cam_nudge_3d = _cam_nudge_3d.lerp(Vector3.ZERO, minf(1.0, maxf(0.0, delta) * 18.0))
		if _cam_nudge_3d.length_squared() <= 1e-6:
			_cam_nudge_3d = Vector3.ZERO

	var ots_eff: float = 0.0 if (is_mm_edit or m.intro_pan_active or crane_override) else ots_t
	var iso_mod_w: float = 1.0 - ots_eff
	var neg_mod_scale: float = lerpf(1.0, 0.25, ots_eff)
	var eff_breath_dist: float = _cam_breath_dist * (neg_mod_scale if _cam_breath_dist < 0.0 else 1.0) * iso_mod_w
	var eff_plat_dist: float = _cam_platform_dist * (neg_mod_scale if _cam_platform_dist < 0.0 else 1.0) * iso_mod_w
	var eff_breath_pitch: float = _cam_breath_pitch * (neg_mod_scale if _cam_breath_pitch < 0.0 else 1.0) * iso_mod_w
	var eff_plat_pitch: float = _cam_platform_pitch * (neg_mod_scale if _cam_platform_pitch < 0.0 else 1.0) * iso_mod_w

	var zoom_punch_off: float = 0.0
	if _zoom_punch_t > 0.0 and _zoom_punch_dur > 0.001:
		var zpu: float = clampf(_zoom_punch_t / _zoom_punch_dur, 0.0, 1.0)
		zoom_punch_off = _zoom_punch_amt * sin(zpu * PI)
	var goal_dist: float = _zoom_to_cam_dist(m.cam.zoom.x + zoom_punch_off) + eff_breath_dist + _cam_overlook_dist * iso_mod_w + (eff_plat_dist if not is_mm_edit else 0.0)
	if _overlook_lean_01 > 0.001 and not _cam_ots_snap_active and not crane_override and not is_mm_edit:
		goal_dist = minf(goal_dist * lerpf(1.0, 1.0 / OVERLOOK_ZOOM_MULT, _overlook_lean_01), 42.0)
	if not is_mm_edit and not crane_override:
		goal_dist = maxf(goal_dist, lerpf(3.0, 0.0, _cam_fp_blend) if _cam_ots_snap_active else 4.95)
	if crane_override:
		goal_dist = lerpf(28.5, _zoom_to_cam_dist(1.48), crane_eu)
	var dist_rate: float = 18.0 if (zoom_punch_off > 0.001 or rm_on) else (12.0 if crane_override else 9.0)
	_cam_dist = lerpf(_cam_dist, goal_dist, 1.0 - exp(-dist_rate * dt_cam))

	# Heroic angled 3D diorama camera pitch (zoom-coupled 42.5°..35.5°, 39.5° at default 1.48 -> Band-3 OTS 12.0°!)
	var z_norm_p: float = clampf((m.cam.zoom.x - 1.12) / (1.96 - 1.12), 0.0, 1.0)
	var base_pitch_z: float = lerpf(42.5, 35.5, z_norm_p) # equals 39.5 deg at default 1.48!
	if ots_eff > 0.0001:
		base_pitch_z = lerpf(base_pitch_z, lerpf(CAM_OTS_PITCH_DEG, 0.0, _cam_fp_blend), ots_eff)
	var goal_pitch: float = (base_pitch_z + eff_breath_pitch + _cam_overlook_pitch * iso_mod_w + eff_plat_pitch) if not m.intro_pan_active else lerpf(45.5, 34.0, clampf((m.cam.zoom.x - 0.85) / 0.75, 0.0, 1.0))
	if _cam_ots_snap_active and not is_mm_edit and not crane_override:
		goal_pitch = clampf(goal_pitch + _cam_ots_pitch_offset_deg * ots_eff, lerpf(-16.0, -45.0, _cam_fp_blend), lerpf(40.0, 55.0, _cam_fp_blend))
	elif not is_mm_edit and not crane_override:
		goal_pitch = maxf(goal_pitch, 15.5)
	if crane_override:
		goal_pitch = lerpf(44.0, 39.5, crane_eu)
	if _overlook_lean_01 > 0.001 and not _cam_ots_snap_active and not crane_override and not is_mm_edit:
		goal_pitch = lerpf(goal_pitch, OVERLOOK_PITCH_DEG, _overlook_lean_01)
	if is_mm_edit:
		match editor_cam_mode:
			"GAMEPLAY":
				goal_pitch = 39.5
			"TOPDOWN":
				goal_pitch = 85.0
			_:
				goal_pitch = lerpf(58.0, 44.0, clampf((m.cam.zoom.x - 0.45) / 1.05, 0.0, 1.0))
	var goal_yaw: float = editor_cam_yaw_deg if is_mm_edit else (_cam_ots_snap_yaw_deg if (_cam_ots_snap_active and not crane_override) else 0.0)
	if _overlook_lean_01 > 0.001 and not _cam_ots_snap_active and not crane_override and not is_mm_edit and _overlook_vista_center != Vector3.ZERO:
		var dx_ov: float = _overlook_vista_center.x - goal_3d.x
		var dz_ov: float = _overlook_vista_center.z - goal_3d.z
		if dz_ov < -2.0:
			var target_ov_yaw: float = -clampf(rad_to_deg(atan2(dx_ov, maxf(2.0, -dz_ov))), -OVERLOOK_MAX_YAW_DEG, OVERLOOK_MAX_YAW_DEG)
			goal_yaw = lerpf(goal_yaw, target_ov_yaw, _overlook_lean_01)
	var yaw_diff_rad: float = wrapf(deg_to_rad(goal_yaw - _cam_yaw_deg), -PI, PI)
	if _cam_ots_snap_active and ots_t >= 0.96 and absf(yaw_diff_rad) < 0.035 and absf(goal_pitch - _cam_pitch_deg) < 1.5:
		_cam_ots_glide_settled = true
	if _cam_ots_mouse_captured and _cam_ots_glide_settled:
		_cam_pitch_deg = goal_pitch
		_cam_yaw_deg = goal_yaw
	else:
		var pitch_rate: float = 18.0 if rm_on else (8.5 if _cam_ots_snap_active else 6.5)
		_cam_pitch_deg = lerpf(_cam_pitch_deg, goal_pitch, 1.0 - exp(-pitch_rate * dt_cam))
		if absf(yaw_diff_rad) > 0.0009:
			var yaw_rate: float = 18.0 if rm_on else 8.5
			_cam_yaw_deg = rad_to_deg(lerp_angle(deg_to_rad(_cam_yaw_deg), deg_to_rad(goal_yaw), 1.0 - exp(-yaw_rate * dt_cam)))
		else:
			_cam_yaw_deg = goal_yaw

	var pitch_rad: float = deg_to_rad(_cam_pitch_deg)
	var cam_off_dir := Vector3(0.0, sin(pitch_rad), cos(pitch_rad))
	if absf(_cam_yaw_deg) > 0.05:
		cam_off_dir = cam_off_dir.rotated(Vector3.UP, deg_to_rad(_cam_yaw_deg))
	var eff_arm_dist: float = _cam_dist
	if _cam_ots_snap_active and _cam_dist > 0.25 and _cam_dist <= 7.5 and not is_mm_edit and not m.intro_pan_active and not crane_override and not m.player_ent.is_empty() and m.map_w > 0 and m.map_h > 0:
		# Smooth 24-step spring-arm (walls + closed doors + large immovable props) with lateral clearance!
		var arm_orig := Vector3(_cam_focus_3d.x, hero_ground_y + 1.48, _cam_focus_3d.z)
		var arm_right := Vector3(cos(deg_to_rad(_cam_yaw_deg)), 0.0, -sin(deg_to_rad(_cam_yaw_deg))) * 0.26
		var probe_len: float = _cam_dist + 0.35
		var max_prop_r2: float = (_cam_dist + 2.0) * (_cam_dist + 2.0)
		var block_props_xz: Array[Vector2] = []
		for e_bp in m.entities:
			if e_bp.get("kind") == "PROP" and int(e_bp.get("hp", 1)) > 0:
				var pk_bp: String = str(e_bp.get("prop_kind", ""))
				if pk_bp in ["CRUMBLING_PILLAR", "SHRINE", "FORGE_ANVIL", "BOULDER"]:
					var pw_bp: Vector2 = e_bp["wpos"] if e_bp.has("wpos") else m._grid_to_world(e_bp.get("pos", Vector2i.ZERO))
					var px_bp: float = pw_bp.x * SCALE_2D_TO_3D
					var pz_bp: float = pw_bp.y * SCALE_2D_TO_3D
					var dx_fbp: float = px_bp - _cam_focus_3d.x
					var dz_fbp: float = pz_bp - _cam_focus_3d.z
					if dx_fbp * dx_fbp + dz_fbp * dz_fbp <= max_prop_r2:
						block_props_xz.append(Vector2(px_bp, pz_bp))
		var block_furnaces_xz: Array[Vector2] = []
		for fp_arm in _foundry_furnace_positions:
			var fpx_arm: float = fp_arm.x
			var fpz_arm: float = fp_arm.z - 0.45
			var dxf_arm: float = fpx_arm - _cam_focus_3d.x
			var dzf_arm: float = fpz_arm - _cam_focus_3d.z
			if dxf_arm * dxf_arm + dzf_arm * dzf_arm <= max_prop_r2 + 4.0:
				block_furnaces_xz.append(Vector2(fpx_arm, fpz_arm))
		var target_arm: float = _cam_dist
		for si_arm in range(1, 25):
			var d_arm: float = probe_len * (float(si_arm) / 24.0)
			var sp_c: Vector3 = arm_orig + cam_off_dir * d_arm
			var hit_w: bool = false
			for lat_off in [Vector3.ZERO, arm_right, -arm_right]:
				var sp_chk: Vector3 = sp_c + (lat_off as Vector3)
				var gp_arm := Vector2i(int(floor(sp_chk.x / TILE_3D)), int(floor(sp_chk.z / TILE_3D)))
				if gp_arm.x >= 0 and gp_arm.y >= 0 and gp_arm.x < m.map_w and gp_arm.y < m.map_h:
					if m.walls.has(gp_arm):
						var wt_arm: float = float(m.elevation.get(gp_arm, 1)) * 1.15 + 4.2
						if sp_chk.y < wt_arm:
							hit_w = true
							break
					elif m.doors.has(gp_arm) and not bool(m.doors[gp_arm].get("open", false)):
						var dt_arm: float = float(m.elevation.get(gp_arm, 1)) * 1.15 + 3.2
						if sp_chk.y < dt_arm:
							hit_w = true
							break
					elif not m.chasms.has(gp_arm):
						var fl_arm_y: float = Builder.elev_to_y(int(m.elevation.get(gp_arm, 1))) + 0.42
						if sp_chk.y < fl_arm_y:
							hit_w = true
							break
				if sp_chk.y < hero_ground_y + 2.4 and not block_props_xz.is_empty():
					for bp_xz in block_props_xz:
						var dx_bp: float = sp_chk.x - bp_xz.x
						var dz_bp: float = sp_chk.z - bp_xz.y
						if dx_bp * dx_bp + dz_bp * dz_bp <= 0.7225:
							hit_w = true
							break
					if hit_w:
						break
				if sp_chk.y < hero_ground_y + 4.8 and not block_furnaces_xz.is_empty():
					for bf_xz in block_furnaces_xz:
						var dx_bf: float = sp_chk.x - bf_xz.x
						var dz_bf: float = sp_chk.z - bf_xz.y
						if dx_bf * dx_bf + dz_bf * dz_bf <= 1.25:
							hit_w = true
							break
					if hit_w:
						break
			if hit_w:
				target_arm = clampf(d_arm - 0.32, lerpf(1.35, 0.0, _cam_fp_blend), _cam_dist)
				break
		var arm_spd: float = 30.0 if target_arm < _cam_ots_arm_dist else 7.5
		_cam_ots_arm_dist = lerpf(_cam_ots_arm_dist, target_arm, minf(1.0, delta * arm_spd))
		eff_arm_dist = minf(_cam_dist, _cam_ots_arm_dist)
	else:
		_cam_ots_arm_dist = _cam_dist
	var cam_imp: Vector3 = _cam_punch_3d + _cam_nudge_3d + _cam_spring_pos_3d
	var cam_pos_3d: Vector3
	if eff_arm_dist < 0.08:
		cam_pos_3d = _cam_focus_3d + cam_imp * 0.28
		cam3d.look_at_from_position(cam_pos_3d, cam_pos_3d - cam_off_dir * 8.0, Vector3.UP)
	else:
		var cam_off: Vector3 = cam_off_dir * eff_arm_dist
		cam_pos_3d = _cam_focus_3d + cam_off + cam_imp
		if _overlook_lean_01 > 0.001 and not _cam_ots_snap_active and not is_mm_edit and not m.player_ent.is_empty():
			var min_cam_y: float = hero_ground_y + OVERLOOK_MIN_CAM_HEIGHT_ABOVE_PLAYER_M
			if cam_pos_3d.y < min_cam_y:
				cam_pos_3d.y = min_cam_y
		if not is_mm_edit and not m.intro_pan_active and not crane_override and not m.player_ent.is_empty():
			cam_pos_3d.y = maxf(cam_pos_3d.y, hero_ground_y + lerpf(2.55, 0.55, ots_eff))
		cam3d.look_at_from_position(cam_pos_3d, _cam_focus_3d + cam_imp * 0.45, Vector3.UP)
	cam3d.near = lerpf(0.60, lerpf(0.15, 0.10, _cam_fp_blend), ots_eff)

	var goal_fov: float = lerpf(lerpf(CAM_BASE_FOV_DEG, CAM_OTS_FOV_DEG, ots_eff), CAM_FP_FOV_DEG, _cam_fp_blend)
	_cam_base_fov_deg = lerpf(_cam_base_fov_deg, goal_fov, 1.0 - exp(-(18.0 if rm_on else 8.5) * dt_cam))
	cam3d.fov = clampf(_cam_base_fov_deg + ACT3_BREATH_FOV_DEG * _get_act3_breath_weight(), 28.0, 78.0)

	var want_cut_en: float = 0.0 if _cam_ots_snap_active else 1.0
	if absf(want_cut_en - _last_cutaway_enabled) > 0.01:
		_apply_cutaway_enabled(want_cut_en)

	var want_rz: float = lerpf(6.4, 7.4, ots_eff)
	if absf(want_rz - _last_cutaway_rz) > 0.02:
		_last_cutaway_rz = want_rz
		for sm_rz in _cutaway_shader_mats:
			if sm_rz != null and is_instance_valid(sm_rz):
				sm_rz.set_shader_parameter("cutaway_rz", want_rz)
		for mk_rz in ["wall_cathedral", "wall_cap"]:
			var mw_rz: ShaderMaterial = _mats.get(mk_rz) as ShaderMaterial
			if mw_rz != null and is_instance_valid(mw_rz) and not _cutaway_shader_mats.has(mw_rz):
				mw_rz.set_shader_parameter("cutaway_rz", want_rz)

	_cam_fp_hide_hero = (_cam_ots_snap_active and eff_arm_dist < 0.72 and not is_mm_edit and not m.intro_pan_active)
	var fp_vis_ots: float = ots_eff if (not is_mm_edit and not m.intro_pan_active and not crane_override) else 0.0
	_sync_fp_visual_state(fp_vis_ots, _cam_fp_blend if fp_vis_ots > 0.001 else 0.0)
	if _cam_ots_snap_active and not is_mm_edit and not m.intro_pan_active and not crane_override and _current_chapter() >= 5 and is_instance_valid(level_root):
		if not is_instance_valid(_fp_ceiling_root):
			_fp_ceiling_root = Builder.build_foundry_fp_ceiling_canopy(m, _mats)
			level_root.add_child(_fp_ceiling_root)
			var m_peri_fp: ShaderMaterial = _mats.get("_fmat_fp_perimeter_wall") as ShaderMaterial
			if m_peri_fp != null and is_instance_valid(m_peri_fp):
				var map_sz_fp := Vector2(float(maxi(1, _fov_w)) * TILE_3D, float(maxi(1, _fov_h)) * TILE_3D)
				var gi_fp: Texture2D = _get_gi_texture()
				m_peri_fp.set_shader_parameter("fov_tex", _fov_tex)
				m_peri_fp.set_shader_parameter("map_size_3d", map_sz_fp)
				m_peri_fp.set_shader_parameter("gi_tex", gi_fp)
				m_peri_fp.set_shader_parameter("gi_strength", 0.24 if gi_fp != null else 0.0)
				m_peri_fp.set_shader_parameter("bellows_pulse", _bellows_pulse)
				m_peri_fp.set_shader_parameter("pan_reveal", 1.0)
				m_peri_fp.set_shader_parameter("fp_view", fp_vis_ots)
				m_peri_fp.set_shader_parameter("cutaway_enabled", 0.0)
				if not _fov_shader_mats.has(m_peri_fp):
					_fov_shader_mats.append(m_peri_fp)
			var m_canopy_fp: ShaderMaterial = _mats.get("_fmat_foundry_trim_canopy_dark") as ShaderMaterial
			if m_canopy_fp != null and is_instance_valid(m_canopy_fp):
				m_canopy_fp.set_shader_parameter("fp_view", fp_vis_ots)
		_fp_ceiling_root.visible = true
	elif is_instance_valid(_fp_ceiling_root):
		_fp_ceiling_root.visible = false
	if _cam_ots_mouse_captured and is_instance_valid(_cam_ots_reticle) and _cam_ots_reticle.visible:
		_update_ots_reticle_tint()
	_step_fp_weapon_viewmodel(delta)

	# Keep orthogonal real-time shadow frustum centered, dynamically zoomed in OTS/FP (+3.4x texel density!) & texel-snapped!
	if key_light != null:
		var ots_z: float = clampf(_last_fp_vis_ots, 0.0, 1.0)
		var dyn_sh_dist: float = lerpf(25.0, 13.5, ots_z)
		key_light.directional_shadow_max_distance = dyn_sh_dist
		key_light.shadow_normal_bias = lerpf(0.28, 0.14, ots_z)
		var fwd_xz := Vector3.ZERO
		if is_instance_valid(cam3d):
			var cf_s: Vector3 = -cam3d.global_basis.z
			var cf_xz := Vector3(cf_s.x, 0.0, cf_s.z)
			if cf_xz.length_squared() > 0.001:
				fwd_xz = cf_xz.normalized()
		var raw_lp: Vector3 = _cam_focus_3d + fwd_xz * (3.5 * ots_z) + Vector3(12.0, 22.0, 14.0)
		if key_light.is_inside_tree():
			var lb: Basis = key_light.global_basis.orthonormalized()
			var texel_sz: float = (dyn_sh_dist * 2.0) / 1024.0
			var lx: float = floor(raw_lp.dot(lb.x) / texel_sz) * texel_sz
			var ly: float = floor(raw_lp.dot(lb.y) / texel_sz) * texel_sz
			var lz: float = raw_lp.dot(lb.z)
			key_light.global_position = lb.x * lx + lb.y * ly + lb.z * lz
		else:
			key_light.position = raw_lp

func _apply_cutaway_enabled(want_cut_en: float) -> void:
	_last_cutaway_enabled = want_cut_en
	for sm_ce in _cutaway_shader_mats:
		if sm_ce != null and is_instance_valid(sm_ce):
			sm_ce.set_shader_parameter("cutaway_enabled", want_cut_en)
	for mk_ce in ["wall_cathedral", "wall_cap"]:
		var mw_ce: ShaderMaterial = _mats.get(mk_ce) as ShaderMaterial
		if mw_ce != null and is_instance_valid(mw_ce) and not _cutaway_shader_mats.has(mw_ce):
			mw_ce.set_shader_parameter("cutaway_enabled", want_cut_en)
	var va_ce_v: Variant = _cat_data.get("vault_arch_mats")
	if va_ce_v is Array:
		for vam_ce_v in va_ce_v as Array:
			if vam_ce_v is ShaderMaterial and is_instance_valid(vam_ce_v):
				(vam_ce_v as ShaderMaterial).set_shader_parameter("cutaway_enabled", want_cut_en)

func _sync_fp_visual_state(ots_eff: float, fp_blend: float) -> void:
	var oc: float = clampf(ots_eff, 0.0, 1.0)
	var fb: float = clampf(fp_blend, 0.0, 1.0)
	if absf(oc - _last_fp_vis_ots) <= 0.005 and absf(fb - _last_fp_vis_blend) <= 0.005:
		return
	_last_fp_vis_ots = oc
	_last_fp_vis_blend = fb
	for sm_fp in _world_shader_mats:
		if sm_fp != null and is_instance_valid(sm_fp):
			sm_fp.set_shader_parameter("fp_view", oc)
	for gk_fp in ["godray", "godray_cool", "godray_crimson", "godray_slate", "godray_amethyst"]:
		var gm_fp: ShaderMaterial = _mats.get(gk_fp) as ShaderMaterial
		if gm_fp != null and is_instance_valid(gm_fp):
			gm_fp.set_shader_parameter("fp_view", oc)
	for fmk_fp in [
		"iron_deck_plate",
		"_fmat_foundry_trim_world",
		"_fmat_foundry_trim_prop",
		"_fmat_foundry_trim_furnace",
		"_fmat_foundry_trim_hang",
		"_fmat_foundry_trim_oil_cask",
		"_fmat_foundry_trim_canopy_dark",
		"_fmat_foundry_quad_iron",
		"_fmat_foundry_rocks_world",
		"_fmat_foundry_rocks_prop",
		"_fmat_fp_perimeter_wall",
	]:
		var fmm_fp: ShaderMaterial = _mats.get(fmk_fp) as ShaderMaterial
		if fmm_fp != null and is_instance_valid(fmm_fp):
			fmm_fp.set_shader_parameter("fp_view", oc)
	var vp_fp: Viewport = get_viewport() if is_inside_tree() else null
	if vp_fp != null:
		vp_fp.mesh_lod_threshold = lerpf(3.5, 0.80, oc)
	if _fp_env_base_valid and m != null:
		var we_fp := m.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we_fp != null and we_fp.environment != null:
			var env_fp: Environment = we_fp.environment
			var is_f_fp: bool = (_current_chapter() >= 5)
			var k_fp: float = oc if is_f_fp else (oc * 0.45)
			env_fp.fog_density = lerpf(_fp_env_base_fog_density, _fp_env_base_fog_density * 0.28, k_fp)
			env_fp.fog_height = lerpf(_fp_env_base_fog_height, -1.8, k_fp)
			env_fp.fog_height_density = lerpf(_fp_env_base_fog_h_density, 0.03, k_fp)
			env_fp.fog_sky_affect = lerpf(_fp_env_base_fog_sky_affect, 0.04, k_fp)
			env_fp.volumetric_fog_density = lerpf(_fp_env_base_vfog_density, 0.0056 if is_f_fp else 0.0045, k_fp)
			env_fp.volumetric_fog_albedo = _fp_env_base_vfog_albedo.lerp(Color(0.28, 0.17, 0.13) if is_f_fp else Color(0.22, 0.18, 0.17), k_fp)
			env_fp.ssao_detail = (0.42 * oc) if (atmosphere_preset == "CINEMATIC") else _fp_env_base_ssao_detail
			env_fp.ssao_radius = lerpf(_fp_env_base_ssao_radius, 0.72, fb)
		if hero_lantern != null:
			var kl_fp: float = oc if (_current_chapter() >= 5) else (oc * 0.45)
			hero_lantern.light_volumetric_fog_energy = lerpf(_fp_env_base_hero_vfog_en, 0.22, kl_fp)
	_apply_living_env_mood()

func _reset_fp_camera_state() -> void:
	_cam_fp_active = false
	_cam_fp_blend = 0.0
	_cam_fp_hide_hero = false
	_fp_bob_phase = 0.0
	_fp_swing_vis_t = 0.0
	_fp_parry_vis_t = 0.0
	_fp_sway_pos = Vector2.ZERO
	_fp_sway_target = Vector2.ZERO
	_fp_recoil_t = 0.0
	_fp_recoil_amt = 0.0
	_fp_weapon_hero_id = ""
	_fp_weapon_shader_mat = null
	_fp_gauntlet_mi = null
	_fp_charge_mat = null
	_fp_charge_mat_base_albedo = Color.WHITE
	_fp_charge_mat_base_em_on = false
	_fp_charge_mat_base_em_col = Color.BLACK
	_fp_charge_mat_base_em_e = 0.0
	if is_instance_valid(_fp_weapon_root):
		_fp_weapon_root.queue_free()
	_fp_weapon_root = null
	_fp_weapon_pivot = null
	if is_instance_valid(_fp_ceiling_root):
		_fp_ceiling_root.queue_free()
	_fp_ceiling_root = null
	_solid_decor_cache.clear()
	_solid_decor_dirty = true
	_apply_cutaway_enabled(1.0)
	_sync_fp_visual_state(0.0, 0.0)
	if cam3d != null and is_instance_valid(cam3d):
		cam3d.near = 0.60

func get_solid_decor_colliders() -> Array:
	if _solid_decor_dirty:
		_solid_decor_cache.clear()
		var raw_dc: Variant = _level_data.get("solid_decor_colliders", [])
		if raw_dc is Array:
			for it_dc in raw_dc as Array:
				_solid_decor_cache.append(it_dc)
		_solid_decor_dirty = false
	if m != null:
		var lv_dc: Variant = m.get("living")
		if lv_dc != null and lv_dc.has_method("get_stockade_colliders"):
			var st_v: Variant = lv_dc.call("get_stockade_colliders")
			if st_v is Array and not (st_v as Array).is_empty():
				var merged_dc: Array = _solid_decor_cache.duplicate()
				for st_it in st_v as Array:
					merged_dc.append(st_it)
				return merged_dc
	return _solid_decor_cache

func remove_solid_decor_at_tile(tile: Vector2i) -> void:
	var raw_dc: Variant = _level_data.get("solid_decor_colliders", null)
	if raw_dc is Array:
		var arr_dc: Array = raw_dc as Array
		var changed: bool = false
		for i_dc in range(arr_dc.size() - 1, -1, -1):
			var it_v: Variant = arr_dc[i_dc]
			if it_v is Dictionary and (it_v as Dictionary).get("tile", Vector2i(-999, -999)) == tile:
				arr_dc.remove_at(i_dc)
				changed = true
		if changed:
			_solid_decor_dirty = true

func _build_fp_fallback_maul_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.055, 1.05, 0.055)
	st.append_from(bm, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.35, 0.0)))
	var hm := BoxMesh.new()
	hm.size = Vector3(0.36, 0.19, 0.18)
	st.append_from(hm, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.88, 0.0)))
	var mesh_out: ArrayMesh = st.commit()
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.55, 0.54, 0.58)
	fmat.metallic = 0.72
	fmat.roughness = 0.42
	mesh_out.surface_set_material(0, fmat)
	return mesh_out

func _tex_channel_vec4(ch: int) -> Vector4:
	match ch:
		BaseMaterial3D.TEXTURE_CHANNEL_RED:
			return Vector4(1.0, 0.0, 0.0, 0.0)
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN:
			return Vector4(0.0, 1.0, 0.0, 0.0)
		BaseMaterial3D.TEXTURE_CHANNEL_BLUE:
			return Vector4(0.0, 0.0, 1.0, 0.0)
		BaseMaterial3D.TEXTURE_CHANNEL_ALPHA:
			return Vector4(0.0, 0.0, 0.0, 1.0)
		_:
			return Vector4(0.3333, 0.3333, 0.3333, 0.0)

func _rebuild_fp_weapon_mesh(hero_id: String) -> void:
	if not is_instance_valid(_fp_weapon_pivot):
		return
	for ch_w in _fp_weapon_pivot.get_children():
		_fp_weapon_pivot.remove_child(ch_w)
		ch_w.queue_free()
	_fp_weapon_shader_mat = null
	_fp_gauntlet_mi = null
	_fp_charge_mat = null
	_fp_charge_mat_base_albedo = Color.WHITE
	_fp_charge_mat_base_em_on = false
	_fp_charge_mat_base_em_col = Color.BLACK
	_fp_charge_mat_base_em_e = 0.0
	_fp_weapon_hero_id = hero_id

	var glb_path: String = "res://models/weapons/war_hammer.glb"
	var sc_w: float = 0.44
	var off_w := Vector3(0.0, -0.08, 0.0)
	var rot_deg_w := Vector3(-18.0, 28.0, 8.0)
	var grip_local_y: float = 0.42
	match hero_id:
		"night_veil":
			glb_path = "res://models/weapons/dagger.glb"
			sc_w = 0.80
			off_w = Vector3(0.0, 0.02, 0.0)
			rot_deg_w = Vector3(-22.0, 18.0, 10.0)
		"cinder_pact":
			glb_path = "res://models/weapons/alchemist_bellows.glb"
			sc_w = 0.44
			off_w = Vector3(0.0, -0.04, 0.0)
			rot_deg_w = Vector3(-18.0, -14.0, 6.0)
		"rime_court":
			glb_path = "res://models/weapons/spire_staff.glb"
			sc_w = 0.34
			off_w = Vector3(0.0, -0.10, 0.0)
			rot_deg_w = Vector3(-16.0, 8.0, 6.0)

	var w_mesh: Mesh = _extract_glb_mesh(glb_path) if ResourceLoader.exists(glb_path) else null
	if w_mesh == null:
		w_mesh = _build_fp_fallback_maul_mesh()
		sc_w = 0.50
		off_w = Vector3(0.0, -0.06, 0.0)
		rot_deg_w = Vector3(-18.0, 28.0, 8.0)

	var mi_w := MeshInstance3D.new()
	mi_w.name = "FPWeaponMesh"
	mi_w.mesh = w_mesh
	mi_w.position = off_w
	mi_w.rotation_degrees = rot_deg_w
	mi_w.scale = Vector3.ONE * sc_w
	mi_w.lod_bias = 4.0
	mi_w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi_w.layers = 2
	var sc_cnt: int = w_mesh.get_surface_count()
	if sc_cnt > 0:
		var tip_si: int = sc_cnt - 1
		var src_mat: Material = mi_w.get_active_material(tip_si)
		if hero_id == "crag_forge" and ResourceLoader.exists("res://shaders/diorama_3d_fp_weapon.gdshader") and src_mat is StandardMaterial3D:
			var sm_src := src_mat as StandardMaterial3D
			var sh_wpn := load("res://shaders/diorama_3d_fp_weapon.gdshader") as Shader
			if sh_wpn != null:
				var w_smat := ShaderMaterial.new()
				w_smat.shader = sh_wpn
				w_smat.set_shader_parameter("albedo_color", sm_src.albedo_color)
				w_smat.set_shader_parameter("roughness_val", sm_src.roughness)
				w_smat.set_shader_parameter("metallic_val", sm_src.metallic)
				w_smat.set_shader_parameter("normal_scale", sm_src.normal_scale if sm_src.normal_enabled else 1.0)
				if sm_src.albedo_texture != null:
					w_smat.set_shader_parameter("albedo_tex", sm_src.albedo_texture)
					w_smat.set_shader_parameter("has_albedo_tex", true)
				if sm_src.normal_texture != null:
					w_smat.set_shader_parameter("normal_tex", sm_src.normal_texture)
					w_smat.set_shader_parameter("has_normal_tex", true)
				if sm_src.roughness_texture != null:
					w_smat.set_shader_parameter("rough_tex", sm_src.roughness_texture)
					w_smat.set_shader_parameter("has_rough_tex", true)
					w_smat.set_shader_parameter("rough_channel", _tex_channel_vec4(sm_src.roughness_texture_channel))
				if sm_src.metallic_texture != null:
					w_smat.set_shader_parameter("metal_tex", sm_src.metallic_texture)
					w_smat.set_shader_parameter("has_metal_tex", true)
					w_smat.set_shader_parameter("metal_channel", _tex_channel_vec4(sm_src.metallic_texture_channel))
				w_smat.set_shader_parameter("head_y_min", 0.84)
				w_smat.set_shader_parameter("head_y_max", 0.96)
				w_smat.set_shader_parameter("charge_01", 0.0)
				w_smat.set_shader_parameter("sweet_spot", 0.0)
				w_smat.set_shader_parameter("heat_pulse", 0.0)
				mi_w.set_surface_override_material(tip_si, w_smat)
				_fp_weapon_shader_mat = w_smat
		if _fp_weapon_shader_mat == null and src_mat is StandardMaterial3D:
			var dup_m: StandardMaterial3D = (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
			_fp_charge_mat = dup_m
			_fp_charge_mat_base_albedo = dup_m.albedo_color
			_fp_charge_mat_base_em_on = dup_m.emission_enabled
			_fp_charge_mat_base_em_col = dup_m.emission
			_fp_charge_mat_base_em_e = dup_m.emission_energy_multiplier
			mi_w.set_surface_override_material(tip_si, dup_m)
	_fp_weapon_pivot.add_child(mi_w)
	# Mount sculpted dark-iron/leather armored gauntlet gripping Torvald's hammer shaft (lazy, +0 Iso/OTS MIs!)
	if hero_id == "crag_forge" and ResourceLoader.exists("res://models/weapons/fp_gauntlet_arm.glb"):
		var g_mesh: Mesh = _extract_glb_mesh("res://models/weapons/fp_gauntlet_arm.glb")
		if g_mesh != null:
			var g_mi := MeshInstance3D.new()
			g_mi.name = "FPGauntletArmMesh"
			g_mi.mesh = g_mesh
			var g_basis: Basis = Basis.from_euler(Vector3(deg_to_rad(rot_deg_w.x), deg_to_rad(rot_deg_w.y), deg_to_rad(rot_deg_w.z)))
			g_mi.position = off_w + g_basis * Vector3(0.0, grip_local_y * sc_w, 0.0)
			g_mi.rotation_degrees = rot_deg_w
			g_mi.scale = Vector3.ONE * 0.92
			g_mi.lod_bias = 4.0
			g_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			g_mi.layers = 2
			g_mi.material_override = Builder._make_foundry_trim_mat(_mats, "_fmat_foundry_trim_fp_arm", 0.35, 0.55, 0.25, 0.42, 0.14, 0.24)
			_fp_weapon_pivot.add_child(g_mi)
			_fp_gauntlet_mi = g_mi
	_disable_shadows_recursive(_fp_weapon_root)
	_set_visual_layers_recursive(_fp_weapon_root, 2)

func _step_fp_weapon_viewmodel(delta: float) -> void:
	if not _cam_fp_hide_hero or cam3d == null or not is_instance_valid(cam3d):
		if is_instance_valid(_fp_weapon_root):
			_fp_weapon_root.visible = false
		return
	if not is_instance_valid(_fp_weapon_root):
		_fp_weapon_root = Node3D.new()
		_fp_weapon_root.name = "FirstPersonWeaponRoot"
		cam3d.add_child(_fp_weapon_root)
		_fp_weapon_pivot = Node3D.new()
		_fp_weapon_pivot.name = "WeaponPivot"
		_fp_weapon_pivot.position = Vector3(0.58, -0.50, -0.66)
		_fp_weapon_root.add_child(_fp_weapon_pivot)
	_fp_weapon_root.visible = true

	var fp_state: Dictionary = {}
	if m != null and m.realtime != null and m.realtime.has_method("get_fp_weapon_state"):
		var st_v: Variant = m.realtime.call("get_fp_weapon_state")
		if st_v is Dictionary:
			fp_state = st_v as Dictionary
	var hero_id: String = str(fp_state.get("hero_id", ""))
	if hero_id == "" and m != null and not m.player_ent.is_empty():
		hero_id = str(m.player_ent.get("hero_id", ""))
	if hero_id == "" and m != null:
		var hd_fp: Variant = m.get("hero_data")
		if hd_fp is Dictionary:
			hero_id = str((hd_fp as Dictionary).get("id", ""))
	if hero_id == "" and m != null:
		var sh_fp: Variant = m.get("selected_hero")
		if sh_fp is Dictionary:
			hero_id = str((sh_fp as Dictionary).get("id", ""))
	if hero_id == "":
		hero_id = "crag_forge"
	if hero_id != _fp_weapon_hero_id:
		_rebuild_fp_weapon_mesh(hero_id)

	var swing_t: float = float(fp_state.get("swing_t", 0.0))
	var swing_dur: float = maxf(0.08, float(fp_state.get("swing_dur", 0.24)))
	var swing_dir: float = float(fp_state.get("swing_dir", 1.0))
	var swing_heavy: bool = bool(fp_state.get("swing_heavy", false))
	var charge_01: float = clampf(float(fp_state.get("charge_01", 0.0)), 0.0, 1.0)
	var sweet_spot: bool = bool(fp_state.get("sweet_spot", false))
	var guard_active: bool = bool(fp_state.get("guard_active", false))
	var parry_flash_t: float = float(fp_state.get("parry_flash_t", 0.0))
	var move_01: float = clampf(float(fp_state.get("move_01", 0.0)), 0.0, 1.0)
	_fp_swing_vis_t = swing_t
	_fp_parry_vis_t = parry_flash_t

	var rm_fp: bool = (m != null and bool(m.get("reduced_motion_enabled")))
	var sway_x: float = (cos(_fp_bob_phase * 0.5) * 0.018 * move_01) if not rm_fp else 0.0
	var sway_y: float = (sin(_fp_bob_phase) * 0.016 * move_01) if not rm_fp else 0.0
	if rm_fp:
		_fp_sway_target = Vector2.ZERO
		_fp_sway_pos = Vector2.ZERO
	else:
		_fp_sway_target = _fp_sway_target.lerp(Vector2.ZERO, minf(1.0, delta * 9.0))
		_fp_sway_pos = _fp_sway_pos.lerp(_fp_sway_target, minf(1.0, delta * 14.0))
	var rec_kick: float = 0.0
	if _fp_recoil_t > 0.0:
		_fp_recoil_t = maxf(0.0, _fp_recoil_t - delta)
		if not rm_fp:
			rec_kick = sin(clampf(_fp_recoil_t / 0.16, 0.0, 1.0) * PI) * _fp_recoil_amt * 0.09
		if _fp_recoil_t <= 0.0:
			_fp_recoil_amt = 0.0
	var target_pos := Vector3(0.58 + sway_x + _fp_sway_pos.x, -0.50 + sway_y + _fp_sway_pos.y - rec_kick * 0.35, -0.66 + rec_kick)
	var target_rot := Vector3(_fp_sway_pos.y * 1.4 - rec_kick * 0.9, _fp_sway_pos.x * 1.6, 0.0)
	var lerp_spd: float = 14.0

	if swing_t > 0.001:
		var u_sw: float = clampf(1.0 - swing_t / swing_dur, 0.0, 1.0)
		lerp_spd = 26.0
		if not swing_heavy:
			var sweep: float = lerpf(swing_dir * 0.36, -swing_dir * 0.52, sin(minf(1.0, u_sw * 1.15) * PI * 0.5))
			var arc_fwd: float = -0.18 * sin(u_sw * PI)
			target_pos = Vector3(0.44 + sweep * 0.56, -0.50 + 0.06 * sin(u_sw * PI), -0.68 + arc_fwd)
			target_rot = Vector3(-0.32 * sin(u_sw * PI), sweep * 1.25, swing_dir * lerpf(-0.45, 0.85, u_sw))
		else:
			var slam_u: float = clampf(u_sw / 0.45, 0.0, 1.0)
			var slam_w: float = (slam_u * slam_u) if u_sw < 0.45 else maxf(0.0, 1.0 - (u_sw - 0.45) / 0.55)
			target_pos = Vector3(lerpf(0.58, 0.22, slam_w), lerpf(-0.34, -0.62, slam_w), lerpf(-0.68, -0.88, slam_w))
			target_rot = Vector3(lerpf(0.21, -0.91, slam_w), lerpf(-0.17, 0.21, slam_w), lerpf(-0.24, 0.17, slam_w))
	elif charge_01 > 0.01:
		var jit: float = (sin(_time * 42.0) * 0.004) if (sweet_spot and not rm_fp) else 0.0
		target_pos = Vector3(0.58, -0.50, -0.66).lerp(Vector3(0.62 + jit, -0.34 + jit, -0.68), charge_01)
		target_rot = Vector3(0.21 * charge_01, -0.17 * charge_01, -0.24 * charge_01)
	elif guard_active or parry_flash_t > 0.001:
		var pf_u: float = clampf(parry_flash_t / 0.28, 0.0, 1.0)
		lerp_spd = 26.0 if parry_flash_t > 0.001 else 16.0
		target_pos = Vector3(0.14, -0.38 + 0.05 * pf_u, -0.72 - 0.14 * pf_u)
		target_rot = Vector3(-0.17 - 0.24 * pf_u, 0.42, 0.66 - 0.20 * pf_u)

	if is_instance_valid(_fp_weapon_pivot):
		var blend_w: float = minf(1.0, delta * lerp_spd)
		_fp_weapon_pivot.position = _fp_weapon_pivot.position.lerp(target_pos, blend_w)
		_fp_weapon_pivot.rotation = _fp_weapon_pivot.rotation.lerp(target_rot, blend_w)

	if _fp_weapon_shader_mat != null and is_instance_valid(_fp_weapon_shader_mat):
		var chap_wpn: int = _current_chapter()
		var bounce_c := Color(0.18, 0.22, 0.28)
		var hot_w: float = 0.0
		var moon_exp: float = 0.0
		if chap_wpn >= 5 and is_instance_valid(cam3d):
			var cp_w: Vector3 = cam3d.global_position
			var near_hot_d2: float = 9999.0
			for bf_pw in _foundry_furnace_positions:
				var hd2: float = cp_w.distance_squared_to(bf_pw)
				if hd2 < near_hot_d2:
					near_hot_d2 = hd2
			hot_w = clampf(1.0 - sqrt(near_hot_d2) / 14.0, 0.0, 1.0)
			bounce_c = Color(0.18, 0.20, 0.24).lerp(Color(0.42, 0.18, 0.07), maxf(0.32, hot_w))
			var dome_v: Variant = _mats.get("_fmat_fp_caldera_dome")
			if dome_v is ShaderMaterial:
				var oculus_v: Variant = (dome_v as ShaderMaterial).get_shader_parameter("sky_oculus_strength")
				if oculus_v != null and float(oculus_v) > 0.5:
					moon_exp = clampf((24.0 - cp_w.z) / 14.0, 0.0, 1.0) * (1.0 - hot_w * 0.55)
		_fp_weapon_shader_mat.set_shader_parameter("charge_01", charge_01)
		_fp_weapon_shader_mat.set_shader_parameter("sweet_spot", 1.0 if sweet_spot else 0.0)
		_fp_weapon_shader_mat.set_shader_parameter("heat_pulse", 0.5 + 0.5 * sin(_time * 18.0))
		_fp_weapon_shader_mat.set_shader_parameter("env_bounce_col", bounce_c)
		_fp_weapon_shader_mat.set_shader_parameter("bellows_pulse", _bellows_pulse if chap_wpn >= 5 else 0.0)
		_fp_weapon_shader_mat.set_shader_parameter("moonlight_expose", moon_exp)
	elif _fp_charge_mat != null and is_instance_valid(_fp_charge_mat):
		if sweet_spot:
			_fp_charge_mat.albedo_color = _fp_charge_mat_base_albedo.lerp(Color(1.0, 0.86, 0.62), 0.14)
			_fp_charge_mat.emission_enabled = true
			_fp_charge_mat.emission = Color(0.82, 0.38, 0.06)
			_fp_charge_mat.emission_energy_multiplier = 0.16 + 0.06 * sin(_time * 18.0)
		elif charge_01 > 0.02:
			_fp_charge_mat.albedo_color = _fp_charge_mat_base_albedo.lerp(Color(1.0, 0.88, 0.68), 0.06 * charge_01)
			_fp_charge_mat.emission_enabled = true
			_fp_charge_mat.emission = Color(0.75, 0.32, 0.05)
			_fp_charge_mat.emission_energy_multiplier = minf(0.10, charge_01 * 0.10)
		else:
			_fp_charge_mat.albedo_color = _fp_charge_mat_base_albedo
			_fp_charge_mat.emission_enabled = _fp_charge_mat_base_em_on
			_fp_charge_mat.emission = _fp_charge_mat_base_em_col
			_fp_charge_mat.emission_energy_multiplier = _fp_charge_mat_base_em_e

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
				if e_kind == "PLAYER":
					rn3.visible = not _cam_fp_hide_hero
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
				else:
					var wg_now: float = 0.0
					if vis_alive:
						var wt_g: float = float(e.get("windup_timer", 0.0))
						if wt_g > 0.001:
							var wtot_g: float = maxf(0.1, float(e.get("windup_total", 0.7)))
							var urg_g: float = clampf(1.0 - (wt_g / wtot_g), 0.0, 1.0)
							wg_now = smoothstep(0.74, 0.96, urg_g)
					var last_wg: float = float(md.get("last_windup_glint", 0.0))
					if absf(wg_now - last_wg) > 0.002 or (wg_now == 0.0 and last_wg != 0.0):
						md["last_windup_glint"] = wg_now
						var gm_arr_v: Variant = md.get("glint_mats")
						if gm_arr_v is Array:
							for gm_v in (gm_arr_v as Array):
								if gm_v is ShaderMaterial:
									(gm_v as ShaderMaterial).set_shader_parameter("windup_glint", wg_now)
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
				var seat_dy: float = -0.18 if (pk_p == "BOULDER" and not over_chasm and _current_chapter() >= 5) else 0.0
				pn3.position.y = hz_3d + tip_dy + seat_dy
				if pk_p != "BOULDER":
					pn3.rotation.x = t_pitch
					pn3.rotation.z = t_roll
				elif not over_chasm and hz_3d < 0.08 and diorama_history != null:
					if _boulder_prev_wpos.has(eid):
						var prev_bw: Vector2 = _boulder_prev_wpos[eid] as Vector2
						var bdist: float = w2.distance_to(prev_bw)
						if bdist >= 10.0 and bdist < 192.0:
							stamp_history_trail(w2, 0.62, 0.52)
							_boulder_prev_wpos[eid] = w2
						elif bdist >= 192.0:
							_boulder_prev_wpos[eid] = w2
					else:
						_boulder_prev_wpos[eid] = w2
			if vis_alive_p and mm_sh != null and sh_idx < ENTITY_SHADOW_CAP and (on_plat or not over_chasm):
				var psh_y: float = (pos3.y + plat_deck_z + 0.025) if on_plat else (pos3.y + 0.015)
				var pssc_p: float = clampf(1.0 - (air_z_ctx if on_plat else hz_3d) * 0.24, 0.42, 1.0)
				var prad_p: float = float(pd.get("shadow_radius", 0.66)) * pssc_p
				mm_sh.set_instance_transform(sh_idx, Transform3D(Basis.from_scale(Vector3(prad_p, 1.0, prad_p)), Vector3(pos3.x, psh_y, pos3.z)))
				sh_idx += 1
			if pd.has("foundry_brazier_mi"):
				var bz_lit_now: bool = (pk_p == "BRAZIER" and bool(e.get("lit", true)) and not bool(e.get("tipped", false)))
				if bz_lit_now != bool(pd.get("foundry_brazier_lit", true)):
					pd["foundry_brazier_lit"] = bz_lit_now
					var bz_mi_u := pd.get("foundry_brazier_mi") as MeshInstance3D
					if is_instance_valid(bz_mi_u) and bz_mi_u.mesh != null:
						var bz_m_new: Material = Builder._make_foundry_trim_emit_mat(_mats, "_fmat_foundry_trim_emit", 1.25, 0.45) if bz_lit_now else Builder._make_foundry_trim_mat(_mats, "_fmat_foundry_trim_prop", 0.62, 0.44)
						for bsi_u in range(bz_mi_u.mesh.get_surface_count()):
							if bz_mi_u.mesh.surface_get_name(bsi_u).strip_edges().to_lower() == "ember":
								bz_mi_u.set_surface_override_material(bsi_u, bz_m_new)
			if bool(pd.get("is_brazier", false)) and vis_alive_p and bool(e.get("lit", true)) and not bool(e.get("tipped", false)):
				var bfp := Vector3(pos3.x, pos3.y + 0.78 + hz_3d, pos3.z)
				var bf_flare: float = _get_wow_brazier_flare_weight()
				var bf_sx: float = 1.0 + bf_flare * 0.36
				var bf_sy: float = 1.0 + bf_flare * 0.54
				var bf_ylift: float = bf_flare * 0.22
				if mm_bf != null and bf_idx + 1 < BRAZIER_FLAME_CAP:
					mm_bf.set_instance_transform(bf_idx, Transform3D(Basis.from_scale(Vector3(1.08 * bf_sx, 1.38 * bf_sy, 1.0)), bfp + Vector3(0.0, bf_ylift, 0.0)))
					bf_idx += 1
					mm_bf.set_instance_transform(bf_idx, Transform3D(Basis.from_scale(Vector3(0.8424 * bf_sx, 1.1316 * bf_sy, 1.0)), bfp + Vector3(0.1512, -0.0966 + bf_ylift * 0.75, 0.09)))
					bf_idx += 1
				if mm_bs != null and bs_idx < BRAZIER_SMOKE_CAP:
					mm_bs.set_instance_transform(bs_idx, Transform3D(Basis.from_scale(Vector3(1.2096, 1.449, 1.0)), bfp + Vector3(-0.054, 0.7728, -0.06)))
					bs_idx += 1
			var sorb: Variant = pd.get("shrine_orb")
			var smat_o: StandardMaterial3D = pd.get("shrine_mat") as StandardMaterial3D
			if is_instance_valid(sorb) and smat_o != null:
				var is_used_sh: bool = bool(e.get("used", false))
				var orb_n := sorb as Node3D
				var is_f_sh: bool = bool(pd.get("is_foundry_shrine", false))
				if is_f_sh:
					orb_n.set_meta("used", is_used_sh)
					if is_used_sh:
						orb_n.position.y = 1.12
						smat_o.albedo_color = Color(0.18, 0.18, 0.22)
						smat_o.emission_enabled = false
						smat_o.rim_enabled = false
						smat_o.backlight_enabled = false
					else:
						smat_o.albedo_color = Color(0.28, 0.10, 0.38)
						smat_o.emission_enabled = true
						smat_o.rim_enabled = true
						smat_o.backlight_enabled = false
				elif is_used_sh:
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
		_boulder_prev_wpos.erase(seid)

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
	if not in_water and not in_oil and (_hero_wet_level > 0.12 or _hero_oil_level > 0.12) and diorama_history != null:
		var hw2_step: Vector2 = ent.get("wpos", Vector2(pos3.x / SCALE_2D_TO_3D, pos3.z / SCALE_2D_TO_3D))
		if _hero_prev_wet_step_valid:
			var hstep_d: float = hw2_step.distance_to(_hero_prev_wet_step_wpos)
			if hstep_d >= 18.0 and hstep_d < 192.0:
				var wl_k: float = maxf(_hero_wet_level, _hero_oil_level)
				stamp_history_trail(hw2_step, 0.34, clampf(wl_k * 0.62, 0.18, 0.60))
				stamp_history_wet(hw2_step, 0.28, clampf(wl_k * 0.50, 0.14, 0.48))
				_hero_prev_wet_step_wpos = hw2_step
			elif hstep_d >= 192.0:
				_hero_prev_wet_step_wpos = hw2_step
		else:
			_hero_prev_wet_step_wpos = hw2_step
			_hero_prev_wet_step_valid = true
	else:
		_hero_prev_wet_step_valid = false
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
	if gp_changed and _hero_prev_gp != Vector2i(-999, -999) and active and not m.intro_pan_active and (absi(gp.x - _hero_prev_gp.x) + absi(gp.y - _hero_prev_gp.y)) <= 2:
		if str(m.surfaces.get(gp, "")) == "WET":
			_spawn_foundry_ripple_ring_3d(Vector3(pos3.x, pos3.y + 0.035, pos3.z), 0.72, 1.25, 0.38, Vector3(0.62, 0.88, 1.0), 0.50, false, 0.28)
		elif in_oil and diorama_history != null:
			var hw2_oil: Vector2 = ent.get("wpos", Vector2(pos3.x / SCALE_2D_TO_3D, pos3.z / SCALE_2D_TO_3D))
			stamp_history_trail(hw2_oil, 0.28, 0.38)
			stamp_history_wet(hw2_oil, 0.30, 0.42)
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
	rig.set_env_coupling(_hero_wet_level, _hero_fire_glow, combined_soot, pos3.y, vel_local, wind_local, _hero_oil_level)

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
		var ots_blend_p: float = clampf((m.cam.zoom.x - 1.96) / (2.65 - 1.96), 0.0, 1.0) if m.cam != null else 0.0
		var pitch_w_p: float = maxf(_cam_fp_blend, ots_blend_p * 0.45)
		if pitch_w_p > 0.05:
			aim_p = clampf(aim_p + clampf(-_cam_ots_pitch_offset_deg / 38.0, -0.75, 1.0) * pitch_w_p, -0.85, 1.0)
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
	var tgt_dread: float = 0.0
	var tgt_overhead: float = 0.0
	var best_ov_lx: float = 0.0
	var foundry_liv: Variant = m.living
	var foundry_liv_on: bool = (foundry_liv != null and foundry_liv.has_method("is_active_foundry") and bool(foundry_liv.is_active_foundry()))
	if foundry_liv_on and int(foundry_liv.get("_act")) == 2:
		tgt_dread = 0.32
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
		var is_stalker_e: bool = bool(ed.get("is_stalker", false))
		if de2 > 100.0 or ((not is_stalker_e) and de2 > 72.25): # > 10m stalker / > 8.5m normal
			continue
		if is_stalker_e:
			var st_d: float = clampf(1.0 - (sqrt(maxf(0.0, de2)) - 3.0) / 7.5, 0.75, 1.0)
			if st_d > tgt_dread:
				tgt_dread = st_d
		if bool(ed.get("overhead_threat", false)) and de2 <= 72.25:
			var ov_ed: float = clampf(1.0 - sqrt(maxf(0.0, de2)) / 8.5, 0.45, 1.0)
			if ov_ed > tgt_overhead:
				tgt_overhead = ov_ed
				var inv_ov_e: float = 1.0 / maxf(0.25, sqrt(de2))
				best_ov_lx = (edx * cos_y - edz * sin_y) * inv_ov_e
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
			if de < 7.5:
				var wk_e: String = str(ed.get("windup_kind", ""))
				var arch_e: String = str(ed.get("archetype", ""))
				if wk_e == "BRUTE_CHARGE" or wk_e == "SHIELD_BASH" or wk_e == "HEAVY_SLAM" or arch_e == "BOSS" or arch_e == "FOUNDRY_BRUTE" or bool(ed.get("is_overseer", false)) or bool(ed.get("is_boss", false)):
					var dr_w: float = clampf(0.55 + (1.0 - de / 7.5) * 0.40, 0.55, 0.95)
					if dr_w > tgt_dread:
						tgt_dread = dr_w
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

	# 1d. Armed Overhead Chandeliers & Foundry Swinging Crane Hooks (<= 2.2 tiles -> overhead_threat & rafter glance!)
	var ch_ov_list: Variant = m.get("chandeliers")
	if ch_ov_list is Array and not (ch_ov_list as Array).is_empty():
		for ch_ov_raw in (ch_ov_list as Array):
			if not (ch_ov_raw is Dictionary):
				continue
			var ch_ov := ch_ov_raw as Dictionary
			if bool(ch_ov.get("dropped", false)) or not ch_ov.has("pos"):
				continue
			var cp_ov: Vector2i = ch_ov["pos"]
			var odx: float = (float(cp_ov.x) + 0.5) * TILE_3D - px3
			var odz: float = (float(cp_ov.y) + 0.5) * TILE_3D - pz3
			var od2: float = odx * odx + odz * odz
			if od2 <= 19.36: # <= 2.2 tiles (4.4m)
				var ov_c: float = clampf(1.0 - sqrt(od2) / 4.8, 0.32, 1.0)
				if ov_c > tgt_overhead:
					tgt_overhead = ov_c
					var inv_oc: float = 1.0 / maxf(0.35, sqrt(od2))
					best_ov_lx = (odx * cos_y - odz * sin_y) * inv_oc
	if foundry_liv_on:
		var hk_list: Variant = foundry_liv.get("_hooks")
		if hk_list is Array and not (hk_list as Array).is_empty():
			for hk_raw in (hk_list as Array):
				if not (hk_raw is Dictionary):
					continue
				var hk_d := hk_raw as Dictionary
				if (not bool(hk_d.get("active", true))) or (not bool(hk_d.get("available", true))) or (not hk_d.has("tile")):
					continue
				var hp_ov: Vector2i = hk_d["tile"]
				var hdx_o: float = (float(hp_ov.x) + 0.5) * TILE_3D - px3
				var hdz_o: float = (float(hp_ov.y) + 0.5) * TILE_3D - pz3
				var hd2_o: float = hdx_o * hdx_o + hdz_o * hdz_o
				if hd2_o <= 19.36:
					var ov_h: float = clampf(1.0 - sqrt(hd2_o) / 4.8, 0.28, 0.95)
					if ov_h > tgt_overhead:
						tgt_overhead = ov_h
						var inv_oh: float = 1.0 / maxf(0.35, sqrt(hd2_o))
						best_ov_lx = (hdx_o * cos_y - hdz_o * sin_y) * inv_oh

	if tgt_overhead > 0.55 and _portrait_rear_glance_cd <= 0.0 and ui_node != null and ui_node.has_method("glance_portrait_toward"):
		ui_node.glance_portrait_toward(clampf(best_ov_lx, -0.5, 0.5), 0.92, 0.55)
		_portrait_rear_glance_cd = 3.2
	elif (urgent_windup or rear_urgent) and _portrait_rear_glance_cd <= 0.0 and ui_node != null and ui_node.has_method("glance_portrait_toward"):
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
	var tgt_steam: float = 0.0
	var has_gases_s: bool = not gases.is_empty()
	if has_surfs or has_gases_s:
		for sy in range(-1, 2):
			var sny: int = gp.y + sy
			for sx in range(-1, 2):
				var sp_s := Vector2i(gp.x + sx, sny)
				var is_st_tile: bool = false
				if has_surfs:
					var sf_s: Variant = surfs.get(sp_s)
					if sf_s == "STEAM" or sf_s == "SCALDING_STEAM":
						is_st_tile = true
				if not is_st_tile and has_gases_s and gases.has(sp_s):
					var gs_v: Variant = gases[sp_s]
					var gs_k: Variant = (gs_v as Dictionary).get("kind", "") if (gs_v is Dictionary) else gs_v
					if gs_k == "STEAM" or gs_k == "SCALDING_STEAM":
						is_st_tile = true
				if is_st_tile:
					var st_w_s: float = 1.0 if (sx == 0 and sy == 0) else (0.62 if (sx == 0 or sy == 0) else 0.36)
					if st_w_s > tgt_steam:
						tgt_steam = st_w_s
	if _lingering_steam_timer > 0.0 and pos3.distance_squared_to(_lingering_steam_center_3d) <= 20.25:
		tgt_steam = maxf(tgt_steam, clampf(_lingering_steam_timer * 0.45, 0.28, 0.85))
	var tgt_guard_brace: float = 1.0 if (rt != null and bool(rt.guard_active)) else 0.0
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
	_portrait_light_dict["steam_haze"] = lerpf(float(_portrait_light_dict.get("steam_haze", 0.0)), tgt_steam, clampf(dt * 7.5, 0.0, 1.0))
	_portrait_light_dict["dread_level"] = lerpf(float(_portrait_light_dict.get("dread_level", 0.0)), tgt_dread, clampf(dt * 9.0, 0.0, 1.0))
	_portrait_light_dict["overhead_threat"] = lerpf(float(_portrait_light_dict.get("overhead_threat", 0.0)), tgt_overhead, clampf(dt * 11.0, 0.0, 1.0))
	_portrait_light_dict["guard_brace"] = lerpf(float(_portrait_light_dict.get("guard_brace", 0.0)), tgt_guard_brace, clampf(dt * 14.0, 0.0, 1.0))
	_portrait_light_dict["hero_readiness"] = lerpf(float(_portrait_light_dict["hero_readiness"]), tgt_readiness, clampf(dt * 8.0, 0.0, 1.0))
	_portrait_light_dict["vesper_reagent"] = vesper_reag
	_portrait_bg_fast = (float(_portrait_light_dict["rack_focus"]) > 0.05) or (float(_portrait_light_dict["danger_amt"]) > 0.15) or (float(_portrait_light_dict.get("dread_level", 0.0)) > 0.15) or (float(_portrait_light_dict.get("steam_haze", 0.0)) > 0.15)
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
	if m != null and bool(m.get("painted_portraits_enabled")):
		_portrait_bg_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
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
			if _door_open_cache.has(dp):
				_door_open_cache.erase(dp)
				mark_gi_dirty(true)
			continue
		pivot.visible = true
		var is_open: bool = bool(m.doors[dp].get("open", false))
		if _door_open_cache.has(dp) and bool(_door_open_cache[dp]) != is_open:
			var was_open_d: bool = bool(_door_open_cache[dp])
			_door_open_cache[dp] = is_open
			mark_gi_dirty(true)
			if (not was_open_d) and is_open and m.realtime != null and m.realtime.has_method("nudge_actors_from_door"):
				m.realtime.call("nudge_actors_from_door", dp)
		elif not _door_open_cache.has(dp):
			_door_open_cache[dp] = is_open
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
		var collapsed: bool = binfo.is_empty() or bool(binfo.get("collapsed", false)) or bool(_living_bridge_hidden.get(bp, false))
		root_b.visible = (not collapsed) and (m.intro_pan_active or m.is_tile_known(bp))
		var fl: Node3D = bd["flames"]
		if is_instance_valid(fl):
			fl.visible = (not collapsed) and (int(binfo.get("burning", 0)) > 0)
	if is_instance_valid(_living_bridge_mmi):
		_sync_living_bridge_mmi_visibility()
	if not _living_bridge_wobble.is_empty():
		_step_living_bridge_wobbles()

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
			var wh_info: Dictionary = m.wall_hazards.get(wp, {}) if m.wall_hazards.has(wp) else {}
			var is_rup_w: bool = bool(wh_info.get("ruptured", false))
			var is_cont_w: bool = bool(wh_info.get("continuous_flow", false))
			var strm: Node3D = whd["stream_node"]
			if is_instance_valid(strm):
				strm.visible = is_rup_w or is_cont_w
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

	# 6. Traps (revealed caltrops, brass tripwire bells & animated PRESSURE_PLATE depression)
	var tr_nodes: Dictionary = _level_data.get("trap_nodes", {})
	var plate_lerp: float = minf(1.0, clampf(delta, 0.0, 0.1) * 18.0) if delta > 0.0 else 1.0
	for tp in tr_nodes.keys():
		var tn_v: Variant = tr_nodes[tp]
		if is_instance_valid(tn_v) and tn_v is Node3D:
			var tn := tn_v as Node3D
			var ti: Dictionary = m.traps.get(tp, {})
			tn.visible = (not ti.is_empty()) and bool(ti.get("revealed", false)) and not bool(ti.get("disarmed", false)) and (m.intro_pan_active or m.visible_tiles.has(tp))
			if str(ti.get("kind", "")) == "PRESSURE_PLATE":
				if not _wow_plate_base_y.has(tp):
					_wow_plate_base_y[tp] = tn.position.y
				var tgt_off: float = WOW_PLATE_SINK_Y if bool(_wow_plate_sunk.get(tp, false)) else 0.0
				var cur_off: float = float(_wow_plate_offset.get(tp, 0.0))
				if absf(cur_off - tgt_off) > 0.0002:
					cur_off = lerpf(cur_off, tgt_off, plate_lerp)
					if absf(cur_off - tgt_off) <= 0.0002:
						cur_off = tgt_off
					_wow_plate_offset[tp] = cur_off
					tn.position.y = float(_wow_plate_base_y[tp]) + cur_off

	# 7. Hanging 3D Chandeliers & Foundry Molten Ladles (slow trolley creep, damped pendulum sway, spout drips & dramatic drop slam!)
	var pdt_ch: float = clampf(delta, 0.0, 0.05)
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
		var ch_root_v: Variant = ch_d.get("root")
		if is_instance_valid(ch_root_v) and ch_root_v is Node3D:
			(ch_root_v as Node3D).visible = vis_ch
		if not is_instance_valid(piv) or not is_instance_valid(rng_n):
			continue
		var is_f_ladle: bool = bool(ch_d.get("is_foundry", false))
		var ph_l: float = float(ch_d.get("phase", float(ci) * 1.7))
		var car_v: Variant = ch_d.get("carriage")
		var base_pp: Vector3 = ch_d.get("base_pivot_pos", piv.position)
		if not is_dropped:
			var sw_ang: Vector2 = ch_m.get("swing_ang", Vector2.ZERO)
			if is_f_ladle:
				if is_instance_valid(car_v) and car_v is Node3D:
					var creep_ax: Vector3 = ch_d.get("creep_axis", Vector3(1.0, 0.0, 0.0))
					var creep_off: float = 0.45 * sin(_time * 0.28 + ph_l)
					(car_v as Node3D).position = base_pp + creep_ax * creep_off
				var pa: Vector2 = ch_d.get("pend_ang", Vector2.ZERO)
				var pv: Vector2 = ch_d.get("pend_vel", Vector2.ZERO)
				if pdt_ch > 0.0:
					var acc_p: Vector2 = -pa * (2.6 * 2.6) - pv * (2.0 * 0.24 * 2.6)
					pv += acc_p * pdt_ch
					pa = (pa + pv * pdt_ch).clamp(Vector2(-0.42, -0.42), Vector2(0.42, 0.42))
					ch_d["pend_ang"] = pa
					ch_d["pend_vel"] = pv
				piv.rotation.z = sin(_time * 1.35 + ph_l) * 0.032 - sw_ang.x * 0.95 + pa.x
				piv.rotation.x = cos(_time * 1.05 + ph_l * 0.8) * 0.020 + sw_ang.y * 0.95 + pa.y
				if _living_ladle_tilts.has(ci):
					var lt_ang: float = _advance_living_ladle_tilt(ci, delta)
					var pot_t_v: Variant = ch_d.get("pot")
					if is_instance_valid(pot_t_v) and pot_t_v is Node3D:
						(pot_t_v as Node3D).rotation.x = lt_ang
					else:
						piv.rotation.x += lt_ang
				# Occasional single falling glowing slag drop from the sculpted ladle +Z spout (pooled GPU spark MultiMesh, 0 allocs!)
				if vis_ch and active and pdt_ch > 0.0 and bool(ch_d.get("is_sculpted", false)) and _vfx_sparks_mmi != null and _active_sparks.size() < VFX_SPARKS_CAP - 16:
					var da_l: float = float(ch_d.get("drip_accum", 1.4)) - pdt_ch
					if da_l <= 0.0:
						da_l = randf_range(1.15, 2.65)
						var pot_v: Variant = ch_d.get("pot")
						var spout_w3: Vector3 = (pot_v as Node3D).global_position + (pot_v as Node3D).global_basis * Vector3(0.0, -0.36, 0.84) if (is_instance_valid(pot_v) and pot_v is Node3D and (pot_v as Node3D).is_inside_tree()) else (base_pp + Vector3(0.0, -1.48, 0.84))
						_active_sparks.append({
							"pos": spout_w3,
							"vel": Vector3(randf_range(-0.10, 0.10), -0.35, 0.18),
							"t": 0.0,
							"dur": 0.72,
							"col": Color(1.0, 0.56, 0.14),
							"hdr_mult": 1.35,
							"floor_y": float(ch_d.get("base_y", 0.0)) + 0.08,
							"is_fire": false,
							"is_water": false,
							"grav_mult": 1.30,
							"scale_mult": 1.15,
							"len_mult": 1.65,
						})
					ch_d["drip_accum"] = da_l
			else:
				piv.rotation.z = sin(_time * 1.85 + float(ci) * 1.7) * 0.055 - sw_ang.x * 0.95
				piv.rotation.x = cos(_time * 1.45 + float(ci) * 1.1) * 0.032 + sw_ang.y * 0.95
				if _living_ladle_tilts.has(ci):
					piv.rotation.x += _advance_living_ladle_tilt(ci, delta)
		else:
			if _living_ladle_tilts.has(ci):
				_living_ladle_tilts.erase(ci)
				var pot_d_v: Variant = ch_d.get("pot")
				if is_instance_valid(pot_d_v) and pot_d_v is Node3D:
					(pot_d_v as Node3D).rotation.x = 0.0
			ch_d["drop_t"] = minf(1.0, float(ch_d["drop_t"]) + delta * 3.8)
			var dt: float = float(ch_d["drop_t"])
			var ease_d: float = dt * dt
			var orig_p: Vector2i = ch_m["pos"]
			var tgt_p: Vector2i = ch_m.get("drop_target_pos", orig_p)
			var car_off: Vector3 = ((car_v as Node3D).position - base_pp) if (is_f_ladle and is_instance_valid(car_v) and car_v is Node3D) else Vector3.ZERO
			var lat_x: float = float(tgt_p.x - orig_p.x) * TILE_3D - car_off.x
			var lat_z: float = float(tgt_p.y - orig_p.y) * TILE_3D - car_off.z
			var d_y0: float = float(ch_d.get("drop_start_y", -1.65))
			var d_y1: float = float(ch_d.get("drop_end_y", -5.45))
			rng_n.position = Vector3(lat_x * dt, lerpf(d_y0, d_y1, ease_d), lat_z * dt)
			piv.rotation.z = lerpf(piv.rotation.z, 0.22, delta * 6.0)
			piv.rotation.x = lerpf(piv.rotation.x, 0.0, delta * 6.0)
			if is_instance_valid(chn) and chn is Node3D:
				(chn as Node3D).visible = false
			if dt >= 0.80:
				for cfl in ch_d.get("candles", []):
					if is_instance_valid(cfl) and cfl is Node3D:
						(cfl as Node3D).visible = false

	# 8. Swaying Abyss Chains, Slow-Turning Chasm Foundry Wheels, Swaying Crucible Cauldrons, Dynamic Seal Conduits & God-Ray Visibility
	var c4_chain_shudder: float = _get_c4_shudder_sway() * 0.22
	for ch_c in _level_data.get("chain_nodes", []):
		var cn_c: Variant = ch_c.get("node")
		if is_instance_valid(cn_c):
			var ph: float = float(ch_c.get("phase", 0.0))
			(cn_c as Node3D).rotation.z = sin(_time * 1.15 + ph) * 0.055 + c4_chain_shudder * (0.7 + 0.3 * sin(ph * 1.7))

	for fw_i in _level_data.get("foundry_wheels", []):
		var wh_n: Variant = fw_i.get("wheel")
		if is_instance_valid(wh_n) and wh_n is Node3D:
			(wh_n as Node3D).rotation.x += float(fw_i.get("speed", 0.34)) * _wow_wheel_speed_mult * delta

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
	if not _wow_bellows_slams.is_empty() and delta > 0.0:
		var done_slams: Array[Vector2i] = []
		var slam_dt: float = clampf(delta, 0.0, 0.1)
		for sk_v in _wow_bellows_slams.keys():
			var next_st: float = float(_wow_bellows_slams[sk_v]) + slam_dt
			if next_st >= WOW_BELLOWS_SLAM_TOTAL:
				done_slams.append(sk_v as Vector2i)
			else:
				_wow_bellows_slams[sk_v] = next_st
		for dk_s in done_slams:
			_wow_bellows_slams.erase(dk_s)
			_wow_bellows_slam_start_x.erase(dk_s)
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
		var rot_x_b: float = lerpf(0.08, 0.34, open_f)
		var pleat_y_b: float = lerpf(0.68, 1.18, open_f)
		var br_pos_v: Variant = br_i.get("pos")
		if br_pos_v is Vector2i and _wow_bellows_slams.has(br_pos_v):
			var br_pos: Vector2i = br_pos_v as Vector2i
			rot_x_b = _eval_wow_bellows_slam_rot(br_pos, rot_x_b)
			pleat_y_b = _eval_wow_bellows_slam_pleat(br_pos, pleat_y_b)
		var tb_n: Variant = br_i.get("top_board")
		if is_instance_valid(tb_n) and tb_n is Node3D:
			(tb_n as Node3D).rotation.x = rot_x_b
		var pad_n: Variant = br_i.get("paddle")
		if pad_n != tb_n and is_instance_valid(pad_n) and pad_n is Node3D:
			(pad_n as Node3D).rotation.x = rot_x_b
		var pl_n: Variant = br_i.get("pleats")
		if is_instance_valid(pl_n) and pl_n is Node3D:
			(pl_n as Node3D).scale.y = pleat_y_b
	# Drive any extra cached BellowsPaddlePivot nodes not already owned by bellows_rigs (zero double-driving, exact 2.6s furnace lockstep!)
	for bp_ex in _cached_bellows_paddles:
		var bp_nd: Variant = bp_ex.get("node")
		if is_instance_valid(bp_nd) and bp_nd is Node3D:
			var cyc_bp: float = fposmod(_bellows_phase_accum + float(bp_ex.get("phase", 0.0)), 2.6)
			var of_bp: float = 0.0
			if cyc_bp < 1.75:
				var ui_bp: float = cyc_bp / 1.75
				of_bp = ui_bp * ui_bp * (3.0 - 2.0 * ui_bp)
			else:
				of_bp = pow(1.0 - (cyc_bp - 1.75) / 0.85, 2.2)
			var bp_rot_x: float = lerpf(0.08, 0.34, of_bp)
			var bp_tp_v: Variant = bp_ex.get("tile_pos")
			if bp_tp_v is Vector2i and _wow_bellows_slams.has(bp_tp_v):
				bp_rot_x = _eval_wow_bellows_slam_rot(bp_tp_v as Vector2i, bp_rot_x)
			(bp_nd as Node3D).rotation.x = bp_rot_x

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
			var pulse_bf: float = lerpf(1.05, 1.48, flare_bf) if is_overstoking else lerpf(0.48, 1.25, flare_bf)
			(hmat_bf as ShaderMaterial).set_shader_parameter("bellows_pulse", pulse_bf)
		# Occasional tiny amber sparks puffing from BLAST_FURNACE fire-doors near exhale peak (pooled MultiMesh, clamped HDR <= 1.4!)
		if chap_dyn >= 5 and active and pdt_ch > 0.0 and _vfx_sparks_mmi != null and _active_sparks.size() < VFX_SPARKS_CAP - 16:
			var sp_cd_bf: float = maxf(0.0, float(bf_i.get("_spark_cd", 0.0)) - pdt_ch)
			if flare_bf >= 0.72 and sp_cd_bf <= 0.0:
				var bf_gp: Vector2i = bf_i.get("pos", Vector2i(-1, -1))
				if m.intro_pan_active or m.visible_tiles.has(bf_gp) or m.visible_tiles.has(bf_gp + Vector2i(0, 1)) or m.visible_tiles.has(bf_gp + Vector2i(0, 2)):
					var bfr_v: Variant = bf_i.get("root")
					var door_p: Vector3 = (bfr_v as Node3D).position + Vector3(0.0, 1.25, 1.15) if (is_instance_valid(bfr_v) and bfr_v is Node3D) else Vector3((float(bf_gp.x) + 0.5) * TILE_3D, Builder.elev_to_y(int(m.elevation.get(bf_gp + Vector2i(0, 1), 1))) + 1.25, (float(bf_gp.y) + 1.08) * TILE_3D)
					var n_ex_sp: int = 3 if is_overstoking else 2
					for _si_bf in range(n_ex_sp):
						_active_sparks.append({
							"pos": door_p + Vector3(randf_range(-0.42, 0.42), randf_range(-0.22, 0.34), randf_range(-0.08, 0.14)),
							"vel": Vector3(randf_range(-0.85, 0.85), randf_range(0.95, 2.15), randf_range(0.65, 1.85)),
							"t": 0.0,
							"dur": randf_range(0.36, 0.62),
							"col": Color(1.0, 0.64, 0.22),
							"hdr_mult": 1.28,
							"floor_y": door_p.y - 1.18,
							"is_fire": false,
							"is_water": false,
							"grav_mult": 0.62,
							"scale_mult": 0.65,
							"len_mult": 0.85,
						})
					sp_cd_bf = randf_range(0.24, 0.48) if is_overstoking else randf_range(0.42, 0.88)
			bf_i["_spark_cd"] = sp_cd_bf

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
		if _living_act_blend_2 > 0.01:
			var act2_floor: float = (0.30 + 0.14 * (0.5 + 0.5 * sin(_time * 2.1))) * _living_act_blend_2
			_bellows_pulse = clampf(maxf(_bellows_pulse, act2_floor), 0.0, 1.0)
		var beat_ph_b: float = _get_music_beat_phase()
		if beat_ph_b >= 0.0:
			_bellows_pulse = clampf(_bellows_pulse * (1.0 + sin(beat_ph_b * TAU) * 0.05), 0.0, 1.0)
		var m_carp_dyn: Variant = _mats.get("carpet_royal")
		for sm_bp in _world_shader_mats:
			if sm_bp != m_carp_dyn:
				sm_bp.set_shader_parameter("bellows_pulse", _bellows_pulse)
		var m_ideck_bp: Variant = _mats.get("iron_deck_plate")
		if m_ideck_bp is ShaderMaterial:
			(m_ideck_bp as ShaderMaterial).set_shader_parameter("bellows_pulse", _bellows_pulse)
		var m_fire_fn: Variant = _mats.get("fire_furnace")
		if m_fire_fn is ShaderMaterial:
			var sm_fn := m_fire_fn as ShaderMaterial
			sm_fn.set_shader_parameter("hdr_intensity", lerpf(0.98, 1.18, _bellows_pulse) if is_overstoking else lerpf(0.84, 1.08, _bellows_pulse))
			sm_fn.set_shader_parameter("speed", lerpf(1.65, 2.05, _bellows_pulse) if is_overstoking else lerpf(1.30, 1.72, _bellows_pulse))
			sm_fn.set_shader_parameter("bellows_boost", lerpf(0.65, 1.25, _bellows_pulse) if is_overstoking else lerpf(0.15, 0.95, _bellows_pulse))
		var m_peri_bp: Variant = _mats.get("_fmat_fp_perimeter_wall")
		if m_peri_bp is ShaderMaterial and is_instance_valid(m_peri_bp):
			(m_peri_bp as ShaderMaterial).set_shader_parameter("bellows_pulse", _bellows_pulse)
		var m_slag_ch: Variant = _mats.get("_cached_slag_channel_molten")
		if m_slag_ch is ShaderMaterial:
			var sm_sc := m_slag_ch as ShaderMaterial
			var wave_hot: bool = is_overstoking or _slag_wave_running
			var tgt_sc_cool: float = 0.02 if wave_hot else 0.34
			var cur_sc_cool: float = float(sm_sc.get_shader_parameter("cool_blend"))
			sm_sc.set_shader_parameter("cool_blend", lerpf(cur_sc_cool, tgt_sc_cool, minf(1.0, maxf(0.12, delta * 4.5))))
			sm_sc.set_shader_parameter("bellows_pulse", lerpf(0.95, 1.42, _bellows_pulse) if wave_hot else lerpf(0.24, 0.42, _bellows_pulse))
			_step_slag_channel_wave_3d(sm_sc, delta)
		var m_ladle_m: Variant = _mats.get("_cached_ladle_molten")
		if m_ladle_m is ShaderMaterial:
			(m_ladle_m as ShaderMaterial).set_shader_parameter("bellows_pulse", lerpf(0.92, 1.42, _bellows_pulse) if is_overstoking else lerpf(0.55, 1.05, _bellows_pulse))
		# Note: per-sluice SLAG_SLUICE ShaderMaterial duplicates are owned by ObstacleSystem._sync_single_visual (idle 0.42/0.22 vs active 0.02/1.25).
		var m_slag_wl: Variant = _mats.get("_cached_slag_weld_molten")
		if m_slag_wl is ShaderMaterial:
			(m_slag_wl as ShaderMaterial).set_shader_parameter("bellows_pulse", lerpf(0.88, 1.44, _bellows_pulse) if is_overstoking else lerpf(0.55, 0.92, _bellows_pulse))
		if m.obstacles_sys != null and m.obstacles_sys._shared_mats_3d is Dictionary:
			var om_d: Dictionary = m.obstacles_sys._shared_mats_3d
			var dm_idle: Variant = om_d.get("damper_idle")
			if dm_idle is StandardMaterial3D:
				(dm_idle as StandardMaterial3D).emission_energy_multiplier = lerpf(0.45, 0.88, _bellows_pulse)
			var dm_ov: Variant = om_d.get("damper_overstoke")
			if dm_ov is StandardMaterial3D:
				(dm_ov as StandardMaterial3D).emission_energy_multiplier = lerpf(1.85, 2.55, _bellows_pulse)
	else:
		_bellows_pulse = 0.0

	var q_beds: Variant = m.get("quenched_casting_beds")
	var has_q_beds: bool = (q_beds is Dictionary)
	for cb_i in _level_data.get("casting_beds", []):
		var cb_pos: Vector2i = cb_i.get("pos", Vector2i(-1, -1))
		var is_quenched: bool = has_q_beds and (q_beds as Dictionary).has(cb_pos)
		var is_colossus_cb: bool = bool(cb_i.get("is_colossus_mold", false))
		var tgt_cool: float = 1.0 if is_quenched else ((0.10 if is_overstoking else 0.28) if is_colossus_cb else 0.0)
		var prev_cool: float = float(cb_i.get("cool_t", tgt_cool if delta <= 0.0 else (0.28 if is_colossus_cb else 0.0)))
		var cool_t: float = tgt_cool if delta <= 0.0 else lerpf(prev_cool, tgt_cool, minf(1.0, delta * 2.2))
		if (prev_cool < 0.75) != (cool_t < 0.75):
			_mote_plume_anchors_dirty = true
		cb_i["cool_t"] = cool_t
		var cb_mat: Variant = cb_i.get("mat")
		if cb_mat is ShaderMaterial:
			(cb_mat as ShaderMaterial).set_shader_parameter("cool_blend", cool_t)
			if is_colossus_cb:
				(cb_mat as ShaderMaterial).set_shader_parameter("bellows_pulse", lerpf(0.68, 0.88, _bellows_pulse) if is_overstoking else lerpf(0.24, 0.44, _bellows_pulse))
			else:
				(cb_mat as ShaderMaterial).set_shader_parameter("bellows_pulse", lerpf(0.95, 1.40, _bellows_pulse) if is_overstoking else lerpf(0.42, 0.92, _bellows_pulse))
		var haze_n: Variant = cb_i.get("haze_node")
		if is_instance_valid(haze_n) and haze_n is Node3D:
			(haze_n as Node3D).visible = (cool_t < 0.65)
	_sync_heat_shimmer_visibility()
	_step_foundry_living_loops_3d(delta)
	_step_foundry_flume_atmosphere_3d(delta)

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
		var is_f_sc_d: bool = (_current_chapter() >= 5)
		if is_sl_open:
			sc_mat.albedo_color = Color(0.14, 0.78, 0.68) if is_f_sc_d else Color(0.24, 0.90, 0.80)
			sc_mat.emission = Color(0.12, 0.90, 0.78) if is_f_sc_d else Color(0.20, 0.88, 0.78)
			sc_mat.emission_energy_multiplier = (1.85 if is_f_sc_d else 2.45) * pulse_sl
		else:
			sc_mat.albedo_color = Color(0.36, 0.09, 0.02) if is_f_sc_d else Color(0.76, 0.22, 0.10)
			sc_mat.emission = Color(0.98, 0.28, 0.025) if is_f_sc_d else Color(0.92, 0.24, 0.10)
			sc_mat.emission_energy_multiplier = 1.15 * pulse_sl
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
				if chap_dyn >= 5:
					rmat.albedo_color = Color(1.0, 0.84, 0.32)
					rmat.emission = Color(1.0, 0.80, 0.24)
					rmat.emission_energy_multiplier = 2.4 * pulse * surge_mult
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
		_elec_water_hash = -1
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
	if (fire_dirty or acid_dirty or water_dirty) and delta > 0.0:
		mark_gi_dirty(false)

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

		# Sparkling aerated foam crest lip + dramatic multi-layer plunge spray mist (merged into 1 draw call!)
		var is_water_wf: bool = kind in ["WET", "WATER"]
		if is_water_wf:
			var mist_mat: Material = _mats.get("waterfall_mist", _mats.get("gas_steam")) as Material
			if mist_mat != null:
				var st_sp := SurfaceTool.new()
				st_sp.begin(Mesh.PRIMITIVE_TRIANGLES)
				# White-water crest curl along the upper stone lip
				var cr_q := QuadMesh.new()
				cr_q.size = Vector2(wf_w * 1.06, 0.56)
				st_sp.append_from(cr_q, 0, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-68.0)), Vector3(0.0, 0.04, 0.14)))
				if not to_chasm:
					var tall_boost: float = clampf(fall_h / 2.2, 0.95, 1.55)
					# Wide churning horizontal foam plume at impact line
					var sp_q := QuadMesh.new()
					sp_q.size = Vector2(2.28 * tall_boost, 1.32 * tall_boost)
					st_sp.append_from(sp_q, 0, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-56.0)), Vector3(0.0, -fall_h + 0.28, arc_out + 0.16)))
					# Rising billowing spray veil catching clerestory god-rays on tall multi-floor waterfalls!
					var sp_uq := QuadMesh.new()
					sp_uq.size = Vector2(1.92 * tall_boost, 1.18 * tall_boost)
					st_sp.append_from(sp_uq, 0, Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-18.0)), Vector3(0.0, -fall_h + 0.56 * tall_boost, arc_out + 0.26)))
				var spray_mi := MeshInstance3D.new()
				spray_mi.name = "WaterfallSprayMesh"
				spray_mi.mesh = st_sp.commit()
				spray_mi.material_override = mist_mat
				spray_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				wf_root.add_child(spray_mi)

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
	stamp_history_wet(sim_wpos, 1.45 if big else 0.72, 0.85 if big else 0.55)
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

func _sync_electrified_water_3d() -> void:
	if m == null or surfaces_root == null:
		return
	var wmat_e: ShaderMaterial = _mats.get("water_electrified") as ShaderMaterial
	if _elec_water_mi == null or not is_instance_valid(_elec_water_mi):
		_elec_water_mi = MeshInstance3D.new()
		_elec_water_mi.name = "ElectrifiedWater3D"
		if wmat_e != null:
			_elec_water_mi.material_override = wmat_e
		_elec_water_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_elec_water_mi.visible = false
		_elec_water_mi.mesh = null
		surfaces_root.add_child(_elec_water_mi)
		_elec_water_hash = -1
	if m.electrified_water_timers.is_empty():
		if _elec_water_hash != 0:
			_elec_water_hash = 0
			_elec_water_mi.visible = false
			_elec_water_mi.mesh = null
		if wmat_e != null and (_ns_elec_tween == null or not is_instance_valid(_ns_elec_tween) or not _ns_elec_tween.is_running()):
			wmat_e.set_shader_parameter("electrified", 0.0)
		return
	var h_e: int = 1469598103934665603
	var elec_cells: Dictionary = {}
	for k_e in m.electrified_water_timers.keys():
		if float(m.electrified_water_timers[k_e]) <= 0.0:
			continue
		var gp_e: Vector2i = k_e
		if m.chasms.has(gp_e) or m.walls.has(gp_e):
			continue
		if str(m.surfaces.get(gp_e, "")) != "WET" and not m.wet_film.has(gp_e):
			continue
		var fy_e: float = Builder.elev_to_y(int(m.elevation.get(gp_e, 1)))
		elec_cells[gp_e] = fy_e + 0.120
		h_e = ((h_e * 16777619) ^ ((gp_e.x * 73856093) ^ (gp_e.y * 19349663) ^ 0xEE)) & 0x7FFFFFFFFFFFFFFF
	if elec_cells.is_empty():
		if _elec_water_hash != 0:
			_elec_water_hash = 0
			_elec_water_mi.visible = false
			_elec_water_mi.mesh = null
		return
	if h_e != _elec_water_hash:
		_elec_water_hash = h_e
		var emitted_e: Dictionary = {}
		for ck_e in elec_cells.keys():
			var gp_c: Vector2i = ck_e
			var ch_e: float = float(elec_cells[gp_c])
			var el_e: int = int(m.elevation.get(gp_c, 1))
			emitted_e[gp_c] = ch_e
			for dy_e in [-1, 0, 1]:
				for dx_e in [-1, 0, 1]:
					if dx_e == 0 and dy_e == 0:
						continue
					var nb_e := Vector2i(gp_c.x + dx_e, gp_c.y + dy_e)
					if nb_e.x <= 0 or nb_e.y <= 0 or nb_e.x >= m.map_w - 1 or nb_e.y >= m.map_h - 1:
						continue
					if elec_cells.has(nb_e) or emitted_e.has(nb_e):
						continue
					if m.walls.has(nb_e) or m.chasms.has(nb_e) or str(m.surfaces.get(nb_e, "")) == "WET" or m.wet_film.has(nb_e):
						continue
					if int(m.elevation.get(nb_e, 1)) != el_e:
						continue
					emitted_e[nb_e] = ch_e
		var st_e := SurfaceTool.new()
		st_e.begin(Mesh.PRIMITIVE_TRIANGLES)
		for ek in emitted_e.keys():
			var gp_q: Vector2i = ek
			var py_q: float = float(emitted_e[gp_q])
			var x0: float = float(gp_q.x) * TILE_3D
			var x1: float = x0 + TILE_3D
			var z0: float = float(gp_q.y) * TILE_3D
			var z1: float = z0 + TILE_3D
			Builder._add_quad(st_e, Vector3(x0, py_q, z0), Vector3(x1, py_q, z0), Vector3(x1, py_q, z1), Vector3(x0, py_q, z1), Vector3.UP)
		_elec_water_mi.mesh = st_e.commit()
		_elec_water_mi.visible = (_elec_water_mi.mesh != null and _elec_water_mi.mesh.get_surface_count() > 0)
	if wmat_e != null:
		if _ns_elec_tween != null and is_instance_valid(_ns_elec_tween) and _ns_elec_tween.is_running():
			var cur_ev: Variant = wmat_e.get_shader_parameter("electrified")
			var peak_ev: float = clampf(maxf(0.68, float(cur_ev)) if (cur_ev is float or cur_ev is int) else 0.68, 0.68, 1.0)
			wmat_e.set_shader_parameter("electrified", peak_ev)
		else:
			wmat_e.set_shader_parameter("electrified", 0.68)

func pulse_water_electrified_3d(dur: float = 0.85, origin_grid: Vector2i = Vector2i(-1, -1)) -> void:
	if not active or not _mats.has("water_electrified"):
		return
	var wmat := _mats["water_electrified"] as ShaderMaterial
	if wmat == null:
		return
	if _mats.has("water") and (_mats["water"] is ShaderMaterial):
		(_mats["water"] as ShaderMaterial).set_shader_parameter("electrified", 0.0)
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
		# Cool steel-silver silhouette kicker with a subtle warm ember-gold lift on high ground (elev >= 3) while strictly preserving B > R + 0.15 (30r-4)!
		var hero_ev_rim: int = int(m.elevation.get(m.player_ent.get("pos", Vector2i(-1, -1)), 1)) if (m != null and not m.player_ent.is_empty()) else 1
		var tgt_hi_rim: float = 1.0 if hero_ev_rim >= 3 else 0.0
		_hero_high_rim_blend = tgt_hi_rim if delta <= 0.0 else lerpf(_hero_high_rim_blend, tgt_hi_rim, minf(1.0, delta * 5.0))
		var rim_c_lit: Color = Color(0.68, 0.84, 1.0) if is_foundry_rim else Color(0.60, 0.82, 1.0)
		var rim_c_base: Color = rim_c_lit if m.lantern_lit else Color(0.46, 0.70, 1.0)
		hero_rim_light.light_color = rim_c_base.lerp(Color(0.98, 0.84, 0.64), 0.18 * _hero_high_rim_blend)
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
				"vf_e": 1.10 * bf_pulse_mult * lerpf(1.0, 0.45, _cam_fp_blend),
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
	var fp_mote_ots: float = maxf(0.0, _last_fp_vis_ots)
	var fp_mote_sc: float = lerpf(1.0, 0.52, fp_mote_ots)
	var fp_ember_sc: float = lerpf(1.0, 0.62, fp_mote_ots)
	var fp_has_cam: bool = (fp_mote_ots > 0.05 and is_instance_valid(cam3d) and cam3d.is_inside_tree())
	var fp_cam_pos: Vector3 = cam3d.global_position if fp_has_cam else Vector3.ZERO
	const FP_MOTE_CULL_D2: float = 2.8 * 2.8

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
			var sc_s: float = maxf(0.05, base_sc * 1.30 * env_s) * (fp_ember_sc if kind_m == 0 else fp_mote_sc)
			var pos_s := Vector3(
				imp.x + cos(ang_s) * arc_r,
				arc_y,
				imp.z + sin(ang_s) * arc_r
			)
			if fp_has_cam and pos_s.distance_squared_to(fp_cam_pos) < FP_MOTE_CULL_D2:
				sc_s = 0.0
			mm.set_instance_transform(idx, Transform3D(Basis.from_scale(Vector3(sc_s, sc_s, sc_s)), pos_s))
		elif is_foundry_mote and idx < anchored_half:
			var anc: Vector3 = _mote_plume_anchors[idx % _mote_plume_anchors.size()]
			off.y = fposmod(off.y + vel_y * vy_kind * 1.35 * spd * delta, 7.6)
			md["off"] = off
			var env_a: float = sin(clampf(off.y / 7.6, 0.0, 1.0) * PI)
			var sc_a: float = maxf(0.05, base_sc * (1.18 if kind_m == 0 else 1.06) * env_a) * (fp_ember_sc if kind_m == 0 else fp_mote_sc)
			var rise_y: float = (-1.8 + off.y) if anc.y <= 0.5 else (anc.y - 0.5 + off.y * 0.82)
			var pos_a := Vector3(
				anc.x + sin(ph * 1.73) * 1.65 + sin(_time * spd * turb_freq + ph) * turb_amp,
				rise_y,
				anc.z + cos(ph * 2.17) * 1.65 + cos(_time * spd * (0.8 * turb_freq) + ph) * turb_amp
			)
			if fp_has_cam and pos_a.distance_squared_to(fp_cam_pos) < FP_MOTE_CULL_D2:
				sc_a = 0.0
			mm.set_instance_transform(idx, Transform3D(Basis.from_scale(Vector3(sc_a, sc_a, sc_a)), pos_a))
		else:
			off.y = fposmod(off.y + vel_y * vy_kind * spd * delta, 6.4)
			md["off"] = off
			var env_fade: float = sin(clampf(off.y / 6.4, 0.0, 1.0) * PI)
			var sc_now: float = maxf(0.05, base_sc * env_fade) * (fp_ember_sc if kind_m == 0 else fp_mote_sc)
			var pos_m := Vector3(
				_cam_focus_3d.x + off.x + sin(_time * spd * turb_freq + ph) * turb_amp,
				maxf(0.25, _cam_focus_3d.y - 1.0 + off.y),
				_cam_focus_3d.z + off.z + cos(_time * spd * (0.8 * turb_freq) + ph) * turb_amp
			)
			if fp_has_cam and pos_m.distance_squared_to(fp_cam_pos) < FP_MOTE_CULL_D2:
				sc_now = 0.0
			mm.set_instance_transform(idx, Transform3D(Basis.from_scale(Vector3(sc_now, sc_now, sc_now)), pos_m))

	# Split ambient dust motes: cool pale-cyan & soft sunlit gold drifting gently inside secret-grotto & aqueduct regions!
	if _grotto_mote_mmi != null and _grotto_mote_mmi.multimesh != null:
		var mm_g: MultiMesh = _grotto_mote_mmi.multimesh
		if is_foundry_mote and not _grotto_mote_anchors.is_empty():
			if not _grotto_mote_mmi.visible:
				_grotto_mote_mmi.visible = true
			var n_anc_g: int = _grotto_mote_anchors.size()
			var n_vis_g: int = mini(GROTTO_MOTE_COUNT, _grotto_mote_entries.size())
			mm_g.visible_instance_count = n_vis_g
			for gd in _grotto_mote_entries:
				var gi: int = int(gd["idx"])
				if gi >= n_vis_g:
					break
				var g_anc: Vector3 = _grotto_mote_anchors[gi % n_anc_g]
				var g_ph: float = float(gd["phase"])
				var g_spd: float = float(gd["speed"])
				var g_bsc: float = float(gd["base_sc"])
				var gx: float = g_anc.x + sin(_time * g_spd * 0.72 + g_ph) * float(gd["rx"])
				var gz: float = g_anc.z + cos(_time * g_spd * 0.58 + g_ph * 1.3) * float(gd["rz"])
				var gy_u: float = 0.5 + 0.5 * sin(_time * g_spd * 0.44 + g_ph * 0.9)
				var gy: float = g_anc.y + 0.35 + gy_u * float(gd["ry"])
				var g_fade: float = 0.45 + 0.55 * sin(gy_u * PI)
				var g_sc_n: float = maxf(0.05, g_bsc * g_fade)
				mm_g.set_instance_transform(gi, Transform3D(Basis.from_scale(Vector3(g_sc_n, g_sc_n, g_sc_n)), Vector3(gx, gy, gz)))
		elif _grotto_mote_mmi.visible:
			mm_g.visible_instance_count = 0
			_grotto_mote_mmi.visible = false

# ==============================================================================
# 3D Tactical Floor Overlays & World-to-Screen 2D Micro-HUD
# ==============================================================================

func _update_reticles_3d(delta: float) -> void:
	var hide_ret_xf := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0.0, -999.0, 0.0))
	if m == null or m.realtime == null or m.intro_pan_active or (m.modal_overlay != null and m.modal_overlay.visible) or (m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing):
		if _aim_ring_3d != null: _aim_ring_3d.visible = false
		if _aim_dot_3d != null: _aim_dot_3d.visible = false
		if _kick_beam_3d != null: _kick_beam_3d.visible = false
		if _kick_bounce_beam_3d != null: _kick_bounce_beam_3d.visible = false
		_kick_tip_visible = false
		if is_instance_valid(_aux_reticles_mmi) and _aux_reticles_mmi.multimesh != null:
			_aux_reticles_mmi.visible = false
			var mm_clr: MultiMesh = _aux_reticles_mmi.multimesh
			for ci_clr in range(5):
				mm_clr.set_instance_transform(ci_clr, hide_ret_xf)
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
	var aux_mm: MultiMesh = _aux_reticles_mmi.multimesh if (is_instance_valid(_aux_reticles_mmi) and _aux_reticles_mmi.multimesh != null) else null
	var any_aux_vis: bool = false
	var flat_rot := Basis(Vector3.RIGHT, -PI * 0.5)
	if k_vis and raw_pts_3d.size() >= 2 and _kick_beam_3d != null and aux_mm != null:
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

		var tip_plat: Dictionary = _sample_rideable_platform_3d(tip_2d)
		var tip_gx: int = clampi(int(floor(tip_2d.x / TILE_SIZE)), 0, maxi(0, m.map_w - 1))
		var tip_gy: int = clampi(int(floor(tip_2d.y / TILE_SIZE)), 0, maxi(0, m.map_h - 1))
		var tip_gp := Vector2i(tip_gx, tip_gy)
		var tip_y: float = sample_height_3d(tip_2d) + 0.06
		if bool(tip_plat.get("hit", false)):
			tip_y = float(tip_plat["y"]) + 0.06
		elif m.chasms.has(tip_gp) or (m.obstacles_sys != null and m.obstacles_sys.is_tile_dynamic_chasm(tip_gp)):
			tip_y = ky - 0.05
		_kick_tip_visible = true
		_kick_tip_pos = Vector3(tip_2d.x * SCALE_2D_TO_3D, tip_y, tip_2d.y * SCALE_2D_TO_3D)
		aux_mm.set_instance_transform(3, Transform3D(flat_rot.scaled_local(Vector3(1.42, 1.42, 1.0)), _kick_tip_pos))
		aux_mm.set_instance_color(3, Color(kcol.r, kcol.g, kcol.b, 0.88))
		aux_mm.set_instance_custom_data(3, Color(2.4, 0.10, 0.0, 0.0))
		any_aux_vis = true

		# Glowing Chain Target Highlight Rings along downstream hits! (slots 0..2)
		var ch_hits: Array = pv_info.get("chain_hits", [])
		for ci_h in range(3):
			if ci_h < ch_hits.size():
				var ch_d: Dictionary = ch_hits[ci_h]
				var cw_h: Vector2 = ch_d["wpos"]
				var cc_h: Color = ch_d.get("col", Color("#fde047"))
				var cpos_h := Vector3(cw_h.x * SCALE_2D_TO_3D, sample_height_3d(cw_h) + 0.08, cw_h.y * SCALE_2D_TO_3D)
				aux_mm.set_instance_transform(ci_h, Transform3D(flat_rot.scaled_local(Vector3(1.56, 1.56, 1.0)), cpos_h))
				aux_mm.set_instance_color(ci_h, Color(cc_h.r, cc_h.g, cc_h.b, 0.90))
				aux_mm.set_instance_custom_data(ci_h, Color(3.0, 0.10, 0.0, 0.0))
			else:
				aux_mm.set_instance_transform(ci_h, hide_ret_xf)
	else:
		if _kick_beam_3d != null: _kick_beam_3d.visible = false
		if _kick_bounce_beam_3d != null: _kick_bounce_beam_3d.visible = false
		_kick_tip_visible = false
		if aux_mm != null:
			for ci_h2 in range(4):
				aux_mm.set_instance_transform(ci_h2, hide_ret_xf)

	# Armed / Active-Preview RMB Spell Engraved Arcane Target Ring in True 3D! (slot 4)
	if aux_mm != null:
		var pv_rmb: bool = (not rt.rmb_ability.is_empty()) and (rt.rmb_preview_timer > 0.0 or rt.focus_active)
		var has_armed: bool = (not rt.armed_ability.is_empty()) or pv_rmb
		if has_armed:
			var pv_ab3: Dictionary = rt.armed_ability if not rt.armed_ability.is_empty() else rt.rmb_ability
			var scol: Color = pv_ab3.get("color", Color("#38bdf8"))
			if _spell_ring_mat != null:
				_spell_ring_mat.set_shader_parameter("reticle_color", Vector3(scol.r, scol.g, scol.b))
			aux_mm.set_instance_transform(4, Transform3D(flat_rot.scaled_local(Vector3(3.65, 3.65, 1.0)), aim_3d + Vector3(0.0, 0.05, 0.0)))
			aux_mm.set_instance_color(4, Color(scol.r, scol.g, scol.b, 0.74))
			aux_mm.set_instance_custom_data(4, Color(-1.4, 0.10, 0.0, 0.0))
			any_aux_vis = true
		else:
			aux_mm.set_instance_transform(4, hide_ret_xf)
		_aux_reticles_mmi.visible = any_aux_vis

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

	# 0. Diegetic Precision-Zoom Jump Touchdown Ring (0 new MeshInstance3D / OmniLight3D nodes!)
	var is_mm_edit_hud: bool = (m.is_map_maker_mode and m.map_maker != null and m.map_maker.is_editing)
	var modal_up_hud: bool = (m.modal_overlay != null and m.modal_overlay.visible)
	if not modal_up_hud and not is_mm_edit_hud and not m.intro_pan_active and m.realtime != null and m.realtime.has_method("get_precision_jump_preview"):
		var pv_v: Variant = m.realtime.call("get_precision_jump_preview")
		if pv_v is Dictionary:
			var pv: Dictionary = pv_v as Dictionary
			var pv_zp: float = float(pv.get("zoom_prec", 0.0))
			if bool(pv.get("active", false)) and pv_zp >= 0.12:
				var land_wpos_v: Variant = pv.get("land_wpos")
				if land_wpos_v is Vector2 and (land_wpos_v as Vector2).is_finite():
					var land_wpos: Vector2 = land_wpos_v as Vector2
					var land_y3: float = float(pv.get("land_y3", sample_height_3d(land_wpos)))
					var land_pos3 := Vector3(land_wpos.x * SCALE_2D_TO_3D, land_y3 + 0.08, land_wpos.y * SCALE_2D_TO_3D)
					if not cam3d.is_position_behind(land_pos3):
						var pv_status: String = str(pv.get("status", ""))
						if pv_status == "PLATFORM_LOCK" or pv_status == "SAFE_LEAP" or pv_status == "CHASM_WARN":
							if _cam_ots_snap_active and pv_status == "SAFE_LEAP":
								var show_safe_ots: bool = m.realtime.is_player_airborne() or Input.is_key_pressed(KEY_SPACE)
								if not show_safe_ots:
									pv_status = ""
						if pv_status == "PLATFORM_LOCK" or pv_status == "SAFE_LEAP" or pv_status == "CHASM_WARN":
							var pv_alpha: float = smoothstep(0.10, 0.45, pv_zp)
							var sp_l: Vector2 = cam3d.unproject_position(land_pos3)
							var ring_sc: float = clampf(19.0 / maxf(11.0, _cam_dist), 0.78, 1.30)
							var rx: float = 22.0 * ring_sc
							var ry: float = 13.0 * ring_sc
							const SEG_CNT := 24
							if _prec_ring_pts.size() != SEG_CNT + 1:
								_prec_ring_pts.resize(SEG_CNT + 1)
							for ri in range(SEG_CNT + 1):
								var ang: float = TAU * float(ri) / float(SEG_CNT)
								_prec_ring_pts[ri] = Vector2(sp_l.x + cos(ang) * rx, sp_l.y + sin(ang) * ry)
							var sh_ring_c := Color(0.03, 0.025, 0.035, pv_alpha * 0.68)
							if pv_status == "PLATFORM_LOCK":
								var lock_c := Color(0.992, 0.878, 0.278, pv_alpha * 0.90) # #fde047 restrained solar-gold
								_overlay_ctrl.draw_polyline(_prec_ring_pts, sh_ring_c, 3.8, true)
								_overlay_ctrl.draw_polyline(_prec_ring_pts, lock_c, 2.0, true)
								for ti in range(4):
									var tang: float = PI * 0.25 + PI * 0.5 * float(ti)
									var tc := cos(tang)
									var ts := sin(tang)
									var p_in := Vector2(sp_l.x + tc * (rx - 4.2 * ring_sc), sp_l.y + ts * (ry - 2.6 * ring_sc))
									var p_out := Vector2(sp_l.x + tc * (rx + 5.2 * ring_sc), sp_l.y + ts * (ry + 3.2 * ring_sc))
									_overlay_ctrl.draw_line(p_in, p_out, sh_ring_c, 3.6, true)
									_overlay_ctrl.draw_line(p_in, p_out, lock_c, 1.9, true)
								var lock_lbl := "LOCK"
								var lock_w: float = disp_font.get_string_size(lock_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
								var lock_p := Vector2(sp_l.x - lock_w * 0.5, sp_l.y - ry - 6.0)
								_overlay_ctrl.draw_string(disp_font, lock_p + Vector2(1.0, 1.0), lock_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.0, 0.0, 0.0, pv_alpha * 0.90))
								_overlay_ctrl.draw_string(disp_font, lock_p, lock_lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, lock_c)
								var pwp_v: Variant = pv.get("plat_wpos")
								var pvl_v: Variant = pv.get("plat_vel")
								if pwp_v is Vector2 and pvl_v is Vector2 and (pvl_v as Vector2).length_squared() > 4.0:
									var pwp: Vector2 = pwp_v as Vector2
									var pdir2: Vector2 = (pvl_v as Vector2).normalized()
									var plat_y3: float = float(pv.get("plat_y3", land_y3))
									var p3_cur := Vector3(pwp.x * SCALE_2D_TO_3D, plat_y3 + 0.10, pwp.y * SCALE_2D_TO_3D)
									var p3_fwd := Vector3((pwp.x + pdir2.x * 26.0) * SCALE_2D_TO_3D, plat_y3 + 0.10, (pwp.y + pdir2.y * 26.0) * SCALE_2D_TO_3D)
									if not cam3d.is_position_behind(p3_cur) and not cam3d.is_position_behind(p3_fwd):
										var sp_pc: Vector2 = cam3d.unproject_position(p3_cur)
										var sdir: Vector2 = cam3d.unproject_position(p3_fwd) - sp_pc
										if sdir.length_squared() > 1.0:
											sdir = sdir.normalized()
											var sperp := Vector2(-sdir.y, sdir.x)
											var c_tip: Vector2 = sp_pc + sdir * (18.0 * ring_sc)
											var c_w1: Vector2 = c_tip - sdir * (7.2 * ring_sc) + sperp * (5.2 * ring_sc)
											var c_w2: Vector2 = c_tip - sdir * (7.2 * ring_sc) - sperp * (5.2 * ring_sc)
											_overlay_ctrl.draw_line(c_w1, c_tip, sh_ring_c, 3.6, true)
											_overlay_ctrl.draw_line(c_w2, c_tip, sh_ring_c, 3.6, true)
											_overlay_ctrl.draw_line(c_w1, c_tip, lock_c, 2.0, true)
											_overlay_ctrl.draw_line(c_w2, c_tip, lock_c, 2.0, true)
							elif pv_status == "SAFE_LEAP":
								var safe_c := Color(0.490, 0.827, 0.988, pv_alpha * 0.84) # #7dd3fc sky-cyan
								_overlay_ctrl.draw_polyline(_prec_ring_pts, sh_ring_c, 3.6, true)
								_overlay_ctrl.draw_polyline(_prec_ring_pts, safe_c, 1.9, true)
								_overlay_ctrl.draw_circle(sp_l, 2.6 * ring_sc, sh_ring_c)
								_overlay_ctrl.draw_circle(sp_l, 1.8 * ring_sc, safe_c)
							else:
								var warn_c := Color(0.984, 0.573, 0.235, pv_alpha * 0.88) # #fb923c muted amber-crimson
								for si in range(0, SEG_CNT, 3):
									var p0: Vector2 = _prec_ring_pts[si]
									var p1: Vector2 = _prec_ring_pts[si + 1]
									var p2: Vector2 = _prec_ring_pts[si + 2]
									_overlay_ctrl.draw_line(p0, p1, sh_ring_c, 3.8, true)
									_overlay_ctrl.draw_line(p1, p2, sh_ring_c, 3.8, true)
									_overlay_ctrl.draw_line(p0, p1, warn_c, 2.1, true)
									_overlay_ctrl.draw_line(p1, p2, warn_c, 2.1, true)
								var xr: float = 4.2 * ring_sc
								var yr: float = 2.6 * ring_sc
								_overlay_ctrl.draw_line(sp_l + Vector2(-xr, -yr), sp_l + Vector2(xr, yr), sh_ring_c, 3.2, true)
								_overlay_ctrl.draw_line(sp_l + Vector2(xr, -yr), sp_l + Vector2(-xr, yr), sh_ring_c, 3.2, true)
								_overlay_ctrl.draw_line(sp_l + Vector2(-xr, -yr), sp_l + Vector2(xr, yr), warn_c, 1.7, true)
								_overlay_ctrl.draw_line(sp_l + Vector2(xr, -yr), sp_l + Vector2(-xr, yr), warn_c, 1.7, true)

	# 1. AAA Forged Dark-Bronze Enemy HP Bars, Delayed Damage-Drain Trails, Vector Shield Crests & Overseer Plates!
	var crown_tex: Texture2D = IconBank.get_icon("ui_crown")
	var ov_lbl_w: float = disp_font.get_string_size("OVERSEER", HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	var excl_w: float = disp_font.get_string_size("!", HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	var quest_w: float = disp_font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	var ov_pulse: float = 0.5 + 0.5 * sin(_time * 6.5)
	var banner_active: bool = false
	var banner_rect := Rect2()
	var wow_ui_ref: Variant = m.get("wow_ui")
	if is_instance_valid(wow_ui_ref) and wow_ui_ref is Control:
		var wow_ctrl: Control = wow_ui_ref as Control
		if wow_ctrl.has_method("is_boss_banner_active") and bool(wow_ctrl.call("is_boss_banner_active")):
			banner_active = true
			if wow_ctrl.has_method("get_boss_banner_rect"):
				banner_rect = wow_ctrl.call("get_boss_banner_rect", 8.0) as Rect2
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
		if _cam_ots_snap_active and cam3d.global_position.distance_squared_to(p3) > 324.0:
			continue
		if cam3d.is_position_behind(p3):
			continue
		var torso_p3 := Vector3(w2.x * SCALE_2D_TO_3D, sample_height_3d(w2) + (1.65 if sz_t >= 2 else 1.15) + maxf(0.0, float(e.get("height_z", 0.0))), w2.y * SCALE_2D_TO_3D)
		if _is_world_point_occluded_from_cam(torso_p3) and _is_world_point_occluded_from_cam(p3):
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
		if banner_active:
			var plate_top: float = by - (21.0 if is_ov else 18.0)
			var plate_w: float = maxf(bar_w + 10.0, ((15.0 if crown_tex != null else 0.0) + ov_lbl_w + 26.0) if is_ov else bar_w + 10.0)
			var plate_rect := Rect2(sp.x - plate_w * 0.5, plate_top, plate_w, (by + bar_h + 6.0) - plate_top)
			if (is_ov and str(e.get("alert", "UNWARY")) == "HOSTILE") or (banner_rect.size.x > 0.0 and banner_rect.intersects(plate_rect)):
				continue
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
	if m.realtime != null and is_instance_valid(m.realtime.kick_preview_lbl) and m.realtime.kick_preview_lbl.visible and _kick_tip_visible:
		var ktxt: String = m.realtime.kick_preview_lbl.text
		var kp3: Vector3 = _kick_tip_pos + Vector3(0.0, 0.95, 0.0)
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
		var draw_p := Vector2(sp_p.x - tw_p * 0.5, sp_p.y - float(pd.get("y_off_px", 0.0)))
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
		"EXPLOSION":
			fname = "res://art/vfx/vfx_explosion_6x6.png"
			if not _asset_exists(fname):
				fname = "res://art/vfx/vfx_explosion_4x4.png"
		"FIRE_FLUID": fname = "res://art/vfx/vfx_fire_fluid_512.png"
		"SMOKE_VOL": fname = "res://art/vfx/vfx_smoke_vol_512.png"
		"BLAST_SMOKE": fname = "res://art/vfx/vfx_blast_smoke_6x6.png"
		"SHOCK_DUST":
			fname = "res://art/vfx/vfx_shock_dust_6x6.png"
			if not _asset_exists(fname):
				fname = "res://art/vfx/vfx_shock_dust_4x4.png"
		"WATER_NS": fname = "res://art/vfx/vfx_water_ns_512.png"
		"OIL_VISC": fname = "res://art/vfx/vfx_oil_viscous_512.png"
		"ACID_VITRIOL": fname = "res://art/vfx/vfx_acid_vitriol_512.png"
		"FIRE_LOOP": fname = "res://art/vfx/vfx_fire_loop_6x6.png"
		"SMOKE":
			fname = "res://art/vfx/vfx_smoke_plume_6x6.png"
			if not _asset_exists(fname):
				fname = "res://art/vfx/vfx_smoke_plume_4x4.png"
		"SPLASH":
			fname = "res://art/vfx/vfx_splash_6x6.png"
			if not _asset_exists(fname):
				fname = "res://art/vfx/vfx_splash_4x4.png"
		"ACID": fname = "res://art/vfx/vfx_acid_4x4.png"
		"IMPACT": fname = "res://art/vfx/vfx_impact_4x4.png"
	_flipbook_is_6x6[kind] = fname.ends_with("_6x6.png")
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
	var is_6x6: bool = bool(_flipbook_is_6x6.get(kind, (kind in ["EXPLOSION", "FIRE_LOOP", "BLAST_SMOKE"]) and tex.get_width() >= 1000))
	var grid_n: float = 6.0 if is_6x6 else 4.0
	var mi := MeshInstance3D.new()
	mi.mesh = _vfx_unit_quad if _vfx_unit_quad != null else QuadMesh.new()
	mi.position = pos3
	mi.scale = Vector3(sz_3d, sz_3d, 1.0)
	mi.visible = (delay <= 0.001)
	var fmat := ShaderMaterial.new()
	# Never render channel-packed BLAST_SMOKE raw RGB through _flipbook_shader — route cleanly to _blast_smoke_shader!
	if kind == "BLAST_SMOKE" and _blast_smoke_shader != null:
		fmat.shader = _blast_smoke_shader
		fmat.render_priority = render_prio
		fmat.set_shader_parameter("smoke_sheet", tex)
		var fl_bs: Texture2D = _get_flipbook_tex("FIRE_FLUID")
		if fl_bs != null:
			fmat.set_shader_parameter("fluid_tex", fl_bs)
		fmat.set_shader_parameter("grid_n", grid_n)
		fmat.set_shader_parameter("progress", 0.0)
		fmat.set_shader_parameter("max_opacity", clampf(tint.a * 0.88, 0.15, 0.92))
		fmat.set_shader_parameter("soft_depth", clampf(sz_3d * 0.12, 0.30, 0.78))
		fmat.set_shader_parameter("smoke_mode", 0.0)
		fmat.set_shader_parameter("flip_x", 1.0 if randf() > 0.5 else 0.0)
		fmat.set_shader_parameter("ember_heat", 0.35)
		fmat.set_shader_parameter("smoke_dark", Color(0.024, 0.026, 0.034))
		fmat.set_shader_parameter("smoke_lit", Color(0.36, 0.37, 0.42))
		fmat.set_shader_parameter("ember_col", Color(1.45, 0.54, 0.12))
		_bind_6way_smoke_params(fmat, "BLAST_SMOKE")
	else:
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
		if kind in ["SMOKE", "SHOCK_DUST", "BLAST_SMOKE"]:
			_bind_6way_smoke_params(fmat, kind)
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
		stamp_history_wet(sim_wpos, 1.55, 0.88)
	if kind in ["EXPLOSION", "IMPACT"]:
		spawn_flash_light_3d(pos3 + Vector3(0.0, 0.6, 0.0), Color(1.0, 0.60, 0.18) if kind == "EXPLOSION" else tint, 7.5 if kind == "EXPLOSION" else 3.2, 0.34)

func spawn_flash_light_3d(pos3: Vector3, col: Color, energy: float = 4.0, dur: float = 0.28, light_range: float = 16.0) -> void:
	if not active:
		return
	_flash_lights.append({"pos": pos3, "col": col, "energy": energy, "ttl": dur, "max_ttl": dur, "range": light_range})

# ==============================================================================
# Foundry "WOW" Moments Visual Spectacle FX (0 Extra OmniLight3Ds!)
# ==============================================================================

func _release_foundry_fx_entry(entry: Dictionary) -> void:
	var pool_tag: String = str(entry.get("foam_pool", ""))
	if pool_tag != "":
		var pm: Variant = entry.get("mat")
		if pm is ShaderMaterial:
			if pool_tag == "SPLASH" and not _flume_splash_mat_free.has(pm):
				_flume_splash_mat_free.append(pm as ShaderMaterial)
			elif pool_tag == "MIST" and not _flume_mist_mat_free.has(pm):
				var pm_m := pm as ShaderMaterial
				pm_m.set_shader_parameter("hdr_boost", 1.0)
				pm_m.set_shader_parameter("soft_depth", 0.36)
				pm_m.set_shader_parameter("tint", Color(0.80, 0.93, 1.0, 0.36))
				_flume_mist_mat_free.append(pm_m)
			elif pool_tag == "RING" and not _foundry_ring_mat_free.has(pm):
				_foundry_ring_mat_free.append(pm as ShaderMaterial)
		entry["foam_pool"] = ""

func _release_all_flume_foam_mats() -> void:
	_flume_splash_mat_free.clear()
	for fm_s in _flume_splash_mat_all:
		if fm_s != null:
			_flume_splash_mat_free.append(fm_s)
	_flume_mist_mat_free.clear()
	for fm_m in _flume_mist_mat_all:
		if fm_m != null:
			_flume_mist_mat_free.append(fm_m)

func _acquire_flume_foam_mat(is_mist: bool) -> ShaderMaterial:
	if _flipbook_shader == null:
		return null
	var free_arr: Array[ShaderMaterial] = _flume_mist_mat_free if is_mist else _flume_splash_mat_free
	var all_arr: Array[ShaderMaterial] = _flume_mist_mat_all if is_mist else _flume_splash_mat_all
	if not free_arr.is_empty():
		return free_arr.pop_back() as ShaderMaterial
	if all_arr.size() >= FLUME_FOAM_MAT_POOL_CAP:
		return null
	var kind_k: String = "SMOKE" if is_mist else "SPLASH"
	var tex: Texture2D = _get_flipbook_tex(kind_k)
	if tex == null:
		return null
	var grid_n: float = 6.0 if bool(_flipbook_is_6x6.get(kind_k, tex.get_width() >= 1000)) else 4.0
	var sm := ShaderMaterial.new()
	sm.shader = _flipbook_shader
	sm.render_priority = 6
	sm.set_shader_parameter("flipbook_tex", tex)
	sm.set_shader_parameter("grid_cols", grid_n)
	sm.set_shader_parameter("grid_rows", grid_n)
	sm.set_shader_parameter("progress", 0.0)
	sm.set_shader_parameter("fire_bloom_mode", 0.0)
	if is_mist:
		sm.set_shader_parameter("water_splash_mode", 0.0)
		sm.set_shader_parameter("hdr_boost", 1.0)
		sm.set_shader_parameter("soft_depth", 0.36)
		sm.set_shader_parameter("tint", Color(0.80, 0.93, 1.0, 0.36))
		_bind_6way_smoke_params(sm, "SMOKE")
	else:
		sm.set_shader_parameter("water_splash_mode", 1.0)
		sm.set_shader_parameter("hdr_boost", 1.05)
		sm.set_shader_parameter("soft_depth", 0.30)
		sm.set_shader_parameter("tint", Color(0.84, 0.90, 0.96, 0.54))
	all_arr.append(sm)
	return sm

func _get_flume_foam_fallback_mat() -> StandardMaterial3D:
	if _flume_foam_fb_mat != null:
		return _flume_foam_fb_mat
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.86, 0.96, 1.0, 0.65), Color(0.82, 0.95, 1.0, 0.28), Color(0.80, 0.94, 1.0, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.52, 1.0])
	_flume_foam_fb_tex = GradientTexture2D.new()
	_flume_foam_fb_tex.gradient = grad
	_flume_foam_fb_tex.fill = GradientTexture2D.FILL_RADIAL
	_flume_foam_fb_tex.fill_from = Vector2(0.5, 0.5)
	_flume_foam_fb_tex.fill_to = Vector2(0.5, 0.0)
	_flume_foam_fb_tex.width = 32
	_flume_foam_fb_tex.height = 32
	_flume_foam_fb_mat = StandardMaterial3D.new()
	_flume_foam_fb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flume_foam_fb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flume_foam_fb_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_flume_foam_fb_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_flume_foam_fb_mat.billboard_keep_scale = true
	_flume_foam_fb_mat.albedo_texture = _flume_foam_fb_tex
	_flume_foam_fb_mat.albedo_color = Color(0.86, 0.97, 1.0, 0.62)
	return _flume_foam_fb_mat

func _seed_obstacle_pbr_mats() -> void:
	if m == null or m.obstacles_sys == null or not (m.obstacles_sys._shared_mats_3d is Dictionary):
		return
	var om: Dictionary = m.obstacles_sys._shared_mats_3d
	var is_f_om: bool = (_current_chapter() >= 5)
	var specs: Array = [
		["throttle_crimson", Color(0.24, 0.16, 0.16), 0.76, 0.42, Color(0.28, 0.08, 0.05), 0.14],
		["damper_idle", Color(0.32, 0.16, 0.06) if is_f_om else Color(0.42, 0.22, 0.10), 0.30 if is_f_om else 0.28, 0.45 if is_f_om else 0.34, Color(0.88, 0.34, 0.08) if is_f_om else Color(0.92, 0.40, 0.10), 0.55 if is_f_om else 0.62],
		["damper_overstoke", Color(0.98, 0.50, 0.14), 0.15, 0.24, Color(1.0, 0.48, 0.10), 2.15],
		["damper_choked", Color(0.24, 0.62, 0.78), 0.20, 0.28, Color(0.28, 0.74, 0.94), 1.35],
		["seal_locked", Color(0.36, 0.14, 0.04) if is_f_om else Color(0.56, 0.16, 0.14), 0.35 if is_f_om else 0.42, 0.45 if is_f_om else 0.32, Color(0.96, 0.36, 0.06) if is_f_om else Color(0.88, 0.22, 0.12), 0.95 if is_f_om else 1.15],
		["seal_crank", Color(0.86, 0.66, 0.22), 0.32, 0.28, Color(0.96, 0.72, 0.18), 1.65],
		["seal_open", Color(0.14, 0.68, 0.52) if is_f_om else Color(0.18, 0.72, 0.48), 0.28, 0.38 if is_f_om else 0.28, Color(0.16, 0.84, 0.62) if is_f_om else Color(0.22, 0.86, 0.56), 1.35],
		["shock_idle", Color(0.16, 0.48, 0.72), 0.18, 0.22, Color(0.28, 0.78, 1.0), 1.05],
		["slag_crust_dark", Color(0.09, 0.07, 0.07), 0.22, 0.86, Color(0.24, 0.06, 0.02), 0.22],
		["slag_crust_crack", Color(0.96, 0.40, 0.06), 0.08, 0.28, Color(1.0, 0.42, 0.06), 2.35],
		["sluice_molten", Color(0.26, 0.10, 0.04), 0.18, 0.62, Color(0.96, 0.38, 0.06), 1.45],
	]
	for sp in specs:
		var k: String = str(sp[0])
		var sm: StandardMaterial3D = om.get(k) as StandardMaterial3D
		if sm == null:
			sm = StandardMaterial3D.new()
			om[k] = sm
		sm.albedo_color = sp[1] as Color
		sm.metallic = float(sp[2])
		sm.roughness = float(sp[3])
		sm.emission_enabled = true
		sm.emission = sp[4] as Color
		sm.emission_energy_multiplier = float(sp[5])
	var sb_sm: StandardMaterial3D = om.get("shock_beam") as StandardMaterial3D
	if sb_sm == null:
		sb_sm = StandardMaterial3D.new()
		om["shock_beam"] = sb_sm
	sb_sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sb_sm.albedo_color = Color(0.18, 0.62, 0.95, 0.24)
	sb_sm.metallic = 0.0
	sb_sm.roughness = 0.25
	sb_sm.emission_enabled = true
	sb_sm.emission = Color(0.16, 0.60, 0.94)
	sb_sm.emission_energy_multiplier = 1.15

func _push_foundry_fx_entry(entry: Dictionary) -> void:
	while _active_foundry_fx.size() >= 64:
		var old_fx: Dictionary = _active_foundry_fx.pop_front()
		_release_foundry_fx_entry(old_fx)
		var old_n: Variant = old_fx.get("node")
		if is_instance_valid(old_n):
			(old_n as Node).queue_free()
	_active_foundry_fx.append(entry)

func _update_foundry_fx_3d(delta: float) -> void:
	if _lingering_steam_timer > 0.0:
		_lingering_steam_timer = maxf(0.0, _lingering_steam_timer - delta)
		if active and vfx_root != null and delta > 0.0:
			_lingering_steam_accum -= delta
			if _lingering_steam_accum <= 0.0:
				_lingering_steam_accum = randf_range(0.45, 0.72)
				var a_st: float = clampf(lerpf(0.06, 0.20, _lingering_steam_timer / 8.0), 0.04, 0.22)
				var off_st := Vector3(randf_range(-4.8, 4.8), randf_range(0.35, 1.35), randf_range(-3.6, 3.6))
				_spawn_foundry_steam_puff_3d(
					_lingering_steam_center_3d + off_st,
					Vector3(randf_range(-0.35, 0.35), randf_range(0.28, 0.48), randf_range(-0.25, 0.25)),
					Color(0.84, 0.88, 0.92, a_st),
					Vector3(2.0, 1.8, 1.0),
					Vector3(4.6, 4.0, 1.0),
					2.8
				)
	if _active_foundry_fx.is_empty():
		return
	for i in range(_active_foundry_fx.size() - 1, -1, -1):
		var fx: Dictionary = _active_foundry_fx[i]
		var nd: Variant = fx.get("node")
		fx["t"] = float(fx.get("t", 0.0)) + delta
		var t: float = float(fx["t"])
		var dur: float = maxf(0.05, float(fx.get("dur", 0.55)))
		if not is_instance_valid(nd) or t >= dur:
			_release_foundry_fx_entry(fx)
			if is_instance_valid(nd):
				(nd as Node).queue_free()
			_active_foundry_fx.remove_at(i)
			continue
		var u: float = clampf(t / dur, 0.0, 1.0)
		var n3 := nd as Node3D
		var kind: String = str(fx.get("kind", "FOAM"))
		var vel: Vector3 = fx.get("vel", Vector3.ZERO)
		if kind == "FOAM":
			vel.y -= float(fx.get("grav", 2.4)) * delta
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
		if mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter("progress", u)
		elif mat is StandardMaterial3D:
			var sm := mat as StandardMaterial3D
			var ba: float = float(fx.get("base_alpha", 0.85))
			var alpha_env: float = (sin(minf(u / 0.14, 1.0) * PI * 0.5) * pow(1.0 - u, 1.35)) if kind == "PLUME" else ((sin(minf(u / 0.12, 1.0) * PI * 0.5) * pow(1.0 - u, 1.15)) if kind == "GLINT" else (1.0 - u * u))
			var c_now: Color = sm.albedo_color
			c_now.a = clampf(ba * alpha_env, 0.0, 1.0)
			sm.albedo_color = c_now

func _make_foundry_flipbook_mat(kind_k: String, tint_c: Color, hdr: float, soft_d: float, is_fire: bool) -> Material:
	if _flipbook_shader != null:
		var tex: Texture2D = _get_flipbook_tex(kind_k)
		if tex != null:
			var grid_n: float = 6.0 if bool(_flipbook_is_6x6.get(kind_k, tex.get_width() >= 1000)) else 4.0
			var sm := ShaderMaterial.new()
			sm.shader = _flipbook_shader
			sm.render_priority = 6
			sm.set_shader_parameter("flipbook_tex", tex)
			sm.set_shader_parameter("grid_cols", grid_n)
			sm.set_shader_parameter("grid_rows", grid_n)
			sm.set_shader_parameter("progress", 0.0)
			sm.set_shader_parameter("hdr_boost", hdr)
			sm.set_shader_parameter("soft_depth", soft_d)
			sm.set_shader_parameter("spin_rad", randf_range(-0.32, 0.32))
			sm.set_shader_parameter("fire_bloom_mode", 1.0 if is_fire else 0.0)
			sm.set_shader_parameter("water_splash_mode", 0.0)
			sm.set_shader_parameter("tint", tint_c)
			if not is_fire and kind_k in ["SMOKE", "SHOCK_DUST", "BLAST_SMOKE"]:
				_bind_6way_smoke_params(sm, kind_k)
			return sm
	var fb := _get_flume_foam_fallback_mat().duplicate() as StandardMaterial3D
	fb.albedo_color = tint_c
	return fb

func _make_foundry_ring_fallback_mat(col: Color) -> StandardMaterial3D:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(col.r, col.g, col.b, 0.0), Color(col.r, col.g, col.b, 0.0), Color(col.r, col.g, col.b, col.a), Color(col.r, col.g, col.b, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.72, 0.88, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(0.5, 0.0)
	gtex.width = 64
	gtex.height = 64
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	rmat.render_priority = 6
	rmat.albedo_texture = gtex
	rmat.albedo_color = Color(1.0, 1.0, 1.0, col.a)
	return rmat

func trigger_furnace_overstoke_fx_3d(world_2d_pos: Vector2) -> void:
	_overstoke_fx_timer = 6.5
	mark_gi_dirty(false)
	var orig_y3: float = sample_height_3d(world_2d_pos)
	var orig_3d := Vector3(world_2d_pos.x * SCALE_2D_TO_3D, orig_y3 + 1.6, world_2d_pos.y * SCALE_2D_TO_3D)
	# Schedule ~8 s of lingering wispy low-alpha steam drifts across the Pouring Heart (COLOSSUS_MOLD)!
	_lingering_steam_timer = 8.0
	_lingering_steam_accum = 0.30
	_lingering_steam_center_3d = orig_3d
	for cb_ls in _level_data.get("casting_beds", []):
		if cb_ls is Dictionary and bool((cb_ls as Dictionary).get("is_colossus_mold", false)):
			var mp_ls: Vector2i = (cb_ls as Dictionary).get("pos", Vector2i(28, 11))
			_lingering_steam_center_3d = Builder.grid_to_3d_center(mp_ls, int(m.elevation.get(mp_ls, 2))) + Vector3(0.0, 0.65, 0.0) if m != null else orig_3d
			break
	spawn_flash_light_3d(orig_3d, Color(1.0, 0.68, 0.24), 6.0, 0.72, 17.0)
	if vfx_root == null:
		return
	if _vfx_unit_quad == null:
		_vfx_unit_quad = QuadMesh.new()
		_vfx_unit_quad.size = Vector2(1.0, 1.0)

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

	var first_f_flash: bool = false
	for fp_p in plume_pts:
		if not first_f_flash:
			spawn_flash_light_3d(fp_p + Vector3(0.0, 2.2, 0.4), Color(1.0, 0.58, 0.16), 6.8, 0.85, 19.0)
			first_f_flash = true
		# Soft volumetric billboard flipbook fire-roar & 6-way soot plume (0 CylinderMesh cones, clamped HDR!)
		var fire_specs := [
			[Vector3(0.0, 2.05, -0.22), Color(1.0, 0.56, 0.16, 0.56), 0.72, Vector3(1.85, 2.45, 1.0), Vector3(3.10, 4.35, 1.0), 0.62, 2.55],
			[Vector3(0.08, 3.25, -0.26), Color(1.0, 0.72, 0.28, 0.42), 0.68, Vector3(1.45, 2.05, 1.0), Vector3(2.55, 3.65, 1.0), 0.82, 2.95],
		]
		for fs in fire_specs:
			var fmat: Material = _make_foundry_flipbook_mat("FIRE_LOOP", fs[1] as Color, float(fs[2]), 0.52, true)
			var fmi := MeshInstance3D.new()
			fmi.mesh = _vfx_unit_quad
			fmi.position = fp_p + (fs[0] as Vector3)
			fmi.material_override = fmat
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fmi.layers = 2
			vfx_root.add_child(fmi)
			_push_foundry_fx_entry({
				"node": fmi, "mat": fmat, "vel": Vector3(0.0, float(fs[5]), 0.0),
				"t": 0.0, "dur": float(fs[6]), "kind": "PLUME",
				"base_sc": fs[3] as Vector3, "end_sc": fs[4] as Vector3, "base_alpha": (fs[1] as Color).a,
			})
		for sk_i in range(2):
			var sm_mat: Material = _make_foundry_flipbook_mat("SMOKE", Color(0.72, 0.62, 0.56, 0.42 - float(sk_i) * 0.08), 0.85, 0.68, false)
			var smi := MeshInstance3D.new()
			smi.mesh = _vfx_unit_quad
			smi.position = fp_p + Vector3((float(sk_i) - 0.5) * 0.36, 3.15 + float(sk_i) * 1.15, -0.30)
			smi.material_override = sm_mat
			smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			smi.layers = 2
			vfx_root.add_child(smi)
			_push_foundry_fx_entry({
				"node": smi, "mat": sm_mat, "vel": Vector3((float(sk_i) - 0.5) * 0.25, 0.95 + float(sk_i) * 0.22, 0.0),
				"t": 0.0, "dur": 3.1 + float(sk_i) * 0.45, "kind": "PLUME",
				"base_sc": Vector3(1.8, 1.8, 1.0), "end_sc": Vector3(4.2, 4.0, 1.0), "base_alpha": 0.42 - float(sk_i) * 0.08,
			})
		if active:
			spawn_explosion_sparks_3d(fp_p + Vector3(0.0, 2.4, 0.2), fp_p.y, 12, 1.35)

func trigger_thermal_shock_fx_3d(world_2d_pos: Vector2) -> void:
	_overstoke_fx_timer = maxf(_overstoke_fx_timer, 3.5)
	stamp_history_scorch(world_2d_pos, 2.4, 0.92, 1.0)
	stamp_history_wet(world_2d_pos, 3.0, 0.85)
	mark_gi_dirty(true)
	var base_y3: float = sample_height_3d(world_2d_pos)
	var center3 := Vector3(world_2d_pos.x * SCALE_2D_TO_3D, base_y3 + 0.22, world_2d_pos.y * SCALE_2D_TO_3D)
	_lingering_steam_timer = maxf(_lingering_steam_timer, 8.0)
	_lingering_steam_accum = 0.15
	_lingering_steam_center_3d = center3
	spawn_flash_light_3d(center3 + Vector3(0.0, 1.8, 0.0), Color(0.68, 0.88, 0.98), 6.2, 0.78, 20.0)
	if vfx_root == null:
		return
	if _vfx_unit_quad == null:
		_vfx_unit_quad = QuadMesh.new()
		_vfx_unit_quad.size = Vector2(1.0, 1.0)

	# 1. Smooth low-alpha horizontal radial-ring QuadMesh pressure shockwave (0 TorusMesh, alpha <= 0.45, clamped HDR!)
	var rmi := MeshInstance3D.new()
	rmi.mesh = _vfx_unit_quad
	rmi.position = center3
	rmi.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
	rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rmi.layers = 2
	var rmat_use: Material
	var ring_base_sc := Vector3(13.5, 13.5, 1.0)
	var ring_end_sc := Vector3(15.0, 15.0, 1.0)
	if _shockwave_shader != null:
		var sm_r := ShaderMaterial.new()
		sm_r.shader = _shockwave_shader
		sm_r.render_priority = 6
		sm_r.set_shader_parameter("ring_color", Vector3(0.58, 0.84, 0.94))
		sm_r.set_shader_parameter("progress", 0.0)
		sm_r.set_shader_parameter("hdr_boost", 0.72)
		sm_r.set_shader_parameter("implode_mode", 0.0)
		sm_r.set_shader_parameter("dust_wave_mode", 1.0)
		rmat_use = sm_r
	else:
		rmat_use = _make_foundry_ring_fallback_mat(Color(0.66, 0.88, 0.96, 0.38))
		ring_base_sc = Vector3(1.8, 1.8, 1.0)
		ring_end_sc = Vector3(15.0, 15.0, 1.0)
	rmi.material_override = rmat_use
	vfx_root.add_child(rmi)
	_push_foundry_fx_entry({
		"node": rmi, "mat": rmat_use, "vel": Vector3(0.0, 0.14, 0.0),
		"t": 0.0, "dur": 1.35, "kind": "SHOCK_RING",
		"base_sc": ring_base_sc, "end_sc": ring_end_sc, "base_alpha": 0.38,
	})

	# 2. Billowing soft 6-way lit steam-vapor billboard flipbooks (0 SphereMesh domes, alpha <= 0.45, clamped HDR!)
	var c_mat: Material = _make_foundry_flipbook_mat("SMOKE", Color(0.76, 0.88, 0.96, 0.44), 0.86, 0.72, false)
	var dmi := MeshInstance3D.new()
	dmi.mesh = _vfx_unit_quad
	dmi.position = center3 + Vector3(0.0, 0.85, 0.0)
	dmi.material_override = c_mat
	dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dmi.layers = 2
	vfx_root.add_child(dmi)
	_push_foundry_fx_entry({
		"node": dmi, "mat": c_mat, "vel": Vector3(0.0, 0.82, 0.0),
		"t": 0.0, "dur": 1.65, "kind": "STEAM_DOME",
		"base_sc": Vector3(2.2, 2.0, 1.0), "end_sc": Vector3(6.8, 5.4, 1.0), "base_alpha": 0.44,
	})

	var lobe_dirs := [Vector2(1.0, 1.0), Vector2(-1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, -1.0)]
	for li in range(lobe_dirs.size()):
		var ld: Vector2 = lobe_dirs[li]
		var l_kind: String = "SHOCK_DUST" if (li % 2 == 0) else "SMOKE"
		var lmat: Material = _make_foundry_flipbook_mat(l_kind, Color(0.74, 0.86, 0.95, 0.38), 0.84, 0.64, false)
		var lmi := MeshInstance3D.new()
		lmi.mesh = _vfx_unit_quad
		lmi.position = center3 + Vector3(ld.x * 1.15, 0.65, ld.y * 1.15)
		lmi.material_override = lmat
		lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lmi.layers = 2
		vfx_root.add_child(lmi)
		_push_foundry_fx_entry({
			"node": lmi, "mat": lmat, "vel": Vector3(ld.x * 2.05, 1.05, ld.y * 2.05),
			"t": 0.0, "dur": 1.50 + float(li) * 0.08, "kind": "STEAM_DOME",
			"base_sc": Vector3(1.8, 1.6, 1.0), "end_sc": Vector3(4.8, 4.0, 1.0), "base_alpha": 0.38,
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
	var origin3 := Vector3(world_2d_pos.x * SCALE_2D_TO_3D, y3 + 0.24, world_2d_pos.y * SCALE_2D_TO_3D)
	if _vfx_unit_quad == null:
		_vfx_unit_quad = QuadMesh.new()
		_vfx_unit_quad.size = Vector2(1.0, 1.0)
	# 2 soft FLIP splash-spray billboards + 1 airy 6-way mist puff using pooled ShaderMaterials & shared _vfx_unit_quad (0 per-tick mesh/mat allocations!)
	for k in range(3):
		var is_mist: bool = (k == 2)
		var ang: float = float(k) * (TAU / 3.0) + randf() * 0.75
		var rad_spd: float = randf_range(0.32, 0.72) if is_mist else randf_range(0.55, 1.28)
		var pmat: ShaderMaterial = _acquire_flume_foam_mat(is_mist)
		var mat_use: Material = pmat
		var pool_tag: String = ("MIST" if is_mist else "SPLASH") if pmat != null else ""
		if pmat != null:
			pmat.set_shader_parameter("progress", 0.0)
			pmat.set_shader_parameter("spin_rad", randf_range(-0.65, 0.65))
		else:
			if (is_mist and _flume_mist_mat_all.size() >= FLUME_FOAM_MAT_POOL_CAP) or (not is_mist and _flume_splash_mat_all.size() >= FLUME_FOAM_MAT_POOL_CAP):
				continue
			mat_use = _get_flume_foam_fallback_mat()
		var fmi := MeshInstance3D.new()
		fmi.mesh = _vfx_unit_quad
		fmi.position = origin3 + Vector3(cos(ang) * (0.14 if is_mist else 0.22), randf_range(0.04, 0.22), sin(ang) * (0.14 if is_mist else 0.22))
		fmi.material_override = mat_use
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fmi.layers = 2
		vfx_root.add_child(fmi)
		_push_foundry_fx_entry({
			"node": fmi,
			"mat": pmat if pmat != null else null,
			"foam_pool": pool_tag,
			"vel": Vector3(cos(ang) * rad_spd, randf_range(0.52, 0.92) if is_mist else randf_range(0.88, 1.56), sin(ang) * rad_spd),
			"grav": 0.95 if is_mist else 2.25,
			"t": 0.0,
			"dur": randf_range(0.50, 0.64) if is_mist else randf_range(0.42, 0.56),
			"kind": "FOAM",
			"base_sc": Vector3(0.58, 0.58, 1.0) if is_mist else Vector3(0.52, 0.52, 1.0),
			"end_sc": Vector3(1.36, 1.24, 1.0) if is_mist else Vector3(1.22, 1.12, 1.0),
			"base_alpha": 0.36 if is_mist else 0.54,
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

# ==============================================================================
# Foundry ABC: Living Mechanical Loops, Pooled FX Helpers & Public Hooks (0 OmniLights!)
# ==============================================================================

func _to_vec2i_safe(v: Variant, fallback: Vector2i = Vector2i(-1, -1)) -> Vector2i:
	if v is Vector2i:
		return v as Vector2i
	if v is Vector2:
		var vv := v as Vector2
		return Vector2i(int(round(vv.x)), int(round(vv.y)))
	if v is Array and (v as Array).size() >= 2:
		var va := v as Array
		return Vector2i(int(va[0]), int(va[1]))
	return fallback

func _reset_slag_channel_wave_state() -> void:
	_slag_wave_running = false
	_slag_wave_pts.clear()
	_slag_wave_t = 0.0
	_slag_wave_dur = 1.5
	var m_sc: Variant = _mats.get("_cached_slag_channel_molten")
	if m_sc is ShaderMaterial:
		var sm_sc := m_sc as ShaderMaterial
		sm_sc.set_shader_parameter("slag_wave_active", 0.0)
		sm_sc.set_shader_parameter("slag_wave_dir_xz", Vector2.ZERO)

func _release_all_foundry_ring_mats() -> void:
	_foundry_ring_mat_free.clear()
	for rm_f in _foundry_ring_mat_all:
		if rm_f != null:
			_foundry_ring_mat_free.append(rm_f)

func _acquire_foundry_ring_mat() -> ShaderMaterial:
	if _shockwave_shader == null:
		return null
	if not _foundry_ring_mat_free.is_empty():
		return _foundry_ring_mat_free.pop_back() as ShaderMaterial
	if _foundry_ring_mat_all.size() >= FOUNDRY_RING_MAT_POOL_CAP:
		return null
	var sm := ShaderMaterial.new()
	sm.shader = _shockwave_shader
	sm.render_priority = 6
	sm.set_shader_parameter("implode_mode", 0.0)
	sm.set_shader_parameter("progress", 0.0)
	_foundry_ring_mat_all.append(sm)
	return sm

func _get_foundry_ring_fallback_mat() -> StandardMaterial3D:
	if _foundry_ring_fb_mat != null:
		return _foundry_ring_fb_mat
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.0), Color(1.0, 1.0, 1.0, 0.0), Color(1.0, 1.0, 1.0, 0.65), Color(1.0, 1.0, 1.0, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.72, 0.88, 1.0])
	_foundry_ring_fb_tex = GradientTexture2D.new()
	_foundry_ring_fb_tex.gradient = grad
	_foundry_ring_fb_tex.fill = GradientTexture2D.FILL_RADIAL
	_foundry_ring_fb_tex.fill_from = Vector2(0.5, 0.5)
	_foundry_ring_fb_tex.fill_to = Vector2(0.5, 0.0)
	_foundry_ring_fb_tex.width = 64
	_foundry_ring_fb_tex.height = 64
	_foundry_ring_fb_mat = StandardMaterial3D.new()
	_foundry_ring_fb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_foundry_ring_fb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_foundry_ring_fb_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_foundry_ring_fb_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_foundry_ring_fb_mat.vertex_color_use_as_albedo = false
	_foundry_ring_fb_mat.render_priority = 6
	_foundry_ring_fb_mat.albedo_texture = _foundry_ring_fb_tex
	_foundry_ring_fb_mat.albedo_color = Color(0.80, 0.86, 0.90, 0.28)
	return _foundry_ring_fb_mat

func _spawn_foundry_steam_puff_3d(pos3: Vector3, vel3: Vector3, tint_c: Color, base_sc: Vector3, end_sc: Vector3, dur: float = 0.65) -> void:
	if vfx_root == null or not is_instance_valid(vfx_root):
		return
	if _vfx_unit_quad == null:
		_vfx_unit_quad = QuadMesh.new()
		_vfx_unit_quad.size = Vector2(1.0, 1.0)
	var pmat: ShaderMaterial = _acquire_flume_foam_mat(true)
	var mat_use: Material = pmat
	var pool_tag: String = "MIST" if pmat != null else ""
	if pmat != null:
		pmat.set_shader_parameter("progress", 0.0)
		pmat.set_shader_parameter("spin_rad", randf_range(-0.45, 0.45))
		pmat.set_shader_parameter("hdr_boost", 0.85)
		pmat.set_shader_parameter("soft_depth", 0.46)
		pmat.set_shader_parameter("tint", tint_c)
	else:
		if _flume_mist_mat_all.size() >= FLUME_FOAM_MAT_POOL_CAP:
			return
		mat_use = _get_flume_foam_fallback_mat()
	var smi := MeshInstance3D.new()
	smi.mesh = _vfx_unit_quad
	smi.position = pos3
	smi.material_override = mat_use
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smi.layers = 2
	vfx_root.add_child(smi)
	_push_foundry_fx_entry({
		"node": smi,
		"mat": pmat if pmat != null else null,
		"foam_pool": pool_tag,
		"vel": vel3,
		"t": 0.0,
		"dur": maxf(0.10, dur),
		"kind": "STEAM",
		"base_sc": base_sc,
		"end_sc": end_sc,
		"base_alpha": tint_c.a,
	})

func _spawn_foundry_ripple_ring_3d(pos3: Vector3, start_d: float, end_d: float, dur: float, ring_col: Vector3, hdr_boost: float, dust_wave: bool, base_alpha: float) -> void:
	if vfx_root == null or not is_instance_valid(vfx_root):
		return
	if _vfx_unit_quad == null:
		_vfx_unit_quad = QuadMesh.new()
		_vfx_unit_quad.size = Vector2(1.0, 1.0)
	var rmat: ShaderMaterial = _acquire_foundry_ring_mat()
	var mat_use: Material = rmat
	var pool_tag: String = "RING" if rmat != null else ""
	if rmat != null:
		rmat.set_shader_parameter("ring_color", ring_col)
		rmat.set_shader_parameter("progress", 0.0)
		rmat.set_shader_parameter("hdr_boost", clampf(hdr_boost, 0.3, 1.4))
		rmat.set_shader_parameter("implode_mode", 0.0)
		rmat.set_shader_parameter("dust_wave_mode", 1.0 if dust_wave else 0.0)
	else:
		if _foundry_ring_mat_all.size() >= FOUNDRY_RING_MAT_POOL_CAP:
			return
		mat_use = _get_foundry_ring_fallback_mat()
	var rmi := MeshInstance3D.new()
	rmi.mesh = _vfx_unit_quad
	rmi.position = pos3
	rmi.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
	rmi.material_override = mat_use
	rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rmi.layers = 2
	vfx_root.add_child(rmi)
	_push_foundry_fx_entry({
		"node": rmi,
		"mat": rmat if rmat != null else null,
		"foam_pool": pool_tag,
		"vel": Vector3.ZERO,
		"t": 0.0,
		"dur": maxf(0.10, dur),
		"kind": "RING",
		"base_sc": Vector3(start_d, start_d, 1.0),
		"end_sc": Vector3(end_d, end_d, 1.0),
		"base_alpha": base_alpha,
	})

func _cache_foundry_living_nodes() -> void:
	for pm_old in _piston_pad_fov_mats:
		_fov_shader_mats.erase(pm_old)
	_piston_pad_fov_mats.clear()
	_cached_bellows_paddles.clear()
	_cached_abyss_flywheels.clear()
	_cached_shrine_crystals.clear()
	_cached_valve_wheels.clear()
	_cached_slag_crusts.clear()
	_cached_exit_bolt_l = null
	_cached_exit_bolt_r = null

	var owned_paddles: Dictionary = {}
	for br_o in _level_data.get("bellows_rigs", []):
		if br_o is Dictionary:
			var tb_o: Variant = (br_o as Dictionary).get("top_board")
			if is_instance_valid(tb_o) and tb_o is Node:
				owned_paddles[(tb_o as Node).get_instance_id()] = true
			var pd_o: Variant = (br_o as Dictionary).get("paddle")
			if is_instance_valid(pd_o) and pd_o is Node:
				owned_paddles[(pd_o as Node).get_instance_id()] = true

	var ep_d: Dictionary = _level_data.get("exit_portal", {})
	if not ep_d.is_empty():
		var bl_v: Variant = ep_d.get("bolt_l")
		if is_instance_valid(bl_v) and bl_v is Node3D:
			_cached_exit_bolt_l = bl_v as Node3D
		var br_v: Variant = ep_d.get("bolt_r")
		if is_instance_valid(br_v) and br_v is Node3D:
			_cached_exit_bolt_r = br_v as Node3D

	var seen_shrines: Dictionary = {}
	var map_sz_3d := Vector2(float(maxi(1, _fov_w)) * TILE_3D, float(maxi(1, _fov_h)) * TILE_3D)
	var roots_scan: Array = [level_root, clutter_root, obstacles_root, props_root]
	var stk: Array[Node] = []
	for rn in roots_scan:
		if is_instance_valid(rn) and rn is Node:
			stk.append(rn as Node)
	while not stk.is_empty():
		var cur: Node = stk.pop_back()
		if cur.is_queued_for_deletion():
			continue
		var nm: String = str(cur.name)
		if cur is Node3D:
			var cur3 := cur as Node3D
			if nm == "BellowsPaddlePivot":
				if not owned_paddles.has(cur.get_instance_id()):
					var bp_tp: Vector2i = Vector2i(-99, -99)
					if cur.has_meta("tile_pos"):
						bp_tp = _to_vec2i_safe(cur.get_meta("tile_pos"), Vector2i(-99, -99))
					if bp_tp.x < -50:
						var bp_wp: Vector3 = cur3.global_position if cur3.is_inside_tree() else cur3.position
						bp_tp = Vector2i(int(floor(bp_wp.x / TILE_3D)), int(floor(bp_wp.z / TILE_3D)))
					var bp_ph: float = float(cur.get_meta("phase")) if cur.has_meta("phase") else float(_cached_bellows_paddles.size()) * 0.65
					_cached_bellows_paddles.append({"node": cur3, "phase": bp_ph, "tile_pos": bp_tp})
			elif nm.begins_with("AbyssFlywheel_"):
				_cached_abyss_flywheels.append({"node": cur3, "speed": float(cur.get_meta("spin_speed", 0.09))})
			elif nm == "ShrineCrystalPivot":
				var cid: int = cur.get_instance_id()
				if not seen_shrines.has(cid):
					seen_shrines[cid] = true
					_cached_shrine_crystals.append(cur3)
			elif nm == "ValveWheelPivot":
				var tp_v: Vector2i = _to_vec2i_safe(cur.get_meta("tile_pos") if cur.has_meta("tile_pos") else null, Vector2i(-99, -99))
				if tp_v.x < -50:
					var wp_n: Vector3 = cur3.global_position if cur3.is_inside_tree() else cur3.position
					tp_v = Vector2i(int(floor(wp_n.x / TILE_3D)), int(floor(wp_n.z / TILE_3D)))
				var ax_raw: Variant = cur.get_meta("spin_axis", Vector3.UP)
				var ax_v: Vector3 = (ax_raw as Vector3).normalized() if (ax_raw is Vector3 and (ax_raw as Vector3).length_squared() > 0.0001) else Vector3.UP
				_cached_valve_wheels.append({
					"node": cur3,
					"tile_pos": tp_v,
					"spin_axis": ax_v,
					"base_basis": cur3.basis.orthonormalized(),
					"cur_angle": 0.0,
					"start_angle": 0.0,
					"target_angle": 0.0,
					"t": 0.0,
					"dur": 0.55,
					"active": false,
				})
			elif nm == "ExitBoltL" and _cached_exit_bolt_l == null:
				_cached_exit_bolt_l = cur3
			elif nm == "ExitBoltR" and _cached_exit_bolt_r == null:
				_cached_exit_bolt_r = cur3
			elif nm == "SlagCrustMesh" and cur is MeshInstance3D:
				var c_par: Node3D = cur.get_parent() as Node3D
				var c_tp: Vector2i = _to_vec2i_safe(cur.get_meta("tile_pos") if cur.has_meta("tile_pos") else null, Vector2i(-99, -99))
				if c_tp.x < -50:
					var wp_c: Vector3 = cur3.global_position if cur3.is_inside_tree() else cur3.position
					c_tp = Vector2i(int(floor(wp_c.x / TILE_3D)), int(floor(wp_c.z / TILE_3D)))
				_cached_slag_crusts.append({
					"node": cur as MeshInstance3D,
					"parent": c_par,
					"tile_pos": c_tp,
					"base_y": cur3.position.y,
					"base_scale": cur3.scale,
				})
			elif nm == "PistonPadMesh" and cur is MeshInstance3D:
				var p_mi := cur as MeshInstance3D
				var p_mat: Material = p_mi.material_override
				if p_mat == null and p_mi.mesh != null and p_mi.mesh.get_surface_count() > 0:
					p_mat = p_mi.get_active_material(0)
				if p_mat is ShaderMaterial:
					var p_sm := p_mat as ShaderMaterial
					p_sm.set_shader_parameter("fov_tex", _fov_tex)
					p_sm.set_shader_parameter("map_size_3d", map_sz_3d)
					p_sm.set_shader_parameter("pan_reveal", maxf(0.0, _last_pan_reveal))
					if not _fov_shader_mats.has(p_sm):
						_fov_shader_mats.append(p_sm)
					if not _piston_pad_fov_mats.has(p_sm):
						_piston_pad_fov_mats.append(p_sm)
		for ch in cur.get_children():
			stk.append(ch)

	# Also bind exact tile_pos from m.obstacles for SLAG_SEALED_GATE entries (safe even if node wasn't inside tree yet!)
	if m != null and m.obstacles is Array:
		for ob_sg in m.obstacles:
			if not (ob_sg is Dictionary) or str((ob_sg as Dictionary).get("kind", "")) != "SLAG_SEALED_GATE":
				continue
			var ob_p: Vector2i = _to_vec2i_safe((ob_sg as Dictionary).get("pos", Vector2i(-99, -99)))
			var r3_v: Variant = (ob_sg as Dictionary).get("node3d", (ob_sg as Dictionary).get("root3"))
			if is_instance_valid(r3_v) and r3_v is Node:
				var cm_f := (r3_v as Node).find_child("SlagCrustMesh", true, false) as MeshInstance3D
				if cm_f != null:
					var matched_c: bool = false
					for sc_e in _cached_slag_crusts:
						if sc_e.get("node") == cm_f:
							sc_e["tile_pos"] = ob_p
							matched_c = true
							break
					if not matched_c:
						_cached_slag_crusts.append({
							"node": cm_f,
							"parent": cm_f.get_parent() as Node3D,
							"tile_pos": ob_p,
							"base_y": cm_f.position.y,
							"base_scale": cm_f.scale,
						})

	# Sync initial ExitBoltL / ExitBoltR positions from currently broken SEAL_LOCK count!
	var broken_seals: int = 0
	if m != null and m.obstacles is Array:
		for ob_s in m.obstacles:
			if ob_s is Dictionary and str((ob_s as Dictionary).get("kind", "")) == "SEAL_LOCK" and bool((ob_s as Dictionary).get("is_open", false)):
				broken_seals += 1
	var l_ret: bool = broken_seals >= 1
	var r_ret: bool = broken_seals >= 2
	var l_x: float = -1.38 if l_ret else -0.54
	var r_x: float = 1.38 if r_ret else 0.54
	_exit_bolt_l_anim = {"retracted": l_ret, "start_x": l_x, "target_x": l_x, "t": 0.45, "dur": 0.45, "active": false}
	_exit_bolt_r_anim = {"retracted": r_ret, "start_x": r_x, "target_x": r_x, "t": 0.45, "dur": 0.45, "active": false}
	if is_instance_valid(_cached_exit_bolt_l):
		_cached_exit_bolt_l.position.x = l_x
	if is_instance_valid(_cached_exit_bolt_r):
		_cached_exit_bolt_r.position.x = r_x

func _build_foundry_heat_shimmers() -> void:
	if is_instance_valid(_heat_shimmer_mmi):
		if _heat_shimmer_mmi.get_parent() != null:
			_heat_shimmer_mmi.get_parent().remove_child(_heat_shimmer_mmi)
		_heat_shimmer_mmi.queue_free()
	_heat_shimmer_mmi = null
	_heat_shimmer_entries.clear()
	if m == null or vfx_root == null or _heat_shimmer_mat == null or _current_chapter() < 5:
		return
	if _vfx_unit_quad == null:
		_vfx_unit_quad = QuadMesh.new()
		_vfx_unit_quad.size = Vector2(1.0, 1.0)
	var beds: Array = _level_data.get("casting_beds", [])
	if beds.is_empty():
		return
	var ordered: Array = []
	for cb in beds:
		if cb is Dictionary and bool((cb as Dictionary).get("is_colossus_mold", false)):
			ordered.append(cb)
	for cb in beds:
		if cb is Dictionary and not bool((cb as Dictionary).get("is_colossus_mold", false)):
			ordered.append(cb)
	var cap_hs: int = mini(4, ordered.size())
	var min_b := Vector3(1e9, 1e9, 1e9)
	var max_b := Vector3(-1e9, -1e9, -1e9)
	for hi in range(cap_hs):
		var cbd: Dictionary = ordered[hi] as Dictionary
		var cbp: Vector2i = cbd.get("pos", Vector2i(-1, -1))
		if cbp.x < 0 or cbp.y < 0:
			continue
		var is_col: bool = bool(cbd.get("is_colossus_mold", false))
		var ey: float = Builder.elev_to_y(int(m.elevation.get(cbp, 1)))
		var h_pos := Vector3((float(cbp.x) + 0.5) * TILE_3D, ey + 1.15, (float(cbp.y) + 0.5) * TILE_3D)
		min_b = min_b.min(h_pos - Vector3(2.5, 2.5, 2.5))
		max_b = max_b.max(h_pos + Vector3(2.5, 2.5, 2.5))
		_heat_shimmer_entries.append({"pos": h_pos, "cb_pos": cbp, "is_colossus": is_col})
	if _heat_shimmer_entries.is_empty():
		return
	var mm_hs := MultiMesh.new()
	mm_hs.transform_format = MultiMesh.TRANSFORM_3D
	mm_hs.mesh = _vfx_unit_quad
	mm_hs.instance_count = _heat_shimmer_entries.size()
	mm_hs.visible_instance_count = 0
	var hs_mmi := MultiMeshInstance3D.new()
	hs_mmi.name = "FoundryHeatShimmerMM3D"
	hs_mmi.multimesh = mm_hs
	hs_mmi.material_override = _heat_shimmer_mat
	hs_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hs_mmi.layers = 2
	hs_mmi.custom_aabb = AABB(min_b, (max_b - min_b).max(Vector3(1.0, 1.0, 1.0)))
	hs_mmi.visible = false
	_claim_child_name(vfx_root, "FoundryHeatShimmerMM3D")
	vfx_root.add_child(hs_mmi)
	hs_mmi.name = "FoundryHeatShimmerMM3D"
	_heat_shimmer_mmi = hs_mmi
	_heat_shimmer_last_mask = -1
	_sync_heat_shimmer_visibility()

func _sync_heat_shimmer_visibility() -> void:
	if _heat_shimmer_entries.is_empty() or not is_instance_valid(_heat_shimmer_mmi) or _heat_shimmer_mmi.multimesh == null:
		return
	var mm_hs: MultiMesh = _heat_shimmer_mmi.multimesh
	if atmosphere_preset == "PERFORMANCE":
		if _heat_shimmer_last_mask != 0 or _heat_shimmer_mmi.visible:
			mm_hs.visible_instance_count = 0
			_heat_shimmer_mmi.visible = false
			_heat_shimmer_last_mask = 0
		return
	var q_beds: Variant = m.get("quenched_casting_beds") if m != null else null
	var has_qb: bool = (q_beds is Dictionary)
	const SHIMMER_MAX_DIST_SQ := 28.0 * 28.0
	var mask: int = 0
	var n_ent: int = mini(_heat_shimmer_entries.size(), mm_hs.instance_count)
	for i in range(n_ent):
		var hs_e: Dictionary = _heat_shimmer_entries[i] as Dictionary
		var cbp: Vector2i = hs_e.get("cb_pos", Vector2i(-1, -1))
		if has_qb and (q_beds as Dictionary).has(cbp):
			continue
		var hp: Vector3 = hs_e.get("pos", Vector3.ZERO)
		var dx: float = hp.x - _cam_focus_3d.x
		var dz: float = hp.z - _cam_focus_3d.z
		if (dx * dx + dz * dz) > SHIMMER_MAX_DIST_SQ:
			continue
		mask |= (1 << i)
	if mask == _heat_shimmer_last_mask:
		return
	_heat_shimmer_last_mask = mask
	if mask == 0:
		mm_hs.visible_instance_count = 0
		_heat_shimmer_mmi.visible = false
		return
	var vis_n: int = 0
	var sc_b := Basis.from_scale(Vector3(2.4, 2.0, 1.0))
	var min_b := Vector3(1e9, 1e9, 1e9)
	var max_b := Vector3(-1e9, -1e9, -1e9)
	for i in range(n_ent):
		if (mask & (1 << i)) == 0:
			continue
		var hp2: Vector3 = (_heat_shimmer_entries[i] as Dictionary).get("pos", Vector3.ZERO)
		mm_hs.set_instance_transform(vis_n, Transform3D(sc_b, hp2))
		min_b = min_b.min(hp2 - Vector3(2.2, 2.0, 2.2))
		max_b = max_b.max(hp2 + Vector3(2.2, 2.0, 2.2))
		vis_n += 1
	mm_hs.visible_instance_count = vis_n
	_heat_shimmer_mmi.custom_aabb = AABB(min_b, (max_b - min_b).max(Vector3(1.0, 1.0, 1.0)))
	_heat_shimmer_mmi.visible = true

func _get_flume_glint_tex() -> GradientTexture2D:
	if _flume_glint_tex != null:
		return _flume_glint_tex
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.0), Color(1.0, 1.0, 1.0, 0.92), Color(1.0, 1.0, 1.0, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	_flume_glint_tex = GradientTexture2D.new()
	_flume_glint_tex.gradient = grad
	_flume_glint_tex.fill = GradientTexture2D.FILL_RADIAL
	_flume_glint_tex.fill_from = Vector2(0.5, 0.5)
	_flume_glint_tex.fill_to = Vector2(1.0, 0.5)
	_flume_glint_tex.width = 64
	_flume_glint_tex.height = 64
	return _flume_glint_tex

func _get_flume_plunge_shader() -> Shader:
	if _flume_plunge_shader != null:
		return _flume_plunge_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform vec3 ring_color : source_color = vec3(0.56, 0.74, 0.84);
uniform float speed : hint_range(0.1, 2.0) = 0.48;
uniform float max_alpha : hint_range(0.0, 0.4) = 0.18;

float ripple_ring(float rw, float ph, float breakup) {
	float rad = mix(0.14, 0.88, 1.0 - (1.0 - ph) * (1.0 - ph));
	float half_w = mix(0.145, 0.098, ph);
	float u = clamp(1.0 - abs(rw - rad) / half_w, 0.0, 1.0);
	float crest = u * u * (3.0 - 2.0 * u);
	crest *= crest;
	float env = smoothstep(0.0, 0.24, ph) * (1.0 - smoothstep(0.42, 1.0, ph));
	return crest * env * breakup;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x + 0.00001);
	float t = TIME * max(0.1, speed);

	// Multi-harmonic organic radial wobble so plunge rings read as broken ripples, not rigid circles
	float wob_scale = mix(0.032, 0.068, smoothstep(0.10, 0.85, r));
	float wob_a = (
		sin(ang * 2.0 + t * 2.15) * 0.42
		+ cos(ang * 3.0 - t * 1.65) * 0.30
		+ sin(ang * 5.0 + t * 2.85 + r * 3.2) * 0.18
		+ cos(ang * 7.0 - t * 2.10) * 0.10
	) * wob_scale;
	float wob_b = (
		cos(ang * 2.0 - t * 1.90 + 1.4) * 0.40
		+ sin(ang * 4.0 + t * 2.35 - 0.8) * 0.34
		+ cos(ang * 6.0 - t * 2.60 + r * 2.8) * 0.26
	) * (wob_scale * 0.94);

	// Seamless caustic arc breakup (integer angular harmonics -> zero seam)
	vec2 q = p * 4.6;
	float c1 = sin(q.x * 1.35 + cos(q.y * 1.55 - t * 2.4)) * cos(q.y * 1.25 - sin(q.x * 1.45 + t * 2.0));
	float c2 = sin((q.x + q.y) * 1.15 - t * 2.9 + ang * 2.0);
	float caustic = smoothstep(-0.35, 0.78, c1 * 0.62 + c2 * 0.38);
	float arc0 = mix(0.30, 1.0, smoothstep(-0.45, 0.65, sin(ang * 3.0 + t * 1.5) * 0.55 + cos(ang * 5.0 - t * 2.2) * 0.45));
	float arc1 = mix(0.26, 1.0, smoothstep(-0.45, 0.65, cos(ang * 3.0 - t * 1.7 + 1.9) * 0.55 + sin(ang * 6.0 + t * 1.9) * 0.45));
	float brk0 = mix(arc0, arc0 * (0.42 + 0.58 * caustic), 0.72);
	float brk1 = mix(arc1, arc1 * (0.42 + 0.58 * caustic), 0.72);

	float ph0 = fract(t);
	float ph1 = fract(t + 0.5);
	float sum_ring = ripple_ring(max(0.0, r + wob_a), ph0, brk0) + ripple_ring(max(0.0, r + wob_b), ph1, brk1) * 0.82;

	float edge_fade = 1.0 - smoothstep(0.56, 0.96, r);
	float inner_churn = (1.0 - smoothstep(0.04, 0.44, r + wob_a * 0.6)) * mix(0.14, 0.32, caustic);
	float a = clamp((sum_ring * 0.62 + inner_churn) * edge_fade * max_alpha, 0.0, max_alpha);

	vec3 deep_tint = ring_color * vec3(0.56, 0.70, 0.80);
	vec3 crest_tint = min(ring_color * vec3(0.90, 0.95, 1.0), vec3(0.68, 0.82, 0.88));
	ALBEDO = mix(deep_tint, crest_tint, clamp(sum_ring * 0.72 + caustic * 0.28, 0.0, 1.0));
	ALPHA = a * smoothstep(0.0, 0.015, a);
}
"""
	_flume_plunge_shader = sh
	return sh

func _build_foundry_flume_atmosphere() -> void:
	if is_instance_valid(_flume_plunge_mmi):
		if _flume_plunge_mmi.get_parent() != null:
			_flume_plunge_mmi.get_parent().remove_child(_flume_plunge_mmi)
		_flume_plunge_mmi.queue_free()
	_flume_plunge_mmi = null
	_flume_plunge_mat = null
	_flume_plunge_last_mask = -1
	_flume_plunge_rings.clear()
	if _flume_cliff_mist_mat != null:
		_flume_cliff_mist_mat.set_shader_parameter("smoke_vol_tex", null)
	_flume_cliff_mist_mat = null
	if is_instance_valid(_flume_cliff_mist_mmi):
		if _flume_cliff_mist_mmi.get_parent() != null:
			_flume_cliff_mist_mmi.get_parent().remove_child(_flume_cliff_mist_mmi)
		_flume_cliff_mist_mmi.queue_free()
	_flume_cliff_mist_mmi = null
	_flume_cliff_mists.clear()
	for gb_o in _flume_glint_beacons:
		var gbm_o: Variant = gb_o.get("mat")
		if gbm_o is StandardMaterial3D:
			(gbm_o as StandardMaterial3D).albedo_texture = null
		var gn_o: Variant = gb_o.get("node")
		if is_instance_valid(gn_o) and gn_o is Node:
			var gn_n := gn_o as Node
			if gn_n.get_parent() != null:
				gn_n.get_parent().remove_child(gn_n)
			gn_n.queue_free()
	_flume_glint_beacons.clear()
	if m == null or vfx_root == null or _current_chapter() < 5:
		return
	var flumes_v: Variant = m.get("waterfall_flumes")
	if not (flumes_v is Array) or (flumes_v as Array).is_empty():
		return
	if _vfx_unit_quad == null:
		_vfx_unit_quad = QuadMesh.new()
		_vfx_unit_quad.size = Vector2(1.0, 1.0)
	var seen_plunge: Dictionary = {}
	var fl_idx: int = 0
	var p_min := Vector3(1e9, 1e9, 1e9)
	var p_max := Vector3(-1e9, -1e9, -1e9)
	for fl_raw in (flumes_v as Array):
		if not (fl_raw is Dictionary):
			continue
		var fl: Dictionary = fl_raw as Dictionary
		var wps: Array = fl.get("waypoints", []) if (fl.get("waypoints") is Array) else []
		var land_tp: Vector2i = _to_vec2i_safe(fl.get("landing_tile", wps[wps.size() - 1] if not wps.is_empty() else null))
		var top_next: Vector2i = (_to_vec2i_safe(wps[0]) + Vector2i(0, 1)) if not wps.is_empty() else Vector2i(-1, -1)
		if top_next.x >= 0 and m.chasms.has(top_next) and wps.size() >= 2:
			top_next = _to_vec2i_safe(wps[1])
		for pt_cand in [land_tp, top_next]:
			if pt_cand.x < 0 or pt_cand.y < 0 or m.chasms.has(pt_cand) or seen_plunge.has(pt_cand):
				continue
			seen_plunge[pt_cand] = true
			if _flume_plunge_rings.size() < 2:
				var py_r: float = Builder.elev_to_y(int(m.elevation.get(pt_cand, 0))) + 0.06
				var p_pos := Vector3((float(pt_cand.x) + 0.5) * TILE_3D, py_r, (float(pt_cand.y) + 0.5) * TILE_3D)
				var p_bas := Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(3.05, 3.05, 1.0))
				p_min = p_min.min(p_pos - Vector3(2.2, 0.5, 2.2))
				p_max = p_max.max(p_pos + Vector3(2.2, 0.5, 2.2))
				_flume_plunge_rings.append({"xf": Transform3D(p_bas, p_pos), "tile_pos": pt_cand})

		# Second layered drifting cool mist puff at the cliff waterfall base near side_entry_tiles (softened density * 0.72!)
		var side_ets: Array = fl.get("side_entry_tiles", []) if (fl.get("side_entry_tiles") is Array) else []
		if not side_ets.is_empty() and _flume_cliff_mists.size() < 2:
			var se_tp: Vector2i = _to_vec2i_safe(side_ets[side_ets.size() - 1])
			var mist_mat_src: Material = _mats.get("waterfall_mist_cool", _mats.get("waterfall_mist")) as Material
			var mist_mat_c: Material = mist_mat_src
			if mist_mat_src is ShaderMaterial:
				if _flume_cliff_mist_mat == null:
					var dup_m := (mist_mat_src as ShaderMaterial).duplicate() as ShaderMaterial
					var base_den: float = float((mist_mat_src as ShaderMaterial).get_shader_parameter("density"))
					if base_den <= 0.001:
						base_den = 0.30
					dup_m.set_shader_parameter("density", base_den * 0.72)
					dup_m.set_shader_parameter("soft_depth", maxf(float((mist_mat_src as ShaderMaterial).get_shader_parameter("soft_depth")), 0.88))
					dup_m.set_shader_parameter("glow_boost", 0.03)
					_flume_cliff_mist_mat = dup_m
				mist_mat_c = _flume_cliff_mist_mat
			if se_tp.x >= 0 and mist_mat_c != null:
				if _flume_cliff_mist_mat == null and mist_mat_c is ShaderMaterial:
					_flume_cliff_mist_mat = mist_mat_c as ShaderMaterial
				var se_y: float = Builder.elev_to_y(int(m.elevation.get(se_tp, 1)))
				var m_base := Vector3((float(se_tp.x) + 0.5) * TILE_3D - 0.35, se_y + 1.05, (float(se_tp.y) + 0.5) * TILE_3D + 0.25)
				if _flume_cliff_mist_mmi == null and _vfx_unit_quad != null:
					var mm_cm := MultiMesh.new()
					mm_cm.transform_format = MultiMesh.TRANSFORM_3D
					mm_cm.mesh = _vfx_unit_quad
					mm_cm.instance_count = 2
					var hide_xf := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0.0, -999.0, 0.0))
					mm_cm.set_instance_transform(0, hide_xf)
					mm_cm.set_instance_transform(1, hide_xf)
					_flume_cliff_mist_mmi = MultiMeshInstance3D.new()
					_flume_cliff_mist_mmi.name = "FoundryGrottoMistMM3D"
					_flume_cliff_mist_mmi.multimesh = mm_cm
					_flume_cliff_mist_mmi.material_override = mist_mat_c
					_flume_cliff_mist_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					_flume_cliff_mist_mmi.layers = 2
					_flume_cliff_mist_mmi.visibility_range_end = 0.0
					_flume_cliff_mist_mmi.extra_cull_margin = 8.0
					_claim_child_name(vfx_root, "FoundryGrottoMistMM3D")
					vfx_root.add_child(_flume_cliff_mist_mmi)
					_flume_cliff_mist_mmi.name = "FoundryGrottoMistMM3D"
				_flume_cliff_mists.append({"base_pos": m_base, "phase": float(fl_idx) * 1.4, "tile_pos": se_tp})

		# Crisp vertical warm-gold [E] glint beacon ribbon (flares brightly ONLY while riding inside secret_window_u; 1-instance MultiMesh -> 0 extra MIs!)
		var sec_land: Vector2i = _to_vec2i_safe(fl.get("secret_landing_tile", null))
		var sw_arr: Array = fl.get("secret_window_u", []) if (fl.get("secret_window_u") is Array) else []
		if sec_land.x >= 0 and sw_arr.size() >= 2 and _flume_glint_beacons.size() < 2:
			var sec_wps: Array = fl.get("secret_waypoints", []) if (fl.get("secret_waypoints") is Array) else []
			var b_tp: Vector2i = _to_vec2i_safe(sec_wps[0], sec_land) if not sec_wps.is_empty() else (_to_vec2i_safe(side_ets[side_ets.size() - 1], sec_land) if not side_ets.is_empty() else sec_land)
			var b_elev: int = int(m.elevation.get(sec_land if m.chasms.has(b_tp) else b_tp, 1))
			var b_mat := StandardMaterial3D.new()
			b_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			b_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			b_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			b_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			b_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
			b_mat.billboard_keep_scale = true
			b_mat.vertex_color_use_as_albedo = false
			b_mat.render_priority = 6
			b_mat.albedo_texture = _get_flume_glint_tex()
			b_mat.albedo_color = Color(1.38, 1.08, 0.36, 0.0)
			var b_pos := Vector3((float(b_tp.x) + 0.5) * TILE_3D, Builder.elev_to_y(b_elev) + 2.15, (float(b_tp.y) + 0.5) * TILE_3D)
			var mm_b := MultiMesh.new()
			mm_b.transform_format = MultiMesh.TRANSFORM_3D
			mm_b.mesh = _vfx_unit_quad
			mm_b.instance_count = 1
			mm_b.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3(0.58, 4.3, 1.0)), Vector3.ZERO))
			var b_mmi := MultiMeshInstance3D.new()
			b_mmi.name = "FoundryFlumeGlintBeaconMM3D_%d" % _flume_glint_beacons.size()
			b_mmi.multimesh = mm_b
			b_mmi.material_override = b_mat
			b_mmi.position = b_pos
			b_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			b_mmi.layers = 2
			b_mmi.custom_aabb = AABB(Vector3(-1.5, -3.0, -1.5), Vector3(3.0, 6.0, 3.0))
			b_mmi.visible = false
			var beacon_name: String = "FoundryFlumeGlintBeaconMM3D_%d" % _flume_glint_beacons.size()
			_claim_child_name(vfx_root, beacon_name)
			vfx_root.add_child(b_mmi)
			b_mmi.name = beacon_name
			_flume_glint_beacons.append({
				"node": b_mmi,
				"mat": b_mat,
				"base_pos": b_pos,
				"flume_id": str(fl.get("id", "")),
				"win_lo": float(sw_arr[0]),
				"win_hi": float(sw_arr[1]),
			})
		fl_idx += 1
	if not _flume_plunge_rings.is_empty():
		var r_mat := ShaderMaterial.new()
		r_mat.shader = _get_flume_plunge_shader()
		r_mat.render_priority = 4
		r_mat.set_shader_parameter("ring_color", Vector3(0.56, 0.74, 0.84))
		r_mat.set_shader_parameter("speed", 0.48)
		r_mat.set_shader_parameter("max_alpha", 0.18)
		_flume_plunge_mat = r_mat
		var mm_p := MultiMesh.new()
		mm_p.transform_format = MultiMesh.TRANSFORM_3D
		mm_p.mesh = _vfx_unit_quad
		mm_p.instance_count = _flume_plunge_rings.size()
		mm_p.visible_instance_count = 0
		var p_mmi := MultiMeshInstance3D.new()
		p_mmi.name = "FoundryPlungeRingsMM3D"
		p_mmi.multimesh = mm_p
		p_mmi.material_override = r_mat
		p_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p_mmi.layers = 2
		p_mmi.custom_aabb = AABB(p_min, (p_max - p_min).max(Vector3(1.0, 1.0, 1.0)))
		p_mmi.visible = false
		_claim_child_name(vfx_root, "FoundryPlungeRingsMM3D")
		vfx_root.add_child(p_mmi)
		p_mmi.name = "FoundryPlungeRingsMM3D"
		_flume_plunge_mmi = p_mmi

func _rebuild_grotto_mote_anchors() -> void:
	_grotto_mote_anchors.clear()
	if m == null or _current_chapter() < 5:
		return
	var flumes_v: Variant = m.get("waterfall_flumes")
	if flumes_v is Array:
		for fl_raw in (flumes_v as Array):
			if not (fl_raw is Dictionary):
				continue
			var fl: Dictionary = fl_raw as Dictionary
			var sec_land: Vector2i = _to_vec2i_safe(fl.get("secret_landing_tile", null))
			if sec_land.x >= 0:
				_grotto_mote_anchors.append(Builder.grid_to_3d_center(sec_land, int(m.elevation.get(sec_land, 1))))
			var wps: Array = fl.get("waypoints", []) if (fl.get("waypoints") is Array) else []
			if not wps.is_empty():
				var wp0: Vector2i = _to_vec2i_safe(wps[0])
				if wp0.x >= 0:
					_grotto_mote_anchors.append(Builder.grid_to_3d_center(wp0, int(m.elevation.get(wp0, 4))))
			var land_t: Vector2i = _to_vec2i_safe(fl.get("landing_tile", null))
			if land_t.x >= 0:
				_grotto_mote_anchors.append(Builder.grid_to_3d_center(land_t, int(m.elevation.get(land_t, 0))))
	for gr_i in _level_data.get("godray_nodes", []):
		if gr_i is Dictionary:
			var gp: Vector2i = _to_vec2i_safe((gr_i as Dictionary).get("pos", null))
			if gp.x >= 0 and gp.x <= 18 and gp.y <= 18:
				_grotto_mote_anchors.append(Builder.grid_to_3d_center(gp, int(m.elevation.get(gp, 2))))
				if _grotto_mote_anchors.size() >= 6:
					break
	if is_instance_valid(_grotto_mote_mmi) and not _grotto_mote_anchors.is_empty():
		var gm_min := Vector3(1e9, 1e9, 1e9)
		var gm_max := Vector3(-1e9, -1e9, -1e9)
		for ga in _grotto_mote_anchors:
			gm_min = gm_min.min(ga - Vector3(4.5, 1.0, 4.5))
			gm_max = gm_max.max(ga + Vector3(4.5, 5.0, 4.5))
		_grotto_mote_mmi.custom_aabb = AABB(gm_min, (gm_max - gm_min).max(Vector3(2.0, 2.0, 2.0)))

func _step_foundry_flume_atmosphere_3d(_delta: float) -> void:
	if is_instance_valid(_flume_plunge_mmi) and _flume_plunge_mmi.multimesh != null:
		var mm_p: MultiMesh = _flume_plunge_mmi.multimesh
		var p_mask: int = 0
		var n_pr: int = mini(_flume_plunge_rings.size(), mm_p.instance_count)
		for pi in range(n_pr):
			var p_tp: Vector2i = (_flume_plunge_rings[pi] as Dictionary).get("tile_pos", Vector2i(-1, -1))
			if m == null or m.intro_pan_active or m.is_tile_known(p_tp):
				p_mask |= (1 << pi)
		if p_mask != _flume_plunge_last_mask:
			_flume_plunge_last_mask = p_mask
			var pv_n: int = 0
			for pi in range(n_pr):
				if (p_mask & (1 << pi)) != 0:
					mm_p.set_instance_transform(pv_n, (_flume_plunge_rings[pi] as Dictionary).get("xf", Transform3D.IDENTITY))
					pv_n += 1
			mm_p.visible_instance_count = pv_n
			_flume_plunge_mmi.visible = (pv_n > 0)
	if is_instance_valid(_flume_cliff_mist_mmi) and _flume_cliff_mist_mmi.multimesh != null:
		var mm_gm: MultiMesh = _flume_cliff_mist_mmi.multimesh
		var any_gm_vis: bool = false
		var hide_gm := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0.0, -999.0, 0.0))
		var gm_basis := Basis.IDENTITY.scaled(Vector3(3.35, 2.05, 1.0))
		for cm_i in range(mm_gm.instance_count):
			if cm_i < _flume_cliff_mists.size():
				var cm_e: Dictionary = _flume_cliff_mists[cm_i]
				var m_tp: Vector2i = cm_e.get("tile_pos", Vector2i(-1, -1))
				var vis_m: bool = (m == null or m.intro_pan_active or m_tp.x < 0 or m.is_tile_known(m_tp))
				if vis_m:
					var bp: Vector3 = cm_e.get("base_pos", Vector3.ZERO)
					var ph: float = float(cm_e.get("phase", 0.0))
					var anim_p: Vector3 = bp + Vector3(sin(_time * 0.65 + ph) * 0.28, cos(_time * 0.48 + ph) * 0.14, 0.0)
					mm_gm.set_instance_transform(cm_i, Transform3D(gm_basis, anim_p))
					any_gm_vis = true
				else:
					mm_gm.set_instance_transform(cm_i, hide_gm)
			else:
				mm_gm.set_instance_transform(cm_i, hide_gm)
		_flume_cliff_mist_mmi.visible = any_gm_vis
	if not _flume_glint_beacons.is_empty():
		var rt = m.realtime if m != null else null
		var riding: bool = (rt != null and bool(rt.get("flume_ride_active")) and not bool(rt.get("flume_diverted_secret")))
		var catch_win: bool = (riding and bool(rt.get("flume_catch_window_active")))
		var ride_u: float = 0.0
		var ride_id: String = ""
		if riding:
			ride_u = clampf(float(rt.get("flume_ride_t")) / maxf(0.1, float(rt.get("flume_ride_dur"))), 0.0, 1.0)
			var rdata: Variant = rt.get("flume_ride_data")
			if rdata is Dictionary:
				ride_id = str((rdata as Dictionary).get("id", ""))
		for gb_e in _flume_glint_beacons:
			var gn: Variant = gb_e.get("node")
			var gm: Variant = gb_e.get("mat")
			if not (is_instance_valid(gn) and gn is MultiMeshInstance3D and gm is StandardMaterial3D):
				continue
			var fid: String = str(gb_e.get("flume_id", ""))
			var id_ok: bool = (fid == "" or ride_id == "" or fid == ride_id)
			var in_win: bool = riding and id_ok and (catch_win or (ride_u >= float(gb_e.get("win_lo", 0.34)) and ride_u <= float(gb_e.get("win_hi", 0.64))))
			var gn3 := gn as MultiMeshInstance3D
			gn3.visible = in_win
			if in_win:
				var pulse_g: float = 0.72 + 0.24 * sin(_time * 18.0)
				(gm as StandardMaterial3D).albedo_color = Color(1.38, 1.08, 0.36, pulse_g)
				if gn3.multimesh != null and gn3.multimesh.instance_count > 0:
					gn3.multimesh.set_instance_transform(0, Transform3D(Basis.from_scale(Vector3(0.58 * (0.90 + 0.22 * sin(_time * 22.0)), 4.3, 1.0)), Vector3.ZERO))

func _step_foundry_living_loops_3d(delta: float) -> void:
	_step_cathedral_of_iron(delta)
	_step_campaign4_awakening(delta)
	var abyss_fw_mult: float = 2.5 if _wow_victory_active else 1.0
	for fw_e in _cached_abyss_flywheels:
		var fn: Variant = fw_e.get("node")
		if is_instance_valid(fn) and fn is Node3D:
			(fn as Node3D).rotation.z += float(fw_e.get("speed", 0.09)) * abyss_fw_mult * delta
	for si in range(_cached_shrine_crystals.size()):
		var sc_n: Variant = _cached_shrine_crystals[si]
		if is_instance_valid(sc_n) and sc_n is Node3D:
			var sn3 := sc_n as Node3D
			if not bool(sn3.get_meta("used", false)):
				sn3.position.y = 1.25 + 0.07 * sin(_time * 2.1 + float(si))
				sn3.rotation.y += 0.85 * delta
	for vw_e in _cached_valve_wheels:
		if not bool(vw_e.get("active", false)):
			continue
		var vn: Variant = vw_e.get("node")
		if not (is_instance_valid(vn) and vn is Node3D):
			vw_e["active"] = false
			continue
		var vt: float = float(vw_e.get("t", 0.0)) + delta
		var vdur: float = maxf(0.05, float(vw_e.get("dur", 0.55)))
		var vu: float = clampf(vt / vdur, 0.0, 1.0)
		var vease: float = 1.0 - pow(1.0 - vu, 3.0)
		var ang_now: float = lerpf(float(vw_e.get("start_angle", 0.0)), float(vw_e.get("target_angle", 0.0)), vease)
		vw_e["t"] = vt
		vw_e["cur_angle"] = ang_now
		var b_bas: Basis = vw_e.get("base_basis", Basis.IDENTITY)
		var ax_s: Vector3 = vw_e.get("spin_axis", Vector3.UP)
		(vn as Node3D).basis = b_bas * Basis(ax_s, ang_now)
		if vu >= 1.0:
			vw_e["active"] = false
	for b_pair in [[_cached_exit_bolt_l, _exit_bolt_l_anim], [_cached_exit_bolt_r, _exit_bolt_r_anim]]:
		var bn: Variant = b_pair[0]
		var ba: Dictionary = b_pair[1] as Dictionary
		if bool(ba.get("active", false)) and is_instance_valid(bn) and bn is Node3D:
			var bt: float = float(ba.get("t", 0.0)) + delta
			var bdur: float = maxf(0.05, float(ba.get("dur", 0.45)))
			var bu: float = clampf(bt / bdur, 0.0, 1.0)
			var bease: float = 1.0 - pow(1.0 - bu, 3.0)
			(bn as Node3D).position.x = lerpf(float(ba.get("start_x", 0.0)), float(ba.get("target_x", 0.0)), bease)
			ba["t"] = bt
			if bu >= 1.0:
				ba["active"] = false
	for mi in range(_active_slag_melts.size() - 1, -1, -1):
		var sm_e: Dictionary = _active_slag_melts[mi]
		var mn: Variant = sm_e.get("node")
		if not (is_instance_valid(mn) and mn is Node3D):
			_active_slag_melts.remove_at(mi)
			continue
		var mn3 := mn as Node3D
		var mpar: Variant = sm_e.get("parent")
		var mt: float = float(sm_e.get("t", 0.0)) + delta
		var mdur: float = maxf(0.1, float(sm_e.get("dur", 1.2)))
		var mu: float = clampf(mt / mdur, 0.0, 1.0)
		var mease: float = mu * mu * (2.0 - mu)
		sm_e["t"] = mt
		mn3.visible = true
		if is_instance_valid(mpar) and mpar is Node3D:
			(mpar as Node3D).visible = true
		var by_m: float = float(sm_e.get("base_y", 0.0))
		var bsc_m: Vector3 = sm_e.get("base_scale", Vector3.ONE)
		mn3.position.y = by_m - 2.4 * mease
		mn3.scale = Vector3(bsc_m.x * lerpf(1.0, 1.06, mease), bsc_m.y * lerpf(1.0, 0.38, mease), bsc_m.z * lerpf(1.0, 1.08, mease))
		var mmat: Variant = sm_e.get("mat")
		if mmat is ShaderMaterial:
			(mmat as ShaderMaterial).set_shader_parameter("cool_blend", 0.0)
			(mmat as ShaderMaterial).set_shader_parameter("bellows_pulse", lerpf(1.5, 1.15, mu))
		var fx_a: float = float(sm_e.get("fx_accum", 0.0)) + delta
		if fx_a >= 0.16 and mu < 0.92 and delta > 0.0:
			fx_a = 0.0
			var g_tp: Vector2i = sm_e.get("tile_pos", Vector2i(-1, -1))
			var g_y: float = Builder.elev_to_y(int(m.elevation.get(g_tp, 1))) if m != null else 0.0
			var g_w3: Vector3 = mn3.global_position if mn3.is_inside_tree() else Vector3((float(g_tp.x) + 0.5) * TILE_3D, g_y + 1.2, (float(g_tp.y) + 0.5) * TILE_3D)
			if active:
				_spawn_callout_sparks_3d(g_w3 + Vector3(0.0, 1.1 * (1.0 - mease), 0.0), g_y, 3, Color(1.0, 0.56, 0.14), Color(1.0, 0.80, 0.32), true, Vector2.RIGHT, PI, 0.8, 2.2, 0.4, 1.6, 0.32, 0.58, 1.15, 0.9, 1.35, 1.35)
				_spawn_foundry_steam_puff_3d(g_w3 + Vector3(randf_range(-0.4, 0.4), 0.8, randf_range(-0.3, 0.3)), Vector3(randf_range(-0.3, 0.3), 1.1, randf_range(-0.2, 0.2)), Color(0.84, 0.88, 0.92, 0.30), Vector3(0.75, 0.75, 1.0), Vector3(1.85, 1.65, 1.0), 0.72)
		sm_e["fx_accum"] = fx_a
		if mu >= 1.0:
			mn3.visible = false
			mn3.set_meta("melting", false)
			if is_instance_valid(mpar) and mpar is Node3D:
				(mpar as Node3D).visible = false
				(mpar as Node3D).set_meta("melting", false)
			var done_tp: Vector2i = sm_e.get("tile_pos", Vector2i(-1, -1))
			if done_tp.x >= 0:
				stamp_history_scorch(Vector2((float(done_tp.x) + 0.5) * TILE_SIZE, (float(done_tp.y) + 0.5) * TILE_SIZE), 0.75, 0.55, 0.85)
			_active_slag_melts.remove_at(mi)

func _step_slag_channel_wave_3d(sm_sc: ShaderMaterial, delta: float) -> void:
	if not _slag_wave_running or _slag_wave_pts.is_empty():
		return
	_slag_wave_t += maxf(0.0, delta)
	var u: float = clampf(_slag_wave_t / maxf(0.10, _slag_wave_dur), 0.0, 1.0)
	var n_pts: int = _slag_wave_pts.size()
	var head_xz: Vector2 = _slag_wave_pts[0]
	var dir_xz: Vector2 = Vector2.ZERO
	if n_pts >= 2:
		var f: float = u * float(n_pts - 1)
		var i0: int = clampi(int(floor(f)), 0, n_pts - 2)
		var frac: float = clampf(f - float(i0), 0.0, 1.0)
		var a: Vector2 = _slag_wave_pts[i0]
		var b: Vector2 = _slag_wave_pts[i0 + 1]
		head_xz = a.lerp(b, frac)
		var seg: Vector2 = b - a
		if seg.length_squared() > 0.0001:
			dir_xz = seg.normalized()
	var tail_fade: float = clampf((1.0 - u) / 0.12, 0.0, 1.0) if u > 0.88 else 1.0
	sm_sc.set_shader_parameter("slag_wave_active", tail_fade)
	sm_sc.set_shader_parameter("slag_wave_head_xz", head_xz)
	sm_sc.set_shader_parameter("slag_wave_dir_xz", dir_xz)
	sm_sc.set_shader_parameter("slag_wave_radius", 2.8)
	if u >= 1.0:
		_reset_slag_channel_wave_state()

func kick_ladle_pendulum_3d(world_2d_pos: Vector2, impulse: float = 1.0) -> void:
	if not world_2d_pos.is_finite() or _chandelier_3d.is_empty():
		return
	var blast_xz := Vector2(world_2d_pos.x * SCALE_2D_TO_3D, world_2d_pos.y * SCALE_2D_TO_3D)
	const KICK_RAD := 26.0
	for ch_d in _chandelier_3d:
		var ci: int = int(ch_d.get("idx", -1))
		if m != null and ci >= 0 and ci < m.chandeliers.size() and bool((m.chandeliers[ci] as Dictionary).get("dropped", false)):
			continue
		if not bool(ch_d.get("is_foundry", false)):
			continue
		var bp: Vector3 = ch_d.get("base_pivot_pos", Vector3.ZERO)
		var delta_xz := Vector2(bp.x - blast_xz.x, bp.z - blast_xz.y)
		var dist: float = delta_xz.length()
		if dist > KICK_RAD:
			continue
		var falloff: float = clampf(1.0 - dist / KICK_RAD, 0.18, 1.0)
		var dir: Vector2 = delta_xz / dist if dist > 0.05 else Vector2(1.0, 0.35).normalized()
		var pv: Vector2 = ch_d.get("pend_vel", Vector2.ZERO)
		pv += Vector2(-dir.x, dir.y) * impulse * falloff * 1.35
		ch_d["pend_vel"] = pv.limit_length(2.4)

func spin_valve_wheel_3d(tile_pos: Vector2i) -> void:
	var best_idx: int = -1
	var best_d: int = 999
	for i in range(_cached_valve_wheels.size()):
		var vw: Dictionary = _cached_valve_wheels[i]
		var vn: Variant = vw.get("node")
		if not (is_instance_valid(vn) and vn is Node3D):
			continue
		var tp: Vector2i = vw.get("tile_pos", Vector2i(-99, -99))
		var cd: int = maxi(absi(tp.x - tile_pos.x), absi(tp.y - tile_pos.y))
		if cd <= 1 and cd < best_d:
			best_d = cd
			best_idx = i
	var emit_pos := Vector3((float(tile_pos.x) + 0.5) * TILE_3D, (Builder.elev_to_y(int(m.elevation.get(tile_pos, 1))) if m != null else 0.0) + 1.05, (float(tile_pos.y) + 0.5) * TILE_3D)
	if best_idx >= 0:
		var vw_hit: Dictionary = _cached_valve_wheels[best_idx]
		var cur_a: float = float(vw_hit.get("cur_angle", 0.0))
		vw_hit["start_angle"] = cur_a
		vw_hit["target_angle"] = cur_a + 1.5 * PI
		vw_hit["t"] = 0.0
		vw_hit["dur"] = 0.55
		vw_hit["active"] = true
		var vn_hit := vw_hit["node"] as Node3D
		if vn_hit.is_inside_tree():
			emit_pos = vn_hit.global_position
	for side_s in [-1.0, 1.0]:
		_spawn_foundry_steam_puff_3d(
			emit_pos + Vector3(side_s * 0.22, 0.08, 0.14),
			Vector3(side_s * 0.78, 0.62, 0.35),
			Color(0.82, 0.90, 0.96, 0.34),
			Vector3(0.38, 0.38, 1.0),
			Vector3(1.12, 1.02, 1.0),
			0.55
		)

func on_seal_broken_3d(broken_count: int) -> void:
	var targets := [
		[1, _cached_exit_bolt_l, _exit_bolt_l_anim, -1.38],
		[2, _cached_exit_bolt_r, _exit_bolt_r_anim, 1.38],
	]
	for spec in targets:
		var req_n: int = int(spec[0])
		var bn_v: Variant = spec[1]
		var ba: Dictionary = spec[2] as Dictionary
		var tgt_x: float = float(spec[3])
		if broken_count >= req_n and not bool(ba.get("retracted", false)) and is_instance_valid(bn_v) and bn_v is Node3D:
			var bn3 := bn_v as Node3D
			ba["retracted"] = true
			ba["start_x"] = bn3.position.x
			ba["target_x"] = tgt_x
			ba["t"] = 0.0
			ba["dur"] = 0.45
			ba["active"] = true
			if active:
				var sp_p: Vector3 = bn3.global_position if bn3.is_inside_tree() else (bn3.position + Vector3(0.0, 1.5, 0.0))
				_spawn_callout_sparks_3d(sp_p, sp_p.y - 1.4, 8, Color(1.0, 0.76, 0.28), Color(1.0, 0.92, 0.58), true, Vector2.RIGHT, PI, 1.8, 4.2, 1.4, 3.6, 0.28, 0.52, 1.0, 0.95, 1.25, 1.38)

func trigger_slag_gate_melt_3d(tile_pos: Vector2i) -> void:
	var best_e: Dictionary = {}
	var best_d: int = 999
	for sc_e in _cached_slag_crusts:
		var cn: Variant = sc_e.get("node")
		if not (is_instance_valid(cn) and cn is MeshInstance3D):
			continue
		var tp: Vector2i = sc_e.get("tile_pos", Vector2i(-99, -99))
		var cd: int = maxi(absi(tp.x - tile_pos.x), absi(tp.y - tile_pos.y))
		if cd <= 2 and cd < best_d:
			best_d = cd
			best_e = sc_e
	if best_e.is_empty():
		return
	var crust_mi := best_e["node"] as MeshInstance3D
	for existing in _active_slag_melts:
		if existing.get("node") == crust_mi:
			return
	var c_par: Variant = best_e.get("parent")
	crust_mi.set_meta("melting", true)
	crust_mi.visible = true
	if is_instance_valid(c_par) and c_par is Node3D:
		(c_par as Node3D).set_meta("melting", true)
		(c_par as Node3D).visible = true
	var molten_si: int = -1
	var molten_dup: Material = null
	if crust_mi.mesh != null:
		var sc: int = crust_mi.mesh.get_surface_count()
		for si in range(sc):
			var sname: String = crust_mi.mesh.surface_get_name(si).to_lower()
			var am: Material = crust_mi.get_active_material(si)
			if sname.contains("molten") or (am is ShaderMaterial and (am as ShaderMaterial).shader != null and (am as ShaderMaterial).shader.resource_path.contains("molten")):
				molten_si = si
				if am != null:
					molten_dup = am.duplicate() as Material
				break
		if molten_si < 0 and sc >= 2:
			molten_si = 1
			var am1: Material = crust_mi.get_active_material(1)
			if am1 != null:
				molten_dup = am1.duplicate() as Material
	if molten_dup is ShaderMaterial:
		var ms := molten_dup as ShaderMaterial
		ms.set_shader_parameter("cool_blend", 0.0)
		ms.set_shader_parameter("bellows_pulse", 1.5)
	elif molten_dup is StandardMaterial3D:
		var mstd := molten_dup as StandardMaterial3D
		mstd.vertex_color_use_as_albedo = false
		mstd.emission_enabled = true
		mstd.emission_energy_multiplier = 2.8
	if molten_si >= 0 and molten_dup != null:
		crust_mi.set_surface_override_material(molten_si, molten_dup)
	_active_slag_melts.append({
		"node": crust_mi,
		"parent": c_par,
		"mat": molten_dup,
		"molten_si": molten_si,
		"base_y": float(best_e.get("base_y", crust_mi.position.y)),
		"base_scale": best_e.get("base_scale", crust_mi.scale),
		"tile_pos": best_e.get("tile_pos", tile_pos),
		"t": 0.0,
		"dur": 1.2,
		"fx_accum": 0.0,
	})

func trigger_slag_channel_wave_3d(tiles: Array, duration: float = 1.5) -> void:
	_slag_wave_pts.clear()
	for tv in tiles:
		var tp: Vector2i = _to_vec2i_safe(tv, Vector2i(-99, -99))
		if tp.x >= -50:
			_slag_wave_pts.append(Vector2((float(tp.x) + 0.5) * TILE_3D, (float(tp.y) + 0.5) * TILE_3D))
	if _slag_wave_pts.is_empty():
		_reset_slag_channel_wave_state()
		return
	_slag_wave_t = 0.0
	_slag_wave_dur = maxf(0.15, duration)
	_slag_wave_running = true
	var m_sc: Variant = _mats.get("_cached_slag_channel_molten")
	if m_sc is ShaderMaterial:
		var sm_sc := m_sc as ShaderMaterial
		var dir0 := Vector2.ZERO
		if _slag_wave_pts.size() >= 2:
			var seg0: Vector2 = _slag_wave_pts[1] - _slag_wave_pts[0]
			if seg0.length_squared() > 0.0001:
				dir0 = seg0.normalized()
		sm_sc.set_shader_parameter("slag_wave_active", 1.0)
		sm_sc.set_shader_parameter("slag_wave_head_xz", _slag_wave_pts[0])
		sm_sc.set_shader_parameter("slag_wave_dir_xz", dir0)
		sm_sc.set_shader_parameter("slag_wave_radius", 2.8)

func spawn_piston_slam_fx_3d(tile_pos: Vector2i, is_windup_puff: bool = false) -> void:
	if m == null or vfx_root == null:
		return
	var ey: float = Builder.elev_to_y(int(m.elevation.get(tile_pos, 1)))
	var c3 := Vector3((float(tile_pos.x) + 0.5) * TILE_3D, ey, (float(tile_pos.y) + 0.5) * TILE_3D)
	if is_windup_puff:
		for sx in [-1.0, 1.0]:
			_spawn_foundry_steam_puff_3d(
				c3 + Vector3(sx * 0.48, 0.35, 0.12),
				Vector3(sx * 1.35, 0.32, 0.15),
				Color(0.88, 0.90, 0.92, 0.34),
				Vector3(0.42, 0.42, 1.0),
				Vector3(1.18, 1.02, 1.0),
				0.48
			)
	else:
		if active:
			_spawn_callout_sparks_3d(c3 + Vector3(0.0, 0.18, 0.0), ey, 7, Color(1.0, 0.62, 0.18), Color(1.0, 0.82, 0.38), true, Vector2.RIGHT, PI, 2.4, 5.2, 1.8, 4.0, 0.28, 0.46, 1.05, 0.95, 1.25, 1.38)
		_spawn_foundry_ripple_ring_3d(c3 + Vector3(0.0, 0.055, 0.0), 2.8, 4.2, 0.42, Vector3(0.68, 0.60, 0.52), 0.48, true, 0.26)
		_trigger_c4_shudder_and_bats(c3, 0.65, false)

func _ensure_brute_charge_lane(idx: int) -> Dictionary:
	while _brute_charge_lanes.size() <= idx:
		var lane_i: int = _brute_charge_lanes.size()
		var l_root := Node3D.new()
		l_root.name = "BruteChargeLane_%d" % lane_i
		l_root.visible = false
		vfx_root.add_child(l_root)

		var r_mat: Material = null
		if _attack_tele_shader != null:
			var r_sm := ShaderMaterial.new()
			r_sm.shader = _attack_tele_shader
			r_sm.render_priority = 6
			r_sm.set_shader_parameter("primary_col", Vector3(1.0, 0.24, 0.07))
			r_sm.set_shader_parameter("core_col", Vector3(1.0, 0.78, 0.28))
			r_sm.set_shader_parameter("is_lane", 1.0)
			r_sm.set_shader_parameter("is_rim", 0.0)
			r_sm.set_shader_parameter("urgency", 0.5)
			r_sm.set_shader_parameter("high_vis", 0.0)
			r_sm.set_shader_parameter("snap", 0.0)
			r_sm.set_shader_parameter("opacity_mult", 1.0)
			r_mat = r_sm
		else:
			var r_std := StandardMaterial3D.new()
			r_std.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			r_std.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			r_std.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			r_std.cull_mode = BaseMaterial3D.CULL_DISABLED
			r_std.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			r_std.render_priority = 6
			r_std.albedo_color = Color(1.45, 0.24, 0.08, 0.34)
			r_mat = r_std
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
		var u_loom: float = urgency * urgency
		var snap: float = (0.5 + 0.5 * sin(_time * 62.83185)) if urgency >= 0.78 else 0.0
		var hv: float = 1.0 if (m != null and bool(m.get("high_vis_telegraphs_enabled"))) else 0.0
		var hv_b: float = lerpf(1.0, 1.22, hv)
		var strobe: float = 0.82 + 0.24 * sin(_time * lerpf(10.0, 30.0, u_loom))
		var r_mat_v: Material = lane["ribbon_mat"] as Material
		var rail_mat: StandardMaterial3D = lane["rail_mat"] as StandardMaterial3D
		var chev_mat: StandardMaterial3D = lane["chev_mat"] as StandardMaterial3D
		if r_mat_v is ShaderMaterial:
			var r_sm_u := r_mat_v as ShaderMaterial
			r_sm_u.set_shader_parameter("primary_col", Vector3(1.0, 0.24, 0.07))
			r_sm_u.set_shader_parameter("core_col", Vector3(1.0, 0.78, 0.28))
			r_sm_u.set_shader_parameter("urgency", urgency)
			r_sm_u.set_shader_parameter("high_vis", hv)
			r_sm_u.set_shader_parameter("snap", snap)
			r_sm_u.set_shader_parameter("opacity_mult", 1.0)
		elif r_mat_v is StandardMaterial3D:
			(r_mat_v as StandardMaterial3D).albedo_color = Color(minf(lerpf(1.20, 2.05, u_loom) * hv_b, 2.4), minf(lerpf(0.24, 0.44 + 0.14 * snap, u_loom) * hv_b, 0.95), lerpf(0.08, 0.12 + 0.06 * hv, u_loom), clampf(lerpf(0.22, 0.56, u_loom) * strobe * (1.0 + 0.15 * hv), 0.0, 0.92))
		rail_mat.albedo_color = Color(minf(lerpf(1.15, 1.55, u_loom) * hv_b, 1.65), minf(lerpf(0.32, 0.56 + 0.16 * snap, u_loom) * hv_b, 0.92), lerpf(0.08, 0.16 + 0.10 * hv, u_loom), clampf(lerpf(0.45, 0.80, u_loom) * strobe, 0.0, 0.92))
		chev_mat.albedo_color = Color(minf(lerpf(1.20, 1.60, u_loom) * hv_b, 1.65), minf(lerpf(0.56, 0.92 + 0.18 * snap, u_loom) * hv_b, 1.25), lerpf(0.12, 0.24 + 0.16 * hv, u_loom), clampf(lerpf(0.48, 0.86, u_loom) * strobe, 0.0, 0.92))

		var chev_spd: float = lerpf(1.15, 2.85, u_loom)
		var chevs: Array = lane["chevrons"]
		for ci in range(chevs.size()):
			var cn: Node3D = chevs[ci] as Node3D
			var frac: float = fposmod(_time * chev_spd + float(ci) / 3.0, 1.0)
			cn.position = Vector3(0.0, 0.0, lerpf(0.45, maxf(0.60, len_m - 0.25), frac))
			var c_sc: float = (0.78 + 0.30 * sin(frac * PI)) * (1.0 + 0.10 * snap + 0.08 * hv)
			cn.scale = Vector3(c_sc, 1.0, c_sc)

		used_lanes += 1

	for hi in range(used_lanes, _brute_charge_lanes.size()):
		var rn_u: Variant = _brute_charge_lanes[hi].get("root")
		if is_instance_valid(rn_u):
			(rn_u as Node3D).visible = false

func _ensure_attack_tele_meshes() -> void:
	if _tele_wedge_fill_mesh != null:
		return
	var wedge_m: Dictionary = _build_tele_wedge_meshes(0.88, 18, true, 0.945, 1.005)
	_tele_wedge_fill_mesh = wedge_m["fill"] as ArrayMesh
	_tele_wedge_rim_mesh = wedge_m["rim"] as ArrayMesh
	var bash_m: Dictionary = _build_tele_wedge_meshes(0.62, 14, true, 0.940, 1.005)
	_tele_bash_fill_mesh = bash_m["fill"] as ArrayMesh
	_tele_bash_rim_mesh = bash_m["rim"] as ArrayMesh
	var disc_m: Dictionary = _build_tele_disc_meshes(32, 0.950, 1.005)
	_tele_disc_fill_mesh = disc_m["fill"] as ArrayMesh
	_tele_ring_rim_mesh = disc_m["rim"] as ArrayMesh

func _build_tele_wedge_meshes(half_angle: float, segs: int, with_side_rails: bool, rim_inner: float, rim_outer: float) -> Dictionary:
	var st_f := SurfaceTool.new()
	st_f.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_f.set_normal(Vector3.UP)
	var center_col := Color(1.0, 1.0, 1.0, 0.14)
	var mid_col := Color(1.0, 1.0, 1.0, 0.42)
	var edge_col := Color(1.0, 1.0, 1.0, 0.88)
	var r_mid: float = 0.58
	for i in range(segs):
		var a0: float = lerpf(-half_angle, half_angle, float(i) / float(segs))
		var a1: float = lerpf(-half_angle, half_angle, float(i + 1) / float(segs))
		var p0_m := Vector3(sin(a0) * r_mid, 0.0, cos(a0) * r_mid)
		var p1_m := Vector3(sin(a1) * r_mid, 0.0, cos(a1) * r_mid)
		var p0_e := Vector3(sin(a0), 0.0, cos(a0))
		var p1_e := Vector3(sin(a1), 0.0, cos(a1))
		st_f.set_color(center_col); st_f.add_vertex(Vector3.ZERO)
		st_f.set_color(mid_col); st_f.add_vertex(p0_m)
		st_f.set_color(mid_col); st_f.add_vertex(p1_m)
		st_f.set_color(mid_col); st_f.add_vertex(p0_m)
		st_f.set_color(edge_col); st_f.add_vertex(p0_e)
		st_f.set_color(edge_col); st_f.add_vertex(p1_e)
		st_f.set_color(mid_col); st_f.add_vertex(p0_m)
		st_f.set_color(edge_col); st_f.add_vertex(p1_e)
		st_f.set_color(mid_col); st_f.add_vertex(p1_m)
	var fill_mesh: ArrayMesh = st_f.commit()

	var st_r := SurfaceTool.new()
	st_r.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_r.set_normal(Vector3.UP)
	var y_r: float = 0.015
	for i in range(segs):
		var a0: float = lerpf(-half_angle, half_angle, float(i) / float(segs))
		var a1: float = lerpf(-half_angle, half_angle, float(i + 1) / float(segs))
		var i0 := Vector3(sin(a0) * rim_inner, y_r, cos(a0) * rim_inner)
		var i1 := Vector3(sin(a1) * rim_inner, y_r, cos(a1) * rim_inner)
		var o0 := Vector3(sin(a0) * rim_outer, y_r, cos(a0) * rim_outer)
		var o1 := Vector3(sin(a1) * rim_outer, y_r, cos(a1) * rim_outer)
		st_r.set_color(Color.WHITE); st_r.add_vertex(i0)
		st_r.set_color(Color.WHITE); st_r.add_vertex(o0)
		st_r.set_color(Color.WHITE); st_r.add_vertex(o1)
		st_r.set_color(Color.WHITE); st_r.add_vertex(i0)
		st_r.set_color(Color.WHITE); st_r.add_vertex(o1)
		st_r.set_color(Color.WHITE); st_r.add_vertex(i1)
	if with_side_rails:
		var rail_w: float = (rim_outer - rim_inner) * 0.65
		var r_start: float = 0.14
		var rail_base_col := Color(1.0, 1.0, 1.0, 0.55)
		for side in [-1.0, 1.0]:
			var sa: float = half_angle * float(side)
			var fwd := Vector3(sin(sa), 0.0, cos(sa))
			var nrm := Vector3(cos(sa), 0.0, -sin(sa)) * float(side) * (-rail_w * 0.5)
			var b0 := fwd * r_start + Vector3(0.0, y_r, 0.0) - nrm
			var b1 := fwd * r_start + Vector3(0.0, y_r, 0.0) + nrm
			var t0 := fwd * rim_outer + Vector3(0.0, y_r, 0.0) - nrm
			var t1 := fwd * rim_outer + Vector3(0.0, y_r, 0.0) + nrm
			st_r.set_color(rail_base_col); st_r.add_vertex(b0)
			st_r.set_color(rail_base_col); st_r.add_vertex(b1)
			st_r.set_color(Color.WHITE); st_r.add_vertex(t1)
			st_r.set_color(rail_base_col); st_r.add_vertex(b0)
			st_r.set_color(Color.WHITE); st_r.add_vertex(t1)
			st_r.set_color(Color.WHITE); st_r.add_vertex(t0)
	var rim_mesh: ArrayMesh = st_r.commit()
	return {"fill": fill_mesh, "rim": rim_mesh}

func _build_tele_disc_meshes(segs: int, rim_inner: float, rim_outer: float) -> Dictionary:
	var st_f := SurfaceTool.new()
	st_f.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_f.set_normal(Vector3.UP)
	var center_col := Color(1.0, 1.0, 1.0, 0.14)
	var mid_col := Color(1.0, 1.0, 1.0, 0.36)
	var edge_col := Color(1.0, 1.0, 1.0, 0.88)
	var r_mid: float = 0.62
	for i in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var p0_m := Vector3(sin(a0) * r_mid, 0.0, cos(a0) * r_mid)
		var p1_m := Vector3(sin(a1) * r_mid, 0.0, cos(a1) * r_mid)
		var p0_e := Vector3(sin(a0), 0.0, cos(a0))
		var p1_e := Vector3(sin(a1), 0.0, cos(a1))
		st_f.set_color(center_col); st_f.add_vertex(Vector3.ZERO)
		st_f.set_color(mid_col); st_f.add_vertex(p0_m)
		st_f.set_color(mid_col); st_f.add_vertex(p1_m)
		st_f.set_color(mid_col); st_f.add_vertex(p0_m)
		st_f.set_color(edge_col); st_f.add_vertex(p0_e)
		st_f.set_color(edge_col); st_f.add_vertex(p1_e)
		st_f.set_color(mid_col); st_f.add_vertex(p0_m)
		st_f.set_color(edge_col); st_f.add_vertex(p1_e)
		st_f.set_color(mid_col); st_f.add_vertex(p1_m)
	var fill_mesh: ArrayMesh = st_f.commit()

	var st_r := SurfaceTool.new()
	st_r.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_r.set_normal(Vector3.UP)
	var y_r: float = 0.015
	for i in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var i0 := Vector3(sin(a0) * rim_inner, y_r, cos(a0) * rim_inner)
		var i1 := Vector3(sin(a1) * rim_inner, y_r, cos(a1) * rim_inner)
		var o0 := Vector3(sin(a0) * rim_outer, y_r, cos(a0) * rim_outer)
		var o1 := Vector3(sin(a1) * rim_outer, y_r, cos(a1) * rim_outer)
		st_r.set_color(Color.WHITE); st_r.add_vertex(i0)
		st_r.set_color(Color.WHITE); st_r.add_vertex(o0)
		st_r.set_color(Color.WHITE); st_r.add_vertex(o1)
		st_r.set_color(Color.WHITE); st_r.add_vertex(i0)
		st_r.set_color(Color.WHITE); st_r.add_vertex(o1)
		st_r.set_color(Color.WHITE); st_r.add_vertex(i1)
	var rim_mesh: ArrayMesh = st_r.commit()
	return {"fill": fill_mesh, "rim": rim_mesh}

func _make_attack_tele_mat(priority: int, is_rim_flag: bool = false) -> Material:
	if _attack_tele_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = _attack_tele_shader
		sm.render_priority = priority
		sm.set_shader_parameter("is_rim", 1.0 if is_rim_flag else 0.0)
		sm.set_shader_parameter("is_lane", 0.0)
		sm.set_shader_parameter("urgency", 0.0)
		sm.set_shader_parameter("high_vis", 0.0)
		sm.set_shader_parameter("snap", 0.0)
		sm.set_shader_parameter("opacity_mult", 1.0)
		return sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.no_depth_test = false
	mat.vertex_color_use_as_albedo = true
	mat.render_priority = priority
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	return mat

func _ensure_attack_tele_slot(idx: int) -> Dictionary:
	_ensure_attack_tele_meshes()
	while _attack_tele_slots.size() <= idx:
		var slot_i: int = _attack_tele_slots.size()
		var t_root := Node3D.new()
		t_root.name = "AttackTelegraph_%d" % slot_i
		t_root.visible = false
		vfx_root.add_child(t_root)

		var fill_mat: Material = _make_attack_tele_mat(6, false)
		var fill_mi := MeshInstance3D.new()
		fill_mi.name = "Fill"
		fill_mi.mesh = _tele_wedge_fill_mesh
		fill_mi.material_override = fill_mat
		fill_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fill_mi.layers = 2
		t_root.add_child(fill_mi)

		var rim_mat: Material = _make_attack_tele_mat(7, true)
		var rim_mi := MeshInstance3D.new()
		rim_mi.name = "Rim"
		rim_mi.mesh = _tele_wedge_rim_mesh
		rim_mi.material_override = rim_mat
		rim_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rim_mi.layers = 2
		t_root.add_child(rim_mi)

		_attack_tele_slots.append({
			"root": t_root,
			"fill": fill_mi,
			"rim": rim_mi,
			"fill_mat": fill_mat,
			"rim_mat": rim_mat,
		})
	return _attack_tele_slots[idx]

func _sync_attack_telegraphs_3d(_delta: float) -> void:
	if not active or m == null or vfx_root == null:
		for sl_h in _attack_tele_slots:
			var rn_h: Variant = sl_h.get("root")
			if is_instance_valid(rn_h):
				(rn_h as Node3D).visible = false
		return

	var hv: float = 1.0 if bool(m.get("high_vis_telegraphs_enabled")) else 0.0
	var hv_b: float = lerpf(1.0, 1.22, hv)
	var used_slots: int = 0
	for e in m.entities:
		if used_slots >= ATTACK_TELE_POOL_CAP:
			break
		if str(e.get("kind", "")) != "MONSTER" or int(e.get("hp", 0)) <= 0:
			continue
		var wt: float = float(e.get("windup_timer", 0.0))
		if wt <= 0.0:
			continue
		var wkind: String = str(e.get("windup_kind", ""))
		if wkind == "" or wkind == "BRUTE_CHARGE" or wkind in ["MARKSMAN_SHOT", "ZEALOT_ARC", "ZEALOT_PYRE"]:
			continue
		if not (m.intro_pan_active or m.is_entity_in_fov(e)):
			continue

		var ew: Vector2 = e.get("wpos", m._grid_to_world(e.get("pos", Vector2i.ZERO)))
		var wdir: Vector2 = e.get("windup_dir", Vector2.RIGHT)
		if wdir.length_squared() < 0.0001:
			wdir = Vector2.RIGHT
		else:
			wdir = wdir.normalized()

		var wtot: float = maxf(0.1, float(e.get("windup_total", 0.70)))
		var urgency: float = clampf(1.0 - (wt / wtot), 0.0, 1.0)
		var u_loom: float = urgency * urgency
		var snap: float = (0.5 + 0.5 * sin(_time * 62.83185)) if urgency >= 0.78 else 0.0
		var strobe: float = 0.86 + 0.18 * sin(_time * lerpf(8.0, 26.0, u_loom))

		var slot: Dictionary = _ensure_attack_tele_slot(used_slots)
		var t_root: Node3D = slot["root"] as Node3D
		if not is_instance_valid(t_root):
			continue
		t_root.visible = true
		t_root.position = Vector3(ew.x * SCALE_2D_TO_3D, sample_height_3d(ew) + 0.075, ew.y * SCALE_2D_TO_3D)

		var fill_mi: MeshInstance3D = slot["fill"] as MeshInstance3D
		var rim_mi: MeshInstance3D = slot["rim"] as MeshInstance3D
		var fill_mat: Material = slot["fill_mat"] as Material
		var rim_mat: Material = slot["rim_mat"] as Material

		var is_red: bool = (wkind == "HEAVY_SLAM" or wkind == "SHIELD_BASH")
		if not is_red and m.realtime != null and m.realtime.has_method("is_windup_unblockable"):
			is_red = bool(m.realtime.is_windup_unblockable(wkind))

		var use_tele_shader: bool = (fill_mat is ShaderMaterial and rim_mat is ShaderMaterial)
		if wkind == "HEAVY_SLAM":
			t_root.rotation = Vector3.ZERO
			var slam_r_m: float = (116.0 if int(e.get("size_tiles", 1)) >= 2 else 96.0) * SCALE_2D_TO_3D
			var rim_sc: float = slam_r_m * (1.0 + 0.03 * hv + 0.025 * snap)
			var fill_sc: float = rim_sc if use_tele_shader else (slam_r_m * lerpf(0.28, 1.02, u_loom))
			fill_mi.mesh = _tele_disc_fill_mesh
			rim_mi.mesh = _tele_ring_rim_mesh
			fill_mi.scale = Vector3(fill_sc, 1.0, fill_sc)
			rim_mi.scale = Vector3(rim_sc, 1.0, rim_sc)
		elif wkind == "SHIELD_BASH":
			t_root.rotation = Vector3(0.0, atan2(wdir.x, wdir.y), 0.0)
			var bash_r_m: float = 68.0 * SCALE_2D_TO_3D
			var b_rim_sc: float = bash_r_m * (1.0 + 0.03 * hv + 0.03 * snap)
			var b_fill_sc: float = b_rim_sc if use_tele_shader else (bash_r_m * lerpf(0.32, 1.02, u_loom))
			fill_mi.mesh = _tele_bash_fill_mesh
			rim_mi.mesh = _tele_bash_rim_mesh
			fill_mi.scale = Vector3(b_rim_sc * 1.04 if use_tele_shader else b_fill_sc * lerpf(0.86, 1.06, u_loom), 1.0, b_fill_sc)
			rim_mi.scale = Vector3(b_rim_sc * 1.04, 1.0, b_rim_sc)
		else:
			t_root.rotation = Vector3(0.0, atan2(wdir.x, wdir.y), 0.0)
			var melee_r_m: float = 62.0 * SCALE_2D_TO_3D
			var m_w_sc: float = lerpf(0.86, 1.06, u_loom) + 0.03 * hv
			var m_l_sc: float = lerpf(0.92, 1.03, u_loom) + 0.03 * hv + 0.025 * snap
			var m_fill_sc: float = melee_r_m * m_l_sc if use_tele_shader else (melee_r_m * lerpf(0.34, 1.02, u_loom))
			fill_mi.mesh = _tele_wedge_fill_mesh
			rim_mi.mesh = _tele_wedge_rim_mesh
			fill_mi.scale = Vector3(melee_r_m * m_w_sc if use_tele_shader else melee_r_m * lerpf(0.34, 1.06, u_loom), 1.0, m_fill_sc)
			rim_mi.scale = Vector3(melee_r_m * m_w_sc, 1.0, melee_r_m * m_l_sc)

		if use_tele_shader:
			var p_col: Vector3 = Vector3(0.95, 0.10, 0.03) if is_red else Vector3(0.98, 0.46, 0.05)
			var c_col: Vector3 = Vector3(1.0, 0.42, 0.10) if is_red else Vector3(1.0, 0.78, 0.22)
			var fsm := fill_mat as ShaderMaterial
			fsm.set_shader_parameter("primary_col", p_col)
			fsm.set_shader_parameter("core_col", c_col)
			fsm.set_shader_parameter("urgency", urgency)
			fsm.set_shader_parameter("high_vis", hv)
			fsm.set_shader_parameter("snap", snap)
			fsm.set_shader_parameter("opacity_mult", 1.0)
			var rsm := rim_mat as ShaderMaterial
			rsm.set_shader_parameter("primary_col", p_col)
			rsm.set_shader_parameter("core_col", c_col)
			rsm.set_shader_parameter("urgency", urgency)
			rsm.set_shader_parameter("high_vis", hv)
			rsm.set_shader_parameter("snap", snap)
			rsm.set_shader_parameter("opacity_mult", 1.0)
		elif is_red and fill_mat is StandardMaterial3D and rim_mat is StandardMaterial3D:
			(fill_mat as StandardMaterial3D).albedo_color = Color(
				minf(lerpf(1.15, 2.05 + 0.25 * snap, u_loom) * hv_b, 2.6),
				minf(lerpf(0.14, 0.24 + 0.10 * snap, u_loom) * hv_b, 0.55),
				minf(lerpf(0.10, 0.18 + 0.08 * hv, u_loom), 0.42),
				clampf(lerpf(0.24, 0.62, u_loom) * strobe * (1.0 + 0.18 * hv), 0.0, 0.94)
			)
			(rim_mat as StandardMaterial3D).albedo_color = Color(
				minf(lerpf(1.65, 2.65 + 0.30 * snap, u_loom) * hv_b, 3.0),
				minf(lerpf(0.20, 0.34 + 0.14 * snap, u_loom) * hv_b, 0.72),
				minf(lerpf(0.14, 0.24 + 0.08 * hv, u_loom), 0.50),
				clampf(lerpf(0.68, 0.98, u_loom) * strobe * (1.0 + 0.12 * hv), 0.0, 1.0)
			)
		elif fill_mat is StandardMaterial3D and rim_mat is StandardMaterial3D:
			(fill_mat as StandardMaterial3D).albedo_color = Color(
				minf(lerpf(1.20, 2.05 + 0.20 * snap, u_loom) * hv_b, 2.6),
				minf(lerpf(0.74, 1.32 + 0.16 * snap, u_loom) * hv_b, 1.65),
				minf(lerpf(0.08, 0.16 + 0.08 * hv, u_loom), 0.36),
				clampf(lerpf(0.22, 0.56, u_loom) * strobe * (1.0 + 0.18 * hv), 0.0, 0.92)
			)
			(rim_mat as StandardMaterial3D).albedo_color = Color(
				minf(lerpf(1.65, 2.55 + 0.25 * snap, u_loom) * hv_b, 3.0),
				minf(lerpf(1.04, 1.64 + 0.18 * snap, u_loom) * hv_b, 1.95),
				minf(lerpf(0.10, 0.22 + 0.10 * hv, u_loom), 0.44),
				clampf(lerpf(0.64, 0.96, u_loom) * strobe * (1.0 + 0.12 * hv), 0.0, 1.0)
			)

		used_slots += 1

	for hi in range(used_slots, _attack_tele_slots.size()):
		var rn_u: Variant = _attack_tele_slots[hi].get("root")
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
		if radius_px >= 135.0:
			_trigger_c4_shudder_and_bats(p3, 0.72, true)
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
	if m != null:
		var sc_w2 := Vector2((float(grid_pos.x) + 0.5) * TILE_SIZE, (float(grid_pos.y) + 0.5) * TILE_SIZE)
		stamp_history_scorch(sc_w2, clampf(1.05 * radius_scale, 0.65, 2.8), 0.88, clampf(initial_heat * 0.45, 0.0, 1.0))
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
		dmat.set_shader_parameter("grid_n", 6.0 if bool(_flipbook_is_6x6.get("SHOCK_DUST", false)) else 4.0)
		dmat.set_shader_parameter("progress", 0.0)
		dmat.set_shader_parameter("max_opacity", 0.78 if is_oil_cask else 0.68)
		dmat.set_shader_parameter("soft_depth", 0.52)
		dmat.set_shader_parameter("smoke_mode", 1.0)
		dmat.set_shader_parameter("flip_x", 1.0 if randf() > 0.5 else 0.0)
		dmat.set_shader_parameter("ember_heat", 0.92)
		dmat.set_shader_parameter("smoke_dark", dust_dark)
		dmat.set_shader_parameter("smoke_lit", dust_lit)
		dmat.set_shader_parameter("ember_col", hearth_c)
		_bind_6way_smoke_params(dmat, "SHOCK_DUST")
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
			_bind_6way_smoke_params(smat, "BLAST_SMOKE")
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
	_trigger_c4_shudder_and_bats(base_p3, 1.15 if radius_tiles <= 1 else 1.55, true)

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

func spawn_heavy_slam_3d(sim_wpos: Vector2, aim_dir: Vector2, is_sweet_spot: bool = false, supercharged: bool = false) -> void:
	if not active or vfx_root == null:
		return
	var aim_n: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	var yaw: float = atan2(aim_n.x, aim_n.y)
	var col: Color = Color("#fef08a") if is_sweet_spot else Color("#f97316")
	var hdr: float = 2.85 if is_sweet_spot else (2.45 if supercharged else 2.15)
	var ground_y: float = sample_height_3d(sim_wpos)
	var pos3 := Vector3(sim_wpos.x * SCALE_2D_TO_3D, ground_y + 1.24, sim_wpos.y * SCALE_2D_TO_3D)
	# 1) Vertical overhead cleavage crescent (distinct 90-deg roll vs horizontal Light Cleave!)
	if _slash_ribbon_mesh != null:
		var arc := MeshInstance3D.new()
		arc.mesh = _slash_ribbon_mesh
		arc.layers = 2
		arc.position = pos3
		arc.rotation = Vector3(deg_to_rad(14.0), yaw, deg_to_rad(90.0))
		var sc: float = 1.58 if is_sweet_spot else 1.36
		arc.scale = Vector3(sc, sc * 1.12, sc)
		arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _slash_shader != null:
			var smat := ShaderMaterial.new()
			smat.shader = _slash_shader
			smat.set_shader_parameter("slash_color", Vector3(col.r, col.g, col.b))
			smat.set_shader_parameter("core_color", Vector3(minf(1.0, col.r + 0.35), minf(1.0, col.g + 0.35), minf(1.0, col.b + 0.35)))
			smat.set_shader_parameter("progress", 0.0)
			smat.set_shader_parameter("hdr_boost", hdr)
			arc.material_override = smat
			vfx_root.add_child(arc)
			var tw_a := arc.create_tween()
			tw_a.tween_method(func(v: float):
				if is_instance_valid(arc) and arc.material_override == smat:
					smat.set_shader_parameter("progress", v)
			, 0.0, 1.0, 0.38)
			tw_a.tween_callback(arc.queue_free)
		else:
			var fm := StandardMaterial3D.new()
			fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			fm.cull_mode = BaseMaterial3D.CULL_DISABLED
			fm.albedo_color = Color(col.r, col.g, col.b, 0.90)
			arc.material_override = fm
			vfx_root.add_child(arc)
			var tw_af := arc.create_tween()
			tw_af.tween_interval(0.28)
			tw_af.tween_callback(arc.queue_free)
	# 2) Dual-layer jagged cracked-ember shockwave + trailing smoky dust wave + persistent floor scorch/magma & sparks (0 flat TorusMesh hoops!)
	var imp_w2: Vector2 = sim_wpos + aim_n * 42.0
	var imp_y: float = sample_height_3d(imp_w2) + 0.10
	var imp_p3 := Vector3(imp_w2.x * SCALE_2D_TO_3D, imp_y, imp_w2.y * SCALE_2D_TO_3D)
	var imp_gp := Vector2i(int(floor(imp_w2.x / TILE_SIZE)), int(floor(imp_w2.y / TILE_SIZE)))
	stamp_history_scorch(imp_w2, 0.92 if is_sweet_spot else 0.72, 0.62, 0.85 if (is_sweet_spot or supercharged) else 0.35)
	if m != null:
		spawn_hit_sparks_3d(imp_gp, col, 16 if (is_sweet_spot or supercharged) else 10)
		spawn_debris_3d(imp_gp, "STONE", 8 if is_sweet_spot else 5, aim_n)
	if _shockwave_shader != null and _vfx_unit_quad != null:
		var end_d: float = (5.8 if is_sweet_spot else 4.5) * (1.12 if supercharged else 1.0)
		for pass_i in range(2):
			var is_dust: bool = (pass_i == 1)
			var wq := MeshInstance3D.new()
			wq.mesh = _vfx_unit_quad
			wq.layers = 2
			wq.position = imp_p3 + Vector3(0.0, 0.02 if is_dust else 0.05, 0.0)
			wq.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
			var d_sz: float = end_d * (1.22 if is_dust else 1.0)
			wq.scale = Vector3(d_sz, d_sz, 1.0)
			wq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var wsm := ShaderMaterial.new()
			wsm.shader = _shockwave_shader
			wsm.render_priority = 5 if is_dust else 6
			wsm.set_shader_parameter("ring_color", Vector3(col.r, col.g, col.b))
			wsm.set_shader_parameter("progress", 0.0)
			wsm.set_shader_parameter("hdr_boost", 0.92 if is_dust else (1.72 if (is_sweet_spot or supercharged) else 1.55))
			wsm.set_shader_parameter("implode_mode", 0.0)
			wsm.set_shader_parameter("dust_wave_mode", 1.0 if is_dust else 0.0)
			wq.material_override = wsm
			vfx_root.add_child(wq)
			var dur_w: float = 0.44 if is_dust else 0.34
			var tw_w := wq.create_tween()
			tw_w.tween_method(func(v: float):
				if is_instance_valid(wq) and wq.material_override == wsm:
					wsm.set_shader_parameter("progress", v)
			, 0.0, 1.0, dur_w)
			tw_w.tween_callback(wq.queue_free)
	else:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.90; tm.outer_radius = 1.0; tm.rings = 36; tm.ring_segments = 10
		ring.mesh = tm; ring.layers = 2; ring.position = imp_p3; ring.scale = Vector3(0.45, 0.16, 0.45)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var rmat := StandardMaterial3D.new()
		rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		rmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; rmat.cull_mode = BaseMaterial3D.CULL_DISABLED; rmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		rmat.albedo_color = Color(col.r * 1.15, col.g * 1.15, col.b * 1.15, 0.68 if is_sweet_spot else 0.58)
		ring.material_override = rmat; vfx_root.add_child(ring)
		var tw_r := ring.create_tween(); tw_r.set_parallel(true)
		tw_r.tween_property(ring, "scale", Vector3(2.85 if is_sweet_spot else 2.15, 0.10, 2.85 if is_sweet_spot else 2.15), 0.34).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw_r.tween_method(func(a: float):
			if is_instance_valid(ring) and ring.material_override == rmat:
				rmat.albedo_color = Color(col.r * 1.15, col.g * 1.15, col.b * 1.15, a)
		, rmat.albedo_color.a, 0.0, 0.34)
		tw_r.chain().tween_callback(ring.queue_free)
	spawn_flash_light_3d(imp_p3 + Vector3(0.0, 0.55, 0.0), col, 3.6 if is_sweet_spot else 2.9, 0.22)
	_trigger_c4_shudder_and_bats(imp_p3, 1.10 if (is_sweet_spot or supercharged) else 0.82, is_sweet_spot or supercharged)

func spawn_inertia_discharge_3d(sim_wpos: Vector2, aim_dir: Vector2, supercharged: bool = false) -> void:
	if not active or vfx_root == null:
		return
	var aim_n: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	var col: Color = Color("#fef08a") if supercharged else Color("#fb923c")
	spawn_dash_trail_3d(sim_wpos, aim_n, col)
	if _shockwave_shader != null and _vfx_unit_quad != null:
		var dq := MeshInstance3D.new()
		dq.mesh = _vfx_unit_quad
		dq.layers = 2
		dq.position = Vector3(sim_wpos.x * SCALE_2D_TO_3D, sample_height_3d(sim_wpos) + 0.12, sim_wpos.y * SCALE_2D_TO_3D)
		dq.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
		var d_end: float = 5.2 if supercharged else 4.0
		dq.scale = Vector3(d_end, d_end, 1.0)
		dq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dsm := ShaderMaterial.new()
		dsm.shader = _shockwave_shader
		dsm.render_priority = 6
		dsm.set_shader_parameter("ring_color", Vector3(col.r, col.g, col.b))
		dsm.set_shader_parameter("progress", 0.0)
		dsm.set_shader_parameter("hdr_boost", 1.55 if supercharged else 1.38)
		dsm.set_shader_parameter("implode_mode", 0.0)
		dsm.set_shader_parameter("dust_wave_mode", 0.0)
		dq.material_override = dsm
		vfx_root.add_child(dq)
		var tw_d := dq.create_tween()
		tw_d.tween_method(func(v: float):
			if is_instance_valid(dq) and dq.material_override == dsm:
				dsm.set_shader_parameter("progress", v)
		, 0.0, 1.0, 0.28)
		tw_d.tween_callback(dq.queue_free)
	else:
		var wave := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.91; tm.outer_radius = 1.0; tm.rings = 32; tm.ring_segments = 8
		wave.mesh = tm; wave.layers = 2
		wave.position = Vector3(sim_wpos.x * SCALE_2D_TO_3D, sample_height_3d(sim_wpos) + 0.10, sim_wpos.y * SCALE_2D_TO_3D)
		wave.scale = Vector3(0.50, 0.12, 0.50); wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var wmat := StandardMaterial3D.new()
		wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; wmat.cull_mode = BaseMaterial3D.CULL_DISABLED; wmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var w_a: float = 0.62 if supercharged else 0.48
		wmat.albedo_color = Color(col.r * 1.12, col.g * 1.12, col.b * 1.12, w_a)
		wave.material_override = wmat; vfx_root.add_child(wave)
		var tw_w := wave.create_tween(); tw_w.set_parallel(true)
		tw_w.tween_property(wave, "scale", Vector3(2.65 if supercharged else 2.00, 0.09, 2.65 if supercharged else 2.00), 0.26).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw_w.tween_method(func(a: float):
			if is_instance_valid(wave) and wave.material_override == wmat:
				wmat.albedo_color = Color(col.r * 1.12, col.g * 1.12, col.b * 1.12, a)
		, w_a, 0.0, 0.26)
		tw_w.chain().tween_callback(wave.queue_free)
	spawn_combo_weapon_glint_3d(sim_wpos + aim_n * 24.0, 0.55, col, supercharged)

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
		var is_elec_col: bool = (col.b > 0.70 and col.r < 0.62)
		_active_sparks.append({
			"pos": p3 + Vector3(randf_range(-0.22, 0.22), randf_range(-0.15, 0.28), randf_range(-0.22, 0.22)),
			"vel": Vector3(cos(ang) * spd, randf_range(3.0, 6.8), sin(ang) * spd),
			"t": 0.0,
			"dur": randf_range(0.22, 0.38) if is_elec_col else randf_range(0.34, 0.56),
			"col": col,
			"hdr_mult": 1.45 if is_elec_col else 2.40,
			"is_fire": false,
			"is_water": false,
			"grav_mult": 1.25 if is_elec_col else 1.0,
			"scale_mult": 0.72 if is_elec_col else 1.0,
			"len_mult": 0.78 if is_elec_col else 1.0,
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
		var spd_len: float = clampf(sqrt(v_len2) * 0.12, 0.20, 1.45)
		var rot_b: Basis = Basis.IDENTITY
		if v_len2 > 0.04:
			var vdir: Vector3 = vel / sqrt(v_len2)
			if absf(vdir.y) < 0.98:
				rot_b = Basis.looking_at(vdir, Vector3.UP)
			else:
				rot_b = Basis.looking_at(vdir, Vector3.RIGHT)
		var sc_v: Vector3
		var inst_c: Color
		if bool(sd.get("is_water", false)):
			sc_v = Vector3(maxf(0.26, fade * 0.55), maxf(0.26, fade * 0.55), maxf(0.14, fade * spd_len * 0.28))
			inst_c = Color(0.72, 0.90, 1.0, fade * 0.72)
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
	stamp_history_trail(world_2d, 0.42 + k * 0.22, clampf(k * 0.52, 0.20, 0.58))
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
	var near_n: int = 0
	for epd in _popups_3d:
		if epd is Dictionary and float((epd as Dictionary).get("t", 1.0)) < 0.8:
			var ep3: Vector3 = (epd as Dictionary).get("pos3", Vector3.ZERO) as Vector3
			var dx_p: float = ep3.x - p3.x
			var dz_p: float = ep3.z - p3.z
			if dx_p * dx_p + dz_p * dz_p <= 9.0:
				near_n += 1
	_popups_3d.append({"pos3": p3, "text": text, "col": col, "t": 0.0, "dur": 0.96, "y_off_px": float(mini(near_n, 6)) * 28.0})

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
		# Keep charge/inertia rings crisp and non-clipping (avoid solid additive blowout when stacked)
		if _apex_ring_mesh.inner_radius < 0.88:
			_apex_ring_mesh.inner_radius = 0.90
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
	var fp_hide_self_ind: bool = _cam_fp_hide_hero
	var fp_has_pw2: bool = (fp_hide_self_ind and m != null and not m.player_ent.is_empty())
	var fp_pw2: Vector2 = m.player_ent.get("wpos", Vector2.ZERO) if fp_has_pw2 else Vector2.ZERO

	for raw_ind in indicators:
		if not (raw_ind is Dictionary):
			continue
		var ind: Dictionary = raw_ind
		var kind: String = str(ind.get("kind", "")).to_upper()
		if kind == "RING":
			if used_rings >= APEX_RING_POOL_CAP:
				continue
			var wpos_r: Vector2 = ind.get("wpos", Vector2.ZERO)
			if fp_has_pw2 and wpos_r.distance_squared_to(fp_pw2) <= 256.0:
				continue
			var slot_r: Dictionary = _acquire_apex_pool_slot(_apex_ring_pool, used_rings, _apex_ring_mesh, "ApexRing3D")
			var mi_r: MeshInstance3D = slot_r["node"] as MeshInstance3D
			var mat_r: StandardMaterial3D = slot_r["mat"] as StandardMaterial3D
			var hz_r: float = maxf(0.0, float(ind.get("height_z", 0.0)))
			var rad_px: float = maxf(6.0, float(ind.get("radius_px", 36.0)))
			var col_r: Color = ind.get("color", Color("#fbbf24"))
			var alpha_r: float = clampf(float(ind.get("alpha", 0.85)), 0.0, 1.0)
			var pulse_r: float = clampf(float(ind.get("pulse", 0.0)), 0.0, 2.0)
			var p_sin: float = sin(_time * 8.5)
			var r3d: float = rad_px * SCALE_2D_TO_3D * (1.0 + pulse_r * 0.055 * p_sin)
			var hdr_r: float = 0.85 if fp_hide_self_ind else (1.55 + pulse_r * 0.65 * (0.5 + 0.5 * p_sin))
			if fp_hide_self_ind:
				alpha_r = minf(alpha_r, 0.35)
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
			var from_w: Vector2 = ind.get("from_w", Vector2.ZERO)
			if fp_has_pw2 and from_w.distance_squared_to(fp_pw2) <= 256.0:
				continue
			var slot_l: Dictionary = _acquire_apex_pool_slot(_apex_line_pool, used_lines, _apex_line_mesh, "ApexLine3D")
			var mi_l: MeshInstance3D = slot_l["node"] as MeshInstance3D
			var mat_l: StandardMaterial3D = slot_l["mat"] as StandardMaterial3D
			var to_w: Vector2 = ind.get("to_w", Vector2.ZERO)
			var col_l: Color = ind.get("color", Color("#38bdf8"))
			var alpha_l: float = clampf(float(ind.get("alpha", 0.85)), 0.0, 1.0)
			var hdr_l: float = 0.85 if fp_hide_self_ind else 1.75
			if fp_hide_self_ind:
				alpha_l = minf(alpha_l, 0.35)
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
				mat_l.albedo_color = Color(col_l.r * hdr_l, col_l.g * hdr_l, col_l.b * hdr_l, alpha_l)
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

# ==============================================================================
# Phase V2-V6: GI, Battlefield History, ReflectionProbe, 6-Way VFX & Cinematics
# ==============================================================================

func _asset_exists(res_path: String) -> bool:
	return ResourceLoader.exists(res_path) or FileAccess.file_exists(res_path)

func _init_gi_and_history() -> void:
	if diorama_gi == null and ResourceLoader.exists("res://scripts/DioramaGI.gd"):
		var gi_scr: Variant = ResourceLoader.load("res://scripts/DioramaGI.gd")
		if gi_scr is Script and (gi_scr as Script).can_instantiate():
			diorama_gi = (gi_scr as Script).new()
	if diorama_history == null and ResourceLoader.exists("res://scripts/DioramaHistory.gd"):
		var hist_scr: Variant = ResourceLoader.load("res://scripts/DioramaHistory.gd")
		if hist_scr is Script and (hist_scr as Script).can_instantiate():
			diorama_history = (hist_scr as Script).new()
	var mw: int = maxi(1, _fov_w)
	var mh: int = maxi(1, _fov_h)
	if diorama_gi != null and diorama_gi.has_method("setup"):
		diorama_gi.call("setup", mw, mh)
	if diorama_history != null and diorama_history.has_method("setup"):
		diorama_history.call("setup", mw, mh)
	_gi_rebuild_accum = GI_REBUILD_INTERVAL

func _get_gi_texture() -> Texture2D:
	if diorama_gi != null and diorama_gi.has_method("get_texture"):
		return diorama_gi.call("get_texture") as Texture2D
	return null

func _get_history_texture() -> Texture2D:
	if diorama_history != null and diorama_history.has_method("get_texture"):
		return diorama_history.call("get_texture") as Texture2D
	return null

func mark_gi_dirty(smooth_spill: bool = false) -> void:
	_gi_dirty = true
	if smooth_spill:
		_gi_smooth_spill = true
	if diorama_gi != null and diorama_gi.has_method("mark_dirty"):
		diorama_gi.call("mark_dirty", smooth_spill)

func stamp_history_scorch(wpos_2d: Vector2, radius_tiles: float, intensity: float = 0.85, magma_glow: float = 0.0) -> void:
	if diorama_history != null and diorama_history.has_method("stamp_scorch"):
		diorama_history.call("stamp_scorch", wpos_2d, radius_tiles, intensity, magma_glow)

func stamp_history_wet(wpos_2d: Vector2, radius_tiles: float, intensity: float = 0.80) -> void:
	if diorama_history != null and diorama_history.has_method("stamp_wet"):
		diorama_history.call("stamp_wet", wpos_2d, radius_tiles, intensity)

func stamp_history_trail(wpos_2d: Vector2, radius_tiles: float, intensity: float = 0.55) -> void:
	if diorama_history != null and diorama_history.has_method("stamp_trail"):
		diorama_history.call("stamp_trail", wpos_2d, radius_tiles, intensity)

func _sync_door_open_cache() -> void:
	_door_open_cache.clear()
	if m == null:
		return
	for dp in m.doors.keys():
		if dp is Vector2i:
			_door_open_cache[dp] = bool(m.doors[dp].get("open", false))

func _step_gi_and_history(delta: float) -> void:
	var dt: float = maxf(0.0, delta)
	if diorama_gi != null:
		_gi_rebuild_accum = minf(_gi_rebuild_accum + dt, GI_REBUILD_INTERVAL * 2.0)
		var ext_dirty: bool = diorama_gi.has_method("is_dirty") and bool(diorama_gi.call("is_dirty"))
		if (_gi_dirty or ext_dirty) and _gi_rebuild_accum >= GI_REBUILD_INTERVAL:
			if _gi_smooth_spill and diorama_gi.has_method("mark_dirty"):
				diorama_gi.call("mark_dirty", true)
			_gi_dirty = false
			_gi_smooth_spill = false
			_gi_rebuild_accum = 0.0
			if diorama_gi.has_method("rebuild_from_main"):
				diorama_gi.call("rebuild_from_main", m, _current_chapter(), _bellows_pulse)
			if _get_gi_texture() != _last_bound_gi_tex:
				_sync_world_visual_uniforms()
				_rebind_gi_on_mounted_actors_and_props(true)
		if diorama_gi.has_method("step"):
			diorama_gi.call("step", dt)
	if diorama_history != null and diorama_history.has_method("step"):
		diorama_history.call("step", dt)

func _get_key_light_dir() -> Vector3:
	if key_light != null and is_instance_valid(key_light) and key_light.is_inside_tree():
		return key_light.global_basis.z.normalized()
	return Vector3(-0.42, 0.78, -0.46).normalized()

func _get_gobo_tex() -> Texture2D:
	if _gobo_tex_loaded:
		return _gobo_tex
	_gobo_tex_loaded = true
	var gpath: String = "res://art/pbr3d/gobo_atlas.png"
	if ResourceLoader.exists(gpath):
		_gobo_tex = ResourceLoader.load(gpath) as Texture2D
	if _gobo_tex == null and FileAccess.file_exists(gpath):
		var img := Image.new()
		if img.load(ProjectSettings.globalize_path(gpath)) == OK:
			if img.get_format() != Image.FORMAT_RGBA8:
				img.convert(Image.FORMAT_RGBA8)
			img.generate_mipmaps()
			_gobo_tex = ImageTexture.create_from_image(img)
	return _gobo_tex

func _get_chapter_env_hdr(chap: int) -> Texture2D:
	var c_idx: int = clampi(chap, 1, 6)
	var candidates := PackedStringArray([
		"res://art/env/env_ch%d.hdr" % c_idx,
		"res://art/env/cathedral_hdri_1k.hdr",
	])
	for hp in candidates:
		if _env_hdr_cache.has(hp):
			return _env_hdr_cache[hp] as Texture2D
		var tex: Texture2D = null
		if ResourceLoader.exists(hp):
			tex = ResourceLoader.load(hp) as Texture2D
		elif FileAccess.file_exists(hp):
			var img := Image.load_from_file(ProjectSettings.globalize_path(hp))
			if img != null and not img.is_empty():
				img.generate_mipmaps()
				tex = ImageTexture.create_from_image(img)
		if tex != null:
			_env_hdr_cache[hp] = tex
			return tex
	return null

func _sync_chapter_pbr_textures(chap: int) -> void:
	var want_ch5_wf: bool = (chap == 5)
	var want_foundry_rock: bool = (chap >= 5)
	var has_fw: bool = want_ch5_wf and _asset_exists("res://art/pbr3d/foundry_wall_albedo.png")
	var has_ff: bool = want_ch5_wf and _asset_exists("res://art/pbr3d/foundry_floor_albedo.png")
	var has_frs: bool = want_foundry_rock and (
		ResourceLoader.exists("res://art/pbr3d/foundry_rock_skirt_albedo.png")
		and ResourceLoader.exists("res://art/pbr3d/foundry_rock_skirt_normal.png")
		and ResourceLoader.exists("res://art/pbr3d/foundry_rock_skirt_orm.png")
	)
	var restore_map := {
		"wall_cathedral": "wall_cathedral",
		"trim_stone": "wall_cathedral",
		"wall_cap": "cliff_basalt",
		"cliff_basalt": "cliff_basalt",
		"floor_mid": "floor_mid",
		"floor_high": "floor_high",
		"floor_sunken": "floor_sunken",
		"fractured_floor": "floor_mid",
		"fractured_floor_high": "floor_high",
	}
	if has_fw or has_ff or has_frs:
		if has_fw:
			var has_fdn: bool = _asset_exists("res://art/pbr3d/foundry_stone_detail_normal.png")
			var fdn_tex: Texture2D = _load_pbr_tex("res://art/pbr3d/foundry_stone_detail_normal.png", false) if has_fdn else null
			for wk in ["wall_cathedral", "trim_stone", "wall_cap"]:
				var wm: ShaderMaterial = _mats.get(wk) as ShaderMaterial
				if wm != null:
					wm.set_shader_parameter("albedo_tex", _load_pbr_tex("res://art/pbr3d/foundry_wall_albedo.png", true))
					wm.set_shader_parameter("normal_tex", _load_pbr_tex("res://art/pbr3d/foundry_wall_normal.png", false))
					wm.set_shader_parameter("orm_tex", _load_pbr_tex("res://art/pbr3d/foundry_wall_orm.png", false))
					if wk in ["wall_cathedral", "trim_stone"]:
						wm.set_shader_parameter("detail_normal_tex", fdn_tex)
						wm.set_shader_parameter("has_detail_normal", has_fdn and fdn_tex != null)
					else:
						wm.set_shader_parameter("detail_normal_tex", null)
						wm.set_shader_parameter("has_detail_normal", false)
		elif _foundry_pbr_bound and not want_ch5_wf:
			for wk_r in ["wall_cathedral", "trim_stone", "wall_cap"]:
				var wm_r: ShaderMaterial = _mats.get(wk_r) as ShaderMaterial
				if wm_r != null:
					var bnw: String = str(restore_map[wk_r])
					wm_r.set_shader_parameter("albedo_tex", _load_pbr_tex("res://art/pbr3d/%s_albedo.png" % bnw, true))
					wm_r.set_shader_parameter("normal_tex", _load_pbr_tex("res://art/pbr3d/%s_normal.png" % bnw, false))
					wm_r.set_shader_parameter("orm_tex", _load_pbr_tex("res://art/pbr3d/%s_orm.png" % bnw, false))
					if wk_r in ["wall_cathedral", "trim_stone"]:
						wm_r.set_shader_parameter("detail_normal_tex", null)
						wm_r.set_shader_parameter("has_detail_normal", false)
		if has_ff:
			for fk in ["floor_mid", "floor_high", "floor_sunken", "fractured_floor", "fractured_floor_high"]:
				var fm: ShaderMaterial = _mats.get(fk) as ShaderMaterial
				if fm != null:
					fm.set_shader_parameter("albedo_tex", _load_pbr_tex("res://art/pbr3d/foundry_floor_albedo.png", true))
					fm.set_shader_parameter("normal_tex", _load_pbr_tex("res://art/pbr3d/foundry_floor_normal.png", false))
					fm.set_shader_parameter("orm_tex", _load_pbr_tex("res://art/pbr3d/foundry_floor_orm.png", false))
		elif _foundry_pbr_bound and not want_ch5_wf:
			for fk_r in ["floor_mid", "floor_high", "floor_sunken", "fractured_floor", "fractured_floor_high"]:
				var fm_r: ShaderMaterial = _mats.get(fk_r) as ShaderMaterial
				if fm_r != null:
					var bnf: String = str(restore_map[fk_r])
					fm_r.set_shader_parameter("albedo_tex", _load_pbr_tex("res://art/pbr3d/%s_albedo.png" % bnf, true))
					fm_r.set_shader_parameter("normal_tex", _load_pbr_tex("res://art/pbr3d/%s_normal.png" % bnf, false))
					fm_r.set_shader_parameter("orm_tex", _load_pbr_tex("res://art/pbr3d/%s_orm.png" % bnf, false))
		if has_frs:
			var cbm: ShaderMaterial = _mats.get("cliff_basalt") as ShaderMaterial
			if cbm != null:
				cbm.set_shader_parameter("albedo_tex", _load_pbr_tex("res://art/pbr3d/foundry_rock_skirt_albedo.png", true))
				cbm.set_shader_parameter("normal_tex", _load_pbr_tex("res://art/pbr3d/foundry_rock_skirt_normal.png", false))
				cbm.set_shader_parameter("orm_tex", _load_pbr_tex("res://art/pbr3d/foundry_rock_skirt_orm.png", false))
		_foundry_pbr_bound = true
		return
	if _foundry_pbr_bound:
		for mk in restore_map.keys():
			var sm: ShaderMaterial = _mats.get(mk) as ShaderMaterial
			if sm != null:
				var bn: String = str(restore_map[mk])
				sm.set_shader_parameter("albedo_tex", _load_pbr_tex("res://art/pbr3d/%s_albedo.png" % bn, true))
				sm.set_shader_parameter("normal_tex", _load_pbr_tex("res://art/pbr3d/%s_normal.png" % bn, false))
				sm.set_shader_parameter("orm_tex", _load_pbr_tex("res://art/pbr3d/%s_orm.png" % bn, false))
				if mk in ["wall_cathedral", "trim_stone"]:
					sm.set_shader_parameter("detail_normal_tex", null)
					sm.set_shader_parameter("has_detail_normal", false)
		_foundry_pbr_bound = false

func _sync_world_visual_uniforms(chap_override: int = -1) -> void:
	var chap: int = chap_override if chap_override > 0 else _current_chapter()
	var gi_tex: Texture2D = _get_gi_texture()
	var hist_tex: Texture2D = _get_history_texture()
	var gobo_tex: Texture2D = _get_gobo_tex()
	var is_perf: bool = (atmosphere_preset == "PERFORMANCE")
	var micro_str: float = 0.42 if atmosphere_preset == "CINEMATIC" else (0.28 if atmosphere_preset == "CRISP" else 0.0)
	var kd: Vector3 = _get_key_light_dir()
	var g_weights := Vector4(0.0, 1.0, 0.0, 0.0)
	var g_str: float = 0.28
	var g_scale: float = 0.060
	var g_scroll := Vector2(0.003, 0.002)
	match chap:
		2:
			g_weights = Vector4(0.526, 0.474, 0.0, 0.0) # R*0.20 + G*0.18 normalized ratio at gobo_strength=0.22
			g_str = 0.22
			g_scale = 0.062
			g_scroll = Vector2(0.004, 0.002)
		3:
			g_weights = Vector4(0.0, 0.0, 1.0, 0.0) # Caustics
			g_str = 0.34
			g_scale = 0.075
			g_scroll = Vector2(0.032, 0.022)
		4:
			g_weights = Vector4(0.0, 0.0, 0.0, 1.0) # Catacomb lattice
			g_str = 0.26
			g_scale = 0.068
			g_scroll = Vector2(0.005, 0.004)
		5:
			g_weights = Vector4(1.0, 0.0, 0.0, 0.0) # Foundry overhead grating
			g_str = 0.38
			g_scale = 0.060
			g_scroll = Vector2(0.008, 0.004)
		_:
			g_weights = Vector4(0.0, 1.0, 0.0, 0.0) # Ch. 1/6 Gothic ribbed vault
			g_str = 0.28
			g_scale = 0.060
			g_scroll = Vector2(0.003, 0.002)
	if is_perf or gobo_tex == null:
		g_str = 0.0
		if gobo_tex == null:
			g_weights = Vector4.ZERO

	var m_wcap: ShaderMaterial = _mats.get("wall_cap") as ShaderMaterial
	var map_sz_3d := Vector2(float(maxi(1, _fov_w)) * TILE_3D, float(maxi(1, _fov_h)) * TILE_3D)
	var is_foundry: bool = (chap >= 5) if chap_override > 0 else (
		chap >= 5 or (m != null and is_instance_valid(m) and m.has_method("is_foundry_chapter") and bool(m.call("is_foundry_chapter")))
	)
	var gi_world_str: float = 1.15 if is_foundry else 1.0
	var caust_str: float = 0.92 if (is_foundry and not is_perf) else 0.0
	var gantry_str: float = 0.52 if is_foundry else 0.0
	var g0: Vector4 = _cat_gantry_0 if is_foundry else Vector4.ZERO
	var g1: Vector4 = _cat_gantry_1 if is_foundry else Vector4.ZERO
	for sm in _world_shader_mats:
		sm.set_shader_parameter("map_size_3d", map_sz_3d)
		if gi_tex != null:
			sm.set_shader_parameter("gi_tex", gi_tex)
			sm.set_shader_parameter("gi_strength", gi_world_str)
		else:
			sm.set_shader_parameter("gi_strength", 0.0)
		if hist_tex != null:
			sm.set_shader_parameter("history_tex", hist_tex)
			sm.set_shader_parameter("history_strength", 1.0)
		else:
			sm.set_shader_parameter("history_strength", 0.0)
		if gobo_tex != null:
			sm.set_shader_parameter("gobo_tex", gobo_tex)
		sm.set_shader_parameter("gobo_weights", Vector4.ZERO if sm == m_wcap else g_weights)
		sm.set_shader_parameter("gobo_strength", 0.0 if sm == m_wcap else g_str)
		sm.set_shader_parameter("gobo_scale", g_scale)
		sm.set_shader_parameter("gobo_scroll", g_scroll)
		sm.set_shader_parameter("micro_shadow_strength", 0.0 if sm == m_wcap else micro_str)
		sm.set_shader_parameter("key_light_dir", kd)
		if sm.shader != null and sm.shader.resource_path.ends_with("diorama_3d_world.gdshader"):
			sm.set_shader_parameter("cauldron_caustics_strength", caust_str)
			sm.set_shader_parameter("water_caustic_max_y", 0.65)
			sm.set_shader_parameter("lava_caustic_max_y", -0.25)
			sm.set_shader_parameter("gantry_shadow_0", g0)
			sm.set_shader_parameter("gantry_shadow_1", g1)
			sm.set_shader_parameter("gantry_shadow_strength", gantry_str)

	var va_v: Variant = _cat_data.get("vault_arch_mats")
	if va_v is Array:
		var f_mode_va: float = 1.0 if is_foundry else 0.0
		var gi_arch_str: float = 1.05 if is_foundry else 0.85
		for vam_item in va_v as Array:
			if vam_item is ShaderMaterial and is_instance_valid(vam_item):
				var vam := vam_item as ShaderMaterial
				vam.set_shader_parameter("map_size_3d", map_sz_3d)
				vam.set_shader_parameter("foundry_mode", f_mode_va)
				vam.set_shader_parameter("fade_radius", 3.4)
				if gi_tex != null:
					vam.set_shader_parameter("gi_tex", gi_tex)
					vam.set_shader_parameter("gi_strength", gi_arch_str)
				else:
					vam.set_shader_parameter("gi_tex", null)
					vam.set_shader_parameter("gi_strength", 0.0)

	var pc_v: Variant = _cat_data.get("parallax_chains_mmi")
	if is_instance_valid(pc_v) and pc_v is Node3D:
		(pc_v as Node3D).visible = not is_perf
	if is_instance_valid(level_root):
		var smk_v := level_root.get_node_or_null("AbyssBackdrop3D/FoundryAbyssSmokeStrataMI") as Node3D
		if smk_v != null:
			smk_v.visible = not is_perf
	var m_abyss_u: ShaderMaterial = _mats.get("abyss") as ShaderMaterial
	if m_abyss_u != null:
		m_abyss_u.set_shader_parameter("low_quality", is_perf)

	var m_peri_u: ShaderMaterial = _mats.get("_fmat_fp_perimeter_wall") as ShaderMaterial
	if m_peri_u != null and is_instance_valid(m_peri_u):
		m_peri_u.set_shader_parameter("map_size_3d", map_sz_3d)
		m_peri_u.set_shader_parameter("fov_tex", _fov_tex)
		if gi_tex != null:
			m_peri_u.set_shader_parameter("gi_tex", gi_tex)
			m_peri_u.set_shader_parameter("gi_strength", 0.24)
		else:
			m_peri_u.set_shader_parameter("gi_tex", null)
			m_peri_u.set_shader_parameter("gi_strength", 0.0)
		m_peri_u.set_shader_parameter("bellows_pulse", _bellows_pulse)
		m_peri_u.set_shader_parameter("pan_reveal", 1.0)
		m_peri_u.set_shader_parameter("cutaway_enabled", 0.0)
		if gobo_tex != null:
			m_peri_u.set_shader_parameter("gobo_tex", gobo_tex)
		if hist_tex != null:
			m_peri_u.set_shader_parameter("history_tex", hist_tex)

	var m_water: ShaderMaterial = _mats.get("water") as ShaderMaterial
	if m_water != null:
		m_water.set_shader_parameter("map_size_3d", map_sz_3d)
		if gi_tex != null:
			m_water.set_shader_parameter("gi_tex", gi_tex)
			m_water.set_shader_parameter("gi_strength", 0.90)
		else:
			m_water.set_shader_parameter("gi_strength", 0.0)
	var m_water_e_u: ShaderMaterial = _mats.get("water_electrified") as ShaderMaterial
	if m_water_e_u != null:
		m_water_e_u.set_shader_parameter("map_size_3d", map_sz_3d)

func _apply_gi_to_character_mat(mat: Material, gi_tex: Texture2D, map_sz_3d: Vector2) -> void:
	if not (mat is ShaderMaterial):
		return
	var sm := mat as ShaderMaterial
	if sm.shader == null or not sm.shader.resource_path.contains("diorama_3d_character"):
		return
	sm.set_shader_parameter("map_size_3d", map_sz_3d)
	if gi_tex != null:
		var is_foundry_ch: bool = (_current_chapter() >= 5) or (m != null and is_instance_valid(m) and m.has_method("is_foundry_chapter") and bool(m.call("is_foundry_chapter")))
		sm.set_shader_parameter("gi_tex", gi_tex)
		sm.set_shader_parameter("gi_rim_strength", 0.92 if is_foundry_ch else 0.85)
	else:
		sm.set_shader_parameter("gi_tex", null)
		sm.set_shader_parameter("gi_rim_strength", 0.0)

func _bind_character_gi_for_rig(rig: Node, rig_root_n: Node3D) -> void:
	var gi_tex: Texture2D = _get_gi_texture()
	var map_sz_3d := Vector2(float(maxi(1, _fov_w)) * TILE_3D, float(maxi(1, _fov_h)) * TILE_3D)
	if rig != null and is_instance_valid(rig):
		var hm: Variant = rig.get("_hero_shader_mats")
		if hm is Array:
			for m_item in (hm as Array):
				if m_item is Material:
					_apply_gi_to_character_mat(m_item as Material, gi_tex, map_sz_3d)
	if rig_root_n != null and is_instance_valid(rig_root_n):
		var stk: Array[Node] = [rig_root_n]
		while not stk.is_empty():
			var cur: Node = stk.pop_back()
			if cur is MeshInstance3D:
				var mi := cur as MeshInstance3D
				if mi.material_override != null:
					_apply_gi_to_character_mat(mi.material_override, gi_tex, map_sz_3d)
				if mi.mesh != null:
					for si in range(mi.mesh.get_surface_count()):
						_apply_gi_to_character_mat(mi.get_active_material(si), gi_tex, map_sz_3d)
			for ch in cur.get_children():
				stk.append(ch)

func _rebind_gi_on_grounded_tree(root_n: Node, gi_tex: Texture2D, map_sz_3d: Vector2) -> void:
	if root_n == null or not is_instance_valid(root_n):
		return
	var stk: Array[Node] = [root_n]
	while not stk.is_empty():
		var cur: Node = stk.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.material_override is ShaderMaterial and (mi.material_override as ShaderMaterial).get_meta("_d3_grounded", false):
				var sm_o := mi.material_override as ShaderMaterial
				sm_o.set_shader_parameter("map_size_3d", map_sz_3d)
				if gi_tex != null:
					sm_o.set_shader_parameter("gi_tex", gi_tex)
					sm_o.set_shader_parameter("gi_strength", 0.85)
				else:
					sm_o.set_shader_parameter("gi_tex", null)
					sm_o.set_shader_parameter("gi_strength", 0.0)
			elif mi.mesh != null:
				for si in range(mi.mesh.get_surface_count()):
					var m_s: Material = mi.get_surface_override_material(si)
					if m_s is ShaderMaterial and (m_s as ShaderMaterial).get_meta("_d3_grounded", false):
						var sm_s := m_s as ShaderMaterial
						sm_s.set_shader_parameter("map_size_3d", map_sz_3d)
						if gi_tex != null:
							sm_s.set_shader_parameter("gi_tex", gi_tex)
							sm_s.set_shader_parameter("gi_strength", 0.85)
						else:
							sm_s.set_shader_parameter("gi_tex", null)
							sm_s.set_shader_parameter("gi_strength", 0.0)
		for ch in cur.get_children():
			stk.append(ch)

func _rebind_gi_on_mounted_actors_and_props(force: bool = false) -> void:
	var gi_tex: Texture2D = _get_gi_texture()
	if not force and gi_tex == _last_bound_gi_tex:
		return
	_last_bound_gi_tex = gi_tex
	var map_sz_3d := Vector2(float(maxi(1, _fov_w)) * TILE_3D, float(maxi(1, _fov_h)) * TILE_3D)
	for eid in _mounted_actors.keys():
		var md: Dictionary = _mounted_actors[eid]
		_bind_character_gi_for_rig(md.get("rig3d") as Node, md.get("rig_root") as Node3D)
	if _oil_cask_merged_mat is ShaderMaterial and gi_tex != null:
		(_oil_cask_merged_mat as ShaderMaterial).set_shader_parameter("map_size_3d", map_sz_3d)
		(_oil_cask_merged_mat as ShaderMaterial).set_shader_parameter("gi_tex", gi_tex)
		(_oil_cask_merged_mat as ShaderMaterial).set_shader_parameter("gi_strength", 0.85)
	for mv_fg in _mats.values():
		if mv_fg is ShaderMaterial and (mv_fg as ShaderMaterial).has_meta("_d3_foundry_gi_str"):
			var sm_fg := mv_fg as ShaderMaterial
			sm_fg.set_shader_parameter("map_size_3d", map_sz_3d)
			if gi_tex != null:
				sm_fg.set_shader_parameter("gi_tex", gi_tex)
				sm_fg.set_shader_parameter("gi_strength", float(sm_fg.get_meta("_d3_foundry_gi_str")))
			else:
				sm_fg.set_shader_parameter("gi_tex", null)
				sm_fg.set_shader_parameter("gi_strength", 0.0)
	if _mats.get("_fmat_fp_perimeter_wall") is ShaderMaterial:
		var sm_peri_gi := _mats["_fmat_fp_perimeter_wall"] as ShaderMaterial
		sm_peri_gi.set_shader_parameter("map_size_3d", map_sz_3d)
		if gi_tex != null:
			sm_peri_gi.set_shader_parameter("gi_tex", gi_tex)
			sm_peri_gi.set_shader_parameter("gi_strength", 0.24)
		else:
			sm_peri_gi.set_shader_parameter("gi_tex", null)
			sm_peri_gi.set_shader_parameter("gi_strength", 0.0)
	_rebind_gi_on_grounded_tree(clutter_root, gi_tex, map_sz_3d)
	_rebind_gi_on_grounded_tree(props_root, gi_tex, map_sz_3d)

func _is_world_point_occluded_from_cam(target_3d: Vector3) -> bool:
	if cam3d == null or not is_instance_valid(cam3d) or m == null:
		return false
	var cam_p: Vector3 = cam3d.global_position
	var delta_p: Vector3 = target_3d - cam_p
	var d_tot: float = delta_p.length()
	if d_tot < 1.2:
		return false
	var steps: int = clampi(int(ceil(d_tot / 0.85)), 6, 22)
	var wtop_map: Dictionary = _level_data.get("wall_top_y_map", {}) as Dictionary
	var last_tp := Vector2i(-999, -999)
	for si in range(1, steps):
		var t: float = lerpf(0.08, 0.92, float(si) / float(steps))
		var pt: Vector3 = cam_p + delta_p * t
		var tp := Vector2i(int(floor(pt.x / TILE_3D)), int(floor(pt.z / TILE_3D)))
		if tp == last_tp:
			continue
		last_tp = tp
		if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
			continue
		if m.doors.has(tp) and bool(m.doors[tp].get("open", false)):
			continue
		if m.walls.has(tp):
			var wtop: float = Builder.elev_to_y(int(m.elevation.get(tp, 1))) + Builder.WALL_H
			if wtop_map.has(tp):
				wtop = (wtop_map[tp] as Vector3).y
			if pt.y < wtop - 0.15:
				return true
		elif not m.chasms.has(tp):
			var fy: float = Builder.elev_to_y(int(m.elevation.get(tp, 1)))
			if pt.y < fy - 0.32:
				return true
	return false

func _update_floor_reflection_probe() -> void:
	if _reflection_probe == null or not is_instance_valid(_reflection_probe) or m == null:
		return
	var mw: float = float(maxi(1, m.map_w)) * TILE_3D
	var mh: float = float(maxi(1, m.map_h)) * TILE_3D
	_reflection_probe.position = Vector3(mw * 0.5, 4.0, mh * 0.5)
	_reflection_probe.size = Vector3(mw + 8.0, 20.0, mh + 8.0)
	_reflection_probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
	_reflection_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	var is_foundry: bool = (_current_chapter() >= 5)
	if _foundry_aqueduct_probe != null and is_instance_valid(_foundry_aqueduct_probe):
		_foundry_aqueduct_probe.visible = is_foundry
		if is_foundry:
			var wet_sum := Vector2.ZERO
			var wet_n: int = 0
			for sk in m.surfaces.keys():
				if str(m.surfaces[sk]) == "WET" and sk is Vector2i:
					var wt: Vector2i = sk as Vector2i
					wet_sum += Vector2((float(wt.x) + 0.5) * TILE_3D, (float(wt.y) + 0.5) * TILE_3D)
					wet_n += 1
			var aq_ctr: Vector3 = Vector3(wet_sum.x / float(wet_n), 3.0, wet_sum.y / float(wet_n)) if wet_n > 0 else Vector3(mw * 0.56, 3.0, mh * 0.44)
			_foundry_aqueduct_probe.position = aq_ctr
			_foundry_aqueduct_probe.size = Vector3(24.0, 14.0, 26.0)
			_foundry_aqueduct_probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
			_foundry_aqueduct_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	if _foundry_overlook_probe != null and is_instance_valid(_foundry_overlook_probe):
		_foundry_overlook_probe.visible = is_foundry
		if is_foundry:
			_foundry_overlook_probe.position = Vector3(mw * 0.50, 5.5, mh * 0.18)
			_foundry_overlook_probe.size = Vector3(mw * 0.85, 16.0, 20.0)
			_foundry_overlook_probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
			_foundry_overlook_probe.update_mode = ReflectionProbe.UPDATE_ONCE

func _load_optional_vfx_tex(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		return ResourceLoader.load(res_path) as Texture2D
	if FileAccess.file_exists(res_path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(res_path))
		if img != null and not img.is_empty():
			if img.get_format() != Image.FORMAT_RGBA8 and img.get_format() != Image.FORMAT_RGB8:
				img.convert(Image.FORMAT_RGBA8)
			img.generate_mipmaps()
			return ImageTexture.create_from_image(img)
	return null

func _get_flipbook_6way_maps(kind: String) -> Dictionary:
	if _flipbook_6way_cache.has(kind):
		return _flipbook_6way_cache[kind] as Dictionary
	var base: String = ""
	match kind:
		"SMOKE":
			if bool(_flipbook_is_6x6.get("SMOKE", _asset_exists("res://art/vfx/vfx_smoke_plume_6x6.png"))):
				base = "res://art/vfx/vfx_smoke_plume_6x6"
		"BLAST_SMOKE":
			base = "res://art/vfx/vfx_blast_smoke_6x6"
		"SHOCK_DUST":
			if bool(_flipbook_is_6x6.get("SHOCK_DUST", _asset_exists("res://art/vfx/vfx_shock_dust_6x6.png"))):
				base = "res://art/vfx/vfx_shock_dust_6x6"
	var out: Dictionary = {"lpos": null, "lneg": null}
	if base != "":
		var lp_p: String = base + "_lpos.png"
		var ln_p: String = base + "_lneg.png"
		if _asset_exists(lp_p) and _asset_exists(ln_p):
			out["lpos"] = _load_optional_vfx_tex(lp_p)
			out["lneg"] = _load_optional_vfx_tex(ln_p)
	_flipbook_6way_cache[kind] = out
	return out

func _bind_6way_smoke_params(mat: ShaderMaterial, kind: String) -> void:
	if mat == null:
		return
	var map_sz_3d := Vector2(float(maxi(1, _fov_w)) * TILE_3D, float(maxi(1, _fov_h)) * TILE_3D)
	mat.set_shader_parameter("map_size_3d", map_sz_3d)
	var gi_tex: Texture2D = _get_gi_texture()
	if gi_tex != null:
		mat.set_shader_parameter("gi_tex", gi_tex)
		mat.set_shader_parameter("gi_smoke_strength", 0.65)
	else:
		mat.set_shader_parameter("gi_smoke_strength", 0.0)
	var maps: Dictionary = _get_flipbook_6way_maps(kind)
	var lpos: Texture2D = maps.get("lpos") as Texture2D
	var lneg: Texture2D = maps.get("lneg") as Texture2D
	if lpos != null and lneg != null:
		mat.set_shader_parameter("light_pos_tex", lpos)
		mat.set_shader_parameter("light_neg_tex", lneg)
		mat.set_shader_parameter("use_6way_light", true)
		mat.set_shader_parameter("smoke_key_dir", _get_key_light_dir())
		mat.set_shader_parameter("smoke_key_col", key_light.light_color if key_light != null else Color(0.72, 0.84, 1.0))
	else:
		mat.set_shader_parameter("use_6way_light", false)

func _get_music_beat_phase() -> float:
	if m == null or m.sfx == null:
		return -1.0
	if not bool(m.sfx.music_enabled):
		return -1.0
	var md: Variant = m.sfx.music_director
	if md != null and is_instance_valid(md) and md.has_method("is_playing") and bool(md.call("is_playing")) and md.has_method("get_beat_phase"):
		return clampf(float(md.call("get_beat_phase")), 0.0, 1.0)
	return -1.0

func set_impact_flash_enabled(on: bool) -> void:
	impact_flash_enabled = on
	if not on:
		_impact_flash_t = 0.0
		_impact_flash_strength = 0.0
		if m != null and m.vig_mat != null:
			m.vig_mat.set_shader_parameter("impact_flash", 0.0)

func set_fore_frame_enabled(on: bool) -> void:
	fore_frame_enabled = on
	_update_fore_frame_visibility()

func trigger_pre_impact_dip(dur_sec: float = 0.016) -> void:
	if m != null and bool(m.get("reduced_motion_enabled")):
		return
	_pre_impact_dip_dur = maxf(0.008, dur_sec)
	_pre_impact_dip_t = _pre_impact_dip_dur
	if m != null and m.vig_mat != null:
		m.vig_mat.set_shader_parameter("pre_impact_dip", 1.0)

func get_visual_fatigue_level() -> float:
	return _visual_fatigue

func reset_visual_neuro_state() -> void:
	_cam_spring_pos_3d = Vector3.ZERO
	_cam_spring_vel_3d = Vector3.ZERO
	_cam_platform_dist = 0.0
	_cam_platform_pitch = 0.0
	_pre_impact_dip_t = 0.0
	_visual_fatigue = 0.0
	_last_flash_ms = -1
	_action_focus_env = 0.0
	_hero_uv_smooth = Vector2(0.5, 0.5)
	_threat_arc_dir_smooth = Vector2.ZERO
	_threat_arc_amt_smooth = 0.0
	_impact_flash_t = 0.0
	_impact_flash_strength = 0.0
	if m != null and m.vig_mat != null:
		m.vig_mat.set_shader_parameter("impact_flash", 0.0)
		m.vig_mat.set_shader_parameter("pre_impact_dip", 0.0)
		m.vig_mat.set_shader_parameter("action_focus", 0.0)
		m.vig_mat.set_shader_parameter("hero_uv", Vector2(0.5, 0.5))
		m.vig_mat.set_shader_parameter("threat_arc_dir", Vector2.ZERO)
		m.vig_mat.set_shader_parameter("threat_arc_amt", 0.0)

func trigger_impact_flash(strength: float = 1.0, zoom_punch: float = 0.075) -> void:
	var rm_on: bool = (m != null and bool(m.get("reduced_motion_enabled")))
	if impact_flash_enabled:
		var now_ms: int = Time.get_ticks_msec()
		if _last_flash_ms >= 0 and now_ms > _last_flash_ms:
			var dt_wall: float = float(now_ms - _last_flash_ms) * 0.001
			if dt_wall > 0.05:
				_visual_fatigue *= exp(-dt_wall / 20.0)
				if _visual_fatigue < 0.002:
					_visual_fatigue = 0.0
		_last_flash_ms = now_ms
		var eff_fat: float = clampf((_visual_fatigue - 0.25) / 0.75, 0.0, 1.0)
		var fat_scale: float = lerpf(1.0, 0.60, eff_fat)
		var rm_scale: float = 0.45 if rm_on else 1.0
		_impact_flash_dur = 0.033
		_impact_flash_t = _impact_flash_dur
		_impact_flash_strength = clampf(strength * fat_scale * rm_scale, 0.0, 1.0)
		if m != null and m.vig_mat != null:
			m.vig_mat.set_shader_parameter("impact_flash", _impact_flash_strength)
		_visual_fatigue = clampf(_visual_fatigue + 0.22 * clampf(strength, 0.0, 1.0), 0.0, 1.0)
	if zoom_punch > 0.001:
		var zp_scale: float = 0.30 if rm_on else 1.0
		_zoom_punch_dur = 0.160
		_zoom_punch_t = _zoom_punch_dur
		_zoom_punch_amt = clampf(zoom_punch * zp_scale, 0.0, 0.14)

# ==============================================================================
# Foundry Wow-Factor (All 24) Public Hooks & VFX3D Bridge (CONTRACT.md Section 5)
# ==============================================================================

func get_wow_vfx() -> FoundryWowVFX3DScript:
	return wow_vfx

func _ensure_wow_vfx() -> FoundryWowVFX3DScript:
	if is_instance_valid(wow_vfx) and wow_vfx is Node:
		return wow_vfx
	var existing: Node = get_node_or_null("FoundryWowVFX3D")
	if is_instance_valid(existing) and existing is FoundryWowVFX3DScript:
		wow_vfx = existing as FoundryWowVFX3DScript
		return wow_vfx
	var vfx_n: FoundryWowVFX3DScript = FoundryWowVFX3DScript.new()
	vfx_n.name = "FoundryWowVFX3D"
	add_child(vfx_n)
	wow_vfx = vfx_n
	return wow_vfx

func _reset_wow_state() -> void:
	_wow_wheel_speed_mult = 1.0
	_wow_victory_active = false
	_wow_brazier_flare_t = 0.0
	_wow_brazier_flare_dur = 0.0
	_wow_plate_sunk.clear()
	_wow_plate_offset.clear()
	_wow_plate_base_y.clear()
	_wow_bellows_slams.clear()
	_wow_bellows_slam_start_x.clear()
	if _wow_brazier_flare_applied:
		_wow_brazier_flare_applied = false
		_apply_wow_brazier_flare_mat(0.0)
	reset_visual_neuro_state()

func _notify_wow_diorama_built() -> void:
	if m == null or not is_instance_valid(m):
		return
	var wd_v: Variant = _level_data.get("wow_data", {})
	var wd: Dictionary = (wd_v as Dictionary) if (wd_v is Dictionary) else {}
	var is_foundry: bool = bool(wd.get("is_foundry", false))
	var vfx_n: FoundryWowVFX3DScript = _ensure_wow_vfx()
	if is_instance_valid(vfx_n) and vfx_n is Node:
		vfx_n.setup(self, m, wd, is_foundry)
	var w: Variant = m.get("wow")
	if w != null and w.has_method("on_diorama_built"):
		w.call("on_diorama_built", wd)
	_notify_living_diorama_built(is_foundry)
	_cache_campaign4_overlook_refs(is_foundry)

func _step_wow_vfx_3d(delta: float, hero_3d: Vector3) -> void:
	if not (is_instance_valid(wow_vfx) and wow_vfx is Node) or m == null:
		return
	var pe_v: Variant = m.get("player_ent")
	var pe_d: Dictionary = (pe_v as Dictionary) if (pe_v is Dictionary) else {}
	var p_hz: float = maxf(0.0, float(pe_d.get("height_z", 0.0)))
	var player_world_3d := Vector3(hero_3d.x, hero_3d.y + p_hz, hero_3d.z)
	var p_vel_v: Variant = pe_d.get("vel", Vector2.ZERO)
	var p_spd: float = (p_vel_v as Vector2).length() if (p_vel_v is Vector2) else 0.0
	var p_dashing: bool = bool(pe_d.get("dashing", false)) or bool(pe_d.get("is_dashing", false))
	var p_rig_v: Variant = pe_d.get("rig3d")
	if not (is_instance_valid(p_rig_v) and p_rig_v is Node):
		var p_eid: String = str(pe_d.get("id", ""))
		if p_eid != "" and _mounted_actors.has(p_eid):
			var md_p_v: Variant = _mounted_actors[p_eid]
			if md_p_v is Dictionary:
				p_rig_v = (md_p_v as Dictionary).get("rig3d")
	var tempered_on: bool = false
	var tempered_pos := Vector3.ZERO
	if is_instance_valid(p_rig_v) and p_rig_v is Node:
		var p_rig_n := p_rig_v as Node
		if not p_dashing:
			var dt_rig_v: Variant = p_rig_n.get("dash_timer")
			if (dt_rig_v is float or dt_rig_v is int) and float(dt_rig_v) > 0.0:
				p_dashing = true
		if p_rig_n.has_method("is_tempered_weapon_active") and bool(p_rig_n.call("is_tempered_weapon_active")):
			if p_rig_n.has_method("get_tempered_head_world_pos"):
				var tp_v: Variant = p_rig_n.call("get_tempered_head_world_pos")
				if tp_v is Vector3 and (tp_v as Vector3).is_finite():
					tempered_on = true
					tempered_pos = tp_v as Vector3
	if wow_vfx.has_method("set_tempered_maul_emitter"):
		wow_vfx.call("set_tempered_maul_emitter", tempered_on, tempered_pos)
	var player_fast: bool = (p_spd > 170.0) or p_dashing
	var is_perf_mode: bool = (atmosphere_preset == "PERFORMANCE")
	wow_vfx.step(delta, player_world_3d, player_fast, is_perf_mode)

func _release_cathedral_vault_arch_gi() -> void:
	var va_v: Variant = _cat_data.get("vault_arch_mats")
	if va_v is Array:
		for vam_item in va_v as Array:
			if vam_item is ShaderMaterial and is_instance_valid(vam_item):
				var vam := vam_item as ShaderMaterial
				vam.set_shader_parameter("gi_tex", null)
				vam.set_shader_parameter("gi_strength", 0.0)

func _clear_cathedral_data() -> void:
	_release_cathedral_vault_arch_gi()
	_cat_data.clear()
	_exit_iris_open = 0.0
	_exit_iris_override = -1.0
	_exit_iris_applied = -1.0
	_exit_iris_open_sfx_played = false
	_cat_gantry_0 = Vector4.ZERO
	_cat_gantry_1 = Vector4.ZERO
	if is_instance_valid(wow_vfx) and wow_vfx is Node:
		if wow_vfx.has_method("set_smokestack_tips"):
			wow_vfx.call("set_smokestack_tips", [])
		if wow_vfx.has_method("set_tempered_maul_emitter"):
			wow_vfx.call("set_tempered_maul_emitter", false, Vector3.ZERO)

func _ingest_cathedral_data() -> void:
	_release_cathedral_vault_arch_gi()
	var cd_v: Variant = _level_data.get("cathedral_data", {})
	_cat_data = (cd_v as Dictionary) if (cd_v is Dictionary) else {}
	_cat_gantry_0 = Vector4.ZERO
	_cat_gantry_1 = Vector4.ZERO
	var gs_v: Variant = _cat_data.get("gantry_shadows", [])
	if gs_v is Array:
		var gs_a: Array = gs_v as Array
		if gs_a.size() >= 1 and gs_a[0] is Vector4:
			_cat_gantry_0 = gs_a[0] as Vector4
		if gs_a.size() >= 2 and gs_a[1] is Vector4:
			_cat_gantry_1 = gs_a[1] as Vector4
	var tips_v: Variant = _cat_data.get("smokestack_tips", [])
	var tips_a: Array = (tips_v as Array) if (tips_v is Array) else []
	if is_instance_valid(wow_vfx) and wow_vfx is Node and wow_vfx.has_method("set_smokestack_tips"):
		wow_vfx.call("set_smokestack_tips", tips_a)
	_exit_iris_applied = -1.0
	var hero_init: Vector3 = _cam_focus_3d
	if m != null and is_instance_valid(m):
		var pe_iv: Variant = m.get("player_ent")
		if pe_iv is Dictionary:
			var hw2_v: Variant = (pe_iv as Dictionary).get("wpos")
			if hw2_v is Vector2:
				var hw2: Vector2 = hw2_v as Vector2
				hero_init = Vector3(hw2.x * SCALE_2D_TO_3D, sample_height_3d(hw2), hw2.y * SCALE_2D_TO_3D)
	var va_iv: Variant = _cat_data.get("vault_arch_mats")
	if va_iv is Array:
		for vam_iv in va_iv as Array:
			if vam_iv is ShaderMaterial and is_instance_valid(vam_iv):
				(vam_iv as ShaderMaterial).set_shader_parameter("hero_world_pos", hero_init)
	_sync_world_visual_uniforms()

func set_exit_iris_open(open_01: float, instant: bool = false) -> void:
	if not is_finite(open_01) or open_01 < 0.0:
		_exit_iris_override = -1.0
		if instant:
			_exit_iris_open = _get_exit_iris_target()
			_apply_exit_iris_visuals(_exit_iris_open, true)
		return
	var prev_open: float = _exit_iris_override if _exit_iris_override >= 0.0 else _exit_iris_open
	var clamped: float = clampf(open_01, 0.0, 1.0)
	_exit_iris_override = clamped
	if instant:
		_exit_iris_open = clamped
		_apply_exit_iris_visuals(_exit_iris_open, true)
	elif prev_open <= 0.05 and clamped > 0.05:
		_emit_exit_iris_open_sfx_once()

func get_exit_iris_open() -> float:
	return _exit_iris_open

func _get_exit_iris_target() -> float:
	if _exit_iris_override >= 0.0:
		return clampf(_exit_iris_override, 0.0, 1.0)
	if m == null or not is_instance_valid(m):
		return 0.0
	if m.has_method("is_exit_unsealed") and bool(m.call("is_exit_unsealed")):
		return 1.0
	var ann_v: Variant = m.get("exit_unsealed_announced")
	if ann_v is bool and bool(ann_v):
		return 1.0
	if m.has_method("get_living_overseers") and m.has_method("get_locked_seal_locks"):
		var ov_v: Variant = m.call("get_living_overseers")
		var lk_v: Variant = m.call("get_locked_seal_locks")
		if ov_v is Array and lk_v is Array and (ov_v as Array).is_empty() and (lk_v as Array).is_empty():
			return 1.0
	return 0.0

func _apply_exit_iris_visuals(open_01: float, force: bool = false) -> void:
	if not force and absf(open_01 - _exit_iris_applied) <= 0.0005:
		return
	_exit_iris_applied = open_01
	var blades_v: Variant = _cat_data.get("exit_blades_mmi")
	if is_instance_valid(blades_v) and blades_v is MultiMeshInstance3D:
		var blades_mmi := blades_v as MultiMeshInstance3D
		var mm: MultiMesh = blades_mmi.multimesh
		if mm != null and mm.instance_count >= 8:
			var offset := Vector3.ZERO
			var ec_v: Variant = _cat_data.get("exit_center")
			if ec_v is Vector3:
				var ec: Vector3 = ec_v as Vector3
				var mmi_pos: Vector3 = blades_mmi.global_position if blades_mmi.is_inside_tree() else blades_mmi.position
				if not blades_mmi.is_inside_tree():
					var par_n: Node = blades_mmi.get_parent()
					while par_n is Node3D:
						mmi_pos += (par_n as Node3D).position
						par_n = par_n.get_parent()
				if mmi_pos.distance_to(ec) > 0.5:
					offset = ec - mmi_pos
			for k in range(8):
				var a: float = float(k) * (PI * 0.25)
				mm.set_instance_transform(
					k,
					Transform3D(Basis(Vector3.UP, -a + open_01 * 0.92), offset + Vector3(0.68 * cos(a), 0.0, 0.68 * sin(a)))
				)
	var rune_col: Color = Color(0.863, 0.149, 0.149, 1.0).lerp(Color(0.204, 0.827, 0.600, 1.0), open_01) # #dc2626 -> #34d399
	var open_core_col: Color = Color("#34d399").lerp(Color("#f5b82e"), 0.42) # rich emerald-gold
	var core_col: Color = Color(0.918, 0.345, 0.047, 1.0).lerp(open_core_col, open_01) # #ea580c -> emerald-gold
	var rune_mat_v: Variant = _cat_data.get("exit_rune_mat")
	if rune_mat_v is ShaderMaterial and is_instance_valid(rune_mat_v):
		var rsm := rune_mat_v as ShaderMaterial
		rsm.set_shader_parameter("open_01", open_01)
		rsm.set_shader_parameter("rune_color", rune_col)
		rsm.set_shader_parameter("core_color", core_col)
	elif rune_mat_v is StandardMaterial3D and is_instance_valid(rune_mat_v):
		var rstd := rune_mat_v as StandardMaterial3D
		rstd.albedo_color = rune_col
		rstd.emission_enabled = true
		rstd.emission = rune_col
		rstd.emission_energy_multiplier = lerpf(1.35, 2.20, open_01)
	var core_mat_v: Variant = _cat_data.get("exit_core_mat")
	if core_mat_v is ShaderMaterial and is_instance_valid(core_mat_v):
		var csm := core_mat_v as ShaderMaterial
		csm.set_shader_parameter("open_01", open_01)
		csm.set_shader_parameter("core_color", core_col)
		csm.set_shader_parameter("rune_color", rune_col)
	elif core_mat_v is StandardMaterial3D and is_instance_valid(core_mat_v):
		var cstd := core_mat_v as StandardMaterial3D
		cstd.albedo_color = core_col
		cstd.emission_enabled = true
		cstd.emission = core_col
		cstd.emission_energy_multiplier = lerpf(1.10, 2.35, open_01)

func _step_cathedral_of_iron(delta: float) -> void:
	if _cat_data.is_empty():
		return
	var target_open: float = _get_exit_iris_target()
	if delta > 0.0:
		var prev_step_open: float = _exit_iris_open
		_exit_iris_open = move_toward(_exit_iris_open, target_open, delta * 1.4)
		if prev_step_open <= 0.05 and _exit_iris_open > 0.05 and _exit_iris_applied >= 0.0:
			_emit_exit_iris_open_sfx_once()
	elif _exit_iris_applied < 0.0 and _exit_iris_override < 0.0:
		_exit_iris_open = target_open
	_apply_exit_iris_visuals(_exit_iris_open, _exit_iris_applied < 0.0)
	var sway_v: Variant = _cat_data.get("abyss_sway_nodes")
	if sway_v is Array:
		var t_now: float = _time
		var c4_heat: float = _get_foundry_act_heat() if _c4_is_foundry else 0.0
		var c4_shudder: float = _get_c4_shudder_sway() * 0.14
		var c4_tremor_amp: float = (_abyss_titan_pulse_01 * lerpf(0.004, 0.016, c4_heat)) if _c4_is_foundry else 0.0
		for raw_sw in sway_v as Array:
			if not (raw_sw is Dictionary):
				continue
			var sw := raw_sw as Dictionary
			var sn: Variant = sw.get("node")
			if not (is_instance_valid(sn) and sn is Node3D):
				continue
			var sn3 := sn as Node3D
			var phase: float = float(sw.get("phase", 0.0))
			if sw.has("base_yaw"):
				sn3.rotation.y = float(sw.get("base_yaw", 0.0))
			var tremor_z: float = sin(t_now * 19.5 + phase * 3.1) * c4_tremor_amp
			var tremor_x: float = cos(t_now * 15.2 + phase * 2.3) * c4_tremor_amp * 0.65
			sn3.rotation.z = sin(t_now * 0.52 + phase) * 0.055 + tremor_z + c4_shudder
			sn3.rotation.x = cos(t_now * 0.37 + phase) * 0.025 + tremor_x + c4_shudder * 0.5
	var pc_v: Variant = _cat_data.get("parallax_chains_mmi")
	if is_instance_valid(pc_v) and pc_v is Node3D:
		var want_vis: bool = (atmosphere_preset != "PERFORMANCE")
		var pc3 := pc_v as Node3D
		if pc3.visible != want_vis:
			pc3.visible = want_vis
	if _outer_siege != null and is_instance_valid(_outer_siege) and _outer_siege.has_method("step"):
		var p_el_s: int = 4
		var p_zone_s: String = "OPEN_CALDERA"
		if m != null and is_instance_valid(m) and not m.player_ent.is_empty():
			var pgp_s: Vector2i = m.player_ent.get("pos", Vector2i(13, 5))
			p_el_s = int(m.elevation.get(pgp_s, 4))
			if m.has_method("resolve_audio_acoustic_zone"):
				p_zone_s = str(m.call("resolve_audio_acoustic_zone", pgp_s))
		_outer_siege.call("step", delta, p_el_s, p_zone_s)

func _get_wow_brazier_flare_weight() -> float:
	if _wow_brazier_flare_t <= 0.0 or _wow_brazier_flare_dur <= 0.001:
		return 0.0
	var elapsed: float = _wow_brazier_flare_dur - _wow_brazier_flare_t
	if elapsed < WOW_BRAZIER_FLARE_RISE:
		return lerpf(0.35, 1.0, clampf(elapsed / WOW_BRAZIER_FLARE_RISE, 0.0, 1.0))
	if elapsed < WOW_BRAZIER_FLARE_RISE + WOW_BRAZIER_FLARE_HOLD:
		var uh: float = (elapsed - WOW_BRAZIER_FLARE_RISE) / WOW_BRAZIER_FLARE_HOLD
		return 0.94 + 0.06 * cos(uh * TAU * 2.0)
	var fall_t: float = elapsed - (WOW_BRAZIER_FLARE_RISE + WOW_BRAZIER_FLARE_HOLD)
	var uf: float = clampf(1.0 - fall_t / maxf(0.10, WOW_BRAZIER_FLARE_FALL), 0.0, 1.0)
	return uf * uf

func _apply_wow_brazier_flare_mat(flare_w: float) -> void:
	var sm_v: Variant = _mats.get("fire_brazier")
	if sm_v is ShaderMaterial:
		var sm := sm_v as ShaderMaterial
		sm.set_shader_parameter("tint_color", Color(1.0, 0.94, 0.86).lerp(Color(1.0, 0.86, 0.42), flare_w))
		sm.set_shader_parameter("hdr_intensity", lerpf(0.94, 1.65, flare_w))

func _step_wow_brazier_flare(delta: float) -> void:
	if _wow_brazier_flare_t > 0.0:
		_wow_brazier_flare_t = maxf(0.0, _wow_brazier_flare_t - maxf(0.0, delta))
		var fw: float = _get_wow_brazier_flare_weight()
		if fw > 0.001:
			_wow_brazier_flare_applied = true
			_apply_wow_brazier_flare_mat(fw)
		elif _wow_brazier_flare_applied:
			_wow_brazier_flare_applied = false
			_apply_wow_brazier_flare_mat(0.0)
	elif _wow_brazier_flare_applied:
		_wow_brazier_flare_applied = false
		_apply_wow_brazier_flare_mat(0.0)

func _eval_wow_bellows_slam_rot(key: Vector2i, idle_rot_x: float) -> float:
	var st: float = float(_wow_bellows_slams.get(key, 0.0))
	var start_x: float = float(_wow_bellows_slam_start_x.get(key, 0.30))
	const SHUT_X: float = -0.05
	if st < WOW_BELLOWS_SLAM_DOWN_DUR:
		var ud: float = clampf(st / WOW_BELLOWS_SLAM_DOWN_DUR, 0.0, 1.0)
		return lerpf(start_x, SHUT_X, ud * ud * ud)
	var uu: float = clampf((st - WOW_BELLOWS_SLAM_DOWN_DUR) / WOW_BELLOWS_SLAM_UP_DUR, 0.0, 1.0)
	return lerpf(SHUT_X, idle_rot_x, 1.0 - pow(1.0 - uu, 3.0))

func _eval_wow_bellows_slam_pleat(key: Vector2i, idle_pleat_y: float) -> float:
	var st: float = float(_wow_bellows_slams.get(key, 0.0))
	var start_x: float = float(_wow_bellows_slam_start_x.get(key, 0.30))
	var start_py: float = lerpf(0.68, 1.18, clampf((start_x - 0.08) / 0.26, 0.0, 1.0))
	const SHUT_PY: float = 0.46
	if st < WOW_BELLOWS_SLAM_DOWN_DUR:
		var ud: float = clampf(st / WOW_BELLOWS_SLAM_DOWN_DUR, 0.0, 1.0)
		return lerpf(start_py, SHUT_PY, ud * ud * ud)
	var uu: float = clampf((st - WOW_BELLOWS_SLAM_DOWN_DUR) / WOW_BELLOWS_SLAM_UP_DUR, 0.0, 1.0)
	return lerpf(SHUT_PY, idle_pleat_y, 1.0 - pow(1.0 - uu, 3.0))

func set_foundry_wheel_speed_mult(mult: float) -> void:
	_wow_wheel_speed_mult = clampf(mult, 0.0, 6.0) if is_finite(mult) else 1.0

func trigger_bellows_slam(tile: Vector2i) -> void:
	var matched_key: Vector2i = tile
	var start_rx: float = 0.30
	var found_rig: bool = false
	var has_walls: bool = (m != null and is_instance_valid(m) and m.get("walls") is Dictionary)
	var walls_d: Dictionary = (m.get("walls") as Dictionary) if has_walls else {}
	var rigs_v: Variant = _level_data.get("bellows_rigs", [])
	if rigs_v is Array:
		for raw_br in rigs_v as Array:
			if not (raw_br is Dictionary):
				continue
			var br_d := raw_br as Dictionary
			var bp_v: Variant = br_d.get("pos", Vector2i(-99, -99))
			if not (bp_v is Vector2i):
				continue
			var bp: Vector2i = bp_v as Vector2i
			if bp == tile or (walls_d.has(bp) and bp + Vector2i(0, 1) == tile):
				matched_key = bp
				var pn_v: Variant = br_d.get("paddle", br_d.get("top_board"))
				if is_instance_valid(pn_v) and pn_v is Node3D:
					start_rx = maxf(0.18, (pn_v as Node3D).rotation.x)
				found_rig = true
				break
	if not found_rig:
		for raw_bp in _cached_bellows_paddles:
			if not (raw_bp is Dictionary):
				continue
			var bpd := raw_bp as Dictionary
			var btp_v: Variant = bpd.get("tile_pos", Vector2i(-99, -99))
			if not (btp_v is Vector2i):
				continue
			var btp: Vector2i = btp_v as Vector2i
			if btp == tile or (walls_d.has(tile) and btp == tile + Vector2i(0, 1)):
				matched_key = btp
				var nd_v: Variant = bpd.get("node")
				if is_instance_valid(nd_v) and nd_v is Node3D:
					start_rx = maxf(0.18, (nd_v as Node3D).rotation.x)
				break
	_wow_bellows_slams[matched_key] = 0.0
	_wow_bellows_slam_start_x[matched_key] = start_rx

func set_pressure_plate_depressed(tile: Vector2i, sunk: bool) -> void:
	_wow_plate_sunk[tile] = sunk
	if not _wow_plate_base_y.has(tile):
		var tr_v: Variant = _level_data.get("trap_nodes", {})
		if tr_v is Dictionary and (tr_v as Dictionary).has(tile):
			var tn_v: Variant = (tr_v as Dictionary)[tile]
			if is_instance_valid(tn_v) and tn_v is Node3D:
				_wow_plate_base_y[tile] = (tn_v as Node3D).position.y

func set_victory_world_shift(enabled: bool) -> void:
	_wow_victory_active = enabled
	if enabled:
		_wow_brazier_flare_dur = WOW_BRAZIER_FLARE_DUR
		_wow_brazier_flare_t = _wow_brazier_flare_dur
		_wow_brazier_flare_applied = true
		_apply_wow_brazier_flare_mat(0.35)
	else:
		_wow_brazier_flare_t = 0.0
		_wow_brazier_flare_dur = 0.0
		if _wow_brazier_flare_applied:
			_wow_brazier_flare_applied = false
			_apply_wow_brazier_flare_mat(0.0)

func trigger_grotto_catch_punch() -> void:
	trigger_impact_flash(0.75, 0.14)
	if active and m != null and is_instance_valid(m):
		var pe_v: Variant = m.get("player_ent")
		var w2: Vector2 = Vector2.ZERO
		if pe_v is Dictionary:
			var wp_v: Variant = (pe_v as Dictionary).get("wpos", Vector2.ZERO)
			if wp_v is Vector2:
				w2 = wp_v as Vector2
		if w2 != Vector2.ZERO:
			var p3 := Vector3(w2.x * SCALE_2D_TO_3D, sample_height_3d(w2) + 1.15, w2.y * SCALE_2D_TO_3D)
			# Subtle cool-gold glint routed through the existing 8-slot pooled _flash_lights (0 new OmniLight3Ds!)
			spawn_flash_light_3d(p3, Color(0.88, 0.92, 0.62), 3.4, 0.24, 10.5)
			if is_instance_valid(wow_vfx) and wow_vfx is Node:
				wow_vfx.spawn_spark_burst(p3, Vector3.UP, 10, Color(0.86, 0.92, 0.58))

func trigger_chain_sway(origin_world_3d: Vector3, strength: float = 1.0) -> void:
	if is_instance_valid(wow_vfx) and wow_vfx is Node:
		wow_vfx.trigger_chain_sway(origin_world_3d, strength)

# ==============================================================================
# Foundry Campaign 2: Living Crucible Public Hooks & FoundryThralls3D Bridge
# ==============================================================================

static func _claim_child_name(parent: Node, want_name: String) -> void:
	if parent == null or want_name == "":
		return
	var existing: Node = parent.get_node_or_null(want_name)
	if is_instance_valid(existing) and existing.is_queued_for_deletion():
		parent.remove_child(existing)

func get_living_vfx() -> Node3D:
	return living_vfx if (is_instance_valid(living_vfx) and living_vfx is Node3D) else null

func _ensure_living_vfx() -> FoundryThralls3DScript:
	if is_instance_valid(living_vfx) and living_vfx is Node:
		return living_vfx
	var existing: Node = get_node_or_null("FoundryThralls3D")
	if is_instance_valid(existing) and existing is FoundryThralls3DScript and not existing.is_queued_for_deletion():
		living_vfx = existing as FoundryThralls3DScript
		return living_vfx
	_claim_child_name(self, "FoundryThralls3D")
	var lv_n: FoundryThralls3DScript = FoundryThralls3DScript.new()
	lv_n.name = "FoundryThralls3D"
	add_child(lv_n)
	lv_n.name = "FoundryThralls3D"
	living_vfx = lv_n
	return living_vfx

func _reset_living_state() -> void:
	_living_data.clear()
	_living_is_foundry = false
	_living_bridge_mmi = null
	_living_bridge_mmi_entries.clear()
	_living_bridge_mmi_base_xforms.clear()
	_living_bridge_mmi_vis.clear()
	_living_bridge_tile_nodes.clear()
	_living_bridge_node_base_xforms.clear()
	_living_bridge_wobble.clear()
	_living_bridge_hidden.clear()
	_living_ladle_tilts.clear()
	_living_act_idx = 1
	_living_act_blend_2 = 0.0
	_living_act_blend_3 = 0.0
	_cam_nudge_3d = Vector3.ZERO
	_act3_breath_t = 0.0
	if _act3_breath_fov_applied:
		_act3_breath_fov_applied = false
		if is_instance_valid(cam3d) and cam3d is Camera3D:
			cam3d.fov = clampf(_cam_base_fov_deg, 28.0, 56.0)
	if _living_env_mood_applied:
		_apply_living_env_mood()

func _notify_living_diorama_built(is_foundry: bool) -> void:
	_living_is_foundry = is_foundry
	var lv_n: FoundryThralls3DScript = _ensure_living_vfx()
	if is_instance_valid(lv_n) and lv_n is Node:
		lv_n.setup(self, m, is_foundry)
	var living_data: Dictionary = {}
	if is_foundry:
		var ld_v: Variant = _level_data.get("living_data", {})
		if ld_v is Dictionary:
			living_data = ld_v as Dictionary
	_living_data = living_data
	_cache_living_bridge_refs(living_data)
	if not is_foundry and _living_act_idx != 1:
		set_foundry_act(1)
	var lv: Variant = m.get("living") if (is_instance_valid(m) and m is Node and "living" in m) else null
	if lv != null and lv.has_method("on_diorama_built"):
		lv.call("on_diorama_built", living_data)

func _cache_living_bridge_refs(living_data: Dictionary) -> void:
	_living_bridge_mmi = null
	_living_bridge_mmi_entries.clear()
	_living_bridge_mmi_base_xforms.clear()
	_living_bridge_mmi_vis.clear()
	_living_bridge_tile_nodes.clear()
	_living_bridge_node_base_xforms.clear()
	var mmi_v: Variant = living_data.get("bridge_mmi")
	if is_instance_valid(mmi_v) and mmi_v is MultiMeshInstance3D:
		_living_bridge_mmi = mmi_v as MultiMeshInstance3D
	var ent_v: Variant = living_data.get("bridge_mmi_entries", living_data.get("bridge_tile_mmi_entries", {}))
	if ent_v is Dictionary:
		for k_v in (ent_v as Dictionary).keys():
			if k_v is Vector2i:
				_living_bridge_mmi_entries[k_v as Vector2i] = int((ent_v as Dictionary)[k_v])
	var xf_v: Variant = living_data.get("bridge_mmi_base_xforms", {})
	if xf_v is Dictionary:
		for k_x in (xf_v as Dictionary).keys():
			if k_x is Vector2i and (xf_v as Dictionary)[k_x] is Transform3D:
				_living_bridge_mmi_base_xforms[k_x as Vector2i] = (xf_v as Dictionary)[k_x] as Transform3D
	var btn_v: Variant = living_data.get("bridge_tile_nodes", {})
	if btn_v is Dictionary:
		for k_n in (btn_v as Dictionary).keys():
			if not (k_n is Vector2i):
				continue
			var raw_n: Variant = (btn_v as Dictionary)[k_n]
			var target_n: Node3D = null
			if is_instance_valid(raw_n) and raw_n is Node3D:
				target_n = raw_n as Node3D
			elif raw_n is Dictionary:
				var r_sub: Variant = (raw_n as Dictionary).get("root")
				if is_instance_valid(r_sub) and r_sub is Node3D:
					target_n = r_sub as Node3D
			if target_n != null:
				var tp_n: Vector2i = k_n as Vector2i
				_living_bridge_tile_nodes[tp_n] = target_n
				_living_bridge_node_base_xforms[tp_n] = target_n.transform
	var br_nodes_v: Variant = _level_data.get("bridge_nodes", {})
	if br_nodes_v is Dictionary:
		for k_b in (br_nodes_v as Dictionary).keys():
			if not (k_b is Vector2i):
				continue
			var tp_b: Vector2i = k_b as Vector2i
			if _living_bridge_tile_nodes.has(tp_b):
				continue
			var bd_v: Variant = (br_nodes_v as Dictionary)[k_b]
			if bd_v is Dictionary:
				var rb_v: Variant = (bd_v as Dictionary).get("root")
				if is_instance_valid(rb_v) and rb_v is Node3D:
					var rb_n := rb_v as Node3D
					_living_bridge_tile_nodes[tp_b] = rb_n
					_living_bridge_node_base_xforms[tp_b] = rb_n.transform
	# Re-apply any active wobble or hidden tiles across a mid-floor static architecture rebuild
	if not _living_bridge_hidden.is_empty():
		var hid_keys: Array = _living_bridge_hidden.keys()
		for hk_v in hid_keys:
			if hk_v is Vector2i and bool(_living_bridge_hidden[hk_v]):
				hide_bridge_tile(hk_v as Vector2i)
	if not _living_bridge_wobble.is_empty():
		_step_living_bridge_wobbles()

func _ensure_bridge_tile_node_cached(tile: Vector2i) -> void:
	if _living_bridge_tile_nodes.has(tile):
		return
	var br_nodes_v: Variant = _level_data.get("bridge_nodes", {})
	if br_nodes_v is Dictionary and (br_nodes_v as Dictionary).has(tile):
		var bd_v: Variant = (br_nodes_v as Dictionary)[tile]
		if bd_v is Dictionary:
			var rb_v: Variant = (bd_v as Dictionary).get("root")
			if is_instance_valid(rb_v) and rb_v is Node3D:
				var rb_n := rb_v as Node3D
				_living_bridge_tile_nodes[tile] = rb_n
				_living_bridge_node_base_xforms[tile] = rb_n.transform

func _compute_bridge_wobble_xform(base_xf: Transform3D, tile: Vector2i, w: float) -> Transform3D:
	if w <= 0.0001:
		return base_xf
	var ph: float = float(tile.x) * 2.17 + float(tile.y) * 1.43 + 0.55
	var s1: float = sin(_time * 28.0 + ph)
	var s2: float = cos(_time * 21.0 - ph * 1.3)
	var dy: float = -0.045 * (w * w) + s1 * 0.055 * w
	var rx: float = s2 * deg_to_rad(5.5) * w
	var rz: float = s1 * deg_to_rad(7.0) * w
	var dx: float = s2 * 0.03 * w
	var dz: float = s1 * 0.03 * w
	var wob_b: Basis = base_xf.basis * Basis.from_euler(Vector3(rx, 0.0, rz))
	return Transform3D(wob_b, base_xf.origin + Vector3(dx, dy, dz))

func _apply_bridge_tile_transform(tile: Vector2i, w: float) -> void:
	if bool(_living_bridge_hidden.get(tile, false)):
		return
	if is_instance_valid(_living_bridge_mmi) and _living_bridge_mmi is MultiMeshInstance3D and _living_bridge_mmi_entries.has(tile):
		var mmi_tile_vis: bool = (not _living_bridge_mmi_vis.has(tile)) or bool(_living_bridge_mmi_vis[tile])
		var mm: MultiMesh = _living_bridge_mmi.multimesh
		var idx: int = int(_living_bridge_mmi_entries[tile])
		if mmi_tile_vis and mm != null and idx >= 0 and idx < mm.instance_count:
			var base_m: Transform3D = _living_bridge_mmi_base_xforms.get(tile, mm.get_instance_transform(idx)) as Transform3D
			if not _living_bridge_mmi_base_xforms.has(tile):
				_living_bridge_mmi_base_xforms[tile] = base_m
			mm.set_instance_transform(idx, _compute_bridge_wobble_xform(base_m, tile, w))
	_ensure_bridge_tile_node_cached(tile)
	if _living_bridge_tile_nodes.has(tile):
		var bn_v: Variant = _living_bridge_tile_nodes[tile]
		if is_instance_valid(bn_v) and bn_v is Node3D:
			var bn := bn_v as Node3D
			var base_n: Transform3D = _living_bridge_node_base_xforms.get(tile, bn.transform) as Transform3D
			bn.transform = _compute_bridge_wobble_xform(base_n, tile, w)

func _sync_living_bridge_mmi_visibility() -> void:
	if not (is_instance_valid(_living_bridge_mmi) and _living_bridge_mmi is MultiMeshInstance3D):
		return
	if _living_bridge_mmi_entries.is_empty():
		return
	var mm: MultiMesh = _living_bridge_mmi.multimesh
	if mm == null:
		return
	var any_vis: bool = false
	var has_m: bool = (m != null and is_instance_valid(m))
	var reveal_all: bool = (not has_m) or bool(m.intro_pan_active)
	for tk_v in _living_bridge_mmi_entries.keys():
		if not (tk_v is Vector2i):
			continue
		var bp: Vector2i = tk_v as Vector2i
		var collapsed: bool = bool(_living_bridge_hidden.get(bp, false))
		if not collapsed and has_m:
			var binfo_v: Variant = m.wooden_bridges.get(bp)
			if not (binfo_v is Dictionary) or (binfo_v as Dictionary).is_empty() or bool((binfo_v as Dictionary).get("collapsed", false)):
				collapsed = true
				_living_bridge_hidden[bp] = true
				_living_bridge_wobble.erase(bp)
		var want_vis: bool = (not collapsed) and (reveal_all or m.is_tile_known(bp))
		if want_vis:
			any_vis = true
		var prev_known: bool = _living_bridge_mmi_vis.has(bp)
		var prev_vis: bool = bool(_living_bridge_mmi_vis.get(bp, true))
		if not prev_known or prev_vis != want_vis:
			_living_bridge_mmi_vis[bp] = want_vis
			var idx: int = int(_living_bridge_mmi_entries[bp])
			if idx >= 0 and idx < mm.instance_count:
				var base_xf: Transform3D = _living_bridge_mmi_base_xforms.get(bp, Transform3D.IDENTITY) as Transform3D
				if want_vis:
					var w: float = float(_living_bridge_wobble.get(bp, 0.0))
					mm.set_instance_transform(idx, _compute_bridge_wobble_xform(base_xf, bp, w))
				else:
					mm.set_instance_transform(idx, Transform3D(LIVING_ZERO_BASIS, base_xf.origin))
	if _living_bridge_mmi.visible != any_vis:
		_living_bridge_mmi.visible = any_vis

func _step_living_bridge_wobbles() -> void:
	var stale: Array[Vector2i] = []
	for tk_v in _living_bridge_wobble.keys():
		if not (tk_v is Vector2i):
			continue
		var tk: Vector2i = tk_v as Vector2i
		if bool(_living_bridge_hidden.get(tk, false)):
			stale.append(tk)
			continue
		var w: float = float(_living_bridge_wobble[tk])
		_apply_bridge_tile_transform(tk, w)
		if w <= 0.0001:
			stale.append(tk)
	for st_k in stale:
		_living_bridge_wobble.erase(st_k)

func _advance_living_ladle_tilt(chand_idx: int, delta: float) -> float:
	if not _living_ladle_tilts.has(chand_idx):
		return 0.0
	var td_v: Variant = _living_ladle_tilts[chand_idx]
	if not (td_v is Dictionary):
		_living_ladle_tilts.erase(chand_idx)
		return 0.0
	var td := td_v as Dictionary
	var dur: float = maxf(0.15, float(td.get("dur", 1.4)))
	var t_cur: float = float(td.get("t", 0.0)) + maxf(0.0, delta)
	if t_cur >= dur:
		_living_ladle_tilts.erase(chand_idx)
		return 0.0
	var u: float = clampf(t_cur / dur, 0.0, 1.0)
	var env_w: float = 0.0
	if u < 0.25:
		var a: float = u / 0.25
		env_w = a * a * (3.0 - 2.0 * a)
	elif u < 0.72:
		env_w = 1.0
	else:
		var b: float = clampf((1.0 - u) / 0.28, 0.0, 1.0)
		env_w = b * b * (3.0 - 2.0 * b)
	var ang: float = LADLE_TILT_MAX_RAD * env_w
	td["t"] = t_cur
	td["angle"] = ang
	return ang

func _find_active_ladle_entry(chand_idx: int) -> Dictionary:
	if chand_idx < 0:
		return {}
	if is_instance_valid(m) and m is Node:
		var chs_v: Variant = m.get("chandeliers")
		if chs_v is Array:
			var chs := chs_v as Array
			if chand_idx < chs.size() and chs[chand_idx] is Dictionary and bool((chs[chand_idx] as Dictionary).get("dropped", false)):
				return {}
	for raw_ch in _chandelier_3d:
		if not (raw_ch is Dictionary):
			continue
		var ch_d := raw_ch as Dictionary
		if int(ch_d.get("idx", -1)) != chand_idx:
			continue
		if bool(ch_d.get("dropped", false)):
			return {}
		return ch_d
	return {}

func get_ladle_spout_world_pos(chand_idx: int) -> Vector3:
	var ch_d: Dictionary = _find_active_ladle_entry(chand_idx)
	if ch_d.is_empty():
		return Vector3.INF
	var is_sculpted: bool = bool(ch_d.get("is_sculpted", false))
	# Matches molten_ladle.glb molten spout tongue tip (x in [-0.105,0.105], y=-0.353..-0.379, z=0.80; brass rim z=0.892)
	var local_lip: Vector3 = Vector3(0.0, -0.34, 0.82) if is_sculpted else Vector3(0.0, 0.66, 0.80)
	var pot_v: Variant = ch_d.get("pot")
	if is_instance_valid(pot_v) and pot_v is Node3D:
		var pot := pot_v as Node3D
		if pot.is_inside_tree():
			return pot.global_transform * local_lip
		var xf: Transform3D = pot.transform
		var par: Node = pot.get_parent()
		while par is Node3D:
			xf = (par as Node3D).transform * xf
			par = par.get_parent()
		return xf * local_lip
	var piv_v: Variant = ch_d.get("pivot")
	if is_instance_valid(piv_v) and piv_v is Node3D:
		var piv := piv_v as Node3D
		var drop_y: float = float(ch_d.get("drop_start_y", -1.65))
		var off: Vector3 = Vector3(0.0, drop_y, 0.0) + local_lip
		return (piv.global_transform * off) if piv.is_inside_tree() else (piv.transform * off)
	return Vector3.INF

func get_ladle_carriage_world_pos(chand_idx: int) -> Vector3:
	var ch_d: Dictionary = _find_active_ladle_entry(chand_idx)
	if ch_d.is_empty():
		return Vector3.INF
	var car_v: Variant = ch_d.get("carriage")
	if is_instance_valid(car_v) and car_v is Node3D:
		var car := car_v as Node3D
		return car.global_position if car.is_inside_tree() else car.position
	var piv_v: Variant = ch_d.get("pivot")
	if is_instance_valid(piv_v) and piv_v is Node3D:
		var piv := piv_v as Node3D
		return piv.global_position if piv.is_inside_tree() else piv.position
	return Vector3.INF

func trigger_ladle_tilt(chand_idx: int, duration: float = 1.4) -> void:
	if chand_idx < 0:
		return
	var dur: float = clampf(duration, 0.15, 6.0) if is_finite(duration) else 1.4
	_living_ladle_tilts[chand_idx] = {"t": 0.0, "dur": dur, "angle": 0.0}

func set_bridge_tile_wobble(tile: Vector2i, wobble_01: float) -> void:
	if bool(_living_bridge_hidden.get(tile, false)):
		return
	var w: float = clampf(wobble_01, 0.0, 1.0) if is_finite(wobble_01) else 0.0
	if w <= 0.0001:
		_living_bridge_wobble.erase(tile)
		_apply_bridge_tile_transform(tile, 0.0)
	else:
		_living_bridge_wobble[tile] = w
		_apply_bridge_tile_transform(tile, w)

func hide_bridge_tile(tile: Vector2i) -> void:
	_living_bridge_hidden[tile] = true
	_living_bridge_wobble.erase(tile)
	if is_instance_valid(_living_bridge_mmi) and _living_bridge_mmi is MultiMeshInstance3D and _living_bridge_mmi_entries.has(tile):
		_living_bridge_mmi_vis[tile] = false
		var mm: MultiMesh = _living_bridge_mmi.multimesh
		var idx: int = int(_living_bridge_mmi_entries[tile])
		if mm != null and idx >= 0 and idx < mm.instance_count:
			var base_xf: Transform3D = _living_bridge_mmi_base_xforms.get(tile, Transform3D.IDENTITY) as Transform3D
			mm.set_instance_transform(idx, Transform3D(LIVING_ZERO_BASIS, base_xf.origin))
		var any_vis: bool = false
		for tk_v in _living_bridge_mmi_entries.keys():
			if not bool(_living_bridge_hidden.get(tk_v, false)) and ((not _living_bridge_mmi_vis.has(tk_v)) or bool(_living_bridge_mmi_vis[tk_v])):
				any_vis = true
				break
		if not any_vis:
			_living_bridge_mmi.visible = false
	_ensure_bridge_tile_node_cached(tile)
	if _living_bridge_tile_nodes.has(tile):
		var bn_v: Variant = _living_bridge_tile_nodes[tile]
		if is_instance_valid(bn_v) and bn_v is Node3D:
			(bn_v as Node3D).visible = false
	var br_nodes_v: Variant = _level_data.get("bridge_nodes", {})
	if br_nodes_v is Dictionary and (br_nodes_v as Dictionary).has(tile):
		var bd_v: Variant = (br_nodes_v as Dictionary)[tile]
		if bd_v is Dictionary:
			var fl_v: Variant = (bd_v as Dictionary).get("flames")
			if is_instance_valid(fl_v) and fl_v is Node3D:
				(fl_v as Node3D).visible = false

func set_foundry_act(act_idx: int) -> void:
	var clamped: int = clampi(act_idx, 1, 3)
	if not _living_is_foundry and _current_chapter() < 5:
		clamped = 1
	_living_act_idx = clamped
	if _outer_siege != null and is_instance_valid(_outer_siege) and _outer_siege.has_method("set_act"):
		_outer_siege.call("set_act", clamped)
	if clamped == 1:
		_apply_living_env_mood()

func get_outer_siege_state() -> Dictionary:
	if _outer_siege != null and is_instance_valid(_outer_siege) and _outer_siege.has_method("get_debug_state"):
		return _outer_siege.call("get_debug_state") as Dictionary
	return {}

func add_camera_nudge(dir_2d: Vector2, strength_px: float = 5.0) -> void:
	if not active or not dir_2d.is_finite() or not is_finite(strength_px):
		return
	var px: float = clampf(strength_px, 0.0, 24.0)
	if px <= 0.001:
		return
	var d2: Vector2 = dir_2d.normalized() if dir_2d.length_squared() > 0.0001 else Vector2(0.0, 1.0)
	var meters: float = px * SCALE_2D_TO_3D
	_cam_nudge_3d = (_cam_nudge_3d + Vector3(d2.x * meters, 0.0, d2.y * meters)).limit_length(0.65)

func trigger_act3_breath() -> void:
	if not active:
		return
	_act3_breath_t = ACT3_BREATH_DUR

func _get_act3_breath_weight() -> float:
	if _act3_breath_t <= 0.0:
		return 0.0
	var u: float = clampf(1.0 - _act3_breath_t / ACT3_BREATH_DUR, 0.0, 1.0)
	return clampf(0.5 - 0.5 * cos(u * TAU), 0.0, 1.0)

func _apply_living_env_mood() -> void:
	if not _living_env_base_valid or not (is_instance_valid(m) and m is Node):
		return
	var we := m.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we == null or we.environment == null:
		return
	var env: Environment = we.environment
	var bw: float = _get_act3_breath_weight()
	var b2: float = clampf(_living_act_blend_2, 0.0, 1.0)
	var b3: float = clampf(_living_act_blend_3, 0.0, 1.0)
	var fp_k: float = maxf(0.0, _last_fp_vis_ots) if (_current_chapter() >= 5) else 0.0
	if b2 <= 0.0005 and b3 <= 0.0005 and bw <= 0.0005 and fp_k <= 0.0005:
		if _living_env_mood_applied:
			env.fog_light_color = _living_env_base_fog_col
			env.volumetric_fog_emission = _living_env_base_vfog_em
			env.volumetric_fog_emission_energy = _living_env_base_vfog_en
			env.ambient_light_color = _living_env_base_amb_col
			env.tonemap_exposure = _living_env_base_exp
			_living_env_mood_applied = false
		return
	var pulse2: float = 0.72 + 0.28 * sin(_time * 2.1)
	var w2: float = b2 * pulse2
	var fog_c: Color = _living_env_base_fog_col
	var vfog_em: Color = _living_env_base_vfog_em
	var vfog_en: float = _living_env_base_vfog_en
	var amb_c: Color = _living_env_base_amb_col
	if w2 > 0.0005:
		fog_c = fog_c.lerp(Color(0.26, 0.11, 0.05), 0.22 * w2)
		vfog_em = vfog_em.lerp(Color(0.38, 0.13, 0.025), 0.38 * w2)
		vfog_en = clampf(vfog_en + 0.045 * w2, 0.0, 0.22)
		amb_c = amb_c.lerp(Color(0.34, 0.22, 0.16), 0.10 * w2)
	if b3 > 0.0005:
		fog_c = fog_c.lerp(Color(0.24, 0.19, 0.11), 0.20 * b3)
		vfog_em = vfog_em.lerp(Color(0.30, 0.22, 0.09), 0.30 * b3)
		vfog_en = clampf(vfog_en + 0.020 * b3, 0.0, 0.20)
		amb_c = amb_c.lerp(Color(0.32, 0.28, 0.20), 0.12 * b3)
	if bw > 0.0005:
		fog_c = fog_c.lerp(Color(0.32, 0.25, 0.13), 0.12 * bw)
	if fp_k > 0.0005:
		fog_c = fog_c.lerp(Color(0.055, 0.048, 0.052), 0.72 * fp_k)
		vfog_en *= lerpf(1.0, 0.20, fp_k)
	env.fog_light_color = fog_c
	env.volumetric_fog_emission = vfog_em
	env.volumetric_fog_emission_energy = vfog_en
	env.ambient_light_color = amb_c
	env.tonemap_exposure = clampf(_living_env_base_exp + ACT3_BREATH_EXP_ADD * bw, 0.85, 1.30)
	_living_env_mood_applied = true

func _step_living_fx(delta: float) -> void:
	var dt: float = maxf(0.0, delta)
	var tgt2: float = 1.0 if (_living_act_idx == 2) else 0.0
	var tgt3: float = 1.0 if (_living_act_idx == 3) else 0.0
	if absf(_living_act_blend_2 - tgt2) > 0.0001:
		_living_act_blend_2 = lerpf(_living_act_blend_2, tgt2, minf(1.0, dt * 2.5))
		if absf(_living_act_blend_2 - tgt2) <= 0.0005:
			_living_act_blend_2 = tgt2
	if absf(_living_act_blend_3 - tgt3) > 0.0001:
		_living_act_blend_3 = lerpf(_living_act_blend_3, tgt3, minf(1.0, dt * 2.0))
		if absf(_living_act_blend_3 - tgt3) <= 0.0005:
			_living_act_blend_3 = tgt3
	if _act3_breath_t > 0.0:
		_act3_breath_t = maxf(0.0, _act3_breath_t - dt)
		var bw: float = _get_act3_breath_weight()
		if is_instance_valid(cam3d) and cam3d is Camera3D:
			cam3d.fov = clampf(_cam_base_fov_deg + ACT3_BREATH_FOV_DEG * bw, 28.0, 56.0)
			_act3_breath_fov_applied = (_act3_breath_t > 0.0)
	elif _act3_breath_fov_applied:
		_act3_breath_fov_applied = false
		if is_instance_valid(cam3d) and cam3d is Camera3D:
			cam3d.fov = clampf(_cam_base_fov_deg, 28.0, 56.0)
	if _living_act_blend_2 > 0.0005 or _living_act_blend_3 > 0.0005 or _act3_breath_t > 0.0 or _living_env_mood_applied:
		_apply_living_env_mood()

func _emit_exit_iris_open_sfx_once() -> void:
	if _exit_iris_open_sfx_played:
		return
	if not (is_instance_valid(m) and m is Node):
		return
	var sfx_v: Variant = m.get("sfx")
	if not (is_instance_valid(sfx_v) and sfx_v is Node):
		return
	var sfx_n := sfx_v as Node
	if sfx_n.has_method("play"):
		_exit_iris_open_sfx_played = true
		sfx_n.call("play", "machinery_latch", -3.5, 0.68, true)
		sfx_n.call("play", "gate_slide", -2.5, 0.62, true)

func tile_to_world_3d(tile: Vector2i) -> Vector3:
	var ev: int = 1
	if m != null and is_instance_valid(m) and m.get("elevation") is Dictionary:
		ev = int((m.get("elevation") as Dictionary).get(tile, 1))
	return Vector3((float(tile.x) + 0.5) * TILE_3D, Builder.elev_to_y(ev), (float(tile.y) + 0.5) * TILE_3D)

func wpos_to_world_3d(wpos: Vector2, elev_y: float = 0.0) -> Vector3:
	return Vector3(wpos.x * SCALE_2D_TO_3D, elev_y, wpos.y * SCALE_2D_TO_3D)

func trigger_visual_warp(duration: float = 0.55) -> void:
	_warp_pulse_dur = maxf(0.08, duration)
	_warp_pulse_t = _warp_pulse_dur
	if m != null and m.vig_mat != null:
		m.vig_mat.set_shader_parameter("warp_pulse", 1.0)

func _sync_vignette_static_uniforms() -> void:
	if m == null or m.vig_mat == null:
		return
	var streak_v: float = 0.44 if atmosphere_preset == "CINEMATIC" else (0.24 if atmosphere_preset == "CRISP" else 0.0)
	var cas_v: float = (0.48 if _cinematic_use_taa else 0.42) if atmosphere_preset == "CINEMATIC" else (0.36 if atmosphere_preset == "CRISP" else 0.0)
	var cp_v: float = 0.145 if atmosphere_preset == "CINEMATIC" else (0.125 if atmosphere_preset == "CRISP" else 0.10)
	m.vig_mat.set_shader_parameter("anamorphic_streak", streak_v)
	m.vig_mat.set_shader_parameter("cas_sharpness", cas_v)
	m.vig_mat.set_shader_parameter("contrast_punch", cp_v)

func _step_cinematic_fx(delta: float) -> void:
	var dt: float = maxf(0.0, delta)
	if _impact_flash_t > 0.0:
		_impact_flash_t = maxf(0.0, _impact_flash_t - dt)
	if _zoom_punch_t > 0.0:
		_zoom_punch_t = maxf(0.0, _zoom_punch_t - dt)
	if _warp_pulse_t > 0.0:
		_warp_pulse_t = maxf(0.0, _warp_pulse_t - dt)
	if _pre_impact_dip_t > 0.0:
		_pre_impact_dip_t = maxf(0.0, _pre_impact_dip_t - dt)
	var fl_v: float = (_impact_flash_strength * clampf(_impact_flash_t / _impact_flash_dur, 0.0, 1.0)) if (_impact_flash_t > 0.0 and impact_flash_enabled) else 0.0
	var wu: float = clampf(_warp_pulse_t / _warp_pulse_dur, 0.0, 1.0) if _warp_pulse_t > 0.0 else 0.0
	var wp_v: float = wu * wu * (3.0 - 2.0 * wu)
	var dip_v: float = clampf(_pre_impact_dip_t / maxf(0.008, _pre_impact_dip_dur), 0.0, 1.0) if _pre_impact_dip_t > 0.0 else 0.0
	if fl_v > 0.05 or wp_v > 0.1:
		_visual_fatigue = clampf(_visual_fatigue + (1.0 - _visual_fatigue) * (1.0 - exp(-dt / 30.0)), 0.0, 1.0)
	elif _visual_fatigue > 0.0:
		_visual_fatigue *= exp(-dt / 20.0)
		if _visual_fatigue < 0.0001:
			_visual_fatigue = 0.0
	var uv_goal: Vector2 = Vector2(0.5, 0.5)
	if m != null and not m.player_ent.is_empty() and cam3d != null and is_instance_valid(cam3d) and cam3d.is_inside_tree():
		var vp_c: Viewport = cam3d.get_viewport()
		if vp_c != null:
			var vp_sz: Vector2 = vp_c.get_visible_rect().size
			if vp_sz.x > 1.0 and vp_sz.y > 1.0:
				var pw_c: Vector2 = m.player_ent.get("wpos", Vector2.ZERO)
				var h_pos3 := Vector3(pw_c.x * SCALE_2D_TO_3D, sample_height_3d(pw_c) + 0.9, pw_c.y * SCALE_2D_TO_3D)
				if not cam3d.is_position_behind(h_pos3):
					var sp_c: Vector2 = cam3d.unproject_position(h_pos3)
					uv_goal = Vector2(clampf(sp_c.x / vp_sz.x, 0.15, 0.85), clampf(sp_c.y / vp_sz.y, 0.15, 0.85))
	_hero_uv_smooth = _hero_uv_smooth.lerp(uv_goal, minf(1.0, dt * 10.0)) if dt > 0.0 else uv_goal
	var has_active_threat: bool = false
	var best_urg: float = 0.0
	var best_dir: Vector2 = Vector2.ZERO
	if m != null and not m.player_ent.is_empty():
		var p_w2: Vector2 = m.player_ent.get("wpos", Vector2.ZERO)
		var min_de_sq: float = 0.36 if _cam_ots_snap_active else 2.25
		var yr_ta: float = deg_to_rad(_cam_yaw_deg)
		var cam_r := Vector2(cos(yr_ta), -sin(yr_ta))
		var cam_b := Vector2(sin(yr_ta), cos(yr_ta))
		for e_t in m.entities:
			if e_t.get("kind") != "MONSTER" or int(e_t.get("hp", 0)) <= 0:
				continue
			if str(e_t.get("alert", "UNWARY")) == "HOSTILE":
				has_active_threat = true
			var wt_t: float = float(e_t.get("windup_timer", 0.0))
			if wt_t <= 0.001:
				continue
			has_active_threat = true
			var wtot_t: float = maxf(0.1, float(e_t.get("windup_total", 0.7)))
			var urg_t: float = clampf(1.0 - (wt_t / wtot_t), 0.0, 1.0)
			var ew_t: Vector2 = e_t.get("wpos", Vector2.ZERO)
			var dx_t: float = (ew_t.x - p_w2.x) * SCALE_2D_TO_3D
			var dz_t: float = (ew_t.y - p_w2.y) * SCALE_2D_TO_3D
			var de_sq: float = dx_t * dx_t + dz_t * dz_t
			if de_sq > min_de_sq and urg_t > best_urg:
				best_urg = urg_t
				var inv_l: float = 1.0 / sqrt(de_sq)
				var world_d := Vector2(dx_t * inv_l, dz_t * inv_l)
				best_dir = Vector2(world_d.dot(cam_r), world_d.dot(cam_b))
	var focus_goal: float = 1.0 if ((m != null and m.realtime != null and m.realtime.focus_blend > 0.05) or has_active_threat) else 0.0
	_action_focus_env = lerpf(_action_focus_env, focus_goal, minf(1.0, dt * (5.0 if focus_goal > _action_focus_env else 3.0)))
	if _action_focus_env < 0.001 and focus_goal == 0.0:
		_action_focus_env = 0.0
	if best_urg > 0.0:
		if _threat_arc_amt_smooth < 0.01:
			_threat_arc_dir_smooth = best_dir
		else:
			var bl_d: Vector2 = _threat_arc_dir_smooth.lerp(best_dir, minf(1.0, dt * 12.0))
			_threat_arc_dir_smooth = bl_d.normalized() if bl_d.length_squared() > 0.0001 else best_dir
		_threat_arc_amt_smooth = lerpf(_threat_arc_amt_smooth, best_urg, minf(1.0, dt * 10.0))
	else:
		_threat_arc_amt_smooth = lerpf(_threat_arc_amt_smooth, 0.0, minf(1.0, dt * 8.0))
		if _threat_arc_amt_smooth < 0.002:
			_threat_arc_amt_smooth = 0.0
			_threat_arc_dir_smooth = Vector2.ZERO
	if m != null and m.vig_mat != null:
		var base_streak: float = (0.44 if atmosphere_preset == "CINEMATIC" else (0.24 if atmosphere_preset == "CRISP" else 0.0)) * lerpf(1.0, 0.65, _visual_fatigue)
		m.vig_mat.set_shader_parameter("impact_flash", fl_v)
		m.vig_mat.set_shader_parameter("warp_pulse", wp_v)
		m.vig_mat.set_shader_parameter("beat_phase", _get_music_beat_phase())
		m.vig_mat.set_shader_parameter("anamorphic_streak", base_streak)
		m.vig_mat.set_shader_parameter("hero_uv", _hero_uv_smooth)
		m.vig_mat.set_shader_parameter("action_focus", _action_focus_env)
		m.vig_mat.set_shader_parameter("threat_arc_dir", _threat_arc_dir_smooth)
		m.vig_mat.set_shader_parameter("threat_arc_amt", _threat_arc_amt_smooth)
		m.vig_mat.set_shader_parameter("pre_impact_dip", dip_v)
		m.vig_mat.set_shader_parameter("high_vis_ui", 1.0 if bool(m.get("high_vis_telegraphs_enabled")) else 0.0)
	_update_fore_frame_visibility()
	if _fore_frame_layer != null and _fore_frame_layer.visible and not _fore_frame_rects.is_empty():
		var map_cx: float = float(maxi(1, _fov_w)) * TILE_3D * 0.5
		var map_cz: float = float(maxi(1, _fov_h)) * TILE_3D * 0.5
		var px_shift: float = clampf(-(_cam_focus_3d.x - map_cx) * TILE_SIZE * 0.5 * 0.12, -38.0, 38.0)
		var py_shift: float = clampf(-(_cam_focus_3d.z - map_cz) * TILE_SIZE * 0.5 * 0.04, -5.0, 5.0)
		for fd in _fore_frame_rects:
			var tr: TextureRect = fd["ctrl"] as TextureRect
			if tr == null or not is_instance_valid(tr):
				continue
			var sway: float = sin(_time * 1.15 + float(fd["phase"])) * float(fd["sway"])
			var sx_off: float = (px_shift + sway) * float(fd["mult"])
			tr.offset_left = float(fd["bl"]) + sx_off
			tr.offset_right = float(fd["br"]) + sx_off
			if bool(fd["is_bot"]):
				tr.offset_top = minf(0.0, py_shift * 0.5)
				tr.offset_bottom = 8.0
			else:
				tr.offset_top = -8.0
				tr.offset_bottom = maxf(0.0, py_shift * 0.5)

func _make_blurred_frame_silhouette(is_bottom: bool) -> ImageTexture:
	const W: int = 192
	const H: int = 48
	var a := PackedFloat32Array()
	a.resize(W * H)
	a.fill(0.0)
	for y in range(H):
		var ny: float = float(y) / float(H - 1) # 0 = outer edge, 1 = inner edge (flipped if bottom)
		var ey: float = (1.0 - ny) if is_bottom else ny
		var edge_fade: float = 1.0 - smoothstep(0.68, 0.98, ey)
		for x in range(W):
			var nx: float = float(x) / float(W - 1) # 0 = screen corner, 1 = toward center
			var corner_fade: float = 1.0 - smoothstep(0.55, 0.98, nx)
			var val: float = 0.0
			# Diagonal overhead iron rafter / corner girder
			var beam_y: float = 0.62 - nx * 0.58 if not is_bottom else 0.44 - nx * 0.42
			if ey < beam_y:
				val = maxf(val, 0.85)
			# Ribbed flange / bracket notch
			if not is_bottom and nx > 0.14 and nx < 0.24 and ey < 0.78:
				var link_w: float = absf(sin(ey * 24.0))
				val = maxf(val, 0.72 * (0.45 + 0.55 * link_w))
			if not is_bottom and nx > 0.42 and nx < 0.49 and ey < 0.56:
				var link_w2: float = absf(sin(ey * 26.0 + 1.1))
				val = maxf(val, 0.64 * (0.45 + 0.55 * link_w2))
			if is_bottom and nx > 0.08 and nx < 0.34 and ey < 0.58:
				var grate: float = absf(sin((nx * 18.0 + ey * 8.0) * PI))
				val = maxf(val, 0.58 * grate)
			a[y * W + x] = val * edge_fade * corner_fade
	# 2-pass separable soft box blur (radius 3) for shallow out-of-focus foreground depth
	var tmp := PackedFloat32Array()
	tmp.resize(W * H)
	for _pass in range(2):
		for y in range(H):
			var ro: int = y * W
			for x in range(W):
				var s: float = 0.0
				for k in range(-3, 4):
					s += a[ro + clampi(x + k, 0, W - 1)]
				tmp[ro + x] = s / 7.0
		for y in range(H):
			var ro2: int = y * W
			for x in range(W):
				var s2: float = 0.0
				for k2 in range(-3, 4):
					s2 += tmp[clampi(y + k2, 0, H - 1) * W + x]
				a[ro2 + x] = s2 / 7.0
	var bytes := PackedByteArray()
	bytes.resize(W * H * 4)
	for i in range(W * H):
		var o: int = i * 4
		bytes[o] = 10
		bytes[o + 1] = 12
		bytes[o + 2] = 18
		bytes[o + 3] = clampi(int(round(a[i] * 255.0)), 0, 255)
	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGBA8, bytes)
	return ImageTexture.create_from_image(img)

func _build_fore_frame() -> void:
	_fore_frame_layer = CanvasLayer.new()
	_fore_frame_layer.name = "ForegroundFrameLayer"
	_fore_frame_layer.layer = 0
	add_child(_fore_frame_layer)

	_fore_frame_ctrl = Control.new()
	_fore_frame_ctrl.name = "ForegroundFrameRoot"
	_fore_frame_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fore_frame_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fore_frame_ctrl.clip_contents = true
	_fore_frame_layer.add_child(_fore_frame_ctrl)

	var top_tex: ImageTexture = _make_blurred_frame_silhouette(false)
	var bot_tex: ImageTexture = _make_blurred_frame_silhouette(true)
	_fore_frame_textures = [top_tex, bot_tex]
	_fore_frame_rects.clear()

	# Strictly confined to outer top/bottom 8% margins (0% center obstruction!)
	var specs := [
		{"name": "ForeTopLeft", "tex": top_tex, "flip": false, "al": 0.0, "ar": 0.34, "at": 0.0, "ab": 0.08, "bl": -52.0, "br": 12.0, "bot": false, "phase": 0.0, "sway": 3.5, "mult": 1.0},
		{"name": "ForeTopRight", "tex": top_tex, "flip": true, "al": 0.66, "ar": 1.0, "at": 0.0, "ab": 0.08, "bl": -12.0, "br": 52.0, "bot": false, "phase": 2.1, "sway": 3.5, "mult": 1.0},
		{"name": "ForeBotLeft", "tex": bot_tex, "flip": false, "al": 0.0, "ar": 0.30, "at": 0.92, "ab": 1.0, "bl": -48.0, "br": 8.0, "bot": true, "phase": 0.9, "sway": 1.5, "mult": 0.85},
		{"name": "ForeBotRight", "tex": bot_tex, "flip": true, "al": 0.70, "ar": 1.0, "at": 0.92, "ab": 1.0, "bl": -8.0, "br": 48.0, "bot": true, "phase": 3.4, "sway": 1.5, "mult": 0.85},
	]
	for sp in specs:
		var tr := TextureRect.new()
		tr.name = str(sp["name"])
		tr.texture = sp["tex"] as Texture2D
		tr.flip_h = bool(sp["flip"])
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.anchor_left = float(sp["al"])
		tr.anchor_right = float(sp["ar"])
		tr.anchor_top = float(sp["at"])
		tr.anchor_bottom = float(sp["ab"])
		tr.offset_left = float(sp["bl"])
		tr.offset_right = float(sp["br"])
		tr.offset_top = 0.0
		tr.offset_bottom = 0.0
		_fore_frame_ctrl.add_child(tr)
		_fore_frame_rects.append({
			"ctrl": tr,
			"bl": float(sp["bl"]),
			"br": float(sp["br"]),
			"is_bot": bool(sp["bot"]),
			"phase": float(sp["phase"]),
			"sway": float(sp["sway"]),
			"mult": float(sp["mult"]),
		})

func _update_fore_frame_visibility() -> void:
	if _fore_frame_layer == null or not is_instance_valid(_fore_frame_layer):
		return
	var modal_up: bool = (m != null and m.modal_overlay != null and m.modal_overlay.visible)
	var intro_up: bool = (m != null and bool(m.intro_pan_active))
	var show_ff: bool = active and fore_frame_enabled and atmosphere_preset != "PERFORMANCE" and not modal_up and not intro_up
	_fore_frame_layer.visible = show_ff
	if show_ff and _fore_frame_ctrl != null and is_instance_valid(_fore_frame_ctrl):
		_fore_frame_ctrl.modulate.a = 0.40 if atmosphere_preset == "CINEMATIC" else 0.26

# ==============================================================================
# Foundry Campaign 4: The Awakening Colossus (Vista-Rail, Titan Pulse & Shudders)
# ==============================================================================

func is_overlook_lean_active() -> bool:
	return _overlook_active

func _sync_overlook_banner_visibility() -> void:
	if is_instance_valid(_abyss_vista_banner_mi):
		_abyss_vista_banner_mi.visible = (_c4_is_foundry and atmosphere_preset != "PERFORMANCE")

func _get_foundry_act_heat() -> float:
	if not _c4_is_foundry or m == null or not is_instance_valid(m):
		return 0.0
	var lv: Variant = m.get("living")
	if lv != null and lv.has_method("get_foundry_act_heat"):
		var hv: Variant = lv.call("get_foundry_act_heat")
		if hv is float or hv is int:
			return clampf(float(hv), 0.0, 1.0)
	return 0.0

func _duck_overlook_machinery(duck_on: bool) -> void:
	if duck_on == _overlook_audio_ducked:
		return
	var mach_idx: int = AudioServer.get_bus_index("Machinery")
	if duck_on:
		if mach_idx >= 0:
			_overlook_saved_mach_db = AudioServer.get_bus_volume_db(mach_idx)
			AudioServer.set_bus_volume_db(mach_idx, _overlook_saved_mach_db - 3.5)
		_overlook_audio_ducked = true
	else:
		if mach_idx >= 0:
			var cur_db: float = AudioServer.get_bus_volume_db(mach_idx)
			if absf(cur_db - (_overlook_saved_mach_db - 3.5)) <= 0.35:
				AudioServer.set_bus_volume_db(mach_idx, _overlook_saved_mach_db)
		_overlook_audio_ducked = false

func _reset_campaign4_overlook_state() -> void:
	_duck_overlook_machinery(false)
	if is_instance_valid(_abyss_titan_node):
		_abyss_titan_node.position = _abyss_titan_base_pos
	if _abyss_titan_molten_mat != null and is_instance_valid(_abyss_titan_molten_mat):
		_abyss_titan_molten_mat.emission_energy_multiplier = 2.6
	_overlook_vista_root = null
	_chasm_omen_mat = null
	_abyss_vista_banner_mi = null
	_overlook_rail_tiles.clear()
	_overlook_rail_set.clear()
	_overlook_vista_center = Vector3.ZERO
	_abyss_titan_node = null
	_abyss_titan_base_pos = TITAN_BASE_POS_DEFAULT
	_abyss_titan_molten_mat = null
	_abyss_titan_pulse_01 = 0.0
	_abyss_titan_pulse_cd = 0.0
	_cam_ots_shoulder_x = 0.0
	_cam_ots_snap_active = false
	_cam_ots_glide_settled = false
	_cam_ots_snap_yaw_deg = 0.0
	_cam_ots_pitch_offset_deg = 0.0
	_cam_ots_capture_guard_t = 0.0
	_cam_ots_arm_dist = CAM_OTS_DIST_M
	_reset_fp_camera_state()
	_set_ots_mouse_captured(false)
	if is_instance_valid(_cam_ots_reticle):
		_cam_ots_reticle.visible = false
	_overlook_pause_t = 0.0
	_overlook_lean_01 = 0.0
	_overlook_active = false
	_overlook_last_player_2d = Vector2.ZERO
	_overlook_has_last_pos = false
	_overlook_whisper_fired_on_pause = false
	_c4_is_foundry = false
	_c4_in_build_snap = false
	_c4_foundry_elapsed = 0.0
	_c4_last_fx_shudder_t = -10.0
	_c4_last_fx_bats_t = -10.0
	_c4_omen_awakening_01 = 0.0

func _cache_campaign4_overlook_refs(is_foundry: bool) -> void:
	_reset_campaign4_overlook_state()
	_c4_is_foundry = is_foundry
	if not is_foundry:
		return
	var vr_v: Variant = _level_data.get("overlook_vista_root")
	if is_instance_valid(vr_v) and vr_v is Node3D:
		_overlook_vista_root = vr_v as Node3D
	var cm_v: Variant = _level_data.get("chasm_omen_mat")
	if cm_v is ShaderMaterial and is_instance_valid(cm_v):
		_chasm_omen_mat = cm_v as ShaderMaterial
	var bm_v: Variant = _level_data.get("abyss_vista_banner_mi")
	if is_instance_valid(bm_v) and bm_v is MeshInstance3D:
		_abyss_vista_banner_mi = bm_v as MeshInstance3D
	var rt_v: Variant = _level_data.get("overlook_rail_tiles", [])
	if rt_v is Array:
		for raw_t in rt_v as Array:
			if raw_t is Vector2i:
				var tp: Vector2i = raw_t as Vector2i
				if not _overlook_rail_set.has(tp):
					_overlook_rail_set[tp] = true
					_overlook_rail_tiles.append(tp)
	var vc_v: Variant = _level_data.get("overlook_vista_center", Vector3.ZERO)
	if vc_v is Vector3 and (vc_v as Vector3).is_finite():
		_overlook_vista_center = vc_v as Vector3
	if is_instance_valid(level_root):
		var tit_n: Node = level_root.get_node_or_null("AbyssBackdrop3D/AbyssColossusTitan_2")
		if tit_n == null:
			var ab_n: Node = level_root.get_node_or_null("AbyssBackdrop3D")
			if is_instance_valid(ab_n):
				for ch_ab in ab_n.get_children():
					if ch_ab is Node3D and str(ch_ab.name).begins_with("AbyssColossusTitan_"):
						tit_n = ch_ab
						break
		if is_instance_valid(tit_n) and tit_n is Node3D:
			_abyss_titan_node = tit_n as Node3D
			_abyss_titan_base_pos = _abyss_titan_node.position
	var tm_v: Variant = _mats.get("_fmat_abyss_titan_molten")
	if tm_v is StandardMaterial3D and is_instance_valid(tm_v):
		_abyss_titan_molten_mat = tm_v as StandardMaterial3D
	if _chasm_omen_mat != null:
		_chasm_omen_mat.set_shader_parameter("awakening_01", 0.0)
		_chasm_omen_mat.set_shader_parameter("act_heat", _get_foundry_act_heat())
	_sync_overlook_banner_visibility()
	if _outer_siege != null and is_instance_valid(_outer_siege) and _outer_siege.has_method("set_quality_flags"):
		var rm_f: bool = bool(m.get("reduced_motion_enabled")) if (m != null and is_instance_valid(m)) else false
		_outer_siege.call("set_quality_flags", atmosphere_preset == "PERFORMANCE", rm_f)

func _is_player_on_overlook_rail(hp: Vector2i) -> bool:
	if not _c4_is_foundry or _overlook_rail_set.is_empty() or m == null:
		return false
	if hp.x < 0 or hp.y < 0 or m.chasms.has(hp):
		return false
	if _overlook_rail_set.has(hp):
		return true
	var borders_chasm: bool = false
	for off_c in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var nc: Vector2i = hp + off_c
		if nc.x >= 0 and nc.y >= 0 and nc.x < m.map_w and nc.y < m.map_h and m.chasms.has(nc):
			borders_chasm = true
			break
	if not borders_chasm:
		return false
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			if _overlook_rail_set.has(Vector2i(hp.x + dx, hp.y + dy)):
				return true
	return false

func _is_player_in_combat_for_overlook() -> bool:
	if m == null or not is_instance_valid(m):
		return false
	if m.sfx != null and bool(m.sfx.get("_was_in_combat")):
		return true
	if m.realtime != null:
		var rt_ic: Variant = m.realtime.get("in_combat")
		if rt_ic is bool and bool(rt_ic):
			return true
	var pw: Vector2 = m.player_ent.get("wpos", Vector2.ZERO)
	const ALERT_R2: float = (7.5 * TILE_SIZE) * (7.5 * TILE_SIZE)
	var has_eng_fn: bool = m.has_method("is_monster_player_engaged")
	for e_ov in m.entities:
		if not (e_ov is Dictionary):
			continue
		var ed := e_ov as Dictionary
		if str(ed.get("kind", "")) != "MONSTER" or int(ed.get("hp", 0)) <= 0:
			continue
		var is_eng: bool = has_eng_fn and bool(m.call("is_monster_player_engaged", ed))
		if str(ed.get("alert", "")) == "HOSTILE" or is_eng:
			var ew: Vector2 = ed["wpos"] if ed.has("wpos") else m._grid_to_world(ed.get("pos", Vector2i.ZERO))
			if is_eng or ew.distance_squared_to(pw) <= ALERT_R2:
				return true
	return false

func _step_overlook_rail_lean(delta: float, is_mm_edit: bool, modal_up: bool, rm_on: bool, crane_override: bool, focus_y: float) -> void:
	if _c4_in_build_snap:
		return
	var eligible: bool = (
		_c4_is_foundry
		and not is_mm_edit
		and not modal_up
		and not rm_on
		and not crane_override
		and m != null
		and not bool(m.intro_pan_active)
		and not _cam_peek_active
		and not bool(m.get("clip_mode"))
		and not m.player_ent.is_empty()
		and not _overlook_rail_set.is_empty()
	)
	var moved: bool = false
	var on_rail: bool = false
	var in_combat: bool = false
	var cur_pw_ov: Vector2 = Vector2.ZERO
	if eligible:
		cur_pw_ov = m.player_ent.get("wpos", Vector2.ZERO)
		var pv_ov: Vector2 = m.player_ent.get("vel", Vector2.ZERO)
		if _overlook_has_last_pos and cur_pw_ov.distance_squared_to(_overlook_last_player_2d) > 4.0:
			moved = true
		if pv_ov.length_squared() > 16.0:
			moved = true
		_overlook_last_player_2d = cur_pw_ov
		_overlook_has_last_pos = true
		var hp_ov: Vector2i = m.player_ent.get("pos", Vector2i(-1, -1))
		on_rail = _is_player_on_overlook_rail(hp_ov)
		if on_rail and not moved:
			in_combat = _is_player_in_combat_for_overlook()
	else:
		_overlook_has_last_pos = false

	if eligible and on_rail and not moved and not in_combat:
		_overlook_pause_t += maxf(0.0, delta)
		if _overlook_pause_t >= OVERLOOK_PAUSE_SEC:
			if not _overlook_active:
				_overlook_active = true
				_duck_overlook_machinery(true)
			if not _overlook_whisper_fired_on_pause:
				_overlook_whisper_fired_on_pause = true
				var lv: Variant = m.get("living")
				if lv != null and lv.has_method("on_overlook_vista_enter"):
					var hid: String = ""
					var hd_v: Variant = m.get("hero_data")
					if hd_v is Dictionary:
						hid = str((hd_v as Dictionary).get("id", ""))
					if hid == "":
						hid = str(m.player_ent.get("hero_id", ""))
					var pw3 := Vector3(cur_pw_ov.x * SCALE_2D_TO_3D, focus_y, cur_pw_ov.y * SCALE_2D_TO_3D)
					lv.call("on_overlook_vista_enter", hid, pw3)
	else:
		if _overlook_active:
			_overlook_active = false
			_duck_overlook_machinery(false)
		_overlook_pause_t = 0.0
		_overlook_whisper_fired_on_pause = false

	if rm_on or not _c4_is_foundry or is_mm_edit or (m != null and bool(m.intro_pan_active)):
		_overlook_lean_01 = 0.0
	else:
		var dt_l: float = maxf(0.0, delta)
		_overlook_lean_01 = move_toward(_overlook_lean_01, 1.0 if _overlook_active else 0.0, dt_l * (2.1 if _overlook_active else 4.8))

func _get_c4_shudder_sway() -> float:
	if not _c4_is_foundry or not (is_instance_valid(wow_vfx) and wow_vfx is Node):
		return 0.0
	if m != null and bool(m.get("reduced_motion_enabled")):
		return 0.0
	if wow_vfx.has_method("get_structural_shudder_offset"):
		return float(wow_vfx.call("get_structural_shudder_offset"))
	return 0.0

func _trigger_c4_shudder_and_bats(origin_3d: Vector3, strength: float = 1.0, allow_bats: bool = true) -> void:
	if not _c4_is_foundry or not (is_instance_valid(wow_vfx) and wow_vfx is Node):
		return
	if (_time - _c4_last_fx_shudder_t) >= 0.35:
		_c4_last_fx_shudder_t = _time
		if wow_vfx.has_method("trigger_structural_shudder"):
			wow_vfx.call("trigger_structural_shudder", origin_3d, strength)
	if allow_bats and atmosphere_preset != "PERFORMANCE" and (_time - _c4_last_fx_bats_t) >= 4.5:
		_c4_last_fx_bats_t = _time
		if wow_vfx.has_method("trigger_chasm_bats"):
			var bat_orig: Vector3 = _overlook_vista_center if _overlook_vista_center != Vector3.ZERO else origin_3d
			wow_vfx.call("trigger_chasm_bats", bat_orig)

func _step_campaign4_awakening(delta: float) -> void:
	if not _c4_is_foundry:
		return
	var dt: float = maxf(0.0, delta)
	_c4_foundry_elapsed += dt
	if _abyss_titan_pulse_cd > 0.0:
		_abyss_titan_pulse_cd = maxf(0.0, _abyss_titan_pulse_cd - dt)
	var act_heat: float = _get_foundry_act_heat()
	var cyc: float = fposmod(_c4_foundry_elapsed, TITAN_PULSE_PERIOD_SEC) / TITAN_PULSE_PERIOD_SEC
	var crest: float = maxf(0.0, 1.0 - absf(cyc - 0.72) / 0.14)
	var crest_s: float = crest * crest * (3.0 - 2.0 * crest)
	var breath_s: float = 0.5 - 0.5 * cos(cyc * TAU)
	var pulse_01: float = clampf(0.18 * breath_s + 0.82 * crest_s, 0.0, 1.0)
	_abyss_titan_pulse_01 = pulse_01

	if _abyss_titan_molten_mat != null and is_instance_valid(_abyss_titan_molten_mat):
		var base_em: float = lerpf(2.45, 3.15, act_heat)
		var peak_em: float = lerpf(4.25, 5.10, act_heat)
		_abyss_titan_molten_mat.emission_energy_multiplier = clampf(lerpf(base_em, peak_em, pulse_01), 2.40, 5.15)

	if is_instance_valid(_abyss_titan_node):
		if _time > 0.05 and _c4_foundry_elapsed > 0.05:
			var heave_amp: float = lerpf(0.16, 0.28, act_heat)
			_abyss_titan_node.position = _abyss_titan_base_pos + Vector3(0.0, sin(cyc * TAU) * heave_amp, 0.0)
		else:
			_abyss_titan_node.position = _abyss_titan_base_pos

	if crest_s > 0.85 and _abyss_titan_pulse_cd <= 0.0 and _c4_foundry_elapsed > 1.0 and atmosphere_preset != "PERFORMANCE":
		if act_heat >= 0.45 or fposmod(_c4_foundry_elapsed, TITAN_PULSE_PERIOD_SEC * 2.0) >= TITAN_PULSE_PERIOD_SEC:
			_abyss_titan_pulse_cd = 12.0
			_trigger_c4_shudder_and_bats(_abyss_titan_base_pos, lerpf(0.45, 0.90, act_heat), true)

	if _chasm_omen_mat != null and is_instance_valid(_chasm_omen_mat):
		var tgt_awaken: float = 1.0 if _overlook_active else 0.0
		_c4_omen_awakening_01 = move_toward(_c4_omen_awakening_01, tgt_awaken, dt * (1.15 if _overlook_active else 0.85))
		_chasm_omen_mat.set_shader_parameter("awakening_01", _c4_omen_awakening_01)
		_chasm_omen_mat.set_shader_parameter("act_heat", act_heat)
