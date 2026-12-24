extends RefCounted
class_name FoundryLightingRig3D

## Kinetic Crucible — Vertical Slice Lighting, Atmosphere, IBL, Probes & Biome Rig
## Extracted from Diorama3DRenderer.gd with strict facade state canonicalization on `d3`.

const Builder = preload("res://scripts/Diorama3DBuilder.gd")

const TILE_SIZE := 48.0
const TILE_3D := 2.0
const SCALE_2D_TO_3D := TILE_3D / TILE_SIZE
const OMNI_POOL_SIZE := 8
const CASCADE_SPARK_SLOTS := 16
const ATMOSPHERE_PRESETS := ["ULTRA", "CINEMATIC", "CRISP", "PERFORMANCE"]
const ACT3_BREATH_DUR := 1.0
const ACT3_BREATH_EXP_ADD := 0.055

var d3: Variant = null
var m: Variant = null
var _act_heat: int = 1
var _base_lights_captured: bool = false
var _base_kl_col: Color = Color(0.76, 0.84, 0.96)
var _base_kl_en: float = 1.06
var _base_fl_col: Color = Color(0.28, 0.34, 0.46)
var _base_fl_en: float = 0.14
var _base_contrast: float = 1.08
var _base_contrast_captured: bool = false

func setup(d3_ref: Node3D, main_ref: Node2D) -> void:
	d3 = d3_ref
	m = main_ref

func build_stage_lights_and_env() -> void:
	if d3 == null or not is_instance_valid(d3):
		return

	# 1. Primary Real-Time Soft Shadow-Casting Key Light (tight 25m ortho frustum = +131% texel density at 0.0ms GPU cost!)
	if d3.key_light == null or not is_instance_valid(d3.key_light):
		var kl := DirectionalLight3D.new()
		kl.name = "KeyLight3D"
		kl.light_color = Color(0.66, 0.78, 0.98)
		kl.light_energy = 1.08
		kl.light_volumetric_fog_energy = 0.42
		kl.rotation_degrees = Vector3(-42.0, 32.0, 0.0)
		kl.shadow_enabled = true
		kl.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		kl.directional_shadow_max_distance = 25.0
		kl.directional_shadow_pancake_size = 18.0
		kl.shadow_bias = 0.016
		kl.shadow_normal_bias = 0.28
		kl.shadow_opacity = 0.80
		kl.shadow_blur = 1.65
		# Keep main shadow-casting key_light on Layer bit 10 so _portrait_bg_cam skips redundant 2048x2048 shadow-map re-renders!
		kl.layers = 1 << 10
		d3.add_child(kl)
		d3.key_light = kl

	# 2. Subterranean Counter-Rim Bounce Light (subtle cool iron rim — never washes out dark shadows!)
	if d3.fill_light == null or not is_instance_valid(d3.fill_light):
		var fl := DirectionalLight3D.new()
		fl.name = "SubterraneanFill3D"
		fl.light_color = Color(0.46, 0.58, 0.84)
		fl.light_energy = 0.14
		fl.light_volumetric_fog_energy = 0.0
		fl.rotation_degrees = Vector3(18.0, -142.0, 0.0)
		fl.shadow_enabled = false
		d3.add_child(fl)
		d3.fill_light = fl

	# 3. Hero's Live [L]-Toggleable Crucible Hip Lantern (tight Diablo IV warm torch pool — zero stadium floodlight wash!)
	if d3.hero_lantern == null or not is_instance_valid(d3.hero_lantern):
		var hl := OmniLight3D.new()
		hl.name = "HeroLantern3D"
		hl.light_color = Color(1.0, 0.62, 0.24)
		hl.light_energy = 3.25
		hl.omni_range = 12.0
		hl.omni_attenuation = 1.48
		hl.light_volumetric_fog_energy = 1.25
		hl.shadow_enabled = false
		d3.add_child(hl)
		d3.hero_lantern = hl

	# 4. Dedicated Cool Sapphire / Steel-Silver Hero Rim Kicker (30r-4: B > R + 0.15!)
	if d3.hero_rim_light == null or not is_instance_valid(d3.hero_rim_light):
		var hr := OmniLight3D.new()
		hr.name = "HeroRimKicker3D"
		hr.light_color = Color(0.56, 0.80, 1.0)
		hr.light_energy = 2.45
		hr.omni_range = 5.2
		hr.omni_attenuation = 1.30
		hr.light_volumetric_fog_energy = 0.0
		hr.shadow_enabled = false
		d3.add_child(hr)
		d3.hero_rim_light = hr

	# 5. Pooled Dynamic 3D OmniLight3Ds (nearest 8 visible lit braziers, sconces, fires & spell flashes — smooth 0.18s lerp!)
	if d3._omni_pool.is_empty():
		d3._omni_pool_state.clear()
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
			d3.add_child(ol)
			d3._omni_pool.append(ol)
			d3._omni_pool_state.append({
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

	# 6. Single Cached Floor ReflectionProbe (UPDATE_ONCE -> 0.00 ms/frame after floor bake; excludes Layer bit 1 player/reticles!)
	if d3._reflection_probe == null or not is_instance_valid(d3._reflection_probe):
		var rp := ReflectionProbe.new()
		rp.name = "FloorReflectionProbe3D"
		rp.update_mode = ReflectionProbe.UPDATE_ONCE
		rp.box_projection = true
		rp.interior = true
		rp.intensity = 0.36
		rp.max_distance = 0.0
		rp.cull_mask = 1048575 & ~(1 << 1)
		rp.position = Vector3(44.0, 4.0, 28.0)
		rp.size = Vector3(96.0, 20.0, 64.0)
		d3.add_child(rp)
		d3._reflection_probe = rp

	# 7. Localized Foundry UPDATE_ONCE probes (0.00 ms/frame after bake; cold aqueduct vs moonlit overlook!)
	if d3._foundry_aqueduct_probe == null or not is_instance_valid(d3._foundry_aqueduct_probe):
		var aq := ReflectionProbe.new()
		aq.name = "FoundryAqueductProbe3D"
		aq.update_mode = ReflectionProbe.UPDATE_ONCE
		aq.box_projection = true
		aq.interior = true
		aq.intensity = 0.44
		aq.max_distance = 0.0
		aq.cull_mask = 1048575 & ~(1 << 1)
		aq.visible = false
		d3.add_child(aq)
		d3._foundry_aqueduct_probe = aq

	if d3._foundry_overlook_probe == null or not is_instance_valid(d3._foundry_overlook_probe):
		var ov := ReflectionProbe.new()
		ov.name = "FoundryOverlookProbe3D"
		ov.update_mode = ReflectionProbe.UPDATE_ONCE
		ov.box_projection = true
		ov.interior = false
		ov.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
		ov.intensity = 0.42
		ov.max_distance = 0.0
		ov.cull_mask = 1048575 & ~(1 << 1)
		ov.visible = false
		d3.add_child(ov)
		d3._foundry_overlook_probe = ov

	if m != null and is_instance_valid(m):
		var we := m.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we != null and we.environment != null:
			d3._env_3d = we.environment

func get_atmosphere_preset() -> String:
	if d3 != null and is_instance_valid(d3):
		return str(d3.atmosphere_preset)
	return "CINEMATIC"

func set_atmosphere_preset(preset_name: String) -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	var chosen: String = preset_name
	if chosen not in ATMOSPHERE_PRESETS:
		chosen = "CINEMATIC"
	d3.atmosphere_preset = chosen
	sync_world_visual_uniforms(0.0)
	sync_vignette_static_uniforms()
	if d3.has_method("_update_fore_frame_visibility"):
		d3.call("_update_fore_frame_visibility")
	_sync_portrait_backdrop_preset()
	d3._heat_shimmer_last_mask = -1
	if d3.has_method("_sync_heat_shimmer_visibility"):
		d3.call("_sync_heat_shimmer_visibility")
	if d3.has_method("_sync_overlook_banner_visibility"):
		d3.call("_sync_overlook_banner_visibility")
	var outer_siege: Variant = d3.get("_outer_siege")
	if outer_siege != null and is_instance_valid(outer_siege) and outer_siege.has_method("set_quality_flags"):
		var rm_f: bool = bool(m.get("reduced_motion_enabled")) if (m != null and is_instance_valid(m)) else false
		outer_siege.call("set_quality_flags", chosen == "PERFORMANCE", rm_f)
	if bool(d3.active):
		configure_world_environment(true)
	else:
		_sync_omni_shadow_casters(false)
	_sync_godray_ultra_atten()

func cycle_atmosphere_preset() -> String:
	var cur: String = get_atmosphere_preset()
	var idx: int = ATMOSPHERE_PRESETS.find(cur)
	var next_p: String = ATMOSPHERE_PRESETS[(idx + 1) % ATMOSPHERE_PRESETS.size()]
	set_atmosphere_preset(next_p)
	return next_p

func configure_world_environment(use_3d: bool = true) -> void:
	if m == null or not is_instance_valid(m) or d3 == null or not is_instance_valid(d3):
		return
	var we := m.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we == null or we.environment == null:
		return
	var env: Environment = we.environment
	d3._env_3d = env
	# Preserve Hard Invariant: AgX filmic-grade HDR tonemapper + HDR glow always active!
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	var vp: Viewport = d3.get_viewport() if d3.is_inside_tree() else null
	var preset: String = str(d3.atmosphere_preset)
	if use_3d:
		if d3._shared_sky == null or d3._shared_sky_mat == null:
			var sky := Sky.new()
			sky.process_mode = Sky.PROCESS_MODE_QUALITY
			var sky_mat: Material = null
			if ResourceLoader.exists("res://shaders/diorama_3d_ibl_sky.gdshader"):
				var sm_ibl := ShaderMaterial.new()
				sm_ibl.shader = load("res://shaders/diorama_3d_ibl_sky.gdshader") as Shader
				sky_mat = sm_ibl
			elif ResourceLoader.exists("res://art/env/cathedral_hdri_1k.hdr"):
				var pmat := PanoramaSkyMaterial.new()
				pmat.panorama = load("res://art/env/cathedral_hdri_1k.hdr") as Texture2D
				pmat.energy_multiplier = 0.44
				sky_mat = pmat
			else:
				sky_mat = ProceduralSkyMaterial.new()
			sky.sky_material = sky_mat
			d3._shared_sky = sky
			d3._shared_sky_mat = sky_mat
		var b_amb: Color = m.current_biome.get("ambient", Color(0.46, 0.50, 0.62)) if not m.current_biome.is_empty() else Color(0.46, 0.50, 0.62)
		var b_mist: Color = m.current_biome.get("mist", Color(0.36, 0.48, 0.68)) if not m.current_biome.is_empty() else Color(0.36, 0.48, 0.68)
		var b_glow: Color = m.current_abyss_glow if (m.get("current_abyss_glow") is Color) else (m.current_biome.get("abyss_glow_tint", Color(0.10, 0.36, 0.48)) if not m.current_biome.is_empty() else Color(0.10, 0.36, 0.48))
		var chap: int = _current_chapter()

		if d3._shared_sky_mat is ShaderMaterial:
			var ibl := d3._shared_sky_mat as ShaderMaterial
			var kl: DirectionalLight3D = d3.key_light
			var kd_sky: Vector3 = kl.global_basis.z.normalized() if (kl != null and is_instance_valid(kl) and kl.is_inside_tree()) else Vector3(0.45, 0.72, 0.52).normalized()
			var kc_sky: Color = kl.light_color if (kl != null and is_instance_valid(kl)) else Color(0.76, 0.86, 1.0)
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
		elif d3._shared_sky_mat is ProceduralSkyMaterial:
			var psm := d3._shared_sky_mat as ProceduralSkyMaterial
			psm.sky_top_color = Color(b_amb.r * 0.08, b_amb.g * 0.10, b_amb.b * 0.18)
			psm.sky_horizon_color = Color(b_amb.r * 0.16, b_amb.g * 0.18, b_amb.b * 0.28)
			psm.ground_horizon_color = Color(b_glow.r * 0.34, b_glow.g * 0.28, b_glow.b * 0.32)
			psm.ground_bottom_color = Color(0.012, 0.015, 0.028)
			env.background_mode = Environment.BG_SKY
		else:
			env.background_mode = Environment.BG_COLOR
			env.background_color = Color(b_amb.r * 0.05, b_amb.g * 0.06, b_amb.b * 0.11)
		env.sky = d3._shared_sky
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
		var is_ultra: bool = (preset == "ULTRA")
		env.fog_enabled = true
		env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		env.fog_light_color = Color(b_mist.r * 0.16, b_mist.g * 0.19, b_mist.b * 0.30)
		env.fog_density = 0.006 if (preset == "CINEMATIC" or is_ultra) else 0.011
		env.fog_height = 1.35 if chap >= 5 else -0.55
		env.fog_height_density = 0.26 if chap >= 5 else 0.36
		env.fog_sky_affect = 0.50

		# Forward+ Real-Time Half-Res SSAO (0.0 detail on Iris Xe tiers; 0.35 + SSIL + SSR unlocked on Desktop ULTRA!)
		var use_ssao: bool = (preset != "PERFORMANCE")
		env.ssao_enabled = use_ssao
		env.ssao_radius = 1.25 if is_ultra else 1.20
		env.ssao_intensity = 1.72 if is_ultra else 1.65
		env.ssao_power = 1.48 if is_ultra else 1.45
		env.ssao_detail = 0.35 if is_ultra else 0.0
		env.ssao_light_affect = 0.24

		env.ssil_enabled = is_ultra
		if is_ultra:
			env.ssil_radius = 3.2
			env.ssil_intensity = 0.55
			env.ssil_sharpness = 0.85
			env.ssil_normal_rejection = 1.0
		env.ssr_enabled = is_ultra
		if is_ultra:
			env.ssr_max_steps = 48
			env.ssr_fade_in = 0.15
			env.ssr_fade_out = 2.0
			env.ssr_depth_tolerance = 0.25

		# Forward+ Volumetric Fog (Ch. V-VI smoky ember-lit anisotropy=0.76; full-density in ULTRA!)
		var use_vfog: bool = (preset == "CINEMATIC" or is_ultra)
		env.volumetric_fog_enabled = use_vfog
		env.volumetric_fog_density = (0.016 if chap >= 5 else (0.018 if chap in [2, 3] else 0.016)) if is_ultra else (0.013 if chap >= 5 else (0.016 if chap in [2, 3] else 0.014))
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
		var base_contrast: float = 1.08 if chap >= 5 else (1.03 if chap_lut != null else 1.06)
		var resolved_contrast: float = (base_contrast + 0.02) if is_ultra else base_contrast
		env.adjustment_contrast = resolved_contrast
		env.adjustment_saturation = 0.88 if chap_lut != null else 0.90
		env.adjustment_color_correction = chap_lut
		_base_contrast = resolved_contrast
		_base_contrast_captured = true

		# Dual-tier Viewport: Iris Xe safe (atlas=0, lod=3.5) on CINEMATIC/CRISP/PERFORMANCE; 4096 atlas + 0.65 LOD on ULTRA!
		var use_taa: bool = bool(d3._cinematic_use_taa)
		if vp != null:
			vp.positional_shadow_atlas_size = 4096 if is_ultra else 0
			vp.mesh_lod_threshold = 0.65 if is_ultra else 3.5
			if preset == "CINEMATIC" or is_ultra:
				vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				vp.scaling_3d_scale = 1.0
				vp.use_taa = use_taa
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if use_taa else Viewport.SCREEN_SPACE_AA_FXAA
			elif preset == "CRISP":
				vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				vp.scaling_3d_scale = 1.0
				vp.use_taa = false
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			else:
				vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				vp.scaling_3d_scale = 1.0
				vp.use_taa = false
				vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		_sync_godray_ultra_atten()
		sync_vignette_static_uniforms()
		if is_ultra and m != null and is_instance_valid(m):
			d3._light_sort_accum = 99.0
			update_lights_3d(0.0)
		_sync_omni_shadow_casters(is_ultra)
		d3._living_env_base_fog_col = env.fog_light_color
		d3._living_env_base_vfog_em = env.volumetric_fog_emission
		d3._living_env_base_vfog_en = env.volumetric_fog_emission_energy
		d3._living_env_base_amb_col = env.ambient_light_color
		d3._living_env_base_exp = env.tonemap_exposure
		d3._living_env_base_valid = true
		d3._living_env_mood_applied = false
		d3._fp_env_base_fog_density = env.fog_density
		d3._fp_env_base_fog_height = env.fog_height
		d3._fp_env_base_fog_h_density = env.fog_height_density
		d3._fp_env_base_fog_sky_affect = env.fog_sky_affect
		d3._fp_env_base_vfog_density = env.volumetric_fog_density
		d3._fp_env_base_vfog_albedo = env.volumetric_fog_albedo
		d3._fp_env_base_hero_vfog_en = d3.hero_lantern.light_volumetric_fog_energy if (d3.hero_lantern != null and is_instance_valid(d3.hero_lantern)) else 1.25
		d3._fp_env_base_ssao_detail = env.ssao_detail
		d3._fp_env_base_ssao_radius = env.ssao_radius
		d3._fp_env_base_valid = true
		d3._last_fp_vis_ots = -1.0
		d3._last_fp_vis_blend = -1.0
		if int(d3._living_act_idx) != 1 or float(d3._living_act_blend_2) > 0.001 or float(d3._living_act_blend_3) > 0.001 or float(d3._act3_breath_t) > 0.0:
			apply_living_env_mood(0.0)
	else:
		_act_heat = 1
		d3._living_env_base_valid = false
		d3._living_env_mood_applied = false
		_apply_act_heat_lights_and_contrast(env, 0.0, 0.0)
		d3._fp_env_base_valid = false
		d3._last_fp_vis_ots = -1.0
		d3._last_fp_vis_blend = -1.0
		env.background_mode = Environment.BG_CANVAS
		env.sky = null
		env.adjustment_color_correction = null
		env.fog_enabled = false
		env.ssao_enabled = false
		env.ssao_detail = 0.0
		env.ssil_enabled = false
		env.ssr_enabled = false
		env.volumetric_fog_enabled = false
		env.tonemap_exposure = 1.04
		if vp != null:
			vp.positional_shadow_atlas_size = 0
			vp.mesh_lod_threshold = 1.0
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 1.0
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		_sync_omni_shadow_casters(false)

func apply_4tone_godray_materials() -> void:
	if m == null or not is_instance_valid(m) or d3 == null or not is_instance_valid(d3):
		return
	var chap_g: int = _current_chapter()
	if chap_g < 5:
		return
	var cl_col_map: Dictionary = {}
	for cl_item in m.clerestory_nodes:
		if cl_item.has("pos"):
			cl_col_map[cl_item["pos"] as Vector2i] = cl_item.get("color", Color(1.0, 0.72, 0.42, 0.25)) as Color
	var hot_pts: Array[Vector2i] = []
	var ldata: Dictionary = d3._level_data
	for bf_g in ldata.get("blast_furnaces", []):
		if bf_g is Dictionary and bf_g.has("pos"):
			hot_pts.append(bf_g["pos"] as Vector2i)
	for cb_g in ldata.get("casting_beds", []):
		if cb_g is Dictionary and cb_g.has("pos"):
			hot_pts.append(cb_g["pos"] as Vector2i)
	var mats: Dictionary = d3._mats
	var amethyst_mat: Material = mats.get("godray_amethyst") as Material
	var cat_d: Dictionary = d3._cat_data
	var amethyst_rooms_v: Variant = cat_d.get("amethyst_rooms", [])
	var amethyst_rooms: Array = (amethyst_rooms_v as Array) if (amethyst_rooms_v is Array) else []
	for gr_i in ldata.get("godray_nodes", []):
		if not (gr_i is Dictionary):
			continue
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
		var chosen: Material = mats.get("godray") as Material
		if rcol.b >= rcol.r + 0.08 and rcol.g >= 0.72 and mats.has("godray_cool"):
			chosen = mats["godray_cool"] as Material
		elif ((rcol.b > rcol.r + 0.02) or (ev_g >= 4 and rcol.r < 0.98)) and mats.has("godray_slate"):
			chosen = mats["godray_slate"] as Material
		else:
			var is_crimson: bool = (rcol.r >= 0.88 and rcol.g <= 0.62)
			if not is_crimson:
				var near_exit: bool = (m.stairs_pos.x >= 0 and (absi(gp.x - m.stairs_pos.x) + absi(gp.y - m.stairs_pos.y)) <= 6)
				if not near_exit:
					for hp_g in hot_pts:
						if absi(gp.x - hp_g.x) + absi(gp.y - hp_g.y) <= 5:
							is_crimson = true
							break
			if is_crimson and mats.has("godray_crimson"):
				chosen = mats["godray_crimson"] as Material
		if chosen != null:
			gn_mi.material_override = chosen
	_sync_godray_ultra_atten()

func apply_biome(biome: Dictionary) -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	_act_heat = 1
	d3._living_act_idx = 1
	d3._living_act_blend_2 = 0.0
	d3._living_act_blend_3 = 0.0
	d3._living_env_mood_applied = false
	var st_c: Color = biome.get("stone_tint", Color(0.94, 0.96, 1.04))
	var ms_c: Color = biome.get("moss_tint", Color(0.18, 0.36, 0.24))
	var ms_a: float = float(biome.get("moss_amount", 0.36))
	var wet_s: float = float(biome.get("wet_sheen", 0.16))
	var ab_mist: Color = biome.get("mist", Color(0.14, 0.28, 0.42))
	var ab_glow: Color = m.current_abyss_glow if (m != null and is_instance_valid(m) and m.get("current_abyss_glow") is Color) else biome.get("abyss_glow_tint", Color(0.10, 0.40, 0.52))
	var cl_c: Color = biome.get("clerestory_tint", Color(0.84, 0.90, 1.0, 0.26))
	var mote_c: Color = biome.get("mote_color", Color(0.95, 0.85, 0.65, 0.55))

	var chap: int = int(biome.get("chapter", 0))
	if chap <= 0 and m != null and is_instance_valid(m):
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

	var mats: Dictionary = d3._mats
	var m_carp: ShaderMaterial = mats.get("carpet_royal") as ShaderMaterial
	var m_oak: ShaderMaterial = mats.get("wood_oak") as ShaderMaterial
	var m_wcap_b: ShaderMaterial = mats.get("wall_cap") as ShaderMaterial
	var m_trim_st: ShaderMaterial = mats.get("trim_stone") as ShaderMaterial
	if m_carp != null:
		m_carp.set_shader_parameter("biome_tint", Vector3(lerpf(1.0, st_c.r, 0.35), lerpf(1.0, st_c.g, 0.35), lerpf(1.0, st_c.b, 0.35)))
	for fk_b in ["fractured_floor", "fractured_floor_high"]:
		var m_fr: ShaderMaterial = mats.get(fk_b) as ShaderMaterial
		if m_fr != null:
			m_fr.set_shader_parameter("biome_tint", Vector3(st_c.r, st_c.g, st_c.b))
	for sm in d3._world_shader_mats:
		if sm == null:
			continue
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

	if mats.has("abyss"):
		var am: ShaderMaterial = mats["abyss"] as ShaderMaterial
		if am != null:
			var ab_glow_m: float = 1.48 if chap >= 5 else 1.25
			am.set_shader_parameter("abyss_mist", Vector3(ab_mist.r * 0.48, ab_mist.g * 0.48, ab_mist.b * 0.58))
			am.set_shader_parameter("abyss_glow", Vector3(ab_glow.r * ab_glow_m, ab_glow.g * ab_glow_m, ab_glow.b * ab_glow_m))
			am.set_shader_parameter("foundry_mode", f_mode)

	if mats.has("chasm_mist"):
		var cm: ShaderMaterial = mats["chasm_mist"] as ShaderMaterial
		if cm != null:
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

	if mats.has("godray"):
		var gm: ShaderMaterial = mats["godray"] as ShaderMaterial
		if gm != null:
			if chap >= 5:
				gm.set_shader_parameter("ray_color", Color(1.0, 0.72, 0.42, 0.16))
				gm.set_shader_parameter("ray_intensity", 0.94)
			else:
				gm.set_shader_parameter("ray_color", Color(cl_c.r, cl_c.g, cl_c.b, clampf(cl_c.a * 0.62, 0.10, 0.18)))
				gm.set_shader_parameter("ray_intensity", 0.78)
	if mats.has("godray_cool"):
		var gmc: ShaderMaterial = mats["godray_cool"] as ShaderMaterial
		if gmc != null:
			gmc.set_shader_parameter("ray_color", Color(0.50, 0.80, 1.0, 0.18))
			gmc.set_shader_parameter("ray_intensity", 0.92 if chap >= 5 else 0.78)
	if mats.has("godray_crimson"):
		var gmcr: ShaderMaterial = mats["godray_crimson"] as ShaderMaterial
		if gmcr != null:
			gmcr.set_shader_parameter("ray_color", Color(1.0, 0.44, 0.34, 0.16))
			gmcr.set_shader_parameter("ray_intensity", 0.88 if chap >= 5 else 0.78)
	if mats.has("godray_slate"):
		var gmsl: ShaderMaterial = mats["godray_slate"] as ShaderMaterial
		if gmsl != null:
			gmsl.set_shader_parameter("ray_color", Color(0.46, 0.68, 0.94, 0.19))
			gmsl.set_shader_parameter("ray_intensity", 0.90 if chap >= 5 else 0.78)
	if mats.has("godray_amethyst"):
		var gmam: ShaderMaterial = mats["godray_amethyst"] as ShaderMaterial
		if gmam != null:
			gmam.set_shader_parameter("ray_color", Color(0.56, 0.64, 0.88, 0.14))
			gmam.set_shader_parameter("ray_intensity", 0.72)
			gmam.set_shader_parameter("depth_softness", 1.35)

	if mats.has("grate_glow"):
		var ggm: ShaderMaterial = mats["grate_glow"] as ShaderMaterial
		if ggm != null:
			ggm.set_shader_parameter("pit_glow_color", Vector3(ab_glow.r * 1.15, ab_glow.g * 1.15, ab_glow.b * 1.25))
			ggm.set_shader_parameter("ember_mix", 0.78 if chap in [2, 5, 6] else 0.16)
	if mats.has("iron") and mats["iron"] is ShaderMaterial:
		var m_ir := mats["iron"] as ShaderMaterial
		m_ir.set_shader_parameter("foundry_mode", f_mode)
		m_ir.set_shader_parameter("base_tint", Color(0.18, 0.19, 0.22) if chap >= 5 else Color(0.22, 0.24, 0.28))
		m_ir.set_shader_parameter("soot_tint", Color(0.036, 0.032, 0.034) if chap >= 5 else Color(0.060, 0.068, 0.078))
		m_ir.set_shader_parameter("edge_tint", Color(0.46, 0.44, 0.42) if chap >= 5 else Color(0.56, 0.60, 0.68))
		m_ir.set_shader_parameter("roughness_base", 0.58 if chap >= 5 else 0.36)
		m_ir.set_shader_parameter("metallic_val", 0.60 if chap >= 5 else 0.88)
	if mats.has("brass") and mats["brass"] is ShaderMaterial:
		var m_br := mats["brass"] as ShaderMaterial
		m_br.set_shader_parameter("foundry_mode", f_mode)
		m_br.set_shader_parameter("base_tint", Color(0.38, 0.28, 0.14) if chap >= 5 else Color(0.52, 0.40, 0.21))
		m_br.set_shader_parameter("soot_tint", Color(0.048, 0.036, 0.030) if chap >= 5 else Color(0.080, 0.068, 0.055))
		m_br.set_shader_parameter("edge_tint", Color(0.72, 0.58, 0.32) if chap >= 5 else Color(0.86, 0.74, 0.48))
		m_br.set_shader_parameter("roughness_base", 0.50 if chap >= 5 else 0.34)
		m_br.set_shader_parameter("metallic_val", 0.68 if chap >= 5 else 0.82)

	if mats.has("mote") and mats["mote"] is StandardMaterial3D:
		var mote_mat := mats["mote"] as StandardMaterial3D
		if chap >= 5:
			mote_mat.albedo_color = Color(1.90, 0.74, 0.18, 0.90)
		else:
			var hdr_boost: float = 1.45 if chap == 2 else 1.15
			mote_mat.albedo_color = Color(mote_c.r * hdr_boost, mote_c.g * hdr_boost, mote_c.b * hdr_boost, clampf(mote_c.a * 1.15, 0.40, 0.88))
	_refresh_mote_instance_colors(chap)
	sync_chapter_pbr_textures(chap)

	# Tune Directional Key & Counter-Rim Fill lights (gi_tex carries localized warm forge bounce; retire unshadowed orange wash!)
	var kl: DirectionalLight3D = d3.key_light
	var fl: DirectionalLight3D = d3.fill_light
	if kl != null and is_instance_valid(kl) and fl != null and is_instance_valid(fl):
		match chap:
			2: # Ember Crypts: warm smoky skylight + subtle counter-fill
				kl.light_color = Color(1.0, 0.82, 0.68)
				kl.light_energy = 1.02
				fl.light_color = Color(0.55, 0.34, 0.24)
				fl.light_energy = 0.16
			5, 6: # Obsidian Foundry & Crucible Sanctum: cool smoky skylight + restrained iron silhouette fill (kills orange chain wash!)
				kl.light_color = Color(0.76, 0.84, 0.96)
				kl.light_energy = 1.06
				fl.light_color = Color(0.28, 0.34, 0.46)
				fl.light_energy = 0.14
			3: # Flooded Cisterns: crisp moonlit cyan-blue skylight + subtle teal silhouette fill
				kl.light_color = Color(0.72, 0.90, 1.0)
				kl.light_energy = 1.08
				fl.light_color = Color(0.18, 0.44, 0.56)
				fl.light_energy = 0.16
			4: # Mirror Catacombs: regal twilight indigo moonlight + subtle violet silhouette fill
				kl.light_color = Color(0.82, 0.80, 1.0)
				kl.light_energy = 1.06
				fl.light_color = Color(0.36, 0.28, 0.62)
				fl.light_energy = 0.16
			_: # Sunken Undercroft / Abbey: crisp cool cathedral moonlight + subtle cool counter-rim
				kl.light_color = Color(0.76, 0.86, 1.0)
				kl.light_energy = 1.12
				fl.light_color = Color(0.42, 0.46, 0.58)
				fl.light_energy = 0.14

	if kl != null and is_instance_valid(kl):
		if fl != null and is_instance_valid(fl):
			_base_kl_col = kl.light_color
			_base_kl_en = kl.light_energy
			_base_fl_col = fl.light_color
			_base_fl_en = fl.light_energy
			_base_lights_captured = true
		var kc_g: Color = kl.light_color
		var smoke_moon := Color(lerpf(0.54, kc_g.r * 0.72, 0.24), lerpf(0.64, kc_g.g * 0.76, 0.24), lerpf(0.80, kc_g.b * 0.86, 0.24))
		var steam_moon := Color(lerpf(0.84, kc_g.r * 0.94, 0.20), lerpf(0.92, kc_g.g * 0.96, 0.20), lerpf(1.0, kc_g.b, 0.20))
		for gk_s in ["gas_smoke", "gas_smoke_puff"]:
			if mats.has(gk_s) and mats[gk_s] is ShaderMaterial:
				(mats[gk_s] as ShaderMaterial).set_shader_parameter("moonlight_color", smoke_moon)
		for gk_t in ["gas_steam", "gas_steam_puff", "waterfall_mist"]:
			if mats.has(gk_t) and mats[gk_t] is ShaderMaterial:
				(mats[gk_t] as ShaderMaterial).set_shader_parameter("moonlight_color", steam_moon)

	sync_world_visual_uniforms(0.0, chap)
	if bool(d3.active):
		configure_world_environment(true)
	else:
		_sync_omni_shadow_casters(false)
		_sync_godray_ultra_atten()

func sync_chapter_pbr_textures(chapter_idx: int) -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	var want_ch5_wf: bool = (chapter_idx == 5)
	var want_foundry_rock: bool = (chapter_idx >= 5)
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
	var mats: Dictionary = d3._mats
	var was_bound: bool = bool(d3._foundry_pbr_bound)
	if has_fw or has_ff or has_frs:
		if has_fw:
			var has_fdn: bool = _asset_exists("res://art/pbr3d/foundry_stone_detail_normal.png")
			var fdn_tex: Texture2D = _load_pbr_tex("res://art/pbr3d/foundry_stone_detail_normal.png", false) if has_fdn else null
			for wk in ["wall_cathedral", "trim_stone", "wall_cap"]:
				var wm: ShaderMaterial = mats.get(wk) as ShaderMaterial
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
		elif was_bound and not want_ch5_wf:
			for wk_r in ["wall_cathedral", "trim_stone", "wall_cap"]:
				var wm_r: ShaderMaterial = mats.get(wk_r) as ShaderMaterial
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
				var fm: ShaderMaterial = mats.get(fk) as ShaderMaterial
				if fm != null:
					fm.set_shader_parameter("albedo_tex", _load_pbr_tex("res://art/pbr3d/foundry_floor_albedo.png", true))
					fm.set_shader_parameter("normal_tex", _load_pbr_tex("res://art/pbr3d/foundry_floor_normal.png", false))
					fm.set_shader_parameter("orm_tex", _load_pbr_tex("res://art/pbr3d/foundry_floor_orm.png", false))
		elif was_bound and not want_ch5_wf:
			for fk_r in ["floor_mid", "floor_high", "floor_sunken", "fractured_floor", "fractured_floor_high"]:
				var fm_r: ShaderMaterial = mats.get(fk_r) as ShaderMaterial
				if fm_r != null:
					var bnf: String = str(restore_map[fk_r])
					fm_r.set_shader_parameter("albedo_tex", _load_pbr_tex("res://art/pbr3d/%s_albedo.png" % bnf, true))
					fm_r.set_shader_parameter("normal_tex", _load_pbr_tex("res://art/pbr3d/%s_normal.png" % bnf, false))
					fm_r.set_shader_parameter("orm_tex", _load_pbr_tex("res://art/pbr3d/%s_orm.png" % bnf, false))
		if has_frs:
			var cbm: ShaderMaterial = mats.get("cliff_basalt") as ShaderMaterial
			if cbm != null:
				cbm.set_shader_parameter("albedo_tex", _load_pbr_tex("res://art/pbr3d/foundry_rock_skirt_albedo.png", true))
				cbm.set_shader_parameter("normal_tex", _load_pbr_tex("res://art/pbr3d/foundry_rock_skirt_normal.png", false))
				cbm.set_shader_parameter("orm_tex", _load_pbr_tex("res://art/pbr3d/foundry_rock_skirt_orm.png", false))
		d3._foundry_pbr_bound = true
		return
	if was_bound:
		for mk in restore_map.keys():
			var sm: ShaderMaterial = mats.get(mk) as ShaderMaterial
			if sm != null:
				var bn: String = str(restore_map[mk])
				sm.set_shader_parameter("albedo_tex", _load_pbr_tex("res://art/pbr3d/%s_albedo.png" % bn, true))
				sm.set_shader_parameter("normal_tex", _load_pbr_tex("res://art/pbr3d/%s_normal.png" % bn, false))
				sm.set_shader_parameter("orm_tex", _load_pbr_tex("res://art/pbr3d/%s_orm.png" % bn, false))
				if mk in ["wall_cathedral", "trim_stone"]:
					sm.set_shader_parameter("detail_normal_tex", null)
					sm.set_shader_parameter("has_detail_normal", false)
		d3._foundry_pbr_bound = false

func sync_world_visual_uniforms(_delta: float = 0.0, chap_override: int = -1) -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	var chap: int = chap_override if chap_override > 0 else _current_chapter()
	var gi_tex: Texture2D = _get_gi_texture()
	var hist_tex: Texture2D = _get_history_texture()
	var gobo_tex: Texture2D = _get_gobo_tex()
	var preset: String = str(d3.atmosphere_preset)
	var is_perf: bool = (preset == "PERFORMANCE")
	var micro_str: float = 0.48 if preset == "ULTRA" else (0.42 if preset == "CINEMATIC" else (0.28 if preset == "CRISP" else 0.0))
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

	var mats: Dictionary = d3._mats
	var m_wcap: ShaderMaterial = mats.get("wall_cap") as ShaderMaterial
	var map_sz_3d := Vector2(float(maxi(1, int(d3._fov_w))) * TILE_3D, float(maxi(1, int(d3._fov_h))) * TILE_3D)
	var is_foundry: bool = (chap >= 5) if chap_override > 0 else (
		chap >= 5 or (m != null and is_instance_valid(m) and m.has_method("is_foundry_chapter") and bool(m.call("is_foundry_chapter")))
	)
	var gi_world_str: float = 1.15 if is_foundry else 1.0
	var caust_str: float = 0.92 if (is_foundry and not is_perf) else 0.0
	var gantry_str: float = 0.52 if is_foundry else 0.0
	var g0: Vector4 = (d3._cat_gantry_0 as Vector4) if is_foundry else Vector4.ZERO
	var g1: Vector4 = (d3._cat_gantry_1 as Vector4) if is_foundry else Vector4.ZERO
	for sm in d3._world_shader_mats:
		if sm == null:
			continue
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

	var cat_d: Dictionary = d3._cat_data
	var va_v: Variant = cat_d.get("vault_arch_mats")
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

	var pc_v: Variant = cat_d.get("parallax_chains_mmi")
	if is_instance_valid(pc_v) and pc_v is Node3D:
		(pc_v as Node3D).visible = not is_perf
	var lroot: Variant = d3.level_root
	if lroot != null and is_instance_valid(lroot):
		var smk_v := (lroot as Node).get_node_or_null("AbyssBackdrop3D/FoundryAbyssSmokeStrataMI") as Node3D
		if smk_v != null:
			smk_v.visible = not is_perf
	var m_abyss_u: ShaderMaterial = mats.get("abyss") as ShaderMaterial
	if m_abyss_u != null:
		m_abyss_u.set_shader_parameter("low_quality", is_perf)

	var m_peri_u: ShaderMaterial = mats.get("_fmat_fp_perimeter_wall") as ShaderMaterial
	if m_peri_u != null and is_instance_valid(m_peri_u):
		m_peri_u.set_shader_parameter("map_size_3d", map_sz_3d)
		m_peri_u.set_shader_parameter("fov_tex", d3._fov_tex)
		if gi_tex != null:
			m_peri_u.set_shader_parameter("gi_tex", gi_tex)
			m_peri_u.set_shader_parameter("gi_strength", 0.24)
		else:
			m_peri_u.set_shader_parameter("gi_tex", null)
			m_peri_u.set_shader_parameter("gi_strength", 0.0)
		m_peri_u.set_shader_parameter("bellows_pulse", float(d3._bellows_pulse))
		m_peri_u.set_shader_parameter("pan_reveal", 1.0)
		m_peri_u.set_shader_parameter("cutaway_enabled", 0.0)
		if gobo_tex != null:
			m_peri_u.set_shader_parameter("gobo_tex", gobo_tex)
		if hist_tex != null:
			m_peri_u.set_shader_parameter("history_tex", hist_tex)

	var m_water: ShaderMaterial = mats.get("water") as ShaderMaterial
	if m_water != null:
		m_water.set_shader_parameter("map_size_3d", map_sz_3d)
		if gi_tex != null:
			m_water.set_shader_parameter("gi_tex", gi_tex)
			m_water.set_shader_parameter("gi_strength", 0.90)
		else:
			m_water.set_shader_parameter("gi_strength", 0.0)
	var m_water_e_u: ShaderMaterial = mats.get("water_electrified") as ShaderMaterial
	if m_water_e_u != null:
		m_water_e_u.set_shader_parameter("map_size_3d", map_sz_3d)

	var m_ideck: Variant = mats.get("iron_deck_plate")
	if m_ideck is ShaderMaterial and is_instance_valid(m_ideck):
		var sm_id := m_ideck as ShaderMaterial
		sm_id.set_shader_parameter("map_size_3d", map_sz_3d)
		if gi_tex != null:
			sm_id.set_shader_parameter("gi_tex", gi_tex)
			sm_id.set_shader_parameter("gi_strength", 0.95)
		else:
			sm_id.set_shader_parameter("gi_tex", null)
			sm_id.set_shader_parameter("gi_strength", 0.0)
		if hist_tex != null:
			sm_id.set_shader_parameter("history_tex", hist_tex)
			sm_id.set_shader_parameter("history_strength", 0.85)
		else:
			sm_id.set_shader_parameter("history_tex", null)
			sm_id.set_shader_parameter("history_strength", 0.0)
		var nlut_id: Texture2D = d3.call("_get_noise_lut") as Texture2D if d3.has_method("_get_noise_lut") else null
		if nlut_id != null:
			sm_id.set_shader_parameter("noise_lut", nlut_id)
	_sync_godray_ultra_atten()

func get_foundry_act_heat() -> int:
	return _act_heat

func set_foundry_act_heat(act_num: int) -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	var clamped: int = clampi(act_num, 1, 3)
	if not bool(d3._living_is_foundry) and _current_chapter() < 5:
		clamped = 1
	_act_heat = clamped
	set_foundry_act(clamped, 0.0, true)

func set_foundry_act(act_idx: int, delta: float = 0.0, immediate: bool = false) -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	var clamped: int = clampi(act_idx, 1, 3)
	if not bool(d3._living_is_foundry) and _current_chapter() < 5:
		clamped = 1
	_act_heat = clamped
	d3._living_act_idx = clamped
	apply_living_env_mood(delta, immediate)

func apply_living_env_mood(delta: float = 0.0, immediate: bool = false) -> void:
	if d3 == null or not is_instance_valid(d3) or not bool(d3._living_env_base_valid):
		return
	if not (is_instance_valid(m) and m is Node):
		return
	var we := m.get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we == null or we.environment == null:
		return
	var env: Environment = we.environment
	var act_idx: int = clampi(int(d3._living_act_idx), 1, 3)
	_act_heat = act_idx
	var tgt2: float = 1.0 if (act_idx == 2) else 0.0
	var tgt3: float = 1.0 if (act_idx == 3) else 0.0
	var b2: float = clampf(float(d3._living_act_blend_2), 0.0, 1.0)
	var b3: float = clampf(float(d3._living_act_blend_3), 0.0, 1.0)
	var rm_on: bool = bool(m.get("reduced_motion_enabled"))
	if immediate or rm_on:
		b2 = tgt2
		b3 = tgt3
		d3._living_act_blend_2 = b2
		d3._living_act_blend_3 = b3
	elif delta > 0.0:
		if absf(b2 - tgt2) > 0.0001:
			b2 = lerpf(b2, tgt2, minf(1.0, delta * 2.5))
			if absf(b2 - tgt2) <= 0.0005:
				b2 = tgt2
			d3._living_act_blend_2 = b2
		if absf(b3 - tgt3) > 0.0001:
			b3 = lerpf(b3, tgt3, minf(1.0, delta * 2.0))
			if absf(b3 - tgt3) <= 0.0005:
				b3 = tgt3
			d3._living_act_blend_3 = b3
	else:
		var mid_interp: bool = (
			(b2 > 0.0005 and b2 < 0.9995)
			or (b3 > 0.0005 and b3 < 0.9995)
		)
		if not mid_interp:
			b2 = tgt2
			b3 = tgt3
			d3._living_act_blend_2 = b2
			d3._living_act_blend_3 = b3
	var bw: float = _get_act3_breath_weight()
	var fp_k: float = maxf(0.0, float(d3._last_fp_vis_ots)) if (_current_chapter() >= 5) else 0.0
	if b2 <= 0.0005 and b3 <= 0.0005 and bw <= 0.0005 and fp_k <= 0.0005:
		if bool(d3._living_env_mood_applied):
			env.fog_light_color = d3._living_env_base_fog_col
			env.volumetric_fog_emission = d3._living_env_base_vfog_em
			env.volumetric_fog_emission_energy = float(d3._living_env_base_vfog_en)
			env.ambient_light_color = d3._living_env_base_amb_col
			env.tonemap_exposure = float(d3._living_env_base_exp)
			_apply_act_heat_lights_and_contrast(env, 0.0, 0.0)
			d3._living_env_mood_applied = false
		return
	var pulse2: float = 0.72 + 0.28 * sin(float(d3._time) * 2.1)
	var w2: float = b2 * pulse2
	var fog_c: Color = d3._living_env_base_fog_col
	var vfog_em: Color = d3._living_env_base_vfog_em
	var vfog_en: float = float(d3._living_env_base_vfog_en)
	var amb_c: Color = d3._living_env_base_amb_col
	if w2 > 0.0005:
		fog_c = fog_c.lerp(Color(0.28, 0.11, 0.045), 0.26 * w2)
		vfog_em = vfog_em.lerp(Color(0.42, 0.14, 0.025), 0.40 * w2)
		vfog_en = clampf(vfog_en + 0.045 * w2, 0.0, 0.22)
		amb_c = amb_c.lerp(Color(0.36, 0.22, 0.15), 0.12 * w2)
	if b3 > 0.0005:
		fog_c = fog_c.lerp(Color(0.10, 0.17, 0.26), 0.28 * b3)
		vfog_em = vfog_em.lerp(Color(0.10, 0.20, 0.32), 0.32 * b3)
		vfog_en = clampf(vfog_en + 0.025 * b3, 0.0, 0.20)
		amb_c = amb_c.lerp(Color(0.18, 0.26, 0.38), 0.18 * b3)
	if bw > 0.0005:
		fog_c = fog_c.lerp(Color(0.20, 0.28, 0.38), 0.12 * bw)
	if fp_k > 0.0005:
		fog_c = fog_c.lerp(Color(0.055, 0.048, 0.052), 0.72 * fp_k)
		vfog_en *= lerpf(1.0, 0.20, fp_k)
	env.fog_light_color = fog_c
	env.volumetric_fog_emission = vfog_em
	env.volumetric_fog_emission_energy = vfog_en
	env.ambient_light_color = amb_c
	env.tonemap_exposure = clampf(float(d3._living_env_base_exp) + ACT3_BREATH_EXP_ADD * bw, 0.85, 1.30)
	_apply_act_heat_lights_and_contrast(env, b2, b3)
	d3._living_env_mood_applied = true

func _apply_act_heat_lights_and_contrast(env: Environment, b2: float, b3: float) -> void:
	if env != null and _base_contrast_captured:
		env.adjustment_contrast = clampf(_base_contrast + 0.030 * b2 + 0.045 * b3, 0.90, 1.25)
	if d3 == null or not is_instance_valid(d3) or not _base_lights_captured:
		return
	var kl: DirectionalLight3D = d3.key_light
	if kl != null and is_instance_valid(kl):
		var kc: Color = _base_kl_col
		if b2 > 0.0005:
			kc = kc.lerp(Color(0.88, 0.78, 0.68), 0.28 * b2)
		if b3 > 0.0005:
			kc = kc.lerp(Color(0.68, 0.82, 1.00), 0.30 * b3)
		kl.light_color = kc
		kl.light_energy = _base_kl_en + 0.02 * b2
	var fl: DirectionalLight3D = d3.fill_light
	if fl != null and is_instance_valid(fl):
		var fc: Color = _base_fl_col
		if b2 > 0.0005:
			fc = fc.lerp(Color(0.62, 0.30, 0.14), 0.65 * b2)
		if b3 > 0.0005:
			fc = fc.lerp(Color(0.32, 0.54, 0.86), 0.70 * b3)
		fl.light_color = fc
		fl.light_energy = _base_fl_en + 0.06 * b2 + 0.08 * b3

func sync_vignette_static_uniforms() -> void:
	if m == null or not is_instance_valid(m) or m.vig_mat == null or d3 == null or not is_instance_valid(d3):
		return
	var preset: String = str(d3.atmosphere_preset)
	var use_taa: bool = bool(d3._cinematic_use_taa)
	var is_ultra_v: bool = (preset == "ULTRA")
	var streak_v: float = 0.44 if (preset == "CINEMATIC" or is_ultra_v) else (0.24 if preset == "CRISP" else 0.0)
	var cas_v: float = (0.48 if use_taa else 0.42) if (preset == "CINEMATIC" or is_ultra_v) else (0.36 if preset == "CRISP" else 0.0)
	var cp_v: float = 0.155 if is_ultra_v else (0.145 if preset == "CINEMATIC" else (0.125 if preset == "CRISP" else 0.10))
	m.vig_mat.set_shader_parameter("anamorphic_streak", streak_v)
	m.vig_mat.set_shader_parameter("cas_sharpness", cas_v)
	m.vig_mat.set_shader_parameter("contrast_punch", cp_v)

func update_floor_reflection_probe() -> void:
	if d3 == null or not is_instance_valid(d3) or m == null or not is_instance_valid(m):
		return
	var rp: ReflectionProbe = d3._reflection_probe
	if rp == null or not is_instance_valid(rp):
		return
	var mw: float = float(maxi(1, m.map_w)) * TILE_3D
	var mh: float = float(maxi(1, m.map_h)) * TILE_3D
	rp.position = Vector3(mw * 0.5, 4.0, mh * 0.5)
	rp.size = Vector3(mw + 8.0, 20.0, mh + 8.0)
	rp.update_mode = ReflectionProbe.UPDATE_ALWAYS
	rp.update_mode = ReflectionProbe.UPDATE_ONCE
	var is_foundry: bool = (_current_chapter() >= 5)
	var aq_probe: ReflectionProbe = d3._foundry_aqueduct_probe
	if aq_probe != null and is_instance_valid(aq_probe):
		aq_probe.visible = is_foundry
		if is_foundry:
			var wet_sum := Vector2.ZERO
			var wet_n: int = 0
			for sk in m.surfaces.keys():
				if str(m.surfaces[sk]) == "WET" and sk is Vector2i:
					var wt: Vector2i = sk as Vector2i
					wet_sum += Vector2((float(wt.x) + 0.5) * TILE_3D, (float(wt.y) + 0.5) * TILE_3D)
					wet_n += 1
			var aq_ctr: Vector3 = Vector3(wet_sum.x / float(wet_n), 3.0, wet_sum.y / float(wet_n)) if wet_n > 0 else Vector3(mw * 0.56, 3.0, mh * 0.44)
			aq_probe.position = aq_ctr
			aq_probe.size = Vector3(24.0, 14.0, 26.0)
			aq_probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
			aq_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	var ov_probe: ReflectionProbe = d3._foundry_overlook_probe
	if ov_probe != null and is_instance_valid(ov_probe):
		ov_probe.visible = is_foundry
		if is_foundry:
			ov_probe.position = Vector3(mw * 0.50, 5.5, mh * 0.18)
			ov_probe.size = Vector3(mw * 0.85, 16.0, 20.0)
			ov_probe.update_mode = ReflectionProbe.UPDATE_ALWAYS
			ov_probe.update_mode = ReflectionProbe.UPDATE_ONCE

func update_lights_3d(delta: float, hero_3d_opt: Vector3 = Vector3(1e9, 0.0, 0.0)) -> void:
	if d3 == null or not is_instance_valid(d3) or m == null or not is_instance_valid(m):
		return
	var hero_3d: Vector3 = hero_3d_opt
	if hero_3d.x > 1e8:
		hero_3d = _resolve_hero_world_3d()

	var t_now: float = float(d3._time)
	# 1. Hero Hip Lantern (toggled with [L], tight Diablo IV Rembrandt torch pool + crisp cool rim kicker!)
	var hl: OmniLight3D = d3.hero_lantern
	if hl != null and is_instance_valid(hl):
		hl.visible = true
		if bool(m.lantern_lit):
			var flk: float = 1.0 + sin(t_now * 8.4) * 0.075 + cos(t_now * 13.7) * 0.042
			hl.position = hero_3d + Vector3(1.05, 2.55, 1.45)
			hl.light_color = Color(1.0, 0.64, 0.26)
			hl.light_energy = 3.65 * flk
			hl.omni_range = 12.2
			hl.omni_attenuation = 1.48
			hl.light_volumetric_fog_energy = 1.25
		else:
			# Stealth mode: lantern extinguished — tight cool moonlight aura around hero!
			hl.position = hero_3d + Vector3(0.95, 2.45, 1.30)
			hl.light_color = Color(0.56, 0.74, 1.0)
			hl.light_energy = 1.35
			hl.omni_range = 8.5
			hl.omni_attenuation = 1.40
			hl.light_volumetric_fog_energy = 0.0

	var hr: OmniLight3D = d3.hero_rim_light
	if hr != null and is_instance_valid(hr):
		hr.visible = true
		hr.position = hero_3d + Vector3(-1.15, 2.55, -1.35)
		var is_foundry_rim: bool = _current_chapter() >= 5
		# Cool steel-silver silhouette kicker with a subtle warm ember-gold lift on high ground (elev >= 3) while strictly preserving B > R + 0.15 (30r-4)!
		var hero_ev_rim: int = int(m.elevation.get(m.player_ent.get("pos", Vector2i(-1, -1)), 1)) if not m.player_ent.is_empty() else 1
		var tgt_hi_rim: float = 1.0 if hero_ev_rim >= 3 else 0.0
		var hi_blend: float = tgt_hi_rim if delta <= 0.0 else lerpf(float(d3._hero_high_rim_blend), tgt_hi_rim, minf(1.0, delta * 5.0))
		d3._hero_high_rim_blend = hi_blend
		var rim_c_lit: Color = Color(0.68, 0.84, 1.0) if is_foundry_rim else Color(0.60, 0.82, 1.0)
		var rim_c_base: Color = rim_c_lit if bool(m.lantern_lit) else Color(0.46, 0.70, 1.0)
		hr.light_color = rim_c_base.lerp(Color(0.98, 0.84, 0.64), 0.18 * hi_blend)
		hr.light_energy = 3.20 if bool(m.lantern_lit) else 1.75
		hr.omni_range = 4.5
		hr.omni_attenuation = 1.65

	# Decay transient spell / explosion flash lights
	var flash_lights: Array = d3._flash_lights
	for fi in range(flash_lights.size() - 1, -1, -1):
		var fd: Dictionary = flash_lights[fi]
		fd["ttl"] = float(fd["ttl"]) - delta
		if float(fd["ttl"]) <= 0.0:
			flash_lights.remove_at(fi)

	# 2. Re-assign 8 pooled OmniLight3Ds to nearest active fires, braziers, sconces & spell flashes (~15 Hz sort)
	#    with smooth 0.18s position/color/energy interpolation so room transitions have ZERO light pop-in!
	d3._light_sort_accum = float(d3._light_sort_accum) + delta
	var any_pool_inited: bool = false
	for st_chk in d3._omni_pool_state:
		if st_chk is Dictionary and bool((st_chk as Dictionary).get("inited", false)):
			any_pool_inited = true
			break
	var resort_now: bool = (float(d3._light_sort_accum) >= 0.065) or (not flash_lights.is_empty()) or (not any_pool_inited)
	if not resort_now:
		step_omni_pool_lerp(delta)
		return
	d3._light_sort_accum = 0.0

	var cam_focus: Vector3 = d3._cam_focus_3d
	if cam_focus == Vector3.ZERO:
		cam_focus = hero_3d
	var cands: Array = []
	# Priority 1: Live spell/explosion flashes (intense violent transient illumination!)
	for fd in flash_lights:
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
	var fire_clusters: Dictionary = d3._fire_cluster_nodes
	var seen_fl: Dictionary = {}
	var fire_patches: int = 0
	for fp in fire_clusters.keys():
		if fire_patches >= 3:
			break
		var gp_f: Vector2i = fp
		if seen_fl.has(gp_f) or not (bool(m.intro_pan_active) or m.visible_tiles.has(gp_f)):
			continue
		var fn: Node3D = fire_clusters[fp] as Node3D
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
			var fn_c: Node3D = fire_clusters.get(cur_fl) as Node3D
			if is_instance_valid(fn_c):
				sum_p += fn_c.position
				cnt_fl += 1
			for d_fl in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nf: Vector2i = cur_fl + d_fl
				if fire_clusters.has(nf) and not seen_fl.has(nf):
					seen_fl[nf] = true
					q_fl.append(nf)
		if cnt_fl > 0:
			var jitter_p := Vector3(sin(t_now * 13.5 + float(fire_patches) * 3.1) * 0.14, 1.15 + cos(t_now * 17.2 + float(fire_patches)) * 0.08, cos(t_now * 11.8 - float(fire_patches) * 2.3) * 0.14)
			var p3: Vector3 = (sum_p / float(cnt_fl)) + jitter_p
			var f_eng: float = clampf(6.6 + sqrt(float(cnt_fl)) * 1.65, 6.6, 11.2)
			var f_rng: float = clampf(11.5 + sqrt(float(cnt_fl)) * 1.65, 11.5, 17.0)
			cands.append({"pos": p3, "col": Color(1.0, 0.44, 0.10), "energy": f_eng, "range": f_rng, "vf_e": 2.9, "score": p3.distance_squared_to(cam_focus) - 4.0})
			fire_patches += 1

	# Priority 2B: Lit Braziers & Powered Arc Pylons
	for e in m.entities:
		if int(e.get("hp", 0)) <= 0 or e.get("kind") != "PROP":
			continue
		var pk: String = str(e.get("prop_kind", ""))
		if pk == "BRAZIER" and bool(e.get("lit", true)) and not bool(e.get("tipped", false)):
			var bp: Vector2i = e["pos"]
			if bool(m.intro_pan_active) or m.visible_tiles.has(bp):
				var p3 := Builder.grid_to_3d_center(bp, int(m.elevation.get(bp, 1))) + Vector3(0.0, 1.45, 0.0)
				cands.append({"pos": p3, "col": Color(1.0, 0.50, 0.14), "energy": 7.4, "range": 13.5, "vf_e": 2.3, "score": p3.distance_squared_to(cam_focus)})
		elif pk == "ARC_PYLON" and bool(e.get("powered", false)):
			var pp: Vector2i = e["pos"]
			if bool(m.intro_pan_active) or m.visible_tiles.has(pp):
				var p3 := Builder.grid_to_3d_center(pp, int(m.elevation.get(pp, 1))) + Vector3(0.0, 1.65, 0.0)
				cands.append({"pos": p3, "col": Color(0.32, 0.88, 1.0), "energy": 4.8, "range": 12.0, "vf_e": 1.8, "score": p3.distance_squared_to(cam_focus)})

	# Priority 2C: Hero Foundry Blast Furnaces, Unquenched Casting Beds & Molten Cascades (0 extra OmniLights — beats sconces & door lanterns!)
	var ldata: Dictionary = d3._level_data
	var furnace_l_pts: Array = d3._foundry_furnace_positions
	if furnace_l_pts.is_empty():
		var fb_bf: Array[Vector3] = []
		for bf_l in ldata.get("blast_furnaces", []):
			if bf_l is Dictionary:
				var bfr_l: Variant = bf_l.get("root")
				if is_instance_valid(bfr_l):
					fb_bf.append((bfr_l as Node3D).position + Vector3(0.0, 1.45, 0.75))
		furnace_l_pts = fb_bf
	var bf_pulse_mult: float = lerpf(0.50, 1.35, float(d3._bellows_pulse))
	var fp_blend: float = float(d3._cam_fp_blend)
	for fp_bf_v in furnace_l_pts:
		var fp_bf: Vector3 = fp_bf_v as Vector3
		var bf_gp := Vector2i(int(floor(fp_bf.x / TILE_3D)), int(floor(fp_bf.z / TILE_3D)))
		var bf_vis: bool = (
			bool(m.intro_pan_active)
			or m.visible_tiles.has(bf_gp)
			or m.visible_tiles.has(bf_gp + Vector2i(0, 1))
			or m.visible_tiles.has(bf_gp + Vector2i(0, 2))
		)
		if not bf_vis:
			continue
		var dsq_bf: float = fp_bf.distance_squared_to(cam_focus)
		if dsq_bf <= 360.0:
			cands.append({
				"pos": fp_bf,
				"col": Color(1.0, 0.44, 0.12),
				"energy": 5.8 * bf_pulse_mult,
				"range": 10.5,
				"vf_e": 1.10 * bf_pulse_mult * lerpf(1.0, 0.45, fp_blend),
				"score": dsq_bf + 1.5,
			})

	for cb_l in ldata.get("casting_beds", []):
		if not (cb_l is Dictionary):
			continue
		var cool_l: float = float(cb_l.get("cool_t", 0.0))
		var heat_l: float = clampf(1.0 - cool_l, 0.0, 1.0)
		if heat_l <= 0.05:
			continue
		var cb_gp: Vector2i = cb_l.get("pos", Vector2i(-1, -1))
		if not (bool(m.intro_pan_active) or m.visible_tiles.has(cb_gp)):
			continue
		var cb_p3 := Builder.grid_to_3d_center(cb_gp, int(m.elevation.get(cb_gp, 1))) + Vector3(0.0, 0.95, 0.0)
		var dsq_cb: float = cb_p3.distance_squared_to(cam_focus)
		if dsq_cb <= 324.0:
			cands.append({
				"pos": cb_p3,
				"col": Color(1.0, 0.42, 0.10),
				"energy": 5.2 * heat_l,
				"range": 8.5 * lerpf(0.45, 1.0, heat_l),
				"vf_e": 1.9 * heat_l,
				"score": dsq_cb + 2.5,
			})

	for mc_p3_v in d3._foundry_cascade_positions:
		var mc_p3: Vector3 = mc_p3_v as Vector3
		var mc_gp := Vector2i(int(floor(mc_p3.x / TILE_3D)), int(floor(mc_p3.z / TILE_3D)))
		var mc_vis: bool = (
			bool(m.intro_pan_active)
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
		for fw_l in ldata.get("foundry_wheels", []):
			if not (fw_l is Dictionary):
				continue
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
		var dsq_mc: float = light_mc_p3.distance_squared_to(cam_focus)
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
	for sc in ldata.get("sconce_nodes", []):
		if not (sc is Dictionary) or not bool(sc.get("is_lit", true)):
			continue
		var sp: Vector2i = sc["pos"]
		var sc_vis: bool = (
			bool(m.intro_pan_active)
			or m.visible_tiles.has(sp)
			or m.visible_tiles.has(sp + Vector2i(0, 1))
			or m.visible_tiles.has(sp + Vector2i(0, -1))
			or m.visible_tiles.has(sp + Vector2i(1, 0))
			or m.visible_tiles.has(sp + Vector2i(-1, 0))
		)
		if not sc_vis:
			continue
		var p3: Vector3 = sc["world_3d"]
		cands.append({"pos": p3, "col": Color(1.0, 0.54, 0.16), "energy": 6.0, "range": 12.5, "vf_e": 1.8, "score": p3.distance_squared_to(cam_focus) + 6.0})

	# Priority 4b: Visible Doorway Keystone Lanterns (warm candlelight pool illuminating every nearby doorway carpet!)
	var d_nodes_l: Dictionary = ldata.get("door_nodes", {})
	for dp_l in d_nodes_l.keys():
		var dd_l: Dictionary = d_nodes_l[dp_l]
		var dl_vis: bool = (
			bool(m.intro_pan_active)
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
		var dsq_l: float = lp3.distance_squared_to(cam_focus)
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

	var omni_pool: Array = d3._omni_pool
	var omni_state: Array = d3._omni_pool_state

	# Hysteresis slot matching: keep each continuing torch/furnace in its existing slot so interpolation never crosses rooms!
	for ci_m in range(top_n):
		var cp_m: Vector3 = cands[ci_m]["pos"]
		var best_si: int = -1
		var best_d2: float = 9.0 # <= 3.0m match window
		for si_m in range(OMNI_POOL_SIZE):
			if slot_used[si_m] or si_m >= omni_state.size():
				continue
			var st_m: Dictionary = omni_state[si_m]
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

	for i in range(mini(OMNI_POOL_SIZE, omni_pool.size())):
		if i >= omni_state.size():
			continue
		var st_i: Dictionary = omni_state[i]
		var ol: OmniLight3D = omni_pool[i]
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
			if ol != null and is_instance_valid(ol):
				ol.set_meta("base_e", tgt_e)
		else:
			st_i["active"] = false
			st_i["tgt_e"] = 0.0
			st_i["tgt_vf"] = 0.0
	step_omni_pool_lerp(delta)

func step_omni_pool_lerp(delta: float) -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	var omni_pool: Array = d3._omni_pool
	var omni_state: Array = d3._omni_pool_state
	var t_now: float = float(d3._time)
	# Smooth 0.18s light interpolation across the 8-slot OmniLight3D pool (zero extra lights, zero pop-in!)
	var k_lerp: float = 1.0 if delta <= 0.0 else clampf(delta / 0.18, 0.0, 1.0)
	for i in range(mini(omni_pool.size(), omni_state.size())):
		var ol: OmniLight3D = omni_pool[i]
		if ol == null or not is_instance_valid(ol):
			continue
		var st_i: Dictionary = omni_state[i]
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
			ol.light_energy = cur_e * (0.91 + 0.11 * sin(t_now * 7.8 + float(i) * 2.1))
	_sync_omni_shadow_casters(str(d3.atmosphere_preset) == "ULTRA")

func _sync_godray_ultra_atten() -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	var atten: float = 0.45 if str(d3.atmosphere_preset) == "ULTRA" else 1.0
	var mats: Dictionary = d3._mats
	for gk in ["godray", "godray_cool", "godray_crimson", "godray_slate", "godray_amethyst"]:
		var gm: Variant = mats.get(gk)
		if gm is ShaderMaterial and is_instance_valid(gm):
			(gm as ShaderMaterial).set_shader_parameter("ultra_atten", atten)

func _sync_omni_shadow_casters(enable_ultra: bool) -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	var hl: OmniLight3D = d3.hero_lantern
	var hr: OmniLight3D = d3.hero_rim_light
	var omni_pool: Array = d3._omni_pool
	var omni_state: Array = d3._omni_pool_state
	if hr != null and is_instance_valid(hr):
		hr.shadow_enabled = false
	if not enable_ultra:
		if hl != null and is_instance_valid(hl):
			hl.shadow_enabled = false
		for ol_off in omni_pool:
			if ol_off is OmniLight3D and is_instance_valid(ol_off):
				(ol_off as OmniLight3D).shadow_enabled = false
		return
	if hl != null and is_instance_valid(hl):
		hl.shadow_enabled = true
		hl.shadow_bias = 0.04
		hl.shadow_blur = 1.4
		hl.shadow_opacity = 0.85
	var active_cands: Array = []
	for i in range(omni_pool.size()):
		var ol: OmniLight3D = omni_pool[i] as OmniLight3D
		if ol == null or not is_instance_valid(ol):
			continue
		var tgt_e: float = 0.0
		var st_active: bool = false
		if i < omni_state.size() and omni_state[i] is Dictionary:
			var st_d: Dictionary = omni_state[i] as Dictionary
			st_active = bool(st_d.get("active", false))
			tgt_e = float(st_d.get("tgt_e", 0.0))
		if ol.visible and (ol.light_energy > 0.05 or (st_active and tgt_e > 0.05)):
			active_cands.append({"idx": i, "e": maxf(ol.light_energy, tgt_e)})
	active_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["e"]) > float(b["e"]))
	var shadow_set: Dictionary = {}
	for k in range(mini(3, active_cands.size())):
		shadow_set[int(active_cands[k]["idx"])] = true
	for i in range(omni_pool.size()):
		var ol_u: OmniLight3D = omni_pool[i] as OmniLight3D
		if ol_u == null or not is_instance_valid(ol_u):
			continue
		if shadow_set.has(i):
			ol_u.shadow_enabled = true
			ol_u.shadow_bias = 0.05
			ol_u.shadow_blur = 1.6
			ol_u.shadow_opacity = 0.80
		else:
			ol_u.shadow_enabled = false

func mark_gi_dirty(smooth_spill: bool = false) -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	d3._gi_dirty = true
	if smooth_spill:
		d3._gi_smooth_spill = true
	var d_gi: Variant = d3.diorama_gi
	if d_gi != null and d_gi.has_method("mark_dirty"):
		d_gi.call("mark_dirty", smooth_spill)

func set_foundry_emergency_surge(active_on: bool, strength: float = 1.0) -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	d3._foundry_emergency_surge = active_on
	var mats: Dictionary = d3._mats
	if mats.has("mote") and (mats["mote"] is StandardMaterial3D):
		var chap_s: int = (int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1) if (m != null and is_instance_valid(m)) else 1
		if chap_s >= 5:
			var s_k: float = clampf(strength, 0.0, 2.0)
			var base_c := Color(1.90, 0.74, 0.18, 0.90)
			var surge_c := Color(2.45, 0.86, 0.22, 0.96)
			(mats["mote"] as StandardMaterial3D).albedo_color = base_c.lerp(surge_c, minf(1.0, s_k)) if active_on else base_c

func _release_cathedral_vault_arch_gi() -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	var cat_d: Dictionary = d3._cat_data
	var va_v: Variant = cat_d.get("vault_arch_mats")
	if va_v is Array:
		for vam_item in va_v as Array:
			if vam_item is ShaderMaterial and is_instance_valid(vam_item):
				var vam := vam_item as ShaderMaterial
				vam.set_shader_parameter("gi_tex", null)
				vam.set_shader_parameter("gi_strength", 0.0)

func clear_cathedral_data() -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	_act_heat = 1
	_release_cathedral_vault_arch_gi()
	d3._cat_data.clear()
	d3._exit_iris_open = 0.0
	d3._exit_iris_override = -1.0
	d3._exit_iris_applied = -1.0
	d3._exit_iris_open_sfx_played = false
	d3._cat_gantry_0 = Vector4.ZERO
	d3._cat_gantry_1 = Vector4.ZERO
	var wv: Variant = d3.get("wow_vfx")
	if is_instance_valid(wv) and wv is Node:
		if wv.has_method("set_smokestack_tips"):
			wv.call("set_smokestack_tips", [])
		if wv.has_method("set_tempered_maul_emitter"):
			wv.call("set_tempered_maul_emitter", false, Vector3.ZERO)

func ingest_cathedral_data() -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	_release_cathedral_vault_arch_gi()
	var ldata: Dictionary = d3._level_data
	var cd_v: Variant = ldata.get("cathedral_data", {})
	var cat_d: Dictionary = (cd_v as Dictionary) if (cd_v is Dictionary) else {}
	d3._cat_data = cat_d
	d3._cat_gantry_0 = Vector4.ZERO
	d3._cat_gantry_1 = Vector4.ZERO
	var gs_v: Variant = cat_d.get("gantry_shadows", [])
	if gs_v is Array:
		var gs_a: Array = gs_v as Array
		if gs_a.size() >= 1 and gs_a[0] is Vector4:
			d3._cat_gantry_0 = gs_a[0] as Vector4
		if gs_a.size() >= 2 and gs_a[1] is Vector4:
			d3._cat_gantry_1 = gs_a[1] as Vector4
	var tips_v: Variant = cat_d.get("smokestack_tips", [])
	var tips_a: Array = (tips_v as Array) if (tips_v is Array) else []
	var wv: Variant = d3.get("wow_vfx")
	if is_instance_valid(wv) and wv is Node and wv.has_method("set_smokestack_tips"):
		wv.call("set_smokestack_tips", tips_a)
	d3._exit_iris_applied = -1.0
	var hero_init: Vector3 = d3._cam_focus_3d
	if m != null and is_instance_valid(m):
		var pe_iv: Variant = m.get("player_ent")
		if pe_iv is Dictionary:
			var hw2_v: Variant = (pe_iv as Dictionary).get("wpos")
			if hw2_v is Vector2:
				var hw2: Vector2 = hw2_v as Vector2
				var hy_init: float = float(d3.call("sample_height_3d", hw2)) if d3.has_method("sample_height_3d") else 0.0
				hero_init = Vector3(hw2.x * SCALE_2D_TO_3D, hy_init, hw2.y * SCALE_2D_TO_3D)
	var va_iv: Variant = cat_d.get("vault_arch_mats")
	if va_iv is Array:
		for vam_iv in va_iv as Array:
			if vam_iv is ShaderMaterial and is_instance_valid(vam_iv):
				(vam_iv as ShaderMaterial).set_shader_parameter("hero_world_pos", hero_init)
	sync_world_visual_uniforms(0.0)

func dispose() -> void:
	if m != null and is_instance_valid(m):
		var we := m.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we != null and we.environment != null:
			we.environment.sky = null
			we.environment.adjustment_color_correction = null
	if d3 != null and is_instance_valid(d3):
		if d3._shared_sky_mat is ShaderMaterial:
			(d3._shared_sky_mat as ShaderMaterial).set_shader_parameter("env_panorama", null)
		if d3._shared_sky != null:
			d3._shared_sky.sky_material = null
		d3._shared_sky = null
		d3._shared_sky_mat = null
		d3._env_3d = null

		for sm_c in d3._world_shader_mats:
			if sm_c != null:
				sm_c.set_shader_parameter("gi_tex", null)
				sm_c.set_shader_parameter("history_tex", null)
				sm_c.set_shader_parameter("gobo_tex", null)
				sm_c.set_shader_parameter("detail_normal_tex", null)
		var m_peri_c: ShaderMaterial = d3._mats.get("_fmat_fp_perimeter_wall") as ShaderMaterial
		if m_peri_c != null:
			m_peri_c.set_shader_parameter("gi_tex", null)
			m_peri_c.set_shader_parameter("fov_tex", null)
			m_peri_c.set_shader_parameter("detail_normal_tex", null)
			m_peri_c.set_shader_parameter("gobo_tex", null)
			m_peri_c.set_shader_parameter("history_tex", null)
		var m_ideck_c: Variant = d3._mats.get("iron_deck_plate")
		if m_ideck_c is ShaderMaterial and is_instance_valid(m_ideck_c):
			var sm_idc := m_ideck_c as ShaderMaterial
			sm_idc.set_shader_parameter("gi_tex", null)
			sm_idc.set_shader_parameter("gi_strength", 0.0)
			sm_idc.set_shader_parameter("history_tex", null)
			sm_idc.set_shader_parameter("history_strength", 0.0)
			sm_idc.set_shader_parameter("noise_lut", null)

		clear_cathedral_data()

		for rp_ex in [d3._reflection_probe, d3._foundry_aqueduct_probe, d3._foundry_overlook_probe]:
			if rp_ex != null and is_instance_valid(rp_ex):
				(rp_ex as ReflectionProbe).visible = false
				if (rp_ex as ReflectionProbe).get_parent() != null:
					(rp_ex as ReflectionProbe).get_parent().remove_child(rp_ex)
				(rp_ex as ReflectionProbe).queue_free()
		d3._reflection_probe = null
		d3._foundry_aqueduct_probe = null
		d3._foundry_overlook_probe = null

		for st_light in [d3.key_light, d3.fill_light, d3.hero_lantern, d3.hero_rim_light]:
			if st_light != null and is_instance_valid(st_light):
				if (st_light as Node).get_parent() != null:
					(st_light as Node).get_parent().remove_child(st_light)
				(st_light as Node).queue_free()
		d3.key_light = null
		d3.fill_light = null
		d3.hero_lantern = null
		d3.hero_rim_light = null

		for ol_ex in d3._omni_pool:
			if ol_ex != null and is_instance_valid(ol_ex):
				if (ol_ex as Node).get_parent() != null:
					(ol_ex as Node).get_parent().remove_child(ol_ex)
				(ol_ex as Node).queue_free()
		d3._omni_pool.clear()
		d3._omni_pool_state.clear()

		d3._gobo_tex = null
		d3._gobo_tex_loaded = false
		d3._env_hdr_cache.clear()
		d3._foundry_pbr_bound = false
		d3._hero_high_rim_blend = 0.0
	_act_heat = 1
	_base_lights_captured = false
	_base_contrast_captured = false
	d3 = null
	m = null

# ==============================================================================
# Internal Helpers (Reading/Writing Canonical State on `d3`)
# ==============================================================================

func _current_chapter() -> int:
	if m == null or not is_instance_valid(m):
		return 1
	var chap_c: int = int(m.current_biome.get("chapter", 0)) if not m.current_biome.is_empty() else 0
	if chap_c <= 0:
		chap_c = int(floor(float(maxi(1, m.depth) - 1) / 3.0)) + 1
	return chap_c

func _asset_exists(res_path: String) -> bool:
	return ResourceLoader.exists(res_path) or FileAccess.file_exists(res_path)

func _load_pbr_tex(path: String, is_srgb: bool = true) -> Texture2D:
	if d3 != null and is_instance_valid(d3) and d3._tex_cache.has(path):
		return d3._tex_cache[path] as Texture2D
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
		var fb := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		fb.fill(Color(0.5, 0.5, 1.0, 1.0) if not is_srgb else Color(0.45, 0.48, 0.54, 1.0))
		tex = ImageTexture.create_from_image(fb)
	if d3 != null and is_instance_valid(d3):
		d3._tex_cache[path] = tex
	return tex

func _get_chapter_lut(chap: int) -> Texture3D:
	if ResourceLoader.exists("res://scripts/AAAVisualAssets.gd"):
		var aaa_cls: Variant = load("res://scripts/AAAVisualAssets.gd")
		if aaa_cls != null and aaa_cls.has_method("get_chapter_lut"):
			return aaa_cls.call("get_chapter_lut", chap) as Texture3D
	return null

func _get_chapter_env_hdr(chap: int) -> Texture2D:
	var c_idx: int = clampi(chap, 1, 6)
	var candidates := PackedStringArray([
		"res://art/env/env_ch%d.hdr" % c_idx,
		"res://art/env/cathedral_hdri_1k.hdr",
	])
	var hdr_cache: Dictionary = d3._env_hdr_cache if (d3 != null and is_instance_valid(d3)) else {}
	for hp in candidates:
		if hdr_cache.has(hp):
			return hdr_cache[hp] as Texture2D
		var tex: Texture2D = null
		if ResourceLoader.exists(hp):
			tex = ResourceLoader.load(hp) as Texture2D
		elif FileAccess.file_exists(hp):
			var img := Image.load_from_file(ProjectSettings.globalize_path(hp))
			if img != null and not img.is_empty():
				img.generate_mipmaps()
				tex = ImageTexture.create_from_image(img)
		if tex != null:
			hdr_cache[hp] = tex
			return tex
	return null

func _get_gobo_tex() -> Texture2D:
	if d3 == null or not is_instance_valid(d3):
		return null
	if bool(d3._gobo_tex_loaded):
		return d3._gobo_tex as Texture2D
	d3._gobo_tex_loaded = true
	var gpath: String = "res://art/pbr3d/gobo_atlas.png"
	var gt: Texture2D = null
	if ResourceLoader.exists(gpath):
		gt = ResourceLoader.load(gpath) as Texture2D
	if gt == null and FileAccess.file_exists(gpath):
		var img := Image.new()
		if img.load(ProjectSettings.globalize_path(gpath)) == OK:
			if img.get_format() != Image.FORMAT_RGBA8:
				img.convert(Image.FORMAT_RGBA8)
			img.generate_mipmaps()
			gt = ImageTexture.create_from_image(img)
	d3._gobo_tex = gt
	return gt

func _get_gi_texture() -> Texture2D:
	if d3 != null and is_instance_valid(d3) and d3.diorama_gi != null and d3.diorama_gi.has_method("get_texture"):
		return d3.diorama_gi.call("get_texture") as Texture2D
	return null

func _get_history_texture() -> Texture2D:
	if d3 != null and is_instance_valid(d3) and d3.diorama_history != null and d3.diorama_history.has_method("get_texture"):
		return d3.diorama_history.call("get_texture") as Texture2D
	return null

func _get_key_light_dir() -> Vector3:
	if d3 != null and is_instance_valid(d3):
		var kl: DirectionalLight3D = d3.key_light
		if kl != null and is_instance_valid(kl) and kl.is_inside_tree():
			return kl.global_basis.z.normalized()
	return Vector3(-0.42, 0.78, -0.46).normalized()

func _get_act3_breath_weight() -> float:
	if d3 == null or not is_instance_valid(d3):
		return 0.0
	var bt: float = float(d3._act3_breath_t)
	if bt <= 0.0:
		return 0.0
	var u: float = clampf(1.0 - bt / ACT3_BREATH_DUR, 0.0, 1.0)
	return clampf(0.5 - 0.5 * cos(u * TAU), 0.0, 1.0)

func _sync_portrait_backdrop_preset() -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	var p_vp: SubViewport = d3._portrait_bg_vp
	var p_cam: Camera3D = d3._portrait_bg_cam
	if p_vp == null or not is_instance_valid(p_vp) or p_cam == null or not is_instance_valid(p_cam):
		return
	var target_sz := Vector2i(64, 64)
	var target_far: float = 8.0
	var target_lod: float = 8.0
	var preset: String = str(d3.atmosphere_preset)
	if preset == "CRISP":
		target_sz = Vector2i(128, 128)
		target_far = 12.0
		target_lod = 4.0
	elif preset == "CINEMATIC" or preset == "ULTRA":
		target_sz = Vector2i(128, 128)
		target_far = 14.0
		target_lod = 4.0
	var changed: bool = (
		p_vp.size != target_sz
		or not is_equal_approx(p_cam.far, target_far)
		or not is_equal_approx(p_vp.mesh_lod_threshold, target_lod)
	)
	p_vp.size = target_sz
	p_vp.mesh_lod_threshold = target_lod
	p_cam.far = target_far
	if changed and bool(d3.active):
		d3._portrait_bg_bound = false
		d3._portrait_bg_accum = 0.0
		if m == null or not is_instance_valid(m) or not bool(m.get("painted_portraits_enabled")):
			p_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		else:
			p_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _refresh_mote_instance_colors(chap: int) -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	var mote_mmi: MultiMeshInstance3D = d3._mote_mmi
	if mote_mmi == null or not is_instance_valid(mote_mmi) or mote_mmi.multimesh == null or not mote_mmi.multimesh.use_colors:
		return
	d3._mote_last_chap = chap
	var mm: MultiMesh = mote_mmi.multimesh
	var is_foundry_c: bool = chap >= 5
	for md in d3._mote_entries:
		var idx: int = int(md["idx"])
		var kind_m: int = int(md.get("kind", idx % 3))
		var col_m: Color
		if is_foundry_c:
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
	var best_d2: float = 56.25
	if d3 == null or not is_instance_valid(d3):
		return best_pos
	for fw_i in d3._level_data.get("foundry_wheels", []):
		if not (fw_i is Dictionary):
			continue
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

func _sync_cascade_mist_warm_glow() -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	var mats: Dictionary = d3._mats
	if _current_chapter() < 5 or not mats.has("waterfall_mist"):
		return
	var wm_mat := mats["waterfall_mist"] as ShaderMaterial
	if wm_mat == null:
		return
	var impacts: Array = d3._mote_cascade_impacts
	var cascades: Array = d3._foundry_cascade_positions
	if impacts.is_empty() and not cascades.is_empty():
		for mc_a in cascades:
			impacts.append(_resolve_cascade_impact_pos(mc_a as Vector3))
	if impacts.is_empty():
		return
	var cam_focus: Vector3 = d3._cam_focus_3d
	var best_imp: Vector3 = impacts[0] as Vector3
	var best_d2: float = best_imp.distance_squared_to(cam_focus)
	for imp_p_v in impacts:
		var imp_p: Vector3 = imp_p_v as Vector3
		var d2_i: float = imp_p.distance_squared_to(cam_focus)
		if d2_i < best_d2:
			best_d2 = d2_i
			best_imp = imp_p
	wm_mat.set_shader_parameter("warm_light_pos", best_imp)
	wm_mat.set_shader_parameter("warm_light_col", Color(1.45, 0.62, 0.16))
	wm_mat.set_shader_parameter("warm_light_radius", 7.5)
	wm_mat.set_shader_parameter("warm_light_energy", 2.4)

func _resolve_hero_world_3d() -> Vector3:
	if m == null or not is_instance_valid(m) or m.player_ent.is_empty():
		return d3._cam_focus_3d if (d3 != null and is_instance_valid(d3)) else Vector3.ZERO
	var hero_w2: Vector2 = m.player_ent.get("wpos", Vector2(144.0, 144.0))
	var hero_y3: float = float(d3.call("sample_height_3d", hero_w2)) if d3.has_method("sample_height_3d") else 0.0
	var hero_air_s: bool = bool(m.player_ent.get("platform_jump_active", false)) or (m.realtime != null and m.realtime.is_player_airborne())
	if str(m.player_ent.get("platform_id", "")) != "":
		hero_y3 = float(m.player_ent.get("platform_base_y3", hero_y3))
	elif hero_air_s and d3.has_method("_is_wpos_over_chasm_3d") and bool(d3.call("_is_wpos_over_chasm_3d", hero_w2, m.player_ent.get("pos", Vector2i(-1, -1)))):
		hero_y3 = float(m.player_ent.get("platform_jump_y3", hero_y3))
	return Vector3(hero_w2.x * SCALE_2D_TO_3D, hero_y3, hero_w2.y * SCALE_2D_TO_3D)
