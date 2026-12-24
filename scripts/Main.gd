extends Node2D

## Kinetic Crucible v2.0 — Godot 4.7 HD-2D Real-Time Action-Physics Roguelike
## Controls:
##   WASD / Arrows : 60 FPS Continuous Movement (Corner-Slide Assist, Ramps, Ice & Water)
##   Mouse Aim     : 360° Aim Reticle & Live Kick Trajectory Preview
##   Left-Click    : Quick Melee Cleave & Projectile Parry-Deflect
##   Right-Click   : "Dark Messiah" Kinetic Kick (launches foes, Oil Casks, Boulders & Braziers!)
##   Space         : Dash / Dodge-Roll (brief i-frames)
##   Hold Shift    : Crucible Focus (0.2× Bullet-Time Slow-Mo + Hitman Instinct Room Links)
##   Q / Middle    : Hitman Slag Coin Lure (pulls UNWARY patrols to investigate traps!)
##   E             : Smart Context Interact (Tip Brazier / Rotate Prism / Rupture Pipe / Descend)
##   1-8 / Click   : Instant Cursor-Cast Elemental & Hero Abilities

const TILE_SIZE := 48
const GAMEPLAY_ZOOM_MIN: float = 1.12
const GAMEPLAY_ZOOM_DEFAULT: float = 1.48
const GAMEPLAY_ZOOM_PRECISION_CAP: float = 1.96
const GAMEPLAY_ZOOM_OTS: float = 2.65
const GAMEPLAY_ZOOM_FP: float = 3.20
const GAMEPLAY_ZOOM_MAX: float = 3.20
const GAMEPLAY_ZOOM_PRESETS := [GAMEPLAY_ZOOM_DEFAULT, GAMEPLAY_ZOOM_OTS, GAMEPLAY_ZOOM_FP]
const ZOOM_WHEEL_DEBOUNCE_MS: int = 120
const ZOOM_OTS_DETENT_MS: int = 120
const CAM_ATTUNEMENT_SETTLE_SEC: float = 0.35
const RelicSys = preload("res://scripts/RelicSystem.gd")
const ProgressionSys = preload("res://scripts/ProgressionSystem.gd")
const PropRig3DScript = preload("res://scripts/PropRig3D.gd")
const FluidPhys = preload("res://scripts/FluidPhysics.gd")
const KineticPhys = preload("res://scripts/KineticPhysics.gd")
const KineticDirectorScript = preload("res://scripts/KineticDirector.gd")
const VFXManagerScript = preload("res://scripts/VFXManager.gd")
const ArchitectureSystemScript = preload("res://scripts/ArchitectureSystem.gd")
const ElementalResolverScript = preload("res://scripts/ElementalResolver.gd")
const DestructionSystemScript = preload("res://scripts/DestructionSystem.gd")
const EnemyAIControllerScript = preload("res://scripts/EnemyAIController.gd")
const UIControllerScript = preload("res://scripts/UIController.gd")
const RealTimeControllerScript = preload("res://scripts/RealTimeController.gd")
const DioramaLib = preload("res://scripts/DioramaLibrary.gd")
const Diorama3DScript = preload("res://scripts/Diorama3DRenderer.gd")
const IconBank = preload("res://scripts/IconBank.gd")
const SandboxArenaScript = preload("res://scripts/SandboxArena.gd")
const SandboxControllerScript = preload("res://scripts/SandboxController.gd")
const SandboxUIScript = preload("res://scripts/SandboxUI.gd")
const MapSchemaScript = preload("res://scripts/MapSchema.gd")
const ObstacleSystemScript = preload("res://scripts/ObstacleSystem.gd")
const MapMakerControllerScript = preload("res://scripts/MapMakerController.gd")
const MapMakerUIScript = preload("res://scripts/MapMakerUI.gd")
const AudioAuditionUIScript = preload("res://scripts/AudioAuditionUI.gd")
const FoundryWowSystemScript = preload("res://scripts/FoundryWowSystem.gd")
const FoundryWowUIScript = preload("res://scripts/FoundryWowUI.gd")
const FoundryLivingSystemScript = preload("res://scripts/FoundryLivingSystem.gd")
const FoundrySliceDirectorScript = preload("res://scripts/vertical_slice/FoundrySliceDirector.gd")
const CombatMathScript = preload("res://scripts/CombatMath.gd")
const EmergentChainTrackerScript = preload("res://scripts/vertical_slice/EmergentChainTracker.gd")

@onready var floor_layer: Node2D = $WorldLayer/FloorLayer
@onready var surface_layer: Node2D = $WorldLayer/SurfaceLayer
@onready var wall_layer: Node2D = $WorldLayer/WallLayer
@onready var entity_layer: Node2D = $WorldLayer/EntityLayer
@onready var fx_layer: Node2D = $WorldLayer/FxLayer
@onready var ambient_darkness: CanvasModulate = $AmbientDarkness
@onready var cam: Camera2D = $Camera2D
@onready var voice_player: AudioStreamPlayer = $VoicePlayer
@onready var hud: CanvasLayer = $HUD
var voices_enabled: bool = false # Temporarily muted during testing (clips preserved in res://audio/voices/)
var _voice_manifest: Dictionary = {}
var _voice_manifest_loaded: bool = false
var _voice_last_ms: Dictionary = {}
var _last_sfx_dialogue: bool = false
var _last_mm_editing_audio: int = -1
var _secret_alcove_announced: bool = false
var audio_audition_ui: AudioAuditionUIScript = null

var rng := RandomNumberGenerator.new()
var art: PixelArtBank
var sfx: AudioFX
var vfx: VFXManagerScript
var arch: ArchitectureSystemScript
var elemental: ElementalResolverScript
var destruct: DestructionSystemScript
var enemy_ai: EnemyAIControllerScript
var ui: UIControllerScript
var realtime: RealTimeControllerScript
var realtime_mode: bool = true
var diorama_3d_enabled: bool = true
var diorama_3d: Node3D = null
var slice_director: FoundrySliceDirector = null
var emergent_chains: EmergentChainTracker = null
var _fov_2d_needs_resync: bool = false
var _exit_unsealed_stinger_timer: float = -1.0
var _unwind_stack_timer: float = -1.0
var _pending_chasm_splash_sfx: Array = []
var _subtitle_hide_timer: float = -1.0
var director = null
var spell_stack := SpellStack.new()
var combo := ComboEngine.new()
var forge_weapon_lvl: int = 0
var forge_armor_lvl: int = 0
var forge_ring_lvl: int = 0
var last_move_dir: Vector2i = Vector2i(1, 0)
var monsters_slain: int = 0
var spells_cast: int = 0
var light_tex: Texture2D
var surface_shader: Shader
var surface_opaque_shader: Shader
var vignette_shader: Shader
var vig_mat: ShaderMaterial = null
var mist_shader: Shader
var dissolve_shader: Shader
var living_shader: Shader
var outline_3d_shader: Shader
var stone_shader: Shader
var stone_mat: ShaderMaterial = null
var outer_bedrock_shader: Shader
var outer_bedrock_mat: ShaderMaterial = null
var chasm_abyss_shader: Shader
var chasm_mat: ShaderMaterial = null
var chasm_rim_mats: Dictionary = {}
var shockwave_shader: Shader
var telegraph_shader: Shader
var lightning_shader: Shader
var heat_haze_shader: Shader
var fire_shader: Shader
var waterfall_shader: Shader
var godray_shader: Shader
var hud_gauge_shader: Shader
var add_blend_mat: CanvasItemMaterial
var unshaded_mat: CanvasItemMaterial = null
var biome_motes: CPUParticles2D = null
var wet_boot_steps: int = 0
var dof_enabled: bool = true
var clip_mode: bool = false
var hud_chrome_nodes: Array[Control] = []
var btn_dof: Button = null
var btn_clip: Button = null
var fantasy_font: Font
var fantasy_display_font: Font

var depth: int = 1
var map_w: int = 34
var map_h: int = 24
var walls: Dictionary = {}          # Vector2i -> String ("SOLID_STONE" | "CRACKED_WALL")
var chasms: Dictionary = {}         # Vector2i -> bool
var wooden_bridges: Dictionary = {} # Vector2i -> Dictionary { pos, hp, max_hp, burning, collapsed, node }
var chandeliers: Array = []         # Array of { id, pos, winch_pos, dropped, node, ring_node, winch_node, rope_line }
var overseer_ids: Array = []        # Array[String] of Floor VIP Overseer entity IDs
var exit_unsealed_announced: bool = false
var garrison_lockdown: bool = false # Triggered when 2+ guards are simultaneously HOSTILE or Overseer slain loudly!
var _autonomous_env_depth: int = 0  # Suppresses combo/challenge credit during autonomous machinery/ambient ticks!
var player_acted_on_floor: bool = false # True once player performs any combat/spell/interact action on this floor!
var player_altered_tiles: Dictionary = {} # Vector2i -> true (fluids/hazards created or disturbed by the player!)
var accident_challenges: Array = [] # Array of { id, title, desc, reward_slag, done }
var crucible_condition: Dictionary = {} # Active Floor Condition mutator
const CAMPAIGN_OPENING_MAP_SLUG: String = "crucible_foundry_grand_01"
var current_diorama_title: String = ""
var diorama_id: String = ""
var active_campaign_map_slug: String = ""
var use_handcrafted_dioramas: bool = true
var doors: Dictionary = {}          # Vector2i -> Dictionary { pos, material, open, node }
var elevation: Dictionary = {}      # Vector2i -> int (0=Sunken Basin, 1=Main Floor, 2=High Dais)
var ramps: Dictionary = {}          # Vector2i -> Vector2i (downhill dir)
var weak_ledges: Dictionary = {}    # Vector2i -> true (collapsible fractured cliff lips!)
var weak_ledge_nodes: Dictionary = {} # Vector2i -> Sprite2D
var wall_hazards: Dictionary = {}   # Vector2i -> Dictionary { kind, ruptured, flow_dir }
var pressure_plate_cooldowns: Dictionary = {} # Vector2i -> int (turns until plate resets)
var room_meta: Array = []
var current_room_name: String = "Entry Anteroom"
var surfaces: Dictionary = {}       # Vector2i -> String
var air_gases: Dictionary = {}      # Vector2i -> Dictionary { "kind": "EXPLOSIVE_GAS", "turns": int }
var air_gas_nodes: Dictionary = {}  # Vector2i -> Sprite2D (air-layer clouds floating above floor liquids)
var liquid_volume: Dictionary = {}  # Vector2i -> int (conserved fluid units per tile!)
var oil_slick: Dictionary = {}      # Vector2i -> int (conserved Oil floating on top of WET water!)
var burning_oil_water: Dictionary = {} # Vector2i -> int (turns remaining for Oil burning on top of WET!)
var wet_film: Dictionary = {}       # Vector2i -> int (thin drying conductive water film left by draining water)
var oil_film: Dictionary = {}       # Vector2i -> int (thin drying flammable oil film left by creeping oil)
var film_nodes: Dictionary = {}     # Vector2i -> Sprite2D (capillary wet/oil sheen visual overlay)
var oil_water_flame_nodes: Dictionary = {} # Vector2i -> Node2D (floating flames on burning oil-on-water)
var fluid_sim_tick: int = 0         # Monotonic tick counter for half-speed viscous Oil cadence
var _conjure_uid: int = 0           # Monotonic unique ID counter for Conjured Prisms & Boulders
var conjured_boulder_ids: Array = [] # Tracks active Granite Drop boulders (max 3 per floor)
var frozen_volume: Dictionary = {}  # Vector2i -> int (original water units frozen into ICE)
var dormant_preplaced_fluids: Dictionary = {} # Vector2i -> true (generator pre-placed pools waiting until explored or disturbed)
var steam_timers: Dictionary = {}   # Vector2i -> int (turns until Steam/Smoke dissipates)
var burn_timers: Dictionary = {}    # Vector2i -> int (turns until BURNING ground burns out)
var burn_created_turn: Dictionary = {} # Vector2i -> int (turn when tile first ignited; prevents same-turn double burn!)
var electrified_water_timers: Dictionary = {} # Vector2i -> float (remaining seconds of lethal live electrical charge in water!)
var carpet_nodes: Dictionary = {}   # Vector2i -> Sprite2D (flammable runner carpet!)
var burned_carpets: Dictionary = {} # Vector2i -> true (permanently burned carpets & doorway runners!)
var burn_fuel_timers: Dictionary = {} # Vector2i -> int (turns left before flammable fuel burns out)
var wall_sconces: Array = []        # Array of { pos, flame, light, sparks } for cosmetic wind/cold/fire reactions!
var sway_props: Array = []          # Array of { node, phase, amp, speed } for gentle draft sway on banners & chains!
var clerestory_nodes: Array = []    # Array of { pos, node, color } for FOV/Blueprint-aware cathedral light shafts!
var scenic_landmarks: Array = []    # Array of { kind, pos, dir, color_kind, axis, scale } for 3D Rose Windows, Molten Cascades, Blast Furnaces, Casting Beds & Foundry Wheels!
var hot_casting_beds: Dictionary = {}      # Vector2i -> true (active white-hot sand-casting beds; scorch on step, quench to Steam on Water, flash-ignite Oil!)
var quenched_casting_beds: Dictionary = {} # Vector2i -> true (water-cooled obsidian casting beds; safe to walk across & synced to 3D shader cool_blend!)
var ladle_molten_timers: Dictionary = {}   # Vector2i -> float (remaining seconds for temporary 3x3 Ch. V Molten Ladle splash pools!)
var waterfall_flumes: Array = []           # Array of { id, source_hazard, entry_tiles, waypoints, landing_tile, secret_window_u, secret_waypoints, secret_landing_tile, secret_prompt, side_entry_tiles } for rideable Endless Waterfall flumes!
var aqueduct_flowing: bool = false         # True once a WATER_GRATE Endless Aqueduct Waterfall is opened on this floor!
var furnace_overstoked: bool = false       # True once a Blast Furnace BELLOWS_DAMPER Over-Stoke has triggered on this floor!
var thermal_shock_triggered: bool = false  # True once Aqueduct + Furnace Over-Stoke have collided into the Thermal Shock Cataclysm!
var grate_steam_count: int = 0      # Active ambient grate steam emitters (capped <= 4 per floor for 60 FPS Iris Xe!)
var floor_grate_tiles: Dictionary = {} # Vector2i -> true (walkable hollow cast-iron sub-floor grates for Foley & tests)
var entry_pos: Vector2i = Vector2i(-1, -1) # Arrival gatehouse ascending stair anchor!
var floor_nodes: Dictionary = {}    # Vector2i -> Array[Node2D]
var wall_nodes: Dictionary = {}     # Vector2i -> Node2D
var surface_nodes: Dictionary = {}  # Vector2i -> Node2D
var _floor_batch_buckets: Dictionary = {} # String bucket_key -> Node2D (texture/z batching inside FloorLayer)
var _chasm_batch_buckets: Dictionary = {} # String mat_key -> Node2D (rim-material batching inside SurfaceLayer)
var _surface_batch_buckets: Dictionary = {} # String key -> Node2D (surface material batching inside SurfaceLayer)
var waterfall_nodes: Dictionary = {} # String "x1,y1_x2,y2_kind" -> Dictionary (temporary cascading cliff/chasm waterfalls!)
var active_waterfall_edges: Dictionary = {} # String "x1,y1_x2,y2_kind" -> true (live pouring edges for electrical conduction!)
var active_fire_fronts: Dictionary = {} # Vector2i -> Dictionary { "dmg": int } (travelling Oil fire wavefront!)
var active_telegraph_nodes: Array[Node] = [] # World-space arrows & badges for rolling boulders & racing fire!
var preview_turn_labels: Array[Label] = [] # Live ①/②/③ hover turn-boundary markers!
var preview_danger_nodes: Array[Node] = [] # Live hover/targeting blast & conduction danger-zone highlights!
var cam_return_to_player: bool = false
var visible_tiles: Dictionary = {}  # Vector2i -> bool
var explored_tiles: Dictionary = {} # Vector2i -> bool
var blueprint_tiles: Dictionary = {} # Vector2i -> bool (Hitman Blueprint architectural memory from Floor Intro Pan!)
var intro_pan_enabled: bool = true
var intro_pan_active: bool = false
var _pending_intro_pan: bool = false
var _boot_init_done: bool = false
var _fov_2d_synced_for_floor: bool = false
var _last_pan_reveal_2d: bool = false
var _minimap_img: Image = null
var _minimap_tex: ImageTexture = null
var _batch_depth: int = 0
var _fov_dirty: bool = false
var _batch_noise_pending: bool = false
var _batch_noise_origin: Vector2i = Vector2i.ZERO
var _batch_noise_radius: float = 0.0
var fluid_geom_rev: int = 0
var fluid_drain_cache: Dictionary = {}
var _intro_pan_waypoints: Array[Vector2] = []
var _intro_pan_samples: Array[Vector2] = []
var _intro_pan_cum_dist: Array[float] = []
var _intro_pan_total_dist: float = 0.0
var _intro_pan_elapsed: float = 0.0
var _intro_pan_duration: float = 7.4
var _intro_pan_start_zoom: float = 0.84
var _intro_pan_has_boss: bool = false
var _intro_pan_boss_pos: Vector2 = Vector2.ZERO
var _intro_pan_boss_wp_idx: int = -1
var _intro_pan_boss_u: float = 0.0
var _intro_pan_boss_zoom: float = 1.60
var _intro_pan_boss_title: String = ""
var _intro_pan_boss_sub: String = ""
var _intro_pan_floor_title: String = ""
var _intro_pan_floor_sub: String = ""
var _intro_pan_t_boss_in: float = 0.0
var _intro_pan_t_boss_out: float = 0.0
var _intro_pan_t_hero_in: float = 0.76
var _intro_pan_boss_sting_played: bool = false
var _intro_pan_boss_card_shown: bool = false
var _intro_pan_fx_nodes: Array[Node] = []
var stairs_pos: Vector2i = Vector2i.ZERO
var stairs_node: Node2D = null
var traps: Dictionary = {} # Vector2i -> Dictionary { pos, kind, revealed, disarmed, node }
var obstacles: Array = []  # Array[Dictionary] of live Clockwork Foundry Obstacles
var obstacles_sys: ObstacleSystemScript = null
var wow: FoundryWowSystemScript = null
var wow_ui: FoundryWowUIScript = null
var living: FoundryLivingSystemScript = null
var _wow_in_fire_hook: bool = false
var entities: Array = []

var selected_hero_idx: int = 0
var hero_data: Dictionary = {}
var player_ent: Dictionary = {}
var turn_num: int = 1
var floor_turns: int = 0
var floor_dread: int = 0
var floor_dmg_taken: int = 0
var floor_combos: int = 0
var floor_kills: int = 0
var lantern_lit: bool = true
var has_crown: bool = false
var is_puzzle_mode: bool = false
var is_sandbox_mode: bool = false
var sandbox: SandboxControllerScript = null
var sandbox_ui: SandboxUIScript = null
var is_map_maker_mode: bool = false
var map_maker: MapMakerControllerScript = null
var map_maker_ui: MapMakerUIScript = null
var active_difficulty: int = 1
var current_trial_num: int = 1
var current_biome: Dictionary = {}
var current_abyss_glow: Variant = null
var _heartbeat_accum: float = 0.0
var combat_log_history: Array[String] = []
var xp_total: int = 0
var hero_level: int = 1
var pending_level_ups: int = 0
var unlocked_combos: Dictionary = {}
var ability_morphs: Dictionary = {}
var shove_mode: bool = false
var shared_abilities: Array = []
var hero_abilities: Array = []
var active_spell_bar: Array = [] # Player's actual unlocked spell slots (starts lean at 3 on Floor 1, grows via Spell Drafts!)
var unlocked_spell_ids: Dictionary = {}
var hero_profile: Dictionary = {}
var hero_passive: Dictionary = {}
var active_relics: Array = []
var active_relic_ids: Dictionary = {}
var belt_items: Array = []
var active_belt_idx: int = 0
var rime_ice_timers: Dictionary = {} # Vector2i -> float sec remaining for dry-stone transient Rime Skidways
var ability_cooldowns: Dictionary = {} # ability_id -> turns remaining
var targeting_ability: Dictionary = {}
var targeting_is_belt: bool = false
var hold_priority: bool = false
var smart_priority_enabled: bool = true
var pending_enemy_step4: bool = false
var in_enemy_turn: bool = false
var stack_reactions_used: int = 0
var unwinding_stack: bool = false
var btn_stack_hold: Button = null
var braced: bool = false
var shake_strength: float = 0.0
var reduced_motion_enabled: bool = false
var high_vis_telegraphs_enabled: bool = false
var smart_zoom_enabled: bool = true
var painted_portraits_enabled: bool = true
var _silent_floor_init: bool = false
var _cam_spring_pos: Vector2 = Vector2.ZERO
var _cam_spring_vel: Vector2 = Vector2.ZERO
var hitstop_timer: float = 0.0
var cam_look_offset: Vector2 = Vector2.ZERO
var flicker_time: float = 0.0
var target_zoom: float = GAMEPLAY_ZOOM_DEFAULT
var _last_iso_zoom: float = GAMEPLAY_ZOOM_DEFAULT
var _last_action_zoom: float = GAMEPLAY_ZOOM_OTS
var _last_zoom_wheel_ms: int = 0
var _last_zoom_wheel_dir: int = 0
var _zoom_ots_detent_until_ms: int = 0
var _cam_attunement_t: float = 1.0
var _cam_attunement_view_idx: int = 0
var _voice_low_spark_played_floor: bool = false
var _voice_clean_kill_played_floor: bool = false
var _voice_clean_acc_played_floor: bool = false
var hover_tile: Vector2i = Vector2i(-1, -1)
var last_mouse_vp: Vector2 = Vector2(-1.0, -1.0)
var _last_hover_preview_key: String = ""
var hover_rect: Node2D = null
var hover_brackets: Array[Line2D] = []
var hover_wash: Polygon2D = null
var preview_line: Line2D = null
var preview_badge: Label = null
var combo_banner: Label = null
var chain_status_panel: PanelContainer = null
var chain_status_label: Label = null
var btn_speed: Button = null
var inspect_panel: PanelContainer = null
var inspect_title: Label = null
var inspect_body: Label = null
var ctx_menu: PanelContainer = null
var ctx_menu_box: VBoxContainer = null
var auto_walk_path: Array[Vector2i] = []
var walk_step_timer: float = 0.0

# HUD nodes
var lbl_status: Label
var lbl_log: Label
var lbl_subtitle: Label
var relic_bar: HBoxContainer
var ability_bar: HBoxContainer
var minimap_rect: TextureRect
var minimap_depth_lbl: Label
var hp_bar_fill: ColorRect
var hp_bar_lbl: Label
var focus_bar_fill: ColorRect = null
var focus_bar_lbl: Label = null
var dash_pip_lbl: Label = null
var lbl_biome: Label
var lbl_stats: Label
var lbl_dread: Label
var btn_brace_orb: Button
var btn_lantern: Button
var btn_shove: Button
var stack_panel: PanelContainer
var stack_list: VBoxContainer
var boss_bar_panel: PanelContainer
var boss_bar_label: Label
var boss_bar_fill: ColorRect
var obj_panel: PanelContainer = null
var obj_list_box: VBoxContainer = null
var modal_overlay: PanelContainer

func _init() -> void:
	vfx = VFXManagerScript.new(self)
	arch = ArchitectureSystemScript.new(self)
	elemental = ElementalResolverScript.new(self)
	destruct = DestructionSystemScript.new(self)
	enemy_ai = EnemyAIControllerScript.new(self)
	ui = UIControllerScript.new(self)
	realtime = RealTimeControllerScript.new(self)
	sandbox = SandboxControllerScript.new(self)
	obstacles_sys = ObstacleSystemScript.new(self)
	wow = FoundryWowSystemScript.new(self)
	living = FoundryLivingSystemScript.new(self)
	map_maker = MapMakerControllerScript.new(self)

func _ready() -> void:
	rng.randomize()
	if wall_layer != null:
		wall_layer.y_sort_enabled = false
		wall_layer.z_index = -1
	art = PixelArtBank.new()
	sfx = AudioFX.new()
	add_child(sfx)
	sfx.set_occlusion_callable(_count_acoustic_walls_between)
	_last_sfx_dialogue = bool(sfx.dialogue_enabled)
	voices_enabled = _last_sfx_dialogue
	_load_voice_manifest()
	if voice_player != null:
		if AudioServer.get_bus_index("Voice") >= 0:
			voice_player.bus = &"Voice"
		voice_player.volume_db = -12.0
	director = KineticDirectorScript.new()
	add_child(director)
	slice_director = FoundrySliceDirectorScript.new()
	slice_director.setup(self)
	emergent_chains = EmergentChainTrackerScript.new()
	emergent_chains.setup(self)
	light_tex = _make_radial_light_texture(256)
	surface_shader = load("res://shaders/surface_element.gdshader") as Shader
	surface_opaque_shader = load("res://shaders/surface_element_no_refract.gdshader") as Shader
	vignette_shader = load("res://shaders/vignette.gdshader") as Shader
	mist_shader = load("res://shaders/dungeon_mist.gdshader") as Shader
	dissolve_shader = load("res://shaders/death_dissolve.gdshader") as Shader
	living_shader = load("res://shaders/living_sprite.gdshader") as Shader
	outline_3d_shader = load("res://shaders/pixel_3d_outline.gdshader") as Shader
	stone_shader = load("res://shaders/dungeon_stone.gdshader") as Shader
	outer_bedrock_shader = load("res://shaders/outer_bedrock.gdshader") as Shader
	chasm_abyss_shader = load("res://shaders/chasm_abyss.gdshader") as Shader
	shockwave_shader = load("res://shaders/shockwave_distort.gdshader") as Shader
	telegraph_shader = load("res://shaders/tactical_telegraph.gdshader") as Shader
	lightning_shader = load("res://shaders/lightning_arc.gdshader") as Shader
	heat_haze_shader = load("res://shaders/heat_haze.gdshader") as Shader
	fire_shader = load("res://shaders/realistic_fire.gdshader") as Shader
	waterfall_shader = load("res://shaders/waterfall.gdshader") as Shader
	godray_shader = load("res://shaders/godray.gdshader") as Shader
	hud_gauge_shader = load("res://shaders/hud_gauge.gdshader") as Shader
	add_blend_mat = CanvasItemMaterial.new()
	add_blend_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	unshaded_mat = CanvasItemMaterial.new()
	unshaded_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var sys_fallback := SystemFont.new()
	sys_fallback.font_names = PackedStringArray(["Palatino Linotype", "Georgia", "Segoe UI Symbol", "Times New Roman", "Serif"])
	sys_fallback.font_weight = 600
	fantasy_font = _load_bundled_font("res://fonts/EBGaramond-SemiBold.ttf", sys_fallback)
	fantasy_display_font = _load_bundled_font("res://fonts/Cinzel-Bold.ttf", fantasy_font)
	_build_hud()
	wow_ui = FoundryWowUIScript.new()
	hud.add_child(wow_ui)
	wow_ui.setup(self)
	if is_instance_valid(modal_overlay) and modal_overlay is Node and modal_overlay.get_parent() == hud:
		var wow_ui_idx: int = modal_overlay.get_index()
		if is_instance_valid(ctx_menu) and ctx_menu is Node and ctx_menu.get_parent() == hud:
			wow_ui_idx = mini(wow_ui_idx, ctx_menu.get_index())
		hud.move_child(wow_ui, wow_ui_idx)
	sandbox_ui = SandboxUIScript.new()
	add_child(sandbox_ui)
	sandbox_ui.setup(self, sandbox, hud)
	map_maker_ui = MapMakerUIScript.new()
	add_child(map_maker_ui)
	map_maker_ui.setup(self, map_maker, hud)
	diorama_3d = Diorama3DScript.new()
	add_child(diorama_3d)
	# Render Diorama3D's 72x72 portrait-backdrop SubViewport BEFORE HUD LivePortrait3D on the exact same GPU frame (0-frame lag)!
	move_child(diorama_3d, 0)
	diorama_3d.setup(self)
	diorama_3d.set_enabled(diorama_3d_enabled)
	if _should_auto_load_visual_settings():
		load_visual_settings()
	start_crucible_descent()
	_show_title_screen()
	_boot_init_done = true

func _load_bundled_font(res_path: String, fallback_font: Font) -> Font:
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(res_path) or FileAccess.file_exists(abs_path):
		var ff := FontFile.new()
		if ff.load_dynamic_font(abs_path) == OK:
			if fallback_font != null:
				ff.fallbacks = [fallback_font]
			return ff
	if ResourceLoader.exists(res_path):
		var loaded: Variant = load(res_path)
		if loaded is Font:
			return loaded as Font
	return fallback_font

func _exit_tree() -> void:
	Engine.time_scale = 1.0
	if living != null:
		Engine.time_scale = 1.0
	if realtime != null and realtime.has_method("cleanup"):
		realtime.cleanup()
	if sandbox != null and sandbox.has_method("cleanup"):
		sandbox.cleanup()
	if sandbox_ui != null and is_instance_valid(sandbox_ui):
		sandbox_ui.cleanup()
	if obstacles_sys != null and obstacles_sys.has_method("cleanup"):
		obstacles_sys.cleanup()
	if map_maker != null and map_maker.has_method("cleanup"):
		map_maker.cleanup()
	if map_maker_ui != null and is_instance_valid(map_maker_ui):
		map_maker_ui.cleanup()
	if audio_audition_ui != null and is_instance_valid(audio_audition_ui):
		audio_audition_ui.cleanup()
	if ui != null and ui.has_method("cleanup"):
		ui.cleanup()
	if slice_director != null and slice_director.has_method("dispose"):
		slice_director.dispose()
	slice_director = null
	IconBank.clear_cache()

func _process(delta: float) -> void:
	flicker_time += delta
	if _exit_unsealed_stinger_timer > 0.0:
		_exit_unsealed_stinger_timer -= delta
		if _exit_unsealed_stinger_timer <= 0.0:
			_exit_unsealed_stinger_timer = -1.0
			if sfx != null and is_instance_valid(sfx):
				sfx.play_stinger("exit_unsealed", -1.5)
	if _unwind_stack_timer > 0.0:
		var unscaled_dt: float = delta / maxf(0.05, Engine.time_scale)
		_unwind_stack_timer -= unscaled_dt
		if _unwind_stack_timer <= 0.0:
			_unwind_stack_timer = -1.0
			_unwind_next_beat()
	if not _pending_chasm_splash_sfx.is_empty():
		for csi in range(_pending_chasm_splash_sfx.size() - 1, -1, -1):
			var cs_d: Dictionary = _pending_chasm_splash_sfx[csi]
			var rem_t: float = float(cs_d.get("t", 0.0)) - delta
			if rem_t <= 0.0:
				var spl_pos: Vector2 = cs_d.get("pos", Vector2.ZERO) as Vector2
				_pending_chasm_splash_sfx.remove_at(csi)
				if sfx != null and is_instance_valid(sfx):
					sfx.play_at("chasm_splash", spl_pos, -10.5, 0.96, false)
			else:
				cs_d["t"] = rem_t
	if _subtitle_hide_timer > 0.0:
		_subtitle_hide_timer -= delta
		if _subtitle_hide_timer <= 0.0:
			_subtitle_hide_timer = -1.0
			if lbl_subtitle != null:
				lbl_subtitle.visible = false
	_sync_map_maker_music_state()
	if ui != null and ui._pause_muffle_active and (modal_overlay == null or not modal_overlay.visible):
		ui.clear_pause_muffle()
	var title_live_vista: bool = (slice_director != null and slice_director.is_title_vista_active())
	var title_fly_active: bool = (slice_director != null and slice_director.is_title_fly_in_active())
	if _pending_intro_pan and intro_pan_enabled and not modal_overlay.visible and not intro_pan_active and not title_fly_active and not title_live_vista:
		start_floor_intro_pan()
	# Subtle AAA mouse camera look-ahead (10px tactile parallax) + screen shake + impact chromatic pulse!
	var vp_sz := get_viewport_rect().size
	var m_rel := Vector2.ZERO
	if vp_sz.x > 1.0 and vp_sz.y > 1.0 and not modal_overlay.visible:
		var m_pos := get_viewport().get_mouse_position()
		if m_pos.x >= 0.0 and m_pos.y >= 0.0 and m_pos.x <= vp_sz.x and m_pos.y <= vp_sz.y:
			m_rel = Vector2(clampf((m_pos.x / vp_sz.x - 0.5) * 2.0, -1.0, 1.0), clampf((m_pos.y / vp_sz.y - 0.5) * 2.0, -1.0, 1.0)) * 10.0
	const CAM_SPRING_OMEGA: float = 24.0
	if not _cam_spring_pos.is_finite() or not _cam_spring_vel.is_finite():
		_cam_spring_pos = Vector2.ZERO
		_cam_spring_vel = Vector2.ZERO
	var sp_dt: float = clampf(delta, 0.0, 0.10)
	if sp_dt > 0.0 and (_cam_spring_pos.length_squared() > 0.0 or _cam_spring_vel.length_squared() > 0.0):
		var sp_e: float = exp(-CAM_SPRING_OMEGA * sp_dt)
		var sp_j: Vector2 = _cam_spring_vel + _cam_spring_pos * CAM_SPRING_OMEGA
		_cam_spring_pos = ((_cam_spring_pos + sp_j * sp_dt) * sp_e).limit_length(10.0)
		_cam_spring_vel = ((_cam_spring_vel - sp_j * (CAM_SPRING_OMEGA * sp_dt)) * sp_e).limit_length(240.0)
	if _cam_spring_pos.length_squared() < 0.0001 and _cam_spring_vel.length_squared() < 0.0001:
		_cam_spring_pos = Vector2.ZERO
		_cam_spring_vel = Vector2.ZERO
	var shake_off := Vector2.ZERO
	if shake_strength > 0.1:
		var shake_k: float = 0.30 if reduced_motion_enabled else 1.0
		shake_off = Vector2(
			rng.randf_range(-shake_strength, shake_strength),
			rng.randf_range(-shake_strength, shake_strength)
		) * shake_k
		shake_strength = lerpf(shake_strength, 0.0, minf(1.0, delta * 12.0))
	else:
		shake_strength = 0.0
	shake_off += _cam_spring_pos
	if intro_pan_active:
		_step_intro_pan(delta)
	elif title_fly_active:
		cam_look_offset = cam_look_offset.lerp(Vector2.ZERO, minf(1.0, delta * 12.0))
		cam.offset = cam_look_offset
	elif is_map_maker_mode and map_maker != null and map_maker.is_editing:
		map_maker.step(delta)
	elif realtime_mode and realtime != null:
		realtime.step(delta)
		if is_sandbox_mode and sandbox != null:
			sandbox.step(delta)
		if is_map_maker_mode and map_maker != null:
			map_maker.step(delta)
		if diorama_3d == null or not diorama_3d.active:
			if hover_rect != null and is_instance_valid(hover_rect):
				hover_rect.visible = false
			if preview_line != null and is_instance_valid(preview_line):
				preview_line.visible = false
			if preview_badge != null and is_instance_valid(preview_badge):
				preview_badge.visible = false
		# Restore silky 60 FPS cursor look-ahead parallax + dynamic Shift Crucible Focus zoom breathe!
		var ots_on_m: bool = (diorama_3d != null and diorama_3d.active and bool(diorama_3d.get("_cam_ots_snap_active")))
		cam_look_offset = cam_look_offset.lerp(Vector2.ZERO if ots_on_m else (m_rel * 1.35), minf(1.0, delta * (14.0 if ots_on_m else 6.8)))
		cam.offset = cam_look_offset + shake_off
		var focus_z_cap: float = GAMEPLAY_ZOOM_PRECISION_CAP if target_zoom <= GAMEPLAY_ZOOM_PRECISION_CAP + 0.001 else (GAMEPLAY_ZOOM_OTS + 0.09 if target_zoom < 2.90 else GAMEPLAY_ZOOM_MAX + 0.09)
		var focus_z: float = clampf(target_zoom + realtime.focus_blend * 0.09, GAMEPLAY_ZOOM_MIN, focus_z_cap)
		var zoom_rate: float = 18.0 if reduced_motion_enabled else 6.5
		var zoom_alpha: float = 1.0 - exp(-zoom_rate * clampf(delta, 0.0, 0.10))
		cam.zoom = cam.zoom.lerp(Vector2(focus_z, focus_z), zoom_alpha)
		if absf(cam.zoom.x - focus_z) < 0.0015:
			cam.zoom = Vector2(focus_z, focus_z)
		_cam_attunement_t = 1.0 if reduced_motion_enabled else minf(1.0, _cam_attunement_t + clampf(delta, 0.0, 1.0) / CAM_ATTUNEMENT_SETTLE_SEC)
		if (diorama_3d == null or not diorama_3d.active) and sfx != null and sfx.has_method("set_camera_perspective_blend"):
			var p_blend_m: float = clampf((cam.zoom.x - GAMEPLAY_ZOOM_DEFAULT) / maxf(0.01, GAMEPLAY_ZOOM_FP - GAMEPLAY_ZOOM_DEFAULT), 0.0, 1.0)
			sfx.call("set_camera_perspective_blend", p_blend_m)
	else:
		cam_look_offset = cam_look_offset.lerp(m_rel, minf(1.0, delta * 6.0))
		cam.offset = cam_look_offset + shake_off
		# Smooth Crucible Director camera focus during active multi-beat physics chains, gliding back to Hero when idle!
		if director != null and director.has_focus:
			cam.position = cam.position.lerp(director.focus_world_pos, minf(1.0, delta * 7.5))
			cam_return_to_player = true
		elif cam_return_to_player and not player_ent.is_empty():
			var p_home: Vector2 = _entity_world_center(player_ent["pos"], 1)
			cam.position = cam.position.lerp(p_home, minf(1.0, delta * 5.8))
			if cam.position.distance_to(p_home) < 2.5:
				cam.position = p_home
				cam_return_to_player = false
	if title_live_vista:
		if lbl_subtitle != null and is_instance_valid(lbl_subtitle) and lbl_subtitle.visible:
			lbl_subtitle.visible = false
		if wow_ui != null and is_instance_valid(wow_ui):
			if wow_ui.has_method("is_overlook_whisper_open") and bool(wow_ui.call("is_overlook_whisper_open")):
				wow_ui.call("hide_overlook_whisper")
			if wow_ui.visible:
				wow_ui.visible = false
	var can_step_foundry: bool = not intro_pan_active and not (is_map_maker_mode and map_maker != null and map_maker.is_editing) and (title_live_vista or not (is_instance_valid(modal_overlay) and modal_overlay.visible)) and not (is_inside_tree() and get_tree().paused)
	if (wow != null or living != null or emergent_chains != null) and can_step_foundry:
		var wow_ts: float = clampf(realtime.time_scale, 0.0, 2.0) if (realtime_mode and realtime != null) else 1.0
		var wow_dt: float = clampf(delta * wow_ts, 0.0, 0.1)
		if wow_dt > 0.0:
			if wow != null:
				wow.step(wow_dt)
			if living != null:
				if (title_live_vista or title_fly_active) and not bool(living.get("_arrival_whisper_played")):
					living.set("_arrival_whisper_timer", maxf(float(living.get("_arrival_whisper_timer")), 1.20))
				living.step(wow_dt)
			if emergent_chains != null and not title_live_vista:
				emergent_chains.step(wow_dt)
		elif living != null and Engine.time_scale != 1.0:
			living.step(0.0)
	elif living != null and Engine.time_scale != 1.0:
		living.step(0.0)
	var php: float = float(player_ent.get("hp", 30))
	var pmax: float = maxf(1.0, float(player_ent.get("max_hp", 30)))
	var hp_ratio: float = php / pmax
	if vig_mat != null:
		vig_mat.set_shader_parameter("impact_pulse", clampf((shake_strength - 6.5) / 14.0, 0.0, 0.55))
		var low_hp_p: float = clampf((0.32 - hp_ratio) / 0.32, 0.0, 1.0) if (php > 0.0 and hp_ratio <= 0.32) else 0.0
		vig_mat.set_shader_parameter("low_hp_pulse", low_hp_p)
	if not modal_overlay.visible and php > 0.0 and hp_ratio <= 0.30 and sfx != null:
		_heartbeat_accum += delta
		if _heartbeat_accum >= 1.05:
			_heartbeat_accum = 0.0
			sfx.play("heartbeat", -13.0)
	else:
		_heartbeat_accum = 0.0
	if diorama_3d == null or not diorama_3d.active:
		if biome_motes != null and is_instance_valid(biome_motes):
			biome_motes.position = cam.position

		# Subtle pendulum sway on undropped Hanging Iron Chandeliers!
		for ci_s in range(chandeliers.size()):
			var ch_s: Dictionary = chandeliers[ci_s]
			if bool(ch_s.get("dropped", false)):
				continue
			var raw_rn: Variant = ch_s.get("ring_node")
			if is_instance_valid(raw_rn):
				var rn: Node2D = raw_rn
				var bpos: Vector2 = ch_s.get("base_ring_pos", rn.position)
				var sway_x: float = sin(flicker_time * 1.9 + float(ci_s) * 1.7) * 3.2
				var sway_y: float = cos(flicker_time * 3.8 + float(ci_s) * 1.7) * 0.9
				rn.position = bpos + Vector2(sway_x, sway_y)
				var raw_rl: Variant = ch_s.get("rope_line")
				if is_instance_valid(raw_rl):
					var rl: Line2D = raw_rl
					if rl.points.size() >= 2:
						rl.set_point_position(1, rn.position)

		# Gentle subterranean draft sway on hanging gothic banners & iron chains!
		for sp_item in sway_props:
			var raw_sn: Variant = sp_item.get("node")
			if is_instance_valid(raw_sn):
				var ph: float = float(sp_item.get("phase", 0.0))
				var amp: float = float(sp_item.get("amp", 0.045))
				var spd: float = float(sp_item.get("speed", 1.55))
				(raw_sn as Node2D).rotation = sin(flicker_time * spd + ph) * amp + sin(flicker_time * (spd * 2.1) + ph * 1.7) * (amp * 0.28)

	# Smooth auto-walk along mouse-clicked BFS path (turn-based fallback only)
	if not realtime_mode:
		if not auto_walk_path.is_empty():
			walk_step_timer -= delta
			if walk_step_timer <= 0.0:
				walk_step_timer = 0.11
				var next_tile: Vector2i = auto_walk_path.pop_front()
				var step_dir: Vector2i = next_tile - player_ent["pos"]
				if absi(step_dir.x) <= 1 and absi(step_dir.y) <= 1 and step_dir != Vector2i.ZERO:
					var blk := _get_entity_at(next_tile)
					if blk.is_empty():
						_try_player_move_or_attack(step_dir)
						if _has_adjacent_hostile() or player_ent["pos"] == stairs_pos:
							auto_walk_path.clear()
					else:
						auto_walk_path.clear()
				else:
					auto_walk_path.clear()

		if diorama_3d == null or not diorama_3d.active:
			_update_hover_reticle()

	if ui != null and ui.has_method("step_hud_fx"):
		ui.step_hud_fx(delta)

	if slice_director != null:
		slice_director.step_slice(delta)

	if diorama_3d != null and diorama_3d.active:
		diorama_3d.step(delta)
	elif diorama_3d == null or not diorama_3d.active:
		var frame_idx: int = int(Engine.get_process_frames())
		var frame_lights: Array = vfx.collect_directional_light_sources() if vfx != null else []
		# Decoupled round-robin 3D SubViewport scheduler strictly for IN-FOV rigs (never Blueprint-Memory off-FOV props!):
		# - Player ALWAYS renders at silky 60 Hz (UPDATE_ALWAYS)
		# - In-FOV Monsters/Allies share 1 dedicated GPU slot/frame (+ up to 1 urgent slot on attack/hit/FOV wake) -> smooth 15-30+ Hz even in Boss crowds!
		# - In-FOV Prisms/Pylons animate on a gentle ~10 Hz cadence (every 6 frames, or immediate on rotate/power!) so they never steal combat rig slots!
		var rr_unit_rigs: Array = []
		var rr_prop_rigs: Array = []
		if not intro_pan_active:
			for e_rr in entities:
				var rn_rr: Variant = e_rr.get("node")
				if not is_instance_valid(rn_rr) or not (rn_rr as CanvasItem).visible:
					continue
				if not is_entity_in_fov(e_rr):
					continue
				if e_rr.get("kind") in ["MONSTER", "ALLY"] and e_rr.get("rig3d") != null and is_instance_valid(e_rr["rig3d"]):
					rr_unit_rigs.append(e_rr["rig3d"])
				elif e_rr.get("prop_rig3d") != null and is_instance_valid(e_rr["prop_rig3d"]) and str(e_rr.get("prop_kind", "")) in ["PRISM", "ARC_PYLON"]:
					rr_prop_rigs.append(e_rr["prop_rig3d"])
		var scheduled_unit_vp: SubViewport = null
		if not rr_unit_rigs.is_empty():
			scheduled_unit_vp = rr_unit_rigs[frame_idx % rr_unit_rigs.size()] as SubViewport
		var scheduled_prop_vp: SubViewport = null
		if not rr_prop_rigs.is_empty() and (frame_idx % 6 == 0):
			scheduled_prop_vp = rr_prop_rigs[int(frame_idx / 6) % rr_prop_rigs.size()] as SubViewport
		var urgent_slots_left: int = 1
		var ent_idx: int = 0

		for e in entities:
			ent_idx += 1
			var raw_en_p: Variant = e.get("node")
			var en_vis_p: bool = is_instance_valid(raw_en_p) and (raw_en_p as CanvasItem).visible
			var in_fov_p: bool = intro_pan_active or (en_vis_p and (e.get("kind") == "PLAYER" or is_entity_in_fov(e)))
			var phase: float = float(str(e["id"]).hash() % 17)
			if e.get("light") != null and is_instance_valid(e["light"]):
				var l: PointLight2D = e["light"]
				if l.enabled and en_vis_p:
					var base_e: float = float(e.get("base_light_energy", 1.35))
					var base_s: float = float(e.get("base_light_scale", l.texture_scale))
					# Organic multi-frequency firelight flicker + subtle shadow-dancing position jitter!
					var flk: float = sin(flicker_time * 8.3 + phase) * 0.55 + sin(flicker_time * 19.7 + phase * 2.1) * 0.30 + cos(flicker_time * 31.1 + phase) * 0.15
					l.energy = base_e + flk * 0.16
					l.texture_scale = base_s * (1.0 + flk * 0.035)
					if e.get("kind") == "PROP" and str(e.get("prop_kind", "")) == "BRAZIER":
						l.position = Vector2(sin(flicker_time * 13.0 + phase) * 1.6, -12.0 + cos(flicker_time * 17.0 + phase) * 1.2)
			if not en_vis_p or not in_fov_p:
				continue
			if e.get("rig3d") != null and is_instance_valid(e["rig3d"]):
				var r3: CharacterRig3D = e["rig3d"]
				if not intro_pan_active and e.get("kind") in ["MONSTER", "ALLY"]:
					var is_sched: bool = (r3 == scheduled_unit_vp)
					if is_sched:
						r3.consume_urgent_render()
						r3.render_target_update_mode = SubViewport.UPDATE_ONCE
					elif urgent_slots_left > 0 and r3.consume_urgent_render():
						urgent_slots_left -= 1
						r3.render_target_update_mode = SubViewport.UPDATE_ONCE
					else:
						r3.render_target_update_mode = SubViewport.UPDATE_DISABLED
				if r3.render_target_update_mode != SubViewport.UPDATE_DISABLED:
					var warm_val: float = 0.85 if (e.get("kind") == "PLAYER" and lantern_lit) else 0.35
					var flk3: float = sin(flicker_time * 11.0 + phase) * 0.6 + sin(flicker_time * 23.0 + phase) * 0.4
					var b_info: Dictionary = _sample_bounce_light(e["pos"])
					r3.sync_ambient_light(warm_val, flk3, b_info["col"], float(b_info["str"]))
			if not intro_pan_active and e.get("prop_rig3d") != null and is_instance_valid(e["prop_rig3d"]):
				var pk_p: String = str(e.get("prop_kind", ""))
				if pk_p in ["PRISM", "ARC_PYLON"]:
					var pr3_p = e["prop_rig3d"]
					var pr_urgent: bool = pr3_p.has_method("consume_urgent_render") and pr3_p.consume_urgent_render()
					pr3_p.render_target_update_mode = SubViewport.UPDATE_ONCE if (pr3_p == scheduled_prop_vp or pr_urgent) else SubViewport.UPDATE_DISABLED
			if e.get("cast_shadow") != null and is_instance_valid(e["cast_shadow"]):
				var is_moving_ent: bool = (e.get("kind") != "PROP") or ((e.get("vel", Vector2.ZERO) as Vector2).length_squared() > 4.0)
				if is_moving_ent or ((ent_idx + frame_idx) % 4 == 0):
					var sh_dt: float = delta if is_moving_ent else (delta * 4.0)
					vfx.update_directional_shadow(e, sh_dt, frame_lights)
			if e.get("glow_halo") != null and is_instance_valid(e["glow_halo"]):
				var gh: Sprite2D = e["glow_halo"]
				var pulse: float = 1.0 + sin(flicker_time * 6.0 + phase) * 0.12
				gh.scale = Vector2(pulse, pulse) * float(e.get("glow_base_scale", 0.45))
			if e.get("sprite") != null and is_instance_valid(e["sprite"]):
				var spr: Sprite2D = e["sprite"]
				if e.get("kind") in ["PLAYER", "MONSTER", "ALLY"] and e.get("rig3d") == null:
					# Anchor-locked chest breathing for 2D-only units
					var breath: float = 1.0 + sin(flicker_time * 3.4 + phase) * 0.024
					spr.scale.y = breath
				elif e.get("kind") == "PROP" and str(e.get("prop_kind", "")) in ["PRISM", "SHRINE", "CROWN"] and e.get("prop_rig3d") == null:
					# Levitating magical hover for 2D-only arcane crystals & Crown!
					spr.position.y = 11.0 + sin(flicker_time * 2.8 + phase) * 3.2
				elif e.get("kind") == "PROP" and str(e.get("prop_kind", "")) == "OIL_CASK" and bool(e.get("floating", false)) and e.get("prop_rig3d") == null:
					# Buoyant bobbing & gentle rocking for 2D-only Oil Casks!
					spr.position.y = 12.5 + sin(flicker_time * 3.8 + phase) * 3.4
					spr.rotation_degrees = sin(flicker_time * 2.4 + phase) * 7.5
				elif e.has("kinetic") and int(e["kinetic"].get("momentum", 0)) > 0:
					# Subtle kinetic tension vibration for boulders/props actively mid-roll across turns!
					spr.position.x = sin(flicker_time * 24.0 + phase) * 1.4
				elif spr.position.x != 0.0 and e.get("kind") == "PROP":
					spr.position.x = 0.0

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev := event as InputEventKey
	if not key_ev.pressed or key_ev.echo:
		return
	if audio_audition_ui != null and is_instance_valid(audio_audition_ui) and audio_audition_ui.is_open():
		if key_ev.keycode == KEY_ESCAPE or key_ev.keycode == KEY_F9:
			audio_audition_ui.set_open(false)
			get_viewport().set_input_as_handled()
			return
	if key_ev.keycode == KEY_F9:
		var fo_aud: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
		if not (fo_aud is LineEdit or fo_aud is TextEdit):
			toggle_audio_audition_bench()
			get_viewport().set_input_as_handled()
			return
	if modal_overlay.visible:
		if key_ev.keycode == KEY_ESCAPE:
			if ui != null:
				ui.dismiss_modal_overlay()
			else:
				modal_overlay.visible = false
		return
	if intro_pan_active:
		skip_floor_intro_pan()
		get_viewport().set_input_as_handled()
		return
	if slice_director != null and slice_director.is_title_fly_in_active():
		if key_ev.keycode in [KEY_SPACE, KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]:
			slice_director.finish_title_fly_in()
			get_viewport().set_input_as_handled()
			return
	if ctx_menu != null and ctx_menu.visible:
		ctx_menu.visible = false
		if key_ev.keycode == KEY_ESCAPE:
			return
	if not targeting_ability.is_empty() and key_ev.keycode == KEY_ESCAPE:
		targeting_ability = {}
		_last_hover_preview_key = ""
		_clear_preview_danger_nodes()
		_log("Cancelled ability targeting.")
		_refresh_hud()
		return

	if is_map_maker_mode and map_maker != null:
		if map_maker.handle_key_event(key_ev):
			get_viewport().set_input_as_handled()
			return

	if int(player_ent.get("hp", 0)) <= 0:
		return

	# Real-Time Action-Physics Input Routing (WASD held continuously in RealTimeController!)
	if realtime_mode and realtime != null:
		match key_ev.keycode:
			KEY_ESCAPE:
				if is_sandbox_mode and sandbox != null and sandbox.is_demo_active():
					sandbox.stop_demo(true)
				elif is_sandbox_mode and sandbox != null and sandbox.active_brush_id != "":
					sandbox.disarm_brush()
				elif not realtime.armed_ability.is_empty():
					realtime.cancel_armed_ability()
				else:
					ui.show_pause_menu_modal()
			KEY_TAB:
				if is_sandbox_mode and sandbox_ui != null:
					sandbox_ui.toggle_drawer()
				elif ui != null and ui.foundry_hud != null:
					ui.foundry_hud.set_chain_panel_expanded(not ui.foundry_hud.is_chain_panel_expanded())
					get_viewport().set_input_as_handled()
			KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6:
				if is_sandbox_mode and sandbox != null:
					var bay_i: int = int(key_ev.keycode) - int(KEY_F1) + 1
					sandbox.teleport_to_bay_index(bay_i)
			KEY_SPACE:
				realtime.trigger_jump()
			KEY_Q:
				realtime.trigger_lure()
			KEY_E:
				realtime.trigger_interact()
			KEY_F:
				realtime.quick_cast_active_belt()
			KEY_C:
				cycle_active_belt()
			KEY_L:
				_toggle_lantern()
			KEY_T:
				_show_combat_log_modal()
			KEY_SLASH, KEY_H:
				_show_help_modal()
			KEY_Z:
				_cycle_gameplay_zoom_preset()
			KEY_V:
				_toggle_action_tactical_view()
			KEY_F8:
				toggle_diorama_3d()
			KEY_F10:
				_toggle_clip_mode()
			KEY_ENTER, KEY_KP_ENTER:
				if player_ent.get("pos") == stairs_pos:
					_descend_stairs()
				else:
					_log("Walk onto the golden Descending Stairs and press E or Enter!")
			KEY_U:
				if pending_level_ups > 0 and ui != null and ui.has_method("show_progression_draft_modal"):
					ui.show_progression_draft_modal()
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
				var idx_rt: int = int(key_ev.keycode) - int(KEY_1)
				if idx_rt >= 0 and idx_rt < active_spell_bar.size():
					realtime.cast_direct_slot(idx_rt)
		return

	# Any manual key press cancels mouse auto-walk & fast-forwards long beat playback cleanly!
	auto_walk_path.clear()
	if director != null and director.is_playing:
		director.fast_forward()

	var dir := Vector2i.ZERO
	match key_ev.keycode:
		KEY_W, KEY_UP, KEY_KP_8:
			dir = Vector2i(0, -1)
			if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): dir.x = -1
			elif Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): dir.x = 1
		KEY_S, KEY_DOWN, KEY_KP_2:
			if key_ev.keycode == KEY_S and not shove_mode and Input.is_key_pressed(KEY_SHIFT):
				shove_mode = true
				_log("Shove Mode ARMED — press a direction to shove an adjacent foe or Oil Cask!")
				return
			dir = Vector2i(0, 1)
			if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): dir.x = -1
			elif Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): dir.x = 1
		KEY_A, KEY_LEFT, KEY_KP_4:
			dir = Vector2i(-1, 0)
			if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): dir.y = -1
			elif Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): dir.y = 1
		KEY_D, KEY_RIGHT, KEY_KP_6:
			dir = Vector2i(1, 0)
			if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): dir.y = -1
			elif Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): dir.y = 1
		KEY_Q, KEY_KP_7: dir = Vector2i(-1, -1)
		KEY_KP_9: dir = Vector2i(1, -1)
		KEY_KP_1: dir = Vector2i(-1, 1)
		KEY_KP_3: dir = Vector2i(1, 1)
		KEY_SPACE, KEY_PERIOD, KEY_KP_5:
			if not spell_stack.is_empty():
				_unwind_entire_stack()
			else:
				_do_brace_wait()
			return
		KEY_F:
			shove_mode = not shove_mode
			_log("Shove Mode: %s (press direction to shove!)" % ("ON" if shove_mode else "OFF"))
			return
		KEY_L:
			_toggle_lantern()
			return
		KEY_P:
			hold_priority = not hold_priority
			_log("📚 Hold Priority: %s — %s" % ["ON" if hold_priority else "OFF", "Abilities queue on the LIFO Stack so you can respond to your own spells!" if hold_priority else "Abilities resolve immediately."])
			_refresh_hud()
			return
		KEY_O:
			_start_auto_explore()
			return
		KEY_T:
			_show_combat_log_modal()
			return
		KEY_SLASH, KEY_H:
			_show_help_modal()
			return
		KEY_Z:
			_cycle_gameplay_zoom_preset()
			return
		KEY_V:
			_toggle_action_tactical_view()
			return
		KEY_C:
			cam.position = _grid_to_world(player_ent["pos"])
			return
		KEY_E:
			_try_interact_adjacent()
			return
		KEY_F10:
			_toggle_clip_mode()
			return
		KEY_TAB:
			if not spell_stack.is_empty():
				_unwind_entire_stack()
			elif ui != null and ui.foundry_hud != null:
				ui.foundry_hud.set_chain_panel_expanded(not ui.foundry_hud.is_chain_panel_expanded())
				get_viewport().set_input_as_handled()
			return
		KEY_ENTER, KEY_KP_ENTER:
			if player_ent.get("pos") == stairs_pos:
				_descend_stairs()
			else:
				_log("Find the golden Descending Stairs (see Minimap) and press Enter to descend!")
			return
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8:
			var idx: int = int(key_ev.keycode) - int(KEY_1)
			if idx >= 0 and idx < active_spell_bar.size():
				_select_ability(active_spell_bar[idx], false)
			return

	if dir != Vector2i.ZERO:
		if unwinding_stack or not spell_stack.is_empty():
			_log("⚡ STACK OPEN — Cast a highlighted [⚡ INSTANT] response or press Space/Tab to resolve the Stack first!")
			return
		if shove_mode:
			shove_mode = false
			_try_shove(dir)
		else:
			_try_player_move_or_attack(dir)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if realtime != null and realtime.has_method("cleanup"):
			realtime.cleanup()
		if sandbox != null and sandbox.has_method("cleanup"):
			sandbox.cleanup()

func _unhandled_input(event: InputEvent) -> void:
	if modal_overlay.visible or int(player_ent.get("hp", 0)) <= 0:
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if is_map_maker_mode and map_maker != null and map_maker.is_editing:
		if map_maker.handle_mouse_button(mb):
			get_viewport().set_input_as_handled()
		return
	if not mb.pressed:
		if realtime_mode and realtime != null and not (is_sandbox_mode and sandbox != null and (sandbox.is_demo_active() or sandbox.active_brush_id != "")):
			if mb.button_index == MOUSE_BUTTON_LEFT:
				realtime.on_lmb_released()
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				realtime.on_rmb_released()
		return
	if intro_pan_active:
		if mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			skip_floor_intro_pan()
			get_viewport().set_input_as_handled()
		return
	if slice_director != null and slice_director.is_title_fly_in_active():
		if mb.button_index == MOUSE_BUTTON_LEFT:
			slice_director.finish_title_fly_in()
			get_viewport().set_input_as_handled()
		return
	# Mouse Wheel Smooth 3-Level Camera Zoom (Isometric 1.48 <-> 3rd-Person OTS 2.65 <-> First-Person 3.20)
	if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		var z_dir: int = 1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1
		var now_ms: int = Time.get_ticks_msec()
		if now_ms < _zoom_ots_detent_until_ms:
			get_viewport().set_input_as_handled()
			return
		if z_dir == _last_zoom_wheel_dir and (now_ms - _last_zoom_wheel_ms) < ZOOM_WHEEL_DEBOUNCE_MS:
			get_viewport().set_input_as_handled()
			return
		var prev_z_idx: int = get_gameplay_zoom_level_index()
		if _step_gameplay_zoom_level(z_dir):
			_last_zoom_wheel_ms = now_ms
			_last_zoom_wheel_dir = z_dir
			if get_gameplay_zoom_level_index() == 1 and prev_z_idx != 1:
				_zoom_ots_detent_until_ms = now_ms + ZOOM_OTS_DETENT_MS
		get_viewport().set_input_as_handled()
		return

	# In Real-Time mode, compact HUD panels consume their own clicks via MOUSE_FILTER_STOP;
	# only guard the bottom-center spell tray band so world clicks anywhere else stay crisp!
	var vp_sz_u: Vector2 = get_viewport_rect().size
	if realtime_mode and realtime != null:
		var ots_cap_u: bool = (diorama_3d != null and diorama_3d.active and bool(diorama_3d.get("_cam_ots_mouse_captured")))
		if not ots_cap_u:
			if is_map_maker_mode and map_maker_ui != null and map_maker_ui.is_point_over_panel(mb.position):
				return
			if mb.position.y > vp_sz_u.y - 96.0 and absf(mb.position.x - vp_sz_u.x * 0.5) < 460.0:
				return
			if is_sandbox_mode and sandbox_ui != null:
				if sandbox_ui.drawer_open and mb.position.x > vp_sz_u.x - 332.0 and mb.position.y > 58.0 and mb.position.y < vp_sz_u.y - 104.0:
					return
				if not sandbox_ui.drawer_open and mb.position.x > vp_sz_u.x - 190.0 and mb.position.y > 60.0 and mb.position.y < 104.0:
					return
		if is_sandbox_mode and sandbox != null and sandbox.is_demo_active():
			return
		if is_sandbox_mode and sandbox != null and sandbox.active_brush_id != "":
			if mb.button_index == MOUSE_BUTTON_LEFT:
				sandbox.apply_brush_at_world(get_aim_mouse_world(false))
			elif mb.button_index == MOUSE_BUTTON_RIGHT:
				sandbox.disarm_brush()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if not realtime.armed_ability.is_empty():
				realtime.fire_armed_ability()
			else:
				realtime.on_lmb_pressed()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if not realtime.armed_ability.is_empty():
				realtime.cancel_armed_ability()
			else:
				realtime.on_rmb_pressed()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			realtime.trigger_lure()
		return

	# Ignore clicks in the top bar or bottom ability bar HUD zones (turn-based fallback)
	if mb.position.y < 48.0 or mb.position.y > vp_sz_u.y - 134.0:
		return

	var gp: Vector2i = _pick_world_target_grid(get_aim_mouse_world(false))
	if gp.x < 0 or gp.y < 0 or gp.x >= map_w or gp.y >= map_h:
		return

	if mb.button_index == MOUSE_BUTTON_RIGHT:
		auto_walk_path.clear()
		if not targeting_ability.is_empty():
			targeting_ability = {}
			_last_hover_preview_key = ""
			_clear_preview_danger_nodes()
			_log("Cancelled ability targeting.")
			_refresh_hud()
			return
		_open_context_menu(gp, mb.position)
		return

	if mb.button_index != MOUSE_BUTTON_LEFT:
		return

	if director != null and director.is_playing:
		director.fast_forward()

	if ctx_menu != null and ctx_menu.visible:
		ctx_menu.visible = false
		return

	if not targeting_ability.is_empty():
		_execute_targeted_ability(gp)
		return

	if unwinding_stack:
		return
	if not spell_stack.is_empty():
		if gp == player_ent["pos"]:
			_unwind_entire_stack()
		else:
			_log("⚡ STACK OPEN — Cast a highlighted [⚡ INSTANT] response, or press Space / click yourself to resolve!")
		return

	auto_walk_path.clear()
	var pp: Vector2i = player_ent["pos"]

	# Click on own tile: descend if on stairs, otherwise Brace
	if gp == pp:
		if pp == stairs_pos:
			_descend_stairs()
		else:
			_do_brace_wait()
		return

	var diff: Vector2i = gp - pp
	var is_adj_4: bool = (absi(diff.x) + absi(diff.y) == 1)
	var is_adj_8: bool = (absi(diff.x) <= 1 and absi(diff.y) <= 1)

	# Adjacent interaction (Attack, Open Forge, Rotate Prism, Tip Brazier, Shove Cask)
	if is_adj_8:
		var ent := _get_entity_at(gp)
		if not ent.is_empty():
			if ent["kind"] == "MONSTER":
				_try_player_move_or_attack(diff)
				return
			elif ent["kind"] == "PROP":
				var pk: String = str(ent.get("prop_kind", ""))
				if pk == "FORGE_ANVIL":
					sfx.play_at("upgrade_anvil", _grid_to_world(gp), -7.5)
					_spawn_popup(gp, "⚒ IRON ANVIL (CONDUCTIVE)", Color("#fbbf24"))
					_log("⚒ Heavy Iron Anvil — Immovable conductor. Zap it with Lightning for a 3×3 discharge, or slam foes into it!")
					return
				elif pk == "PRISM":
					var new_ori: String = SpellStack.rotate_prism_orientation(str(ent.get("orientation", "NE")))
					ent["orientation"] = new_ori
					if ent.get("ori_lbl") != null and is_instance_valid(ent["ori_lbl"]):
						var ol: Label = ent["ori_lbl"]
						ol.text = "◇ %s" % new_ori
					if ent.get("prop_rig3d") != null and is_instance_valid(ent["prop_rig3d"]):
						ent["prop_rig3d"].set_prism_orientation(new_ori)
					sfx.play("prism")
					_spawn_popup(gp, "◇ ROTATE %s" % new_ori, Color("#7dd3fc"))
					_rebuild_active_telegraphs()
					return
				elif pk == "BRAZIER":
					_tip_brazier_from(gp, diff)
					return
				elif pk == "CRUMBLING_PILLAR":
					_lunge_entity(player_ent, diff)
					sfx.play_at("pillar_chip", _grid_to_world(gp), -5.0)
					var chip_dmg: int = 6 + int(player_ent.get("str_bonus", 3))
					_damage_entity(ent, chip_dmg, Color("#fde047"), "⛏ CRACK -%d" % chip_dmg)
					_end_player_turn()
					return
				else:
					_try_shove(diff, gp)
					return
		if wall_hazards.has(gp) and not bool(wall_hazards[gp].get("ruptured", false)):
			_lunge_entity(player_ent, diff)
			_rupture_wall_hazard(gp)
			_end_player_turn()
			return
		if not walls.has(gp):
			_try_player_move_or_attack(diff)
			return

	# Distant click on any explored walkable tile (or interactive Wall Grate/Pipe) -> smooth BFS pathfind!
	if wall_hazards.has(gp) and not bool(wall_hazards[gp].get("ruptured", false)) and explored_tiles.has(gp):
		var app_w: Vector2i = _find_walk_adjacent_tile(gp)
		if app_w != Vector2i(-1, -1):
			var wpath: Array[Vector2i] = _find_bfs_path(pp, app_w)
			if not wpath.is_empty():
				auto_walk_path = wpath
				walk_step_timer = 0.0
		return
	if not walls.has(gp) and explored_tiles.has(gp):
		var path: Array[Vector2i] = _find_bfs_path(pp, gp)
		if not path.is_empty():
			auto_walk_path = path
			walk_step_timer = 0.0

func _world_to_grid(world_pos: Vector2) -> Vector2i:
	return Vector2i(int(floor(world_pos.x / float(TILE_SIZE))), int(floor(world_pos.y / float(TILE_SIZE))))

func _pick_world_target_grid(world_pos: Vector2) -> Vector2i:
	# 3/4 Perspective & Elevation-Aware Object Hit-Picker:
	# Props, Monsters, and Arched Doors extend visually upward above their grid tile (especially on z=2 High Dais!).
	# Ensures clicking or right-clicking the upper body of an object from an angle reliably picks that object!
	var raw_gp: Vector2i = _world_to_grid(world_pos)
	if raw_gp.x < 0 or raw_gp.y < 0 or raw_gp.x >= map_w or raw_gp.y >= map_h:
		return raw_gp
	var direct_ent := _get_entity_at(raw_gp)
	if not direct_ent.is_empty() and (direct_ent["kind"] != "MONSTER" or visible_tiles.has(raw_gp)):
		return raw_gp
	if doors.has(raw_gp) and explored_tiles.has(raw_gp):
		return raw_gp
	# Check if a 3D Prop, Monster, or Arched Door on the tile directly South (raw_gp + (0, 1)) overlaps world_pos visually!
	var south_gp: Vector2i = raw_gp + Vector2i(0, 1)
	if south_gp.y < map_h and explored_tiles.has(south_gp):
		var s_ent := _get_entity_at(south_gp)
		if not s_ent.is_empty() and s_ent.get("kind") != "PLAYER" and (s_ent["kind"] != "MONSTER" or visible_tiles.has(south_gp)):
			var sz_s: int = int(s_ent.get("size_tiles", 1))
			var ew: Vector2 = _entity_world_center(s_ent["pos"], sz_s)
			var half_w: float = 20.0 * float(sz_s)
			if absf(world_pos.x - ew.x) <= half_w and world_pos.y >= ew.y - 42.0 * float(sz_s) and world_pos.y <= ew.y + 22.0 * float(sz_s):
				return south_gp
		if doors.has(south_gp) and not bool(doors[south_gp].get("open", false)):
			var dw_x: float = float(south_gp.x * TILE_SIZE) + float(TILE_SIZE) * 0.5
			var dw_bot: float = float((south_gp.y + 1) * TILE_SIZE)
			if absf(world_pos.x - dw_x) <= 20.0 and world_pos.y >= dw_bot - 54.0 and world_pos.y <= dw_bot:
				return south_gp
	return raw_gp

func _has_adjacent_hostile() -> bool:
	var pp: Vector2i = player_ent["pos"]
	for e in entities:
		if e["kind"] == "MONSTER" and int(e.get("hp", 0)) > 0 and str(e.get("alert", "")) == "HOSTILE":
			if _entity_chebyshev_dist(e, pp) <= 1:
				return true
	return false

func _find_bfs_path(start: Vector2i, goal: Vector2i) -> Array[Vector2i]:
	var queue: Array[Vector2i] = [start]
	var came_from: Dictionary = {start: start}
	var head: int = 0
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	]
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur == goal:
			break
		for d in dirs:
			var np: Vector2i = cur + d
			if came_from.has(np) or walls.has(np) or chasms.has(np) or not explored_tiles.has(np):
				continue
			if doors.has(np) and not bool(doors[np].get("open", false)) and bool(doors[np].get("barred", false)):
				continue
			# Prevent diagonal corner-cutting through solid stone wall corners!
			if d.x != 0 and d.y != 0:
				if walls.has(cur + Vector2i(d.x, 0)) and walls.has(cur + Vector2i(0, d.y)):
					continue
			if np != goal and not _get_entity_at(np).is_empty():
				continue
			came_from[np] = cur
			queue.append(np)
	if not came_from.has(goal):
		return []
	var rev: Array[Vector2i] = []
	var step: Vector2i = goal
	while step != start:
		rev.append(step)
		step = came_from[step]
	rev.reverse()
	return rev

func _hide_hover_previews() -> void:
	hover_rect.visible = false
	if inspect_panel != null:
		inspect_panel.visible = false
	if preview_line != null:
		preview_line.visible = false
	if preview_badge != null:
		preview_badge.visible = false
	_clear_preview_turn_labels()
	_clear_preview_danger_nodes()
	_last_hover_preview_key = ""

func _update_hover_reticle() -> void:
	if hover_rect == null or not is_instance_valid(hover_rect):
		return
	if modal_overlay.visible:
		_hide_hover_previews()
		return
	var mouse_vp := get_viewport().get_mouse_position()
	var vp_h: float = get_viewport_rect().size.y
	if mouse_vp.y < 48.0 or mouse_vp.y > vp_h - 134.0:
		_hide_hover_previews()
		return
	# Free Hybrid Mouse Facing (0 turns, 0 energy!):
	# Moving the mouse smoothly pivots the 3D Hero toward the cursor; leaving the mouse still lets WASD movement own facing!
	var mouse_moved: bool = (last_mouse_vp.x >= 0.0 and mouse_vp.distance_to(last_mouse_vp) >= 2.5)
	if mouse_moved or last_mouse_vp.x < 0.0:
		last_mouse_vp = mouse_vp
	var mouse_world: Vector2 = get_aim_mouse_world(false)
	if mouse_moved and not player_ent.is_empty() and int(player_ent.get("hp", 0)) > 0:
		if player_ent.get("rig3d") != null and is_instance_valid(player_ent["rig3d"]):
			var hero_w: Vector2 = _entity_world_center(player_ent["pos"], 1)
			var look_v: Vector2 = mouse_world - hero_w
			if look_v.length() >= 14.0:
				var prig: CharacterRig3D = player_ent["rig3d"]
				prig.face_vector(look_v)
	var gp: Vector2i = _pick_world_target_grid(mouse_world)
	var is_interactive_wall: bool = walls.has(gp) and (str(walls.get(gp, "")) == "CRACKED_WALL" or (wall_hazards.has(gp) and not bool(wall_hazards[gp].get("ruptured", false))))
	if gp.x < 0 or gp.y < 0 or gp.x >= map_w or gp.y >= map_h or (walls.has(gp) and not is_interactive_wall) or not explored_tiles.has(gp):
		_hide_hover_previews()
		return
	hover_tile = gp
	hover_rect.visible = true
	hover_rect.position = _grid_to_world(gp) + Vector2(0.0, (-12.0 if is_interactive_wall else _elev_y_offset(_get_elev(gp))))
	var pulse_sc: float = 1.0 + sin(flicker_time * 5.2) * 0.035
	hover_rect.scale = Vector2(pulse_sc, pulse_sc)
	var ent := _get_entity_at(gp)
	var surf: String = str(surfaces.get(gp, ""))
	var h_col: Color
	if is_interactive_wall:
		h_col = Color(0.28, 0.86, 1.0, 0.94) if str(walls.get(gp, "")) == "WATER_GRATE" else Color(0.99, 0.72, 0.24, 0.94)
	elif not ent.is_empty() and ent["kind"] == "MONSTER" and visible_tiles.has(gp):
		h_col = Color(0.98, 0.30, 0.28, 0.94)
	elif gp == stairs_pos or (not ent.is_empty() and ent["kind"] == "PROP") or weak_ledges.has(gp) or (traps.has(gp) and bool(traps[gp].get("revealed", false))):
		h_col = Color(0.99, 0.80, 0.24, 0.94)
	else:
		h_col = Color(0.42, 0.88, 1.0, 0.82)
	for br in hover_brackets:
		if is_instance_valid(br):
			br.default_color = h_col
	if hover_wash != null and is_instance_valid(hover_wash):
		hover_wash.color = Color(h_col.r, h_col.g, h_col.b, 0.12)
	var pp_k: Vector2i = player_ent.get("pos", Vector2i(-1, -1))
	var hov_key: String = "%d,%d|%s|%d|%d|%d,%d|%d|%s|%d|%s" % [
		gp.x, gp.y, str(targeting_ability.get("id", "")), 1 if shove_mode else 0,
		turn_num, pp_k.x, pp_k.y, entities.size(), surf, 1 if air_gases.has(gp) else 0,
		str(ent.get("id", "")) if not ent.is_empty() else ""
	]
	if hov_key != _last_hover_preview_key:
		_last_hover_preview_key = hov_key
		_update_hover_inspector(gp, ent, surf)
		_update_combo_preview(gp, ent)

func _clear_preview_turn_labels() -> void:
	for lbl in preview_turn_labels:
		if is_instance_valid(lbl):
			lbl.queue_free()
	preview_turn_labels.clear()

func _clear_preview_danger_nodes() -> void:
	for n in preview_danger_nodes:
		if is_instance_valid(n):
			n.queue_free()
	preview_danger_nodes.clear()

func _make_danger_tile_node(p: Vector2i, fill_col: Color, border_col: Color, is_self_hit: bool = false) -> Node2D:
	if unshaded_mat == null:
		unshaded_mat = CanvasItemMaterial.new()
		unshaded_mat.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	var root := Node2D.new()
	root.position = _grid_to_world(p) + Vector2(0.0, _elev_y_offset(_get_elev(p)))
	# z_index = 4 inside surface_layer (-5) -> global -1: ABOVE floor/water/oil/fire AND STRICTLY BEHIND Entities (0) & preview_line!
	root.z_index = 4
	root.light_mask = 0
	var half: float = 21.0
	var poly := Polygon2D.new()
	poly.polygon = PackedVector2Array([Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half)])
	poly.color = Color(0.95, 0.16, 0.18, 0.34) if is_self_hit else fill_col
	poly.light_mask = 0
	poly.material = unshaded_mat
	root.add_child(poly)
	var rim := Line2D.new()
	rim.width = 2.8 if is_self_hit else 1.8
	rim.default_color = Color(1.0, 0.30, 0.30, 0.95) if is_self_hit else border_col
	rim.points = PackedVector2Array([Vector2(-half, -half), Vector2(half, -half), Vector2(half, half), Vector2(-half, half), Vector2(-half, -half)])
	rim.light_mask = 0
	rim.material = unshaded_mat
	root.add_child(rim)
	return root

func _add_danger_overlay_node(dn: Node2D) -> void:
	if surface_layer != null:
		surface_layer.add_child(dn)
	elif fx_layer != null:
		fx_layer.add_child(dn)

func _collect_fire_chain_danger_tiles(seed_tiles: Array[Vector2i]) -> Array[Vector2i]:
	# Expands recursive chain hazards (chained Oil Casks, Powder-Bearers, Explosive Gas clouds & connected Oil slicks)
	# so tactical previews NEVER miss a secondary explosion that would clip the player!
	var seen: Dictionary = {}
	var out: Array[Vector2i] = []
	var queue: Array[Vector2i] = []
	var expanded_casks: Dictionary = {}
	for st in seed_tiles:
		if not seen.has(st):
			seen[st] = true
			out.append(st)
			queue.append(st)
	var head: int = 0
	while head < queue.size() and out.size() < 40:
		var cur: Vector2i = queue[head]
		head += 1
		var ce: Dictionary = _get_entity_at(cur)
		if not ce.is_empty():
			var cid: String = str(ce.get("id", ""))
			var cpk: String = str(ce.get("prop_kind", ""))
			if (cpk == "OIL_CASK" or bool(ce.get("volatile_keg", false))) and not expanded_casks.has(cid):
				expanded_casks[cid] = true
				for bt in elemental.get_blast_tiles(ce["pos"], 1):
					if not seen.has(bt):
						seen[bt] = true
						out.append(bt)
						queue.append(bt)
		if air_gases.has(cur):
			for d4 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var ng: Vector2i = cur + d4
				if doors.has(ng) and not bool(doors[ng].get("open", false)):
					continue
				if air_gases.has(ng) and not seen.has(ng):
					seen[ng] = true
					out.append(ng)
					queue.append(ng)
		if str(surfaces.get(cur, "")) == "OIL":
			var cur_el: int = _get_elev(cur)
			for d4 in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var no: Vector2i = cur + d4
				if doors.has(no) and not bool(doors[no].get("open", false)):
					continue
				if str(surfaces.get(no, "")) == "OIL" and not seen.has(no):
					var conn: Dictionary = KineticPhys._oil_edge_connected(cur, no, d4, cur_el, elevation, ramps, active_waterfall_edges)
					if bool(conn["connected"]):
						seen[no] = true
						out.append(no)
						queue.append(no)
	return out

func _render_preview_danger_tiles(tiles: Array[Vector2i], fill_col: Color, border_col: Color, pp: Vector2i) -> bool:
	var hits_player: bool = false
	if surface_layer == null and fx_layer == null:
		return false
	for tp in tiles:
		if walls.has(tp) and str(walls.get(tp, "")) != "CRACKED_WALL":
			continue
		var is_self: bool = (tp == pp)
		if is_self:
			hits_player = true
		var dn := _make_danger_tile_node(tp, fill_col, border_col, is_self)
		_add_danger_overlay_node(dn)
		preview_danger_nodes.append(dn)
	return hits_player

func _turn_circle_glyph(turn_n: int) -> String:
	match turn_n:
		1: return "①"
		2: return "②"
		3: return "③"
		4: return "④"
		5: return "⑤"
		_: return "(%d)" % turn_n

func _update_combo_preview(gp: Vector2i, ent: Dictionary) -> void:
	if preview_line == null or preview_badge == null:
		return
	preview_line.visible = false
	preview_badge.visible = false
	_clear_preview_turn_labels()
	_clear_preview_danger_nodes()
	var pp: Vector2i = player_ent["pos"]
	var diff: Vector2i = gp - pp

	# Live Ability AoE, Blast Radius & Self-Damage Safety Preview when targeting any ability!
	if not targeting_ability.is_empty():
		var tkk: String = str(targeting_ability.get("kinetic_kind", ""))
		if tkk == "IGNITE_TILE":
			var ig_gp: Vector2i = _resolve_wall_splash_tile(pp, gp)
			var ig_ent: Dictionary = _get_entity_at(ig_gp)
			var ig_surf: String = str(surfaces.get(ig_gp, ""))
			var danger_tiles: Array[Vector2i] = []
			if air_gases.has(ig_gp):
				danger_tiles = _collect_fire_chain_danger_tiles([ig_gp])
			elif ig_surf == "ICE" or ig_surf == "WET":
				danger_tiles = [ig_gp]
			elif ig_surf == "OIL":
				danger_tiles = _collect_fire_chain_danger_tiles([ig_gp])
			elif (not ig_ent.is_empty() and (str(ig_ent.get("prop_kind", "")) in ["OIL_CASK", "BRAZIER"] or bool(ig_ent.get("volatile_keg", false)))):
				danger_tiles = _collect_fire_chain_danger_tiles(elemental.get_blast_tiles(ig_gp, 1))
			elif not walls.has(ig_gp) and not chasms.has(ig_gp):
				danger_tiles = [ig_gp]
			if not danger_tiles.is_empty():
				var self_hit_f: bool = _render_preview_danger_tiles(danger_tiles, Color(0.98, 0.45, 0.12, 0.22), Color(1.0, 0.65, 0.22, 0.80), pp)
				if self_hit_f:
					preview_badge.text = "⚠ SELF-BLAST DANGER!"
					preview_badge.add_theme_color_override("font_color", Color("#fca5a5"))
					preview_badge.position = _grid_to_world(ig_gp) + Vector2(-62, -38 + _elev_y_offset(_get_elev(ig_gp)))
					preview_badge.visible = true
				elif danger_tiles.size() > 1:
					preview_badge.text = "💥 BLAST ZONE (%d tiles)" % danger_tiles.size()
					preview_badge.add_theme_color_override("font_color", Color("#fde047"))
					preview_badge.position = _grid_to_world(ig_gp) + Vector2(-62, -38 + _elev_y_offset(_get_elev(ig_gp)))
					preview_badge.visible = true
			return
		elif tkk == "BEAM_LIGHTNING" and gp != pp:
			var bdir := Vector2i(signi(diff.x), 0) if absi(diff.x) >= absi(diff.y) else Vector2i(0, signi(diff.y))
			if bdir != Vector2i.ZERO:
				var tr_l: Dictionary = SpellStack.trace_beam(pp, bdir, 16, walls, entities, _get_closed_doors_dict())
				var bpts_l: Array = tr_l.get("path", [])
				if bpts_l.size() >= 2:
					var lwpts := PackedVector2Array()
					for bp_l in bpts_l:
						lwpts.append(_grid_to_world(bp_l) + Vector2(0.0, _elev_y_offset(_get_elev(bp_l))))
					preview_line.points = lwpts
					preview_line.default_color = Color("#38bdf8")
					if preview_line.material is ShaderMaterial:
						(preview_line.material as ShaderMaterial).set_shader_parameter("glow_color", Color(0.22, 0.78, 1.0, 0.90))
					preview_line.visible = true
				var shock_set: Dictionary = {}
				var blast_seeds_l: Array[Vector2i] = []
				for bp_l in bpts_l:
					if air_gases.has(bp_l):
						blast_seeds_l.append(bp_l)
					if is_tile_conductive_surface(bp_l) and not shock_set.has(bp_l):
						var net_w: Array[Vector2i] = get_conductive_network(bp_l, false)
						if net_w.size() >= 2 or is_foundry_metal_plate_at(bp_l):
							for nw in net_w:
								shock_set[nw] = true
				var l_hits: Array = tr_l.get("hits", [])
				if l_hits.size() > 0:
					var h0: Dictionary = l_hits[0]
					if str(h0.get("prop_kind", "")) == "OIL_CASK":
						for bt_c in elemental.get_blast_tiles(h0["pos"], 1):
							blast_seeds_l.append(bt_c)
					elif str(h0.get("prop_kind", "")) == "FORGE_ANVIL":
						for ap_a in elemental.get_anvil_discharge_tiles(h0["pos"]):
							shock_set[ap_a] = true
				var cask_blast_hit: bool = false
				if not blast_seeds_l.is_empty():
					var cb_l: Array[Vector2i] = _collect_fire_chain_danger_tiles(blast_seeds_l)
					if _render_preview_danger_tiles(cb_l, Color(0.98, 0.45, 0.12, 0.22), Color(1.0, 0.65, 0.22, 0.80), pp):
						cask_blast_hit = true
				var shock_arr: Array[Vector2i] = []
				for sk in shock_set.keys():
					shock_arr.append(sk)
				var self_shock: bool = _render_preview_danger_tiles(shock_arr, Color(0.20, 0.75, 1.0, 0.20), Color(0.45, 0.88, 1.0, 0.78), pp)
				if bool(tr_l.get("bounced", false)):
					for bi in range(1, bpts_l.size()):
						if bpts_l[bi] == pp:
							self_shock = true
				if cask_blast_hit or self_shock:
					var self_metal_warn: bool = is_foundry_metal_plate_at(pp) and str(surfaces.get(pp, "")) != "WET"
					preview_badge.text = "⚠ SELF-BLAST DANGER!" if cask_blast_hit else ("⚠ SELF-SHOCK! STEP OFF METAL" if self_metal_warn else "⚠ SELF-SHOCK! STEP OFF WATER")
					preview_badge.add_theme_color_override("font_color", Color("#fca5a5"))
					preview_badge.position = _grid_to_world(pp) + Vector2(-78, -42 + _elev_y_offset(_get_elev(pp)))
					preview_badge.visible = true
			return
		elif tkk == "COAT_WET" or tkk == "COAT_OIL":
			var sp_gp: Vector2i = _resolve_wall_splash_tile(pp, gp, true)
			var sp_el: int = _get_elev(sp_gp)
			var sp_tiles: Array[Vector2i] = []
			for dy_s in range(-1, 2):
				for dx_s in range(-1, 2):
					var stp := sp_gp + Vector2i(dx_s, dy_s)
					if not walls.has(stp) and not chasms.has(stp) and _get_elev(stp) <= sp_el:
						sp_tiles.append(stp)
			var f_c := Color(0.22, 0.74, 0.98, 0.18) if tkk == "COAT_WET" else Color(0.66, 0.34, 0.96, 0.18)
			var b_c := Color(0.45, 0.85, 1.0, 0.70) if tkk == "COAT_WET" else Color(0.80, 0.55, 1.0, 0.70)
			_render_preview_danger_tiles(sp_tiles, f_c, b_c, Vector2i(-99, -99))
			return
		elif tkk == "RADIAL_PUSH":
			var rp_tiles: Array[Vector2i] = []
			for d4_r in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var rtp: Vector2i = gp + d4_r
				if rtp.x >= 0 and rtp.y >= 0 and rtp.x < map_w and rtp.y < map_h:
					rp_tiles.append(rtp)
			_render_preview_danger_tiles(rp_tiles, Color(0.98, 0.72, 0.20, 0.20), Color(1.0, 0.82, 0.35, 0.75), Vector2i(-99, -99))
			return

	# Live Trajectory Preview for Gale Thrust targeting Water / Oil (or blasting water underfoot over a cliff lip!)
	if not targeting_ability.is_empty() and str(targeting_ability.get("kinetic_kind", "")) == "PUSH_TARGET" and gp != pp:
		var surf_gp: String = str(surfaces.get(gp, ""))
		var surf_pp: String = str(surfaces.get(pp, ""))
		var is_mprop: bool = (not ent.is_empty() and ent["kind"] == "PROP" and str(ent.get("prop_kind", "")) in ["BOULDER", "OIL_CASK", "PRISM"])
		var wave_origin: Vector2i = Vector2i(-1, -1)
		var wave_kind: String = ""
		if surf_gp in ["WET", "OIL"] and not is_mprop:
			wave_origin = gp
			wave_kind = surf_gp
		elif surf_pp in ["WET", "OIL"] and ent.is_empty() and not walls.has(gp) and not ramps.has(gp):
			wave_origin = pp
			wave_kind = surf_pp
		if wave_kind != "":
			var wdir := Vector2i(signi(diff.x), 0) if absi(diff.x) >= absi(diff.y) else Vector2i(0, signi(diff.y))
			if wdir != Vector2i.ZERO:
				var wpts := PackedVector2Array([_grid_to_world(wave_origin) + Vector2(0.0, _elev_y_offset(_get_elev(wave_origin)))])
				var cur_w: Vector2i = wave_origin
				var prev_we: int = _get_elev(wave_origin)
				var hits_cliff: bool = false
				var hits_chasm: bool = false
				var end_w: Vector2i = wave_origin
				for _si in range(1, 5):
					var nwp: Vector2i = cur_w + wdir
					if walls.has(nwp) or (doors.has(nwp) and not bool(doors[nwp].get("open", false))):
						break
					if chasms.has(nwp):
						hits_chasm = true
						wpts.append(_grid_to_world(nwp))
						end_w = nwp
						break
					var nwe: int = _get_elev(nwp)
					if nwe > prev_we:
						break
					wpts.append(_grid_to_world(nwp) + Vector2(0.0, _elev_y_offset(nwe)))
					end_w = nwp
					if nwe < prev_we:
						hits_cliff = true
						var spill_p: Vector2i = nwp + wdir
						if not walls.has(spill_p) and not chasms.has(spill_p) and _get_elev(spill_p) <= nwe:
							wpts.append(_grid_to_world(spill_p) + Vector2(0.0, _elev_y_offset(_get_elev(spill_p))))
							end_w = spill_p
						break
					cur_w = nwp
					prev_we = nwe
				if wpts.size() >= 2:
					preview_line.points = wpts
					var is_w: bool = (wave_kind == "WET")
					var wave_col: Color = Color("#38bdf8") if is_w else Color("#c084fc")
					preview_line.default_color = wave_col
					if preview_line.material is ShaderMaterial:
						(preview_line.material as ShaderMaterial).set_shader_parameter("glow_color", Color(wave_col.r, wave_col.g, wave_col.b, 0.94))
					if hits_chasm:
						preview_badge.text = "🌊 CHASM SPILL!" if is_w else "🛢 CHASM SPILL!"
					elif hits_cliff:
						preview_badge.text = "🌊 WATERFALL DELUGE!" if is_w else "🛢 OIL CASCADE!"
					else:
						preview_badge.text = "🌊 TIDAL SURGE!" if is_w else "🛢 OIL WAVE!"
					preview_badge.position = _grid_to_world(end_w) + Vector2(-56, -38 + _elev_y_offset(_get_elev(end_w)))
					preview_line.visible = true
					preview_badge.visible = true
					return

	if ent.is_empty():
		return
	# When hovering a volatile Powder-Bearer, Oil Cask, or adjacent Brazier, preview its exact 3x3 blast footprint!
	var is_adj_any: bool = (_entity_chebyshev_dist(ent, pp) <= 1 and ent != player_ent)
	var ent_pk: String = str(ent.get("prop_kind", ""))
	if bool(ent.get("volatile_keg", false)) and visible_tiles.has(gp) and not shove_mode:
		var pb_tiles: Array[Vector2i] = _collect_fire_chain_danger_tiles(elemental.get_blast_tiles(gp, 1))
		var pb_self: bool = _render_preview_danger_tiles(pb_tiles, Color(0.98, 0.45, 0.14, 0.20), Color(1.0, 0.64, 0.22, 0.78), pp)
		if pb_self and is_adj_any:
			preview_badge.text = "⚠ VOLATILE KEG (3×3) — SHOVE AWAY!"
			preview_badge.add_theme_color_override("font_color", Color("#fca5a5"))
			preview_badge.position = _grid_to_world(gp) + Vector2(-82, -40 + _elev_y_offset(_get_elev(gp)))
			preview_badge.visible = true
	elif ent_pk == "BRAZIER" and is_adj_any and not shove_mode:
		var tip_p_prev: Vector2i = gp + Vector2i(signi(diff.x), signi(diff.y))
		if walls.has(tip_p_prev) or (doors.has(tip_p_prev) and not bool(doors[tip_p_prev].get("open", false))):
			tip_p_prev = gp
		var bz_base: Array[Vector2i] = elemental.get_blast_tiles(tip_p_prev, 1, {pp: true})
		var bz_tiles: Array[Vector2i] = _collect_fire_chain_danger_tiles(bz_base)
		var bz_self: bool = _render_preview_danger_tiles(bz_tiles, Color(0.98, 0.50, 0.14, 0.20), Color(1.0, 0.70, 0.24, 0.75), pp)
		if bz_self:
			preview_badge.text = "⚠ TIP BRAZIER — CHAIN SELF-BLAST!"
			preview_badge.add_theme_color_override("font_color", Color("#fca5a5"))
		else:
			preview_badge.text = "🔥 TIP BRAZIER (SAFE)"
			preview_badge.add_theme_color_override("font_color", Color("#fde047"))
		preview_badge.position = _grid_to_world(tip_p_prev) + Vector2(-62, -36 + _elev_y_offset(_get_elev(tip_p_prev)))
		preview_badge.visible = true
		return
	elif ent_pk == "CRUMBLING_PILLAR" and is_adj_any and not shove_mode:
		var chip_d_p: int = 6 + int(player_ent.get("str_bonus", 3))
		if int(ent.get("hp", 14)) <= chip_d_p:
			var pil_tiles: Array[Vector2i] = elemental.get_blast_tiles(gp, 1)
			var pil_self: bool = _render_preview_danger_tiles(pil_tiles, Color(0.95, 0.62, 0.20, 0.20), Color(1.0, 0.74, 0.28, 0.78), pp)
			preview_badge.text = "⚠ COLLAPSE ROCKFALL (YOU'RE IN RANGE!)" if pil_self else "🏛 PILLAR COLLAPSE (3×3)"
			preview_badge.add_theme_color_override("font_color", Color("#fca5a5") if pil_self else Color("#fde047"))
			preview_badge.position = _grid_to_world(gp) + Vector2(-72, -38 + _elev_y_offset(_get_elev(gp)))
			preview_badge.visible = true
			return
	if not is_adj_any:
		return
	var shove_d := Vector2i(signi(diff.x), signi(diff.y))
	if shove_d == Vector2i.ZERO:
		return
	var is_cask_or_boulder: bool = (ent.get("kind") == "PROP" and str(ent.get("prop_kind", "")) in ["OIL_CASK", "BOULDER"])
	if not shove_mode and not is_cask_or_boulder:
		return
	var max_shove_steps: int = maxi(3, 2 + int(player_ent.get("str_bonus", 3))) + (2 if _has_relic("RELIC_TITAN_KNUCKLES") else 0)
	var base_shove_f: int = int(player_ent.get("str_bonus", 3)) + (2 if _has_relic("RELIC_TITAN_KNUCKLES") else 0)
	var pred: Dictionary = ComboEngine.predict_shove_path(ent["pos"], shove_d, max_shove_steps, walls, chasms, surfaces, entities, ent, doors, elevation, ramps, liquid_volume, base_shove_f, weak_ledges)
	var outcome: String = str(pred["outcome"])
	if outcome == "IMMOVABLE":
		if shove_mode:
			preview_badge.text = "⛔ IMMOVABLE!"
			preview_badge.position = _grid_to_world(gp) + Vector2(-42, -36 + _elev_y_offset(_get_elev(gp)))
			preview_badge.visible = true
		return
	var pts: Array = pred["points"]
	if pts.size() < 2:
		return
	var lpts := PackedVector2Array()
	for p in pts:
		lpts.append(_grid_to_world(p) + Vector2(0.0, _elev_y_offset(_get_elev(p))))
	preview_line.points = lpts
	match outcome:
		"CHAIN_BLAST":
			preview_line.default_color = Color("#f97316")
			preview_badge.text = "💥 CHAIN BLAST!"
		"CHASM_KILL":
			preview_line.default_color = Color("#c084fc")
			preview_badge.text = "💀 CHASM KILL!"
		"DOMINO":
			preview_line.default_color = Color("#fde047")
			preview_badge.text = "⚡ DOMINO IMPACT!"
		"BREACH":
			preview_line.default_color = Color("#fbbf24")
			preview_badge.text = "💥 BREACH WALL!"
		"PILLAR_COLLAPSE":
			preview_line.default_color = Color("#f97316")
			preview_badge.text = "🏛 PILLAR COLLAPSE!"
		"PIPE_RUPTURE":
			preview_line.default_color = Color("#38bdf8")
			preview_badge.text = "💧 PIPE RUPTURE!"
		"CLIFF_SLAM":
			if ent_pk == "OIL_CASK":
				preview_line.default_color = Color("#c084fc")
				preview_badge.text = "🛢 SHATTER & SPILL OIL!"
			else:
				preview_line.default_color = Color("#fb923c")
				preview_badge.text = "⛰ CLIFF SLAM!"
		"SLAM":
			if ent_pk == "OIL_CASK":
				preview_line.default_color = Color("#c084fc")
				preview_badge.text = "🛢 SHATTER & SPILL OIL!"
			else:
				preview_line.default_color = Color("#fb923c")
				preview_badge.text = "💥 WALL SLAM!"
		"CLIFF_DROP":
			if ent_pk == "OIL_CASK":
				preview_line.default_color = Color("#c084fc")
				preview_badge.text = "🛢 SHATTER & SPILL OIL!"
			else:
				preview_line.default_color = Color("#f43f5e")
				preview_badge.text = "⬇ CLIFF DROP!"
		"DOOR_CRASH":
			preview_line.default_color = Color("#fbbf24")
			preview_badge.text = "🚪 DOOR CRASH!"
		"PRISM_BOUNCE":
			preview_line.default_color = Color("#38bdf8")
			preview_badge.text = "◇ 90° BOUNCE!"
		_:
			preview_line.default_color = Color("#7dd3fc")
			preview_badge.text = "❄ SLIDE"
	if bool(pred.get("ledge_collapse", false)):
		preview_badge.text = "%s · ⛰ LEDGE!" % preview_badge.text
	if preview_line.material is ShaderMaterial:
		var pc: Color = preview_line.default_color
		(preview_line.material as ShaderMaterial).set_shader_parameter("glow_color", Color(pc.r, pc.g, pc.b, 0.95))
	var tot_t: int = int(pred.get("total_turns", 1))
	if tot_t >= 2:
		preview_badge.text = "%s (%dt)" % [preview_badge.text, tot_t]
		var t_marks: Array = pred.get("turn_marks", [])
		for tm in t_marks:
			var t_idx: int = int(tm["turn"])
			var t_pos: Vector2i = tm["pos"]
			var tlbl := Label.new()
			tlbl.text = _turn_circle_glyph(t_idx)
			tlbl.add_theme_font_size_override("font_size", 14)
			tlbl.add_theme_color_override("font_color", Color("#fef08a"))
			_style_outlined_label(tlbl, 4)
			tlbl.position = _grid_to_world(t_pos) + Vector2(-7.0, -18.0 + _elev_y_offset(_get_elev(t_pos)))
			tlbl.z_index = 25
			fx_layer.add_child(tlbl)
			preview_turn_labels.append(tlbl)
	var end_p: Vector2i = pred["end_pos"]
	if outcome == "CHAIN_BLAST":
		var cb_tiles: Array[Vector2i] = _collect_fire_chain_danger_tiles(elemental.get_blast_tiles(end_p, 1))
		if _render_preview_danger_tiles(cb_tiles, Color(0.98, 0.45, 0.14, 0.22), Color(1.0, 0.65, 0.22, 0.80), pp):
			preview_badge.text = "⚠ CHAIN BLAST (YOU'RE IN RANGE!)"
			preview_badge.add_theme_color_override("font_color", Color("#fca5a5"))
		else:
			preview_badge.add_theme_color_override("font_color", Color("#fde047"))
	elif outcome == "PILLAR_COLLAPSE":
		var pc_tiles: Array[Vector2i] = elemental.get_blast_tiles(end_p, 1)
		if _render_preview_danger_tiles(pc_tiles, Color(0.95, 0.62, 0.20, 0.20), Color(1.0, 0.74, 0.28, 0.78), pp):
			preview_badge.text = "⚠ ROCKFALL (YOU'RE IN RANGE!)"
			preview_badge.add_theme_color_override("font_color", Color("#fca5a5"))
		else:
			preview_badge.add_theme_color_override("font_color", Color("#fde047"))
	else:
		preview_badge.add_theme_color_override("font_color", Color("#fde047"))
	preview_badge.position = _grid_to_world(end_p) + Vector2(-42, -36 + _elev_y_offset(_get_elev(end_p)))
	preview_line.visible = true
	preview_badge.visible = true

func _update_hover_inspector(gp: Vector2i, ent: Dictionary, surf: String) -> void: ui.update_hover_inspector(gp, ent, surf)
func _get_all_heroes() -> Array: return DataDB.all_heroes

func start_crucible_descent(hero_id: String = "", from_title: bool = false) -> void:
	if from_title and slice_director != null:
		_pending_intro_pan = false
		intro_pan_active = false
		if slice_director.can_reuse_loaded_foundry_slice(hero_id):
			for hc_t in hud_chrome_nodes:
				if hc_t != null and is_instance_valid(hc_t):
					hc_t.visible = not clip_mode
			if wow_ui != null and is_instance_valid(wow_ui):
				wow_ui.visible = true
			if sfx != null:
				if sfx.has_method("set_boss_music"):
					sfx.set_boss_music("")
				sfx.stop_all_loops(0.1)
				sfx.set_low_hp_blend(0.0)
				if _boot_init_done:
					sfx.set_music_state("EXPLORE", 0.0)
			var is_3d_t: bool = diorama_3d_enabled and diorama_3d != null and diorama_3d.active
			slice_director.sync_2d_bypass_state(is_3d_t)
			slice_director.enforce_play_mode_chrome()
			slice_director.begin_title_fly_in()
			return
		slice_director.enforce_play_mode_chrome()
		slice_director.start_foundry_slice(hero_id)
		_pending_intro_pan = false
		intro_pan_active = false
		slice_director.begin_title_fly_in()
		slice_director.enforce_play_mode_chrome()
		return
	if slice_director != null:
		slice_director.enforce_play_mode_chrome()
		slice_director.start_foundry_slice(hero_id)
		slice_director.enforce_play_mode_chrome()
	else:
		_start_new_run(CAMPAIGN_OPENING_MAP_SLUG)

func _start_new_run(campaign_map_slug: String = "") -> void:
	if ui != null:
		ui.dismiss_modal_overlay()
	elif modal_overlay != null:
		modal_overlay.visible = false
	is_puzzle_mode = false
	is_sandbox_mode = false
	is_map_maker_mode = false
	if slice_director != null:
		slice_director.enforce_play_mode_chrome()
	active_campaign_map_slug = campaign_map_slug.strip_edges()
	active_difficulty = 1
	if map_maker_ui != null:
		map_maker_ui.set_visible_all(false)
	for hc_r in hud_chrome_nodes:
		if hc_r != null and is_instance_valid(hc_r):
			hc_r.visible = not clip_mode
	if realtime != null:
		realtime.rmb_ability = {}
		realtime.rmb_is_belt = false
	if sandbox_ui != null:
		sandbox_ui.set_visible_all(false)
	if DataDB.all_heroes.size() > 0:
		selected_hero_idx = clampi(selected_hero_idx, 0, DataDB.all_heroes.size() - 1)
		hero_data = DataDB.all_heroes[selected_hero_idx]
	else:
		hero_data = {"heroName": "Kaelen", "gender": "MALE", "colors": ["R", "W"], "stats": {"str": 3, "dex": 3, "con": 3, "int": 3, "will": 2}}

	var hid_run: String = str(hero_data.get("id", "sun_vanguard"))
	hero_profile = AbilitySystem.get_hero_combat_profile(hid_run)
	shared_abilities = AbilitySystem.get_shared_abilities()
	hero_abilities = AbilitySystem.get_hero_abilities(hid_run)
	hero_passive = AbilitySystem.get_hero_passive(hid_run)
	active_spell_bar = AbilitySystem.get_starting_spell_bar(hid_run)
	unlocked_spell_ids.clear()
	for sp_s in active_spell_bar:
		unlocked_spell_ids[str(sp_s.get("id", ""))] = true
	active_relics.clear()
	active_relic_ids.clear()
	belt_items = AbilitySystem.get_hero_starter_belt(hid_run)
	active_belt_idx = 0
	ability_cooldowns.clear()
	targeting_ability = {}
	targeting_is_belt = false
	spell_stack.clear()
	pending_enemy_step4 = false
	in_enemy_turn = false
	unwinding_stack = false
	stack_reactions_used = 0
	forge_weapon_lvl = 0
	forge_armor_lvl = 0
	forge_ring_lvl = 0
	monsters_slain = 0
	spells_cast = 0
	depth = 1
	turn_num = 1
	floor_turns = 0
	floor_dread = 0
	floor_dmg_taken = 0
	floor_combos = 0
	floor_kills = 0
	lantern_lit = true
	has_crown = false
	combat_log_history.clear()
	xp_total = 0
	hero_level = 1
	pending_level_ups = 0
	unlocked_combos.clear()
	ability_morphs.clear()
	braced = false
	shove_mode = false
	if emergent_chains != null:
		emergent_chains.reset_run()

	var stats: Dictionary = hero_data.get("stats", {})
	var st_str: int = int(stats.get("str", 3))
	var st_dex: int = int(stats.get("dex", 3))
	var st_con: int = int(stats.get("con", 3))
	var st_arc: int = int(stats.get("arc", stats.get("int", 3)))
	var base_hp: int = int(hero_profile.get("max_hp", 24 + st_con * 4))
	var base_arm: int = int(hero_profile.get("armor", 2))
	player_ent = {
		"id": "player",
		"hero_id": hid_run,
		"kind": "PLAYER",
		"name": str(hero_data.get("heroName", "Hero")),
		"pos": Vector2i(2, 2),
		"hp": base_hp,
		"max_hp": base_hp,
		"ward": 0,
		"atk": 4 + st_dex,
		"eva": 3 + st_dex,
		"armor": base_arm,
		"str_bonus": st_str,
		"dex": st_dex,
		"con": st_con,
		"arc": st_arc,
		"inertia_cap_bonus": 0,
		"light_color": Color("#ffbe6b"),
		"light_energy": 1.95,
		"light_scale": 4.0,
	}

	_generate_and_build_floor()
	_last_mm_editing_audio = -1
	if sfx != null:
		if sfx.has_method("set_boss_music"):
			sfx.set_boss_music("")
		sfx.stop_all_loops(0.1)
		sfx.set_low_hp_blend(0.0)
		if _boot_init_done:
			sfx.set_music_state("EXPLORE", 0.0)
	if _boot_init_done and intro_pan_enabled:
		_pending_intro_pan = true
	if hid_run == "crag_forge":
		_log("⚔ %s [%s] — Pure Steel Start! LMB Cleave/Hold · RMB Guard/Parry · E Kick · [U] on Level-Up!" % [player_ent["name"], str(hero_profile.get("quirk_name", "Crucible Hero"))])
	else:
		_log("⚔ %s [%s] — 1–%d Starting Spells · Draft new spells at Leyline Shrines & Floor Clears!" % [player_ent["name"], str(hero_profile.get("quirk_name", "Crucible Hero")), active_spell_bar.size()])
	if slice_director != null:
		slice_director.enforce_play_mode_chrome()

func _start_puzzle_trial(trial_num: int = 1) -> void:
	if ui != null:
		ui.dismiss_modal_overlay()
	elif modal_overlay != null:
		modal_overlay.visible = false
	is_puzzle_mode = true
	is_sandbox_mode = false
	is_map_maker_mode = false
	active_campaign_map_slug = ""
	if sandbox_ui != null:
		sandbox_ui.set_visible_all(false)
	if map_maker_ui != null:
		map_maker_ui.set_visible_all(false)
	for hc_p in hud_chrome_nodes:
		if hc_p != null and is_instance_valid(hc_p):
			hc_p.visible = not clip_mode
	current_trial_num = trial_num
	if DataDB.all_heroes.size() > 0:
		selected_hero_idx = clampi(selected_hero_idx, 0, DataDB.all_heroes.size() - 1)
		hero_data = DataDB.all_heroes[selected_hero_idx]
	else:
		hero_data = {"heroName": "Kaelen", "gender": "MALE", "colors": ["R", "W"], "stats": {"str": 3, "dex": 3, "con": 3, "int": 3, "will": 2}}

	var hid_puz: String = str(hero_data.get("id", "sun_vanguard"))
	hero_profile = AbilitySystem.get_hero_combat_profile(hid_puz)
	shared_abilities = AbilitySystem.get_shared_abilities()
	hero_abilities = AbilitySystem.get_hero_abilities(hid_puz)
	hero_passive = AbilitySystem.get_hero_passive(hid_puz)
	# Puzzle Trials grant all 4 Elemental Fundamentals + 2 Hero Signature Spells so every trial stays 100% solvable!
	active_spell_bar = []
	unlocked_spell_ids.clear()
	for sh_p in shared_abilities:
		active_spell_bar.append((sh_p as Dictionary).duplicate(true))
		unlocked_spell_ids[str(sh_p.get("id", ""))] = true
	for hi_p in range(mini(2, hero_abilities.size())):
		var hab_p: Dictionary = hero_abilities[hi_p]
		active_spell_bar.append(hab_p.duplicate(true))
		unlocked_spell_ids[str(hab_p.get("id", ""))] = true
	active_relics.clear()
	active_relic_ids.clear()
	belt_items = AbilitySystem.get_starter_belt()
	ability_cooldowns.clear()
	targeting_ability = {}
	targeting_is_belt = false
	spell_stack.clear()
	pending_enemy_step4 = false
	in_enemy_turn = false
	unwinding_stack = false
	stack_reactions_used = 0
	depth = 1
	turn_num = 1
	floor_turns = 0
	floor_dread = 0
	floor_dmg_taken = 0
	floor_combos = 0
	floor_kills = 0
	lantern_lit = true
	has_crown = false
	hero_level = 1
	pending_level_ups = 0
	unlocked_combos.clear()
	ability_morphs.clear()
	braced = false
	shove_mode = false
	if emergent_chains != null:
		emergent_chains.reset_run()
	combat_log_history.clear()

	var stats: Dictionary = hero_data.get("stats", {})
	var st_str: int = int(stats.get("str", 3))
	var st_dex: int = int(stats.get("dex", 3))
	var st_con: int = int(stats.get("con", 3))
	var st_arc: int = int(stats.get("arc", stats.get("int", 3)))
	var base_hp: int = int(hero_profile.get("max_hp", 24 + st_con * 4))
	var base_arm: int = int(hero_profile.get("armor", 2))
	player_ent = {
		"id": "player",
		"kind": "PLAYER",
		"name": str(hero_data.get("heroName", "Hero")),
		"pos": Vector2i(4, 7),
		"hp": base_hp,
		"max_hp": base_hp,
		"ward": 0,
		"atk": 4 + st_dex,
		"eva": 3 + st_dex,
		"armor": base_arm,
		"str_bonus": st_str,
		"dex": st_dex,
		"con": st_con,
		"arc": st_arc,
		"inertia_cap_bonus": 0,
		"light_color": Color("#ffbe6b"),
		"light_energy": 2.05,
		"light_scale": 4.4,
	}

	_generate_and_build_floor()
	_last_mm_editing_audio = -1
	if sfx != null:
		sfx.stop_all_loops(0.1)
		sfx.set_low_hp_blend(0.0)
		sfx.set_music_state("EXPLORE", 0.0)
	if intro_pan_enabled:
		_pending_intro_pan = true
	_log("🧩 TRIAL I: THE CRUCIBLE CROSSING (Zero Enemies!) — Use physics, boulders, fire, & 90° Prisms to cross the chamber to the Golden Stairs!")

func start_sandbox_mode(hero_idx: int = -1) -> void:
	is_puzzle_mode = false
	is_sandbox_mode = true
	is_map_maker_mode = false
	active_campaign_map_slug = ""
	if map_maker_ui != null:
		map_maker_ui.set_visible_all(false)
	for hc_s in hud_chrome_nodes:
		if hc_s != null and is_instance_valid(hc_s):
			hc_s.visible = not clip_mode
	if realtime != null:
		realtime.rmb_ability = {}
		realtime.rmb_is_belt = false
	realtime_mode = true
	intro_pan_active = false
	_pending_intro_pan = false
	if ui != null:
		ui.dismiss_modal_overlay()
	elif modal_overlay != null:
		modal_overlay.visible = false
	if DataDB.all_heroes.size() > 0:
		if hero_idx >= 0:
			selected_hero_idx = clampi(hero_idx, 0, DataDB.all_heroes.size() - 1)
		else:
			selected_hero_idx = clampi(selected_hero_idx, 0, DataDB.all_heroes.size() - 1)
		hero_data = DataDB.all_heroes[selected_hero_idx]
	else:
		hero_data = {"heroName": "Kaelen", "gender": "MALE", "colors": ["R", "W"], "stats": {"str": 3, "dex": 3, "con": 3, "int": 3, "will": 2}}

	var hid_sb: String = str(hero_data.get("id", "sun_vanguard"))
	hero_profile = AbilitySystem.get_hero_combat_profile(hid_sb)
	shared_abilities = AbilitySystem.get_shared_abilities()
	hero_abilities = AbilitySystem.get_hero_abilities(hid_sb)
	hero_passive = AbilitySystem.get_hero_passive(hid_sb)
	active_relics.clear()
	active_relic_ids.clear()
	belt_items = AbilitySystem.get_starter_belt()
	ability_cooldowns.clear()
	targeting_ability = {}
	targeting_is_belt = false
	spell_stack.clear()
	depth = 1
	turn_num = 1
	floor_turns = 0
	floor_dread = 0
	floor_dmg_taken = 0
	floor_combos = 0
	floor_kills = 0
	lantern_lit = true
	has_crown = false
	hero_level = 1
	pending_level_ups = 0
	unlocked_combos.clear()
	ability_morphs.clear()
	braced = false
	shove_mode = false
	if emergent_chains != null:
		emergent_chains.reset_run()
	combat_log_history.clear()

	var stats: Dictionary = hero_data.get("stats", {})
	var st_str: int = int(stats.get("str", 3))
	var st_dex: int = int(stats.get("dex", 3))
	var st_con: int = int(stats.get("con", 3))
	var st_arc: int = int(stats.get("arc", stats.get("int", 3)))
	var base_hp: int = int(hero_profile.get("max_hp", 24 + st_con * 4))
	var base_arm: int = int(hero_profile.get("armor", 2))
	player_ent = {
		"id": "player",
		"kind": "PLAYER",
		"name": str(hero_data.get("heroName", "Hero")),
		"pos": Vector2i(20, 14),
		"hp": base_hp,
		"max_hp": base_hp,
		"ward": 0,
		"atk": 4 + st_dex,
		"eva": 3 + st_dex,
		"armor": base_arm,
		"str_bonus": st_str,
		"dex": st_dex,
		"con": st_con,
		"arc": st_arc,
		"inertia_cap_bonus": 0,
		"light_color": Color("#ffbe6b"),
		"light_energy": 2.05,
		"light_scale": 4.4,
	}

	if sandbox != null:
		sandbox.reset_session_state()
		sandbox.load_spell_preset("KINETIC")
	_generate_and_build_floor()
	_last_mm_editing_audio = -1
	if sfx != null:
		sfx.stop_all_loops(0.1)
		sfx.set_low_hp_blend(0.0)
		sfx.set_music_state("EXPLORE", 0.0)
	if sandbox != null:
		sandbox._reveal_entire_arena()
	if obj_panel != null and is_instance_valid(obj_panel):
		obj_panel.visible = false
	if sandbox_ui != null:
		sandbox_ui.drawer_open = true
		sandbox_ui.set_visible_all(true)
	_refresh_hud()
	_log("THE CRUCIBLE PROVING GROUNDS — Press [Tab] for Sandbox Controls, [F1-F6] to hop Bays!")

func start_map_maker_mode(load_slug: String = "", start_in_playtest: bool = false, play_only: bool = false) -> void:
	is_puzzle_mode = false
	is_sandbox_mode = false
	is_map_maker_mode = true
	active_campaign_map_slug = ""
	realtime_mode = true
	intro_pan_active = false
	_pending_intro_pan = false
	if ui != null:
		ui.dismiss_modal_overlay()
	elif modal_overlay != null:
		modal_overlay.visible = false
	if sandbox_ui != null:
		sandbox_ui.set_visible_all(false)
	if DataDB.all_heroes.size() > 0:
		selected_hero_idx = clampi(selected_hero_idx, 0, DataDB.all_heroes.size() - 1)
		hero_data = DataDB.all_heroes[selected_hero_idx]
	var hid_mm: String = str(hero_data.get("id", "crag_forge"))
	hero_profile = AbilitySystem.get_hero_combat_profile(hid_mm)
	shared_abilities = AbilitySystem.get_shared_abilities()
	hero_abilities = AbilitySystem.get_hero_abilities(hid_mm)
	hero_passive = AbilitySystem.get_hero_passive(hid_mm)
	active_spell_bar = AbilitySystem.get_starting_spell_bar(hid_mm)
	unlocked_spell_ids.clear()
	if emergent_chains != null:
		emergent_chains.reset_run()
	for sp_m in active_spell_bar:
		unlocked_spell_ids[str(sp_m.get("id", ""))] = true
	active_relics.clear()
	active_relic_ids.clear()
	belt_items = AbilitySystem.get_hero_starter_belt(hid_mm)
	ability_cooldowns.clear()
	targeting_ability = {}
	targeting_is_belt = false
	hero_level = 1
	pending_level_ups = 0
	unlocked_combos.clear()
	ability_morphs.clear()
	if realtime != null:
		realtime.rmb_ability = {}
		realtime.rmb_is_belt = false
		if not active_spell_bar.is_empty():
			realtime.bind_rmb_ability(active_spell_bar[0], false, true)
	var stats_mm: Dictionary = hero_data.get("stats", {})
	var st_str_mm: int = int(stats_mm.get("str", int(hero_profile.get("base_str", 3))))
	var st_dex_mm: int = int(stats_mm.get("dex", 3))
	var st_con_mm: int = int(stats_mm.get("con", 3))
	var st_arc_mm: int = int(stats_mm.get("arc", 3))
	var base_hp: int = int(hero_profile.get("max_hp", 34))
	var base_arm: int = int(hero_profile.get("armor", 2))
	player_ent = {
		"id": "player", "kind": "PLAYER", "name": str(hero_data.get("heroName", "Hero")),
		"pos": Vector2i(4, 10), "hp": base_hp, "max_hp": base_hp, "ward": 0,
		"atk": 7, "eva": 6, "armor": base_arm, "str_bonus": st_str_mm, "dex": st_dex_mm, "con": st_con_mm, "arc": st_arc_mm,
		"inertia_cap_bonus": 0,
		"light_color": Color("#ffbe6b"), "light_energy": 2.05, "light_scale": 4.4,
	}
	lantern_lit = true
	has_crown = false
	if map_maker != null:
		map_maker.open_session(load_slug)
		if map_maker.has_method("configure_launch_mode"):
			map_maker.call("configure_launch_mode", start_in_playtest, play_only)
		elif start_in_playtest and map_maker.is_editing:
			map_maker.toggle_playtest()
	_last_mm_editing_audio = 1 if (map_maker == null or map_maker.is_editing) else 0
	if sfx != null:
		if sfx.has_method("set_boss_music"):
			sfx.set_boss_music("")
		sfx.stop_all_loops(0.15)
		sfx.set_low_hp_blend(0.0)
		sfx.set_music_state("TITLE" if _last_mm_editing_audio == 1 else "EXPLORE", 0.0)
	if map_maker_ui != null:
		map_maker_ui.drawer_open = (not play_only) and (map_maker == null or map_maker.is_editing)
		map_maker_ui.set_visible_all(true)
	_refresh_hud()
	_log("CRUCIBLE MAP STUDIO — Sculpt in 3D, tune Clockwork Obstacles & Difficulty Layers, press [P] to Playtest instantly!")

func get_living_overseers() -> Array:
	var out: Array = []
	for e in entities:
		if e.get("kind") == "MONSTER" and int(e.get("hp", 0)) > 0 and bool(e.get("is_overseer", false)):
			out.append(e)
	return out

func get_all_seal_locks() -> Array:
	var out: Array = []
	for ob in obstacles:
		if str(ob.get("kind", "")) == "SEAL_LOCK" and not bool(ob.get("destroyed", false)):
			out.append(ob)
	return out

func get_locked_seal_locks() -> Array:
	var out: Array = []
	for ob in obstacles:
		if str(ob.get("kind", "")) == "SEAL_LOCK" and not bool(ob.get("destroyed", false)) and not bool(ob.get("is_open", false)):
			out.append(ob)
	return out

func _has_closed_gate_between(a: Vector2i, b: Vector2i) -> bool:
	if obstacles_sys == null or obstacles.is_empty():
		return false
	var steps: int = maxi(absi(b.x - a.x), absi(b.y - a.y))
	if steps <= 1:
		return false
	for i in range(1, steps):
		var t: float = float(i) / float(steps)
		var p := Vector2i(int(round(lerpf(float(a.x), float(b.x), t))), int(round(lerpf(float(a.y), float(b.y), t))))
		if obstacles_sys.is_tile_blocked_by_obstacle(p):
			return true
	return false

func get_contesting_exit_hostiles(radius_tiles: float = 6.0) -> Array:
	var out: Array = []
	if is_puzzle_mode or is_sandbox_mode:
		return out
	for e in entities:
		if e.get("kind") != "MONSTER" or int(e.get("hp", 0)) <= 0:
			continue
		if str(e.get("alert", "UNWARY")) != "HOSTILE":
			continue
		var ep: Vector2i = e.get("pos", Vector2i(-99, -99))
		if Vector2(ep - stairs_pos).length() > radius_tiles:
			continue
		var has_los: bool = (enemy_ai == null or enemy_ai._has_clear_los(ep, stairs_pos))
		if has_los and not _has_closed_gate_between(ep, stairs_pos):
			out.append(e)
	return out

func trigger_garrison_lockdown(reason: String = "") -> void:
	if garrison_lockdown or is_puzzle_mode or is_sandbox_mode:
		return
	garrison_lockdown = true
	if sfx != null:
		sfx.play_stinger("lockdown")
		sfx.play("lockdown_alarm", -5.5)
		sfx.play("brass_clutch", -6.5, 0.78)
	shake_strength = maxf(shake_strength, 4.0)
	if not player_ent.is_empty():
		_spawn_popup(player_ent["pos"], "⚠ GARRISON LOCKDOWN — BULKHEADS SEALED!", Color("#f43f5e"))
	_spawn_popup(stairs_pos, "⚠ LOCKDOWN ACTIVE!", Color("#f43f5e"))
	_log("⚠ GARRISON LOCKDOWN%s! Security bulkheads slammed shut & pursuit tightened — weight switches or break LOS!" % ((" (" + reason + ")") if reason != "" else ""))
	_activate_foundry_emergency_surge()
	_refresh_hud()

func begin_env_autonomous() -> void:
	_autonomous_env_depth += 1
	if combo != null:
		combo.begin_suppress_credit()

func end_env_autonomous() -> void:
	_autonomous_env_depth = maxi(0, _autonomous_env_depth - 1)
	if combo != null:
		combo.end_suppress_credit()

func is_env_autonomous() -> bool:
	return _autonomous_env_depth > 0

func mark_player_acted(at_tile: Vector2i = Vector2i(-1, -1), alter_radius: int = 0) -> void:
	player_acted_on_floor = true
	if at_tile.x >= 0 and alter_radius >= 0:
		for dy_a in range(-alter_radius, alter_radius + 1):
			for dx_a in range(-alter_radius, alter_radius + 1):
				player_altered_tiles[at_tile + Vector2i(dx_a, dy_a)] = true

func is_monster_player_engaged(ent: Dictionary) -> bool:
	if ent.is_empty() or ent.get("kind") != "MONSTER":
		return false
	if str(ent.get("alert", "UNWARY")) != "UNWARY":
		return true
	if float(ent.get("player_touched_t", 0.0)) > 0.0:
		return true
	if bool(ent.get("damaged_by_player_weapon", false)):
		return true
	var vel_v: Variant = ent.get("vel", Vector2.ZERO)
	if vel_v is Vector2 and (vel_v as Vector2).length() > 45.0:
		return true
	return false

func complete_accident_challenge(cid: String) -> bool:
	if _autonomous_env_depth > 0:
		return false
	for ch in accident_challenges:
		if str(ch.get("id", "")) == cid and not bool(ch.get("done", false)):
			ch["done"] = true
			var rew: int = int(ch.get("reward_slag", 50))
			add_xp(rew, "Accident Challenge")
			if realtime_mode and realtime != null:
				realtime.refund_focus(25.0)
			if sfx != null:
				sfx.play_stinger("challenge_complete")
			if not player_ent.is_empty():
				_spawn_popup(player_ent["pos"], "🏆 %s (+%d Slag!)" % [str(ch.get("title", "Challenge")), rew], Color("#fde047"))
			if ui != null:
				ui.show_challenge_toast(str(ch.get("title", "Accident Challenge")), rew)
			_log("🏆 ACCIDENT CHALLENGE COMPLETE: %s — +%d Crucible Slag & +25 Focus!" % [str(ch.get("title", cid)), rew])
			if not _voice_clean_acc_played_floor and not has_crown and _can_play_narrative_voice():
				_voice_clean_acc_played_floor = true
				if sfx != null and sfx.has_method("play_voice_line"):
					var p_w_acc: Vector2 = player_ent.get("wpos", Vector2.ZERO) if not player_ent.is_empty() else Vector2.ZERO
					sfx.call("play_voice_line", "gideon_clean_accident_01", p_w_acc, {"hero_id": str(hero_data.get("id", "sun_vanguard")), "depth": depth})
				if wow_ui != null and wow_ui.has_method("show_tether_whisper"):
					wow_ui.show_tether_whisper("A tragic structural failure. Nothing you did at all.", 4.6)
			_refresh_hud()
			return true
	return false

func _build_acoustic_dist_map(origin: Vector2i, max_tiles: float) -> Dictionary:
	# Single bounded room-aware 8-way acoustic propagation from origin (shared across all listeners!).
	var dist_map: Dictionary = {origin: 0.0}
	var queue: Array[Vector2i] = [origin]
	var head: int = 0
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	]
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		var cur_d: float = float(dist_map[cur])
		if cur_d >= max_tiles:
			continue
		for d in dirs:
			var np: Vector2i = cur + d
			if np.x < 0 or np.y < 0 or np.x >= map_w or np.y >= map_h:
				continue
			if walls.has(np):
				continue
			if doors.has(np) and not bool(doors[np].get("open", false)):
				continue
			if d.x != 0 and d.y != 0:
				var ox := Vector2i(cur.x + d.x, cur.y)
				var oy := Vector2i(cur.x, cur.y + d.y)
				var bx: bool = walls.has(ox) or (doors.has(ox) and not bool(doors[ox].get("open", false)))
				var by: bool = walls.has(oy) or (doors.has(oy) and not bool(doors[oy].get("open", false)))
				if bx and by:
					continue
			var step_c: float = 1.4142 if (d.x != 0 and d.y != 0) else 1.0
			var nd: float = cur_d + step_c
			if nd > max_tiles + 0.001:
				continue
			if not dist_map.has(np) or nd < float(dist_map[np]) - 0.001:
				dist_map[np] = nd
				queue.append(np)
	return dist_map

func compute_acoustic_distance(origin: Vector2i, target: Vector2i, max_tiles: float) -> float:
	# Bounded room-aware acoustic propagation: open air & Abyssal Chasms carry sound cleanly,
	# while solid stone walls and CLOSED Wood/Iron doors seal rooms until opened or breached!
	if origin == target:
		return 0.0
	var straight_tiles: float = Vector2(target - origin).length()
	if straight_tiles > max_tiles + 0.5:
		return INF
	var dist_map: Dictionary = _build_acoustic_dist_map(origin, max_tiles)
	return float(dist_map.get(target, INF))

func alert_noise_grid(origin: Vector2i, radius_tiles: float) -> int:
	if realtime_mode and realtime != null and realtime.apex != null and realtime.apex.is_noise_muted():
		return 0
	if living != null and _autonomous_env_depth == 0 and player_acted_on_floor and living.is_active_foundry():
		living.notify_combat_noise(origin, radius_tiles)
	var candidates: Array = []
	var max_euclid_sq: float = (radius_tiles + 2.5) * (radius_tiles + 2.5)
	for e in entities:
		if e.get("kind") != "MONSTER" or int(e.get("hp", 0)) <= 0:
			continue
		if str(e.get("alert", "UNWARY")) == "HOSTILE":
			continue
		var ep_chk: Vector2i = e["pos"]
		var d_dx: float = float(ep_chk.x - origin.x)
		var d_dy: float = float(ep_chk.y - origin.y)
		if (d_dx * d_dx + d_dy * d_dy) <= max_euclid_sq:
			candidates.append(e)
	if candidates.is_empty():
		return 0
	# Compute ONE shared acoustic distance field for all candidate monsters (10-15x faster than per-monster-tile BFS!)
	var dist_map: Dictionary = _build_acoustic_dist_map(origin, radius_tiles)
	var orig_w: Vector2 = _grid_to_world(origin)
	var woken: int = 0
	var immediate_tiles: float = minf(5.5, radius_tiles)
	for e in candidates:
		var cur_st: String = str(e.get("alert", "UNWARY"))
		var ep: Vector2i = e["pos"]
		var sz_e: int = int(e.get("size_tiles", 1))
		var ac_dist: float = INF
		for dy_a in range(sz_e):
			for dx_a in range(sz_e):
				var fp_a := Vector2i(ep.x + dx_a, ep.y + dy_a)
				var d_fp: float = float(dist_map.get(fp_a, INF))
				if d_fp < ac_dist:
					ac_dist = d_fp
		if ac_dist == INF or ac_dist > radius_tiles:
			continue
		if not realtime_mode or realtime == null:
			if cur_st == "UNWARY":
				e["alert"] = "HOSTILE"
				e["idle_activity"] = ""
				_update_alert_badge(e)
				woken += 1
			continue
		if ac_dist <= immediate_tiles:
			e["alert"] = "HOSTILE"
			e["ai_state"] = "CHASE"
			e["idle_activity"] = ""
			_update_alert_badge(e)
			woken += 1
		elif ac_dist <= radius_tiles:
			var already_inv_here: bool = (cur_st == "INVESTIGATING" and (e.get("investigate_pos", Vector2.ZERO) as Vector2).distance_to(orig_w) < 32.0)
			e["alert"] = "INVESTIGATING"
			e["ai_state"] = "INVESTIGATE"
			e["idle_activity"] = ""
			e["investigate_pos"] = orig_w
			e["investigate_wait"] = 2.4
			e["investigate_timeout"] = 6.5
			e["nav_path"] = []
			e["nav_repath_timer"] = 0.0
			_update_alert_badge(e)
			if not already_inv_here:
				_spawn_popup(ep, "❓ Noise!", Color("#fde047"))
			woken += 1
	return woken

func mark_fluid_geom_dirty() -> void:
	fluid_geom_rev += 1

func begin_sim_batch() -> void:
	_batch_depth += 1

func end_sim_batch() -> void:
	if _batch_depth <= 0:
		return
	_batch_depth -= 1
	if _batch_depth == 0:
		flush_sim_batch()

func mark_fov_dirty() -> void:
	if _batch_depth > 0:
		_fov_dirty = true
	else:
		_recompute_fov_and_minimap()

func queue_noise_alert(origin: Vector2i, radius_tiles: float) -> void:
	if _batch_depth > 0:
		if not _batch_noise_pending or radius_tiles >= _batch_noise_radius:
			_batch_noise_origin = origin
			_batch_noise_radius = maxf(_batch_noise_radius, radius_tiles)
			_batch_noise_pending = true
	else:
		alert_noise_grid(origin, radius_tiles)

func flush_sim_batch() -> void:
	if _batch_noise_pending:
		var no_orig: Vector2i = _batch_noise_origin
		var no_rad: float = _batch_noise_radius
		_batch_noise_pending = false
		_batch_noise_radius = 0.0
		alert_noise_grid(no_orig, no_rad)
	if _fov_dirty:
		_fov_dirty = false
		_recompute_fov_and_minimap()

func mark_arch_tile_dirty(p: Vector2i) -> void:
	fluid_geom_rev += 1
	if diorama_3d != null and diorama_3d.active:
		if diorama_3d.has_method("mark_arch_tile_dirty"):
			diorama_3d.mark_arch_tile_dirty(p)
		elif diorama_3d.has_method("rebuild_static_architecture_3d"):
			diorama_3d.rebuild_static_architecture_3d()
		if diorama_3d.has_method("mark_gi_dirty"):
			diorama_3d.call("mark_gi_dirty", true)

func mark_carpet_burn_dirty() -> void:
	if diorama_3d != null:
		if diorama_3d.has_method("mark_carpet_burn_dirty"):
			diorama_3d.mark_carpet_burn_dirty()
		elif diorama_3d.has_method("sync_carpet_burn_texture"):
			diorama_3d.sync_carpet_burn_texture()

func mark_nav_dirty() -> void:
	if realtime != null:
		realtime.mark_nav_dirty()

func trigger_impact_flash(strength: float = 1.0, zoom_punch: float = 0.075) -> void:
	if diorama_3d != null and diorama_3d.has_method("trigger_impact_flash"):
		diorama_3d.call("trigger_impact_flash", strength, zoom_punch)

func trigger_directional_camera_impulse(dir_2d: Vector2, magnitude: float, is_seismic: bool = false) -> void:
	if not dir_2d.is_finite() or not is_finite(magnitude):
		return
	var motion_k: float = 0.25 if reduced_motion_enabled else 1.0
	if is_seismic:
		shake_strength = maxf(shake_strength, magnitude * motion_k)
		return
	var d: Vector2 = dir_2d.normalized() if dir_2d.length_squared() > 0.0001 else Vector2.RIGHT
	_cam_spring_vel = (_cam_spring_vel + d * clampf(magnitude, 0.5, 16.0) * 18.0 * motion_k).limit_length(240.0)
	if diorama_3d != null and diorama_3d.has_method("trigger_directional_punch_3d"):
		diorama_3d.call("trigger_directional_punch_3d", d, magnitude)

func set_reduced_motion(on: bool) -> void:
	reduced_motion_enabled = on
	if on:
		_cam_spring_pos = Vector2.ZERO
		_cam_spring_vel = Vector2.ZERO
		if diorama_3d != null:
			diorama_3d._cam_spring_pos_3d = Vector3.ZERO
			diorama_3d._cam_spring_vel_3d = Vector3.ZERO
		shake_strength *= 0.30

func set_high_vis_telegraphs(on: bool) -> void:
	high_vis_telegraphs_enabled = on
	if vig_mat != null:
		vig_mat.set_shader_parameter("high_vis_ui", 1.0 if on else 0.0)

func get_zoom_precision_factor() -> float:
	return clampf(((cam.zoom.x if cam != null else target_zoom) - GAMEPLAY_ZOOM_DEFAULT) / (GAMEPLAY_ZOOM_PRECISION_CAP - GAMEPLAY_ZOOM_DEFAULT), 0.0, 1.0)

func set_smart_zoom(on: bool) -> void:
	smart_zoom_enabled = on

func set_painted_portraits(enabled: bool) -> void:
	painted_portraits_enabled = enabled
	if ui != null and ui.has_method("sync_portrait_display_mode"):
		ui.sync_portrait_display_mode()

func get_gameplay_zoom_level_index() -> int:
	if target_zoom < 2.20:
		return 0
	if target_zoom < 2.90:
		return 1
	return 2

func _step_gameplay_zoom_level(dir: int) -> bool:
	var cur_idx: int = get_gameplay_zoom_level_index()
	var next_idx: int = clampi(cur_idx + dir, 0, GAMEPLAY_ZOOM_PRESETS.size() - 1)
	if next_idx == cur_idx:
		return false
	target_zoom = float(GAMEPLAY_ZOOM_PRESETS[next_idx])
	if next_idx == 0:
		_last_iso_zoom = GAMEPLAY_ZOOM_DEFAULT
	else:
		_last_action_zoom = target_zoom
	_notify_camera_view_transition(cur_idx, next_idx)
	_apply_camera_zoom()
	return true

func _cycle_gameplay_zoom_preset() -> void:
	var prev_idx: int = get_gameplay_zoom_level_index()
	var next_idx: int = (prev_idx + 1) % GAMEPLAY_ZOOM_PRESETS.size()
	target_zoom = float(GAMEPLAY_ZOOM_PRESETS[next_idx])
	var mode_tag: String = "ISOMETRIC"
	if next_idx == 0:
		_last_iso_zoom = GAMEPLAY_ZOOM_DEFAULT
		mode_tag = "ISOMETRIC"
	elif next_idx == 1:
		_last_action_zoom = target_zoom
		mode_tag = "3RD-PERSON OTS"
	else:
		_last_action_zoom = target_zoom
		mode_tag = "FIRST-PERSON"
	_notify_camera_view_transition(prev_idx, next_idx)
	_apply_camera_zoom()
	_log("🔍 Camera Zoom: %s %d%% (Mouse Wheel, Z, or V)" % [mode_tag, int(round(target_zoom * 100.0))])

func _toggle_action_tactical_view() -> void:
	var prev_idx: int = get_gameplay_zoom_level_index()
	if target_zoom > 2.20:
		_last_action_zoom = target_zoom
		target_zoom = GAMEPLAY_ZOOM_DEFAULT
		_last_iso_zoom = GAMEPLAY_ZOOM_DEFAULT
	else:
		_last_iso_zoom = GAMEPLAY_ZOOM_DEFAULT
		target_zoom = clampf(_last_action_zoom, GAMEPLAY_ZOOM_OTS, GAMEPLAY_ZOOM_FP)
	var mode_tag: String = "FIRST-PERSON" if target_zoom > 2.90 else ("OTS" if target_zoom > 2.20 else "ISOMETRIC")
	_notify_camera_view_transition(prev_idx, get_gameplay_zoom_level_index())
	_apply_camera_zoom()
	_log("🎥 Camera View: %s %d%% (V to toggle, Wheel/Z to step)" % [mode_tag, int(round(target_zoom * 100.0))])

func _notify_camera_view_transition(prev_idx: int, next_idx: int) -> void:
	if prev_idx == next_idx:
		return
	if prev_idx >= 1 and next_idx == 0 and realtime != null and realtime.has_method("engage_pullout_wasd_latch"):
		realtime.call("engage_pullout_wasd_latch")
	_cam_attunement_view_idx = next_idx
	_cam_attunement_t = 1.0 if reduced_motion_enabled else 0.0
	if diorama_3d != null and diorama_3d.active:
		diorama_3d._cam_attunement_view_idx = next_idx
		diorama_3d._cam_attunement_t = _cam_attunement_t

func get_view_attunement() -> float:
	if diorama_3d != null and diorama_3d.active and diorama_3d.has_method("get_view_attunement"):
		return float(diorama_3d.call("get_view_attunement"))
	return clampf(_cam_attunement_t, 0.0, 1.0)

func _can_play_narrative_voice() -> bool:
	if _autonomous_env_depth > 0:
		return false
	if is_sandbox_mode and sandbox != null and sandbox.is_demo_active():
		return false
	if is_map_maker_mode and map_maker != null and map_maker.is_editing:
		return false
	if slice_director != null and slice_director.has_method("is_title_vista_active") and bool(slice_director.call("is_title_vista_active")):
		return false
	return true

func _should_auto_load_visual_settings() -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	if OS.has_feature("headless"):
		return false
	return true

func save_visual_settings() -> bool:
	var atmo_s: String = "CINEMATIC"
	if diorama_3d != null and is_instance_valid(diorama_3d) and "atmosphere_preset" in diorama_3d:
		atmo_s = str(diorama_3d.atmosphere_preset)
	return SaveManager.save_visual_settings({
		"reduced_motion_enabled": reduced_motion_enabled,
		"high_vis_telegraphs_enabled": high_vis_telegraphs_enabled,
		"smart_zoom_enabled": smart_zoom_enabled,
		"painted_portraits_enabled": painted_portraits_enabled,
		"atmosphere_preset": atmo_s,
	})

func load_visual_settings() -> bool:
	var data: Dictionary = SaveManager.load_visual_settings()
	if data.is_empty():
		return false
	if data.has("reduced_motion_enabled"):
		set_reduced_motion(bool(data["reduced_motion_enabled"]))
	if data.has("high_vis_telegraphs_enabled"):
		set_high_vis_telegraphs(bool(data["high_vis_telegraphs_enabled"]))
	set_smart_zoom(bool(data.get("smart_zoom_enabled", true)))
	set_painted_portraits(bool(data.get("painted_portraits_enabled", true)))
	if data.has("atmosphere_preset") and diorama_3d != null and is_instance_valid(diorama_3d) and diorama_3d.has_method("set_atmosphere_preset"):
		diorama_3d.call("set_atmosphere_preset", str(data["atmosphere_preset"]))
	return true

func trigger_visual_warp(duration: float = 0.55) -> void:
	if diorama_3d != null and diorama_3d.has_method("trigger_visual_warp"):
		diorama_3d.call("trigger_visual_warp", duration)

func trigger_hitstop(duration_sec: float = 0.042) -> void:
	# Simulation-level AAA hit-stop micro-freeze (freezes bodies/blades for 35-55ms while keeping UI & shake velvety 60 FPS!)
	hitstop_timer = maxf(hitstop_timer, clampf(duration_sec, 0.0, 0.065))
	if sfx != null and duration_sec >= 0.036:
		sfx.play("hitstop_thump", -8.5)
		sfx.trigger_hitstop_vacuum(duration_sec)
	if duration_sec >= 0.052:
		trigger_impact_flash(1.0, 0.075)
		if combo != null and not combo.chain_events.is_empty() and str(combo.chain_events[-1]) == "SIEGE-BREAKER!":
			if diorama_3d != null and diorama_3d.has_method("stamp_history_scorch") and not player_ent.is_empty():
				var sb_pw: Vector2 = player_ent.get("wpos", _grid_to_world(player_ent.get("pos", Vector2i.ZERO)))
				var sb_dir: Vector2 = realtime.aim_dir.normalized() if (realtime != null and realtime.aim_dir.length_squared() > 0.001) else Vector2.RIGHT
				diorama_3d.call("stamp_history_scorch", sb_pw + sb_dir * 38.0, 1.45, 0.88, 1.0)

func _on_overseer_slain(ent: Dictionary) -> void:
	trigger_hitstop(0.055)
	if wow != null:
		var raw_ov_solid: Variant = ent.get("_last_solid_tile", ent.get("last_solid_tile", ent.get("pos", Vector2i(-1, -1))))
		var ov_solid: Vector2i = (raw_ov_solid as Vector2i) if (raw_ov_solid is Vector2i) else Vector2i(-1, -1)
		wow.on_overseer_slain(ent, str(ent.get("_last_dmg_label", "")), ov_solid)
	var clean_kill: bool = not bool(ent.get("damaged_by_player_weapon", false))
	if clean_kill:
		complete_accident_challenge("clean_overseer")
		if not _voice_clean_kill_played_floor and str(hero_data.get("id", "")) == "crag_forge" and _can_play_narrative_voice():
			_voice_clean_kill_played_floor = true
			if sfx != null and sfx.has_method("play_voice_line"):
				sfx.call("play_voice_line", "torvald_clean_kill_01", ent.get("wpos", Vector2.ZERO) as Vector2, {"hero_id": "crag_forge"})
	else:
		# Loud weapon kill on an Overseer alerts nearby garrison into Lockdown if any other guard is awake/nearby!
		var ov_p: Vector2i = ent.get("pos", Vector2i.ZERO)
		for oe in entities:
			if oe == ent or oe.get("kind") != "MONSTER" or int(oe.get("hp", 0)) <= 0:
				continue
			if str(oe.get("alert", "UNWARY")) != "UNWARY" or Vector2((oe["pos"] as Vector2i) - ov_p).length() <= 10.0:
				trigger_garrison_lockdown("Overseer slain loudly")
				break
	var rem_locks: int = get_locked_seal_locks().size()
	_activate_foundry_emergency_surge()
	if get_living_overseers().is_empty() and rem_locks <= 0 and not exit_unsealed_announced:
		exit_unsealed_announced = true
		if sfx != null:
			sfx.play_stinger("overseer_slain")
			if is_inside_tree():
				_exit_unsealed_stinger_timer = 1.15
		_spawn_popup(stairs_pos, "🔓 EXIT UNSEALED!", Color("#4ade80"))
		_spawn_popup(ent["pos"], "👑 OVERSEER SLAIN — EXIT UNSEALED!", Color("#fde047"))
		_log("🔓 All Floor Overseers eliminated! The Descending Stairs are UNSEALED!")
	elif get_living_overseers().is_empty() and rem_locks > 0:
		if sfx != null:
			sfx.play_stinger("overseer_slain", -1.0)
		_spawn_popup(ent["pos"], "👑 OVERSEER SLAIN — %d SEAL LOCK(S) LEFT!" % rem_locks, Color("#2dd4bf"))
		_log("👑 Overseer eliminated, but %d Industrial Seal Lock(s) still hold the descent hatch!" % rem_locks)
	_refresh_hud()

func _descend_stairs() -> void:
	if is_map_maker_mode and map_maker != null and not map_maker.is_editing:
		var alive_ov_mm: Array = get_living_overseers()
		if not alive_ov_mm.is_empty():
			if sfx != null: sfx.play("exit_sealed_rattle", -7.0)
			_spawn_popup(stairs_pos, "🔒 SEALED — SLAY OVERSEER!", Color("#f87171"))
			return
		var locks_mm: Array = get_locked_seal_locks()
		if not locks_mm.is_empty():
			if sfx != null: sfx.play("exit_sealed_rattle", -7.0)
			_spawn_popup(stairs_pos, "🔒 SEALED — RELEASE %d LOCK(S)!" % locks_mm.size(), Color("#2dd4bf"))
			return
		if realtime_mode and not get_contesting_exit_hostiles().is_empty():
			if sfx != null: sfx.play("exit_sealed_rattle", -7.0)
			_spawn_popup(stairs_pos, "⚠ CONTESTED — CLEAR OR SEAL OUT PURSUERS!", Color("#f43f5e"))
			return
		if sfx != null:
			if sfx.has_method("set_boss_music"):
				sfx.set_boss_music("")
			sfx.play_stinger("floor_cleared")
		shake_strength = 4.5
		var d_nm: String = str(MapSchemaScript.get_difficulty_cfg(map_maker.active_difficulty)["name"])
		_spawn_popup(stairs_pos, "🏆 MAP CLEARED (%s)!" % d_nm, Color("#fde047"))
		map_maker.set_toast("MAP CLEARED on %s! Press [P] to return to Editor or click Reset to Replay!" % d_nm, 4.5)
		if map_maker.has_method("on_playtest_cleared"):
			map_maker.call("on_playtest_cleared")
		return
	if is_puzzle_mode:
		if sfx != null:
			if sfx.has_method("set_boss_music"):
				sfx.set_boss_music("")
			sfx.play_stinger("floor_cleared")
		shake_strength = 4.2
		_spawn_popup(stairs_pos, "🎉 TRIAL COMPLETE! (%d Turns)" % turn_num, Color("#fde047"))
		_play_hero_voice("crit_kill", "Clean through! Did you see that?")
		_log("🎉 PUZZLE SOLVED in %d turns! Click '🧩 Puzzle' to replay or '🎲 New Run' to return to the dungeon!" % turn_num)
		_refresh_hud()
		return
	if not has_crown:
		var alive_ov: Array = get_living_overseers()
		if not alive_ov.is_empty():
			var ov_names := PackedStringArray()
			for ov in alive_ov:
				ov_names.append(str(ov.get("name", "Overseer")))
			if sfx != null:
				sfx.play("exit_sealed_rattle", -7.0)
			_spawn_popup(stairs_pos, "🔒 SEALED — SLAY OVERSEER!", Color("#f87171"))
			_log("🔒 Exit Sealed! Eliminate Floor Overseer(s) first: %s" % ", ".join(ov_names))
			return
		var rem_locks_d: Array = get_locked_seal_locks()
		if not rem_locks_d.is_empty():
			if sfx != null:
				sfx.play("exit_sealed_rattle", -7.0)
			_spawn_popup(stairs_pos, "🔒 SEALED — RELEASE %d FACILITY LOCK(S)!" % rem_locks_d.size(), Color("#2dd4bf"))
			_log("🔒 Exit Sealed! Release %d pressurized Seal Lock Valve(s) in the facility wings first!" % rem_locks_d.size())
			return
		if realtime_mode and not get_contesting_exit_hostiles().is_empty():
			if sfx != null:
				sfx.play("exit_sealed_rattle", -7.0)
			_spawn_popup(stairs_pos, "⚠ EXIT CONTESTED — CLEAR OR SEAL OUT PURSUERS!", Color("#f43f5e"))
			_log("⚠ Cannot unlatch descent hatch while hostile pursuers contest the exit room! Eliminate them, close a door/portcullis, or drop Smoke!")
			return
	if active_campaign_map_slug != "":
		if sfx != null:
			if sfx.has_method("set_boss_music"):
				sfx.set_boss_music("")
			sfx.play_stinger("floor_cleared", -2.0)
		shake_strength = 4.5
		_spawn_popup(stairs_pos, "🔓 OUTER CHARGING KILNS CLEARED!", Color("#fde047"))
		_play_hero_voice("descend_floor", "The Outer Kilns are breached. Deeper shafts wait below.")
		_log("🔓 Outer Charging Kilns Cleared! Deeper strata of the Great Crucible lie sealed ahead.")
		_show_chronicle_modal(true)
		return
	if has_crown:
		if depth <= 1:
			_play_hero_voice("crown_escape", "We escaped the Crucible with the Crown!")
			_show_chronicle_modal(true)
			return
		depth -= 1
	else:
		depth += 1

	# Performance XP Breakdown for reaching the Exit!
	var xp_exit: int = 25
	var xp_speed: int = 15 if floor_turns <= 25 else (8 if floor_turns <= 40 else 0)
	var xp_ghost: int = 15 if floor_dmg_taken == 0 else 0
	var xp_style: int = floor_combos * 10
	var xp_kills: int = floor_kills * 5
	var perf_xp: int = xp_exit + xp_speed + xp_ghost + xp_style + xp_kills
	add_xp(perf_xp, "Floor Clear")

	var perf_parts := PackedStringArray(["Exit +%d" % xp_exit])
	if xp_speed > 0:
		perf_parts.append("Speed +%d" % xp_speed)
	if xp_ghost > 0:
		perf_parts.append("Unscathed +%d" % xp_ghost)
	if xp_style > 0:
		perf_parts.append("Combos +%d" % xp_style)
	if xp_kills > 0:
		perf_parts.append("Slain +%d" % xp_kills)

	floor_turns = 0
	floor_dread = 0
	floor_dmg_taken = 0
	floor_combos = 0
	floor_kills = 0

	# Fresh Full HP, Floor Belt Recharge & Reset All Cooldowns on every new floor (no passive HP regen!)
	player_ent["hp"] = int(player_ent["max_hp"])
	var start_ward: int = 8 if _has_relic("RELIC_AEGIS_WARD") else 0
	if start_ward > 0:
		player_ent["ward"] = maxi(int(player_ent.get("ward", 0)), start_ward)
	ability_cooldowns.clear()
	refill_belt_for_floor(true)
	if sfx != null:
		if sfx.has_method("set_boss_music"):
			sfx.set_boss_music("")
		sfx.play_stinger("floor_cleared", -2.0)
	_play_hero_voice("descend_floor", "Deeper into the Crucible. Stay sharp.")
	_generate_and_build_floor()
	if intro_pan_enabled:
		_pending_intro_pan = true
	_save_current_run(true)
	_log("⬇ Depth %d — Full HP Restored! Crucible Slag: +%d (%s)" % [depth, perf_xp, " · ".join(perf_parts)])
	if not modal_overlay.visible:
		var hid_d: String = str(hero_data.get("id", "sun_vanguard"))
		var cap_d: int = int(hero_profile.get("active_cap", 8))
		var relic_title: String = "✨ FLOOR %d CLEARED — CHOOSE A CRUCIBLE RELIC!" % (depth - 1)
		var after_lvl: Callable = func(): _show_relic_draft_modal(relic_title)
		if hid_d != "crag_forge":
			var spell_cands: Array = AbilitySystem.roll_spell_draft_choices(hid_d, unlocked_spell_ids, rng, 3)
			if active_spell_bar.size() < cap_d and not spell_cands.is_empty():
				after_lvl = func(): _show_spell_draft_modal("📖 FLOOR %d CLEARED — LEARN A NEW SPELL!" % (depth - 1), func(): _show_relic_draft_modal(relic_title))
		if pending_level_ups > 0 and ui != null and ui.has_method("show_progression_draft_modal"):
			ui.show_progression_draft_modal(after_lvl)
		else:
			after_lvl.call()

func _generate_and_build_floor() -> void:
	_fov_2d_needs_resync = false
	_exit_unsealed_stinger_timer = -1.0
	_unwind_stack_timer = -1.0
	_pending_chasm_splash_sfx.clear()
	if slice_director != null:
		slice_director.on_before_floor_build()
	rime_ice_timers.clear()
	_cleanup_intro_pan_fx()
	if intro_pan_active:
		intro_pan_active = false
		if ui != null:
			ui.hide_intro_pan_overlay(true)
	blueprint_tiles.clear()
	if is_inside_tree() and get_tree() != null:
		for tw in get_tree().get_processed_tweens():
			if tw != null and is_instance_valid(tw) and tw.is_valid():
				tw.kill()
	for layer in [floor_layer, surface_layer, wall_layer, entity_layer, fx_layer]:
		for ch in layer.get_children():
			ch.queue_free()
	walls.clear()
	chasms.clear()
	wooden_bridges.clear()
	chandeliers.clear()
	overseer_ids.clear()
	exit_unsealed_announced = false
	garrison_lockdown = false
	_autonomous_env_depth = 0
	player_acted_on_floor = false
	player_altered_tiles.clear()
	if combo != null:
		combo.suppress_credit = 0
	accident_challenges.clear()
	crucible_condition = {}
	current_diorama_title = ""
	diorama_id = ""
	doors.clear()
	elevation.clear()
	ramps.clear()
	weak_ledges.clear()
	weak_ledge_nodes.clear()
	wall_hazards.clear()
	if destruct != null:
		destruct.clear_floor_state()
	pressure_plate_cooldowns.clear()
	room_meta.clear()
	surfaces.clear()
	air_gases.clear()
	air_gas_nodes.clear()
	liquid_volume.clear()
	oil_slick.clear()
	burning_oil_water.clear()
	wet_film.clear()
	oil_film.clear()
	film_nodes.clear()
	oil_water_flame_nodes.clear()
	fluid_sim_tick = 0
	fluid_geom_rev += 1
	fluid_drain_cache.clear()
	_fov_2d_synced_for_floor = false
	_voice_low_spark_played_floor = false
	_voice_clean_kill_played_floor = false
	_voice_clean_acc_played_floor = false
	_last_pan_reveal_2d = false
	_batch_depth = 0
	_fov_dirty = false
	_batch_noise_pending = false
	_batch_noise_radius = 0.0
	conjured_boulder_ids.clear()
	frozen_volume.clear()
	dormant_preplaced_fluids.clear()
	steam_timers.clear()
	burn_timers.clear()
	burn_created_turn.clear()
	electrified_water_timers.clear()
	carpet_nodes.clear()
	burned_carpets.clear()
	burn_fuel_timers.clear()
	wall_sconces.clear()
	sway_props.clear()
	clerestory_nodes.clear()
	scenic_landmarks.clear()
	hot_casting_beds.clear()
	quenched_casting_beds.clear()
	ladle_molten_timers.clear()
	_silent_floor_init = true
	waterfall_flumes.clear()
	aqueduct_flowing = false
	furnace_overstoked = false
	thermal_shock_triggered = false
	_secret_alcove_announced = false
	grate_steam_count = 0
	floor_grate_tiles.clear()
	entry_pos = Vector2i(-1, -1)
	floor_nodes.clear()
	wall_nodes.clear()
	surface_nodes.clear()
	_floor_batch_buckets.clear()
	_chasm_batch_buckets.clear()
	_surface_batch_buckets.clear()
	waterfall_nodes.clear()
	active_waterfall_edges.clear()
	active_fire_fronts.clear()
	active_telegraph_nodes.clear()
	preview_turn_labels.clear()
	preview_danger_nodes.clear()
	_last_hover_preview_key = ""
	in_enemy_turn = false
	if director != null:
		director.clear()
	combo.reset_chain()
	if chain_status_panel != null and is_instance_valid(chain_status_panel):
		chain_status_panel.visible = false
	if combo_banner != null and is_instance_valid(combo_banner):
		combo_banner.visible = false
	cam_return_to_player = false
	visible_tiles.clear()
	explored_tiles.clear()
	traps.clear()
	if obstacles_sys != null:
		obstacles_sys.clear()
	if wow != null:
		wow.reset_floor()
	if living != null:
		living.reset_floor()
	if emergent_chains != null:
		emergent_chains.reset_floor()
	Engine.time_scale = 1.0
	if is_instance_valid(wow_ui) and wow_ui is Node:
		wow_ui.reset_floor()
	obstacles.clear()
	entities.clear()
	stairs_node = null

	var gen: Dictionary = {}
	var biome_depth_use: int = depth
	if is_map_maker_mode and map_maker != null:
		gen = map_maker.get_active_floor_gen()
	elif is_sandbox_mode:
		gen = SandboxArenaScript.generate_arena()
	elif is_puzzle_mode:
		gen = PuzzleTrials.generate_trial(current_trial_num)
	elif active_campaign_map_slug != "":
		var camp_doc: Dictionary = MapSchemaScript.load_map_json(active_campaign_map_slug)
		if camp_doc.is_empty():
			camp_doc = MapSchemaScript.build_grand_foundry_doc()
		gen = MapSchemaScript.compile_to_floor_gen(camp_doc, active_difficulty, rng)
		biome_depth_use = clampi(int(gen.get("biome_depth", 13)), 1, 18)
		depth = biome_depth_use
		var clean_ctitle: String = str(camp_doc.get("title", "")).strip_edges()
		if clean_ctitle != "":
			gen["diorama_title"] = clean_ctitle
	else:
		gen = DioramaLib.generate_diorama_floor(depth, rng) if use_handcrafted_dioramas else DungeonGen.generate_floor(depth, rng)

	current_biome = BiomeSystem.get_biome_for_depth(biome_depth_use)
	if sfx != null:
		if sfx.has_method("set_boss_music"):
			sfx.set_boss_music("")
		sfx.stop_all_loops(0.15)
		sfx.set_biome_chapter(int(current_biome.get("chapter", 1)))
	if ambient_darkness != null:
		ambient_darkness.color = current_biome.get("ambient", Color(0.36, 0.41, 0.54, 1.0))
	# Update shared World-Space Anti-Tiling Biome Stone ShaderMaterial (1 shared material across all tiles!)
	if stone_shader != null:
		if stone_mat == null:
			stone_mat = ShaderMaterial.new()
			stone_mat.shader = stone_shader
		var st_c: Color = current_biome.get("stone_tint", Color(0.92, 0.95, 1.04))
		var ms_c: Color = current_biome.get("moss_tint", Color(0.18, 0.34, 0.22))
		var cr_c: Color = current_biome.get("crevice_tint", Color(0.05, 0.07, 0.12))
		stone_mat.set_shader_parameter("biome_stone_tint", Vector3(st_c.r, st_c.g, st_c.b))
		stone_mat.set_shader_parameter("biome_moss_tint", Vector3(ms_c.r, ms_c.g, ms_c.b))
		stone_mat.set_shader_parameter("biome_crevice_tint", Vector3(cr_c.r, cr_c.g, cr_c.b))
		stone_mat.set_shader_parameter("moss_amount", float(current_biome.get("moss_amount", 0.35)))
		stone_mat.set_shader_parameter("contrast_soften", 0.10)
		stone_mat.set_shader_parameter("wet_sheen", float(current_biome.get("wet_sheen", 0.14)))
		stone_mat.set_shader_parameter("spec_strength", 0.14)
	if chasm_abyss_shader != null:
		if chasm_mat == null:
			chasm_mat = ShaderMaterial.new()
			chasm_mat.shader = chasm_abyss_shader
		var bm_c: Color = current_biome.get("mist", Color(0.16, 0.12, 0.30))
		var ab_glow: Color = current_biome.get("abyss_glow_tint", Color(0.09, 0.38, 0.48))
		chasm_mat.set_shader_parameter("abyss_mist_tint", Vector3(bm_c.r * 1.15, bm_c.g * 1.10, bm_c.b * 1.25))
		chasm_mat.set_shader_parameter("abyss_core_tint", Vector3(0.010, 0.010, 0.024))
		chasm_mat.set_shader_parameter("abyss_glow_tint", Vector3(ab_glow.r, ab_glow.g, ab_glow.b))
		chasm_mat.set_shader_parameter("mist_density", 0.62)
		chasm_mat.set_shader_parameter("abyss_arch_strength", 0.62)
	if vig_mat != null:
		var gs_c: Color = current_biome.get("grade_shadow", Color(0.06, 0.10, 0.20))
		var gh_c: Color = current_biome.get("grade_highlight", Color(1.06, 0.97, 0.86))
		# True dark-fantasy chapter split-toning (cool slate/crimson/teal/violet shadow depth vs warm highlights!)
		var gs_max: float = maxf(0.01, maxf(gs_c.r, maxf(gs_c.g, gs_c.b)))
		var sh_tint := Vector3(
			lerpf(0.92, 1.03, gs_c.r / gs_max),
			lerpf(0.92, 1.02, gs_c.g / gs_max),
			lerpf(0.93, 1.05, gs_c.b / gs_max)
		)
		vig_mat.set_shader_parameter("shadow_tint", sh_tint)
		vig_mat.set_shader_parameter("hi_tint", Vector3(gh_c.r, gh_c.g, gh_c.b))
		vig_mat.set_shader_parameter("contrast_punch", 0.03)
		vig_mat.set_shader_parameter("dof_strength", 0.35 if dof_enabled else 0.0)
	wet_boot_steps = 0

	map_w = int(gen["map_w"])
	map_h = int(gen["map_h"])
	walls = gen["walls"]
	chasms = gen.get("chasms", {})
	wooden_bridges = gen.get("wooden_bridges", {})
	chandeliers = gen.get("chandeliers", [])
	overseer_ids = gen.get("overseer_ids", [])
	accident_challenges = gen.get("accident_challenges", [])
	crucible_condition = (gen.get("crucible_condition", {}) as Dictionary).duplicate(true)
	current_diorama_title = str(gen.get("diorama_title", ""))
	diorama_id = str(gen.get("diorama_id", active_campaign_map_slug))
	doors = gen.get("doors", {})
	elevation = gen.get("elevation", {})
	ramps = gen.get("ramps", {})
	weak_ledges = gen.get("weak_ledges", {})
	wall_hazards = gen.get("wall_hazards", {})
	room_meta = gen.get("room_meta", [])
	current_room_name = str(gen.get("trial_title", "Entry Anteroom")) if is_puzzle_mode else (current_diorama_title if current_diorama_title != "" else "Entry Anteroom")
	stairs_pos = gen["stairs_pos"]
	player_ent["pos"] = gen["player_pos"]
	entry_pos = gen.get("entry_pos", Vector2i(-1, -1))

	# Per-diorama abyssal vista tint override applies ONLY inside Chapter 1 (e.g., Depth 2 Molten Foundry vs Depth 1/3 Aqueduct rivers);
	# Chapter II+ (Ember Crypts, Flooded Cisterns, Mirror Catacombs, Obsidian Foundry, Throne Sanctum) always honor their BiomeSystem palettes!
	var cur_chapter: int = int(current_biome.get("chapter", 1))
	var allow_abyss_ov: bool = (cur_chapter == 1 or is_map_maker_mode or active_campaign_map_slug != "") and gen.has("abyss_glow_override")
	current_abyss_glow = gen["abyss_glow_override"] if allow_abyss_ov else null
	if chasm_mat != null and allow_abyss_ov:
		var ov_glow: Color = gen["abyss_glow_override"]
		chasm_mat.set_shader_parameter("abyss_glow_tint", Vector3(ov_glow.r, ov_glow.g, ov_glow.b))

	# Single Full-World Subterranean Bedrock Backdrop Quad (1 GPU quad at z_index = -16, zero flat black void!)
	if outer_bedrock_shader != null:
		if outer_bedrock_mat == null:
			outer_bedrock_mat = ShaderMaterial.new()
			outer_bedrock_mat.shader = outer_bedrock_shader
		var br_c: Color = current_biome.get("bedrock_tint", Color(0.15, 0.17, 0.23))
		var vn_c: Color = gen["abyss_glow_override"] if allow_abyss_ov else current_biome.get("vein_tint", Color(0.16, 0.36, 0.46))
		outer_bedrock_mat.set_shader_parameter("bedrock_tint", Vector3(br_c.r, br_c.g, br_c.b))
		outer_bedrock_mat.set_shader_parameter("vein_tint", Vector3(vn_c.r, vn_c.g, vn_c.b))
		outer_bedrock_mat.set_shader_parameter("compound_bounds", Vector4(
			float(TILE_SIZE) * 2.0,
			float(TILE_SIZE) * 2.0,
			float(maxi(4, map_w - 2)) * float(TILE_SIZE),
			float(maxi(4, map_h - 2)) * float(TILE_SIZE)
		))
		var pad_px: float = float(TILE_SIZE) * 18.0
		var bedrock := ColorRect.new()
		bedrock.position = Vector2(-pad_px, -pad_px)
		bedrock.size = Vector2(float(map_w * TILE_SIZE) + pad_px * 2.0, float(map_h * TILE_SIZE) + pad_px * 2.0)
		bedrock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bedrock.z_as_relative = false
		bedrock.z_index = -16
		bedrock.light_mask = 0
		bedrock.material = outer_bedrock_mat
		floor_layer.add_child(bedrock)

	# Build Floor Tiles, Clutter Decals, and Tall 3/4 Walls (with 2-tile subterranean masonry collar!)
	for y in range(map_h):
		for x in range(map_w):
			var p := Vector2i(x, y)
			var is_wall: bool = walls.has(p)

			# Render playable interior + 2-tile thick subterranean wall collar (eliminates paper-thin 1-tile borders!)
			if is_wall and not arch.has_open_neighbor_radius(p, 2):
				continue

			# Skip spawning redundant hidden floor sprites underneath immutable solid stone walls (~440 fewer shader-lit tiles on 44x28!)
			var need_floor_tile: bool = (not is_wall) or (str(walls.get(p, "")) == "CRACKED_WALL")
			if need_floor_tile:
				var tile := Sprite2D.new()
				var v_idx: int = absi(x * 7 + y * 13) % art.floor_variants.size()
				var elev: int = _get_elev(p)
				if ramps.has(p):
					tile.texture = art.ramp_tex
					var rdir: Vector2i = ramps[p]
					if rdir == Vector2i(0, -1):
						tile.rotation_degrees = 180.0
					elif rdir == Vector2i(1, 0):
						tile.rotation_degrees = -90.0
					elif rdir == Vector2i(-1, 0):
						tile.rotation_degrees = 90.0
				elif elev >= 2 and art.floor_high_variants.size() > 0:
					tile.texture = art.floor_high_variants[v_idx % art.floor_high_variants.size()]
					tile.flip_h = ((x * 11 + y * 3) % 2 == 0)
					tile.flip_v = ((x * 5 + y * 17) % 3 == 0)
					tile.z_index = 2
				elif elev <= 0 and art.floor_sunken_variants.size() > 0:
					tile.texture = art.floor_sunken_variants[v_idx % art.floor_sunken_variants.size()]
					tile.flip_h = ((x * 11 + y * 3) % 2 == 0)
					tile.flip_v = ((x * 5 + y * 17) % 3 == 0)
					tile.z_index = -2
				else:
					tile.texture = art.floor_variants[v_idx]
					tile.flip_h = ((x * 11 + y * 3) % 2 == 0)
					tile.flip_v = ((x * 5 + y * 17) % 3 == 0)
				tile.scale = Vector2(0.5, 0.5)
				tile.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
				if stone_mat != null:
					tile.material = stone_mat
				tile.position = _grid_to_world(p) + Vector2(0.0, _elev_y_offset(elev))
				add_batched_floor_sprite(tile, "base")
				floor_nodes[p] = [tile]

				# REAL PAINTED NORMAL-MAPPED GOTHIC STONE RETAINING CLIFFS + HANGING MOSS/ROOTS!
				if not is_wall:
					_build_tile_cliffs(p)
					var h_val: int = absi(x * 31 + y * 57 + x * y * 11) % 19
					if h_val < 3 and art.decal_textures.size() > 0:
						var dec := Sprite2D.new()
						dec.texture = art.decal_textures[h_val % art.decal_textures.size()]
						dec.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
						dec.position = _grid_to_world(p) + Vector2(rng.randf_range(-10.0, 10.0), rng.randf_range(-10.0, 10.0) + _elev_y_offset(elev))
						dec.scale = Vector2(1.4, 1.4)
						dec.z_index = 3 if elev >= 2 else (1 if elev == 1 else -1)
						add_batched_floor_sprite(dec, "decal")
						var arr: Array = floor_nodes[p]
						arr.append(dec)

			if is_wall:
				wall_nodes[p] = _spawn_wall_with_occluder(p)

	# Fractured Weak Cliff Lip fracture overlays (collapsible z=2/z=1 ledges!)
	if art.weak_ledge_tex != null:
		for wlp in weak_ledges.keys():
			if floor_nodes.has(wlp) and not walls.has(wlp):
				var wl_el: int = _get_elev(wlp)
				var wls := Sprite2D.new()
				wls.texture = art.weak_ledge_tex
				wls.scale = Vector2(0.5, 0.5)
				wls.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
				wls.position = _grid_to_world(wlp) + Vector2(0.0, _elev_y_offset(wl_el))
				wls.z_index = 4 if wl_el >= 2 else 2
				add_batched_floor_sprite(wls, "wledge")
				weak_ledge_nodes[wlp] = wls
				var arr_wl: Array = floor_nodes[wlp]
				arr_wl.append(wls)

	# Pre-existing dungeon battle scars, rubble & ancient skeletal trap clues!
	for scar in gen.get("floor_scars", []):
		var sp_sc: Vector2i = scar.get("pos", Vector2i(-1, -1))
		var sk_sc: String = str(scar.get("kind", "RUBBLE"))
		if not floor_nodes.has(sp_sc) or walls.has(sp_sc) or chasms.has(sp_sc):
			continue
		var sc_el: int = _get_elev(sp_sc)
		var sc_spr := Sprite2D.new()
		sc_spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sc_spr.position = _grid_to_world(sp_sc) + Vector2(rng.randf_range(-6.0, 6.0), rng.randf_range(-5.0, 5.0) + _elev_y_offset(sc_el))
		sc_spr.z_index = 3 if sc_el >= 2 else (1 if sc_el == 1 else -1)
		if sk_sc == "SCORCH" and art.scorch_tex != null:
			sc_spr.texture = art.scorch_tex
			sc_spr.scale = Vector2(0.85, 0.85)
			var sc_col := Color(1.0, 1.0, 1.0, 0.64)
			sc_spr.modulate = sc_col
			sc_spr.set_meta("base_modulate", sc_col)
		elif sk_sc == "BONES" and art.bones_decal_tex != null:
			sc_spr.texture = art.bones_decal_tex
			sc_spr.rotation = rng.randf_range(-0.35, 0.35)
			sc_spr.scale = Vector2(1.05, 1.05)
		elif art.rubble_tex != null:
			sc_spr.texture = art.rubble_tex
			sc_spr.rotation = rng.randf_range(0.0, TAU)
			sc_spr.scale = Vector2(rng.randf_range(0.82, 1.15), rng.randf_range(0.82, 1.15))
			var rb_col := Color(0.86, 0.84, 0.82, 0.88)
			sc_spr.modulate = rb_col
			sc_spr.set_meta("base_modulate", rb_col)
		else:
			sc_spr.queue_free()
			continue
		add_batched_floor_sprite(sc_spr, "scar")
		var arr_sc: Array = floor_nodes[sp_sc]
		arr_sc.append(sc_spr)

	# Royal Crimson & Gold Runner Carpets in the Spawn Vault and Final Boss/Stairs Vault!
	var gen_rooms: Array = gen.get("rooms", [])
	for r_idx in [0, gen_rooms.size() - 1]:
		if r_idx >= 0 and r_idx < gen_rooms.size():
			var rm: Rect2i = gen_rooms[r_idx]
			var cx: int = rm.position.x + int(rm.size.x / 2)
			for cy in range(rm.position.y + 1, rm.position.y + rm.size.y - 1):
				var cp := Vector2i(cx, cy)
				if floor_nodes.has(cp) and not walls.has(cp):
					var carp := Sprite2D.new()
					carp.texture = art.carpet_tex
					carp.scale = Vector2(0.5, 0.5)
					carp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
					carp.position = _grid_to_world(cp) + Vector2(0.0, _elev_y_offset(_get_elev(cp)))
					carp.z_index = 3 if _get_elev(cp) >= 2 else (0 if _get_elev(cp) == 1 else -1)
					add_batched_floor_sprite(carp, "carpet")
					carpet_nodes[cp] = carp
					var arr_c: Array = floor_nodes[cp]
					arr_c.append(carp)

	# Explicit authored carpets — auto-rotated East-West vs North-South with subtle weathered fray!
	var gen_carpets: Dictionary = gen.get("carpets", {})
	for cp in gen_carpets.keys():
		if floor_nodes.has(cp) and not walls.has(cp) and not carpet_nodes.has(cp):
			var carp2 := Sprite2D.new()
			carp2.texture = art.carpet_tex
			carp2.scale = Vector2(0.5, 0.5)
			carp2.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			var has_h_nbr: bool = gen_carpets.has(cp + Vector2i(1, 0)) or gen_carpets.has(cp + Vector2i(-1, 0))
			var has_v_nbr: bool = gen_carpets.has(cp + Vector2i(0, 1)) or gen_carpets.has(cp + Vector2i(0, -1))
			if has_h_nbr and not has_v_nbr:
				carp2.rotation_degrees = 90.0
			var carp_col := Color(1.0, 1.0, 1.0, rng.randf_range(0.76, 0.92))
			carp2.modulate = carp_col
			carp2.set_meta("base_modulate", carp_col)
			carp2.position = _grid_to_world(cp) + Vector2(0.0, _elev_y_offset(_get_elev(cp)))
			carp2.z_index = 3 if _get_elev(cp) >= 2 else (0 if _get_elev(cp) == 1 else -1)
			add_batched_floor_sprite(carp2, "carpet")
			carpet_nodes[cp] = carp2
			var arr_c2: Array = floor_nodes[cp]
			arr_c2.append(carp2)

	# Wall-base & Side-Wall Ambient Occlusion contact shadows + Organic Anchor-Clustered Torch Sconces!
	var light_anchors: Array[Vector2i] = [player_ent["pos"], stairs_pos]
	for dp_a in doors.keys():
		light_anchors.append(dp_a)
	for pr_a in gen.get("props", []):
		if str(pr_a.get("prop_kind", "")) in ["FORGE_ANVIL", "SHRINE", "CROWN"]:
			light_anchors.append(pr_a["pos"])
	var nozzle_walls: Dictionary = {}
	for tr_n in gen.get("traps", []):
		if tr_n.has("nozzle_pos"):
			nozzle_walls[tr_n["nozzle_pos"]] = true
	var sconce_positions: Array[Vector2i] = []
	var sconce_count: int = 0
	for wp in wall_nodes.keys():
		var south: Vector2i = wp + Vector2i(0, 1)
		if floor_nodes.has(south) and not walls.has(south):
			var s_el: int = _get_elev(south)
			var ao := Sprite2D.new()
			ao.texture = art.wall_ao_tex
			ao.position = Vector2(south.x * TILE_SIZE + TILE_SIZE * 0.5, south.y * TILE_SIZE + 9.0 + (14.0 if s_el <= 0 else 0.0))
			ao.z_index = 3 if s_el >= 2 else (1 if s_el == 1 else -1)
			add_batched_floor_sprite(ao, "ao")
			var arr: Array = floor_nodes[south]
			arr.append(ao)
			# Skip wall pipes/grates and wall-jet nozzles so torches never obscure interactive fixtures!
			if not wall_hazards.has(wp) and not nozzle_walls.has(wp) and str(walls.get(wp, "")) == "SOLID_STONE":
				var near_anchor: bool = false
				for anc in light_anchors:
					if absi(wp.x - anc.x) <= 2 and absi(wp.y - anc.y) <= 4:
						near_anchor = true
						break
				var far_from_other: bool = true
				for sp_prev in sconce_positions:
					if absi(wp.x - sp_prev.x) < 4 and absi(wp.y - sp_prev.y) <= 2:
						far_from_other = false
						break
				var organic_roll: bool = (((wp.x * 19 + wp.y * 37 + depth * 13) % 11) == 0)
				if far_from_other and sconce_count < 8 and (near_anchor or organic_roll):
					sconce_count += 1
					sconce_positions.append(wp)
					_attach_wall_sconce(wall_nodes[wp], wp)
				elif ((wp.x * 17 + wp.y * 11 + depth) % 13 == 4):
					arch.attach_wall_banner(wall_nodes[wp], int(current_biome.get("chapter", 1)))
				elif ((wp.x * 13 + wp.y * 7) % 9 == 2):
					_attach_broken_sconce(wall_nodes[wp])
				elif ((wp.x * 11 + wp.y * 5) % 8 == 3):
					_attach_wall_chains(wall_nodes[wp])
		var east: Vector2i = wp + Vector2i(1, 0)
		if floor_nodes.has(east) and not walls.has(east):
			var e_el: int = _get_elev(east)
			var aol := Sprite2D.new()
			aol.texture = art.wall_ao_left_tex
			aol.position = Vector2(east.x * TILE_SIZE + 7.0, east.y * TILE_SIZE + TILE_SIZE * 0.5 + _elev_y_offset(e_el))
			aol.z_index = 3 if e_el >= 2 else (1 if e_el == 1 else -1)
			add_batched_floor_sprite(aol, "ao")
			var arr_e: Array = floor_nodes[east]
			arr_e.append(aol)
		var west: Vector2i = wp + Vector2i(-1, 0)
		if floor_nodes.has(west) and not walls.has(west):
			var w_el: int = _get_elev(west)
			var aor := Sprite2D.new()
			aor.texture = art.wall_ao_right_tex
			aor.position = Vector2((west.x + 1) * TILE_SIZE - 7.0, west.y * TILE_SIZE + TILE_SIZE * 0.5 + _elev_y_offset(w_el))
			aor.z_index = 3 if w_el >= 2 else (1 if w_el == 1 else -1)
			add_batched_floor_sprite(aor, "ao")
			var arr_w: Array = floor_nodes[west]
			arr_w.append(aor)

	# Render Multi-Layer Recessed Abyssal Chasm Pits with seamless world-space abyss shader + outer-only stone rims!
	chasm_rim_mats.clear()
	var chasm_mist_cnt: int = 0
	for chp in chasms.keys():
		var ch_spr := Sprite2D.new()
		ch_spr.texture = art.chasm_tex
		ch_spr.scale = Vector2(0.5, 0.5)
		ch_spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		if chasm_mat != null:
			ch_spr.material = get_chasm_rim_material(chp)
		ch_spr.position = _grid_to_world(chp)
		add_batched_chasm_sprite(ch_spr)
		surface_nodes[chp] = ch_spr
		# If floor borders the North edge of this chasm, render receding subterranean rock strata plunging downward!
		var north_ch: Vector2i = chp + Vector2i(0, -1)
		if not chasms.has(north_ch) and not walls.has(north_ch) and art.chasm_strata_tex != null:
			var strata := Sprite2D.new()
			strata.texture = art.chasm_strata_tex
			strata.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
			# ch_spr already has scale=0.5, so strata (96x76) inherits 0.5 -> 48x38 world px cleanly!
			strata.position = Vector2(0.0, -10.0)
			strata.z_index = 1
			ch_spr.add_child(strata)
		if chasm_mist_cnt < 5 and chp.y % 2 == 0:
			chasm_mist_cnt += 1
			var cmist := CPUParticles2D.new()
			cmist.position = _grid_to_world(chp)
			cmist.texture = art.ember_tex
			cmist.amount = 6
			cmist.lifetime = 2.6
			cmist.preprocess = 1.5
			cmist.direction = Vector2(0.15, -1.0)
			cmist.spread = 35.0
			cmist.initial_velocity_min = 6.0
			cmist.initial_velocity_max = 16.0
			cmist.gravity = Vector2(0.0, -4.0)
			cmist.scale_amount_min = 1.6
			cmist.scale_amount_max = 3.0
			cmist.color = Color(0.28, 0.20, 0.48, 0.26)
			surface_layer.add_child(cmist)

	# Carved stone arcane floor medallions inlaid at key architectural anchors (Spawn Dais, Exit Vault)
	if art.medallion_tex != null:
		for mp in [player_ent["pos"], stairs_pos]:
			if floor_nodes.has(mp) and not walls.has(mp) and not chasms.has(mp):
				var med := Sprite2D.new()
				med.texture = art.medallion_tex
				med.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				var med_col := Color(0.76, 0.72, 0.66, 0.52)
				med.modulate = med_col
				med.set_meta("base_modulate", med_col)
				med.position = _grid_to_world(mp) + Vector2(0.0, _elev_y_offset(_get_elev(mp)))
				med.z_index = 3 if _get_elev(mp) >= 2 else (1 if _get_elev(mp) == 1 else -1)
				add_batched_floor_sprite(med, "med")
				var arr_m: Array = floor_nodes[mp]
				arr_m.append(med)

	# Render Destructible Wooden Bridges over Abyssal Chasms!
	for bp_w in wooden_bridges.keys():
		arch.spawn_wooden_bridge(bp_w)

	# Render Interactive Doors (block LOS & torchlight when closed!)
	for dp in doors.keys():
		var d_spec: Dictionary = doors[dp]
		d_spec["node"] = _spawn_door_node(d_spec)

	# World Immersion Architectural Dressing: Entry Gatehouse, Iron Floor Grates, Vaulted Open Archways, Corner Clutter & Clerestory Light Shafts!
	if entry_pos != Vector2i(-1, -1):
		arch.spawn_entry_gatehouse(entry_pos)
	var gen_grates: Dictionary = gen.get("floor_grates", {})
	var g_idx: int = 0
	for grp in gen_grates.keys():
		if grp is Vector2i:
			floor_grate_tiles[grp] = true
		var want_steam: bool = (gen_grates[grp] is Dictionary and bool((gen_grates[grp] as Dictionary).get("steam", false))) or (g_idx % 2 == 0)
		arch.spawn_floor_grate(grp, want_steam)
		g_idx += 1
	arch.spawn_open_archways()
	for dec_spec in gen.get("decor_props", []):
		arch.spawn_decor_prop(dec_spec)
	var gen_scenic: Array = gen.get("scenic_landmarks", [])
	scenic_landmarks = gen_scenic.duplicate(true)
	waterfall_flumes = (gen.get("waterfall_flumes", []) as Array).duplicate(true)
	hot_casting_beds.clear()
	quenched_casting_beds.clear()
	ladle_molten_timers.clear()
	_silent_floor_init = true
	for sl_cb in scenic_landmarks:
		var slk_cb: String = str((sl_cb as Dictionary).get("kind", ""))
		if slk_cb == "CASTING_BED" or slk_cb == "COLOSSUS_MOLD":
			var cb_p: Vector2i = (sl_cb as Dictionary).get("pos", Vector2i(-1, -1))
			if cb_p.x >= 0 and cb_p.y >= 0:
				hot_casting_beds[cb_p] = true
	var default_clere_col: Color = current_biome.get("clerestory_tint", Color(0.84, 0.90, 1.0, 0.25))
	for cl_spec in gen.get("clerestory_spots", []):
		var cl_p: Vector2i = cl_spec.get("pos", Vector2i(-1, -1))
		if cl_p != Vector2i(-1, -1):
			var raw_cl: Color = cl_spec.get("color", default_clere_col)
			var cl_col: Color = raw_cl if (cur_chapter == 1 or cl_spec.has("color")) else Color(default_clere_col.r, default_clere_col.g, default_clere_col.b, raw_cl.a)
			arch.spawn_clerestory_shaft(cl_p, cl_col)

	# Surfaces from generator (conserved finite volumes: pre-placed pools wait dormant until explored or disturbed; sunken cisterns stay pooled!)
	var gen_surfaces: Dictionary = gen["surfaces"]
	var gen_vols: Dictionary = gen.get("liquid_volume", {})
	for sp in gen_surfaces.keys():
		var sk: String = str(gen_surfaces[sp])
		surfaces[sp] = sk
		if sk == "WET" or sk == "OIL" or sk == "ACID":
			liquid_volume[sp] = int(gen_vols.get(sp, 4 if _get_elev(sp) >= 2 else 2))
	for sp in gen_surfaces.keys():
		_set_surface(sp, str(gen_surfaces[sp]), true)
	for sp in gen_surfaces.keys():
		var sk_d: String = str(gen_surfaces[sp])
		if sk_d == "WET" or sk_d == "OIL":
			dormant_preplaced_fluids[sp] = true

	# Frame-0 Endless Aqueduct priming for continuous_flow WATER_GRATEs (keep ruptured=false so interacting fires Hydraulic Surge!)
	for wh_k in wall_hazards.keys():
		var wh_d: Dictionary = wall_hazards[wh_k]
		if str(wh_d.get("kind", "")) == "WATER_GRATE" and bool(wh_d.get("continuous_flow", false)):
			wh_d["ruptured"] = false
			aqueduct_flowing = true
			if arch != null and arch.has_method("prime_aqueduct_spillway"):
				arch.prime_aqueduct_spillway(wh_k as Vector2i, false, true, true)

	# Pre-placed Air-Layer Explosive Gas pockets (from Diorama Sockets / Volatile Air condition!)
	var gen_air: Dictionary = gen.get("air_gases_init", {})
	for agp in gen_air.keys():
		_set_air_gas(agp, "EXPLOSIVE_GAS", int(gen_air[agp]))

	# Render Hanging Iron Chandeliers + Winch Anchors + Taut Ropes!
	for ch_sp in chandeliers:
		arch.spawn_chandelier(ch_sp)

	# Golden Descending Stairs marker + Slanted Cathedral Volumetric God-Rays (deduplicated against authored clerestory_spots & FOV-managed!)
	_spawn_stairs_marker(stairs_pos)
	var has_authored_clere: bool = not (gen.get("clerestory_spots", []) as Array).is_empty()
	var has_clere_near_exit: bool = false
	for cl_chk in clerestory_nodes:
		if ((cl_chk["pos"] as Vector2i) - stairs_pos).length() <= 2.2:
			has_clere_near_exit = true
			break
	if not has_clere_near_exit:
		var exit_ray := _make_godray_sprite(Vector2(124.0, 185.0), Color(1.0, 0.86, 0.46, 0.34))
		exit_ray.position = _grid_to_world(stairs_pos) + Vector2(-24.0, -76.0)
		fx_layer.add_child(exit_ray)
		clerestory_nodes.append({"pos": stairs_pos, "node": exit_ray})
	if not has_authored_clere:
		var bm_ray: Color = current_biome.get("mist", Color(0.76, 0.88, 1.0)).lerp(Color(0.95, 0.92, 0.82), 0.45)
		var entry_ray := _make_godray_sprite(Vector2(110.0, 168.0), Color(bm_ray.r, bm_ray.g, bm_ray.b, 0.22))
		entry_ray.position = _grid_to_world(player_ent["pos"]) + Vector2(-20.0, -68.0)
		fx_layer.add_child(entry_ray)
		clerestory_nodes.append({"pos": player_ent["pos"], "node": entry_ray})
		# Subtle volumetric ceiling-grate shafts over up to 2 Hanging Chandeliers or High Dais focal hubs
		var landmark_rays: int = 0
		for ch_gr in chandeliers:
			if landmark_rays >= 2:
				break
			var cp_gr: Vector2i = ch_gr.get("pos", Vector2i.ZERO)
			var c_ray := _make_godray_sprite(Vector2(98.0, 164.0), Color(bm_ray.r, bm_ray.g, bm_ray.b, 0.19))
			c_ray.position = _grid_to_world(cp_gr) + Vector2(-22.0, -74.0 + _elev_y_offset(_get_elev(cp_gr)))
			fx_layer.add_child(c_ray)
			clerestory_nodes.append({"pos": cp_gr, "node": c_ray})
			landmark_rays += 1
		if landmark_rays < 2:
			for ep_gr in elevation.keys():
				if landmark_rays >= 2:
					break
				if int(elevation[ep_gr]) >= 2 and not walls.has(ep_gr) and ep_gr != player_ent["pos"] and (ep_gr.x + ep_gr.y) % 5 == 0:
					var d_ray := _make_godray_sprite(Vector2(102.0, 160.0), Color(bm_ray.r, bm_ray.g, bm_ray.b, 0.17))
					d_ray.position = _grid_to_world(ep_gr) + Vector2(-20.0, -72.0 + _elev_y_offset(2))
					fx_layer.add_child(d_ray)
					clerestory_nodes.append({"pos": ep_gr, "node": d_ray})
					landmark_rays += 1

	# Scrolling low-lying dungeon mist shader (1 single quad = practically 0% GPU cost!)
	if mist_shader != null:
		var mist := ColorRect.new()
		mist.position = Vector2.ZERO
		mist.size = Vector2(map_w * TILE_SIZE, map_h * TILE_SIZE)
		mist.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mist.light_mask = 0
		var mmat := ShaderMaterial.new()
		mmat.shader = mist_shader
		mmat.set_shader_parameter("mist_color", current_biome.get("mist", Color(0.42, 0.54, 0.74, 1.0)))
		mist.material = mmat
		fx_layer.add_child(mist)

	# Camera-Following Biome Atmospheric Motes (Dust / Embers / Cistern Mist / Arcane Sparks / Cathedral Gold!)
	biome_motes = CPUParticles2D.new()
	biome_motes.position = _grid_to_world(player_ent["pos"])
	biome_motes.texture = art.ember_tex
	biome_motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	biome_motes.emission_rect_extents = Vector2(460.0, 290.0)
	biome_motes.amount = 24
	biome_motes.lifetime = 4.8
	biome_motes.preprocess = 2.6
	var m_vy: float = float(current_biome.get("mote_vel_y", -8.0))
	biome_motes.direction = Vector2(0.35, -1.0 if m_vy < 0.0 else 1.0).normalized()
	biome_motes.spread = 42.0
	biome_motes.gravity = Vector2(2.0, m_vy * 0.35)
	biome_motes.initial_velocity_min = maxf(6.0, absf(m_vy) * 0.45)
	biome_motes.initial_velocity_max = maxf(14.0, absf(m_vy) * 1.15)
	var m_sc: float = float(current_biome.get("mote_scale", 0.22))
	biome_motes.scale_amount_min = m_sc * 0.65
	biome_motes.scale_amount_max = m_sc * 1.45
	biome_motes.color = current_biome.get("mote_color", Color(0.95, 0.90, 0.72, 0.40))
	biome_motes.z_index = 18
	biome_motes.light_mask = 0
	fx_layer.add_child(biome_motes)

	# Sculpted 4-Corner Pulsing Gothic L-Bracket Hover Reticle + Subtle Floor Wash (unlit so colors stay crisp!)
	hover_rect = Node2D.new()
	hover_rect.light_mask = 0
	hover_brackets.clear()
	var hs: float = float(TILE_SIZE) * 0.46
	var arm: float = 9.0
	hover_wash = Polygon2D.new()
	hover_wash.light_mask = 0
	hover_wash.polygon = PackedVector2Array([
		Vector2(-hs + 2.0, -hs + 2.0), Vector2(hs - 2.0, -hs + 2.0),
		Vector2(hs - 2.0, hs - 2.0), Vector2(-hs + 2.0, hs - 2.0),
	])
	hover_wash.color = Color(0.42, 0.88, 1.0, 0.10)
	hover_rect.add_child(hover_wash)
	var corner_defs: Array = [
		PackedVector2Array([Vector2(-hs, -hs + arm), Vector2(-hs, -hs), Vector2(-hs + arm, -hs)]),
		PackedVector2Array([Vector2(hs - arm, -hs), Vector2(hs, -hs), Vector2(hs, -hs + arm)]),
		PackedVector2Array([Vector2(hs, hs - arm), Vector2(hs, hs), Vector2(hs - arm, hs)]),
		PackedVector2Array([Vector2(-hs + arm, hs), Vector2(-hs, hs), Vector2(-hs, hs - arm)]),
	]
	for c_pts in corner_defs:
		var br := Line2D.new()
		br.light_mask = 0
		br.width = 2.0
		br.joint_mode = Line2D.LINE_JOINT_SHARP
		br.default_color = Color(0.42, 0.88, 1.0, 0.78)
		br.points = c_pts
		hover_rect.add_child(br)
		hover_brackets.append(br)
	hover_rect.visible = false
	fx_layer.add_child(hover_rect)

	# Live Rube Goldberg Scrolling Chevron Trajectory Preview Line & Outlined Impact Badge!
	preview_line = Line2D.new()
	preview_line.width = 11.0
	preview_line.default_color = Color(1.0, 0.78, 0.22, 0.94)
	_apply_telegraph_mat(preview_line, Color(1.0, 0.78, 0.22, 0.94), 2.8)
	preview_line.visible = false
	fx_layer.add_child(preview_line)

	preview_badge = Label.new()
	preview_badge.add_theme_font_size_override("font_size", 13)
	preview_badge.add_theme_color_override("font_color", Color("#fde047"))
	_style_outlined_label(preview_badge, 4)
	preview_badge.visible = false
	fx_layer.add_child(preview_badge)

	# Spawn Traps & Visible Pressure Plates from DungeonGen
	for tr in gen.get("traps", []):
		var tp: Vector2i = tr["pos"]
		traps[tp] = tr
		if bool(tr.get("revealed", false)):
			_spawn_trap_visual(tr)

	# Spawn Clockwork Foundry Obstacles (Flame Vents, Shock Coils, Pistons, Crumbling Slabs, Saws, Drawbridges, Winch Gates!)
	if obstacles_sys != null:
		obstacles_sys.setup_floor(gen.get("obstacles", []))

	# Spawn Player, Props, and Monsters
	player_ent = _spawn_entity(player_ent)
	for prop in gen["props"]:
		_spawn_entity(prop)
	for mon in gen["monsters"]:
		_spawn_entity(mon)

	cam.position = _entity_world_center(player_ent["pos"], 1)
	if realtime_mode and realtime != null:
		realtime.reset_floor_state()
	if wow != null:
		wow.reset_floor()
	if living != null:
		living.reset_floor()
	if emergent_chains != null:
		emergent_chains.reset_floor()
	Engine.time_scale = 1.0
	if diorama_3d != null:
		diorama_3d.rebuild_for_current_floor()
		diorama_3d.set_enabled(diorama_3d_enabled)
	assign_all_foundry_work_idles()
	_recompute_fov_and_minimap()
	if not realtime_mode:
		_rebuild_active_telegraphs()
	_silent_floor_init = false
	_refresh_hud()
	if slice_director != null:
		slice_director.on_after_floor_build()

func get_chasm_rim_material(chp: Vector2i) -> ShaderMaterial:
	if chasm_mat == null:
		return null
	var rl: int = 0 if (chasms.has(chp + Vector2i(-1, 0)) or wooden_bridges.has(chp + Vector2i(-1, 0))) else 1
	var rr: int = 0 if (chasms.has(chp + Vector2i(1, 0)) or wooden_bridges.has(chp + Vector2i(1, 0))) else 1
	var rt: int = 0 if (chasms.has(chp + Vector2i(0, -1)) or wooden_bridges.has(chp + Vector2i(0, -1))) else 1
	var rb: int = 0 if (chasms.has(chp + Vector2i(0, 1)) or wooden_bridges.has(chp + Vector2i(0, 1))) else 1
	var mask_key: int = rl | (rr << 1) | (rt << 2) | (rb << 3)
	if not chasm_rim_mats.has(mask_key):
		var cm_m := ShaderMaterial.new()
		cm_m.shader = chasm_abyss_shader
		for u_key in ["abyss_mist_tint", "abyss_core_tint", "abyss_glow_tint", "mist_density", "abyss_arch_strength"]:
			cm_m.set_shader_parameter(u_key, chasm_mat.get_shader_parameter(u_key))
		cm_m.set_shader_parameter("rim_mask", Vector4(float(rl), float(rr), float(rt), float(rb)))
		chasm_rim_mats[mask_key] = cm_m
	return chasm_rim_mats[mask_key]

func add_batched_floor_sprite(spr: Sprite2D, pass_tag: String) -> void:
	if floor_layer == null:
		return
	var tex_id: int = spr.texture.get_rid().get_id() if spr.texture != null else 0
	var mat_id: int = spr.material.get_rid().get_id() if spr.material != null else 0
	var bkey: String = "%s_%d_%d_%d_%d" % [pass_tag, spr.z_index, tex_id, mat_id, int(spr.texture_filter)]
	var bucket: Node2D = _floor_batch_buckets.get(bkey) as Node2D
	if bucket == null or not is_instance_valid(bucket) or bucket.get_parent() != floor_layer:
		bucket = Node2D.new()
		floor_layer.add_child(bucket)
		_floor_batch_buckets[bkey] = bucket
	bucket.add_child(spr)

func add_batched_chasm_sprite(spr: Sprite2D) -> void:
	if surface_layer == null:
		return
	var mat_id: int = spr.material.get_rid().get_id() if spr.material != null else 0
	var bkey: String = "ch_%d" % mat_id
	var bucket: Node2D = _chasm_batch_buckets.get(bkey) as Node2D
	if bucket == null or not is_instance_valid(bucket) or bucket.get_parent() != surface_layer:
		bucket = Node2D.new()
		surface_layer.add_child(bucket)
		_chasm_batch_buckets[bkey] = bucket
	bucket.add_child(spr)

func add_batched_surface_sprite(spr: Sprite2D, kind_tag: String) -> void:
	if surface_layer == null:
		return
	var mat_id: int = spr.material.get_rid().get_id() if spr.material != null else 0
	# Keep refractive WET tiles grouped consecutively by elevation so Godot shares 1 screen-texture copy across the whole pool!
	var bkey: String = ("sf_WET_%d" % spr.z_index) if kind_tag == "WET" else ("sf_%s_%d_%d" % [kind_tag, spr.z_index, mat_id])
	var bucket: Node2D = _surface_batch_buckets.get(bkey) as Node2D
	if bucket == null or not is_instance_valid(bucket) or bucket.get_parent() != surface_layer:
		bucket = Node2D.new()
		surface_layer.add_child(bucket)
		_surface_batch_buckets[bkey] = bucket
	bucket.add_child(spr)

func _has_open_neighbor(p: Vector2i) -> bool: return arch.has_open_neighbor(p)
func _spawn_stairs_marker(p: Vector2i) -> void: arch.spawn_stairs_marker(p)
func _spawn_wall_with_occluder(p: Vector2i) -> Node2D: return arch.spawn_wall_with_occluder(p)
func _spawn_door_node(d_spec: Dictionary) -> Node2D: return arch.spawn_door_node(d_spec)
func _toggle_door(p: Vector2i, force_open: bool = false, quiet: bool = true) -> void:
	arch.toggle_door(p, force_open, quiet)
	if diorama_3d != null and diorama_3d.has_method("mark_gi_dirty"):
		diorama_3d.call("mark_gi_dirty", true)
func _breach_cracked_wall(p: Vector2i) -> void:
	arch.breach_cracked_wall(p)
	if diorama_3d != null and diorama_3d.has_method("mark_gi_dirty"):
		diorama_3d.call("mark_gi_dirty", true)
func _damage_wall_at(p: Vector2i, dmg: int, dmg_type: String = "MELEE", hit_dir: Vector2i = Vector2i.ZERO, silent_chip: bool = false) -> bool:
	return destruct.damage_wall_at(p, dmg, dmg_type, hit_dir, silent_chip) if destruct != null else false
func _damage_door_at(p: Vector2i, dmg: int, dmg_type: String = "MELEE", hit_dir: Vector2i = Vector2i.ZERO) -> bool:
	return destruct.damage_door_at(p, dmg, dmg_type, hit_dir) if destruct != null else false
func _damage_prop(ent: Dictionary, dmg: int, dmg_type: String = "MELEE", hit_dir: Vector2i = Vector2i.ZERO) -> bool:
	return destruct.damage_prop(ent, dmg, dmg_type, hit_dir) if destruct != null else false

func _make_godray_sprite(sz: Vector2, col: Color) -> Sprite2D: return vfx.make_godray_sprite(sz, col)
func _make_fire_flame_sprite(sz: Vector2, _seed_val: float, speed_val: float = 2.6, inten: float = 0.92) -> Sprite2D: return vfx.make_fire_flame_sprite(sz, _seed_val, speed_val, inten)
func _make_heat_haze_sprite(sz: Vector2, seed_val: float, str_val: float = 0.0038) -> Sprite2D: return vfx.make_heat_haze_sprite(sz, seed_val, str_val)
func _make_ember_gradient() -> Gradient: return vfx.make_ember_gradient()
func _make_smoke_gradient() -> Gradient: return vfx.make_smoke_gradient()

func _attach_wall_chains(w_node: Node2D) -> void: arch.attach_wall_chains(w_node)
func _attach_broken_sconce(w_node: Node2D) -> void: arch.attach_broken_sconce(w_node)
func _build_tile_cliffs(p: Vector2i) -> void: arch.build_tile_cliffs(p)
func _attach_wall_sconce(w_node: Node2D, wall_pos: Vector2i) -> void: arch.attach_wall_sconce(w_node, wall_pos)

func _pick_hero_model_key() -> String:
	return CharacterRig3D.get_hero_model_key(hero_data)

func _pick_entity_texture(spec: Dictionary) -> Texture2D:
	var kind: String = str(spec.get("kind", ""))
	if kind == "PLAYER":
		return art.hero_tex
	if kind == "ALLY":
		return art.ally_tex
	if kind == "PROP":
		var pk: String = str(spec.get("prop_kind", ""))
		if pk == "BRAZIER":
			return art.brazier_tex
		elif pk == "FORGE_ANVIL":
			return art.anvil_tex
		elif pk == "PRISM":
			return art.prism_tex
		elif pk == "SHRINE":
			return art.shrine_tex
		elif pk == "CROWN":
			return art.crown_tex
		elif pk == "BOULDER":
			return art.boulder_tex
		elif pk == "ARC_PYLON":
			return art.prism_tex
		return art.oil_cask_tex
	if str(spec.get("archetype", "")) == "BOSS":
		return art.boss_tex
	if str(spec.get("archetype", "")) == "ORC" or str(spec.get("name", "")).contains("Orc"):
		return art.orc_tex
	return art.goblin_tex

func _spawn_entity(spec: Dictionary) -> Dictionary:
	var sz_t: int = int(spec.get("size_tiles", 1))
	var gp_spawn: Vector2i = spec["pos"]
	if not chasms.has(gp_spawn):
		spec["_last_solid_tile"] = gp_spawn
	var half_s: float = float(sz_t) * TILE_SIZE * 0.5
	# Ground-plane Y-sort anchor (keeps elevated z=2 & jumping units strictly in front of North walls!)
	var root_node := Node2D.new()
	root_node.position = Vector2(float(gp_spawn.x) * TILE_SIZE + half_s, float(gp_spawn.y) * TILE_SIZE + half_s)
	var node := Node2D.new()
	node.position = Vector2(0.0, _elev_y_offset(_get_elev(gp_spawn)))
	root_node.add_child(node)

	# Two-layer silky radial contact shadow (soft outer penumbra + tight dark foot umbra!)
	var sh_mult: float = 1.9 if sz_t >= 2 else 1.0
	if art.soft_shadow_tex != null:
		var shadow_spr := Sprite2D.new()
		shadow_spr.texture = art.soft_shadow_tex
		shadow_spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		shadow_spr.position = Vector2(0.0, 14.0 * sh_mult)
		var sh_base_sc := Vector2(0.84 * sh_mult, 0.72 * sh_mult)
		shadow_spr.scale = sh_base_sc
		shadow_spr.set_meta("base_scale", sh_base_sc)
		node.add_child(shadow_spr)
		spec["shadow_poly"] = shadow_spr
	else:
		var shadow := Polygon2D.new()
		var s_pts := PackedVector2Array()
		for i in range(16):
			var a: float = (TAU * float(i)) / 16.0
			s_pts.append(Vector2(cos(a) * 15.0 * sh_mult, sin(a) * 6.0 * sh_mult + 14.0 * sh_mult))
		shadow.polygon = s_pts
		shadow.color = Color(0.0, 0.0, 0.0, 0.65)
		node.add_child(shadow)
		spec["shadow_poly"] = shadow

	# Real-time Directional Torchlight Cast Shadow (swings & stretches away from nearest live light!)
	if spec.get("kind") in ["PLAYER", "MONSTER", "ALLY"] or str(spec.get("prop_kind", "")) in ["BOULDER", "OIL_CASK", "BRAZIER", "FORGE_ANVIL", "PRISM", "ARC_PYLON", "CRUMBLING_PILLAR"]:
		var csh := Polygon2D.new()
		csh.position = Vector2(0.0, 14.0 * sh_mult)
		csh.polygon = PackedVector2Array([
			Vector2(0.0, -5.5 * sh_mult),
			Vector2(26.0 * sh_mult, -9.0 * sh_mult),
			Vector2(34.0 * sh_mult, 0.0),
			Vector2(26.0 * sh_mult, 9.0 * sh_mult),
			Vector2(0.0, 5.5 * sh_mult),
		])
		csh.color = Color(0.01, 0.01, 0.03, 0.34)
		csh.z_index = -1
		node.add_child(csh)
		spec["cast_shadow"] = csh

	if spec.get("kind") in ["PLAYER", "MONSTER", "ALLY"]:
		# Subtle diegetic ground allegiance halo ring beneath feet (Antique Gold Hero / Crimson Threat / Sapphire Ally)
		var al_ring := Line2D.new()
		al_ring.light_mask = 0
		al_ring.width = 1.8 if sz_t < 2 else 2.6
		al_ring.closed = true
		al_ring.z_index = -1
		var al_pts := PackedVector2Array()
		for i in range(24):
			var a: float = (TAU * float(i)) / 24.0
			al_pts.append(Vector2(cos(a) * 18.5 * sh_mult, sin(a) * 8.0 * sh_mult + 14.0 * sh_mult))
		al_ring.points = al_pts
		if spec.get("kind") == "PLAYER":
			al_ring.default_color = Color(0.95, 0.78, 0.34, 0.30)
		elif spec.get("kind") == "ALLY":
			al_ring.default_color = Color(0.32, 0.82, 1.0, 0.36)
		else:
			al_ring.default_color = Color(0.92, 0.24, 0.22, 0.32)
		node.add_child(al_ring)
		spec["allegiance_ring"] = al_ring

	if spec.get("kind") == "PLAYER":
		var ring := Polygon2D.new()
		var r_pts := PackedVector2Array()
		for i in range(20):
			var a: float = (TAU * float(i)) / 20.0
			r_pts.append(Vector2(cos(a) * 24.0, sin(a) * 13.0 + 12.0))
		ring.polygon = r_pts
		ring.color = Color(0.22, 0.74, 0.97, 0.42)
		ring.visible = braced
		node.add_child(ring)
		spec["brace_ring"] = ring

	# Dead Cells / Hades 3D-to-2D Articulated Rig for Hero, Monsters, Allies & Towering 2x2 Stone Statues!
	var spr := Sprite2D.new()
	var is_statue: bool = (spec.get("kind") == "PROP" and str(spec.get("prop_kind", "")) == "STATUE")
	var is_unit: bool = spec.get("kind") in ["PLAYER", "MONSTER", "ALLY"] or is_statue
	if is_unit:
		var arch: String = "HERO"
		if is_statue:
			arch = "STATUE"
		elif spec.get("kind") == "ALLY":
			arch = "ALLY"
		elif spec.get("kind") == "MONSTER":
			arch = str(spec.get("archetype", "GOBLIN"))
		var rig := CharacterRig3D.new()
		var vp_px: int = 256 if (sz_t >= 2 or arch == "BOSS" or spec.get("kind") == "PLAYER") else 192
		var model_ov: String = ""
		var hero_id_ov: String = ""
		if spec.get("kind") == "PLAYER":
			model_ov = _pick_hero_model_key()
			hero_id_ov = str(hero_data.get("id", "sun_vanguard"))
		elif is_statue:
			model_ov = "hero_knight"
		rig.setup(arch, vp_px, model_ov, hero_id_ov)
		if spec.get("kind") == "PLAYER":
			rig.set_lantern_lit(lantern_lit)
		elif spec.get("kind") == "MONSTER" and bool(spec.get("is_overseer", false)):
			rig.set_overseer_regalia(true)
		if spec.get("kind") == "PLAYER":
			var p_spawn: Vector2i = spec.get("pos", Vector2i(4, 9))
			rig.snap_facing_direction(Vector2i(-1, 1) if p_spawn.x > int(map_w / 2) else Vector2i(1, 1))
		elif is_statue:
			rig.snap_facing_direction(Vector2i(1, 1))
		elif spec.get("kind") == "MONSTER":
			var m_spawn: Vector2i = spec.get("pos", Vector2i(20, 12))
			rig.snap_facing_direction(Vector2i(1, 1) if m_spawn.x < int(map_w / 2) and entry_pos.x > int(map_w / 2) else Vector2i(-1, 1))
		if is_statue:
			# Freeze statue as carved stone monument + cast real-time 2D shadow!
			rig.render_target_update_mode = SubViewport.UPDATE_ONCE
			var occ := LightOccluder2D.new()
			var poly := OccluderPolygon2D.new()
			poly.polygon = PackedVector2Array([Vector2(-26, -18), Vector2(26, -18), Vector2(26, 22), Vector2(-26, 22)])
			occ.occluder = poly
			node.add_child(occ)
		node.add_child(rig)
		spec["rig3d"] = rig
		assign_foundry_work_idle(spec)

		spr.texture = rig.get_texture()
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		# Real 2D PointLight2D + LightOccluder2D chiaroscuro illumination!
		var display_scale: float = 0.78 if sz_t >= 2 else (0.56 if arch == "BOSS" else (0.37 if spec.get("kind") == "PLAYER" else 0.46))
		spr.scale = Vector2(display_scale, display_scale)
		spr.offset = Vector2(0.0, -float(vp_px) * 0.36)
		spr.position = Vector2(0.0, 15.0 * sh_mult)
		if outline_3d_shader != null:
			var omat := ShaderMaterial.new()
			omat.shader = outline_3d_shader
			if arch == "BOSS":
				omat.set_shader_parameter("emissive_tint", Vector3(1.0, 0.42, 0.12))
				omat.set_shader_parameter("emissive_strength", 0.90)
				omat.set_shader_parameter("rim_boost", 0.32)
			elif bool(spec.get("is_overseer", false)):
				omat.set_shader_parameter("emissive_tint", Vector3(1.0, 0.80, 0.28))
				omat.set_shader_parameter("emissive_strength", 0.72)
				omat.set_shader_parameter("rim_boost", 0.30)
			elif arch == "ALLY":
				omat.set_shader_parameter("emissive_tint", Vector3(0.32, 0.80, 1.0))
				omat.set_shader_parameter("emissive_strength", 0.72)
			elif spec.get("kind") == "PLAYER":
				omat.set_shader_parameter("emissive_tint", Vector3(1.0, 0.88, 0.65))
				omat.set_shader_parameter("emissive_strength", 0.42)
				omat.set_shader_parameter("rim_boost", 0.30)
			elif is_statue:
				omat.set_shader_parameter("rim_boost", 0.14)
			spr.material = omat
	elif spec.get("kind") == "PROP" and str(spec.get("prop_kind", "")) in ["BOULDER", "OIL_CASK", "PRISM", "ARC_PYLON", "BRAZIER", "FORGE_ANVIL", "CRUMBLING_PILLAR"]:
		# Real 3D-to-2D Sculpted PBR Prop (160x160 supersampled, UPDATE_ONCE static = 0 idle GPU cost!)
		var pk_3d: String = str(spec.get("prop_kind", "BOULDER"))
		var prig = PropRig3DScript.new()
		prig.setup(pk_3d, 160, str(spec.get("orientation", "NE")))
		node.add_child(prig)
		spec["prop_rig3d"] = prig

		spr.texture = prig.get_texture()
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		if pk_3d == "CRUMBLING_PILLAR":
			spr.scale = Vector2(0.50, 0.50)
			spr.offset = Vector2(0.0, -58.0)
			spr.position = Vector2(0.0, 16.0)
		else:
			spr.scale = Vector2(0.45, 0.45)
			spr.offset = Vector2(0.0, -50.0)
			spr.position = Vector2(0.0, 15.0)
		if outline_3d_shader != null:
			var pmat := ShaderMaterial.new()
			pmat.shader = outline_3d_shader
			if pk_3d == "BRAZIER":
				pmat.set_shader_parameter("emissive_tint", Vector3(1.0, 0.52, 0.14))
				pmat.set_shader_parameter("emissive_strength", 1.15)
			elif pk_3d == "PRISM":
				pmat.set_shader_parameter("emissive_tint", Vector3(0.26, 0.86, 1.0))
				pmat.set_shader_parameter("emissive_strength", 1.05)
			elif pk_3d == "ARC_PYLON":
				pmat.set_shader_parameter("emissive_tint", Vector3(0.18, 0.90, 1.0))
				pmat.set_shader_parameter("emissive_strength", 0.85)
			elif pk_3d == "FORGE_ANVIL":
				pmat.set_shader_parameter("emissive_tint", Vector3(1.0, 0.62, 0.18))
				pmat.set_shader_parameter("emissive_strength", 0.28)
			elif pk_3d == "OIL_CASK":
				pmat.set_shader_parameter("emissive_tint", Vector3(1.0, 0.56, 0.22))
				pmat.set_shader_parameter("emissive_strength", 0.22)
				pmat.set_shader_parameter("rim_boost", 0.42)
			elif pk_3d == "BOULDER":
				pmat.set_shader_parameter("rim_boost", 0.38)
			elif pk_3d == "CRUMBLING_PILLAR":
				pmat.set_shader_parameter("rim_boost", 0.34)
			spr.material = pmat
	else:
		# Bottom-pivoted HD-2D sprite for Painted Props (Braziers, Runic Anvil, Shrines)
		var tex: Texture2D = _pick_entity_texture(spec)
		spr.texture = tex
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var tex_h: float = float(tex.get_height()) if tex != null else 64.0
		spr.offset = Vector2(0.0, -tex_h * 0.5 + 2.0)
		spr.position = Vector2(0.0, 15.0)
		spr.scale = Vector2(1.0, 1.0)
		if living_shader != null and str(spec.get("prop_kind", "")) == "BRAZIER":
			var lmat := ShaderMaterial.new()
			lmat.shader = living_shader
			lmat.set_shader_parameter("sway_amp", 2.4)
			lmat.set_shader_parameter("sway_speed", 8.5)
			lmat.set_shader_parameter("phase_offset", float(str(spec.get("id", "x")).hash() % 31))
			spr.material = lmat
	node.add_child(spr)
	spec["sprite"] = spr

	if spec.get("kind") == "MONSTER":
		var hp_y: float = -78.0 if sz_t >= 2 else -56.0
		# Sleek Dark-Forged Obsidian & Hammered-Brass Monster Micro HP Bar + delayed damage drain trail + armor pips!
		var hp_drop := ColorRect.new()
		hp_drop.position = Vector2(-21, hp_y - 1.0)
		hp_drop.size = Vector2(43, 9)
		hp_drop.color = Color(0.01, 0.01, 0.02, 0.65)
		node.add_child(hp_drop)
		var is_vip: bool = bool(spec.get("is_overseer", false)) or str(spec.get("archetype", "")) == "BOSS"
		var hp_rim := ColorRect.new()
		hp_rim.position = Vector2(-21, hp_y - 2.0)
		hp_rim.size = Vector2(42, 9)
		hp_rim.color = Color("#b88936") if is_vip else Color("#5c4f40")
		node.add_child(hp_rim)
		var hp_bg := ColorRect.new()
		hp_bg.position = Vector2(-20, hp_y - 1.0)
		hp_bg.size = Vector2(40, 7)
		hp_bg.color = Color(0.04, 0.04, 0.07, 0.96)
		node.add_child(hp_bg)
		# Dark Souls / Hades delayed cream-gold "damage drain" trail bar!
		var hp_trail := ColorRect.new()
		hp_trail.position = Vector2(-19, hp_y)
		hp_trail.size = Vector2(38, 5)
		hp_trail.color = Color(1.0, 0.94, 0.76, 0.95)
		node.add_child(hp_trail)
		spec["hp_trail"] = hp_trail
		var hp_fill := ColorRect.new()
		hp_fill.position = Vector2(-19, hp_y)
		hp_fill.size = Vector2(38, 5)
		hp_fill.color = Color("#ea580c") if str(spec.get("archetype", "")) == "BOSS" else (Color("#e11d48") if bool(spec.get("is_overseer", false)) else Color("#dc2626"))
		node.add_child(hp_fill)
		spec["hp_fill"] = hp_fill
		# Subtle top metallic bevel glint + 25%/50%/75% tactical segment ticks
		var hp_glint := ColorRect.new()
		hp_glint.position = Vector2(-19, hp_y)
		hp_glint.size = Vector2(38, 1)
		hp_glint.color = Color(1.0, 0.94, 0.88, 0.32)
		node.add_child(hp_glint)
		for tk_x in [-10.0, 0.0, 9.0]:
			var tk := ColorRect.new()
			tk.position = Vector2(tk_x, hp_y)
			tk.size = Vector2(1, 5)
			tk.color = Color(0.02, 0.03, 0.06, 0.45)
			node.add_child(tk)
		# Golden-amber Poise / Stagger bar tucked cleanly beneath HP bar (+0 3D draw calls!)
		var poise_bg := ColorRect.new()
		poise_bg.position = Vector2(-20, hp_y + 7.0)
		poise_bg.size = Vector2(40, 3)
		poise_bg.color = Color(0.05, 0.04, 0.03, 0.94)
		node.add_child(poise_bg)
		spec["poise_bg"] = poise_bg
		var poise_fill := ColorRect.new()
		poise_fill.position = Vector2(-19, hp_y + 7.0)
		poise_fill.size = Vector2(38, 3)
		poise_fill.color = Color("#f59e0b")
		node.add_child(poise_fill)
		spec["poise_fill"] = poise_fill
		# Steel armor pips tucked right below Poise bar for armored Shield Wardens / Brutes / Bosses!
		var arm_v: int = int(spec.get("armor", 0))
		if arm_v > 0:
			var pips_n: int = mini(5, arm_v)
			for pi in range(pips_n):
				var apip := ColorRect.new()
				apip.position = Vector2(-19.0 + float(pi) * 7.5, hp_y + 11.5)
				apip.size = Vector2(5.5, 2.5)
				apip.color = Color("#93c5fd")
				node.add_child(apip)

		var alert_lbl := Label.new()
		alert_lbl.position = Vector2(-10, hp_y - 18.0)
		alert_lbl.add_theme_font_size_override("font_size", 13)
		_style_outlined_label(alert_lbl, 3)
		alert_lbl.text = "💤" if str(spec.get("alert", "UNWARY")) == "UNWARY" else ""
		node.add_child(alert_lbl)
		spec["alert_lbl"] = alert_lbl

		if bool(spec.get("is_overseer", false)):
			var crown_lbl := Label.new()
			crown_lbl.position = Vector2(-10, hp_y - 35.0)
			crown_lbl.add_theme_font_size_override("font_size", 14)
			crown_lbl.add_theme_color_override("font_color", Color("#fde047"))
			_style_outlined_label(crown_lbl, 4)
			crown_lbl.text = "👑"
			node.add_child(crown_lbl)
			spec["overseer_crown"] = crown_lbl
			var ov_ring := Line2D.new()
			ov_ring.closed = true
			ov_ring.width = 2.0
			ov_ring.default_color = Color(1.0, 0.84, 0.25, 0.55)
			var ov_pts := PackedVector2Array()
			var ov_rx: float = 24.0 if sz_t >= 2 else 17.0
			var ov_ry: float = 15.0 if sz_t >= 2 else 10.0
			for oi in range(18):
				var oa: float = TAU * float(oi) / 18.0
				ov_pts.append(Vector2(cos(oa) * ov_rx, sin(oa) * ov_ry + 11.0))
			ov_ring.points = ov_pts
			if unshaded_mat != null:
				ov_ring.material = unshaded_mat
			node.add_child(ov_ring)

	if spec.get("kind") == "PROP" and spec.get("prop_kind") == "PRISM":
		var ori_lbl := Label.new()
		ori_lbl.position = Vector2(-10, -54)
		ori_lbl.add_theme_font_size_override("font_size", 12)
		ori_lbl.add_theme_color_override("font_color", Color("#7dd3fc"))
		ori_lbl.text = "◇ %s" % str(spec.get("orientation", "NE"))
		node.add_child(ori_lbl)
		spec["ori_lbl"] = ori_lbl
	elif spec.get("kind") == "PROP" and spec.get("prop_kind") == "ARC_PYLON":
		spr.modulate = Color("#22d3ee")
		if art.medallion_tex != null and floor_nodes.has(spec["pos"]):
			var py_med := Sprite2D.new()
			py_med.texture = art.medallion_tex
			py_med.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			py_med.position = _grid_to_world(spec["pos"]) + Vector2(0.0, _elev_y_offset(_get_elev(spec["pos"])))
			py_med.z_index = 3 if _get_elev(spec["pos"]) >= 2 else 1
			floor_layer.add_child(py_med)
			var arr_pm: Array = floor_nodes[spec["pos"]]
			arr_pm.append(py_med)
		var py_lbl := Label.new()
		py_lbl.position = Vector2(-28, -56)
		py_lbl.add_theme_font_size_override("font_size", 11)
		py_lbl.add_theme_color_override("font_color", Color("#67e8f9"))
		py_lbl.text = "⚡ PYLON"
		node.add_child(py_lbl)
		spec["pylon_lbl"] = py_lbl
		# Glowing runic copper floor conduits visibly linking the Pylon to its Chasm Bridge!
		var c_lines: Array = []
		var bt_arr: Array = spec.get("bridge_tiles", [])
		if bt_arr.size() > 0:
			var mid_bt: Vector2i = bt_arr[int(bt_arr.size() / 2)]
			var p_w: Vector2 = _grid_to_world(spec["pos"]) + Vector2(0.0, 10.0)
			var b_w: Vector2 = _grid_to_world(mid_bt) + Vector2(0.0, 8.0)
			var bend_w := Vector2(b_w.x + 28.0, p_w.y)
			var cl := Line2D.new()
			cl.width = 3.0
			cl.default_color = Color(0.13, 0.83, 0.93, 0.45)
			cl.points = PackedVector2Array([p_w, bend_w, b_w])
			cl.z_index = 3
			floor_layer.add_child(cl)
			c_lines.append(cl)
		spec["conduit_lines"] = c_lines

	if spec.has("light_color"):
		var pl := PointLight2D.new()
		pl.texture = light_tex
		pl.color = spec["light_color"]
		pl.energy = float(spec.get("light_energy", 1.6))
		pl.texture_scale = float(spec.get("light_scale", 2.6))
		pl.height = 44.0
		var pk_l: String = str(spec.get("prop_kind", ""))
		pl.shadow_enabled = not (pk_l in ["PRISM", "ARC_PYLON", "FORGE_ANVIL", "SHRINE", "CROWN"])
		pl.shadow_filter = PointLight2D.SHADOW_FILTER_PCF5 if spec.get("kind") == "PLAYER" else PointLight2D.SHADOW_FILTER_NONE
		pl.shadow_filter_smooth = 2.8 if spec.get("kind") == "PLAYER" else 0.0
		pl.shadow_color = Color(0.02, 0.03, 0.07, 0.72)
		node.add_child(pl)
		spec["light"] = pl
		spec["base_light_energy"] = pl.energy
		spec["base_light_scale"] = pl.texture_scale

		# Additive pulsing glow halo for luminous WorldEnvironment bloom on flames/prisms/bosses!
		if spec.get("kind") != "PLAYER":
			var halo := Sprite2D.new()
			halo.texture = light_tex
			halo.material = add_blend_mat
			var lc: Color = spec["light_color"]
			halo.modulate = Color(lc.r * 1.4, lc.g * 1.4, lc.b * 1.4, 0.36)
			halo.position = Vector2(0, -18)
			var bscale: float = 0.52 if str(spec.get("archetype", "")) == "BOSS" else 0.36
			halo.scale = Vector2(bscale, bscale)
			node.add_child(halo)
			spec["glow_halo"] = halo
			spec["glow_base_scale"] = bscale

			# Slanted volumetric cathedral godrays over major landmarks (Forge, Shrine, Crown)!
			var pk_g: String = str(spec.get("prop_kind", ""))
			if pk_g in ["FORGE_ANVIL", "SHRINE", "CROWN"]:
				var rcol := Color(0.82, 0.45, 1.0, 0.32) if pk_g == "SHRINE" else (Color(1.0, 0.88, 0.38, 0.38) if pk_g == "CROWN" else Color(1.0, 0.72, 0.32, 0.24))
				var gr := _make_godray_sprite(Vector2(84.0, 128.0), rcol)
				gr.position = Vector2(-16.0, -58.0)
				node.add_child(gr)

	if spec.get("embers", false):
		# Real-time FBM Volumetric Licking Flame + Soft Glowing Embers + Rising Smoke!
		var is_bz: bool = (spec.get("kind") == "PROP" and str(spec.get("prop_kind", "")) == "BRAZIER")
		if is_bz:
			var f_spr := _make_fire_flame_sprite(Vector2(46.0, 46.0), float(str(spec["id"]).hash() % 29), 2.9, 0.96)
			f_spr.position = Vector2(0.0, -37.0)
			node.add_child(f_spr)
			spec["fire_flame"] = f_spr
			if heat_haze_shader != null:
				var hh := _make_heat_haze_sprite(Vector2(48.0, 48.0), rng.randf_range(0.0, 50.0), 0.0036)
				hh.position = Vector2(0.0, -56.0)
				hh.z_index = 18
				node.add_child(hh)
				spec["fire_haze"] = hh

			var smoke := CPUParticles2D.new()
			smoke.position = Vector2(0.0, -44.0)
			smoke.texture = art.ember_tex
			smoke.amount = 8
			smoke.lifetime = 1.5
			smoke.direction = Vector2(0.15, -1.0)
			smoke.spread = 26.0
			smoke.initial_velocity_min = 10.0
			smoke.initial_velocity_max = 22.0
			smoke.gravity = Vector2(4.0, -8.0)
			smoke.scale_amount_min = 0.85
			smoke.scale_amount_max = 1.65
			smoke.color_ramp = _make_smoke_gradient()
			node.add_child(smoke)
			spec["fire_smoke"] = smoke

		var parts := CPUParticles2D.new()
		parts.texture = art.ember_tex
		parts.amount = 18
		parts.lifetime = 1.05
		parts.position = Vector2(0, -28)
		parts.direction = Vector2(0, -1)
		parts.spread = 42.0
		parts.initial_velocity_min = 18.0
		parts.initial_velocity_max = 46.0
		parts.gravity = Vector2(0, -16)
		parts.scale_amount_min = 0.25
		parts.scale_amount_max = 0.58
		parts.color_ramp = _make_ember_gradient()
		node.add_child(parts)
		spec["fire_embers"] = parts

	entity_layer.add_child(root_node)
	spec["node"] = root_node
	spec["vis_root"] = node
	entities.append(spec)
	if realtime_mode and realtime != null:
		realtime.init_entity(spec)
	return spec

func _compute_liquid_depth_uniform(p: Vector2i) -> float: return elemental.compute_liquid_depth_uniform(p)
func _compute_flow_dir(p: Vector2i) -> Vector2: return elemental.compute_flow_dir(p)
func _compute_oil_fire_danger(p: Vector2i) -> float: return elemental.compute_oil_fire_danger(p)
func _compute_neighbor_mask(p: Vector2i, kind: String) -> Vector4: return elemental.compute_neighbor_mask(p, kind)
func _sync_surface_visual(p: Vector2i) -> void: elemental.sync_surface_visual(p)
func _refresh_surface_neighbors(p: Vector2i) -> void: elemental.refresh_surface_neighbors(p)
func _wake_dormant_fluid(p: Vector2i) -> void: elemental.wake_dormant_fluid(p)
func _wake_adjacent_dormant_fluids(p: Vector2i) -> void: elemental.wake_adjacent_dormant_fluids(p)
func _clear_surface_at(p: Vector2i) -> void:
	elemental.clear_surface_at(p)
	if diorama_3d != null and diorama_3d.has_method("mark_gi_dirty"):
		diorama_3d.call("mark_gi_dirty", false)
func _set_surface(p: Vector2i, kind: String, silent_init: bool = false) -> void:
	var old_kind: String = str(surfaces.get(p, ""))
	elemental.set_surface(p, kind, silent_init)
	if diorama_3d != null and diorama_3d.has_method("mark_gi_dirty") and (kind == "BURNING" or kind == "ACID" or kind == "WET" or kind == ""):
		diorama_3d.call("mark_gi_dirty", false)
	if kind == "BURNING" and old_kind != "BURNING" and wow != null and not _wow_in_fire_hook:
		_wow_in_fire_hook = true
		wow.on_fire_at_tile(p)
		_wow_in_fire_hook = false

func is_tile_known(p: Vector2i) -> bool:
	return explored_tiles.has(p) or blueprint_tiles.has(p)

func _cleanup_intro_pan_fx() -> void:
	for n in _intro_pan_fx_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_intro_pan_fx_nodes.clear()

func _populate_blueprint_memory() -> void:
	for p in floor_nodes.keys():
		blueprint_tiles[p] = true
	for p in wall_nodes.keys():
		blueprint_tiles[p] = true
	for p in doors.keys():
		blueprint_tiles[p] = true
	for p in wooden_bridges.keys():
		blueprint_tiles[p] = true
	for p in chasms.keys():
		blueprint_tiles[p] = true
	for ch_b in chandeliers:
		blueprint_tiles[ch_b["pos"]] = true
		blueprint_tiles[ch_b["winch_pos"]] = true
	blueprint_tiles[stairs_pos] = true

func _get_hero_camera_home() -> Vector2:
	if player_ent.is_empty():
		return Vector2(144.0, 144.0)
	if player_ent.has("wpos"):
		return (player_ent["wpos"] as Vector2) + Vector2(0.0, _elev_y_offset(_get_elev(player_ent["pos"])))
	return _entity_world_center(player_ent["pos"], 1)

func _get_intro_pan_boss() -> Dictionary:
	# Prioritize living Wing Bosses (archetype == "BOSS"), otherwise first living Floor Overseer!
	for e in entities:
		if e.get("kind") == "MONSTER" and int(e.get("hp", 0)) > 0 and str(e.get("archetype", "")) == "BOSS":
			return e
	var ovs: Array = get_living_overseers()
	if not ovs.is_empty():
		return ovs[0]
	return {}

func _get_entity_camera_focus(ent: Dictionary) -> Vector2:
	var sz_t: int = int(ent.get("size_tiles", 1))
	if ent.has("wpos"):
		return (ent["wpos"] as Vector2) + Vector2(0.0, _elev_y_offset(_get_elev(ent["pos"])))
	return _entity_world_center(ent["pos"], sz_t)

func _build_intro_pan_waypoints() -> Array[Vector2]:
	var hero_w: Vector2 = _get_hero_camera_home()
	var boss_ent: Dictionary = _get_intro_pan_boss()
	_intro_pan_has_boss = not boss_ent.is_empty()
	_intro_pan_boss_wp_idx = -1
	_intro_pan_boss_pos = Vector2.ZERO
	_intro_pan_boss_title = ""
	_intro_pan_boss_sub = ""
	if _intro_pan_has_boss:
		_intro_pan_boss_pos = _get_entity_camera_focus(boss_ent)
		var is_wing_boss: bool = (str(boss_ent.get("archetype", "")) == "BOSS")
		_intro_pan_boss_zoom = clampf(target_zoom * (1.04 if is_wing_boss else 1.12), 1.46, 1.66)
		var b_name: String = str(boss_ent.get("name", "Floor Overseer")).to_upper()
		_intro_pan_boss_title = ("👑 WING BOSS  ·  %s" % b_name) if is_wing_boss else ("👑 FLOOR OVERSEER  ·  %s" % b_name)
		var b_desc: String = str(boss_ent.get("role_desc", "")).strip_edges()
		_intro_pan_boss_sub = b_desc if b_desc != "" else "Eliminate to Unseal the Descending Stairs"

	# Compute exact playable interior bounding box (walkable tiles, bridges & chasms — excluding outer solid-stone padding!)
	var min_x: float = 999999.0
	var max_x: float = -999999.0
	var min_y: float = 999999.0
	var max_y: float = -999999.0
	var min_ev: int = 99
	var max_ev: int = -99
	var low_sum := Vector2.ZERO
	var low_cnt: int = 0
	for p in floor_nodes.keys():
		if walls.has(p):
			continue
		var wp: Vector2 = _grid_to_world(p)
		if wp.x < min_x: min_x = wp.x
		if wp.x > max_x: max_x = wp.x
		if wp.y < min_y: min_y = wp.y
		if wp.y > max_y: max_y = wp.y
		var ev_p: int = _get_elev(p)
		if ev_p < min_ev: min_ev = ev_p
		if ev_p > max_ev: max_ev = ev_p
		if ev_p <= 0 and not chasms.has(p):
			low_sum += wp
			low_cnt += 1
	if min_x >= max_x or min_y >= max_y:
		min_x = float(TILE_SIZE) * 2.0
		max_x = float(maxi(6, map_w - 2)) * float(TILE_SIZE)
		min_y = float(TILE_SIZE) * 2.0
		max_y = float(maxi(6, map_h - 2)) * float(TILE_SIZE)

	# Build a continuous panoramic U-loop across ALL 4 quadrants (top sweep -> Boss Spotlight -> bottom sweep -> Hero!)
	var left_x: float = lerpf(min_x, max_x, 0.22)
	var mid_x: float = lerpf(min_x, max_x, 0.50)
	var right_x: float = lerpf(min_x, max_x, 0.78)
	var top_y: float = lerpf(min_y, max_y, 0.24)
	var bot_y: float = lerpf(min_y, max_y, 0.77)
	var mid_y: float = lerpf(min_y, max_y, 0.50)

	var hero_on_left: bool = (hero_w.x <= mid_x)
	var hero_on_top: bool = (hero_w.y <= mid_y)
	var near_x: float = left_x if hero_on_left else right_x
	var far_x: float = right_x if hero_on_left else left_x
	var near_y: float = top_y if hero_on_top else bot_y
	var far_y: float = bot_y if hero_on_top else top_y

	var hero_ev: int = _get_elev(player_ent.get("pos", Vector2i(4, 4))) if not player_ent.is_empty() else 1
	var is_multitier_climb: bool = ((max_ev - min_ev) >= 2 and hero_ev >= max_ev - 1)

	var raw_pts: Array[Vector2] = []
	var boss_raw_idx: int = -1
	if is_multitier_climb:
		# Low-to-High Cinematic Reveal: start in sunken quench/abyss -> sweep Central Crucible Heart & Overseer -> crest UP onto Hero Overlook!
		var low_anchor: Vector2 = (low_sum / float(low_cnt)) if low_cnt >= 6 else Vector2(mid_x, bot_y)
		var wp_low_a := Vector2(lerpf(low_anchor.x, far_x, 0.35), clampf(low_anchor.y, min_y + 96.0, max_y - 72.0))
		var wp_mid_a := Vector2(mid_x, mid_y)
		var wp_hi_far := Vector2(far_x, near_y)
		if _intro_pan_has_boss:
			raw_pts = [low_anchor, wp_low_a, _intro_pan_boss_pos, wp_mid_a, wp_hi_far, hero_w]
			boss_raw_idx = 2
		else:
			raw_pts = [low_anchor, wp_low_a, wp_mid_a, wp_hi_far, hero_w]
	else:
		var wp0 := Vector2(lerpf(near_x, mid_x, 0.65), near_y)
		var wp1 := Vector2(far_x, near_y)
		var wp2 := Vector2(far_x, far_y)
		var wp3 := Vector2(mid_x, far_y)
		var wp4 := Vector2(near_x, far_y)
		# Insert exact Boss / Overseer center right between the top and bottom sweeps so the spotlight lands dead-center!
		raw_pts = [wp0, wp1, wp2, wp3, wp4, hero_w]
		if _intro_pan_has_boss:
			raw_pts = [wp0, wp1, _intro_pan_boss_pos, wp2, wp3, wp4, hero_w]
			boss_raw_idx = 2
	var out: Array[Vector2] = []
	for idx_r in range(raw_pts.size()):
		var pt: Vector2 = raw_pts[idx_r]
		var is_boss_pt: bool = (_intro_pan_has_boss and idx_r == boss_raw_idx)
		if is_boss_pt:
			if not out.is_empty() and out[out.size() - 1].distance_to(pt) < 32.0:
				out[out.size() - 1] = pt
			else:
				out.append(pt)
			_intro_pan_boss_wp_idx = out.size() - 1
		elif out.is_empty() or out[out.size() - 1].distance_to(pt) >= 48.0:
			out.append(pt)
	if out.is_empty() or out[out.size() - 1].distance_to(hero_w) > 1.0:
		out.append(hero_w)
	return out

func _eval_catmull_rom_raw(u: float) -> Vector2:
	var n: int = _intro_pan_waypoints.size()
	if n == 0:
		return Vector2.ZERO
	if n == 1:
		return _intro_pan_waypoints[0]
	var segs: int = n - 1
	var scaled: float = clampf(u, 0.0, 1.0) * float(segs)
	var i: int = mini(int(floor(scaled)), segs - 1)
	var t: float = scaled - float(i)
	var p0: Vector2 = _intro_pan_waypoints[maxi(0, i - 1)]
	var p1: Vector2 = _intro_pan_waypoints[i]
	var p2: Vector2 = _intro_pan_waypoints[mini(n - 1, i + 1)]
	var p3: Vector2 = _intro_pan_waypoints[mini(n - 1, i + 2)]
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * (
		(2.0 * p1) +
		(-p0 + p2) * t +
		(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
		(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)

func _build_intro_pan_arclength_table() -> void:
	_intro_pan_samples.clear()
	_intro_pan_cum_dist.clear()
	_intro_pan_total_dist = 0.0
	_intro_pan_boss_u = 0.0
	var segs: int = maxi(1, _intro_pan_waypoints.size() - 1)
	var steps_per_seg: int = 16
	var total_steps: int = segs * steps_per_seg
	for s in range(total_steps + 1):
		var pt: Vector2 = _eval_catmull_rom_raw(float(s) / float(total_steps))
		if s > 0:
			_intro_pan_total_dist += _intro_pan_samples[s - 1].distance_to(pt)
		_intro_pan_samples.append(pt)
		_intro_pan_cum_dist.append(_intro_pan_total_dist)
	if _intro_pan_has_boss and _intro_pan_boss_wp_idx > 0 and _intro_pan_total_dist > 0.01:
		var bs_idx: int = clampi(_intro_pan_boss_wp_idx * steps_per_seg, 0, total_steps)
		_intro_pan_boss_u = clampf(_intro_pan_cum_dist[bs_idx] / _intro_pan_total_dist, 0.12, 0.85)

func _eval_intro_pan_pos(u: float) -> Vector2:
	if _intro_pan_samples.is_empty():
		return _eval_catmull_rom_raw(u)
	if _intro_pan_total_dist <= 0.01:
		return _intro_pan_samples[_intro_pan_samples.size() - 1]
	var target_d: float = clampf(u, 0.0, 1.0) * _intro_pan_total_dist
	for i in range(1, _intro_pan_cum_dist.size()):
		if _intro_pan_cum_dist[i] >= target_d:
			var d0: float = _intro_pan_cum_dist[i - 1]
			var d1: float = _intro_pan_cum_dist[i]
			var f: float = (target_d - d0) / maxf(0.0001, d1 - d0)
			return _intro_pan_samples[i - 1].lerp(_intro_pan_samples[i], f)
	return _intro_pan_samples[_intro_pan_samples.size() - 1]

func _spawn_intro_pan_vip_highlights() -> void:
	_cleanup_intro_pan_fx()
	if fx_layer == null or not is_instance_valid(fx_layer):
		return
	var targets: Array[Dictionary] = []
	for ov in get_living_overseers():
		var is_wb: bool = (str(ov.get("archetype", "")) == "BOSS" or int(ov.get("size_tiles", 1)) >= 2)
		targets.append({"pos": _get_entity_camera_focus(ov), "col": Color("#fb923c") if is_wb else Color("#fde047"), "rad": 42.0 if is_wb else 26.0})
	if targets.is_empty():
		targets.append({"pos": _grid_to_world(stairs_pos) + Vector2(0.0, _elev_y_offset(_get_elev(stairs_pos))), "col": Color("#4ade80"), "rad": 24.0})
	for td in targets:
		var ring := Line2D.new()
		ring.z_index = 47
		ring.closed = true
		ring.width = 2.6
		ring.default_color = td["col"]
		ring.position = td["pos"]
		if add_blend_mat != null:
			ring.material = add_blend_mat
		var rpts := PackedVector2Array()
		var rr: float = float(td["rad"])
		for k in range(24):
			var a: float = TAU * float(k) / 24.0
			rpts.append(Vector2(cos(a) * rr, sin(a) * rr * 0.72))
		ring.points = rpts
		fx_layer.add_child(ring)
		_intro_pan_fx_nodes.append(ring)

func start_floor_intro_pan() -> bool:
	if player_ent.is_empty() or floor_nodes.is_empty():
		_pending_intro_pan = false
		return false
	_pending_intro_pan = false
	_intro_pan_waypoints = _build_intro_pan_waypoints()
	if _intro_pan_waypoints.size() < 2:
		return false
	_build_intro_pan_arclength_table()
	# Slow panoramic sweep + Mid-Pan Boss/Overseer Spotlight Zoom + Dedicated Hero Zoom-In Finale!
	# Scaled smoothly for wider 44x28 multi-room compounds (~315 px/s) without dragging!
	var hero_zoom_sec: float = 1.85
	if _intro_pan_has_boss and _intro_pan_boss_u > 0.05:
		var pre_dist: float = _intro_pan_total_dist * _intro_pan_boss_u
		var post_dist: float = _intro_pan_total_dist * (1.0 - _intro_pan_boss_u)
		var pre_sec: float = clampf(pre_dist / 315.0, 1.60, 2.60)
		var boss_sec: float = 2.25
		var post_sec: float = clampf(post_dist / 315.0, 2.90, 4.20)
		_intro_pan_duration = pre_sec + boss_sec + post_sec + hero_zoom_sec
		_intro_pan_t_boss_in = pre_sec / _intro_pan_duration
		_intro_pan_t_boss_out = (pre_sec + boss_sec) / _intro_pan_duration
		_intro_pan_t_hero_in = (pre_sec + boss_sec + post_sec) / _intro_pan_duration
	else:
		var tour_sec: float = clampf(_intro_pan_total_dist / 305.0, 5.2, 7.2)
		_intro_pan_duration = tour_sec + hero_zoom_sec
		_intro_pan_t_boss_in = 0.0
		_intro_pan_t_boss_out = 0.0
		_intro_pan_t_hero_in = tour_sec / _intro_pan_duration
	_intro_pan_elapsed = 0.0
	_intro_pan_boss_sting_played = false
	_intro_pan_boss_card_shown = false
	_intro_pan_start_zoom = clampf(target_zoom * 0.66, 0.86, 0.98)
	intro_pan_active = true
	cam.position = _intro_pan_waypoints[0]
	cam.offset = Vector2.ZERO
	cam.zoom = Vector2(_intro_pan_start_zoom, _intro_pan_start_zoom)
	_spawn_intro_pan_vip_highlights()
	_recompute_fov_and_minimap()
	if ui != null:
		var roman_d: Array[String] = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]
		var d_tag: String = roman_d[clampi(depth - 1, 0, roman_d.size() - 1)]
		var title_s: String = ("PUZZLE TRIAL %d  ·  %s" % [current_trial_num, current_room_name.to_upper()]) if is_puzzle_mode else ("DEPTH %s  ·  %s" % [d_tag, current_room_name.to_upper()])
		var sub_parts := PackedStringArray()
		var ovs: Array = get_living_overseers()
		if not ovs.is_empty():
			var ov_names := PackedStringArray()
			for ov in ovs:
				ov_names.append(str(ov.get("name", "Overseer")))
			sub_parts.append("👑 Target: %s" % ", ".join(ov_names))
		if not crucible_condition.is_empty() and str(crucible_condition.get("id", "CLEAR")) != "CLEAR":
			sub_parts.append("%s %s" % [str(crucible_condition.get("icon", "⚙")), str(crucible_condition.get("name", ""))])
		elif not current_biome.is_empty():
			sub_parts.append(str(current_biome.get("name", "Sunken Undercroft")))
		_intro_pan_floor_title = title_s
		_intro_pan_floor_sub = "   ·   ".join(sub_parts)
		ui.show_intro_pan_overlay(_intro_pan_floor_title, _intro_pan_floor_sub)
	if sfx != null:
		sfx.play("focus_in", -11.5, 0.92)
	return true

func _step_intro_pan(delta: float) -> void:
	_intro_pan_elapsed += delta
	var raw_t: float = clampf(_intro_pan_elapsed / maxf(0.1, _intro_pan_duration), 0.0, 1.0)
	var cur_z: float = _intro_pan_start_zoom
	var hero_z_blend: float = 0.0
	var boss_spotlight_amp: float = 0.0

	if _intro_pan_has_boss and _intro_pan_t_boss_out > _intro_pan_t_boss_in:
		if raw_t < _intro_pan_t_boss_in:
			# Phase 1: Wide sweep across top half arriving smoothly on the Boss / Overseer!
			var p1: float = clampf(raw_t / maxf(0.001, _intro_pan_t_boss_in), 0.0, 1.0)
			var u1: float = p1 * p1 * (3.0 - 2.0 * p1) * _intro_pan_boss_u
			cam.position = _eval_intro_pan_pos(u1)
			cur_z = _intro_pan_start_zoom
		elif raw_t < _intro_pan_t_boss_out:
			# Phase 2: Dramatic Boss / Floor Overseer Spotlight Zoom-In -> Hold -> Pull-Back!
			var bt: float = clampf((raw_t - _intro_pan_t_boss_in) / maxf(0.001, _intro_pan_t_boss_out - _intro_pan_t_boss_in), 0.0, 1.0)
			cam.position = _intro_pan_boss_pos
			if bt < 0.28:
				var zin: float = bt / 0.28
				boss_spotlight_amp = zin * zin * (3.0 - 2.0 * zin)
			elif bt < 0.68:
				boss_spotlight_amp = 1.0
			else:
				var zout: float = (bt - 0.68) / 0.32
				boss_spotlight_amp = 1.0 - (zout * zout * (3.0 - 2.0 * zout))
			cur_z = lerpf(_intro_pan_start_zoom, _intro_pan_boss_zoom, boss_spotlight_amp)
			if not _intro_pan_boss_sting_played:
				_intro_pan_boss_sting_played = true
				if sfx != null:
					sfx.play_stinger("alert_spotted", -5.5)
					sfx.play_voice_emblem("malakor")
			if not _intro_pan_boss_card_shown and ui != null:
				_intro_pan_boss_card_shown = true
				ui.set_intro_pan_callout(_intro_pan_boss_title, _intro_pan_boss_sub, true)
		elif raw_t < _intro_pan_t_hero_in:
			# Phase 3: Wide sweep across the bottom half returning smoothly to the Hero!
			if _intro_pan_boss_card_shown and ui != null:
				_intro_pan_boss_card_shown = false
				ui.set_intro_pan_callout(_intro_pan_floor_title, _intro_pan_floor_sub, false)
			var p3: float = clampf((raw_t - _intro_pan_t_boss_out) / maxf(0.001, _intro_pan_t_hero_in - _intro_pan_t_boss_out), 0.0, 1.0)
			var u3: float = lerpf(_intro_pan_boss_u, 1.0, p3 * p3 * (3.0 - 2.0 * p3))
			cam.position = _eval_intro_pan_pos(u3)
			cur_z = _intro_pan_start_zoom
		else:
			# Phase 4: Locked squarely on Hero for full wide -> gameplay zoom-in finale!
			if _intro_pan_boss_card_shown and ui != null:
				_intro_pan_boss_card_shown = false
				ui.set_intro_pan_callout(_intro_pan_floor_title, _intro_pan_floor_sub, false)
			cam.position = _get_hero_camera_home()
			var zt: float = clampf((raw_t - _intro_pan_t_hero_in) / maxf(0.001, 1.0 - _intro_pan_t_hero_in), 0.0, 1.0)
			hero_z_blend = zt * zt * (3.0 - 2.0 * zt)
			cur_z = lerpf(_intro_pan_start_zoom, target_zoom, hero_z_blend)
	else:
		# Standard 2-phase full-map sweep -> Hero zoom-in (Puzzle Trials / boss-free rooms)
		var split_t: float = _intro_pan_t_hero_in
		var move_t: float = clampf(raw_t / maxf(0.001, split_t), 0.0, 1.0)
		var move_u: float = move_t * move_t * (3.0 - 2.0 * move_t)
		cam.position = _eval_intro_pan_pos(move_u)
		var z_t: float = clampf((raw_t - split_t) / maxf(0.001, 1.0 - split_t), 0.0, 1.0)
		hero_z_blend = z_t * z_t * (3.0 - 2.0 * z_t)
		cur_z = lerpf(_intro_pan_start_zoom, target_zoom, hero_z_blend)

	cam.offset = Vector2.ZERO
	cam.zoom = Vector2(cur_z, cur_z)
	_cull_intro_pan_renderers()
	if ambient_darkness != null:
		var base_amb: Color = current_biome.get("ambient", Color(0.46, 0.50, 0.60, 1.0))
		var pan_amb := Color(minf(0.72, base_amb.r + 0.11), minf(0.74, base_amb.g + 0.11), minf(0.78, base_amb.b + 0.12), 1.0)
		ambient_darkness.color = pan_amb.lerp(base_amb, hero_z_blend)
	for fx_n in _intro_pan_fx_nodes:
		if is_instance_valid(fx_n) and fx_n is Node2D:
			var pulse_r: float = (1.0 + boss_spotlight_amp * 0.24) + sin(flicker_time * (7.5 if boss_spotlight_amp > 0.1 else 5.2)) * 0.12
			(fx_n as Node2D).scale = Vector2(pulse_r, pulse_r)
	if raw_t >= 1.0:
		finish_floor_intro_pan(false)

func _cull_intro_pan_renderers() -> void:
	if not intro_pan_active or cam == null:
		return
	var vp_sz: Vector2 = get_viewport_rect().size
	if vp_sz.x < 64.0 or vp_sz.y < 64.0:
		vp_sz = Vector2(1280.0, 720.0)
	var z_val: float = maxf(0.35, cam.zoom.x)
	var half_view: Vector2 = (vp_sz * 0.5) / z_val
	var light_rect := Rect2(cam.position - (half_view + Vector2(120.0, 110.0)), (half_view + Vector2(120.0, 110.0)) * 2.0)
	var rig_rect := Rect2(cam.position - (half_view + Vector2(96.0, 96.0)), (half_view + Vector2(96.0, 96.0)) * 2.0)
	var allow_rig_sleep: bool = _intro_pan_elapsed > 0.08
	var pan_slot: int = int(Engine.get_process_frames()) % 3

	for sc_l in wall_sconces:
		var sp: Vector2i = sc_l["pos"]
		var sw := Vector2((float(sp.x) + 0.5) * float(TILE_SIZE), (float(sp.y) + 0.5) * float(TILE_SIZE))
		var in_l: bool = light_rect.has_point(sw)
		var raw_scl: Variant = sc_l.get("light")
		if is_instance_valid(raw_scl):
			(raw_scl as PointLight2D).enabled = in_l
		var raw_scs: Variant = sc_l.get("sparks")
		if is_instance_valid(raw_scs):
			(raw_scs as CPUParticles2D).emitting = in_l

	for ch_f in chandeliers:
		var raw_chl: Variant = ch_f.get("light")
		if is_instance_valid(raw_chl):
			var cp_f: Vector2i = ch_f["pos"]
			var cw := Vector2((float(cp_f.x) + 0.5) * float(TILE_SIZE), (float(cp_f.y) + 0.5) * float(TILE_SIZE))
			(raw_chl as PointLight2D).enabled = (not bool(ch_f.get("dropped", false))) and light_rect.has_point(cw)

	if is_instance_valid(stairs_node):
		var stl := stairs_node.get_node_or_null("StairsLight")
		if stl is PointLight2D:
			(stl as PointLight2D).enabled = light_rect.has_point(stairs_node.position)

	var rig_idx: int = 0
	for e in entities:
		var raw_en: Variant = e.get("node")
		if not is_instance_valid(raw_en):
			continue
		var en: Node2D = raw_en
		var ep_w: Vector2 = en.position
		var in_l: bool = light_rect.has_point(ep_w)
		var in_r: bool = rig_rect.has_point(ep_w)
		var is_pl: bool = str(e.get("kind", "")) == "PLAYER"
		var is_boss_e: bool = str(e.get("archetype", "")) == "BOSS"
		var raw_l: Variant = e.get("light")
		if is_instance_valid(raw_l):
			var pl_n: PointLight2D = raw_l
			pl_n.enabled = (in_l and lantern_lit) if is_pl else in_l
			if not pl_n.has_meta("pan_orig_shadow"):
				pl_n.set_meta("pan_orig_shadow", pl_n.shadow_enabled)
			pl_n.shadow_enabled = bool(pl_n.get_meta("pan_orig_shadow", false)) if (is_pl or is_boss_e) else false
		var raw_em: Variant = e.get("fire_embers")
		if is_instance_valid(raw_em):
			(raw_em as CPUParticles2D).emitting = in_l
		var raw_sm: Variant = e.get("fire_smoke")
		if is_instance_valid(raw_sm):
			(raw_sm as CPUParticles2D).emitting = in_l
		var raw_hz_p: Variant = e.get("fire_haze")
		if is_instance_valid(raw_hz_p):
			(raw_hz_p as CanvasItem).visible = in_l and (cam.zoom.x > _intro_pan_start_zoom + 0.12)
		if e.get("rig3d") != null and is_instance_valid(e["rig3d"]):
			var r3: CharacterRig3D = e["rig3d"]
			if str(e.get("prop_kind", "")) != "HERO_STATUE":
				if not allow_rig_sleep:
					r3.set_rig_sleeping(false)
					r3.render_target_update_mode = SubViewport.UPDATE_ALWAYS
				elif not in_r:
					r3.set_rig_sleeping(true)
					r3.render_target_update_mode = SubViewport.UPDATE_DISABLED
				elif is_pl or is_boss_e:
					r3.set_rig_sleeping(false)
					r3.render_target_update_mode = SubViewport.UPDATE_ALWAYS if (cam.zoom.x > _intro_pan_start_zoom + 0.08) else (SubViewport.UPDATE_ONCE if (int(Engine.get_process_frames()) % 2 == 0) else SubViewport.UPDATE_DISABLED)
				else:
					r3.set_rig_sleeping(false)
					r3.render_target_update_mode = SubViewport.UPDATE_ONCE if (rig_idx % 3 == pan_slot) else SubViewport.UPDATE_DISABLED
				rig_idx += 1
		if e.get("prop_rig3d") != null and is_instance_valid(e["prop_rig3d"]):
			var pk: String = str(e.get("prop_kind", ""))
			if pk in ["PRISM", "ARC_PYLON"]:
				var pr3: SubViewport = e["prop_rig3d"]
				if not allow_rig_sleep:
					pr3.render_target_update_mode = SubViewport.UPDATE_ALWAYS
				elif not in_r:
					pr3.render_target_update_mode = SubViewport.UPDATE_DISABLED
				else:
					pr3.render_target_update_mode = SubViewport.UPDATE_ONCE if (rig_idx % 3 == pan_slot) else SubViewport.UPDATE_DISABLED
				rig_idx += 1

func _restore_pan_light_shadows() -> void:
	for e in entities:
		var raw_l: Variant = e.get("light")
		if is_instance_valid(raw_l):
			var pl_n: PointLight2D = raw_l
			if pl_n.has_meta("pan_orig_shadow"):
				pl_n.shadow_enabled = bool(pl_n.get_meta("pan_orig_shadow", pl_n.shadow_enabled))
				pl_n.remove_meta("pan_orig_shadow")

func skip_floor_intro_pan() -> void:
	if intro_pan_active:
		finish_floor_intro_pan(true)

func finish_floor_intro_pan(was_skipped: bool = false) -> void:
	intro_pan_active = false
	_pending_intro_pan = false
	_restore_pan_light_shadows()
	_populate_blueprint_memory()
	_cleanup_intro_pan_fx()
	if ambient_darkness != null:
		ambient_darkness.color = current_biome.get("ambient", Color(0.46, 0.50, 0.60, 1.0))
	if not player_ent.is_empty():
		cam.position = _get_hero_camera_home()
	cam.offset = Vector2.ZERO
	cam.zoom = Vector2(target_zoom, target_zoom)
	if ui != null:
		ui.hide_intro_pan_overlay(was_skipped)
	_recompute_fov_and_minimap()
	_refresh_hud()
	var is_3d_fin: bool = (diorama_3d != null and diorama_3d.active)
	if slice_director != null:
		slice_director.sync_2d_bypass_state(is_3d_fin)
	if not player_ent.is_empty():
		if is_instance_valid(player_ent.get("light")):
			(player_ent["light"] as PointLight2D).enabled = lantern_lit
		if is_instance_valid(player_ent.get("rig3d")):
			var p_r3_fin: CharacterRig3D = player_ent["rig3d"]
			p_r3_fin.set_rig_sleeping(false)
			p_r3_fin.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if slice_director != null:
		slice_director.enforce_play_mode_chrome()
	if sfx != null:
		sfx.play("ui_arm", -12.5)

func is_entity_in_fov(e: Dictionary) -> bool:
	var ep: Vector2i = e.get("pos", Vector2i(-99, -99))
	var sz_t: int = int(e.get("size_tiles", 1))
	if sz_t <= 1:
		return visible_tiles.has(ep)
	for dy in range(sz_t):
		for dx in range(sz_t):
			if visible_tiles.has(Vector2i(ep.x + dx, ep.y + dy)):
				return true
	return false

func _recompute_fov_and_minimap(force_2d_sync: bool = false) -> void:
	var pp: Vector2i = player_ent["pos"]
	var closed_d: Dictionary = {}
	for dp in doors.keys():
		if not bool(doors[dp].get("open", false)):
			closed_d[dp] = true
	var fov_rad: int = 8 if lantern_lit else 4
	visible_tiles = DungeonGen.compute_fov(pp, fov_rad, walls, map_w, map_h, closed_d)
	for p in visible_tiles.keys():
		explored_tiles[p] = true
		_wake_dormant_fluid(p)

	# Update current named room banner
	for rm in room_meta:
		var r: Rect2i = rm["rect"]
		if r.has_point(pp):
			current_room_name = str(rm.get("name", "Stone Vault"))
			break

	var pan_reveal: bool = intro_pan_active
	var is_3d_act_fov: bool = (diorama_3d != null and diorama_3d.active)
	# Skip massive hidden 2D WorldLayer sweeps (wall_nodes/floor_nodes/surfaces/sconces) while 3D Diorama is active,
	# except on initial floor sync, intro-pan state transitions, manual explored_tiles clears, or F8 2D switch!
	var need_2d_sweep: bool = force_2d_sync or (not is_3d_act_fov) or (not _fov_2d_synced_for_floor) or (pan_reveal != _last_pan_reveal_2d) or (explored_tiles.size() <= visible_tiles.size())
	if is_3d_act_fov and not force_2d_sync:
		_fov_2d_needs_resync = true
	else:
		_fov_2d_needs_resync = false
	if need_2d_sweep:
		_fov_2d_synced_for_floor = true
		_last_pan_reveal_2d = pan_reveal
		var dim_col := Color(0.38, 0.43, 0.56, 1.0)
		var collar_vis_col := Color(1.06, 1.10, 1.22, 1.0)
		var collar_dim_col := Color(0.68, 0.72, 0.86, 1.0)

		# Reveal outer 2-tile backing collar masonry whenever its adjacent inner wall is explored/visible (works even with Intro Pan off!)
		var collar_vis_set: Dictionary = {}
		var collar_exp_set: Dictionary = {}
		for p_c in wall_nodes.keys():
			var raw_wc: Variant = wall_nodes[p_c]
			if not is_instance_valid(raw_wc) or not bool((raw_wc as Node).get_meta("is_outer_collar", false)):
				continue
			var adj_v: bool = false
			var adj_e: bool = false
			for dy_c in range(-1, 2):
				for dx_c in range(-1, 2):
					if dx_c == 0 and dy_c == 0:
						continue
					var np_c := Vector2i((p_c as Vector2i).x + dx_c, (p_c as Vector2i).y + dy_c)
					if visible_tiles.has(np_c):
						adj_v = true
					if is_tile_known(np_c):
						adj_e = true
			if adj_v:
				collar_vis_set[p_c] = true
				explored_tiles[p_c] = true
			if adj_e:
				collar_exp_set[p_c] = true

		for p in floor_nodes.keys():
			var is_vis: bool = pan_reveal or visible_tiles.has(p) or collar_vis_set.has(p)
			var is_exp: bool = pan_reveal or is_tile_known(p) or collar_exp_set.has(p)
			var mult_c: Color = Color.WHITE if is_vis else dim_col
			var arr: Array = floor_nodes[p]
			for n in arr:
				if not is_instance_valid(n):
					continue
				if n is CPUParticles2D:
					var p_vis: bool = pan_reveal or visible_tiles.has(p)
					(n as CPUParticles2D).visible = p_vis
					(n as CPUParticles2D).emitting = p_vis
					continue
				var ci: CanvasItem = n
				ci.visible = is_exp
				var base_m: Color = ci.get_meta("base_modulate", Color.WHITE)
				ci.modulate = Color(base_m.r * mult_c.r, base_m.g * mult_c.g, base_m.b * mult_c.b, base_m.a)

		for p in wall_nodes.keys():
			var raw_wn: Variant = wall_nodes[p]
			if not is_instance_valid(raw_wn):
				continue
			var wn: Node2D = raw_wn
			var is_collar: bool = bool(wn.get_meta("is_outer_collar", false))
			if is_collar:
				var c_vis: bool = pan_reveal or visible_tiles.has(p) or collar_vis_set.has(p)
				var c_exp: bool = pan_reveal or is_tile_known(p) or collar_exp_set.has(p)
				wn.visible = c_exp
				wn.modulate = collar_vis_col if c_vis else collar_dim_col
			else:
				var is_vis: bool = pan_reveal or visible_tiles.has(p)
				var is_exp: bool = pan_reveal or is_tile_known(p)
				wn.visible = is_exp
				wn.modulate = Color.WHITE if is_vis else dim_col
				if wn.has_meta("occluder"):
					var raw_occ: Variant = wn.get_meta("occluder")
					if is_instance_valid(raw_occ):
						(raw_occ as LightOccluder2D).visible = is_vis

		for dp in doors.keys():
			var raw_dn: Variant = doors[dp].get("node")
			var d_vis_f: bool = pan_reveal or visible_tiles.has(dp)
			if is_instance_valid(raw_dn):
				var dn: Node2D = raw_dn
				dn.visible = pan_reveal or is_tile_known(dp)
				dn.modulate = Color.WHITE if d_vis_f else dim_col
			var raw_docc: Variant = doors[dp].get("occluder")
			if is_instance_valid(raw_docc):
				(raw_docc as LightOccluder2D).visible = (not bool(doors[dp].get("open", false))) and d_vis_f

		for bp_f in wooden_bridges.keys():
			var raw_bn: Variant = wooden_bridges[bp_f].get("node")
			if is_instance_valid(raw_bn):
				var bn: Node2D = raw_bn
				bn.visible = pan_reveal or is_tile_known(bp_f)
				if int(wooden_bridges[bp_f].get("burning", 0)) > 0:
					bn.modulate = Color(1.42, 0.74, 0.36, 1.0) if (pan_reveal or visible_tiles.has(bp_f)) else Color(0.65, 0.38, 0.22, 1.0)
				else:
					bn.modulate = Color.WHITE if (pan_reveal or visible_tiles.has(bp_f)) else dim_col

		for ch_f in chandeliers:
			var cp_f: Vector2i = ch_f["pos"]
			var wp_f: Vector2i = ch_f["winch_pos"]
			var ch_exp: bool = pan_reveal or is_tile_known(cp_f) or is_tile_known(wp_f)
			var ch_vis: bool = pan_reveal or visible_tiles.has(cp_f) or visible_tiles.has(wp_f)
			for ck in ["node", "ring_node", "rope_line"]:
				var raw_cn: Variant = ch_f.get(ck)
				if is_instance_valid(raw_cn):
					(raw_cn as CanvasItem).visible = ch_exp
					(raw_cn as CanvasItem).modulate = Color.WHITE if ch_vis else dim_col
			var raw_wn_c: Variant = ch_f.get("winch_node")
			if is_instance_valid(raw_wn_c):
				(raw_wn_c as CanvasItem).visible = pan_reveal or is_tile_known(wp_f)
				if not bool(ch_f.get("dropped", false)):
					(raw_wn_c as CanvasItem).modulate = Color.WHITE if (pan_reveal or visible_tiles.has(wp_f)) else dim_col
			var raw_chl_f: Variant = ch_f.get("light")
			if is_instance_valid(raw_chl_f):
				(raw_chl_f as PointLight2D).enabled = ch_vis and not bool(ch_f.get("dropped", false))

		for p in surface_nodes.keys():
			var raw_sn: Variant = surface_nodes[p]
			if not is_instance_valid(raw_sn):
				continue
			var sn: CanvasItem = raw_sn
			var is_vis: bool = pan_reveal or visible_tiles.has(p)
			# Permanent abyssal chasms persist in Hitman Blueprint Memory; live fluids/hazards stay hidden until real FOV!
			var is_exp: bool = pan_reveal or (is_tile_known(p) if chasms.has(p) else explored_tiles.has(p))
			sn.visible = is_exp
			sn.modulate = Color.WHITE if is_vis else dim_col

		for p in film_nodes.keys():
			var raw_fn: Variant = film_nodes[p]
			if not is_instance_valid(raw_fn):
				continue
			var fn_c: CanvasItem = raw_fn
			fn_c.visible = pan_reveal or explored_tiles.has(p)
			fn_c.modulate = Color.WHITE if (pan_reveal or visible_tiles.has(p)) else dim_col

		for p in oil_water_flame_nodes.keys():
			var raw_on: Variant = oil_water_flame_nodes[p]
			if not is_instance_valid(raw_on):
				continue
			var on_c: CanvasItem = raw_on
			on_c.visible = pan_reveal or explored_tiles.has(p)
			on_c.modulate = Color.WHITE if (pan_reveal or visible_tiles.has(p)) else dim_col

		for p in air_gas_nodes.keys():
			var raw_ag: Variant = air_gas_nodes[p]
			if is_instance_valid(raw_ag):
				var ag_c: CanvasItem = raw_ag
				ag_c.visible = pan_reveal or explored_tiles.has(p)
				ag_c.modulate = Color.WHITE if (pan_reveal or visible_tiles.has(p)) else dim_col

		for wf_k in waterfall_nodes.keys():
			var winfo: Dictionary = waterfall_nodes[wf_k]
			var raw_wfn: Variant = winfo.get("node")
			if is_instance_valid(raw_wfn):
				var w_p: Vector2i = winfo["high_p"]
				var l_p: Vector2i = winfo["low_p"]
				var wn: Node2D = raw_wfn
				wn.visible = pan_reveal or explored_tiles.has(w_p) or explored_tiles.has(l_p)
				wn.modulate = Color.WHITE if (pan_reveal or visible_tiles.has(w_p) or visible_tiles.has(l_p)) else dim_col

		if is_instance_valid(stairs_node):
			var st_vis: bool = pan_reveal or visible_tiles.has(stairs_pos)
			stairs_node.visible = pan_reveal or is_tile_known(stairs_pos)
			stairs_node.modulate = Color.WHITE if st_vis else dim_col
			var st_pl := stairs_node.get_node_or_null("StairsLight")
			if st_pl is PointLight2D:
				(st_pl as PointLight2D).enabled = st_vis

		for cl_item in clerestory_nodes:
			var raw_cln: Variant = cl_item.get("node")
			if is_instance_valid(raw_cln):
				var clp: Vector2i = cl_item["pos"]
				var cln: CanvasItem = raw_cln
				cln.visible = pan_reveal or is_tile_known(clp)
				cln.modulate = Color.WHITE if (pan_reveal or visible_tiles.has(clp)) else Color(0.55, 0.60, 0.72, 0.55)

		for tp_f in traps.keys():
			var raw_tn: Variant = traps[tp_f].get("node")
			if is_instance_valid(raw_tn):
				var tn: Node2D = raw_tn
				tn.visible = pan_reveal or is_tile_known(tp_f)
				tn.modulate = Color.WHITE if (pan_reveal or visible_tiles.has(tp_f)) else dim_col

		for sc_l in wall_sconces:
			var sc_p: Vector2i = sc_l["pos"]
			var sc_vis: bool = pan_reveal or visible_tiles.has(sc_p) or visible_tiles.has(sc_p + Vector2i(0, 1))
			var raw_scl: Variant = sc_l.get("light")
			if is_instance_valid(raw_scl):
				(raw_scl as PointLight2D).enabled = sc_vis
			var raw_scf: Variant = sc_l.get("flame")
			if is_instance_valid(raw_scf):
				(raw_scf as CanvasItem).visible = sc_vis
			var raw_sch: Variant = sc_l.get("halo")
			if is_instance_valid(raw_sch):
				(raw_sch as CanvasItem).visible = sc_vis
			var raw_scs_l: Variant = sc_l.get("sparks")
			if is_instance_valid(raw_scs_l):
				(raw_scs_l as CPUParticles2D).emitting = sc_vis

		for e in entities:
			var raw_en: Variant = e.get("node")
			if not is_instance_valid(raw_en):
				continue
			var en: Node2D = raw_en
			var ep: Vector2i = e["pos"]
			var is_3d_act: bool = (diorama_3d != null and diorama_3d.active)
			if e["kind"] == "PLAYER":
				en.visible = true
				if e.get("rig3d") != null and is_instance_valid(e["rig3d"]):
					var p_r3: CharacterRig3D = e["rig3d"]
					p_r3.set_rig_sleeping(false)
					if not is_3d_act:
						p_r3.render_target_update_mode = SubViewport.UPDATE_ALWAYS
				var raw_pl_p: Variant = e.get("light")
				if is_instance_valid(raw_pl_p):
					(raw_pl_p as PointLight2D).enabled = lantern_lit
			elif e["kind"] == "MONSTER":
				var m_vis: bool = pan_reveal or is_entity_in_fov(e)
				en.visible = m_vis
				# Pause 3D SubViewport updates & skeletal animation for monsters outside FOV (and keep 2D VPs off in 3D mode!)
				if e.get("rig3d") != null and is_instance_valid(e["rig3d"]):
					var r3: CharacterRig3D = e["rig3d"]
					r3.set_rig_sleeping(not m_vis)
					r3.render_target_update_mode = SubViewport.UPDATE_DISABLED if is_3d_act else (SubViewport.UPDATE_ONCE if m_vis else SubViewport.UPDATE_DISABLED)
				var raw_ml: Variant = e.get("light")
				if is_instance_valid(raw_ml):
					(raw_ml as PointLight2D).enabled = (m_vis and not is_3d_act)
			else:
				var p_vis_e: bool = pan_reveal or is_entity_in_fov(e)
				en.visible = pan_reveal or is_tile_known(ep)
				en.modulate = Color.WHITE if p_vis_e else dim_col
				# Disable out-of-FOV PointLight2D shadow casters, heat_haze backbuffer copies, halos & fire particles in Blueprint Memory rooms!
				var raw_pl_e: Variant = e.get("light")
				if is_instance_valid(raw_pl_e):
					(raw_pl_e as PointLight2D).enabled = (p_vis_e and not is_3d_act)
				var raw_hz_e: Variant = e.get("fire_haze")
				if is_instance_valid(raw_hz_e):
					(raw_hz_e as CanvasItem).visible = (p_vis_e and not is_3d_act)
				var raw_gh_e: Variant = e.get("glow_halo")
				if is_instance_valid(raw_gh_e):
					(raw_gh_e as CanvasItem).visible = p_vis_e
				var raw_ol_e: Variant = e.get("ori_lbl")
				if is_instance_valid(raw_ol_e):
					(raw_ol_e as CanvasItem).visible = p_vis_e
				var raw_plbl_e: Variant = e.get("pylon_lbl")
				if is_instance_valid(raw_plbl_e):
					(raw_plbl_e as CanvasItem).visible = p_vis_e
				var raw_em_e: Variant = e.get("fire_embers")
				if is_instance_valid(raw_em_e):
					(raw_em_e as CPUParticles2D).emitting = (p_vis_e and not is_3d_act)
				var raw_sm_e: Variant = e.get("fire_smoke")
				if is_instance_valid(raw_sm_e):
					(raw_sm_e as CPUParticles2D).emitting = (p_vis_e and not is_3d_act)
				if e.get("kind") == "ALLY" and e.get("rig3d") != null and is_instance_valid(e["rig3d"]):
					var ally_r3: CharacterRig3D = e["rig3d"]
					ally_r3.set_rig_sleeping(not p_vis_e)
					ally_r3.render_target_update_mode = SubViewport.UPDATE_DISABLED if is_3d_act else (SubViewport.UPDATE_ONCE if p_vis_e else SubViewport.UPDATE_DISABLED)
				if e.get("prop_rig3d") != null and is_instance_valid(e["prop_rig3d"]):
					if str(e.get("prop_kind", "")) in ["PRISM", "ARC_PYLON"]:
						var pr3_v: SubViewport = e["prop_rig3d"]
						pr3_v.set_process(p_vis_e and not is_3d_act)
						pr3_v.render_target_update_mode = SubViewport.UPDATE_DISABLED if is_3d_act else (SubViewport.UPDATE_ONCE if p_vis_e else SubViewport.UPDATE_DISABLED)

	if pan_reveal:
		_cull_intro_pan_renderers()
	if diorama_3d != null:
		diorama_3d.sync_fov_texture()
	_update_minimap()

func get_aim_mouse_world(include_hero_elev: bool = true) -> Vector2:
	if diorama_3d != null and diorama_3d.active and is_inside_tree() and get_viewport() != null:
		return diorama_3d.screen_to_sim_world(get_viewport().get_mouse_position(), include_hero_elev)
	return get_global_mouse_position()

func toggle_diorama_3d() -> void:
	diorama_3d_enabled = not diorama_3d_enabled
	if diorama_3d != null:
		diorama_3d.set_enabled(diorama_3d_enabled)
		if diorama_3d_enabled:
			diorama_3d.sync_fov_texture()
	if arch != null and arch.has_method("sync_chandeliers_for_visual_mode"):
		arch.sync_chandeliers_for_visual_mode(diorama_3d_enabled)
	if slice_director != null:
		slice_director.on_toggle_diorama_3d(diorama_3d_enabled)
		if not diorama_3d_enabled:
			_fov_2d_needs_resync = false
	elif not diorama_3d_enabled:
		# Switching to HD-2D Classic: hydrate any lightweight 3D-created BURNING tiles & perform 1 full 2D FOV visibility sync!
		if elemental != null:
			for bp_2d in surfaces.keys():
				if str(surfaces.get(bp_2d, "")) == "BURNING":
					var raw_bs: Variant = surface_nodes.get(bp_2d)
					if is_instance_valid(raw_bs) and (raw_bs as Node).get_child_count() == 0:
						elemental.set_surface(bp_2d, "BURNING")
		_fov_2d_synced_for_floor = false
		_fov_2d_needs_resync = false
		_recompute_fov_and_minimap(true)
	_log("Visual Mode: %s (Press F8 to switch anytime)" % ("TRUE 3D DIORAMA" if diorama_3d_enabled else "HD-2D CLASSIC"))

func _update_minimap() -> void:
	if minimap_rect == null or map_w <= 0 or map_h <= 0:
		return
	var need_new_mm: bool = (_minimap_img == null or _minimap_tex == null or _minimap_img.get_width() != map_w or _minimap_img.get_height() != map_h)
	if need_new_mm:
		_minimap_img = Image.create(map_w, map_h, false, Image.FORMAT_RGBA8)
	var img: Image = _minimap_img
	img.fill(Color(0.03, 0.04, 0.08, 0.92))
	for p in explored_tiles.keys():
		var gp: Vector2i = p
		if gp.x < 0 or gp.y < 0 or gp.x >= map_w or gp.y >= map_h:
			continue
		if walls.has(gp):
			img.set_pixel(gp.x, gp.y, Color("#334155") if visible_tiles.has(gp) else Color("#1e293b"))
		else:
			img.set_pixel(gp.x, gp.y, Color("#64748b") if visible_tiles.has(gp) else Color("#283548"))
	if explored_tiles.has(stairs_pos) and stairs_pos.x >= 0 and stairs_pos.y >= 0 and stairs_pos.x < map_w and stairs_pos.y < map_h:
		img.set_pixel(stairs_pos.x, stairs_pos.y, Color("#fbbf24"))
	for e in entities:
		if int(e.get("hp", 0)) <= 0:
			continue
		var ep: Vector2i = e["pos"]
		if ep.x < 0 or ep.y < 0 or ep.x >= map_w or ep.y >= map_h:
			continue
		if e["kind"] == "MONSTER" and visible_tiles.has(ep):
			img.set_pixel(ep.x, ep.y, Color("#ef4444"))
		elif e["kind"] == "PROP" and e.get("prop_kind") == "BRAZIER" and explored_tiles.has(ep):
			img.set_pixel(ep.x, ep.y, Color("#f97316"))
	var pp: Vector2i = player_ent["pos"]
	if pp.x >= 0 and pp.y >= 0 and pp.x < map_w and pp.y < map_h:
		img.set_pixel(pp.x, pp.y, Color("#38bdf8"))
	if need_new_mm:
		_minimap_tex = ImageTexture.create_from_image(img)
		minimap_rect.texture = _minimap_tex
	else:
		_minimap_tex.update(img)
		if minimap_rect.texture != _minimap_tex:
			minimap_rect.texture = _minimap_tex

func _try_player_move_or_attack(dir: Vector2i) -> void:
	braced = false
	last_move_dir = dir
	if player_ent.get("rig3d") != null and is_instance_valid(player_ent["rig3d"]):
		var prig: CharacterRig3D = player_ent["rig3d"]
		prig.set_braced(false)
		prig.face_direction(dir)
	elif dir.x != 0 and player_ent.get("sprite") != null:
		var pspr: Sprite2D = player_ent["sprite"]
		pspr.flip_h = (dir.x < 0)
	var target_pos: Vector2i = player_ent["pos"] + dir
	if walls.has(target_pos):
		return
	# Prevent diagonal squeezing between two diagonal wall corners
	if dir.x != 0 and dir.y != 0:
		var pp0: Vector2i = player_ent["pos"]
		if walls.has(pp0 + Vector2i(dir.x, 0)) and walls.has(pp0 + Vector2i(0, dir.y)):
			return
	if chasms.has(target_pos):
		_log("⚠ Abyssal Chasm! You won't step in — shove foes into it instead!")
		return
	if doors.has(target_pos) and not bool(doors[target_pos].get("open", false)):
		_toggle_door(target_pos, true)
		_end_player_turn()
		return
	var blocker := _get_entity_at(target_pos)
	if not blocker.is_empty():
		if blocker["kind"] == "MONSTER":
			var m_elev_diff: int = _get_elev(player_ent["pos"]) - _get_elev(blocker["pos"])
			var res: Dictionary = CombatSilQ.resolve_melee(
				player_ent,
				blocker,
				str(surfaces.get(player_ent["pos"], "")),
				str(surfaces.get(blocker["pos"], "")),
				false,
				rng,
				m_elev_diff,
				false,
				_has_passive("SHADOW_RIME")
			)
			if bool(res["hit"]):
				var dmg: int = int(res["damage"])
				var is_crit: bool = bool(res["crit"])
				var p_surf: String = str(surfaces.get(player_ent["pos"], ""))
				var t_surf: String = str(surfaces.get(blocker["pos"], ""))
				if _has_passive("SHADOW_RIME") and (p_surf in ["SMOKE", "STEAM"] or t_surf in ["SMOKE", "STEAM"] or str(blocker.get("alert", "")) == "UNWARY"):
					dmg *= 2
					is_crit = true
				_lunge_entity(player_ent, dir)
				_spawn_slash_arc(target_pos, Color("#fde047") if is_crit else Color("#f87171"))
				_spawn_hit_sparks(target_pos, Color("#fde047") if is_crit else Color("#ef4444"), 15 if is_crit else 8)
				sfx.play("crit" if is_crit else "slash")
				blocker["damaged_by_player_weapon"] = true
				_damage_entity(blocker, dmg, Color("#fde047") if is_crit else Color("#f87171"), str(res["label"]))
				shake_strength = 5.2 if is_crit else 2.4
				if is_crit:
					_do_hitstop(0.032, 0.25)
					_do_camera_zoom_punch(target_zoom + 0.035)
					_play_hero_voice("crit_kill", "Clean through! Did you see that?")
				CombatSilQ.alert_monsters_by_noise(target_pos, 6, entities)
			else:
				_spawn_popup(target_pos, str(res["label"]), Color("#94a3b8"))
			blocker["alert"] = "HOSTILE"
			_update_alert_badge(blocker)
			_end_player_turn()
			return
		elif blocker["kind"] == "ALLY":
			# Sil-Q Tactical SWAP_ALLY: bump your friendly summon to trade places!
			var old_p: Vector2i = player_ent["pos"]
			player_ent["pos"] = target_pos
			blocker["pos"] = old_p
			_tween_entity_pos(player_ent)
			_tween_entity_pos(blocker)
			cam.position = _grid_to_world(target_pos)
			_spawn_popup(target_pos, "⇄ SWAP", Color("#38bdf8"))
			_end_player_turn()
			return
		elif blocker["kind"] == "PROP":
			var pk: String = str(blocker.get("prop_kind", ""))
			if pk == "FORGE_ANVIL":
				sfx.play_at("upgrade_anvil", _grid_to_world(target_pos), -7.5)
				_spawn_popup(target_pos, "⚒ IRON ANVIL (CONDUCTIVE)", Color("#fbbf24"))
				_log("⚒ Heavy Iron Anvil — Immovable conductor. Zap it with Lightning for a 3×3 discharge, or slam foes into it!")
				return
			elif pk == "SHRINE":
				_use_leyline_shrine(blocker)
				return
			elif pk == "CROWN":
				_seize_crown(blocker)
				return
			_try_shove(dir)
			return

	var prev_pos: Vector2i = player_ent["pos"]
	var prev_e: int = _get_elev(prev_pos)
	var next_e: int = _get_elev(target_pos)
	if str(surfaces.get(prev_pos, "")) == "WET":
		wet_boot_steps = 3
	player_ent["pos"] = target_pos
	_tween_entity_pos(player_ent, prev_e, next_e)
	if living != null and living.is_active_foundry():
		living.on_entity_step_tile(player_ent, prev_pos, target_pos)
	if str(surfaces.get(target_pos, "")) == "WET":
		wet_boot_steps = 3
	elif wet_boot_steps > 0 and str(surfaces.get(target_pos, "")) == "":
		_spawn_bootprint(target_pos, dir, float(wet_boot_steps) / 3.0)
		wet_boot_steps -= 1
	cam.position = _entity_world_center(target_pos, 1)
	sfx.play("step", -12.0)
	_check_trap_trigger(target_pos)
	if target_pos == stairs_pos:
		_log("⬇ Standing on Descending Stairs! Press ENTER to descend to Depth %d." % (depth + 1))
	_end_player_turn()

func _do_brace_wait() -> void:
	braced = true
	if player_ent.get("rig3d") != null and is_instance_valid(player_ent["rig3d"]):
		var prig: CharacterRig3D = player_ent["rig3d"]
		prig.set_braced(true)
	var found_traps: int = _search_for_traps(3)
	if found_traps > 0:
		sfx.play("prism")
		_spawn_popup(player_ent["pos"], "🛡 BRACED · ⚠ %d TRAP!" % found_traps, Color("#fde047"))
		_log("Guard / Brace (+2 EVA) & Active Search revealed %d hidden trap(s)! Right-click to Disarm." % found_traps)
	else:
		_spawn_popup(player_ent["pos"], "🛡 BRACED & SEARCH (+2 EVA)", Color("#38bdf8"))
		_log("Waited 1 turn — Guard / Brace Stance (+2 Evasion) & Active Trap Search complete.")
	_end_player_turn()

func _has_passive(pid: String) -> bool:
	return str(hero_passive.get("id", "")) == pid

func _has_relic(rid: String) -> bool:
	return active_relic_ids.has(rid)

func _search_for_traps(radius: int) -> int: return arch.search_for_traps(radius)
func _spawn_trap_visual(tr: Dictionary) -> void: arch.spawn_trap_visual(tr)

func _is_immovable(ent: Dictionary) -> bool:
	if ent.is_empty():
		return false
	if ent.get("kind") == "PROP":
		return str(ent.get("prop_kind", "")) in ["FORGE_ANVIL", "SHRINE", "STATUE", "CROWN", "ARC_PYLON", "CRUMBLING_PILLAR"]
	return false

func _get_closed_doors_dict() -> Dictionary:
	var cd: Dictionary = {}
	for dp in doors.keys():
		if not bool(doors[dp].get("open", false)):
			cd[dp] = true
	return cd

func _check_trap_trigger(p: Vector2i, victim: Dictionary = {}) -> void: arch.check_trap_trigger(p, victim)
func _fire_wall_jet(tr: Dictionary, _trigger_ent: Dictionary) -> void: arch.fire_wall_jet(tr, _trigger_ent)
func _collapse_pillar(pillar: Dictionary, collapse_dir: Vector2i = Vector2i(0, 1)) -> void: arch.collapse_pillar(pillar, collapse_dir)
func _collapse_weak_ledge(p: Vector2i) -> void: arch.collapse_weak_ledge(p)
func _rebuild_local_cliffs(center: Vector2i, old_el: int, new_el: int) -> void: arch.rebuild_local_cliffs(center, old_el, new_el)
func get_display_depth() -> int:
	if active_campaign_map_slug != "":
		return 1
	return depth

func is_foundry_chapter() -> bool:
	if int(current_biome.get("chapter", 0)) >= 5:
		return true
	return (int(floor(float(maxi(1, depth) - 1) / 3.0)) + 1) >= 5

func is_foundry_metal_plate_at(p: Vector2i) -> bool:
	if not is_foundry_chapter():
		return false
	if carpet_nodes.has(p):
		return true
	if diorama_3d != null and diorama_3d.has_method("has_door_runner_at") and diorama_3d.has_door_runner_at(p):
		return true
	return false

func is_foundry_floor_grate_at(p: Vector2i) -> bool:
	if floor_grate_tiles.has(p):
		return true
	if diorama_3d != null and diorama_3d.has_method("has_floor_grate_at") and diorama_3d.has_floor_grate_at(p):
		return true
	return false

func resolve_audio_acoustic_zone(tile: Vector2i) -> String:
	for rm_v in room_meta:
		if not (rm_v is Dictionary):
			continue
		var rm: Dictionary = rm_v as Dictionary
		var raw_r: Variant = rm.get("rect")
		if not (raw_r is Rect2i) or not (raw_r as Rect2i).has_point(tile):
			continue
		var z_exp: String = str(rm.get("acoustic_zone", rm.get("zone", ""))).strip_edges().to_upper()
		if z_exp == "OPEN_CALDERA" or z_exp == "TIGHT_GROTTO" or z_exp == "WET_CISTERN" or z_exp == "CATHEDRAL_NAVE" or z_exp == "STONE_CHAMBER":
			return z_exp
		var rname: String = str(rm.get("name", rm.get("title", "")))
		var rtag: String = str(rm.get("tag", rm.get("tags", "")))
		if rname.findn("caldera") >= 0 or rname.findn("overlook") >= 0 or rname.findn("parapet") >= 0 or rtag.findn("caldera") >= 0 or rtag.findn("overlook") >= 0:
			return "OPEN_CALDERA"
		if rname.findn("grotto") >= 0 or rname.findn("alcove") >= 0 or rname.findn("cave") >= 0 or rname.findn("tunnel") >= 0 or rtag.findn("grotto") >= 0:
			return "TIGHT_GROTTO"
		if rname.findn("aqueduct") >= 0 or rname.findn("cistern") >= 0 or rname.findn("quench") >= 0 or rname.findn("sump") >= 0 or rname.findn("basin") >= 0 or rtag.findn("aqueduct") >= 0 or rtag.findn("cistern") >= 0:
			return "WET_CISTERN"
		if rname.findn("nave") >= 0 or rname.findn("cathedral") >= 0 or rname.findn("crucible") >= 0 or rname.findn("arena") >= 0 or rname.findn("pouring") >= 0 or rname.findn("foundry") >= 0 or rtag.findn("nave") >= 0:
			return "CATHEDRAL_NAVE"
		if rname.findn("lockhouse") >= 0 or rname.findn("vault") >= 0 or rname.findn("chamber") >= 0 or rname.findn("shrine") >= 0 or rtag.findn("lockhouse") >= 0:
			return "STONE_CHAMBER"
		break
	var is_foundry_ctx: bool = is_foundry_chapter() \
		or int(current_biome.get("chapter", 1)) >= 5 \
		or current_diorama_title.findn("foundry") >= 0 \
		or current_diorama_title.findn("crucible works") >= 0 \
		or (living != null and living.is_active_foundry())
	if not is_foundry_ctx:
		return ""
	var chasm_n: int = 0
	var wall_n: int = 0
	var wet_n: int = 0
	for dy in range(-3, 4):
		var ady: int = absi(dy)
		for dx in range(-3, 4):
			var adx: int = absi(dx)
			if adx == 0 and ady == 0:
				continue
			var tp := Vector2i(tile.x + dx, tile.y + dy)
			if chasms.has(tp):
				chasm_n += 1
				if chasm_n >= 5:
					return "OPEN_CALDERA"
			elif adx <= 2 and ady <= 2:
				if walls.has(tp):
					wall_n += 1
				elif str(surfaces.get(tp, "")) == "WET":
					wet_n += 1
	if wet_n >= 4:
		return "WET_CISTERN"
	if wall_n >= 10:
		return "TIGHT_GROTTO"
	if wall_n <= 4:
		return "CATHEDRAL_NAVE"
	return "STONE_CHAMBER"

func is_flammable_carpet_at(p: Vector2i) -> bool:
	if is_foundry_chapter():
		return false
	if burned_carpets.has(p):
		return false
	if carpet_nodes.has(p):
		return true
	if diorama_3d != null and diorama_3d.has_method("has_door_runner_at") and diorama_3d.has_door_runner_at(p):
		return true
	return false

func is_tile_conductive_surface(p: Vector2i) -> bool:
	if str(surfaces.get(p, "")) == "WET" or wet_film.has(p) or is_foundry_metal_plate_at(p):
		return true
	return wow != null and wow.is_active_foundry() and wow.get_conductive_warplate_tiles().has(p)

func is_tile_electrified_water(p: Vector2i) -> bool:
	return float(electrified_water_timers.get(p, 0.0)) > 0.0 and is_tile_conductive_surface(p)

func get_conductive_network(origin: Vector2i, allow_uphill_waterfall: bool = false) -> Array[Vector2i]:
	if not is_foundry_chapter():
		var raw_net: Array[Vector2i] = FluidPhys.get_connected_conductive_network(
			origin, surfaces, elevation, ramps, active_waterfall_edges, doors, entities, wall_hazards, wet_film
		)
		if not allow_uphill_waterfall and elemental != null and elemental.has_method("_filter_conductive_network_no_uphill_waterfall"):
			return elemental._filter_conductive_network_no_uphill_waterfall(origin, raw_net)
		return raw_net
	# Foundry Ch. V-VI Unified Conduction Network:
	# Bridges WET pools, Thin Wet Film, Active Waterfalls, Stone Ramps, Iron Doors, Water Grates,
	# Conductive Props/Armored Foes, AND Fireproof Cast-Iron Deck Plates seamlessly!
	var metal_set: Dictionary = {}
	for dp in doors.keys():
		if str(doors[dp].get("material", "WOOD")) == "IRON":
			metal_set[dp] = true
	for whp in wall_hazards.keys():
		if str(wall_hazards[whp].get("kind", "")) == "WATER_GRATE":
			metal_set[whp] = true
	for e in entities:
		if int(e.get("hp", 0)) <= 0:
			continue
		var pk: String = str(e.get("prop_kind", ""))
		var is_metal: bool = bool(e.get("metal_conductor", false)) or pk in ["FORGE_ANVIL", "ARC_PYLON"]
		if is_metal:
			var ep: Vector2i = e["pos"]
			var sz_t: int = int(e.get("size_tiles", 1))
			for dy in range(sz_t):
				for dx in range(sz_t):
					metal_set[Vector2i(ep.x + dx, ep.y + dy)] = true
	if wow != null and wow.is_active_foundry():
		for wpt in wow.get_conductive_warplate_tiles():
			metal_set[wpt] = true
	var is_cond := func(p: Vector2i) -> bool:
		if metal_set.has(p):
			return true
		if is_foundry_metal_plate_at(p):
			if doors.has(p) and not bool(doors[p].get("open", false)):
				return false
			return true
		if str(surfaces.get(p, "")) == "WET" or wet_film.has(p):
			if doors.has(p) and not bool(doors[p].get("open", false)):
				return false
			return true
		return false
	if not is_cond.call(origin):
		return []
	var out: Array[Vector2i] = []
	var visited: Dictionary = {origin: true}
	var queue: Array[Vector2i] = [origin]
	var head: int = 0
	var dirs4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		out.append(cur)
		var cur_e: int = _get_elev(cur)
		for d in dirs4:
			var np: Vector2i = cur + d
			if visited.has(np) or not is_cond.call(np):
				continue
			var ne: int = _get_elev(np)
			var connected: bool = (ne == cur_e)
			if not connected:
				var aligned_ramp: bool = false
				if ramps.has(cur) and (ramps[cur] == d or ramps[cur] == -d):
					aligned_ramp = true
				elif ramps.has(np) and (ramps[np] == d or ramps[np] == -d):
					aligned_ramp = true
				if aligned_ramp:
					connected = true
				else:
					var k_down: String = "%d,%d_%d,%d_WET" % [cur.x, cur.y, np.x, np.y]
					if active_waterfall_edges.has(k_down) and (allow_uphill_waterfall or ne < cur_e):
						connected = true
					elif allow_uphill_waterfall:
						var k_up: String = "%d,%d_%d,%d_WET" % [np.x, np.y, cur.x, cur.y]
						if active_waterfall_edges.has(k_up):
							connected = true
			if connected:
				visited[np] = true
				queue.append(np)
	return out

func is_tile_hot_casting_bed(p: Vector2i) -> bool:
	return hot_casting_beds.has(p) and not quenched_casting_beds.has(p)

func is_permanent_casting_bed(p: Vector2i) -> bool:
	for sl_cb in scenic_landmarks:
		var slk_cb: String = str((sl_cb as Dictionary).get("kind", ""))
		if (slk_cb == "CASTING_BED" or slk_cb == "COLOSSUS_MOLD") and (sl_cb as Dictionary).get("pos", Vector2i(-1, -1)) == p:
			return true
	return false

func _activate_foundry_emergency_surge() -> void:
	var chap_es: int = int(floor(float(maxi(1, depth) - 1) / 3.0)) + 1
	if chap_es >= 5 and diorama_3d != null and diorama_3d.has_method("set_foundry_emergency_surge"):
		diorama_3d.set_foundry_emergency_surge(true)

func request_brief_camera_peek_tile(target_tile: Vector2i, hold_sec: float = 0.65, min_dist_tiles: float = 7.0) -> bool:
	if target_tile.x < 0 or target_tile.y < 0 or player_ent.is_empty():
		return false
	if clip_mode or intro_pan_active:
		return false
	if is_map_maker_mode and map_maker != null and bool(map_maker.is_editing):
		return false
	if diorama_3d == null or not is_instance_valid(diorama_3d) or not diorama_3d.has_method("request_brief_camera_peek"):
		return false
	var pp_pk: Vector2i = player_ent.get("pos", Vector2i(-999, -999))
	if Vector2(target_tile - pp_pk).length() <= min_dist_tiles:
		return false
	diorama_3d.request_brief_camera_peek(_grid_to_world(target_tile), hold_sec)
	return true

func check_thermal_shock_cataclysm(origin_tile: Vector2i = Vector2i(-1, -1)) -> bool:
	if thermal_shock_triggered:
		return false
	if not aqueduct_flowing:
		for wh_k in wall_hazards.keys():
			var wh_d: Dictionary = wall_hazards[wh_k]
			if str(wh_d.get("kind", "")) == "WATER_GRATE" and (bool(wh_d.get("continuous_flow", false)) or bool(wh_d.get("ruptured", false))):
				aqueduct_flowing = true
				break
	if not furnace_overstoked:
		for ob_d in obstacles:
			if str(ob_d.get("kind", "")) == "BELLOWS_DAMPER" and (bool(ob_d.get("overstoke_triggered", false)) or float(ob_d.get("overstoke_timer", 0.0)) > 0.0):
				furnace_overstoked = true
				break
	if not (aqueduct_flowing and furnace_overstoked):
		return false
	thermal_shock_triggered = true

	# Choose central crucible epicenter (prefer central COLOSSUS_MOLD / CASTING_BED near map center, else origin_tile)
	var center_ref := Vector2(float(map_w) * 0.5, float(map_h) * 0.5)
	var epicenter: Vector2i = origin_tile
	var best_ep_d: float = 999999.0
	for sl_e in scenic_landmarks:
		var slk_e: String = str((sl_e as Dictionary).get("kind", ""))
		if slk_e == "COLOSSUS_MOLD" or slk_e == "CASTING_BED":
			var ep_cand: Vector2i = (sl_e as Dictionary).get("pos", Vector2i(-1, -1))
			if ep_cand.x > 0 and ep_cand.y > 0 and not walls.has(ep_cand) and not chasms.has(ep_cand):
				var d_ep: float = Vector2(float(ep_cand.x), float(ep_cand.y)).distance_to(center_ref) - (6.0 if slk_e == "COLOSSUS_MOLD" else 0.0)
				if d_ep < best_ep_d:
					best_ep_d = d_ep
					epicenter = ep_cand
	if epicenter.x <= 0 or epicenter.y <= 0 or walls.has(epicenter) or chasms.has(epicenter):
		epicenter = player_ent.get("pos", Vector2i(int(map_w / 2), int(map_h / 2)))

	# 1) Erupt massive 5x5 superheated STEAM cloud across the central nave (preserving flowing WET channels!)
	var steam_cnt_ts: int = 0
	for dy_t in range(-2, 3):
		for dx_t in range(-2, 3):
			var tp_t := epicenter + Vector2i(dx_t, dy_t)
			if tp_t.x <= 0 or tp_t.y <= 0 or tp_t.x >= map_w - 1 or tp_t.y >= map_h - 1:
				continue
			if walls.has(tp_t) or chasms.has(tp_t):
				continue
			if doors.has(tp_t) and not bool(doors[tp_t].get("open", false)):
				continue
			if str(surfaces.get(tp_t, "")) == "WET":
				continue
			_set_surface(tp_t, "STEAM")
			steam_timers[tp_t] = 7
			_refresh_surface_neighbors(tp_t)
			steam_cnt_ts += 1

	# 2) Crack armor (10.5s) & stagger (1.4s) every monster within 12 tiles (skill setup, NOT a 1-shot nuke!)
	var cracked_cnt: int = 0
	for e_ts in entities:
		if str(e_ts.get("kind", "")) != "MONSTER" or int(e_ts.get("hp", 0)) <= 0:
			continue
		var mp_ts: Vector2i = e_ts.get("pos", Vector2i(-99, -99))
		if Vector2(mp_ts - epicenter).length() <= 12.0:
			e_ts["armor_crack_timer"] = maxf(float(e_ts.get("armor_crack_timer", 0.0)), 10.5)
			e_ts["knockdown_timer"] = maxf(float(e_ts.get("knockdown_timer", 0.0)), 1.4)
			e_ts["windup_timer"] = 0.0
			e_ts["windup_kind"] = ""
			e_ts["combat_phase"] = "RECOVERY"
			e_ts["recovery_timer"] = maxf(float(e_ts.get("recovery_timer", 0.0)), 1.4)
			if bool(e_ts.get("is_overseer", false)) or str(e_ts.get("id", "")) == "overseer_vip":
				play_entity_foundry_action(e_ts, "Boss_Armor_Shatter_Roar", 0.08)
			_spawn_popup(mp_ts, "⚡ ARMOR CRACKED!", Color("#67e8f9"))
			cracked_cnt += 1

	# 3) Violently shatter every Slag-Welded Bulkhead on the floor!
	var melted_gate_ts := Vector2i(-1, -1)
	var melted_gate_d: float = 999999.0
	for ob_g in obstacles:
		if str(ob_g.get("kind", "")) == "SLAG_SEALED_GATE" and not bool(ob_g.get("is_open", false)):
			var gp_ts: Vector2i = ob_g.get("pos", Vector2i(-1, -1))
			var gd_ts: float = Vector2(gp_ts - epicenter).length()
			if gd_ts < melted_gate_d:
				melted_gate_d = gd_ts
				melted_gate_ts = gp_ts
	var melted_ts_cnt: int = 0
	if obstacles_sys != null and obstacles_sys.has_method("melt_all_slag_gates"):
		melted_ts_cnt = obstacles_sys.melt_all_slag_gates(true)
	if melted_ts_cnt == 0 and living != null and living.is_active_foundry():
		living.on_thermal_shock(epicenter)

	# 4) Trigger colossal 3D Thermal Shock pressure-steam dome + brief camera peek if off-screen + award challenge!
	var ep_w: Vector2 = _grid_to_world(epicenter)
	if diorama_3d != null and diorama_3d.has_method("trigger_thermal_shock_fx_3d"):
		diorama_3d.trigger_thermal_shock_fx_3d(ep_w)
	_kick_ladle_pendulum_3d(ep_w, 1.0)
	if not request_brief_camera_peek_tile(epicenter, 0.65, 7.0) and melted_ts_cnt > 0 and melted_gate_ts != Vector2i(-1, -1):
		request_brief_camera_peek_tile(melted_gate_ts, 0.65, 7.0)
	complete_accident_challenge("thermal_shock")
	record_chain_event("THERMAL_SHOCK", {"pos": epicenter, "melted_gates": melted_ts_cnt, "cracked_foes": cracked_cnt})
	if combo != null:
		combo.register_link("THERMAL SHOCK CATACLYSM!")
	shake_strength = maxf(shake_strength, 9.5)
	if sfx != null:
		sfx.play_at("thermal_cataclysm", ep_w, -3.5, 1.0, true)
		sfx.trigger_hitstop_vacuum(0.06)
		sfx.trigger_time_warp(0.42, 920.0)
	trigger_impact_flash(1.0, 0.08)
	trigger_visual_warp(0.42)
	_spawn_shockwave(epicenter, 280.0, Color(0.55, 0.92, 1.0, 0.65), 0.025)
	_spawn_hit_sparks(epicenter, Color("#67e8f9"), 28)
	_spawn_popup(epicenter, "⚡ THERMAL SHOCK CATACLYSM!", Color("#67e8f9"))
	_log("⚡ THERMAL SHOCK CATACLYSM! Over-Stoked Furnace collided with the Endless Aqueduct — 5×5 steam erupts, %d foes staggered with cracked armor & Slag Vault Bulkheads shattered!" % cracked_cnt)
	_recompute_fov_and_minimap()
	_refresh_hud()
	return true

func quench_casting_bed(p: Vector2i, silent_init: bool = false) -> bool:
	if not is_tile_hot_casting_bed(p):
		return false
	var is_silent: bool = silent_init or _silent_floor_init
	quenched_casting_beds[p] = true
	hot_casting_beds.erase(p)
	ladle_molten_timers.erase(p)
	if diorama_3d != null and diorama_3d.has_method("mark_gi_dirty"):
		diorama_3d.call("mark_gi_dirty", false)
	var steam_spawned: int = 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var tp := p + Vector2i(dx, dy)
			if tp.x <= 0 or tp.y <= 0 or tp.x >= map_w - 1 or tp.y >= map_h - 1:
				continue
			if walls.has(tp) or chasms.has(tp):
				continue
			if doors.has(tp) and not bool(doors[tp].get("open", false)):
				continue
			var cur_s: String = str(surfaces.get(tp, ""))
			if cur_s == "WET":
				# Preserve incoming & upstream WET tiles so multi-floor waterfalls keep flowing downhill (e.g. (22,24) -> Shock Coil (22,25))!
				continue
			if cur_s in ["OIL", "ACID", "BURNING"]:
				continue
			_set_surface(tp, "STEAM", is_silent)
			steam_timers[tp] = 5
			_refresh_surface_neighbors(tp)
			steam_spawned += 1
	if steam_spawned == 0 and not walls.has(p) and not chasms.has(p):
		_set_surface(p, "STEAM", is_silent)
		steam_timers[p] = 5
		_refresh_surface_neighbors(p)
		steam_spawned = 1
	if not is_silent:
		if sfx != null:
			var p_ref_q: Vector2i = player_ent.get("pos", p) if not player_ent.is_empty() else p
			sfx.play_cue("casting_bed_quench_blast", _grid_to_world(p), {"spatial": true, "elev_delta": _get_elev(p) - _get_elev(p_ref_q)})
		_spawn_hit_sparks(p, Color("#e2e8f0"), 14)
		if combo != null:
			combo.register_link("QUENCH STEAM")
		complete_accident_challenge("thermal_shock")
		record_chain_event("CASTING_BED_QUENCH", {"pos": p, "steam_tiles": steam_spawned})
		_spawn_popup(p, "QUENCH STEAM!", Color("#e2e8f0"))
		_log("☁ Water quenched the molten Casting Bed in a billowing 3×3 cloud of scalding steam!")
	for e in entities.duplicate():
		if str(e.get("kind", "")) != "MONSTER" or int(e.get("hp", 0)) <= 0:
			continue
		var ep: Vector2i = e["pos"]
		if maxi(absi(ep.x - p.x), absi(ep.y - p.y)) <= 1:
			var engaged_q: bool = is_monster_player_engaged(e) or player_altered_tiles.has(p) or player_altered_tiles.has(ep)
			if not engaged_q:
				begin_env_autonomous()
			_damage_entity(e, 6, Color("#e2e8f0"), "♨ QUENCH SCALD -6")
			if not engaged_q:
				end_env_autonomous()
	return true

func _rupture_wall_hazard(wp: Vector2i, via_valve: bool = false) -> void:
	mark_player_acted(wp, 3)
	arch.rupture_wall_hazard(wp, via_valve)
func _disarm_trap(p: Vector2i) -> void: arch.disarm_trap(p)
func _snuff_brazier(ent: Dictionary) -> void: arch.snuff_brazier(ent)
func _relight_brazier(ent: Dictionary) -> void: arch.relight_brazier(ent)

func _quench_oil_cask_fuse(cask: Dictionary) -> void: elemental.quench_oil_cask_fuse(cask)
func _rupture_oil_cask_at(ent: Dictionary, cp: Vector2i, end_turn: bool = false) -> void: elemental.rupture_oil_cask_at(ent, cp, end_turn)
func _spill_oil_cask(ent: Dictionary) -> void: elemental.spill_oil_cask(ent)

func _dir_arrow_glyph(d: Vector2i) -> String: return ui.dir_arrow_glyph(d)
func _append_angled_kinetic_actions(actions: Array, ent_label: String, gp: Vector2i, step_dir: Vector2i, max_sp: int) -> void: ui.append_angled_kinetic_actions(actions, ent_label, gp, step_dir, max_sp)
func _find_walk_adjacent_tile(target_gp: Vector2i) -> Vector2i: return ui.find_walk_adjacent_tile(target_gp)
func _open_context_menu(gp: Vector2i, screen_pos: Vector2) -> void: ui.open_context_menu(gp, screen_pos)

func _try_push_one(dir: Vector2i, target_override: Vector2i = Vector2i(-999, -999)) -> void:
	braced = false
	last_move_dir = dir
	if player_ent.get("rig3d") != null and is_instance_valid(player_ent["rig3d"]):
		(player_ent["rig3d"] as CharacterRig3D).face_direction(dir)
	var adj: Vector2i = target_override if target_override.x != -999 else (player_ent["pos"] + dir)
	var target := _get_entity_at(adj)
	if target.is_empty() or _entity_chebyshev_dist(target, player_ent["pos"]) > 1:
		_log("Nothing adjacent to push in that direction.")
		return
	if _is_immovable(target):
		_spawn_popup(adj, "⛔ IMMOVABLE!", Color("#94a3b8"))
		_log("⛔ %s is anchored solidly and cannot be pushed!" % target["name"])
		return
	_lunge_entity(player_ent, dir)
	sfx.play("step", -4.0)
	_spawn_popup(adj, "👉 PUSH (1)", Color("#cbd5e1"))
	_log("👉 Gently pushed %s 1 tile." % target["name"])
	_slide_entity(target, dir, 1)
	CombatSilQ.alert_monsters_by_noise(adj, 2, entities)
	_end_player_turn()

func _try_pull_one(dir: Vector2i, target_override: Vector2i = Vector2i(-999, -999)) -> void:
	braced = false
	var pp: Vector2i = player_ent["pos"]
	var adj: Vector2i = target_override if target_override.x != -999 else (pp + dir)
	var back_pos: Vector2i = pp - dir
	var target := _get_entity_at(adj)
	if target.is_empty() or _entity_chebyshev_dist(target, pp) > 1:
		_log("Nothing adjacent to pull in that direction.")
		return
	if _is_immovable(target):
		_spawn_popup(adj, "⛔ IMMOVABLE!", Color("#94a3b8"))
		_log("⛔ %s is anchored solidly and cannot be pulled!" % target["name"])
		return
	if int(target.get("size_tiles", 1)) > 1:
		_spawn_popup(adj, "⛔ TOO HEAVY!", Color("#94a3b8"))
		return
	if back_pos.x < 0 or back_pos.y < 0 or back_pos.x >= map_w or back_pos.y >= map_h:
		return
	if dir.x != 0 and dir.y != 0 and walls.has(pp + Vector2i(-dir.x, 0)) and walls.has(pp + Vector2i(0, -dir.y)):
		_spawn_popup(pp, "⛔ CORNER BLOCKED!", Color("#f87171"))
		return
	if walls.has(back_pos) or chasms.has(back_pos) or (doors.has(back_pos) and not bool(doors[back_pos].get("open", false))) or not _get_entity_at(back_pos).is_empty():
		_spawn_popup(pp, "⛔ NO ROOM BEHIND!", Color("#f87171"))
		_log("⛔ No open tile behind you to step back and pull %s!" % target["name"])
		return
	if player_ent.get("rig3d") != null and is_instance_valid(player_ent["rig3d"]):
		(player_ent["rig3d"] as CharacterRig3D).face_direction(dir)
	var p_old_e: int = _get_elev(pp)
	var p_new_e: int = _get_elev(back_pos)
	var t_old_e: int = _get_elev(adj)
	player_ent["pos"] = back_pos
	target["pos"] = pp
	_sync_cask_buoyancy(target)
	_tween_entity_pos(player_ent, p_old_e, p_new_e)
	_tween_entity_pos(target, t_old_e, p_old_e)
	cam.position = _entity_world_center(back_pos, 1)
	sfx.play("step", -4.0)
	_spawn_popup(pp, "👈 PULL (1)", Color("#7dd3fc"))
	_log("👈 Pulled %s 1 tile into position." % target["name"])
	_check_trap_trigger(back_pos, player_ent)
	_check_trap_trigger(pp, target)
	CombatSilQ.alert_monsters_by_noise(pp, 2, entities)
	_end_player_turn()

func _try_shove(dir: Vector2i, target_override: Vector2i = Vector2i(-999, -999)) -> void:
	braced = false
	last_move_dir = dir
	if player_ent.get("rig3d") != null and is_instance_valid(player_ent["rig3d"]):
		(player_ent["rig3d"] as CharacterRig3D).face_direction(dir)
	var adj: Vector2i = target_override if target_override.x != -999 else (player_ent["pos"] + dir)
	var target := _get_entity_at(adj)
	if target.is_empty() or _entity_chebyshev_dist(target, player_ent["pos"]) > 1:
		_log("Nothing adjacent to shove in that direction.")
		return
	if _is_immovable(target):
		_spawn_popup(adj, "⛔ IMMOVABLE!", Color("#94a3b8"))
		_log("⛔ %s is anchored solidly and won't budge!" % target["name"])
		return
	if _is_frontal_shield_blocked(target, dir):
		_lunge_entity(player_ent, dir)
		sfx.play_at("shield_block", _grid_to_world(adj), -5.0)
		_spawn_hit_sparks(adj, Color("#fbbf24"), 10)
		_spawn_popup(adj, "🛡 SHIELD BLOCKED!", Color("#fbbf24"))
		_log("🛡 %s's Iron Shield blocked your frontal shove! Flank sideways, melt with Acid, freeze Brittle, or shock it!" % target["name"])
		_end_player_turn()
		return
	var max_steps: int = maxi(3, 2 + int(player_ent.get("str_bonus", 3))) + (2 if _has_relic("RELIC_TITAN_KNUCKLES") else 0)
	_lunge_entity(player_ent, dir)
	shake_strength = maxf(shake_strength, 4.5)
	sfx.play("slash", -4.0)
	_spawn_popup(adj, "💥 MAX SHOVE (%d)!" % max_steps, Color("#fb923c"))
	_log("💥 Shoved %s as hard as you can (%d tiles)!" % [target["name"], max_steps])
	_slide_entity(target, dir, max_steps)
	CombatSilQ.alert_monsters_by_noise(adj, 7, entities)
	_end_player_turn()

func _apply_slam_consequences(ent: Dictionary, cur_dir: Vector2i, slid_ice: bool, is_boulder: bool, remaining: int, label_prefix: String, breached_wall: bool = false) -> void:
	# Shared physical impact handler for Wall Slams & Uphill Stone Cliff Slams!
	if is_boulder and not breached_wall and remaining >= 2:
		var reb_dir: Vector2i = -cur_dir
		var reb_pos: Vector2i = ent["pos"] + reb_dir
		var reb_hit := _get_entity_at(reb_pos)
		if not reb_hit.is_empty() and reb_hit["kind"] == "PLAYER":
			shake_strength = maxf(shake_strength, 6.0)
			sfx.play("boom", -9.5)
			_play_boulder_slam_fx(player_ent, reb_dir, 1)
			_damage_player_hazard(4 if depth == 1 else 5, Color("#fb923c"), "🪨 BOULDER REBOUND -%d!", false, bool(realtime_mode))
			_log("🪨 Ouch! The Boulder bounced straight back and slammed into you!")
		elif not reb_hit.is_empty() and reb_hit["kind"] == "MONSTER":
			_play_boulder_slam_fx(reb_hit, reb_dir, 2)
			_damage_entity(reb_hit, 5, Color("#fb923c"), "🪨 REBOUND -5")
		elif reb_hit.is_empty() and not walls.has(reb_pos) and not chasms.has(reb_pos) and not (doors.has(reb_pos) and not bool(doors[reb_pos].get("open", false))) and _get_elev(reb_pos) <= _get_elev(ent["pos"]):
			var old_re: int = _get_elev(ent["pos"])
			ent["pos"] = reb_pos
			_tween_entity_pos(ent, old_re, _get_elev(reb_pos))
			_spawn_popup(reb_pos, "🪨 BOUNCED!", Color("#cbd5e1"))
	var slam_dmg: int = 4 + int(int(player_ent.get("str_bonus", 3)) / 2)
	if _has_passive("TECTONIC_BILLIARDS"):
		slam_dmg += 3
	if slid_ice and _has_relic("RELIC_RIME_CLEATS"):
		slam_dmg += 3
	_damage_entity(ent, slam_dmg, Color("#fb923c"), "%s -%d" % [label_prefix, slam_dmg])
	if is_boulder:
		_spawn_shockwave(ent["pos"], 145.0, Color(0.95, 0.82, 0.58, 0.48), 0.020)
	if is_boulder and _has_relic("RELIC_MOLTEN_BOULDER"):
		_apply_thermal_to_tile(ent["pos"], 2, true)
		_spawn_popup(ent["pos"], "🌋 MOLTEN SLAM!", Color("#fb923c"))
	if _has_relic("RELIC_LODESTONE"):
		for ld in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var l_ent := _get_entity_at(ent["pos"] + ld)
			if not l_ent.is_empty() and l_ent["kind"] == "MONSTER" and l_ent != ent:
				_damage_entity(l_ent, 3, Color("#60a5fa"), "🧲 SHOCKWAVE -3")
	if ent.get("kind") in ["PLAYER", "MONSTER"]:
		_play_boulder_slam_fx(ent, cur_dir, 1)
	shake_strength = maxf(shake_strength, 6.0)

func _is_frontal_shield_blocked(ent: Dictionary, push_dir: Vector2i) -> bool:
	if ent.is_empty() or int(ent.get("brittle_turns", 0)) > 0:
		return false
	if not ent.has("shield_dir"):
		return false
	var sdir: Vector2i = ent["shield_dir"]
	if sdir == Vector2i.ZERO:
		return false
	# Pushing directly against the facing shield wall is blocked (dot < 0 along same cardinal/diagonal axis)
	return (push_dir.x * sdir.x + push_dir.y * sdir.y) < 0 and (push_dir == -sdir or (sdir.x != 0 and signi(push_dir.x) == -signi(sdir.x) and push_dir.y == 0) or (sdir.y != 0 and signi(push_dir.y) == -signi(sdir.y) and push_dir.x == 0))

func _slide_entity(ent: Dictionary, dir: Vector2i, steps: int, depth_guard: int = 0, base_force: int = -1) -> void:
	if depth_guard > 6 or _is_immovable(ent) or int(ent.get("hp", 0)) <= 0:
		return
	if realtime_mode and realtime != null:
		if _is_frontal_shield_blocked(ent, dir):
			sfx.play_at("shield_block", ent.get("wpos", _grid_to_world(ent["pos"])), -5.0)
			_spawn_hit_sparks(ent["pos"], Color("#fbbf24"), 8)
			_spawn_popup(ent["pos"], "🛡 SHIELD BLOCKED!", Color("#fbbf24"))
			return
		var f_rt: int = (int(player_ent.get("str_bonus", 3)) if base_force < 0 else base_force) + (2 if _has_relic("RELIC_TITAN_KNUCKLES") else 0)
		var spd_rt: float = clampf(250.0 + float(steps) * 65.0, 260.0, 560.0)
		realtime.apply_impulse(ent, Vector2(dir).normalized() * spd_rt, f_rt)
		return
	if _is_frontal_shield_blocked(ent, dir):
		sfx.play_at("shield_block", ent.get("wpos", _grid_to_world(ent["pos"])), -5.0)
		_spawn_hit_sparks(ent["pos"], Color("#fbbf24"), 8)
		_spawn_popup(ent["pos"], "🛡 SHIELD BLOCKED!", Color("#fbbf24"))
		return
	var is_boulder: bool = (str(ent.get("prop_kind", "")) == "BOULDER")
	var init_force: int = (int(player_ent.get("str_bonus", 3)) if base_force < 0 else base_force) + (2 if _has_relic("RELIC_TITAN_KNUCKLES") else 0)
	var existing_k: Dictionary = ent.get("kinetic", {})
	var merged: Dictionary = KineticPhys.merge_impulse(existing_k, dir, steps, init_force, is_boulder)
	var mkind: String = str(merged.get("merge_kind", ""))
	if mkind == "REDIRECT":
		combo.register_link("VECTOR REDIRECT")
		_spawn_popup(ent["pos"], "↪ VECTOR REDIRECT!", Color("#38bdf8"))
	elif mkind == "SUPERCHARGE":
		combo.register_link("SUPERCHARGE")
		_spawn_popup(ent["pos"], "⚡ SUPERCHARGED!", Color("#fde047"))
	elif mkind == "REVERSE":
		combo.register_link("COUNTER-THRUST")
		_spawn_popup(ent["pos"], "↩ REVERSED!", Color("#f43f5e"))
	elif mkind == "BRAKE":
		_spawn_popup(ent["pos"], "🛑 BRAKED!", Color("#94a3b8"))
	merged.erase("merge_kind")
	if int(merged.get("momentum", 0)) <= 0:
		ent.erase("kinetic")
		return
	ent["kinetic"] = merged
	ent["kinetic_stepped_turn"] = turn_num
	_advance_entity_kinetic_turn(ent, depth_guard)

func _enqueue_step_move_beat(ent: Dictionary, target_pos: Vector2i, prev_elev: int, next_elev: int, step_dir: Vector2i, is_ice: bool, is_boulder: bool) -> void:
	var sz_t: int = int(ent.get("size_tiles", 1))
	var dest_w: Vector2 = _entity_world_center(target_pos, sz_t)
	var drop_diff: int = absi(next_elev - prev_elev)
	var step_dur: float = 0.135 if drop_diff >= 1 else (0.075 if is_ice else 0.10)
	var raw_node: Variant = ent.get("node")
	var node: Node2D = raw_node if is_instance_valid(raw_node) else null
	if director != null:
		director.enqueue(func():
			if node == null or not is_instance_valid(node):
				return
			if is_boulder and ent.get("prop_rig3d") != null and is_instance_valid(ent["prop_rig3d"]):
				ent["prop_rig3d"].trigger_roll(step_dir)
			var do_jump: bool = (drop_diff >= 1 and not ramps.has(target_pos))
			var tw := create_tween()
			tw.set_parallel(true)
			tw.tween_property(node, "position", dest_w, step_dur).set_trans(Tween.TRANS_QUAD if is_ice else Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			var depth_sc: float = 1.05 if next_elev >= 2 else (0.94 if next_elev <= 0 else 1.0)
			tw.tween_property(node, "scale", Vector2(depth_sc, depth_sc), step_dur).set_ease(Tween.EASE_OUT)
			if do_jump and ent.get("sprite") != null and is_instance_valid(ent["sprite"]):
				var spr_j: Sprite2D = ent["sprite"]
				var base_y: float = 15.0
				var arc_h: float = 20.0 + float(drop_diff) * 8.0
				var jtw := create_tween()
				jtw.tween_property(spr_j, "position:y", base_y - arc_h, step_dur * 0.45).set_ease(Tween.EASE_OUT)
				jtw.tween_property(spr_j, "position:y", base_y, step_dur * 0.55).set_ease(Tween.EASE_IN)
			if is_ice:
				sfx.play("ice", -10.0)
				_spawn_hit_sparks(target_pos, Color("#7dd3fc"), 5)
			elif is_boulder:
				sfx.play("roll", -7.5, director.next_chain_pitch() * 0.85)
				_spawn_footstep_dust(dest_w + Vector2(0.0, 12.0))
			else:
				_spawn_footstep_dust(dest_w + Vector2(0.0, 12.0))
			_sync_entity_elevation_light(ent)
		, step_dur * 0.92, dest_w)
	else:
		_tween_entity_pos(ent, prev_elev, next_elev)

func _advance_entity_kinetic_turn(ent: Dictionary, depth_guard: int = 0) -> void:
	if depth_guard > 6 or _is_immovable(ent) or int(ent.get("hp", 0)) <= 0 or not ent.has("kinetic"):
		ent.erase("kinetic")
		return
	var kin: Dictionary = ent["kinetic"]
	if int(kin.get("momentum", 0)) <= 0:
		ent.erase("kinetic")
		return
	var is_boulder: bool = (str(ent.get("prop_kind", "")) == "BOULDER")
	var sz_t: int = int(ent.get("size_tiles", 1))
	var transit_pos: Vector2i = ent["pos"]
	var turn_budget: int = KineticPhys.compute_turn_budget(kin, transit_pos, surfaces, ramps)
	var steps_this_turn: int = 0
	var safety_iter: int = 0

	while steps_this_turn < turn_budget and int(kin.get("momentum", 0)) > 0 and int(ent.get("hp", 0)) > 0 and safety_iter < 10:
		safety_iter += 1
		var cur_dir: Vector2i = kin["dir"]
		var prev_elev: int = _get_elev(transit_pos)
		var next_p: Vector2i = transit_pos + cur_dir
		var cur_force: int = KineticPhys.compute_effective_force(kin)
		var slid_ice: bool = bool(kin.get("slid_ice", false))
		var gravity_boost: int = int(kin.get("gravity_boost", 0))
		var remaining: int = int(kin.get("momentum", 0))

		# Footprint scan (supports both 1x1 entities and 2x2 Crucible Warden Boss!)
		var hit_wall_p := Vector2i(-1, -1)
		var hit_chasm_p := Vector2i(-1, -1)
		var hit_door_p := Vector2i(-1, -1)
		var hit_cliff_p := Vector2i(-1, -1)
		var hit_ent: Dictionary = {}
		for dy in range(sz_t):
			for dx in range(sz_t):
				var fp := Vector2i(next_p.x + dx, next_p.y + dy)
				var src_fp := Vector2i(transit_pos.x + dx, transit_pos.y + dy)
				if walls.has(fp):
					hit_wall_p = fp
					break
				if cur_dir.x != 0 and cur_dir.y != 0 and walls.has(src_fp + Vector2i(cur_dir.x, 0)) and walls.has(src_fp + Vector2i(0, cur_dir.y)):
					hit_wall_p = src_fp + Vector2i(cur_dir.x, 0)
					break
				if chasms.has(fp):
					hit_chasm_p = fp
				if doors.has(fp) and not bool(doors[fp].get("open", false)):
					hit_door_p = fp
				if _get_elev(fp) > _get_elev(src_fp):
					var up_ramp: bool = (ramps.has(src_fp) and ramps[src_fp] == -cur_dir) or (ramps.has(fp) and ramps[fp] == -cur_dir)
					if not up_ramp:
						hit_cliff_p = fp
				var he := _get_entity_at(fp)
				if not he.is_empty() and he != ent:
					hit_ent = he
			if hit_wall_p != Vector2i(-1, -1):
				break

		if hit_wall_p != Vector2i(-1, -1):
			var wkind: String = str(walls.get(hit_wall_p, "SOLID_STONE"))
			var is_interior_wall: bool = (hit_wall_p.x > 2 and hit_wall_p.x < map_w - 3 and hit_wall_p.y > 2 and hit_wall_p.y < map_h - 3)
			var breached_wall: bool = false
			if wkind == "CRACKED_WALL":
				if cur_force >= 3:
					combo.register_link("WALL BREACH")
					_breach_cracked_wall(hit_wall_p)
					breached_wall = true
				else:
					sfx.play("step", -4.0)
					_spawn_popup(hit_wall_p, "⛔ TOO WEAK (FORCE %d/3)" % cur_force, Color("#94a3b8"))
					_log("⛔ Not enough Force (%d/3) to breach Cracked Wall! Need STR 3+, Downhill Drop (+2), Ice (+1), or Gale Thrust." % cur_force)
			elif wall_hazards.has(hit_wall_p) and not bool(wall_hazards[hit_wall_p].get("ruptured", false)):
				_rupture_wall_hazard(hit_wall_p)
			elif wkind == "SOLID_STONE" and is_boulder and is_interior_wall and cur_force >= 6:
				walls[hit_wall_p] = "CRACKED_WALL"
				combo.register_link("STONE SHATTER")
				_breach_cracked_wall(hit_wall_p)
				breached_wall = true
				_spawn_popup(hit_wall_p, "💥 STONE SHATTERED! (FORCE %d)" % cur_force, Color("#fde047"))
				_log("💥 Massive impact (Force %d) shattered solid interior stone!" % cur_force)
			elif destruct != null:
				var w_dmg_sl: int = (14 if is_boulder else 6) + cur_force * 2
				breached_wall = destruct.damage_wall_at(hit_wall_p, w_dmg_sl, "HEAVY_KINETIC" if (is_boulder or cur_force >= 5) else "KINETIC", cur_dir)
			combo.register_link("WALL SLAM")
			var allow_reb_rem: int = remaining if transit_pos == ent["pos"] else 0
			ent.erase("kinetic")
			var wow_wall_handled: bool = false
			if wow != null:
				wow_wall_handled = wow.on_wall_slam(ent, hit_wall_p, cur_dir, _autonomous_env_depth == 0)
			if str(ent.get("prop_kind", "")) == "OIL_CASK":
				if not bool(ent.get("ruptured", false)) and int(ent.get("hp", 0)) > 0:
					combo.register_link("CASK SHATTER")
					_rupture_oil_cask_at(ent, ent["pos"], false)
			elif int(ent.get("hp", 0)) > 0 and not (wow_wall_handled and bool(ent.get("keg_detonated", false))):
				_apply_slam_consequences(ent, cur_dir, slid_ice, is_boulder, allow_reb_rem, "SLAM", breached_wall)
			break

		if hit_chasm_p != Vector2i(-1, -1):
			var raw_prev_ls: Variant = ent.get("_last_solid_tile", ent.get("last_solid_tile", Vector2i(-1, -1)))
			var prev_solid_k: Vector2i = transit_pos if not chasms.has(transit_pos) else ((raw_prev_ls as Vector2i) if (raw_prev_ls is Vector2i) else Vector2i(-1, -1))
			if not chasms.has(transit_pos):
				ent["_last_solid_tile"] = transit_pos
			ent["pos"] = next_p
			ent.erase("kinetic")
			_enqueue_step_move_beat(ent, next_p, prev_elev, 0, cur_dir, false, is_boulder)
			combo.register_link("CHASM DROP")
			if wow != null:
				wow.on_chasm_drop(ent, hit_chasm_p, prev_solid_k)
			_damage_entity(ent, 999, Color("#c084fc"), "💀 FELL INTO CHASM!")
			break

		if hit_door_p != Vector2i(-1, -1):
			var is_barred_d: bool = bool(doors[hit_door_p].get("barred", false))
			var is_wood_d: bool = (str(doors[hit_door_p].get("material", "WOOD")) == "WOOD")
			if str(ent.get("prop_kind", "")) == "BRAZIER" and is_wood_d:
				_set_surface(hit_door_p, "BURNING")
				burn_fuel_timers[hit_door_p] = 2
				combo.register_link("WOOD DOOR LIT")
				_spawn_popup(hit_door_p, "🔥 DOOR IGNITED!", Color("#fb923c"))
			elif is_barred_d:
				if is_wood_d and is_boulder and cur_force >= 4:
					doors[hit_door_p]["barred"] = false
					_toggle_door(hit_door_p, true)
					combo.register_link("BARRICADE SMASH")
					_spawn_popup(hit_door_p, "💥 DOOR SMASHED!", Color("#fb923c"))
				else:
					_spawn_popup(hit_door_p, "🔒 NEED FORCE 4+ OR FIRE", Color("#94a3b8"))
			else:
				_toggle_door(hit_door_p, true)
				combo.register_link("DOOR CRASH")
			ent.erase("kinetic")
			if str(ent.get("prop_kind", "")) == "OIL_CASK" and (is_barred_d or not is_wood_d or remaining >= 2):
				combo.register_link("CASK SHATTER")
				_rupture_oil_cask_at(ent, ent["pos"], false)
			else:
				_damage_entity(ent, 3, Color("#fb923c"), "CRASH -3")
			break

		if hit_cliff_p != Vector2i(-1, -1):
			# Physical uphill stone retaining wall — boulders & sliding bodies SLAM into cliffs instead of floating up them!
			combo.register_link("CLIFF SLAM")
			sfx.play("boom", -7.0, director.next_chain_pitch() if director != null else 1.0)
			var allow_cliff_reb: int = remaining if transit_pos == ent["pos"] else 0
			ent.erase("kinetic")
			if str(ent.get("prop_kind", "")) == "OIL_CASK":
				combo.register_link("CASK SHATTER")
				_rupture_oil_cask_at(ent, ent["pos"], false)
			else:
				_apply_slam_consequences(ent, cur_dir, slid_ice, is_boulder, allow_cliff_reb, "⛰ CLIFF SLAM", false)
			break

		if not hit_ent.is_empty():
			var pk_e: String = str(ent.get("prop_kind", ""))
			var pk_h: String = str(hit_ent.get("prop_kind", ""))
			if (pk_e == "OIL_CASK" and pk_h == "BRAZIER") or (pk_h == "OIL_CASK" and pk_e == "BRAZIER"):
				combo.register_link("CRUCIBLE BLAST")
				ent.erase("kinetic")
				var cask_e: Dictionary = ent if pk_e == "OIL_CASK" else hit_ent
				_detonate_oil_cask(cask_e, 1, 14)
				_play_hero_voice("fire_01", "Oops. Dropped a brazier. Looked expensive.")
				break
			elif pk_h == "CRUMBLING_PILLAR":
				ent.erase("kinetic")
				if cur_force >= 3:
					_collapse_pillar(hit_ent, cur_dir)
				else:
					_damage_entity(hit_ent, 5, Color("#fde047"), "⛏ CRACK -5")
				if pk_e == "OIL_CASK" and not bool(ent.get("ruptured", false)):
					combo.register_link("CASK SHATTER")
					_rupture_oil_cask_at(ent, ent["pos"], false)
				break
			elif pk_h == "PRISM" and sz_t == 1:
				# Clean 90° Prism redirect: advance transit_pos without leaving ent overlapping the Prism!
				var new_d: Vector2i = SpellStack.reflect_dir_through_prism(cur_dir, str(hit_ent.get("orientation", "NE")))
				kin["dir"] = new_d
				combo.register_link("90° PRISM BOUNCE")
				var p_world: Vector2 = _grid_to_world(next_p) + Vector2(0.0, _elev_y_offset(_get_elev(next_p)))
				if director != null:
					var p_pitch: float = director.next_chain_pitch()
					director.enqueue(func():
						sfx.play("prism", -4.0, p_pitch)
						_spawn_hit_sparks(next_p, Color("#38bdf8"), 12)
						_spawn_popup(next_p, "◇ 90° BOUNCE!", Color("#38bdf8"))
					, 0.08, p_world)
				else:
					sfx.play("prism")
					_spawn_popup(next_p, "◇ 90° BOUNCE!", Color("#38bdf8"))
				transit_pos = next_p
				continue
			# Rolling Stone Boulder BOWLS STRAIGHT THROUGH monsters & crushes them!
			if is_boulder and hit_ent.get("kind") == "MONSTER":
				var crush_dmg: int = 8 + gravity_boost
				combo.register_link("BOULDER CRUSH")
				sfx.play("domino", -5.0, director.next_chain_pitch() if director != null else 1.0)
				_play_boulder_slam_fx(hit_ent, cur_dir, 2 if gravity_boost > 0 else 1)
				_damage_entity(hit_ent, crush_dmg, Color("#fb923c"), "🪨 CRUSH -%d" % crush_dmg)
				if _has_relic("RELIC_MOLTEN_BOULDER"):
					_apply_thermal_to_tile(next_p, 2, true)
				shake_strength = maxf(shake_strength, 6.2)
				if int(hit_ent["hp"]) > 0:
					_slide_entity(hit_ent, cur_dir, 2, depth_guard + 1)
				if _get_entity_at(next_p).is_empty():
					var b_old_e: int = _get_elev(ent["pos"])
					var b_new_e: int = _get_elev(next_p)
					ent["pos"] = next_p
					transit_pos = next_p
					steps_this_turn += 1
					_enqueue_step_move_beat(ent, next_p, b_old_e, b_new_e, cur_dir, false, true)
					kin["momentum"] = maxi(0, int(kin["momentum"]) - 1)
					continue
				else:
					# Monster is pinned against a wall/obstacle — stop cleanly instead of pin-grinding!
					ent.erase("kinetic")
					break
			# TRUE BILLIARD BALL MOMENTUM TRANSFER!
			var is_heavy_e: bool = bool(ent.get("heavy_mass", false))
			var dom_dmg: int = 4 + gravity_boost + (4 if is_heavy_e else 0)
			combo.register_link("WRECKING BALL" if is_heavy_e else "DOMINO IMPACT")
			sfx.play("domino", -5.0, director.next_chain_pitch() if director != null else 1.0)
			if hit_ent.get("kind") == "PLAYER":
				_damage_player_hazard(dom_dmg, Color("#f43f5e"), ("🔨 BRUTE SLAM -%d!" if is_heavy_e else "⚡ SLAMMED -%d!"))
			else:
				_damage_entity(hit_ent, dom_dmg, Color("#fb923c"), ("🔨 WRECKING BALL -%d" if is_heavy_e else "⚡ DOMINO -%d") % dom_dmg, true)
			_damage_entity(ent, 2, Color("#fb923c"), "-2", true)
			shake_strength = maxf(shake_strength, 5.5 if is_heavy_e else 4.2)
			ent.erase("kinetic")
			if pk_e == "OIL_CASK" and _is_immovable(hit_ent) and not bool(ent.get("ruptured", false)):
				combo.register_link("CASK SHATTER")
				_rupture_oil_cask_at(ent, ent["pos"], false)
			if bool(ent.get("volatile_keg", false)) and int(ent.get("hp", 0)) > 0:
				_detonate_powder_bearer(ent)
			if bool(hit_ent.get("volatile_keg", false)) and int(hit_ent.get("hp", 0)) > 0:
				_detonate_powder_bearer(hit_ent)
			if int(hit_ent.get("hp", 0)) > 0 and hit_ent.get("kind") in ["MONSTER", "PROP"] and not _is_immovable(hit_ent):
				var xfer_steps: int = maxi(2, remaining + (1 if is_heavy_e else 0) + (2 if slid_ice else 0))
				_slide_entity(hit_ent, cur_dir, xfer_steps, depth_guard + 1, cur_force + (1 if is_heavy_e else 0))
			break

		var next_elev: int = _get_elev(next_p)
		ent["pos"] = next_p
		transit_pos = next_p
		steps_this_turn += 1

		var pk_cur: String = str(ent.get("prop_kind", ""))
		var surf_here: String = str(surfaces.get(next_p, ""))
		var wv_here: int = int(liquid_volume.get(next_p, 0)) if surf_here == "WET" else 0
		_enqueue_step_move_beat(ent, next_p, prev_elev, next_elev, cur_dir, surf_here == "ICE", is_boulder)

		var t_res: Dictionary = KineticPhys.apply_terrain_step(
			kin, is_boulder, prev_elev, next_elev, next_p, surf_here, wv_here, ramps, walls, chasms, elevation
		)
		var ev_tag: String = str(t_res["event"])
		var drop_h: int = int(t_res["drop_h"])

		if ev_tag == "UPHILL_RAMP":
			_spawn_popup(next_p, "📐 UPHILL RAMP", Color("#cbd5e1"))
		elif ev_tag == "STEEP_DROP" or ev_tag == "GRAVITY_ROLL":
			turn_budget = maxi(turn_budget, 3)
			combo.register_link("STEEP GRAVITY DROP" if drop_h >= 2 else "GRAVITY ROLL")
			var dp_pitch: float = director.next_chain_pitch() if director != null else 1.0
			sfx.play("boom", -7.0 if drop_h >= 2 else -10.0, dp_pitch)
			shake_strength = maxf(shake_strength, 6.5 if drop_h >= 2 else 3.5)
			_spawn_popup(next_p, "🪨 STEEP DROP! (+6)" if drop_h >= 2 else "🪨 GRAVITY ASSIST!", Color("#fde047"))
		elif ev_tag == "RAMP_TUMBLE":
			turn_budget = maxi(turn_budget, 3)
			combo.register_link("RAMP TUMBLE")
			sfx.play("step", -4.0)
			_spawn_popup(next_p, "⬇ RAMP TUMBLE!", Color("#fde047"))
		elif ev_tag == "RAMP_BOOST":
			turn_budget = maxi(turn_budget, 3)
			_spawn_popup(next_p, "📐 RAMP BOOST!", Color("#fde047"))
		elif ev_tag == "CLIFF_DROP" and drop_h >= 1:
			var in_deep_water: bool = (surf_here == "WET" and wv_here >= 3)
			if in_deep_water:
				_spawn_water_splash(_grid_to_world(next_p) + Vector2(0.0, 12.0 + _elev_y_offset(next_elev)), true, true)
				combo.register_link("WATER SPLASHDOWN")
				if drop_h >= 2:
					_splash_basin_liquid(next_p)
					if ent["kind"] in ["MONSTER", "PLAYER"]:
						_damage_entity(ent, 3, Color("#38bdf8"), "🌊 SPLASHDOWN -3", true)
				else:
					_spawn_popup(next_p, "🌊 SPLASHDOWN!", Color("#7dd3fc"))
				if pk_cur == "OIL_CASK":
					_sync_cask_buoyancy(ent)
					if int(ent.get("fuse_turns", 0)) > 0:
						_quench_oil_cask_fuse(ent)
			elif pk_cur == "OIL_CASK":
				combo.register_link("CLIFF SHATTER")
				ent.erase("kinetic")
				_rupture_oil_cask_at(ent, next_p, false)
				break
			else:
				var fall_dmg: int = (6 * drop_h) + (6 if drop_h >= 2 else 0)
				combo.register_link("IMPACT SHOCKWAVE" if drop_h >= 2 else "CLIFF FALL")
				_damage_entity(ent, fall_dmg, Color("#f43f5e"), ("💥 IMPACT DROP -%d!" if drop_h >= 2 else "⬇ FALL -%d!") % fall_dmg, true)
				if drop_h >= 2:
					_spawn_shockwave(next_p, 150.0, Color(0.95, 0.72, 0.45, 0.55), 0.022)
					_splash_basin_liquid(next_p)
					for sd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var adj_v := _get_entity_at(next_p + sd)
						if not adj_v.is_empty() and adj_v != ent and adj_v.get("kind") == "MONSTER":
							_damage_entity(adj_v, 3, Color("#fb923c"), "💥 SHOCK -3", true)
				if bool(ent.get("volatile_keg", false)) and int(ent.get("hp", 0)) > 0:
					ent.erase("kinetic")
					_detonate_powder_bearer(ent)
					break

		if bool(t_res["dragged"]):
			_spawn_water_splash(_grid_to_world(next_p) + Vector2(0.0, 12.0 + _elev_y_offset(next_elev)), false, true)
			_spawn_popup(next_p, "💧 WATER DRAG!", Color("#7dd3fc"))
		if bool(t_res["rollback"]):
			_spawn_popup(next_p, "↩ GRAVITY ROLLBACK!", Color("#fde047"))
		if bool(t_res["slid_ice_now"]):
			turn_budget = maxi(turn_budget, 3)
			if not slid_ice:
				combo.register_link("ICE RUNWAY")

		# Rolling Stone Boulder shears off fractured Weak Cliff Lips as it rumbles over them!
		if is_boulder and weak_ledges.has(next_p):
			_collapse_weak_ledge(next_p)

		# Trigger hidden Traps & Stone Pressure Plates (creatures AND rolling Boulders / Oil Casks!)
		var triggers_plate: bool = (pk_cur in ["BOULDER", "OIL_CASK"] and traps.has(next_p) and str(traps[next_p].get("kind", "")) == "PRESSURE_PLATE")
		if ent["kind"] in ["MONSTER", "PLAYER"] or triggers_plate:
			_check_trap_trigger(next_p, ent)
			if int(ent.get("hp", 0)) <= 0 or not ent.has("kinetic") or ent["pos"] != next_p:
				break

		# Elemental surface interactions while sliding!
		if surf_here == "WET" or surf_here == "OIL":
			_wake_dormant_fluid(next_p)
		if pk_cur == "OIL_CASK":
			_sync_cask_buoyancy(ent)
			if surf_here == "BURNING":
				combo.register_link("OIL IGNITION")
				ent.erase("kinetic")
				_detonate_oil_cask(ent, 1, 14)
				break
			elif surf_here == "WET" and wv_here >= 2 and int(ent.get("fuse_turns", 0)) > 0:
				_quench_oil_cask_fuse(ent)
		elif pk_cur == "BRAZIER":
			if surf_here == "OIL":
				combo.register_link("BRAZIER IGNITION")
				_ignite_connected_oil(next_p, 13)
			elif surf_here == "WET" and int(liquid_volume.get(next_p, 1)) >= 1:
				_snuff_brazier_silent(ent)
				combo.register_link("QUENCHED BRAZIER")
				var rem_wv: int = int(liquid_volume.get(next_p, 1)) - 1
				if rem_wv <= 0:
					surfaces[next_p] = "STEAM"
					steam_timers[next_p] = 4
					liquid_volume.erase(next_p)
					_set_surface(next_p, "STEAM")
					_refresh_surface_neighbors(next_p)
				else:
					liquid_volume[next_p] = rem_wv
					_sync_surface_visual(next_p)
				sfx.play_steam(1)
				_spawn_hit_sparks(next_p, Color("#e2e8f0"), 10)
				_spawn_popup(next_p, "☁ QUENCHED!", Color("#e2e8f0"))
			elif surf_here == "ICE":
				var thawed_v: int = int(frozen_volume.get(next_p, 2))
				frozen_volume.erase(next_p)
				surfaces[next_p] = "WET"
				liquid_volume[next_p] = thawed_v
				_set_surface(next_p, "WET")
				_wake_adjacent_dormant_fluids(next_p)
				_refresh_surface_neighbors(next_p)
				_spawn_hit_sparks(next_p, Color("#e0f2fe"), 6)
			elif is_flammable_carpet_at(next_p) and surf_here != "WET":
				_set_surface(next_p, "BURNING")
				burn_fuel_timers[next_p] = 3
				combo.register_link("CARPET FUSE")
				_spawn_popup(next_p, "🔥 CARPET LIT!", Color("#fb923c"))

	if ent.has("kinetic"):
		if int(ent.get("hp", 0)) <= 0 or int(ent["kinetic"].get("momentum", 0)) <= 0:
			ent.erase("kinetic")
		else:
			var rem_m: int = int(ent["kinetic"]["momentum"])
			var tag_k: String = "🪨 ROLLING ▸ (%d)" % rem_m if is_boulder else ("❄ GLIDING ▸" if bool(ent["kinetic"].get("slid_ice", false)) else "💨 SLIDING ▸ (%d)" % rem_m)
			_spawn_popup(ent["pos"], tag_k, Color("#fde047") if is_boulder else Color("#7dd3fc"))

func _simulate_active_kinetics() -> void:
	# Advances all entities that still carry kinetic momentum from a previous turn (multi-turn rolling boulders & ice slides!)
	for e in entities.duplicate():
		if int(e.get("hp", 0)) <= 0 or not e.has("kinetic"):
			continue
		if int(e.get("kinetic_stepped_turn", -1)) == turn_num:
			continue
		e["kinetic_stepped_turn"] = turn_num
		var k: Dictionary = e["kinetic"]
		k["age_turns"] = int(k.get("age_turns", 0)) + 1
		if int(k["age_turns"]) > 10:
			e.erase("kinetic")
			continue
		_advance_entity_kinetic_turn(e, 0)

func _try_interact_adjacent() -> void:
	if player_ent.is_empty():
		return
	if wow != null:
		var pp_i: Vector2i = player_ent["pos"]
		var wow_cands: Array[Vector2i] = [pp_i]
		if last_move_dir != Vector2i.ZERO:
			wow_cands.append(pp_i + last_move_dir)
		for wd: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var wt: Vector2i = pp_i + wd
			if not wow_cands.has(wt):
				wow_cands.append(wt)
		for wt: Vector2i in wow_cands:
			if wt.x >= 0 and wt.y >= 0 and wt.x < map_w and wt.y < map_h and wow.on_interact_tile(wt):
				mark_player_acted(wt, 1)
				return
	if living != null and living.is_active_foundry():
		var pp_lv: Vector2i = player_ent["pos"]
		var lv_cands: Array[Vector2i] = [pp_lv]
		if last_move_dir != Vector2i.ZERO:
			lv_cands.append(pp_lv + last_move_dir)
		for ld: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var lt: Vector2i = pp_lv + ld
			if not lv_cands.has(lt):
				lv_cands.append(lt)
		for lt: Vector2i in lv_cands:
			if lt.x >= 0 and lt.y >= 0 and lt.x < map_w and lt.y < map_h and living.on_interact_tile(lt, player_ent):
				mark_player_acted(lt, 1)
				return
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var p: Vector2i = player_ent["pos"] + d
		if wall_hazards.has(p) and not bool(wall_hazards[p].get("ruptured", false)):
			_lunge_entity(player_ent, d)
			_rupture_wall_hazard(p)
			_end_player_turn()
			return
		var ent := _get_entity_at(p)
		if ent.is_empty():
			continue
		var pk: String = str(ent.get("prop_kind", ""))
		if pk == "BRAZIER":
			_tip_brazier_from(p, d)
			return
		elif pk == "FORGE_ANVIL":
			_spawn_popup(p, "⚒ IRON ANVIL (CONDUCTIVE)", Color("#fbbf24"))
			_log("⚒ Heavy Iron Anvil — Immovable iron block. Zap it with Arc Conduit for a 3×3 Lightning burst!")
			return
		elif pk == "SHRINE":
			_use_leyline_shrine(ent)
			return
		elif pk == "CROWN":
			_seize_crown(ent)
			return
		elif pk == "PRISM":
			var new_ori: String = SpellStack.rotate_prism_orientation(str(ent.get("orientation", "NE")))
			ent["orientation"] = new_ori
			if ent.get("ori_lbl") != null and is_instance_valid(ent["ori_lbl"]):
				var ol: Label = ent["ori_lbl"]
				ol.text = "◇ %s" % new_ori
			if ent.get("prop_rig3d") != null and is_instance_valid(ent["prop_rig3d"]):
				ent["prop_rig3d"].set_prism_orientation(new_ori)
			sfx.play("prism")
			_spawn_popup(p, "◇ ROTATE %s" % new_ori, Color("#7dd3fc"))
			_rebuild_active_telegraphs()
			_log("Rotated 90° Arcane Prism to %s — beam spells will bounce 90° through it!" % new_ori)
			return
	_log("Move adjacent to a Lit Brazier, Forging Anvil, or 90° Prism and press E!")

func _melt_ice_patch(center: Vector2i) -> void: elemental.melt_ice_patch(center)
func _trigger_firestorm_wave(origin: Vector2i, dir: Vector2i) -> void: elemental.trigger_firestorm_wave(origin, dir)
func _apply_thermal_to_tile(p: Vector2i, delta_temp: int, render_now: bool = true) -> void: elemental.apply_thermal_to_tile(p, delta_temp, render_now)
func _snuff_brazier_silent(ent: Dictionary) -> void: arch.snuff_brazier_silent(ent)
func _ignite_connected_oil(start: Vector2i, dmg: int, chain_ctx: Dictionary = {}) -> void: elemental.ignite_connected_oil(start, dmg, chain_ctx)
func _apply_fire_wave_entries(entries: Array, sizzle_wet: Array, is_initial_ignition: bool = false, chain_ctx: Dictionary = {}) -> void: elemental.apply_fire_wave_entries(entries, sizzle_wet, is_initial_ignition, chain_ctx)
func _tip_brazier_from(brazier_pos: Vector2i, tip_dir: Vector2i) -> void:
	mark_player_acted(brazier_pos + tip_dir, 2)
	# Tipping a Brazier sprays hot coals AWAY from the player — then tips the cauldron onto its side & extinguishes it!
	var bz_tip: Dictionary = _get_entity_at(brazier_pos)
	if not bz_tip.is_empty() and (bool(bz_tip.get("tipped", false)) or str(bz_tip.get("prop_kind", "")) != "BRAZIER"):
		return
	if not bz_tip.is_empty() and str(bz_tip.get("prop_kind", "")) == "BRAZIER":
		bz_tip["tip_protected"] = true
	var tip_c: Vector2i = brazier_pos + tip_dir
	if walls.has(tip_c) or (doors.has(tip_c) and not bool(doors[tip_c].get("open", false))):
		tip_c = brazier_pos
	var safe_t: Dictionary = {}
	if not player_ent.is_empty() and tip_c != player_ent["pos"]:
		safe_t[player_ent["pos"]] = true
	if sfx != null:
		sfx.play_at("brazier_flip", _grid_to_world(brazier_pos), -5.5)
	_trigger_fire_explosion(tip_c, 1, 9, 0, safe_t)
	if not bz_tip.is_empty():
		bz_tip.erase("tip_protected")
		bz_tip["tipped"] = true
		bz_tip["lit"] = false
		bz_tip["tipped_drop_y"] = -0.22
		var td_v: Vector2 = Vector2(tip_dir).normalized() if tip_dir != Vector2i.ZERO else Vector2(1.0, 0.0)
		bz_tip["tumble_pitch"] = td_v.y * 1.32
		bz_tip["tumble_roll"] = -td_v.x * 1.32
		if absf(float(bz_tip["tumble_pitch"])) < 0.25 and absf(float(bz_tip["tumble_roll"])) < 0.25:
			bz_tip["tumble_roll"] = -1.32
		_snuff_brazier_silent(bz_tip)
		bz_tip["name"] = "Tipped Brazier"
		if bz_tip.get("sprite") != null and is_instance_valid(bz_tip["sprite"]):
			(bz_tip["sprite"] as Sprite2D).rotation_degrees = 72.0 if td_v.x >= 0.0 else -72.0
		if bz_tip.get("vis_root") != null and is_instance_valid(bz_tip["vis_root"]):
			(bz_tip["vis_root"] as Node2D).rotation_degrees = 68.0 if td_v.x >= 0.0 else -68.0
	_play_hero_voice("fire_02", "Nothing says diplomacy like a tipped brazier.")
	_end_player_turn()

func get_entity_rig3d(ent: Dictionary) -> Node:
	if ent.is_empty():
		return null
	var raw_r: Variant = ent.get("rig3d")
	if is_instance_valid(raw_r) and raw_r is Node:
		return raw_r as Node
	if diorama_3d != null and is_instance_valid(diorama_3d):
		var eid: String = str(ent.get("id", ""))
		if eid != "":
			var ma_v: Variant = diorama_3d.get("_mounted_actors")
			if ma_v is Dictionary and (ma_v as Dictionary).has(eid):
				var md_v: Variant = (ma_v as Dictionary)[eid]
				if md_v is Dictionary:
					var mr: Variant = (md_v as Dictionary).get("rig3d")
					if is_instance_valid(mr) and mr is Node:
						return mr as Node
	return null

func play_entity_foundry_action(ent: Dictionary, clip_name: String, blend_sec: float = 0.08, hold_sec: float = -1.0) -> bool:
	var rig: Node = get_entity_rig3d(ent)
	if rig != null and rig.has_method("play_foundry_action"):
		return bool(rig.call("play_foundry_action", clip_name, blend_sec, hold_sec))
	return false

func clear_entity_foundry_action(ent: Dictionary) -> void:
	var rig: Node = get_entity_rig3d(ent)
	if rig != null and rig.has_method("clear_foundry_action"):
		rig.call("clear_foundry_action")

func assign_foundry_work_idle(ent: Dictionary) -> void:
	if depth < 13 or ent.is_empty() or str(ent.get("kind", "")) != "MONSTER":
		return
	var rig: Node = get_entity_rig3d(ent)
	if rig == null or not rig.has_method("set_work_idle_anim"):
		return
	var arch_s: String = str(ent.get("archetype", ""))
	var eid_l: String = str(ent.get("id", "")).to_lower()
	if bool(ent.get("is_overseer", false)):
		rig.call("set_work_idle_anim", "Boss_Forge_Inspect")
	elif eid_l.contains("valve") or eid_l.contains("lockhouse") or arch_s == "SHIELD_WARDEN":
		rig.call("set_work_idle_anim", "Guard_Check_Gauge")
	elif arch_s == "POWDER_BEARER":
		rig.call("set_work_idle_anim", "Guard_Heft_Keg")

func assign_all_foundry_work_idles() -> void:
	if depth < 13:
		return
	for e_wi in entities:
		assign_foundry_work_idle(e_wi)

func _kick_ladle_pendulum_3d(world_pos: Vector2, impulse: float = 1.0) -> void:
	if diorama_3d != null and is_instance_valid(diorama_3d) and diorama_3d.has_method("kick_ladle_pendulum_3d"):
		diorama_3d.call("kick_ladle_pendulum_3d", world_pos, impulse)

func _detonate_oil_cask(cask: Dictionary, radius: int, dmg: int, blast_depth: int = 0, chain_ctx: Dictionary = {}) -> void:
	var kick_cp := Vector2i(-1, -1)
	if not cask.is_empty() and not bool(cask.get("dead_handled", false)):
		kick_cp = cask.get("pos", Vector2i(-1, -1))
	elemental.detonate_oil_cask(cask, radius, dmg, blast_depth, chain_ctx)
	if kick_cp != Vector2i(-1, -1):
		_kick_ladle_pendulum_3d(_grid_to_world(kick_cp), 1.0)

func _trigger_fire_explosion(center: Vector2i, radius: int, dmg: int, blast_depth: int = 0, safe_tiles: Dictionary = {}, chain_ctx: Dictionary = {}) -> void:
	elemental.trigger_fire_explosion(center, radius, dmg, blast_depth, safe_tiles, chain_ctx)
	if blast_depth <= 4:
		_kick_ladle_pendulum_3d(_grid_to_world(center), 1.0)
	if wow != null:
		wow.on_explosion_or_blast(center, radius, true, dmg >= 8)
func _get_blast_tiles(center: Vector2i, radius: int, safe_tiles: Dictionary = {}) -> Array[Vector2i]: return elemental.get_blast_tiles(center, radius, safe_tiles)

func _unwind_entire_stack() -> void:
	if unwinding_stack or spell_stack.is_empty():
		return
	unwinding_stack = true
	_unwind_next_beat()

func _unwind_next_beat() -> void:
	if spell_stack.is_empty():
		unwinding_stack = false
		return
	_resolve_top_of_stack()
	if not spell_stack.is_empty():
		_unwind_stack_timer = 0.34
	else:
		_unwind_stack_timer = -1.0
		unwinding_stack = false

func _resolve_top_of_stack() -> void:
	if spell_stack.is_empty():
		return
	var top: Dictionary = spell_stack.pop_top()
	if top.get("marker") != null and is_instance_valid(top["marker"]):
		top["marker"].queue_free()
	var t_kind: String = str(top.get("kind", ""))
	if t_kind == "KINETIC":
		var ab: Dictionary = top["ability"]
		var t_gp: Vector2i = top["target_gp"]
		if player_ent.get("rig3d") != null and is_instance_valid(player_ent["rig3d"]):
			var prig: CharacterRig3D = player_ent["rig3d"]
			prig.play_cast()
		_spawn_spell_cast_flash(player_ent["pos"], ab.get("color", Color("#38bdf8")))
		_log("⚡ Unwound [%s %s] from Stack!" % [str(ab.get("icon", "")), str(ab.get("name", "Ability"))])
		_run_kinetic_kind(str(ab.get("kinetic_kind", "")), t_gp)
	elif t_kind == "ENEMY_SPELL":
		_log("⚡ Unwound Enemy Spell [%s] from Stack!" % str(top.get("label", "Enemy Spell")))
		in_enemy_turn = true
		enemy_ai.resolve_enemy_stack_spell(top)
		in_enemy_turn = false
	if spell_stack.is_empty():
		if pending_enemy_step4:
			pending_enemy_step4 = false
			_finish_enemy_turn_after_stack()
		else:
			_end_player_turn()
	else:
		_rebuild_active_telegraphs()
		_refresh_hud()

func _build_fractal_bolt(p0: Vector2, p1: Vector2, subdiv: int = 4, jitter: float = 14.0) -> PackedVector2Array: return vfx.build_fractal_bolt(p0, p1, subdiv, jitter)
func _make_lightning_line(pts: PackedVector2Array, width_px: float, col: Color = Color("#38bdf8"), hdr: float = 1.45) -> Line2D: return vfx.make_lightning_line(pts, width_px, col, hdr)
func _spawn_prism_starburst(world_pos: Vector2, col: Color = Color("#38bdf8")) -> void: vfx.spawn_prism_starburst(world_pos, col)
func _spawn_beam_vfx(grid_path: Array, col: Color) -> void: vfx.spawn_beam_vfx(grid_path, col)
func _pulse_water_shock_tile(p: Vector2i, dur: float = 0.72) -> void: vfx.pulse_water_shock_tile(p, dur)
func _electrify_waterfalls_for_tiles(wet_set: Dictionary) -> void: vfx.electrify_waterfalls_for_tiles(wet_set)
func _spawn_ozone_hiss(world_pos: Vector2) -> void: vfx.spawn_ozone_hiss(world_pos)

func _trigger_anvil_discharge(anvil: Dictionary, shock_dmg: int = 8, conducted_wet: Dictionary = {}, discharged_anvils: Dictionary = {}, from_env: bool = false) -> void: elemental.trigger_anvil_discharge(anvil, shock_dmg, conducted_wet, discharged_anvils, from_env)
func _trigger_wet_conduction(origin: Vector2i, shock_dmg: int, already_conducted: Dictionary = {}, discharged_anvils: Dictionary = {}) -> void: elemental.trigger_wet_conduction(origin, shock_dmg, already_conducted, discharged_anvils)

func _activate_arc_pylon(pylon: Dictionary) -> void: arch.activate_arc_pylon(pylon)

func _is_instant_ability(ab: Dictionary) -> bool:
	var kk: String = str(ab.get("kinetic_kind", ""))
	return kk in ["CONJURE_PRISM", "PHASE_SWAP", "PUSH_TARGET", "IGNITE_TILE", "FREEZE_LINE", "KINETIC_TETHER", "RICOCHET_WARD"]

func _has_ready_instant_ability() -> bool:
	if stack_reactions_used >= 1 and not is_puzzle_mode:
		return false
	for ab in shared_abilities:
		if _is_instant_ability(ab) and int(ability_cooldowns.get(str(ab.get("id", "")), 0)) <= 0:
			return true
	for ab in hero_abilities:
		if _is_instant_ability(ab) and int(ability_cooldowns.get(str(ab.get("id", "")), 0)) <= 0:
			return true
	for ab in belt_items:
		if _is_instant_ability(ab) and (is_puzzle_mode or int(ab.get("charges", 0)) > 0):
			return true
	return false

func _select_ability(ab: Dictionary, is_belt: bool) -> void:
	if realtime_mode and realtime != null:
		if is_belt:
			select_belt_slot_by_id(str(ab.get("id", "")))
		else:
			# Clicking any hotbar spell assigns it to Right-Click (RMB)!
			realtime.bind_rmb_ability(ab, false, true)
		return
	if ab.is_empty() or unwinding_stack:
		return
	if not spell_stack.is_empty():
		if not _is_instant_ability(ab):
			_log("⛔ [%s] is Sorcery-speed — only [⚡ INSTANT] abilities (Prism, Swap, Gale, Spark, Freeze) can respond on the Stack!" % str(ab.get("name", "Ability")))
			return
		if stack_reactions_used >= 1 and not is_puzzle_mode:
			_log("⛔ You already used your 1 Stack Reaction this window! Press Space to unwind LIFO.")
			return
	var aid: String = str(ab.get("id", ""))
	if is_belt:
		if int(ab.get("charges", 0)) <= 0 and not is_puzzle_mode:
			_log("Empty belt slot — loot more Flasks & Scrolls in the dungeon!")
			return
	else:
		var cd: int = int(ability_cooldowns.get(aid, 0))
		if not is_puzzle_mode and cd > 0:
			_log("⏳ %s is recharging (%d turn%s left)!" % [str(ab.get("name", "Ability")), cd, "" if cd == 1 else "s"])
			return

	targeting_ability = ab
	targeting_is_belt = is_belt
	_last_hover_preview_key = ""
	_log("🎯 TARGETING [%s %s] — Click any tile/target! (Right-Click / Esc to cancel)" % [str(ab.get("icon", "")), str(ab.get("name", "Ability"))])
	_refresh_hud()

func _execute_targeted_ability(gp: Vector2i) -> void:
	var ab: Dictionary = targeting_ability
	var is_belt: bool = targeting_is_belt
	targeting_ability = {}
	targeting_is_belt = false
	if ab.is_empty():
		return
	var aid: String = str(ab.get("id", ""))
	if not is_puzzle_mode:
		if is_belt:
			ab["charges"] = maxi(0, int(ab.get("charges", 1)) - 1)
		else:
			var base_cd: int = int(ab.get("cooldown", 0))
			var arc_haste: int = (1 if int(player_ent.get("arc", 3)) >= 5 else 0) + (1 if _has_relic("RELIC_HOURGLASS") else 0)
			var eff_cd: int = maxi(1, base_cd - arc_haste) if base_cd > 0 else 0
			if eff_cd > 0:
				ability_cooldowns[aid] = eff_cd + 1 # ticks down at end of this turn
			if str(ab.get("kinetic_kind", "")) == "PUSH_TARGET" and _has_relic("RELIC_VACUUM_GALE"):
				for ok in ability_cooldowns.keys().duplicate():
					if ok != aid:
						var nr_g: int = int(ability_cooldowns[ok]) - 1
						if nr_g <= 0:
							ability_cooldowns.erase(ok)
						else:
							ability_cooldowns[ok] = nr_g
	spells_cast += 1
	if sfx != null:
		var kkind_c: String = str(ab.get("kinetic_kind", ""))
		var sp_key_c: String = kkind_c if (is_belt and not kkind_c.is_empty()) else (aid if not aid.is_empty() else kkind_c)
		var is_resp_c: bool = not spell_stack.is_empty()
		var s_depth_c: int = spell_stack.size() + (1 if (hold_priority or is_resp_c) else 0)
		sfx.play_spell_cast(sp_key_c, _grid_to_world(gp), is_resp_c, s_depth_c)
	var acol: Color = ab.get("color", Color("#38bdf8"))
	if hold_priority or not spell_stack.is_empty():
		var was_response: bool = not spell_stack.is_empty()
		if was_response:
			stack_reactions_used += 1
		# Push onto the LIFO Kinetic Stack so you can respond to enemy spells or your own spells before resolution!
		var mk := Label.new()
		mk.text = "%s #%d" % [str(ab.get("icon", "✦")), spell_stack.size() + 1]
		mk.position = _grid_to_world(gp) + Vector2(-18.0, -28.0)
		mk.add_theme_font_size_override("font_size", 13)
		mk.add_theme_color_override("font_color", acol.lightened(0.25))
		fx_layer.add_child(mk)
		spell_stack.items.append({
			"kind": "KINETIC",
			"ability": ab,
			"target_gp": gp,
			"marker": mk,
		})
		_spawn_popup(gp, "📚 STACKED #%d!" % spell_stack.size(), Color("#fbbf24"))
		_log("📚 Stacked [%s %s] (#%d)!" % [str(ab.get("icon", "")), str(ab.get("name", "")), spell_stack.size()])
		_refresh_hud()
		# Auto-unwind smoothly once the player spends their 1 Stack Reaction (unless Hold Priority is explicitly ON!)
		if was_response and not hold_priority and (stack_reactions_used >= 1 and not is_puzzle_mode):
			_unwind_entire_stack()
		return
	if player_ent.get("rig3d") != null and is_instance_valid(player_ent["rig3d"]):
		var prig: CharacterRig3D = player_ent["rig3d"]
		prig.play_cast()
	_spawn_spell_cast_flash(player_ent["pos"], acol)
	_run_kinetic_kind(str(ab.get("kinetic_kind", "")), gp)
	_end_player_turn()

func _run_kinetic_kind(kkind: String, gp: Vector2i) -> void:
	var pp: Vector2i = player_ent["pos"]
	var diff: Vector2i = gp - pp
	var aim_dir := Vector2i(signi(diff.x), signi(diff.y))
	if diff != Vector2i.ZERO:
		last_move_dir = aim_dir
		if player_ent.get("rig3d") != null and is_instance_valid(player_ent["rig3d"]):
			(player_ent["rig3d"] as CharacterRig3D).face_vector(Vector2(float(diff.x), float(diff.y)))
	if aim_dir == Vector2i.ZERO:
		aim_dir = last_move_dir
	var target_ent := _get_entity_at(gp)

	match kkind:
		"PUSH_TARGET":
			var pdir := Vector2i(signi(diff.x), 0) if absi(diff.x) >= absi(diff.y) else Vector2i(0, signi(diff.y))
			if pdir == Vector2i.ZERO: pdir = Vector2i(1, 0)
			_pulse_nearby_flames_wind(gp, pdir)
			# EMERGENT COMBO: Gale Thrust on BURNING ground or a Lit Brazier fans a roaring FIRESTORM WAVE!
			var is_fire_tile: bool = (str(surfaces.get(gp, "")) == "BURNING")
			var is_brazier_t: bool = (not target_ent.is_empty() and str(target_ent.get("prop_kind", "")) == "BRAZIER")
			var surf_at_gp: String = str(surfaces.get(gp, ""))
			var surf_at_pp: String = str(surfaces.get(pp, ""))
			var is_movable_prop: bool = (not target_ent.is_empty() and target_ent["kind"] == "PROP" and str(target_ent.get("prop_kind", "")) in ["BOULDER", "OIL_CASK", "PRISM"])
			if is_fire_tile or is_brazier_t:
				_trigger_firestorm_wave(gp, pdir)
			elif surf_at_gp in ["WET", "OIL"] and not is_movable_prop and gp != pp:
				# EMERGENT COMBO: Gale Thrust on Tidepool / Oil launches a surging Liquid Wave (cresting over elevation lips = WATERFALL DELUGE!)
				_trigger_liquid_wave(gp, pdir, surf_at_gp)
			elif surf_at_pp in ["WET", "OIL"] and target_ent.is_empty() and not walls.has(gp) and not ramps.has(gp) and gp != pp:
				# Standing ankle-deep in Water/Oil and aiming Gale Thrust over an edge blasts the pool forward over the lip!
				_trigger_liquid_wave(pp, pdir, surf_at_pp)
			elif air_gases.has(gp) and gp != pp:
				var moved_g: int = _push_air_gases_in_dir(gp, pdir, 1)
				if moved_g > 0:
					combo.register_link("GAS HERDING")
					_spawn_popup(gp + pdir, "💨 GAS HERDED!", Color("#bef264"))
			elif surf_at_gp in ["STEAM", "SMOKE", "SCALDING_STEAM"] and target_ent.is_empty() and gp != pp:
				# EMERGENT COMBO: Gale Thrust blows & disperses Steam/Smoke clouds downwind!
				_trigger_cloud_gust(gp, pdir, surf_at_gp)
			elif gp == pp:
				# SELF-TARGET WIND LEAP: Jump up & forward (or ski-jump off a Ramp at an angle!)
				var arc_s: int = int(player_ent.get("arc", 3))
				if ramps.has(pp):
					var ramp_d: Vector2i = ramps[pp]
					_launch_player_gale_recoil(ramp_d, 2 + int(arc_s / 2), pp, "📐 RAMP LAUNCH")
				else:
					var leap_d: Vector2i = last_move_dir if last_move_dir != Vector2i.ZERO else Vector2i(1, 0)
					_launch_player_gale_recoil(leap_d, 1 + int(arc_s / 2), pp, "💨 WIND LEAP")
			elif ramps.has(gp) and maxi(absi(diff.x), absi(diff.y)) <= 2:
				# ANGLED RAMP BLAST: Deflect Gale Thrust off a nearby sloped Ramp to launch yourself at an angle!
				var arc_r: int = int(player_ent.get("arc", 3))
				var r_dir: Vector2i = ramps[gp]
				# Combine ramp downhill slope + away-from-ramp angle for a diagonal catapult!
				var diag_d := Vector2i(clampi(r_dir.x - pdir.x, -1, 1), clampi(r_dir.y - pdir.y, -1, 1))
				if diag_d == Vector2i.ZERO:
					diag_d = r_dir
				_launch_player_gale_recoil(diag_d, 2 + int(arc_r / 2), gp, "📐 RAMP LAUNCH")
			elif not target_ent.is_empty() and target_ent != player_ent:
				if _is_immovable(target_ent):
					if maxi(absi(diff.x), absi(diff.y)) <= 2:
						# Newton's Third Law: blasting an immovable Iron Anvil or Stone Statue recoils YOU backward!
						var arc_im: int = int(player_ent.get("arc", 3))
						_launch_player_gale_recoil(-pdir, 1 + int(arc_im / 2), gp, "💨 GALE RECOIL")
					else:
						_spawn_popup(gp, "⛔ IMMOVABLE!", Color("#94a3b8"))
						_log("⛔ %s is anchored solidly and won't budge!" % target_ent["name"])
				else:
					combo.register_link("GALE THRUST")
					_spawn_beam_vfx([pp, gp], Color("#fb923c"))
					if realtime_mode and realtime != null:
						realtime.apply_impulse(target_ent, realtime.aim_dir * 520.0, 4)
					else:
						_slide_entity(target_ent, pdir, 4, 0, 4)
			elif wall_hazards.has(gp) and not bool(wall_hazards[gp].get("ruptured", false)):
				_spawn_beam_vfx([pp, gp], Color("#fb923c"))
				_rupture_wall_hazard(gp)
			elif not arch.find_chandelier_at_winch(gp).is_empty() or not arch.find_chandelier_at_drop(gp).is_empty():
				var ch_gale: Dictionary = arch.find_chandelier_at_winch(gp)
				if ch_gale.is_empty():
					ch_gale = arch.find_chandelier_at_drop(gp)
				_spawn_beam_vfx([pp, gp], Color("#fde047"))
				arch.drop_chandelier(ch_gale, "GALE")
			elif (walls.has(gp) or (doors.has(gp) and not bool(doors[gp].get("open", false)))) and maxi(absi(diff.x), absi(diff.y)) <= 2:
				# NEWTON'S THIRD LAW: Gale Thrust against a nearby wall propels YOU backward based on ARC!
				var arc_val: int = int(player_ent.get("arc", 3))
				var launch_dist: int = 1 + int(arc_val / 2)
				_launch_player_gale_recoil(-pdir, launch_dist, gp, "💨 GALE RECOIL")
			else:
				_log("Gale Thrust: Click a Foe/Prop, Water/Oil, Fire/Brazier, Steam/Smoke, Wall (Recoil), Ramp, or Yourself!")
		"PULL_TARGET":
			# KINETIC GRAPPLE (Dual-Mode!):
			# 1) Yank Chandelier Winches from afar!
			var ch_pull: Dictionary = arch.find_chandelier_at_winch(gp)
			if ch_pull.is_empty():
				ch_pull = arch.find_chandelier_at_drop(gp)
			if not ch_pull.is_empty():
				combo.register_link("GRAPPLE DROP")
				_spawn_beam_vfx([pp, gp], Color("#38bdf8"))
				arch.drop_chandelier(ch_pull, "GRAPPLE")
				return
			# 2) Pull movable Foes/Boulders/Casks straight toward you (360° continuous velocity in Real-Time!)
			if not target_ent.is_empty() and target_ent != player_ent and not _is_immovable(target_ent):
				combo.register_link("KINETIC GRAPPLE")
				_spawn_beam_vfx([pp, gp], Color("#38bdf8"))
				if realtime_mode and realtime != null:
					var pw_p: Vector2 = player_ent.get("wpos", _grid_to_world(pp))
					var ew_p: Vector2 = target_ent.get("wpos", _grid_to_world(gp))
					var to_pl: Vector2 = (pw_p - ew_p).normalized()
					if to_pl.length_squared() < 0.01:
						to_pl = -realtime.aim_dir
					target_ent["grapple_whip_timer"] = 0.65
					target_ent["grapple_origin_w"] = pw_p
					target_ent["grapple_whip_done"] = false
					target_ent["launch_source"] = "GRAPPLE"
					realtime.apply_impulse(target_ent, to_pl * 545.0, 4)
					sfx.play("wind", -6.0, 1.25)
					_spawn_popup(gp, "⛓ YANKED!", Color("#38bdf8"))
				else:
					var pull_d := Vector2i(-signi(diff.x), 0) if absi(diff.x) >= absi(diff.y) else Vector2i(0, -signi(diff.y))
					_slide_entity(target_ent, pull_d, 3)
			# 3) GRAPPLING HOOK ZIP: Aiming at an Immovable Pillar, Anvil, Statue, Pylon, or Wall zips YOU across chasms!
			elif (not target_ent.is_empty() and _is_immovable(target_ent)) or walls.has(gp) or (doors.has(gp) and not bool(doors[gp].get("open", false))):
				var best_land := Vector2i(-1, -1)
				var best_d2: float = 999999.0
				var pw_z: Vector2 = player_ent.get("wpos", _grid_to_world(pp))
				for d_z in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
					var cand: Vector2i = gp + d_z
					if cand == pp or walls.has(cand) or chasms.has(cand):
						continue
					if doors.has(cand) and not bool(doors[cand].get("open", false)):
						continue
					if not _get_entity_at(cand).is_empty():
						continue
					var d2: float = _grid_to_world(cand).distance_squared_to(pw_z)
					if d2 < best_d2:
						best_d2 = d2
						best_land = cand
				if best_land != Vector2i(-1, -1):
					combo.register_link("GRAPPLE ZIP")
					_spawn_beam_vfx([pp, gp], Color("#7dd3fc"))
					var old_pe: int = _get_elev(pp)
					var new_pe: int = _get_elev(best_land)
					player_ent["pos"] = best_land
					var land_w: Vector2 = _grid_to_world(best_land)
					player_ent["wpos"] = land_w
					player_ent["vel"] = Vector2.ZERO
					if realtime_mode and realtime != null:
						realtime.iframe_timer = maxf(realtime.iframe_timer, 0.25)
					_tween_entity_pos(player_ent, old_pe, new_pe)
					sfx.play("wind", -5.0, 1.35)
					_spawn_popup(best_land, "⛓ GRAPPLE ZIP!", Color("#7dd3fc"))
					_check_trap_trigger(best_land, player_ent)
					_recompute_fov_and_minimap()
				else:
					_spawn_popup(gp, "⛔ NO LANDING!", Color("#94a3b8"))
			else:
				_log("Kinetic Grapple: Target a Foe/Prop to yank, a Pillar/Anvil/Wall to zip across chasms, or a Chandelier winch!")
		"FREEZE_LINE":
			combo.register_link("GLACIAL RUNWAY")
			var cold_pow: int = -2 if int(player_ent.get("arc", 3)) >= 5 else -1
			var line_tiles: Array[Vector2i] = []
			if realtime_mode and realtime != null and realtime.aim_dir.length_squared() > 0.01:
				var fdir: Vector2 = realtime.aim_dir.normalized()
				var start_w: Vector2 = _grid_to_world(gp)
				var seen_f: Dictionary = {}
				for si in range(28):
					var sample_w: Vector2 = start_w + fdir * (float(si) * 14.0)
					var tp: Vector2i = Vector2i(int(floor(sample_w.x / float(TILE_SIZE))), int(floor(sample_w.y / float(TILE_SIZE))))
					if tp.x < 0 or tp.y < 0 or tp.x >= map_w or tp.y >= map_h:
						break
					if walls.has(tp):
						if destruct != null:
							destruct.damage_wall_at(tp, 6, "COLD", Vector2i(signi(int(round(fdir.x))), signi(int(round(fdir.y)))), true)
						break
					if doors.has(tp) and not bool(doors[tp].get("open", false)):
						if destruct != null:
							destruct.damage_door_at(tp, 6, "COLD")
						break
					if not seen_f.has(tp):
						seen_f[tp] = true
						line_tiles.append(tp)
						if line_tiles.size() >= 5:
							break
			else:
				var ldir := Vector2i(signi(diff.x), 0) if absi(diff.x) >= absi(diff.y) else Vector2i(0, signi(diff.y))
				if ldir == Vector2i.ZERO: ldir = Vector2i(1, 0)
				for step_i in range(5):
					var tp: Vector2i = gp + ldir * step_i
					if walls.has(tp):
						if destruct != null:
							destruct.damage_wall_at(tp, 6, "COLD", ldir, true)
						break
					if doors.has(tp) and not bool(doors[tp].get("open", false)):
						if destruct != null:
							destruct.damage_door_at(tp, 6, "COLD", ldir)
						break
					line_tiles.append(tp)
			var touched: Array[Vector2i] = []
			var steam_cnt: int = 0
			for tp in line_tiles:
				if not chasms.has(tp):
					var before_s: String = str(surfaces.get(tp, ""))
					var had_wf: bool = wet_film.has(tp)
					_apply_thermal_to_tile(tp, cold_pow, false)
					if had_wf and str(surfaces.get(tp, "")) == "":
						wet_film.erase(tp)
						elemental.sync_film_visual(tp)
						surfaces[tp] = "ICE"
					if str(surfaces.get(tp, "")) == "ICE":
						if before_s == "WET" or had_wf:
							rime_ice_timers.erase(tp) # Wet-frozen Deep Brittle Ice persists!
						elif before_s == "":
							rime_ice_timers[tp] = 4.0 # Bare dry stone forms a brief transient Rime Skidway!
						var fe_t: Dictionary = _get_entity_at(tp)
						if not fe_t.is_empty() and fe_t.get("kind") == "MONSTER" and (before_s == "WET" or had_wf):
							fe_t["brittle_turns"] = maxi(int(fe_t.get("brittle_turns", 0)), 5)
							_spawn_popup(tp, "❄ DEEP BRITTLE!", Color("#67e8f9"))
						elif not fe_t.is_empty() and fe_t.get("kind") == "PROP" and destruct != null:
							if int(fe_t.get("heat_stacks", 0)) > 0:
								destruct.damage_prop(fe_t, 6, "COLD")
					if destruct != null and destruct.clutter_by_tile.has(tp):
						var cl_t: Dictionary = destruct.get_living_clutter_at(tp)
						if not cl_t.is_empty() and int(cl_t.get("heat", 0)) > 0:
							destruct.damage_clutter_at(tp, 6, "COLD")
					if str(surfaces.get(tp, "")) == "STEAM" and before_s != "STEAM":
						steam_cnt += 1
					touched.append(tp)
			for tp in touched:
				if surfaces.has(tp):
					_set_surface(tp, str(surfaces[tp]))
					_refresh_surface_neighbors(tp)
			if steam_cnt > 0:
				sfx.play_steam(steam_cnt)
			else:
				sfx.play("ice")
			_spawn_popup(gp, "❄ FLASH FREEZE (-2)" if cold_pow <= -2 else "❄ GLACIAL RUNWAY", Color("#7dd3fc"))
			_react_nearby_wall_sconces(gp, "CHILL")
		"COAT_OIL", "COAT_WET":
			var splash_gp: Vector2i = _resolve_wall_splash_tile(pp, gp, true)
			var s_kind: String = "OIL" if kkind == "COAT_OIL" else "WET"
			var arc_flow: int = (1 if int(player_ent.get("arc", 3)) >= 4 else 0) + (1 if (s_kind == "OIL" and (_has_passive("PYRO_ALCHEMIST") or _has_relic("RELIC_NAPALM_PITCH"))) else 0)
			combo.register_link("OIL DELUGE" if s_kind == "OIL" else "TIDEPOOL FLOOD")
			var painted: Array[Vector2i] = []
			var quenched_cnt: int = 0
			var oil_ignite_seed := Vector2i(-1, -1)
			var splash_elev: int = _get_elev(splash_gp)
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var tp := splash_gp + Vector2i(dx, dy)
					if walls.has(tp):
						if s_kind == "WET" and destruct != null and destruct.wall_state.has(tp) and int(destruct.wall_state[tp].get("heat", 0)) > 0:
							destruct.damage_wall_at(tp, 6, "COLD", Vector2i(signi(dx), signi(dy)))
						continue
					if chasms.has(tp):
						continue
					if doors.has(tp) and not bool(doors[tp].get("open", false)):
						if s_kind == "WET" and destruct != null and destruct.door_state.has(tp) and int(destruct.door_state[tp].get("heat", 0)) > 0:
							destruct.damage_door_at(tp, 6, "COLD", Vector2i(signi(dx), signi(dy)))
						continue
					# Liquids obey gravity: casting Tidepool/Oil on a lower floor NEVER splashes up a cliff wall!
					if _get_elev(tp) > splash_elev:
						continue
					var cur_s: String = str(surfaces.get(tp, ""))
					if cur_s == "ICE":
						continue # Solid Ice acts as a frozen barrier; melt it first!
					var ent_tp := _get_entity_at(tp)
					if s_kind == "WET" and not ent_tp.is_empty() and ent_tp.get("kind") == "PROP" and int(ent_tp.get("heat_stacks", 0)) > 0 and destruct != null:
						destruct.damage_prop(ent_tp, 6, "COLD")
					var is_lit_bz: bool = (not ent_tp.is_empty() and str(ent_tp.get("prop_kind", "")) == "BRAZIER")
					var is_burn_cask: bool = (not ent_tp.is_empty() and str(ent_tp.get("prop_kind", "")) == "OIL_CASK" and int(ent_tp.get("fuse_turns", 0)) > 0)

					if s_kind == "WET":
						if is_lit_bz:
							_snuff_brazier_silent(ent_tp)
							combo.register_link("QUENCHED BRAZIER")
							surfaces[tp] = "STEAM"
							steam_timers[tp] = 4
							burn_timers.erase(tp)
							burn_fuel_timers.erase(tp)
							liquid_volume.erase(tp)
							quenched_cnt += 1
							_spawn_popup(tp, "☁ BRAZIER QUENCHED!", Color("#e2e8f0"))
							painted.append(tp)
							continue
						if cur_s == "BURNING":
							surfaces[tp] = "STEAM"
							steam_timers[tp] = 4
							burn_timers.erase(tp)
							burn_fuel_timers.erase(tp)
							liquid_volume.erase(tp)
							quenched_cnt += 1
							if _has_relic("RELIC_SCALDING_STEAM") and not ent_tp.is_empty() and ent_tp["kind"] == "MONSTER":
								_damage_entity(ent_tp, 4, Color("#e2e8f0"), "☁ SCALD -4")
							painted.append(tp)
							continue
						if is_burn_cask:
							_quench_oil_cask_fuse(ent_tp)
						# Water slips UNDERNEATH lighter Oil — lifting Oil directly onto floating oil_slick!
						if cur_s == "OIL":
							var prev_o_vol: int = maxi(1, int(liquid_volume.get(tp, 1)))
							oil_slick[tp] = int(oil_slick.get(tp, 0)) + prev_o_vol
							oil_film.erase(tp)
							liquid_volume.erase(tp)
							if is_lit_bz or is_burn_cask:
								oil_ignite_seed = tp
					else:
						# OIL poured onto BURNING ground, Burning Oil-on-Water, Lit Brazier, or burning barrel immediately ignites!
						if cur_s == "BURNING" or burning_oil_water.has(tp) or is_lit_bz or is_burn_cask:
							oil_ignite_seed = tp
						# OIL poured onto WET floats directly on top of the Water (oil_slick)!
						elif cur_s == "WET":
							var is_c_o: bool = (dx == 0 and dy == 0)
							var is_card_o: bool = (absi(dx) + absi(dy) == 1)
							var add_o_w: int = (3 if is_c_o else 2) + (arc_flow if (is_c_o or is_card_o) else 0)
							oil_slick[tp] = int(oil_slick.get(tp, 0)) + add_o_w
							oil_film.erase(tp)
							painted.append(tp)
							continue

					# Finite conserved budget: center=3, ring=2 (+1 on center/cardinals with high ARC or Pyro/Napalm)
					var is_center: bool = (dx == 0 and dy == 0)
					var is_cardinal: bool = (absi(dx) + absi(dy) == 1)
					var add_vol: int = (3 if is_center else 2) + (arc_flow if (is_center or is_cardinal) else 0)
					var prev_vol: int = int(liquid_volume.get(tp, 0)) if str(surfaces.get(tp, "")) == s_kind else 0
					surfaces[tp] = s_kind
					liquid_volume[tp] = prev_vol + add_vol
					if s_kind == "WET":
						var float_thresh: int = 3 if _get_elev(tp) <= 0 else 4
						if int(liquid_volume[tp]) >= float_thresh:
							if not ent_tp.is_empty() and str(ent_tp.get("prop_kind", "")) == "OIL_CASK" and not bool(ent_tp.get("floating", false)):
								ent_tp["floating"] = true
								if ent_tp.get("prop_rig3d") != null and is_instance_valid(ent_tp["prop_rig3d"]):
									ent_tp["prop_rig3d"].set_floating(true)
								combo.register_link("BUOYANT BARREL")
								_spawn_water_splash(_grid_to_world(tp) + Vector2(0.0, 12.0 + _elev_y_offset(_get_elev(tp))), true)
								_spawn_popup(tp, "🌊 BARREL FLOATING!", Color("#7dd3fc"))
								_log("🌊 Deep Water lifted the Wooden Oil Cask — it now floats & rides water currents!")
					painted.append(tp)

			for tp in painted:
				if surfaces.has(tp):
					_set_surface(tp, str(surfaces[tp]))
					_refresh_surface_neighbors(tp)
				if s_kind == "OIL":
					var oil_e := _get_entity_at(tp)
					if not oil_e.is_empty() and str(oil_e.get("prop_kind", "")) == "OIL_CASK":
						_sync_cask_buoyancy(oil_e)

			# WATER WAVE PUSH: Casting Tidepool beside a floating Wooden Barrel pushes it 1 tile away (never uphill, conserves water!)
			if s_kind == "WET":
				var pushed_casks: Dictionary = {}
				for tp in painted:
					if tp == splash_gp:
						continue
					var wave_e := _get_entity_at(tp)
					if not wave_e.is_empty() and str(wave_e.get("prop_kind", "")) == "OIL_CASK" and bool(wave_e.get("floating", false)) and str(surfaces.get(tp, "")) == "WET" and not pushed_casks.has(wave_e["id"]):
						var wd: Vector2i = tp - splash_gp
						var push_d := Vector2i(signi(wd.x), 0) if absi(wd.x) >= absi(wd.y) else Vector2i(0, signi(wd.y))
						if push_d != Vector2i.ZERO:
							pushed_casks[wave_e["id"]] = true
							var dest_w: Vector2i = tp + push_d
							if dest_w.x < 0 or dest_w.y < 0 or dest_w.x >= map_w or dest_w.y >= map_h:
								continue
							if chasms.has(dest_w):
								# Swept off the lip into an Abyssal Chasm (consistent with _simulate_gravity_liquids!)
								if int(liquid_volume.get(tp, 1)) >= 2:
									liquid_volume[tp] = int(liquid_volume[tp]) - 1
									_sync_surface_visual(tp)
									_refresh_surface_neighbors(tp)
									_spawn_waterfall_fx(tp, dest_w, "WET", 1, 1, true)
								var ch_old_e: int = _get_elev(tp)
								wave_e["pos"] = dest_w
								_tween_entity_pos(wave_e, ch_old_e, 0)
								combo.register_link("WATERFALL CHASM SWEEP")
								_damage_entity(wave_e, 999, Color("#c084fc"), "🌊 SWEPT INTO CHASM!")
								continue
							var dest_occ := _get_entity_at(dest_w)
							if not dest_occ.is_empty() and str(dest_occ.get("prop_kind", "")) == "BRAZIER":
								_ignite_oil_cask_fuse(wave_e)
							elif not walls.has(dest_w) and not (doors.has(dest_w) and not bool(doors[dest_w].get("open", false))) and dest_occ.is_empty() and _get_elev(dest_w) <= _get_elev(tp):
								var old_we: int = _get_elev(tp)
								var new_we: int = _get_elev(dest_w)
								var wave_drop: bool = (old_we > new_we)
								var carried_water: bool = false
								# Carry 1 unit of water with the splash wave instead of conjuring water!
								# If wave_drop will immediately shatter & fill a walled 1x1 dead-end alcove with Oil,
								# keep the water unit conserved on tp so zero liquid mass is ever lost!
								var dest_s: String = str(surfaces.get(dest_w, ""))
								var prev_dw: int = int(liquid_volume.get(dest_w, 0)) if dest_s == "WET" else 0
								var can_carry_w: bool = (dest_s == "" or dest_s == "WET" or dest_s == "STEAM" or dest_s == "SMOKE") and int(liquid_volume.get(tp, 1)) >= 2
								var will_cushion: bool = (dest_s == "WET" and (prev_dw + (1 if can_carry_w else 0)) >= 2)
								var allow_carry: bool = can_carry_w
								if allow_carry and wave_drop and not will_cushion:
									var has_escape: bool = false
									for ed in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
										var ep_c: Vector2i = dest_w + ed
										if ep_c.x < 0 or ep_c.y < 0 or ep_c.x >= map_w or ep_c.y >= map_h:
											continue
										if walls.has(ep_c):
											continue
										if doors.has(ep_c) and not bool(doors[ep_c].get("open", false)):
											continue
										if chasms.has(ep_c) or _get_elev(ep_c) <= new_we:
											has_escape = true
											break
									if not has_escape:
										allow_carry = false
								if allow_carry:
									liquid_volume[tp] = int(liquid_volume[tp]) - 1
									surfaces[dest_w] = "WET"
									liquid_volume[dest_w] = prev_dw + 1
									_set_surface(dest_w, "WET")
									_sync_surface_visual(tp)
									_refresh_surface_neighbors(dest_w)
									_refresh_surface_neighbors(tp)
									carried_water = true
								if wave_drop and carried_water:
									_spawn_waterfall_fx(tp, dest_w, "WET", 1, 1, false)
								wave_e["pos"] = dest_w
								_tween_entity_pos(wave_e, old_we, new_we)
								var dest_deep: bool = (str(surfaces.get(dest_w, "")) == "WET" and int(liquid_volume.get(dest_w, 0)) >= 2)
								_spawn_water_splash(_grid_to_world(dest_w) + Vector2(0.0, 12.0 + _elev_y_offset(new_we)), wave_drop, true)
								if wave_drop and not dest_deep:
									# Swept over a dry drop onto hard stone — ruptures into Oil!
									combo.register_link("WATERFALL RUPTURE")
									_rupture_oil_cask_at(wave_e, dest_w, false)
									continue
								_spawn_popup(dest_w, "🌊 WAVE DRIFT!", Color("#7dd3fc"))
								if str(surfaces.get(dest_w, "")) == "BURNING":
									_ignite_oil_cask_fuse(wave_e)
								else:
									for bd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
										var adj_b := _get_entity_at(dest_w + bd)
										if not adj_b.is_empty() and str(adj_b.get("prop_kind", "")) == "BRAZIER":
											_ignite_oil_cask_fuse(wave_e)
											break
								_sync_cask_buoyancy(wave_e)
			if oil_ignite_seed != Vector2i(-1, -1):
				combo.register_link("OIL FLASH IGNITION")
				_ignite_connected_oil(oil_ignite_seed, 13)
			elif quenched_cnt > 0:
				sfx.play_steam(quenched_cnt)
			else:
				sfx.play("splash" if s_kind == "WET" else "oil", -9.0)
			# RIPTIDE SURGE (Real-Time): Directional hydraulic wave sweeps loose Casks & light/medium foes along aim!
			if s_kind == "WET" and realtime_mode and realtime != null:
				var surge_dir: Vector2 = realtime.aim_dir.normalized() if realtime.aim_dir.length_squared() > 0.01 else Vector2.RIGHT
				var surge_w: Vector2 = _grid_to_world(splash_gp)
				var surged_cnt: int = 0
				for re_w in entities.duplicate():
					if re_w == player_ent or int(re_w.get("hp", 0)) <= 0 or _is_immovable(re_w):
						continue
					var ew_w: Vector2 = re_w.get("wpos", _grid_to_world(re_w["pos"]))
					if ew_w.distance_to(surge_w) > 106.0:
						continue
					if _get_elev(re_w["pos"]) > splash_elev:
						continue
					if realtime.get_entity_mass(re_w) <= 1.8 or str(re_w.get("prop_kind", "")) == "OIL_CASK":
						realtime.apply_impulse(re_w, surge_dir * 255.0, 3)
						surged_cnt += 1
				if surged_cnt > 0:
					combo.register_link("RIPTIDE SURGE")
			_spawn_popup(splash_gp, "🛢 OIL FLOOD!" if s_kind == "OIL" else "💧 RIPTIDE SURGE!", Color("#a855f7") if s_kind == "OIL" else Color("#38bdf8"))
		"IGNITE_TILE":
			if walls.has(gp) and destruct != null:
				destruct.damage_wall_at(gp, 7, "FIRE", Vector2i(signi(gp.x - pp.x), signi(gp.y - pp.y)))
			var ig_gp: Vector2i = _resolve_wall_splash_tile(pp, gp)
			if walls.has(ig_gp) or chasms.has(ig_gp):
				_log("Spark Snap scorched the stone!")
				return
			var ig_ent := _get_entity_at(ig_gp)
			combo.register_link("SPARK SNAP")
			_spawn_beam_vfx([pp, ig_gp], Color("#fde047"))
			var ch_sp_ig: Dictionary = arch.find_chandelier_at_winch(ig_gp)
			if ch_sp_ig.is_empty():
				ch_sp_ig = arch.find_chandelier_at_drop(ig_gp)
			if not ch_sp_ig.is_empty():
				arch.drop_chandelier(ch_sp_ig, "SPARK")
				return
			var ig_surf: String = str(surfaces.get(ig_gp, ""))
			if not ig_ent.is_empty() and str(ig_ent.get("prop_kind", "")) == "SNUFFED_BRAZIER":
				_relight_brazier(ig_ent)
			elif air_gases.has(ig_gp):
				# Air-layer EXPLOSIVE_GAS floats above floor liquids — Spark Snap always detonates it!
				_detonate_explosive_gas(ig_gp, 12)
			elif ig_surf == "OIL" or oil_slick.has(ig_gp) or oil_film.has(ig_gp):
				# Floating Oil-on-Water & thin Oil Residue Films ignite just like Oil!
				_ignite_connected_oil(ig_gp, 13)
			elif ig_surf == "ICE":
				# EMERGENT COMBO: Spark Snap on Ice melts it into flowing Refractive Water!
				_melt_ice_patch(ig_gp)
			elif ig_surf == "" and wet_film.has(ig_gp):
				wet_film.erase(ig_gp)
				elemental.sync_film_visual(ig_gp)
				sfx.play_steam(1)
				_spawn_hit_sparks(ig_gp, Color("#e2e8f0"), 6)
				_spawn_popup(ig_gp, "☁ FILM EVAPORATED!", Color("#e2e8f0"))
			elif ig_surf == "WET":
				# Physically accurate thermodynamics: +2 Heat evaporates Water to Steam; +1 Spark sizzles (never sets water on fire!)
				var heat_pow: int = 2 if int(player_ent.get("arc", 3)) >= 5 else 1
				if heat_pow >= 2:
					_apply_thermal_to_tile(ig_gp, 2, true)
				else:
					sfx.play_steam(1)
					_spawn_hit_sparks(ig_gp, Color("#e2e8f0"), 8)
					var wv_ig: int = int(liquid_volume.get(ig_gp, 1))
					if wv_ig <= 1:
						# Shallow film evaporates into a wisp of Steam!
						surfaces[ig_gp] = "STEAM"
						steam_timers[ig_gp] = 3
						liquid_volume.erase(ig_gp)
						_set_surface(ig_gp, "STEAM")
						_refresh_surface_neighbors(ig_gp)
						_spawn_popup(ig_gp, "☁ EVAPORATED!", Color("#e2e8f0"))
					else:
						liquid_volume[ig_gp] = wv_ig - 1
						_wake_dormant_fluid(ig_gp)
						_sync_surface_visual(ig_gp)
						_spawn_popup(ig_gp, "💨 SIZZLE!", Color("#cbd5e1"))
						_log("💨 Spark sizzled on standing Water (needs ARC 5+ or Storm Amplifier to flash-boil deep pools)!")
					if not ig_ent.is_empty() and str(ig_ent.get("prop_kind", "")) == "OIL_CASK":
						_sync_cask_buoyancy(ig_ent)
			elif ig_surf == "OIL":
				_ignite_connected_oil(ig_gp, 13)
			elif not ig_ent.is_empty() and str(ig_ent.get("prop_kind", "")) == "OIL_CASK":
				_detonate_oil_cask(ig_ent, 1, 13)
			elif not ig_ent.is_empty() and str(ig_ent.get("prop_kind", "")) == "BRAZIER":
				_trigger_fire_explosion(ig_gp, 1, 13)
			elif doors.has(ig_gp) and not bool(doors[ig_gp].get("open", false)) and str(doors[ig_gp].get("material", "")) == "IRON":
				sfx.play_at("iron_wall_clank", _grid_to_world(ig_gp), -7.5)
				_spawn_hit_sparks(ig_gp, Color("#fb923c"), 8)
				if destruct != null:
					destruct.damage_door_at(ig_gp, 8, "FIRE")
				else:
					_spawn_popup(ig_gp, "🛡 IRON DOOR!", Color("#94a3b8"))
			else:
				sfx.play("fire", -10.0)
				_set_surface(ig_gp, "BURNING")
				if destruct != null:
					destruct.damage_clutter_at(ig_gp, 8, "FIRE")
				if doors.has(ig_gp) and str(doors[ig_gp].get("material", "")) == "WOOD" and not bool(doors[ig_gp].get("open", false)):
					burn_fuel_timers[ig_gp] = 2
					combo.register_link("WOOD DOOR LIT")
					_spawn_popup(ig_gp, "🔥 DOOR BURNING!", Color("#fb923c"))
				elif is_flammable_carpet_at(ig_gp):
					burn_fuel_timers[ig_gp] = 3
					combo.register_link("CARPET FUSE")
					_spawn_popup(ig_gp, "🔥 CARPET LIT!", Color("#fb923c"))
				elif wooden_bridges.has(ig_gp):
					if not (living != null and living.has_managed_bridge_tile(ig_gp)):
						arch.damage_or_collapse_bridge(ig_gp, "FIRE", false)
				if not ig_ent.is_empty() and ig_ent["kind"] == "MONSTER":
					_damage_entity(ig_ent, 5, Color("#fb923c"), "🔥 -5")
				elif not ig_ent.is_empty() and ig_ent["kind"] == "PROP" and destruct != null:
					destruct.damage_prop(ig_ent, 8, "FIRE")
			_react_nearby_wall_sconces(ig_gp, "FLARE")
		"CONJURE_PRISM":
			if not walls.has(gp) and not chasms.has(gp) and target_ent.is_empty():
				_conjure_uid += 1
				combo.register_link("CONJURE PRISM")
				var ori_c: String = "NE"
				if realtime_mode and realtime != null:
					var ad_c: Vector2 = realtime.aim_dir
					ori_c = "NW" if (ad_c.x * ad_c.y < 0.0) else "NE"
				var p_spec: Dictionary = DungeonGen._make_prism("prism_conj_%d_%d" % [turn_num, _conjure_uid], gp)
				p_spec["orientation"] = ori_c
				p_spec["player_deployed_prism"] = true
				p_spec["deploy_grace"] = 0.80
				var spawned_p: Dictionary = _spawn_entity(p_spec)
				if realtime_mode and realtime != null:
					realtime.init_entity(spawned_p)
				sfx.play("prism")
				_spawn_popup(gp, "◇ POCKET PRISM (%s)!" % ori_c, Color("#38bdf8"))
			else:
				_log("Choose an empty floor tile to conjure a 90° Arcane Prism!")
		"BEAM_LIGHTNING":
			var bdir := Vector2i(signi(diff.x), 0) if absi(diff.x) >= absi(diff.y) else Vector2i(0, signi(diff.y))
			if bdir == Vector2i.ZERO: bdir = Vector2i(1, 0)
			var closed_d: Dictionary = _get_closed_doors_dict()
			var trace: Dictionary = SpellStack.trace_beam(pp, bdir, 16, walls, entities, closed_d)
			var bpath: Array = trace["path"]
			_spawn_beam_vfx(bpath, Color("#38bdf8"))
			sfx.play("prism")
			if bool(trace["bounced"]):
				combo.register_link("90° PRISM SNIPE")
			# Conduct through ALL distinct WET pools (and active waterfalls!) touched along the beam!
			var conducted_set: Dictionary = {}
			var discharged_anvils: Dictionary = {}
			for tp in bpath:
				var ch_b: Dictionary = arch.find_chandelier_at_winch(tp)
				if ch_b.is_empty():
					ch_b = arch.find_chandelier_at_drop(tp)
				if not ch_b.is_empty():
					arch.drop_chandelier(ch_b, "BEAM")
				if air_gases.has(tp):
					_detonate_explosive_gas(tp, 12)
				if is_tile_conductive_surface(tp) and not conducted_set.has(tp):
					_trigger_wet_conduction(tp, 7, conducted_set, discharged_anvils)
			# If a Prism-bounced Lightning beam loops back into YOUR OWN tile — zap yourself!
			if bool(trace["bounced"]):
				for bi in range(1, bpath.size()):
					if bpath[bi] == pp:
						_play_electrocute_fx(player_ent, 2)
						_damage_player_hazard(6, Color("#38bdf8"), "⚡ SELF-ZAP -%d!", false, bool(realtime_mode))
						_log("⚡ Oops! Your Prism bounced Lightning straight back into you!")
						break
			var hit_door_p: Vector2i = trace.get("hit_door", Vector2i(-1, -1))
			if hit_door_p != Vector2i(-1, -1) and doors.has(hit_door_p):
				if str(doors[hit_door_p].get("material", "WOOD")) == "IRON":
					# Conductive Iron Door arcs electricity to adjacent tiles & water on the far side!
					combo.register_link("IRON DOOR ARC")
					_spawn_popup(hit_door_p, "⚡ IRON DOOR CONDUCTS!", Color("#38bdf8"))
					var hd_w: Vector2 = _grid_to_world(hit_door_p) + Vector2(0.0, _elev_y_offset(_get_elev(hit_door_p)) - 12.0)
					_spawn_prism_starburst(hd_w, Color("#38bdf8"))
					for dd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var ap: Vector2i = hit_door_p + dd
						var ap_w: Vector2 = _grid_to_world(ap) + Vector2(0.0, _elev_y_offset(_get_elev(ap)) - 6.0)
						var dln := _make_lightning_line(_build_fractal_bolt(hd_w, ap_w, 3, 8.0), 10.0, Color("#38bdf8"), 1.45)
						fx_layer.add_child(dln)
						var dtw := create_tween()
						dtw.tween_method(func(v: float):
							if is_instance_valid(dln) and dln.material is ShaderMaterial:
								(dln.material as ShaderMaterial).set_shader_parameter("life", v)
						, 1.0, 0.0, 0.30).set_ease(Tween.EASE_IN)
						dtw.tween_callback(dln.queue_free)
						_spawn_hit_sparks(ap, Color("#7dd3fc"), 6)
						if is_tile_conductive_surface(ap) and not conducted_set.has(ap):
							_trigger_wet_conduction(ap, 7, conducted_set, discharged_anvils)
						var av := _get_entity_at(ap)
						if not av.is_empty() and av["kind"] == "MONSTER":
							_play_electrocute_fx(av, 1)
							_damage_entity(av, 6, Color("#38bdf8"), "⚡ DOOR ARC -6")
					if destruct != null:
						destruct.damage_door_at(hit_door_p, 8, "LIGHTNING", bdir)
				else:
					_spawn_hit_sparks(hit_door_p, Color("#fbbf24"), 8)
					if destruct != null:
						destruct.damage_door_at(hit_door_p, 7, "LIGHTNING", bdir)
					else:
						_spawn_popup(hit_door_p, "⚡ DOOR BLOCKED BEAM", Color("#94a3b8"))
			var hit_wall_p: Vector2i = trace.get("hit_wall", Vector2i(-1, -1))
			if hit_wall_p != Vector2i(-1, -1):
				if wall_hazards.has(hit_wall_p) and not bool(wall_hazards[hit_wall_p].get("ruptured", false)):
					_rupture_wall_hazard(hit_wall_p)
				if destruct != null:
					destruct.damage_wall_at(hit_wall_p, 6, "LIGHTNING", bdir, true)
			if destruct != null:
				for tp_cl in bpath:
					destruct.damage_clutter_at(tp_cl, 6, "LIGHTNING", bdir)
			var hits: Array = trace["hits"]
			if hits.size() > 0:
				var he: Dictionary = hits[0]
				var hpk: String = str(he.get("prop_kind", ""))
				if hpk == "OIL_CASK":
					combo.register_link("CASK DETONATION")
					_detonate_oil_cask(he, 1, 14)
				elif hpk == "ARC_PYLON":
					_activate_arc_pylon(he)
					if destruct != null:
						destruct.damage_prop(he, 5, "LIGHTNING", bdir)
				elif hpk == "FORGE_ANVIL":
					_trigger_anvil_discharge(he, 8, conducted_set, discharged_anvils)
					if destruct != null:
						destruct.damage_prop(he, 6, "LIGHTNING", bdir)
				elif hpk == "CRUMBLING_PILLAR":
					_damage_entity(he, 7, Color("#38bdf8"), "⚡ FRACTURE -7")
				elif hpk in ["BOULDER", "STATUE", "SHRINE", "CROWN"]:
					# Non-conductive solid stone / relic resists most arc voltage while still taking tiny fracture chips!
					_spawn_hit_sparks(he["pos"], Color("#7dd3fc"), 10)
					if destruct != null:
						destruct.damage_prop(he, 4, "LIGHTNING", bdir)
					else:
						_spawn_popup(he["pos"], "⚡ INSULATED!", Color("#94a3b8"))
				else:
					var arc_bonus: int = int(int(player_ent.get("arc", 3)) / 2)
					var prism_lens_b: int = 5 if (bool(trace["bounced"]) and _has_relic("RELIC_PRISM_LENS")) else 0
					var tesla_b: int = 4 if _has_relic("RELIC_TESLA_COIL") else 0
					var metal_b: int = 4 if bool(he.get("metal_conductor", false)) else 0
					var dmg_l: int = (9 if bool(trace["bounced"]) else 6) + arc_bonus + prism_lens_b + tesla_b + metal_b
					_play_electrocute_fx(he, 2 if (bool(trace["bounced"]) or metal_b > 0) else 1)
					_damage_entity(he, dmg_l, Color("#38bdf8"), ("⚡ METAL ARC -%d" if metal_b > 0 else "⚡ -%d") % dmg_l)
					if metal_b > 0:
						conducted_set[he["pos"]] = true
						for cd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
							var adj_c: Vector2i = he["pos"] + cd
							if not conducted_set.has(adj_c):
								_trigger_wet_conduction(adj_c, 7, conducted_set, discharged_anvils)
					if bool(trace["bounced"]) and _has_relic("RELIC_PRISM_LENS"):
						ability_cooldowns.erase("elem_elec")
						_spawn_popup(pp, "◇ PRISM RESET!", Color("#7dd3fc"))
		"PHASE_SWAP":
			if not target_ent.is_empty() and target_ent != player_ent:
				if _is_immovable(target_ent):
					_spawn_popup(gp, "⛔ IMMOVABLE!", Color("#94a3b8"))
					_log("⛔ %s is anchored and cannot be Phase-Swapped!" % target_ent["name"])
				elif int(target_ent.get("size_tiles", 1)) > 1:
					_spawn_popup(gp, "⛔ TOO MASSIVE!", Color("#94a3b8"))
					_log("⛔ %s is too massive to Phase-Swap into a 1×1 tile!" % target_ent["name"])
				else:
					combo.register_link("PHASE SWAP")
					var tp_old: Vector2i = target_ent["pos"]
					var e_pp: int = _get_elev(pp)
					var e_tp: int = _get_elev(tp_old)
					var p_w_old: Vector2 = player_ent.get("wpos", _grid_to_world(pp))
					var t_w_old: Vector2 = target_ent.get("wpos", _grid_to_world(tp_old))
					var p_vel_old: Vector2 = player_ent.get("vel", Vector2.ZERO)
					var t_vel_old: Vector2 = target_ent.get("vel", Vector2.ZERO)
					target_ent["pos"] = pp
					player_ent["pos"] = tp_old
					target_ent["wpos"] = p_w_old
					player_ent["wpos"] = t_w_old
					target_ent["vel"] = p_vel_old
					player_ent["vel"] = t_vel_old * 0.45
					_sync_cask_buoyancy(target_ent)
					if realtime_mode and realtime != null:
						realtime.iframe_timer = maxf(realtime.iframe_timer, 0.22)
						if is_instance_valid(target_ent.get("node")):
							(target_ent["node"] as Node2D).position = p_w_old + Vector2(0.0, _elev_y_offset(e_pp))
						if is_instance_valid(player_ent.get("node")):
							(player_ent["node"] as Node2D).position = t_w_old + Vector2(0.0, _elev_y_offset(e_tp))
					else:
						_tween_entity_pos(target_ent, e_tp, e_pp)
						_tween_entity_pos(player_ent, e_pp, e_tp)
					cam.position = t_w_old
					_spawn_beam_vfx([pp, tp_old], Color("#e879f9"))
					if sfx != null and unwinding_stack:
						sfx.play_cue("spell_phase_swap", t_w_old, {"spatial": true, "bus": &"Hero_Combat"})
					_spawn_popup(tp_old, "⇄ PHASE SWAP!", Color("#e879f9"))
					_check_trap_trigger(tp_old, player_ent)
					_check_trap_trigger(pp, target_ent)
					if realtime_mode and realtime != null and realtime.apex != null and realtime.apex.nyx != null:
						realtime.apex.nyx.on_phase_swap()
					_recompute_fov_and_minimap()
		"RADIAL_PUSH":
			begin_sim_batch()
			combo.register_link("SEISMIC STOMP")
			_spawn_hit_sparks(gp, Color("#fb923c"), 18)
			_spawn_shockwave(gp, 165.0, Color(1.0, 0.76, 0.34, 0.46), 0.018)
			sfx.play("boom", -8.5)
			shake_strength = maxf(shake_strength, 6.2)
			queue_noise_alert(gp, 9.0)
			if weak_ledges.has(gp):
				_collapse_weak_ledge(gp)
			if wooden_bridges.has(gp):
				if living != null and living.is_active_foundry():
					living.on_boulder_or_heavy_hit_tile(gp)
				else:
					arch.damage_or_collapse_bridge(gp, "BOULDER", true)
			var all_8: Array[Vector2i] = [
				Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
				Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
			]
			for d in all_8:
				var np: Vector2i = gp + d
				if str(walls.get(np, "")) == "CRACKED_WALL":
					_breach_cracked_wall(np)
				elif wall_hazards.has(np) and not bool(wall_hazards[np].get("ruptured", false)):
					_rupture_wall_hazard(np)
				if weak_ledges.has(np):
					_collapse_weak_ledge(np)
				if wooden_bridges.has(np):
					if not (living != null and living.is_active_foundry()):
						arch.damage_or_collapse_bridge(np, "BOULDER", false)
				# Shatter adjacent Ice tiles & slosh puddles outward in a radial ripple!
				var ns_st: String = str(surfaces.get(np, ""))
				if ns_st == "ICE":
					surfaces.erase(np)
					rime_ice_timers.erase(np)
					_set_surface(np, "")
					_spawn_hit_sparks(np, Color("#67e8f9"), 6)
				elif ns_st in ["WET", "OIL", "ACID"] and absi(d.x) + absi(d.y) == 1:
					_displace_liquid_outward(np, d, ns_st)
			# Rattle nearby Chandeliers (drop directly overhead or swing within 2.5 tiles!)
			var ch_stomp: Dictionary = arch.find_chandelier_at_drop(gp)
			if not ch_stomp.is_empty():
				arch.drop_chandelier(ch_stomp, "SEISMIC")
			elif realtime_mode and realtime != null:
				for ch_s in chandeliers:
					if bool(ch_s.get("dropped", false)):
						continue
					var ch_p: Vector2i = ch_s.get("pos", Vector2i(-99, -99))
					if maxi(absi(ch_p.x - gp.x), absi(ch_p.y - gp.y)) <= 2:
						var sw_v: Vector2 = Vector2(ch_p - gp).normalized()
						realtime.impulse_chandelier(ch_s, sw_v if sw_v.length_squared() > 0.01 else Vector2.RIGHT, 2.2)
			if destruct != null:
				destruct.trigger_earthquake_wave(gp, 2, 16)
			if wow != null:
				wow.on_explosion_or_blast(gp, 2, false, true)
			var center_w: Vector2 = _grid_to_world(gp)
			if realtime_mode and realtime != null:
				for re in entities.duplicate():
					if re == player_ent or int(re.get("hp", 0)) <= 0:
						continue
					var ew_r: Vector2 = re.get("wpos", _grid_to_world(re["pos"]))
					var delta_r: Vector2 = ew_r - center_w
					var dist_r: float = delta_r.length()
					if dist_r > 132.0:
						continue
					var rdir_v: Vector2 = delta_r.normalized() if dist_r > 2.0 else Vector2.RIGHT
					if str(re.get("prop_kind", "")) == "CRUMBLING_PILLAR":
						var p_d := Vector2i(signi(int(round(rdir_v.x))), 0) if absf(rdir_v.x) >= absf(rdir_v.y) else Vector2i(0, signi(int(round(rdir_v.y))))
						_collapse_pillar(re, p_d if p_d != Vector2i.ZERO else Vector2i(1, 0))
					elif not _is_immovable(re):
						if re.get("kind") == "MONSTER":
							if int(re.get("brittle_turns", 0)) > 0:
								re["brittle_turns"] = 0
								_damage_entity(re, 6, Color("#67e8f9"), "❄ SHATTER -6!", true)
								if int(re.get("hp", 0)) <= 0:
									continue
							if re.has("shield_dir") or int(re.get("armor", 0)) >= 2:
								re.erase("shield_dir")
								re["knockdown_timer"] = maxf(float(re.get("knockdown_timer", 0.0)), 0.65)
								_spawn_popup(re["pos"], "💥 GUARD BROKEN!", Color("#fde047"))
						realtime.apply_impulse(re, rdir_v * 510.0, 5)
			else:
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var np: Vector2i = gp + d
					var adj_e := _get_entity_at(np)
					if not adj_e.is_empty() and adj_e != player_ent:
						if str(adj_e.get("prop_kind", "")) == "CRUMBLING_PILLAR":
							_collapse_pillar(adj_e, d)
						elif not _is_immovable(adj_e):
							_slide_entity(adj_e, d, 3, 0, 4)
			end_sim_batch()
		"COAT_ACID":
			# VITRIOL SPLASH: Downhill-creeping Acid that melts heavy Armor, dissolves Doors/Bridges, softens Solid Stone Walls & corrodes ALL Props!
			begin_sim_batch()
			if walls.has(gp) and destruct != null:
				destruct.damage_wall_at(gp, 12, "ACID", Vector2i(signi(gp.x - pp.x), signi(gp.y - pp.y)))
			var ac_gp: Vector2i = _resolve_wall_splash_tile(pp, gp, true)
			combo.register_link("VITRIOL SPLASH")
			if vfx != null:
				vfx.spawn_acid_etch_scar(ac_gp, 1.05)
			var ac_elev: int = _get_elev(ac_gp)
			var painted_ac: Array[Vector2i] = []
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var tp := ac_gp + Vector2i(dx, dy)
					if walls.has(tp):
						if destruct != null and tp != gp:
							destruct.damage_wall_at(tp, 10, "ACID", Vector2i(signi(dx), signi(dy)))
						continue
					if chasms.has(tp):
						continue
					if _get_elev(tp) > ac_elev:
						continue
					if doors.has(tp) and not bool(doors[tp].get("open", false)):
						if str(doors[tp].get("material", "WOOD")) == "WOOD":
							var raw_dn: Variant = doors[tp].get("node")
							if is_instance_valid(raw_dn):
								(raw_dn as Node).queue_free()
							doors.erase(tp)
							if destruct != null:
								destruct.door_state.erase(tp)
							_spawn_wood_splinters(tp)
							combo.register_link("ACID DISSOLVED DOOR")
							_spawn_popup(tp, "🧪 DOOR DISSOLVED!", Color("#84cc16"))
							mark_fluid_geom_dirty()
							mark_fov_dirty()
						else:
							if destruct != null:
								destruct.damage_door_at(tp, 14, "ACID", Vector2i(signi(dx), signi(dy)))
							continue
					if str(surfaces.get(tp, "")) == "ICE":
						continue
					var add_av: int = 3 if (dx == 0 and dy == 0) else 2
					var prev_av: int = int(liquid_volume.get(tp, 0)) if str(surfaces.get(tp, "")) == "ACID" else 0
					surfaces[tp] = "ACID"
					liquid_volume[tp] = prev_av + add_av
					oil_slick.erase(tp)
					burning_oil_water.erase(tp)
					wet_film.erase(tp)
					oil_film.erase(tp)
					elemental.clear_film_visual(tp)
					elemental.clear_oil_water_flames(tp)
					painted_ac.append(tp)
			for tp in painted_ac:
				_set_surface(tp, "ACID")
			for tp in painted_ac:
				_refresh_surface_neighbors(tp)
				if wooden_bridges.has(tp):
					if living != null and living.has_managed_bridge_tile(tp):
						living.on_boulder_or_heavy_hit_tile(tp)
					else:
						arch.damage_or_collapse_bridge(tp, "ACID", true)
				if destruct != null:
					destruct.damage_clutter_at(tp, 12, "ACID")
				var ae_m := _get_entity_at(tp)
				if not ae_m.is_empty() and ae_m.get("kind") == "MONSTER":
					_apply_acid_corrosion(tp, ae_m)
				elif not ae_m.is_empty() and ae_m.get("kind") == "PROP" and destruct != null:
					destruct.damage_prop(ae_m, 12, "ACID")
			sfx.play_at("acid_sizzle", _grid_to_world(ac_gp), -7.0)
			_spawn_hit_sparks(ac_gp, Color("#84cc16"), 14)
			_spawn_popup(ac_gp, "🧪 VITRIOL SPLASH!", Color("#84cc16"))
			end_sim_batch()
		"EXPLOSIVE_GAS_VENT":
			# FUME BOMB: Drifting 3×3 Explosive Gas cloud above fluids — herd with Gale Thrust & spark for Vacuum Blast!
			var eg_gp: Vector2i = _resolve_wall_splash_tile(pp, gp, true)
			combo.register_link("FUME BOMB")
			var gas_placed: int = 0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var tp := eg_gp + Vector2i(dx, dy)
					if walls.has(tp) or chasms.has(tp):
						continue
					if doors.has(tp) and not bool(doors[tp].get("open", false)):
						continue
					_set_air_gas(tp, "EXPLOSIVE_GAS", 7)
					gas_placed += 1
			if gas_placed > 0:
				sfx.play_at("gas_vent", _grid_to_world(eg_gp), -7.5)
				_spawn_hit_sparks(eg_gp, Color("#bef264"), 12)
				_spawn_popup(eg_gp, "☣ EXPLOSIVE FUMES!", Color("#bef264"))
		"SMOKE_VEIL":
			# ASH SMOKE BOMB: Silent (0 noise!) 3×3 Stealth Smoke cloud that breaks Enemy Vision Cones!
			var sm_gp: Vector2i = _resolve_wall_splash_tile(pp, gp, true)
			combo.register_link("SMOKE VEIL")
			var sm_painted: Array[Vector2i] = []
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var tp := sm_gp + Vector2i(dx, dy)
					if walls.has(tp) or chasms.has(tp):
						continue
					if doors.has(tp) and not bool(doors[tp].get("open", false)):
						continue
					var cur_ss: String = str(surfaces.get(tp, ""))
					if cur_ss == "BURNING":
						burn_timers.erase(tp)
						burn_fuel_timers.erase(tp)
					if cur_ss in ["", "BURNING", "STEAM", "SMOKE"]:
						surfaces[tp] = "SMOKE"
						steam_timers[tp] = 6
						sm_painted.append(tp)
					var se_m := _get_entity_at(tp)
					if not se_m.is_empty() and se_m.get("kind") == "MONSTER" and str(se_m.get("alert", "")) == "HOSTILE":
						se_m["alert"] = "INVESTIGATING"
						se_m["ai_state"] = "INVESTIGATE"
						se_m["investigate_pos"] = _grid_to_world(tp)
						se_m["investigate_wait"] = 2.4
						se_m["investigate_timeout"] = 6.5
						se_m["nav_path"] = []
						se_m["nav_repath_timer"] = 0.0
						se_m["windup_timer"] = 0.0
						se_m["windup_kind"] = ""
						_update_alert_badge(se_m)
			for tp in sm_painted:
				_set_surface(tp, "SMOKE")
				_refresh_surface_neighbors(tp)
			sfx.play_at("smoke_poof", _grid_to_world(sm_gp), -7.5)
			_spawn_hit_sparks(sm_gp, Color("#cbd5e1"), 14)
			_spawn_popup(sm_gp, "🌫 SMOKE VEIL!", Color("#cbd5e1"))
			_recompute_fov_and_minimap()
		"CONJURE_BOULDER":
			# GRANITE DROP: Drops a real rolling 3D Boulder (max 3 conjured per floor)!
			if not walls.has(gp) and not chasms.has(gp) and target_ent.is_empty():
				if conjured_boulder_ids.size() >= 3:
					var old_bid: String = str(conjured_boulder_ids.pop_front())
					for e_old in entities.duplicate():
						if str(e_old.get("id", "")) == old_bid:
							_spawn_hit_sparks(e_old["pos"], Color("#94a3b8"), 10)
							_damage_entity(e_old, 999, Color("#94a3b8"), "🪨 CRUMBLED")
							break
				_conjure_uid += 1
				var new_bid: String = "boulder_conj_%d_%d" % [turn_num, _conjure_uid]
				conjured_boulder_ids.append(new_bid)
				combo.register_link("GRANITE DROP")
				var b_ent: Dictionary = _spawn_entity(DungeonGen._make_boulder(new_bid, gp))
				if realtime_mode and realtime != null:
					realtime.init_entity(b_ent)
					if ramps.has(gp):
						var r_v: Vector2 = Vector2(ramps[gp]).normalized()
						realtime.apply_impulse(b_ent, r_v * 340.0, 4)
				if weak_ledges.has(gp):
					_collapse_weak_ledge(gp)
				if wooden_bridges.has(gp):
					if living != null and living.is_active_foundry():
						living.on_boulder_or_heavy_hit_tile(gp)
					else:
						arch.damage_or_collapse_bridge(gp, "BOULDER", true)
				sfx.play_at("pillar_crumble", _grid_to_world(gp), -7.5, 1.15)
				shake_strength = maxf(shake_strength, 4.2)
				_spawn_hit_sparks(gp, Color("#cbd5e1"), 14)
				_spawn_popup(gp, "🪨 GRANITE DROP!", Color("#e2e8f0"))
				alert_noise_grid(gp, 7.0)
			else:
				_log("Choose an empty floor tile to drop a Granite Boulder!")
		"MAGNET_PULSE":
			# LODESTONE SURGE: Magnetic vortex yanking armored foes, iron-hooped Oil Casks & flying Bolts into one tile!
			combo.register_link("LODESTONE SURGE")
			var mag_w: Vector2 = _grid_to_world(gp)
			_spawn_shockwave(gp, 195.0, Color(0.38, 0.65, 1.0, 0.52), 0.016)
			_spawn_hit_sparks(gp, Color("#60a5fa"), 18)
			sfx.play_at("magnet_pulse", mag_w, -7.0)
			var pulled_cnt: int = 0
			var mag_cond: Dictionary = {}
			var mag_anv: Dictionary = {}
			for me in entities.duplicate():
				if me == player_ent or int(me.get("hp", 0)) <= 0:
					continue
				var me_w: Vector2 = me.get("wpos", _grid_to_world(me["pos"]))
				var dist_m: float = me_w.distance_to(mag_w)
				if dist_m > 215.0:
					continue
				var mpk: String = str(me.get("prop_kind", ""))
				if mpk == "FORGE_ANVIL":
					_trigger_anvil_discharge(me, 8, mag_cond, mag_anv)
					pulled_cnt += 1
					continue
				if mpk == "ARC_PYLON":
					_activate_arc_pylon(me)
					pulled_cnt += 1
					continue
				var is_metal_t: bool = (mpk == "OIL_CASK") or bool(me.get("metal_conductor", false)) or int(me.get("armor", 0)) > 0 or str(me.get("archetype", "")) in ["SHIELD_WARDEN", "FOUNDRY_BRUTE", "MARKSMAN"]
				if is_metal_t and dist_m > 16.0:
					pulled_cnt += 1
					if realtime_mode and realtime != null:
						var to_mag: Vector2 = (mag_w - me_w).normalized()
						realtime.apply_impulse(me, to_mag * clampf(dist_m * 2.4, 240.0, 480.0), 4)
					else:
						var md: Vector2i = gp - (me["pos"] as Vector2i)
						var md_c := Vector2i(signi(md.x), 0) if absi(md.x) >= absi(md.y) else Vector2i(0, signi(md.y))
						if md_c != Vector2i.ZERO:
							_slide_entity(me, md_c, 2)
			# Also bend incoming metal Marksman Bolts straight into the magnetic vortex!
			if realtime_mode and realtime != null:
				for prj in realtime.projectiles:
					if str(prj.get("kind", "")) == "BOLT":
						var pr_w: Vector2 = prj.get("wpos", Vector2.ZERO)
						if pr_w.distance_to(mag_w) <= 230.0:
							prj["vel"] = (mag_w - pr_w).normalized() * maxf((prj["vel"] as Vector2).length(), 420.0)
							prj["owner_kind"] = "PLAYER"
							pulled_cnt += 1
			if wow != null:
				wow.on_magnet_pulse(gp, 6)
			_spawn_popup(gp, "🧲 LODESTONE (%d)!" % pulled_cnt if pulled_cnt > 0 else "🧲 LODESTONE SURGE!", Color("#60a5fa"))
		"SNUFF_ECLIPSE":
			# VOID SNUFF: Silently extinguishes all Braziers, Sconces & Fires within 3 tiles into darkness/Steam & panics patrols!
			combo.register_link("VOID SNUFF")
			var snuffed_any: int = 0
			for dy in range(-3, 4):
				for dx in range(-3, 4):
					if dx * dx + dy * dy > 10:
						continue
					var tp: Vector2i = gp + Vector2i(dx, dy)
					if tp.x < 0 or tp.y < 0 or tp.x >= map_w or tp.y >= map_h:
						continue
					var se_b := _get_entity_at(tp)
					if not se_b.is_empty() and str(se_b.get("prop_kind", "")) == "BRAZIER":
						_snuff_brazier_silent(se_b)
						surfaces[tp] = "STEAM"
						steam_timers[tp] = 5
						_set_surface(tp, "STEAM")
						snuffed_any += 1
					if str(surfaces.get(tp, "")) == "BURNING":
						burn_timers.erase(tp)
						burn_fuel_timers.erase(tp)
						surfaces[tp] = "SMOKE"
						steam_timers[tp] = 5
						_set_surface(tp, "SMOKE")
						_refresh_surface_neighbors(tp)
						snuffed_any += 1
					if burning_oil_water.has(tp):
						burning_oil_water.erase(tp)
						elemental.clear_oil_water_flames(tp)
						elemental.sync_surface_visual(tp)
						snuffed_any += 1
			_react_nearby_wall_sconces(gp, "CHILL")
			if snuffed_any > 0:
				if realtime_mode and realtime != null and realtime.apex != null and realtime.apex.nyx != null:
					realtime.apex.nyx.on_light_snuff()
				for me_e in entities:
					if me_e.get("kind") != "MONSTER" or int(me_e.get("hp", 0)) <= 0:
						continue
					var dist_e: int = maxi(absi((me_e["pos"] as Vector2i).x - gp.x), absi((me_e["pos"] as Vector2i).y - gp.y))
					if dist_e <= 4:
						me_e["alert"] = "ROUTED"
						me_e["ai_state"] = "INVESTIGATE"
						me_e["windup_timer"] = 0.0
						me_e["windup_kind"] = ""
						me_e["investigate_pos"] = _grid_to_world(gp)
						me_e["investigate_wait"] = 2.6
						me_e["investigate_timeout"] = 6.5
						me_e["nav_path"] = []
						me_e["nav_repath_timer"] = 0.0
						_update_alert_badge(me_e)
						_spawn_popup(me_e["pos"], "🌑 BLINDED!", Color("#c084fc"))
				sfx.play_at("void_snuff", _grid_to_world(gp), -7.0)
				_spawn_shockwave(gp, 175.0, Color(0.55, 0.25, 0.85, 0.45), 0.014)
				_spawn_popup(gp, "🌑 BLACKOUT (%d)!" % snuffed_any, Color("#c084fc"))
			else:
				sfx.play_at("smoke_poof", _grid_to_world(gp), -9.0)
				_spawn_popup(gp, "🌑 NO LIGHTS TO SNUFF!", Color("#94a3b8"))
			_recompute_fov_and_minimap()
		"STASIS_LOCK":
			# CHRONOS STASIS (BotW-style!): Lock a Barrel, Boulder, Prism, or Foe for 2.5s — stack Kicks/Slashes/Gale, then rocket-launch!
			if realtime_mode and realtime != null:
				realtime.cast_stasis_lock(gp)
			elif not target_ent.is_empty() and target_ent != player_ent and not _is_immovable(target_ent):
				combo.register_link("CHRONOS STASIS")
				target_ent["stasis_timer"] = 2.5
				target_ent["stasis_stored_vel"] = Vector2.ZERO
				target_ent["stasis_hits"] = 0
				sfx.play_at("stasis_lock", _grid_to_world(gp), -6.0, 1.0, true)
				_spawn_popup(gp, "⏳ STASIS LOCKED!", Color("#fbbf24"))
			else:
				_log("Chronos Stasis: Target a Barrel, Boulder, Prism, or Foe to freeze & store kinetic energy!")
		"KINETIC_TETHER":
			# KINETIC TETHER: 1-click auto-link between cursor target & nearest foe/prop within 3.2 tiles (copies next shove/drop impulse!)
			if realtime_mode and realtime != null:
				realtime.cast_kinetic_tether(gp)
			else:
				if not target_ent.is_empty() and target_ent != player_ent and not _is_immovable(target_ent):
					var partner_tb: Dictionary = {}
					var best_d_tb: int = 4
					for cand_tb in entities:
						if cand_tb == player_ent or cand_tb == target_ent or int(cand_tb.get("hp", 0)) <= 0 or _is_immovable(cand_tb):
							continue
						var cd_tb: int = maxi(absi((cand_tb["pos"] as Vector2i).x - gp.x), absi((cand_tb["pos"] as Vector2i).y - gp.y))
						if cd_tb <= 3 and cd_tb < best_d_tb:
							best_d_tb = cd_tb
							partner_tb = cand_tb
					combo.register_link("KINETIC TETHER")
					if not partner_tb.is_empty():
						_spawn_beam_vfx([target_ent["pos"], partner_tb["pos"]], Color("#c084fc"))
						var pull_tb := Vector2i(signi((target_ent["pos"] as Vector2i).x - (partner_tb["pos"] as Vector2i).x), signi((target_ent["pos"] as Vector2i).y - (partner_tb["pos"] as Vector2i).y))
						if pull_tb != Vector2i.ZERO:
							_slide_entity(partner_tb, pull_tb, 2)
						_spawn_popup(gp, "⛓ TETHER SNAP!", Color("#c084fc"))
					else:
						var pull_p := Vector2i(-signi(diff.x), 0) if absi(diff.x) >= absi(diff.y) else Vector2i(0, -signi(diff.y))
						if pull_p != Vector2i.ZERO:
							_slide_entity(target_ent, pull_p, 2)
						_spawn_popup(gp, "⛓ TETHER TUG!", Color("#c084fc"))
					sfx.play("prism", -6.0, 1.15)
				else:
					_log("Kinetic Tether: Target a movable Foe or Prop to link it with its nearest neighbor!")
		"CATALYST_BOIL":
			# CATALYST BOIL: Thermal-pressure surge — bare-stone armor superheat & cask cook; flashes ground Oil->Gas, Wet->Scalding Steam, Acid->Corrosive Mist, Ice->Water!
			var cb_gp: Vector2i = _resolve_wall_splash_tile(pp, gp, true)
			combo.register_link("CATALYST BOIL")
			var flashed_oil: int = 0
			var flashed_wet: int = 0
			var flashed_acid: int = 0
			var superheated_cnt: int = 0
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var tp: Vector2i = cb_gp + Vector2i(dx, dy)
					if tp.x < 0 or tp.y < 0 or tp.x >= map_w or tp.y >= map_h:
						continue
					if walls.has(tp) or chasms.has(tp):
						continue
					if doors.has(tp) and not bool(doors[tp].get("open", false)):
						continue
					var cs_b: String = str(surfaces.get(tp, ""))
					var has_oil_b: bool = (cs_b == "OIL") or oil_slick.has(tp) or oil_film.has(tp)
					var has_wet_b: bool = (cs_b == "WET") or wet_film.has(tp)
					if has_oil_b:
						if cs_b == "OIL":
							surfaces.erase(tp)
							liquid_volume.erase(tp)
							_set_surface(tp, "")
						oil_slick.erase(tp)
						oil_film.erase(tp)
						elemental.clear_film_visual(tp)
						_set_air_gas(tp, "EXPLOSIVE_GAS", 7)
						flashed_oil += 1
					elif cs_b == "ACID":
						surfaces.erase(tp)
						liquid_volume.erase(tp)
						_set_surface(tp, "")
						_set_air_gas(tp, "CORROSIVE_MIST", 6)
						flashed_acid += 1
					elif has_wet_b:
						surfaces[tp] = "SCALDING_STEAM"
						steam_timers[tp] = 5
						liquid_volume.erase(tp)
						wet_film.erase(tp)
						elemental.clear_film_visual(tp)
						_set_surface(tp, "SCALDING_STEAM")
						flashed_wet += 1
					elif cs_b == "ICE":
						rime_ice_timers.erase(tp)
						surfaces[tp] = "WET"
						liquid_volume[tp] = 2
						_set_surface(tp, "WET")
						flashed_wet += 1
					_refresh_surface_neighbors(tp)
					var be_m: Dictionary = _get_entity_at(tp)
					if not be_m.is_empty() and be_m != player_ent and int(be_m.get("hp", 0)) > 0:
						var bpk: String = str(be_m.get("prop_kind", ""))
						if bpk == "OIL_CASK":
							be_m["overpressurized"] = true
							_ignite_oil_cask_fuse(be_m)
							superheated_cnt += 1
							_spawn_popup(tp, "♨ CASK COOKED!", Color("#fb923c"))
						elif be_m.get("kind") == "MONSTER":
							if int(be_m.get("brittle_turns", 0)) > 0:
								be_m["brittle_turns"] = 0
								_damage_entity(be_m, 5, Color("#67e8f9"), "♨ THERMAL SHATTER -5!", true)
								superheated_cnt += 1
							elif flashed_wet > 0 and str(surfaces.get(tp, "")) == "SCALDING_STEAM":
								_damage_entity(be_m, 4, Color("#e2e8f0"), "☁ SCALD -4!")
								superheated_cnt += 1
							elif flashed_acid > 0 and air_gases.has(tp):
								be_m["armor"] = maxi(0, int(be_m.get("armor", 0)) - 2)
								_damage_entity(be_m, 3, Color("#84cc16"), "☣ CORRODE -3!")
								superheated_cnt += 1
							elif int(be_m.get("armor", 0)) > 0 or bool(be_m.get("metal_conductor", false)) or be_m.has("shield_dir"):
								be_m.erase("shield_dir")
								be_m["knockdown_timer"] = maxf(float(be_m.get("knockdown_timer", 0.0)), 0.55)
								_damage_entity(be_m, 5, Color("#fb923c"), "♨ SUPERHEAT -5!")
								superheated_cnt += 1
			_spawn_shockwave(cb_gp, 140.0, Color(0.98, 0.56, 0.22, 0.52), 0.016)
			_spawn_hit_sparks(cb_gp, Color("#fb923c"), 16)
			if flashed_oil > 0:
				sfx.play_at("gas_vent", _grid_to_world(cb_gp), -6.5)
				_spawn_popup(cb_gp, "♨ OIL → GAS (%d)!" % flashed_oil, Color("#bef264"))
			elif flashed_acid > 0:
				sfx.play_at("acid_sizzle", _grid_to_world(cb_gp), -6.5)
				_spawn_popup(cb_gp, "♨ CORROSIVE MIST (%d)!" % flashed_acid, Color("#84cc16"))
			elif flashed_wet > 0:
				sfx.play_steam(flashed_wet)
				_spawn_popup(cb_gp, "♨ SCALDING STEAM (%d)!" % flashed_wet, Color("#e2e8f0"))
			else:
				sfx.play("fire", -7.5)
				_spawn_popup(cb_gp, "♨ SUPERHEAT (%d)!" % superheated_cnt if superheated_cnt > 0 else "♨ CATALYST BOIL!", Color("#fb923c"))
		"VACUUM_IMPLOSION":
			# VACUUM IMPLOSION: Tight inward pressure collapse sucking light/medium foes, Casks, Boulders & Gas/Smoke clouds onto one kill-tile!
			var vac_gp: Vector2i = _resolve_wall_splash_tile(pp, gp, true)
			var vac_w: Vector2 = _grid_to_world(vac_gp)
			combo.register_link("VACUUM IMPLOSION")
			_spawn_shockwave(vac_gp, 155.0, Color(0.75, 0.95, 0.39, 0.52), 0.016)
			_spawn_hit_sparks(vac_gp, Color("#bef264"), 16)
			sfx.play_at("wind", vac_w, -5.5, 0.78)
			var vac_cnt: int = 0
			for ve in entities.duplicate():
				if ve == player_ent or int(ve.get("hp", 0)) <= 0 or _is_immovable(ve):
					continue
				var ve_w: Vector2 = ve.get("wpos", _grid_to_world(ve["pos"]))
				var dist_v: float = ve_w.distance_to(vac_w)
				if dist_v > 168.0 or dist_v < 10.0:
					continue
				if realtime_mode and realtime != null:
					if realtime.get_entity_mass(ve) <= 2.4 or str(ve.get("prop_kind", "")) in ["OIL_CASK", "BOULDER"]:
						var to_vac: Vector2 = (vac_w - ve_w).normalized()
						realtime.apply_impulse(ve, to_vac * clampf(dist_v * 2.5, 220.0, 420.0), 4)
						if ve.get("kind") == "MONSTER":
							ve["windup_timer"] = 0.0
							ve["windup_kind"] = ""
						vac_cnt += 1
				else:
					var vd_i: Vector2i = vac_gp - (ve["pos"] as Vector2i)
					var vd_c := Vector2i(signi(vd_i.x), 0) if absi(vd_i.x) >= absi(vd_i.y) else Vector2i(0, signi(vd_i.y))
					if vd_c != Vector2i.ZERO:
						_slide_entity(ve, vd_c, 2)
						vac_cnt += 1
			# Pull drifting Air-Gases & Smoke/Steam clouds within 3 tiles 1 step closer to vac_gp!
			var moved_clouds: int = 0
			for g_pos_v in air_gases.keys().duplicate():
				var gp_c: Vector2i = g_pos_v
				var cd_c: int = maxi(absi(gp_c.x - vac_gp.x), absi(gp_c.y - vac_gp.y))
				if cd_c >= 1 and cd_c <= 3:
					var step_in := Vector2i(signi(vac_gp.x - gp_c.x), signi(vac_gp.y - gp_c.y))
					var dst_c: Vector2i = gp_c + step_in
					if not walls.has(dst_c) and not chasms.has(dst_c) and not air_gases.has(dst_c):
						var ginfo_c: Dictionary = (air_gases[gp_c] as Dictionary).duplicate()
						elemental.clear_air_gas(gp_c)
						_set_air_gas(dst_c, str(ginfo_c.get("kind", "EXPLOSIVE_GAS")), int(ginfo_c.get("turns", 5)))
						moved_clouds += 1
			for dy_v in range(-2, 3):
				for dx_v in range(-2, 3):
					if dx_v == 0 and dy_v == 0:
						continue
					var cp_v: Vector2i = vac_gp + Vector2i(dx_v, dy_v)
					var cs_v: String = str(surfaces.get(cp_v, ""))
					if cs_v in ["SMOKE", "STEAM", "SCALDING_STEAM"]:
						var dst_s: Vector2i = cp_v + Vector2i(signi(-dx_v), signi(-dy_v))
						if not walls.has(dst_s) and not chasms.has(dst_s) and str(surfaces.get(dst_s, "")) == "":
							var st_t: int = int(steam_timers.get(cp_v, 4))
							surfaces.erase(cp_v)
							steam_timers.erase(cp_v)
							_set_surface(cp_v, "")
							surfaces[dst_s] = cs_v
							steam_timers[dst_s] = st_t
							_set_surface(dst_s, cs_v)
							moved_clouds += 1
			_spawn_popup(vac_gp, "🌀 IMPLOSION (%d)!" % (vac_cnt + moved_clouds) if (vac_cnt + moved_clouds) > 0 else "🌀 VACUUM IMPLOSION!", Color("#bef264"))
		"RICOCHET_WARD":
			# RICOCHET WARD: 1-click glowing repulsor rune on wall, pillar, or floor (6s) — auto-ricochets beams/bolts & rebounds slams at 1.8×!
			if realtime_mode and realtime != null:
				realtime.cast_ricochet_ward(gp)
			else:
				combo.register_link("RICOCHET WARD")
				sfx.play("prism", -5.5, 1.25)
				_spawn_shockwave(gp, 105.0, Color("#38bdf8"), 0.015)
				_spawn_popup(gp, "◈ RICOCHET WARD!", Color("#38bdf8"))
		"CHAIN_YANK":
			combo.register_link("CHAIN YANK")
			_spawn_beam_vfx([pp, gp], Color("#60a5fa"))
			if not target_ent.is_empty() and target_ent != player_ent and not _is_immovable(target_ent):
				var pull_d := Vector2i(signi(pp.x - gp.x), 0) if absi(pp.x - gp.x) >= absi(pp.y - gp.y) else Vector2i(0, signi(pp.y - gp.y))
				if pull_d != Vector2i.ZERO:
					_slide_entity(target_ent, pull_d, 2, 0, 2)
			_spawn_popup(gp, "⛓ CHAIN YANK!", Color("#60a5fa"))
		"BULL_CHARGE_RAM":
			combo.register_link("BULL-CHARGE RAM")
			if not target_ent.is_empty() and target_ent != player_ent and not _is_immovable(target_ent):
				_slide_entity(target_ent, aim_dir, 3, 0, 4)
			_spawn_popup(gp, "🐂 BULL-CHARGE!", Color("#fb923c"))
		"SIEGE_WARCRY":
			combo.register_link("SIEGE WARCRY")
			player_ent["ward"] = int(player_ent.get("ward", 0)) + 4
			_spawn_shockwave(pp, 140.0, Color("#fbbf24"), 0.015)
			_spawn_popup(pp, "📯 WARCRY!", Color("#fbbf24"))

func _spawn_waterfall_fx(high_p: Vector2i, low_p: Vector2i, kind: String, flow_amt: int = 2, burst_turns: int = 0, to_chasm: bool = false) -> void: vfx.spawn_waterfall_fx(high_p, low_p, kind, flow_amt, burst_turns, to_chasm)
func _sync_waterfall_connections() -> void: vfx.sync_waterfall_connections()
func _fade_out_waterfall(wf_k: String) -> void: vfx.fade_out_waterfall(wf_k)
func _fade_waterfalls_from(p: Vector2i, only_kind: String = "") -> void: vfx.fade_waterfalls_from(p, only_kind)
func _ignite_oil_fall_from(p: Vector2i) -> void: vfx.ignite_oil_fall_from(p)
func _pulse_nearby_flames_wind(center: Vector2i, wind_dir: Vector2i) -> void: vfx.pulse_nearby_flames_wind(center, wind_dir)

func _trigger_cloud_gust(origin: Vector2i, wdir: Vector2i, cloud_kind: String) -> void: elemental.trigger_cloud_gust(origin, wdir, cloud_kind)
func _trigger_liquid_wave(origin: Vector2i, wdir: Vector2i, s_kind: String) -> void: elemental.trigger_liquid_wave(origin, wdir, s_kind)
func _resolve_wall_splash_tile(origin: Vector2i, gp: Vector2i, avoid_closed_doors: bool = false) -> Vector2i: return elemental.resolve_wall_splash_tile(origin, gp, avoid_closed_doors)

func _launch_player_gale_recoil(recoil_dir: Vector2i, dist: int, wall_gp: Vector2i, label_tag: String = "💨 GALE RECOIL") -> void:
	combo.register_link(label_tag)
	var start_pos: Vector2i = player_ent["pos"]
	var start_elev: int = _get_elev(start_pos)
	if wall_gp != start_pos:
		_spawn_beam_vfx([start_pos, wall_gp], Color("#a7f3d0"))
	_spawn_hit_sparks(wall_gp, Color("#a7f3d0"), 12)
	sfx.play("wind", -9.5)
	shake_strength = maxf(shake_strength, 3.8)

	var cur: Vector2i = start_pos
	var moved: int = 0
	var leapt_chasm: bool = false
	var surfing_ice: bool = false
	var step_idx: int = 0
	var ice_surf_traps: Array[Vector2i] = []
	while step_idx < dist:
		var np: Vector2i = cur + recoil_dir
		if recoil_dir.x != 0 and recoil_dir.y != 0:
			if walls.has(cur + Vector2i(recoil_dir.x, 0)) and walls.has(cur + Vector2i(0, recoil_dir.y)):
				if moved >= 2:
					_damage_player_hazard(2, Color("#fb923c"), "💨 WALL BUMP -%d")
				break
		if walls.has(np) or (doors.has(np) and not bool(doors[np].get("open", false))):
			# Rocketed straight into a far wall — minor bump!
			if moved >= 2:
				_damage_player_hazard(2, Color("#fb923c"), "💨 WALL BUMP -%d")
			break
		if surfing_ice and _get_elev(np) > _get_elev(cur):
			# Sliding on Ice stops at a vertical uphill stone cliff instead of surfing vertically up walls!
			if moved >= 2:
				_damage_player_hazard(2, Color("#fb923c"), "⛰ CLIFF BUMP -%d")
			break
		if chasms.has(np):
			# Airborne Gale Recoil can VAULT right over a 1-tile Chasm if the far tile is open (no wall/closed door/2-tier cliff)!
			var far_p: Vector2i = np + recoil_dir
			var far_closed_d: bool = doors.has(far_p) and not bool(doors[far_p].get("open", false))
			if not surfing_ice and step_idx + 1 < dist and not walls.has(far_p) and not chasms.has(far_p) and not far_closed_d and _get_elev(far_p) <= _get_elev(cur) + 1 and _get_entity_at(far_p).is_empty():
				cur = far_p
				moved += 2
				step_idx += 2
				leapt_chasm = true
				continue
			else:
				break
		var hit := _get_entity_at(np)
		if not hit.is_empty() and hit != player_ent:
			# Rocket-slammed straight into a foe or prop — knock them away (unless immovable)!
			if not _is_immovable(hit):
				_slide_entity(hit, recoil_dir, 2, 0, 3)
			break
		cur = np
		moved += 1
		step_idx += 1
		if surfing_ice and traps.has(cur):
			ice_surf_traps.append(cur)
		if str(surfaces.get(cur, "")) == "ICE" and moved < 12:
			# Zero-friction Ice Surf: keep gliding across the entire connected Ice runway!
			surfing_ice = true
			dist = maxi(dist, step_idx + 1)
			sfx.play("ice", -10.0)
			_spawn_hit_sparks(cur, Color("#7dd3fc"), 4)

	if moved > 0:
		var ended_ice: bool = (str(surfaces.get(cur, "")) == "ICE" or (moved > 1 and str(surfaces.get(cur - recoil_dir, "")) == "ICE"))
		var end_elev: int = _get_elev(cur)
		player_ent["pos"] = cur
		# Pure flat Ice Surf glides cleanly; airborne leaps & chasm vaults trace a dramatic jump arc!
		if surfing_ice and not leapt_chasm and end_elev == start_elev:
			_tween_entity_pos(player_ent, start_elev, end_elev)
		else:
			_tween_entity_pos(player_ent, start_elev, start_elev + 2)
		cam.position = _entity_world_center(cur, 1)
		for trp in ice_surf_traps:
			if trp != cur:
				_check_trap_trigger(trp, player_ent)
		_check_trap_trigger(cur, player_ent)
		var tag: String = "💨 CHASM VAULT (%dt)!" % moved if leapt_chasm else ("❄ ICE SURF (%dt)!" % moved if ended_ice else "%s (%dt)!" % [label_tag, moved])
		_spawn_popup(cur, tag, Color("#7dd3fc") if ended_ice else Color("#a7f3d0"))
		_log("%s propelled you %d tile(s) (ARC %d)!" % [tag, moved, int(player_ent.get("arc", 3))])
	else:
		_spawn_popup(start_pos, "💨 NO ROOM TO RECOIL!", Color("#94a3b8"))

func _has_active_physics_chain() -> bool:
	if not active_fire_fronts.is_empty():
		return true
	for e in entities:
		if int(e.get("hp", 0)) <= 0:
			continue
		if e.has("kinetic") and int(e["kinetic"].get("momentum", 0)) > 0:
			return true
		if str(e.get("prop_kind", "")) == "OIL_CASK" and int(e.get("fuse_turns", 0)) > 0:
			return true
	return false

func _flush_combo_chain() -> void:
	if director != null:
		director.reset_chain_pitch()
	if chain_status_panel != null:
		chain_status_panel.visible = false
	if combo.chain_count >= 2:
		floor_combos += 1
		var rew: Dictionary = combo.get_chain_rewards()
		var bonus_xp: int = int(rew["xp"])
		add_xp(bonus_xp, "Combo Chain")
		var bonus_tags := PackedStringArray(["+%d XP" % bonus_xp])
		var cd_shave_rew: int = int(rew.get("cd_shave", 0))
		if cd_shave_rew > 0:
			if _has_passive("CHRONOS_SAVANT"):
				ability_cooldowns.clear()
				if realtime != null:
					realtime.ability_cd_sec.clear()
				bonus_tags.append("⏳ ALL CDs RESET!")
			else:
				for ab_k in ability_cooldowns.keys().duplicate():
					var nr: int = int(ability_cooldowns[ab_k]) - cd_shave_rew
					if nr <= 0:
						ability_cooldowns.erase(ab_k)
					else:
						ability_cooldowns[ab_k] = nr
				if realtime != null:
					for rt_k in realtime.ability_cd_sec.keys().duplicate():
						var nrt: float = float(realtime.ability_cd_sec[rt_k]) - float(cd_shave_rew) * 1.4
						if nrt <= 0.05:
							realtime.ability_cd_sec.erase(rt_k)
						else:
							realtime.ability_cd_sec[rt_k] = nrt
				bonus_tags.append("⚡ -%dt COOLDOWNS" % cd_shave_rew)
		if int(rew["bonus_ward"]) > 0:
			player_ent["ward"] = int(player_ent.get("ward", 0)) + int(rew["bonus_ward"])
			bonus_tags.append("+5 WARD")
		var title_s: String = combo.get_banner_title()
		if combo.chain_count >= 3:
			sfx.play_combo_chime(combo.chain_count)
		sfx.play("fanfare", -9.0)
		if combo_banner != null:
			combo_banner.text = "%s  (%s)\n%s" % [title_s, " · ".join(bonus_tags), " → ".join(PackedStringArray(combo.chain_events))]
			combo_banner.visible = true
			combo_banner.modulate = Color(1, 1, 1, 1)
			combo_banner.scale = Vector2(0.85, 0.85)
			var tw := create_tween()
			tw.tween_property(combo_banner, "scale", Vector2(1.06, 1.06), 0.14).set_ease(Tween.EASE_OUT)
			tw.tween_property(combo_banner, "scale", Vector2(1.0, 1.0), 0.12)
			tw.tween_property(combo_banner, "modulate:a", 0.0, 0.75).set_delay(2.4)
			tw.tween_callback(func(): combo_banner.visible = false)
		_log("%s (%s)" % [title_s, " · ".join(bonus_tags)])
	combo.reset_chain()

func _simulate_gravity_liquids() -> void: elemental.simulate_gravity_liquids()
func _tick_steam_clouds() -> void: elemental.tick_steam_clouds()
func _react_nearby_wall_sconces(center: Vector2i, kind: String) -> void: arch.react_nearby_wall_sconces(center, kind)
func _ignite_oil_cask_fuse(cask: Dictionary) -> void: elemental.ignite_oil_cask_fuse(cask)
func _simulate_flammability_spread() -> void: elemental.simulate_flammability_spread()

func _end_player_turn() -> void:
	if realtime_mode:
		return
	_simulate_active_kinetics()
	_simulate_gravity_liquids()
	_simulate_flammability_spread()
	_tick_steam_clouds()
	# Player standing in BURNING fire takes turn-end fire damage — EXCEPT on the exact turn that tile JUST ignited
	# (eliminates unfair same-turn double-damage where a blast/ignition hits you AND immediately burns you before you can step clear!)
	if str(surfaces.get(player_ent["pos"], "")) == "BURNING":
		if int(burn_created_turn.get(player_ent["pos"], -999)) == turn_num:
			_spawn_popup(player_ent["pos"], "🔥 FLOOR LIT — STEP CLEAR!", Color("#fde047"))
			_log("🔥 The floor beneath you just caught fire — step clear next turn!")
		else:
			_play_fire_engulf_fx(player_ent, 1)
			_damage_player_hazard(3, Color("#fb923c"), "🔥 BURN -%d", true)
	# Keep multi-turn Rube Goldberg combos ALIVE while boulders roll, fire races, or barrel fuses hiss!
	if not _has_active_physics_chain():
		_flush_combo_chain()
	elif chain_status_panel != null and chain_status_label != null:
		chain_status_label.text = combo.get_in_motion_label()
		chain_status_panel.visible = true
	turn_num += 1
	floor_turns += 1
	# Regenerate cooldowns (Speed Bonus rewards brisk play!)
	for ab_id in ability_cooldowns.keys().duplicate():
		var cd_rem: int = int(ability_cooldowns[ab_id]) - 1
		if cd_rem <= 0:
			ability_cooldowns.erase(ab_id)
		else:
			ability_cooldowns[ab_id] = cd_rem
	for pp_k in pressure_plate_cooldowns.keys().duplicate():
		var p_rem: int = int(pressure_plate_cooldowns[pp_k]) - 1
		if p_rem <= 0:
			pressure_plate_cooldowns.erase(pp_k)
		else:
			pressure_plate_cooldowns[pp_k] = p_rem

	_recompute_fov_and_minimap()
	# STEP 3: Execute Surviving Enemies' Locked Telegraphed Intents (may pause on LIFO Stack for Enemy Caster Spells!)
	in_enemy_turn = true
	var paused_on_stack: bool = enemy_ai.execute_telegraphed_intents()
	in_enemy_turn = false
	if paused_on_stack:
		_recompute_fov_and_minimap()
		_rebuild_active_telegraphs()
		_refresh_hud()
		return
	# STEP 4: Ally Turns, Enemy Reposition & Lock Next-Turn Intents!
	_finish_enemy_turn_after_stack()

func _finish_enemy_turn_after_stack() -> void:
	stack_reactions_used = 0
	in_enemy_turn = true
	enemy_ai.run_reposition_and_plan_intents()
	in_enemy_turn = false

	if int(player_ent.get("hp", 0)) <= 0:
		if is_map_maker_mode and map_maker != null:
			if map_maker.has_method("on_playtest_death"):
				map_maker.call("on_playtest_death", player_ent.get("pos", Vector2i(-1, -1)), "combat")
			map_maker.reset_playtest()
			return
		_log("☠ YOU FELL ON DEPTH %d! Click New Run to start a fresh Crucible Run." % depth)
		_show_chronicle_modal(false)

	_recompute_fov_and_minimap()
	_rebuild_active_telegraphs()
	_refresh_hud()

func _collect_next_turn_danger_lanes() -> Dictionary: return enemy_ai.collect_next_turn_danger_lanes()

func _clear_kinetic_telegraphs() -> void:
	for n in active_telegraph_nodes:
		if is_instance_valid(n):
			n.queue_free()
	active_telegraph_nodes.clear()

func _rebuild_active_telegraphs() -> void:
	_clear_kinetic_telegraphs()
	_last_hover_preview_key = ""
	if fx_layer == null:
		return
	# 1. Floor trajectory telegraphs + ①/② turn waypoints for every actively rolling / gliding entity!
	for e in entities:
		if int(e.get("hp", 0)) <= 0 or not e.has("kinetic"):
			continue
		var k: Dictionary = e["kinetic"]
		if int(k.get("momentum", 0)) <= 0:
			continue
		var ep: Vector2i = e["pos"]
		if not visible_tiles.has(ep):
			continue
		var pred: Dictionary = KineticPhys.predict_turn_segmented_path(
			ep, k, walls, chasms, surfaces, entities, e, doors, elevation, ramps, liquid_volume
		)
		var pts: Array = pred["points"]
		if pts.size() >= 2:
			var tl := Line2D.new()
			tl.width = 11.0
			var is_b: bool = (str(e.get("prop_kind", "")) == "BOULDER")
			var tl_col: Color = Color(0.99, 0.75, 0.14, 0.92) if is_b else Color(0.38, 0.85, 1.0, 0.90)
			tl.default_color = tl_col
			_apply_telegraph_mat(tl, tl_col, 3.1 if is_b else 2.5)
			tl.z_index = 16
			var wpts := PackedVector2Array()
			for p in pts:
				wpts.append(_grid_to_world(p) + Vector2(0.0, _elev_y_offset(_get_elev(p))))
			tl.points = wpts
			fx_layer.add_child(tl)
			active_telegraph_nodes.append(tl)

			# Turn boundary markers ①, ②, ③ along active roll path
			for tm in pred.get("turn_marks", []):
				var tpos: Vector2i = tm["pos"]
				var ml := Label.new()
				ml.text = _turn_circle_glyph(int(tm["turn"]))
				ml.add_theme_font_size_override("font_size", 14)
				ml.add_theme_color_override("font_color", Color("#fef08a"))
				_style_outlined_label(ml, 4)
				ml.position = _grid_to_world(tpos) + Vector2(-7.0, -18.0 + _elev_y_offset(_get_elev(tpos)))
				ml.z_index = 20
				fx_layer.add_child(ml)
				active_telegraph_nodes.append(ml)

			# Floating status tag right above the moving prop
			var badge := Label.new()
			var eff_f: int = KineticPhys.compute_effective_force(k)
			badge.text = "🪨 ▸ %dt · F%d" % [int(pred["total_turns"]), eff_f] if is_b else "💨 ▸ %dt" % int(pred["total_turns"])
			badge.add_theme_font_size_override("font_size", 12)
			badge.add_theme_color_override("font_color", Color("#fde047") if is_b else Color("#7dd3fc"))
			_style_outlined_label(badge, 4)
			badge.position = _grid_to_world(ep) + Vector2(-34.0, -48.0 + _elev_y_offset(_get_elev(ep)))
			badge.z_index = 22
			fx_layer.add_child(badge)
			active_telegraph_nodes.append(badge)

	# 2. Glowing ember chevrons showing which unburned OIL tiles an active Fire Wavefront will consume next turn!
	var marked_oil: Dictionary = {}
	for fp in active_fire_fronts.keys():
		if str(surfaces.get(fp, "")) != "BURNING":
			continue
		var fe: int = _get_elev(fp)
		for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
			var np: Vector2i = fp + d
			if marked_oil.has(np) or str(surfaces.get(np, "")) != "OIL" or not visible_tiles.has(np):
				continue
			var conn: Dictionary = KineticPhys._oil_edge_connected(fp, np, d, fe, elevation, ramps, active_waterfall_edges)
			if not bool(conn["connected"]):
				continue
			marked_oil[np] = true
			var flbl := Label.new()
			flbl.text = "🔥▸"
			flbl.add_theme_font_size_override("font_size", 13)
			flbl.add_theme_color_override("font_color", Color("#fb923c"))
			_style_outlined_label(flbl, 4)
			flbl.position = _grid_to_world(np) + Vector2(-12.0, -14.0 + _elev_y_offset(_get_elev(np)))
			flbl.z_index = 19
			fx_layer.add_child(flbl)
			active_telegraph_nodes.append(flbl)

	# 2b. Live Fuse Blast-Zone Telegraphs for any Oil Cask about to detonate!
	var pp_tel: Vector2i = player_ent.get("pos", Vector2i(-99, -99))
	for fc in entities:
		if int(fc.get("hp", 0)) <= 0 or str(fc.get("prop_kind", "")) != "OIL_CASK":
			continue
		var ft_rem: int = int(fc.get("fuse_turns", 0))
		if ft_rem <= 0:
			continue
		var fcp: Vector2i = fc["pos"]
		if not visible_tiles.has(fcp):
			continue
		var f_tiles: Array[Vector2i] = _collect_fire_chain_danger_tiles(elemental.get_blast_tiles(fcp, 1))
		for ft_p in f_tiles:
			if walls.has(ft_p):
				continue
			var fnode := _make_danger_tile_node(ft_p, Color(0.98, 0.36, 0.12, 0.24), Color(1.0, 0.62, 0.18, 0.85), ft_p == pp_tel)
			_add_danger_overlay_node(fnode)
			active_telegraph_nodes.append(fnode)
		var fbadge := Label.new()
		fbadge.text = "💥 BLOWS (%dt)!" % ft_rem
		fbadge.add_theme_font_size_override("font_size", 11)
		fbadge.add_theme_color_override("font_color", Color("#fca5a5") if f_tiles.has(pp_tel) else Color("#fde047"))
		_style_outlined_label(fbadge, 4)
		fbadge.position = _grid_to_world(fcp) + Vector2(-42.0, -48.0 + _elev_y_offset(_get_elev(fcp)))
		fbadge.z_index = 23
		fx_layer.add_child(fbadge)
		active_telegraph_nodes.append(fbadge)

	# 3. World-Space Enemy Intent Telegraphs, Shield-Warden Facing Arcs & Brittle Indicators!
	var closed_d_tel: Dictionary = _get_closed_doors_dict()
	for em in entities:
		if int(em.get("hp", 0)) <= 0 or em.get("kind") != "MONSTER":
			continue
		var emp: Vector2i = em["pos"]
		if not visible_tiles.has(emp):
			continue
		var em_w: Vector2 = _grid_to_world(emp) + Vector2(0.0, _elev_y_offset(_get_elev(emp)))

		# Directional Iron Shield Arc on Shield-Wardens (shows exact side that blocks frontal shoves!)
		if em.has("shield_dir") and int(em.get("brittle_turns", 0)) <= 0:
			var sdir: Vector2i = em["shield_dir"]
			if sdir != Vector2i.ZERO:
				var s_line := Line2D.new()
				s_line.width = 4.5
				s_line.default_color = Color("#fbbf24")
				s_line.z_index = 18
				var fvec := Vector2(float(sdir.x), float(sdir.y)).normalized()
				var pvec := Vector2(-fvec.y, fvec.x)
				var s_center: Vector2 = em_w + fvec * 19.0 + Vector2(0.0, 6.0)
				s_line.points = PackedVector2Array([s_center - pvec * 14.0, s_center + fvec * 4.0, s_center + pvec * 14.0])
				fx_layer.add_child(s_line)
				active_telegraph_nodes.append(s_line)

		# Brittle Cryo-Shatter Status Badge
		if int(em.get("brittle_turns", 0)) > 0:
			var blbl := Label.new()
			blbl.text = "❄ BRITTLE 2×"
			blbl.add_theme_font_size_override("font_size", 11)
			blbl.add_theme_color_override("font_color", Color("#67e8f9"))
			_style_outlined_label(blbl, 4)
			blbl.position = em_w + Vector2(-34.0, -56.0)
			blbl.z_index = 23
			fx_layer.add_child(blbl)
			active_telegraph_nodes.append(blbl)

		var intent: Dictionary = em.get("intent", {})
		if intent.is_empty():
			continue
		var ikind: String = str(intent.get("kind", ""))
		var ibadge_txt: String = str(intent.get("label", ""))
		var ibadge_col: Color = Color("#f87171")
		if ikind == "MARKSMAN_SHOT":
			var s_dir: Vector2i = intent.get("dir", Vector2i(-1, 0))
			var tr: Dictionary = SpellStack.trace_beam(emp, s_dir, 8, walls, entities, closed_d_tel, true, em)
			var bpts: Array = tr.get("path", [])
			if bpts.size() >= 2:
				var ml_line := Line2D.new()
				ml_line.width = 7.5
				var m_col := Color(0.98, 0.28, 0.28, 0.88)
				ml_line.default_color = m_col
				_apply_telegraph_mat(ml_line, m_col, 3.6)
				ml_line.z_index = 17
				var mwpts := PackedVector2Array()
				for p in bpts:
					mwpts.append(_grid_to_world(p) + Vector2(0.0, _elev_y_offset(_get_elev(p))))
				ml_line.points = mwpts
				fx_layer.add_child(ml_line)
				active_telegraph_nodes.append(ml_line)
			# Highlight collateral 3x3 blast / rockfall zone if Marksman's locked shot will hit a volatile Cask, Brazier, Keg or Pillar!
			var m_hits: Array = tr.get("hits", [])
			if m_hits.size() > 0:
				var mh0: Dictionary = m_hits[0]
				var mh_pk: String = str(mh0.get("prop_kind", ""))
				if mh_pk in ["OIL_CASK", "BRAZIER", "CRUMBLING_PILLAR"] or bool(mh0.get("volatile_keg", false)):
					var m_dtiles: Array[Vector2i] = elemental.get_blast_tiles(mh0["pos"], 1)
					if mh_pk != "CRUMBLING_PILLAR":
						m_dtiles = _collect_fire_chain_danger_tiles(m_dtiles)
					for mdp in m_dtiles:
						if walls.has(mdp):
							continue
						var mdn := _make_danger_tile_node(mdp, Color(0.98, 0.36, 0.14, 0.22), Color(1.0, 0.56, 0.20, 0.82), mdp == pp_tel)
						_add_danger_overlay_node(mdn)
						active_telegraph_nodes.append(mdn)
			ibadge_txt = "🎯 SHOT ▸"
			ibadge_col = Color("#fca5a5")
		elif ikind == "BRUTE_CHARGE":
			var c_dir: Vector2i = intent.get("dir", Vector2i(-1, 0))
			var c_dist: int = int(intent.get("dist", 3))
			var cwpts := PackedVector2Array([em_w])
			var cur_c: Vector2i = emp
			for _ci in range(c_dist):
				var nxt_c: Vector2i = cur_c + c_dir
				if walls.has(nxt_c):
					break
				cur_c = nxt_c
				cwpts.append(_grid_to_world(cur_c) + Vector2(0.0, _elev_y_offset(_get_elev(cur_c))))
			if cwpts.size() >= 2:
				var cl_line := Line2D.new()
				cl_line.width = 11.0
				var c_col := Color(0.98, 0.52, 0.14, 0.88)
				cl_line.default_color = c_col
				_apply_telegraph_mat(cl_line, c_col, 3.2)
				cl_line.z_index = 17
				cl_line.points = cwpts
				fx_layer.add_child(cl_line)
				active_telegraph_nodes.append(cl_line)
			ibadge_txt = "🐂 CHARGE ▸"
			ibadge_col = Color("#fb923c")
		elif ikind == "SHIELD_BASH":
			var bd: Vector2i = intent.get("dir", Vector2i(-1, 0))
			var btp: Vector2i = emp + bd
			var bw: Vector2 = _grid_to_world(btp) + Vector2(0.0, _elev_y_offset(_get_elev(btp)))
			var bl := Line2D.new()
			bl.width = 9.0
			bl.default_color = Color(0.98, 0.78, 0.22, 0.85)
			_apply_telegraph_mat(bl, bl.default_color, 2.8)
			bl.z_index = 17
			bl.points = PackedVector2Array([em_w, bw])
			fx_layer.add_child(bl)
			active_telegraph_nodes.append(bl)
			ibadge_txt = "🛡 BASH ▸"
			ibadge_col = Color("#fbbf24")
		elif ikind == "POWDER_TOSS":
			var ttp: Vector2i = intent.get("target_pos", emp)
			var tw_p: Vector2 = _grid_to_world(ttp) + Vector2(0.0, _elev_y_offset(_get_elev(ttp)))
			var pl := Line2D.new()
			pl.width = 5.5
			pl.default_color = Color(0.75, 0.95, 0.30, 0.82)
			_apply_telegraph_mat(pl, pl.default_color, 2.4)
			pl.z_index = 17
			pl.points = PackedVector2Array([em_w, (em_w + tw_p) * 0.5 + Vector2(0.0, -18.0), tw_p])
			fx_layer.add_child(pl)
			active_telegraph_nodes.append(pl)
			var tlbl := Label.new()
			tlbl.text = "💣"
			tlbl.add_theme_font_size_override("font_size", 14)
			tlbl.position = tw_p + Vector2(-9.0, -12.0)
			tlbl.z_index = 20
			fx_layer.add_child(tlbl)
			active_telegraph_nodes.append(tlbl)
			ibadge_txt = "💣 OIL+GAS"
			ibadge_col = Color("#bef264")
		elif ikind == "ZEALOT_CAST":
			var zelem: String = str(intent.get("elem", "LIGHTNING"))
			var zcol: Color = Color(0.22, 0.78, 1.0, 0.90) if zelem == "LIGHTNING" else Color(1.0, 0.45, 0.14, 0.90)
			if zelem == "LIGHTNING":
				var zdir: Vector2i = intent.get("dir", Vector2i(-1, 0))
				var ztr: Dictionary = SpellStack.trace_beam(emp, zdir, 9, walls, entities, closed_d_tel, true, em)
				var zpts: Array = ztr.get("path", [])
				if zpts.size() >= 2:
					var zl := Line2D.new()
					zl.width = 8.0
					zl.default_color = zcol
					_apply_telegraph_mat(zl, zcol, 3.8)
					zl.z_index = 17
					var zwpts := PackedVector2Array()
					for zp in zpts:
						zwpts.append(_grid_to_world(zp) + Vector2(0.0, _elev_y_offset(_get_elev(zp))))
					zl.points = zwpts
					fx_layer.add_child(zl)
					active_telegraph_nodes.append(zl)
				# Highlight water conduction, Anvil arcs, and volatile Cask/Gas blasts triggered by Zealot's Chain Bolt!
				var z_shock: Dictionary = {}
				var z_bseeds: Array[Vector2i] = []
				for zp in zpts:
					if air_gases.has(zp):
						z_bseeds.append(zp)
					if is_tile_conductive_surface(zp) and not z_shock.has(zp):
						var znet: Array[Vector2i] = get_conductive_network(zp, false)
						if znet.size() >= 2 or is_foundry_metal_plate_at(zp):
							for znw in znet:
								z_shock[znw] = true
				var z_hits: Array = ztr.get("hits", [])
				if z_hits.size() > 0:
					var zh0: Dictionary = z_hits[0]
					var zh_pk: String = str(zh0.get("prop_kind", ""))
					if zh_pk == "OIL_CASK" or bool(zh0.get("volatile_keg", false)):
						for zbt in elemental.get_blast_tiles(zh0["pos"], 1):
							z_bseeds.append(zbt)
					elif zh_pk == "FORGE_ANVIL":
						for zap in elemental.get_anvil_discharge_tiles(zh0["pos"]):
							z_shock[zap] = true
				for zsk in z_shock.keys():
					if walls.has(zsk):
						continue
					var zsn := _make_danger_tile_node(zsk, Color(0.20, 0.75, 1.0, 0.20), Color(0.45, 0.88, 1.0, 0.78), zsk == pp_tel)
					_add_danger_overlay_node(zsn)
					active_telegraph_nodes.append(zsn)
				if not z_bseeds.is_empty():
					for zbp in _collect_fire_chain_danger_tiles(z_bseeds):
						if walls.has(zbp):
							continue
						var zbn := _make_danger_tile_node(zbp, Color(0.98, 0.36, 0.14, 0.22), Color(1.0, 0.56, 0.20, 0.82), zbp == pp_tel)
						_add_danger_overlay_node(zbn)
						active_telegraph_nodes.append(zbn)
				ibadge_txt = "⚡ ARC (STACK)"
				ibadge_col = Color("#38bdf8")
			else:
				var ztp: Vector2i = intent.get("target_pos", emp)
				var ztw: Vector2 = _grid_to_world(ztp) + Vector2(0.0, _elev_y_offset(_get_elev(ztp)))
				var zfl := Line2D.new()
				zfl.width = 6.5
				zfl.default_color = zcol
				_apply_telegraph_mat(zfl, zcol, 3.0)
				zfl.z_index = 17
				zfl.points = PackedVector2Array([em_w, ztw])
				fx_layer.add_child(zfl)
				active_telegraph_nodes.append(zfl)
				var zf_seeds: Array[Vector2i] = [ztp]
				var zf_ent: Dictionary = _get_entity_at(ztp)
				if not zf_ent.is_empty() and (str(zf_ent.get("prop_kind", "")) in ["OIL_CASK", "BRAZIER"] or bool(zf_ent.get("volatile_keg", false))):
					zf_seeds = elemental.get_blast_tiles(ztp, 1)
				for zfp in _collect_fire_chain_danger_tiles(zf_seeds):
					if walls.has(zfp):
						continue
					var zfn := _make_danger_tile_node(zfp, Color(0.98, 0.36, 0.14, 0.22), Color(1.0, 0.56, 0.20, 0.82), zfp == pp_tel)
					_add_danger_overlay_node(zfn)
					active_telegraph_nodes.append(zfn)
				ibadge_txt = "🔥 PYRE (STACK)"
				ibadge_col = Color("#fb923c")

		if ibadge_txt != "":
			var ilbl := Label.new()
			ilbl.text = ibadge_txt
			ilbl.add_theme_font_size_override("font_size", 11)
			ilbl.add_theme_color_override("font_color", ibadge_col)
			_style_outlined_label(ilbl, 4)
			ilbl.position = em_w + Vector2(-34.0, -44.0)
			ilbl.z_index = 22
			fx_layer.add_child(ilbl)
			active_telegraph_nodes.append(ilbl)

func _update_alert_badge(ent: Dictionary) -> void:
	enemy_ai.update_alert_badge(ent)
	if living != null and living.is_active_foundry() and str(ent.get("alert", "UNWARY")) == "HOSTILE":
		living.on_overseer_aggro(ent)
	if ui != null and bool(ent.get("is_overseer", false)) and str(ent.get("alert", "UNWARY")) == "HOSTILE" and (boss_bar_panel == null or not boss_bar_panel.visible):
		ui.refresh_boss_bar()

func record_chain_event(event_kind: String, payload: Dictionary = {}) -> void:
	if emergent_chains != null:
		emergent_chains.record_event(event_kind, payload)


func _infer_chain_kill_context(ent: Dictionary, label_txt: String, is_kinetic: bool) -> Dictionary:
	var explicit_src: String = str(ent.get("_last_chain_source", "")).strip_edges()
	var up_lbl: String = label_txt.to_upper()
	var env_markers: Array[String] = [
		"PISTON", "FORGE CRUSH", "CRUSH", "CHANDELIER", "PENDULUM", "LADLE",
		"DOMINO", "PILLAR", "ROCKFALL", "CHASM", "ABYSS", "PLUNGE", "BRIDGE",
		"SLICED", "THERMAL", "QUENCH", "STEAM", "ANVIL", "ARC", "ZAP",
		"SCORCH", "BURN", "OIL", "BLAST", "KEG", "CASK", "DETONAT", "SLAG",
		"TRAP", "FLAME JET", "SPIKE", "SAW", "SHUTTLE", "CARRIAGE", "WALL",
		"SMASH", "BOUNCE", "HARD LANDING", "FALL", "SHOCK", "ELECTR", "ACID",
		"CORROS", "FROST", "SHATTER", "DEFLECT", "REFLECT", "RICOCHET",
		"CALTROPS", "GAS", "ELECTROCUT", "IGNIT",
	]
	var is_env: bool = not explicit_src.is_empty()
	if not is_env:
		for mkr in env_markers:
			if up_lbl.find(mkr) != -1:
				is_env = true
				break
	if not is_env and is_kinetic:
		is_env = true
	var is_direct_wpn: bool = false
	if not is_env:
		var direct_markers: Array[String] = [
			"SWEET-SPOT", "PARRY RIPOSTE", "PUNISH CRIT", "AIR EXECUTION",
			"BACKSTAB", "FLANK CRIT", "LUCKY CRIT", "SPARK -", "SLASH", "CLEAVE",
		]
		for dm in direct_markers:
			if up_lbl.find(dm) != -1:
				is_direct_wpn = true
				break
		if not is_direct_wpn and up_lbl.begins_with("-"):
			is_direct_wpn = true
	var src_tag: String = explicit_src
	if src_tag.is_empty():
		if up_lbl.find("ANVIL") != -1 or up_lbl.find("ARC") != -1 or up_lbl.find("ZAP") != -1 or up_lbl.find("SHOCK") != -1 or up_lbl.find("ELECTR") != -1:
			src_tag = "ANVIL_DISCHARGE"
		elif up_lbl.find("THERMAL") != -1 or up_lbl.find("QUENCH") != -1 or up_lbl.find("STEAM") != -1 or up_lbl.find("SLAG") != -1:
			src_tag = "THERMAL_SHOCK"
		elif up_lbl.find("CHANDELIER") != -1 or up_lbl.find("PENDULUM") != -1:
			src_tag = "CHANDELIER"
		elif up_lbl.find("PILLAR") != -1 or up_lbl.find("DOMINO") != -1:
			src_tag = "PILLAR_COLLAPSE"
		elif up_lbl.find("PISTON") != -1 or up_lbl.find("CRUSH") != -1:
			src_tag = "PISTON_CRUSH"
		elif up_lbl.find("CHASM") != -1 or up_lbl.find("ABYSS") != -1 or up_lbl.find("PLUNGE") != -1 or up_lbl.find("BULL-DROP") != -1:
			src_tag = "CHASM_DROP"
		elif up_lbl.find("DEFLECT") != -1 or up_lbl.find("REFLECT") != -1 or up_lbl.find("RICOCHET") != -1:
			src_tag = "DEFLECT"
		elif up_lbl.find("CASK") != -1 or up_lbl.find("KEG") != -1 or up_lbl.find("BLAST") != -1 or up_lbl.find("DETONAT") != -1:
			src_tag = "EXPLOSION"
		elif up_lbl.find("BURN") != -1 or up_lbl.find("FIRE") != -1 or up_lbl.find("SCORCH") != -1 or up_lbl.find("FLAME") != -1 or up_lbl.find("IGNIT") != -1:
			src_tag = "FIRE"
		elif up_lbl.find("ACID") != -1 or up_lbl.find("CORROS") != -1:
			src_tag = "ACID"
		elif up_lbl.find("ROCKFALL") != -1:
			src_tag = "ROCKFALL"
		elif up_lbl.find("SPIKE") != -1 or up_lbl.find("CALTROPS") != -1:
			src_tag = "SPIKE"
		elif up_lbl.find("GAS") != -1:
			src_tag = "GAS"
		elif up_lbl.find("SHATTER") != -1 or up_lbl.find("FROST") != -1:
			src_tag = "SHATTER"
		elif up_lbl.find("BRIDGE") != -1 or up_lbl.find("LEDGE") != -1:
			src_tag = "COLLAPSE"
		elif up_lbl.find("SAW") != -1 or up_lbl.find("SHUTTLE") != -1 or up_lbl.find("CARRIAGE") != -1:
			src_tag = "SAW_CARRIAGE"
		elif up_lbl.find("WALL") != -1 or up_lbl.find("SMASH") != -1 or up_lbl.find("BOUNCE") != -1 or up_lbl.find("HARD LANDING") != -1 or up_lbl.find("FALL") != -1:
			src_tag = "IMPACT"
		elif not is_direct_wpn and is_kinetic:
			src_tag = "KINETIC_IMPACT"
		elif is_env:
			src_tag = "HAZARD"
	src_tag = EmergentChainTracker.sanitize_gothic_text(src_tag)
	return {"source": src_tag, "is_direct_weapon": is_direct_wpn}


func _damage_player_hazard(raw_dmg: int, col: Color, label_fmt: String, is_fire: bool = false, is_collateral: bool = false) -> void:
	if int(player_ent.get("hp", 0)) <= 0:
		return
	if is_sandbox_mode and sandbox != null and (sandbox.health_mode == "INVINCIBLE" or sandbox.is_demo_active()):
		if not sandbox.is_demo_active():
			_spawn_popup(player_ent["pos"], "INVINCIBLE (0 DMG)", Color("#fde047"))
		return
	if is_map_maker_mode and map_maker != null and (map_maker.is_editing or map_maker.god_mode):
		if not map_maker.is_editing:
			_spawn_popup(player_ent["pos"], "GOD MODE (0 DMG)", Color("#fde047"))
		return
	if realtime_mode and realtime != null and realtime.is_player_invulnerable():
		_spawn_popup(player_ent["pos"], "⚡ DODGED!", Color("#38bdf8"))
		return
	var dmg: int = raw_dmg
	if int(player_ent.get("con", 3)) >= 4 and dmg > 1:
		dmg -= 1
	if is_collateral:
		var cm_ref = CombatMathScript.new()
		if cm_ref != null and cm_ref.has_method("apply_collateral_plate_mitigation"):
			dmg = int(cm_ref.call("apply_collateral_plate_mitigation", hero_data, player_ent, dmg, is_collateral))
		if dmg <= 0:
			_spawn_popup(player_ent["pos"], "PLATE DEFLECTED!", Color("#94a3b8"))
			return
	var ward: int = int(player_ent.get("ward", 0))
	if ward > 0:
		var absorbed: int = mini(ward, dmg)
		player_ent["ward"] = ward - absorbed
		dmg -= absorbed
		if dmg <= 0:
			_spawn_popup(player_ent["pos"], "🛡 WARD ABSORBED (%d)" % absorbed, Color("#38bdf8"))
			return
	shake_strength = maxf(shake_strength, 4.5 if depth == 1 else 5.8)
	if realtime_mode and realtime != null and realtime.apex != null and realtime.apex.nyx != null:
		realtime.apex.nyx.on_player_damaged()
	if is_sandbox_mode and sandbox != null and sandbox.health_mode == "AUTO_HEAL":
		var clamped_dmg: int = mini(dmg, maxi(0, int(player_ent["hp"]) - 1))
		_damage_entity(player_ent, clamped_dmg, col, label_fmt % dmg)
		sandbox.on_player_damaged(dmg)
		return
	_damage_entity(player_ent, dmg, col, label_fmt % dmg)
	if is_sandbox_mode and sandbox != null:
		sandbox.on_player_damaged(dmg)
	if int(player_ent["hp"]) <= 0:
		if is_sandbox_mode and sandbox != null:
			sandbox.reset_full_arena(true)
			return
		if is_map_maker_mode and map_maker != null:
			if map_maker.has_method("on_playtest_death"):
				map_maker.call("on_playtest_death", player_ent.get("pos", Vector2i(-1, -1)), "hazard")
			map_maker.reset_playtest()
			return
		_play_hero_voice("hazard_backfire", "Well... that backfired.")
		_log("☠ You were felled by your own Crucible physics!")
		_show_chronicle_modal(false)

func _set_air_gas(p: Vector2i, kind: String = "EXPLOSIVE_GAS", turns: int = 5) -> void: elemental.set_air_gas(p, kind, turns)
func _clear_air_gas(p: Vector2i) -> void: elemental.clear_air_gas(p)
func _push_air_gases_in_dir(origin: Vector2i, wdir: Vector2i, radius: int = 1) -> int: return elemental.push_air_gases_in_dir(origin, wdir, radius)
func _detonate_explosive_gas(start_p: Vector2i, dmg: int = 12, chain_ctx: Dictionary = {}) -> void:
	elemental.detonate_explosive_gas(start_p, dmg, chain_ctx)
	_kick_ladle_pendulum_3d(_grid_to_world(start_p), 1.0)
func _apply_brittle(ent: Dictionary, turns: int = 2) -> void: elemental.apply_brittle(ent, turns)
func _apply_acid_corrosion(p: Vector2i, ent: Dictionary) -> void: elemental.apply_acid_corrosion(p, ent)
func _splash_basin_liquid(center: Vector2i) -> int: return elemental.splash_basin_liquid(center)

func _detonate_powder_bearer(ent: Dictionary) -> void:
	if ent.is_empty() or bool(ent.get("keg_detonated", false)):
		return
	ent["keg_detonated"] = true
	var kp: Vector2i = ent["pos"]
	combo.register_link("LIVE KEG DETONATION")
	_spawn_popup(kp, "KEG DETONATED!", Color("#fb923c"))
	_log("💣 %s's volatile powder keg exploded!" % str(ent.get("name", "Powder-Bearer")))
	if not walls.has(kp) and not chasms.has(kp) and str(surfaces.get(kp, "")) == "":
		surfaces[kp] = "OIL"
		liquid_volume[kp] = 2
	ent["hp"] = 0
	if not bool(ent.get("dead_handled", false)):
		ent["dead_handled"] = true
		if ent.get("kind") == "MONSTER":
			monsters_slain += 1
			floor_kills += 1
			_log("☠ Slain %s!" % ent["name"])
			record_chain_event("EXPLOSION", {"pos": kp, "source": "POWDER_BEARER"})
			if emergent_chains != null:
				emergent_chains.on_entity_killed(ent, "KEG_DETONATION", "KEG DETONATED!", false)
		var raw_sarr: Variant = ent.get("stasis_arrow")
		if is_instance_valid(raw_sarr):
			(raw_sarr as Node).queue_free()
		ent.erase("stasis_arrow")
		entities.erase(ent)
		_play_death_dissolve(ent)
		if bool(ent.get("is_overseer", false)):
			_on_overseer_slain(ent)
	_trigger_fire_explosion(kp, 1, 12)

func _damage_entity(ent: Dictionary, dmg: int, color: Color, label_txt: String, is_kinetic: bool = false) -> void:
	var final_dmg: int = dmg
	var final_lbl: String = label_txt
	var final_col: Color = color
	var kinetic_hit: bool = is_kinetic or label_txt.contains("SLAM") or label_txt.contains("CRUSH") or label_txt.contains("DOMINO") or label_txt.contains("FALL") or label_txt.contains("SHOCK") or label_txt.contains("REBOUND") or label_txt.contains("ROCKFALL")
	if kinetic_hit and int(ent.get("brittle_turns", 0)) > 0 and final_dmg > 0 and final_dmg < 500:
		ent["brittle_turns"] = 0
		final_dmg *= 2
		final_col = Color("#67e8f9")
		final_lbl = "❄ SHATTER 2× (-%d)" % final_dmg
		combo.register_link("BRITTLE SHATTER")
		if sfx != null:
			sfx.play_at("ice_shatter", ent.get("wpos", _grid_to_world(ent["pos"])), -4.5)
		_spawn_hit_sparks(ent["pos"], Color("#67e8f9"), 16)
		_log("❄ CRYO-SHATTER! Brittle %s shattered for %d damage!" % [str(ent.get("name", "target")), final_dmg])
	ent["hp"] = int(ent["hp"]) - final_dmg
	ent["_last_dmg_label"] = final_lbl
	if wow != null:
		wow.on_entity_damaged(ent, final_dmg, final_lbl)
	if living != null and final_dmg > 0 and living.is_active_foundry():
		living.on_entity_damaged(ent, final_dmg, final_lbl)
		if _autonomous_env_depth == 0 and ent.get("pos") is Vector2i:
			living.notify_combat_noise(ent["pos"] as Vector2i, 9.0)
	if ent.get("kind") == "PLAYER" and final_dmg > 0:
		floor_dmg_taken += final_dmg
		if realtime_mode and realtime != null:
			realtime.interrupt_action_channel("INTERRUPTED!")
		var hp_now_v: int = int(ent.get("hp", 0))
		var max_hp_v: int = maxi(1, int(ent.get("max_hp", 1)))
		if hp_now_v > 0 and hp_now_v <= int(ceil(float(max_hp_v) * 0.30)) and not has_crown and not _voice_low_spark_played_floor and _can_play_narrative_voice():
			_voice_low_spark_played_floor = true
			if sfx != null and sfx.has_method("play_voice_line"):
				var p_w_ls: Vector2 = ent.get("wpos", Vector2.ZERO) if ent.get("wpos") is Vector2 else Vector2.ZERO
				sfx.call("play_voice_line", "gideon_low_spark_01", p_w_ls, {"hero_id": str(hero_data.get("id", "sun_vanguard")), "depth": depth})
			if wow_ui != null and wow_ui.has_method("show_tether_whisper"):
				wow_ui.show_tether_whisper("Careful! If your vessel breaks, the spark scatters before it reaches the vault!", 4.8)
	elif ent.get("kind") == "MONSTER" and final_dmg > 0 and _autonomous_env_depth == 0:
		ent["player_touched_t"] = maxf(float(ent.get("player_touched_t", 0.0)), 6.0)
	_spawn_popup(ent["pos"], final_lbl, final_col)
	if ent.get("rig3d") != null and is_instance_valid(ent["rig3d"]):
		var r3: CharacterRig3D = ent["rig3d"]
		var imp_dir := Vector2.ZERO
		if ent.get("kind") != "PLAYER" and not player_ent.is_empty():
			var ew_h: Vector2 = ent.get("wpos", Vector2(float(ent["pos"].x) * 48.0, float(ent["pos"].y) * 48.0))
			var pw_h: Vector2 = player_ent.get("wpos", Vector2(float(player_ent["pos"].x) * 48.0, float(player_ent["pos"].y) * 48.0))
			if ew_h.distance_squared_to(pw_h) > 1.0:
				imp_dir = (ew_h - pw_h).normalized()
		elif ent.get("vel") is Vector2 and (ent["vel"] as Vector2).length_squared() > 4.0:
			imp_dir = (ent["vel"] as Vector2).normalized()
		r3.play_hit(imp_dir, final_dmg >= 7 or kinetic_hit)
		if ent.get("kind") == "PLAYER" and final_dmg > 0 and ui != null:
			ui.trigger_portrait_expression("HEAVY_HIT" if (final_dmg >= 7 or kinetic_hit) else "HIT", clampf(float(final_dmg) / 8.0, 0.65, 1.25), imp_dir.x)
	if ent.get("sprite") != null and is_instance_valid(ent["sprite"]):
		var spr: Sprite2D = ent["sprite"]
		spr.modulate = Color(1.70, 1.44, 1.38, 1.0)
		var recoil_rot: float = rng.randf_range(-11.0, 11.0)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(spr, "modulate", Color.WHITE, 0.15)
		tw.tween_property(spr, "rotation_degrees", recoil_rot, 0.05).set_ease(Tween.EASE_OUT)
		tw.chain().tween_property(spr, "rotation_degrees", 0.0, 0.12).set_ease(Tween.EASE_IN_OUT)
	if ent.get("hp_fill") != null and is_instance_valid(ent["hp_fill"]):
		var fill: ColorRect = ent["hp_fill"]
		var pct: float = clampf(float(ent["hp"]) / maxf(1.0, float(ent.get("max_hp", 1))), 0.0, 1.0)
		var target_w: float = 38.0 * pct
		fill.size.x = target_w
		if ent.get("hp_trail") != null and is_instance_valid(ent["hp_trail"]):
			var trl: ColorRect = ent["hp_trail"]
			var dtw := create_tween()
			dtw.tween_property(trl, "size:x", target_w, 0.42).set_delay(0.18).set_ease(Tween.EASE_OUT)
	if int(ent["hp"]) <= 0 and ent["kind"] != "PLAYER":
		if bool(ent.get("dead_handled", false)):
			entities.erase(ent)
			return
		if ent["kind"] == "PROP" and str(ent.get("prop_kind", "")) == "CRUMBLING_PILLAR" and not bool(ent.get("collapsed", false)):
			_collapse_pillar(ent, last_move_dir if last_move_dir != Vector2i.ZERO else Vector2i(0, 1))
			return
		if ent["kind"] == "PROP" and str(ent.get("prop_kind", "")) == "OIL_CASK" and not bool(ent.get("ruptured", false)) and not chasms.has(ent["pos"]):
			_rupture_oil_cask_at(ent, ent["pos"], false)
			return
		if bool(ent.get("volatile_keg", false)) and not bool(ent.get("keg_detonated", false)):
			_detonate_powder_bearer(ent)
			return
		ent["dead_handled"] = true
		if is_sandbox_mode and sandbox != null:
			sandbox.on_entity_destroyed(ent)
		var pos_dead: Vector2i = ent["pos"]
		var dead_wpos: Vector2 = ent.get("wpos", _grid_to_world(pos_dead)) as Vector2
		var arch: String = str(ent.get("archetype", ""))
		var was_monster: bool = (ent["kind"] == "MONSTER")
		var was_prop: bool = (ent["kind"] == "PROP")
		var was_brazier: bool = (was_prop and str(ent.get("prop_kind", "")) == "BRAZIER")
		var is_chasm_drop: bool = chasms.has(pos_dead) or label_txt.contains("CHASM") or label_txt.contains("BULL-DROP") or label_txt.contains("PLUNGE")
		var wow_chasm_handled: bool = false
		if is_chasm_drop and wow != null:
			var raw_last_solid: Variant = ent.get("_last_solid_tile", ent.get("last_solid_tile", Vector2i(-1, -1)))
			var last_solid: Vector2i = (raw_last_solid as Vector2i) if (raw_last_solid is Vector2i) else Vector2i(-1, -1)
			wow_chasm_handled = wow.on_chasm_drop(ent, pos_dead, last_solid)
		if sfx != null:
			if is_chasm_drop:
				sfx.play_at("chasm_fall", dead_wpos, -5.5, 1.0, true)
				if not wow_chasm_handled and is_inside_tree() and (was_monster or was_prop):
					_pending_chasm_splash_sfx.append({"t": 0.55, "pos": dead_wpos})
			elif was_monster:
				var is_rt_melee: bool = realtime_mode and (label_txt.begins_with("-") or label_txt.contains("BACKSTAB") or label_txt.contains("FLANK CRIT") or label_txt.contains("AIR EXECUTION"))
				var is_major_foe: bool = bool(ent.get("is_overseer", false)) or arch == "BOSS"
				if not is_rt_melee and not bool(ent.get("_melee_kill_sfx_played", false)):
					sfx.play_at("enemy_death", dead_wpos, -7.5)
					if not is_major_foe and _autonomous_env_depth == 0:
						sfx.play_at("enemy_kill", dead_wpos, -9.0)
		if was_monster:
			monsters_slain += 1
			floor_kills += 1
			if realtime_mode and realtime != null:
				realtime.refund_focus(18.0)
		var raw_sarr: Variant = ent.get("stasis_arrow")
		if is_instance_valid(raw_sarr):
			(raw_sarr as Node).queue_free()
		ent.erase("stasis_arrow")
		entities.erase(ent)
		if was_prop:
			mark_nav_dirty()
		_play_death_dissolve(ent)
		if was_monster:
			_log("☠ Slain %s!" % ent["name"])
			if emergent_chains != null:
				var kc: Dictionary = _infer_chain_kill_context(ent, final_lbl, is_kinetic)
				emergent_chains.on_entity_killed(ent, str(kc.get("source", "")), final_lbl, bool(kc.get("is_direct_weapon", false)))
			if bool(ent.get("is_overseer", false)):
				_on_overseer_slain(ent)
				refill_random_depleted_belt_charge(pos_dead)
			elif arch in ["ORC", "SHIELD_WARDEN", "FOUNDRY_BRUTE"] and rng.randf() <= 0.35:
				refill_random_depleted_belt_charge(pos_dead)
		elif was_prop and destruct != null and not chasms.has(pos_dead):
			destruct.on_prop_destroyed_payoff(ent, pos_dead)
		elif was_brazier and not walls.has(pos_dead) and not chasms.has(pos_dead):
			# Smashing a Lit Brazier scatters its hot coals!
			if str(surfaces.get(pos_dead, "")) == "OIL":
				_ignite_connected_oil(pos_dead, 13)
			elif str(surfaces.get(pos_dead, "")) != "WET":
				_set_surface(pos_dead, "BURNING")
				_spawn_popup(pos_dead, "🔥 COALS SCATTERED!", Color("#fb923c"))
		if arch == "BOSS" and not is_sandbox_mode:
			_play_hero_voice("warden_slain", "The Warden falls! The Crucible is ours!")
			_show_chronicle_modal(true)
		elif arch == "ORC":
			var routed: Array = CombatSilQ.check_morale_shock(pos_dead, 5, 3, entities, rng)
			for re in routed:
				_update_alert_badge(re)
				_spawn_popup(re["pos"], "😱 ROUTED!", Color("#facc15"))

func _get_elev(p: Vector2i) -> int:
	return int(elevation.get(p, 1))

func _elev_y_offset(elev: int) -> float:
	if elev >= 2:
		return -20.0 - float(elev - 2) * 18.0
	elif elev <= 0:
		return 14.0
	return 0.0

func _entity_world_center(pos: Vector2i, sz_t: int) -> Vector2:
	var off: float = float(sz_t - 1) * float(TILE_SIZE) * 0.5
	return _grid_to_world(pos) + Vector2(off, off + _elev_y_offset(_get_elev(pos)))

func _entity_chebyshev_dist(ent: Dictionary, pt: Vector2i) -> int:
	var ep: Vector2i = ent["pos"]
	var sz_t: int = int(ent.get("size_tiles", 1))
	var cx: int = clampi(pt.x, ep.x, ep.x + sz_t - 1)
	var cy: int = clampi(pt.y, ep.y, ep.y + sz_t - 1)
	return maxi(absi(pt.x - cx), absi(pt.y - cy))

func _has_blast_los(center: Vector2i, tp: Vector2i) -> bool: return elemental.has_blast_los(center, tp)
func _sync_cask_buoyancy(ent: Dictionary) -> bool: return elemental.sync_cask_buoyancy(ent)
func _displace_liquid_outward(tp: Vector2i, push_vec: Vector2i, displaced_kind: String) -> Dictionary: return elemental.displace_liquid_outward(tp, push_vec, displaced_kind)

func _can_entity_occupy(ent: Dictionary, top_left: Vector2i) -> bool:
	var sz_t: int = int(ent.get("size_tiles", 1))
	if sz_t == 1 and ent.has("pos"):
		var ep: Vector2i = ent["pos"]
		var d: Vector2i = top_left - ep
		if absi(d.x) == 1 and absi(d.y) == 1:
			if walls.has(ep + Vector2i(d.x, 0)) and walls.has(ep + Vector2i(0, d.y)):
				return false
	for dy in range(sz_t):
		for dx in range(sz_t):
			var tp := Vector2i(top_left.x + dx, top_left.y + dy)
			if walls.has(tp) or chasms.has(tp):
				return false
			if doors.has(tp) and not bool(doors[tp].get("open", false)):
				return false
			var occ := _get_entity_at(tp)
			if not occ.is_empty() and occ != ent:
				return false
	return true

func _get_entity_at(p: Vector2i) -> Dictionary:
	for e in entities:
		if int(e["hp"]) <= 0:
			continue
		var ep: Vector2i = e["pos"]
		var sz_t: int = int(e.get("size_tiles", 1))
		if p.x >= ep.x and p.x < ep.x + sz_t and p.y >= ep.y and p.y < ep.y + sz_t:
			return e
	return {}

func _find_nearest_visible_monster() -> Dictionary:
	var best: Dictionary = {}
	var best_d: int = 999
	var pp: Vector2i = player_ent["pos"]
	for e in entities:
		if e["kind"] == "MONSTER" and int(e["hp"]) > 0:
			var ep: Vector2i = e["pos"]
			if not visible_tiles.has(ep):
				continue
			var d: int = absi(ep.x - pp.x) + absi(ep.y - pp.y)
			if d < best_d:
				best_d = d
				best = e
	return best

func _lunge_entity(ent: Dictionary, dir: Vector2i) -> void: vfx.lunge_entity(ent, dir)
func _tween_entity_pos(ent: Dictionary, prev_elev: int = -99, next_elev: int = -99) -> void: vfx.tween_entity_pos(ent, prev_elev, next_elev)
func _update_directional_shadow(ent: Dictionary, delta: float) -> void: vfx.update_directional_shadow(ent, delta)
func _sample_bounce_light(gp: Vector2i) -> Dictionary: return vfx.sample_bounce_light(gp)
func _sync_entity_elevation_light(ent: Dictionary) -> void: vfx.sync_entity_elevation_light(ent)
func _spawn_water_splash(world_pos: Vector2, big: bool = false, play_sfx: bool = true) -> void: vfx.spawn_water_splash(world_pos, big, play_sfx)
func _spawn_scorch_scar(p: Vector2i, base_scale: float = 1.0) -> void: vfx.spawn_scorch_scar(p, base_scale)
func _spawn_shockwave(grid_pos: Vector2i, radius_px: float = 175.0, rim_col: Color = Color(1.0, 0.82, 0.48, 0.55), str_val: float = 0.026) -> void: vfx.spawn_shockwave(grid_pos, radius_px, rim_col, str_val)
func _spawn_rubble_debris(p: Vector2i, count: int = 4) -> void: vfx.spawn_rubble_debris(p, count)
func _spawn_wood_splinters(p: Vector2i) -> void: vfx.spawn_wood_splinters(p)
func _spawn_bootprint(p: Vector2i, dir: Vector2i, alpha_mult: float) -> void:
	vfx.spawn_bootprint(p, dir, alpha_mult)
	if diorama_3d != null and diorama_3d.has_method("stamp_history_trail"):
		diorama_3d.call("stamp_history_trail", _grid_to_world(p), 0.36, clampf(alpha_mult * 0.55, 0.15, 0.55))
func _spawn_footstep_dust(world_pos: Vector2) -> void: vfx.spawn_footstep_dust(world_pos)

func _grid_to_world(p: Vector2i) -> Vector2:
	return Vector2(p.x * TILE_SIZE + TILE_SIZE * 0.5, p.y * TILE_SIZE + TILE_SIZE * 0.5)

func _style_outlined_label(lbl: Label, out_size: int = 4) -> void: vfx.style_outlined_label(lbl, out_size)
func _apply_telegraph_mat(line: Line2D, glow_col: Color, speed_val: float = 2.6) -> void: vfx.apply_telegraph_mat(line, glow_col, speed_val)

func _toggle_clip_mode() -> void: ui.toggle_clip_mode()
func _spawn_popup(grid_pos: Vector2i, text: String, color: Color) -> void:
	if not _secret_alcove_announced and text.contains("SECRET") and (text.contains("GROTTO") or text.contains("ALCOVE")):
		_secret_alcove_announced = true
		if sfx != null:
			sfx.play_stinger("secret_discovered")
	if text.contains("ANVIL DROP"):
		if diorama_3d != null and diorama_3d.has_method("stamp_history_scorch"):
			diorama_3d.call("stamp_history_scorch", _grid_to_world(grid_pos), 1.85, 0.90, 1.0)
		if text.contains("PERFECT"):
			trigger_impact_flash(0.92, 0.075)
	elif text.contains("SIEGE-BREAKER"):
		if diorama_3d != null and diorama_3d.has_method("stamp_history_scorch"):
			diorama_3d.call("stamp_history_scorch", _grid_to_world(grid_pos), 1.45, 0.88, 1.0)
	vfx.spawn_popup(grid_pos, text, color)

func _count_acoustic_walls_between(from_wpos: Vector2, to_wpos: Vector2) -> int:
	var inv_t: float = 1.0 / float(TILE_SIZE)
	var x0: int = int(floor(from_wpos.x * inv_t))
	var y0: int = int(floor(from_wpos.y * inv_t))
	var x1: int = int(floor(to_wpos.x * inv_t))
	var y1: int = int(floor(to_wpos.y * inv_t))
	var dx: int = absi(x1 - x0)
	var dy: int = absi(y1 - y0)
	if dx <= 1 and dy <= 1:
		return 0
	var sx: int = 1 if x0 < x1 else -1
	var sy: int = 1 if y0 < y1 else -1
	var err: int = dx - dy
	var count: int = 0
	var steps: int = 0
	while (x0 != x1 or y0 != y1) and steps < 64:
		var e2: int = err * 2
		if e2 > -dy:
			err -= dy
			x0 += sx
		if e2 < dx:
			err += dx
			y0 += sy
		steps += 1
		if x0 == x1 and y0 == y1:
			break
		var tp := Vector2i(x0, y0)
		if walls.has(tp):
			count += 1
			if count >= 2:
				return 2
		elif doors.has(tp) and not bool(doors[tp].get("open", false)):
			count += 1
			if count >= 2:
				return 2
	return count

func _load_voice_manifest() -> void:
	if _voice_manifest_loaded:
		return
	_voice_manifest_loaded = true
	var mpath := "res://data/voice_manifest.json"
	if not FileAccess.file_exists(mpath):
		return
	var raw_txt: String = FileAccess.get_file_as_string(mpath)
	if raw_txt.is_empty():
		return
	var parsed: Variant = JSON.parse_string(raw_txt)
	if parsed is Dictionary:
		_voice_manifest = parsed as Dictionary

func toggle_audio_audition_bench() -> void:
	if audio_audition_ui == null or not is_instance_valid(audio_audition_ui):
		audio_audition_ui = AudioAuditionUIScript.new()
		add_child(audio_audition_ui)
		audio_audition_ui.setup(self)
	audio_audition_ui.toggle()

func open_audio_audition_bench() -> void:
	if audio_audition_ui == null or not is_instance_valid(audio_audition_ui):
		audio_audition_ui = AudioAuditionUIScript.new()
		add_child(audio_audition_ui)
		audio_audition_ui.setup(self)
	audio_audition_ui.set_open(true)

func _sync_map_maker_music_state() -> void:
	if not is_map_maker_mode or map_maker == null:
		_last_mm_editing_audio = -1
		return
	var ed_i: int = 1 if map_maker.is_editing else 0
	if ed_i == _last_mm_editing_audio:
		return
	_last_mm_editing_audio = ed_i
	if sfx != null:
		if sfx.has_method("set_boss_music"):
			sfx.set_boss_music("")
		if ed_i == 1:
			sfx.stop_all_loops(0.15)
			sfx.set_low_hp_blend(0.0)
			sfx.set_music_state("TITLE", 0.0)
		else:
			sfx.stop_all_loops(0.1)
			sfx.set_low_hp_blend(0.0)
			sfx.set_music_state("EXPLORE", 0.0)

func _play_hero_voice(line_id_or_suffix: String, subtitle: String) -> void:
	if sfx != null:
		var sfx_dlg: bool = bool(sfx.dialogue_enabled)
		if sfx_dlg != _last_sfx_dialogue:
			_last_sfx_dialogue = sfx_dlg
			voices_enabled = sfx_dlg
	if not voices_enabled:
		_subtitle_hide_timer = -1.0
		if lbl_subtitle != null:
			lbl_subtitle.visible = false
		if voice_player != null and voice_player.playing:
			voice_player.stop()
		if sfx != null and subtitle != "":
			sfx.play_voice_emblem(str(hero_data.get("id", "crag_forge")))
		return
	if not _voice_manifest_loaded:
		_load_voice_manifest()
	var table: Dictionary = _voice_manifest
	if _voice_manifest.has("lines") and _voice_manifest["lines"] is Dictionary:
		table = _voice_manifest["lines"] as Dictionary
	var entry: Dictionary = {}
	if table.has(line_id_or_suffix) and table[line_id_or_suffix] is Dictionary:
		entry = table[line_id_or_suffix] as Dictionary
	var cd_s: float = float(entry.get("cooldown_s", 0.0))
	var now_ms: int = Time.get_ticks_msec()
	if cd_s > 0.0 and _voice_last_ms.has(line_id_or_suffix):
		if float(now_ms - int(_voice_last_ms[line_id_or_suffix])) < cd_s * 1000.0:
			return
	var is_fem: bool = str(hero_data.get("gender", "MALE")).to_upper() == "FEMALE"
	var gkey: String = "female" if is_fem else "male"
	var path: String = ""
	if entry.has("paths") and entry["paths"] is Dictionary:
		var pdict: Dictionary = entry["paths"] as Dictionary
		var pval: Variant = pdict.get(gkey, pdict.get("boss", pdict.get("male", "")))
		if pval is Array and not (pval as Array).is_empty():
			var parr: Array = pval as Array
			path = str(parr[rng.randi() % parr.size()])
		elif pval is String:
			path = pval as String
	elif entry.has("path") and entry["path"] is String:
		path = str(entry["path"])
	if path == "":
		var fallback_suffix: String = line_id_or_suffix
		match line_id_or_suffix:
			"hazard_backfire": fallback_suffix = "dng_01"
			"crit_kill": fallback_suffix = "crit_01"
			"crown_escape": fallback_suffix = "crown_01"
			"descend_floor": fallback_suffix = "desc_01"
			"warden_slain": fallback_suffix = "mythic_01"
		var prefix := "hf_" if is_fem else "hm_"
		path = "res://audio/voices/%s%s.mp3" % [prefix, fallback_suffix]
	elif not path.begins_with("res://"):
		path = ("res://" + path) if path.begins_with("audio/") else ("res://audio/voices/" + path)
	var shown_sub: String = subtitle if subtitle != "" else str(entry.get("subtitle", ""))
	var suppress_sub_for_title: bool = (slice_director != null and (slice_director.is_title_vista_active() or slice_director.is_title_fly_in_active()))
	if lbl_subtitle != null and shown_sub != "" and not suppress_sub_for_title:
		lbl_subtitle.text = "“%s”" % shown_sub
		lbl_subtitle.visible = true
		if is_inside_tree():
			_subtitle_hide_timer = 3.2
	elif suppress_sub_for_title and lbl_subtitle != null:
		lbl_subtitle.visible = false
		_subtitle_hide_timer = -1.0
	_voice_last_ms[line_id_or_suffix] = now_ms
	if voice_player != null and ResourceLoader.exists(path) and (sfx == null or sfx.enabled):
		voice_player.stream = load(path)
		voice_player.play()
		if sfx != null and sfx.has_method("notify_voice_pulse"):
			sfx.call("notify_voice_pulse", 1.6)

func _make_radial_light_texture(sz: int) -> Texture2D: return vfx.make_radial_light_texture(sz)
func _make_aaa_theme() -> Theme: return ui.make_aaa_theme()
func _build_hud() -> void: ui.build_hud()

func _spawn_slash_arc(grid_pos: Vector2i, col: Color) -> void: vfx.spawn_slash_arc(grid_pos, col)
func _play_death_dissolve(ent: Dictionary) -> void: vfx.play_death_dissolve(ent)
func _do_hitstop(duration: float, slow_scale: float = 0.08) -> void: vfx.do_hitstop(duration, slow_scale)
func _play_electrocute_fx(ent: Dictionary, intensity: int = 1) -> void: vfx.play_electrocute_fx(ent, intensity)
func _play_fire_engulf_fx(ent: Dictionary, intensity: int = 1) -> void: vfx.play_fire_engulf_fx(ent, intensity)
func _play_boulder_slam_fx(ent: Dictionary, slam_dir: Vector2i, intensity: int = 1) -> void: vfx.play_boulder_slam_fx(ent, slam_dir, intensity)
func _apply_camera_zoom() -> void: vfx.apply_camera_zoom()
func _do_camera_zoom_punch(peak_zoom: float) -> void: vfx.do_camera_zoom_punch(peak_zoom)
func _spawn_hit_sparks(grid_pos: Vector2i, col: Color, amt: int) -> void: vfx.spawn_hit_sparks(grid_pos, col, amt)
func _spawn_spell_cast_flash(grid_pos: Vector2i, col: Color) -> void: vfx.spawn_spell_cast_flash(grid_pos, col)

func _show_title_screen() -> void: ui.show_title_screen()

func _save_current_run(silent: bool) -> void:
	var saved_bar_ids: Array = []
	for sp_b in active_spell_bar:
		saved_bar_ids.append(str(sp_b.get("id", "")))
	var saved_belt_items: Array = []
	for bi_s in belt_items:
		if bi_s is Dictionary:
			var bid_d: Dictionary = bi_s as Dictionary
			saved_belt_items.append({
				"id": str(bid_d.get("id", "")),
				"charges": int(bid_d.get("charges", 0)),
				"max_charges": int(bid_d.get("max_charges", 2)),
			})
	var payload := {
		"selected_hero_idx": selected_hero_idx,
		"campaign_map_slug": active_campaign_map_slug,
		"depth": depth,
		"turn_num": turn_num,
		"xp_total": xp_total,
		"hero_level": hero_level,
		"pending_level_ups": pending_level_ups,
		"unlocked_combos": unlocked_combos.duplicate(true),
		"ability_morphs": ability_morphs.duplicate(true),
		"monsters_slain": monsters_slain,
		"spells_cast": spells_cast,
		"forge_weapon_lvl": forge_weapon_lvl,
		"forge_armor_lvl": forge_armor_lvl,
		"forge_ring_lvl": forge_ring_lvl,
		"hp": int(player_ent.get("hp", 30)),
		"max_hp": int(player_ent.get("max_hp", 30)),
		"ward": int(player_ent.get("ward", 0)),
		"atk": int(player_ent.get("atk", 6)),
		"eva": int(player_ent.get("eva", 5)),
		"armor": int(player_ent.get("armor", 2)),
		"str_bonus": int(player_ent.get("str_bonus", 3)),
		"inertia_cap_bonus": int(player_ent.get("inertia_cap_bonus", 0)),
		"relic_ids": active_relic_ids.keys(),
		"active_spell_ids": saved_bar_ids,
		"belt_item_ids": saved_belt_items,
	}
	if SaveManager.save_run(payload) and not silent:
		_log("💾 Run saved to disk! (Depth %d · %s)" % [depth, player_ent.get("name", "Hero")])

func _load_saved_run() -> void:
	if ui != null:
		ui.dismiss_modal_overlay()
	elif modal_overlay != null:
		modal_overlay.visible = false
	var data: Dictionary = SaveManager.load_run()
	if data.is_empty():
		_log("No saved run found yet — click 💾 Save or descend stairs to auto-save!")
		return
	selected_hero_idx = clampi(int(data.get("selected_hero_idx", 0)), 0, maxi(0, DataDB.all_heroes.size() - 1))
	if DataDB.all_heroes.size() > 0:
		hero_data = DataDB.all_heroes[clampi(selected_hero_idx, 0, DataDB.all_heroes.size() - 1)]
	is_puzzle_mode = false
	is_sandbox_mode = false
	is_map_maker_mode = false
	active_campaign_map_slug = str(data.get("campaign_map_slug", CAMPAIGN_OPENING_MAP_SLUG)).strip_edges()
	if active_campaign_map_slug == "":
		active_campaign_map_slug = CAMPAIGN_OPENING_MAP_SLUG
	depth = int(data.get("depth", 1))
	turn_num = int(data.get("turn_num", 1))
	xp_total = int(data.get("xp_total", 0))
	hero_level = maxi(1, int(data.get("hero_level", 1)))
	pending_level_ups = maxi(0, int(data.get("pending_level_ups", 0)))
	if emergent_chains != null:
		emergent_chains.reset_run()
	unlocked_combos.clear()
	var saved_uc: Variant = data.get("unlocked_combos", {})
	if saved_uc is Dictionary:
		for uck in (saved_uc as Dictionary).keys():
			if bool((saved_uc as Dictionary)[uck]):
				unlocked_combos[str(uck)] = true
	ability_morphs.clear()
	var saved_am: Variant = data.get("ability_morphs", {})
	if saved_am is Dictionary:
		for amk in (saved_am as Dictionary).keys():
			var amv: String = str((saved_am as Dictionary)[amk])
			if amv != "":
				ability_morphs[str(amk)] = amv
	monsters_slain = int(data.get("monsters_slain", 0))
	spells_cast = int(data.get("spells_cast", 0))
	forge_weapon_lvl = int(data.get("forge_weapon_lvl", 0))
	forge_armor_lvl = int(data.get("forge_armor_lvl", 0))
	forge_ring_lvl = int(data.get("forge_ring_lvl", 0))
	var hid_ld: String = str(hero_data.get("id", "sun_vanguard"))
	hero_profile = AbilitySystem.get_hero_combat_profile(hid_ld)
	shared_abilities = AbilitySystem.get_shared_abilities()
	hero_abilities = AbilitySystem.get_hero_abilities(hid_ld)
	hero_passive = AbilitySystem.get_hero_passive(hid_ld)
	active_spell_bar.clear()
	unlocked_spell_ids.clear()
	var has_saved_bar: bool = data.has("active_spell_ids")
	var saved_sp_ids: Array = data.get("active_spell_ids", []) if data.get("active_spell_ids") is Array else []
	for sid_v in saved_sp_ids:
		var sid_s: String = str(sid_v)
		var sp_f: Dictionary = AbilitySystem.find_spell_by_id(sid_s, hid_ld)
		var resolved_id: String = str(sp_f.get("id", sid_s))
		if not sp_f.is_empty() and not unlocked_spell_ids.has(resolved_id):
			active_spell_bar.append(sp_f)
			unlocked_spell_ids[resolved_id] = true
	if not has_saved_bar and active_spell_bar.is_empty():
		active_spell_bar = AbilitySystem.get_starting_spell_bar(hid_ld)
		for sp_def in active_spell_bar:
			unlocked_spell_ids[str(sp_def.get("id", ""))] = true
	active_relics.clear()
	active_relic_ids.clear()
	var saved_rids: Array = data.get("relic_ids", [])
	if saved_rids.size() > 0:
		var relic_lookup: Dictionary = {}
		for r in RelicSys.get_all_relics():
			relic_lookup[str(r["id"])] = r
		for rid_v in saved_rids:
			var rid_s: String = str(rid_v)
			if relic_lookup.has(rid_s) and not active_relic_ids.has(rid_s):
				active_relics.append(relic_lookup[rid_s])
				active_relic_ids[rid_s] = true
	belt_items.clear()
	active_belt_idx = 0
	if data.has("belt_item_ids") and data.get("belt_item_ids") is Array:
		var belt_lookup: Dictionary = {}
		for bt_v in AbilitySystem.get_starter_belt():
			if bt_v is Dictionary:
				belt_lookup[str((bt_v as Dictionary).get("id", ""))] = bt_v
		for saved_b in (data["belt_item_ids"] as Array):
			if saved_b is Dictionary:
				var bid_s: String = str((saved_b as Dictionary).get("id", ""))
				if belt_lookup.has(bid_s):
					var bcopy: Dictionary = (belt_lookup[bid_s] as Dictionary).duplicate(true)
					var bmax: int = maxi(1, int((saved_b as Dictionary).get("max_charges", bcopy.get("max_charges", 2))))
					bcopy["max_charges"] = bmax
					bcopy["charges"] = clampi(int((saved_b as Dictionary).get("charges", bmax)), 0, bmax)
					belt_items.append(bcopy)
			elif saved_b is String:
				var bid_str: String = str(saved_b)
				if belt_lookup.has(bid_str):
					belt_items.append((belt_lookup[bid_str] as Dictionary).duplicate(true))
	else:
		belt_items = AbilitySystem.get_hero_starter_belt(hid_ld)
	ability_cooldowns.clear()
	targeting_ability = {}
	spell_stack.clear()
	pending_enemy_step4 = false
	in_enemy_turn = false
	unwinding_stack = false
	stack_reactions_used = 0

	player_ent["name"] = str(hero_data.get("heroName", "Hero"))
	player_ent["hp"] = int(data.get("hp", 30))
	player_ent["max_hp"] = int(data.get("max_hp", 30))
	player_ent["ward"] = int(data.get("ward", 0))
	player_ent["atk"] = int(data.get("atk", 6))
	player_ent["eva"] = int(data.get("eva", 5))
	player_ent["armor"] = int(data.get("armor", 2))
	player_ent["str_bonus"] = int(data.get("str_bonus", 3))
	player_ent["inertia_cap_bonus"] = int(data.get("inertia_cap_bonus", 0))
	_generate_and_build_floor()
	_last_mm_editing_audio = -1
	if sfx != null:
		sfx.stop_all_loops(0.1)
		sfx.set_low_hp_blend(0.0)
		sfx.set_music_state("APEX" if has_crown else "EXPLORE", 1.0 if has_crown else 0.0)
	_log("📂 Loaded saved run — %s on Depth %d!" % [player_ent["name"], depth])

func _show_chronicle_modal(victory: bool) -> void:
	if sfx != null:
		if sfx.has_method("set_boss_music"):
			sfx.set_boss_music("")
		sfx.set_low_hp_blend(0.0)
		if victory:
			sfx.play_stinger("floor_cleared")
		else:
			sfx.play_stinger("hero_death")
			sfx.trigger_time_warp(0.65, 580.0)
			sfx.set_music_state("SILENT", 0.0)
	if not victory:
		trigger_visual_warp(0.65)
	ui.show_chronicle_modal(victory)
func _show_hero_picker() -> void: ui.show_hero_picker()
func _make_card_style(border_col: Color, bg_col: Color, border_w: int) -> StyleBoxFlat: return ui.make_card_style(border_col, bg_col, border_w)
func _refresh_hud() -> void:
	_sync_map_maker_music_state()
	if exit_unsealed_announced:
		_activate_foundry_emergency_surge()
	_last_hover_preview_key = ""
	ui.refresh_hud()
func _make_ability_slot_btn(ab: Dictionary, key_txt: String, is_belt: bool) -> Button: return ui.make_ability_slot_btn(ab, key_txt, is_belt)

func _find_adjacent_open_tile(center: Vector2i) -> Vector2i:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1)]:
		var p: Vector2i = center + d
		if not walls.has(p) and _get_entity_at(p).is_empty():
			return p
	return Vector2i(-1, -1)

func _toggle_lantern() -> void:
	lantern_lit = not lantern_lit
	if player_ent.get("light") != null and is_instance_valid(player_ent["light"]):
		var pl: PointLight2D = player_ent["light"]
		pl.texture_scale = 3.2 if lantern_lit else 1.35
		player_ent["base_light_energy"] = 1.65 if lantern_lit else 0.72
		pl.energy = float(player_ent["base_light_energy"])
	if is_instance_valid(player_ent.get("rig3d")):
		(player_ent["rig3d"] as CharacterRig3D).set_lantern_lit(lantern_lit)
	if sfx != null:
		sfx.play("fire" if lantern_lit else "void_snuff", -11.5, 1.15)
		if sfx.has_method("set_prowl_quiet_mode"):
			sfx.call("set_prowl_quiet_mode", not lantern_lit)
	_recompute_fov_and_minimap()
	_spawn_popup(player_ent["pos"], "🔦 LANTERN ON" if lantern_lit else "🌑 STEALTH MODE", Color("#fde047") if lantern_lit else Color("#94a3b8"))
	_log("Lantern %s — %s" % ["LIT (FOV 8)" if lantern_lit else "DIMMED (Stealth FOV 4)", "Foes spot you at 5 tiles." if lantern_lit else "Foes only spot you at 2 tiles!"])

func _start_auto_explore() -> void:
	if _has_adjacent_hostile():
		_log("Cannot Auto-Explore while a hostile foe is right next to you!")
		return
	var pp: Vector2i = player_ent["pos"]
	var queue: Array[Vector2i] = [pp]
	var came_from: Dictionary = {pp: pp}
	var head: int = 0
	var goal := Vector2i(-1, -1)
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	]
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if not explored_tiles.has(cur) and not walls.has(cur) and not chasms.has(cur):
			goal = cur
			break
		for d in dirs:
			var np: Vector2i = cur + d
			if np.x < 0 or np.y < 0 or np.x >= map_w or np.y >= map_h:
				continue
			if came_from.has(np) or walls.has(np) or chasms.has(np):
				continue
			if doors.has(np) and not bool(doors[np].get("open", false)) and bool(doors[np].get("barred", false)):
				continue
			if d.x != 0 and d.y != 0:
				if walls.has(cur + Vector2i(d.x, 0)) and walls.has(cur + Vector2i(0, d.y)):
					continue
			if not _get_entity_at(np).is_empty() and explored_tiles.has(np):
				continue
			came_from[np] = cur
			queue.append(np)
	if goal == Vector2i(-1, -1):
		_log("Floor fully explored! Click the golden Stairs on the Minimap to descend.")
		return
	var rev: Array[Vector2i] = []
	var step: Vector2i = goal
	while step != pp:
		rev.append(step)
		step = came_from[step]
	rev.reverse()
	auto_walk_path = rev
	walk_step_timer = 0.0
	_log("🧭 Auto-Exploring...")

func add_xp(amount: int, reason: String = "") -> void:
	if amount <= 0:
		return
	xp_total += amount
	var target_lvl: int = ProgressionSys.get_level_for_xp(xp_total)
	var hid: String = str(hero_data.get("id", "crag_forge"))
	var leveled_up: bool = false
	while hero_level < target_lvl:
		hero_level += 1
		leveled_up = true
		var gain_info: Dictionary = ProgressionSys.apply_level_up_stats(player_ent, hid, hero_level)
		pending_level_ups += 1
		var summary_txt: String = str(gain_info.get("summary", ""))
		if not player_ent.is_empty():
			_spawn_popup(player_ent["pos"], "LEVEL %d! [U]" % hero_level, Color("#fef08a"))
		if sfx != null:
			sfx.play_stinger("relic_found", -5.0)
		var r_tag: String = (" · %s" % reason) if reason != "" else ""
		_log("★ LEVEL %d! %s%s — Press [U] for Class Draft!" % [hero_level, summary_txt, r_tag])
	if leveled_up and realtime != null and realtime.get("footsies") != null:
		var base_cap: float = float(hero_profile.get("inertia_cap", 100.0))
		var cap_bonus: float = float(player_ent.get("inertia_cap_bonus", 0.0))
		var mass_m: float = float(hero_profile.get("inertia_mass_mult", 1.0))
		realtime.footsies.configure_hero_inertia(base_cap + cap_bonus, mass_m)
	if ui != null:
		_refresh_hud()

func has_ability_morph(aid: String, morph_id: String) -> bool:
	return str(ability_morphs.get(aid, "")) == morph_id

func _update_enemy_poise_bar(ent: Dictionary) -> void:
	if ent.is_empty():
		return
	var pf_v: Variant = ent.get("poise_fill")
	if pf_v == null or not is_instance_valid(pf_v):
		return
	var pf: ColorRect = pf_v as ColorRect
	var pmax: float = maxf(1.0, float(ent.get("poise_max", 10.0)))
	var pcur: float = float(ent.get("poise", pmax))
	pf.size.x = 38.0 * clampf(pcur / pmax, 0.0, 1.0)
	if float(ent.get("stagger_timer", 0.0)) > 0.0:
		pf.color = Color("#fef08a")
	else:
		pf.color = Color("#f59e0b")

func unlock_spell(ab: Dictionary) -> bool:
	var cap: int = int(hero_profile.get("active_cap", 8))
	if ab.is_empty() or active_spell_bar.size() >= cap:
		return false
	var aid: String = str(ab.get("id", ""))
	if aid == "" or unlocked_spell_ids.has(aid):
		return false
	unlocked_spell_ids[aid] = true
	active_spell_bar.append(ab.duplicate(true))
	return true

func get_active_belt_item() -> Dictionary:
	if belt_items.is_empty():
		return {}
	active_belt_idx = clampi(active_belt_idx, 0, belt_items.size() - 1)
	return belt_items[active_belt_idx] as Dictionary

func cycle_active_belt() -> void:
	if belt_items.size() <= 1:
		return
	active_belt_idx = (active_belt_idx + 1) % belt_items.size()
	var bi: Dictionary = get_active_belt_item()
	if sfx != null:
		sfx.play("ui_click", -9.0, 1.2)
	if not player_ent.is_empty():
		_spawn_popup(player_ent["pos"], "[F] %s (%d)" % [str(bi.get("name", "Belt")), int(bi.get("charges", 0))], bi.get("color", Color("#fbbf24")))
	_refresh_hud()

func select_belt_slot_by_id(bid: String) -> void:
	for k in range(belt_items.size()):
		if str((belt_items[k] as Dictionary).get("id", "")) == bid:
			active_belt_idx = k
			if sfx != null:
				sfx.play("ui_click", -9.5, 1.15)
			_refresh_hud()
			return

func apply_prism_lens_belt_bonus() -> void:
	for bi_v in belt_items:
		var bi: Dictionary = bi_v as Dictionary
		if str(bi.get("id", "")) == "belt_pocket_prism":
			var new_max: int = int(bi.get("max_charges", 2)) + 1
			bi["max_charges"] = new_max
			bi["charges"] = mini(new_max, int(bi.get("charges", 0)) + 1)
			return
	grant_or_refill_belt_item("belt_pocket_prism", 1, true)

func refill_belt_for_floor(silent: bool = false) -> void:
	var any_refilled: bool = false
	for bi_v in belt_items:
		var bi: Dictionary = bi_v as Dictionary
		var base_max: int = int(bi.get("max_charges", 2))
		if str(bi.get("id", "")) == "belt_pocket_prism" and _has_relic("RELIC_PRISM_LENS"):
			base_max = maxi(base_max, 3)
			bi["max_charges"] = base_max
		if int(bi.get("charges", 0)) < base_max:
			bi["charges"] = base_max
			any_refilled = true
	if any_refilled and not silent and not player_ent.is_empty():
		_spawn_popup(player_ent["pos"], "🎒 BELT RECHARGED!", Color("#fbbf24"))

func grant_or_refill_belt_item(belt_id: String, amount: int = 1, silent: bool = false) -> bool:
	for bi_v in belt_items:
		var bi: Dictionary = bi_v as Dictionary
		if str(bi.get("id", "")) == belt_id:
			var max_c: int = maxi(2, int(bi.get("max_charges", 2)))
			if belt_id == "belt_pocket_prism" and _has_relic("RELIC_PRISM_LENS"):
				max_c = maxi(max_c, 3)
				bi["max_charges"] = max_c
			var prev_c: int = int(bi.get("charges", 0))
			if prev_c >= max_c:
				return false
			bi["charges"] = mini(max_c, prev_c + amount)
			if not silent and not player_ent.is_empty():
				_spawn_popup(player_ent["pos"], "+%d %s!" % [amount, str(bi.get("name", "Belt"))], bi.get("color", Color("#fbbf24")))
			_refresh_hud()
			return true
	if belt_items.size() >= 3:
		return false
	for tmpl_v in AbilitySystem.get_starter_belt():
		var tmpl: Dictionary = tmpl_v as Dictionary
		if str(tmpl.get("id", "")) == belt_id:
			var copy_b: Dictionary = tmpl.duplicate(true)
			var max_n: int = maxi(2, int(copy_b.get("max_charges", copy_b.get("charges", 2))))
			if belt_id == "belt_pocket_prism" and _has_relic("RELIC_PRISM_LENS"):
				max_n = maxi(max_n, 3)
			copy_b["max_charges"] = max_n
			copy_b["charges"] = mini(max_n, maxi(1, amount))
			belt_items.append(copy_b)
			if not silent and not player_ent.is_empty():
				_spawn_popup(player_ent["pos"], "🎒 %s!" % str(copy_b.get("name", "Belt")), copy_b.get("color", Color("#fbbf24")))
			_refresh_hud()
			return true
	return false

func refill_random_depleted_belt_charge(drop_pos: Vector2i) -> bool:
	var depleted: Array = []
	for bi_v in belt_items:
		var bi: Dictionary = bi_v as Dictionary
		var max_c: int = maxi(2, int(bi.get("max_charges", 2)))
		if int(bi.get("charges", 0)) < max_c:
			depleted.append(bi)
	if depleted.is_empty():
		return false
	var chosen: Dictionary = depleted[rng.randi_range(0, depleted.size() - 1)]
	var max_ch: int = maxi(2, int(chosen.get("max_charges", 2)))
	chosen["charges"] = mini(max_ch, int(chosen.get("charges", 0)) + 1)
	_spawn_popup(drop_pos, "+1 %s!" % str(chosen.get("name", "Belt")), chosen.get("color", Color("#fbbf24")))
	_refresh_hud()
	return true

func _use_leyline_shrine(shrine: Dictionary) -> void:
	if bool(shrine.get("used", false)):
		_log("This Leyline Shrine's power has already been claimed.")
		return
	shrine["used"] = true
	if shrine.get("light") != null and is_instance_valid(shrine["light"]):
		shrine["light"].queue_free()
		shrine["light"] = null
	if shrine.get("glow_halo") != null and is_instance_valid(shrine["glow_halo"]):
		shrine["glow_halo"].queue_free()
		shrine["glow_halo"] = null
	if shrine.get("sprite") != null and is_instance_valid(shrine["sprite"]):
		(shrine["sprite"] as Sprite2D).modulate = Color(0.52, 0.54, 0.60, 1.0)
	floor_dread = 0
	var hid_sh: String = str(hero_data.get("id", "sun_vanguard"))
	var heal_amt: int = 12 if hid_sh == "crag_forge" else 10
	player_ent["hp"] = mini(int(player_ent["max_hp"]), int(player_ent["hp"]) + heal_amt)
	ability_cooldowns.clear()
	refill_belt_for_floor(true)
	if realtime != null:
		realtime.ability_cd_sec.clear()
	if sfx != null:
		sfx.play_stinger("relic_found", -2.5)
	if hid_sh == "crag_forge":
		_spawn_popup(shrine["pos"], "⚒ FORGE RELIC!", Color("#fb923c"))
		_log("⚒ Forge Shrine claimed: +12 HP, Cooldowns Reset, & Choose a Crucible Relic!")
		_show_relic_draft_modal("⚒ FORGE SHRINE — CHOOSE 1 OF 3 CRUCIBLE RELICS")
		return
	var cap_sh: int = int(hero_profile.get("active_cap", 8))
	var sh_cands: Array = AbilitySystem.roll_spell_draft_choices(hid_sh, unlocked_spell_ids, rng, 3)
	if active_spell_bar.size() < cap_sh and not sh_cands.is_empty():
		_spawn_popup(shrine["pos"], "📖 SHRINE SPELL!", Color("#38bdf8"))
		_log("✨ Leyline Shrine claimed: +10 HP, Cooldowns Reset, & Learn 1 of 3 New Spells!")
		_show_spell_draft_modal("📖 LEYLINE SHRINE — LEARN 1 OF 3 NEW SPELLS!")
	else:
		_spawn_popup(shrine["pos"], "✨ SHRINE RELIC!", Color("#e879f9"))
		_log("✨ Leyline Shrine claimed: +10 HP, Cooldowns Reset, & Choose a Crucible Relic!")
		_show_relic_draft_modal("✨ LEYLINE SHRINE — CHOOSE 1 OF 3 CRUCIBLE RELICS")

func _show_spell_draft_modal(title_txt: String, on_done: Callable = Callable()) -> void: ui.show_spell_draft_modal(title_txt, on_done)
func _show_relic_draft_modal(title_txt: String) -> void: ui.show_relic_draft_modal(title_txt)

func _seize_crown(crown: Dictionary) -> void:
	has_crown = true
	if is_instance_valid(crown.get("node")):
		crown["node"].queue_free()
	crown["node"] = null
	entities.erase(crown)
	if sfx != null:
		sfx.play_stinger("crown_seized")
		sfx.set_music_state("APEX", 1.0)
	if wow_ui != null and wow_ui.has_method("hide_overlook_whisper"):
		wow_ui.hide_overlook_whisper()
	if diorama_3d != null and diorama_3d.has_method("trigger_tether_snap_ink_fade"):
		diorama_3d.call("trigger_tether_snap_ink_fade")
	_spawn_popup(player_ent["pos"], "👑 CROWN SEIZED!", Color("#fde047"))
	_log("👑 YOU SEIZED THE CROWN OF THE CRUCIBLE! Survive the Ascent back to Depth 1 to win!")
	_refresh_hud()

func _show_combat_log_modal() -> void: ui.show_combat_log_modal()
func _show_help_modal() -> void: ui.show_help_modal()

func _log(msg: String) -> void:
	if lbl_log != null:
		var clean_m: String = ui._strip_leading_emoji(msg) if ui != null else msg
		lbl_log.text = ("✦ %s" % clean_m) if clean_m != "" else ""
	combat_log_history.append("[T%d] %s" % [turn_num, msg])
	if combat_log_history.size() > 60:
		combat_log_history.pop_front()
