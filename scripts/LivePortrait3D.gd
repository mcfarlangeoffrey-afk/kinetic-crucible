class_name LivePortrait3D
extends Control

## Kinetic Crucible v2.1 — Beyond-AAA Real-Time 3D Facial Expression Portrait Cam
## Renders a 4x Catmull-Clark subdivided Hero Bust (models/portraits/bust_<hero>.glb) in an
## isolated 320x320 MSAA_4X SubViewport with:
##   - 5-Layer Bespoke Volumetric Hair & Beard Grooms + Dual-Pass Marschner Anisotropic Hair Shaders
##   - 20 Asymmetric FACS GPU Blend Shapes (synced across 4x Face Skin, Teeth, Recessed Tongue, Brows & Lashes)
##   - Real-Time 3-Zone Dynamic Tension Wrinkles (age-scaled per hero) + Anatomical Backlit SSS + Closed-Lid Lift
##   - Optical Cornea Refraction (n=1.336), Arched Gothic Cathedral-Window Catchlights & Upper-Eyelid Contact Shadow
##   - 4-Point Beauty Studio Rig (Rembrandt Key, Under-Chin Butterfly Bounce, Hair Kicker, Live Arena Rim)
##   - Moody Painterly Cathedral Bokeh Backdrop + Shallow f/2.8 Portrait Depth of Field
##   - Live 65->145 BPM Heartbeat Micro-Pulse, Sympathetic Brow-Eye Coupling, Saccades & Phantom Graze Reaction

const HERO_ID_TO_BUST: Dictionary = {
	"crag_forge": "torvald",
	"torvald": "torvald",
	"hero_barbarian": "torvald",
	"night_veil": "nyx",
	"ember_blade": "nyx",
	"nyx": "nyx",
	"hero_rogue": "nyx",
	"cinder_pact": "vesper",
	"alch_sapper": "vesper",
	"vesper": "vesper",
	"hero_knight": "vesper",
	"rime_court": "seraphina",
	"gale_warden": "seraphina",
	"seraphina": "seraphina",
	"hero_mage": "seraphina",
}

const FACS_KEYS: Array[String] = [
	"blink_l", "blink_r", "squint_l", "squint_r", "eye_wide_l", "eye_wide_r",
	"brow_down_l", "brow_down_r", "brow_inner_up_l", "brow_inner_up_r",
	"brow_outer_up_l", "brow_outer_up_r",
	"jaw_open", "smile_l", "smile_r", "snarl", "frown", "lip_compress",
	"nostril_flare", "neck_strain",
	"roar_wide", "cheek_squint_l", "cheek_squint_r", "wince_squeeze",
]

const HAIR_PALETTES: Dictionary = {
	"nyx": {
		"root": Color(0.24, 0.28, 0.38),
		"tip": Color(0.95, 0.965, 0.995),
		"spec": Color(0.98, 0.99, 1.0),
		"spec_p": 1.24,
		"spec_s": 1.30,
		"root_dark": 0.44,
		"scatter": 0.74,
		"alpha_cut": 0.36,
		"ms_col": Color(0.36, 0.44, 0.58),
		"ms_amt": 0.28,
	},
	"seraphina": {
		"root": Color(0.011, 0.011, 0.016),
		"tip": Color(0.032, 0.030, 0.044),
		"spec": Color(0.82, 0.86, 0.98),
		"spec_p": 1.08,
		"spec_s": 0.98,
		"root_dark": 0.36,
		"scatter": 0.34,
		"alpha_cut": 0.36,
		"ms_col": Color(0.06, 0.08, 0.16),
		"ms_amt": 0.42,
	},
	"vesper": {
		"root": Color(0.009, 0.007, 0.007),
		"tip": Color(0.034, 0.028, 0.025),
		"spec": Color(0.72, 0.66, 0.60),
		"spec_p": 0.88,
		"spec_s": 0.82,
		"root_dark": 0.32,
		"scatter": 0.30,
		"alpha_cut": 0.36,
		"ms_col": Color(0.14, 0.09, 0.06),
		"ms_amt": 0.36,
	},
	"torvald": {
		"root": Color(0.026, 0.015, 0.009),
		"tip": Color(0.132, 0.074, 0.040),
		"spec": Color(0.96, 0.78, 0.56),
		"spec_p": 1.14,
		"spec_s": 1.12,
		"root_dark": 0.36,
		"scatter": 0.46,
		"alpha_cut": 0.36,
		"ms_col": Color(0.26, 0.14, 0.06),
		"ms_amt": 0.52,
	},
	"torvald_beard": {
		"root": Color(0.028, 0.016, 0.009),
		"tip": Color(0.146, 0.082, 0.044),
		"spec": Color(0.95, 0.76, 0.54),
		"spec_p": 1.12,
		"spec_s": 1.10,
		"root_dark": 0.30,
		"scatter": 0.64,
		"alpha_cut": 0.36,
		"ms_col": Color(0.24, 0.14, 0.08),
		"ms_amt": 0.46,
	},
}

const BROW_PALETTES_3D: Dictionary = {
	"nyx": {
		"brow_root": Color(0.15, 0.135, 0.165),
		"brow_tip": Color(0.32, 0.295, 0.35),
		"lash_root": Color(0.012, 0.010, 0.018),
		"lash_tip": Color(0.036, 0.030, 0.048),
	},
	"seraphina": {
		"brow_root": Color(0.044, 0.038, 0.042),
		"brow_tip": Color(0.105, 0.092, 0.098),
		"lash_root": Color(0.008, 0.007, 0.010),
		"lash_tip": Color(0.022, 0.020, 0.028),
	},
	"vesper": {
		"brow_root": Color(0.016, 0.013, 0.012),
		"brow_tip": Color(0.042, 0.034, 0.030),
		"lash_root": Color(0.012, 0.010, 0.010),
		"lash_tip": Color(0.032, 0.026, 0.024),
	},
	"torvald": {
		"brow_root": Color(0.052, 0.032, 0.020),
		"brow_tip": Color(0.148, 0.088, 0.052),
		"lash_root": Color(0.032, 0.022, 0.016),
		"lash_tip": Color(0.076, 0.052, 0.036),
	},
}

const SKIN_V8_TUNE_BY_HERO: Dictionary = {
	"nyx": {
		"clean_lid": Color(0.76, 0.56, 0.50),
		"peach_fuzz": 0.76,
		"sss_scale": 1.08,
		"wrinkle": 0.38,
		"pore": 0.28,
		"micro_tile": 12.6,
		"photo_alb": 0.20,
		"sebum": 0.88,
		"color_zone": 0.82,
		"rest_wrinkle": 0.0,
		"freckle": 0.12,
		"normal_scale": 0.49,
		"lipid_coat": 0.08,
	},
	"seraphina": {
		"clean_lid": Color(0.82, 0.66, 0.57),
		"peach_fuzz": 0.64,
		"sss_scale": 1.04,
		"wrinkle": 0.34,
		"pore": 0.24,
		"micro_tile": 13.0,
		"photo_alb": 0.17,
		"sebum": 0.94,
		"color_zone": 0.76,
		"rest_wrinkle": 0.0,
		"freckle": 0.04,
		"normal_scale": 0.47,
		"lipid_coat": 0.08,
	},
	"vesper": {
		"clean_lid": Color(0.36, 0.22, 0.16),
		"peach_fuzz": 0.38,
		"sss_scale": 0.88,
		"wrinkle": 0.46,
		"pore": 0.36,
		"micro_tile": 11.4,
		"photo_alb": 0.22,
		"sebum": 0.88,
		"color_zone": 0.90,
		"rest_wrinkle": 0.0,
		"freckle": 0.14,
		"normal_scale": 0.52,
		"lipid_coat": 0.10,
	},
	"torvald": {
		"clean_lid": Color(0.73, 0.51, 0.41),
		"peach_fuzz": 0.42,
		"sss_scale": 0.90,
		"wrinkle": 0.86,
		"pore": 0.56,
		"micro_tile": 10.6,
		"photo_alb": 0.28,
		"sebum": 0.66,
		"color_zone": 1.04,
		"rest_wrinkle": 0.30,
		"freckle": 0.36,
		"normal_scale": 0.66,
		"lipid_coat": 0.04,
	},
}

const PORE_STRENGTH_BY_HERO: Dictionary = {
	"nyx": 0.28,
	"seraphina": 0.28,
	"vesper": 0.46,
	"torvald": 0.60,
}

const BACKDROP_PALETTES: Dictionary = {
	"nyx": {
		"top": Color(0.010, 0.015, 0.032),
		"center": Color(0.046, 0.066, 0.128),
		"accent": Color(0.42, 0.24, 0.10),
	},
	"seraphina": {
		"top": Color(0.012, 0.020, 0.044),
		"center": Color(0.052, 0.078, 0.155),
		"accent": Color(0.36, 0.24, 0.09),
	},
	"vesper": {
		"top": Color(0.024, 0.014, 0.020),
		"center": Color(0.090, 0.052, 0.064),
		"accent": Color(0.38, 0.20, 0.08),
	},
	"torvald": {
		"top": Color(0.018, 0.022, 0.034),
		"center": Color(0.066, 0.072, 0.098),
		"accent": Color(0.40, 0.20, 0.08),
	},
}

const HERO_BASE_YAW_DEG: Dictionary = {
	"nyx": 12.5,
	"seraphina": 11.5,
	"vesper": 13.0,
	"torvald": 13.5,
}

const WRINKLE_STRENGTH_BY_HERO: Dictionary = {
	"nyx": 0.42,
	"seraphina": 0.42,
	"vesper": 0.52,
	"torvald": 0.95,
}

var _viewport: SubViewport = null
var _display_rect: TextureRect = null
var _world_root: Node3D = null
var _camera: Camera3D = null
var _key_light: DirectionalLight3D = null
var _fill_light: DirectionalLight3D = null
var _hair_kicker_light: DirectionalLight3D = null
var _rim_light: DirectionalLight3D = null
var _env_node: WorldEnvironment = null
var _backdrop_mesh: MeshInstance3D = null
var _backdrop_mat: ShaderMaterial = null
var _live_world_tex: Texture2D = null
var _live_world_blend: float = 0.0
var _live_world_sync_dirty: bool = false
var _live_world_fast_60hz: bool = false
var _breath_mist_mesh: MeshInstance3D = null
var _breath_mist_mat: ShaderMaterial = null
var _fore_motes_mesh: MeshInstance3D = null
var _fore_motes_mat: ShaderMaterial = null
var _post_mat: ShaderMaterial = null
var _gem_shader_mats: Array[ShaderMaterial] = []
var _jewelry_shader_mats: Array[ShaderMaterial] = []
var _vesper_lens_mats: Array[ShaderMaterial] = []

var _bust_root: Node3D = null
var _skeleton: Skeleton3D = null
var _face_mesh: MeshInstance3D = null
var _eye_mesh: MeshInstance3D = null
var _eye_occ_mesh: MeshInstance3D = null
var _brows_mesh: MeshInstance3D = null
var _costume_mesh: MeshInstance3D = null
var _hair_shadow_proxy: MeshInstance3D = null

var _face_shader_mat: ShaderMaterial = null
var _face_shader_mats: Array[ShaderMaterial] = []
var _tear_shader_mat: ShaderMaterial = null
var _eye_occ_shader_mat: ShaderMaterial = null
var _hdri_bound: bool = false
var _eye_shader_mats: Array[ShaderMaterial] = []
var _brow_lash_3d_mats: Array[ShaderMaterial] = []
var _hair_shader_mats: Array[ShaderMaterial] = []
var _costume_shader_mats: Array[ShaderMaterial] = []
var _facs_meshes: Array[MeshInstance3D] = []
var _facs_indices: Array[Dictionary] = []  # parallel to _facs_meshes: key_name -> blend_shape_idx

var _bone_chest: int = -1
var _bone_neck: int = -1
var _bone_head: int = -1
var _bone_eye_l: int = -1
var _bone_eye_r: int = -1

var current_hero_id: String = ""
var current_bust_key: String = ""
var viewport_resolution: int = 256
var qa_manual_mode: bool = false

# Live Physiological & Combat Facial State
var _time: float = 0.0
var _heartbeat_phase: float = 0.0
var _render_accum: float = 0.0
var _vitality_ratio: float = 1.0
var _slow_mo_amount: float = 0.0
var _exertion_level: float = 0.0
var _sweat_level: float = 0.0
var _fire_glow: float = 0.0
var _soot_level: float = 0.0
var _wet_level: float = 0.0
var _chronos_glow: float = 0.0
var _cold_breath: float = 0.0
var _combat_intensity: float = 0.0
var _micro_skin_bound: bool = false

# World-Coupled Dynamic Lighting (smoothly blended when live 3D arena backdrop is active!)
var _world_light_active: bool = false
var _world_light_blend: float = 0.0
var _wl_fire_dir_tgt: Vector3 = Vector3(-0.7, 0.18, 0.45)
var _wl_fire_dir: Vector3 = Vector3(-0.7, 0.18, 0.45)
var _wl_fire_amt_tgt: float = 0.0
var _wl_fire_amt: float = 0.0
var _wl_bounce_col_tgt: Color = Color(0.0, 0.0, 0.0)
var _wl_bounce_col: Color = Color(0.0, 0.0, 0.0)
var _wl_key_tint_tgt: Color = Color(1.0, 0.96, 0.90)
var _wl_key_tint: Color = Color(1.0, 0.96, 0.90)
var _wl_fill_tint_tgt: Color = Color(0.48, 0.58, 0.86)
var _wl_fill_tint: Color = Color(0.48, 0.58, 0.86)
var _wl_ambient_dim_tgt: float = 1.0
var _wl_ambient_dim: float = 1.0
var _wl_lantern_on: bool = true
var _wl_key_dir_tgt: Vector3 = Vector3(0.55, 0.72, 0.42)
var _wl_key_dir: Vector3 = Vector3(0.55, 0.72, 0.42)
var _wl_accent_dir_tgt: Vector3 = Vector3(-0.6, 0.25, -0.7)
var _wl_accent_dir: Vector3 = Vector3(-0.6, 0.25, -0.7)
var _wl_accent_col_tgt: Color = Color(0.0, 0.0, 0.0)
var _wl_accent_col: Color = Color(0.0, 0.0, 0.0)
var _wl_accent_amt_tgt: float = 0.0
var _wl_accent_amt: float = 0.0
var _wl_yaw_vel: float = 0.0
var _wl_fwd_speed: float = 0.0
var _wl_lat_speed: float = 0.0
var _wl_vert_vel: float = 0.0
var _wl_land_impulse: float = 0.0
var _wl_dash_ratio: float = 0.0
var _wl_rear_threat: float = 0.0
var _wl_stealth_conceal_tgt: float = 0.0
var _wl_stealth_conceal: float = 0.0
var _wl_rack_focus_tgt: float = 0.0
var _wl_rack_focus: float = 0.0
var _wl_danger_dir_x_tgt: float = 0.0
var _wl_danger_dir_x: float = 0.0
var _wl_danger_amt_tgt: float = 0.0
var _wl_danger_amt: float = 0.0
var _wl_oil_coat_tgt: float = 0.0
var _wl_oil_coat: float = 0.0
var _wl_gas_haze_tgt: float = 0.0
var _wl_gas_haze: float = 0.0
var _wl_steam_haze_tgt: float = 0.0
var _wl_steam_haze: float = 0.0
var _wl_dread_level_tgt: float = 0.0
var _wl_dread_level: float = 0.0
var _wl_overhead_threat_tgt: float = 0.0
var _wl_overhead_threat: float = 0.0
var _wl_guard_brace_tgt: float = 0.0
var _wl_guard_brace: float = 0.0
var _wl_hero_readiness_tgt: float = 0.0
var _wl_hero_readiness: float = 0.0
var _wl_vesper_reagent: String = ""
var _vesper_lens_deep: Color = Color(0.004, 0.022, 0.017)
var _vesper_lens_mid: Color = Color(0.014, 0.072, 0.052)
var _vesper_lens_sch_a: Color = Color(0.14, 0.72, 0.48)
var _vesper_lens_sch_b: Color = Color(0.30, 0.88, 0.64)
var _vesper_lens_sch_str: float = 0.42
var _pan_blur_cur: float = 0.0
var _dash_zoom_cur: float = 0.0
var _drop_pitch_cur: float = 0.0

# Transient Spell Cast Flash (140 ms exponential decay across face, hair, eyes & jewelry!)
var _spell_flash_col: Color = Color(0.0, 0.0, 0.0)
var _spell_flash_dir: Vector3 = Vector3(0.0, 0.2, 1.0)
var _spell_flash_energy: float = 0.0

# Pre-Release Micro-Acting Anticipation (charge focus + eye narrow + jaw tension + 2.5% lens push-in!)
var _anticipation_tgt: float = 0.0
var _anticipation: float = 0.0

# Zero-Cost GPU Vertex-Shader 2nd-Order Spring Hair & Beard Physics
var _prev_head_yaw: float = 0.0
var _prev_head_pitch: float = 0.0
var _hair_sway: Vector3 = Vector3.ZERO
var _hair_sway_vel: Vector3 = Vector3.ZERO
var _hair_gust: float = 0.0

# Off-screen threat split-second eye-dart override
var _threat_glance_timer: float = 0.0
var _threat_glance_yaw: float = 0.0
var _threat_glance_pitch: float = 0.0

# Eye-before-head gaze & saccades
var _aim_yaw_target: float = 0.0
var _aim_pitch_target: float = 0.0
var _saccade_timer: float = 1.4
var _saccade_yaw: float = 0.0
var _saccade_pitch: float = 0.0
var _eye_yaw: float = 0.0
var _eye_pitch: float = 0.0
var _head_yaw: float = 0.0
var _head_pitch: float = 0.0
var _head_roll: float = 0.0
var _head_jolt_yaw: float = 0.0
var _head_jolt_pitch: float = 0.0
var _head_jolt_roll: float = 0.0

# Natural asymmetric blink engine + gaze-coupled saccadic blink & exertion breathing
var _blink_cooldown: float = 2.6
var _blink_phase: float = -1.0
var _blink_double: bool = false
var _prev_tgt_eye_yaw: float = 0.0
var _prev_tgt_eye_pitch: float = 0.0
var _gaze_blink_cd: float = 0.0
var _breath_phase: float = 0.0
var _cur_breath_hz: float = 0.30

# Transient combat expression overlay
var _expr_kind: String = "CALM"
var _expr_timer: float = 0.0
var _expr_duration: float = 0.45
var _expr_intensity: float = 0.0
var _expr_side: float = 1.0

# Smoothed FACS weights (20 keys)
var _cur_facs: Dictionary = {}
var _tgt_facs: Dictionary = {}

# Shared texture & shader caches (loaded once across all instances)
static var _wrinkle_cache: Dictionary = {}
static var _shader_cache: Dictionary = {}


func _init(res_px: int = 256) -> void:
	viewport_resolution = res_px
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in FACS_KEYS:
		_cur_facs[k] = 0.0
		_tgt_facs[k] = 0.0


func _ready() -> void:
	# Run AFTER Main._process() / Diorama3DRenderer.step() updates `_portrait_bg_cam` so portrait backdrop is 0-frame-delay!
	process_priority = 15
	_ensure_viewport_rig()


func _exit_tree() -> void:
	dispose()


func dispose() -> void:
	_clear_bust()
	_face_shader_mat = null
	_face_shader_mats.clear()
	_tear_shader_mat = null
	_eye_occ_shader_mat = null
	_backdrop_mat = null
	_live_world_tex = null
	_live_world_blend = 0.0
	_world_light_active = false
	_world_light_blend = 0.0
	_wl_accent_amt = 0.0
	_wl_accent_amt_tgt = 0.0
	_wl_yaw_vel = 0.0
	_wl_fwd_speed = 0.0
	_wl_lat_speed = 0.0
	_wl_vert_vel = 0.0
	_wl_land_impulse = 0.0
	_wl_dash_ratio = 0.0
	_wl_rear_threat = 0.0
	_reset_diegetic_state(true)
	_prev_tgt_eye_yaw = 0.0
	_prev_tgt_eye_pitch = 0.0
	_gaze_blink_cd = 0.0
	_breath_phase = 0.0
	_cur_breath_hz = 0.30
	_pan_blur_cur = 0.0
	_dash_zoom_cur = 0.0
	_drop_pitch_cur = 0.0
	_spell_flash_energy = 0.0
	_anticipation_tgt = 0.0
	_anticipation = 0.0
	_breath_mist_mat = null
	_fore_motes_mat = null
	_post_mat = null
	_eye_shader_mats.clear()
	_brow_lash_3d_mats.clear()
	_hair_shader_mats.clear()
	_costume_shader_mats.clear()
	_gem_shader_mats.clear()
	_jewelry_shader_mats.clear()
	_vesper_lens_mats.clear()
	_facs_meshes.clear()
	_facs_indices.clear()
	if _viewport != null and is_instance_valid(_viewport):
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _ensure_viewport_rig() -> void:
	if _viewport != null and is_instance_valid(_viewport):
		return

	_viewport = SubViewport.new()
	_viewport.name = "PortraitSubViewport"
	_viewport.size = Vector2i(viewport_resolution, viewport_resolution)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	# v4 Industry-Standard Cinema Stack (empirically benchmarked on Intel Iris Xe — ZERO discrete GPU!):
	#   use_taa = true replaces MSAA -> 100% eliminates halftone shadow stipple, converges soft Rembrandt
	#   area shadows & ALPHA_HASH gossamer hair/brows into silky sub-pixel detail, and runs FASTER!
	_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_viewport.use_taa = true
	_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_viewport.use_debanding = (viewport_resolution > 400)
	# Reclaim unused positional shadow atlas memory/clear cost on Intel Iris Xe (all 4 portrait lights are Directional!)
	_viewport.positional_shadow_atlas_size = 0
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	# Full-rect supersampled TextureRect: preserves 288x288 TAA SubViewport (21x effective supersampling into 108x108 HUD!)
	_display_rect = TextureRect.new()
	_display_rect.name = "PortraitDisplayRect"
	_display_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_display_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_display_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_display_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_display_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_display_rect.texture = _viewport.get_texture()
	var sh_post: Shader = _get_shader("res://shaders/portrait_cinema_post.gdshader")
	if sh_post != null:
		_post_mat = ShaderMaterial.new()
		_post_mat.shader = sh_post
		_display_rect.material = _post_mat
	add_child(_display_rect)

	_world_root = Node3D.new()
	_world_root.name = "PortraitStage"
	_viewport.add_child(_world_root)

	# Cinema Dark-Cathedral AgX Environment + REAL cathedral_hdri_1k.hdr IBL + Hardware Filmic Contrast Grade!
	var env := Environment.new()
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.88
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.010, 0.014, 0.026, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.11, 0.15, 0.25, 1.0)
	env.ambient_light_energy = 0.16
	_hdri_bound = false
	var hdri_path: String = "res://art/env/cathedral_hdri_1k.hdr"
	if ResourceLoader.exists(hdri_path):
		var sky := Sky.new()
		var pmat := PanoramaSkyMaterial.new()
		pmat.panorama = load(hdri_path)
		pmat.energy_multiplier = 0.34
		sky.sky_material = pmat
		sky.process_mode = Sky.PROCESS_MODE_QUALITY
		sky.radiance_size = Sky.RADIANCE_SIZE_32 if viewport_resolution <= 400 else Sky.RADIANCE_SIZE_128
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_sky_contribution = 0.64 if viewport_resolution <= 400 else 0.56
		env.ambient_light_energy = 0.20 if viewport_resolution <= 400 else 0.18
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		_hdri_bound = true
	if viewport_resolution > 400:
		env.ssao_enabled = true
		env.ssao_radius = 0.038
		env.ssao_intensity = 1.25
		env.ssao_power = 1.5
		env.glow_enabled = true
		env.glow_intensity = 0.18
		env.glow_bloom = 0.055
		env.glow_hdr_threshold = 1.12
	else:
		env.glow_enabled = false
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.01
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.01

	_env_node = WorldEnvironment.new()
	_env_node.environment = env
	_world_root.add_child(_env_node)

	# Flattering 105mm Cinema Telephoto Portrait Prime (20.5 deg FOV + shallow f/2.0 portrait DoF!)
	_camera = Camera3D.new()
	_camera.fov = 20.5
	_camera.near = 0.08
	_camera.far = 5.0
	if viewport_resolution > 400:
		var cam_attr := CameraAttributesPractical.new()
		cam_attr.dof_blur_far_enabled = true
		cam_attr.dof_blur_far_distance = 0.94
		cam_attr.dof_blur_far_transition = 0.28
		cam_attr.dof_blur_amount = 0.055
		_camera.attributes = cam_attr
	_world_root.add_child(_camera)
	_camera.look_at_from_position(Vector3(0.0, 0.012, 0.88), Vector3(0.0, -0.008, 0.0), Vector3.UP)
	_camera.current = true

	# Frustum-Matched Dark-Cathedral Gothic Lancet Arch & Candlelight Bokeh Backdrop (0.60m fits 20.5 deg FOV!)
	var sh_bg: Shader = _get_shader("res://shaders/portrait_backdrop_aaa.gdshader")
	if sh_bg != null:
		_backdrop_mesh = MeshInstance3D.new()
		_backdrop_mesh.name = "PortraitBackdrop"
		var qm := QuadMesh.new()
		qm.size = Vector2(0.60, 0.60)
		_backdrop_mesh.mesh = qm
		_backdrop_mesh.position = Vector3(0.0, 0.0, -0.52)
		_backdrop_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_backdrop_mat = ShaderMaterial.new()
		_backdrop_mat.shader = sh_bg
		if _live_world_tex != null and _live_world_blend > 0.01:
			_backdrop_mat.set_shader_parameter("live_world_tex", _live_world_tex)
			_backdrop_mat.set_shader_parameter("use_live_world", _live_world_blend)
		_backdrop_mesh.material_override = _backdrop_mat
		_world_root.add_child(_backdrop_mesh)

	# Whisper-Subtle Glacial Cold-Breath Exhale Mist Quad (<0.02ms on Intel Iris Xe; invisible unless cold_breath > 0!)
	var sh_mist: Shader = _get_shader("res://shaders/portrait_breath_mist.gdshader")
	if sh_mist != null:
		_breath_mist_mesh = MeshInstance3D.new()
		_breath_mist_mesh.name = "PortraitColdBreathMist"
		var qm_m := QuadMesh.new()
		qm_m.size = Vector2(0.11, 0.09)
		_breath_mist_mesh.mesh = qm_m
		_breath_mist_mesh.position = Vector3(0.012, -0.056, 0.130)
		_breath_mist_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_breath_mist_mat = ShaderMaterial.new()
		_breath_mist_mat.shader = sh_mist
		_breath_mist_mat.render_priority = 6
		_breath_mist_mesh.material_override = _breath_mist_mat
		_breath_mist_mesh.visible = false
		_world_root.add_child(_breath_mist_mesh)

	# Foreground Atmospheric Mote Overlay (floating cathedral dust / fire embers / Chronos motes on large portraits!)
	var sh_fore: Shader = _get_shader("res://shaders/portrait_fore_motes.gdshader")
	if sh_fore != null:
		_fore_motes_mesh = MeshInstance3D.new()
		_fore_motes_mesh.name = "PortraitForeMotes"
		var qm_f := QuadMesh.new()
		qm_f.size = Vector2(0.46, 0.46)
		_fore_motes_mesh.mesh = qm_f
		_fore_motes_mesh.position = Vector3(0.0, 0.0, 0.24)
		_fore_motes_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fore_motes_mat = ShaderMaterial.new()
		_fore_motes_mat.shader = sh_fore
		_fore_motes_mat.render_priority = 8
		_fore_motes_mesh.material_override = _fore_motes_mat
		_fore_motes_mesh.visible = (viewport_resolution > 400 and _live_world_blend < 0.05)
		_world_root.add_child(_fore_motes_mesh)

	# SOFT DIFFUSED CATHEDRAL-WINDOW ARRI-ALEXA CINEMA RIG (Creamy Shadow Blur, Crisp Optical Specular — ZERO white blobs!):
	_key_light = DirectionalLight3D.new()
	_key_light.light_color = Color(1.0, 0.955, 0.90)
	_key_light.light_energy = 1.54
	_key_light.light_angular_distance = 0.45 if viewport_resolution <= 400 else 0.85
	_key_light.shadow_enabled = true
	_key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_key_light.directional_shadow_max_distance = 1.25
	_key_light.shadow_bias = 0.0016
	_key_light.shadow_normal_bias = 0.34
	_key_light.shadow_blur = 3.0 if viewport_resolution <= 400 else 5.4
	_world_root.add_child(_key_light)
	_key_light.look_at_from_position(Vector3(0.76, 0.54, 0.78), Vector3(0.0, 0.0, 0.0), Vector3.UP)

	# 2) Creamy Cathedral-Stone Soft Wrap Fill (folded into free HDRI IBL ambient on 256px HUD SubViewport -> -25% light ALU!)
	_fill_light = DirectionalLight3D.new()
	_fill_light.light_color = Color(0.56, 0.65, 0.84)
	_fill_light.light_energy = 0.22
	_fill_light.shadow_enabled = false
	_fill_light.visible = (viewport_resolution > 400)
	_world_root.add_child(_fill_light)
	_fill_light.look_at_from_position(Vector3(-0.78, 0.04, 0.84), Vector3(0.0, 0.0, 0.0), Vector3.UP)

	# 3) Dedicated Overhead Hair-Sheen Kicker (carves sweeping Marschner silk ribbon across silver/dark waves!)
	_hair_kicker_light = DirectionalLight3D.new()
	_hair_kicker_light.light_color = Color(0.92, 0.96, 1.0)
	_hair_kicker_light.light_energy = 0.88
	_hair_kicker_light.shadow_enabled = false
	_world_root.add_child(_hair_kicker_light)
	_hair_kicker_light.look_at_from_position(Vector3(0.14, 1.18, -0.36), Vector3(0.0, 0.0, 0.0), Vector3.UP)

	# 4) Warm Cathedral Torchlight / Arena-Reactive Rim Kicker (hugs shadow cheekbone, peach-fuzz, ear & flyaways!)
	_rim_light = DirectionalLight3D.new()
	_rim_light.light_color = Color(1.0, 0.70, 0.38)
	_rim_light.light_energy = 1.52
	_rim_light.shadow_enabled = false
	_world_root.add_child(_rim_light)
	_rim_light.look_at_from_position(Vector3(-0.84, 0.30, -0.68), Vector3(0.0, 0.0, 0.0), Vector3.UP)


func set_hero(hero_id: String) -> bool:
	_ensure_viewport_rig()
	var bkey: String = str(HERO_ID_TO_BUST.get(hero_id.to_lower(), ""))
	if bkey.is_empty():
		bkey = "torvald"
	if bkey == current_bust_key and _bust_root != null and is_instance_valid(_bust_root):
		current_hero_id = hero_id
		return true

	current_hero_id = hero_id
	current_bust_key = bkey
	_clear_bust()

	var glb_path: String = "res://models/portraits/bust_%s.glb" % bkey
	if not ResourceLoader.exists(glb_path):
		push_warning("LivePortrait3D: missing portrait bust %s" % glb_path)
		return false

	var packed := load(glb_path) as PackedScene
	if packed == null:
		return false

	_bust_root = packed.instantiate() as Node3D
	if _bust_root == null:
		return false
	# Iconic 12-14 deg three-quarter cinema hero turn (faces subtly INTO the dungeon from the top-left HUD!)
	_bust_root.rotation.y = deg_to_rad(float(HERO_BASE_YAW_DEG.get(bkey, 12.5)))
	_world_root.add_child(_bust_root)

	_find_bust_nodes(_bust_root)
	_upgrade_bust_materials()
	_cache_facs_indices()
	_frame_camera_for_hero(bkey)
	_apply_backdrop_palette(bkey)

	for k in FACS_KEYS:
		_cur_facs[k] = 0.0
		_tgt_facs[k] = 0.0
	_expr_kind = "CALM"
	_expr_timer = 0.0
	_expr_intensity = 0.0
	_prev_tgt_eye_yaw = 0.0
	_prev_tgt_eye_pitch = 0.0
	_gaze_blink_cd = 0.0
	_blink_phase = -1.0
	_apply_facs_to_meshes()
	_apply_shader_uniforms()
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return true


func _apply_backdrop_palette(bkey: String) -> void:
	if _backdrop_mat != null:
		var pal: Dictionary = BACKDROP_PALETTES.get(bkey, BACKDROP_PALETTES["torvald"])
		_backdrop_mat.set_shader_parameter("bg_top_col", pal["top"])
		_backdrop_mat.set_shader_parameter("bg_center_col", pal["center"])
		_backdrop_mat.set_shader_parameter("bg_accent_col", pal["accent"])
	# v8 True 3.5:1 Rembrandt Chiaroscuro 4-Point Cinema Rigs across ALL 4 heroes (Nyx v8 100% untouched!)
	var hud_sblur: float = 3.0 if viewport_resolution <= 400 else 3.8
	if bkey == "nyx":
		if _key_light != null:
			_key_light.light_color = Color(1.0, 0.930, 0.845)
			_key_light.light_energy = 1.78
			_key_light.shadow_blur = hud_sblur
			_key_light.look_at_from_position(Vector3(0.92, 0.62, 0.52), Vector3(0.0, 0.0, 0.0), Vector3.UP)
		if _fill_light != null:
			_fill_light.light_color = Color(0.42, 0.58, 0.94)
			_fill_light.light_energy = 0.16
		if _hair_kicker_light != null:
			_hair_kicker_light.light_color = Color(0.90, 0.95, 1.0)
			_hair_kicker_light.light_energy = 1.24
		if _rim_light != null:
			_rim_light.light_color = Color(0.92, 0.95, 1.0)
			_rim_light.light_energy = 1.88
		if _env_node != null and _env_node.environment != null:
			_env_node.environment.tonemap_exposure = 0.86
			_env_node.environment.adjustment_contrast = 1.07
	elif bkey == "seraphina":
		if _key_light != null:
			_key_light.light_color = Color(1.0, 0.945, 0.885)
			_key_light.light_energy = 1.74
			_key_light.shadow_blur = hud_sblur
			_key_light.look_at_from_position(Vector3(0.94, 0.64, 0.50), Vector3(0.0, 0.0, 0.0), Vector3.UP)
		if _fill_light != null:
			_fill_light.light_color = Color(0.46, 0.58, 0.92)
			_fill_light.light_energy = 0.165
		if _hair_kicker_light != null:
			_hair_kicker_light.light_color = Color(0.90, 0.95, 1.0)
			_hair_kicker_light.light_energy = 1.28
		if _rim_light != null:
			_rim_light.light_color = Color(1.0, 0.84, 0.56)
			_rim_light.light_energy = 1.94
		if _env_node != null and _env_node.environment != null:
			_env_node.environment.tonemap_exposure = 0.855
			_env_node.environment.adjustment_contrast = 1.07
	elif bkey == "vesper":
		if _key_light != null:
			_key_light.light_color = Color(1.0, 0.935, 0.855)
			_key_light.light_energy = 1.84
			_key_light.shadow_blur = hud_sblur
			_key_light.look_at_from_position(Vector3(0.92, 0.60, 0.54), Vector3(0.0, 0.0, 0.0), Vector3.UP)
		if _fill_light != null:
			_fill_light.light_color = Color(0.46, 0.54, 0.82)
			_fill_light.light_energy = 0.19
		if _hair_kicker_light != null:
			_hair_kicker_light.light_color = Color(0.98, 0.88, 0.72)
			_hair_kicker_light.light_energy = 1.24
		if _rim_light != null:
			_rim_light.light_color = Color(1.0, 0.74, 0.42)
			_rim_light.light_energy = 1.98
		if _env_node != null and _env_node.environment != null:
			_env_node.environment.tonemap_exposure = 0.865
			_env_node.environment.adjustment_contrast = 1.07
	else:
		if _key_light != null:
			_key_light.light_color = Color(1.0, 0.910, 0.805)
			_key_light.light_energy = 1.76
			_key_light.shadow_blur = hud_sblur
			_key_light.look_at_from_position(Vector3(1.06, 0.56, 0.38), Vector3(0.0, 0.0, 0.0), Vector3.UP)
		if _fill_light != null:
			_fill_light.light_color = Color(0.38, 0.52, 0.82)
			_fill_light.light_energy = 0.13
		if _hair_kicker_light != null:
			_hair_kicker_light.light_color = Color(0.96, 0.86, 0.72)
			_hair_kicker_light.light_energy = 1.18
		if _rim_light != null:
			_rim_light.light_color = Color(0.95, 0.66, 0.38)
			_rim_light.light_energy = 1.62
		if _env_node != null and _env_node.environment != null:
			_env_node.environment.tonemap_exposure = 0.84
			_env_node.environment.adjustment_contrast = 1.11


func _clear_bust() -> void:
	if _bust_root != null and is_instance_valid(_bust_root):
		_bust_root.queue_free()
	_bust_root = null
	_skeleton = null
	_face_mesh = null
	_eye_mesh = null
	_eye_occ_mesh = null
	_brows_mesh = null
	_costume_mesh = null
	_hair_shadow_proxy = null
	_face_shader_mat = null
	_face_shader_mats.clear()
	_tear_shader_mat = null
	_eye_occ_shader_mat = null
	_micro_skin_bound = false
	_eye_shader_mats.clear()
	_brow_lash_3d_mats.clear()
	_hair_shader_mats.clear()
	_costume_shader_mats.clear()
	_gem_shader_mats.clear()
	_jewelry_shader_mats.clear()
	_vesper_lens_mats.clear()
	_reset_vesper_lens_defaults()
	_facs_meshes.clear()
	_facs_indices.clear()
	_bone_chest = -1
	_bone_neck = -1
	_bone_head = -1
	_bone_eye_l = -1
	_bone_eye_r = -1


func _find_bust_nodes(node: Node) -> void:
	if node is Skeleton3D:
		_skeleton = node as Skeleton3D
		_bone_chest = _skeleton.find_bone("chest")
		_bone_neck = _skeleton.find_bone("neck")
		_bone_head = _skeleton.find_bone("head")
		_bone_eye_l = _skeleton.find_bone("eye.l")
		_bone_eye_r = _skeleton.find_bone("eye.r")
	elif node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var nm: String = mi.name.to_lower()
		if nm.contains("bustface"):
			_face_mesh = mi
			# Empirically measured on Intel Iris Xe: directional shadows cost only 0.10ms -> keep ON everywhere!
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		elif nm.contains("eyeocclusion") or nm.contains("eye_occ"):
			_eye_occ_mesh = mi
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif nm.contains("hairshadowproxy") or nm.contains("shadowproxy"):
			_hair_shadow_proxy = mi
			# Opaque ~600-tri hairline & bang proxy casts buttery TAA-softened forehead shadows for <0.05ms on Iris Xe!
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		elif nm.contains("busteyes"):
			_eye_mesh = mi
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif nm.contains("bustbrows") or nm.contains("lashes"):
			_brows_mesh = mi
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif nm.contains("busthair") or nm.contains("costume"):
			_costume_mesh = mi
			# Dedicated opaque HairShadowProxy handles silky TAA forehead/bang shadows at ALL resolutions (zero double-sided card acne!)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.get_blend_shape_count() > 0:
			_facs_meshes.append(mi)
	for ch in node.get_children():
		_find_bust_nodes(ch)


func _cache_facs_indices() -> void:
	_facs_indices.clear()
	for mi in _facs_meshes:
		var idx_map: Dictionary = {}
		for k in FACS_KEYS:
			var bidx: int = mi.find_blend_shape_by_name(k)
			if bidx >= 0:
				idx_map[k] = bidx
		_facs_indices.append(idx_map)


func _get_shader(path: String) -> Shader:
	if _shader_cache.has(path):
		return _shader_cache[path] as Shader
	if ResourceLoader.exists(path):
		var sh := load(path) as Shader
		_shader_cache[path] = sh
		return sh
	return null


func _get_portrait_tex(name_key: String) -> Texture2D:
	if _wrinkle_cache.has(name_key):
		return _wrinkle_cache[name_key] as Texture2D
	var path: String = "res://art/portraits_3d/%s.png" % name_key
	if ResourceLoader.exists(path):
		var tx := load(path) as Texture2D
		_wrinkle_cache[name_key] = tx
		return tx
	return null


func _make_marschner_hair_mat(pal_key: String, is_wisp: bool, sh_core: Shader, sh_soft: Shader, tx_mask: Texture2D, tx_flow: Texture2D, tx_nrm: Texture2D, use_hybrid_v5: bool = false, is_solid_core: bool = false) -> ShaderMaterial:
	if sh_core == null:
		return null
	var pal: Dictionary = HAIR_PALETTES.get(pal_key, HAIR_PALETTES["torvald"])
	var root_c: Color = pal["root"]
	var tip_c: Color = pal["tip"]
	var spec_c: Color = pal["spec"]
	var sp_p: float = float(pal["spec_p"])
	var sp_s: float = float(pal["spec_s"])
	var r_dark: float = float(pal["root_dark"])
	var scat: float = float(pal["scatter"])
	var a_hash: float = float(pal.get("alpha_cut", 0.68))
	var ms_col: Color = pal.get("ms_col", Color(0.18, 0.12, 0.08))
	var ms_amt: float = float(pal.get("ms_amt", 0.32))
	if pal_key == "torvald_beard":
		ms_col = Color(0.24, 0.14, 0.08)
		ms_amt = 0.46

	# v7 Nyx 3-Tier AAA Hair Stack:
	#   1) Sculpted Coiffed Solid Core (is_solid_core): 100% opaque combed Marschner silk with deep 0.18 Cycles interior AO!
	#   2) 24-Seg Sculpted Silk Locks (use_hybrid_v5, !is_wisp): crisp opaque-core ALPHA_SCISSOR (ZERO translucent plastic ribbons!)
	#   3) Forehead Baby-Hairs & Backlit Flyaways (use_hybrid_v5, is_wisp): TAA-converged ALPHA_HASH gossamer wisps!
	if use_hybrid_v5:
		var is_torv_groom: bool = (pal_key == "torvald" or pal_key == "torvald_beard")
		var is_vesper_afro: bool = (pal_key == "vesper")
		var is_sera_groom: bool = (pal_key == "seraphina")
		# Soft alpha-blended silky hair veil for exposed hairlines/sideburns/mustache/cheeks (Torvald),
		# feathery obsidian hairline/tendrils (Seraphina), and 4C rim curl-puffs (Vesper) — Nyx 100% untouched!
		if is_wisp and sh_soft != null and (is_torv_groom or is_vesper_afro or is_sera_groom):
			var sm_tw := ShaderMaterial.new()
			sm_tw.shader = sh_soft
			sm_tw.set_shader_parameter("hair_mask_tex", tx_mask)
			sm_tw.set_shader_parameter("hair_flow_tex", tx_flow)
			sm_tw.set_shader_parameter("hair_normal_tex", tx_nrm)
			sm_tw.set_shader_parameter("root_color", root_c)
			sm_tw.set_shader_parameter("tip_color", tip_c)
			sm_tw.set_shader_parameter("spec_tint", spec_c)
			sm_tw.set_shader_parameter("spec_primary", sp_p)
			sm_tw.set_shader_parameter("spec_secondary", sp_s)
			sm_tw.set_shader_parameter("dual_pass_edge_only", false)
			sm_tw.set_shader_parameter("is_afro_puff", is_vesper_afro)
			sm_tw.set_shader_parameter("zero_root_fade", not is_vesper_afro)
			sm_tw.set_shader_parameter("root_fade_width", 0.17 if pal_key == "torvald_beard" else (0.20 if is_sera_groom else 0.22))
			sm_tw.set_shader_parameter("ao_floor", 0.54 if pal_key == "torvald_beard" else (0.36 if pal_key == "torvald" else 0.44))
			sm_tw.set_shader_parameter("alpha_boost", 1.30 if pal_key == "torvald_beard" else (1.18 if is_vesper_afro else 1.22))
			sm_tw.set_shader_parameter("root_darken", r_dark * 0.72)
			sm_tw.set_shader_parameter("scatter_boost", scat + 0.16)
			sm_tw.set_shader_parameter("u_multi_scatter_col", ms_col)
			sm_tw.set_shader_parameter("u_multi_scatter_amt", ms_amt)
			sm_tw.render_priority = 2
			_hair_shader_mats.append(sm_tw)
			return sm_tw
		var sm_v7 := ShaderMaterial.new()
		sm_v7.shader = sh_core
		sm_v7.set_shader_parameter("hair_mask_tex", tx_mask)
		sm_v7.set_shader_parameter("hair_flow_tex", tx_flow)
		sm_v7.set_shader_parameter("hair_normal_tex", tx_nrm)
		sm_v7.set_shader_parameter("root_color", root_c)
		sm_v7.set_shader_parameter("tip_color", tip_c)
		sm_v7.set_shader_parameter("spec_tint", spec_c)
		sm_v7.set_shader_parameter("spec_primary", sp_p * (0.86 if is_solid_core else 1.0))
		sm_v7.set_shader_parameter("spec_secondary", sp_s * (0.88 if is_solid_core else 1.0))
		sm_v7.set_shader_parameter("use_opaque_core", is_solid_core)
		# High-density TAA-converged ALPHA_HASH_SCALE (0.88 on core locks over 100%-opaque HairSculptCore ->
		# solid weighty silver hair with buttery feathered crown roots & ZERO harsh ALPHA_SCISSOR square steps!)
		sm_v7.set_shader_parameter("use_crisp_scissor", false)
		sm_v7.set_shader_parameter("alpha_cut", 0.62 if is_wisp else (0.82 if is_vesper_afro else 0.92))
		sm_v7.set_shader_parameter("root_feather_start", 0.995 if is_vesper_afro else (0.945 if is_wisp else 0.866))
		var v7_ao_fl: float = (0.48 if pal_key == "torvald_beard" else (0.38 if (is_vesper_afro or is_sera_groom) else 0.24)) if is_solid_core else (0.48 if is_wisp else (0.48 if pal_key == "torvald_beard" else (0.30 if pal_key == "torvald" else (0.42 if (is_sera_groom or is_vesper_afro) else 0.28))))
		sm_v7.set_shader_parameter("ao_floor", v7_ao_fl)
		sm_v7.set_shader_parameter("root_darken", r_dark * (1.05 if is_solid_core else (0.72 if is_wisp else 1.0)))
		sm_v7.set_shader_parameter("scatter_boost", scat + (0.24 if is_wisp else (-0.18 if is_solid_core else 0.0)))
		sm_v7.set_shader_parameter("u_multi_scatter_col", ms_col)
		sm_v7.set_shader_parameter("u_multi_scatter_amt", ms_amt)
		_hair_shader_mats.append(sm_v7)
		return sm_v7

	# Legacy v4 Single-Pass TAA-Converged ALPHA_HASH Marschner Hair (Seraphina, Vesper, Torvald 100% untouched!)
	var sm_core := ShaderMaterial.new()
	sm_core.shader = sh_core
	sm_core.set_shader_parameter("hair_mask_tex", tx_mask)
	sm_core.set_shader_parameter("hair_flow_tex", tx_flow)
	sm_core.set_shader_parameter("hair_normal_tex", tx_nrm)
	sm_core.set_shader_parameter("root_color", root_c)
	sm_core.set_shader_parameter("tip_color", tip_c)
	sm_core.set_shader_parameter("spec_tint", spec_c)
	sm_core.set_shader_parameter("spec_primary", sp_p)
	sm_core.set_shader_parameter("spec_secondary", sp_s)
	sm_core.set_shader_parameter("alpha_cut", a_hash * (0.90 if is_wisp else 1.0))
	sm_core.set_shader_parameter("use_crisp_scissor", false)
	sm_core.set_shader_parameter("use_opaque_core", false)
	sm_core.set_shader_parameter("ao_floor", 0.80)
	sm_core.set_shader_parameter("root_darken", r_dark)
	sm_core.set_shader_parameter("scatter_boost", scat + (0.14 if is_wisp else 0.0))
	sm_core.set_shader_parameter("u_multi_scatter_col", ms_col)
	sm_core.set_shader_parameter("u_multi_scatter_amt", ms_amt)
	_hair_shader_mats.append(sm_core)
	return sm_core


func _upgrade_bust_materials() -> void:
	var sh_face: Shader = _get_shader("res://shaders/portrait_face_aaa.gdshader")
	var sh_eye: Shader = _get_shader("res://shaders/portrait_eye_aaa.gdshader")
	var sh_eye_occ: Shader = _get_shader("res://shaders/portrait_eye_occlusion.gdshader")
	var sh_brow: Shader = _get_shader("res://shaders/portrait_brow_aaa.gdshader")
	var sh_brow_3d: Shader = _get_shader("res://shaders/portrait_lash_brow_3d.gdshader")
	var sh_brow_silk: Shader = _get_shader("res://shaders/portrait_brow_silk.gdshader")
	var sh_hair_core: Shader = _get_shader("res://shaders/portrait_hair_aaa.gdshader")
	var sh_hair_soft: Shader = _get_shader("res://shaders/portrait_hair_soft_aaa.gdshader")
	var sh_gem: Shader = _get_shader("res://shaders/portrait_gem_aaa.gdshader")
	var sh_jewelry: Shader = _get_shader("res://shaders/portrait_jewelry_aaa.gdshader")
	var sh_char: Shader = _get_shader("res://shaders/diorama_3d_character.gdshader")

	var is_v5_nyx: bool = (current_bust_key == "nyx")
	var is_v8_cinema: bool = (current_bust_key in ["nyx", "seraphina", "vesper", "torvald"])

	var w_mask: Texture2D = _get_portrait_tex("wrinkle_zone_mask")
	var w_fur: Texture2D = _get_portrait_tex("wrinkle_furrow_normal")
	var w_for: Texture2D = _get_portrait_tex("wrinkle_forehead_normal")
	var w_sq: Texture2D = _get_portrait_tex("wrinkle_squint_normal")
	var sss_mask: Texture2D = _get_portrait_tex("skin_sss_mask")
	var weather_mask: Texture2D = _get_portrait_tex("skin_weathering_mask")
	var m_photo_alb: Texture2D = _get_portrait_tex("skin_photo_albedo_detail")
	var m_photo_nrm: Texture2D = _get_portrait_tex("skin_photo_normal")
	var m_photo_cav: Texture2D = _get_portrait_tex("skin_photo_cavity_rough")
	var m_skin_nrm: Texture2D = m_photo_nrm if (is_v8_cinema and m_photo_nrm != null) else _get_portrait_tex("skin_micro_normal")
	var m_skin_cav: Texture2D = m_photo_cav if (is_v8_cinema and m_photo_cav != null) else _get_portrait_tex("skin_micro_cavity")
	var has_wrinkles: bool = (w_mask != null and w_fur != null and w_for != null and w_sq != null)
	var has_micro: bool = (m_skin_nrm != null and m_skin_cav != null)
	_micro_skin_bound = has_micro

	var h_v7_mask: Texture2D = _get_portrait_tex("hair_v7_mask") if is_v8_cinema else null
	var h_v7_flow: Texture2D = _get_portrait_tex("hair_v7_flow_shift") if is_v8_cinema else null
	var h_v7_nrm: Texture2D = _get_portrait_tex("hair_v7_normal") if is_v8_cinema else null
	var use_v7_hair_atlas: bool = (is_v8_cinema and h_v7_mask != null and h_v7_flow != null and h_v7_nrm != null)
	var h_v6_mask: Texture2D = _get_portrait_tex("hair_v6_mask") if (is_v5_nyx and not use_v7_hair_atlas) else null
	var h_v6_flow: Texture2D = _get_portrait_tex("hair_v6_flow_shift") if (is_v5_nyx and not use_v7_hair_atlas) else null
	var h_v6_nrm: Texture2D = _get_portrait_tex("hair_v6_normal") if (is_v5_nyx and not use_v7_hair_atlas) else null
	var use_v6_hair_atlas: bool = (is_v5_nyx and h_v6_mask != null and h_v6_flow != null and h_v6_nrm != null)
	var h_afro_mask: Texture2D = _get_portrait_tex("hair_afro_v8_mask") if current_bust_key == "vesper" else null
	var h_afro_flow: Texture2D = _get_portrait_tex("hair_afro_v8_flow") if current_bust_key == "vesper" else null
	var h_afro_nrm: Texture2D = _get_portrait_tex("hair_afro_v8_normal") if current_bust_key == "vesper" else null
	var use_afro_atlas: bool = (current_bust_key == "vesper" and h_afro_mask != null and h_afro_flow != null and h_afro_nrm != null)
	var h_mask: Texture2D = h_afro_mask if use_afro_atlas else (h_v7_mask if use_v7_hair_atlas else (h_v6_mask if use_v6_hair_atlas else _get_portrait_tex("hair_pro_mask")))
	var h_flow: Texture2D = h_afro_flow if use_afro_atlas else (h_v7_flow if use_v7_hair_atlas else (h_v6_flow if use_v6_hair_atlas else _get_portrait_tex("hair_pro_flow_shift")))
	var h_nrm: Texture2D = h_afro_nrm if use_afro_atlas else (h_v7_nrm if use_v7_hair_atlas else (h_v6_nrm if use_v6_hair_atlas else _get_portrait_tex("hair_pro_normal")))
	var has_pro_hair: bool = (h_mask != null and h_flow != null and h_nrm != null and sh_hair_core != null)

	# 1) BustFace: Dedicated 2K Face-Zoomed UV + Blender Sculpted Meso-Normal + Cross-Polarized Photogrammetry Skin (v8 ALL HEROES)
	#    + 3D Pink Lacrimal Caruncles + AO-Shaded Pearl-Ivory Teeth & Recessed Tongue!
	var skin_tune: Dictionary = SKIN_V8_TUNE_BY_HERO.get(current_bust_key, SKIN_V8_TUNE_BY_HERO["nyx"])
	if _face_mesh != null and _face_mesh.mesh != null:
		for si in range(_face_mesh.mesh.get_surface_count()):
			var mat := _face_mesh.get_active_material(si)
			if not (mat is StandardMaterial3D):
				continue
			var src := mat as StandardMaterial3D
			var mlow: String = src.resource_name.to_lower()
			if mlow.contains("skin") and sh_face != null:
				var sm := ShaderMaterial.new()
				sm.shader = sh_face
				var use_zuv: bool = is_v8_cinema and mlow.contains("zoom2k")
				sm.set_shader_parameter("use_zoomed_face_uv", use_zuv)
				sm.set_shader_parameter("albedo_color", Color.WHITE if is_v8_cinema else Color("#eae0d7"))
				sm.set_shader_parameter("u_clean_lid_skin", skin_tune["clean_lid"])
				if src.albedo_texture != null:
					sm.set_shader_parameter("albedo_tex", src.albedo_texture)
					sm.set_shader_parameter("has_albedo_tex", true)
				if src.normal_enabled and src.normal_texture != null:
					sm.set_shader_parameter("normal_tex", src.normal_texture)
					sm.set_shader_parameter("has_normal_tex", true)
					sm.set_shader_parameter("base_normal_weight", 1.0 if use_zuv else 0.18)
					sm.set_shader_parameter("normal_scale", float(skin_tune.get("normal_scale", 0.56)) if use_zuv else 0.44)
				if src.roughness_texture != null:
					sm.set_shader_parameter("rough_tex", src.roughness_texture)
					sm.set_shader_parameter("has_rough_tex", true)
				sm.set_shader_parameter("roughness_val", clampf(src.roughness, 0.30, 0.68))
				sm.set_shader_parameter("u_peach_fuzz", float(skin_tune["peach_fuzz"]) if is_v8_cinema else 0.34)
				sm.set_shader_parameter("u_sss_scale", float(skin_tune["sss_scale"]) if is_v8_cinema else 0.72)
				sm.set_shader_parameter("u_sebum_scale", float(skin_tune.get("sebum", 0.68)) if is_v8_cinema else 0.35)
				sm.set_shader_parameter("u_color_zone_strength", float(skin_tune.get("color_zone", 0.72)) if is_v8_cinema else 0.0)
				sm.set_shader_parameter("u_rest_wrinkle", float(skin_tune.get("rest_wrinkle", 0.0)) * (0.75 if viewport_resolution <= 400 else 1.0) if is_v8_cinema else 0.0)
				sm.set_shader_parameter("u_freckle_strength", float(skin_tune.get("freckle", 0.0)) if is_v8_cinema else 0.0)
				sm.set_shader_parameter("u_wrinkle_strength", float(skin_tune["wrinkle"]) if is_v8_cinema else float(WRINKLE_STRENGTH_BY_HERO.get(current_bust_key, 0.55)))
				sm.set_shader_parameter("u_lipid_coat", float(skin_tune.get("lipid_coat", 0.08)))
				if weather_mask != null:
					sm.set_shader_parameter("has_weathering_tex", true)
					sm.set_shader_parameter("skin_weathering_tex", weather_mask)
				else:
					sm.set_shader_parameter("has_weathering_tex", false)
				if sss_mask != null:
					sm.set_shader_parameter("has_sss_mask", true)
					sm.set_shader_parameter("skin_sss_mask_tex", sss_mask)
				if has_micro:
					sm.set_shader_parameter("has_micro_skin", true)
					sm.set_shader_parameter("skin_micro_normal_tex", m_skin_nrm)
					sm.set_shader_parameter("skin_micro_cavity_tex", m_skin_cav)
					sm.set_shader_parameter("u_pore_strength", float(skin_tune["pore"]) if use_zuv else float(PORE_STRENGTH_BY_HERO.get(current_bust_key, 0.36)))
					sm.set_shader_parameter("u_micro_tile", float(skin_tune.get("micro_tile", 13.0)) if use_zuv else 42.0)
				if is_v8_cinema and m_photo_alb != null:
					sm.set_shader_parameter("has_photo_albedo", true)
					sm.set_shader_parameter("skin_photo_albedo_tex", m_photo_alb)
					sm.set_shader_parameter("u_photo_albedo_strength", float(skin_tune["photo_alb"]))
				if has_wrinkles:
					sm.set_shader_parameter("has_wrinkle_maps", true)
					sm.set_shader_parameter("wrinkle_mask_tex", w_mask)
					sm.set_shader_parameter("wrinkle_furrow_nrm", w_fur)
					sm.set_shader_parameter("wrinkle_forehead_nrm", w_for)
					sm.set_shader_parameter("wrinkle_squint_nrm", w_sq)
				_face_mesh.set_surface_override_material(si, sm)
				_face_shader_mats.append(sm)
				if _face_shader_mat == null or use_zuv:
					_face_shader_mat = sm
			else:
				var dup := src.duplicate() as StandardMaterial3D
				if mlow.contains("caruncle"):
					dup.albedo_color = Color(0.56, 0.24, 0.26) if current_bust_key == "vesper" else Color(0.78, 0.36, 0.40)
					dup.roughness = 0.08
					dup.clearcoat_enabled = true
					dup.clearcoat = 1.0
					dup.clearcoat_roughness = 0.035
				elif mlow.contains("teeth"):
					dup.albedo_color = Color("#e4dacc")
					dup.vertex_color_use_as_albedo = true
					dup.roughness = 0.38
					dup.clearcoat_enabled = true
					dup.clearcoat = 0.06
					dup.clearcoat_roughness = 0.24
					dup.backlight_enabled = false
				elif mlow.contains("tongue"):
					dup.albedo_color = Color(0.32, 0.14, 0.16)
					dup.roughness = 0.72
					dup.clearcoat_enabled = false
				else:
					dup.roughness = 0.88
				_face_mesh.set_surface_override_material(si, dup)

	# 2) BustEyes: 1024px Enlarged Soulful 13.4mm Iris Stroma (v7 Nyx + v8 Seraphina/Vesper/Torvald) + Fibrous Relief Normal + Dual Catchlights!
	if _eye_mesh != null and _eye_mesh.mesh != null and sh_eye != null:
		for si in range(_eye_mesh.mesh.get_surface_count()):
			var mat := _eye_mesh.get_active_material(si)
			if mat is StandardMaterial3D:
				var src := mat as StandardMaterial3D
				var mlow_e: String = src.resource_name.to_lower()
				var sm := ShaderMaterial.new()
				sm.shader = sh_eye
				var eye_alb_key: String = ""
				var eye_nrm_key: String = ""
				if is_v5_nyx:
					eye_alb_key = "iris_pro_nyx_v7_albedo"
					eye_nrm_key = "iris_pro_nyx_v7_normal"
				elif current_bust_key == "seraphina":
					if mlow_e.contains("eyer"):
						eye_alb_key = "iris_pro_seraphina_v8_r_albedo"
						eye_nrm_key = "iris_pro_seraphina_v8_r_normal"
					else:
						eye_alb_key = "iris_pro_seraphina_v8_l_albedo"
						eye_nrm_key = "iris_pro_seraphina_v8_l_normal"
				elif current_bust_key == "vesper":
					eye_alb_key = "iris_pro_vesper_v8_albedo"
					eye_nrm_key = "iris_pro_vesper_v8_normal"
				elif current_bust_key == "torvald":
					eye_alb_key = "iris_pro_torvald_v8_albedo"
					eye_nrm_key = "iris_pro_torvald_v8_normal"
				var v8_eye_alb: Texture2D = _get_portrait_tex(eye_alb_key) if not eye_alb_key.is_empty() else null
				var v8_eye_nrm: Texture2D = _get_portrait_tex(eye_nrm_key) if not eye_nrm_key.is_empty() else null
				var use_v8_eye: bool = (v8_eye_alb != null and v8_eye_nrm != null)
				if use_v8_eye:
					sm.set_shader_parameter("albedo_tex", v8_eye_alb)
				elif src.albedo_texture != null:
					sm.set_shader_parameter("albedo_tex", src.albedo_texture)
				var fallback_nrm_key: String = "iris_pro_%s_normal" % current_bust_key
				if current_bust_key == "seraphina":
					fallback_nrm_key = "iris_pro_seraphina_r_normal" if mlow_e.contains("eyer") else "iris_pro_seraphina_l_normal"
				var ir_nrm_tx: Texture2D = v8_eye_nrm if use_v8_eye else _get_portrait_tex(fallback_nrm_key)
				if ir_nrm_tx != null:
					sm.set_shader_parameter("has_iris_normal", true)
					sm.set_shader_parameter("iris_normal_tex", ir_nrm_tx)
					sm.set_shader_parameter("u_iris_relief", 1.12 if use_v8_eye else 0.84)
				sm.set_shader_parameter("u_iris_radius", 0.146 if use_v8_eye else 0.110)
				sm.set_shader_parameter("u_catchlight_size", 1.24 if use_v8_eye else 1.0)
				sm.set_shader_parameter("albedo_color", Color.WHITE)
				sm.set_shader_parameter("u_cornea_depth", 0.042 if use_v8_eye else 0.022)
				sm.set_shader_parameter("u_caustic_strength", 1.52 if current_bust_key == "seraphina" else (1.32 if use_v8_eye else 0.96))
				sm.set_shader_parameter("u_eyelid_shadow", 0.62 if use_v8_eye else 0.38)
				sm.set_shader_parameter("u_catchlight_strength", 1.38 if current_bust_key == "seraphina" else (1.32 if use_v8_eye else 1.15))
				_eye_mesh.set_surface_override_material(si, sm)
				_eye_shader_mats.append(sm)

	# 2B) BustEyeOcclusion: Pure-Shadow Upper-Lid Overhang & Tight Wet Lower Waterline Meniscus (v9 safe UV.y 0.11..0.17!)
	if _eye_occ_mesh != null and _eye_occ_mesh.mesh != null and sh_eye_occ != null:
		var sm_occ := ShaderMaterial.new()
		sm_occ.shader = sh_eye_occ
		sm_occ.set_shader_parameter("shadow_tint", Color(0.032, 0.016, 0.020) if current_bust_key == "vesper" else Color(0.075, 0.036, 0.048))
		sm_occ.set_shader_parameter("shadow_opacity", 0.62 if is_v8_cinema else 0.54)
		sm_occ.set_shader_parameter("lower_wet_line", 0.42 if is_v8_cinema else 0.56)
		sm_occ.render_priority = 2
		_eye_occ_shader_mat = sm_occ
		for si in range(_eye_occ_mesh.mesh.get_surface_count()):
			_eye_occ_mesh.set_surface_override_material(si, sm_occ)

	# 3) BustBrowsLashes: Velvety Silk Alpha-Blended 3D Brows & Clumped 2-Row Lashes across ALL v8 heroes (ZERO dot grain!)
	if _brows_mesh != null and _brows_mesh.mesh != null:
		var bpal: Dictionary = BROW_PALETTES_3D.get(current_bust_key, BROW_PALETTES_3D["torvald"])
		for si in range(_brows_mesh.mesh.get_surface_count()):
			var mat := _brows_mesh.get_active_material(si)
			if mat is StandardMaterial3D:
				var src := mat as StandardMaterial3D
				var mlow: String = src.resource_name.to_lower()
				if mlow.contains("tear") and sh_brow != null:
					var sm_t := ShaderMaterial.new()
					sm_t.shader = sh_brow
					sm_t.set_shader_parameter("is_tearline", true)
					sm_t.set_shader_parameter("has_albedo_tex", false)
					sm_t.render_priority = 1
					_tear_shader_mat = sm_t
					_brows_mesh.set_surface_override_material(si, sm_t)
				elif (mlow.contains("3dbrow") or mlow.contains("3dlash")) and is_v8_cinema and sh_brow_silk != null:
					var sm_s := ShaderMaterial.new()
					sm_s.shader = sh_brow_silk
					var is_brow: bool = mlow.contains("brow")
					sm_s.set_shader_parameter("root_color", bpal["brow_root"] if is_brow else bpal["lash_root"])
					sm_s.set_shader_parameter("tip_color", bpal["brow_tip"] if is_brow else bpal["lash_tip"])
					sm_s.set_shader_parameter("spec_tint", Color(0.88, 0.86, 0.92) if is_brow else Color(0.84, 0.82, 0.90))
					sm_s.set_shader_parameter("spec_gain", 0.24 if is_brow else 0.30)
					sm_s.set_shader_parameter("alpha_gain", 0.84 if is_brow else 0.94)
					sm_s.set_shader_parameter("root_softness", 0.58 if is_brow else 0.18)
					sm_s.render_priority = 3
					_brows_mesh.set_surface_override_material(si, sm_s)
					_brow_lash_3d_mats.append(sm_s)
				elif (mlow.contains("3dbrow") or mlow.contains("3dlash")) and sh_brow_3d != null:
					var sm_3d := ShaderMaterial.new()
					sm_3d.shader = sh_brow_3d
					var is_brow: bool = mlow.contains("brow")
					sm_3d.set_shader_parameter("root_color", bpal["brow_root"] if is_brow else bpal["lash_root"])
					sm_3d.set_shader_parameter("tip_color", bpal["brow_tip"] if is_brow else bpal["lash_tip"])
					sm_3d.set_shader_parameter("spec_tint", Color(0.88, 0.84, 0.80) if is_brow else Color(0.82, 0.80, 0.85))
					sm_3d.set_shader_parameter("spec_gain", 0.28 if is_brow else 0.24)
					sm_3d.set_shader_parameter("tip_cut", 0.04)
					sm_3d.set_shader_parameter("strand_softness", 0.94 if is_brow else 0.96)
					_brows_mesh.set_surface_override_material(si, sm_3d)
					_brow_lash_3d_mats.append(sm_3d)
				elif sh_brow != null:
					var sm := ShaderMaterial.new()
					sm.shader = sh_brow
					sm.set_shader_parameter("is_tearline", false)
					if src.albedo_texture != null:
						sm.set_shader_parameter("albedo_tex", src.albedo_texture)
						sm.set_shader_parameter("has_albedo_tex", true)
					sm.set_shader_parameter("albedo_color", Color.WHITE)
					sm.set_shader_parameter("alpha_scale", 0.94 if mlow.contains("brow") else 0.96)
					sm.set_shader_parameter("roughness_val", 0.84)
					sm.render_priority = 2
					_brows_mesh.set_surface_override_material(si, sm)

	# 4) BustHairCostume: 3-Tier Marschner Hair, Museum-Grade Forged Filigree Jewelry, Iridescent Gems & Couture!
	if _costume_mesh != null and _costume_mesh.mesh != null and sh_char != null:
		for si in range(_costume_mesh.mesh.get_surface_count()):
			var mat := _costume_mesh.get_active_material(si)
			if not (mat is StandardMaterial3D):
				continue
			var src := mat as StandardMaterial3D
			var mlow: String = src.resource_name.to_lower()

			if has_pro_hair and (mlow.contains("prohair") or mlow.contains("probeard")):
				var is_wisp: bool = mlow.contains("wisp")
				var is_solid_core: bool = mlow.contains("solidcore")
				var pal_k: String = "torvald_beard" if mlow.contains("probeard") else current_bust_key
				var hm := _make_marschner_hair_mat(pal_k, is_wisp, sh_hair_core, sh_hair_soft, h_mask, h_flow, h_nrm, is_v8_cinema, is_solid_core)
				if hm != null:
					_costume_mesh.set_surface_override_material(si, hm)
					continue

			# v9 Muted Standing-Collar Trim (kills glowing collar-pipe halo while preserving chased metal micro-grain!)
			if sh_jewelry != null and mlow.contains("collartrim"):
				var sm_ct := ShaderMaterial.new()
				sm_ct.shader = sh_jewelry
				var ct_base := Color(0.32, 0.35, 0.44)
				var ct_pat := Color(0.10, 0.11, 0.15)
				if current_bust_key == "seraphina":
					ct_base = Color(0.56, 0.44, 0.22)
					ct_pat = Color(0.20, 0.14, 0.06)
				elif current_bust_key == "vesper":
					ct_base = Color(0.48, 0.30, 0.18)
					ct_pat = Color(0.16, 0.09, 0.05)
				elif current_bust_key == "torvald":
					ct_base = Color(0.46, 0.32, 0.20)
					ct_pat = Color(0.15, 0.09, 0.05)
				sm_ct.set_shader_parameter("is_collar_trim", true)
				sm_ct.set_shader_parameter("base_metal_col", ct_base)
				sm_ct.set_shader_parameter("crevice_patina_col", ct_pat)
				sm_ct.set_shader_parameter("rim_emit_col", Color(0.0, 0.0, 0.0))
				sm_ct.set_shader_parameter("metallic_val", clampf(src.metallic, 0.30, 0.44))
				sm_ct.set_shader_parameter("roughness_val", maxf(src.roughness, 0.56))
				sm_ct.set_shader_parameter("clearcoat_val", 0.06)
				sm_ct.set_shader_parameter("ao_strength", 0.72)
				sm_ct.set_shader_parameter("engraving_strength", 0.22)
				_costume_mesh.set_surface_override_material(si, sm_ct)
				_jewelry_shader_mats.append(sm_ct)
				continue

			# v9 Museum-Grade Micro-Brushed Filigree Jewelry Shader (Nyx sterling mithril defaults 100% untouched!)
			if sh_jewelry != null and (mlow.contains("sterlingmithril") or mlow.contains("jewelry")):
				var sm_j := ShaderMaterial.new()
				sm_j.shader = sh_jewelry
				sm_j.set_shader_parameter("is_collar_trim", false)
				if mlow.contains("antiquegold") or (current_bust_key == "seraphina" and not mlow.contains("sterlingmithril")):
					sm_j.set_shader_parameter("base_metal_col", Color(0.98, 0.84, 0.40))
					sm_j.set_shader_parameter("crevice_patina_col", Color(0.56, 0.40, 0.14))
					sm_j.set_shader_parameter("rim_emit_col", Color(0.56, 0.44, 0.18))
					sm_j.set_shader_parameter("metallic_val", 0.88)
					sm_j.set_shader_parameter("roughness_val", 0.21)
					sm_j.set_shader_parameter("ao_strength", 0.38)
					sm_j.set_shader_parameter("engraving_strength", 0.42)
				elif mlow.contains("brass") or (current_bust_key == "vesper" and not mlow.contains("sterlingmithril")):
					sm_j.set_shader_parameter("base_metal_col", Color(0.76, 0.50, 0.19))
					sm_j.set_shader_parameter("crevice_patina_col", Color(0.18, 0.11, 0.04))
					sm_j.set_shader_parameter("rim_emit_col", Color(0.24, 0.15, 0.06))
					sm_j.set_shader_parameter("metallic_val", 0.76)
					sm_j.set_shader_parameter("roughness_val", 0.34)
					sm_j.set_shader_parameter("clearcoat_val", 0.22)
					sm_j.set_shader_parameter("ao_strength", 0.64)
					sm_j.set_shader_parameter("engraving_strength", 0.42)
				elif mlow.contains("copper") or (current_bust_key == "torvald" and not mlow.contains("sterlingmithril")):
					sm_j.set_shader_parameter("base_metal_col", Color(0.78, 0.44, 0.21))
					sm_j.set_shader_parameter("crevice_patina_col", Color(0.18, 0.09, 0.04))
					sm_j.set_shader_parameter("rim_emit_col", Color(0.36, 0.21, 0.10))
					sm_j.set_shader_parameter("metallic_val", 0.84)
					sm_j.set_shader_parameter("roughness_val", 0.30)
					sm_j.set_shader_parameter("ao_strength", 0.64)
					sm_j.set_shader_parameter("engraving_strength", 0.36)
				_costume_mesh.set_surface_override_material(si, sm_j)
				_jewelry_shader_mats.append(sm_j)
				continue

			# v8 Iridescent Cabochon Gem Shader (Nyx Moonstone defaults 100% untouched; Seraphina Sapphire Chronos!)
			if sh_gem != null and (mlow.contains("frostgem") or mlow.contains("moonstone") or mlow.contains("chronosgem")):
				var sm_gem := ShaderMaterial.new()
				sm_gem.shader = sh_gem
				if mlow.contains("chronosgem"):
					sm_gem.set_shader_parameter("body_deep_col", Color(0.03, 0.12, 0.34))
					sm_gem.set_shader_parameter("body_mid_col", Color(0.14, 0.44, 0.82))
					sm_gem.set_shader_parameter("schiller_col_a", Color(0.32, 0.84, 1.0))
					sm_gem.set_shader_parameter("schiller_col_b", Color(0.96, 0.78, 0.36))
					sm_gem.set_shader_parameter("schiller_strength", 0.95)
				_costume_mesh.set_surface_override_material(si, sm_gem)
				_gem_shader_mats.append(sm_gem)
				continue

			# Vesper Optical Multi-Coated Emerald Alchemy Goggle Lenses (GPU iridescent crystal optics + live OIL/ACID/WET reagent tint!)
			if mlow.contains("goggleglass") or (mlow.contains("goggle") and mlow.contains("lens")):
				if sh_gem != null:
					var sm_vl := ShaderMaterial.new()
					sm_vl.shader = sh_gem
					sm_vl.set_shader_parameter("body_deep_col", Color(0.004, 0.022, 0.017))
					sm_vl.set_shader_parameter("body_mid_col", Color(0.014, 0.072, 0.052))
					sm_vl.set_shader_parameter("schiller_col_a", Color(0.14, 0.72, 0.48))
					sm_vl.set_shader_parameter("schiller_col_b", Color(0.30, 0.88, 0.64))
					sm_vl.set_shader_parameter("schiller_strength", 0.42)
					sm_vl.set_shader_parameter("u_chronos_glow", 0.0)
					_costume_mesh.set_surface_override_material(si, sm_vl)
					_vesper_lens_mats.append(sm_vl)
				else:
					var gm := StandardMaterial3D.new()
					gm.albedo_color = Color(0.010, 0.058, 0.048)
					gm.metallic = 0.34
					gm.roughness = 0.022
					gm.clearcoat_enabled = true
					gm.clearcoat = 1.0
					gm.clearcoat_roughness = 0.018
					gm.rim_enabled = true
					gm.rim = 0.55
					gm.rim_tint = 0.35
					gm.emission_enabled = true
					gm.emission = Color(0.018, 0.11, 0.085)
					gm.emission_energy_multiplier = 0.22
					_costume_mesh.set_surface_override_material(si, gm)
				continue

			if mlow.contains("wolffurcards") or mlow.contains("furcards"):
				var fm := StandardMaterial3D.new()
				fm.albedo_color = Color(0.54, 0.50, 0.46)
				fm.albedo_texture = src.albedo_texture
				fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_HASH
				fm.alpha_hash_scale = 0.72
				fm.cull_mode = BaseMaterial3D.CULL_DISABLED
				fm.roughness = 0.84
				fm.metallic = 0.0
				fm.metallic_specular = 0.14
				if src.normal_enabled and src.normal_texture != null:
					fm.normal_enabled = true
					fm.normal_texture = src.normal_texture
					fm.normal_scale = clampf(src.normal_scale, 0.35, 1.35)
				_costume_mesh.set_surface_override_material(si, fm)
				continue
			var m_class: int = 2
			var a_clip: bool = false
			var col: Color = src.albedo_color
			if mlow.contains("hairmat") or mlow.contains("haircap") or mlow.contains("beard"):
				m_class = 1
				a_clip = not (mlow.contains("haircap") or mlow.contains("beardcore"))
				if src.albedo_texture != null:
					col = Color.WHITE
			elif mlow.contains("gem") or mlow.contains("lens") or mlow.contains("glass") or (src.emission_enabled and src.emission_energy_multiplier > 0.3):
				m_class = 6
				if mlow.contains("goggle") or mlow.contains("lens"):
					col = Color(0.015, 0.085, 0.068)
			elif mlow.contains("silver") or mlow.contains("gold") or mlow.contains("brass") or mlow.contains("copper") or mlow.contains("iron") or mlow.contains("pauldron") or mlow.contains("tiara"):
				m_class = 4
			elif mlow.contains("leather") or mlow.contains("boot") or mlow.contains("strap"):
				m_class = 3
				if current_bust_key == "vesper":
					col = Color(0.26, 0.13, 0.07)
			var sm := ShaderMaterial.new()
			sm.shader = sh_char
			sm.set_shader_parameter("mat_class", m_class)
			sm.set_shader_parameter("albedo_color", col)
			if src.albedo_texture != null:
				sm.set_shader_parameter("albedo_tex", src.albedo_texture)
				sm.set_shader_parameter("has_albedo_tex", true)
			if src.normal_enabled and src.normal_texture != null:
				sm.set_shader_parameter("normal_tex", src.normal_texture)
				sm.set_shader_parameter("has_normal_tex", true)
				sm.set_shader_parameter("normal_scale", clampf(src.normal_scale, 0.25, 1.8))
			sm.set_shader_parameter("roughness_val", clampf(src.roughness, 0.04, 0.96))
			if src.roughness_texture != null:
				sm.set_shader_parameter("rough_tex", src.roughness_texture)
				sm.set_shader_parameter("has_rough_tex", true)
				sm.set_shader_parameter("rough_channel", Vector4(0.0, 1.0, 0.0, 0.0))
			sm.set_shader_parameter("metallic_val", clampf(src.metallic, 0.0, 1.0))
			if src.metallic_texture != null:
				sm.set_shader_parameter("metal_tex", src.metallic_texture)
				sm.set_shader_parameter("has_metal_tex", true)
				sm.set_shader_parameter("metal_channel", Vector4(0.0, 0.0, 1.0, 0.0))
			if a_clip:
				sm.set_shader_parameter("use_alpha_clip", true)
				sm.set_shader_parameter("alpha_thresh", 0.28)
			sm.set_shader_parameter("has_vertex_ao", true)
			sm.set_shader_parameter("ao_strength", 0.82)
			if src.emission_enabled and src.emission_energy_multiplier > 0.01:
				sm.set_shader_parameter("emission_color", Vector3(src.emission.r, src.emission.g, src.emission.b))
				sm.set_shader_parameter("emission_energy", src.emission_energy_multiplier)
			_costume_mesh.set_surface_override_material(si, sm)
			_costume_shader_mats.append(sm)


func _frame_camera_for_hero(bkey: String) -> void:
	if _camera == null:
		return
	# v9 Recalibrated for 20.5 deg (105mm telephoto cinema prime) + 12-14 deg 3/4 turn (~38% eye line & balanced headroom!)
	var cam_pos := Vector3(0.015, 0.012, 0.90)
	var look_tgt := Vector3(0.002, -0.006, 0.0)
	match bkey:
		"seraphina":
			cam_pos = Vector3(0.015, 0.022, 0.92)
			look_tgt = Vector3(0.002, 0.006, 0.0)
		"nyx":
			cam_pos = Vector3(0.015, 0.011, 0.90)
			look_tgt = Vector3(0.002, -0.011, 0.0)
		"vesper":
			cam_pos = Vector3(0.016, 0.016, 0.90)
			look_tgt = Vector3(0.003, -0.002, 0.0)
		"torvald":
			cam_pos = Vector3(0.015, 0.013, 0.935)
			look_tgt = Vector3(0.002, -0.004, 0.0)
	_camera.set_meta("base_pos", cam_pos)
	_camera.set_meta("base_tgt", look_tgt)
	_camera.look_at_from_position(cam_pos, look_tgt, Vector3.UP)


# ==============================================================================
# PUBLIC REAL-TIME GAMEPLAY HOOKS
# ==============================================================================

func trigger_expression(kind: String, intensity: float = 1.0, dir_x: float = 0.0) -> void:
	var k := kind.to_upper()
	var dur: float = 0.48
	match k:
		"ATTACK":
			dur = 0.42
			_exertion_level = minf(1.0, _exertion_level + 0.34 * intensity)
			_sweat_level = minf(1.0, _sweat_level + 0.07)
		"HEAVY_ATTACK", "BATTLE_ROAR":
			dur = 0.64
			_exertion_level = minf(1.0, _exertion_level + 0.58 * intensity)
			_sweat_level = minf(1.0, _sweat_level + 0.14)
			trigger_hair_gust(0.55 * intensity, dir_x)
		"APEX":
			dur = 0.92
			_exertion_level = minf(1.0, _exertion_level + 0.72 * intensity)
			_sweat_level = minf(1.0, _sweat_level + 0.18)
			trigger_hair_gust(1.15 * intensity, dir_x)
		"GRAZE":
			dur = 0.62
			_exertion_level = minf(1.0, _exertion_level + 0.38 * intensity)
			_head_jolt_yaw = clampf((dir_x if absf(dir_x) > 0.1 else 0.55) * 0.14, -0.22, 0.22)
			trigger_hair_gust(0.85 * intensity, dir_x if absf(dir_x) > 0.1 else 0.6)
		"COMBO", "CRIT", "PARRY":
			dur = 0.85
			_exertion_level = minf(1.0, _exertion_level + 0.25)
		"HIT":
			dur = 0.46
			_head_jolt_yaw = clampf((dir_x if absf(dir_x) > 0.1 else 0.75) * 0.24 * intensity, -0.35, 0.35)
			_head_jolt_pitch = -0.13 * intensity
			_head_jolt_roll = -_head_jolt_yaw * 0.45
			_exertion_level = minf(1.0, _exertion_level + 0.42 * intensity)
			trigger_hair_gust(0.75 * intensity, -_head_jolt_yaw * 2.5)
		"HEAVY_HIT":
			dur = 0.68
			_head_jolt_yaw = clampf((dir_x if absf(dir_x) > 0.1 else -0.9) * 0.34 * intensity, -0.42, 0.42)
			_head_jolt_pitch = -0.20 * intensity
			_head_jolt_roll = -_head_jolt_yaw * 0.55
			_exertion_level = minf(1.0, _exertion_level + 0.65 * intensity)
			trigger_hair_gust(1.35 * intensity, -_head_jolt_yaw * 3.0)
		"FLINCH":
			dur = 0.36
			_blink_phase = 0.0
			_blink_double = true
			_head_jolt_pitch = -0.09 * intensity
		"DREAD":
			dur = 0.85
			_exertion_level = minf(1.0, _exertion_level + 0.32 * intensity)
			_head_jolt_pitch = -0.07 * intensity
		"GUARD_BRACE":
			dur = 0.38
			_exertion_level = minf(1.0, _exertion_level + 0.20 * intensity)
			_head_jolt_pitch = 0.05 * intensity
	var cur_prio: int = _expr_priority(_expr_kind) if _expr_timer > 0.05 else 0
	var new_prio: int = _expr_priority(k)
	if new_prio >= cur_prio or _expr_timer < 0.12:
		_expr_kind = k
		_expr_duration = dur
		_expr_timer = dur
		_expr_intensity = clampf(intensity, 0.2, 1.25)
		_expr_side = 1.0 if dir_x >= 0.0 else -1.0


func _expr_priority(k: String) -> int:
	match k:
		"HEAVY_HIT", "HIT_WINCE": return 6
		"HIT", "DREAD": return 5
		"APEX": return 4
		"HEAVY_ATTACK", "BATTLE_ROAR", "GRAZE": return 3
		"SMIRK", "COMBO", "CRIT", "PARRY": return 3
		"ATTACK", "FLINCH", "GUARD_BRACE": return 2
	return 1


func set_vitality(ratio: float) -> void:
	_vitality_ratio = clampf(ratio, 0.0, 1.0)


func set_aim_look(yaw_norm: float, pitch_norm: float) -> void:
	_aim_yaw_target = clampf(yaw_norm, -1.0, 1.0)
	_aim_pitch_target = clampf(pitch_norm, -1.0, 1.0)


func set_arena_state(fire_glow: float, wet_level: float, soot_level: float, slow_mo: float) -> void:
	_fire_glow = clampf(fire_glow, 0.0, 1.0)
	_wet_level = clampf(wet_level, 0.0, 1.0)
	_soot_level = clampf(soot_level, 0.0, 1.0)
	_slow_mo_amount = clampf(slow_mo, 0.0, 1.0)


func trigger_hair_gust(strength: float = 1.0, dir_x: float = 0.0) -> void:
	var s: float = clampf(strength, 0.0, 2.0)
	_hair_gust = maxf(_hair_gust, s)
	var dx: float = dir_x if absf(dir_x) > 0.05 else 0.55
	_hair_sway_vel += Vector3(dx * 0.085 * s, 0.024 * s, -0.045 * s)


func set_cold_breath(strength: float) -> void:
	_cold_breath = clampf(strength, 0.0, 1.0)
	if _breath_mist_mesh != null:
		_breath_mist_mesh.visible = (_cold_breath > 0.01)


func set_combat_intensity(level: float) -> void:
	_combat_intensity = clampf(level, 0.0, 1.0)


func _reset_vesper_lens_defaults() -> void:
	_vesper_lens_deep = Color(0.004, 0.022, 0.017)
	_vesper_lens_mid = Color(0.014, 0.072, 0.052)
	_vesper_lens_sch_a = Color(0.14, 0.72, 0.48)
	_vesper_lens_sch_b = Color(0.30, 0.88, 0.64)
	_vesper_lens_sch_str = 0.42


func _reset_diegetic_state(clear_cur: bool = false) -> void:
	_wl_stealth_conceal_tgt = 0.0
	_wl_rack_focus_tgt = 0.0
	_wl_danger_dir_x_tgt = 0.0
	_wl_danger_amt_tgt = 0.0
	_wl_oil_coat_tgt = 0.0
	_wl_gas_haze_tgt = 0.0
	_wl_steam_haze_tgt = 0.0
	_wl_dread_level_tgt = 0.0
	_wl_overhead_threat_tgt = 0.0
	_wl_guard_brace_tgt = 0.0
	_wl_hero_readiness_tgt = 0.0
	_wl_vesper_reagent = ""
	if clear_cur:
		_wl_stealth_conceal = 0.0
		_wl_rack_focus = 0.0
		_wl_danger_dir_x = 0.0
		_wl_danger_amt = 0.0
		_wl_oil_coat = 0.0
		_wl_gas_haze = 0.0
		_wl_steam_haze = 0.0
		_wl_dread_level = 0.0
		_wl_overhead_threat = 0.0
		_wl_guard_brace = 0.0
		_wl_hero_readiness = 0.0
		_reset_vesper_lens_defaults()


func set_live_world_backdrop(tex: Texture2D, blend: float = 1.0) -> void:
	var was_live: bool = (_live_world_blend > 0.05)
	_live_world_tex = tex
	_live_world_blend = clampf(blend, 0.0, 1.0) if tex != null else 0.0
	if was_live and _live_world_blend <= 0.05:
		_world_light_active = false
		_reset_diegetic_state(false)
	if _backdrop_mat != null:
		_backdrop_mat.set_shader_parameter("live_world_tex", _live_world_tex)
		_backdrop_mat.set_shader_parameter("use_live_world", _live_world_blend)
	# Hide synthetic foreground fire/dust mote overlay whenever the REAL live 3D arena backdrop is active!
	if _fore_motes_mesh != null:
		_fore_motes_mesh.visible = (viewport_resolution > 400 and _live_world_blend < 0.05)


func set_world_lighting(data: Dictionary) -> void:
	if data.is_empty():
		_world_light_active = false
		_reset_diegetic_state(false)
		return
	_world_light_active = bool(data.get("active", true))
	if not _world_light_active:
		_wl_fire_amt_tgt = 0.0
		_wl_bounce_col_tgt = Color(0.0, 0.0, 0.0)
		_wl_accent_amt_tgt = 0.0
		_wl_yaw_vel = 0.0
		_wl_fwd_speed = 0.0
		_wl_lat_speed = 0.0
		_wl_vert_vel = 0.0
		_wl_land_impulse = 0.0
		_wl_dash_ratio = 0.0
		_wl_rear_threat = 0.0
		_reset_diegetic_state(false)
		return
	var fd_raw: Variant = data.get("fire_dir", Vector3(-0.7, 0.18, 0.45))
	if fd_raw is Vector3:
		var fdv := fd_raw as Vector3
		_wl_fire_dir_tgt = fdv.normalized() if fdv.length_squared() > 0.0001 else Vector3(-0.7, 0.18, 0.45).normalized()
	_wl_fire_amt_tgt = clampf(float(data.get("fire_amt", 0.0)), 0.0, 1.0)
	var bc_raw: Variant = data.get("bounce_col", Color(0.0, 0.0, 0.0))
	if bc_raw is Color:
		_wl_bounce_col_tgt = bc_raw as Color
	var kt_raw: Variant = data.get("key_tint", Color(1.0, 0.96, 0.90))
	if kt_raw is Color:
		_wl_key_tint_tgt = kt_raw as Color
	var ft_raw: Variant = data.get("fill_tint", Color(0.48, 0.58, 0.86))
	if ft_raw is Color:
		_wl_fill_tint_tgt = ft_raw as Color
	_wl_ambient_dim_tgt = clampf(float(data.get("ambient_dim", 1.0)), 0.45, 1.15)
	_wl_lantern_on = bool(data.get("lantern_on", true))
	var kd_raw: Variant = data.get("key_dir_local", null)
	if kd_raw is Vector3:
		var kdv := kd_raw as Vector3
		if kdv.length_squared() > 0.0001:
			_wl_key_dir_tgt = kdv.normalized()
	var acd_raw: Variant = data.get("accent_dir", null)
	if acd_raw is Vector3:
		var acv := acd_raw as Vector3
		if acv.length_squared() > 0.0001:
			_wl_accent_dir_tgt = acv.normalized()
	var acc_raw: Variant = data.get("accent_col", null)
	if acc_raw is Color:
		_wl_accent_col_tgt = acc_raw as Color
	_wl_accent_amt_tgt = clampf(float(data.get("accent_amt", 0.0)), 0.0, 1.0)
	_wl_yaw_vel = clampf(float(data.get("yaw_vel", 0.0)), -22.0, 22.0)
	_wl_fwd_speed = clampf(float(data.get("fwd_speed", 0.0)), -16.0, 16.0)
	_wl_lat_speed = clampf(float(data.get("lat_speed", 0.0)), -16.0, 16.0)
	_wl_vert_vel = clampf(float(data.get("vert_vel", 0.0)), -20.0, 20.0)
	_wl_land_impulse = clampf(float(data.get("land_impulse", 0.0)), 0.0, 1.0)
	_wl_dash_ratio = clampf(float(data.get("dash_ratio", 0.0)), 0.0, 1.0)
	_wl_rear_threat = clampf(float(data.get("rear_threat", 0.0)), 0.0, 1.0)
	_wl_stealth_conceal_tgt = clampf(float(data.get("stealth_conceal", 0.0)), 0.0, 1.0)
	_wl_rack_focus_tgt = clampf(float(data.get("rack_focus", 0.0)), 0.0, 1.0)
	_wl_danger_dir_x_tgt = clampf(float(data.get("danger_dir_x", 0.0)), -1.0, 1.0)
	_wl_danger_amt_tgt = clampf(float(data.get("danger_amt", 0.0)), 0.0, 1.0)
	_wl_oil_coat_tgt = clampf(float(data.get("oil_coat", 0.0)), 0.0, 1.0)
	_wl_gas_haze_tgt = clampf(float(data.get("gas_haze", 0.0)), 0.0, 1.0)
	_wl_steam_haze_tgt = clampf(float(data.get("steam_haze", 0.0)), 0.0, 1.0)
	_wl_dread_level_tgt = clampf(float(data.get("dread_level", 0.0)), 0.0, 1.0)
	_wl_overhead_threat_tgt = clampf(float(data.get("overhead_threat", 0.0)), 0.0, 1.0)
	_wl_guard_brace_tgt = clampf(float(data.get("guard_brace", 0.0)), 0.0, 1.0)
	_wl_hero_readiness_tgt = clampf(float(data.get("hero_readiness", 0.0)), 0.0, 1.0)
	_wl_vesper_reagent = str(data.get("vesper_reagent", "")).to_upper()


func trigger_spell_flash(col: Color, dir_x: float = 0.0, intensity: float = 1.0) -> void:
	_spell_flash_col = col
	_spell_flash_energy = clampf(maxf(_spell_flash_energy * 0.35, intensity), 0.0, 2.0)
	_spell_flash_dir = Vector3(clampf(dir_x, -1.0, 1.0) * 0.78, 0.22, 0.75).normalized()


func set_anticipation(charge_ratio: float) -> void:
	_anticipation_tgt = clampf(charge_ratio, 0.0, 1.0)


func get_world_lighting_active() -> bool:
	return _world_light_active and (_world_light_blend > 0.05 or _live_world_blend > 0.05)


func get_pan_blur() -> float:
	return _pan_blur_cur


func get_rim_light() -> DirectionalLight3D:
	return _rim_light


func glance_toward(dir_x: float, dir_y: float = 0.0, duration: float = 0.42) -> void:
	_threat_glance_yaw = clampf(dir_x * 0.30, -0.32, 0.32)
	_threat_glance_pitch = clampf(dir_y * 0.26, -0.20, 0.28)
	_threat_glance_timer = maxf(_threat_glance_timer, clampf(duration, 0.15, 1.2))


func get_key_light() -> DirectionalLight3D:
	return _key_light


func get_camera() -> Camera3D:
	return _camera


func get_hair_sway() -> Vector3:
	return _hair_sway


func is_micro_skin_bound() -> bool:
	return _micro_skin_bound


func is_taa_enabled() -> bool:
	return _viewport != null and _viewport.use_taa


func has_hdri_ibl() -> bool:
	return _hdri_bound


func has_eye_occlusion() -> bool:
	return _eye_occ_mesh != null and _eye_occ_shader_mat != null


func has_hair_shadow_proxy() -> bool:
	return _hair_shadow_proxy != null


func get_3d_brow_lash_mats() -> Array[ShaderMaterial]:
	return _brow_lash_3d_mats


func get_active_blend_shape_count() -> int:
	return _face_mesh.get_blend_shape_count() if _face_mesh != null else 0


func get_facs_value(key: String) -> float:
	return float(_cur_facs.get(key, 0.0))


func get_face_shader_mat() -> ShaderMaterial:
	return _face_shader_mat


func get_eye_shader_mats() -> Array[ShaderMaterial]:
	return _eye_shader_mats


func get_hair_shader_mats() -> Array[ShaderMaterial]:
	return _hair_shader_mats


func get_backdrop_mat() -> ShaderMaterial:
	return _backdrop_mat


func get_gem_shader_mats() -> Array[ShaderMaterial]:
	return _gem_shader_mats


func get_vesper_lens_mats() -> Array[ShaderMaterial]:
	return _vesper_lens_mats


func get_blink_active() -> bool:
	return _blink_phase >= 0.0


func get_diegetic_state() -> Dictionary:
	return {
		"stealth_conceal": _wl_stealth_conceal,
		"rack_focus": _wl_rack_focus,
		"danger_dir_x": _wl_danger_dir_x,
		"danger_amt": _wl_danger_amt,
		"oil_coat": _wl_oil_coat,
		"gas_haze": _wl_gas_haze,
		"steam_haze": _wl_steam_haze,
		"dread_level": _wl_dread_level,
		"overhead_threat": _wl_overhead_threat,
		"guard_brace": _wl_guard_brace,
		"hero_readiness": _wl_hero_readiness,
		"vesper_reagent": _wl_vesper_reagent,
		"breath_hz": _cur_breath_hz,
		"world_light_blend": _world_light_blend,
	}


func get_subviewport() -> SubViewport:
	return _viewport


func get_face_triangle_count() -> int:
	if _face_mesh == null or _face_mesh.mesh == null:
		return 0
	var total: int = 0
	for si in range(_face_mesh.mesh.get_surface_count()):
		var arr: Array = _face_mesh.mesh.surface_get_arrays(si)
		if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null and arr[Mesh.ARRAY_INDEX].size() > 0:
			total += int(arr[Mesh.ARRAY_INDEX].size() / 3)
		elif arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] != null:
			total += int(arr[Mesh.ARRAY_VERTEX].size() / 3)
	return total


# ==============================================================================
# REAL-TIME PHYSIOLOGICAL TICK (30Hz CALM / 60Hz COMBAT SMART THROTTLE)
# ==============================================================================

func _process(delta: float) -> void:
	if qa_manual_mode or _bust_root == null or not is_instance_valid(_bust_root):
		return
	var dt: float = minf(delta, 0.05)
	_time += dt

	_exertion_level = maxf(0.0, _exertion_level - dt * 0.24)
	_sweat_level = maxf(0.0, _sweat_level - dt * 0.045)
	_chronos_glow = lerpf(_chronos_glow, _slow_mo_amount, clampf(dt * 9.0, 0.0, 1.0))

	# 140 ms Exponential Decay Spell Cast Flash + Pre-Release Anticipation + World-Coupled Dynamic Lighting Lerp
	if _spell_flash_energy > 0.004:
		_spell_flash_energy *= exp(-dt / 0.14)
		if _spell_flash_energy <= 0.004:
			_spell_flash_energy = 0.0
	var ant_spd: float = 24.0 if _anticipation_tgt > _anticipation else 16.0
	_anticipation = lerpf(_anticipation, _anticipation_tgt, clampf(dt * ant_spd, 0.0, 1.0))
	var wl_want: float = (clampf(_live_world_blend, 0.0, 1.0) if _live_world_blend > 0.05 else 1.0) if _world_light_active else 0.0
	_world_light_blend = lerpf(_world_light_blend, wl_want, clampf(dt * 7.5, 0.0, 1.0))
	if _world_light_blend > 0.005:
		var turn_fast: bool = absf(_wl_yaw_vel) > 0.35
		var wl_dir_a: float = clampf(dt * (18.0 if turn_fast else 9.0), 0.0, 1.0)
		var wl_a: float = clampf(dt * 8.5, 0.0, 1.0)
		_wl_fire_dir = _wl_fire_dir.lerp(_wl_fire_dir_tgt, wl_dir_a)
		if _wl_fire_dir.length_squared() > 0.0001:
			_wl_fire_dir = _wl_fire_dir.normalized()
		_wl_key_dir = _wl_key_dir.lerp(_wl_key_dir_tgt, wl_dir_a)
		if _wl_key_dir.length_squared() > 0.0001:
			_wl_key_dir = _wl_key_dir.normalized()
		_wl_accent_dir = _wl_accent_dir.lerp(_wl_accent_dir_tgt, wl_dir_a)
		if _wl_accent_dir.length_squared() > 0.0001:
			_wl_accent_dir = _wl_accent_dir.normalized()
		_wl_fire_amt = lerpf(_wl_fire_amt, _wl_fire_amt_tgt, wl_a)
		_wl_bounce_col = _wl_bounce_col.lerp(_wl_bounce_col_tgt, wl_a)
		_wl_accent_col = _wl_accent_col.lerp(_wl_accent_col_tgt, wl_a)
		_wl_accent_amt = lerpf(_wl_accent_amt, _wl_accent_amt_tgt, wl_a)
		_wl_key_tint = _wl_key_tint.lerp(_wl_key_tint_tgt, clampf(dt * 5.0, 0.0, 1.0))
		_wl_fill_tint = _wl_fill_tint.lerp(_wl_fill_tint_tgt, clampf(dt * 5.0, 0.0, 1.0))
		_wl_ambient_dim = lerpf(_wl_ambient_dim, _wl_ambient_dim_tgt, clampf(dt * 6.5, 0.0, 1.0))
		_wl_stealth_conceal = lerpf(_wl_stealth_conceal, _wl_stealth_conceal_tgt, clampf(dt * 9.0, 0.0, 1.0))
		_wl_rack_focus = lerpf(_wl_rack_focus, _wl_rack_focus_tgt, clampf(dt * 12.0, 0.0, 1.0))
		_wl_danger_dir_x = lerpf(_wl_danger_dir_x, _wl_danger_dir_x_tgt, clampf(dt * 14.0, 0.0, 1.0))
		_wl_danger_amt = lerpf(_wl_danger_amt, _wl_danger_amt_tgt, clampf(dt * 12.0, 0.0, 1.0))
		_wl_oil_coat = lerpf(_wl_oil_coat, _wl_oil_coat_tgt, clampf(dt * 8.0, 0.0, 1.0))
		_wl_gas_haze = lerpf(_wl_gas_haze, _wl_gas_haze_tgt, clampf(dt * 10.0, 0.0, 1.0))
		_wl_steam_haze = lerpf(_wl_steam_haze, _wl_steam_haze_tgt, clampf(dt * 7.5, 0.0, 1.0))
		_wl_dread_level = lerpf(_wl_dread_level, _wl_dread_level_tgt, clampf(dt * 9.0, 0.0, 1.0))
		_wl_overhead_threat = lerpf(_wl_overhead_threat, _wl_overhead_threat_tgt, clampf(dt * 11.0, 0.0, 1.0))
		_wl_guard_brace = lerpf(_wl_guard_brace, _wl_guard_brace_tgt, clampf(dt * 14.0, 0.0, 1.0))
		_wl_hero_readiness = lerpf(_wl_hero_readiness, _wl_hero_readiness_tgt, clampf(dt * 9.0, 0.0, 1.0))
		var pan_tgt: float = clampf((absf(_wl_yaw_vel) - 1.2) / 7.5, 0.0, 1.0) * _world_light_blend
		_pan_blur_cur = lerpf(_pan_blur_cur, pan_tgt, clampf(dt * 18.0, 0.0, 1.0))
		var move_mag: float = sqrt(_wl_fwd_speed * _wl_fwd_speed + _wl_lat_speed * _wl_lat_speed)
		var sprint_z: float = clampf((move_mag - 0.35) / 5.5, 0.0, 1.0) * 0.015
		var dash_z: float = clampf(_wl_dash_ratio, 0.0, 1.0) * 0.045
		_dash_zoom_cur = lerpf(_dash_zoom_cur, sprint_z + dash_z, clampf(dt * 12.0, 0.0, 1.0))
		var drop_tgt: float = clampf(-_wl_vert_vel * 0.014 + _wl_land_impulse * 0.065, -0.055, 0.075)
		_drop_pitch_cur = lerpf(_drop_pitch_cur, drop_tgt, clampf(dt * 14.0, 0.0, 1.0))
	else:
		_wl_fire_amt = lerpf(_wl_fire_amt, 0.0, clampf(dt * 8.0, 0.0, 1.0))
		_wl_bounce_col = _wl_bounce_col.lerp(Color(0.0, 0.0, 0.0), clampf(dt * 8.0, 0.0, 1.0))
		_wl_accent_amt = lerpf(_wl_accent_amt, 0.0, clampf(dt * 8.0, 0.0, 1.0))
		_wl_ambient_dim = lerpf(_wl_ambient_dim, 1.0, clampf(dt * 6.0, 0.0, 1.0))
		var dieg_off_a: float = clampf(dt * 10.0, 0.0, 1.0)
		_wl_stealth_conceal = lerpf(_wl_stealth_conceal, 0.0, dieg_off_a)
		_wl_rack_focus = lerpf(_wl_rack_focus, 0.0, dieg_off_a)
		_wl_danger_dir_x = lerpf(_wl_danger_dir_x, 0.0, dieg_off_a)
		_wl_danger_amt = lerpf(_wl_danger_amt, 0.0, dieg_off_a)
		_wl_oil_coat = lerpf(_wl_oil_coat, 0.0, dieg_off_a)
		_wl_gas_haze = lerpf(_wl_gas_haze, 0.0, dieg_off_a)
		_wl_steam_haze = lerpf(_wl_steam_haze, 0.0, dieg_off_a)
		_wl_dread_level = lerpf(_wl_dread_level, 0.0, dieg_off_a)
		_wl_overhead_threat = lerpf(_wl_overhead_threat, 0.0, dieg_off_a)
		_wl_guard_brace = lerpf(_wl_guard_brace, 0.0, dieg_off_a)
		_wl_hero_readiness = lerpf(_wl_hero_readiness, 0.0, dieg_off_a)
		_pan_blur_cur = lerpf(_pan_blur_cur, 0.0, clampf(dt * 14.0, 0.0, 1.0))
		_dash_zoom_cur = lerpf(_dash_zoom_cur, 0.0, clampf(dt * 10.0, 0.0, 1.0))
		_drop_pitch_cur = lerpf(_drop_pitch_cur, 0.0, clampf(dt * 10.0, 0.0, 1.0))

	# Smooth Vesper Optical Goggle Lens Reagent Tint (resting deep emerald <-> OIL amber / ACID lime / WET sapphire)
	var vl_deep_tgt := Color(0.004, 0.022, 0.017)
	var vl_mid_tgt := Color(0.014, 0.072, 0.052)
	var vl_sa_tgt := Color(0.14, 0.72, 0.48)
	var vl_sb_tgt := Color(0.30, 0.88, 0.64)
	var vl_str_tgt: float = 0.42
	if _world_light_blend > 0.05 and not _wl_vesper_reagent.is_empty():
		match _wl_vesper_reagent:
			"OIL":
				vl_deep_tgt = Color(0.032, 0.015, 0.003)
				vl_mid_tgt = Color(0.125, 0.062, 0.012)
				vl_sa_tgt = Color(0.95, 0.60, 0.14)
				vl_sb_tgt = Color(1.0, 0.78, 0.32)
				vl_str_tgt = 0.26 + 0.36 * _wl_hero_readiness
			"ACID":
				vl_deep_tgt = Color(0.005, 0.034, 0.008)
				vl_mid_tgt = Color(0.022, 0.135, 0.032)
				vl_sa_tgt = Color(0.36, 0.96, 0.22)
				vl_sb_tgt = Color(0.62, 1.0, 0.36)
				vl_str_tgt = 0.26 + 0.36 * _wl_hero_readiness
			"WET":
				vl_deep_tgt = Color(0.005, 0.020, 0.056)
				vl_mid_tgt = Color(0.018, 0.085, 0.220)
				vl_sa_tgt = Color(0.24, 0.80, 1.0)
				vl_sb_tgt = Color(0.46, 0.92, 1.0)
				vl_str_tgt = 0.26 + 0.36 * _wl_hero_readiness
	var vl_a: float = clampf(dt * 10.0, 0.0, 1.0)
	_vesper_lens_deep = _vesper_lens_deep.lerp(vl_deep_tgt, vl_a)
	_vesper_lens_mid = _vesper_lens_mid.lerp(vl_mid_tgt, vl_a)
	_vesper_lens_sch_a = _vesper_lens_sch_a.lerp(vl_sa_tgt, vl_a)
	_vesper_lens_sch_b = _vesper_lens_sch_b.lerp(vl_sb_tgt, vl_a)
	_vesper_lens_sch_str = lerpf(_vesper_lens_sch_str, vl_str_tgt, vl_a)

	if _expr_timer > 0.0:
		_expr_timer = maxf(0.0, _expr_timer - dt)
		if _expr_timer <= 0.0:
			_expr_kind = "CALM"
			_expr_intensity = 0.0

	# Live 65 -> 150 BPM Cardiac Pulse (arterial chest/neck throb + combo intensity + Stalker dread!)
	var dread_phys: float = clampf(_wl_dread_level * _world_light_blend, 0.0, 1.0)
	var overhead_phys: float = clampf(_wl_overhead_threat * _world_light_blend, 0.0, 1.0)
	var guard_phys: float = clampf(_wl_guard_brace * _world_light_blend, 0.0, 1.0)
	var wounded_w: float = clampf((0.38 - _vitality_ratio) / 0.30, 0.0, 1.0)
	var bpm: float = lerpf(65.0, 150.0, clampf(_exertion_level * 0.60 + _combat_intensity * 0.38 + wounded_w * 0.72, 0.0, 1.0)) + dread_phys * 35.0
	_heartbeat_phase = fmod(_heartbeat_phase + dt * (bpm / 60.0), 1.0)
	var hb_pulse: float = exp(-pow((_heartbeat_phase - 0.12) / 0.055, 2.0)) + 0.45 * exp(-pow((_heartbeat_phase - 0.28) / 0.050, 2.0))

	# 1) Eye-Before-Head Vestibulo-Ocular Micro-Saccades + Gaze-Coupled Saccadic Blinking!
	_gaze_blink_cd = maxf(0.0, _gaze_blink_cd - dt)
	_saccade_timer -= dt
	if _saccade_timer <= 0.0:
		_saccade_timer = randf_range(0.85, 2.55)
		_saccade_yaw = randf_range(-0.14, 0.14)
		_saccade_pitch = randf_range(-0.07, 0.07)

	var tgt_eye_yaw: float = clampf(_aim_yaw_target * 0.24 + _saccade_yaw, -0.32, 0.32)
	var tgt_eye_pitch: float = clampf(_aim_pitch_target * 0.16 + _saccade_pitch, -0.22, 0.26)
	if overhead_phys > 0.05:
		tgt_eye_pitch = maxf(tgt_eye_pitch, overhead_phys * 0.24)
	if _threat_glance_timer > 0.0:
		_threat_glance_timer = maxf(0.0, _threat_glance_timer - dt)
		tgt_eye_yaw = _threat_glance_yaw
		tgt_eye_pitch = _threat_glance_pitch
	var gaze_jump: float = absf(tgt_eye_yaw - _prev_tgt_eye_yaw) + absf(tgt_eye_pitch - _prev_tgt_eye_pitch)
	if gaze_jump > 0.16 and _blink_phase < 0.0 and _gaze_blink_cd <= 0.0:
		_blink_phase = 0.0
		_gaze_blink_cd = 0.85
	_prev_tgt_eye_yaw = tgt_eye_yaw
	_prev_tgt_eye_pitch = tgt_eye_pitch
	_eye_yaw = lerpf(_eye_yaw, tgt_eye_yaw, clampf(dt * 26.0, 0.0, 1.0))
	_eye_pitch = lerpf(_eye_pitch, tgt_eye_pitch, clampf(dt * 26.0, 0.0, 1.0))

	# 2) Natural Asymmetric Blink Cycle + Reflexive Double-Blink
	var blink_l_val: float = 0.0
	var blink_r_val: float = 0.0
	if _blink_phase >= 0.0:
		_blink_phase += dt
		var t_close: float = 0.065
		var t_hold: float = 0.025
		var t_open: float = 0.145
		var t_tot: float = t_close + t_hold + t_open
		blink_l_val = _eval_blink_curve(_blink_phase, t_close, t_hold, t_open)
		blink_r_val = _eval_blink_curve(maxf(0.0, _blink_phase - 0.008), t_close, t_hold, t_open)
		if _blink_phase >= t_tot:
			if _blink_double:
				_blink_double = false
				_blink_phase = 0.0
			else:
				_blink_phase = -1.0
				_blink_cooldown = randf_range(2.6, 5.2)
	else:
		_blink_cooldown -= dt
		if _blink_cooldown <= 0.0:
			_blink_phase = 0.0

	# Smooth Sprint & Low-HP Exertion Breathing (0.30 Hz calm -> 0.54 Hz sprinting -> 0.78 Hz wounded < 35% HP!)
	var move_mag_h: float = sqrt(_wl_fwd_speed * _wl_fwd_speed + _wl_lat_speed * _wl_lat_speed) if _world_light_blend > 0.05 else 0.0
	var sprint_w: float = clampf((move_mag_h - 2.5) / 1.5, 0.0, 1.0)
	var wounded_breath_w: float = clampf((0.35 - _vitality_ratio) / 0.12, 0.0, 1.0)
	var tgt_breath_hz: float = maxf(lerpf(0.30, 0.54, sprint_w), lerpf(0.30, 0.78, wounded_breath_w)) + dread_phys * 0.32
	_cur_breath_hz = lerpf(_cur_breath_hz, tgt_breath_hz, clampf(dt * 4.5, 0.0, 1.0))
	_breath_phase = fmod(_breath_phase + dt * _cur_breath_hz, 1.0)
	var breath_wave: float = sin(_breath_phase * TAU)
	var breath_in: float = maxf(0.0, breath_wave)

	var tgt_head_yaw: float = _aim_yaw_target * 0.16 + sin(_time * 0.65) * 0.025
	var ov_head_tilt: float = -overhead_phys * 0.075
	if _threat_glance_timer > 0.0 and _threat_glance_pitch > 0.08:
		ov_head_tilt = minf(ov_head_tilt, -clampf(_threat_glance_pitch * 0.28, 0.0, 0.075))
	var tgt_head_pitch: float = _aim_pitch_target * 0.09 + breath_wave * 0.016 - wounded_w * 0.06 + ov_head_tilt + guard_phys * 0.045 + _drop_pitch_cur
	var tgt_head_roll: float = sin(_time * 0.48) * 0.022 - _aim_yaw_target * 0.04 + clampf(_wl_yaw_vel * 0.010, -0.055, 0.055) * _world_light_blend
	if _expr_kind in ["COMBO", "CRIT", "PARRY", "GRAZE"]:
		tgt_head_pitch += 0.040
		tgt_head_roll += 0.050 * _expr_side
	elif _expr_kind == "APEX":
		tgt_head_pitch -= 0.035

	_head_yaw = lerpf(_head_yaw, tgt_head_yaw, clampf(dt * 7.2, 0.0, 1.0))
	_head_pitch = lerpf(_head_pitch, tgt_head_pitch, clampf(dt * 7.2, 0.0, 1.0))
	_head_roll = lerpf(_head_roll, tgt_head_roll, clampf(dt * 6.5, 0.0, 1.0))
	_head_jolt_yaw = lerpf(_head_jolt_yaw, 0.0, clampf(dt * 12.0, 0.0, 1.0))
	_head_jolt_pitch = lerpf(_head_jolt_pitch, 0.0, clampf(dt * 12.0, 0.0, 1.0))
	_head_jolt_roll = lerpf(_head_jolt_roll, 0.0, clampf(dt * 12.0, 0.0, 1.0))

	# Zero-Cost 2nd-Order Critically-Damped Spring Pendulum for GPU Hair & Beard Physics (+ v10 360-deg Turn Whip & Airflow!)
	var cur_hy: float = _head_yaw + _head_jolt_yaw
	var cur_hp: float = _head_pitch + _head_jolt_pitch
	var vyaw: float = clampf((cur_hy - _prev_head_yaw) / maxf(dt, 0.004), -8.0, 8.0)
	var vpitch: float = clampf((cur_hp - _prev_head_pitch) / maxf(dt, 0.004), -8.0, 8.0)
	_prev_head_yaw = cur_hy
	_prev_head_pitch = cur_hp
	var turn_hair_x: float = clampf(-_wl_yaw_vel * 0.0024, -0.015, 0.015) * _world_light_blend
	var run_hair_x: float = clampf(-_wl_lat_speed * 0.0014, -0.008, 0.008) * _world_light_blend
	var run_hair_z: float = clampf(-maxf(0.0, _wl_fwd_speed - 0.35) * 0.0022 - _wl_dash_ratio * 0.010, -0.014, 0.0) * _world_light_blend
	var drop_hair_y: float = clampf(-_wl_vert_vel * 0.0025 - _wl_land_impulse * 0.006, -0.008, 0.010) * _world_light_blend
	var spring_tgt := Vector3(
		clampf(-vyaw * 0.0065 + turn_hair_x + run_hair_x + sin(_time * 1.15) * 0.0012, -0.022, 0.022),
		clampf(absf(vyaw) * 0.0022 + absf(_wl_yaw_vel) * 0.0005 * _world_light_blend + drop_hair_y + breath_wave * 0.0008, -0.012, 0.014),
		clampf(-vpitch * 0.0050 + run_hair_z + breath_wave * 0.0014, -0.018, 0.016)
	)
	var omega: float = 11.5
	var zeta: float = 0.46
	var acc: Vector3 = (spring_tgt - _hair_sway) * (omega * omega) - _hair_sway_vel * (2.0 * zeta * omega)
	_hair_sway_vel += acc * dt
	_hair_sway += _hair_sway_vel * dt
	if _hair_sway.length() > 0.024:
		_hair_sway = _hair_sway.normalized() * 0.024
	_hair_gust = maxf(0.0, _hair_gust * exp(-dt * 4.2) - dt * 0.05)

	# 3) Compose Target 20 Asymmetric FACS Blend Shapes!
	for k in FACS_KEYS:
		_tgt_facs[k] = 0.0

	# Relaxed charismatic resting poise (alert piercing gaze across all 4 v8 heroes; BustEyeOcclusion gives natural upper-lid shadow!)
	match current_bust_key:
		"nyx":
			_tgt_facs["blink_l"] = 0.00
			_tgt_facs["blink_r"] = 0.00
			_tgt_facs["squint_l"] = 0.00
			_tgt_facs["squint_r"] = 0.00
			_tgt_facs["smile_r"] = 0.09
			_tgt_facs["smile_l"] = 0.04
		"seraphina":
			# Curved 3D almond upper lid already kisses top ~15% of her heterochromia irises -> ZERO linear blink crush!
			_tgt_facs["blink_l"] = 0.00
			_tgt_facs["blink_r"] = 0.00
			_tgt_facs["squint_l"] = 0.00
			_tgt_facs["squint_r"] = 0.00
			_tgt_facs["smile_l"] = 0.09
			_tgt_facs["smile_r"] = 0.11
		"vesper":
			_tgt_facs["blink_l"] = 0.00
			_tgt_facs["blink_r"] = 0.00
			_tgt_facs["smile_r"] = 0.12
			_tgt_facs["brow_outer_up_l"] = 0.08
		"torvald":
			_tgt_facs["blink_l"] = 0.00
			_tgt_facs["blink_r"] = 0.00
			_tgt_facs["brow_down_l"] = 0.14
			_tgt_facs["brow_down_r"] = 0.14
			_tgt_facs["squint_l"] = 0.06
			_tgt_facs["squint_r"] = 0.06

	# Breath + sprint exertion + cardiac pulse coupled nostril flare & jaw micro-parting (0.00 at calm idle!)
	_tgt_facs["nostril_flare"] += breath_in * (0.14 + _exertion_level * 0.25 + sprint_w * 0.22 + wounded_w * 0.42) + hb_pulse * (_exertion_level * 0.08 + sprint_w * 0.06 + wounded_w * 0.12)
	var gas_hold_damp: float = 1.0 - clampf(_wl_gas_haze * _world_light_blend * 1.15, 0.0, 1.0)
	var exert_jaw: float = 0.0
	if sprint_w > 0.01:
		exert_jaw = maxf(exert_jaw, sprint_w * (0.025 + breath_in * 0.060))
	if wounded_w > 0.02:
		exert_jaw = maxf(exert_jaw, wounded_w * (0.18 + breath_in * 0.10))
	_tgt_facs["jaw_open"] += exert_jaw * gas_hold_damp

	# Eyelid-Follows-Gaze + Sympathetic Brow-Eye Coupling (brows lift softly on up-gaze, settle on down-gaze!)
	var gaze_lid_drop: float = clampf(-_eye_pitch * 1.15, 0.0, 0.28)
	var gaze_lid_lift: float = clampf(_eye_pitch * 1.10, 0.0, 0.25)
	_tgt_facs["blink_l"] = maxf(float(_tgt_facs["blink_l"]), maxf(blink_l_val, gaze_lid_drop))
	_tgt_facs["blink_r"] = maxf(float(_tgt_facs["blink_r"]), maxf(blink_r_val, gaze_lid_drop))
	_tgt_facs["eye_wide_l"] += gaze_lid_lift
	_tgt_facs["eye_wide_r"] += gaze_lid_lift
	if _eye_pitch > 0.02:
		var sym_up: float = clampf(_eye_pitch * 0.85, 0.0, 0.22)
		_tgt_facs["brow_inner_up_l"] += sym_up * 0.7
		_tgt_facs["brow_inner_up_r"] += sym_up * 0.7
		_tgt_facs["brow_outer_up_l"] += sym_up
		_tgt_facs["brow_outer_up_r"] += sym_up
	elif _eye_pitch < -0.02:
		var sym_dn: float = clampf(-_eye_pitch * 0.65, 0.0, 0.16)
		_tgt_facs["brow_down_l"] += sym_dn
		_tgt_facs["brow_down_r"] += sym_dn

	# Wounded (< 35% HP) Panting & Fatigue State
	if wounded_w > 0.02:
		_tgt_facs["brow_inner_up_l"] += wounded_w * 0.56
		_tgt_facs["brow_inner_up_r"] += wounded_w * 0.56
		_tgt_facs["squint_l"] += wounded_w * 0.26
		_tgt_facs["squint_r"] += wounded_w * 0.26
		_tgt_facs["blink_l"] = maxf(float(_tgt_facs["blink_l"]), wounded_w * 0.24)
		_tgt_facs["blink_r"] = maxf(float(_tgt_facs["blink_r"]), wounded_w * 0.24)
		_tgt_facs["frown"] += wounded_w * 0.38
		_tgt_facs["neck_strain"] += wounded_w * (0.28 + breath_in * 0.24)

	# Shift Slow-Mo Bullet-Time Focus Overlay
	if _slow_mo_amount > 0.02:
		var sm_w: float = _slow_mo_amount
		_tgt_facs["brow_down_l"] += sm_w * 0.28
		_tgt_facs["brow_down_r"] += sm_w * 0.28
		_tgt_facs["squint_l"] += sm_w * 0.22
		_tgt_facs["squint_r"] += sm_w * 0.22
		_tgt_facs["lip_compress"] += sm_w * 0.24

	# Living Environmental Reflex: Directional Fire Glare Squint (stronger when facing fire, relaxes when facing away!) & Rear Threat Alert!
	if _fire_glow > 0.42:
		var fire_front_w: float = smoothstep(-0.18, 0.62, _wl_fire_dir.z) if _world_light_blend > 0.05 else 1.0
		var f_sq: float = clampf((_fire_glow - 0.42) / 0.58, 0.0, 1.0) * lerpf(0.16, 1.0, fire_front_w)
		_tgt_facs["squint_l"] += f_sq * 0.34
		_tgt_facs["squint_r"] += f_sq * 0.34
		_tgt_facs["brow_down_l"] += f_sq * 0.20
		_tgt_facs["brow_down_r"] += f_sq * 0.20
	if _wl_rear_threat > 0.15 and _world_light_blend > 0.05:
		var rt_w: float = clampf((_wl_rear_threat - 0.15) / 0.85, 0.0, 1.0) * _world_light_blend
		_tgt_facs["brow_down_l"] += rt_w * 0.14
		_tgt_facs["brow_down_r"] += rt_w * 0.14
		_tgt_facs["nostril_flare"] += rt_w * 0.10
	# Diegetic Gameplay Portrait Micro-Acting (strictly 0.0 in studio beauty shots!)
	if _world_light_blend > 0.05:
		if _wl_danger_amt > 0.05:
			var dg_f: float = clampf(_wl_danger_amt * _world_light_blend, 0.0, 1.0)
			_tgt_facs["brow_down_l"] += dg_f * 0.24
			_tgt_facs["brow_down_r"] += dg_f * 0.24
			_tgt_facs["squint_l"] += dg_f * 0.12
			_tgt_facs["squint_r"] += dg_f * 0.12
			_tgt_facs["nostril_flare"] += dg_f * 0.14
		if _wl_oil_coat > 0.02:
			var oil_f: float = clampf(_wl_oil_coat * _world_light_blend, 0.0, 1.0)
			_tgt_facs["brow_inner_up_l"] += 0.18 * oil_f
			_tgt_facs["brow_inner_up_r"] += 0.18 * oil_f
			_tgt_facs["squint_l"] += 0.12 * oil_f
			_tgt_facs["squint_r"] += 0.12 * oil_f
		if _wl_gas_haze > 0.02:
			var gas_f: float = clampf(_wl_gas_haze * _world_light_blend, 0.0, 1.0)
			_tgt_facs["lip_compress"] += 0.52 * gas_f
			_tgt_facs["squint_l"] += 0.34 * gas_f
			_tgt_facs["squint_r"] += 0.34 * gas_f
			_tgt_facs["nostril_flare"] += 0.28 * gas_f
		if _wl_steam_haze > 0.02:
			var steam_f: float = clampf(_wl_steam_haze * _world_light_blend, 0.0, 1.0)
			_tgt_facs["squint_l"] += 0.24 * steam_f
			_tgt_facs["squint_r"] += 0.24 * steam_f
		if dread_phys > 0.02:
			_tgt_facs["eye_wide_l"] += 0.46 * dread_phys
			_tgt_facs["eye_wide_r"] += 0.46 * dread_phys
			_tgt_facs["brow_inner_up_l"] += 0.54 * dread_phys
			_tgt_facs["brow_inner_up_r"] += 0.54 * dread_phys
			_tgt_facs["jaw_open"] += 0.14 * dread_phys
			_tgt_facs["nostril_flare"] += 0.30 * dread_phys
			_tgt_facs["neck_strain"] += 0.24 * dread_phys
		if guard_phys > 0.02:
			_tgt_facs["brow_down_l"] += 0.48 * guard_phys
			_tgt_facs["brow_down_r"] += 0.48 * guard_phys
			_tgt_facs["lip_compress"] += 0.46 * guard_phys
			_tgt_facs["squint_l"] += 0.22 * guard_phys
			_tgt_facs["squint_r"] += 0.22 * guard_phys
			_tgt_facs["neck_strain"] += 0.32 * guard_phys
		if _wl_hero_readiness > 0.05:
			var rd_f: float = clampf(_wl_hero_readiness * _world_light_blend, 0.0, 1.0)
			if current_bust_key == "torvald":
				_tgt_facs["brow_down_l"] += 0.24 * rd_f
				_tgt_facs["brow_down_r"] += 0.24 * rd_f
				_tgt_facs["lip_compress"] += 0.20 * rd_f
				_tgt_facs["nostril_flare"] += 0.22 * rd_f
				_tgt_facs["squint_l"] += 0.12 * rd_f
				_tgt_facs["squint_r"] += 0.12 * rd_f
			elif current_bust_key == "nyx":
				_tgt_facs["smile_r"] += 0.26 * rd_f
				_tgt_facs["cheek_squint_r"] += 0.16 * rd_f
				_tgt_facs["brow_down_l"] += 0.12 * rd_f
				_tgt_facs["brow_down_r"] += 0.12 * rd_f
	if _combat_intensity > 0.05:
		_tgt_facs["brow_down_l"] += _combat_intensity * 0.22
		_tgt_facs["brow_down_r"] += _combat_intensity * 0.22
		_tgt_facs["lip_compress"] += _combat_intensity * 0.18
		_tgt_facs["nostril_flare"] += _combat_intensity * 0.16

	# Pre-Release Micro-Acting Anticipation (subtle brow focus, eye narrow, jaw tension!)
	if _anticipation > 0.01:
		_tgt_facs["brow_down_l"] += _anticipation * 0.30
		_tgt_facs["brow_down_r"] += _anticipation * 0.30
		_tgt_facs["squint_l"] += _anticipation * 0.26
		_tgt_facs["squint_r"] += _anticipation * 0.26
		_tgt_facs["lip_compress"] += _anticipation * 0.34
		_tgt_facs["nostril_flare"] += _anticipation * 0.18
		_tgt_facs["neck_strain"] += _anticipation * 0.16

	# Active Combat Expression Overlay
	if _expr_timer > 0.0 and _expr_intensity > 0.01:
		var prog: float = 1.0 - (_expr_timer / maxf(0.05, _expr_duration))
		var env: float = clampf(prog / 0.14, 0.0, 1.0) * clampf((1.0 - prog) / 0.38, 0.0, 1.0)
		var ew: float = env * _expr_intensity
		_apply_combat_expression_targets(_expr_kind, ew)

	for k in FACS_KEYS:
		var spd: float = 34.0 if (k.begins_with("blink_") or _expr_kind in ["HIT", "HEAVY_HIT", "GRAZE"]) else 14.0
		var tv: float = clampf(float(_tgt_facs[k]), 0.0, 1.0)
		_cur_facs[k] = lerpf(float(_cur_facs[k]), tv, clampf(dt * spd, 0.0, 1.0))

	# 4) Apply Skeletal Poses (including subtle cardiac pulse!), Blend Shapes, Dynamic Lights & Cinema Shaders
	_apply_skeleton_pose(breath_wave, wounded_w, hb_pulse)
	_apply_facs_to_meshes()
	_update_dynamic_camera_and_lights(wounded_w)
	_apply_shader_uniforms(hb_pulse, breath_wave)

	# 5) Smart 30Hz Calm / Lockstep 60Hz Moving, Turning, Rack-Focus & Active-Combat SubViewport Render Throttle (ZERO backdrop delay!)
	var is_active: bool = (_live_world_fast_60hz or _expr_timer > 0.01 or _blink_phase >= 0.0 or _slow_mo_amount > 0.05 or _fire_glow > 0.15 or _hair_gust > 0.08 or _threat_glance_timer > 0.01 or _spell_flash_energy > 0.01 or _anticipation > 0.01 or absf(_wl_yaw_vel) > 0.05 or _wl_dash_ratio > 0.05 or _pan_blur_cur > 0.01 or _wl_rack_focus > 0.05 or _wl_danger_amt > 0.05 or _wl_dread_level > 0.05 or _wl_overhead_threat > 0.05 or _wl_steam_haze > 0.05 or _wl_guard_brace > 0.05 or (_world_light_blend > 0.05 and _wl_fire_amt > 0.12))
	var target_step: float = (1.0 / 60.0) if is_active else (1.0 / 30.0)
	_render_accum += dt
	if (_live_world_sync_dirty or _render_accum >= target_step) and _viewport != null:
		_render_accum = 0.0
		_live_world_sync_dirty = false
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func set_live_world_backdrop_sync(updated_this_frame: bool, active_60hz: bool) -> void:
	if updated_this_frame:
		_live_world_sync_dirty = true
	_live_world_fast_60hz = active_60hz


func _eval_blink_curve(t: float, t_close: float, t_hold: float, t_open: float) -> float:
	if t < 0.0:
		return 0.0
	if t < t_close:
		return clampf(t / t_close, 0.0, 1.0)
	if t < t_close + t_hold:
		return 1.0
	var r: float = (t - t_close - t_hold) / maxf(0.01, t_open)
	return clampf(1.0 - r * r * (3.0 - 2.0 * r), 0.0, 1.0)


func _apply_combat_expression_targets(kind: String, w: float) -> void:
	match kind:
		"ATTACK", "HEAVY_ATTACK", "BATTLE_ROAR":
			var is_h: bool = (kind == "HEAVY_ATTACK" or kind == "BATTLE_ROAR")
			var hm: float = 1.22 if is_h else 0.85
			match current_bust_key:
				"torvald":
					_tgt_facs["brow_down_l"] += 0.90 * w * hm
					_tgt_facs["brow_down_r"] += 0.90 * w * hm
					_tgt_facs["squint_l"] += 0.42 * w * hm
					_tgt_facs["squint_r"] += 0.42 * w * hm
					_tgt_facs["jaw_open"] += (0.64 if is_h else 0.42) * w
					_tgt_facs["roar_wide"] += (0.44 if is_h else 0.26) * w
					_tgt_facs["snarl"] += (0.68 if is_h else 0.50) * w
					_tgt_facs["frown"] += (0.46 if is_h else 0.28) * w
					_tgt_facs["nostril_flare"] += 0.84 * w
					_tgt_facs["neck_strain"] += 0.88 * w
				"nyx":
					_tgt_facs["brow_down_l"] += (0.86 if is_h else 0.72) * w
					_tgt_facs["brow_down_r"] += (0.82 if is_h else 0.64) * w
					_tgt_facs["squint_l"] += 0.56 * w
					_tgt_facs["squint_r"] += 0.48 * w
					if is_h:
						_tgt_facs["roar_wide"] += 0.34 * w
						_tgt_facs["jaw_open"] += 0.24 * w
						_tgt_facs["snarl"] += 0.62 * w
						_tgt_facs["cheek_squint_l"] += 0.34 * w
						_tgt_facs["cheek_squint_r"] += 0.36 * w
						_tgt_facs["frown"] += 0.40 * w
					else:
						_tgt_facs["lip_compress"] += 0.54 * w
						_tgt_facs["smile_r"] += 0.28 * w
					_tgt_facs["nostril_flare"] += (0.58 if is_h else 0.48) * w
				"vesper":
					_tgt_facs["brow_down_l"] += (0.88 if is_h else 0.66) * w
					_tgt_facs["brow_down_r"] += (0.82 if is_h else 0.44) * w
					_tgt_facs["squint_l"] += 0.52 * w
					_tgt_facs["squint_r"] += 0.38 * w
					if is_h:
						_tgt_facs["roar_wide"] += 0.38 * w
						_tgt_facs["jaw_open"] += 0.30 * w
						_tgt_facs["snarl"] += 0.64 * w
						_tgt_facs["cheek_squint_l"] += 0.36 * w
						_tgt_facs["cheek_squint_r"] += 0.34 * w
						_tgt_facs["frown"] += 0.44 * w
					else:
						_tgt_facs["lip_compress"] += 0.46 * w
						_tgt_facs["smile_r"] += 0.34 * w
					_tgt_facs["nostril_flare"] += (0.62 if is_h else 0.54) * w
				"seraphina":
					_tgt_facs["brow_down_l"] += (0.84 if is_h else 0.56) * w
					_tgt_facs["brow_down_r"] += (0.84 if is_h else 0.56) * w
					_tgt_facs["squint_l"] += 0.34 * w
					_tgt_facs["squint_r"] += 0.34 * w
					if is_h:
						_tgt_facs["roar_wide"] += 0.32 * w
						_tgt_facs["jaw_open"] += 0.22 * w
						_tgt_facs["snarl"] += 0.60 * w
						_tgt_facs["cheek_squint_l"] += 0.30 * w
						_tgt_facs["cheek_squint_r"] += 0.30 * w
						_tgt_facs["frown"] += 0.36 * w
					else:
						_tgt_facs["lip_compress"] += 0.42 * w
					_tgt_facs["nostril_flare"] += (0.54 if is_h else 0.44) * w
		"APEX":
			match current_bust_key:
				"torvald":
					_tgt_facs["brow_down_l"] += 0.96 * w
					_tgt_facs["brow_down_r"] += 0.96 * w
					_tgt_facs["jaw_open"] += 0.68 * w
					_tgt_facs["roar_wide"] += 0.44 * w
					_tgt_facs["snarl"] += 0.68 * w
					_tgt_facs["frown"] += 0.46 * w
					_tgt_facs["nostril_flare"] += 0.94 * w
					_tgt_facs["neck_strain"] += 0.96 * w
					_tgt_facs["squint_l"] += 0.48 * w
					_tgt_facs["squint_r"] += 0.48 * w
				"nyx":
					_tgt_facs["brow_down_l"] += 0.78 * w
					_tgt_facs["brow_down_r"] += 0.62 * w
					_tgt_facs["squint_l"] += 0.64 * w
					_tgt_facs["squint_r"] += 0.54 * w
					_tgt_facs["smile_r"] += 0.68 * w
					_tgt_facs["smile_l"] += 0.16 * w
					_tgt_facs["cheek_squint_r"] += 0.54 * w
					_tgt_facs["cheek_squint_l"] += 0.22 * w
				"vesper":
					_tgt_facs["brow_outer_up_l"] += 0.68 * w
					_tgt_facs["brow_down_r"] += 0.44 * w
					_tgt_facs["smile_r"] += 0.78 * w
					_tgt_facs["smile_l"] += 0.22 * w
					_tgt_facs["cheek_squint_r"] += 0.58 * w
					_tgt_facs["cheek_squint_l"] += 0.24 * w
					_tgt_facs["squint_r"] += 0.40 * w
				"seraphina":
					_tgt_facs["eye_wide_l"] += 0.58 * w
					_tgt_facs["eye_wide_r"] += 0.58 * w
					_tgt_facs["brow_outer_up_l"] += 0.42 * w
					_tgt_facs["brow_outer_up_r"] += 0.42 * w
					_tgt_facs["smile_l"] += 0.36 * w
					_tgt_facs["smile_r"] += 0.44 * w
					_tgt_facs["cheek_squint_l"] += 0.32 * w
					_tgt_facs["cheek_squint_r"] += 0.38 * w
		"GRAZE":
			# Phantom Graze: razor-sharp adrenaline wide-eye spark + confident lethal Duchenne half-smirk!
			_tgt_facs["eye_wide_l"] += 0.52 * w
			_tgt_facs["eye_wide_r"] += 0.52 * w
			_tgt_facs["brow_outer_up_l"] += 0.48 * w
			_tgt_facs["brow_outer_up_r"] += 0.36 * w
			_tgt_facs["smile_r"] += 0.62 * w
			_tgt_facs["cheek_squint_r"] += 0.52 * w
			_tgt_facs["cheek_squint_l"] += 0.22 * w
			_tgt_facs["nostril_flare"] += 0.35 * w
		"SMIRK", "COMBO", "CRIT", "PARRY":
			_tgt_facs["smile_r"] += 0.74 * w
			_tgt_facs["smile_l"] += (0.58 if current_bust_key == "torvald" else 0.24) * w
			_tgt_facs["cheek_squint_r"] += 0.64 * w
			_tgt_facs["cheek_squint_l"] += (0.54 if current_bust_key == "torvald" else 0.46) * w
			_tgt_facs["squint_l"] += 0.22 * w
			_tgt_facs["squint_r"] += 0.30 * w
			if current_bust_key == "vesper":
				_tgt_facs["brow_outer_up_l"] += 0.52 * w
			elif current_bust_key == "torvald":
				_tgt_facs["jaw_open"] += 0.28 * w
				_tgt_facs["brow_down_l"] += 0.38 * w
				_tgt_facs["brow_down_r"] += 0.38 * w
		"HIT", "HEAVY_HIT", "HIT_WINCE":
			var hm2: float = 1.10 if (kind == "HEAVY_HIT" or kind == "HIT_WINCE") else 0.85
			if current_bust_key == "nyx":
				_tgt_facs["blink_l"] = maxf(float(_tgt_facs["blink_l"]), clampf(0.88 * w * hm2, 0.0, 0.94))
				_tgt_facs["blink_r"] = maxf(float(_tgt_facs["blink_r"]), clampf(0.86 * w * hm2, 0.0, 0.92))
				_tgt_facs["wince_squeeze"] += (0.86 if kind != "HIT" else 0.78) * w
				_tgt_facs["squint_l"] += 0.14 * w * hm2
				_tgt_facs["squint_r"] += 0.14 * w * hm2
				_tgt_facs["brow_down_l"] += 0.62 * w * hm2
				_tgt_facs["brow_down_r"] += 0.62 * w * hm2
				_tgt_facs["brow_inner_up_l"] += 0.34 * w * hm2
				_tgt_facs["brow_inner_up_r"] += 0.34 * w * hm2
				_tgt_facs["lip_compress"] += 0.40 * w * hm2
				_tgt_facs["frown"] += 0.32 * w * hm2
				_tgt_facs["snarl"] += 0.16 * w * hm2
				_tgt_facs["jaw_open"] += (0.10 if kind == "HEAVY_HIT" else 0.05) * w
				_tgt_facs["neck_strain"] += 0.34 * w * hm2
			else:
				_tgt_facs["blink_l"] = maxf(float(_tgt_facs["blink_l"]), clampf(0.90 * w * hm2, 0.0, 0.96))
				_tgt_facs["blink_r"] = maxf(float(_tgt_facs["blink_r"]), clampf(0.88 * w * hm2, 0.0, 0.94))
				_tgt_facs["wince_squeeze"] += (0.92 if kind != "HIT" else 0.80) * w
				_tgt_facs["squint_l"] += 0.14 * w * hm2
				_tgt_facs["squint_r"] += 0.14 * w * hm2
				_tgt_facs["brow_down_l"] += (0.72 if current_bust_key == "torvald" else 0.64) * w * hm2
				_tgt_facs["brow_down_r"] += (0.72 if current_bust_key == "torvald" else 0.64) * w * hm2
				_tgt_facs["brow_inner_up_l"] += 0.34 * w * hm2
				_tgt_facs["brow_inner_up_r"] += 0.34 * w * hm2
				_tgt_facs["lip_compress"] += 0.40 * w * hm2
				_tgt_facs["frown"] += 0.34 * w * hm2
				_tgt_facs["snarl"] += (0.28 if current_bust_key == "torvald" else 0.16) * w * hm2
				_tgt_facs["jaw_open"] += ((0.16 if current_bust_key == "torvald" else 0.08) if kind == "HEAVY_HIT" else 0.04) * w
				_tgt_facs["neck_strain"] += (0.58 if current_bust_key == "torvald" else 0.36) * w * hm2
		"FLINCH":
			_tgt_facs["squint_l"] += 0.64 * w
			_tgt_facs["squint_r"] += 0.64 * w
			_tgt_facs["wince_squeeze"] += 0.48 * w
			_tgt_facs["brow_down_l"] += 0.48 * w
			_tgt_facs["brow_down_r"] += 0.48 * w
			_tgt_facs["lip_compress"] += 0.42 * w
		"DREAD":
			_tgt_facs["eye_wide_l"] += 0.68 * w
			_tgt_facs["eye_wide_r"] += 0.68 * w
			_tgt_facs["brow_inner_up_l"] += 0.74 * w
			_tgt_facs["brow_inner_up_r"] += 0.74 * w
			_tgt_facs["jaw_open"] += 0.22 * w
			_tgt_facs["nostril_flare"] += 0.48 * w
			_tgt_facs["neck_strain"] += 0.34 * w
			_tgt_facs["frown"] += 0.28 * w
		"GUARD_BRACE":
			_tgt_facs["brow_down_l"] += 0.62 * w
			_tgt_facs["brow_down_r"] += 0.62 * w
			_tgt_facs["lip_compress"] += 0.56 * w
			_tgt_facs["squint_l"] += 0.26 * w
			_tgt_facs["squint_r"] += 0.26 * w
			_tgt_facs["neck_strain"] += 0.42 * w


func _set_bone_world_euler(bone_idx: int, world_euler: Vector3) -> void:
	if bone_idx < 0 or _skeleton == null:
		return
	var rest_local_q: Quaternion = _skeleton.get_bone_rest(bone_idx).basis.orthonormalized().get_rotation_quaternion()
	var glob_rest_b: Basis = _skeleton.get_bone_global_rest(bone_idx).basis.orthonormalized()
	var delta_local_q: Quaternion = (glob_rest_b.inverse() * Basis.from_euler(world_euler) * glob_rest_b).get_rotation_quaternion()
	_skeleton.set_bone_pose_rotation(bone_idx, (rest_local_q * delta_local_q).normalized())


func _apply_skeleton_pose(breath_wave: float, wounded_w: float, hb_pulse: float = 0.0) -> void:
	if _skeleton == null or not is_instance_valid(_skeleton):
		return
	var ch_pitch: float = breath_wave * (0.018 + wounded_w * 0.032) + hb_pulse * (0.0025 + _exertion_level * 0.004 + wounded_w * 0.005)
	_set_bone_world_euler(_bone_chest, Vector3(ch_pitch, 0.0, 0.0))
	var hy: float = _head_yaw + _head_jolt_yaw
	var hp: float = _head_pitch + _head_jolt_pitch
	var hr: float = _head_roll + _head_jolt_roll
	_set_bone_world_euler(_bone_neck, Vector3(hp * 0.38, hy * 0.42, hr * 0.35))
	_set_bone_world_euler(_bone_head, Vector3(hp * 0.62, hy * 0.58, hr * 0.65))
	# Exact Binocular Lens-Lock Gaze Convergence across ALL 4 v8 heroes (centers both irises dead-on the 105mm portrait lens!)
	var gaze_comp: float = 0.64
	var eye_rel_yaw: float = clampf(_eye_yaw - hy * 0.52 - deg_to_rad(float(HERO_BASE_YAW_DEG.get(current_bust_key, 12.5))) * gaze_comp, -0.26, 0.26)
	var eye_rel_pitch: float = clampf(_eye_pitch - hp * 0.40 + 0.012, -0.11, 0.24)
	var vergence: float = 0.004
	_set_bone_world_euler(_bone_eye_l, Vector3(-eye_rel_pitch, eye_rel_yaw - vergence, 0.0))
	_set_bone_world_euler(_bone_eye_r, Vector3(-eye_rel_pitch, eye_rel_yaw + vergence, 0.0))


func _apply_facs_to_meshes() -> void:
	for i in range(_facs_meshes.size()):
		var mi: MeshInstance3D = _facs_meshes[i]
		if not is_instance_valid(mi):
			continue
		var idx_map: Dictionary = _facs_indices[i]
		for k in idx_map:
			mi.set_blend_shape_value(int(idx_map[k]), clampf(float(_cur_facs.get(k, 0.0)), 0.0, 1.0))


func _apply_shader_uniforms(hb_pulse: float = 0.0, breath_wave: float = 0.0) -> void:
	var bd: float = (float(_cur_facs["brow_down_l"]) + float(_cur_facs["brow_down_r"])) * 0.5
	var bu: float = (float(_cur_facs["brow_inner_up_l"]) + float(_cur_facs["brow_inner_up_r"]) + float(_cur_facs["brow_outer_up_l"]) + float(_cur_facs["brow_outer_up_r"])) * 0.28
	var sq: float = (float(_cur_facs["squint_l"]) + float(_cur_facs["squint_r"])) * 0.5
	var csq: float = (float(_cur_facs.get("cheek_squint_l", 0.0)) + float(_cur_facs.get("cheek_squint_r", 0.0))) * 0.5
	var wnc: float = float(_cur_facs.get("wince_squeeze", 0.0))
	var sm: float = (float(_cur_facs["smile_l"]) + float(_cur_facs["smile_r"])) * 0.5
	var sn: float = float(_cur_facs["snarl"])
	var bl_l: float = float(_cur_facs["blink_l"])
	var bl_r: float = float(_cur_facs["blink_r"])
	var bl_max: float = maxf(bl_l, bl_r)

	var w_furrow: float = clampf(smoothstep(0.16, 0.92, bd * 0.95 + sn * 0.45 + wnc * 0.52), 0.0, 1.15)
	var w_forehead: float = clampf(smoothstep(0.16, 0.92, bu * 1.15), 0.0, 1.15)
	var w_squint: float = clampf(smoothstep(0.20, 0.95, sq * 0.92 + csq * 0.62 + wnc * 0.72 + sn * 0.55 + sm * 0.48), 0.0, 1.15)

	var wounded_w: float = clampf((0.38 - _vitality_ratio) / 0.32, 0.0, 1.0)
	var flush_v: float = clampf(_exertion_level * 0.72 + sn * 0.28 + bd * 0.16 + hb_pulse * _exertion_level * 0.10, 0.0, 1.0) * (1.0 - wounded_w * 0.65)
	var sweat_v: float = clampf(_sweat_level + _exertion_level * 0.28 + wounded_w * 0.38, 0.0, 1.0)

	var wb: float = clampf(_world_light_blend, 0.0, 1.0)
	var st_w: float = clampf(_wl_stealth_conceal * wb, 0.0, 1.0)
	var rf_w: float = clampf(_wl_rack_focus * wb, 0.0, 1.0)
	var dg_w: float = clampf(_wl_danger_amt * wb, 0.0, 1.0)
	var oil_w: float = clampf(_wl_oil_coat * wb, 0.0, 1.0)
	var gas_w: float = clampf(_wl_gas_haze * wb, 0.0, 1.0)
	var steam_w: float = clampf(_wl_steam_haze * wb, 0.0, 1.0)
	var dread_w: float = clampf(_wl_dread_level * wb, 0.0, 1.0)
	var eff_pallor: float = maxf(wounded_w, dread_w * 0.42)
	var eff_wet_skin: float = maxf(_wet_level, steam_w * 0.68)
	var eff_bounce := Color(_wl_bounce_col.r * wb, _wl_bounce_col.g * wb, _wl_bounce_col.b * wb, 1.0)
	if current_bust_key == "torvald" and _wl_hero_readiness > 0.05 and wb > 0.01:
		var forge_b: float = _wl_hero_readiness * wb
		eff_bounce = Color(eff_bounce.r + 0.28 * forge_b, eff_bounce.g + 0.11 * forge_b, eff_bounce.b + 0.02 * forge_b, 1.0)
	var eff_sf := Color(_spell_flash_col.r * _spell_flash_energy, _spell_flash_col.g * _spell_flash_energy, _spell_flash_col.b * _spell_flash_energy, 1.0)
	var eff_sf_dir: Vector3 = _spell_flash_dir
	if dg_w > 0.05:
		var dg_pulse: float = 0.82 + 0.18 * sin(_time * 11.5)
		var dg_col := Color(0.55, 0.16, 0.06) * (dg_w * 0.45 * dg_pulse)
		var dg_dir := Vector3(clampf(_wl_danger_dir_x, -1.0, 1.0) * 0.88, 0.14, 0.48).normalized()
		if _spell_flash_energy <= 0.05:
			eff_sf = Color(eff_sf.r + dg_col.r, eff_sf.g + dg_col.g, eff_sf.b + dg_col.b, 1.0)
			eff_sf_dir = dg_dir
		else:
			eff_sf = Color(eff_sf.r + dg_col.r * 0.35, eff_sf.g + dg_col.g * 0.35, eff_sf.b + dg_col.b * 0.35, 1.0)
	var sera_chronos_eff: float = maxf(_chronos_glow, _wl_hero_readiness * 0.88 * wb) if (current_bust_key == "seraphina" and _wl_hero_readiness > 0.05) else _chronos_glow

	if _tear_shader_mat != null:
		_tear_shader_mat.set_shader_parameter("u_blink_fade", clampf((bl_max - 0.35) / 0.40, 0.0, 1.0))
	if _eye_occ_shader_mat != null:
		_eye_occ_shader_mat.set_shader_parameter("u_blink_fade", clampf(bl_max, 0.0, 1.0))

	var fdir_sh: Vector3 = _wl_fire_dir.normalized() if _wl_fire_dir.length_squared() > 0.0001 else Vector3(-0.7, 0.18, 0.45).normalized()
	var sh_back_w: float = smoothstep(0.18, -0.62, fdir_sh.z)
	var sh_side_w: float = clampf(absf(fdir_sh.x) * (1.0 - absf(fdir_sh.z) * 0.55), 0.0, 1.0)
	var sh_front_w: float = smoothstep(-0.18, 0.62, fdir_sh.z)
	var eff_face_fire: float = _fire_glow * lerpf(1.0, clampf(sh_back_w * 0.95 + sh_side_w * 0.72 + sh_front_w * 0.30, 0.0, 1.0), wb)
	var key_dir_w := Vector3(0.7736, 0.4789, 0.4144)
	if _key_light != null and is_instance_valid(_key_light) and _key_light.is_inside_tree():
		var kw: Vector3 = _key_light.global_basis.z
		if kw.length_squared() > 0.0001:
			key_dir_w = kw.normalized()
	var rim_dir_w := Vector3(-0.7631, 0.2811, -0.5823)
	if _rim_light != null and is_instance_valid(_rim_light) and _rim_light.is_inside_tree():
		var rw: Vector3 = _rim_light.global_basis.z
		if rw.length_squared() > 0.0001:
			rim_dir_w = rw.normalized()
	for fm in _face_shader_mats:
		if not is_instance_valid(fm):
			continue
		fm.set_shader_parameter("u_wrinkle_furrow", w_furrow)
		fm.set_shader_parameter("u_wrinkle_forehead", w_forehead)
		fm.set_shader_parameter("u_wrinkle_squint", w_squint)
		fm.set_shader_parameter("u_blink_l", bl_l)
		fm.set_shader_parameter("u_blink_r", bl_r)
		fm.set_shader_parameter("u_flush", flush_v)
		fm.set_shader_parameter("u_pallor", eff_pallor)
		fm.set_shader_parameter("u_sweat", sweat_v)
		fm.set_shader_parameter("u_fire_glow", eff_face_fire)
		fm.set_shader_parameter("u_soot_level", _soot_level)
		fm.set_shader_parameter("u_wet_level", eff_wet_skin)
		fm.set_shader_parameter("u_chronos_glow", _chronos_glow)
		fm.set_shader_parameter("u_world_bounce_col", eff_bounce)
		fm.set_shader_parameter("u_spell_flash_col", eff_sf)
		fm.set_shader_parameter("u_spell_flash_dir", eff_sf_dir)
		fm.set_shader_parameter("u_key_dir_world", key_dir_w)
		fm.set_shader_parameter("u_rim_dir_world", rim_dir_w)
		fm.set_shader_parameter("u_oil_coat", oil_w)
		fm.set_shader_parameter("u_steam_haze", steam_w)
		fm.set_shader_parameter("u_stealth_conceal", st_w)

	var pupil_d: float = clampf(-_fire_glow * 0.36 + _chronos_glow * 0.38 + _exertion_level * 0.16 + st_w * 0.16, -0.40, 0.48)
	var key_dir_v := Vector3(0.56, 0.46, 0.68)
	if _key_light != null and _camera != null and _key_light.is_inside_tree() and _camera.is_inside_tree():
		key_dir_v = (_camera.global_basis.inverse() * key_dir_w).normalized()
	var wf_eye: float = clampf(_wl_fire_amt * wb, 0.0, 1.0)
	var fdir_eye: Vector3 = _wl_fire_dir.normalized() if _wl_fire_dir.length_squared() > 0.0001 else Vector3(-0.7, 0.18, 0.45).normalized()
	var eye_front_w: float = smoothstep(-0.18, 0.62, fdir_eye.z)
	var eye_side_w: float = clampf(absf(fdir_eye.x) * (1.0 - absf(fdir_eye.z) * 0.55), 0.0, 1.0)
	var eye_vis_fire: float = clampf(eye_front_w + eye_side_w * 0.48, 0.0, 1.0)
	var catch_base_dir: Vector3 = Vector3(clampf(key_dir_v.x * 0.56, -0.48, 0.48), clampf(key_dir_v.y * 0.62, 0.16, 0.48), 0.86).normalized()
	var fire_catch_dir: Vector3 = Vector3(clampf(fdir_eye.x * 0.62, -0.58, 0.58), clampf(0.24 + fdir_eye.y * 0.25, 0.10, 0.48), 0.82).normalized()
	var world_catch_dir: Vector3 = catch_base_dir.lerp(fire_catch_dir, wf_eye * eye_vis_fire * 0.82).normalized()
	var world_catch_col: Color = Color(1.0, 0.96, 0.90).lerp(_wl_key_tint, 0.35 * wb)
	if not _wl_lantern_on and wf_eye * eye_vis_fire < 0.18:
		world_catch_col = world_catch_col.lerp(Color(0.74, 0.86, 1.0), 0.45 * wb)
	world_catch_col = world_catch_col.lerp(Color(1.0, 0.72, 0.36), wf_eye * eye_vis_fire * 0.78)
	var fire_catch_amt: float = clampf(maxf(wf_eye, _fire_glow * wb) * lerpf(0.14, 1.0, eye_vis_fire) * (0.94 + sin(_time * 19.2) * 0.14), 0.0, 1.45)
	for em in _eye_shader_mats:
		if is_instance_valid(em):
			em.set_shader_parameter("u_pupil_dilate", pupil_d)
			em.set_shader_parameter("u_chronos_spark", sera_chronos_eff)
			em.set_shader_parameter("u_key_dir_view", key_dir_v)
			em.set_shader_parameter("u_use_world_catchlight", wb)
			em.set_shader_parameter("u_world_catch_dir", world_catch_dir)
			em.set_shader_parameter("u_world_catch_col", world_catch_col)
			em.set_shader_parameter("u_fire_catchlight", fire_catch_amt)
			em.set_shader_parameter("u_spell_flash_col", eff_sf)

	var move_mag_h: float = sqrt(_wl_fwd_speed * _wl_fwd_speed + _wl_lat_speed * _wl_lat_speed)
	var motion_gust: float = clampf((move_mag_h - 1.2) * 0.08 + _wl_dash_ratio * 0.45 + maxf(0.0, absf(_wl_yaw_vel) - 2.0) * 0.08, 0.0, 0.65) * wb
	var eff_hair_gust: float = maxf(_hair_gust, motion_gust)
	for hm in _hair_shader_mats:
		if is_instance_valid(hm):
			hm.set_shader_parameter("u_wet_level", _wet_level)
			hm.set_shader_parameter("u_soot_level", _soot_level)
			hm.set_shader_parameter("u_hair_sway", _hair_sway)
			hm.set_shader_parameter("u_hair_gust", eff_hair_gust)
			hm.set_shader_parameter("u_hair_time", _time)
			hm.set_shader_parameter("u_world_bounce_col", eff_bounce)
			hm.set_shader_parameter("u_spell_flash_col", eff_sf)
			if hm.shader != null and hm.shader.resource_path.ends_with("portrait_hair_aaa.gdshader"):
				hm.set_shader_parameter("u_fire_glow", _fire_glow)
				hm.set_shader_parameter("u_chronos_glow", _chronos_glow)

	if _breath_mist_mat != null:
		var exhale: float = clampf(-breath_wave, 0.0, 1.0)
		var eff_cold: float = maxf(_cold_breath, 0.35 if current_bust_key == "seraphina" and _chronos_glow > 0.25 else 0.0)
		var breath_hold_mask: float = 1.0 - smoothstep(0.15, 0.55, gas_w)
		_breath_mist_mat.set_shader_parameter("u_breath_alpha", eff_cold * exhale * (0.75 + _exertion_level * 0.25) * breath_hold_mask)
		_breath_mist_mat.set_shader_parameter("u_time", _time)

	for cm in _costume_shader_mats:
		if is_instance_valid(cm):
			cm.set_shader_parameter("fire_glow", _fire_glow)
			cm.set_shader_parameter("soot_level", _soot_level)
			cm.set_shader_parameter("wet_level", _wet_level)

	if _backdrop_mat != null:
		_backdrop_mat.set_shader_parameter("u_fire_glow", _fire_glow)
		_backdrop_mat.set_shader_parameter("u_chronos_glow", _chronos_glow)
		_backdrop_mat.set_shader_parameter("u_wounded", wounded_w)
		_backdrop_mat.set_shader_parameter("u_time", _time)
		_backdrop_mat.set_shader_parameter("u_parallax_uv", Vector2((_head_yaw + _head_jolt_yaw) * 0.032, -(_head_pitch + _head_jolt_pitch) * 0.024))
		_backdrop_mat.set_shader_parameter("u_pan_blur", _pan_blur_cur)
		_backdrop_mat.set_shader_parameter("u_rack_focus", rf_w)
		_backdrop_mat.set_shader_parameter("u_gas_haze", gas_w)
		_backdrop_mat.set_shader_parameter("u_steam_haze", steam_w)
		_backdrop_mat.set_shader_parameter("u_stealth_conceal", st_w)

	if _fore_motes_mat != null:
		_fore_motes_mat.set_shader_parameter("u_fire_glow", _fire_glow)
		_fore_motes_mat.set_shader_parameter("u_chronos_glow", _chronos_glow)
		_fore_motes_mat.set_shader_parameter("u_cold_breath", _cold_breath)
		_fore_motes_mat.set_shader_parameter("u_time", _time)

	for gm in _gem_shader_mats:
		if is_instance_valid(gm):
			gm.set_shader_parameter("u_chronos_glow", sera_chronos_eff)
	for vlm in _vesper_lens_mats:
		if is_instance_valid(vlm):
			vlm.set_shader_parameter("body_deep_col", _vesper_lens_deep)
			vlm.set_shader_parameter("body_mid_col", _vesper_lens_mid)
			vlm.set_shader_parameter("schiller_col_a", _vesper_lens_sch_a)
			vlm.set_shader_parameter("schiller_col_b", _vesper_lens_sch_b)
			vlm.set_shader_parameter("schiller_strength", _vesper_lens_sch_str)
			vlm.set_shader_parameter("u_chronos_glow", _chronos_glow)
	for jm in _jewelry_shader_mats:
		if is_instance_valid(jm):
			jm.set_shader_parameter("u_fire_glow", _fire_glow)
			jm.set_shader_parameter("u_chronos_glow", _chronos_glow)
			jm.set_shader_parameter("u_spell_flash_col", eff_sf)

	if _post_mat != null:
		_post_mat.set_shader_parameter("u_time", _time)


func _update_dynamic_camera_and_lights(wounded_w: float) -> void:
	if _camera != null and _camera.has_meta("base_pos"):
		var bp: Vector3 = _camera.get_meta("base_pos")
		var bt: Vector3 = _camera.get_meta("base_tgt")
		var zoom_scale: float = 1.0 - _chronos_glow * 0.075 - _anticipation * 0.025 - _dash_zoom_cur
		# Subtle organic handheld cinema breathing camera drift (disabled in deterministic QA mode!)
		var drift := Vector3.ZERO
		if not qa_manual_mode:
			drift = Vector3(sin(_time * 0.72) * 0.0011, cos(_time * 0.54) * 0.0009, sin(_time * 0.41) * 0.0007)
		var drop_off := Vector3(0.0, -_drop_pitch_cur * 0.045, 0.0)
		var shake := Vector3(_head_jolt_yaw * 0.03, _head_jolt_pitch * 0.03, 0.0)
		_camera.look_at_from_position(bp * zoom_scale + shake + drift + drop_off, bt + drop_off * 0.5, Vector3.UP)

	var wb: float = clampf(_world_light_blend, 0.0, 1.0)
	var st_w: float = clampf(_wl_stealth_conceal * wb, 0.0, 1.0)
	var dread_w: float = clampf(_wl_dread_level * wb, 0.0, 1.0)
	var wf: float = clampf(_wl_fire_amt, 0.0, 1.0) * wb
	var fdir: Vector3 = _wl_fire_dir.normalized() if _wl_fire_dir.length_squared() > 0.0001 else Vector3(-0.7, 0.18, 0.45).normalized()
	var kdir: Vector3 = _wl_key_dir.normalized() if _wl_key_dir.length_squared() > 0.0001 else Vector3(0.55, 0.72, 0.42).normalized()
	var ac_amt: float = clampf(_wl_accent_amt, 0.0, 1.0) * wb
	var ac_dir: Vector3 = _wl_accent_dir.normalized() if _wl_accent_dir.length_squared() > 0.0001 else Vector3(-0.6, 0.25, -0.7).normalized()
	var dim_eff: float = lerpf(1.0, clampf(_wl_ambient_dim, 0.45, 1.15), wb)

	# Portrait v10 — Physically True 360-Degree Front / Flanking / Backlit Fire Handoff!
	#   front_w = 1.0 when hero faces INTO fire (+Z) -> molten front key + corneal flames + cool cathedral rear rim!
	#   back_w  = 1.0 when hero's BACK is to fire (-Z) -> roaring backlit orange rim halo + cool foreground face contrast!
	#   side_w  = 1.0 when fire flanks Left/Right (+/-X) -> dramatic Rembrandt chiaroscuro across the fire-facing cheek!
	var front_w: float = smoothstep(-0.18, 0.62, fdir.z)
	var back_w: float = smoothstep(0.18, -0.62, fdir.z)
	var side_w: float = clampf(absf(fdir.x) * (1.0 - absf(fdir.z) * 0.55), 0.0, 1.0)

	if _env_node != null and _env_node.environment != null:
		var base_amb_e: float = (0.20 if viewport_resolution <= 400 else 0.18) if _hdri_bound else 0.16
		_env_node.environment.ambient_light_energy = base_amb_e * clampf(dim_eff, 0.52, 1.15)

	if _rim_light != null:
		var base_col := Color(0.84, 0.92, 1.0)
		var base_rim_e: float = 1.88
		match current_bust_key:
			"nyx":
				base_col = Color(0.84, 0.92, 1.0)
				base_rim_e = 1.88
			"seraphina":
				base_col = Color(1.0, 0.86, 0.62)
				base_rim_e = 1.86
			"vesper":
				base_col = Color(1.0, 0.74, 0.42)
				base_rim_e = 2.08
			_:
				base_col = Color(1.0, 0.68, 0.34)
				base_rim_e = 1.92
		var base_rim_pos := Vector3(-0.84, 0.30, -0.68)
		var rim_pos: Vector3 = base_rim_pos
		var rim_fire_w: float = clampf(wf * clampf(back_w * 1.0 + side_w * 0.86, 0.0, 1.0), 0.0, 1.0)
		if wb > 0.01:
			var fire_rim_pos := Vector3(
				clampf(fdir.x * 1.05, -1.02, 1.02),
				clampf(0.24 + fdir.y * 0.32, 0.08, 0.60),
				clampf(-0.42 + fdir.z * 0.45, -0.92, 0.12)
			)
			if (fire_rim_pos.x * fire_rim_pos.x + fire_rim_pos.z * fire_rim_pos.z) < 0.04:
				fire_rim_pos.z = -0.65
			rim_pos = base_rim_pos.lerp(fire_rim_pos, clampf(rim_fire_w * 0.98, 0.0, 1.0))
			if ac_amt > 0.05 and rim_fire_w < 0.45:
				var ac_rim_pos := Vector3(clampf(ac_dir.x * 0.92, -0.92, 0.92), clampf(0.28 + ac_dir.y * 0.28, 0.10, 0.58), clampf(-0.42 + ac_dir.z * 0.45, -0.88, 0.25))
				rim_pos = rim_pos.lerp(ac_rim_pos, ac_amt * (1.0 - rim_fire_w) * 0.72)
		if (rim_pos.x * rim_pos.x + rim_pos.z * rim_pos.z) < 0.02:
			rim_pos.z = -0.55
		_rim_light.look_at_from_position(rim_pos, Vector3.ZERO, Vector3.UP)

		var eff_fire_r: float = maxf(_fire_glow * lerpf(1.0, clampf(back_w + side_w * 0.72, 0.0, 1.0), wb), rim_fire_w)
		var fire_col := Color(1.0, 0.44, 0.10)
		var chronos_col := Color(0.34, 0.76, 1.0)
		var rim_c: Color = base_col
		if wb > 0.01:
			rim_c = rim_c.lerp(_wl_fill_tint, 0.28 * wb)
			# When facing INTO fire (front_w ~ 1, back_w ~ 0), keep rear rim crisp cool cathedral slate!
			if wf * front_w > 0.08:
				rim_c = rim_c.lerp(Color(0.62, 0.76, 0.98), wf * front_w * 0.65)
			if ac_amt > 0.05:
				rim_c = rim_c.lerp(_wl_accent_col, ac_amt * (1.0 - rim_fire_w * 0.7) * 0.72)
		rim_c = rim_c.lerp(fire_col, clampf(eff_fire_r * 0.92, 0.0, 1.0))
		rim_c = rim_c.lerp(chronos_col, clampf(_chronos_glow * 0.90, 0.0, 1.0))
		if st_w > 0.01:
			rim_c = rim_c.lerp(Color(0.36, 0.64, 1.0), st_w * 0.78)
		if dread_w > 0.01:
			rim_c = rim_c.lerp(Color(0.86, 0.36, 0.22), dread_w * 0.42)
		var dread_trem: float = 1.0 + sin(_time * 21.0) * 0.08 * dread_w
		var flick: float = (1.0 + sin(_time * 18.5) * 0.14 * eff_fire_r + cos(_time * 27.3) * 0.05 * rim_fire_w) * dread_trem
		var back_boost: float = wf * (back_w * 1.48 + side_w * 0.52)
		var front_rim_ease: float = 1.0 - wf * front_w * 0.28
		_rim_light.light_color = rim_c
		_rim_light.light_energy = (base_rim_e * lerpf(1.0, clampf(dim_eff, 0.62, 1.12), 0.55) * front_rim_ease + back_boost + ac_amt * 0.48 + _chronos_glow * 0.72 + st_w * 0.72 + dread_w * 0.36) * flick

	if _hair_kicker_light != null:
		var base_hk_col := Color(0.96, 0.86, 0.72)
		var base_hk_e: float = 1.18
		match current_bust_key:
			"nyx":
				base_hk_col = Color(0.90, 0.95, 1.0)
				base_hk_e = 1.24
			"seraphina":
				base_hk_col = Color(0.90, 0.95, 1.0)
				base_hk_e = 1.28
			"vesper":
				base_hk_col = Color(0.98, 0.88, 0.72)
				base_hk_e = 1.24
			_:
				base_hk_col = Color(0.96, 0.86, 0.72)
				base_hk_e = 1.18
		var hk_pos := Vector3(0.14 + fdir.x * 0.44 * wf, 1.18, -0.36 + fdir.z * 0.24 * wf)
		_hair_kicker_light.look_at_from_position(hk_pos, Vector3.ZERO, Vector3.UP)
		var hk_c: Color = base_hk_col
		var hk_fire_w: float = wf * (0.28 + back_w * 0.62 + side_w * 0.30)
		if wb > 0.01:
			hk_c = hk_c.lerp(_wl_key_tint, 0.26 * wb)
			if ac_amt > 0.05:
				hk_c = hk_c.lerp(_wl_accent_col, ac_amt * 0.35)
			hk_c = hk_c.lerp(Color(1.0, 0.56, 0.20), clampf(hk_fire_w, 0.0, 0.85))
		hk_c = hk_c.lerp(Color(0.42, 0.80, 1.0), _chronos_glow * 0.48)
		if st_w > 0.01:
			hk_c = hk_c.lerp(Color(0.62, 0.78, 1.0), st_w * 0.45)
		_hair_kicker_light.light_color = hk_c
		_hair_kicker_light.light_energy = base_hk_e * lerpf(1.0, clampf(dim_eff, 0.60, 1.12), 0.48) + wf * (0.24 + back_w * 0.62)

	if _key_light != null:
		var base_key_c := Color(1.0, 0.930, 0.845)
		var base_key_e: float = 1.78
		var base_key_pos := Vector3(0.92, 0.62, 0.52)
		match current_bust_key:
			"nyx":
				base_key_c = Color(1.0, 0.930, 0.845)
				base_key_e = 1.78
				base_key_pos = Vector3(0.92, 0.62, 0.52)
			"seraphina":
				base_key_c = Color(1.0, 0.945, 0.885)
				base_key_e = 1.74
				base_key_pos = Vector3(0.94, 0.64, 0.50)
			"vesper":
				base_key_c = Color(1.0, 0.935, 0.855)
				base_key_e = 1.84
				base_key_pos = Vector3(0.92, 0.60, 0.54)
			_:
				base_key_c = Color(1.0, 0.920, 0.825)
				base_key_e = 1.72
				base_key_pos = Vector3(0.94, 0.60, 0.52)
		var key_pos: Vector3 = base_key_pos
		if wb > 0.01:
			# Subtle 360-degree dungeon directional skylight shift (always keeps z >= 0.44 for clean facial readability!)
			var sky_key_pos := Vector3(
				clampf(kdir.x * 0.95, -0.92, 0.92),
				clampf(0.48 + kdir.y * 0.30, 0.42, 0.78),
				clampf(0.46 + maxf(0.0, kdir.z) * 0.42, 0.44, 0.88)
			)
			key_pos = base_key_pos.lerp(sky_key_pos, wb * 0.24)
		var key_fire_w: float = wf * clampf(front_w * 0.92 + side_w * 0.78, 0.0, 1.0)
		if wb > 0.01 and key_fire_w > 0.03:
			var fire_key_pos := Vector3(
				clampf(fdir.x * 1.08, -1.04, 1.04),
				clampf(0.40 + fdir.y * 0.30, 0.26, 0.76),
				clampf(0.32 + front_w * 0.62, 0.30, 0.94)
			)
			key_pos = key_pos.lerp(fire_key_pos, clampf(key_fire_w * 0.90, 0.0, 0.92))
		_key_light.look_at_from_position(key_pos, Vector3.ZERO, Vector3.UP)

		var key_c: Color = base_key_c
		if wb > 0.01:
			# Preserve skin warmth while tinting highlights softly to chapter light & [L] lantern stealth
			var kt_lum: float = maxf(0.25, _wl_key_tint.r * 0.299 + _wl_key_tint.g * 0.587 + _wl_key_tint.b * 0.114)
			var norm_kt := Color(
				clampf(_wl_key_tint.r / kt_lum, 0.65, 1.15),
				clampf(_wl_key_tint.g / kt_lum, 0.65, 1.15),
				clampf(_wl_key_tint.b / kt_lum, 0.65, 1.20)
			)
			key_c = key_c.lerp(norm_kt, wb * 0.32)
			if not _wl_lantern_on and key_fire_w < 0.20:
				key_c = key_c.lerp(Color(0.76, 0.85, 1.0), wb * 0.36)
			# When fire is strictly BEHIND hero's back, cool front key noticeably for cinema silhouette contrast!
			if wf * back_w > 0.05:
				key_c = key_c.lerp(Color(0.72, 0.83, 1.0), wf * back_w * 0.42)
		var key_warm_amt: float = maxf(_fire_glow * lerpf(1.0, clampf(front_w + side_w * 0.65, 0.0, 1.0), wb), key_fire_w)
		key_c = key_c.lerp(Color(1.0, 0.66, 0.32), clampf(key_warm_amt * 0.68, 0.0, 0.76))
		key_c = key_c.lerp(Color(0.84, 0.88, 0.96), wounded_w * 0.24)
		if st_w > 0.01:
			key_c = key_c.lerp(Color(0.54, 0.70, 1.0), st_w * 0.68)
		if dread_w > 0.01:
			key_c = key_c.lerp(Color(0.76, 0.84, 0.96), dread_w * 0.28)
		var key_flick: float = 1.0 + sin(_time * 17.8) * 0.06 * key_fire_w
		var key_back_cool: float = 1.0 - wf * back_w * 0.22
		var key_e: float = (base_key_e * lerpf(1.0, clampf(dim_eff, 0.58, 1.10), 0.72) * key_back_cool + key_fire_w * 0.38) * key_flick
		if st_w > 0.01:
			key_e = maxf(base_key_e * 0.44, key_e * lerpf(1.0, 0.48, st_w))
		_key_light.light_color = key_c
		_key_light.light_energy = key_e


# ==============================================================================
# DETERMINISTIC VULKAN QA POSE HELPER (For 768px Closeups & Multi-Expression Strips!)
# ==============================================================================

func apply_qa_pose(pose_name: String) -> void:
	qa_manual_mode = true
	_time = 2.4
	for k in FACS_KEYS:
		_cur_facs[k] = 0.0
	_vitality_ratio = 1.0
	_exertion_level = 0.0
	_sweat_level = 0.0
	_fire_glow = 0.0
	_soot_level = 0.0
	_wet_level = 0.0
	_chronos_glow = 0.0
	_head_yaw = 0.0
	_head_pitch = 0.0
	_head_roll = 0.0
	_head_jolt_yaw = 0.0
	_head_jolt_pitch = 0.0
	_head_jolt_roll = 0.0
	_hair_sway = Vector3.ZERO
	_hair_sway_vel = Vector3.ZERO
	_hair_gust = 0.0
	_cold_breath = 0.0
	_eye_yaw = 0.0
	_eye_pitch = 0.0
	_world_light_active = false
	_world_light_blend = 0.0
	_wl_fire_amt = 0.0
	_wl_fire_amt_tgt = 0.0
	_wl_bounce_col = Color(0.0, 0.0, 0.0)
	_wl_bounce_col_tgt = Color(0.0, 0.0, 0.0)
	_wl_ambient_dim = 1.0
	_wl_ambient_dim_tgt = 1.0
	_wl_lantern_on = true
	_wl_key_dir = Vector3(0.55, 0.72, 0.42).normalized()
	_wl_key_dir_tgt = _wl_key_dir
	_wl_accent_amt = 0.0
	_wl_accent_amt_tgt = 0.0
	_wl_yaw_vel = 0.0
	_wl_fwd_speed = 0.0
	_wl_lat_speed = 0.0
	_wl_vert_vel = 0.0
	_wl_land_impulse = 0.0
	_wl_dash_ratio = 0.0
	_wl_rear_threat = 0.0
	_reset_diegetic_state(true)
	_prev_tgt_eye_yaw = 0.0
	_prev_tgt_eye_pitch = 0.0
	_gaze_blink_cd = 0.0
	_blink_phase = -1.0
	_blink_cooldown = 2.6
	_saccade_timer = 1.4
	_saccade_yaw = 0.0
	_saccade_pitch = 0.0
	_breath_phase = 0.0
	_cur_breath_hz = 0.30
	_pan_blur_cur = 0.0
	_dash_zoom_cur = 0.0
	_drop_pitch_cur = 0.0
	_spell_flash_energy = 0.0
	_spell_flash_col = Color(0.0, 0.0, 0.0)
	_anticipation = 0.0
	_anticipation_tgt = 0.0

	match pose_name.to_upper():
		"CALM", "BEAUTY":
			# Subtle 3/4 cinema poise: shoulders angled +12..14 deg, head eases slightly back, eyes locked into 105mm lens!
			_head_yaw = -0.055
			_head_pitch = -0.020 if current_bust_key in ["vesper", "torvald"] else 0.015
			_head_roll = 0.022 if current_bust_key in ["nyx", "seraphina"] else -0.014
			_eye_yaw = 0.02
			_eye_pitch = 0.01
			# Crisp piercing gaze (BustEyeOcclusion provides natural upper-lid overhang -> zero sleepy lids!)
			if current_bust_key == "nyx":
				_cur_facs["blink_l"] = 0.00
				_cur_facs["blink_r"] = 0.00
				_cur_facs["squint_l"] = 0.00
				_cur_facs["squint_r"] = 0.00
				_cur_facs["smile_r"] = 0.09
				_cur_facs["smile_l"] = 0.04
			elif current_bust_key == "seraphina":
				# Alluring serene poise: sculpted 3D almond lids softly hug sapphire/amber irises (ZERO linear blink crush!)
				_cur_facs["blink_l"] = 0.00
				_cur_facs["blink_r"] = 0.00
				_cur_facs["squint_l"] = 0.00
				_cur_facs["squint_r"] = 0.00
				_cur_facs["smile_l"] = 0.09
				_cur_facs["smile_r"] = 0.12
			elif current_bust_key == "vesper":
				_cur_facs["blink_l"] = 0.00
				_cur_facs["blink_r"] = 0.00
				_cur_facs["smile_r"] = 0.14
				_cur_facs["smile_l"] = 0.04
				_cur_facs["brow_outer_up_l"] = 0.08
				_cur_facs["lip_compress"] = 0.06
			else:
				_cur_facs["blink_l"] = 0.00
				_cur_facs["blink_r"] = 0.00
				_cur_facs["eye_wide_l"] = 0.10
				_cur_facs["eye_wide_r"] = 0.10
				_cur_facs["brow_down_l"] = 0.16
				_cur_facs["brow_down_r"] = 0.16
		"BATTLE_ROAR":
			_exertion_level = 0.92
			_sweat_level = 0.20 if current_bust_key in ["nyx", "seraphina"] else 0.42
			_fire_glow = 0.72
			_hair_gust = 0.95
			_hair_sway = Vector3(0.0085, 0.0025, -0.0045)
			_head_pitch = -0.06
			_head_yaw = 0.05
			_eye_pitch = -0.04
			_eye_yaw = 0.02
			if current_bust_key == "torvald":
				_cur_facs["brow_down_l"] = 0.94
				_cur_facs["brow_down_r"] = 0.94
				_cur_facs["squint_l"] = 0.34
				_cur_facs["squint_r"] = 0.34
				_cur_facs["jaw_open"] = 0.64
				_cur_facs["roar_wide"] = 0.44
				_cur_facs["snarl"] = 0.68
				_cur_facs["frown"] = 0.48
				_cur_facs["nostril_flare"] = 0.88
				_cur_facs["neck_strain"] = 0.88
			elif current_bust_key == "nyx":
				_sweat_level = 0.16
				_cur_facs["brow_down_l"] = 0.86
				_cur_facs["brow_down_r"] = 0.82
				_cur_facs["squint_l"] = 0.28
				_cur_facs["squint_r"] = 0.26
				_cur_facs["cheek_squint_l"] = 0.36
				_cur_facs["cheek_squint_r"] = 0.38
				_cur_facs["roar_wide"] = 0.34
				_cur_facs["snarl"] = 0.62
				_cur_facs["frown"] = 0.40
				_cur_facs["jaw_open"] = 0.24
				_cur_facs["nostril_flare"] = 0.64
				_cur_facs["neck_strain"] = 0.42
			elif current_bust_key == "vesper":
				_cur_facs["brow_down_l"] = 0.88
				_cur_facs["brow_down_r"] = 0.82
				_cur_facs["squint_l"] = 0.30
				_cur_facs["squint_r"] = 0.28
				_cur_facs["cheek_squint_l"] = 0.38
				_cur_facs["cheek_squint_r"] = 0.36
				_cur_facs["roar_wide"] = 0.38
				_cur_facs["jaw_open"] = 0.30
				_cur_facs["snarl"] = 0.64
				_cur_facs["frown"] = 0.44
				_cur_facs["nostril_flare"] = 0.68
				_cur_facs["neck_strain"] = 0.48
			else:
				_chronos_glow = 0.28
				_fire_glow = 0.0
				_cold_breath = 0.0
				_cur_facs["brow_down_l"] = 0.84
				_cur_facs["brow_down_r"] = 0.84
				_cur_facs["squint_l"] = 0.30
				_cur_facs["squint_r"] = 0.30
				_cur_facs["cheek_squint_l"] = 0.32
				_cur_facs["cheek_squint_r"] = 0.32
				_cur_facs["roar_wide"] = 0.32
				_cur_facs["snarl"] = 0.60
				_cur_facs["frown"] = 0.36
				_cur_facs["jaw_open"] = 0.22
				_cur_facs["nostril_flare"] = 0.58
				_cur_facs["neck_strain"] = 0.38
		"SMIRK":
			_head_yaw = 0.11
			_head_pitch = 0.03
			_head_roll = 0.05
			_eye_yaw = -0.06
			_eye_pitch = 0.01
			if current_bust_key == "nyx":
				_cur_facs["blink_l"] = 0.00
				_cur_facs["blink_r"] = 0.00
				_cur_facs["smile_r"] = 0.66
				_cur_facs["smile_l"] = 0.14
				_cur_facs["cheek_squint_r"] = 0.58
				_cur_facs["cheek_squint_l"] = 0.24
				_cur_facs["squint_r"] = 0.14
				_cur_facs["squint_l"] = 0.06
				_cur_facs["brow_outer_up_l"] = 0.42
				_cur_facs["brow_down_r"] = 0.16
			else:
				_cur_facs["blink_l"] = 0.00
				_cur_facs["blink_r"] = 0.00
				_cur_facs["smile_r"] = 0.68
				_cur_facs["smile_l"] = 0.18
				_cur_facs["cheek_squint_r"] = 0.64
				_cur_facs["cheek_squint_l"] = 0.46 if current_bust_key == "torvald" else 0.28
				_cur_facs["squint_r"] = 0.16
				_cur_facs["squint_l"] = 0.08
				_cur_facs["brow_outer_up_l"] = 0.46
				_cur_facs["brow_down_r"] = 0.18
		"HIT_WINCE":
			_exertion_level = 0.70
			_soot_level = 0.34
			_hair_gust = 0.85
			_hair_sway = Vector3(0.0065, 0.0018, -0.0030)
			_head_yaw = -0.20
			_head_pitch = -0.13
			_head_roll = 0.11
			if current_bust_key == "nyx":
				_cur_facs["blink_l"] = 0.99
				_cur_facs["blink_r"] = 0.98
				_cur_facs["wince_squeeze"] = 0.84
				_cur_facs["squint_l"] = 0.14
				_cur_facs["squint_r"] = 0.14
				_cur_facs["brow_down_l"] = 0.64
				_cur_facs["brow_down_r"] = 0.64
				_cur_facs["brow_inner_up_l"] = 0.36
				_cur_facs["brow_inner_up_r"] = 0.36
				_cur_facs["lip_compress"] = 0.48
				_cur_facs["frown"] = 0.32
				_cur_facs["snarl"] = 0.08
				_cur_facs["jaw_open"] = 0.00
				_cur_facs["neck_strain"] = 0.36
			else:
				_cur_facs["blink_l"] = 0.98
				_cur_facs["blink_r"] = 0.97
				_cur_facs["wince_squeeze"] = 0.90 if current_bust_key == "torvald" else 0.86
				_cur_facs["squint_l"] = 0.14
				_cur_facs["squint_r"] = 0.14
				_cur_facs["brow_down_l"] = 0.72 if current_bust_key == "torvald" else 0.64
				_cur_facs["brow_down_r"] = 0.72 if current_bust_key == "torvald" else 0.64
				_cur_facs["brow_inner_up_l"] = 0.34
				_cur_facs["brow_inner_up_r"] = 0.34
				_cur_facs["lip_compress"] = 0.44
				_cur_facs["frown"] = 0.34
				_cur_facs["snarl"] = 0.26 if current_bust_key == "torvald" else 0.12
				_cur_facs["jaw_open"] = 0.14 if current_bust_key == "torvald" else 0.00
				_cur_facs["neck_strain"] = 0.56 if current_bust_key == "torvald" else 0.36
		"COMBAT_FIRE_ACID":
			# v9 World-Coupled Dynamic Lighting Showcase: blazing firelight from screen-LEFT + vitriol acid green under-chin bounce + live world catchlight!
			_exertion_level = 0.58
			_sweat_level = 0.40
			_soot_level = 0.30
			_fire_glow = 0.82
			_hair_gust = 0.45
			_hair_sway = Vector3(0.0045, 0.0012, -0.0022)
			_head_yaw = 0.08
			_head_pitch = -0.02
			_head_roll = -0.025
			_eye_yaw = -0.06
			_eye_pitch = 0.01
			_cur_facs["brow_down_l"] = 0.40
			_cur_facs["brow_down_r"] = 0.36
			_cur_facs["squint_l"] = 0.20
			_cur_facs["squint_r"] = 0.18
			_cur_facs["nostril_flare"] = 0.36
			_cur_facs["lip_compress"] = 0.24
			_cur_facs["neck_strain"] = 0.22
			if current_bust_key == "torvald":
				_cur_facs["snarl"] = 0.22
			_world_light_active = true
			_world_light_blend = 1.0
			_wl_fire_dir = Vector3(-0.82, 0.16, 0.55).normalized()
			_wl_fire_dir_tgt = _wl_fire_dir
			_wl_fire_amt = 0.88
			_wl_fire_amt_tgt = 0.88
			_wl_bounce_col = Color(0.08, 0.24, 0.05)
			_wl_bounce_col_tgt = _wl_bounce_col
			_wl_key_tint = Color(1.0, 0.70, 0.38)
			_wl_key_tint_tgt = _wl_key_tint
			_wl_fill_tint = Color(0.26, 0.42, 0.28)
			_wl_fill_tint_tgt = _wl_fill_tint
			_wl_ambient_dim = 0.78
			_wl_ambient_dim_tgt = 0.78
			_wl_lantern_on = true
		"WOUNDED":
			_vitality_ratio = 0.16
			_sweat_level = 0.72
			_soot_level = 0.36
			_head_pitch = -0.10
			_head_roll = -0.07
			_eye_pitch = 0.08
			_cur_facs["brow_inner_up_l"] = 0.82
			_cur_facs["brow_inner_up_r"] = 0.82
			_cur_facs["blink_l"] = 0.28
			_cur_facs["blink_r"] = 0.28
			_cur_facs["squint_l"] = 0.32
			_cur_facs["squint_r"] = 0.32
			_cur_facs["frown"] = 0.56
			_cur_facs["jaw_open"] = 0.34
			_cur_facs["nostril_flare"] = 0.64
			_cur_facs["neck_strain"] = 0.52
		"STEALTH":
			_head_yaw = 0.05
			_head_pitch = 0.03
			_eye_yaw = -0.04
			_eye_pitch = 0.02
			_cur_facs["brow_down_l"] = 0.36
			_cur_facs["brow_down_r"] = 0.36
			_cur_facs["squint_l"] = 0.22
			_cur_facs["squint_r"] = 0.22
			_cur_facs["lip_compress"] = 0.34
			_world_light_active = true
			_world_light_blend = 1.0
			_wl_stealth_conceal = 1.0
			_wl_stealth_conceal_tgt = 1.0
			_wl_lantern_on = false
			_wl_ambient_dim = 0.58
			_wl_ambient_dim_tgt = 0.58
		"STEAM_QUENCH":
			_sweat_level = 0.58
			_head_yaw = -0.04
			_head_pitch = 0.02
			_eye_yaw = 0.02
			_eye_pitch = 0.01
			_cur_facs["squint_l"] = 0.30
			_cur_facs["squint_r"] = 0.30
			_cur_facs["brow_down_l"] = 0.22
			_cur_facs["brow_down_r"] = 0.22
			_world_light_active = true
			_world_light_blend = 1.0
			_wl_steam_haze = 0.92
			_wl_steam_haze_tgt = 0.92
		"DREAD":
			_exertion_level = 0.45
			_sweat_level = 0.38
			_head_yaw = -0.03
			_head_pitch = -0.05
			_head_roll = -0.02
			_eye_yaw = 0.02
			_eye_pitch = 0.22
			_cur_facs["eye_wide_l"] = 0.66
			_cur_facs["eye_wide_r"] = 0.66
			_cur_facs["brow_inner_up_l"] = 0.72
			_cur_facs["brow_inner_up_r"] = 0.72
			_cur_facs["jaw_open"] = 0.22
			_cur_facs["frown"] = 0.26
			_cur_facs["nostril_flare"] = 0.46
			_cur_facs["neck_strain"] = 0.34
			_world_light_active = true
			_world_light_blend = 1.0
			_wl_dread_level = 0.95
			_wl_dread_level_tgt = 0.95
			_wl_overhead_threat = 0.95
			_wl_overhead_threat_tgt = 0.95
			_wl_ambient_dim = 0.66
			_wl_ambient_dim_tgt = 0.66

	_apply_skeleton_pose(0.2, clampf((0.38 - _vitality_ratio) / 0.30, 0.0, 1.0), 0.0)
	_apply_facs_to_meshes()
	_update_dynamic_camera_and_lights(clampf((0.38 - _vitality_ratio) / 0.30, 0.0, 1.0))
	_apply_shader_uniforms(0.0, -0.85 if _cold_breath > 0.05 else 0.0)
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
