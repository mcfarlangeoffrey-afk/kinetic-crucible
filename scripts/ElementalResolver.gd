extends RefCounted
class_name ElementalResolver

## Kinetic Crucible — Elemental Chemistry, Mass-Conserving Fluids, Thermal Reactions & Conduction
## Owns surface rendering/syncing, dormant fluid wake-ups, oil cask fuses/ruptures, thermal shifts,
## travelling oil fire wavefronts, fire explosions, anvil/wet lightning conduction, waves, gusts,
## gravity fluid simulation, buoyancy drift, steam/smoke ticking, and flammability spread.

const TILE_SIZE := 48
const FluidPhys = preload("res://scripts/FluidPhysics.gd")
const KineticPhys = preload("res://scripts/KineticPhysics.gd")

var m: Node2D
var _shared_surf_mats: Dictionary = {}
var _casting_bed_igniting: Dictionary = {}
var _wow_in_fire_hook: bool = false
var _warplate_arc_fx_ms: Dictionary = {}

func _notify_wow_fire(p: Vector2i) -> void:
	if _wow_in_fire_hook or m == null:
		return
	var w_f: Variant = m.get("wow")
	if w_f == null or not is_instance_valid(w_f) or not (w_f as Object).has_method("on_fire_at_tile"):
		return
	_wow_in_fire_hook = true
	(w_f as Object).call("on_fire_at_tile", p)
	_wow_in_fire_hook = false

func _init(host: Node2D) -> void:
	m = host

func _elev_delta_from_player(tp: Vector2i) -> int:
	if m == null or m.player_ent.is_empty():
		return 0
	return m._get_elev(tp) - m._get_elev(m.player_ent.get("pos", Vector2i.ZERO))

func _get_shared_surface_mat(mode: int, nmask: Vector4) -> ShaderMaterial:
	var mbits: int = (1 if nmask.x > 0.5 else 0) | ((1 if nmask.y > 0.5 else 0) << 1) | ((1 if nmask.z > 0.5 else 0) << 2) | ((1 if nmask.w > 0.5 else 0) << 3)
	var key: String = "%d_%d" % [mode, mbits]
	var sh: Shader = m.surface_opaque_shader if m.surface_opaque_shader != null else m.surface_shader
	var cached: ShaderMaterial = _shared_surf_mats.get(key) as ShaderMaterial
	if cached != null and cached.shader == sh:
		return cached
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("surface_mode", mode)
	mat.set_shader_parameter("seed_offset", 0.0)
	mat.set_shader_parameter("neighbor_mask", nmask)
	mat.set_shader_parameter("liquid_depth", 1.0)
	mat.set_shader_parameter("flow_dir", Vector2.ZERO)
	_shared_surf_mats[key] = mat
	return mat

# ------------------------------------------------------------------------------
# Surface Visuals, Shader Uniforms & Dormant Fluid Wake-Up
# ------------------------------------------------------------------------------

func compute_liquid_depth_uniform(p: Vector2i) -> float:
	var v: int = maxi(1, int(m.liquid_volume.get(p, 1)))
	return clampf(0.26 + float(v) * 0.185, 0.32, 1.0)

func compute_flow_dir(p: Vector2i) -> Vector2:
	if m.ramps.has(p):
		var rd: Vector2i = m.ramps[p]
		return Vector2(float(rd.x), float(rd.y)).normalized()
	var cur_e: int = m._get_elev(p)
	var acc := Vector2.ZERO
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var np: Vector2i = p + d
		if m.walls.has(np):
			continue
		if m.doors.has(np) and not bool(m.doors[np].get("open", false)):
			continue
		if m.chasms.has(np) or m._get_elev(np) < cur_e:
			acc += Vector2(float(d.x), float(d.y))
	return acc.normalized() if acc.length() > 0.01 else Vector2.ZERO

func compute_oil_fire_danger(p: Vector2i) -> float:
	if m.burning_oil_water.has(p):
		return 1.0
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var np: Vector2i = p + d
		if str(m.surfaces.get(np, "")) == "BURNING" or m.burning_oil_water.has(np):
			return 1.0
		var e_at: Dictionary = m._get_entity_at(np)
		if not e_at.is_empty() and str(e_at.get("prop_kind", "")) == "BRAZIER":
			return 0.75
	return 0.0

func _is_same_film_or_liquid(p: Vector2i, is_oil_f: bool) -> bool:
	if is_oil_f:
		return str(m.surfaces.get(p, "")) == "OIL" or m.oil_slick.has(p) or m.oil_film.has(p)
	return str(m.surfaces.get(p, "")) == "WET" or m.wet_film.has(p)

func clear_film_visual(p: Vector2i) -> void:
	if m.film_nodes.has(p):
		var raw_fn: Variant = m.film_nodes[p]
		if is_instance_valid(raw_fn):
			(raw_fn as Node).queue_free()
		m.film_nodes.erase(p)

func sync_film_visual(p: Vector2i) -> void:
	if m.walls.has(p) or m.chasms.has(p) or m.surfaces.has(p) or m.surface_layer == null or not is_instance_valid(m.surface_layer):
		clear_film_visual(p)
		return
	var has_of: bool = m.oil_film.has(p) and int(m.oil_film[p]) > 0
	var has_wf: bool = m.wet_film.has(p) and int(m.wet_film[p]) > 0
	if not has_of and not has_wf:
		clear_film_visual(p)
		return
	var is_oil_f: bool = has_of
	var mode_f: int = 10 if is_oil_f else 9
	var str_f: float = clampf(float(m.oil_film[p]) / float(FluidPhys.OIL_FILM_TICKS), 0.14, 1.0) if is_oil_f else clampf(float(m.wet_film[p]) / float(FluidPhys.WET_FILM_TICKS), 0.12, 1.0)
	var cur_e: int = m._get_elev(p)
	var nmask := Vector4(
		1.0 if (_is_same_film_or_liquid(p + Vector2i(-1, 0), is_oil_f) and m._get_elev(p + Vector2i(-1, 0)) == cur_e) else 0.0,
		1.0 if (_is_same_film_or_liquid(p + Vector2i(1, 0), is_oil_f) and m._get_elev(p + Vector2i(1, 0)) == cur_e) else 0.0,
		1.0 if (_is_same_film_or_liquid(p + Vector2i(0, -1), is_oil_f) and m._get_elev(p + Vector2i(0, -1)) == cur_e) else 0.0,
		1.0 if (_is_same_film_or_liquid(p + Vector2i(0, 1), is_oil_f) and m._get_elev(p + Vector2i(0, 1)) == cur_e) else 0.0
	)
	var raw_ex: Variant = m.film_nodes.get(p)
	if is_instance_valid(raw_ex) and raw_ex is Sprite2D:
		var ex_s: Sprite2D = raw_ex
		var ex_m := ex_s.material as ShaderMaterial
		if ex_m != null and int(ex_s.get_meta("film_mode", -1)) == mode_f:
			ex_m.set_shader_parameter("neighbor_mask", nmask)
			ex_m.set_shader_parameter("film_strength", str_f)
			if is_oil_f:
				ex_m.set_shader_parameter("fire_danger", compute_oil_fire_danger(p))
			return
		ex_s.queue_free()
		m.film_nodes.erase(p)
	if m.surface_shader == null:
		return
	var spr := Sprite2D.new()
	spr.set_meta("film_mode", mode_f)
	spr.texture = m.art.surf_ice_tex
	spr.position = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(cur_e))
	spr.z_index = 3 if cur_e >= 2 else (0 if cur_e == 1 else -1)
	spr.scale = Vector2(1.34, 1.34)
	var mat := ShaderMaterial.new()
	mat.shader = m.surface_opaque_shader if (is_oil_f and m.surface_opaque_shader != null) else m.surface_shader
	mat.set_shader_parameter("surface_mode", mode_f)
	mat.set_shader_parameter("seed_offset", float(p.x * 1.7 + p.y * 2.9))
	mat.set_shader_parameter("neighbor_mask", nmask)
	mat.set_shader_parameter("film_strength", str_f)
	mat.set_shader_parameter("liquid_depth", 0.25)
	if is_oil_f:
		mat.set_shader_parameter("fire_danger", compute_oil_fire_danger(p))
	spr.material = mat
	m.surface_layer.add_child(spr)
	m.film_nodes[p] = spr
	if not m.explored_tiles.is_empty():
		spr.visible = m.explored_tiles.has(p)
		spr.modulate = Color.WHITE if m.visible_tiles.has(p) else Color(0.28, 0.32, 0.44, 1.0)

func clear_oil_water_flames(p: Vector2i) -> void:
	if m.oil_water_flame_nodes.has(p):
		var raw_on: Variant = m.oil_water_flame_nodes[p]
		if is_instance_valid(raw_on):
			(raw_on as Node).queue_free()
		m.oil_water_flame_nodes.erase(p)

func spawn_oil_water_flames(p: Vector2i) -> void:
	clear_oil_water_flames(p)
	if m.surface_layer == null or not is_instance_valid(m.surface_layer):
		return
	var cur_e: int = m._get_elev(p)
	var root := Node2D.new()
	root.position = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(cur_e))
	root.z_index = 4 if cur_e >= 2 else 1
	var gf: Sprite2D = m._make_fire_flame_sprite(Vector2(36.0, 36.0), m.rng.randf_range(0.0, 90.0), 3.1, 0.78)
	gf.position = Vector2(m.rng.randf_range(-6.0, 6.0), -8.0)
	root.add_child(gf)
	var emb := CPUParticles2D.new()
	emb.position = Vector2(0.0, -6.0)
	emb.texture = m.art.ember_tex
	emb.amount = 4
	emb.lifetime = 0.80
	emb.direction = Vector2(0.10, -1.0)
	emb.spread = 28.0
	emb.initial_velocity_min = 16.0
	emb.initial_velocity_max = 34.0
	emb.gravity = Vector2(2.0, -14.0)
	emb.scale_amount_min = 0.16
	emb.scale_amount_max = 0.32
	emb.color_ramp = m._make_ember_gradient()
	root.add_child(emb)
	m.surface_layer.add_child(root)
	m.oil_water_flame_nodes[p] = root
	if not m.explored_tiles.is_empty():
		root.visible = m.explored_tiles.has(p)
		root.modulate = Color.WHITE if m.visible_tiles.has(p) else Color(0.28, 0.32, 0.44, 1.0)

func compute_neighbor_mask(p: Vector2i, kind: String) -> Vector4:
	var cur_se: int = m._get_elev(p)
	return Vector4(
		1.0 if (str(m.surfaces.get(p + Vector2i(-1, 0), "")) == kind and m._get_elev(p + Vector2i(-1, 0)) == cur_se) else 0.0,
		1.0 if (str(m.surfaces.get(p + Vector2i(1, 0), "")) == kind and m._get_elev(p + Vector2i(1, 0)) == cur_se) else 0.0,
		1.0 if (str(m.surfaces.get(p + Vector2i(0, -1), "")) == kind and m._get_elev(p + Vector2i(0, -1)) == cur_se) else 0.0,
		1.0 if (str(m.surfaces.get(p + Vector2i(0, 1), "")) == kind and m._get_elev(p + Vector2i(0, 1)) == cur_se) else 0.0
	)

func sync_surface_visual(p: Vector2i) -> void:
	if m.chasms.has(p):
		clear_film_visual(p)
		clear_oil_water_flames(p)
		return
	var kind: String = str(m.surfaces.get(p, ""))
	if kind == "":
		if m.surface_nodes.has(p) and is_instance_valid(m.surface_nodes[p]):
			m.surface_nodes[p].queue_free()
		m.surface_nodes.erase(p)
		clear_oil_water_flames(p)
		sync_film_visual(p)
		return
	clear_film_visual(p)
	if m.surface_nodes.has(p) and is_instance_valid(m.surface_nodes[p]) and m.surface_nodes[p] is Sprite2D:
		var spr: Sprite2D = m.surface_nodes[p]
		var mat := spr.material as ShaderMaterial
		if mat != null and str(spr.get_meta("surface_kind", "")) == kind:
			var nm_u: Vector4 = compute_neighbor_mask(p, kind)
			if kind in ["ICE", "BURNING", "STEAM", "SMOKE", "SCALDING_STEAM"]:
				var smode: int = 0 if kind == "ICE" else (3 if kind == "BURNING" else (4 if kind == "STEAM" else (5 if kind == "SMOKE" else 7)))
				spr.material = _get_shared_surface_mat(smode, nm_u)
				return
			mat.set_shader_parameter("neighbor_mask", nm_u)
			if kind == "WET" or kind == "OIL" or kind == "ACID":
				mat.set_shader_parameter("liquid_depth", compute_liquid_depth_uniform(p))
				mat.set_shader_parameter("flow_dir", compute_flow_dir(p))
			if kind == "OIL":
				mat.set_shader_parameter("fire_danger", compute_oil_fire_danger(p))
			elif kind == "WET":
				var slk_v: float = clampf(float(m.oil_slick.get(p, 0)) / 3.0, 0.0, 1.0) if m.oil_slick.has(p) else 0.0
				mat.set_shader_parameter("oil_slick_amt", slk_v)
				mat.set_shader_parameter("oil_burn_amt", 1.0 if m.burning_oil_water.has(p) else 0.0)
				mat.set_shader_parameter("fire_danger", compute_oil_fire_danger(p) if slk_v > 0.01 else 0.0)
			return
	set_surface(p, kind)

func refresh_surface_neighbors(p: Vector2i) -> void:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var adj: Vector2i = p + d
		if m.chasms.has(adj):
			continue
		if m.surfaces.has(adj):
			sync_surface_visual(adj)
		elif m.wet_film.has(adj) or m.oil_film.has(adj):
			sync_film_visual(adj)

func wake_dormant_fluid(p: Vector2i) -> void:
	if m.dormant_preplaced_fluids.is_empty():
		return
	FluidPhys.wake_dormant_pool(p, m.dormant_preplaced_fluids, m.elevation)

func wake_adjacent_dormant_fluids(p: Vector2i) -> void:
	if m.dormant_preplaced_fluids.is_empty():
		return
	var pe: int = m._get_elev(p)
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var np: Vector2i = p + d
		if m.dormant_preplaced_fluids.has(np) and m._get_elev(np) >= pe:
			FluidPhys.wake_dormant_pool(np, m.dormant_preplaced_fluids, m.elevation)

func clear_surface_at(p: Vector2i) -> void:
	wake_dormant_fluid(p)
	m.surfaces.erase(p)
	m.liquid_volume.erase(p)
	m.oil_slick.erase(p)
	m.burning_oil_water.erase(p)
	clear_oil_water_flames(p)
	m.frozen_volume.erase(p)
	m.burn_timers.erase(p)
	m.burn_created_turn.erase(p)
	m.burn_fuel_timers.erase(p)
	m.steam_timers.erase(p)
	m._fade_waterfalls_from(p)
	if not m.chasms.has(p) and m.surface_nodes.has(p) and is_instance_valid(m.surface_nodes[p]):
		m.surface_nodes[p].queue_free()
		m.surface_nodes.erase(p)
	sync_film_visual(p)
	refresh_surface_neighbors(p)

func _stamp_burn_turn(p: Vector2i) -> void:
	if not m.burn_created_turn.has(p):
		m.burn_created_turn[p] = (m.turn_num - 1) if bool(m.get("in_enemy_turn")) else m.turn_num

func set_surface(p: Vector2i, kind: String, silent_init: bool = false) -> void:
	if m.walls.has(p) or m.chasms.has(p):
		return
	wake_dormant_fluid(p)
	m.surfaces[p] = kind
	if kind != "BURNING":
		m.burn_timers.erase(p)
		m.burn_created_turn.erase(p)
		m.burn_fuel_timers.erase(p)
		# Water/Steam/Ice immediately douses a burning wooden bridge so its 3D flames extinguish cleanly!
		if kind in ["WET", "STEAM", "SCALDING_STEAM", "ICE"] and m.wooden_bridges.has(p):
			var wb_d: Dictionary = m.wooden_bridges[p]
			if int(wb_d.get("burning", 0)) > 0:
				wb_d["burning"] = 0
				var raw_wbn: Variant = wb_d.get("node")
				if is_instance_valid(raw_wbn):
					(raw_wbn as CanvasItem).modulate = Color.WHITE
	else:
		_stamp_burn_turn(p)
	if kind != "WET":
		m.oil_slick.erase(p)
		m.burning_oil_water.erase(p)
		clear_oil_water_flames(p)
	if kind == "BURNING" or kind == "STEAM" or kind == "SCALDING_STEAM" or kind == "ICE":
		m.wet_film.erase(p)
	if kind == "BURNING" or kind == "ICE":
		m.oil_film.erase(p)
	clear_film_visual(p)
	if kind != "WET" and kind != "OIL" and kind != "ACID":
		m.liquid_volume.erase(p)
		m._fade_waterfalls_from(p)
	else:
		if not m.liquid_volume.has(p) or int(m.liquid_volume[p]) <= 0:
			m.liquid_volume[p] = 1
		if kind == "WET":
			m._fade_waterfalls_from(p, "OIL")
		elif kind == "OIL":
			m._fade_waterfalls_from(p, "WET")
	if kind != "ICE":
		m.frozen_volume.erase(p)
	if m.surface_nodes.has(p) and is_instance_valid(m.surface_nodes[p]):
		m.surface_nodes[p].queue_free()

	var mode: int = -1
	match kind:
		"ICE": mode = 0
		"OIL": mode = 1
		"WET": mode = 2
		"BURNING":
			mode = 3
			var has_carp_b: bool = m.is_flammable_carpet_at(p)
			if has_carp_b and not m.burn_fuel_timers.has(p):
				m.burn_fuel_timers[p] = 3
			if has_carp_b:
				m.mark_carpet_burn_dirty()
			if not m.burn_timers.has(p):
				var base_burn: int = 5 if has_carp_b else 4
				var b_dur: int = 8 if m._has_passive("PYRO_ALCHEMIST") else base_burn
				if m._has_relic("RELIC_NAPALM_PITCH"):
					b_dur += 3
				m.burn_timers[p] = b_dur
		"STEAM": mode = 4
		"SMOKE": mode = 5
		"ACID": mode = 6
		"SCALDING_STEAM": mode = 7

	if mode >= 0 and m.surface_shader != null:
		var spr := Sprite2D.new()
		spr.set_meta("surface_kind", kind)
		spr.texture = m.art.surf_ice_tex
		spr.position = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(m._get_elev(p)))
		spr.z_index = 3 if m._get_elev(p) >= 2 else (0 if m._get_elev(p) == 1 else -1)
		spr.scale = Vector2(1.34, 1.34)
		var nmask_s: Vector4 = compute_neighbor_mask(p, kind)
		var mat: ShaderMaterial
		if kind in ["ICE", "BURNING", "STEAM", "SMOKE", "SCALDING_STEAM"]:
			mat = _get_shared_surface_mat(mode, nmask_s)
		else:
			mat = ShaderMaterial.new()
			var use_refract: bool = (mode == 2)
			mat.shader = m.surface_shader if (use_refract or m.surface_opaque_shader == null) else m.surface_opaque_shader
			mat.set_shader_parameter("surface_mode", mode)
			mat.set_shader_parameter("seed_offset", float(p.x * 1.7 + p.y * 2.9))
			mat.set_shader_parameter("neighbor_mask", nmask_s)
			if kind == "WET" or kind == "OIL" or kind == "ACID":
				mat.set_shader_parameter("liquid_depth", compute_liquid_depth_uniform(p))
				mat.set_shader_parameter("flow_dir", compute_flow_dir(p))
				if kind == "OIL":
					mat.set_shader_parameter("fire_danger", compute_oil_fire_danger(p))
				elif kind == "WET":
					var slk_v2: float = clampf(float(m.oil_slick.get(p, 0)) / 3.0, 0.0, 1.0) if m.oil_slick.has(p) else 0.0
					mat.set_shader_parameter("oil_slick_amt", slk_v2)
					mat.set_shader_parameter("oil_burn_amt", 1.0 if m.burning_oil_water.has(p) else 0.0)
					mat.set_shader_parameter("fire_danger", compute_oil_fire_danger(p) if slk_v2 > 0.01 else 0.0)
			else:
				mat.set_shader_parameter("liquid_depth", 1.0)
				mat.set_shader_parameter("flow_dir", Vector2.ZERO)
		spr.material = mat
		var is_3d_active_s: bool = (m.diorama_3d != null and m.diorama_3d.active)
		if kind == "BURNING" and not is_3d_active_s:
			var inv_sc: float = 1.0 / 1.34
			var w_base: float = m.rng.randf_range(32.0, 42.0) * inv_sc
			var h_base: float = m.rng.randf_range(30.0, 40.0) * inv_sc
			var gf: Sprite2D = m._make_fire_flame_sprite(Vector2(w_base, h_base), 0.0, 3.0, 0.50)
			gf.position = Vector2(m.rng.randf_range(-8.0, 8.0), m.rng.randf_range(-10.0, 6.0))
			gf.z_index = 5
			spr.add_child(gf)
			if ((p.x + p.y) % 2) == 0:
				var w2: float = m.rng.randf_range(26.0, 34.0) * inv_sc
				var h2: float = m.rng.randf_range(24.0, 34.0) * inv_sc
				var gf2: Sprite2D = m._make_fire_flame_sprite(Vector2(w2, h2), 0.0, 3.0, 0.50)
				var flank_x: float = m.rng.randf_range(6.0, 12.0) * (1.0 if ((p.x * 3 + p.y) % 2 == 0) else -1.0)
				var flank_y: float = m.rng.randf_range(-10.0, 8.0)
				gf2.position = Vector2(flank_x, flank_y)
				gf2.z_index = 5
				spr.add_child(gf2)
			if ((p.x + p.y * 2) % 5) == 0:
				var active_fire_lights: int = 0
				for fp_l in m.surface_nodes.keys():
					if str(m.surfaces.get(fp_l, "")) == "BURNING" and is_instance_valid(m.surface_nodes[fp_l]) and (m.surface_nodes[fp_l] as Node).get_meta("has_fire_light", false):
						active_fire_lights += 1
				if active_fire_lights < 2:
					var flt := PointLight2D.new()
					flt.texture = m.light_tex
					flt.color = Color("#ff7b28")
					flt.energy = 0.68
					flt.texture_scale = 2.20
					flt.height = 24.0
					flt.shadow_enabled = false
					spr.add_child(flt)
					spr.set_meta("has_fire_light", true)
				elif m.light_tex != null and m.add_blend_mat != null:
					var fhalo := Sprite2D.new()
					fhalo.texture = m.light_tex
					fhalo.material = m.add_blend_mat
					fhalo.modulate = Color(1.0, 0.50, 0.16, 0.28)
					fhalo.scale = Vector2(0.50, 0.50)
					fhalo.z_index = 4
					spr.add_child(fhalo)
			if ((p.x + p.y * 2) % 6) == 0:
				var f_emb := CPUParticles2D.new()
				f_emb.position = Vector2(0.0, -4.0)
				f_emb.texture = m.art.ember_tex
				f_emb.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
				f_emb.emission_rect_extents = Vector2(16.0, 6.0)
				f_emb.amount = 3
				f_emb.lifetime = 0.85
				f_emb.direction = Vector2(0.10, -1.0)
				f_emb.spread = 28.0
				f_emb.initial_velocity_min = 14.0
				f_emb.initial_velocity_max = 32.0
				f_emb.gravity = Vector2(3.0, -14.0)
				f_emb.scale_amount_min = 0.14
				f_emb.scale_amount_max = 0.28
				f_emb.color_ramp = m._make_ember_gradient()
				spr.add_child(f_emb)
				var f_smk := CPUParticles2D.new()
				f_smk.position = Vector2(0.0, -14.0)
				f_smk.texture = m.art.ember_tex
				f_smk.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
				f_smk.emission_rect_extents = Vector2(14.0, 5.0)
				f_smk.amount = 2
				f_smk.lifetime = 1.15
				f_smk.direction = Vector2(0.14, -1.0)
				f_smk.spread = 24.0
				f_smk.initial_velocity_min = 8.0
				f_smk.initial_velocity_max = 18.0
				f_smk.gravity = Vector2(3.0, -7.0)
				f_smk.scale_amount_min = 0.50
				f_smk.scale_amount_max = 1.05
				f_smk.color_ramp = m._make_smoke_gradient()
				spr.add_child(f_smk)
		m.add_batched_surface_sprite(spr, kind)
		m.surface_nodes[p] = spr
	else:
		var rect := ColorRect.new()
		rect.position = Vector2(p.x * TILE_SIZE + 2, p.y * TILE_SIZE + 2)
		rect.size = Vector2(TILE_SIZE - 5, TILE_SIZE - 5)
		rect.color = Color(0.58, 0.64, 0.72, 0.55) if kind == "SMOKE" else Color(1, 1, 1, 0.2)
		m.surface_layer.add_child(rect)
		m.surface_nodes[p] = rect
	if not m.explored_tiles.is_empty() and m.surface_nodes.has(p) and is_instance_valid(m.surface_nodes[p]):
		var sn_fov: CanvasItem = m.surface_nodes[p]
		sn_fov.visible = m.explored_tiles.has(p)
		sn_fov.modulate = Color.WHITE if m.visible_tiles.has(p) else Color(0.28, 0.32, 0.44, 1.0)
	if m.has_method("is_tile_hot_casting_bed") and m.is_tile_hot_casting_bed(p):
		if kind == "WET":
			var is_silent: bool = silent_init or bool(m.get("_silent_floor_init"))
			if m.quench_casting_bed(p, is_silent) and not is_silent and m.has_method("record_chain_event"):
				m.record_chain_event("CASTING_BED_QUENCH", {"pos": p})
				m.record_chain_event("STEAM_ERUPTION", {"pos": p, "source": "CASTING_BED"})
		elif kind == "OIL" and not _casting_bed_igniting.has(p):
			_casting_bed_igniting[p] = true
			m._spawn_popup(p, "MOLTEN FLASH!", Color("#fb923c"))
			m._log("🔥 Oil flashed into flames on contact with the white-hot Casting Bed!")
			ignite_connected_oil(p, 12)
			_casting_bed_igniting.erase(p)
	if kind == "BURNING":
		_notify_wow_fire(p)

# ------------------------------------------------------------------------------
# Oil Cask Fuses, Ruptures & Buoyancy
# ------------------------------------------------------------------------------

func ignite_oil_cask_fuse(cask: Dictionary) -> void:
	if int(cask.get("fuse_turns", 0)) > 0:
		return
	cask["fuse_turns"] = 2
	var cp: Vector2i = cask["pos"]
	if cask.get("node") != null and is_instance_valid(cask["node"]):
		var cn: Node2D = cask["node"]
		var bf: Sprite2D = m._make_fire_flame_sprite(Vector2(44.0, 50.0), m.rng.randf_range(0.0, 60.0), 4.0, 0.95)
		bf.position = Vector2(0.0, -28.0)
		bf.z_index = 10
		cn.add_child(bf)
		cask["fuse_flame"] = bf
	if m.sfx != null:
		m.sfx.play_steam(1, m._grid_to_world(cp))
	m._spawn_hit_sparks(cp, Color("#fb923c"), 12)
	m._spawn_popup(cp, "🔥 BARREL ON FIRE! (1t!)", Color("#fde047"))
	m._log("🔥 The Oil Cask caught fire! It's going to blow next turn — get clear!")

func quench_oil_cask_fuse(cask: Dictionary) -> void:
	if int(cask.get("fuse_turns", 0)) <= 0:
		return
	cask["fuse_turns"] = 0
	if cask.get("fuse_flame") != null and is_instance_valid(cask["fuse_flame"]):
		cask["fuse_flame"].queue_free()
		cask["fuse_flame"] = null
	if m.sfx != null:
		m.sfx.play_steam(1, m._grid_to_world(cask["pos"]))
	m._spawn_hit_sparks(cask["pos"], Color("#e2e8f0"), 10)
	m._spawn_popup(cask["pos"], "☁ FUSE QUENCHED!", Color("#e2e8f0"))
	m._log("☁ Water doused the burning Oil Cask fuse just in time!")

func rupture_oil_cask_at(ent: Dictionary, cp: Vector2i, end_turn: bool = false) -> void:
	if ent.is_empty() or bool(ent.get("ruptured", false)):
		return
	ent["ruptured"] = true
	ent["dead_handled"] = true
	var cask_elev: int = m._get_elev(cp)
	var ignite_pt := Vector2i(-1, -1)
	var was_burning_fuse: bool = (int(ent.get("fuse_turns", 0)) > 0)
	ent["hp"] = 0
	var raw_old: Variant = ent.get("node")
	var old_node: Node2D = raw_old if is_instance_valid(raw_old) else null
	ent["node"] = null
	m.entities.erase(ent)
	if m.is_sandbox_mode and m.sandbox != null:
		m.sandbox.on_entity_destroyed(ent)
	var defer_visual: bool = (m.director != null and not m.director.instant_mode and m.director.is_playing)
	if defer_visual:
		var shatter_world: Vector2 = m._grid_to_world(cp) + Vector2(0.0, m._elev_y_offset(cask_elev))
		m.director.enqueue(func():
			if old_node != null and is_instance_valid(old_node):
				old_node.queue_free()
			m._spawn_wood_splinters(cp)
			m.sfx.play_at("cask_shatter", m._grid_to_world(cp), -7.5)
		, 0.08, shatter_world)
	else:
		if old_node != null and is_instance_valid(old_node):
			old_node.queue_free()
		m._spawn_wood_splinters(cp)

	var spilled: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var tp := cp + Vector2i(dx, dy)
			if m.walls.has(tp) or m.chasms.has(tp) or m._get_elev(tp) > cask_elev:
				continue
			if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
				continue
			if str(m.surfaces.get(tp, "")) == "ICE":
				continue
			var cur_s: String = str(m.surfaces.get(tp, ""))
			var e_at: Dictionary = m._get_entity_at(tp)
			if cur_s == "BURNING" or m.burning_oil_water.has(tp) or (not e_at.is_empty() and str(e_at.get("prop_kind", "")) == "BRAZIER"):
				ignite_pt = tp
			var add_o: int = 3 if (dx == 0 and dy == 0) else 2
			if cur_s == "WET":
				# Oil is lighter than Water: spilled Oil FLOATS directly on top of the Water!
				m.oil_slick[tp] = int(m.oil_slick.get(tp, 0)) + add_o
				m.oil_film.erase(tp)
			elif cur_s == "OIL":
				m.liquid_volume[tp] = int(m.liquid_volume.get(tp, 1)) + add_o
			else:
				m.surfaces[tp] = "OIL"
				m.liquid_volume[tp] = add_o
			if not spilled.has(tp):
				spilled.append(tp)
	for tp in spilled:
		if m.surfaces.has(tp):
			set_surface(tp, str(m.surfaces[tp]))
	for tp in spilled:
		if m.surfaces.has(tp):
			refresh_surface_neighbors(tp)
		var sp_ent: Dictionary = m._get_entity_at(tp)
		if not sp_ent.is_empty() and str(sp_ent.get("prop_kind", "")) == "OIL_CASK":
			sync_cask_buoyancy(sp_ent)
	if not defer_visual:
		m.sfx.play_at("cask_shatter", m._grid_to_world(cp), -7.5)
	if m.has_method("record_chain_event"):
		m.record_chain_event("OIL_CASK_RUPTURE", {"pos": cp, "entity": ent, "burning": was_burning_fuse or ignite_pt != Vector2i(-1, -1)})
	if was_burning_fuse or ignite_pt != Vector2i(-1, -1):
		m.combo.register_link("RUPTURE IGNITION")
		ignite_connected_oil(cp if ignite_pt == Vector2i(-1, -1) else ignite_pt, 14)
	else:
		m._spawn_popup(cp, "🛢 OIL SPILLED!", Color("#a855f7"))
		m._log("🛢 Ruptured the Oil Cask into a volatile Oil slick — it drains downhill & ignites on Fire!")
	if m.realtime_mode and m.realtime != null and m.realtime.has_method("trigger_fluid_micro_wake"):
		m.realtime.trigger_fluid_micro_wake(cp)
	if end_turn:
		m._end_player_turn()

func spill_oil_cask(ent: Dictionary) -> void:
	rupture_oil_cask_at(ent, ent["pos"], true)

func sync_cask_buoyancy(ent: Dictionary) -> bool:
	if ent.is_empty() or str(ent.get("prop_kind", "")) != "OIL_CASK":
		return false
	var ep: Vector2i = ent["pos"]
	var is_wet_here: bool = (str(m.surfaces.get(ep, "")) == "WET")
	var f_thresh: int = 3 if m._get_elev(ep) <= 0 else 4
	var should_float: bool = is_wet_here and int(m.liquid_volume.get(ep, 0)) >= f_thresh
	var was_float: bool = bool(ent.get("floating", false))
	if should_float and not was_float:
		ent["floating"] = true
		if ent.get("prop_rig3d") != null and is_instance_valid(ent["prop_rig3d"]):
			ent["prop_rig3d"].set_floating(true)
		return true
	elif not should_float and was_float:
		ent["floating"] = false
		if ent.get("prop_rig3d") != null and is_instance_valid(ent["prop_rig3d"]):
			ent["prop_rig3d"].set_floating(false)
		if ent.get("sprite") != null and is_instance_valid(ent["sprite"]):
			var bsp: Sprite2D = ent["sprite"]
			bsp.rotation_degrees = 0.0
	return false

# ------------------------------------------------------------------------------
# Thermal Chemistry, Fire Wavefronts & Explosions
# ------------------------------------------------------------------------------

func melt_ice_patch(center: Vector2i) -> void:
	m.combo.register_link("THERMAL THAW")
	if m.sfx != null:
		m.sfx.play_at("ice", m._grid_to_world(center), -4.0)
	m._spawn_popup(center, "💧 ICE MELTED!", Color("#7dd3fc"))
	var melted: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var tp := center + Vector2i(dx, dy)
			if str(m.surfaces.get(tp, "")) == "ICE":
				m.surfaces[tp] = "WET"
				m.liquid_volume[tp] = int(m.frozen_volume.get(tp, 2))
				m.frozen_volume.erase(tp)
				melted.append(tp)
	for tp in melted:
		set_surface(tp, "WET")
		wake_adjacent_dormant_fluids(tp)
	for tp in melted:
		refresh_surface_neighbors(tp)
		m._spawn_hit_sparks(tp, Color("#e0f2fe"), 6)
		var melt_ent: Dictionary = m._get_entity_at(tp)
		if not melt_ent.is_empty() and str(melt_ent.get("prop_kind", "")) == "OIL_CASK":
			if sync_cask_buoyancy(melt_ent):
				m._spawn_popup(tp, "🌊 BARREL FLOATING!", Color("#7dd3fc"))
	m.mark_fluid_geom_dirty()
	m._log("💧 Melted %d Ice tile(s) into flowing Water — ready to flow downhill & conduct Lightning!" % melted.size())

func trigger_firestorm_wave(origin: Vector2i, dir: Vector2i) -> void:
	m.combo.register_link("FIRESTORM WAVE")
	if m.sfx != null:
		m.sfx.play_at("fire", m._grid_to_world(origin), -7.5)
	m.shake_strength = maxf(m.shake_strength, 6.2)
	m._spawn_popup(origin, "🔥 FIRESTORM WAVE!", Color("#fde047"))
	m._react_nearby_wall_sconces(origin + dir * 2, "FLARE")

	var jet := CPUParticles2D.new()
	jet.position = m._grid_to_world(origin) + Vector2(0.0, -14.0)
	jet.texture = m.art.ember_tex
	jet.one_shot = true
	jet.explosiveness = 0.72
	jet.amount = 34
	jet.lifetime = 0.48
	jet.direction = Vector2(float(dir.x), float(dir.y))
	jet.spread = 24.0
	jet.initial_velocity_min = 135.0
	jet.initial_velocity_max = 240.0
	jet.scale_amount_min = 0.40
	jet.scale_amount_max = 0.95
	jet.color_ramp = m._make_ember_gradient()
	m.fx_layer.add_child(jet)
	jet.emitting = true
	m.get_tree().create_timer(0.75).timeout.connect(jet.queue_free)

	var perp := Vector2i(-dir.y, dir.x)
	var wave_tiles: Array[Vector2i] = []
	for step_i in range(1, 5):
		var center_tp: Vector2i = origin + dir * step_i
		if m.walls.has(center_tp):
			break
		if m.doors.has(center_tp) and not bool(m.doors[center_tp].get("open", false)):
			if str(m.doors[center_tp].get("material", "WOOD")) == "WOOD":
				set_surface(center_tp, "BURNING")
				m.burn_fuel_timers[center_tp] = 2
				m.combo.register_link("WOOD DOOR LIT")
				m._spawn_popup(center_tp, "🔥 DOOR IGNITED!", Color("#fb923c"))
			break
		var spread_w: int = 0 if step_i == 1 else 1
		for side in range(-spread_w, spread_w + 1):
			var tp: Vector2i = center_tp + perp * side
			if m.walls.has(tp) or m.chasms.has(tp):
				continue
			if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
				if str(m.doors[tp].get("material", "WOOD")) == "WOOD":
					set_surface(tp, "BURNING")
					m.burn_fuel_timers[tp] = 2
					m._spawn_popup(tp, "🔥 DOOR IGNITED!", Color("#fb923c"))
				continue
			apply_thermal_to_tile(tp, 2, false)
			wave_tiles.append(tp)

	for tp in wave_tiles:
		if m.surfaces.has(tp):
			set_surface(tp, str(m.surfaces[tp]))
	for tp in wave_tiles:
		if m.surfaces.has(tp):
			refresh_surface_neighbors(tp)
		var v: Dictionary = m._get_entity_at(tp)
		if not v.is_empty() and v["kind"] == "MONSTER":
			m._damage_entity(v, 9, Color("#fb923c"), "🔥 WAVE -9")
			if int(v["hp"]) > 0:
				m._slide_entity(v, dir, 2)
		elif not v.is_empty() and str(v.get("prop_kind", "")) == "OIL_CASK":
			m.combo.register_link("CASK CHAIN")
			detonate_oil_cask(v, 1, 13)

func apply_thermal_to_tile(p: Vector2i, delta_temp: int, render_now: bool = true) -> void:
	if m.walls.has(p) or m.chasms.has(p):
		return
	var cur_s: String = str(m.surfaces.get(p, ""))
	var ent: Dictionary = m._get_entity_at(p)
	var has_bz: bool = (not ent.is_empty() and str(ent.get("prop_kind", "")) == "BRAZIER")
	if delta_temp > 0:
		_notify_wow_fire(p)

	if delta_temp > 0 and m.air_gases.has(p):
		detonate_explosive_gas(p, 12)
		return
	if delta_temp > 0 and (m.oil_slick.has(p) or m.oil_film.has(p)):
		ignite_connected_oil(p, 13)
		return
	if delta_temp > 0 and cur_s == "" and m.wet_film.has(p):
		m.wet_film.erase(p)
		sync_film_visual(p)
		m._spawn_hit_sparks(p, Color("#e2e8f0"), 4)
		if render_now and m.sfx != null:
			m.sfx.play_steam(1, m._grid_to_world(p))
	elif delta_temp < 0 and cur_s == "" and m.wet_film.has(p):
		m.wet_film.erase(p)
		sync_film_visual(p)
	if delta_temp > 0 and not ent.is_empty() and str(ent.get("prop_kind", "")) == "SNUFFED_BRAZIER":
		m._relight_brazier(ent)
	elif delta_temp < 0 and not ent.is_empty() and str(ent.get("prop_kind", "")) == "OIL_CASK" and int(ent.get("fuse_turns", 0)) > 0:
		quench_oil_cask_fuse(ent)

	var out: Dictionary = ThermalPhysics.apply_thermal_delta(cur_s, delta_temp, has_bz)

	if bool(out.get("apply_brittle", false)) and not ent.is_empty() and ent.get("kind") in ["MONSTER", "ALLY"]:
		apply_brittle(ent, 2)

	if bool(out["quench_brazier"]) and has_bz:
		m._snuff_brazier_silent(ent)
		m.combo.register_link("QUENCHED BRAZIER")
		m._spawn_popup(p, "☁ QUENCHED!", Color("#cbd5e1"))

	if bool(out["ignite_oil"]):
		ignite_connected_oil(p, 13)
		return

	var ns: String = str(out["new_surface"])
	var ev: String = str(out["event"])
	if ns != cur_s or ev == "SCALDING_STEAM":
		wake_dormant_fluid(p)
		if cur_s == "ICE":
			wake_adjacent_dormant_fluids(p)
		if cur_s == "BURNING":
			m.burn_timers.erase(p)
			m.burn_created_turn.erase(p)
			m.burn_fuel_timers.erase(p)
		if ns == "":
			clear_surface_at(p)
		else:
			if ns == "ICE" and cur_s == "WET":
				m.frozen_volume[p] = maxi(1, int(m.liquid_volume.get(p, 1)))
				m.liquid_volume.erase(p)
			elif ns == "ICE":
				m.liquid_volume.erase(p)
			elif ns == "WET":
				if cur_s == "ICE":
					m.liquid_volume[p] = int(m.frozen_volume.get(p, 2))
					m.frozen_volume.erase(p)
				elif cur_s == "STEAM" or cur_s == "SCALDING_STEAM":
					m.liquid_volume[p] = 1
				else:
					m.liquid_volume[p] = maxi(1, int(m.liquid_volume.get(p, 1)))
			elif ns == "SCALDING_STEAM":
				m.steam_timers[p] = 2
				m.liquid_volume.erase(p)
				m._spawn_hit_sparks(p, Color("#fb923c"), 8)
				if render_now and m.sfx != null:
					m.sfx.play_steam(2, m._grid_to_world(p))
				m.combo.register_link("SCALDING STEAM")
				m._spawn_popup(p, "♨ SCALDING STEAM!", Color("#fb923c"))
				if m.has_method("record_chain_event"):
					m.record_chain_event("STEAM_ERUPTION", {"pos": p, "source": "SCALDING_STEAM"})
				if not ent.is_empty() and ent["kind"] == "MONSTER":
					ent["alert"] = "HOSTILE"
					m._update_alert_badge(ent)
					m._damage_entity(ent, 6, Color("#fb923c"), "♨ SCALD -6")
			elif ns == "STEAM":
				m.steam_timers[p] = 4
				m.liquid_volume.erase(p)
				m._spawn_hit_sparks(p, Color("#e2e8f0"), 6)
				if render_now and m.sfx != null:
					m.sfx.play_steam(1, m._grid_to_world(p))
				if ev == "EVAPORATE_STEAM" or ev == "FLASH_EVAPORATE":
					m.combo.register_link("STEAM EVAPORATION")
					m._spawn_popup(p, "☁ STEAM!", Color("#e2e8f0"))
				elif ev == "QUENCH_STEAM":
					m.combo.register_link("FIRE QUENCHED")
					m._spawn_popup(p, "☁ QUENCHED!", Color("#e2e8f0"))
				if m.has_method("record_chain_event"):
					m.record_chain_event("STEAM_ERUPTION", {"pos": p, "source": ev})
				if bool(out["steam_scald"]) or m._has_relic("RELIC_SCALDING_STEAM"):
					if not ent.is_empty() and ent["kind"] == "MONSTER":
						m._damage_entity(ent, 4, Color("#e2e8f0"), "☁ SCALD -4")
			m.surfaces[p] = ns
			if render_now:
				set_surface(p, ns)
				refresh_surface_neighbors(p)
		if not ent.is_empty() and str(ent.get("prop_kind", "")) == "OIL_CASK":
			sync_cask_buoyancy(ent)

func ignite_connected_oil(start: Vector2i, dmg: int, chain_ctx: Dictionary = {}) -> void:
	if m._has_relic("RELIC_BLAST_POWDER"):
		dmg += 4
	var ctx: Dictionary = chain_ctx if not chain_ctx.is_empty() else {"_chain": true}
	var res: Dictionary = KineticPhys.seed_fire_wavefront(
		start, dmg, m.surfaces, m.elevation, m.ramps, m.doors, m.active_waterfall_edges, 1, m.oil_slick, m.oil_film
	)
	var entries: Array = res["ignited"]
	var next_f: Dictionary = res["next_fronts"]
	for fp in next_f.keys():
		m.active_fire_fronts[fp] = next_f[fp]
	m.shake_strength = maxf(m.shake_strength, 4.5 if m.depth == 1 else 5.5)
	var more_oil: bool = not next_f.is_empty()
	var is_on_water: bool = (str(m.surfaces.get(start, "")) == "WET")
	var pop_txt: String = "🔥 OIL BURNING ON WATER!" if is_on_water else ("🔥 OIL FIRE FRONT!" if more_oil else "🔥 OIL IGNITED!")
	m._spawn_popup(start, pop_txt, Color("#fde047"))
	if m.has_method("record_chain_event"):
		m.record_chain_event("IGNITE_OIL", {"pos": start, "count": entries.size()})
	apply_fire_wave_entries(entries, res["sizzle_wet"], true, ctx)
	CombatSilQ.alert_monsters_by_noise(start, 10, m.entities)

func apply_fire_wave_entries(entries: Array, sizzle_wet: Array, is_initial_ignition: bool = false, chain_ctx: Dictionary = {}) -> void:
	if entries.is_empty():
		return
	var ctx: Dictionary = chain_ctx if not chain_ctx.is_empty() else {"_chain": true}
	var by_hop: Dictionary = {}
	var max_hop: int = 0
	var hit_ids: Dictionary = {}
	for item in entries:
		var tp: Vector2i = item["pos"]
		var hop: int = int(item["hop"])
		var dmg: int = int(item["dmg"])
		var is_casc: bool = bool(item["is_cascade"])
		max_hop = maxi(max_hop, hop)
		if not by_hop.has(hop):
			by_hop[hop] = []
		var arr_h: Array = by_hop[hop]
		arr_h.append(item)

		var was_water_slick: bool = (str(m.surfaces.get(tp, "")) == "WET")
		var was_oil_film: bool = (str(m.surfaces.get(tp, "")) == "" and m.oil_film.has(tp))
		if was_water_slick:
			# Floating Oil burns fiercely right on top of the Water while keeping Water underneath intact!
			m.oil_slick.erase(tp)
			m.oil_film.erase(tp)
			m.burning_oil_water[tp] = 4
			_stamp_burn_turn(tp)
			wake_dormant_fluid(tp)
			m._ignite_oil_fall_from(tp)
			sync_surface_visual(tp)
			spawn_oil_water_flames(tp)
			m.combo.register_link("OIL-ON-WATER BLAZE")
			_notify_wow_fire(tp)
		else:
			m.oil_slick.erase(tp)
			m.oil_film.erase(tp)
			clear_film_visual(tp)
			m.surfaces[tp] = "BURNING"
			_stamp_burn_turn(tp)
			if was_oil_film:
				m.burn_timers[tp] = 2
			m.liquid_volume.erase(tp)
			wake_dormant_fluid(tp)
			m._ignite_oil_fall_from(tp)
			set_surface(tp, "BURNING")
			m._spawn_scorch_scar(tp, 0.88)
		if is_casc:
			m.combo.register_link("FIRE CASCADE")

		var v: Dictionary = m._get_entity_at(tp)
		if not v.is_empty():
			var v_id: Variant = v.get("id", tp)
			if not hit_ids.has(v_id):
				hit_ids[v_id] = true
				if str(v.get("kind", "")) == "PLAYER":
					if not bool(ctx.get("player_hit", false)):
						ctx["player_hit"] = true
						m._play_fire_engulf_fx(m.player_ent, 1)
						var p_oil_dmg: int = maxi(3, int(round(float(dmg) * 0.40))) if m.depth == 1 else maxi(4, int(round(float(dmg) * 0.50)))
						m._damage_player_hazard(p_oil_dmg, Color("#fb923c"), "🔥 OIL SCORCH -%d!", true, bool(m.realtime_mode))
				elif str(v.get("prop_kind", "")) == "OIL_CASK":
					if is_initial_ignition and hop == 0:
						m.combo.register_link("CASK CHAIN")
						detonate_oil_cask(v, 1, dmg, 0, ctx)
					else:
						m.combo.register_link("BARREL FUSE LIT")
						ignite_oil_cask_fuse(v)
				elif str(v.get("prop_kind", "")) == "SNUFFED_BRAZIER":
					m._relight_brazier(v)
				elif not m._is_immovable(v):
					m._play_fire_engulf_fx(v, 1)
					m._damage_entity(v, dmg, Color("#fb923c"), "🔥 -%d" % dmg)

	for h in range(max_hop + 1):
		if not by_hop.has(h):
			continue
		var hop_items: Array = by_hop[h]
		var first_p: Vector2i = hop_items[0]["pos"]
		var focus_w: Vector2 = m._grid_to_world(first_p) + Vector2(0.0, m._elev_y_offset(m._get_elev(first_p)))
		var hop_pitch: float = clampf(0.95 + float(h) * 0.05, 0.95, 1.18)
		var any_casc: bool = false
		for hi in hop_items:
			if bool(hi["is_cascade"]):
				any_casc = true
				break
		var ed_o: int = _elev_delta_from_player(first_p)
		if m.director != null:
			m.director.enqueue(func():
				if m.sfx != null:
					m.sfx.play_cue("oil_ignite", focus_w, {"spatial": true, "gain_db": -4.0 if h > 0 else 0.0, "pitch_mult": hop_pitch, "elev_delta": ed_o})
				m.shake_strength = maxf(m.shake_strength, 3.8 if any_casc else 2.5)
				for hi in hop_items:
					var htp: Vector2i = hi["pos"]
					m._spawn_hit_sparks(htp, Color("#fb923c"), 6)
				if any_casc:
					m._spawn_popup(first_p, "🔥 FIRE CASCADE!", Color("#fde047"))
			, 0.075, focus_w)
		elif m.sfx != null:
			m.sfx.play_cue("oil_ignite", focus_w, {"spatial": true, "gain_db": -2.0, "pitch_mult": hop_pitch, "elev_delta": ed_o})

	if not sizzle_wet.is_empty():
		if m.sfx != null:
			var sw_w: Vector2 = m._grid_to_world(sizzle_wet[0])
			if sizzle_wet.size() >= 8:
				m.sfx.play_at("steam_xl", sw_w, -4.0, 1.0, true)
			else:
				m.sfx.play_steam(mini(3, sizzle_wet.size()), sw_w)
		for sw in sizzle_wet:
			m._spawn_hit_sparks(sw, Color("#e2e8f0"), 5)

func detonate_oil_cask(cask: Dictionary, radius: int, dmg: int, blast_depth: int = 0, chain_ctx: Dictionary = {}) -> void:
	if cask.is_empty() or int(cask.get("hp", 0)) <= 0:
		return
	var cp: Vector2i = cask["pos"]
	cask["hp"] = 0
	if is_instance_valid(cask.get("node")):
		cask["node"].queue_free()
	cask["node"] = null
	m.entities.erase(cask)
	if m.is_sandbox_mode and m.sandbox != null:
		m.sandbox.on_entity_destroyed(cask)
	if m.has_method("record_chain_event"):
		m.record_chain_event("OIL_CASK_RUPTURE", {"pos": cp, "entity": cask, "burning": true, "detonated": true})
	# Consistent, readable 3x3 blast radius for standard Oil Casks (no surprise 5x5 corner clips!)
	trigger_fire_explosion(cp, mini(radius, 1), dmg, blast_depth, {}, chain_ctx)
	if m.realtime_mode and m.realtime != null and m.realtime.has_method("trigger_fluid_micro_wake"):
		m.realtime.trigger_fluid_micro_wake(cp)

func _tile_blocks_blast(center: Vector2i, p: Vector2i) -> bool:
	if m.walls.has(p) and str(m.walls.get(p, "")) != "CRACKED_WALL":
		return true
	if m.doors.has(p) and not bool(m.doors[p].get("open", false)) and str(m.doors[p].get("material", "WOOD")) != "WOOD":
		return true
	if not m.walls.has(p) and m._get_elev(p) > m._get_elev(center) and not m.ramps.has(center) and not m.ramps.has(p):
		return true
	return false

func has_blast_los(center: Vector2i, tp: Vector2i) -> bool:
	if tp == center:
		return true
	# Stone cliff ledges shield entities standing strictly ABOVE a lower-floor explosion!
	if not m.walls.has(tp) and m._get_elev(tp) > m._get_elev(center) and not m.ramps.has(center) and not m.ramps.has(tp):
		return false
	var diff: Vector2i = tp - center
	var steps: int = maxi(absi(diff.x), absi(diff.y))
	if steps <= 1:
		# Sealed diagonal wall/closed-door/cliff corners MUST block diagonal blast leaks!
		if absi(diff.x) == 1 and absi(diff.y) == 1:
			var c_x := Vector2i(center.x + diff.x, center.y)
			var c_y := Vector2i(center.x, center.y + diff.y)
			if _tile_blocks_blast(center, c_x) and _tile_blocks_blast(center, c_y):
				return false
		return true
	var mid := Vector2i(center.x + signi(diff.x), center.y + signi(diff.y))
	if m.walls.has(mid) and str(m.walls.get(mid, "")) != "CRACKED_WALL":
		return false
	if m.doors.has(mid) and not bool(m.doors[mid].get("open", false)) and str(m.doors[mid].get("material", "WOOD")) != "WOOD":
		return false
	if absi(diff.x) == 2 and absi(diff.y) == 1:
		var m_x := Vector2i(center.x + signi(diff.x), center.y)
		if m.walls.has(m_x) and str(m.walls.get(m_x, "")) != "CRACKED_WALL" and m.walls.has(mid) and str(m.walls.get(mid, "")) != "CRACKED_WALL":
			return false
	elif absi(diff.y) == 2 and absi(diff.x) == 1:
		var m_y := Vector2i(center.x, center.y + signi(diff.y))
		if m.walls.has(m_y) and str(m.walls.get(m_y, "")) != "CRACKED_WALL" and m.walls.has(mid) and str(m.walls.get(mid, "")) != "CRACKED_WALL":
			return false
	return true

func get_anvil_discharge_tiles(apos: Vector2i) -> Array[Vector2i]:
	# Single Source of Truth for Iron Anvil 3x3 electrical discharge (respects walls, closed non-iron doors & cliffs!)
	var out: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var ap: Vector2i = apos + Vector2i(dx, dy)
			if ap.x < 0 or ap.y < 0 or ap.x >= m.map_w or ap.y >= m.map_h:
				continue
			if m.walls.has(ap):
				continue
			if m.doors.has(ap) and not bool(m.doors[ap].get("open", false)) and str(m.doors[ap].get("material", "WOOD")) != "IRON":
				continue
			if not has_blast_los(apos, ap):
				continue
			out.append(ap)
	return out

func get_blast_tiles(center: Vector2i, radius: int, safe_tiles: Dictionary = {}) -> Array[Vector2i]:
	# Single Source of Truth for BOTH live explosions AND tactical danger-zone floor previews!
	var out: Array[Vector2i] = []
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			# For radius >= 2, use true circular geometry so far diagonal corners NEVER clip players who look in the clear!
			if radius >= 2 and (dx * dx + dy * dy) > (radius * radius):
				continue
			var tp := center + Vector2i(dx, dy)
			if tp.x < 0 or tp.y < 0 or tp.x >= m.map_w or tp.y >= m.map_h:
				continue
			if safe_tiles.has(tp):
				continue
			if not has_blast_los(center, tp):
				continue
			out.append(tp)
	return out

func trigger_fire_explosion(center: Vector2i, radius: int, dmg: int, blast_depth: int = 0, safe_tiles: Dictionary = {}, chain_ctx: Dictionary = {}) -> void:
	if blast_depth > 4:
		return
	m.begin_sim_batch()
	var ctx: Dictionary = chain_ctx if not chain_ctx.is_empty() else {"_chain": true}
	if m._has_relic("RELIC_BLAST_POWDER"):
		dmg += 4
	var is_d1: bool = (m.depth == 1)
	var target_shake: float = (4.8 if radius <= 1 else 6.0) if is_d1 else (6.0 if radius <= 1 else 7.8)
	m.shake_strength = maxf(m.shake_strength, target_shake)
	if m.sfx != null:
		m.sfx.play_cue("boom", m._grid_to_world(center), {"spatial": true, "gain_db": -2.5 if (is_d1 and radius <= 1) else (-1.5 if radius <= 1 else 0.0), "elev_delta": _elev_delta_from_player(center)})
	m._do_hitstop(0.024 if radius <= 1 else 0.036, 0.25)
	if radius >= 2:
		m._do_camera_zoom_punch(m.target_zoom + 0.035)
	m._spawn_popup(center, "💥 CRUCIBLE BLAST!", Color("#fde047"))
	var world_c: Vector2 = m._grid_to_world(center) + Vector2(0.0, m._elev_y_offset(m._get_elev(center)))

	var is_3d_exp: bool = (m.diorama_3d != null and m.diorama_3d.active)
	if is_3d_exp:
		m.diorama_3d.spawn_explosion_3d(center, radius, "OIL_CASK" if blast_depth == 0 else "FIRE_BLAST")
	else:
		m._spawn_scorch_scar(center, float(radius) * 1.15)
		m._spawn_shockwave(center, 105.0 + float(radius) * 32.0, Color(1.0, 0.72, 0.30, 0.38), 0.013 if radius <= 1 else 0.017)

		var flash := PointLight2D.new()
		flash.position = world_c
		flash.texture = m.light_tex
		flash.color = Color("#ff9d2e")
		flash.energy = (1.35 if is_d1 else 1.55) if radius <= 1 else 2.05
		flash.texture_scale = 2.9 if radius <= 1 else 3.7
		flash.height = 42.0
		m.fx_layer.add_child(flash)
		var fl_tw := m.create_tween()
		fl_tw.tween_property(flash, "energy", 0.0, 0.28).set_ease(Tween.EASE_OUT)
		fl_tw.tween_callback(flash.queue_free)

		# Blast perimeter ring matches exact tile footprint (radius=1 -> ~72px = 1.5 tiles edge!)
		var ring := Line2D.new()
		ring.position = world_c
		ring.width = 2.4
		ring.default_color = Color(1.0, 0.80, 0.36, 0.78)
		var r_pts := PackedVector2Array()
		for i in range(25):
			var a: float = (TAU * float(i)) / 24.0
			r_pts.append(Vector2(cos(a) * 16.0, sin(a) * 16.0))
		ring.points = r_pts
		m.fx_layer.add_child(ring)
		var ring_end_sc: float = 4.4 if radius <= 1 else 6.8
		var r_tw := m.create_tween()
		r_tw.set_parallel(true)
		r_tw.tween_property(ring, "scale", Vector2(ring_end_sc, ring_end_sc), 0.24).set_ease(Tween.EASE_OUT)
		r_tw.tween_property(ring, "modulate:a", 0.0, 0.24)
		r_tw.chain().tween_callback(ring.queue_free)

		var burst := CPUParticles2D.new()
		burst.position = world_c
		burst.texture = m.art.ember_tex
		burst.one_shot = true
		burst.explosiveness = 0.92
		burst.amount = 20 if radius <= 1 else 32
		burst.lifetime = 0.48
		burst.spread = 180.0
		burst.initial_velocity_min = 42.0
		burst.initial_velocity_max = 130.0 if radius <= 1 else 165.0
		burst.scale_amount_min = 0.30
		burst.scale_amount_max = 0.82
		burst.color_ramp = m._make_ember_gradient()
		m.fx_layer.add_child(burst)
		burst.emitting = true
		m.get_tree().create_timer(0.62).timeout.connect(burst.queue_free)

	var touched_spots: Array[Vector2i] = []
	var oil_seeds: Array[Vector2i] = []
	var gas_seeds: Array[Vector2i] = []
	var steam_cnt: int = 0
	var ice_shatter_cnt: int = 0
	var chain_casks: Array[Vector2i] = []
	var hit_ids: Dictionary = {}

	var blast_tiles: Array[Vector2i] = get_blast_tiles(center, radius, safe_tiles)
	for tp in blast_tiles:
		var dx: int = tp.x - center.x
		var dy: int = tp.y - center.y
		if m.air_gases.has(tp):
			gas_seeds.append(tp)
		if str(m.walls.get(tp, "")) == "CRACKED_WALL":
			m._breach_cracked_wall(tp)
		elif m.walls.has(tp):
			if m.wall_hazards.has(tp) and not bool(m.wall_hazards[tp].get("ruptured", false)):
				m._rupture_wall_hazard(tp)
			if m.destruct != null:
				m.destruct.damage_wall_at(tp, maxi(12, dmg), "EXPLOSION", Vector2i(signi(dx), signi(dy)))
		if m.destruct != null:
			m.destruct.damage_clutter_at(tp, maxi(12, dmg), "EXPLOSION", Vector2i(signi(dx), signi(dy)))
		if m.weak_ledges.has(tp):
			m._collapse_weak_ledge(tp)
		if m.wooden_bridges.has(tp):
			m.arch.damage_or_collapse_bridge(tp, "EXPLOSION", true)
		var ch_w: Dictionary = m.arch.find_chandelier_at_winch(tp)
		if not ch_w.is_empty():
			m.arch.drop_chandelier(ch_w, "EXPLOSION")
		if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
			if str(m.doors[tp].get("material", "")) == "WOOD":
				var raw_dn: Variant = m.doors[tp].get("node")
				if is_instance_valid(raw_dn):
					(raw_dn as Node).queue_free()
				m.doors.erase(tp)
				if m.destruct != null:
					m.destruct.door_state.erase(tp)
				m._spawn_scorch_scar(tp, 0.95)
				m._spawn_wood_splinters(tp)
				m._spawn_popup(tp, "🔥 DOOR BLASTED OPEN!", Color("#fb923c"))
				wake_adjacent_dormant_fluids(tp)
				m.mark_fluid_geom_dirty()
				m.mark_fov_dirty()
			elif m.destruct != null:
				m.destruct.damage_door_at(tp, maxi(12, dmg), "EXPLOSION", Vector2i(signi(dx), signi(dy)))
		if not m.walls.has(tp) and not m.chasms.has(tp):
			if m.doors.has(tp) and not bool(m.doors[tp].get("open", false)):
				continue
			var cur_s: String = str(m.surfaces.get(tp, ""))
			if cur_s == "OIL" or m.oil_slick.has(tp) or m.oil_film.has(tp):
				oil_seeds.append(tp)
			elif cur_s == "WET":
				m.surfaces[tp] = "STEAM"
				m.steam_timers[tp] = 4
				m.liquid_volume.erase(tp)
				m._fade_waterfalls_from(tp)
				steam_cnt += 1
			elif cur_s == "ICE":
				ice_shatter_cnt += 1
				wake_adjacent_dormant_fluids(tp)
				var dist_c: int = maxi(absi(dx), absi(dy))
				if dist_c == 0:
					m.surfaces[tp] = "STEAM"
					m.steam_timers[tp] = 4
					m.liquid_volume.erase(tp)
					m.frozen_volume.erase(tp)
					steam_cnt += 1
				else:
					m.surfaces[tp] = "WET"
					m.liquid_volume[tp] = int(m.frozen_volume.get(tp, 2))
					m.frozen_volume.erase(tp)
			else:
				if m.wet_film.has(tp):
					m.wet_film.erase(tp)
					sync_film_visual(tp)
				m.surfaces[tp] = "BURNING"
				_stamp_burn_turn(tp)
				m.liquid_volume.erase(tp)
			touched_spots.append(tp)

	# Two-pass visual creation (set_surface for all tiles BEFORE refresh_surface_neighbors) avoids 2x double-creation!
	var non_oil_touched: Array[Vector2i] = []
	for tp in touched_spots:
		if str(m.surfaces.get(tp, "")) != "OIL" and not m.oil_slick.has(tp) and not m.oil_film.has(tp):
			set_surface(tp, str(m.surfaces[tp]))
			non_oil_touched.append(tp)
	for tp in non_oil_touched:
		refresh_surface_neighbors(tp)

	for tp in touched_spots:
		var victim: Dictionary = m._get_entity_at(tp)
		if not victim.is_empty():
			var vic_id: Variant = victim.get("id", tp)
			if not hit_ids.has(vic_id):
				hit_ids[vic_id] = true
				var vpk: String = str(victim.get("prop_kind", ""))
				if vpk == "SNUFFED_BRAZIER":
					m._relight_brazier(victim)
				elif vpk == "OIL_CASK":
					victim["hp"] = 0
					if is_instance_valid(victim.get("node")):
						victim["node"].queue_free()
					victim["node"] = null
					m.entities.erase(victim)
					chain_casks.append(tp)
				elif vpk == "CRUMBLING_PILLAR":
					var cdir := Vector2i(signi(tp.x - center.x), signi(tp.y - center.y))
					m._collapse_pillar(victim, cdir if cdir != Vector2i.ZERO else Vector2i(0, 1))
				elif str(victim.get("kind", "")) == "PROP":
					if bool(victim.get("tip_protected", false)):
						continue
					if m.destruct != null:
						var bdir_v := Vector2i(signi(tp.x - center.x), signi(tp.y - center.y))
						m.destruct.damage_prop(victim, dmg, "EXPLOSION", bdir_v)
					continue
				elif m._is_immovable(victim):
					continue
				elif str(victim.get("kind", "")) == "PLAYER":
					if not bool(ctx.get("player_hit", false)):
						ctx["player_hit"] = true
						m._play_fire_engulf_fx(m.player_ent, 1)
						var p_mult: float = 0.45 if is_d1 else 0.58
						var p_min: int = 3 if is_d1 else 4
						m._damage_player_hazard(maxi(p_min, int(round(float(dmg) * p_mult))), Color("#ef4444"), "💥 BLASTED -%d!", false, bool(m.realtime_mode))
				else:
					m._play_fire_engulf_fx(victim, 1)
					var extra_scald: int = 4 if (str(m.surfaces.get(tp, "")) == "STEAM" and m._has_relic("RELIC_SCALDING_STEAM")) else 0
					m._damage_entity(victim, dmg + extra_scald, Color("#fb923c"), "🔥 -%d" % (dmg + extra_scald))

	if ice_shatter_cnt > 0 and m.sfx != null:
		m.sfx.play_at("ice_shatter", m._grid_to_world(center), -5.0, 1.0, true)
	if m.sfx != null:
		if steam_cnt >= 8:
			m.sfx.play_at("steam_xl", m._grid_to_world(center), -4.0, 1.0, true)
		elif steam_cnt > 0:
			m.sfx.play_steam(steam_cnt, m._grid_to_world(center))
	for op in oil_seeds:
		if str(m.surfaces.get(op, "")) == "OIL" or m.oil_slick.has(op) or m.oil_film.has(op):
			ignite_connected_oil(op, dmg, ctx)
	for gp_gas in gas_seeds:
		if m.air_gases.has(gp_gas):
			detonate_explosive_gas(gp_gas, maxi(12, dmg), ctx)
	for cp in chain_casks:
		m.combo.register_link("CASK CHAIN BLAST")
		m.complete_accident_challenge("friendly_fire")
		if blast_depth >= 4:
			var max_spilled: Array[Vector2i] = []
			for d_sp in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var stp: Vector2i = cp + d_sp
				if stp.x < 0 or stp.y < 0 or stp.x >= m.map_w or stp.y >= m.map_h:
					continue
				if m.walls.has(stp) or m.chasms.has(stp) or (m.doors.has(stp) and not bool(m.doors[stp].get("open", false))):
					continue
				var cur_ss: String = str(m.surfaces.get(stp, ""))
				var add_vol: int = 3 if d_sp == Vector2i.ZERO else 2
				if cur_ss == "WET":
					m.oil_slick[stp] = int(m.oil_slick.get(stp, 0)) + add_vol
					m.oil_film.erase(stp)
					if d_sp == Vector2i.ZERO:
						m.burning_oil_water[stp] = 2
				elif d_sp == Vector2i.ZERO:
					m.surfaces[stp] = "BURNING"
					_stamp_burn_turn(stp)
					m.liquid_volume.erase(stp)
				elif cur_ss == "OIL":
					m.liquid_volume[stp] = int(m.liquid_volume.get(stp, 1)) + add_vol
				elif cur_ss != "BURNING":
					m.surfaces[stp] = "OIL"
					m.liquid_volume[stp] = add_vol
				max_spilled.append(stp)
			for stp in max_spilled:
				if m.surfaces.has(stp):
					set_surface(stp, str(m.surfaces[stp]))
			for stp in max_spilled:
				if m.surfaces.has(stp):
					refresh_surface_neighbors(stp)
			if m.has_method("record_chain_event"):
				m.record_chain_event("OIL_CASK_RUPTURE", {"pos": cp, "burning": true, "depth_capped": true})
			if m.realtime_mode and m.realtime != null and m.realtime.has_method("trigger_fluid_micro_wake"):
				m.realtime.trigger_fluid_micro_wake(cp)
			continue
		if m.director != null:
			m.director.enqueue_delay(0.16, m._grid_to_world(cp) + Vector2(0.0, m._elev_y_offset(m._get_elev(cp))))
		trigger_fire_explosion(cp, 1, dmg, blast_depth + 1, {}, ctx)

	if m.realtime_mode and m.realtime != null:
		m.realtime.apply_blast_wave_3d(center, float(radius) + 1.85, 360.0 if radius <= 1 else 450.0, ctx, true)

	m.queue_noise_alert(center, 11.0)
	var routed: Array = CombatSilQ.check_morale_shock(center, 6, 4, m.entities, m.rng)
	for re in routed:
		m._update_alert_badge(re)
		m._spawn_popup(re["pos"], "😱 ROUTED!", Color("#facc15"))
	m.end_sim_batch()

# ------------------------------------------------------------------------------
# Electrical Conduction: Iron Anvils & Connected Waterfalls / Pools
# ------------------------------------------------------------------------------

func _get_wow_warplate_tiles() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if m == null:
		return out
	var w_el: Variant = m.get("wow")
	if w_el == null or not is_instance_valid(w_el) or not (w_el as Object).has_method("get_conductive_warplate_tiles"):
		return out
	var raw_wps: Variant = (w_el as Object).call("get_conductive_warplate_tiles")
	if raw_wps is Array:
		for wp_v in raw_wps as Array:
			if wp_v is Vector2i:
				out.append(wp_v as Vector2i)
	return out

func _is_tile_near_player_env(tile: Vector2i, max_px: float = 520.0) -> bool:
	if m == null or m.player_ent.is_empty():
		return false
	var tw: Vector2 = m._grid_to_world(tile)
	var pw: Vector2 = m.player_ent.get("wpos", m._grid_to_world(m.player_ent.get("pos", tile))) as Vector2
	return tw.distance_to(pw) < max_px

func _can_warplate_arc_bridge(a: Vector2i, b: Vector2i) -> bool:
	var diff: Vector2i = b - a
	var md: int = absi(diff.x) + absi(diff.y)
	if md > 2:
		return false
	if md == 0:
		return true
	if absi(m._get_elev(a) - m._get_elev(b)) > 1:
		return false
	if m.walls.has(b):
		return false
	if m.doors.has(b) and not bool(m.doors[b].get("open", false)) and str(m.doors[b].get("material", "WOOD")) != "IRON":
		return false
	if md == 2:
		if diff.x == 0 or diff.y == 0:
			var mid := Vector2i(a.x + signi(diff.x), a.y + signi(diff.y))
			if m.walls.has(mid):
				return false
			if m.doors.has(mid) and not bool(m.doors[mid].get("open", false)) and str(m.doors[mid].get("material", "WOOD")) != "IRON":
				return false
		else:
			var cx := Vector2i(a.x + diff.x, a.y)
			var cy := Vector2i(a.x, a.y + diff.y)
			if m.walls.has(cx) and m.walls.has(cy):
				return false
	return true

func _emit_warplate_arc_fx(wp: Vector2i, from_env: bool) -> void:
	if from_env and not _is_tile_near_player_env(wp, 520.0):
		return
	var now_ms: int = int(round(m.realtime.sim_time * 1000.0)) if (m != null and m.realtime_mode and m.realtime != null) else Time.get_ticks_msec()
	var prev_ms: int = int(_warplate_arc_fx_ms.get(wp, 0))
	if prev_ms > now_ms and (prev_ms - now_ms) > 1000:
		_warplate_arc_fx_ms.clear()
		prev_ms = 0
	if now_ms < prev_ms:
		return
	_warplate_arc_fx_ms[wp] = now_ms + 450
	m._spawn_hit_sparks(wp, Color("#7dd3fc"), 10)
	var wp_w: Vector2 = m._grid_to_world(wp)
	if m.sfx != null:
		if from_env:
			m.sfx.play_machinery_at("iron_wall_clank", wp_w, -18.0, 1.24)
		else:
			m.sfx.play_at("iron_wall_clank", wp_w, -8.5, 1.24)
	if not from_env:
		m._spawn_popup(wp, "LIGHTNING ROD!", Color("#38bdf8"))
	var d3_raw: Variant = m.get("diorama_3d")
	if is_instance_valid(d3_raw) and d3_raw is Node3D:
		var d3n: Node3D = d3_raw as Node3D
		var raw_p3: Variant = d3n.call("tile_to_world_3d", wp) if d3n.has_method("tile_to_world_3d") else null
		var wp3: Vector3 = (raw_p3 as Vector3) if (raw_p3 is Vector3) else Vector3((float(wp.x) + 0.5) * 2.0, 0.0, (float(wp.y) + 0.5) * 2.0)
		wp3.y += 0.85
		var vfx_raw: Variant = d3n.call("get_wow_vfx") if d3n.has_method("get_wow_vfx") else d3n.get("wow_vfx")
		if is_instance_valid(vfx_raw) and vfx_raw is Node3D:
			var vn: Node3D = vfx_raw as Node3D
			if vn.has_method("spawn_bell_ring"):
				vn.call("spawn_bell_ring", wp3, Color(0.45, 0.86, 1.0, 0.85))
			if vn.has_method("spawn_spark_burst"):
				vn.call("spawn_spark_burst", wp3, Vector3.UP, 10, Color(0.55, 0.88, 1.0))

func _spawn_warplate_bolt(a: Vector2i, b: Vector2i, from_env: bool) -> void:
	if from_env and not _is_tile_near_player_env(a, 520.0) and not _is_tile_near_player_env(b, 520.0):
		return
	var fx_raw: Variant = m.get("fx_layer")
	if not is_instance_valid(fx_raw) or not (fx_raw is Node):
		return
	var p0: Vector2 = m._grid_to_world(a) + Vector2(0.0, m._elev_y_offset(m._get_elev(a)) - 10.0)
	var p1: Vector2 = m._grid_to_world(b) + Vector2(0.0, m._elev_y_offset(m._get_elev(b)) - 8.0)
	var aln: Line2D = m._make_lightning_line(m._build_fractal_bolt(p0, p1, 3, 7.5), 7.5, Color("#38bdf8"), 1.40)
	aln.z_index = 18
	(fx_raw as Node).add_child(aln)
	var atw: Tween = m.create_tween()
	atw.tween_method(func(v: float):
		if is_instance_valid(aln) and aln.material is ShaderMaterial:
			(aln.material as ShaderMaterial).set_shader_parameter("life", v)
	, 1.0, 0.0, 0.24).set_ease(Tween.EASE_IN)
	atw.tween_callback(aln.queue_free)

func trigger_anvil_discharge(anvil: Dictionary, shock_dmg: int = 8, conducted_wet: Dictionary = {}, discharged_anvils: Dictionary = {}, from_env: bool = false) -> void:
	var aid: String = str(anvil.get("id", ""))
	if aid != "" and discharged_anvils.has(aid):
		return
	if aid != "":
		discharged_anvils[aid] = true
	var apos: Vector2i = anvil["pos"]
	var apos_w: Vector2 = m._grid_to_world(apos)
	var dist_to_player: float = 0.0
	if from_env and not m.player_ent.is_empty():
		var pw_a: Vector2 = m.player_ent.get("wpos", m._grid_to_world(m.player_ent.get("pos", apos))) as Vector2
		dist_to_player = apos_w.distance_to(pw_a)
	m.combo.register_link("IRON ANVIL ARC")
	if m.has_method("record_chain_event"):
		m.record_chain_event("ANVIL_DISCHARGE", {"pos": apos, "from_env": from_env})
	if m.sfx != null:
		if from_env:
			m.sfx.play_machinery_at("elec_arc", apos_w, -17.0, 1.0)
		else:
			m.sfx.play_cue("elec_arc", apos_w, {"spatial": true, "elev_delta": _elev_delta_from_player(apos)})
	if from_env:
		if dist_to_player < 520.0:
			var shake_f: float = clampf(1.0 - dist_to_player / 520.0, 0.0, 1.0)
			m.shake_strength = maxf(m.shake_strength, 5.0 * shake_f)
	else:
		m.shake_strength = maxf(m.shake_strength, 5.0)
	if not from_env or dist_to_player < 520.0:
		m._spawn_popup(apos, "⚡ IRON ANVIL DISCHARGE!", Color("#38bdf8"))
	var anv_w: Vector2 = m._grid_to_world(apos) + Vector2(0.0, m._elev_y_offset(m._get_elev(apos)) - 10.0)
	m._spawn_prism_starburst(anv_w, Color("#38bdf8"))
	for ad in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var dst_p: Vector2i = apos + ad
		var dst_w: Vector2 = m._grid_to_world(dst_p) + Vector2(0.0, m._elev_y_offset(m._get_elev(dst_p)) - 6.0)
		var aln: Line2D = m._make_lightning_line(m._build_fractal_bolt(anv_w, dst_w, 3, 7.5), 8.5, Color("#38bdf8"), 1.45)
		m.fx_layer.add_child(aln)
		var atw := m.create_tween()
		atw.tween_method(func(v: float):
			if is_instance_valid(aln) and aln.material is ShaderMaterial:
				(aln.material as ShaderMaterial).set_shader_parameter("life", v)
		, 1.0, 0.0, 0.28).set_ease(Tween.EASE_IN)
		atw.tween_callback(aln.queue_free)
	var hit_ids: Dictionary = {anvil.get("id", apos): true}
	var adj_wet: Array[Vector2i] = []
	for ap in get_anvil_discharge_tiles(apos):
		m._spawn_hit_sparks(ap, Color("#7dd3fc"), 4)
		if m.is_tile_conductive_surface(ap) and not conducted_wet.has(ap):
			adj_wet.append(ap)
		var av: Dictionary = m._get_entity_at(ap)
		if not av.is_empty():
			var av_id: Variant = av.get("id", ap)
			if not hit_ids.has(av_id):
				hit_ids[av_id] = true
				var av_kind: String = str(av.get("kind", ""))
				if av_kind == "PLAYER":
					m._play_electrocute_fx(m.player_ent, 1)
					m._damage_player_hazard(4 if m.depth == 1 else 6, Color("#38bdf8"), "⚡ ANVIL ARC -%d!", false, bool(m.realtime_mode))
				elif av_kind == "MONSTER":
					m._play_electrocute_fx(av, 1)
					var tot_a: int = shock_dmg + (4 if m._has_relic("RELIC_TESLA_COIL") else 0)
					m._damage_entity(av, tot_a, Color("#38bdf8"), "⚡ ANVIL ARC -%d" % tot_a)
				elif str(av.get("prop_kind", "")) == "OIL_CASK":
					detonate_oil_cask(av, 1, 14)
				elif str(av.get("prop_kind", "")) == "ARC_PYLON":
					m._activate_arc_pylon(av)
	for wp_rod in _get_wow_warplate_tiles():
		if not conducted_wet.has(wp_rod) and _can_warplate_arc_bridge(apos, wp_rod) and not adj_wet.has(wp_rod):
			adj_wet.append(wp_rod)
	for wp in adj_wet:
		if not conducted_wet.has(wp):
			trigger_wet_conduction(wp, shock_dmg, conducted_wet, discharged_anvils, false, from_env)

func _filter_conductive_network_no_uphill_waterfall(origin: Vector2i, raw_tiles: Array[Vector2i]) -> Array[Vector2i]:
	# Restrict BFS from origin so electricity conducts flat, along aligned wet ramps,
	# and DOWN active falling waterfalls (high -> low), NEVER climbing UP against gravity!
	if raw_tiles.size() <= 1 or m == null:
		return raw_tiles
	var allowed: Dictionary = {}
	for rt in raw_tiles:
		allowed[rt] = true
	if not allowed.has(origin):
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
		var cur_e: int = m._get_elev(cur)
		for d in dirs4:
			var np: Vector2i = cur + d
			if visited.has(np) or not allowed.has(np):
				continue
			var ne: int = m._get_elev(np)
			var ok: bool = (ne == cur_e)
			if not ok:
				var aligned_ramp: bool = (
					(m.ramps.has(cur) and (m.ramps[cur] == d or m.ramps[cur] == -d))
					or (m.ramps.has(np) and (m.ramps[np] == d or m.ramps[np] == -d))
				)
				if aligned_ramp:
					ok = true
				elif ne < cur_e:
					var k_down: String = "%d,%d_%d,%d_WET" % [cur.x, cur.y, np.x, np.y]
					if m.active_waterfall_edges.has(k_down):
						ok = true
			if ok:
				visited[np] = true
				queue.append(np)
	return out

func trigger_wet_conduction(origin: Vector2i, shock_dmg: int, already_conducted: Dictionary = {}, discharged_anvils: Dictionary = {}, allow_single_tile: bool = false, from_env: bool = false) -> void:
	if already_conducted.has(origin):
		return
	var wet_tiles: Array[Vector2i] = _filter_conductive_network_no_uphill_waterfall(origin, m.get_conductive_network(origin))
	var warplate_tiles: Array[Vector2i] = _get_wow_warplate_tiles()
	var warplate_set: Dictionary = {}
	for wp_s in warplate_tiles:
		warplate_set[wp_s] = true
	if wet_tiles.is_empty():
		if warplate_set.has(origin):
			wet_tiles.append(origin)
		else:
			return
	var energized_warplates: Array[Vector2i] = []
	var energized_wp_set: Dictionary = {}
	var warplate_bridged_dry: Dictionary = {}
	if not warplate_tiles.is_empty():
		var net_set: Dictionary = {}
		for wt_init in wet_tiles:
			net_set[wt_init] = true
		var obs_raw: Variant = m.get("obstacles")
		var obs_sys: Variant = m.get("obstacles_sys")
		var changed: bool = true
		var guard_iter: int = 0
		var max_iter: int = warplate_tiles.size() + 2
		while changed and guard_iter < max_iter:
			changed = false
			guard_iter += 1
			for wp in warplate_tiles:
				if energized_wp_set.has(wp):
					continue
				var wp_reached: bool = net_set.has(wp)
				if not wp_reached:
					for nt in wet_tiles:
						if _can_warplate_arc_bridge(nt, wp):
							wp_reached = true
							break
				if not wp_reached:
					continue
				energized_wp_set[wp] = true
				energized_warplates.append(wp)
				if not net_set.has(wp) and not already_conducted.has(wp):
					net_set[wp] = true
					wet_tiles.append(wp)
					if not m.is_tile_conductive_surface(wp):
						warplate_bridged_dry[wp] = true
					changed = true
				elif not m.is_tile_conductive_surface(wp):
					warplate_bridged_dry[wp] = true
				for dy_w in range(-2, 3):
					for dx_w in range(-2, 3):
						if absi(dx_w) + absi(dy_w) > 2:
							continue
						var cand: Vector2i = wp + Vector2i(dx_w, dy_w)
						if cand.x < 0 or cand.y < 0 or cand.x >= m.map_w or cand.y >= m.map_h:
							continue
						if net_set.has(cand) or already_conducted.has(cand):
							continue
						if not _can_warplate_arc_bridge(wp, cand):
							continue
						if m.is_tile_conductive_surface(cand):
							var sub_net: Array[Vector2i] = _filter_conductive_network_no_uphill_waterfall(cand, m.get_conductive_network(cand))
							for sn_t in sub_net:
								if not net_set.has(sn_t) and not already_conducted.has(sn_t):
									net_set[sn_t] = true
									wet_tiles.append(sn_t)
									changed = true
							if not net_set.has(cand):
								net_set[cand] = true
								wet_tiles.append(cand)
								changed = true
				if obs_raw is Array:
					for ob_v in obs_raw as Array:
						if not (ob_v is Dictionary):
							continue
						var ob_c: Dictionary = ob_v as Dictionary
						if bool(ob_c.get("destroyed", false)) or str(ob_c.get("kind", "")) != "SHOCK_COIL":
							continue
						var c_lane: Array[Vector2i] = []
						if obs_sys != null and is_instance_valid(obs_sys) and (obs_sys as Object).has_method("get_obstacle_lane_tiles"):
							var raw_cl: Variant = (obs_sys as Object).call("get_obstacle_lane_tiles", ob_c)
							if raw_cl is Array:
								for cl_v in raw_cl as Array:
									if cl_v is Vector2i:
										c_lane.append(cl_v as Vector2i)
						if c_lane.is_empty():
							var cp_v: Variant = ob_c.get("pos", Vector2i(-1, -1))
							if cp_v is Vector2i and (cp_v as Vector2i) != Vector2i(-1, -1):
								c_lane.append(cp_v as Vector2i)
						var coil_touches: bool = false
						for cl_t in c_lane:
							if _can_warplate_arc_bridge(wp, cl_t):
								coil_touches = true
								break
						if coil_touches:
							for cl_t in c_lane:
								if not net_set.has(cl_t) and not already_conducted.has(cl_t):
									net_set[cl_t] = true
									wet_tiles.append(cl_t)
									if not m.is_tile_conductive_surface(cl_t):
										warplate_bridged_dry[cl_t] = true
									changed = true
									if m.is_tile_conductive_surface(cl_t):
										var c_sub: Array[Vector2i] = _filter_conductive_network_no_uphill_waterfall(cl_t, m.get_conductive_network(cl_t))
										for cs_t in c_sub:
											if not net_set.has(cs_t) and not already_conducted.has(cs_t):
												net_set[cs_t] = true
												wet_tiles.append(cs_t)
	var has_conductor: bool = not energized_warplates.is_empty()
	var has_metal_plate: bool = false
	var has_wet_tile: bool = false
	for wt0 in wet_tiles:
		if str(m.surfaces.get(wt0, "")) == "WET" or m.wet_film.has(wt0):
			has_wet_tile = true
		if m.is_foundry_metal_plate_at(wt0):
			has_metal_plate = true
			has_conductor = true
		if not has_conductor:
			if m.doors.has(wt0) and str(m.doors[wt0].get("material", "WOOD")) == "IRON":
				has_conductor = true
			else:
				for e0 in m.entities:
					if int(e0.get("hp", 0)) <= 0:
						continue
					if e0.get("pos", Vector2i(-99, -99)) == wt0 and (bool(e0.get("metal_conductor", false)) or str(e0.get("prop_kind", "")) in ["ARC_PYLON", "FORGE_ANVIL"]):
						has_conductor = true
						break
	if wet_tiles.size() < 2 and not has_conductor and not allow_single_tile:
		var has_living_occ: bool = false
		for eo in m.entities:
			if int(eo.get("hp", 0)) > 0 and str(eo.get("kind", "")) in ["PLAYER", "MONSTER"]:
				if eo.get("pos", Vector2i(-99, -99)) == origin:
					has_living_occ = true
					break
		if not has_living_occ:
			return
	for wt_mark in wet_tiles:
		already_conducted[wt_mark] = true
		if not warplate_bridged_dry.has(wt_mark) or m.is_tile_conductive_surface(wt_mark):
			m.electrified_water_timers[wt_mark] = maxf(float(m.electrified_water_timers.get(wt_mark, 0.0)), 1.35)
	for wp_fx in energized_warplates:
		_emit_warplate_arc_fx(wp_fx, from_env)
	if wet_tiles.size() >= 2 or has_conductor:
		if not energized_warplates.is_empty() and not has_wet_tile and not has_metal_plate:
			if not from_env:
				m.combo.register_link("WARPLATE ARC")
		elif has_metal_plate and not has_wet_tile:
			m.combo.register_link("METAL CONDUCTION")
			m._spawn_popup(origin, "⚡ METAL CONDUCTION!", Color("#38bdf8"))
		else:
			m.combo.register_link("WET CONDUCTION")
			m._spawn_popup(origin, "⚡ METAL-WATER ARC!" if has_metal_plate else "⚡ WET CONDUCTION!", Color("#38bdf8"))
	if m.has_method("record_chain_event"):
		m.record_chain_event("WET_CONDUCTION", {"pos": origin, "tiles": wet_tiles, "has_conductor": has_conductor, "from_env": from_env})
	if from_env and m.sfx != null:
		m.sfx.play_machinery_at("elec_arc", m._grid_to_world(origin), -17.0, 1.0)
	elif m.sfx != null:
		m.sfx.play_cue("elec_arc", m._grid_to_world(origin), {"spatial": true, "elev_delta": _elev_delta_from_player(origin)})
	if m.diorama_3d != null and m.diorama_3d.active and m.diorama_3d.has_method("pulse_water_electrified_3d"):
		m.diorama_3d.pulse_water_electrified_3d(1.35, origin)
	var shocked_ids: Dictionary = {}
	var anvils_to_fire: Array = []

	var wet_set: Dictionary = {}
	for wt_s in wet_tiles:
		wet_set[wt_s] = true
	var parent_map: Dictionary = {}
	var seen_bfs: Dictionary = {origin: true}
	var bfs_q: Array[Vector2i] = [origin]
	var bfs_head: int = 0
	while bfs_head < bfs_q.size():
		var cur_w: Vector2i = bfs_q[bfs_head]
		bfs_head += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nxt_w: Vector2i = cur_w + d
			if wet_set.has(nxt_w) and not seen_bfs.has(nxt_w):
				seen_bfs[nxt_w] = true
				parent_map[nxt_w] = cur_w
				bfs_q.append(nxt_w)
	for wt_rem in wet_tiles:
		if not seen_bfs.has(wt_rem):
			seen_bfs[wt_rem] = true
			bfs_q.append(wt_rem)
			var best_p: Vector2i = origin
			var best_d: int = 9999
			for cand in parent_map.keys():
				var md: int = absi(cand.x - wt_rem.x) + absi(cand.y - wt_rem.y)
				if md < best_d:
					best_d = md
					best_p = cand
			parent_map[wt_rem] = best_p

	var chunk_sz: int = maxi(1, int(ceil(float(bfs_q.size()) / 8.0)))
	var wi: int = 0
	while wi < bfs_q.size():
		var batch: Array[Vector2i] = []
		var end_wi: int = mini(bfs_q.size(), wi + chunk_sz)
		for bi in range(wi, end_wi):
			batch.append(bfs_q[bi])
		var wave_anchor: Vector2i = batch[batch.size() - 1]
		var wave_focus: Vector2 = m._grid_to_world(wave_anchor) + Vector2(0.0, m._elev_y_offset(m._get_elev(wave_anchor)))
		var w_pitch: float = clampf(1.0 + float(wi) * 0.025, 1.0, 1.24)
		var is_first_wave: bool = (wi == 0)
		var pmap_ref: Dictionary = parent_map
		var wset_ref: Dictionary = wet_set
		var ed_w: int = _elev_delta_from_player(wave_anchor)
		if m.director != null:
			m.director.enqueue(func():
				if not is_first_wave and not from_env and m.sfx != null:
					m.sfx.play_cue("elec_arc", wave_focus, {"spatial": true, "gain_db": -7.5, "pitch_mult": w_pitch, "elev_delta": ed_w})
				elif is_first_wave:
					m._electrify_waterfalls_for_tiles(wset_ref)
				var wfl := PointLight2D.new()
				wfl.position = wave_focus
				wfl.texture = m.light_tex
				wfl.color = Color("#38bdf8")
				wfl.energy = 1.20
				wfl.texture_scale = 2.4
				wfl.height = 24.0
				m.fx_layer.add_child(wfl)
				var ltw := m.create_tween()
				ltw.tween_property(wfl, "energy", 0.0, 0.28).set_ease(Tween.EASE_OUT)
				ltw.tween_callback(wfl.queue_free)

				var spawned_crawlers: int = 0
				for bp in batch:
					m._pulse_water_shock_tile(bp, 0.64)
					m._spawn_hit_sparks(bp, Color("#7dd3fc"), 4)
					if spawned_crawlers < 3 and pmap_ref.has(bp):
						var par_p: Vector2i = pmap_ref[bp]
						var p0: Vector2 = m._grid_to_world(par_p) + Vector2(0.0, m._elev_y_offset(m._get_elev(par_p)) + 4.0)
						var p1: Vector2 = m._grid_to_world(bp) + Vector2(0.0, m._elev_y_offset(m._get_elev(bp)) + 4.0)
						var crawl_pts: PackedVector2Array = m._build_fractal_bolt(p0, p1, 3, 8.5)
						var arc_l: Line2D = m._make_lightning_line(crawl_pts, 8.0, Color("#38bdf8"), 1.40)
						arc_l.z_index = 18
						m.fx_layer.add_child(arc_l)
						spawned_crawlers += 1
						var atw := m.create_tween()
						atw.tween_callback(func():
							if is_instance_valid(arc_l):
								arc_l.points = m._build_fractal_bolt(p0, p1, 3, 8.0)
						).set_delay(0.08)
						atw.tween_method(func(v: float):
							if is_instance_valid(arc_l) and arc_l.material is ShaderMaterial:
								(arc_l.material as ShaderMaterial).set_shader_parameter("life", v)
						, 1.0, 0.0, 0.30).set_ease(Tween.EASE_IN)
						atw.tween_callback(arc_l.queue_free)
				m._spawn_ozone_hiss(wave_focus)
			, 0.046, wave_focus)
		else:
			m._electrify_waterfalls_for_tiles(wet_set)
			for bp in batch:
				m._pulse_water_shock_tile(bp, 0.64)
				m._spawn_hit_sparks(bp, Color("#38bdf8"), 4)
		wi = end_wi

	var elec_int: int = clampi(int(wet_tiles.size() / 4) + 1, 1, 2)
	for v in m.entities.duplicate():
		if int(v.get("hp", 0)) <= 0:
			continue
		var vid: String = str(v.get("id", ""))
		if shocked_ids.has(vid):
			continue
		var vp: Vector2i = v.get("pos", Vector2i(-99, -99))
		var in_wet: bool = wet_set.has(vp)
		if not in_wet and v.has("wpos"):
			var vw: Vector2 = v["wpos"]
			var vwp := Vector2i(int(floor(vw.x / float(m.TILE_SIZE))), int(floor(vw.y / float(m.TILE_SIZE))))
			in_wet = wet_set.has(vwp)
		if not in_wet:
			continue
		var vkind: String = str(v.get("kind", ""))
		var on_dry_metal: bool = m.is_foundry_metal_plate_at(vp) and str(m.surfaces.get(vp, "")) != "WET"
		if vkind == "PLAYER":
			if m.realtime_mode and m.realtime != null and m.realtime.is_player_clearing_floor():
				continue
			shocked_ids[vid] = true
			v["elec_water_cd"] = 0.65
			m._play_electrocute_fx(m.player_ent, 1)
			var p_lbl: String
			if on_dry_metal:
				p_lbl = "⚡ ELECTRIFIED METAL -%d!" if from_env else "⚡ METAL CONDUCTION -%d!"
			else:
				p_lbl = "⚡ ELECTRIFIED WATER -%d!" if from_env else "⚡ SELF-SHOCK -%d!"
			m._damage_player_hazard(4 if m.depth == 1 else 5, Color("#38bdf8"), p_lbl, false, bool(m.realtime_mode))
			if from_env:
				m._log("⚡ You were shocked by electrified iron decking!" if on_dry_metal else "⚡ You were shocked by electrified water!")
			else:
				m._log("⚡ Careful! You stood on conductive Iron Decking while casting Electricity!" if on_dry_metal else "⚡ Careful! You stood in conductive Water while casting Electricity!")
		elif vkind == "MONSTER":
			if float(v.get("height_z", 0.0)) > 0.14:
				continue
			shocked_ids[vid] = true
			v["elec_water_cd"] = 0.65
			var is_metal_u: bool = bool(v.get("metal_conductor", false))
			var tot_shock: int = shock_dmg + (4 if is_metal_u else 0) + (4 if m._has_relic("RELIC_TESLA_COIL") else 0)
			m._play_electrocute_fx(v, elec_int)
			var m_lbl: String = "⚡ METAL ARC -%d" if is_metal_u else ("⚡ METAL CONDUCTION -%d" if on_dry_metal else "⚡ SHOCK -%d")
			m._damage_entity(v, tot_shock, Color("#38bdf8"), m_lbl % tot_shock)
		elif str(v.get("prop_kind", "")) == "ARC_PYLON":
			shocked_ids[vid] = true
			m._activate_arc_pylon(v)
		elif str(v.get("prop_kind", "")) == "FORGE_ANVIL":
			shocked_ids[vid] = true
			anvils_to_fire.append(v)
	if not energized_warplates.is_empty():
		for v_wp in m.entities.duplicate():
			if int(v_wp.get("hp", 0)) <= 0:
				continue
			var vid_wp: String = str(v_wp.get("id", ""))
			if shocked_ids.has(vid_wp):
				continue
			var vkind_wp: String = str(v_wp.get("kind", ""))
			var vpk_wp: String = str(v_wp.get("prop_kind", ""))
			if vkind_wp != "MONSTER" and vpk_wp != "ARC_PYLON" and vpk_wp != "FORGE_ANVIL":
				continue
			if vkind_wp == "MONSTER" and float(v_wp.get("height_z", 0.0)) > 0.14:
				continue
			var vp_wp: Vector2i = v_wp.get("pos", Vector2i(-99, -99))
			var best_wp := Vector2i(-1, -1)
			var best_md: int = 99
			for wp_src in energized_warplates:
				var md_wp: int = absi(vp_wp.x - wp_src.x) + absi(vp_wp.y - wp_src.y)
				if md_wp < best_md and _can_warplate_arc_bridge(wp_src, vp_wp):
					best_md = md_wp
					best_wp = wp_src
			if best_wp == Vector2i(-1, -1):
				continue
			shocked_ids[vid_wp] = true
			_spawn_warplate_bolt(best_wp, vp_wp, from_env)
			if vkind_wp == "MONSTER":
				v_wp["elec_water_cd"] = 0.65
				var is_metal_wp: bool = bool(v_wp.get("metal_conductor", false))
				var tot_wp: int = shock_dmg + (4 if is_metal_wp else 0) + (4 if m._has_relic("RELIC_TESLA_COIL") else 0)
				if not from_env or _is_tile_near_player_env(vp_wp, 520.0):
					m._play_electrocute_fx(v_wp, 1)
				m._damage_entity(v_wp, tot_wp, Color("#38bdf8"), "⚡ WARPLATE ARC -%d" % tot_wp)
			elif vpk_wp == "ARC_PYLON":
				m._activate_arc_pylon(v_wp)
			elif vpk_wp == "FORGE_ANVIL":
				anvils_to_fire.append(v_wp)
	for wt in wet_tiles:
		if m.air_gases.has(wt):
			detonate_explosive_gas(wt, 12)
	for anv in anvils_to_fire:
		trigger_anvil_discharge(anv, shock_dmg, already_conducted, discharged_anvils, from_env)

# ------------------------------------------------------------------------------
# Liquid Waves, Cloud Gusts, Displacement & Wall Splash
# ------------------------------------------------------------------------------

func trigger_cloud_gust(origin: Vector2i, wdir: Vector2i, cloud_kind: String) -> void:
	m.combo.register_link("GALE DISPERSION")
	if m.sfx != null:
		m.sfx.play_at("wind", m._grid_to_world(origin), -9.5)
	var perp := Vector2i(-wdir.y, wdir.x)
	var blown_from: Array[Vector2i] = []
	for side: int in [-1, 0, 1]:
		var sp: Vector2i = origin + perp * side
		if str(m.surfaces.get(sp, "")) == cloud_kind:
			blown_from.append(sp)
	for sp in blown_from:
		var rem_t: int = maxi(1, int(m.steam_timers.get(sp, 2)))
		clear_surface_at(sp)
		var dest := sp
		for _k in range(2):
			var np := dest + wdir
			if m.walls.has(np) or m.chasms.has(np) or (m.doors.has(np) and not bool(m.doors[np].get("open", false))):
				break
			dest = np
		if dest != sp and str(m.surfaces.get(dest, "")) in ["", "STEAM", "SMOKE"]:
			m.surfaces[dest] = cloud_kind
			m.steam_timers[dest] = rem_t
			set_surface(dest, cloud_kind)
			refresh_surface_neighbors(dest)
	m._spawn_popup(origin + wdir, "💨 CLOUD BLOWN!", Color("#e2e8f0"))
	m._log("💨 Gale Thrust blew the %s cloud downwind!" % cloud_kind.capitalize())

func trigger_liquid_wave(origin: Vector2i, wdir: Vector2i, s_kind: String) -> void:
	var is_water: bool = (s_kind == "WET")
	var scooped: Dictionary = FluidPhys.scoop_wave_volume(origin, wdir, s_kind, m.surfaces, m.liquid_volume, m.elevation, m.walls, m.doors)
	var rem_vol: int = int(scooped["volume"])
	if rem_vol <= 0:
		return
	var drained_src: Array = scooped["drained_tiles"]
	for dp in drained_src:
		clear_surface_at(dp)
		var drained_e: Dictionary = m._get_entity_at(dp)
		if not drained_e.is_empty():
			sync_cask_buoyancy(drained_e)

	m.combo.register_link("TIDAL SURGE" if is_water else "OIL WAVE")
	m.shake_strength = maxf(m.shake_strength, 4.8)
	if m.sfx != null:
		m.sfx.play_at("splash" if is_water else "oil", m._grid_to_world(origin), -8.5)

	var wave_tiles: Array[Vector2i] = []
	var steam_cnt: int = 0
	var oil_ignite_seed := Vector2i(-1, -1)
	var waterfall_triggered: bool = false
	var chasm_spill: bool = false
	var cur: Vector2i = origin
	var last_depositable: Vector2i = origin
	var prev_e: int = m._get_elev(origin)

	var orig_ent: Dictionary = m._get_entity_at(origin)
	if not orig_ent.is_empty() and orig_ent != m.player_ent and not m._is_immovable(orig_ent):
		if orig_ent["kind"] == "MONSTER" or str(orig_ent.get("prop_kind", "")) == "OIL_CASK":
			m._slide_entity(orig_ent, wdir, 3, 0, 4)

	var max_reach: int = clampi(1 + int(rem_vol / 2), 2, 4)
	for step_i in range(1, max_reach + 1):
		if rem_vol <= 0:
			break
		var np: Vector2i = cur + wdir
		if m.walls.has(np) or (m.doors.has(np) and not bool(m.doors[np].get("open", false))):
			var dep_p: Vector2i = cur if str(m.surfaces.get(cur, "")) != "ICE" else last_depositable
			if not m.walls.has(dep_p) and not m.chasms.has(dep_p) and str(m.surfaces.get(dep_p, "")) != "ICE" and rem_vol > 0:
				var dep_s: String = str(m.surfaces.get(dep_p, ""))
				if is_water and dep_s == "OIL":
					var disp_wc: Dictionary = displace_liquid_outward(dep_p, -wdir, "OIL")
					if disp_wc["pos"] != Vector2i(-1, -1):
						if bool(disp_wc["ignited"]): oil_ignite_seed = disp_wc["pos"]
						if not wave_tiles.has(disp_wc["pos"]): wave_tiles.append(disp_wc["pos"])
				elif (not is_water) and dep_s == "WET":
					var disp_oc: Dictionary = displace_liquid_outward(dep_p, -wdir, "WET")
					if disp_oc["pos"] != Vector2i(-1, -1) and not wave_tiles.has(disp_oc["pos"]):
						wave_tiles.append(disp_oc["pos"])
				var pv_c: int = int(m.liquid_volume.get(dep_p, 0)) if str(m.surfaces.get(dep_p, "")) == s_kind else 0
				m.surfaces[dep_p] = s_kind
				m.liquid_volume[dep_p] = pv_c + rem_vol
				rem_vol = 0
				if not wave_tiles.has(dep_p):
					wave_tiles.append(dep_p)
			break
		if m.chasms.has(np):
			chasm_spill = true
			m._spawn_waterfall_fx(cur, np, s_kind, rem_vol, 1, true)
			rem_vol = 0
			m._spawn_popup(np, "🌊 BLASTED INTO CHASM!" if is_water else "🛢 OIL INTO CHASM!", Color("#7dd3fc") if is_water else Color("#c084fc"))
			m._log("🌊 Gale Thrust blasted the %s straight into the Abyssal Chasm!" % ("Water" if is_water else "Oil"))
			break
		var next_e: int = m._get_elev(np)
		if next_e > prev_e:
			var dep_u: Vector2i = cur if str(m.surfaces.get(cur, "")) != "ICE" else last_depositable
			if not m.walls.has(dep_u) and not m.chasms.has(dep_u) and str(m.surfaces.get(dep_u, "")) != "ICE" and rem_vol > 0:
				var dep_us: String = str(m.surfaces.get(dep_u, ""))
				if is_water and dep_us == "OIL":
					var disp_wu: Dictionary = displace_liquid_outward(dep_u, -wdir, "OIL")
					if disp_wu["pos"] != Vector2i(-1, -1):
						if bool(disp_wu["ignited"]): oil_ignite_seed = disp_wu["pos"]
						if not wave_tiles.has(disp_wu["pos"]): wave_tiles.append(disp_wu["pos"])
				elif (not is_water) and dep_us == "WET":
					var disp_ou: Dictionary = displace_liquid_outward(dep_u, -wdir, "WET")
					if disp_ou["pos"] != Vector2i(-1, -1) and not wave_tiles.has(disp_ou["pos"]):
						wave_tiles.append(disp_ou["pos"])
				var pv_u: int = int(m.liquid_volume.get(dep_u, 0)) if str(m.surfaces.get(dep_u, "")) == s_kind else 0
				m.surfaces[dep_u] = s_kind
				m.liquid_volume[dep_u] = pv_u + rem_vol
				rem_vol = 0
				if not wave_tiles.has(dep_u):
					wave_tiles.append(dep_u)
			break
		if next_e < prev_e:
			var perp := Vector2i(-wdir.y, wdir.x)
			var splash_center: Vector2i = np + wdir
			if m.walls.has(splash_center) or m.chasms.has(splash_center) or (m.doors.has(splash_center) and not bool(m.doors[splash_center].get("open", false))) or m._get_elev(splash_center) > next_e:
				splash_center = np
			var basin_order: Array[Vector2i] = [
				splash_center,
				np,
				splash_center + perp,
				splash_center - perp,
				splash_center + wdir,
				np + perp,
				np - perp,
				splash_center + wdir + perp,
				splash_center + wdir - perp,
			]
			var valid_basin: Array[Vector2i] = []
			for bp in basin_order:
				if not valid_basin.has(bp) and not m.walls.has(bp) and not m.chasms.has(bp) and not (m.doors.has(bp) and not bool(m.doors[bp].get("open", false))) and m._get_elev(bp) <= next_e and str(m.surfaces.get(bp, "")) != "ICE":
					valid_basin.append(bp)
			if valid_basin.is_empty():
				break
			waterfall_triggered = true
			m.combo.register_link("WATERFALL DELUGE" if is_water else "OIL CASCADE")
			m.shake_strength = maxf(m.shake_strength, 5.4 if m.depth == 1 else 6.4)
			m._do_hitstop(0.032, 0.28)
			m._do_camera_zoom_punch(m.target_zoom + 0.04)
			if m.sfx != null:
				m.sfx.play_at("splash" if is_water else "oil", m._grid_to_world(np), -7.0)
			m._spawn_waterfall_fx(cur, np, s_kind, rem_vol, 1, false)
			if rem_vol >= 5:
				for side_s in [-1, 1]:
					var h_side: Vector2i = cur + perp * side_s
					var l_side: Vector2i = np + perp * side_s
					if not m.walls.has(h_side) and not m.chasms.has(h_side) and not (m.doors.has(h_side) and not bool(m.doors[h_side].get("open", false))) and m._get_elev(h_side) <= prev_e and not m.walls.has(l_side) and not m.chasms.has(l_side) and not (m.doors.has(l_side) and not bool(m.doors[l_side].get("open", false))) and m._get_elev(l_side) < m._get_elev(h_side):
						m._spawn_waterfall_fx(h_side, l_side, s_kind, maxi(1, int(rem_vol / 3)), 1, false)
			var b_idx: int = 0
			var basin_guard: int = 0
			while rem_vol > 0 and not valid_basin.is_empty() and basin_guard < 32:
				basin_guard += 1
				var sp: Vector2i = valid_basin[b_idx]
				var cur_sp: String = str(m.surfaces.get(sp, ""))
				var wv: Dictionary = m._get_entity_at(sp)
				var has_bz_sp: bool = (not wv.is_empty() and str(wv.get("prop_kind", "")) == "BRAZIER")
				if is_water and (cur_sp == "BURNING" or has_bz_sp):
					if has_bz_sp:
						m._snuff_brazier_silent(wv)
						m.combo.register_link("QUENCHED BRAZIER")
					m.surfaces[sp] = "STEAM"
					m.steam_timers[sp] = 4
					m.burn_timers.erase(sp)
					m.burn_created_turn.erase(sp)
					m.burn_fuel_timers.erase(sp)
					m.liquid_volume.erase(sp)
					steam_cnt += 1
					rem_vol -= 1
					if not wave_tiles.has(sp):
						wave_tiles.append(sp)
					b_idx = (b_idx + 1) % valid_basin.size()
					continue
				if is_water and cur_sp == "OIL":
					var disp_b: Dictionary = displace_liquid_outward(sp, wdir, "OIL")
					if disp_b["pos"] != Vector2i(-1, -1):
						if bool(disp_b["ignited"]):
							oil_ignite_seed = disp_b["pos"]
						if not wave_tiles.has(disp_b["pos"]):
							wave_tiles.append(disp_b["pos"])
				elif (not is_water) and cur_sp == "WET":
					var disp_bw: Dictionary = displace_liquid_outward(sp, wdir, "WET")
					if disp_bw["pos"] != Vector2i(-1, -1) and not wave_tiles.has(disp_bw["pos"]):
						wave_tiles.append(disp_bw["pos"])
				if not is_water and (cur_sp == "BURNING" or has_bz_sp or (not wv.is_empty() and str(wv.get("prop_kind", "")) == "OIL_CASK" and int(wv.get("fuse_turns", 0)) > 0)):
					oil_ignite_seed = sp
				var add_here: int = mini(rem_vol, 3 if b_idx == 0 else (2 if b_idx <= 3 else 1))
				var pv_b: int = int(m.liquid_volume.get(sp, 0)) if str(m.surfaces.get(sp, "")) == s_kind else 0
				m.surfaces[sp] = s_kind
				m.liquid_volume[sp] = pv_b + add_here
				rem_vol -= add_here
				if not wave_tiles.has(sp):
					wave_tiles.append(sp)
				b_idx = (b_idx + 1) % valid_basin.size()

			for sp in wave_tiles:
				m._spawn_water_splash(m._grid_to_world(sp) + Vector2(0.0, 12.0 + m._elev_y_offset(m._get_elev(sp))), sp == splash_center, sp == splash_center)
				var wv: Dictionary = m._get_entity_at(sp)
				if not wv.is_empty() and wv != m.player_ent and not m._is_immovable(wv):
					if str(wv.get("prop_kind", "")) == "OIL_CASK" and is_water:
						if int(wv.get("fuse_turns", 0)) > 0:
							quench_oil_cask_fuse(wv)
						sync_cask_buoyancy(wv)
					if wv["kind"] == "MONSTER" or str(wv.get("prop_kind", "")) in ["OIL_CASK", "BOULDER"]:
						m._slide_entity(wv, wdir, 3, 0, 4)
						if wv["kind"] == "MONSTER":
							m._spawn_popup(wv["pos"], "🌊 WASHED AWAY!", Color("#7dd3fc"))
			m._spawn_shockwave(np, 165.0, Color(0.45, 0.86, 1.0, 0.55) if is_water else Color(0.76, 0.45, 1.0, 0.55), 0.022)
			m._spawn_popup(np, "🌊 WATERFALL DELUGE!" if is_water else "🛢 OIL CASCADE!", Color("#7dd3fc") if is_water else Color("#c084fc"))
			m._log("🌊 Gale Thrust blasted the %s over the cliff lip — temporary cascade flooded the lower floor!" % ("Tidepool" if is_water else "Oil"))
			break

		var cur_np: String = str(m.surfaces.get(np, ""))
		var hit_e: Dictionary = m._get_entity_at(np)
		var has_bz_np: bool = (not hit_e.is_empty() and str(hit_e.get("prop_kind", "")) == "BRAZIER")
		if is_water and (cur_np == "BURNING" or has_bz_np):
			if has_bz_np:
				m._snuff_brazier_silent(hit_e)
				m.combo.register_link("QUENCHED BRAZIER")
			m.surfaces[np] = "STEAM"
			m.steam_timers[np] = 4
			m.burn_timers.erase(np)
			m.burn_created_turn.erase(np)
			m.burn_fuel_timers.erase(np)
			m.liquid_volume.erase(np)
			steam_cnt += 1
			rem_vol -= 1
			last_depositable = np
		elif cur_np != "ICE":
			if is_water and cur_np == "OIL":
				var disp_f: Dictionary = displace_liquid_outward(np, wdir, "OIL")
				if disp_f["pos"] != Vector2i(-1, -1):
					if bool(disp_f["ignited"]):
						oil_ignite_seed = disp_f["pos"]
					if not wave_tiles.has(disp_f["pos"]):
						wave_tiles.append(disp_f["pos"])
			elif (not is_water) and cur_np == "WET":
				var disp_fw: Dictionary = displace_liquid_outward(np, wdir, "WET")
				if disp_fw["pos"] != Vector2i(-1, -1) and not wave_tiles.has(disp_fw["pos"]):
					wave_tiles.append(disp_fw["pos"])
			if not is_water and (cur_np == "BURNING" or has_bz_np or (not hit_e.is_empty() and str(hit_e.get("prop_kind", "")) == "OIL_CASK" and int(hit_e.get("fuse_turns", 0)) > 0)):
				oil_ignite_seed = np
			var dep: int = rem_vol if step_i == max_reach else mini(rem_vol, 1)
			var pv_n: int = int(m.liquid_volume.get(np, 0)) if cur_np == s_kind else 0
			m.surfaces[np] = s_kind
			m.liquid_volume[np] = pv_n + dep
			rem_vol -= dep
			last_depositable = np
			if is_water and not hit_e.is_empty() and str(hit_e.get("prop_kind", "")) == "OIL_CASK" and int(hit_e.get("fuse_turns", 0)) > 0:
				quench_oil_cask_fuse(hit_e)
		if not wave_tiles.has(np):
			wave_tiles.append(np)
		m._spawn_water_splash(m._grid_to_world(np) + Vector2(0.0, 12.0 + m._elev_y_offset(next_e)), false, step_i == 1)
		if not hit_e.is_empty() and hit_e != m.player_ent and not m._is_immovable(hit_e):
			if hit_e["kind"] == "MONSTER" or str(hit_e.get("prop_kind", "")) == "OIL_CASK":
				m._slide_entity(hit_e, wdir, 2, 0, 3)
		cur = np
		prev_e = next_e

	if rem_vol > 0 and not chasm_spill:
		var dep_rem: Vector2i = cur if str(m.surfaces.get(cur, "")) != "ICE" else last_depositable
		if not m.walls.has(dep_rem) and not m.chasms.has(dep_rem) and str(m.surfaces.get(dep_rem, "")) != "ICE":
			var dep_rs: String = str(m.surfaces.get(dep_rem, ""))
			if is_water and dep_rs == "OIL":
				var disp_wr: Dictionary = displace_liquid_outward(dep_rem, -wdir, "OIL")
				if disp_wr["pos"] != Vector2i(-1, -1):
					if bool(disp_wr["ignited"]): oil_ignite_seed = disp_wr["pos"]
					if not wave_tiles.has(disp_wr["pos"]): wave_tiles.append(disp_wr["pos"])
			elif (not is_water) and dep_rs == "WET":
				var disp_or: Dictionary = displace_liquid_outward(dep_rem, -wdir, "WET")
				if disp_or["pos"] != Vector2i(-1, -1) and not wave_tiles.has(disp_or["pos"]):
					wave_tiles.append(disp_or["pos"])
			var pv_r: int = int(m.liquid_volume.get(dep_rem, 0)) if str(m.surfaces.get(dep_rem, "")) == s_kind else 0
			m.surfaces[dep_rem] = s_kind
			m.liquid_volume[dep_rem] = pv_r + rem_vol
			if not wave_tiles.has(dep_rem):
				wave_tiles.append(dep_rem)

	for wt in wave_tiles:
		if m.surfaces.has(wt):
			set_surface(wt, str(m.surfaces[wt]))
			refresh_surface_neighbors(wt)
		var wt_ent: Dictionary = m._get_entity_at(wt)
		if not wt_ent.is_empty() and str(wt_ent.get("prop_kind", "")) == "OIL_CASK":
			sync_cask_buoyancy(wt_ent)
	if oil_ignite_seed != Vector2i(-1, -1):
		m.combo.register_link("OIL WAVE IGNITION")
		ignite_connected_oil(oil_ignite_seed, 13)
	if m.sfx != null:
		if steam_cnt >= 8:
			m.sfx.play_at("steam_xl", m._grid_to_world(cur), -4.0, 1.0, true)
		elif steam_cnt > 0:
			m.sfx.play_steam(steam_cnt, m._grid_to_world(cur))
	if not waterfall_triggered and not chasm_spill:
		m._spawn_popup(origin + wdir, "🌊 TIDAL SURGE!" if is_water else "🛢 OIL WAVE!", Color("#38bdf8") if is_water else Color("#a855f7"))
		m._log("🌊 Gale Thrust surged the %s pool forward!" % ("Water" if is_water else "Oil"))

func resolve_wall_splash_tile(origin: Vector2i, gp: Vector2i, avoid_closed_doors: bool = false) -> Vector2i:
	var is_blocked_gp: bool = m.walls.has(gp) or (avoid_closed_doors and m.doors.has(gp) and not bool(m.doors[gp].get("open", false)))
	if not is_blocked_gp:
		return gp
	var best: Vector2i = gp
	var best_d: int = 9999
	for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
		var np: Vector2i = gp + d
		var closed_d_np: bool = avoid_closed_doors and m.doors.has(np) and not bool(m.doors[np].get("open", false))
		if np.x >= 0 and np.y >= 0 and np.x < m.map_w and np.y < m.map_h and not m.walls.has(np) and not m.chasms.has(np) and not closed_d_np:
			var dist: int = absi(np.x - origin.x) + absi(np.y - origin.y)
			if dist < best_d:
				best_d = dist
				best = np
	return best

func displace_liquid_outward(tp: Vector2i, push_vec: Vector2i, displaced_kind: String) -> Dictionary:
	var pdir := Vector2i(signi(push_vec.x), 0) if absi(push_vec.x) >= absi(push_vec.y) else Vector2i(0, signi(push_vec.y))
	if pdir == Vector2i.ZERO:
		pdir = Vector2i(0, 1)
	var perp := Vector2i(-pdir.y, pdir.x)
	var tp_e: int = m._get_elev(tp)
	var old_v: int = maxi(1, int(m.liquid_volume.get(tp, 1)))
	var order: Array[Vector2i] = [pdir, perp, -perp, -pdir]
	var chasm_fallback := Vector2i(-1, -1)
	var ring1_open: Array[Vector2i] = []
	for d_cand in order:
		var dp: Vector2i = tp + d_cand
		if dp.x < 0 or dp.y < 0 or dp.x >= m.map_w or dp.y >= m.map_h:
			continue
		if m.walls.has(dp):
			continue
		if m.doors.has(dp) and not bool(m.doors[dp].get("open", false)):
			continue
		if m.chasms.has(dp):
			if chasm_fallback == Vector2i(-1, -1):
				chasm_fallback = dp
			continue
		if m._get_elev(dp) > tp_e:
			continue
		ring1_open.append(dp)
		var ex: String = str(m.surfaces.get(dp, ""))
		var dp_ent: Dictionary = m._get_entity_at(dp)
		var has_bz_dp: bool = (not dp_ent.is_empty() and str(dp_ent.get("prop_kind", "")) == "BRAZIER")
		var ok_target: bool = (ex in ["", displaced_kind, "SMOKE", "STEAM"]) or (displaced_kind == "OIL" and ex == "BURNING")
		if ok_target:
			var prev_dv: int = int(m.liquid_volume.get(dp, 0)) if ex == displaced_kind else 0
			wake_dormant_fluid(dp)
			m.surfaces[dp] = displaced_kind
			m.liquid_volume[dp] = prev_dv + old_v
			return {"pos": dp, "ignited": (displaced_kind == "OIL" and (ex == "BURNING" or has_bz_dp))}
	for mid in ring1_open:
		var mid_e: int = m._get_elev(mid)
		for d2 in order:
			var dp2: Vector2i = mid + d2
			if dp2 == tp or dp2.x < 0 or dp2.y < 0 or dp2.x >= m.map_w or dp2.y >= m.map_h:
				continue
			if m.walls.has(dp2) or m.chasms.has(dp2):
				continue
			if m.doors.has(dp2) and not bool(m.doors[dp2].get("open", false)):
				continue
			if m._get_elev(dp2) > mid_e:
				continue
			var ex2: String = str(m.surfaces.get(dp2, ""))
			var dp2_ent: Dictionary = m._get_entity_at(dp2)
			var has_bz_dp2: bool = (not dp2_ent.is_empty() and str(dp2_ent.get("prop_kind", "")) == "BRAZIER")
			var ok2: bool = (ex2 in ["", displaced_kind, "SMOKE", "STEAM"]) or (displaced_kind == "OIL" and ex2 == "BURNING")
			if ok2:
				var prev_dv2: int = int(m.liquid_volume.get(dp2, 0)) if ex2 == displaced_kind else 0
				wake_dormant_fluid(dp2)
				m.surfaces[dp2] = displaced_kind
				m.liquid_volume[dp2] = prev_dv2 + old_v
				return {"pos": dp2, "ignited": (displaced_kind == "OIL" and (ex2 == "BURNING" or has_bz_dp2))}
	if chasm_fallback != Vector2i(-1, -1):
		m._spawn_waterfall_fx(tp, chasm_fallback, displaced_kind, old_v, 1, true)
		return {"pos": Vector2i(-1, -1), "ignited": false, "chasm": true}
	return {"pos": Vector2i(-1, -1), "ignited": false}

# ------------------------------------------------------------------------------
# End-of-Turn Fluid, Flammability & Steam/Smoke Simulation
# ------------------------------------------------------------------------------

func step_continuous_aqueduct_sources() -> bool:
	if m == null or m.wall_hazards.is_empty():
		return false
	var wet_total: int = 0
	for sf_k in m.surfaces.keys():
		if str(m.surfaces[sf_k]) == "WET":
			wet_total += 1
	var topped_any: bool = false
	for wp in m.wall_hazards.keys():
		var wh: Dictionary = m.wall_hazards[wp]
		if str(wh.get("kind", "")) != "WATER_GRATE" or not bool(wh.get("continuous_flow", false)):
			continue
		var fdir: Vector2i = wh.get("flow_dir", Vector2i(0, 1))
		var origin_tile: Vector2i = (wp as Vector2i) + fdir
		if origin_tile.x <= 0 or origin_tile.y <= 0 or origin_tile.x >= m.map_w - 1 or origin_tile.y >= m.map_h - 1:
			continue
		if m.walls.has(origin_tile) or m.chasms.has(origin_tile):
			continue
		if m.doors.has(origin_tile) and not bool(m.doors[origin_tile].get("open", false)):
			continue
		var target_vol: int = 3 if wet_total < 54 else 2
		var cur_s: String = str(m.surfaces.get(origin_tile, ""))
		var cur_v: int = int(m.liquid_volume.get(origin_tile, 0)) if cur_s == "WET" else 0
		if cur_s != "WET" or cur_v < target_vol:
			m.surfaces[origin_tile] = "WET"
			m.liquid_volume[origin_tile] = maxi(cur_v, target_vol)
			m.dormant_preplaced_fluids.erase(origin_tile)
			sync_surface_visual(origin_tile)
			refresh_surface_neighbors(origin_tile)
			topped_any = true
	return topped_any

func simulate_gravity_liquids() -> void:
	m.begin_sim_batch()
	var brazier_pos: Dictionary = {}
	var burning_casks: Dictionary = {}
	for e in m.entities:
		if int(e.get("hp", 0)) <= 0 or e.get("kind") != "PROP":
			continue
		var pk: String = str(e.get("prop_kind", ""))
		if pk == "BRAZIER":
			brazier_pos[e["pos"]] = true
		elif pk == "OIL_CASK" and int(e.get("fuse_turns", 0)) > 0:
			burning_casks[e["pos"]] = true

	m.fluid_sim_tick += 1
	var sim: Dictionary = FluidPhys.step_simulation({
		"surfaces": m.surfaces,
		"liquid_volume": m.liquid_volume,
		"oil_slick": m.oil_slick,
		"wet_film": m.wet_film,
		"oil_film": m.oil_film,
		"fluid_tick": m.fluid_sim_tick,
		"walls": m.walls,
		"chasms": m.chasms,
		"doors": m.doors,
		"elevation": m.elevation,
		"ramps": m.ramps,
		"map_w": m.map_w,
		"map_h": m.map_h,
		"dormant_fluids": m.dormant_preplaced_fluids,
		"explored_tiles": m.explored_tiles,
		"oil_low_viscosity": m._has_passive("PYRO_ALCHEMIST") or m._has_relic("RELIC_NAPALM_PITCH"),
		"brazier_positions": brazier_pos,
		"burning_cask_positions": burning_casks,
		"drain_cache": m.fluid_drain_cache,
		"geom_rev": m.fluid_geom_rev,
	})

	var is_3d_liq: bool = (m.diorama_3d != null and m.diorama_3d.active)
	var newly_wet_set: Dictionary = {}
	for nwp in sim["newly_wet_tiles"]:
		newly_wet_set[nwp] = true
	var neighbor_refresh: Dictionary = {}
	for cp in sim["changed_tiles"]:
		sync_surface_visual(cp)
		if not is_3d_liq and newly_wet_set.has(cp) and m.surface_nodes.has(cp) and is_instance_valid(m.surface_nodes[cp]):
			var sn: Node2D = m.surface_nodes[cp]
			sn.scale = Vector2(0.28, 0.28)
			var tw := m.create_tween()
			tw.tween_property(sn, "scale", Vector2(1.34, 1.34), 0.22).set_ease(Tween.EASE_OUT)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			neighbor_refresh[cp + d] = true
	for dfw in sim.get("dried_wet_tiles", []):
		sync_film_visual(dfw)
		neighbor_refresh[dfw] = true
	for dfo in sim.get("dried_oil_tiles", []):
		sync_film_visual(dfo)
		neighbor_refresh[dfo] = true
	for adj in neighbor_refresh.keys():
		if m.chasms.has(adj):
			continue
		if m.surfaces.has(adj):
			sync_surface_visual(adj)
		elif m.wet_film.has(adj) or m.oil_film.has(adj):
			sync_film_visual(adj)

	var live_wf_keys: Dictionary = {}
	var active_wfs: Array = sim["active_waterfalls"]
	for wf in active_wfs:
		var hp_wf: Vector2i = wf["high_p"]
		var lp_wf: Vector2i = wf["low_p"]
		var kind_wf: String = str(wf["kind"])
		var flow_wf: int = int(wf["flow"])
		var to_ch: bool = bool(wf["to_chasm"])
		var k_wf: String = "%d,%d_%d,%d_%s" % [hp_wf.x, hp_wf.y, lp_wf.x, lp_wf.y, kind_wf]
		live_wf_keys[k_wf] = true
		m._spawn_waterfall_fx(hp_wf, lp_wf, kind_wf, flow_wf, 0, to_ch)
	if active_wfs.size() > 0 and m.sfx != null:
		var wf0: Dictionary = active_wfs[0]
		m.sfx.play_at("splash", m._grid_to_world(wf0.get("low_p", Vector2i.ZERO)), -8.5)
	if m.has_method("record_chain_event"):
		if not (sim["changed_tiles"] as Array).is_empty() or not active_wfs.is_empty():
			m.record_chain_event("FLUID_SPREAD", {"changed_count": (sim["changed_tiles"] as Array).size(), "waterfalls": active_wfs.size()})
		var oil_wf_rides: Array = sim.get("oil_waterfall_rides", []) as Array
		if not oil_wf_rides.is_empty():
			m.record_chain_event("CARRIER_TRANSPORT", {"kind": "OIL_WATERFALL", "tiles": oil_wf_rides})

	for wf_k in m.waterfall_nodes.keys().duplicate():
		if live_wf_keys.has(wf_k):
			continue
		var winfo: Dictionary = m.waterfall_nodes[wf_k]
		var rem_burst: int = int(winfo.get("burst_turns", 0))
		if rem_burst > 0:
			winfo["burst_turns"] = rem_burst - 1
			var bmat: ShaderMaterial = winfo.get("mat")
			if bmat != null:
				bmat.set_shader_parameter("flow_strength", 0.50)
		else:
			m._fade_out_waterfall(wf_k)

	var q_fires: Array = sim["quenched_fire_tiles"]
	var q_braz: Array = sim["quenched_brazier_tiles"]
	var total_steam_q: int = q_fires.size() + q_braz.size()
	for qfp in q_fires:
		m.burn_timers.erase(qfp)
		m.burn_created_turn.erase(qfp)
		m.burn_fuel_timers.erase(qfp)
		if str(m.surfaces.get(qfp, "")) == "STEAM":
			m.steam_timers[qfp] = 4
			set_surface(qfp, "STEAM")
		m._spawn_hit_sparks(qfp, Color("#e2e8f0"), 6)
		if m._has_relic("RELIC_SCALDING_STEAM"):
			var sv: Dictionary = m._get_entity_at(qfp)
			if not sv.is_empty() and sv["kind"] == "MONSTER":
				m._damage_entity(sv, 4, Color("#e2e8f0"), "☁ SCALD -4")
	for qbp in q_braz:
		var bz_e: Dictionary = m._get_entity_at(qbp)
		if not bz_e.is_empty() and str(bz_e.get("prop_kind", "")) == "BRAZIER":
			m._snuff_brazier_silent(bz_e)
			m.combo.register_link("QUENCHED BRAZIER")
			m._spawn_popup(qbp, "☁ BRAZIER QUENCHED!", Color("#e2e8f0"))
			if m.realtime_mode and m.realtime != null and m.realtime.apex != null and m.realtime.apex.nyx != null:
				m.realtime.apex.nyx.on_light_snuff()
		if str(m.surfaces.get(qbp, "")) == "STEAM":
			m.steam_timers[qbp] = 4
			set_surface(qbp, "STEAM")
	if total_steam_q > 0 and m.sfx != null:
		var q_pos: Vector2i = q_fires[0] if not q_fires.is_empty() else q_braz[0]
		if total_steam_q >= 8:
			m.sfx.play_at("steam_xl", m._grid_to_world(q_pos), -4.0, 1.0, true)
		else:
			m.sfx.play_steam(total_steam_q, m._grid_to_world(q_pos))
	if total_steam_q > 0 and m.has_method("record_chain_event"):
		var q_ev_pos: Vector2i = q_fires[0] if not q_fires.is_empty() else q_braz[0]
		m.record_chain_event("STEAM_ERUPTION", {"pos": q_ev_pos, "count": total_steam_q, "source": "FLUID_QUENCH"})

	for qf_p in sim["quenched_fuse_tiles"]:
		var fe: Dictionary = m._get_entity_at(qf_p)
		if not fe.is_empty() and str(fe.get("prop_kind", "")) == "OIL_CASK":
			quench_oil_cask_fuse(fe)

	for ig in sim["ignited_oil_tiles"]:
		if str(m.surfaces.get(ig, "")) == "OIL" or m.oil_slick.has(ig) or m.oil_film.has(ig):
			m.combo.register_link("CREEPING OIL IGNITION")
			ignite_connected_oil(ig, 13)

	var flow_vecs: Dictionary = sim["flow_vectors"]
	for e in m.entities.duplicate():
		if int(e.get("hp", 0)) <= 0 or str(e.get("prop_kind", "")) != "OIL_CASK":
			continue
		var ep: Vector2i = e["pos"]
		var was_floating: bool = bool(e.get("floating", false))
		var drifted: bool = false
		if was_floating:
			var drift_to := Vector2i(-1, -1)
			var drift_chasm: bool = false
			var drift_drop: bool = false
			var best_score: int = -1
			for fv in flow_vecs.get(ep, []):
				if str(fv.get("kind", "WET")) != "WET":
					continue
				var np: Vector2i = fv["to"]
				var to_ch: bool = bool(fv["to_chasm"])
				var is_dr: bool = bool(fv["is_drop"])
				var occ: Dictionary = m._get_entity_at(np) if not to_ch else {}
				if not occ.is_empty() and str(occ.get("prop_kind", "")) != "BRAZIER":
					continue
				var sc: int = int(fv["amt"]) + (10 if is_dr else 0) + (2 if not to_ch else 0)
				if sc > best_score:
					best_score = sc
					drift_to = np
					drift_chasm = to_ch
					drift_drop = is_dr
			if drift_to != Vector2i(-1, -1):
				drifted = true
				if m.has_method("record_chain_event"):
					m.record_chain_event("CARRIER_TRANSPORT", {"kind": "FLOATING_CASK", "entity": e, "pos": drift_to, "to_chasm": drift_chasm})
				if drift_chasm:
					e["pos"] = drift_to
					m._tween_entity_pos(e, m._get_elev(ep), 0)
					m.combo.register_link("WATERFALL CHASM SWEEP")
					m._damage_entity(e, 999, Color("#c084fc"), "🌊 SWEPT INTO CHASM!")
					continue
				var hit_b: Dictionary = m._get_entity_at(drift_to)
				if not hit_b.is_empty() and str(hit_b.get("prop_kind", "")) == "BRAZIER":
					ignite_oil_cask_fuse(e)
				else:
					var old_e: int = m._get_elev(ep)
					var new_e: int = m._get_elev(drift_to)
					e["pos"] = drift_to
					m._tween_entity_pos(e, old_e, new_e)
					var dest_deep: bool = (str(m.surfaces.get(drift_to, "")) == "WET" and int(m.liquid_volume.get(drift_to, 0)) >= 2)
					m._spawn_water_splash(m._grid_to_world(drift_to) + Vector2(0.0, 12.0 + m._elev_y_offset(new_e)), drift_drop, drift_drop)
					if drift_drop and not dest_deep:
						m.combo.register_link("WATERFALL RUPTURE")
						rupture_oil_cask_at(e, drift_to, false)
						continue
					if str(m.surfaces.get(drift_to, "")) == "BURNING":
						ignite_oil_cask_fuse(e)
					else:
						for bd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
							var ab: Dictionary = m._get_entity_at(drift_to + bd)
							if not ab.is_empty() and str(ab.get("prop_kind", "")) == "BRAZIER":
								ignite_oil_cask_fuse(e)
								break
		var became_float: bool = sync_cask_buoyancy(e)
		if became_float and not drifted:
			m._spawn_popup(e["pos"], "🌊 FLOATING!", Color("#7dd3fc"))

	# Conserved-mass ACID gravity & hydrostatic spread + Wood Door dissolution + Acid corrosion!
	var acid_sim: Dictionary = FluidPhys.step_acid_gravity(
		m.surfaces, m.liquid_volume, m.walls, m.chasms, m.doors, m.elevation, m.ramps, m.map_w, m.map_h
	)
	for acp in acid_sim.get("changed_tiles", []):
		sync_surface_visual(acp)
		refresh_surface_neighbors(acp)
	for br_p in m.wooden_bridges.keys().duplicate():
		if str(m.surfaces.get(br_p, "")) == "ACID":
			m.arch.damage_or_collapse_bridge(br_p, "ACID", true)
	for adoor_p in acid_sim.get("dissolved_doors", []):
		if m.doors.has(adoor_p) and str(m.doors[adoor_p].get("material", "WOOD")) == "WOOD":
			var raw_adn: Variant = m.doors[adoor_p].get("node")
			if is_instance_valid(raw_adn):
				(raw_adn as Node).queue_free()
			m.doors.erase(adoor_p)
			m._spawn_wood_splinters(adoor_p)
			m.combo.register_link("ACID DISSOLVED DOOR")
			m._spawn_popup(adoor_p, "🧪 DOOR DISSOLVED!", Color("#84cc16"))
			m._log("🧪 Corrosive Vitriol dissolved the wooden door!")
			wake_adjacent_dormant_fluids(adoor_p)
			m.mark_fluid_geom_dirty()
			m.mark_fov_dirty()
	for ent_a in m.entities.duplicate():
		if int(ent_a.get("hp", 0)) <= 0 or ent_a.get("kind") != "MONSTER":
			continue
		var ap_e: Vector2i = ent_a["pos"]
		var surf_e: String = str(m.surfaces.get(ap_e, ""))
		if surf_e == "ACID":
			apply_acid_corrosion(ap_e, ent_a)
		elif surf_e == "SCALDING_STEAM":
			ent_a["alert"] = "HOSTILE"
			m._update_alert_badge(ent_a)
			m._damage_entity(ent_a, 6, Color("#fb923c"), "♨ SCALD -6")
	if m.destruct != null:
		m.destruct.tick_environmental_corrosion_and_fire()
	m.end_sim_batch()

func tick_steam_clouds() -> void:
	var just_smoked: Array[Vector2i] = []
	for bp in m.burn_timers.keys().duplicate():
		if str(m.surfaces.get(bp, "")) != "BURNING":
			m.burn_timers.erase(bp)
			continue
		var rem_b: int = int(m.burn_timers[bp]) - 1
		if rem_b <= 0:
			m.burn_timers.erase(bp)
			var had_unburned_carp: bool = m.is_flammable_carpet_at(bp)
			if had_unburned_carp:
				consume_burned_carpet(bp)
			if m.rng.randf() < 0.45:
				m.surfaces[bp] = "SMOKE"
				m.steam_timers[bp] = 3
				just_smoked.append(bp)
			else:
				clear_surface_at(bp)
		else:
			m.burn_timers[bp] = rem_b
	for sp in just_smoked:
		set_surface(sp, "SMOKE")
	for sp in just_smoked:
		refresh_surface_neighbors(sp)

	# Tick blazing Oil burning on top of Water (damages monsters, leaves Water intact underneath when burned out!)
	for bow_p in m.burning_oil_water.keys().duplicate():
		if str(m.surfaces.get(bow_p, "")) != "WET":
			m.burning_oil_water.erase(bow_p)
			clear_oil_water_flames(bow_p)
			continue
		var bow_ent: Dictionary = m._get_entity_at(bow_p)
		if not bow_ent.is_empty() and bow_ent.get("kind") == "MONSTER":
			m._damage_entity(bow_ent, 3, Color("#fb923c"), "🔥 OIL-WATER -3")
		var rem_bow: int = int(m.burning_oil_water[bow_p]) - 1
		if rem_bow <= 0:
			m.burning_oil_water.erase(bow_p)
			clear_oil_water_flames(bow_p)
			sync_surface_visual(bow_p)
			m._spawn_hit_sparks(bow_p, Color("#e2e8f0"), 4)
		else:
			m.burning_oil_water[bow_p] = rem_bow

	# Slowly air-dry thin capillary Water & Oil residue films over time!
	for wfp in m.wet_film.keys().duplicate():
		if m.surfaces.has(wfp):
			m.wet_film.erase(wfp)
			clear_film_visual(wfp)
			continue
		var rem_wf: int = int(m.wet_film[wfp]) - 1
		if rem_wf <= 0:
			m.wet_film.erase(wfp)
			clear_film_visual(wfp)
			refresh_surface_neighbors(wfp)
		else:
			m.wet_film[wfp] = rem_wf
			sync_film_visual(wfp)

	for ofp in m.oil_film.keys().duplicate():
		if m.surfaces.has(ofp):
			m.oil_film.erase(ofp)
			clear_film_visual(ofp)
			continue
		var rem_of: int = int(m.oil_film[ofp]) - 1
		if rem_of <= 0:
			m.oil_film.erase(ofp)
			clear_film_visual(ofp)
			refresh_surface_neighbors(ofp)
		else:
			m.oil_film[ofp] = rem_of
			sync_film_visual(ofp)

	for sp in m.steam_timers.keys().duplicate():
		var rem: int = int(m.steam_timers[sp]) - 1
		if rem <= 0:
			m.steam_timers.erase(sp)
			if str(m.surfaces.get(sp, "")) in ["STEAM", "SMOKE", "SCALDING_STEAM"]:
				clear_surface_at(sp)
		else:
			m.steam_timers[sp] = rem

	for gp_g in m.air_gases.keys().duplicate():
		var ginfo: Dictionary = m.air_gases[gp_g]
		var grem: int = int(ginfo.get("turns", 1)) - 1
		if grem <= 0:
			clear_air_gas(gp_g)
		else:
			ginfo["turns"] = grem

	for be in m.entities:
		if int(be.get("hp", 0)) <= 0:
			continue
		var bt: int = int(be.get("brittle_turns", 0))
		if bt > 0:
			bt -= 1
			be["brittle_turns"] = bt
			if bt <= 0 and be.get("sprite") != null and is_instance_valid(be["sprite"]):
				(be["sprite"] as Sprite2D).modulate = Color.WHITE

func simulate_flammability_spread() -> void:
	m.begin_sim_batch()
	if not m.active_fire_fronts.is_empty():
		var wf_res: Dictionary = KineticPhys.step_fire_wavefront(
			m.active_fire_fronts, m.surfaces, m.elevation, m.ramps, m.doors, m.active_waterfall_edges, 2, 3, m.oil_slick, m.oil_film, m.burning_oil_water
		)
		m.active_fire_fronts = wf_res["next_fronts"]
		var wf_ignited: Array = wf_res["ignited"]
		if not wf_ignited.is_empty():
			m.combo.register_link("FIRE WAVEFRONT")
			apply_fire_wave_entries(wf_ignited, wf_res["sizzle_wet"], false)

	for e in m.entities.duplicate():
		if int(e.get("hp", 0)) <= 0 or str(e.get("prop_kind", "")) != "OIL_CASK":
			continue
		var ft: int = int(e.get("fuse_turns", 0))
		if ft > 0:
			ft -= 1
			if ft <= 0:
				var bp: Vector2i = e["pos"]
				e["hp"] = 0
				if is_instance_valid(e.get("node")):
					e["node"].queue_free()
				e["node"] = null
				m.entities.erase(e)
				m.combo.register_link("BURNING BARREL BLAST")
				trigger_fire_explosion(bp, 1, 14)
			else:
				e["fuse_turns"] = ft

	var newly_lit: Array[Vector2i] = []
	var newly_lit_set: Dictionary = {}
	var oil_ignite_adj: Array[Vector2i] = []
	var oil_ignite_set: Dictionary = {}
	var casks_to_fuse: Array = []
	var fire_sources: Array[Vector2i] = []
	var fire_src_set: Dictionary = {}
	for p in m.surfaces.keys():
		if str(m.surfaces.get(p, "")) == "BURNING":
			fire_sources.append(p)
			fire_src_set[p] = true
	for bow_src in m.burning_oil_water.keys():
		if not fire_src_set.has(bow_src):
			fire_sources.append(bow_src)
			fire_src_set[bow_src] = true
	# Spatial lookup once per flammability tick instead of O(4 * B * E) linear scans!
	var cask_by_tile: Dictionary = {}
	if not fire_sources.is_empty():
		for ce_f in m.entities:
			if int(ce_f.get("hp", 0)) > 0 and str(ce_f.get("prop_kind", "")) == "OIL_CASK":
				cask_by_tile[ce_f["pos"]] = ce_f
	for p in fire_sources:
		if m.wooden_bridges.has(p):
			m.arch.damage_or_collapse_bridge(p, "FIRE", false)
			if not m.wooden_bridges.has(p):
				continue
		if m.doors.has(p) and str(m.doors[p].get("material", "")) == "WOOD" and not bool(m.doors[p].get("open", false)) and not m.burn_fuel_timers.has(p):
			m.burn_fuel_timers[p] = 2
			m._spawn_popup(p, "🔥 DOOR BURNING!", Color("#fb923c"))
		var fire_e: int = m._get_elev(p)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var np: Vector2i = p + d
			if m.walls.has(np) or m.chasms.has(np):
				continue
			var np_s: String = str(m.surfaces.get(np, ""))
			if np_s == "BURNING" or m.burning_oil_water.has(np) or np_s == "ICE":
				continue
			if m._get_elev(np) > fire_e + 1:
				continue
			if m.doors.has(np) and not bool(m.doors[np].get("open", false)):
				if str(m.doors[np].get("material", "")) == "WOOD":
					if not newly_lit_set.has(np):
						newly_lit_set[np] = true
						newly_lit.append(np)
						m.burn_fuel_timers[np] = 2
						m._spawn_popup(np, "🔥 DOOR BURNING!", Color("#fb923c"))
				continue
			if (np_s == "OIL" or m.oil_slick.has(np) or m.oil_film.has(np)) and m._get_elev(np) <= fire_e:
				if not oil_ignite_set.has(np):
					oil_ignite_set[np] = true
					oil_ignite_adj.append(np)
				continue
			if np_s == "WET":
				continue
			if m.is_flammable_carpet_at(np):
				if not newly_lit_set.has(np):
					newly_lit_set[np] = true
					newly_lit.append(np)
					m.burn_fuel_timers[np] = 3
			elif m.wooden_bridges.has(np):
				if not newly_lit_set.has(np):
					newly_lit_set[np] = true
					newly_lit.append(np)
			var adj_ent: Dictionary = cask_by_tile.get(np, {})
			if not adj_ent.is_empty() and int(adj_ent.get("fuse_turns", 0)) <= 0 and m._get_elev(np) <= fire_e:
				if not casks_to_fuse.has(adj_ent):
					casks_to_fuse.append(adj_ent)

	for np in newly_lit:
		m.surfaces[np] = "BURNING"
	for np in newly_lit:
		set_surface(np, "BURNING")
		var ent: Dictionary = cask_by_tile.get(np, {})
		if not ent.is_empty() and int(ent.get("fuse_turns", 0)) <= 0:
			m.combo.register_link("CARPET FUSE LIT")
			ignite_oil_cask_fuse(ent)
	for op in oil_ignite_adj:
		if str(m.surfaces.get(op, "")) == "OIL" or m.oil_slick.has(op) or m.oil_film.has(op):
			m.combo.register_link("FIRE SPREAD IGNITION")
			ignite_connected_oil(op, 13)
	for cf in casks_to_fuse:
		if int(cf.get("hp", 0)) > 0 and int(cf.get("fuse_turns", 0)) <= 0:
			ignite_oil_cask_fuse(cf)

	for fp in m.burn_fuel_timers.keys().duplicate():
		if str(m.surfaces.get(fp, "")) != "BURNING":
			m.burn_fuel_timers.erase(fp)
			continue
		var rem: int = int(m.burn_fuel_timers[fp]) - 1
		if rem <= 0:
			m.burn_fuel_timers.erase(fp)
			var is_carp_fp: bool = m.is_flammable_carpet_at(fp)
			if is_carp_fp:
				consume_burned_carpet(fp)
			if m.doors.has(fp) and str(m.doors[fp].get("material", "")) == "WOOD":
				var raw_dn2: Variant = m.doors[fp].get("node")
				if is_instance_valid(raw_dn2):
					(raw_dn2 as Node).queue_free()
				m.doors.erase(fp)
				m._spawn_scorch_scar(fp, 1.0)
				m._spawn_wood_splinters(fp)
				m._spawn_popup(fp, "🔥 DOOR BURNED TO ASH!", Color("#fb923c"))
				m._log("🔥 Wooden door burned to ash, opening the passage!")
				wake_adjacent_dormant_fluids(fp)
				m.mark_fluid_geom_dirty()
				m.mark_nav_dirty()
				m.mark_fov_dirty()
		else:
			m.burn_fuel_timers[fp] = rem
	m.end_sim_batch()

func consume_burned_carpet(fp: Vector2i) -> void:
	if m.is_foundry_chapter():
		return
	m.burned_carpets[fp] = true
	if m.carpet_nodes.has(fp):
		var raw_cn: Variant = m.carpet_nodes[fp]
		if m.floor_nodes.has(fp):
			var farr: Array = m.floor_nodes[fp]
			farr.erase(raw_cn)
		if is_instance_valid(raw_cn):
			(raw_cn as Node).queue_free()
		m.carpet_nodes.erase(fp)
	m._spawn_scorch_scar(fp, 0.96)
	m.mark_carpet_burn_dirty()

# ------------------------------------------------------------------------------
# Milestone 1 Tier-1 Physics: Air-Layer Explosive Gas + Vacuum Pull, Acid, Brittle & Splash
# ------------------------------------------------------------------------------

func set_air_gas(p: Vector2i, kind: String = "EXPLOSIVE_GAS", turns: int = 5) -> void:
	if m.walls.has(p) or m.chasms.has(p):
		return
	var cur_s: String = str(m.surfaces.get(p, ""))
	var ent_here: Dictionary = m._get_entity_at(p)
	var lit_braz: bool = (not ent_here.is_empty() and str(ent_here.get("prop_kind", "")) == "BRAZIER")
	m.air_gases[p] = {"kind": kind, "turns": maxi(1, turns)}
	if m.air_gas_nodes.has(p) and is_instance_valid(m.air_gas_nodes[p]):
		m.air_gas_nodes[p].queue_free()
	var gas_sh: Shader = m.surface_opaque_shader if m.surface_opaque_shader != null else m.surface_shader
	if gas_sh != null and m.surface_layer != null:
		var spr := Sprite2D.new()
		spr.texture = m.art.surf_ice_tex
		spr.position = m._grid_to_world(p) + Vector2(0.0, m._elev_y_offset(m._get_elev(p)) - 4.0)
		spr.z_index = 6
		spr.scale = Vector2(1.32, 1.32)
		var mat := ShaderMaterial.new()
		mat.shader = gas_sh
		mat.set_shader_parameter("surface_mode", 8)
		mat.set_shader_parameter("seed_offset", float(p.x * 2.3 + p.y * 1.9))
		mat.set_shader_parameter("neighbor_mask", Vector4(
			1.0 if m.air_gases.has(p + Vector2i(-1, 0)) else 0.0,
			1.0 if m.air_gases.has(p + Vector2i(1, 0)) else 0.0,
			1.0 if m.air_gases.has(p + Vector2i(0, -1)) else 0.0,
			1.0 if m.air_gases.has(p + Vector2i(0, 1)) else 0.0
		))
		mat.set_shader_parameter("fire_danger", compute_oil_fire_danger(p))
		spr.material = mat
		m.surface_layer.add_child(spr)
		m.air_gas_nodes[p] = spr
		if not m.explored_tiles.is_empty():
			spr.visible = m.explored_tiles.has(p)
			spr.modulate = Color.WHITE if m.visible_tiles.has(p) else Color(0.38, 0.43, 0.56, 1.0)
	if cur_s == "BURNING" or lit_braz:
		detonate_explosive_gas(p, 12)

func clear_air_gas(p: Vector2i) -> void:
	m.air_gases.erase(p)
	if m.air_gas_nodes.has(p) and is_instance_valid(m.air_gas_nodes[p]):
		m.air_gas_nodes[p].queue_free()
	m.air_gas_nodes.erase(p)

func push_air_gases_in_dir(origin: Vector2i, wdir: Vector2i, radius: int = 1) -> int:
	var moved: int = 0
	var to_move: Array = []
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var gp: Vector2i = origin + Vector2i(dx, dy)
			if m.air_gases.has(gp):
				to_move.append({"p": gp, "info": m.air_gases[gp].duplicate()})
	for item in to_move:
		clear_air_gas(item["p"])
	for item in to_move:
		var dest: Vector2i = item["p"]
		for _s in range(2):
			var np: Vector2i = dest + wdir
			if m.walls.has(np) or m.chasms.has(np) or (m.doors.has(np) and not bool(m.doors[np].get("open", false))):
				break
			dest = np
		var info: Dictionary = item["info"]
		set_air_gas(dest, str(info.get("kind", "EXPLOSIVE_GAS")), int(info.get("turns", 4)))
		moved += 1
	return moved

func detonate_explosive_gas(start_p: Vector2i, dmg: int = 12, chain_ctx: Dictionary = {}) -> void:
	if not m.air_gases.has(start_p):
		return
	m.begin_sim_batch()
	var ctx: Dictionary = chain_ctx if not chain_ctx.is_empty() else {"_chain": true}
	var cloud: Array[Vector2i] = []
	var visited: Dictionary = {start_p: true}
	var q: Array[Vector2i] = [start_p]
	var head: int = 0
	while head < q.size():
		var cur: Vector2i = q[head]
		head += 1
		cloud.append(cur)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var np: Vector2i = cur + d
			if m.doors.has(np) and not bool(m.doors[np].get("open", false)):
				continue
			if m.air_gases.has(np) and not visited.has(np):
				visited[np] = true
				q.append(np)
	var cx: float = 0.0
	var cy: float = 0.0
	for gp in cloud:
		clear_air_gas(gp)
		cx += float(gp.x)
		cy += float(gp.y)
	var centroid := Vector2i(int(round(cx / maxf(1.0, float(cloud.size())))), int(round(cy / maxf(1.0, float(cloud.size())))))

	m.combo.register_link("THERMOBARIC GAS BLAST")
	if m.sfx != null:
		m.sfx.play_cue("gas_implode", m._grid_to_world(centroid), {"spatial": true, "force": true, "elev_delta": _elev_delta_from_player(centroid)})
	m.shake_strength = maxf(m.shake_strength, 5.6 if m.depth == 1 else 7.2)
	if m.diorama_3d != null and m.diorama_3d.active:
		var gas_r: int = clampi(int(round(sqrt(float(cloud.size())))), 1, 3)
		m.diorama_3d.spawn_explosion_3d(centroid, gas_r, "THERMOBARIC_GAS")
	else:
		m._spawn_shockwave(centroid, 165.0, Color(1.0, 0.72, 0.28, 0.45), 0.017)
	m._spawn_popup(centroid, "💥 THERMOBARIC BLAST!", Color("#fde047"))
	m._log("💥 Methane cloud detonated (%d tiles) — followed by a Vacuum Pull!" % cloud.size())

	var hit_ids: Dictionary = {}
	var hit_walls_gas: Dictionary = {}
	var hit_doors_gas: Dictionary = {}
	var oil_ignites: Array[Vector2i] = []
	for gp in cloud:
		m._spawn_scorch_scar(gp, 0.90)
		m._spawn_hit_sparks(gp, Color("#fb923c"), 6)
		_notify_wow_fire(gp)
		if m.wooden_bridges.has(gp):
			m.arch.damage_or_collapse_bridge(gp, "EXPLOSION", true)
		var ch_g: Dictionary = m.arch.find_chandelier_at_winch(gp)
		if not ch_g.is_empty():
			m.arch.drop_chandelier(ch_g, "GAS_BLAST")
		if str(m.surfaces.get(gp, "")) == "OIL" or m.oil_slick.has(gp) or m.oil_film.has(gp):
			oil_ignites.append(gp)
		for wd in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var wp: Vector2i = gp + wd
			if m.walls.has(wp):
				if hit_walls_gas.has(wp):
					continue
				hit_walls_gas[wp] = true
				if str(m.walls.get(wp, "")) == "CRACKED_WALL":
					m._breach_cracked_wall(wp)
				else:
					if m.wall_hazards.has(wp) and not bool(m.wall_hazards[wp].get("ruptured", false)):
						m._rupture_wall_hazard(wp)
					if m.destruct != null:
						m.destruct.damage_wall_at(wp, maxi(12, dmg), "EXPLOSION", wd)
			elif m.doors.has(wp) and m.destruct != null:
				if hit_doors_gas.has(wp):
					continue
				hit_doors_gas[wp] = true
				m.destruct.damage_door_at(wp, maxi(12, dmg), "EXPLOSION", wd)
		if m.destruct != null:
			m.destruct.damage_clutter_at(gp, maxi(12, dmg), "EXPLOSION")
		var v: Dictionary = m._get_entity_at(gp)
		if not v.is_empty():
			var v_id_g: Variant = v.get("id", gp)
			if not hit_ids.has(v_id_g):
				hit_ids[v_id_g] = true
				var vk_g: String = str(v.get("kind", ""))
				if vk_g == "PLAYER":
					if not bool(ctx.get("player_hit", false)):
						ctx["player_hit"] = true
						var g_pdmg: int = maxi(4, int(round(float(dmg) * 0.45))) if m.depth == 1 else maxi(5, int(round(float(dmg) * 0.58)))
						m._damage_player_hazard(g_pdmg, Color("#ef4444"), "💥 GAS BLAST -%d!", false, bool(m.realtime_mode))
				elif vk_g == "MONSTER":
					m._damage_entity(v, dmg, Color("#fde047"), "💥 GAS -%d" % dmg)
				elif str(v.get("prop_kind", "")) == "OIL_CASK":
					detonate_oil_cask(v, 1, 14, 0, ctx)
				elif str(v.get("prop_kind", "")) == "CRUMBLING_PILLAR":
					m._collapse_pillar(v, Vector2i(0, 1))
				elif vk_g == "PROP" and m.destruct != null:
					m.destruct.damage_prop(v, dmg, "EXPLOSION")

	for op in oil_ignites:
		if str(m.surfaces.get(op, "")) == "OIL" or m.oil_slick.has(op) or m.oil_film.has(op):
			ignite_connected_oil(op, dmg, ctx)

	if m.realtime_mode and m.realtime != null:
		m.realtime.apply_blast_wave_3d(centroid, 3.2, 390.0, ctx, false)

	# 1-Beat Inward Vacuum Pull: yanks surviving monsters & loose props 1 tile toward blast centroid!
	var pulled_any: bool = false
	for e in m.entities.duplicate():
		if int(e.get("hp", 0)) <= 0 or m._is_immovable(e):
			continue
		if not (e.get("kind") in ["MONSTER", "PROP"]):
			continue
		var ep: Vector2i = e["pos"]
		var cdist: int = maxi(absi(ep.x - centroid.x), absi(ep.y - centroid.y))
		if cdist >= 1 and cdist <= 3:
			var pdir := Vector2i(signi(centroid.x - ep.x), signi(centroid.y - ep.y))
			if pdir == Vector2i.ZERO:
				continue
			var pull_to: Vector2i = ep + pdir
			if m.walls.has(pull_to) or (m.doors.has(pull_to) and not bool(m.doors[pull_to].get("open", false))):
				continue
			if m.chasms.has(pull_to):
				e["pos"] = pull_to
				m._tween_entity_pos(e, m._get_elev(ep), 0)
				m.combo.register_link("VACUUM CHASM PULL")
				m._damage_entity(e, 999, Color("#c084fc"), "🌀 VACUUM CHASM!")
				pulled_any = true
			elif m._get_entity_at(pull_to).is_empty() and m._get_elev(pull_to) <= m._get_elev(ep):
				var old_pe: int = m._get_elev(ep)
				e["pos"] = pull_to
				m._tween_entity_pos(e, old_pe, m._get_elev(pull_to))
				m._spawn_popup(pull_to, "🌀 VACUUM PULL!", Color("#c084fc"))
				m._check_trap_trigger(pull_to, e)
				pulled_any = true
	if pulled_any:
		m.combo.register_link("VACUUM IMPLOSION")
	m.end_sim_batch()

func apply_brittle(ent: Dictionary, turns: int = 2) -> void:
	if ent.is_empty() or int(ent.get("hp", 0)) <= 0:
		return
	var was_brittle: bool = int(ent.get("brittle_turns", 0)) > 0
	ent["brittle_turns"] = maxi(turns, int(ent.get("brittle_turns", 0)))
	if ent.get("sprite") != null and is_instance_valid(ent["sprite"]):
		(ent["sprite"] as Sprite2D).modulate = Color(0.62, 0.92, 1.35, 1.0)
	if not was_brittle and m.sfx != null:
		m.sfx.play_at("ice", m._grid_to_world(ent["pos"]), -6.0)
	m._spawn_popup(ent["pos"], "❄ BRITTLE (2×)!", Color("#67e8f9"))

func apply_acid_corrosion(p: Vector2i, ent: Dictionary) -> void:
	if ent.is_empty() or int(ent.get("hp", 0)) <= 0:
		return
	var cur_arm: int = int(ent.get("armor", 0))
	if cur_arm > 0:
		var melted: int = mini(2, cur_arm)
		ent["armor"] = cur_arm - melted
		m.combo.register_link("ACID ARMOR MELT")
		m._spawn_popup(p, "🧪 ARMOR -%d (%d)" % [melted, int(ent["armor"])], Color("#a3e635"))
	m._damage_entity(ent, 3, Color("#84cc16"), "🧪 ACID -3")

func splash_basin_liquid(center: Vector2i) -> int:
	var kind: String = str(m.surfaces.get(center, ""))
	if not (kind in ["WET", "OIL", "ACID"]):
		return 0
	var cur_v: int = int(m.liquid_volume.get(center, 1))
	if cur_v < 2:
		return 0
	var ce: int = m._get_elev(center)
	var splashed: int = 0
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if cur_v <= 1:
			break
		var np: Vector2i = center + d
		if m.walls.has(np) or m.chasms.has(np) or (m.doors.has(np) and not bool(m.doors[np].get("open", false))):
			continue
		if m._get_elev(np) > ce:
			continue
		var ns: String = str(m.surfaces.get(np, ""))
		if ns != "" and ns != kind and ns != "SMOKE" and ns != "STEAM":
			continue
		cur_v -= 1
		m.liquid_volume[center] = cur_v
		m.surfaces[np] = kind
		m.liquid_volume[np] = int(m.liquid_volume.get(np, 0)) + 1
		wake_dormant_fluid(np)
		set_surface(np, kind)
		refresh_surface_neighbors(np)
		splashed += 1
	if splashed > 0:
		sync_surface_visual(center)
		refresh_surface_neighbors(center)
		m.combo.register_link("BASIN SPLASH WAVE")
		m._spawn_popup(center, "💦 SPLASH WAVE!", Color("#38bdf8") if kind == "WET" else Color("#a3e635"))
	return splashed
