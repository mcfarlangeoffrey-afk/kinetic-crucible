extends RefCounted
class_name FoundryCombatVFX3D

## Modular 3D Combat VFX, Pooled Telegraphs, MultiMesh Particles, Decals,
## Neuro-Visual Safety Guard & Dynamic Vignette Sync for Diorama3DRenderer.
## Reads/writes canonical state directly on `d3` so tests and sibling modules
## stay 100% synchronized without shadowing.

const Builder = preload("res://scripts/Diorama3DBuilder.gd")

const TILE_SIZE := 48.0
const TILE_3D := 2.0
const SCALE_2D_TO_3D := TILE_3D / TILE_SIZE

const VFX_SPARKS_CAP := 128
const VFX_EMBERS_CAP := 128
const VFX_DEBRIS_CAP := 64
const BRUTE_CHARGE_POOL_CAP := 3
const ATTACK_TELE_POOL_CAP := 6
const FLUME_FOAM_MAT_POOL_CAP := 24
const FOUNDRY_RING_MAT_POOL_CAP := 8
const APEX_RING_POOL_CAP := 16
const APEX_TETHER_POOL_CAP := 8
const APEX_LINE_POOL_CAP := 8
const SKID_DUST_CAP := 28
const SCORCH_DECAL_CAP := 36
const FOUNDRY_FX_CAP := 64
const CALLOUT_TRANSIENT_NODE_CAP := 18

var d3: Node3D = null
var m: Node2D = null
var _active_callout_nodes: Array[Node] = []

func setup(d3_ref: Node3D, main_ref: Node2D) -> void:
	d3 = d3_ref
	m = main_ref

func _asset_exists(res_path: String) -> bool:
	return ResourceLoader.exists(res_path) or FileAccess.file_exists(res_path)

func _current_chapter() -> int:
	if d3 != null and d3.has_method("_current_chapter"):
		return int(d3.call("_current_chapter"))
	if m == null:
		return 1
	return int(floor(float(maxi(1, int(m.depth)) - 1) / 3.0)) + 1

func _sample_height_3d(sim_wpos: Vector2) -> float:
	if d3 != null and d3.has_method("sample_height_3d"):
		return float(d3.call("sample_height_3d", sim_wpos))
	return 0.0

func _stamp_history_scorch(wpos_2d: Vector2, radius_tiles: float, intensity: float = 0.85, magma_glow: float = 0.0) -> void:
	if d3 != null and d3.has_method("stamp_history_scorch"):
		d3.call("stamp_history_scorch", wpos_2d, radius_tiles, intensity, magma_glow)

func _stamp_history_wet(wpos_2d: Vector2, radius_tiles: float, intensity: float = 0.80) -> void:
	if d3 != null and d3.has_method("stamp_history_wet"):
		d3.call("stamp_history_wet", wpos_2d, radius_tiles, intensity)

func _stamp_history_trail(wpos_2d: Vector2, radius_tiles: float, intensity: float = 0.55) -> void:
	if d3 != null and d3.has_method("stamp_history_trail"):
		d3.call("stamp_history_trail", wpos_2d, radius_tiles, intensity)

func _inject_water_impulse_3d(sim_wpos: Vector2, radius_m: float = 1.2, height_push: float = -0.32, radial_push: float = 0.28, foam_inject: float = 0.34, vel_2d: Vector2 = Vector2.ZERO) -> void:
	if d3 != null and d3.has_method("inject_water_impulse_3d"):
		d3.call("inject_water_impulse_3d", sim_wpos, radius_m, height_push, radial_push, foam_inject, vel_2d)

func _get_gi_texture() -> Texture2D:
	if d3 != null and d3.has_method("_get_gi_texture"):
		return d3.call("_get_gi_texture") as Texture2D
	return null

func _get_key_light_dir() -> Vector3:
	if d3 != null and d3.has_method("_get_key_light_dir"):
		return d3.call("_get_key_light_dir") as Vector3
	if d3 != null and is_instance_valid(d3.key_light):
		return -(d3.key_light.global_basis.z).normalized()
	return Vector3(0.45, 0.72, 0.52).normalized()

func _trigger_c4_shudder_and_bats(origin_3d: Vector3, strength: float = 1.0, allow_bats: bool = true) -> void:
	if d3 != null and d3.has_method("_trigger_c4_shudder_and_bats"):
		d3.call("_trigger_c4_shudder_and_bats", origin_3d, strength, allow_bats)

func _add_camera_punch_3d(dir_2d: Vector2, strength: float = 0.30) -> void:
	if d3 != null and d3.has_method("add_camera_punch_3d"):
		d3.call("add_camera_punch_3d", dir_2d, strength)

func _mark_gi_dirty(smooth_spill: bool = false) -> void:
	if d3 != null and d3.has_method("mark_gi_dirty"):
		d3.call("mark_gi_dirty", smooth_spill)

func _load_pbr_tex(path: String, is_srgb: bool = true) -> Texture2D:
	if d3 != null and d3.has_method("_load_pbr_tex"):
		return d3.call("_load_pbr_tex", path, is_srgb) as Texture2D
	if ResourceLoader.exists(path):
		return ResourceLoader.load(path) as Texture2D
	return null

# ==============================================================================
# Pool Construction, Cleanup & Per-Frame Dispatch
# ==============================================================================

func _ensure_vfx_shared_resources() -> void:
	if d3 == null:
		return
	if d3._flipbook_shader == null and ResourceLoader.exists("res://shaders/diorama_3d_flipbook.gdshader"):
		d3._flipbook_shader = load("res://shaders/diorama_3d_flipbook.gdshader") as Shader
	if d3._slash_shader == null and ResourceLoader.exists("res://shaders/diorama_3d_slash_arc.gdshader"):
		d3._slash_shader = load("res://shaders/diorama_3d_slash_arc.gdshader") as Shader
	if d3._kick_ribbon_shader == null and ResourceLoader.exists("res://shaders/diorama_3d_kick_ribbon.gdshader"):
		d3._kick_ribbon_shader = load("res://shaders/diorama_3d_kick_ribbon.gdshader") as Shader
	if d3._shockwave_shader == null and ResourceLoader.exists("res://shaders/diorama_3d_shockwave.gdshader"):
		d3._shockwave_shader = load("res://shaders/diorama_3d_shockwave.gdshader") as Shader
	if d3._attack_tele_shader == null and ResourceLoader.exists("res://shaders/diorama_3d_attack_telegraph.gdshader"):
		d3._attack_tele_shader = load("res://shaders/diorama_3d_attack_telegraph.gdshader") as Shader
	if d3._explosion_core_shader == null and ResourceLoader.exists("res://shaders/diorama_3d_explosion_core.gdshader"):
		d3._explosion_core_shader = load("res://shaders/diorama_3d_explosion_core.gdshader") as Shader
	if d3._fireball_shader == null and ResourceLoader.exists("res://shaders/diorama_3d_fireball.gdshader"):
		d3._fireball_shader = load("res://shaders/diorama_3d_fireball.gdshader") as Shader
	if d3._blast_smoke_shader == null and ResourceLoader.exists("res://shaders/diorama_3d_blast_smoke.gdshader"):
		d3._blast_smoke_shader = load("res://shaders/diorama_3d_blast_smoke.gdshader") as Shader
	if d3._ember_ash_shader == null and ResourceLoader.exists("res://shaders/diorama_3d_ember_ash.gdshader"):
		d3._ember_ash_shader = load("res://shaders/diorama_3d_ember_ash.gdshader") as Shader
	if d3._heat_haze_shader == null and ResourceLoader.exists("res://shaders/diorama_3d_heat_haze.gdshader"):
		d3._heat_haze_shader = load("res://shaders/diorama_3d_heat_haze.gdshader") as Shader
	if d3._scorch_decal_shader == null and ResourceLoader.exists("res://shaders/diorama_3d_scorch_decal.gdshader"):
		d3._scorch_decal_shader = load("res://shaders/diorama_3d_scorch_decal.gdshader") as Shader

	if d3._vfx_unit_quad == null:
		d3._vfx_unit_quad = QuadMesh.new()
		d3._vfx_unit_quad.size = Vector2(1.0, 1.0)
	if d3._explosion_core_mesh == null:
		d3._explosion_core_mesh = SphereMesh.new()
		d3._explosion_core_mesh.radius = 1.0
		d3._explosion_core_mesh.height = 2.0
		d3._explosion_core_mesh.radial_segments = 20
		d3._explosion_core_mesh.rings = 12
	if d3._fireball_mesh == null:
		d3._fireball_mesh = SphereMesh.new()
		d3._fireball_mesh.radius = 1.0
		d3._fireball_mesh.height = 2.0
		d3._fireball_mesh.radial_segments = 28
		d3._fireball_mesh.rings = 18
	if d3._ember_quad_mesh == null:
		d3._ember_quad_mesh = QuadMesh.new()
		d3._ember_quad_mesh.size = Vector2(0.11, 0.16)
	if d3._scorch_quad_mesh == null:
		d3._scorch_quad_mesh = QuadMesh.new()
		d3._scorch_quad_mesh.size = Vector2(1.0, 1.0)
	if d3._skid_dust_mesh == null:
		d3._skid_dust_mesh = QuadMesh.new()
		d3._skid_dust_mesh.size = Vector2(0.92, 0.92)
	if d3._slash_ribbon_mesh == null:
		d3._slash_ribbon_mesh = _build_slash_ribbon_mesh()
	if d3._spark_mesh == null:
		d3._spark_mesh = BoxMesh.new()
		d3._spark_mesh.size = Vector3(0.022, 0.022, 0.30)
	if d3._debris_wood_mesh == null:
		d3._debris_wood_mesh = BoxMesh.new()
		d3._debris_wood_mesh.size = Vector3(0.46, 0.065, 0.13)
	if d3._debris_stone_mesh == null:
		d3._debris_stone_mesh = PrismMesh.new()
		d3._debris_stone_mesh.size = Vector3(0.26, 0.22, 0.24)
	if d3._debris_wood_mat == null:
		d3._debris_wood_mat = StandardMaterial3D.new()
		d3._debris_wood_mat.albedo_texture = _load_pbr_tex("res://art/pbr3d/wood_oak_albedo.png", true)
		d3._debris_wood_mat.albedo_color = Color(0.82, 0.64, 0.46)
		d3._debris_wood_mat.roughness = 0.84
	if d3._debris_stone_mat == null:
		d3._debris_stone_mat = StandardMaterial3D.new()
		d3._debris_stone_mat.albedo_texture = _load_pbr_tex("res://art/pbr3d/wall_cathedral_albedo.png", true)
		d3._debris_stone_mat.albedo_color = Color(0.68, 0.66, 0.68)
		d3._debris_stone_mat.roughness = 0.88
	if d3._stasis_shaft_mesh == null:
		d3._stasis_shaft_mesh = CylinderMesh.new()
		d3._stasis_shaft_mesh.top_radius = 0.085
		d3._stasis_shaft_mesh.bottom_radius = 0.085
		d3._stasis_shaft_mesh.height = 1.0
		d3._stasis_shaft_mesh.radial_segments = 10
	if d3._stasis_head_mesh == null:
		d3._stasis_head_mesh = CylinderMesh.new()
		d3._stasis_head_mesh.top_radius = 0.0
		d3._stasis_head_mesh.bottom_radius = 0.28
		d3._stasis_head_mesh.height = 0.62
		d3._stasis_head_mesh.radial_segments = 10
	if not d3._mats.has("ember_spark"):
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
		d3._mats["ember_spark"] = m_ember

	for fb_preload in ["BLAST_SMOKE", "SHOCK_DUST", "EXPLOSION", "FIRE_LOOP", "FIRE_FLUID", "SPLASH", "SMOKE"]:
		_get_flipbook_tex(fb_preload)
	_get_flipbook_6way_maps("BLAST_SMOKE")
	_get_flipbook_6way_maps("SHOCK_DUST")

func build_vfx_pools() -> void:
	if d3 == null or not is_instance_valid(d3):
		return
	_ensure_vfx_shared_resources()

	if d3.vfx_root == null or not is_instance_valid(d3.vfx_root):
		var vr := Node3D.new()
		vr.name = "VFX3D"
		d3.add_child(vr)
		d3.vfx_root = vr
	if d3.apex_fx_root == null or not is_instance_valid(d3.apex_fx_root):
		var ar := Node3D.new()
		ar.name = "ApexFX3D"
		d3.add_child(ar)
		d3.apex_fx_root = ar

	if (d3._vfx_sparks_mmi == null or not is_instance_valid(d3._vfx_sparks_mmi)) and d3._spark_mesh != null:
		var m_sp_pool := StandardMaterial3D.new()
		m_sp_pool.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m_sp_pool.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m_sp_pool.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m_sp_pool.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m_sp_pool.vertex_color_use_as_albedo = true
		m_sp_pool.render_priority = 7
		m_sp_pool.albedo_color = Color.WHITE
		d3._mats["vfx_spark_pool"] = m_sp_pool
		var mm_sp := MultiMesh.new()
		mm_sp.transform_format = MultiMesh.TRANSFORM_3D
		mm_sp.use_colors = true
		mm_sp.mesh = d3._spark_mesh
		mm_sp.instance_count = VFX_SPARKS_CAP
		mm_sp.visible_instance_count = 0
		var sp_mmi := MultiMeshInstance3D.new()
		sp_mmi.name = "VfxSparksMM3D"
		sp_mmi.multimesh = mm_sp
		sp_mmi.material_override = m_sp_pool
		sp_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sp_mmi.layers = 2
		sp_mmi.custom_aabb = AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 80.0, 400.0))
		d3.add_child(sp_mmi)
		d3._vfx_sparks_mmi = sp_mmi

	if (d3._vfx_embers_mmi == null or not is_instance_valid(d3._vfx_embers_mmi)) and d3._ember_quad_mesh != null:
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
		d3._mats["vfx_ember_pool"] = m_em_pool
		var mm_em := MultiMesh.new()
		mm_em.transform_format = MultiMesh.TRANSFORM_3D
		mm_em.use_colors = true
		mm_em.mesh = d3._ember_quad_mesh
		mm_em.instance_count = VFX_EMBERS_CAP
		mm_em.visible_instance_count = 0
		var em_mmi := MultiMeshInstance3D.new()
		em_mmi.name = "VfxEmbersMM3D"
		em_mmi.multimesh = mm_em
		em_mmi.material_override = m_em_pool
		em_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		em_mmi.layers = 2
		em_mmi.custom_aabb = AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 80.0, 400.0))
		d3.add_child(em_mmi)
		d3._vfx_embers_mmi = em_mmi

	if (d3._vfx_debris_stone_mmi == null or not is_instance_valid(d3._vfx_debris_stone_mmi)) and d3._debris_stone_mesh != null:
		var m_ds_pool := StandardMaterial3D.new()
		m_ds_pool.albedo_texture = _load_pbr_tex("res://art/pbr3d/wall_cathedral_albedo.png", true)
		m_ds_pool.albedo_color = Color.WHITE
		m_ds_pool.vertex_color_use_as_albedo = true
		m_ds_pool.roughness = 0.88
		d3._mats["vfx_debris_stone_pool"] = m_ds_pool
		var mm_ds := MultiMesh.new()
		mm_ds.transform_format = MultiMesh.TRANSFORM_3D
		mm_ds.use_colors = true
		mm_ds.mesh = d3._debris_stone_mesh
		mm_ds.instance_count = VFX_DEBRIS_CAP
		mm_ds.visible_instance_count = 0
		var ds_mmi := MultiMeshInstance3D.new()
		ds_mmi.name = "VfxDebrisStoneMM3D"
		ds_mmi.multimesh = mm_ds
		ds_mmi.material_override = m_ds_pool
		ds_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ds_mmi.layers = 2
		ds_mmi.custom_aabb = AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 80.0, 400.0))
		d3.add_child(ds_mmi)
		d3._vfx_debris_stone_mmi = ds_mmi

	if (d3._vfx_debris_wood_mmi == null or not is_instance_valid(d3._vfx_debris_wood_mmi)) and d3._debris_wood_mesh != null:
		var m_dw_pool := StandardMaterial3D.new()
		m_dw_pool.albedo_texture = _load_pbr_tex("res://art/pbr3d/wood_oak_albedo.png", true)
		m_dw_pool.albedo_color = Color.WHITE
		m_dw_pool.vertex_color_use_as_albedo = true
		m_dw_pool.roughness = 0.86
		d3._mats["vfx_debris_wood_pool"] = m_dw_pool
		var mm_dw := MultiMesh.new()
		mm_dw.transform_format = MultiMesh.TRANSFORM_3D
		mm_dw.use_colors = true
		mm_dw.mesh = d3._debris_wood_mesh
		mm_dw.instance_count = VFX_DEBRIS_CAP
		mm_dw.visible_instance_count = 0
		var dw_mmi := MultiMeshInstance3D.new()
		dw_mmi.name = "VfxDebrisWoodMM3D"
		dw_mmi.multimesh = mm_dw
		dw_mmi.material_override = m_dw_pool
		dw_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dw_mmi.layers = 2
		dw_mmi.custom_aabb = AABB(Vector3(-200.0, -20.0, -200.0), Vector3(400.0, 80.0, 400.0))
		d3.add_child(dw_mmi)
		d3._vfx_debris_wood_mmi = dw_mmi

	_ensure_attack_tele_meshes()
	if d3._fore_frame_layer == null or not is_instance_valid(d3._fore_frame_layer):
		_build_fore_frame()
	_update_fore_frame_visibility()

func step_vfx(delta: float) -> void:
	if d3 == null or not d3.active or m == null:
		return
	_sync_stasis_arrows_3d(delta)
	_sync_danger_telegraphs_3d()
	_update_sparks_3d(delta)
	_update_fire_embers_3d(delta)
	_update_scorch_decals_3d(delta)
	_update_napalm_globs_3d(delta)
	_update_debris_3d(delta)
	_update_skid_dust_3d(delta)
	_update_foundry_fx_3d(delta)
	_update_popups_3d(delta)
	_step_cinematic_fx(delta)

func sync_telegraphs(delta: float) -> void:
	if d3 == null:
		return
	_sync_brute_charge_telegraphs_3d(delta)
	_sync_attack_telegraphs_3d(delta)

func clear_floor_vfx() -> void:
	if d3 == null:
		return
	d3._apex_ring_pool.clear()
	d3._apex_tether_pool.clear()
	d3._apex_line_pool.clear()
	d3._popups_3d.clear()
	d3._flash_lights.clear()
	for k_sa in d3._stasis_arrows_3d.keys():
		var sa_d: Dictionary = d3._stasis_arrows_3d[k_sa]
		var sa_r: Variant = sa_d.get("root")
		if is_instance_valid(sa_r):
			(sa_r as Node).queue_free()
	d3._stasis_arrows_3d.clear()
	for k_dr in d3._danger_ring_nodes.keys():
		var dr_n: Variant = d3._danger_ring_nodes[k_dr]
		if is_instance_valid(dr_n):
			if (dr_n as Node).get_parent() != null:
				(dr_n as Node).get_parent().remove_child(dr_n as Node)
			(dr_n as Node).queue_free()
	d3._danger_ring_nodes.clear()
	for cn in _active_callout_nodes:
		if is_instance_valid(cn):
			if cn.get_parent() != null:
				cn.get_parent().remove_child(cn)
			cn.queue_free()
	_active_callout_nodes.clear()
	if d3.vfx_root != null and is_instance_valid(d3.vfx_root):
		for vc in d3.vfx_root.get_children():
			if is_instance_valid(vc):
				d3.vfx_root.remove_child(vc)
				vc.queue_free()
	d3._active_sparks.clear()
	d3._active_fire_embers.clear()
	d3._active_scorch_decals.clear()
	for ng_c in d3._active_napalm_globs:
		var ng_n: Variant = ng_c.get("node")
		if is_instance_valid(ng_n):
			(ng_n as Node).queue_free()
	d3._active_napalm_globs.clear()
	d3._active_debris.clear()
	for sd_c in d3._active_skid_dust:
		var sd_n: Variant = sd_c.get("node")
		if is_instance_valid(sd_n):
			(sd_n as Node).queue_free()
	d3._active_skid_dust.clear()
	if d3._vfx_sparks_mmi != null and is_instance_valid(d3._vfx_sparks_mmi) and d3._vfx_sparks_mmi.multimesh != null:
		d3._vfx_sparks_mmi.multimesh.visible_instance_count = 0
	if d3._vfx_embers_mmi != null and is_instance_valid(d3._vfx_embers_mmi) and d3._vfx_embers_mmi.multimesh != null:
		d3._vfx_embers_mmi.multimesh.visible_instance_count = 0
	if d3._vfx_debris_stone_mmi != null and is_instance_valid(d3._vfx_debris_stone_mmi) and d3._vfx_debris_stone_mmi.multimesh != null:
		d3._vfx_debris_stone_mmi.multimesh.visible_instance_count = 0
	if d3._vfx_debris_wood_mmi != null and is_instance_valid(d3._vfx_debris_wood_mmi) and d3._vfx_debris_wood_mmi.multimesh != null:
		d3._vfx_debris_wood_mmi.multimesh.visible_instance_count = 0
	for fx_c in d3._active_foundry_fx:
		var fm_c: Variant = fx_c.get("mat")
		if fm_c is ShaderMaterial:
			(fm_c as ShaderMaterial).set_shader_parameter("gi_tex", null)
	d3._active_foundry_fx.clear()
	_release_all_flume_foam_mats()
	_release_all_foundry_ring_mats()
	d3._brute_charge_lanes.clear()
	d3._attack_tele_slots.clear()
	d3._lingering_steam_timer = 0.0
	d3._lingering_steam_accum = 0.0
	reset_visual_neuro_state()

func dispose() -> void:
	if d3 == null:
		m = null
		return
	for fx_c in d3._active_foundry_fx:
		var fm_c: Variant = fx_c.get("mat")
		if fm_c is ShaderMaterial:
			(fm_c as ShaderMaterial).set_shader_parameter("gi_tex", null)
	d3._active_foundry_fx.clear()
	_release_all_flume_foam_mats()
	for fm_s in d3._flume_splash_mat_all:
		if fm_s != null:
			fm_s.set_shader_parameter("flipbook_tex", null)
	for fm_m in d3._flume_mist_mat_all:
		if fm_m != null:
			fm_m.set_shader_parameter("flipbook_tex", null)
			fm_m.set_shader_parameter("light_pos_tex", null)
			fm_m.set_shader_parameter("light_neg_tex", null)
			fm_m.set_shader_parameter("gi_tex", null)
	d3._flume_splash_mat_free.clear()
	d3._flume_splash_mat_all.clear()
	d3._flume_mist_mat_free.clear()
	d3._flume_mist_mat_all.clear()
	if d3._flume_foam_fb_mat != null:
		d3._flume_foam_fb_mat.albedo_texture = null
	d3._flume_foam_fb_mat = null
	d3._flume_foam_fb_tex = null
	d3._foundry_ring_mat_free.clear()
	d3._foundry_ring_mat_all.clear()
	if d3._foundry_ring_fb_mat != null:
		d3._foundry_ring_fb_mat.albedo_texture = null
	d3._foundry_ring_fb_mat = null
	d3._foundry_ring_fb_tex = null
	d3._lingering_steam_timer = 0.0
	d3._lingering_steam_accum = 0.0

	d3._flipbook_tex_cache.clear()
	d3._flipbook_is_6x6.clear()
	d3._flipbook_6way_cache.clear()
	for k_dr in d3._danger_ring_nodes.keys():
		var dr_n: Variant = d3._danger_ring_nodes[k_dr]
		if is_instance_valid(dr_n):
			if (dr_n as Node).get_parent() != null:
				(dr_n as Node).get_parent().remove_child(dr_n as Node)
			(dr_n as Node).queue_free()
	d3._danger_ring_nodes.clear()
	for cn in _active_callout_nodes:
		if is_instance_valid(cn):
			if cn.get_parent() != null:
				cn.get_parent().remove_child(cn)
			cn.queue_free()
	_active_callout_nodes.clear()
	if d3.vfx_root != null and is_instance_valid(d3.vfx_root):
		for vc in d3.vfx_root.get_children():
			if is_instance_valid(vc):
				d3.vfx_root.remove_child(vc)
				vc.queue_free()
	d3._stasis_arrows_3d.clear()
	d3._active_sparks.clear()
	d3._active_fire_embers.clear()
	d3._active_scorch_decals.clear()
	for ng_c in d3._active_napalm_globs:
		var ng_n: Variant = ng_c.get("node")
		if is_instance_valid(ng_n):
			(ng_n as Node).queue_free()
	d3._active_napalm_globs.clear()
	d3._active_debris.clear()
	for sd_c in d3._active_skid_dust:
		var sd_n: Variant = sd_c.get("node")
		if is_instance_valid(sd_n):
			(sd_n as Node).queue_free()
	d3._active_skid_dust.clear()
	d3._popups_3d.clear()
	d3._flash_lights.clear()
	d3._apex_ring_pool.clear()
	d3._apex_tether_pool.clear()
	d3._apex_line_pool.clear()
	d3._apex_ring_mesh = null
	d3._apex_tether_mesh = null
	d3._apex_line_mesh = null
	d3._brute_charge_lanes.clear()
	d3._attack_tele_slots.clear()
	d3._tele_wedge_fill_mesh = null
	d3._tele_wedge_rim_mesh = null
	d3._tele_bash_fill_mesh = null
	d3._tele_bash_rim_mesh = null
	d3._tele_disc_fill_mesh = null
	d3._tele_ring_rim_mesh = null
	d3._stasis_shaft_mesh = null
	d3._stasis_head_mesh = null
	d3._skid_dust_mesh = null
	d3._explosion_core_mesh = null
	d3._fireball_mesh = null
	d3._ember_quad_mesh = null
	d3._scorch_quad_mesh = null
	d3._slash_ribbon_mesh = null
	d3._spark_mesh = null
	d3._debris_wood_mesh = null
	d3._debris_stone_mesh = null
	d3._debris_wood_mat = null
	d3._debris_stone_mat = null
	d3._vfx_unit_quad = null
	if d3._vfx_sparks_mmi != null and is_instance_valid(d3._vfx_sparks_mmi) and d3._vfx_sparks_mmi.multimesh != null:
		d3._vfx_sparks_mmi.multimesh.visible_instance_count = 0
	if d3._vfx_embers_mmi != null and is_instance_valid(d3._vfx_embers_mmi) and d3._vfx_embers_mmi.multimesh != null:
		d3._vfx_embers_mmi.multimesh.visible_instance_count = 0
	if d3._vfx_debris_stone_mmi != null and is_instance_valid(d3._vfx_debris_stone_mmi) and d3._vfx_debris_stone_mmi.multimesh != null:
		d3._vfx_debris_stone_mmi.multimesh.visible_instance_count = 0
	if d3._vfx_debris_wood_mmi != null and is_instance_valid(d3._vfx_debris_wood_mmi) and d3._vfx_debris_wood_mmi.multimesh != null:
		d3._vfx_debris_wood_mmi.multimesh.visible_instance_count = 0
	d3._vfx_sparks_mmi = null
	d3._vfx_embers_mmi = null
	d3._vfx_debris_stone_mmi = null
	d3._vfx_debris_wood_mmi = null

	for fd_c in d3._fore_frame_rects:
		var tr_c: Variant = fd_c.get("ctrl")
		if tr_c is TextureRect and is_instance_valid(tr_c):
			(tr_c as TextureRect).texture = null
	d3._fore_frame_rects.clear()
	d3._fore_frame_textures.clear()
	d3._fore_frame_ctrl = null
	if d3._fore_frame_layer != null and is_instance_valid(d3._fore_frame_layer):
		if d3._fore_frame_layer.get_parent() != null:
			d3._fore_frame_layer.get_parent().remove_child(d3._fore_frame_layer)
		d3._fore_frame_layer.queue_free()
	d3._fore_frame_layer = null

	d3 = null
	m = null

# ==============================================================================
# Flipbook Texture Cache, 6-Way Smoke Lighting & Flash Light Helpers
# ==============================================================================

func _get_flipbook_tex(kind: String) -> Texture2D:
	if d3 == null:
		return null
	if d3._flipbook_tex_cache.has(kind):
		return d3._flipbook_tex_cache[kind] as Texture2D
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
	d3._flipbook_is_6x6[kind] = fname.ends_with("_6x6.png")
	var tex: Texture2D = null
	if fname != "":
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
	d3._flipbook_tex_cache[kind] = tex
	return tex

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
	if d3 == null:
		return {"lpos": null, "lneg": null}
	if d3._flipbook_6way_cache.has(kind):
		return d3._flipbook_6way_cache[kind] as Dictionary
	var base: String = ""
	match kind:
		"SMOKE":
			if bool(d3._flipbook_is_6x6.get("SMOKE", _asset_exists("res://art/vfx/vfx_smoke_plume_6x6.png"))):
				base = "res://art/vfx/vfx_smoke_plume_6x6"
		"BLAST_SMOKE":
			base = "res://art/vfx/vfx_blast_smoke_6x6"
		"SHOCK_DUST":
			if bool(d3._flipbook_is_6x6.get("SHOCK_DUST", _asset_exists("res://art/vfx/vfx_shock_dust_6x6.png"))):
				base = "res://art/vfx/vfx_shock_dust_6x6"
	var out: Dictionary = {"lpos": null, "lneg": null}
	if base != "":
		var lp_p: String = base + "_lpos.png"
		var ln_p: String = base + "_lneg.png"
		if _asset_exists(lp_p) and _asset_exists(ln_p):
			out["lpos"] = _load_optional_vfx_tex(lp_p)
			out["lneg"] = _load_optional_vfx_tex(ln_p)
	d3._flipbook_6way_cache[kind] = out
	return out

func _bind_6way_smoke_params(mat: ShaderMaterial, kind: String) -> void:
	if mat == null or d3 == null:
		return
	var map_sz_3d := Vector2(float(maxi(1, d3._fov_w)) * TILE_3D, float(maxi(1, d3._fov_h)) * TILE_3D)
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
		mat.set_shader_parameter("smoke_key_col", d3.key_light.light_color if d3.key_light != null else Color(0.72, 0.84, 1.0))
	else:
		mat.set_shader_parameter("use_6way_light", false)

func _spawn_flipbook_at_pos3(kind: String, pos3: Vector3, sz_3d: float, duration: float, tint: Color = Color.WHITE, hdr: float = 1.85, spin_rad: float = 0.0, rise_y: float = 0.0, delay: float = 0.0, render_prio: int = 6) -> void:
	if d3 == null or not d3.active or d3.vfx_root == null or d3._flipbook_shader == null:
		return
	var tex: Texture2D = _get_flipbook_tex(kind)
	if tex == null:
		return
	var is_6x6: bool = bool(d3._flipbook_is_6x6.get(kind, (kind in ["EXPLOSION", "FIRE_LOOP", "BLAST_SMOKE"]) and tex.get_width() >= 1000))
	var grid_n: float = 6.0 if is_6x6 else 4.0
	var mi := MeshInstance3D.new()
	mi.mesh = d3._vfx_unit_quad if d3._vfx_unit_quad != null else QuadMesh.new()
	mi.position = pos3
	mi.scale = Vector3(sz_3d, sz_3d, 1.0)
	mi.visible = (delay <= 0.001)
	var fmat := ShaderMaterial.new()
	if kind == "BLAST_SMOKE" and d3._blast_smoke_shader != null:
		fmat.shader = d3._blast_smoke_shader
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
		fmat.shader = d3._flipbook_shader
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
	d3.vfx_root.add_child(mi)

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
	if d3 == null or not d3.active or d3.vfx_root == null or d3._flipbook_shader == null:
		return
	var sz_3d: float = clampf(size_px * SCALE_2D_TO_3D * 0.88, 1.3, 6.8)
	var pos3 := Vector3(sim_wpos.x * SCALE_2D_TO_3D, _sample_height_3d(sim_wpos) + sz_3d * 0.40, sim_wpos.y * SCALE_2D_TO_3D)
	var eff_hdr: float = maxf(hdr, 2.15) if kind == "EXPLOSION" else hdr
	_spawn_flipbook_at_pos3(kind, pos3, sz_3d, duration, tint, eff_hdr, randf_range(-0.22, 0.22), 0.55 if kind == "EXPLOSION" else 0.15, 0.0, 6)
	if kind == "SPLASH":
		_inject_water_impulse_3d(sim_wpos, 2.25, -0.46, 0.42, 0.58)
		_stamp_history_wet(sim_wpos, 1.55, 0.88)
	if kind in ["EXPLOSION", "IMPACT"]:
		spawn_flash_light_3d(pos3 + Vector3(0.0, 0.6, 0.0), Color(1.0, 0.60, 0.18) if kind == "EXPLOSION" else tint, 7.5 if kind == "EXPLOSION" else 3.2, 0.34)

func spawn_flash_light_3d(pos3: Vector3, col: Color, energy: float = 4.0, dur: float = 0.28, light_range: float = 16.0) -> void:
	if d3 == null or not d3.active:
		return
	d3._flash_lights.append({"pos": pos3, "col": col, "energy": energy, "ttl": dur, "max_ttl": dur, "range": light_range})

func spawn_impact_flash_55ms(world_pos: Vector3, energy: float = 3.2) -> void:
	if d3 == null or not d3.active:
		return
	var e_clamped: float = clampf(energy, 0.5, 6.5)
	spawn_flash_light_3d(world_pos, Color(1.0, 0.92, 0.78), e_clamped, 0.055, 14.0)

# ==============================================================================
# Water, Flume Foam/Glint, Steam & Piston FX
# ==============================================================================

func spawn_water_splash_3d(sim_wpos: Vector2, big: bool = false) -> void:
	if d3 == null or not d3.active or m == null:
		return
	_stamp_history_wet(sim_wpos, 1.45 if big else 0.72, 0.85 if big else 0.55)
	_inject_water_impulse_3d(
		sim_wpos,
		1.45 if big else 0.34,
		-0.36 if big else -0.16,
		0.32 if big else 0.14,
		0.38 if big else 0.03,
		Vector2.ZERO
	)
	if big and d3.vfx_root != null and d3._flipbook_shader != null:
		var sz_3d: float = randf_range(2.45, 2.95)
		var base_y: float = _sample_height_3d(sim_wpos)
		var pos3 := Vector3(sim_wpos.x * SCALE_2D_TO_3D, base_y + sz_3d * 0.30, sim_wpos.y * SCALE_2D_TO_3D)
		_spawn_flipbook_at_pos3("SPLASH", pos3, sz_3d, 0.52, Color(0.92, 0.97, 1.0, 0.96), 1.30, randf_range(-0.18, 0.18), 0.24, 0.0, 6)
		_spawn_flipbook_at_pos3("SPLASH", pos3 + Vector3(randf_range(-0.22, 0.22), -0.08, randf_range(-0.22, 0.22)), sz_3d * 0.72, 0.44, Color(0.86, 0.95, 1.0, 0.86), 1.22, randf_range(-0.4, 0.4), 0.32, 0.04, 6)
		spawn_water_droplets_3d(Vector3(pos3.x, base_y + 0.18, pos3.z), base_y + 0.08, 16)

func spawn_water_droplets_3d(origin3: Vector3, floor_y: float, count: int = 14) -> void:
	if d3 == null or not d3.active or d3._vfx_sparks_mmi == null:
		return
	var n_dr: int = clampi(count, 4, 24)
	for _i in range(n_dr):
		if d3._active_sparks.size() >= VFX_SPARKS_CAP:
			d3._active_sparks.pop_front()
		var ang: float = randf() * TAU
		var spd: float = randf_range(1.6, 4.4)
		d3._active_sparks.append({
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

func _release_foundry_fx_entry(entry: Dictionary) -> void:
	if d3 == null:
		return
	var pool_tag: String = str(entry.get("foam_pool", ""))
	if pool_tag != "":
		var pm: Variant = entry.get("mat")
		if pm is ShaderMaterial:
			if pool_tag == "SPLASH" and not d3._flume_splash_mat_free.has(pm):
				d3._flume_splash_mat_free.append(pm as ShaderMaterial)
			elif pool_tag == "MIST" and not d3._flume_mist_mat_free.has(pm):
				var pm_m := pm as ShaderMaterial
				pm_m.set_shader_parameter("hdr_boost", 1.0)
				pm_m.set_shader_parameter("soft_depth", 0.36)
				pm_m.set_shader_parameter("tint", Color(0.80, 0.93, 1.0, 0.36))
				d3._flume_mist_mat_free.append(pm_m)
			elif pool_tag == "RING" and not d3._foundry_ring_mat_free.has(pm):
				d3._foundry_ring_mat_free.append(pm as ShaderMaterial)
		entry["foam_pool"] = ""

func _release_all_flume_foam_mats() -> void:
	if d3 == null:
		return
	d3._flume_splash_mat_free.clear()
	for fm_s in d3._flume_splash_mat_all:
		if fm_s != null:
			d3._flume_splash_mat_free.append(fm_s)
	d3._flume_mist_mat_free.clear()
	for fm_m in d3._flume_mist_mat_all:
		if fm_m != null:
			d3._flume_mist_mat_free.append(fm_m)

func _acquire_flume_foam_mat(is_mist: bool) -> ShaderMaterial:
	if d3 == null or d3._flipbook_shader == null:
		return null
	var free_arr: Array[ShaderMaterial] = d3._flume_mist_mat_free if is_mist else d3._flume_splash_mat_free
	var all_arr: Array[ShaderMaterial] = d3._flume_mist_mat_all if is_mist else d3._flume_splash_mat_all
	if not free_arr.is_empty():
		return free_arr.pop_back() as ShaderMaterial
	if all_arr.size() >= FLUME_FOAM_MAT_POOL_CAP:
		return null
	var kind_k: String = "SMOKE" if is_mist else "SPLASH"
	var tex: Texture2D = _get_flipbook_tex(kind_k)
	if tex == null:
		return null
	var grid_n: float = 6.0 if bool(d3._flipbook_is_6x6.get(kind_k, tex.get_width() >= 1000)) else 4.0
	var sm := ShaderMaterial.new()
	sm.shader = d3._flipbook_shader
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
	if d3._flume_foam_fb_mat != null:
		return d3._flume_foam_fb_mat
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.86, 0.96, 1.0, 0.65), Color(0.82, 0.95, 1.0, 0.28), Color(0.80, 0.94, 1.0, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.52, 1.0])
	d3._flume_foam_fb_tex = GradientTexture2D.new()
	d3._flume_foam_fb_tex.gradient = grad
	d3._flume_foam_fb_tex.fill = GradientTexture2D.FILL_RADIAL
	d3._flume_foam_fb_tex.fill_from = Vector2(0.5, 0.5)
	d3._flume_foam_fb_tex.fill_to = Vector2(0.5, 0.0)
	d3._flume_foam_fb_tex.width = 32
	d3._flume_foam_fb_tex.height = 32
	d3._flume_foam_fb_mat = StandardMaterial3D.new()
	d3._flume_foam_fb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	d3._flume_foam_fb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	d3._flume_foam_fb_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	d3._flume_foam_fb_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	d3._flume_foam_fb_mat.billboard_keep_scale = true
	d3._flume_foam_fb_mat.albedo_texture = d3._flume_foam_fb_tex
	d3._flume_foam_fb_mat.albedo_color = Color(0.86, 0.97, 1.0, 0.62)
	return d3._flume_foam_fb_mat

func _push_foundry_fx_entry(entry: Dictionary) -> void:
	if d3 == null:
		return
	while d3._active_foundry_fx.size() >= FOUNDRY_FX_CAP:
		var old_fx: Dictionary = d3._active_foundry_fx.pop_front()
		_release_foundry_fx_entry(old_fx)
		var old_n: Variant = old_fx.get("node")
		if is_instance_valid(old_n):
			(old_n as Node).queue_free()
	d3._active_foundry_fx.append(entry)

func _update_foundry_fx_3d(delta: float) -> void:
	if d3 == null:
		return
	if d3._lingering_steam_timer > 0.0:
		d3._lingering_steam_timer = maxf(0.0, d3._lingering_steam_timer - delta)
		if d3.active and d3.vfx_root != null and delta > 0.0:
			d3._lingering_steam_accum -= delta
			if d3._lingering_steam_accum <= 0.0:
				d3._lingering_steam_accum = randf_range(0.45, 0.72)
				var a_st: float = clampf(lerpf(0.06, 0.20, d3._lingering_steam_timer / 8.0), 0.04, 0.22)
				var off_st := Vector3(randf_range(-4.8, 4.8), randf_range(0.35, 1.35), randf_range(-3.6, 3.6))
				_spawn_foundry_steam_puff_3d(
					d3._lingering_steam_center_3d + off_st,
					Vector3(randf_range(-0.35, 0.35), randf_range(0.28, 0.48), randf_range(-0.25, 0.25)),
					Color(0.84, 0.88, 0.92, a_st),
					Vector3(2.0, 1.8, 1.0),
					Vector3(4.6, 4.0, 1.0),
					2.8
				)
	if d3._active_foundry_fx.is_empty():
		return
	for i in range(d3._active_foundry_fx.size() - 1, -1, -1):
		var fx: Dictionary = d3._active_foundry_fx[i]
		var nd: Variant = fx.get("node")
		fx["t"] = float(fx.get("t", 0.0)) + delta
		var t: float = float(fx["t"])
		var dur: float = maxf(0.05, float(fx.get("dur", 0.55)))
		if not is_instance_valid(nd) or t >= dur:
			_release_foundry_fx_entry(fx)
			if is_instance_valid(nd):
				(nd as Node).queue_free()
			d3._active_foundry_fx.remove_at(i)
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
			var flk_p: float = 0.90 + 0.14 * sin(d3._time * 18.0 + float(i) * 1.9)
			sc_cur.x *= flk_p
			sc_cur.z *= flk_p
			sc_cur.y *= (0.94 + 0.10 * cos(d3._time * 14.0 + float(i) * 2.3))
		elif kind == "GLINT":
			var gl_p: float = 0.90 + 0.16 * sin(d3._time * 26.0 + float(i) * 2.1)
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
	if d3._flipbook_shader != null:
		var tex: Texture2D = _get_flipbook_tex(kind_k)
		if tex != null:
			var grid_n: float = 6.0 if bool(d3._flipbook_is_6x6.get(kind_k, tex.get_width() >= 1000)) else 4.0
			var sm := ShaderMaterial.new()
			sm.shader = d3._flipbook_shader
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

func _release_all_foundry_ring_mats() -> void:
	if d3 == null:
		return
	d3._foundry_ring_mat_free.clear()
	for rm_f in d3._foundry_ring_mat_all:
		if rm_f != null:
			d3._foundry_ring_mat_free.append(rm_f)

func _acquire_foundry_ring_mat() -> ShaderMaterial:
	if d3 == null or d3._shockwave_shader == null:
		return null
	if not d3._foundry_ring_mat_free.is_empty():
		return d3._foundry_ring_mat_free.pop_back() as ShaderMaterial
	if d3._foundry_ring_mat_all.size() >= FOUNDRY_RING_MAT_POOL_CAP:
		return null
	var sm := ShaderMaterial.new()
	sm.shader = d3._shockwave_shader
	sm.render_priority = 6
	sm.set_shader_parameter("implode_mode", 0.0)
	sm.set_shader_parameter("progress", 0.0)
	d3._foundry_ring_mat_all.append(sm)
	return sm

func _get_foundry_ring_fallback_mat() -> StandardMaterial3D:
	if d3._foundry_ring_fb_mat != null:
		return d3._foundry_ring_fb_mat
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.0), Color(1.0, 1.0, 1.0, 0.0), Color(1.0, 1.0, 1.0, 0.65), Color(1.0, 1.0, 1.0, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.72, 0.88, 1.0])
	d3._foundry_ring_fb_tex = GradientTexture2D.new()
	d3._foundry_ring_fb_tex.gradient = grad
	d3._foundry_ring_fb_tex.fill = GradientTexture2D.FILL_RADIAL
	d3._foundry_ring_fb_tex.fill_from = Vector2(0.5, 0.5)
	d3._foundry_ring_fb_tex.fill_to = Vector2(0.5, 0.0)
	d3._foundry_ring_fb_tex.width = 64
	d3._foundry_ring_fb_tex.height = 64
	d3._foundry_ring_fb_mat = StandardMaterial3D.new()
	d3._foundry_ring_fb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	d3._foundry_ring_fb_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	d3._foundry_ring_fb_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	d3._foundry_ring_fb_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	d3._foundry_ring_fb_mat.vertex_color_use_as_albedo = false
	d3._foundry_ring_fb_mat.render_priority = 6
	d3._foundry_ring_fb_mat.albedo_texture = d3._foundry_ring_fb_tex
	d3._foundry_ring_fb_mat.albedo_color = Color(0.80, 0.86, 0.90, 0.28)
	return d3._foundry_ring_fb_mat

func _spawn_foundry_steam_puff_3d(pos3: Vector3, vel3: Vector3, tint_c: Color, base_sc: Vector3, end_sc: Vector3, dur: float = 0.65) -> void:
	if d3 == null or d3.vfx_root == null or not is_instance_valid(d3.vfx_root):
		return
	if d3._vfx_unit_quad == null:
		d3._vfx_unit_quad = QuadMesh.new()
		d3._vfx_unit_quad.size = Vector2(1.0, 1.0)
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
		if d3._flume_mist_mat_all.size() >= FLUME_FOAM_MAT_POOL_CAP:
			return
		mat_use = _get_flume_foam_fallback_mat()
	var smi := MeshInstance3D.new()
	smi.mesh = d3._vfx_unit_quad
	smi.position = pos3
	smi.material_override = mat_use
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smi.layers = 2
	d3.vfx_root.add_child(smi)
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
	if d3 == null or d3.vfx_root == null or not is_instance_valid(d3.vfx_root):
		return
	if d3._vfx_unit_quad == null:
		d3._vfx_unit_quad = QuadMesh.new()
		d3._vfx_unit_quad.size = Vector2(1.0, 1.0)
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
		if d3._foundry_ring_mat_all.size() >= FOUNDRY_RING_MAT_POOL_CAP:
			return
		mat_use = _get_foundry_ring_fallback_mat()
	var rmi := MeshInstance3D.new()
	rmi.mesh = d3._vfx_unit_quad
	rmi.position = pos3
	rmi.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
	rmi.material_override = mat_use
	rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rmi.layers = 2
	d3.vfx_root.add_child(rmi)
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

func trigger_furnace_overstoke_fx_3d(world_2d_pos: Vector2) -> void:
	if d3 == null:
		return
	d3._overstoke_fx_timer = 6.5
	_mark_gi_dirty(false)
	var orig_y3: float = _sample_height_3d(world_2d_pos)
	var orig_3d := Vector3(world_2d_pos.x * SCALE_2D_TO_3D, orig_y3 + 1.6, world_2d_pos.y * SCALE_2D_TO_3D)
	d3._lingering_steam_timer = 8.0
	d3._lingering_steam_accum = 0.30
	d3._lingering_steam_center_3d = orig_3d
	for cb_ls in d3._level_data.get("casting_beds", []):
		if cb_ls is Dictionary and bool((cb_ls as Dictionary).get("is_colossus_mold", false)):
			var mp_ls: Vector2i = (cb_ls as Dictionary).get("pos", Vector2i(28, 11))
			d3._lingering_steam_center_3d = Builder.grid_to_3d_center(mp_ls, int(m.elevation.get(mp_ls, 2))) + Vector3(0.0, 0.65, 0.0) if m != null else orig_3d
			break
	spawn_flash_light_3d(orig_3d, Color(1.0, 0.68, 0.24), 6.0, 0.72, 17.0)
	if d3.vfx_root == null:
		return
	if d3._vfx_unit_quad == null:
		d3._vfx_unit_quad = QuadMesh.new()
		d3._vfx_unit_quad.size = Vector2(1.0, 1.0)

	var plume_pts: Array[Vector3] = []
	for fp_o in d3._foundry_furnace_positions:
		var fp_gp := Vector2i(int(floor(fp_o.x / TILE_3D)), int(floor(fp_o.z / TILE_3D)))
		if m == null or m.intro_pan_active or m.is_tile_known(fp_gp) or m.is_tile_known(fp_gp + Vector2i(0, 1)) or m.is_tile_known(fp_gp + Vector2i(0, 2)):
			plume_pts.append(fp_o)
	if plume_pts.is_empty():
		for bf_o in d3._level_data.get("blast_furnaces", []):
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
		var fire_specs := [
			[Vector3(0.0, 2.05, -0.22), Color(1.0, 0.56, 0.16, 0.56), 0.72, Vector3(1.85, 2.45, 1.0), Vector3(3.10, 4.35, 1.0), 0.62, 2.55],
			[Vector3(0.08, 3.25, -0.26), Color(1.0, 0.72, 0.28, 0.42), 0.68, Vector3(1.45, 2.05, 1.0), Vector3(2.55, 3.65, 1.0), 0.82, 2.95],
		]
		for fs in fire_specs:
			var fmat: Material = _make_foundry_flipbook_mat("FIRE_LOOP", fs[1] as Color, float(fs[2]), 0.52, true)
			var fmi := MeshInstance3D.new()
			fmi.mesh = d3._vfx_unit_quad
			fmi.position = fp_p + (fs[0] as Vector3)
			fmi.material_override = fmat
			fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			fmi.layers = 2
			d3.vfx_root.add_child(fmi)
			_push_foundry_fx_entry({
				"node": fmi, "mat": fmat, "vel": Vector3(0.0, float(fs[5]), 0.0),
				"t": 0.0, "dur": float(fs[6]), "kind": "PLUME",
				"base_sc": fs[3] as Vector3, "end_sc": fs[4] as Vector3, "base_alpha": (fs[1] as Color).a,
			})
		for sk_i in range(2):
			var sm_mat: Material = _make_foundry_flipbook_mat("SMOKE", Color(0.72, 0.62, 0.56, 0.42 - float(sk_i) * 0.08), 0.85, 0.68, false)
			var smi := MeshInstance3D.new()
			smi.mesh = d3._vfx_unit_quad
			smi.position = fp_p + Vector3((float(sk_i) - 0.5) * 0.36, 3.15 + float(sk_i) * 1.15, -0.30)
			smi.material_override = sm_mat
			smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			smi.layers = 2
			d3.vfx_root.add_child(smi)
			_push_foundry_fx_entry({
				"node": smi, "mat": sm_mat, "vel": Vector3((float(sk_i) - 0.5) * 0.25, 0.95 + float(sk_i) * 0.22, 0.0),
				"t": 0.0, "dur": 3.1 + float(sk_i) * 0.45, "kind": "PLUME",
				"base_sc": Vector3(1.8, 1.8, 1.0), "end_sc": Vector3(4.2, 4.0, 1.0), "base_alpha": 0.42 - float(sk_i) * 0.08,
			})
		if d3.active:
			spawn_explosion_sparks_3d(fp_p + Vector3(0.0, 2.4, 0.2), fp_p.y, 12, 1.35)

func trigger_thermal_shock_fx_3d(world_2d_pos: Vector2) -> void:
	if d3 == null:
		return
	d3._overstoke_fx_timer = maxf(d3._overstoke_fx_timer, 3.5)
	_stamp_history_scorch(world_2d_pos, 2.4, 0.92, 1.0)
	_stamp_history_wet(world_2d_pos, 3.0, 0.85)
	_mark_gi_dirty(true)
	var base_y3: float = _sample_height_3d(world_2d_pos)
	var center3 := Vector3(world_2d_pos.x * SCALE_2D_TO_3D, base_y3 + 0.22, world_2d_pos.y * SCALE_2D_TO_3D)
	d3._lingering_steam_timer = maxf(d3._lingering_steam_timer, 8.0)
	d3._lingering_steam_accum = 0.15
	d3._lingering_steam_center_3d = center3
	spawn_flash_light_3d(center3 + Vector3(0.0, 1.8, 0.0), Color(0.68, 0.88, 0.98), 6.2, 0.78, 20.0)
	if d3.vfx_root == null:
		return
	if d3._vfx_unit_quad == null:
		d3._vfx_unit_quad = QuadMesh.new()
		d3._vfx_unit_quad.size = Vector2(1.0, 1.0)

	var rmi := MeshInstance3D.new()
	rmi.mesh = d3._vfx_unit_quad
	rmi.position = center3
	rmi.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
	rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rmi.layers = 2
	var rmat_use: Material
	var ring_base_sc := Vector3(13.5, 13.5, 1.0)
	var ring_end_sc := Vector3(15.0, 15.0, 1.0)
	if d3._shockwave_shader != null:
		var sm_r := ShaderMaterial.new()
		sm_r.shader = d3._shockwave_shader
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
	d3.vfx_root.add_child(rmi)
	_push_foundry_fx_entry({
		"node": rmi, "mat": rmat_use, "vel": Vector3(0.0, 0.14, 0.0),
		"t": 0.0, "dur": 1.35, "kind": "SHOCK_RING",
		"base_sc": ring_base_sc, "end_sc": ring_end_sc, "base_alpha": 0.38,
	})

	var c_mat: Material = _make_foundry_flipbook_mat("SMOKE", Color(0.76, 0.88, 0.96, 0.44), 0.86, 0.72, false)
	var dmi := MeshInstance3D.new()
	dmi.mesh = d3._vfx_unit_quad
	dmi.position = center3 + Vector3(0.0, 0.85, 0.0)
	dmi.material_override = c_mat
	dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dmi.layers = 2
	d3.vfx_root.add_child(dmi)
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
		lmi.mesh = d3._vfx_unit_quad
		lmi.position = center3 + Vector3(ld.x * 1.15, 0.65, ld.y * 1.15)
		lmi.material_override = lmat
		lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lmi.layers = 2
		d3.vfx_root.add_child(lmi)
		_push_foundry_fx_entry({
			"node": lmi, "mat": lmat, "vel": Vector3(ld.x * 2.05, 1.05, ld.y * 2.05),
			"t": 0.0, "dur": 1.50 + float(li) * 0.08, "kind": "STEAM_DOME",
			"base_sc": Vector3(1.8, 1.6, 1.0), "end_sc": Vector3(4.8, 4.0, 1.0), "base_alpha": 0.38,
		})

func spawn_flume_foam_burst_3d(world_2d_pos: Vector2, elev_y3: float = -99.0) -> void:
	if d3 == null or d3.vfx_root == null:
		return
	var y3: float = elev_y3 if elev_y3 > -90.0 else _sample_height_3d(world_2d_pos)
	var origin3 := Vector3(world_2d_pos.x * SCALE_2D_TO_3D, y3 + 0.24, world_2d_pos.y * SCALE_2D_TO_3D)
	if d3._vfx_unit_quad == null:
		d3._vfx_unit_quad = QuadMesh.new()
		d3._vfx_unit_quad.size = Vector2(1.0, 1.0)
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
			if (is_mist and d3._flume_mist_mat_all.size() >= FLUME_FOAM_MAT_POOL_CAP) or (not is_mist and d3._flume_splash_mat_all.size() >= FLUME_FOAM_MAT_POOL_CAP):
				continue
			mat_use = _get_flume_foam_fallback_mat()
		var fmi := MeshInstance3D.new()
		fmi.mesh = d3._vfx_unit_quad
		fmi.position = origin3 + Vector3(cos(ang) * (0.14 if is_mist else 0.22), randf_range(0.04, 0.22), sin(ang) * (0.14 if is_mist else 0.22))
		fmi.material_override = mat_use
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fmi.layers = 2
		d3.vfx_root.add_child(fmi)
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
	if d3 == null:
		return
	var y3: float = elev_y3 if elev_y3 >= -50.0 else _sample_height_3d(world_2d_pos)
	var center3 := Vector3(world_2d_pos.x * SCALE_2D_TO_3D, y3 + 0.20, world_2d_pos.y * SCALE_2D_TO_3D)
	spawn_flash_light_3d(center3 + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.88, 0.42), 5.2, 0.42, 11.0)
	if d3.vfx_root == null:
		return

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
	d3.vfx_root.add_child(or_mi)
	_push_foundry_fx_entry({
		"node": or_mi, "mat": or_mat, "vel": Vector3(0.0, 0.22, 0.0),
		"t": 0.0, "dur": 0.60, "kind": "GLINT",
		"base_sc": Vector3(0.45, 0.8, 0.45), "end_sc": Vector3(2.35, 1.0, 2.35), "base_alpha": 0.94,
	})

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
	d3.vfx_root.add_child(ir_mi)
	_push_foundry_fx_entry({
		"node": ir_mi, "mat": ir_mat, "vel": Vector3(0.0, 0.30, 0.0),
		"t": 0.0, "dur": 0.60, "kind": "GLINT",
		"base_sc": Vector3(0.35, 0.9, 0.35), "end_sc": Vector3(1.65, 1.1, 1.65), "base_alpha": 0.96,
	})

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
	d3.vfx_root.add_child(bm_mi)
	_push_foundry_fx_entry({
		"node": bm_mi, "mat": bm_mat, "vel": Vector3(0.0, 0.45, 0.0),
		"t": 0.0, "dur": 0.60, "kind": "GLINT",
		"base_sc": Vector3(0.65, 0.40, 0.65), "end_sc": Vector3(1.40, 1.25, 1.40), "base_alpha": 0.88,
	})

func spawn_piston_slam_fx_3d(tile_pos: Vector2i, is_windup_puff: bool = false) -> void:
	if m == null or d3 == null or d3.vfx_root == null:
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
		if d3.active:
			_spawn_callout_sparks_3d(c3 + Vector3(0.0, 0.18, 0.0), ey, 7, Color(1.0, 0.62, 0.18), Color(1.0, 0.82, 0.38), true, Vector2.RIGHT, PI, 2.4, 5.2, 1.8, 4.0, 0.28, 0.46, 1.05, 0.95, 1.25, 1.38)
		_spawn_foundry_ripple_ring_3d(c3 + Vector3(0.0, 0.055, 0.0), 2.8, 4.2, 0.42, Vector3(0.68, 0.60, 0.52), 0.48, true, 0.26)
		_trigger_c4_shudder_and_bats(c3, 0.65, false)

# ==============================================================================
# Pooled Brute Charge Lanes & Attack Telegraphs (Strict Pool Caps 3 & 6)
# ==============================================================================

func _ensure_brute_charge_lane(idx: int) -> Dictionary:
	while d3._brute_charge_lanes.size() <= idx:
		var lane_i: int = d3._brute_charge_lanes.size()
		var l_root := Node3D.new()
		l_root.name = "BruteChargeLane_%d" % lane_i
		l_root.visible = false
		d3.vfx_root.add_child(l_root)

		var r_mat: Material = null
		if d3._attack_tele_shader != null:
			var r_sm := ShaderMaterial.new()
			r_sm.shader = d3._attack_tele_shader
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

		d3._brute_charge_lanes.append({
			"root": l_root,
			"ribbon": rib,
			"rail_l": rail_l,
			"rail_r": rail_r,
			"chevrons": chevrons,
			"ribbon_mat": r_mat,
			"rail_mat": rail_mat,
			"chev_mat": chev_mat,
		})
	return d3._brute_charge_lanes[idx]

func _sync_brute_charge_telegraphs_3d(_delta: float) -> void:
	if d3 == null or not d3.active or m == null or d3.vfx_root == null:
		if d3 != null:
			for ln_h in d3._brute_charge_lanes:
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
		l_root.position = Vector3(ew.x * SCALE_2D_TO_3D, _sample_height_3d(ew) + 0.06, ew.y * SCALE_2D_TO_3D)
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
		var snap: float = (0.5 + 0.5 * sin(d3._time * 62.83185)) if urgency >= 0.78 else 0.0
		var hv: float = 1.0 if (m != null and bool(m.get("high_vis_telegraphs_enabled"))) else 0.0
		var hv_b: float = lerpf(1.0, 1.22, hv)
		var strobe: float = 0.82 + 0.24 * sin(d3._time * lerpf(10.0, 30.0, u_loom))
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
			var frac: float = fposmod(d3._time * chev_spd + float(ci) / 3.0, 1.0)
			cn.position = Vector3(0.0, 0.0, lerpf(0.45, maxf(0.60, len_m - 0.25), frac))
			var c_sc: float = (0.78 + 0.30 * sin(frac * PI)) * (1.0 + 0.10 * snap + 0.08 * hv)
			cn.scale = Vector3(c_sc, 1.0, c_sc)

		used_lanes += 1

	for hi in range(used_lanes, d3._brute_charge_lanes.size()):
		var rn_u: Variant = d3._brute_charge_lanes[hi].get("root")
		if is_instance_valid(rn_u):
			(rn_u as Node3D).visible = false

func _ensure_attack_tele_meshes() -> void:
	if d3 == null or d3._tele_wedge_fill_mesh != null:
		return
	var wedge_m: Dictionary = _build_tele_wedge_meshes(0.88, 18, true, 0.945, 1.005)
	d3._tele_wedge_fill_mesh = wedge_m["fill"] as ArrayMesh
	d3._tele_wedge_rim_mesh = wedge_m["rim"] as ArrayMesh
	var bash_m: Dictionary = _build_tele_wedge_meshes(0.62, 14, true, 0.940, 1.005)
	d3._tele_bash_fill_mesh = bash_m["fill"] as ArrayMesh
	d3._tele_bash_rim_mesh = bash_m["rim"] as ArrayMesh
	var disc_m: Dictionary = _build_tele_disc_meshes(32, 0.950, 1.005)
	d3._tele_disc_fill_mesh = disc_m["fill"] as ArrayMesh
	d3._tele_ring_rim_mesh = disc_m["rim"] as ArrayMesh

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
	if d3._attack_tele_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = d3._attack_tele_shader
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
	while d3._attack_tele_slots.size() <= idx:
		var slot_i: int = d3._attack_tele_slots.size()
		var t_root := Node3D.new()
		t_root.name = "AttackTelegraph_%d" % slot_i
		t_root.visible = false
		d3.vfx_root.add_child(t_root)

		var fill_mat: Material = _make_attack_tele_mat(6, false)
		var fill_mi := MeshInstance3D.new()
		fill_mi.name = "Fill"
		fill_mi.mesh = d3._tele_wedge_fill_mesh
		fill_mi.material_override = fill_mat
		fill_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fill_mi.layers = 2
		t_root.add_child(fill_mi)

		var rim_mat: Material = _make_attack_tele_mat(7, true)
		var rim_mi := MeshInstance3D.new()
		rim_mi.name = "Rim"
		rim_mi.mesh = d3._tele_wedge_rim_mesh
		rim_mi.material_override = rim_mat
		rim_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rim_mi.layers = 2
		t_root.add_child(rim_mi)

		d3._attack_tele_slots.append({
			"root": t_root,
			"fill": fill_mi,
			"rim": rim_mi,
			"fill_mat": fill_mat,
			"rim_mat": rim_mat,
		})
	return d3._attack_tele_slots[idx]

func _sync_attack_telegraphs_3d(_delta: float) -> void:
	if d3 == null or not d3.active or m == null or d3.vfx_root == null:
		if d3 != null:
			for sl_h in d3._attack_tele_slots:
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
		var snap: float = (0.5 + 0.5 * sin(d3._time * 62.83185)) if urgency >= 0.78 else 0.0
		var strobe: float = 0.86 + 0.18 * sin(d3._time * lerpf(8.0, 26.0, u_loom))

		var slot: Dictionary = _ensure_attack_tele_slot(used_slots)
		var t_root: Node3D = slot["root"] as Node3D
		if not is_instance_valid(t_root):
			continue
		t_root.visible = true
		t_root.position = Vector3(ew.x * SCALE_2D_TO_3D, _sample_height_3d(ew) + 0.075, ew.y * SCALE_2D_TO_3D)

		var fill_mi: MeshInstance3D = slot["fill"] as MeshInstance3D
		var rim_mi: MeshInstance3D = slot["rim"] as MeshInstance3D
		var fill_mat: Material = slot["fill_mat"] as Material
		var rim_mat: Material = slot["rim_mat"] as Material

		var is_red: bool = (wkind in ["HEAVY_SLAM", "SHIELD_BASH", "MOLTEN_SLAG_SWEEP", "SEISMIC_ANVIL_SLAM"])
		if not is_red and m.realtime != null and m.realtime.has_method("is_windup_unblockable"):
			is_red = bool(m.realtime.is_windup_unblockable(wkind))

		var use_tele_shader: bool = (fill_mat is ShaderMaterial and rim_mat is ShaderMaterial)
		if wkind == "HEAVY_SLAM" or wkind == "SEISMIC_ANVIL_SLAM":
			t_root.rotation = Vector3.ZERO
			var slam_r_m: float = (156.0 if wkind == "SEISMIC_ANVIL_SLAM" else (116.0 if int(e.get("size_tiles", 1)) >= 2 else 96.0)) * SCALE_2D_TO_3D
			var rim_sc: float = slam_r_m * (1.0 + 0.03 * hv + 0.025 * snap)
			var fill_sc: float = rim_sc if use_tele_shader else (slam_r_m * lerpf(0.28, 1.02, u_loom))
			fill_mi.mesh = d3._tele_disc_fill_mesh
			rim_mi.mesh = d3._tele_ring_rim_mesh
			fill_mi.scale = Vector3(fill_sc, 1.0, fill_sc)
			rim_mi.scale = Vector3(rim_sc, 1.0, rim_sc)
		elif wkind == "MOLTEN_SLAG_SWEEP":
			t_root.rotation = Vector3(0.0, atan2(wdir.x, wdir.y), 0.0)
			var sweep_r_m: float = 140.0 * SCALE_2D_TO_3D
			var sw_w_sc: float = (lerpf(0.92, 1.12, u_loom) + 0.04 * hv) * 1.24
			var sw_l_sc: float = lerpf(0.94, 1.04, u_loom) + 0.03 * hv + 0.025 * snap
			var sw_fill_sc: float = sweep_r_m * sw_l_sc if use_tele_shader else (sweep_r_m * lerpf(0.32, 1.02, u_loom))
			fill_mi.mesh = d3._tele_wedge_fill_mesh
			rim_mi.mesh = d3._tele_wedge_rim_mesh
			fill_mi.scale = Vector3(sweep_r_m * sw_w_sc if use_tele_shader else sweep_r_m * lerpf(0.36, 1.18, u_loom), 1.0, sw_fill_sc)
			rim_mi.scale = Vector3(sweep_r_m * sw_w_sc, 1.0, sweep_r_m * sw_l_sc)
		elif wkind == "SHIELD_BASH":
			t_root.rotation = Vector3(0.0, atan2(wdir.x, wdir.y), 0.0)
			var bash_r_m: float = 68.0 * SCALE_2D_TO_3D
			var b_rim_sc: float = bash_r_m * (1.0 + 0.03 * hv + 0.03 * snap)
			var b_fill_sc: float = b_rim_sc if use_tele_shader else (bash_r_m * lerpf(0.32, 1.02, u_loom))
			fill_mi.mesh = d3._tele_bash_fill_mesh
			rim_mi.mesh = d3._tele_bash_rim_mesh
			fill_mi.scale = Vector3(b_rim_sc * 1.04 if use_tele_shader else b_fill_sc * lerpf(0.86, 1.06, u_loom), 1.0, b_fill_sc)
			rim_mi.scale = Vector3(b_rim_sc * 1.04, 1.0, b_rim_sc)
		else:
			t_root.rotation = Vector3(0.0, atan2(wdir.x, wdir.y), 0.0)
			var melee_r_m: float = 62.0 * SCALE_2D_TO_3D
			var m_w_sc: float = lerpf(0.86, 1.06, u_loom) + 0.03 * hv
			var m_l_sc: float = lerpf(0.92, 1.03, u_loom) + 0.03 * hv + 0.025 * snap
			var m_fill_sc: float = melee_r_m * m_l_sc if use_tele_shader else (melee_r_m * lerpf(0.34, 1.02, u_loom))
			fill_mi.mesh = d3._tele_wedge_fill_mesh
			rim_mi.mesh = d3._tele_wedge_rim_mesh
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

	for hi in range(used_slots, d3._attack_tele_slots.size()):
		var rn_u: Variant = d3._attack_tele_slots[hi].get("root")
		if is_instance_valid(rn_u):
			(rn_u as Node3D).visible = false

# ==============================================================================
# Combat Shockwaves, Scorch Decals (Cap 36) & Pyroclastic Explosions
# ==============================================================================

func spawn_shockwave_3d(grid_pos: Vector2i, radius_px: float = 140.0, col: Color = Color(1.0, 0.80, 0.44), implode: bool = false, dur: float = 0.36, dust_wave: bool = false) -> void:
	if d3 == null or not d3.active or d3.vfx_root == null or m == null:
		return
	var p3 := Builder.grid_to_3d_center(grid_pos, int(m.elevation.get(grid_pos, 1))) + Vector3(0.0, 0.16, 0.0)
	var max_d: float = clampf(radius_px * SCALE_2D_TO_3D * 1.46, 2.8, 11.4)
	var ring := MeshInstance3D.new()
	ring.mesh = d3._vfx_unit_quad if d3._vfx_unit_quad != null else QuadMesh.new()
	ring.position = p3
	ring.scale = Vector3(max_d, max_d, 1.0)
	ring.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not dust_wave:
		spawn_flash_light_3d(p3 + Vector3(0.0, 0.85, 0.0), col, 4.8, 0.28)
		if radius_px >= 135.0:
			_trigger_c4_shudder_and_bats(p3, 0.72, true)
	if d3._shockwave_shader != null:
		var smat := ShaderMaterial.new()
		smat.shader = d3._shockwave_shader
		smat.render_priority = 6
		smat.set_shader_parameter("ring_color", Vector3(col.r, col.g, col.b))
		smat.set_shader_parameter("progress", 0.0)
		smat.set_shader_parameter("hdr_boost", 0.92 if dust_wave else 1.72)
		smat.set_shader_parameter("implode_mode", 1.0 if implode else 0.0)
		smat.set_shader_parameter("dust_wave_mode", 1.0 if dust_wave else 0.0)
		ring.material_override = smat
		d3.vfx_root.add_child(ring)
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
		d3.vfx_root.add_child(ring)
		var tw2 := ring.create_tween()
		tw2.tween_property(ring, "scale", Vector3(1.2 * max_d, 1.2 * max_d, 1.0), 0.34).from(Vector3(0.2 * max_d, 0.2 * max_d, 1.0))
		tw2.tween_callback(ring.queue_free)

func spawn_scorch_3d(grid_pos: Vector2i, radius_scale: float = 1.0, initial_heat: float = 0.85) -> void:
	if m != null:
		var sc_w2 := Vector2((float(grid_pos.x) + 0.5) * TILE_SIZE, (float(grid_pos.y) + 0.5) * TILE_SIZE)
		_stamp_history_scorch(sc_w2, clampf(1.05 * radius_scale, 0.65, 2.8), 0.88, clampf(initial_heat * 0.45, 0.0, 1.0))
	if d3 == null or not d3.active or d3.vfx_root == null or d3._scorch_decal_shader == null or d3._scorch_quad_mesh == null or m == null:
		return
	if d3._active_scorch_decals.size() >= SCORCH_DECAL_CAP:
		var old_d: Dictionary = d3._active_scorch_decals.pop_front()
		var old_n: Variant = old_d.get("node")
		if is_instance_valid(old_n):
			(old_n as Node).queue_free()
	var elev_y: float = Builder.elev_to_y(int(m.elevation.get(grid_pos, 1)))
	var p3 := Vector3((float(grid_pos.x) + 0.5) * TILE_3D + randf_range(-0.18, 0.18), elev_y + 0.036, (float(grid_pos.y) + 0.5) * TILE_3D + randf_range(-0.18, 0.18))
	var mi := MeshInstance3D.new()
	mi.mesh = d3._scorch_quad_mesh
	var sc_sz: float = clampf(2.45 * radius_scale * randf_range(0.88, 1.18), 1.6, 6.4)
	mi.scale = Vector3(sc_sz, sc_sz, 1.0)
	mi.position = p3
	mi.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var smat := ShaderMaterial.new()
	smat.shader = d3._scorch_decal_shader
	smat.render_priority = 1
	smat.set_shader_parameter("heat", clampf(initial_heat, 0.0, 1.0))
	smat.set_shader_parameter("opacity", randf_range(0.72, 0.84))
	smat.set_shader_parameter("seed_val", randf_range(0.5, 95.0))
	mi.material_override = smat
	d3.vfx_root.add_child(mi)
	d3._active_scorch_decals.append({"node": mi, "mat": smat, "heat": clampf(initial_heat, 0.0, 1.0), "t": 0.0})

func _spawn_explosion_core_sphere(pos3: Vector3, max_radius: float, core_col: Color, rim_col: Color, dur: float = 0.22, delay: float = 0.0) -> void:
	if d3 == null or not d3.active or d3.vfx_root == null or d3._explosion_core_shader == null or d3._explosion_core_mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = d3._explosion_core_mesh
	mi.position = pos3
	mi.scale = Vector3(0.18, 0.18, 0.18)
	mi.visible = (delay <= 0.001)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cmat := ShaderMaterial.new()
	cmat.shader = d3._explosion_core_shader
	cmat.render_priority = 7
	cmat.set_shader_parameter("progress", 0.0)
	cmat.set_shader_parameter("core_color", core_col)
	cmat.set_shader_parameter("rim_color", rim_col)
	cmat.set_shader_parameter("hdr_energy", 3.6)
	mi.material_override = cmat
	d3.vfx_root.add_child(mi)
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
	if d3 == null or not d3.active or d3.vfx_root == null or d3._heat_haze_shader == null:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = d3._vfx_unit_quad if d3._vfx_unit_quad != null else QuadMesh.new()
	mi.position = pos3 + Vector3(0.0, 0.24, 0.0)
	mi.scale = Vector3(max_d, max_d, 1.0)
	mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	mi.visible = (delay <= 0.001)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 2
	var hmat := ShaderMaterial.new()
	hmat.shader = d3._heat_haze_shader
	hmat.render_priority = 4
	hmat.set_shader_parameter("strength", 0.022)
	hmat.set_shader_parameter("fade_alpha", 0.92)
	hmat.set_shader_parameter("radial_ring_mode", 1.0)
	hmat.set_shader_parameter("progress", 0.0)
	mi.material_override = hmat
	d3.vfx_root.add_child(mi)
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
	if d3 == null or not d3.active or d3.vfx_root == null or d3._fireball_shader == null or d3._fireball_mesh == null:
		return
	var fluid_tex: Texture2D = _get_flipbook_tex("FIRE_FLUID")
	var mi := MeshInstance3D.new()
	mi.mesh = d3._fireball_mesh
	mi.position = pos3
	mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	mi.scale = Vector3(start_r, start_r, start_r)
	mi.visible = (delay <= 0.001)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fmat := ShaderMaterial.new()
	fmat.shader = d3._fireball_shader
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
	d3.vfx_root.add_child(mi)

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

func _spawn_blast_smoke_aftermath_3d(base_p3: Vector3, _burst_p3: Vector3, r_mult: float, det_delay: float, is_oil_cask: bool, is_gas: bool) -> void:
	if d3 == null or not d3.active or d3.vfx_root == null or d3._blast_smoke_shader == null:
		return
	var fluid_tex: Texture2D = _get_flipbook_tex("FIRE_FLUID")
	var blast_sheet: Texture2D = _get_flipbook_tex("BLAST_SMOKE")
	var dust_sheet: Texture2D = _get_flipbook_tex("SHOCK_DUST")

	var dark_c := Color(0.018, 0.019, 0.024) if is_oil_cask else (Color(0.026, 0.030, 0.042) if is_gas else Color(0.022, 0.023, 0.030))
	var lit_c := Color(0.320, 0.326, 0.365) if is_oil_cask else (Color(0.350, 0.380, 0.440) if is_gas else Color(0.340, 0.344, 0.375))
	var dust_dark := Color(0.045, 0.042, 0.042)
	var dust_lit := Color(0.410, 0.375, 0.335)
	var hearth_c := Color(1.75, 0.62, 0.11) if not is_gas else Color(0.82, 0.56, 0.24)
	var draft_xz := Vector2(randf_range(0.28, 0.62), randf_range(-0.22, 0.16))
	var sc_clamped: float = clampf(r_mult * 0.86, 0.90, 1.52)

	var uq_smoke: QuadMesh = d3._vfx_unit_quad if d3._vfx_unit_quad != null else QuadMesh.new()
	if dust_sheet != null:
		var d_mi := MeshInstance3D.new()
		var d_sz: float = 5.8 * sc_clamped
		d_mi.mesh = uq_smoke
		d_mi.position = base_p3 + Vector3(0.0, 0.68, 0.0)
		d_mi.scale = Vector3(0.74 * d_sz, 0.74 * d_sz, 1.0)
		d_mi.visible = false
		d_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dmat := ShaderMaterial.new()
		dmat.shader = d3._blast_smoke_shader
		dmat.render_priority = 4
		dmat.set_shader_parameter("smoke_sheet", dust_sheet)
		if fluid_tex != null:
			dmat.set_shader_parameter("fluid_tex", fluid_tex)
		dmat.set_shader_parameter("grid_n", 6.0 if bool(d3._flipbook_is_6x6.get("SHOCK_DUST", false)) else 4.0)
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
		d3.vfx_root.add_child(d_mi)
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

	if blast_sheet != null:
		var primary_flip: float = 1.0 if randf() > 0.5 else 0.0
		var plume_specs: Array = [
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
			smat.shader = d3._blast_smoke_shader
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
			d3.vfx_root.add_child(s_mi)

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
		wmat.shader = d3._blast_smoke_shader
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
		d3.vfx_root.add_child(w_mi)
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

	if d3._vfx_embers_mmi != null:
		var c_cnt: int = clampi(int(round(18.0 * r_mult)), 14, 24)
		for ci in range(c_cnt):
			if d3._active_fire_embers.size() >= VFX_EMBERS_CAP:
				d3._active_fire_embers.pop_front()
			var ca: float = randf() * TAU
			var cr: float = randf_range(0.12, 1.55) * r_mult
			var is_ash_only: bool = (ci % 3 == 0)
			var bsc: float = randf_range(0.95, 1.55) if is_ash_only else randf_range(0.55, 1.05)
			d3._active_fire_embers.append({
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
	if d3 == null or not d3.active or d3.vfx_root == null or m == null:
		return
	var elev_y: float = Builder.elev_to_y(int(m.elevation.get(center_grid, 1)))
	var base_p3 := Vector3((float(center_grid.x) + 0.5) * TILE_3D, elev_y, (float(center_grid.y) + 0.5) * TILE_3D)
	var r_mult: float = clampf(0.88 + float(radius_tiles) * 0.42, 1.05, 2.35)
	var is_gas: bool = (style == "THERMOBARIC_GAS")
	var is_napalm: bool = (style == "NAPALM_AIRBURST")
	var det_delay: float = 0.09 if is_gas else 0.0
	var burst_y: float = 1.95 if is_napalm else 0.56
	var burst_p3 := base_p3 + Vector3(0.0, burst_y, 0.0)

	var to_hero := Vector2(base_p3.x - d3._cam_focus_3d.x, base_p3.z - d3._cam_focus_3d.z)
	_add_camera_punch_3d(-to_hero if to_hero.length_squared() > 0.01 else Vector2(0.0, 1.0), 0.34 if radius_tiles <= 1 else 0.52)
	_trigger_c4_shudder_and_bats(base_p3, 1.15 if radius_tiles <= 1 else 1.55, true)

	if is_gas:
		spawn_shockwave_3d(center_grid, 178.0 * r_mult, Color(0.28, 0.82, 1.0), true, 0.16)
		_spawn_explosion_core_sphere(base_p3 + Vector3(0.0, 0.88, 0.0), 0.95 * r_mult, Color(0.76, 0.96, 1.0), Color(0.18, 0.68, 1.0), 0.12, 0.0)
		spawn_flash_light_3d(base_p3 + Vector3(0.0, 1.2, 0.0), Color(0.38, 0.84, 1.0), 13.0, 0.15, 19.0)

	var core_c := Color(0.92, 0.96, 1.0) if is_gas else Color(1.0, 0.86, 0.54)
	var rim_c := Color(1.0, 0.44, 0.06) if is_gas else Color(1.0, 0.22, 0.015)
	_spawn_explosion_core_sphere(burst_p3, 0.82 * r_mult, core_c, rim_c, 0.10, det_delay)
	spawn_flash_light_3d(burst_p3 + Vector3(0.0, 0.70, 0.0), Color(1.0, 0.50, 0.12), 14.5 * r_mult, 0.38, 20.0)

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

	if d3._mats.has("fire"):
		var uq_fire: QuadMesh = d3._vfx_unit_quad if d3._vfx_unit_quad != null else QuadMesh.new()
		var fw_t: float = 1.45 * r_mult
		var fh_t: float = 1.95 * r_mult
		for fi_b in range(3):
			var fang: float = (TAU * float(fi_b) / 3.0) + randf_range(-0.4, 0.4)
			var f_mi := MeshInstance3D.new()
			f_mi.mesh = uq_fire
			f_mi.position = burst_p3 + Vector3(cos(fang) * 0.35 * r_mult, 0.25, sin(fang) * 0.35 * r_mult)
			f_mi.material_override = d3._mats["fire"]
			f_mi.scale = Vector3(0.35 * fw_t, 0.35 * fh_t, 1.0)
			f_mi.visible = (det_delay <= 0.001)
			f_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			d3.vfx_root.add_child(f_mi)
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

	var use_dust_sw: bool = not is_gas
	spawn_shockwave_3d(center_grid, 148.0 * r_mult, Color(0.95, 0.62, 0.34) if use_dust_sw else Color(1.0, 0.62, 0.16), false, 0.28 if use_dust_sw else 0.32, use_dust_sw)
	_spawn_refraction_wave_3d(base_p3, 6.4 * r_mult, 0.36, det_delay)
	_inject_water_impulse_3d(m._grid_to_world(center_grid), 4.4 * r_mult, -0.82, 0.78, 0.90)
	var hero_gp_e: Vector2i = m.player_ent.get("pos", Vector2i(-99, -99))
	if hero_gp_e.distance_to(center_grid) <= 5.5:
		d3._hero_soot_level = maxf(d3._hero_soot_level, 0.72)
		d3._hero_floor_soot = minf(0.68, d3._hero_floor_soot + 0.18)
		d3._hero_floor_grime = minf(0.60, d3._hero_floor_grime + 0.14)
		var push_e := Vector3(float(hero_gp_e.x - center_grid.x), 0.0, float(hero_gp_e.y - center_grid.y))
		if push_e.length_squared() > 0.01:
			d3._hero_wind_world = push_e.normalized() * 2.2
		if m.ui != null:
			m.ui.trigger_portrait_expression("FLINCH", 0.95, 0.0)
			if m.ui.has_method("trigger_portrait_hair_gust"):
				m.ui.trigger_portrait_hair_gust(1.55, signf(push_e.x) if absf(push_e.x) > 0.05 else 0.7)
			if m.ui.has_method("glance_portrait_toward"):
				m.ui.glance_portrait_toward(clampf(-push_e.x, -1.0, 1.0), 0.0, 0.45)

	spawn_explosion_sparks_3d(burst_p3, elev_y + 0.08, int(round(32.0 * r_mult)), 1.05 if not is_gas else 1.28)
	spawn_debris_3d(center_grid, "CHARRED_WOOD" if style == "OIL_CASK" else "CHARRED_STONE", 9 if radius_tiles <= 1 else 13)

	_spawn_blast_smoke_aftermath_3d(base_p3, burst_p3, r_mult, det_delay, style == "OIL_CASK", is_gas)
	spawn_scorch_3d(center_grid, 1.32 * r_mult, 0.88)

	if is_napalm:
		for ni in range(10):
			var ang_n: float = (TAU * float(ni) / 10.0) + randf_range(-0.24, 0.24)
			var spd_n: float = randf_range(3.2, 6.8)
			var g_mi := MeshInstance3D.new()
			g_mi.mesh = d3._ember_quad_mesh
			g_mi.position = burst_p3 + Vector3(randf_range(-0.35, 0.35), randf_range(-0.2, 0.35), randf_range(-0.35, 0.35))
			g_mi.scale = Vector3(3.2, 3.6, 3.2)
			g_mi.material_override = d3._mats.get("ember_spark")
			g_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			d3.vfx_root.add_child(g_mi)
			d3._active_napalm_globs.append({
				"node": g_mi,
				"vel": Vector3(cos(ang_n) * spd_n, randf_range(0.8, 2.8), sin(ang_n) * spd_n),
				"floor_y": elev_y + 0.08,
				"t": 0.0,
				"dur": randf_range(0.42, 0.72),
			})

func spawn_fire_engulf_3d(grid_pos: Vector2i, intensity: int = 1) -> void:
	if d3 == null or not d3.active or d3.vfx_root == null or m == null:
		return
	var elev_y: float = Builder.elev_to_y(int(m.elevation.get(grid_pos, 1)))
	var p3 := Vector3((float(grid_pos.x) + 0.5) * TILE_3D, elev_y + 0.95, (float(grid_pos.y) + 0.5) * TILE_3D)
	var inten: int = clampi(intensity, 1, 3)
	_spawn_flipbook_at_pos3("EXPLOSION", p3, 1.85 + float(inten) * 0.45, 0.52, Color(1.0, 0.94, 0.84, 0.95), 2.35, randf_range(-0.25, 0.25), 0.65, 0.0, 6)
	spawn_explosion_sparks_3d(p3, elev_y + 0.08, 8 + inten * 5, 0.78)
	spawn_flash_light_3d(p3 + Vector3(0.0, 0.4, 0.0), Color(1.0, 0.58, 0.16), 5.2 + float(inten) * 1.4, 0.26, 12.0)

func pulse_flames_wind_3d(wind_dir: Vector2i) -> void:
	if d3 == null:
		return
	if m != null:
		var hero_w: Vector2 = m.player_ent.get("wpos", Vector2.ZERO)
		var wd := Vector2(float(wind_dir.x), float(wind_dir.y))
		if wd.length_squared() > 0.001:
			wd = wd.normalized()
			_inject_water_impulse_3d(hero_w + wd * TILE_SIZE * 2.2, 4.8, -0.34, 0.24, 0.45, wd * 0.72)
			d3._hero_wind_world = Vector3(wd.x, 0.0, wd.y) * 2.4
	var lean_val: float = clampf(float(wind_dir.x) * 1.15 + (0.45 if wind_dir.x == 0 else 0.0), -1.25, 1.25)
	var fmats: Array[ShaderMaterial] = []
	for fk in ["fire", "fire_oil", "fire_brazier", "fire_sconce", "fire_smoke"]:
		var sm: ShaderMaterial = d3._mats.get(fk) as ShaderMaterial
		if sm != null:
			fmats.append(sm)
	if fmats.is_empty():
		return
	var tw := d3.create_tween()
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

# ==============================================================================
# Combat Slashes, Beams, Slams, Callouts & MultiMesh Sparks/Embers/Debris/Dust
# ==============================================================================

func spawn_explosion_sparks_3d(origin3: Vector3, floor_y: float, count: int = 28, speed_mult: float = 1.0) -> void:
	if d3 == null or not d3.active or d3._vfx_sparks_mmi == null:
		return
	var n_sp: int = clampi(count, 6, 42)
	for _i in range(n_sp):
		if d3._active_sparks.size() >= VFX_SPARKS_CAP:
			d3._active_sparks.pop_front()
		var ang: float = randf() * TAU
		var spd: float = randf_range(4.2, 12.8) * speed_mult
		d3._active_sparks.append({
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
	if d3 == null or not d3.active or d3.vfx_root == null or m == null or grid_path.size() < 2:
		return
	var holder := Node3D.new()
	d3.vfx_root.add_child(holder)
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
	if d3 == null or not d3.active or d3.vfx_root == null or d3._slash_ribbon_mesh == null:
		return
	var pos3 := Vector3(sim_wpos.x * SCALE_2D_TO_3D, _sample_height_3d(sim_wpos) + 1.12, sim_wpos.y * SCALE_2D_TO_3D)
	var arc := MeshInstance3D.new()
	arc.mesh = d3._slash_ribbon_mesh
	arc.position = pos3
	var yaw: float = atan2(aim_dir.x, aim_dir.y) if aim_dir.length_squared() > 0.001 else 0.0
	d3._slash_combo_flip = (d3._slash_combo_flip + 1) % 3
	var roll_deg: float = -18.0 if d3._slash_combo_flip == 0 else (18.0 if d3._slash_combo_flip == 1 else 0.0)
	var flip_x: float = -1.0 if d3._slash_combo_flip == 1 else 1.0
	arc.rotation = Vector3(deg_to_rad(6.0), yaw, deg_to_rad(roll_deg))
	var sc: float = clampf(reach_mult * 1.15, 0.85, 2.2)
	arc.scale = Vector3(sc * flip_x, sc, sc)
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if d3._slash_shader != null:
		var smat := ShaderMaterial.new()
		smat.shader = d3._slash_shader
		smat.set_shader_parameter("slash_color", Vector3(col.r, col.g, col.b))
		smat.set_shader_parameter("core_color", Vector3(minf(1.0, col.r + 0.35), minf(1.0, col.g + 0.35), minf(1.0, col.b + 0.35)))
		smat.set_shader_parameter("progress", 0.0)
		smat.set_shader_parameter("hdr_boost", 2.40)
		arc.material_override = smat
		d3.vfx_root.add_child(arc)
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
		d3.vfx_root.add_child(arc)
		var twf := arc.create_tween()
		twf.tween_interval(0.18)
		twf.tween_callback(arc.queue_free)
	spawn_flash_light_3d(pos3 + Vector3(sin(yaw) * 1.1, 0.25, cos(yaw) * 1.1), col, 2.8, 0.16)

func spawn_heavy_slam_3d(sim_wpos: Vector2, aim_dir: Vector2, is_sweet_spot: bool = false, supercharged: bool = false) -> void:
	if d3 == null or not d3.active or d3.vfx_root == null:
		return
	var aim_n: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	var yaw: float = atan2(aim_n.x, aim_n.y)
	var col: Color = Color("#fef08a") if is_sweet_spot else Color("#f97316")
	var hdr: float = 2.85 if is_sweet_spot else (2.45 if supercharged else 2.15)
	var ground_y: float = _sample_height_3d(sim_wpos)
	var pos3 := Vector3(sim_wpos.x * SCALE_2D_TO_3D, ground_y + 1.24, sim_wpos.y * SCALE_2D_TO_3D)
	if d3._slash_ribbon_mesh != null:
		var arc := MeshInstance3D.new()
		arc.mesh = d3._slash_ribbon_mesh
		arc.layers = 2
		arc.position = pos3
		arc.rotation = Vector3(deg_to_rad(14.0), yaw, deg_to_rad(90.0))
		var sc: float = 1.58 if is_sweet_spot else 1.36
		arc.scale = Vector3(sc, sc * 1.12, sc)
		arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if d3._slash_shader != null:
			var smat := ShaderMaterial.new()
			smat.shader = d3._slash_shader
			smat.set_shader_parameter("slash_color", Vector3(col.r, col.g, col.b))
			smat.set_shader_parameter("core_color", Vector3(minf(1.0, col.r + 0.35), minf(1.0, col.g + 0.35), minf(1.0, col.b + 0.35)))
			smat.set_shader_parameter("progress", 0.0)
			smat.set_shader_parameter("hdr_boost", hdr)
			arc.material_override = smat
			d3.vfx_root.add_child(arc)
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
			d3.vfx_root.add_child(arc)
			var tw_af := arc.create_tween()
			tw_af.tween_interval(0.28)
			tw_af.tween_callback(arc.queue_free)

	var imp_w2: Vector2 = sim_wpos + aim_n * 42.0
	var imp_y: float = _sample_height_3d(imp_w2) + 0.10
	var imp_p3 := Vector3(imp_w2.x * SCALE_2D_TO_3D, imp_y, imp_w2.y * SCALE_2D_TO_3D)
	var imp_gp := Vector2i(int(floor(imp_w2.x / TILE_SIZE)), int(floor(imp_w2.y / TILE_SIZE)))
	_stamp_history_scorch(imp_w2, 0.92 if is_sweet_spot else 0.72, 0.62, 0.85 if (is_sweet_spot or supercharged) else 0.35)
	if m != null:
		spawn_hit_sparks_3d(imp_gp, col, 16 if (is_sweet_spot or supercharged) else 10)
		spawn_debris_3d(imp_gp, "STONE", 8 if is_sweet_spot else 5, aim_n)
	if d3._shockwave_shader != null and d3._vfx_unit_quad != null:
		var end_d: float = (5.8 if is_sweet_spot else 4.5) * (1.12 if supercharged else 1.0)
		for pass_i in range(2):
			var is_dust: bool = (pass_i == 1)
			var wq := MeshInstance3D.new()
			wq.mesh = d3._vfx_unit_quad
			wq.layers = 2
			wq.position = imp_p3 + Vector3(0.0, 0.02 if is_dust else 0.05, 0.0)
			wq.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
			var d_sz: float = end_d * (1.22 if is_dust else 1.0)
			wq.scale = Vector3(d_sz, d_sz, 1.0)
			wq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var wsm := ShaderMaterial.new()
			wsm.shader = d3._shockwave_shader
			wsm.render_priority = 5 if is_dust else 6
			wsm.set_shader_parameter("ring_color", Vector3(col.r, col.g, col.b))
			wsm.set_shader_parameter("progress", 0.0)
			wsm.set_shader_parameter("hdr_boost", 0.92 if is_dust else (1.72 if (is_sweet_spot or supercharged) else 1.55))
			wsm.set_shader_parameter("implode_mode", 0.0)
			wsm.set_shader_parameter("dust_wave_mode", 1.0 if is_dust else 0.0)
			wq.material_override = wsm
			d3.vfx_root.add_child(wq)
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
		ring.material_override = rmat; d3.vfx_root.add_child(ring)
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
	if d3 == null or not d3.active or d3.vfx_root == null:
		return
	var aim_n: Vector2 = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector2.RIGHT
	var col: Color = Color("#fef08a") if supercharged else Color("#fb923c")
	spawn_dash_trail_3d(sim_wpos, aim_n, col)
	if d3._shockwave_shader != null and d3._vfx_unit_quad != null:
		var dq := MeshInstance3D.new()
		dq.mesh = d3._vfx_unit_quad
		dq.layers = 2
		dq.position = Vector3(sim_wpos.x * SCALE_2D_TO_3D, _sample_height_3d(sim_wpos) + 0.12, sim_wpos.y * SCALE_2D_TO_3D)
		dq.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
		var d_end: float = 5.2 if supercharged else 4.0
		dq.scale = Vector3(d_end, d_end, 1.0)
		dq.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var dsm := ShaderMaterial.new()
		dsm.shader = d3._shockwave_shader
		dsm.render_priority = 6
		dsm.set_shader_parameter("ring_color", Vector3(col.r, col.g, col.b))
		dsm.set_shader_parameter("progress", 0.0)
		dsm.set_shader_parameter("hdr_boost", 1.55 if supercharged else 1.38)
		dsm.set_shader_parameter("implode_mode", 0.0)
		dsm.set_shader_parameter("dust_wave_mode", 0.0)
		dq.material_override = dsm
		d3.vfx_root.add_child(dq)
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
		wave.position = Vector3(sim_wpos.x * SCALE_2D_TO_3D, _sample_height_3d(sim_wpos) + 0.10, sim_wpos.y * SCALE_2D_TO_3D)
		wave.scale = Vector3(0.50, 0.12, 0.50); wave.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var wmat := StandardMaterial3D.new()
		wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; wmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; wmat.cull_mode = BaseMaterial3D.CULL_DISABLED; wmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var w_a: float = 0.62 if supercharged else 0.48
		wmat.albedo_color = Color(col.r * 1.12, col.g * 1.12, col.b * 1.12, w_a)
		wave.material_override = wmat; d3.vfx_root.add_child(wave)
		var tw_w := wave.create_tween(); tw_w.set_parallel(true)
		tw_w.tween_property(wave, "scale", Vector3(2.65 if supercharged else 2.00, 0.09, 2.65 if supercharged else 2.00), 0.26).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw_w.tween_method(func(a: float):
			if is_instance_valid(wave) and wave.material_override == wmat:
				wmat.albedo_color = Color(col.r * 1.12, col.g * 1.12, col.b * 1.12, a)
		, w_a, 0.0, 0.26)
		tw_w.chain().tween_callback(wave.queue_free)
	spawn_combo_weapon_glint_3d(sim_wpos + aim_n * 24.0, 0.55, col, supercharged)

func spawn_slash_arc_3d(grid_pos: Vector2i, col: Color) -> void:
	if d3 == null or not d3.active or m == null:
		return
	var target_w2: Vector2 = m._grid_to_world(grid_pos)
	var hero_w2: Vector2 = m.player_ent.get("wpos", target_w2 - Vector2(0.0, 24.0))
	var d2: Vector2 = target_w2 - hero_w2
	if d2.length_squared() < 4.0:
		d2 = Vector2(1.0, 0.0)
	spawn_melee_slash_3d(hero_w2.lerp(target_w2, 0.42), d2.normalized(), col, 1.05)

func spawn_dash_trail_3d(from_w2: Vector2, dir_2d: Vector2, col: Color = Color(0.45, 0.88, 1.0)) -> void:
	if d3 == null or not d3.active or d3.vfx_root == null:
		return
	var dnorm: Vector2 = dir_2d.normalized() if dir_2d.length_squared() > 0.001 else Vector2(0.0, 1.0)
	var yaw: float = atan2(-dnorm.x, -dnorm.y)
	var fwd3 := Vector3(dnorm.x, 0.0, dnorm.y)
	var side3 := Vector3(-dnorm.y, 0.0, dnorm.x)
	var base_y: float = _sample_height_3d(from_w2) + 0.58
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
		d3.vfx_root.add_child(mi)
		var tw := mi.create_tween()
		tw.set_parallel(true)
		tw.tween_property(mi, "position", p3 + fwd3 * 1.45 + Vector3(0.0, 0.18, 0.0), 0.34).set_ease(Tween.EASE_OUT)
		if d3._kick_ribbon_shader != null:
			var smat := ShaderMaterial.new()
			smat.shader = d3._kick_ribbon_shader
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

func spawn_molten_slag_sweep_3d(sim_wpos: Vector2, sweep_dir: Vector2, radius_px: float = 140.0) -> void:
	if d3 == null or not d3.active or d3.vfx_root == null:
		return
	var aim_n: Vector2 = sweep_dir.normalized() if sweep_dir.length_squared() > 0.0001 else Vector2.RIGHT
	var reach_m: float = clampf(radius_px / 72.0, 1.4, 2.2)
	spawn_melee_slash_3d(sim_wpos, aim_n, Color("#fb923c"), reach_m)
	var base_y: float = _sample_height_3d(sim_wpos)
	var pos3 := Vector3(sim_wpos.x * SCALE_2D_TO_3D, base_y + 0.85, sim_wpos.y * SCALE_2D_TO_3D)
	# Stamp scorched deck heat along the wide sweeping arc
	for ang_deg in [-54.0, -27.0, 0.0, 27.0, 54.0]:
		var arc_d: Vector2 = aim_n.rotated(deg_to_rad(ang_deg))
		_stamp_history_scorch(sim_wpos + arc_d * (radius_px * 0.58), 0.92, 0.84, 0.95)
	_stamp_history_scorch(sim_wpos + aim_n * (radius_px * 0.30), 1.05, 0.80, 0.85)
	# Eject molten slag embers into pooled MultiMeshes (+0 extra OmniLight3Ds)
	if d3._vfx_embers_mmi != null:
		for ei in range(18):
			if d3._active_fire_embers.size() >= VFX_EMBERS_CAP:
				d3._active_fire_embers.pop_front()
			var ang_off: float = deg_to_rad(lerpf(-62.0, 62.0, float(ei) / 17.0) + randf_range(-6.0, 6.0))
			var ed2: Vector2 = aim_n.rotated(ang_off)
			var espd: float = randf_range(3.6, 8.2)
			d3._active_fire_embers.append({
				"pos": pos3 + Vector3(ed2.x * 0.45, randf_range(-0.15, 0.25), ed2.y * 0.45),
				"vel": Vector3(ed2.x * espd, randf_range(1.6, 4.4), ed2.y * espd),
				"t": 0.0,
				"dur": randf_range(0.55, 1.05),
				"phase": randf() * TAU,
				"base_sc": randf_range(0.85, 1.45),
				"kind": 0,
				"drag": 1.8,
			})
	spawn_directional_spark_fan(pos3, aim_n, 20, true)
	spawn_flash_light_3d(pos3 + Vector3(aim_n.x * 1.4, 0.4, aim_n.y * 1.4), Color("#fb923c"), 4.2, 0.26)
	_trigger_c4_shudder_and_bats(pos3, 0.88, false)

func spawn_seismic_anvil_slam_3d(sim_wpos: Vector2, radius_px: float = 156.0) -> void:
	if d3 == null or not d3.active or d3.vfx_root == null:
		return
	var gp := Vector2i(int(floor(sim_wpos.x / TILE_SIZE)), int(floor(sim_wpos.y / TILE_SIZE)))
	var p3 := Vector3(sim_wpos.x * SCALE_2D_TO_3D, _sample_height_3d(sim_wpos) + 0.14, sim_wpos.y * SCALE_2D_TO_3D)
	_stamp_history_scorch(sim_wpos, 1.75, 0.90, 0.72)
	spawn_shockwave_3d(gp, radius_px, Color("#ef4444"), false, 0.42, false)
	spawn_shockwave_3d(gp, radius_px * 1.18, Color("#fb923c"), false, 0.50, true)
	spawn_hit_sparks_3d(gp, Color("#fb923c"), 18)
	if m != null:
		spawn_debris_3d(gp, "STONE", 12, Vector2.ZERO)
	spawn_impact_flash_55ms(p3 + Vector3(0.0, 0.65, 0.0), 4.2)
	_trigger_c4_shudder_and_bats(p3, 1.20, true)

func spawn_hit_sparks_3d(grid_pos: Vector2i, col: Color = Color("#fde047"), count: int = 10) -> void:
	if d3 == null or not d3.active or d3._vfx_sparks_mmi == null or m == null:
		return
	var p3 := Builder.grid_to_3d_center(grid_pos, int(m.elevation.get(grid_pos, 1))) + Vector3(0.0, 1.15, 0.0)
	var n_sp: int = clampi(count, 4, 18)
	for _i in range(n_sp):
		if d3._active_sparks.size() >= VFX_SPARKS_CAP:
			d3._active_sparks.pop_front()
		var ang: float = randf() * TAU
		var spd: float = randf_range(3.6, 9.2)
		var is_elec_col: bool = (col.b > 0.70 and col.r < 0.62)
		d3._active_sparks.append({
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

func spawn_directional_spark_fan(world_pos: Vector3, impact_dir: Vector2, count: int = 16, molten: bool = true) -> void:
	if d3 == null or not d3.active or d3._vfx_sparks_mmi == null:
		return
	var d2: Vector2 = impact_dir.normalized() if impact_dir.length_squared() > 0.0001 else Vector2.RIGHT
	var base_ang: float = atan2(d2.y, d2.x)
	var sim_w2 := Vector2(world_pos.x / SCALE_2D_TO_3D, world_pos.z / SCALE_2D_TO_3D)
	var floor_y: float = minf(world_pos.y, _sample_height_3d(sim_w2) + 0.04)
	var n_sp: int = clampi(count, 4, 28)
	for i in range(n_sp):
		if d3._active_sparks.size() >= VFX_SPARKS_CAP:
			d3._active_sparks.pop_front()
		var t_fan: float = (float(i) / float(maxi(1, n_sp - 1))) - 0.5
		var ang: float = base_ang + t_fan * 1.28 + randf_range(-0.14, 0.14)
		var center_bias: float = 1.0 - absf(t_fan) * 0.45
		var spd: float = randf_range(6.4, 13.8) * center_bias
		var is_core: bool = (i % 4 == 0)
		var col_s: Color = (Color(1.0, 0.92, 0.62) if is_core else Color(1.0, 0.62, 0.18)) if molten else (Color(0.95, 0.97, 1.0) if is_core else Color(1.0, 0.84, 0.42))
		d3._active_sparks.append({
			"pos": world_pos + Vector3(d2.x * 0.12 + randf_range(-0.10, 0.10), randf_range(-0.08, 0.14), d2.y * 0.12 + randf_range(-0.10, 0.10)),
			"vel": Vector3(cos(ang) * spd, randf_range(1.8, 6.2) * (0.85 + 0.30 * center_bias), sin(ang) * spd),
			"t": 0.0,
			"dur": randf_range(0.28, 0.56) if molten else randf_range(0.22, 0.40),
			"col": col_s,
			"hdr_mult": 2.45 if molten else 2.65,
			"floor_y": floor_y,
			"is_fire": molten and not is_core,
			"is_water": false,
			"grav_mult": 1.05 if molten else 0.92,
			"scale_mult": 1.05 if molten else 0.92,
			"len_mult": 1.48,
		})

func spawn_maul_scrape_sparks(start_pos: Vector3, end_pos: Vector3, count: int = 12) -> void:
	if d3 == null or not d3.active or d3._vfx_sparks_mmi == null:
		return
	var delta_xz := Vector2(end_pos.x - start_pos.x, end_pos.z - start_pos.z)
	var tangent: Vector2 = delta_xz.normalized() if delta_xz.length_squared() > 0.0001 else Vector2.RIGHT
	var perp := Vector2(-tangent.y, tangent.x)
	var n_sp: int = clampi(count, 4, 24)
	for i in range(n_sp):
		if d3._active_sparks.size() >= VFX_SPARKS_CAP:
			d3._active_sparks.pop_front()
		var u: float = float(i) / float(maxi(1, n_sp - 1))
		var p_i: Vector3 = start_pos.lerp(end_pos, u)
		var sim_w2 := Vector2(p_i.x / SCALE_2D_TO_3D, p_i.z / SCALE_2D_TO_3D)
		var floor_y: float = _sample_height_3d(sim_w2) + 0.04
		p_i.y = maxf(p_i.y, floor_y + 0.03)
		var side_s: float = (-1.0 if (i % 2 == 0) else 1.0) * randf_range(0.4, 2.2)
		var eject_v2: Vector2 = tangent * randf_range(2.8, 6.8) + perp * side_s
		var is_hot: bool = (i % 3 == 0)
		d3._active_sparks.append({
			"pos": p_i + Vector3(randf_range(-0.08, 0.08), randf_range(0.0, 0.08), randf_range(-0.08, 0.08)),
			"vel": Vector3(eject_v2.x, randf_range(2.0, 5.2), eject_v2.y),
			"t": 0.0,
			"dur": randf_range(0.24, 0.46),
			"col": Color(1.0, 0.88, 0.48) if is_hot else Color(1.0, 0.60, 0.18),
			"hdr_mult": 2.45,
			"floor_y": floor_y,
			"is_fire": not is_hot,
			"is_water": false,
			"grav_mult": 1.15,
			"scale_mult": 0.90,
			"len_mult": 1.38,
		})

func _update_sparks_3d(delta: float) -> void:
	if d3 == null:
		return
	var mm_sp: MultiMesh = d3._vfx_sparks_mmi.multimesh if (d3._vfx_sparks_mmi != null and is_instance_valid(d3._vfx_sparks_mmi)) else null
	if mm_sp == null:
		d3._active_sparks.clear()
		return
	if d3._active_sparks.is_empty():
		if mm_sp.visible_instance_count != 0:
			mm_sp.visible_instance_count = 0
		return
	var out_i: int = 0
	for i in range(d3._active_sparks.size() - 1, -1, -1):
		var sd: Dictionary = d3._active_sparks[i]
		var t_now: float = float(sd["t"]) + delta
		sd["t"] = t_now
		var dur: float = maxf(0.05, float(sd["dur"]))
		if t_now >= dur:
			d3._active_sparks.remove_at(i)
			continue
		var pos: Vector3 = sd["pos"]
		var vel: Vector3 = sd["vel"]
		vel.y -= 15.5 * float(sd.get("grav_mult", 1.0)) * delta
		pos += vel * delta
		if sd.has("floor_y"):
			var fy: float = float(sd["floor_y"])
			if pos.y < fy and vel.y < 0.0:
				if bool(sd.get("is_water", false)):
					d3._active_sparks.remove_at(i)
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
	if d3 == null or not d3.active:
		return
	var mm_em: MultiMesh = d3._vfx_embers_mmi.multimesh if (d3._vfx_embers_mmi != null and is_instance_valid(d3._vfx_embers_mmi)) else null
	if mm_em == null:
		d3._active_fire_embers.clear()
		return
	var out_i: int = 0
	for i in range(d3._active_fire_embers.size() - 1, -1, -1):
		var ed: Dictionary = d3._active_fire_embers[i]
		var t_e: float = float(ed["t"]) + delta
		ed["t"] = t_e
		var dur: float = maxf(0.1, float(ed["dur"]))
		if t_e >= dur:
			d3._active_fire_embers.remove_at(i)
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
		var curl_x: float = sin(d3._time * 4.4 + ph + u * 6.0) * 0.62
		var curl_z: float = cos(d3._time * 3.8 - ph + u * 5.2) * 0.62
		pos_e += Vector3(vel.x + curl_x, vel.y, vel.z + curl_z) * delta
		ed["pos"] = pos_e
		if out_i >= VFX_EMBERS_CAP:
			continue
		var kind_e: int = int(ed.get("kind", 0))
		var bsc_e: float = float(ed["base_sc"])
		var sc_vec: Vector3
		var col_e: Color
		if kind_e == 1:
			var sc_a: float = maxf(0.08, bsc_e * (0.75 + 0.35 * sin(u * PI)))
			sc_vec = Vector3(sc_a, sc_a, sc_a)
			var fade_e: float = 1.0 - u
			col_e = Color(lerpf(3.4, 0.75, u), lerpf(1.9, 0.14, pow(u, 0.75)), lerpf(0.45, 0.02, pow(u, 0.45)), fade_e * 0.95)
		elif kind_e == 2:
			var sc_f: float = maxf(0.08, bsc_e * (0.75 + 0.35 * sin(u * PI)))
			sc_vec = Vector3(sc_f, sc_f * 0.85, sc_f)
			var fade_f: float = 1.0 - u
			col_e = Color(lerpf(0.62, 0.14, u), lerpf(0.30, 0.09, u), lerpf(0.14, 0.07, u), fade_f * 0.62)
		else:
			var sc_s: float = maxf(0.05, bsc_e * sin(u * PI))
			sc_vec = Vector3(sc_s, sc_s * 1.25, sc_s)
			col_e = Color(2.8, 1.25, 0.24, 0.95)
		mm_em.set_instance_transform(out_i, Transform3D(Basis.from_scale(sc_vec), pos_e))
		mm_em.set_instance_color(out_i, col_e)
		out_i += 1
	mm_em.visible_instance_count = out_i

	d3._ember_spawn_accum += delta
	if d3._ember_spawn_accum < 0.045 or d3._active_fire_embers.size() >= 64:
		return
	d3._ember_spawn_accum = 0.0

	var sources: Array[Vector3] = []
	for fp in d3._fire_cluster_nodes.keys():
		if sources.size() >= 18:
			break
		var fn: Node3D = d3._fire_cluster_nodes[fp] as Node3D
		if is_instance_valid(fn) and m != null and (m.intro_pan_active or m.visible_tiles.has(fp)):
			sources.append(fn.position + Vector3(randf_range(-0.75, 0.75), randf_range(0.18, 0.55), randf_range(-0.75, 0.75)))
	if d3._brazier_flame_mmi != null and is_instance_valid(d3._brazier_flame_mmi) and d3._brazier_flame_mmi.multimesh != null:
		var mm_bf_e: MultiMesh = d3._brazier_flame_mmi.multimesh
		var bf_vis: int = mm_bf_e.visible_instance_count
		for bi in range(0, bf_vis, 2):
			var b_pos: Vector3 = mm_bf_e.get_instance_transform(bi).origin
			sources.append(b_pos + Vector3(randf_range(-0.28, 0.28), randf_range(-0.15, 0.25), randf_range(-0.28, 0.28)))
	if sources.is_empty():
		return

	var spawn_cnt: int = mini(3, maxi(1, sources.size() / 4))
	for _si in range(spawn_cnt):
		if d3._active_fire_embers.size() >= 64:
			break
		var src_p: Vector3 = sources[randi() % sources.size()]
		var bsc: float = randf_range(0.55, 1.35)
		d3._active_fire_embers.append({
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
	if d3 == null:
		return
	for i in range(d3._active_scorch_decals.size() - 1, -1, -1):
		var sd: Dictionary = d3._active_scorch_decals[i]
		var nd: Variant = sd.get("node")
		if not is_instance_valid(nd):
			d3._active_scorch_decals.remove_at(i)
			continue
		var cur_h: float = float(sd.get("heat", 0.0))
		if cur_h > 0.002:
			cur_h = maxf(0.0, cur_h - delta * 0.34)
			sd["heat"] = cur_h
			var smat: ShaderMaterial = sd.get("mat") as ShaderMaterial
			if smat != null:
				smat.set_shader_parameter("heat", cur_h)

func _update_napalm_globs_3d(delta: float) -> void:
	if d3 == null:
		return
	for i in range(d3._active_napalm_globs.size() - 1, -1, -1):
		var gd: Dictionary = d3._active_napalm_globs[i]
		var nd: Variant = gd.get("node")
		gd["t"] = float(gd["t"]) + delta
		if not is_instance_valid(nd) or float(gd["t"]) >= float(gd["dur"]):
			if is_instance_valid(nd):
				(nd as Node).queue_free()
			d3._active_napalm_globs.remove_at(i)
			continue
		var gmi := nd as MeshInstance3D
		var vel: Vector3 = gd["vel"]
		vel.y -= 14.8 * delta
		gd["vel"] = vel
		gmi.position += vel * delta
		var fy: float = float(gd["floor_y"])
		if gmi.position.y <= fy:
			spawn_explosion_sparks_3d(Vector3(gmi.position.x, fy + 0.15, gmi.position.z), fy, 5, 0.55)
			gmi.queue_free()
			d3._active_napalm_globs.remove_at(i)

func spawn_debris_3d(grid_pos: Vector2i, kind: String = "STONE", count: int = 10, dir_bias: Vector2 = Vector2.ZERO) -> void:
	if d3 == null or not d3.active or (d3._vfx_debris_stone_mmi == null and d3._vfx_debris_wood_mmi == null):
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
		if d3._active_debris.size() >= VFX_DEBRIS_CAP:
			d3._active_debris.pop_front()
		var bsc := Vector3(randf_range(0.70, 1.35), randf_range(0.75, 1.25), randf_range(0.75, 1.30)) if is_wood else Vector3(randf_range(0.65, 1.45), randf_range(0.65, 1.35), randf_range(0.65, 1.45))
		var ang: float = randf() * TAU
		var spd: float = randf_range(2.2, 6.2)
		var vel := Vector3(cos(ang) * spd, randf_range(3.2, 7.0), sin(ang) * spd) + bias_3d * randf_range(1.8, 3.8)
		var ang_vel := Vector3(randf_range(-10.0, 10.0), randf_range(-9.0, 9.0), randf_range(-10.0, 10.0))
		d3._active_debris.append({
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
	if d3 == null or not d3.active or d3.vfx_root == null or d3._skid_dust_mesh == null:
		return
	var k: float = clampf(intensity, 0.1, 1.0)
	_stamp_history_trail(world_2d, 0.42 + k * 0.22, clampf(k * 0.52, 0.20, 0.58))
	var base_y: float = _sample_height_3d(world_2d) + 0.14 * lerpf(0.55, 1.0, k)
	var p3 := Vector3(world_2d.x * SCALE_2D_TO_3D, base_y, world_2d.y * SCALE_2D_TO_3D)
	for _i in range(clampi(count, 1, 6)):
		if d3._active_skid_dust.size() >= SKID_DUST_CAP:
			var old_d: Dictionary = d3._active_skid_dust.pop_front()
			var odn: Variant = old_d.get("node")
			if is_instance_valid(odn):
				(odn as Node).queue_free()
		var mi := MeshInstance3D.new()
		mi.mesh = d3._skid_dust_mesh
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
		d3.vfx_root.add_child(mi)
		var vk: float = lerpf(0.4, 1.0, k)
		d3._active_skid_dust.append({
			"node": mi,
			"mat": dmat,
			"vel": Vector3(randf_range(-0.65, 0.65) * vk, randf_range(0.55, 1.25) * vk, randf_range(-0.65, 0.65) * vk),
			"t": 0.0,
			"dur": randf_range(0.34, 0.52) * lerpf(0.7, 1.0, k),
			"base_sc": bsc,
			"a0": 0.44 * k,
		})

func _update_skid_dust_3d(delta: float) -> void:
	if d3 == null:
		return
	for i in range(d3._active_skid_dust.size() - 1, -1, -1):
		var sd: Dictionary = d3._active_skid_dust[i]
		var nd: Variant = sd.get("node")
		sd["t"] = float(sd["t"]) + delta
		var dur: float = maxf(0.08, float(sd["dur"]))
		if not is_instance_valid(nd) or float(sd["t"]) >= dur:
			if is_instance_valid(nd):
				(nd as Node).queue_free()
			d3._active_skid_dust.remove_at(i)
			continue
		var mi := nd as MeshInstance3D
		mi.position += (sd["vel"] as Vector3) * delta
		var frac: float = clampf(float(sd["t"]) / dur, 0.0, 1.0)
		var sc: float = float(sd["base_sc"]) * (1.0 + frac * 1.45)
		mi.scale = Vector3(sc, sc * 0.72, sc)
		var dmat: StandardMaterial3D = sd["mat"] as StandardMaterial3D
		if dmat != null:
			dmat.albedo_color.a = float(sd.get("a0", 0.44)) * (1.0 - frac)

func _register_callout_transient_node(nd: Node) -> void:
	if nd == null or not is_instance_valid(nd):
		return
	for i in range(_active_callout_nodes.size() - 1, -1, -1):
		var cur: Node = _active_callout_nodes[i]
		if not is_instance_valid(cur) or cur.is_queued_for_deletion():
			_active_callout_nodes.remove_at(i)
	while _active_callout_nodes.size() >= CALLOUT_TRANSIENT_NODE_CAP:
		var old_n: Node = _active_callout_nodes.pop_front()
		if is_instance_valid(old_n) and not old_n.is_queued_for_deletion():
			if old_n.get_parent() != null:
				old_n.get_parent().remove_child(old_n)
			old_n.queue_free()
	_active_callout_nodes.append(nd)


func _spawn_callout_ring_3d(pos3: Vector3, max_d: float, col: Color, dur: float, hdr_boost: float = 2.0, dust_wave: bool = false, delay: float = 0.0) -> void:
	if d3 == null or not d3.active or d3.vfx_root == null or not is_instance_valid(d3.vfx_root) or not d3.vfx_root.is_inside_tree():
		return
	var ring := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(max_d, max_d)
	ring.mesh = qm
	ring.position = pos3
	ring.rotation_degrees = Vector3(-90.0, randf() * 360.0, 0.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visible = (delay <= 0.001)
	if d3._shockwave_shader != null:
		var smat := ShaderMaterial.new()
		smat.shader = d3._shockwave_shader
		smat.render_priority = 7
		smat.set_shader_parameter("ring_color", Vector3(col.r, col.g, col.b))
		smat.set_shader_parameter("progress", 0.0)
		smat.set_shader_parameter("hdr_boost", hdr_boost)
		smat.set_shader_parameter("implode_mode", 0.0)
		smat.set_shader_parameter("dust_wave_mode", 1.0 if dust_wave else 0.0)
		ring.material_override = smat
		d3.vfx_root.add_child(ring)
		_register_callout_transient_node(ring)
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
		d3.vfx_root.add_child(ring)
		_register_callout_transient_node(ring)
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
	if d3 == null or not d3.active or d3.vfx_root == null or not is_instance_valid(d3.vfx_root) or not d3.vfx_root.is_inside_tree():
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
	d3.vfx_root.add_child(mi)
	_register_callout_transient_node(mi)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "position", pos3 + fwd3 * travel_m, dur).set_ease(Tween.EASE_OUT)
	if d3._kick_ribbon_shader != null:
		var smat := ShaderMaterial.new()
		smat.shader = d3._kick_ribbon_shader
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
	if d3 == null or not d3.active or d3._vfx_sparks_mmi == null:
		return
	var n_sp: int = clampi(count, 2, 18)
	var base_ang: float = atan2(dir_2d.y, dir_2d.x) if dir_2d.length_squared() > 0.0001 else 0.0
	for i in range(n_sp):
		if d3._active_sparks.size() >= VFX_SPARKS_CAP:
			d3._active_sparks.pop_front()
		var use_accent: bool = (i % 3 == 1)
		var ang: float = (float(i) / float(n_sp)) * TAU + randf_range(-0.16, 0.16) if radial else (base_ang + randf_range(-cone_rad, cone_rad))
		var spd: float = randf_range(spd_lo, spd_hi)
		d3._active_sparks.append({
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
	if d3 == null or not d3.active or d3.vfx_root == null or not is_instance_valid(d3.vfx_root) or not d3.vfx_root.is_inside_tree():
		return
	var k: String = kind.strip_edges().to_upper()
	var d2: Vector2 = dir_2d.normalized() if dir_2d.length_squared() > 0.0001 else Vector2.RIGHT
	var floor_y: float = _sample_height_3d(world_pos_2d)
	var base3 := Vector3(world_pos_2d.x * SCALE_2D_TO_3D, floor_y, world_pos_2d.y * SCALE_2D_TO_3D)
	var fwd3 := Vector3(d2.x, 0.0, d2.y)
	var side3 := Vector3(-d2.y, 0.0, d2.x)

	match k:
		"PERFECT_PARRY":
			_spawn_callout_ring_3d(base3 + Vector3(0.0, 0.34, 0.0), 4.65, Color(1.0, 0.88, 0.36), 0.24, 2.45, false, 0.0)
			_spawn_callout_ring_3d(base3 + Vector3(0.0, 0.96, 0.0), 2.70, Color(1.0, 0.98, 0.82), 0.14, 2.95, false, 0.0)
			_spawn_callout_ribbon_3d(
				base3 + Vector3(0.0, 0.96, 0.0) + fwd3 * 0.42, d2,
				0.52, 2.25, 1.45, Color(1.0, 0.94, 0.58), 1.05, 0.16, 8.4, 0.0
			)
			_spawn_callout_sparks_3d(
				base3 + Vector3(0.0, 1.05, 0.0), floor_y, 16,
				Color(1.0, 0.92, 0.56), Color(1.0, 0.99, 0.88),
				true, d2, PI, 6.4, 11.8, 1.4, 4.8, 0.18, 0.28,
				0.48, 1.08, 1.55, 2.90
			)
			spawn_flash_light_3d(base3 + Vector3(0.0, 1.05, 0.0), Color(1.0, 0.90, 0.48), 5.6, 0.18, 12.0)

		"CLANG", "SHIELD_CLANG", "ARMOR_CLANG":
			_spawn_callout_ring_3d(base3 + Vector3(0.0, 0.92, 0.0), 2.85, Color(0.92, 0.96, 1.0), 0.16, 2.75, false, 0.0)
			_spawn_callout_ring_3d(base3 + Vector3(0.0, 0.34, 0.0), 3.60, Color(1.0, 0.78, 0.32), 0.22, 2.25, false, 0.03)
			_spawn_callout_ribbon_3d(
				base3 + Vector3(0.0, 0.94, 0.0) + fwd3 * 0.28, d2,
				0.42, 1.85, 1.10, Color(1.0, 0.90, 0.52), 0.95, 0.14, 8.5, 0.0
			)
			_spawn_callout_sparks_3d(
				base3 + Vector3(0.0, 1.02, 0.0), floor_y, 14,
				Color(1.0, 0.88, 0.46), Color(0.90, 0.96, 1.0),
				false, d2, 0.78, 6.8, 12.6, 1.8, 5.4, 0.18, 0.32,
				0.85, 1.00, 1.45, 2.90
			)
			spawn_flash_light_3d(base3 + Vector3(0.0, 1.02, 0.0), Color(1.0, 0.88, 0.56), 4.6, 0.14, 10.5)

		"WALL_SLAM":
			_spawn_callout_ring_3d(base3 + Vector3(0.0, 0.22, 0.0), 4.80, Color(0.88, 0.78, 0.64), 0.28, 1.65, true, 0.0)
			_spawn_callout_ring_3d(base3 + Vector3(0.0, 0.56, 0.0), 3.30, Color(1.0, 0.56, 0.18), 0.22, 2.40, false, 0.02)
			_spawn_callout_ribbon_3d(
				base3 + Vector3(0.0, 0.84, 0.0) - fwd3 * 0.25, -d2,
				0.64, 2.15, 1.35, Color(1.0, 0.64, 0.24), 0.92, 0.18, 7.0, 0.0
			)
			_spawn_callout_sparks_3d(
				base3 + Vector3(0.0, 0.95, 0.0), floor_y, 14,
				Color(1.0, 0.62, 0.20), Color(1.0, 0.90, 0.55),
				false, -d2, 0.92, 5.2, 10.8, 2.0, 5.8, 0.22, 0.38,
				1.10, 1.15, 1.35, 2.70
			)
			spawn_skid_dust_3d(world_pos_2d, 4, 0.92)
			spawn_flash_light_3d(base3 + Vector3(0.0, 0.95, 0.0), Color(1.0, 0.60, 0.22), 4.8, 0.20, 11.5)
			_add_camera_punch_3d(d2, 0.22)

		"CHAIN_LINK":
			_spawn_callout_ring_3d(base3 + Vector3(0.0, 0.28, 0.0), 4.60, Color(1.0, 0.80, 0.24), 0.26, 2.55, false, 0.0)
			_spawn_callout_ring_3d(base3 + Vector3(0.0, 0.62, 0.0), 3.10, Color(0.36, 0.92, 1.0), 0.22, 2.45, false, 0.04)
			_spawn_callout_sparks_3d(
				base3 + Vector3(0.0, 0.90, 0.0), floor_y, 14,
				Color(1.0, 0.84, 0.32), Color(0.42, 0.94, 1.0),
				true, d2, PI, 5.4, 10.2, 2.4, 6.2, 0.22, 0.38,
				0.55, 1.05, 1.50, 2.85
			)
			spawn_flash_light_3d(base3 + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.80, 0.30), 5.2, 0.22, 12.5)

		"COUNTER":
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
			spawn_skid_dust_3d(world_pos_2d, 2, 0.62)
			spawn_flash_light_3d(base3 + Vector3(0.0, 1.0, 0.0), Color(1.0, 0.56, 0.14), 4.2, 0.16, 10.5)

		"PUNISH":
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
			spawn_skid_dust_3d(world_pos_2d, 2, 0.72)
			spawn_flash_light_3d(base3 + Vector3(0.0, 1.05, 0.0), Color(1.0, 0.34, 0.16), 5.2, 0.24, 13.0)

		"VOLLEY_SPIKE":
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
			if d3._skid_dust_mesh != null:
				for wi in range(3):
					if d3._active_skid_dust.size() >= SKID_DUST_CAP:
						var old_d: Dictionary = d3._active_skid_dust.pop_front()
						var odn: Variant = old_d.get("node")
						if is_instance_valid(odn):
							(odn as Node).queue_free()
					var mi := MeshInstance3D.new()
					mi.mesh = d3._skid_dust_mesh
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
					d3.vfx_root.add_child(mi)
					d3._active_skid_dust.append({
						"node": mi,
						"mat": dmat,
						"vel": wake3 * randf_range(1.9, 3.2) + side3 * (lat_off * 0.65) + Vector3(0.0, randf_range(0.16, 0.34), 0.0),
						"t": 0.0,
						"dur": randf_range(0.22, 0.30),
						"base_sc": bsc,
						"a0": 0.26,
					})

func _sync_stasis_arrows_3d(_delta: float) -> void:
	if d3 == null or m == null or d3.reticle_root == null or d3._stasis_shaft_mesh == null or d3._stasis_head_mesh == null:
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

	for eid_k in d3._stasis_arrows_3d.keys().duplicate():
		if not wanted.has(eid_k):
			var sd: Dictionary = d3._stasis_arrows_3d[eid_k]
			var rn: Variant = sd.get("root")
			if is_instance_valid(rn):
				(rn as Node).queue_free()
			d3._stasis_arrows_3d.erase(eid_k)

	for eid_k in wanted.keys():
		var e: Dictionary = wanted[eid_k]
		if not d3._stasis_arrows_3d.has(eid_k):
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
			shaft.mesh = d3._stasis_shaft_mesh
			shaft.material_override = am
			shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			shaft.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			arrow_piv.add_child(shaft)

			var head := MeshInstance3D.new()
			head.mesh = d3._stasis_head_mesh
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
			if d3._mats.get("reticle") != null:
				amat = (d3._mats["reticle"] as ShaderMaterial).duplicate() as ShaderMaterial
				amat.set_shader_parameter("reticle_color", Vector3(0.98, 0.78, 0.18))
				amat.set_shader_parameter("reticle_alpha", 0.90)
				amat.set_shader_parameter("spin_speed", 3.2)
				aura.material_override = amat
			else:
				aura.material_override = am
			aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(aura)

			d3.reticle_root.add_child(root)
			d3._stasis_arrows_3d[eid_k] = {
				"root": root,
				"pivot": arrow_piv,
				"shaft": shaft,
				"head": head,
				"aura": aura,
				"mat": am,
				"aura_mat": amat,
			}

		var sd: Dictionary = d3._stasis_arrows_3d[eid_k]
		var root_n: Node3D = sd["root"] as Node3D
		var piv_n: Node3D = sd["pivot"] as Node3D
		var shaft_n: MeshInstance3D = sd["shaft"] as MeshInstance3D
		var head_n: MeshInstance3D = sd["head"] as MeshInstance3D
		var aura_n: MeshInstance3D = sd["aura"] as MeshInstance3D
		var am_n: StandardMaterial3D = sd["mat"] as StandardMaterial3D
		var amat_n: ShaderMaterial = sd["aura_mat"] as ShaderMaterial

		var w2: Vector2 = e["wpos"] if e.has("wpos") else m._grid_to_world(e.get("pos", Vector2i.ZERO))
		var gy: float = _sample_height_3d(w2)
		var hz_s: float = maxf(0.0, float(e.get("height_z", 0.0)))
		root_n.position = Vector3(w2.x * SCALE_2D_TO_3D, gy, w2.y * SCALE_2D_TO_3D)
		aura_n.position = Vector3(0.0, 0.08, 0.0)

		var st_rem: float = float(e.get("stasis_timer", 0.0))
		var hits: int = int(e.get("stasis_hits", 0))
		var stored: Vector2 = e.get("stasis_stored_vel", Vector2.ZERO)
		var col_s: Color = Color("#fbbf24") if hits <= 1 else (Color("#f97316") if hits == 2 else Color("#ef4444"))
		var pulse_f: float = 0.70 + 0.30 * sin(d3._time * (26.0 if st_rem < 0.7 else 11.0))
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
	if d3 == null:
		return
	var mm_st: MultiMesh = d3._vfx_debris_stone_mmi.multimesh if (d3._vfx_debris_stone_mmi != null and is_instance_valid(d3._vfx_debris_stone_mmi)) else null
	var mm_wd: MultiMesh = d3._vfx_debris_wood_mmi.multimesh if (d3._vfx_debris_wood_mmi != null and is_instance_valid(d3._vfx_debris_wood_mmi)) else null
	if mm_st == null and mm_wd == null:
		d3._active_debris.clear()
		return
	if d3._active_debris.is_empty():
		if mm_st != null and mm_st.visible_instance_count != 0:
			mm_st.visible_instance_count = 0
		if mm_wd != null and mm_wd.visible_instance_count != 0:
			mm_wd.visible_instance_count = 0
		return
	var st_i: int = 0
	var wd_i: int = 0
	for i in range(d3._active_debris.size() - 1, -1, -1):
		var dd: Dictionary = d3._active_debris[i]
		var t_d: float = float(dd["t"]) + delta
		dd["t"] = t_d
		var dur: float = maxf(0.1, float(dd["dur"]))
		if t_d >= dur:
			d3._active_debris.remove_at(i)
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
	if d3 == null or not d3.active or m == null or d3.reticle_root == null or d3._mats.get("reticle") == null:
		return
	var wanted: Dictionary = {}
	for e in m.entities:
		if int(e.get("hp", 0)) <= 0 or not m.is_entity_in_fov(e):
			continue
		if str(e.get("prop_kind", "")) == "OIL_CASK" and (int(e.get("fuse_turns", 0)) > 0 or bool(e.get("fuse_lit", false))):
			var gp: Vector2i = e["pos"]
			var k: String = "fuse_%s" % str(e.get("id", gp))
			wanted[k] = {"pos": gp, "sz": 5.6, "col": Vector3(1.0, 0.28, 0.12)}
	for k in d3._danger_ring_nodes.keys().duplicate():
		if not wanted.has(k):
			var dn: Variant = d3._danger_ring_nodes[k]
			if is_instance_valid(dn):
				(dn as Node).queue_free()
			d3._danger_ring_nodes.erase(k)
	for k in wanted.keys():
		var wd: Dictionary = wanted[k]
		var gp: Vector2i = wd["pos"]
		var p3 := Builder.grid_to_3d_center(gp, int(m.elevation.get(gp, 1))) + Vector3(0.0, 0.07, 0.0)
		if not d3._danger_ring_nodes.has(k):
			var dr := MeshInstance3D.new()
			var dq := QuadMesh.new()
			var sz_d: float = float(wd["sz"])
			dq.size = Vector2(sz_d, sz_d)
			dr.mesh = dq
			dr.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			var dmat := (d3._mats["reticle"] as ShaderMaterial).duplicate() as ShaderMaterial
			dmat.set_shader_parameter("reticle_color", wd["col"])
			dmat.set_shader_parameter("reticle_alpha", 0.85)
			dmat.set_shader_parameter("spin_speed", 3.2)
			dr.material_override = dmat
			dr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			d3.reticle_root.add_child(dr)
			d3._danger_ring_nodes[k] = dr
		var node_d: MeshInstance3D = d3._danger_ring_nodes[k] as MeshInstance3D
		if is_instance_valid(node_d):
			node_d.position = p3

func spawn_popup_3d(grid_pos: Vector2i, text: String, col: Color) -> void:
	if d3 == null or not d3.active or m == null:
		return
	var p3 := Builder.grid_to_3d_center(grid_pos, int(m.elevation.get(grid_pos, 1))) + Vector3(randf_range(-0.35, 0.35), 2.15, randf_range(-0.25, 0.25))
	var near_n: int = 0
	for epd in d3._popups_3d:
		if epd is Dictionary and float((epd as Dictionary).get("t", 1.0)) < 0.95:
			var ep3: Vector3 = (epd as Dictionary).get("pos3", Vector3.ZERO) as Vector3
			var dx_p: float = ep3.x - p3.x
			var dz_p: float = ep3.z - p3.z
			if dx_p * dx_p + dz_p * dz_p <= 9.0:
				near_n += 1
	d3._popups_3d.append({"pos3": p3, "text": text, "col": col, "t": 0.0, "dur": 0.96, "y_off_px": float(mini(near_n, 6)) * 28.0})

func _update_popups_3d(delta: float) -> void:
	if d3 == null:
		return
	for i in range(d3._popups_3d.size() - 1, -1, -1):
		var pd: Dictionary = d3._popups_3d[i]
		pd["t"] = float(pd["t"]) + delta
		pd["pos3"] = (pd["pos3"] as Vector3) + Vector3(0.0, delta * 1.45, 0.0)
		if float(pd["t"]) >= float(pd["dur"]):
			d3._popups_3d.remove_at(i)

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
	if d3 == null:
		return
	for entry in d3._apex_ring_pool:
		var rn: Variant = entry.get("node")
		if is_instance_valid(rn):
			(rn as Node3D).visible = false
	for entry in d3._apex_tether_pool:
		var tn: Variant = entry.get("node")
		if is_instance_valid(tn):
			(tn as Node3D).visible = false
	for entry in d3._apex_line_pool:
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
		mi.layers = 2
		mi.visible = false
		d3.apex_fx_root.add_child(mi)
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
		mi2.layers = 2
		mi2.visible = false
		d3.apex_fx_root.add_child(mi2)
		entry["node"] = mi2
		entry["mat"] = mat2
	return entry

func sync_apex_indicators_3d(indicators: Variant = null) -> void:
	if d3 == null or not is_instance_valid(d3.apex_fx_root):
		return
	var ind_list: Array = []
	if indicators is Array:
		ind_list = indicators as Array
	elif m != null and m.realtime != null and m.realtime.get("apex") != null:
		var apex_obj: Variant = m.realtime.get("apex")
		if apex_obj != null and apex_obj.get("_indicators_buf") is Array:
			ind_list = apex_obj.get("_indicators_buf") as Array

	if not d3.active or ind_list.is_empty():
		_hide_all_apex_indicators()
		return

	if d3._apex_ring_mesh == null:
		d3._apex_ring_mesh = TorusMesh.new()
		d3._apex_ring_mesh.inner_radius = 0.90
		d3._apex_ring_mesh.outer_radius = 1.0
		d3._apex_ring_mesh.rings = 28
	if d3._apex_tether_mesh == null:
		d3._apex_tether_mesh = CylinderMesh.new()
		d3._apex_tether_mesh.top_radius = 0.045
		d3._apex_tether_mesh.bottom_radius = 0.045
		d3._apex_tether_mesh.height = 1.0
		d3._apex_tether_mesh.radial_segments = 8
	if d3._apex_line_mesh == null:
		d3._apex_line_mesh = BoxMesh.new()
		d3._apex_line_mesh.size = Vector3(0.11, 0.038, 1.0)

	var used_rings: int = 0
	var used_tethers: int = 0
	var used_lines: int = 0
	var fp_hide_self_ind: bool = d3._cam_fp_hide_hero
	var fp_has_pw2: bool = (fp_hide_self_ind and m != null and not m.player_ent.is_empty())
	var fp_pw2: Vector2 = m.player_ent.get("wpos", Vector2.ZERO) if fp_has_pw2 else Vector2.ZERO

	for raw_ind in ind_list:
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
			var slot_r: Dictionary = _acquire_apex_pool_slot(d3._apex_ring_pool, used_rings, d3._apex_ring_mesh, "ApexRing3D")
			var mi_r: MeshInstance3D = slot_r["node"] as MeshInstance3D
			var mat_r: StandardMaterial3D = slot_r["mat"] as StandardMaterial3D
			var hz_r: float = maxf(0.0, float(ind.get("height_z", 0.0)))
			var rad_px: float = maxf(6.0, float(ind.get("radius_px", 36.0)))
			var col_r: Color = ind.get("color", Color("#fbbf24"))
			var alpha_r: float = clampf(float(ind.get("alpha", 0.85)), 0.0, 1.0)
			var pulse_r: float = clampf(float(ind.get("pulse", 0.0)), 0.0, 2.0)
			var p_sin: float = sin(d3._time * 8.5)
			var r3d: float = rad_px * SCALE_2D_TO_3D * (1.0 + pulse_r * 0.055 * p_sin)
			var hdr_r: float = 0.85 if fp_hide_self_ind else (1.55 + pulse_r * 0.65 * (0.5 + 0.5 * p_sin))
			if fp_hide_self_ind:
				alpha_r = minf(alpha_r, 0.35)
			mi_r.position = Vector3(wpos_r.x * SCALE_2D_TO_3D, _sample_height_3d(wpos_r) + hz_r + 0.08, wpos_r.y * SCALE_2D_TO_3D)
			mi_r.rotation = Vector3.ZERO
			mi_r.scale = Vector3(r3d, 0.22, r3d)
			mat_r.albedo_color = Color(col_r.r * hdr_r, col_r.g * hdr_r, col_r.b * hdr_r, alpha_r)
			mi_r.visible = alpha_r > 0.01
			used_rings += 1
		elif kind == "TETHER":
			if used_tethers >= APEX_TETHER_POOL_CAP:
				continue
			var slot_t: Dictionary = _acquire_apex_pool_slot(d3._apex_tether_pool, used_tethers, d3._apex_tether_mesh, "ApexTether3D")
			var mi_t: MeshInstance3D = slot_t["node"] as MeshInstance3D
			var mat_t: StandardMaterial3D = slot_t["mat"] as StandardMaterial3D
			var wpos_t: Vector2 = ind.get("wpos", Vector2.ZERO)
			var hz_t: float = maxf(0.05, float(ind.get("height_z", 1.0)))
			var col_t: Color = ind.get("color", Color("#38bdf8"))
			var alpha_t: float = clampf(float(ind.get("alpha", 0.78)), 0.0, 1.0)
			var y_bot: float = _sample_height_3d(wpos_t) + 0.04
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
			var slot_l: Dictionary = _acquire_apex_pool_slot(d3._apex_line_pool, used_lines, d3._apex_line_mesh, "ApexLine3D")
			var mi_l: MeshInstance3D = slot_l["node"] as MeshInstance3D
			var mat_l: StandardMaterial3D = slot_l["mat"] as StandardMaterial3D
			var to_w: Vector2 = ind.get("to_w", Vector2.ZERO)
			var col_l: Color = ind.get("color", Color("#38bdf8"))
			var alpha_l: float = clampf(float(ind.get("alpha", 0.85)), 0.0, 1.0)
			var hdr_l: float = 0.85 if fp_hide_self_ind else 1.75
			if fp_hide_self_ind:
				alpha_l = minf(alpha_l, 0.35)
			var a3 := Vector3(from_w.x * SCALE_2D_TO_3D, _sample_height_3d(from_w) + 0.35, from_w.y * SCALE_2D_TO_3D)
			var b3 := Vector3(to_w.x * SCALE_2D_TO_3D, _sample_height_3d(to_w) + 0.35, to_w.y * SCALE_2D_TO_3D)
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

	for ri in range(used_rings, d3._apex_ring_pool.size()):
		var rn: Variant = d3._apex_ring_pool[ri].get("node")
		if is_instance_valid(rn):
			(rn as Node3D).visible = false
	for ti in range(used_tethers, d3._apex_tether_pool.size()):
		var tn: Variant = d3._apex_tether_pool[ti].get("node")
		if is_instance_valid(tn):
			(tn as Node3D).visible = false
	for li in range(used_lines, d3._apex_line_pool.size()):
		var ln: Variant = d3._apex_line_pool[li].get("node")
		if is_instance_valid(ln):
			(ln as Node3D).visible = false

func spawn_paradox_implosion_3d(grid_pos: Vector2i) -> void:
	if d3 == null or not d3.active or d3.vfx_root == null or m == null:
		return
	var p3 := Builder.grid_to_3d_center(grid_pos, int(m.elevation.get(grid_pos, 1))) + Vector3(0.0, 0.24, 0.0)
	var holder := Node3D.new()
	holder.name = "ParadoxImplosion3D"
	holder.position = p3
	d3.vfx_root.add_child(holder)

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
		if d3 != null and is_instance_valid(d3) and d3.active and is_instance_valid(d3.vfx_root):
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
	if d3 == null or not d3.active or d3.vfx_root == null:
		return
	var d2: Vector2 = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	var base_y: float = _sample_height_3d(origin_w) + 0.56
	var orig3 := Vector3(origin_w.x * SCALE_2D_TO_3D, base_y, origin_w.y * SCALE_2D_TO_3D)
	var len_3d: float = clampf(length_px * SCALE_2D_TO_3D, 2.2, 16.0)
	var yaw: float = atan2(d2.x, d2.y)

	var holder := Node3D.new()
	holder.name = "AtomizerCone3D"
	holder.position = orig3
	holder.rotation = Vector3(0.0, yaw, 0.0)
	d3.vfx_root.add_child(holder)

	var fwd3 := Vector3(d2.x, 0.0, d2.y)
	spawn_flash_light_3d(orig3 + fwd3 * (len_3d * 0.35) + Vector3(0.0, 0.65, 0.0), col, 4.6, 0.32)

	var tw := holder.create_tween()
	tw.set_parallel(true)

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
	if d3 == null or not d3.active or d3.vfx_root == null or not is_instance_valid(d3.vfx_root):
		return
	var floor_y: float = _sample_height_3d(world_pos_2d)
	var pos3 := Vector3(world_pos_2d.x * SCALE_2D_TO_3D, floor_y + maxf(0.25, height_z), world_pos_2d.y * SCALE_2D_TO_3D)
	if d3.vfx_root.is_inside_tree():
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
# Neuro-Visual Impact Flash, Chronostasis Dip, Warp, Dynamic Vignette & Fore-Frame
# ==============================================================================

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
	if d3 == null:
		return
	d3.impact_flash_enabled = on
	if not on:
		d3._impact_flash_t = 0.0
		d3._impact_flash_strength = 0.0
		if m != null and m.vig_mat != null:
			m.vig_mat.set_shader_parameter("impact_flash", 0.0)

func set_fore_frame_enabled(on: bool) -> void:
	if d3 == null:
		return
	d3.fore_frame_enabled = on
	_update_fore_frame_visibility()

func trigger_pre_impact_dip(dur_sec: float = 0.016) -> void:
	if d3 == null:
		return
	if m != null and bool(m.get("reduced_motion_enabled")):
		return
	d3._pre_impact_dip_dur = maxf(0.008, dur_sec)
	d3._pre_impact_dip_t = d3._pre_impact_dip_dur
	if m != null and m.vig_mat != null:
		m.vig_mat.set_shader_parameter("pre_impact_dip", 1.0)

func get_visual_fatigue_level() -> float:
	if d3 == null:
		return 0.0
	return d3._visual_fatigue

func reset_visual_neuro_state() -> void:
	if d3 == null:
		return
	d3._cam_spring_pos_3d = Vector3.ZERO
	d3._cam_spring_vel_3d = Vector3.ZERO
	d3._cam_platform_dist = 0.0
	d3._cam_platform_pitch = 0.0
	d3._pre_impact_dip_t = 0.0
	d3._visual_fatigue = 0.0
	d3._last_flash_ms = -1
	d3._action_focus_env = 0.0
	d3._hero_uv_smooth = Vector2(0.5, 0.5)
	d3._threat_arc_dir_smooth = Vector2.ZERO
	d3._threat_arc_amt_smooth = 0.0
	d3._impact_flash_t = 0.0
	d3._impact_flash_strength = 0.0
	if m != null and m.vig_mat != null:
		m.vig_mat.set_shader_parameter("impact_flash", 0.0)
		m.vig_mat.set_shader_parameter("pre_impact_dip", 0.0)
		m.vig_mat.set_shader_parameter("action_focus", 0.0)
		m.vig_mat.set_shader_parameter("hero_uv", Vector2(0.5, 0.5))
		m.vig_mat.set_shader_parameter("threat_arc_dir", Vector2.ZERO)
		m.vig_mat.set_shader_parameter("threat_arc_amt", 0.0)

func trigger_impact_flash(strength: float = 1.0, zoom_punch: float = 0.075) -> void:
	if d3 == null:
		return
	var rm_on: bool = (m != null and bool(m.get("reduced_motion_enabled")))
	if d3.impact_flash_enabled:
		var now_ms: int = Time.get_ticks_msec()
		if d3._last_flash_ms >= 0 and now_ms > d3._last_flash_ms:
			var dt_wall: float = float(now_ms - d3._last_flash_ms) * 0.001
			if dt_wall > 0.05:
				d3._visual_fatigue *= exp(-dt_wall / 20.0)
				if d3._visual_fatigue < 0.002:
					d3._visual_fatigue = 0.0
		d3._last_flash_ms = now_ms
		var eff_fat: float = clampf((d3._visual_fatigue - 0.25) / 0.75, 0.0, 1.0)
		var fat_scale: float = lerpf(1.0, 0.60, eff_fat)
		var rm_scale: float = 0.45 if rm_on else 1.0
		d3._impact_flash_dur = 0.033
		d3._impact_flash_t = d3._impact_flash_dur
		d3._impact_flash_strength = clampf(strength * fat_scale * rm_scale, 0.0, 1.0)
		if m != null and m.vig_mat != null:
			m.vig_mat.set_shader_parameter("impact_flash", d3._impact_flash_strength)
		d3._visual_fatigue = clampf(d3._visual_fatigue + 0.22 * clampf(strength, 0.0, 1.0), 0.0, 1.0)
	if zoom_punch > 0.001:
		var zp_scale: float = 0.30 if rm_on else 1.0
		d3._zoom_punch_dur = 0.160
		d3._zoom_punch_t = d3._zoom_punch_dur
		d3._zoom_punch_amt = clampf(zoom_punch * zp_scale, 0.0, 0.14)

func trigger_visual_warp(duration: float = 0.55) -> void:
	if d3 == null:
		return
	d3._warp_pulse_dur = maxf(0.08, duration)
	d3._warp_pulse_t = d3._warp_pulse_dur
	if m != null and m.vig_mat != null:
		m.vig_mat.set_shader_parameter("warp_pulse", 1.0)

func _step_cinematic_fx(delta: float) -> void:
	if d3 == null:
		return
	var dt: float = maxf(0.0, delta)
	if d3._impact_flash_t > 0.0:
		d3._impact_flash_t = maxf(0.0, d3._impact_flash_t - dt)
	if d3._zoom_punch_t > 0.0:
		d3._zoom_punch_t = maxf(0.0, d3._zoom_punch_t - dt)
	if d3._warp_pulse_t > 0.0:
		d3._warp_pulse_t = maxf(0.0, d3._warp_pulse_t - dt)
	if d3._pre_impact_dip_t > 0.0:
		d3._pre_impact_dip_t = maxf(0.0, d3._pre_impact_dip_t - dt)
	var fl_v: float = (d3._impact_flash_strength * clampf(d3._impact_flash_t / d3._impact_flash_dur, 0.0, 1.0)) if (d3._impact_flash_t > 0.0 and d3.impact_flash_enabled) else 0.0
	var wu: float = clampf(d3._warp_pulse_t / d3._warp_pulse_dur, 0.0, 1.0) if d3._warp_pulse_t > 0.0 else 0.0
	var wp_v: float = wu * wu * (3.0 - 2.0 * wu)
	var dip_v: float = clampf(d3._pre_impact_dip_t / maxf(0.008, d3._pre_impact_dip_dur), 0.0, 1.0) if d3._pre_impact_dip_t > 0.0 else 0.0
	if fl_v > 0.05 or wp_v > 0.1:
		d3._visual_fatigue = clampf(d3._visual_fatigue + (1.0 - d3._visual_fatigue) * (1.0 - exp(-dt / 30.0)), 0.0, 1.0)
	elif d3._visual_fatigue > 0.0:
		d3._visual_fatigue *= exp(-dt / 20.0)
		if d3._visual_fatigue < 0.0001:
			d3._visual_fatigue = 0.0
	var uv_goal: Vector2 = Vector2(0.5, 0.5)
	if m != null and not m.player_ent.is_empty() and d3.cam3d != null and is_instance_valid(d3.cam3d) and d3.cam3d.is_inside_tree():
		var vp_c: Viewport = d3.cam3d.get_viewport()
		if vp_c != null:
			var vp_sz: Vector2 = vp_c.get_visible_rect().size
			if vp_sz.x > 1.0 and vp_sz.y > 1.0:
				var pw_c: Vector2 = m.player_ent.get("wpos", Vector2.ZERO)
				var h_pos3 := Vector3(pw_c.x * SCALE_2D_TO_3D, _sample_height_3d(pw_c) + 0.9, pw_c.y * SCALE_2D_TO_3D)
				if not d3.cam3d.is_position_behind(h_pos3):
					var sp_c: Vector2 = d3.cam3d.unproject_position(h_pos3)
					uv_goal = Vector2(clampf(sp_c.x / vp_sz.x, 0.15, 0.85), clampf(sp_c.y / vp_sz.y, 0.15, 0.85))
	d3._hero_uv_smooth = d3._hero_uv_smooth.lerp(uv_goal, minf(1.0, dt * 10.0)) if dt > 0.0 else uv_goal
	var has_active_threat: bool = false
	var best_urg: float = 0.0
	var best_dir: Vector2 = Vector2.ZERO
	if m != null and not m.player_ent.is_empty():
		var p_w2: Vector2 = m.player_ent.get("wpos", Vector2.ZERO)
		var min_de_sq: float = 0.36 if d3._cam_ots_snap_active else 2.25
		var yr_ta: float = deg_to_rad(d3._cam_yaw_deg)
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
	d3._action_focus_env = lerpf(d3._action_focus_env, focus_goal, minf(1.0, dt * (5.0 if focus_goal > d3._action_focus_env else 3.0)))
	if d3._action_focus_env < 0.001 and focus_goal == 0.0:
		d3._action_focus_env = 0.0
	if best_urg > 0.0:
		if d3._threat_arc_amt_smooth < 0.01:
			d3._threat_arc_dir_smooth = best_dir
		else:
			var bl_d: Vector2 = d3._threat_arc_dir_smooth.lerp(best_dir, minf(1.0, dt * 12.0))
			d3._threat_arc_dir_smooth = bl_d.normalized() if bl_d.length_squared() > 0.0001 else best_dir
		d3._threat_arc_amt_smooth = lerpf(d3._threat_arc_amt_smooth, best_urg, minf(1.0, dt * 10.0))
	else:
		d3._threat_arc_amt_smooth = lerpf(d3._threat_arc_amt_smooth, 0.0, minf(1.0, dt * 8.0))
		if d3._threat_arc_amt_smooth < 0.002:
			d3._threat_arc_amt_smooth = 0.0
			d3._threat_arc_dir_smooth = Vector2.ZERO
	if m != null and m.vig_mat != null:
		# Update dynamic per-frame uniforms only; preserve FoundryLightingRig3D's static preset uniforms
		# (cas_sharpness, anamorphic_streak, contrast_punch, shadow_tint, hi_tint, dof_strength).
		var imp_pulse: float = clampf((float(m.shake_strength) - 6.5) / 14.0, 0.0, 0.55)
		var low_hp_p: float = 0.0
		if not m.player_ent.is_empty():
			var php: float = float(m.player_ent.get("hp", 30))
			var pmax: float = maxf(1.0, float(m.player_ent.get("max_hp", 30)))
			var hp_ratio: float = php / pmax
			if php > 0.0 and hp_ratio <= 0.32:
				low_hp_p = clampf((0.32 - hp_ratio) / 0.32, 0.0, 1.0)
		var foc_p: float = float(m.realtime.focus_blend) if m.realtime != null else 0.0
		m.vig_mat.set_shader_parameter("impact_flash", fl_v)
		m.vig_mat.set_shader_parameter("impact_pulse", imp_pulse)
		m.vig_mat.set_shader_parameter("warp_pulse", wp_v)
		m.vig_mat.set_shader_parameter("pre_impact_dip", dip_v)
		m.vig_mat.set_shader_parameter("low_hp_pulse", low_hp_p)
		m.vig_mat.set_shader_parameter("focus_pulse", foc_p)
		m.vig_mat.set_shader_parameter("beat_phase", _get_music_beat_phase())
		m.vig_mat.set_shader_parameter("hero_uv", d3._hero_uv_smooth)
		m.vig_mat.set_shader_parameter("action_focus", d3._action_focus_env)
		m.vig_mat.set_shader_parameter("threat_arc_dir", d3._threat_arc_dir_smooth)
		m.vig_mat.set_shader_parameter("threat_arc_amt", d3._threat_arc_amt_smooth)
		m.vig_mat.set_shader_parameter("high_vis_ui", 1.0 if bool(m.get("high_vis_telegraphs_enabled")) else 0.0)
	_update_fore_frame_visibility()
	if d3._fore_frame_layer != null and d3._fore_frame_layer.visible and not d3._fore_frame_rects.is_empty():
		var map_cx: float = float(maxi(1, d3._fov_w)) * TILE_3D * 0.5
		var map_cz: float = float(maxi(1, d3._fov_h)) * TILE_3D * 0.5
		var px_shift: float = clampf(-(d3._cam_focus_3d.x - map_cx) * TILE_SIZE * 0.5 * 0.12, -38.0, 38.0)
		var py_shift: float = clampf(-(d3._cam_focus_3d.z - map_cz) * TILE_SIZE * 0.5 * 0.04, -5.0, 5.0)
		for fd in d3._fore_frame_rects:
			var tr: TextureRect = fd["ctrl"] as TextureRect
			if tr == null or not is_instance_valid(tr):
				continue
			var sway: float = sin(d3._time * 1.15 + float(fd["phase"])) * float(fd["sway"])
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
		var ny: float = float(y) / float(H - 1)
		var ey: float = (1.0 - ny) if is_bottom else ny
		var edge_fade: float = 1.0 - smoothstep(0.68, 0.98, ey)
		for x in range(W):
			var nx: float = float(x) / float(W - 1)
			var corner_fade: float = 1.0 - smoothstep(0.55, 0.98, nx)
			var val: float = 0.0
			var beam_y: float = 0.62 - nx * 0.58 if not is_bottom else 0.44 - nx * 0.42
			if ey < beam_y:
				val = maxf(val, 0.85)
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
	if d3 == null:
		return
	var ff_layer := CanvasLayer.new()
	ff_layer.name = "ForegroundFrameLayer"
	ff_layer.layer = 0
	d3.add_child(ff_layer)
	d3._fore_frame_layer = ff_layer

	var ff_ctrl := Control.new()
	ff_ctrl.name = "ForegroundFrameRoot"
	ff_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	ff_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ff_ctrl.clip_contents = true
	ff_layer.add_child(ff_ctrl)
	d3._fore_frame_ctrl = ff_ctrl

	var top_tex: ImageTexture = _make_blurred_frame_silhouette(false)
	var bot_tex: ImageTexture = _make_blurred_frame_silhouette(true)
	d3._fore_frame_textures = [top_tex, bot_tex]
	d3._fore_frame_rects.clear()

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
		ff_ctrl.add_child(tr)
		d3._fore_frame_rects.append({
			"ctrl": tr,
			"bl": float(sp["bl"]),
			"br": float(sp["br"]),
			"is_bot": bool(sp["bot"]),
			"phase": float(sp["phase"]),
			"sway": float(sp["sway"]),
			"mult": float(sp["mult"]),
		})

func _update_fore_frame_visibility() -> void:
	if d3 == null or d3._fore_frame_layer == null or not is_instance_valid(d3._fore_frame_layer):
		return
	var modal_up: bool = (m != null and m.modal_overlay != null and m.modal_overlay.visible)
	var intro_up: bool = (m != null and bool(m.intro_pan_active))
	var show_ff: bool = d3.active and d3.fore_frame_enabled and d3.atmosphere_preset != "PERFORMANCE" and not modal_up and not intro_up
	d3._fore_frame_layer.visible = show_ff
	if show_ff and d3._fore_frame_ctrl != null and is_instance_valid(d3._fore_frame_ctrl):
		d3._fore_frame_ctrl.modulate.a = 0.40 if d3.atmosphere_preset == "CINEMATIC" else 0.26
