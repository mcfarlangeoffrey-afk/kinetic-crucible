extends SubViewport
class_name CharacterRig3D

signal foot_planted(side: int, world_pos: Vector3, impact_speed: float)

## High-Craft Dark-Fantasy 3D-to-2D Articulated Character Rig for Kinetic Crucible (Godot 4.7)
## - Loads rigged .glb skeletons from res://models/{hero_knight,hero_barbarian,hero_rogue,hero_mage,goblin,orc,caster,boss,ally}.glb
## - Strips overlapping KayKit clutter (stacked shields, stacked 1H/2H weapons, beer mug, stiff paper cape)
## - Mounts per-hero custom sculpted forged weapons, offhands, pauldrons, glowing visors/eyes,
##   articulated wind-reactive cloaks, and a live [L]-toggleable Crucible Hip Lantern directly onto Skeleton3D bones!
## - Drives full real-time action animations: 3-hit melee combos, Dark Messiah Kick, Dodge-Roll Dash,
##   Coin Toss Throw, Context Interact, Spellcast, Brace Block, and dynamic stride sway!

const HERO_PROFILES: Dictionary = {
	"crag_forge": {
		"model": "hero_barbarian",
		"gender": "MALE",
		"hair_color": Color("#5c361e"),
		"hair_style": "BEARD",
		"scale": Vector3(0.98, 1.24, 0.98),
		"head_scale": Vector3(0.69, 0.76, 0.73),
		"style": "2H",
		"weapon": "FORGE_MAUL",
		"offhand": "NONE",
		"head_accent": "FORGE_HORNS",
		"pauldrons": "BRUTE",
		"armor_tint": Color("#9ca3af"),
		"armor_metal": 0.54,
		"armor_rough": 0.44,
		"trim_color": Color("#b4642d"),
		"cloak_color": Color("#4a3428"),
		"cloak_trim": Color("#a15524"),
		"glow_color": Color("#f97316"),
		"visor_color": Color("#fb923c"),
		"hide_hat": false,
	},
	"night_veil": {
		"model": "hero_rogue",
		"gender": "FEMALE",
		"hair_color": Color("#dce6f5"),
		"hair_style": "HIGH_BRAID",
		"scale": Vector3(0.83, 1.15, 0.83),
		"head_scale": Vector3(0.84, 0.78, 0.84),
		"style": "DUAL",
		"weapon": "RIME_DIRK",
		"offhand": "RIME_OFFHAND_DIRK",
		"head_accent": "HOOD_EYES",
		"pauldrons": "ROGUE",
		"armor_tint": Color("#7c8ba6"),
		"armor_metal": 0.16,
		"armor_rough": 0.70,
		"trim_color": Color("#94a3b8"),
		"cloak_color": Color("#232142"),
		"cloak_trim": Color("#60a5fa"),
		"glow_color": Color("#38bdf8"),
		"visor_color": Color("#38bdf8"),
		"hide_hat": false,
	},
	"cinder_pact": {
		"model": "hero_knight",
		"gender": "MALE",
		"hair_color": Color("#2a1d17"),
		"hair_style": "HELM",
		"scale": Vector3(0.92, 1.18, 0.92),
		"head_scale": Vector3(0.72, 0.77, 0.75),
		"style": "1H",
		"weapon": "ALCHEMIST_BELLOWS",
		"offhand": "OIL_FLASK",
		"back_gear": "ALCHEMIST_PACK",
		"head_accent": "NONE",
		"pauldrons": "KNIGHT",
		"armor_tint": Color("#8e7464"),
		"armor_metal": 0.56,
		"armor_rough": 0.40,
		"trim_color": Color("#d48b36"),
		"cloak_color": Color("#5c1816"),
		"cloak_trim": Color("#d4943a"),
		"glow_color": Color("#f97316"),
		"visor_color": Color("#a3e635"),
		"hide_hat": false,
	},
	"rime_court": {
		"model": "hero_mage",
		"gender": "FEMALE",
		"hair_color": Color("#e8effa"),
		"hair_style": "FLOWING_LONG",
		"scale": Vector3(0.84, 1.16, 0.84),
		"head_scale": Vector3(0.84, 0.78, 0.84),
		"style": "CASTER",
		"weapon": "SPIRE_STAFF",
		"offhand": "FROST_GRIMOIRE",
		"head_accent": "MAGE_RING",
		"pauldrons": "MAGE",
		"armor_tint": Color("#cad8ea"),
		"armor_metal": 0.14,
		"armor_rough": 0.68,
		"trim_color": Color("#cbd5e1"),
		"cloak_color": Color("#1c3664"),
		"cloak_trim": Color("#93c5fd"),
		"glow_color": Color("#60a5fa"),
		"visor_color": Color("#7dd3fc"),
		"hide_hat": false,
	},
}

const KAYKIT_CLUTTER_NODES: Array[String] = [
	"1h_sword", "2h_sword", "1h_sword_offhand",
	"badge_shield", "rectangle_shield", "round_shield", "spike_shield",
	"1h_axe", "2h_axe", "1h_axe_offhand", "barbarian_round_shield", "mug",
	"1h_crossbow", "2h_crossbow", "knife", "knife_offhand", "throwable",
	"1h_wand", "2h_staff", "spellbook", "spellbook_open",
]

const KAYKIT_CAPE_NODES: Array[String] = [
	"knight_cape", "barbarian_cape", "rogue_cape", "mage_cape",
]

static var _shared_hero_env: Environment = null
static var _shared_npc_env: Environment = null
static var _shared_cathedral_hdri: Texture2D = null

static func _get_cathedral_hdri() -> Texture2D:
	if _shared_cathedral_hdri != null:
		return _shared_cathedral_hdri
	var p := "res://art/env/cathedral_hdri_1k.hdr"
	if ResourceLoader.exists(p):
		_shared_cathedral_hdri = load(p) as Texture2D
	return _shared_cathedral_hdri

static func _get_shared_env(is_hero: bool) -> Environment:
	var cached: Environment = _shared_hero_env if is_hero else _shared_npc_env
	if cached != null:
		return cached
	var e_res := Environment.new()
	var sky := Sky.new()
	var hdri: Texture2D = _get_cathedral_hdri()
	if hdri != null:
		# REAL Poly Haven CC0 Dark-Cathedral Interior HDRI -> genuine vaulted stone & warm torch IBL on steel, brass, leather & eyes!
		var pmat := PanoramaSkyMaterial.new()
		pmat.panorama = hdri
		pmat.energy_multiplier = 0.62 if is_hero else 0.55
		sky.sky_material = pmat
	else:
		var psky := ProceduralSkyMaterial.new()
		psky.sky_top_color = Color("#1e2a3f")
		psky.sky_horizon_color = Color("#b87c44")
		psky.ground_horizon_color = Color("#281f1a")
		psky.ground_bottom_color = Color("#0b1019")
		psky.sky_curve = 0.24
		psky.ground_curve = 0.14
		sky.sky_material = psky
	e_res.sky = sky
	e_res.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e_res.ambient_light_sky_contribution = 0.88
	e_res.ambient_light_color = Color("#3a465c")
	# Restrained cinematic chiaroscuro fill (0.34 instead of washed-out 0.94 -> deep dramatic shadows & 3D form!)
	e_res.ambient_light_energy = 0.34 if is_hero else 0.42
	e_res.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e_res.tonemap_mode = Environment.TONE_MAPPER_AGX
	e_res.tonemap_exposure = 1.04
	if is_hero:
		_shared_hero_env = e_res
	else:
		_shared_npc_env = e_res
	return e_res

var archetype: String = "HERO"
var hero_id: String = "crag_forge"
var hero_gender: String = "MALE"
var hero_style: String = "1H"
var hero_head_scale: Vector3 = Vector3(0.76, 0.78, 0.76)
var rig_root: Node3D
var key_light_3d: DirectionalLight3D = null
var rim_light_3d: DirectionalLight3D = null
var fill_light_3d: DirectionalLight3D = null
var glb_anim_player: AnimationPlayer = null
var glb_skeleton: Skeleton3D = null
var glb_head_bone: int = -1
var glb_hips_bone: int = -1
var glb_spine_bone: int = -1
var glb_chest_bone: int = -1
var glb_arm_l_bone: int = -1
var glb_arm_r_bone: int = -1
var glb_forearm_l_bone: int = -1
var glb_forearm_r_bone: int = -1
var glb_thigh_l_bone: int = -1
var glb_thigh_r_bone: int = -1
var glb_calf_l_bone: int = -1
var glb_calf_r_bone: int = -1
var glb_foot_l_bone: int = -1
var glb_foot_r_bone: int = -1
var glb_toes_l_bone: int = -1
var glb_toes_r_bone: int = -1
var glb_hand_l_bone: int = -1
var glb_hand_r_bone: int = -1
var glb_model_inst: Node3D = null
var _rest_foot_l_y: float = 0.08
var _rest_foot_r_y: float = 0.08
var _rest_toes_l_y: float = 0.04
var _rest_toes_r_y: float = 0.04
var _ground_sink_y: float = 0.0
var _ground_initialized: bool = false

# Dynamic custom hero attachments (mounted to Skeleton3D bones!)
var cape_pivot: Node3D = null
var hair_pivot: Node3D = null
var skirt_root: Node3D = null
var lantern_pivot: Node3D = null
var lantern_flame_mesh: MeshInstance3D = null
var lantern_omni: OmniLight3D = null
var lantern_lit_state: bool = true
var suppress_local_lantern_light: bool = false
var spinning_focus_node: Node3D = null
var spinning_focus_base_y: float = 0.0
var _wpn_2h_root: Node3D = null
var _wpn_2h_rest_basis: Basis = Basis.IDENTITY
var _wpn_2h_grip_socket: Marker3D = null
var active_profile: Dictionary = {}
var _hero_shader_mats: Array[ShaderMaterial] = []
var _hero_body_accent_mats: Array[ShaderMaterial] = []
var _hero_accent_mats: Array[ShaderMaterial] = []
var _vesper_vial_mats: Array[Material] = []
var _gear_attach_nodes: Array[Node3D] = []
var _doll_readiness: float = 0.0
var _doll_vesper_reagent: String = ""
var _doll_stealth_conceal: float = 0.0
var _doll_vial_col: Color = Color(0.95, 0.56, 0.12)
var _doll_vial_col_init: bool = false
var _focus_spin_angle: float = 0.0
var overseer_regalia_built: bool = false
var _overseer_crown_node: Node3D = null
var _crown_visible_pref: bool = true
var _wpn_l_node: Node3D = null
var _fallback_weapon_mi: MeshInstance3D = null
var _tempered_weapon_active: bool = false
var _tempered_saved_mats: Array = []       # Array[{ "mi": MeshInstance3D, "orig_override": Material, "orig_surfaces": Array }]
var _tempered_live_mats: Array = []        # Array[Material] duplicated tempered materials for subtle pulse & clean teardown
var _tempered_primary_mi: MeshInstance3D = null
var _tempered_primary_head_local: Vector3 = Vector3.ZERO
const _BOSS_P2_PARAM_KEYS: Array[StringName] = [
	&"mat_class",
	&"emission_color",
	&"emission_energy",
	&"is_hero_doll",
	&"rim_boost",
	&"hero_rim_col",
	&"hero_accent_col",
	&"hero_accent_amt",
	&"fire_glow",
	&"tempered_amount",
	&"tempered_axis",
	&"tempered_min",
	&"tempered_max",
]
var _boss_phase2_glow_active: bool = false
var _boss_p2_saved_sm: Array = []      # Array[{ "sm": ShaderMaterial, "has_emit_tex": bool, "has_metal_tex": bool, "mat_class": int, "params": Dictionary }]
var _boss_p2_weapon_mats: Dictionary = {} # Material -> true (excluded from Phase 2 glow / fire_glow floor)
var _boss_p2_saved_std: Array = []     # Array[{ "mi": MeshInstance3D, "orig_override": Material, "orig_surfaces": Array }]
var _boss_p2_live_std: Array = []      # Array[{ "mat": StandardMaterial3D, "tier": int }] (0=fallback, 1=crown_metal, 2=emissive_gem)
var _ledge_teeter_active: bool = false
var _ledge_teeter_blend: float = 0.0
var _ledge_teeter_phase: float = 0.0
var showcase_dais_built: bool = false
var cam_3d: Camera3D = null

func _exit_tree() -> void:
	set_tempered_weapon(false)
	if not _tempered_live_mats.is_empty() or not _tempered_saved_mats.is_empty():
		_restore_tempered_weapon_mats()
	set_boss_phase2_glow(false)
	if not _boss_p2_saved_sm.is_empty() or not _boss_p2_saved_std.is_empty() or not _boss_p2_live_std.is_empty():
		_restore_boss_phase2_glow()
	_tempered_primary_mi = null
	_tempered_primary_head_local = Vector3.ZERO
	_overseer_crown_node = null
	_wpn_l_node = null
	_fallback_weapon_mi = null
	_ledge_teeter_active = false
	_ledge_teeter_blend = 0.0
	_hero_shader_mats.clear()
	_hero_body_accent_mats.clear()
	_hero_accent_mats.clear()
	_vesper_vial_mats.clear()
	_gear_attach_nodes.clear()

# Procedural fallback rig nodes
var pelvis: Node3D
var torso: Node3D
var head: Node3D
var cape: Node3D
var left_leg: Node3D
var right_leg: Node3D
var left_arm: Node3D
var right_arm: Node3D

# Animation timers & state
var anim_time: float = 0.0
var walk_timer: float = 0.0
var attack_timer: float = 0.0
var kick_timer: float = 0.0
var dash_timer: float = 0.0
var throw_timer: float = 0.0
var interact_timer: float = 0.0
var cast_timer: float = 0.0
var hit_timer: float = 0.0
var jump_timer: float = 0.0
var is_braced: bool = false
var showcase_spin: bool = false
var target_yaw: float = 0.0
var current_yaw: float = 0.0
var ots_snappy_turn: bool = false
var _last_glb_anim: String = ""
var _attack_combo_step: int = 0
var _cast_variant: int = 0
var _anim_entries: Array = []
var _anim_cache: Dictionary = {}
var _urgent_render: bool = false
var _rig_sleeping: bool = false

# Organic Living Locomotion, Asymmetric Breathing & Momentum Lean State
var _personality_seed: float = 0.0
var _breath_phase: float = 0.0
var _exertion: float = 0.0
var _loco_vel: Vector2 = Vector2.ZERO
var _loco_aim: Vector2 = Vector2.ZERO
var _loco_max_spd: float = 200.0
var _loco_speed: float = 0.0
var _prev_loco_speed: float = 0.0
var _has_loco_feed: bool = false
var _stride_phase: float = 0.0
var _yaw_vel: float = 0.0
var _lean_pitch: float = 0.0
var _lean_vel: float = 0.0
var _bank_roll: float = 0.0
var _bank_vel: float = 0.0
var _land_drop: float = 0.0
var _land_vel: float = 0.0
var _cloak_pitch: float = 0.0
var _cloak_vel: float = 0.0
var _stop_settle: float = 0.0
var _move_sustained_t: float = 0.0
var _peak_run_commit: float = 0.0
var _is_sprinting_gait: bool = false
var _momentum_stride_amt: float = 0.0
var _momentum_stride_smooth: float = 0.0
var _step_foot_alt: bool = false
var _step_pause_t: float = 9.0
var _was_idle_frame: bool = true
var _idle_blend: float = 1.0
var _fem_gait_blend: float = 0.0
var _head_look_yaw: float = 0.0
var _head_look_pitch: float = 0.0
var _chest_twist_yaw: float = 0.0
var _last_breath_val: float = 0.0
var _prev_living_rot: Dictionary = {} # int bone_idx -> Quaternion
var _prev_living_pos: Dictionary = {} # int bone_idx -> Vector3
static var _rig_spawn_seq: int = 0

# AAA Adult-Humanoid Shared AnimationLibrary, Upper/Lower Body Split, Kinetic Combat & Micro-Life State
static var _aaa_meta: Dictionary = {}
static var _aaa_meta_loaded: bool = false
static var _aaa_raw_lib: AnimationLibrary = null
static var _aaa_raw_loaded: bool = false
static var _aaa_ref_hips_rest: Vector3 = Vector3(0.0, 1.137, 0.0)
static var _aaa_lib_cache: Dictionary = {} # cache_key -> AnimationLibrary

const FOUNDRY_ANIM_GLB_PATH: String = "res://models/animations/foundry_aaa_anims.glb"
const FOUNDRY_CLIP_LOOPS: Dictionary = {
	"Flume_Slide": true,
	"Flume_Catch_Vault": false,
	"Zipline_Hang": true,
	"Wheel_Crank_Heavy": false,
	"Boss_Forge_Inspect": true,
	"Boss_Armor_Shatter_Roar": false,
	"Guard_Check_Gauge": true,
	"Guard_Heft_Keg": true,
}
static var _foundry_raw_lib: AnimationLibrary = null
static var _foundry_raw_loaded: bool = false
static var _foundry_ref_hips_rest: Vector3 = Vector3(0.0, 1.137, 0.0)
static var _foundry_clip_names: Dictionary = {} # bare clip name -> true

const FOUNDRY_V2_ANIM_GLB_PATH: String = "res://models/foundry/animations/foundry_combat_v2_anims.glb"
const FOUNDRY_V2_CLIP_LOOPS: Dictionary = {
	"Hero_Cleave_Combo1": false,
	"Hero_Cleave_Combo2": false,
	"Hero_Heavy_Slam_Charge": false,
	"Hero_Heavy_Slam_Release": false,
	"Hero_Parry_Brace": false,
	"Hero_Parry_Riposte": false,
	"Hero_Kick_Spartan": false,
	"Kael_Heavy_Slam_Windup": false,
	"Kael_Heavy_Slam_Impact": false,
	"Kael_Armor_Shatter_P2": false,
	"Enemy_Light_Windup": false,
	"Enemy_Stagger_Loop": true,
	"Enemy_Poise_Break_Fall": false,
}
static var _foundry_v2_raw_lib: AnimationLibrary = null
static var _foundry_v2_raw_loaded: bool = false
static var _foundry_v2_ref_hips_rest: Vector3 = Vector3(0.0, 1.137, 0.0)
static var _foundry_v2_clip_names: Dictionary = {} # bare clip name -> true
static var _aaa_v2_lib_cache: Dictionary = {} # cache_key -> AnimationLibrary

var _model_cache_key: String = ""
var _aaa_lib_mounted: bool = false
var _foundry_lib_mounted: bool = false
var _foundry_v2_lib_mounted: bool = false
var _combat_soot_grime: float = 0.0
var _combat_ember_grime: float = 0.0
var _work_idle_clip: String = ""
var _work_idle_active: bool = false
var _foundry_action_clip: String = ""
var _foundry_action_elapsed: float = 0.0
var _foundry_action_hold_sec: float = -1.0
var _foundry_action_clip_len: float = 0.0
var _foundry_action_is_loop: bool = false
var _upper_anim_player: AnimationPlayer = null
var _upper_clip_name: String = ""
var _upper_elapsed: float = 0.0
var _upper_duration: float = 0.0
var _upper_cancel_t: float = 0.0
var _upper_blend_w: float = 0.0
var _upper_weight_class: int = 1 # 0=Light(Nyx/Goblin), 1=Medium(Vesper/Seraphina/Warden), 2=Heavy(Torvald/Brute/Boss)
var _lower_bone_indices: Array[int] = []
var _upper_bone_indices: Array[int] = []

var _full_action_clip: String = ""
var _full_action_elapsed: float = 0.0
var _full_action_duration: float = 0.0
var _full_action_cancel_t: float = 0.0
var _full_action_weight: int = 1
var _windup_active: bool = false
var _windup_kind: String = ""
var _windup_timer: float = 0.0
var _turn_pivot_timer: float = 0.0
var _turn_pivot_dir: int = 0 # +1 left, -1 right
var _turn_pivot_cd: float = 0.0

var _hitstop_timer: float = 0.0
var _recoil_val: float = 0.0
var _recoil_vel: float = 0.0
var _hit_pitch: float = 0.0
var _hit_pitch_vel: float = 0.0
var _hit_roll: float = 0.0
var _hit_roll_vel: float = 0.0
var _hit_yaw: float = 0.0
var _hit_yaw_vel: float = 0.0
var _vitality_ratio: float = 1.0
var _saccade_timer: float = 0.0
var _saccade_target_yaw: float = 0.0
var _saccade_target_pitch: float = 0.0
var _combo_reset_timer: float = 0.0
const WORLD_M_PER_PX: float = 1.50 / 48.0
const MOCAP_MAX_RUN_M_S: float = 1.78

# 4-Pillar Natural Human Movement Foundation (Motion Matching + C1 Inertialization + Ramp/Grip IK + PD-Springs)
var _wpn_r_node: Node3D = null
var _handslot_r_bone: int = -1
var _motion_matcher: MotionMatcher = null
var _loco_warper: LocomotionWarper = null
var _ik_solver: AnalyticalIKSolver = null
var _phys_springs: PhysicalPoseSprings = null
var _core_bone_indices: PackedInt32Array = PackedInt32Array()
var _terrain_sampler: Callable = Callable()
var _world_pos_3d: Vector3 = Vector3.ZERO
var _has_world_pos_3d: bool = false
var _surface_kind: String = ""
var _lod_tier: int = 0
var _grounded_3d: bool = true
var _desired_loco_vel: Vector2 = Vector2.ZERO
var _has_desired_vel: bool = false
var _motion_cpu_us: int = 0
var _pending_foot_events: Array = []
var _pending_scuff_events: Array = []
var _brake_scuff_cd: float = 0.0
var _turn_pivot_just_started: bool = false
var _motion_foundation_used_frame: bool = false
var _last_near_chasm: bool = false
var _last_chasm_dir_w: Vector2 = Vector2.ZERO
var _last_terrain_normal: Vector3 = Vector3.UP
var _loco_move_hold_t: float = 1.0
var _loco_is_creep_tap: bool = false
var _was_full_body_busy: bool = false
var _combat_exit_blend: float = 1.0
var _wpn_lag_x: float = 0.0
var _wpn_lag_vx: float = 0.0
var _wpn_lag_z: float = 0.0
var _wpn_lag_vz: float = 0.0

static func get_hero_model_key(h_data: Dictionary) -> String:
	var hid: String = str(h_data.get("id", ""))
	if HERO_PROFILES.has(hid):
		return str(HERO_PROFILES[hid]["model"])
	var arch_s: String = str(h_data.get("archetype", "")).to_upper()
	if arch_s.contains("STEALTH") or arch_s.contains("ROGUE") or arch_s.contains("ASSASSIN"):
		return "hero_rogue"
	if arch_s.contains("MAGE") or arch_s.contains("CASTER") or arch_s.contains("ARCANE"):
		return "hero_mage"
	return "hero_knight"

static func get_hero_profile(p_hero_id: String, model_override: String = "") -> Dictionary:
	if HERO_PROFILES.has(p_hero_id):
		return HERO_PROFILES[p_hero_id]
	match model_override:
		"hero_barbarian": return HERO_PROFILES["crag_forge"]
		"hero_rogue": return HERO_PROFILES["night_veil"]
		"hero_mage": return HERO_PROFILES["rime_court"]
		"hero_knight": return HERO_PROFILES["cinder_pact"]
		_: return HERO_PROFILES["crag_forge"]

func setup(arch: String, px_size: int = 192, model_override: String = "", p_hero_id: String = "") -> void:
	# Run STRICTLY AFTER Diorama3DRenderer (priority 10) updates mount.position so World-Space Foot-Lock IK
	# pins boots to exact current-frame world coordinates with 0.0 mm post-IK drag!
	process_priority = 20
	archetype = arch
	hero_id = p_hero_id if p_hero_id != "" else ("crag_forge" if arch == "HERO" else "")
	_rig_spawn_seq += 1
	# Golden-angle phase spacing guarantees nearby guards/heroes NEVER breathe or sway in creepy lockstep!
	_personality_seed = fmod(float(_rig_spawn_seq) * 2.3999632, TAU)
	_breath_phase = fmod(_personality_seed / TAU, 1.0)
	active_profile = get_hero_profile(hero_id, model_override) if arch == "HERO" else {}
	if not active_profile.is_empty():
		hero_gender = str(active_profile.get("gender", "MALE"))
		hero_style = str(active_profile.get("style", "1H"))
		hero_head_scale = active_profile.get("head_scale", Vector3(0.76, 0.78, 0.76))
	else:
		hero_gender = "MALE"
		hero_style = "1H"
		hero_head_scale = Vector3(0.72, 0.72, 0.72)

	size = Vector2i(px_size, px_size)
	transparent_bg = true
	own_world_3d = true
	# Already supersampled (1.5x-1.85x) with LINEAR downsampling + 1px silhouette outline; disabling MSAA_4X avoids costly per-frame FBO resolves on Intel Iris Xe!
	msaa_3d = Viewport.MSAA_DISABLED
	render_target_update_mode = SubViewport.UPDATE_ALWAYS

	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.55 if arch == "BOSS" else (3.15 if arch == "ORC" else (3.10 if arch == "HERO" else 3.0))
	cam.position = Vector3(0.0, 2.75, 3.55) if arch == "HERO" else Vector3(0.0, 2.85, 3.45)
	cam.look_at_from_position(cam.position, Vector3(0.0, 1.15, 0.0), Vector3.UP)
	add_child(cam)
	cam_3d = cam

	# Gritty Diablo / Dark Souls Chiaroscuro 3-Point 3D Lighting (warm key + cool steel rim + subtle under-fill!)
	key_light_3d = DirectionalLight3D.new()
	key_light_3d.light_color = Color("#ffdfb0") if arch == "HERO" else Color("#ffd599")
	key_light_3d.light_energy = 1.42 if arch == "HERO" else 1.55
	key_light_3d.rotation_degrees = Vector3(-34.0, 38.0, 0.0)
	add_child(key_light_3d)

	rim_light_3d = DirectionalLight3D.new()
	rim_light_3d.light_color = Color("#bae6fd") if arch == "HERO" else Color("#94a3b8")
	rim_light_3d.light_energy = 1.55 if arch == "HERO" else 1.25
	rim_light_3d.rotation_degrees = Vector3(-18.0, -144.0, 0.0)
	add_child(rim_light_3d)

	if arch == "HERO":
		fill_light_3d = DirectionalLight3D.new()
		fill_light_3d.light_color = Color("#7c93b8")
		fill_light_3d.light_energy = 0.42
		fill_light_3d.rotation_degrees = Vector3(24.0, -45.0, 0.0)
		add_child(fill_light_3d)

	var env := WorldEnvironment.new()
	env.environment = _get_shared_env(arch == "HERO")
	add_child(env)

	rig_root = Node3D.new()
	add_child(rig_root)

	# 1. Load pro rigged .glb model from res://models/
	var fallback_key: String = arch.to_lower()
	if arch == "HERO" and not active_profile.is_empty():
		fallback_key = str(active_profile["model"])
	elif arch == "ARC_ZEALOT":
		fallback_key = "caster"
	elif arch in ["POWDER_BEARER", "MARKSMAN"]:
		fallback_key = "goblin"
	elif arch in ["SHIELD_WARDEN", "FOUNDRY_BRUTE"]:
		fallback_key = "orc"
	var model_key: String = model_override if model_override != "" else fallback_key
	if arch == "HERO" and p_hero_id != "" and HERO_PROFILES.has(p_hero_id):
		model_key = str(HERO_PROFILES[p_hero_id]["model"])
	var glb_path: String = "res://models/%s.glb" % model_key
	if not ResourceLoader.exists(glb_path):
		glb_path = "res://models/%s.glb" % fallback_key
	if ResourceLoader.exists(glb_path):
		var packed := load(glb_path) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			if arch == "HERO" and not active_profile.is_empty():
				inst.scale = active_profile.get("scale", Vector3(0.88, 1.16, 0.88))
			elif arch == "BOSS":
				inst.scale = Vector3(1.16, 1.42, 1.16)
			elif arch == "FOUNDRY_BRUTE":
				inst.scale = Vector3(1.08, 1.32, 1.08)
			elif arch in ["ORC", "SHIELD_WARDEN"]:
				inst.scale = Vector3(0.98, 1.24, 0.98)
			elif arch == "ARC_ZEALOT":
				inst.scale = Vector3(0.90, 1.18, 0.90)
			elif arch in ["GOBLIN", "POWDER_BEARER", "MARKSMAN"]:
				inst.scale = Vector3(0.84, 1.06, 0.84)
			else:
				inst.scale = Vector3(0.88, 1.16, 0.88)
			rig_root.add_child(inst)
			glb_model_inst = inst as Node3D
			glb_anim_player = _find_anim_player(inst)
			if glb_anim_player != null:
				# Manual advance inside _process() guarantees exact pose ordering: Animation -> Living Breathing/Lean -> 2H Grip Lock!
				glb_anim_player.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			glb_skeleton = _find_skeleton(inst)
			if glb_skeleton != null:
				glb_head_bone = _find_bone_idx(glb_skeleton, ["head"])
				glb_hips_bone = _find_bone_idx(glb_skeleton, ["hips"])
				glb_spine_bone = _find_bone_idx(glb_skeleton, ["spine"])
				glb_chest_bone = _find_bone_idx(glb_skeleton, ["chest"])
				glb_arm_l_bone = _find_bone_idx(glb_skeleton, ["upperarm.l"])
				glb_arm_r_bone = _find_bone_idx(glb_skeleton, ["upperarm.r"])
				glb_forearm_l_bone = _find_bone_idx(glb_skeleton, ["lowerarm.l"])
				glb_forearm_r_bone = _find_bone_idx(glb_skeleton, ["lowerarm.r"])
				glb_thigh_l_bone = _find_bone_idx(glb_skeleton, ["upperleg.l"])
				glb_thigh_r_bone = _find_bone_idx(glb_skeleton, ["upperleg.r"])
				glb_calf_l_bone = _find_bone_idx(glb_skeleton, ["lowerleg.l"])
				glb_calf_r_bone = _find_bone_idx(glb_skeleton, ["lowerleg.r"])
				glb_foot_l_bone = _find_bone_idx(glb_skeleton, ["foot.l"])
				glb_foot_r_bone = _find_bone_idx(glb_skeleton, ["foot.r"])
				glb_toes_l_bone = _find_bone_idx(glb_skeleton, ["toes.l"])
				glb_toes_r_bone = _find_bone_idx(glb_skeleton, ["toes.r"])
				glb_hand_l_bone = _find_bone_idx(glb_skeleton, ["handslot.l"])
				glb_hand_r_bone = _find_bone_idx(glb_skeleton, ["handslot.r"])
				if glb_foot_l_bone >= 0:
					_rest_foot_l_y = glb_skeleton.get_bone_global_rest(glb_foot_l_bone).origin.y
				if glb_foot_r_bone >= 0:
					_rest_foot_r_y = glb_skeleton.get_bone_global_rest(glb_foot_r_bone).origin.y
				if glb_toes_l_bone >= 0:
					_rest_toes_l_y = glb_skeleton.get_bone_global_rest(glb_toes_l_bone).origin.y
				if glb_toes_r_bone >= 0:
					_rest_toes_r_y = glb_skeleton.get_bone_global_rest(glb_toes_r_bone).origin.y
				if arch in ["GOBLIN", "POWDER_BEARER", "MARKSMAN"] or model_key == "goblin":
					# Empirical skinned-sole calibration for goblin.glb (compensates GROUND_SEAT_BIAS_M + crouched/sneak ankle pitch)
					_rest_foot_l_y += 0.017
					_rest_foot_r_y += 0.017
					_rest_toes_l_y += 0.017
					_rest_toes_r_y += 0.017
			_sanitize_glb_attachments(inst, arch, active_profile)
			_apply_grimdark_materials(inst, arch, active_profile)
			# Artist-sculpted CC0 characters already carry natural heroic human proportions (no chibi KayKit vertical stretching!)
			if _has_baked_pbr_rig:
				if arch == "HERO":
					var h_sc: float = 1.06 if hero_gender == "MALE" else 1.00
					if hero_id in ["crag_forge", "bastion_oath"]:
						h_sc = 1.12
					inst.scale = Vector3(h_sc, h_sc, h_sc)
				elif arch == "BOSS":
					inst.scale = Vector3(1.36, 1.36, 1.36)
				elif arch == "FOUNDRY_BRUTE":
					inst.scale = Vector3(1.22, 1.22, 1.22)
				elif arch in ["ORC", "SHIELD_WARDEN"]:
					inst.scale = Vector3(1.12, 1.12, 1.12)
				elif arch == "ARC_ZEALOT":
					inst.scale = Vector3(1.04, 1.04, 1.04)
				elif arch in ["GOBLIN", "POWDER_BEARER", "MARKSMAN"]:
					inst.scale = Vector3(0.95, 0.95, 0.95)
				else:
					inst.scale = Vector3(1.02, 1.02, 1.02)
			if arch == "HERO":
				_attach_hero_loadout(active_profile)
				_apply_gender_bone_silhouette()
			else:
				_attach_archetype_gear(arch)
			# World LOD activation (lod_bias=0.45) on character body + SHADOW_OFF on all bone-attached gear/weapons/shields/cloaks (main torso keeps shadow!)
			_apply_lod_bias_recursive(inst, 0.45)
			for gn_sh in _gear_attach_nodes:
				if is_instance_valid(gn_sh):
					_disable_gear_shadows_recursive(gn_sh, 0.45)
			_model_cache_key = model_key
			_mount_aaa_animation_library(model_key)
			_configure_glb_loops()
			if arch in ["GOBLIN", "POWDER_BEARER", "MARKSMAN"] or model_key == "goblin":
				if glb_anim_player != null:
					_play_glb_anim_if_exists(_pick_idle_candidates(), 0.88, 0.0)
					glb_anim_player.advance(0.0)
				_update_foot_grounding(0.0)
			return

	# 2. Fallback: sculpted organic dark-fantasy figurine (capsules, domes & tapered blades)
	_build_sculpted_rig()

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for ch in node.get_children():
		var found := _find_skeleton(ch)
		if found != null:
			return found
	return null

func _find_bone_idx(skel: Skeleton3D, candidates: Array) -> int:
	if skel == null:
		return -1
	for c in candidates:
		var cl: String = str(c).to_lower()
		for bi in range(skel.get_bone_count()):
			if skel.get_bone_name(bi).to_lower() == cl:
				return bi
	for c in candidates:
		var cl_u: String = str(c).to_lower().replace(".", "_")
		for bi in range(skel.get_bone_count()):
			var bn: String = skel.get_bone_name(bi).to_lower().replace(".", "_")
			if bn == cl_u or bn.contains(cl_u):
				return bi
	return -1

func _make_bone_attach(bone_candidates: Array) -> Node3D:
	if glb_skeleton != null:
		var bidx: int = _find_bone_idx(glb_skeleton, bone_candidates)
		if bidx >= 0:
			var ba := BoneAttachment3D.new()
			ba.bone_name = glb_skeleton.get_bone_name(bidx)
			glb_skeleton.add_child(ba)
			_gear_attach_nodes.append(ba)
			return ba
	var fallback := Node3D.new()
	rig_root.add_child(fallback)
	_gear_attach_nodes.append(fallback)
	return fallback

static func _apply_lod_bias_recursive(node: Node, bias: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).lod_bias = bias
	for ch in node.get_children():
		_apply_lod_bias_recursive(ch, bias)

static func _disable_gear_shadows_recursive(node: Node, lod_bias_val: float = 0.45) -> void:
	if node is GeometryInstance3D:
		var gi := node as GeometryInstance3D
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gi.lod_bias = lod_bias_val
	for ch in node.get_children():
		_disable_gear_shadows_recursive(ch, lod_bias_val)

func _sanitize_glb_attachments(node: Node, arch: String, profile: Dictionary) -> void:
	# Strips overlapping KayKit weapon/shield/mug/spellbook clutter so every character holds ONE clean curated loadout!
	var nlow: String = node.name.to_lower()
	if node is Node3D:
		if arch == "HERO":
			if nlow in KAYKIT_CLUTTER_NODES or nlow in KAYKIT_CAPE_NODES or nlow == "icosphere":
				(node as Node3D).visible = false
				return
			# Replace the bearded male Mage_Head on Female Mages with our custom sculpted feminine face & flowing hair!
			if str(profile.get("gender", "MALE")) == "FEMALE" and nlow == "mage_head":
				(node as Node3D).visible = false
				return
			if bool(profile.get("hide_hat", false)) and nlow in ["mage_hat", "barbarian_hat", "knight_helmet"]:
				(node as Node3D).visible = false
				return
		elif arch == "BOSS":
			if nlow in ["mug", "1h_axe", "1h_axe_offhand", "barbarian_round_shield", "barbarian_cape"]:
				(node as Node3D).visible = false
				return
		elif arch in ["POWDER_BEARER", "SHIELD_WARDEN", "MARKSMAN", "FOUNDRY_BRUTE", "ARC_ZEALOT"]:
			# Strip overlapping default KayKit offhands/weapons so custom bone-attached enemy gear reads cleanly!
			if arch == "SHIELD_WARDEN" and nlow in ["mug", "1h_axe_offhand", "barbarian_round_shield", "round_shield", "rectangle_shield", "spike_shield", "badge_shield"]:
				(node as Node3D).visible = false
				return
			elif arch == "MARKSMAN" and nlow in ["1h_crossbow", "2h_crossbow", "knife", "knife_offhand", "throwable", "1h_sword", "mug"]:
				(node as Node3D).visible = false
				return
			elif arch == "ARC_ZEALOT" and nlow in ["spellbook", "spellbook_open", "1h_wand"]:
				(node as Node3D).visible = false
				return
			elif arch in ["POWDER_BEARER", "FOUNDRY_BRUTE"] and nlow in ["mug", "barbarian_cape", "rogue_cape"]:
				(node as Node3D).visible = false
				return
		elif arch == "ALLY":
			if nlow in ["1h_wand", "spellbook"]:
				(node as Node3D).visible = false
				return
		elif arch == "STATUE":
			if nlow in ["2h_sword", "1h_sword_offhand", "rectangle_shield", "round_shield", "spike_shield"]:
				(node as Node3D).visible = false
				return
	for ch in node.get_children():
		_sanitize_glb_attachments(ch, arch, profile)

var _has_baked_pbr_rig: bool = false

static func _get_char_pbr_shader(alpha_clip: bool = true) -> Shader:
	if not alpha_clip and ResourceLoader.exists("res://shaders/diorama_3d_character_opaque.gdshader"):
		return load("res://shaders/diorama_3d_character_opaque.gdshader") as Shader
	if ResourceLoader.exists("res://shaders/diorama_3d_character.gdshader"):
		return load("res://shaders/diorama_3d_character.gdshader") as Shader
	return null

static func _channel_vec4(ch: int) -> Vector4:
	match ch:
		BaseMaterial3D.TEXTURE_CHANNEL_RED: return Vector4(1.0, 0.0, 0.0, 0.0)
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN: return Vector4(0.0, 1.0, 0.0, 0.0)
		BaseMaterial3D.TEXTURE_CHANNEL_BLUE: return Vector4(0.0, 0.0, 1.0, 0.0)
		BaseMaterial3D.TEXTURE_CHANNEL_ALPHA: return Vector4(0.0, 0.0, 0.0, 1.0)
	return Vector4(0.0, 1.0, 0.0, 0.0)

func _make_character_shader_mat(src: StandardMaterial3D, mat_class: int, has_v_ao: bool, cloak_uv: bool, tint_override: Color = Color(-1.0, -1.0, -1.0, 1.0), alpha_clip: bool = false) -> ShaderMaterial:
	var sh: Shader = _get_char_pbr_shader(alpha_clip)
	if sh == null:
		return null
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("mat_class", mat_class)
	var col: Color = tint_override if tint_override.r >= 0.0 else src.albedo_color
	if archetype == "HERO" and hero_id == "cinder_pact":
		if mat_class == 2:
			col = Color(col.r * 1.42, col.g * 1.15, col.b * 1.12, col.a)
		elif mat_class == 3:
			col = Color(col.r * 1.22, col.g * 1.12, col.b * 1.08, col.a)
	sm.set_shader_parameter("albedo_color", col)
	if src.albedo_texture != null:
		sm.set_shader_parameter("albedo_tex", src.albedo_texture)
		sm.set_shader_parameter("has_albedo_tex", true)
	if src.normal_enabled and src.normal_texture != null:
		sm.set_shader_parameter("normal_tex", src.normal_texture)
		sm.set_shader_parameter("has_normal_tex", true)
		sm.set_shader_parameter("normal_scale", clampf(src.normal_scale, 0.2, 2.0))
	sm.set_shader_parameter("roughness_val", clampf(src.roughness, 0.04, 0.98))
	if src.roughness_texture != null:
		sm.set_shader_parameter("rough_tex", src.roughness_texture)
		sm.set_shader_parameter("has_rough_tex", true)
		sm.set_shader_parameter("rough_channel", _channel_vec4(src.roughness_texture_channel))
		if src.ao_enabled and src.ao_texture != null:
			sm.set_shader_parameter("has_ao_tex", true)
	elif src.ao_enabled and src.ao_texture != null:
		sm.set_shader_parameter("rough_tex", src.ao_texture)
		sm.set_shader_parameter("has_rough_tex", true)
		sm.set_shader_parameter("rough_channel", Vector4(0.0, 0.0, 0.0, 0.0))
		sm.set_shader_parameter("has_ao_tex", true)
	sm.set_shader_parameter("metallic_val", clampf(src.metallic, 0.0, 1.0))
	if src.metallic_texture != null:
		sm.set_shader_parameter("metal_tex", src.metallic_texture)
		sm.set_shader_parameter("has_metal_tex", true)
		sm.set_shader_parameter("metal_channel", _channel_vec4(src.metallic_texture_channel))
	if alpha_clip:
		sm.set_shader_parameter("use_alpha_clip", true)
		sm.set_shader_parameter("alpha_thresh", 0.28)
	sm.set_shader_parameter("has_vertex_ao", has_v_ao)
	sm.set_shader_parameter("cloak_uv_flex", cloak_uv)
	sm.set_shader_parameter("ao_strength", 0.72 if mat_class == 0 else (0.94 if mat_class == 7 else 0.90))
	if src.emission_enabled and (src.emission_texture != null or src.emission_energy_multiplier > 0.01):
		if src.emission_texture != null:
			sm.set_shader_parameter("emit_tex", src.emission_texture)
			sm.set_shader_parameter("has_emit_tex", true)
		var ec_v := Vector3(src.emission.r, src.emission.g, src.emission.b)
		if src.emission_texture != null and ec_v.length_squared() < 0.01:
			ec_v = Vector3.ONE
		sm.set_shader_parameter("emission_color", ec_v)
		sm.set_shader_parameter("emission_energy", maxf(src.emission_energy_multiplier, 1.6 if src.emission_texture != null else 0.0))
	if archetype == "HERO" and mat_class != 7:
		sm.set_shader_parameter("is_hero_doll", true)
		sm.set_shader_parameter("rim_boost", _get_hero_rim_boost())
		sm.set_shader_parameter("hero_rim_col", _get_hero_base_rim_color())
		sm.set_shader_parameter("hero_accent_col", Color(0.0, 0.0, 0.0))
		sm.set_shader_parameter("hero_accent_amt", 0.0)
		if mat_class != 0 and mat_class != 5:
			_hero_body_accent_mats.append(sm)
		if mat_class == 4 or mat_class == 6:
			_hero_accent_mats.append(sm)
	_hero_shader_mats.append(sm)
	return sm

func _get_hero_rim_boost() -> float:
	match hero_id:
		"crag_forge": return 0.48
		"night_veil": return 0.52
		"rime_court": return 0.50
		"cinder_pact": return 0.58
		_: return 0.48

func _get_hero_base_rim_color() -> Color:
	match hero_id:
		"night_veil": return Color(0.68, 0.78, 1.0)
		"rime_court": return Color(0.64, 0.80, 1.0)
		"crag_forge": return Color(0.62, 0.76, 0.96)
		"cinder_pact": return Color(0.74, 0.78, 0.96)
		_: return Color(0.58, 0.78, 1.0)

static func _get_vesper_reagent_color(reagent: String) -> Color:
	match reagent.to_upper():
		"ACID": return Color(0.32, 0.98, 0.22)
		"WET", "WATER": return Color(0.24, 0.76, 1.0)
		_: return Color(0.95, 0.56, 0.12)

func _collect_vesper_vial_mats_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var base_mat := mi.get_active_material(si)
				if base_mat is StandardMaterial3D:
					var src := base_mat as StandardMaterial3D
					var mlow: String = src.resource_name.to_lower()
					if mlow.contains("vial") or mlow.contains("flask") or mlow.contains("glass") or mlow.contains("amber") or mlow.contains("emerald") or mlow.contains("acid") or mlow.contains("oil"):
						var dup := src.duplicate() as StandardMaterial3D
						mi.set_surface_override_material(si, dup)
						_vesper_vial_mats.append(dup)
	for ch in node.get_children():
		_collect_vesper_vial_mats_recursive(ch)

func _upgrade_hero_weapon_pbr_recursive(node: Node) -> void:
	if archetype != "HERO":
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var base_mat := mi.get_active_material(si)
				if base_mat is StandardMaterial3D:
					var dup := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					# Use mat_class 3 when packed metallic texture exists so wood stays matte & iron stays metallic!
					var m_cls: int = 3 if dup.metallic_texture != null else 4
					var w_sm: ShaderMaterial = _make_character_shader_mat(dup, m_cls, false, false)
					if w_sm != null:
						mi.set_surface_override_material(si, w_sm)
						if not _hero_accent_mats.has(w_sm):
							_hero_accent_mats.append(w_sm)
	for ch in node.get_children():
		_upgrade_hero_weapon_pbr_recursive(ch)

func _upgrade_enemy_weapon_pbr_recursive(node: Node) -> void:
	if node == null or archetype == "HERO":
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var base_mat := mi.get_active_material(si)
				if base_mat is StandardMaterial3D:
					var src := base_mat as StandardMaterial3D
					var mlow: String = src.resource_name.to_lower()
					# Preserve glowing staff crystals/gems while routing iron/heraldic weapons & shields into bounded mat_class=7 PBR!
					if (src.emission_enabled and src.emission_energy_multiplier > 0.5) or mlow.contains("crystal") or mlow.contains("gem") or mlow.contains("orb"):
						continue
					var dup := src.duplicate() as StandardMaterial3D
					dup.roughness = maxf(dup.roughness, 0.42)
					var w_tint := Color(0.76, 0.75, 0.79)
					var w_sm: ShaderMaterial = _make_character_shader_mat(dup, 7, false, false, w_tint, false)
					if w_sm != null:
						mi.set_surface_override_material(si, w_sm)
	for ch in node.get_children():
		_upgrade_enemy_weapon_pbr_recursive(ch)

func set_doll_diegetic_state(hero_readiness: float, vesper_reagent: String = "", stealth_conceal: float = 0.0) -> void:
	_doll_readiness = clampf(hero_readiness, 0.0, 1.0)
	if vesper_reagent != "":
		_doll_vesper_reagent = vesper_reagent.to_upper()
	_doll_stealth_conceal = clampf(stealth_conceal, 0.0, 1.0)
	_apply_doll_diegetic_visuals(0.0)

func get_doll_diegetic_state() -> Dictionary:
	return {
		"hero_id": hero_id,
		"hero_readiness": _doll_readiness,
		"vesper_reagent": _doll_vesper_reagent,
		"stealth_conceal": _doll_stealth_conceal,
		"vial_color": _doll_vial_col,
		"vesper_vial_mat_count": _vesper_vial_mats.size(),
		"hero_accent_mat_count": _hero_accent_mats.size(),
		"focus_spin_speed": lerpf(2.1, 5.2, _doll_readiness) if hero_id == "rime_court" else 2.1,
	}

func _apply_doll_diegetic_visuals(delta: float) -> void:
	if archetype != "HERO":
		return
	match hero_id:
		"cinder_pact":
			var target_col: Color = _get_vesper_reagent_color(_doll_vesper_reagent)
			if not _doll_vial_col_init:
				_doll_vial_col = target_col
				_doll_vial_col_init = true
			elif delta > 0.0:
				_doll_vial_col = _doll_vial_col.lerp(target_col, clampf(delta * 9.0, 0.0, 1.0))
			var v_energy: float = lerpf(0.95, 1.10, _doll_readiness)
			var g_energy: float = lerpf(0.48, 0.58, _doll_readiness)
			var goggle_alb := Color(_doll_vial_col.r * 0.74, _doll_vial_col.g * 0.74, _doll_vial_col.b * 0.74, 1.0)
			for vm in _vesper_vial_mats:
				if not is_instance_valid(vm):
					continue
				var is_goggle: bool = vm.has_meta("is_goggle") and bool(vm.get_meta("is_goggle"))
				var e_use: float = g_energy if is_goggle else v_energy
				var a_use: Color = goggle_alb if is_goggle else _doll_vial_col
				if vm is ShaderMaterial:
					var vsm := vm as ShaderMaterial
					vsm.set_shader_parameter("albedo_color", a_use)
					vsm.set_shader_parameter("emission_color", _doll_vial_col)
					vsm.set_shader_parameter("emission_energy", e_use)
				elif vm is StandardMaterial3D:
					var vstd := vm as StandardMaterial3D
					vstd.albedo_color = a_use
					vstd.emission_enabled = true
					vstd.emission = _doll_vial_col
					vstd.emission_energy_multiplier = e_use
		"crag_forge":
			var forge_col := Color(1.0, 0.42, 0.08)
			var forge_amt: float = clampf(_doll_readiness * 0.85, 0.0, 0.85)
			var target_mats: Array[ShaderMaterial] = _hero_accent_mats if not _hero_accent_mats.is_empty() else _hero_body_accent_mats
			for sm in target_mats:
				if is_instance_valid(sm):
					sm.set_shader_parameter("hero_accent_col", forge_col)
					sm.set_shader_parameter("hero_accent_amt", forge_amt)
		"night_veil":
			var base_rim: Color = _get_hero_base_rim_color()
			var noc_rim := Color(0.42, 0.56, 1.0)
			var shift_w: float = clampf(maxf(_doll_stealth_conceal, _doll_readiness * 0.85), 0.0, 1.0)
			var cur_rim: Color = base_rim.lerp(noc_rim, shift_w)
			for sm in _hero_shader_mats:
				if is_instance_valid(sm):
					sm.set_shader_parameter("hero_rim_col", cur_rim)
			var nyx_acc_col := Color(0.34, 0.46, 0.95)
			var nyx_acc_amt: float = clampf(maxf(_doll_stealth_conceal * 0.55, _doll_readiness * 0.65), 0.0, 0.75)
			for sm2 in _hero_body_accent_mats:
				if is_instance_valid(sm2):
					sm2.set_shader_parameter("hero_accent_col", nyx_acc_col)
					sm2.set_shader_parameter("hero_accent_amt", nyx_acc_amt)
		"rime_court":
			var chrono_col := Color(0.28, 0.78, 1.0)
			var chrono_amt: float = clampf(_doll_readiness * 0.78, 0.0, 0.78)
			for sm3 in _hero_body_accent_mats:
				if is_instance_valid(sm3):
					sm3.set_shader_parameter("hero_accent_col", chrono_col)
					sm3.set_shader_parameter("hero_accent_amt", chrono_amt)

func set_combat_grime(soot_amt: float, ember_amt: float) -> void:
	var s: float = clampf(soot_amt, 0.0, 1.0) if is_finite(soot_amt) else 0.0
	var e: float = clampf(ember_amt, 0.0, 1.0) if is_finite(ember_amt) else 0.0
	_combat_soot_grime = s
	_combat_ember_grime = e
	for sm in _hero_shader_mats:
		if is_instance_valid(sm):
			sm.set_shader_parameter("soot_level", s)
			sm.set_shader_parameter("ember_grime_level", e)
	for raw_tm in _tempered_live_mats:
		if is_instance_valid(raw_tm) and raw_tm is ShaderMaterial:
			var tsm := raw_tm as ShaderMaterial
			tsm.set_shader_parameter("soot_level", s)
			tsm.set_shader_parameter("ember_grime_level", e)
	_urgent_render = true

func set_env_coupling(wet: float, fire_glow: float, soot: float, feet_y: float, vel_local: Vector3, wind_local: Vector3, oil_level: float = 0.0) -> void:
	if _hero_shader_mats.is_empty() and _tempered_live_mats.is_empty():
		return
	var eff_soot: float = clampf(maxf(soot, _combat_soot_grime), 0.0, 1.0)
	for sm in _hero_shader_mats:
		if not is_instance_valid(sm):
			continue
		var fg_eff: float = maxf(fire_glow, 0.90) if (_boss_phase2_glow_active and not _boss_p2_weapon_mats.has(sm)) else fire_glow
		sm.set_shader_parameter("wet_level", wet)
		sm.set_shader_parameter("oil_level", oil_level)
		sm.set_shader_parameter("fire_glow", fg_eff)
		sm.set_shader_parameter("soot_level", eff_soot)
		sm.set_shader_parameter("ember_grime_level", _combat_ember_grime)
		sm.set_shader_parameter("feet_world_y", feet_y)
		sm.set_shader_parameter("move_vel_local", vel_local)
		sm.set_shader_parameter("wind_vec_local", wind_local)
	for raw_tm in _tempered_live_mats:
		if is_instance_valid(raw_tm) and raw_tm is ShaderMaterial:
			var tsm := raw_tm as ShaderMaterial
			tsm.set_shader_parameter("wet_level", wet)
			tsm.set_shader_parameter("oil_level", oil_level)
			tsm.set_shader_parameter("fire_glow", fire_glow)
			tsm.set_shader_parameter("soot_level", eff_soot)
			tsm.set_shader_parameter("ember_grime_level", _combat_ember_grime)
			tsm.set_shader_parameter("feet_world_y", feet_y)
			tsm.set_shader_parameter("move_vel_local", vel_local)
			tsm.set_shader_parameter("wind_vec_local", wind_local)

func _apply_grimdark_materials(node: Node, arch: String, profile: Dictionary = {}) -> void:
	# Per-mesh PBR material grading: wraps finalized heroes into AAA Vulkan Character PBR Shader (SSS/Kajiya-Kay/Velvet/AO/World Coupling)!
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var mlow: String = mi.name.to_lower()
		if mi.mesh != null:
			var is_final_hero: bool = (arch == "HERO" and (mlow.contains("finalheromesh") or mi.mesh.get_surface_count() >= 5))
			if is_final_hero:
				_has_baked_pbr_rig = true
			for si in range(mi.mesh.get_surface_count()):
				var base_mat := mi.get_active_material(si)
				if base_mat is StandardMaterial3D:
					var dup := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					var has_baked_pbr: bool = (dup.normal_texture != null or dup.roughness_texture != null)
					if has_baked_pbr:
						_has_baked_pbr_rig = true
					if is_final_hero:
						var mat_low: String = dup.resource_name.to_lower()
						var m_class: int = 2
						var a_clip: bool = false
						var t_override := Color(-1.0, -1.0, -1.0, 1.0)
						if mat_low.contains("skin"):
							m_class = 0
							t_override = Color("#faf6f2")
						elif mat_low.contains("brows") or mat_low.contains("lashes"):
							# Smooth alpha-blended individually feathered brow & lash hairs (eliminates solid-black marker cutout!)
							dup.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
							dup.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
							dup.cull_mode = BaseMaterial3D.CULL_DISABLED
							dup.albedo_color = Color.WHITE
							dup.roughness = 0.84
							dup.metallic = 0.0
							dup.metallic_specular = 0.12
							dup.render_priority = 2
							mi.set_surface_override_material(si, dup)
							continue
						elif mat_low.contains("wolffurcards") or mat_low.contains("furcards"):
							m_class = 2
							a_clip = true
							t_override = Color.WHITE
							dup.normal_scale = 1.35
						elif mat_low.contains("hairmat") or mat_low.contains("haircap") or mat_low.contains("fadecap") or mat_low.contains("lashes") or mat_low.contains("brows") or mat_low.contains("beard"):
							m_class = 1
							a_clip = not (mat_low.contains("haircap") or mat_low.contains("fadecap") or mat_low.contains("beardcore"))
							# Preserve dark solid albedo_color on BeardCoreMat / HairCapMat / ShortFadeCap (only override to WHITE when textured!)
							if dup.albedo_texture != null:
								t_override = Color.WHITE
							if mat_low.contains("lashes") or mat_low.contains("brows") or mat_low.contains("haircap") or mat_low.contains("fadecap") or mat_low.contains("beardcore"):
								dup.roughness = 0.88
								dup.roughness_texture = null
						elif mat_low.contains("eye"):
							m_class = 5
							t_override = Color.WHITE
						elif mat_low.contains("gem") or mat_low.contains("emerald") or mat_low.contains("amber") or mat_low.contains("lens") or mat_low.contains("glass") or (dup.emission_enabled and dup.emission_energy_multiplier > 0.4):
							m_class = 6
						elif mat_low.contains("metal") or mat_low.contains("silver") or mat_low.contains("gold") or mat_low.contains("brass") or mat_low.contains("copper") or mat_low.contains("iron") or mat_low.contains("steel") or mat_low.contains("plate") or mat_low.contains("armor") or mat_low.contains("tiara") or mat_low.contains("buckle"):
							m_class = 4
						elif mat_low.contains("leather") or mat_low.contains("boot") or mat_low.contains("belt") or mat_low.contains("strap") or mat_low.contains("glove") or mat_low.contains("pouch"):
							m_class = 3
						else:
							m_class = 2
						var char_sm: ShaderMaterial = _make_character_shader_mat(dup, m_class, true, false, t_override, a_clip)
						var final_mat: Material = char_sm if char_sm != null else dup
						mi.set_surface_override_material(si, final_mat)
						if hero_id == "cinder_pact" and (mat_low.contains("goggle") or mat_low.contains("vial") or mat_low.contains("flask") or mat_low.contains("oilamber") or mat_low.contains("acidemerald") or mat_low.contains("lens")):
							if mat_low.contains("goggle") or mat_low.contains("lens"):
								final_mat.set_meta("is_goggle", true)
							_vesper_vial_mats.append(final_mat)
						continue
					if arch == "HERO" and not profile.is_empty():
						var is_head_mesh: bool = mlow.contains("head") and not mlow.contains("helmet") and not mlow.contains("hood")
						var is_helm_mesh: bool = mlow.contains("helmet")
						var is_hat_mesh: bool = mlow.contains("hat") or mlow.contains("hood")
						if has_baked_pbr:
							# Preserve rich Cycles-baked 1024px metallic/roughness/normal maps & crisp gold/crimson contrast; apply subtle sub-hero palette cast!
							dup.normal_scale = 1.15
							if is_head_mesh:
								dup.albedo_color = Color("#f6efe6")
							elif is_hat_mesh:
								var hc: Color = (profile.get("cloak_color", Color("#334155")) as Color).lightened(0.42)
								dup.albedo_color = Color.WHITE.lerp(hc, 0.32)
							else:
								var at: Color = profile.get("armor_tint", Color("#d0d8e4"))
								dup.albedo_color = Color.WHITE.lerp(at, 0.24)
						elif is_head_mesh:
							dup.albedo_color = Color("#e8ddd0")
							dup.metallic = 0.04
							dup.roughness = 0.78
						elif is_helm_mesh:
							dup.albedo_color = profile.get("armor_tint", Color("#d0d8e4"))
							dup.metallic = 0.74
							dup.roughness = 0.30
						elif is_hat_mesh:
							dup.albedo_color = (profile.get("cloak_color", Color("#334155")) as Color).lightened(0.28)
							dup.metallic = 0.10
							dup.roughness = 0.74
						else:
							dup.albedo_color = profile.get("armor_tint", Color("#d0d8e4"))
							dup.metallic = float(profile.get("armor_metal", 0.55))
							dup.roughness = float(profile.get("armor_rough", 0.42))
					else:
						if not has_baked_pbr:
							dup.roughness = 0.44 if arch in ["HERO", "BOSS"] else 0.56
							dup.metallic = 0.46 if arch in ["HERO", "ORC", "BOSS"] else 0.22
						var enemy_emit_boost: float = 1.8
						match arch:
							"STATUE":
								dup.albedo_texture = null
								dup.albedo_color = Color("#646f7e")
								dup.roughness = 0.88
								dup.metallic = 0.06
							"BOSS":
								if has_baked_pbr:
									dup.albedo_color = Color("#d8b6a8")
									enemy_emit_boost = 2.8
								else:
									dup.albedo_color = Color("#5e2418")
									dup.emission_enabled = true
									dup.emission = Color("#f97316")
									dup.emission_energy_multiplier = 0.85
							"ALLY":
								dup.albedo_color = Color("#b8dcf2") if has_baked_pbr else Color("#bae6fd")
								enemy_emit_boost = 1.6
								if not has_baked_pbr:
									dup.emission_enabled = true
									dup.emission = Color("#38bdf8")
									dup.emission_energy_multiplier = 0.65
							"GOBLIN", "ORC":
								dup.albedo_color = Color("#c8cdd8") if has_baked_pbr else Color("#b8beca")
								enemy_emit_boost = 1.9
							"POWDER_BEARER":
								dup.albedo_color = Color("#d4c0ae") if has_baked_pbr else Color("#d2c2b0")
								enemy_emit_boost = 2.0
							"SHIELD_WARDEN":
								dup.albedo_color = Color("#c2cee0") if has_baked_pbr else Color("#cad4e0")
								enemy_emit_boost = 1.9
								if not has_baked_pbr:
									dup.metallic = 0.62
									dup.roughness = 0.38
							"MARKSMAN":
								dup.albedo_color = Color("#cfb4b4") if has_baked_pbr else Color("#ccb6b6")
								enemy_emit_boost = 1.8
							"FOUNDRY_BRUTE":
								dup.albedo_color = Color("#c4b2a6") if has_baked_pbr else Color("#b8a89d")
								enemy_emit_boost = 2.1
								if not has_baked_pbr:
									dup.metallic = 0.56
									dup.roughness = 0.44
							"ARC_ZEALOT":
								dup.albedo_color = Color("#bac8e2") if has_baked_pbr else Color("#b6c4dc")
								enemy_emit_boost = 2.4
							_:
								dup.albedo_color = Color("#d8d2ca") if has_baked_pbr else Color("#e8e2d8")
						# Route all 1024px Cycles-baked enemy/boss/ally rigs through our Early-Z Vulkan void light() PBR shader!
						if has_baked_pbr and arch != "STATUE":
							dup.normal_scale = 1.32
							if dup.emission_enabled and dup.emission_texture != null:
								dup.emission_energy_multiplier = maxf(dup.emission_energy_multiplier, enemy_emit_boost)
							var en_sm: ShaderMaterial = _make_character_shader_mat(dup, 7, false, false, dup.albedo_color, false)
							if en_sm != null:
								mi.set_surface_override_material(si, en_sm)
								continue
					mi.set_surface_override_material(si, dup)
	for ch in node.get_children():
		_apply_grimdark_materials(ch, arch, profile)

# ==============================================================================
# PER-HERO CUSTOM DARK-FANTASY GEAR (BONE-ATTACHED FOR 100% ANIMATION SYNC!)
# ==============================================================================

func _attach_hero_loadout(profile: Dictionary) -> void:
	var trim_c: Color = profile.get("trim_color", Color("#d4a246"))
	var cloak_c: Color = profile.get("cloak_color", Color("#8b1e22"))
	var cloak_trim_c: Color = profile.get("cloak_trim", trim_c)
	var glow_c: Color = profile.get("glow_color", Color("#fbbf24"))
	var visor_c: Color = profile.get("visor_color", glow_c)
	var armor_c: Color = (profile.get("armor_tint", Color("#cbd5e1")) as Color).darkened(0.28)

	var m_steel := _make_pbr_mat(Color("#cbd5e1"), 0.86, 0.24)
	var m_dark_steel := _make_pbr_mat(armor_c, 0.78, 0.34)
	var m_obsidian := _make_pbr_mat(Color("#272b36"), 0.72, 0.36)
	var m_trim := _make_pbr_mat(trim_c, 0.86, 0.26)
	var m_leather := _make_pbr_mat(Color("#472c1a"), 0.08, 0.80)
	var m_wood := _make_pbr_mat(Color("#54361f"), 0.06, 0.78)
	var m_cloak := _make_pbr_mat(cloak_c, 0.04, 0.84)
	var m_cloak_trim := _make_pbr_mat(cloak_trim_c, 0.32, 0.52)
	var m_glow := _make_pbr_mat(glow_c.lightened(0.18), 0.12, 0.16, glow_c, 2.8)
	var m_visor := _make_pbr_mat(visor_c.lightened(0.25), 0.08, 0.14, visor_c, 3.2)

	# 1) RIGHT-HAND FORGED WEAPON (handslot.r — +Y points forward; Rz(+34 deg) lifts tip heroically upward & forward!)
	var hand_r: Node3D = _make_bone_attach(["handslot.r", "hand.r"])
	var wpn_root := Node3D.new()
	wpn_root.position = Vector3(0.0, -0.02, 0.0) if _has_baked_pbr_rig else Vector3(0.0, 0.02, 0.0)
	if _has_baked_pbr_rig:
		wpn_root.rotation_degrees = Vector3(0.0, 0.0, 34.0)
	hand_r.add_child(wpn_root)
	_wpn_r_node = wpn_root
	if glb_skeleton != null:
		_handslot_r_bone = glb_skeleton.find_bone("handslot.r")
		if _handslot_r_bone < 0:
			_handslot_r_bone = glb_hand_r_bone
	if hero_style == "2H":
		_wpn_2h_root = wpn_root
		_wpn_2h_rest_basis = wpn_root.basis
		_wpn_2h_grip_socket = Marker3D.new()
		_wpn_2h_grip_socket.name = "OffhandGripSocket"
		_wpn_2h_grip_socket.position = Vector3(0.0, 0.34, 0.0)
		wpn_root.add_child(_wpn_2h_grip_socket)
	_build_hero_weapon(wpn_root, str(profile.get("weapon", "SUNSTEEL_LONGSWORD")), m_steel, m_dark_steel, m_obsidian, m_trim, m_leather, m_wood, m_glow)

	# 2) LEFT-HAND OFFHAND (handslot.l — shields face +Z, dirks/books sit in palm!)
	var off_kind: String = str(profile.get("offhand", "NONE"))
	if off_kind != "NONE":
		var hand_l: Node3D = _make_bone_attach(["handslot.l", "hand.l"])
		var off_root := Node3D.new()
		hand_l.add_child(off_root)
		if off_kind == "RIME_OFFHAND_DIRK":
			_wpn_l_node = off_root
		_build_hero_offhand(off_root, off_kind, m_steel, m_dark_steel, m_obsidian, m_trim, m_leather, m_cloak, m_glow)

	# 3) CHEST: GENDER-TAILORED BODICE / PAULDRONS, COLLAR MANTLE & DYNAMIC BILLOWING CLOAK
	var chest_att: Node3D = _make_bone_attach(["chest", "spine"])
	_build_hero_pauldrons_and_cloak(chest_att, profile, m_dark_steel, m_trim, m_cloak, m_cloak_trim)

	# 4) HEAD: SCULPTED FEMININE HEAD/FLOWING HAIR OR MASCULINE HELM/BEARD + VISOR/HALO ACCENTS
	var head_att: Node3D = _make_bone_attach(["head"])
	_build_hero_head_accent(head_att, profile, m_dark_steel, m_trim, m_cloak, m_visor, m_glow)

	# 5) HIPS: CINCHED BELT + FLARED FEMALE BATTLE-SKIRT OR MALE WAR-TABBARD + LIVE HIP LANTERN
	var hips_att: Node3D = _make_bone_attach(["hips"])
	_build_hero_hip_garment(hips_att, profile, m_dark_steel, m_obsidian, m_trim, m_cloak, m_cloak_trim)
	_build_hero_hip_lantern(hips_att, m_obsidian, m_trim)
	if _tempered_weapon_active:
		_apply_tempered_weapon_mats()

static var _weapon_glb_cache: Dictionary = {}

static func _load_weapon_glb(key: String) -> Node3D:
	var path: String = "res://models/weapons/%s.glb" % key
	if not _weapon_glb_cache.has(path):
		if ResourceLoader.exists(path):
			_weapon_glb_cache[path] = load(path)
		else:
			_weapon_glb_cache[path] = null
	var packed: Variant = _weapon_glb_cache[path]
	if packed is PackedScene:
		var inst := (packed as PackedScene).instantiate() as Node3D
		if inst != null:
			return inst
	return null

static func _load_gear_glb(key: String) -> Node3D:
	var path: String = "res://models/gear/%s.glb" % key
	if not _weapon_glb_cache.has(path):
		if ResourceLoader.exists(path):
			_weapon_glb_cache[path] = load(path)
		else:
			_weapon_glb_cache[path] = null
	var packed: Variant = _weapon_glb_cache[path]
	if packed is PackedScene:
		var inst := (packed as PackedScene).instantiate() as Node3D
		if inst != null:
			return inst
	return null

func _apply_cloak_shader(node: Node, cloak_c: Color, trim_c: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var sm := mi.get_active_material(si)
				if sm is StandardMaterial3D:
					var src := sm as StandardMaterial3D
					var mname: String = src.resource_name.to_lower()
					var is_trim: bool = (si == 1) or mname.contains("trim") or mname.contains("gold")
					var dup := src.duplicate() as StandardMaterial3D
					if is_trim:
						dup.albedo_color = trim_c.darkened(0.24)
						dup.metallic = 1.0 if dup.metallic_texture != null else 0.72
						dup.roughness = 1.0 if dup.roughness_texture != null else 0.44
					else:
						dup.albedo_color = cloak_c.lightened(0.14)
						dup.roughness = 1.0 if dup.roughness_texture != null else 0.84
						dup.metallic = 1.0 if dup.metallic_texture != null else 0.04
						if hero_id == "crag_forge":
							dup.normal_scale = 1.30
					var csm: ShaderMaterial = _make_character_shader_mat(dup, 4 if is_trim else 2, false, not is_trim)
					if not is_trim and hero_id == "crag_forge" and csm != null:
						csm.set_shader_parameter("normal_scale", 1.30)
					mi.set_surface_override_material(si, csm if csm != null else dup)
	for ch in node.get_children():
		_apply_cloak_shader(ch, cloak_c, trim_c)

func _upgrade_cloak_to_woven_pbr(node: Node, cloak_c: Color, trim_c: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var sm := mi.get_active_material(si)
				if sm is StandardMaterial3D:
					var dup := (sm as StandardMaterial3D).duplicate() as StandardMaterial3D
					var mname: String = dup.resource_name.to_lower()
					var is_trim: bool = (si == 1) or mname.contains("trim") or mname.contains("gold")
					if is_trim:
						dup.albedo_color = trim_c
						dup.roughness = 1.0 if dup.roughness_texture != null else 0.36
						dup.metallic = 1.0 if dup.metallic_texture != null else 0.86
					else:
						dup.albedo_color = cloak_c
						dup.roughness = 1.0 if dup.roughness_texture != null else 0.88
						dup.metallic = 1.0 if dup.metallic_texture != null else 0.0
						dup.normal_scale = 1.45
					var csm: ShaderMaterial = _make_character_shader_mat(dup, 4 if is_trim else 2, false, not is_trim)
					mi.set_surface_override_material(si, csm if csm != null else dup)
	for ch in node.get_children():
		_upgrade_cloak_to_woven_pbr(ch, cloak_c, trim_c)

static func _tint_cloak_glb(node: Node, cloak_c: Color, trim_c: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var sm := mi.get_active_material(si)
				if sm is StandardMaterial3D:
					var dup := (sm as StandardMaterial3D).duplicate() as StandardMaterial3D
					var mname: String = dup.resource_name.to_lower()
					if mname.contains("trim") or mname.contains("gold") or si == 1:
						dup.albedo_color = trim_c
						dup.metallic = 0.86
						dup.roughness = 0.28
						dup.anisotropy_enabled = true
						dup.anisotropy = 0.32
					else:
						dup.albedo_color = cloak_c.lightened(0.16)
						dup.roughness = 0.86
						dup.metallic = 0.04
						dup.cull_mode = BaseMaterial3D.CULL_DISABLED
						dup.rim_enabled = true
						dup.rim = 0.32
						dup.rim_tint = 0.50
					mi.set_surface_override_material(si, dup)
	for ch in node.get_children():
		_tint_cloak_glb(ch, cloak_c, trim_c)

static func _tint_staff_crystal(node: Node, glow_c: Color) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var sm := mi.get_active_material(si)
				if sm is StandardMaterial3D:
					var mname: String = (sm as StandardMaterial3D).resource_name.to_lower()
					if mname.contains("crystal") or si == 2:
						var dup := (sm as StandardMaterial3D).duplicate() as StandardMaterial3D
						dup.albedo_color = glow_c.lightened(0.25)
						dup.emission_enabled = true
						dup.emission = glow_c
						dup.emission_energy_multiplier = 4.2
						mi.set_surface_override_material(si, dup)
	for ch in node.get_children():
		_tint_staff_crystal(ch, glow_c)

func _build_hero_weapon(
	p: Node3D,
	kind: String,
	m_steel: Material,
	m_dark_steel: Material,
	m_obsidian: Material,
	m_trim: Material,
	m_leather: Material,
	m_wood: Material,
	m_glow: Material
) -> void:
	# Prefer master-sculpted Poly Haven CC0 & Blender Pillar #3 medieval weapon .glb models when available!
	var cc0_map := {
		"ALCHEMIST_BELLOWS": ["alchemist_bellows", Vector3(0.72, 0.72, 0.72), Vector3.ZERO],
		"SUNSTEEL_LONGSWORD": ["estoc", Vector3(1.48, 1.16, 1.48), Vector3.ZERO],
		"FORGE_MAUL": ["war_hammer", Vector3(1.32, 1.24, 1.32), Vector3.ZERO],
		"QUARRY_HAMMER": ["war_hammer", Vector3(1.18, 1.12, 1.18), Vector3.ZERO],
		"ECLIPSE_MACE": ["mace", Vector3(1.28, 1.18, 1.28), Vector3.ZERO],
		"RIME_DIRK": ["dagger", Vector3(1.32, 1.18, 1.32), Vector3.ZERO],
		"ASH_SABRE": ["saber", Vector3(1.45, 1.16, 1.45), Vector3.ZERO],
		"SPIRE_STAFF": ["spire_staff", Vector3(0.84, 0.84, 0.84), Vector3(0.0, 0.0, -8.0)],
		"ARC_STAFF": ["spire_staff", Vector3(0.88, 0.88, 0.88), Vector3(0.0, 0.0, -6.0)],
		"GLACIAL_HALBERD": ["halberd", Vector3(1.12, 1.12, 1.12), Vector3.ZERO],
		"VITRIOL_AXE": ["halberd", Vector3(1.06, 0.90, 1.06), Vector3.ZERO],
	}
	if cc0_map.has(kind):
		var spec: Array = cc0_map[kind]
		var w_glb: Node3D = _load_weapon_glb(str(spec[0]))
		if w_glb != null:
			w_glb.scale = spec[1]
			w_glb.rotation_degrees = spec[2]
			if kind in ["SPIRE_STAFF", "ARC_STAFF"] and m_glow is StandardMaterial3D:
				_tint_staff_crystal(w_glb, (m_glow as StandardMaterial3D).emission)
			elif kind == "FORGE_MAUL" and archetype == "HERO":
				_upgrade_hero_weapon_pbr_recursive(w_glb)
			p.add_child(w_glb)
			return
	match kind:
		"SUNSTEEL_LONGSWORD":
			_add_cyl(p, 0.042, 0.046, 0.34, Vector3(0.0, -0.06, 0.0), m_leather)
			_add_sphere(p, 0.072, Vector3(0.0, -0.25, 0.0), m_trim, Vector3(1.1, 0.85, 1.1))
			_add_box(p, Vector3(0.46, 0.075, 0.095), Vector3(0.0, 0.13, 0.0), m_trim)
			_add_sphere(p, 0.055, Vector3(-0.23, 0.13, 0.0), m_trim)
			_add_sphere(p, 0.055, Vector3(0.23, 0.13, 0.0), m_trim)
			# Gleaming tapered broadsword blade + glowing sun-rune fuller
			_add_box(p, Vector3(0.135, 1.06, 0.036), Vector3(0.0, 0.70, 0.0), m_steel)
			_add_cyl(p, 0.008, 0.078, 0.28, Vector3(0.0, 1.36, 0.0), m_steel)
			_add_box(p, Vector3(0.042, 0.88, 0.048), Vector3(0.0, 0.66, 0.0), m_glow)
		"FORGE_MAUL":
			_add_cyl(p, 0.048, 0.052, 1.48, Vector3(0.0, 0.56, 0.0), m_wood)
			_add_cyl(p, 0.064, 0.064, 0.10, Vector3(0.0, -0.18, 0.0), m_trim)
			_add_cyl(p, 0.068, 0.068, 0.14, Vector3(0.0, 1.12, 0.0), m_trim)
			# Massive forged iron maul head + glowing molten fissures
			_add_box(p, Vector3(0.56, 0.34, 0.34), Vector3(0.0, 1.34, 0.0), m_obsidian)
			_add_box(p, Vector3(0.62, 0.26, 0.26), Vector3(0.0, 1.34, 0.0), m_dark_steel)
			_add_box(p, Vector3(0.42, 0.06, 0.36), Vector3(0.0, 1.34, 0.0), m_glow)
			_add_box(p, Vector3(0.07, 0.22, 0.36), Vector3(0.0, 1.34, 0.0), m_glow)
			_add_cyl(p, 0.02, 0.09, 0.18, Vector3(0.0, 1.59, 0.0), m_trim)
		"RIME_DIRK":
			_add_cyl(p, 0.038, 0.040, 0.28, Vector3(0.0, -0.04, 0.0), m_leather)
			_add_box(p, Vector3(0.28, 0.055, 0.08), Vector3(0.0, 0.11, 0.0), m_trim)
			_add_box(p, Vector3(0.095, 0.64, 0.030), Vector3(0.0, 0.46, 0.0), m_obsidian)
			_add_cyl(p, 0.006, 0.055, 0.24, Vector3(0.0, 0.89, 0.0), m_steel)
			_add_box(p, Vector3(0.032, 0.62, 0.038), Vector3(0.035, 0.48, 0.0), m_glow)
		"ASH_SABRE":
			_add_cyl(p, 0.038, 0.042, 0.30, Vector3(0.0, -0.05, 0.0), m_leather)
			_add_box(p, Vector3(0.32, 0.06, 0.09), Vector3(0.0, 0.12, 0.0), m_trim)
			_add_box(p, Vector3(0.11, 0.88, 0.032), Vector3(0.02, 0.58, 0.0), m_obsidian, Vector3(0.0, 0.0, -5.0))
			_add_cyl(p, 0.008, 0.06, 0.24, Vector3(0.07, 1.12, 0.0), m_steel, Vector3(0.0, 0.0, -10.0))
			_add_box(p, Vector3(0.034, 0.80, 0.040), Vector3(0.065, 0.58, 0.0), m_glow, Vector3(0.0, 0.0, -5.0))
		"SPIRE_STAFF":
			_add_cyl(p, 0.042, 0.048, 1.68, Vector3(0.0, 0.68, 0.0), m_obsidian)
			_add_cyl(p, 0.068, 0.052, 0.16, Vector3(0.0, 1.48, 0.0), m_trim)
			# Three silver prongs cradling a spinning levitating crystal prism!
			for pi in range(3):
				var ang: float = float(pi) * (TAU / 3.0)
				_add_cyl(p, 0.016, 0.028, 0.34, Vector3(cos(ang) * 0.11, 1.66, sin(ang) * 0.11), m_trim, Vector3(sin(ang) * 16.0, 0.0, -cos(ang) * 16.0))
			var cry := Node3D.new()
			cry.position = Vector3(0.0, 1.78, 0.0)
			p.add_child(cry)
			_add_box(cry, Vector3(0.16, 0.24, 0.16), Vector3.ZERO, m_glow, Vector3(24.0, 45.0, 24.0))
			spinning_focus_node = cry
			spinning_focus_base_y = cry.position.y
		"ARC_STAFF":
			_add_cyl(p, 0.042, 0.048, 1.64, Vector3(0.0, 0.66, 0.0), m_dark_steel)
			for ci in range(3):
				_add_cyl(p, 0.072, 0.072, 0.05, Vector3(0.0, 1.14 + float(ci) * 0.14, 0.0), m_trim)
			_add_box(p, Vector3(0.045, 0.32, 0.045), Vector3(-0.14, 1.62, 0.0), m_trim, Vector3(0.0, 0.0, 16.0))
			_add_box(p, Vector3(0.045, 0.32, 0.045), Vector3(0.14, 1.62, 0.0), m_trim, Vector3(0.0, 0.0, -16.0))
			var orb := Node3D.new()
			orb.position = Vector3(0.0, 1.72, 0.0)
			p.add_child(orb)
			_add_sphere(orb, 0.13, Vector3.ZERO, m_glow)
			_add_cyl(orb, 0.21, 0.21, 0.03, Vector3.ZERO, m_trim, Vector3(32.0, 0.0, 22.0))
			spinning_focus_node = orb
			spinning_focus_base_y = orb.position.y
		"QUARRY_HAMMER":
			_add_cyl(p, 0.044, 0.048, 1.12, Vector3(0.0, 0.38, 0.0), m_wood)
			_add_cyl(p, 0.064, 0.064, 0.09, Vector3(0.0, -0.18, 0.0), m_trim)
			_add_box(p, Vector3(0.46, 0.24, 0.24), Vector3(0.0, 0.96, 0.0), m_dark_steel)
			_add_box(p, Vector3(0.50, 0.18, 0.18), Vector3(0.0, 0.96, 0.0), m_steel)
			_add_box(p, Vector3(0.12, 0.26, 0.26), Vector3(0.0, 0.96, 0.0), m_trim)
			_add_box(p, Vector3(0.05, 0.18, 0.27), Vector3(0.0, 0.96, 0.0), m_glow)
		"ECLIPSE_MACE":
			_add_cyl(p, 0.040, 0.045, 1.16, Vector3(0.0, 0.40, 0.0), m_obsidian)
			_add_cyl(p, 0.060, 0.060, 0.08, Vector3(0.0, 0.84, 0.0), m_trim)
			_add_sphere(p, 0.13, Vector3(0.0, 1.04, 0.0), m_glow)
			for fi in range(4):
				var fang: float = float(fi) * 45.0
				_add_box(p, Vector3(0.34, 0.28, 0.036), Vector3(0.0, 1.04, 0.0), m_dark_steel, Vector3(0.0, fang, 0.0))
			_add_cyl(p, 0.012, 0.06, 0.18, Vector3(0.0, 1.28, 0.0), m_trim)
		"VITRIOL_AXE":
			_add_cyl(p, 0.044, 0.048, 1.16, Vector3(0.0, 0.40, 0.0), m_wood)
			_add_box(p, Vector3(0.32, 0.36, 0.052), Vector3(0.16, 0.88, 0.0), m_dark_steel, Vector3(0.0, 0.0, -8.0))
			_add_box(p, Vector3(0.055, 0.36, 0.060), Vector3(0.31, 0.87, 0.0), m_glow, Vector3(0.0, 0.0, -8.0))
			_add_box(p, Vector3(0.14, 0.10, 0.065), Vector3(-0.08, 0.96, 0.0), m_obsidian)
		"GLACIAL_HALBERD":
			_add_cyl(p, 0.042, 0.046, 1.78, Vector3(0.0, 0.72, 0.0), m_wood)
			_add_cyl(p, 0.060, 0.060, 0.12, Vector3(0.0, 1.38, 0.0), m_trim)
			# Halberd crescent blade + top spear spire + glowing frost edge!
			_add_box(p, Vector3(0.34, 0.42, 0.042), Vector3(0.17, 1.46, 0.0), m_steel, Vector3(0.0, 0.0, -6.0))
			_add_box(p, Vector3(0.050, 0.42, 0.052), Vector3(0.33, 1.45, 0.0), m_glow, Vector3(0.0, 0.0, -6.0))
			_add_cyl(p, 0.010, 0.065, 0.38, Vector3(0.0, 1.82, 0.0), m_steel)
			_add_box(p, Vector3(0.20, 0.08, 0.045), Vector3(-0.12, 1.50, 0.0), m_dark_steel, Vector3(0.0, 0.0, 22.0))

func _build_hero_offhand(
	p: Node3D,
	kind: String,
	m_steel: Material,
	m_dark_steel: Material,
	m_obsidian: Material,
	m_trim: Material,
	m_leather: Material,
	m_cloak: Material,
	m_glow: Material
) -> void:
	match kind:
		"SUN_BUCKLER", "KITE_SHIELD", "BARROW_BUCKLER":
			var sh_glb: Node3D = _load_weapon_glb("kite_shield")
			if sh_glb != null:
				var sh_w := Node3D.new()
				# In live Idle, handslot.l local +X = World UP, +Y = Forward, +Z = Outward Left!
				# Rz(-90) stands kite_shield upright (rounded top up, pointed tip down); Rx(-34) angles painted face forward+outward; +Z=0.14 seats fist cleanly behind shield!
				sh_w.position = Vector3(0.02, 0.06, 0.14)
				sh_w.rotation_degrees = Vector3(-34.0, 0.0, -90.0)
				sh_w.scale = Vector3(0.84, 0.84, 0.84) if kind != "KITE_SHIELD" else Vector3(1.02, 1.02, 1.02)
				sh_w.add_child(sh_glb)
				p.add_child(sh_w)
				return
			var sh := Node3D.new()
			sh.position = Vector3(0.0, 0.02, 0.15)
			p.add_child(sh)
			_add_cyl(sh, 0.36, 0.36, 0.06, Vector3.ZERO, m_dark_steel, Vector3(90.0, 0.0, 0.0))
			_add_cyl(sh, 0.39, 0.39, 0.042, Vector3(0.0, 0.0, -0.008), m_trim, Vector3(90.0, 0.0, 0.0))
			_add_sphere(sh, 0.11, Vector3(0.0, 0.0, 0.04), m_trim, Vector3(1.0, 1.0, 0.55))
			_add_sphere(sh, 0.055, Vector3(0.0, 0.0, 0.075), m_glow, Vector3(1.0, 1.0, 0.5))
		"RIME_OFFHAND_DIRK":
			var d_glb: Node3D = _load_weapon_glb("dagger")
			if d_glb != null:
				var d_w := Node3D.new()
				d_w.position = Vector3(0.0, 0.02, 0.0)
				d_w.rotation_degrees = Vector3(0.0, 0.0, 180.0)
				d_w.scale = Vector3(0.96, 0.96, 0.96)
				d_w.add_child(d_glb)
				p.add_child(d_w)
				return
			var d := Node3D.new()
			d.position = Vector3(0.0, 0.02, 0.0)
			d.rotation_degrees = Vector3(0.0, 0.0, 180.0) # Sleek reverse-grip assassin offhand dirk!
			p.add_child(d)
			_add_cyl(d, 0.036, 0.038, 0.26, Vector3(0.0, -0.02, 0.0), m_leather)
			_add_box(d, Vector3(0.24, 0.05, 0.07), Vector3(0.0, 0.10, 0.0), m_trim)
			_add_box(d, Vector3(0.085, 0.56, 0.028), Vector3(0.0, 0.42, 0.0), m_obsidian)
			_add_cyl(d, 0.006, 0.048, 0.20, Vector3(0.0, 0.79, 0.0), m_steel)
			_add_box(d, Vector3(0.028, 0.54, 0.036), Vector3(0.03, 0.44, 0.0), m_glow)
		"OIL_FLASK":
			# Sculpted hand-sized blown-glass alembic flask in riveted tarnished-brass cage (replaces giant yellow sphere!)
			var fl_glb: Node3D = _load_weapon_glb("alchemist_flask")
			if fl_glb != null:
				fl_glb.position = Vector3(0.0, 0.04, 0.02)
				fl_glb.scale = Vector3(1.15, 1.15, 1.15)
				_collect_vesper_vial_mats_recursive(fl_glb)
				p.add_child(fl_glb)
				return
			var fl := Node3D.new()
			fl.position = Vector3(0.0, 0.06, 0.03)
			p.add_child(fl)
			var fl_glow: Material = m_glow.duplicate() if m_glow != null else null
			if fl_glow != null:
				_vesper_vial_mats.append(fl_glow)
			_add_sphere(fl, 0.075, Vector3.ZERO, fl_glow if fl_glow != null else m_glow)
			_add_cyl(fl, 0.082, 0.082, 0.022, Vector3.ZERO, m_obsidian)
			_add_cyl(fl, 0.028, 0.034, 0.075, Vector3(0.0, 0.085, 0.0), m_trim)
		"FROST_GRIMOIRE":
			# Sleek sculpted Chronos Astrolabe Focus (replaces blocky box book with spinning gilded rings + sapphire core!)
			var ast := Node3D.new()
			ast.position = Vector3(0.0, 0.10, 0.06)
			p.add_child(ast)
			var m_ring_g := m_trim
			var ring_o := MeshInstance3D.new()
			var tm_o := TorusMesh.new()
			tm_o.inner_radius = 0.115
			tm_o.outer_radius = 0.138
			tm_o.rings = 18
			tm_o.ring_segments = 8
			ring_o.mesh = tm_o
			ring_o.material_override = m_ring_g
			ring_o.rotation_degrees = Vector3(62.0, 18.0, 0.0)
			ast.add_child(ring_o)
			var ring_i := MeshInstance3D.new()
			var tm_i := TorusMesh.new()
			tm_i.inner_radius = 0.078
			tm_i.outer_radius = 0.096
			tm_i.rings = 16
			tm_i.ring_segments = 8
			ring_i.mesh = tm_i
			ring_i.material_override = m_ring_g
			ring_i.rotation_degrees = Vector3(-28.0, 48.0, 35.0)
			ast.add_child(ring_i)
			_add_sphere(ast, 0.056, Vector3.ZERO, m_glow)
			if spinning_focus_node == null:
				spinning_focus_node = ast
				spinning_focus_base_y = ast.position.y
		"ECLIPSE_CENSER":
			var cen := Node3D.new()
			cen.position = Vector3(0.0, -0.06, 0.06)
			p.add_child(cen)
			_add_cyl(cen, 0.02, 0.02, 0.24, Vector3(0.0, 0.12, 0.0), m_trim)
			_add_sphere(cen, 0.14, Vector3(0.0, -0.04, 0.0), m_glow)
			_add_cyl(cen, 0.16, 0.16, 0.05, Vector3(0.0, -0.04, 0.0), m_trim)
			_add_cyl(cen, 0.02, 0.14, 0.14, Vector3(0.0, 0.08, 0.0), m_trim)
		"ARC_RING":
			var rg := Node3D.new()
			rg.position = Vector3(0.0, 0.14, 0.08)
			p.add_child(rg)
			_add_cyl(rg, 0.22, 0.22, 0.032, Vector3.ZERO, m_trim, Vector3(68.0, 0.0, 20.0))
			_add_sphere(rg, 0.085, Vector3.ZERO, m_glow)
			if spinning_focus_node == null:
				spinning_focus_node = rg
				spinning_focus_base_y = rg.position.y

func _build_hero_pauldrons_and_cloak(
	chest_att: Node3D,
	profile: Dictionary,
	m_dark_steel: Material,
	m_trim: Material,
	m_cloak: Material,
	m_cloak_trim: Material
) -> void:
	var pauldron_kind: String = str(profile.get("pauldrons", "KNIGHT"))
	var is_female: bool = (str(profile.get("gender", "MALE")) == "FEMALE")

	# 1) Artist-sculpted baked PBR rigs ALREADY carry tailored plate armor, shoulders & bodices — skip primitive spheres/boxes!
	if not _has_baked_pbr_rig:
		if is_female:
			# Tasteful contoured dark-fantasy bodice / corset armor silhouette + gilded V-collar clasp
			_add_sphere(chest_att, 0.175, Vector3(-0.155, 0.04, 0.255), m_dark_steel, Vector3(1.02, 0.90, 0.86))
			_add_sphere(chest_att, 0.175, Vector3(0.155, 0.04, 0.255), m_dark_steel, Vector3(1.02, 0.90, 0.86))
			_add_box(chest_att, Vector3(0.12, 0.28, 0.06), Vector3(0.0, -0.02, 0.34), m_trim) # Vertical bodice lacing/trim
			_add_sphere(chest_att, 0.068, Vector3(0.0, 0.20, 0.34), m_trim, Vector3(1.15, 0.95, 0.6))
			if pauldron_kind == "ROGUE":
				# Sleek slender shoulder wrap + high assassin cowl collar
				_add_sphere(chest_att, 0.15, Vector3(-0.37, 0.22, 0.0), m_dark_steel, Vector3(1.05, 0.72, 0.98))
				_add_cyl(chest_att, 0.31, 0.38, 0.13, Vector3(0.0, 0.28, 0.0), m_cloak)
				_add_cyl(chest_att, 0.33, 0.33, 0.032, Vector3(0.0, 0.33, 0.0), m_cloak_trim)
			else:
				# High-collared draped arcane shawl + twin gilded brooch clasps
				_add_cyl(chest_att, 0.34, 0.42, 0.13, Vector3(0.0, 0.26, -0.02), m_cloak)
				_add_cyl(chest_att, 0.35, 0.35, 0.032, Vector3(0.0, 0.32, -0.02), m_cloak_trim)
				_add_sphere(chest_att, 0.095, Vector3(-0.30, 0.23, 0.21), m_trim)
				_add_sphere(chest_att, 0.095, Vector3(0.30, 0.23, 0.21), m_trim)
		else:
			# Broad angular male heroic breastplate + heavy steel pauldrons!
			_add_box(chest_att, Vector3(0.62, 0.34, 0.14), Vector3(0.0, 0.06, 0.26), m_dark_steel)
			_add_box(chest_att, Vector3(0.46, 0.055, 0.16), Vector3(0.0, 0.16, 0.28), m_trim)
			match pauldron_kind:
				"KNIGHT":
					_add_sphere(chest_att, 0.26, Vector3(-0.48, 0.22, 0.02), m_dark_steel, Vector3(1.22, 0.90, 1.14))
					_add_sphere(chest_att, 0.26, Vector3(0.48, 0.22, 0.02), m_dark_steel, Vector3(1.22, 0.90, 1.14))
					_add_cyl(chest_att, 0.27, 0.27, 0.048, Vector3(-0.48, 0.15, 0.02), m_trim, Vector3(0.0, 0.0, 18.0))
					_add_cyl(chest_att, 0.27, 0.27, 0.048, Vector3(0.48, 0.15, 0.02), m_trim, Vector3(0.0, 0.0, -18.0))
					_add_cyl(chest_att, 0.35, 0.42, 0.12, Vector3(0.0, 0.27, 0.0), m_cloak)
				"BRUTE":
					_add_sphere(chest_att, 0.31, Vector3(-0.52, 0.24, 0.02), m_dark_steel, Vector3(1.26, 0.94, 1.16))
					_add_sphere(chest_att, 0.31, Vector3(0.52, 0.24, 0.02), m_dark_steel, Vector3(1.26, 0.94, 1.16))
					_add_cyl(chest_att, 0.018, 0.065, 0.22, Vector3(-0.60, 0.42, 0.0), m_trim, Vector3(0.0, 0.0, 32.0))
					_add_cyl(chest_att, 0.018, 0.065, 0.22, Vector3(0.60, 0.42, 0.0), m_trim, Vector3(0.0, 0.0, -32.0))
					_add_cyl(chest_att, 0.39, 0.46, 0.13, Vector3(0.0, 0.27, 0.0), m_cloak)
				_:
					_add_sphere(chest_att, 0.24, Vector3(-0.46, 0.22, 0.02), m_dark_steel, Vector3(1.16, 0.88, 1.12))
					_add_sphere(chest_att, 0.24, Vector3(0.46, 0.22, 0.02), m_dark_steel, Vector3(1.16, 0.88, 1.12))
					_add_cyl(chest_att, 0.35, 0.42, 0.12, Vector3(0.0, 0.27, 0.0), m_cloak)

	# 2) Sculpted Pleated Tattered Gothic War-Cloak OR Bespoke Back Gear (Vespera's Tri-Reagent Pack!)
	cape_pivot = Node3D.new()
	if _has_baked_pbr_rig:
		if hero_id == "crag_forge":
			cape_pivot.position = Vector3(0.0, 0.365, -0.172)
		elif hero_id == "cinder_pact":
			cape_pivot.position = Vector3(0.0, 0.24, -0.175)
		elif is_female:
			cape_pivot.position = Vector3(0.0, 0.23, -0.13)
		else:
			cape_pivot.position = Vector3(0.0, 0.27, -0.15)
	else:
		cape_pivot.position = Vector3(0.0, 0.20, -0.18)
	chest_att.add_child(cape_pivot)
	if _has_baked_pbr_rig and hero_id == "crag_forge":
		# Dorsal spine-guard bridge plate sealing the center-back cleft between left/right hammered-iron plates
		# (chest bone rest origin = (0, 1.3963, -0.0285) model space; iron plates at |x|=0.02..0.10, y=1.35..1.74, z=-0.12..-0.156)
		var spine_guard := Node3D.new()
		spine_guard.name = "TorvaldBackSpineGuard"
		spine_guard.position = Vector3(0.0, 0.135, -0.116)
		spine_guard.rotation_degrees = Vector3(-7.0, 0.0, 0.0)
		var sg_iron_src := StandardMaterial3D.new()
		sg_iron_src.albedo_color = Color(0.20, 0.22, 0.26)
		sg_iron_src.metallic = 0.85
		sg_iron_src.roughness = 0.42
		var sg_iron_sm: ShaderMaterial = _make_character_shader_mat(sg_iron_src, 4, false, false)
		var m_sg_iron: Material = sg_iron_sm if sg_iron_sm != null else sg_iron_src
		var sg_bronze_src := StandardMaterial3D.new()
		sg_bronze_src.albedo_color = Color(0.58, 0.36, 0.18)
		sg_bronze_src.metallic = 0.82
		sg_bronze_src.roughness = 0.36
		var sg_bronze_sm: ShaderMaterial = _make_character_shader_mat(sg_bronze_src, 4, false, false)
		var m_sg_bronze: Material = sg_bronze_sm if sg_bronze_sm != null else sg_bronze_src
		var sg_parts: Array[MeshInstance3D] = []
		sg_parts.append(_add_box(spine_guard, Vector3(0.14, 0.34, 0.024), Vector3.ZERO, m_sg_iron))
		sg_parts.append(_add_box(spine_guard, Vector3(0.036, 0.30, 0.018), Vector3(-0.068, 0.0, 0.008), m_sg_iron, Vector3(0.0, 18.0, 0.0)))
		sg_parts.append(_add_box(spine_guard, Vector3(0.036, 0.30, 0.018), Vector3(0.068, 0.0, 0.008), m_sg_iron, Vector3(0.0, -18.0, 0.0)))
		sg_parts.append(_add_box(spine_guard, Vector3(0.024, 0.33, 0.016), Vector3(0.0, 0.005, -0.013), m_sg_bronze))
		for ri in range(4):
			var y_r: float = -0.112 + float(ri) * 0.075
			sg_parts.append(_add_box(spine_guard, Vector3(0.128, 0.016, 0.010), Vector3(0.0, y_r, -0.012), m_sg_bronze))
			var rivet_mi := MeshInstance3D.new()
			var rivet_cm := CylinderMesh.new()
			rivet_cm.top_radius = 0.008
			rivet_cm.bottom_radius = 0.010
			rivet_cm.height = 0.012
			rivet_cm.radial_segments = 8
			rivet_mi.mesh = rivet_cm
			rivet_mi.material_override = m_sg_bronze
			rivet_mi.position = Vector3(0.0, y_r, -0.021)
			rivet_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			spine_guard.add_child(rivet_mi)
			sg_parts.append(rivet_mi)
		for sg_mi in sg_parts:
			sg_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chest_att.add_child(spine_guard)
	if str(profile.get("back_gear", "")) == "ALCHEMIST_PACK":
		var pack_glb: Node3D = _load_gear_glb("alchemist_pack")
		if pack_glb != null:
			pack_glb.position = Vector3(0.0, 0.04, -0.10)
			pack_glb.scale = Vector3(1.06, 1.06, 1.06)
			_collect_vesper_vial_mats_recursive(pack_glb)
			chest_att.add_child(pack_glb)
	var cloak_glb: Node3D = _load_gear_glb("gothic_cloak")
	if cloak_glb != null:
		var cloak_c: Color = profile.get("cloak_color", Color("#8b1e22"))
		var cloak_trim_c: Color = profile.get("cloak_trim", profile.get("trim_color", Color("#c9963a")))
		_apply_cloak_shader(cloak_glb, cloak_c, cloak_trim_c)
		if hero_id == "crag_forge" and _has_baked_pbr_rig:
			cloak_glb.scale = Vector3(1.06, 1.00, 1.00)
		else:
			cloak_glb.scale = Vector3(0.86, 0.94, 0.92) if is_female else Vector3(1.02, 1.02, 1.00)
		cape_pivot.add_child(cloak_glb)
	else:
		var cape_w: float = (0.38 if is_female else 0.44) if _has_baked_pbr_rig else (0.46 if is_female else 0.56)
		var cape_h: float = 0.96 if _has_baked_pbr_rig else 0.86
		_add_box(cape_pivot, Vector3(cape_w, cape_h, 0.020), Vector3(0.0, -cape_h * 0.5, -0.05), m_cloak, Vector3(9.0, 0.0, 0.0))
		_add_box(cape_pivot, Vector3(cape_w + 0.02, 0.055, 0.026), Vector3(0.0, -cape_h + 0.04, -0.11), m_cloak_trim, Vector3(9.0, 0.0, 0.0))

func _build_hero_hip_garment(
	hips_att: Node3D,
	profile: Dictionary,
	m_dark_steel: Material,
	m_obsidian: Material,
	m_trim: Material,
	m_cloak: Material,
	m_cloak_trim: Material
) -> void:
	if _has_baked_pbr_rig:
		return
	var is_female: bool = (str(profile.get("gender", "MALE")) == "FEMALE")
	skirt_root = Node3D.new()
	hips_att.add_child(skirt_root)
	if is_female:
		# Cinched metallic corset waist-belt + ornate diamond buckle + Flared A-Line Split Battle-Skirt!
		_add_cyl(skirt_root, 0.34, 0.39, 0.14, Vector3(0.0, 0.23, 0.0), m_obsidian)
		_add_cyl(skirt_root, 0.355, 0.355, 0.045, Vector3(0.0, 0.23, 0.0), m_trim)
		_add_box(skirt_root, Vector3(0.14, 0.14, 0.07), Vector3(0.0, 0.23, 0.36), m_trim, Vector3(0.0, 0.0, 45.0))
		# Flared A-line left & right battle-skirt hip panels (unmistakable feminine silhouette from 3/4 view!)
		_add_box(skirt_root, Vector3(0.12, 0.56, 0.58), Vector3(-0.36, -0.04, 0.0), m_cloak, Vector3(0.0, 0.0, -20.0))
		_add_box(skirt_root, Vector3(0.13, 0.065, 0.60), Vector3(-0.44, -0.28, 0.0), m_cloak_trim, Vector3(0.0, 0.0, -20.0))
		_add_box(skirt_root, Vector3(0.12, 0.56, 0.58), Vector3(0.36, -0.04, 0.0), m_cloak, Vector3(0.0, 0.0, 20.0))
		_add_box(skirt_root, Vector3(0.13, 0.065, 0.60), Vector3(0.44, -0.28, 0.0), m_cloak_trim, Vector3(0.0, 0.0, 20.0))
		# Front draped V-skirt panel & flared back skirt panel (split leaves legs free for kicks & strides!)
		_add_box(skirt_root, Vector3(0.38, 0.48, 0.06), Vector3(0.0, -0.03, 0.31), m_cloak, Vector3(-16.0, 0.0, 0.0))
		_add_box(skirt_root, Vector3(0.40, 0.06, 0.07), Vector3(0.0, -0.24, 0.38), m_cloak_trim, Vector3(-16.0, 0.0, 0.0))
		_add_box(skirt_root, Vector3(0.56, 0.54, 0.06), Vector3(0.0, -0.05, -0.31), m_cloak, Vector3(18.0, 0.0, 0.0))
		_add_box(skirt_root, Vector3(0.58, 0.06, 0.07), Vector3(0.0, -0.28, -0.39), m_cloak_trim, Vector3(18.0, 0.0, 0.0))
	else:
		# Broad heavy riveted war-belt + straight squared armored front war-tabbard!
		_add_cyl(skirt_root, 0.43, 0.43, 0.16, Vector3(0.0, 0.20, 0.0), m_obsidian)
		_add_box(skirt_root, Vector3(0.20, 0.15, 0.09), Vector3(0.0, 0.20, 0.40), m_trim)
		_add_box(skirt_root, Vector3(0.28, 0.44, 0.055), Vector3(0.0, -0.08, 0.36), m_cloak)
		_add_box(skirt_root, Vector3(0.30, 0.06, 0.065), Vector3(0.0, -0.28, 0.36), m_cloak_trim)
		_add_box(skirt_root, Vector3(0.10, 0.30, 0.34), Vector3(-0.42, 0.02, 0.0), m_dark_steel, Vector3(0.0, 0.0, -6.0))
		_add_box(skirt_root, Vector3(0.10, 0.30, 0.34), Vector3(0.42, 0.02, 0.0), m_dark_steel, Vector3(0.0, 0.0, 6.0))

func _build_hero_head_accent(
	head_att: Node3D,
	profile: Dictionary,
	m_dark_steel: Material,
	m_trim: Material,
	m_cloak: Material,
	m_visor: Material,
	m_glow: Material
) -> void:
	# Artist-sculpted CC0 heads already feature clean faces, hoods, crowns & witch hats — skip primitive sphere/box overrides!
	if _has_baked_pbr_rig:
		return
	var accent_kind: String = str(profile.get("head_accent", "KNIGHT_VISOR_PLUME"))
	var is_female: bool = (str(profile.get("gender", "MALE")) == "FEMALE")
	var hair_c: Color = profile.get("hair_color", Color("#2a1e18"))
	var hair_style: String = str(profile.get("hair_style", "HELM"))
	var model_s: String = str(profile.get("model", "hero_knight"))
	var m_hair := _make_pbr_mat(hair_c, 0.10, 0.62)
	var m_skin_f := _make_pbr_mat(Color("#f0d4c2"), 0.03, 0.72)
	var m_lip := _make_pbr_mat(Color("#9f2b3c"), 0.14, 0.42)
	var m_brow := _make_pbr_mat(hair_c.darkened(0.32), 0.05, 0.80)

	# 1) Custom sculpted feminine oval face & hair (replaces bearded KayKit Mage_Head on Female Mages!)
	if is_female and model_s == "hero_mage":
		# Slender neck & porcelain-warm oval sculpted feminine head
		_add_cyl(head_att, 0.17, 0.21, 0.24, Vector3(0.0, 0.10, 0.0), m_skin_f)
		_add_sphere(head_att, 0.42, Vector3(0.0, 0.50, 0.02), m_skin_f, Vector3(0.92, 1.08, 0.95))
		_add_sphere(head_att, 0.24, Vector3(0.0, 0.24, 0.12), m_skin_f, Vector3(0.84, 0.82, 0.92)) # Soft tapered chin!
		# Sculpted crown hair cap + cheek-framing wavy side locks + arched brows + berry lips
		_add_sphere(head_att, 0.45, Vector3(0.0, 0.58, -0.05), m_hair, Vector3(0.98, 1.02, 1.02))
		_add_capsule(head_att, 0.125, 0.66, Vector3(-0.36, 0.34, 0.14), m_hair, Vector3(6.0, 0.0, -8.0))
		_add_capsule(head_att, 0.125, 0.66, Vector3(0.36, 0.34, 0.14), m_hair, Vector3(6.0, 0.0, 8.0))
		_add_box(head_att, Vector3(0.15, 0.032, 0.04), Vector3(-0.15, 0.59, 0.41), m_brow, Vector3(0.0, 0.0, 12.0))
		_add_box(head_att, Vector3(0.15, 0.032, 0.04), Vector3(0.15, 0.59, 0.41), m_brow, Vector3(0.0, 0.0, -12.0))
		_add_sphere(head_att, 0.058, Vector3(-0.15, 0.51, 0.41), m_visor, Vector3(1.25, 0.72, 0.6))
		_add_sphere(head_att, 0.058, Vector3(0.15, 0.51, 0.41), m_visor, Vector3(1.25, 0.72, 0.6))
		_add_sphere(head_att, 0.052, Vector3(0.0, 0.31, 0.40), m_lip, Vector3(1.45, 0.60, 0.65))
		# Long wind-reactive flowing hair tresses or high ponytail down back!
		hair_pivot = Node3D.new()
		hair_pivot.position = Vector3(0.0, 0.56, -0.34)
		head_att.add_child(hair_pivot)
		if hair_style == "HIGH_PONYTAIL":
			_add_cyl(hair_pivot, 0.09, 0.09, 0.06, Vector3(0.0, 0.06, -0.02), m_trim, Vector3(72.0, 0.0, 0.0))
			_add_capsule(hair_pivot, 0.16, 0.96, Vector3(0.0, -0.34, -0.18), m_hair, Vector3(24.0, 0.0, 0.0))
			_add_capsule(hair_pivot, 0.10, 0.76, Vector3(-0.11, -0.44, -0.22), m_hair, Vector3(26.0, 0.0, -10.0))
			_add_capsule(hair_pivot, 0.10, 0.76, Vector3(0.11, -0.44, -0.22), m_hair, Vector3(26.0, 0.0, 10.0))
		else:
			# Long sweeping dark-fantasy locks spilling gracefully over back & shoulders!
			_add_capsule(hair_pivot, 0.22, 0.96, Vector3(0.0, -0.38, -0.06), m_hair, Vector3(12.0, 0.0, 0.0))
			_add_capsule(hair_pivot, 0.15, 0.88, Vector3(-0.22, -0.36, -0.02), m_hair, Vector3(10.0, 0.0, -12.0))
			_add_capsule(hair_pivot, 0.15, 0.88, Vector3(0.22, -0.36, -0.02), m_hair, Vector3(10.0, 0.0, 12.0))
	elif is_female and model_s == "hero_rogue":
		# Hooded female assassin: side-swept bangs peeking under hood + dramatic long braided ponytail behind hood!
		_add_capsule(head_att, 0.085, 0.36, Vector3(-0.28, 0.42, 0.44), m_hair, Vector3(10.0, 0.0, -14.0))
		_add_capsule(head_att, 0.085, 0.36, Vector3(0.28, 0.42, 0.44), m_hair, Vector3(10.0, 0.0, 14.0))
		hair_pivot = Node3D.new()
		hair_pivot.position = Vector3(0.0, 0.42, -0.46)
		head_att.add_child(hair_pivot)
		_add_cyl(hair_pivot, 0.09, 0.09, 0.06, Vector3(0.0, 0.02, -0.04), m_trim, Vector3(70.0, 0.0, 0.0))
		if hair_style == "HIGH_BRAID":
			# Segmented silver assassin braid swinging out from beneath Nyx's hood!
			for bi in range(4):
				var br: float = 0.135 - float(bi) * 0.020
				_add_sphere(hair_pivot, br, Vector3(0.0, -0.14 - float(bi) * 0.19, -0.10 - float(bi) * 0.05), m_hair, Vector3(1.0, 1.25, 1.0))
			_add_cyl(hair_pivot, 0.02, 0.065, 0.18, Vector3(0.0, -0.94, -0.30), m_hair, Vector3(18.0, 0.0, 0.0))
		else:
			_add_capsule(hair_pivot, 0.15, 0.88, Vector3(0.0, -0.36, -0.16), m_hair, Vector3(22.0, 0.0, 0.0))
			_add_capsule(hair_pivot, 0.09, 0.68, Vector3(0.10, -0.42, -0.18), m_hair, Vector3(24.0, 0.0, 10.0))
	elif (not is_female) and hair_style == "BEARD":
		# Rugged thick angular braided male war-beard + iron beard-clasp!
		_add_box(head_att, Vector3(0.46, 0.30, 0.20), Vector3(0.0, 0.16, 0.40), m_hair)
		_add_cyl(head_att, 0.14, 0.04, 0.34, Vector3(0.0, -0.06, 0.42), m_hair)
		_add_cyl(head_att, 0.11, 0.11, 0.06, Vector3(0.0, -0.02, 0.42), m_trim)

	# 2) Signature heroic headgear, visors, plumes, crowns & halos!
	match accent_kind:
		"KNIGHT_VISOR_PLUME":
			var y_off_p: float = 0.66 if _has_baked_pbr_rig else 1.06
			var z_vis_p: float = 0.26 if _has_baked_pbr_rig else 0.56
			_add_box(head_att, Vector3(0.32 if _has_baked_pbr_rig else 0.46, 0.06, 0.05), Vector3(0.0, 0.36 if _has_baked_pbr_rig else 0.48, z_vis_p), m_visor)
			_add_box(head_att, Vector3(0.06, 0.18 if _has_baked_pbr_rig else 0.24, 0.05), Vector3(0.0, 0.30 if _has_baked_pbr_rig else 0.39, z_vis_p + 0.01), m_visor)
			_add_box(head_att, Vector3(0.07, 0.13, 0.48 if _has_baked_pbr_rig else 0.72), Vector3(0.0, y_off_p, -0.02), m_trim)
			_add_cyl(head_att, 0.025, 0.10, 0.42 if _has_baked_pbr_rig else 0.52, Vector3(0.0, y_off_p + 0.08, -0.24 if _has_baked_pbr_rig else -0.34), m_cloak, Vector3(-52.0, 0.0, 0.0))
		"KNIGHT_CROWN":
			_add_box(head_att, Vector3(0.46, 0.075, 0.06), Vector3(0.0, 0.48, 0.56), m_visor)
			_add_box(head_att, Vector3(0.07, 0.22, 0.06), Vector3(0.0, 0.40, 0.57), m_visor)
			_add_cyl(head_att, 0.54, 0.54, 0.11, Vector3(0.0, 0.90, 0.04), m_trim)
			_add_cyl(head_att, 0.02, 0.08, 0.24, Vector3(0.0, 1.06, 0.48), m_glow)
		"FORGE_HORNS":
			_add_cyl(head_att, 0.025, 0.10, 0.46, Vector3(-0.56, 0.94, 0.04), m_dark_steel, Vector3(12.0, 0.0, 38.0))
			_add_cyl(head_att, 0.025, 0.10, 0.46, Vector3(0.56, 0.94, 0.04), m_dark_steel, Vector3(12.0, 0.0, -38.0))
			_add_sphere(head_att, 0.065, Vector3(-0.16, 0.48, 0.52), m_visor)
			_add_sphere(head_att, 0.065, Vector3(0.16, 0.48, 0.52), m_visor)
		"HOOD_EYES":
			_add_box(head_att, Vector3(0.40, 0.20, 0.08), Vector3(0.0, 0.33, 0.50), m_cloak)
			_add_sphere(head_att, 0.062, Vector3(-0.16, 0.50, 0.54), m_visor, Vector3(1.28, 0.64, 0.6))
			_add_sphere(head_att, 0.062, Vector3(0.16, 0.50, 0.54), m_visor, Vector3(1.28, 0.64, 0.6))
		"MAGE_RING":
			if not (is_female and model_s == "hero_mage"):
				_add_sphere(head_att, 0.058, Vector3(-0.15, 0.48, 0.51), m_visor)
				_add_sphere(head_att, 0.058, Vector3(0.15, 0.48, 0.51), m_visor)
			_add_cyl(head_att, 0.64, 0.68, 0.07, Vector3(0.0, 0.96, 0.0), m_glow)
			# Delicate silver/copper front tiara crest beneath the Archmage hat brim!
			_add_cyl(head_att, 0.015, 0.065, 0.18, Vector3(0.0, 0.78, 0.43), m_trim)
		"ECLIPSE_HALO":
			if not (is_female and model_s == "hero_mage"):
				_add_sphere(head_att, 0.060, Vector3(-0.15, 0.48, 0.51), m_visor)
				_add_sphere(head_att, 0.060, Vector3(0.15, 0.48, 0.51), m_visor)
			# Delicate gilded cathedral diadem + iron Halo-Crown behind head!
			_add_cyl(head_att, 0.44, 0.44, 0.07, Vector3(0.0, 0.78, 0.02), m_trim)
			var halo := Node3D.new()
			halo.position = Vector3(0.0, 0.76, -0.34)
			head_att.add_child(halo)
			_add_cyl(halo, 0.54, 0.54, 0.045, Vector3.ZERO, m_trim, Vector3(90.0, 0.0, 0.0))
			for hi in range(6):
				var hang: float = float(hi) * (TAU / 6.0)
				_add_cyl(halo, 0.015, 0.05, 0.22, Vector3(cos(hang) * 0.58, sin(hang) * 0.58, 0.0), m_glow, Vector3(0.0, 0.0, rad_to_deg(hang) - 90.0))
		"BARROW_EYES":
			_add_sphere(head_att, 0.062, Vector3(-0.16, 0.48, 0.52), m_visor)
			_add_sphere(head_att, 0.062, Vector3(0.16, 0.48, 0.52), m_visor)
			_add_cyl(head_att, 0.52, 0.54, 0.08, Vector3(0.0, 0.86, 0.04), m_trim)

func _apply_gender_bone_silhouette() -> void:
	if glb_skeleton == null or _has_baked_pbr_rig:
		return
	var eff_head_sc: Vector3 = hero_head_scale
	if archetype != "HERO":
		if glb_head_bone >= 0:
			glb_skeleton.set_bone_pose_scale(glb_head_bone, eff_head_sc)
		return
	if hero_gender == "FEMALE":
		# Distinct feminine hourglass silhouette: flared hips, cinched slender waist, narrower shoulders, slender arms!
		if glb_hips_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_hips_bone, Vector3(1.08, 1.00, 1.06))
		if glb_spine_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_spine_bone, Vector3(0.76, 1.04, 0.78))
		if glb_chest_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_chest_bone, Vector3(1.08, 0.97, 1.08))
		if glb_arm_l_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_arm_l_bone, Vector3(0.92, 1.02, 0.92))
		if glb_arm_r_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_arm_r_bone, Vector3(0.92, 1.02, 0.92))
		if glb_hand_l_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_hand_l_bone, Vector3(1.16, 1.00, 1.16))
		if glb_hand_r_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_hand_r_bone, Vector3(1.16, 1.00, 1.16))
		if glb_head_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_head_bone, eff_head_sc)
	else:
		# Distinct heroic masculine V-taper: trim hips, broad athletic shoulders & strong armored arms!
		if glb_hips_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_hips_bone, Vector3(0.96, 1.00, 0.96))
		if glb_spine_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_spine_bone, Vector3(1.02, 1.00, 1.02))
		if glb_chest_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_chest_bone, Vector3(1.12, 1.02, 1.06))
		if glb_arm_l_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_arm_l_bone, Vector3(0.98, 1.00, 0.98))
		if glb_arm_r_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_arm_r_bone, Vector3(0.98, 1.00, 0.98))
		if glb_hand_l_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_hand_l_bone, Vector3(0.94, 0.98, 0.94))
		if glb_hand_r_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_hand_r_bone, Vector3(0.94, 0.98, 0.94))
		if glb_head_bone >= 0: glb_skeleton.set_bone_pose_scale(glb_head_bone, eff_head_sc)

func _build_hero_hip_lantern(hips_att: Node3D, m_iron: Material, m_brass: Material) -> void:
	# Forged Crucible Hip Lantern hanging snugly from left belt — visually dims when [L] Stealth Mode is toggled!
	lantern_pivot = Node3D.new()
	if _has_baked_pbr_rig:
		lantern_pivot.position = Vector3(-0.22, 0.02, 0.06)
		lantern_pivot.scale = Vector3(0.74, 0.74, 0.74)
	else:
		lantern_pivot.position = Vector3(-0.44, 0.16, 0.14)
	hips_att.add_child(lantern_pivot)

	# Suspension hook & iron cage
	_add_cyl(lantern_pivot, 0.022, 0.022, 0.10, Vector3(0.0, -0.04, 0.0), m_iron)
	_add_cyl(lantern_pivot, 0.06, 0.11, 0.07, Vector3(0.0, -0.11, 0.0), m_brass)
	_add_cyl(lantern_pivot, 0.10, 0.08, 0.05, Vector3(0.0, -0.29, 0.0), m_iron)
	for li in range(4):
		var lang: float = float(li) * (PI * 0.5) + PI * 0.25
		_add_cyl(lantern_pivot, 0.014, 0.014, 0.18, Vector3(cos(lang) * 0.088, -0.20, sin(lang) * 0.088), m_iron)

	# Glowing amber lantern glass core (swaps emission on set_lantern_lit!)
	var m_flame := _make_pbr_mat(Color("#fde68a"), 0.05, 0.14, Color("#ffae33"), 3.6)
	lantern_flame_mesh = _add_cyl(lantern_pivot, 0.072, 0.068, 0.15, Vector3(0.0, -0.20, 0.0), m_flame)

	# Real 3D OmniLight3D warming the hero's own steel greaves & cloak!
	lantern_omni = OmniLight3D.new()
	lantern_omni.position = Vector3(-0.08, -0.20, 0.12)
	lantern_omni.light_color = Color("#ffb347")
	lantern_omni.light_energy = 1.35
	lantern_omni.omni_range = 1.65
	lantern_pivot.add_child(lantern_omni)
	set_lantern_lit(lantern_lit_state)

func set_lantern_lit(lit: bool) -> void:
	lantern_lit_state = lit
	if is_instance_valid(lantern_omni):
		var show_lo: bool = lit and not suppress_local_lantern_light
		lantern_omni.visible = show_lo
		lantern_omni.light_energy = 1.35 if show_lo else 0.0
	if is_instance_valid(lantern_flame_mesh):
		var mat := lantern_flame_mesh.material_override as StandardMaterial3D
		if mat != null:
			if lit:
				mat.albedo_color = Color("#fde68a")
				mat.emission_enabled = true
				mat.emission = Color("#ffae33")
				mat.emission_energy_multiplier = 3.6
			else:
				mat.albedo_color = Color("#334155")
				mat.emission_enabled = false
				mat.emission_energy_multiplier = 0.0

func _attach_archetype_gear(arch: String) -> void:
	# Bone-attached tactile 3D silhouette gear for every enemy archetype & Boss (moves live with every swing & walk step!)
	var m_oak := _make_pbr_mat(Color("#5c3a21"), 0.08, 0.76)
	var m_iron := _make_pbr_mat(Color("#475569"), 0.84, 0.34)
	var m_dark_iron := _make_pbr_mat(Color("#27303d"), 0.80, 0.42)
	var m_gold := _make_pbr_mat(Color("#c4933b"), 0.88, 0.26)
	var m_ember := _make_pbr_mat(Color("#ff6b1a"), 0.0, 0.32, Color("#ff6b1a"), 3.4)
	var m_arc := _make_pbr_mat(Color("#38bdf8"), 0.10, 0.18, Color("#38bdf8"), 3.2)
	match arch:
		"POWDER_BEARER":
			var b_chest: Node3D = _make_bone_attach(["chest", "spine"])
			var keg_glb: Node3D = _load_gear_glb("powder_keg")
			if keg_glb != null:
				keg_glb.position = Vector3(0.0, 0.10, -0.26)
				keg_glb.rotation_degrees = Vector3(14.0, 0.0, 8.0)
				keg_glb.scale = Vector3(0.92, 0.92, 0.92)
				_upgrade_enemy_weapon_pbr_recursive(keg_glb)
				b_chest.add_child(keg_glb)
			else:
				var keg := Node3D.new()
				keg.position = Vector3(0.0, 0.12, -0.34)
				keg.rotation_degrees = Vector3(14.0, 0.0, 8.0)
				b_chest.add_child(keg)
				_add_cyl(keg, 0.23, 0.23, 0.58, Vector3.ZERO, m_oak)
				_add_cyl(keg, 0.245, 0.245, 0.06, Vector3(0.0, 0.16, 0.0), m_iron)
				_add_cyl(keg, 0.245, 0.245, 0.06, Vector3(0.0, -0.16, 0.0), m_iron)
				_add_cyl(keg, 0.022, 0.022, 0.16, Vector3(0.02, 0.35, 0.0), m_oak)
				_add_sphere(keg, 0.072, Vector3(0.03, 0.45, 0.0), m_ember)
			var b_hand_rp: Node3D = _make_bone_attach(["handslot.r", "hand.r", "wrist.r"])
			var pb_dag: Node3D = _load_weapon_glb("dagger")
			if pb_dag != null:
				pb_dag.scale = Vector3(1.25, 1.15, 1.25)
				_upgrade_enemy_weapon_pbr_recursive(pb_dag)
				b_hand_rp.add_child(pb_dag)
		"GOBLIN":
			var b_hand_rg: Node3D = _make_bone_attach(["handslot.r", "hand.r", "wrist.r"])
			var gob_wpn: Node3D = _load_weapon_glb("saber")
			if gob_wpn != null:
				gob_wpn.scale = Vector3(1.35, 1.08, 1.35)
				_upgrade_enemy_weapon_pbr_recursive(gob_wpn)
				b_hand_rg.add_child(gob_wpn)
		"ORC":
			var b_hand_ro: Node3D = _make_bone_attach(["handslot.r", "hand.r", "wrist.r"])
			var orc_wpn: Node3D = _load_weapon_glb("mace")
			if orc_wpn != null:
				orc_wpn.scale = Vector3(1.25, 1.15, 1.25)
				_upgrade_enemy_weapon_pbr_recursive(orc_wpn)
				b_hand_ro.add_child(orc_wpn)
		"ALLY":
			var b_hand_ra: Node3D = _make_bone_attach(["handslot.r", "hand.r", "wrist.r"])
			var ally_wpn: Node3D = _load_weapon_glb("estoc")
			if ally_wpn != null:
				ally_wpn.scale = Vector3(1.35, 1.05, 1.35)
				_upgrade_enemy_weapon_pbr_recursive(ally_wpn)
				b_hand_ra.add_child(ally_wpn)
		"SHIELD_WARDEN":
			var b_hand_l: Node3D = _make_bone_attach(["handslot.l", "hand.l", "wrist.l"])
			var sh_glb_w: Node3D = _load_weapon_glb("kite_shield")
			if sh_glb_w != null:
				sh_glb_w.position = Vector3(0.02, 0.06, 0.15)
				sh_glb_w.rotation_degrees = Vector3(-34.0, 0.0, -90.0)
				sh_glb_w.scale = Vector3(1.08, 1.08, 1.08)
				_upgrade_enemy_weapon_pbr_recursive(sh_glb_w)
				b_hand_l.add_child(sh_glb_w)
			else:
				var sh := Node3D.new()
				sh.position = Vector3(0.0, 0.02, 0.18)
				b_hand_l.add_child(sh)
				_add_box(sh, Vector3(0.68, 1.14, 0.10), Vector3.ZERO, m_dark_iron)
			var b_hand_rw: Node3D = _make_bone_attach(["handslot.r", "hand.r", "wrist.r"])
			var sw_glb: Node3D = _load_weapon_glb("mace")
			if sw_glb != null:
				sw_glb.scale = Vector3(1.28, 1.18, 1.28)
				_upgrade_enemy_weapon_pbr_recursive(sw_glb)
				b_hand_rw.add_child(sw_glb)
		"MARKSMAN":
			var b_hand_r: Node3D = _make_bone_attach(["handslot.r", "hand.r", "wrist.r"])
			var xbow_glb: Node3D = _load_weapon_glb("crossbow")
			if xbow_glb != null:
				xbow_glb.position = Vector3(0.0, 0.06, 0.04)
				xbow_glb.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
				xbow_glb.scale = Vector3(1.05, 1.05, 1.05)
				_upgrade_enemy_weapon_pbr_recursive(xbow_glb)
				b_hand_r.add_child(xbow_glb)
			else:
				var bow := Node3D.new()
				bow.position = Vector3(0.0, 0.04, 0.14)
				b_hand_r.add_child(bow)
				_add_box(bow, Vector3(0.095, 0.095, 0.78), Vector3.ZERO, m_oak)
				_add_box(bow, Vector3(0.84, 0.07, 0.085), Vector3(0.0, 0.02, 0.26), m_iron)
				_add_box(bow, Vector3(0.14, 0.04, 0.10), Vector3(0.0, 0.06, 0.22), m_gold)
				var m_bolt := _make_pbr_mat(Color("#ff4444"), 0.4, 0.25, Color("#ef4444"), 2.8)
				_add_sphere(bow, 0.062, Vector3(0.0, 0.06, 0.44), m_bolt)
		"FOUNDRY_BRUTE":
			var b_hand_rf: Node3D = _make_bone_attach(["handslot.r", "hand.r", "wrist.r"])
			var fb_wpn: Node3D = _load_weapon_glb("war_hammer")
			if fb_wpn != null:
				fb_wpn.scale = Vector3(1.26, 1.18, 1.26)
				_upgrade_enemy_weapon_pbr_recursive(fb_wpn)
				b_hand_rf.add_child(fb_wpn)
			if not _has_baked_pbr_rig:
				var b_chest: Node3D = _make_bone_attach(["chest", "spine"])
				_add_sphere(b_chest, 0.30, Vector3(-0.46, 0.24, 0.02), m_dark_iron, Vector3(1.15, 0.92, 1.15))
				_add_sphere(b_chest, 0.30, Vector3(0.46, 0.24, 0.02), m_dark_iron, Vector3(1.15, 0.92, 1.15))
				_add_cyl(b_chest, 0.02, 0.08, 0.24, Vector3(-0.52, 0.48, 0.0), m_iron, Vector3(0.0, 0.0, 22.0))
				_add_cyl(b_chest, 0.02, 0.08, 0.24, Vector3(0.52, 0.48, 0.0), m_iron, Vector3(0.0, 0.0, -22.0))
				_add_box(b_chest, Vector3(0.28, 0.12, 0.12), Vector3(0.0, 0.06, 0.24), m_ember)
		"ARC_ZEALOT":
			var b_hand_r: Node3D = _make_bone_attach(["handslot.r", "hand.r", "wrist.r"])
			var z_staff: Node3D = _load_weapon_glb("spire_staff")
			if z_staff != null:
				z_staff.scale = Vector3(1.02, 1.02, 1.02)
				_tint_staff_crystal(z_staff, Color("#38bdf8"))
				_upgrade_enemy_weapon_pbr_recursive(z_staff)
				b_hand_r.add_child(z_staff)
			else:
				var orb := Node3D.new()
				orb.position = Vector3(0.0, 0.36, 0.08)
				b_hand_r.add_child(orb)
				_add_sphere(orb, 0.16, Vector3.ZERO, m_arc)
				_add_cyl(orb, 0.24, 0.24, 0.035, Vector3.ZERO, m_gold, Vector3(68.0, 0.0, 22.0))
				if spinning_focus_node == null:
					spinning_focus_node = orb
					spinning_focus_base_y = orb.position.y
		"BOSS":
			var has_bespoke_maul: bool = is_instance_valid(glb_model_inst) and glb_model_inst.find_child("BossPoleMaul", true, false) != null
			if not has_bespoke_maul:
				var b_hand_rb: Node3D = _make_bone_attach(["handslot.r", "hand.r", "wrist.r"])
				var bm_glb: Node3D = _load_weapon_glb("war_hammer")
				if bm_glb != null:
					bm_glb.scale = Vector3(1.38, 1.38, 1.38)
					_upgrade_enemy_weapon_pbr_recursive(bm_glb)
					b_hand_rb.add_child(bm_glb)
			if not _has_baked_pbr_rig:
				var b_chest: Node3D = _make_bone_attach(["chest"])
				_add_sphere(b_chest, 0.32, Vector3(-0.52, 0.24, 0.0), m_iron, Vector3(1.2, 0.95, 1.2))
				_add_sphere(b_chest, 0.32, Vector3(0.52, 0.24, 0.0), m_iron, Vector3(1.2, 0.95, 1.2))
				_add_sphere(b_chest, 0.24, Vector3(0.0, 0.10, 0.34), m_ember, Vector3(1.1, 0.9, 0.5))

func set_overseer_regalia(enabled: bool = true) -> void:
	# Floor VIP Overseer prestige regalia: 1.12x stature, bone-attached 3D Gilded Iron Crown, fluted gold pauldrons & crimson mantle!
	if not enabled or overseer_regalia_built or rig_root == null:
		return
	overseer_regalia_built = true
	rig_root.scale *= 1.12
	var m_gold := _make_pbr_mat(Color("#e6b64c"), 0.90, 0.22, Color("#b8801e"), 0.35)
	var m_obsidian := _make_pbr_mat(Color("#1f2430"), 0.78, 0.34)
	var m_ruby := _make_pbr_mat(Color("#ef4444"), 0.2, 0.18, Color("#f43f5e"), 3.0)
	var m_crimson := _make_pbr_mat(Color("#7f1d1d"), 0.10, 0.68)

	# 1) Sculpted Gothic Iron-and-Gold Warlord Crown (.glb) mounted directly to head bone!
	var b_head: Node3D = _make_bone_attach(["head"])
	var crown_glb: Node3D = _load_gear_glb("overseer_crown")
	if crown_glb != null:
		crown_glb.name = "OverseerCrown"
		crown_glb.position = Vector3(0.0, 0.27 if _has_baked_pbr_rig else 0.44, 0.0)
		crown_glb.scale = Vector3(0.84, 0.84, 0.84) if _has_baked_pbr_rig else Vector3(1.05, 1.05, 1.05)
		crown_glb.visible = _crown_visible_pref
		b_head.add_child(crown_glb)
		_overseer_crown_node = crown_glb
	else:
		var crown := Node3D.new()
		crown.name = "OverseerCrown"
		crown.position = Vector3(0.0, 0.34 if _has_baked_pbr_rig else 0.44, 0.02)
		crown.visible = _crown_visible_pref
		b_head.add_child(crown)
		_overseer_crown_node = crown
		_add_cyl(crown, 0.28, 0.25, 0.11, Vector3.ZERO, m_gold)
		for si in range(5):
			var a: float = (TAU * float(si)) / 5.0
			var spire_h: float = 0.24 if si == 0 else 0.17
			_add_cyl(crown, 0.014, 0.055, spire_h, Vector3(sin(a) * 0.23, 0.06 + spire_h * 0.45, cos(a) * 0.23), m_gold)
		_add_sphere(crown, 0.058, Vector3(0.0, 0.02, 0.27), m_ruby)

	# 2) Sculpted Draped Regal Crimson War-Cloak (.glb) on chest bone!
	var b_chest: Node3D = _make_bone_attach(["chest", "spine"])
	if not _has_baked_pbr_rig:
		for sx in [-1.0, 1.0]:
			_add_sphere(b_chest, 0.24, Vector3(sx * 0.42, 0.24, 0.0), m_obsidian, Vector3(1.18, 0.85, 1.18))
			_add_cyl(b_chest, 0.25, 0.25, 0.05, Vector3(sx * 0.42, 0.26, 0.0), m_gold, Vector3(0.0, 0.0, sx * -16.0))
	var mantle := Node3D.new()
	mantle.position = Vector3(0.0, 0.16 if _has_baked_pbr_rig else 0.24, -0.14 if _has_baked_pbr_rig else -0.22)
	b_chest.add_child(mantle)
	var ov_cloak: Node3D = _load_gear_glb("gothic_cloak")
	if ov_cloak != null:
		_tint_cloak_glb(ov_cloak, Color("#b8282c"), Color("#c9963a"))
		_upgrade_cloak_to_woven_pbr(ov_cloak, Color("#b8282c"), Color("#c9963a"))
		ov_cloak.scale = Vector3(1.12, 1.05, 1.08)
		mantle.add_child(ov_cloak)
	else:
		mantle.rotation_degrees = Vector3(12.0, 0.0, 0.0)
		_add_box(mantle, Vector3(0.68, 0.82, 0.06), Vector3(0.0, -0.36, -0.05), m_crimson)
		_add_box(mantle, Vector3(0.72, 0.08, 0.075), Vector3(0.0, -0.76, -0.05), m_gold)
	if cape_pivot == null:
		cape_pivot = mantle
	_disable_gear_shadows_recursive(b_head, 0.45)
	_disable_gear_shadows_recursive(b_chest, 0.45)

	# Subtle warm gilded rim OmniLight3D making Overseer metal catch extra glint
	var ov_l := OmniLight3D.new()
	ov_l.position = Vector3(0.0, 0.35, 0.45)
	ov_l.light_color = Color("#ffd466")
	ov_l.light_energy = 1.15
	ov_l.omni_range = 1.85
	b_chest.add_child(ov_l)

func _load_dais_tex(rel_path: String) -> Texture2D:
	if ResourceLoader.exists(rel_path):
		var t := load(rel_path) as Texture2D
		if t != null:
			return t
	if not FileAccess.file_exists(rel_path):
		return null
	var img := Image.new()
	if img.load(ProjectSettings.globalize_path(rel_path)) == OK:
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)
	return null

func _apply_dais_pbr_shader(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for si in range(mi.mesh.get_surface_count()):
				var base_mat := mi.get_active_material(si)
				if base_mat is StandardMaterial3D:
					var dup := (base_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					if dup.roughness_texture != null:
						dup.roughness = 1.0
					if dup.metallic_texture != null:
						dup.metallic = 1.0
					var d_sm: ShaderMaterial = _make_character_shader_mat(dup, 7, false, false, Color.WHITE, false)
					if d_sm != null:
						_hero_shader_mats.erase(d_sm)
						mi.set_surface_override_material(si, d_sm)
					else:
						mi.set_surface_override_material(si, dup)
	for ch in node.get_children():
		_apply_dais_pbr_shader(ch)

func enable_showcase_dais() -> void:
	# Carved Textured Gothic Cathedral Stone Dais + Tarnished Brass Bezel + Grounded Contact Shadow + 3-Point Rembrandt Studio Lighting!
	if showcase_dais_built:
		return
	showcase_dais_built = true
	current_yaw = deg_to_rad(18.0)
	target_yaw = deg_to_rad(18.0)
	if rig_root != null:
		rig_root.rotation.y = current_yaw
	if cam_3d != null and is_instance_valid(cam_3d):
		cam_3d.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam_3d.fov = 35.5
		cam_3d.position = Vector3(0.0, 1.32, 4.18)
		cam_3d.look_at_from_position(cam_3d.position, Vector3(0.0, 1.08, 0.0), Vector3.UP)
	if key_light_3d != null and is_instance_valid(key_light_3d):
		# REAL sub-millimeter PCF13 self-shadows dedicated purely to the Title Pedestal hero!
		key_light_3d.light_color = Color("#ffe0b8")
		key_light_3d.light_energy = 2.05
		key_light_3d.rotation_degrees = Vector3(-34.0, 38.0, 0.0)
		key_light_3d.shadow_enabled = true
		key_light_3d.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		key_light_3d.directional_shadow_max_distance = 5.5
		key_light_3d.shadow_bias = 0.024
		key_light_3d.shadow_normal_bias = 1.38
		key_light_3d.shadow_opacity = 0.86
		key_light_3d.shadow_blur = 1.0
	if rim_light_3d != null and is_instance_valid(rim_light_3d):
		rim_light_3d.light_color = Color("#8bc8ff")
		rim_light_3d.light_energy = 1.45
		rim_light_3d.rotation_degrees = Vector3(-18.0, -148.0, 0.0)
	if fill_light_3d != null and is_instance_valid(fill_light_3d):
		fill_light_3d.light_energy = 0.22

	# Subtle warm Rembrandt portrait fill sculpting facial planes & leather grain without washing out shadows!
	var face_fill := OmniLight3D.new()
	face_fill.position = Vector3(1.25, 2.05, 2.15)
	face_fill.light_color = Color("#ffdfb8")
	face_fill.light_energy = 0.42
	face_fill.omni_range = 5.4
	add_child(face_fill)

	# Cool sapphire studio back-rim kicker carving hair cards, velvet shoulders & cloak silhouette cleanly!
	var studio_rim := OmniLight3D.new()
	studio_rim.position = Vector3(-1.30, 2.18, -1.65)
	studio_rim.light_color = Color("#7cc0ff")
	studio_rim.light_energy = 1.35
	studio_rim.omni_range = 5.2
	add_child(studio_rim)

	var dais := Node3D.new()
	dais.position = Vector3(0.0, -0.02, 0.0)
	add_child(dais)

	var glow_c: Color = active_profile.get("glow_color", Color("#f59e0b"))
	var dais_glb: Node3D = _load_gear_glb("title_showcase_dais")
	if dais_glb != null:
		dais_glb.name = "TitleShowcaseDais"
		dais_glb.position = Vector3.ZERO
		_apply_dais_pbr_shader(dais_glb)
		dais.add_child(dais_glb)
	else:
		var m_basalt := _make_pbr_mat(Color("#545b68"), 0.08, 0.84)
		var t_bas_a := _load_dais_tex("res://art/pbr3d/cliff_basalt_albedo.png")
		var t_bas_n := _load_dais_tex("res://art/pbr3d/cliff_basalt_normal.png")
		if t_bas_a != null:
			m_basalt.albedo_texture = t_bas_a
			m_basalt.uv1_scale = Vector3(2.2, 2.2, 2.2)
		if t_bas_n != null:
			m_basalt.normal_enabled = true
			m_basalt.normal_texture = t_bas_n
			m_basalt.normal_scale = 1.15

		var m_slate := _make_pbr_mat(Color("#6b7482"), 0.10, 0.76)
		var t_flr_a := _load_dais_tex("res://art/pbr3d/floor_high_albedo.png")
		var t_flr_n := _load_dais_tex("res://art/pbr3d/floor_high_normal.png")
		if t_flr_a != null:
			m_slate.albedo_texture = t_flr_a
			m_slate.uv1_scale = Vector3(1.8, 1.8, 1.8)
		if t_flr_n != null:
			m_slate.normal_enabled = true
			m_slate.normal_texture = t_flr_n
			m_slate.normal_scale = 1.05

		var m_brass := _make_pbr_mat(Color("#b68634"), 0.88, 0.30)
		var m_rune := _make_pbr_mat(glow_c.darkened(0.20), 0.25, 0.28, glow_c, 1.15)

		# Stepped carved Gothic octagonal stone plinth slabs
		var lower_slab := MeshInstance3D.new()
		var cm1 := CylinderMesh.new()
		cm1.top_radius = 1.02
		cm1.bottom_radius = 1.14
		cm1.height = 0.18
		cm1.radial_segments = 8
		lower_slab.mesh = cm1
		lower_slab.material_override = m_basalt
		lower_slab.position = Vector3(0.0, -0.19, 0.0)
		dais.add_child(lower_slab)

		var upper_slab := MeshInstance3D.new()
		var cm2 := CylinderMesh.new()
		cm2.top_radius = 0.84
		cm2.bottom_radius = 0.90
		cm2.height = 0.12
		cm2.radial_segments = 8
		upper_slab.mesh = cm2
		upper_slab.material_override = m_slate
		upper_slab.position = Vector3(0.0, -0.06, 0.0)
		dais.add_child(upper_slab)

		# Tarnished forged-brass outer bezel + restrained inlaid ember rune ring!
		var rim := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.79
		tm.outer_radius = 0.86
		tm.rings = 20
		tm.ring_segments = 8
		rim.mesh = tm
		rim.material_override = m_brass
		rim.position = Vector3(0.0, 0.0, 0.0)
		dais.add_child(rim)

		var rune_ring := MeshInstance3D.new()
		var tm2 := TorusMesh.new()
		tm2.inner_radius = 0.63
		tm2.outer_radius = 0.655
		tm2.rings = 28
		tm2.ring_segments = 6
		rune_ring.mesh = tm2
		rune_ring.material_override = m_rune
		rune_ring.position = Vector3(0.0, 0.004, 0.0)
		dais.add_child(rune_ring)

	# Soft grounded Gaussian contact shadow right beneath hero boots on the stone dais!
	if ResourceLoader.exists("res://shaders/diorama_3d_contact_shadow.gdshader"):
		var sh_cs := load("res://shaders/diorama_3d_contact_shadow.gdshader") as Shader
		if sh_cs != null:
			var cs_mat := ShaderMaterial.new()
			cs_mat.shader = sh_cs
			cs_mat.set_shader_parameter("shadow_color", Vector3(0.004, 0.006, 0.014))
			cs_mat.set_shader_parameter("shadow_opacity", 0.82)
			cs_mat.set_shader_parameter("softness", 2.4)
			var cs_mi := MeshInstance3D.new()
			var cs_q := QuadMesh.new()
			cs_q.size = Vector2(1.18, 1.18)
			cs_mi.mesh = cs_q
			cs_mi.position = Vector3(0.0, 0.012, 0.0)
			cs_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			cs_mi.material_override = cs_mat
			dais.add_child(cs_mi)

	# Subtle warm forge hearth under-fill lifting cloak folds, greaves & gown pleats!
	var under_l := OmniLight3D.new()
	under_l.position = Vector3(-0.35, 0.28, 1.05)
	under_l.light_color = Color("#ffbe5c").lerp(glow_c, 0.22)
	under_l.light_energy = 1.15
	under_l.omni_range = 3.2
	dais.add_child(under_l)

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var found := _find_anim_player(ch)
		if found != null:
			return found
	return null

func _make_pbr_mat(col: Color, metallic: float = 0.25, rough: float = 0.52, emit: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m

func _make_mat(col: Color, metallic: float = 0.25, rough: float = 0.52, emit: Color = Color.BLACK, emit_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	if emit_e > 0.0:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_e
	return m

func _add_capsule(parent: Node3D, rad: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = rad
	cm.height = h
	cm.radial_segments = 12
	cm.rings = 4
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _add_sphere(parent: Node3D, rad: float, pos: Vector3, mat: Material, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = rad
	sm.height = rad * 2.0
	sm.radial_segments = 14
	sm.rings = 8
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi

func _add_cyl(parent: Node3D, top_r: float, bot_r: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = 12
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi

func _build_sculpted_rig() -> void:
	var scale_f: float = 1.26 if archetype == "BOSS" else (1.08 if archetype == "ORC" else (0.85 if archetype == "GOBLIN" else 1.0))
	rig_root.scale = Vector3(scale_f, scale_f, scale_f)

	var armor_c := Color("#526074")
	var trim_c := Color("#cbd5e1")
	var skin_c := Color("#94a3b8")
	var cloth_c := Color("#991b1b")
	var weapon_c := Color("#e2e8f0")
	var glow_c := Color("#38bdf8")
	var glow_e: float = 1.8

	if archetype == "HERO" and not active_profile.is_empty():
		armor_c = (active_profile.get("armor_tint", Color("#526074")) as Color).darkened(0.35)
		trim_c = active_profile.get("trim_color", Color("#d4a246"))
		cloth_c = active_profile.get("cloak_color", Color("#8b1e22"))
		glow_c = active_profile.get("glow_color", Color("#38bdf8"))
	else:
		match archetype:
			"GOBLIN":
				armor_c = Color("#57351d")
				trim_c = Color("#3f2614")
				skin_c = Color("#5c8d14")
				cloth_c = Color("#3b1c08")
				weapon_c = Color("#94a3b8")
				glow_c = Color("#fde047")
				glow_e = 1.4
			"ORC":
				armor_c = Color("#334155")
				trim_c = Color("#991b1b")
				skin_c = Color("#4d7c0f")
				cloth_c = Color("#7f1d1d")
				weapon_c = Color("#cbd5e1")
				glow_c = Color("#f97316")
				glow_e = 1.0
			"BOSS":
				armor_c = Color("#1c1922")
				trim_c = Color("#44403c")
				skin_c = Color("#18151b")
				cloth_c = Color("#9a3412")
				weapon_c = Color("#fb923c")
				glow_c = Color("#ff7b00")
				glow_e = 2.8
			"ALLY":
				armor_c = Color("#0ea5e9")
				trim_c = Color("#7dd3fc")
				skin_c = Color("#bae6fd")
				cloth_c = Color("#0369a1")
				weapon_c = Color("#e0f2fe")
				glow_c = Color("#38bdf8")
				glow_e = 2.2

	var m_armor := _make_mat(armor_c, 0.58, 0.38)
	var m_trim := _make_mat(trim_c, 0.72, 0.30)
	var m_skin := _make_mat(skin_c, 0.08, 0.78)
	var m_cloth := _make_mat(cloth_c, 0.05, 0.85)
	var m_weapon := _make_mat(weapon_c, 0.82, 0.22, glow_c if archetype in ["HERO", "BOSS", "ALLY"] else Color.BLACK, 0.7 if archetype == "HERO" else (2.2 if archetype == "BOSS" else 0.0))
	var m_glow := _make_mat(glow_c, 0.1, 0.18, glow_c, glow_e)
	var m_boot := _make_mat(Color("#1e293b"), 0.4, 0.5)

	pelvis = Node3D.new()
	pelvis.position = Vector3(0.0, 0.54, 0.0)
	rig_root.add_child(pelvis)

	left_leg = Node3D.new()
	left_leg.position = Vector3(-0.14, 0.0, 0.0)
	pelvis.add_child(left_leg)
	_add_capsule(left_leg, 0.085, 0.38, Vector3(0.0, -0.19, 0.0), m_armor)
	_add_sphere(left_leg, 0.095, Vector3(0.0, -0.44, 0.05), m_boot, Vector3(1.0, 0.75, 1.45))

	right_leg = Node3D.new()
	right_leg.position = Vector3(0.14, 0.0, 0.0)
	pelvis.add_child(right_leg)
	_add_capsule(right_leg, 0.085, 0.38, Vector3(0.0, -0.19, 0.0), m_armor)
	_add_sphere(right_leg, 0.095, Vector3(0.0, -0.44, 0.05), m_boot, Vector3(1.0, 0.75, 1.45))

	torso = Node3D.new()
	torso.position = Vector3(0.0, 0.04, 0.0)
	pelvis.add_child(torso)
	_add_cyl(torso, 0.25, 0.17, 0.52, Vector3(0.0, 0.28, 0.0), m_armor)
	_add_cyl(torso, 0.19, 0.21, 0.12, Vector3(0.0, 0.04, 0.0), m_cloth)
	if archetype == "BOSS":
		_add_sphere(torso, 0.17, Vector3(0.0, 0.30, 0.10), m_glow, Vector3(1.1, 0.9, 0.6))
	_add_sphere(torso, 0.14, Vector3(-0.30, 0.46, 0.0), m_trim, Vector3(1.15, 0.95, 1.15))
	_add_sphere(torso, 0.14, Vector3(0.30, 0.46, 0.0), m_trim, Vector3(1.15, 0.95, 1.15))

	cape = Node3D.new()
	cape.position = Vector3(0.0, 0.48, -0.16)
	torso.add_child(cape)
	if archetype in ["HERO", "BOSS", "ALLY"]:
		_add_cyl(cape, 0.18, 0.32, 0.66, Vector3(0.0, -0.34, -0.05), m_cloth, Vector3(8.0, 0.0, 0.0))

	head = Node3D.new()
	head.position = Vector3(0.0, 0.58, 0.0)
	torso.add_child(head)
	_add_sphere(head, 0.175, Vector3(0.0, 0.16, 0.0), m_skin if archetype in ["GOBLIN", "ORC"] else m_armor, Vector3(0.95, 1.08, 1.0))
	if archetype in ["HERO", "ALLY"]:
		_add_sphere(head, 0.09, Vector3(0.0, 0.16, 0.13), m_glow, Vector3(1.25, 0.32, 0.45))
		_add_cyl(head, 0.02, 0.05, 0.22, Vector3(0.0, 0.34, -0.03), m_cloth, Vector3(-25.0, 0.0, 0.0))
	elif archetype == "GOBLIN":
		_add_cyl(head, 0.01, 0.055, 0.24, Vector3(-0.22, 0.20, 0.0), m_skin, Vector3(0.0, 0.0, 72.0))
		_add_cyl(head, 0.01, 0.055, 0.24, Vector3(0.22, 0.20, 0.0), m_skin, Vector3(0.0, 0.0, -72.0))
		_add_sphere(head, 0.045, Vector3(-0.06, 0.18, 0.14), m_glow)
		_add_sphere(head, 0.045, Vector3(0.06, 0.18, 0.14), m_glow)
	elif archetype in ["ORC", "BOSS"]:
		_add_sphere(head, 0.185, Vector3(0.0, 0.23, 0.0), m_trim, Vector3(1.02, 0.65, 1.02))
		_add_cyl(head, 0.015, 0.055, 0.28, Vector3(-0.18, 0.36, 0.02), m_glow if archetype == "BOSS" else m_trim, Vector3(0.0, 0.0, 26.0))
		_add_cyl(head, 0.015, 0.055, 0.28, Vector3(0.18, 0.36, 0.02), m_glow if archetype == "BOSS" else m_trim, Vector3(0.0, 0.0, -26.0))
		_add_sphere(head, 0.042, Vector3(-0.06, 0.16, 0.15), m_glow)
		_add_sphere(head, 0.042, Vector3(0.06, 0.16, 0.15), m_glow)

	right_arm = Node3D.new()
	right_arm.position = Vector3(0.30, 0.44, 0.0)
	torso.add_child(right_arm)
	_add_capsule(right_arm, 0.075, 0.36, Vector3(0.0, -0.17, 0.0), m_armor)
	_add_cyl(right_arm, 0.03, 0.03, 0.22, Vector3(0.0, -0.32, 0.15), m_trim, Vector3(0.0, 0.0, 90.0))
	var blade_len: float = 0.88 if archetype == "BOSS" else (0.72 if archetype == "HERO" else (0.60 if archetype == "ORC" else 0.44))
	var blade_r: float = 0.075 if archetype in ["ORC", "BOSS"] else 0.048
	_fallback_weapon_mi = _add_cyl(right_arm, 0.008, blade_r, blade_len, Vector3(0.0, -0.32, 0.16 + blade_len * 0.5), m_weapon, Vector3(90.0, 0.0, 0.0))

	left_arm = Node3D.new()
	left_arm.position = Vector3(-0.30, 0.44, 0.0)
	torso.add_child(left_arm)
	_add_capsule(left_arm, 0.075, 0.36, Vector3(0.0, -0.17, 0.0), m_armor)
	if archetype in ["HERO", "ALLY"]:
		_add_sphere(left_arm, 0.22, Vector3(-0.08, -0.22, 0.12), m_trim, Vector3(0.22, 1.15, 0.85))
		_add_sphere(left_arm, 0.15, Vector3(-0.10, -0.22, 0.12), m_cloth, Vector3(0.22, 1.05, 0.78))

# ==============================================================================
# PUBLIC ANIMATION & FACING API
# ==============================================================================

func face_direction(dir: Vector2i) -> void:
	if dir == Vector2i.ZERO:
		return
	target_yaw = atan2(float(dir.x), float(dir.y))

func face_vector(v: Vector2) -> void:
	if v.length_squared() < 0.0001:
		return
	target_yaw = atan2(v.x, v.y)

func snap_facing_direction(dir: Vector2i) -> void:
	if dir == Vector2i.ZERO:
		return
	target_yaw = atan2(float(dir.x), float(dir.y))
	current_yaw = target_yaw
	if rig_root != null:
		rig_root.rotation.y = current_yaw

func snap_facing_vector(v: Vector2) -> void:
	if v.length_squared() < 0.0001:
		return
	target_yaw = atan2(v.x, v.y)
	current_yaw = target_yaw
	if rig_root != null:
		rig_root.rotation.y = current_yaw

func play_walk(dir: Vector2i) -> void:
	face_direction(dir)
	walk_timer = 0.24
	if not _has_loco_feed:
		_loco_vel = Vector2(float(dir.x), float(dir.y)).normalized() * 140.0
		_loco_max_spd = 200.0

func set_locomotion(vel: Vector2, aim_vec: Vector2 = Vector2.ZERO, max_spd: float = 200.0, desired_vel: Vector2 = Vector2.INF, surface_kind: String = "", move_hold_t: float = 1.0, is_creep_tap: bool = false) -> void:
	_has_loco_feed = true
	_loco_vel = vel
	if aim_vec.length_squared() > 0.0001:
		_loco_aim = aim_vec.normalized()
	_loco_max_spd = maxf(60.0, max_spd)
	if is_finite(desired_vel.x) and is_finite(desired_vel.y):
		_desired_loco_vel = desired_vel
		_has_desired_vel = true
	else:
		_desired_loco_vel = vel
		_has_desired_vel = false
	if surface_kind != "":
		_surface_kind = surface_kind
	_loco_move_hold_t = move_hold_t
	_loco_is_creep_tap = is_creep_tap
	walk_timer = 0.0

func set_momentum_stride(amt: float) -> void:
	_momentum_stride_amt = clampf(amt if is_finite(amt) else 0.0, 0.0, 1.0)

func trigger_cut_plant(world_brake_dir_2d: Vector2, strength: float = 1.0) -> void:
	var s_y: float = sin(current_yaw)
	var c_y: float = cos(current_yaw)
	var bd: Vector2 = world_brake_dir_2d.normalized() if world_brake_dir_2d.length_squared() > 1e-4 else Vector2(s_y, c_y)
	var loc_dir := Vector2(bd.x * c_y - bd.y * s_y, bd.x * s_y + bd.y * c_y)
	var s_clamped: float = clampf(strength, 0.5, 1.3)
	if _phys_springs != null:
		_phys_springs.trigger_brake_impulse(loc_dir, strength)
	if _ik_solver != null:
		_ik_solver.trigger_brake_dip(-0.62 * s_clamped)
	_wpn_lag_vx = clampf(_wpn_lag_vx + loc_dir.x * 0.28 * s_clamped, -0.65, 0.65)
	_wpn_lag_vz = clampf(_wpn_lag_vz + loc_dir.y * 0.28 * s_clamped, -0.65, 0.65)

func set_terrain_sampler(cb: Callable) -> void:
	_terrain_sampler = cb

func set_world_motion_context(pos3: Vector3, surface_kind: String = "", lod_tier: int = 0, grounded: bool = true) -> void:
	_world_pos_3d = pos3
	_has_world_pos_3d = true
	_surface_kind = surface_kind
	_lod_tier = clampi(lod_tier, 0, 3)
	_grounded_3d = grounded

func set_surface_kind(surface_kind: String) -> void:
	_surface_kind = surface_kind

func is_motion_foundation_active() -> bool:
	return _motion_matcher != null and _motion_matcher.active

func consume_foot_planted_events() -> Array:
	if _pending_foot_events.is_empty():
		return []
	var out: Array = _pending_foot_events.duplicate()
	_pending_foot_events.clear()
	return out

func consume_brake_scuff_events() -> Array:
	if _pending_scuff_events.is_empty():
		return []
	var out: Array = _pending_scuff_events.duplicate()
	_pending_scuff_events.clear()
	return out

func _get_weight_class() -> int:
	if archetype in ["BOSS", "FOUNDRY_BRUTE"] or hero_id == "crag_forge":
		return 2
	if archetype == "GOBLIN" or hero_id == "night_veil":
		return 0
	return 1

static func _load_aaa_motion_meta() -> Dictionary:
	if _aaa_meta_loaded:
		return _aaa_meta
	_aaa_meta_loaded = true
	var p: String = "res://data/anim_motion_meta.json"
	if FileAccess.file_exists(p):
		var raw: String = FileAccess.get_file_as_string(p)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			_aaa_meta = parsed as Dictionary
	return _aaa_meta

static func _ensure_aaa_raw_library() -> AnimationLibrary:
	if _aaa_raw_loaded:
		return _aaa_raw_lib
	_aaa_raw_loaded = true
	var p: String = "res://models/animations/humanoid_aaa_anims.glb"
	if not ResourceLoader.exists(p):
		return null
	var packed := load(p) as PackedScene
	if packed == null:
		return null
	var tmp := packed.instantiate()
	if tmp == null:
		return null
	var ap: AnimationPlayer = _find_anim_player_static(tmp)
	var sk: Skeleton3D = _find_skeleton_static(tmp)
	if sk != null:
		var hi: int = sk.find_bone("hips")
		if hi >= 0:
			_aaa_ref_hips_rest = sk.get_bone_rest(hi).origin
	if ap != null:
		var raw_lib: AnimationLibrary = ap.get_animation_library("")
		if raw_lib != null:
			_aaa_raw_lib = raw_lib.duplicate(true) as AnimationLibrary
	tmp.free()
	return _aaa_raw_lib

static func _ensure_foundry_raw_library() -> AnimationLibrary:
	if _foundry_raw_loaded:
		return _foundry_raw_lib
	_foundry_raw_loaded = true
	var p: String = FOUNDRY_ANIM_GLB_PATH
	var tmp: Node = null
	var use_packed: bool = ResourceLoader.exists(p, "PackedScene")
	if use_packed and FileAccess.file_exists(p) and FileAccess.file_exists(p + ".import"):
		var glb_mtime: int = FileAccess.get_modified_time(p)
		if glb_mtime > 0:
			var cfg := ConfigFile.new()
			if cfg.load(p + ".import") == OK:
				var imp_path: String = str(cfg.get_value("remap", "path", ""))
				if imp_path != "" and FileAccess.file_exists(imp_path) and FileAccess.get_modified_time(imp_path) < glb_mtime:
					use_packed = false
	if use_packed:
		var packed := load(p) as PackedScene
		if packed != null:
			tmp = packed.instantiate()
	elif FileAccess.file_exists(p):
		var gltf_doc := GLTFDocument.new()
		var gltf_state := GLTFState.new()
		if gltf_doc.append_from_file(ProjectSettings.globalize_path(p), gltf_state) == OK:
			tmp = gltf_doc.generate_scene(gltf_state)
	if tmp == null:
		return null
	var ap: AnimationPlayer = _find_anim_player_static(tmp)
	var sk: Skeleton3D = _find_skeleton_static(tmp)
	if sk != null:
		var hi: int = sk.find_bone("hips")
		if hi >= 0:
			_foundry_ref_hips_rest = sk.get_bone_rest(hi).origin
	if ap != null:
		var raw_lib: AnimationLibrary = ap.get_animation_library("")
		if raw_lib != null:
			_foundry_raw_lib = raw_lib.duplicate(true) as AnimationLibrary
			for aname_sn in _foundry_raw_lib.get_animation_list():
				var aname: String = str(aname_sn)
				if aname != "RESET":
					_foundry_clip_names[aname] = true
	tmp.free()
	return _foundry_raw_lib

static func _ensure_foundry_v2_raw_library() -> AnimationLibrary:
	if _foundry_v2_raw_loaded:
		return _foundry_v2_raw_lib
	_foundry_v2_raw_loaded = true
	var p: String = FOUNDRY_V2_ANIM_GLB_PATH
	var tmp: Node = null
	var use_packed: bool = ResourceLoader.exists(p, "PackedScene")
	if use_packed and FileAccess.file_exists(p) and FileAccess.file_exists(p + ".import"):
		var glb_mtime: int = FileAccess.get_modified_time(p)
		if glb_mtime > 0:
			var cfg := ConfigFile.new()
			if cfg.load(p + ".import") == OK:
				var imp_path: String = str(cfg.get_value("remap", "path", ""))
				if imp_path != "" and FileAccess.file_exists(imp_path) and FileAccess.get_modified_time(imp_path) < glb_mtime:
					use_packed = false
	if use_packed:
		var packed := load(p) as PackedScene
		if packed != null:
			tmp = packed.instantiate()
	elif FileAccess.file_exists(p):
		var gltf_doc := GLTFDocument.new()
		var gltf_state := GLTFState.new()
		if gltf_doc.append_from_file(ProjectSettings.globalize_path(p), gltf_state) == OK:
			tmp = gltf_doc.generate_scene(gltf_state)
	if tmp == null:
		return null
	var ap: AnimationPlayer = _find_anim_player_static(tmp)
	var sk: Skeleton3D = _find_skeleton_static(tmp)
	if sk != null:
		var hi: int = sk.find_bone("hips")
		if hi >= 0:
			_foundry_v2_ref_hips_rest = sk.get_bone_rest(hi).origin
	if ap != null:
		var raw_lib: AnimationLibrary = ap.get_animation_library("")
		if raw_lib != null:
			_foundry_v2_raw_lib = raw_lib.duplicate(true) as AnimationLibrary
			for aname_sn in _foundry_v2_raw_lib.get_animation_list():
				var aname: String = str(aname_sn)
				if aname != "RESET":
					if aname == "Enemy_Stagger":
						_foundry_v2_clip_names["Enemy_Stagger_Loop"] = true
					else:
						_foundry_v2_clip_names[aname] = true
	tmp.free()
	return _foundry_v2_raw_lib

static func _find_anim_player_static(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var f := _find_anim_player_static(ch)
		if f != null:
			return f
	return null

static func _find_skeleton_static(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for ch in node.get_children():
		var f := _find_skeleton_static(ch)
		if f != null:
			return f
	return null

func _mount_aaa_animation_library(model_key: String) -> void:
	if glb_anim_player == null or glb_skeleton == null or glb_hips_bone < 0:
		return
	var meta: Dictionary = _load_aaa_motion_meta()
	var raw_lib: AnimationLibrary = _ensure_aaa_raw_library()
	var foundry_lib: AnimationLibrary = _ensure_foundry_raw_library()
	var foundry_v2_lib: AnimationLibrary = _ensure_foundry_v2_raw_library()
	if raw_lib == null and foundry_lib == null and foundry_v2_lib == null:
		return
	var root_n: Node = glb_anim_player.get_node_or_null(glb_anim_player.root_node)
	if root_n == null:
		root_n = glb_model_inst
	var skel_rel: String = str(root_n.get_path_to(glb_skeleton))
	var my_hips_rest: Vector3 = glb_skeleton.get_bone_rest(glb_hips_bone).origin
	var hips_ratio: float = clampf(my_hips_rest.y / maxf(0.25, _aaa_ref_hips_rest.y), 0.45, 1.55)
	var foundry_hips_ratio: float = clampf(my_hips_rest.y / maxf(0.25, _foundry_ref_hips_rest.y), 0.45, 1.55)
	var foundry_v2_hips_ratio: float = clampf(my_hips_rest.y / maxf(0.25, _foundry_v2_ref_hips_rest.y), 0.45, 1.55)
	var f_tag: String = "f1" if foundry_lib != null else "f0"
	var cache_k: String = "%s|%s|%.3f|%s" % [model_key, skel_rel, my_hips_rest.y, f_tag]

	var lib: AnimationLibrary = null
	if _aaa_lib_cache.has(cache_k):
		lib = _aaa_lib_cache[cache_k] as AnimationLibrary
	else:
		lib = AnimationLibrary.new()
		var clips_meta: Dictionary = meta.get("clips", {})
		if raw_lib != null:
			for aname_sn in raw_lib.get_animation_list():
				var aname: String = str(aname_sn)
				var src_a: Animation = raw_lib.get_animation(aname_sn)
				if src_a == null:
					continue
				var dup_a := src_a.duplicate(true) as Animation
				var cinfo: Dictionary = clips_meta.get(aname, {})
				dup_a.loop_mode = Animation.LOOP_LINEAR if bool(cinfo.get("loop", false)) else Animation.LOOP_NONE
				for ti in range(dup_a.get_track_count() - 1, -1, -1):
					var ttype: int = dup_a.track_get_type(ti)
					var tp: NodePath = dup_a.track_get_path(ti)
					var bsub: String = str(tp.get_concatenated_subnames())
					if bsub == "" or glb_skeleton.find_bone(bsub) < 0:
						dup_a.remove_track(ti)
						continue
					# Strip ALL scale tracks (keeps 4-stage ribcage breathing pure!)
					if ttype == Animation.TYPE_SCALE_3D:
						dup_a.remove_track(ti)
						continue
					# Strip ALL limb position tracks except hips (preserves exact per-hero/enemy anatomy!)
					if ttype == Animation.TYPE_POSITION_3D:
						if bsub != "hips":
							dup_a.remove_track(ti)
							continue
						# Rescale hips displacement cleanly around this character's exact rest hips height!
						for ki in range(dup_a.track_get_key_count(ti)):
							var kv: Vector3 = dup_a.track_get_key_value(ti, ki)
							var rel_v: Vector3 = (kv - _aaa_ref_hips_rest) * hips_ratio
							dup_a.track_set_key_value(ti, ki, my_hips_rest + rel_v)
					dup_a.track_set_path(ti, NodePath("%s:%s" % [skel_rel, bsub]))
				lib.add_animation(StringName(aname), dup_a)
		if foundry_lib != null:
			for f_sn in foundry_lib.get_animation_list():
				var fname: String = str(f_sn)
				if fname == "RESET" or lib.has_animation(StringName(fname)):
					continue
				var f_src: Animation = foundry_lib.get_animation(f_sn)
				if f_src == null:
					continue
				var f_dup := f_src.duplicate(true) as Animation
				f_dup.loop_mode = Animation.LOOP_LINEAR if bool(FOUNDRY_CLIP_LOOPS.get(fname, false)) else Animation.LOOP_NONE
				for ti in range(f_dup.get_track_count() - 1, -1, -1):
					var ttype: int = f_dup.track_get_type(ti)
					var tp: NodePath = f_dup.track_get_path(ti)
					var bsub: String = str(tp.get_concatenated_subnames())
					if bsub == "" or glb_skeleton.find_bone(bsub) < 0:
						f_dup.remove_track(ti)
						continue
					if ttype == Animation.TYPE_SCALE_3D:
						f_dup.remove_track(ti)
						continue
					if ttype == Animation.TYPE_POSITION_3D:
						if bsub != "hips":
							f_dup.remove_track(ti)
							continue
						for ki in range(f_dup.track_get_key_count(ti)):
							var kv: Vector3 = f_dup.track_get_key_value(ti, ki)
							var rel_v: Vector3 = (kv - _foundry_ref_hips_rest) * foundry_hips_ratio
							f_dup.track_set_key_value(ti, ki, my_hips_rest + rel_v)
					f_dup.track_set_path(ti, NodePath("%s:%s" % [skel_rel, bsub]))
				lib.add_animation(StringName(fname), f_dup)
		_aaa_lib_cache[cache_k] = lib

	if not glb_anim_player.has_animation_library("aaa"):
		glb_anim_player.add_animation_library("aaa", lib)
	_aaa_lib_mounted = (raw_lib != null)
	_foundry_lib_mounted = (foundry_lib != null and not _foundry_clip_names.is_empty())

	var v2_lib: AnimationLibrary = null
	if foundry_v2_lib != null:
		var v2_cache_k: String = "%s|%s|%.3f|v2" % [model_key, skel_rel, my_hips_rest.y]
		if _aaa_v2_lib_cache.has(v2_cache_k):
			v2_lib = _aaa_v2_lib_cache[v2_cache_k] as AnimationLibrary
		else:
			v2_lib = AnimationLibrary.new()
			var v2_clips_meta: Dictionary = meta.get("clips", {})
			for v2_sn in foundry_v2_lib.get_animation_list():
				var v2_raw_name: String = str(v2_sn)
				if v2_raw_name == "RESET":
					continue
				var v2_name: String = "Enemy_Stagger_Loop" if v2_raw_name == "Enemy_Stagger" else v2_raw_name
				var v2_src: Animation = foundry_v2_lib.get_animation(v2_sn)
				if v2_src == null:
					continue
				var v2_dup := v2_src.duplicate(true) as Animation
				var v2_info: Dictionary = v2_clips_meta.get(v2_name, {})
				var v2_loop: bool = bool(FOUNDRY_V2_CLIP_LOOPS.get(v2_name, bool(v2_info.get("loop", false))))
				v2_dup.loop_mode = Animation.LOOP_LINEAR if v2_loop else Animation.LOOP_NONE
				for ti in range(v2_dup.get_track_count() - 1, -1, -1):
					var ttype: int = v2_dup.track_get_type(ti)
					var tp: NodePath = v2_dup.track_get_path(ti)
					var bsub: String = str(tp.get_concatenated_subnames())
					if bsub == "" or glb_skeleton.find_bone(bsub) < 0:
						v2_dup.remove_track(ti)
						continue
					if ttype == Animation.TYPE_SCALE_3D:
						v2_dup.remove_track(ti)
						continue
					if ttype == Animation.TYPE_POSITION_3D:
						if bsub != "hips":
							v2_dup.remove_track(ti)
							continue
						for ki in range(v2_dup.track_get_key_count(ti)):
							var kv: Vector3 = v2_dup.track_get_key_value(ti, ki)
							var rel_v: Vector3 = (kv - _foundry_v2_ref_hips_rest) * foundry_v2_hips_ratio
							v2_dup.track_set_key_value(ti, ki, my_hips_rest + rel_v)
					v2_dup.track_set_path(ti, NodePath("%s:%s" % [skel_rel, bsub]))
				v2_lib.add_animation(StringName(v2_name), v2_dup)
			_aaa_v2_lib_cache[v2_cache_k] = v2_lib
		if v2_lib != null and not glb_anim_player.has_animation_library("aaa_v2"):
			glb_anim_player.add_animation_library("aaa_v2", v2_lib)
	_foundry_v2_lib_mounted = (v2_lib != null and not _foundry_v2_clip_names.is_empty())
	if raw_lib == null:
		return

	# Cache Lower-Body & Upper-Body bone sets for seamless Upper/Lower Split Blending!
	_lower_bone_indices.clear()
	_upper_bone_indices.clear()
	for lb_name in ["hips", "upperleg.l", "lowerleg.l", "foot.l", "toes.l", "upperleg.r", "lowerleg.r", "foot.r", "toes.r"]:
		var li: int = glb_skeleton.find_bone(lb_name)
		if li >= 0:
			_lower_bone_indices.append(li)
	for ub_name in ["spine", "chest", "head", "upperarm.l", "lowerarm.l", "wrist.l", "hand.l", "handslot.l", "upperarm.r", "lowerarm.r", "wrist.r", "hand.r", "handslot.r"]:
		var ui: int = glb_skeleton.find_bone(ub_name)
		if ui >= 0:
			_upper_bone_indices.append(ui)

	# Lightweight sibling manual AnimationPlayer for Upper-Body combat/throw/cast/hit layering while moving!
	if _upper_anim_player == null and is_instance_valid(glb_model_inst):
		_upper_anim_player = AnimationPlayer.new()
		_upper_anim_player.name = "UpperBodyAnimPlayer"
		_upper_anim_player.callback_mode_process = AnimationPlayer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		glb_anim_player.get_parent().add_child(_upper_anim_player)
		_upper_anim_player.root_node = glb_anim_player.root_node
		_upper_anim_player.add_animation_library("aaa", lib)
		if v2_lib != null and not _upper_anim_player.has_animation_library("aaa_v2"):
			_upper_anim_player.add_animation_library("aaa_v2", v2_lib)

	# Mount 4-Pillar Natural Human Movement Foundation (shared KMDB v1 MotionDatabase + C1 Inertializer + Ramp/Grip IK + PD-Springs)
	_core_bone_indices.resize(MotionDatabase.NUM_BONES)
	for cbi in range(MotionDatabase.NUM_BONES):
		_core_bone_indices[cbi] = glb_skeleton.find_bone(MotionDatabase.CORE_BONE_NAMES[cbi])
	var shared_db: MotionDatabase = MotionDatabase.get_shared()
	if shared_db != null and shared_db.loaded:
		_motion_matcher = MotionMatcher.new()
		_motion_matcher.setup(shared_db, hero_id, archetype, my_hips_rest.y)
		_loco_warper = LocomotionWarper.new()
		_ik_solver = AnalyticalIKSolver.new()
		_ik_solver.bind_skeleton(glb_skeleton, _rest_foot_l_y, _rest_foot_r_y)
		_ik_solver.configure_for_hero(hero_id, hero_gender == "FEMALE")
		_phys_springs = PhysicalPoseSprings.new()
		_phys_springs.bind_skeleton(glb_skeleton, hero_id, archetype, archetype == "HERO" and hero_gender == "FEMALE")

func _clip_meta(clip_name: String) -> Dictionary:
	var bare: String = clip_name.trim_prefix("aaa_v2/").trim_prefix("aaa/")
	var clips: Dictionary = _load_aaa_motion_meta().get("clips", {})
	return clips.get(bare, {}) as Dictionary

func _resolve_action_key(clip_name: String) -> String:
	if clip_name == "" or glb_anim_player == null:
		return ""
	if clip_name.begins_with("aaa_v2/"):
		if glb_anim_player.has_animation(clip_name):
			return clip_name
		var fb_v2: String = "aaa/" + clip_name.trim_prefix("aaa_v2/")
		return fb_v2 if glb_anim_player.has_animation(fb_v2) else ""
	if clip_name.begins_with("aaa/"):
		return clip_name if glb_anim_player.has_animation(clip_name) else ""
	var k_v2: String = "aaa_v2/" + clip_name
	if glb_anim_player.has_animation(k_v2):
		return k_v2
	var k_v1: String = "aaa/" + clip_name
	if glb_anim_player.has_animation(k_v1):
		return k_v1
	return ""

func _start_action_clip(clip_name: String, force_full_body: bool = false, weight_override: int = -1) -> float:
	if not _aaa_lib_mounted or glb_anim_player == null:
		return 0.45
	var full_key: String = _resolve_action_key(clip_name)
	if full_key == "":
		return 0.45
	var cinfo: Dictionary = _clip_meta(full_key)
	var a_res: Animation = glb_anim_player.get_animation(full_key)
	var dur: float = a_res.length if (a_res != null and a_res.length > 0.05) else float(cinfo.get("duration", 0.65))
	var cancel_frac: float = float(cinfo.get("cancel_t", 0.65))
	var upper_ok: bool = bool(cinfo.get("upper_safe", false)) and not force_full_body
	var w_cls: int = weight_override if weight_override >= 0 else _get_weight_class()
	_windup_active = false
	_windup_timer = 0.0
	_turn_pivot_timer = 0.0

	if upper_ok and _upper_anim_player != null:
		# Seamless Upper-Body layer: allows striding/strafing cleanly while throwing flasks, casting, or quick slashing!
		_upper_clip_name = full_key
		_upper_elapsed = 0.0
		_upper_duration = dur
		_upper_cancel_t = dur * cancel_frac
		_upper_weight_class = w_cls
		_upper_anim_player.stop()
		_upper_anim_player.speed_scale = 1.0
		_upper_anim_player.play(full_key, 0.06)
		_upper_anim_player.advance(0.0)
	else:
		# Full-body committed combat arc (with cancelable recovery past cancel_t — NEVER amputated at 0.30s!)
		_foundry_action_clip = ""
		_foundry_action_elapsed = 0.0
		_foundry_action_hold_sec = -1.0
		_foundry_action_clip_len = 0.0
		_foundry_action_is_loop = false
		_work_idle_active = false
		_upper_clip_name = ""
		_upper_elapsed = 0.0
		_upper_duration = 0.0
		_full_action_clip = full_key
		_full_action_elapsed = 0.0
		_full_action_duration = dur
		_full_action_cancel_t = dur * cancel_frac
		_full_action_weight = w_cls
		_last_glb_anim = ""
		glb_anim_player.speed_scale = 1.0
		glb_anim_player.play(full_key, 0.07)
		glb_anim_player.advance(0.0)
		_last_glb_anim = full_key
	_urgent_render = true
	return dur

static func _eval_combat_speed_warp(u01: float, weight_class: int) -> float:
	# Non-linear AAA kinetic timing envelope: Coiled Anticipation -> Explosive Whip Snap -> Weighted Follow-Through!
	if weight_class == 2:
		# Heavy Colossus (Torvald, Foundry Brute, Warden Boss): weighty coil -> crushing snap -> heavy settle
		if u01 < 0.26: return 0.82
		if u01 < 0.50: return 1.58
		return 0.90
	elif weight_class == 0:
		# Lightning Agile (Nyx, Goblin): razor coil -> blazing whip -> crisp recovery
		if u01 < 0.22: return 1.15
		if u01 < 0.48: return 1.85
		return 1.08
	# Crisp Balanced (Vesper, Seraphina, Shield Warden)
	if u01 < 0.24: return 0.96
	if u01 < 0.48: return 1.65
	return 0.98

func play_attack(dir: Vector2i) -> void:
	face_direction(dir)
	var step: int = _attack_combo_step
	_attack_combo_step = (_attack_combo_step + 1) % 3
	_combo_reset_timer = 1.25
	_exertion = clampf(_exertion + 0.16, 0.0, 1.0)
	if _aaa_lib_mounted:
		var clip: String = "Attack_Sword_1"
		var force_full: bool = false
		if hero_id == "crag_forge" or hero_style == "2H":
			if step == 0:
				clip = "aaa_v2/Hero_Cleave_Combo1" if _resolve_action_key("aaa_v2/Hero_Cleave_Combo1") != "" else "Torvald_2H_Cleave"
			elif step == 1:
				clip = "aaa_v2/Hero_Cleave_Combo2" if _resolve_action_key("aaa_v2/Hero_Cleave_Combo2") != "" else "Torvald_2H_Reverse"
			else:
				clip = "aaa_v2/Hero_Heavy_Slam_Release" if _resolve_action_key("aaa_v2/Hero_Heavy_Slam_Release") != "" else "Torvald_2H_Cleave"
			force_full = true
		elif hero_id == "night_veil" or hero_style == "DUAL":
			clip = "Nyx_Dual_Slash_L" if step == 0 else ("Nyx_Dual_Slash_R" if step == 1 else "Nyx_Dual_XFinish")
			force_full = (step == 2)
		elif hero_id == "cinder_pact":
			clip = "Attack_Sword_1" if step != 1 else "Attack_Punch_2"
		elif hero_id == "rime_court":
			clip = "Seraphina_Staff_Lance"
		elif archetype == "BOSS":
			if step == 2:
				clip = "aaa_v2/Kael_Heavy_Slam_Impact" if _resolve_action_key("aaa_v2/Kael_Heavy_Slam_Impact") != "" else "Torvald_2H_Slam"
			else:
				clip = "aaa_v2/Hero_Cleave_Combo1" if (step % 2 == 0 and _resolve_action_key("aaa_v2/Hero_Cleave_Combo1") != "") else "Torvald_2H_Cleave"
			force_full = true
		elif archetype == "FOUNDRY_BRUTE":
			clip = "Torvald_2H_Slam" if step == 2 else "Torvald_2H_Cleave"
			force_full = true
		elif archetype == "GOBLIN":
			clip = "Nyx_Dual_Slash_R" if step % 2 == 0 else "Nyx_Dual_Slash_L"
		var dur: float = _start_action_clip(clip, force_full)
		attack_timer = dur
		return
	attack_timer = 0.56
	_last_glb_anim = ""
	_urgent_render = true

func play_heavy_attack(dir: Vector2i, is_sweet_spot: bool = false) -> void:
	face_direction(dir)
	_exertion = clampf(_exertion + (0.34 if is_sweet_spot else 0.26), 0.0, 1.0)
	if _aaa_lib_mounted:
		var clip: String = "Attack_Sword_1"
		if archetype == "BOSS":
			clip = "aaa_v2/Kael_Heavy_Slam_Impact" if _resolve_action_key("aaa_v2/Kael_Heavy_Slam_Impact") != "" else "Torvald_2H_Slam"
		elif hero_id == "crag_forge" or hero_style == "2H" or archetype == "FOUNDRY_BRUTE":
			clip = "aaa_v2/Hero_Heavy_Slam_Release" if _resolve_action_key("aaa_v2/Hero_Heavy_Slam_Release") != "" else "Torvald_2H_Slam"
		elif hero_id == "night_veil" or hero_style == "DUAL":
			clip = "Nyx_Dual_XFinish"
		elif hero_id == "cinder_pact":
			clip = "Attack_Punch_2"
		elif hero_id == "rime_court":
			clip = "Seraphina_Staff_Lance"
		var dur: float = _start_action_clip(clip, true)
		attack_timer = dur
		return
	attack_timer = 0.68
	_last_glb_anim = ""
	_urgent_render = true

func play_kick(dir: Vector2i) -> void:
	face_direction(dir)
	_exertion = clampf(_exertion + 0.20, 0.0, 1.0)
	if _aaa_lib_mounted:
		var clip: String = "Kick_Heavy"
		if hero_id == "crag_forge" or hero_style == "2H":
			clip = "aaa_v2/Hero_Kick_Spartan" if _resolve_action_key("aaa_v2/Hero_Kick_Spartan") != "" else "Torvald_2H_Punt" # Keeps BOTH hands locked on 2H Forge Maul while armored boot blasts forward!
		elif hero_id == "night_veil":
			clip = "Nyx_Vault_Kick"
		var dur: float = _start_action_clip(clip, true)
		kick_timer = dur
		return
	kick_timer = 0.56
	_last_glb_anim = ""
	_urgent_render = true

func play_parry_brace(dir: Vector2i = Vector2i.ZERO) -> void:
	if dir != Vector2i.ZERO:
		face_direction(dir)
	_exertion = clampf(_exertion + 0.14, 0.0, 1.0)
	if _aaa_lib_mounted:
		var clip: String = "aaa_v2/Hero_Parry_Brace" if _resolve_action_key("aaa_v2/Hero_Parry_Brace") != "" else "Enemy_Windup_Bash"
		var dur: float = _start_action_clip(clip, true)
		attack_timer = maxf(attack_timer, dur * 0.65)
		return
	_last_glb_anim = ""
	_urgent_render = true

func play_parry_riposte(dir: Vector2i = Vector2i.ZERO) -> void:
	if dir != Vector2i.ZERO:
		face_direction(dir)
	_exertion = clampf(_exertion + 0.28, 0.0, 1.0)
	if _aaa_lib_mounted:
		var clip: String = "aaa_v2/Hero_Parry_Riposte" if _resolve_action_key("aaa_v2/Hero_Parry_Riposte") != "" else "Torvald_2H_Cleave"
		var dur: float = _start_action_clip(clip, true)
		attack_timer = dur
		return
	attack_timer = 0.56
	_last_glb_anim = ""
	_urgent_render = true

func play_dash(dir: Vector2i) -> void:
	face_direction(dir)
	_exertion = clampf(_exertion + 0.26, 0.0, 1.0)
	if _aaa_lib_mounted:
		if hero_id == "crag_forge":
			dash_timer = 0.34
			_start_action_clip("Torvald_Ram_Charge", true, 2)
			_full_action_duration = 0.34
			_full_action_cancel_t = 0.28
			return
		var dur: float = _start_action_clip("Dodge_Roll", true)
		dash_timer = minf(0.42, dur * 0.55)
		_full_action_duration = dash_timer
		_full_action_cancel_t = dash_timer * 0.78
		return
	dash_timer = 0.32
	_last_glb_anim = ""
	_urgent_render = true

func play_throw(dir: Vector2i) -> void:
	face_direction(dir)
	_exertion = clampf(_exertion + 0.12, 0.0, 1.0)
	if _aaa_lib_mounted:
		var dur: float = _start_action_clip("Vesper_Flask_Throw", false)
		throw_timer = dur
		return
	throw_timer = 0.52
	_last_glb_anim = ""
	_urgent_render = true

func play_bellows_blast(dir: Vector2i) -> void:
	face_direction(dir)
	_exertion = clampf(_exertion + 0.18, 0.0, 1.0)
	trigger_impact_recoil(Vector2(-sin(current_yaw), -cos(current_yaw)), 0.75)
	if _aaa_lib_mounted:
		var dur: float = _start_action_clip("Vesper_Bellows_Blast", false, 1)
		cast_timer = dur
		return
	cast_timer = 0.54
	_last_glb_anim = ""
	_urgent_render = true

func play_staff_lance(dir: Vector2i) -> void:
	face_direction(dir)
	_exertion = clampf(_exertion + 0.12, 0.0, 1.0)
	if _aaa_lib_mounted:
		var dur: float = _start_action_clip("Seraphina_Staff_Lance", false, 1)
		cast_timer = dur
		return
	cast_timer = 0.54
	_last_glb_anim = ""
	_urgent_render = true

func play_stasis_cast(dir: Vector2i) -> void:
	face_direction(dir)
	_exertion = clampf(_exertion + 0.14, 0.0, 1.0)
	if _aaa_lib_mounted:
		var dur: float = _start_action_clip("Seraphina_Stasis_Cast", false, 1)
		cast_timer = dur
		return
	cast_timer = 0.62
	_last_glb_anim = ""
	_urgent_render = true

func play_ranged_shot(dir: Vector2i) -> void:
	face_direction(dir)
	_exertion = clampf(_exertion + 0.10, 0.0, 1.0)
	trigger_impact_recoil(Vector2(-sin(current_yaw), -cos(current_yaw)), 0.55)
	if _aaa_lib_mounted:
		var dur: float = _start_action_clip("Ranged_Shoot", false, 1)
		attack_timer = dur
		return
	attack_timer = 0.46
	_last_glb_anim = ""
	_urgent_render = true

func play_interact(dir: Vector2i = Vector2i.ZERO) -> void:
	if dir != Vector2i.ZERO:
		face_direction(dir)
	if _aaa_lib_mounted:
		var dur: float = _start_action_clip("Interact_Human", false, 1)
		interact_timer = minf(0.65, dur * 0.45)
		_upper_duration = interact_timer
		return
	interact_timer = 0.42
	_last_glb_anim = ""
	_urgent_render = true

func play_cast() -> void:
	_cast_variant = (_cast_variant + 1) % 2
	_exertion = clampf(_exertion + 0.12, 0.0, 1.0)
	if _aaa_lib_mounted:
		var clip: String = "Seraphina_Stasis_Cast" if hero_id == "rime_court" else "Spell_Cast"
		var dur: float = _start_action_clip(clip, false, 1)
		cast_timer = dur
		return
	cast_timer = 0.52
	_last_glb_anim = ""
	_urgent_render = true

func play_hit(impact_dir: Vector2 = Vector2.ZERO, heavy: bool = false) -> void:
	_exertion = clampf(_exertion + (0.34 if heavy else 0.20), 0.0, 1.0)
	# Directional 2nd-order spring torso & head whiplash aligned to exact incoming strike vector!
	var imp_mag: float = 1.45 if heavy else 1.0
	if impact_dir.length_squared() > 0.001:
		var idn: Vector2 = impact_dir.normalized()
		var f_dir := Vector2(sin(current_yaw), cos(current_yaw))
		var r_dir := Vector2(-f_dir.y, f_dir.x)
		var fwd_dot: float = idn.dot(f_dir)   # <0 hit from front -> snaps chest backward (+pitch); >0 hit from back -> snaps forward!
		var side_dot: float = idn.dot(r_dir)  # >0 hit from left pushing right -> rolls torso right!
		_hit_pitch_vel += clampf(-fwd_dot * 240.0 * imp_mag, -280.0, 280.0)
		_hit_roll_vel += clampf(side_dot * 220.0 * imp_mag, -260.0, 260.0)
		_hit_yaw_vel += clampf(-side_dot * 190.0 * imp_mag, -240.0, 240.0)
		if _phys_springs != null:
			_phys_springs.apply_directional_impulse(Vector2(side_dot, fwd_dot), imp_mag)
	else:
		_hit_pitch_vel += 185.0 * imp_mag
		_hit_yaw_vel += (110.0 if fmod(anim_time * 7.3, 2.0) > 1.0 else -110.0) * imp_mag
		if _phys_springs != null:
			_phys_springs.apply_directional_impulse(Vector2(0.0, -1.0), imp_mag)
	if heavy:
		_land_vel = clampf(_land_vel + 11.0, -6.0, 24.0) # Heavy stagger knee buckle!
	if _aaa_lib_mounted:
		var clip: String = "Hit_Head_Human" if heavy else "Hit_Chest_Human"
		var dur: float = _start_action_clip(clip, heavy, 1)
		hit_timer = dur
		return
	hit_timer = 0.38 if heavy else 0.30
	_last_glb_anim = ""
	_urgent_render = true

func play_windup(wkind: String, dur: float, wdir: Vector2 = Vector2.ZERO) -> void:
	if wdir.length_squared() > 0.001:
		face_vector(wdir)
	_windup_active = true
	_windup_kind = wkind
	_windup_timer = maxf(0.15, dur)
	_full_action_clip = ""
	_upper_clip_name = ""
	_foundry_action_clip = ""
	_foundry_action_elapsed = 0.0
	_foundry_action_hold_sec = -1.0
	_foundry_action_clip_len = 0.0
	_foundry_action_is_loop = false
	_work_idle_active = false
	_urgent_render = true

func stop_windup() -> void:
	_windup_active = false
	_windup_kind = ""
	_windup_timer = 0.0

func has_foundry_anim(clip_name: String) -> bool:
	if clip_name == "" or glb_anim_player == null:
		return false
	var bare: String = clip_name.trim_prefix("aaa_v2/").trim_prefix("aaa/")
	if FOUNDRY_V2_CLIP_LOOPS.has(bare) or _foundry_v2_clip_names.has(bare):
		if glb_anim_player.has_animation("aaa_v2/" + bare):
			return true
	if FOUNDRY_CLIP_LOOPS.has(bare) or _foundry_clip_names.has(bare):
		return glb_anim_player.has_animation("aaa/" + bare)
	return false

func _resolve_foundry_anim_key(clip_name: String) -> String:
	if clip_name == "" or glb_anim_player == null:
		return ""
	var bare: String = clip_name.trim_prefix("aaa_v2/").trim_prefix("aaa/")
	if clip_name.begins_with("aaa/"):
		if glb_anim_player.has_animation("aaa/" + bare):
			return "aaa/" + bare
	if FOUNDRY_V2_CLIP_LOOPS.has(bare) or _foundry_v2_clip_names.has(bare):
		if glb_anim_player.has_animation("aaa_v2/" + bare):
			return "aaa_v2/" + bare
	if FOUNDRY_CLIP_LOOPS.has(bare) or _foundry_clip_names.has(bare):
		if glb_anim_player.has_animation("aaa/" + bare):
			return "aaa/" + bare
	return ""

func set_work_idle_anim(clip_name: String) -> void:
	if clip_name == "":
		_work_idle_clip = ""
		if _work_idle_active:
			_work_idle_active = false
			if has_foundry_anim(_last_glb_anim):
				_last_glb_anim = ""
			_urgent_render = true
		return
	var full_key: String = _resolve_foundry_anim_key(clip_name)
	if full_key == "":
		_work_idle_clip = ""
		_work_idle_active = false
		return
	if _work_idle_clip != full_key:
		_work_idle_clip = full_key
		_urgent_render = true

func play_foundry_action(clip_name: String, blend_sec: float = 0.12, hold_sec: float = -1.0) -> bool:
	var full_key: String = _resolve_foundry_anim_key(clip_name)
	if full_key == "" or glb_anim_player == null:
		return false
	var bare: String = full_key.trim_prefix("aaa_v2/").trim_prefix("aaa/")
	var a_res: Animation = glb_anim_player.get_animation(full_key)
	var is_loop: bool = bool(FOUNDRY_V2_CLIP_LOOPS.get(bare, FOUNDRY_CLIP_LOOPS.get(bare, a_res != null and a_res.loop_mode != Animation.LOOP_NONE)))
	var clip_len: float = a_res.length if (a_res != null and a_res.length > 0.05) else 0.5
	if _foundry_action_clip == full_key and _foundry_action_is_loop and is_loop:
		if hold_sec > 0.0:
			_foundry_action_hold_sec = hold_sec
			_foundry_action_elapsed = 0.0
		else:
			_foundry_action_hold_sec = -1.0
		return true
	_full_action_clip = ""
	_full_action_elapsed = 0.0
	_full_action_duration = 0.0
	_upper_clip_name = ""
	_upper_elapsed = 0.0
	_upper_duration = 0.0
	_upper_blend_w = 0.0
	_windup_active = false
	_windup_timer = 0.0
	_turn_pivot_timer = 0.0
	_work_idle_active = false
	_foundry_action_clip = full_key
	_foundry_action_elapsed = 0.0
	_foundry_action_clip_len = clip_len
	_foundry_action_is_loop = is_loop
	_foundry_action_hold_sec = hold_sec if hold_sec > 0.0 else (-1.0 if is_loop else clip_len)
	var blend_t: float = maxf(0.0, blend_sec)
	glb_anim_player.speed_scale = 1.0
	if glb_anim_player.current_animation == full_key:
		glb_anim_player.stop()
	glb_anim_player.play(full_key, blend_t)
	glb_anim_player.advance(0.0)
	_last_glb_anim = full_key
	_urgent_render = true
	return true

func clear_foundry_action() -> void:
	if _foundry_action_clip == "":
		return
	var prev: String = _foundry_action_clip
	_foundry_action_clip = ""
	_foundry_action_elapsed = 0.0
	_foundry_action_hold_sec = -1.0
	_foundry_action_clip_len = 0.0
	_foundry_action_is_loop = false
	if _last_glb_anim == prev:
		_last_glb_anim = ""
	_urgent_render = true

func trigger_impact_recoil(impact_dir_or_strength: Variant = Vector2.ZERO, strength: float = 1.0) -> void:
	# Tactile 40-62ms skeleton hitstop + decaying directional hit-recoil spring aligned to impact_dir!
	var impact_dir: Vector2 = Vector2.ZERO
	var raw_strength: float = strength
	if impact_dir_or_strength is Vector2:
		impact_dir = impact_dir_or_strength as Vector2
	elif impact_dir_or_strength is float or impact_dir_or_strength is int:
		raw_strength = float(impact_dir_or_strength)
	var s: float = clampf(raw_strength if is_finite(raw_strength) else 1.0, 0.35, 1.50)
	_hitstop_timer = maxf(_hitstop_timer, lerpf(0.036, 0.062, clampf((s - 0.35) / 1.15, 0.0, 1.0)))
	_recoil_vel = clampf(_recoil_vel - 210.0 * s, -320.0, 120.0)
	if is_finite(impact_dir.x) and is_finite(impact_dir.y) and impact_dir.length_squared() > 0.0001:
		var idn: Vector2 = impact_dir.normalized()
		var f_dir := Vector2(sin(current_yaw), cos(current_yaw))
		var r_dir := Vector2(-f_dir.y, f_dir.x)
		var fwd_dot: float = clampf(idn.dot(f_dir), -1.0, 1.0)
		var side_dot: float = clampf(idn.dot(r_dir), -1.0, 1.0)
		_hit_pitch_vel = clampf(_hit_pitch_vel - fwd_dot * 195.0 * s, -280.0, 280.0)
		_hit_roll_vel = clampf(_hit_roll_vel + side_dot * 175.0 * s, -260.0, 260.0)
		_hit_yaw_vel = clampf(_hit_yaw_vel - side_dot * 145.0 * s, -240.0, 240.0)
		if _phys_springs != null:
			_phys_springs.apply_directional_impulse(Vector2(side_dot, fwd_dot), s)
	_urgent_render = true

func set_vitality_ratio(hp_ratio: float) -> void:
	_vitality_ratio = clampf(hp_ratio, 0.0, 1.0)

func get_aaa_anim_stats() -> Dictionary:
	var st: Dictionary = {
		"aaa_mounted": _aaa_lib_mounted,
		"aaa_clip_count": glb_anim_player.get_animation_library("aaa").get_animation_list().size() if (_aaa_lib_mounted and glb_anim_player != null and glb_anim_player.has_animation_library("aaa")) else 0,
		"aaa_v2_mounted": _foundry_v2_lib_mounted,
		"aaa_v2_clip_count": glb_anim_player.get_animation_library("aaa_v2").get_animation_list().size() if (_foundry_v2_lib_mounted and glb_anim_player != null and glb_anim_player.has_animation_library("aaa_v2")) else 0,
		"active_base_clip": _last_glb_anim,
		"active_upper_clip": _upper_clip_name,
		"upper_blend_w": _upper_blend_w,
		"windup_active": _windup_active,
		"windup_kind": _windup_kind,
		"turn_pivot_active": _turn_pivot_timer > 0.0,
		"breath_val": _last_breath_val,
		"exertion": _exertion,
		"vitality_ratio": _vitality_ratio,
		"hitstop_timer": _hitstop_timer,
		"motion_db_ready": is_motion_foundation_active(),
		"motion_cpu_us": _motion_cpu_us,
		"surface_kind": _surface_kind,
		"lod_tier": _lod_tier,
	}
	if _motion_matcher != null:
		var mm_st: Dictionary = _motion_matcher.get_stats()
		for k in mm_st.keys():
			st[k] = mm_st[k]
		st["is_micro_stepping"] = _motion_matcher.is_micro_stepping
		st["next_creep_foot"] = _motion_matcher.next_creep_foot
		st["stop_settle_timer"] = _motion_matcher.stop_settle_timer
	else:
		st["is_micro_stepping"] = false
		st["next_creep_foot"] = 0
		st["stop_settle_timer"] = 0.0
	if _ik_solver != null:
		st["foot_lock_l"] = _ik_solver.foot_locked[0]
		st["foot_lock_r"] = _ik_solver.foot_locked[1]
		st["ik_pelvis_drop_m"] = _ik_solver.pelvis_drop_m
		st["ik_err_l_m"] = _ik_solver.last_err_l_m
		st["ik_err_r_m"] = _ik_solver.last_err_r_m
		st["ik_grip_err_m"] = _ik_solver.last_grip_err_m
		st["standing_reposition_steps"] = _ik_solver.standing_reposition_steps
	else:
		st["standing_reposition_steps"] = 0
	if _phys_springs != null:
		st["com_pitch_deg"] = _phys_springs.last_com_pitch_deg
		st["com_roll_deg"] = _phys_springs.last_com_roll_deg
	return st

func play_jump(dir: Vector2i) -> void:
	if dir != Vector2i.ZERO:
		face_direction(dir)
	_exertion = clampf(_exertion + 0.16, 0.0, 1.0)
	if _aaa_lib_mounted:
		var dur: float = _start_action_clip("Jump_Start_Human", true)
		jump_timer = minf(0.24, dur * 0.24)
		_full_action_duration = jump_timer
		_full_action_cancel_t = jump_timer
		return
	jump_timer = 0.28
	_last_glb_anim = ""
	_urgent_render = true

func play_land(strength: float = 1.0) -> void:
	# Tactile 2nd-order spring knee-compression & cloak billow on Jump, Vault-Kick or Ledge Drop touchdown!
	jump_timer = 0.0
	if _full_action_clip == "Jump_Start_Human" or _full_action_clip == "Jump_Air_Human":
		_full_action_clip = ""
		_full_action_elapsed = 0.0
		_full_action_duration = 0.0
		_last_glb_anim = ""
	var s: float = clampf(strength, 0.25, 1.50)
	_land_vel = clampf(_land_vel + s * 16.5, -6.0, 26.0)
	_exertion = clampf(_exertion + s * 0.28, 0.0, 1.0)
	_cloak_vel += s * 1.45
	_urgent_render = true

func get_live_bank_rad() -> float:
	return deg_to_rad(_bank_roll)

func get_live_lean_rad() -> float:
	return deg_to_rad(_lean_pitch)

func consume_urgent_render() -> bool:
	if _urgent_render:
		_urgent_render = false
		return true
	return false

func set_rig_sleeping(sleep: bool) -> void:
	if _rig_sleeping == sleep:
		return
	_rig_sleeping = sleep
	set_process(not sleep)
	if glb_anim_player != null:
		glb_anim_player.active = not sleep
	if not sleep:
		_urgent_render = true

func set_braced(val: bool) -> void:
	is_braced = val

func sync_ambient_light(warmth: float, flicker_v: float, bounce_col: Color = Color(0, 0, 0, 0), bounce_strength: float = 0.0) -> void:
	var w: float = clampf(warmth, 0.0, 1.0)
	var b: float = clampf(bounce_strength, 0.0, 1.0)
	if key_light_3d != null:
		var base_c: Color = Color("#93c5fd").lerp(Color("#ffc470"), w)
		key_light_3d.light_color = base_c.lerp(bounce_col, b * 0.72) if b > 0.01 else base_c
		key_light_3d.light_energy = lerpf(1.05, 1.82, w) + b * 0.55 + flicker_v * 0.14
	if rim_light_3d != null:
		var rim_base: Color = Color("#bae6fd") if archetype == "HERO" else Color("#94a3b8")
		rim_light_3d.light_color = rim_base.lerp(bounce_col.lightened(0.2), b * 0.85) if b > 0.01 else rim_base
		rim_light_3d.light_energy = lerpf(1.55, 1.18, w) + b * 0.95
	if is_instance_valid(lantern_omni) and lantern_lit_state and not suppress_local_lantern_light:
		lantern_omni.light_energy = 1.35 + flicker_v * 0.28

func _configure_glb_loops() -> void:
	if glb_anim_player == null:
		return
	_anim_entries.clear()
	_anim_cache.clear()
	for anim_name in glb_anim_player.get_animation_list():
		var nm_s: String = str(anim_name)
		var low: String = nm_s.to_lower()
		_anim_entries.append({"name": nm_s, "low": low})
		if low.contains("idle") or low.contains("walk") or low.contains("run") or low.contains("block"):
			var a: Animation = glb_anim_player.get_animation(anim_name)
			if a != null:
				a.loop_mode = Animation.LOOP_LINEAR

func _play_glb_anim_if_exists(candidates: Array, speed_s: float = 1.0, blend_t: float = 0.14, start_phase_01: float = 0.0) -> void:
	if glb_anim_player == null:
		return
	if _anim_entries.is_empty():
		_configure_glb_loops()
	var cache_key: String = str(candidates[0]) if not candidates.is_empty() else ""
	var matched: String = ""
	if _anim_cache.has(cache_key):
		matched = str(_anim_cache[cache_key])
	else:
		for c in candidates:
			var cl: String = str(c).to_lower()
			# Pass 1: Exact clip name match so "idle" picks "Idle", never "2H_Melee_Idle"!
			for entry in _anim_entries:
				if (entry["low"] as String) == cl:
					matched = str(entry["name"])
					break
			if matched != "":
				break
			# Pass 2: Substring fallback for prefixed variants
			for entry in _anim_entries:
				if (entry["low"] as String).contains(cl):
					matched = str(entry["name"])
					break
			if matched != "":
				break
		_anim_cache[cache_key] = matched
	if matched != "":
		if _last_glb_anim != matched:
			_last_glb_anim = matched
			glb_anim_player.speed_scale = speed_s
			glb_anim_player.play(matched, blend_t)
			if start_phase_01 > 0.01:
				var a_res: Animation = glb_anim_player.get_animation(matched)
				if a_res != null and a_res.length > 0.05:
					glb_anim_player.seek(a_res.length * clampf(start_phase_01, 0.0, 0.95), false)
			glb_anim_player.advance(0.0)
		else:
			# Continuously track live ground-speed cadence without restarting clip!
			glb_anim_player.speed_scale = lerpf(glb_anim_player.speed_scale, speed_s, 0.28)

static func _spring_step(val: float, vel: float, target: float, freq_hz: float, zeta: float, dt: float) -> Vector2:
	# Unconditionally stable semi-implicit 2nd-order damped harmonic oscillator (sub-stepped at <= 1/60s)!
	var rem: float = clampf(dt, 0.0, 0.08)
	var omega: float = TAU * maxf(0.25, freq_hz)
	var x: float = val
	var v: float = vel
	while rem > 0.0001:
		var h: float = minf(rem, 0.0167)
		var acc: float = omega * omega * (target - x) - 2.0 * zeta * omega * v
		v += acc * h
		x += v * h
		rem -= h
	return Vector2(x, v)

static func _sample_breath_curve(phase01: float) -> float:
	# C1/C2-smooth biological asymmetric breath cycle: smooth 42% inhale -> soft crest -> long 58% relaxed exhale sigh
	# (Zero derivative kink at the crest — eliminates mechanical 201 deg/s^2 chest/spine jerks!)
	var t: float = fposmod(phase01, 1.0)
	if t < 0.42:
		var u: float = t / 0.42
		var s: float = u * u * u * (u * (u * 6.0 - 15.0) + 10.0) # C2 quintic smoothstep 0 -> 1
		return s
	else:
		var u2: float = (t - 0.42) / 0.58
		var s2: float = u2 * u2 * u2 * (u2 * (u2 * 6.0 - 15.0) + 10.0) # C2 quintic 0 -> 1
		var rem: float = 1.0 - s2
		return rem * (0.78 + 0.22 * rem) # Gentle organic exhale sigh curve with zero slope at both ends!

func _undo_living_motion() -> void:
	if not (is_instance_valid(glb_skeleton) and glb_skeleton is Skeleton3D):
		return
	if not _prev_living_rot.is_empty():
		for b_idx_v in _prev_living_rot.keys():
			var b_idx: int = int(b_idx_v)
			var prev_q: Quaternion = _prev_living_rot[b_idx_v] as Quaternion
			var cur_q: Quaternion = glb_skeleton.get_bone_pose_rotation(b_idx)
			glb_skeleton.set_bone_pose_rotation(b_idx, (cur_q * prev_q.inverse()).normalized())
		_prev_living_rot.clear()
	if not _prev_living_pos.is_empty():
		for b_idx_v in _prev_living_pos.keys():
			var b_idx: int = int(b_idx_v)
			var prev_p: Vector3 = _prev_living_pos[b_idx_v] as Vector3
			glb_skeleton.set_bone_pose_position(b_idx, glb_skeleton.get_bone_pose_position(b_idx) - prev_p)
		_prev_living_pos.clear()

func set_crown_visible(vis: bool) -> void:
	_crown_visible_pref = vis
	if not (is_instance_valid(_overseer_crown_node) and _overseer_crown_node is Node3D):
		_overseer_crown_node = _find_overseer_crown_in_rig()
	if is_instance_valid(_overseer_crown_node) and _overseer_crown_node is Node3D:
		_overseer_crown_node.visible = vis
		_urgent_render = true

func _find_overseer_crown_in_rig() -> Node3D:
	if not (is_instance_valid(rig_root) and rig_root is Node):
		return null
	var stk: Array[Node] = [rig_root]
	while not stk.is_empty():
		var cur: Node = stk.pop_back()
		if cur is Node3D:
			var low: String = str(cur.name).to_lower()
			if low == "overseercrown" or low.contains("overseer_crown"):
				return cur as Node3D
		for ch in cur.get_children():
			stk.append(ch)
	return null

func is_tempered_weapon_active() -> bool:
	return _tempered_weapon_active

func get_tempered_head_world_pos() -> Vector3:
	if is_instance_valid(_tempered_primary_mi) and _tempered_primary_mi is MeshInstance3D:
		var pmi := _tempered_primary_mi as MeshInstance3D
		return _node3d_to_world_xf(pmi) * _tempered_primary_head_local
	var picked: Dictionary = _find_primary_weapon_head()
	if not picked.is_empty():
		var fmi_v: Variant = picked.get("mi")
		if is_instance_valid(fmi_v) and fmi_v is MeshInstance3D:
			var h_loc: Vector3 = picked.get("head_local", Vector3.ZERO) as Vector3
			return _node3d_to_world_xf(fmi_v as MeshInstance3D) * h_loc
	if is_instance_valid(rig_root) and rig_root is Node3D:
		return _node3d_to_world_xf(rig_root as Node3D) * Vector3(0.0, 1.2, 0.0)
	if _has_world_pos_3d:
		return _world_pos_3d + Vector3(0.0, 1.2, 0.0)
	return Vector3.ZERO

static func _node3d_to_world_xf(node: Node3D) -> Transform3D:
	if node == null or not is_instance_valid(node):
		return Transform3D.IDENTITY
	if node.is_inside_tree():
		return node.global_transform
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur is Node3D:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

static func _compute_tempered_axis_bounds(mi: MeshInstance3D, ref_root: Node3D) -> Dictionary:
	var aabb: AABB = mi.mesh.get_aabb() if (mi != null and mi.mesh != null) else AABB(Vector3.ZERO, Vector3.ONE)
	var sz: Vector3 = aabb.size
	var axis: Vector3 = Vector3.UP
	var lo: float = aabb.position.y
	var hi: float = aabb.end.y
	var best_len: float = sz.y
	if sz.x > best_len:
		axis = Vector3.RIGHT
		lo = aabb.position.x
		hi = aabb.end.x
		best_len = sz.x
	if sz.z > best_len:
		axis = Vector3.BACK
		lo = aabb.position.z
		hi = aabb.end.z
		best_len = sz.z
	var rel_xf: Transform3D = Transform3D.IDENTITY
	var reached_root: bool = false
	if mi != null and ref_root != null:
		var cur: Node = mi
		while cur != null and cur != ref_root and cur is Node3D:
			rel_xf = (cur as Node3D).transform * rel_xf
			cur = cur.get_parent()
		reached_root = (cur == ref_root)
	var grip_local: Vector3 = Vector3.ZERO
	if reached_root and absf(rel_xf.basis.determinant()) > 1e-8:
		grip_local = rel_xf.affine_inverse() * Vector3.ZERO
	var grip_proj: float = grip_local.dot(axis)
	if absf(lo - grip_proj) > absf(hi - grip_proj):
		axis = -axis
		var prev_lo: float = lo
		lo = -hi
		hi = -prev_lo
	var extent: float = maxf(hi - lo, 0.001)
	var t_min: float = lo + extent * 0.56
	var t_max: float = hi
	var ctr: Vector3 = aabb.get_center()
	var head_proj: float = lo + extent * 0.82
	var head_local: Vector3 = ctr + axis * (head_proj - ctr.dot(axis))
	var head_dist_sq: float = (rel_xf * head_local).length_squared()
	return {
		"axis": axis,
		"min": t_min,
		"max": t_max,
		"lo": lo,
		"hi": hi,
		"extent": extent,
		"head_local": head_local,
		"head_dist_sq": head_dist_sq,
	}

func _find_primary_weapon_head() -> Dictionary:
	var roots: Array[Node3D] = []
	if is_instance_valid(_wpn_r_node) and _wpn_r_node is Node3D:
		roots.append(_wpn_r_node as Node3D)
	if is_instance_valid(_wpn_l_node) and _wpn_l_node is Node3D:
		roots.append(_wpn_l_node as Node3D)
	if is_instance_valid(_fallback_weapon_mi) and _fallback_weapon_mi is Node3D:
		roots.append(_fallback_weapon_mi as Node3D)
	for root_n in roots:
		var best_mi: MeshInstance3D = null
		var best_head: Vector3 = Vector3.ZERO
		var best_d2: float = -1.0
		var stk: Array[Node] = [root_n]
		while not stk.is_empty():
			var cur: Node = stk.pop_back()
			if cur is MeshInstance3D:
				var mi := cur as MeshInstance3D
				if mi.mesh != null:
					var b: Dictionary = _compute_tempered_axis_bounds(mi, root_n)
					var d2: float = float(b.get("head_dist_sq", 0.0))
					if best_mi == null or d2 > best_d2:
						best_mi = mi
						best_head = b.get("head_local", Vector3.ZERO) as Vector3
						best_d2 = d2
			for ch in cur.get_children():
				stk.append(ch)
		if best_mi != null:
			return { "mi": best_mi, "head_local": best_head }
	return {}

static func _is_nonmetal_weapon_mat_name(mat: Material) -> bool:
	if mat == null:
		return false
	var low: String = mat.resource_name.to_lower()
	if low.is_empty():
		return false
	return low.contains("oak") or low.contains("wood") or low.contains("ebony") or low.contains("leather") or low.contains("handle") or low.contains("grip") or low.contains("cork")

func set_tempered_weapon(active: bool) -> void:
	if active == _tempered_weapon_active:
		if active and _tempered_saved_mats.is_empty():
			_apply_tempered_weapon_mats()
		return
	_tempered_weapon_active = active
	if active:
		_apply_tempered_weapon_mats()
	else:
		_restore_tempered_weapon_mats()
	_urgent_render = true

func _make_tempered_mat_from(src: Material, bounds: Dictionary = {}, keep_dark_grip: bool = false) -> Material:
	if src is ShaderMaterial:
		var dup_sm := (src as ShaderMaterial).duplicate() as ShaderMaterial
		if dup_sm != null:
			var axis: Vector3 = bounds.get("axis", Vector3.UP) as Vector3
			if axis.length_squared() < 1e-8:
				axis = Vector3.UP
			else:
				axis = axis.normalized()
			var t_min: float = float(bounds.get("min", 0.0))
			var t_max: float = float(bounds.get("max", 1.0))
			if t_max <= t_min:
				t_max = t_min + 0.001
			dup_sm.set_shader_parameter("tempered_amount", 1.0)
			dup_sm.set_shader_parameter("tempered_axis", axis)
			dup_sm.set_shader_parameter("tempered_min", t_min)
			dup_sm.set_shader_parameter("tempered_max", t_max)
			return dup_sm
	if src is StandardMaterial3D:
		var dup_st := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
		if dup_st != null:
			if keep_dark_grip:
				dup_st.albedo_color = dup_st.albedo_color.darkened(0.45)
				dup_st.roughness = maxf(dup_st.roughness, 0.88)
				dup_st.emission_enabled = false
				dup_st.emission_energy_multiplier = 0.0
			else:
				dup_st.albedo_color = dup_st.albedo_color.lerp(Color(0.24, 0.08, 0.04), 0.56)
				dup_st.metallic = maxf(dup_st.metallic, 0.68)
				dup_st.roughness = clampf(dup_st.roughness, 0.28, 0.54)
				dup_st.emission_enabled = true
				dup_st.emission = Color(1.08, 0.28, 0.03)
				dup_st.emission_energy_multiplier = 1.75
				dup_st.rim_enabled = true
				dup_st.rim = 0.55
				dup_st.rim_tint = 0.18
			return dup_st
	var fb := StandardMaterial3D.new()
	fb.albedo_color = Color(0.22, 0.07, 0.035)
	fb.metallic = 0.72
	fb.roughness = 0.36
	fb.emission_enabled = true
	fb.emission = Color(1.08, 0.28, 0.03)
	fb.emission_energy_multiplier = 1.75
	return fb

func _apply_tempered_weapon_mats() -> void:
	_restore_tempered_weapon_mats()
	var roots: Array[Node3D] = []
	if is_instance_valid(_wpn_r_node) and _wpn_r_node is Node3D:
		roots.append(_wpn_r_node as Node3D)
	if is_instance_valid(_wpn_l_node) and _wpn_l_node is Node3D:
		roots.append(_wpn_l_node as Node3D)
	if is_instance_valid(_fallback_weapon_mi) and _fallback_weapon_mi is Node3D:
		roots.append(_fallback_weapon_mi as Node3D)
	if roots.is_empty():
		return
	var primary_prio: int = 999
	var primary_d2: float = -1.0
	for r_idx in range(roots.size()):
		var root_n: Node3D = roots[r_idx]
		var stk: Array[Node] = [root_n]
		while not stk.is_empty():
			var cur: Node = stk.pop_back()
			if cur is MeshInstance3D:
				var mi := cur as MeshInstance3D
				var orig_ovr: Material = mi.material_override
				var orig_surfs: Array = []
				var sc: int = mi.mesh.get_surface_count() if mi.mesh != null else 0
				for si in range(sc):
					orig_surfs.append(mi.get_surface_override_material(si))
				_tempered_saved_mats.append({
					"mi": mi,
					"orig_override": orig_ovr,
					"orig_surfaces": orig_surfs,
				})
				var bounds: Dictionary = _compute_tempered_axis_bounds(mi, root_n) if mi.mesh != null else {}
				if mi.mesh != null:
					var d2: float = float(bounds.get("head_dist_sq", 0.0))
					if _tempered_primary_mi == null or r_idx < primary_prio or (r_idx == primary_prio and d2 > primary_d2):
						_tempered_primary_mi = mi
						_tempered_primary_head_local = bounds.get("head_local", Vector3.ZERO) as Vector3
						primary_prio = r_idx
						primary_d2 = d2
				if orig_ovr != null:
					var tm_o: Material = _make_tempered_mat_from(orig_ovr, bounds)
					mi.material_override = tm_o
					_tempered_live_mats.append(tm_o)
				elif sc > 0:
					var has_metal_surf: bool = false
					if sc >= 2:
						for si_chk in range(sc):
							if not _is_nonmetal_weapon_mat_name(mi.get_active_material(si_chk)):
								has_metal_surf = true
								break
					for si in range(sc):
						var act_m: Material = mi.get_active_material(si)
						var dark_grip: bool = has_metal_surf and _is_nonmetal_weapon_mat_name(act_m)
						var tm_s: Material = _make_tempered_mat_from(act_m, bounds, dark_grip)
						mi.set_surface_override_material(si, tm_s)
						_tempered_live_mats.append(tm_s)
			for ch in cur.get_children():
				stk.append(ch)
	_update_tempered_weapon_pulse()

func _restore_tempered_weapon_mats() -> void:
	for raw_entry in _tempered_saved_mats:
		if not (raw_entry is Dictionary):
			continue
		var entry := raw_entry as Dictionary
		var mi_v: Variant = entry.get("mi")
		if not (is_instance_valid(mi_v) and mi_v is MeshInstance3D):
			continue
		var mi := mi_v as MeshInstance3D
		var orig_ovr_v: Variant = entry.get("orig_override")
		mi.material_override = (orig_ovr_v as Material) if (orig_ovr_v is Material) else null
		if mi.mesh != null:
			var surfs_v: Variant = entry.get("orig_surfaces")
			if surfs_v is Array:
				var surfs := surfs_v as Array
				var sc: int = mini(surfs.size(), mi.mesh.get_surface_count())
				for si in range(sc):
					var sm_v: Variant = surfs[si]
					mi.set_surface_override_material(si, (sm_v as Material) if (sm_v is Material) else null)
	_tempered_saved_mats.clear()
	for raw_lm in _tempered_live_mats:
		if is_instance_valid(raw_lm) and raw_lm is ShaderMaterial:
			(raw_lm as ShaderMaterial).set_shader_parameter("gi_tex", null)
	_tempered_live_mats.clear()
	_tempered_primary_mi = null
	_tempered_primary_head_local = Vector3.ZERO

func _update_tempered_weapon_pulse() -> void:
	if not _tempered_weapon_active or _tempered_live_mats.is_empty():
		return
	var p: float = 0.5 + 0.5 * cos(anim_time * 5.6)
	var amt: float = lerpf(0.86, 1.0, p)
	var col_hot: Color = Color(0.78, 0.14, 0.015).lerp(Color(1.22, 0.38, 0.045), p)
	var e_std: float = lerpf(1.40, 1.88, p)
	for raw_m in _tempered_live_mats:
		if is_instance_valid(raw_m) and raw_m is ShaderMaterial:
			(raw_m as ShaderMaterial).set_shader_parameter("tempered_amount", amt)
		elif is_instance_valid(raw_m) and raw_m is StandardMaterial3D:
			var st := raw_m as StandardMaterial3D
			if st.emission_enabled:
				st.emission = col_hot
				st.emission_energy_multiplier = e_std

func set_boss_phase2_glow(active: bool) -> void:
	if active == _boss_phase2_glow_active:
		if active and _boss_p2_saved_sm.is_empty() and _boss_p2_saved_std.is_empty():
			_apply_boss_phase2_glow()
		return
	_boss_phase2_glow_active = active
	if active:
		_apply_boss_phase2_glow()
	else:
		_restore_boss_phase2_glow()
	_urgent_render = true

func is_boss_phase2_glow_active() -> bool:
	return _boss_phase2_glow_active

static func _is_weapon_name(nm: String) -> bool:
	var low: String = nm.to_lower()
	if low.is_empty():
		return false
	for tok: String in ["hammer", "maul", "weapon", "axe", "mace", "sword", "staff", "spear", "shield", "dagger", "crossbow", "bow", "estoc", "blade", "halberd"]:
		if low.contains(tok):
			return true
	return false

func _is_boss_p2_weapon_node(node: Node) -> bool:
	var cur: Node = node
	while cur != null and cur != rig_root and cur != self:
		if cur == _wpn_r_node or cur == _wpn_l_node or cur == _fallback_weapon_mi:
			return true
		if cur is BoneAttachment3D:
			var bn: String = (cur as BoneAttachment3D).bone_name.to_lower()
			if bn.contains("hand") or bn.contains("wrist") or bn.contains("weapon"):
				return true
		if _is_weapon_name(str(cur.name)):
			return true
		cur = cur.get_parent()
	return false

func _is_boss_p2_crown_node(node: Node) -> bool:
	var cur: Node = node
	while cur != null and cur != rig_root and cur != self:
		if cur == _overseer_crown_node or str(cur.name).to_lower().contains("crown"):
			return true
		cur = cur.get_parent()
	return false

func _apply_boss_phase2_glow() -> void:
	_restore_boss_phase2_glow()
	var sm_aabb_y: Dictionary = {} # ShaderMaterial -> Vector2(min_y, max_y)
	if is_instance_valid(rig_root) and rig_root is Node:
		var stk_scan: Array[Node] = [rig_root]
		while not stk_scan.is_empty():
			var cur_s: Node = stk_scan.pop_back()
			if cur_s is MeshInstance3D:
				var mi_s := cur_s as MeshInstance3D
				var is_wpn_s: bool = _is_boss_p2_weapon_node(mi_s)
				var aabb_y := Vector2(0.0, 2.0)
				if mi_s.mesh != null:
					var ab: AABB = mi_s.mesh.get_aabb()
					aabb_y = Vector2(ab.position.y, ab.position.y + maxf(ab.size.y, 0.25))
				var mats_s: Array[Material] = []
				if mi_s.material_override != null:
					mats_s.append(mi_s.material_override)
				elif mi_s.mesh != null:
					for si_s in range(mi_s.mesh.get_surface_count()):
						var am_s: Material = mi_s.get_active_material(si_s)
						if am_s != null:
							mats_s.append(am_s)
				for mt_s in mats_s:
					if is_wpn_s or _is_weapon_name(mt_s.resource_name):
						_boss_p2_weapon_mats[mt_s] = true
					elif mt_s is ShaderMaterial and mi_s.mesh != null:
						if sm_aabb_y.has(mt_s):
							var prev_ab: Vector2 = sm_aabb_y[mt_s] as Vector2
							sm_aabb_y[mt_s] = Vector2(minf(prev_ab.x, aabb_y.x), maxf(prev_ab.y, aabb_y.y))
						else:
							sm_aabb_y[mt_s] = aabb_y
			for ch_s in cur_s.get_children():
				stk_scan.append(ch_s)

	var seen_sm: Dictionary = {}
	for sm in _hero_shader_mats:
		if not is_instance_valid(sm) or seen_sm.has(sm) or _boss_p2_weapon_mats.has(sm):
			continue
		if sm.shader == null or not sm.shader.resource_path.contains("diorama_3d_character"):
			continue
		seen_sm[sm] = true
		var saved_params: Dictionary = {}
		for pk: StringName in _BOSS_P2_PARAM_KEYS:
			saved_params[pk] = sm.get_shader_parameter(pk)
		var mc_v: Variant = saved_params.get(&"mat_class")
		var mc: int = int(mc_v) if (mc_v is int or mc_v is float) else 7
		var he_v: Variant = sm.get_shader_parameter(&"has_emit_tex")
		var has_emit: bool = (he_v is bool) and (he_v as bool)
		var hm_v: Variant = sm.get_shader_parameter(&"has_metal_tex")
		var has_metal: bool = (hm_v is bool) and (hm_v as bool)
		# Configure vertical molten-seam axis bounds from mesh AABB (head_u stays in crimson-tangerine band, avoiding whitehot clipping on gauntlets/helmet)
		if has_metal or mc == 4:
			var ab_y: Vector2 = (sm_aabb_y.get(sm, Vector2(0.0, 2.06)) as Vector2) if sm_aabb_y.has(sm) else Vector2(0.0, 2.06)
			var ab_h: float = maxf(ab_y.y - ab_y.x, 0.5)
			sm.set_shader_parameter(&"tempered_axis", Vector3.UP)
			sm.set_shader_parameter(&"tempered_min", ab_y.x + ab_h * 0.10)
			sm.set_shader_parameter(&"tempered_max", ab_y.x + ab_h * 1.48)
		_boss_p2_saved_sm.append({
			"sm": sm,
			"has_emit_tex": has_emit,
			"has_metal_tex": has_metal,
			"mat_class": mc,
			"params": saved_params,
		})
	# Fallback / crown / emissive accent pass for non-shader StandardMaterial3D gear (weapons excluded; 0 lights, 0 leaked RIDs)
	var use_std_fallback: bool = _boss_p2_saved_sm.is_empty()
	if is_instance_valid(rig_root) and rig_root is Node:
		var stk: Array[Node] = [rig_root]
		while not stk.is_empty():
			var cur: Node = stk.pop_back()
			if cur is MeshInstance3D:
				var mi := cur as MeshInstance3D
				var mlow: String = mi.name.to_lower()
				if not mlow.contains("shadow") and not mlow.contains("cloak") and not mlow.contains("cape") and not _is_boss_p2_weapon_node(mi):
					var is_crown: bool = _is_boss_p2_crown_node(mi)
					var orig_ovr: Material = mi.material_override
					var sc: int = mi.mesh.get_surface_count() if mi.mesh != null else 0
					var touched: bool = false
					var orig_surfs: Array = []
					if orig_ovr is StandardMaterial3D and not _boss_p2_weapon_mats.has(orig_ovr):
						var s_o := orig_ovr as StandardMaterial3D
						if not _is_weapon_name(s_o.resource_name) and (use_std_fallback or s_o.emission_enabled or is_crown):
							var dup_o := s_o.duplicate() as StandardMaterial3D
							if dup_o != null:
								var tier_o: int = 2 if s_o.emission_enabled else (1 if is_crown else 0)
								dup_o.emission_enabled = true
								mi.material_override = dup_o
								_boss_p2_live_std.append({"mat": dup_o, "tier": tier_o})
								touched = true
					elif orig_ovr == null and sc > 0:
						for si in range(sc):
							orig_surfs.append(mi.get_surface_override_material(si))
						for si in range(sc):
							var act_m: Material = mi.get_active_material(si)
							if act_m is StandardMaterial3D and not _boss_p2_weapon_mats.has(act_m):
								var s_m := act_m as StandardMaterial3D
								if not _is_weapon_name(s_m.resource_name) and (use_std_fallback or s_m.emission_enabled or is_crown):
									var dup_s := s_m.duplicate() as StandardMaterial3D
									if dup_s != null:
										var tier_s: int = 2 if s_m.emission_enabled else (1 if is_crown else 0)
										dup_s.emission_enabled = true
										mi.set_surface_override_material(si, dup_s)
										_boss_p2_live_std.append({"mat": dup_s, "tier": tier_s})
										touched = true
					if touched:
						_boss_p2_saved_std.append({
							"mi": mi,
							"orig_override": orig_ovr,
							"orig_surfaces": orig_surfs,
						})
			for ch in cur.get_children():
				stk.append(ch)
	_update_boss_phase2_glow_pulse()

func _restore_boss_phase2_glow() -> void:
	for raw_e in _boss_p2_saved_sm:
		if not (raw_e is Dictionary):
			continue
		var entry := raw_e as Dictionary
		var sm_v: Variant = entry.get("sm")
		if not (is_instance_valid(sm_v) and sm_v is ShaderMaterial):
			continue
		var sm := sm_v as ShaderMaterial
		var params_v: Variant = entry.get("params")
		if params_v is Dictionary:
			var params := params_v as Dictionary
			for pk: StringName in _BOSS_P2_PARAM_KEYS:
				if params.has(pk):
					sm.set_shader_parameter(pk, params[pk])
	_boss_p2_saved_sm.clear()
	_boss_p2_weapon_mats.clear()
	for raw_s in _boss_p2_saved_std:
		if not (raw_s is Dictionary):
			continue
		var s_ent := raw_s as Dictionary
		var mi_v: Variant = s_ent.get("mi")
		if not (is_instance_valid(mi_v) and mi_v is MeshInstance3D):
			continue
		var mi := mi_v as MeshInstance3D
		var orig_ovr_v: Variant = s_ent.get("orig_override")
		mi.material_override = (orig_ovr_v as Material) if (orig_ovr_v is Material) else null
		if mi.mesh != null:
			var surfs_v: Variant = s_ent.get("orig_surfaces")
			if surfs_v is Array:
				var surfs := surfs_v as Array
				var sc: int = mini(surfs.size(), mi.mesh.get_surface_count())
				for si in range(sc):
					var sv: Variant = surfs[si]
					mi.set_surface_override_material(si, (sv as Material) if (sv is Material) else null)
	_boss_p2_saved_std.clear()
	_boss_p2_live_std.clear()

func _update_boss_phase2_glow_pulse() -> void:
	if not _boss_phase2_glow_active:
		return
	var p: float = 0.5 + 0.5 * sin(anim_time * 5.2)
	var rim_vec := Vector3(lerpf(1.05, 1.35, p), lerpf(0.24, 0.36, p), lerpf(0.018, 0.035, p))
	var acc_vec := Vector3(lerpf(1.00, 1.30, p), lerpf(0.20, 0.32, p), lerpf(0.015, 0.030, p))
	var emit_vec := Vector3(1.0, lerpf(0.28, 0.38, p), lerpf(0.025, 0.055, p))
	var fg_val: float = lerpf(0.90, 1.0, p)
	var rim_b: float = lerpf(1.65, 2.35, p)
	var temp_amt: float = lerpf(0.60, 0.76, p)
	for raw_e in _boss_p2_saved_sm:
		if not (raw_e is Dictionary):
			continue
		var entry := raw_e as Dictionary
		var sm_v: Variant = entry.get("sm")
		if not (is_instance_valid(sm_v) and sm_v is ShaderMaterial):
			continue
		var sm := sm_v as ShaderMaterial
		var has_emit: bool = bool(entry.get("has_emit_tex", false))
		var has_metal: bool = bool(entry.get("has_metal_tex", false))
		var mc: int = int(entry.get("mat_class", 7))
		sm.set_shader_parameter(&"fire_glow", fg_val)
		sm.set_shader_parameter(&"is_hero_doll", true)
		sm.set_shader_parameter(&"rim_boost", rim_b)
		sm.set_shader_parameter(&"hero_rim_col", rim_vec)
		sm.set_shader_parameter(&"hero_accent_col", acc_vec)
		sm.set_shader_parameter(&"hero_accent_amt", 1.0)
		if has_metal or mc == 4:
			sm.set_shader_parameter(&"tempered_amount", temp_amt)
		if has_emit:
			sm.set_shader_parameter(&"emission_color", emit_vec)
			sm.set_shader_parameter(&"emission_energy", lerpf(4.2, 5.6, p))
		elif (mc == 7 or mc == 6) and not has_metal:
			sm.set_shader_parameter(&"emission_color", Vector3(0.88, 0.20, 0.015))
			sm.set_shader_parameter(&"emission_energy", lerpf(0.14, 0.24, p))
	var gem_col: Color = Color(1.0, 0.24, 0.02).lerp(Color(1.0, 0.42, 0.06), p)
	var metal_col: Color = Color(0.92, 0.20, 0.015).lerp(Color(1.0, 0.30, 0.03), p)
	for raw_ls in _boss_p2_live_std:
		if not (raw_ls is Dictionary):
			continue
		var ls := raw_ls as Dictionary
		var st_v: Variant = ls.get("mat")
		if is_instance_valid(st_v) and st_v is StandardMaterial3D:
			var st := st_v as StandardMaterial3D
			var tier: int = int(ls.get("tier", 0))
			if tier == 2:
				st.emission = gem_col
				st.emission_energy_multiplier = lerpf(1.65, 2.35, p)
			elif tier == 1:
				st.emission = metal_col
				st.emission_energy_multiplier = lerpf(0.16, 0.28, p)
			else:
				st.emission = metal_col
				st.emission_energy_multiplier = lerpf(0.24, 0.40, p)

func set_ledge_teeter(enabled: bool) -> void:
	_ledge_teeter_active = enabled
	if enabled:
		_urgent_render = true
	elif _rig_sleeping:
		_ledge_teeter_blend = 0.0

func _add_skel_bone_rot(bone_idx: int, euler_skel_rad: Vector3) -> void:
	if not (is_instance_valid(glb_skeleton) and glb_skeleton is Skeleton3D):
		return
	if bone_idx < 0 or bone_idx >= glb_skeleton.get_bone_count() or euler_skel_rad.length_squared() < 1e-8:
		return
	var p_idx: int = glb_skeleton.get_bone_parent(bone_idx)
	var p_gq: Quaternion = glb_skeleton.get_bone_global_pose(p_idx).basis.get_rotation_quaternion() if p_idx >= 0 else Quaternion.IDENTITY
	var cur_q: Quaternion = glb_skeleton.get_bone_pose_rotation(bone_idx)
	var cur_gq: Quaternion = glb_skeleton.get_bone_global_pose(bone_idx).basis.get_rotation_quaternion()
	var new_gq: Quaternion = (Quaternion.from_euler(euler_skel_rad) * cur_gq).normalized()
	var new_q: Quaternion = (p_gq.inverse() * new_gq).normalized()
	var add_q: Quaternion = (cur_q.inverse() * new_q).normalized()
	glb_skeleton.set_bone_pose_rotation(bone_idx, new_q)
	if _prev_living_rot.has(bone_idx):
		_prev_living_rot[bone_idx] = ((_prev_living_rot[bone_idx] as Quaternion) * add_q).normalized()
	else:
		_prev_living_rot[bone_idx] = add_q

func _apply_ledge_teeter() -> void:
	var w: float = _ledge_teeter_blend * _ledge_teeter_blend * (3.0 - 2.0 * _ledge_teeter_blend)
	if w <= 0.002:
		return
	var ph: float = _ledge_teeter_phase
	var s1: float = sin(ph)
	var c1: float = cos(ph)
	var s2: float = sin(ph * 0.58 + 0.7)
	# Frantic torso balance wobble & head pitch-down glance toward the drop
	_add_skel_bone_rot(glb_spine_bone, Vector3((-0.10 + 0.16 * s2) * w, 0.12 * s1 * w, 0.20 * s1 * w))
	_add_skel_bone_rot(glb_chest_bone, Vector3((-0.14 + 0.22 * c1) * w, -0.16 * s1 * w, 0.26 * c1 * w))
	_add_skel_bone_rot(glb_head_bone, Vector3((0.28 - 0.12 * s2) * w, 0.14 * c1 * w, -0.18 * s1 * w))
	# Counter-rotating frantic arm windmills in skeleton space (safe across KayKit/Mixamo/AAA rigs)
	_add_skel_bone_rot(glb_arm_l_bone, Vector3(0.95 * s1 * w, 0.45 * c1 * w, (-1.05 - 0.35 * c1) * w))
	_add_skel_bone_rot(glb_arm_r_bone, Vector3(-0.95 * s1 * w, -0.45 * c1 * w, (1.05 + 0.35 * c1) * w))
	_add_skel_bone_rot(glb_forearm_l_bone, Vector3(0.45 * c1 * w, 0.0, -0.25 * w))
	_add_skel_bone_rot(glb_forearm_r_bone, Vector3(-0.45 * c1 * w, 0.0, 0.25 * w))

func _add_bone_rot(bone_idx: int, euler_rad: Vector3) -> void:
	if glb_skeleton == null or bone_idx < 0:
		return
	var cur_q: Quaternion = glb_skeleton.get_bone_pose_rotation(bone_idx)
	var add_q: Quaternion = Quaternion.from_euler(euler_rad)
	glb_skeleton.set_bone_pose_rotation(bone_idx, (cur_q * add_q).normalized())
	if _prev_living_rot.has(bone_idx):
		_prev_living_rot[bone_idx] = ((_prev_living_rot[bone_idx] as Quaternion) * add_q).normalized()
	else:
		_prev_living_rot[bone_idx] = add_q

func _add_bone_pos(bone_idx: int, offset: Vector3) -> void:
	if glb_skeleton == null or bone_idx < 0 or offset.length_squared() < 0.0000001:
		return
	glb_skeleton.set_bone_pose_position(bone_idx, glb_skeleton.get_bone_pose_position(bone_idx) + offset)
	if _prev_living_pos.has(bone_idx):
		_prev_living_pos[bone_idx] = (_prev_living_pos[bone_idx] as Vector3) + offset
	else:
		_prev_living_pos[bone_idx] = offset

func _apply_living_motion(delta: float, move_ratio: float, combat_busy: bool) -> void:
	if glb_skeleton == null:
		return
	var using_aaa_clip: bool = _last_glb_anim.begins_with("aaa/") or _last_glb_anim.begins_with("aaa_v2/")
	var upper_active: bool = (_upper_blend_w > 0.05)
	var wounded_w: float = clampf((0.40 - _vitality_ratio) / 0.35, 0.0, 1.0)

	# 1. Dynamic Physiological Exertion, Wounded Fatigue & 4-Stage Phase-Lagged Anatomical Breathing Wave!
	var combat_exert: float = 0.92 if (dash_timer > 0.0 or attack_timer > 0.0 or kick_timer > 0.0 or _full_action_clip != "") else (0.55 if upper_active else 0.0)
	var target_exert: float = clampf(move_ratio * 0.76 + combat_exert + wounded_w * 0.48, 0.0, 1.0)
	var ex_rate: float = 3.4 if target_exert > _exertion else 0.24 # Slow realistic parasympathetic calm-down over ~4.5-6s!
	_exertion = lerpf(_exertion, target_exert, clampf(delta * ex_rate, 0.0, 1.0))

	var base_hz: float = 0.215 # ~12.9 breaths/min calm adult resting rhythm
	var breath_amp: float = 1.0
	var is_heavy: bool = (archetype in ["BOSS", "FOUNDRY_BRUTE", "SHIELD_WARDEN"] or hero_id == "crag_forge")
	var is_fem: bool = (archetype == "HERO" and hero_gender == "FEMALE")
	if is_heavy:
		base_hz = 0.175
		breath_amp = 1.28
	elif hero_id == "rime_court":
		base_hz = 0.200
		breath_amp = 0.96
	elif hero_id == "night_veil":
		base_hz = 0.230
		breath_amp = 0.94
	var freq_hz: float = base_hz + _exertion * 0.235 + wounded_w * 0.075
	_breath_phase = fmod(_breath_phase + delta * freq_hz, 1.0)

	# 4-stage anatomical breathing wave (Diaphragm leads -> Ribcage/Sternum expands -> Clavicles/Arms float -> Neck stabilizes!)
	var b_abdomen: float = _sample_breath_curve(_breath_phase)
	var b_thorax: float = _sample_breath_curve(_breath_phase - 0.045)
	var b_neck: float = _sample_breath_curve(_breath_phase - 0.062)
	var b_clavicle: float = _sample_breath_curve(_breath_phase - 0.085)
	_last_breath_val = b_thorax

	var depth_mult: float = breath_amp * (1.0 + _exertion * 0.72 + wounded_w * 0.35)
	var abd_c: float = (b_abdomen - 0.44) * depth_mult
	var thx_c: float = (b_thorax - 0.44) * depth_mult
	var clv_c: float = (b_clavicle - 0.44) * depth_mult
	var nck_c: float = (b_neck - 0.44) * depth_mult

	var target_idle_w: float = clampf(1.0 - move_ratio * 1.45, 0.0, 1.0) * (0.15 if combat_busy else 1.0)
	_idle_blend = lerpf(_idle_blend, target_idle_w, clampf(delta * 6.8, 0.0, 1.0))
	var idle_weight: float = _idle_blend
	var loco_weight: float = clampf((move_ratio - 0.08) * 1.35, 0.0, 1.0) * (0.0 if combat_busy else 1.0)

	# 2. 2nd-Order Springs: Landing Compression + Impact Weapon Shock Recoil + Directional Hit-React Torso Whiplash!
	var sp_land: Vector2 = _spring_step(_land_drop, _land_vel, 0.0, 3.2, 0.46, delta)
	_land_drop = clampf(sp_land.x, -0.25, 1.35)
	_land_vel = sp_land.y
	var land_pos: float = maxf(0.0, _land_drop)

	var sp_rec: Vector2 = _spring_step(_recoil_val, _recoil_vel, 0.0, 8.5, 0.44, delta)
	_recoil_val = clampf(sp_rec.x, -16.0, 12.0)
	_recoil_vel = sp_rec.y

	var sp_hp: Vector2 = _spring_step(_hit_pitch, _hit_pitch_vel, 0.0, 5.2, 0.48, delta)
	_hit_pitch = clampf(sp_hp.x, -26.0, 26.0)
	_hit_pitch_vel = sp_hp.y
	var sp_hr: Vector2 = _spring_step(_hit_roll, _hit_roll_vel, 0.0, 5.0, 0.46, delta)
	_hit_roll = clampf(sp_hr.x, -24.0, 24.0)
	_hit_roll_vel = sp_hr.y
	var sp_hy: Vector2 = _spring_step(_hit_yaw, _hit_yaw_vel, 0.0, 5.4, 0.50, delta)
	_hit_yaw = clampf(sp_hy.x, -28.0, 28.0)
	_hit_yaw_vel = sp_hy.y

	# 3. 4-Stage Anatomical Breathing Kinematics (refined resting calm -> scales organically with combat exertion!)
	var breath_calm_scale: float = lerpf(0.56, 1.0, clampf(_exertion + wounded_w * 0.65, 0.0, 1.0))
	var spine_flex_rad: float = deg_to_rad(1.15 * abd_c * breath_calm_scale + wounded_w * 4.5 * idle_weight)
	var chest_lift_rad: float = deg_to_rad(-2.65 * thx_c * breath_calm_scale + _recoil_val * 0.42 + _hit_pitch * 0.65)
	var sh_lift_rad: float = deg_to_rad(2.25 * clv_c * breath_calm_scale)
	var sh_open_rad: float = deg_to_rad(1.05 * clv_c * breath_calm_scale)
	if glb_chest_bone >= 0:
		var base_sc: Vector3 = Vector3.ONE
		if not _has_baked_pbr_rig and archetype == "HERO":
			base_sc = Vector3(1.08, 0.97, 1.08) if hero_gender == "FEMALE" else Vector3(1.12, 1.02, 1.06)
		var rib_exp: float = 1.0 + maxf(0.0, b_thorax - 0.10) * 0.028 * depth_mult * breath_calm_scale
		glb_skeleton.set_bone_pose_scale(glb_chest_bone, Vector3(base_sc.x * (1.0 + (rib_exp - 1.0) * 0.72), base_sc.y * (1.0 + (rib_exp - 1.0) * 0.42), base_sc.z * rib_exp))

	# 4. Organic 8-Second Asymmetric Standing Weight-Transfer + Phase-Locked Biomechanical Gait!
	var t_seed: float = anim_time + _personality_seed
	var weight_shift_slow: float = (sin(t_seed * 0.42) * 0.72 + sin(t_seed * 0.79 + 1.9) * 0.28) * idle_weight
	var idle_sway: float = weight_shift_slow
	_stride_phase = fmod(_stride_phase + delta * (3.8 + move_ratio * 5.6), TAU)

	# Sample exact animation clip phase so feminine pelvic figure-8 locks 100% to planted footfalls!
	var anim_low_c: String = _last_glb_anim.to_lower()
	var is_fwd_walk_clip: bool = anim_low_c.contains("walking_a") or anim_low_c.contains("walking_b") or anim_low_c.contains("walk_human") or anim_low_c.contains("walk_formal") or anim_low_c.contains("walk_crouch")
	var is_fwd_run_clip: bool = anim_low_c.contains("running_a") or anim_low_c.contains("running_b") or anim_low_c.contains("jog_combat") or anim_low_c.contains("sprint_human")
	var is_fwd_loco_clip: bool = is_fwd_walk_clip or is_fwd_run_clip
	var clip_theta: float = _stride_phase
	if is_fwd_loco_clip and glb_anim_player != null and glb_anim_player.has_animation(_last_glb_anim):
		var cur_a: Animation = glb_anim_player.get_animation(_last_glb_anim)
		if cur_a != null and cur_a.length > 0.05:
			clip_theta = fposmod(glb_anim_player.current_animation_position / cur_a.length, 1.0) * TAU
	var target_fem_gait: float = 0.0
	if is_fem and not combat_busy:
		var fem_walk_w: float = clampf((move_ratio - 0.06) * 2.4, 0.0, 1.0)
		if fem_walk_w > 0.02:
			target_fem_gait = fem_walk_w * (1.0 if is_fwd_loco_clip else 0.45)
	_fem_gait_blend = lerpf(_fem_gait_blend, target_fem_gait, clampf(delta * 9.0, 0.0, 1.0))

	var stride_s: float = sin(_stride_phase) * loco_weight
	var stance_sin: float = sin(clip_theta)
	var reach_cos: float = cos(clip_theta)

	# UAL1 adult clips already contain real physical vertical stride arcs — keep additive bounce gentle!
	var bounce_scale: float = 0.35 if using_aaa_clip else 1.0
	var stride_bounce: float = absf(cos(_stride_phase)) * (0.010 if is_fem else (0.017 if is_heavy else 0.022)) * loco_weight * bounce_scale
	var hip_roll_deg: float = 0.0
	var spine_counter_roll_deg: float = 0.0
	var shoulder_roll_deg: float = 0.0
	var gait_hip_yaw_deg: float = 0.0
	var gait_chest_yaw_deg: float = 0.0
	var fem_hip_x_shift: float = 0.0
	var fem_leg_pelvis_comp_deg: float = 0.0

	if is_fem:
		var is_seraphina: bool = (hero_id == "rime_court")
		var sway_amp: float = (5.4 if using_aaa_clip else 6.8) if is_seraphina else (4.8 if using_aaa_clip else 6.0)
		var twist_amp: float = (5.8 if using_aaa_clip else 7.6) if is_seraphina else (5.2 if using_aaa_clip else 6.8)
		var shift_amp: float = 0.026 if is_seraphina else 0.022
		var fem_gait_roll: float = stance_sin * sway_amp * _fem_gait_blend
		var fem_gait_yaw: float = -reach_cos * twist_amp * _fem_gait_blend
		hip_roll_deg = idle_sway * 2.4 + fem_gait_roll
		spine_counter_roll_deg = -hip_roll_deg * 0.94 + _bank_roll * 0.25
		shoulder_roll_deg = -fem_gait_roll * 0.06
		gait_hip_yaw_deg = fem_gait_yaw
		gait_chest_yaw_deg = -fem_gait_yaw * 0.88
		var idle_hip_x: float = ((0.020 if is_seraphina else -0.016) + weight_shift_slow * 0.012) * idle_weight
		fem_hip_x_shift = idle_hip_x + stance_sin * shift_amp * _fem_gait_blend
		fem_leg_pelvis_comp_deg = fem_gait_roll * 0.50
	else:
		var m_gait_scale: float = 0.45 if using_aaa_clip else 1.0
		hip_roll_deg = idle_sway * 1.6 + stride_s * (1.8 if is_heavy else 2.2) * m_gait_scale
		spine_counter_roll_deg = -hip_roll_deg * 0.74 + _bank_roll * 0.35
		shoulder_roll_deg = -stride_s * (1.7 if is_heavy else 1.0) * m_gait_scale
		gait_hip_yaw_deg = stride_s * 5.2 * m_gait_scale
		gait_chest_yaw_deg = -stride_s * (7.6 if is_heavy else 6.8) * m_gait_scale
		fem_hip_x_shift = weight_shift_slow * 0.011 * idle_weight

	# 5. 2nd-Order Spring Forward Momentum Lean — gated behind sustained running so 1-tile creeps stay composed!
	var run_commit: float = clampf((_move_sustained_t - 0.24) / 0.28, 0.0, 1.0)
	if run_commit > _peak_run_commit:
		_peak_run_commit = run_commit
	var accel_val: float = (_loco_speed - _prev_loco_speed) / maxf(delta, 0.008)
	if _peak_run_commit >= 0.45 and _prev_loco_speed > 85.0 and _loco_speed < 30.0:
		_stop_settle = clampf(_stop_settle + 0.85, 0.0, 1.0)
		_lean_vel -= (14.0 if is_fem else 18.0)
		_peak_run_commit = 0.0
	elif _loco_speed < 18.0:
		_peak_run_commit = maxf(0.0, _peak_run_commit - delta * 4.5)
	_stop_settle = maxf(0.0, _stop_settle - delta * 3.8)
	var max_lean: float = 6.8 if hero_id == "night_veil" else (4.4 if hero_id == "rime_court" else (5.6 if is_heavy else 6.5))
	var creep_lean: float = clampf(move_ratio * (1.2 if hero_id == "rime_court" else 1.6), 0.0, 1.8)
	var is_micro_step_ms: bool = _loco_is_creep_tap or (_motion_matcher != null and _motion_matcher.is_micro_stepping)
	var ms_fwd_align: float = clampf(((_loco_vel.x * sin(current_yaw) + _loco_vel.y * cos(current_yaw)) / maxf(_loco_max_spd, 60.0) - 0.30) / 0.50, 0.0, 1.0) if _has_loco_feed else (0.75 if walk_timer > 0.0 else 0.0)
	var ms_lean_deg: float = 0.0
	if _momentum_stride_smooth > 0.001 and _is_sprinting_gait and not is_micro_step_ms and not combat_busy and not upper_active and not showcase_spin:
		var ms_max_deg: float = 3.4 if hero_id == "night_veil" else (2.4 if hero_id == "rime_court" else 3.0)
		ms_lean_deg = _momentum_stride_smooth * ms_fwd_align * ms_max_deg
	var sprint_lean: float = move_ratio * max_lean + clampf(accel_val * 0.007, -3.2, 4.0) + ms_lean_deg
	var target_lean: float = clampf(lerpf(creep_lean, sprint_lean, run_commit) - _stop_settle * 3.0, -4.5, 12.2)
	if combat_busy:
		target_lean *= 0.20
	var sp_lean: Vector2 = _spring_step(_lean_pitch, _lean_vel, target_lean, 4.0, 0.64, delta)
	_lean_pitch = clampf(sp_lean.x, -6.5, 13.5)
	_lean_vel = sp_lean.y

	# 6. Hero-Authored Contrapposto Stance, Subtle Leg Adduction & Anatomical Arms (calibrated cleanly for UAL1 adult clips!)
	var stance_hips_drop: float = 0.0
	var stance_hips_yaw: float = 0.0
	var stance_hips_roll: float = 0.0
	var stance_spine_yaw: float = 0.0
	var stance_spine_pitch: float = 0.0
	var stance_chest_yaw: float = 0.0
	var stance_chest_pitch: float = 0.0
	var stance_head_pitch: float = 0.0
	var stance_knee_l: float = 0.0
	var stance_knee_r: float = 0.0
	var leg_adduct_l_z: float = 0.0
	var leg_adduct_r_z: float = 0.0
	var arm_relax_l_x: float = 0.0
	var arm_relax_r_x: float = 0.0
	var arm_fwd_l_z: float = 0.0
	var arm_fwd_r_z: float = 0.0
	var elbow_bend_l_z: float = 0.0
	var elbow_bend_r_z: float = 0.0

	if archetype == "HERO" and _has_baked_pbr_rig:
		var arm_scale_aaa: float = 0.24 if using_aaa_clip else 1.0
		var leg_scale_aaa: float = 0.45 if using_aaa_clip else 1.0
		var calm_arm_w: float = 0.0 if (combat_busy or upper_active or hero_style == "2H") else ((1.0 if is_fem else clampf(1.0 - move_ratio * 0.42, 0.52, 1.0)) * arm_scale_aaa)
		var sprint_w: float = clampf((move_ratio - 0.45) * 1.4, 0.0, 1.0) * (0.0 if (combat_busy or upper_active or hero_style == "2H") else arm_scale_aaa)
		var fem_arm_flow: float = reach_cos * 3.4 * _fem_gait_blend * arm_scale_aaa
		var ws_knee_delta: float = weight_shift_slow * 3.8 # Relax unloaded knee slightly during standing weight-shift!
		match hero_id:
			"night_veil":
				stance_hips_drop = 0.014 * idle_weight * leg_scale_aaa
				stance_hips_yaw = 9.0 * idle_weight
				stance_hips_roll = -2.8 * idle_weight
				stance_spine_yaw = -4.8 * idle_weight
				stance_spine_pitch = 2.6 * idle_weight
				stance_chest_yaw = -4.0 * idle_weight
				stance_head_pitch = -2.4 * idle_weight
				stance_knee_l = maxf(0.0, 7.5 * idle_weight * leg_scale_aaa - ws_knee_delta)
				stance_knee_r = maxf(0.0, 5.5 * idle_weight * leg_scale_aaa + ws_knee_delta)
				leg_adduct_l_z = (5.2 * idle_weight + 1.8 * _fem_gait_blend) * leg_scale_aaa + fem_leg_pelvis_comp_deg
				leg_adduct_r_z = (-4.0 * idle_weight - 1.8 * _fem_gait_blend) * leg_scale_aaa + fem_leg_pelvis_comp_deg
				arm_relax_l_x = -19.5 * calm_arm_w
				arm_relax_r_x = -18.5 * calm_arm_w
				arm_fwd_l_z = (-5.5 * idle_weight - 3.5 * _fem_gait_blend) * arm_scale_aaa
				arm_fwd_r_z = (6.5 * idle_weight + 3.5 * _fem_gait_blend) * arm_scale_aaa
				elbow_bend_l_z = -(23.5 * idle_weight + 24.0 * loco_weight) * arm_scale_aaa - fem_arm_flow
				elbow_bend_r_z = (22.0 * idle_weight + 24.0 * loco_weight) * arm_scale_aaa - fem_arm_flow
			"rime_court":
				stance_hips_drop = 0.004 * idle_weight * leg_scale_aaa
				stance_hips_yaw = -8.0 * idle_weight
				stance_hips_roll = 3.4 * idle_weight
				stance_spine_yaw = 4.5 * idle_weight
				stance_chest_yaw = 3.8 * idle_weight
				stance_chest_pitch = -3.0 * clampf(idle_weight + _fem_gait_blend, 0.0, 1.0)
				stance_head_pitch = -1.4 * idle_weight
				stance_knee_l = maxf(0.0, 4.0 * idle_weight * leg_scale_aaa - ws_knee_delta)
				stance_knee_r = maxf(0.0, 1.5 * idle_weight * leg_scale_aaa + ws_knee_delta)
				leg_adduct_l_z = (5.4 * idle_weight + 1.5 * _fem_gait_blend) * leg_scale_aaa + fem_leg_pelvis_comp_deg
				leg_adduct_r_z = (-4.2 * idle_weight - 1.5 * _fem_gait_blend) * leg_scale_aaa + fem_leg_pelvis_comp_deg
				arm_relax_l_x = -21.0 * calm_arm_w
				arm_relax_r_x = -16.5 * calm_arm_w
				arm_fwd_l_z = (-8.0 * idle_weight - 4.5 * _fem_gait_blend) * arm_scale_aaa
				arm_fwd_r_z = (5.0 * idle_weight + 3.0 * _fem_gait_blend) * arm_scale_aaa
				elbow_bend_l_z = -(24.0 * idle_weight + 26.0 * loco_weight) * arm_scale_aaa - fem_arm_flow
				elbow_bend_r_z = (17.5 * idle_weight + 20.0 * loco_weight) * arm_scale_aaa - fem_arm_flow * 0.75
			"cinder_pact":
				stance_hips_drop = 0.010 * idle_weight * leg_scale_aaa
				stance_hips_yaw = 6.5 * idle_weight
				stance_hips_roll = -1.2 * idle_weight
				stance_spine_yaw = -3.5 * idle_weight
				stance_chest_yaw = -2.5 * idle_weight
				stance_knee_l = maxf(0.0, 6.0 * idle_weight * leg_scale_aaa - ws_knee_delta)
				stance_knee_r = maxf(0.0, 5.0 * idle_weight * leg_scale_aaa + ws_knee_delta)
				arm_relax_l_x = -14.5 * calm_arm_w
				arm_relax_r_x = -13.5 * calm_arm_w
				arm_fwd_l_z = -4.0 * idle_weight * arm_scale_aaa
				arm_fwd_r_z = 5.0 * idle_weight * arm_scale_aaa
				elbow_bend_l_z = -(18.0 * idle_weight * arm_scale_aaa + 19.0 * sprint_w)
				elbow_bend_r_z = (19.0 * idle_weight * arm_scale_aaa + 19.0 * sprint_w)
			"crag_forge":
				stance_hips_drop = 0.012 * idle_weight * leg_scale_aaa
				stance_hips_yaw = 5.0 * idle_weight * leg_scale_aaa
				stance_spine_yaw = -2.5 * idle_weight * leg_scale_aaa
				stance_chest_yaw = -2.0 * idle_weight * leg_scale_aaa
				stance_knee_l = maxf(0.0, 5.0 * idle_weight * leg_scale_aaa - ws_knee_delta * 0.7)
				stance_knee_r = maxf(0.0, 4.5 * idle_weight * leg_scale_aaa + ws_knee_delta * 0.7)

	# 7. Natural Head & Upper-Chest Gaze Tracking + Stepped Human Micro-Saccades (replaces hypnotic sine swaying!)
	var target_head_yaw: float = 0.0
	var target_head_pitch: float = 0.0
	var target_chest_yaw: float = 0.0
	if not combat_busy and not upper_active and not showcase_spin and _loco_aim.length_squared() > 0.01:
		var aim_yaw: float = atan2(_loco_aim.x, _loco_aim.y)
		var yaw_diff: float = wrapf(aim_yaw - current_yaw, -PI, PI)
		var clamped_diff: float = clampf(yaw_diff, -deg_to_rad(56.0), deg_to_rad(56.0))
		target_head_yaw = clampf(clamped_diff * 0.65, -deg_to_rad(28.0), deg_to_rad(28.0))
		target_chest_yaw = clampf(clamped_diff * 0.32, -deg_to_rad(15.0), deg_to_rad(15.0))
	elif idle_weight > 0.35 and not upper_active:
		# Stepped natural human micro-saccade attention glances (hold gaze 2.4-4.6s, then smoothly glance elsewhere!)
		_saccade_timer -= delta
		if _saccade_timer <= 0.0:
			var s_hash: float = fposmod(sin(anim_time * 12.9898 + _personality_seed * 78.233) * 43758.5453, 1.0)
			var s_hash2: float = fposmod(sin(anim_time * 37.719 + _personality_seed * 19.17) * 23421.631, 1.0)
			_saccade_timer = lerpf(2.3, 4.6, s_hash)
			_saccade_target_yaw = deg_to_rad(lerpf(-10.5, 10.5, s_hash2))
			_saccade_target_pitch = deg_to_rad(lerpf(-3.8, 3.2, fposmod(s_hash + s_hash2, 1.0)))
		target_head_yaw = _saccade_target_yaw * idle_weight
		target_head_pitch = _saccade_target_pitch * idle_weight
		target_chest_yaw = target_head_yaw * 0.30
	if is_fem and not combat_busy and not upper_active and not showcase_spin:
		target_head_yaw = clampf(target_head_yaw + clampf(_yaw_vel * 0.065, -0.20, 0.20), -deg_to_rad(30.0), deg_to_rad(30.0))
	_head_look_yaw = lerpf(_head_look_yaw, target_head_yaw, clampf(delta * 6.5, 0.0, 1.0))
	_head_look_pitch = lerpf(_head_look_pitch, target_head_pitch, clampf(delta * 5.8, 0.0, 1.0))
	_chest_twist_yaw = lerpf(_chest_twist_yaw, target_chest_yaw, clampf(delta * 5.2, 0.0, 1.0))

	# 8. Apply Anatomically Exact Additive Offsets (100% undone next frame via _undo_living_motion!)
	# When the 4-Pillar Motion Foundation drove this frame, keep 4-stage ribcage breathing, recoil, landing
	# & wounded curl pure while skipping duplicate legacy lean/sway/knee-bend already solved by Mocap+IK+PD-Springs!
	var mf_on: bool = _motion_foundation_used_frame
	var leg_mult: float = 0.0 if mf_on else 1.0
	var lean_rad: float = deg_to_rad(_lean_pitch) * (0.0 if mf_on else 1.0) + (deg_to_rad(ms_lean_deg) if mf_on else 0.0)
	var land_torso_pitch: float = deg_to_rad(7.5 * land_pos)
	var hit_p_rad: float = deg_to_rad(_hit_pitch) * (0.25 if mf_on else 1.0)
	var hit_r_rad: float = deg_to_rad(_hit_roll) * (0.25 if mf_on else 1.0)
	var hit_y_rad: float = deg_to_rad(_hit_yaw) * (0.25 if mf_on else 1.0)
	var total_hips_y: float = -stance_hips_drop * leg_mult - land_pos * 0.085 + stride_bounce * leg_mult - maxf(0.0, abd_c) * 0.0025 * breath_calm_scale
	# Subtle multi-harmonic living standing weight-shift (gives Motion-Matched heroes natural hip/spine poise while grounded!)
	var mf_idle_w: float = idle_weight * (1.0 if (mf_on and archetype == "HERO" and not combat_busy and not upper_active) else 0.0)
	var mf_hip_x: float = (sin(t_seed * 0.37) * 0.65 + sin(t_seed * 0.61 + 1.7) * 0.35) * (0.011 if is_fem else 0.008) * mf_idle_w
	var mf_hip_roll: float = (sin(t_seed * 0.37) * 0.65 + sin(t_seed * 0.61 + 1.7) * 0.35) * (1.25 if is_fem else 0.85) * mf_idle_w
	_add_bone_pos(glb_hips_bone, Vector3(fem_hip_x_shift * leg_mult + mf_hip_x, total_hips_y, 0.0))

	_add_bone_rot(glb_hips_bone, Vector3(0.0, deg_to_rad(stance_hips_yaw + gait_hip_yaw_deg) * leg_mult, deg_to_rad(hip_roll_deg + stance_hips_roll) * leg_mult + deg_to_rad(mf_hip_roll)))
	_add_bone_rot(glb_spine_bone, Vector3(spine_flex_rad + lean_rad * 0.55 + deg_to_rad(stance_spine_pitch) * leg_mult + land_torso_pitch * 0.60 + hit_p_rad * 0.45, (_chest_twist_yaw * 0.38 + deg_to_rad(stance_spine_yaw + gait_chest_yaw_deg * 0.45)) * leg_mult + hit_y_rad * 0.35, deg_to_rad(spine_counter_roll_deg - stance_hips_roll * 0.85) * leg_mult - deg_to_rad(mf_hip_roll * 0.72) + hit_r_rad * 0.42))
	_add_bone_rot(glb_chest_bone, Vector3(chest_lift_rad + lean_rad * 0.45 + deg_to_rad(stance_chest_pitch) * leg_mult + land_torso_pitch * 0.40, (_chest_twist_yaw * 0.62 + deg_to_rad(stance_chest_yaw + gait_chest_yaw_deg * 0.55)) * leg_mult + hit_y_rad * 0.65, deg_to_rad(shoulder_roll_deg) * leg_mult - deg_to_rad(mf_hip_roll * 0.25) + hit_r_rad * 0.58))
	var fem_head_tilt_rad: float = ((clampf(-_yaw_vel * 0.025, -0.07, 0.07) + deg_to_rad(sin(t_seed * 0.46) * 1.8 * idle_weight)) * leg_mult) if (is_fem and not combat_busy and not upper_active) else 0.0
	var neck_stab: float = -(deg_to_rad(-2.65 * nck_c * breath_calm_scale) + spine_flex_rad) * 0.74
	_add_bone_rot(glb_head_bone, Vector3(neck_stab - lean_rad * 0.68 - land_torso_pitch * 0.75 + deg_to_rad(stance_head_pitch) * leg_mult + _head_look_pitch * leg_mult + hit_p_rad * 0.48, _head_look_yaw * leg_mult + hit_y_rad * 0.35, deg_to_rad(-spine_counter_roll_deg * 0.35) * leg_mult + fem_head_tilt_rad + hit_r_rad * 0.40))

	# Grounded knee flexion + catwalk leg adduction (legacy fallback / landing absorption)
	var knee_l_deg: float = stance_knee_l * leg_mult + land_pos * 22.0
	var knee_r_deg: float = stance_knee_r * leg_mult + land_pos * 22.0
	var add_l_z: float = leg_adduct_l_z * leg_mult
	var add_r_z: float = leg_adduct_r_z * leg_mult
	if knee_l_deg > 0.1 or absf(add_l_z) > 0.1:
		_add_bone_rot(glb_thigh_l_bone, Vector3(deg_to_rad(-knee_l_deg), 0.0, deg_to_rad(add_l_z)))
		if knee_l_deg > 0.1:
			_add_bone_rot(glb_calf_l_bone, Vector3(deg_to_rad(knee_l_deg * 1.92), 0.0, 0.0))
	if knee_r_deg > 0.1 or absf(add_r_z) > 0.1:
		_add_bone_rot(glb_thigh_r_bone, Vector3(deg_to_rad(-knee_r_deg), 0.0, deg_to_rad(add_r_z)))
		if knee_r_deg > 0.1:
			_add_bone_rot(glb_calf_r_bone, Vector3(deg_to_rad(knee_r_deg * 1.92), 0.0, 0.0))

	# Stage-3 Clavicular/Upper-Arm Breath Float + Impact Recoil Shudder (weapons visibly breathe with the chest!)
	var rec_arm_rad: float = deg_to_rad(_recoil_val * 0.55)
	if not combat_busy and not upper_active:
		_add_bone_rot(glb_arm_l_bone, Vector3(sh_lift_rad + deg_to_rad(arm_relax_l_x) * leg_mult + rec_arm_rad, 0.0, deg_to_rad(arm_fwd_l_z) * leg_mult - sh_open_rad))
		_add_bone_rot(glb_arm_r_bone, Vector3(sh_lift_rad + deg_to_rad(arm_relax_r_x) * leg_mult + rec_arm_rad, 0.0, deg_to_rad(arm_fwd_r_z) * leg_mult + sh_open_rad))
		if absf(elbow_bend_l_z) * leg_mult > 0.1:
			_add_bone_rot(glb_forearm_l_bone, Vector3(0.0, 0.0, deg_to_rad(elbow_bend_l_z * leg_mult)))
		if absf(elbow_bend_r_z) * leg_mult > 0.1:
			_add_bone_rot(glb_forearm_r_bone, Vector3(0.0, 0.0, deg_to_rad(elbow_bend_r_z * leg_mult)))
	elif absf(_recoil_val) > 0.15:
		_add_bone_rot(glb_arm_r_bone, Vector3(rec_arm_rad, 0.0, 0.0))
		if hero_style == "2H":
			_add_bone_rot(glb_arm_l_bone, Vector3(rec_arm_rad * 0.85, 0.0, 0.0))

func _calc_stride_locked_speed(clip_key: String, world_speed_m_s: float, fallback_spd: float) -> float:
	var cinfo: Dictionary = _clip_meta(clip_key)
	var stride_m: float = float(cinfo.get("stride_m", 0.0))
	var clip_dur: float = float(cinfo.get("duration", 1.0))
	if stride_m > 0.35 and clip_dur > 0.15 and world_speed_m_s > 0.10:
		# Exact 1:1 foot-to-flagstone stride lock -> ZERO ice-skating across all character speeds!
		var scale_h: float = glb_model_inst.scale.y if is_instance_valid(glb_model_inst) else 1.0
		var eff_stride: float = stride_m * clampf(scale_h, 0.75, 1.35)
		return clampf((world_speed_m_s / eff_stride) * clip_dur, 0.56, 1.68)
	return fallback_spd

func _pick_idle_candidates() -> Array:
	if _aaa_lib_mounted:
		if hero_id == "crag_forge" or hero_style == "2H":
			return ["aaa/Torvald_2H_Idle", "aaa/Idle_Sword", "2h_melee_idle", "idle"]
		elif hero_id == "night_veil":
			return ["aaa/Nyx_Dual_Idle", "aaa/Idle_Calm", "idle_combat", "idle"]
		elif hero_id == "rime_court":
			return ["aaa/Idle_Mage", "aaa/Idle_Calm", "idle_combat", "idle"]
		elif hero_id == "cinder_pact":
			return ["aaa/Idle_Calm", "aaa/Idle_Ranged", "idle_combat", "idle"]
		elif archetype == "MARKSMAN":
			return ["aaa/Idle_Ranged", "aaa/Idle_Calm", "idle"]
		elif archetype == "ARC_ZEALOT":
			return ["aaa/Idle_Mage", "aaa/Idle_Calm", "idle"]
		elif archetype in ["BOSS", "FOUNDRY_BRUTE"]:
			return ["aaa/Torvald_2H_Idle", "aaa/Idle_Sword", "idle"]
		elif archetype == "GOBLIN":
			return ["aaa/Idle_Crouch", "aaa/Idle_Sword", "idle"]
		return ["aaa/Idle_Sword", "aaa/Idle_Calm", "idle"]
	if hero_style == "2H":
		return ["2h_melee_idle", "idle_combat", "idle", "stand"]
	return ["idle_combat", "idle", "stand"]

func _pick_locomotion_anim_and_speed(move_ratio: float) -> Array:
	# Stride-velocity-locked 3-tier adult humanoid locomotion (Walk / Combat Jog / Sprint + Strafe L/R + Backpedal)!
	var world_m_s: float = _loco_speed * WORLD_M_PER_PX
	if _aaa_lib_mounted:
		if _has_loco_feed and _loco_vel.length_squared() > 16.0:
			var m_dir: Vector2 = _loco_vel.normalized()
			var f_dir := Vector2(sin(current_yaw), cos(current_yaw))
			var r_dir := Vector2(-f_dir.y, f_dir.x)
			var fwd_dot: float = m_dir.dot(f_dir)
			var side_dot: float = m_dir.dot(r_dir)
			if fwd_dot < -0.42:
				return [["aaa/Walk_Backpedal", "walking_backwards"], _calc_stride_locked_speed("Walk_Backpedal", world_m_s, clampf(0.70 + move_ratio * 0.65, 0.65, 1.45))]
			if absf(side_dot) > 0.65 and fwd_dot < 0.44:
				var s_clip: String = "Strafe_Right" if side_dot > 0.0 else "Strafe_Left"
				return [["aaa/" + s_clip, "running_strafe_right" if side_dot > 0.0 else "running_strafe_left"], _calc_stride_locked_speed(s_clip, world_m_s, clampf(0.70 + move_ratio * 0.65, 0.65, 1.45))]
		# 3-Tier Forward Locomotion: Composed Walk/Creep -> Athletic Combat Jog -> Full Committed Sprint!
		if not _is_sprinting_gait and move_ratio < 0.56:
			var w_clip: String = "Walk_Formal" if hero_id == "rime_court" else ("Walk_Crouch" if (hero_id == "night_veil" and move_ratio < 0.34) else "Walk_Human")
			return [["aaa/" + w_clip, "aaa/Walk_Human", "walking_a"], _calc_stride_locked_speed(w_clip, world_m_s, clampf(0.68 + move_ratio * 0.80, 0.62, 1.38))]
		elif not _is_sprinting_gait:
			return [["aaa/Jog_Combat", "aaa/Walk_Human", "running_a"], _calc_stride_locked_speed("Jog_Combat", world_m_s, clampf(0.80 + move_ratio * 0.45, 0.75, 1.45))]
		else:
			return [["aaa/Sprint_Human", "aaa/Jog_Combat", "running_a"], _calc_stride_locked_speed("Sprint_Human", world_m_s, clampf(0.85 + move_ratio * 0.38, 0.80, 1.50))]

	var is_agile: bool = (archetype == "HERO" and hero_id in ["night_veil", "rime_court"])
	if _has_loco_feed and _loco_vel.length_squared() > 16.0:
		var m_dir2: Vector2 = _loco_vel.normalized()
		var f_dir2 := Vector2(sin(current_yaw), cos(current_yaw))
		var r_dir2 := Vector2(-f_dir2.y, f_dir2.x)
		var fwd_dot2: float = m_dir2.dot(f_dir2)
		var side_dot2: float = m_dir2.dot(r_dir2)
		if fwd_dot2 < -0.45:
			return [["walking_backwards", "walking_a", "running_a"], clampf(0.62 + move_ratio * 0.72, 0.58, 1.42)]
		if absf(side_dot2) > 0.68 and fwd_dot2 < 0.42:
			if side_dot2 > 0.0:
				return [["running_strafe_right", "walking_a", "running_a"], clampf(0.60 + move_ratio * 0.66, 0.58, 1.34)]
			return [["running_strafe_left", "walking_a", "running_a"], clampf(0.60 + move_ratio * 0.66, 0.58, 1.34)]
	if not _is_sprinting_gait:
		var walk_cands: Array = ["walking_b", "walking_a", "running_a", "walk"] if is_agile else ["walking_a", "walking_b", "running_a", "walk"]
		return [walk_cands, clampf(0.56 + move_ratio * 0.94, 0.56, 1.32)]
	var run_cands: Array = ["running_b", "running_a", "walking_a", "run"] if is_agile else ["running_a", "running_b", "walking_a", "run"]
	return [run_cands, clampf(0.76 + move_ratio * 0.48, 0.76, 1.44)]

func _update_foot_grounding(delta: float) -> void:
	# Eliminates KayKit-to-CC0 animation retargeting hover (+7cm to +31cm air gaps!) by locking the lowest planted
	# boot sole (ankles & toes vs rest-pose floor baseline) cleanly flush to Y=0 in rig_root space every frame!
	if glb_skeleton == null or not is_instance_valid(glb_model_inst):
		return
	if glb_foot_l_bone < 0 and glb_foot_r_bone < 0:
		return
	var sole_gap_skel: float = 99.0
	if _model_cache_key == "goblin" or archetype in ["GOBLIN", "POWDER_BEARER", "MARKSMAN"]:
		# goblin.glb weights all boot sole vertices to foot.l/foot.r (zero on toes.*), so evaluate the exact
		# rest-calibrated heel & toe sole points in foot.l/foot.r bone space to handle any ankle pitch cleanly.
		if glb_foot_l_bone >= 0:
			var xf_fl: Transform3D = glb_skeleton.get_bone_global_pose(glb_foot_l_bone)
			sole_gap_skel = minf(sole_gap_skel, (xf_fl * Vector3(-0.0048, 0.1717, -0.0628)).y)
			sole_gap_skel = minf(sole_gap_skel, (xf_fl * Vector3(-0.0157, 0.0205, 0.0945)).y)
		if glb_foot_r_bone >= 0:
			var xf_fr: Transform3D = glb_skeleton.get_bone_global_pose(glb_foot_r_bone)
			sole_gap_skel = minf(sole_gap_skel, (xf_fr * Vector3(0.0048, 0.1717, -0.0628)).y)
			sole_gap_skel = minf(sole_gap_skel, (xf_fr * Vector3(0.0157, 0.0205, 0.0945)).y)
	else:
		if glb_foot_l_bone >= 0:
			sole_gap_skel = minf(sole_gap_skel, glb_skeleton.get_bone_global_pose(glb_foot_l_bone).origin.y - _rest_foot_l_y)
		if glb_foot_r_bone >= 0:
			sole_gap_skel = minf(sole_gap_skel, glb_skeleton.get_bone_global_pose(glb_foot_r_bone).origin.y - _rest_foot_r_y)
		if glb_toes_l_bone >= 0:
			sole_gap_skel = minf(sole_gap_skel, glb_skeleton.get_bone_global_pose(glb_toes_l_bone).origin.y - _rest_toes_l_y)
		if glb_toes_r_bone >= 0:
			sole_gap_skel = minf(sole_gap_skel, glb_skeleton.get_bone_global_pose(glb_toes_r_bone).origin.y - _rest_toes_r_y)
	if sole_gap_skel > 50.0:
		return
	var target_sink: float = clampf(sole_gap_skel * glb_model_inst.scale.y, -0.05, 0.55)
	if not _ground_initialized:
		_ground_sink_y = target_sink
		_ground_initialized = true
	elif _foundry_action_clip == "aaa/Zipline_Hang" or _foundry_action_clip == "aaa/Flume_Catch_Vault":
		# Keep authored suspended/vaulting vertical offset without slamming boots to Y=0!
		_ground_sink_y = lerpf(_ground_sink_y, 0.0, clampf(delta * 14.0, 0.0, 1.0))
	elif jump_timer > 0.0 or dash_timer > 0.0:
		# Preserve authored vertical lift during jumps & dodge-rolls while preventing underground sink!
		if target_sink < _ground_sink_y:
			_ground_sink_y = lerpf(_ground_sink_y, target_sink, clampf(delta * 20.0, 0.0, 1.0))
	elif _is_sprinting_gait and target_sink > _ground_sink_y:
		# Allow a crisp natural athletic flight hop mid-sprint while planting stance boots dead-flush at 0.000m!
		_ground_sink_y = lerpf(_ground_sink_y, target_sink, clampf(delta * 3.5, 0.0, 1.0))
	else:
		# Zero-lag floor lock on Idle, Walk & Combat (sole_gap_skel is already continuous from AnimationPlayer -> 0.000m gap!)
		_ground_sink_y = target_sink
	glb_model_inst.position.y = -_ground_sink_y

func _update_two_hand_weapon_grip(delta: float) -> void:
	if hero_style != "2H" or not is_instance_valid(_wpn_2h_root):
		return
	if glb_skeleton == null or glb_hand_r_bone < 0 or glb_hand_l_bone < 0:
		return
	var anim_low: String = _last_glb_anim.to_lower()
	var is_2h_pose: bool = _ledge_teeter_blend < 0.05 and (anim_low.contains("2h_") or anim_low.contains("torvald_ram") or anim_low.contains("hero_cleave") or anim_low.contains("hero_heavy_slam") or anim_low.contains("hero_parry") or anim_low.contains("hero_kick") or anim_low.contains("kael_heavy_slam") or anim_low.contains("kael_armor_shatter") or is_braced or _motion_foundation_used_frame or _foundry_action_clip == "aaa/Flume_Slide")
	var target_b: Basis = _wpn_2h_rest_basis
	var target_p: Vector3 = Vector3(0.0, -0.02, 0.0) if _has_baked_pbr_rig else Vector3(0.0, 0.02, 0.0)
	if is_2h_pose:
		var t_r: Transform3D = glb_skeleton.get_bone_global_pose(glb_hand_r_bone)
		var p_l: Vector3 = glb_skeleton.get_bone_global_pose(glb_hand_l_bone).origin
		var local_l: Vector3 = t_r.affine_inverse() * p_l
		var span: float = local_l.length()
		if span > 0.14 and span < 1.35:
			# Align weapon +Y haft straight from right palm through left palm so BOTH fists lock onto the Forge Maul!
			var y_ax: Vector3 = local_l / span
			var skel_fwd: Vector3 = (t_r.basis.inverse() * Vector3(0.0, 0.0, 1.0)).normalized()
			var z_ax: Vector3 = skel_fwd - y_ax * skel_fwd.dot(y_ax)
			if z_ax.length_squared() < 0.001:
				z_ax = (t_r.basis.inverse() * Vector3(0.0, 1.0, 0.0)).normalized()
				z_ax = z_ax - y_ax * z_ax.dot(y_ax)
			z_ax = z_ax.normalized()
			var x_ax: Vector3 = y_ax.cross(z_ax).normalized()
			z_ax = x_ax.cross(y_ax).normalized()
			target_b = Basis(x_ax, y_ax, z_ax)
			target_p = Vector3.ZERO
	var w: float = 1.0 if anim_time < 0.15 else clampf(delta * 24.0, 0.0, 1.0)
	_wpn_2h_root.basis = _wpn_2h_root.basis.orthonormalized().slerp(target_b.orthonormalized(), w)
	_wpn_2h_root.position = _wpn_2h_root.position.lerp(target_p, w)

func _get_attack_candidates() -> Array:
	if hero_style == "2H":
		match _attack_combo_step:
			0: return ["2h_melee_attack_slice", "1h_melee_attack_slice_diagonal", "attack"]
			1: return ["2h_melee_attack_chop", "1h_melee_attack_chop", "attack"]
			_: return ["2h_melee_attack_spin", "2h_melee_attack_stab", "attack"]
	elif hero_style == "DUAL":
		match _attack_combo_step:
			0: return ["dualwield_melee_attack_slice", "1h_melee_attack_slice_horizontal", "attack"]
			1: return ["dualwield_melee_attack_chop", "1h_melee_attack_slice_diagonal", "attack"]
			_: return ["dualwield_melee_attack_stab", "1h_melee_attack_stab", "attack"]
	else:
		match _attack_combo_step:
			0: return ["1h_melee_attack_slice_diagonal", "slice_diagonal", "attack"]
			1: return ["1h_melee_attack_slice_horizontal", "1h_melee_attack_chop", "attack"]
			_: return ["1h_melee_attack_stab", "1h_melee_attack_chop", "attack"]

func _apply_hero_weapon_carry_poise(move_ratio: float, combat_busy: bool, upper_active: bool) -> void:
	## Sculpted AAA Heroic Contrapposto & Weapon-Aware Arm Carry Layer!
	## Eliminates stiff unarmed "military attention" idle arms & prevents unarmed track-jogger arm pump
	## from clipping Vesper's Bellows into his pack or Seraphina's 2m Spire Staff up into her ear, while
	## preserving organic breathing, torso sway, and athletic counter-swing!
	if glb_skeleton == null or archetype != "HERO" or combat_busy or upper_active:
		return
	var idle_w: float = clampf(1.0 - move_ratio * 2.2, 0.0, 1.0)
	var run_w: float = 1.0 - idle_w

	# 1. Subtle Athletic Contrapposto Stance when standing (breaks stiff straight-soldier silhouette!)
	if idle_w > 0.02:
		var yaw_s: float = 1.0 if hero_id != "rime_court" else -1.0
		var hy: float = deg_to_rad(7.0 * yaw_s * idle_w)
		var sy: float = deg_to_rad(-3.8 * yaw_s * idle_w)
		var cy: float = deg_to_rad(-3.2 * yaw_s * idle_w)
		# Keep male & female standing spines cleanly vertical on plumb line (no forward slump or swayback!)
		var male_plumb: float = deg_to_rad(1.4 * idle_w) if hero_gender == "MALE" else deg_to_rad(0.6 * idle_w)
		PhysicalPoseSprings._apply_skel_euler_delta(glb_skeleton, glb_hips_bone, Vector3(0.0, hy, 0.0))
		PhysicalPoseSprings._apply_skel_euler_delta(glb_skeleton, glb_spine_bone, Vector3(male_plumb, sy, 0.0))
		PhysicalPoseSprings._apply_skel_euler_delta(glb_skeleton, glb_chest_bone, Vector3(-male_plumb * 0.65, cy, 0.0))
		PhysicalPoseSprings._apply_skel_euler_delta(glb_skeleton, glb_head_bone, Vector3(-male_plumb * 0.35, 0.0, 0.0))
	elif hero_gender == "MALE":
		# Keep Torvald & Vesper's chest proudly open & head level (-Rx lifts torso upright, never hunched!) while running!
		var lift_m: float = 3.5 if hero_id == "crag_forge" else 1.8
		PhysicalPoseSprings._apply_skel_euler_delta(glb_skeleton, glb_spine_bone, Vector3(deg_to_rad(-lift_m * 0.55), 0.0, 0.0))
		PhysicalPoseSprings._apply_skel_euler_delta(glb_skeleton, glb_chest_bone, Vector3(deg_to_rad(-lift_m * 0.45), 0.0, 0.0))
		PhysicalPoseSprings._apply_skel_euler_delta(glb_skeleton, glb_head_bone, Vector3(deg_to_rad(-lift_m * 0.35), 0.0, 0.0))

	# 2. Weapon-Aware Upper-Body Arm Carry (blended softly onto mocap arms so weapons ride naturally & never clip!)
	#    Torvald's 2H Forge Maul is handled cleanly by AnalyticalIKSolver.solve_two_hand_offhand_grip().
	if hero_style == "2H":
		return
	var p_ch: Vector3 = glb_skeleton.get_bone_global_pose(glb_chest_bone).origin if glb_chest_bone >= 0 else Vector3(0.0, 1.38, 0.0)
	var arm_r_idx: int = glb_arm_r_bone
	var fa_r_idx: int = glb_forearm_r_bone
	var h_r_idx: int = glb_hand_r_bone
	var arm_l_idx: int = glb_arm_l_bone
	var fa_l_idx: int = glb_forearm_l_bone
	var h_l_idx: int = glb_hand_l_bone
	var swing_r: float = sin(_stride_phase) * 0.065 * run_w
	var swing_l: float = -swing_r
	var exit_u: float = clampf(_combat_exit_blend, 0.0, 1.0)
	var exit_w: float = exit_u * exit_u * (3.0 - 2.0 * exit_u)
	if exit_w <= 0.005:
		return
	# Safely clamped 2nd-order damped weapon inertia offsets (zero body/cloak clipping!)
	var lag_rx: float = clampf(_wpn_lag_x, -0.045, 0.025) * exit_w
	var lag_lx: float = clampf(_wpn_lag_x, -0.025, 0.045) * exit_w
	var lag_z: float = clampf(_wpn_lag_z, -0.032, 0.048) * exit_w

	# Subtle organic breathing + slow idle hand poise so weapons float with life rather than freezing to rigid IK coords!
	var idle_hand_y: float = (_last_breath_val - 0.44) * 0.011 * idle_w
	var idle_hand_sway: float = sin((anim_time + _personality_seed) * 0.48) * 0.009 * idle_w
	match hero_id:
		"night_veil":
			# Poised twin-dirk assassin carry + slight athletic elbow bend (never straight-arm pole-flip!) + agile blade lag
			var tgt_r := p_ch + Vector3(-0.33 + lag_rx * 0.85 + idle_hand_sway, -0.31 + idle_hand_y + swing_r * 0.35 - absf(lag_z) * 0.16, 0.18 * idle_w + (0.06 + swing_r) * run_w + lag_z * 0.85)
			var tgt_l := p_ch + Vector3(0.33 + lag_lx * 0.85 + idle_hand_sway, -0.31 + idle_hand_y + swing_l * 0.35 - absf(lag_z) * 0.16, 0.18 * idle_w + (0.06 + swing_l) * run_w + lag_z * 0.85)
			var w_nv: float = lerpf(0.70, 0.56, run_w) * exit_w
			MotionKernel.solve_two_bone_ik_skeleton(glb_skeleton, arm_r_idx, fa_r_idx, h_r_idx, tgt_r, Vector3(-0.85, -0.35, -0.55), w_nv, 0.985)
			MotionKernel.solve_two_bone_ik_skeleton(glb_skeleton, arm_l_idx, fa_l_idx, h_l_idx, tgt_l, Vector3(0.85, -0.35, -0.55), w_nv, 0.985)
		"rime_court":
			# Regal Archmage Spire Staff + Chronos Astrolabe + living breath poise & weighted staff lag
			var tgt_r_s := p_ch + Vector3(-0.36 * idle_w - 0.40 * run_w + lag_rx * 0.90 + idle_hand_sway * 0.7, -0.22 * idle_w - 0.28 * run_w + idle_hand_y - absf(lag_z) * 0.14, 0.24 * idle_w + (0.16 + swing_r * 0.5) * run_w + lag_z * 0.90)
			var tgt_l_s := p_ch + Vector3(0.28 + lag_lx * 0.72 + idle_hand_sway, -0.18 * idle_w - 0.22 * run_w + idle_hand_y * 1.15 + lag_z * 0.18, 0.28 * idle_w + (0.20 + swing_l * 0.5) * run_w + lag_z * 0.75)
			var w_rc: float = lerpf(0.82, 0.74, run_w) * exit_w
			MotionKernel.solve_two_bone_ik_skeleton(glb_skeleton, arm_r_idx, fa_r_idx, h_r_idx, tgt_r_s, Vector3(-0.88, -0.40, -0.42), w_rc, 0.985)
			MotionKernel.solve_two_bone_ik_skeleton(glb_skeleton, arm_l_idx, fa_l_idx, h_l_idx, tgt_l_s, Vector3(0.85, -0.40, -0.45), w_rc, 0.985)
			var staff_dir: Vector3 = (Vector3(-0.10, 0.94, 0.32).lerp(Vector3(-0.24, 0.70, 0.67), run_w) + Vector3(lag_rx * 2.2, 0.0, lag_z * 2.0)).normalized()
			_align_right_weapon_axis_skel(staff_dir, lerpf(0.92, 0.88, run_w) * exit_w)
		"cinder_pact":
			# Confident Alchemist carry + living breath poise & heavy brass Bellows inertia
			var tgt_r_v := p_ch + Vector3(-0.35 + lag_rx * 0.92 + idle_hand_sway * 0.7, -0.32 + idle_hand_y - absf(lag_z) * 0.16, 0.25 * idle_w + (0.22 + swing_r * 0.40) * run_w + lag_z * 0.92)
			var tgt_l_v := p_ch + Vector3(0.32 + lag_lx * 0.82 + idle_hand_sway, -0.25 + idle_hand_y * 1.1 + lag_z * 0.20, 0.23 * idle_w + (0.18 + swing_l * 0.60) * run_w + lag_z * 0.82)
			var w_cp: float = lerpf(0.80, 0.78, run_w) * exit_w
			MotionKernel.solve_two_bone_ik_skeleton(glb_skeleton, arm_r_idx, fa_r_idx, h_r_idx, tgt_r_v, Vector3(-0.88, -0.45, -0.42), w_cp, 0.985)
			MotionKernel.solve_two_bone_ik_skeleton(glb_skeleton, arm_l_idx, fa_l_idx, h_l_idx, tgt_l_v, Vector3(0.85, -0.45, -0.45), w_cp, 0.985)
			var bel_dir: Vector3 = (Vector3(-0.06, 0.34, 0.94).lerp(Vector3(-0.08, 0.22, 0.97), run_w) + Vector3(lag_rx * 2.4, -lag_z * 0.8, lag_z * 1.6)).normalized()
			_align_right_weapon_axis_skel(bel_dir, lerpf(0.85, 0.92, run_w) * exit_w)


func _align_right_weapon_axis_skel(desired_dir_skel: Vector3, weight: float) -> void:
	## Shortest-arc skeleton-space wrist alignment: aims `_wpn_r_node`'s local +Y weapon axis
	## cleanly onto `desired_dir_skel` with zero frame lag and zero Euler gimbal guesswork!
	if glb_skeleton == null or glb_hand_r_bone < 0 or not is_instance_valid(_wpn_r_node) or weight <= 0.01:
		return
	var hs_idx: int = _handslot_r_bone if _handslot_r_bone >= 0 else glb_hand_r_bone
	var hs_b: Basis = glb_skeleton.get_bone_global_pose(hs_idx).basis.orthonormalized()
	var cur_axis: Vector3 = (hs_b * _wpn_r_node.basis.y).normalized()
	var des_axis: Vector3 = desired_dir_skel.normalized()
	if cur_axis.length_squared() < 0.5 or des_axis.length_squared() < 0.5:
		return
	var q_align: Quaternion = Quaternion.IDENTITY.slerp(Quaternion(cur_axis, des_axis), clampf(weight, 0.0, 1.0)).normalized()
	var p_idx: int = glb_skeleton.get_bone_parent(glb_hand_r_bone)
	var p_gq: Quaternion = glb_skeleton.get_bone_global_pose(p_idx).basis.get_rotation_quaternion() if p_idx >= 0 else Quaternion.IDENTITY
	var cur_gq: Quaternion = glb_skeleton.get_bone_global_pose(glb_hand_r_bone).basis.get_rotation_quaternion()
	var new_gq: Quaternion = (q_align * cur_gq).normalized()
	glb_skeleton.set_bone_pose_rotation(glb_hand_r_bone, (p_gq.inverse() * new_gq).normalized())


func _process(delta: float) -> void:
	if rig_root == null:
		return
	anim_time += delta
	var prev_yaw: float = current_yaw
	# Smooth locomotion speed, sprint-commitment hysteresis & gated turn-rate banking!
	_prev_loco_speed = _loco_speed
	var raw_spd: float = _loco_vel.length() if _has_loco_feed else (150.0 if walk_timer > 0.0 else 0.0)
	_loco_speed = lerpf(_loco_speed, raw_spd, clampf(delta * 10.5, 0.0, 1.0))
	var move_ratio: float = clampf(_loco_speed / maxf(_loco_max_spd, 60.0), 0.0, 1.30)
	var is_moving_now: bool = (not _has_loco_feed and walk_timer > 0.0) or (_has_loco_feed and (_loco_speed > 20.0 or raw_spd > 18.0))
	if raw_spd > 20.0 or (not _has_loco_feed and walk_timer > 0.0):
		_move_sustained_t = minf(2.0, _move_sustained_t + delta)
	else:
		_move_sustained_t = maxf(0.0, _move_sustained_t - delta * 2.8)
	# Hysteresis gate: promote to Running_A/B only after sustained movement (~0.30s); never downgrade Run->Walk while braking!
	if _move_sustained_t >= 0.30 and move_ratio >= 0.68:
		_is_sprinting_gait = true
	elif (not is_moving_now) or (_move_sustained_t >= 0.26 and raw_spd > 20.0 and move_ratio < 0.44):
		_is_sprinting_gait = false
	var ms_active_now: bool = is_moving_now and _is_sprinting_gait and not _loco_is_creep_tap and not showcase_spin and not is_braced and move_ratio >= 0.62 and dash_timer <= 0.0 and attack_timer <= 0.0 and kick_timer <= 0.0 and cast_timer <= 0.0
	var ms_target: float = _momentum_stride_amt if ms_active_now else 0.0
	_momentum_stride_smooth = lerpf(_momentum_stride_smooth, ms_target, clampf(delta * (7.5 if ms_target > _momentum_stride_smooth else 10.5), 0.0, 1.0))
	if _momentum_stride_smooth < 0.002 and ms_target <= 0.0:
		_momentum_stride_smooth = 0.0

	var turn_rate: float = 15.5 if hero_id == "night_veil" else (10.5 if (hero_id == "crag_forge" or archetype in ["BOSS", "FOUNDRY_BRUTE"]) else 13.5)
	if not is_moving_now:
		turn_rate = 7.5 # Calm composed idle foot-pivot when cursor sweeps far off-axis!
	if ots_snappy_turn:
		turn_rate = 26.0
	if attack_timer > 0.0 or dash_timer > 0.0 or kick_timer > 0.0 or cast_timer > 0.0:
		turn_rate = 24.0
	if showcase_spin:
		current_yaw = deg_to_rad(18.0) + sin(anim_time * 0.52) * deg_to_rad(22.0)
	else:
		current_yaw = lerp_angle(current_yaw, target_yaw, clampf(delta * turn_rate, 0.0, 1.0))

	var inst_yaw_vel: float = wrapf(current_yaw - prev_yaw, -PI, PI) / maxf(delta, 0.008)
	_yaw_vel = lerpf(_yaw_vel, inst_yaw_vel, clampf(delta * 9.0, 0.0, 1.0))
	var bank_commit: float = clampf(_move_sustained_t / 0.24, 0.0, 1.0)
	var target_bank: float = clampf(-_yaw_vel * move_ratio * bank_commit * 2.5, -8.5, 8.5) if (not showcase_spin and dash_timer <= 0.0) else 0.0
	var sp_bank: Vector2 = _spring_step(_bank_roll, _bank_vel, target_bank, 4.4, 0.62, delta)
	_bank_roll = clampf(sp_bank.x, -10.0, 10.0)
	_bank_vel = sp_bank.y

	rig_root.rotation.y = current_yaw
	# When 4-Pillar Motion Foundation + PhysicalPoseSprings + Foot IK is active, banking lives on hips/spine/chest
	# so boots remain flat on stone rather than tilting the whole capsule off the floor!
	rig_root.rotation.z = deg_to_rad(_bank_roll * (0.18 if is_motion_foundation_active() else 1.0))

	# Subtle floating spin for Mage crystal prisms & Seraphina Chronos Astrolabe (accelerates 2.1 -> 5.2 rad/s with readiness!)
	if is_instance_valid(spinning_focus_node):
		var focus_spin_spd: float = lerpf(2.1, 5.2, _doll_readiness) if (archetype == "HERO" and hero_id == "rime_court") else 2.1
		_focus_spin_angle = fmod(_focus_spin_angle + delta * focus_spin_spd, TAU)
		spinning_focus_node.rotation.y = _focus_spin_angle
		spinning_focus_node.position.y = spinning_focus_base_y + sin(anim_time * 2.2) * 0.018

	# Smoothly update diegetic hero doll visuals (Vesper reagent vials, Torvald forge glow, Nyx shadow rim, Seraphina Chronos aura)
	if archetype == "HERO":
		_apply_doll_diegetic_visuals(delta)
	if _tempered_weapon_active:
		_update_tempered_weapon_pulse()
	if _boss_phase2_glow_active:
		_update_boss_phase2_glow_pulse()
	if _ledge_teeter_active:
		_ledge_teeter_blend = minf(1.0, _ledge_teeter_blend + delta * 10.0)
	elif _ledge_teeter_blend > 0.0:
		_ledge_teeter_blend = maxf(0.0, _ledge_teeter_blend - delta * 9.0)
		if _ledge_teeter_blend < 0.002:
			_ledge_teeter_blend = 0.0
	if _ledge_teeter_blend > 0.002:
		_ledge_teeter_phase = fmod(_ledge_teeter_phase + delta * 15.5, TAU * 100.0)

	# 2nd-order true directional inertial cloak, flowing hair & Crucible Hip Lantern physics!
	# Reacts accurately to character-local forward sprint, backpedal (settles forward/down instead of streaming back!),
	# sideways strafing, banking turns, takeoff acceleration, hard braking whip & landing absorption!
	var sy_c: float = sin(current_yaw)
	var cy_c: float = cos(current_yaw)
	var c_vel_n: Vector2 = (_loco_vel / maxf(_loco_max_spd, 60.0)) if _has_loco_feed else (Vector2(sy_c, cy_c) * (0.65 if walk_timer > 0.0 else 0.0))
	var loc_fwd_n: float = clampf(c_vel_n.x * sy_c + c_vel_n.y * cy_c, -1.2, 1.35)
	var loc_lat_n: float = clampf(c_vel_n.x * cy_c - c_vel_n.y * sy_c, -1.2, 1.2)
	var acc_w_c: Vector2 = _motion_matcher.predictor.smoothed_world_accel_xz if (_motion_matcher != null and _motion_matcher.predictor != null) else Vector2.ZERO
	var loc_acc_fwd: float = clampf(acc_w_c.x * sy_c + acc_w_c.y * cy_c, -10.0, 10.0)
	var loc_acc_lat: float = clampf(acc_w_c.x * cy_c - acc_w_c.y * sy_c, -10.0, 10.0)

	# 2nd-order spring-weighted weapon carry inertia (per-hero mass tuning -> physical mass on starts/stops/turns/cuts!)
	if archetype == "HERO":
		var wpn_tgt_x: float = 0.0 if showcase_spin else clampf(-loc_acc_lat * 0.0055 - _yaw_vel * 0.0065, -0.045, 0.045)
		var wpn_tgt_z: float = 0.0 if showcase_spin else clampf(-loc_acc_fwd * 0.0060, -0.048, 0.048)
		var wpn_omega: float = 7.8
		var wpn_zeta: float = 0.68
		match hero_id:
			"crag_forge":
				wpn_omega = 5.5
				wpn_zeta = 0.62
			"rime_court":
				wpn_omega = 7.2
				wpn_zeta = 0.78
			"night_veil":
				wpn_omega = 9.5
				wpn_zeta = 0.65
			"cinder_pact":
				wpn_omega = 7.8
				wpn_zeta = 0.68
		var sp_wx: Vector2 = _spring_step(_wpn_lag_x, _wpn_lag_vx, wpn_tgt_x, wpn_omega / TAU, wpn_zeta, delta)
		_wpn_lag_x = clampf(sp_wx.x, -0.050, 0.050)
		_wpn_lag_vx = sp_wx.y
		var sp_wz: Vector2 = _spring_step(_wpn_lag_z, _wpn_lag_vz, wpn_tgt_z, wpn_omega / TAU, wpn_zeta, delta)
		_wpn_lag_z = clampf(sp_wz.x, -0.050, 0.050)
		_wpn_lag_vz = sp_wz.y
	var combat_whip: float = 0.80 if (attack_timer > 0.0 or kick_timer > 0.0) else 0.0
	var ms_cloak_drive: float = _momentum_stride_smooth * clampf((loc_fwd_n - 0.30) / 0.50, 0.0, 1.0)
	var fwd_billow: float = 0.72 if (dash_timer > 0.0 or jump_timer > 0.0 or not _grounded_3d) else maxf(maxf(0.0, loc_fwd_n) * 0.92 + absf(loc_lat_n) * 0.34, combat_whip)
	var back_settle: float = clampf(-loc_fwd_n, 0.0, 1.0)
	var brake_whip_deg: float = clampf(loc_acc_fwd * 1.15, -14.0, 10.0)
	var cape_idle_draft: float = sin(anim_time * 1.15 + _personality_seed) * 0.65 + sin(anim_time * 1.87 + _personality_seed * 1.7) * 0.35
	var cape_move_wave: float = sin(anim_time * 8.5 + _personality_seed)
	var cape_osc: float = cape_move_wave * (3.0 + fwd_billow * 4.8 + ms_cloak_drive * 1.8) if (fwd_billow > 0.15 or back_settle > 0.15) else (cape_idle_draft * 1.45)
	var cape_deg: float = clampf(
		4.4 + fwd_billow * 27.5 + ms_cloak_drive * 7.5 - back_settle * 3.4 + brake_whip_deg + maxf(0.0, _land_drop) * 16.0 + _last_breath_val * 1.4
		+ cape_osc,
		0.0, 50.0
	)
	var sp_cape: Vector2 = _spring_step(_cloak_pitch, _cloak_vel, deg_to_rad(cape_deg), 4.2, 0.62, delta)
	_cloak_pitch = clampf(sp_cape.x, 0.0, deg_to_rad(52.0))
	_cloak_vel = sp_cape.y
	var lat_sweep_rad: float = clampf(deg_to_rad(_bank_roll * 1.35) - loc_lat_n * 0.18 - loc_acc_lat * 0.018, -0.44, 0.44)
	if is_instance_valid(cape_pivot):
		cape_pivot.rotation.x = _cloak_pitch
		cape_pivot.rotation.z = lerpf(cape_pivot.rotation.z, lat_sweep_rad, clampf(delta * 10.5, 0.0, 1.0))
	if is_instance_valid(hair_pivot):
		var hair_osc: float = sin(anim_time * 10.0 + _personality_seed + 0.7) * (3.0 + fwd_billow * 5.5 + ms_cloak_drive * 1.5) if fwd_billow > 0.15 else (cape_idle_draft * 1.35)
		var h_deg: float = clampf(
			3.4 + fwd_billow * 29.0 + ms_cloak_drive * 6.0 - back_settle * 2.6 + brake_whip_deg * 0.85
			+ hair_osc,
			0.0, 48.0
		)
		hair_pivot.rotation.x = lerpf(hair_pivot.rotation.x, deg_to_rad(h_deg), clampf(delta * 12.0, 0.0, 1.0))
		hair_pivot.rotation.z = lerpf(hair_pivot.rotation.z, lat_sweep_rad * 0.65 + (sin(anim_time * 7.8 + _personality_seed) * 0.11 if fwd_billow > 0.15 else cape_idle_draft * 0.018), clampf(delta * 11.0, 0.0, 1.0))
	if is_instance_valid(lantern_pivot):
		var moving_lan: bool = maxf(fwd_billow, back_settle) > 0.15
		var sway_amp: float = (0.035 + maxf(fwd_billow, back_settle) * 0.19) if moving_lan else 0.016
		var lan_z: float = (sin(anim_time * 9.2 + _personality_seed) if moving_lan else cape_idle_draft) * sway_amp + lat_sweep_rad * 0.85
		var lan_x: float = clampf(loc_fwd_n * 0.22 + ms_cloak_drive * 0.05 + loc_acc_fwd * 0.025, -0.26, 0.30)
		lantern_pivot.rotation.z = lerpf(lantern_pivot.rotation.z, lan_z, clampf(delta * 11.0, 0.0, 1.0))
		lantern_pivot.rotation.x = lerpf(lantern_pivot.rotation.x, lan_x, clampf(delta * 11.0, 0.0, 1.0))

	if glb_anim_player != null:
		# Reset 3-hit combo step smoothly if player pauses > 1.25s between strikes
		if _combo_reset_timer > 0.0:
			_combo_reset_timer = maxf(0.0, _combo_reset_timer - delta)
			if _combo_reset_timer <= 0.0:
				_attack_combo_step = 0
		if _turn_pivot_cd > 0.0:
			_turn_pivot_cd = maxf(0.0, _turn_pivot_cd - delta)
		if _motion_matcher != null and _motion_matcher.is_micro_stepping:
			_turn_pivot_cd = maxf(_turn_pivot_cd, 0.35)
		if _hitstop_timer > 0.0:
			_hitstop_timer = maxf(0.0, _hitstop_timer - delta)

		# Decay public backward-compatible timers cleanly
		attack_timer = maxf(0.0, attack_timer - delta)
		kick_timer = maxf(0.0, kick_timer - delta)
		dash_timer = maxf(0.0, dash_timer - delta)
		throw_timer = maxf(0.0, throw_timer - delta)
		interact_timer = maxf(0.0, interact_timer - delta)
		cast_timer = maxf(0.0, cast_timer - delta)
		hit_timer = maxf(0.0, hit_timer - delta)
		jump_timer = maxf(0.0, jump_timer - delta)

		var full_body_busy: bool = false
		var base_dt: float = delta
		var upper_dt: float = 0.0
		_work_idle_active = false
		var work_idle_allowed: bool = (
			_work_idle_clip != ""
			and glb_anim_player.has_animation(_work_idle_clip)
			and not showcase_spin
			and _vitality_ratio > 0.001
			and _doll_readiness <= 0.05
			and attack_timer <= 0.0 and kick_timer <= 0.0 and dash_timer <= 0.0
			and throw_timer <= 0.0 and interact_timer <= 0.0 and cast_timer <= 0.0
			and hit_timer <= 0.0 and jump_timer <= 0.0
			and _full_action_clip == "" and _upper_clip_name == "" and not _windup_active
		)

		# 0) Bespoke Foundry Action Override (flume slide/vault, zipline hang, wheel crank, armor-shatter roar)
		if _foundry_action_clip != "":
			if not glb_anim_player.has_animation(_foundry_action_clip):
				clear_foundry_action()
			else:
				var f_step: float = 0.0 if _hitstop_timer > 0.0 else delta
				_foundry_action_elapsed += f_step
				if _foundry_action_hold_sec > 0.0 and _foundry_action_elapsed >= _foundry_action_hold_sec:
					clear_foundry_action()
				else:
					full_body_busy = true
					glb_anim_player.speed_scale = 1.0
					if glb_anim_player.current_animation != _foundry_action_clip:
						glb_anim_player.play(_foundry_action_clip, 0.08)
					if not _foundry_action_is_loop and _foundry_action_clip_len > 0.01:
						var cur_p: float = glb_anim_player.current_animation_position
						var max_p: float = maxf(0.0, _foundry_action_clip_len - 0.0005)
						base_dt = maxf(0.0, minf(f_step, max_p - cur_p))
					else:
						base_dt = f_step
					_last_glb_anim = _foundry_action_clip

		if _aaa_lib_mounted:
			# 1) Full-Body Committed Action Track (full non-amputated arc with cancelable recovery tail!)
			if not full_body_busy and _full_action_clip != "":
				var u_full: float = clampf(_full_action_elapsed / maxf(0.08, _full_action_duration), 0.0, 1.0)
				var warp_f: float = _eval_combat_speed_warp(u_full, _full_action_weight) if (not _full_action_clip.contains("Turn_") and not _full_action_clip.contains("Jump_") and not _full_action_clip.contains("Dodge_")) else 1.25
				var step_dt: float = 0.0 if _hitstop_timer > 0.0 else (delta * warp_f)
				_full_action_elapsed += step_dt
				base_dt = step_dt
				var can_cancel: bool = (_full_action_elapsed >= _full_action_cancel_t) and (raw_spd > 28.0) and dash_timer <= 0.0 and jump_timer <= 0.0
				if _full_action_elapsed >= _full_action_duration or can_cancel:
					_full_action_clip = ""
					_full_action_elapsed = 0.0
					_full_action_duration = 0.0
					_last_glb_anim = ""
				else:
					full_body_busy = true
					glb_anim_player.speed_scale = 1.0

			# 2) Enemy Telegraphed Windup Posture (Marksman Aim / Zealot Channel / Shield Brace / Brute Heavy Backswing!)
			if not full_body_busy and _windup_active:
				_windup_timer = maxf(0.0, _windup_timer - delta)
				if _windup_timer <= 0.0:
					_windup_active = false
				else:
					full_body_busy = true
					var w_clip: String = "aaa_v2/Enemy_Light_Windup" if _resolve_action_key("aaa_v2/Enemy_Light_Windup") != "" else "aaa/Enemy_Windup_Heavy"
					var w_spd: float = 0.92
					var w_blend: float = 0.12
					if _windup_kind == "HEAVY_CHARGE":
						if archetype == "BOSS" and _resolve_action_key("aaa_v2/Kael_Heavy_Slam_Windup") != "":
							w_clip = "aaa_v2/Kael_Heavy_Slam_Windup"
						elif (hero_id == "crag_forge" or hero_style == "2H") and _resolve_action_key("aaa_v2/Hero_Heavy_Slam_Charge") != "":
							w_clip = "aaa_v2/Hero_Heavy_Slam_Charge"
						else:
							w_clip = "aaa/Enemy_Windup_Heavy"
						w_spd = 0.55
						w_blend = 0.10
					elif _windup_kind == "HEAVY_SLAM":
						if archetype == "BOSS" and _resolve_action_key("aaa_v2/Kael_Heavy_Slam_Windup") != "":
							w_clip = "aaa_v2/Kael_Heavy_Slam_Windup"
						else:
							w_clip = "aaa/Enemy_Windup_Heavy"
						w_spd = 0.72
						w_blend = 0.10
					elif _windup_kind == "MARKSMAN_SHOT":
						w_clip = "aaa/Ranged_Aim"
					elif _windup_kind in ["ZEALOT_ARC", "ZEALOT_PYRE"]:
						w_clip = "aaa/Spell_Channel"
					elif _windup_kind == "SHIELD_BASH":
						w_clip = "aaa/Enemy_Windup_Bash"
					_play_glb_anim_if_exists([w_clip, "aaa/Enemy_Windup_Heavy", "blocking", "idle"], w_spd, w_blend)

			# 3) Turn-in-Place Foot Pivot (for sharp >85 deg turns on Motion-Foundation heroes so casual aim stays on Standing Aim-Step IK!)
			var hero_uses_ik_turn: bool = (archetype == "HERO" and _motion_matcher != null and _motion_matcher.active and _ik_solver != null)
			var turn_piv_thresh: float = deg_to_rad(85.0) if hero_uses_ik_turn else deg_to_rad(56.0)
			if not full_body_busy and not is_moving_now and not showcase_spin and _turn_pivot_timer <= 0.0 and _turn_pivot_cd <= 0.0:
				var yaw_err: float = wrapf(target_yaw - current_yaw, -PI, PI)
				if absf(yaw_err) > turn_piv_thresh:
					_turn_pivot_dir = 1 if yaw_err > 0.0 else -1
					_turn_pivot_timer = 0.34
					_turn_pivot_cd = 0.50
					_turn_pivot_just_started = true
					_play_glb_anim_if_exists(["aaa/Turn_Left_90" if _turn_pivot_dir > 0 else "aaa/Turn_Right_90"], 1.15, 0.08)
			var in_turn_pivot: bool = false
			if not full_body_busy and _turn_pivot_timer > 0.0:
				_turn_pivot_timer = maxf(0.0, _turn_pivot_timer - delta)
				if is_moving_now:
					_turn_pivot_timer = 0.0
					_turn_pivot_just_started = false
				else:
					full_body_busy = true
					in_turn_pivot = true

			# 4) Lower-Body Base Locomotion / Airborne Jump Loop / Braced Guard / Realistic Calm Adult Idle!
			if not full_body_busy:
				if not _grounded_3d and not showcase_spin:
					full_body_busy = true
					_was_idle_frame = true
					_is_sprinting_gait = false
					_play_glb_anim_if_exists(["aaa/Jump_Air_Human", "aaa/Jump_Start_Human", "jump_idle", "jump"], 1.05, 0.08)
				else:
					var mdb_drives_loco: bool = (_motion_matcher != null and _motion_matcher.active and not is_braced)
					if is_moving_now:
						walk_timer = maxf(0.0, walk_timer - delta)
						if not mdb_drives_loco:
							var loco_pick: Array = _pick_locomotion_anim_and_speed(move_ratio)
							var start_phase: float = 0.0
							var loco_blend: float = 0.22
							if _was_idle_frame:
								if _step_pause_t < 2.2:
									_step_foot_alt = not _step_foot_alt
								else:
									_step_foot_alt = false
								start_phase = 0.50 if (_step_foot_alt and not _is_sprinting_gait) else 0.0
								loco_blend = 0.24
								_was_idle_frame = false
								_step_pause_t = 0.0
							_play_glb_anim_if_exists(loco_pick[0] as Array, float(loco_pick[1]), loco_blend, start_phase)
						else:
							_was_idle_frame = false
							_step_pause_t = 0.0
					elif is_braced:
						_was_idle_frame = true
						var brace_clip: String = "aaa_v2/Hero_Parry_Brace" if ((hero_id == "crag_forge" or hero_style == "2H") and _resolve_action_key("aaa_v2/Hero_Parry_Brace") != "") else "aaa/Enemy_Windup_Bash"
						_play_glb_anim_if_exists([brace_clip, "aaa/Enemy_Windup_Bash", "blocking", "block", "guard"], 0.95, 0.12)
					else:
						var stop_blend: float = 0.24 if _is_sprinting_gait else 0.26
						_was_idle_frame = true
						_step_pause_t = minf(10.0, _step_pause_t + delta)
						if work_idle_allowed:
							_work_idle_active = true
							_play_glb_anim_if_exists([_work_idle_clip], 1.0, stop_blend)
						elif not mdb_drives_loco:
							_play_glb_anim_if_exists(_pick_idle_candidates(), 0.88, stop_blend)

			# 5) Upper-Body Layered Action Track (seamless Flask Throw, Bellows Blast, Staff Lance, Stasis, Quick Dirks, Hit Flinch while moving!)
			if _upper_clip_name != "" and _upper_anim_player != null:
				var u_up: float = clampf(_upper_elapsed / maxf(0.08, _upper_duration), 0.0, 1.0)
				var warp_u: float = _eval_combat_speed_warp(u_up, _upper_weight_class) if not _upper_clip_name.contains("Hit_") else 1.15
				upper_dt = 0.0 if _hitstop_timer > 0.0 else (delta * warp_u)
				_upper_elapsed += upper_dt
				if _upper_elapsed >= _upper_duration:
					_upper_clip_name = ""
					_upper_blend_w = maxf(0.0, _upper_blend_w - delta * 12.0)
				else:
					var fade_in: float = clampf(_upper_elapsed / 0.055, 0.0, 1.0)
					var fade_out: float = clampf((_upper_duration - _upper_elapsed) / 0.11, 0.0, 1.0)
					_upper_blend_w = minf(fade_in, fade_out)
			else:
				_upper_blend_w = maxf(0.0, _upper_blend_w - delta * 12.0)
		elif not full_body_busy:
			# Legacy KayKit fallback when humanoid_aaa_anims.glb is absent
			if hit_timer > 0.0:
				full_body_busy = true
				_play_glb_anim_if_exists(["hit_a", "hit_b", "hit"], 1.25, 0.06)
			elif dash_timer > 0.0:
				full_body_busy = true
				_play_glb_anim_if_exists(["dodge_forward", "jump_full_short", "jump_start", "jump"], 1.45, 0.06)
			elif kick_timer > 0.0:
				full_body_busy = true
				_play_glb_anim_if_exists(["unarmed_melee_attack_kick", "kick", "1h_melee_attack_stab", "attack"], 1.40, 0.06)
			elif jump_timer > 0.0:
				full_body_busy = true
				_play_glb_anim_if_exists(["jump_full_short", "jump_start", "jump"], 1.25, 0.08)
			elif attack_timer > 0.0:
				full_body_busy = true
				_play_glb_anim_if_exists(_get_attack_candidates(), 1.38, 0.06)
			elif cast_timer > 0.0:
				full_body_busy = true
				_play_glb_anim_if_exists(["spellcast_shoot", "spellcast_raise", "spellcast", "cheer"], 1.25, 0.08)
			elif throw_timer > 0.0:
				full_body_busy = true
				_play_glb_anim_if_exists(["throw", "spellcast_shoot", "interact"], 1.35, 0.07)
			elif interact_timer > 0.0:
				full_body_busy = true
				_play_glb_anim_if_exists(["interact", "pickup", "use_item"], 1.30, 0.10)
			elif is_moving_now:
				walk_timer = maxf(0.0, walk_timer - delta)
				var loco_pick2: Array = _pick_locomotion_anim_and_speed(move_ratio)
				_play_glb_anim_if_exists(loco_pick2[0] as Array, float(loco_pick2[1]), 0.24, 0.0)
			elif is_braced:
				_play_glb_anim_if_exists(["blocking", "block", "guard", "idle"], 1.0, 0.16)
			elif work_idle_allowed:
				_work_idle_active = true
				_play_glb_anim_if_exists([_work_idle_clip], 1.0, 0.22)
			else:
				_play_glb_anim_if_exists(_pick_idle_candidates(), 0.90, 0.26)

		if full_body_busy:
			_was_idle_frame = true
			_is_sprinting_gait = false

		# 1) Undo prior frame's procedural bone offsets, then drive Base Pose via 4-Pillar Motion Matching OR bespoke Combat/Windup AnimationPlayer!
		_undo_living_motion()
		var mf_t0: int = Time.get_ticks_usec()
		var use_motion_foundation: bool = (_aaa_lib_mounted and _motion_matcher != null and _motion_matcher.active and glb_skeleton != null and not is_braced)
		var motion_matched_base: bool = false
		var cur_stride_scale: float = 1.0
		var inv_max_spd: float = 1.0 / maxf(_loco_max_spd, 60.0)
		var mocap_vel_xz: Vector2 = (_loco_vel * inv_max_spd) * MOCAP_MAX_RUN_M_S if _has_loco_feed else (Vector2(sin(current_yaw), cos(current_yaw)) * (MOCAP_MAX_RUN_M_S * 0.65) if walk_timer > 0.0 else Vector2.ZERO)
		var mocap_des_xz: Vector2 = (_desired_loco_vel * inv_max_spd) * MOCAP_MAX_RUN_M_S if _has_desired_vel else mocap_vel_xz
		# True 3D arena ground speed (TILE_3D / TILE_SIZE = 2.0 / 48.0 m/px) & live rig height scale -> 1:1 foot-to-stone push-off!
		var true_world_m_s: float = (_loco_vel.length() * (2.0 / 48.0)) if _has_loco_feed else (3.5 if walk_timer > 0.0 else 0.0)
		var rig_scale_y: float = glb_skeleton.global_transform.basis.get_scale().y if (glb_skeleton != null and glb_skeleton.is_inside_tree()) else 1.16

		var in_standing_pivot: bool = (_aaa_lib_mounted and _turn_pivot_timer > 0.0 and not is_moving_now and _full_action_clip == "" and not _windup_active)
		var combat_busy_real: bool = full_body_busy and not in_standing_pivot
		if combat_busy_real:
			_was_full_body_busy = true
			_combat_exit_blend = 0.0
		else:
			if _was_full_body_busy:
				_was_full_body_busy = false
				_combat_exit_blend = 0.0
			_combat_exit_blend = minf(1.0, _combat_exit_blend + delta / 0.14)

		if use_motion_foundation and not full_body_busy and not _work_idle_active:
			motion_matched_base = _motion_matcher.update_and_apply(
				glb_skeleton, _core_bone_indices, delta,
				mocap_vel_xz, mocap_des_xz, current_yaw, target_yaw,
				_vitality_ratio, _surface_kind, _lod_tier, true_world_m_s, rig_scale_y,
				_loco_move_hold_t, _loco_is_creep_tap
			)
			if motion_matched_base:
				_last_glb_anim = "mdb/%s" % MotionDatabase.STYLE_NAMES[_motion_matcher.active_style]
		else:
			glb_anim_player.advance(base_dt)
			if use_motion_foundation:
				if in_standing_pivot:
					# Zero-snap C1 inertialized entry into Turn_Left_90 / Turn_Right_90 pivots!
					_motion_matcher.inertialize_external_skeleton_pose(glb_skeleton, _core_bone_indices, delta, _turn_pivot_just_started, 0.095)
					_turn_pivot_just_started = false
				else:
					_motion_matcher.notify_external_combat_active(glb_skeleton, _core_bone_indices, delta)

		# Standing pivots inertialize from Motion Matching and keep MM-consistent additive layers
		# (no legacy stance offsets popping in on the pivot's first frame).
		_motion_foundation_used_frame = motion_matched_base or (in_standing_pivot and use_motion_foundation)

		# 2) Seamless Dual-Layer Upper/Lower Body Split Blending (allows Motion-Matched striding/strafing during throws, casts & fast slashes!)
		if _upper_blend_w > 0.005 and _upper_anim_player != null and _upper_clip_name != "" and glb_skeleton != null:
			var lower_rots: Dictionary = {}
			var lower_pos: Dictionary = {}
			for lb in _lower_bone_indices:
				lower_rots[lb] = glb_skeleton.get_bone_pose_rotation(lb)
				if lb == glb_hips_bone:
					lower_pos[lb] = glb_skeleton.get_bone_pose_position(lb)
			var base_upper_rots: Dictionary = {}
			if _upper_blend_w < 0.99:
				for ub in _upper_bone_indices:
					base_upper_rots[ub] = glb_skeleton.get_bone_pose_rotation(ub)
			_upper_anim_player.advance(upper_dt)
			# Blend 25% of upper-body hip twist into lower hips so throws/slashes feel hip-driven even while striding!
			var upper_hips_q: Quaternion = glb_skeleton.get_bone_pose_rotation(glb_hips_bone) if glb_hips_bone >= 0 else Quaternion.IDENTITY
			for lb in _lower_bone_indices:
				if lb == glb_hips_bone:
					var base_hq: Quaternion = lower_rots[lb] as Quaternion
					glb_skeleton.set_bone_pose_rotation(lb, base_hq.slerp(upper_hips_q, 0.24 * _upper_blend_w).normalized())
					glb_skeleton.set_bone_pose_position(lb, lower_pos[lb] as Vector3)
				else:
					glb_skeleton.set_bone_pose_rotation(lb, lower_rots[lb] as Quaternion)
			if _upper_blend_w < 0.99:
				for ub in _upper_bone_indices:
					var bq: Quaternion = base_upper_rots[ub] as Quaternion
					var uq: Quaternion = glb_skeleton.get_bone_pose_rotation(ub)
					glb_skeleton.set_bone_pose_rotation(ub, bq.slerp(uq, _upper_blend_w).normalized())

		# 3) Locomotion Orientation Warping & Stride Warping (matches legs 1:1 to exact analog path while torso aims!)
		var s_y: float = sin(current_yaw)
		var c_y: float = cos(current_yaw)
		var local_vel_xz := Vector2(mocap_vel_xz.x * c_y - mocap_vel_xz.y * s_y, mocap_vel_xz.x * s_y + mocap_vel_xz.y * c_y)
		if motion_matched_base and _loco_warper != null:
			var clip_eff_spd: float = _motion_matcher.last_root_vel_local.z * rig_scale_y * _motion_matcher.last_playback_rate
			cur_stride_scale = _loco_warper.apply_orientation_warp(
				glb_skeleton, glb_hips_bone, glb_spine_bone, glb_chest_bone, glb_head_bone,
				local_vel_xz, _motion_matcher.last_root_vel_local, delta, is_moving_now and not showcase_spin,
				true_world_m_s, clip_eff_spd, hero_id
			)

		# 4) Legacy silhouette proportions (preserved 100% — bone scales never overwritten!)
		_apply_gender_bone_silhouette()
		# 4b) Heroic Contrapposto Stance & Weapon-Aware Arm Carry (preserved smoothly during standing pivots too!)
		if motion_matched_base or in_standing_pivot:
			_apply_hero_weapon_carry_poise(0.0 if in_standing_pivot else move_ratio, full_body_busy and not in_standing_pivot, _upper_blend_w > 0.05)
		# 5) 4-Stage Anatomical Breathing Wave, Exertion, Landing Compression & Impact Recoil!
		_apply_living_motion(delta, move_ratio, (full_body_busy and not in_standing_pivot) or _work_idle_active)
		if _ledge_teeter_blend > 0.002:
			_apply_ledge_teeter()

		# 5b) Sprint-Brake & 180-deg Hairpin Cut Scuff/Weight Detection (exact lead-boot dust + hip drop + chest pitch-back!)
		var root_w_pos: Vector3 = _world_pos_3d if _has_world_pos_3d else (rig_root.global_position if is_instance_valid(rig_root) else Vector3.ZERO)
		if _brake_scuff_cd > 0.0:
			_brake_scuff_cd = maxf(0.0, _brake_scuff_cd - delta)
		if motion_matched_base and _lod_tier == 0 and _grounded_3d and dash_timer <= 0.0 and jump_timer <= 0.0 and _brake_scuff_cd <= 0.0:
			var hard_stop: bool = (_move_sustained_t >= 0.24 and _prev_loco_speed > 110.0 and (raw_spd < 48.0 or (_has_desired_vel and _desired_loco_vel.length() < 35.0)))
			var hairpin_cut: bool = (_loco_speed > 105.0 and _has_desired_vel and _desired_loco_vel.length() > 80.0 and _loco_vel.length() > 60.0 and _desired_loco_vel.normalized().dot(_loco_vel.normalized()) < -0.42)
			if hard_stop or hairpin_cut:
				_brake_scuff_cd = 0.36
				if _ik_solver != null:
					_ik_solver.trigger_brake_dip(-0.82 if hairpin_cut else -0.68)
				if _phys_springs != null:
					_phys_springs.trigger_brake_impulse(local_vel_xz, 1.15 if hairpin_cut else 0.95)
				var lead_w: Vector3 = root_w_pos
				if glb_skeleton != null and glb_skeleton.is_inside_tree() and glb_foot_l_bone >= 0 and glb_foot_r_bone >= 0:
					var fl_p: Vector3 = glb_skeleton.get_bone_global_pose(glb_foot_l_bone).origin
					var fr_p: Vector3 = glb_skeleton.get_bone_global_pose(glb_foot_r_bone).origin
					lead_w = glb_skeleton.global_transform * (fl_p if fl_p.z >= fr_p.z else fr_p)
					lead_w.y = root_w_pos.y
				_pending_scuff_events.append({"world_pos": lead_w, "is_cut": hairpin_cut, "speed": _loco_speed})

		# 6) Active Physical PD-Spring Dynamics (Accel CoM Lean, Head Horizon Stab, Proximal->Distal Wave, Chasm Teeter, Ice Wobble, Ramp Slope Posture!)
		if use_motion_foundation and _phys_springs != null and _lod_tier < 2:
			if _terrain_sampler.is_valid() and _lod_tier == 0:
				var ct_info: Dictionary = _terrain_sampler.call(Vector2(root_w_pos.x, root_w_pos.z))
				_last_near_chasm = bool(ct_info.get("near_chasm", false))
				_last_chasm_dir_w = ct_info.get("chasm_dir", Vector2.ZERO) as Vector2
				var tn_v: Variant = ct_info.get("normal", Vector3.UP)
				if tn_v is Vector3 and (tn_v as Vector3).length_squared() > 0.01:
					_last_terrain_normal = (tn_v as Vector3).normalized()
				else:
					_last_terrain_normal = Vector3.UP
			else:
				_last_terrain_normal = Vector3.UP
			var acc_w: Vector2 = _motion_matcher.predictor.smoothed_world_accel_xz
			var local_acc_xz := Vector2(acc_w.x * c_y - acc_w.y * s_y, acc_w.x * s_y + acc_w.y * c_y)
			var chasm_loc := Vector2(_last_chasm_dir_w.x * c_y - _last_chasm_dir_w.y * s_y, _last_chasm_dir_w.x * s_y + _last_chasm_dir_w.y * c_y)
			var aim_diff: float = 0.0
			if _loco_aim.length_squared() > 0.01 and not showcase_spin:
				aim_diff = wrapf(atan2(_loco_aim.x, _loco_aim.y) - current_yaw, -PI, PI)
			var is_micro_step_now: bool = (_motion_matcher != null and _motion_matcher.is_micro_stepping)
			_phys_springs.step_and_apply(
				glb_skeleton, delta, local_vel_xz, local_acc_xz, _yaw_vel, aim_diff,
				_surface_kind, _last_near_chasm, chasm_loc, combat_busy_real or _work_idle_active, _upper_blend_w > 0.05, _lod_tier,
				_last_terrain_normal, current_yaw, is_micro_step_now
			)

		# 7) World-Space Foot-Lock, Pelvis Drop, Analytical 2-Bone 6-Riser Ramp Leg IK, Standing Aim-Steps & Exact Heel-Strike Signals!
		var used_analytical_foot_ik: bool = false
		if use_motion_foundation and _ik_solver != null and _lod_tier <= 1 and is_instance_valid(glb_model_inst):
			var foundry_air_clip: bool = (_foundry_action_clip == "aaa/Zipline_Hang" or _foundry_action_clip == "aaa/Flume_Catch_Vault" or _foundry_action_clip == "aaa/Flume_Slide")
			var is_airborne: bool = (jump_timer > 0.0 or dash_timer > 0.0 or not _grounded_3d or foundry_air_clip)
			if not is_airborne:
				glb_model_inst.position.y = 0.0
				var contacts_now: PackedByteArray = _motion_matcher.last_contacts if motion_matched_base else PackedByteArray([1, 1, 1, 1])
				var loc_move_dir: Vector2 = local_vel_xz.normalized() if local_vel_xz.length_squared() > 0.04 else Vector2.ZERO
				var stop_settling: bool = (_motion_matcher != null and _motion_matcher.stop_settle_timer > 0.0)
				var is_micro_step_ik: bool = (_motion_matcher != null and _motion_matcher.is_micro_stepping and not showcase_spin and _lod_tier == 0)
				var is_standing_idle: bool = (_motion_matcher != null and _motion_matcher.idle_locked and not stop_settling and not is_moving_now)
				var enable_foot_lock: bool = motion_matched_base and not showcase_spin and _lod_tier == 0 and (not _motion_matcher.idle_locked or stop_settling)
				var world_vel_3d_xz: Vector2 = (_loco_vel * (2.0 / 48.0)) if _has_loco_feed else Vector2.ZERO
				var pref_lead_foot: int = _motion_matcher.next_creep_foot if _motion_matcher != null else 0
				_ik_solver.solve_feet_and_ramps(
					glb_skeleton, contacts_now, _terrain_sampler, root_w_pos,
					cur_stride_scale if motion_matched_base else 1.0,
					true, enable_foot_lock, delta,
					loc_move_dir, hero_gender == "FEMALE",
					is_standing_idle and not showcase_spin and _lod_tier == 0,
					stop_settling,
					is_micro_step_ik,
					pref_lead_foot,
					world_vel_3d_xz
				)
				used_analytical_foot_ik = true
				for fe in _ik_solver.pending_foot_events:
					_pending_foot_events.append(fe)
					foot_planted.emit(int(fe["side"]), fe["world_pos"] as Vector3, float(fe["impact_speed"]))
		if not used_analytical_foot_ik:
			_update_foot_grounding(delta)

		# 8) Two-Handed Forge Maul Grip: Analytical 2-Bone Bilateral Cross-Body Carry + 2nd-Order Inertia + Offhand IK + Haft Alignment!
		if hero_style == "2H":
			if use_motion_foundation and _ik_solver != null and is_instance_valid(_wpn_2h_grip_socket):
				var foundry_free_hands: bool = (_foundry_action_clip != "" and _foundry_action_clip != "aaa/Flume_Slide")
				var grip_on: bool = (interact_timer <= 0.0 and throw_timer <= 0.0 and not foundry_free_hands and not _work_idle_active and _ledge_teeter_blend < 0.05)
				_ik_solver.solve_two_hand_offhand_grip(glb_skeleton, _wpn_2h_grip_socket, grip_on, delta, motion_matched_base or in_standing_pivot)
				if grip_on and (motion_matched_base or in_standing_pivot) and not combat_busy_real and _upper_blend_w <= 0.05 and (absf(_wpn_lag_x) > 0.0005 or absf(_wpn_lag_z) > 0.0005):
					var ex2_u: float = clampf(_combat_exit_blend, 0.0, 1.0)
					var ex2_w: float = ex2_u * ex2_u * (3.0 - 2.0 * ex2_u)
					if ex2_w > 0.01 and glb_arm_r_bone >= 0 and glb_forearm_r_bone >= 0 and glb_hand_r_bone >= 0 and glb_arm_l_bone >= 0 and glb_forearm_l_bone >= 0 and glb_hand_l_bone >= 0:
						var off_r := Vector3(clampf(_wpn_lag_x, -0.045, 0.025), -absf(_wpn_lag_z) * 0.22, clampf(_wpn_lag_z, -0.028, 0.048)) * ex2_w
						var off_l := Vector3(clampf(_wpn_lag_x * 1.15, -0.032, 0.050), -_wpn_lag_z * 0.24, clampf(_wpn_lag_z * 1.15, -0.028, 0.052)) * ex2_w
						var cur_hr: Vector3 = glb_skeleton.get_bone_global_pose(glb_hand_r_bone).origin
						var cur_hl: Vector3 = glb_skeleton.get_bone_global_pose(glb_hand_l_bone).origin
						MotionKernel.solve_two_bone_ik_skeleton(glb_skeleton, glb_arm_r_bone, glb_forearm_r_bone, glb_hand_r_bone, cur_hr + off_r, Vector3(-0.85, -0.45, -0.35), 0.85 * ex2_w, 0.992)
						MotionKernel.solve_two_bone_ik_skeleton(glb_skeleton, glb_arm_l_bone, glb_forearm_l_bone, glb_hand_l_bone, cur_hl + off_l, Vector3(0.85, -0.35, -0.35), 0.92 * ex2_w, 0.994)
				_update_two_hand_weapon_grip(delta)
			else:
				_update_two_hand_weapon_grip(delta)

		_motion_cpu_us = Time.get_ticks_usec() - mf_t0
		return

	if pelvis == null:
		return
	if kick_timer > 0.0:
		kick_timer = maxf(0.0, kick_timer - delta)
		var kp: float = sin((1.0 - kick_timer / 0.34) * PI)
		right_leg.rotation.x = -1.45 * kp
		torso.rotation.x = -0.25 * kp
		pelvis.position.y = 0.54 + kp * 0.07
		cape.rotation.x = 0.48 + kp * 0.45
	elif dash_timer > 0.0:
		dash_timer = maxf(0.0, dash_timer - delta)
		var dp: float = sin((1.0 - dash_timer / 0.24) * PI)
		torso.rotation.x = 0.45 * dp
		pelvis.position.y = 0.54 + dp * 0.12
		cape.rotation.x = 0.85 * dp
	elif attack_timer > 0.0:
		attack_timer = maxf(0.0, attack_timer - delta)
		var p: float = 1.0 - (attack_timer / 0.30)
		var swing: float = sin(p * PI)
		torso.rotation.y = lerpf(-0.45, 0.65, p) * swing
		right_arm.rotation.x = lerpf(-1.6, 1.15, p)
		right_arm.rotation.y = lerpf(0.4, -0.5, p)
		left_arm.rotation.x = -0.35 * swing
		pelvis.position.y = 0.54 + swing * 0.05
		cape.rotation.x = 0.35 + swing * 0.45
	elif cast_timer > 0.0 or throw_timer > 0.0 or interact_timer > 0.0:
		cast_timer = maxf(0.0, cast_timer - delta)
		throw_timer = maxf(0.0, throw_timer - delta)
		interact_timer = maxf(0.0, interact_timer - delta)
		var p: float = sin(anim_time * 12.0) * 0.5 + 0.5
		right_arm.rotation.x = -1.55 * p
		left_arm.rotation.x = -1.15 * p
		torso.rotation.x = -0.12 * p
		pelvis.position.y = 0.54 + p * 0.06
	elif walk_timer > 0.0:
		walk_timer = maxf(0.0, walk_timer - delta)
		var stride: float = sin(anim_time * 22.0)
		var bounce: float = absf(cos(anim_time * 22.0))
		left_leg.rotation.x = stride * 0.78
		right_leg.rotation.x = -stride * 0.78
		right_arm.rotation.x = stride * 0.48 - 0.15
		left_arm.rotation.x = -stride * 0.48
		torso.rotation.y = -stride * 0.18
		torso.rotation.x = 0.12
		pelvis.position.y = 0.54 + bounce * 0.06
		cape.rotation.x = 0.45 + bounce * 0.25
	else:
		var breath: float = sin(anim_time * 3.0)
		left_leg.rotation.x = lerpf(left_leg.rotation.x, 0.0, delta * 12.0)
		right_leg.rotation.x = lerpf(right_leg.rotation.x, 0.0, delta * 12.0)
		torso.rotation.y = lerpf(torso.rotation.y, 0.28 if is_braced else 0.0, delta * 10.0)
		torso.rotation.x = lerpf(torso.rotation.x, 0.08 if is_braced else 0.0, delta * 10.0)
		pelvis.position.y = 0.54 + breath * 0.02
		cape.rotation.x = 0.14 + sin(anim_time * 2.4) * 0.08
		if is_braced:
			left_arm.rotation.x = lerpf(left_arm.rotation.x, -0.85, delta * 12.0)
			left_arm.rotation.y = lerpf(left_arm.rotation.y, 0.55, delta * 12.0)
			right_arm.rotation.x = lerpf(right_arm.rotation.x, -0.45, delta * 12.0)
		else:
			left_arm.rotation.x = lerpf(left_arm.rotation.x, breath * 0.06, delta * 10.0)
			left_arm.rotation.y = lerpf(left_arm.rotation.y, 0.0, delta * 10.0)
			right_arm.rotation.x = lerpf(right_arm.rotation.x, -0.20 - breath * 0.07, delta * 10.0)
			right_arm.rotation.y = lerpf(right_arm.rotation.y, 0.0, delta * 10.0)
	if _ledge_teeter_blend > 0.002:
		var tw: float = _ledge_teeter_blend * _ledge_teeter_blend * (3.0 - 2.0 * _ledge_teeter_blend)
		var tph: float = _ledge_teeter_phase
		torso.rotation.z = sin(tph) * 0.34 * tw
		torso.rotation.x += (-0.12 + cos(tph) * 0.24) * tw
		left_arm.rotation.z = (-1.15 - cos(tph) * 0.40) * tw
		right_arm.rotation.z = (1.15 + cos(tph) * 0.40) * tw
		left_arm.rotation.x = sin(tph) * 1.15 * tw
		right_arm.rotation.x = -sin(tph) * 1.15 * tw
	else:
		var rz_lerp: float = clampf(delta * 12.0, 0.0, 1.0)
		torso.rotation.z = lerpf(torso.rotation.z, 0.0, rz_lerp)
		left_arm.rotation.z = lerpf(left_arm.rotation.z, 0.0, rz_lerp)
		right_arm.rotation.z = lerpf(right_arm.rotation.z, 0.0, rz_lerp)
