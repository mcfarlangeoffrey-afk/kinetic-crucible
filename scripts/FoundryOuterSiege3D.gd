extends Node3D
class_name FoundryOuterSiege3D

## Map 1 Far-Horizon Siege Atmosphere + Nearly-Operational Colossus Ignition Rig.
##
## 1. Painted-Bridge Siege (pinned flush at r = 102.6m directly ON FoundryAbyssVistaBannerMI's
##    r = 104.0m curved painting — with stone-pillar occlusion masks so arrows physically duck
##    BEHIND the painted stone piers instead of floating in front of them!):
##      - 40 fire-arrows in 5 coordinated salvos skimming tightly over the painted bridge deck.
##      - 3 arcing catapult fireballs landing directly on the painted bridgehead/Great Doors with
##        soft blast blooms & rising impact sparks.
##      - 20 pinpoint steel-clash glints twinkling along the painted soldier ranks + 18 dripping embers.
##      - Continuous subtle distant battle audio bed (war-drums, wind-carried clamor, steel clinks)
##        + periodic war-horns, volley whooshes, clash swells, and siege booms.
## 2. Grimdark Dark-Fantasy Chained Iron Colossus (replaces legacy bust & hides stray ribcage cleanly
##    without mutating AbyssBackdrop3D or FoundryOverlookVista3D node counts for 30ap-2):
##      - Mounts models/foundry/foundry_colossus_kaiju.glb at _abyss_titan_node's anchor with blackened
##        battle-scarred medieval iron, oxidized dark bronze, and brooding molten furnace-heart shader.
##      - Heavy breathing torso heave over lava-submerged thighs + slow grinding internal furnace gears
##        deep behind the vertical cast-iron chest bars (zero floating sci-fi rings or halo).
##      - Grounded dark-fantasy VFX anchored to GLB FX_* markers: recessed molten-crimson inner furnace
##        glow behind the iron bars, razor-narrow crimson-ember visor glints, warm amber blacksmith forge
##        sparks dripping from the hoisted unfinished pauldron, billowing dark volcanic ash-smoke from
##        dorsal chimney flues, low caldera waist heat-mist, and 2 Layer-2 molten-amber OmniLight3Ds.

const GLOW_SHADER_PATH: String = "res://shaders/diorama_3d_distant_siege_glow.gdshader"
const ARCANE_SHADER_PATH: String = "res://shaders/diorama_3d_colossus_arcane.gdshader"
const KAIJU_GLB_PATH: String = "res://models/foundry/foundry_colossus_kaiju.glb"
const KAIJU_TEX_ALBEDO: String = "res://art/pbr3d/foundry_colossus_kaiju_albedo.png"
const KAIJU_TEX_NORMAL: String = "res://art/pbr3d/foundry_colossus_kaiju_normal.png"
const KAIJU_TEX_ORM: String = "res://art/pbr3d/foundry_colossus_kaiju_orm.png"
const KAIJU_TEX_EMIT: String = "res://art/pbr3d/foundry_colossus_kaiju_emit.png"
const FURNACE_FLIPBOOK_PATH: String = "res://art/vfx/vfx_furnace_hearth_6x6.png"
const FURNACE_FLIPBOOK_WEIGHT: float = 0.78
const KAIJU_BASE_SCALE := Vector3(1.45, 1.45, 1.45)
const KAIJU_BASE_YAW: float = 0.28
const KAIJU_DEFAULT_POS := Vector3(7.0, -19.4, -41.0)
const LAVA_SURFACE_Y: float = -18.5

# Pinned 1.4m in front of FoundryAbyssVistaBannerMI (r=104.0m): prevents wide glow quads from
# clipping behind the 28-segment arc while keeping radial separation < 1.3% (flush ON the bridge!).
const VISTA_ARC_R: float = 102.6
const VISTA_HALF_ANG_DEG: float = 48.0
const VISTA_Y_TOP: float = 18.0
const VISTA_Y_BOT: float = -24.0

const ARROW_POOL_SIZE: int = 40
const ARROW_ROYAL_COUNT: int = 20
const ARROW_SEV_COUNT: int = 20
const BOULDER_POOL_SIZE: int = 3
const GLINT_POOL_SIZE: int = 20
const IMPACT_SPARK_POOL: int = 16
const EMBER_POOL_SIZE: int = 18
const WELD_SPARK_POOL: int = 20
const BLADE_SPARK_POOL: int = 6
const VENT_PUFF_POOL: int = 12
const WAIST_MIST_POOL: int = 16
const GLOW_BATCH_COUNT: int = 14
const SMOKE_BATCH_COUNT: int = 28
const COLOSSUS_CYCLE_SEC: float = 11.5
const HIDDEN_XF := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3(0.0, -999.0, 0.0))

var _m: Node2D = null
var _d3: Node3D = null
var _arc_cx: float = 50.0
var _arc_cz: float = 32.0
var _act_idx: int = 1
var _act_stage_cur: float = 0.0
var _act_stage_tgt: float = 0.0
var _perf_mode: bool = false
var _reduced_motion: bool = false
var _vista_video_active: bool = false
var _sim_t: float = 0.0
var _blast_intensity: float = 0.0
var _last_siege_flash: float = -1.0
var _blast_pos: Vector3 = Vector3.ZERO
var _blast_spark_t: float = 99.0
var _siege_sfx_cd: float = 2.4
var _colossus_sfx_cd: float = 6.5
var _sfx_seq: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _glow_shader: Shader = null
var _arcane_shader: Shader = null
var _glow_batch_mat: ShaderMaterial = null
var _colossus_smoke_mat: ShaderMaterial = null
var _glow_mmi: MultiMeshInstance3D = null
var _smoke_mmi: MultiMeshInstance3D = null
var _arrows_royal_mmi: MultiMeshInstance3D = null
var _arrows_sev_mmi: MultiMeshInstance3D = null
var _fireballs_mmi: MultiMeshInstance3D = null
var _glints_mmi: MultiMeshInstance3D = null
var _impact_sparks_mmi: MultiMeshInstance3D = null
var _embers_mmi: MultiMeshInstance3D = null
var _blade_sparks_mmi: MultiMeshInstance3D = null
var _weld_sparks_mmi: MultiMeshInstance3D = null
var _glow_nodes: Array[Dictionary] = []
var _blast_mm_idx: int = 5
var _blast_base_pos: Vector3 = Vector3.ZERO
var _arrows: Array[Dictionary] = []
var _boulders: Array[Dictionary] = []
var _glints: Array[Dictionary] = []
var _impact_sparks: Array[Dictionary] = []
var _embers: Array[Dictionary] = []

# Full-body Techno-Arcane Kaiju Colossus rig + hidden legacy references (30ap-2 safe!)
var _ribcage_node: Node3D = null
var _titan_node: Node3D = null
var _titan_center: Vector3 = Vector3.ZERO
var _titan_size: Vector3 = Vector3.ZERO
var _titan_has_fx: bool = false

var _kaiju_root: Node3D = null
var _kaiju_mounted: bool = false
var _kaiju_legs: Node3D = null
var _kaiju_upper_torso: Node3D = null
var _kaiju_gyro_outer: Node3D = null
var _kaiju_gyro_inner: Node3D = null
var _kaiju_crown_halo: Node3D = null
var _kaiju_gantry: Node3D = null
var _kaiju_torso_base_pos: Vector3 = Vector3.ZERO
var _kaiju_torso_base_rot: Vector3 = Vector3.ZERO
var _kaiju_gyro_outer_base_basis: Basis = Basis.IDENTITY
var _kaiju_gyro_inner_base_basis: Basis = Basis.IDENTITY
var _kaiju_gyro_outer_axis: Vector3 = Vector3.BACK
var _kaiju_gyro_inner_axis: Vector3 = Vector3.BACK
var _gyro_outer_ang: float = 0.0
var _gyro_inner_ang: float = 0.0
var _fx_markers: Dictionary = {}

var _kaiju_iron_mat: ShaderMaterial = null
var _kaiju_brass_mat: ShaderMaterial = null
var _kaiju_arcane_mat: ShaderMaterial = null
var _blade_spark_mat: StandardMaterial3D = null
var _smoke_shader: Shader = null

var _kaiju_look_tgt: Vector3 = Vector3(26.0, 4.0, 14.0)
var _kaiju_fwd: Vector3 = Vector3(0.28, 0.0, 0.96).normalized()
var _colossus_core_light: OmniLight3D = null
var _colossus_weld_light: OmniLight3D = null
var _colossus_visor_flares: Array[Dictionary] = []
var _blade_sparks: Array[Dictionary] = []
var _weld_arcs: Array[Dictionary] = []
var _weld_sparks: Array[Dictionary] = []
var _vent_puffs: Array[Dictionary] = []
var _waist_mist_puffs: Array[Dictionary] = []

# Continuous subtle distant battle bed player
var _bed_player: AudioStreamPlayer = null
var _bed_db_cur: float = -60.0


func setup(host_main: Node2D, host_d3: Node3D, map_w: int, map_h: int, perf_mode: bool = false, reduced_motion: bool = false) -> void:
	name = "FoundryOuterSiege3D"
	_m = host_main
	_d3 = host_d3
	_arc_cx = float(maxi(16, map_w)) * 2.0 * 0.5
	_arc_cz = float(maxi(16, map_h)) * 2.0 * 0.5
	# Sync exact arc center from FoundryAbyssVistaBannerMI if already built under level_root
	if _d3 != null and is_instance_valid(_d3):
		var lr_v: Variant = _d3.get("level_root")
		if lr_v is Node3D and is_instance_valid(lr_v):
			var ban: Node = (lr_v as Node3D).get_node_or_null("FoundryOverlookVista3D/FoundryAbyssVistaBannerMI")
			if ban is Node3D:
				_arc_cx = (ban as Node3D).position.x
				_arc_cz = (ban as Node3D).position.z
	_perf_mode = perf_mode
	_reduced_motion = reduced_motion
	_rng.seed = 0x53494547

	if ResourceLoader.exists(GLOW_SHADER_PATH):
		_glow_shader = ResourceLoader.load(GLOW_SHADER_PATH) as Shader
	if ResourceLoader.exists(ARCANE_SHADER_PATH):
		_arcane_shader = ResourceLoader.load(ARCANE_SHADER_PATH) as Shader

	if _glow_shader != null:
		var uq_glow := QuadMesh.new()
		uq_glow.size = Vector2(1.0, 1.0)
		_glow_batch_mat = ShaderMaterial.new()
		_glow_batch_mat.shader = _glow_shader
		_glow_batch_mat.set_shader_parameter("use_instance_data", true)
		_glow_mmi = _create_batch_mmi("FoundrySiegeGlowsMM3D", uq_glow, _glow_batch_mat, GLOW_BATCH_COUNT, true, true)

	_build_bridge_atmosphere_glows()
	_build_coordinated_arrow_volleys()
	_build_catapult_fireballs()
	_build_steel_clash_glints()
	_build_impact_sparks()
	_build_distant_drifting_embers()
	_build_colossus_operational_fx()
	_setup_distant_battle_bed()
	_sync_visibility()


func _create_batch_mmi(node_name: String, mesh_res: Mesh, mat_res: Material, count: int, use_colors: bool = false, use_custom: bool = false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_colors
	mm.use_custom_data = use_custom
	mm.mesh = mesh_res
	mm.instance_count = count
	for i in range(count):
		mm.set_instance_transform(i, HIDDEN_XF)
		if use_colors:
			mm.set_instance_color(i, Color(0.0, 0.0, 0.0, 0.0))
		if use_custom:
			mm.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat_res
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.layers = 2
	mmi.visibility_range_end = 0.0
	mmi.extra_cull_margin = 64.0
	add_child(mmi)
	return mmi


static func _make_oriented_quad_xf(pos: Vector3, target: Vector3, size_xy: Vector2) -> Transform3D:
	var diff: Vector3 = target - pos
	if diff.length_squared() < 0.0001:
		return Transform3D(Basis.IDENTITY.scaled(Vector3(size_xy.x, size_xy.y, 1.0)), pos)
	var b: Basis = Basis.looking_at(diff.normalized(), Vector3.UP)
	b = b.rotated(b.y, PI)
	b = b.scaled_local(Vector3(size_xy.x, size_xy.y, 1.0))
	return Transform3D(b, pos)


static func _make_arrow_xf(pos: Vector3, pos_next: Vector3) -> Transform3D:
	var diff: Vector3 = pos_next - pos
	if diff.length_squared() < 0.0001:
		return Transform3D(Basis.IDENTITY, pos)
	return Transform3D(Basis.looking_at(diff.normalized(), Vector3.UP), pos)


func _set_glow_instance(idx: int, pos: Vector3, target: Vector3, size_xy: Vector2, col: Color, intensity_v: float, phase_seed: float, flick_spd: float) -> void:
	if _glow_mmi == null or _glow_mmi.multimesh == null or idx < 0 or idx >= GLOW_BATCH_COUNT:
		return
	var mm: MultiMesh = _glow_mmi.multimesh
	mm.set_instance_transform(idx, _make_oriented_quad_xf(pos, target, size_xy))
	mm.set_instance_color(idx, Color(col.r, col.g, col.b, 1.0))
	mm.set_instance_custom_data(idx, Color(intensity_v, phase_seed, flick_spd, 0.0))


func _hide_glow_instance(idx: int) -> void:
	if _glow_mmi == null or _glow_mmi.multimesh == null or idx < 0 or idx >= GLOW_BATCH_COUNT:
		return
	_glow_mmi.multimesh.set_instance_transform(idx, HIDDEN_XF)


func _hide_all_mmi_instances(mmi: MultiMeshInstance3D) -> void:
	if mmi == null or mmi.multimesh == null:
		return
	var mm: MultiMesh = mmi.multimesh
	for i in range(mm.instance_count):
		mm.set_instance_transform(i, HIDDEN_XF)


func cleanup() -> void:
	if _bed_player != null and is_instance_valid(_bed_player):
		_bed_player.stop()
		_bed_player.stream = null
		_bed_player.queue_free()
	_bed_player = null
	for km in [_kaiju_arcane_mat, _kaiju_iron_mat, _kaiju_brass_mat]:
		if km != null:
			km.set_shader_parameter("albedo_tex", null)
			km.set_shader_parameter("normal_tex", null)
			km.set_shader_parameter("orm_tex", null)
			km.set_shader_parameter("emit_tex", null)
			km.set_shader_parameter("noise_lut", null)
			km.set_shader_parameter("furnace_flipbook_tex", null)
	if _colossus_smoke_mat != null:
		_colossus_smoke_mat.set_shader_parameter("noise_lut", null)
	_colossus_smoke_mat = null
	_glow_batch_mat = null
	_kaiju_arcane_mat = null
	_kaiju_iron_mat = null
	_kaiju_brass_mat = null
	_blade_spark_mat = null
	_smoke_shader = null
	_fx_markers.clear()


func _exit_tree() -> void:
	cleanup()


func set_act(act_idx: int) -> void:
	_act_idx = clampi(act_idx, 1, 3)
	_act_stage_tgt = 0.0 if _act_idx == 1 else (0.55 if _act_idx == 2 else 1.0)
	if _act_idx == 2:
		_trigger_siege_impact_at(0.545, _bridge_deck_v(0.545) - 0.008, true)


func set_quality_flags(perf_mode: bool, reduced_motion: bool) -> void:
	if _perf_mode == perf_mode and _reduced_motion == reduced_motion:
		return
	_perf_mode = perf_mode
	_reduced_motion = reduced_motion
	_sync_visibility()


func set_vista_video_active(active: bool) -> void:
	if _vista_video_active == active:
		return
	_vista_video_active = active
	_sync_visibility()


func get_debug_state() -> Dictionary:
	return {
		"act": _act_idx,
		"act_stage": _act_stage_cur,
		"perf_mode": _perf_mode,
		"reduced_motion": _reduced_motion,
		"glow_count": _glow_nodes.size(),
		"arrow_count": _arrows.size(),
		"boulder_count": _boulders.size(),
		"glint_count": _glints.size(),
		"ember_count": _embers.size(),
		"vista_arc_r": VISTA_ARC_R,
		"pillar_occlusion": true,
		"colossus_live": _titan_has_fx,
		"kaiju_mounted": _kaiju_mounted,
		"ribcage_hidden": _ribcage_node != null and is_instance_valid(_ribcage_node) and (not _ribcage_node.visible),
		"legacy_bust_hidden": _titan_node != null and is_instance_valid(_titan_node) and (not _titan_node.visible),
		"gyro_rings_active": _kaiju_gyro_outer != null and is_instance_valid(_kaiju_gyro_outer) and _kaiju_gyro_inner != null and is_instance_valid(_kaiju_gyro_inner),
		"crown_halo_active": _kaiju_crown_halo != null and is_instance_valid(_kaiju_crown_halo),
		"gantry_present": _kaiju_gantry != null and is_instance_valid(_kaiju_gantry),
		"arcane_shader_ok": _kaiju_arcane_mat != null and _kaiju_arcane_mat.shader != null,
		"titan_center": _titan_center,
		"titan_size": _titan_size,
		"weld_arcs": _weld_arcs.size(),
		"blade_sparks": _blade_sparks.size(),
		"marker_count": _fx_markers.size(),
		"bed_playing": _bed_player != null and is_instance_valid(_bed_player) and _bed_player.playing,
		"vista_video_active": _vista_video_active,
		"subtle_mode": true,
	}


func step(dt: float, player_elev: int = 4, acoustic_zone: String = "OPEN_CALDERA") -> void:
	if dt <= 0.0:
		return
	_sim_t += dt
	_act_stage_cur = lerpf(_act_stage_cur, _act_stage_tgt, clampf(dt * 1.2, 0.0, 1.0))

	if _blast_intensity > 0.0:
		_blast_intensity = maxf(0.0, _blast_intensity - dt * 1.85)
	if _blast_spark_t < 2.0:
		_blast_spark_t += dt

	var show_fx: bool = (not _perf_mode) and (not _reduced_motion)
	var show_synth_bridge: bool = show_fx and (not _vista_video_active)

	# 1. Soft atmospheric bridge battle glows & Great Door furnace pulse (suppressed while live video drives the painted bridge)
	if _glow_mmi != null and _glow_mmi.multimesh != null:
		_glow_mmi.visible = not _perf_mode
		if not _perf_mode:
			for g in _glow_nodes:
				if _vista_video_active:
					_hide_glow_instance(int(g["mm_idx"]))
					continue
				var base_i: float = float(g["base_int"])
				var act_add: float = float(g["act_boost"]) * _act_stage_cur
				var pulse: float = 0.84 + 0.16 * sin(_sim_t * float(g["pulse_spd"]) + float(g["phase"]))
				var gpos: Vector3 = g["pos"] as Vector3
				_set_glow_instance(
					int(g["mm_idx"]),
					gpos,
					Vector3(_arc_cx, gpos.y, _arc_cz),
					g["size"] as Vector2,
					g["color"] as Color,
					(base_i + act_add) * pulse,
					float(g["phase_seed"]),
					float(g["pulse_spd"])
				)

	# 2. Transient siege impact blast bloom right ON the painted bridgehead
	if _glow_mmi != null and _glow_mmi.multimesh != null:
		if show_fx and _blast_intensity > 0.03:
			var sc_b: float = lerpf(1.42, 0.78, clampf(_blast_intensity, 0.0, 1.0))
			_set_glow_instance(
				_blast_mm_idx,
				_blast_base_pos,
				Vector3(_arc_cx, _blast_base_pos.y, _arc_cz),
				Vector2(15.0 * sc_b, 11.0 * sc_b * 0.85),
				Color(1.0, 0.66, 0.24),
				_blast_intensity * 1.55,
				9.1,
				9.5
			)
		else:
			_hide_glow_instance(_blast_mm_idx)

	var sf_val: float = clampf(_blast_intensity * 0.72, 0.0, 1.0) if show_fx else 0.0
	if absf(sf_val - _last_siege_flash) > 0.005 and _d3 != null and is_instance_valid(_d3):
		var dm_v: Variant = _d3.get("_mats")
		if dm_v is Dictionary:
			var dm: Dictionary = dm_v as Dictionary
			for mk in ["_fmat_fp_caldera_dome", "_fmat_abyss_cavern_basalt"]:
				var sm_f: ShaderMaterial = dm.get(mk) as ShaderMaterial
				if sm_f != null:
					sm_f.set_shader_parameter("siege_flash", sf_val)
		var vbm_v: Variant = _d3.get("_abyss_vista_banner_mat")
		if vbm_v is ShaderMaterial:
			(vbm_v as ShaderMaterial).set_shader_parameter("siege_flash", sf_val)
		_last_siege_flash = sf_val
	if _d3 != null and is_instance_valid(_d3):
		var vbm_h: Variant = _d3.get("_abyss_vista_banner_mat")
		if vbm_h is ShaderMaterial:
			(vbm_h as ShaderMaterial).set_shader_parameter("act_heat", _act_stage_cur)

	# 3. Tight bridge-hugging fire-arrow salvos with STONE-PILLAR OCCLUSION!
	#    Hidden cleanly when live Gemini Omni video drives the bridge battle (saves draw calls!).
	if _arrows_royal_mmi != null and _arrows_sev_mmi != null:
		_arrows_royal_mmi.visible = show_synth_bridge
		_arrows_sev_mmi.visible = show_synth_bridge
		if show_synth_bridge:
			var mm_ar_r: MultiMesh = _arrows_royal_mmi.multimesh
			var mm_ar_s: MultiMesh = _arrows_sev_mmi.multimesh
			for ar in _arrows:
				var target_mm: MultiMesh = mm_ar_r if bool(ar["is_royal"]) else mm_ar_s
				var a_idx: int = int(ar["mm_idx"])
				var spd: float = float(ar["speed"]) * (1.0 + 0.22 * _act_stage_cur)
				var t: float = fposmod(_sim_t * spd + float(ar["phase"]), 1.0)
				var win: float = float(ar["window"])
				if t > win:
					target_mm.set_instance_transform(a_idx, HIDDEN_XF)
					continue
				var k: float = t / win
				var u_cur: float = lerpf(float(ar["u0"]), float(ar["u1"]), k)
				if _is_behind_vista_pillar(u_cur):
					target_mm.set_instance_transform(a_idx, HIDDEN_XF)
					continue
				var v_base: float = _bridge_deck_v(u_cur) - 0.005
				var pos: Vector3 = _vista_uv_to_world(u_cur, v_base, 0.0)
				pos.y += float(ar["peak_y"]) * 4.0 * k * (1.0 - k)

				var k_next: float = minf(1.0, k + 0.025)
				var u_next: float = lerpf(float(ar["u0"]), float(ar["u1"]), k_next)
				var pos_next: Vector3 = _vista_uv_to_world(u_next, _bridge_deck_v(u_next) - 0.005, 0.0)
				pos_next.y += float(ar["peak_y"]) * 4.0 * k_next * (1.0 - k_next)
				target_mm.set_instance_transform(a_idx, _make_arrow_xf(pos, pos_next))

	# 4. Catapult fireballs arcing tightly onto the painted bridge deck & Great Doors
	if _fireballs_mmi != null and _fireballs_mmi.multimesh != null:
		_fireballs_mmi.visible = show_synth_bridge
		if show_synth_bridge:
			var mm_fb: MultiMesh = _fireballs_mmi.multimesh
			for bd in _boulders:
				var b_idx: int = int(bd["mm_idx"])
				var spd_b: float = float(bd["speed"]) * (1.0 + 0.35 * _act_stage_cur)
				var prev_t: float = float(bd["prev_t"])
				var cur_t: float = fposmod(_sim_t * spd_b + float(bd["phase"]), 1.0)
				bd["prev_t"] = cur_t
				var win_b: float = float(bd["window"])
				if prev_t <= win_b and cur_t > win_b and (cur_t - prev_t) < 0.25:
					_trigger_siege_impact_at(float(bd["u1"]), _bridge_deck_v(float(bd["u1"])) - 0.008, false)
				if cur_t > win_b:
					mm_fb.set_instance_transform(b_idx, HIDDEN_XF)
					continue
				var kb: float = cur_t / win_b
				var ub: float = lerpf(float(bd["u0"]), float(bd["u1"]), kb)
				if _is_behind_vista_pillar(ub):
					mm_fb.set_instance_transform(b_idx, HIDDEN_XF)
					continue
				var bpos: Vector3 = _vista_uv_to_world(ub, _bridge_deck_v(ub) - 0.008, -0.10)
				bpos.y += float(bd["peak_y"]) * 4.0 * kb * (1.0 - kb)
				var bsc: float = 0.88 + 0.24 * sin(_sim_t * 18.0 + float(bd["phase"]) * 10.0)
				mm_fb.set_instance_transform(b_idx, Transform3D(Basis.IDENTITY.scaled(Vector3(bsc, bsc, bsc)), bpos))

	# 5. Rising impact spark shower directly off the painted bridge stones
	if _impact_sparks_mmi != null and _impact_sparks_mmi.multimesh != null:
		var sp_vis: bool = show_synth_bridge and _blast_spark_t <= 1.15
		_impact_sparks_mmi.visible = sp_vis
		if sp_vis:
			var mm_isp: MultiMesh = _impact_sparks_mmi.multimesh
			var ks: float = _blast_spark_t / 1.15
			var sc_s: float = maxf(0.05, 1.0 - ks)
			var sp_b: Basis = Basis.IDENTITY.scaled(Vector3(sc_s, sc_s * 1.4, sc_s))
			for sp in _impact_sparks:
				var vel: Vector3 = sp["vel"] as Vector3
				var spos: Vector3 = _blast_pos + vel * _blast_spark_t + Vector3(0.0, -8.4 * _blast_spark_t * _blast_spark_t, 0.0)
				mm_isp.set_instance_transform(int(sp["mm_idx"]), Transform3D(sp_b, spos))

	# 6. Pinpoint steel-on-steel clash glints twinkling right on the painted soldier ranks
	if _glints_mmi != null and _glints_mmi.multimesh != null:
		_glints_mmi.visible = show_synth_bridge
		if show_synth_bridge:
			var mm_gl: MultiMesh = _glints_mmi.multimesh
			for gl in _glints:
				var gl_idx: int = int(gl["mm_idx"])
				var gt: float = fposmod(_sim_t * float(gl["speed"]) + float(gl["phase"]), 1.0)
				if gt < 0.10:
					var gk: float = sin((gt / 0.10) * PI)
					var gs: float = (0.45 + 0.90 * gk) * (1.0 + 0.25 * _act_stage_cur)
					var gb: Basis = (gl["rot_basis"] as Basis).scaled_local(Vector3(gs, gs, gs))
					mm_gl.set_instance_transform(gl_idx, Transform3D(gb, gl["pos"] as Vector3))
				else:
					mm_gl.set_instance_transform(gl_idx, HIDDEN_XF)

	# 7. Glowing embers dripping directly off the painted bridge arches
	if _embers_mmi != null and _embers_mmi.multimesh != null:
		_embers_mmi.visible = show_synth_bridge
		if show_synth_bridge:
			var mm_em: MultiMesh = _embers_mmi.multimesh
			for em in _embers:
				var t_e: float = fposmod(_sim_t * float(em["speed"]) + float(em["phase"]), 1.0)
				var p_base: Vector3 = em["origin"] as Vector3
				var drift_x: float = sin(_sim_t * 0.9 + float(em["phase"]) * 6.0) * 0.85
				mm_em.set_instance_transform(int(em["mm_idx"]), Transform3D(Basis.IDENTITY, Vector3(p_base.x + drift_x, p_base.y - t_e * float(em["drop_y"]), p_base.z)))

	# 8. Step Nearly-Operational Colossus reactor core, arc-welding sparks, shoulder vents & actuator sway!
	_step_colossus_operational_fx(dt, show_fx, player_elev, acoustic_zone)

	# 9. Distant battle audio bed & periodic distant battle accents
	_step_distant_battle_bed(dt, player_elev, acoustic_zone)
	_siege_sfx_cd -= dt
	if _siege_sfx_cd <= 0.0:
		_siege_sfx_cd = _rng.randf_range(4.8, 8.8) if _act_idx == 1 else _rng.randf_range(3.6, 6.8)
		_emit_distant_siege_sfx(player_elev, acoustic_zone)


func _sync_visibility() -> void:
	if _ribcage_node != null and is_instance_valid(_ribcage_node):
		_ribcage_node.visible = false
	if _titan_node != null and is_instance_valid(_titan_node):
		_titan_node.visible = false
	var show_glow: bool = not _perf_mode
	var show_fx: bool = (not _perf_mode) and (not _reduced_motion)
	var show_synth_bridge: bool = show_fx and (not _vista_video_active)
	if _glow_mmi != null and is_instance_valid(_glow_mmi):
		_glow_mmi.visible = show_glow
		if not show_glow:
			_hide_all_mmi_instances(_glow_mmi)
		else:
			if _vista_video_active:
				for g in _glow_nodes:
					_hide_glow_instance(int(g["mm_idx"]))
			if not show_fx:
				_hide_glow_instance(_blast_mm_idx)
				for wa in _weld_arcs:
					_hide_glow_instance(int(wa["mm_idx"]))
	if _smoke_mmi != null and is_instance_valid(_smoke_mmi):
		_smoke_mmi.visible = show_fx
		if not show_fx:
			_hide_all_mmi_instances(_smoke_mmi)
	for mmi in [_arrows_royal_mmi, _arrows_sev_mmi, _fireballs_mmi, _glints_mmi, _impact_sparks_mmi, _embers_mmi]:
		if mmi != null and is_instance_valid(mmi):
			mmi.visible = show_synth_bridge
			if not show_synth_bridge:
				_hide_all_mmi_instances(mmi)
	for mmi in [_blade_sparks_mmi, _weld_sparks_mmi]:
		if mmi != null and is_instance_valid(mmi):
			mmi.visible = show_fx
			if not show_fx:
				_hide_all_mmi_instances(mmi)


# Occlusion mask matching the two massive foreground stone bridge piers in art/pbr3d/foundry_abyss_vista.png!
static func _is_behind_vista_pillar(u: float) -> bool:
	return (u >= 0.408 and u <= 0.448) or (u >= 0.622 and u <= 0.658)


# Exact piecewise-linear painted bridge deck height V(u) measured from art/pbr3d/foundry_abyss_vista.png!
static func _bridge_deck_v(u: float) -> float:
	var uc: float = clampf(u, 0.25, 0.77)
	if uc <= 0.42:
		return lerpf(0.630, 0.584, (uc - 0.25) / 0.17)
	if uc <= 0.57:
		return lerpf(0.584, 0.532, (uc - 0.42) / 0.15)
	if uc <= 0.63:
		return lerpf(0.532, 0.556, (uc - 0.57) / 0.06)
	return lerpf(0.556, 0.610, (uc - 0.63) / 0.14)


func _vista_uv_to_world(u: float, v: float, r_offset: float = 0.0) -> Vector3:
	var half_rad: float = deg_to_rad(VISTA_HALF_ANG_DEG)
	var ang: float = lerpf(-half_rad, half_rad, clampf(u, 0.0, 1.0))
	var r: float = VISTA_ARC_R + r_offset
	var wx: float = _arc_cx + sin(ang) * r
	var wz: float = _arc_cz - cos(ang) * r
	var wy: float = lerpf(VISTA_Y_TOP, VISTA_Y_BOT, clampf(v, 0.0, 1.0))
	return Vector3(wx, wy, wz)


func _build_bridge_atmosphere_glows() -> void:
	if _glow_mmi == null:
		return
	# Compact quads (width <= 14.5m so tangent corners stay strictly in front of r=104.0m banner!)
	# Placed strictly inside the three open bridge spans (never washing over the dark foreground piers!)
	var specs: Array = [
		[0.34, _bridge_deck_v(0.34) - 0.012, 13.5, 6.2, Color(0.95, 0.64, 0.26), 0.36, 0.14, 2.2],
		[0.495, _bridge_deck_v(0.495) - 0.012, 14.5, 7.6, Color(1.00, 0.50, 0.14), 0.56, 0.36, 3.8],
		[0.565, _bridge_deck_v(0.565) - 0.012, 14.0, 7.4, Color(1.00, 0.54, 0.18), 0.62, 0.40, 4.6],
		[0.575, 0.43, 12.0, 13.5, Color(1.00, 0.40, 0.09), 0.48, 0.42, 2.5],
		[0.705, _bridge_deck_v(0.705) - 0.012, 12.5, 6.0, Color(0.98, 0.36, 0.08), 0.40, 0.26, 3.1],
	]
	for idx in range(specs.size()):
		var sp: Array = specs[idx] as Array
		var u: float = float(sp[0])
		var v: float = float(sp[1])
		var sz := Vector2(float(sp[2]), float(sp[3]))
		var col: Color = sp[4] as Color
		var base_i: float = float(sp[5])
		var p_seed: float = float(idx) * 2.17
		var f_spd: float = float(sp[7])
		var pos: Vector3 = _vista_uv_to_world(u, v, -0.05)
		_set_glow_instance(idx, pos, Vector3(_arc_cx, pos.y, _arc_cz), sz, col, base_i, p_seed, f_spd)
		_glow_nodes.append({
			"mm_idx": idx,
			"pos": pos,
			"size": sz,
			"color": col,
			"base_int": base_i,
			"act_boost": float(sp[6]),
			"pulse_spd": f_spd,
			"phase_seed": p_seed,
			"phase": float(idx) * 1.9,
		})

	_blast_mm_idx = 5
	_blast_base_pos = _vista_uv_to_world(0.545, _bridge_deck_v(0.545) - 0.010, -0.12)
	_hide_glow_instance(_blast_mm_idx)


func _build_coordinated_arrow_volleys() -> void:
	# Crisp fire-arrows with disable_fog=true so cavern fog never erases them at 102m!
	var royal_mat := StandardMaterial3D.new()
	royal_mat.albedo_color = Color(1.0, 0.90, 0.56)
	royal_mat.emission_enabled = true
	royal_mat.emission = Color(1.0, 0.68, 0.20)
	royal_mat.emission_energy_multiplier = 8.2
	royal_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	royal_mat.disable_fog = true

	var sev_mat := StandardMaterial3D.new()
	sev_mat.albedo_color = Color(1.0, 0.58, 0.24)
	sev_mat.emission_enabled = true
	sev_mat.emission = Color(1.0, 0.36, 0.08)
	sev_mat.emission_energy_multiplier = 7.8
	sev_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sev_mat.disable_fog = true

	var amesh := BoxMesh.new()
	amesh.size = Vector3(0.145, 0.145, 2.45)
	_arrows_royal_mmi = _create_batch_mmi("FoundrySiegeArrowsRoyalMM3D", amesh, royal_mat, ARROW_ROYAL_COUNT)
	_arrows_sev_mmi = _create_batch_mmi("FoundrySiegeArrowsSeveredMM3D", amesh, sev_mat, ARROW_SEV_COUNT)
	var royal_idx: int = 0
	var sev_idx: int = 0

	for i in range(ARROW_POOL_SIZE):
		var wave_idx: int = i / 8  # 5 distinct volleys of 8 arrows
		var is_royal: bool = (wave_idx == 0 or wave_idx == 1 or (wave_idx == 4 and (i % 2 == 0)))
		var mm_idx: int = royal_idx if is_royal else sev_idx
		if is_royal:
			royal_idx += 1
		else:
			sev_idx += 1

		var u0: float
		var u1: float
		var pk_y: float
		if wave_idx == 0:
			# Royal salvo from Left Span ducking BEHIND left pier into Center Bridgehead!
			u0 = _rng.randf_range(0.28, 0.39)
			u1 = _rng.randf_range(0.49, 0.60)
			pk_y = _rng.randf_range(2.2, 4.0)
		elif wave_idx == 1:
			# Close Royal volley right inside Center Span toward Great Doors defenders!
			u0 = _rng.randf_range(0.455, 0.515)
			u1 = _rng.randf_range(0.555, 0.615)
			pk_y = _rng.randf_range(1.5, 3.0)
		elif wave_idx == 2:
			# Severed counter-salvo from Great Doors back down Center Span!
			u0 = _rng.randf_range(0.555, 0.615)
			u1 = _rng.randf_range(0.455, 0.525)
			pk_y = _rng.randf_range(1.6, 3.2)
		elif wave_idx == 3:
			# Severed reinforcement salvo from Right Span ducking BEHIND right pier into Center!
			u0 = _rng.randf_range(0.665, 0.745)
			u1 = _rng.randf_range(0.475, 0.575)
			pk_y = _rng.randf_range(2.2, 4.0)
		else:
			# Rapid close bridgehead crossfire right along the central arch parapet!
			if is_royal:
				u0 = _rng.randf_range(0.460, 0.505)
				u1 = _rng.randf_range(0.540, 0.605)
			else:
				u0 = _rng.randf_range(0.545, 0.610)
				u1 = _rng.randf_range(0.460, 0.520)
			pk_y = _rng.randf_range(1.3, 2.6)

		var wave_phase: float = float(wave_idx) * 0.20 + _rng.randf_range(-0.035, 0.035)
		_arrows.append({
			"is_royal": is_royal,
			"mm_idx": mm_idx,
			"u0": u0,
			"u1": u1,
			"peak_y": pk_y,
			"speed": 0.19 + _rng.randf_range(-0.015, 0.015),
			"phase": wave_phase,
			"window": _rng.randf_range(0.36, 0.48),
		})


func _build_catapult_fireballs() -> void:
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(1.0, 0.84, 0.38)
	bmat.emission_enabled = true
	bmat.emission = Color(1.0, 0.52, 0.10)
	bmat.emission_energy_multiplier = 9.0
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.disable_fog = true

	var sph := SphereMesh.new()
	sph.radius = 0.34
	sph.height = 0.68
	_fireballs_mmi = _create_batch_mmi("FoundrySiegeFireballsMM3D", sph, bmat, BOULDER_POOL_SIZE)

	var specs: Array = [
		[0.29, 0.560, 6.2, 0.145, 0.18],
		[0.73, 0.490, 5.6, 0.125, 0.52],
		[0.46, 0.578, 5.2, 0.135, 0.82],
	]
	for i in range(mini(BOULDER_POOL_SIZE, specs.size())):
		var sp: Array = specs[i] as Array
		_boulders.append({
			"mm_idx": i,
			"u0": float(sp[0]),
			"u1": float(sp[1]),
			"peak_y": float(sp[2]),
			"speed": float(sp[3]),
			"phase": float(sp[4]),
			"window": 0.40,
			"prev_t": 0.0,
		})


func _build_steel_clash_glints() -> void:
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(1.0, 0.96, 0.82)
	gmat.emission_enabled = true
	gmat.emission = Color(1.0, 0.88, 0.56)
	gmat.emission_energy_multiplier = 10.0
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.disable_fog = true

	var gmesh := BoxMesh.new()
	gmesh.size = Vector3(0.30, 0.30, 0.30)
	_glints_mmi = _create_batch_mmi("FoundrySiegeClashGlintsMM3D", gmesh, gmat, GLINT_POOL_SIZE)
	var rot_basis: Basis = Basis.from_euler(Vector3(0.7, 0.7, 0.7))

	# Place steel-clash sparks strictly in open bridge spans right on the torchlit soldier ranks!
	for i in range(GLINT_POOL_SIZE):
		var u_g: float
		var bucket: int = i % 5
		if bucket == 0:
			u_g = _rng.randf_range(0.29, 0.40)
		elif bucket == 4:
			u_g = _rng.randf_range(0.665, 0.745)
		else:
			u_g = _rng.randf_range(0.455, 0.615)
		var v_g: float = _bridge_deck_v(u_g) - 0.006 + _rng.randf_range(-0.006, 0.005)
		_glints.append({
			"mm_idx": i,
			"pos": _vista_uv_to_world(u_g, v_g, -0.08),
			"rot_basis": rot_basis,
			"speed": _rng.randf_range(0.32, 0.68),
			"phase": _rng.randf(),
		})


func _build_impact_sparks() -> void:
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(1.0, 0.84, 0.36)
	smat.emission_enabled = true
	smat.emission = Color(1.0, 0.56, 0.14)
	smat.emission_energy_multiplier = 9.0
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.disable_fog = true

	var smesh := BoxMesh.new()
	smesh.size = Vector3(0.18, 0.30, 0.18)
	_impact_sparks_mmi = _create_batch_mmi("FoundrySiegeImpactSparksMM3D", smesh, smat, IMPACT_SPARK_POOL)
	for i in range(IMPACT_SPARK_POOL):
		var ang: float = (float(i) / float(IMPACT_SPARK_POOL)) * TAU + _rng.randf_range(-0.2, 0.2)
		var spd: float = _rng.randf_range(2.8, 7.2)
		_impact_sparks.append({
			"mm_idx": i,
			"vel": Vector3(cos(ang) * spd, _rng.randf_range(4.2, 9.2), sin(ang) * spd * 0.20),
		})


func _build_distant_drifting_embers() -> void:
	var em_mat := StandardMaterial3D.new()
	em_mat.albedo_color = Color(1.0, 0.64, 0.18)
	em_mat.emission_enabled = true
	em_mat.emission = Color(1.0, 0.48, 0.10)
	em_mat.emission_energy_multiplier = 6.5
	em_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em_mat.disable_fog = true

	var emesh := BoxMesh.new()
	emesh.size = Vector3(0.16, 0.30, 0.16)
	_embers_mmi = _create_batch_mmi("FoundrySiegeEmbersMM3D", emesh, em_mat, EMBER_POOL_SIZE)

	for i in range(EMBER_POOL_SIZE):
		var u_e: float = _rng.randf_range(0.455, 0.615) if (i % 3 != 0) else (_rng.randf_range(0.29, 0.40) if (i % 2 == 0) else _rng.randf_range(0.665, 0.745))
		var origin: Vector3 = _vista_uv_to_world(u_e, _bridge_deck_v(u_e) + 0.008, -0.06)
		_embers.append({
			"mm_idx": i,
			"origin": origin,
			"drop_y": _rng.randf_range(6.5, 11.5),
			"speed": _rng.randf_range(0.13, 0.24),
			"phase": float(i) / float(EMBER_POOL_SIZE),
		})


# ==============================================================================
# Grimdark Dark-Fantasy Iron Colossus Rig (Hides stray ribcage + legacy bust)
# ==============================================================================

static func _furnace_color_for_charge(eff_charge: float) -> Color:
	# Authentic dark-fantasy brooding molten blood-ember -> smoldering forge-gold (ZERO neon violet/pink!)
	var t: float = clampf(eff_charge, 0.0, 1.0)
	var c_ember := Color(0.92, 0.18, 0.02)
	var c_molten := Color(1.0, 0.34, 0.04)
	var c_gold := Color(1.0, 0.48, 0.08)
	if t < 0.65:
		return c_ember.lerp(c_molten, clampf(t / 0.65, 0.0, 1.0))
	return c_molten.lerp(c_gold, clampf((t - 0.65) / 0.35, 0.0, 1.0))


func _get_dark_smoke_shader() -> Shader:
	if _smoke_shader != null:
		return _smoke_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform sampler2D noise_lut : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool use_noise_lut = false;
uniform bool use_instance_data = false;
uniform vec3 smoke_dark : source_color = vec3(0.042, 0.040, 0.046);
uniform vec3 smoke_ember : source_color = vec3(0.68, 0.18, 0.03);
uniform float ember_weight : hint_range(0.0, 1.0) = 0.25;
uniform float opacity : hint_range(0.0, 0.85) = 0.48;
uniform float phase_seed = 0.0;
uniform float scroll_speed = 0.16;

varying vec4 v_smoke_col_op;
varying vec4 v_smoke_params;

void vertex() {
	v_smoke_col_op = use_instance_data ? COLOR : vec4(smoke_dark, opacity);
	v_smoke_params = use_instance_data ? INSTANCE_CUSTOM : vec4(ember_weight, phase_seed, scroll_speed, 0.0);
}

void fragment() {
	vec2 p = UV * 2.0 - vec2(1.0);
	float r = length(p);
	float radial = smoothstep(1.0, 0.20, r);
	float e_w = v_smoke_params.x;
	float p_seed = v_smoke_params.y;
	float s_spd = v_smoke_params.z;
	vec3 s_ember = use_instance_data ? ((v_smoke_params.w < 0.5) ? vec3(0.62, 0.17, 0.03) : vec3(0.95, 0.28, 0.04)) : smoke_ember;
	vec2 uv_a = UV * 1.15 + vec2(p_seed * 0.37, TIME * s_spd);
	vec2 uv_b = UV * 2.10 + vec2(-TIME * s_spd * 0.45 + p_seed * 0.61, TIME * s_spd * 1.35);
	float n1 = use_noise_lut ? texture(noise_lut, uv_a).r : (0.55 + 0.35 * sin(p.x * 3.1 + TIME + p_seed));
	float n2 = use_noise_lut ? texture(noise_lut, uv_b).g : (0.55 + 0.35 * cos(p.y * 3.4 - TIME * 1.2 + p_seed));
	float billow = smoothstep(0.22, 0.88, n1 * 0.62 + n2 * 0.38);
	float a = clamp(radial * radial * billow * v_smoke_col_op.a, 0.0, 0.78);
	// Warm magma/chimney rim glow kisses the lower belly; thick upper core stays brooding charcoal soot!
	float belly = smoothstep(0.18, 0.92, UV.y) * (1.0 - billow * 0.35);
	vec3 col = mix(v_smoke_col_op.rgb, s_ember, clamp(belly * e_w, 0.0, 0.68));
	ALBEDO = col;
	ALPHA = a;
}
"""
	_smoke_shader = sh
	return _smoke_shader


static func _compute_world_aabb(node: Node3D) -> AABB:
	var has_box: bool = false
	var box := AABB()
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			var lb: AABB = mi.get_aabb()
			if lb.size.length_squared() > 0.0001:
				var xf: Transform3D
				if mi.is_inside_tree():
					xf = mi.global_transform
				else:
					xf = mi.transform
					var p: Node = mi.get_parent()
					while p != null and p is Node3D and p.name != "LevelRoot3D":
						xf = (p as Node3D).transform * xf
						p = p.get_parent()
				var corners: Array[Vector3] = [
					xf * Vector3(lb.position.x, lb.position.y, lb.position.z),
					xf * Vector3(lb.end.x, lb.position.y, lb.position.z),
					xf * Vector3(lb.position.x, lb.end.y, lb.position.z),
					xf * Vector3(lb.end.x, lb.end.y, lb.position.z),
					xf * Vector3(lb.position.x, lb.position.y, lb.end.z),
					xf * Vector3(lb.end.x, lb.position.y, lb.end.z),
					xf * Vector3(lb.position.x, lb.end.y, lb.end.z),
					xf * Vector3(lb.end.x, lb.end.y, lb.end.z),
				]
				for c in corners:
					if not has_box:
						box = AABB(c, Vector3.ZERO)
						has_box = true
					else:
						box = box.expand(c)
		for ch in cur.get_children():
			stack.append(ch)
	return box


func _get_shared_noise_lut() -> Texture2D:
	if _d3 != null and is_instance_valid(_d3):
		var nl_v: Variant = _d3.get("_noise_lut_tex")
		if nl_v is Texture2D:
			return nl_v as Texture2D
		if _d3.has_method("_get_noise_lut"):
			var nl_c: Variant = _d3.call("_get_noise_lut")
			if nl_c is Texture2D:
				return nl_c as Texture2D
	if ResourceLoader.exists("res://scripts/AAAVisualAssets.gd"):
		var aaa_cls: Variant = ResourceLoader.load("res://scripts/AAAVisualAssets.gd")
		if aaa_cls != null and aaa_cls.has_method("get_noise_lut"):
			return aaa_cls.call("get_noise_lut") as Texture2D
	return null


func _make_kaiju_slot_shader_mat(
	slot_id: int,
	tint: Color,
	rough_floor: float,
	metal_scale: float,
	albedo_tex: Texture2D,
	normal_tex: Texture2D,
	orm_tex: Texture2D,
	emit_tex: Texture2D,
	noise_lut: Texture2D,
	lava_y_val: float
) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = _arcane_shader
	sm.set_shader_parameter("mat_slot", slot_id)
	sm.set_shader_parameter("charge_01", 0.25)
	sm.set_shader_parameter("act_heat", 0.0)
	sm.set_shader_parameter("violet_col", Color(0.28, 0.025, 0.04))
	sm.set_shader_parameter("plasma_col", Color(1.0, 0.42, 0.05))
	sm.set_shader_parameter("base_tint", tint)
	sm.set_shader_parameter("lava_y", lava_y_val)
	sm.set_shader_parameter("roughness_floor", rough_floor)
	sm.set_shader_parameter("metallic_scale", metal_scale)
	sm.set_shader_parameter("lava_bounce_col", Color(1.0, 0.24, 0.02))
	if albedo_tex != null:
		sm.set_shader_parameter("albedo_tex", albedo_tex)
	if normal_tex != null:
		sm.set_shader_parameter("normal_tex", normal_tex)
		sm.set_shader_parameter("use_normal_tex", true)
	else:
		sm.set_shader_parameter("use_normal_tex", false)
	if orm_tex != null:
		sm.set_shader_parameter("orm_tex", orm_tex)
		sm.set_shader_parameter("use_orm_tex", true)
	else:
		sm.set_shader_parameter("use_orm_tex", false)
	if emit_tex != null and slot_id == 2:
		sm.set_shader_parameter("emit_tex", emit_tex)
		sm.set_shader_parameter("use_emit_tex", true)
	else:
		sm.set_shader_parameter("use_emit_tex", false)
	if noise_lut != null:
		sm.set_shader_parameter("noise_lut", noise_lut)
		sm.set_shader_parameter("use_noise_lut", true)
	else:
		sm.set_shader_parameter("use_noise_lut", false)
	return sm


func _build_kaiju_materials(lava_y_val: float = LAVA_SURFACE_Y) -> void:
	if _arcane_shader == null:
		return
	var albedo_tex: Texture2D = ResourceLoader.load(KAIJU_TEX_ALBEDO) as Texture2D if ResourceLoader.exists(KAIJU_TEX_ALBEDO) else null
	var normal_tex: Texture2D = ResourceLoader.load(KAIJU_TEX_NORMAL) as Texture2D if ResourceLoader.exists(KAIJU_TEX_NORMAL) else null
	var orm_tex: Texture2D = ResourceLoader.load(KAIJU_TEX_ORM) as Texture2D if ResourceLoader.exists(KAIJU_TEX_ORM) else null
	var emit_tex: Texture2D = ResourceLoader.load(KAIJU_TEX_EMIT) as Texture2D if ResourceLoader.exists(KAIJU_TEX_EMIT) else null
	var furnace_fb_tex: Texture2D = ResourceLoader.load(FURNACE_FLIPBOOK_PATH) as Texture2D if ResourceLoader.exists(FURNACE_FLIPBOOK_PATH) else null
	var noise_lut: Texture2D = _get_shared_noise_lut()

	# Slot 0: Truly dark blackened medieval wrought iron (hammered specular bevels, metallic up to 0.78) + matte black basalt
	var iron_tint: Color = Color(0.54, 0.52, 0.52) if albedo_tex != null else Color(0.065, 0.062, 0.064)
	_kaiju_iron_mat = _make_kaiju_slot_shader_mat(0, iron_tint, 0.62, 0.92, albedo_tex, normal_tex, orm_tex, null, noise_lut, lava_y_val)

	# Slot 1: Heavily soot-tarnished dark oxidized antique bronze (horn bands, studs, internal gears)
	var brass_tint: Color = Color(0.66, 0.54, 0.38) if albedo_tex != null else Color(0.18, 0.13, 0.07)
	_kaiju_brass_mat = _make_kaiju_slot_shader_mat(1, brass_tint, 0.52, 0.92, albedo_tex, normal_tex, orm_tex, null, noise_lut, lava_y_val)

	# Slot 2: Brooding cracked-coal molten furnace bed + Pilot 1 6x6 roaring hearth flipbook behind chest bars!
	var arcane_tint: Color = Color(0.45, 0.42, 0.40) if albedo_tex != null else Color(0.06, 0.04, 0.04)
	_kaiju_arcane_mat = _make_kaiju_slot_shader_mat(2, arcane_tint, 0.78, 0.34, albedo_tex, normal_tex, orm_tex, emit_tex, noise_lut, lava_y_val)
	if _kaiju_arcane_mat != null and furnace_fb_tex != null:
		_kaiju_arcane_mat.set_shader_parameter("furnace_flipbook_tex", furnace_fb_tex)
		_kaiju_arcane_mat.set_shader_parameter("furnace_flipbook_weight", FURNACE_FLIPBOOK_WEIGHT)
	elif _kaiju_arcane_mat != null:
		_kaiju_arcane_mat.set_shader_parameter("furnace_flipbook_weight", 0.0)


func _resolve_kaiju_slot_material(mi: MeshInstance3D, surf_idx: int) -> Material:
	var tag: String = ""
	if mi.mesh != null:
		tag += mi.mesh.surface_get_name(surf_idx).to_lower() + " "
		var sm: Material = mi.mesh.surface_get_material(surf_idx)
		if sm != null:
			tag += sm.resource_name.to_lower() + " "
	var am: Material = mi.get_active_material(surf_idx)
	if am != null:
		tag += am.resource_name.to_lower() + " "
	if tag.contains("arcane") or tag.contains("core") or tag.contains("rune") or tag.contains("emit") or tag.contains("glow") or tag.contains("molten"):
		return _kaiju_arcane_mat if _kaiju_arcane_mat != null else _kaiju_iron_mat
	if tag.contains("brass") or tag.contains("bronze") or tag.contains("gold") or tag.contains("copper"):
		return _kaiju_brass_mat
	if tag.contains("iron") or tag.contains("obsidian") or tag.contains("steel") or tag.contains("gantry"):
		return _kaiju_iron_mat
	if surf_idx == 1:
		return _kaiju_brass_mat
	if surf_idx == 2 and _kaiju_arcane_mat != null:
		return _kaiju_arcane_mat
	return _kaiju_iron_mat


static func _node_name_matches(nm: String, target: String) -> bool:
	return nm == target or nm.begins_with(target + "_") or nm.begins_with(target + ".") or nm.begins_with(target + "@")


func _index_kaiju_hierarchy(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		var nm: String = String(cur.name)
		if cur is Node3D:
			var n3 := cur as Node3D
			if nm.begins_with("FX_"):
				var fx_key: String = nm
				var dot_i: int = fx_key.find(".")
				if dot_i > 0:
					fx_key = fx_key.substr(0, dot_i)
				if not _fx_markers.has(fx_key) or nm == fx_key:
					_fx_markers[fx_key] = n3
			if (_kaiju_legs == null or nm == "ColossusLegs") and _node_name_matches(nm, "ColossusLegs"):
				_kaiju_legs = n3
			elif (_kaiju_upper_torso == null or nm == "ColossusUpperTorso") and _node_name_matches(nm, "ColossusUpperTorso"):
				_kaiju_upper_torso = n3
			elif (_kaiju_gyro_outer == null or nm == "ColossusGyroOuter") and _node_name_matches(nm, "ColossusGyroOuter"):
				_kaiju_gyro_outer = n3
			elif (_kaiju_gyro_inner == null or nm == "ColossusGyroInner") and _node_name_matches(nm, "ColossusGyroInner"):
				_kaiju_gyro_inner = n3
			elif (_kaiju_crown_halo == null or nm == "ColossusCrownHalo") and _node_name_matches(nm, "ColossusCrownHalo"):
				_kaiju_crown_halo = n3
			elif (_kaiju_gantry == null or nm == "ColossusGantryScaffold") and _node_name_matches(nm, "ColossusGantryScaffold"):
				_kaiju_gantry = n3
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			mi.layers = 2
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.extra_cull_margin = 6.0
			if mi.mesh != null:
				var sc: int = mi.mesh.get_surface_count()
				for si in range(sc):
					var mat_s: Material = _resolve_kaiju_slot_material(mi, si)
					if mat_s != null:
						mi.set_surface_override_material(si, mat_s)
		for ch in cur.get_children():
			stack.append(ch)


func _marker_local_pos(marker_name: String, fallback_local: Vector3) -> Vector3:
	if _fx_markers.has(marker_name):
		var mn_v: Variant = _fx_markers[marker_name]
		if mn_v is Node3D and is_instance_valid(mn_v):
			var mn := mn_v as Node3D
			if mn.is_inside_tree() and is_inside_tree():
				return to_local(mn.global_position)
			var p_pos: Vector3 = mn.position
			var p: Node = mn.get_parent()
			while p != null and p != self and p is Node3D:
				p_pos = (p as Node3D).transform * p_pos
				p = p.get_parent()
			return p_pos
	if _kaiju_root != null and is_instance_valid(_kaiju_root):
		return _kaiju_root.transform * fallback_local
	return KAIJU_DEFAULT_POS + fallback_local * KAIJU_BASE_SCALE.x


func _orient_quad(nd: Node3D, pos: Vector3) -> void:
	if pos.distance_squared_to(_kaiju_look_tgt) > 0.01:
		nd.look_at_from_position(pos, _kaiju_look_tgt, Vector3.UP)
		nd.rotate_object_local(Vector3.UP, PI)
	else:
		nd.position = pos


static func _first_mesh_aabb(node: Node) -> AABB:
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var b: AABB = (cur as MeshInstance3D).get_aabb()
			if b.size.length_squared() > 0.0001:
				return b
		for ch in cur.get_children():
			stack.append(ch)
	return AABB()


func _build_colossus_operational_fx() -> void:
	if _d3 == null or not is_instance_valid(_d3):
		return

	# 1. Cleanly hide stray submerged grey ribcage & legacy bust WITHOUT deleting or moving them (30ap-2 safe!)
	var lr_v: Variant = _d3.get("level_root")
	if lr_v is Node3D and is_instance_valid(lr_v):
		var lr := lr_v as Node3D
		var omen_n: Node = lr.get_node_or_null("FoundryOverlookVista3D/FoundryChasmOmenMI")
		if omen_n is Node3D and is_instance_valid(omen_n):
			_ribcage_node = omen_n as Node3D
			_ribcage_node.visible = false

	var tn_v: Variant = _d3.get("_abyss_titan_node")
	if tn_v is Node3D and is_instance_valid(tn_v):
		_titan_node = tn_v as Node3D
	elif lr_v is Node3D and is_instance_valid(lr_v):
		var tn_fb: Node = (lr_v as Node3D).get_node_or_null("AbyssBackdrop3D/AbyssColossusTitan_2")
		if tn_fb is Node3D and is_instance_valid(tn_fb):
			_titan_node = tn_fb as Node3D

	var anchor_pos: Vector3 = KAIJU_DEFAULT_POS
	if _titan_node != null and is_instance_valid(_titan_node):
		anchor_pos = _titan_node.position
		_titan_node.visible = false
	else:
		var bp_v: Variant = _d3.get("_abyss_titan_base_pos")
		if bp_v is Vector3:
			anchor_pos = bp_v as Vector3

	# 2. Build calibrated materials (lava waterline strictly at AbyssalVoidPlane3D Y = -18.5!) + mount Colossus GLB
	_build_kaiju_materials(LAVA_SURFACE_Y)
	_kaiju_root = Node3D.new()
	_kaiju_root.name = "ColossusKaijuRoot"
	_kaiju_root.position = anchor_pos
	_kaiju_root.scale = KAIJU_BASE_SCALE
	_kaiju_root.rotation = Vector3(0.0, KAIJU_BASE_YAW, 0.0)
	add_child(_kaiju_root)

	if ResourceLoader.exists(KAIJU_GLB_PATH):
		var kaiju_res: Resource = ResourceLoader.load(KAIJU_GLB_PATH)
		if kaiju_res is PackedScene:
			var kaiju_inst: Node = (kaiju_res as PackedScene).instantiate()
			if kaiju_inst != null:
				_kaiju_root.add_child(kaiju_inst)
				_index_kaiju_hierarchy(kaiju_inst)
				_kaiju_mounted = true

	if _kaiju_upper_torso != null and is_instance_valid(_kaiju_upper_torso):
		_kaiju_torso_base_pos = _kaiju_upper_torso.position
		_kaiju_torso_base_rot = _kaiju_upper_torso.rotation
	if _kaiju_gyro_outer != null and is_instance_valid(_kaiju_gyro_outer):
		_kaiju_gyro_outer_base_basis = _kaiju_gyro_outer.basis
		var gb_o: AABB = _first_mesh_aabb(_kaiju_gyro_outer)
		_kaiju_gyro_outer_axis = Vector3.UP if (gb_o.size.length_squared() > 0.0001 and gb_o.size.y < gb_o.size.z * 0.65) else Vector3.BACK
	if _kaiju_gyro_inner != null and is_instance_valid(_kaiju_gyro_inner):
		_kaiju_gyro_inner_base_basis = _kaiju_gyro_inner.basis
		var gb_i: AABB = _first_mesh_aabb(_kaiju_gyro_inner)
		_kaiju_gyro_inner_axis = Vector3.UP if (gb_i.size.length_squared() > 0.0001 and gb_i.size.y < gb_i.size.z * 0.65) else Vector3.BACK

	var box: AABB = _compute_world_aabb(_kaiju_root) if _kaiju_mounted else AABB()
	if box.size.length_squared() < 1.0 and _titan_node != null and is_instance_valid(_titan_node):
		box = _compute_world_aabb(_titan_node)
	if box.size.length_squared() < 1.0:
		box = AABB(anchor_pos + Vector3(-11.0, 0.0, -9.0), Vector3(22.0, 32.0, 18.0))
	_titan_center = box.get_center()
	_titan_size = box.size
	_titan_has_fx = true

	# Facing vector from Colossus toward the north Spawn Parapet & overlook cameras
	_kaiju_look_tgt = Vector3(maxf(_titan_center.x + 14.0, 26.0), _titan_center.y + 4.0, 14.0)
	_kaiju_fwd = Vector3(_kaiju_look_tgt.x - _titan_center.x, 0.0, _kaiju_look_tgt.z - _titan_center.z).normalized()
	if _kaiju_fwd.length_squared() < 0.01:
		_kaiju_fwd = Vector3(0.28, 0.0, 0.96).normalized()

	# Place brooding furnace glow tightly inside the chest cavity BEHIND the thick vertical iron bars!
	var core_pos: Vector3 = _marker_local_pos("FX_Core", Vector3(0.0, 11.45, 1.55)) + _kaiju_fwd * 0.25
	var eye_l_pos: Vector3 = _marker_local_pos("FX_EyeL", Vector3(0.46, 16.51, 3.23)) + _kaiju_fwd * 0.18
	var eye_r_pos: Vector3 = _marker_local_pos("FX_EyeR", Vector3(-0.46, 16.51, 3.23)) + _kaiju_fwd * 0.18
	var stack_l_pos: Vector3 = _marker_local_pos("FX_StackL", Vector3(3.20, 17.79, -2.29))
	var stack_r_pos: Vector3 = _marker_local_pos("FX_StackR", Vector3(-3.20, 17.79, -2.29))
	var noise_lut: Texture2D = _get_shared_noise_lut()

	var weld_defaults: Array[Vector3] = [
		Vector3(5.2, 14.6, 1.0),
		Vector3(5.8, 13.6, 0.8),
		Vector3(5.4, 12.6, 1.2),
	]
	var weld_count: int = 3
	if _fx_markers.has("FX_Weld_3"):
		weld_defaults.append(Vector3(5.6, 15.6, 0.7))
		weld_count = 4

	if _glow_mmi != null:
		# 3. Brooding molten-crimson inner furnace glow tucked BEHIND the vertical cast-iron chest bars (idx 6 & 7)
		_set_glow_instance(6, core_pos, _kaiju_look_tgt, Vector2(3.6, 4.0), Color(0.95, 0.20, 0.02), 0.38, 3.7, 3.8)
		_set_glow_instance(7, core_pos + _kaiju_fwd * 0.06, _kaiju_look_tgt, Vector2(1.8, 2.0), Color(1.0, 0.42, 0.05), 0.32, 1.2, 6.2)

		# 4. Razor-narrow recessed crimson-ember visor eye glints at FX_EyeL & FX_EyeR (idx 8 & 9)
		var eye_specs: Array = [
			["FX_EyeL", eye_l_pos, Vector3(0.46, 17.5, 3.3), 8],
			["FX_EyeR", eye_r_pos, Vector3(-0.46, 17.5, 3.3), 9],
		]
		for ei in range(eye_specs.size()):
			var esp: Array = eye_specs[ei] as Array
			var e_idx: int = int(esp[3])
			var p_seed_e: float = 1.5 + float(ei) * 1.8
			_set_glow_instance(e_idx, esp[1] as Vector3, _kaiju_look_tgt, Vector2(0.72, 0.28), Color(1.0, 0.22, 0.03), 0.32, p_seed_e, 4.6)
			_colossus_visor_flares.append({
				"mm_idx": e_idx,
				"phase_seed": p_seed_e,
				"marker": str(esp[0]),
				"fallback": esp[2] as Vector3,
			})

		# 5. Subtle warm amber blacksmith forge-ember glints on the hoisted unfinished pauldron (FX_Weld_0..3, idx 10..13)
		for wi in range(weld_count):
			var w_key: String = "FX_Weld_%d" % wi
			var w_pos: Vector3 = _marker_local_pos(w_key, weld_defaults[wi]) + _kaiju_fwd * 0.16
			var w_mm_idx: int = 10 + wi
			_hide_glow_instance(w_mm_idx)
			_weld_arcs.append({
				"mm_idx": w_mm_idx,
				"phase_seed": 5.2 + float(wi) * 3.1,
				"marker": w_key,
				"fallback": weld_defaults[wi],
				"pos": w_pos,
				"speed": 0.34 + float(wi) * 0.09,
				"phase": float(wi) * 0.31,
			})

	# 6-7. Shared MultiMesh for dorsal chimney ash-smoke (idx 0..11) + low caldera heat-smoke (idx 12..19)
	var smoke_sh: Shader = _get_dark_smoke_shader()
	var uq_smoke := QuadMesh.new()
	uq_smoke.size = Vector2(1.0, 1.0)
	_colossus_smoke_mat = ShaderMaterial.new()
	_colossus_smoke_mat.shader = smoke_sh
	_colossus_smoke_mat.set_shader_parameter("use_instance_data", true)
	if noise_lut != null:
		_colossus_smoke_mat.set_shader_parameter("noise_lut", noise_lut)
		_colossus_smoke_mat.set_shader_parameter("use_noise_lut", true)
	_smoke_mmi = _create_batch_mmi("FoundryColossusSmokeMM3D", uq_smoke, _colossus_smoke_mat, SMOKE_BATCH_COUNT, true, true)

	for vi in range(VENT_PUFF_POOL):
		var is_left: bool = (vi % 2 == 0)
		var s_key: String = "FX_StackL" if is_left else "FX_StackR"
		var s_fb: Vector3 = Vector3(3.2, 19.6, -2.8) if is_left else Vector3(-3.2, 19.6, -2.8)
		_vent_puffs.append({
			"mm_idx": vi,
			"marker": s_key,
			"fallback": s_fb,
			"phase_seed": float(vi) * 1.73,
			"drift_x": _rng.randf_range(2.2, 4.8),
			"drift_z": _rng.randf_range(-2.6, -0.8),
			"rise_h": _rng.randf_range(10.5, 14.5),
			"phase": float(vi) / float(VENT_PUFF_POOL),
		})

	for mi_i in range(WAIST_MIST_POOL):
		# 3-tier boiling shore & reef steam/ash curls hugging the Titan waist collar, sword dip, and crane pier
		var tier: int = mi_i % 3
		var ang_m: float = (float(mi_i) / float(WAIST_MIST_POOL)) * TAU + float(tier) * 0.24
		var base_m := Vector3.ZERO
		var base_w: float = 7.4
		var base_h: float = 5.6
		var ember_w: float = 0.62
		var op_m: float = 0.48
		var drift_x: float = _rng.randf_range(-1.9, 2.5)
		var drift_z: float = _rng.randf_range(-1.2, 1.4)
		var rise_h: float = _rng.randf_range(2.8, 5.2)
		if mi_i >= WAIST_MIST_POOL - 3:
			# Jib crane pier & eastern basalt reef shore collar
			var pier_off := Vector3(13.2 + _rng.randf_range(-3.2, 3.6), LAVA_SURFACE_Y + _rng.randf_range(0.10, 0.95), -3.8 + _rng.randf_range(-3.8, 3.8))
			base_m = Vector3(anchor_pos.x, 0.0, anchor_pos.z) + pier_off
			base_w = _rng.randf_range(6.8, 8.6)
			base_h = _rng.randf_range(5.2, 6.8)
			ember_w = _rng.randf_range(0.42, 0.68)
			op_m = 0.44
		elif tier == 0:
			# Inner submerged waist collar curls — hottest magma-lit steam underbelly
			var rad_in: float = _rng.randf_range(4.4, 9.4)
			base_m = Vector3(anchor_pos.x + cos(ang_m) * rad_in, LAVA_SURFACE_Y + _rng.randf_range(0.12, 0.85), anchor_pos.z + sin(ang_m) * rad_in * 0.72 + 1.6)
			base_w = _rng.randf_range(7.2, 9.2)
			base_h = _rng.randf_range(5.4, 7.0)
			ember_w = _rng.randf_range(0.64, 0.84)
			op_m = 0.50
		else:
			# Outer terraced obsidian reef skirt & blade-shore curls
			var rad_out: float = _rng.randf_range(10.8, 17.8)
			base_m = Vector3(anchor_pos.x + cos(ang_m) * rad_out, LAVA_SURFACE_Y + _rng.randf_range(0.05, 0.75), anchor_pos.z + sin(ang_m) * rad_out * 0.76 + 1.2)
			base_w = _rng.randf_range(8.2, 10.6)
			base_h = _rng.randf_range(5.6, 7.4)
			ember_w = _rng.randf_range(0.32, 0.56)
			op_m = 0.42
		_waist_mist_puffs.append({
			"mm_idx": VENT_PUFF_POOL + mi_i,
			"origin": base_m,
			"phase_seed": 12.4 + float(mi_i) * 2.13,
			"drift_x": drift_x,
			"drift_z": drift_z,
			"rise_h": rise_h,
			"speed": _rng.randf_range(0.16, 0.29),
			"phase": float(mi_i) / float(WAIST_MIST_POOL),
			"base_w": base_w,
			"base_h": base_h,
			"ember_w": ember_w,
			"opacity": op_m,
			"sway_amp": _rng.randf_range(0.65, 1.55),
		})

	_sync_abyss_reef_and_horizon(anchor_pos)

	# 8. Both Layer-2 Colossus OmniLight3Ds retired to preserve world_OmniLight3D <= 10 budget!
	_colossus_core_light = null
	_colossus_weld_light = null

	# 9. 6 Subtle Volcanic Lava Cinders curling off the lava-dipped sword tip (FX_BladeTip — ZERO neon magic!)
	_blade_spark_mat = StandardMaterial3D.new()
	_blade_spark_mat.albedo_color = Color(1.0, 0.52, 0.14)
	_blade_spark_mat.emission_enabled = true
	_blade_spark_mat.emission = Color(1.0, 0.36, 0.05)
	_blade_spark_mat.emission_energy_multiplier = 2.8
	_blade_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_blade_spark_mat.disable_fog = true
	var bsp_mesh := BoxMesh.new()
	bsp_mesh.size = Vector3(0.11, 0.24, 0.11)
	_blade_sparks_mmi = _create_batch_mmi("FoundryColossusBladeSparksMM3D", bsp_mesh, _blade_spark_mat, BLADE_SPARK_POOL)
	for bsi in range(BLADE_SPARK_POOL):
		_blade_sparks.append({
			"mm_idx": bsi,
			"lerp_t": _rng.randf_range(0.55, 1.05),
			"rise_h": _rng.randf_range(2.6, 4.8),
			"sway": _rng.randf_range(0.35, 0.90),
			"speed": _rng.randf_range(0.28, 0.52),
			"phase": float(bsi) / float(BLADE_SPARK_POOL),
		})

	# 10. 20 Warm Golden-Amber Blacksmith Forge-Sparks dripping down from the suspended unfinished pauldron plate!
	var wsp_mat := StandardMaterial3D.new()
	wsp_mat.albedo_color = Color(1.0, 0.78, 0.36)
	wsp_mat.emission_enabled = true
	wsp_mat.emission = Color(1.0, 0.62, 0.18)
	wsp_mat.emission_energy_multiplier = 3.6
	wsp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wsp_mat.disable_fog = true
	var wsp_mesh := BoxMesh.new()
	wsp_mesh.size = Vector3(0.10, 0.28, 0.10)
	_weld_sparks_mmi = _create_batch_mmi("FoundryColossusWeldSparksMM3D", wsp_mesh, wsp_mat, WELD_SPARK_POOL)
	for si in range(WELD_SPARK_POOL):
		var arc_idx: int = si % maxi(1, _weld_arcs.size())
		_weld_sparks.append({
			"mm_idx": si,
			"arc_idx": arc_idx,
			"vx": _rng.randf_range(-1.3, 1.6),
			"vz": _rng.randf_range(-0.4, 1.2),
			"phase": _rng.randf(),
			"speed": _rng.randf_range(0.52, 0.96),
		})


func _step_colossus_operational_fx(dt: float, show_fx: bool, player_elev: int, acoustic_zone: String) -> void:
	# Always guarantee stray grey ribcage & legacy bust remain hidden!
	if _ribcage_node != null and is_instance_valid(_ribcage_node) and _ribcage_node.visible:
		_ribcage_node.visible = false
	if _titan_node != null and is_instance_valid(_titan_node) and _titan_node.visible:
		_titan_node.visible = false
	if not _titan_has_fx:
		return

	var cyc: float = fposmod(_sim_t, COLOSSUS_CYCLE_SEC) / COLOSSUS_CYCLE_SEC
	# Furnace bellows surge profile: brooding smolder -> surging molten furnace crest at cyc=0.74!
	var charge: float = clampf(pow(sin(cyc * PI), 1.5) * 0.45 + maxf(0.0, 1.0 - absf(cyc - 0.74) / 0.18) * 0.88, 0.0, 1.0)
	var eff_charge: float = clampf(charge + _act_stage_cur * 0.22, 0.0, 1.0)
	var furnace_col: Color = _furnace_color_for_charge(eff_charge)

	# 1. Drive dark-fantasy molten furnace shader uniforms across all 3 Colossus materials
	for km in [_kaiju_arcane_mat, _kaiju_iron_mat, _kaiju_brass_mat]:
		if km != null:
			km.set_shader_parameter("charge_01", charge)
			km.set_shader_parameter("act_heat", _act_stage_cur)

	# 2. Animate subtle heavy breathing heave + grinding internal furnace gears deep behind the iron chest bars
	if show_fx:
		if _kaiju_upper_torso != null and is_instance_valid(_kaiju_upper_torso):
			var heave_y: float = sin(cyc * TAU) * 0.18
			var swivel_y: float = sin(_sim_t * 0.32) * 0.034 + sin(_sim_t * 0.95) * 0.008 * charge
			_kaiju_upper_torso.position = _kaiju_torso_base_pos + Vector3(0.0, heave_y, 0.0)
			_kaiju_upper_torso.rotation = _kaiju_torso_base_rot + Vector3(sin(cyc * TAU) * 0.016, swivel_y, sin(cyc * TAU + 0.5) * 0.012)

		var gear_speed_mult: float = lerpf(1.0, 1.35, charge)
		_gyro_outer_ang = fposmod(_gyro_outer_ang + dt * 0.38 * gear_speed_mult, TAU)
		_gyro_inner_ang = fposmod(_gyro_inner_ang - dt * 0.62 * gear_speed_mult, TAU)

		if _kaiju_gyro_outer != null and is_instance_valid(_kaiju_gyro_outer):
			_kaiju_gyro_outer.basis = Basis(_kaiju_gyro_outer_axis, _gyro_outer_ang) * _kaiju_gyro_outer_base_basis
		if _kaiju_gyro_inner != null and is_instance_valid(_kaiju_gyro_inner):
			_kaiju_gyro_inner.basis = Basis(_kaiju_gyro_inner_axis, _gyro_inner_ang) * _kaiju_gyro_inner_base_basis

	# 3. Track recessed molten-crimson furnace glow BEHIND the vertical iron bars + visor eyes + weld glints
	var core_pos: Vector3 = _marker_local_pos("FX_Core", Vector3(0.0, 11.45, 1.55)) + _kaiju_fwd * 0.25
	if _glow_mmi != null and _glow_mmi.multimesh != null:
		if not _perf_mode:
			var cs: float = lerpf(0.92, 1.12, charge)
			_set_glow_instance(6, core_pos, _kaiju_look_tgt, Vector2(3.6 * cs, 4.0 * cs), furnace_col, lerpf(0.32, 0.54, eff_charge), 3.7, 3.8)
			var hs: float = lerpf(0.88, 1.10, charge)
			var hot_col: Color = furnace_col.lerp(Color(1.0, 0.44, 0.06), 0.35 + 0.25 * charge)
			_set_glow_instance(7, core_pos + _kaiju_fwd * 0.06, _kaiju_look_tgt, Vector2(1.8 * hs, 2.0 * hs), hot_col, lerpf(0.26, 0.44, charge), 1.2, 6.2)
		else:
			_hide_glow_instance(6)
			_hide_glow_instance(7)

	# 4. Track razor-narrow crimson-ember visor eye glints on FX_EyeL & FX_EyeR
	var eye_col: Color = Color(1.0, 0.18, 0.02).lerp(Color(1.0, 0.36, 0.06), charge)
	for vf in _colossus_visor_flares:
		var vf_idx: int = int(vf["mm_idx"])
		if not _perf_mode:
			var epos: Vector3 = _marker_local_pos(str(vf["marker"]), vf["fallback"] as Vector3) + _kaiju_fwd * 0.18
			_set_glow_instance(vf_idx, epos, _kaiju_look_tgt, Vector2(0.72, 0.28), eye_col, lerpf(0.24, 0.48, charge), float(vf["phase_seed"]), 4.6)
		else:
			_hide_glow_instance(vf_idx)

	# 5. Subtle volcanic cinders drifting up off the lava-dipped sword tip (FX_BladeTip)
	if _blade_sparks_mmi != null and _blade_sparks_mmi.multimesh != null:
		_blade_sparks_mmi.visible = show_fx
		if show_fx:
			var mm_bs: MultiMesh = _blade_sparks_mmi.multimesh
			var blade_mid_p: Vector3 = _marker_local_pos("FX_BladeMid", Vector3(-11.2, 4.9, 6.4))
			var blade_tip_p: Vector3 = _marker_local_pos("FX_BladeTip", Vector3(-13.8, 0.0, 8.5))
			for bs in _blade_sparks:
				var bt: float = fposmod(_sim_t * float(bs["speed"]) + float(bs["phase"]), 1.0)
				var base_b: Vector3 = blade_mid_p.lerp(blade_tip_p, float(bs["lerp_t"]))
				var sw: float = float(bs["sway"])
				var ph: float = float(bs["phase"]) * TAU
				var rise: float = bt * float(bs["rise_h"])
				var bpos: Vector3 = base_b + Vector3(sin(_sim_t * 1.8 + ph) * sw, rise, cos(_sim_t * 1.5 + ph) * sw * 0.6)
				var bsc: float = sin(bt * PI) * 0.90
				mm_bs.set_instance_transform(int(bs["mm_idx"]), Transform3D(Basis.IDENTITY.scaled(Vector3(bsc, bsc * 1.3, bsc)), bpos))

	# 6. Warm amber blacksmith forge-sparks & hot-iron glow on the suspended unfinished pauldron (FX_Weld_0..3)
	var arc_active: Array[bool] = []
	for wi in range(_weld_arcs.size()):
		var wa: Dictionary = _weld_arcs[wi]
		var w_mm_idx: int = int(wa["mm_idx"])
		var wpos: Vector3 = _marker_local_pos(str(wa["marker"]), wa["fallback"] as Vector3) + _kaiju_fwd * 0.16
		wa["pos"] = wpos
		var wt: float = fposmod(_sim_t * float(wa["speed"]) + float(wa["phase"]), 1.0)
		var is_on: bool = show_fx and wt < 0.48
		arc_active.append(is_on)
		if is_on:
			var pulse_w: float = 0.55 + 0.45 * absf(sin(_sim_t * 14.0 + float(wa["phase"]) * 12.0))
			_set_glow_instance(w_mm_idx, wpos, _kaiju_look_tgt, Vector2(1.45, 1.45), Color(1.0, 0.56, 0.14), 0.56 * pulse_w, float(wa["phase_seed"]), 11.5)
		else:
			_hide_glow_instance(w_mm_idx)

	# 7. 20 Warm golden-amber blacksmith sparks trickling down off the hoisted pauldron into the lava
	if _weld_sparks_mmi != null and _weld_sparks_mmi.multimesh != null:
		_weld_sparks_mmi.visible = show_fx
		if show_fx:
			var mm_ws: MultiMesh = _weld_sparks_mmi.multimesh
			for ws in _weld_sparks:
				var w_idx: int = int(ws["mm_idx"])
				var a_i: int = int(ws["arc_idx"])
				var on_a: bool = a_i >= 0 and a_i < arc_active.size() and arc_active[a_i]
				if not on_a:
					mm_ws.set_instance_transform(w_idx, HIDDEN_XF)
					continue
				var st_k: float = fposmod(_sim_t * float(ws["speed"]) + float(ws["phase"]), 1.0)
				var orig: Vector3 = (_weld_arcs[a_i]["pos"] as Vector3)
				var w_sp_pos: Vector3 = orig + Vector3(float(ws["vx"]) * st_k, -8.5 * st_k * st_k + 0.25 * st_k, float(ws["vz"]) * st_k)
				mm_ws.set_instance_transform(w_idx, Transform3D(Basis.IDENTITY, w_sp_pos))

	# 8-9. Shared MultiMesh for dorsal chimney ash-smoke + low caldera heat-smoke
	if _smoke_mmi != null and _smoke_mmi.multimesh != null:
		_smoke_mmi.visible = show_fx
		if show_fx:
			var mm_smk: MultiMesh = _smoke_mmi.multimesh
			for vp in _vent_puffs:
				var v_idx: int = int(vp["mm_idx"])
				var pt: float = fposmod(_sim_t * 0.28 + float(vp["phase"]), 1.0)
				var orig_p: Vector3 = _marker_local_pos(str(vp["marker"]), vp["fallback"] as Vector3)
				var pos_p: Vector3 = orig_p + Vector3(float(vp["drift_x"]) * pt, pt * float(vp["rise_h"]), float(vp["drift_z"]) * pt)
				var psc: float = lerpf(0.62, 2.35, pt)
				var fade: float = sin(pt * PI) * lerpf(0.56, 0.76, charge)
				var ew: float = lerpf(0.36, 0.04, clampf(pt * 1.6, 0.0, 1.0))
				mm_smk.set_instance_transform(v_idx, _make_oriented_quad_xf(pos_p, _kaiju_look_tgt, Vector2(3.6 * psc, 3.8 * psc)))
				mm_smk.set_instance_color(v_idx, Color(0.082, 0.078, 0.086, fade))
				mm_smk.set_instance_custom_data(v_idx, Color(ew, float(vp["phase_seed"]), 0.18, 0.0))

			for wm in _waist_mist_puffs:
				var m_idx: int = int(wm["mm_idx"])
				var mt: float = fposmod(_sim_t * float(wm["speed"]) * (0.94 + 0.14 * charge) + float(wm["phase"]), 1.0)
				var orig_m: Vector3 = wm["origin"] as Vector3
				var p_seed_m: float = float(wm["phase_seed"])
				var sway_m: float = float(wm["sway_amp"])
				var curl_x: float = sin(_sim_t * 0.68 + p_seed_m) * sway_m * mt
				var curl_z: float = cos(_sim_t * 0.54 + p_seed_m * 0.7) * sway_m * 0.55 * mt
				var pos_m: Vector3 = orig_m + Vector3(float(wm["drift_x"]) * mt + curl_x, mt * float(wm["rise_h"]), float(wm["drift_z"]) * mt + curl_z)
				var msc: float = lerpf(0.82, 1.72, mt)
				var alpha_m: float = sin(mt * PI) * float(wm["opacity"]) * lerpf(0.92, 1.12, charge)
				mm_smk.set_instance_transform(m_idx, _make_oriented_quad_xf(pos_m, _kaiju_look_tgt, Vector2(float(wm["base_w"]) * msc, float(wm["base_h"]) * msc)))
				mm_smk.set_instance_color(m_idx, Color(0.078, 0.066, 0.066, clampf(alpha_m, 0.0, 0.68)))
				mm_smk.set_instance_custom_data(m_idx, Color(float(wm["ember_w"]), p_seed_m, 0.13, 1.0))

	# 10. Ominous low mechanical furnace-bellows thrum on crest
	_colossus_sfx_cd -= dt
	if charge > 0.78 and _colossus_sfx_cd <= 0.0 and _can_play_siege_sfx():
		_colossus_sfx_cd = COLOSSUS_CYCLE_SEC * 1.15
		var sfx: Variant = _m.get("sfx")
		var atten: float = _elevation_db_atten(player_elev, acoustic_zone)
		if sfx.has_method("play_distant_siege_cue"):
			sfx.call("play_distant_siege_cue", "colossus_core_pulse", Vector2.ZERO, {"gain_db": -14.0 + atten, "pitch_mult": _rng.randf_range(0.95, 1.04)})
		else:
			sfx.call("play", "colossus_core_pulse", -14.0 + atten + _get_overlook_swell_01() * 4.2, _rng.randf_range(0.95, 1.04), true)


func _setup_distant_battle_bed() -> void:
	if _m == null or not is_instance_valid(_m):
		return
	var sfx: Variant = _m.get("sfx")
	if sfx == null or not is_instance_valid(sfx) or not sfx.has_method("get_stream"):
		return
	var bed_stream: Variant = sfx.call("get_stream", "siege_battle_bed")
	if not (bed_stream is AudioStream):
		return
	_bed_player = AudioStreamPlayer.new()
	_bed_player.name = "DistantSiegeBattleBedPlayer"
	_bed_player.stream = bed_stream as AudioStream
	var amb_idx: int = AudioServer.get_bus_index("Ambience")
	_bed_player.bus = "Ambience" if amb_idx >= 0 else "Master"
	_bed_player.volume_db = -60.0
	add_child(_bed_player)
	if DisplayServer.get_name() != "headless":
		_bed_player.play()


func _step_distant_battle_bed(dt: float, player_elev: int, acoustic_zone: String) -> void:
	if _bed_player == null or not is_instance_valid(_bed_player):
		return
	var modal_open: bool = _m != null and is_instance_valid(_m) and _m.get("modal_overlay") != null and bool(_m.get("modal_overlay").visible)
	var is_mm_edit: bool = _m != null and is_instance_valid(_m) and bool(_m.get("is_map_maker_mode")) and _m.get("map_maker") != null and bool(_m.get("map_maker").get("is_editing"))
	var target_db: float = -60.0
	if not modal_open and not is_mm_edit:
		var atten: float = _elevation_db_atten(player_elev, acoustic_zone) + _get_overlook_swell_01() * 3.5
		target_db = -14.5 + atten + _act_stage_cur * 1.5
		if DisplayServer.get_name() != "headless" and not _bed_player.playing and _bed_player.stream != null:
			_bed_player.play()
	_bed_db_cur = lerpf(_bed_db_cur, target_db, clampf(dt * 3.0, 0.0, 1.0))
	_bed_player.volume_db = _bed_db_cur


func _trigger_siege_impact_at(u: float, v: float, is_act_transition: bool) -> void:
	_blast_intensity = 1.55 if is_act_transition else _rng.randf_range(0.95, 1.35)
	_blast_pos = _vista_uv_to_world(u, v, -0.14)
	_blast_base_pos = _blast_pos
	_blast_spark_t = 0.0
	var sw_imp: float = _get_overlook_swell_01()
	if _d3 != null and is_instance_valid(_d3) and _d3.has_method("trigger_overlook_micro_tremor"):
		var tremor_amp: float = (0.045 if is_act_transition else 0.028) * lerpf(0.45, 1.25, sw_imp)
		_d3.call("trigger_overlook_micro_tremor", tremor_amp)
	if _can_play_siege_sfx():
		var sfx: Variant = _m.get("sfx")
		var atten: float = _elevation_db_atten(_get_player_elev(), "")
		if sfx.has_method("play_distant_siege_cue"):
			sfx.call("play_distant_siege_cue", "siege_trebuchet_thud", Vector2.ZERO, {"gain_db": -11.5 + atten, "pitch_mult": _rng.randf_range(0.90, 1.06)})
		else:
			sfx.call("play", "siege_trebuchet_thud", -11.5 + atten + sw_imp * 4.2, _rng.randf_range(0.90, 1.06), true)


func _emit_distant_siege_sfx(player_elev: int, acoustic_zone: String) -> void:
	if not _can_play_siege_sfx():
		return
	var sfx: Variant = _m.get("sfx")
	var atten: float = _elevation_db_atten(player_elev, acoustic_zone)
	var sw_em: float = _get_overlook_swell_01()
	_sfx_seq += 1
	var pick: int = _sfx_seq % 4
	var key_em: String = "siege_trebuchet_thud"
	var db_em: float = -12.0
	var p_em: float = _rng.randf_range(0.88, 1.04)
	if pick == 0:
		key_em = "siege_horn_distant"
		db_em = -12.0
		p_em = _rng.randf_range(0.94, 1.06)
	elif pick == 1:
		key_em = "siege_clash_distant"
		db_em = -11.5
		p_em = _rng.randf_range(0.92, 1.08)
	elif pick == 2:
		key_em = "siege_arrow_volley"
		db_em = -13.0
		p_em = _rng.randf_range(0.92, 1.08)
	if sfx.has_method("play_distant_siege_cue"):
		sfx.call("play_distant_siege_cue", key_em, Vector2.ZERO, {"gain_db": db_em + atten, "pitch_mult": p_em})
	else:
		sfx.call("play", key_em, db_em + atten + sw_em * 4.2, p_em, true)


func _can_play_siege_sfx() -> bool:
	if _m == null or not is_instance_valid(_m):
		return false
	if _m.get("modal_overlay") != null and bool(_m.get("modal_overlay").visible):
		return false
	if bool(_m.get("is_map_maker_mode")) and _m.get("map_maker") != null and bool(_m.get("map_maker").get("is_editing")):
		return false
	var sfx: Variant = _m.get("sfx")
	return sfx != null and is_instance_valid(sfx) and sfx.has_method("play")


func _elevation_db_atten(player_elev: int, acoustic_zone: String) -> float:
	var z_u: String = acoustic_zone.to_upper()
	if z_u == "WET_CISTERN" or z_u == "TIGHT_GROTTO" or player_elev <= 0:
		return -9.0
	if player_elev <= 1:
		return -6.5
	if player_elev == 2:
		return -4.0
	if player_elev == 3:
		return -1.8
	return 0.0


func _get_overlook_swell_01() -> float:
	if _m != null and is_instance_valid(_m):
		var liv: Variant = _m.get("living")
		if liv != null and (liv as Object).has_method("get_overlook_swell"):
			return clampf(float((liv as Object).call("get_overlook_swell")), 0.0, 1.0)
	if _d3 != null and is_instance_valid(_d3):
		return clampf(float(_d3.get("_overlook_lean_01")), 0.0, 1.0)
	return 0.0

func _get_player_elev() -> int:
	if _m == null or not is_instance_valid(_m):
		return 4
	var pe: Variant = _m.get("player_ent")
	if pe is Dictionary:
		var gp: Vector2i = (pe as Dictionary).get("pos", Vector2i(13, 5))
		var elev_d: Variant = _m.get("elevation")
		if elev_d is Dictionary:
			return int((elev_d as Dictionary).get(gp, 4))
	return 4


static func _set_shader_param_if_declared(sm: ShaderMaterial, param_name: String, val: Variant) -> void:
	if sm == null or sm.shader == null:
		return
	var ulist: Array = sm.shader.get_shader_uniform_list()
	for u in ulist:
		if u is Dictionary and str(u.get("name", "")) == param_name:
			var utype: int = int(u.get("type", TYPE_NIL))
			if utype == TYPE_VECTOR2 and val is Vector3:
				var v3 := val as Vector3
				sm.set_shader_parameter(param_name, Vector2(v3.x, v3.z))
			else:
				sm.set_shader_parameter(param_name, val)
			return


func _sync_abyss_reef_and_horizon(anchor_pos: Vector3) -> void:
	if _d3 == null or not is_instance_valid(_d3):
		return
	var reef_world := Vector3(anchor_pos.x, LAVA_SURFACE_Y, anchor_pos.z)
	var deep_haze := Color(0.056, 0.052, 0.060)
	var dm_v: Variant = _d3.get("_mats")
	if dm_v is Dictionary:
		var dm := dm_v as Dictionary
		var abyss_mat := dm.get("abyss") as ShaderMaterial
		if abyss_mat != null:
			_set_shader_param_if_declared(abyss_mat, "titan_reef_pos", reef_world)
			_set_shader_param_if_declared(abyss_mat, "titan_reef_radius", 17.5)
			_set_shader_param_if_declared(abyss_mat, "cavern_fade_start", 38.0)
			_set_shader_param_if_declared(abyss_mat, "cavern_fade_end", 118.0)
			_set_shader_param_if_declared(abyss_mat, "cavern_haze_color", deep_haze)
		for mk in ["_fmat_abyss_cavern_basalt", "_fmat_fp_caldera_dome"]:
			var cav_mat := dm.get(mk) as ShaderMaterial
			if cav_mat != null:
				_set_shader_param_if_declared(cav_mat, "cavern_fade_start", 38.0)
				_set_shader_param_if_declared(cav_mat, "cavern_fade_end", 118.0)
				_set_shader_param_if_declared(cav_mat, "cavern_haze_color", deep_haze)
				_set_shader_param_if_declared(cav_mat, "haze_strength", 0.60)
				_set_shader_param_if_declared(cav_mat, "roof_rock_color", Color(0.022, 0.024, 0.032))
		var smk_mat := dm.get("_fmat_abyss_smoke_strata") as ShaderMaterial
		if smk_mat != null:
			_set_shader_param_if_declared(smk_mat, "outer_fade_start", 76.0)
			_set_shader_param_if_declared(smk_mat, "outer_fade_end", 122.0)
			_set_shader_param_if_declared(smk_mat, "smoke_dark_color", Color(0.072, 0.076, 0.092))
	var vbm_v: Variant = _d3.get("_abyss_vista_banner_mat")
	if vbm_v is ShaderMaterial:
		_set_shader_param_if_declared(vbm_v as ShaderMaterial, "tint", Color(0.80, 0.78, 0.79, 0.94))
