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
const BOULDER_POOL_SIZE: int = 3
const GLINT_POOL_SIZE: int = 20
const IMPACT_SPARK_POOL: int = 16
const EMBER_POOL_SIZE: int = 18
const WELD_SPARK_POOL: int = 20
const BLADE_SPARK_POOL: int = 6
const VENT_PUFF_POOL: int = 12
const WAIST_MIST_POOL: int = 8
const COLOSSUS_CYCLE_SEC: float = 11.5

var _m: Node2D = null
var _d3: Node3D = null
var _arc_cx: float = 50.0
var _arc_cz: float = 32.0
var _act_idx: int = 1
var _act_stage_cur: float = 0.0
var _act_stage_tgt: float = 0.0
var _perf_mode: bool = false
var _reduced_motion: bool = false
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
var _glow_nodes: Array[Dictionary] = []
var _blast_node: MeshInstance3D = null
var _blast_mat: ShaderMaterial = null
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
var _colossus_core_bloom: MeshInstance3D = null
var _colossus_core_mat: ShaderMaterial = null
var _colossus_hotspot: MeshInstance3D = null
var _colossus_hotspot_mat: ShaderMaterial = null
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

	_build_bridge_atmosphere_glows()
	_build_coordinated_arrow_volleys()
	_build_catapult_fireballs()
	_build_steel_clash_glints()
	_build_impact_sparks()
	_build_distant_drifting_embers()
	_build_colossus_operational_fx()
	_setup_distant_battle_bed()
	_sync_visibility()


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
	for vp in _vent_puffs:
		var sm_v: ShaderMaterial = vp.get("mat") as ShaderMaterial
		if sm_v != null:
			sm_v.set_shader_parameter("noise_lut", null)
	for wm in _waist_mist_puffs:
		var sm_w: ShaderMaterial = wm.get("mat") as ShaderMaterial
		if sm_w != null:
			sm_w.set_shader_parameter("noise_lut", null)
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

	# 1. Soft atmospheric bridge battle glows & Great Door furnace pulse
	for g in _glow_nodes:
		var gm: ShaderMaterial = g["mat"] as ShaderMaterial
		var gn: MeshInstance3D = g["node"] as MeshInstance3D
		if gn != null and is_instance_valid(gn):
			gn.visible = not _perf_mode
		if gm != null:
			var base_i: float = float(g["base_int"])
			var act_add: float = float(g["act_boost"]) * _act_stage_cur
			var pulse: float = 0.84 + 0.16 * sin(_sim_t * float(g["pulse_spd"]) + float(g["phase"]))
			gm.set_shader_parameter("intensity", (base_i + act_add) * pulse)

	# 2. Transient siege impact blast bloom right ON the painted bridgehead
	if _blast_node != null and is_instance_valid(_blast_node) and _blast_mat != null:
		_blast_node.visible = show_fx and _blast_intensity > 0.03
		if _blast_node.visible:
			_blast_mat.set_shader_parameter("intensity", _blast_intensity * 1.55)
			var sc: float = lerpf(1.42, 0.78, clampf(_blast_intensity, 0.0, 1.0))
			_blast_node.scale = Vector3(sc, sc * 0.85, 1.0)

	var sf_val: float = clampf(_blast_intensity * 0.72, 0.0, 1.0) if show_fx else 0.0
	if absf(sf_val - _last_siege_flash) > 0.005 and _d3 != null and is_instance_valid(_d3):
		var dm_v: Variant = _d3.get("_mats")
		if dm_v is Dictionary:
			var dm: Dictionary = dm_v as Dictionary
			for mk in ["_fmat_fp_caldera_dome", "_fmat_abyss_cavern_basalt"]:
				var sm_f: ShaderMaterial = dm.get(mk) as ShaderMaterial
				if sm_f != null:
					sm_f.set_shader_parameter("siege_flash", sf_val)
			_last_siege_flash = sf_val

	# 3. Tight bridge-hugging fire-arrow salvos with STONE-PILLAR OCCLUSION!
	#    Arrows vanish behind the painted stone piers (u in [0.408..0.448] & [0.622..0.658])
	#    and emerge cleanly into the open archways right over the painted soldiers!
	for ar in _arrows:
		var nd: MeshInstance3D = ar["node"] as MeshInstance3D
		if nd == null or not is_instance_valid(nd):
			continue
		if not show_fx:
			nd.visible = false
			continue
		var spd: float = float(ar["speed"]) * (1.0 + 0.22 * _act_stage_cur)
		var t: float = fposmod(_sim_t * spd + float(ar["phase"]), 1.0)
		var win: float = float(ar["window"])
		if t > win:
			nd.visible = false
			continue
		var k: float = t / win
		var u_cur: float = lerpf(float(ar["u0"]), float(ar["u1"]), k)
		if _is_behind_vista_pillar(u_cur):
			nd.visible = false
			continue
		var v_base: float = _bridge_deck_v(u_cur) - 0.005
		var pos: Vector3 = _vista_uv_to_world(u_cur, v_base, 0.0)
		pos.y += float(ar["peak_y"]) * 4.0 * k * (1.0 - k)

		var k_next: float = minf(1.0, k + 0.025)
		var u_next: float = lerpf(float(ar["u0"]), float(ar["u1"]), k_next)
		var pos_next: Vector3 = _vista_uv_to_world(u_next, _bridge_deck_v(u_next) - 0.005, 0.0)
		pos_next.y += float(ar["peak_y"]) * 4.0 * k_next * (1.0 - k_next)
		nd.visible = true
		if pos.distance_squared_to(pos_next) > 0.0001:
			nd.look_at_from_position(pos, pos_next, Vector3.UP)
		else:
			nd.position = pos

	# 4. Catapult fireballs arcing tightly onto the painted bridge deck & Great Doors
	for bd in _boulders:
		var bnd: MeshInstance3D = bd["node"] as MeshInstance3D
		if bnd == null or not is_instance_valid(bnd):
			continue
		if not show_fx:
			bnd.visible = false
			continue
		var spd_b: float = float(bd["speed"]) * (1.0 + 0.35 * _act_stage_cur)
		var prev_t: float = float(bd["prev_t"])
		var cur_t: float = fposmod(_sim_t * spd_b + float(bd["phase"]), 1.0)
		bd["prev_t"] = cur_t
		var win_b: float = float(bd["window"])
		if prev_t <= win_b and cur_t > win_b and (cur_t - prev_t) < 0.25:
			_trigger_siege_impact_at(float(bd["u1"]), _bridge_deck_v(float(bd["u1"])) - 0.008, false)
		if cur_t > win_b:
			bnd.visible = false
			continue
		var kb: float = cur_t / win_b
		var ub: float = lerpf(float(bd["u0"]), float(bd["u1"]), kb)
		if _is_behind_vista_pillar(ub):
			bnd.visible = false
			continue
		var bpos: Vector3 = _vista_uv_to_world(ub, _bridge_deck_v(ub) - 0.008, -0.10)
		bpos.y += float(bd["peak_y"]) * 4.0 * kb * (1.0 - kb)
		bnd.visible = true
		bnd.position = bpos
		var bsc: float = 0.88 + 0.24 * sin(_sim_t * 18.0 + float(bd["phase"]) * 10.0)
		bnd.scale = Vector3(bsc, bsc, bsc)

	# 5. Rising impact spark shower directly off the painted bridge stones
	for sp in _impact_sparks:
		var snd: MeshInstance3D = sp["node"] as MeshInstance3D
		if snd == null or not is_instance_valid(snd):
			continue
		if not show_fx or _blast_spark_t > 1.15:
			snd.visible = false
			continue
		var ks: float = _blast_spark_t / 1.15
		var vel: Vector3 = sp["vel"] as Vector3
		var spos: Vector3 = _blast_pos + vel * _blast_spark_t + Vector3(0.0, -8.4 * _blast_spark_t * _blast_spark_t, 0.0)
		snd.visible = true
		snd.position = spos
		var sc_s: float = maxf(0.05, 1.0 - ks)
		snd.scale = Vector3(sc_s, sc_s * 1.4, sc_s)

	# 6. Pinpoint steel-on-steel clash glints twinkling right on the painted soldier ranks
	for gl in _glints:
		var gnd: MeshInstance3D = gl["node"] as MeshInstance3D
		if gnd == null or not is_instance_valid(gnd):
			continue
		if not show_fx:
			gnd.visible = false
			continue
		var gt: float = fposmod(_sim_t * float(gl["speed"]) + float(gl["phase"]), 1.0)
		if gt < 0.10:
			var gk: float = sin((gt / 0.10) * PI)
			gnd.visible = true
			var gs: float = (0.45 + 0.90 * gk) * (1.0 + 0.25 * _act_stage_cur)
			gnd.scale = Vector3(gs, gs, gs)
		else:
			gnd.visible = false

	# 7. Glowing embers dripping directly off the painted bridge arches
	for em in _embers:
		var end_n: MeshInstance3D = em["node"] as MeshInstance3D
		if end_n == null or not is_instance_valid(end_n):
			continue
		if not show_fx:
			end_n.visible = false
			continue
		var t_e: float = fposmod(_sim_t * float(em["speed"]) + float(em["phase"]), 1.0)
		var p_base: Vector3 = em["origin"] as Vector3
		var drift_x: float = sin(_sim_t * 0.9 + float(em["phase"]) * 6.0) * 0.85
		end_n.visible = true
		end_n.position = Vector3(p_base.x + drift_x, p_base.y - t_e * float(em["drop_y"]), p_base.z)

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
	for g in _glow_nodes:
		var gn: MeshInstance3D = g["node"] as MeshInstance3D
		if gn != null and is_instance_valid(gn):
			gn.visible = not _perf_mode
	if _colossus_core_bloom != null and is_instance_valid(_colossus_core_bloom):
		_colossus_core_bloom.visible = not _perf_mode
	if _colossus_hotspot != null and is_instance_valid(_colossus_hotspot):
		_colossus_hotspot.visible = not _perf_mode
	for vf in _colossus_visor_flares:
		var vnd: MeshInstance3D = vf["node"] as MeshInstance3D
		if vnd != null and is_instance_valid(vnd):
			vnd.visible = not _perf_mode
	if _colossus_core_light != null and is_instance_valid(_colossus_core_light):
		_colossus_core_light.visible = not _perf_mode
	var show_fx: bool = (not _perf_mode) and (not _reduced_motion)
	if _colossus_weld_light != null and is_instance_valid(_colossus_weld_light):
		_colossus_weld_light.visible = show_fx
	if not show_fx:
		for bs in _blade_sparks:
			var bsn: MeshInstance3D = bs["node"] as MeshInstance3D
			if bsn != null and is_instance_valid(bsn):
				bsn.visible = false
		for wa in _weld_arcs:
			var wan: MeshInstance3D = wa["node"] as MeshInstance3D
			if wan != null and is_instance_valid(wan):
				wan.visible = false
		for ws in _weld_sparks:
			var wsn: MeshInstance3D = ws["node"] as MeshInstance3D
			if wsn != null and is_instance_valid(wsn):
				wsn.visible = false
		for vp in _vent_puffs:
			var vpn: MeshInstance3D = vp["node"] as MeshInstance3D
			if vpn != null and is_instance_valid(vpn):
				vpn.visible = false
		for wm in _waist_mist_puffs:
			var wmn: MeshInstance3D = wm["node"] as MeshInstance3D
			if wmn != null and is_instance_valid(wmn):
				wmn.visible = false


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
	if _glow_shader == null:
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
		var qm := QuadMesh.new()
		qm.size = Vector2(float(sp[2]), float(sp[3]))
		var sm := ShaderMaterial.new()
		sm.shader = _glow_shader
		sm.set_shader_parameter("glow_color", sp[4] as Color)
		sm.set_shader_parameter("intensity", float(sp[5]))
		sm.set_shader_parameter("phase_seed", float(idx) * 2.17)
		sm.set_shader_parameter("flicker_speed", float(sp[7]))

		var mi := MeshInstance3D.new()
		mi.name = "VistaSiegeGlow_%d" % idx
		mi.mesh = qm
		mi.material_override = sm
		var pos: Vector3 = _vista_uv_to_world(u, v, -0.05)
		mi.look_at_from_position(pos, Vector3(_arc_cx, pos.y, _arc_cz), Vector3.UP)
		mi.rotate_object_local(Vector3.UP, PI)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 2
		mi.extra_cull_margin = 8.0
		add_child(mi)
		_glow_nodes.append({
			"node": mi,
			"mat": sm,
			"base_int": float(sp[5]),
			"act_boost": float(sp[6]),
			"pulse_spd": float(sp[7]),
			"phase": float(idx) * 1.9,
		})

	var bqm := QuadMesh.new()
	bqm.size = Vector2(15.0, 11.0)
	_blast_mat = ShaderMaterial.new()
	_blast_mat.shader = _glow_shader
	_blast_mat.set_shader_parameter("glow_color", Color(1.0, 0.66, 0.24))
	_blast_mat.set_shader_parameter("intensity", 0.0)
	_blast_mat.set_shader_parameter("phase_seed", 9.1)
	_blast_mat.set_shader_parameter("flicker_speed", 9.5)
	_blast_node = MeshInstance3D.new()
	_blast_node.name = "VistaSiegeBlastBloom"
	_blast_node.mesh = bqm
	_blast_node.material_override = _blast_mat
	var bpos: Vector3 = _vista_uv_to_world(0.545, _bridge_deck_v(0.545) - 0.010, -0.12)
	_blast_node.look_at_from_position(bpos, Vector3(_arc_cx, bpos.y, _arc_cz), Vector3.UP)
	_blast_node.rotate_object_local(Vector3.UP, PI)
	_blast_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_blast_node.layers = 2
	_blast_node.visible = false
	add_child(_blast_node)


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

	for i in range(ARROW_POOL_SIZE):
		var wave_idx: int = i / 8  # 5 distinct volleys of 8 arrows
		var is_royal: bool = (wave_idx == 0 or wave_idx == 1 or (wave_idx == 4 and (i % 2 == 0)))
		var mi := MeshInstance3D.new()
		mi.name = "VistaFireArrow_%d" % i
		mi.mesh = amesh
		mi.material_override = royal_mat if is_royal else sev_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 2
		mi.visible = false
		add_child(mi)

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
			"node": mi,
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

	var specs: Array = [
		[0.29, 0.560, 6.2, 0.145, 0.18],
		[0.73, 0.490, 5.6, 0.125, 0.52],
		[0.46, 0.578, 5.2, 0.135, 0.82],
	]
	for i in range(mini(BOULDER_POOL_SIZE, specs.size())):
		var sp: Array = specs[i] as Array
		var mi := MeshInstance3D.new()
		mi.name = "VistaSiegeFireball_%d" % i
		mi.mesh = sph
		mi.material_override = bmat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 2
		mi.visible = false
		add_child(mi)
		_boulders.append({
			"node": mi,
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
		var mi := MeshInstance3D.new()
		mi.name = "VistaClashGlint_%d" % i
		mi.mesh = gmesh
		mi.material_override = gmat
		mi.position = _vista_uv_to_world(u_g, v_g, -0.08)
		mi.rotation = Vector3(0.7, 0.7, 0.7)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 2
		mi.visible = false
		add_child(mi)
		_glints.append({
			"node": mi,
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
	for i in range(IMPACT_SPARK_POOL):
		var mi := MeshInstance3D.new()
		mi.name = "VistaImpactSpark_%d" % i
		mi.mesh = smesh
		mi.material_override = smat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 2
		mi.visible = false
		add_child(mi)
		var ang: float = (float(i) / float(IMPACT_SPARK_POOL)) * TAU + _rng.randf_range(-0.2, 0.2)
		var spd: float = _rng.randf_range(2.8, 7.2)
		_impact_sparks.append({
			"node": mi,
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

	for i in range(EMBER_POOL_SIZE):
		var u_e: float = _rng.randf_range(0.455, 0.615) if (i % 3 != 0) else (_rng.randf_range(0.29, 0.40) if (i % 2 == 0) else _rng.randf_range(0.665, 0.745))
		var origin: Vector3 = _vista_uv_to_world(u_e, _bridge_deck_v(u_e) + 0.008, -0.06)
		var mi := MeshInstance3D.new()
		mi.name = "VistaBridgeEmber_%d" % i
		mi.mesh = emesh
		mi.material_override = em_mat
		mi.position = origin
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 2
		mi.visible = false
		add_child(mi)
		_embers.append({
			"node": mi,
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
uniform vec3 smoke_dark : source_color = vec3(0.042, 0.040, 0.046);
uniform vec3 smoke_ember : source_color = vec3(0.68, 0.18, 0.03);
uniform float ember_weight : hint_range(0.0, 1.0) = 0.25;
uniform float opacity : hint_range(0.0, 0.85) = 0.48;
uniform float phase_seed = 0.0;
uniform float scroll_speed = 0.16;

void fragment() {
	vec2 p = UV * 2.0 - vec2(1.0);
	float r = length(p);
	float radial = smoothstep(1.0, 0.20, r);
	vec2 uv_a = UV * 1.15 + vec2(phase_seed * 0.37, TIME * scroll_speed);
	vec2 uv_b = UV * 2.10 + vec2(-TIME * scroll_speed * 0.45 + phase_seed * 0.61, TIME * scroll_speed * 1.35);
	float n1 = use_noise_lut ? texture(noise_lut, uv_a).r : (0.55 + 0.35 * sin(p.x * 3.1 + TIME + phase_seed));
	float n2 = use_noise_lut ? texture(noise_lut, uv_b).g : (0.55 + 0.35 * cos(p.y * 3.4 - TIME * 1.2 + phase_seed));
	float billow = smoothstep(0.22, 0.88, n1 * 0.62 + n2 * 0.38);
	float a = clamp(radial * radial * billow * opacity, 0.0, 0.78);
	// Warm magma/chimney rim glow kisses the lower belly; thick upper core stays brooding charcoal soot!
	float belly = smoothstep(0.18, 0.92, UV.y) * (1.0 - billow * 0.35);
	vec3 col = mix(smoke_dark, smoke_ember, clamp(belly * ember_weight, 0.0, 0.68));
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
	var noise_lut: Texture2D = _get_shared_noise_lut()

	# Slot 0: Truly dark blackened medieval wrought iron (ALBEDO ~0.04..0.09, rough >= 0.72, metal <= 0.42) + matte black basalt
	var iron_tint: Color = Color(0.46, 0.44, 0.43) if albedo_tex != null else Color(0.065, 0.062, 0.064)
	_kaiju_iron_mat = _make_kaiju_slot_shader_mat(0, iron_tint, 0.72, 0.92, albedo_tex, normal_tex, orm_tex, null, noise_lut, lava_y_val)

	# Slot 1: Heavily soot-tarnished dark oxidized antique bronze (horn bands, studs, internal gears)
	var brass_tint: Color = Color(0.56, 0.46, 0.34) if albedo_tex != null else Color(0.18, 0.13, 0.07)
	_kaiju_brass_mat = _make_kaiju_slot_shader_mat(1, brass_tint, 0.58, 0.88, albedo_tex, normal_tex, orm_tex, null, noise_lut, lava_y_val)

	# Slot 2: Brooding cracked-coal molten furnace bed behind chest bars, razor crimson visor eyes & hairline fuller!
	var arcane_tint: Color = Color(0.45, 0.42, 0.40) if albedo_tex != null else Color(0.06, 0.04, 0.04)
	_kaiju_arcane_mat = _make_kaiju_slot_shader_mat(2, arcane_tint, 0.78, 0.34, albedo_tex, normal_tex, orm_tex, emit_tex, noise_lut, lava_y_val)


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

	if _glow_shader != null:
		# 3. Brooding molten-crimson inner furnace glow tucked BEHIND the vertical cast-iron chest bars!
		var cqm := QuadMesh.new()
		cqm.size = Vector2(3.6, 4.0)
		_colossus_core_mat = ShaderMaterial.new()
		_colossus_core_mat.shader = _glow_shader
		_colossus_core_mat.set_shader_parameter("glow_color", Color(0.95, 0.20, 0.02))
		_colossus_core_mat.set_shader_parameter("intensity", 0.30)
		_colossus_core_mat.set_shader_parameter("phase_seed", 3.7)
		_colossus_core_mat.set_shader_parameter("flicker_speed", 3.8)
		_colossus_core_bloom = MeshInstance3D.new()
		_colossus_core_bloom.name = "ColossusLiveCoreBloom"
		_colossus_core_bloom.mesh = cqm
		_colossus_core_bloom.material_override = _colossus_core_mat
		_orient_quad(_colossus_core_bloom, core_pos)
		_colossus_core_bloom.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_colossus_core_bloom.layers = 2
		add_child(_colossus_core_bloom)

		# Inner smoldering forge-gold furnace core tucked behind the iron bars
		var hqm := QuadMesh.new()
		hqm.size = Vector2(1.8, 2.0)
		_colossus_hotspot_mat = ShaderMaterial.new()
		_colossus_hotspot_mat.shader = _glow_shader
		_colossus_hotspot_mat.set_shader_parameter("glow_color", Color(1.0, 0.42, 0.05))
		_colossus_hotspot_mat.set_shader_parameter("intensity", 0.26)
		_colossus_hotspot_mat.set_shader_parameter("phase_seed", 1.2)
		_colossus_hotspot_mat.set_shader_parameter("flicker_speed", 6.2)
		_colossus_hotspot = MeshInstance3D.new()
		_colossus_hotspot.name = "ColossusCoreHotspot"
		_colossus_hotspot.mesh = hqm
		_colossus_hotspot.material_override = _colossus_hotspot_mat
		_orient_quad(_colossus_hotspot, core_pos + _kaiju_fwd * 0.06)
		_colossus_hotspot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_colossus_hotspot.layers = 2
		add_child(_colossus_hotspot)

		# 4. Razor-narrow recessed crimson-ember visor eye glints at FX_EyeL & FX_EyeR
		var eye_specs: Array = [
			["FX_EyeL", "L", eye_l_pos, Vector3(0.46, 17.5, 3.3)],
			["FX_EyeR", "R", eye_r_pos, Vector3(-0.46, 17.5, 3.3)],
		]
		for ei in range(eye_specs.size()):
			var esp: Array = eye_specs[ei] as Array
			var eqm := QuadMesh.new()
			eqm.size = Vector2(0.72, 0.28)
			var emat := ShaderMaterial.new()
			emat.shader = _glow_shader
			emat.set_shader_parameter("glow_color", Color(1.0, 0.22, 0.03))
			emat.set_shader_parameter("intensity", 0.32)
			emat.set_shader_parameter("phase_seed", 1.5 + float(ei) * 1.8)
			emat.set_shader_parameter("flicker_speed", 4.6)
			var emi := MeshInstance3D.new()
			emi.name = "ColossusVisorFlare_%s" % str(esp[1])
			emi.mesh = eqm
			emi.material_override = emat
			_orient_quad(emi, esp[2] as Vector3)
			emi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			emi.layers = 2
			add_child(emi)
			_colossus_visor_flares.append({
				"node": emi,
				"mat": emat,
				"marker": str(esp[0]),
				"fallback": esp[3] as Vector3,
			})

		# 5. Subtle warm amber blacksmith forge-ember glints on the hoisted unfinished pauldron (FX_Weld_0..2, ZERO cyan laser!)
		for wi in range(weld_count):
			var w_key: String = "FX_Weld_%d" % wi
			var w_pos: Vector3 = _marker_local_pos(w_key, weld_defaults[wi]) + _kaiju_fwd * 0.16
			var wqm := QuadMesh.new()
			wqm.size = Vector2(1.45, 1.45)
			var wmat := ShaderMaterial.new()
			wmat.shader = _glow_shader
			wmat.set_shader_parameter("glow_color", Color(1.0, 0.56, 0.14))
			wmat.set_shader_parameter("intensity", 0.0)
			wmat.set_shader_parameter("phase_seed", 5.2 + float(wi) * 3.1)
			wmat.set_shader_parameter("flicker_speed", 11.5)
			var wmi := MeshInstance3D.new()
			wmi.name = "ColossusWeldArc_%d" % wi
			wmi.mesh = wqm
			wmi.material_override = wmat
			_orient_quad(wmi, w_pos)
			wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wmi.layers = 2
			add_child(wmi)
			_weld_arcs.append({
				"node": wmi,
				"mat": wmat,
				"marker": w_key,
				"fallback": weld_defaults[wi],
				"pos": w_pos,
				"speed": 0.34 + float(wi) * 0.09,
				"phase": float(wi) * 0.31,
			})

	# 6. Billowing dark volcanic ash-smoke rising from dorsal chimney flues (FX_StackL & FX_StackR — charcoal smoke, NOT orange balloons!)
	var smoke_sh: Shader = _get_dark_smoke_shader()
	for vi in range(VENT_PUFF_POOL):
		var is_left: bool = (vi % 2 == 0)
		var s_key: String = "FX_StackL" if is_left else "FX_StackR"
		var s_fb: Vector3 = Vector3(3.2, 19.6, -2.8) if is_left else Vector3(-3.2, 19.6, -2.8)
		var orig_v: Vector3 = stack_l_pos if is_left else stack_r_pos
		var vqm := QuadMesh.new()
		vqm.size = Vector2(3.6, 3.8)
		var vmat := ShaderMaterial.new()
		vmat.shader = smoke_sh
		vmat.set_shader_parameter("smoke_dark", Color(0.082, 0.078, 0.086))
		vmat.set_shader_parameter("smoke_ember", Color(0.62, 0.17, 0.03))
		vmat.set_shader_parameter("ember_weight", 0.36)
		vmat.set_shader_parameter("opacity", 0.0)
		vmat.set_shader_parameter("phase_seed", float(vi) * 1.73)
		vmat.set_shader_parameter("scroll_speed", 0.18)
		if noise_lut != null:
			vmat.set_shader_parameter("noise_lut", noise_lut)
			vmat.set_shader_parameter("use_noise_lut", true)
		var vmi := MeshInstance3D.new()
		vmi.name = "ColossusVentPlume_%d" % vi
		vmi.mesh = vqm
		vmi.material_override = vmat
		_orient_quad(vmi, orig_v)
		vmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vmi.layers = 2
		add_child(vmi)
		_vent_puffs.append({
			"node": vmi,
			"mat": vmat,
			"marker": s_key,
			"fallback": s_fb,
			"drift_x": _rng.randf_range(2.2, 4.8),
			"drift_z": _rng.randf_range(-2.6, -0.8),
			"rise_h": _rng.randf_range(10.5, 14.5),
			"phase": float(vi) / float(VENT_PUFF_POOL),
		})

	# 7. Low caldera heat-smoke curling right at the Y = -18.5 lava waterline around his thighs, sword & rock!
	for mi_i in range(WAIST_MIST_POOL):
		var mqm := QuadMesh.new()
		mqm.size = Vector2(7.2, 3.8)
		var mmat := ShaderMaterial.new()
		mmat.shader = smoke_sh
		mmat.set_shader_parameter("smoke_dark", Color(0.092, 0.076, 0.072))
		mmat.set_shader_parameter("smoke_ember", Color(0.95, 0.28, 0.04))
		mmat.set_shader_parameter("ember_weight", 0.64)
		mmat.set_shader_parameter("opacity", 0.0)
		mmat.set_shader_parameter("phase_seed", 12.4 + float(mi_i) * 2.13)
		mmat.set_shader_parameter("scroll_speed", 0.12)
		if noise_lut != null:
			mmat.set_shader_parameter("noise_lut", noise_lut)
			mmat.set_shader_parameter("use_noise_lut", true)
		var mmi := MeshInstance3D.new()
		mmi.name = "ColossusWaistHeatSmoke_%d" % mi_i
		mmi.mesh = mqm
		mmi.material_override = mmat
		var ang_m: float = (float(mi_i) / float(WAIST_MIST_POOL)) * TAU
		var rad_m: float = _rng.randf_range(3.8, 12.5)
		var base_m := Vector3(anchor_pos.x + cos(ang_m) * rad_m, LAVA_SURFACE_Y + _rng.randf_range(0.15, 1.15), anchor_pos.z + sin(ang_m) * rad_m * 0.55 + 2.8)
		_orient_quad(mmi, base_m)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.layers = 2
		add_child(mmi)
		_waist_mist_puffs.append({
			"node": mmi,
			"mat": mmat,
			"origin": base_m,
			"drift_x": _rng.randf_range(-1.8, 2.6),
			"rise_h": _rng.randf_range(2.4, 4.4),
			"speed": _rng.randf_range(0.18, 0.30),
			"phase": float(mi_i) / float(WAIST_MIST_POOL),
		})

	# 8. 2 Layer-2-ONLY Unshadowed Dark-Fantasy OmniLight3Ds (nestled tightly in chest furnace & suspended pauldron!)
	_colossus_core_light = OmniLight3D.new()
	_colossus_core_light.name = "ColossusArcaneOmni"
	_colossus_core_light.position = core_pos + _kaiju_fwd * 1.4
	_colossus_core_light.light_color = Color(1.0, 0.26, 0.03)
	_colossus_core_light.light_energy = 2.8
	_colossus_core_light.omni_range = 18.0
	_colossus_core_light.omni_attenuation = 1.65
	_colossus_core_light.shadow_enabled = false
	_colossus_core_light.light_cull_mask = 2
	add_child(_colossus_core_light)

	var weld_light_pos: Vector3 = (_weld_arcs[1]["pos"] as Vector3) if _weld_arcs.size() >= 2 else (_marker_local_pos("FX_Weld_0", weld_defaults[0]))
	_colossus_weld_light = OmniLight3D.new()
	_colossus_weld_light.name = "ColossusWeldOmni"
	_colossus_weld_light.position = weld_light_pos + _kaiju_fwd * 1.8
	_colossus_weld_light.light_color = Color(1.0, 0.52, 0.14)
	_colossus_weld_light.light_energy = 0.0
	_colossus_weld_light.omni_range = 14.0
	_colossus_weld_light.omni_attenuation = 1.55
	_colossus_weld_light.shadow_enabled = false
	_colossus_weld_light.light_cull_mask = 2
	add_child(_colossus_weld_light)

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
	for bsi in range(BLADE_SPARK_POOL):
		var bsmi := MeshInstance3D.new()
		bsmi.name = "ColossusBladeSpark_%d" % bsi
		bsmi.mesh = bsp_mesh
		bsmi.material_override = _blade_spark_mat
		bsmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bsmi.layers = 2
		bsmi.visible = false
		add_child(bsmi)
		_blade_sparks.append({
			"node": bsmi,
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
	for si in range(WELD_SPARK_POOL):
		var smi := MeshInstance3D.new()
		smi.name = "ColossusWeldSpark_%d" % si
		smi.mesh = wsp_mesh
		smi.material_override = wsp_mat
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smi.layers = 2
		smi.visible = false
		add_child(smi)
		var arc_idx: int = si % maxi(1, _weld_arcs.size())
		_weld_sparks.append({
			"node": smi,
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
			_kaiju_upper_torso.rotation = _kaiju_torso_base_rot + Vector3(sin(cyc * TAU) * 0.014, swivel_y, 0.0)

		var gear_speed_mult: float = lerpf(1.0, 1.35, charge)
		_gyro_outer_ang = fposmod(_gyro_outer_ang + dt * 0.38 * gear_speed_mult, TAU)
		_gyro_inner_ang = fposmod(_gyro_inner_ang - dt * 0.62 * gear_speed_mult, TAU)

		if _kaiju_gyro_outer != null and is_instance_valid(_kaiju_gyro_outer):
			_kaiju_gyro_outer.basis = Basis(_kaiju_gyro_outer_axis, _gyro_outer_ang) * _kaiju_gyro_outer_base_basis
		if _kaiju_gyro_inner != null and is_instance_valid(_kaiju_gyro_inner):
			_kaiju_gyro_inner.basis = Basis(_kaiju_gyro_inner_axis, _gyro_inner_ang) * _kaiju_gyro_inner_base_basis

	# 3. Track recessed molten-crimson furnace glow BEHIND the vertical iron bars + tightly nestled chest OmniLight
	var core_pos: Vector3 = _marker_local_pos("FX_Core", Vector3(0.0, 11.45, 1.55)) + _kaiju_fwd * 0.25
	if _colossus_core_bloom != null and is_instance_valid(_colossus_core_bloom):
		_colossus_core_bloom.visible = not _perf_mode
		if _colossus_core_bloom.visible:
			_orient_quad(_colossus_core_bloom, core_pos)
			var cs: float = lerpf(0.92, 1.12, charge)
			_colossus_core_bloom.scale = Vector3(cs, cs, 1.0)
	if _colossus_core_mat != null:
		_colossus_core_mat.set_shader_parameter("glow_color", furnace_col)
		_colossus_core_mat.set_shader_parameter("intensity", lerpf(0.24, 0.44, eff_charge))

	if _colossus_hotspot != null and is_instance_valid(_colossus_hotspot):
		_colossus_hotspot.visible = not _perf_mode
		if _colossus_hotspot.visible:
			_orient_quad(_colossus_hotspot, core_pos + _kaiju_fwd * 0.06)
			var hs: float = lerpf(0.88, 1.10, charge)
			_colossus_hotspot.scale = Vector3(hs, hs, 1.0)
	if _colossus_hotspot_mat != null:
		var hot_col: Color = furnace_col.lerp(Color(1.0, 0.44, 0.06), 0.35 + 0.25 * charge)
		_colossus_hotspot_mat.set_shader_parameter("glow_color", hot_col)
		_colossus_hotspot_mat.set_shader_parameter("intensity", lerpf(0.20, 0.36, charge))

	if _colossus_core_light != null and is_instance_valid(_colossus_core_light):
		_colossus_core_light.visible = not _perf_mode
		_colossus_core_light.position = core_pos + _kaiju_fwd * 1.4
		_colossus_core_light.light_color = Color(1.0, 0.26, 0.03).lerp(Color(1.0, 0.38, 0.06), charge)
		_colossus_core_light.light_energy = lerpf(2.2, 4.2, eff_charge)

	# 4. Track razor-narrow crimson-ember visor eye glints on FX_EyeL & FX_EyeR
	var eye_col: Color = Color(1.0, 0.18, 0.02).lerp(Color(1.0, 0.36, 0.06), charge)
	for vf in _colossus_visor_flares:
		var vmat: ShaderMaterial = vf["mat"] as ShaderMaterial
		var vnd: MeshInstance3D = vf["node"] as MeshInstance3D
		if vnd != null and is_instance_valid(vnd):
			vnd.visible = not _perf_mode
			if vnd.visible:
				var epos: Vector3 = _marker_local_pos(str(vf["marker"]), vf["fallback"] as Vector3) + _kaiju_fwd * 0.18
				_orient_quad(vnd, epos)
		if vmat != null:
			vmat.set_shader_parameter("glow_color", eye_col)
			vmat.set_shader_parameter("intensity", lerpf(0.24, 0.48, charge))

	# 5. Subtle volcanic cinders drifting up off the lava-dipped sword tip (FX_BladeTip)
	var blade_mid_p: Vector3 = _marker_local_pos("FX_BladeMid", Vector3(-11.2, 4.9, 6.4))
	var blade_tip_p: Vector3 = _marker_local_pos("FX_BladeTip", Vector3(-13.8, 0.0, 8.5))
	for bs in _blade_sparks:
		var bsnd: MeshInstance3D = bs["node"] as MeshInstance3D
		if bsnd == null or not is_instance_valid(bsnd):
			continue
		if not show_fx:
			bsnd.visible = false
			continue
		var bt: float = fposmod(_sim_t * float(bs["speed"]) + float(bs["phase"]), 1.0)
		var base_b: Vector3 = blade_mid_p.lerp(blade_tip_p, float(bs["lerp_t"]))
		var sw: float = float(bs["sway"])
		var ph: float = float(bs["phase"]) * TAU
		var rise: float = bt * float(bs["rise_h"])
		bsnd.visible = true
		bsnd.position = base_b + Vector3(sin(_sim_t * 1.8 + ph) * sw, rise, cos(_sim_t * 1.5 + ph) * sw * 0.6)
		var bsc: float = sin(bt * PI) * 0.90
		bsnd.scale = Vector3(bsc, bsc * 1.3, bsc)

	# 6. Warm amber blacksmith forge-sparks & hot-iron glow on the suspended unfinished pauldron (FX_Weld_0..2)
	var arc_active: Array[bool] = []
	var weld_light_e: float = 0.0
	var weld_light_pos: Vector3 = Vector3.ZERO
	var has_weld_light_pos: bool = false
	for wi in range(_weld_arcs.size()):
		var wa: Dictionary = _weld_arcs[wi]
		var wnd: MeshInstance3D = wa["node"] as MeshInstance3D
		var wmat: ShaderMaterial = wa["mat"] as ShaderMaterial
		var wpos: Vector3 = _marker_local_pos(str(wa["marker"]), wa["fallback"] as Vector3) + _kaiju_fwd * 0.16
		wa["pos"] = wpos
		var wt: float = fposmod(_sim_t * float(wa["speed"]) + float(wa["phase"]), 1.0)
		var is_on: bool = show_fx and wt < 0.48
		arc_active.append(is_on)
		if wnd != null and is_instance_valid(wnd):
			wnd.visible = is_on
			if is_on:
				_orient_quad(wnd, wpos)
		if is_on and wmat != null:
			var pulse_w: float = 0.55 + 0.45 * absf(sin(_sim_t * 14.0 + float(wa["phase"]) * 12.0))
			wmat.set_shader_parameter("intensity", 0.48 * pulse_w)
			var cand_e: float = 2.8 * pulse_w
			if cand_e > weld_light_e:
				weld_light_e = cand_e
				weld_light_pos = wpos + _kaiju_fwd * 1.8
				has_weld_light_pos = true

	if _colossus_weld_light != null and is_instance_valid(_colossus_weld_light):
		_colossus_weld_light.visible = show_fx and weld_light_e > 0.1
		_colossus_weld_light.light_energy = weld_light_e
		if has_weld_light_pos:
			_colossus_weld_light.position = weld_light_pos

	# 7. 20 Warm golden-amber blacksmith sparks trickling down off the hoisted pauldron into the lava
	for ws in _weld_sparks:
		var snd: MeshInstance3D = ws["node"] as MeshInstance3D
		if snd == null or not is_instance_valid(snd):
			continue
		var a_i: int = int(ws["arc_idx"])
		var on_a: bool = a_i >= 0 and a_i < arc_active.size() and arc_active[a_i]
		if not on_a:
			snd.visible = false
			continue
		var st_k: float = fposmod(_sim_t * float(ws["speed"]) + float(ws["phase"]), 1.0)
		var orig: Vector3 = (_weld_arcs[a_i]["pos"] as Vector3)
		snd.visible = true
		snd.position = orig + Vector3(float(ws["vx"]) * st_k, -8.5 * st_k * st_k + 0.25 * st_k, float(ws["vz"]) * st_k)

	# 8. Billowing dark volcanic ash-smoke rising continuously from dorsal chimney flues (FX_StackL & FX_StackR)
	for vp in _vent_puffs:
		var pnd: MeshInstance3D = vp["node"] as MeshInstance3D
		var pmat: ShaderMaterial = vp["mat"] as ShaderMaterial
		if pnd == null or not is_instance_valid(pnd):
			continue
		if not show_fx:
			pnd.visible = false
			continue
		var pt: float = fposmod(_sim_t * 0.28 + float(vp["phase"]), 1.0)
		var orig_p: Vector3 = _marker_local_pos(str(vp["marker"]), vp["fallback"] as Vector3)
		var pos_p: Vector3 = orig_p + Vector3(float(vp["drift_x"]) * pt, pt * float(vp["rise_h"]), float(vp["drift_z"]) * pt)
		pnd.visible = true
		_orient_quad(pnd, pos_p)
		var psc: float = lerpf(0.62, 2.35, pt)
		pnd.scale = Vector3(psc, psc, 1.0)
		if pmat != null:
			var fade: float = sin(pt * PI) * lerpf(0.56, 0.76, charge)
			pmat.set_shader_parameter("opacity", fade)
			pmat.set_shader_parameter("ember_weight", lerpf(0.36, 0.04, clampf(pt * 1.6, 0.0, 1.0)))

	# 9. Low curling caldera heat-smoke hugging his lava-submerged waist & basalt ledge at Y = -18.5
	for wm in _waist_mist_puffs:
		var wnd_m: MeshInstance3D = wm["node"] as MeshInstance3D
		var wmat_m: ShaderMaterial = wm["mat"] as ShaderMaterial
		if wnd_m == null or not is_instance_valid(wnd_m):
			continue
		if not show_fx:
			wnd_m.visible = false
			continue
		var mt: float = fposmod(_sim_t * float(wm["speed"]) + float(wm["phase"]), 1.0)
		var orig_m: Vector3 = wm["origin"] as Vector3
		var pos_m: Vector3 = orig_m + Vector3(float(wm["drift_x"]) * mt, mt * float(wm["rise_h"]), 0.0)
		wnd_m.visible = true
		_orient_quad(wnd_m, pos_m)
		var msc: float = lerpf(0.85, 1.65, mt)
		wnd_m.scale = Vector3(msc, msc * 0.80, 1.0)
		if wmat_m != null:
			wmat_m.set_shader_parameter("opacity", sin(mt * PI) * 0.44)

	# 10. Ominous low mechanical furnace-bellows thrum on crest
	_colossus_sfx_cd -= dt
	if charge > 0.78 and _colossus_sfx_cd <= 0.0 and _can_play_siege_sfx():
		_colossus_sfx_cd = COLOSSUS_CYCLE_SEC * 1.15
		var sfx: Variant = _m.get("sfx")
		var atten: float = _elevation_db_atten(player_elev, acoustic_zone)
		sfx.call("play", "colossus_core_pulse", -14.0 + atten, _rng.randf_range(0.95, 1.04), true)


func _setup_distant_battle_bed() -> void:
	if _m == null or not is_instance_valid(_m):
		return
	var sfx: Variant = _m.get("sfx")
	if sfx == null or not is_instance_valid(sfx):
		return
	var streams_v: Variant = sfx.get("_streams")
	if not (streams_v is Dictionary):
		return
	var bed_stream: Variant = (streams_v as Dictionary).get("siege_battle_bed")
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
		var atten: float = _elevation_db_atten(player_elev, acoustic_zone)
		target_db = -14.5 + atten + _act_stage_cur * 1.5
		if DisplayServer.get_name() != "headless" and not _bed_player.playing and _bed_player.stream != null:
			_bed_player.play()
	_bed_db_cur = lerpf(_bed_db_cur, target_db, clampf(dt * 3.0, 0.0, 1.0))
	_bed_player.volume_db = _bed_db_cur


func _trigger_siege_impact_at(u: float, v: float, is_act_transition: bool) -> void:
	_blast_intensity = 1.55 if is_act_transition else _rng.randf_range(0.95, 1.35)
	_blast_pos = _vista_uv_to_world(u, v, -0.14)
	_blast_spark_t = 0.0
	if _blast_node != null and is_instance_valid(_blast_node):
		_blast_node.look_at_from_position(_blast_pos, Vector3(_arc_cx, _blast_pos.y, _arc_cz), Vector3.UP)
		_blast_node.rotate_object_local(Vector3.UP, PI)
	if _can_play_siege_sfx():
		var sfx: Variant = _m.get("sfx")
		var atten: float = _elevation_db_atten(_get_player_elev(), "")
		sfx.call("play", "siege_trebuchet_thud", -11.5 + atten, _rng.randf_range(0.90, 1.06), true)


func _emit_distant_siege_sfx(player_elev: int, acoustic_zone: String) -> void:
	if not _can_play_siege_sfx():
		return
	var sfx: Variant = _m.get("sfx")
	var atten: float = _elevation_db_atten(player_elev, acoustic_zone)
	_sfx_seq += 1
	var pick: int = _sfx_seq % 4
	if pick == 0:
		sfx.call("play", "siege_horn_distant", -12.0 + atten, _rng.randf_range(0.94, 1.06), true)
	elif pick == 1:
		sfx.call("play", "siege_clash_distant", -11.5 + atten, _rng.randf_range(0.92, 1.08), true)
	elif pick == 2:
		sfx.call("play", "siege_arrow_volley", -13.0 + atten, _rng.randf_range(0.92, 1.08), true)
	else:
		sfx.call("play", "siege_trebuchet_thud", -12.0 + atten, _rng.randf_range(0.88, 1.04), true)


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
