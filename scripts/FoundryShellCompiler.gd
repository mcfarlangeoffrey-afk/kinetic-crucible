class_name FoundryShellCompiler
extends RefCounted

## Campaign 4 ("Forge of the Titan") — Non-Voxel 45-Degree Chamfer, 3-Tier Volcanic Basalt Cliff,
## Isolated Cathedral Column & Sub-Floor Grate / Trough / Deck Curb Geometry Compiler.
## Pure static companion helper (zero preload of Main.gd or Diorama3DBuilder.gd).
## Tuned for < 1.5 ms 16x16 chunk rebuilds (zero String/Dictionary allocations in hot loops,
## inlined vertex emission) and 100% watertight vertex-grid-locked cliff welding across chunks.

const TILE_3D: float = 2.0
const ELEV_STEP_Y: float = 1.15
const WALL_H: float = 3.15
const CHASM_DEPTH: float = -11.5

const WALL_CHAMFER: float = 0.46
const CLIFF_CHAMFER: float = 0.42
const SUBFLOOR_PIT_DEPTH: float = 0.42
const CHANNEL_RECESS_DEPTH: float = 0.20
const CHANNEL_TROUGH_SINK_Y: float = 0.14
const IRON_DECK_RISE: float = 0.036
const TRIM_CHAMFER_SCALE_X: float = 0.62
const CATHEDRAL_COLUMN_BASE_H: float = 3.18

# Zero-allocation corner bitmask flags:
#   NW = (-1, -1), NE = (+1, -1), SE = (+1, +1), SW = (-1, +1)
const CHAMFER_NONE: int = 0
const CHAMFER_NW: int = 1
const CHAMFER_NE: int = 2
const CHAMFER_SE: int = 4
const CHAMFER_SW: int = 8

const TAN_UP := Plane(1.0, 0.0, 0.0, -1.0)
const TAN_DOWN := Plane(1.0, 0.0, 0.0, 1.0)
const TAN_WALL_S := Plane(1.0, 0.0, 0.0, -1.0)
const TAN_WALL_N := Plane(1.0, 0.0, 0.0, 1.0)
const TAN_WALL_E := Plane(0.0, 0.0, 1.0, 1.0)
const TAN_WALL_W := Plane(0.0, 0.0, 1.0, -1.0)
const N_S := Vector3(0.0, 0.0, 1.0)
const N_N := Vector3(0.0, 0.0, -1.0)
const N_E := Vector3(1.0, 0.0, 0.0)
const N_W := Vector3(-1.0, 0.0, 0.0)

# Pre-biased (~0.023 deg toward Z) unit normals & exact orthogonal tangents for 45-deg vertical bevels.
# Ensures abs(n.z) > abs(n.x) deterministically on every GPU fragment so world-triplanar UVs
# (vec2(world.x, -world.y) * uv_scale) never flicker along an.x == an.z and weld C^0 onto N/S walls!
const _BEV_NX: float = 0.70682518
const _BEV_NZ: float = 0.70738827


static func elev_to_y(elev: int) -> float:
	if elev <= 0:
		return 0.0
	return float(clampi(elev, 0, 4)) * ELEV_STEP_Y


static func corner_bit(sx: int, sz: int) -> int:
	if sz < 0:
		return CHAMFER_NW if sx < 0 else CHAMFER_NE
	return CHAMFER_SW if sx < 0 else CHAMFER_SE


static func has_corner_chamfer(mask: int, sx: int, sz: int) -> bool:
	return (mask & corner_bit(sx, sz)) != 0


static func _is_solid_std_wall(walls_d: Dictionary, p: Vector2i) -> bool:
	var wk: Variant = walls_d.get(p)
	if wk == null:
		return false
	return wk != "CRACKED_WALL" and wk != "PORTCULLIS" and wk != "PORTCULLIS_GATE"


static func _calc_tangent(
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	nrm: Vector3
) -> Plane:
	var e1: Vector3 = p1 - p0
	var e2: Vector3 = p2 - p0
	var du1: float = uv1.x - uv0.x
	var dv1: float = uv1.y - uv0.y
	var du2: float = uv2.x - uv0.x
	var dv2: float = uv2.y - uv0.y
	var det: float = du1 * dv2 - du2 * dv1
	var t: Vector3
	var b: Vector3
	if absf(det) > 0.000001:
		var inv_d: float = 1.0 / det
		t = (e1 * dv2 - e2 * dv1) * inv_d
		b = (e2 * du1 - e1 * du2) * inv_d
	else:
		t = e1
		b = e2
	t = t - nrm * nrm.dot(t)
	if t.length_squared() < 0.000001:
		t = Vector3(1.0, 0.0, 0.0) if absf(nrm.y) > 0.9 else Vector3(0.0, 1.0, 0.0).cross(nrm)
	t = t.normalized()
	var sgn: float = 1.0 if nrm.cross(t).dot(b) >= 0.0 else -1.0
	return Plane(t.x, t.y, t.z, sgn)


static func _emit_tri_world_vc(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	outward_hint: Vector3,
	c0: Color,
	c1: Color,
	c2: Color,
	uv_scale: float
) -> void:
	var raw_n: Vector3 = (p2 - p0).cross(p1 - p0)
	var len2: float = raw_n.length_squared()
	if len2 < 1.0e-10:
		return
	if raw_n.dot(outward_hint) < 0.0:
		var tp: Vector3 = p1; p1 = p2; p2 = tp
		var tc: Color = c1; c1 = c2; c2 = tc
		raw_n = -raw_n
	var nrm: Vector3 = raw_n / sqrt(len2)
	var ax: float = absf(nrm.x)
	var ay: float = absf(nrm.y)
	var az: float = absf(nrm.z)
	if ay < maxf(ax, az) and absf(ax - az) < 0.0025:
		nrm = Vector3(nrm.x, nrm.y, nrm.z + (0.003 if nrm.z >= 0.0 else -0.003)).normalized()
		ax = absf(nrm.x)
		ay = absf(nrm.y)
		az = absf(nrm.z)
	var uv0: Vector2
	var uv1: Vector2
	var uv2: Vector2
	var t_raw: Vector3
	var b_raw: Vector3
	if ay >= ax and ay >= az:
		uv0 = Vector2(p0.x, p0.z) * uv_scale
		uv1 = Vector2(p1.x, p1.z) * uv_scale
		uv2 = Vector2(p2.x, p2.z) * uv_scale
		t_raw = Vector3(1.0, 0.0, 0.0)
		b_raw = Vector3(0.0, 0.0, 1.0)
	elif ax >= az:
		uv0 = Vector2(p0.z, -p0.y) * uv_scale
		uv1 = Vector2(p1.z, -p1.y) * uv_scale
		uv2 = Vector2(p2.z, -p2.y) * uv_scale
		t_raw = Vector3(0.0, 0.0, 1.0)
		b_raw = Vector3(0.0, -1.0, 0.0)
	else:
		uv0 = Vector2(p0.x, -p0.y) * uv_scale
		uv1 = Vector2(p1.x, -p1.y) * uv_scale
		uv2 = Vector2(p2.x, -p2.y) * uv_scale
		t_raw = Vector3(1.0, 0.0, 0.0)
		b_raw = Vector3(0.0, -1.0, 0.0)
	# Project world +U axis onto the triangle tangent plane (closed-form, 0 matrix determinants!)
	var t_vec: Vector3 = (t_raw - nrm * nrm.dot(t_raw)).normalized()
	var sgn: float = 1.0 if nrm.cross(t_vec).dot(b_raw) >= 0.0 else -1.0
	st.set_normal(nrm)
	st.set_tangent(Plane(t_vec.x, t_vec.y, t_vec.z, sgn))
	st.set_color(c0); st.set_uv(uv0); st.add_vertex(p0)
	st.set_color(c1); st.set_uv(uv1); st.add_vertex(p1)
	st.set_color(c2); st.set_uv(uv2); st.add_vertex(p2)


static func _emit_quad_world_vc(
	st: SurfaceTool,
	p_tl: Vector3,
	p_tr: Vector3,
	p_br: Vector3,
	p_bl: Vector3,
	outward_hint: Vector3,
	c_tl: Color,
	c_tr: Color,
	c_br: Color,
	c_bl: Color,
	uv_scale: float
) -> void:
	_emit_tri_world_vc(st, p_tl, p_tr, p_br, outward_hint, c_tl, c_tr, c_br, uv_scale)
	_emit_tri_world_vc(st, p_tl, p_br, p_bl, outward_hint, c_tl, c_br, c_bl, uv_scale)


static func _emit_wall_face_ortho(
	st: SurfaceTool,
	p_tl: Vector3,
	p_tr: Vector3,
	p_br: Vector3,
	p_bl: Vector3,
	nrm: Vector3,
	col: Color,
	uv_scale: float = 0.22
) -> void:
	var is_z: bool = absf(nrm.z) > 0.5
	var u0: float = (p_tl.x if is_z else p_tl.z) * uv_scale
	var u1: float = (p_tr.x if is_z else p_tr.z) * uv_scale
	var v0: float = -p_tl.y * uv_scale
	var v1: float = -p_bl.y * uv_scale
	var bot_col := Color(col.r * 0.70, col.g * 0.72, col.b * 0.78, col.a)
	var tan_w: Plane = (TAN_WALL_S if nrm.z > 0.0 else TAN_WALL_N) if is_z else (TAN_WALL_E if nrm.x > 0.0 else TAN_WALL_W)
	st.set_normal(nrm)
	st.set_tangent(tan_w)
	st.set_color(col)
	st.set_uv(Vector2(u0, v0)); st.add_vertex(p_tl)
	st.set_uv(Vector2(u1, v0)); st.add_vertex(p_tr)
	st.set_color(bot_col)
	st.set_uv(Vector2(u1, v1)); st.add_vertex(p_br)
	st.set_uv(Vector2(u1, v1)); st.add_vertex(p_br)
	st.set_uv(Vector2(u0, v1)); st.add_vertex(p_bl)
	st.set_color(col)
	st.set_uv(Vector2(u0, v0)); st.add_vertex(p_tl)


static func _emit_wall_face_diag45(
	st: SurfaceTool,
	p_tl: Vector3,
	p_tr: Vector3,
	p_br: Vector3,
	p_bl: Vector3,
	sx: int,
	sz: int,
	col: Color,
	uv_scale: float = 0.22
) -> void:
	var nrm := Vector3(float(sx) * _BEV_NX, 0.0, float(sz) * _BEV_NZ)
	var tan_d := Plane(_BEV_NZ, 0.0, -float(sx * sz) * _BEV_NX, -float(sz))
	var u0: float = p_tl.x * uv_scale
	var u1: float = p_tr.x * uv_scale
	var v0: float = -p_tl.y * uv_scale
	var v1: float = -p_bl.y * uv_scale
	var bot_col := Color(col.r * 0.70, col.g * 0.72, col.b * 0.78, col.a)
	st.set_normal(nrm)
	st.set_tangent(tan_d)
	st.set_color(col)
	st.set_uv(Vector2(u0, v0)); st.add_vertex(p_tl)
	st.set_uv(Vector2(u1, v0)); st.add_vertex(p_tr)
	st.set_color(bot_col)
	st.set_uv(Vector2(u1, v1)); st.add_vertex(p_br)
	st.set_uv(Vector2(u1, v1)); st.add_vertex(p_br)
	st.set_uv(Vector2(u0, v1)); st.add_vertex(p_bl)
	st.set_color(col)
	st.set_uv(Vector2(u0, v0)); st.add_vertex(p_tl)


# ==============================================================================
# 1. Isolated 1x1 Interior Forge Column Detection & Grounded Pedestal Foundation
# ==============================================================================

## Detects 1x1 interior Ch. V+ SOLID_STONE column tiles (open_face_count >= 3, not is_outer_collar,
## no wall_hazards, no lm_wall_set, no cardinal doors/gates/cracked-walls, and zero chasm drop faces
## so interior pillars swap cleanly to foundry_cathedral_column.glb without floating over chasms).
static func is_isolated_column_tile(
	p: Vector2i,
	map_w: int,
	map_h: int,
	is_foundry_chap: bool,
	is_outer_collar: bool,
	walls_d: Dictionary,
	chasms_d: Dictionary,
	doors_d: Dictionary,
	wall_hazards: Dictionary,
	lm_wall_set: Dictionary,
	dynamic_void_set: Dictionary = {}
) -> bool:
	if not is_foundry_chap or is_outer_collar:
		return false
	var x: int = p.x
	var y: int = p.y
	if x <= 0 or y <= 0 or x + 1 >= map_w or y + 1 >= map_h:
		return false

	# Ultra-fast neighbor reject: >= 2 cardinal wall neighbors means open_faces <= 2 (rejects 95%+ of walls in 2-3 .has() calls!)
	var np_s := Vector2i(x, y + 1)
	var np_n := Vector2i(x, y - 1)
	var has_ws: bool = walls_d.has(np_s)
	var has_wn: bool = walls_d.has(np_n)
	if has_ws and has_wn:
		return false
	var wall_nb: int = 1 if (has_ws or has_wn) else 0
	var np_e := Vector2i(x + 1, y)
	var has_we: bool = walls_d.has(np_e)
	if has_we:
		if wall_nb != 0:
			return false
		wall_nb = 1
	var np_w := Vector2i(x - 1, y)
	var has_ww: bool = walls_d.has(np_w)
	if has_ww and wall_nb != 0:
		return false

	if walls_d.get(p) != "SOLID_STONE":
		return false
	if wall_hazards.has(p) or lm_wall_set.has(p):
		return false

	var has_dyn: bool = not dynamic_void_set.is_empty()
	if has_ws:
		var ws: Variant = walls_d.get(np_s)
		if ws == "CRACKED_WALL" or ws == "PORTCULLIS" or ws == "PORTCULLIS_GATE":
			return false
	elif doors_d.has(np_s) or chasms_d.has(np_s) or (has_dyn and dynamic_void_set.has(np_s)):
		return false

	if has_wn:
		var wn: Variant = walls_d.get(np_n)
		if wn == "CRACKED_WALL" or wn == "PORTCULLIS" or wn == "PORTCULLIS_GATE":
			return false
	elif doors_d.has(np_n) or chasms_d.has(np_n) or (has_dyn and dynamic_void_set.has(np_n)):
		return false

	if has_we:
		var we: Variant = walls_d.get(np_e)
		if we == "CRACKED_WALL" or we == "PORTCULLIS" or we == "PORTCULLIS_GATE":
			return false
	elif doors_d.has(np_e) or chasms_d.has(np_e) or (has_dyn and dynamic_void_set.has(np_e)):
		return false

	if has_ww:
		var ww: Variant = walls_d.get(np_w)
		if ww == "CRACKED_WALL" or ww == "PORTCULLIS" or ww == "PORTCULLIS_GATE":
			return false
	elif doors_d.has(np_w) or chasms_d.has(np_w) or (has_dyn and dynamic_void_set.has(np_w)):
		return false

	return true


## Precomputes the sparse set of isolated 1x1 interior SOLID_STONE column tiles (`{Vector2i: true}`)
## once per dungeon build (~0.04 ms for 50x32) so chunk rebuilds do O(1) `.has(p)` lookups.
static func collect_isolated_column_set(
	map_w: int,
	map_h: int,
	is_foundry_chap: bool,
	wall_top_y_map: Dictionary,
	walls_d: Dictionary,
	chasms_d: Dictionary,
	doors_d: Dictionary,
	wall_hazards: Dictionary,
	lm_wall_set: Dictionary,
	dynamic_void_set: Dictionary = {}
) -> Dictionary:
	var out: Dictionary = {}
	if not is_foundry_chap:
		return out
	for wp_v in wall_top_y_map.keys():
		var wp: Vector2i = wp_v as Vector2i
		var wht: Vector3 = wall_top_y_map[wp] as Vector3
		if wht.z < 0.5 and is_isolated_column_tile(wp, map_w, map_h, true, false, walls_d, chasms_d, doors_d, wall_hazards, lm_wall_set, dynamic_void_set):
			out[wp] = true
	return out


static func _min_open_neighbor_floor_y(
	p: Vector2i,
	map_w: int,
	map_h: int,
	fallback_y: float,
	walls_d: Dictionary,
	elev_d: Dictionary
) -> float:
	var min_fy: float = fallback_y
	var has_open: bool = false
	if p.y + 1 < map_h and not walls_d.has(Vector2i(p.x, p.y + 1)):
		var ys: float = elev_to_y(int(elev_d.get(Vector2i(p.x, p.y + 1), 1)))
		min_fy = ys if not has_open else minf(min_fy, ys)
		has_open = true
	if p.y - 1 >= 0 and not walls_d.has(Vector2i(p.x, p.y - 1)):
		var yn: float = elev_to_y(int(elev_d.get(Vector2i(p.x, p.y - 1), 1)))
		min_fy = yn if not has_open else minf(min_fy, yn)
		has_open = true
	if p.x + 1 < map_w and not walls_d.has(Vector2i(p.x + 1, p.y)):
		var ye: float = elev_to_y(int(elev_d.get(Vector2i(p.x + 1, p.y), 1)))
		min_fy = ye if not has_open else minf(min_fy, ye)
		has_open = true
	if p.x - 1 >= 0 and not walls_d.has(Vector2i(p.x - 1, p.y)):
		var yw: float = elev_to_y(int(elev_d.get(Vector2i(p.x - 1, p.y), 1)))
		min_fy = yw if not has_open else minf(min_fy, yw)
		has_open = true
	return min_fy


## Seals the 2.0m x 2.0m floor beneath an octagonal (1.88m) isolated cathedral column tile and emits
## any step-retaining masonry cheeks when the column straddles two floor elevations (e.g. Nave back pillars).
## Returns Vector2(col_base_y, col_scale_y) for placing foundry_cathedral_column.glb at (cx, col_base_y, cz).
static func emit_isolated_column_foundation(
	st_cliffs: SurfaceTool,
	p: Vector2i,
	map_w: int,
	map_h: int,
	x0: float,
	x1: float,
	z0: float,
	z1: float,
	base_y: float,
	wall_top_y: float,
	walls_d: Dictionary,
	elev_d: Dictionary
) -> Vector2:
	var min_fy: float = base_y
	var has_open: bool = false
	var y_s: float = -9999.0
	var y_n: float = -9999.0
	var y_e: float = -9999.0
	var y_w: float = -9999.0

	if p.y + 1 < map_h:
		var np_s := Vector2i(p.x, p.y + 1)
		if not walls_d.has(np_s):
			y_s = elev_to_y(int(elev_d.get(np_s, 1)))
			min_fy = y_s if not has_open else minf(min_fy, y_s)
			has_open = true
	if p.y - 1 >= 0:
		var np_n := Vector2i(p.x, p.y - 1)
		if not walls_d.has(np_n):
			y_n = elev_to_y(int(elev_d.get(np_n, 1)))
			min_fy = y_n if not has_open else minf(min_fy, y_n)
			has_open = true
	if p.x + 1 < map_w:
		var np_e := Vector2i(p.x + 1, p.y)
		if not walls_d.has(np_e):
			y_e = elev_to_y(int(elev_d.get(np_e, 1)))
			min_fy = y_e if not has_open else minf(min_fy, y_e)
			has_open = true
	if p.x - 1 >= 0:
		var np_w := Vector2i(p.x - 1, p.y)
		if not walls_d.has(np_w):
			y_w = elev_to_y(int(elev_d.get(np_w, 1)))
			min_fy = y_w if not has_open else minf(min_fy, y_w)
			has_open = true

	if st_cliffs != null:
		var pad_col := Color(0.56, 0.57, 0.63, 1.0)
		st_cliffs.set_normal(Vector3.UP)
		st_cliffs.set_tangent(TAN_UP)
		st_cliffs.set_color(pad_col)
		st_cliffs.set_uv(Vector2(x0, z0) * 0.165); st_cliffs.add_vertex(Vector3(x0, min_fy, z0))
		st_cliffs.set_uv(Vector2(x1, z0) * 0.165); st_cliffs.add_vertex(Vector3(x1, min_fy, z0))
		st_cliffs.set_uv(Vector2(x1, z1) * 0.165); st_cliffs.add_vertex(Vector3(x1, min_fy, z1))
		st_cliffs.set_uv(Vector2(x0, z0) * 0.165); st_cliffs.add_vertex(Vector3(x0, min_fy, z0))
		st_cliffs.set_uv(Vector2(x1, z1) * 0.165); st_cliffs.add_vertex(Vector3(x1, min_fy, z1))
		st_cliffs.set_uv(Vector2(x0, z1) * 0.165); st_cliffs.add_vertex(Vector3(x0, min_fy, z1))

		var step_col := Color(0.88, 0.90, 0.96, 1.0)
		if y_n > min_fy + 0.05:
			_emit_wall_face_ortho(st_cliffs, Vector3(x0, y_n, z0), Vector3(x1, y_n, z0), Vector3(x1, min_fy, z0), Vector3(x0, min_fy, z0), N_S, step_col, 0.24)
		if y_s > min_fy + 0.05:
			_emit_wall_face_ortho(st_cliffs, Vector3(x1, y_s, z1), Vector3(x0, y_s, z1), Vector3(x0, min_fy, z1), Vector3(x1, min_fy, z1), N_N, step_col * 0.88, 0.24)
		if y_w > min_fy + 0.05:
			_emit_wall_face_ortho(st_cliffs, Vector3(x0, y_w, z1), Vector3(x0, y_w, z0), Vector3(x0, min_fy, z0), Vector3(x0, min_fy, z1), N_E, step_col * 0.92, 0.24)
		if y_e > min_fy + 0.05:
			_emit_wall_face_ortho(st_cliffs, Vector3(x1, y_e, z0), Vector3(x1, y_e, z1), Vector3(x1, min_fy, z1), Vector3(x1, min_fy, z0), N_W, step_col * 0.92, 0.24)

	var sc_y: float = clampf((wall_top_y - min_fy) / CATHEDRAL_COLUMN_BASE_H, 0.55, 2.25)
	return Vector2(min_fy, sc_y)


# ==============================================================================
# 2. 45-Degree Convex SOLID_STONE Wall Corner Chamfering (0.46 m)
# ==============================================================================

## Computes the 4-bit convex wall corner chamfer mask (CHAMFER_NW | NE | SE | SW) for tile p.
## Returns 0 when not is_foundry_chap, not SOLID_STONE, or blocked by wall_hazards / lm_wall_set.
static func get_wall_corner_chamfers(
	p: Vector2i,
	map_w: int,
	map_h: int,
	is_foundry_chap: bool,
	walls_d: Dictionary,
	doors_d: Dictionary,
	wall_hazards: Dictionary,
	lm_wall_set: Dictionary
) -> int:
	if not is_foundry_chap:
		return CHAMFER_NONE
	var x: int = p.x
	var y: int = p.y
	var np_w := Vector2i(x - 1, y)
	var np_e := Vector2i(x + 1, y)
	var open_w: bool = (x <= 0) or not walls_d.has(np_w)
	var open_e: bool = (x + 1 >= map_w) or not walls_d.has(np_e)
	if not open_w and not open_e:
		return CHAMFER_NONE
	var np_n := Vector2i(x, y - 1)
	var np_s := Vector2i(x, y + 1)
	var open_n: bool = (y <= 0) or not walls_d.has(np_n)
	var open_s: bool = (y + 1 >= map_h) or not walls_d.has(np_s)
	if not open_n and not open_s:
		return CHAMFER_NONE

	if walls_d.get(p) != "SOLID_STONE" or wall_hazards.has(p) or lm_wall_set.has(p):
		return CHAMFER_NONE
	if open_w and x > 0 and doors_d.has(np_w):
		open_w = false
	if open_e and (x + 1 < map_w) and doors_d.has(np_e):
		open_e = false
	if not open_w and not open_e:
		return CHAMFER_NONE
	if open_n and y > 0 and doors_d.has(np_n):
		open_n = false
	if open_s and (y + 1 < map_h) and doors_d.has(np_s):
		open_s = false

	var mask: int = CHAMFER_NONE
	if open_w:
		if open_n: mask |= CHAMFER_NW
		if open_s: mask |= CHAMFER_SW
	if open_e:
		if open_n: mask |= CHAMFER_NE
		if open_s: mask |= CHAMFER_SE
	return mask


## Returns Vector2(world_tangent_offset, scale_x) for trimming WallPlinths*MM3D, FoundryWallCoping*MM3D,
## and parapet strips on face_dir so they never poke past 45-degree beveled corners.
static func get_wall_face_trim_hint(chamfer_mask: int, face_dir: Vector2i) -> Vector2:
	if chamfer_mask == CHAMFER_NONE:
		return Vector2(0.0, 1.0)
	var c_neg: bool = false
	var c_pos: bool = false
	if face_dir.y > 0:
		c_neg = (chamfer_mask & CHAMFER_SW) != 0
		c_pos = (chamfer_mask & CHAMFER_SE) != 0
	elif face_dir.y < 0:
		c_neg = (chamfer_mask & CHAMFER_NW) != 0
		c_pos = (chamfer_mask & CHAMFER_NE) != 0
	elif face_dir.x > 0:
		c_neg = (chamfer_mask & CHAMFER_NE) != 0
		c_pos = (chamfer_mask & CHAMFER_SE) != 0
	elif face_dir.x < 0:
		c_neg = (chamfer_mask & CHAMFER_NW) != 0
		c_pos = (chamfer_mask & CHAMFER_SW) != 0
	if c_neg and c_pos:
		return Vector2(0.0, 0.50)
	if c_neg:
		return Vector2(WALL_CHAMFER * 0.5, TRIM_CHAMFER_SCALE_X)
	if c_pos:
		return Vector2(-WALL_CHAMFER * 0.5, TRIM_CHAMFER_SCALE_X)
	return Vector2(0.0, 1.0)


static func _emit_wall_corner_ground_seal(
	st_cliffs: SurfaceTool,
	xc: float,
	zc: float,
	sx: int,
	sz: int,
	c: float,
	void_x: bool,
	fy_x: float,
	void_z: bool,
	fy_z: float
) -> bool:
	if st_cliffs == null or (void_x and void_z):
		return false
	var xi: float = xc - float(sx) * c
	var zi: float = zc - float(sz) * c
	var apron_col := Color(0.46, 0.47, 0.52, 1.0)
	var cheek_col := Color(0.86, 0.88, 0.94, 1.0)

	var ay: float = fy_x if (not void_x and (void_z or fy_x <= fy_z + 0.001)) else fy_z
	st_cliffs.set_normal(Vector3.UP)
	st_cliffs.set_tangent(TAN_UP)
	st_cliffs.set_color(apron_col)
	if sx * sz > 0:
		st_cliffs.set_uv(Vector2(xc, zc) * 0.165); st_cliffs.add_vertex(Vector3(xc, ay, zc))
		st_cliffs.set_uv(Vector2(xi, zc) * 0.165); st_cliffs.add_vertex(Vector3(xi, ay, zc))
		st_cliffs.set_uv(Vector2(xc, zi) * 0.165); st_cliffs.add_vertex(Vector3(xc, ay, zi))
	else:
		st_cliffs.set_uv(Vector2(xc, zc) * 0.165); st_cliffs.add_vertex(Vector3(xc, ay, zc))
		st_cliffs.set_uv(Vector2(xc, zi) * 0.165); st_cliffs.add_vertex(Vector3(xc, ay, zi))
		st_cliffs.set_uv(Vector2(xi, zc) * 0.165); st_cliffs.add_vertex(Vector3(xi, ay, zc))

	# Along x = xc (zi .. zc): either drop outward (+sx) into void_x or step inward (-sx) from higher fy_x down to ay
	if void_x and ay > CHASM_DEPTH + 0.02:
		var nx_out: float = float(sx)
		if nx_out * float(sz) < 0.0:
			_emit_wall_face_ortho(st_cliffs, Vector3(xc, ay, zi), Vector3(xc, ay, zc), Vector3(xc, CHASM_DEPTH, zc), Vector3(xc, CHASM_DEPTH, zi), Vector3(nx_out, 0.0, 0.0), cheek_col, 0.24)
		else:
			_emit_wall_face_ortho(st_cliffs, Vector3(xc, ay, zc), Vector3(xc, ay, zi), Vector3(xc, CHASM_DEPTH, zi), Vector3(xc, CHASM_DEPTH, zc), Vector3(nx_out, 0.0, 0.0), cheek_col, 0.24)
	elif not void_x and fy_x > ay + 0.02:
		var nx_in: float = -float(sx)
		if nx_in * float(sz) < 0.0:
			_emit_wall_face_ortho(st_cliffs, Vector3(xc, fy_x, zi), Vector3(xc, fy_x, zc), Vector3(xc, ay, zc), Vector3(xc, ay, zi), Vector3(nx_in, 0.0, 0.0), cheek_col, 0.24)
		else:
			_emit_wall_face_ortho(st_cliffs, Vector3(xc, fy_x, zc), Vector3(xc, fy_x, zi), Vector3(xc, ay, zi), Vector3(xc, ay, zc), Vector3(nx_in, 0.0, 0.0), cheek_col, 0.24)

	# Along z = zc (xi .. xc): either drop outward (+sz) into void_z or step inward (-sz) from higher fy_z down to ay
	if void_z and ay > CHASM_DEPTH + 0.02:
		var nz_out: float = float(sz)
		if nz_out * float(sx) > 0.0:
			_emit_wall_face_ortho(st_cliffs, Vector3(xi, ay, zc), Vector3(xc, ay, zc), Vector3(xc, CHASM_DEPTH, zc), Vector3(xi, CHASM_DEPTH, zc), Vector3(0.0, 0.0, nz_out), cheek_col, 0.24)
		else:
			_emit_wall_face_ortho(st_cliffs, Vector3(xc, ay, zc), Vector3(xi, ay, zc), Vector3(xi, CHASM_DEPTH, zc), Vector3(xc, CHASM_DEPTH, zc), Vector3(0.0, 0.0, nz_out), cheek_col, 0.24)
	elif not void_z and fy_z > ay + 0.02:
		var nz_in: float = -float(sz)
		if nz_in * float(sx) > 0.0:
			_emit_wall_face_ortho(st_cliffs, Vector3(xi, fy_z, zc), Vector3(xc, fy_z, zc), Vector3(xc, ay, zc), Vector3(xi, ay, zc), Vector3(0.0, 0.0, nz_in), cheek_col, 0.24)
		else:
			_emit_wall_face_ortho(st_cliffs, Vector3(xc, fy_z, zc), Vector3(xi, fy_z, zc), Vector3(xi, ay, zc), Vector3(xc, ay, zc), Vector3(0.0, 0.0, nz_in), cheek_col, 0.24)

	return true


static func _adj_is_replaced_column_fast(
	np: Vector2i,
	step_dir: Vector2i,
	map_w: int,
	map_h: int,
	wall_top_y_map: Dictionary,
	walls_d: Dictionary,
	chasms_d: Dictionary,
	doors_d: Dictionary,
	wall_hazards: Dictionary,
	lm_wall_set: Dictionary,
	dynamic_void_set: Dictionary
) -> bool:
	# Ultra-fast 1-lookup reject: since p = np - step_dir is ALREADY a wall, if np + step_dir is ALSO a wall
	# then np has >= 2 wall neighbors and CANNOT have open_faces >= 3! Rejects 96%+ of solid walls immediately!
	var far_p: Vector2i = np + step_dir
	if walls_d.has(far_p):
		return false
	var perp1 := Vector2i(-step_dir.y, step_dir.x)
	if walls_d.has(np + perp1) or walls_d.has(np - perp1):
		return false
	var wht_v: Variant = wall_top_y_map.get(np)
	if wht_v == null or ((wht_v as Vector3).z > 0.5):
		return false
	return is_isolated_column_tile(np, map_w, map_h, true, false, walls_d, chasms_d, doors_d, wall_hazards, lm_wall_set, dynamic_void_set)


## Emits a SOLID_STONE wall tile with 0..4 true 45-degree 0.46m convex corner chamfers.
## Pass `chamfer_mask = -1` during fast chunk rebuilds to auto-compute the chamfer mask only when
## `< 4` neighbors are solid walls (skipping `get_wall_corner_chamfers` on ~75% of wall tiles!).
## Returns Vector3i(open_face_count, 1 if wrote_walls else 0, 1 if wrote_cliffs else 0).
static func emit_chamfered_wall_tile(
	st_walls: SurfaceTool,
	st_wall_caps: SurfaceTool,
	st_cliffs: SurfaceTool,
	p: Vector2i,
	map_w: int,
	map_h: int,
	x0: float,
	x1: float,
	z0: float,
	z1: float,
	wall_top_y: float,
	wall_col: Color,
	cap_col: Color,
	chamfer_mask: int,
	wall_top_y_map: Dictionary,
	walls_d: Dictionary,
	chasms_d: Dictionary,
	elev_d: Dictionary,
	dynamic_void_set: Dictionary = {},
	doors_d: Dictionary = {},
	wall_hazards: Dictionary = {},
	lm_wall_set: Dictionary = {},
	isolated_col_set: Variant = null
) -> Vector3i:
	var x: int = p.x
	var y: int = p.y
	var np_s := Vector2i(x, y + 1)
	var np_n := Vector2i(x, y - 1)
	var np_e := Vector2i(x + 1, y)
	var np_w := Vector2i(x - 1, y)

	var adj_s: Variant = wall_top_y_map.get(np_s)
	var adj_n: Variant = wall_top_y_map.get(np_n)
	var adj_e: Variant = wall_top_y_map.get(np_e)
	var adj_w: Variant = wall_top_y_map.get(np_w)

	var use_col_set: bool = (isolated_col_set is Dictionary)
	var has_any_cols: bool = (not (isolated_col_set as Dictionary).is_empty()) if use_col_set else true

	# Ultra-fast interior/collar 4-solid-wall short-circuit (~75% of all wall tiles!):
	if adj_s != null and adj_n != null and adj_e != null and adj_w != null:
		var any_adj_col: bool = false
		if has_any_cols:
			if use_col_set:
				var cd_f: Dictionary = isolated_col_set as Dictionary
				any_adj_col = cd_f.has(np_s) or cd_f.has(np_n) or cd_f.has(np_e) or cd_f.has(np_w)
			else:
				any_adj_col = (
					(((adj_s as Vector3).z < 0.5) and (y + 2 < map_h) and not walls_d.has(Vector2i(x, y + 2)) and _adj_is_replaced_column_fast(np_s, Vector2i(0, 1), map_w, map_h, wall_top_y_map, walls_d, chasms_d, doors_d, wall_hazards, lm_wall_set, dynamic_void_set))
					or (((adj_n as Vector3).z < 0.5) and (y - 2 >= 0) and not walls_d.has(Vector2i(x, y - 2)) and _adj_is_replaced_column_fast(np_n, Vector2i(0, -1), map_w, map_h, wall_top_y_map, walls_d, chasms_d, doors_d, wall_hazards, lm_wall_set, dynamic_void_set))
					or (((adj_e as Vector3).z < 0.5) and (x + 2 < map_w) and not walls_d.has(Vector2i(x + 2, y)) and _adj_is_replaced_column_fast(np_e, Vector2i(1, 0), map_w, map_h, wall_top_y_map, walls_d, chasms_d, doors_d, wall_hazards, lm_wall_set, dynamic_void_set))
					or (((adj_w as Vector3).z < 0.5) and (x - 2 >= 0) and not walls_d.has(Vector2i(x - 2, y)) and _adj_is_replaced_column_fast(np_w, Vector2i(-1, 0), map_w, map_h, wall_top_y_map, walls_d, chasms_d, doors_d, wall_hazards, lm_wall_set, dynamic_void_set))
				)
		if not any_adj_col:
			var wrote_step: bool = false
			var ats_f: float = (adj_s as Vector3).y
			if ats_f < wall_top_y - 0.02:
				wrote_step = true
				_emit_wall_face_ortho(st_walls, Vector3(x0, wall_top_y, z1), Vector3(x1, wall_top_y, z1), Vector3(x1, ats_f - 0.08, z1), Vector3(x0, ats_f - 0.08, z1), N_S, wall_col * 0.86, 0.22)
			var atn_f: float = (adj_n as Vector3).y
			if atn_f < wall_top_y - 0.02:
				wrote_step = true
				_emit_wall_face_ortho(st_walls, Vector3(x1, wall_top_y, z0), Vector3(x0, wall_top_y, z0), Vector3(x0, atn_f - 0.08, z0), Vector3(x1, atn_f - 0.08, z0), N_N, wall_col * 0.80, 0.22)
			var ate_f: float = (adj_e as Vector3).y
			if ate_f < wall_top_y - 0.02:
				wrote_step = true
				_emit_wall_face_ortho(st_walls, Vector3(x1, wall_top_y, z1), Vector3(x1, wall_top_y, z0), Vector3(x1, ate_f - 0.08, z0), Vector3(x1, ate_f - 0.08, z1), N_E, wall_col * 0.84, 0.22)
			var atw_f: float = (adj_w as Vector3).y
			if atw_f < wall_top_y - 0.02:
				wrote_step = true
				_emit_wall_face_ortho(st_walls, Vector3(x0, wall_top_y, z0), Vector3(x0, wall_top_y, z1), Vector3(x0, atw_f - 0.08, z1), Vector3(x0, atw_f - 0.08, z0), N_W, wall_col * 0.84, 0.22)
			st_wall_caps.set_normal(Vector3.UP)
			st_wall_caps.set_tangent(TAN_UP)
			st_wall_caps.set_color(cap_col)
			var cu0: float = x0 * 0.18; var cu1: float = x1 * 0.18; var cv0: float = z0 * 0.18; var cv1: float = z1 * 0.18
			st_wall_caps.set_uv(Vector2(cu0, cv0)); st_wall_caps.add_vertex(Vector3(x0, wall_top_y, z0))
			st_wall_caps.set_uv(Vector2(cu1, cv0)); st_wall_caps.add_vertex(Vector3(x1, wall_top_y, z0))
			st_wall_caps.set_uv(Vector2(cu1, cv1)); st_wall_caps.add_vertex(Vector3(x1, wall_top_y, z1))
			st_wall_caps.set_uv(Vector2(cu0, cv0)); st_wall_caps.add_vertex(Vector3(x0, wall_top_y, z0))
			st_wall_caps.set_uv(Vector2(cu1, cv1)); st_wall_caps.add_vertex(Vector3(x1, wall_top_y, z1))
			st_wall_caps.set_uv(Vector2(cu0, cv1)); st_wall_caps.add_vertex(Vector3(x0, wall_top_y, z1))
			return Vector3i(0, 1 if wrote_step else 0, 0)

	var has_s_in: bool = (y + 1 < map_h)
	var has_n_in: bool = (y - 1 >= 0)
	var has_e_in: bool = (x + 1 < map_w)
	var has_w_in: bool = (x - 1 >= 0)
	var col_dict: Dictionary = (isolated_col_set as Dictionary) if use_col_set else {}
	var v_top: float = -wall_top_y * 0.22

	if chamfer_mask < 0:
		if (adj_w != null and adj_e != null) or (adj_n != null and adj_s != null):
			chamfer_mask = CHAMFER_NONE
		else:
			chamfer_mask = get_wall_corner_chamfers(p, map_w, map_h, true, walls_d, doors_d, wall_hazards, lm_wall_set)

	var c: float = WALL_CHAMFER
	var c_nw: bool = (chamfer_mask & CHAMFER_NW) != 0
	var c_ne: bool = (chamfer_mask & CHAMFER_NE) != 0
	var c_se: bool = (chamfer_mask & CHAMFER_SE) != 0
	var c_sw: bool = (chamfer_mask & CHAMFER_SW) != 0
	var has_dyn_void: bool = not dynamic_void_set.is_empty()

	var open_faces: int = 0
	var wrote_walls: bool = false
	var wrote_cliffs: bool = false

	# --- South (+Z) ---
	var std_s: bool = (adj_s != null)
	if not std_s and has_s_in:
		var wks: Variant = walls_d.get(np_s)
		std_s = (wks != null and wks != "CRACKED_WALL" and wks != "PORTCULLIS" and wks != "PORTCULLIS_GATE")
	var col_s: bool = false
	if has_any_cols and adj_s != null:
		if use_col_set:
			col_s = col_dict.has(np_s)
		elif ((adj_s as Vector3).z < 0.5) and (y + 2 < map_h) and not walls_d.has(Vector2i(x, y + 2)):
			col_s = _adj_is_replaced_column_fast(np_s, Vector2i(0, 1), map_w, map_h, wall_top_y_map, walls_d, chasms_d, doors_d, wall_hazards, lm_wall_set, dynamic_void_set)
	var solid_s: bool = std_s and not col_s
	var void_s: bool = false
	var fy_s: float = 0.0
	var bot_s: float = CHASM_DEPTH
	var xs0: float = (x0 + c) if c_sw else x0
	var xs1: float = (x1 - c) if c_se else x1
	var emit_s: bool = false
	var s_bot_y: float = CHASM_DEPTH
	var s_col: Color = wall_col
	if solid_s:
		if adj_s != null:
			var at_s: float = (adj_s as Vector3).y
			if at_s < wall_top_y - 0.02:
				emit_s = true; s_bot_y = at_s - 0.08; s_col = wall_col * 0.86
		else:
			emit_s = true; s_bot_y = wall_top_y - WALL_H * 1.45; s_col = wall_col * 0.86
	else:
		if not col_s:
			open_faces += 1
		void_s = (not col_s) and ((not has_s_in) or chasms_d.has(np_s) or (has_dyn_void and dynamic_void_set.has(np_s)))
		fy_s = _min_open_neighbor_floor_y(np_s, map_w, map_h, ELEV_STEP_Y, walls_d, elev_d) if col_s else (CHASM_DEPTH if void_s else elev_to_y(int(elev_d.get(np_s, 1))))
		bot_s = CHASM_DEPTH if void_s else (fy_s - 0.15)
		emit_s = true; s_bot_y = bot_s
	if emit_s:
		wrote_walls = true
		var us0: float = xs0 * 0.22; var us1: float = xs1 * 0.22; var vs1: float = -s_bot_y * 0.22
		var s_bcol := Color(s_col.r * 0.70, s_col.g * 0.72, s_col.b * 0.78, s_col.a)
		st_walls.set_normal(N_S); st_walls.set_tangent(TAN_WALL_S)
		st_walls.set_color(s_col)
		st_walls.set_uv(Vector2(us0, v_top)); st_walls.add_vertex(Vector3(xs0, wall_top_y, z1))
		st_walls.set_uv(Vector2(us1, v_top)); st_walls.add_vertex(Vector3(xs1, wall_top_y, z1))
		st_walls.set_color(s_bcol)
		st_walls.set_uv(Vector2(us1, vs1)); st_walls.add_vertex(Vector3(xs1, s_bot_y, z1))
		st_walls.set_uv(Vector2(us1, vs1)); st_walls.add_vertex(Vector3(xs1, s_bot_y, z1))
		st_walls.set_uv(Vector2(us0, vs1)); st_walls.add_vertex(Vector3(xs0, s_bot_y, z1))
		st_walls.set_color(s_col)
		st_walls.set_uv(Vector2(us0, v_top)); st_walls.add_vertex(Vector3(xs0, wall_top_y, z1))

	# --- North (-Z) ---
	var std_n: bool = (adj_n != null)
	if not std_n and has_n_in:
		var wkn: Variant = walls_d.get(np_n)
		std_n = (wkn != null and wkn != "CRACKED_WALL" and wkn != "PORTCULLIS" and wkn != "PORTCULLIS_GATE")
	var col_n: bool = false
	if has_any_cols and adj_n != null:
		if use_col_set:
			col_n = col_dict.has(np_n)
		elif ((adj_n as Vector3).z < 0.5) and (y - 2 >= 0) and not walls_d.has(Vector2i(x, y - 2)):
			col_n = _adj_is_replaced_column_fast(np_n, Vector2i(0, -1), map_w, map_h, wall_top_y_map, walls_d, chasms_d, doors_d, wall_hazards, lm_wall_set, dynamic_void_set)
	var solid_n: bool = std_n and not col_n
	var void_n: bool = false
	var fy_n: float = 0.0
	var bot_n: float = CHASM_DEPTH
	var xn0: float = (x0 + c) if c_nw else x0
	var xn1: float = (x1 - c) if c_ne else x1
	var emit_n: bool = false
	var n_bot_y: float = CHASM_DEPTH
	var n_col: Color = wall_col * 0.92
	if solid_n:
		if adj_n != null:
			var at_n: float = (adj_n as Vector3).y
			if at_n < wall_top_y - 0.02:
				emit_n = true; n_bot_y = at_n - 0.08; n_col = wall_col * 0.80
		else:
			emit_n = true; n_bot_y = wall_top_y - WALL_H * 1.45; n_col = wall_col * 0.80
	else:
		if not col_n:
			open_faces += 1
		void_n = (not col_n) and ((not has_n_in) or chasms_d.has(np_n) or (has_dyn_void and dynamic_void_set.has(np_n)))
		fy_n = _min_open_neighbor_floor_y(np_n, map_w, map_h, ELEV_STEP_Y, walls_d, elev_d) if col_n else (CHASM_DEPTH if void_n else elev_to_y(int(elev_d.get(np_n, 1))))
		bot_n = CHASM_DEPTH if void_n else (fy_n - 0.15)
		emit_n = true; n_bot_y = bot_n
	if emit_n:
		wrote_walls = true
		var un1: float = xn1 * 0.22; var un0: float = xn0 * 0.22; var vn1: float = -n_bot_y * 0.22
		var n_bcol := Color(n_col.r * 0.70, n_col.g * 0.72, n_col.b * 0.78, n_col.a)
		st_walls.set_normal(N_N); st_walls.set_tangent(TAN_WALL_N)
		st_walls.set_color(n_col)
		st_walls.set_uv(Vector2(un1, v_top)); st_walls.add_vertex(Vector3(xn1, wall_top_y, z0))
		st_walls.set_uv(Vector2(un0, v_top)); st_walls.add_vertex(Vector3(xn0, wall_top_y, z0))
		st_walls.set_color(n_bcol)
		st_walls.set_uv(Vector2(un0, vn1)); st_walls.add_vertex(Vector3(xn0, n_bot_y, z0))
		st_walls.set_uv(Vector2(un0, vn1)); st_walls.add_vertex(Vector3(xn0, n_bot_y, z0))
		st_walls.set_uv(Vector2(un1, vn1)); st_walls.add_vertex(Vector3(xn1, n_bot_y, z0))
		st_walls.set_color(n_col)
		st_walls.set_uv(Vector2(un1, v_top)); st_walls.add_vertex(Vector3(xn1, wall_top_y, z0))

	# --- East (+X) ---
	var std_e: bool = (adj_e != null)
	if not std_e and has_e_in:
		var wke: Variant = walls_d.get(np_e)
		std_e = (wke != null and wke != "CRACKED_WALL" and wke != "PORTCULLIS" and wke != "PORTCULLIS_GATE")
	var col_e: bool = false
	if has_any_cols and adj_e != null:
		if use_col_set:
			col_e = col_dict.has(np_e)
		elif ((adj_e as Vector3).z < 0.5) and (x + 2 < map_w) and not walls_d.has(Vector2i(x + 2, y)):
			col_e = _adj_is_replaced_column_fast(np_e, Vector2i(1, 0), map_w, map_h, wall_top_y_map, walls_d, chasms_d, doors_d, wall_hazards, lm_wall_set, dynamic_void_set)
	var solid_e: bool = std_e and not col_e
	var void_e: bool = false
	var fy_e: float = 0.0
	var bot_e: float = CHASM_DEPTH
	var ze0: float = (z0 + c) if c_ne else z0
	var ze1: float = (z1 - c) if c_se else z1
	var emit_e: bool = false
	var e_bot_y: float = CHASM_DEPTH
	var e_col: Color = wall_col * 0.94
	if solid_e:
		if adj_e != null:
			var at_e: float = (adj_e as Vector3).y
			if at_e < wall_top_y - 0.02:
				emit_e = true; e_bot_y = at_e - 0.08; e_col = wall_col * 0.84
		else:
			emit_e = true; e_bot_y = wall_top_y - WALL_H * 1.45; e_col = wall_col * 0.84
	else:
		if not col_e:
			open_faces += 1
		void_e = (not col_e) and ((not has_e_in) or chasms_d.has(np_e) or (has_dyn_void and dynamic_void_set.has(np_e)))
		fy_e = _min_open_neighbor_floor_y(np_e, map_w, map_h, ELEV_STEP_Y, walls_d, elev_d) if col_e else (CHASM_DEPTH if void_e else elev_to_y(int(elev_d.get(np_e, 1))))
		bot_e = CHASM_DEPTH if void_e else (fy_e - 0.15)
		emit_e = true; e_bot_y = bot_e
	if emit_e:
		wrote_walls = true
		var ue1: float = ze1 * 0.22; var ue0: float = ze0 * 0.22; var ve1: float = -e_bot_y * 0.22
		var e_bcol := Color(e_col.r * 0.70, e_col.g * 0.72, e_col.b * 0.78, e_col.a)
		st_walls.set_normal(N_E); st_walls.set_tangent(TAN_WALL_E)
		st_walls.set_color(e_col)
		st_walls.set_uv(Vector2(ue1, v_top)); st_walls.add_vertex(Vector3(x1, wall_top_y, ze1))
		st_walls.set_uv(Vector2(ue0, v_top)); st_walls.add_vertex(Vector3(x1, wall_top_y, ze0))
		st_walls.set_color(e_bcol)
		st_walls.set_uv(Vector2(ue0, ve1)); st_walls.add_vertex(Vector3(x1, e_bot_y, ze0))
		st_walls.set_uv(Vector2(ue0, ve1)); st_walls.add_vertex(Vector3(x1, e_bot_y, ze0))
		st_walls.set_uv(Vector2(ue1, ve1)); st_walls.add_vertex(Vector3(x1, e_bot_y, ze1))
		st_walls.set_color(e_col)
		st_walls.set_uv(Vector2(ue1, v_top)); st_walls.add_vertex(Vector3(x1, wall_top_y, ze1))

	# --- West (-X) ---
	var std_w: bool = (adj_w != null)
	if not std_w and has_w_in:
		var wkw: Variant = walls_d.get(np_w)
		std_w = (wkw != null and wkw != "CRACKED_WALL" and wkw != "PORTCULLIS" and wkw != "PORTCULLIS_GATE")
	var col_w: bool = false
	if has_any_cols and adj_w != null:
		if use_col_set:
			col_w = col_dict.has(np_w)
		elif ((adj_w as Vector3).z < 0.5) and (x - 2 >= 0) and not walls_d.has(Vector2i(x - 2, y)):
			col_w = _adj_is_replaced_column_fast(np_w, Vector2i(-1, 0), map_w, map_h, wall_top_y_map, walls_d, chasms_d, doors_d, wall_hazards, lm_wall_set, dynamic_void_set)
	var solid_w: bool = std_w and not col_w
	var void_w: bool = false
	var fy_w: float = 0.0
	var bot_w: float = CHASM_DEPTH
	var zw0: float = (z0 + c) if c_nw else z0
	var zw1: float = (z1 - c) if c_sw else z1
	var emit_w: bool = false
	var w_bot_y: float = CHASM_DEPTH
	var w_col: Color = wall_col * 0.94
	if solid_w:
		if adj_w != null:
			var at_w: float = (adj_w as Vector3).y
			if at_w < wall_top_y - 0.02:
				emit_w = true; w_bot_y = at_w - 0.08; w_col = wall_col * 0.84
		else:
			emit_w = true; w_bot_y = wall_top_y - WALL_H * 1.45; w_col = wall_col * 0.84
	else:
		if not col_w:
			open_faces += 1
		void_w = (not col_w) and ((not has_w_in) or chasms_d.has(np_w) or (has_dyn_void and dynamic_void_set.has(np_w)))
		fy_w = _min_open_neighbor_floor_y(np_w, map_w, map_h, ELEV_STEP_Y, walls_d, elev_d) if col_w else (CHASM_DEPTH if void_w else elev_to_y(int(elev_d.get(np_w, 1))))
		bot_w = CHASM_DEPTH if void_w else (fy_w - 0.15)
		emit_w = true; w_bot_y = bot_w
	if emit_w:
		wrote_walls = true
		var uw0: float = zw0 * 0.22; var uw1: float = zw1 * 0.22; var vw1: float = -w_bot_y * 0.22
		var w_bcol := Color(w_col.r * 0.70, w_col.g * 0.72, w_col.b * 0.78, w_col.a)
		st_walls.set_normal(N_W); st_walls.set_tangent(TAN_WALL_W)
		st_walls.set_color(w_col)
		st_walls.set_uv(Vector2(uw0, v_top)); st_walls.add_vertex(Vector3(x0, wall_top_y, zw0))
		st_walls.set_uv(Vector2(uw1, v_top)); st_walls.add_vertex(Vector3(x0, wall_top_y, zw1))
		st_walls.set_color(w_bcol)
		st_walls.set_uv(Vector2(uw1, vw1)); st_walls.add_vertex(Vector3(x0, w_bot_y, zw1))
		st_walls.set_uv(Vector2(uw1, vw1)); st_walls.add_vertex(Vector3(x0, w_bot_y, zw1))
		st_walls.set_uv(Vector2(uw0, vw1)); st_walls.add_vertex(Vector3(x0, w_bot_y, zw0))
		st_walls.set_color(w_col)
		st_walls.set_uv(Vector2(uw0, v_top)); st_walls.add_vertex(Vector3(x0, wall_top_y, zw0))

	# --- 45-Degree Diagonal Bevel Faces & Corner Ground Seals ---
	if chamfer_mask != CHAMFER_NONE:
		if c_se:
			wrote_walls = true
			var bot_se: float = minf(bot_e, bot_s)
			_emit_wall_face_diag45(
				st_walls,
				Vector3(x1 - c, wall_top_y, z1), Vector3(x1, wall_top_y, z1 - c),
				Vector3(x1, bot_se, z1 - c), Vector3(x1 - c, bot_se, z1),
				1, 1, wall_col * 0.98, 0.22
			)
			if _emit_wall_corner_ground_seal(st_cliffs, x1, z1, 1, 1, c, void_e, fy_e, void_s, fy_s):
				wrote_cliffs = true
		if c_sw:
			wrote_walls = true
			var bot_sw: float = minf(bot_w, bot_s)
			_emit_wall_face_diag45(
				st_walls,
				Vector3(x0, wall_top_y, z1 - c), Vector3(x0 + c, wall_top_y, z1),
				Vector3(x0 + c, bot_sw, z1), Vector3(x0, bot_sw, z1 - c),
				-1, 1, wall_col * 0.97, 0.22
			)
			if _emit_wall_corner_ground_seal(st_cliffs, x0, z1, -1, 1, c, void_w, fy_w, void_s, fy_s):
				wrote_cliffs = true
		if c_nw:
			wrote_walls = true
			var bot_nw: float = minf(bot_w, bot_n)
			_emit_wall_face_diag45(
				st_walls,
				Vector3(x0 + c, wall_top_y, z0), Vector3(x0, wall_top_y, z0 + c),
				Vector3(x0, bot_nw, z0 + c), Vector3(x0 + c, bot_nw, z0),
				-1, -1, wall_col * 0.91, 0.22
			)
			if _emit_wall_corner_ground_seal(st_cliffs, x0, z0, -1, -1, c, void_w, fy_w, void_n, fy_n):
				wrote_cliffs = true
		if c_ne:
			wrote_walls = true
			var bot_ne: float = minf(bot_e, bot_n)
			_emit_wall_face_diag45(
				st_walls,
				Vector3(x1, wall_top_y, z0 + c), Vector3(x1 - c, wall_top_y, z0),
				Vector3(x1 - c, bot_ne, z0), Vector3(x1, bot_ne, z0 + c),
				1, -1, wall_col * 0.93, 0.22
			)
			if _emit_wall_corner_ground_seal(st_cliffs, x1, z0, 1, -1, c, void_e, fy_e, void_n, fy_n):
				wrote_cliffs = true
		_emit_chamfered_flat_cap_fan(st_wall_caps, x0, x1, wall_top_y, z0, z1, c, chamfer_mask, cap_col, 0.18)
	else:
		st_wall_caps.set_normal(Vector3.UP)
		st_wall_caps.set_tangent(TAN_UP)
		st_wall_caps.set_color(cap_col)
		st_wall_caps.set_uv(Vector2(x0, z0) * 0.18); st_wall_caps.add_vertex(Vector3(x0, wall_top_y, z0))
		st_wall_caps.set_uv(Vector2(x1, z0) * 0.18); st_wall_caps.add_vertex(Vector3(x1, wall_top_y, z0))
		st_wall_caps.set_uv(Vector2(x1, z1) * 0.18); st_wall_caps.add_vertex(Vector3(x1, wall_top_y, z1))
		st_wall_caps.set_uv(Vector2(x0, z0) * 0.18); st_wall_caps.add_vertex(Vector3(x0, wall_top_y, z0))
		st_wall_caps.set_uv(Vector2(x1, z1) * 0.18); st_wall_caps.add_vertex(Vector3(x1, wall_top_y, z1))
		st_wall_caps.set_uv(Vector2(x0, z1) * 0.18); st_wall_caps.add_vertex(Vector3(x0, wall_top_y, z1))

	return Vector3i(open_faces, 1 if wrote_walls else 0, 1 if wrote_cliffs else 0)


static func _emit_chamfered_flat_cap_fan(
	st: SurfaceTool,
	x0: float,
	x1: float,
	y: float,
	z0: float,
	z1: float,
	c: float,
	chamfer_mask: int,
	col: Color,
	uv_scale: float
) -> void:
	st.set_normal(Vector3.UP)
	st.set_tangent(TAN_UP)
	st.set_color(col)
	if chamfer_mask == CHAMFER_NONE:
		st.set_uv(Vector2(x0, z0) * uv_scale); st.add_vertex(Vector3(x0, y, z0))
		st.set_uv(Vector2(x1, z0) * uv_scale); st.add_vertex(Vector3(x1, y, z0))
		st.set_uv(Vector2(x1, z1) * uv_scale); st.add_vertex(Vector3(x1, y, z1))
		st.set_uv(Vector2(x0, z0) * uv_scale); st.add_vertex(Vector3(x0, y, z0))
		st.set_uv(Vector2(x1, z1) * uv_scale); st.add_vertex(Vector3(x1, y, z1))
		st.set_uv(Vector2(x0, z1) * uv_scale); st.add_vertex(Vector3(x0, y, z1))
		return

	var vx0: float = 0.0; var vz0: float = 0.0
	var prev_x: float = 0.0; var prev_z: float = 0.0
	var count: int = 0

	for ci in range(4):
		var ax: float = 0.0; var az: float = 0.0
		var bx: float = 0.0; var bz: float = 0.0
		var two_pts: bool = false
		if ci == 0:
			if (chamfer_mask & CHAMFER_NW) != 0:
				ax = x0; az = z0 + c; bx = x0 + c; bz = z0; two_pts = true
			else:
				ax = x0; az = z0
		elif ci == 1:
			if (chamfer_mask & CHAMFER_NE) != 0:
				ax = x1 - c; az = z0; bx = x1; bz = z0 + c; two_pts = true
			else:
				ax = x1; az = z0
		elif ci == 2:
			if (chamfer_mask & CHAMFER_SE) != 0:
				ax = x1; az = z1 - c; bx = x1 - c; bz = z1; two_pts = true
			else:
				ax = x1; az = z1
		else:
			if (chamfer_mask & CHAMFER_SW) != 0:
				ax = x0 + c; az = z1; bx = x0; bz = z1 - c; two_pts = true
			else:
				ax = x0; az = z1

		if count == 0:
			vx0 = ax; vz0 = az
			prev_x = ax; prev_z = az
			count = 1
		else:
			if count >= 2:
				st.set_uv(Vector2(vx0, vz0) * uv_scale); st.add_vertex(Vector3(vx0, y, vz0))
				st.set_uv(Vector2(prev_x, prev_z) * uv_scale); st.add_vertex(Vector3(prev_x, y, prev_z))
				st.set_uv(Vector2(ax, az) * uv_scale); st.add_vertex(Vector3(ax, y, az))
			prev_x = ax; prev_z = az
			count += 1

		if two_pts:
			if count >= 2:
				st.set_uv(Vector2(vx0, vz0) * uv_scale); st.add_vertex(Vector3(vx0, y, vz0))
				st.set_uv(Vector2(prev_x, prev_z) * uv_scale); st.add_vertex(Vector3(prev_x, y, prev_z))
				st.set_uv(Vector2(bx, bz) * uv_scale); st.add_vertex(Vector3(bx, y, bz))
			prev_x = bx; prev_z = bz
			count += 1


# ==============================================================================
# 3. 45-Degree Chasm-Floor Chamfers (0.42 m) & 3-Tier Battered Volcanic Cliffs
# ==============================================================================

## Computes the 4-bit convex chasm-floor corner chamfer mask (0..15) for playable floor tile p.
static func get_floor_chasm_chamfers(
	p: Vector2i,
	map_w: int,
	map_h: int,
	is_foundry_chap: bool,
	walls_d: Dictionary,
	chasms_d: Dictionary,
	dynamic_void_set: Dictionary,
	ramps_d: Dictionary,
	weak_ledges_d: Dictionary,
	doors_d: Dictionary,
	wooden_bridges_d: Dictionary,
	obs_boarding_set: Dictionary = {},
	grate_set: Dictionary = {}
) -> int:
	if not is_foundry_chap:
		return CHAMFER_NONE
	var x: int = p.x
	var y: int = p.y
	# Ultra-fast chasm short-circuit: 97% of floor tiles do not touch chasms on both an X and a Z side!
	var np_w := Vector2i(x - 1, y)
	var np_e := Vector2i(x + 1, y)
	var ch_w: bool = (x > 0) and chasms_d.has(np_w)
	var ch_e: bool = (x + 1 < map_w) and chasms_d.has(np_e)
	if not ch_w and not ch_e:
		return CHAMFER_NONE
	var np_n := Vector2i(x, y - 1)
	var np_s := Vector2i(x, y + 1)
	var ch_n: bool = (y > 0) and chasms_d.has(np_n)
	var ch_s: bool = (y + 1 < map_h) and chasms_d.has(np_s)
	if not ch_n and not ch_s:
		return CHAMFER_NONE

	if walls_d.has(p) or chasms_d.has(p) or (not dynamic_void_set.is_empty() and dynamic_void_set.has(p)):
		return CHAMFER_NONE
	if ramps_d.has(p) or weak_ledges_d.has(p) or doors_d.has(p) or wooden_bridges_d.has(p):
		return CHAMFER_NONE
	if (not obs_boarding_set.is_empty() and obs_boarding_set.has(p)) or (not grate_set.is_empty() and grate_set.has(p)):
		return CHAMFER_NONE

	if not wooden_bridges_d.is_empty():
		if ch_w and wooden_bridges_d.has(np_w): ch_w = false
		if ch_e and wooden_bridges_d.has(np_e): ch_e = false
		if not ch_w and not ch_e: return CHAMFER_NONE
		if ch_n and wooden_bridges_d.has(np_n): ch_n = false
		if ch_s and wooden_bridges_d.has(np_s): ch_s = false
		if not ch_n and not ch_s: return CHAMFER_NONE

	var mask: int = CHAMFER_NONE
	if ch_w:
		if ch_n:
			var d_nw := Vector2i(x - 1, y - 1)
			if chasms_d.has(d_nw) and not wooden_bridges_d.has(d_nw):
				mask |= CHAMFER_NW
		if ch_s:
			var d_sw := Vector2i(x - 1, y + 1)
			if chasms_d.has(d_sw) and not wooden_bridges_d.has(d_sw):
				mask |= CHAMFER_SW
	if ch_e:
		if ch_n:
			var d_ne := Vector2i(x + 1, y - 1)
			if chasms_d.has(d_ne) and not wooden_bridges_d.has(d_ne):
				mask |= CHAMFER_NE
		if ch_s:
			var d_se := Vector2i(x + 1, y + 1)
			if chasms_d.has(d_se) and not wooden_bridges_d.has(d_se):
				mask |= CHAMFER_SE
	return mask


static func _bilerp_col(
	c_nw: Color,
	c_ne: Color,
	c_se: Color,
	c_sw: Color,
	tx: float,
	tz: float
) -> Color:
	return c_nw.lerp(c_ne, tx).lerp(c_sw.lerp(c_se, tx), tz)


## Emits a playable floor tile top polygon (4-to-8-gon) with per-vertex AO/tint interpolation and world UVs.
static func emit_chamfered_floor_tile(
	st_f: SurfaceTool,
	x0: float,
	x1: float,
	fy: float,
	z0: float,
	z1: float,
	chamfer_mask: int,
	c_nw: Color,
	c_ne: Color,
	c_se: Color,
	c_sw: Color,
	uv_scale: float = 0.165
) -> void:
	st_f.set_normal(Vector3.UP)
	st_f.set_tangent(TAN_UP)
	if chamfer_mask == CHAMFER_NONE:
		var uv0 := Vector2(x0, z0) * uv_scale
		var uv1 := Vector2(x1, z0) * uv_scale
		var uv2 := Vector2(x1, z1) * uv_scale
		var uv3 := Vector2(x0, z1) * uv_scale
		var p0 := Vector3(x0, fy, z0)
		var p1 := Vector3(x1, fy, z0)
		var p2 := Vector3(x1, fy, z1)
		var p3 := Vector3(x0, fy, z1)
		if (c_nw.r + c_se.r) >= (c_ne.r + c_sw.r):
			st_f.set_color(c_nw); st_f.set_uv(uv0); st_f.add_vertex(p0)
			st_f.set_color(c_ne); st_f.set_uv(uv1); st_f.add_vertex(p1)
			st_f.set_color(c_se); st_f.set_uv(uv2); st_f.add_vertex(p2)
			st_f.set_color(c_nw); st_f.set_uv(uv0); st_f.add_vertex(p0)
			st_f.set_color(c_se); st_f.set_uv(uv2); st_f.add_vertex(p2)
			st_f.set_color(c_sw); st_f.set_uv(uv3); st_f.add_vertex(p3)
		else:
			st_f.set_color(c_ne); st_f.set_uv(uv1); st_f.add_vertex(p1)
			st_f.set_color(c_se); st_f.set_uv(uv2); st_f.add_vertex(p2)
			st_f.set_color(c_sw); st_f.set_uv(uv3); st_f.add_vertex(p3)
			st_f.set_color(c_ne); st_f.set_uv(uv1); st_f.add_vertex(p1)
			st_f.set_color(c_sw); st_f.set_uv(uv3); st_f.add_vertex(p3)
			st_f.set_color(c_nw); st_f.set_uv(uv0); st_f.add_vertex(p0)
		return

	var c: float = CLIFF_CHAMFER
	var inv_w: float = 1.0 / TILE_3D
	var cx: float = (x0 + x1) * 0.5
	var cz: float = (z0 + z1) * 0.5
	var p_ctr := Vector3(cx, fy, cz)
	var uv_ctr := Vector2(cx, cz) * uv_scale
	var c_ctr: Color = (c_nw + c_ne + c_se + c_sw) * 0.25

	var first_x: float = 0.0; var first_z: float = 0.0; var first_c := Color.WHITE
	var prev_x: float = 0.0; var prev_z: float = 0.0; var prev_c := Color.WHITE
	var has_first: bool = false

	for ci in range(4):
		var ax: float = 0.0; var az: float = 0.0
		var bx: float = 0.0; var bz: float = 0.0
		var two_pts: bool = false
		if ci == 0:
			if (chamfer_mask & CHAMFER_NW) != 0:
				ax = x0; az = z0 + c; bx = x0 + c; bz = z0; two_pts = true
			else:
				ax = x0; az = z0
		elif ci == 1:
			if (chamfer_mask & CHAMFER_NE) != 0:
				ax = x1 - c; az = z0; bx = x1; bz = z0 + c; two_pts = true
			else:
				ax = x1; az = z0
		elif ci == 2:
			if (chamfer_mask & CHAMFER_SE) != 0:
				ax = x1; az = z1 - c; bx = x1 - c; bz = z1; two_pts = true
			else:
				ax = x1; az = z1
		else:
			if (chamfer_mask & CHAMFER_SW) != 0:
				ax = x0 + c; az = z1; bx = x0; bz = z1 - c; two_pts = true
			else:
				ax = x0; az = z1

		var ca: Color = _bilerp_col(c_nw, c_ne, c_se, c_sw, (ax - x0) * inv_w, (az - z0) * inv_w)
		if not has_first:
			first_x = ax; first_z = az; first_c = ca
			prev_x = ax; prev_z = az; prev_c = ca
			has_first = true
		else:
			st_f.set_color(c_ctr); st_f.set_uv(uv_ctr); st_f.add_vertex(p_ctr)
			st_f.set_color(prev_c); st_f.set_uv(Vector2(prev_x, prev_z) * uv_scale); st_f.add_vertex(Vector3(prev_x, fy, prev_z))
			st_f.set_color(ca); st_f.set_uv(Vector2(ax, az) * uv_scale); st_f.add_vertex(Vector3(ax, fy, az))
			prev_x = ax; prev_z = az; prev_c = ca

		if two_pts:
			var cb: Color = _bilerp_col(c_nw, c_ne, c_se, c_sw, (bx - x0) * inv_w, (bz - z0) * inv_w)
			st_f.set_color(c_ctr); st_f.set_uv(uv_ctr); st_f.add_vertex(p_ctr)
			st_f.set_color(prev_c); st_f.set_uv(Vector2(prev_x, prev_z) * uv_scale); st_f.add_vertex(Vector3(prev_x, fy, prev_z))
			st_f.set_color(cb); st_f.set_uv(Vector2(bx, bz) * uv_scale); st_f.add_vertex(Vector3(bx, fy, bz))
			prev_x = bx; prev_z = bz; prev_c = cb

	if has_first:
		st_f.set_color(c_ctr); st_f.set_uv(uv_ctr); st_f.add_vertex(p_ctr)
		st_f.set_color(prev_c); st_f.set_uv(Vector2(prev_x, prev_z) * uv_scale); st_f.add_vertex(Vector3(prev_x, fy, prev_z))
		st_f.set_color(first_c); st_f.set_uv(Vector2(first_x, first_z) * uv_scale); st_f.add_vertex(Vector3(first_x, fy, first_z))


## Deterministic quantized vertex-grid crag hash in [-1.0, +1.0] evaluated strictly on
## (int(round(vx * 4.0)), int(round(vz * 4.0))) so adjacent tiles, chamfers, and chunks weld bit-identically!
static func quantized_crag_jitter(vx: float, vz: float, salt: int = 0) -> float:
	var qx: int = int(round(vx * 4.0))
	var qz: int = int(round(vz * 4.0))
	var h: int = (qx * 73856093) ^ (qz * 19349663) ^ (salt * 83492791)
	h = ((h >> 13) ^ h) * 1274126177
	h = (h >> 16) ^ h
	return (float(h & 0xFFFF) / 32767.5) - 1.0


## Computes deterministic vertex-locked outward miter vector & minimum shared floor top Y at a
## 2.0m grid corner (gx, gz) = (int(round(vx / 2.0)), int(round(vz / 2.0))).
static func _eval_grid_corner_cliff_miter(
	gx: int,
	gz: int,
	fallback_fy: float,
	map_w: int,
	map_h: int,
	walls_d: Dictionary,
	chasms_d: Dictionary,
	elev_d: Dictionary,
	ramps_d: Dictionary,
	doors_d: Dictionary,
	wooden_bridges_d: Dictionary,
	dynamic_void_set: Dictionary,
	miter_cache: Variant = null
) -> Vector3:
	var cache_key: int = (gz << 8) | gx
	var use_cache: bool = (miter_cache is Dictionary)
	if use_cache:
		var cached_v: Variant = (miter_cache as Dictionary).get(cache_key)
		if cached_v != null:
			return cached_v as Vector3

	var sum_x: float = 0.0
	var sum_z: float = 0.0
	var chasm_cnt: int = 0
	var lock_vertical: bool = false
	var min_fy: float = fallback_fy
	var max_fy: float = fallback_fy
	var has_floor_q: bool = false
	var has_dyn: bool = not dynamic_void_set.is_empty()
	var has_bridges: bool = not wooden_bridges_d.is_empty()
	var has_ramps: bool = not ramps_d.is_empty()
	var has_doors: bool = not doors_d.is_empty()

	# Unrolled 4 quadrants around grid vertex (gx, gz): NW=(gx-1,gz-1), NE=(gx,gz-1), SE=(gx,gz), SW=(gx-1,gz)
	var gx_m1: int = gx - 1
	var gz_m1: int = gz - 1
	var in_x0: bool = (gx_m1 >= 0 and gx_m1 < map_w)
	var in_x1: bool = (gx >= 0 and gx < map_w)
	var in_z0: bool = (gz_m1 >= 0 and gz_m1 < map_h)
	var in_z1: bool = (gz >= 0 and gz < map_h)

	# Q0: NW (-1, -1)
	if not (in_x0 and in_z0):
		sum_x -= 1.0; sum_z -= 1.0; chasm_cnt += 1
	else:
		var tp0 := Vector2i(gx_m1, gz_m1)
		if chasms_d.has(tp0) or (has_dyn and dynamic_void_set.has(tp0)):
			if not has_bridges or not wooden_bridges_d.has(tp0):
				sum_x -= 1.0; sum_z -= 1.0; chasm_cnt += 1
			else:
				lock_vertical = true
				var bf0: float = elev_to_y(int(elev_d.get(tp0, 1)))
				if bf0 < min_fy: min_fy = bf0
				if bf0 > max_fy: max_fy = bf0
		elif walls_d.has(tp0) or (has_ramps and ramps_d.has(tp0)) or (has_doors and doors_d.has(tp0)):
			lock_vertical = true
		else:
			var ev0: int = int(elev_d.get(tp0, 1))
			var qf0: float = 0.0 if ev0 <= 0 else float(4 if ev0 > 4 else ev0) * ELEV_STEP_Y
			min_fy = qf0; max_fy = qf0; has_floor_q = true

	# Q1: NE (+1, -1)
	if not (in_x1 and in_z0):
		sum_x += 1.0; sum_z -= 1.0; chasm_cnt += 1
	else:
		var tp1 := Vector2i(gx, gz_m1)
		if chasms_d.has(tp1) or (has_dyn and dynamic_void_set.has(tp1)):
			if not has_bridges or not wooden_bridges_d.has(tp1):
				sum_x += 1.0; sum_z -= 1.0; chasm_cnt += 1
			else:
				lock_vertical = true
				var bf1: float = elev_to_y(int(elev_d.get(tp1, 1)))
				if bf1 < min_fy: min_fy = bf1
				if bf1 > max_fy: max_fy = bf1
		elif walls_d.has(tp1) or (has_ramps and ramps_d.has(tp1)) or (has_doors and doors_d.has(tp1)):
			lock_vertical = true
		else:
			var ev1: int = int(elev_d.get(tp1, 1))
			var qf1: float = 0.0 if ev1 <= 0 else float(4 if ev1 > 4 else ev1) * ELEV_STEP_Y
			if not has_floor_q:
				min_fy = qf1; max_fy = qf1; has_floor_q = true
			else:
				if qf1 < min_fy: min_fy = qf1
				if qf1 > max_fy: max_fy = qf1

	# Q2: SE (+1, +1)
	if not (in_x1 and in_z1):
		sum_x += 1.0; sum_z += 1.0; chasm_cnt += 1
	else:
		var tp2 := Vector2i(gx, gz)
		if chasms_d.has(tp2) or (has_dyn and dynamic_void_set.has(tp2)):
			if not has_bridges or not wooden_bridges_d.has(tp2):
				sum_x += 1.0; sum_z += 1.0; chasm_cnt += 1
			else:
				lock_vertical = true
				var bf2: float = elev_to_y(int(elev_d.get(tp2, 1)))
				if bf2 < min_fy: min_fy = bf2
				if bf2 > max_fy: max_fy = bf2
		elif walls_d.has(tp2) or (has_ramps and ramps_d.has(tp2)) or (has_doors and doors_d.has(tp2)):
			lock_vertical = true
		else:
			var ev2: int = int(elev_d.get(tp2, 1))
			var qf2: float = 0.0 if ev2 <= 0 else float(4 if ev2 > 4 else ev2) * ELEV_STEP_Y
			if not has_floor_q:
				min_fy = qf2; max_fy = qf2; has_floor_q = true
			else:
				if qf2 < min_fy: min_fy = qf2
				if qf2 > max_fy: max_fy = qf2

	# Q3: SW (-1, +1)
	if not (in_x0 and in_z1):
		sum_x -= 1.0; sum_z += 1.0; chasm_cnt += 1
	else:
		var tp3 := Vector2i(gx_m1, gz)
		if chasms_d.has(tp3) or (has_dyn and dynamic_void_set.has(tp3)):
			if not has_bridges or not wooden_bridges_d.has(tp3):
				sum_x -= 1.0; sum_z += 1.0; chasm_cnt += 1
			else:
				lock_vertical = true
				var bf3: float = elev_to_y(int(elev_d.get(tp3, 1)))
				if bf3 < min_fy: min_fy = bf3
				if bf3 > max_fy: max_fy = bf3
		elif walls_d.has(tp3) or (has_ramps and ramps_d.has(tp3)) or (has_doors and doors_d.has(tp3)):
			lock_vertical = true
		else:
			var ev3: int = int(elev_d.get(tp3, 1))
			var qf3: float = 0.0 if ev3 <= 0 else float(4 if ev3 > 4 else ev3) * ELEV_STEP_Y
			if not has_floor_q:
				min_fy = qf3; max_fy = qf3; has_floor_q = true
			else:
				if qf3 < min_fy: min_fy = qf3
				if qf3 > max_fy: max_fy = qf3

	var out_m: Vector3
	if max_fy - min_fy > 0.05 or lock_vertical or chasm_cnt <= 0 or chasm_cnt >= 4:
		out_m = Vector3(0.0, 0.0, min_fy)
	else:
		var len2: float = sum_x * sum_x + sum_z * sum_z
		if len2 < 0.0001:
			out_m = Vector3(0.0, 0.0, min_fy)
		else:
			var sc: float = (0.72 if chasm_cnt == 1 else 1.0) / sqrt(len2)
			out_m = Vector3(sum_x * sc, sum_z * sc, min_fy)
	if use_cache:
		(miter_cache as Dictionary)[cache_key] = out_m
	return out_m


static func _emit_cliff_quad_fast(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	c_top: Color,
	c_bot: Color,
	uv_sc: float
) -> void:
	var raw_n: Vector3 = (p2 - p0).cross(p1 - p3)
	var len2: float = raw_n.length_squared()
	if len2 < 1.0e-10:
		return
	var nrm: Vector3 = raw_n / sqrt(len2)
	var ax: float = absf(nrm.x)
	var ay: float = absf(nrm.y)
	var az: float = absf(nrm.z)
	if ay < maxf(ax, az) and absf(ax - az) < 0.0025:
		nrm = Vector3(nrm.x, nrm.y, nrm.z + (0.003 if nrm.z >= 0.0 else -0.003)).normalized()
		ax = absf(nrm.x); ay = absf(nrm.y); az = absf(nrm.z)
	var uv0: Vector2; var uv1: Vector2; var uv2: Vector2; var uv3: Vector2
	var t_x: float; var t_y: float; var t_z: float; var sgn: float
	if ay >= ax and ay >= az:
		uv0 = Vector2(p0.x, p0.z) * uv_sc; uv1 = Vector2(p1.x, p1.z) * uv_sc
		uv2 = Vector2(p2.x, p2.z) * uv_sc; uv3 = Vector2(p3.x, p3.z) * uv_sc
		var sx_n: float = sqrt(maxf(1.0e-8, 1.0 - nrm.x * nrm.x))
		t_x = sx_n; t_y = -nrm.y * nrm.x / sx_n; t_z = -nrm.z * nrm.x / sx_n
		sgn = 1.0 if (nrm.x * t_y - nrm.y * t_x) >= 0.0 else -1.0
	elif ax >= az:
		uv0 = Vector2(p0.z, -p0.y) * uv_sc; uv1 = Vector2(p1.z, -p1.y) * uv_sc
		uv2 = Vector2(p2.z, -p2.y) * uv_sc; uv3 = Vector2(p3.z, -p3.y) * uv_sc
		var sz_n: float = sqrt(maxf(1.0e-8, 1.0 - nrm.z * nrm.z))
		t_x = -nrm.x * nrm.z / sz_n; t_y = -nrm.y * nrm.z / sz_n; t_z = sz_n
		sgn = 1.0 if (nrm.x * t_z - nrm.z * t_x) >= 0.0 else -1.0
	else:
		uv0 = Vector2(p0.x, -p0.y) * uv_sc; uv1 = Vector2(p1.x, -p1.y) * uv_sc
		uv2 = Vector2(p2.x, -p2.y) * uv_sc; uv3 = Vector2(p3.x, -p3.y) * uv_sc
		var sx_z: float = sqrt(maxf(1.0e-8, 1.0 - nrm.x * nrm.x))
		t_x = sx_z; t_y = -nrm.y * nrm.x / sx_z; t_z = -nrm.z * nrm.x / sx_z
		sgn = 1.0 if (nrm.x * t_z - nrm.z * t_x) >= 0.0 else -1.0
	st.set_normal(nrm)
	st.set_tangent(Plane(t_x, t_y, t_z, sgn))
	st.set_color(c_top)
	st.set_uv(uv0); st.add_vertex(p0)
	st.set_uv(uv1); st.add_vertex(p1)
	st.set_color(c_bot)
	st.set_uv(uv2); st.add_vertex(p2)
	st.set_uv(uv2); st.add_vertex(p2)
	st.set_uv(uv3); st.add_vertex(p3)
	st.set_color(c_top)
	st.set_uv(uv0); st.add_vertex(p0)


static func _emit_3tier_cliff_strip(
	st_cliffs: SurfaceTool,
	lx: float,
	lz: float,
	lmx: float,
	lmz: float,
	l_ref_fy: float,
	rx: float,
	rz: float,
	rmx: float,
	rmz: float,
	r_ref_fy: float,
	fy: float,
	out_hint: Vector3,
	base_col: Color
) -> void:
	# Exact 3-tier battered & stepped volcanic basalt cliff strata:
	#   Tier 1: fy -> fy - 1.35m (+0.16m battered masonry)
	#   Tier 2: fy - 1.35m -> fy - 4.20m (+0.34m ± 0.16m quantized vertex-grid crag shelf/face)
	#   Tier 3: fy - 4.20m -> CHASM_DEPTH (+0.68m darkened AO talus skirt)
	var lqx: int = int(round(lx * 4.0))
	var lqz: int = int(round(lz * 4.0))
	var rqx: int = int(round(rx * 4.0))
	var rqz: int = int(round(rz * 4.0))
	var lh2: int = (lqx * 73856093) ^ (lqz * 19349663) ^ (53 * 83492791)
	lh2 = ((lh2 >> 13) ^ lh2) * 1274126177
	lh2 = (lh2 >> 16) ^ lh2
	var rh2: int = (rqx * 73856093) ^ (rqz * 19349663) ^ (53 * 83492791)
	rh2 = ((rh2 >> 13) ^ rh2) * 1274126177
	rh2 = (rh2 >> 16) ^ rh2

	var l_j2: float = (float(lh2 & 0xFFFF) / 32767.5) - 1.0
	var r_j2: float = (float(rh2 & 0xFFFF) / 32767.5) - 1.0

	var l_d2: float = clampf(0.34 + l_j2 * 0.16, 0.18, 0.50)
	var l_d3: float = 0.68 + l_j2 * 0.10
	var r_d2: float = clampf(0.34 + r_j2 * 0.16, 0.18, 0.50)
	var r_d3: float = 0.68 + r_j2 * 0.10

	var l_y1: float = l_ref_fy - 1.35
	var l_y2: float = l_ref_fy - 4.20
	var r_y1: float = r_ref_fy - 1.35
	var r_y2: float = r_ref_fy - 4.20

	var l_p0 := Vector3(lx, fy, lz)
	var r_p0 := Vector3(rx, fy, rz)
	var l_p1 := Vector3(lx + lmx * 0.16, l_y1, lz + lmz * 0.16)
	var r_p1 := Vector3(rx + rmx * 0.16, r_y1, rz + rmz * 0.16)
	var l_p2 := Vector3(lx + lmx * l_d2, l_y2, lz + lmz * l_d2)
	var r_p2 := Vector3(rx + rmx * r_d2, r_y2, rz + rmz * r_d2)
	var l_p3 := Vector3(lx + lmx * l_d3, CHASM_DEPTH, lz + lmz * l_d3)
	var r_p3 := Vector3(rx + rmx * r_d3, CHASM_DEPTH, rz + rmz * r_d3)

	var c_top := base_col
	var c_t1 := Color(base_col.r * 0.88, base_col.g * 0.89, base_col.b * 0.94, base_col.a)
	var c_t2 := Color(base_col.r * 0.64, base_col.g * 0.66, base_col.b * 0.73, base_col.a)
	var c_talus := Color(0.36, 0.38, 0.44, base_col.a)

	var l_has_step: bool = (l_ref_fy < fy - 0.05)
	var r_has_step: bool = (r_ref_fy < fy - 0.05)

	# Fast fully-inlined cardinal non-step path (~90% of all cliff strips — ZERO GDScript sub-calls!):
	if not l_has_step and not r_has_step and (absf(out_hint.z) > 0.9 or absf(out_hint.x) > 0.9):
		if absf(out_hint.z) > 0.9:
			var sgn_zc: float = -1.0 if out_hint.z > 0.0 else 1.0
			# Tier 1
			var rn1: Vector3 = (r_p1 - l_p0).cross(r_p0 - l_p1)
			var n1: Vector3 = rn1 / sqrt(rn1.length_squared())
			var sx1: float = sqrt(maxf(1.0e-8, 1.0 - n1.x * n1.x))
			st_cliffs.set_normal(n1); st_cliffs.set_tangent(Plane(sx1, -n1.y * n1.x / sx1, -n1.z * n1.x / sx1, sgn_zc))
			var uvl0 := Vector2(lx * 0.24, -fy * 0.24)
			var uvr1 := Vector2(r_p1.x * 0.24, -l_y1 * 0.24)
			st_cliffs.set_color(c_top)
			st_cliffs.set_uv(uvl0); st_cliffs.add_vertex(l_p0)
			st_cliffs.set_uv(Vector2(rx * 0.24, -fy * 0.24)); st_cliffs.add_vertex(r_p0)
			st_cliffs.set_color(c_t1)
			st_cliffs.set_uv(uvr1); st_cliffs.add_vertex(r_p1)
			st_cliffs.set_uv(uvr1); st_cliffs.add_vertex(r_p1)
			st_cliffs.set_uv(Vector2(l_p1.x * 0.24, -l_y1 * 0.24)); st_cliffs.add_vertex(l_p1)
			st_cliffs.set_color(c_top)
			st_cliffs.set_uv(uvl0); st_cliffs.add_vertex(l_p0)
			# Tier 2
			var rn2: Vector3 = (r_p2 - l_p1).cross(r_p1 - l_p2)
			var n2: Vector3 = rn2 / sqrt(rn2.length_squared())
			var sx2: float = sqrt(maxf(1.0e-8, 1.0 - n2.x * n2.x))
			st_cliffs.set_normal(n2); st_cliffs.set_tangent(Plane(sx2, -n2.y * n2.x / sx2, -n2.z * n2.x / sx2, sgn_zc))
			var uvl1_2 := Vector2(l_p1.x * 0.22, -l_y1 * 0.22)
			var uvr2 := Vector2(r_p2.x * 0.22, -l_y2 * 0.22)
			st_cliffs.set_color(c_t1)
			st_cliffs.set_uv(uvl1_2); st_cliffs.add_vertex(l_p1)
			st_cliffs.set_uv(Vector2(r_p1.x * 0.22, -l_y1 * 0.22)); st_cliffs.add_vertex(r_p1)
			st_cliffs.set_color(c_t2)
			st_cliffs.set_uv(uvr2); st_cliffs.add_vertex(r_p2)
			st_cliffs.set_uv(uvr2); st_cliffs.add_vertex(r_p2)
			st_cliffs.set_uv(Vector2(l_p2.x * 0.22, -l_y2 * 0.22)); st_cliffs.add_vertex(l_p2)
			st_cliffs.set_color(c_t1)
			st_cliffs.set_uv(uvl1_2); st_cliffs.add_vertex(l_p1)
			# Tier 3
			var rn3: Vector3 = (r_p3 - l_p2).cross(r_p2 - l_p3)
			var n3: Vector3 = rn3 / sqrt(rn3.length_squared())
			var sx3: float = sqrt(maxf(1.0e-8, 1.0 - n3.x * n3.x))
			st_cliffs.set_normal(n3); st_cliffs.set_tangent(Plane(sx3, -n3.y * n3.x / sx3, -n3.z * n3.x / sx3, sgn_zc))
			var uvl2_3 := Vector2(l_p2.x * 0.20, -l_y2 * 0.20)
			var uvr3 := Vector2(r_p3.x * 0.20, -CHASM_DEPTH * 0.20)
			st_cliffs.set_color(c_t2)
			st_cliffs.set_uv(uvl2_3); st_cliffs.add_vertex(l_p2)
			st_cliffs.set_uv(Vector2(r_p2.x * 0.20, -l_y2 * 0.20)); st_cliffs.add_vertex(r_p2)
			st_cliffs.set_color(c_talus)
			st_cliffs.set_uv(uvr3); st_cliffs.add_vertex(r_p3)
			st_cliffs.set_uv(uvr3); st_cliffs.add_vertex(r_p3)
			st_cliffs.set_uv(Vector2(l_p3.x * 0.20, -CHASM_DEPTH * 0.20)); st_cliffs.add_vertex(l_p3)
			st_cliffs.set_color(c_t2)
			st_cliffs.set_uv(uvl2_3); st_cliffs.add_vertex(l_p2)
			return
		else:
			var sgn_xc: float = 1.0 if out_hint.x > 0.0 else -1.0
			# Tier 1
			var rn1x: Vector3 = (r_p1 - l_p0).cross(r_p0 - l_p1)
			var n1x: Vector3 = rn1x / sqrt(rn1x.length_squared())
			var sz1: float = sqrt(maxf(1.0e-8, 1.0 - n1x.z * n1x.z))
			st_cliffs.set_normal(n1x); st_cliffs.set_tangent(Plane(-n1x.x * n1x.z / sz1, -n1x.y * n1x.z / sz1, sz1, sgn_xc))
			var uvxl0 := Vector2(lz * 0.24, -fy * 0.24)
			var uvxr1 := Vector2(r_p1.z * 0.24, -l_y1 * 0.24)
			st_cliffs.set_color(c_top)
			st_cliffs.set_uv(uvxl0); st_cliffs.add_vertex(l_p0)
			st_cliffs.set_uv(Vector2(rz * 0.24, -fy * 0.24)); st_cliffs.add_vertex(r_p0)
			st_cliffs.set_color(c_t1)
			st_cliffs.set_uv(uvxr1); st_cliffs.add_vertex(r_p1)
			st_cliffs.set_uv(uvxr1); st_cliffs.add_vertex(r_p1)
			st_cliffs.set_uv(Vector2(l_p1.z * 0.24, -l_y1 * 0.24)); st_cliffs.add_vertex(l_p1)
			st_cliffs.set_color(c_top)
			st_cliffs.set_uv(uvxl0); st_cliffs.add_vertex(l_p0)
			# Tier 2
			var rn2x: Vector3 = (r_p2 - l_p1).cross(r_p1 - l_p2)
			var n2x: Vector3 = rn2x / sqrt(rn2x.length_squared())
			var sz2: float = sqrt(maxf(1.0e-8, 1.0 - n2x.z * n2x.z))
			st_cliffs.set_normal(n2x); st_cliffs.set_tangent(Plane(-n2x.x * n2x.z / sz2, -n2x.y * n2x.z / sz2, sz2, sgn_xc))
			var uvxl1_2 := Vector2(l_p1.z * 0.22, -l_y1 * 0.22)
			var uvxr2 := Vector2(r_p2.z * 0.22, -l_y2 * 0.22)
			st_cliffs.set_color(c_t1)
			st_cliffs.set_uv(uvxl1_2); st_cliffs.add_vertex(l_p1)
			st_cliffs.set_uv(Vector2(r_p1.z * 0.22, -l_y1 * 0.22)); st_cliffs.add_vertex(r_p1)
			st_cliffs.set_color(c_t2)
			st_cliffs.set_uv(uvxr2); st_cliffs.add_vertex(r_p2)
			st_cliffs.set_uv(uvxr2); st_cliffs.add_vertex(r_p2)
			st_cliffs.set_uv(Vector2(l_p2.z * 0.22, -l_y2 * 0.22)); st_cliffs.add_vertex(l_p2)
			st_cliffs.set_color(c_t1)
			st_cliffs.set_uv(uvxl1_2); st_cliffs.add_vertex(l_p1)
			# Tier 3
			var rn3x: Vector3 = (r_p3 - l_p2).cross(r_p2 - l_p3)
			var n3x: Vector3 = rn3x / sqrt(rn3x.length_squared())
			var sz3: float = sqrt(maxf(1.0e-8, 1.0 - n3x.z * n3x.z))
			st_cliffs.set_normal(n3x); st_cliffs.set_tangent(Plane(-n3x.x * n3x.z / sz3, -n3x.y * n3x.z / sz3, sz3, sgn_xc))
			var uvxl2_3 := Vector2(l_p2.z * 0.20, -l_y2 * 0.20)
			var uvxr3 := Vector2(r_p3.z * 0.20, -CHASM_DEPTH * 0.20)
			st_cliffs.set_color(c_t2)
			st_cliffs.set_uv(uvxl2_3); st_cliffs.add_vertex(l_p2)
			st_cliffs.set_uv(Vector2(r_p2.z * 0.20, -l_y2 * 0.20)); st_cliffs.add_vertex(r_p2)
			st_cliffs.set_color(c_talus)
			st_cliffs.set_uv(uvxr3); st_cliffs.add_vertex(r_p3)
			st_cliffs.set_uv(uvxr3); st_cliffs.add_vertex(r_p3)
			st_cliffs.set_uv(Vector2(l_p3.z * 0.20, -CHASM_DEPTH * 0.20)); st_cliffs.add_vertex(l_p3)
			st_cliffs.set_color(c_t2)
			st_cliffs.set_uv(uvxl2_3); st_cliffs.add_vertex(l_p2)
			return

	if not l_has_step and not r_has_step:
		_emit_cliff_quad_fast(st_cliffs, l_p0, r_p0, r_p1, l_p1, c_top, c_t1, 0.24)
	else:
		var c_mid := Color(base_col.r * 0.92, base_col.g * 0.92, base_col.b * 0.95, base_col.a)
		if r_has_step and not l_has_step:
			var r_step := Vector3(rx, r_ref_fy, rz)
			_emit_tri_world_vc(st_cliffs, l_p0, r_p0, r_step, out_hint, c_top, c_top, c_mid, 0.24)
			_emit_tri_world_vc(st_cliffs, l_p0, r_step, r_p1, out_hint, c_top, c_mid, c_t1, 0.24)
			_emit_tri_world_vc(st_cliffs, l_p0, r_p1, l_p1, out_hint, c_top, c_t1, c_t1, 0.24)
		elif l_has_step and not r_has_step:
			var l_step := Vector3(lx, l_ref_fy, lz)
			_emit_tri_world_vc(st_cliffs, r_p0, r_p1, l_p1, out_hint, c_top, c_t1, c_t1, 0.24)
			_emit_tri_world_vc(st_cliffs, r_p0, l_p1, l_step, out_hint, c_top, c_t1, c_mid, 0.24)
			_emit_tri_world_vc(st_cliffs, r_p0, l_step, l_p0, out_hint, c_top, c_mid, c_top, 0.24)
		else:
			var l_step2 := Vector3(lx, l_ref_fy, lz)
			var r_step2 := Vector3(rx, r_ref_fy, rz)
			_emit_cliff_quad_fast(st_cliffs, l_p0, r_p0, r_step2, l_step2, c_top, c_mid, 0.24)
			_emit_cliff_quad_fast(st_cliffs, l_step2, r_step2, r_p1, l_p1, c_mid, c_t1, 0.24)

	_emit_cliff_quad_fast(st_cliffs, l_p1, r_p1, r_p2, l_p2, c_t1, c_t2, 0.22)
	_emit_cliff_quad_fast(st_cliffs, l_p2, r_p2, r_p3, l_p3, c_t2, c_talus, 0.20)


## Emits a 3-tier battered & stepped volcanic basalt cardinal chasm cliff face (shortened by 0.42m at
## chamfered corners), welding 100% watertight onto adjacent tiles, diagonal chamfers, walls, and chunks.
static func emit_battered_cliff_face(
	st_cliffs: SurfaceTool,
	p: Vector2i,
	face_dir: Vector2i,
	map_w: int,
	map_h: int,
	x0: float,
	x1: float,
	fy: float,
	z0: float,
	z1: float,
	chamfer_mask: int,
	base_col: Color,
	walls_d: Dictionary,
	chasms_d: Dictionary,
	elev_d: Dictionary,
	ramps_d: Dictionary,
	doors_d: Dictionary,
	wooden_bridges_d: Dictionary,
	dynamic_void_set: Dictionary = {},
	miter_cache: Variant = null
) -> void:
	var c: float = CLIFF_CHAMFER
	const M_COS22: float = 0.92387953
	const M_SIN22: float = 0.38268343

	var px: int = p.x
	var py: int = p.y
	var use_mc: bool = (miter_cache is Dictionary)
	var mc_d: Dictionary = (miter_cache as Dictionary) if use_mc else {}

	var lx: float = 0.0; var lz: float = 0.0; var lmx: float = 0.0; var lmz: float = 0.0; var l_fy: float = fy
	var rx: float = 0.0; var rz: float = 0.0; var rmx: float = 0.0; var rmz: float = 0.0; var r_fy: float = fy
	var out_hint := Vector3(float(face_dir.x), 0.0, float(face_dir.y))
	var col_adj: Color = base_col

	if face_dir.y > 0:
		lz = z1; rz = z1
		if (chamfer_mask & CHAMFER_SW) != 0:
			lx = x0 + c; lmx = -M_SIN22; lmz = M_COS22
		else:
			lx = x0
			var k_sl: int = ((py + 1) << 8) | px
			var v_sl: Variant = mc_d.get(k_sl) if use_mc else null
			var ml: Vector3 = (v_sl as Vector3) if v_sl != null else _eval_grid_corner_cliff_miter(px, py + 1, fy, map_w, map_h, walls_d, chasms_d, elev_d, ramps_d, doors_d, wooden_bridges_d, dynamic_void_set, miter_cache)
			lmx = ml.x; lmz = ml.y; l_fy = ml.z
		if (chamfer_mask & CHAMFER_SE) != 0:
			rx = x1 - c; rmx = M_SIN22; rmz = M_COS22
		else:
			rx = x1
			var k_sr: int = ((py + 1) << 8) | (px + 1)
			var v_sr: Variant = mc_d.get(k_sr) if use_mc else null
			var mr: Vector3 = (v_sr as Vector3) if v_sr != null else _eval_grid_corner_cliff_miter(px + 1, py + 1, fy, map_w, map_h, walls_d, chasms_d, elev_d, ramps_d, doors_d, wooden_bridges_d, dynamic_void_set, miter_cache)
			rmx = mr.x; rmz = mr.y; r_fy = mr.z
	elif face_dir.y < 0:
		lz = z0; rz = z0
		col_adj = Color(base_col.r * 0.88, base_col.g * 0.88, base_col.b * 0.88, base_col.a)
		if (chamfer_mask & CHAMFER_NE) != 0:
			lx = x1 - c; lmx = M_SIN22; lmz = -M_COS22
		else:
			lx = x1
			var k_nl: int = (py << 8) | (px + 1)
			var v_nl: Variant = mc_d.get(k_nl) if use_mc else null
			var ml_n: Vector3 = (v_nl as Vector3) if v_nl != null else _eval_grid_corner_cliff_miter(px + 1, py, fy, map_w, map_h, walls_d, chasms_d, elev_d, ramps_d, doors_d, wooden_bridges_d, dynamic_void_set, miter_cache)
			lmx = ml_n.x; lmz = ml_n.y; l_fy = ml_n.z
		if (chamfer_mask & CHAMFER_NW) != 0:
			rx = x0 + c; rmx = -M_SIN22; rmz = -M_COS22
		else:
			rx = x0
			var k_nr: int = (py << 8) | px
			var v_nr: Variant = mc_d.get(k_nr) if use_mc else null
			var mr_n: Vector3 = (v_nr as Vector3) if v_nr != null else _eval_grid_corner_cliff_miter(px, py, fy, map_w, map_h, walls_d, chasms_d, elev_d, ramps_d, doors_d, wooden_bridges_d, dynamic_void_set, miter_cache)
			rmx = mr_n.x; rmz = mr_n.y; r_fy = mr_n.z
	elif face_dir.x > 0:
		lx = x1; rx = x1
		col_adj = Color(base_col.r * 0.92, base_col.g * 0.92, base_col.b * 0.92, base_col.a)
		if (chamfer_mask & CHAMFER_SE) != 0:
			lz = z1 - c; lmx = M_COS22; lmz = M_SIN22
		else:
			lz = z1
			var k_el: int = ((py + 1) << 8) | (px + 1)
			var v_el: Variant = mc_d.get(k_el) if use_mc else null
			var ml_e: Vector3 = (v_el as Vector3) if v_el != null else _eval_grid_corner_cliff_miter(px + 1, py + 1, fy, map_w, map_h, walls_d, chasms_d, elev_d, ramps_d, doors_d, wooden_bridges_d, dynamic_void_set, miter_cache)
			lmx = ml_e.x; lmz = ml_e.y; l_fy = ml_e.z
		if (chamfer_mask & CHAMFER_NE) != 0:
			rz = z0 + c; rmx = M_COS22; rmz = -M_SIN22
		else:
			rz = z0
			var k_er: int = (py << 8) | (px + 1)
			var v_er: Variant = mc_d.get(k_er) if use_mc else null
			var mr_e: Vector3 = (v_er as Vector3) if v_er != null else _eval_grid_corner_cliff_miter(px + 1, py, fy, map_w, map_h, walls_d, chasms_d, elev_d, ramps_d, doors_d, wooden_bridges_d, dynamic_void_set, miter_cache)
			rmx = mr_e.x; rmz = mr_e.y; r_fy = mr_e.z
	else:
		lx = x0; rx = x0
		col_adj = Color(base_col.r * 0.92, base_col.g * 0.92, base_col.b * 0.92, base_col.a)
		if (chamfer_mask & CHAMFER_NW) != 0:
			lz = z0 + c; lmx = -M_COS22; lmz = -M_SIN22
		else:
			lz = z0
			var k_wl: int = (py << 8) | px
			var v_wl: Variant = mc_d.get(k_wl) if use_mc else null
			var ml_w: Vector3 = (v_wl as Vector3) if v_wl != null else _eval_grid_corner_cliff_miter(px, py, fy, map_w, map_h, walls_d, chasms_d, elev_d, ramps_d, doors_d, wooden_bridges_d, dynamic_void_set, miter_cache)
			lmx = ml_w.x; lmz = ml_w.y; l_fy = ml_w.z
		if (chamfer_mask & CHAMFER_SW) != 0:
			rz = z1 - c; rmx = -M_COS22; rmz = M_SIN22
		else:
			rz = z1
			var k_wr: int = ((py + 1) << 8) | px
			var v_wr: Variant = mc_d.get(k_wr) if use_mc else null
			var mr_w: Vector3 = (v_wr as Vector3) if v_wr != null else _eval_grid_corner_cliff_miter(px, py + 1, fy, map_w, map_h, walls_d, chasms_d, elev_d, ramps_d, doors_d, wooden_bridges_d, dynamic_void_set, miter_cache)
			rmx = mr_w.x; rmz = mr_w.y; r_fy = mr_w.z

	_emit_3tier_cliff_strip(st_cliffs, lx, lz, lmx, lmz, l_fy, rx, rz, rmx, rmz, r_fy, fy, out_hint, col_adj)


## Emits the 45-degree diagonal 3-tier battered volcanic cliff bevel for chamfered corner (sx, sz)
## plus an optional matching 45-degree forged-iron rim curb (pass st_iron != null when emitting curbs).
static func emit_battered_cliff_chamfer(
	st_cliffs: SurfaceTool,
	st_iron: SurfaceTool,
	sx: int,
	sz: int,
	x0: float,
	x1: float,
	fy: float,
	z0: float,
	z1: float,
	base_col: Color
) -> void:
	var c: float = CLIFF_CHAMFER
	const M_COS22: float = 0.92387953
	const M_SIN22: float = 0.38268343

	var lx: float = 0.0; var lz: float = 0.0; var lmx: float = 0.0; var lmz: float = 0.0
	var rx: float = 0.0; var rz: float = 0.0; var rmx: float = 0.0; var rmz: float = 0.0

	if sx > 0 and sz > 0:
		lx = x1 - c; lz = z1; lmx = M_SIN22; lmz = M_COS22
		rx = x1; rz = z1 - c; rmx = M_COS22; rmz = M_SIN22
	elif sx < 0 and sz > 0:
		lx = x0; lz = z1 - c; lmx = -M_COS22; lmz = M_SIN22
		rx = x0 + c; rz = z1; rmx = -M_SIN22; rmz = M_COS22
	elif sx < 0 and sz < 0:
		lx = x0 + c; lz = z0; lmx = -M_SIN22; lmz = -M_COS22
		rx = x0; rz = z0 + c; rmx = -M_COS22; rmz = -M_SIN22
	else:
		lx = x1; lz = z0 + c; lmx = M_COS22; lmz = -M_SIN22
		rx = x1 - c; rz = z0; rmx = M_SIN22; rmz = -M_COS22

	var out_hint := Vector3(float(sx), 0.0, float(sz)).normalized()
	var col_mul: float = 0.96 if sz > 0 else 0.90
	var col_adj := Color(base_col.r * col_mul, base_col.g * col_mul, base_col.b * col_mul, base_col.a)
	_emit_3tier_cliff_strip(st_cliffs, lx, lz, lmx, lmz, fy, rx, rz, rmx, rmz, fy, fy, out_hint, col_adj)

	if st_iron != null:
		var diag_len: float = c * 1.41421356 + 0.05
		var mx: float = (lx + rx) * 0.5 + out_hint.x * 0.03
		var mz: float = (lz + rz) * 0.5 + out_hint.z * 0.03
		var yaw: float = atan2(out_hint.x, out_hint.z)
		var curb_col := Color(0.25, 0.27, 0.31, 1.0) if sz > 0 else Color(0.22, 0.24, 0.28, 1.0)
		_emit_oriented_beveled_curb_box(st_iron, Vector3(mx, fy - 0.055, mz), Vector3(diag_len, 0.14, 0.18), Basis(Vector3.UP, yaw), 0.032, curb_col, 0.5)


## Emits a shortened cardinal forged-iron cliff rim curb (matching Diorama3DBuilder's 0.14x0.18 beveled curb)
## so cardinal curbs meet 45-degree chamfer curbs cleanly without sticking out into space.
static func emit_foundry_cliff_curb(
	st_iron: SurfaceTool,
	x0: float,
	x1: float,
	fy: float,
	z0: float,
	z1: float,
	face_dir: Vector2i,
	chamfer_mask: int,
	col: Color = Color(0.24, 0.26, 0.30, 1.0)
) -> void:
	if st_iron == null:
		return
	var c: float = CLIFF_CHAMFER
	if face_dir.y > 0:
		var a: float = (x0 + c) if (chamfer_mask & CHAMFER_SW) != 0 else (x0 - 0.01)
		var b: float = (x1 - c) if (chamfer_mask & CHAMFER_SE) != 0 else (x1 + 0.01)
		_emit_oriented_beveled_curb_box(st_iron, Vector3((a + b) * 0.5, fy - 0.055, z1 + 0.03), Vector3(maxf(0.12, b - a), 0.14, 0.18), Basis.IDENTITY, 0.032, col, 0.5)
	elif face_dir.y < 0:
		var a_n: float = (x0 + c) if (chamfer_mask & CHAMFER_NW) != 0 else (x0 - 0.01)
		var b_n: float = (x1 - c) if (chamfer_mask & CHAMFER_NE) != 0 else (x1 + 0.01)
		_emit_oriented_beveled_curb_box(st_iron, Vector3((a_n + b_n) * 0.5, fy - 0.055, z0 - 0.03), Vector3(maxf(0.12, b_n - a_n), 0.14, 0.18), Basis.IDENTITY, 0.032, col, 0.5)
	elif face_dir.x > 0:
		var a_e: float = (z0 + c) if (chamfer_mask & CHAMFER_NE) != 0 else (z0 - 0.01)
		var b_e: float = (z1 - c) if (chamfer_mask & CHAMFER_SE) != 0 else (z1 + 0.01)
		_emit_oriented_beveled_curb_box(st_iron, Vector3(x1 + 0.03, fy - 0.055, (a_e + b_e) * 0.5), Vector3(0.18, 0.14, maxf(0.12, b_e - a_e)), Basis.IDENTITY, 0.032, col, 0.5)
	else:
		var a_w: float = (z0 + c) if (chamfer_mask & CHAMFER_NW) != 0 else (z0 - 0.01)
		var b_w: float = (z1 - c) if (chamfer_mask & CHAMFER_SW) != 0 else (z1 + 0.01)
		_emit_oriented_beveled_curb_box(st_iron, Vector3(x0 - 0.03, fy - 0.055, (a_w + b_w) * 0.5), Vector3(0.18, 0.14, maxf(0.12, b_w - a_w)), Basis.IDENTITY, 0.032, col, 0.5)


static func _emit_mesh_uv_quad(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	nrm: Vector3,
	col: Color,
	uv0: Vector2,
	uv1: Vector2,
	uv2: Vector2,
	uv3: Vector2
) -> void:
	var check_n: Vector3 = (p2 - p0).cross(p1 - p0)
	if check_n.dot(nrm) < 0.0:
		var tp: Vector3 = p1; p1 = p3; p3 = tp
		var tuv: Vector2 = uv1; uv1 = uv3; uv3 = tuv
	var tan_q: Plane = _calc_tangent(p0, p1, p2, uv0, uv1, uv2, nrm)
	st.set_normal(nrm)
	st.set_tangent(tan_q)
	st.set_color(col)
	st.set_uv(uv0); st.add_vertex(p0)
	st.set_uv(uv1); st.add_vertex(p1)
	st.set_uv(uv2); st.add_vertex(p2)
	st.set_uv(uv0); st.add_vertex(p0)
	st.set_uv(uv2); st.add_vertex(p2)
	st.set_uv(uv3); st.add_vertex(p3)


static func _emit_oriented_beveled_curb_box(
	st: SurfaceTool,
	center: Vector3,
	sz: Vector3,
	rot: Basis,
	bevel: float,
	col: Color,
	uv_scale: float
) -> void:
	var ax: Vector3 = rot.x.normalized()
	var ay: Vector3 = rot.y.normalized()
	var az: Vector3 = rot.z.normalized()
	var hx_f: float = sz.x * 0.5
	var hy_f: float = sz.y * 0.5
	var hz_f: float = sz.z * 0.5
	var b: float = clampf(bevel, 0.006, minf(minf(hx_f, hz_f) * 0.42, hy_f * 0.65))
	var hx: Vector3 = ax * hx_f
	var hxi: Vector3 = ax * (hx_f - b)
	var hy_b: Vector3 = ay * (-hy_f)
	var hy_m: Vector3 = ay * (hy_f - b)
	var hy_t: Vector3 = ay * hy_f
	var hz: Vector3 = az * hz_f
	var hzi: Vector3 = az * (hz_f - b)

	var b00: Vector3 = center - hx + hy_b - hz
	var b10: Vector3 = center + hx + hy_b - hz
	var b11: Vector3 = center + hx + hy_b + hz
	var b01: Vector3 = center - hx + hy_b + hz
	var m00: Vector3 = center - hx + hy_m - hz
	var m10: Vector3 = center + hx + hy_m - hz
	var m11: Vector3 = center + hx + hy_m + hz
	var m01: Vector3 = center - hx + hy_m + hz
	var t00: Vector3 = center - hxi + hy_t - hzi
	var t10: Vector3 = center + hxi + hy_t - hzi
	var t11: Vector3 = center + hxi + hy_t + hzi
	var t01: Vector3 = center - hxi + hy_t + hzi

	var sc := Color(col.r * 0.90, col.g * 0.91, col.b * 0.95, col.a)
	var bc := Color(minf(1.0, col.r * 1.06), minf(1.0, col.g * 1.06), minf(1.0, col.b * 1.08), col.a)
	var ux: float = maxf(0.05, sz.x * uv_scale)
	var uy: float = maxf(0.05, (sz.y - b) * uv_scale)
	var uz: float = maxf(0.05, sz.z * uv_scale)
	var ub: float = maxf(0.02, b * uv_scale)

	_emit_mesh_uv_quad(st, t00, t10, t11, t01, ay, col, Vector2(0, 0), Vector2(ux, 0), Vector2(ux, uz), Vector2(0, uz))
	_emit_mesh_uv_quad(st, t01, t11, m11, m01, (ay + az).normalized(), bc, Vector2(0, 0), Vector2(ux, 0), Vector2(ux, ub), Vector2(0, ub))
	_emit_mesh_uv_quad(st, t10, t00, m00, m10, (ay - az).normalized(), bc, Vector2(0, 0), Vector2(ux, 0), Vector2(ux, ub), Vector2(0, ub))
	_emit_mesh_uv_quad(st, t11, t10, m10, m11, (ay + ax).normalized(), bc, Vector2(0, 0), Vector2(uz, 0), Vector2(uz, ub), Vector2(0, ub))
	_emit_mesh_uv_quad(st, t00, t01, m01, m00, (ay - ax).normalized(), bc, Vector2(0, 0), Vector2(uz, 0), Vector2(uz, ub), Vector2(0, ub))
	_emit_mesh_uv_quad(st, m01, m11, b11, b01, az, col, Vector2(0, 0), Vector2(ux, 0), Vector2(ux, uy), Vector2(0, uy))
	_emit_mesh_uv_quad(st, m10, m00, b00, b10, -az, sc, Vector2(0, 0), Vector2(ux, 0), Vector2(ux, uy), Vector2(0, uy))
	_emit_mesh_uv_quad(st, m11, m10, b10, b11, ax, sc, Vector2(0, 0), Vector2(uz, 0), Vector2(uz, uy), Vector2(0, uy))
	_emit_mesh_uv_quad(st, m00, m01, b01, b00, -ax, sc, Vector2(0, 0), Vector2(uz, 0), Vector2(uz, uy), Vector2(0, uy))


# ==============================================================================
# 4. Walkable Sub-Floor Slag Grates, Recessed Troughs & Beveled Iron Deck Curbs
# ==============================================================================

## Emits a 100% watertight 0.42m-deep dark soot-masonry sub-floor pit + sunken fy - 0.42m ember floor
## quad beneath walkable foundry_subfloor_grate.glb tiles (replaces the opaque flat st_floor_* quad).
static func emit_subfloor_slag_pit(
	st_pit_wall: SurfaceTool,
	st_grate_glow: SurfaceTool,
	x0: float,
	x1: float,
	fy: float,
	z0: float,
	z1: float
) -> void:
	var rim: float = 0.08
	var px0: float = x0 + rim
	var px1: float = x1 - rim
	var pz0: float = z0 + rim
	var pz1: float = z1 - rim
	var y_bot: float = fy - SUBFLOOR_PIT_DEPTH

	if st_pit_wall != null:
		var c_rim := Color(0.32, 0.31, 0.34, 1.0)
		var c_top := Color(0.24, 0.22, 0.24, 1.0)
		var c_bot := Color(0.42, 0.22, 0.13, 1.0)

		_emit_quad_world_vc(st_pit_wall, Vector3(x0, fy, z0), Vector3(x1, fy, z0), Vector3(px1, fy, pz0), Vector3(px0, fy, pz0), Vector3.UP, c_rim, c_rim, c_top, c_top, 0.165)
		_emit_quad_world_vc(st_pit_wall, Vector3(px0, fy, pz1), Vector3(px1, fy, pz1), Vector3(x1, fy, z1), Vector3(x0, fy, z1), Vector3.UP, c_top, c_top, c_rim, c_rim, 0.165)
		_emit_quad_world_vc(st_pit_wall, Vector3(x0, fy, z0), Vector3(px0, fy, pz0), Vector3(px0, fy, pz1), Vector3(x0, fy, z1), Vector3.UP, c_rim, c_top, c_top, c_rim, 0.165)
		_emit_quad_world_vc(st_pit_wall, Vector3(px1, fy, pz0), Vector3(x1, fy, z0), Vector3(x1, fy, z1), Vector3(px1, fy, pz1), Vector3.UP, c_top, c_rim, c_rim, c_top, 0.165)

		_emit_quad_world_vc(st_pit_wall, Vector3(px0, fy, pz0), Vector3(px1, fy, pz0), Vector3(px1, y_bot, pz0), Vector3(px0, y_bot, pz0), N_S, c_top, c_top, c_bot, c_bot, 0.25)
		_emit_quad_world_vc(st_pit_wall, Vector3(px1, fy, pz1), Vector3(px0, fy, pz1), Vector3(px0, y_bot, pz1), Vector3(px1, y_bot, pz1), N_N, c_top * 0.90, c_top * 0.90, c_bot, c_bot, 0.25)
		_emit_quad_world_vc(st_pit_wall, Vector3(px0, fy, pz1), Vector3(px0, fy, pz0), Vector3(px0, y_bot, pz0), Vector3(px0, y_bot, pz1), N_E, c_top * 0.94, c_top * 0.94, c_bot, c_bot, 0.25)
		_emit_quad_world_vc(st_pit_wall, Vector3(px1, fy, pz0), Vector3(px1, fy, pz1), Vector3(px1, y_bot, pz1), Vector3(px1, y_bot, pz0), N_W, c_top * 0.94, c_top * 0.94, c_bot, c_bot, 0.25)

	if st_grate_glow != null:
		_emit_mesh_uv_quad(
			st_grate_glow,
			Vector3(px0, y_bot, pz0), Vector3(px1, y_bot, pz0),
			Vector3(px1, y_bot, pz1), Vector3(px0, y_bot, pz1),
			Vector3.UP, Color.WHITE,
			Vector2(0.0, 0.0), Vector2(1.0, 0.0), Vector2(1.0, 1.0), Vector2(0.0, 1.0)
		)


## Splits a SLAG_CHANNEL or SPILLWAY_GUTTER host floor tile into two raised stone shoulders at `fy`
## flanking a `-0.20 m` sunken masonry channel trough (`fy - 0.20 m`) with battered inward cheek walls
## and watertight end bulkheads (set `open_neg` / `open_pos` true when adjacent channel tiles continue).
static func emit_recessed_channel_floor(
	st_f: SurfaceTool,
	st_wall: SurfaceTool,
	x0: float,
	x1: float,
	fy: float,
	z0: float,
	z1: float,
	axis_is_x: bool,
	fcols: Array,
	open_neg: bool = false,
	open_pos: bool = false
) -> void:
	var c_nw: Color = (fcols[0] as Color) if fcols.size() > 0 and fcols[0] is Color else Color.WHITE
	var c_ne: Color = (fcols[1] as Color) if fcols.size() > 1 and fcols[1] is Color else Color.WHITE
	var c_se: Color = (fcols[2] as Color) if fcols.size() > 2 and fcols[2] is Color else Color.WHITE
	var c_sw: Color = (fcols[3] as Color) if fcols.size() > 3 and fcols[3] is Color else Color.WHITE

	var hw_top: float = 0.48
	var hw_bot: float = 0.44
	var y_bed: float = fy - CHANNEL_RECESS_DEPTH
	var bed_tint := Color(0.46, 0.45, 0.50, 1.0)
	var cheek_top := Color(0.76, 0.77, 0.83, 1.0)
	var cheek_bot := Color(0.42, 0.43, 0.48, 1.0)
	var dst_wall: SurfaceTool = st_wall if st_wall != null else st_f

	if axis_is_x:
		var cz: float = (z0 + z1) * 0.5
		var zt0: float = cz - hw_top
		var zt1: float = cz + hw_top
		var zb0: float = cz - hw_bot
		var zb1: float = cz + hw_bot
		var t0: float = (zt0 - z0) / TILE_3D
		var t1: float = (zt1 - z0) / TILE_3D
		var c_w0: Color = c_nw.lerp(c_sw, t0)
		var c_e0: Color = c_ne.lerp(c_se, t0)
		var c_w1: Color = c_nw.lerp(c_sw, t1)
		var c_e1: Color = c_ne.lerp(c_se, t1)

		_emit_quad_world_vc(st_f, Vector3(x0, fy, z0), Vector3(x1, fy, z0), Vector3(x1, fy, zt0), Vector3(x0, fy, zt0), Vector3.UP, c_nw, c_ne, c_e0, c_w0, 0.165)
		_emit_quad_world_vc(st_f, Vector3(x0, fy, zt1), Vector3(x1, fy, zt1), Vector3(x1, fy, z1), Vector3(x0, fy, z1), Vector3.UP, c_w1, c_e1, c_se, c_sw, 0.165)
		_emit_quad_world_vc(
			st_f,
			Vector3(x0, y_bed, zb0), Vector3(x1, y_bed, zb0), Vector3(x1, y_bed, zb1), Vector3(x0, y_bed, zb1),
			Vector3.UP, c_w0 * bed_tint, c_e0 * bed_tint, c_e1 * bed_tint, c_w1 * bed_tint, 0.165
		)
		if dst_wall != null:
			_emit_quad_world_vc(dst_wall, Vector3(x0, fy, zt0), Vector3(x1, fy, zt0), Vector3(x1, y_bed, zb0), Vector3(x0, y_bed, zb0), Vector3(0.0, 0.20, 1.0).normalized(), cheek_top, cheek_top, cheek_bot, cheek_bot, 0.24)
			_emit_quad_world_vc(dst_wall, Vector3(x1, fy, zt1), Vector3(x0, fy, zt1), Vector3(x0, y_bed, zb1), Vector3(x1, y_bed, zb1), Vector3(0.0, 0.20, -1.0).normalized(), cheek_top * 0.90, cheek_top * 0.90, cheek_bot, cheek_bot, 0.24)
			if not open_neg:
				_emit_quad_world_vc(dst_wall, Vector3(x0, fy, zt1), Vector3(x0, fy, zt0), Vector3(x0, y_bed, zb0), Vector3(x0, y_bed, zb1), N_E, cheek_top * 0.88, cheek_top * 0.88, cheek_bot, cheek_bot, 0.24)
			if not open_pos:
				_emit_quad_world_vc(dst_wall, Vector3(x1, fy, zt0), Vector3(x1, fy, zt1), Vector3(x1, y_bed, zb1), Vector3(x1, y_bed, zb0), N_W, cheek_top * 0.88, cheek_top * 0.88, cheek_bot, cheek_bot, 0.24)
	else:
		var cx: float = (x0 + x1) * 0.5
		var xt0: float = cx - hw_top
		var xt1: float = cx + hw_top
		var xb0: float = cx - hw_bot
		var xb1: float = cx + hw_bot
		var tx0: float = (xt0 - x0) / TILE_3D
		var tx1: float = (xt1 - x0) / TILE_3D
		var c_n0: Color = c_nw.lerp(c_ne, tx0)
		var c_s0: Color = c_sw.lerp(c_se, tx0)
		var c_n1: Color = c_nw.lerp(c_ne, tx1)
		var c_s1: Color = c_sw.lerp(c_se, tx1)

		_emit_quad_world_vc(st_f, Vector3(x0, fy, z0), Vector3(xt0, fy, z0), Vector3(xt0, fy, z1), Vector3(x0, fy, z1), Vector3.UP, c_nw, c_n0, c_s0, c_sw, 0.165)
		_emit_quad_world_vc(st_f, Vector3(xt1, fy, z0), Vector3(x1, fy, z0), Vector3(x1, fy, z1), Vector3(xt1, fy, z1), Vector3.UP, c_n1, c_ne, c_se, c_s1, 0.165)
		_emit_quad_world_vc(
			st_f,
			Vector3(xb0, y_bed, z0), Vector3(xb1, y_bed, z0), Vector3(xb1, y_bed, z1), Vector3(xb0, y_bed, z1),
			Vector3.UP, c_n0 * bed_tint, c_n1 * bed_tint, c_s1 * bed_tint, c_s0 * bed_tint, 0.165
		)
		if dst_wall != null:
			_emit_quad_world_vc(dst_wall, Vector3(xt0, fy, z1), Vector3(xt0, fy, z0), Vector3(xb0, y_bed, z0), Vector3(xb0, y_bed, z1), Vector3(1.0, 0.20, 0.0).normalized(), cheek_top * 0.94, cheek_top * 0.94, cheek_bot, cheek_bot, 0.24)
			_emit_quad_world_vc(dst_wall, Vector3(xt1, fy, z0), Vector3(xt1, fy, z1), Vector3(xb1, y_bed, z1), Vector3(xb1, y_bed, z0), Vector3(-1.0, 0.20, 0.0).normalized(), cheek_top * 0.94, cheek_top * 0.94, cheek_bot, cheek_bot, 0.24)
			if not open_neg:
				_emit_quad_world_vc(dst_wall, Vector3(xt0, fy, z0), Vector3(xt1, fy, z0), Vector3(xb1, y_bed, z0), Vector3(xb0, y_bed, z0), N_S, cheek_top, cheek_top, cheek_bot, cheek_bot, 0.24)
			if not open_pos:
				_emit_quad_world_vc(dst_wall, Vector3(xt1, fy, z1), Vector3(xt0, fy, z1), Vector3(xb0, y_bed, z1), Vector3(xb1, y_bed, z1), N_N, cheek_top * 0.86, cheek_top * 0.86, cheek_bot, cheek_bot, 0.24)


static func _emit_brass_deck_bolt(st_brass: SurfaceTool, bx: float, y_deck: float, bz: float) -> void:
	var col_top := Color(0.72, 0.56, 0.28, 1.0)
	var col_side := Color(0.58, 0.44, 0.22, 1.0)
	var h: float = 0.015
	var r_bot: float = 0.030
	var r_top: float = 0.020
	var yb: float = y_deck - 0.001
	var yt: float = y_deck + h

	var t00 := Vector3(bx - r_top, yt, bz - r_top)
	var t10 := Vector3(bx + r_top, yt, bz - r_top)
	var t11 := Vector3(bx + r_top, yt, bz + r_top)
	var t01 := Vector3(bx - r_top, yt, bz + r_top)
	var b00 := Vector3(bx - r_bot, yb, bz - r_bot)
	var b10 := Vector3(bx + r_bot, yb, bz - r_bot)
	var b11 := Vector3(bx + r_bot, yb, bz + r_bot)
	var b01 := Vector3(bx - r_bot, yb, bz + r_bot)

	_emit_mesh_uv_quad(st_brass, t00, t10, t11, t01, Vector3.UP, col_top, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	_emit_mesh_uv_quad(st_brass, t01, t11, b11, b01, Vector3(0.0, 0.6, 0.8).normalized(), col_side, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	_emit_mesh_uv_quad(st_brass, t10, t00, b00, b10, Vector3(0.0, 0.6, -0.8).normalized(), col_side, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	_emit_mesh_uv_quad(st_brass, t11, t10, b10, b11, Vector3(0.8, 0.6, 0.0).normalized(), col_side, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
	_emit_mesh_uv_quad(st_brass, t00, t01, b01, b00, Vector3(-0.8, 0.6, 0.0).normalized(), col_side, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))


## Emits 0.036m-high sloped 45-degree cast-iron perimeter bevel aprons + corner antique-brass anchor
## bolts around raised Ch. V+ `iron_deck_plate` (`carpet_set` / `door_runner_segs`) islands.
static func emit_beveled_iron_deck_curbs(
	st_iron: SurfaceTool,
	st_brass: SurfaceTool,
	x0: float,
	x1: float,
	fy: float,
	z0: float,
	z1: float,
	has_w: bool,
	has_e: bool,
	has_n: bool,
	has_s: bool
) -> void:
	var y_top: float = fy + IRON_DECK_RISE
	var y_bot: float = fy - 0.003
	var w: float = 0.042
	var ox0: float = x0 if has_w else (x0 - w)
	var ox1: float = x1 if has_e else (x1 + w)
	var oz0: float = z0 if has_n else (z0 - w)
	var oz1: float = z1 if has_s else (z1 + w)

	if st_iron != null:
		var c_s := Color(0.32, 0.35, 0.41, 1.0)
		var c_n := Color(0.25, 0.27, 0.32, 1.0)
		var c_ew := Color(0.29, 0.31, 0.37, 1.0)
		var uv_sc: float = 0.50

		if not has_s:
			var n_bs := Vector3(0.0, 0.707107, 0.707107)
			_emit_mesh_uv_quad(
				st_iron,
				Vector3(x0, y_top, z1), Vector3(x1, y_top, z1),
				Vector3(ox1, y_bot, oz1), Vector3(ox0, y_bot, oz1),
				n_bs, c_s,
				Vector2(x0 * uv_sc, 0.0), Vector2(x1 * uv_sc, 0.0),
				Vector2(ox1 * uv_sc, 0.06), Vector2(ox0 * uv_sc, 0.06)
			)
		if not has_n:
			var n_bn := Vector3(0.0, 0.707107, -0.707107)
			_emit_mesh_uv_quad(
				st_iron,
				Vector3(x1, y_top, z0), Vector3(x0, y_top, z0),
				Vector3(ox0, y_bot, oz0), Vector3(ox1, y_bot, oz0),
				n_bn, c_n,
				Vector2(x1 * uv_sc, 0.0), Vector2(x0 * uv_sc, 0.0),
				Vector2(ox0 * uv_sc, 0.06), Vector2(ox1 * uv_sc, 0.06)
			)
		if not has_e:
			var n_be := Vector3(0.707107, 0.707107, 0.0)
			_emit_mesh_uv_quad(
				st_iron,
				Vector3(x1, y_top, z1), Vector3(x1, y_top, z0),
				Vector3(ox1, y_bot, oz0), Vector3(ox1, y_bot, oz1),
				n_be, c_ew,
				Vector2(z1 * uv_sc, 0.0), Vector2(z0 * uv_sc, 0.0),
				Vector2(oz0 * uv_sc, 0.06), Vector2(oz1 * uv_sc, 0.06)
			)
		if not has_w:
			var n_bw := Vector3(-0.707107, 0.707107, 0.0)
			_emit_mesh_uv_quad(
				st_iron,
				Vector3(x0, y_top, z0), Vector3(x0, y_top, z1),
				Vector3(ox0, y_bot, oz1), Vector3(ox0, y_bot, oz0),
				n_bw, c_ew,
				Vector2(z0 * uv_sc, 0.0), Vector2(z1 * uv_sc, 0.0),
				Vector2(oz1 * uv_sc, 0.06), Vector2(oz0 * uv_sc, 0.06)
			)

	if st_brass != null and (x1 - x0) >= 0.25 and (z1 - z0) >= 0.25:
		var bi: float = 0.075
		if not has_w and not has_n:
			_emit_brass_deck_bolt(st_brass, x0 + bi, y_top, z0 + bi)
		if not has_e and not has_n:
			_emit_brass_deck_bolt(st_brass, x1 - bi, y_top, z0 + bi)
		if not has_e and not has_s:
			_emit_brass_deck_bolt(st_brass, x1 - bi, y_top, z1 - bi)
		if not has_w and not has_s:
			_emit_brass_deck_bolt(st_brass, x0 + bi, y_top, z1 - bi)


# ==============================================================================
# 5. Zero-Dictionary Packed*Array L1-Cached 16x16 Chunk Shell Compiler (< 0.8 ms)
# ==============================================================================

const _TK_FLOOR: int = 0
const _TK_CHASM: int = 1
const _TK_RAMP: int = 2
const _TK_WALL_STD: int = 3
const _TK_WALL_OC: int = 4
const _TK_COL: int = 5
const _TK_WALL_OTHER: int = 6
const _TK_DOOR: int = 7
const _TK_BRIDGE: int = 8
const _TK_WALL_BREACHABLE: int = 9


## Builds a compact (~28 KB for 50x32) L1-cache-resident Packed*Array shell grid cache so 16x16 runtime
## chunk rebuilds via `compile_foundry_chunk_shell(...)` run in ~0.4-0.7 ms (well under the < 1.5 ms gate!).
## When a wall breaches or weak ledge collapses at runtime, call `update_shell_grid_cache_rect(...)` (~0.02 ms)
## on `(p.x - 2, p.y - 2, p.x + 3, p.y + 3)` before rebuilding affected chunks.
static func build_shell_grid_cache(
	map_w: int,
	map_h: int,
	is_foundry_chap: bool,
	wall_top_y_map: Dictionary,
	walls_d: Dictionary,
	chasms_d: Dictionary,
	elev_d: Dictionary,
	ramps_d: Dictionary,
	weak_ledges_d: Dictionary,
	doors_d: Dictionary,
	wooden_bridges_d: Dictionary,
	wall_hazards: Dictionary,
	lm_wall_set: Dictionary,
	dynamic_void_set: Dictionary = {},
	obs_boarding_set: Dictionary = {},
	grate_set: Dictionary = {}
) -> Dictionary:
	var n_tiles: int = map_w * map_h
	var v_stride: int = map_w + 1
	var n_verts: int = v_stride * (map_h + 1)

	var tile_kind := PackedByteArray(); tile_kind.resize(n_tiles)
	var wall_pack := PackedByteArray(); wall_pack.resize(n_tiles)
	var floor_pack := PackedByteArray(); floor_pack.resize(n_tiles)
	var tile_fy := PackedFloat32Array(); tile_fy.resize(n_tiles)
	var tile_top_y := PackedFloat32Array(); tile_top_y.resize(n_tiles)

	var corner_mx := PackedFloat32Array(); corner_mx.resize(n_verts)
	var corner_mz := PackedFloat32Array(); corner_mz.resize(n_verts)
	var corner_fy := PackedFloat32Array(); corner_fy.resize(n_verts)
	var corner_hf := PackedByteArray(); corner_hf.resize(n_verts)

	var cache := {
		"map_w": map_w,
		"map_h": map_h,
		"is_foundry_chap": is_foundry_chap,
		"tile_kind": tile_kind,
		"wall_pack": wall_pack,
		"floor_pack": floor_pack,
		"tile_fy": tile_fy,
		"tile_top_y": tile_top_y,
		"corner_mx": corner_mx,
		"corner_mz": corner_mz,
		"corner_fy": corner_fy,
		"corner_hf": corner_hf,
		"isolated_col_set": {},
	}
	update_shell_grid_cache_rect(
		cache, 0, 0, map_w, map_h,
		wall_top_y_map, walls_d, chasms_d, elev_d, ramps_d, weak_ledges_d,
		doors_d, wooden_bridges_d, wall_hazards, lm_wall_set,
		dynamic_void_set, obs_boarding_set, grate_set
	)
	return cache


## Incrementally refreshes `[rx0..rx1) x [ry0..ry1)` (plus 1-tile neighbor pack & corner miter halo)
## inside an existing `grid_cache` in ~0.02 ms on runtime wall breach or weak-ledge collapse.
static func update_shell_grid_cache_rect(
	cache: Dictionary,
	rx0: int,
	ry0: int,
	rx1: int,
	ry1: int,
	wall_top_y_map: Dictionary,
	walls_d: Dictionary,
	chasms_d: Dictionary,
	elev_d: Dictionary,
	ramps_d: Dictionary,
	weak_ledges_d: Dictionary,
	doors_d: Dictionary,
	wooden_bridges_d: Dictionary,
	wall_hazards: Dictionary,
	lm_wall_set: Dictionary,
	dynamic_void_set: Dictionary = {},
	obs_boarding_set: Dictionary = {},
	grate_set: Dictionary = {}
) -> void:
	var map_w: int = int(cache["map_w"])
	var map_h: int = int(cache["map_h"])
	var is_foundry: bool = bool(cache["is_foundry_chap"])
	var tile_kind: PackedByteArray = cache["tile_kind"] as PackedByteArray
	var wall_pack: PackedByteArray = cache["wall_pack"] as PackedByteArray
	var floor_pack: PackedByteArray = cache["floor_pack"] as PackedByteArray
	var tile_fy: PackedFloat32Array = cache["tile_fy"] as PackedFloat32Array
	var tile_top_y: PackedFloat32Array = cache["tile_top_y"] as PackedFloat32Array
	var corner_mx: PackedFloat32Array = cache["corner_mx"] as PackedFloat32Array
	var corner_mz: PackedFloat32Array = cache["corner_mz"] as PackedFloat32Array
	var corner_fy: PackedFloat32Array = cache["corner_fy"] as PackedFloat32Array
	var corner_hf: PackedByteArray = cache["corner_hf"] as PackedByteArray
	var col_set: Dictionary = cache["isolated_col_set"] as Dictionary

	var ax0: int = maxi(0, rx0 - 1)
	var ay0: int = maxi(0, ry0 - 1)
	var ax1: int = mini(map_w, rx1 + 1)
	var ay1: int = mini(map_h, ry1 + 1)
	var has_dyn: bool = not dynamic_void_set.is_empty()
	var has_wb: bool = not wooden_bridges_d.is_empty()
	var has_doors: bool = not doors_d.is_empty()

	# Pass 1: Tile kind + base/top elevations
	for y in range(ay0, ay1):
		var row_off: int = y * map_w
		for x in range(ax0, ax1):
			var idx: int = row_off + x
			var p := Vector2i(x, y)
			if walls_d.has(p):
				var wht_v: Variant = wall_top_y_map.get(p)
				if wht_v == null:
					var wk_o: Variant = walls_d.get(p)
					if wk_o == "CRACKED_WALL" or wk_o == "PORTCULLIS" or wk_o == "PORTCULLIS_GATE":
						tile_kind[idx] = _TK_WALL_BREACHABLE
						var ev_bw: int = int(elev_d.get(p, 1))
						tile_fy[idx] = 0.0 if ev_bw <= 0 else float(4 if ev_bw > 4 else ev_bw) * ELEV_STEP_Y
					else:
						tile_kind[idx] = _TK_WALL_OTHER
					col_set.erase(p)
					continue
				var wht: Vector3 = wht_v as Vector3
				tile_fy[idx] = wht.x
				tile_top_y[idx] = wht.y
				if wht.z > 0.5:
					tile_kind[idx] = _TK_WALL_OC
					col_set.erase(p)
				elif is_foundry and is_isolated_column_tile(p, map_w, map_h, true, false, walls_d, chasms_d, doors_d, wall_hazards, lm_wall_set, dynamic_void_set):
					tile_kind[idx] = _TK_COL
					col_set[p] = true
				else:
					tile_kind[idx] = _TK_WALL_STD
					col_set.erase(p)
				continue
			col_set.erase(p)
			var ev: int = int(elev_d.get(p, 1))
			tile_fy[idx] = 0.0 if ev <= 0 else float(4 if ev > 4 else ev) * ELEV_STEP_Y
			if has_wb and wooden_bridges_d.has(p):
				tile_kind[idx] = _TK_BRIDGE
			elif chasms_d.has(p) or (has_dyn and dynamic_void_set.has(p)):
				tile_kind[idx] = _TK_CHASM
			elif ramps_d.has(p):
				tile_kind[idx] = _TK_RAMP
			elif has_doors and doors_d.has(p):
				tile_kind[idx] = _TK_DOOR
			else:
				tile_kind[idx] = _TK_FLOOR

	# Pass 2: Wall chamfer/interior-4wall pack & floor chasm-edge/chamfer pack
	var bx0: int = maxi(0, ax0 - 1)
	var by0: int = maxi(0, ay0 - 1)
	var bx1: int = mini(map_w, ax1 + 1)
	var by1: int = mini(map_h, ay1 + 1)
	for y in range(by0, by1):
		var row_off: int = y * map_w
		for x in range(bx0, bx1):
			var idx: int = row_off + x
			var tk: int = tile_kind[idx]
			if tk == _TK_WALL_STD or tk == _TK_WALL_OC:
				var p_w := Vector2i(x, y)
				var wp_bits: int = 0
				if walls_d.get(p_w) == "MOSS_WALL":
					wp_bits |= 0x40
				var wm: int = 0
				if is_foundry:
					wm = get_wall_corner_chamfers(p_w, map_w, map_h, true, walls_d, doors_d, wall_hazards, lm_wall_set)
					wp_bits |= (wm & 0x0F)
				if wm == 0 and x > 0 and x + 1 < map_w and y > 0 and y + 1 < map_h:
					var ks: int = tile_kind[idx + map_w]
					var kn: int = tile_kind[idx - map_w]
					var ke: int = tile_kind[idx + 1]
					var kw: int = tile_kind[idx - 1]
					if (ks == _TK_WALL_STD or ks == _TK_WALL_OC) and (kn == _TK_WALL_STD or kn == _TK_WALL_OC) and (ke == _TK_WALL_STD or ke == _TK_WALL_OC) and (kw == _TK_WALL_STD or kw == _TK_WALL_OC):
						var my_top_lim: float = tile_top_y[idx] - 0.02
						if tile_top_y[idx + map_w] >= my_top_lim and tile_top_y[idx - map_w] >= my_top_lim and tile_top_y[idx + 1] >= my_top_lim and tile_top_y[idx - 1] >= my_top_lim:
							wp_bits |= 0x80
					if ks == _TK_COL or kn == _TK_COL or ke == _TK_COL or kw == _TK_COL:
						wp_bits |= 0x20
				elif x <= 0 or x + 1 >= map_w or y <= 0 or y + 1 >= map_h:
					var has_adj_c: bool = false
					if y + 1 < map_h and tile_kind[idx + map_w] == _TK_COL: has_adj_c = true
					elif y > 0 and tile_kind[idx - map_w] == _TK_COL: has_adj_c = true
					elif x + 1 < map_w and tile_kind[idx + 1] == _TK_COL: has_adj_c = true
					elif x > 0 and tile_kind[idx - 1] == _TK_COL: has_adj_c = true
					if has_adj_c:
						wp_bits |= 0x20
				else:
					if tile_kind[idx + map_w] == _TK_COL or tile_kind[idx - map_w] == _TK_COL or tile_kind[idx + 1] == _TK_COL or tile_kind[idx - 1] == _TK_COL:
						wp_bits |= 0x20
				wall_pack[idx] = wp_bits
				floor_pack[idx] = 0
			elif tk == _TK_FLOOR or tk == _TK_DOOR or tk == _TK_BRIDGE:
				if tk == _TK_BRIDGE:
					wall_pack[idx] = 0
					floor_pack[idx] = 0
					continue
				var fp_bits: int = 0
				var ks_f: int = tile_kind[idx + map_w] if (y + 1 < map_h) else -1
				var kn_f: int = tile_kind[idx - map_w] if (y > 0) else -1
				var ke_f: int = tile_kind[idx + 1] if (x + 1 < map_w) else -1
				var kw_f: int = tile_kind[idx - 1] if (x > 0) else -1
				var ch_s: bool = (ks_f == _TK_CHASM or ks_f == _TK_BRIDGE)
				var ch_n: bool = (kn_f == _TK_CHASM or kn_f == _TK_BRIDGE)
				var ch_e: bool = (ke_f == _TK_CHASM or ke_f == _TK_BRIDGE)
				var ch_w: bool = (kw_f == _TK_CHASM or kw_f == _TK_BRIDGE)
				if ch_s: fp_bits |= 0x10
				if ch_n: fp_bits |= 0x20
				if ch_e: fp_bits |= 0x40
				if ch_w: fp_bits |= 0x80
				if is_foundry and tk == _TK_FLOOR and (ch_w or ch_e) and (ch_n or ch_s):
					var fm: int = get_floor_chasm_chamfers(Vector2i(x, y), map_w, map_h, true, walls_d, chasms_d, dynamic_void_set, ramps_d, weak_ledges_d, doors_d, wooden_bridges_d, obs_boarding_set, grate_set)
					fp_bits |= (fm & 0x0F)
				floor_pack[idx] = fp_bits
				wall_pack[idx] = 0
			else:
				wall_pack[idx] = 0
				floor_pack[idx] = 0

	# Pass 3: Grid-corner cliff miter vectors purely from flat tile_kind & tile_fy arrays (0 Dictionary lookups!)
	var v_stride: int = map_w + 1
	var gx0: int = maxi(0, bx0)
	var gz0: int = maxi(0, by0)
	var gx1: int = mini(map_w, bx1) + 1
	var gz1: int = mini(map_h, by1) + 1
	for gz in range(gz0, gz1):
		var v_row: int = gz * v_stride
		var in_z0: bool = (gz - 1 >= 0 and gz - 1 < map_h)
		var in_z1: bool = (gz >= 0 and gz < map_h)
		var r_z0: int = (gz - 1) * map_w
		var r_z1: int = gz * map_w
		for gx in range(gx0, gx1):
			var vi: int = v_row + gx
			var in_x0: bool = (gx - 1 >= 0 and gx - 1 < map_w)
			var in_x1: bool = (gx >= 0 and gx < map_w)
			var sum_x: float = 0.0
			var sum_z: float = 0.0
			var chasm_cnt: int = 0
			var lock_v: bool = false
			var min_fy: float = 0.0
			var max_fy: float = 0.0
			var hf: bool = false

			# Q0: NW (gx-1, gz-1)
			if not (in_x0 and in_z0):
				sum_x -= 1.0; sum_z -= 1.0; chasm_cnt += 1
			else:
				var i0: int = r_z0 + (gx - 1)
				var k0: int = tile_kind[i0]
				if k0 == _TK_CHASM:
					sum_x -= 1.0; sum_z -= 1.0; chasm_cnt += 1
				elif k0 == _TK_FLOOR:
					var f0: float = tile_fy[i0]
					min_fy = f0; max_fy = f0; hf = true
				elif k0 == _TK_BRIDGE:
					lock_v = true
					var fb0: float = tile_fy[i0]
					min_fy = fb0; max_fy = fb0; hf = true
				else:
					lock_v = true

			# Q1: NE (gx, gz-1)
			if not (in_x1 and in_z0):
				sum_x += 1.0; sum_z -= 1.0; chasm_cnt += 1
			else:
				var i1: int = r_z0 + gx
				var k1: int = tile_kind[i1]
				if k1 == _TK_CHASM:
					sum_x += 1.0; sum_z -= 1.0; chasm_cnt += 1
				elif k1 == _TK_FLOOR:
					var f1: float = tile_fy[i1]
					if not hf: min_fy = f1; max_fy = f1; hf = true
					else:
						if f1 < min_fy: min_fy = f1
						if f1 > max_fy: max_fy = f1
				elif k1 == _TK_BRIDGE:
					lock_v = true
					var fb1: float = tile_fy[i1]
					if not hf: min_fy = fb1; max_fy = fb1; hf = true
					else:
						if fb1 < min_fy: min_fy = fb1
						if fb1 > max_fy: max_fy = fb1
				else:
					lock_v = true

			# Q2: SE (gx, gz)
			if not (in_x1 and in_z1):
				sum_x += 1.0; sum_z += 1.0; chasm_cnt += 1
			else:
				var i2: int = r_z1 + gx
				var k2: int = tile_kind[i2]
				if k2 == _TK_CHASM:
					sum_x += 1.0; sum_z += 1.0; chasm_cnt += 1
				elif k2 == _TK_FLOOR:
					var f2: float = tile_fy[i2]
					if not hf: min_fy = f2; max_fy = f2; hf = true
					else:
						if f2 < min_fy: min_fy = f2
						if f2 > max_fy: max_fy = f2
				elif k2 == _TK_BRIDGE:
					lock_v = true
					var fb2: float = tile_fy[i2]
					if not hf: min_fy = fb2; max_fy = fb2; hf = true
					else:
						if fb2 < min_fy: min_fy = fb2
						if fb2 > max_fy: max_fy = fb2
				else:
					lock_v = true

			# Q3: SW (gx-1, gz)
			if not (in_x0 and in_z1):
				sum_x -= 1.0; sum_z += 1.0; chasm_cnt += 1
			else:
				var i3: int = r_z1 + (gx - 1)
				var k3: int = tile_kind[i3]
				if k3 == _TK_CHASM:
					sum_x -= 1.0; sum_z += 1.0; chasm_cnt += 1
				elif k3 == _TK_FLOOR:
					var f3: float = tile_fy[i3]
					if not hf: min_fy = f3; max_fy = f3; hf = true
					else:
						if f3 < min_fy: min_fy = f3
						if f3 > max_fy: max_fy = f3
				elif k3 == _TK_BRIDGE:
					lock_v = true
					var fb3: float = tile_fy[i3]
					if not hf: min_fy = fb3; max_fy = fb3; hf = true
					else:
						if fb3 < min_fy: min_fy = fb3
						if fb3 > max_fy: max_fy = fb3
				else:
					lock_v = true

			corner_fy[vi] = min_fy
			corner_hf[vi] = 1 if hf else 0
			if max_fy - min_fy > 0.05 or lock_v or chasm_cnt <= 0 or chasm_cnt >= 4:
				corner_mx[vi] = 0.0
				corner_mz[vi] = 0.0
			else:
				var len2: float = sum_x * sum_x + sum_z * sum_z
				if len2 < 0.0001:
					corner_mx[vi] = 0.0
					corner_mz[vi] = 0.0
				else:
					var sc: float = (0.72 if chasm_cnt == 1 else 1.0) / sqrt(len2)
					corner_mx[vi] = sum_x * sc
					corner_mz[vi] = sum_z * sc

	# Write mutated CoW Packed*Arrays back into cache Dictionary!
	cache["tile_kind"] = tile_kind
	cache["wall_pack"] = wall_pack
	cache["floor_pack"] = floor_pack
	cache["tile_fy"] = tile_fy
	cache["tile_top_y"] = tile_top_y
	cache["corner_mx"] = corner_mx
	cache["corner_mz"] = corner_mz
	cache["corner_fy"] = corner_fy
	cache["corner_hf"] = corner_hf


## Ultra-fast (< 0.8 ms worst chunk) 16x16 Foundry chunk shell compiler driven by `grid_cache`.
## Emits bit-identical chamfered walls, 4-to-8-gon wall caps, isolated column foundations, and
## 100% watertight 3-tier battered & chamfered volcanic basalt chasm cliffs across `[tx0..tx1) x [ty0..ty1)`.
## Returns Vector3i(1 if has_walls else 0, 1 if has_caps else 0, 1 if has_cliffs else 0).
static func compile_foundry_chunk_shell(
	st_walls: SurfaceTool,
	st_wall_caps: SurfaceTool,
	st_cliffs: SurfaceTool,
	tx0: int,
	ty0: int,
	tx1: int,
	ty1: int,
	grid_cache: Dictionary,
	wall_top_y_map: Dictionary,
	walls_d: Dictionary,
	chasms_d: Dictionary,
	elev_d: Dictionary,
	dynamic_void_set: Dictionary = {},
	doors_d: Dictionary = {},
	wall_hazards: Dictionary = {},
	lm_wall_set: Dictionary = {}
) -> Vector3i:
	var map_w: int = int(grid_cache["map_w"])
	var map_h: int = int(grid_cache["map_h"])
	var v_stride: int = map_w + 1
	var tile_kind: PackedByteArray = grid_cache["tile_kind"] as PackedByteArray
	var wall_pack: PackedByteArray = grid_cache["wall_pack"] as PackedByteArray
	var floor_pack: PackedByteArray = grid_cache["floor_pack"] as PackedByteArray
	var tile_fy: PackedFloat32Array = grid_cache["tile_fy"] as PackedFloat32Array
	var tile_top_y: PackedFloat32Array = grid_cache["tile_top_y"] as PackedFloat32Array
	var corner_mx: PackedFloat32Array = grid_cache["corner_mx"] as PackedFloat32Array
	var corner_mz: PackedFloat32Array = grid_cache["corner_mz"] as PackedFloat32Array
	var corner_fy: PackedFloat32Array = grid_cache["corner_fy"] as PackedFloat32Array
	var corner_hf: PackedByteArray = grid_cache["corner_hf"] as PackedByteArray
	var col_set: Dictionary = grid_cache["isolated_col_set"] as Dictionary

	const COL_STD := Color(0.95, 0.96, 1.0)
	const COL_OC := Color(0.62, 0.65, 0.74)
	const COL_MOSS := Color(0.84, 0.96, 0.86)
	const CAP_STD := Color(0.055, 0.060, 0.075)
	const CAP_OC := Color(0.025, 0.028, 0.038)
	const CLIFF_S := Color(0.84, 0.87, 0.94)
	const CLIFF_N := Color(0.84 * 0.88, 0.87 * 0.88, 0.94 * 0.88, 1.0)
	const CLIFF_EW := Color(0.84 * 0.92, 0.87 * 0.92, 0.94 * 0.92, 1.0)
	const M_COS22: float = 0.92387953
	const M_SIN22: float = 0.38268343

	var has_walls: bool = false
	var has_caps: bool = false
	var has_cliffs: bool = false

	st_wall_caps.set_normal(Vector3.UP)
	st_wall_caps.set_tangent(TAN_UP)

	for y in range(ty0, ty1):
		var z0: float = float(y) * 2.0
		var z1: float = z0 + 2.0
		var cv0: float = z0 * 0.18
		var cv1: float = z1 * 0.18
		var row_off: int = y * map_w
		var vr0: int = y * v_stride
		var vr1: int = (y + 1) * v_stride

		for x in range(tx0, tx1):
			var idx: int = row_off + x
			var tk: int = tile_kind[idx]
			if tk == _TK_FLOOR or tk == _TK_DOOR:
				var fp: int = floor_pack[idx]
				if fp == 0:
					continue
				has_cliffs = true
				var fy: float = tile_fy[idx]
				var fm: int = fp & 0x0F
				var x0: float = float(x) * 2.0
				var x1: float = x0 + 2.0
				if (fp & 0x10) != 0:
					var lx_s: float; var lmx_s: float; var lmz_s: float; var lfy_s: float = fy
					if (fm & CHAMFER_SW) != 0:
						lx_s = x0 + CLIFF_CHAMFER; lmx_s = -M_SIN22; lmz_s = M_COS22
					else:
						var vsl: int = vr1 + x
						lx_s = x0; lmx_s = corner_mx[vsl]; lmz_s = corner_mz[vsl]
						if corner_hf[vsl] != 0: lfy_s = corner_fy[vsl]
					var rx_s: float; var rmx_s: float; var rmz_s: float; var rfy_s: float = fy
					if (fm & CHAMFER_SE) != 0:
						rx_s = x1 - CLIFF_CHAMFER; rmx_s = M_SIN22; rmz_s = M_COS22
					else:
						var vsr: int = vr1 + x + 1
						rx_s = x1; rmx_s = corner_mx[vsr]; rmz_s = corner_mz[vsr]
						if corner_hf[vsr] != 0: rfy_s = corner_fy[vsr]
					_emit_3tier_cliff_strip(st_cliffs, lx_s, z1, lmx_s, lmz_s, lfy_s, rx_s, z1, rmx_s, rmz_s, rfy_s, fy, N_S, CLIFF_S)
				if (fp & 0x20) != 0:
					var lx_n: float; var lmx_n: float; var lmz_n: float; var lfy_n: float = fy
					if (fm & CHAMFER_NE) != 0:
						lx_n = x1 - CLIFF_CHAMFER; lmx_n = M_SIN22; lmz_n = -M_COS22
					else:
						var vnl: int = vr0 + x + 1
						lx_n = x1; lmx_n = corner_mx[vnl]; lmz_n = corner_mz[vnl]
						if corner_hf[vnl] != 0: lfy_n = corner_fy[vnl]
					var rx_n: float; var rmx_n: float; var rmz_n: float; var rfy_n: float = fy
					if (fm & CHAMFER_NW) != 0:
						rx_n = x0 + CLIFF_CHAMFER; rmx_n = -M_SIN22; rmz_n = -M_COS22
					else:
						var vnr: int = vr0 + x
						rx_n = x0; rmx_n = corner_mx[vnr]; rmz_n = corner_mz[vnr]
						if corner_hf[vnr] != 0: rfy_n = corner_fy[vnr]
					_emit_3tier_cliff_strip(st_cliffs, lx_n, z0, lmx_n, lmz_n, lfy_n, rx_n, z0, rmx_n, rmz_n, rfy_n, fy, N_N, CLIFF_N)
				if (fp & 0x40) != 0:
					var lz_e: float; var lmx_e: float; var lmz_e: float; var lfy_e: float = fy
					if (fm & CHAMFER_SE) != 0:
						lz_e = z1 - CLIFF_CHAMFER; lmx_e = M_COS22; lmz_e = M_SIN22
					else:
						var vel: int = vr1 + x + 1
						lz_e = z1; lmx_e = corner_mx[vel]; lmz_e = corner_mz[vel]
						if corner_hf[vel] != 0: lfy_e = corner_fy[vel]
					var rz_e: float; var rmx_e: float; var rmz_e: float; var rfy_e: float = fy
					if (fm & CHAMFER_NE) != 0:
						rz_e = z0 + CLIFF_CHAMFER; rmx_e = M_COS22; rmz_e = -M_SIN22
					else:
						var ver: int = vr0 + x + 1
						rz_e = z0; rmx_e = corner_mx[ver]; rmz_e = corner_mz[ver]
						if corner_hf[ver] != 0: rfy_e = corner_fy[ver]
					_emit_3tier_cliff_strip(st_cliffs, x1, lz_e, lmx_e, lmz_e, lfy_e, x1, rz_e, rmx_e, rmz_e, rfy_e, fy, N_E, CLIFF_EW)
				if (fp & 0x80) != 0:
					var lz_w: float; var lmx_w: float; var lmz_w: float; var lfy_w: float = fy
					if (fm & CHAMFER_NW) != 0:
						lz_w = z0 + CLIFF_CHAMFER; lmx_w = -M_COS22; lmz_w = -M_SIN22
					else:
						var vwl: int = vr0 + x
						lz_w = z0; lmx_w = corner_mx[vwl]; lmz_w = corner_mz[vwl]
						if corner_hf[vwl] != 0: lfy_w = corner_fy[vwl]
					var rz_w: float; var rmx_w: float; var rmz_w: float; var rfy_w: float = fy
					if (fm & CHAMFER_SW) != 0:
						rz_w = z1 - CLIFF_CHAMFER; rmx_w = -M_COS22; rmz_w = M_SIN22
					else:
						var vwr: int = vr1 + x
						rz_w = z1; rmx_w = corner_mx[vwr]; rmz_w = corner_mz[vwr]
						if corner_hf[vwr] != 0: rfy_w = corner_fy[vwr]
					_emit_3tier_cliff_strip(st_cliffs, x0, lz_w, lmx_w, lmz_w, lfy_w, x0, rz_w, rmx_w, rmz_w, rfy_w, fy, N_W, CLIFF_EW)
				if fm != 0:
					if (fm & CHAMFER_NW) != 0:
						emit_battered_cliff_chamfer(st_cliffs, null, -1, -1, x0, x1, fy, z0, z1, CLIFF_S)
					if (fm & CHAMFER_NE) != 0:
						emit_battered_cliff_chamfer(st_cliffs, null, 1, -1, x0, x1, fy, z0, z1, CLIFF_S)
					if (fm & CHAMFER_SE) != 0:
						emit_battered_cliff_chamfer(st_cliffs, null, 1, 1, x0, x1, fy, z0, z1, CLIFF_S)
					if (fm & CHAMFER_SW) != 0:
						emit_battered_cliff_chamfer(st_cliffs, null, -1, 1, x0, x1, fy, z0, z1, CLIFF_S)
				continue

			if tk == _TK_WALL_STD or tk == _TK_WALL_OC:
				var wp: int = wall_pack[idx]
				var top_y: float = tile_top_y[idx]
				var x0w: float = float(x) * 2.0
				var x1w: float = x0w + 2.0
				var is_oc: bool = (tk == _TK_WALL_OC)
				var ccol: Color = CAP_OC if is_oc else CAP_STD
				var cu0: float = x0w * 0.18
				var cu1: float = x1w * 0.18
				has_caps = true
				if (wp & 0x80) != 0:
					st_wall_caps.set_color(ccol)
					st_wall_caps.set_uv(Vector2(cu0, cv0)); st_wall_caps.add_vertex(Vector3(x0w, top_y, z0))
					st_wall_caps.set_uv(Vector2(cu1, cv0)); st_wall_caps.add_vertex(Vector3(x1w, top_y, z0))
					st_wall_caps.set_uv(Vector2(cu1, cv1)); st_wall_caps.add_vertex(Vector3(x1w, top_y, z1))
					st_wall_caps.set_uv(Vector2(cu0, cv0)); st_wall_caps.add_vertex(Vector3(x0w, top_y, z0))
					st_wall_caps.set_uv(Vector2(cu1, cv1)); st_wall_caps.add_vertex(Vector3(x1w, top_y, z1))
					st_wall_caps.set_uv(Vector2(cu0, cv1)); st_wall_caps.add_vertex(Vector3(x0w, top_y, z1))
					continue
				var wcol: Color = COL_OC if is_oc else (COL_MOSS if (wp & 0x40) != 0 else COL_STD)
				# Zero-Dictionary fast inline path for ALL unchamfered non-column-adjacent walls (~90% of remaining walls!):
				if (wp & 0x2F) == 0:
					st_wall_caps.set_color(ccol)
					st_wall_caps.set_uv(Vector2(cu0, cv0)); st_wall_caps.add_vertex(Vector3(x0w, top_y, z0))
					st_wall_caps.set_uv(Vector2(cu1, cv0)); st_wall_caps.add_vertex(Vector3(x1w, top_y, z0))
					st_wall_caps.set_uv(Vector2(cu1, cv1)); st_wall_caps.add_vertex(Vector3(x1w, top_y, z1))
					st_wall_caps.set_uv(Vector2(cu0, cv0)); st_wall_caps.add_vertex(Vector3(x0w, top_y, z0))
					st_wall_caps.set_uv(Vector2(cu1, cv1)); st_wall_caps.add_vertex(Vector3(x1w, top_y, z1))
					st_wall_caps.set_uv(Vector2(cu0, cv1)); st_wall_caps.add_vertex(Vector3(x0w, top_y, z1))
					# South
					var ks_u: int = tile_kind[idx + map_w] if (y + 1 < map_h) else _TK_CHASM
					if ks_u == _TK_WALL_STD or ks_u == _TK_WALL_OC:
						var ats_u: float = tile_top_y[idx + map_w]
						if ats_u < top_y - 0.02:
							has_walls = true
							_emit_wall_face_ortho(st_walls, Vector3(x0w, top_y, z1), Vector3(x1w, top_y, z1), Vector3(x1w, ats_u - 0.08, z1), Vector3(x0w, ats_u - 0.08, z1), N_S, wcol * 0.86, 0.22)
					elif ks_u == _TK_WALL_OTHER:
						has_walls = true
						var sbs_u: float = top_y - WALL_H * 1.45
						_emit_wall_face_ortho(st_walls, Vector3(x0w, top_y, z1), Vector3(x1w, top_y, z1), Vector3(x1w, sbs_u, z1), Vector3(x0w, sbs_u, z1), N_S, wcol * 0.86, 0.22)
					else:
						has_walls = true
						var bs_u: float = CHASM_DEPTH if (ks_u == _TK_CHASM or ks_u == _TK_BRIDGE) else (tile_fy[idx + map_w] - 0.15)
						_emit_wall_face_ortho(st_walls, Vector3(x0w, top_y, z1), Vector3(x1w, top_y, z1), Vector3(x1w, bs_u, z1), Vector3(x0w, bs_u, z1), N_S, wcol, 0.22)
					# North
					var kn_u: int = tile_kind[idx - map_w] if (y > 0) else _TK_CHASM
					if kn_u == _TK_WALL_STD or kn_u == _TK_WALL_OC:
						var atn_u: float = tile_top_y[idx - map_w]
						if atn_u < top_y - 0.02:
							has_walls = true
							_emit_wall_face_ortho(st_walls, Vector3(x1w, top_y, z0), Vector3(x0w, top_y, z0), Vector3(x0w, atn_u - 0.08, z0), Vector3(x1w, atn_u - 0.08, z0), N_N, wcol * 0.80, 0.22)
					elif kn_u == _TK_WALL_OTHER:
						has_walls = true
						var sbn_u: float = top_y - WALL_H * 1.45
						_emit_wall_face_ortho(st_walls, Vector3(x1w, top_y, z0), Vector3(x0w, top_y, z0), Vector3(x0w, sbn_u, z0), Vector3(x1w, sbn_u, z0), N_N, wcol * 0.80, 0.22)
					else:
						has_walls = true
						var bn_u: float = CHASM_DEPTH if (kn_u == _TK_CHASM or kn_u == _TK_BRIDGE) else (tile_fy[idx - map_w] - 0.15)
						_emit_wall_face_ortho(st_walls, Vector3(x1w, top_y, z0), Vector3(x0w, top_y, z0), Vector3(x0w, bn_u, z0), Vector3(x1w, bn_u, z0), N_N, wcol * 0.92, 0.22)
					# East
					var ke_u: int = tile_kind[idx + 1] if (x + 1 < map_w) else _TK_CHASM
					if ke_u == _TK_WALL_STD or ke_u == _TK_WALL_OC:
						var ate_u: float = tile_top_y[idx + 1]
						if ate_u < top_y - 0.02:
							has_walls = true
							_emit_wall_face_ortho(st_walls, Vector3(x1w, top_y, z1), Vector3(x1w, top_y, z0), Vector3(x1w, ate_u - 0.08, z0), Vector3(x1w, ate_u - 0.08, z1), N_E, wcol * 0.84, 0.22)
					elif ke_u == _TK_WALL_OTHER:
						has_walls = true
						var sbe_u: float = top_y - WALL_H * 1.45
						_emit_wall_face_ortho(st_walls, Vector3(x1w, top_y, z1), Vector3(x1w, top_y, z0), Vector3(x1w, sbe_u, z0), Vector3(x1w, sbe_u, z1), N_E, wcol * 0.84, 0.22)
					else:
						has_walls = true
						var be_u: float = CHASM_DEPTH if (ke_u == _TK_CHASM or ke_u == _TK_BRIDGE) else (tile_fy[idx + 1] - 0.15)
						_emit_wall_face_ortho(st_walls, Vector3(x1w, top_y, z1), Vector3(x1w, top_y, z0), Vector3(x1w, be_u, z0), Vector3(x1w, be_u, z1), N_E, wcol * 0.94, 0.22)
					# West
					var kw_u: int = tile_kind[idx - 1] if (x > 0) else _TK_CHASM
					if kw_u == _TK_WALL_STD or kw_u == _TK_WALL_OC:
						var atw_u: float = tile_top_y[idx - 1]
						if atw_u < top_y - 0.02:
							has_walls = true
							_emit_wall_face_ortho(st_walls, Vector3(x0w, top_y, z0), Vector3(x0w, top_y, z1), Vector3(x0w, atw_u - 0.08, z1), Vector3(x0w, atw_u - 0.08, z0), N_W, wcol * 0.84, 0.22)
					elif kw_u == _TK_WALL_OTHER:
						has_walls = true
						var sbw_u: float = top_y - WALL_H * 1.45
						_emit_wall_face_ortho(st_walls, Vector3(x0w, top_y, z0), Vector3(x0w, top_y, z1), Vector3(x0w, sbw_u, z1), Vector3(x0w, sbw_u, z0), N_W, wcol * 0.84, 0.22)
					else:
						has_walls = true
						var bw_u: float = CHASM_DEPTH if (kw_u == _TK_CHASM or kw_u == _TK_BRIDGE) else (tile_fy[idx - 1] - 0.15)
						_emit_wall_face_ortho(st_walls, Vector3(x0w, top_y, z0), Vector3(x0w, top_y, z1), Vector3(x0w, bw_u, z1), Vector3(x0w, bw_u, z0), N_W, wcol * 0.94, 0.22)
					continue
				var rw: Vector3i = emit_chamfered_wall_tile(
					st_walls, st_wall_caps, st_cliffs, Vector2i(x, y), map_w, map_h,
					x0w, x1w, z0, z1, top_y, wcol, ccol, wp & 0x0F,
					wall_top_y_map, walls_d, chasms_d, elev_d, dynamic_void_set,
					doors_d, wall_hazards, lm_wall_set, col_set
				)
				st_wall_caps.set_normal(Vector3.UP)
				st_wall_caps.set_tangent(TAN_UP)
				if rw.y != 0: has_walls = true
				if rw.z != 0: has_cliffs = true
				continue

			if tk == _TK_COL:
				var x0c: float = float(x) * 2.0
				emit_isolated_column_foundation(st_cliffs, Vector2i(x, y), map_w, map_h, x0c, x0c + 2.0, z0, z1, tile_fy[idx], tile_top_y[idx], walls_d, elev_d)
				has_cliffs = true

	return Vector3i(1 if has_walls else 0, 1 if has_caps else 0, 1 if has_cliffs else 0)
