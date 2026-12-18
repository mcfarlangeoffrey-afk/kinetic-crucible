class_name FoundryThralls3D
extends Node3D

## Batched 3D presentation module for Ch. V Foundry Campaign 2 ("Living Crucible").
## Budgets: 0 OmniLight3Ds, EXACTLY 1 MeshInstance3D (FoundryKaelDreadRingMI),
## EXACTLY 4 MultiMeshInstance3Ds (FoundryThrallsMM3D, FoundryStockadesMM3D,
## FoundryCraneHooksMM3D, FoundryPourCurtainMM3D).
## All 5 nodes use cast_shadow = OFF, layers = 2, visibility_range_end = 0.0,
## explicit names, tight custom_aabb around visible instances, and visible = false
## when empty or on non-Foundry floors. Zero preload of Main.gd, zero SceneTreeTimers.

const TILE_3D: float = 2.0
const ZERO_BASIS: Basis = Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
const TINY_AABB: AABB = AABB(Vector3.ZERO, Vector3(0.1, 0.1, 0.1))

const MAX_THRALLS: int = 6
const MAX_STOCKADES: int = 2
const MAX_CRANE_HOOKS: int = 3
const MAX_POUR_FX: int = 24

const FX_MODE_POUR: float = 0.0
const FX_MODE_TELEGRAPH: float = 0.33
const FX_MODE_CHAIN: float = 0.66
const FX_MODE_ROOT: float = 1.0

const HOOK_CRADLE_DROP: float = 1.05
const RIDER_GRIP_HEIGHT: float = 1.75

const THRALL_GLB_PATH: String = "res://models/foundry/foundry_thrall.glb"
const STOCKADE_GLB_PATH: String = "res://models/foundry/foundry_stockade.glb"
const CRANE_HOOK_GLB_PATH: String = "res://models/foundry/foundry_crane_hook.glb"
const GROUNDED_PBR_SHADER_PATH: String = "res://shaders/diorama_3d_grounded_pbr.gdshader"

static var _glb_mesh_cache: Dictionary = {}
static var _shared_dread_ring_shader: Shader = null
static var _shared_pour_fx_shader: Shader = null
static var _shared_dread_quad: QuadMesh = null
static var _shared_fx_quad: QuadMesh = null

var _renderer: Node3D = null
var _m: Node2D = null
var _is_foundry: bool = false
var _pools_ready: bool = false
var _map_size_3d: Vector2 = Vector2(96.0, 72.0)

var _dread_ring_mi: MeshInstance3D = null
var _dread_ring_mat: ShaderMaterial = null

var _thralls_mmi: MultiMeshInstance3D = null
var _stockades_mmi: MultiMeshInstance3D = null
var _crane_hooks_mmi: MultiMeshInstance3D = null
var _pour_curtain_mmi: MultiMeshInstance3D = null
var _pour_fx_mat: ShaderMaterial = null

var _thrall_mesh_is_glb: bool = false
var _thrall_mesh_ready: bool = false
var _stockade_mesh_is_glb: bool = false
var _stockade_mesh_ready: bool = false
var _crane_hook_mesh_is_glb: bool = false
var _crane_hook_mesh_ready: bool = false

var _pbr_mat_by_key: Dictionary = {}
var _bound_gi_tex: Texture2D = null
var _stockade_was_freed: Dictionary = {}

# Cached visible counts (accurate even under --headless dummy RenderingServer)
var _thralls_vis: int = 0
var _stockades_vis: int = 0
var _hooks_vis: int = 0
var _pour_vis: int = 0
var _dread_ring_vis: bool = false

# Cached instance transforms for deterministic inspection under --headless
var _thrall_transforms: Array[Transform3D] = []
var _stockade_transforms: Array[Transform3D] = []
var _hook_transforms: Array[Transform3D] = []

# Separated FX queues feeding the shared FoundryPourCurtainMM3D pool (capacity 24)
var _chain_fx_entries: Array[Dictionary] = []
var _pour_fx_entries: Array[Dictionary] = []


func _init() -> void:
	name = "FoundryThralls3D"


func _ready() -> void:
	_ensure_pools()


func _exit_tree() -> void:
	_unbind_gi_textures()
	clear_all()
	_pbr_mat_by_key.clear()
	_dread_ring_mat = null
	_pour_fx_mat = null
	_renderer = null
	_m = null


# ==============================================================================
# Public API (CONTRACT.md Section 3)
# ==============================================================================

func setup(renderer: Node3D, m: Node2D, is_foundry: bool) -> void:
	_ensure_pools()
	clear_all()

	_renderer = renderer
	_m = m
	_is_foundry = is_foundry

	if is_instance_valid(_m):
		var mw_v: Variant = _m.get("map_w")
		var mh_v: Variant = _m.get("map_h")
		var mw: float = float(mw_v) if (mw_v is int or mw_v is float) else 48.0
		var mh: float = float(mh_v) if (mh_v is int or mh_v is float) else 36.0
		_map_size_3d = Vector2(maxf(mw * TILE_3D, 16.0), maxf(mh * TILE_3D, 16.0))
	else:
		_map_size_3d = Vector2(96.0, 72.0)

	if _is_foundry:
		_ensure_all_prop_meshes()
		_refresh_gi_binding(true)
	else:
		_hide_all_nodes()


func clear_all() -> void:
	_unbind_gi_textures()
	_thralls_vis = 0
	_stockades_vis = 0
	_hooks_vis = 0
	_pour_vis = 0
	_dread_ring_vis = false

	_thrall_transforms.clear()
	_stockade_transforms.clear()
	_hook_transforms.clear()
	_chain_fx_entries.clear()
	_pour_fx_entries.clear()

	_stockade_was_freed.clear()

	_hide_all_nodes()


func sync_thralls(thralls: Array, anim_time: float) -> void:
	_ensure_pools()
	if not _is_foundry:
		_thralls_vis = 0
		_thrall_transforms.clear()
		_hide_mmi(_thralls_mmi)
		return

	_ensure_thrall_mesh()
	_refresh_gi_binding(false)

	var mm: MultiMesh = _thralls_mmi.multimesh
	var t_safe: float = anim_time if is_finite(anim_time) else 0.0
	var vis_cnt: int = 0
	var has_bounds: bool = false
	var b_min := Vector3.ZERO
	var b_max := Vector3.ZERO
	_thrall_transforms.clear()

	for raw_t in thralls:
		if vis_cnt >= MAX_THRALLS:
			break
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		if not bool(td.get("active", false)):
			continue
		var wp_v: Variant = td.get("world_3d", Vector3.ZERO)
		if not (wp_v is Vector3):
			continue
		var wp: Vector3 = wp_v as Vector3
		if not wp.is_finite():
			continue

		var yaw_v: Variant = td.get("yaw", 0.0)
		var yaw: float = float(yaw_v) if (yaw_v is float or yaw_v is int) else 0.0
		if not is_finite(yaw):
			yaw = 0.0
		var role: String = str(td.get("role", "shovel")).strip_edges().to_lower()
		var st_str: String = str(td.get("state", "WORK")).strip_edges().to_upper()
		var ph_v: Variant = td.get("phase", 0.0)
		var phase: float = float(ph_v) if (ph_v is float or ph_v is int) else 0.0
		if not is_finite(phase):
			phase = 0.0
		var crouched: bool = bool(td.get("crouched", false))

		var xf: Transform3D = _compute_thrall_xform(wp, yaw, role, st_str, phase, crouched, t_safe)
		mm.set_instance_transform(vis_cnt, xf)
		_thrall_transforms.append(xf)

		var p_min := Vector3(xf.origin.x - 0.65, xf.origin.y - 0.15, xf.origin.z - 0.65)
		var p_max := Vector3(xf.origin.x + 0.65, xf.origin.y + 1.85, xf.origin.z + 0.65)
		if not has_bounds:
			b_min = p_min
			b_max = p_max
			has_bounds = true
		else:
			b_min = b_min.min(p_min)
			b_max = b_max.max(p_max)
		vis_cnt += 1

	for i in range(vis_cnt, MAX_THRALLS):
		mm.set_instance_transform(i, Transform3D(ZERO_BASIS, Vector3.ZERO))

	_thralls_vis = vis_cnt
	mm.visible_instance_count = vis_cnt
	_thralls_mmi.visible = (vis_cnt > 0)
	_thralls_mmi.custom_aabb = _make_valid_aabb(b_min, b_max) if has_bounds else TINY_AABB


func sync_stockades(stockades: Array) -> void:
	_ensure_pools()
	if not _is_foundry:
		_stockades_vis = 0
		_stockade_transforms.clear()
		_hide_mmi(_stockades_mmi)
		return

	_ensure_stockade_mesh()
	_refresh_gi_binding(false)

	var mm: MultiMesh = _stockades_mmi.multimesh
	var vis_cnt: int = 0
	var has_bounds: bool = false
	var b_min := Vector3.ZERO
	var b_max := Vector3.ZERO
	_stockade_transforms.clear()

	var raw_idx: int = -1
	for raw_s in stockades:
		raw_idx += 1
		if vis_cnt >= MAX_STOCKADES:
			break
		if not (raw_s is Dictionary):
			continue
		var sd: Dictionary = raw_s as Dictionary
		var skey: Variant = sd.get("id", raw_idx)
		if not bool(sd.get("active", false)):
			_stockade_was_freed.erase(skey)
			continue
		var wp_v: Variant = sd.get("world_3d", Vector3.ZERO)
		if not (wp_v is Vector3):
			continue
		var wp: Vector3 = wp_v as Vector3
		if not wp.is_finite():
			continue

		var yaw_v: Variant = sd.get("yaw", 0.0)
		var yaw: float = float(yaw_v) if (yaw_v is float or yaw_v is int) else 0.0
		if not is_finite(yaw):
			yaw = 0.0
		var freed: bool = bool(sd.get("freed", false))

		var was_freed: bool = bool(_stockade_was_freed.get(skey, false))
		_stockade_was_freed[skey] = freed
		if freed and not was_freed:
			_emit_stockade_break_sparks(wp)

		var xf: Transform3D
		if freed:
			# Snapped padlock / sheared post leans sharply sideways with base plate seated cleanly
			var tilt_sgn: float = 1.0 if (vis_cnt % 2 == 0) else -1.0
			var rot_b: Basis = (
				Basis(Vector3.UP, yaw + tilt_sgn * 0.24)
				* Basis(Vector3.RIGHT, 0.46)
				* Basis(Vector3.BACK, tilt_sgn * 0.30)
			)
			xf = Transform3D(rot_b.scaled_local(Vector3(1.0, 0.94, 1.0)), wp + Vector3(0.0, -0.07, 0.0))
		else:
			xf = Transform3D(Basis(Vector3.UP, yaw), wp)

		mm.set_instance_transform(vis_cnt, xf)
		_stockade_transforms.append(xf)

		var p_min := Vector3(wp.x - 1.05, wp.y - 0.20, wp.z - 1.05)
		var p_max := Vector3(wp.x + 1.05, wp.y + 1.65, wp.z + 1.05)
		if not has_bounds:
			b_min = p_min
			b_max = p_max
			has_bounds = true
		else:
			b_min = b_min.min(p_min)
			b_max = b_max.max(p_max)
		vis_cnt += 1

	for i in range(vis_cnt, MAX_STOCKADES):
		mm.set_instance_transform(i, Transform3D(ZERO_BASIS, Vector3.ZERO))

	_stockades_vis = vis_cnt
	mm.visible_instance_count = vis_cnt
	_stockades_mmi.visible = (vis_cnt > 0)
	_stockades_mmi.custom_aabb = _make_valid_aabb(b_min, b_max) if has_bounds else TINY_AABB


func sync_crane_hooks(hooks: Array, anim_time: float) -> void:
	_ensure_pools()
	_chain_fx_entries.clear()
	if not _is_foundry:
		_hooks_vis = 0
		_hook_transforms.clear()
		_hide_mmi(_crane_hooks_mmi)
		_flush_pour_curtain_mmi()
		return

	_ensure_crane_hook_mesh()
	_refresh_gi_binding(false)

	var mm: MultiMesh = _crane_hooks_mmi.multimesh
	var t_safe: float = anim_time if is_finite(anim_time) else 0.0
	var t_mod: float = fposmod(t_safe, 1000.0)
	var vis_cnt: int = 0
	var has_bounds: bool = false
	var b_min := Vector3.ZERO
	var b_max := Vector3.ZERO
	_hook_transforms.clear()

	for raw_h in hooks:
		if vis_cnt >= MAX_CRANE_HOOKS:
			break
		if not (raw_h is Dictionary):
			continue
		var hd: Dictionary = raw_h as Dictionary
		if not bool(hd.get("active", false)):
			continue
		var piv_v: Variant = hd.get("pivot_3d", Vector3.ZERO)
		if not (piv_v is Vector3):
			continue
		var pivot_3d: Vector3 = piv_v as Vector3
		if not pivot_3d.is_finite():
			continue

		var sdir_v: Variant = hd.get("swing_dir_xz", Vector3.RIGHT)
		var dir_xz := Vector3(1.0, 0.0, 0.0)
		if sdir_v is Vector3:
			var sv: Vector3 = sdir_v as Vector3
			if sv.is_finite():
				var flat := Vector3(sv.x, 0.0, sv.z)
				if flat.length_squared() > 0.0001:
					dir_xz = flat.normalized()

		var sang_v: Variant = hd.get("swing_angle", 0.0)
		var swing_angle: float = float(sang_v) if (sang_v is float or sang_v is int) else 0.0
		if not is_finite(swing_angle):
			swing_angle = 0.0

		var drop_v: Variant = hd.get("drop_len", 2.8)
		var drop_len: float = float(drop_v) if (drop_v is float or drop_v is int) else 2.8
		if not is_finite(drop_len):
			drop_len = 2.8
		drop_len = clampf(drop_len, 0.0, 24.0)

		var available: bool = bool(hd.get("available", true))
		var riding: bool = bool(hd.get("riding", false))
		var rider_v: Variant = hd.get("rider_3d", Vector3.ZERO)
		var has_rider: bool = riding and (rider_v is Vector3) and (rider_v as Vector3).is_finite()

		var down_dir: Vector3 = Vector3.DOWN
		var chain_len: float = drop_len
		var hook_origin: Vector3 = pivot_3d
		var chain_end: Vector3 = pivot_3d

		if has_rider:
			var rider_pos: Vector3 = rider_v as Vector3
			var grip_pos := Vector3(rider_pos.x, minf(rider_pos.y + RIDER_GRIP_HEIGHT, pivot_3d.y - 0.30), rider_pos.z)
			var to_grip: Vector3 = grip_pos - pivot_3d
			var dist_grip: float = to_grip.length()
			if dist_grip > 0.20:
				down_dir = to_grip / dist_grip
				var grip_xz := Vector3(to_grip.x, 0.0, to_grip.z)
				if grip_xz.length_squared() > 0.0004:
					dir_xz = grip_xz.normalized()
				chain_len = maxf(0.0, dist_grip - HOOK_CRADLE_DROP)
				hook_origin = pivot_3d + down_dir * chain_len
				chain_end = hook_origin + down_dir * 0.06
			else:
				has_rider = false

		if not has_rider:
			var eff_angle: float = swing_angle
			if not riding and absf(swing_angle) < 0.001:
				var sway_amp: float = 0.048 if available else 0.022
				eff_angle = sin(t_safe * 1.45 + float(vis_cnt) * 2.09) * sway_amp
			eff_angle = clampf(eff_angle, -1.35, 1.35)
			down_dir = (Vector3.DOWN * cos(eff_angle) + dir_xz * sin(eff_angle)).normalized()
			var eff_drop: float = drop_len
			if not available and eff_drop > 0.5:
				eff_drop = maxf(0.5, eff_drop - minf(0.45, eff_drop * 0.20))
			chain_len = eff_drop
			hook_origin = pivot_3d + down_dir * chain_len
			chain_end = hook_origin + down_dir * 0.06

		# foundry_crane_hook.glb has origin at top swivel eyelet and hangs along local -Y
		var up_axis: Vector3 = -down_dir
		var right_axis: Vector3 = up_axis.cross(dir_xz)
		if right_axis.length_squared() < 0.0001:
			right_axis = up_axis.cross(Vector3.RIGHT)
		right_axis = right_axis.normalized()
		var fwd_axis: Vector3 = right_axis.cross(up_axis).normalized()
		var hook_basis := Basis(right_axis, up_axis, fwd_axis)
		var hook_xf := Transform3D(hook_basis, hook_origin)

		mm.set_instance_transform(vis_cnt, hook_xf)
		_hook_transforms.append(hook_xf)

		var tip_pos: Vector3 = hook_origin + down_dir * 1.35
		var p_min: Vector3 = pivot_3d.min(hook_origin).min(tip_pos) - Vector3(0.75, 0.75, 0.75)
		var p_max: Vector3 = pivot_3d.max(hook_origin).max(tip_pos) + Vector3(0.75, 0.75, 0.75)
		if not has_bounds:
			b_min = p_min
			b_max = p_max
			has_bounds = true
		else:
			b_min = b_min.min(p_min)
			b_max = b_max.max(p_max)

		# Emit taut swinging grapple chain strip into shared FoundryPourCurtainMM3D (mode 0.66)
		var strip_len: float = pivot_3d.distance_to(chain_end)
		if strip_len > 0.08:
			var chain_xf: Transform3D = _make_axial_ribbon_xform(pivot_3d, chain_end, 0.28 if riding else 0.24)
			var tension: float = 1.0 if riding else (0.55 if available else 0.20)
			var c_pad := Vector3(0.30, 0.30, 0.30)
			_chain_fx_entries.append({
				"xf": chain_xf,
				"custom": Color(FX_MODE_CHAIN, tension, t_mod, strip_len),
				"aabb_min": pivot_3d.min(chain_end) - c_pad,
				"aabb_max": pivot_3d.max(chain_end) + c_pad,
			})

		vis_cnt += 1

	for i in range(vis_cnt, MAX_CRANE_HOOKS):
		mm.set_instance_transform(i, Transform3D(ZERO_BASIS, Vector3.ZERO))

	_hooks_vis = vis_cnt
	mm.visible_instance_count = vis_cnt
	_crane_hooks_mmi.visible = (vis_cnt > 0)
	_crane_hooks_mmi.custom_aabb = _make_valid_aabb(b_min, b_max) if has_bounds else TINY_AABB

	_flush_pour_curtain_mmi()


func sync_pour_fx(telegraphs: Array, pours: Array, roots: Array, anim_time: float) -> void:
	_ensure_pools()
	_pour_fx_entries.clear()
	if not _is_foundry:
		_flush_pour_curtain_mmi()
		return

	var t_safe: float = anim_time if is_finite(anim_time) else 0.0
	var t_mod: float = fposmod(t_safe, 1000.0)
	var flat_rot := Basis(Vector3.RIGHT, -PI * 0.5)

	# 1. Roaring vertical molten-iron pour curtain ribbons (mode 0.0)
	var pour_idx: int = 0
	for raw_p in pours:
		if not (raw_p is Dictionary):
			continue
		var pd: Dictionary = raw_p as Dictionary
		var top_v: Variant = pd.get("top_3d", Vector3.ZERO)
		var bot_v: Variant = pd.get("bottom_3d", Vector3.ZERO)
		if not (top_v is Vector3) or not (bot_v is Vector3):
			continue
		var top_3d: Vector3 = top_v as Vector3
		var bot_3d: Vector3 = bot_v as Vector3
		if not top_3d.is_finite() or not bot_3d.is_finite():
			continue
		if top_3d.distance_squared_to(bot_3d) < 0.04:
			continue

		var prog_v: Variant = pd.get("progress_01", 0.5)
		var prog: float = float(prog_v) if (prog_v is float or prog_v is int) else 0.5
		prog = clampf(prog if is_finite(prog) else 0.5, 0.0, 1.0)
		var env_w: float = smoothstep(0.0, 0.14, prog) * (1.0 - smoothstep(0.84, 1.0, prog))
		var main_w: float = lerpf(0.72, 1.12, env_w)

		var bot_grounded := bot_3d + Vector3(0.0, -0.02, 0.0)
		_append_pour_ribbon_entry(top_3d, bot_grounded, main_w, prog, t_mod, float(pour_idx) * 2.13)

		var offs_v: Variant = pd.get("strip_offsets_3d", [])
		if offs_v is Array:
			var sub_i: int = 1
			for raw_off in offs_v as Array:
				if not (raw_off is Vector3):
					continue
				var off: Vector3 = raw_off as Vector3
				if not off.is_finite() or off.length_squared() < 0.01:
					continue
				# Anchor all fanned ribbons directly at the live tilted spout lip (tiny <=0.09 m XZ jitter),
				# fanning out only at the bottom floor strip so no ribbon ever falls from behind the ladle
				var off_xz := Vector3(off.x, 0.0, off.z)
				var j_xz: Vector3 = off_xz.normalized() * 0.09 if off_xz.length_squared() > 0.0001 else Vector3.ZERO
				var sub_top: Vector3 = top_3d + j_xz
				var sub_bot: Vector3 = bot_grounded + off
				var sub_w: float = lerpf(0.58, 0.92, env_w)
				_append_pour_ribbon_entry(sub_top, sub_bot, sub_w, prog, t_mod, float(pour_idx) * 2.13 + float(sub_i) * 1.47)
				sub_i += 1
		pour_idx += 1

	# 2. Glowing floor pour-telegraph rings (mode 0.33)
	for raw_tg in telegraphs:
		if not (raw_tg is Dictionary):
			continue
		var tgd: Dictionary = raw_tg as Dictionary
		var wp_v: Variant = tgd.get("world_3d", Vector3.ZERO)
		if not (wp_v is Vector3):
			continue
		var wp: Vector3 = wp_v as Vector3
		if not wp.is_finite():
			continue
		var prog_v: Variant = tgd.get("progress_01", 0.5)
		var prog: float = float(prog_v) if (prog_v is float or prog_v is int) else 0.5
		prog = clampf(prog if is_finite(prog) else 0.5, 0.0, 1.0)
		var rad_v: Variant = tgd.get("radius_3d", 1.8)
		var rad: float = float(rad_v) if (rad_v is float or rad_v is int) else 1.8
		rad = clampf(rad if is_finite(rad) else 1.8, 0.35, 6.5)

		var diam: float = rad * 2.0
		var pos := Vector3(wp.x, wp.y + 0.045, wp.z)
		var xf := Transform3D(flat_rot.scaled_local(Vector3(diam, diam, 1.0)), pos)
		var pad := Vector3(rad + 0.15, 0.25, rad + 0.15)
		_pour_fx_entries.append({
			"xf": xf,
			"custom": Color(FX_MODE_TELEGRAPH, prog, t_mod, rad),
			"aabb_min": pos - pad,
			"aabb_max": pos + pad,
		})

	# 3. Glowing slag-encased root crust rings (mode 1.0)
	var root_idx: int = 0
	for raw_r in roots:
		if not (raw_r is Dictionary):
			continue
		var rd: Dictionary = raw_r as Dictionary
		var wp_v: Variant = rd.get("world_3d", Vector3.ZERO)
		if not (wp_v is Vector3):
			continue
		var wp: Vector3 = wp_v as Vector3
		if not wp.is_finite():
			continue
		var prog_v: Variant = rd.get("progress_01", 0.25)
		var prog: float = float(prog_v) if (prog_v is float or prog_v is int) else 0.25
		prog = clampf(prog if is_finite(prog) else 0.25, 0.0, 1.0)

		var rad: float = 0.96
		var diam: float = rad * 2.0
		var pos := Vector3(wp.x, wp.y + 0.055, wp.z)
		var yaw_r: float = float(root_idx) * 1.17
		var xf := Transform3D((Basis(Vector3.UP, yaw_r) * flat_rot).scaled_local(Vector3(diam, diam, 1.0)), pos)
		var pad := Vector3(rad + 0.12, 0.25, rad + 0.12)
		_pour_fx_entries.append({
			"xf": xf,
			"custom": Color(FX_MODE_ROOT, prog, t_mod, float(root_idx) * 1.31),
			"aabb_min": pos - pad,
			"aabb_max": pos + pad,
		})
		root_idx += 1

	_flush_pour_curtain_mmi()


func set_kael_dread_ring(active: bool, world_3d: Vector3, phase2: bool, anim_time: float) -> void:
	_ensure_pools()
	var show: bool = active and _is_foundry and world_3d.is_finite()
	_dread_ring_vis = show
	if not is_instance_valid(_dread_ring_mi):
		return
	if not show:
		_dread_ring_mi.visible = false
		return

	var t_safe: float = anim_time if is_finite(anim_time) else 0.0
	_dread_ring_mi.position = Vector3(world_3d.x, world_3d.y + 0.05, world_3d.z)
	_dread_ring_mi.rotation = Vector3.ZERO
	_dread_ring_mi.visible = true
	if _dread_ring_mat != null:
		_dread_ring_mat.set_shader_parameter("phase2_mix", 1.0 if phase2 else 0.0)
		_dread_ring_mat.set_shader_parameter("anim_time", fposmod(t_safe, 1000.0))


func get_debug_stats() -> Dictionary:
	var mi_cnt: int = 0
	var mmi_cnt: int = 0
	for ch in get_children():
		if is_instance_valid(ch) and ch is MeshInstance3D:
			mi_cnt += 1
		elif is_instance_valid(ch) and ch is MultiMeshInstance3D:
			mmi_cnt += 1
	return {
		"mi_count": mi_cnt,
		"mmi_count": mmi_cnt,
		"thralls_vis": _thralls_vis,
		"stockades_vis": _stockades_vis,
		"hooks_vis": _hooks_vis,
		"pour_vis": _pour_vis,
		"dread_ring_vis": is_instance_valid(_dread_ring_mi) and _dread_ring_mi.visible,
		"active_foundry": _is_foundry,
	}


# ==============================================================================
# Pool Initialization (EXACTLY 1 MI + 4 MMIs, 0 OmniLight3Ds)
# ==============================================================================

func _ensure_pools() -> void:
	if _pools_ready:
		return
	_pools_ready = true

	if _shared_dread_quad == null:
		var dq := QuadMesh.new()
		dq.size = Vector2(2.45, 2.45)
		dq.orientation = PlaneMesh.FACE_Y
		_shared_dread_quad = dq

	if _shared_fx_quad == null:
		var fq := QuadMesh.new()
		fq.size = Vector2(1.0, 1.0)
		fq.orientation = PlaneMesh.FACE_Z
		_shared_fx_quad = fq

	# 1. FoundryKaelDreadRingMI (sole MeshInstance3D, ~2.4 m flat etched brass/ember rune ring)
	_dread_ring_mat = ShaderMaterial.new()
	_dread_ring_mat.shader = _get_dread_ring_shader()
	_dread_ring_mat.render_priority = 5
	_dread_ring_mat.set_shader_parameter("phase2_mix", 0.0)
	_dread_ring_mat.set_shader_parameter("anim_time", 0.0)

	_dread_ring_mi = MeshInstance3D.new()
	_dread_ring_mi.name = "FoundryKaelDreadRingMI"
	_dread_ring_mi.mesh = _shared_dread_quad
	_dread_ring_mi.material_override = _dread_ring_mat
	_dread_ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dread_ring_mi.layers = 2
	_dread_ring_mi.visibility_range_end = 0.0
	_dread_ring_mi.visible = false
	add_child(_dread_ring_mi)

	# 2. FoundryThrallsMM3D (capacity 6; use_colors=false so GLB COLOR_0 reaches grounded PBR shader;
	#    placeholder quad avoids Vulkan _multimesh_re_create_aabb null-mesh error prior to Foundry setup / on Ch. I)
	_thralls_mmi = _create_pool_mmi("FoundryThrallsMM3D", _shared_fx_quad, MAX_THRALLS, false, false, null)

	# 3. FoundryStockadesMM3D (capacity 2; use_colors=false so GLB COLOR_0 reaches grounded PBR shader)
	_stockades_mmi = _create_pool_mmi("FoundryStockadesMM3D", _shared_fx_quad, MAX_STOCKADES, false, false, null)

	# 4. FoundryCraneHooksMM3D (capacity 3; use_colors=false so GLB COLOR_0 reaches grounded PBR shader)
	_crane_hooks_mmi = _create_pool_mmi("FoundryCraneHooksMM3D", _shared_fx_quad, MAX_CRANE_HOOKS, false, false, null)

	# 5. FoundryPourCurtainMM3D (capacity 24; use_custom_data=true, encodes pour/telegraph/chain/root modes)
	_pour_fx_mat = ShaderMaterial.new()
	_pour_fx_mat.shader = _get_pour_fx_shader()
	_pour_fx_mat.render_priority = 6
	_pour_curtain_mmi = _create_pool_mmi("FoundryPourCurtainMM3D", _shared_fx_quad, MAX_POUR_FX, false, true, _pour_fx_mat)


func _create_pool_mmi(
	node_name: String,
	mesh_res: Mesh,
	capacity: int,
	use_colors: bool,
	use_custom: bool,
	mat_override: Material
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_colors
	mm.use_custom_data = use_custom
	mm.mesh = mesh_res if mesh_res != null else _shared_fx_quad
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	for i in range(capacity):
		mm.set_instance_transform(i, Transform3D(ZERO_BASIS, Vector3.ZERO))
		if use_colors:
			mm.set_instance_color(i, Color.WHITE)
		if use_custom:
			mm.set_instance_custom_data(i, Color(0.0, 0.0, 0.0, 0.0))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = mat_override
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.layers = 2
	mmi.visibility_range_end = 0.0
	mmi.custom_aabb = TINY_AABB
	mmi.visible = false
	add_child(mmi)
	return mmi


func _hide_all_nodes() -> void:
	if is_instance_valid(_dread_ring_mi):
		_dread_ring_mi.visible = false
	_hide_mmi(_thralls_mmi)
	_hide_mmi(_stockades_mmi)
	_hide_mmi(_crane_hooks_mmi)
	_hide_mmi(_pour_curtain_mmi)


func _hide_mmi(mmi: MultiMeshInstance3D) -> void:
	if is_instance_valid(mmi):
		if mmi.multimesh != null:
			mmi.multimesh.visible_instance_count = 0
		mmi.custom_aabb = TINY_AABB
		mmi.visible = false


# ==============================================================================
# Shared Pour / Telegraph / Chain / Root MultiMesh Flush
# ==============================================================================

func _append_pour_ribbon_entry(top_3d: Vector3, bot_3d: Vector3, width: float, prog: float, t_mod: float, seed_val: float) -> void:
	var xf: Transform3D = _make_axial_ribbon_xform(top_3d, bot_3d, width)
	var hw: float = width * 0.65 + 0.15
	var pad := Vector3(hw, 0.30, hw)
	_pour_fx_entries.append({
		"xf": xf,
		"custom": Color(FX_MODE_POUR, prog, t_mod, seed_val),
		"aabb_min": top_3d.min(bot_3d) - pad,
		"aabb_max": top_3d.max(bot_3d) + pad,
	})


func _flush_pour_curtain_mmi() -> void:
	if not is_instance_valid(_pour_curtain_mmi) or _pour_curtain_mmi.multimesh == null:
		_pour_vis = 0
		return
	if not _is_foundry or (_pour_fx_entries.is_empty() and _chain_fx_entries.is_empty()):
		_pour_vis = 0
		_hide_mmi(_pour_curtain_mmi)
		return

	var mm: MultiMesh = _pour_curtain_mmi.multimesh
	var chain_keep: int = mini(_chain_fx_entries.size(), MAX_CRANE_HOOKS)
	var pour_cap: int = maxi(0, MAX_POUR_FX - chain_keep)
	var pour_keep: int = mini(_pour_fx_entries.size(), pour_cap)

	var idx: int = 0
	var has_bounds: bool = false
	var b_min := Vector3.ZERO
	var b_max := Vector3.ZERO

	for pi in range(pour_keep):
		var pe: Dictionary = _pour_fx_entries[pi]
		mm.set_instance_transform(idx, pe["xf"] as Transform3D)
		mm.set_instance_custom_data(idx, pe["custom"] as Color)
		var emin: Vector3 = pe["aabb_min"] as Vector3
		var emax: Vector3 = pe["aabb_max"] as Vector3
		if not has_bounds:
			b_min = emin
			b_max = emax
			has_bounds = true
		else:
			b_min = b_min.min(emin)
			b_max = b_max.max(emax)
		idx += 1

	for ci in range(chain_keep):
		var ce: Dictionary = _chain_fx_entries[ci]
		mm.set_instance_transform(idx, ce["xf"] as Transform3D)
		mm.set_instance_custom_data(idx, ce["custom"] as Color)
		var cmin: Vector3 = ce["aabb_min"] as Vector3
		var cmax: Vector3 = ce["aabb_max"] as Vector3
		if not has_bounds:
			b_min = cmin
			b_max = cmax
			has_bounds = true
		else:
			b_min = b_min.min(cmin)
			b_max = b_max.max(cmax)
		idx += 1

	for zi in range(idx, MAX_POUR_FX):
		mm.set_instance_transform(zi, Transform3D(ZERO_BASIS, Vector3.ZERO))
		mm.set_instance_custom_data(zi, Color(0.0, 0.0, 0.0, 0.0))

	_pour_vis = idx
	mm.visible_instance_count = idx
	_pour_curtain_mmi.visible = (idx > 0)
	_pour_curtain_mmi.custom_aabb = _make_valid_aabb(b_min, b_max) if has_bounds else TINY_AABB


# ==============================================================================
# Procedural Thrall Silhouette Animations
# ==============================================================================

func _compute_thrall_xform(
	wp: Vector3,
	yaw: float,
	role: String,
	st_str: String,
	phase: float,
	crouched: bool,
	anim_time: float
) -> Transform3D:
	var t: float = anim_time + phase * 2.45
	var pitch: float = 0.0
	var roll: float = 0.0
	var yaw_off: float = 0.0
	var bob_y: float = 0.0
	var sc := Vector3.ONE

	match st_str:
		"FLEE":
			var stride: float = sin(t * 10.5)
			var hop: float = absf(stride)
			pitch = 0.36 + 0.11 * sin(t * 21.0)
			roll = 0.21 * stride
			yaw_off = 0.10 * stride
			bob_y = hop * 0.15
			var sy: float = 0.90 + 0.14 * hop
			var sxz: float = 1.0 / sqrt(sy)
			sc = Vector3(sxz, sy, sxz)
		"COWER":
			if role == "shackled":
				# Captive held upright by stockade yoke chains: bowed tremble with feet seated on base plate
				pitch = 0.24 + 0.04 * sin(t * 9.5)
				roll = 0.05 * sin(t * 18.0 + phase * 3.7)
				yaw_off = 0.055 * cos(t * 14.5)
				bob_y = 0.06
				sc = Vector3(1.03, 0.88, 1.03)
			else:
				pitch = 0.60 + 0.045 * sin(t * 11.5)
				roll = 0.06 * sin(t * 22.0 + phase * 3.7)
				yaw_off = 0.065 * cos(t * 17.5)
				bob_y = 0.0
				sc = Vector3(1.14, 0.66, 1.14)
		"CHEER":
			var hop_raw: float = maxf(0.0, sin(t * 5.8))
			var hop_sq: float = hop_raw * hop_raw
			var sway: float = sin(t * 2.9)
			pitch = -0.12 + 0.09 * sin(t * 5.8)
			roll = 0.20 * sway
			yaw_off = 0.24 * sway
			bob_y = hop_sq * 0.28
			var sy_c: float = lerpf(0.88, 1.11, hop_raw)
			var sxz_c: float = lerpf(1.07, 0.94, hop_raw)
			sc = Vector3(sxz_c, sy_c, sxz_c)
		_:
			# "WORK" — distinct readable silhouette per forge role
			match role:
				"hammer":
					# Snappy rear-back and heavy downward forge strike
					var w_h: float = 0.5 - 0.5 * cos(t * 5.0)
					var snap: float = w_h * w_h * w_h
					pitch = lerpf(-0.10, 0.44, snap)
					roll = 0.09 * sin(t * 5.0)
					yaw_off = 0.10 * sin(t * 2.5)
					var sy_h: float = lerpf(1.04, 0.87, snap)
					var sxz_h: float = lerpf(0.97, 1.09, snap)
					sc = Vector3(sxz_h, sy_h, sxz_h)
				"haul":
					# Heavy braced straining lean and weighty side trudge
					var w_u: float = sin(t * 2.3)
					pitch = 0.34 + 0.14 * sin(t * 4.6)
					roll = 0.19 * w_u
					yaw_off = 0.12 * w_u
					bob_y = absf(w_u) * 0.04
					sc = Vector3(1.08, 0.91 + 0.04 * absf(w_u), 1.05)
				"sweep":
					# Broad lateral ash-rake/broom torso sweep
					var w_s: float = sin(t * 2.9)
					pitch = 0.26 + 0.07 * cos(t * 5.8)
					roll = 0.16 * w_s
					yaw_off = 0.36 * w_s
					var sy_s: float = 0.94 + 0.05 * absf(w_s)
					sc = Vector3(1.03, sy_s, 1.03)
				"shackled":
					# Weary captive slump held near yoke crossbar with occasional chain tug / weary glance
					var breathe: float = sin(t * 1.45)
					var tug: float = maxf(0.0, sin(t * 0.72 + 1.1))
					tug = tug * tug * tug
					pitch = 0.16 + 0.05 * breathe - 0.08 * tug
					roll = 0.06 * sin(t * 1.15) + 0.08 * tug
					yaw_off = 0.16 * sin(t * 0.92)
					bob_y = 0.06
					sc = Vector3(1.02, 0.98 + 0.02 * breathe, 1.02)
				_:
					# "shovel" — deep scoop-and-heave arc with asymmetric toss twist
					var w_v: float = 0.5 - 0.5 * cos(t * 2.75)
					var dip: float = w_v * w_v
					var toss: float = sin(t * 2.75)
					pitch = lerpf(0.06, 0.48, dip)
					roll = 0.15 * toss
					yaw_off = 0.30 * toss
					var sy_v: float = lerpf(1.04, 0.89, dip)
					var sxz_v: float = lerpf(0.97, 1.07, dip)
					sc = Vector3(sxz_v, sy_v, sxz_v)

	if crouched and st_str != "COWER":
		if role == "shackled":
			pitch += 0.10
			sc = Vector3(sc.x * 1.03, sc.y * 0.90, sc.z * 1.03)
		else:
			pitch += 0.24
			bob_y *= 0.40
			sc = Vector3(sc.x * 1.09, sc.y * 0.78, sc.z * 1.09)

	sc.x = clampf(sc.x, 0.55, 1.35)
	sc.y = clampf(sc.y, 0.55, 1.35)
	sc.z = clampf(sc.z, 0.55, 1.35)

	var rot_b: Basis = (
		Basis(Vector3.UP, yaw + yaw_off)
		* Basis(Vector3.RIGHT, pitch)
		* Basis(Vector3.BACK, roll)
	)
	return Transform3D(rot_b.scaled_local(sc), Vector3(wp.x, wp.y + bob_y, wp.z))


# ==============================================================================
# Safe GLB Loading, Grounded-PBR Slot Materials & Procedural Fallbacks
# ==============================================================================

func _ensure_all_prop_meshes() -> void:
	_ensure_thrall_mesh()
	_ensure_stockade_mesh()
	_ensure_crane_hook_mesh()


func _ensure_thrall_mesh() -> void:
	if not is_instance_valid(_thralls_mmi) or _thralls_mmi.multimesh == null:
		return
	if _thrall_mesh_ready and (_thrall_mesh_is_glb or not ResourceLoader.exists(THRALL_GLB_PATH)):
		return
	var raw_m: Mesh = _load_glb_mesh_safe(THRALL_GLB_PATH)
	var use_vcol: bool = (raw_m != null)
	# Stronger grime_height + COLOR_0 edge_wear/dust drive organic soot & roughness breakup (0 extra samplers)
	var mat_iron: Material = _make_grounded_pbr_mat(
		"thrall_iron",
		Color(0.24, 0.25, 0.29, 1.0), 0.48, 0.78, use_vcol,
		0.54, 0.30, 0.46, 0.92, 0.24, Color(0.92, 0.56, 0.24)
	)
	var mat_wood: Material = _make_grounded_pbr_mat(
		"thrall_wood",
		Color(0.38, 0.25, 0.15, 1.0), 0.78, 0.04, use_vcol,
		0.56, 0.38, 0.56, 1.18, 0.26, Color(0.94, 0.58, 0.26)
	)
	if raw_m != null:
		var slot_map: Dictionary = {
			"iron": mat_iron,
			"metal": mat_iron,
			"steel": mat_iron,
			"shackle": mat_iron,
			"wood": mat_wood,
			"leather": mat_wood,
			"cloth": mat_wood,
			"apron": mat_wood,
			"hood": mat_wood,
			"tunic": mat_wood,
			"default": mat_wood,
		}
		var built: ArrayMesh = _build_slot_array_mesh(raw_m, slot_map, [mat_iron, mat_wood])
		if built != null:
			_thralls_mmi.multimesh.mesh = built
			_thrall_mesh_is_glb = true
			_thrall_mesh_ready = true
			return
	_thralls_mmi.multimesh.mesh = _build_fallback_thrall_mesh(mat_iron, mat_wood)
	_thrall_mesh_is_glb = false
	_thrall_mesh_ready = true


func _ensure_stockade_mesh() -> void:
	if not is_instance_valid(_stockades_mmi) or _stockades_mmi.multimesh == null:
		return
	if _stockade_mesh_ready and (_stockade_mesh_is_glb or not ResourceLoader.exists(STOCKADE_GLB_PATH)):
		return
	var raw_m: Mesh = _load_glb_mesh_safe(STOCKADE_GLB_PATH)
	var use_vcol: bool = (raw_m != null)
	var mat_iron: Material = _make_grounded_pbr_mat(
		"stockade_iron",
		Color(0.22, 0.23, 0.26, 1.0), 0.50, 0.78, use_vcol,
		0.48, 0.28, 0.44, 0.96, 0.20, Color(0.90, 0.52, 0.22)
	)
	# Restrained antique brass albedo/roughness/rim/wear so flat end-caps never clip >0.98 near furnaces
	var mat_brass: Material = _make_grounded_pbr_mat(
		"stockade_brass",
		Color(0.48, 0.35, 0.16, 1.0), 0.46, 0.82, use_vcol,
		0.16, 0.22, 0.32, 0.72, 0.12, Color(0.74, 0.54, 0.24)
	)
	if raw_m != null:
		var slot_map: Dictionary = {
			"iron": mat_iron,
			"metal": mat_iron,
			"steel": mat_iron,
			"post": mat_iron,
			"brass": mat_brass,
			"gold": mat_brass,
			"lock": mat_brass,
			"padlock": mat_brass,
			"bronze": mat_brass,
			"default": mat_iron,
		}
		var built: ArrayMesh = _build_slot_array_mesh(raw_m, slot_map, [mat_iron, mat_brass])
		if built != null:
			_stockades_mmi.multimesh.mesh = built
			_stockade_mesh_is_glb = true
			_stockade_mesh_ready = true
			return
	_stockades_mmi.multimesh.mesh = _build_fallback_stockade_mesh(mat_iron, mat_brass)
	_stockade_mesh_is_glb = false
	_stockade_mesh_ready = true


func _ensure_crane_hook_mesh() -> void:
	if not is_instance_valid(_crane_hooks_mmi) or _crane_hooks_mmi.multimesh == null:
		return
	if _crane_hook_mesh_ready and (_crane_hook_mesh_is_glb or not ResourceLoader.exists(CRANE_HOOK_GLB_PATH)):
		return
	var raw_m: Mesh = _load_glb_mesh_safe(CRANE_HOOK_GLB_PATH)
	var use_vcol: bool = (raw_m != null)
	# Origin is at top swivel eyelet (local y <= 0), so keep bottom-up grime low and lean on COLOR_0 wear/dust breakup
	var mat_iron: Material = _make_grounded_pbr_mat(
		"hook_iron",
		Color(0.28, 0.30, 0.35, 1.0), 0.48, 0.78, use_vcol,
		0.62, 0.34, 0.14, 0.20, 0.28, Color(0.92, 0.60, 0.26)
	)
	var mat_brass: Material = _make_grounded_pbr_mat(
		"hook_brass",
		Color(0.50, 0.36, 0.16, 1.0), 0.44, 0.82, use_vcol,
		0.22, 0.16, 0.08, 0.20, 0.18, Color(0.80, 0.60, 0.28),
		Color(0.42, 0.24, 0.07), 0.08
	)
	if raw_m != null:
		var slot_map: Dictionary = {
			"iron": mat_iron,
			"metal": mat_iron,
			"steel": mat_iron,
			"hook": mat_iron,
			"brass": mat_brass,
			"gold": mat_brass,
			"ring": mat_brass,
			"bolt": mat_brass,
			"bronze": mat_brass,
			"default": mat_iron,
		}
		var built: ArrayMesh = _build_slot_array_mesh(raw_m, slot_map, [mat_iron, mat_brass])
		if built != null:
			_crane_hooks_mmi.multimesh.mesh = built
			_crane_hook_mesh_is_glb = true
			_crane_hook_mesh_ready = true
			return
	_crane_hooks_mmi.multimesh.mesh = _build_fallback_crane_hook_mesh(mat_iron, mat_brass)
	_crane_hook_mesh_is_glb = false
	_crane_hook_mesh_ready = true


func _load_glb_mesh_safe(path: String) -> Mesh:
	if _glb_mesh_cache.has(path):
		var cached: Variant = _glb_mesh_cache[path]
		if cached is Mesh:
			return cached as Mesh
	if not ResourceLoader.exists(path):
		return null
	if is_instance_valid(_renderer) and _renderer.has_method("_load_foundry_glb_mesh"):
		var rm: Variant = _renderer.call("_load_foundry_glb_mesh", path)
		if rm is Mesh:
			_glb_mesh_cache[path] = rm
			return rm as Mesh
	var res: Resource = load(path)
	if not (res is PackedScene):
		return null
	var inst: Node = (res as PackedScene).instantiate()
	if not (is_instance_valid(inst) and inst is Node):
		return null
	var found: Mesh = _find_first_mesh_recursive(inst)
	inst.free()
	if found != null:
		_glb_mesh_cache[path] = found
	return found


func _find_first_mesh_recursive(n: Node) -> Mesh:
	if is_instance_valid(n) and n is MeshInstance3D:
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh != null:
			return mi.mesh
	for ch in n.get_children():
		if is_instance_valid(ch) and ch is Node:
			var fm: Mesh = _find_first_mesh_recursive(ch as Node)
			if fm != null:
				return fm
	return null


func _build_slot_array_mesh(src_mesh: Mesh, slot_map: Dictionary, index_fallbacks: Array) -> ArrayMesh:
	var am := ArrayMesh.new()
	var sc: int = src_mesh.get_surface_count()
	for si in range(sc):
		var arrs: Array = src_mesh.surface_get_arrays(si)
		if arrs.is_empty() or arrs[Mesh.ARRAY_VERTEX] == null:
			continue
		if not (arrs[Mesh.ARRAY_VERTEX] is PackedVector3Array) or (arrs[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			continue
		var sname: String = src_mesh.surface_get_name(si).strip_edges().to_lower()
		var orig_m: Material = src_mesh.surface_get_material(si)
		if sname == "" and orig_m != null:
			sname = orig_m.resource_name.strip_edges().to_lower()
		var chosen: Material = null
		if sname != "" and slot_map.has(sname) and slot_map[sname] is Material:
			chosen = slot_map[sname] as Material
		elif sname != "":
			for sk_v in slot_map.keys():
				var sk: String = str(sk_v)
				if sk != "default" and sname.contains(sk) and slot_map[sk_v] is Material:
					chosen = slot_map[sk_v] as Material
					break
		if chosen == null and not index_fallbacks.is_empty():
			var fb_v: Variant = index_fallbacks[si % index_fallbacks.size()]
			if fb_v is Material:
				chosen = fb_v as Material
		if chosen == null and slot_map.has("default") and slot_map["default"] is Material:
			chosen = slot_map["default"] as Material
		var ptype: Mesh.PrimitiveType = (src_mesh as ArrayMesh).surface_get_primitive_type(si) if src_mesh is ArrayMesh else Mesh.PRIMITIVE_TRIANGLES
		var out_i: int = am.get_surface_count()
		am.add_surface_from_arrays(ptype, arrs)
		if sname != "":
			am.surface_set_name(out_i, sname)
		if chosen != null:
			am.surface_set_material(out_i, chosen)
	return am if am.get_surface_count() > 0 else null


func _load_grounded_pbr_shader() -> Shader:
	if is_instance_valid(_renderer):
		var rmats_v: Variant = _renderer.get("_mats")
		if rmats_v is Dictionary:
			var sv: Variant = (rmats_v as Dictionary).get("_sh_grounded_pbr", null)
			if sv is Shader:
				return sv as Shader
		var rsv: Variant = _renderer.get("_grounded_pbr_shader")
		if rsv is Shader:
			return rsv as Shader
	if ResourceLoader.exists(GROUNDED_PBR_SHADER_PATH):
		var loaded: Resource = load(GROUNDED_PBR_SHADER_PATH)
		if loaded is Shader:
			return loaded as Shader
	return null


func _make_grounded_pbr_mat(
	mat_key: String,
	albedo: Color,
	rough: float,
	metal: float,
	has_vcol_wear: bool,
	edge_wear: float,
	dust_str: float,
	grime_str: float,
	grime_h: float,
	rim_str: float,
	rim_col: Color,
	emit_col: Color = Color.BLACK,
	emit_e: float = 0.0
) -> Material:
	var sh: Shader = _load_grounded_pbr_shader()
	if sh != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh
		sm.set_shader_parameter("albedo_color", Color(albedo.r, albedo.g, albedo.b, 1.0))
		sm.set_shader_parameter("has_albedo_tex", false)
		sm.set_shader_parameter("roughness_val", clampf(rough, 0.12, 0.98))
		sm.set_shader_parameter("metallic_val", clampf(metal, 0.0, 1.0))
		sm.set_shader_parameter("has_vcol_wear", has_vcol_wear)
		sm.set_shader_parameter("edge_wear_strength", clampf(edge_wear, 0.0, 0.65))
		sm.set_shader_parameter("dust_strength", clampf(dust_str, 0.0, 0.65))
		sm.set_shader_parameter("dust_tint", Color(0.24, 0.21, 0.19))
		sm.set_shader_parameter("grime_tint", Color(0.042, 0.038, 0.040))
		sm.set_shader_parameter("grime_strength", clampf(grime_str, 0.0, 0.9))
		sm.set_shader_parameter("grime_height", clampf(grime_h, 0.05, 1.5))
		sm.set_shader_parameter("use_world_base_y", false)
		sm.set_shader_parameter("rim_strength", clampf(rim_str, 0.0, 0.5))
		sm.set_shader_parameter("rim_color", rim_col)
		sm.set_shader_parameter("map_size_3d", _map_size_3d)
		sm.set_shader_parameter("gi_strength", 0.0)
		if emit_e > 0.001:
			sm.set_shader_parameter("emission_color", emit_col)
			sm.set_shader_parameter("emission_energy", emit_e)
		if _pbr_mat_by_key.has(mat_key):
			var old_v: Variant = _pbr_mat_by_key[mat_key]
			if old_v is ShaderMaterial:
				(old_v as ShaderMaterial).set_shader_parameter("gi_tex", null)
				(old_v as ShaderMaterial).set_shader_parameter("gi_strength", 0.0)
		_pbr_mat_by_key[mat_key] = sm
		return sm
	var std := StandardMaterial3D.new()
	std.albedo_color = albedo
	std.roughness = rough
	std.metallic = metal
	std.vertex_color_use_as_albedo = false
	if emit_e > 0.001:
		std.emission_enabled = true
		std.emission = emit_col
		std.emission_energy_multiplier = emit_e
	return std


func _refresh_gi_binding(force: bool) -> void:
	if _pbr_mat_by_key.is_empty():
		return
	var gi_tex: Texture2D = null
	if is_instance_valid(_renderer) and _renderer.has_method("_get_gi_texture"):
		var gv: Variant = _renderer.call("_get_gi_texture")
		if gv is Texture2D:
			gi_tex = gv as Texture2D
	if not force and gi_tex == _bound_gi_tex:
		return
	_bound_gi_tex = gi_tex
	for mk_v in _pbr_mat_by_key.keys():
		var mv: Variant = _pbr_mat_by_key[mk_v]
		if mv is ShaderMaterial:
			var mk: String = str(mk_v)
			var gi_str: float = 0.0
			if gi_tex != null:
				gi_str = 0.34 if mk.ends_with("_brass") else 0.62
			var sm: ShaderMaterial = mv as ShaderMaterial
			sm.set_shader_parameter("map_size_3d", _map_size_3d)
			sm.set_shader_parameter("gi_tex", gi_tex)
			sm.set_shader_parameter("gi_strength", gi_str)


func _unbind_gi_textures() -> void:
	_bound_gi_tex = null
	for mv in _pbr_mat_by_key.values():
		if mv is ShaderMaterial:
			var sm: ShaderMaterial = mv as ShaderMaterial
			sm.set_shader_parameter("gi_tex", null)
			sm.set_shader_parameter("gi_strength", 0.0)


func _build_fallback_thrall_mesh(mat_iron: Material, mat_wood: Material) -> ArrayMesh:
	var st_i := SurfaceTool.new()
	st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_w := SurfaceTool.new()
	st_w.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Hooded tunic silhouette (~1.50 m tall, ~0.64 m wide, origin at base y=0, facing +Z)
	var tunic := CylinderMesh.new()
	tunic.top_radius = 0.24
	tunic.bottom_radius = 0.30
	tunic.height = 1.06
	tunic.radial_segments = 8
	tunic.rings = 1
	st_w.append_from(tunic, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.53, 0.0)))

	var apron := BoxMesh.new()
	apron.size = Vector3(0.42, 0.78, 0.14)
	st_w.append_from(apron, 0, Transform3D(Basis(Vector3.RIGHT, 0.08), Vector3(0.0, 0.52, 0.22)))

	var shoulders := BoxMesh.new()
	shoulders.size = Vector3(0.62, 0.24, 0.34)
	st_w.append_from(shoulders, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.02, 0.0)))

	var hood := SphereMesh.new()
	hood.radius = 0.21
	hood.height = 0.42
	hood.radial_segments = 8
	hood.rings = 5
	st_w.append_from(hood, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.31, 0.03)))

	# Short forged shovel held diagonally across body
	var handle := CylinderMesh.new()
	handle.top_radius = 0.028
	handle.bottom_radius = 0.028
	handle.height = 0.96
	handle.radial_segments = 6
	handle.rings = 1
	var tool_b: Basis = Basis(Vector3.BACK, 0.72) * Basis(Vector3.RIGHT, 0.18)
	st_w.append_from(handle, 0, Transform3D(tool_b, Vector3(0.04, 0.78, 0.33)))

	var blade := BoxMesh.new()
	blade.size = Vector3(0.24, 0.28, 0.045)
	st_i.append_from(blade, 0, Transform3D(tool_b, Vector3(-0.32, 0.46, 0.39)))

	# Iron collar & wrist shackles
	var collar := TorusMesh.new()
	collar.inner_radius = 0.13
	collar.outer_radius = 0.20
	collar.rings = 10
	collar.ring_segments = 5
	st_i.append_from(collar, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.13, 0.02)))

	var belt := CylinderMesh.new()
	belt.top_radius = 0.29
	belt.bottom_radius = 0.30
	belt.height = 0.10
	belt.radial_segments = 8
	belt.rings = 1
	st_i.append_from(belt, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.72, 0.02)))

	var am := ArrayMesh.new()
	am = st_i.commit(am)
	am.surface_set_name(0, "iron")
	am.surface_set_material(0, mat_iron)
	am = st_w.commit(am)
	am.surface_set_name(1, "wood")
	am.surface_set_material(1, mat_wood)
	return am


func _build_fallback_stockade_mesh(mat_iron: Material, mat_brass: Material) -> ArrayMesh:
	var st_i := SurfaceTool.new()
	st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b := SurfaceTool.new()
	st_b.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Riveted iron holding-post (~1.12 x 1.32 x 0.80 m, base y=0, facing +Z)
	var base := BoxMesh.new()
	base.size = Vector3(0.96, 0.12, 0.76)
	st_i.append_from(base, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.06, 0.0)))

	var post := BoxMesh.new()
	post.size = Vector3(0.24, 1.28, 0.24)
	st_i.append_from(post, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.68, -0.04)))

	var buttress := BoxMesh.new()
	buttress.size = Vector3(0.18, 0.72, 0.22)
	st_i.append_from(buttress, 0, Transform3D(Basis(Vector3.RIGHT, 0.48), Vector3(0.0, 0.36, -0.22)))

	var yoke := BoxMesh.new()
	yoke.size = Vector3(1.08, 0.18, 0.16)
	st_i.append_from(yoke, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.04, 0.04)))

	for sx in [-0.36, 0.36]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.06
		ring.outer_radius = 0.11
		ring.rings = 8
		ring.ring_segments = 5
		st_i.append_from(ring, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(float(sx), 0.90, 0.14)))

	# Chunky ornate brass padlock on front face
	var lock_body := BoxMesh.new()
	lock_body.size = Vector3(0.22, 0.24, 0.12)
	st_b.append_from(lock_body, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.96, 0.18)))

	var lock_loop := TorusMesh.new()
	lock_loop.inner_radius = 0.055
	lock_loop.outer_radius = 0.095
	lock_loop.rings = 8
	lock_loop.ring_segments = 5
	st_b.append_from(lock_loop, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 1.12, 0.18)))

	var am := ArrayMesh.new()
	am = st_i.commit(am)
	am.surface_set_name(0, "iron")
	am.surface_set_material(0, mat_iron)
	am = st_b.commit(am)
	am.surface_set_name(1, "brass")
	am.surface_set_material(1, mat_brass)
	return am


func _build_fallback_crane_hook_mesh(mat_iron: Material, mat_brass: Material) -> ArrayMesh:
	var st_i := SurfaceTool.new()
	st_i.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_b := SurfaceTool.new()
	st_b.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Origin (0,0,0) at top swivel eyelet, hanging down -Y to y = -1.25 m
	var eyelet := TorusMesh.new()
	eyelet.inner_radius = 0.055
	eyelet.outer_radius = 0.10
	eyelet.rings = 10
	eyelet.ring_segments = 5
	st_b.append_from(eyelet, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, -0.07, 0.0)))

	var pulley := BoxMesh.new()
	pulley.size = Vector3(0.28, 0.34, 0.22)
	st_i.append_from(pulley, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.32, 0.0)))

	var axle := CylinderMesh.new()
	axle.top_radius = 0.065
	axle.bottom_radius = 0.065
	axle.height = 0.28
	axle.radial_segments = 8
	axle.rings = 1
	st_b.append_from(axle, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, -0.32, 0.0)))

	var shank := CylinderMesh.new()
	shank.top_radius = 0.06
	shank.bottom_radius = 0.055
	shank.height = 0.34
	shank.radial_segments = 7
	shank.rings = 1
	st_i.append_from(shank, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.64, 0.0)))

	var collar := CylinderMesh.new()
	collar.top_radius = 0.095
	collar.bottom_radius = 0.095
	collar.height = 0.09
	collar.radial_segments = 8
	collar.rings = 1
	st_b.append_from(collar, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.52, 0.0)))

	# Curved forged J-hook (4 segments ending at y = -1.25 m)
	var seg_specs: Array = [
		[Vector3(0.0, -0.90, -0.10), -0.75, Vector3(0.09, 0.28, 0.11)],
		[Vector3(0.0, -1.14, -0.02), -1.52, Vector3(0.095, 0.32, 0.115)],
		[Vector3(0.0, -1.12, 0.18), 0.72, Vector3(0.085, 0.28, 0.10)],
		[Vector3(0.0, -0.92, 0.24), 0.12, Vector3(0.065, 0.22, 0.075)],
	]
	for raw_seg in seg_specs:
		var seg: Array = raw_seg as Array
		var sb := BoxMesh.new()
		sb.size = seg[2] as Vector3
		st_i.append_from(sb, 0, Transform3D(Basis(Vector3.RIGHT, float(seg[1])), seg[0] as Vector3))

	var am := ArrayMesh.new()
	am = st_i.commit(am)
	am.surface_set_name(0, "iron")
	am.surface_set_material(0, mat_iron)
	am = st_b.commit(am)
	am.surface_set_name(1, "brass")
	am.surface_set_material(1, mat_brass)
	return am


# ==============================================================================
# Inline Shaders (0 discard, 0 exp/pow/exp2, clamped peaks vs blown white)
# ==============================================================================

static func _get_dread_ring_shader() -> Shader:
	if _shared_dread_ring_shader != null:
		return _shared_dread_ring_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform float phase2_mix : hint_range(0.0, 1.0) = 0.0;
uniform float anim_time = 0.0;

float band(float r, float c, float hw) {
	float u = clamp(1.0 - abs(r - c) / hw, 0.0, 1.0);
	return u * u * (3.0 - 2.0 * u);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x + 0.00001);
	float p2 = clamp(phase2_mix, 0.0, 1.0);
	float t = anim_time;

	float spd = mix(0.42, 0.86, p2);
	float a_out = ang + t * spd;
	float a_in = ang - t * spd * 1.28;

	// Outer etched brass bezel ring with 24 crisp gear-tooth notches
	float gear = smoothstep(-0.12, 0.28, sin(a_out * 24.0));
	float outer_rim = band(r, 0.86, 0.036) * (0.76 + 0.24 * gear);
	float outer_ticks = band(r, 0.915, 0.022) * smoothstep(0.18, 0.58, sin(a_out * 24.0)) * 0.78;

	// 4 cardinal forged brass clasp chevrons (8 in Phase 2)
	float clasp_n = mix(4.0, 8.0, step(0.5, p2));
	float clasp_w = smoothstep(0.76, 0.96, cos(a_out * clasp_n));
	float clasps = band(r, 0.80, 0.075) * clasp_w * mix(0.85, 1.0, p2);

	// Recessed dark charred groove between outer and inner rings for razor figure-ground contrast
	float groove = band(r, 0.71, 0.125) * 0.58;

	// Middle counter-rotating geometric Foundry rune inscription band (12 glyph cells)
	float cell_ang = fract((a_in / 6.2831853) * 12.0 + 12.0) - 0.5;
	float glyph_sep = 1.0 - smoothstep(0.28, 0.40, abs(cell_ang));
	float cell_id = floor((a_in / 6.2831853) * 12.0 + 12.0);
	float g_v = 1.0 - smoothstep(0.06, 0.14, abs(cell_ang));
	float g_h1 = band(r, 0.745, 0.018) * smoothstep(-0.1, 0.2, sin(cell_id * 2.1));
	float g_h2 = band(r, 0.675, 0.018) * smoothstep(-0.1, 0.2, cos(cell_id * 3.3 + 0.8));
	float g_diag = (1.0 - smoothstep(0.06, 0.14, abs(cell_ang - (r - 0.71) * 4.2))) * smoothstep(-0.1, 0.2, sin(cell_id * 1.7 + 2.0));
	float rune_band = smoothstep(0.635, 0.660, r) * (1.0 - smoothstep(0.760, 0.785, r));
	float runes = rune_band * glyph_sep * clamp(max(max(g_v, g_diag * 0.85), max(g_h1, g_h2)), 0.0, 1.0);

	// Inner concentric smoldering filament + Phase 2 pulsing ember fracture ticks
	float inner_rim = band(r, 0.59, 0.028);
	float inner_ticks = band(r, 0.51, 0.042) * smoothstep(0.62, 0.90, cos(a_in * 16.0)) * (0.28 + 0.55 * p2);
	float inner_halo = (1.0 - smoothstep(0.32, 0.84, r)) * smoothstep(0.18, 0.56, r) * (0.14 + 0.16 * p2);
	float edge_fade = 1.0 - smoothstep(0.92, 0.995, r);

	float pulse = mix(0.84 + 0.16 * sin(t * 2.8), 0.76 + 0.24 * sin(t * 6.2), p2);
	float brass_mask = clamp(outer_rim + outer_ticks + clasps * 0.92, 0.0, 1.0);
	float ember_mask = clamp(runes * 0.95 + inner_rim * 0.88 + inner_ticks + inner_halo, 0.0, 1.0);

	vec3 c_brass_p1 = vec3(0.78, 0.44, 0.09);
	vec3 c_ember_p1 = vec3(0.98, 0.24, 0.02);
	vec3 c_gold_p2 = vec3(1.16, 0.52, 0.05);
	vec3 c_crim_p2 = vec3(1.12, 0.09, 0.012);

	vec3 brass_col = mix(c_brass_p1, c_gold_p2, p2);
	vec3 ember_col = mix(c_ember_p1, mix(c_crim_p2, c_gold_p2, 0.32 * (0.5 + 0.5 * sin(t * 6.2 + ang * 2.0))), p2);

	float dark_a = groove * edge_fade * 0.68;
	vec3 lit_rgb = (brass_col * brass_mask + ember_col * ember_mask) * pulse * edge_fade;
	float lit_a = clamp(max(brass_mask * 0.88, ember_mask * 0.86) * pulse * edge_fade, 0.0, 0.86);

	// Blend dark charred recess underneath glowing runes, then premultiply with clamped peak
	vec3 out_rgb = vec3(0.018, 0.009, 0.008) * dark_a + lit_rgb * mix(0.76, 0.92, p2);
	float add_mix = clamp(ember_mask * 0.40 + brass_mask * 0.16, 0.0, 0.46);
	float out_a = clamp(max(dark_a, lit_a * (1.0 - add_mix)), 0.0, 0.88);

	ALBEDO = min(out_rgb, vec3(1.14, 0.58, 0.12));
	ALPHA = out_a;
}
"""
	_shared_dread_ring_shader = sh
	return sh


static func _get_pour_fx_shader() -> Shader:
	if _shared_pour_fx_shader != null:
		return _shared_pour_fx_shader
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, unshaded, fog_disabled;

varying vec4 v_custom; // x=mode (0=pour, 0.33=telegraph, 0.66=chain, 1.0=root), y=prog/tension, z=anim_time, w=extra

float sband(float r, float c, float hw) {
	float u = clamp(1.0 - abs(r - c) / hw, 0.0, 1.0);
	return u * u * (3.0 - 2.0 * u);
}

void vertex() {
	v_custom = INSTANCE_CUSTOM;
	float mode = v_custom.x;
	// Modes 0.0 (pour curtain) and 0.66 (grapple chain) axially billboard around MODEL_MATRIX[1].xyz
	bool is_axial = (mode < 0.18) || (mode > 0.50 && mode < 0.82);
	if (is_axial) {
		vec3 axis_w = MODEL_MATRIX[1].xyz;
		float len_y = length(axis_w);
		float width_x = length(MODEL_MATRIX[0].xyz);
		if (len_y > 0.0005 && width_x > 0.0005) {
			vec3 up_dir = axis_w / len_y;
			vec3 center_w = MODEL_MATRIX[3].xyz;
			vec3 to_cam = CAMERA_POSITION_WORLD - center_w;
			vec3 side = cross(up_dir, to_cam);
			float sl = length(side);
			vec3 right_dir = (sl > 0.0005) ? (side / sl) : (MODEL_MATRIX[0].xyz / width_x);
			vec3 fwd_dir = cross(right_dir, up_dir);
			MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
				vec4(right_dir * width_x, 0.0),
				vec4(up_dir * len_y, 0.0),
				vec4(fwd_dir * width_x, 0.0),
				vec4(center_w, 1.0)
			);
		}
	}
}

void fragment() {
	float mode = v_custom.x;
	float prog = clamp(v_custom.y, 0.0, 1.0);
	float t = v_custom.z;
	float extra = v_custom.w;

	vec3 out_rgb = vec3(0.0);
	float out_a = 0.0;

	if (mode < 0.18) {
		// 0.0: Roaring vertical molten-iron pour curtain ribbon (UV.y=0 spout top, 1 floor impact)
		float x = abs(UV.x - 0.5) * 2.0;
		float y = UV.y;
		float y_acc = y * (0.72 + y * 0.58);
		float sx = UV.x * 6.2831853 + extra;

		// Crossed domain-warped trig streams (zero lattice seams, SFU-free)
		float warp = sin(y_acc * 11.0 - t * 6.4 + sx * 1.4) * 0.36 + cos(y_acc * 17.5 - t * 9.2 - sx * 2.1) * 0.22;
		float rope_a = 0.5 + 0.5 * sin(sx * 2.0 + warp * 3.8 + y_acc * 6.5 - t * 5.2);
		float rope_b = 0.5 + 0.5 * cos(sx * 3.5 - warp * 2.6 + y_acc * 13.0 - t * 8.6);
		float knot = 0.5 + 0.5 * sin(y * 10.5 - t * 7.8 + extra + rope_a * 2.4);

		float front = mix(0.28, 1.0, clamp(prog / 0.18, 0.0, 1.0));
		float tail = clamp((prog - 0.80) / 0.20, 0.0, 1.0);
		float head_mask = 1.0 - smoothstep(max(0.0, front - 0.14), front + 0.04, y);
		float tail_mask = smoothstep(max(0.0, tail - 0.12), tail + 0.08, y);

		float width_prof = 0.76 - y * 0.08 + knot * 0.12 + smoothstep(0.68, 0.94, y) * 0.24;
		float edge_wob = (rope_a - 0.5) * 0.18 + (rope_b - 0.5) * 0.10;
		float xp = x / max(width_prof, 0.42);
		float side_mask = 1.0 - smoothstep(0.56, 0.98, xp + edge_wob);
		float end_wob = (rope_a - 0.5) * 0.08 + (rope_b - 0.5) * 0.05;
		float top_lip = smoothstep(0.0, 0.07, y + end_wob * 0.35);
		float bot_fade = 1.0 - smoothstep(0.78, 0.99, y - end_wob);

		float edge_cool = smoothstep(0.20, 0.90, xp + (rope_b - 0.5) * 0.24);
		float crust = smoothstep(0.42, 0.76, (1.0 - rope_a) * 0.55 + (1.0 - rope_b) * 0.45 + edge_cool * 0.38 - knot * 0.16);
		float impact = smoothstep(0.64, 0.92, y) * (0.28 + 0.36 * knot * (0.78 + 0.22 * sin(t * 9.5 + sx)));
		float spout = (1.0 - smoothstep(0.02, 0.16, y)) * 0.24;
		float heat = clamp((1.0 - edge_cool * 0.56) * (0.48 + 0.34 * rope_a + 0.18 * knot) - crust * 0.22 + impact + spout, 0.0, 1.0);

		vec3 c_slag = vec3(0.28, 0.03, 0.008);
		vec3 c_crim = vec3(0.84, 0.085, 0.008);
		vec3 c_orng = vec3(1.16, 0.26, 0.012);
		vec3 c_ambr = vec3(1.28, 0.48, 0.024);
		vec3 c_gold = vec3(1.34, 0.68, 0.068);
		vec3 col = mix(c_slag, c_crim, smoothstep(0.14, 0.34, heat));
		col = mix(col, c_orng, smoothstep(0.34, 0.60, heat));
		col = mix(col, c_ambr, smoothstep(0.60, 0.84, heat));
		col = mix(col, c_gold, smoothstep(0.84, 0.99, heat));

		float body_a = clamp(side_mask * top_lip * bot_fade * head_mask * tail_mask * mix(0.60, 0.94, smoothstep(0.10, 0.72, heat)), 0.0, 0.94);
		float add_m = mix(0.20, 0.40, smoothstep(0.16, 0.86, heat));
		out_rgb = min(col * body_a, vec3(1.16, 0.62, 0.10));
		out_a = body_a * (1.0 - add_m);
	} else if (mode < 0.50) {
		// 0.33: Glowing floor pour-telegraph ring with inward-sweeping timing ring
		vec2 p = (UV - 0.5) * 2.0;
		float r = length(p);
		float ang = atan(p.y, p.x + 0.00001);
		float dash = smoothstep(-0.08, 0.26, sin(ang * 16.0 + t * 2.8));
		float outer = sband(r, 0.86, 0.048) * (0.58 + 0.42 * dash);
		float outer_dark = sband(r, 0.86, 0.105) * 0.62;
		float r_sweep = mix(0.84, 0.14, prog);
		float sweep = sband(r, r_sweep, 0.056) * (0.72 + 0.28 * prog);
		float fill = (1.0 - smoothstep(0.08, 0.84, r)) * (0.14 + 0.26 * prog);
		float edge_fade = 1.0 - smoothstep(0.91, 0.99, r);

		float pulse = 0.84 + 0.16 * sin(t * 14.0);
		vec3 col = mix(vec3(1.08, 0.32, 0.015), vec3(1.16, 0.12, 0.012), prog);
		col = mix(col, vec3(1.24, 0.58, 0.05), clamp(sweep * 0.65, 0.0, 0.65));

		float glow_a = clamp((outer + sweep + fill) * pulse * edge_fade, 0.0, 0.86);
		float dk_a = outer_dark * edge_fade;
		out_rgb = min(vec3(0.018, 0.008, 0.006) * dk_a + col * glow_a, vec3(1.14, 0.56, 0.10));
		out_a = clamp(max(dk_a, glow_a * 0.60), 0.0, 0.86);
	} else if (mode < 0.82) {
		// 0.66: Taut swinging forged-iron grapple chain strip (alternating oval & edge-on links)
		float px = (UV.x - 0.5) * 2.0;
		float chain_len = max(0.25, extra);
		float v_link = UV.y * chain_len * 4.2;
		float cell_a = fract(v_link) - 0.5;
		float cell_b = fract(v_link + 0.5) - 0.5;

		float r_oval = length(vec2(px * 1.16, cell_a * 2.04));
		float oval_m = (1.0 - smoothstep(0.68, 0.92, r_oval)) * smoothstep(0.22, 0.46, r_oval);
		float oval_hi = sband(r_oval, 0.58, 0.18) * oval_m;

		float bar_x = 1.0 - smoothstep(0.18, 0.38, abs(px));
		float bar_y = 1.0 - smoothstep(0.32, 0.46, abs(cell_b));
		float bar_m = bar_x * bar_y;
		float bar_hi = (1.0 - smoothstep(0.02, 0.18, abs(px + 0.06))) * bar_m;

		float end_fade = smoothstep(0.0, 0.14, UV.y) * (1.0 - smoothstep(0.98, 1.0, UV.y));
		float link_a = clamp(max(oval_m, bar_m * 0.98) * end_fade, 0.0, 0.96);

		float spec = clamp(max(oval_hi * (0.55 - px * 0.35), bar_hi * 0.78), 0.0, 1.0);
		vec3 iron_dark = vec3(0.024, 0.027, 0.034);
		vec3 iron_edge = vec3(0.11, 0.12, 0.14);
		vec3 warm_bounce = vec3(0.42, 0.16, 0.035) * (0.18 + 0.56 * prog) * smoothstep(-0.2, 0.9, px * 0.5 + 0.5);
		vec3 col = mix(iron_dark, iron_edge, spec) + warm_bounce * (0.30 + 0.70 * spec);

		out_rgb = min(col * link_a, vec3(0.34, 0.25, 0.18));
		out_a = link_a;
	} else {
		// 1.0: Heavy fractured obsidian-slag root crust ring ("CAST IN IRON!")
		vec2 p = (UV - 0.5) * 2.0;
		float r = length(p);
		float ang = atan(p.y, p.x + 0.00001) + extra;
		float jag = sin(ang * 5.0 + 0.7) * 0.10 + cos(ang * 9.0 - 1.3) * 0.06 + sin(ang * 13.0 + 0.4) * 0.03;
		float rw = r + jag;

		float crust_in = smoothstep(0.26, 0.36, rw);
		float crust_out = 1.0 - smoothstep(0.74, 0.90, rw);
		float crust_m = crust_in * crust_out * (1.0 - smoothstep(0.92, 0.99, r));

		// Chunky irregular radial magma fissure veins breaking through blackened cast-iron collar
		float warp_a = ang + sin(r * 11.0 + ang * 3.0) * 0.22 + cos(r * 17.0 - ang * 2.0) * 0.10;
		float f1 = 1.0 - smoothstep(0.03, 0.16, abs(sin(warp_a * 4.5 + 0.3)));
		float f2 = (1.0 - smoothstep(0.02, 0.12, abs(cos(warp_a * 7.5 - r * 3.2)))) * smoothstep(0.38, 0.66, rw);
		float ring_crack = sband(rw, 0.58 + sin(ang * 6.0) * 0.06, 0.055) * (0.45 + 0.55 * sin(ang * 5.0 - 0.9));
		float fissures = clamp(max(max(f1, f2 * 0.90), ring_crack), 0.0, 1.0);

		float cool = 1.0 - prog * 0.40;
		float fade_end = 1.0 - smoothstep(0.80, 1.0, prog);
		float fade_in = mix(0.45, 1.0, smoothstep(0.0, 0.08, prog));
		float env = fade_in * fade_end;

		float pulse = 0.84 + 0.16 * sin(t * mix(5.0, 11.0, prog) + ang * 2.0);
		float inner_rim = sband(rw, 0.38, 0.075) * 0.92;
		float outer_rim = sband(rw, 0.78, 0.065) * 0.38;
		float glow = clamp((fissures * 1.10 + inner_rim + outer_rim) * cool * pulse, 0.0, 1.0);

		vec3 c_slag = vec3(0.015, 0.010, 0.010);
		vec3 c_bevel = vec3(0.09, 0.06, 0.05);
		vec3 c_crim = vec3(0.96, 0.13, 0.012);
		vec3 c_orng = vec3(1.26, 0.50, 0.035);
		float plate_hi = smoothstep(0.42, 0.72, rw) * (1.0 - fissures) * (0.4 + 0.6 * sin(ang * 5.0 + 1.1));
		vec3 col = mix(c_slag, c_bevel, plate_hi * 0.55);
		col = mix(col, c_crim, smoothstep(0.20, 0.52, glow));
		col = mix(col, c_orng, smoothstep(0.52, 0.92, glow));

		float body_a = clamp(crust_m * env * 0.96, 0.0, 0.96);
		float add_m = smoothstep(0.45, 0.92, glow) * 0.34;
		out_rgb = min(col * body_a, vec3(1.16, 0.56, 0.10));
		out_a = body_a * (1.0 - add_m);
	}

	ALBEDO = out_rgb;
	ALPHA = clamp(out_a, 0.0, 0.98);
}
"""
	_shared_pour_fx_shader = sh
	return sh


# ==============================================================================
# Spatial & VFX Helpers
# ==============================================================================

func _make_axial_ribbon_xform(top_3d: Vector3, bot_3d: Vector3, width: float) -> Transform3D:
	var axis_w: Vector3 = top_3d - bot_3d
	var len_y: float = maxf(0.05, axis_w.length())
	var up_dir: Vector3 = axis_w / len_y
	var ref_v: Vector3 = Vector3.BACK if absf(up_dir.z) < 0.92 else Vector3.RIGHT
	var right_dir: Vector3 = up_dir.cross(ref_v).normalized()
	var fwd_dir: Vector3 = right_dir.cross(up_dir).normalized()
	var w: float = maxf(0.04, width)
	var mid: Vector3 = (top_3d + bot_3d) * 0.5
	return Transform3D(Basis(right_dir * w, up_dir * len_y, fwd_dir * w), mid)


func _make_valid_aabb(b_min: Vector3, b_max: Vector3) -> AABB:
	var sz: Vector3 = b_max - b_min
	sz.x = maxf(sz.x, 0.1)
	sz.y = maxf(sz.y, 0.1)
	sz.z = maxf(sz.z, 0.1)
	return AABB(b_min, sz)


func _emit_stockade_break_sparks(world_3d: Vector3) -> void:
	if not is_instance_valid(_renderer) or not _renderer.has_method("get_wow_vfx"):
		return
	var vfx_v: Variant = _renderer.call("get_wow_vfx")
	if is_instance_valid(vfx_v) and vfx_v is Node and (vfx_v as Node).has_method("spawn_spark_burst"):
		(vfx_v as Node).call("spawn_spark_burst", world_3d + Vector3(0.0, 0.95, 0.0), Vector3.UP, 10, Color(0.98, 0.80, 0.36))
